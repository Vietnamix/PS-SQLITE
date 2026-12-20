namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

// Propriétés des objets et de la base (F-062, F-164). Les lectures courtes passent par la file
// de la session de la base ; le comptage et la taille par dbstat, qui parcourent toutes les pages
// d'un objet, s'exécutent sur une connexion enfant (OuvrirRequete) pour ne jamais bloquer
// l'explorateur. Aucune écriture, aucun PRAGMA qui modifie un réglage.
public static class Proprietes {
    // Réservé aux tests : fait comme si la DLL n'avait pas le module dbstat.
    public static bool SimulerSansDbstat;

    static readonly ConcurrentDictionary<string, MesurePropriete> enCours =
        new ConcurrentDictionary<string, MesurePropriete>();

    internal static bool Inscrire(string travail, MesurePropriete mesure) { return enCours.TryAdd(travail, mesure); }
    internal static void Retirer(string travail) { MesurePropriete m; enCours.TryRemove(travail, out m); }
    public static bool EnCours(string travail) { return travail != null && enCours.ContainsKey(travail); }

    public static bool Interrompre(string travail) {
        MesurePropriete mesure;
        if (travail == null || !enCours.TryGetValue(travail, out mesure)) return false;
        mesure.Interrompre();
        return true;
    }
}

// Interruption sans fenêtre perdue : le drapeau est posé avant d'interrompre la connexion
// enfant, et le travail le relit au moment où il démarre sur le thread de cette connexion.
internal sealed class MesurePropriete {
    readonly object verrou = new object();
    Session enfant;
    bool annule;
    public bool Annule { get { lock (verrou) return annule; } }
    public void Attacher(Session s) { lock (verrou) enfant = s; }
    public void Interrompre() {
        Session s;
        lock (verrou) { annule = true; s = enfant; }
        if (s != null) s.Interrompre();
    }
}

// Objet de sqlite_master retrouvé par son nom, avec sa nature telle que l'explorateur la présente.
internal sealed class ObjetPropriete {
    public string Type, Nom, Table, Sql, Nature, Module, Parent;
}

public sealed partial class Session {
    public string ProprietesObjet(string type, string nom) {
        return Planifier(c => c.ProprietesObjet(type, nom)).GetAwaiter().GetResult();
    }

    public string ProprietesBase() {
        return Planifier(c => c.ProprietesBase(Chemin, LectureSeule)).GetAwaiter().GetResult();
    }

    // Comptage (mesure « lignes ») ou taille par dbstat (mesure « taille ») sur une connexion
    // enfant ouverte dans le même mode que la base. Elle est interrompue et fermée avec la base.
    public string MesurerPropriete(string mesure, string type, string nom, string travail) {
        var chrono = Stopwatch.StartNew();
        var suivi = new MesurePropriete();
        if (!Proprietes.Inscrire(travail, suivi)) throw new InvalidOperationException("Cette mesure est déjà en cours.");
        Session enfant = null;
        try {
            try { enfant = OuvrirRequete(); }
            catch (InvalidOperationException) { return MesureInterrompue(mesure, chrono, "Base fermée."); }
            suivi.Attacher(enfant);
            Task<string> travailEnfant;
            try {
                travailEnfant = enfant.Planifier(c => {
                    if (suivi.Annule) throw new ErreurSql(9, "Requête interrompue.", -1);
                    return c.MesurerPropriete(mesure, type, nom);
                });
            } catch (InvalidOperationException) { return MesureInterrompue(mesure, chrono, "Base fermée."); }
            try { return travailEnfant.GetAwaiter().GetResult(); }
            catch (ErreurSql e) {
                if (e.Code != 9) throw;
                return MesureInterrompue(mesure, chrono, null);
            }
        } finally {
            Proprietes.Retirer(travail);
            if (enfant != null) FermerRequete(enfant.Id);
        }
    }

