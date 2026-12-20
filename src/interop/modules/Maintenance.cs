namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

public sealed partial class Session {
    // Vrai si la connexion de la base ou l'une de ses fenêtres de requête gardait une transaction
    // ouverte à la fin de son dernier travail (état relevé par chaque thread propriétaire).
    internal bool TransactionOuverteMaintenance() {
        lock (verrou) {
            if (transaction) return true;
            foreach (var onglet in requetes.Values)
                if (onglet.TransactionOuverteMaintenance()) return true;
            return false;
        }
    }
}

public sealed partial class Connexion {
    SqAuthCb autoriserAttache;

    // VACUUM et VACUUM INTO ouvrent leur base de travail par « ATTACH … AS vacuum_db » pendant leur
    // exécution, attache que l'autorisateur commun refuse. Le temps de cette seule instruction, la
    // connexion dédiée de la maintenance admet l'attache du fichier attendu et d'aucun autre : chaîne
    // vide (base temporaire) pour VACUUM, fichier de destination pour VACUUM INTO.
    internal void ExecuterAvecAttache(string sql, string fichier, params object[] valeurs) {
        SqAuthCb commun = autoriser;
        autoriserAttache = delegate(IntPtr p, int action, IntPtr a, IntPtr b, IntPtr c, IntPtr d) {
            try {
                if (action == 24) return String.Equals(N.PtrToStr(a), fichier, StringComparison.Ordinal) ? 0 : 1;
                return commun(p, action, a, b, c, d);
            } catch { return 1; }
        };
        Verifier(N.sqlite3_set_authorizer(db, autoriserAttache, IntPtr.Zero), 0);
        try { Parcourir(sql, null, valeurs, 0, delegate { }, delegate { }); }
        finally { N.sqlite3_set_authorizer(db, commun, IntPtr.Zero); }
    }

    // Première ligne d'une instruction à paramètres positionnels, ou null.
    internal object[] PremiereLigne(string sql, params object[] valeurs) {
        object[] resultat = null;
        Parcourir(sql, null, valeurs, 1, delegate { }, delegate(IntPtr st, int n) {
            resultat = new object[n];
            for (int i = 0; i < n; i++) resultat[i] = Colonne(st, i);
        });
        return resultat;
    }

    // incremental_vacuum rend une ligne vide par étape. Les consommer toutes sans les stocker.
    internal void LibererPages(long pages) {
        Parcourir("PRAGMA main.incremental_vacuum(" + pages + ")", null, null, 0, delegate { }, delegate { });
    }
}

// Maintenance de la base (F-168 à F-171, F-070) : contrôles d'intégrité, statistiques et index,
// compactage, point de contrôle WAL. Chaque opération s'exécute sur sa propre connexion, ouverte
// sur un thread à part : l'explorateur et les fenêtres de requête restent libres. La route écrit
// un flux NDJSON : {etape, ecouleMs} au départ puis chaque seconde, enfin le bilan, qui porte
// « messages » comme celui d'une requête : {fin:true, messages:[], operation, dureeMs, arretTardif?, …}
// ou {messages:[], operation, dureeMs, erreur, interrompue, code?, codeEtendu?}.
public static class Maintenance {
    public const int VersionVacuumInto = 3027000;
    // Depuis 3.46, PRAGMA optimize accepte le bit 0x10000 : examiner toutes les tables.
    public const int VersionOptimizeToutes = 3046000;
    public const int MaximumErreurs = 10000;
    // Délai d'attente sur verrou de Connexion (sqlite3_busy_timeout).
    const int AttenteVerrouS = 5;
    // Cache de pages de la connexion dédiée, en Kio (128 Mio au plus).
    const int CacheKio = 131072;

    sealed class Travail {
        readonly object verrou = new object();
        internal readonly ManualResetEvent Demarre = new ManualResetEvent(false);
        Connexion connexion;
        volatile bool annule;
        bool valide;
        internal bool Annule { get { return annule; } }

        internal void Annuler() {
            lock (verrou) {
                annule = true;
                if (connexion != null && !valide) connexion.Interrompre();
            }
        }

        // Point de non-retour : SQLite a validé l'opération. Un arrêt demandé trop tard, par exemple
        // pendant la recopie finale du VACUUM, que SQLite n'interrompt pas, ne doit plus faire échouer
        // les relevés qui suivent ni faire croire que la base est inchangée.
        internal void Valider(Connexion c) {
            lock (verrou) {
                valide = true;
                c.Reprendre();
            }
        }

