namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

internal sealed class OptionsImportCsv {
    public readonly string Encodage, Separateur, Table, Mode, Conflit;
    public readonly bool SansEntete, DatesFrancaises, ChaineVide, NormaliserNoms, RetirerAccents;
    public readonly bool Strict, AvecId, ViderAvant, RemplacerTable;
    public readonly bool VirguleDecimale;
    public readonly int ColonneCle;
    public readonly string[] Noms, Types, Correspondance;

    public OptionsImportCsv(IDictionary d) {
        Encodage = Choix(d, "encodage", "Auto", "UTF-8", "UTF-16", "UTF-16 LE", "UTF-16 BE", "Windows-1252");
        Separateur = LireSeparateur(Texte(d["separateur"]));
        Mode = Choix(d, "mode", "Creer", "Ajouter");
        Conflit = Choix(d, "conflit", "ToutImporter", "Arreter", "Ignorer", "Remplacer");
        Table = Texte(d["table"]);
        SansEntete = Bool(d, "sansEntete");
        DatesFrancaises = Bool(d, "datesFrancaises");
        ChaineVide = Bool(d, "chaineVide");
        RetirerAccents = Bool(d, "retirerAccents");
        NormaliserNoms = Bool(d, "normaliserNoms") || RetirerAccents;
        Strict = Bool(d, "strict");
        AvecId = Bool(d, "avecId");
        ViderAvant = Bool(d, "viderAvant");
        RemplacerTable = Bool(d, "remplacerTable");
        string decimalChoisi = Choix(d, "separateurDecimal", "", "Virgule", "Point", ",", ".");
        VirguleDecimale = decimalChoisi == ""
            ? d["virguleDecimale"] == null || Bool(d, "virguleDecimale")
            : decimalChoisi == "Virgule" || decimalChoisi == ",";
        if (d["colonneCle"] != null) {
            if (!(d["colonneCle"] is long || d["colonneCle"] is int))
                throw new ArgumentException("Indice entier attendu pour la clé primaire.");
            ColonneCle = Convert.ToInt32(d["colonneCle"]);
        }
        Noms = Liste(d["noms"]);
        Types = Liste(d["types"]);
        Correspondance = Liste(d["correspondance"]);
    }

    static string LireSeparateur(string choix) {
        if (String.IsNullOrEmpty(choix) || String.Equals(choix, "Auto", StringComparison.OrdinalIgnoreCase))
            return "Auto";
        if (String.Equals(choix, "Tabulation", StringComparison.OrdinalIgnoreCase)) return "\t";
        if (choix.Length == 1 && !"\0\r\n\"".Contains(choix) && !Char.IsSurrogate(choix[0])) return choix;
        throw new ArgumentException("Indiquez un seul caractère valide comme séparateur de champs.");
    }

    static string Texte(object valeur) {
        if (valeur != null && !(valeur is string)) throw new ArgumentException("Texte attendu dans les options CSV.");
        return (string)valeur;
    }

    static string Choix(IDictionary d, string cle, params string[] valeurs) {
        string choix = Texte(d[cle]);
        if (String.IsNullOrEmpty(choix)) return valeurs[0];
        foreach (string valeur in valeurs)
            if (String.Equals(choix, valeur, StringComparison.OrdinalIgnoreCase)) return valeur;
        throw new ArgumentException("Valeur CSV inconnue pour « " + cle + " ».");
    }

    static bool Bool(IDictionary d, string cle) {
        object valeur = d[cle];
        if (valeur == null) return false;
        if (!(valeur is bool)) throw new ArgumentException("Booléen attendu pour « " + cle + " ».");
        return (bool)valeur;
    }

    static string[] Liste(object valeur) {
        if (valeur == null) return null;
        var liste = valeur as IList;
        if (liste == null) throw new ArgumentException("Tableau attendu dans les options CSV.");
        return liste.Cast<object>().Select(Texte).ToArray();
    }
}

internal sealed class ApercuImportCsv {
    public readonly char Separateur;
    public readonly bool Virgule;
    public readonly string[] Entetes, Noms, Types;
    public readonly bool[] Alimentees;
    public bool Tronque { get; private set; }
    public readonly List<string[]> Lignes = new List<string[]>();
    public readonly List<Hashtable> Anomalies = new List<Hashtable>();
    public readonly List<Hashtable> NomsRepli = new List<Hashtable>();

