namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

// Recherche dans le schéma (F-072) : noms des objets, noms des colonnes et texte SQL de sqlite_master,
// dans main, temp et les bases attachées. Lecture seule : sqlite_master, PRAGMA database_list et
// les colonnes lues comme dans le catalogue (avec repli pour les SQLite anciennes).
public sealed class MotifRecherche {
    public const int LongueurMax = 500;
    // Délai de chaque évaluation d'un texte par l'expression régulière.
    public const int DelaiMs = 250;
    // Budget de toute la recherche ; modifiable pour les essais.
    public static int BudgetMs = 5000;
    readonly Regex re;
    public readonly bool Casse, Accents;

    public MotifRecherche(string texte, bool casse, bool accents, bool motEntier, bool expression) {
        if (texte == null || texte.Trim().Length == 0) throw new ArgumentException("Texte à rechercher attendu.");
        if (texte.Length > LongueurMax)
            throw new ArgumentException("Texte à rechercher trop long : " + LongueurMax + " caractères au plus.");
        if (texte.IndexOf('\0') >= 0) throw new ArgumentException("Texte à rechercher invalide.");
        Casse = casse;
        Accents = accents;
        var options = RegexOptions.CultureInvariant | RegexOptions.Multiline | (casse ? RegexOptions.None : RegexOptions.IgnoreCase);
        var delai = TimeSpan.FromMilliseconds(DelaiMs);
        string motif = accents ? texte : SansAccents(texte, null);
        if (expression) {
            // Valider le motif seul : l'habillage « mot entier » ne doit pas rendre valide un motif qui ne l'est pas.
            try { new Regex(motif, options, delai); }
            catch (ArgumentException e) { throw new ArgumentException("Expression régulière invalide : " + e.Message); }
        } else motif = Regex.Escape(motif);
        if (motEntier) motif = @"(?<![\p{L}\p{M}\p{Nd}_])(?:" + motif + @")(?![\p{L}\p{M}\p{Nd}_])";
        try { re = new Regex(motif, options, delai); }
        catch (ArgumentException e) { throw new ArgumentException("Expression régulière invalide : " + e.Message); }
    }

    static bool Marque(char c) { return CharUnicodeInfo.GetUnicodeCategory(c) == UnicodeCategory.NonSpacingMark; }

    // Retire les diacritiques (décomposition canonique). carte reçoit, pour chaque caractère produit,
    // l'indice du caractère d'origine : les positions rendues restent celles du texte d'origine.
    internal static string SansAccents(string s, List<int> carte) {
        var b = new StringBuilder(s.Length);
        for (int i = 0; i < s.Length; i++) {
            char c = s[i];
            if (c < 'À' || Char.IsSurrogate(c)) {
                b.Append(c);
                if (carte != null) carte.Add(i);
                continue;
            }
            if (Marque(c)) continue;
            foreach (char x in c.ToString().Normalize(NormalizationForm.FormD)) {
                if (Marque(x)) continue;
                b.Append(x);
                if (carte != null) carte.Add(i);
            }
        }
        return b.ToString();
    }

    // Occurrences non vides, en unités UTF-16 du texte d'origine : {début inclus, fin exclue}.
    internal List<int[]> Trouver(string texte, Stopwatch chrono, string objet) {
        var resultat = new List<int[]>();
        if (String.IsNullOrEmpty(texte)) return resultat;
        List<int> carte = null;
        string cible = texte;
        if (!Accents) {
            carte = new List<int>(texte.Length);
            cible = SansAccents(texte, carte);
        }
        try {
            for (Match m = re.Match(cible); m.Success; m = m.NextMatch()) {
                if (chrono.ElapsedMilliseconds > BudgetMs)
                    throw new ArgumentException("Recherche trop longue : budget de " + BudgetMs + " ms dépassé. Précisez le motif ou réduisez les lieux de recherche.");
                if (m.Length == 0) continue;
                int debut = m.Index, fin = m.Index + m.Length;
                if (carte != null) {
                    debut = carte[debut];
                    fin = carte[fin - 1] + 1;
                    while (fin < texte.Length && Marque(texte[fin])) fin++;
                }
                resultat.Add(new[] {debut, fin});
            }
        } catch (RegexMatchTimeoutException) {
            throw new ArgumentException("Expression régulière trop lente : délai de " + DelaiMs + " ms dépassé sur « " + objet + " ». Simplifiez le motif.");
        }
        if (chrono.ElapsedMilliseconds > BudgetMs)
            throw new ArgumentException("Recherche trop longue : budget de " + BudgetMs + " ms dépassé. Précisez le motif ou réduisez les lieux de recherche.");
        return resultat;
    }
}

public static class RechercheSchema {
    public static readonly string[] Types = {"table", "view", "index", "trigger"};
    public static readonly string[] Lieux = {"nom", "colonne", "sql"};
    // Occurrences détaillées par objet et objets rendus : au-delà, seuls les nombres sont exacts.
    public const int OccurrencesParObjet = 100;
    public const int ObjetsMax = 5000;

    internal static HashSet<string> Filtre(string[] valeurs, string[] admises, string libelle) {
        var resultat = new HashSet<string>(StringComparer.Ordinal);
        if (valeurs == null) { resultat.UnionWith(admises); return resultat; }
        foreach (string v in valeurs) {
            if (v == null || Array.IndexOf(admises, v) < 0)
                throw new ArgumentException(libelle + " inconnu : " + (v ?? "null") + ". Valeurs admises : " + String.Join(", ", admises) + ".");
            resultat.Add(v);
        }
        if (resultat.Count == 0) throw new ArgumentException(libelle + " : choisissez au moins une valeur.");
        return resultat;
    }
}

