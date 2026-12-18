namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

public sealed partial class Session {
    public string EditerDonnees(string table, string action, int plafond, long version,
                                string[] origine, string[] saisies) {
        return Planifier(c => c.EditerDonnees(table,action,plafond,version,origine,saisies))
            .GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    internal string EditerDonnees(string table, string action, int plafond, long version,
                                 string[] origine, string[] saisies) {
        bool lecture = action == "lire" || action == "recharger";
        if (!lecture && action != "ajouter" && action != "modifier" && action != "supprimer")
            throw new ArgumentException("Opération d’édition inconnue.");
        if (!lecture && LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (N.sqlite3_get_autocommit(db) == 0)
            throw new InvalidOperationException("Terminez la transaction ouverte dans cette session avant de continuer.");

        // Une seule tâche et un seul instantané pour le schéma, la ligne et sa relecture.
        var edition = new Edition(this);
        Lire(lecture ? "BEGIN" : "BEGIN IMMEDIATE");
        try {
            edition.Decrire(table);
            string resultat = action == "lire" ? edition.LirePage(plafond)
                : edition.Traiter(action,version,origine,saisies);
            VerifierAnnulation();
            if (edition.Ignorer) AnnulerTransaction();
            else Lire("COMMIT");
            return resultat;
        } catch (ErreurSql e) {
            AnnulerTransaction();
            if (e.Code == 9 || edition.Journal.Count == 0) throw;
            // Une clé étrangère différée peut encore échouer à la validation.
            return Json.Texte(new Hashtable {{"erreur",e.Message},{"code",e.Code},{"journal",edition.Journal}});
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    sealed class Edition {
        internal bool Ignorer;
        readonly Connexion c;
        readonly List<Hashtable> colonnes = new List<Hashtable>();
        readonly List<string> noms = new List<string>();
        readonly List<int> cle = new List<int>();
        internal readonly List<Hashtable> Journal = new List<Hashtable>();
        static readonly CultureInfo Culture = CultureInfo.InvariantCulture;
        string cible, raison, projection;
        long version;

        internal Edition(Connexion connexion) { c = connexion; }

        static string Affinite(string type, bool stricte) {
            string t = type.ToUpperInvariant();
            if (stricte && t == "ANY") return "ANY";
            if (t.Contains("INT")) return "INTEGER";
            if (t.Contains("CHAR") || t.Contains("CLOB") || t.Contains("TEXT")) return "TEXT";
            if (t.Contains("BLOB") || t.Length == 0) return "BLOB";
            if (t.Contains("REAL") || t.Contains("FLOA") || t.Contains("DOUB")) return "REAL";
            return "NUMERIC";
        }

        internal void Decrire(string table) {
            object[] info = c.InfoTable(table);
            if (info == null || (string)info[2] == "view" || table.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("Table utilisateur introuvable.");
            bool sansRowid = (long)info[4] != 0;
            version = (long)c.Lire("PRAGMA main.schema_version")[0][0];
            string id = Identifiant(table);
            cible = "main."+id;
            var primaires = new SortedDictionary<long,int>();
            var declares = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            // L’indice zéro est réservé à l’identité cachée, même pour WITHOUT ROWID.
            noms.Add("NULL");
            foreach (var r in c.InfosColonnes(id)) {
                string nom = (string)r[1], type = (string)r[2];
                declares.Add(nom);
                if ((long)r[6] == 1) continue;
                long rang = (long)r[5];
                if (rang > 0) primaires.Add(rang,noms.Count);
                string affinite = Affinite(type,(long)info[5] != 0);
                colonnes.Add(new Hashtable {
                    {"nom",nom},{"type",type},{"affinite",affinite},{"primaire",rang},{"defaut",r[4]},
                    {"generee",(long)r[6] != 0},{"modifiable",(long)r[6] == 0 && !(type.Length > 0 && affinite == "BLOB")}
                });
                noms.Add(Identifiant(nom));
            }
            if ((string)info[2] != "table")
                raison = "Lecture seule. L’identité des lignes de cette table virtuelle ou auxiliaire n’est pas garantie.";
            else if (sansRowid) {
                cle.AddRange(primaires.Values);
                if (cle.Count == 0) raison = "Lecture seule. Aucune clé primaire accessible.";
            } else {
                foreach (string alias in new[]{"rowid","_rowid_","oid"}) {
                    if (declares.Contains(alias)) continue;
                    noms[0] = Identifiant(alias);
                    cle.Add(0);
                    break;
                }
                // Une vraie INTEGER PRIMARY KEY est encore un alias si les trois noms sont masqués.
                // INTEGER PRIMARY KEY DESC possède au contraire son propre index.
                if (cle.Count == 0 && primaires.Count == 1 &&
                    String.Equals((string)colonnes[primaires[1]-1]["type"],"INTEGER",StringComparison.OrdinalIgnoreCase) &&
                    !c.Lire("PRAGMA main.index_list("+id+")").Exists(r => (string)r[3] == "pk"))
                    cle.Add(primaires[1]);
                if (cle.Count == 0)
                    raison = "Lecture seule. Les trois noms du rowid sont masqués et aucun alias entier ne permet d’identifier la ligne.";
            }
            if (c.LectureSeule) raison = "Base ouverte en lecture seule.";
            else if (raison == null && N.Version < 3035000)
                raison = "Lecture seule. La modification des lignes demande SQLite 3.35 ou plus récent (RETURNING) ; "+
                         "version présente : "+N.VersionTexte+".";
            projection = String.Join(", ",noms);
        }

        // Les préfixes gardent les Int64, les dates textuelles, NULL et les BLOB intacts
        // au passage par JSON, JavaScript et les deux versions de PowerShell.
        static string Encoder(object valeur) {
            if (valeur == null) return "n";
            if (valeur is byte[]) return "b"+Convert.ToBase64String((byte[])valeur);
            if (valeur is long) return "i"+((long)valeur).ToString(Culture);
            if (valeur is double) return "r"+((double)valeur).ToString("R",Culture);
            return "s"+(string)valeur;
        }

        static object Decoder(string valeur) {
            if (valeur == "n") return null;
            if (!String.IsNullOrEmpty(valeur)) {
                string contenu = valeur.Substring(1);
                switch (valeur[0]) {
                    case 'b': return Convert.FromBase64String(contenu);
                    case 'i': return Int64.Parse(contenu,Culture);
                    case 'r': return Double.Parse(contenu,NumberStyles.Float,Culture);
                    case 's': return contenu;
                }
            }
            throw new ArgumentException("Valeur d’origine invalide.");
        }

        static object Convertir(string saisie, string affinite) {
            if (saisie == "n") return null;
            if (String.IsNullOrEmpty(saisie) || saisie[0] != 's')
                throw new ArgumentException("Texte ou NULL attendu.");
            string texte = saisie.Substring(1);
            if (affinite == "TEXT" || affinite == "BLOB" || affinite == "ANY" || texte.Contains("\0")) return texte;
            long entier;
            double reel;
            if (affinite != "REAL" && Int64.TryParse(texte,NumberStyles.Integer,Culture,out entier)) return entier;
            if (Double.TryParse(texte,NumberStyles.Float,Culture,out reel) &&
                !Double.IsNaN(reel) && !Double.IsInfinity(reel)) return reel;
            return texte;
        }

        Instruction Preparer(string sql, List<object> parametres) {
            Journal.Add(new Hashtable {{"sql",sql},{"valeurs",parametres}});
            var st = c.Preparer(sql);
            try {
                for (int i=0;i<parametres.Count;i++) st.Lier(i+1,parametres[i]);
                return st;
            } catch { st.Dispose(); throw; }
        }

        string[] Ligne(Instruction st) {
            var ligne = new string[noms.Count];
            for (int i=0;i<ligne.Length;i++) ligne[i] = Encoder(st.LireColonne(i));
            return ligne;
        }

        internal string LirePage(int plafond) {
            if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
            var b = new StringBuilder("{\"lignes\":[");
            using (var st = Preparer("SELECT "+projection+" FROM "+cible+" LIMIT ?",new List<object>{plafond})) {
                bool debut = true;
                while (st.Avancer()) {
                    if (!debut) b.Append(',');
                    debut = false;
                    Json.Ajouter(b,Ligne(st));
                    if (b.Length > 32*1024*1024) throw new ArgumentException("Résultat trop volumineux. Réduisez le plafond.");
                }
            }
            b.Append("],\"colonnes\":").Append(Json.Texte(colonnes));
            b.Append(",\"raison\":").Append(Json.Texte(raison));
            b.Append(",\"identite\":").Append(Json.Texte(cle.ConvertAll(i => i == 0 ? "rowid" : (string)colonnes[i-1]["nom"])));
            b.Append(",\"version\":").Append(version);
            return b.Append(",\"journal\":").Append(Json.Texte(Journal)).Append('}').ToString();
        }

        string Filtre(string[] origine, List<object> valeurs, bool verifier) {
            if (origine == null || origine.Length != noms.Count) throw new ArgumentException("Ligne d’origine incomplète.");
            var tests = new List<string>();
            foreach (int i in cle) {
                tests.Add(noms[i]+" IS ?");
                valeurs.Add(Decoder(origine[i]));
            }
            // Une collation NOCASE ne doit pas masquer un changement de casse.
            if (verifier) {
                for (int i=1;i<noms.Count;i++) {
                    tests.Add(noms[i]+" COLLATE BINARY IS ?");
                    valeurs.Add(Decoder(origine[i]));
                }
            }
            return " WHERE "+String.Join(" AND ",tests);
        }

        string[] Relire(string[] origine) {
            var valeurs = new List<object>();
            string sql = "SELECT "+projection+" FROM "+cible+Filtre(origine,valeurs,false);
            using (var st = Preparer(sql,valeurs)) {
                if (!st.Avancer()) return null;
                string[] ligne = Ligne(st);
                if (st.Avancer()) throw new InvalidOperationException("Identité ambiguë.");
                return ligne;
            }
        }

        internal string Traiter(string action, long attendue, string[] origine, string[] saisies) {
            if (raison != null) throw new InvalidOperationException(raison);
            if (attendue != version) throw new InvalidOperationException("Le schéma a changé. Actualisez la grille.");
            var resultat = new Hashtable {{"journal",Journal}};
            if (action == "recharger") {
                resultat["ligne"] = Relire(origine);
                return Json.Texte(resultat);
            }
            bool ajout = action == "ajouter", suppression = action == "supprimer";
            var valeurs = new List<object>();
            string sql;
            if (suppression) sql = "DELETE FROM "+cible;
            else {
                if (saisies == null || saisies.Length != colonnes.Count ||
                    (!ajout && (origine == null || origine.Length != noms.Count)))
                    throw new ArgumentException("Ligne incomplète.");
                var champs = new List<string>();
                for (int i=0;i<colonnes.Count;i++) {
                    if (saisies[i] == "-") continue;
                    if (!(bool)colonnes[i]["modifiable"] || (!ajout && Decoder(origine[i+1]) is byte[]))
                        throw new ArgumentException("Colonne générée ou BLOB en lecture seule.");
                    champs.Add(noms[i+1]);
                    valeurs.Add(Convertir(saisies[i],(string)colonnes[i]["affinite"]));
                }
                if (ajout) sql = "INSERT OR ABORT INTO "+cible+(champs.Count == 0 ? " DEFAULT VALUES" :
                    " ("+String.Join(", ",champs)+") VALUES ("+String.Join(", ",champs.ConvertAll(x => "?"))+")");
                else {
                    if (champs.Count == 0) throw new ArgumentException("Aucune modification.");
                    sql = "UPDATE OR ABORT "+cible+" SET "+String.Join(", ",champs.ConvertAll(x => x+" = ?"));
                }
            }
            if (!ajout) sql += Filtre(origine,valeurs,true);
            if (!suppression) sql += " RETURNING "+projection;
            string[] retour = null;
            using (var st = Preparer(sql,valeurs)) {
                while (st.Avancer()) {
                    if (retour != null || suppression) throw new InvalidOperationException("Résultat d’écriture inattendu.");
                    retour = Ligne(st);
                }
            }
            int touchees = N.sqlite3_changes(c.db);
            if (touchees == 0) {
                // RAISE(IGNORE) peut avoir déjà produit des effets dans un déclencheur.
                Ignorer = true;
                resultat[ajout ? "erreur" : "conflit"] = ajout ? "Insertion ignorée." :
                    "La ligne a changé ou a disparu. Rechargez-la pour consulter sa version actuelle.";
            } else {
                if (touchees != 1) throw new InvalidOperationException("Nombre de lignes modifiées inattendu.");
                // RETURNING précède les déclencheurs AFTER. Relire avant la validation.
                if (!suppression) resultat["ligne"] = Relire(retour);
            }
            return Json.Texte(resultat);
        }
    }
}
}
