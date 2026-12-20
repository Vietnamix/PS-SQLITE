namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

// Terme d'un index : une colonne de la table ou une expression, avec son ordre et sa collation.
public sealed class TermeIndex {
    public string Colonne, Expression, Collation;
    public bool Desc;
}

// Définition saisie dans le concepteur d'index (F-134). Le SQL est toujours construit par le serveur.
public sealed class DefinitionIndex {
    public string Table, Nom, Where;
    public bool Unique;
    public readonly List<TermeIndex> Termes = new List<TermeIndex>();
}

public sealed partial class Session {
    public string ChargerIndex(string table, string index) {
        return Planifier(c => ConcepteurIndex.Charger(c, table, index)).GetAwaiter().GetResult();
    }
    public string ValiderIndex(DefinitionIndex definition, string ancien) {
        return Planifier(c => ConcepteurIndex.Valider(c, definition, ancien)).GetAwaiter().GetResult();
    }
    // L'identifiant de travail est inscrit avant la mise en file : une interruption demandée
    // pendant l'attente est donc prise en compte au démarrage.
    public string AppliquerIndex(DefinitionIndex definition, string ancien, string ancienSql, string travail) {
        var suivi = ConcepteurIndex.Inscrire(travail);
        try {
            return Planifier(c => ConcepteurIndex.Appliquer(c, definition, ancien, ancienSql, suivi)).GetAwaiter().GetResult();
        } finally { ConcepteurIndex.Retirer(travail); }
    }
    public string SupprimerIndexPropose(string nom, string sql) {
        return Planifier(c => ConcepteurIndex.Supprimer(c, nom, sql)).GetAwaiter().GetResult();
    }
    public string RapportIndex() {
        return Planifier(c => ConcepteurIndex.Rapport(c)).GetAwaiter().GetResult();
    }
}

public static class ConcepteurIndex {
    internal sealed class Suivi {
        public Connexion Connexion;
        public bool Annule;
    }

    internal struct Jeton {
        public char Type;   // b blanc, c commentaire, s chaîne, i nom cité, w mot, p ponctuation, e non fermé
        public int Debut, Fin;
    }

    sealed class InfoIndex {
        public string Nom, Sql, Origine, Where, WhereTexte;
        public bool Unique, Partiel, Automatique;
        public long Rang;
        public readonly List<string> Cles = new List<string>();
        public readonly List<string> Libelles = new List<string>();
    }

    const string Automatique = "Index automatique : il est créé par une contrainte PRIMARY KEY ou UNIQUE de la table " +
                               "et ne peut être ni modifié ni supprimé ici. Modifiez la définition de la table.";
    static readonly ConcurrentDictionary<string, Suivi> travaux = new ConcurrentDictionary<string, Suivi>();
    static readonly Regex CollationSimple = new Regex(@"^[A-Za-z_][A-Za-z0-9_]*$");
    static readonly Regex Travail = new Regex(@"^[0-9a-f]{16,64}$");

    // ---- Interruption -------------------------------------------------------------------

    internal static Suivi Inscrire(string travail) {
        if (travail == null || !Travail.IsMatch(travail)) throw new ArgumentException("Identifiant de travail invalide.");
        var suivi = new Suivi();
        if (!travaux.TryAdd(travail, suivi)) throw new InvalidOperationException("Cette application d’index est déjà en cours.");
        return suivi;
    }

    internal static void Retirer(string travail) {
        Suivi retire;
        if (travail != null) travaux.TryRemove(travail, out retire);
    }

    public static bool Interrompre(string travail) {
        Suivi suivi;
        if (String.IsNullOrEmpty(travail) || !travaux.TryGetValue(travail, out suivi)) return false;
        lock (suivi) {
            suivi.Annule = true;
            if (suivi.Connexion != null) suivi.Connexion.Interrompre();
        }
        return true;
    }

    // ---- Outils lexicaux ----------------------------------------------------------------

    internal static string Id(string nom) { return "\"" + nom.Replace("\"", "\"\"") + "\""; }
    static string Litteral(string texte) { return "'" + texte.Replace("'", "''") + "'"; }

    // Comparaison des noms comme SQLite : casse ignorée pour l'ASCII seulement.
    internal static bool MemeNom(string a, string b) {
        if (a == null || b == null || a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) {
            if (a[i] == b[i]) continue;
            if (a[i] >= 128 || b[i] >= 128 || Char.ToUpperInvariant(a[i]) != Char.ToUpperInvariant(b[i])) return false;
        }
        return true;
    }

    static string MinusculesAscii(string s) {
        var b = new StringBuilder(s);
        for (int i = 0; i < b.Length; i++) if (b[i] >= 'A' && b[i] <= 'Z') b[i] = (char)(b[i] + 32);
        return b.ToString();
    }

    static bool CaractereMot(char c) { return Char.IsLetterOrDigit(c) || c == '_' || c == '$' || c > 127; }