public sealed partial class Session {
    public string RechercherSchema(string texte, bool casse, bool accents, bool motEntier, bool expression,
                                   string[] types, string[] lieux) {
        // Le motif et les filtres sont vérifiés avant d'occuper le thread SQLite.
        var motif = new MotifRecherche(texte, casse, accents, motEntier, expression);
        var t = RechercheSchema.Filtre(types, RechercheSchema.Types, "Type d'objet");
        var l = RechercheSchema.Filtre(lieux, RechercheSchema.Lieux, "Lieu de recherche");
        return Planifier(c => c.RechercherSchema(motif, t, l)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    public string RechercherSchema(string texte, bool casse, bool accents, bool motEntier, bool expression,
                                   string[] types, string[] lieux) {
        return RechercherSchema(new MotifRecherche(texte, casse, accents, motEntier, expression),
            RechercheSchema.Filtre(types, RechercheSchema.Types, "Type d'objet"),
            RechercheSchema.Filtre(lieux, RechercheSchema.Lieux, "Lieu de recherche"));
    }

    // Noms des colonnes visibles : celles de main par InfosColonnes (colonnes générées comprises
    // depuis 3.26), celles de temp et des bases attachées par table_info.
    List<string> ColonnesRecherche(string schema, string nom) {
        string id = Identifiant(nom);
        var lignes = schema == "main" ? InfosColonnes(id) : Lire("PRAGMA " + Identifiant(schema) + ".table_info(" + id + ")");
        var resultat = new List<string>();
        foreach (var r in lignes) {
            if (r.Length > 6 && r[6] is long && (long)r[6] == 1) continue;
            resultat.Add(r[1] as string ?? "");
        }
        return resultat;
    }

    static Hashtable Occurrence(string lieu, int[] p) {
        return new Hashtable {{"lieu", lieu}, {"debut", p[0]}, {"fin", p[1]}};
    }

    internal string RechercherSchema(MotifRecherche motif, HashSet<string> types, HashSet<string> lieux) {
        var chrono = Stopwatch.StartNew();
        var schemas = new List<string>();
        foreach (var r in Lire("PRAGMA database_list")) {
            string n = r[1] as string;
            if (n != null && !schemas.Contains(n)) schemas.Add(n);
        }
        // temp n'apparaît dans la liste qu'une fois créé : il est parcouru dans tous les cas.
        if (!schemas.Contains("temp")) schemas.Insert(Math.Min(1, schemas.Count), "temp");

        var objets = new List<Hashtable>();
        var avertissements = new List<Hashtable>();
        long total = 0;
        int trouves = 0, parcourus = 0;
        foreach (string schema in schemas) {
            var lignes = Lire("SELECT type,name,tbl_name,sql FROM " + Identifiant(schema) + ".sqlite_master " +
                "WHERE type IN ('table','view','index','trigger') AND name NOT LIKE 'sqlite!_%' ESCAPE '!' " +
                "ORDER BY CASE type WHEN 'table' THEN 0 WHEN 'view' THEN 1 WHEN 'index' THEN 2 ELSE 3 END, name COLLATE NOCASE");
            foreach (var r in lignes) {
                VerifierAnnulation();
                string type = (string)r[0], nom = r[1] as string ?? "", table = r[2] as string, sql = r[3] as string;
                if (!types.Contains(type)) continue;
                parcourus++;
                string libelle = schema + "." + nom;
                var occurrences = new List<Hashtable>();
                long nombre = 0;
                if (lieux.Contains("nom")) {
                    foreach (var p in motif.Trouver(nom, chrono, libelle)) {
                        if (++nombre <= RechercheSchema.OccurrencesParObjet) occurrences.Add(Occurrence("nom", p));
                    }
                }
                if (lieux.Contains("colonne") && (type == "table" || type == "view")) {
                    List<string> colonnes = null;
                    try { colonnes = ColonnesRecherche(schema, nom); }
                    catch (ErreurSql e) {
                        if (e.Code == 9) throw;
                        avertissements.Add(new Hashtable {{"schema", schema}, {"type", type}, {"nom", nom}, {"erreur", e.Message}});
                    }
                    if (colonnes != null) {
                        foreach (string colonne in colonnes) {
                            foreach (var p in motif.Trouver(colonne, chrono, libelle + "." + colonne)) {
                                if (++nombre > RechercheSchema.OccurrencesParObjet) continue;
                                var o = Occurrence("colonne", p);
                                o["colonne"] = colonne;
                                occurrences.Add(o);
                            }
                        }
                    }
                }
                if (lieux.Contains("sql") && sql != null) {
                    int ligne = 1, position = 0;
                    foreach (var p in motif.Trouver(sql, chrono, libelle)) {
                        if (++nombre > RechercheSchema.OccurrencesParObjet) continue;
                        for (; position < p[0]; position++) if (sql[position] == '\n') ligne++;
                        var o = Occurrence("sql", p);
                        o["ligne"] = ligne;
                        occurrences.Add(o);
                    }
                }
                if (nombre == 0) continue;
                total += nombre;
                trouves++;
                if (objets.Count >= RechercheSchema.ObjetsMax) continue;
                objets.Add(new Hashtable {
                    {"schema", schema}, {"type", type}, {"nom", nom}, {"table", table}, {"sql", sql},
                    {"nombre", nombre}, {"occurrences", occurrences},
                    {"partiel", nombre > RechercheSchema.OccurrencesParObjet}
                });
            }
        }
        return Json.Texte(new Hashtable {
            {"objets", objets}, {"total", total}, {"objetsTrouves", trouves}, {"parcourus", parcourus},
            {"schemas", schemas}, {"tronque", trouves > objets.Count}, {"avertissements", avertissements},
            {"dureeMs", chrono.ElapsedMilliseconds}
        });
    }
}
}