        // Ouvre la connexion dédiée ; une demande d'arrêt reçue pendant l'ouverture l'interrompt aussitôt.
        internal Connexion Ouvrir(string chemin, bool lectureSeule) {
            if (annule) throw new OperationCanceledException("Opération interrompue.");
            var c = new Connexion(chemin, lectureSeule, false);
            try {
                lock (verrou) {
                    connexion = c;
                    if (annule) c.Interrompre();
                }
                // integrity_check compare chaque ligne à ses index par des recherches dispersées : avec
                // le cache par défaut de SQLite (2 Mio), il relit sans cesse les mêmes pages. SQLite
                // n'occupe ce cache qu'au fur et à mesure et le libère à la fermeture de la connexion.
                c.Lire("PRAGMA main.cache_size = -" + CacheKio);
            } catch {
                c.Dispose();
                throw;
            }
            Demarre.Set();
            return c;
        }
    }

    static readonly ConcurrentDictionary<string, Travail> enCours = new ConcurrentDictionary<string, Travail>();

    public static bool Interrompre(string travail) {
        Travail t;
        if (travail == null || !enCours.TryGetValue(travail, out t)) return false;
        t.Annuler();
        return true;
    }

    // null si VACUUM INTO est disponible, sinon le motif à afficher.
    public static string MotifVacuumInto() {
        if (N.Version >= VersionVacuumInto) return null;
        return "VACUUM INTO demande SQLite 3.27 ou plus récent ; version présente : " + N.VersionTexte +
            ". Pour une copie de la base, utilisez « Sauvegarder la base… ».";
    }

    // Motif de refus du VACUUM si une connexion de cette base dans la page (connexion de l'explorateur
    // ou fenêtre de requête, toutes sessions ouvertes sur le même fichier) garde une transaction ouverte.
    public static string MotifTransaction(IEnumerable<Session> sessions, string chemin) {
        foreach (var s in sessions) {
            if (!String.Equals(s.Chemin, chemin, StringComparison.OrdinalIgnoreCase)) continue;
            if (s.TransactionOuverteMaintenance())
                return "Une transaction est ouverte sur cette base dans un onglet de la page (fenêtre de requête ou connexion de la base). " +
                    "Validez-la (COMMIT) ou annulez-la (ROLLBACK), puis relancez le VACUUM.";
        }
        return null;
    }

    static bool Envoyer(Stream flux, Hashtable paquet) {
        try {
            byte[] octets = Encoding.UTF8.GetBytes(Json.Texte(paquet) + "\n");
            flux.Write(octets, 0, octets.Length);
            flux.Flush();
            return true;
        } catch (Exception) { return false; }
    }

    static Hashtable Etape(string operation, Stopwatch chrono) {
        return new Hashtable { { "etape", operation }, { "ecouleMs", chrono.ElapsedMilliseconds } };
    }

    // Exécute l'opération sur un thread dédié. Le thread de la requête HTTP garde l'écriture du flux :
    // un premier paquet dès l'ouverture de la connexion (ou au bout d'une seconde), puis un par seconde.
    // Une écriture impossible (page fermée, serveur arrêté) interrompt l'opération, comme l'arrêt du serveur.
    static void Diffuser(string travail, Stream flux, CancellationToken arret, string operation,
                         Func<Travail, Hashtable> executer) {
        var chrono = Stopwatch.StartNew();
        var t = new Travail();
        if (!enCours.TryAdd(travail, t)) {
            Envoyer(flux, new Hashtable { { "messages", new object[0] }, { "operation", operation }, { "dureeMs", 0L },
                { "erreur", "Une opération de maintenance porte déjà cet identifiant." }, { "interrompue", false } });
            t.Demarre.Close();
            return;
        }
        Hashtable bilan = null;
        Exception erreur = null;
        try {
            var fil = new Thread(delegate() {
                try { bilan = executer(t); }
                catch (Exception e) { erreur = e; }
                finally { t.Demarre.Set(); }
            });
            fil.IsBackground = true;
            fil.Name = "PS-SQLITE maintenance " + operation;
            using (arret.Register(t.Annuler)) {
                fil.Start();
                t.Demarre.WaitOne(1000);
                bool lien = Envoyer(flux, Etape(operation, chrono));
                while (true) {
                    // Page fermée : arrêter tout de suite, sans attendre le paquet suivant.
                    if (!lien) t.Annuler();
                    if (fil.Join(1000)) break;
                    if (lien) lien = Envoyer(flux, Etape(operation, chrono));
                }
            }
        } finally {
            Travail retire;
            enCours.TryRemove(travail, out retire);
        }
        t.Demarre.Close();
        Hashtable fin;
        if (erreur == null) {
            fin = bilan ?? new Hashtable();
            fin["fin"] = true;
            fin["messages"] = new object[0];
            // Arrêt demandé alors que l'opération était déjà validée : elle est allée à son terme.
            if (t.Annule) fin["arretTardif"] = true;
        } else {
            var sql = erreur as ErreurSql;
            bool interrompue = t.Annule && (erreur is OperationCanceledException ||
                (sql != null && (sql.Code == 9 || sql.Code == 5 || sql.Code == 6)));
            fin = new Hashtable { { "messages", new object[0] },
                { "erreur", interrompue ? MessageInterruption(operation) : Message(erreur, operation) },
                { "interrompue", interrompue } };
            if (sql != null) { fin["code"] = sql.Code; fin["codeEtendu"] = sql.CodeEtendu; }
        }
        fin["operation"] = operation;
        fin["dureeMs"] = chrono.ElapsedMilliseconds;
        Envoyer(flux, fin);
    }

