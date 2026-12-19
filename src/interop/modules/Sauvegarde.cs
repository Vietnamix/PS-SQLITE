namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public sealed partial class Connexion {
    internal IntPtr Poignee { get { return db; } }
}

// Sauvegarde en ligne (F-166) : API backup de SQLite, page à page, depuis une connexion de lecture
// distincte de celle de la session. La copie reflète l'état validé de la base ; si une autre
// connexion écrit pendant la copie, SQLite la reprend au début à l'étape suivante.
public static class Sauvegarde {
    const string L = "winsqlite3.dll";
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern IntPtr sqlite3_backup_init(IntPtr dest, IntPtr nomDest, IntPtr source, IntPtr nomSource);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_backup_step(IntPtr sauvegarde, int pages);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_backup_remaining(IntPtr sauvegarde);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_backup_pagecount(IntPtr sauvegarde);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_backup_finish(IntPtr sauvegarde);

    // 256 pages par étape : 1 Mio avec des pages de 4 Kio, le verrou de lecture reste bref.
    public const int PagesParEtape = 256;
    public const int AttenteMaxMs = 30000;
    static readonly ConcurrentDictionary<string, CancellationTokenSource> enCours =
        new ConcurrentDictionary<string, CancellationTokenSource>();

    public static bool Interrompre(string travail) {
        CancellationTokenSource jeton;
        if (travail == null || !enCours.TryGetValue(travail, out jeton)) return false;
        jeton.Cancel();
        return true;
    }

    public static void Ecrire(Stream flux, Hashtable ligne) {
        byte[] octets = Encoding.UTF8.GetBytes(Json.Texte(ligne) + "\n");
        flux.Write(octets, 0, octets.Length);
        flux.Flush();
    }

    static ErreurSql Erreur(IntPtr db, int rc, string defaut) {
        string message = db == IntPtr.Zero ? defaut : N.PtrToStr(N.sqlite3_errmsg(db));
        int etendu = db == IntPtr.Zero ? rc : N.sqlite3_extended_errcode(db);
        return new ErreurSql(rc, String.IsNullOrEmpty(message) ? defaut : message, -1, etendu);
    }

    // Copie la base source dans le fichier temporaire, en rendant compte de la progression sur le
    // flux NDJSON, puis vérifie la copie par PRAGMA quick_check si demandé. Le fichier temporaire
    // est supprimé en cas d'échec ou d'interruption.
    public static Hashtable Copier(string source, string temporaire, string travail, Stream flux, bool verifier) {
        var jeton = new CancellationTokenSource();
        if (!enCours.TryAdd(travail, jeton)) throw new InvalidOperationException("Cette sauvegarde est déjà en cours.");
        IntPtr dest = IntPtr.Zero, sauvegarde = IntPtr.Zero, chemin = IntPtr.Zero, principal = N.Utf8("main");
        bool reussie = false;
        try {
            var bilan = new Hashtable();
            using (var lecture = new Connexion(source, true, false)) {
                bilan["taillePage"] = lecture.Lire("PRAGMA main.page_size")[0][0];
                chemin = N.Utf8(temporaire);
                // READWRITE | CREATE ; le fichier temporaire n'existe pas encore.
                int rc = N.sqlite3_open_v2(chemin, out dest, 2 | 4, IntPtr.Zero);
                if (rc != 0) throw Erreur(dest, rc, "Création de la copie impossible.");
                sauvegarde = sqlite3_backup_init(dest, principal, lecture.Poignee, principal);
                if (sauvegarde == IntPtr.Zero) throw Erreur(dest, N.sqlite3_extended_errcode(dest), "Sauvegarde impossible.");
                var chrono = Stopwatch.StartNew();
                long dernier = -1000, attente = -1;
                int total = 0, restant = 0;
                while (true) {
                    if (jeton.IsCancellationRequested) throw new OperationCanceledException("Sauvegarde interrompue.");
                    rc = sqlite3_backup_step(sauvegarde, PagesParEtape);
                    if (rc == 5 || rc == 6) {
                        // BUSY ou LOCKED : une écriture tient la base, réessayer sans avancer.
                        if (attente < 0) attente = chrono.ElapsedMilliseconds;
                        else if (chrono.ElapsedMilliseconds - attente > AttenteMaxMs)
                            throw new ErreurSql(rc, "Base verrouillée depuis " + (AttenteMaxMs / 1000) + " secondes : sauvegarde abandonnée.", -1);
                        Thread.Sleep(100);
                        continue;
                    }
                    attente = -1;
                    if (rc != 0 && rc != 101) break;
                    total = sqlite3_backup_pagecount(sauvegarde);
                    restant = sqlite3_backup_remaining(sauvegarde);
                    if (rc == 101 || chrono.ElapsedMilliseconds - dernier >= 150) {
                        dernier = chrono.ElapsedMilliseconds;
                        Ecrire(flux, new Hashtable { { "etape", "copie" }, { "pages", total - restant }, { "total", total } });
                    }
                    if (rc == 101) break;
                }
                int fin = sqlite3_backup_finish(sauvegarde);
                sauvegarde = IntPtr.Zero;
                if (rc != 101) throw Erreur(dest, rc, "Sauvegarde impossible.");
                if (fin != 0) throw Erreur(dest, fin, "Sauvegarde impossible.");
                bilan["pages"] = total;
            }
            N.sqlite3_close_v2(dest);
            dest = IntPtr.Zero;
            if (verifier) {
                if (jeton.IsCancellationRequested) throw new OperationCanceledException("Sauvegarde interrompue.");
                Ecrire(flux, new Hashtable { { "etape", "verification" } });
                // Connexion en écriture : à sa fermeture, SQLite retire les fichiers -wal et -shm
                // qu'une copie au format WAL créerait à l'ouverture.
                using (var copie = new Connexion(temporaire, false, false))
                using (jeton.Token.Register(copie.Interrompre)) {
                    System.Collections.Generic.List<object[]> lignes;
                    try { lignes = copie.Lire("PRAGMA quick_check(20)"); }
                    catch (ErreurSql) {
                        if (jeton.IsCancellationRequested) throw new OperationCanceledException("Sauvegarde interrompue.");
                        throw;
                    }
                    var messages = new StringBuilder();
                    foreach (var l in lignes) {
                        if (messages.Length > 0) messages.Append(" ; ");
                        messages.Append(Convert.ToString(l[0]));
                    }
                    bilan["verification"] = messages.ToString();
                }
            }
            reussie = true;
            return bilan;
        } finally {
            if (sauvegarde != IntPtr.Zero) sqlite3_backup_finish(sauvegarde);
            if (dest != IntPtr.Zero) N.sqlite3_close_v2(dest);
            N.Free(chemin);
            N.Free(principal);
            CancellationTokenSource retire;
            enCours.TryRemove(travail, out retire);
            if (!reussie) Nettoyer(temporaire);
        }
    }

    public static void Nettoyer(string temporaire) {
        foreach (string f in new[] { temporaire, temporaire + "-journal", temporaire + "-wal", temporaire + "-shm" }) {
            try { if (File.Exists(f)) File.Delete(f); } catch { }
        }
    }
}
}