    static string MesureInterrompue(string mesure, Stopwatch chrono, string motif) {
        var r = new Hashtable {{"mesure", mesure}, {"interrompu", true}, {"dureeMs", chrono.ElapsedMilliseconds}};
        if (motif != null) r["motif"] = motif;
        return Json.Texte(r);
    }
}

public sealed partial class Connexion {
    static readonly string[] TypesPropriete = {"table", "view", "index", "trigger", "systeme"};
    // Le catalogue est désigné par son nom historique, compris par toutes les versions.
    const string Catalogue = "sqlite_master";

    List<object[]> LireProprietes(string sql, params object[] valeurs) {
        var lignes = new List<object[]>();
        Parcourir(sql, null, valeurs, Int32.MaxValue,
            delegate { lignes.Clear(); },
            delegate(IntPtr st, int n) {
                object[] r = new object[n];
                for (int i = 0; i < n; i++) r[i] = Colonne(st, i);
                lignes.Add(r);
            });
        return lignes;
    }

    static bool EstNomSchema(string nom) {
        return String.Equals(nom, Catalogue, StringComparison.OrdinalIgnoreCase);
    }

    static void ControlerPropriete(string type, string nom) {
        if (Array.IndexOf(TypesPropriete, type) < 0) throw new ArgumentException("Type d'objet inconnu : " + type);
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0")) throw new ArgumentException("Nom d'objet attendu.");
    }

