namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Text.RegularExpressions;

public sealed partial class Connexion {
    public static string Capacites(string powershell, bool lectureSeule, string dossier) {
        using (var c = new Connexion(":memory:",false,true)) {
            var cap = new Hashtable {
                {"sqlite",N.VersionAffichee},
                {"version",N.Version},
                {"produitVersion",Produit.Version},
                {"powershell",powershell},{"lectureSeule",lectureSeule},{"dossier",dossier}
            };
            N.PositionErreur(c.db);
            cap["positionErreur"] = N.PositionDisponible;
            foreach (string nom in new[]{"compile_options","function_list","module_list"}) {
                var liste = new SortedSet<string>(StringComparer.Ordinal);
                foreach (var r in c.Lire("PRAGMA "+nom)) liste.Add((string)r[0]);
                cap[nom]=liste;
            }
            return Json.Texte(cap);
        }
    }

    static string Identifiant(string nom) { return "\""+nom.Replace("\"","\"\"")+"\""; }

    // PRAGMA table_xinfo (3.26) avec repli sur table_info, complété d'une colonne « cachée » à 0.
    // Un PRAGMA inconnu d'une ancienne SQLite ne lève pas d'erreur : il ne rend aucune ligne.
    internal List<object[]> InfosColonnes(string id) {
        var infos = N.Version >= 3026000 ? Lire("PRAGMA main.table_xinfo("+id+")") : new List<object[]>();
        if (infos.Count > 0) return infos;
        var resultat = new List<object[]>();
        foreach (var r in Lire("PRAGMA main.table_info("+id+")")) {
            var ligne = new object[7];
            Array.Copy(r,ligne,Math.Min(r.Length,6));
            ligne[6] = 0L;
            resultat.Add(ligne);
        }
        return resultat;
    }

    // PRAGMA table_list (3.37) : schéma, nom, type, ncol, sans rowid, strict ; sinon reconstitué
    // depuis sqlite_master (les tables STRICT n'existent pas avant 3.37).
    internal object[] InfoTable(string table) {
        if (N.Version >= 3037000) return Lire("PRAGMA main.table_list").Find(r => (string)r[1] == table);
        var lignes = Lire("SELECT type,sql FROM main.sqlite_master WHERE type IN ('table','view') AND name='"+
                          table.Replace("'","''")+"'");
        if (lignes.Count == 0) return null;
        string type = (string)lignes[0][0], sql = lignes[0][1] as string ?? "";
        if (type == "table" && Regex.IsMatch(sql,@"^\s*CREATE\s+VIRTUAL\s+TABLE\b",RegexOptions.IgnoreCase))
            type = "virtual";
        else if (type == "table") {
            foreach (var v in Lire("SELECT name FROM main.sqlite_master WHERE type='table' AND sql LIKE 'CREATE VIRTUAL TABLE%'"))
                if (table.StartsWith((string)v[0]+"_",StringComparison.OrdinalIgnoreCase)) { type = "shadow"; break; }
        }
        int fin = sql.LastIndexOf(')');
        bool sansRowid = type == "table" && fin >= 0 &&
            Regex.IsMatch(sql.Substring(fin+1),@"\bWITHOUT\s+ROWID\b",RegexOptions.IgnoreCase);
        return new object[] {"main",table,type,0L,sansRowid ? 1L : 0L,0L};
    }

    public string Schema() {
        var objets = new List<Hashtable>();
        var tables = Lire("SELECT name,type FROM main.sqlite_master WHERE type IN ('table','view') "+
                          "AND name NOT GLOB 'sqlite_*' ORDER BY type,name COLLATE NOCASE");
        foreach (var t in tables) {
            var colonnes = new List<Hashtable>();
            var cles = new List<Hashtable>();
            var objet = new Hashtable {{"nom",t[0]},{"type",t[1]},{"colonnes",colonnes},{"cles",cles},{"nombre",null}};
            objets.Add(objet);
            string id = Identifiant((string)t[0]);
            try {
                foreach (var r in InfosColonnes(id)) {
                    if (r.Length > 6 && (long)r[6] == 1) continue;
                    colonnes.Add(new Hashtable {{"nom",r[1]},{"type",r[2]},{"primaire",r[5]},{"obligatoire",r[3]}});
                }
                foreach (var r in Lire("PRAGMA main.foreign_key_list("+id+")"))
                    cles.Add(new Hashtable {{"id",r[0]},{"ordre",r[1]},{"table",r[2]},{"de",r[3]},{"vers",r[4]}});
                objet["nombre"] = Lire("SELECT count(*) FROM main."+id)[0][0];
            } catch (ErreurSql e) {
                if (e.Code == 9) throw;
                objet["erreur"] = e.Message;
            }
        }
        return Json.Texte(objets);
    }
}
}
