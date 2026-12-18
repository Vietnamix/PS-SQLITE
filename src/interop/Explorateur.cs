namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

public sealed partial class Session {
    public string SchemaComplements() { return Planifier(c => c.SchemaComplements()).GetAwaiter().GetResult(); }
    public string DetailObjet(string nom) { return Planifier(c => c.DetailObjet(nom)).GetAwaiter().GetResult(); }
}

// Explorateur d'objets : catégories absentes de /api/schema et détail chargé à l'ouverture d'un nœud.
// Seulement sqlite_master et des PRAGMA disponibles bien avant la 3.23 (voir docs\COMPATIBILITE.md).
public sealed partial class Connexion {
    static readonly string[] TablesSysteme = {"sqlite_sequence","sqlite_stat1","sqlite_stat2","sqlite_stat3","sqlite_stat4"};
    static readonly string[] SuffixesAuxiliaires =
        {"data","idx","content","docsize","config","segments","segdir","stat","node","rowid","parent"};

    // Remplace littéraux, identifiants cités et commentaires par des espaces de même longueur :
    // les mots-clés se cherchent alors sans faux positifs et les positions restent valables.
    internal static string Neutraliser(string sql) {
        var b = new StringBuilder(sql);
        int i = 0;
        while (i < sql.Length) {
            char c = sql[i];
            int fin = -1;
            if (c == '\'' || c == '"' || c == '\x60') {
                int j = i + 1;
                while (j < sql.Length) {
                    if (sql[j] == c) {
                        if (j + 1 < sql.Length && sql[j+1] == c) { j += 2; continue; }
                        break;
                    }
                    j++;
                }
                fin = Math.Min(j, sql.Length - 1);
            } else if (c == '[') {
                int j = sql.IndexOf(']', i + 1);
                fin = j < 0 ? sql.Length - 1 : j;
            } else if (c == '-' && i + 1 < sql.Length && sql[i+1] == '-') {
                int j = sql.IndexOf('\n', i);
                fin = j < 0 ? sql.Length - 1 : j - 1;
            } else if (c == '/' && i + 1 < sql.Length && sql[i+1] == '*') {
                int j = sql.IndexOf("*/", i + 2, StringComparison.Ordinal);
                fin = j < 0 ? sql.Length - 1 : j + 1;
            }
            if (fin < 0) { i++; continue; }
            for (int k = i; k <= fin; k++) if (b[k] != '\n' && b[k] != '\r') b[k] = ' ';
            i = fin + 1;
        }
        return b.ToString();
    }

    static bool Virtuelle(object sql) {
        return sql is string && Regex.IsMatch(Neutraliser((string)sql), @"^\s*CREATE\s+VIRTUAL\s+TABLE\b", RegexOptions.IgnoreCase);
    }

    static string Litteral(string texte) { return "'" + texte.Replace("'", "''") + "'"; }

    static string SansCitation(string nom) {
        if (nom.Length >= 2) {
            char a = nom[0], z = nom[nom.Length - 1];
            if ((a == '"' && z == '"') || (a == '\x60' && z == '\x60'))
                return nom.Substring(1, nom.Length - 2).Replace(new string(a, 2), new string(a, 1));
            if (a == '[' && z == ']') return nom.Substring(1, nom.Length - 2);
        }
        return nom;
    }

    object Compter(string nom) {
        try { return Lire("SELECT count(*) FROM main." + Identifiant(nom))[0][0]; }
        catch (ErreurSql e) { if (e.Code == 9) throw; return null; }
    }

    static Hashtable Declencheur(object[] r) {
        string sql = Neutraliser(r[3] as string ?? "");
        var debut = Regex.Match(sql, @"\bTRIGGER\b", RegexOptions.IgnoreCase);
        string suite = debut.Success ? sql.Substring(debut.Index + debut.Length) : sql;
        var evenement = Regex.Match(suite, @"\b(DELETE|INSERT|UPDATE)\b", RegexOptions.IgnoreCase);
        var moment = Regex.Match(evenement.Success ? suite.Substring(0, evenement.Index) : suite,
                                 @"\b(BEFORE|AFTER|INSTEAD\s+OF)\b", RegexOptions.IgnoreCase);
        return new Hashtable {
            {"nom", r[1]}, {"table", r[2]},
            {"moment", moment.Success ? Regex.Replace(moment.Value.ToUpperInvariant(), @"\s+", " ") : "BEFORE"},
            {"evenement", evenement.Success ? evenement.Value.ToUpperInvariant() : null}
        };
    }