    public ApercuImportCsv(SourceCsv source, OptionsImportCsv o, Action verifier) {
        Separateur = o.Separateur == "Auto" ? source.DetecterSeparateur(verifier) : o.Separateur[0];
        Virgule = o.VirguleDecimale;
        using (var csv = source.Lire(Separateur, verifier, false)) {
            if (!csv.Suivant()) throw new ArgumentException("Le fichier CSV est vide.");
            if (!o.SansEntete && csv.Erreur != null)
                throw new ArgumentException("En-tête CSV invalide : " + csv.Erreur);
            Entetes = csv.Champs.ToArray();
            if (o.SansEntete)
                for (int i = 0; i < Entetes.Length; i++) Entetes[i] = "Colonne " + (i + 1);
            var types = new int[Entetes.Length];
            Alimentees = new bool[Entetes.Length];
            int budget = 2 * 1024 * 1024;
            int cellules = 100000;
            for (int i = 0; i < 100 && (i == 0 && o.SansEntete || csv.Suivant()); i++) {
                string erreur = ErreurLigne(csv, Entetes.Length);
                if (erreur != null) Anomalies.Add(new Hashtable { {"ligne", csv.Numero}, {"motif", erreur} });
                else {
                    for (int j = 0; j < Entetes.Length; j++) {
                        string valeur = csv.Champs[j];
                        Alimentees[j] |= valeur.Length > 0;
                        types[j] = Math.Max(types[j], ValeurImportCsv.Type(valeur, Virgule, o.ChaineVide));
                    }
                }
                int afficher = Math.Min(csv.Champs.Count, cellules);
                var valeurs = new string[afficher];
                cellules -= afficher;
                Tronque |= afficher != csv.Champs.Count;
                for (int j = 0; j < afficher; j++) {
                    string valeur = csv.Champs[j];
                    int limite = Math.Min(1024, budget);
                    valeurs[j] = valeur.Length <= limite ? valeur : valeur.Substring(0, limite) + "…";
                    budget -= Math.Min(limite, valeur.Length);
                    Tronque |= valeur.Length > limite;
                }
                Lignes.Add(valeurs);
            }
            Noms = ProposerNoms(o);
            Types = types.Select(type => type == 1 ? "INTEGER" : type == 2 ? "REAL" : "TEXT").ToArray();
        }
    }

    string[] ProposerNoms(OptionsImportCsv o) {
        var noms = new string[Entetes.Length];
        var reserves = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < noms.Length; i++) {
            string nom = o.SansEntete ? "" : Entetes[i];
            if (o.NormaliserNoms) nom = Nom(nom, o.RetirerAccents);
            noms[i] = nom;
            if (nom.Length > 0 && !nom.Contains("\0")) reserves.Add(Connexion.CleNomCsv(nom));
        }

        var suffixes = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < noms.Length; i++) {
            string nom = noms[i];
            string motif;
            string repli;
            string cle = Connexion.CleNomCsv(nom);
            int suffixe;
            bool nomValide = nom.Length > 0 && !nom.Contains("\0");
            if (!nomValide) {
                motif = o.SansEntete ? "En-tête absent" : nom.Length == 0 ? "Nom vide" : "Nom invalide";
                repli = nom = "colonne_" + (i + 1);
                suffixe = 2;
            } else {
                if (!suffixes.TryGetValue(cle, out suffixe)) {
                    suffixes.Add(cle, 2);
                    continue;
                }
                motif = "Nom en double";
                repli = nom + "_" + suffixe++;
            }
            while (!reserves.Add(Connexion.CleNomCsv(repli))) repli = nom + "_" + suffixe++;
            if (nomValide) suffixes[cle] = suffixe;
            noms[i] = repli;
            NomsRepli.Add(new Hashtable { {"colonne", i + 1}, {"nom", repli}, {"motif", motif} });
        }
        return noms;
    }

    public static string ErreurLigne(LecteurCsv csv, int largeur) {
        if (csv.Erreur != null) return csv.Erreur;
        if (csv.Champs.Count == largeur) return null;
        return String.Format(CultureInfo.InvariantCulture, "{0} colonne(s) lue(s), {1} attendue(s).", csv.Champs.Count, largeur);
    }

    public static string SansAccents(string valeur) {
        var b = new StringBuilder();
        foreach (char c in valeur.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) b.Append(c);
        return b.ToString().Normalize(NormalizationForm.FormC);
    }

    public static string Nom(string valeur, bool retirerAccents) {
        if (retirerAccents) valeur = SansAccents(valeur);
        var b = new StringBuilder();
        foreach (char c in valeur.Trim()) b.Append(Char.IsLetterOrDigit(c) || c == '_' ? c : '_');
        return b.ToString();
    }

    public string JsonApercu(SourceCsv source, string nomFichier, OptionsImportCsv o) {
        string table = Nom(Path.GetFileNameWithoutExtension(nomFichier), o.RetirerAccents);
        if (String.IsNullOrEmpty(table) || table.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            table = "Import_CSV";
        return Json.Texte(new Hashtable {
            {"encodage", source.NomEncodage}, {"separateur", Separateur.ToString()}, {"taille", source.Taille},
            {"virguleDecimale", Virgule}, {"table", table}, {"entetes", Entetes}, {"noms", Noms}, {"nomsRepli", NomsRepli},
            {"types", Types}, {"lignes", Lignes}, {"anomalies", Anomalies}, {"tronque", Tronque}
        });
    }
}

