namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;

public sealed partial class Session {
    public string ModifierVue(string nom, string ancien, string sql, long? confirmation) {
        return Planifier(c => c.ModifierVue(nom,ancien,sql,confirmation)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    // Conserver les positions exactes pour réécrire seulement les noms déclarés.
    sealed class MotVue {
        public int Debut, Fin;
        public string Valeur;
        public bool Cite;
        public bool Est(string mot) { return !Cite && String.Equals(Valeur,mot,StringComparison.OrdinalIgnoreCase); }
        public string Remplacer(string sql,string nom) {
            return sql.Substring(0,Debut) + Identifiant(nom) + sql.Substring(Fin);
        }
    }

    static IEnumerable<MotVue> MotsVue(string sql) {
        int i = 0;
        while ((i = DebutSql(sql,i)) < sql.Length) {
            int debut = i;
            char c = sql[i++];
            bool cite = "'\"[\x60".IndexOf(c) >= 0;
            string valeur;
            if (cite) {
                char fin = c == '[' ? ']' : c;
                while (true) {
                    int p = sql.IndexOf(fin,i);
                    if (p < 0) throw new ArgumentException("Délimiteur SQL non fermé.");
                    i = p+1;
                    if (c == '[' || i >= sql.Length || sql[i] != fin) break;
                    i++;
                }
                valeur = sql.Substring(debut+1,i-debut-2).Replace(new string(fin,2),fin.ToString());
            } else {
                if (CaractereNom(c)) while (i < sql.Length && CaractereNom(sql[i])) i++;
                valeur = sql.Substring(debut,i-debut);
            }
            yield return new MotVue {Debut=debut,Fin=i,Valeur=valeur,Cite=cite};
        }
    }

    static bool CaractereNom(char c) {
        return c >= 128 || Char.IsLetterOrDigit(c) || c == '_' || c == '$';
    }

    string SelectionVue(string sql) {
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        int debut = DebutSql(sql,0), fin = FinSql(sql,debut);
        if (DebutSql(sql,fin) != sql.Length) throw new ArgumentException("Une seule instruction SELECT est attendue.");
        sql = sql.Substring(debut,fin-debut);
        bool premier = true, selection = false;
        int profondeur = 0;
        foreach (var mot in MotsVue(sql)) {
            if (premier && !mot.Est("WITH") && !mot.Est("SELECT")) break;
            premier = false;
            if (mot.Est("(")) profondeur++;
            else if (mot.Est(")")) profondeur--;
            else if (profondeur == 0) {
                if (mot.Est("SELECT")) { selection = true; break; }
                if (mot.Est("DELETE") || mot.Est("UPDATE") || mot.Est("REPLACE") || mot.Est("INSERT") || mot.Est("VALUES")) break;
            }
        }
        if (!selection) throw new ArgumentException("Une seule instruction SELECT ou WITH … SELECT est attendue.");
        using (Preparer(sql)) { } // SQLite valide le texte, sans exécuter la sélection.
        return sql;
    }

    static string RenommerDeclaration(string sql,string nom,bool declencheur) {
        bool suivant = false;
        foreach (var mot in MotsVue(sql)) {
            if (suivant) return mot.Remplacer(sql,nom);
            suivant = mot.Est(declencheur ? "ON" : "VIEW");
        }
        throw new ArgumentException("Définition SQL impossible à relire.");
    }

    void ExecuterDefinition(string sql) {
        using (var instruction = Preparer(sql)) instruction.Avancer();
    }

    internal string ModifierVue(string nom,string ancien,string sql,long? confirmation) {
        if (LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (TransactionOuverte) throw new InvalidOperationException("Terminez la transaction avant de modifier une vue.");
        if (String.IsNullOrWhiteSpace(nom) || nom.Contains("\0")) throw new ArgumentException("Nom de vue invalide.");
        bool renommer = ancien != null;
        string cible = ancien ?? nom;
        Lire("BEGIN IMMEDIATE");
        try {
            long version = (long)Lire("PRAGMA main.schema_version")[0][0];
            string definition = null;
            var objets = Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_schema WHERE type IN ('view','trigger','table')");
            foreach (var r in objets) {
                if ((string)r[0] == "trigger") continue;
                if (MemeNom((string)r[1],cible) && (string)r[0] == "view") definition = (string)r[3];
                else if (MemeNom((string)r[1],nom)) throw new ArgumentException("Ce nom est déjà utilisé.");
            }
            if (renommer && definition == null) throw new ArgumentException("Vue introuvable.");
            string creation = renommer ? RenommerDeclaration(definition,nom,false)
                : "CREATE VIEW main." + Identifiant(nom) + " AS " + SelectionVue(sql);
            var dependances = new List<string>();
            var declencheurs = new List<string>();
            if (definition != null) {
                foreach (var r in objets) {
                    bool trigger = (string)r[0] == "trigger";
                    if (!trigger && ((string)r[0] != "view" || MemeNom((string)r[1],cible))) continue;
                    bool attache = trigger && MemeNom((string)r[2],cible);
                    if (attache) declencheurs.Add((string)r[3]);
                    foreach (var mot in MotsVue((string)r[3])) {
                        if (attache || MemeNom(mot.Valeur,cible)) {
                            dependances.Add((trigger ? "Déclencheur " : "Vue ") + r[1]);
                            break;
                        }
                    }
                }
                if ((!renommer || dependances.Count > 0) && confirmation != version) {
                    AnnulerTransaction();
                    return Json.Texte(new Hashtable {{"confirmer",true},{"version",version},{"dependances",dependances}});
                }
                ExecuterDefinition("DROP VIEW main." + Identifiant(cible));
            }
            ExecuterDefinition(creation);
            using (Preparer("SELECT * FROM main." + Identifiant(nom) + " LIMIT 0")) { }
            foreach (string trigger in declencheurs)
                ExecuterDefinition(renommer ? RenommerDeclaration(trigger,nom,true) : trigger);
            Lire("COMMIT");
            return "{\"confirmer\":false}";
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    // NOCASE de SQLite ne replie que les lettres ASCII.
    static bool MemeNom(string a,string b) {
        if (a.Length != b.Length) return false;
        for (int i=0;i<a.Length;i++) {
            if (a[i] == b[i]) continue;
            if (a[i] >= 128 || b[i] >= 128 || Char.ToUpperInvariant(a[i]) != Char.ToUpperInvariant(b[i])) return false;
        }
        return true;
    }
}
}