    static string MessageInterruption(string operation) {
        switch (operation) {
            case "quick_check":
            case "integrity_check":
            case "foreign_key_check":
                return "Contrôle interrompu avant la fin : aucun résultat.";
            case "vacuum-into":
                return "VACUUM INTO interrompu : aucun fichier n'a été écrit.";
            case "checkpoint":
                return "Point de contrôle interrompu : la base reste cohérente, les trames non recopiées restent dans le journal WAL.";
        }
        return "Opération interrompue : SQLite a annulé sa transaction, la base est inchangée.";
    }

    static string Message(Exception e, string operation) {
        var s = e as ErreurSql;
        if (s == null) return e.Message;
        switch (s.Code) {
            case 5:
            case 6:
                return (operation == "vacuum" ? "Le VACUUM a besoin d'un accès exclusif à la base. " : "") +
                    "Base occupée (SQLITE_BUSY) : une autre connexion tient un verrou, par exemple une transaction ouverte " +
                    "dans une fenêtre de requête, dans une autre page ou dans un autre programme. SQLite a attendu " + AttenteVerrouS +
                    " secondes avant d'abandonner. Terminez cette transaction, puis relancez.";
            case 8:
                return "Écriture refusée (SQLITE_READONLY) : le fichier de la base ou son dossier n'est pas accessible en écriture.";
            case 13:
                return "Espace disque insuffisant (SQLITE_FULL)." + (operation == "vacuum"
                    ? " Le VACUUM écrit une copie complète de la base, puis un journal, avant de remplacer l'original." : "");
            case 11:
            case 26:
                return "Base abîmée ou illisible (code SQLite " + s.Code + " : " + s.Message + "). Lancez integrity_check pour la diagnostiquer.";
        }
        return s.Message + " (code SQLite " + s.Code + ")";
    }

    // ---- Lectures communes ----

    static object Taille(string fichier) {
        var f = new FileInfo(fichier);
        return f.Exists ? (object)f.Length : null;
    }

    static long Entier(Connexion c, string sql) { return Convert.ToInt64(c.Lire(sql)[0][0]); }

    static string Citer(string nom) { return "\"" + nom.Replace("\"", "\"\"") + "\""; }

    static object[] Ligne(Connexion c, string sql, params object[] valeurs) { return c.PremiereLigne(sql, valeurs); }

    // Nombre de lignes d'une table système (sqlite_stat1, sqlite_stat4), null si elle n'existe pas.
    static object Compter(Connexion c, string table) {
        if (Ligne(c, "SELECT 1 FROM main.sqlite_master WHERE type='table' AND name=?", table) == null) return null;
        return Entier(c, "SELECT count(*) FROM main." + table);
    }

    static string NomAutoVacuum(long mode) { return mode == 1 ? "full" : mode == 2 ? "incremental" : "none"; }

    static object EspaceLibre(string chemin) {
        try { return new DriveInfo(Path.GetPathRoot(Path.GetFullPath(chemin))).AvailableFreeSpace; }
        catch (Exception) { return null; }
    }

    static Hashtable Mesurer(Connexion c, string chemin) {
        return new Hashtable {
            { "taillePage", Entier(c, "PRAGMA main.page_size") },
            { "pages", Entier(c, "PRAGMA main.page_count") },
            { "pagesLibres", Entier(c, "PRAGMA main.freelist_count") },
            { "autoVacuum", NomAutoVacuum(Entier(c, "PRAGMA main.auto_vacuum")) },
            { "octets", Taille(chemin) },
            { "octetsWal", Taille(chemin + "-wal") }
        };
    }

