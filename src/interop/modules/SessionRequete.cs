namespace PsSqlite {
using System;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.IO;
using System.Text;
using System.Threading.Tasks;

public sealed partial class Session {
    // Seules les bases de l’explorateur sont dans le registre HTTP commun.
    readonly Dictionary<string,Session> requetes = new Dictionary<string,Session>();

    public Session OuvrirRequete() {
        var onglet = new Session(Chemin,LectureSeule,false);
        lock (verrou) {
            if (!fermeture) {
                requetes.Add(onglet.Id,onglet);
                return onglet;
            }
        }
        onglet.Dispose();
        throw new InvalidOperationException("Base fermée.");
    }

    public Session TrouverRequete(string id) {
        lock (verrou) {
            Session onglet;
            return id != null && requetes.TryGetValue(id,out onglet) ? onglet : null;
        }
    }

    public void FermerRequete(string id) {
        Session onglet;
        lock (verrou) {
            if (!requetes.TryGetValue(id,out onglet)) return;
            requetes.Remove(id);
        }
        onglet.Dispose();
    }

    partial void VerifierRequetes(ref string motif) {
        foreach (var onglet in requetes.Values) {
            motif = onglet.ObstacleArret();
            if (motif != null) return;
        }
    }

    partial void InterrompreRequetes() {
        foreach (var onglet in requetes.Values) onglet.CommencerFermeture();
    }

    // Appelée par le thread de la base avant son point de contrôle WAL et par Dispose. Un onglet ne
    // quitte la liste qu'une fois libéré : chaque appelant revient donc après la fermeture de leurs
    // connexions, curseurs compris (Dispose d'un onglet attend une libération déjà en cours).
    partial void FermerRequetes() {
        Session[] reste;
        lock (verrou) reste = new List<Session>(requetes.Values).ToArray();
        foreach (var onglet in reste) onglet.Dispose();
        lock (verrou) foreach (var onglet in reste) requetes.Remove(onglet.Id);
    }

    public Task<string> LancerRequete(string sql, int debut, int fin, bool courante, int plafond) {
        return Planifier(c => Noter(c,() => c.ExecuterRequete(sql,debut,fin,courante,plafond)));
    }

    // Le thread SQLite peut finaliser indépendamment des dernières écritures HTTP.
    // La file bornée évite d’accumuler les données d’un navigateur lent.
    public void DiffuserRequete(string sql, int debut, int fin, bool courante, int plafond, Stream sortie) {
        DiffuserLots((c,envoyer) => Noter(c,() => c.ExecuterRequete(sql,debut,fin,courante,plafond,envoyer)),sortie);
    }

    // Note l'instruction exécutée dans l'historique, y compris après une erreur ou une interruption.
    string Noter(Connexion c, Func<string> executer) {
        var chrono = System.Diagnostics.Stopwatch.StartNew();
        c.DernierSql = null;
        c.DerniereErreur = null;
        c.LignesLues = 0;
        string erreur = null;
        try { return executer(); }
        catch (Exception e) { erreur = e.Message; throw; }
        finally {
            if (c.DernierSql != null)
                Historique.Noter(Chemin,c.DernierSql,chrono.ElapsedMilliseconds,c.LignesLues,c.DerniereErreur ?? erreur);
        }
    }

    void DiffuserLots(Func<Connexion,Action<string>,string> lire, Stream sortie, Guid? jeton = null) {
        using (var lots = new BlockingCollection<string>(4)) {
            Connexion lecture = null;
            bool annuler = false, rompu = false;
            Action arreter = delegate {
                lock (verrou) {
                    annuler = true;
                    if (lecture != null) lecture.Interrompre();
                }
            };
            if (jeton.HasValue) {
                lock (verrou) {
                    if (apercusJointures.ContainsKey(jeton.Value))
                        throw new ArgumentException("Cet aperçu est déjà en cours.");
                    apercusJointures.Add(jeton.Value,arreter);
                }
            }
            try {
                var travail = Planifier(c => {
                    lock (verrou) {
                        lecture = c;
                        if (annuler) c.Interrompre();
                    }
                    try {
                        return lire(c,delegate(string paquet) {
                            while (!lots.TryAdd(paquet,50)) c.VerifierAnnulation();
                        });
                    } finally {
                        lock (verrou) lecture = null;
                    }
                });
                var termine = travail.ContinueWith(delegate(Task<string> t) { lots.CompleteAdding(); },
                                     TaskContinuationOptions.ExecuteSynchronously);
                Action<string> ecrire = delegate(string paquet) {
                    byte[] octets = Encoding.UTF8.GetBytes(paquet + "\n");
                    try {
                        sortie.Write(octets,0,octets.Length);
                        sortie.Flush();
                    } catch { rompu = true; throw; }
                };
                try {
                    foreach (string lot in lots.GetConsumingEnumerable()) ecrire(lot);
                    ecrire(travail.GetAwaiter().GetResult());
                } finally {
                    if (!travail.IsCompleted) arreter();
                    termine.GetAwaiter().GetResult();
                }
            } finally {
                if (jeton.HasValue) lock (verrou) apercusJointures.Remove(jeton.Value);
                // F-101 : un flux coupé a pu perdre des lignes que le curseur gardé compte comme envoyées,
                // ou le bilan qui l'annonce : une suite laisserait un trou dans la grille du client.
                if (rompu) FermerCurseurApresCoupure();
            }
        }
    }

    public string EtatRequete() {
        return Planifier(c => Json.Texte(c.EtatRequete())).GetAwaiter().GetResult();
    }
}
}
