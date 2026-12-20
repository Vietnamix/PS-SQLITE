namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

public sealed partial class Session {
    public string ConcevoirTable(string operation, string schema, string table, string ancienSql,
                                 string sql, string[] sources, bool confirme) {
        return Planifier(c => new ConcepteurTable(c, schema).Traiter(operation, table, ancienSql,
            sql, sources, confirme)).GetAwaiter().GetResult();
    }
}

// Le SQL est commun aux deux modes. Seul un CREATE TABLE entièrement lu et préparé
// peut fournir le corps transmis à la reconstruction ou les fragments d'un ALTER.
internal sealed class ConcepteurTable {
    readonly Connexion baseSql;
    readonly string schema, prefixe;
    readonly List<string> schemas;
    readonly bool clesActives;
    static string Id(string nom) { return ConcepteurIndex.Id(nom); }
    static bool Egal(string a, string b) { return ConcepteurIndex.MemeNom(a, b); }
    static ArgumentException Refus(string message) { return new ArgumentException(message); }
    static string NomValide(string nom) {
        if (String.IsNullOrWhiteSpace(nom) || nom.Contains("\0")) throw Refus("Nom vide ou invalide.");
        return nom;
    }
    static void NomTable(string nom) {
        if (NomValide(nom).StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw Refus("Le préfixe sqlite_ est réservé aux tables internes.");
    }

    sealed class Clause {
        internal string Genre, Nom = "", Valeur = "", Parente = "", Suppression = "NO ACTION", Maj = "NO ACTION";
        internal bool Auto, Differee;
        internal List<string> Colonnes = new List<string>(), Vers = new List<string>();
        internal Hashtable Donnees() {
            return new Hashtable {{"genre",Genre},{"nom",Nom},{"valeur",Valeur},{"auto",Auto},
                {"colonnes",Colonnes},{"parente",Parente},{"vers",Vers},{"suppression",Suppression},
                {"maj",Maj},{"differee",Differee}};
        }
    }

    sealed class Colonne {
        internal string Nom, Type, Sql, Source;
        internal List<Clause> Clauses = new List<Clause>();
        internal bool A(string genre) { return Clauses.Any(x => x.Genre == genre); }
        internal bool Generee { get { return A("VIRTUAL") || A("STORED"); } }
        internal Hashtable Donnees() {
            return new Hashtable {{"nom",Nom},{"type",Type},{"source",Source},
                {"clauses",Clauses.Select(x => x.Donnees())}};
        }
    }

    sealed class Definition {
        internal string Nom, Corps;
        internal bool Strict, SansRowid;
        internal List<Colonne> Colonnes = new List<Colonne>();
        internal List<Clause> Contraintes = new List<Clause>();
        internal IEnumerable<Clause> Toutes {
            get { return Colonnes.SelectMany(x => x.Clauses).Concat(Contraintes); }
        }
        internal Hashtable Donnees() {
            return new Hashtable {{"nom",Nom},{"strict",Strict},{"sansRowid",SansRowid},
                {"colonnes",Colonnes.Select(x => x.Donnees())},{"contraintes",Contraintes.Select(x => x.Donnees())}};
        }
        internal void Controler() {
            if (Colonnes.Count == 0) throw Refus("Ajoutez au moins une colonne.");
            var cles = Toutes.Where(x => x.Genre == "PRIMARY KEY").ToList();
            if (cles.Count > 1) throw Refus("Une seule clé primaire est permise. Regroupez ses colonnes.");
            if (SansRowid && cles.Count == 0) throw Refus("WITHOUT ROWID exige une clé primaire.");
            if (Strict && N.Version < 3037000) throw Refus("STRICT exige SQLite 3.37 ou plus.");
            foreach (var x in Colonnes) {
                if (x.Generee && N.Version < 3031000) throw Refus("Les colonnes générées exigent SQLite 3.31 ou plus.");
                if (Strict && !new[]{"INT","INTEGER","REAL","TEXT","BLOB","ANY"}.Any(t => Egal(t,x.Type)))
                    throw Refus("Type STRICT invalide pour « " + x.Nom + " ». Choisissez INT, INTEGER, REAL, TEXT, BLOB ou ANY.");
                if (x.Clauses.Any(a => a.Auto) && (!Egal(x.Type,"INTEGER") || SansRowid || !x.A("PRIMARY KEY")))
                    throw Refus("AUTOINCREMENT exige INTEGER PRIMARY KEY et interdit WITHOUT ROWID.");
                if (x.Generee && (x.A("DEFAULT") || x.A("PRIMARY KEY")))
                    throw Refus("La colonne générée « " + x.Nom + " » ne peut avoir ni DEFAULT ni clé primaire.");
            }
            foreach (var a in Toutes) {
                foreach (string n in a.Colonnes)
                    if (!Colonnes.Any(x => Egal(x.Nom,n))) throw Refus("Colonne de contrainte inconnue « " + n + " ».");
                if (a.Genre == "FOREIGN KEY" && a.Vers.Count != 0 && a.Vers.Count != a.Colonnes.Count)
                    throw Refus("La relation exige autant de colonnes parentes que de colonnes locales.");
            }
        }
    }

    // Les expressions restent des tranches du texte original, y compris les littéraux
    // contenant des virgules ou parenthèses. Ne jamais ignorer une clause inconnue.
    sealed class Lecteur {
        readonly string sql;
        readonly List<ConcepteurIndex.Jeton> jetons;
        int i;
        internal Lecteur(string texte) {
            if (String.IsNullOrWhiteSpace(texte) || texte.Contains("\0")) throw Refus("CREATE TABLE attendu.");
            sql = texte;
            jetons = ConcepteurIndex.Jetons(sql).Where(j => j.Type != 'b').ToList();
            if (jetons.Any(j => j.Type == 'e')) throw Refus("Citation ou commentaire non fermé.");
            if (jetons.Any(j => j.Type == 'c')) throw Refus("Les commentaires ne sont pas représentables dans la grille.");
            if (jetons.Any(j => (j.Type == 's' || j.Type == 'i') && sql.IndexOf('\r',j.Debut,j.Fin-j.Debut) >= 0))
                throw Refus("Retour chariot dans une citation que l’éditeur SQL normaliserait.");
        }
        string Ici { get { return i == jetons.Count ? "" : Tranche(i,i+1); } }
        string Tranche(int a, int b) {
            return a == b ? "" : sql.Substring(jetons[a].Debut, jetons[b-1].Fin - jetons[a].Debut);
        }
        bool Prendre(string mot) {
            if (!Egal(Ici,mot)) return false;
            i++;
            return true;
        }
        ArgumentException Inconnu() {
            return Refus("Construction non prise en charge près de « " + (Ici == "" ? "fin du texte" : Ici) + " ».");
        }
        void Exiger(string mot) {
            if (!Prendre(mot)) throw Refus("« " + mot + " » attendu près de « " + Ici + " ».");
        }
        string Nom() {
            if (i == jetons.Count || jetons[i].Type == 'p') throw Inconnu();
            string n = ConcepteurIndex.SansCitation(Ici);
            i++;
            return NomValide(n);
        }
        List<string> Liste() {
            Exiger("(");
            var noms = new List<string>();
            do { noms.Add(Nom()); } while (Prendre(","));
            Exiger(")");
            return noms;
        }
        string Expression() {
            Exiger("(");
            int debut = i, niveau = 1;
            while (i < jetons.Count) {
                if (Ici == ";") throw Inconnu();
                if (Prendre("(")) niveau++;
                else if (Prendre(")")) {
                    if (--niveau == 0) {
                        if (i-1 == debut) throw Refus("Expression vide.");
                        return Tranche(debut,i-1);
                    }
                } else i++;
            }
            throw Refus("Expression sans parenthèse fermante.");
        }
        static readonly string[] Debuts = {"PRIMARY","UNIQUE","NOT","NULL","DEFAULT","CHECK","COLLATE",
            "REFERENCES","CONSTRAINT","GENERATED","AS","FOREIGN","ON","AUTOINCREMENT","DEFERRABLE"};
        bool Fin() { return i == jetons.Count || Ici == "," || Ici == ")"; }
        string Fragment() {
            int debut = i;
            while (!Fin() && !Debuts.Any(m => Egal(m,Ici))) {
                if (Ici == "(") Expression();
                else if (Ici == ";") throw Inconnu();
                else i++;
            }
            return Tranche(debut,i);
        }
        string Action() {
            if (Prendre("CASCADE")) return "CASCADE";
            if (Prendre("RESTRICT")) return "RESTRICT";
            if (Prendre("NO")) { Exiger("ACTION"); return "NO ACTION"; }
            Exiger("SET");
            if (Prendre("NULL")) return "SET NULL";
            Exiger("DEFAULT");
            return "SET DEFAULT";
        }
        void Relation(Clause a) {
            a.Parente = Nom();
            if (Ici == "(") a.Vers = Liste();
            bool suppression = false, maj = false;
            while (Prendre("ON")) {
                if (!suppression && Prendre("DELETE")) { suppression = true; a.Suppression = Action(); }
                else if (!maj && Prendre("UPDATE")) { maj = true; a.Maj = Action(); }
                else throw Inconnu();
            }
            if (Prendre("DEFERRABLE")) {
                Exiger("INITIALLY");
                Exiger("DEFERRED");
                a.Differee = true;
            }
        }
        Clause Contrainte(Colonne x) {
            var a = new Clause();
            if (Prendre("CONSTRAINT")) a.Nom = Nom();
            if (Prendre("PRIMARY")) { Exiger("KEY"); a.Genre = "PRIMARY KEY"; }
            else if (Prendre("UNIQUE")) a.Genre = "UNIQUE";
            else if (Prendre("CHECK")) { a.Genre = "CHECK"; a.Valeur = Expression(); return a; }
            else if (x == null && Prendre("FOREIGN")) { Exiger("KEY"); a.Genre = "FOREIGN KEY"; }
            else if (x == null) throw Inconnu();
            else if (Prendre("REFERENCES")) a.Genre = "FOREIGN KEY";
            else if (Prendre("NOT")) { Exiger("NULL"); a.Genre = "NOT NULL"; return a; }
            else if (Prendre("COLLATE")) { a.Genre = "COLLATE"; a.Valeur = Nom(); return a; }
            else if (Prendre("DEFAULT")) {
                a.Genre = "DEFAULT";
                if (Prendre("NULL")) a.Valeur = Tranche(i-1,i);
                else a.Valeur = Fragment();
                if (a.Valeur == "") throw Refus("Valeur DEFAULT attendue.");
                return a;
            } else if (Egal(Ici,"GENERATED") || Egal(Ici,"AS")) {
                if (Prendre("GENERATED")) Exiger("ALWAYS");
                Exiger("AS");
                a.Valeur = Expression();
                if (Prendre("STORED")) a.Genre = "STORED";
                else { Prendre("VIRTUAL"); a.Genre = "VIRTUAL"; }
                return a;
            } else throw Inconnu();
            if (x == null) a.Colonnes = Liste();
            else a.Colonnes.Add(x.Nom);
            if (a.Genre == "FOREIGN KEY") {
                if (x == null) Exiger("REFERENCES");
                Relation(a);
            } else if (x != null && a.Genre == "PRIMARY KEY") a.Auto = Prendre("AUTOINCREMENT");
            return a;
        }
        internal Definition Lire(string schema) {
            var d = new Definition();
            Exiger("CREATE");
            if ((Prendre("TEMP") || Prendre("TEMPORARY")) && !Egal(schema,"temp"))
                throw Refus("Choisissez le schéma temp pour une table temporaire.");
            Exiger("TABLE");
            d.Nom = Nom();
            if (Prendre(".")) {
                if (!Egal(d.Nom,schema)) throw Refus("Le schéma SQL doit correspondre au schéma sélectionné.");
                d.Nom = Nom();
            }
            NomTable(d.Nom);
            int corps = i;
            Exiger("(");
            do {
                if (new[]{"CONSTRAINT","PRIMARY","FOREIGN","CHECK","UNIQUE"}.Any(m => Egal(m,Ici))) {
                    d.Contraintes.Add(Contrainte(null));
                    continue;
                }
                if (d.Contraintes.Count > 0) throw Inconnu();
                int debut = i;
                var x = new Colonne {Nom = Nom(), Type = Fragment()};
                if (d.Colonnes.Any(y => Egal(y.Nom,x.Nom))) throw Refus("Nom de colonne en double « " + x.Nom + " ».");
                while (!Fin()) {
                    Clause a = Contrainte(x);
                    if (a.Genre != "FOREIGN KEY" && a.Genre != "CHECK" && x.A(a.Genre))
                        throw Refus("Clause répétée « " + a.Genre + " » sur « " + x.Nom + " ».");
                    x.Clauses.Add(a);
                }
                x.Sql = Tranche(debut,i);
                d.Colonnes.Add(x);
            } while (Prendre(","));
            Exiger(")");
            if (Ici != ";" && Ici != "") {
                do {
                    if (!d.Strict && Prendre("STRICT")) d.Strict = true;
                    else if (!d.SansRowid && Prendre("WITHOUT")) { Exiger("ROWID"); d.SansRowid = true; }
                    else throw Inconnu();
                } while (Prendre(","));
            }
            d.Corps = Tranche(corps,i);
            Prendre(";");
            if (i != jetons.Count) throw Refus("Une seule instruction CREATE TABLE est attendue.");
            d.Controler();
            return d;
        }
    }

    internal ConcepteurTable(Connexion c, string demande) {
        baseSql = c;
        schemas = c.Lire("PRAGMA database_list").Select(r => (string)r[1]).ToList();
        if (!schemas.Contains("temp")) schemas.Insert(1,"temp");
        schema = schemas.Find(s => Egal(s,demande));
        if (schema == null) throw Refus("Schéma absent de cette connexion.");
        prefixe = Id(schema) + ".";
        clesActives = c.Lire("PRAGMA foreign_keys").Any(r => (long)r[0] == 1);
    }
    List<object[]> Pragma(string nom, string objet) {
        return baseSql.Lire("PRAGMA " + prefixe + nom + "(" + Id(objet) + ")");
    }
    List<object[]> Catalogue() {
        return baseSql.Lire("SELECT name,sql,type,tbl_name FROM " + prefixe +
            "sqlite_master WHERE sql IS NOT NULL ORDER BY name COLLATE NOCASE");
    }
    static bool Virtuelle(object[] r) {
        return (string)r[2] == "table" && Regex.IsMatch((string)r[1],@"^\s*CREATE\s+VIRTUAL\s+TABLE\b",RegexOptions.IgnoreCase);
    }
    static bool Memes(IEnumerable<string> a, IEnumerable<string> b) {
        return a.Count() == b.Count() && a.Zip(b,Egal).All(v => v);
    }

    void Recouper(Definition d) {
        // Le socle sait lire les colonnes masquées de main. Dans les autres schémas,
        // le repli ne renvoie que les colonnes ordinaires, le CREATE conserve les autres.
        var infos = schema == "main" ? baseSql.InfosColonnes(Id(d.Nom)) : Pragma("table_info",d.Nom);
        bool complet = schema == "main" && N.Version >= 3026000;
        var liste = d.Colonnes.Where(x => complet || !x.Generee).ToList();
        var pk = d.Toutes.FirstOrDefault(a => a.Genre == "PRIMARY KEY");
        if (liste.Count != infos.Count) throw Refus("Nombre de colonnes incohérent.");
        for (int i = 0; i < liste.Count; i++) {
            Colonne x = liste[i];
            object[] r = infos[i];
            int rang = pk == null ? 0 : pk.Colonnes.FindIndex(n => Egal(n,x.Nom))+1;
            if (x.Nom != (string)r[1] || rang != (long)r[5] ||
                (complet && (long)r[6] != (x.A("STORED") ? 3 : x.Generee ? 2 : 0)) ||
                (x.A("NOT NULL") && (long)r[3] == 0) || x.A("DEFAULT") != (r[4] != null))
                throw Refus("Métadonnées incohérentes pour « " + x.Nom + " ».");
        }
        var uniques = d.Toutes.Where(a => a.Genre == "UNIQUE").ToList();
        foreach (var r in Pragma("index_list",d.Nom)) {
            if ((string)r[3] != "u") continue;
            var cles = Pragma("index_xinfo",(string)r[1]).Where(z => (long)z[5] == 1).ToList();
            var noms = cles.Select(z => (string)z[2]).ToList();
            if (!uniques.Any(a => Memes(a.Colonnes,noms)) || cles.Any(z => (long)z[3] != 0))
                throw Refus("Index UNIQUE non représentable « " + r[1] + " ».");
            uniques.RemoveAll(a => Memes(a.Colonnes,noms));
        }
        // SQLite peut fusionner un UNIQUE avec la clé primaire.
        if (uniques.Any(a => pk == null || !Memes(pk.Colonnes,a.Colonnes))) throw Refus("Contrainte UNIQUE incohérente.");
        var relations = d.Toutes.Where(a => a.Genre == "FOREIGN KEY").ToList();
        foreach (var groupe in Pragma("foreign_key_list",d.Nom).GroupBy(r => r[0])) {
            var lignes = groupe.OrderBy(r => (long)r[1]).ToList();
            var r0 = lignes[0];
            var cle = relations.Find(a => Egal(a.Parente,(string)r0[2]) && a.Maj == (string)r0[5] &&
                a.Suppression == (string)r0[6] && Memes(a.Colonnes,lignes.Select(r => (string)r[3])) &&
                Memes(a.Vers,lignes.Where(r => r[4] != null).Select(r => (string)r[4])));
            if (cle == null) throw Refus("Clé étrangère incohérente vers « " + r0[2] + " ».");
            relations.Remove(cle);
        }
        if (relations.Count > 0) throw Refus("Clé étrangère absente du catalogue.");
    }

    Definition Charger(string table, string attendu, Hashtable reponse) {
        NomTable(table);
        var objets = Catalogue();
        var ligne = objets.Find(r => (string)r[2] == "table" && (string)r[0] == table);
        if (ligne == null) throw Refus("Table « " + table + " » introuvable. Actualisez le schéma.");
        if (Virtuelle(ligne) || (schema == "main" && (string)baseSql.InfoTable(table)[2] != "table") ||
            (schema != "main" && objets.Any(r => Virtuelle(r) && table.StartsWith((string)r[0]+"_",StringComparison.OrdinalIgnoreCase))))
            throw Refus("Table virtuelle ou auxiliaire « " + table + " » non modifiable.");
        string sql = (string)ligne[1];
        if (reponse == null && sql != attendu) throw Refus("La définition de « " + table + " » a changé. Rouvrez la table.");
        try {
            var d = new Lecteur(sql).Lire(schema);
            if (d.Nom != table) throw Refus("Nom différent du catalogue.");
            Recouper(d);
            foreach (var x in d.Colonnes) x.Source = x.Nom;
            if (reponse != null) {
                reponse["definition"] = d.Donnees();
                reponse["ancienSql"] = sql;
            }
            return d;
        } catch (ArgumentException e) {
            string raison = "Impossible de modifier « " + table + " ». " + e.Message + " Utilisez le script CREATE existant.";
            if (reponse == null) throw Refus(raison);
            reponse["refus"] = raison;
            reponse["script"] = sql + ";";
            return null;
        }
    }

    static bool Cite(string sql, string nom) {
        return ConcepteurIndex.Jetons(sql).Any(j => (j.Type == 'w' || j.Type == 'i' || j.Type == 's') &&
            Egal(ConcepteurIndex.SansCitation(sql.Substring(j.Debut,j.Fin-j.Debut)),nom));
    }
    string ObstacleSuppression(Definition avant, Colonne x) {
        if (N.Version < 3035000) return "DROP COLUMN exige SQLite 3.35 ou plus";
        foreach (var a in avant.Toutes) {
            if (a.Colonnes.Any(n => Egal(n,x.Nom))) return "colonne utilisée par " + a.Genre;
            if ((a.Genre == "CHECK" || a.Genre == "STORED" || a.Genre == "VIRTUAL") && Cite(a.Valeur,x.Nom))
                return "expression " + a.Genre + " dépendante";
        }
        foreach (var r in Catalogue()) {
            string type = (string)r[2], nom = (string)r[0], sql = (string)r[1];
            if (type == "table") {
                if (!Virtuelle(r) && Cite(sql,avant.Nom) && Pragma("foreign_key_list",nom).Any(f =>
                    Egal((string)f[2],avant.Nom) && Egal(f[4] as string,x.Nom))) return "clé étrangère de « " + nom + " »";
            } else if ((Egal((string)r[3],avant.Nom) || Cite(sql,avant.Nom)) && Cite(sql,x.Nom))
                return "dépendance de « " + nom + " »";
        }
        return null;
    }
    string ObstacleAjout(Colonne x) {
        if (x.A("PRIMARY KEY") || x.A("UNIQUE")) return "ADD COLUMN interdit PRIMARY KEY et UNIQUE";
        if (x.A("STORED")) return "ADD COLUMN interdit une colonne générée STORED";
        var defaut = x.Clauses.Find(a => a.Genre == "DEFAULT");
        bool nul = defaut == null || Egal(defaut.Valeur,"NULL");
        if (!nul && (defaut.Valeur.StartsWith("(") ||
            new[]{"CURRENT_DATE","CURRENT_TIME","CURRENT_TIMESTAMP"}.Any(n => Egal(n,defaut.Valeur))))
            return "ADD COLUMN exige un DEFAULT constant sans parenthèses";
        if (nul && x.A("NOT NULL")) return "ADD COLUMN avec NOT NULL exige un DEFAULT non nul";
        if (!nul && x.A("FOREIGN KEY") && clesActives) return "REFERENCES exige un DEFAULT NULL quand foreign_keys est actif";
        return null;
    }

    // Comparer les noms structurés après renommage. Les expressions libres ne sont
    // jamais réécrites par substitution de texte.
    static string Signature(IEnumerable<Clause> clauses, Definition avant, Definition apres) {
        Func<string,string> cible = n => {
            if (avant == null) return n;
            var x = apres.Colonnes.Find(y => Egal(y.Source,n));
            return x == null ? n : x.Nom;
        };
        return Json.Texte(clauses.Select(a => {
            bool ici = avant != null && Egal(a.Parente,avant.Nom);
            return new object[]{a.Genre,a.Nom,a.Auto,a.Valeur,a.Colonnes.Select(cible),
                ici ? apres.Nom : a.Parente, ici ? a.Vers.Select(cible) : a.Vers, a.Suppression,a.Maj,a.Differee};
        }));
    }
    static bool Change(IEnumerable<Clause> a, IEnumerable<Clause> b, Definition avant, Definition apres) {
        return Signature(a,avant,apres) != Signature(b,null,apres);
    }

    string Plan(Definition avant, Definition apres, List<string> commandes) {
        string alter = "ALTER TABLE " + prefixe + Id(avant.Nom) + " ";
        if (avant.Strict != apres.Strict) return "Changement du mode STRICT.";
        if (avant.SansRowid != apres.SansRowid) return "Changement de WITHOUT ROWID.";
        var restants = avant.Colonnes.Where(x => apres.Colonnes.Any(y => y.Source == x.Nom)).ToList();
        if (!restants.Any(x => !x.Generee)) return "La suppression retirerait la dernière colonne ordinaire.";
        if (!restants.Select(x => x.Nom).SequenceEqual(apres.Colonnes.Take(restants.Count).Select(y => y.Source)))
            return "Réorganisation des colonnes ou insertion avant la fin.";
        foreach (var x in avant.Colonnes.Except(restants)) {
            var motif = ObstacleSuppression(avant,x);
            if (motif != null) return "Suppression de « " + x.Nom + " » impossible par ALTER, " + motif + ".";
            commandes.Add(alter + "DROP COLUMN " + Id(x.Nom) + ";");
        }
        if (Change(avant.Contraintes,apres.Contraintes,avant,apres)) return "Modification des contraintes de table.";
        for (int i = 0; i < restants.Count; i++) {
            Colonne x = restants[i], y = apres.Colonnes[i];
            if (x.Type != y.Type) return "Changement de type de « " + x.Nom + " ».";
            if (Change(x.Clauses,y.Clauses,avant,apres)) return "Modification des contraintes ou de l’expression de « " + x.Nom + " ».";
            if (x.Nom == y.Nom) continue;
            if (N.Version < 3025000) return "Renommage de « " + x.Nom + " ». RENAME COLUMN exige SQLite 3.25 ou plus.";
            if (restants.Skip(i+1).Any(z => Egal(z.Nom,y.Nom))) return "Renommages en conflit vers « " + y.Nom + " ».";
            commandes.Add(alter + "RENAME COLUMN " + Id(x.Nom) + " TO " + Id(y.Nom) + ";");
        }
        foreach (var y in apres.Colonnes.Skip(restants.Count)) {
            var motif = ObstacleAjout(y);
            if (motif != null) return "Ajout de « " + y.Nom + " », " + motif + ".";
            commandes.Add(alter + "ADD COLUMN " + y.Sql + ";");
        }
        if (avant.Nom != apres.Nom) {
            if (Egal(avant.Nom,apres.Nom)) return "Renommage de la table limité à la casse.";
            if (N.Version < 3026000) {
                foreach (var r in Catalogue()) {
                    if (!Cite((string)r[1],avant.Nom)) continue;
                    string type = (string)r[2], nom = (string)r[0];
                    if (N.Version < 3025000 && (type == "view" || type == "trigger"))
                        return "Renommage de la table citée par « " + nom + " » avant SQLite 3.25.";
                    if (!clesActives && type == "table" && !Virtuelle(r) &&
                        Pragma("foreign_key_list",nom).Any(f => Egal((string)f[2],avant.Nom)))
                        return "Renommage avec clé étrangère de « " + nom + " » et foreign_keys inactif avant SQLite 3.26.";
                }
            }
            commandes.Add(alter + "RENAME TO " + Id(apres.Nom) + ";");
        }
        return null;
    }

    static void Associer(Definition avant, Definition apres, string[] sources) {
        if (sources != null && sources.Length != apres.Colonnes.Count) throw Refus("Précisez une source par colonne.");
        var utilisees = new HashSet<string>();
        for (int i = 0; i < apres.Colonnes.Count; i++) {
            var y = apres.Colonnes[i];
            string nom = sources == null ? y.Nom : sources[i];
            if (String.IsNullOrEmpty(nom)) continue;
            var x = avant.Colonnes.Find(a => Egal(a.Nom,nom));
            if (x == null) {
                if (sources != null) throw Refus("Colonne source inconnue « " + nom + " ».");
                continue;
            }
            if (!utilisees.Add(x.Nom)) throw Refus("Source en double « " + x.Nom + " ».");
            y.Source = x.Nom;
        }
        // SQLite accepte parfois un nom entre guillemets doubles devenu introuvable
        // comme littéral. Ne pas laisser un CHECK ou un calcul changer ainsi de sens.
        foreach (var x in avant.Colonnes.Where(x => !apres.Colonnes.Any(y => Egal(x.Nom,y.Nom)))) {
            foreach (var a in apres.Toutes.Where(a => a.Genre == "CHECK" || a.Genre == "VIRTUAL" || a.Genre == "STORED")) {
                if (ConcepteurIndex.Jetons(a.Valeur).Any(j => j.Type == 'i' &&
                    Egal(ConcepteurIndex.SansCitation(a.Valeur.Substring(j.Debut,j.Fin-j.Debut)),x.Nom)))
                    throw Refus("Adaptez l’expression " + a.Genre + " qui cite encore « " + x.Nom + " ».");
            }
        }
    }

    internal string Traiter(string operation, string table, string ancienSql, string sql, string[] sources, bool confirme) {
        var resultat = new Hashtable {{"foreignKeys",clesActives},{"version",N.Version},{"schema",schema}};
        bool ecrire = operation == "appliquer";
        if (ecrire && (baseSql.LectureSeule || !confirme)) throw Refus("Lecture seule ou confirmation manquante.");
        if (baseSql.TransactionOuverte) throw Refus("Terminez la transaction de la base avant de concevoir une table.");
        baseSql.Lire(ecrire ? "BEGIN IMMEDIATE" : "BEGIN");
        try {
            if (operation == "charger") {
                resultat["schemas"] = schemas;
                resultat["collations"] = baseSql.Lire("PRAGMA collation_list").Select(r => r[1]);
                resultat["tables"] = Catalogue().Where(r => (string)r[2] == "table" && !Virtuelle(r) &&
                    !((string)r[0]).StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase)).Select(r => r[0]);
                if (table != null) Charger(table,null,resultat);
            } else {
                Definition avant = table == null ? null : Charger(table,ancienSql,null);
                var d = new Lecteur(sql).Lire(schema);
                if (avant != null) Associer(avant,d,sources);
                string creation = "CREATE TABLE " + prefixe + Id(d.Nom) + " " + d.Corps + ";";
                string essai = avant != null && Egal(table,d.Nom)
                    ? "CREATE TABLE " + prefixe + Id("essai_" + Guid.NewGuid().ToString("N")) + " " + d.Corps : creation;
                // Préparer le texte saisi aussi, avant de remplacer son en-tête.
                if (avant == null && !Egal(schema,"temp") && sql != creation) {
                    using (baseSql.Preparer(sql)) { }
                }
                using (baseSql.Preparer(essai)) { }
                var commandes = new List<string>();
                string motif = null;
                if (avant == null) commandes.Add(creation);
                else {
                    motif = Plan(avant,d,commandes);
                    resultat["supprimees"] = avant.Colonnes.Where(x => !d.Colonnes.Any(y => y.Source == x.Nom && (!y.Generee || x.Generee)))
                        .Select(x => x.Nom);
                }
                if (motif != null) {
                    if (ecrire) throw Refus("Reconstruction nécessaire. " + motif);
                    commandes.Clear();
                    resultat["motif"] = motif;
                    resultat["reconstruction"] = new Hashtable {
                        {"schema",schema},{"table",table},{"nouveauNom",d.Nom == table ? null : d.Nom},{"corps",d.Corps},
                        {"colonnes",d.Colonnes.Where(y => !y.Generee).Select(y =>
                            new Hashtable {{"cible",y.Nom},{"source",y.Source}})}
                    };
                }
                resultat["definition"] = d.Donnees();
                resultat["sql"] = creation;
                resultat["instructions"] = commandes;
                if (ecrire) {
                    if (commandes.Count == 0) throw Refus("Aucun changement à appliquer.");
                    foreach (string commande in commandes)
                        using (var instruction = baseSql.Preparer(commande)) { instruction.Avancer(); }
                    if (avant == null) {
                        var anomalies = Pragma("foreign_key_check",d.Nom);
                        if (anomalies.Count > 0) throw Refus("Échec de la vérification des clés étrangères. Création annulée.");
                        resultat["verificationCles"] = anomalies;
                    }
                    resultat["ok"] = true;
                }
            }
            string json = Json.Texte(resultat);
            baseSql.Lire("COMMIT");
            return json;
        } catch (ErreurSql e) {
            baseSql.AnnulerTransaction();
            if (e.Code == 9) throw;
            string message = e.Message.Contains("already exists") ? "Ce nom existe déjà. " :
                e.Message.Contains("no such column") ? "Colonne inconnue. Vérifiez les expressions CHECK et générées. " :
                e.Message.Contains("CHECK constraint failed") ? "Des lignes existantes ne respectent pas la contrainte CHECK. " :
                e.Message.Contains("foreign key mismatch") ? "Clé étrangère incompatible avec la table parente. " :
                e.Message.Contains("syntax error") ? "Erreur de syntaxe SQL. " : "SQLite refuse la définition. ";
            throw new ErreurSql(e.Code,message + e.Message,e.Position,e.CodeEtendu);
        } catch {
            baseSql.AnnulerTransaction();
            throw;
        }
    }
}
}