    static string Journal(Connexion c) {
        return Convert.ToString(c.Lire("PRAGMA main.journal_mode")[0][0]).ToLowerInvariant();
    }

    // État affiché par le document : tailles, pages, modes, statistiques, espace disque, disponibilités.
    // Une base illisible garde ses tailles de fichier et un motif : les contrôles restent possibles.
    public static string Etat(string chemin, bool lectureSeule, string motifTransaction) {
        string temporaire = Path.GetTempPath();
        var h = new Hashtable {
            { "chemin", chemin }, { "version", N.VersionTexte }, { "lectureSeule", lectureSeule },
            { "vacuumInto", MotifVacuumInto() == null }, { "motifVacuumInto", MotifVacuumInto() },
            // PowerShell transmet $null sous forme de chaîne vide.
            { "transaction", String.IsNullOrEmpty(motifTransaction) ? null : motifTransaction },
            { "octets", Taille(chemin) }, { "octetsWal", Taille(chemin + "-wal") },
            { "espaceLibre", EspaceLibre(chemin) }, { "dossierTemporaire", temporaire }, { "espaceTemporaire", EspaceLibre(temporaire) }
        };
        try {
            using (var c = new Connexion(chemin, true, false)) {
                foreach (DictionaryEntry m in Mesurer(c, chemin)) h[m.Key] = m.Value;
                h["journal"] = Journal(c);
                h["stat1"] = Compter(c, "sqlite_stat1");
                h["stat4"] = Compter(c, "sqlite_stat4");
                h["tables"] = Entier(c, "SELECT count(*) FROM main.sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite~_%' ESCAPE '~'");
                h["index"] = Entier(c, "SELECT count(*) FROM main.sqlite_master WHERE type='index'");
            }
        } catch (ErreurSql e) {
            if (e.Code == 9) throw;
            h["erreur"] = Message(e, "etat");
            h["code"] = e.Code;
        }
        return Json.Texte(h);
    }

    // ---- Intégrité (F-169) ----

    static readonly Regex entete = new Regex(@"^\*\*\* in database \S+ \*\*\*$");
    static readonly Regex arbre = new Regex(@"^Tree (\d+) page \d+");
    static readonly Regex arbreAncien = new Regex(@"^On (?:tree )?page \d+");
    static readonly Regex dansIndex = new Regex(@"^(?:row \d+ missing from|wrong # of entries in|non-unique entry in) index (.+)$");
    static readonly Regex valeur = new Regex(@"^(\S+) value in (.+)\.([^.]+)$");
    static readonly Regex controle = new Regex(@"^CHECK constraint failed in (.+)$");
    static readonly Regex pages = new Regex(@"^(?:Main freelist|Freelist|Page \d+|\d+(?:st|nd|rd|th) reference to page|Bad ptr map entry|Failed to read ptrmap)\b");

    public static void Integrite(string chemin, string verification, int maximum, string travail, Stream flux, CancellationToken arret) {
        if (verification != "quick_check" && verification != "integrity_check" && verification != "foreign_key_check")
            throw new ArgumentException("Contrôle attendu : quick_check, integrity_check ou foreign_key_check.");
        if (maximum < 1 || maximum > MaximumErreurs) throw new ArgumentException("Nombre maximal d'erreurs hors limites.");
        Diffuser(travail, flux, arret, verification, delegate(Travail t) {
            var problemes = new List<Hashtable>();
            bool tronque = false;
            try {
                using (var c = t.Ouvrir(chemin, true)) {
                    // Garder le même instantané pour le diagnostic, le catalogue et les valeurs des clés.
                    c.Lire("BEGIN");
                    if (verification == "foreign_key_check") tronque = ClesEtrangeres(c, maximum, problemes);
                    else {
                        var messages = new List<string>();
                        foreach (var ligne in c.Lire("PRAGMA main." + verification + "(" + maximum + ")")) {
                            // Depuis 3.4x, plusieurs erreurs arrivent dans une seule ligne, séparées par des sauts de ligne.
                            foreach (string brut in Convert.ToString(ligne[0]).Split('\n')) {
                                string m = brut.TrimEnd('\r');
                                if (m.Length == 0 || entete.IsMatch(m)) continue;
                                messages.Add(m);
                            }
                        }
                        if (messages.Count == 1 && messages[0] == "ok") messages.Clear();
                        if (messages.Count > 0) {
                            Dictionary<long, object[]> racines = Racines(c);
                            foreach (string m in messages) {
                                c.VerifierAnnulation();
                                if (problemes.Count == maximum) break;
                                problemes.Add(Decrire(m, racines));
                            }
                        }
                        // SQLite s'arrête au plus tard après « maximum » erreurs.
                        tronque = problemes.Count >= maximum;
                    }
                }
            } catch (ErreurSql e) {
                // Une base trop abîmée pour être parcourue est un résultat du contrôle, pas un échec de l'outil.
                if (e.Code != 10 && e.Code != 11 && e.Code != 26) throw;
                problemes.Add(new Hashtable { { "message", e.Message + " (code SQLite " + e.Code + ")" }, { "nature", "illisible" } });
            }
            return new Hashtable { { "controle", verification }, { "maximum", maximum }, { "nombre", problemes.Count },
                { "problemes", problemes }, { "tronque", tronque } };
        });
    }

