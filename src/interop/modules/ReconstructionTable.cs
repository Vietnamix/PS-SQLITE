namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

public sealed class ReconstructionTable {
    public string Schema = "main", Table, NouveauNom, Corps, Travail;
    public bool Confirme, SansCopie;
    public readonly List<KeyValuePair<string,string>> Colonnes = new List<KeyValuePair<string,string>>();
    public void Ajouter(string cible, string source) {
        Colonnes.Add(new KeyValuePair<string,string>(cible, source));
    }
    public volatile int Etape;
    public int Statut = 200;

    // Inscription avant mise en file. Une annulation tardive ne doit pas viser le travail suivant.
    static readonly ConcurrentDictionary<string,ReconstructionTable> travaux =
        new ConcurrentDictionary<string,ReconstructionTable>();
    Connexion active;
    bool annule, termine;
    internal void Inscrire() {
        if (Travail == null) Travail = Guid.NewGuid().ToString("N");
        if (!Regex.IsMatch(Travail, @"\A[0-9a-f]{16,64}\z"))
            throw new ArgumentException("Identifiant de travail invalide.");
        if (!travaux.TryAdd(Travail,this)) throw new InvalidOperationException("Travail déjà en cours.");
    }
    internal void Retirer() {
        ReconstructionTable retire;
        travaux.TryRemove(Travail,out retire);
    }
    internal void Activer(Connexion c) {
        lock (this) {
            active = c;
            termine = c == null;
            if (annule && c != null) c.Interrompre();
        }
    }
    internal void AvantValidation(Connexion c) {
        lock (this) {
            c.VerifierAnnulation();
            termine = true;
        }
    }
    public static bool Interrompre(string travail) {
        ReconstructionTable demande;
        if (travail == null || !travaux.TryGetValue(travail,out demande)) return false;
        lock (demande) {
            if (demande.termine) return false;
            demande.annule = true;
            if (demande.active != null) demande.active.Interrompre();
        }
        return true;
    }
}

public sealed partial class Session {
    public async Task<string> LancerReconstruction(ReconstructionTable demande, bool executer) {
        demande.Inscrire();
        try {
            return await Planifier(c => {
                try {
                    demande.Activer(c);
                    return c.Reconstruire(demande,executer);
                } finally { demande.Activer(null); }
            }).ConfigureAwait(false);
        } finally { demande.Retirer(); }
    }
}

public sealed partial class Connexion {
    // Même API que la sauvegarde, mais depuis la connexion propriétaire, y compris pour
    // les schémas en mémoire. La destination peut aussi être le bac d'essai du plan.
    const string BibliothequeCopie = "winsqlite3.dll";
    [DllImport(BibliothequeCopie, CallingConvention = CallingConvention.StdCall)]
    static extern IntPtr sqlite3_backup_init(IntPtr destination, IntPtr cible, IntPtr source, IntPtr origine);
    [DllImport(BibliothequeCopie, CallingConvention = CallingConvention.StdCall)]
    static extern int sqlite3_backup_step(IntPtr copie, int pages);
    [DllImport(BibliothequeCopie, CallingConvention = CallingConvention.StdCall)]
    static extern int sqlite3_backup_finish(IntPtr copie);

    void CopierPages(Connexion destination, string schema) {
        var nom = N.Utf8(schema);
        try {
            IntPtr copie = sqlite3_backup_init(destination.db,nom,db,nom);
            if (copie == IntPtr.Zero) {
                destination.Verifier(N.sqlite3_extended_errcode(destination.db) & 255,0);
                throw new InvalidOperationException("Sauvegarde impossible.");
            }
            int rc, fin;
            try {
                do {
                    VerifierAnnulation();
                    rc = sqlite3_backup_step(copie,Sauvegarde.PagesParEtape);
                } while (rc == 0);
            } finally { fin = sqlite3_backup_finish(copie); }
            destination.Verifier(rc == 101 ? fin : rc,0);
        } finally { N.Free(nom); }
    }

    void CompacterVers(string chemin) {
        // Seul le VACUUM interne peut attacher sa destination. Aucune instruction
        // fournie par le client n'est préparée sous cet autorisateur.
        SqAuthCb copie = (p,action,a,b,c,d) => action == 24 ? 0 : autoriser(p,action,a,b,c,d);
        Verifier(N.sqlite3_set_authorizer(db,copie,IntPtr.Zero),0);
        try {
            using (var instruction = Preparer("VACUUM INTO ?")) {
                instruction.Lier(1,chemin);
                instruction.Avancer();
            }
        } finally {
            Verifier(N.sqlite3_set_authorizer(db,autoriser,IntPtr.Zero),0);
            GC.KeepAlive(copie);
        }
    }