    internal static List<Jeton> Jetons(string sql) {
        var liste = new List<Jeton>();
        int i = 0, n = sql.Length;
        while (i < n) {
            char c = sql[i], type;
            int debut = i;
            if (Char.IsWhiteSpace(c)) {
                while (i < n && Char.IsWhiteSpace(sql[i])) i++;
                type = 'b';
            } else if (c == '-' && i + 1 < n && sql[i+1] == '-') {
                int j = sql.IndexOf('\n', i);
                i = j < 0 ? n : j;
                type = 'c';
            } else if (c == '/' && i + 1 < n && sql[i+1] == '*') {
                int j = sql.IndexOf("*/", i + 2, StringComparison.Ordinal);
                i = j < 0 ? n : j + 2;
                type = j < 0 ? 'e' : 'c';
            } else if (c == '\'' || c == '"' || c == '\x60') {
                int j = i + 1;
                bool ferme = false;
                while (j < n) {
                    if (sql[j] == c) {
                        if (j + 1 < n && sql[j+1] == c) { j += 2; continue; }
                        ferme = true;
                        j++;
                        break;
                    }
                    j++;
                }
                i = j;
                type = !ferme ? 'e' : c == '\'' ? 's' : 'i';
            } else if (c == '[') {
                int j = sql.IndexOf(']', i + 1);
                i = j < 0 ? n : j + 1;
                type = j < 0 ? 'e' : 'i';
            } else if (CaractereMot(c)) {
                while (i < n && CaractereMot(sql[i])) i++;
                type = 'w';
            } else {
                i++;
                type = 'p';
            }
            liste.Add(new Jeton { Type = type, Debut = debut, Fin = i });
        }
        return liste;
    }

    static string Texte(string sql, Jeton j) { return sql.Substring(j.Debut, j.Fin - j.Debut); }

    internal static string SansCitation(string nom) {
        if (nom.Length >= 2) {
            char a = nom[0], z = nom[nom.Length - 1];
            if ((a == '"' && z == '"') || (a == '\x60' && z == '\x60') || (a == '\'' && z == '\''))
                return nom.Substring(1, nom.Length - 2).Replace(new string(a, 2), new string(a, 1));
            if (a == '[' && z == ']') return nom.Substring(1, nom.Length - 2);
        }
        return nom;
    }

    // Forme comparable d'une expression : blancs et commentaires retirés, mots et noms cités
    // en minuscules ASCII sans guillemets, chaînes conservées telles quelles.
    internal static string Normaliser(string texte) {
        if (texte == null) return null;
        var b = new StringBuilder();
        foreach (var j in Jetons(texte)) {
            if (j.Type == 'b' || j.Type == 'c') continue;
            string s = Texte(texte, j);
            if (j.Type == 'i') s = MinusculesAscii(SansCitation(s));
            else if (j.Type == 'w') s = MinusculesAscii(s);
            if (b.Length > 0) b.Append(' ');
            b.Append(s);
        }
        return b.ToString();
    }

    // Une expression ou une clause WHERE doit rester dans sa place : parenthèses équilibrées,
    // ni point-virgule, ni commentaire, ni chaîne ouverte, ni virgule hors parenthèses.
    static void Controler(string texte, string quoi, bool virgules) {
        if (texte.IndexOf('\0') >= 0) throw new ArgumentException(quoi + " : caractère nul interdit.");
        int profondeur = 0;
        bool contenu = false;
        foreach (var j in Jetons(texte)) {
            if (j.Type == 'b') continue;
            if (j.Type == 'c') throw new ArgumentException(quoi + " : retirez le commentaire.");
            if (j.Type == 'e') throw new ArgumentException(quoi + " : chaîne, nom cité ou commentaire non fermé.");
            contenu = true;
            if (j.Type != 'p') continue;
            char c = texte[j.Debut];
            if (c == ';') throw new ArgumentException(quoi + " : point-virgule interdit.");
            if (c == '(') profondeur++;
            else if (c == ')' && --profondeur < 0) throw new ArgumentException(quoi + " : parenthèse fermante sans parenthèse ouvrante.");
            else if (c == ',' && profondeur == 0 && !virgules)
                throw new ArgumentException(quoi + " : virgule hors parenthèses. Ajoutez un terme par expression.");
        }
        if (profondeur != 0) throw new ArgumentException(quoi + " : parenthèse non fermée.");
        if (!contenu) throw new ArgumentException(quoi + " : expression vide.");
    }

    // ---- Construction du SQL ------------------------------------------------------------

    // Le mot WHERE saisi en tête est toléré et retiré.
    internal static string ClauseWhere(string where) {
        if (where == null) return null;
        string w = where.Trim();
        var jetons = Jetons(w);
        if (jetons.Count > 0 && jetons[0].Type == 'w' && MemeNom(Texte(w, jetons[0]), "WHERE"))
            w = w.Substring(jetons[0].Fin).Trim();
        return w.Length == 0 ? null : w;
    }

    static string Terme(TermeIndex t) {
        string s = !String.IsNullOrEmpty(t.Colonne) ? Id(t.Colonne) : (t.Expression ?? "").Trim();
        if (!String.IsNullOrEmpty(t.Collation))
            s += " COLLATE " + (CollationSimple.IsMatch(t.Collation) ? t.Collation : Id(t.Collation));
        return s + (t.Desc ? " DESC" : " ASC");
    }

