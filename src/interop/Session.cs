namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

// L'admission et la décision d'arrêt partagent le même verrou. Aucun travail
// HTTP ne peut démarrer entre la vérification des sessions et la réponse.
public sealed class CycleServeur {
    readonly object verrou = new object();
    readonly System.Diagnostics.Stopwatch absence = System.Diagnostics.Stopwatch.StartNew();
    int demandes;
    bool arret;

    public bool Entrer() {
        lock (verrou) {
            if (arret) return false;
            demandes++;
            return true;
        }
    }

    public void Sortir() { lock (verrou) demandes--; }
    public void Presence() { lock (verrou) absence.Restart(); }

    // Sans délai, il s'agit d'une demande explicite. null indique l'accord.
    public string DemanderArret(ConcurrentDictionary<string,Session> sessions, long? secondes) {
        lock (verrou) {
            if (arret) return "Arrêt déjà demandé.";
            if (secondes.HasValue && (secondes.Value == 0 || absence.Elapsed.TotalSeconds < secondes.Value))
                return "Délai non atteint.";
            if (demandes != 0) return "Une demande est en cours. Réessayez après sa fin.";
            foreach (var s in sessions.Values) {
                string motif = s.ObstacleArret();
                if (motif != null) return motif;
            }
            arret = true;
            return null;
        }
    }
}

public sealed partial class Session : IDisposable {
    readonly BlockingCollection<Action<Connexion>> file = new BlockingCollection<Action<Connexion>>();
    readonly Thread thread;
    readonly object verrou = new object();
    readonly object verrouDisposition = new object();
    Connexion courante;
    bool fermeture, disposee, controleWal, transaction;
    int travaux;
    public string ErreurWal { get; private set; }
    public readonly string Id = Guid.NewGuid().ToString("N");
    public readonly string Chemin;
    public readonly bool LectureSeule;

    public Session(string chemin, bool lectureSeule, bool creer) {
        if (String.IsNullOrWhiteSpace(chemin) || (creer && lectureSeule))
            throw new ArgumentException("Chemin ou mode invalide.");
        Chemin = Path.GetFullPath(chemin);
        if (Chemin.StartsWith(@"\\") || Chemin.IndexOf(':',2) >= 0)
            throw new ArgumentException("Choisissez un chemin de fichier local.");
        var pret = new TaskCompletionSource<bool>();
        thread = new Thread(delegate() {
            try {
                // Réserver le nom sans écraser un fichier existant.
                if (creer) File.Open(Chemin,FileMode.CreateNew,FileAccess.Write).Dispose();
                using (var c = new Connexion(Chemin,lectureSeule,false)) {
                    if (creer) c.Lire("PRAGMA user_version=0");
                    pret.SetResult(c.LectureSeule);
                    while (true) {
                        Action<Connexion> travail;
                        // Un curseur gardé par la fenêtre SQL borne l'attente à son délai d'inactivité (F-101).
                        if (!file.TryTake(out travail,c.AttenteCurseur())) {
                            if (file.IsCompleted) break;
                            c.ExpirerCurseur();
                            continue;
                        }
                        // Échéance passée pendant le travail précédent : la demande suivante la constate.
                        c.ExpirerCurseur();
                        lock (verrou) {
                            c.Reprendre();
                            courante = c;
                            if (fermeture) c.Interrompre();
                        }
                        travail(c);
                        c.FermerCurseurInterrompu();
                    }
                    c.FermerCurseur("fermeture");
                    // Les lectures encore ouvertes des onglets bloqueraient le point de contrôle WAL.
                    FermerRequetes();
                    if (controleWal && !c.LectureSeule) {
                        try { c.ControlerWal(); }
                        catch (Exception e) { ErreurWal = e.Message; }
                    }
                }
            } catch (Exception e) { pret.TrySetException(e); }
        });
        thread.Name = "PS-SQLITE " + Id;
        thread.IsBackground = true;
        thread.Start();
        try { LectureSeule = pret.Task.GetAwaiter().GetResult(); }
        catch { Dispose(); throw; }
    }

    public Hashtable Info() {
        return new Hashtable {{"id",Id},{"chemin",Chemin},{"nom",Path.GetFileName(Chemin)},{"lectureSeule",LectureSeule}};
    }

    internal Task<string> Planifier(Func<Connexion,string> action) {
        var resultat = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously);
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            travaux++;
            file.Add(delegate(Connexion c) {
                string valeur = null;
                Exception erreur = null;
                try {
                    c.VerifierAnnulation();
                    valeur = action(c);
                }
                catch (Exception e) { erreur = e; }
                // Inclure les échecs après BEGIN. Seul ce thread consulte SQLite.
                lock (verrou) {
                    // Retirer le travail avant de publier sa fin aux appelants.
                    courante = null;
                    transaction = c.TransactionOuverte;
                    travaux--;
                }
                if (erreur == null) resultat.SetResult(valeur);
                else resultat.SetException(erreur);
            });
        }
        return resultat.Task;
    }

    public Task<string> Lancer(string sql, IDictionary noms, object[] valeurs, int plafond) {
        return Planifier(c => c.Executer(sql,noms,valeurs,plafond));
    }
    public string Executer(string sql, IDictionary noms, object[] valeurs, int plafond) {
        return Lancer(sql,noms,valeurs,plafond).GetAwaiter().GetResult();
    }
    public string Schema() { return Planifier(c => c.Schema()).GetAwaiter().GetResult(); }
    public bool Interrompre() {
        lock (verrou) {
            if (courante == null) return false;
            courante.Interrompre();
            return true;
        }
    }
    partial void InterrompreRequetes();
    partial void FermerRequetes();

    partial void VerifierRequetes(ref string motif);

    internal string ObstacleArret() {
        lock (verrou) {
            if (travaux != 0) return "Une exécution ou un import est en cours.";
            if (transaction) return "Une transaction est ouverte. Validez-la ou annulez-la avant de quitter.";
            string motif = null;
            VerifierRequetes(ref motif);
            return motif;
        }
    }

    public void CommencerFermeture(bool pointDeControle = false) {
        lock (verrou) {
            if (fermeture) return;
            fermeture = true;
            controleWal = pointDeControle;
            file.CompleteAdding();
            InterrompreRequetes();
            Interrompre();
        }
    }

    public void Dispose() {
        CommencerFermeture();
        lock (verrouDisposition) {
            if (disposee) return;
            FermerRequetes();
            thread.Join();
            file.Dispose();
            NettoyerTeleversements();
            disposee = true;
        }
    }
}
}