    sealed class CopieSecurite {
        const int LimiteChemin = 259, LimiteFragment = 16, TailleEmpreinte = 10;
        const string Marque = "pssqlite-", Extension = ".sqlite";
        const string MotifCheminLong = "Le chemin du dossier des copies est trop long. Choisissez un dossier plus court pour que le chemin complet de la copie tienne en 259 caractères.";
        public string Dossier, Motif, Fichier;
        public long Duree;
        string prefixe, ancienPrefixe, chemin;
        public Hashtable Description() {
            return new Hashtable {{"possible",Motif == null},{"dossier",Dossier},{"motif",Motif},
                {"methode",N.Version >= 3027000 ? "VACUUM INTO" : "backup"}};
        }

        static string Fragment(string nom) {
            var texte = new StringBuilder();
            foreach (char c in nom) {
                if (texte.Length >= 32) break;
                texte.Append(Char.IsLetterOrDigit(c) || c == '-' || c == '.' ? c : '_');
            }
            return texte.ToString();
        }

        public CopieSecurite(Connexion c,string schema,string table) {
            var ligne = c.Lire("PRAGMA database_list").Find(r => (string)r[1] == schema);
            string fichier = ligne == null ? null : ligne[2] as string;
            if (schema == "temp" || String.IsNullOrEmpty(fichier)) {
                Motif = "Base en mémoire ou temporaire.";
                return;
            }
            long taille = (long)c.Lire("PRAGMA main.page_size")[0][0] * (long)c.Lire("PRAGMA main.page_count")[0][0];
            try {
                string choix = Environment.GetEnvironmentVariable("PSSQLITE_COPIES");
                Dossier = Path.GetFullPath(String.IsNullOrWhiteSpace(choix) ?
                    Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"PS-SQLITE","copies") : choix);
                string date = DateTime.UtcNow.ToString("yyyyMMdd-HHmmss",CultureInfo.InvariantCulture);
                string id = Convert.ToBase64String(Guid.NewGuid().ToByteArray()).TrimEnd('=').Replace('+','-').Replace('/','_');
                // Réserver l'empreinte, la date, l'identifiant et les séparateurs avant de raccourcir les noms.
                int place = LimiteChemin - Path.Combine(Dossier,Marque + date + "+++" + id + Extension).Length
                    - TailleEmpreinte * 2 - 1;
                if (place < 2) {
                    Motif = MotifCheminLong;
                    return;
                }
                if (File.Exists(Dossier)) throw new IOException("Le dossier des copies désigne un fichier.");
                if (new DriveInfo(Path.GetPathRoot(Dossier)).AvailableFreeSpace < taille + 1048576L)
                    Motif = "Espace libre insuffisant pour la copie de sécurité.";
                string nomBase = Fragment(Path.GetFileName(fichier));
                string nomTable = Fragment(table);
                // Garder la même empreinte pour les deux formats de nom.
                using (var h = SHA256.Create()) {
                    byte[] octets = h.ComputeHash(Encoding.UTF8.GetBytes(Path.GetFullPath(fichier).ToUpperInvariant()));
                    string empreinte = BitConverter.ToString(octets,0,TailleEmpreinte).Replace("-","");
                    prefixe = Marque + empreinte + "-";
                    ancienPrefixe = Marque + nomBase + "-" + empreinte + "-";
                }
                int longueurBase = Math.Min(Math.Min(nomBase.Length,LimiteFragment),place / 2);
                int longueurTable = Math.Min(Math.Min(nomTable.Length,LimiteFragment),place - longueurBase);
                longueurBase = Math.Min(Math.Min(nomBase.Length,LimiteFragment),place - longueurTable);
                chemin = Path.Combine(Dossier,prefixe + date + "+" + nomBase.Substring(0,longueurBase) + "+"
                    + nomTable.Substring(0,longueurTable) + "+" + id + Extension);
            } catch (PathTooLongException) {
                Motif = Dossier == null ? MotifCheminLong : "Le chemin de la base est trop long pour préparer la copie de sécurité.";
            } catch (Exception e) { Motif = "Dossier de copie indisponible. " + e.Message; }
        }

        public void Creer(Connexion c) {
            if (Motif != null) throw new InvalidOperationException(Motif + " Accord sansCopie requis.");
            var chrono = Stopwatch.StartNew();
            string partiel = Path.Combine(Dossier,Guid.NewGuid().ToString("N") + ".partiel");
            try {
                Directory.CreateDirectory(Dossier);
                using (File.Open(partiel,FileMode.CreateNew,FileAccess.Write)) { }
                try {
                    if (N.Version >= 3027000) c.CompacterVers(partiel);
                    else using (var destination = new Connexion(partiel,false,false)) c.CopierPages(destination,"main");
                    c.VerifierAnnulation();
                    using (var verification = new Connexion(partiel,false,false)) { }
                    File.Move(partiel,chemin);
                    Fichier = chemin;
                } finally { Sauvegarde.Nettoyer(partiel); }
            } catch (ErreurSql e) {
                if (e.Code == 5 || e.Code == 6 || e.Code == 9) throw;
                throw new ErreurSql(e.Code,"Copie de sécurité impossible. " + e.Message + " Accord sansCopie requis.",-1);
            } catch (Exception e) {
                throw new IOException("Copie de sécurité impossible. " + e.Message + " Accord sansCopie requis.");
            } finally { Duree = chrono.ElapsedMilliseconds; }
            Purger();
        }

