namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

// Options d'une génération de script (F-159, F-160, F-065). La route du module les renseigne
// depuis le JSON reçu ; Scripts.Valider les contrôle avant toute lecture de la base.
public sealed class OptionsScript {
    public bool Schema = true, Donnees = true, Transaction = true, ClesEtrangeresOff = true, Sequence = true;
    // « aucun » : CREATE seul ; « si-absent » : CREATE … IF NOT EXISTS ;
    // « remplacer » : DROP … IF EXISTS de chaque objet, regroupés en tête du script, puis CREATE.
    public string Existants = "aucun";
    public int LignesParInsert = 100;
    public string[] Tables = new string[0], Vues = new string[0], Index = new string[0], Declencheurs = new string[0];
}

// Le script dépasse la taille admise pour l'aperçu et le presse-papiers.
public sealed class ScriptTropGrand : Exception {
    public ScriptTropGrand(string message) : base(message) { }
}

// Génération de scripts SQL (module « scripts »). Toute la lecture passe par une connexion
// dédiée, ouverte en lecture seule (READONLY et query_only), dans une seule transaction de
// lecture : le script décrit un état validé unique de la base, qui n'est jamais modifiée.
public static class Scripts {
    // Aperçu et presse-papiers : 4 Mi caractères (unités UTF-16), soit 4 194 304.
    public const int LimiteApercu = 4 * 1024 * 1024;
    public const int LignesParInsertMax = 1000;
    // Une instruction INSERT est close dès 1 Mi caractères, même avant son nombre de lignes.
    public const int TailleInstructionMax = 1024 * 1024;
    static readonly ConcurrentDictionary<string, CancellationTokenSource> enCours =
        new ConcurrentDictionary<string, CancellationTokenSource>();

    public static bool Interrompre(string travail) {
        CancellationTokenSource jeton;
        if (travail == null || !enCours.TryGetValue(travail, out jeton)) return false;
        jeton.Cancel();
        return true;
    }

    public static void Ecrire(Stream flux, Hashtable paquet) {
        byte[] octets = Encoding.UTF8.GetBytes(Json.Texte(paquet) + "\n");
        flux.Write(octets, 0, octets.Length);
        flux.Flush();
    }

    // Catalogue du document : tables (y compris virtuelles, sans leurs tables auxiliaires),
    // vues, index explicites et déclencheurs de main, lus sur une connexion dédiée.
    public static string Objets(string source) {
        using (var c = new Connexion(source, true, false)) return c.ObjetsScripts();
    }

    public static void Valider(OptionsScript o) {
        if (o == null) throw new ArgumentNullException("o");
        if (!o.Schema && !o.Donnees) throw new ArgumentException("Choisissez le schéma, les données ou les deux.");
        if (o.Existants != "aucun" && o.Existants != "si-absent" && o.Existants != "remplacer")
            throw new ArgumentException("Traitement des objets existants inconnu.");
        if (o.LignesParInsert < 1 || o.LignesParInsert > LignesParInsertMax)
            throw new ArgumentException("Le nombre de lignes par INSERT va de 1 à " + Milliers(LignesParInsertMax) + ".");
        foreach (var liste in new[] { o.Tables, o.Vues, o.Index, o.Declencheurs })
            if (liste == null || liste.Any(n => String.IsNullOrEmpty(n) || n.IndexOf('\0') >= 0))
                throw new ArgumentException("Nom d’objet invalide.");
        if (o.Tables.Length + o.Vues.Length + o.Index.Length + o.Declencheurs.Length == 0)
            throw new ArgumentException("Aucun objet sélectionné.");
    }