internal static class ValeurImportCsv {
    static readonly CultureInfo Invariant = CultureInfo.InvariantCulture;
    static readonly NumberFormatInfo Francais = CultureInfo.GetCultureInfo("fr-FR").NumberFormat;

    static bool Reel(string texte, bool virgule, out double nombre) {
        return Double.TryParse(texte, NumberStyles.Float, virgule && texte.IndexOf(',') >= 0 ? Francais : Invariant.NumberFormat, out nombre)
            && !Double.IsNaN(nombre) && !Double.IsInfinity(nombre);
    }

    static bool ZeroInitial(string texte) {
        texte = texte.Trim();
        int i = texte.Length > 0 && (texte[0] == '-' || texte[0] == '+') ? 1 : 0;
        return texte.Length > i + 1 && texte[i] == '0' && texte[i + 1] >= '0' && texte[i + 1] <= '9';
    }

    public static int Type(string texte, bool virgule, bool chaineVide) {
        if (texte.Length == 0 && !chaineVide) return 0;
        if (ZeroInitial(texte)) return 3;
        long entier;
        if (Int64.TryParse(texte, NumberStyles.Integer, Invariant, out entier)) return 1;
        double reel;
        // Préserver les entiers trop grands au lieu de les convertir en flottants.
        if (texte.IndexOfAny(new[] { '.', ',', 'e', 'E' }) >= 0 && Reel(texte, virgule, out reel)) return 2;
        return 3;
    }

    public static bool Convertir(string texte, string type, bool virgule, OptionsImportCsv o, out object valeur) {
        valeur = texte;
        if (texte.Length == 0 && !o.ChaineVide) { valeur = null; return true; }
        DateTime date;
        if (o.DatesFrancaises && texte.Length == 10 && texte[2] == '/' && texte[5] == '/' &&
            DateTime.TryParseExact(texte, "dd/MM/yyyy", Invariant, DateTimeStyles.None, out date))
            valeur = date.ToString("yyyy-MM-dd", Invariant);
        if (type == "TEXT" || type == "ANY" || type == "LIBRE") return true;
        if (type == "BLOB") return false;
        long entier;
        if (type != "REAL" && Int64.TryParse(texte, NumberStyles.Integer, Invariant, out entier)) {
            valeur = entier;
            return true;
        }
        double reel;
        if ((type == "REAL" || type == "NUMERIC") && Reel(texte, virgule, out reel)) {
            valeur = reel;
            return true;
        }
        return type == "NUMERIC";
    }
}

internal sealed class DestinationImportCsv {
    public string Table, Creation, Insertion;
    public bool Remplacement;
    public string[] Noms, Types, Correspondance;
    public int[] Indices;
    public readonly List<string> Alertes = new List<string>();

    public string JsonPlan() {
        return Json.Texte(new Hashtable {
            {"table", Table}, {"creation", Creation}, {"remplacement", Remplacement},
            {"correspondance", Correspondance}, {"alertes", Alertes}
        });
    }
}

public sealed partial class Connexion {
    // SQLite compare les identifiants en ignorant la casse ASCII uniquement.
    internal static string CleNomCsv(string nom) {
        var b = new StringBuilder(nom.Length);
        foreach (char c in nom) b.Append(c >= 'A' && c <= 'Z' ? (char)(c + 'a' - 'A') : c);
        return b.ToString();
    }

