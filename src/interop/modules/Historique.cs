namespace PsSqlite {
using System;
using System.Collections.Specialized;
using System.Globalization;
using System.IO;
using System.Text;
using System.Threading;

// Historique des requêtes de la fenêtre SQL : une ligne JSON par exécution, dans un fichier local.
// Le serveur choisit le fichier au démarrage ; sans fichier, rien n'est noté.
public static class Historique {
    public const int Maximum = 5000;
    const int TailleSql = 100000;
    static readonly object verrou = new object();
    static readonly UTF8Encoding utf8 = new UTF8Encoding(false);
    static string fichier;
    static int ajouts;
    static string derniereErreur;

    public static string Fichier {
        get { lock (verrou) return fichier; }
        set { lock (verrou) { fichier = String.IsNullOrWhiteSpace(value) ? null : Path.GetFullPath(value); ajouts = 0; } }
    }

    // Ne lève jamais d'exception : l'historique ne doit pas gêner l'exécution.
    internal static void Noter(string baseChemin, string sql, long dureeMs, long lignes, string erreur) {
        try {
            if (String.IsNullOrWhiteSpace(sql)) return;
            var e = new OrderedDictionary();
            e["date"] = DateTimeOffset.Now.ToString("o", CultureInfo.InvariantCulture);
            e["base"] = baseChemin;
            e["sql"] = sql.Length > TailleSql ? sql.Substring(0, TailleSql) : sql;
            if (sql.Length > TailleSql) e["tronque"] = true;
            e["dureeMs"] = dureeMs;
            e["lignes"] = lignes;
            if (!String.IsNullOrEmpty(erreur)) e["erreur"] = erreur.Length > 500 ? erreur.Substring(0, 500) : erreur;
            byte[] octets = utf8.GetBytes(Json.Texte(e) + "\n");
            lock (verrou) {
                if (fichier == null) return;
                Directory.CreateDirectory(Path.GetDirectoryName(fichier));
                // Une autre instance de PS-SQLITE peut écrire au même moment.
                for (int essai = 0; ; essai++) {
                    try {
                        using (var f = new FileStream(fichier, FileMode.Append, FileAccess.Write, FileShare.Read)) f.Write(octets, 0, octets.Length);
                        break;
                    } catch (IOException) {
                        if (essai >= 4) throw;
                        Thread.Sleep(25);
                    }
                }
                if (++ajouts % 50 == 0) Compacter();
                derniereErreur = null;
            }
        } catch (Exception x) {
            lock (verrou) derniereErreur = x.Message;
        }
    }

    static bool Complete(string l) { return l.Length >= 2 && l[0] == '{' && l[l.Length - 1] == '}'; }

    // Garde les dernières entrées complètes quand le fichier dépasse nettement le maximum.
    static void Compacter() {
        string[] lignes = File.ReadAllLines(fichier, utf8);
        if (lignes.Length <= Maximum + Maximum / 5) return;
        var completes = new System.Collections.Generic.List<string>(lignes.Length);
        foreach (string l in lignes) { string x = l.Trim(); if (Complete(x)) completes.Add(x); }
        int garde = Math.Min(Maximum, completes.Count);
        var garder = completes.GetRange(completes.Count - garde, garde).ToArray();
        string temporaire = fichier + "." + Guid.NewGuid().ToString("N") + ".tmp";
        File.WriteAllLines(temporaire, garder, utf8);
        File.Replace(temporaire, fichier, null);
    }

    // Les plus récentes d'abord ; une ligne incomplète est ignorée.
    public static string Lister(int nombre) {
        if (nombre < 1 || nombre > Maximum) throw new ArgumentException("Nombre d'entrées hors limites.");
        string chemin, erreur, texte = null;
        lock (verrou) {
            chemin = fichier;
            erreur = derniereErreur;
            if (chemin != null && File.Exists(chemin)) {
                using (var flux = new FileStream(chemin, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                using (var lecteur = new StreamReader(flux, utf8)) texte = lecteur.ReadToEnd();
            }
        }
        var b = new StringBuilder("{\"actif\":").Append(chemin != null ? "true" : "false").Append(",\"fichier\":");
        Json.Ajouter(b, chemin);
        b.Append(",\"maximum\":").Append(Maximum);
        if (erreur != null) { b.Append(",\"erreur\":"); Json.Ajouter(b, erreur); }
        b.Append(",\"entrees\":[");
        if (texte != null) {
            string[] lignes = texte.Split('\n');
            int pris = 0;
            for (int i = lignes.Length - 1; i >= 0 && pris < nombre; i--) {
                string l = lignes[i].Trim();
                if (!Complete(l)) continue;
                if (pris++ > 0) b.Append(',');
                b.Append(l);
            }
        }
        return b.Append("]}").ToString();
    }

    public static void Vider() {
        lock (verrou) {
            if (fichier != null && File.Exists(fichier)) File.Delete(fichier);
            ajouts = 0;
            derniereErreur = null;
        }
    }
}
}
