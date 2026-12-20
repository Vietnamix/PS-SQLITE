namespace PsSqlite {
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

// Brouillons des fenêtres SQL (F-093) : un fichier JSON par onglet modifié, dans un dossier local.
// Le nom porte l'instance du serveur, son processus et son heure de démarrage, puis la page du
// navigateur et la clé de l'onglet. Une page encore ouverte garde ses brouillons pour elle ; ceux
// d'une page fermée, d'une panne du navigateur ou d'un serveur arrêté sont proposés à la page
// suivante. Sans dossier, rien n'est écrit.
// Un serveur en marche tient aussi, dès son premier brouillon, le fichier
// <instance>_<processus>_<démarrage>.verrou, effacé à son arrêt ou à la fin du processus : un
// processus PowerShell qui survit à son serveur (console restée ouverte après Ctrl+C, Quitter ou
// l'arrêt automatique) ne retient donc pas ses brouillons.
public static class Brouillons {
    public const int JoursConserves = 30;
    public const int SecondesVeille = 120;
    // Garde-fou de lecture : un brouillon écrit par l'application reste bien en dessous.
    const long TailleLue = 16L * 1024 * 1024;
    static readonly object verrou = new object();
    static readonly UTF8Encoding utf8 = new UTF8Encoding(false);
    // \A et \z plutôt que ^ et $ : en .NET, $ accepte aussi un saut de ligne final.
    static readonly Regex pageValide = new Regex(@"\A[0-9a-f]{32}\z");
    static readonly Regex cleValide = new Regex(@"\A[A-Za-z0-9-]{1,64}\z");
    static readonly Regex nomValide = new Regex(@"\A([0-9a-f]{32})_([0-9]{1,10})_([0-9]{1,20})_([0-9a-f]{32})_([A-Za-z0-9-]{1,64})\z");
    static readonly Regex verrouValide = new Regex(@"\A([0-9a-f]{32})_([0-9]{1,10})_([0-9]{1,20})\.verrou\z");
    // Dernière présence de chaque page, en ticks de Stopwatch : un changement d'heure du système
    // ne fait ni mourir ni revivre une page.
    static readonly ConcurrentDictionary<string,long> vues = new ConcurrentDictionary<string,long>();
    static readonly ConcurrentDictionary<string,byte> parties = new ConcurrentDictionary<string,byte>();
    // Dernier numéro d'opération appliqué à chaque fichier de cette instance (sous verrou). À la
    // fermeture de la page, l'écriture envoyée en keepalive peut arriver avant une écriture plus
    // ancienne encore en route : le serveur traite les requêtes en parallèle.
    static readonly Dictionary<string,long> numeros = new Dictionary<string,long>(StringComparer.Ordinal);
    // Tirée une fois par processus : un serveur relancé dans la même console garde son instance.
    public static readonly string Instance = Guid.NewGuid().ToString("N");
    // <instance>_<processus>_<démarrage>, début du nom des brouillons et nom du verrou.
    static readonly string processus;
    static readonly string prefixe;
    static string dossier;
    // Serveurs en marche dans ce processus, et verrou tenu pour eux (sous verrou).
    static int serveurs;
    static FileStream jeton;

    static Brouillons() {
        using (var p = Process.GetCurrentProcess())
            processus = Instance + "_" + p.Id.ToString(CultureInfo.InvariantCulture) + "_" +
                p.StartTime.ToUniversalTime().Ticks.ToString(CultureInfo.InvariantCulture);
        prefixe = processus + "_";
    }

    public static string Dossier {
        get { lock (verrou) return dossier; }
        set {
            lock (verrou) {
                string nouveau = String.IsNullOrWhiteSpace(value) ? null : Path.GetFullPath(value);
                // Le verrou suit le dossier : il est repris au brouillon suivant, dans le nouveau.
                if (!String.Equals(nouveau, dossier, StringComparison.OrdinalIgnoreCase)) Lacher();
                dossier = nouveau;
            }
        }
    }

    // Démarrage et arrêt d'un serveur de ce processus (Serveur.ps1). Le dernier arrêt efface le verrou.
    public static void Demarrer() { lock (verrou) serveurs++; }
    public static void Arreter() {
        lock (verrou) {
            if (serveurs > 0) serveurs--;
            if (serveurs == 0) Lacher();
        }
    }
    // Sous verrou, dossier créé. Ouvert sans partage et effacé à la fermeture, y compris quand le
    // processus meurt. Un échec n'empêche pas d'écrire : il est retenté au brouillon suivant.
    static void Tenir() {
        if (serveurs == 0 || jeton != null) return;
        try {
            jeton = new FileStream(Path.Combine(dossier, processus + ".verrou"), FileMode.Create, FileAccess.Write,
                FileShare.None, 1, FileOptions.DeleteOnClose);
        } catch (IOException) {
        } catch (UnauthorizedAccessException) { }
    }
    static void Lacher() {
        if (jeton == null) return;
        try { jeton.Dispose(); } catch (IOException) { }
        jeton = null;
    }

    static string Page(string page) {
        if (page == null || !pageValide.IsMatch(page)) throw new ArgumentException("Page invalide.");
        return page;
    }
    static string Cle(string cle) {
        if (cle == null || !cleValide.IsMatch(cle)) throw new ArgumentException("Clé de brouillon invalide.");
        return cle;
    }
    static void Numero(long numero) {
        if (numero < 0) throw new ArgumentException("Numéro d'opération invalide.");
    }
    static string Chemin(string racine, string nom) { return Path.Combine(racine, nom + ".json"); }

    // Une page signale sa présence ; une page partie ne redevient jamais active.
    public static void Vu(string page) {
        Page(page);
        if (!parties.ContainsKey(page)) vues[page] = Stopwatch.GetTimestamp();
    }
    public static void Partir(string page) {
        Page(page);
        parties[page] = 0;
        long t;
        vues.TryRemove(page, out t);
    }
    // Pour les essais : recule la dernière présence d'une page, sans attendre le délai réel.
    internal static void Vieillir(string page, double secondes) {
        long t;
        if (vues.TryGetValue(Page(page), out t)) vues[page] = t - (long)(secondes * Stopwatch.Frequency);
    }
    static bool PageActive(string page) {
        long t;
        return !parties.ContainsKey(page) && vues.TryGetValue(page, out t) &&
            Stopwatch.GetTimestamp() - t < (long)SecondesVeille * Stopwatch.Frequency;
    }
    // Le processus existe encore : même numéro et même heure de démarrage.
    static bool ProcessusActif(string pid, string debut) {
        int n;
        long t;
        if (!Int32.TryParse(pid, NumberStyles.None, CultureInfo.InvariantCulture, out n) ||
            !Int64.TryParse(debut, NumberStyles.None, CultureInfo.InvariantCulture, out t)) return false;
        try {
            using (var p = Process.GetProcessById(n)) return p.StartTime.ToUniversalTime().Ticks == t;
        } catch { return false; }
    }
    // Page de cette instance : présence récente ; autre instance : son serveur tient son verrou dans
    // le dossier et son processus existe encore (un verrou resté après un arrêt brutal de Windows).
    static bool Actif(Match m, string racine, Dictionary<string,bool> memoire) {
        if (m.Groups[1].Value == Instance) return PageActive(m.Groups[4].Value);
        string autre = m.Groups[1].Value + "_" + m.Groups[2].Value + "_" + m.Groups[3].Value;
        bool actif;
        if (memoire != null && memoire.TryGetValue(autre, out actif)) return actif;
        actif = racine != null && File.Exists(Path.Combine(racine, autre + ".verrou")) &&
            ProcessusActif(m.Groups[2].Value, m.Groups[3].Value);
        if (memoire != null) memoire[autre] = actif;
        return actif;
    }
    // Sous verrou : faux si une opération plus récente sur ce fichier est déjà passée.
    static bool Prendre(string nom, long numero) {
        long dernier;
        if (numeros.TryGetValue(nom, out dernier) && numero <= dernier) return false;
        numeros[nom] = numero;
        return true;
    }
    // Un antivirus, l'indexation ou une autre instance qui lit le fichier peut le retenir un instant.
    static void Reessayer(Action action) {
        for (int essai = 0; ; essai++) {
            try {
                action();
                return;
            } catch (IOException) {
                if (essai >= 4) throw;
            } catch (UnauthorizedAccessException) {
                if (essai >= 4) throw;
            }
            Thread.Sleep(25);
        }
    }

    public static void Ecrire(string page, string cle, long numero, string baseChemin, bool lectureSeule, string titre, string fichier, string texte) {
        Vu(page);
        Cle(cle);
        Numero(numero);
        if (String.IsNullOrEmpty(baseChemin) || String.IsNullOrEmpty(texte)) throw new ArgumentException("Base et texte attendus.");
        var e = new OrderedDictionary();
        e["base"] = baseChemin;
        e["lectureSeule"] = lectureSeule;
        e["titre"] = titre ?? "";
        e["fichier"] = fichier ?? "";
        e["texte"] = texte;
        byte[] octets = utf8.GetBytes(Json.Texte(e));
        lock (verrou) {
            if (dossier == null) return;
            string nom = prefixe + page + "_" + cle;
            if (!Prendre(nom, numero)) return;
            Directory.CreateDirectory(dossier);
            Tenir();
            string cible = Chemin(dossier, nom);
            // Écrire à côté puis remplacer : un brouillon n'est jamais à moitié écrit. Le verrou
            // sérialise les écritures de cette instance, seule à écrire sous ce nom.
            string temporaire = cible + ".tmp";
            try {
                File.WriteAllBytes(temporaire, octets);
                Reessayer(delegate {
                    if (File.Exists(cible)) File.Replace(temporaire, cible, null);
                    else File.Move(temporaire, cible);
                });
            } finally {
                try { if (File.Exists(temporaire)) File.Delete(temporaire); } catch { }
            }
        }
    }

    public static void Supprimer(string page, string cle, long numero) {
        Vu(page);
        Cle(cle);
        Numero(numero);
        lock (verrou) {
            if (dossier == null) return;
            string nom = prefixe + page + "_" + cle;
            if (!Prendre(nom, numero)) return;
            string cible = Chemin(dossier, nom);
            Reessayer(delegate { if (File.Exists(cible)) File.Delete(cible); });
        }
    }

    // Retire un brouillon proposé, restauré ou écarté ; jamais celui d'une page encore active.
    public static void Retirer(string id) {
        Match m = id == null ? Match.Empty : nomValide.Match(id);
        if (!m.Success) throw new ArgumentException("Brouillon invalide.");
        if (Actif(m, Dossier, null)) throw new InvalidOperationException("Ce brouillon appartient à une page encore ouverte.");
        lock (verrou) {
            if (dossier == null) return;
            string cible = Chemin(dossier, id);
            Reessayer(delegate { if (File.Exists(cible)) File.Delete(cible); });
        }
    }

    // Brouillons laissés par une page fermée ou une instance arrêtée, du plus récent au plus ancien.
    // Le contenu de chaque fichier est rendu tel quel, en chaîne : un fichier abîmé n'empêche pas
    // de lire les autres. Les brouillons de plus de 30 jours sont supprimés au passage.
    public static string Lister(string page) {
        Vu(page);
        string racine;
        lock (verrou) racine = dossier;
        var b = new StringBuilder("{\"actif\":").Append(racine != null ? "true" : "false").Append(",\"dossier\":");
        Json.Ajouter(b, racine);
        b.Append(",\"brouillons\":[");
        if (racine != null && Directory.Exists(racine)) {
            var info = new DirectoryInfo(racine);
            DateTime maintenant = DateTime.UtcNow;
            DateTime limite = maintenant.AddDays(-JoursConserves);
            // Fichier temporaire d'une écriture interrompue depuis plus d'un jour ; un fichier dont le
            // nom n'est pas celui d'un brouillon n'est jamais touché.
            foreach (var f in info.GetFiles("*.tmp")) {
                string n = f.Name;
                if (!n.EndsWith(".json.tmp", StringComparison.Ordinal) || !nomValide.IsMatch(n.Substring(0, n.Length - 9))) continue;
                if (f.LastWriteTimeUtc < maintenant.AddDays(-1)) { try { lock (verrou) f.Delete(); } catch { } }
            }
            // Verrou d'un processus disparu sans l'effacer (arrêt brutal de Windows). Un verrou tenu
            // résiste à la suppression.
            foreach (var f in info.GetFiles("*.verrou")) {
                Match v = verrouValide.Match(f.Name);
                if (!v.Success || v.Groups[1].Value == Instance || ProcessusActif(v.Groups[2].Value, v.Groups[3].Value)) continue;
                try { lock (verrou) f.Delete(); } catch { }
            }
            var fichiers = info.GetFiles("*.json");
            Array.Sort(fichiers, (x, y) => y.LastWriteTimeUtc.CompareTo(x.LastWriteTimeUtc));
            var memoire = new Dictionary<string,bool>(StringComparer.Ordinal);
            int pris = 0;
            foreach (var f in fichiers) {
                string nom = Path.GetFileNameWithoutExtension(f.Name);
                Match m = nomValide.Match(nom);
                if (!m.Success || Actif(m, racine, memoire)) continue;
                if (f.LastWriteTimeUtc < limite) {
                    try { lock (verrou) f.Delete(); } catch { }
                    continue;
                }
                string contenu = null;
                DateTime date = f.LastWriteTimeUtc;
                // Sous verrou : une dernière écriture de la page partie peut encore remplacer le fichier.
                // Un fichier démesuré, qui ne vient pas de l'application, est rendu vide : la page le
                // signale comme illisible et peut le retirer. Un fichier retenu par un autre processus
                // est passé pour cette fois.
                try {
                    lock (verrou) {
                        f.Refresh();
                        if (f.Exists) {
                            date = f.LastWriteTimeUtc;
                            contenu = f.Length <= TailleLue ? File.ReadAllText(f.FullName, utf8) : "";
                        }
                    }
                } catch { contenu = null; }
                if (contenu == null) continue;
                if (pris++ > 0) b.Append(',');
                b.Append("{\"id\":");
                Json.Ajouter(b, nom);
                b.Append(",\"date\":");
                Json.Ajouter(b, new DateTimeOffset(date).ToLocalTime().ToString("o", CultureInfo.InvariantCulture));
                b.Append(",\"contenu\":");
                Json.Ajouter(b, contenu);
                b.Append('}');
            }
        }
        return b.Append("]}").ToString();
    }
}
}