    // Sans destination, le texte part dans les paquets NDJSON (champ « texte ») pour l'aperçu.
    // Avec une destination, il est écrit en UTF-8 sans BOM dans un fichier temporaire du même
    // dossier, qui remplace ensuite la destination. Le fichier temporaire disparaît en cas
    // d'échec ou d'interruption.
    public static Hashtable Generer(string source, OptionsScript options, string travail,
                                    string destination, bool remplacer, Stream flux) {
        if (flux == null) throw new ArgumentNullException("flux");
        if (travail == null || !Regex.IsMatch(travail, @"\A[0-9a-f]{16,64}\z"))
            throw new ArgumentException("Identifiant de génération invalide.");
        Valider(options);
        var jeton = new CancellationTokenSource();
        if (!enCours.TryAdd(travail, jeton)) throw new InvalidOperationException("Cette génération est déjà en cours.");
        var chrono = Stopwatch.StartNew();
        bool fichierDemande = !String.IsNullOrEmpty(destination);
        string temporaire = null;
        StreamWriter fichier = null;
        try {
            if (fichierDemande) {
                if (String.Equals(Path.GetFullPath(source), Path.GetFullPath(destination), StringComparison.OrdinalIgnoreCase))
                    throw new ArgumentException("La destination ne peut être la base elle-même.");
                string candidat = Path.Combine(Path.GetDirectoryName(destination),
                    "." + Path.GetFileName(destination) + "." + travail + ".partiel");
                var fluxFichier = new FileStream(candidat, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                // Ne nettoyer que le fichier effectivement créé par ce travail.
                temporaire = candidat;
                try { fichier = new StreamWriter(fluxFichier, new UTF8Encoding(false), 1 << 16); }
                catch { fluxFichier.Dispose(); throw; }
            }
            var sortie = new SortieScript(flux, fichier, jeton.Token);
            Hashtable bilan;
            using (var c = new Connexion(source, true, false))
            using (jeton.Token.Register(c.Interrompre)) {
                try { bilan = c.GenererScript(options, sortie, Path.GetFileName(source)); }
                catch (ErreurSql) {
                    if (jeton.IsCancellationRequested) throw new OperationCanceledException("Génération interrompue.");
                    throw;
                }
            }
            sortie.Etape = "fin";
            sortie.Objet = null;
            sortie.Signaler(true);
            if (fichierDemande) {
                fichier.Dispose();
                fichier = null;
                if (jeton.IsCancellationRequested) throw new OperationCanceledException("Génération interrompue.");
                bilan["octets"] = new FileInfo(temporaire).Length;
                if (File.Exists(destination)) {
                    if (!remplacer) throw new IOException("Le fichier de destination est apparu pendant la génération.");
                    File.Replace(temporaire, destination, null);
                } else File.Move(temporaire, destination);
                temporaire = null;
                bilan["chemin"] = destination;
            }
            bilan["caracteres"] = sortie.Caracteres;
            bilan["instructions"] = sortie.Instructions;
            bilan["dureeMs"] = chrono.ElapsedMilliseconds;
            return bilan;
        } finally {
            if (fichier != null) { try { fichier.Dispose(); } catch { } }
            CancellationTokenSource retire;
            enCours.TryRemove(travail, out retire);
            if (temporaire != null) { try { if (File.Exists(temporaire)) File.Delete(temporaire); } catch { } }
        }
    }

    // Écriture exacte d'un réel fini et non nul : mantisse entière convertie en REAL, puis
    // multipliée ou divisée par des puissances de deux. Chaque étape est exacte en binaire.
    // Sert quand la DLL ne relit pas à l'identique l'écriture décimale (voir docs\SCRIPTS.md).
    public static string ReelExact(double d) {
        if (Double.IsNaN(d) || Double.IsInfinity(d) || d == 0) throw new ArgumentException("Réel fini et non nul attendu.");
        long bits = BitConverter.DoubleToInt64Bits(d);
        int exposant = (int)((bits >> 52) & 0x7FF);
        long mantisse = bits & 0xFFFFFFFFFFFFFL;
        if (exposant == 0) exposant = 1; else mantisse |= 1L << 52;
        exposant -= 1075;
        while ((mantisse & 1) == 0 && exposant < 0) { mantisse >>= 1; exposant++; }
        var b = new StringBuilder("(CAST(");
        if (bits < 0) b.Append('-');
        b.Append(mantisse.ToString(CultureInfo.InvariantCulture)).Append(" AS REAL)");
        while (exposant != 0) {
            int pas = Math.Min(52, Math.Abs(exposant));
            b.Append(exposant > 0 ? '*' : '/').Append((1L << pas).ToString(CultureInfo.InvariantCulture));
            exposant += exposant > 0 ? -pas : pas;
        }
        return b.Append(')').ToString();
    }

    internal static string Milliers(long n) {
        string s = Math.Abs(n).ToString(CultureInfo.InvariantCulture);
        var b = new StringBuilder();
        for (int i = 0; i < s.Length; i++) {
            if (i > 0 && (s.Length - i) % 3 == 0) b.Append(' ');
            b.Append(s[i]);
        }
        return (n < 0 ? "-" : "") + b.ToString();
    }
}

// Écriture décimale des réels, calculée ici plutôt que par ToString : le « G17 » de .NET Framework
// (PowerShell 5.1) n'est pas toujours correctement arrondi, celui de .NET (PowerShell 7) l'est. Le
// script ne dépend ainsi que de la base et de la DLL qui contrôle la relecture.
internal static class Decimales {
    const uint Base = 1000000000;

    // Chiffres significatifs exacts (sans zéros de tête ni de queue) d'un réel fini non nul, et
    // exposant décimal du premier chiffre : valeur = N × 2^e, soit N × 5^-e × 10^e si e < 0.
    internal static string Exacts(double d, out int exposant10) {
        long bits = BitConverter.DoubleToInt64Bits(d);
        int e = (int)((bits >> 52) & 0x7FF);
        long m = bits & 0xFFFFFFFFFFFFFL;
        if (e == 0) e = 1; else m |= 1L << 52;
        e -= 1075;
        while ((m & 1) == 0) { m >>= 1; e++; }
        // Entier en base 10^9, poids faibles d'abord ; m < 2^53 tient sur deux tranches.
        var n = new List<uint> { (uint)(m % Base), (uint)(m / Base) };
        int decalage = 0;
        if (e >= 0) {
            for (int k = e; k > 0; k -= 31) Multiplier(n, 1u << Math.Min(31, k));
        } else {
            for (int k = -e; k > 0; k -= 13) {
                uint p = 1;
                for (int j = Math.Min(13, k); j > 0; j--) p *= 5;
                Multiplier(n, p);
            }
            decalage = e;
        }
        while (n.Count > 1 && n[n.Count - 1] == 0) n.RemoveAt(n.Count - 1);
        var b = new StringBuilder(n.Count * 9);
        b.Append(n[n.Count - 1].ToString(CultureInfo.InvariantCulture));
        for (int i = n.Count - 2; i >= 0; i--) b.Append(n[i].ToString("D9", CultureInfo.InvariantCulture));
        exposant10 = b.Length - 1 + decalage;
        int fin = b.Length;
        while (fin > 1 && b[fin - 1] == '0') fin--;
        return b.ToString(0, fin);
    }

    static void Multiplier(List<uint> n, uint facteur) {
        ulong retenue = 0;
        for (int i = 0; i < n.Count; i++) {
            ulong p = (ulong)n[i] * facteur + retenue;
            n[i] = (uint)(p % Base);
            retenue = p / Base;
        }
        while (retenue > 0) { n.Add((uint)(retenue % Base)); retenue /= Base; }
    }

    // Arrondi au plus proche sur « precision » chiffres significatifs, au chiffre pair à égalité.
    internal static string Arrondir(string chiffres, int precision, ref int exposant10) {
        if (chiffres.Length <= precision) return chiffres;
        char suivant = chiffres[precision];
        bool reste = chiffres.Length > precision + 1;
        bool monter = suivant > '5' || (suivant == '5' && (reste || (chiffres[precision - 1] - '0') % 2 == 1));
        char[] t = chiffres.ToCharArray(0, precision);
        if (monter) {
            int i = precision - 1;
            while (i >= 0 && t[i] == '9') { t[i] = '0'; i--; }
            if (i < 0) { exposant10++; return "1"; }
            t[i]++;
        }
        int fin = precision;
        while (fin > 1 && t[fin - 1] == '0') fin--;
        return new string(t, 0, fin);
    }