    public string SchemaComplements() {
        var objets = Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_master ORDER BY name COLLATE NOCASE");
        var systeme = new List<Hashtable> { new Hashtable {{"nom","sqlite_master"},{"nombre",null}} };
        foreach (var r in objets)
            if ((string)r[0] == "table" && Array.IndexOf(TablesSysteme, ((string)r[1]).ToLowerInvariant()) >= 0)
                systeme.Add(new Hashtable {{"nom", r[1]}, {"nombre", Compter((string)r[1])}});
        var tables = objets.Where(r => (string)r[0] == "table").Select(r => (string)r[1]).ToList();
        var virtuelles = new List<Hashtable>();
        foreach (var r in objets.Where(r => (string)r[0] == "table" && Virtuelle(r[3]))) {
            string nom = (string)r[1];
            var module = Regex.Match(Neutraliser((string)r[3]), @"\bUSING\s+([A-Za-z_][A-Za-z0-9_]*)", RegexOptions.IgnoreCase);
            var auxiliaires = tables.Where(t => t.Length > nom.Length + 1 &&
                t.StartsWith(nom + "_", StringComparison.OrdinalIgnoreCase) &&
                Array.IndexOf(SuffixesAuxiliaires, t.Substring(nom.Length + 1).ToLowerInvariant()) >= 0).ToList();
            virtuelles.Add(new Hashtable {
                {"nom", nom}, {"module", module.Success ? module.Groups[1].Value.ToLowerInvariant() : null},
                {"auxiliaires", auxiliaires}
            });
        }
        // Les index automatiques (sql NULL) apparaissent sous leur table, pas dans le dossier Index.
        var index = objets.Where(r => (string)r[0] == "index" && r[3] is string).Select(r => new Hashtable {
            {"nom", r[1]}, {"table", r[2]},
            {"unique", Regex.IsMatch(Neutraliser((string)r[3]), @"^\s*CREATE\s+UNIQUE\b", RegexOptions.IgnoreCase)},
            {"partiel", Regex.IsMatch(Neutraliser((string)r[3]), @"\bWHERE\b", RegexOptions.IgnoreCase)}
        }).ToList();
        var declencheurs = objets.Where(r => (string)r[0] == "trigger").Select(r => Declencheur(r)).ToList();
        return Json.Texte(new Hashtable {
            {"systeme", systeme}, {"virtuelles", virtuelles}, {"index", index}, {"declencheurs", declencheurs}
        });
    }