    static string CiterCsv(string nom) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0"))
            throw new ArgumentException("Nom de table ou de colonne vide ou invalide.");
        return "\"" + nom.Replace("\"", "\"\"") + "\"";
    }

    internal string TablesCsv() {
        List<object[]> tables = N.sqlite3_libversion_number() >= 3037000
            ? Lire("PRAGMA main.table_list").Where(r => (string)r[2] == "table" || (string)r[2] == "virtual").Select(r => new[] { r[1] }).ToList()
            : Lire("SELECT name FROM main.sqlite_master WHERE type='table'");
        return Json.Texte(tables.Select(r => (string)r[0])
            .Where(n => !n.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)).OrderBy(n => n).ToArray());
    }

    internal DestinationImportCsv PlanCsv(ApercuImportCsv a, OptionsImportCsv o) {
        var p = new DestinationImportCsv { Table = o.Table };
        string cible = "main." + CiterCsv(o.Table);
        if (o.Table.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Ce nom de table est réservé à SQLite.");

        string nature = null;
        using (var rechercher = Preparer("SELECT type FROM main.sqlite_master WHERE name=? COLLATE NOCASE AND type IN ('table','view')")) {
            rechercher.Lier(1, o.Table);
            if (rechercher.Avancer()) nature = (string)rechercher.LireColonne(0);
        }
        if (o.Mode == "Creer") {
            if (nature == "view") throw new ArgumentException("Une vue utilise déjà ce nom.");
            p.Remplacement = nature != null;
            if (p.Remplacement) p.Alertes.Add("Une table utilise déjà ce nom.");
            PreparerCreationCsv(a, o, p, cible);
        } else {
            if (nature != "table") throw new ArgumentException("La table à remplir est introuvable.");
            PreparerAjoutCsv(a, o, p);
        }

        string tactique = o.Conflit == "Ignorer" ? "OR IGNORE " :
            o.Conflit == "Remplacer" ? "OR REPLACE " : "OR ABORT ";
        string insertion = "INSERT " + tactique + "INTO " + cible;
        p.Insertion = p.Noms.Length == 0 ? insertion + " DEFAULT VALUES" :
            insertion + " (" + String.Join(", ", p.Noms.Select(CiterCsv)) + ") VALUES (" +
            String.Join(", ", Enumerable.Repeat("?", p.Noms.Length)) + ")";
        return p;
    }

    static void PreparerCreationCsv(ApercuImportCsv a, OptionsImportCsv o, DestinationImportCsv p, string cible) {
        p.Noms = o.Noms ?? a.Noms;
        p.Types = o.Types ?? a.Types;
        p.Indices = Enumerable.Range(0, a.Entetes.Length).ToArray();
        if (p.Noms.Length != a.Entetes.Length || p.Types.Length != a.Entetes.Length)
            throw new ArgumentException("Donnez un nom et un type pour chaque colonne du CSV.");
        if (o.ColonneCle < 0 || o.ColonneCle > p.Noms.Length || o.AvecId && o.ColonneCle > 0)
            throw new ArgumentException("Le choix de clé primaire est invalide.");
        if (o.Strict && N.sqlite3_libversion_number() < 3037000)
            throw new ArgumentException("Les tables STRICT exigent SQLite 3.37 ou plus récent.");
        var definitions = new List<string>();
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        if (o.AvecId) {
            definitions.Add("\"id\" INTEGER PRIMARY KEY");
            utilises.Add("id");
        }
        for (int i = 0; i < p.Noms.Length; i++) {
            string cite = CiterCsv(p.Noms[i]);
            if (!utilises.Add(CleNomCsv(p.Noms[i]))) throw new ArgumentException("Nom de colonne utilisé plusieurs fois : " + p.Noms[i]);
            string type = p.Types[i];
            if (type != "INTEGER" && type != "REAL" && type != "TEXT" && type != "ANY")
                throw new ArgumentException("Type de création inconnu. Choisissez INTEGER, REAL, TEXT ou ANY.");
            if (!o.Strict && type == "ANY")
                throw new ArgumentException("Le type ANY est proposé pour les tables STRICT.");
            string cle = o.ColonneCle == i + 1 ? " NOT NULL PRIMARY KEY" : "";
            definitions.Add(cite + " " + type + cle);
        }
        p.Creation = "CREATE TABLE " + cible + " (\n  " + String.Join(",\n  ", definitions) + "\n)" + (o.Strict ? " STRICT" : "") + ";";
    }

    void PreparerAjoutCsv(ApercuImportCsv a, OptionsImportCsv o, DestinationImportCsv p) {
        string argument = "(" + CiterCsv(o.Table) + ")";
        bool strict = N.sqlite3_libversion_number() >= 3037000 &&
            Lire("PRAGMA main.table_list" + argument).Any(r => (long)r[5] != 0);
        var colonnes = Lire("PRAGMA main.table_xinfo" + argument);
        if (colonnes.Count == 0) colonnes = Lire("PRAGMA main.table_info" + argument);
        var ecrites = colonnes.Where(r => r.Length == 6 || (long)r[6] == 0).ToArray();
        p.Correspondance = o.Correspondance ?? CorrespondanceCsv(a.Entetes, ecrites);
        if (p.Correspondance.Length != a.Entetes.Length)
            throw new ArgumentException("Donnez une destination ou ignorez chaque colonne CSV.");
        var noms = new List<string>();
        var types = new List<string>();
        var indices = new List<int>();
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < p.Correspondance.Length; i++) {
            if (String.IsNullOrEmpty(p.Correspondance[i])) continue;
            string cle = CleNomCsv(p.Correspondance[i]);
            var col = ecrites.FirstOrDefault(r => CleNomCsv((string)r[1]) == cle);
            if (col == null) throw new ArgumentException("Colonne de destination non modifiable ou introuvable : " + p.Correspondance[i]);
            if (!utilises.Add(cle)) throw new ArgumentException("Une colonne de destination est associée plusieurs fois : " + col[1]);
            string type = AffiniteCsv((string)col[2], strict);
            string declare = (string)col[2];
            string propose = a.Types[i];
            bool incompatible = type == "BLOB" || type == "INTEGER" && propose != "INTEGER" ||
                (type == "REAL" || type == "NUMERIC") && propose == "TEXT";
            if (incompatible && a.Alimentees[i])
                p.Alertes.Add(a.Entetes[i] + " (" + propose + ") → " + col[1] + " (" + declare + "). Vérifiez les valeurs.");
            noms.Add((string)col[1]);
            types.Add(type);
            indices.Add(i);
        }
        foreach (var col in ecrites)
            if ((long)col[3] != 0 && col[4] == null && !utilises.Contains(CleNomCsv((string)col[1])))
                p.Alertes.Add("Aucune valeur ni valeur par défaut pour la colonne obligatoire « " + col[1] + " ».");
        p.Noms = noms.ToArray();
        p.Types = types.ToArray();
        p.Indices = indices.ToArray();
    }

    internal string ColonnesCsv(string table) {
        string argument = "(" + CiterCsv(table) + ")";
        var colonnes = Lire("PRAGMA main.table_xinfo" + argument);
        if (colonnes.Count == 0) colonnes = Lire("PRAGMA main.table_info" + argument);
        return Json.Texte(colonnes.Where(r => r.Length == 6 || (long)r[6] == 0)
            .Select(r => new Hashtable { {"nom", r[1]}, {"type", r[2]} }));
    }

    static string[] CorrespondanceCsv(string[] entetes, object[][] colonnes) {
        var resultat = new string[entetes.Length];
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        var noms = colonnes.Select(r => (string)r[1]).ToDictionary(CleNomCsv, StringComparer.Ordinal);
        for (int i = 0; i < entetes.Length; i++) {
            string cle = CleNomCsv(entetes[i]);
            string nom;
            if (noms.TryGetValue(cle, out nom) && utilises.Add(cle)) resultat[i] = nom;
        }
        Func<string, string>[] normalisations = {
            s => s, ApercuImportCsv.SansAccents, s => ApercuImportCsv.Nom(s, true)
        };
        foreach (var normaliser in normalisations) {
            for (int i = 0; i < entetes.Length; i++) {
                if (resultat[i] != null) continue;
                string entete = entetes[i].Trim();
                string cle = normaliser(entete);
                var candidats = noms.Values.Where(n =>
                    String.Equals(normaliser(n), cle, StringComparison.OrdinalIgnoreCase)).ToArray();
                if (candidats.Length == 1 && utilises.Add(CleNomCsv(candidats[0]))) resultat[i] = candidats[0];
            }
        }
        return resultat;
    }

    static string AffiniteCsv(string type, bool strict) {
        type = type.ToUpperInvariant();
        if (strict) return type == "INT" ? "INTEGER" : type;
        if (type.Contains("INT")) return "INTEGER";
        if (type.Contains("CHAR") || type.Contains("CLOB") || type.Contains("TEXT")) return "TEXT";
        if (type == "" || type.Contains("BLOB")) return "LIBRE";
        if (type.Contains("REAL") || type.Contains("FLOA") || type.Contains("DOUB")) return "REAL";
        return "NUMERIC";
    }
}
}