    // Pages racines des tables et des index, pour nommer l'objet d'un message « Tree N page … ».
    // Une base abîmée peut refuser cette lecture : les messages restent alors sans objet.
    static Dictionary<long, object[]> Racines(Connexion c) {
        var racines = new Dictionary<long, object[]>();
        racines[1] = new object[] { "sqlite_master", "table", "sqlite_master" };
        try {
            foreach (var r in c.Lire("SELECT rootpage, name, type, tbl_name FROM main.sqlite_master WHERE rootpage > 0"))
                if (r[0] is long) racines[(long)r[0]] = new object[] { r[1], r[2], r[3] };
        } catch (ErreurSql e) { if (e.Code == 9) throw; }
        return racines;
    }

    static Hashtable Decrire(string message, Dictionary<long, object[]> racines) {
        var h = new Hashtable { { "message", message }, { "nature", "autre" } };
        Match m;
        if ((m = arbre.Match(message)).Success) {
            h["nature"] = "structure";
            object[] objet;
            if (racines.TryGetValue(Int64.Parse(m.Groups[1].Value), out objet)) {
                h["objet"] = objet[0];
                h["type"] = objet[1];
                h["table"] = objet[2];
            }
        } else if (arbreAncien.IsMatch(message)) h["nature"] = "structure";
        else if ((m = dansIndex.Match(message)).Success) {
            h["nature"] = "index";
            h["objet"] = m.Groups[1].Value;
            h["type"] = "index";
            foreach (var objet in racines.Values)
                if ((string)objet[0] == m.Groups[1].Value) { h["table"] = objet[2]; break; }
        } else if ((m = valeur.Match(message)).Success) {
            // « NULL value in t.x » (NOT NULL) ; depuis 3.37, « TEXT value in t.x » (table STRICT).
            h["nature"] = m.Groups[1].Value == "NULL" ? "nul" : "type";
            h["objet"] = m.Groups[2].Value;
            h["type"] = "table";
            h["table"] = m.Groups[2].Value;
            h["colonne"] = m.Groups[3].Value;
        } else if ((m = controle.Match(message)).Success) {
            h["nature"] = "check";
            h["objet"] = m.Groups[1].Value;
            h["type"] = "table";
            h["table"] = m.Groups[1].Value;
        } else if (pages.IsMatch(message)) h["nature"] = "pages";
        return h;
    }

    sealed class CleEtrangere {
        internal readonly List<string> De = new List<string>(), Vers = new List<string>();
    }

