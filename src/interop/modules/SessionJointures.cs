namespace PsSqlite {
using System;
using System.Collections.Generic;
using System.IO;

public sealed partial class Session {
    string comptage;
    volatile bool arretComptage;

    public System.Threading.Tasks.Task<string> LancerComptageJointures(string jeton, string gauche,
            string droite, string[] clesG, string[] clesD) {
        Guid id;
        if (!Guid.TryParseExact(jeton,"D",out id)) throw new ArgumentException("Identifiant de comptage invalide.");
        lock (verrou) {
            // Ne pas placer le contrôle derrière une requête de durée inconnue.
            if (travaux != 0) throw new InvalidOperationException("Session occupée. Réessayez après l’exécution.");
            comptage = jeton;
            arretComptage = false;
            return Planifier(c => {
                try { return c.CompterJointure(gauche,droite,clesG,clesD,() => arretComptage); }
                finally { lock (verrou) comptage = null; }
            });
        }
    }

    public bool ArreterComptageJointures(string jeton) {
        lock (verrou) {
            if (jeton == null || comptage != jeton) return false;
            arretComptage = true;
            return true;
        }
    }

    sealed class TicketJointures {
        internal readonly DateTime Expiration = DateTime.UtcNow.AddMinutes(2);
        internal readonly ExportCsvJointures Export;
        internal TicketJointures(ExportCsvJointures export) { Export = export; }
    }

    readonly Dictionary<string,TicketJointures> ticketsJointures = new Dictionary<string,TicketJointures>();

    public string PreparerExportJointures(string sql, object[] valeurs, string separateur, bool bom, string encodage) {
        var export = new ExportCsvJointures(sql,valeurs,separateur,bom,encodage);
        Planifier(c => { export.Verifier(c); return null; }).GetAwaiter().GetResult();

        lock (ticketsJointures) {
            DateTime maintenant = DateTime.UtcNow;
            var expires = new List<string>();
            foreach (var entree in ticketsJointures)
                if (entree.Value.Expiration <= maintenant) expires.Add(entree.Key);
            foreach (string cle in expires) ticketsJointures.Remove(cle);
            if (ticketsJointures.Count >= 16)
                throw new InvalidOperationException("Trop de téléchargements en attente.");
            string ticket = Guid.NewGuid().ToString("N");
            ticketsJointures.Add(ticket,new TicketJointures(export));
            return ticket;
        }
    }

    public ExportCsvJointures RetirerExportJointures(string ticket) {
        lock (ticketsJointures) {
            TicketJointures entree;
            if (ticket == null || !ticketsJointures.TryGetValue(ticket,out entree)) return null;
            ticketsJointures.Remove(ticket);
            return entree.Expiration > DateTime.UtcNow ? entree.Export : null;
        }
    }

    public void EcrireExportJointures(ExportCsvJointures export, Stream destination) {
        Planifier(c => export.Ecrire(c,destination)).GetAwaiter().GetResult();
    }

    public void ExporterJointures(string sql, object[] valeurs, string separateur, bool bom, Stream destination) {
        EcrireExportJointures(new ExportCsvJointures(sql,valeurs,separateur,bom),destination);
    }

    public string ApercuJointures(string sql, object[] valeurs, int plafond) {
        return Planifier(c => {
            c.VerifierRequeteJointures(sql,valeurs);
            return c.Executer(sql,null,valeurs,plafond);
        }).GetAwaiter().GetResult();
    }

    readonly Dictionary<Guid,Action> apercusJointures = new Dictionary<Guid,Action>();

    public void DiffuserApercuJointures(Guid jeton, string sql, object[] valeurs, int plafond, Stream sortie) {
        DiffuserLots((c,envoyer) => c.ExecuterRequete(sql,0,0,false,plafond,envoyer,valeurs,true),sortie,jeton);
    }

    public bool ArreterApercuJointures(Guid jeton) {
        lock (verrou) {
            Action arreter;
            if (!apercusJointures.TryGetValue(jeton,out arreter)) return false;
            arreter();
            return true;
        }
    }

    public string EnregistrerVueJointures(string nom, string sql, object[] valeurs) {
        return Planifier(c => c.CreerVueJointures(nom,sql,valeurs)).GetAwaiter().GetResult();
    }
}
}