    // Notation décimale entre 1e-6 et 1e21, scientifique au-delà (règles de JavaScript), avec
    // toujours un point ou un exposant : SQLite y lit un REAL, jamais un INTEGER.
    internal static string Ecrire(string chiffres, int exposant10, bool negatif) {
        int k = chiffres.Length, n = exposant10 + 1;
        var b = new StringBuilder(k + 8);
        if (negatif) b.Append('-');
        if (k <= n && n <= 21) b.Append(chiffres).Append('0', n - k).Append(".0");
        else if (0 < n && n <= 21) b.Append(chiffres, 0, n).Append('.').Append(chiffres, n, k - n);
        else if (-6 < n && n <= 0) b.Append("0.").Append('0', -n).Append(chiffres);
        else {
            b.Append(chiffres[0]);
            if (k > 1) b.Append('.').Append(chiffres, 1, k - 1);
            b.Append(n - 1 < 0 ? "e-" : "e+").Append(Math.Abs(n - 1).ToString(CultureInfo.InvariantCulture));
        }
        return b.ToString();
    }
}

// Sortie d'une génération : fichier, ou texte de l'aperçu remis dans les paquets de progression.
// Un paquet part au plus toutes les 150 ms, ou dès 64 Ki caractères d'aperçu en attente.
internal sealed class SortieScript {
    readonly Stream flux;
    readonly TextWriter fichier;
    readonly CancellationToken jeton;
    readonly StringBuilder apercu = new StringBuilder();
    readonly Stopwatch chrono = Stopwatch.StartNew();
    long dernier = -1000;
    internal long Caracteres, Instructions, Objets, TotalObjets, Lignes, TotalLignes;
    internal string Etape = "lecture", Objet;

    internal SortieScript(Stream flux, TextWriter fichier, CancellationToken jeton) {
        this.flux = flux;
        this.fichier = fichier;
        this.jeton = jeton;
    }

    internal void Ecrire(string texte) {
        Caracteres += texte.Length;
        if (fichier != null) { fichier.Write(texte); return; }
        if (Caracteres > Scripts.LimiteApercu)
            throw new ScriptTropGrand("Le script dépasse la limite de l’aperçu (" + Scripts.Milliers(Scripts.LimiteApercu) +
                " caractères) : choisissez un fichier .sql comme destination.");
        apercu.Append(texte);
    }

