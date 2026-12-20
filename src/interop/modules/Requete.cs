namespace PsSqlite {
using System;
using System.Collections;
using System.Diagnostics;
using System.Globalization;
using System.Text;

public sealed partial class Connexion {
    internal Hashtable EtatRequete() {
        return new Hashtable {
            {"transaction",N.sqlite3_get_autocommit(db) == 0},
            {"acces",N.EtatTransaction(db)},
            // F-101 : curseur gardé du dernier jeu plafonné et motif de sa dernière fermeture.
            {"curseur",DecrireCurseur()},
            {"curseurFerme",curseurFerme}
        };
    }

    // Ignorer le préambule pour l’aperçu et les fins de lot sans instruction.
    static int DebutSql(string sql, int i) {
        while (i < sql.Length) {
            if (" \t\n\r\f;\uFEFF".IndexOf(sql[i]) >= 0) { i++; continue; }
            if (i+1 == sql.Length) break;
            if (sql[i] == '-' && sql[i+1] == '-') {
                i = sql.IndexOf('\n',i+2);
                if (i < 0) return sql.Length;
            } else if (sql[i] == '/' && sql[i+1] == '*') {
                i = sql.IndexOf("*/",i+2,StringComparison.Ordinal);
                if (i < 0) return sql.Length;
                i += 2;
            } else break;
        }
        return i;
    }

    int FinSql(string sql, int i) {
        for (int p=i;p<sql.Length;p++) {
            char c = sql[p];
            // Éviter de rescanner de longs littéraux ou commentaires riches en séparateurs.
            if (c == '\'' || c == '"' || c == '\x60' || c == '[') {
                p = sql.IndexOf(c == '[' ? ']' : c,p+1);
                if (p < 0) break;
            } else if (c == '-' && p+1 < sql.Length && sql[p+1] == '-') {
                p = sql.IndexOf('\n',p+2);
                if (p < 0) break;
            } else if (c == '/' && p+1 < sql.Length && sql[p+1] == '*') {
                p = sql.IndexOf("*/",p+2,StringComparison.Ordinal);
                if (p < 0) break;
                p++;
            } else if (c == ';') {
                VerifierAnnulation();
                IntPtr texte = N.Utf8(sql.Substring(i,p+1-i));
                try {
                    int complet = N.sqlite3_complete(texte);
                    if (complet == 1) return p+1;
                    if (complet != 0) throw new ErreurSql(complet,"Découpage SQL impossible.",-1);
                } finally { N.Free(texte); }
            }
        }
        return sql.Length;
    }

    // Ne jamais préparer le SQL qui précède le curseur (PRAGMA, objets absents).
    // Seul sqlite3_complete décide si le point-virgule finit l’instruction.
    void Courante(string sql, int curseur, out int debut, out int fin) {
        debut = fin = 0;
        int i = DebutSql(sql,0);
        while (i < sql.Length) {
            debut = i;
            fin = FinSql(sql,i);
            if (curseur < fin || (curseur == fin && (fin == sql.Length || Char.IsWhiteSpace(sql[fin])))) return;
            i = DebutSql(sql,fin);
        }
        if (fin == 0) throw new ArgumentException("Aucune instruction sous le curseur.");
    }

    internal string ExecuterRequete(string texte, int debut, int fin, bool courante, int plafond,
                                    Action<string> envoyer = null, object[] valeurs = null, bool lectureJointures = false) {
        if (plafond < (envoyer == null ? 1 : 0) || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
        if (String.IsNullOrWhiteSpace(texte) || texte.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        if (debut < 0 || fin < debut || fin > texte.Length) throw new ArgumentException("Sélection invalide.");
        var chrono = Stopwatch.StartNew();
        // Toute exécution de l'onglet, COMMIT, ROLLBACK et BEGIN compris, ferme d'abord le curseur gardé.
        FermerCurseur("execution");
        if (courante) Courante(texte,debut,out debut,out fin);
        else if (debut == fin) { debut = 0; fin = texte.Length; }
        string sql = texte.Substring(debut,fin-debut);
        DernierSql = sql;
        byte[] octets = Encoding.UTF8.GetBytes(sql);
        var jeux = new StringBuilder("{\"jeux\":[");
        var messages = new StringBuilder();
        var mesure = new Stopwatch();
        int depart = 0, indice = 0, sauvegarde = jeux.Length;
        long avant = 0;

        Action<int,Exception> bilan = delegate(int limite, Exception erreur) {
            int premier = DebutSql(sql,indice);
            int suivant = indice + Encoding.UTF8.GetCharCount(octets,depart,limite-depart);
            if (erreur != null && !annule && premier < suivant) {
                // La préparation peut échouer bien avant la fin du lot.
                suivant = FinSql(sql,premier);
            }
            int longueur = Math.Min(120,Math.Max(0,suivant-premier));
            if (longueur > 0 && Char.IsHighSurrogate(sql[premier+longueur-1])) longueur--;
            var message = new Hashtable {
                {"debut",debut+premier}, {"texte",sql.Substring(premier,longueur).TrimEnd()},
                {"dureeMs",mesure.ElapsedMilliseconds},
                {"fin",DateTimeOffset.Now.ToString("o",CultureInfo.InvariantCulture)},
                // changes64 conserve la dernière écriture après un SELECT ou un DDL.
                {"modifications",N.TotalChanges(db) == avant ? 0L : N.Changes(db)}
            };
            if (erreur != null) {
                var e = erreur as ErreurSql;
                if (DerniereErreur == null) DerniereErreur = erreur.Message;
                message["erreur"] = erreur.Message;
                message["code"] = e == null ? 0 : e.Code;
                message["codeEtendu"] = e == null ? 0 : e.CodeEtendu;
                message["position"] = e == null || e.Position < 0 || e.Position > octets.Length
                    ? -1 : debut + Encoding.UTF8.GetCharCount(octets,0,e.Position);
            }
            if (messages.Length > 0) messages.Append(',');
            Json.Ajouter(messages,message);
            indice = suivant;
        };
        try {
            if (lectureJointures) VerifierRequeteJointures(sql,valeurs);
            Action<int> debutInstruction =
                delegate(int offset) {
                    depart = offset;
                    sauvegarde = jeux.Length;
                    avant = N.TotalChanges(db);
                    mesure.Restart();
                };
            Action<int> finInstruction = delegate(int suite) { bilan(suite,null); };
            if (envoyer == null) EcrireJeux(jeux,sql,null,null,plafond,debutInstruction,finInstruction);
            // Seule la fenêtre SQL en flux garde un curseur, pas l'aperçu du concepteur de jointures.
            else DiffuserJeux(jeux,sql,valeurs,plafond,debutInstruction,finInstruction,envoyer,!lectureJointures);
            // Arrêter reçu après la dernière ligne lue : le drapeau d'interruption de SQLite resterait
            // levé tant que le curseur gardé est actif.
            if (annule) FermerCurseur("interruption");
        } catch (Exception e) {
            // Un curseur gardé avant l'erreur ne correspond plus au bilan.
            var erreurSql = e as ErreurSql;
            FermerCurseur(erreurSql != null && erreurSql.Code == 9 ? "interruption" : "erreur");
            if (!(e is ErreurSql) && !(e is ArgumentException)) throw;
            // Une ligne ou un jeu incomplet ne doit pas invalider les résultats précédents.
            jeux.Length = sauvegarde;
            bilan(octets.Length,e);
        }
        var etat = EtatRequete();
        jeux.Append("],\"messages\":[").Append(messages)
            .Append("],\"transaction\":").Append((bool)etat["transaction"] ? "true" : "false")
            .Append(",\"acces\":").Append(etat["acces"])
            .Append(",\"curseur\":");
        Json.Ajouter(jeux,etat["curseur"]);
        return jeux.Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }

    // Les lignes ne sont jamais accumulées dans le bilan terminal.
    // Avec garder, un jeu plafonné indique dans « suite » si sa lecture peut se poursuivre (F-101) :
    // ouverte (curseur gardé sur une ligne d'avance), complete (la ligne d'avance n'existe pas),
    // ecriture (l'instruction écrit) ou nonFinal (d'autres instructions suivent).
    void DiffuserJeux(StringBuilder jeux, string sql, object[] valeurs, int plafond, Action<int> avant,
                      Action<int> apres, Action<string> envoyer, bool garder) {
        int numero = 0, taille = 0;
        long nombre = 0;
        string entete = null, suite = null;
        var lignes = new StringBuilder();
        var delai = Stopwatch.StartNew();
        Action publier = delegate {
            VerifierAnnulation();
            envoyer(entete + lignes + "]}");
            lignes.Clear();
            taille = 0;
            delai.Restart();
        };
        Func<IntPtr,bool,bool> garderJeu = null;
        if (garder) garderJeu = delegate(IntPtr st, bool dernier) {
            // Appelé au plafond seulement. Jamais de curseur ouvert pour une instruction qui écrit,
            // RETURNING compris : elle est finalisée comme avant.
            if (entete == null) return false;
            if (N.sqlite3_stmt_readonly(st) == 0) { suite = "ecriture"; return false; }
            if (!dernier) { suite = "nonFinal"; return false; }
            // Les lignes du plafond partent avant la ligne d'avance, dont la recherche peut prendre du temps.
            if (taille > 0) publier();
            bool complet;
            if (GarderSiReste(st,numero-1,entete,nombre,out complet)) { suite = "ouverte"; return true; }
            // Fin pile au plafond : l'instruction est finalisée normalement, sans curseur ni verrou.
            if (complet) suite = "complete";
            return false;
        };
        Parcourir(sql,null,valeurs,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
                string[] noms = new string[n];
                for (int i=0;i<n;i++) noms[i] = N.PtrToStr(N.sqlite3_column_name(st,i));
                if (numero > 0) jeux.Append(',');
                entete = "{\"jeu\":" + numero++ + ",\"colonnes\":" + Json.Texte(noms) + ",\"lignes\":[";
                nombre = 0;
                suite = null;
            },
            delegate(IntPtr st,int n) {
                if (taille++ > 0) lignes.Append(',');
                lignes.Append('[');
                for (int i=0;i<n;i++) {
                    if (i>0) lignes.Append(',');
                    Json.Ajouter(lignes,Colonne(st,i));
                    if (lignes.Length > 32*1024*1024) throw new ArgumentException("Ligne trop volumineuse.");
                }
                lignes.Append(']');
                nombre++;
                if (taille >= 512 || lignes.Length >= 262144 || delai.ElapsedMilliseconds >= 80) publier();
            },avant,delegate(int fin) {
                // Parcourir a déjà finalisé l’instruction, même pour le dernier lot partiel, sauf curseur gardé.
                if (entete != null) {
                    if (taille > 0) publier();
                    LignesLues += nombre;
                    jeux.Append(entete).Append("],\"nombre\":").Append(nombre)
                        .Append(",\"plafondAtteint\":").Append(plafond > 0 && nombre == plafond ? "true" : "false");
                    if (suite != null) jeux.Append(",\"suite\":\"").Append(suite).Append('"');
                    jeux.Append('}');
                    entete = null;
                }
                apres(fin);
            },garderJeu);
    }
}
}