    // Contraintes CHECK lues dans le CREATE TABLE : analyse lexicale, ni exécution ni vérification.
    static List<Hashtable> Verifications(string sql) {
        var resultat = new List<Hashtable>();
        string neutre = Neutraliser(sql);
        foreach (Match m in Regex.Matches(neutre, @"\bCHECK\s*\(", RegexOptions.IgnoreCase)) {
            int debut = m.Index + m.Length, profondeur = 1, i = debut;
            while (i < neutre.Length && profondeur > 0) {
                if (neutre[i] == '(') profondeur++;
                else if (neutre[i] == ')') profondeur--;
                i++;
            }
            if (profondeur != 0) continue;
            string expression = sql.Substring(debut, i - 1 - debut).Trim();
            var nom = Regex.Match(sql.Substring(0, m.Index),
                @"\bCONSTRAINT\s+(""(?:[^""]|"""")*""|\[[^\]]*\]|\x60[^\x60]*\x60|[^\s,()]+)\s*$", RegexOptions.IgnoreCase);
            resultat.Add(new Hashtable {
                {"type", "CHECK"}, {"nom", nom.Success ? SansCitation(nom.Groups[1].Value) : null},
                {"definition", "CHECK (" + expression + ")"}
            });
        }
        return resultat;
    }

    public string DetailObjet(string nom) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0")) throw new ArgumentException("Nom d'objet attendu.");
        var lignes = Lire("SELECT type,sql FROM main.sqlite_master WHERE type IN ('table','view') AND name=" + Litteral(nom));
        if (lignes.Count == 0) throw new ArgumentException("Objet introuvable. Actualisez le schéma.");
        string type = (string)lignes[0][0], sql = lignes[0][1] as string ?? "";
        bool table = type == "table";
        string id = Identifiant(nom);

        var colonnes = new List<Hashtable>();
        var primaire = new SortedDictionary<long,string>();
        foreach (var r in InfosColonnes(id)) {
            long cache = r[6] is long ? (long)r[6] : 0L;
            if (cache == 1) continue;
            long rang = r[5] is long ? (long)r[5] : 0L;
            if (rang > 0) primaire[rang] = (string)r[1];
            colonnes.Add(new Hashtable {
                {"nom", r[1]}, {"type", r[2]}, {"nonNul", r[3] is long && (long)r[3] != 0}, {"defaut", r[4]},
                {"primaire", rang}, {"generee", cache == 2 ? "VIRTUAL" : cache == 3 ? "STORED" : null},
                {"autoincrement", false}
            });
        }
        // AUTOINCREMENT n'existe que sur une INTEGER PRIMARY KEY seule.
        if (table && primaire.Count == 1 && Regex.IsMatch(Neutraliser(sql), @"\bAUTOINCREMENT\b", RegexOptions.IgnoreCase))
            foreach (var c in colonnes) if ((long)c["primaire"] == 1) c["autoincrement"] = true;

        var etrangeres = new List<Hashtable>();
        var index = new List<Hashtable>();
        var contraintes = new List<Hashtable>();
        if (table) {
            foreach (var g in Lire("PRAGMA main.foreign_key_list(" + id + ")").GroupBy(r => (long)r[0]).OrderBy(g => g.Key)) {
                var l = g.OrderBy(r => (long)r[1]).ToList();
                etrangeres.Add(new Hashtable {
                    {"table", l[0][2]}, {"de", l.Select(r => r[3]).ToList()}, {"vers", l.Select(r => r[4]).ToList()},
                    {"surMaj", l[0][5]}, {"surSuppr", l[0][6]}
                });
            }
            var sqlIndex = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            foreach (var r in Lire("SELECT name,sql FROM main.sqlite_master WHERE type='index' AND tbl_name=" +
                                   Litteral(nom) + " COLLATE NOCASE"))
                sqlIndex[(string)r[0]] = r[1] as string;
            foreach (var r in Lire("PRAGMA main.index_list(" + id + ")")) {
                string nomIndex = (string)r[1];
                string origine = r.Length > 3 ? r[3] as string : null;
                var cols = new List<string>();
                foreach (var x in Lire("PRAGMA main.index_xinfo(" + Identifiant(nomIndex) + ")")) {
                    if (!(x[5] is long) || (long)x[5] == 0) continue;
                    string c = x[2] as string ?? "(expression)";
                    if (x[3] is long && (long)x[3] != 0) c += " DESC";
                    if (x[4] is string && !String.Equals((string)x[4], "BINARY", StringComparison.OrdinalIgnoreCase)) c += " COLLATE " + x[4];
                    cols.Add(c);
                }
                string definition;
                sqlIndex.TryGetValue(nomIndex, out definition);
                index.Add(new Hashtable {
                    {"nom", nomIndex}, {"table", nom}, {"unique", r[2] is long && (long)r[2] != 0}, {"origine", origine},
                    {"partiel", r.Length > 4 && r[4] is long && (long)r[4] != 0}, {"colonnes", cols},
                    {"automatique", definition == null}
                });
                if (origine == "u")
                    contraintes.Add(new Hashtable {{"type","UNIQUE"},{"nom",null},{"definition","UNIQUE (" + String.Join(", ", cols) + ")"}});
            }
            contraintes.AddRange(Verifications(sql));
        }
        var declencheurs = Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_master WHERE type='trigger' AND tbl_name=" +
                                Litteral(nom) + " COLLATE NOCASE ORDER BY name COLLATE NOCASE").Select(r => Declencheur(r)).ToList();
        return Json.Texte(new Hashtable {
            {"nom", nom}, {"type", type}, {"colonnes", colonnes},
            {"cles", new Hashtable {{"primaire", primaire.Values.ToList()}, {"etrangeres", etrangeres}}},
            {"contraintes", contraintes}, {"index", index}, {"declencheurs", declencheurs}
        });
    }
}
}