    // null si l'objet n'existe plus sous ce nom ou n'est plus du type demandé.
    ObjetPropriete ResoudrePropriete(string type, string nom, out string avis) {
        avis = null;
        if (type == "systeme" && EstNomSchema(nom))
            return new ObjetPropriete {Type = "table", Nom = Catalogue, Table = Catalogue, Nature = "schema"};
        var lignes = LireProprietes("SELECT type,name,tbl_name,sql FROM main.sqlite_master WHERE name=?", nom);
        if (lignes.Count == 0) return null;
        var r = lignes[0];
        string reel = (string)r[0];
        string attendu = type == "systeme" ? "table" : type;
        if (reel != attendu) {
            avis = reel;
            return null;
        }
        var o = new ObjetPropriete {Type = reel, Nom = (string)r[1], Table = (string)r[2], Sql = r[3] as string, Nature = reel};
        if (reel == "table") {
            string sql = o.Sql ?? "";
            if (o.Nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)) o.Nature = "systeme";
            else if (Virtuelle(sql)) {
                o.Nature = "virtuelle";
                var m = Regex.Match(Neutraliser(sql), @"\bUSING\s+([A-Za-z_][A-Za-z0-9_]*)", RegexOptions.IgnoreCase);
                if (m.Success) o.Module = m.Groups[1].Value.ToLowerInvariant();
            } else {
                o.Parent = ParentAuxiliaire(o.Nom);
                if (o.Parent != null) o.Nature = "auxiliaire";
            }
        }
        return o;
    }

    // Table auxiliaire d'une table virtuelle : même règle de nommage que l'explorateur.
    string ParentAuxiliaire(string nom) {
        foreach (var v in Lire("SELECT name,sql FROM main.sqlite_master WHERE type='table'")) {
            string parent = (string)v[0];
            if (!Virtuelle(v[1]) || nom.Length <= parent.Length + 1) continue;
            if (nom.StartsWith(parent + "_", StringComparison.OrdinalIgnoreCase) &&
                Array.IndexOf(SuffixesAuxiliaires, nom.Substring(parent.Length + 1).ToLowerInvariant()) >= 0) return parent;
        }
        return null;
    }

    static string Disparu(string type, string nom, string avis) {
        string message = avis == null
            ? "« " + nom + " » n’existe plus dans la base : il a été renommé ou supprimé depuis l’ouverture de ce document. Actualisez l’explorateur."
            : "« " + nom + " » désigne maintenant un objet d’un autre type (" + avis + ") : l’objet d’origine a été remplacé. Actualisez l’explorateur.";
        return Json.Texte(new Hashtable {{"disparu", true}, {"nom", nom}, {"type", type}, {"message", message}});
    }

    // STRICT et WITHOUT ROWID sont des options placées après la parenthèse fermante du CREATE TABLE.
    static Hashtable OptionsCreate(string sql) {
        string neutre = Neutraliser(sql ?? "");
        int fin = neutre.LastIndexOf(')');
        string suite = fin >= 0 ? neutre.Substring(fin + 1) : "";
        return new Hashtable {
            {"strict", Regex.IsMatch(suite, @"\bSTRICT\b", RegexOptions.IgnoreCase)},
            {"sansRowid", Regex.IsMatch(suite, @"\bWITHOUT\s+ROWID\b", RegexOptions.IgnoreCase)}
        };
    }

    bool TableExiste(string nom) {
        return LireProprietes("SELECT 1 FROM main.sqlite_master WHERE type='table' AND name=?", nom).Count > 0;
    }

    // Présence du module dbstat : on prépare une lecture vide. Une table utilisateur nommée dbstat
    // masquerait le module : elle est traitée comme une absence.
    internal bool DbstatPresent() {
        if (Proprietes.SimulerSansDbstat || TableExiste("dbstat")) return false;
        try { Lire("SELECT name FROM dbstat LIMIT 0"); return true; }
        catch (ErreurSql e) { if (e.Code == 9) throw; return false; }
    }

    // Arbres B de l'objet pour dbstat : la table et ses index, les tables auxiliaires d'une table
    // virtuelle, l'index lui-même. Une vue et un déclencheur n'ont aucun stockage propre.
    List<Hashtable> ArbresPropriete(ObjetPropriete o) {
        var arbres = new List<Hashtable>();
        if (o.Nature == "schema") {
            arbres.Add(new Hashtable {{"nom", Catalogue}, {"role", "table"}});
            return arbres;
        }
        if (o.Type == "index") {
            arbres.Add(new Hashtable {{"nom", o.Nom}, {"role", "index"}});
            return arbres;
        }
        if (o.Type != "table") return arbres;
        var tables = new List<string>();
        if (o.Nature == "virtuelle") {
            foreach (var r in Lire("SELECT name FROM main.sqlite_master WHERE type='table' ORDER BY name")) {
                string t = (string)r[0];
                if (t.Length > o.Nom.Length + 1 && t.StartsWith(o.Nom + "_", StringComparison.OrdinalIgnoreCase) &&
                    Array.IndexOf(SuffixesAuxiliaires, t.Substring(o.Nom.Length + 1).ToLowerInvariant()) >= 0) tables.Add(t);
            }
        } else tables.Add(o.Nom);
        foreach (string t in tables) {
            arbres.Add(new Hashtable {{"nom", t}, {"role", o.Nature == "virtuelle" ? "auxiliaire" : "table"}});
            foreach (var r in LireProprietes("SELECT name FROM main.sqlite_master WHERE type='index' AND tbl_name=? COLLATE NOCASE ORDER BY name", t))
                arbres.Add(new Hashtable {{"nom", r[0]}, {"role", "index"}});
        }
        return arbres;
    }

    // Estimation par sqlite_stat1 : le premier entier de « stat » est le nombre de lignes de
    // l'arbre analysé. Pour une table, on retient le plus grand (un index partiel en compte moins).
    Hashtable EstimationPropriete(ObjetPropriete o) {
        var r = new Hashtable {{"analyse", TableExiste("sqlite_stat1")}, {"stat4", TableExiste("sqlite_stat4")},
                               {"estimation", null}, {"index", null}, {"applicable", true}};
        bool applicable = o.Type == "index" || (o.Type == "table" && o.Nature != "virtuelle" && o.Nature != "schema");
        if (!applicable) { r["applicable"] = false; return r; }
        if (!(bool)r["analyse"]) return r;
        string table = o.Type == "index" ? o.Table : o.Nom;
        long meilleur = -1;
        foreach (var l in LireProprietes("SELECT idx,stat FROM main.sqlite_stat1 WHERE tbl=? COLLATE NOCASE", table)) {
            string idx = l[0] as string;
            if (o.Type == "index" && !String.Equals(idx, o.Nom, StringComparison.OrdinalIgnoreCase)) continue;
            var m = Regex.Match(Convert.ToString(l[1]) ?? "", @"^\s*(\d+)");
            long n;
            if (!m.Success || !Int64.TryParse(m.Groups[1].Value, out n)) continue;
            if (n > meilleur) { meilleur = n; r["index"] = idx; }
        }
        if (meilleur >= 0) r["estimation"] = meilleur;
        return r;
    }

    public string ProprietesObjet(string type, string nom) {
        var chrono = Stopwatch.StartNew();
        ControlerPropriete(type, nom);
        string avis;
        var o = ResoudrePropriete(type, nom, out avis);
        if (o == null) return Disparu(type, nom, avis);
        var resultat = new Hashtable {
            {"nom", o.Nom}, {"type", type}, {"nature", o.Nature}, {"typeSqlite", o.Type}, {"schema", "main"},
            {"table", o.Type == "index" || o.Type == "trigger" ? o.Table : null}, {"parent", o.Parent},
            {"sql", o.Sql}, {"version", N.VersionTexte}
        };
        string id = Identifiant(o.Nom);

        // Options de table : liste des tables de SQLite depuis 3.37 (InfoTable, dans Catalogue.cs),
        // sinon lecture du CREATE. Le catalogue, sans CREATE, n'a pas d'options à montrer.
        if (o.Type == "table" && o.Nature != "schema") {
            var options = OptionsCreate(o.Sql);
            string source = "create";
            object[] liste = N.Version >= 3037000 ? InfoTable(o.Nom) : null;
            if (liste != null && liste.Length >= 6) {
                options["sansRowid"] = liste[4] is long && (long)liste[4] != 0;
                options["strict"] = liste[5] is long && (long)liste[5] != 0;
                source = "liste";
            }
            bool auto = o.Nature != "virtuelle" && Regex.IsMatch(Neutraliser(o.Sql ?? ""), @"\bAUTOINCREMENT\b", RegexOptions.IgnoreCase);
            options["autoincrement"] = auto;
            options["sequence"] = null;
            if (auto && TableExiste("sqlite_sequence")) {
                var seq = LireProprietes("SELECT seq FROM main.sqlite_sequence WHERE name=?", o.Nom);
                if (seq.Count > 0) options["sequence"] = seq[0][0];
            }
            options["virtuelle"] = o.Nature == "virtuelle";
            options["module"] = o.Module;
            options["source"] = source;
            resultat["options"] = options;
        }

        // Structure résumée. Une vue dont une table a disparu ne se décrit plus : on le dit
        // dans la section sans perdre le reste du document.
        var structure = new Hashtable();
        try { Structure(o, id, structure); }
        catch (ErreurSql e) {
            if (e.Code == 9) throw;
            structure["erreur"] = e.Message;
        }
        resultat["structure"] = structure;

        resultat["lignes"] = EstimationPropriete(o);
        resultat["comptable"] = o.Type == "table" || o.Type == "view";
        var arbres = ArbresPropriete(o);
        resultat["stockage"] = arbres.Count > 0;
        resultat["dbstat"] = DbstatPresent();
        resultat["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(resultat);
    }

    void Structure(ObjetPropriete o, string id, Hashtable structure) {
        if (o.Type == "table" || o.Type == "view") {
            int colonnes = 0, generees = 0, cachees = 0;
            foreach (var r in InfosColonnes(id)) {
                long cache = r.Length > 6 && r[6] is long ? (long)r[6] : 0L;
                if (cache == 1) { cachees++; continue; }
                colonnes++;
                if (cache == 2 || cache == 3) generees++;
            }
            structure["colonnes"] = colonnes;
            structure["generees"] = generees;
            structure["cachees"] = cachees;
            if (o.Type == "table") {
                int index = 0, automatiques = 0;
                foreach (var r in Lire("PRAGMA main.index_list(" + id + ")")) {
                    index++;
                    string origine = r.Length > 3 ? r[3] as string : null;
                    if (origine != null && origine != "c") automatiques++;
                }
                structure["index"] = index;
                structure["indexAutomatiques"] = automatiques;
                structure["clesEtrangeres"] = Lire("PRAGMA main.foreign_key_list(" + id + ")").Select(r => r[0]).Distinct().Count();
            }
            structure["declencheurs"] = LireProprietes(
                "SELECT count(*) FROM main.sqlite_master WHERE type='trigger' AND tbl_name=? COLLATE NOCASE", o.Nom)[0][0];
        } else if (o.Type == "index") {
            var info = LireProprietes("SELECT sql FROM main.sqlite_master WHERE type='index' AND name=?", o.Nom);
            string sql = info.Count > 0 ? info[0][0] as string : null;
            string neutre = Neutraliser(sql ?? "");
            structure["colonnes"] = Lire("PRAGMA main.index_info(" + id + ")").Count;
            structure["unique"] = Regex.IsMatch(neutre, @"^\s*CREATE\s+UNIQUE\b", RegexOptions.IgnoreCase);
            structure["partiel"] = Regex.IsMatch(neutre, @"\bWHERE\b", RegexOptions.IgnoreCase);
            structure["automatique"] = sql == null;
        } else if (o.Type == "trigger") {
            var d = Declencheur(new object[] {"trigger", o.Nom, o.Table, o.Sql});
            structure["moment"] = d["moment"];
            structure["evenement"] = d["evenement"];
        }
    }

    // Exécutée sur la connexion enfant : count(*) ou somme des pages par dbstat.
    internal string MesurerPropriete(string mesure, string type, string nom) {
        var chrono = Stopwatch.StartNew();
        ControlerPropriete(type, nom);
        if (mesure != "lignes" && mesure != "taille") throw new ArgumentException("Mesure inconnue : " + mesure);
        string avis;
        var o = ResoudrePropriete(type, nom, out avis);
        if (o == null) return Disparu(type, nom, avis);
        var resultat = new Hashtable {{"mesure", mesure}, {"nom", o.Nom}};
        if (mesure == "lignes") {
            if (o.Type != "table" && o.Type != "view") throw new ArgumentException("Seules les tables et les vues se comptent.");
            string cible = o.Nature == "schema" ? "main.sqlite_master" : "main." + Identifiant(o.Nom);
            resultat["nombre"] = Lire("SELECT count(*) FROM " + cible)[0][0];
            resultat["dureeMs"] = chrono.ElapsedMilliseconds;
            return Json.Texte(resultat);
        }
        if (!DbstatPresent()) {
            resultat["disponible"] = false;
            resultat["dureeMs"] = chrono.ElapsedMilliseconds;
            return Json.Texte(resultat);
        }
        var arbres = ArbresPropriete(o);
        resultat["disponible"] = true;
        long pages = 0, octets = 0, debordement = 0, utile = 0, libre = 0;
        if (arbres.Count > 0) {
            var parNom = new Dictionary<string, Hashtable>(StringComparer.OrdinalIgnoreCase);
            foreach (var a in arbres) {
                a["pages"] = 0L; a["octets"] = 0L; a["debordement"] = 0L;
                parNom[(string)a["nom"]] = a;
            }
            string marques = String.Join(",", arbres.Select(a => "?"));
            var valeurs = arbres.Select(a => (object)(string)a["nom"]).ToArray();
            // Une seule lecture groupée. dbstat nomme le catalogue selon la version de SQLite : on le
            // reconnaît comme le seul arbre absent de sqlite_master, ce qui oblige à parcourir toute la base.
            string sql = o.Nature == "schema"
                ? "SELECT ?,pagetype,count(*),sum(pgsize),sum(payload),sum(unused) FROM dbstat " +
                  "WHERE name NOT IN (SELECT name FROM main.sqlite_master) GROUP BY pagetype"
                : "SELECT name,pagetype,count(*),sum(pgsize),sum(payload),sum(unused) FROM dbstat " +
                  "WHERE name IN (" + marques + ") GROUP BY name,pagetype";
            foreach (var r in LireProprietes(sql, valeurs)) {
                Hashtable a;
                if (!parNom.TryGetValue((string)r[0], out a)) continue;
                long n = Convert.ToInt64(r[2]), taille = r[3] == null ? 0 : Convert.ToInt64(r[3]);
                a["pages"] = (long)a["pages"] + n;
                a["octets"] = (long)a["octets"] + taille;
                if ((r[1] as string) == "overflow") a["debordement"] = (long)a["debordement"] + n;
                pages += n; octets += taille;
                if ((r[1] as string) == "overflow") debordement += n;
                utile += r[4] == null ? 0 : Convert.ToInt64(r[4]);
                libre += r[5] == null ? 0 : Convert.ToInt64(r[5]);
            }
        }
        long total = Convert.ToInt64(Lire("PRAGMA page_count")[0][0]);
        resultat["pages"] = pages;
        resultat["octets"] = octets;
        resultat["debordement"] = debordement;
        resultat["utile"] = utile;
        resultat["libre"] = libre;
        resultat["pagesBase"] = total;
        resultat["part"] = total > 0 ? (double)pages / total : 0.0;
        resultat["arbres"] = arbres;
        resultat["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(resultat);
    }

    static Hashtable FichierPropriete(string chemin) {
        var f = new FileInfo(chemin);
        return new Hashtable {{"chemin", chemin}, {"present", f.Exists}, {"octets", f.Exists ? (object)f.Length : null}};
    }

    // Pragmas de lecture seulement, tous sans argument : aucun ne modifie la base ni la connexion.
    static readonly string[] PragmasBase = {
        "page_size", "page_count", "freelist_count", "encoding", "journal_mode", "auto_vacuum", "user_version",
        "application_id", "schema_version", "data_version", "foreign_keys", "synchronous", "cache_size"
    };

    public string ProprietesBase(string chemin, bool lectureSeule) {
        var chrono = Stopwatch.StartNew();
        var options = new Hashtable();
        foreach (string p in PragmasBase) {
            var l = Lire("PRAGMA " + p);
            options[p] = l.Count > 0 && l[0].Length > 0 ? l[0][0] : null;
        }
        object taille = null;
        if (options["page_size"] is long && options["page_count"] is long)
            taille = (long)options["page_size"] * (long)options["page_count"];
        options["tailleCalculee"] = taille;
        var fichier = new FileInfo(chemin);
        var resultat = new Hashtable {
            {"chemin", chemin}, {"nom", fichier.Name}, {"fichier", FichierPropriete(chemin)},
            {"wal", FichierPropriete(chemin + "-wal")}, {"shm", FichierPropriete(chemin + "-shm")}, {"journal", FichierPropriete(chemin + "-journal")},
            {"lectureSeule", lectureSeule}, {"lectureSeuleSqlite", LectureSeule},
            {"fichierLectureSeule", fichier.Exists && fichier.IsReadOnly},
            {"sqlite", N.VersionAffichee}, {"version", N.VersionTexte}, {"simulee", N.Simulee},
            {"options", options}, {"dureeMs", chrono.ElapsedMilliseconds}
        };
        return Json.Texte(resultat);
    }
}
}