    // Lignes orphelines : table, rowid, table parente, contrainte ; complétées des colonnes de la
    // contrainte et des valeurs de la ligne fautive quand elle a un rowid. Vrai si la liste est tronquée.
    // Une clé étrangère incohérente (parent sans clé primaire ni index unique) empêche SQLite de
    // vérifier : elle devient un problème de schéma du rapport.
    static bool ClesEtrangeres(Connexion c, int maximum, List<Hashtable> problemes) {
        bool tronque = false;
        try {
            using (var st = c.Preparer("PRAGMA main.foreign_key_check")) {
                while (st.Avancer()) {
                    if (problemes.Count >= maximum) { tronque = true; break; }
                    problemes.Add(new Hashtable {
                        { "nature", "cle" }, { "table", Convert.ToString(st.LireColonne(0)) }, { "rowid", st.LireColonne(1) },
                        { "parent", Convert.ToString(st.LireColonne(2)) }, { "fkid", Convert.ToInt64(st.LireColonne(3)) }
                    });
                }
            }
        } catch (ErreurSql e) {
            if (e.Code != 1 || e.Message.IndexOf("foreign key mismatch", StringComparison.OrdinalIgnoreCase) < 0) throw;
            problemes.Add(new Hashtable { { "nature", "schema" }, { "message", e.Message } });
            return false;
        }
        var definitions = new Dictionary<string, Dictionary<long, CleEtrangere>>(StringComparer.Ordinal);
        var alias = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var p in problemes) {
            string table = (string)p["table"];
            Dictionary<long, CleEtrangere> cles;
            if (!definitions.TryGetValue(table, out cles)) {
                cles = new Dictionary<long, CleEtrangere>();
                foreach (var r in c.Lire("PRAGMA main.foreign_key_list(" + Citer(table) + ")")) {
                    long id = Convert.ToInt64(r[0]);
                    CleEtrangere cle;
                    if (!cles.TryGetValue(id, out cle)) cles[id] = cle = new CleEtrangere();
                    cle.De.Add(Convert.ToString(r[3]));
                    cle.Vers.Add(r[4] == null ? null : Convert.ToString(r[4]));
                }
                definitions[table] = cles;
            }
            CleEtrangere def;
            if (!cles.TryGetValue((long)p["fkid"], out def)) continue;
            p["colonnes"] = def.De;
            p["references"] = def.Vers;
            if (p["rowid"] == null) continue;
            // Une colonne déclarée peut masquer un ou plusieurs des trois noms du rowid.
            string identifiant;
            if (!alias.TryGetValue(table, out identifiant)) {
                var infos = c.InfosColonnes(Citer(table));
                identifiant = Array.Find(new[] { "_rowid_", "rowid", "oid" }, n =>
                    !infos.Exists(r => String.Equals((string)r[1], n, StringComparison.OrdinalIgnoreCase)));
                alias[table] = identifiant;
            }
            if (identifiant == null) continue;
            var colonnes = new List<string>();
            foreach (string col in def.De) colonnes.Add(Citer(col));
            try {
                p["valeurs"] = Ligne(c, "SELECT " + String.Join(", ", colonnes.ToArray()) + " FROM main." + Citer(table) +
                    " WHERE " + identifiant + " = ?", p["rowid"]);
            } catch (ErreurSql e) { if (e.Code == 9) throw; }
        }
        return tronque;
    }

    // ---- Statistiques et index (F-170, F-070) ----

    static readonly Regex tableVirtuelle = new Regex(@"^\s*CREATE\s+VIRTUAL\s+TABLE\b", RegexOptions.IgnoreCase);

    public static void Statistiques(string chemin, string action, string type, string nom, string travail,
                                    Stream flux, CancellationToken arret) {
        if (action != "analyze" && action != "optimize" && action != "reindex")
            throw new ArgumentException("Action attendue : analyze, optimize ou reindex.");
        // Chaîne vide ou null : toute la base.
        if (String.IsNullOrEmpty(nom)) { nom = null; type = null; }
        if (nom != null && ((type != "table" && type != "index") || action == "optimize"))
            throw new ArgumentException("Objet invalide pour cette action.");
        Diffuser(travail, flux, arret, action, delegate(Travail t) {
            using (var c = t.Ouvrir(chemin, false)) {
                var bilan = new Hashtable { { "action", action } };
                string cible = null;
                if (nom != null) {
                    object[] objet = Ligne(c, "SELECT type, tbl_name, sql FROM main.sqlite_master WHERE name = ? AND type = ?", nom, type);
                    if (objet == null)
                        throw new ArgumentException((type == "index" ? "Index introuvable : " : "Table introuvable : ") + nom);
                    if (objet[2] is string && tableVirtuelle.IsMatch((string)objet[2]))
                        throw new ArgumentException("« " + nom + " » est une table virtuelle : SQLite ne lui associe ni index à reconstruire ni statistiques.");
                    cible = "main." + Citer(nom);
                    bilan["objet"] = nom;
                    bilan["type"] = type;
                    bilan["table"] = objet[1];
                }
                bool statAvant = Compter(c, "sqlite_stat1") != null;
                if (action == "analyze") {
                    c.Lire("ANALYZE " + (cible ?? "main"));
                    t.Valider(c);
                } else if (action == "reindex") {
                    c.Lire(cible == null ? "REINDEX" : "REINDEX " + cible);
                    t.Valider(c);
                    bilan["index"] = nom == null ? Entier(c, "SELECT count(*) FROM main.sqlite_master WHERE type='index'")
                        : type == "index" ? 1L
                        : Convert.ToInt64(Ligne(c, "SELECT count(*) FROM main.sqlite_master WHERE type='index' AND tbl_name = ?", nom)[0]);
                } else {
                    // Avant 3.46, PRAGMA optimize n'examine que les tables dont un index a servi aux requêtes
                    // de la connexion qui l'exécute : rien sur une connexion neuve. Préparer, sans l'exécuter,
                    // une requête d'égalité sur la première colonne de chaque index les signale au planificateur ;
                    // SQLite décide ensuite seul des tables à réanalyser. Depuis 3.46, le masque 0x10002
                    // recommandé pour une connexion neuve examine toutes les tables.
                    int masque = N.Version >= VersionOptimizeToutes ? 0x10002 : 0xfffe;
                    bilan["indexExamines"] = Amorcer(c);
                    var analyses = new List<string>();
                    foreach (var r in c.Lire("PRAGMA main.optimize(" + (masque | 1) + ")")) analyses.Add(Convert.ToString(r[0]));
                    c.Lire("PRAGMA main.optimize(" + masque + ")");
                    t.Valider(c);
                    bilan["analyses"] = analyses;
                }
                object stat1 = Compter(c, "sqlite_stat1"), stat4 = Compter(c, "sqlite_stat4");
                bilan["stat1"] = stat1;
                bilan["stat4"] = stat4;
                bilan["statCreees"] = !statAvant && stat1 != null;
                if (nom != null && action == "analyze") {
                    string colonne = type == "index" ? "idx" : "tbl";
                    if (stat1 != null)
                        bilan["lignesStat1"] = Ligne(c, "SELECT count(*) FROM main.sqlite_stat1 WHERE " + colonne + " = ?", nom)[0];
                    if (stat4 != null)
                        bilan["lignesStat4"] = Ligne(c, "SELECT count(*) FROM main.sqlite_stat4 WHERE " + colonne + " = ?", nom)[0];
                }
                return bilan;
            }
        });
    }

    // Prépare puis finalise « SELECT 1 FROM t WHERE col = ? » pour chaque index, y compris ceux des
    // contraintes UNIQUE et PRIMARY KEY, dont la première colonne est une colonne de la table. Comme
    // dans SQLite, seul un index non unique, ou le préfixe d'un index unique à plusieurs colonnes,
    // rend les statistiques utiles. Les index sur expression et les index partiels ne comptent que si
    // un autre index de leur table est signalé. Retourne le nombre de requêtes préparées.
    static int Amorcer(Connexion c) {
        int n = 0;
        foreach (var ix in c.Lire("SELECT name, tbl_name FROM main.sqlite_master WHERE type='index'")) {
            c.VerifierAnnulation();
            try {
                object[] premiere = Ligne(c, "SELECT name FROM pragma_index_info(?) WHERE seqno = 0", ix[0]);
                if (premiere == null || !(premiere[0] is string)) continue;
                using (c.Preparer("SELECT 1 FROM main." + Citer((string)ix[1]) + " WHERE " + Citer((string)premiere[0]) + " = ?")) { }
                n++;
            } catch (ErreurSql e) { if (e.Code == 9) throw; }
        }
        return n;
    }

    // ---- Compactage (F-168) ----

    public static void Vacuum(string chemin, string autoVacuum, string travail, Stream flux, CancellationToken arret) {
        // Chaîne vide ou null : auto_vacuum inchangé.
        if (String.IsNullOrEmpty(autoVacuum)) autoVacuum = null;
        if (autoVacuum != null && autoVacuum != "none" && autoVacuum != "full" && autoVacuum != "incremental")
            throw new ArgumentException("auto_vacuum attendu : none, full ou incremental.");
        Diffuser(travail, flux, arret, "vacuum", delegate(Travail t) {
            using (var c = t.Ouvrir(chemin, false)) {
                var avant = Mesurer(c, chemin);
                string journal = Journal(c);
                // Le nouveau mode ne s'applique qu'au fichier réécrit par le VACUUM qui suit.
                if (autoVacuum != null) c.Lire("PRAGMA main.auto_vacuum = " + autoVacuum.ToUpperInvariant());
                // La reconstruction s'interrompt ; la recopie finale dans le fichier d'origine, non.
                c.ExecuterAvecAttache("VACUUM main", "");
                t.Valider(c);
                var apres = Mesurer(c, chemin);
                return new Hashtable { { "avant", avant }, { "apres", apres }, { "journal", journal } };
            }
        });
    }

    // Copie compacte dans un fichier temporaire du dossier de destination, renommé à la fin : un
    // échec ou un arrêt ne laisse aucun fichier incomplet. La route a contrôlé la destination.
    public static void VacuumInto(string chemin, string destination, bool remplacer, string travail,
                                  Stream flux, CancellationToken arret) {
        string motif = MotifVacuumInto();
        if (motif != null) throw new NotSupportedException(motif);
        Diffuser(travail, flux, arret, "vacuum-into", delegate(Travail t) {
            // Le nom ne dépend pas du client. Ne nettoyer qu'un fichier réservé par cette opération.
            string temporaire = Path.Combine(Path.GetDirectoryName(destination), "." + Guid.NewGuid().ToString("N") + ".partiel");
            File.Open(temporaire, FileMode.CreateNew, FileAccess.Write).Dispose();
            try {
                Hashtable source;
                using (var c = t.Ouvrir(chemin, false)) {
                    source = Mesurer(c, chemin);
                    c.ExecuterAvecAttache("VACUUM main INTO ?", temporaire, temporaire);
                }
                Hashtable copie;
                using (var k = t.Ouvrir(temporaire, true)) {
                    copie = new Hashtable {
                        { "taillePage", Entier(k, "PRAGMA main.page_size") },
                        { "pages", Entier(k, "PRAGMA main.page_count") },
                        { "pagesLibres", Entier(k, "PRAGMA main.freelist_count") },
                        { "journal", Journal(k) }
                    };
                }
                if (t.Annule) throw new OperationCanceledException("Opération interrompue.");
                foreach (string suffixe in new[] { "-journal", "-wal", "-shm" })
                    if (File.Exists(destination + suffixe))
                        throw new IOException("Un journal ou fichier annexe existe à destination. Choisissez un autre nom de copie.");
                if (File.Exists(destination)) {
                    if (!remplacer) throw new IOException("Le fichier de destination est apparu pendant l'opération.");
                    File.Replace(temporaire, destination, null);
                } else File.Move(temporaire, destination);
                copie["chemin"] = destination;
                copie["octets"] = new FileInfo(destination).Length;
                return new Hashtable { { "source", source }, { "copie", copie }, { "chemin", destination } };
            } finally { Sauvegarde.Nettoyer(temporaire); }
        });
    }

    public static void VacuumIncremental(string chemin, long pages, string travail, Stream flux, CancellationToken arret) {
        if (pages < 0 || pages > Int32.MaxValue) throw new ArgumentException("Nombre de pages hors limites.");
        Diffuser(travail, flux, arret, "vacuum-incremental", delegate(Travail t) {
            using (var c = t.Ouvrir(chemin, false)) {
                var avant = Mesurer(c, chemin);
                if ((string)avant["autoVacuum"] != "incremental")
                    throw new InvalidOperationException("Le vacuum incrémental demande auto_vacuum = INCREMENTAL ; cette base est en " +
                        ((string)avant["autoVacuum"]).ToUpperInvariant() + ". Choisissez INCREMENTAL lors d'un VACUUM pour l'activer.");
                // 0 : toutes les pages libres.
                c.LibererPages(pages);
                t.Valider(c);
                var apres = Mesurer(c, chemin);
                return new Hashtable { { "pagesDemandees", pages }, { "avant", avant }, { "apres", apres }, { "journal", Journal(c) } };
            }
        });
    }

    // ---- Point de contrôle WAL (F-171) ----

    public static void Checkpoint(string chemin, string mode, string travail, Stream flux, CancellationToken arret) {
        if (mode != "PASSIVE" && mode != "FULL" && mode != "RESTART" && mode != "TRUNCATE")
            throw new ArgumentException("Mode attendu : PASSIVE, FULL, RESTART ou TRUNCATE.");
        Diffuser(travail, flux, arret, "checkpoint", delegate(Travail t) {
            using (var c = t.Ouvrir(chemin, false)) {
                string journal = Journal(c);
                if (journal != "wal")
                    throw new InvalidOperationException("La base n'est pas en mode WAL (journal_mode = " + journal + ") : aucun point de contrôle à faire.");
                object walAvant = Taille(chemin + "-wal");
                // Une ligne : bloqué (0 ou 1), trames du journal, trames recopiées dans la base.
                object[] r = c.Lire("PRAGMA main.wal_checkpoint(" + mode + ")")[0];
                t.Valider(c);
                return new Hashtable {
                    { "mode", mode }, { "bloque", r[0] }, { "trames", r[1] }, { "recopiees", r[2] },
                    { "octetsWalAvant", walAvant }, { "octetsWalApres", Taille(chemin + "-wal") },
                    { "octets", Taille(chemin) }, { "taillePage", Entier(c, "PRAGMA main.page_size") }
                };
            }
        });
    }
}
}
