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

    partial void FermerRequetes() {
        Session[] reste;
        lock (verrou) {
            reste = new List<Session>(requetes.Values).ToArray();
            requetes.Clear();
        }
        foreach (var onglet in reste) onglet.Dispose();
    }

    public Task<string> LancerRequete(string sql, int debut, int fin, bool courante, int plafond) {
        return Planifier(c => c.ExecuterRequete(sql,debut,fin,courante,plafond));
    }

    // Le thread SQLite peut finaliser indépendamment des dernières écritures HTTP.
    // La file bornée évite d’accumuler les données d’un navigateur lent.
    public void DiffuserRequete(string sql, int debut, int fin, bool courante, int plafond, Stream sortie) {
        using (var lots = new BlockingCollection<string>(4)) {
            var travail = Planifier(c => c.ExecuterRequete(sql,debut,fin,courante,plafond,delegate(string paquet) {
                while (!lots.TryAdd(paquet,50)) c.VerifierAnnulation();
            }));
            var termine = travail.ContinueWith(delegate(Task<string> t) { lots.CompleteAdding(); },
                                 TaskContinuationOptions.ExecuteSynchronously);
            Action<string> ecrire = delegate(string paquet) {
                byte[] octets = Encoding.UTF8.GetBytes(paquet + "\n");
                sortie.Write(octets,0,octets.Length);
                sortie.Flush();
            };
            try {
                foreach (string lot in lots.GetConsumingEnumerable()) ecrire(lot);
                ecrire(travail.GetAwaiter().GetResult());
            } finally {
                if (!travail.IsCompleted) {
                    Interrompre();
                }
                termine.GetAwaiter().GetResult();
            }
        }
    }

    public string EtatRequete() {
        return Planifier(c => Json.Texte(c.EtatRequete())).GetAwaiter().GetResult();
    }
}
}