        // Seulement nos noms complets, après publication d'une nouvelle copie ouvrable.
        void Purger() {
            try {
                var modele = new Regex(@"\A" + Regex.Escape(prefixe) + @"[0-9]{8}-[0-9]{6}\+[\p{L}\p{Nd}_.-]{1,16}\+[\p{L}\p{Nd}_.-]{1,16}\+[A-Za-z0-9_-]{22}\.sqlite\z");
                var ancienModele = new Regex(@"\A" + Regex.Escape(ancienPrefixe) + @"[0-9]{8}-[0-9]{6}-[0-9]{7}-[\p{L}\p{Nd}_.-]{1,32}-[a-f0-9]{32}\.sqlite\z");
                var dossier = new DirectoryInfo(Dossier);
                var autres = dossier.GetFiles(prefixe + "*" + Extension)
                    .Where(x => !String.Equals(x.FullName,Fichier,StringComparison.OrdinalIgnoreCase) && modele.IsMatch(x.Name))
                    .Concat(dossier.GetFiles(ancienPrefixe + "*" + Extension).Where(x => ancienModele.IsMatch(x.Name)));
                int rang = 1;
                DateTime limite = DateTime.UtcNow.AddDays(-30);
                foreach (var f in autres.OrderByDescending(x => x.LastWriteTimeUtc)) {
                    if (++rang <= 10 && f.LastWriteTimeUtc >= limite) continue;
                    try {
                        string aSupprimer = f.FullName;
                        // Les anciennes copies publiées sous PowerShell 7 peuvent dépasser la limite.
                        if (aSupprimer.Length > LimiteChemin && !aSupprimer.StartsWith(@"\\?\",StringComparison.Ordinal))
                            aSupprimer = aSupprimer.StartsWith(@"\\",StringComparison.Ordinal) ?
                                @"\\?\UNC\" + aSupprimer.Substring(2) : @"\\?\" + aSupprimer;
                        File.Delete(aSupprimer);
                    } catch (IOException) { } catch (UnauthorizedAccessException) { }
                }
            } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }

    public string Reconstruire(ReconstructionTable demande, bool executer) {
        return new Reconstruction(this,demande,executer).Traiter();
    }

    sealed class Reconstruction {
        readonly Connexion source;
        Connexion c;
        readonly ReconstructionTable d;
        readonly bool executer;
        readonly string schema, table, nomFinal, provisoire = "pssqlite_" + Guid.NewGuid().ToString("N");
        readonly List<string> avertissements = new List<string>();
        readonly List<Hashtable> violations = new List<Hashtable>();
        readonly List<Hashtable> etapes = new List<Hashtable>();
        readonly List<Objet> objets = new List<Objet>();
        readonly List<string> index = new List<string>(), vues = new List<string>(), declencheurs = new List<string>();
        readonly Stopwatch chrono = Stopwatch.StartNew();
        CopieSecurite copie;
        bool cles, ancienMode, renommer;
        long version;
        string creation, contexte;
        List<object[]> cibles, sources;

        public Reconstruction(Connexion origine, ReconstructionTable demande, bool appliquer) {
            source = c = origine;
            d = demande;
            executer = appliquer;
            schema = d.Schema;
            table = d.Table;
            nomFinal = d.NouveauNom ?? table;
            foreach (string explication in new[] {
                "Suspendre les clés étrangères si elles sont actives.",
                "Réserver l’écriture pour toute la transaction.",
                "Relever les définitions et les dépendances.",
                "Créer la nouvelle table sous un nom provisoire.",
                "Copier les lignes et conserver la séquence éventuelle.",
                "Retirer les objets dépendants et l’ancienne table.",
                "Rendre son nom à la table.",
                "Recréer les index et les déclencheurs de tables.",
                "Rétablir et vérifier les vues et déclencheurs, puis appliquer le renommage éventuel.",
                "Contrôler les clés étrangères si elles étaient actives.",
                "Valider en l’absence d’erreur.",
                "Rétablir les réglages de la connexion."
            }) etapes.Add(new Hashtable {{"numero",etapes.Count+1},{"explication",explication},{"sql",""}});
        }

        string Id(string nom) { return Identifiant(schema) + "." + Identifiant(nom); }
        static string Texte(string s) { return "'" + s.Replace("'","''") + "'"; }
        void Ajouter(int numero,string sql) {
            var ligne = etapes[numero-1];
            string avant = (string)ligne["sql"];
            ligne["sql"] = avant.Length == 0 ? sql : avant + ";\n" + sql;
        }
        void Faire(int numero,string sql) {
            d.Etape = numero;
            Ajouter(numero,sql);
            c.ExecuterDefinition(sql);
        }
        long Entier(string pragma) { return (long)c.Lire("PRAGMA " + pragma)[0][0]; }

        public string Traiter() {
            d.Statut = 200;
            d.Etape = 0;
            try {
                if (executer && c.LectureSeule) {
                    d.Statut = 403;
                    throw new InvalidOperationException("Base en lecture seule.");
                }
                if (executer && !d.Confirme) throw new ArgumentException("Confirmation explicite requise.");
                if (c.TransactionOuverte) throw new InvalidOperationException("Terminez la transaction ouverte avant la reconstruction.");
                if (schema != "main" && schema != "temp") throw new ArgumentException("Schéma main ou temp attendu.");
                if (String.IsNullOrWhiteSpace(table) || String.IsNullOrWhiteSpace(nomFinal) ||
                    table.Contains("\0") || nomFinal.Contains("\0") || table.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase) ||
                    nomFinal.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
                    throw new ArgumentException("Nom de table utilisateur invalide.");
                renommer = !MemeNom(table,nomFinal);
                cles = Entier("foreign_keys") != 0;
                ancienMode = N.Version >= 3025002 && Entier("legacy_alter_table") != 0;
                if ((string)c.Lire("PRAGMA " + schema + ".journal_mode")[0][0] == "off")
                    throw new InvalidOperationException("Le journal est désactivé. Rétablissez-le pour garantir le retour arrière.");
                if (Entier("ignore_check_constraints") != 0)
                    throw new InvalidOperationException("Réactivez les contraintes CHECK avant la reconstruction.");
                version = Entier(schema + ".data_version");
                Valider();
                copie = new CopieSecurite(c,schema,table);
                if (executer) {
                    d.Etape = 0;
                    if (!d.SansCopie) copie.Creer(c);
                    Proceder();
                    return Bilan(null);
                }
                Repetition();
                return Json.Texte(new Hashtable {{"etapes",etapes},{"avertissements",avertissements},
                    {"recrees",new Hashtable {{"index",index},{"declencheurs",declencheurs},{"vues",vues}}},
                    {"copie",copie.Description()}});
            } catch (Exception e) {
                if (d.Statut == 200) d.Statut = 400;
                return Bilan(e);
            }
        }

        string Bilan(Exception erreur) {
            long duree = chrono.ElapsedMilliseconds;
            var bilan = new Hashtable {{"ok",erreur == null},{"duree",duree},{"dureeMs",duree},
                {"copie",copie == null ? null : copie.Fichier},{"dureeCopie",copie == null ? 0L : copie.Duree},
                {"verificationCles",violations}};
            if (erreur != null) {
                var sql = erreur as ErreurSql;
                int code = sql == null ? 0 : sql.Code;
                string message = erreur.Message;
                if (code == 5 || code == 6) message = "Base occupée par une autre session. Réessayez après sa transaction.";
                else if (code == 9) message = "Reconstruction interrompue.";
                else if (!String.IsNullOrEmpty(contexte)) message = contexte + ". " + message;
                bilan["erreur"] = message;
                bilan["code"] = code;
                bilan["position"] = sql == null ? -1 : sql.Position;
                bilan["etape"] = d.Etape;
            }
            return Json.Texte(bilan);
        }

        List<object[]> Colonnes(string nom) {
            if (schema == "main") return c.InfosColonnes(Identifiant(nom));
            // table_info exclut déjà les colonnes générées des cibles temporaires.
            return c.Lire("PRAGMA temp.table_info(" + Identifiant(nom) + ")");
        }

        static bool Ordinaire(object[] r) { return r.Length < 7 || (long)r[6] == 0; }

        void Valider() {
            var info = schema == "main" ? c.InfoTable(table) : null;
            if (schema == "main" && (info == null || (string)info[2] != "table"))
                throw new ArgumentException("Table ordinaire introuvable dans main.");
            var definition = c.Lire("SELECT sql FROM " + schema + ".sqlite_master WHERE type='table' AND name=" + Texte(table));
            if (definition.Count == 0 || MotsVue((string)definition[0][0]).Take(2).Any(m => m.Est("VIRTUAL")))
                throw new ArgumentException("Table ordinaire introuvable.");
            if (renommer && c.Lire("SELECT 1 FROM " + schema + ".sqlite_master WHERE type<>'trigger' AND name=" +
                Texte(nomFinal) + " COLLATE NOCASE").Count != 0) throw new ArgumentException("Nom final déjà utilisé.");
            sources = Colonnes(table);
            d.Etape = 4;
            if (String.IsNullOrWhiteSpace(d.Corps) || !d.Corps.TrimStart().StartsWith("(",StringComparison.Ordinal))
                throw new ArgumentException("La définition entre parenthèses est attendue.");
            creation = "CREATE TABLE " + Id(provisoire) + " " + d.Corps;
            using (c.Preparer(creation)) { }
            var mots = MotsVue(d.Corps).ToList();
            if (N.Version < 3037000 && mots.Skip(mots.FindLastIndex(m => m.Est(")"))+1).Any(m => m.Est("STRICT")))
                throw new ArgumentException("STRICT nécessite SQLite 3.37 ou plus.");
            using (var essai = new Connexion(":memory:",false,true)) {
                essai.ExecuterDefinition("CREATE TABLE main." + Identifiant(provisoire) + " " + d.Corps);
                cibles = essai.InfosColonnes(Identifiant(provisoire));
            }
            if (N.Version < 3031000 && mots.Where((m,i) => m.Est("AS") && i+1 < mots.Count && mots[i+1].Est("(")).Any())
                throw new ArgumentException("Les colonnes générées nécessitent SQLite 3.31 ou plus.");
            var restants = cibles.Where(Ordinaire).Select(r => (string)r[1]).ToList();
            foreach (var paire in d.Colonnes) {
                if (paire.Key == null || restants.RemoveAll(n => MemeNom(n,paire.Key)) != 1)
                    throw new ArgumentException("Cible inconnue, générée ou en double « " + paire.Key + " ».");
                if (paire.Value != null && !sources.Any(r => MemeNom((string)r[1],paire.Value)))
                    throw new ArgumentException("Source inconnue « " + paire.Value + " ».");
            }
            if (restants.Count > 0) throw new ArgumentException("Cible manquante « " + restants[0] + " ».");
        }

        void Repetition() {
            using (var essai = new Connexion(":memory:",false,true)) {
                // Copier aussi temp pour respecter les masquages et les déclencheurs temporaires.
                essai.Lire("PRAGMA page_size=" + Entier("main.page_size"));
                source.CopierPages(essai,"main");
                if (source.Lire("SELECT 1 FROM temp.sqlite_master LIMIT 1").Count != 0) {
                    essai.Lire("PRAGMA temp.page_size=" + Entier("temp.page_size") + "; SELECT 1 FROM temp.sqlite_master");
                    source.CopierPages(essai,"temp");
                }
                source.VerifierAnnulation();
                if (Entier(schema + ".data_version") != version) throw new InvalidOperationException("Base modifiée pendant la préparation. Réessayez.");
                c = essai;
                SqProgressCb arret = delegate { return source.annule ? 1 : 0; };
                N.sqlite3_progress_handler(c.db,1000,arret,IntPtr.Zero);
                try {
                    if (!cles) c.Lire("PRAGMA foreign_keys=OFF");
                    Proceder();
                    source.VerifierAnnulation();
                } finally {
                    N.sqlite3_progress_handler(c.db,1000,c.progression,IntPtr.Zero);
                    GC.KeepAlive(arret);
                }
            }
        }

        void Proceder() {
            try {
                if (cles) Faire(1,"PRAGMA foreign_keys=OFF");
                if (Entier("foreign_keys") != 0) throw new InvalidOperationException("Suspension des clés étrangères impossible.");
                if (ancienMode) Faire(1,"PRAGMA legacy_alter_table=OFF");
                Faire(2,"BEGIN IMMEDIATE");
                if (executer && Entier(schema + ".data_version") != version)
                    throw new InvalidOperationException("Une autre session a modifié la base pendant la copie. Réessayez.");
                Relever();
                Faire(4,creation);
                Transferer();
                foreach (var o in objets.Where(o => o.Type == "trigger")) Faire(6,"DROP TRIGGER " + o.Id);
                foreach (var o in objets.Where(o => o.Type == "view")) Faire(6,"DROP VIEW " + o.Id);
                Faire(6,"DROP TABLE " + Id(table));
                Faire(7,"ALTER TABLE " + Id(provisoire) + " RENAME TO " + Identifiant(renommer ? table : nomFinal));
                RetablirObjets();
                if (cles) VerifierCles();
                d.Etape = 11;
                Ajouter(11,"COMMIT");
                if (executer) {
                    d.AvantValidation(c);
                    c.ExecuterDefinition("COMMIT");
                }
            } finally {
                // Même une interruption pendant INSERT peut avoir déjà annulé la transaction.
                // Écarter une seconde interruption le temps de restaurer les PRAGMA.
                lock (c.verrou) {
                    bool interrompu = c.annule;
                    c.annule = false;
                    try {
                        try { c.AnnulerTransaction(); }
                        finally {
                            if (cles) {
                                Ajouter(12,"PRAGMA foreign_keys=ON");
                                c.Lire("PRAGMA foreign_keys=ON");
                            }
                            if (ancienMode) {
                                Ajouter(12,"PRAGMA legacy_alter_table=ON");
                                c.Lire("PRAGMA legacy_alter_table=ON");
                            }
                        }
                    } finally { c.annule = interrompu; }
                }
            }
        }

        sealed class Objet {
            public string Schema, Type, Nom, Parent, Sql;
            public List<MotVue> Mots;
            public string Id { get { return Identifiant(Schema) + "." + Identifiant(Nom); } }
            public string Creation() {
                // Le catalogue omet le schéma. L'imposer aussi pour les objets de temp.
                int i = Mots[1].Est("UNIQUE") ? 3 : 2;
                if (Mots[i].Est("IF")) i += 3;
                return Sql.Substring(0,Mots[i].Debut) + Id + Sql.Substring(Mots[i].Fin);
            }
            public bool Cite(string nom) { return Mots.Any(m => MemeNom(m.Valeur,nom)); }
        }

        void Relever() {
            d.Etape = 3;
            // Une source qui disparaît au profit d'une seule cible nouvelle est un
            // renommage. SQLite résout lui-même les références, y compris les clés entrantes.
            if (N.Version >= 3025000) {
                foreach (var paire in d.Colonnes) {
                    if (paire.Value == null || cibles.Any(r => MemeNom((string)r[1],paire.Value)) ||
                        sources.Any(r => MemeNom((string)r[1],paire.Key)) ||
                        d.Colonnes.Count(p => p.Value != null && MemeNom(p.Value,paire.Value)) != 1) continue;
                    try {
                        Faire(3,"ALTER TABLE " + Id(table) + " RENAME COLUMN " + Identifiant(paire.Value) +
                            " TO " + Identifiant(paire.Key));
                    } catch (ErreurSql e) {
                        if (executer || e.Code != 1) throw;
                        avertissements.Add("Renommage de « " + paire.Value + " ». " + e.Message);
                    }
                }
                sources = Colonnes(table);
            }
            var candidats = new List<Objet>();
            foreach (string s in schema == "main" ? new[]{"main","temp"} : new[]{"temp"}) {
                string sql = "SELECT type,name,tbl_name,sql FROM " + s +
                    ".sqlite_master WHERE sql IS NOT NULL AND type IN ('index','view','trigger') ORDER BY rowid";
                Ajouter(3,sql);
                foreach (var r in c.Lire(sql)) {
                    var o = new Objet {Schema=s,Type=(string)r[0],Nom=(string)r[1],Parent=(string)r[2],Sql=(string)r[3]};
                    if (o.Type == "index" && (s != schema || !MemeNom(o.Parent,table))) continue;
                    o.Mots = MotsVue(o.Sql).ToList();
                    candidats.Add(o);
                }
            }
            // Fermeture transitive pour les vues de vues, puis les déclencheurs portés
            // par ces vues ou les citant. Les littéraux peuvent élargir cette sélection.
            bool ajout;
            do {
                ajout = false;
                foreach (var o in candidats.Where(x => x.Type == "view" && !objets.Contains(x))) {
                    if (!o.Cite(table) && !vues.Any(o.Cite)) continue;
                    objets.Add(o);
                    vues.Add(o.Nom);
                    ajout = true;
                }
            } while (ajout);
            foreach (var o in candidats.Where(x => x.Type != "view")) {
                if (o.Type == "index") index.Add(o.Nom);
                else {
                    if (!MemeNom(o.Parent,table) && !o.Cite(table) && !vues.Any(o.Cite)) continue;
                    declencheurs.Add(o.Nom);
                }
                objets.Add(o);
            }
            if (renommer && N.Version < 3026000) {
                foreach (var r in c.Lire("SELECT name FROM " + schema + ".sqlite_master WHERE type='table'")) {
                    string enfant = (string)r[0];
                    if (MemeNom(enfant,table)) continue;
                    if (c.Lire("PRAGMA " + schema + ".foreign_key_list(" + Identifiant(enfant) + ")")
                        .Any(cle => MemeNom((string)cle[2],table)))
                        Obstacle("La clé étrangère de « " + enfant + " » nécessite SQLite 3.26 pour ce renommage.");
                }
            }
        }

        void Obstacle(string message) {
            if (executer) throw new InvalidOperationException(message);
            avertissements.Add(message);
        }

        // INTEGER PRIMARY KEY DESC peut avoir son propre index et donc ne pas être un alias.
        string Rowid(string nom,List<object[]> infos,out string alias) {
            alias = null;
            var pk = infos.Where(r => (long)r[5] != 0).ToList();
            var liste = c.Lire("PRAGMA " + schema + ".index_list(" + Identifiant(nom) + ")");
            if (pk.Count == 1 && MemeNom((string)pk[0][2],"INTEGER") && !liste.Any(r => (string)r[3] == "pk")) {
                alias = (string)pk[0][1];
                return alias;
            }
            string declaration = (string)c.Lire("SELECT sql FROM " + schema + ".sqlite_master WHERE type='table' AND name=" +
                Texte(nom))[0][0];
            var mots = MotsVue(declaration).ToList();
            if (mots.Skip(mots.FindLastIndex(m => m.Est(")"))+1).Any(m => m.Est("WITHOUT"))) return null;
            string acces = new[]{"rowid","_rowid_","oid"}.FirstOrDefault(n => !infos.Any(r => MemeNom((string)r[1],n)));
            if (acces == null) Obstacle("Impossible de conserver le rowid de « " + table + " ». Ses trois noms sont masqués.");
            return acces;
        }

        void Transferer() {
            d.Etape = 5;
            string aliasAvant, aliasApres;
            string avant = Rowid(table,sources,out aliasAvant);
            string apres = Rowid(provisoire,cibles,out aliasApres);
            var vers = new List<string>();
            var depuis = new List<string>();
            foreach (var paire in d.Colonnes) {
                if (paire.Value == null) continue;
                vers.Add(Identifiant(paire.Key));
                string nom = sources.Any(r => MemeNom((string)r[1],paire.Value)) ? paire.Value : paire.Key;
                depuis.Add("src." + Identifiant(nom));
            }
            if (avant != null && apres != null && (aliasApres == null ||
                !d.Colonnes.Any(p => MemeNom(p.Key,aliasApres) && p.Value != null))) {
                vers.Add(Identifiant(apres));
                depuis.Add("src." + Identifiant(avant));
            }
            if (vers.Count == 0) {
                // INSERT ... DEFAULT VALUES ne sait pas copier plusieurs lignes.
                var premiere = cibles.First(Ordinaire);
                vers.Add(Identifiant((string)premiere[1]));
                depuis.Add("(" + (premiere[4] as string ?? "NULL") + ")");
            }
            // OR ABORT empêche une politique IGNORE ou REPLACE de perdre des lignes.
            string insertion = "INSERT OR ABORT INTO " + Id(provisoire) + " (" + String.Join(", ",vers) +
                ") SELECT " + String.Join(", ",depuis) + " FROM " + Id(table) + " AS src";
            contexte = "Copie de la table « " + table + " »";
            try { Faire(5,insertion); }
            catch (ErreurSql e) {
                if (executer || e.Code != 19) throw;
                avertissements.Add(contexte + ". " + e.Message.Replace(provisoire,table));
            }
            contexte = null;
            if (MotsVue(d.Corps).Any(m => m.Est("AUTOINCREMENT"))) {
                string seq = Id("sqlite_sequence");
                string ancien = "SELECT seq FROM " + seq + " WHERE name=" + Texte(table);
                string condition = " WHERE name=" + Texte(provisoire);
                Faire(5,"INSERT INTO " + seq + "(name,seq) SELECT " + Texte(provisoire) + ",seq FROM " +
                    seq + " WHERE name=" + Texte(table) + " AND NOT EXISTS (SELECT 1 FROM " + seq + condition + ")");
                Faire(5,"UPDATE " + seq + " SET seq=(" + ancien + ")" + condition + " AND seq < (" + ancien + ")");
            }
        }

        void SurObjet(Objet o,int numero,string sql,bool preparer) {
            contexte = (o.Type == "index" ? "Index" : o.Type == "view" ? "Vue" : "Déclencheur") + " « " + o.Nom + " »";
            d.Etape = numero;
            Ajouter(numero,sql);
            try {
                if (preparer == (o.Type == "view")) VerifierReferences(o);
                if (preparer) { using (c.Preparer(sql)) { } }
                else c.ExecuterDefinition(sql);
            } catch (ErreurSql e) {
                if (executer || (e.Code != 1 && e.Code != 19)) throw;
                avertissements.Add(contexte + ". " + e.Message);
            }
            contexte = null;
        }

        void VerifierReferences(Objet o) {
            // SQLite peut relire un nom entre guillemets doubles comme une chaîne
            // après suppression de la colonne. Vérifier les noms disparus avec une
            // citation sans ambiguïté, sans changer le SQL enregistré.
            var retires = sources.Select(r => (string)r[1])
                .Where(n => !cibles.Any(r => MemeNom(n,(string)r[1]))).ToList();
            if (retires.Count == 0) return;
            if (o.Type == "trigger") {
                if (!MemeNom(o.Parent,table)) return;
                int i = o.Mots.FindIndex(3,m => m.Est("UPDATE") || m.Est("DELETE") || m.Est("INSERT"));
                if (i < 0 || !o.Mots[i].Est("UPDATE") || !o.Mots[i+1].Est("OF")) return;
                // Les noms inconnus de UPDATE OF sont ignorés par SQLite.
                foreach (var m in o.Mots.Skip(i+2).TakeWhile(m => !m.Est("ON")))
                    if (retires.Any(n => MemeNom(m.Valeur,n)))
                        throw new ErreurSql(1,"Colonne supprimée de UPDATE OF « " + m.Valeur + " ».",-1);
                return;
            }
            int debut = o.Type == "view" ? o.Mots.First(m => m.Est("AS")).Fin : 0;
            StringBuilder controle = null;
            foreach (var m in o.Mots.AsEnumerable().Reverse()) {
                if (m.Debut < debut || o.Sql[m.Debut] != '"' || !retires.Any(n => MemeNom(m.Valeur,n))) continue;
                if (controle == null) controle = new StringBuilder(o.Sql);
                controle.Remove(m.Debut,m.Fin-m.Debut).Insert(m.Debut,"\u0060" + m.Valeur.Replace("\u0060","\u0060\u0060") + "\u0060");
            }
            if (controle != null) using (c.Preparer(controle.ToString().Substring(debut))) { }
        }

        void RetablirObjets() {
            foreach (var o in objets.Where(x => x.Type == "index")) SurObjet(o,8,o.Creation(),false);
            foreach (var o in objets.Where(x => x.Type == "trigger" && !vues.Any(v => MemeNom(v,x.Parent))))
                SurObjet(o,8,o.Creation(),false);
            foreach (var o in objets.Where(x => x.Type == "view")) SurObjet(o,9,o.Creation(),false);
            foreach (var o in objets.Where(x => x.Type == "trigger" && vues.Any(v => MemeNom(v,x.Parent))))
                SurObjet(o,9,o.Creation(),false);
            // CREATE VIEW et CREATE TRIGGER acceptent des références invalides.
            foreach (var o in objets.Where(x => x.Type == "view"))
                SurObjet(o,9,"SELECT * FROM " + o.Id + " LIMIT 0",true);
            foreach (var o in objets.Where(x => x.Type == "trigger")) VerifierDeclencheur(o);
            if (renommer) {
                if (N.Version < 3025000 && objets.Any(o => o.Type != "index" && o.Cite(table)))
                    Obstacle("Renommage avec vues ou déclencheurs dépendants impossible avant SQLite 3.25.");
                if (N.Version < 3026000 && c.Lire("PRAGMA " + schema + ".foreign_key_list(" + Identifiant(table) + ")")
                    .Any(r => MemeNom((string)r[2],table)))
                    Obstacle("Renommage avec clé autoréférente impossible avant SQLite 3.26.");
                string sql = "ALTER TABLE " + Id(table) + " RENAME TO " + Identifiant(nomFinal);
                try { Faire(9,sql); }
                catch (ErreurSql e) {
                    if (executer || e.Code != 1) throw;
                    avertissements.Add("Renommage de « " + table + " ». " + e.Message);
                }
            }
        }

        void VerifierDeclencheur(Objet o) {
            // EXPLAIN force la compilation du programme sans déclencher d'écriture.
            var evenement = o.Mots.Skip(3).First(m => m.Est("UPDATE") || m.Est("INSERT") || m.Est("DELETE"));
            string parent = (o.Schema == "main" ? "main." : "") + Identifiant(o.Parent);
            string sql;
            if (evenement.Est("INSERT")) sql = "INSERT INTO " + parent + " DEFAULT VALUES";
            else if (evenement.Est("DELETE")) sql = "DELETE FROM " + parent;
            else {
                var champs = c.Lire("PRAGMA " + (o.Schema == "main" ? "main." : "") +
                    "table_info(" + Identifiant(o.Parent) + ")");
                if (champs.Count == 0) return;
                sql = "UPDATE " + parent + " SET " + String.Join(", ",champs.Select(r => Identifiant((string)r[1]) + "=NULL"));
            }
            SurObjet(o,9,"EXPLAIN " + sql,true);
        }

        void VerifierCles() {
            d.Etape = 10;
            string sql = "PRAGMA " + schema + ".foreign_key_check";
            Ajouter(10,sql);
            try {
                foreach (var r in c.Lire(sql))
                    violations.Add(new Hashtable {{"table",r[0]},{"rowid",r[1]},{"parent",r[2]},{"id",r[3]}});
                if (violations.Count > 0) Obstacle("Violation de clé étrangère dans « " + violations[0]["table"] +
                    " » vers « " + violations[0]["parent"] + " ».");
            } catch (ErreurSql e) {
                if (executer || e.Code != 1) throw;
                avertissements.Add("Contrôle des clés étrangères. " + e.Message);
            }
        }
    }
}
}
