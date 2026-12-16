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
            {"acces",N.sqlite3_txn_state(db,IntPtr.Zero)}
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

    internal string ExecuterRequete(string texte, int debut, int fin, bool courante, int plafond) {
        if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
        if (String.IsNullOrWhiteSpace(texte) || texte.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        if (debut < 0 || fin < debut || fin > texte.Length) throw new ArgumentException("Sélection invalide.");
        var chrono = Stopwatch.StartNew();
        if (courante) Courante(texte,debut,out debut,out fin);
        else if (debut == fin) { debut = 0; fin = texte.Length; }
        string sql = texte.Substring(debut,fin-debut);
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
                {"modifications",N.sqlite3_total_changes64(db) == avant ? 0L : N.sqlite3_changes64(db)}
            };
            if (erreur != null) {
                var e = erreur as ErreurSql;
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
            EcrireJeux(jeux,sql,null,null,plafond,
                delegate(int offset) {
                    depart = offset;
                    sauvegarde = jeux.Length;
                    avant = N.sqlite3_total_changes64(db);
                    mesure.Restart();
                },
                delegate(int suite) { bilan(suite,null); });
        } catch (Exception e) {
            if (!(e is ErreurSql) && !(e is ArgumentException)) throw;
            // Une ligne ou un jeu incomplet ne doit pas invalider les résultats précédents.
            jeux.Length = sauvegarde;
            bilan(octets.Length,e);
        }
        var etat = EtatRequete();
        return jeux.Append("],\"messages\":[").Append(messages)
            .Append("],\"transaction\":").Append((bool)etat["transaction"] ? "true" : "false")
            .Append(",\"acces\":").Append(etat["acces"])
            .Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }
}
}