    // Même texte que l'aperçu du concepteur (src\front\modules\index.js, fonction sqlIndex).
    internal static string Sql(DefinitionIndex d, string nom, out int debutNom) {
        var b = new StringBuilder("CREATE ");
        if (d.Unique) b.Append("UNIQUE ");
        b.Append("INDEX \"main\".");
        debutNom = b.Length;
        b.Append(Id(nom ?? "")).Append(" ON ").Append(Id(d.Table ?? "")).Append(" (");
        for (int i = 0; i < d.Termes.Count; i++) {
            if (i > 0) b.Append(", ");
            b.Append(Terme(d.Termes[i]));
        }
        b.Append(')');
        string where = ClauseWhere(d.Where);
        if (where != null) b.Append("\nWHERE ").Append(where);
        return b.Append(';').ToString();
    }

    public static string Sql(DefinitionIndex d) {
        int debut;
        return Sql(d, d.Nom, out debut);
    }

    // ---- Lecture du schéma ----------------------------------------------------------------

    static bool Virtuelle(object sql) {
        return sql is string && Regex.IsMatch((string)sql, @"^\s*CREATE\s+VIRTUAL\s+TABLE\b", RegexOptions.IgnoreCase);
    }

    // Nom exact d'une table de main qui peut recevoir un index, ou une erreur explicite.
    static string TableIndexable(Connexion c, string table) {
        if (String.IsNullOrEmpty(table) || table.Contains("\0")) throw new ArgumentException("Table attendue.");
        var lignes = c.Lire("SELECT type,name,sql FROM main.sqlite_master WHERE type IN ('table','view') AND name=" +
                            Litteral(table) + " COLLATE NOCASE");
        if (lignes.Count == 0) throw new ArgumentException("Table « " + table + " » introuvable. Actualisez le schéma.");
        string nom = (string)lignes[0][1];
        if ((string)lignes[0][0] == "view") throw new ArgumentException("Une vue ne peut pas être indexée.");
        if (nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Les tables internes de SQLite ne peuvent pas être indexées.");
        if (Virtuelle(lignes[0][2])) throw new ArgumentException("Une table virtuelle ne peut pas être indexée.");
        return nom;
    }

    static List<string> NomsColonnes(Connexion c, string table) {
        var noms = new List<string>();
        foreach (var r in c.InfosColonnes(Id(table))) {
            if (r.Length > 6 && r[6] is long && (long)r[6] == 1) continue;
            noms.Add((string)r[1]);
        }
        return noms;
    }

    static List<string> Collations(Connexion c) {
        var liste = c.Lire("PRAGMA collation_list").Select(r => Convert.ToString(r[1])).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        var ordre = new[] { "BINARY", "NOCASE", "RTRIM" };
        return liste.OrderBy(n => { int k = Array.FindIndex(ordre, o => MemeNom(o, n)); return k < 0 ? 3 : k; })
                    .ThenBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
    }

    static Exception NonReconnue() {
        return new ArgumentException("Définition de l’index non reconnue par le concepteur : modifiez-la dans une fenêtre SQL.");
    }

    // Analyse lexicale d'un CREATE INDEX de sqlite_master : nom, UNIQUE, termes et clause WHERE.
    internal static DefinitionIndex Analyser(string sql, IList<string> colonnes) {
        var jetons = Jetons(sql).Where(j => j.Type != 'b' && j.Type != 'c').ToList();
        int n = jetons.Count, k = 0;
        Func<int, string> mot = x => x < n && jetons[x].Type == 'w' ? Texte(sql, jetons[x]).ToUpperInvariant() : null;
        Func<int, string> texte = x => x < n ? Texte(sql, jetons[x]) : "";
        var d = new DefinitionIndex();
        if (mot(k++) != "CREATE") throw NonReconnue();
        if (mot(k) == "UNIQUE") { d.Unique = true; k++; }
        if (mot(k++) != "INDEX") throw NonReconnue();
        if (mot(k) == "IF") k += 3;
        d.Nom = SansCitation(texte(k++));
        if (texte(k) == ".") { d.Nom = SansCitation(texte(k + 1)); k += 2; }
        if (mot(k++) != "ON") throw NonReconnue();
        d.Table = SansCitation(texte(k++));
        if (texte(k) != "(") throw NonReconnue();
        int debutTerme = jetons[k].Fin, profondeur = 1, fermeture = -1;
        var termes = new List<string>();
        for (k++; k < n; k++) {
            var j = jetons[k];
            if (j.Type != 'p') continue;
            char ch = sql[j.Debut];
            if (ch == '(') profondeur++;
            else if (ch == ')' && --profondeur == 0) {
                termes.Add(sql.Substring(debutTerme, j.Debut - debutTerme));
                fermeture = k;
                break;
            } else if (ch == ',' && profondeur == 1) {
                termes.Add(sql.Substring(debutTerme, j.Debut - debutTerme));
                debutTerme = j.Fin;
            }
        }
        if (fermeture < 0) throw NonReconnue();
        k = fermeture + 1;
        if (k < n && texte(k) != ";") {
            if (mot(k) != "WHERE") throw NonReconnue();
            string reste = sql.Substring(jetons[k].Fin).Trim();
            if (reste.EndsWith(";")) reste = reste.Substring(0, reste.Length - 1).TrimEnd();
            d.Where = reste;
        }
        foreach (string terme in termes) d.Termes.Add(AnalyserTerme(terme, colonnes));
        return d;
    }

    static TermeIndex AnalyserTerme(string texte, IList<string> colonnes) {
        var js = Jetons(texte).Where(j => j.Type != 'b' && j.Type != 'c').ToList();
        var t = new TermeIndex();
        int fin = js.Count;
        string dernier = fin > 0 && js[fin-1].Type == 'w' ? Texte(texte, js[fin-1]).ToUpperInvariant() : null;
        if (dernier == "ASC" || dernier == "DESC") { t.Desc = dernier == "DESC"; fin--; }
        if (fin >= 2 && js[fin-2].Type == 'w' && Texte(texte, js[fin-2]).ToUpperInvariant() == "COLLATE" &&
            (js[fin-1].Type == 'w' || js[fin-1].Type == 'i' || js[fin-1].Type == 's')) {
            t.Collation = SansCitation(Texte(texte, js[fin-1]));
            fin -= 2;
        }
        if (fin == 0) throw NonReconnue();
        string expression = texte.Substring(js[0].Debut, js[fin-1].Fin - js[0].Debut).Trim();
        if (fin == 1 && (js[0].Type == 'w' || js[0].Type == 'i' || js[0].Type == 's')) {
            string nom = SansCitation(expression);
            string colonne = colonnes.FirstOrDefault(x => MemeNom(x, nom));
            if (colonne != null) { t.Colonne = colonne; return t; }
        }
        t.Expression = expression;
        return t;
    }

    static Hashtable Description(DefinitionIndex d, string sql) {
        return new Hashtable {
            {"nom", d.Nom}, {"table", d.Table}, {"unique", d.Unique}, {"where", d.Where}, {"sql", sql},
            {"termes", d.Termes.Select(t => new Hashtable {
                {"colonne", t.Colonne}, {"expression", t.Expression}, {"desc", t.Desc}, {"collation", t.Collation}
            }).ToList()}
        };
    }

    internal static string Charger(Connexion c, string table, string index) {
        string nomTable = TableIndexable(c, table);
        var colonnes = new List<Hashtable>();
        foreach (var r in c.InfosColonnes(Id(nomTable))) {
            if (r.Length > 6 && r[6] is long && (long)r[6] == 1) continue;
            colonnes.Add(new Hashtable {{"nom", r[1]}, {"type", r[2]}, {"primaire", r[5]}});
        }
        var resultat = new Hashtable {
            {"table", nomTable}, {"colonnes", colonnes}, {"collations", Collations(c)},
            {"noms", c.Lire("SELECT name FROM main.sqlite_master WHERE name IS NOT NULL").Select(r => r[0]).ToList()}
        };
        if (!String.IsNullOrEmpty(index)) {
            var lignes = c.Lire("SELECT name,tbl_name,sql FROM main.sqlite_master WHERE type='index' AND name=" +
                                Litteral(index) + " COLLATE NOCASE");
            if (lignes.Count == 0) throw new ArgumentException("Index « " + index + " » introuvable. Actualisez le schéma.");
            string nom = (string)lignes[0][0];
            if (!(lignes[0][2] is string) || nom.StartsWith("sqlite_autoindex_", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException(Automatique);
            if (!MemeNom((string)lignes[0][1], nomTable))
                throw new ArgumentException("L’index « " + nom + " » appartient à la table « " + lignes[0][1] + " ».");
            string sql = (string)lignes[0][2];
            var d = Analyser(sql, colonnes.Select(x => (string)x["nom"]).ToList());
            d.Nom = nom;
            d.Table = nomTable;
            int cles = c.Lire("PRAGMA main.index_xinfo(" + Id(nom) + ")").Count(x => x[5] is long && (long)x[5] == 1);
            if (cles != d.Termes.Count) throw NonReconnue();
            resultat["index"] = Description(d, sql);
        }
        return Json.Texte(resultat);
    }

    // Contrôles du concepteur avant toute préparation. Retourne le nom exact de la table.
    static string Verifier(Connexion c, DefinitionIndex d) {
        if (d == null) throw new ArgumentException("Définition d’index attendue.");
        string table = TableIndexable(c, d.Table);
        if (String.IsNullOrWhiteSpace(d.Nom)) throw new ArgumentException("Donnez un nom à l’index.");
        if (d.Nom.Contains("\0")) throw new ArgumentException("Nom d’index invalide.");
        if (d.Nom != d.Nom.Trim()) throw new ArgumentException("Retirez les espaces au début et à la fin du nom.");
        if (d.Nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Les noms commençant par « sqlite_ » sont réservés à SQLite.");
        if (d.Termes.Count == 0) throw new ArgumentException("Ajoutez au moins une colonne ou une expression.");
        var colonnes = NomsColonnes(c, table);
        var collations = Collations(c);
        for (int i = 0; i < d.Termes.Count; i++) {
            var t = d.Termes[i];
            string quoi = "Terme " + (i + 1);
            if (t == null) throw new ArgumentException(quoi + " : vide.");
            bool colonne = !String.IsNullOrEmpty(t.Colonne), expression = !String.IsNullOrWhiteSpace(t.Expression);
            if (colonne == expression) throw new ArgumentException(quoi + " : choisissez une colonne ou saisissez une expression.");
            if (colonne && !colonnes.Any(x => x == t.Colonne))
                throw new ArgumentException(quoi + " : colonne « " + t.Colonne + " » introuvable dans « " + table + " ».");
            if (expression) {
                Controler(t.Expression, quoi, false);
                // Un nom entre guillemets inconnu deviendrait une chaîne constante (DQS) : refusé.
                var js = Jetons(t.Expression.Trim());
                if (js.Count == 1 && (js[0].Type == 'i' || js[0].Type == 's') &&
                    !colonnes.Any(x => MemeNom(x, SansCitation(t.Expression.Trim()))))
                    throw new ArgumentException(quoi + " : " + t.Expression.Trim() + " ne désigne aucune colonne : ce serait une constante.");
            }
            if (!String.IsNullOrEmpty(t.Collation)) {
                if (t.Collation.Contains("\0") || !collations.Any(x => MemeNom(x, t.Collation)))
                    throw new ArgumentException(quoi + " : collation inconnue « " + t.Collation + " ».");
            }
        }
        if (ClauseWhere(d.Where) != null) Controler(ClauseWhere(d.Where), "Clause WHERE", true);
        return table;
    }

    static readonly string[][] Traductions = {
        new[] {@"^no such column: (.+)$", "Colonne inconnue : $1."},
        new[] {@"^no such collation sequence: (.+)$", "Collation inconnue : $1."},
        new[] {@"^no such function: (.+)$", "Fonction inconnue : $1."},
        new[] {@"^index (.+) already exists$", "Un index nommé « $1 » existe déjà."},
        new[] {@"^there is already (?:a|an) \w+ named (.+)$", "Le nom « $1 » est déjà pris par un autre objet."},
        new[] {@"^object name reserved for internal use: (.+)$", "Les noms commençant par « sqlite_ » sont réservés à SQLite."},
        new[] {@"^non-deterministic functions prohibited in .*$", "Une fonction non déterministe est interdite dans un index (expression ou clause WHERE)."},
        new[] {@"^subqueries prohibited in .*$", "Une sous-requête est interdite dans un index."},
        new[] {@"^near ""(.*)"": syntax error$", "Erreur de syntaxe près de « $1 »."},
        new[] {@"^incomplete input$", "Instruction incomplète."},
        new[] {@"^UNIQUE constraint failed: (.+)$", "Des doublons empêchent la création de l’index UNIQUE ($1)."},
        new[] {@"^attempt to write a readonly database$", "Base en lecture seule."},
        new[] {@"^database is locked$", "Base verrouillée par une autre connexion."},
        new[] {@"^views may not be indexed$", "Une vue ne peut pas être indexée."},
        new[] {@"^virtual tables may not be indexed$", "Une table virtuelle ne peut pas être indexée."}
    };

    // Message en français, suivi d'un complément éventuel puis du texte d'origine de SQLite.
    internal static string Traduire(string message, string complement = "") {
        foreach (var t in Traductions) {
            var m = Regex.Match(message ?? "", t[0]);
            if (m.Success) return m.Result(t[1]) + complement + " (SQLite : " + message + ")";
        }
        return "SQLite refuse l’instruction : " + message + "." + complement;
    }

    // Décalage UTF-8 de SQLite converti en unités UTF-16 dans le texte.
    static int PositionTexte(string sql, int octets) {
        if (octets < 0) return -1;
        byte[] b = Encoding.UTF8.GetBytes(sql);
        if (octets > b.Length) return -1;
        return Encoding.UTF8.GetString(b, 0, octets).Length;
    }

    // Préparation sans exécution. Pour une modification qui garde le nom, l'ancien index existe
    // encore : la préparation se fait sous un nom d'essai et la position est ramenée au vrai texte.
    internal static string Valider(Connexion c, DefinitionIndex d, string ancien) {
        string sql = null;
        try {
            sql = d == null ? null : Sql(d);
            Verifier(c, d);
        } catch (ArgumentException e) {
            return Json.Texte(new Hashtable {{"valide", false}, {"sql", sql}, {"erreur", e.Message}, {"position", -1}});
        }
        string nomEssai = d.Nom;
        if (!String.IsNullOrEmpty(ancien) && MemeNom(ancien, d.Nom)) nomEssai = "pssqlite_essai_" + Guid.NewGuid().ToString("N");
        int debutNom;
        string essai = Sql(d, nomEssai, out debutNom);
        try {
            using (c.Preparer(essai)) { }
        } catch (ErreurSql e) {
            if (e.Code == 9) throw;
            int position = PositionTexte(essai, e.Position);
            if (position > debutNom && nomEssai != d.Nom)
                position = Math.Max(debutNom, position + Id(d.Nom).Length - Id(nomEssai).Length);
            return Json.Texte(new Hashtable {{"valide", false}, {"sql", sql}, {"erreur", Traduire(e.Message)},
                {"position", position}, {"code", e.Code}});
        }
        return Json.Texte(new Hashtable {{"valide", true}, {"sql", sql}});
    }

    static string Doublons(Connexion c, DefinitionIndex d) {
        try {
            var termes = d.Termes.Select(t => {
                string s = !String.IsNullOrEmpty(t.Colonne) ? Id(t.Colonne) : "(" + t.Expression.Trim() + ")";
                return String.IsNullOrEmpty(t.Collation) ? s : s + " COLLATE " + Id(t.Collation);
            }).ToList();
            var filtres = termes.Select(t => t + " IS NOT NULL").ToList();
            string where = ClauseWhere(d.Where);
            if (where != null) filtres.Insert(0, "(" + where + ")");
            string groupes = "SELECT " + String.Join(" || ', ' || ", termes.Select(t => "quote(" + t + ")")) +
                ", count(*) FROM main." + Id(d.Table) + " WHERE " + String.Join(" AND ", filtres) +
                " GROUP BY " + String.Join(", ", termes) + " HAVING count(*) > 1";
            var r = c.Lire("SELECT count(*), (SELECT g FROM (" + groupes.Replace(", count(*) FROM", " AS g, count(*) AS n FROM") +
                           ") ORDER BY n DESC LIMIT 1) FROM (" + groupes + ")");
            if (r.Count == 0 || !(r[0][0] is long) || (long)r[0][0] == 0) return "";
            return " " + r[0][0] + ((long)r[0][0] > 1 ? " groupes de valeurs en double" : " groupe de valeurs en double") +
                   (r[0][1] is string ? ", par exemple (" + r[0][1] + ")." : ".");
        } catch (ErreurSql) { return ""; }
    }

    internal static string Appliquer(Connexion c, DefinitionIndex d, string ancien, string ancienSql, Suivi suivi) {
        lock (suivi) {
            if (suivi.Annule) throw new ErreurSql(9, "Application interrompue : la base n’a pas été modifiée.", -1);
            suivi.Connexion = c;
        }
        try {
            if (c.LectureSeule) throw new InvalidOperationException("Base en lecture seule : l’index ne peut pas être appliqué.");
            if (c.TransactionOuverte)
                throw new InvalidOperationException("Une transaction est ouverte sur la base : validez-la ou annulez-la avant d’appliquer l’index.");
            bool modification = !String.IsNullOrEmpty(ancien);
            string table = Verifier(c, d);
            string sql = Sql(d);
            string script = (modification ? "DROP INDEX \"main\"." + Id(ancien) + ";\n" : "") + sql;
            var chrono = Stopwatch.StartNew();
            c.Lire("BEGIN IMMEDIATE");
            try {
                if (modification) {
                    var lignes = c.Lire("SELECT name,tbl_name,sql FROM main.sqlite_master WHERE type='index' AND name=" + Litteral(ancien));
                    if (lignes.Count == 0) throw new ArgumentException("L’index « " + ancien + " » n’existe plus. Actualisez le schéma.");
                    if (!(lignes[0][2] is string) || ancien.StartsWith("sqlite_autoindex_", StringComparison.OrdinalIgnoreCase))
                        throw new ArgumentException(Automatique);
                    if ((string)lignes[0][2] != ancienSql)
                        throw new ArgumentException("L’index « " + ancien + " » a changé depuis son ouverture : rouvrez-le avant d’appliquer.");
                    if (!MemeNom((string)lignes[0][1], table))
                        throw new ArgumentException("L’index « " + ancien + " » appartient à la table « " + lignes[0][1] + " ».");
                    c.Lire("DROP INDEX \"main\"." + Id(ancien));
                }
                c.Lire(sql);
                c.Lire("COMMIT");
            } catch (ErreurSql e) {
                c.AnnulerTransaction();
                if (e.Code == 9) throw new ErreurSql(9, "Application interrompue : la base n’a pas été modifiée.", -1);
                string complement = (e.Code == 19 && d.Unique ? Doublons(c, d) : "") + " Aucune modification n’a été faite.";
                throw new ErreurSql(e.Code, Traduire(e.Message, complement), -1, e.CodeEtendu);
            } catch {
                c.AnnulerTransaction();
                throw;
            }
            long duree = chrono.ElapsedMilliseconds;
            // Validé : une interruption arrivée après COMMIT ne doit ni faire échouer la relecture
            // ni faire croire que la base est restée inchangée.
            lock (suivi) suivi.Connexion = null;
            c.Reprendre();
            var stocke = c.Lire("SELECT sql FROM main.sqlite_master WHERE type='index' AND name=" + Litteral(d.Nom));
            return Json.Texte(new Hashtable {
                {"sql", sql}, {"script", script}, {"nom", d.Nom}, {"table", table}, {"modification", modification},
                {"stocke", stocke.Count > 0 ? stocke[0][0] : null}, {"dureeMs", duree}
            });
        } finally {
            lock (suivi) suivi.Connexion = null;
        }
    }

    // Suppression proposée par le rapport, après confirmation : l'index doit être resté identique.
    internal static string Supprimer(Connexion c, string nom, string sqlAttendu) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0")) throw new ArgumentException("Nom d’index attendu.");
        if (c.LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (c.TransactionOuverte)
            throw new InvalidOperationException("Une transaction est ouverte sur la base : validez-la ou annulez-la d’abord.");
        string commande = "DROP INDEX \"main\"." + Id(nom);
        c.Lire("BEGIN IMMEDIATE");
        try {
            var lignes = c.Lire("SELECT sql FROM main.sqlite_master WHERE type='index' AND name=" + Litteral(nom));
            if (lignes.Count == 0) throw new ArgumentException("L’index « " + nom + " » n’existe plus. Actualisez le rapport.");
            if (!(lignes[0][0] is string) || nom.StartsWith("sqlite_autoindex_", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException(Automatique);
            if ((string)lignes[0][0] != sqlAttendu)
                throw new ArgumentException("L’index « " + nom + " » a changé depuis le rapport : actualisez le rapport.");
            c.Lire(commande);
            c.Lire("COMMIT");
        } catch {
            c.AnnulerTransaction();
            throw;
        }
        return Json.Texte(new Hashtable {{"supprime", true}, {"sql", commande + ";"}});
    }

    // ---- Rapport des index redondants (F-191) ------------------------------------------

    static string Liste(IEnumerable<string> libelles) { return "(" + String.Join(", ", libelles) + ")"; }

    static Hashtable Constat(string type, InfoIndex x, string table, InfoIndex autre, string explication) {
        return new Hashtable {
            {"type", type}, {"table", table}, {"index", x.Nom}, {"autre", autre == null ? null : autre.Nom},
            {"unique", x.Unique}, {"partiel", x.Partiel}, {"automatique", x.Automatique},
            {"colonnes", Liste(x.Libelles)}, {"colonnesAutre", autre == null ? null : Liste(autre.Libelles)},
            {"where", x.WhereTexte}, {"sql", x.Sql}, {"explication", explication},
            {"suppression", x.Automatique ? null : "DROP INDEX \"main\"." + Id(x.Nom) + ";"}, {"conseil", null}
        };
    }

    static string Contrainte(InfoIndex x) { return x.Origine == "pk" ? "PRIMARY KEY" : "UNIQUE"; }

    internal static string Rapport(Connexion c) {
        var chrono = Stopwatch.StartNew();
        var maitre = c.Lire("SELECT type,name,tbl_name,sql,rowid FROM main.sqlite_master WHERE type IN ('table','index')");
        bool analyse = maitre.Any(r => (string)r[0] == "table" && MemeNom((string)r[1], "sqlite_stat1"));
        var statistiques = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (analyse)
            foreach (var r in c.Lire("SELECT DISTINCT idx FROM main.sqlite_stat1 WHERE idx IS NOT NULL"))
                statistiques.Add(Convert.ToString(r[0]));
        var constats = new List<Hashtable>();
        int nombreTables = 0, nombreIndex = 0;
        var tables = maitre.Where(r => (string)r[0] == "table" && !((string)r[1]).StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase) &&
                                       !Virtuelle(r[3]))
                           .Select(r => (string)r[1]).OrderBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
        foreach (string table in tables) {
            c.VerifierAnnulation();
            nombreTables++;
            var infos = c.InfosColonnes(Id(table));
            var colonnes = infos.Where(r => !(r.Length > 6 && r[6] is long && (long)r[6] == 1)).Select(r => (string)r[1]).ToList();
            Func<long, string> nomColonne = cid => {
                var r = infos.FirstOrDefault(x => x[0] is long && (long)x[0] == cid);
                return r == null ? "colonne " + cid : (string)r[1];
            };
            var liste = new List<InfoIndex>();
            foreach (var r in c.Lire("PRAGMA main.index_list(" + Id(table) + ")")) {
                string nom = (string)r[1];
                var m = maitre.FirstOrDefault(e => (string)e[0] == "index" && (string)e[1] == nom);
                var x = new InfoIndex {
                    Nom = nom, Unique = r[2] is long && (long)r[2] != 0, Origine = r.Length > 3 ? r[3] as string : null,
                    Partiel = r.Length > 4 && r[4] is long && (long)r[4] != 0, Sql = m == null ? null : m[3] as string,
                    Rang = m == null ? long.MaxValue : (long)m[4]
                };
                x.Automatique = x.Sql == null;
                List<TermeIndex> termes = null;
                if (x.Sql != null) {
                    try {
                        var d = Analyser(x.Sql, colonnes);
                        termes = d.Termes;
                        x.WhereTexte = d.Where;
                    } catch (ArgumentException) { }
                }
                var cles = c.Lire("PRAGMA main.index_xinfo(" + Id(nom) + ")").Where(k => k[5] is long && (long)k[5] == 1).ToList();
                if (termes != null && termes.Count != cles.Count) termes = null;
                for (int i = 0; i < cles.Count; i++) {
                    long cid = cles[i][1] is long ? (long)cles[i][1] : -2;
                    bool desc = cles[i][3] is long && (long)cles[i][3] != 0;
                    string collation = (cles[i][4] as string ?? "BINARY").ToUpperInvariant();
                    string cle, libelle;
                    if (cid == -2) {
                        string e = termes == null ? null : termes[i].Expression ?? termes[i].Colonne;
                        cle = e == null ? "?" + nom + "#" + i : "e:" + Normaliser(e);
                        libelle = e ?? "(expression)";
                    } else if (cid == -1) {
                        cle = "r";
                        libelle = "rowid";
                    } else {
                        cle = "c:" + cid;
                        libelle = nomColonne(cid);
                    }
                    x.Cles.Add(cle + "|" + (desc ? "D" : "A") + "|" + collation);
                    x.Libelles.Add(libelle + (collation != "BINARY" ? " COLLATE " + collation : "") + (desc ? " DESC" : ""));
                }
                // Une clause WHERE illisible n'est jamais jugée égale à une autre.
                x.Where = !x.Partiel ? "" : x.WhereTexte != null ? Normaliser(x.WhereTexte) : "?" + nom;
                liste.Add(x);
            }
            nombreIndex += liste.Count;
            liste.Sort((a, b) => a.Rang != b.Rang ? a.Rang.CompareTo(b.Rang) : String.CompareOrdinal(a.Nom, b.Nom));
            var redondants = new HashSet<InfoIndex>();

            // 1. Doublons : mêmes clés (colonnes ou expressions, ordre, sens, collation) et même WHERE.
            foreach (var groupe in liste.GroupBy(x => String.Join(";", x.Cles) + "#" + x.Where).Where(g => g.Count() > 1)) {
                var garde = groupe.OrderBy(x => x.Automatique ? 0 : x.Unique ? 1 : 2).ThenBy(x => x.Rang).First();
                foreach (var x in groupe) {
                    if (x == garde || x.Automatique) continue;
                    redondants.Add(x);
                    string texte = "Mêmes colonnes que « " + garde.Nom + " » " + Liste(x.Libelles) +
                        ", dans le même ordre, avec le même sens et les mêmes collations" +
                        (x.Partiel ? ", et même clause WHERE" : "") + ". ";
                    if (garde.Automatique) texte += "« " + garde.Nom + " » est créé par la contrainte " + Contrainte(garde) + " de la table. ";
                    if (!x.Unique && garde.Unique) texte += "« " + garde.Nom + " » est UNIQUE et rend le même service. ";
                    texte += "SQLite met les deux index à jour à chaque écriture pour un seul usage.";
                    constats.Add(Constat("doublon", x, table, garde, texte));
                }
            }

            // 2. Préfixes : clés en tête d'un index plus long, même WHERE ; un index UNIQUE garde
            // sa contrainte et n'est jamais proposé.
            foreach (var x in liste) {
                if (redondants.Contains(x) || x.Automatique || x.Unique) continue;
                var autre = liste.Where(y => y != x && !redondants.Contains(y) && y.Cles.Count > x.Cles.Count && y.Where == x.Where &&
                                             y.Cles.Take(x.Cles.Count).SequenceEqual(x.Cles))
                                 .OrderByDescending(y => y.Cles.Count).ThenBy(y => y.Automatique ? 0 : 1).ThenBy(y => y.Rang)
                                 .FirstOrDefault();
                if (autre == null) continue;
                redondants.Add(x);
                constats.Add(Constat("prefixe", x, table, autre,
                    "Ses colonnes " + Liste(x.Libelles) + " sont les premières de « " + autre.Nom + " » " + Liste(autre.Libelles) +
                    ", dans le même ordre, avec le même sens et les mêmes collations" + (x.Partiel ? ", et même clause WHERE" : "") +
                    ". « " + autre.Nom + " » sert aussi les recherches et les tris sur ces colonnes. " +
                    "L’index n’est pas UNIQUE : le supprimer ne retire aucune contrainte."));
            }

            // 3. Index sur l'alias de la clé de ligne (INTEGER PRIMARY KEY) : la table est déjà rangée ainsi.
            var info = c.InfoTable(table);
            bool sansRowid = info != null && info.Length > 4 && info[4] is long && (long)info[4] == 1;
            var primaires = infos.Where(r => r[5] is long && (long)r[5] > 0).ToList();
            if (!sansRowid && primaires.Count == 1 && !liste.Any(x => x.Origine == "pk")) {
                string alias = "c:" + primaires[0][0] + "|";
                foreach (var x in liste) {
                    if (redondants.Contains(x) || x.Automatique || x.Partiel || x.Cles.Count != 1) continue;
                    if (!x.Cles[0].StartsWith(alias, StringComparison.Ordinal) && !x.Cles[0].StartsWith("r|", StringComparison.Ordinal)) continue;
                    redondants.Add(x);
                    constats.Add(Constat("cle", x, table, null,
                        "Index sur « " + primaires[0][1] + " », alias de la clé de ligne (INTEGER PRIMARY KEY) : " +
                        "la table est déjà rangée selon cette colonne, et ses valeurs sont déjà uniques."));
                }
            }

            // 4. Index sans statistiques dans sqlite_stat1. La clé primaire d'une table WITHOUT ROWID
            // y figure sous le nom de la table.
            foreach (var x in liste) {
                if (statistiques.Contains(x.Nom) || (sansRowid && x.Origine == "pk" && statistiques.Contains(table))) continue;
                var constat = Constat("statistiques", x, table, null,
                    (analyse ? "Aucune ligne pour cet index dans sqlite_stat1 : il a été créé après le dernier ANALYZE, " +
                               "ou la table était vide lors de cette analyse. "
                             : "La base n’a pas de table sqlite_stat1 : ANALYZE n’a jamais été exécuté. ") +
                    "Sans statistiques, le planificateur estime la sélectivité de l’index au jugé. SQLite ne compte pas " +
                    "l’usage des index : avant toute suppression, vérifiez le plan d’exécution des requêtes courantes.");
                constat["conseil"] = "ANALYZE \"main\"." + Id(x.Nom) + ";";
                constats.Add(constat);
            }
        }
        return Json.Texte(new Hashtable {
            {"analyse", analyse}, {"tables", nombreTables}, {"index", nombreIndex}, {"constats", constats},
            {"dureeMs", chrono.ElapsedMilliseconds}
        });
    }
}
}