    internal void Signaler(bool forcer) {
        if (jeton.IsCancellationRequested) throw new OperationCanceledException("Génération interrompue.");
        long maintenant = chrono.ElapsedMilliseconds;
        if (!forcer && maintenant - dernier < 150 && apercu.Length < 65536) return;
        dernier = maintenant;
        var paquet = new Hashtable {
            {"etape",Etape},{"objet",Objet},{"objets",Objets},{"totalObjets",TotalObjets},
            {"lignes",Lignes},{"totalLignes",TotalLignes},{"caracteres",Caracteres}
        };
        if (apercu.Length > 0) {
            paquet["texte"] = apercu.ToString();
            apercu.Clear();
        }
        Scripts.Ecrire(flux, paquet);
    }
}

public sealed partial class Connexion {
    internal string ObjetsScripts() {
        Lire("BEGIN");
        try {
            var objets = GenerateurScript.Catalogue(this);
            bool sequence = GenerateurScript.SequenceExiste(this);
            Lire("COMMIT");
            return Json.Texte(new Hashtable {
                {"tables", objets.Where(x => x.Type == "table").Select(x => new Hashtable {
                    {"nom",x.Nom},{"virtuelle",x.Virtuelle},{"module",x.Module},{"sansRowid",x.SansRowid},
                    {"strict",x.Strict},{"autoincrement",x.Autoincrement}}).ToList()},
                {"vues", objets.Where(x => x.Type == "view").Select(x => new Hashtable {{"nom",x.Nom}}).ToList()},
                {"index", objets.Where(x => x.Type == "index").Select(x => new Hashtable {
                    {"nom",x.Nom},{"table",x.Table},{"unique",x.Unique}}).ToList()},
                {"declencheurs", objets.Where(x => x.Type == "trigger").Select(x => new Hashtable {
                    {"nom",x.Nom},{"table",x.Table}}).ToList()},
                {"sequence", sequence}
            });
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    // Toute la lecture se fait dans une seule transaction : le script décrit un état validé unique.
    internal Hashtable GenererScript(OptionsScript options, SortieScript sortie, string nomBase) {
        Lire("BEGIN");
        var generateur = new GenerateurScript(this, options, sortie);
        try {
            var bilan = generateur.Generer(nomBase);
            generateur.Liberer();
            Lire("COMMIT");
            return bilan;
        } catch {
            generateur.Liberer();
            AnnulerTransaction();
            throw;
        }
    }

    sealed class GenerateurScript {
        internal sealed class Objet {
            public string Type, Nom, Table, Sql, Module;
            public long Rang;
            public bool Virtuelle, SansRowid, Strict, Autoincrement, Unique;
        }

        sealed class Donnees {
            public Objet Table;
            public string Selection, Insertion;
            public long Nombre;
        }

        static readonly UTF8Encoding Utf8Strict = new UTF8Encoding(false, true);
        static readonly char[] Hexa = "0123456789ABCDEF".ToCharArray();
        // Au-delà, une concaténation de littéraux et de char() est regroupée par parenthèses en
        // arbre équilibré : SQLite limite la profondeur d'une expression à 1 000 par défaut.
        const int TermesEnChaine = 64;
        readonly Connexion c;
        readonly OptionsScript o;
        readonly SortieScript s;
        readonly List<string> avertissements = new List<string>();
        byte[] tampon = new byte[256];
        Instruction relecture;

        internal GenerateurScript(Connexion c, OptionsScript o, SortieScript s) {
            this.c = c;
            this.o = o;
            this.s = s;
        }

        internal void Liberer() {
            if (relecture != null) relecture.Dispose();
            relecture = null;
        }

        internal static bool SequenceExiste(Connexion c) {
            return c.Lire("SELECT 1 FROM main.sqlite_master WHERE type='table' AND name='sqlite_sequence'").Count > 0;
        }

        // Objets scriptables de main, dans l'ordre de sqlite_master : ni objets internes (sqlite_*),
        // ni index automatiques, ni tables auxiliaires des tables virtuelles, que leur module recrée.
        internal static List<Objet> Catalogue(Connexion c) {
            var lignes = c.Lire("SELECT type,name,tbl_name,sql,rowid FROM main.sqlite_master ORDER BY rowid");
            var virtuelles = lignes.Where(r => (r[0] as string) == "table" && Virtuelle(r[3])).Select(r => (string)r[1]).ToList();
            var liste = new List<Objet>();
            foreach (var r in lignes) {
                string type = r[0] as string, nom = r[1] as string, sql = r[3] as string;
                if (nom == null || sql == null) continue;
                if (type != "table" && type != "view" && type != "index" && type != "trigger") continue;
                if (nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)) continue;
                var x = new Objet { Type = type, Nom = nom, Table = r[2] as string ?? nom, Sql = sql, Rang = Convert.ToInt64(r[4]) };
                string neutre = Neutraliser(sql);
                if (type == "table") {
                    x.Virtuelle = Virtuelle(sql);
                    if (x.Virtuelle) {
                        var module = Regex.Match(neutre, @"\bUSING\s+([A-Za-z_][A-Za-z0-9_]*)", RegexOptions.IgnoreCase);
                        x.Module = module.Success ? module.Groups[1].Value.ToLowerInvariant() : null;
                    } else {
                        // Avant 3.37, InfoTable range parmi les auxiliaires tout nom préfixé par une table
                        // virtuelle : seuls les suffixes connus des modules sont alors écartés.
                        object[] info = c.InfoTable(nom);
                        string genre = info != null ? info[2] as string : null;
                        if (genre == "shadow" && (N.Version >= 3037000 || Auxiliaire(nom, virtuelles))) continue;
                        x.SansRowid = info != null && Convert.ToInt64(info[4]) != 0;
                        // En repli, ignorer aussi les commentaires et noms cités dans les options.
                        if (N.Version < 3037000) {
                            int fin = neutre.LastIndexOf(')');
                            x.SansRowid = fin >= 0 && Regex.IsMatch(neutre.Substring(fin + 1), @"\bWITHOUT\s+ROWID\b", RegexOptions.IgnoreCase);
                        }
                        x.Strict = info != null && info.Length > 5 && Convert.ToInt64(info[5]) != 0;
                        x.Autoincrement = Regex.IsMatch(neutre, @"\bAUTOINCREMENT\b", RegexOptions.IgnoreCase);
                    }
                } else if (type == "index") {
                    x.Unique = Regex.IsMatch(neutre, @"^\s*CREATE\s+UNIQUE\b", RegexOptions.IgnoreCase);
                }
                liste.Add(x);
            }
            return liste;
        }

        static bool Auxiliaire(string nom, List<string> virtuelles) {
            foreach (string v in virtuelles)
                if (nom.Length > v.Length + 1 && nom.StartsWith(v + "_", StringComparison.OrdinalIgnoreCase) &&
                    Array.IndexOf(SuffixesAuxiliaires, nom.Substring(v.Length + 1).ToLowerInvariant()) >= 0) return true;
            return false;
        }

        static List<Objet> Choisir(List<Objet> catalogue, string type, string[] noms) {
            var liste = new List<Objet>();
            foreach (string nom in noms) {
                var x = catalogue.Find(y => y.Type == type && y.Nom == nom) ??
                        catalogue.Find(y => y.Type == type && MemeNom(y.Nom, nom));
                if (x == null) throw new ArgumentException("Objet introuvable : « " + nom + " ». Actualisez la liste des objets.");
                if (!liste.Contains(x)) liste.Add(x);
            }
            liste.Sort((a, b) => a.Rang.CompareTo(b.Rang));
            return liste;
        }

        internal Hashtable Generer(string nomBase) {
            s.Signaler(true);
            var catalogue = Catalogue(c);
            var tables = Choisir(catalogue, "table", o.Tables);
            var vues = o.Schema ? Choisir(catalogue, "view", o.Vues) : new List<Objet>();
            var index = o.Schema ? Choisir(catalogue, "index", o.Index) : new List<Objet>();
            var declencheurs = o.Schema ? Choisir(catalogue, "trigger", o.Declencheurs) : new List<Objet>();
            var ordinaires = tables.Where(t => !t.Virtuelle).ToList();
            var virtuelles = tables.Where(t => t.Virtuelle).ToList();
            if (tables.Count + vues.Count + index.Count + declencheurs.Count == 0)
                throw new ArgumentException("Aucun objet sélectionné.");
            if (!o.Schema && ordinaires.Count == 0)
                throw new ArgumentException("Les données seules demandent au moins une table ordinaire.");

            List<string> enCycle, autoReferences;
            var ordre = OrdreTables(ordinaires, out enCycle, out autoReferences);
            vues = OrdreVues(vues);
            if (enCycle.Count > 0) {
                string suite = !o.Donnees ? " ; sans incidence sur la création des tables." :
                    o.ClesEtrangeresOff ? " ; PRAGMA foreign_keys=OFF permet le chargement des données." :
                    o.Transaction ? " ; PRAGMA defer_foreign_keys=ON reporte le contrôle des clés au COMMIT." :
                    " ; sans PRAGMA foreign_keys=OFF ni transaction, le chargement des données peut échouer.";
                avertissements.Add("clés étrangères en cycle entre " + Noms(enCycle) +
                    " : ces tables gardent leur ordre de création" + suite);
            }
            if (o.Donnees && !o.ClesEtrangeresOff && !o.Transaction)
                foreach (string nom in autoReferences)
                    avertissements.Add("la table « " + nom + " » se référence elle-même : sans PRAGMA foreign_keys=OFF ni " +
                        "transaction, l’ordre des lignes peut faire échouer le chargement.");
            if (o.Schema) {
                foreach (var x in index.Concat(declencheurs))
                    if (!tables.Any(t => MemeNom(t.Nom, x.Table)) && !vues.Any(v => MemeNom(v.Nom, x.Table)))
                        avertissements.Add((x.Type == "index" ? "l’index « " : "le déclencheur « ") + x.Nom +
                            " » porte sur « " + x.Table + " », qui ne figure pas dans le script.");
            }
            var donnees = new List<Donnees>();
            var sequence = new List<object[]>();
            foreach (var t in virtuelles)
                avertissements.Add("table virtuelle « " + t.Nom + " »" + (t.Module != null ? " (module " + t.Module + ")" : "") +
                    (o.Schema ? " : schéma seul, ses données ne sont pas scriptées." : " : ses données sont omises."));
            var compteurs = ordre.Where(t => t.Autoincrement).Select(t => t.Nom).ToList();
            if (o.Donnees) {
                foreach (var t in ordre) {
                    s.Objet = t.Nom;
                    s.Signaler(false);
                    donnees.Add(PreparerDonnees(t));
                }
                if (o.Sequence && compteurs.Count > 0 && SequenceExiste(c))
                    foreach (var r in c.Lire("SELECT name,seq FROM main.sqlite_sequence ORDER BY rowid"))
                        if (r[0] is string && compteurs.Contains((string)r[0])) sequence.Add(r);
            }
            s.TotalObjets = o.Schema ? tables.Count + index.Count + vues.Count + declencheurs.Count : 0;
            s.TotalLignes = donnees.Sum(d => d.Nombre);
            s.Signaler(true);

            EcrireEntete(nomBase, tables.Count, vues.Count, index.Count, declencheurs.Count);
            if (o.ClesEtrangeresOff) Ligne("PRAGMA foreign_keys=OFF;");
            if (o.Transaction) {
                Ligne("BEGIN TRANSACTION;");
                if (!o.ClesEtrangeresOff) Ligne("PRAGMA defer_foreign_keys=ON;");
            }
            if (o.Schema && o.Existants == "remplacer") {
                // Ordre inverse des créations : déclencheurs, vues, index, puis tables enfants avant
                // leurs parents. Une table supprimée emporte ses index et ses déclencheurs.
                s.Etape = "suppression";
                s.Ecrire("\n-- Suppression des objets existants\n");
                foreach (var x in Enumerable.Reverse(declencheurs)) Ligne("DROP TRIGGER IF EXISTS " + Identifiant(x.Nom) + ";");
                foreach (var x in Enumerable.Reverse(vues)) Ligne("DROP VIEW IF EXISTS " + Identifiant(x.Nom) + ";");
                foreach (var x in Enumerable.Reverse(index)) Ligne("DROP INDEX IF EXISTS " + Identifiant(x.Nom) + ";");
                foreach (var x in Enumerable.Reverse(ordre.Concat(virtuelles).ToList())) Ligne("DROP TABLE IF EXISTS " + Identifiant(x.Nom) + ";");
                s.Signaler(false);
            }
            if (o.Schema)
                foreach (var t in ordre.Concat(virtuelles))
                    EcrireObjet(t, "tables", t.Virtuelle ? "Table virtuelle" : "Table");
            if (o.Donnees) {
                foreach (var d in donnees) EcrireDonnees(d);
                if (o.Sequence && compteurs.Count > 0) EcrireSequence(compteurs, sequence);
            }
            if (o.Schema) {
                foreach (var x in index) EcrireObjet(x, "index", "Index");
                foreach (var x in vues) EcrireObjet(x, "vues", "Vue");
                foreach (var x in declencheurs) EcrireObjet(x, "declencheurs", "Déclencheur");
            }
            if (o.Transaction || o.ClesEtrangeresOff) s.Ecrire("\n");
            if (o.Transaction) Ligne("COMMIT;");
            if (o.ClesEtrangeresOff) Ligne("PRAGMA foreign_keys=ON;");
            return new Hashtable {
                {"tables",tables.Count},{"vues",vues.Count},{"index",index.Count},{"declencheurs",declencheurs.Count},
                {"lignes",s.Lignes},{"avertissements",avertissements}
            };
        }

        // Parents avant enfants selon les clés étrangères entre tables choisies. Les tables liées
        // en cycle (composantes fortement connexes) gardent leur ordre de création ; à égalité,
        // l'ordre de création départage. Les références d'une table à elle-même sont signalées.
        List<Objet> OrdreTables(List<Objet> tables, out List<string> enCycle, out List<string> autoReferences) {
            int n = tables.Count;
            var parents = new List<int>[n];
            autoReferences = new List<string>();
            for (int i = 0; i < n; i++) {
                parents[i] = new List<int>();
                foreach (var r in c.Lire("PRAGMA main.foreign_key_list(" + Identifiant(tables[i].Nom) + ")")) {
                    string cible = r[2] as string;
                    int j = cible == null ? -1 : tables.FindIndex(t => MemeNom(t.Nom, cible));
                    if (j == i) { if (!autoReferences.Contains(tables[i].Nom)) autoReferences.Add(tables[i].Nom); }
                    else if (j >= 0 && !parents[i].Contains(j)) parents[i].Add(j);
                }
            }
            // Tarjan : numérotation des composantes fortement connexes.
            var composante = new int[n];
            var numero = new int[n];
            var bas = new int[n];
            var surPile = new bool[n];
            var pile = new Stack<int>();
            int compteur = 0, composantes = 0;
            for (int i = 0; i < n; i++) numero[i] = -1;
            Action<int> visiter = null;
            visiter = delegate(int v) {
                numero[v] = bas[v] = compteur++;
                pile.Push(v);
                surPile[v] = true;
                foreach (int w in parents[v]) {
                    if (numero[w] < 0) { visiter(w); bas[v] = Math.Min(bas[v], bas[w]); }
                    else if (surPile[w]) bas[v] = Math.Min(bas[v], numero[w]);
                }
                if (bas[v] != numero[v]) return;
                int x;
                do {
                    x = pile.Pop();
                    surPile[x] = false;
                    composante[x] = composantes;
                } while (x != v);
                composantes++;
            };
            for (int i = 0; i < n; i++) if (numero[i] < 0) visiter(i);
            // Tri topologique des composantes : la première prête dans l'ordre de création.
            var membres = new List<int>[composantes];
            var enfants = new List<int>[composantes];
            var entrants = new int[composantes];
            for (int k = 0; k < composantes; k++) { membres[k] = new List<int>(); enfants[k] = new List<int>(); }
            for (int i = 0; i < n; i++) membres[composante[i]].Add(i);
            for (int i = 0; i < n; i++)
                foreach (int j in parents[i]) {
                    int a = composante[j], b = composante[i];
                    if (a != b && !enfants[a].Contains(b)) { enfants[a].Add(b); entrants[b]++; }
                }
            var ordre = new List<Objet>();
            var faites = new bool[composantes];
            enCycle = new List<string>();
            for (int etape = 0; etape < composantes; etape++) {
                int choisie = -1;
                for (int k = 0; k < composantes; k++)
                    if (!faites[k] && entrants[k] == 0 && (choisie < 0 || membres[k][0] < membres[choisie][0])) choisie = k;
                faites[choisie] = true;
                foreach (int i in membres[choisie]) ordre.Add(tables[i]);
                if (membres[choisie].Count > 1) enCycle.AddRange(membres[choisie].Select(i => tables[i].Nom));
                foreach (int b in enfants[choisie]) entrants[b]--;
            }
            return ordre;
        }

        // À la préparation seulement, SQLite résout les noms de vues, y compris derrière un alias
        // ou dans une sous-requête. Le contrôle d'accès normal reste actif sur la connexion dédiée.
        HashSet<string> VuesLues(Objet vue) {
            var noms = new HashSet<string>(StringComparer.Ordinal);
            SqAuthCb observer = delegate(IntPtr p, int action, IntPtr a, IntPtr b, IntPtr schema, IntPtr origine) {
                int decision = c.autoriser(p, action, a, b, schema, origine);
                try {
                    if (action == 20 && a != IntPtr.Zero) noms.Add(N.PtrToStr(a)); // SQLITE_READ
                    if (action == 21 && origine != IntPtr.Zero) noms.Add(N.PtrToStr(origine)); // SQLITE_SELECT
                } catch { return 1; }
                return decision;
            };
            c.Verifier(N.sqlite3_set_authorizer(c.db, observer, IntPtr.Zero), 0);
            try {
                using (c.Preparer("SELECT * FROM main." + Identifiant(vue.Nom) + " LIMIT 0")) { }
            } catch (ErreurSql e) {
                if (e.Code == 9) throw;
                // Une vue peut citer un objet disparu ou une fonction indisponible sur ce poste.
                noms.Clear();
                foreach (var m in MotsVue(vue.Sql))
                    if (!m.Cite || vue.Sql[m.Debut] != '\'') noms.Add(m.Valeur);
                avertissements.Add("vue « " + vue.Nom + " » non résolue par SQLite. Ordre estimé par lecture du SQL.");
            } finally {
                c.Verifier(N.sqlite3_set_authorizer(c.db, c.autoriser, IntPtr.Zero), 0);
                GC.KeepAlive(observer);
            }
            return noms;
        }

        List<Objet> OrdreVues(List<Objet> vues) {
            int n = vues.Count;
            if (n < 2) return vues;
            var parents = new List<int>[n];
            for (int i = 0; i < n; i++) {
                parents[i] = new List<int>();
                foreach (string nom in VuesLues(vues[i])) {
                    int j = vues.FindIndex(v => MemeNom(v.Nom, nom));
                    if (j >= 0 && j != i && !parents[i].Contains(j)) parents[i].Add(j);
                }
            }
            var ordre = new List<Objet>();
            var faites = new bool[n];
            for (int etape = 0; etape < n; etape++) {
                int choisie = -1;
                for (int i = 0; i < n && choisie < 0; i++)
                    if (!faites[i] && parents[i].All(j => faites[j])) choisie = i;
                // Citations circulaires (repérage lexical trop large) : repli sur l'ordre de création.
                for (int i = 0; i < n && choisie < 0; i++)
                    if (!faites[i]) choisie = i;
                faites[choisie] = true;
                ordre.Add(vues[choisie]);
            }
            return ordre;
        }

        // Colonnes insérables (jamais les colonnes générées ni cachées) et rowid explicite quand la
        // table n'a pas de colonne INTEGER PRIMARY KEY qui en tienne lieu.
        Donnees PreparerDonnees(Objet t) {
            string id = Identifiant(t.Nom);
            var infos = c.InfosColonnes(id);
            var colonnes = infos.Where(r => Convert.ToInt64(r[6]) == 0).Select(r => Identifiant((string)r[1])).ToList();
            string rowid = null, tri = null;
            if (!t.SansRowid) {
                var cles = infos.Where(r => Convert.ToInt64(r[5]) > 0).ToList();
                bool alias = cles.Count == 1 &&
                    !c.Lire("PRAGMA main.index_list(" + id + ")").Any(r => r.Length > 3 && (r[3] as string) == "pk");
                if (alias) tri = Identifiant((string)cles[0][1]);
                else {
                    string libre = new[] { "rowid", "_rowid_", "oid" }.FirstOrDefault(nom => !infos.Any(r => MemeNom((string)r[1], nom)));
                    if (libre == null)
                        avertissements.Add("table « " + t.Nom + " » : rowid non conservé, rowid, _rowid_ et oid y désignent des colonnes.");
                    else rowid = tri = Identifiant(libre);
                }
            }
            var liste = rowid == null ? colonnes : new[] { rowid }.Concat(colonnes).ToList();
            return new Donnees {
                Table = t,
                Selection = "SELECT " + String.Join(",", liste) + " FROM main." + id + (tri == null ? "" : " ORDER BY " + tri),
                Insertion = "INSERT INTO " + id + " (" + String.Join(",", liste) + ") VALUES",
                Nombre = Convert.ToInt64(c.Lire("SELECT count(*) FROM main." + id)[0][0])
            };
        }

        void EcrireEntete(string nomBase, int tables, int vues, int index, int declencheurs) {
            s.Ecrire("-- Script généré par " + Produit.Nom + " " + Produit.Version + " le " +
                DateTime.Now.ToString("yyyy-MM-dd 'à' HH:mm:ss", CultureInfo.InvariantCulture) + "\n");
            s.Ecrire("-- Base : " + Commentaire(nomBase) + " · SQLite " + Commentaire(N.VersionAffichee) + "\n");
            string contenu = o.Schema && o.Donnees ? "schéma et données" : o.Schema ? "schéma seul" : "données seules";
            var compte = new List<string>();
            if (tables > 0) compte.Add(tables + (tables > 1 ? " tables" : " table"));
            if (vues > 0) compte.Add(vues + (vues > 1 ? " vues" : " vue"));
            if (index > 0) compte.Add(index + " index");
            if (declencheurs > 0) compte.Add(declencheurs + (declencheurs > 1 ? " déclencheurs" : " déclencheur"));
            s.Ecrire("-- Contenu : " + contenu + " · " + String.Join(", ", compte) + "\n");
            var options = new List<string>();
            if (o.Schema)
                options.Add(o.Existants == "si-absent" ? "CREATE … IF NOT EXISTS" :
                            o.Existants == "remplacer" ? "DROP … IF EXISTS en tête, puis CREATE" : "CREATE");
            options.Add(o.Transaction ? "BEGIN TRANSACTION et COMMIT" : "sans transaction");
            options.Add(o.ClesEtrangeresOff ? "PRAGMA foreign_keys=OFF puis ON" :
                o.Transaction ? "clés étrangères contrôlées au COMMIT" : "clés étrangères laissées en l’état");
            if (o.Donnees) {
                options.Add(o.LignesParInsert + (o.LignesParInsert > 1 ? " lignes par INSERT" : " ligne par INSERT"));
                options.Add(o.Sequence ? "sqlite_sequence inclus" : "sans sqlite_sequence");
            }
            s.Ecrire("-- Options : " + String.Join(" ; ", options) + "\n");
            foreach (string a in avertissements) s.Ecrire("-- Attention : " + Commentaire(a) + "\n");
            s.Ecrire("\n");
        }

        void EcrireObjet(Objet x, string etape, string libelle) {
            s.Etape = etape;
            s.Objet = x.Nom;
            s.Ecrire("\n-- " + libelle + " « " + Commentaire(x.Nom) + " »" +
                (x.Type == "index" || x.Type == "trigger" ? " sur « " + Commentaire(x.Table) + " »" : "") + "\n");
            Ligne(Creation(x.Sql, o.Existants == "si-absent"));
            s.Objets++;
            s.Signaler(false);
        }

        void EcrireDonnees(Donnees d) {
            s.Etape = "donnees";
            s.Objet = d.Table.Nom;
            s.Signaler(false);
            if (d.Nombre == 0) return;
            s.Ecrire("\n-- Données de « " + Commentaire(d.Table.Nom) + " » : " + Scripts.Milliers(d.Nombre) +
                (d.Nombre > 1 ? " lignes" : " ligne") + "\n");
            var b = new StringBuilder();
            int lignes = 0;
            c.Parcourir(d.Selection, null, null, 0, delegate { }, delegate(IntPtr st, int n) {
                b.Append(lignes == 0 ? d.Insertion + "\n(" : ",\n(");
                for (int i = 0; i < n; i++) {
                    if (i > 0) b.Append(',');
                    Valeur(b, st, i);
                }
                b.Append(')');
                lignes++;
                s.Lignes++;
                if (lignes >= o.LignesParInsert || b.Length >= Scripts.TailleInstructionMax) {
                    Clore(b);
                    lignes = 0;
                }
                s.Signaler(false);
            });
            if (lignes > 0) Clore(b);
        }

        void Clore(StringBuilder b) {
            b.Append(";\n");
            s.Ecrire(b.ToString());
            s.Instructions++;
            b.Clear();
        }

        // Compteurs des tables choisies, posés après leurs données : les INSERT ont mis
        // sqlite_sequence à jour, ces lignes rétablissent les valeurs de la base.
        void EcrireSequence(List<string> compteurs, List<object[]> lignes) {
            s.Etape = "sequence";
            s.Objet = "sqlite_sequence";
            s.Ecrire("\n-- Compteurs AUTOINCREMENT (sqlite_sequence)\n");
            var b = new StringBuilder("DELETE FROM \"sqlite_sequence\" WHERE \"name\" IN (");
            // Un compteur effacé dans la source peut avoir été recréé par les INSERT.
            for (int i = 0; i < compteurs.Count; i++) {
                if (i > 0) b.Append(',');
                Texte(b, compteurs[i]);
            }
            Ligne(b.Append(");").ToString());
            b.Clear();
            int nombre = 0;
            foreach (var ligne in lignes) {
                if (nombre == 0) b.Append("INSERT INTO \"sqlite_sequence\" (\"name\",\"seq\") VALUES");
                b.Append(nombre == 0 ? "\n(" : ",\n(");
                Texte(b, (string)ligne[0]);
                b.Append(',');
                ValeurObjet(b, ligne[1]);
                b.Append(')');
                if (++nombre >= o.LignesParInsert || b.Length >= Scripts.TailleInstructionMax) {
                    Clore(b);
                    nombre = 0;
                }
            }
            if (nombre > 0) Clore(b);
            s.Signaler(false);
        }

        void Ligne(string instruction) {
            s.Ecrire(instruction + "\n");
            s.Instructions++;
        }

        // SQLite enregistre « CREATE TABLE nom… » sans IF NOT EXISTS : la clause s'insère après le mot-clé.
        static string Creation(string sql, bool siAbsent) {
            if (siAbsent) {
                var m = Regex.Match(sql, @"^\s*CREATE\s+(?:UNIQUE\s+|VIRTUAL\s+)?(?:TABLE|INDEX|VIEW|TRIGGER)\s+", RegexOptions.IgnoreCase);
                if (m.Success && !Regex.IsMatch(sql.Substring(m.Length), @"^IF\s+NOT\s+EXISTS\b", RegexOptions.IgnoreCase))
                    sql = sql.Substring(0, m.Length) + "IF NOT EXISTS " + sql.Substring(m.Length);
            }
            // Un commentaire final « -- … » absorberait le point-virgule : sqlite3_complete en décide.
            IntPtr z = N.Utf8(sql + ";");
            try { return N.sqlite3_complete(z) == 1 ? sql + ";" : sql + "\n;"; }
            finally { N.Free(z); }
        }

        // Un nom ou un message ne doit pas couper la ligne d'un commentaire « -- ».
        static string Commentaire(string texte) {
            var b = new StringBuilder(texte ?? "");
            for (int i = 0; i < b.Length; i++) {
                char x = b[i];
                if (x < ' ' || (x >= '\x7f' && x <= '\x9f') || x == (char)0x2028 || x == (char)0x2029) b[i] = ' ';
            }
            return b.ToString();
        }

        static string Noms(List<string> noms) {
            return String.Join(", ", noms.Select(n => "« " + n + " »"));
        }

        void Valeur(StringBuilder b, IntPtr st, int i) {
            switch (N.sqlite3_column_type(st, i)) {
                case 1: b.Append(N.sqlite3_column_int64(st, i).ToString(CultureInfo.InvariantCulture)); return;
                case 2: b.Append(Reel(N.sqlite3_column_double(st, i))); return;
                case 3: {
                    IntPtr p = N.sqlite3_column_text(st, i);
                    int n = N.sqlite3_column_bytes(st, i);
                    Copier(p, n);
                    string texte = null;
                    try { texte = Utf8Strict.GetString(tampon, 0, n); }
                    catch (DecoderFallbackException) { }
                    // Octets qui ne forment pas de l'UTF-8 valide : rendus tels quels.
                    if (texte == null) { b.Append("CAST("); Blob(b, tampon, n); b.Append(" AS TEXT)"); }
                    else Texte(b, texte);
                    return;
                }
                case 4: {
                    IntPtr p = N.sqlite3_column_blob(st, i);
                    int n = N.sqlite3_column_bytes(st, i);
                    Copier(p, n);
                    Blob(b, tampon, n);
                    return;
                }
                default: b.Append("NULL"); return;
            }
        }

        void ValeurObjet(StringBuilder b, object v) {
            if (v == null) b.Append("NULL");
            else if (v is long) b.Append(((long)v).ToString(CultureInfo.InvariantCulture));
            else if (v is double) b.Append(Reel((double)v));
            else if (v is byte[]) Blob(b, (byte[])v, ((byte[])v).Length);
            else Texte(b, Convert.ToString(v, CultureInfo.InvariantCulture));
        }

        void Copier(IntPtr p, int n) {
            if (tampon.Length < n) tampon = new byte[Math.Max(n, tampon.Length * 2)];
            if (n > 0) Marshal.Copy(p, tampon, 0, n);
        }

        static void Blob(StringBuilder b, byte[] octets, int n) {
            b.Append("X'");
            for (int k = 0; k < n; k++) b.Append(Hexa[octets[k] >> 4]).Append(Hexa[octets[k] & 15]);
            b.Append('\'');
        }

        // Littéral entre apostrophes ; caractères de contrôle par char(), concaténés par ||, pour
        // qu'aucun éditeur ni aucune conversion des fins de ligne ne modifie la valeur.
        static void Texte(StringBuilder b, string texte) {
            int i = 0;
            while (i < texte.Length && !Controle(texte[i])) i++;
            if (i == texte.Length) { Litteral(b, texte, 0, texte.Length); return; }
            var termes = new List<string>();
            var t = new StringBuilder();
            i = 0;
            while (i < texte.Length) {
                t.Clear();
                if (Controle(texte[i])) {
                    t.Append("char(");
                    // Une longue suite de contrôles peut dépasser la limite d'arguments de char().
                    for (int k = 0; k < 64 && i < texte.Length && Controle(texte[i]); i++, k++) {
                        if (k > 0) t.Append(',');
                        t.Append(((int)texte[i]).ToString(CultureInfo.InvariantCulture));
                    }
                    t.Append(')');
                } else {
                    int debut = i;
                    while (i < texte.Length && !Controle(texte[i])) i++;
                    Litteral(t, texte, debut, i);
                }
                termes.Add(t.ToString());
                // Éviter de construire des millions de termes pour un texte très fragmenté.
                if (termes.Count == 4096) {
                    byte[] octets = Utf8Strict.GetBytes(texte);
                    b.Append("CAST(");
                    Blob(b, octets, octets.Length);
                    b.Append(" AS TEXT)");
                    return;
                }
            }
            if (termes.Count <= TermesEnChaine) b.Append(String.Join("||", termes));
            else Equilibrer(b, termes, 0, termes.Count);
        }

        static void Equilibrer(StringBuilder b, List<string> termes, int debut, int fin) {
            if (fin - debut <= 8) { b.Append(String.Join("||", termes.GetRange(debut, fin - debut))); return; }
            int milieu = (debut + fin) / 2;
            b.Append('(');
            Equilibrer(b, termes, debut, milieu);
            b.Append(")||(");
            Equilibrer(b, termes, milieu, fin);
            b.Append(')');
        }

        static void Litteral(StringBuilder b, string texte, int debut, int fin) {
            b.Append('\'');
            for (int i = debut; i < fin; i++) {
                if (texte[i] == '\'') b.Append('\'');
                b.Append(texte[i]);
            }
            b.Append('\'');
        }

        static bool Controle(char x) { return Char.IsControl(x) || x == '\u2028' || x == '\u2029'; }

        // Écriture décimale arrondie à 15, 16 puis 17 chiffres, la première que SQLite relit à
        // l'identique (contrôle par la DLL elle-même), sinon forme exacte : toujours un réel, jamais
        // un entier, signe de zéro et infinis compris.
        string Reel(double d) {
            if (Double.IsPositiveInfinity(d)) return "1e999";
            if (Double.IsNegativeInfinity(d)) return "-1e999";
            if (Double.IsNaN(d)) return "NULL";
            if (d == 0) return BitConverter.DoubleToInt64Bits(d) < 0 ? "-0.0" : "0.0";
            int exposant;
            string chiffres = Decimales.Exacts(d, out exposant), precedent = null;
            for (int precision = 15; precision <= 17; precision++) {
                int e = exposant;
                string texte = Decimales.Ecrire(Decimales.Arrondir(chiffres, precision, ref e), e, d < 0);
                if (texte == precedent) continue;
                precedent = texte;
                if (Relu(texte, d)) return texte;
            }
            return Scripts.ReelExact(d);
        }

        // Même conversion que le jeton d'un littéral réel (sqlite3AtoF) : CAST d'un texte en REAL.
        bool Relu(string texte, double d) {
            if (relecture == null) relecture = c.Preparer("SELECT CAST(?1 AS REAL)");
            relecture.Reinitialiser();
            relecture.Lier(1, texte);
            object v = relecture.Avancer() ? relecture.LireColonne(0) : null;
            relecture.Reinitialiser();
            return v is double && BitConverter.DoubleToInt64Bits((double)v) == BitConverter.DoubleToInt64Bits(d);
        }
    }
}
}
