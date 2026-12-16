using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Microsoft.Win32.SafeHandles;

namespace PsSqliteCapture {
public sealed class ArbreCapture : IDisposable {
    readonly SafeFileHandle job;
    public readonly int ProcessusRacine;

    public ArbreCapture(string executable, string arguments) {
        job = CreateJobObject(IntPtr.Zero,null);
        if (job.IsInvalid) throw Erreur("Créer le Job Object");
        try {
            var limites = new LimitesEtendues();
            limites.Base.Flags = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            uint taille = (uint)Marshal.SizeOf(typeof(LimitesEtendues));
            if (!SetInformationJobObject(job,9,ref limites,taille)) throw Erreur("Protéger l’arbre de capture");
            var demarrage = new Demarrage();
            demarrage.Taille = Marshal.SizeOf(typeof(Demarrage));
            Processus p;
            var commande = new StringBuilder("\"" + executable + "\" " + arguments);
            // Inscrire le processus dans le job avant qu’il puisse créer un enfant.
            if (!CreateProcess(executable,commande,IntPtr.Zero,IntPtr.Zero,false,0x08000004,
                    IntPtr.Zero,null,ref demarrage,out p)) throw Erreur("Créer le processus de capture");
            using (var processus = new SafeFileHandle(p.Handle,true))
            using (var thread = new SafeFileHandle(p.Thread,true)) {
                if (!AssignProcessToJobObject(job,processus)) {
                    var erreur = Erreur("Isoler le processus de capture");
                    TerminateProcess(processus,1);
                    throw erreur;
                }
                if (ResumeThread(thread) == uint.MaxValue) throw Erreur("Démarrer le processus de capture");
                ProcessusRacine = p.Id;
            }
        } catch { job.Dispose(); throw; }
    }

    public void Dispose() {
        if (job.IsClosed) return;
        try {
            if (!TerminateJobObject(job,0)) throw Erreur("Terminer l’arbre de capture");
            var chrono = Stopwatch.StartNew();
            while (true) {
                Comptage compte;
                if (!QueryInformationJobObject(job,1,out compte,(uint)Marshal.SizeOf(typeof(Comptage)),IntPtr.Zero))
                    throw Erreur("Vérifier l’arrêt de l’arbre de capture");
                if (compte.Actifs == 0) return;
                if (chrono.ElapsedMilliseconds > 5000) throw new TimeoutException("L’arbre de capture tarde à s’arrêter.");
                Thread.Sleep(20);
            }
        } finally { job.Dispose(); }
    }

    static Exception Erreur(string operation) {
        var native = new Win32Exception(Marshal.GetLastWin32Error());
        return new InvalidOperationException(operation + " : " + native.Message,native);
    }

    [StructLayout(LayoutKind.Sequential)]
    struct Limites {
        public long TempsProcessus, TempsJob;
        public uint Flags;
        public UIntPtr MinMemoire, MaxMemoire;
        public uint MaxProcessus;
        public UIntPtr Affinite;
        public uint Priorite, Planification;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct LimitesEtendues {
        public Limites Base;
        public ulong Lectures, Ecritures, AutresOperations, OctetsLus, OctetsEcrits, AutresOctets;
        public UIntPtr LimiteProcessus, LimiteJob, PicProcessus, PicJob;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Comptage {
        public long TempsUtilisateur, TempsNoyau, TempsUtilisateurPeriode, TempsNoyauPeriode;
        public uint FautesDePage, Total, Actifs, Termines;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Demarrage {
        public int Taille;
        public IntPtr Reserve, Bureau, Titre;
        public int X, Y, Largeur, Hauteur, Colonnes, Lignes, Remplissage, Flags;
        public short Affichage, TailleReserve;
        public IntPtr OctetsReserve, Entree, Sortie, Erreur;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Processus {
        public IntPtr Handle, Thread;
        public int Id, IdThread;
    }

    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern SafeFileHandle CreateJobObject(IntPtr securite,string nom);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool SetInformationJobObject(SafeFileHandle job,int classe,ref LimitesEtendues limites,uint taille);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool QueryInformationJobObject(SafeFileHandle job,int classe,out Comptage compte,uint taille,IntPtr retour);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool AssignProcessToJobObject(SafeFileHandle job,SafeFileHandle processus);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool TerminateJobObject(SafeFileHandle job,uint code);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool TerminateProcess(SafeFileHandle processus,uint code);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern uint ResumeThread(SafeFileHandle thread);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern bool CreateProcess(string app,StringBuilder commande,IntPtr securiteProcessus,IntPtr securiteThread,
        bool heriter,uint flags,IntPtr env,string dossier,ref Demarrage demarrage,out Processus processus);
}
}
