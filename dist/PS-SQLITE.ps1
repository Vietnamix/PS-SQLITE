#requires -Version 5.1
# ==============================================================
#  ____  ____    ____   ___  _     ___ _____ _____
# |  _ \/ ___|  / ___| / _ \| |   |_ _|_   _| ____|
# | |_) \___ \  \___ \| | | | |    | |  | | |  _|
# |  __/ ___) |  ___) | |_| | |___ | |  | | | |___
# |_|   |____/  |____/ \__\_\_____|___| |_| |_____|
#
# ==============================================================
#  Script      : PS-SQLITE (application web locale)
#  Description : Équivalent de SSMS pour la SQLite intégrée à Windows
#  Version     : 0.9.0
#  Date        : 2026-12-20
#  Auteur      : Eric Guiffault (eric@guiffault.com)
#  Société     : CL SASU
# --------------------------------------------------------------
#  Compatibilité : Windows PowerShell 5.1 et PowerShell 7 | FullLanguage requis
#  Moteur        : winsqlite3.dll de Windows ; fonctions réduites avant 3.39 (-APropos)
#  Dépendances   : aucune à installer
#                  embarqués : Preact 10.29.8 (MIT), htm 3.1.1 (Apache-2.0)
# --------------------------------------------------------------
#  NOUVEAUTÉS v0.9.0 :
#    REQ2 : Fenêtre SQL : confirmation avant DELETE ou UPDATE sans WHERE,
#           DROP et VACUUM ; plan d'exécution estimé (Ctrl+L) ; lire la
#           suite d'un résultat plafonné ; brouillons gardés sur le disque.
#    GRIL2 : Grille : tri multi-colonnes et filtres par colonne.
#    OBJ1 : Propriétés des objets et de la base ; recherche dans le schéma.
#    IDX1 : Concepteur d'index et rapport des index redondants.
#    TAB1 : Concepteur de table : création, modification par ALTER ou par
#           reconstruction en 12 étapes, copie de sécurité avant.
#    MAINT1 : Maintenance : intégrité, ANALYZE, REINDEX, VACUUM, VACUUM INTO,
#             checkpoint WAL.
#    SCRIPT1 : Génération des scripts de la base, schéma et données.
#  NOUVEAUTÉS v0.8.0 :
#    EDIT1 : Éditeur SQL : rechercher, remplacer, atteindre une ligne (Ctrl+F,
#            Ctrl+H, Ctrl+G, F3), commenter (Ctrl+K puis C ou U, Ctrl+/),
#            retraits, casse ; mot fautif souligné après une erreur.
#    GRIL1 : Grille de résultats : sélection de cellules, lignes, colonnes ;
#            Ctrl+C, Ctrl+Maj+C avec les en-têtes, menu contextuel.
#    SAUV1 : Sauvegarde en ligne d'une base ouverte (API backup de SQLite),
#            progression, vérification quick_check, compression .zip.
#  NOUVEAUTÉS v0.7.0 :
#    AUTO1 : Autocomplétion dans l'éditeur SQL : tables après FROM ou JOIN,
#            colonnes après « alias. », colonnes des tables de l'instruction,
#            mots-clés et fonctions ; Ctrl+Espace, Entrée ou Tab, Échap.
#    HIST1 : Historique des requêtes exécutées, conservé entre les sessions
#            dans %LOCALAPPDATA%\PS-SQLITE\historique.jsonl (5 000 dernières) ;
#            filtre, réouverture dans une nouvelle requête ; -SansHistorique.
#    BANC1 : Banc de test des lectures sur 16 bases difficiles (outils\banc).
#  NOUVEAUTÉS v0.6.0 :
#    EXPL1 : Explorateur d'objets complet. Tables, vues, tables virtuelles et
#            leurs tables auxiliaires, tables système, index et déclencheurs ;
#            sous chaque table : colonnes (type, NOT NULL, défaut, clé, colonne
#            générée, AUTOINCREMENT), clés étrangères, contraintes UNIQUE et
#            CHECK, index et déclencheurs. Filtre et navigation au clavier.
#    EXPL2 : Menus des index et des déclencheurs : scripts CREATE et DROP,
#            suppression confirmée. Tables système lisibles en SELECT.
#    APROP1 : En-tête du script, aide Get-Help, bannière de console et page
#             « À propos » refaits ; numéro de version unique (Produit.cs).
#  NOUVEAUTÉS v0.5.0 :
#    COMPAT1 : Compatibilité avec les winsqlite3 anciennes de Windows 10.
#              Repli automatique quand une fonction manque à la DLL ; les
#              erreurs d'exécution s'affichent dans l'onglet Messages.
# --------------------------------------------------------------
#  Historique :
#    v0.0.0  2026-12-16  Socle : serveur local, interop winsqlite3, modules (J0)
#    v0.1.0  2026-12-16  Import CSV dans l'interface et en ligne de commande (J1)
#    v0.2.0  2026-12-16  Concepteur de requête et jointures proposées (J2)
#    v0.3.0  2026-12-16  Fenêtre de requête SQL, grille éditable, arrêt propre (L3)
#    v0.4.0  2026-12-17  Onglets, concepteur visuel, éditeur SQL, menus SSMS (L4)
#    v0.5.0  2026-12-18  Compatibilité Windows 10, erreurs visibles (L5)
#    v0.6.0  2026-12-18  Explorateur complet, en-tête et À propos (L6)
#    v0.7.0  2026-12-19  Autocomplétion, historique des requêtes, banc de test (L7)
#    v0.8.0  2026-12-19  Outils de l'éditeur, copie de la grille, sauvegarde (L8)
#    v0.9.0  2026-12-20  Concepteurs de table et d'index, maintenance, scripts (L9)
# --------------------------------------------------------------
#  Fichier produit par build\Assembler.ps1 : modifier les sources dans src\.
#  Aide complète : Get-Help .\PS-SQLITE.ps1 -Full
# ==============================================================

<#
.SYNOPSIS
Équivalent de SSMS pour la SQLite intégrée à Windows, servi en local dans le navigateur.

.DESCRIPTION
PS-SQLITE ouvre, explore, interroge et modifie des bases SQLite avec la bibliothèque
winsqlite3.dll livrée avec Windows, sans rien installer. Le script lance un petit
serveur web local (HttpListener, localhost seulement, lien à usage unique) et ouvre
l'interface dans le navigateur : explorateur d'objets, fenêtres de requête à onglets,
concepteur de jointures, grille éditable, import CSV et scripts des objets.

Sans paramètre, le script démarre l'interface. -APropos, -ImportCsv et -Requete
travaillent en ligne de commande, sans serveur.

.PARAMETER Port
Port TCP local de l'interface. Sans -Port, le premier port libre de 8780 à 8789 ; avec -Port, ce port seul.

.PARAMETER Base
Base SQLite à ouvrir au démarrage. Avec -ImportCsv ou -Requete, base sur laquelle porte la commande.

.PARAMETER LectureSeule
Ouvre toutes les bases en lecture seule : aucune création, modification ni import.

.PARAMETER NoBrowser
N'ouvre pas le navigateur ; le lien à usage unique s'affiche dans la console.

.PARAMETER TailleMaxTeleversement
Taille maximale en octets d'un fichier envoyé depuis le navigateur (64 Mio par défaut).

.PARAMETER DossierTemporaire
Dossier des fichiers temporaires (téléversements, rejets d'import). Par défaut, le dossier temporaire de Windows.

.PARAMETER MesurerDemarrage
Affiche la durée de chaque étape du démarrage.

.PARAMETER ArretInactivite
Minutes sans page de l'application ouverte avant l'arrêt automatique (30 par défaut, 0 pour ne jamais s'arrêter).

.PARAMETER SansHistorique
N'écrit ni l'historique des requêtes exécutées (par défaut %LOCALAPPDATA%\PS-SQLITE\historique.jsonl) ni les brouillons des fenêtres SQL (par défaut %LOCALAPPDATA%\PS-SQLITE\brouillons).

.PARAMETER APropos
Affiche la version de PS-SQLITE, celle de SQLite et les fonctions limitées par la DLL, puis s'arrête.

.PARAMETER FormatAPropos
Texte (par défaut) ou Json, avec -APropos.

.PARAMETER ImportCsv
Fichier CSV à importer dans la table -Table de -Base, sans interface. -ImportCsv '?' affiche l'aide détaillée de l'import.

.PARAMETER Table
Table de destination de l'import CSV.

.PARAMETER Mode
Creer (par défaut) crée la table ; Ajouter insère dans une table existante.

.PARAMETER Separateur
Import : séparateur des champs du CSV, Auto par défaut. Avec -Requete et -ExportCsv : séparateur du CSV produit, point-virgule par défaut.

.PARAMETER Encodage
Encodage du CSV : Auto (par défaut), UTF-8, UTF-16, UTF-16 LE, UTF-16 BE ou Windows-1252.

.PARAMETER SansEntete
La première ligne du CSV est une donnée ; les colonnes sont nommées colonne_1, colonne_2, etc.

.PARAMETER VirguleDecimale
Ancienne forme de -SeparateurDecimal : -VirguleDecimale vaut Virgule, -VirguleDecimale:$false vaut Point.

.PARAMETER SeparateurDecimal
Virgule (par défaut, le point reste accepté) ou Point (seul le point est accepté).

.PARAMETER Conflit
ToutImporter (par défaut) poursuit après un rejet ; Arreter annule tout au premier rejet ; Ignorer et Remplacer appliquent les politiques de SQLite.

.PARAMETER ViderAvant
Supprime les lignes existantes de la table avant l'import.

.PARAMETER DatesFrancaises
Convertit les dates JJ/MM/AAAA en AAAA-MM-JJ.

.PARAMETER ChaineVide
Garde les champs vides comme chaînes vides au lieu de NULL.

.PARAMETER NormaliserNoms
Normalise les noms des colonnes à créer. Par défaut, les noms de l'en-tête sont conservés.

.PARAMETER RetirerAccents
Normalise les noms des colonnes à créer et en retire les accents.

.PARAMETER StrictCsv
Crée une table STRICT (SQLite 3.37 ou plus récent).

.PARAMETER AvecId
Ajoute une colonne id INTEGER PRIMARY KEY à la table créée.

.PARAMETER ColonneCle
Numéro, à partir de 1, de la colonne du CSV qui devient clé primaire ; incompatible avec -AvecId.

.PARAMETER RemplacerTable
Confirme le remplacement d'une table existante du même nom (mode Creer).

.PARAMETER NomsCsv
Noms des colonnes à créer, un par colonne du CSV, en tableau JSON.

.PARAMETER TypesCsv
Types des colonnes à créer (INTEGER, REAL, TEXT, ou ANY pour une table STRICT), un par colonne, en tableau JSON.

.PARAMETER CorrespondanceCsv
Colonne de destination de chaque colonne du CSV, en tableau JSON ; null ignore la colonne.

.PARAMETER FichierRejets
Enregistre les lignes rejetées dans ce nouveau fichier CSV.

.PARAMETER Requete
Fichier .sql du concepteur de requête, exécuté en lecture seule sur -Base : aperçu de 1 000 lignes, ou export complet avec -ExportCsv.

.PARAMETER ExportCsv
Fichier CSV où écrire le résultat complet de -Requete.

.EXAMPLE
.\PS-SQLITE.ps1

Démarre l'interface sur le premier port libre et ouvre le navigateur.

.EXAMPLE
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -LectureSeule

Ouvre ventes.sqlite en lecture seule dès le démarrage.

.EXAMPLE
.\PS-SQLITE.ps1 -APropos

Affiche la version de PS-SQLITE et de la SQLite de Windows.

.EXAMPLE
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -ImportCsv .\clients.csv -Table clients

Importe clients.csv dans une nouvelle table clients, séparateur et encodage détectés.

.EXAMPLE
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -Requete .\ca.sql -ExportCsv .\ca.csv

Exécute la requête enregistrée ca.sql et écrit son résultat dans ca.csv.

.NOTES
PS-SQLITE v0.9.0 du 2026-12-20
Eric Guiffault (eric@guiffault.com), CL SASU
#>
param([ValidateRange(1,65535)][int]$Port=8780,
    [string]$Base,
    [switch]$LectureSeule,
    [switch]$NoBrowser,
    [ValidateRange(1,2147483647)][long]$TailleMaxTeleversement=67108864,
    [string]$DossierTemporaire,
    [switch]$MesurerDemarrage,
    [ValidateRange(0,2147483647)][int]$ArretInactivite=30,
    [switch]$SansHistorique,
    [switch]$APropos,
    $FormatAPropos,
    [string]$ImportCsv,
    $Table,
    $Mode,
    $Separateur,
    $Encodage,
    [switch]$SansEntete,
    [switch]$VirguleDecimale,
    $SeparateurDecimal,
    $Conflit,
    [switch]$ViderAvant,
    [switch]$DatesFrancaises,
    [switch]$ChaineVide,
    [switch]$NormaliserNoms,
    [switch]$RetirerAccents,
    [switch]$StrictCsv,
    [switch]$AvecId,
    $ColonneCle,
    [switch]$RemplacerTable,
    $NomsCsv,
    $TypesCsv,
    $CorrespondanceCsv,
    $FichierRejets,
    [string]$Requete,
    $ExportCsv)
$ErrorActionPreference = "Stop"
if ($ExecutionContext.SessionState.LanguageMode -ne "FullLanguage") { throw "La compilation de PS-SQLITE nécessite le mode FullLanguage." }
$tempsInitialisation = [Diagnostics.Stopwatch]::StartNew()
$source = @'
// La DLL fournie par Windows est recherchée dans le répertoire système.
[assembly: System.Runtime.InteropServices.DefaultDllImportSearchPaths(
    System.Runtime.InteropServices.DllImportSearchPath.System32)]

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Text.RegularExpressions;

public sealed partial class Connexion {
    public static string Capacites(string powershell, bool lectureSeule, string dossier) {
        using (var c = new Connexion(":memory:",false,true)) {
            var cap = new Hashtable {
                {"sqlite",N.VersionAffichee},
                {"version",N.Version},
                {"produitVersion",Produit.Version},
                {"powershell",powershell},{"lectureSeule",lectureSeule},{"dossier",dossier}
            };
            N.PositionErreur(c.db);
            cap["positionErreur"] = N.PositionDisponible;
            foreach (string nom in new[]{"compile_options","function_list","module_list"}) {
                var liste = new SortedSet<string>(StringComparer.Ordinal);
                foreach (var r in c.Lire("PRAGMA "+nom)) liste.Add((string)r[0]);
                cap[nom]=liste;
            }
            return Json.Texte(cap);
        }
    }

    static string Identifiant(string nom) { return "\""+nom.Replace("\"","\"\"")+"\""; }

    // PRAGMA table_xinfo (3.26) avec repli sur table_info, complété d'une colonne « cachée » à 0.
    // Un PRAGMA inconnu d'une ancienne SQLite ne lève pas d'erreur : il ne rend aucune ligne.
    internal List<object[]> InfosColonnes(string id) {
        var infos = N.Version >= 3026000 ? Lire("PRAGMA main.table_xinfo("+id+")") : new List<object[]>();
        if (infos.Count > 0) return infos;
        var resultat = new List<object[]>();
        foreach (var r in Lire("PRAGMA main.table_info("+id+")")) {
            var ligne = new object[7];
            Array.Copy(r,ligne,Math.Min(r.Length,6));
            ligne[6] = 0L;
            resultat.Add(ligne);
        }
        return resultat;
    }

    // PRAGMA table_list (3.37) : schéma, nom, type, ncol, sans rowid, strict ; sinon reconstitué
    // depuis sqlite_master (les tables STRICT n'existent pas avant 3.37).
    internal object[] InfoTable(string table) {
        if (N.Version >= 3037000) return Lire("PRAGMA main.table_list").Find(r => (string)r[1] == table);
        var lignes = Lire("SELECT type,sql FROM main.sqlite_master WHERE type IN ('table','view') AND name='"+
                          table.Replace("'","''")+"'");
        if (lignes.Count == 0) return null;
        string type = (string)lignes[0][0], sql = lignes[0][1] as string ?? "";
        if (type == "table" && Regex.IsMatch(sql,@"^\s*CREATE\s+VIRTUAL\s+TABLE\b",RegexOptions.IgnoreCase))
            type = "virtual";
        else if (type == "table") {
            foreach (var v in Lire("SELECT name FROM main.sqlite_master WHERE type='table' AND sql LIKE 'CREATE VIRTUAL TABLE%'"))
                if (table.StartsWith((string)v[0]+"_",StringComparison.OrdinalIgnoreCase)) { type = "shadow"; break; }
        }
        int fin = sql.LastIndexOf(')');
        bool sansRowid = type == "table" && fin >= 0 &&
            Regex.IsMatch(sql.Substring(fin+1),@"\bWITHOUT\s+ROWID\b",RegexOptions.IgnoreCase);
        return new object[] {"main",table,type,0L,sansRowid ? 1L : 0L,0L};
    }

    public string Schema() {
        var objets = new List<Hashtable>();
        var tables = Lire("SELECT name,type FROM main.sqlite_master WHERE type IN ('table','view') "+
                          "AND name NOT GLOB 'sqlite_*' ORDER BY type,name COLLATE NOCASE");
        foreach (var t in tables) {
            var colonnes = new List<Hashtable>();
            var cles = new List<Hashtable>();
            var objet = new Hashtable {{"nom",t[0]},{"type",t[1]},{"colonnes",colonnes},{"cles",cles},{"nombre",null}};
            objets.Add(objet);
            string id = Identifiant((string)t[0]);
            try {
                foreach (var r in InfosColonnes(id)) {
                    if (r.Length > 6 && (long)r[6] == 1) continue;
                    colonnes.Add(new Hashtable {{"nom",r[1]},{"type",r[2]},{"primaire",r[5]},{"obligatoire",r[3]}});
                }
                foreach (var r in Lire("PRAGMA main.foreign_key_list("+id+")"))
                    cles.Add(new Hashtable {{"id",r[0]},{"ordre",r[1]},{"table",r[2]},{"de",r[3]},{"vers",r[4]}});
                objet["nombre"] = Lire("SELECT count(*) FROM main."+id)[0][0];
            } catch (ErreurSql e) {
                if (e.Code == 9) throw;
                objet["erreur"] = e.Message;
            }
        }
        return Json.Texte(objets);
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public sealed class ErreurSql : Exception {
    public readonly int Code, Position, CodeEtendu;
    public ErreurSql(int code, string message, int position, int etendu = 0) : base(message) {
        CodeEtendu = etendu == 0 ? code : etendu;
        Code = code;
        Position = position;
    }
}

public sealed partial class Connexion : IDisposable {
    IntPtr db;
    readonly object verrou = new object();
    readonly SqProgressCb progression;
    readonly SqAuthCb autoriser;
    volatile bool annule;
    // Résumé de la dernière exécution de la fenêtre SQL, lu par l'historique sur le même thread.
    internal string DernierSql, DerniereErreur;
    internal long LignesLues;
    public readonly bool LectureSeule;

    public Connexion(string chemin, bool lectureSeule, bool creer) {
        if (String.IsNullOrWhiteSpace(chemin) || chemin.Contains("\0") || (creer && lectureSeule))
            throw new ArgumentException("Chemin ou mode invalide.");
        IntPtr z = N.Utf8(chemin);
        try {
            // SQLITE_OPEN_URI, READONLY ou READWRITE, éventuellement CREATE.
            Verifier(N.sqlite3_open_v2(z, out db, 64 | (lectureSeule ? 1 : 2) | (creer ? 4 : 0), IntPtr.Zero),0);
            LectureSeule = N.sqlite3_db_readonly(db,IntPtr.Zero) == 1;
            Verifier(N.sqlite3_busy_timeout(db,5000),0);
            N.sqlite3_limit(db,0,16*1024*1024);
            progression = delegate { return annule ? 1 : 0; };
            N.sqlite3_progress_handler(db,1000,progression,IntPtr.Zero);
            // Interdire ATTACH (y compris VACUUM INTO) et les changements de protection.
            autoriser = delegate(IntPtr p, int action, IntPtr a, IntPtr b, IntPtr c, IntPtr d) {
                try {
                    if (action == 24 || action == 25) return 1;
                    if (action == 19 && b != IntPtr.Zero) {
                        string nom = N.PtrToStr(a).ToLowerInvariant();
                        if (nom == "writable_schema" || nom == "trusted_schema" || nom == "query_only"
                            || nom == "temp_store_directory" || nom == "data_store_directory") return 1;
                    }
                    return 0;
                } catch { return 1; } // Aucune exception ne doit franchir le rappel natif.
            };
            Lire("PRAGMA foreign_keys=ON; PRAGMA trusted_schema=OFF;" +
                (LectureSeule ? "PRAGMA query_only=ON;" : "") + "SELECT count(*) FROM main.sqlite_master;");
            Verifier(N.sqlite3_set_authorizer(db,autoriser,IntPtr.Zero),0);
        } catch { Dispose(); throw; }
        finally { N.Free(z); }
    }

    public void Dispose() {
        lock (verrou) {
            // Sous close_v2, une instruction encore ouverte laisserait la connexion et son verrou en place.
            FermerCurseur("fermeture");
            if (db != IntPtr.Zero) N.sqlite3_close_v2(db);
            db = IntPtr.Zero;
            GC.KeepAlive(autoriser);
            GC.KeepAlive(progression);
        }
    }

    internal bool TransactionOuverte { get { return N.sqlite3_get_autocommit(db) == 0; } }

    internal void ControlerWal() {
        Reprendre();
        // Seul un arrêt forcé (Ctrl+C) peut encore avoir une transaction.
        if (TransactionOuverte) AnnulerTransaction();
        var bilan = Lire("PRAGMA wal_checkpoint(TRUNCATE)");
        if (bilan.Count != 1 || Convert.ToInt32(bilan[0][0]) != 0)
            throw new InvalidOperationException("Journal WAL encore utilisé par une autre connexion.");
    }

    internal void Reprendre() { annule = false; }
    public void Interrompre() {
        lock (verrou) {
            annule = true;
            if (db != IntPtr.Zero) N.sqlite3_interrupt(db);
        }
    }

    void Verifier(int rc, int debut) {
        if (rc == 0) return;
        int pos = -1;
        string message = db == IntPtr.Zero ? "Ouverture impossible." : N.PtrToStr(N.sqlite3_errmsg(db));
        if (db != IntPtr.Zero) pos = N.PositionErreur(db);
        if (rc == 9) message = "Requête interrompue.";
        int etendu = db == IntPtr.Zero ? rc : N.sqlite3_extended_errcode(db);
        throw new ErreurSql(rc,message,pos < 0 ? -1 : debut + pos,etendu);
    }

    static readonly IntPtr transient = new IntPtr(-1);
    static int Lier(IntPtr st, int i, object v) {
        if (v == null || v is DBNull) return N.sqlite3_bind_null(st,i);
        if (v is byte[]) {
            byte[] buf = (byte[])v;
            return N.sqlite3_bind_blob(st,i,buf.Length == 0 ? new byte[1] : buf,buf.Length,transient);
        }
        if (v is string) {
            byte[] buf = Encoding.UTF8.GetBytes((string)v + "\0");
            return N.sqlite3_bind_text(st,i,buf,buf.Length-1,transient);
        }
        if (v is double || v is decimal || v is float) return N.sqlite3_bind_double(st,i,Convert.ToDouble(v));
        if (v is long || v is int || v is short || v is byte || v is bool)
            return N.sqlite3_bind_int64(st,i,Convert.ToInt64(v));
        throw new ArgumentException("Type de paramètre non pris en charge.");
    }

    static object Colonne(IntPtr st,int i) {
        switch (N.sqlite3_column_type(st,i)) {
            case 1: return N.sqlite3_column_int64(st,i);
            case 2: return N.sqlite3_column_double(st,i);
            case 3: return N.Str(N.sqlite3_column_text(st,i),N.sqlite3_column_bytes(st,i));
            case 4:
                IntPtr p = N.sqlite3_column_blob(st,i);
                byte[] b = new byte[N.sqlite3_column_bytes(st,i)];
                if (b.Length > 0) Marshal.Copy(p,b,0,b.Length);
                return b;
            default: return null;
        }
    }

    // Le curseur et les pointeurs ne quittent jamais le thread propriétaire.
    // Au plafond, garder(instruction, dernière du lot) peut prendre l'instruction en charge au lieu de la
    // finaliser : la fenêtre SQL garde ainsi le curseur de son dernier jeu (F-101).
    void Parcourir(string sql, IDictionary noms, object[] valeurs, int plafond,
                   Action<IntPtr,int> debutJeu, Action<IntPtr,int> ligne,
                   Action<int> avant = null, Action<int> apres = null, Func<IntPtr,bool,bool> garder = null) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        // Toute nouvelle exécution sur la connexion ferme d'abord le curseur gardé.
        FermerCurseur("execution");
        IntPtr z = N.Utf8(sql);
        try {
            IntPtr cur = z;
            int k = 0;
            while (Marshal.ReadByte(cur) != 0) {
                IntPtr st, suite;
                int debut = (int)(cur.ToInt64()-z.ToInt64());
                if (avant != null) avant(debut);
                VerifierAnnulation();
                Verifier(N.sqlite3_prepare_v2(db,cur,-1,out st,out suite),debut);
                cur = suite;
                if (st == IntPtr.Zero) continue;
                try {
                    int n = N.sqlite3_bind_parameter_count(st);
                    for (int i=1;i<=n;i++) {
                        string nom = N.PtrToStr(N.sqlite3_bind_parameter_name(st,i));
                        object v;
                        if (nom != null && nom[0] != '?') {
                            if (noms == null || !noms.Contains(nom)) throw new ArgumentException("Paramètre manquant : "+nom);
                            v = noms[nom];
                        } else {
                            if (valeurs == null || k >= valeurs.Length) throw new ArgumentException("Paramètre positionnel manquant.");
                            v = valeurs[k++];
                        }
                        Verifier(Lier(st,i,v),debut);
                    }
                    int colonnes = N.sqlite3_column_count(st);
                    debutJeu(st,colonnes);
                    bool termine = false;
                    for (long j=0;plafond == 0 || j<plafond;j++) {
                        VerifierAnnulation();
                        int rc = N.sqlite3_step(st);
                        if (rc == 101) { termine = true; break; }
                        if (rc != 100) Verifier(rc,debut);
                        ligne(st,colonnes);
                    }
                    // Une instruction confiée à garder ne doit plus être finalisée ici.
                    if (!termine && garder != null && garder(st,FinDeLot(cur))) st = IntPtr.Zero;
                } catch {
                    N.sqlite3_finalize(st);
                    throw;
                }
                // RETURNING peut encore signaler une erreur à la clôture au plafond.
                if (st != IntPtr.Zero) Verifier(N.sqlite3_finalize(st),debut);
                if (apres != null) apres((int)(cur.ToInt64()-z.ToInt64()));
            }
        } finally { N.Free(z); }
    }

    public List<object[]> Lire(string sql) {
        var lignes = new List<object[]>();
        Parcourir(sql,null,null,Int32.MaxValue,
            delegate { lignes.Clear(); },
            delegate(IntPtr st,int n) {
                object[] r = new object[n];
                for (int i=0;i<n;i++) r[i]=Colonne(st,i);
                lignes.Add(r);
            });
        return lignes;
    }

    public string Executer(string sql, IDictionary noms, object[] valeurs, int plafond) {
        if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
        var chrono = Stopwatch.StartNew();
        var b = new StringBuilder("{\"jeux\":[");
        EcrireJeux(b,sql,noms,valeurs,plafond,null,null);
        b.Append("],\"modifications\":").Append(N.sqlite3_changes(db)).Append(",\"dernierId\":");
        Json.Ajouter(b,N.sqlite3_last_insert_rowid(db));
        return b.Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }

    void EcrireJeux(StringBuilder b, string sql, IDictionary noms, object[] valeurs, int plafond,
                    Action<int> avant, Action<int> apres) {
        int nombre = -1, jeux = 0;
        Parcourir(sql,noms,valeurs,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
                if (jeux++ > 0) b.Append(',');
                nombre = 0;
                b.Append("{\"colonnes\":[");
                for (int i=0;i<n;i++) {
                    if (i>0) b.Append(',');
                    Json.Ajouter(b,N.PtrToStr(N.sqlite3_column_name(st,i)));
                }
                b.Append("],\"lignes\":[");
            },
            delegate(IntPtr st,int n) {
                if (nombre++ > 0) b.Append(',');
                b.Append('[');
                for (int i=0;i<n;i++) {
                    if (i>0) b.Append(',');
                    Json.Ajouter(b,Colonne(st,i));
                    if (b.Length > 32*1024*1024) throw new ArgumentException("Résultat trop volumineux. Réduisez le plafond.");
                }
                b.Append(']');
            },avant,delegate(int fin) {
                if (nombre >= 0) {
                    LignesLues += nombre;
                    b.Append("],\"nombre\":").Append(nombre).Append(",\"plafondAtteint\":")
                        .Append(nombre == plafond ? "true}" : "false}");
                    nombre = -1;
                }
                if (apres != null) apres(fin);
            });
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

public sealed partial class Session {
    public string SchemaComplements() { return Planifier(c => c.SchemaComplements()).GetAwaiter().GetResult(); }
    public string DetailObjet(string nom) { return Planifier(c => c.DetailObjet(nom)).GetAwaiter().GetResult(); }
}

// Explorateur d'objets : catégories absentes de /api/schema et détail chargé à l'ouverture d'un nœud.
// Seulement sqlite_master et des PRAGMA disponibles bien avant la 3.23 (voir docs\COMPATIBILITE.md).
public sealed partial class Connexion {
    static readonly string[] TablesSysteme = {"sqlite_sequence","sqlite_stat1","sqlite_stat2","sqlite_stat3","sqlite_stat4"};
    static readonly string[] SuffixesAuxiliaires =
        {"data","idx","content","docsize","config","segments","segdir","stat","node","rowid","parent"};

    // Remplace littéraux, identifiants cités et commentaires par des espaces de même longueur :
    // les mots-clés se cherchent alors sans faux positifs et les positions restent valables.
    internal static string Neutraliser(string sql) {
        var b = new StringBuilder(sql);
        int i = 0;
        while (i < sql.Length) {
            char c = sql[i];
            int fin = -1;
            if (c == '\'' || c == '"' || c == '\x60') {
                int j = i + 1;
                while (j < sql.Length) {
                    if (sql[j] == c) {
                        if (j + 1 < sql.Length && sql[j+1] == c) { j += 2; continue; }
                        break;
                    }
                    j++;
                }
                fin = Math.Min(j, sql.Length - 1);
            } else if (c == '[') {
                int j = sql.IndexOf(']', i + 1);
                fin = j < 0 ? sql.Length - 1 : j;
            } else if (c == '-' && i + 1 < sql.Length && sql[i+1] == '-') {
                int j = sql.IndexOf('\n', i);
                fin = j < 0 ? sql.Length - 1 : j - 1;
            } else if (c == '/' && i + 1 < sql.Length && sql[i+1] == '*') {
                int j = sql.IndexOf("*/", i + 2, StringComparison.Ordinal);
                fin = j < 0 ? sql.Length - 1 : j + 1;
            }
            if (fin < 0) { i++; continue; }
            for (int k = i; k <= fin; k++) if (b[k] != '\n' && b[k] != '\r') b[k] = ' ';
            i = fin + 1;
        }
        return b.ToString();
    }

    static bool Virtuelle(object sql) {
        return sql is string && Regex.IsMatch(Neutraliser((string)sql), @"^\s*CREATE\s+VIRTUAL\s+TABLE\b", RegexOptions.IgnoreCase);
    }

    static string Litteral(string texte) { return "'" + texte.Replace("'", "''") + "'"; }

    static string SansCitation(string nom) {
        if (nom.Length >= 2) {
            char a = nom[0], z = nom[nom.Length - 1];
            if ((a == '"' && z == '"') || (a == '\x60' && z == '\x60'))
                return nom.Substring(1, nom.Length - 2).Replace(new string(a, 2), new string(a, 1));
            if (a == '[' && z == ']') return nom.Substring(1, nom.Length - 2);
        }
        return nom;
    }

    object Compter(string nom) {
        try { return Lire("SELECT count(*) FROM main." + Identifiant(nom))[0][0]; }
        catch (ErreurSql e) { if (e.Code == 9) throw; return null; }
    }

    static Hashtable Declencheur(object[] r) {
        string sql = Neutraliser(r[3] as string ?? "");
        var debut = Regex.Match(sql, @"\bTRIGGER\b", RegexOptions.IgnoreCase);
        string suite = debut.Success ? sql.Substring(debut.Index + debut.Length) : sql;
        var evenement = Regex.Match(suite, @"\b(DELETE|INSERT|UPDATE)\b", RegexOptions.IgnoreCase);
        var moment = Regex.Match(evenement.Success ? suite.Substring(0, evenement.Index) : suite,
                                 @"\b(BEFORE|AFTER|INSTEAD\s+OF)\b", RegexOptions.IgnoreCase);
        return new Hashtable {
            {"nom", r[1]}, {"table", r[2]},
            {"moment", moment.Success ? Regex.Replace(moment.Value.ToUpperInvariant(), @"\s+", " ") : "BEFORE"},
            {"evenement", evenement.Success ? evenement.Value.ToUpperInvariant() : null}
        };
    }

    public string SchemaComplements() {
        var objets = Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_master ORDER BY name COLLATE NOCASE");
        var systeme = new List<Hashtable> { new Hashtable {{"nom","sqlite_master"},{"nombre",null}} };
        foreach (var r in objets)
            if ((string)r[0] == "table" && Array.IndexOf(TablesSysteme, ((string)r[1]).ToLowerInvariant()) >= 0)
                systeme.Add(new Hashtable {{"nom", r[1]}, {"nombre", Compter((string)r[1])}});
        var tables = objets.Where(r => (string)r[0] == "table").Select(r => (string)r[1]).ToList();
        var virtuelles = new List<Hashtable>();
        foreach (var r in objets.Where(r => (string)r[0] == "table" && Virtuelle(r[3]))) {
            string nom = (string)r[1];
            var module = Regex.Match(Neutraliser((string)r[3]), @"\bUSING\s+([A-Za-z_][A-Za-z0-9_]*)", RegexOptions.IgnoreCase);
            var auxiliaires = tables.Where(t => t.Length > nom.Length + 1 &&
                t.StartsWith(nom + "_", StringComparison.OrdinalIgnoreCase) &&
                Array.IndexOf(SuffixesAuxiliaires, t.Substring(nom.Length + 1).ToLowerInvariant()) >= 0).ToList();
            virtuelles.Add(new Hashtable {
                {"nom", nom}, {"module", module.Success ? module.Groups[1].Value.ToLowerInvariant() : null},
                {"auxiliaires", auxiliaires}
            });
        }
        // Les index automatiques (sql NULL) apparaissent sous leur table, pas dans le dossier Index.
        var index = objets.Where(r => (string)r[0] == "index" && r[3] is string).Select(r => new Hashtable {
            {"nom", r[1]}, {"table", r[2]},
            {"unique", Regex.IsMatch(Neutraliser((string)r[3]), @"^\s*CREATE\s+UNIQUE\b", RegexOptions.IgnoreCase)},
            {"partiel", Regex.IsMatch(Neutraliser((string)r[3]), @"\bWHERE\b", RegexOptions.IgnoreCase)}
        }).ToList();
        var declencheurs = objets.Where(r => (string)r[0] == "trigger").Select(r => Declencheur(r)).ToList();
        return Json.Texte(new Hashtable {
            {"systeme", systeme}, {"virtuelles", virtuelles}, {"index", index}, {"declencheurs", declencheurs}
        });
    }

    // Contraintes CHECK lues dans le CREATE TABLE : analyse lexicale, ni exécution ni vérification.
    static List<Hashtable> Verifications(string sql) {
        var resultat = new List<Hashtable>();
        string neutre = Neutraliser(sql);
        foreach (Match m in Regex.Matches(neutre, @"\bCHECK\s*\(", RegexOptions.IgnoreCase)) {
            int debut = m.Index + m.Length, profondeur = 1, i = debut;
            while (i < neutre.Length && profondeur > 0) {
                if (neutre[i] == '(') profondeur++;
                else if (neutre[i] == ')') profondeur--;
                i++;
            }
            if (profondeur != 0) continue;
            string expression = sql.Substring(debut, i - 1 - debut).Trim();
            var nom = Regex.Match(sql.Substring(0, m.Index),
                @"\bCONSTRAINT\s+(""(?:[^""]|"""")*""|\[[^\]]*\]|\x60[^\x60]*\x60|[^\s,()]+)\s*$", RegexOptions.IgnoreCase);
            resultat.Add(new Hashtable {
                {"type", "CHECK"}, {"nom", nom.Success ? SansCitation(nom.Groups[1].Value) : null},
                {"definition", "CHECK (" + expression + ")"}
            });
        }
        return resultat;
    }

    public string DetailObjet(string nom) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0")) throw new ArgumentException("Nom d'objet attendu.");
        var lignes = Lire("SELECT type,sql FROM main.sqlite_master WHERE type IN ('table','view') AND name=" + Litteral(nom));
        if (lignes.Count == 0) throw new ArgumentException("Objet introuvable. Actualisez le schéma.");
        string type = (string)lignes[0][0], sql = lignes[0][1] as string ?? "";
        bool table = type == "table";
        string id = Identifiant(nom);

        var colonnes = new List<Hashtable>();
        var primaire = new SortedDictionary<long,string>();
        foreach (var r in InfosColonnes(id)) {
            long cache = r[6] is long ? (long)r[6] : 0L;
            if (cache == 1) continue;
            long rang = r[5] is long ? (long)r[5] : 0L;
            if (rang > 0) primaire[rang] = (string)r[1];
            colonnes.Add(new Hashtable {
                {"nom", r[1]}, {"type", r[2]}, {"nonNul", r[3] is long && (long)r[3] != 0}, {"defaut", r[4]},
                {"primaire", rang}, {"generee", cache == 2 ? "VIRTUAL" : cache == 3 ? "STORED" : null},
                {"autoincrement", false}
            });
        }
        // AUTOINCREMENT n'existe que sur une INTEGER PRIMARY KEY seule.
        if (table && primaire.Count == 1 && Regex.IsMatch(Neutraliser(sql), @"\bAUTOINCREMENT\b", RegexOptions.IgnoreCase))
            foreach (var c in colonnes) if ((long)c["primaire"] == 1) c["autoincrement"] = true;

        var etrangeres = new List<Hashtable>();
        var index = new List<Hashtable>();
        var contraintes = new List<Hashtable>();
        if (table) {
            foreach (var g in Lire("PRAGMA main.foreign_key_list(" + id + ")").GroupBy(r => (long)r[0]).OrderBy(g => g.Key)) {
                var l = g.OrderBy(r => (long)r[1]).ToList();
                etrangeres.Add(new Hashtable {
                    {"table", l[0][2]}, {"de", l.Select(r => r[3]).ToList()}, {"vers", l.Select(r => r[4]).ToList()},
                    {"surMaj", l[0][5]}, {"surSuppr", l[0][6]}
                });
            }
            var sqlIndex = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            foreach (var r in Lire("SELECT name,sql FROM main.sqlite_master WHERE type='index' AND tbl_name=" +
                                   Litteral(nom) + " COLLATE NOCASE"))
                sqlIndex[(string)r[0]] = r[1] as string;
            foreach (var r in Lire("PRAGMA main.index_list(" + id + ")")) {
                string nomIndex = (string)r[1];
                string origine = r.Length > 3 ? r[3] as string : null;
                var cols = new List<string>();
                foreach (var x in Lire("PRAGMA main.index_xinfo(" + Identifiant(nomIndex) + ")")) {
                    if (!(x[5] is long) || (long)x[5] == 0) continue;
                    string c = x[2] as string ?? "(expression)";
                    if (x[3] is long && (long)x[3] != 0) c += " DESC";
                    if (x[4] is string && !String.Equals((string)x[4], "BINARY", StringComparison.OrdinalIgnoreCase)) c += " COLLATE " + x[4];
                    cols.Add(c);
                }
                string definition;
                sqlIndex.TryGetValue(nomIndex, out definition);
                index.Add(new Hashtable {
                    {"nom", nomIndex}, {"table", nom}, {"unique", r[2] is long && (long)r[2] != 0}, {"origine", origine},
                    {"partiel", r.Length > 4 && r[4] is long && (long)r[4] != 0}, {"colonnes", cols},
                    {"automatique", definition == null}
                });
                if (origine == "u")
                    contraintes.Add(new Hashtable {{"type","UNIQUE"},{"nom",null},{"definition","UNIQUE (" + String.Join(", ", cols) + ")"}});
            }
            contraintes.AddRange(Verifications(sql));
        }
        var declencheurs = Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_master WHERE type='trigger' AND tbl_name=" +
                                Litteral(nom) + " COLLATE NOCASE ORDER BY name COLLATE NOCASE").Select(r => Declencheur(r)).ToList();
        return Json.Texte(new Hashtable {
            {"nom", nom}, {"type", type}, {"colonnes", colonnes},
            {"cles", new Hashtable {{"primaire", primaire.Values.ToList()}, {"etrangeres", etrangeres}}},
            {"contraintes", contraintes}, {"index", index}, {"declencheurs", declencheurs}
        });
    }
}
}

namespace PsSqlite {
using System;

public sealed partial class Connexion {
    public Instruction Preparer(string sql) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0"))
            throw new ArgumentException("SQL vide ou invalide.");
        IntPtr z = N.Utf8(sql);
        IntPtr st = IntPtr.Zero;
        try {
            IntPtr suite;
            Verifier(N.sqlite3_prepare_v2(db,z,-1,out st,out suite),0);
            if (st == IntPtr.Zero || !String.IsNullOrWhiteSpace(N.PtrToStr(suite)))
                throw new ArgumentException("Une seule instruction SQL est attendue.");
            var instruction = new Instruction(this,st);
            st = IntPtr.Zero;
            return instruction;
        } finally {
            if (st != IntPtr.Zero) N.sqlite3_finalize(st);
            N.Free(z);
        }
    }

    public void VerifierAnnulation() {
        if (annule) throw new ErreurSql(9,"Requête interrompue.",-1);
    }

    public void AnnulerTransaction() {
        lock (verrou) {
            if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
            if (N.sqlite3_get_autocommit(db) != 0) return;
            bool etaitAnnule = annule;
            try {
                annule = false;
                Lire("ROLLBACK");
            } finally { annule = etaitAnnule; }
        }
    }

    public sealed class Instruction : IDisposable {
        readonly Connexion connexion;
        IntPtr st;
        bool ligne, terminee;

        internal Instruction(Connexion connexion, IntPtr st) {
            this.connexion = connexion;
            this.st = st;
        }

        void VerifierOuverte() {
            if (st == IntPtr.Zero || connexion.db == IntPtr.Zero)
                throw new ObjectDisposedException("Instruction");
        }

        public void Lier(int indice, object valeur) {
            VerifierOuverte();
            connexion.Verifier(Connexion.Lier(st,indice,valeur),0);
        }

        public bool Avancer() {
            VerifierOuverte();
            if (terminee) throw new InvalidOperationException("Réinitialisez l’instruction.");
            connexion.VerifierAnnulation();
            int rc = N.sqlite3_step(st);
            ligne = rc == 100;
            terminee = !ligne;
            if (rc != 101 && !ligne) connexion.Verifier(rc,0);
            return ligne;
        }

        public object LireColonne(int indice) {
            VerifierOuverte();
            if (!ligne) throw new InvalidOperationException("Aucune ligne courante.");
            if (indice < 0 || indice >= N.sqlite3_column_count(st))
                throw new ArgumentOutOfRangeException("indice");
            return Colonne(st,indice);
        }

        public void Reinitialiser() {
            VerifierOuverte();
            int reset = N.sqlite3_reset(st);
            int clear = N.sqlite3_clear_bindings(st);
            ligne = terminee = false;
            connexion.Verifier(reset != 0 ? reset : clear,0);
        }

        public void Dispose() {
            if (st == IntPtr.Zero) return;
            N.sqlite3_finalize(st);
            st = IntPtr.Zero;
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Globalization;
using System.Text;

// Un seul écrivain pour les métadonnées et les lignes, sans dépendance au moteur PowerShell.
public static class Json {
    public static string Texte(object valeur) {
        var b = new StringBuilder();
        Ajouter(b, valeur);
        return b.ToString();
    }

    static void Chaine(StringBuilder b, string s) {
        b.Append('"');
        foreach (char c in s) {
            if (c == '"' || c == '\\') b.Append('\\').Append(c);
            else if (c < 32 || Char.IsSurrogate(c)) b.Append("\\u").Append(((int)c).ToString("x4"));
            else b.Append(c);
        }
        b.Append('"');
    }

    internal static void Ajouter(StringBuilder b, object v) {
        if (v == null || v is DBNull) b.Append("null");
        else if (v is string) Chaine(b, (string)v);
        else if (v is bool) b.Append((bool)v ? "true" : "false");
        else if (v is byte[]) b.Append("{\"base64\":\"").Append(Convert.ToBase64String((byte[])v)).Append("\"}");
        else if (v is double) {
            double d = (double)v;
            string s = d.ToString("R", CultureInfo.InvariantCulture);
            if (Double.IsInfinity(d) || Double.IsNaN(d)) Chaine(b,s);
            else b.Append(s);
        } else if (v is long && ((long)v > 9007199254740991L || (long)v < -9007199254740991L)) {
            Chaine(b, ((long)v).ToString(CultureInfo.InvariantCulture));
        } else if (v is IDictionary) {
            b.Append('{');
            bool premier = true;
            foreach (DictionaryEntry p in (IDictionary)v) {
                if (!premier) b.Append(',');
                premier = false;
                Chaine(b, (string)p.Key);
                Ajouter(b.Append(':'), p.Value);
            }
            b.Append('}');
        } else if (v is IEnumerable) {
            b.Append('[');
            bool premier = true;
            foreach (object item in (IEnumerable)v) {
                if (!premier) b.Append(',');
                premier = false;
                Ajouter(b,item);
            }
            b.Append(']');
        } else if (v is int || v is long || v is decimal) b.Append(Convert.ToString(v,CultureInfo.InvariantCulture));
        else throw new ArgumentException("Type JSON inattendu : " + v.GetType());
    }
}
}

// Adapté de la sonde du projet. Les chaînes natives sont en UTF-8.
namespace PsSqlite {
using System;
using System.Text;
using System.Runtime.InteropServices;
[UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int SqProgressCb(IntPtr arg);
[UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int SqAuthCb(IntPtr arg, int action, IntPtr a, IntPtr b, IntPtr c, IntPtr d);
internal static class N {
    const string L = "winsqlite3.dll";
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_libversion();
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_libversion_number();
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_open_v2(IntPtr filename, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_close_v2(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_prepare_v2(IntPtr db, IntPtr sql, int nByte, out IntPtr stmt, out IntPtr tail);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_step(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_reset(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_clear_bindings(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_column_count(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_name(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_text(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_column_type(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_decltype(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_errmsg(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_error_offset(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_limit(IntPtr db, int id, int val);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern void sqlite3_progress_handler(IntPtr db, int n, SqProgressCb cb, IntPtr arg);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern void sqlite3_interrupt(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_set_authorizer(IntPtr db, SqAuthCb cb, IntPtr arg);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_busy_timeout(IntPtr db,int ms);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_db_readonly(IntPtr db,IntPtr name);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_parameter_count(IntPtr st);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_bind_parameter_name(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_null(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_double(IntPtr st,int i,double d);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_int64(IntPtr st,int i,long n);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_text(IntPtr st,int i,byte[] buf,int n,IntPtr libre);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_blob(IntPtr st,int i,byte[] buf,int n,IntPtr libre);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_column_int64(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern double sqlite3_column_double(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_blob(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_column_bytes(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_get_autocommit(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_changes(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_last_insert_rowid(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_complete(IntPtr sql);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_extended_errcode(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_total_changes(IntPtr db);
    // 3.7.4 : seule une instruction qui n'écrit pas peut garder son curseur ouvert (F-101).
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_stmt_readonly(IntPtr stmt);
    // Fonctions récentes : ne jamais les appeler directement, passer par Changes, TotalChanges,
    // EtatTransaction et PositionErreur. Windows 10 fournit une winsqlite3 bien plus ancienne
    // (3.23 et 3.29 constatées) où ces points d'entrée n'existent pas.
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_changes64(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_total_changes64(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_txn_state(IntPtr db, IntPtr schema);

    public static readonly int VersionReelle = sqlite3_libversion_number();
    // PSSQLITE_SIMULER_VERSION sert aux tests : elle ne peut que baisser la version vue par l'application.
    public static readonly int Version = VersionVue(Environment.GetEnvironmentVariable("PSSQLITE_SIMULER_VERSION"));
    public static bool Simulee { get { return Version != VersionReelle; } }
    public static string VersionTexte { get { return Texte(Version); } }
    // Texte unique pour la barre d'état, « À propos » et la console.
    public static string VersionAffichee { get {
        string reelle = PtrToStr(sqlite3_libversion());
        return Simulee ? VersionTexte + " (simulée, réelle " + reelle + ")" : reelle;
    } }
    public static string Texte(int v) { return (v / 1000000) + "." + (v / 1000 % 1000) + "." + (v % 1000); }
    static int VersionVue(string s) {
        if (String.IsNullOrEmpty(s)) return VersionReelle;
        string[] p = s.Trim().Split('.');
        int a, b, c = 0;
        if (p.Length < 2 || p.Length > 3 || !Int32.TryParse(p[0], out a) || !Int32.TryParse(p[1], out b) ||
            (p.Length == 3 && !Int32.TryParse(p[2], out c)) || a != 3 || b < 0 || b > 999 || c < 0 || c > 999)
            return VersionReelle;
        int v = a * 1000000 + b * 1000 + c;
        return v < VersionReelle ? v : VersionReelle;
    }
    static volatile bool sans64, sansEtat, sansPosition;
    public static long Changes(IntPtr db) {
        if (Version >= 3037000 && !sans64) {
            try { return sqlite3_changes64(db); } catch (EntryPointNotFoundException) { sans64 = true; }
        }
        return sqlite3_changes(db);
    }
    public static long TotalChanges(IntPtr db) {
        if (Version >= 3037000 && !sans64) {
            try { return sqlite3_total_changes64(db); } catch (EntryPointNotFoundException) { sans64 = true; }
        }
        return sqlite3_total_changes(db);
    }
    // 0 aucune, 1 lecture, 2 écriture ; -1 : transaction ouverte dont la DLL ne sait pas dire le mode.
    public static int EtatTransaction(IntPtr db) {
        if (Version >= 3034000 && !sansEtat) {
            try { return sqlite3_txn_state(db, IntPtr.Zero); } catch (EntryPointNotFoundException) { sansEtat = true; }
        }
        return sqlite3_get_autocommit(db) != 0 ? 0 : -1;
    }
    // Fonctions réduites par une DLL plus ancienne que celle de développement (3.43).
    public static string[] Limitations() {
        var l = new System.Collections.Generic.List<string>();
        if (Version < 3034000 || sansEtat) l.Add("Mode de transaction (lecture ou écriture) inconnu, avant 3.34");
        if (Version < 3035000) l.Add("Grille éditable en lecture seule, RETURNING arrive en 3.35");
        if (Version < 3037000) l.Add("Tables STRICT indisponibles, avant 3.37");
        if (Version < 3038000 || sansPosition) l.Add("Position des erreurs inconnue, avant 3.38");
        if (Version < 3039000) l.Add("Jointures RIGHT et FULL refusées par le moteur, avant 3.39");
        return l.ToArray();
    }
    public static bool PositionDisponible { get { return Version >= 3038000 && !sansPosition; } }
    // -1 si la position de l'erreur est inconnue.
    public static int PositionErreur(IntPtr db) {
        if (!PositionDisponible) return -1;
        try { return sqlite3_error_offset(db); } catch (EntryPointNotFoundException) { sansPosition = true; return -1; }
    }
    public static IntPtr Utf8(string s)
    {
        if (s == null) return IntPtr.Zero;
        byte[] b = Encoding.UTF8.GetBytes(s);
        IntPtr p = Marshal.AllocHGlobal(b.Length + 1);
        Marshal.Copy(b, 0, p, b.Length);
        Marshal.WriteByte(p, b.Length, 0);
        return p;
    }
    public static void Free(IntPtr p) { if (p != IntPtr.Zero) Marshal.FreeHGlobal(p); }
    public static string Str(IntPtr p, int n)
    {
        if (p == IntPtr.Zero || n <= 0) return "";
        byte[] b = new byte[n];
        Marshal.Copy(p, b, 0, n);
        return Encoding.UTF8.GetString(b);
    }
    public static string PtrToStr(IntPtr p)
    {
        if (p == IntPtr.Zero) return null;
        int n = 0;
        while (Marshal.ReadByte(p, n) != 0) n++;
        return Str(p, n);
    }
}}

namespace PsSqlite {
using System;
using System.Collections;
using System.Diagnostics;
using System.IO;

// Identité du produit. Source unique de la version : build\Assembler.ps1 la reprend dans
// l'en-tête du script, la page « À propos », la console et la barre de l'application.
public static class Produit {
    public const string Nom = "PS-SQLITE";
    public const string Version = "0.9.0";
    public const string Date = "2026-12-20";
    public const string Description = "Équivalent de SSMS pour la SQLite intégrée à Windows";
    public const string Auteur = "Eric Guiffault";
    public const string Courriel = "eric@guiffault.com";
    public const string Societe = "CL SASU";

    // Bibliothèques embarquées (voir src\front\vendor\VERSIONS.md).
    public static readonly string[][] Composants = {
        new[] {"Preact", "10.29.8", "MIT"},
        new[] {"htm", "3.1.1", "Apache-2.0"}
    };

    // Chemin de la winsqlite3.dll réellement chargée dans le processus, sinon celui attendu.
    public static string CheminDll {
        get {
            try {
                // N.Version charge la DLL avant la recherche du module.
                if (N.Version > 0)
                using (var p = Process.GetCurrentProcess())
                    foreach (ProcessModule m in p.Modules)
                        if (String.Equals(m.ModuleName, "winsqlite3.dll", StringComparison.OrdinalIgnoreCase)) return m.FileName;
            } catch (Exception) { }
            return Path.Combine(Environment.SystemDirectory, "winsqlite3.dll");
        }
    }

    public static string VersionFichierDll {
        get {
            try { return FileVersionInfo.GetVersionInfo(CheminDll).FileVersion; }
            catch (Exception) { return null; }
        }
    }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;

public sealed class CorpsTropGrand : IOException {
    public CorpsTropGrand() : base("Le téléversement dépasse la taille maximale.") { }
}

public sealed partial class Session {
    readonly HashSet<string> fichiersRecus = new HashSet<string>(StringComparer.Ordinal);
    readonly HashSet<FileStream> ecritures = new HashSet<FileStream>();
    readonly HashSet<FileStream> lectures = new HashSet<FileStream>();
    string dossierTeleversements;

    public Hashtable Televerser(Stream entree, long longueur, long limite, string racine) {
        if (longueur > limite) throw new CorpsTropGrand();
        string id = Guid.NewGuid().ToString("N");
        string chemin;
        FileStream sortie;
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            if (dossierTeleversements == null)
                dossierTeleversements = Directory.CreateDirectory(Path.Combine(racine,"ps-sqlite-" + Id)).FullName;
            chemin = Path.Combine(dossierTeleversements,id);
            sortie = new FileStream(chemin,FileMode.CreateNew,FileAccess.Write,FileShare.None);
            ecritures.Add(sortie);
        }
        bool termine = false;
        long taille = 0;
        try {
            byte[] bloc = new byte[65536];
            while (true) {
                int lus = entree.Read(bloc,0,(int)(Math.Min(bloc.Length-1L,limite-taille)+1));
                if (lus == 0) break;
                if (lus > limite-taille) throw new CorpsTropGrand();
                lock (verrou) {
                    if (fermeture) throw new InvalidOperationException("Session fermée.");
                    sortie.Write(bloc,0,lus);
                }
                taille += lus;
            }
            if (longueur >= 0 && longueur != taille) throw new IOException("Téléversement incomplet.");
            lock (verrou) {
                if (fermeture) throw new InvalidOperationException("Session fermée.");
                sortie.Dispose();
                fichiersRecus.Add(id);
                termine = true;
            }
            return new Hashtable {{"id",id},{"taille",taille}};
        } finally {
            lock (verrou) {
                if (ecritures.Remove(sortie)) {
                    sortie.Dispose();
                    if (!termine) File.Delete(chemin);
                }
            }
        }
    }

    public Stream OuvrirTeleversement(string id) {
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            if (!fichiersRecus.Contains(id)) throw new FileNotFoundException("Téléversement introuvable.");
            lectures.RemoveWhere(f => !f.CanRead);
            var lecture = File.Open(Path.Combine(dossierTeleversements,id),FileMode.Open,FileAccess.Read,FileShare.Read);
            lectures.Add(lecture);
            return lecture;
        }
    }

    void NettoyerTeleversements() {
        lock (verrou) {
            foreach (var sortie in ecritures) sortie.Dispose();
            ecritures.Clear();
            foreach (var entree in lectures) entree.Dispose();
            lectures.Clear();
            if (Directory.Exists(dossierTeleversements))
                Directory.Delete(dossierTeleversements,true);
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;

public static class APropos {
    public static string Info() {
        var composants = new List<Hashtable>();
        foreach (var c in Produit.Composants)
            composants.Add(new Hashtable {{"nom",c[0]},{"version",c[1]},{"licence",c[2]}});
        return Json.Texte(new Hashtable {
            {"produit",Produit.Nom},{"version",Produit.Version},{"date",Produit.Date},
            {"description",Produit.Description},{"auteur",Produit.Auteur},{"courriel",Produit.Courriel},
            {"societe",Produit.Societe},
            {"sqlite",N.VersionAffichee},{"simulee",N.Simulee},{"limitations",N.Limitations()},
            {"dll",Produit.CheminDll},{"versionDll",Produit.VersionFichierDll},
            {"windows",Environment.OSVersion.VersionString},{"clr",Environment.Version.ToString()},
            {"composants",composants}
        });
    }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

// Terme d'un index : une colonne de la table ou une expression, avec son ordre et sa collation.
public sealed class TermeIndex {
    public string Colonne, Expression, Collation;
    public bool Desc;
}

// Définition saisie dans le concepteur d'index (F-134). Le SQL est toujours construit par le serveur.
public sealed class DefinitionIndex {
    public string Table, Nom, Where;
    public bool Unique;
    public readonly List<TermeIndex> Termes = new List<TermeIndex>();
}

public sealed partial class Session {
    public string ChargerIndex(string table, string index) {
        return Planifier(c => ConcepteurIndex.Charger(c, table, index)).GetAwaiter().GetResult();
    }
    public string ValiderIndex(DefinitionIndex definition, string ancien) {
        return Planifier(c => ConcepteurIndex.Valider(c, definition, ancien)).GetAwaiter().GetResult();
    }
    // L'identifiant de travail est inscrit avant la mise en file : une interruption demandée
    // pendant l'attente est donc prise en compte au démarrage.
    public string AppliquerIndex(DefinitionIndex definition, string ancien, string ancienSql, string travail) {
        var suivi = ConcepteurIndex.Inscrire(travail);
        try {
            return Planifier(c => ConcepteurIndex.Appliquer(c, definition, ancien, ancienSql, suivi)).GetAwaiter().GetResult();
        } finally { ConcepteurIndex.Retirer(travail); }
    }
    public string SupprimerIndexPropose(string nom, string sql) {
        return Planifier(c => ConcepteurIndex.Supprimer(c, nom, sql)).GetAwaiter().GetResult();
    }
    public string RapportIndex() {
        return Planifier(c => ConcepteurIndex.Rapport(c)).GetAwaiter().GetResult();
    }
}

public static class ConcepteurIndex {
    internal sealed class Suivi {
        public Connexion Connexion;
        public bool Annule;
    }

    internal struct Jeton {
        public char Type;   // b blanc, c commentaire, s chaîne, i nom cité, w mot, p ponctuation, e non fermé
        public int Debut, Fin;
    }

    sealed class InfoIndex {
        public string Nom, Sql, Origine, Where, WhereTexte;
        public bool Unique, Partiel, Automatique;
        public long Rang;
        public readonly List<string> Cles = new List<string>();
        public readonly List<string> Libelles = new List<string>();
    }

    const string Automatique = "Index automatique : il est créé par une contrainte PRIMARY KEY ou UNIQUE de la table " +
                               "et ne peut être ni modifié ni supprimé ici. Modifiez la définition de la table.";
    static readonly ConcurrentDictionary<string, Suivi> travaux = new ConcurrentDictionary<string, Suivi>();
    static readonly Regex CollationSimple = new Regex(@"^[A-Za-z_][A-Za-z0-9_]*$");
    static readonly Regex Travail = new Regex(@"^[0-9a-f]{16,64}$");

    // ---- Interruption -------------------------------------------------------------------

    internal static Suivi Inscrire(string travail) {
        if (travail == null || !Travail.IsMatch(travail)) throw new ArgumentException("Identifiant de travail invalide.");
        var suivi = new Suivi();
        if (!travaux.TryAdd(travail, suivi)) throw new InvalidOperationException("Cette application d’index est déjà en cours.");
        return suivi;
    }

    internal static void Retirer(string travail) {
        Suivi retire;
        if (travail != null) travaux.TryRemove(travail, out retire);
    }

    public static bool Interrompre(string travail) {
        Suivi suivi;
        if (String.IsNullOrEmpty(travail) || !travaux.TryGetValue(travail, out suivi)) return false;
        lock (suivi) {
            suivi.Annule = true;
            if (suivi.Connexion != null) suivi.Connexion.Interrompre();
        }
        return true;
    }

    // ---- Outils lexicaux ----------------------------------------------------------------

    internal static string Id(string nom) { return "\"" + nom.Replace("\"", "\"\"") + "\""; }
    static string Litteral(string texte) { return "'" + texte.Replace("'", "''") + "'"; }

    // Comparaison des noms comme SQLite : casse ignorée pour l'ASCII seulement.
    internal static bool MemeNom(string a, string b) {
        if (a == null || b == null || a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) {
            if (a[i] == b[i]) continue;
            if (a[i] >= 128 || b[i] >= 128 || Char.ToUpperInvariant(a[i]) != Char.ToUpperInvariant(b[i])) return false;
        }
        return true;
    }

    static string MinusculesAscii(string s) {
        var b = new StringBuilder(s);
        for (int i = 0; i < b.Length; i++) if (b[i] >= 'A' && b[i] <= 'Z') b[i] = (char)(b[i] + 32);
        return b.ToString();
    }

    static bool CaractereMot(char c) { return Char.IsLetterOrDigit(c) || c == '_' || c == '$' || c > 127; }

    internal static List<Jeton> Jetons(string sql) {
        var liste = new List<Jeton>();
        int i = 0, n = sql.Length;
        while (i < n) {
            char c = sql[i], type;
            int debut = i;
            if (Char.IsWhiteSpace(c)) {
                while (i < n && Char.IsWhiteSpace(sql[i])) i++;
                type = 'b';
            } else if (c == '-' && i + 1 < n && sql[i+1] == '-') {
                int j = sql.IndexOf('\n', i);
                i = j < 0 ? n : j;
                type = 'c';
            } else if (c == '/' && i + 1 < n && sql[i+1] == '*') {
                int j = sql.IndexOf("*/", i + 2, StringComparison.Ordinal);
                i = j < 0 ? n : j + 2;
                type = j < 0 ? 'e' : 'c';
            } else if (c == '\'' || c == '"' || c == '\x60') {
                int j = i + 1;
                bool ferme = false;
                while (j < n) {
                    if (sql[j] == c) {
                        if (j + 1 < n && sql[j+1] == c) { j += 2; continue; }
                        ferme = true;
                        j++;
                        break;
                    }
                    j++;
                }
                i = j;
                type = !ferme ? 'e' : c == '\'' ? 's' : 'i';
            } else if (c == '[') {
                int j = sql.IndexOf(']', i + 1);
                i = j < 0 ? n : j + 1;
                type = j < 0 ? 'e' : 'i';
            } else if (CaractereMot(c)) {
                while (i < n && CaractereMot(sql[i])) i++;
                type = 'w';
            } else {
                i++;
                type = 'p';
            }
            liste.Add(new Jeton { Type = type, Debut = debut, Fin = i });
        }
        return liste;
    }

    static string Texte(string sql, Jeton j) { return sql.Substring(j.Debut, j.Fin - j.Debut); }

    internal static string SansCitation(string nom) {
        if (nom.Length >= 2) {
            char a = nom[0], z = nom[nom.Length - 1];
            if ((a == '"' && z == '"') || (a == '\x60' && z == '\x60') || (a == '\'' && z == '\''))
                return nom.Substring(1, nom.Length - 2).Replace(new string(a, 2), new string(a, 1));
            if (a == '[' && z == ']') return nom.Substring(1, nom.Length - 2);
        }
        return nom;
    }

    // Forme comparable d'une expression : blancs et commentaires retirés, mots et noms cités
    // en minuscules ASCII sans guillemets, chaînes conservées telles quelles.
    internal static string Normaliser(string texte) {
        if (texte == null) return null;
        var b = new StringBuilder();
        foreach (var j in Jetons(texte)) {
            if (j.Type == 'b' || j.Type == 'c') continue;
            string s = Texte(texte, j);
            if (j.Type == 'i') s = MinusculesAscii(SansCitation(s));
            else if (j.Type == 'w') s = MinusculesAscii(s);
            if (b.Length > 0) b.Append(' ');
            b.Append(s);
        }
        return b.ToString();
    }

    // Une expression ou une clause WHERE doit rester dans sa place : parenthèses équilibrées,
    // ni point-virgule, ni commentaire, ni chaîne ouverte, ni virgule hors parenthèses.
    static void Controler(string texte, string quoi, bool virgules) {
        if (texte.IndexOf('\0') >= 0) throw new ArgumentException(quoi + " : caractère nul interdit.");
        int profondeur = 0;
        bool contenu = false;
        foreach (var j in Jetons(texte)) {
            if (j.Type == 'b') continue;
            if (j.Type == 'c') throw new ArgumentException(quoi + " : retirez le commentaire.");
            if (j.Type == 'e') throw new ArgumentException(quoi + " : chaîne, nom cité ou commentaire non fermé.");
            contenu = true;
            if (j.Type != 'p') continue;
            char c = texte[j.Debut];
            if (c == ';') throw new ArgumentException(quoi + " : point-virgule interdit.");
            if (c == '(') profondeur++;
            else if (c == ')' && --profondeur < 0) throw new ArgumentException(quoi + " : parenthèse fermante sans parenthèse ouvrante.");
            else if (c == ',' && profondeur == 0 && !virgules)
                throw new ArgumentException(quoi + " : virgule hors parenthèses. Ajoutez un terme par expression.");
        }
        if (profondeur != 0) throw new ArgumentException(quoi + " : parenthèse non fermée.");
        if (!contenu) throw new ArgumentException(quoi + " : expression vide.");
    }

    // ---- Construction du SQL ------------------------------------------------------------

    // Le mot WHERE saisi en tête est toléré et retiré.
    internal static string ClauseWhere(string where) {
        if (where == null) return null;
        string w = where.Trim();
        var jetons = Jetons(w);
        if (jetons.Count > 0 && jetons[0].Type == 'w' && MemeNom(Texte(w, jetons[0]), "WHERE"))
            w = w.Substring(jetons[0].Fin).Trim();
        return w.Length == 0 ? null : w;
    }

    static string Terme(TermeIndex t) {
        string s = !String.IsNullOrEmpty(t.Colonne) ? Id(t.Colonne) : (t.Expression ?? "").Trim();
        if (!String.IsNullOrEmpty(t.Collation))
            s += " COLLATE " + (CollationSimple.IsMatch(t.Collation) ? t.Collation : Id(t.Collation));
        return s + (t.Desc ? " DESC" : " ASC");
    }

    // Même texte que l'aperçu du concepteur (src\front\modules\index.js, fonction sqlIndex).
    internal static string Sql(DefinitionIndex d, string nom, out int debutNom) {
        var b = new StringBuilder("CREATE ");
        if (d.Unique) b.Append("UNIQUE ");
        b.Append("INDEX \"main\".");
        debutNom = b.Length;
        b.Append(Id(nom ?? "")).Append(" ON ").Append(Id(d.Table ?? "")).Append(" (");
        for (int i = 0; i < d.Termes.Count; i++) {
            if (i > 0) b.Append(", ");
            b.Append(Terme(d.Termes[i]));
        }
        b.Append(')');
        string where = ClauseWhere(d.Where);
        if (where != null) b.Append("\nWHERE ").Append(where);
        return b.Append(';').ToString();
    }

    public static string Sql(DefinitionIndex d) {
        int debut;
        return Sql(d, d.Nom, out debut);
    }

    // ---- Lecture du schéma ----------------------------------------------------------------

    static bool Virtuelle(object sql) {
        return sql is string && Regex.IsMatch((string)sql, @"^\s*CREATE\s+VIRTUAL\s+TABLE\b", RegexOptions.IgnoreCase);
    }

    // Nom exact d'une table de main qui peut recevoir un index, ou une erreur explicite.
    static string TableIndexable(Connexion c, string table) {
        if (String.IsNullOrEmpty(table) || table.Contains("\0")) throw new ArgumentException("Table attendue.");
        var lignes = c.Lire("SELECT type,name,sql FROM main.sqlite_master WHERE type IN ('table','view') AND name=" +
                            Litteral(table) + " COLLATE NOCASE");
        if (lignes.Count == 0) throw new ArgumentException("Table « " + table + " » introuvable. Actualisez le schéma.");
        string nom = (string)lignes[0][1];
        if ((string)lignes[0][0] == "view") throw new ArgumentException("Une vue ne peut pas être indexée.");
        if (nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Les tables internes de SQLite ne peuvent pas être indexées.");
        if (Virtuelle(lignes[0][2])) throw new ArgumentException("Une table virtuelle ne peut pas être indexée.");
        return nom;
    }

    static List<string> NomsColonnes(Connexion c, string table) {
        var noms = new List<string>();
        foreach (var r in c.InfosColonnes(Id(table))) {
            if (r.Length > 6 && r[6] is long && (long)r[6] == 1) continue;
            noms.Add((string)r[1]);
        }
        return noms;
    }

    static List<string> Collations(Connexion c) {
        var liste = c.Lire("PRAGMA collation_list").Select(r => Convert.ToString(r[1])).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        var ordre = new[] { "BINARY", "NOCASE", "RTRIM" };
        return liste.OrderBy(n => { int k = Array.FindIndex(ordre, o => MemeNom(o, n)); return k < 0 ? 3 : k; })
                    .ThenBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
    }

    static Exception NonReconnue() {
        return new ArgumentException("Définition de l’index non reconnue par le concepteur : modifiez-la dans une fenêtre SQL.");
    }

    // Analyse lexicale d'un CREATE INDEX de sqlite_master : nom, UNIQUE, termes et clause WHERE.
    internal static DefinitionIndex Analyser(string sql, IList<string> colonnes) {
        var jetons = Jetons(sql).Where(j => j.Type != 'b' && j.Type != 'c').ToList();
        int n = jetons.Count, k = 0;
        Func<int, string> mot = x => x < n && jetons[x].Type == 'w' ? Texte(sql, jetons[x]).ToUpperInvariant() : null;
        Func<int, string> texte = x => x < n ? Texte(sql, jetons[x]) : "";
        var d = new DefinitionIndex();
        if (mot(k++) != "CREATE") throw NonReconnue();
        if (mot(k) == "UNIQUE") { d.Unique = true; k++; }
        if (mot(k++) != "INDEX") throw NonReconnue();
        if (mot(k) == "IF") k += 3;
        d.Nom = SansCitation(texte(k++));
        if (texte(k) == ".") { d.Nom = SansCitation(texte(k + 1)); k += 2; }
        if (mot(k++) != "ON") throw NonReconnue();
        d.Table = SansCitation(texte(k++));
        if (texte(k) != "(") throw NonReconnue();
        int debutTerme = jetons[k].Fin, profondeur = 1, fermeture = -1;
        var termes = new List<string>();
        for (k++; k < n; k++) {
            var j = jetons[k];
            if (j.Type != 'p') continue;
            char ch = sql[j.Debut];
            if (ch == '(') profondeur++;
            else if (ch == ')' && --profondeur == 0) {
                termes.Add(sql.Substring(debutTerme, j.Debut - debutTerme));
                fermeture = k;
                break;
            } else if (ch == ',' && profondeur == 1) {
                termes.Add(sql.Substring(debutTerme, j.Debut - debutTerme));
                debutTerme = j.Fin;
            }
        }
        if (fermeture < 0) throw NonReconnue();
        k = fermeture + 1;
        if (k < n && texte(k) != ";") {
            if (mot(k) != "WHERE") throw NonReconnue();
            string reste = sql.Substring(jetons[k].Fin).Trim();
            if (reste.EndsWith(";")) reste = reste.Substring(0, reste.Length - 1).TrimEnd();
            d.Where = reste;
        }
        foreach (string terme in termes) d.Termes.Add(AnalyserTerme(terme, colonnes));
        return d;
    }

    static TermeIndex AnalyserTerme(string texte, IList<string> colonnes) {
        var js = Jetons(texte).Where(j => j.Type != 'b' && j.Type != 'c').ToList();
        var t = new TermeIndex();
        int fin = js.Count;
        string dernier = fin > 0 && js[fin-1].Type == 'w' ? Texte(texte, js[fin-1]).ToUpperInvariant() : null;
        if (dernier == "ASC" || dernier == "DESC") { t.Desc = dernier == "DESC"; fin--; }
        if (fin >= 2 && js[fin-2].Type == 'w' && Texte(texte, js[fin-2]).ToUpperInvariant() == "COLLATE" &&
            (js[fin-1].Type == 'w' || js[fin-1].Type == 'i' || js[fin-1].Type == 's')) {
            t.Collation = SansCitation(Texte(texte, js[fin-1]));
            fin -= 2;
        }
        if (fin == 0) throw NonReconnue();
        string expression = texte.Substring(js[0].Debut, js[fin-1].Fin - js[0].Debut).Trim();
        if (fin == 1 && (js[0].Type == 'w' || js[0].Type == 'i' || js[0].Type == 's')) {
            string nom = SansCitation(expression);
            string colonne = colonnes.FirstOrDefault(x => MemeNom(x, nom));
            if (colonne != null) { t.Colonne = colonne; return t; }
        }
        t.Expression = expression;
        return t;
    }

    static Hashtable Description(DefinitionIndex d, string sql) {
        return new Hashtable {
            {"nom", d.Nom}, {"table", d.Table}, {"unique", d.Unique}, {"where", d.Where}, {"sql", sql},
            {"termes", d.Termes.Select(t => new Hashtable {
                {"colonne", t.Colonne}, {"expression", t.Expression}, {"desc", t.Desc}, {"collation", t.Collation}
            }).ToList()}
        };
    }

    internal static string Charger(Connexion c, string table, string index) {
        string nomTable = TableIndexable(c, table);
        var colonnes = new List<Hashtable>();
        foreach (var r in c.InfosColonnes(Id(nomTable))) {
            if (r.Length > 6 && r[6] is long && (long)r[6] == 1) continue;
            colonnes.Add(new Hashtable {{"nom", r[1]}, {"type", r[2]}, {"primaire", r[5]}});
        }
        var resultat = new Hashtable {
            {"table", nomTable}, {"colonnes", colonnes}, {"collations", Collations(c)},
            {"noms", c.Lire("SELECT name FROM main.sqlite_master WHERE name IS NOT NULL").Select(r => r[0]).ToList()}
        };
        if (!String.IsNullOrEmpty(index)) {
            var lignes = c.Lire("SELECT name,tbl_name,sql FROM main.sqlite_master WHERE type='index' AND name=" +
                                Litteral(index) + " COLLATE NOCASE");
            if (lignes.Count == 0) throw new ArgumentException("Index « " + index + " » introuvable. Actualisez le schéma.");
            string nom = (string)lignes[0][0];
            if (!(lignes[0][2] is string) || nom.StartsWith("sqlite_autoindex_", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException(Automatique);
            if (!MemeNom((string)lignes[0][1], nomTable))
                throw new ArgumentException("L’index « " + nom + " » appartient à la table « " + lignes[0][1] + " ».");
            string sql = (string)lignes[0][2];
            var d = Analyser(sql, colonnes.Select(x => (string)x["nom"]).ToList());
            d.Nom = nom;
            d.Table = nomTable;
            int cles = c.Lire("PRAGMA main.index_xinfo(" + Id(nom) + ")").Count(x => x[5] is long && (long)x[5] == 1);
            if (cles != d.Termes.Count) throw NonReconnue();
            resultat["index"] = Description(d, sql);
        }
        return Json.Texte(resultat);
    }

    // Contrôles du concepteur avant toute préparation. Retourne le nom exact de la table.
    static string Verifier(Connexion c, DefinitionIndex d) {
        if (d == null) throw new ArgumentException("Définition d’index attendue.");
        string table = TableIndexable(c, d.Table);
        if (String.IsNullOrWhiteSpace(d.Nom)) throw new ArgumentException("Donnez un nom à l’index.");
        if (d.Nom.Contains("\0")) throw new ArgumentException("Nom d’index invalide.");
        if (d.Nom != d.Nom.Trim()) throw new ArgumentException("Retirez les espaces au début et à la fin du nom.");
        if (d.Nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Les noms commençant par « sqlite_ » sont réservés à SQLite.");
        if (d.Termes.Count == 0) throw new ArgumentException("Ajoutez au moins une colonne ou une expression.");
        var colonnes = NomsColonnes(c, table);
        var collations = Collations(c);
        for (int i = 0; i < d.Termes.Count; i++) {
            var t = d.Termes[i];
            string quoi = "Terme " + (i + 1);
            if (t == null) throw new ArgumentException(quoi + " : vide.");
            bool colonne = !String.IsNullOrEmpty(t.Colonne), expression = !String.IsNullOrWhiteSpace(t.Expression);
            if (colonne == expression) throw new ArgumentException(quoi + " : choisissez une colonne ou saisissez une expression.");
            if (colonne && !colonnes.Any(x => x == t.Colonne))
                throw new ArgumentException(quoi + " : colonne « " + t.Colonne + " » introuvable dans « " + table + " ».");
            if (expression) {
                Controler(t.Expression, quoi, false);
                // Un nom entre guillemets inconnu deviendrait une chaîne constante (DQS) : refusé.
                var js = Jetons(t.Expression.Trim());
                if (js.Count == 1 && (js[0].Type == 'i' || js[0].Type == 's') &&
                    !colonnes.Any(x => MemeNom(x, SansCitation(t.Expression.Trim()))))
                    throw new ArgumentException(quoi + " : " + t.Expression.Trim() + " ne désigne aucune colonne : ce serait une constante.");
            }
            if (!String.IsNullOrEmpty(t.Collation)) {
                if (t.Collation.Contains("\0") || !collations.Any(x => MemeNom(x, t.Collation)))
                    throw new ArgumentException(quoi + " : collation inconnue « " + t.Collation + " ».");
            }
        }
        if (ClauseWhere(d.Where) != null) Controler(ClauseWhere(d.Where), "Clause WHERE", true);
        return table;
    }

    static readonly string[][] Traductions = {
        new[] {@"^no such column: (.+)$", "Colonne inconnue : $1."},
        new[] {@"^no such collation sequence: (.+)$", "Collation inconnue : $1."},
        new[] {@"^no such function: (.+)$", "Fonction inconnue : $1."},
        new[] {@"^index (.+) already exists$", "Un index nommé « $1 » existe déjà."},
        new[] {@"^there is already (?:a|an) \w+ named (.+)$", "Le nom « $1 » est déjà pris par un autre objet."},
        new[] {@"^object name reserved for internal use: (.+)$", "Les noms commençant par « sqlite_ » sont réservés à SQLite."},
        new[] {@"^non-deterministic functions prohibited in .*$", "Une fonction non déterministe est interdite dans un index (expression ou clause WHERE)."},
        new[] {@"^subqueries prohibited in .*$", "Une sous-requête est interdite dans un index."},
        new[] {@"^near ""(.*)"": syntax error$", "Erreur de syntaxe près de « $1 »."},
        new[] {@"^incomplete input$", "Instruction incomplète."},
        new[] {@"^UNIQUE constraint failed: (.+)$", "Des doublons empêchent la création de l’index UNIQUE ($1)."},
        new[] {@"^attempt to write a readonly database$", "Base en lecture seule."},
        new[] {@"^database is locked$", "Base verrouillée par une autre connexion."},
        new[] {@"^views may not be indexed$", "Une vue ne peut pas être indexée."},
        new[] {@"^virtual tables may not be indexed$", "Une table virtuelle ne peut pas être indexée."}
    };

    // Message en français, suivi d'un complément éventuel puis du texte d'origine de SQLite.
    internal static string Traduire(string message, string complement = "") {
        foreach (var t in Traductions) {
            var m = Regex.Match(message ?? "", t[0]);
            if (m.Success) return m.Result(t[1]) + complement + " (SQLite : " + message + ")";
        }
        return "SQLite refuse l’instruction : " + message + "." + complement;
    }

    // Décalage UTF-8 de SQLite converti en unités UTF-16 dans le texte.
    static int PositionTexte(string sql, int octets) {
        if (octets < 0) return -1;
        byte[] b = Encoding.UTF8.GetBytes(sql);
        if (octets > b.Length) return -1;
        return Encoding.UTF8.GetString(b, 0, octets).Length;
    }

    // Préparation sans exécution. Pour une modification qui garde le nom, l'ancien index existe
    // encore : la préparation se fait sous un nom d'essai et la position est ramenée au vrai texte.
    internal static string Valider(Connexion c, DefinitionIndex d, string ancien) {
        string sql = null;
        try {
            sql = d == null ? null : Sql(d);
            Verifier(c, d);
        } catch (ArgumentException e) {
            return Json.Texte(new Hashtable {{"valide", false}, {"sql", sql}, {"erreur", e.Message}, {"position", -1}});
        }
        string nomEssai = d.Nom;
        if (!String.IsNullOrEmpty(ancien) && MemeNom(ancien, d.Nom)) nomEssai = "pssqlite_essai_" + Guid.NewGuid().ToString("N");
        int debutNom;
        string essai = Sql(d, nomEssai, out debutNom);
        try {
            using (c.Preparer(essai)) { }
        } catch (ErreurSql e) {
            if (e.Code == 9) throw;
            int position = PositionTexte(essai, e.Position);
            if (position > debutNom && nomEssai != d.Nom)
                position = Math.Max(debutNom, position + Id(d.Nom).Length - Id(nomEssai).Length);
            return Json.Texte(new Hashtable {{"valide", false}, {"sql", sql}, {"erreur", Traduire(e.Message)},
                {"position", position}, {"code", e.Code}});
        }
        return Json.Texte(new Hashtable {{"valide", true}, {"sql", sql}});
    }

    static string Doublons(Connexion c, DefinitionIndex d) {
        try {
            var termes = d.Termes.Select(t => {
                string s = !String.IsNullOrEmpty(t.Colonne) ? Id(t.Colonne) : "(" + t.Expression.Trim() + ")";
                return String.IsNullOrEmpty(t.Collation) ? s : s + " COLLATE " + Id(t.Collation);
            }).ToList();
            var filtres = termes.Select(t => t + " IS NOT NULL").ToList();
            string where = ClauseWhere(d.Where);
            if (where != null) filtres.Insert(0, "(" + where + ")");
            string groupes = "SELECT " + String.Join(" || ', ' || ", termes.Select(t => "quote(" + t + ")")) +
                ", count(*) FROM main." + Id(d.Table) + " WHERE " + String.Join(" AND ", filtres) +
                " GROUP BY " + String.Join(", ", termes) + " HAVING count(*) > 1";
            var r = c.Lire("SELECT count(*), (SELECT g FROM (" + groupes.Replace(", count(*) FROM", " AS g, count(*) AS n FROM") +
                           ") ORDER BY n DESC LIMIT 1) FROM (" + groupes + ")");
            if (r.Count == 0 || !(r[0][0] is long) || (long)r[0][0] == 0) return "";
            return " " + r[0][0] + ((long)r[0][0] > 1 ? " groupes de valeurs en double" : " groupe de valeurs en double") +
                   (r[0][1] is string ? ", par exemple (" + r[0][1] + ")." : ".");
        } catch (ErreurSql) { return ""; }
    }

    internal static string Appliquer(Connexion c, DefinitionIndex d, string ancien, string ancienSql, Suivi suivi) {
        lock (suivi) {
            if (suivi.Annule) throw new ErreurSql(9, "Application interrompue : la base n’a pas été modifiée.", -1);
            suivi.Connexion = c;
        }
        try {
            if (c.LectureSeule) throw new InvalidOperationException("Base en lecture seule : l’index ne peut pas être appliqué.");
            if (c.TransactionOuverte)
                throw new InvalidOperationException("Une transaction est ouverte sur la base : validez-la ou annulez-la avant d’appliquer l’index.");
            bool modification = !String.IsNullOrEmpty(ancien);
            string table = Verifier(c, d);
            string sql = Sql(d);
            string script = (modification ? "DROP INDEX \"main\"." + Id(ancien) + ";\n" : "") + sql;
            var chrono = Stopwatch.StartNew();
            c.Lire("BEGIN IMMEDIATE");
            try {
                if (modification) {
                    var lignes = c.Lire("SELECT name,tbl_name,sql FROM main.sqlite_master WHERE type='index' AND name=" + Litteral(ancien));
                    if (lignes.Count == 0) throw new ArgumentException("L’index « " + ancien + " » n’existe plus. Actualisez le schéma.");
                    if (!(lignes[0][2] is string) || ancien.StartsWith("sqlite_autoindex_", StringComparison.OrdinalIgnoreCase))
                        throw new ArgumentException(Automatique);
                    if ((string)lignes[0][2] != ancienSql)
                        throw new ArgumentException("L’index « " + ancien + " » a changé depuis son ouverture : rouvrez-le avant d’appliquer.");
                    if (!MemeNom((string)lignes[0][1], table))
                        throw new ArgumentException("L’index « " + ancien + " » appartient à la table « " + lignes[0][1] + " ».");
                    c.Lire("DROP INDEX \"main\"." + Id(ancien));
                }
                c.Lire(sql);
                c.Lire("COMMIT");
            } catch (ErreurSql e) {
                c.AnnulerTransaction();
                if (e.Code == 9) throw new ErreurSql(9, "Application interrompue : la base n’a pas été modifiée.", -1);
                string complement = (e.Code == 19 && d.Unique ? Doublons(c, d) : "") + " Aucune modification n’a été faite.";
                throw new ErreurSql(e.Code, Traduire(e.Message, complement), -1, e.CodeEtendu);
            } catch {
                c.AnnulerTransaction();
                throw;
            }
            long duree = chrono.ElapsedMilliseconds;
            // Validé : une interruption arrivée après COMMIT ne doit ni faire échouer la relecture
            // ni faire croire que la base est restée inchangée.
            lock (suivi) suivi.Connexion = null;
            c.Reprendre();
            var stocke = c.Lire("SELECT sql FROM main.sqlite_master WHERE type='index' AND name=" + Litteral(d.Nom));
            return Json.Texte(new Hashtable {
                {"sql", sql}, {"script", script}, {"nom", d.Nom}, {"table", table}, {"modification", modification},
                {"stocke", stocke.Count > 0 ? stocke[0][0] : null}, {"dureeMs", duree}
            });
        } finally {
            lock (suivi) suivi.Connexion = null;
        }
    }

    // Suppression proposée par le rapport, après confirmation : l'index doit être resté identique.
    internal static string Supprimer(Connexion c, string nom, string sqlAttendu) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0")) throw new ArgumentException("Nom d’index attendu.");
        if (c.LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (c.TransactionOuverte)
            throw new InvalidOperationException("Une transaction est ouverte sur la base : validez-la ou annulez-la d’abord.");
        string commande = "DROP INDEX \"main\"." + Id(nom);
        c.Lire("BEGIN IMMEDIATE");
        try {
            var lignes = c.Lire("SELECT sql FROM main.sqlite_master WHERE type='index' AND name=" + Litteral(nom));
            if (lignes.Count == 0) throw new ArgumentException("L’index « " + nom + " » n’existe plus. Actualisez le rapport.");
            if (!(lignes[0][0] is string) || nom.StartsWith("sqlite_autoindex_", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException(Automatique);
            if ((string)lignes[0][0] != sqlAttendu)
                throw new ArgumentException("L’index « " + nom + " » a changé depuis le rapport : actualisez le rapport.");
            c.Lire(commande);
            c.Lire("COMMIT");
        } catch {
            c.AnnulerTransaction();
            throw;
        }
        return Json.Texte(new Hashtable {{"supprime", true}, {"sql", commande + ";"}});
    }

    // ---- Rapport des index redondants (F-191) ------------------------------------------

    static string Liste(IEnumerable<string> libelles) { return "(" + String.Join(", ", libelles) + ")"; }

    static Hashtable Constat(string type, InfoIndex x, string table, InfoIndex autre, string explication) {
        return new Hashtable {
            {"type", type}, {"table", table}, {"index", x.Nom}, {"autre", autre == null ? null : autre.Nom},
            {"unique", x.Unique}, {"partiel", x.Partiel}, {"automatique", x.Automatique},
            {"colonnes", Liste(x.Libelles)}, {"colonnesAutre", autre == null ? null : Liste(autre.Libelles)},
            {"where", x.WhereTexte}, {"sql", x.Sql}, {"explication", explication},
            {"suppression", x.Automatique ? null : "DROP INDEX \"main\"." + Id(x.Nom) + ";"}, {"conseil", null}
        };
    }

    static string Contrainte(InfoIndex x) { return x.Origine == "pk" ? "PRIMARY KEY" : "UNIQUE"; }

    internal static string Rapport(Connexion c) {
        var chrono = Stopwatch.StartNew();
        var maitre = c.Lire("SELECT type,name,tbl_name,sql,rowid FROM main.sqlite_master WHERE type IN ('table','index')");
        bool analyse = maitre.Any(r => (string)r[0] == "table" && MemeNom((string)r[1], "sqlite_stat1"));
        var statistiques = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (analyse)
            foreach (var r in c.Lire("SELECT DISTINCT idx FROM main.sqlite_stat1 WHERE idx IS NOT NULL"))
                statistiques.Add(Convert.ToString(r[0]));
        var constats = new List<Hashtable>();
        int nombreTables = 0, nombreIndex = 0;
        var tables = maitre.Where(r => (string)r[0] == "table" && !((string)r[1]).StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase) &&
                                       !Virtuelle(r[3]))
                           .Select(r => (string)r[1]).OrderBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
        foreach (string table in tables) {
            c.VerifierAnnulation();
            nombreTables++;
            var infos = c.InfosColonnes(Id(table));
            var colonnes = infos.Where(r => !(r.Length > 6 && r[6] is long && (long)r[6] == 1)).Select(r => (string)r[1]).ToList();
            Func<long, string> nomColonne = cid => {
                var r = infos.FirstOrDefault(x => x[0] is long && (long)x[0] == cid);
                return r == null ? "colonne " + cid : (string)r[1];
            };
            var liste = new List<InfoIndex>();
            foreach (var r in c.Lire("PRAGMA main.index_list(" + Id(table) + ")")) {
                string nom = (string)r[1];
                var m = maitre.FirstOrDefault(e => (string)e[0] == "index" && (string)e[1] == nom);
                var x = new InfoIndex {
                    Nom = nom, Unique = r[2] is long && (long)r[2] != 0, Origine = r.Length > 3 ? r[3] as string : null,
                    Partiel = r.Length > 4 && r[4] is long && (long)r[4] != 0, Sql = m == null ? null : m[3] as string,
                    Rang = m == null ? long.MaxValue : (long)m[4]
                };
                x.Automatique = x.Sql == null;
                List<TermeIndex> termes = null;
                if (x.Sql != null) {
                    try {
                        var d = Analyser(x.Sql, colonnes);
                        termes = d.Termes;
                        x.WhereTexte = d.Where;
                    } catch (ArgumentException) { }
                }
                var cles = c.Lire("PRAGMA main.index_xinfo(" + Id(nom) + ")").Where(k => k[5] is long && (long)k[5] == 1).ToList();
                if (termes != null && termes.Count != cles.Count) termes = null;
                for (int i = 0; i < cles.Count; i++) {
                    long cid = cles[i][1] is long ? (long)cles[i][1] : -2;
                    bool desc = cles[i][3] is long && (long)cles[i][3] != 0;
                    string collation = (cles[i][4] as string ?? "BINARY").ToUpperInvariant();
                    string cle, libelle;
                    if (cid == -2) {
                        string e = termes == null ? null : termes[i].Expression ?? termes[i].Colonne;
                        cle = e == null ? "?" + nom + "#" + i : "e:" + Normaliser(e);
                        libelle = e ?? "(expression)";
                    } else if (cid == -1) {
                        cle = "r";
                        libelle = "rowid";
                    } else {
                        cle = "c:" + cid;
                        libelle = nomColonne(cid);
                    }
                    x.Cles.Add(cle + "|" + (desc ? "D" : "A") + "|" + collation);
                    x.Libelles.Add(libelle + (collation != "BINARY" ? " COLLATE " + collation : "") + (desc ? " DESC" : ""));
                }
                // Une clause WHERE illisible n'est jamais jugée égale à une autre.
                x.Where = !x.Partiel ? "" : x.WhereTexte != null ? Normaliser(x.WhereTexte) : "?" + nom;
                liste.Add(x);
            }
            nombreIndex += liste.Count;
            liste.Sort((a, b) => a.Rang != b.Rang ? a.Rang.CompareTo(b.Rang) : String.CompareOrdinal(a.Nom, b.Nom));
            var redondants = new HashSet<InfoIndex>();

            // 1. Doublons : mêmes clés (colonnes ou expressions, ordre, sens, collation) et même WHERE.
            foreach (var groupe in liste.GroupBy(x => String.Join(";", x.Cles) + "#" + x.Where).Where(g => g.Count() > 1)) {
                var garde = groupe.OrderBy(x => x.Automatique ? 0 : x.Unique ? 1 : 2).ThenBy(x => x.Rang).First();
                foreach (var x in groupe) {
                    if (x == garde || x.Automatique) continue;
                    redondants.Add(x);
                    string texte = "Mêmes colonnes que « " + garde.Nom + " » " + Liste(x.Libelles) +
                        ", dans le même ordre, avec le même sens et les mêmes collations" +
                        (x.Partiel ? ", et même clause WHERE" : "") + ". ";
                    if (garde.Automatique) texte += "« " + garde.Nom + " » est créé par la contrainte " + Contrainte(garde) + " de la table. ";
                    if (!x.Unique && garde.Unique) texte += "« " + garde.Nom + " » est UNIQUE et rend le même service. ";
                    texte += "SQLite met les deux index à jour à chaque écriture pour un seul usage.";
                    constats.Add(Constat("doublon", x, table, garde, texte));
                }
            }

            // 2. Préfixes : clés en tête d'un index plus long, même WHERE ; un index UNIQUE garde
            // sa contrainte et n'est jamais proposé.
            foreach (var x in liste) {
                if (redondants.Contains(x) || x.Automatique || x.Unique) continue;
                var autre = liste.Where(y => y != x && !redondants.Contains(y) && y.Cles.Count > x.Cles.Count && y.Where == x.Where &&
                                             y.Cles.Take(x.Cles.Count).SequenceEqual(x.Cles))
                                 .OrderByDescending(y => y.Cles.Count).ThenBy(y => y.Automatique ? 0 : 1).ThenBy(y => y.Rang)
                                 .FirstOrDefault();
                if (autre == null) continue;
                redondants.Add(x);
                constats.Add(Constat("prefixe", x, table, autre,
                    "Ses colonnes " + Liste(x.Libelles) + " sont les premières de « " + autre.Nom + " » " + Liste(autre.Libelles) +
                    ", dans le même ordre, avec le même sens et les mêmes collations" + (x.Partiel ? ", et même clause WHERE" : "") +
                    ". « " + autre.Nom + " » sert aussi les recherches et les tris sur ces colonnes. " +
                    "L’index n’est pas UNIQUE : le supprimer ne retire aucune contrainte."));
            }

            // 3. Index sur l'alias de la clé de ligne (INTEGER PRIMARY KEY) : la table est déjà rangée ainsi.
            var info = c.InfoTable(table);
            bool sansRowid = info != null && info.Length > 4 && info[4] is long && (long)info[4] == 1;
            var primaires = infos.Where(r => r[5] is long && (long)r[5] > 0).ToList();
            if (!sansRowid && primaires.Count == 1 && !liste.Any(x => x.Origine == "pk")) {
                string alias = "c:" + primaires[0][0] + "|";
                foreach (var x in liste) {
                    if (redondants.Contains(x) || x.Automatique || x.Partiel || x.Cles.Count != 1) continue;
                    if (!x.Cles[0].StartsWith(alias, StringComparison.Ordinal) && !x.Cles[0].StartsWith("r|", StringComparison.Ordinal)) continue;
                    redondants.Add(x);
                    constats.Add(Constat("cle", x, table, null,
                        "Index sur « " + primaires[0][1] + " », alias de la clé de ligne (INTEGER PRIMARY KEY) : " +
                        "la table est déjà rangée selon cette colonne, et ses valeurs sont déjà uniques."));
                }
            }

            // 4. Index sans statistiques dans sqlite_stat1. La clé primaire d'une table WITHOUT ROWID
            // y figure sous le nom de la table.
            foreach (var x in liste) {
                if (statistiques.Contains(x.Nom) || (sansRowid && x.Origine == "pk" && statistiques.Contains(table))) continue;
                var constat = Constat("statistiques", x, table, null,
                    (analyse ? "Aucune ligne pour cet index dans sqlite_stat1 : il a été créé après le dernier ANALYZE, " +
                               "ou la table était vide lors de cette analyse. "
                             : "La base n’a pas de table sqlite_stat1 : ANALYZE n’a jamais été exécuté. ") +
                    "Sans statistiques, le planificateur estime la sélectivité de l’index au jugé. SQLite ne compte pas " +
                    "l’usage des index : avant toute suppression, vérifiez le plan d’exécution des requêtes courantes.");
                constat["conseil"] = "ANALYZE \"main\"." + Id(x.Nom) + ";";
                constats.Add(constat);
            }
        }
        return Json.Texte(new Hashtable {
            {"analyse", analyse}, {"tables", nombreTables}, {"index", nombreIndex}, {"constats", constats},
            {"dureeMs", chrono.ElapsedMilliseconds}
        });
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

public sealed partial class Session {
    public string ConcevoirTable(string operation, string schema, string table, string ancienSql,
                                 string sql, string[] sources, bool confirme) {
        return Planifier(c => new ConcepteurTable(c, schema).Traiter(operation, table, ancienSql,
            sql, sources, confirme)).GetAwaiter().GetResult();
    }
}

// Le SQL est commun aux deux modes. Seul un CREATE TABLE entièrement lu et préparé
// peut fournir le corps transmis à la reconstruction ou les fragments d'un ALTER.
internal sealed class ConcepteurTable {
    readonly Connexion baseSql;
    readonly string schema, prefixe;
    readonly List<string> schemas;
    readonly bool clesActives;
    static string Id(string nom) { return ConcepteurIndex.Id(nom); }
    static bool Egal(string a, string b) { return ConcepteurIndex.MemeNom(a, b); }
    static ArgumentException Refus(string message) { return new ArgumentException(message); }
    static string NomValide(string nom) {
        if (String.IsNullOrWhiteSpace(nom) || nom.Contains("\0")) throw Refus("Nom vide ou invalide.");
        return nom;
    }
    static void NomTable(string nom) {
        if (NomValide(nom).StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw Refus("Le préfixe sqlite_ est réservé aux tables internes.");
    }

    sealed class Clause {
        internal string Genre, Nom = "", Valeur = "", Parente = "", Suppression = "NO ACTION", Maj = "NO ACTION";
        internal bool Auto, Differee;
        internal List<string> Colonnes = new List<string>(), Vers = new List<string>();
        internal Hashtable Donnees() {
            return new Hashtable {{"genre",Genre},{"nom",Nom},{"valeur",Valeur},{"auto",Auto},
                {"colonnes",Colonnes},{"parente",Parente},{"vers",Vers},{"suppression",Suppression},
                {"maj",Maj},{"differee",Differee}};
        }
    }

    sealed class Colonne {
        internal string Nom, Type, Sql, Source;
        internal List<Clause> Clauses = new List<Clause>();
        internal bool A(string genre) { return Clauses.Any(x => x.Genre == genre); }
        internal bool Generee { get { return A("VIRTUAL") || A("STORED"); } }
        internal Hashtable Donnees() {
            return new Hashtable {{"nom",Nom},{"type",Type},{"source",Source},
                {"clauses",Clauses.Select(x => x.Donnees())}};
        }
    }

    sealed class Definition {
        internal string Nom, Corps;
        internal bool Strict, SansRowid;
        internal List<Colonne> Colonnes = new List<Colonne>();
        internal List<Clause> Contraintes = new List<Clause>();
        internal IEnumerable<Clause> Toutes {
            get { return Colonnes.SelectMany(x => x.Clauses).Concat(Contraintes); }
        }
        internal Hashtable Donnees() {
            return new Hashtable {{"nom",Nom},{"strict",Strict},{"sansRowid",SansRowid},
                {"colonnes",Colonnes.Select(x => x.Donnees())},{"contraintes",Contraintes.Select(x => x.Donnees())}};
        }
        internal void Controler() {
            if (Colonnes.Count == 0) throw Refus("Ajoutez au moins une colonne.");
            var cles = Toutes.Where(x => x.Genre == "PRIMARY KEY").ToList();
            if (cles.Count > 1) throw Refus("Une seule clé primaire est permise. Regroupez ses colonnes.");
            if (SansRowid && cles.Count == 0) throw Refus("WITHOUT ROWID exige une clé primaire.");
            if (Strict && N.Version < 3037000) throw Refus("STRICT exige SQLite 3.37 ou plus.");
            foreach (var x in Colonnes) {
                if (x.Generee && N.Version < 3031000) throw Refus("Les colonnes générées exigent SQLite 3.31 ou plus.");
                if (Strict && !new[]{"INT","INTEGER","REAL","TEXT","BLOB","ANY"}.Any(t => Egal(t,x.Type)))
                    throw Refus("Type STRICT invalide pour « " + x.Nom + " ». Choisissez INT, INTEGER, REAL, TEXT, BLOB ou ANY.");
                if (x.Clauses.Any(a => a.Auto) && (!Egal(x.Type,"INTEGER") || SansRowid || !x.A("PRIMARY KEY")))
                    throw Refus("AUTOINCREMENT exige INTEGER PRIMARY KEY et interdit WITHOUT ROWID.");
                if (x.Generee && (x.A("DEFAULT") || x.A("PRIMARY KEY")))
                    throw Refus("La colonne générée « " + x.Nom + " » ne peut avoir ni DEFAULT ni clé primaire.");
            }
            foreach (var a in Toutes) {
                foreach (string n in a.Colonnes)
                    if (!Colonnes.Any(x => Egal(x.Nom,n))) throw Refus("Colonne de contrainte inconnue « " + n + " ».");
                if (a.Genre == "FOREIGN KEY" && a.Vers.Count != 0 && a.Vers.Count != a.Colonnes.Count)
                    throw Refus("La relation exige autant de colonnes parentes que de colonnes locales.");
            }
        }
    }

    // Les expressions restent des tranches du texte original, y compris les littéraux
    // contenant des virgules ou parenthèses. Ne jamais ignorer une clause inconnue.
    sealed class Lecteur {
        readonly string sql;
        readonly List<ConcepteurIndex.Jeton> jetons;
        int i;
        internal Lecteur(string texte) {
            if (String.IsNullOrWhiteSpace(texte) || texte.Contains("\0")) throw Refus("CREATE TABLE attendu.");
            sql = texte;
            jetons = ConcepteurIndex.Jetons(sql).Where(j => j.Type != 'b').ToList();
            if (jetons.Any(j => j.Type == 'e')) throw Refus("Citation ou commentaire non fermé.");
            if (jetons.Any(j => j.Type == 'c')) throw Refus("Les commentaires ne sont pas représentables dans la grille.");
            if (jetons.Any(j => (j.Type == 's' || j.Type == 'i') && sql.IndexOf('\r',j.Debut,j.Fin-j.Debut) >= 0))
                throw Refus("Retour chariot dans une citation que l’éditeur SQL normaliserait.");
        }
        string Ici { get { return i == jetons.Count ? "" : Tranche(i,i+1); } }
        string Tranche(int a, int b) {
            return a == b ? "" : sql.Substring(jetons[a].Debut, jetons[b-1].Fin - jetons[a].Debut);
        }
        bool Prendre(string mot) {
            if (!Egal(Ici,mot)) return false;
            i++;
            return true;
        }
        ArgumentException Inconnu() {
            return Refus("Construction non prise en charge près de « " + (Ici == "" ? "fin du texte" : Ici) + " ».");
        }
        void Exiger(string mot) {
            if (!Prendre(mot)) throw Refus("« " + mot + " » attendu près de « " + Ici + " ».");
        }
        string Nom() {
            if (i == jetons.Count || jetons[i].Type == 'p') throw Inconnu();
            string n = ConcepteurIndex.SansCitation(Ici);
            i++;
            return NomValide(n);
        }
        List<string> Liste() {
            Exiger("(");
            var noms = new List<string>();
            do { noms.Add(Nom()); } while (Prendre(","));
            Exiger(")");
            return noms;
        }
        string Expression() {
            Exiger("(");
            int debut = i, niveau = 1;
            while (i < jetons.Count) {
                if (Ici == ";") throw Inconnu();
                if (Prendre("(")) niveau++;
                else if (Prendre(")")) {
                    if (--niveau == 0) {
                        if (i-1 == debut) throw Refus("Expression vide.");
                        return Tranche(debut,i-1);
                    }
                } else i++;
            }
            throw Refus("Expression sans parenthèse fermante.");
        }
        static readonly string[] Debuts = {"PRIMARY","UNIQUE","NOT","NULL","DEFAULT","CHECK","COLLATE",
            "REFERENCES","CONSTRAINT","GENERATED","AS","FOREIGN","ON","AUTOINCREMENT","DEFERRABLE"};
        bool Fin() { return i == jetons.Count || Ici == "," || Ici == ")"; }
        string Fragment() {
            int debut = i;
            while (!Fin() && !Debuts.Any(m => Egal(m,Ici))) {
                if (Ici == "(") Expression();
                else if (Ici == ";") throw Inconnu();
                else i++;
            }
            return Tranche(debut,i);
        }
        string Action() {
            if (Prendre("CASCADE")) return "CASCADE";
            if (Prendre("RESTRICT")) return "RESTRICT";
            if (Prendre("NO")) { Exiger("ACTION"); return "NO ACTION"; }
            Exiger("SET");
            if (Prendre("NULL")) return "SET NULL";
            Exiger("DEFAULT");
            return "SET DEFAULT";
        }
        void Relation(Clause a) {
            a.Parente = Nom();
            if (Ici == "(") a.Vers = Liste();
            bool suppression = false, maj = false;
            while (Prendre("ON")) {
                if (!suppression && Prendre("DELETE")) { suppression = true; a.Suppression = Action(); }
                else if (!maj && Prendre("UPDATE")) { maj = true; a.Maj = Action(); }
                else throw Inconnu();
            }
            if (Prendre("DEFERRABLE")) {
                Exiger("INITIALLY");
                Exiger("DEFERRED");
                a.Differee = true;
            }
        }
        Clause Contrainte(Colonne x) {
            var a = new Clause();
            if (Prendre("CONSTRAINT")) a.Nom = Nom();
            if (Prendre("PRIMARY")) { Exiger("KEY"); a.Genre = "PRIMARY KEY"; }
            else if (Prendre("UNIQUE")) a.Genre = "UNIQUE";
            else if (Prendre("CHECK")) { a.Genre = "CHECK"; a.Valeur = Expression(); return a; }
            else if (x == null && Prendre("FOREIGN")) { Exiger("KEY"); a.Genre = "FOREIGN KEY"; }
            else if (x == null) throw Inconnu();
            else if (Prendre("REFERENCES")) a.Genre = "FOREIGN KEY";
            else if (Prendre("NOT")) { Exiger("NULL"); a.Genre = "NOT NULL"; return a; }
            else if (Prendre("COLLATE")) { a.Genre = "COLLATE"; a.Valeur = Nom(); return a; }
            else if (Prendre("DEFAULT")) {
                a.Genre = "DEFAULT";
                if (Prendre("NULL")) a.Valeur = Tranche(i-1,i);
                else a.Valeur = Fragment();
                if (a.Valeur == "") throw Refus("Valeur DEFAULT attendue.");
                return a;
            } else if (Egal(Ici,"GENERATED") || Egal(Ici,"AS")) {
                if (Prendre("GENERATED")) Exiger("ALWAYS");
                Exiger("AS");
                a.Valeur = Expression();
                if (Prendre("STORED")) a.Genre = "STORED";
                else { Prendre("VIRTUAL"); a.Genre = "VIRTUAL"; }
                return a;
            } else throw Inconnu();
            if (x == null) a.Colonnes = Liste();
            else a.Colonnes.Add(x.Nom);
            if (a.Genre == "FOREIGN KEY") {
                if (x == null) Exiger("REFERENCES");
                Relation(a);
            } else if (x != null && a.Genre == "PRIMARY KEY") a.Auto = Prendre("AUTOINCREMENT");
            return a;
        }
        internal Definition Lire(string schema) {
            var d = new Definition();
            Exiger("CREATE");
            if ((Prendre("TEMP") || Prendre("TEMPORARY")) && !Egal(schema,"temp"))
                throw Refus("Choisissez le schéma temp pour une table temporaire.");
            Exiger("TABLE");
            d.Nom = Nom();
            if (Prendre(".")) {
                if (!Egal(d.Nom,schema)) throw Refus("Le schéma SQL doit correspondre au schéma sélectionné.");
                d.Nom = Nom();
            }
            NomTable(d.Nom);
            int corps = i;
            Exiger("(");
            do {
                if (new[]{"CONSTRAINT","PRIMARY","FOREIGN","CHECK","UNIQUE"}.Any(m => Egal(m,Ici))) {
                    d.Contraintes.Add(Contrainte(null));
                    continue;
                }
                if (d.Contraintes.Count > 0) throw Inconnu();
                int debut = i;
                var x = new Colonne {Nom = Nom(), Type = Fragment()};
                if (d.Colonnes.Any(y => Egal(y.Nom,x.Nom))) throw Refus("Nom de colonne en double « " + x.Nom + " ».");
                while (!Fin()) {
                    Clause a = Contrainte(x);
                    if (a.Genre != "FOREIGN KEY" && a.Genre != "CHECK" && x.A(a.Genre))
                        throw Refus("Clause répétée « " + a.Genre + " » sur « " + x.Nom + " ».");
                    x.Clauses.Add(a);
                }
                x.Sql = Tranche(debut,i);
                d.Colonnes.Add(x);
            } while (Prendre(","));
            Exiger(")");
            if (Ici != ";" && Ici != "") {
                do {
                    if (!d.Strict && Prendre("STRICT")) d.Strict = true;
                    else if (!d.SansRowid && Prendre("WITHOUT")) { Exiger("ROWID"); d.SansRowid = true; }
                    else throw Inconnu();
                } while (Prendre(","));
            }
            d.Corps = Tranche(corps,i);
            Prendre(";");
            if (i != jetons.Count) throw Refus("Une seule instruction CREATE TABLE est attendue.");
            d.Controler();
            return d;
        }
    }

    internal ConcepteurTable(Connexion c, string demande) {
        baseSql = c;
        schemas = c.Lire("PRAGMA database_list").Select(r => (string)r[1]).ToList();
        if (!schemas.Contains("temp")) schemas.Insert(1,"temp");
        schema = schemas.Find(s => Egal(s,demande));
        if (schema == null) throw Refus("Schéma absent de cette connexion.");
        prefixe = Id(schema) + ".";
        clesActives = c.Lire("PRAGMA foreign_keys").Any(r => (long)r[0] == 1);
    }
    List<object[]> Pragma(string nom, string objet) {
        return baseSql.Lire("PRAGMA " + prefixe + nom + "(" + Id(objet) + ")");
    }
    List<object[]> Catalogue() {
        return baseSql.Lire("SELECT name,sql,type,tbl_name FROM " + prefixe +
            "sqlite_master WHERE sql IS NOT NULL ORDER BY name COLLATE NOCASE");
    }
    static bool Virtuelle(object[] r) {
        return (string)r[2] == "table" && Regex.IsMatch((string)r[1],@"^\s*CREATE\s+VIRTUAL\s+TABLE\b",RegexOptions.IgnoreCase);
    }
    static bool Memes(IEnumerable<string> a, IEnumerable<string> b) {
        return a.Count() == b.Count() && a.Zip(b,Egal).All(v => v);
    }

    void Recouper(Definition d) {
        // Le socle sait lire les colonnes masquées de main. Dans les autres schémas,
        // le repli ne renvoie que les colonnes ordinaires, le CREATE conserve les autres.
        var infos = schema == "main" ? baseSql.InfosColonnes(Id(d.Nom)) : Pragma("table_info",d.Nom);
        bool complet = schema == "main" && N.Version >= 3026000;
        var liste = d.Colonnes.Where(x => complet || !x.Generee).ToList();
        var pk = d.Toutes.FirstOrDefault(a => a.Genre == "PRIMARY KEY");
        if (liste.Count != infos.Count) throw Refus("Nombre de colonnes incohérent.");
        for (int i = 0; i < liste.Count; i++) {
            Colonne x = liste[i];
            object[] r = infos[i];
            int rang = pk == null ? 0 : pk.Colonnes.FindIndex(n => Egal(n,x.Nom))+1;
            if (x.Nom != (string)r[1] || rang != (long)r[5] ||
                (complet && (long)r[6] != (x.A("STORED") ? 3 : x.Generee ? 2 : 0)) ||
                (x.A("NOT NULL") && (long)r[3] == 0) || x.A("DEFAULT") != (r[4] != null))
                throw Refus("Métadonnées incohérentes pour « " + x.Nom + " ».");
        }
        var uniques = d.Toutes.Where(a => a.Genre == "UNIQUE").ToList();
        foreach (var r in Pragma("index_list",d.Nom)) {
            if ((string)r[3] != "u") continue;
            var cles = Pragma("index_xinfo",(string)r[1]).Where(z => (long)z[5] == 1).ToList();
            var noms = cles.Select(z => (string)z[2]).ToList();
            if (!uniques.Any(a => Memes(a.Colonnes,noms)) || cles.Any(z => (long)z[3] != 0))
                throw Refus("Index UNIQUE non représentable « " + r[1] + " ».");
            uniques.RemoveAll(a => Memes(a.Colonnes,noms));
        }
        // SQLite peut fusionner un UNIQUE avec la clé primaire.
        if (uniques.Any(a => pk == null || !Memes(pk.Colonnes,a.Colonnes))) throw Refus("Contrainte UNIQUE incohérente.");
        var relations = d.Toutes.Where(a => a.Genre == "FOREIGN KEY").ToList();
        foreach (var groupe in Pragma("foreign_key_list",d.Nom).GroupBy(r => r[0])) {
            var lignes = groupe.OrderBy(r => (long)r[1]).ToList();
            var r0 = lignes[0];
            var cle = relations.Find(a => Egal(a.Parente,(string)r0[2]) && a.Maj == (string)r0[5] &&
                a.Suppression == (string)r0[6] && Memes(a.Colonnes,lignes.Select(r => (string)r[3])) &&
                Memes(a.Vers,lignes.Where(r => r[4] != null).Select(r => (string)r[4])));
            if (cle == null) throw Refus("Clé étrangère incohérente vers « " + r0[2] + " ».");
            relations.Remove(cle);
        }
        if (relations.Count > 0) throw Refus("Clé étrangère absente du catalogue.");
    }

    Definition Charger(string table, string attendu, Hashtable reponse) {
        NomTable(table);
        var objets = Catalogue();
        var ligne = objets.Find(r => (string)r[2] == "table" && (string)r[0] == table);
        if (ligne == null) throw Refus("Table « " + table + " » introuvable. Actualisez le schéma.");
        if (Virtuelle(ligne) || (schema == "main" && (string)baseSql.InfoTable(table)[2] != "table") ||
            (schema != "main" && objets.Any(r => Virtuelle(r) && table.StartsWith((string)r[0]+"_",StringComparison.OrdinalIgnoreCase))))
            throw Refus("Table virtuelle ou auxiliaire « " + table + " » non modifiable.");
        string sql = (string)ligne[1];
        if (reponse == null && sql != attendu) throw Refus("La définition de « " + table + " » a changé. Rouvrez la table.");
        try {
            var d = new Lecteur(sql).Lire(schema);
            if (d.Nom != table) throw Refus("Nom différent du catalogue.");
            Recouper(d);
            foreach (var x in d.Colonnes) x.Source = x.Nom;
            if (reponse != null) {
                reponse["definition"] = d.Donnees();
                reponse["ancienSql"] = sql;
            }
            return d;
        } catch (ArgumentException e) {
            string raison = "Impossible de modifier « " + table + " ». " + e.Message + " Utilisez le script CREATE existant.";
            if (reponse == null) throw Refus(raison);
            reponse["refus"] = raison;
            reponse["script"] = sql + ";";
            return null;
        }
    }

    static bool Cite(string sql, string nom) {
        return ConcepteurIndex.Jetons(sql).Any(j => (j.Type == 'w' || j.Type == 'i' || j.Type == 's') &&
            Egal(ConcepteurIndex.SansCitation(sql.Substring(j.Debut,j.Fin-j.Debut)),nom));
    }
    string ObstacleSuppression(Definition avant, Colonne x) {
        if (N.Version < 3035000) return "DROP COLUMN exige SQLite 3.35 ou plus";
        foreach (var a in avant.Toutes) {
            if (a.Colonnes.Any(n => Egal(n,x.Nom))) return "colonne utilisée par " + a.Genre;
            if ((a.Genre == "CHECK" || a.Genre == "STORED" || a.Genre == "VIRTUAL") && Cite(a.Valeur,x.Nom))
                return "expression " + a.Genre + " dépendante";
        }
        foreach (var r in Catalogue()) {
            string type = (string)r[2], nom = (string)r[0], sql = (string)r[1];
            if (type == "table") {
                if (!Virtuelle(r) && Cite(sql,avant.Nom) && Pragma("foreign_key_list",nom).Any(f =>
                    Egal((string)f[2],avant.Nom) && Egal(f[4] as string,x.Nom))) return "clé étrangère de « " + nom + " »";
            } else if ((Egal((string)r[3],avant.Nom) || Cite(sql,avant.Nom)) && Cite(sql,x.Nom))
                return "dépendance de « " + nom + " »";
        }
        return null;
    }
    string ObstacleAjout(Colonne x) {
        if (x.A("PRIMARY KEY") || x.A("UNIQUE")) return "ADD COLUMN interdit PRIMARY KEY et UNIQUE";
        if (x.A("STORED")) return "ADD COLUMN interdit une colonne générée STORED";
        var defaut = x.Clauses.Find(a => a.Genre == "DEFAULT");
        bool nul = defaut == null || Egal(defaut.Valeur,"NULL");
        if (!nul && (defaut.Valeur.StartsWith("(") ||
            new[]{"CURRENT_DATE","CURRENT_TIME","CURRENT_TIMESTAMP"}.Any(n => Egal(n,defaut.Valeur))))
            return "ADD COLUMN exige un DEFAULT constant sans parenthèses";
        if (nul && x.A("NOT NULL")) return "ADD COLUMN avec NOT NULL exige un DEFAULT non nul";
        if (!nul && x.A("FOREIGN KEY") && clesActives) return "REFERENCES exige un DEFAULT NULL quand foreign_keys est actif";
        return null;
    }

    // Comparer les noms structurés après renommage. Les expressions libres ne sont
    // jamais réécrites par substitution de texte.
    static string Signature(IEnumerable<Clause> clauses, Definition avant, Definition apres) {
        Func<string,string> cible = n => {
            if (avant == null) return n;
            var x = apres.Colonnes.Find(y => Egal(y.Source,n));
            return x == null ? n : x.Nom;
        };
        return Json.Texte(clauses.Select(a => {
            bool ici = avant != null && Egal(a.Parente,avant.Nom);
            return new object[]{a.Genre,a.Nom,a.Auto,a.Valeur,a.Colonnes.Select(cible),
                ici ? apres.Nom : a.Parente, ici ? a.Vers.Select(cible) : a.Vers, a.Suppression,a.Maj,a.Differee};
        }));
    }
    static bool Change(IEnumerable<Clause> a, IEnumerable<Clause> b, Definition avant, Definition apres) {
        return Signature(a,avant,apres) != Signature(b,null,apres);
    }

    string Plan(Definition avant, Definition apres, List<string> commandes) {
        string alter = "ALTER TABLE " + prefixe + Id(avant.Nom) + " ";
        if (avant.Strict != apres.Strict) return "Changement du mode STRICT.";
        if (avant.SansRowid != apres.SansRowid) return "Changement de WITHOUT ROWID.";
        var restants = avant.Colonnes.Where(x => apres.Colonnes.Any(y => y.Source == x.Nom)).ToList();
        if (!restants.Any(x => !x.Generee)) return "La suppression retirerait la dernière colonne ordinaire.";
        if (!restants.Select(x => x.Nom).SequenceEqual(apres.Colonnes.Take(restants.Count).Select(y => y.Source)))
            return "Réorganisation des colonnes ou insertion avant la fin.";
        foreach (var x in avant.Colonnes.Except(restants)) {
            var motif = ObstacleSuppression(avant,x);
            if (motif != null) return "Suppression de « " + x.Nom + " » impossible par ALTER, " + motif + ".";
            commandes.Add(alter + "DROP COLUMN " + Id(x.Nom) + ";");
        }
        if (Change(avant.Contraintes,apres.Contraintes,avant,apres)) return "Modification des contraintes de table.";
        for (int i = 0; i < restants.Count; i++) {
            Colonne x = restants[i], y = apres.Colonnes[i];
            if (x.Type != y.Type) return "Changement de type de « " + x.Nom + " ».";
            if (Change(x.Clauses,y.Clauses,avant,apres)) return "Modification des contraintes ou de l’expression de « " + x.Nom + " ».";
            if (x.Nom == y.Nom) continue;
            if (N.Version < 3025000) return "Renommage de « " + x.Nom + " ». RENAME COLUMN exige SQLite 3.25 ou plus.";
            if (restants.Skip(i+1).Any(z => Egal(z.Nom,y.Nom))) return "Renommages en conflit vers « " + y.Nom + " ».";
            commandes.Add(alter + "RENAME COLUMN " + Id(x.Nom) + " TO " + Id(y.Nom) + ";");
        }
        foreach (var y in apres.Colonnes.Skip(restants.Count)) {
            var motif = ObstacleAjout(y);
            if (motif != null) return "Ajout de « " + y.Nom + " », " + motif + ".";
            commandes.Add(alter + "ADD COLUMN " + y.Sql + ";");
        }
        if (avant.Nom != apres.Nom) {
            if (Egal(avant.Nom,apres.Nom)) return "Renommage de la table limité à la casse.";
            if (N.Version < 3026000) {
                foreach (var r in Catalogue()) {
                    if (!Cite((string)r[1],avant.Nom)) continue;
                    string type = (string)r[2], nom = (string)r[0];
                    if (N.Version < 3025000 && (type == "view" || type == "trigger"))
                        return "Renommage de la table citée par « " + nom + " » avant SQLite 3.25.";
                    if (!clesActives && type == "table" && !Virtuelle(r) &&
                        Pragma("foreign_key_list",nom).Any(f => Egal((string)f[2],avant.Nom)))
                        return "Renommage avec clé étrangère de « " + nom + " » et foreign_keys inactif avant SQLite 3.26.";
                }
            }
            commandes.Add(alter + "RENAME TO " + Id(apres.Nom) + ";");
        }
        return null;
    }

    static void Associer(Definition avant, Definition apres, string[] sources) {
        if (sources != null && sources.Length != apres.Colonnes.Count) throw Refus("Précisez une source par colonne.");
        var utilisees = new HashSet<string>();
        for (int i = 0; i < apres.Colonnes.Count; i++) {
            var y = apres.Colonnes[i];
            string nom = sources == null ? y.Nom : sources[i];
            if (String.IsNullOrEmpty(nom)) continue;
            var x = avant.Colonnes.Find(a => Egal(a.Nom,nom));
            if (x == null) {
                if (sources != null) throw Refus("Colonne source inconnue « " + nom + " ».");
                continue;
            }
            if (!utilisees.Add(x.Nom)) throw Refus("Source en double « " + x.Nom + " ».");
            y.Source = x.Nom;
        }
        // SQLite accepte parfois un nom entre guillemets doubles devenu introuvable
        // comme littéral. Ne pas laisser un CHECK ou un calcul changer ainsi de sens.
        foreach (var x in avant.Colonnes.Where(x => !apres.Colonnes.Any(y => Egal(x.Nom,y.Nom)))) {
            foreach (var a in apres.Toutes.Where(a => a.Genre == "CHECK" || a.Genre == "VIRTUAL" || a.Genre == "STORED")) {
                if (ConcepteurIndex.Jetons(a.Valeur).Any(j => j.Type == 'i' &&
                    Egal(ConcepteurIndex.SansCitation(a.Valeur.Substring(j.Debut,j.Fin-j.Debut)),x.Nom)))
                    throw Refus("Adaptez l’expression " + a.Genre + " qui cite encore « " + x.Nom + " ».");
            }
        }
    }

    internal string Traiter(string operation, string table, string ancienSql, string sql, string[] sources, bool confirme) {
        var resultat = new Hashtable {{"foreignKeys",clesActives},{"version",N.Version},{"schema",schema}};
        bool ecrire = operation == "appliquer";
        if (ecrire && (baseSql.LectureSeule || !confirme)) throw Refus("Lecture seule ou confirmation manquante.");
        if (baseSql.TransactionOuverte) throw Refus("Terminez la transaction de la base avant de concevoir une table.");
        baseSql.Lire(ecrire ? "BEGIN IMMEDIATE" : "BEGIN");
        try {
            if (operation == "charger") {
                resultat["schemas"] = schemas;
                resultat["collations"] = baseSql.Lire("PRAGMA collation_list").Select(r => r[1]);
                resultat["tables"] = Catalogue().Where(r => (string)r[2] == "table" && !Virtuelle(r) &&
                    !((string)r[0]).StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase)).Select(r => r[0]);
                if (table != null) Charger(table,null,resultat);
            } else {
                Definition avant = table == null ? null : Charger(table,ancienSql,null);
                var d = new Lecteur(sql).Lire(schema);
                if (avant != null) Associer(avant,d,sources);
                string creation = "CREATE TABLE " + prefixe + Id(d.Nom) + " " + d.Corps + ";";
                string essai = avant != null && Egal(table,d.Nom)
                    ? "CREATE TABLE " + prefixe + Id("essai_" + Guid.NewGuid().ToString("N")) + " " + d.Corps : creation;
                // Préparer le texte saisi aussi, avant de remplacer son en-tête.
                if (avant == null && !Egal(schema,"temp") && sql != creation) {
                    using (baseSql.Preparer(sql)) { }
                }
                using (baseSql.Preparer(essai)) { }
                var commandes = new List<string>();
                string motif = null;
                if (avant == null) commandes.Add(creation);
                else {
                    motif = Plan(avant,d,commandes);
                    resultat["supprimees"] = avant.Colonnes.Where(x => !d.Colonnes.Any(y => y.Source == x.Nom && (!y.Generee || x.Generee)))
                        .Select(x => x.Nom);
                }
                if (motif != null) {
                    if (ecrire) throw Refus("Reconstruction nécessaire. " + motif);
                    commandes.Clear();
                    resultat["motif"] = motif;
                    resultat["reconstruction"] = new Hashtable {
                        {"schema",schema},{"table",table},{"nouveauNom",d.Nom == table ? null : d.Nom},{"corps",d.Corps},
                        {"colonnes",d.Colonnes.Where(y => !y.Generee).Select(y =>
                            new Hashtable {{"cible",y.Nom},{"source",y.Source}})}
                    };
                }
                resultat["definition"] = d.Donnees();
                resultat["sql"] = creation;
                resultat["instructions"] = commandes;
                if (ecrire) {
                    if (commandes.Count == 0) throw Refus("Aucun changement à appliquer.");
                    foreach (string commande in commandes)
                        using (var instruction = baseSql.Preparer(commande)) { instruction.Avancer(); }
                    if (avant == null) {
                        var anomalies = Pragma("foreign_key_check",d.Nom);
                        if (anomalies.Count > 0) throw Refus("Échec de la vérification des clés étrangères. Création annulée.");
                        resultat["verificationCles"] = anomalies;
                    }
                    resultat["ok"] = true;
                }
            }
            string json = Json.Texte(resultat);
            baseSql.Lire("COMMIT");
            return json;
        } catch (ErreurSql e) {
            baseSql.AnnulerTransaction();
            if (e.Code == 9) throw;
            string message = e.Message.Contains("already exists") ? "Ce nom existe déjà. " :
                e.Message.Contains("no such column") ? "Colonne inconnue. Vérifiez les expressions CHECK et générées. " :
                e.Message.Contains("CHECK constraint failed") ? "Des lignes existantes ne respectent pas la contrainte CHECK. " :
                e.Message.Contains("foreign key mismatch") ? "Clé étrangère incompatible avec la table parente. " :
                e.Message.Contains("syntax error") ? "Erreur de syntaxe SQL. " : "SQLite refuse la définition. ";
            throw new ErreurSql(e.Code,message + e.Message,e.Position,e.CodeEtendu);
        } catch {
            baseSql.AnnulerTransaction();
            throw;
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

public sealed partial class Session {
    public string EditerDonnees(string table, string action, int plafond, long version,
                                string[] origine, string[] saisies) {
        return Planifier(c => c.EditerDonnees(table,action,plafond,version,origine,saisies))
            .GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    internal string EditerDonnees(string table, string action, int plafond, long version,
                                 string[] origine, string[] saisies) {
        bool lecture = action == "lire" || action == "recharger";
        if (!lecture && action != "ajouter" && action != "modifier" && action != "supprimer")
            throw new ArgumentException("Opération d’édition inconnue.");
        if (!lecture && LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (N.sqlite3_get_autocommit(db) == 0)
            throw new InvalidOperationException("Terminez la transaction ouverte dans cette session avant de continuer.");

        // Une seule tâche et un seul instantané pour le schéma, la ligne et sa relecture.
        var edition = new Edition(this);
        Lire(lecture ? "BEGIN" : "BEGIN IMMEDIATE");
        try {
            edition.Decrire(table);
            string resultat = action == "lire" ? edition.LirePage(plafond)
                : edition.Traiter(action,version,origine,saisies);
            VerifierAnnulation();
            if (edition.Ignorer) AnnulerTransaction();
            else Lire("COMMIT");
            return resultat;
        } catch (ErreurSql e) {
            AnnulerTransaction();
            if (e.Code == 9 || edition.Journal.Count == 0) throw;
            // Une clé étrangère différée peut encore échouer à la validation.
            return Json.Texte(new Hashtable {{"erreur",e.Message},{"code",e.Code},{"journal",edition.Journal}});
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    sealed class Edition {
        internal bool Ignorer;
        readonly Connexion c;
        readonly List<Hashtable> colonnes = new List<Hashtable>();
        readonly List<string> noms = new List<string>();
        readonly List<int> cle = new List<int>();
        internal readonly List<Hashtable> Journal = new List<Hashtable>();
        static readonly CultureInfo Culture = CultureInfo.InvariantCulture;
        string cible, raison, projection;
        long version;

        internal Edition(Connexion connexion) { c = connexion; }

        static string Affinite(string type, bool stricte) {
            string t = type.ToUpperInvariant();
            if (stricte && t == "ANY") return "ANY";
            if (t.Contains("INT")) return "INTEGER";
            if (t.Contains("CHAR") || t.Contains("CLOB") || t.Contains("TEXT")) return "TEXT";
            if (t.Contains("BLOB") || t.Length == 0) return "BLOB";
            if (t.Contains("REAL") || t.Contains("FLOA") || t.Contains("DOUB")) return "REAL";
            return "NUMERIC";
        }

        internal void Decrire(string table) {
            object[] info = c.InfoTable(table);
            if (info == null || (string)info[2] == "view" || table.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("Table utilisateur introuvable.");
            bool sansRowid = (long)info[4] != 0;
            version = (long)c.Lire("PRAGMA main.schema_version")[0][0];
            string id = Identifiant(table);
            cible = "main."+id;
            var primaires = new SortedDictionary<long,int>();
            var declares = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            // L’indice zéro est réservé à l’identité cachée, même pour WITHOUT ROWID.
            noms.Add("NULL");
            foreach (var r in c.InfosColonnes(id)) {
                string nom = (string)r[1], type = (string)r[2];
                declares.Add(nom);
                if ((long)r[6] == 1) continue;
                long rang = (long)r[5];
                if (rang > 0) primaires.Add(rang,noms.Count);
                string affinite = Affinite(type,(long)info[5] != 0);
                colonnes.Add(new Hashtable {
                    {"nom",nom},{"type",type},{"affinite",affinite},{"primaire",rang},{"defaut",r[4]},
                    {"generee",(long)r[6] != 0},{"modifiable",(long)r[6] == 0 && !(type.Length > 0 && affinite == "BLOB")}
                });
                noms.Add(Identifiant(nom));
            }
            if ((string)info[2] != "table")
                raison = "Lecture seule. L’identité des lignes de cette table virtuelle ou auxiliaire n’est pas garantie.";
            else if (sansRowid) {
                cle.AddRange(primaires.Values);
                if (cle.Count == 0) raison = "Lecture seule. Aucune clé primaire accessible.";
            } else {
                foreach (string alias in new[]{"rowid","_rowid_","oid"}) {
                    if (declares.Contains(alias)) continue;
                    noms[0] = Identifiant(alias);
                    cle.Add(0);
                    break;
                }
                // Une vraie INTEGER PRIMARY KEY est encore un alias si les trois noms sont masqués.
                // INTEGER PRIMARY KEY DESC possède au contraire son propre index.
                if (cle.Count == 0 && primaires.Count == 1 &&
                    String.Equals((string)colonnes[primaires[1]-1]["type"],"INTEGER",StringComparison.OrdinalIgnoreCase) &&
                    !c.Lire("PRAGMA main.index_list("+id+")").Exists(r => (string)r[3] == "pk"))
                    cle.Add(primaires[1]);
                if (cle.Count == 0)
                    raison = "Lecture seule. Les trois noms du rowid sont masqués et aucun alias entier ne permet d’identifier la ligne.";
            }
            if (c.LectureSeule) raison = "Base ouverte en lecture seule.";
            else if (raison == null && N.Version < 3035000)
                raison = "Lecture seule. La modification des lignes demande SQLite 3.35 ou plus récent (RETURNING) ; "+
                         "version présente : "+N.VersionTexte+".";
            projection = String.Join(", ",noms);
        }

        // Les préfixes gardent les Int64, les dates textuelles, NULL et les BLOB intacts
        // au passage par JSON, JavaScript et les deux versions de PowerShell.
        static string Encoder(object valeur) {
            if (valeur == null) return "n";
            if (valeur is byte[]) return "b"+Convert.ToBase64String((byte[])valeur);
            if (valeur is long) return "i"+((long)valeur).ToString(Culture);
            if (valeur is double) return "r"+((double)valeur).ToString("R",Culture);
            return "s"+(string)valeur;
        }

        static object Decoder(string valeur) {
            if (valeur == "n") return null;
            if (!String.IsNullOrEmpty(valeur)) {
                string contenu = valeur.Substring(1);
                switch (valeur[0]) {
                    case 'b': return Convert.FromBase64String(contenu);
                    case 'i': return Int64.Parse(contenu,Culture);
                    case 'r': return Double.Parse(contenu,NumberStyles.Float,Culture);
                    case 's': return contenu;
                }
            }
            throw new ArgumentException("Valeur d’origine invalide.");
        }

        static object Convertir(string saisie, string affinite) {
            if (saisie == "n") return null;
            if (String.IsNullOrEmpty(saisie) || saisie[0] != 's')
                throw new ArgumentException("Texte ou NULL attendu.");
            string texte = saisie.Substring(1);
            if (affinite == "TEXT" || affinite == "BLOB" || affinite == "ANY" || texte.Contains("\0")) return texte;
            long entier;
            double reel;
            if (affinite != "REAL" && Int64.TryParse(texte,NumberStyles.Integer,Culture,out entier)) return entier;
            if (Double.TryParse(texte,NumberStyles.Float,Culture,out reel) &&
                !Double.IsNaN(reel) && !Double.IsInfinity(reel)) return reel;
            return texte;
        }

        Instruction Preparer(string sql, List<object> parametres) {
            Journal.Add(new Hashtable {{"sql",sql},{"valeurs",parametres}});
            var st = c.Preparer(sql);
            try {
                for (int i=0;i<parametres.Count;i++) st.Lier(i+1,parametres[i]);
                return st;
            } catch { st.Dispose(); throw; }
        }

        string[] Ligne(Instruction st) {
            var ligne = new string[noms.Count];
            for (int i=0;i<ligne.Length;i++) ligne[i] = Encoder(st.LireColonne(i));
            return ligne;
        }

        internal string LirePage(int plafond) {
            if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
            var b = new StringBuilder("{\"lignes\":[");
            using (var st = Preparer("SELECT "+projection+" FROM "+cible+" LIMIT ?",new List<object>{plafond})) {
                bool debut = true;
                while (st.Avancer()) {
                    if (!debut) b.Append(',');
                    debut = false;
                    Json.Ajouter(b,Ligne(st));
                    if (b.Length > 32*1024*1024) throw new ArgumentException("Résultat trop volumineux. Réduisez le plafond.");
                }
            }
            b.Append("],\"colonnes\":").Append(Json.Texte(colonnes));
            b.Append(",\"raison\":").Append(Json.Texte(raison));
            b.Append(",\"identite\":").Append(Json.Texte(cle.ConvertAll(i => i == 0 ? "rowid" : (string)colonnes[i-1]["nom"])));
            b.Append(",\"version\":").Append(version);
            return b.Append(",\"journal\":").Append(Json.Texte(Journal)).Append('}').ToString();
        }

        string Filtre(string[] origine, List<object> valeurs, bool verifier) {
            if (origine == null || origine.Length != noms.Count) throw new ArgumentException("Ligne d’origine incomplète.");
            var tests = new List<string>();
            foreach (int i in cle) {
                tests.Add(noms[i]+" IS ?");
                valeurs.Add(Decoder(origine[i]));
            }
            // Une collation NOCASE ne doit pas masquer un changement de casse.
            if (verifier) {
                for (int i=1;i<noms.Count;i++) {
                    tests.Add(noms[i]+" COLLATE BINARY IS ?");
                    valeurs.Add(Decoder(origine[i]));
                }
            }
            return " WHERE "+String.Join(" AND ",tests);
        }

        string[] Relire(string[] origine) {
            var valeurs = new List<object>();
            string sql = "SELECT "+projection+" FROM "+cible+Filtre(origine,valeurs,false);
            using (var st = Preparer(sql,valeurs)) {
                if (!st.Avancer()) return null;
                string[] ligne = Ligne(st);
                if (st.Avancer()) throw new InvalidOperationException("Identité ambiguë.");
                return ligne;
            }
        }

        internal string Traiter(string action, long attendue, string[] origine, string[] saisies) {
            if (raison != null) throw new InvalidOperationException(raison);
            if (attendue != version) throw new InvalidOperationException("Le schéma a changé. Actualisez la grille.");
            var resultat = new Hashtable {{"journal",Journal}};
            if (action == "recharger") {
                resultat["ligne"] = Relire(origine);
                return Json.Texte(resultat);
            }
            bool ajout = action == "ajouter", suppression = action == "supprimer";
            var valeurs = new List<object>();
            string sql;
            if (suppression) sql = "DELETE FROM "+cible;
            else {
                if (saisies == null || saisies.Length != colonnes.Count ||
                    (!ajout && (origine == null || origine.Length != noms.Count)))
                    throw new ArgumentException("Ligne incomplète.");
                var champs = new List<string>();
                for (int i=0;i<colonnes.Count;i++) {
                    if (saisies[i] == "-") continue;
                    if (!(bool)colonnes[i]["modifiable"] || (!ajout && Decoder(origine[i+1]) is byte[]))
                        throw new ArgumentException("Colonne générée ou BLOB en lecture seule.");
                    champs.Add(noms[i+1]);
                    valeurs.Add(Convertir(saisies[i],(string)colonnes[i]["affinite"]));
                }
                if (ajout) sql = "INSERT OR ABORT INTO "+cible+(champs.Count == 0 ? " DEFAULT VALUES" :
                    " ("+String.Join(", ",champs)+") VALUES ("+String.Join(", ",champs.ConvertAll(x => "?"))+")");
                else {
                    if (champs.Count == 0) throw new ArgumentException("Aucune modification.");
                    sql = "UPDATE OR ABORT "+cible+" SET "+String.Join(", ",champs.ConvertAll(x => x+" = ?"));
                }
            }
            if (!ajout) sql += Filtre(origine,valeurs,true);
            if (!suppression) sql += " RETURNING "+projection;
            string[] retour = null;
            using (var st = Preparer(sql,valeurs)) {
                while (st.Avancer()) {
                    if (retour != null || suppression) throw new InvalidOperationException("Résultat d’écriture inattendu.");
                    retour = Ligne(st);
                }
            }
            int touchees = N.sqlite3_changes(c.db);
            if (touchees == 0) {
                // RAISE(IGNORE) peut avoir déjà produit des effets dans un déclencheur.
                Ignorer = true;
                resultat[ajout ? "erreur" : "conflit"] = ajout ? "Insertion ignorée." :
                    "La ligne a changé ou a disparu. Rechargez-la pour consulter sa version actuelle.";
            } else {
                if (touchees != 1) throw new InvalidOperationException("Nombre de lignes modifiées inattendu.");
                // RETURNING précède les déclencheurs AFTER. Relire avant la validation.
                if (!suppression) resultat["ligne"] = Relire(retour);
            }
            return Json.Texte(resultat);
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Globalization;
using System.IO;
using System.Text;

public sealed class ExportCsvJointures {
    readonly string sql;
    readonly object[] valeurs;
    readonly char separateur;
    readonly Encoding encodage;
    public string JeuCaracteres { get { return encodage.WebName; } }
    public bool Commence { get; private set; }

    internal ExportCsvJointures(string sql, object[] valeurs, string separateur, bool bom, string encodage = "utf8") {
        if (separateur == null || separateur.Length != 1 || Char.IsSurrogate(separateur[0]) ||
            separateur[0] == '"' || (Char.IsControl(separateur[0]) && separateur[0] != '\t'))
            throw new ArgumentException("Choisissez un séparateur CSV d’un caractère, distinct des guillemets et des fins de ligne.");
        this.sql = sql;
        this.valeurs = valeurs;
        this.separateur = separateur[0];
        switch (encodage) {
            case "utf8": this.encodage = new UTF8Encoding(bom); break;
            case "utf16le": this.encodage = new UnicodeEncoding(false,bom); break;
            default: throw new ArgumentException("Encodage CSV inconnu.");
        }
    }

    internal void Verifier(Connexion c) { c.VerifierRequeteJointures(sql,valeurs); }

    internal string Ecrire(Connexion c, Stream destination) {
        c.EcrireCsvJointures(sql,valeurs,destination,separateur,encodage,() => Commence = true);
        return null;
    }
}

public sealed partial class Connexion {
    internal void EcrireCsvJointures(string sql, object[] valeurs, Stream destination,
                                    char separateur, Encoding encodage, Action commencer) {
        IntPtr instruction = PreparerLectureJointures(sql,valeurs);
        try {
            int colonnes = N.sqlite3_column_count(instruction);
            int code = N.sqlite3_step(instruction);
            if (code != 100 && code != 101) Verifier(code,0);

            commencer();
            var sortie = new StreamWriter(destination,encodage,32768,true);
            sortie.NewLine = "\r\n";
            for (int i = 0; i < colonnes; i++) {
                if (i > 0) sortie.Write(separateur);
                EcrireChampJointures(sortie,N.PtrToStr(N.sqlite3_column_name(instruction,i)),separateur);
            }
            sortie.WriteLine();
            while (code == 100) {
                VerifierAnnulation();
                for (int i = 0; i < colonnes; i++) {
                    if (i > 0) sortie.Write(separateur);
                    object valeur = Colonne(instruction,i);
                    if (valeur is byte[]) valeur = Convert.ToBase64String((byte[])valeur);
                    if (valeur is double) valeur = ((double)valeur).ToString("R",CultureInfo.InvariantCulture);
                    EcrireChampJointures(sortie,Convert.ToString(valeur,CultureInfo.InvariantCulture),separateur);
                }
                sortie.WriteLine();
                code = N.sqlite3_step(instruction);
                if (code != 100 && code != 101) Verifier(code,0);
            }
            // Seul le succès vide le dernier tampon.
            sortie.Flush();
        } finally { N.sqlite3_finalize(instruction); }
    }

    static void EcrireChampJointures(TextWriter sortie, string texte, char separateur) {
        if (texte.IndexOf(separateur) < 0 && texte.IndexOf('"') < 0 &&
            texte.IndexOf('\r') < 0 && texte.IndexOf('\n') < 0) {
            sortie.Write(texte);
            return;
        }
        sortie.Write('"');
        foreach (char c in texte) {
            if (c == '"') sortie.Write('"');
            sortie.Write(c);
        }
        sortie.Write('"');
    }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

internal sealed class OptionsImportCsv {
    public readonly string Encodage, Separateur, Table, Mode, Conflit;
    public readonly bool SansEntete, DatesFrancaises, ChaineVide, NormaliserNoms, RetirerAccents;
    public readonly bool Strict, AvecId, ViderAvant, RemplacerTable;
    public readonly bool VirguleDecimale;
    public readonly int ColonneCle;
    public readonly string[] Noms, Types, Correspondance;

    public OptionsImportCsv(IDictionary d) {
        Encodage = Choix(d, "encodage", "Auto", "UTF-8", "UTF-16", "UTF-16 LE", "UTF-16 BE", "Windows-1252");
        Separateur = LireSeparateur(Texte(d["separateur"]));
        Mode = Choix(d, "mode", "Creer", "Ajouter");
        Conflit = Choix(d, "conflit", "ToutImporter", "Arreter", "Ignorer", "Remplacer");
        Table = Texte(d["table"]);
        SansEntete = Bool(d, "sansEntete");
        DatesFrancaises = Bool(d, "datesFrancaises");
        ChaineVide = Bool(d, "chaineVide");
        RetirerAccents = Bool(d, "retirerAccents");
        NormaliserNoms = Bool(d, "normaliserNoms") || RetirerAccents;
        Strict = Bool(d, "strict");
        AvecId = Bool(d, "avecId");
        ViderAvant = Bool(d, "viderAvant");
        RemplacerTable = Bool(d, "remplacerTable");
        string decimalChoisi = Choix(d, "separateurDecimal", "", "Virgule", "Point", ",", ".");
        VirguleDecimale = decimalChoisi == ""
            ? d["virguleDecimale"] == null || Bool(d, "virguleDecimale")
            : decimalChoisi == "Virgule" || decimalChoisi == ",";
        if (d["colonneCle"] != null) {
            if (!(d["colonneCle"] is long || d["colonneCle"] is int))
                throw new ArgumentException("Indice entier attendu pour la clé primaire.");
            ColonneCle = Convert.ToInt32(d["colonneCle"]);
        }
        Noms = Liste(d["noms"]);
        Types = Liste(d["types"]);
        Correspondance = Liste(d["correspondance"]);
    }

    static string LireSeparateur(string choix) {
        if (String.IsNullOrEmpty(choix) || String.Equals(choix, "Auto", StringComparison.OrdinalIgnoreCase))
            return "Auto";
        if (String.Equals(choix, "Tabulation", StringComparison.OrdinalIgnoreCase)) return "\t";
        if (choix.Length == 1 && !"\0\r\n\"".Contains(choix) && !Char.IsSurrogate(choix[0])) return choix;
        throw new ArgumentException("Indiquez un seul caractère valide comme séparateur de champs.");
    }

    static string Texte(object valeur) {
        if (valeur != null && !(valeur is string)) throw new ArgumentException("Texte attendu dans les options CSV.");
        return (string)valeur;
    }

    static string Choix(IDictionary d, string cle, params string[] valeurs) {
        string choix = Texte(d[cle]);
        if (String.IsNullOrEmpty(choix)) return valeurs[0];
        foreach (string valeur in valeurs)
            if (String.Equals(choix, valeur, StringComparison.OrdinalIgnoreCase)) return valeur;
        throw new ArgumentException("Valeur CSV inconnue pour « " + cle + " ».");
    }

    static bool Bool(IDictionary d, string cle) {
        object valeur = d[cle];
        if (valeur == null) return false;
        if (!(valeur is bool)) throw new ArgumentException("Booléen attendu pour « " + cle + " ».");
        return (bool)valeur;
    }

    static string[] Liste(object valeur) {
        if (valeur == null) return null;
        var liste = valeur as IList;
        if (liste == null) throw new ArgumentException("Tableau attendu dans les options CSV.");
        return liste.Cast<object>().Select(Texte).ToArray();
    }
}

internal sealed class ApercuImportCsv {
    public readonly char Separateur;
    public readonly bool Virgule;
    public readonly string[] Entetes, Noms, Types;
    public readonly bool[] Alimentees;
    public bool Tronque { get; private set; }
    public readonly List<string[]> Lignes = new List<string[]>();
    public readonly List<Hashtable> Anomalies = new List<Hashtable>();
    public readonly List<Hashtable> NomsRepli = new List<Hashtable>();

    public ApercuImportCsv(SourceCsv source, OptionsImportCsv o, Action verifier) {
        Separateur = o.Separateur == "Auto" ? source.DetecterSeparateur(verifier) : o.Separateur[0];
        Virgule = o.VirguleDecimale;
        using (var csv = source.Lire(Separateur, verifier, false)) {
            if (!csv.Suivant()) throw new ArgumentException("Le fichier CSV est vide.");
            if (!o.SansEntete && csv.Erreur != null)
                throw new ArgumentException("En-tête CSV invalide : " + csv.Erreur);
            Entetes = csv.Champs.ToArray();
            if (o.SansEntete)
                for (int i = 0; i < Entetes.Length; i++) Entetes[i] = "Colonne " + (i + 1);
            var types = new int[Entetes.Length];
            Alimentees = new bool[Entetes.Length];
            int budget = 2 * 1024 * 1024;
            int cellules = 100000;
            for (int i = 0; i < 100 && (i == 0 && o.SansEntete || csv.Suivant()); i++) {
                string erreur = ErreurLigne(csv, Entetes.Length);
                if (erreur != null) Anomalies.Add(new Hashtable { {"ligne", csv.Numero}, {"motif", erreur} });
                else {
                    for (int j = 0; j < Entetes.Length; j++) {
                        string valeur = csv.Champs[j];
                        Alimentees[j] |= valeur.Length > 0;
                        types[j] = Math.Max(types[j], ValeurImportCsv.Type(valeur, Virgule, o.ChaineVide));
                    }
                }
                int afficher = Math.Min(csv.Champs.Count, cellules);
                var valeurs = new string[afficher];
                cellules -= afficher;
                Tronque |= afficher != csv.Champs.Count;
                for (int j = 0; j < afficher; j++) {
                    string valeur = csv.Champs[j];
                    int limite = Math.Min(1024, budget);
                    valeurs[j] = valeur.Length <= limite ? valeur : valeur.Substring(0, limite) + "…";
                    budget -= Math.Min(limite, valeur.Length);
                    Tronque |= valeur.Length > limite;
                }
                Lignes.Add(valeurs);
            }
            Noms = ProposerNoms(o);
            Types = types.Select(type => type == 1 ? "INTEGER" : type == 2 ? "REAL" : "TEXT").ToArray();
        }
    }

    string[] ProposerNoms(OptionsImportCsv o) {
        var noms = new string[Entetes.Length];
        var reserves = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < noms.Length; i++) {
            string nom = o.SansEntete ? "" : Entetes[i];
            if (o.NormaliserNoms) nom = Nom(nom, o.RetirerAccents);
            noms[i] = nom;
            if (nom.Length > 0 && !nom.Contains("\0")) reserves.Add(Connexion.CleNomCsv(nom));
        }

        var suffixes = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < noms.Length; i++) {
            string nom = noms[i];
            string motif;
            string repli;
            string cle = Connexion.CleNomCsv(nom);
            int suffixe;
            bool nomValide = nom.Length > 0 && !nom.Contains("\0");
            if (!nomValide) {
                motif = o.SansEntete ? "En-tête absent" : nom.Length == 0 ? "Nom vide" : "Nom invalide";
                repli = nom = "colonne_" + (i + 1);
                suffixe = 2;
            } else {
                if (!suffixes.TryGetValue(cle, out suffixe)) {
                    suffixes.Add(cle, 2);
                    continue;
                }
                motif = "Nom en double";
                repli = nom + "_" + suffixe++;
            }
            while (!reserves.Add(Connexion.CleNomCsv(repli))) repli = nom + "_" + suffixe++;
            if (nomValide) suffixes[cle] = suffixe;
            noms[i] = repli;
            NomsRepli.Add(new Hashtable { {"colonne", i + 1}, {"nom", repli}, {"motif", motif} });
        }
        return noms;
    }

    public static string ErreurLigne(LecteurCsv csv, int largeur) {
        if (csv.Erreur != null) return csv.Erreur;
        if (csv.Champs.Count == largeur) return null;
        return String.Format(CultureInfo.InvariantCulture, "{0} colonne(s) lue(s), {1} attendue(s).", csv.Champs.Count, largeur);
    }

    public static string SansAccents(string valeur) {
        var b = new StringBuilder();
        foreach (char c in valeur.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) b.Append(c);
        return b.ToString().Normalize(NormalizationForm.FormC);
    }

    public static string Nom(string valeur, bool retirerAccents) {
        if (retirerAccents) valeur = SansAccents(valeur);
        var b = new StringBuilder();
        foreach (char c in valeur.Trim()) b.Append(Char.IsLetterOrDigit(c) || c == '_' ? c : '_');
        return b.ToString();
    }

    public string JsonApercu(SourceCsv source, string nomFichier, OptionsImportCsv o) {
        string table = Nom(Path.GetFileNameWithoutExtension(nomFichier), o.RetirerAccents);
        if (String.IsNullOrEmpty(table) || table.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            table = "Import_CSV";
        return Json.Texte(new Hashtable {
            {"encodage", source.NomEncodage}, {"separateur", Separateur.ToString()}, {"taille", source.Taille},
            {"virguleDecimale", Virgule}, {"table", table}, {"entetes", Entetes}, {"noms", Noms}, {"nomsRepli", NomsRepli},
            {"types", Types}, {"lignes", Lignes}, {"anomalies", Anomalies}, {"tronque", Tronque}
        });
    }
}

internal static class ValeurImportCsv {
    static readonly CultureInfo Invariant = CultureInfo.InvariantCulture;
    static readonly NumberFormatInfo Francais = CultureInfo.GetCultureInfo("fr-FR").NumberFormat;

    static bool Reel(string texte, bool virgule, out double nombre) {
        return Double.TryParse(texte, NumberStyles.Float, virgule && texte.IndexOf(',') >= 0 ? Francais : Invariant.NumberFormat, out nombre)
            && !Double.IsNaN(nombre) && !Double.IsInfinity(nombre);
    }

    static bool ZeroInitial(string texte) {
        texte = texte.Trim();
        int i = texte.Length > 0 && (texte[0] == '-' || texte[0] == '+') ? 1 : 0;
        return texte.Length > i + 1 && texte[i] == '0' && texte[i + 1] >= '0' && texte[i + 1] <= '9';
    }

    public static int Type(string texte, bool virgule, bool chaineVide) {
        if (texte.Length == 0 && !chaineVide) return 0;
        if (ZeroInitial(texte)) return 3;
        long entier;
        if (Int64.TryParse(texte, NumberStyles.Integer, Invariant, out entier)) return 1;
        double reel;
        // Préserver les entiers trop grands au lieu de les convertir en flottants.
        if (texte.IndexOfAny(new[] { '.', ',', 'e', 'E' }) >= 0 && Reel(texte, virgule, out reel)) return 2;
        return 3;
    }

    public static bool Convertir(string texte, string type, bool virgule, OptionsImportCsv o, out object valeur) {
        valeur = texte;
        if (texte.Length == 0 && !o.ChaineVide) { valeur = null; return true; }
        DateTime date;
        if (o.DatesFrancaises && texte.Length == 10 && texte[2] == '/' && texte[5] == '/' &&
            DateTime.TryParseExact(texte, "dd/MM/yyyy", Invariant, DateTimeStyles.None, out date))
            valeur = date.ToString("yyyy-MM-dd", Invariant);
        if (type == "TEXT" || type == "ANY" || type == "LIBRE") return true;
        if (type == "BLOB") return false;
        long entier;
        if (type != "REAL" && Int64.TryParse(texte, NumberStyles.Integer, Invariant, out entier)) {
            valeur = entier;
            return true;
        }
        double reel;
        if ((type == "REAL" || type == "NUMERIC") && Reel(texte, virgule, out reel)) {
            valeur = reel;
            return true;
        }
        return type == "NUMERIC";
    }
}

internal sealed class DestinationImportCsv {
    public string Table, Creation, Insertion;
    public bool Remplacement;
    public string[] Noms, Types, Correspondance;
    public int[] Indices;
    public readonly List<string> Alertes = new List<string>();

    public string JsonPlan() {
        return Json.Texte(new Hashtable {
            {"table", Table}, {"creation", Creation}, {"remplacement", Remplacement},
            {"correspondance", Correspondance}, {"alertes", Alertes}
        });
    }
}

public sealed partial class Connexion {
    // SQLite compare les identifiants en ignorant la casse ASCII uniquement.
    internal static string CleNomCsv(string nom) {
        var b = new StringBuilder(nom.Length);
        foreach (char c in nom) b.Append(c >= 'A' && c <= 'Z' ? (char)(c + 'a' - 'A') : c);
        return b.ToString();
    }

    static string CiterCsv(string nom) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0"))
            throw new ArgumentException("Nom de table ou de colonne vide ou invalide.");
        return "\"" + nom.Replace("\"", "\"\"") + "\"";
    }

    internal string TablesCsv() {
        List<object[]> tables = N.Version >= 3037000
            ? Lire("PRAGMA main.table_list").Where(r => (string)r[2] == "table" || (string)r[2] == "virtual").Select(r => new[] { r[1] }).ToList()
            : Lire("SELECT name FROM main.sqlite_master WHERE type='table'");
        return Json.Texte(tables.Select(r => (string)r[0])
            .Where(n => !n.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)).OrderBy(n => n).ToArray());
    }

    internal DestinationImportCsv PlanCsv(ApercuImportCsv a, OptionsImportCsv o) {
        var p = new DestinationImportCsv { Table = o.Table };
        string cible = "main." + CiterCsv(o.Table);
        if (o.Table.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Ce nom de table est réservé à SQLite.");

        string nature = null;
        using (var rechercher = Preparer("SELECT type FROM main.sqlite_master WHERE name=? COLLATE NOCASE AND type IN ('table','view')")) {
            rechercher.Lier(1, o.Table);
            if (rechercher.Avancer()) nature = (string)rechercher.LireColonne(0);
        }
        if (o.Mode == "Creer") {
            if (nature == "view") throw new ArgumentException("Une vue utilise déjà ce nom.");
            p.Remplacement = nature != null;
            if (p.Remplacement) p.Alertes.Add("Une table utilise déjà ce nom.");
            PreparerCreationCsv(a, o, p, cible);
        } else {
            if (nature != "table") throw new ArgumentException("La table à remplir est introuvable.");
            PreparerAjoutCsv(a, o, p);
        }

        string tactique = o.Conflit == "Ignorer" ? "OR IGNORE " :
            o.Conflit == "Remplacer" ? "OR REPLACE " : "OR ABORT ";
        string insertion = "INSERT " + tactique + "INTO " + cible;
        p.Insertion = p.Noms.Length == 0 ? insertion + " DEFAULT VALUES" :
            insertion + " (" + String.Join(", ", p.Noms.Select(CiterCsv)) + ") VALUES (" +
            String.Join(", ", Enumerable.Repeat("?", p.Noms.Length)) + ")";
        return p;
    }

    static void PreparerCreationCsv(ApercuImportCsv a, OptionsImportCsv o, DestinationImportCsv p, string cible) {
        p.Noms = o.Noms ?? a.Noms;
        p.Types = o.Types ?? a.Types;
        p.Indices = Enumerable.Range(0, a.Entetes.Length).ToArray();
        if (p.Noms.Length != a.Entetes.Length || p.Types.Length != a.Entetes.Length)
            throw new ArgumentException("Donnez un nom et un type pour chaque colonne du CSV.");
        if (o.ColonneCle < 0 || o.ColonneCle > p.Noms.Length || o.AvecId && o.ColonneCle > 0)
            throw new ArgumentException("Le choix de clé primaire est invalide.");
        if (o.Strict && N.Version < 3037000)
            throw new ArgumentException("Les tables STRICT exigent SQLite 3.37 ou plus récent.");
        var definitions = new List<string>();
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        if (o.AvecId) {
            definitions.Add("\"id\" INTEGER PRIMARY KEY");
            utilises.Add("id");
        }
        for (int i = 0; i < p.Noms.Length; i++) {
            string cite = CiterCsv(p.Noms[i]);
            if (!utilises.Add(CleNomCsv(p.Noms[i]))) throw new ArgumentException("Nom de colonne utilisé plusieurs fois : " + p.Noms[i]);
            string type = p.Types[i];
            if (type != "INTEGER" && type != "REAL" && type != "TEXT" && type != "ANY")
                throw new ArgumentException("Type de création inconnu. Choisissez INTEGER, REAL, TEXT ou ANY.");
            if (!o.Strict && type == "ANY")
                throw new ArgumentException("Le type ANY est proposé pour les tables STRICT.");
            string cle = o.ColonneCle == i + 1 ? " NOT NULL PRIMARY KEY" : "";
            definitions.Add(cite + " " + type + cle);
        }
        p.Creation = "CREATE TABLE " + cible + " (\n  " + String.Join(",\n  ", definitions) + "\n)" + (o.Strict ? " STRICT" : "") + ";";
    }

    void PreparerAjoutCsv(ApercuImportCsv a, OptionsImportCsv o, DestinationImportCsv p) {
        string argument = "(" + CiterCsv(o.Table) + ")";
        bool strict = N.Version >= 3037000 &&
            Lire("PRAGMA main.table_list" + argument).Any(r => (long)r[5] != 0);
        var colonnes = Lire("PRAGMA main.table_xinfo" + argument);
        if (colonnes.Count == 0) colonnes = Lire("PRAGMA main.table_info" + argument);
        var ecrites = colonnes.Where(r => r.Length == 6 || (long)r[6] == 0).ToArray();
        p.Correspondance = o.Correspondance ?? CorrespondanceCsv(a.Entetes, ecrites);
        if (p.Correspondance.Length != a.Entetes.Length)
            throw new ArgumentException("Donnez une destination ou ignorez chaque colonne CSV.");
        var noms = new List<string>();
        var types = new List<string>();
        var indices = new List<int>();
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < p.Correspondance.Length; i++) {
            if (String.IsNullOrEmpty(p.Correspondance[i])) continue;
            string cle = CleNomCsv(p.Correspondance[i]);
            var col = ecrites.FirstOrDefault(r => CleNomCsv((string)r[1]) == cle);
            if (col == null) throw new ArgumentException("Colonne de destination non modifiable ou introuvable : " + p.Correspondance[i]);
            if (!utilises.Add(cle)) throw new ArgumentException("Une colonne de destination est associée plusieurs fois : " + col[1]);
            string type = AffiniteCsv((string)col[2], strict);
            string declare = (string)col[2];
            string propose = a.Types[i];
            bool incompatible = type == "BLOB" || type == "INTEGER" && propose != "INTEGER" ||
                (type == "REAL" || type == "NUMERIC") && propose == "TEXT";
            if (incompatible && a.Alimentees[i])
                p.Alertes.Add(a.Entetes[i] + " (" + propose + ") → " + col[1] + " (" + declare + "). Vérifiez les valeurs.");
            noms.Add((string)col[1]);
            types.Add(type);
            indices.Add(i);
        }
        foreach (var col in ecrites)
            if ((long)col[3] != 0 && col[4] == null && !utilises.Contains(CleNomCsv((string)col[1])))
                p.Alertes.Add("Aucune valeur ni valeur par défaut pour la colonne obligatoire « " + col[1] + " ».");
        p.Noms = noms.ToArray();
        p.Types = types.ToArray();
        p.Indices = indices.ToArray();
    }

    internal string ColonnesCsv(string table) {
        string argument = "(" + CiterCsv(table) + ")";
        var colonnes = Lire("PRAGMA main.table_xinfo" + argument);
        if (colonnes.Count == 0) colonnes = Lire("PRAGMA main.table_info" + argument);
        return Json.Texte(colonnes.Where(r => r.Length == 6 || (long)r[6] == 0)
            .Select(r => new Hashtable { {"nom", r[1]}, {"type", r[2]} }));
    }

    static string[] CorrespondanceCsv(string[] entetes, object[][] colonnes) {
        var resultat = new string[entetes.Length];
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        var noms = colonnes.Select(r => (string)r[1]).ToDictionary(CleNomCsv, StringComparer.Ordinal);
        for (int i = 0; i < entetes.Length; i++) {
            string cle = CleNomCsv(entetes[i]);
            string nom;
            if (noms.TryGetValue(cle, out nom) && utilises.Add(cle)) resultat[i] = nom;
        }
        Func<string, string>[] normalisations = {
            s => s, ApercuImportCsv.SansAccents, s => ApercuImportCsv.Nom(s, true)
        };
        foreach (var normaliser in normalisations) {
            for (int i = 0; i < entetes.Length; i++) {
                if (resultat[i] != null) continue;
                string entete = entetes[i].Trim();
                string cle = normaliser(entete);
                var candidats = noms.Values.Where(n =>
                    String.Equals(normaliser(n), cle, StringComparison.OrdinalIgnoreCase)).ToArray();
                if (candidats.Length == 1 && utilises.Add(CleNomCsv(candidats[0]))) resultat[i] = candidats[0];
            }
        }
        return resultat;
    }

    static string AffiniteCsv(string type, bool strict) {
        type = type.ToUpperInvariant();
        if (strict) return type == "INT" ? "INTEGER" : type;
        if (type.Contains("INT")) return "INTEGER";
        if (type.Contains("CHAR") || type.Contains("CLOB") || type.Contains("TEXT")) return "TEXT";
        if (type == "" || type.Contains("BLOB")) return "LIBRE";
        if (type.Contains("REAL") || type.Contains("FLOA") || type.Contains("DOUB")) return "REAL";
        return "NUMERIC";
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Runtime.InteropServices;

public sealed partial class Connexion {
    static class NatifJointures {
        [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
        internal static extern int sqlite3_stmt_readonly(IntPtr instruction);
        [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
        internal static extern IntPtr sqlite3_expanded_sql(IntPtr instruction);
        [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
        internal static extern void sqlite3_free(IntPtr adresse);
    }

    public static string CapacitesJointures() {
        using (var c = new Connexion(":memory:",false,true)) {
            return Json.Texte(new Hashtable {
                {"sqlite",N.VersionAffichee},
                {"right",c.SonderJointure("RIGHT",1,2)},
                {"full",c.SonderJointure("FULL",2,3)}
            });
        }
    }

    internal string CompterJointure(string gauche, string droite, string[] clesG, string[] clesD,
                                    Func<bool> arret) {
        if (clesG == null || clesD == null || clesG.Length == 0 || clesG.Length != clesD.Length)
            throw new ArgumentException("Paires de colonnes invalides.");
        string g = "main." + Identifiant(gauche) + " AS g";
        string d = "main." + Identifiant(droite) + " AS d";
        string[] tests = new string[clesG.Length];
        for (int i = 0; i < tests.Length; i++)
            tests[i] = "g." + Identifiant(clesG[i]) + " = d." + Identifiant(clesD[i]);
        string condition = String.Join(" AND ",tests);
        // Une seule lecture cohérente, même sans RIGHT ni FULL. Garder l’ordre des
        // opérandes pour la collation. Une égalité vraie exclut les clés NULL.
        string sql = "SELECT (SELECT count(*) FROM " + g + " JOIN " + d + " ON " + condition +
            "), (SELECT count(*) FROM " + g + " LEFT JOIN " + d + " ON " + condition +
            " WHERE d." + Identifiant(clesD[0]) + " IS NULL), (SELECT count(*) FROM " + d +
            " LEFT JOIN " + g + " ON " + condition + " WHERE g." + Identifiant(clesG[0]) + " IS NULL)";
        var chrono = System.Diagnostics.Stopwatch.StartNew();
        SqProgressCb limiter = delegate { return annule || arret() || chrono.ElapsedMilliseconds >= 5000 ? 1 : 0; };
        // SQLite ne rappelle pas la progression pendant l’attente d’un verrou.
        int attente = Convert.ToInt32(Lire("PRAGMA busy_timeout")[0][0]);
        if (attente > 100) Verifier(N.sqlite3_busy_timeout(db,100),0);
        N.sqlite3_progress_handler(db,1000,limiter,IntPtr.Zero);
        try {
            if (arret()) throw new ErreurSql(9,"Comptage interrompu.",-1);
            object[] bilan = Lire(sql)[0];
            if (limiter(IntPtr.Zero) != 0) throw new ErreurSql(9,"Comptage interrompu.",-1);
            return Json.Texte(new Hashtable {
                {"correspondances",bilan[0]}, {"gauche",bilan[1]}, {"droite",bilan[2]}
            });
        } catch (ErreurSql) {
            if (chrono.ElapsedMilliseconds >= 5000)
                throw new ErreurSql(9,"Comptage interrompu après cinq secondes.",-1);
            throw;
        } finally {
            N.sqlite3_progress_handler(db,1000,progression,IntPtr.Zero);
            GC.KeepAlive(limiter);
            if (attente > 100) Verifier(N.sqlite3_busy_timeout(db,attente),0);
        }
    }

    bool SonderJointure(string type, int nombre, int somme) {
        try {
            var ligne = Lire("WITH a(x) AS (VALUES(1)), b(x) AS (VALUES(2)) " +
                "SELECT count(*),sum(coalesce(a.x,b.x)) FROM a " + type + " JOIN b ON a.x=b.x")[0];
            return (long)ligne[0] == nombre && (long)ligne[1] == somme;
        } catch (ErreurSql) { return false; }
    }

    // Prépare une requête en lecture, éventuellement entourée de commentaires.
    IntPtr PreparerLectureJointures(string sql, object[] valeurs) {
        VerifierAnnulation();
        if (String.IsNullOrWhiteSpace(sql) || sql.IndexOf('\0') >= 0)
            throw new ArgumentException("SQL vide ou invalide.");
        IntPtr texte = N.Utf8(sql);
        IntPtr instruction = IntPtr.Zero;
        try {
            IntPtr suite = texte;
            while (Marshal.ReadByte(suite) != 0) {
                int debut = (int)(suite.ToInt64() - texte.ToInt64());
                IntPtr morceau;
                int code = N.sqlite3_prepare_v2(db,suite,-1,out morceau,out suite);
                if (morceau != IntPtr.Zero) {
                    if (instruction != IntPtr.Zero) {
                        N.sqlite3_finalize(morceau);
                        throw new ArgumentException("Une seule requête SQL est attendue.");
                    }
                    instruction = morceau;
                }
                Verifier(code,debut);
            }
            if (instruction == IntPtr.Zero || N.sqlite3_column_count(instruction) == 0 ||
                NatifJointures.sqlite3_stmt_readonly(instruction) == 0 || !CommenceParLectureJointures(sql))
                throw new ArgumentException("Une seule requête de lecture avec résultat est attendue.");

            valeurs = valeurs ?? new object[0];
            int nombre = N.sqlite3_bind_parameter_count(instruction);
            if (nombre != valeurs.Length)
                throw new ArgumentException("Le nombre de valeurs ne correspond pas aux paramètres SQL.");
            for (int i = 1; i <= nombre; i++) {
                string nom = N.PtrToStr(N.sqlite3_bind_parameter_name(instruction,i));
                if (nom != null && nom[0] != '?')
                    throw new ArgumentException("Utilisez des paramètres positionnels avec cette opération.");
                Verifier(Lier(instruction,i,valeurs[i-1]),0);
            }
            IntPtr resultat = instruction;
            instruction = IntPtr.Zero;
            return resultat;
        } finally {
            if (instruction != IntPtr.Zero) N.sqlite3_finalize(instruction);
            N.Free(texte);
        }
    }

    static bool CommenceParLectureJointures(string sql) {
        int position = 0;
        while (position < sql.Length) {
            char courant = sql[position];
            if (Char.IsWhiteSpace(courant) || courant == '\uFEFF' || courant == ';') { position++; continue; }
            if (position + 1 < sql.Length && courant == '-' && sql[position+1] == '-') {
                int fin = sql.IndexOf('\n',position+2);
                if (fin < 0) return false;
                position = fin+1;
                continue;
            }
            if (position + 1 < sql.Length && courant == '/' && sql[position+1] == '*') {
                int fin = sql.IndexOf("*/",position+2,StringComparison.Ordinal);
                if (fin < 0) return false;
                position = fin+2;
                continue;
            }
            int debut = position;
            while (position < sql.Length && Char.IsLetter(sql[position])) position++;
            string premier = sql.Substring(debut,position-debut).ToUpperInvariant();
            return premier == "SELECT" || premier == "WITH" || premier == "VALUES";
        }
        return false;
    }

    internal void VerifierRequeteJointures(string sql, object[] valeurs) {
        N.sqlite3_finalize(PreparerLectureJointures(sql,valeurs));
    }

    internal string CreerVueJointures(string nom, string sql, object[] valeurs) {
        if (LectureSeule) throw new InvalidOperationException("La base est en lecture seule.");
        if (String.IsNullOrWhiteSpace(nom) || nom.Length > 255 || nom.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Nom de vue vide, trop long ou réservé par SQLite.");
        foreach (char c in nom) {
            if (Char.IsControl(c)) throw new ArgumentException("Le nom de la vue contient un caractère de contrôle.");
        }

        // SQLite interdit les paramètres dans les vues. La DLL produit les littéraux
        // à partir des liaisons et tronque les chaînes qui contiennent NUL.
        foreach (object valeur in valeurs ?? new object[0]) {
            string chaine = valeur as string;
            if ((chaine != null && chaine.IndexOf('\0') >= 0) ||
                (valeur is double && (Double.IsNaN((double)valeur) || Double.IsInfinity((double)valeur))))
                throw new ArgumentException("Une valeur ne peut pas être représentée fidèlement dans une vue.");
        }
        IntPtr instruction = PreparerLectureJointures(sql,valeurs);
        string developpe;
        try {
            IntPtr adresse = NatifJointures.sqlite3_expanded_sql(instruction);
            if (adresse == IntPtr.Zero) throw new ArgumentException("Impossible de développer les paramètres de la vue.");
            try { developpe = N.PtrToStr(adresse); }
            finally { NatifJointures.sqlite3_free(adresse); }
        } finally { N.sqlite3_finalize(instruction); }

        string cible = "main." + Identifiant(nom);
        Lire("SAVEPOINT pssqlite_jointures_vue");
        try {
            Lire("CREATE VIEW " + cible + " AS " + developpe);
            Lire("SELECT * FROM " + cible + " LIMIT 0");
            Lire("RELEASE pssqlite_jointures_vue");
        } catch {
            bool etaitAnnule = annule;
            try {
                annule = false;
                Lire("ROLLBACK TO pssqlite_jointures_vue; RELEASE pssqlite_jointures_vue");
            } finally { annule = etaitAnnule; }
            throw;
        }
        return Json.Texte(new Hashtable {{"nom",nom}});
    }
}
}

namespace PsSqlite {
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

internal sealed class SourceCsv {
    static readonly Encoding Utf8 = new UTF8Encoding(false, true);
    static readonly Encoding Utf16LE = new UnicodeEncoding(false, false, true);
    static readonly Encoding Utf16BE = new UnicodeEncoding(true, false, true);
    readonly Stream flux;
    readonly Encoding encodage;
    readonly int bom;
    public readonly string NomEncodage;
    public long Taille { get { return flux.Length; } }
    // La lecture anticipée du flux rend ce compteur approximatif.
    public long Position { get { return flux.Position; } }

    public SourceCsv(Stream flux, string choix, Action verifier) {
        this.flux = flux;
        var debut = new byte[3];
        int n = 0, lus;
        while (n < debut.Length && (lus = flux.Read(debut, n, debut.Length - n)) > 0) n += lus;
        bool bomUtf8 = n == 3 && debut[0] == 239 && debut[1] == 187 && debut[2] == 191;
        bool bomLE = n >= 2 && debut[0] == 255 && debut[1] == 254;
        bool bomBE = n >= 2 && debut[0] == 254 && debut[1] == 255;
        NomEncodage = choix;
        if (choix == "Auto") {
            if (bomLE || bomBE) NomEncodage = bomLE ? "UTF-16 LE" : "UTF-16 BE";
            else if (ValiderUtf8(flux, verifier)) NomEncodage = "UTF-8";
            else NomEncodage = "Windows-1252";
        } else if (choix == "UTF-16") {
            if (!bomLE && !bomBE) throw new ArgumentException("Indiquez le sens des octets pour un fichier UTF-16 sans BOM.");
            NomEncodage = bomLE ? "UTF-16 LE" : "UTF-16 BE";
        }
        switch (NomEncodage) {
            case "UTF-8": encodage = Utf8; bom = bomUtf8 ? 3 : 0; break;
            case "UTF-16 LE": encodage = Utf16LE; bom = bomLE ? 2 : 0; break;
            case "UTF-16 BE": encodage = Utf16BE; bom = bomBE ? 2 : 0; break;
            case "Windows-1252": encodage = Encoding.GetEncoding(1252); bom = bomUtf8 ? 3 : 0; break;
            default: throw new ArgumentException("Encodage CSV inconnu.");
        }
    }

    static bool ValiderUtf8(Stream flux, Action verifier) {
        flux.Position = 0;
        var octets = new byte[65536];
        var caracteres = new char[Utf8.GetMaxCharCount(octets.Length)];
        Decoder decodeur = Utf8.GetDecoder();
        try {
            int lus;
            do {
                verifier();
                lus = flux.Read(octets, 0, octets.Length);
                decodeur.GetChars(octets, 0, lus, caracteres, 0, lus == 0);
            } while (lus != 0);
            return true;
        } catch (DecoderFallbackException) { return false; }
    }

    public LecteurCsv Lire(char separateur, Action verifier, bool conserverBrut) {
        flux.Position = bom;
        return new LecteurCsv(new StreamReader(flux, encodage, false, 16384, true), separateur, verifier, conserverBrut);
    }

    public char DetecterSeparateur(Action verifier) {
        char meilleur = ',';
        int meilleurScore = 0;
        foreach (char candidat in new[] { ';', ',', '\t', '|' }) {
            var effectifs = new Dictionary<int, int>();
            int score = 0, valides = 0;
            using (var lecteur = Lire(candidat, verifier, false)) {
                for (int i = 0; i < 50 && lecteur.Suivant(); i++) {
                    if (lecteur.Erreur != null) continue;
                    valides++;
                    int largeur = lecteur.Champs.Count;
                    int effectif;
                    effectifs.TryGetValue(largeur, out effectif);
                    effectifs[largeur] = effectif + 1;
                }
            }
            // Les largeurs répétées priment sur les séparateurs occasionnels dans les valeurs.
            foreach (var e in effectifs)
                if (e.Key > 1)
                    score = Math.Max(score, 200 * e.Value + 40 * valides);
            if (score > meilleurScore) { meilleur = candidat; meilleurScore = score; }
        }
        return meilleur;
    }

}

internal sealed class LecteurCsv : IDisposable {
    enum Etat { Debut, Simple, EntreGuillemets, ApresGuillemet }
    readonly StreamReader lecteur;
    readonly char separateur;
    readonly Action verifier;
    readonly StringBuilder champ = new StringBuilder();
    readonly StringBuilder brut;
    long ligne = 1;
    public long Numero { get; private set; }
    public string Erreur { get; private set; }
    public readonly List<string> Champs = new List<string>();

    public LecteurCsv(StreamReader lecteur, char separateur, Action verifier, bool conserverBrut) {
        this.lecteur = lecteur;
        this.separateur = separateur;
        this.verifier = verifier;
        if (conserverBrut) brut = new StringBuilder();
    }

    public string ContenuBrut { get { return brut.ToString(); } }

    void AjouterChamp() {
        Champs.Add(champ.ToString());
        champ.Clear();
    }

    public bool Suivant() {
        verifier();
        Champs.Clear();
        champ.Clear();
        if (brut != null) brut.Clear();
        Erreur = null;
        Numero = ligne;
        Etat etat = Etat.Debut;
        int longueur = 0;
        int code;
        while ((code = lecteur.Read()) != -1) {
            char c = (char)code;
            bool finLigne = c == '\r' || c == '\n';
            if (finLigne && etat != Etat.EntreGuillemets) {
                if (c == '\r' && lecteur.Peek() == '\n') lecteur.Read();
                ligne++;
                AjouterChamp();
                return true;
            }
            if (++longueur > 16 * 1024 * 1024)
                throw new IOException("Un enregistrement CSV dépasse 16 millions de caractères, ligne " + Numero + ".");
            if ((longueur & 65535) == 0) verifier();
            if (brut != null) brut.Append(c);
            if (etat == Etat.EntreGuillemets) {
                if (c == '"') etat = Etat.ApresGuillemet;
                else {
                    champ.Append(c);
                    if (finLigne) {
                        if (c == '\r' && lecteur.Peek() == '\n') {
                            lecteur.Read();
                            champ.Append('\n');
                            if (brut != null) brut.Append('\n');
                            longueur++;
                        }
                        ligne++;
                    }
                }
            } else if (c == separateur) {
                if (Champs.Count >= 32766) throw new IOException("Trop de colonnes CSV, ligne " + Numero + ".");
                AjouterChamp();
                etat = Etat.Debut;
            } else if (c == '"' && etat == Etat.Debut) {
                etat = Etat.EntreGuillemets;
            } else if (c == '"' && etat == Etat.ApresGuillemet) {
                champ.Append(c);
                etat = Etat.EntreGuillemets;
            } else {
                if (c == '"' || etat == Etat.ApresGuillemet)
                    Erreur = "Guillemets mal placés.";
                champ.Append(c);
                etat = Etat.Simple;
            }
        }
        if (longueur == 0) return false;
        if (etat == Etat.EntreGuillemets) Erreur = "Champ entre guillemets non fermé.";
        AjouterChamp();
        return true;
    }

    public void Dispose() { lecteur.Dispose(); }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

// Propriétés des objets et de la base (F-062, F-164). Les lectures courtes passent par la file
// de la session de la base ; le comptage et la taille par dbstat, qui parcourent toutes les pages
// d'un objet, s'exécutent sur une connexion enfant (OuvrirRequete) pour ne jamais bloquer
// l'explorateur. Aucune écriture, aucun PRAGMA qui modifie un réglage.
public static class Proprietes {
    // Réservé aux tests : fait comme si la DLL n'avait pas le module dbstat.
    public static bool SimulerSansDbstat;

    static readonly ConcurrentDictionary<string, MesurePropriete> enCours =
        new ConcurrentDictionary<string, MesurePropriete>();

    internal static bool Inscrire(string travail, MesurePropriete mesure) { return enCours.TryAdd(travail, mesure); }
    internal static void Retirer(string travail) { MesurePropriete m; enCours.TryRemove(travail, out m); }
    public static bool EnCours(string travail) { return travail != null && enCours.ContainsKey(travail); }

    public static bool Interrompre(string travail) {
        MesurePropriete mesure;
        if (travail == null || !enCours.TryGetValue(travail, out mesure)) return false;
        mesure.Interrompre();
        return true;
    }
}

// Interruption sans fenêtre perdue : le drapeau est posé avant d'interrompre la connexion
// enfant, et le travail le relit au moment où il démarre sur le thread de cette connexion.
internal sealed class MesurePropriete {
    readonly object verrou = new object();
    Session enfant;
    bool annule;
    public bool Annule { get { lock (verrou) return annule; } }
    public void Attacher(Session s) { lock (verrou) enfant = s; }
    public void Interrompre() {
        Session s;
        lock (verrou) { annule = true; s = enfant; }
        if (s != null) s.Interrompre();
    }
}

// Objet de sqlite_master retrouvé par son nom, avec sa nature telle que l'explorateur la présente.
internal sealed class ObjetPropriete {
    public string Type, Nom, Table, Sql, Nature, Module, Parent;
}

public sealed partial class Session {
    public string ProprietesObjet(string type, string nom) {
        return Planifier(c => c.ProprietesObjet(type, nom)).GetAwaiter().GetResult();
    }

    public string ProprietesBase() {
        return Planifier(c => c.ProprietesBase(Chemin, LectureSeule)).GetAwaiter().GetResult();
    }

    // Comptage (mesure « lignes ») ou taille par dbstat (mesure « taille ») sur une connexion
    // enfant ouverte dans le même mode que la base. Elle est interrompue et fermée avec la base.
    public string MesurerPropriete(string mesure, string type, string nom, string travail) {
        var chrono = Stopwatch.StartNew();
        var suivi = new MesurePropriete();
        if (!Proprietes.Inscrire(travail, suivi)) throw new InvalidOperationException("Cette mesure est déjà en cours.");
        Session enfant = null;
        try {
            try { enfant = OuvrirRequete(); }
            catch (InvalidOperationException) { return MesureInterrompue(mesure, chrono, "Base fermée."); }
            suivi.Attacher(enfant);
            Task<string> travailEnfant;
            try {
                travailEnfant = enfant.Planifier(c => {
                    if (suivi.Annule) throw new ErreurSql(9, "Requête interrompue.", -1);
                    return c.MesurerPropriete(mesure, type, nom);
                });
            } catch (InvalidOperationException) { return MesureInterrompue(mesure, chrono, "Base fermée."); }
            try { return travailEnfant.GetAwaiter().GetResult(); }
            catch (ErreurSql e) {
                if (e.Code != 9) throw;
                return MesureInterrompue(mesure, chrono, null);
            }
        } finally {
            Proprietes.Retirer(travail);
            if (enfant != null) FermerRequete(enfant.Id);
        }
    }

    static string MesureInterrompue(string mesure, Stopwatch chrono, string motif) {
        var r = new Hashtable {{"mesure", mesure}, {"interrompu", true}, {"dureeMs", chrono.ElapsedMilliseconds}};
        if (motif != null) r["motif"] = motif;
        return Json.Texte(r);
    }
}

public sealed partial class Connexion {
    static readonly string[] TypesPropriete = {"table", "view", "index", "trigger", "systeme"};
    // Le catalogue est désigné par son nom historique, compris par toutes les versions.
    const string Catalogue = "sqlite_master";

    List<object[]> LireProprietes(string sql, params object[] valeurs) {
        var lignes = new List<object[]>();
        Parcourir(sql, null, valeurs, Int32.MaxValue,
            delegate { lignes.Clear(); },
            delegate(IntPtr st, int n) {
                object[] r = new object[n];
                for (int i = 0; i < n; i++) r[i] = Colonne(st, i);
                lignes.Add(r);
            });
        return lignes;
    }

    static bool EstNomSchema(string nom) {
        return String.Equals(nom, Catalogue, StringComparison.OrdinalIgnoreCase);
    }

    static void ControlerPropriete(string type, string nom) {
        if (Array.IndexOf(TypesPropriete, type) < 0) throw new ArgumentException("Type d'objet inconnu : " + type);
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0")) throw new ArgumentException("Nom d'objet attendu.");
    }

    // null si l'objet n'existe plus sous ce nom ou n'est plus du type demandé.
    ObjetPropriete ResoudrePropriete(string type, string nom, out string avis) {
        avis = null;
        if (type == "systeme" && EstNomSchema(nom))
            return new ObjetPropriete {Type = "table", Nom = Catalogue, Table = Catalogue, Nature = "schema"};
        var lignes = LireProprietes("SELECT type,name,tbl_name,sql FROM main.sqlite_master WHERE name=?", nom);
        if (lignes.Count == 0) return null;
        var r = lignes[0];
        string reel = (string)r[0];
        string attendu = type == "systeme" ? "table" : type;
        if (reel != attendu) {
            avis = reel;
            return null;
        }
        var o = new ObjetPropriete {Type = reel, Nom = (string)r[1], Table = (string)r[2], Sql = r[3] as string, Nature = reel};
        if (reel == "table") {
            string sql = o.Sql ?? "";
            if (o.Nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)) o.Nature = "systeme";
            else if (Virtuelle(sql)) {
                o.Nature = "virtuelle";
                var m = Regex.Match(Neutraliser(sql), @"\bUSING\s+([A-Za-z_][A-Za-z0-9_]*)", RegexOptions.IgnoreCase);
                if (m.Success) o.Module = m.Groups[1].Value.ToLowerInvariant();
            } else {
                o.Parent = ParentAuxiliaire(o.Nom);
                if (o.Parent != null) o.Nature = "auxiliaire";
            }
        }
        return o;
    }

    // Table auxiliaire d'une table virtuelle : même règle de nommage que l'explorateur.
    string ParentAuxiliaire(string nom) {
        foreach (var v in Lire("SELECT name,sql FROM main.sqlite_master WHERE type='table'")) {
            string parent = (string)v[0];
            if (!Virtuelle(v[1]) || nom.Length <= parent.Length + 1) continue;
            if (nom.StartsWith(parent + "_", StringComparison.OrdinalIgnoreCase) &&
                Array.IndexOf(SuffixesAuxiliaires, nom.Substring(parent.Length + 1).ToLowerInvariant()) >= 0) return parent;
        }
        return null;
    }

    static string Disparu(string type, string nom, string avis) {
        string message = avis == null
            ? "« " + nom + " » n’existe plus dans la base : il a été renommé ou supprimé depuis l’ouverture de ce document. Actualisez l’explorateur."
            : "« " + nom + " » désigne maintenant un objet d’un autre type (" + avis + ") : l’objet d’origine a été remplacé. Actualisez l’explorateur.";
        return Json.Texte(new Hashtable {{"disparu", true}, {"nom", nom}, {"type", type}, {"message", message}});
    }

    // STRICT et WITHOUT ROWID sont des options placées après la parenthèse fermante du CREATE TABLE.
    static Hashtable OptionsCreate(string sql) {
        string neutre = Neutraliser(sql ?? "");
        int fin = neutre.LastIndexOf(')');
        string suite = fin >= 0 ? neutre.Substring(fin + 1) : "";
        return new Hashtable {
            {"strict", Regex.IsMatch(suite, @"\bSTRICT\b", RegexOptions.IgnoreCase)},
            {"sansRowid", Regex.IsMatch(suite, @"\bWITHOUT\s+ROWID\b", RegexOptions.IgnoreCase)}
        };
    }

    bool TableExiste(string nom) {
        return LireProprietes("SELECT 1 FROM main.sqlite_master WHERE type='table' AND name=?", nom).Count > 0;
    }

    // Présence du module dbstat : on prépare une lecture vide. Une table utilisateur nommée dbstat
    // masquerait le module : elle est traitée comme une absence.
    internal bool DbstatPresent() {
        if (Proprietes.SimulerSansDbstat || TableExiste("dbstat")) return false;
        try { Lire("SELECT name FROM dbstat LIMIT 0"); return true; }
        catch (ErreurSql e) { if (e.Code == 9) throw; return false; }
    }

    // Arbres B de l'objet pour dbstat : la table et ses index, les tables auxiliaires d'une table
    // virtuelle, l'index lui-même. Une vue et un déclencheur n'ont aucun stockage propre.
    List<Hashtable> ArbresPropriete(ObjetPropriete o) {
        var arbres = new List<Hashtable>();
        if (o.Nature == "schema") {
            arbres.Add(new Hashtable {{"nom", Catalogue}, {"role", "table"}});
            return arbres;
        }
        if (o.Type == "index") {
            arbres.Add(new Hashtable {{"nom", o.Nom}, {"role", "index"}});
            return arbres;
        }
        if (o.Type != "table") return arbres;
        var tables = new List<string>();
        if (o.Nature == "virtuelle") {
            foreach (var r in Lire("SELECT name FROM main.sqlite_master WHERE type='table' ORDER BY name")) {
                string t = (string)r[0];
                if (t.Length > o.Nom.Length + 1 && t.StartsWith(o.Nom + "_", StringComparison.OrdinalIgnoreCase) &&
                    Array.IndexOf(SuffixesAuxiliaires, t.Substring(o.Nom.Length + 1).ToLowerInvariant()) >= 0) tables.Add(t);
            }
        } else tables.Add(o.Nom);
        foreach (string t in tables) {
            arbres.Add(new Hashtable {{"nom", t}, {"role", o.Nature == "virtuelle" ? "auxiliaire" : "table"}});
            foreach (var r in LireProprietes("SELECT name FROM main.sqlite_master WHERE type='index' AND tbl_name=? COLLATE NOCASE ORDER BY name", t))
                arbres.Add(new Hashtable {{"nom", r[0]}, {"role", "index"}});
        }
        return arbres;
    }

    // Estimation par sqlite_stat1 : le premier entier de « stat » est le nombre de lignes de
    // l'arbre analysé. Pour une table, on retient le plus grand (un index partiel en compte moins).
    Hashtable EstimationPropriete(ObjetPropriete o) {
        var r = new Hashtable {{"analyse", TableExiste("sqlite_stat1")}, {"stat4", TableExiste("sqlite_stat4")},
                               {"estimation", null}, {"index", null}, {"applicable", true}};
        bool applicable = o.Type == "index" || (o.Type == "table" && o.Nature != "virtuelle" && o.Nature != "schema");
        if (!applicable) { r["applicable"] = false; return r; }
        if (!(bool)r["analyse"]) return r;
        string table = o.Type == "index" ? o.Table : o.Nom;
        long meilleur = -1;
        foreach (var l in LireProprietes("SELECT idx,stat FROM main.sqlite_stat1 WHERE tbl=? COLLATE NOCASE", table)) {
            string idx = l[0] as string;
            if (o.Type == "index" && !String.Equals(idx, o.Nom, StringComparison.OrdinalIgnoreCase)) continue;
            var m = Regex.Match(Convert.ToString(l[1]) ?? "", @"^\s*(\d+)");
            long n;
            if (!m.Success || !Int64.TryParse(m.Groups[1].Value, out n)) continue;
            if (n > meilleur) { meilleur = n; r["index"] = idx; }
        }
        if (meilleur >= 0) r["estimation"] = meilleur;
        return r;
    }

    public string ProprietesObjet(string type, string nom) {
        var chrono = Stopwatch.StartNew();
        ControlerPropriete(type, nom);
        string avis;
        var o = ResoudrePropriete(type, nom, out avis);
        if (o == null) return Disparu(type, nom, avis);
        var resultat = new Hashtable {
            {"nom", o.Nom}, {"type", type}, {"nature", o.Nature}, {"typeSqlite", o.Type}, {"schema", "main"},
            {"table", o.Type == "index" || o.Type == "trigger" ? o.Table : null}, {"parent", o.Parent},
            {"sql", o.Sql}, {"version", N.VersionTexte}
        };
        string id = Identifiant(o.Nom);

        // Options de table : liste des tables de SQLite depuis 3.37 (InfoTable, dans Catalogue.cs),
        // sinon lecture du CREATE. Le catalogue, sans CREATE, n'a pas d'options à montrer.
        if (o.Type == "table" && o.Nature != "schema") {
            var options = OptionsCreate(o.Sql);
            string source = "create";
            object[] liste = N.Version >= 3037000 ? InfoTable(o.Nom) : null;
            if (liste != null && liste.Length >= 6) {
                options["sansRowid"] = liste[4] is long && (long)liste[4] != 0;
                options["strict"] = liste[5] is long && (long)liste[5] != 0;
                source = "liste";
            }
            bool auto = o.Nature != "virtuelle" && Regex.IsMatch(Neutraliser(o.Sql ?? ""), @"\bAUTOINCREMENT\b", RegexOptions.IgnoreCase);
            options["autoincrement"] = auto;
            options["sequence"] = null;
            if (auto && TableExiste("sqlite_sequence")) {
                var seq = LireProprietes("SELECT seq FROM main.sqlite_sequence WHERE name=?", o.Nom);
                if (seq.Count > 0) options["sequence"] = seq[0][0];
            }
            options["virtuelle"] = o.Nature == "virtuelle";
            options["module"] = o.Module;
            options["source"] = source;
            resultat["options"] = options;
        }

        // Structure résumée. Une vue dont une table a disparu ne se décrit plus : on le dit
        // dans la section sans perdre le reste du document.
        var structure = new Hashtable();
        try { Structure(o, id, structure); }
        catch (ErreurSql e) {
            if (e.Code == 9) throw;
            structure["erreur"] = e.Message;
        }
        resultat["structure"] = structure;

        resultat["lignes"] = EstimationPropriete(o);
        resultat["comptable"] = o.Type == "table" || o.Type == "view";
        var arbres = ArbresPropriete(o);
        resultat["stockage"] = arbres.Count > 0;
        resultat["dbstat"] = DbstatPresent();
        resultat["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(resultat);
    }

    void Structure(ObjetPropriete o, string id, Hashtable structure) {
        if (o.Type == "table" || o.Type == "view") {
            int colonnes = 0, generees = 0, cachees = 0;
            foreach (var r in InfosColonnes(id)) {
                long cache = r.Length > 6 && r[6] is long ? (long)r[6] : 0L;
                if (cache == 1) { cachees++; continue; }
                colonnes++;
                if (cache == 2 || cache == 3) generees++;
            }
            structure["colonnes"] = colonnes;
            structure["generees"] = generees;
            structure["cachees"] = cachees;
            if (o.Type == "table") {
                int index = 0, automatiques = 0;
                foreach (var r in Lire("PRAGMA main.index_list(" + id + ")")) {
                    index++;
                    string origine = r.Length > 3 ? r[3] as string : null;
                    if (origine != null && origine != "c") automatiques++;
                }
                structure["index"] = index;
                structure["indexAutomatiques"] = automatiques;
                structure["clesEtrangeres"] = Lire("PRAGMA main.foreign_key_list(" + id + ")").Select(r => r[0]).Distinct().Count();
            }
            structure["declencheurs"] = LireProprietes(
                "SELECT count(*) FROM main.sqlite_master WHERE type='trigger' AND tbl_name=? COLLATE NOCASE", o.Nom)[0][0];
        } else if (o.Type == "index") {
            var info = LireProprietes("SELECT sql FROM main.sqlite_master WHERE type='index' AND name=?", o.Nom);
            string sql = info.Count > 0 ? info[0][0] as string : null;
            string neutre = Neutraliser(sql ?? "");
            structure["colonnes"] = Lire("PRAGMA main.index_info(" + id + ")").Count;
            structure["unique"] = Regex.IsMatch(neutre, @"^\s*CREATE\s+UNIQUE\b", RegexOptions.IgnoreCase);
            structure["partiel"] = Regex.IsMatch(neutre, @"\bWHERE\b", RegexOptions.IgnoreCase);
            structure["automatique"] = sql == null;
        } else if (o.Type == "trigger") {
            var d = Declencheur(new object[] {"trigger", o.Nom, o.Table, o.Sql});
            structure["moment"] = d["moment"];
            structure["evenement"] = d["evenement"];
        }
    }

    // Exécutée sur la connexion enfant : count(*) ou somme des pages par dbstat.
    internal string MesurerPropriete(string mesure, string type, string nom) {
        var chrono = Stopwatch.StartNew();
        ControlerPropriete(type, nom);
        if (mesure != "lignes" && mesure != "taille") throw new ArgumentException("Mesure inconnue : " + mesure);
        string avis;
        var o = ResoudrePropriete(type, nom, out avis);
        if (o == null) return Disparu(type, nom, avis);
        var resultat = new Hashtable {{"mesure", mesure}, {"nom", o.Nom}};
        if (mesure == "lignes") {
            if (o.Type != "table" && o.Type != "view") throw new ArgumentException("Seules les tables et les vues se comptent.");
            string cible = o.Nature == "schema" ? "main.sqlite_master" : "main." + Identifiant(o.Nom);
            resultat["nombre"] = Lire("SELECT count(*) FROM " + cible)[0][0];
            resultat["dureeMs"] = chrono.ElapsedMilliseconds;
            return Json.Texte(resultat);
        }
        if (!DbstatPresent()) {
            resultat["disponible"] = false;
            resultat["dureeMs"] = chrono.ElapsedMilliseconds;
            return Json.Texte(resultat);
        }
        var arbres = ArbresPropriete(o);
        resultat["disponible"] = true;
        long pages = 0, octets = 0, debordement = 0, utile = 0, libre = 0;
        if (arbres.Count > 0) {
            var parNom = new Dictionary<string, Hashtable>(StringComparer.OrdinalIgnoreCase);
            foreach (var a in arbres) {
                a["pages"] = 0L; a["octets"] = 0L; a["debordement"] = 0L;
                parNom[(string)a["nom"]] = a;
            }
            string marques = String.Join(",", arbres.Select(a => "?"));
            var valeurs = arbres.Select(a => (object)(string)a["nom"]).ToArray();
            // Une seule lecture groupée. dbstat nomme le catalogue selon la version de SQLite : on le
            // reconnaît comme le seul arbre absent de sqlite_master, ce qui oblige à parcourir toute la base.
            string sql = o.Nature == "schema"
                ? "SELECT ?,pagetype,count(*),sum(pgsize),sum(payload),sum(unused) FROM dbstat " +
                  "WHERE name NOT IN (SELECT name FROM main.sqlite_master) GROUP BY pagetype"
                : "SELECT name,pagetype,count(*),sum(pgsize),sum(payload),sum(unused) FROM dbstat " +
                  "WHERE name IN (" + marques + ") GROUP BY name,pagetype";
            foreach (var r in LireProprietes(sql, valeurs)) {
                Hashtable a;
                if (!parNom.TryGetValue((string)r[0], out a)) continue;
                long n = Convert.ToInt64(r[2]), taille = r[3] == null ? 0 : Convert.ToInt64(r[3]);
                a["pages"] = (long)a["pages"] + n;
                a["octets"] = (long)a["octets"] + taille;
                if ((r[1] as string) == "overflow") a["debordement"] = (long)a["debordement"] + n;
                pages += n; octets += taille;
                if ((r[1] as string) == "overflow") debordement += n;
                utile += r[4] == null ? 0 : Convert.ToInt64(r[4]);
                libre += r[5] == null ? 0 : Convert.ToInt64(r[5]);
            }
        }
        long total = Convert.ToInt64(Lire("PRAGMA page_count")[0][0]);
        resultat["pages"] = pages;
        resultat["octets"] = octets;
        resultat["debordement"] = debordement;
        resultat["utile"] = utile;
        resultat["libre"] = libre;
        resultat["pagesBase"] = total;
        resultat["part"] = total > 0 ? (double)pages / total : 0.0;
        resultat["arbres"] = arbres;
        resultat["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(resultat);
    }

    static Hashtable FichierPropriete(string chemin) {
        var f = new FileInfo(chemin);
        return new Hashtable {{"chemin", chemin}, {"present", f.Exists}, {"octets", f.Exists ? (object)f.Length : null}};
    }

    // Pragmas de lecture seulement, tous sans argument : aucun ne modifie la base ni la connexion.
    static readonly string[] PragmasBase = {
        "page_size", "page_count", "freelist_count", "encoding", "journal_mode", "auto_vacuum", "user_version",
        "application_id", "schema_version", "data_version", "foreign_keys", "synchronous", "cache_size"
    };

    public string ProprietesBase(string chemin, bool lectureSeule) {
        var chrono = Stopwatch.StartNew();
        var options = new Hashtable();
        foreach (string p in PragmasBase) {
            var l = Lire("PRAGMA " + p);
            options[p] = l.Count > 0 && l[0].Length > 0 ? l[0][0] : null;
        }
        object taille = null;
        if (options["page_size"] is long && options["page_count"] is long)
            taille = (long)options["page_size"] * (long)options["page_count"];
        options["tailleCalculee"] = taille;
        var fichier = new FileInfo(chemin);
        var resultat = new Hashtable {
            {"chemin", chemin}, {"nom", fichier.Name}, {"fichier", FichierPropriete(chemin)},
            {"wal", FichierPropriete(chemin + "-wal")}, {"shm", FichierPropriete(chemin + "-shm")}, {"journal", FichierPropriete(chemin + "-journal")},
            {"lectureSeule", lectureSeule}, {"lectureSeuleSqlite", LectureSeule},
            {"fichierLectureSeule", fichier.Exists && fichier.IsReadOnly},
            {"sqlite", N.VersionAffichee}, {"version", N.VersionTexte}, {"simulee", N.Simulee},
            {"options", options}, {"dureeMs", chrono.ElapsedMilliseconds}
        };
        return Json.Texte(resultat);
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

// Recherche dans le schéma (F-072) : noms des objets, noms des colonnes et texte SQL de sqlite_master,
// dans main, temp et les bases attachées. Lecture seule : sqlite_master, PRAGMA database_list et
// les colonnes lues comme dans le catalogue (avec repli pour les SQLite anciennes).
public sealed class MotifRecherche {
    public const int LongueurMax = 500;
    // Délai de chaque évaluation d'un texte par l'expression régulière.
    public const int DelaiMs = 250;
    // Budget de toute la recherche ; modifiable pour les essais.
    public static int BudgetMs = 5000;
    readonly Regex re;
    public readonly bool Casse, Accents;

    public MotifRecherche(string texte, bool casse, bool accents, bool motEntier, bool expression) {
        if (texte == null || texte.Trim().Length == 0) throw new ArgumentException("Texte à rechercher attendu.");
        if (texte.Length > LongueurMax)
            throw new ArgumentException("Texte à rechercher trop long : " + LongueurMax + " caractères au plus.");
        if (texte.IndexOf('\0') >= 0) throw new ArgumentException("Texte à rechercher invalide.");
        Casse = casse;
        Accents = accents;
        var options = RegexOptions.CultureInvariant | RegexOptions.Multiline | (casse ? RegexOptions.None : RegexOptions.IgnoreCase);
        var delai = TimeSpan.FromMilliseconds(DelaiMs);
        string motif = accents ? texte : SansAccents(texte, null);
        if (expression) {
            // Valider le motif seul : l'habillage « mot entier » ne doit pas rendre valide un motif qui ne l'est pas.
            try { new Regex(motif, options, delai); }
            catch (ArgumentException e) { throw new ArgumentException("Expression régulière invalide : " + e.Message); }
        } else motif = Regex.Escape(motif);
        if (motEntier) motif = @"(?<![\p{L}\p{M}\p{Nd}_])(?:" + motif + @")(?![\p{L}\p{M}\p{Nd}_])";
        try { re = new Regex(motif, options, delai); }
        catch (ArgumentException e) { throw new ArgumentException("Expression régulière invalide : " + e.Message); }
    }

    static bool Marque(char c) { return CharUnicodeInfo.GetUnicodeCategory(c) == UnicodeCategory.NonSpacingMark; }

    // Retire les diacritiques (décomposition canonique). carte reçoit, pour chaque caractère produit,
    // l'indice du caractère d'origine : les positions rendues restent celles du texte d'origine.
    internal static string SansAccents(string s, List<int> carte) {
        var b = new StringBuilder(s.Length);
        for (int i = 0; i < s.Length; i++) {
            char c = s[i];
            if (c < 'À' || Char.IsSurrogate(c)) {
                b.Append(c);
                if (carte != null) carte.Add(i);
                continue;
            }
            if (Marque(c)) continue;
            foreach (char x in c.ToString().Normalize(NormalizationForm.FormD)) {
                if (Marque(x)) continue;
                b.Append(x);
                if (carte != null) carte.Add(i);
            }
        }
        return b.ToString();
    }

    // Occurrences non vides, en unités UTF-16 du texte d'origine : {début inclus, fin exclue}.
    internal List<int[]> Trouver(string texte, Stopwatch chrono, string objet) {
        var resultat = new List<int[]>();
        if (String.IsNullOrEmpty(texte)) return resultat;
        List<int> carte = null;
        string cible = texte;
        if (!Accents) {
            carte = new List<int>(texte.Length);
            cible = SansAccents(texte, carte);
        }
        try {
            for (Match m = re.Match(cible); m.Success; m = m.NextMatch()) {
                if (chrono.ElapsedMilliseconds > BudgetMs)
                    throw new ArgumentException("Recherche trop longue : budget de " + BudgetMs + " ms dépassé. Précisez le motif ou réduisez les lieux de recherche.");
                if (m.Length == 0) continue;
                int debut = m.Index, fin = m.Index + m.Length;
                if (carte != null) {
                    debut = carte[debut];
                    fin = carte[fin - 1] + 1;
                    while (fin < texte.Length && Marque(texte[fin])) fin++;
                }
                resultat.Add(new[] {debut, fin});
            }
        } catch (RegexMatchTimeoutException) {
            throw new ArgumentException("Expression régulière trop lente : délai de " + DelaiMs + " ms dépassé sur « " + objet + " ». Simplifiez le motif.");
        }
        if (chrono.ElapsedMilliseconds > BudgetMs)
            throw new ArgumentException("Recherche trop longue : budget de " + BudgetMs + " ms dépassé. Précisez le motif ou réduisez les lieux de recherche.");
        return resultat;
    }
}

public static class RechercheSchema {
    public static readonly string[] Types = {"table", "view", "index", "trigger"};
    public static readonly string[] Lieux = {"nom", "colonne", "sql"};
    // Occurrences détaillées par objet et objets rendus : au-delà, seuls les nombres sont exacts.
    public const int OccurrencesParObjet = 100;
    public const int ObjetsMax = 5000;

    internal static HashSet<string> Filtre(string[] valeurs, string[] admises, string libelle) {
        var resultat = new HashSet<string>(StringComparer.Ordinal);
        if (valeurs == null) { resultat.UnionWith(admises); return resultat; }
        foreach (string v in valeurs) {
            if (v == null || Array.IndexOf(admises, v) < 0)
                throw new ArgumentException(libelle + " inconnu : " + (v ?? "null") + ". Valeurs admises : " + String.Join(", ", admises) + ".");
            resultat.Add(v);
        }
        if (resultat.Count == 0) throw new ArgumentException(libelle + " : choisissez au moins une valeur.");
        return resultat;
    }
}

public sealed partial class Session {
    public string RechercherSchema(string texte, bool casse, bool accents, bool motEntier, bool expression,
                                   string[] types, string[] lieux) {
        // Le motif et les filtres sont vérifiés avant d'occuper le thread SQLite.
        var motif = new MotifRecherche(texte, casse, accents, motEntier, expression);
        var t = RechercheSchema.Filtre(types, RechercheSchema.Types, "Type d'objet");
        var l = RechercheSchema.Filtre(lieux, RechercheSchema.Lieux, "Lieu de recherche");
        return Planifier(c => c.RechercherSchema(motif, t, l)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    public string RechercherSchema(string texte, bool casse, bool accents, bool motEntier, bool expression,
                                   string[] types, string[] lieux) {
        return RechercherSchema(new MotifRecherche(texte, casse, accents, motEntier, expression),
            RechercheSchema.Filtre(types, RechercheSchema.Types, "Type d'objet"),
            RechercheSchema.Filtre(lieux, RechercheSchema.Lieux, "Lieu de recherche"));
    }

    // Noms des colonnes visibles : celles de main par InfosColonnes (colonnes générées comprises
    // depuis 3.26), celles de temp et des bases attachées par table_info.
    List<string> ColonnesRecherche(string schema, string nom) {
        string id = Identifiant(nom);
        var lignes = schema == "main" ? InfosColonnes(id) : Lire("PRAGMA " + Identifiant(schema) + ".table_info(" + id + ")");
        var resultat = new List<string>();
        foreach (var r in lignes) {
            if (r.Length > 6 && r[6] is long && (long)r[6] == 1) continue;
            resultat.Add(r[1] as string ?? "");
        }
        return resultat;
    }

    static Hashtable Occurrence(string lieu, int[] p) {
        return new Hashtable {{"lieu", lieu}, {"debut", p[0]}, {"fin", p[1]}};
    }

    internal string RechercherSchema(MotifRecherche motif, HashSet<string> types, HashSet<string> lieux) {
        var chrono = Stopwatch.StartNew();
        var schemas = new List<string>();
        foreach (var r in Lire("PRAGMA database_list")) {
            string n = r[1] as string;
            if (n != null && !schemas.Contains(n)) schemas.Add(n);
        }
        // temp n'apparaît dans la liste qu'une fois créé : il est parcouru dans tous les cas.
        if (!schemas.Contains("temp")) schemas.Insert(Math.Min(1, schemas.Count), "temp");

        var objets = new List<Hashtable>();
        var avertissements = new List<Hashtable>();
        long total = 0;
        int trouves = 0, parcourus = 0;
        foreach (string schema in schemas) {
            var lignes = Lire("SELECT type,name,tbl_name,sql FROM " + Identifiant(schema) + ".sqlite_master " +
                "WHERE type IN ('table','view','index','trigger') AND name NOT LIKE 'sqlite!_%' ESCAPE '!' " +
                "ORDER BY CASE type WHEN 'table' THEN 0 WHEN 'view' THEN 1 WHEN 'index' THEN 2 ELSE 3 END, name COLLATE NOCASE");
            foreach (var r in lignes) {
                VerifierAnnulation();
                string type = (string)r[0], nom = r[1] as string ?? "", table = r[2] as string, sql = r[3] as string;
                if (!types.Contains(type)) continue;
                parcourus++;
                string libelle = schema + "." + nom;
                var occurrences = new List<Hashtable>();
                long nombre = 0;
                if (lieux.Contains("nom")) {
                    foreach (var p in motif.Trouver(nom, chrono, libelle)) {
                        if (++nombre <= RechercheSchema.OccurrencesParObjet) occurrences.Add(Occurrence("nom", p));
                    }
                }
                if (lieux.Contains("colonne") && (type == "table" || type == "view")) {
                    List<string> colonnes = null;
                    try { colonnes = ColonnesRecherche(schema, nom); }
                    catch (ErreurSql e) {
                        if (e.Code == 9) throw;
                        avertissements.Add(new Hashtable {{"schema", schema}, {"type", type}, {"nom", nom}, {"erreur", e.Message}});
                    }
                    if (colonnes != null) {
                        foreach (string colonne in colonnes) {
                            foreach (var p in motif.Trouver(colonne, chrono, libelle + "." + colonne)) {
                                if (++nombre > RechercheSchema.OccurrencesParObjet) continue;
                                var o = Occurrence("colonne", p);
                                o["colonne"] = colonne;
                                occurrences.Add(o);
                            }
                        }
                    }
                }
                if (lieux.Contains("sql") && sql != null) {
                    int ligne = 1, position = 0;
                    foreach (var p in motif.Trouver(sql, chrono, libelle)) {
                        if (++nombre > RechercheSchema.OccurrencesParObjet) continue;
                        for (; position < p[0]; position++) if (sql[position] == '\n') ligne++;
                        var o = Occurrence("sql", p);
                        o["ligne"] = ligne;
                        occurrences.Add(o);
                    }
                }
                if (nombre == 0) continue;
                total += nombre;
                trouves++;
                if (objets.Count >= RechercheSchema.ObjetsMax) continue;
                objets.Add(new Hashtable {
                    {"schema", schema}, {"type", type}, {"nom", nom}, {"table", table}, {"sql", sql},
                    {"nombre", nombre}, {"occurrences", occurrences},
                    {"partiel", nombre > RechercheSchema.OccurrencesParObjet}
                });
            }
        }
        return Json.Texte(new Hashtable {
            {"objets", objets}, {"total", total}, {"objetsTrouves", trouves}, {"parcourus", parcourus},
            {"schemas", schemas}, {"tronque", trouves > objets.Count}, {"avertissements", avertissements},
            {"dureeMs", chrono.ElapsedMilliseconds}
        });
    }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Diagnostics;
using System.Globalization;
using System.Text;

public sealed partial class Connexion {
    internal Hashtable EtatRequete() {
        return new Hashtable {
            {"transaction",N.sqlite3_get_autocommit(db) == 0},
            {"acces",N.EtatTransaction(db)},
            // F-101 : curseur gardé du dernier jeu plafonné et motif de sa dernière fermeture.
            {"curseur",DecrireCurseur()},
            {"curseurFerme",curseurFerme}
        };
    }

    // Ignorer le préambule pour l’aperçu et les fins de lot sans instruction.
    static int DebutSql(string sql, int i) {
        while (i < sql.Length) {
            if (" \t\n\r\f;\uFEFF".IndexOf(sql[i]) >= 0) { i++; continue; }
            if (i+1 == sql.Length) break;
            if (sql[i] == '-' && sql[i+1] == '-') {
                i = sql.IndexOf('\n',i+2);
                if (i < 0) return sql.Length;
            } else if (sql[i] == '/' && sql[i+1] == '*') {
                i = sql.IndexOf("*/",i+2,StringComparison.Ordinal);
                if (i < 0) return sql.Length;
                i += 2;
            } else break;
        }
        return i;
    }

    int FinSql(string sql, int i) {
        for (int p=i;p<sql.Length;p++) {
            char c = sql[p];
            // Éviter de rescanner de longs littéraux ou commentaires riches en séparateurs.
            if (c == '\'' || c == '"' || c == '\x60' || c == '[') {
                p = sql.IndexOf(c == '[' ? ']' : c,p+1);
                if (p < 0) break;
            } else if (c == '-' && p+1 < sql.Length && sql[p+1] == '-') {
                p = sql.IndexOf('\n',p+2);
                if (p < 0) break;
            } else if (c == '/' && p+1 < sql.Length && sql[p+1] == '*') {
                p = sql.IndexOf("*/",p+2,StringComparison.Ordinal);
                if (p < 0) break;
                p++;
            } else if (c == ';') {
                VerifierAnnulation();
                IntPtr texte = N.Utf8(sql.Substring(i,p+1-i));
                try {
                    int complet = N.sqlite3_complete(texte);
                    if (complet == 1) return p+1;
                    if (complet != 0) throw new ErreurSql(complet,"Découpage SQL impossible.",-1);
                } finally { N.Free(texte); }
            }
        }
        return sql.Length;
    }

    // Ne jamais préparer le SQL qui précède le curseur (PRAGMA, objets absents).
    // Seul sqlite3_complete décide si le point-virgule finit l’instruction.
    void Courante(string sql, int curseur, out int debut, out int fin) {
        debut = fin = 0;
        int i = DebutSql(sql,0);
        while (i < sql.Length) {
            debut = i;
            fin = FinSql(sql,i);
            if (curseur < fin || (curseur == fin && (fin == sql.Length || Char.IsWhiteSpace(sql[fin])))) return;
            i = DebutSql(sql,fin);
        }
        if (fin == 0) throw new ArgumentException("Aucune instruction sous le curseur.");
    }

    internal string ExecuterRequete(string texte, int debut, int fin, bool courante, int plafond,
                                    Action<string> envoyer = null, object[] valeurs = null, bool lectureJointures = false) {
        if (plafond < (envoyer == null ? 1 : 0) || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
        if (String.IsNullOrWhiteSpace(texte) || texte.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        if (debut < 0 || fin < debut || fin > texte.Length) throw new ArgumentException("Sélection invalide.");
        var chrono = Stopwatch.StartNew();
        // Toute exécution de l'onglet, COMMIT, ROLLBACK et BEGIN compris, ferme d'abord le curseur gardé.
        FermerCurseur("execution");
        if (courante) Courante(texte,debut,out debut,out fin);
        else if (debut == fin) { debut = 0; fin = texte.Length; }
        string sql = texte.Substring(debut,fin-debut);
        DernierSql = sql;
        byte[] octets = Encoding.UTF8.GetBytes(sql);
        var jeux = new StringBuilder("{\"jeux\":[");
        var messages = new StringBuilder();
        var mesure = new Stopwatch();
        int depart = 0, indice = 0, sauvegarde = jeux.Length;
        long avant = 0;

        Action<int,Exception> bilan = delegate(int limite, Exception erreur) {
            int premier = DebutSql(sql,indice);
            int suivant = indice + Encoding.UTF8.GetCharCount(octets,depart,limite-depart);
            if (erreur != null && !annule && premier < suivant) {
                // La préparation peut échouer bien avant la fin du lot.
                suivant = FinSql(sql,premier);
            }
            int longueur = Math.Min(120,Math.Max(0,suivant-premier));
            if (longueur > 0 && Char.IsHighSurrogate(sql[premier+longueur-1])) longueur--;
            var message = new Hashtable {
                {"debut",debut+premier}, {"texte",sql.Substring(premier,longueur).TrimEnd()},
                {"dureeMs",mesure.ElapsedMilliseconds},
                {"fin",DateTimeOffset.Now.ToString("o",CultureInfo.InvariantCulture)},
                // changes64 conserve la dernière écriture après un SELECT ou un DDL.
                {"modifications",N.TotalChanges(db) == avant ? 0L : N.Changes(db)}
            };
            if (erreur != null) {
                var e = erreur as ErreurSql;
                if (DerniereErreur == null) DerniereErreur = erreur.Message;
                message["erreur"] = erreur.Message;
                message["code"] = e == null ? 0 : e.Code;
                message["codeEtendu"] = e == null ? 0 : e.CodeEtendu;
                message["position"] = e == null || e.Position < 0 || e.Position > octets.Length
                    ? -1 : debut + Encoding.UTF8.GetCharCount(octets,0,e.Position);
            }
            if (messages.Length > 0) messages.Append(',');
            Json.Ajouter(messages,message);
            indice = suivant;
        };
        try {
            if (lectureJointures) VerifierRequeteJointures(sql,valeurs);
            Action<int> debutInstruction =
                delegate(int offset) {
                    depart = offset;
                    sauvegarde = jeux.Length;
                    avant = N.TotalChanges(db);
                    mesure.Restart();
                };
            Action<int> finInstruction = delegate(int suite) { bilan(suite,null); };
            if (envoyer == null) EcrireJeux(jeux,sql,null,null,plafond,debutInstruction,finInstruction);
            // Seule la fenêtre SQL en flux garde un curseur, pas l'aperçu du concepteur de jointures.
            else DiffuserJeux(jeux,sql,valeurs,plafond,debutInstruction,finInstruction,envoyer,!lectureJointures);
            // Arrêter reçu après la dernière ligne lue : le drapeau d'interruption de SQLite resterait
            // levé tant que le curseur gardé est actif.
            if (annule) FermerCurseur("interruption");
        } catch (Exception e) {
            // Un curseur gardé avant l'erreur ne correspond plus au bilan.
            var erreurSql = e as ErreurSql;
            FermerCurseur(erreurSql != null && erreurSql.Code == 9 ? "interruption" : "erreur");
            if (!(e is ErreurSql) && !(e is ArgumentException)) throw;
            // Une ligne ou un jeu incomplet ne doit pas invalider les résultats précédents.
            jeux.Length = sauvegarde;
            bilan(octets.Length,e);
        }
        var etat = EtatRequete();
        jeux.Append("],\"messages\":[").Append(messages)
            .Append("],\"transaction\":").Append((bool)etat["transaction"] ? "true" : "false")
            .Append(",\"acces\":").Append(etat["acces"])
            .Append(",\"curseur\":");
        Json.Ajouter(jeux,etat["curseur"]);
        return jeux.Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }

    // Les lignes ne sont jamais accumulées dans le bilan terminal.
    // Avec garder, un jeu plafonné indique dans « suite » si sa lecture peut se poursuivre (F-101) :
    // ouverte (curseur gardé sur une ligne d'avance), complete (la ligne d'avance n'existe pas),
    // ecriture (l'instruction écrit) ou nonFinal (d'autres instructions suivent).
    void DiffuserJeux(StringBuilder jeux, string sql, object[] valeurs, int plafond, Action<int> avant,
                      Action<int> apres, Action<string> envoyer, bool garder) {
        int numero = 0, taille = 0;
        long nombre = 0;
        string entete = null, suite = null;
        var lignes = new StringBuilder();
        var delai = Stopwatch.StartNew();
        Action publier = delegate {
            VerifierAnnulation();
            envoyer(entete + lignes + "]}");
            lignes.Clear();
            taille = 0;
            delai.Restart();
        };
        Func<IntPtr,bool,bool> garderJeu = null;
        if (garder) garderJeu = delegate(IntPtr st, bool dernier) {
            // Appelé au plafond seulement. Jamais de curseur ouvert pour une instruction qui écrit,
            // RETURNING compris : elle est finalisée comme avant.
            if (entete == null) return false;
            if (N.sqlite3_stmt_readonly(st) == 0) { suite = "ecriture"; return false; }
            if (!dernier) { suite = "nonFinal"; return false; }
            // Les lignes du plafond partent avant la ligne d'avance, dont la recherche peut prendre du temps.
            if (taille > 0) publier();
            bool complet;
            if (GarderSiReste(st,numero-1,entete,nombre,out complet)) { suite = "ouverte"; return true; }
            // Fin pile au plafond : l'instruction est finalisée normalement, sans curseur ni verrou.
            if (complet) suite = "complete";
            return false;
        };
        Parcourir(sql,null,valeurs,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
                string[] noms = new string[n];
                for (int i=0;i<n;i++) noms[i] = N.PtrToStr(N.sqlite3_column_name(st,i));
                if (numero > 0) jeux.Append(',');
                entete = "{\"jeu\":" + numero++ + ",\"colonnes\":" + Json.Texte(noms) + ",\"lignes\":[";
                nombre = 0;
                suite = null;
            },
            delegate(IntPtr st,int n) {
                if (taille++ > 0) lignes.Append(',');
                lignes.Append('[');
                for (int i=0;i<n;i++) {
                    if (i>0) lignes.Append(',');
                    Json.Ajouter(lignes,Colonne(st,i));
                    if (lignes.Length > 32*1024*1024) throw new ArgumentException("Ligne trop volumineuse.");
                }
                lignes.Append(']');
                nombre++;
                if (taille >= 512 || lignes.Length >= 262144 || delai.ElapsedMilliseconds >= 80) publier();
            },avant,delegate(int fin) {
                // Parcourir a déjà finalisé l’instruction, même pour le dernier lot partiel, sauf curseur gardé.
                if (entete != null) {
                    if (taille > 0) publier();
                    LignesLues += nombre;
                    jeux.Append(entete).Append("],\"nombre\":").Append(nombre)
                        .Append(",\"plafondAtteint\":").Append(plafond > 0 && nombre == plafond ? "true" : "false");
                    if (suite != null) jeux.Append(",\"suite\":\"").Append(suite).Append('"');
                    jeux.Append('}');
                    entete = null;
                }
                apres(fin);
            },garderJeu);
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

public static class RequeteFichiers {
    static readonly Encoding Utf8 = new UTF8Encoding(false,true);

    static Hashtable Fichier(string chemin) {
        string nom = Path.GetFileName(chemin);
        if (!Regex.IsMatch(nom,@"\.(sql|txt)\z",RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) ||
            Regex.IsMatch(nom,@"^(con|prn|aux|nul|com[1-9]|lpt[1-9]) *\.",RegexOptions.IgnoreCase))
            throw new ArgumentException("Choisissez un fichier .sql ou .txt.");
        return new Hashtable {{"chemin",chemin},{"nom",nom}};
    }

    public static string Lire(string chemin) {
        var resultat = Fichier(chemin);
        byte[] b = File.ReadAllBytes(chemin);
        int debut = 0;
        Encoding enc = Utf8;
        if (b.Length >= 3 && b[0]==239 && b[1]==187 && b[2]==191) debut = 3;
        else if (b.Length >= 2 && ((b[0]==255 && b[1]==254) || (b[0]==254 && b[1]==255))) {
            enc = new UnicodeEncoding(b[0]==254,false,true);
            debut = 2;
        } else if (b.Length % 2 == 0) {
            // Sans BOM, rechercher les zéros alternés du préambule SQL.
            int pairs = 0, impairs = 0;
            for (int i=0;i<Math.Min(1024,b.Length);i+=2) {
                if (b[i]==0) pairs++;
                if (b[i+1]==0) impairs++;
            }
            if (pairs > 2*impairs || impairs > 2*pairs) enc = new UnicodeEncoding(pairs>impairs,false,true);
        }
        string texte;
        try { texte = enc.GetString(b,debut,b.Length-debut); }
        catch (DecoderFallbackException) {
            if (enc != Utf8 || debut != 0) throw;
            enc = Encoding.GetEncoding(1252);
            texte = enc.GetString(b);
        }
        if (texte.Contains("\0")) throw new ArgumentException("Le fichier contient des caractères nuls.");
        resultat["texte"] = texte;
        resultat["encodage"] = enc.WebName;
        return Json.Texte(resultat);
    }

    public static string Ecrire(string chemin, string texte, bool remplacer) {
        var resultat = Fichier(chemin);
        bool existe = File.Exists(chemin);
        if (existe && !remplacer) {
            resultat["confirmer"] = true;
            return Json.Texte(resultat);
        }
        // Préserver le fichier précédent en cas d’erreur et refuser une création concurrente.
        string temporaire = Path.Combine(Path.GetDirectoryName(chemin),Path.GetRandomFileName());
        var flux = new FileStream(temporaire,FileMode.CreateNew,FileAccess.Write,FileShare.None);
        try {
            using (flux) {
                byte[] octets = Utf8.GetBytes(texte);
                flux.Write(octets,0,octets.Length);
            }
            if (existe) File.Replace(temporaire,chemin,null);
            else File.Move(temporaire,chemin);
        } finally {
            if (File.Exists(temporaire)) File.Delete(temporaire);
        }
        return Json.Texte(resultat);
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;

public sealed partial class Session {
    public string ObjetRequete(string action,string type,string nom,string argument,string accord) {
        return Planifier(c => c.ObjetRequete(action,type,nom,argument,accord)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    // Une confirmation est propre à la connexion, à la demande et à son instantané.
    string accordObjet, demandeObjet;

    string ConfirmerObjet(string accord,string action,string type,string nom,string argument,
                          long version,object lignes,List<string> dependances) {
        string demande = Json.Texte(new object[]{action,type,nom,argument,version,lignes,dependances});
        bool accepte = accordObjet != null && accordObjet == accord && demandeObjet == demande;
        demandeObjet = accepte ? null : demande;
        accordObjet = accepte ? null : Guid.NewGuid().ToString("N");
        if (accepte) return null;
        return Json.Texte(new Hashtable {{"confirmer",true},{"accord",accordObjet},
            {"lignes",lignes},{"dependances",dependances}});
    }

    List<object[]> ObjetsRequete() {
        // sqlite_master plutôt que sqlite_schema (3.33) : même table, nom accepté par toutes les versions.
        return Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_master "+
                    "WHERE type IN ('table','view','trigger','index') AND sql IS NOT NULL ORDER BY rowid");
    }

    List<string> DependancesObjet(List<object[]> objets,string nom,bool table) {
        var resultat = new List<string>();
        foreach (var r in objets) {
            string type = (string)r[0], autre = (string)r[1];
            if (type == "table" && table) {
                foreach (var cle in Lire("PRAGMA main.foreign_key_list("+Identifiant(autre)+")")) {
                    if (MemeNom((string)cle[2],nom))
                        resultat.Add("Clé étrangère de "+autre+" ("+cle[3]+", ON DELETE "+cle[6]+")");
                }
            } else if (type == "trigger" || (type == "view" && !MemeNom(autre,nom))) {
                if ((type == "trigger" && MemeNom((string)r[2],nom)) ||
                    MotsVue((string)r[3]).Any(m => MemeNom(m.Valeur,nom)))
                    resultat.Add((type == "trigger" ? "Déclencheur " : "Vue ")+autre);
            }
        }
        return resultat;
    }

    internal string ObjetRequete(string action,string type,string nom,string argument,string accord) {
        bool table = type == "table";
        // Index et déclencheurs de l'explorateur : script CREATE ou DROP et suppression seulement.
        bool annexe = type == "index" || type == "trigger";
        if ((!table && type != "view" && !annexe) || String.IsNullOrEmpty(nom) || nom.Contains("\0") ||
            nom.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Table, vue, index ou déclencheur utilisateur attendu.");
        if (annexe && action != "script" && action != "supprimer")
            throw new ArgumentException("Opération indisponible pour cet objet.");
        bool lecture = action == "script" || action == "definition" || action == "tester";
        if (!lecture && LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (TransactionOuverte) throw new InvalidOperationException("Terminez la transaction de la base.");
        if (!table && action == "modifier")
            return ModifierVue(nom,nom,argument,null,action,accord);
        if (!table && action == "renommer")
            return ModifierVue(argument,nom,"",null,action,accord);

        Lire(lecture ? "BEGIN" : "BEGIN IMMEDIATE");
        try {
            var objets = ObjetsRequete();
            var objet = objets.Find(r => (string)r[0] == type && (string)r[1] == nom);
            if (objet == null) throw new ArgumentException("Objet introuvable. Actualisez le schéma.");
            string cible = "main."+Identifiant(nom);
            if (lecture) {
                string sql;
                int debut = 0;
                if (annexe) {
                    if (action != "script" || (argument != "CREATE" && argument != "DROP"))
                        throw new ArgumentException("Script indisponible pour cet objet.");
                    sql = argument == "CREATE" ? (string)objet[3]+";" :
                        (type == "index" ? "DROP INDEX " : "DROP TRIGGER ")+"\"main\"."+Identifiant(nom)+";";
                }
                else if (action == "script") sql = ScriptObjet(objets,objet,argument);
                else if (table) throw new ArgumentException("Vue attendue.");
                else if (action == "definition") sql = RenommerDeclaration((string)objet[3],nom,false);
                else {
                    string selection;
                    AnalyserVue(argument,nom,out selection,out debut);
                    sql = SelectionVue(selection);
                }
                Lire("COMMIT");
                return Json.Texte(new Hashtable {{"sql",sql},{"debut",debut}});
            }

            string commande;
            object lignes = null;
            if (action == "supprimer") {
                if (table) lignes = Lire("SELECT count(*) FROM "+cible)[0][0];
                commande = (table ? "DROP TABLE " : type == "view" ? "DROP VIEW " :
                            type == "index" ? "DROP INDEX " : "DROP TRIGGER ")+cible;
            } else if (table && action == "renommer" && !String.IsNullOrWhiteSpace(argument) && !argument.Contains("\0")) {
                commande = "ALTER TABLE "+cible+" RENAME TO "+Identifiant(argument);
            } else throw new ArgumentException("Opération ou nom invalide.");
            var dependances = annexe ? new List<string>() : DependancesObjet(objets,nom,table);
            long version = (long)Lire("PRAGMA main.schema_version")[0][0];
            string question = ConfirmerObjet(accord,action,type,nom,argument,version,lignes,dependances);
            if (question != null) {
                AnnulerTransaction();
                return question;
            }
            ExecuterDefinition(commande);
            Lire("COMMIT");
            return "{\"confirmer\":false}";
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    string ScriptObjet(List<object[]> objets,object[] objet,string script) {
        string nom = (string)objet[1], id = Identifiant(nom), cible = "\"main\"."+id;
        bool table = (string)objet[0] == "table";
        if (script == "CREATE") {
            var definitions = new List<string>{(string)objet[3]};
            if (table) foreach (string type in new[]{"index","trigger"})
                definitions.AddRange(objets.Where(r => (string)r[0] == type && MemeNom((string)r[2],nom))
                                           .Select(r => (string)r[3]));
            return String.Join(";\n\n",definitions)+";";
        }
        if (script == "DROP") return (table ? "DROP TABLE " : "DROP VIEW ")+cible+";";
        var infos = InfosColonnes(id);
        var visibles = infos.Where(r => (long)r[6] != 1).Select(r => Identifiant((string)r[1])).ToList();
        if (visibles.Count == 0) throw new ArgumentException("Aucune colonne disponible.");
        if (script == "SELECT") return "SELECT "+String.Join(", ",visibles)+"\nFROM "+cible+";";
        if (!table || (script != "INSERT" && script != "UPDATE" && script != "DELETE"))
            throw new ArgumentException("Script indisponible pour cet objet.");
        var colonnes = infos.Where(r => (long)r[6] == 0).Select(r => Identifiant((string)r[1])).ToList();
        if (script == "INSERT")
            return "INSERT INTO "+cible+" ("+String.Join(", ",colonnes)+")\nVALUES ("+
                String.Join(", ",colonnes.Select((c,i) => "@p"+(i+1)))+");";
        var cles = infos.Where(r => (long)r[5] > 0).OrderBy(r => (long)r[5])
                        .Select(r => Identifiant((string)r[1])).ToList();
        if (cles.Count == 0) {
            string rowid = new[]{"rowid","_rowid_","oid"}.FirstOrDefault(n => !infos.Any(r => MemeNom((string)r[1],n)));
            if (rowid == null) throw new ArgumentException("Aucune clé de ligne accessible.");
            cles.Add(Identifiant(rowid));
        }
        string filtre = "\nWHERE "+String.Join(" AND ",cles.Select((c,i) => c+" = @cle"+(i+1)))+";";
        if (script == "DELETE") return "DELETE FROM "+cible+filtre;
        var valeurs = colonnes.Except(cles).ToList();
        if (valeurs.Count == 0) valeurs = colonnes;
        return "UPDATE "+cible+"\nSET "+String.Join(", ",valeurs.Select((c,i) => c+" = @p"+(i+1)))+filtre;
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;

// Plan d’exécution estimé (F-145) : EXPLAIN QUERY PLAN de chaque instruction du texte.
// L’instruction elle-même n’est jamais exécutée : seule sa forme EXPLAIN QUERY PLAN est
// préparée puis parcourue, et ce parcours ne fait que décrire le plan choisi par SQLite.
public static class PlanRequete {
    public const int LignesMax = 10000;
    public const int InstructionsMax = 1000;
    public const int TexteMax = 1000;

    // Lit les colonnes par leur nom. Depuis 3.24 : id, parent, notused, detail (arbre).
    // Avant 3.24 : selectid, order, from, detail, sans lien de parenté (liste à plat).
    public static OrderedDictionary Convertir(string[] colonnes, IList<object[]> lignes) {
        if (colonnes == null || lignes == null) throw new ArgumentNullException("colonnes");
        Func<string,int> indice = delegate(string nom) {
            for (int i=0;i<colonnes.Length;i++)
                if (String.Equals(colonnes[i],nom,StringComparison.OrdinalIgnoreCase)) return i;
            return -1;
        };
        int detail = indice("detail"), id = indice("id"), parent = indice("parent");
        if (detail < 0) throw new ArgumentException("Format de plan inconnu : colonne detail absente.");
        bool arbre = id >= 0 && parent >= 0;
        int selectid = indice("selectid"), ordre = indice("order"), depuis = indice("from");
        var sortie = new ArrayList();
        foreach (object[] l in lignes) {
            var ligne = new OrderedDictionary();
            if (arbre) {
                ligne["id"] = l[id];
                ligne["parent"] = l[parent];
            } else {
                ligne["selectid"] = selectid < 0 ? null : l[selectid];
                ligne["order"] = ordre < 0 ? null : l[ordre];
                ligne["from"] = depuis < 0 ? null : l[depuis];
            }
            ligne["detail"] = l[detail] == null ? "" : Convert.ToString(l[detail],CultureInfo.InvariantCulture);
            sortie.Add(ligne);
        }
        var resultat = new OrderedDictionary();
        resultat["format"] = arbre ? "arbre" : "plat";
        resultat["lignes"] = sortie;
        return resultat;
    }
}

public sealed partial class Session {
    // Même connexion et même thread que l’exécution : transaction et tables temporaires de
    // l’onglet. Rien n’est noté dans l’historique.
    public string PlanEstime(string sql) {
        return Planifier(c => c.PlanEstime(sql)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    static readonly byte[] prefixePlan = Encoding.ASCII.GetBytes("EXPLAIN QUERY PLAN ");

    // Blancs et commentaires au sens de SQLite, sans franchir un point-virgule.
    static int BlancsPlan(string sql, int i) {
        while (i < sql.Length) {
            char c = sql[i];
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f') { i++; continue; }
            if (i+1 < sql.Length && c == '-' && sql[i+1] == '-') {
                int n = sql.IndexOf('\n',i+2);
                if (n < 0) return sql.Length;
                i = n+1;
            } else if (i+1 < sql.Length && c == '/' && sql[i+1] == '*') {
                int n = sql.IndexOf("*/",i+2,StringComparison.Ordinal);
                if (n < 0) return sql.Length;
                i = n+2;
            } else break;
        }
        return i;
    }

    static string MotPlan(string sql, int i) {
        int j = i;
        while (j < sql.Length) {
            char c = sql[j];
            bool lettre = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
            if (!lettre && !(j > i && ((c >= '0' && c <= '9') || c == '$'))) break;
            j++;
        }
        return sql.Substring(i,j-i).ToUpperInvariant();
    }

    internal string PlanEstime(string sql) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        var chrono = Stopwatch.StartNew();
        char[] car = sql.ToCharArray();
        byte[] octets = Encoding.UTF8.GetBytes(sql);
        int marge = prefixePlan.Length;
        var instructions = new ArrayList();
        bool tronque = false;
        // Zone native : une marge, puis le texte entier. Pour préparer une instruction, le préfixe
        // EXPLAIN QUERY PLAN est écrit juste avant elle, sur la marge ou sur le texte déjà traité :
        // aucune copie du reste du lot, quel que soit le nombre d’instructions.
        IntPtr zone = Marshal.AllocHGlobal(marge + octets.Length + 1);
        try {
            Marshal.Copy(octets,0,new IntPtr(zone.ToInt64()+marge),octets.Length);
            Marshal.WriteByte(zone,marge+octets.Length,0);
            int c = 0, b = 0;
            int i = DebutSql(sql,0);
            while (i < sql.Length) {
                if (instructions.Count >= PlanRequete.InstructionsMax) { tronque = true; break; }
                VerifierAnnulation();
                b += Encoding.UTF8.GetByteCount(car,c,i-c);
                c = i;
                int fin;
                instructions.Add(PlanInstruction(sql,car,octets,zone,i,b,out fin));
                if (fin <= i) fin = Math.Min(sql.Length,i+1);
                b += Encoding.UTF8.GetByteCount(car,c,fin-c);
                c = fin;
                i = DebutSql(sql,fin);
            }
        } finally { Marshal.FreeHGlobal(zone); }
        var etat = EtatRequete();
        var reponse = new OrderedDictionary();
        reponse["instructions"] = instructions;
        if (tronque) reponse["instructionsTronquees"] = true;
        reponse["transaction"] = etat["transaction"];
        reponse["acces"] = etat["acces"];
        reponse["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(reponse);
    }

    static OrderedDictionary EntreePlan(string sql, int debut, int fin) {
        int longueur = Math.Max(0,Math.Min(PlanRequete.TexteMax,fin-debut));
        if (longueur > 0 && Char.IsHighSurrogate(sql[debut+longueur-1])) longueur--;
        var entree = new OrderedDictionary();
        entree["debut"] = debut;
        entree["fin"] = fin;
        entree["texte"] = sql.Substring(debut,longueur).TrimEnd();
        if (fin-debut > PlanRequete.TexteMax) entree["tronque"] = true;
        return entree;
    }

    // L’échec d’une instruction (table créée plus haut dans le lot, faute de syntaxe…) ne
    // concerne qu’elle : le plan des suivantes est quand même demandé.
    OrderedDictionary ErreurPlan(string sql, int debut, out int fin, int code, int position) {
        string message = N.PtrToStr(N.sqlite3_errmsg(db)) ?? "Erreur SQLite.";
        int etendu = N.sqlite3_extended_errcode(db);
        fin = FinSql(sql,debut);
        var entree = EntreePlan(sql,debut,fin);
        entree["erreur"] = message;
        entree["code"] = code;
        entree["codeEtendu"] = etendu == 0 ? code : etendu;
        entree["position"] = position;
        return entree;
    }

    // debut : instruction en caractères UTF-16 ; octet : même position en octets UTF-8.
    OrderedDictionary PlanInstruction(string sql, char[] car, byte[] octets, IntPtr zone,
                                      int debut, int octet, out int fin) {
        // EXPLAIN ou EXPLAIN QUERY PLAN déjà écrit : planifier l’instruction qui le suit.
        int corps = debut;
        if (MotPlan(sql,debut) == "EXPLAIN") {
            corps = BlancsPlan(sql,debut+7);
            if (MotPlan(sql,corps) == "QUERY") {
                int plan = BlancsPlan(sql,corps+5);
                if (MotPlan(sql,plan) == "PLAN") corps = BlancsPlan(sql,plan+4);
            }
        }
        // Certaines pragmas agissent dès la préparation, même sous EXPLAIN (foreign_keys,
        // cache_size…) : une PRAGMA n’est jamais préparée ici.
        if (MotPlan(sql,corps) == "PRAGMA") {
            fin = FinSql(sql,debut);
            var pragma = EntreePlan(sql,debut,fin);
            pragma["sansPlan"] = "pragma";
            return pragma;
        }
        int octetCorps = octet + Encoding.UTF8.GetByteCount(car,debut,corps-debut);
        int marge = prefixePlan.Length;
        // Le préfixe recouvre la marge ou des octets d’instructions déjà traitées.
        Marshal.Copy(prefixePlan,0,new IntPtr(zone.ToInt64()+octetCorps),marge);
        IntPtr depart = new IntPtr(zone.ToInt64()+octetCorps);
        IntPtr st = IntPtr.Zero;
        try {
            IntPtr suite;
            int rc = N.sqlite3_prepare_v2(db,depart,-1,out st,out suite);
            if (rc != 0) {
                if (rc == 9 || annule) throw new ErreurSql(9,"Requête interrompue.",-1);
                int pos = N.PositionErreur(db);
                int position = -1;
                if (pos >= marge && pos - marge <= octets.Length - octetCorps)
                    position = corps + Encoding.UTF8.GetCharCount(octets,octetCorps,pos-marge);
                return ErreurPlan(sql,debut,out fin,rc,position);
            }
            int finOctets = (int)(suite.ToInt64()-zone.ToInt64()) - marge;
            finOctets = Math.Max(octetCorps,Math.Min(octets.Length,finOctets));
            fin = corps + Encoding.UTF8.GetCharCount(octets,octetCorps,finOctets-octetCorps);
            if (fin <= debut) fin = FinSql(sql,debut);
            var entree = EntreePlan(sql,debut,fin);
            if (st == IntPtr.Zero) {
                entree["sansPlan"] = "vide";
                return entree;
            }
            int n = N.sqlite3_column_count(st);
            string[] noms = new string[n];
            for (int k=0;k<n;k++) noms[k] = N.PtrToStr(N.sqlite3_column_name(st,k));
            var lignes = new List<object[]>();
            bool tronque = false;
            while (true) {
                VerifierAnnulation();
                int pas = N.sqlite3_step(st);
                if (pas == 101) break;
                if (pas != 100) {
                    if (pas == 9 || annule) throw new ErreurSql(9,"Requête interrompue.",-1);
                    int ignore;
                    var echec = ErreurPlan(sql,debut,out ignore,pas,-1);
                    echec["fin"] = fin;
                    return echec;
                }
                if (lignes.Count >= PlanRequete.LignesMax) { tronque = true; break; }
                object[] l = new object[n];
                for (int k=0;k<n;k++) l[k] = Colonne(st,k);
                lignes.Add(l);
            }
            if (lignes.Count == 0) {
                // BEGIN, COMMIT, CREATE TABLE, INSERT … VALUES : aucun accès à décrire.
                entree["sansPlan"] = "vide";
                return entree;
            }
            var plan = PlanRequete.Convertir(noms,lignes);
            entree["format"] = plan["format"];
            entree["lignes"] = plan["lignes"];
            if (tronque) entree["lignesTronquees"] = true;
            return entree;
        } finally {
            if (st != IntPtr.Zero) N.sqlite3_finalize(st);
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

// F-101 : lire la suite du dernier jeu plafonné de la fenêtre SQL sans réexécuter la requête.
// Le curseur reste une instruction préparée de l'onglet, utilisée seulement sur son thread propriétaire.
// Il est toujours placé sur une ligne lue d'avance et pas encore envoyée : un curseur ouvert garantit
// donc qu'il reste au moins une ligne, et la fin du jeu le ferme aussitôt, avec son verrou de lecture.
public sealed partial class Connexion {
    static int delaiCurseurMs = 10 * 60 * 1000;
    // Inactivité après laquelle le thread de l'onglet ferme le curseur : 10 minutes, réglable pour les essais.
    public static int DelaiCurseurMs {
        get { return delaiCurseurMs; }
        set {
            if (value < 1) throw new ArgumentOutOfRangeException("value","Délai d’au moins 1 ms attendu.");
            delaiCurseurMs = value;
        }
    }

    IntPtr curseur;
    int curseurJeu;
    // Lignes déjà envoyées pour ce jeu, ligne d'avance exclue.
    long curseurLignes;
    string curseurEntete, curseurFerme;
    readonly Stopwatch curseurInactif = new Stopwatch();

    internal bool CurseurOuvert { get { return curseur != IntPtr.Zero; } }

    // Vrai si le reste du lot ne contient que des blancs, des commentaires et des points-virgules :
    // SQLite n'y préparerait plus aucune instruction. Au moindre doute, la réponse est non.
    static bool FinDeLot(IntPtr p) {
        int i = 0;
        while (true) {
            byte c = Marshal.ReadByte(p,i);
            if (c == 0) return true;
            if (c == 32 || c == 9 || c == 10 || c == 12 || c == 13 || c == 59) { i++; continue; }
            byte d = Marshal.ReadByte(p,i+1);
            if (c == 45 && d == 45) {
                i += 2;
                while ((c = Marshal.ReadByte(p,i)) != 0 && c != 10) i++;
                continue;
            }
            // « /* » final est une barre oblique pour SQLite, un commentaire non fermé va jusqu'à la fin.
            if (c == 47 && d == 42 && Marshal.ReadByte(p,i+2) != 0) {
                int k = i + 2;
                while (true) {
                    byte e = Marshal.ReadByte(p,k);
                    if (e == 0) return true;
                    if (e == 42 && Marshal.ReadByte(p,k+1) == 47) break;
                    k++;
                }
                i = k + 2;
                continue;
            }
            return false;
        }
    }

    // Appelé au plafond, une fois les lignes du plafond envoyées : lit la ligne d'avance. Vrai si elle
    // existe, l'instruction devient alors le curseur ; faux si le jeu s'arrête pile au plafond. Une erreur
    // ou une interruption de cette lecture reste celle de l'instruction : la finalisation la signale.
    bool GarderSiReste(IntPtr st, int jeu, string entete, long lignes, out bool complet) {
        VerifierAnnulation();
        int rc = N.sqlite3_step(st);
        complet = rc == 101;
        if (rc != 100) return false;
        GarderCurseur(st,jeu,entete,lignes);
        return true;
    }

    // L'instruction appartient au curseur dès l'affectation finale : rien ne doit lever d'erreur ensuite.
    void GarderCurseur(IntPtr st, int jeu, string entete, long lignes) {
        curseurJeu = jeu;
        curseurEntete = entete;
        curseurLignes = lignes;
        curseurFerme = null;
        curseurInactif.Restart();
        curseur = st;
    }

    // Motifs : fin, demande, delai, execution, interruption, erreur, fermeture.
    internal void FermerCurseur(string motif) {
        if (curseur == IntPtr.Zero) return;
        IntPtr st = curseur;
        curseur = IntPtr.Zero;
        curseurEntete = null;
        curseurInactif.Reset();
        curseurFerme = motif;
        // Une instruction en lecture seule ne valide rien : son code de retour n'apporte rien ici.
        N.sqlite3_finalize(st);
    }

    // Attente maximale du thread propriétaire avant de contrôler l'inactivité, -1 sans curseur.
    internal int AttenteCurseur() {
        if (curseur == IntPtr.Zero) return -1;
        long reste = DelaiCurseurMs - curseurInactif.ElapsedMilliseconds;
        return reste <= 0 ? 0 : (int)Math.Min(reste,(long)Int32.MaxValue);
    }

    internal void ExpirerCurseur() {
        if (curseur != IntPtr.Zero && curseurInactif.ElapsedMilliseconds >= DelaiCurseurMs) FermerCurseur("delai");
    }

    // Après chaque travail de l'onglet. Un Arrêter reçu pendant un autre travail (état, plan) laisse le
    // drapeau d'interruption de SQLite levé tant qu'une instruction reste active : le curseur ne
    // pourrait plus avancer et toute instruction de la connexion échouerait. Il est donc fermé.
    internal void FermerCurseurInterrompu() {
        if (annule) FermerCurseur("interruption");
    }

    Hashtable DecrireCurseur() {
        if (curseur == IntPtr.Zero) return null;
        return new Hashtable {
            {"jeu",curseurJeu}, {"lignes",curseurLignes},
            {"delaiMs",Math.Max(0L,DelaiCurseurMs - curseurInactif.ElapsedMilliseconds)}
        };
    }

    // Lit au plus « nombre » lignes du curseur, par paquets NDJSON comme l'exécution, puis dit s'il en reste :
    // la première est la ligne d'avance déjà lue, et une nouvelle ligne d'avance suit la dernière envoyée.
    // Une erreur ou une interruption ferme le curseur : SQLite reprendrait sinon l'instruction au début.
    internal string LireSuite(int nombre, Action<string> envoyer) {
        if (nombre < 1 || nombre > 100000) throw new ArgumentException("Nombre de lignes hors limites (1 à 100 000).");
        if (curseur == IntPtr.Zero)
            throw new ArgumentException("Aucune suite à lire : le curseur de cet onglet est fermé. Exécutez de nouveau la requête.");
        var chrono = Stopwatch.StartNew();
        var delai = Stopwatch.StartNew();
        var lignes = new StringBuilder();
        string entete = curseurEntete;
        int jeu = curseurJeu, colonnes = N.sqlite3_column_count(curseur), taille = 0;
        long avant = curseurLignes, envoyees = 0;
        bool fin = false;
        Exception erreur = null;
        Action publier = delegate {
            VerifierAnnulation();
            envoyer(entete + lignes + "]}");
            envoyees += taille;
            lignes.Clear();
            taille = 0;
            delai.Restart();
        };
        try {
            for (long lues = 1; ; lues++) {
                // La ligne courante du curseur est lue mais pas encore envoyée.
                if (taille++ > 0) lignes.Append(',');
                lignes.Append('[');
                for (int i=0;i<colonnes;i++) {
                    if (i>0) lignes.Append(',');
                    Json.Ajouter(lignes,Colonne(curseur,i));
                    if (lignes.Length > 32*1024*1024) throw new ArgumentException("Ligne trop volumineuse.");
                }
                lignes.Append(']');
                // Le dernier paquet part avant la ligne d'avance, dont la recherche peut prendre du temps.
                if (lues == nombre || taille >= 512 || lignes.Length >= 262144 || delai.ElapsedMilliseconds >= 80) publier();
                VerifierAnnulation();
                int rc = N.sqlite3_step(curseur);
                if (rc == 101) { fin = true; break; }
                if (rc != 100) Verifier(rc,0);
                if (lues == nombre) break;
            }
            if (taille > 0) publier();
        } catch (Exception e) {
            var sql = e as ErreurSql;
            FermerCurseur(sql != null && sql.Code == 9 ? "interruption" : "erreur");
            if (sql == null && !(e is ArgumentException)) throw;
            erreur = e;
        }
        if (erreur == null) {
            if (fin) FermerCurseur("fin");
            // Arrêter reçu après la dernière ligne : le drapeau d'interruption de SQLite resterait levé
            // tant que le curseur est actif et ferait échouer la lecture suivante.
            else if (annule) FermerCurseur("interruption");
            else {
                curseurLignes = avant + envoyees;
                curseurInactif.Restart();
            }
        }
        var messages = new ArrayList();
        if (erreur != null) {
            var e = erreur as ErreurSql;
            messages.Add(new Hashtable {
                {"suite",true}, {"jeu",jeu}, {"lues",envoyees}, {"erreur",erreur.Message},
                {"code",e == null ? 0 : e.Code}, {"codeEtendu",e == null ? 0 : e.CodeEtendu}, {"position",-1},
                {"modifications",0L}, {"dureeMs",chrono.ElapsedMilliseconds},
                {"fin",DateTimeOffset.Now.ToString("o",CultureInfo.InvariantCulture)}
            });
        }
        var etat = EtatRequete();
        etat["suite"] = new Hashtable {
            {"jeu",jeu}, {"lues",envoyees}, {"nombre",avant + envoyees}, {"reste",CurseurOuvert}
        };
        etat["messages"] = messages;
        etat["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(etat);
    }
}

public sealed partial class Session {
    // Même transport que l'exécution : paquets bornés, interruption par la route interrompre.
    public void DiffuserSuite(int nombre, Stream sortie) {
        DiffuserLots((c,envoyer) => c.LireSuite(nombre,envoyer),sortie);
    }

    public string FermerCurseur() {
        return Planifier(c => {
            bool ouvert = c.CurseurOuvert;
            c.FermerCurseur("demande");
            var etat = c.EtatRequete();
            etat["ferme"] = ouvert;
            return Json.Texte(etat);
        }).GetAwaiter().GetResult();
    }

    // Écriture HTTP en échec après la fin du travail : le curseur peut compter des lignes que le client
    // n'a pas reçues. Une session déjà en fermeture ferme son curseur avec elle.
    void FermerCurseurApresCoupure() {
        try { Planifier(c => { c.FermerCurseur("erreur"); return null; }).GetAwaiter().GetResult(); }
        catch (Exception) { }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;

public sealed partial class Session {
    public string ModifierVue(string nom, string ancien, string sql, long? confirmation) {
        return Planifier(c => c.ModifierVue(nom,ancien,sql,confirmation)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    // Conserver les positions exactes pour réécrire seulement les noms déclarés.
    sealed class MotVue {
        public int Debut, Fin;
        public string Valeur;
        public bool Cite;
        public bool Est(string mot) { return !Cite && String.Equals(Valeur,mot,StringComparison.OrdinalIgnoreCase); }
        public string Remplacer(string sql,string nom) {
            return sql.Substring(0,Debut) + Identifiant(nom) + sql.Substring(Fin);
        }
    }

    static IEnumerable<MotVue> MotsVue(string sql) {
        int i = 0;
        while ((i = DebutSql(sql,i)) < sql.Length) {
            int debut = i;
            char c = sql[i++];
            bool cite = "'\"[\x60".IndexOf(c) >= 0;
            string valeur;
            if (cite) {
                char fin = c == '[' ? ']' : c;
                while (true) {
                    int p = sql.IndexOf(fin,i);
                    if (p < 0) throw new ArgumentException("Délimiteur SQL non fermé.");
                    i = p+1;
                    if (c == '[' || i >= sql.Length || sql[i] != fin) break;
                    i++;
                }
                valeur = sql.Substring(debut+1,i-debut-2).Replace(new string(fin,2),fin.ToString());
            } else {
                if (CaractereNom(c)) while (i < sql.Length && CaractereNom(sql[i])) i++;
                valeur = sql.Substring(debut,i-debut);
            }
            yield return new MotVue {Debut=debut,Fin=i,Valeur=valeur,Cite=cite};
        }
    }

    static bool CaractereNom(char c) {
        return c >= 128 || Char.IsLetterOrDigit(c) || c == '_' || c == '$';
    }

    string SelectionVue(string sql) {
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        int debut = DebutSql(sql,0), fin = FinSql(sql,debut);
        if (DebutSql(sql,fin) != sql.Length) throw new ArgumentException("Une seule instruction SELECT est attendue.");
        sql = sql.Substring(debut,fin-debut);
        bool premier = true, selection = false;
        int profondeur = 0;
        foreach (var mot in MotsVue(sql)) {
            if (premier && !mot.Est("WITH") && !mot.Est("SELECT")) break;
            premier = false;
            if (mot.Est("(")) profondeur++;
            else if (mot.Est(")")) profondeur--;
            else if (profondeur == 0) {
                if (mot.Est("SELECT")) { selection = true; break; }
                if (mot.Est("DELETE") || mot.Est("UPDATE") || mot.Est("REPLACE") || mot.Est("INSERT") || mot.Est("VALUES")) break;
            }
        }
        if (!selection) throw new ArgumentException("Une seule instruction SELECT ou WITH … SELECT est attendue.");
        using (Preparer(sql)) { } // SQLite valide le texte, sans exécuter la sélection.
        return sql;
    }

    static string RenommerDeclaration(string sql,string nom,bool declencheur) {
        bool suivant = false;
        foreach (var mot in MotsVue(sql)) {
            if (suivant) return mot.Remplacer(sql,nom);
            suivant = mot.Est(declencheur ? "ON" : "VIEW");
        }
        throw new ArgumentException("Définition SQL impossible à relire.");
    }

    void ExecuterDefinition(string sql) {
        using (var instruction = Preparer(sql)) instruction.Avancer();
    }

    // Le nom est imposé par l’onglet. Conserver la liste facultative des colonnes.
    string AnalyserVue(string sql,string nom,out string selection,out int debut) {
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        int fin = FinSql(sql,DebutSql(sql,0));
        if (DebutSql(sql,fin) != sql.Length) throw new ArgumentException("Une seule instruction CREATE VIEW est attendue.");
        sql = sql.Substring(0,fin);
        var mots = MotsVue(sql).ToList();
        if (mots.Count < 5 || !mots[0].Est("CREATE") || !mots[1].Est("VIEW"))
            throw new ArgumentException("Une seule instruction CREATE VIEW est attendue.");
        int i = 2;
        if (MemeNom(mots[i].Valeur,"main") && mots[i+1].Est(".")) i += 2;
        if (!MemeNom(mots[i].Valeur,nom))
            throw new ArgumentException("Conservez le nom de la vue ou utilisez la commande Renommer…");
        int suite = mots[i++].Fin;
        if (i < mots.Count && mots[i].Est("(")) {
            while (i < mots.Count && !mots[i].Est(")")) i++;
            i++;
        }
        if (i >= mots.Count || !mots[i].Est("AS") || i+1 >= mots.Count)
            throw new ArgumentException("AS suivi d’une sélection est attendu.");
        debut = mots[i+1].Debut;
        selection = sql.Substring(debut);
        return "CREATE VIEW main."+Identifiant(nom)+sql.Substring(suite);
    }

    internal string ModifierVue(string nom,string ancien,string sql,long? confirmation,
                                string operation = null,string accord = null) {
        if (LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (TransactionOuverte) throw new InvalidOperationException("Terminez la transaction avant de modifier une vue.");
        if (String.IsNullOrWhiteSpace(nom) || nom.Contains("\0")) throw new ArgumentException("Nom de vue invalide.");
        bool renommer = ancien != null && operation != "modifier";
        string cible = ancien ?? nom;
        Lire("BEGIN IMMEDIATE");
        try {
            long version = (long)Lire("PRAGMA main.schema_version")[0][0];
            string definition = null;
            var objets = ObjetsRequete();
            foreach (var r in objets) {
                if ((string)r[0] == "trigger") continue;
                if (MemeNom((string)r[1],cible) && (string)r[0] == "view") definition = (string)r[3];
                else if (MemeNom((string)r[1],nom)) throw new ArgumentException("Ce nom est déjà utilisé.");
            }
            if (ancien != null && definition == null) throw new ArgumentException("Vue introuvable.");
            string creation, selection;
            int debut;
            if (operation == "modifier") creation = AnalyserVue(sql,nom,out selection,out debut);
            else creation = renommer ? RenommerDeclaration(definition,nom,false)
                : "CREATE VIEW main." + Identifiant(nom) + " AS " + SelectionVue(sql);
            var declencheurs = new List<string>();
            if (definition != null) {
                var dependances = DependancesObjet(objets,cible,false);
                foreach (var r in objets)
                    if ((string)r[0] == "trigger" && MemeNom((string)r[2],cible)) declencheurs.Add((string)r[3]);
                string question = null;
                if (operation != null)
                    question = ConfirmerObjet(accord,operation,"view",cible,creation,version,null,dependances);
                else if (confirmation != version)
                    question = Json.Texte(new Hashtable {{"confirmer",true},{"version",version},{"dependances",dependances}});
                if (question != null) {
                    AnnulerTransaction();
                    return question;
                }
                ExecuterDefinition("DROP VIEW main." + Identifiant(cible));
            }
            ExecuterDefinition(creation);
            using (Preparer("SELECT * FROM main." + Identifiant(nom) + " LIMIT 0")) { }
            foreach (string trigger in declencheurs)
                ExecuterDefinition(renommer ? RenommerDeclaration(trigger,nom,true) : trigger);
            Lire("COMMIT");
            return "{\"confirmer\":false}";
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    // NOCASE de SQLite ne replie que les lettres ASCII.
    static bool MemeNom(string a,string b) {
        if (a.Length != b.Length) return false;
        for (int i=0;i<a.Length;i++) {
            if (a[i] == b[i]) continue;
            if (a[i] >= 128 || b[i] >= 128 || Char.ToUpperInvariant(a[i]) != Char.ToUpperInvariant(b[i])) return false;
        }
        return true;
    }
}
}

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
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

// Options d'une génération de script (F-159, F-160, F-065). La route du module les renseigne
// depuis le JSON reçu ; Scripts.Valider les contrôle avant toute lecture de la base.
public sealed class OptionsScript {
    public bool Schema = true, Donnees = true, Transaction = true, ClesEtrangeresOff = true, Sequence = true;
    // « aucun » : CREATE seul ; « si-absent » : CREATE … IF NOT EXISTS ;
    // « remplacer » : DROP … IF EXISTS de chaque objet, regroupés en tête du script, puis CREATE.
    public string Existants = "aucun";
    public int LignesParInsert = 100;
    public string[] Tables = new string[0], Vues = new string[0], Index = new string[0], Declencheurs = new string[0];
}

// Le script dépasse la taille admise pour l'aperçu et le presse-papiers.
public sealed class ScriptTropGrand : Exception {
    public ScriptTropGrand(string message) : base(message) { }
}

// Génération de scripts SQL (module « scripts »). Toute la lecture passe par une connexion
// dédiée, ouverte en lecture seule (READONLY et query_only), dans une seule transaction de
// lecture : le script décrit un état validé unique de la base, qui n'est jamais modifiée.
public static class Scripts {
    // Aperçu et presse-papiers : 4 Mi caractères (unités UTF-16), soit 4 194 304.
    public const int LimiteApercu = 4 * 1024 * 1024;
    public const int LignesParInsertMax = 1000;
    // Une instruction INSERT est close dès 1 Mi caractères, même avant son nombre de lignes.
    public const int TailleInstructionMax = 1024 * 1024;
    static readonly ConcurrentDictionary<string, CancellationTokenSource> enCours =
        new ConcurrentDictionary<string, CancellationTokenSource>();

    public static bool Interrompre(string travail) {
        CancellationTokenSource jeton;
        if (travail == null || !enCours.TryGetValue(travail, out jeton)) return false;
        jeton.Cancel();
        return true;
    }

    public static void Ecrire(Stream flux, Hashtable paquet) {
        byte[] octets = Encoding.UTF8.GetBytes(Json.Texte(paquet) + "\n");
        flux.Write(octets, 0, octets.Length);
        flux.Flush();
    }

    // Catalogue du document : tables (y compris virtuelles, sans leurs tables auxiliaires),
    // vues, index explicites et déclencheurs de main, lus sur une connexion dédiée.
    public static string Objets(string source) {
        using (var c = new Connexion(source, true, false)) return c.ObjetsScripts();
    }

    public static void Valider(OptionsScript o) {
        if (o == null) throw new ArgumentNullException("o");
        if (!o.Schema && !o.Donnees) throw new ArgumentException("Choisissez le schéma, les données ou les deux.");
        if (o.Existants != "aucun" && o.Existants != "si-absent" && o.Existants != "remplacer")
            throw new ArgumentException("Traitement des objets existants inconnu.");
        if (o.LignesParInsert < 1 || o.LignesParInsert > LignesParInsertMax)
            throw new ArgumentException("Le nombre de lignes par INSERT va de 1 à " + Milliers(LignesParInsertMax) + ".");
        foreach (var liste in new[] { o.Tables, o.Vues, o.Index, o.Declencheurs })
            if (liste == null || liste.Any(n => String.IsNullOrEmpty(n) || n.IndexOf('\0') >= 0))
                throw new ArgumentException("Nom d’objet invalide.");
        if (o.Tables.Length + o.Vues.Length + o.Index.Length + o.Declencheurs.Length == 0)
            throw new ArgumentException("Aucun objet sélectionné.");
    }

    // Sans destination, le texte part dans les paquets NDJSON (champ « texte ») pour l'aperçu.
    // Avec une destination, il est écrit en UTF-8 sans BOM dans un fichier temporaire du même
    // dossier, qui remplace ensuite la destination. Le fichier temporaire disparaît en cas
    // d'échec ou d'interruption.
    public static Hashtable Generer(string source, OptionsScript options, string travail,
                                    string destination, bool remplacer, Stream flux) {
        if (flux == null) throw new ArgumentNullException("flux");
        if (travail == null || !Regex.IsMatch(travail, @"\A[0-9a-f]{16,64}\z"))
            throw new ArgumentException("Identifiant de génération invalide.");
        Valider(options);
        var jeton = new CancellationTokenSource();
        if (!enCours.TryAdd(travail, jeton)) throw new InvalidOperationException("Cette génération est déjà en cours.");
        var chrono = Stopwatch.StartNew();
        bool fichierDemande = !String.IsNullOrEmpty(destination);
        string temporaire = null;
        StreamWriter fichier = null;
        try {
            if (fichierDemande) {
                if (String.Equals(Path.GetFullPath(source), Path.GetFullPath(destination), StringComparison.OrdinalIgnoreCase))
                    throw new ArgumentException("La destination ne peut être la base elle-même.");
                string candidat = Path.Combine(Path.GetDirectoryName(destination),
                    "." + Path.GetFileName(destination) + "." + travail + ".partiel");
                var fluxFichier = new FileStream(candidat, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                // Ne nettoyer que le fichier effectivement créé par ce travail.
                temporaire = candidat;
                try { fichier = new StreamWriter(fluxFichier, new UTF8Encoding(false), 1 << 16); }
                catch { fluxFichier.Dispose(); throw; }
            }
            var sortie = new SortieScript(flux, fichier, jeton.Token);
            Hashtable bilan;
            using (var c = new Connexion(source, true, false))
            using (jeton.Token.Register(c.Interrompre)) {
                try { bilan = c.GenererScript(options, sortie, Path.GetFileName(source)); }
                catch (ErreurSql) {
                    if (jeton.IsCancellationRequested) throw new OperationCanceledException("Génération interrompue.");
                    throw;
                }
            }
            sortie.Etape = "fin";
            sortie.Objet = null;
            sortie.Signaler(true);
            if (fichierDemande) {
                fichier.Dispose();
                fichier = null;
                if (jeton.IsCancellationRequested) throw new OperationCanceledException("Génération interrompue.");
                bilan["octets"] = new FileInfo(temporaire).Length;
                if (File.Exists(destination)) {
                    if (!remplacer) throw new IOException("Le fichier de destination est apparu pendant la génération.");
                    File.Replace(temporaire, destination, null);
                } else File.Move(temporaire, destination);
                temporaire = null;
                bilan["chemin"] = destination;
            }
            bilan["caracteres"] = sortie.Caracteres;
            bilan["instructions"] = sortie.Instructions;
            bilan["dureeMs"] = chrono.ElapsedMilliseconds;
            return bilan;
        } finally {
            if (fichier != null) { try { fichier.Dispose(); } catch { } }
            CancellationTokenSource retire;
            enCours.TryRemove(travail, out retire);
            if (temporaire != null) { try { if (File.Exists(temporaire)) File.Delete(temporaire); } catch { } }
        }
    }

    // Écriture exacte d'un réel fini et non nul : mantisse entière convertie en REAL, puis
    // multipliée ou divisée par des puissances de deux. Chaque étape est exacte en binaire.
    // Sert quand la DLL ne relit pas à l'identique l'écriture décimale (voir docs\SCRIPTS.md).
    public static string ReelExact(double d) {
        if (Double.IsNaN(d) || Double.IsInfinity(d) || d == 0) throw new ArgumentException("Réel fini et non nul attendu.");
        long bits = BitConverter.DoubleToInt64Bits(d);
        int exposant = (int)((bits >> 52) & 0x7FF);
        long mantisse = bits & 0xFFFFFFFFFFFFFL;
        if (exposant == 0) exposant = 1; else mantisse |= 1L << 52;
        exposant -= 1075;
        while ((mantisse & 1) == 0 && exposant < 0) { mantisse >>= 1; exposant++; }
        var b = new StringBuilder("(CAST(");
        if (bits < 0) b.Append('-');
        b.Append(mantisse.ToString(CultureInfo.InvariantCulture)).Append(" AS REAL)");
        while (exposant != 0) {
            int pas = Math.Min(52, Math.Abs(exposant));
            b.Append(exposant > 0 ? '*' : '/').Append((1L << pas).ToString(CultureInfo.InvariantCulture));
            exposant += exposant > 0 ? -pas : pas;
        }
        return b.Append(')').ToString();
    }

    internal static string Milliers(long n) {
        string s = Math.Abs(n).ToString(CultureInfo.InvariantCulture);
        var b = new StringBuilder();
        for (int i = 0; i < s.Length; i++) {
            if (i > 0 && (s.Length - i) % 3 == 0) b.Append(' ');
            b.Append(s[i]);
        }
        return (n < 0 ? "-" : "") + b.ToString();
    }
}

// Écriture décimale des réels, calculée ici plutôt que par ToString : le « G17 » de .NET Framework
// (PowerShell 5.1) n'est pas toujours correctement arrondi, celui de .NET (PowerShell 7) l'est. Le
// script ne dépend ainsi que de la base et de la DLL qui contrôle la relecture.
internal static class Decimales {
    const uint Base = 1000000000;

    // Chiffres significatifs exacts (sans zéros de tête ni de queue) d'un réel fini non nul, et
    // exposant décimal du premier chiffre : valeur = N × 2^e, soit N × 5^-e × 10^e si e < 0.
    internal static string Exacts(double d, out int exposant10) {
        long bits = BitConverter.DoubleToInt64Bits(d);
        int e = (int)((bits >> 52) & 0x7FF);
        long m = bits & 0xFFFFFFFFFFFFFL;
        if (e == 0) e = 1; else m |= 1L << 52;
        e -= 1075;
        while ((m & 1) == 0) { m >>= 1; e++; }
        // Entier en base 10^9, poids faibles d'abord ; m < 2^53 tient sur deux tranches.
        var n = new List<uint> { (uint)(m % Base), (uint)(m / Base) };
        int decalage = 0;
        if (e >= 0) {
            for (int k = e; k > 0; k -= 31) Multiplier(n, 1u << Math.Min(31, k));
        } else {
            for (int k = -e; k > 0; k -= 13) {
                uint p = 1;
                for (int j = Math.Min(13, k); j > 0; j--) p *= 5;
                Multiplier(n, p);
            }
            decalage = e;
        }
        while (n.Count > 1 && n[n.Count - 1] == 0) n.RemoveAt(n.Count - 1);
        var b = new StringBuilder(n.Count * 9);
        b.Append(n[n.Count - 1].ToString(CultureInfo.InvariantCulture));
        for (int i = n.Count - 2; i >= 0; i--) b.Append(n[i].ToString("D9", CultureInfo.InvariantCulture));
        exposant10 = b.Length - 1 + decalage;
        int fin = b.Length;
        while (fin > 1 && b[fin - 1] == '0') fin--;
        return b.ToString(0, fin);
    }

    static void Multiplier(List<uint> n, uint facteur) {
        ulong retenue = 0;
        for (int i = 0; i < n.Count; i++) {
            ulong p = (ulong)n[i] * facteur + retenue;
            n[i] = (uint)(p % Base);
            retenue = p / Base;
        }
        while (retenue > 0) { n.Add((uint)(retenue % Base)); retenue /= Base; }
    }

    // Arrondi au plus proche sur « precision » chiffres significatifs, au chiffre pair à égalité.
    internal static string Arrondir(string chiffres, int precision, ref int exposant10) {
        if (chiffres.Length <= precision) return chiffres;
        char suivant = chiffres[precision];
        bool reste = chiffres.Length > precision + 1;
        bool monter = suivant > '5' || (suivant == '5' && (reste || (chiffres[precision - 1] - '0') % 2 == 1));
        char[] t = chiffres.ToCharArray(0, precision);
        if (monter) {
            int i = precision - 1;
            while (i >= 0 && t[i] == '9') { t[i] = '0'; i--; }
            if (i < 0) { exposant10++; return "1"; }
            t[i]++;
        }
        int fin = precision;
        while (fin > 1 && t[fin - 1] == '0') fin--;
        return new string(t, 0, fin);
    }

    // Notation décimale entre 1e-6 et 1e21, scientifique au-delà (règles de JavaScript), avec
    // toujours un point ou un exposant : SQLite y lit un REAL, jamais un INTEGER.
    internal static string Ecrire(string chiffres, int exposant10, bool negatif) {
        int k = chiffres.Length, n = exposant10 + 1;
        var b = new StringBuilder(k + 8);
        if (negatif) b.Append('-');
        if (k <= n && n <= 21) b.Append(chiffres).Append('0', n - k).Append(".0");
        else if (0 < n && n <= 21) b.Append(chiffres, 0, n).Append('.').Append(chiffres, n, k - n);
        else if (-6 < n && n <= 0) b.Append("0.").Append('0', -n).Append(chiffres);
        else {
            b.Append(chiffres[0]);
            if (k > 1) b.Append('.').Append(chiffres, 1, k - 1);
            b.Append(n - 1 < 0 ? "e-" : "e+").Append(Math.Abs(n - 1).ToString(CultureInfo.InvariantCulture));
        }
        return b.ToString();
    }
}

// Sortie d'une génération : fichier, ou texte de l'aperçu remis dans les paquets de progression.
// Un paquet part au plus toutes les 150 ms, ou dès 64 Ki caractères d'aperçu en attente.
internal sealed class SortieScript {
    readonly Stream flux;
    readonly TextWriter fichier;
    readonly CancellationToken jeton;
    readonly StringBuilder apercu = new StringBuilder();
    readonly Stopwatch chrono = Stopwatch.StartNew();
    long dernier = -1000;
    internal long Caracteres, Instructions, Objets, TotalObjets, Lignes, TotalLignes;
    internal string Etape = "lecture", Objet;

    internal SortieScript(Stream flux, TextWriter fichier, CancellationToken jeton) {
        this.flux = flux;
        this.fichier = fichier;
        this.jeton = jeton;
    }

    internal void Ecrire(string texte) {
        Caracteres += texte.Length;
        if (fichier != null) { fichier.Write(texte); return; }
        if (Caracteres > Scripts.LimiteApercu)
            throw new ScriptTropGrand("Le script dépasse la limite de l’aperçu (" + Scripts.Milliers(Scripts.LimiteApercu) +
                " caractères) : choisissez un fichier .sql comme destination.");
        apercu.Append(texte);
    }

    internal void Signaler(bool forcer) {
        if (jeton.IsCancellationRequested) throw new OperationCanceledException("Génération interrompue.");
        long maintenant = chrono.ElapsedMilliseconds;
        if (!forcer && maintenant - dernier < 150 && apercu.Length < 65536) return;
        dernier = maintenant;
        var paquet = new Hashtable {
            {"etape",Etape},{"objet",Objet},{"objets",Objets},{"totalObjets",TotalObjets},
            {"lignes",Lignes},{"totalLignes",TotalLignes},{"caracteres",Caracteres}
        };
        if (apercu.Length > 0) {
            paquet["texte"] = apercu.ToString();
            apercu.Clear();
        }
        Scripts.Ecrire(flux, paquet);
    }
}

public sealed partial class Connexion {
    internal string ObjetsScripts() {
        Lire("BEGIN");
        try {
            var objets = GenerateurScript.Catalogue(this);
            bool sequence = GenerateurScript.SequenceExiste(this);
            Lire("COMMIT");
            return Json.Texte(new Hashtable {
                {"tables", objets.Where(x => x.Type == "table").Select(x => new Hashtable {
                    {"nom",x.Nom},{"virtuelle",x.Virtuelle},{"module",x.Module},{"sansRowid",x.SansRowid},
                    {"strict",x.Strict},{"autoincrement",x.Autoincrement}}).ToList()},
                {"vues", objets.Where(x => x.Type == "view").Select(x => new Hashtable {{"nom",x.Nom}}).ToList()},
                {"index", objets.Where(x => x.Type == "index").Select(x => new Hashtable {
                    {"nom",x.Nom},{"table",x.Table},{"unique",x.Unique}}).ToList()},
                {"declencheurs", objets.Where(x => x.Type == "trigger").Select(x => new Hashtable {
                    {"nom",x.Nom},{"table",x.Table}}).ToList()},
                {"sequence", sequence}
            });
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    // Toute la lecture se fait dans une seule transaction : le script décrit un état validé unique.
    internal Hashtable GenererScript(OptionsScript options, SortieScript sortie, string nomBase) {
        Lire("BEGIN");
        var generateur = new GenerateurScript(this, options, sortie);
        try {
            var bilan = generateur.Generer(nomBase);
            generateur.Liberer();
            Lire("COMMIT");
            return bilan;
        } catch {
            generateur.Liberer();
            AnnulerTransaction();
            throw;
        }
    }

    sealed class GenerateurScript {
        internal sealed class Objet {
            public string Type, Nom, Table, Sql, Module;
            public long Rang;
            public bool Virtuelle, SansRowid, Strict, Autoincrement, Unique;
        }

        sealed class Donnees {
            public Objet Table;
            public string Selection, Insertion;
            public long Nombre;
        }

        static readonly UTF8Encoding Utf8Strict = new UTF8Encoding(false, true);
        static readonly char[] Hexa = "0123456789ABCDEF".ToCharArray();
        // Au-delà, une concaténation de littéraux et de char() est regroupée par parenthèses en
        // arbre équilibré : SQLite limite la profondeur d'une expression à 1 000 par défaut.
        const int TermesEnChaine = 64;
        readonly Connexion c;
        readonly OptionsScript o;
        readonly SortieScript s;
        readonly List<string> avertissements = new List<string>();
        byte[] tampon = new byte[256];
        Instruction relecture;

        internal GenerateurScript(Connexion c, OptionsScript o, SortieScript s) {
            this.c = c;
            this.o = o;
            this.s = s;
        }

        internal void Liberer() {
            if (relecture != null) relecture.Dispose();
            relecture = null;
        }

        internal static bool SequenceExiste(Connexion c) {
            return c.Lire("SELECT 1 FROM main.sqlite_master WHERE type='table' AND name='sqlite_sequence'").Count > 0;
        }

        // Objets scriptables de main, dans l'ordre de sqlite_master : ni objets internes (sqlite_*),
        // ni index automatiques, ni tables auxiliaires des tables virtuelles, que leur module recrée.
        internal static List<Objet> Catalogue(Connexion c) {
            var lignes = c.Lire("SELECT type,name,tbl_name,sql,rowid FROM main.sqlite_master ORDER BY rowid");
            var virtuelles = lignes.Where(r => (r[0] as string) == "table" && Virtuelle(r[3])).Select(r => (string)r[1]).ToList();
            var liste = new List<Objet>();
            foreach (var r in lignes) {
                string type = r[0] as string, nom = r[1] as string, sql = r[3] as string;
                if (nom == null || sql == null) continue;
                if (type != "table" && type != "view" && type != "index" && type != "trigger") continue;
                if (nom.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)) continue;
                var x = new Objet { Type = type, Nom = nom, Table = r[2] as string ?? nom, Sql = sql, Rang = Convert.ToInt64(r[4]) };
                string neutre = Neutraliser(sql);
                if (type == "table") {
                    x.Virtuelle = Virtuelle(sql);
                    if (x.Virtuelle) {
                        var module = Regex.Match(neutre, @"\bUSING\s+([A-Za-z_][A-Za-z0-9_]*)", RegexOptions.IgnoreCase);
                        x.Module = module.Success ? module.Groups[1].Value.ToLowerInvariant() : null;
                    } else {
                        // Avant 3.37, InfoTable range parmi les auxiliaires tout nom préfixé par une table
                        // virtuelle : seuls les suffixes connus des modules sont alors écartés.
                        object[] info = c.InfoTable(nom);
                        string genre = info != null ? info[2] as string : null;
                        if (genre == "shadow" && (N.Version >= 3037000 || Auxiliaire(nom, virtuelles))) continue;
                        x.SansRowid = info != null && Convert.ToInt64(info[4]) != 0;
                        // En repli, ignorer aussi les commentaires et noms cités dans les options.
                        if (N.Version < 3037000) {
                            int fin = neutre.LastIndexOf(')');
                            x.SansRowid = fin >= 0 && Regex.IsMatch(neutre.Substring(fin + 1), @"\bWITHOUT\s+ROWID\b", RegexOptions.IgnoreCase);
                        }
                        x.Strict = info != null && info.Length > 5 && Convert.ToInt64(info[5]) != 0;
                        x.Autoincrement = Regex.IsMatch(neutre, @"\bAUTOINCREMENT\b", RegexOptions.IgnoreCase);
                    }
                } else if (type == "index") {
                    x.Unique = Regex.IsMatch(neutre, @"^\s*CREATE\s+UNIQUE\b", RegexOptions.IgnoreCase);
                }
                liste.Add(x);
            }
            return liste;
        }

        static bool Auxiliaire(string nom, List<string> virtuelles) {
            foreach (string v in virtuelles)
                if (nom.Length > v.Length + 1 && nom.StartsWith(v + "_", StringComparison.OrdinalIgnoreCase) &&
                    Array.IndexOf(SuffixesAuxiliaires, nom.Substring(v.Length + 1).ToLowerInvariant()) >= 0) return true;
            return false;
        }

        static List<Objet> Choisir(List<Objet> catalogue, string type, string[] noms) {
            var liste = new List<Objet>();
            foreach (string nom in noms) {
                var x = catalogue.Find(y => y.Type == type && y.Nom == nom) ??
                        catalogue.Find(y => y.Type == type && MemeNom(y.Nom, nom));
                if (x == null) throw new ArgumentException("Objet introuvable : « " + nom + " ». Actualisez la liste des objets.");
                if (!liste.Contains(x)) liste.Add(x);
            }
            liste.Sort((a, b) => a.Rang.CompareTo(b.Rang));
            return liste;
        }

        internal Hashtable Generer(string nomBase) {
            s.Signaler(true);
            var catalogue = Catalogue(c);
            var tables = Choisir(catalogue, "table", o.Tables);
            var vues = o.Schema ? Choisir(catalogue, "view", o.Vues) : new List<Objet>();
            var index = o.Schema ? Choisir(catalogue, "index", o.Index) : new List<Objet>();
            var declencheurs = o.Schema ? Choisir(catalogue, "trigger", o.Declencheurs) : new List<Objet>();
            var ordinaires = tables.Where(t => !t.Virtuelle).ToList();
            var virtuelles = tables.Where(t => t.Virtuelle).ToList();
            if (tables.Count + vues.Count + index.Count + declencheurs.Count == 0)
                throw new ArgumentException("Aucun objet sélectionné.");
            if (!o.Schema && ordinaires.Count == 0)
                throw new ArgumentException("Les données seules demandent au moins une table ordinaire.");

            List<string> enCycle, autoReferences;
            var ordre = OrdreTables(ordinaires, out enCycle, out autoReferences);
            vues = OrdreVues(vues);
            if (enCycle.Count > 0) {
                string suite = !o.Donnees ? " ; sans incidence sur la création des tables." :
                    o.ClesEtrangeresOff ? " ; PRAGMA foreign_keys=OFF permet le chargement des données." :
                    o.Transaction ? " ; PRAGMA defer_foreign_keys=ON reporte le contrôle des clés au COMMIT." :
                    " ; sans PRAGMA foreign_keys=OFF ni transaction, le chargement des données peut échouer.";
                avertissements.Add("clés étrangères en cycle entre " + Noms(enCycle) +
                    " : ces tables gardent leur ordre de création" + suite);
            }
            if (o.Donnees && !o.ClesEtrangeresOff && !o.Transaction)
                foreach (string nom in autoReferences)
                    avertissements.Add("la table « " + nom + " » se référence elle-même : sans PRAGMA foreign_keys=OFF ni " +
                        "transaction, l’ordre des lignes peut faire échouer le chargement.");
            if (o.Schema) {
                foreach (var x in index.Concat(declencheurs))
                    if (!tables.Any(t => MemeNom(t.Nom, x.Table)) && !vues.Any(v => MemeNom(v.Nom, x.Table)))
                        avertissements.Add((x.Type == "index" ? "l’index « " : "le déclencheur « ") + x.Nom +
                            " » porte sur « " + x.Table + " », qui ne figure pas dans le script.");
            }
            var donnees = new List<Donnees>();
            var sequence = new List<object[]>();
            foreach (var t in virtuelles)
                avertissements.Add("table virtuelle « " + t.Nom + " »" + (t.Module != null ? " (module " + t.Module + ")" : "") +
                    (o.Schema ? " : schéma seul, ses données ne sont pas scriptées." : " : ses données sont omises."));
            var compteurs = ordre.Where(t => t.Autoincrement).Select(t => t.Nom).ToList();
            if (o.Donnees) {
                foreach (var t in ordre) {
                    s.Objet = t.Nom;
                    s.Signaler(false);
                    donnees.Add(PreparerDonnees(t));
                }
                if (o.Sequence && compteurs.Count > 0 && SequenceExiste(c))
                    foreach (var r in c.Lire("SELECT name,seq FROM main.sqlite_sequence ORDER BY rowid"))
                        if (r[0] is string && compteurs.Contains((string)r[0])) sequence.Add(r);
            }
            s.TotalObjets = o.Schema ? tables.Count + index.Count + vues.Count + declencheurs.Count : 0;
            s.TotalLignes = donnees.Sum(d => d.Nombre);
            s.Signaler(true);

            EcrireEntete(nomBase, tables.Count, vues.Count, index.Count, declencheurs.Count);
            if (o.ClesEtrangeresOff) Ligne("PRAGMA foreign_keys=OFF;");
            if (o.Transaction) {
                Ligne("BEGIN TRANSACTION;");
                if (!o.ClesEtrangeresOff) Ligne("PRAGMA defer_foreign_keys=ON;");
            }
            if (o.Schema && o.Existants == "remplacer") {
                // Ordre inverse des créations : déclencheurs, vues, index, puis tables enfants avant
                // leurs parents. Une table supprimée emporte ses index et ses déclencheurs.
                s.Etape = "suppression";
                s.Ecrire("\n-- Suppression des objets existants\n");
                foreach (var x in Enumerable.Reverse(declencheurs)) Ligne("DROP TRIGGER IF EXISTS " + Identifiant(x.Nom) + ";");
                foreach (var x in Enumerable.Reverse(vues)) Ligne("DROP VIEW IF EXISTS " + Identifiant(x.Nom) + ";");
                foreach (var x in Enumerable.Reverse(index)) Ligne("DROP INDEX IF EXISTS " + Identifiant(x.Nom) + ";");
                foreach (var x in Enumerable.Reverse(ordre.Concat(virtuelles).ToList())) Ligne("DROP TABLE IF EXISTS " + Identifiant(x.Nom) + ";");
                s.Signaler(false);
            }
            if (o.Schema)
                foreach (var t in ordre.Concat(virtuelles))
                    EcrireObjet(t, "tables", t.Virtuelle ? "Table virtuelle" : "Table");
            if (o.Donnees) {
                foreach (var d in donnees) EcrireDonnees(d);
                if (o.Sequence && compteurs.Count > 0) EcrireSequence(compteurs, sequence);
            }
            if (o.Schema) {
                foreach (var x in index) EcrireObjet(x, "index", "Index");
                foreach (var x in vues) EcrireObjet(x, "vues", "Vue");
                foreach (var x in declencheurs) EcrireObjet(x, "declencheurs", "Déclencheur");
            }
            if (o.Transaction || o.ClesEtrangeresOff) s.Ecrire("\n");
            if (o.Transaction) Ligne("COMMIT;");
            if (o.ClesEtrangeresOff) Ligne("PRAGMA foreign_keys=ON;");
            return new Hashtable {
                {"tables",tables.Count},{"vues",vues.Count},{"index",index.Count},{"declencheurs",declencheurs.Count},
                {"lignes",s.Lignes},{"avertissements",avertissements}
            };
        }

        // Parents avant enfants selon les clés étrangères entre tables choisies. Les tables liées
        // en cycle (composantes fortement connexes) gardent leur ordre de création ; à égalité,
        // l'ordre de création départage. Les références d'une table à elle-même sont signalées.
        List<Objet> OrdreTables(List<Objet> tables, out List<string> enCycle, out List<string> autoReferences) {
            int n = tables.Count;
            var parents = new List<int>[n];
            autoReferences = new List<string>();
            for (int i = 0; i < n; i++) {
                parents[i] = new List<int>();
                foreach (var r in c.Lire("PRAGMA main.foreign_key_list(" + Identifiant(tables[i].Nom) + ")")) {
                    string cible = r[2] as string;
                    int j = cible == null ? -1 : tables.FindIndex(t => MemeNom(t.Nom, cible));
                    if (j == i) { if (!autoReferences.Contains(tables[i].Nom)) autoReferences.Add(tables[i].Nom); }
                    else if (j >= 0 && !parents[i].Contains(j)) parents[i].Add(j);
                }
            }
            // Tarjan : numérotation des composantes fortement connexes.
            var composante = new int[n];
            var numero = new int[n];
            var bas = new int[n];
            var surPile = new bool[n];
            var pile = new Stack<int>();
            int compteur = 0, composantes = 0;
            for (int i = 0; i < n; i++) numero[i] = -1;
            Action<int> visiter = null;
            visiter = delegate(int v) {
                numero[v] = bas[v] = compteur++;
                pile.Push(v);
                surPile[v] = true;
                foreach (int w in parents[v]) {
                    if (numero[w] < 0) { visiter(w); bas[v] = Math.Min(bas[v], bas[w]); }
                    else if (surPile[w]) bas[v] = Math.Min(bas[v], numero[w]);
                }
                if (bas[v] != numero[v]) return;
                int x;
                do {
                    x = pile.Pop();
                    surPile[x] = false;
                    composante[x] = composantes;
                } while (x != v);
                composantes++;
            };
            for (int i = 0; i < n; i++) if (numero[i] < 0) visiter(i);
            // Tri topologique des composantes : la première prête dans l'ordre de création.
            var membres = new List<int>[composantes];
            var enfants = new List<int>[composantes];
            var entrants = new int[composantes];
            for (int k = 0; k < composantes; k++) { membres[k] = new List<int>(); enfants[k] = new List<int>(); }
            for (int i = 0; i < n; i++) membres[composante[i]].Add(i);
            for (int i = 0; i < n; i++)
                foreach (int j in parents[i]) {
                    int a = composante[j], b = composante[i];
                    if (a != b && !enfants[a].Contains(b)) { enfants[a].Add(b); entrants[b]++; }
                }
            var ordre = new List<Objet>();
            var faites = new bool[composantes];
            enCycle = new List<string>();
            for (int etape = 0; etape < composantes; etape++) {
                int choisie = -1;
                for (int k = 0; k < composantes; k++)
                    if (!faites[k] && entrants[k] == 0 && (choisie < 0 || membres[k][0] < membres[choisie][0])) choisie = k;
                faites[choisie] = true;
                foreach (int i in membres[choisie]) ordre.Add(tables[i]);
                if (membres[choisie].Count > 1) enCycle.AddRange(membres[choisie].Select(i => tables[i].Nom));
                foreach (int b in enfants[choisie]) entrants[b]--;
            }
            return ordre;
        }

        // À la préparation seulement, SQLite résout les noms de vues, y compris derrière un alias
        // ou dans une sous-requête. Le contrôle d'accès normal reste actif sur la connexion dédiée.
        HashSet<string> VuesLues(Objet vue) {
            var noms = new HashSet<string>(StringComparer.Ordinal);
            SqAuthCb observer = delegate(IntPtr p, int action, IntPtr a, IntPtr b, IntPtr schema, IntPtr origine) {
                int decision = c.autoriser(p, action, a, b, schema, origine);
                try {
                    if (action == 20 && a != IntPtr.Zero) noms.Add(N.PtrToStr(a)); // SQLITE_READ
                    if (action == 21 && origine != IntPtr.Zero) noms.Add(N.PtrToStr(origine)); // SQLITE_SELECT
                } catch { return 1; }
                return decision;
            };
            c.Verifier(N.sqlite3_set_authorizer(c.db, observer, IntPtr.Zero), 0);
            try {
                using (c.Preparer("SELECT * FROM main." + Identifiant(vue.Nom) + " LIMIT 0")) { }
            } catch (ErreurSql e) {
                if (e.Code == 9) throw;
                // Une vue peut citer un objet disparu ou une fonction indisponible sur ce poste.
                noms.Clear();
                foreach (var m in MotsVue(vue.Sql))
                    if (!m.Cite || vue.Sql[m.Debut] != '\'') noms.Add(m.Valeur);
                avertissements.Add("vue « " + vue.Nom + " » non résolue par SQLite. Ordre estimé par lecture du SQL.");
            } finally {
                c.Verifier(N.sqlite3_set_authorizer(c.db, c.autoriser, IntPtr.Zero), 0);
                GC.KeepAlive(observer);
            }
            return noms;
        }

        List<Objet> OrdreVues(List<Objet> vues) {
            int n = vues.Count;
            if (n < 2) return vues;
            var parents = new List<int>[n];
            for (int i = 0; i < n; i++) {
                parents[i] = new List<int>();
                foreach (string nom in VuesLues(vues[i])) {
                    int j = vues.FindIndex(v => MemeNom(v.Nom, nom));
                    if (j >= 0 && j != i && !parents[i].Contains(j)) parents[i].Add(j);
                }
            }
            var ordre = new List<Objet>();
            var faites = new bool[n];
            for (int etape = 0; etape < n; etape++) {
                int choisie = -1;
                for (int i = 0; i < n && choisie < 0; i++)
                    if (!faites[i] && parents[i].All(j => faites[j])) choisie = i;
                // Citations circulaires (repérage lexical trop large) : repli sur l'ordre de création.
                for (int i = 0; i < n && choisie < 0; i++)
                    if (!faites[i]) choisie = i;
                faites[choisie] = true;
                ordre.Add(vues[choisie]);
            }
            return ordre;
        }

        // Colonnes insérables (jamais les colonnes générées ni cachées) et rowid explicite quand la
        // table n'a pas de colonne INTEGER PRIMARY KEY qui en tienne lieu.
        Donnees PreparerDonnees(Objet t) {
            string id = Identifiant(t.Nom);
            var infos = c.InfosColonnes(id);
            var colonnes = infos.Where(r => Convert.ToInt64(r[6]) == 0).Select(r => Identifiant((string)r[1])).ToList();
            string rowid = null, tri = null;
            if (!t.SansRowid) {
                var cles = infos.Where(r => Convert.ToInt64(r[5]) > 0).ToList();
                bool alias = cles.Count == 1 &&
                    !c.Lire("PRAGMA main.index_list(" + id + ")").Any(r => r.Length > 3 && (r[3] as string) == "pk");
                if (alias) tri = Identifiant((string)cles[0][1]);
                else {
                    string libre = new[] { "rowid", "_rowid_", "oid" }.FirstOrDefault(nom => !infos.Any(r => MemeNom((string)r[1], nom)));
                    if (libre == null)
                        avertissements.Add("table « " + t.Nom + " » : rowid non conservé, rowid, _rowid_ et oid y désignent des colonnes.");
                    else rowid = tri = Identifiant(libre);
                }
            }
            var liste = rowid == null ? colonnes : new[] { rowid }.Concat(colonnes).ToList();
            return new Donnees {
                Table = t,
                Selection = "SELECT " + String.Join(",", liste) + " FROM main." + id + (tri == null ? "" : " ORDER BY " + tri),
                Insertion = "INSERT INTO " + id + " (" + String.Join(",", liste) + ") VALUES",
                Nombre = Convert.ToInt64(c.Lire("SELECT count(*) FROM main." + id)[0][0])
            };
        }

        void EcrireEntete(string nomBase, int tables, int vues, int index, int declencheurs) {
            s.Ecrire("-- Script généré par " + Produit.Nom + " " + Produit.Version + " le " +
                DateTime.Now.ToString("yyyy-MM-dd 'à' HH:mm:ss", CultureInfo.InvariantCulture) + "\n");
            s.Ecrire("-- Base : " + Commentaire(nomBase) + " · SQLite " + Commentaire(N.VersionAffichee) + "\n");
            string contenu = o.Schema && o.Donnees ? "schéma et données" : o.Schema ? "schéma seul" : "données seules";
            var compte = new List<string>();
            if (tables > 0) compte.Add(tables + (tables > 1 ? " tables" : " table"));
            if (vues > 0) compte.Add(vues + (vues > 1 ? " vues" : " vue"));
            if (index > 0) compte.Add(index + " index");
            if (declencheurs > 0) compte.Add(declencheurs + (declencheurs > 1 ? " déclencheurs" : " déclencheur"));
            s.Ecrire("-- Contenu : " + contenu + " · " + String.Join(", ", compte) + "\n");
            var options = new List<string>();
            if (o.Schema)
                options.Add(o.Existants == "si-absent" ? "CREATE … IF NOT EXISTS" :
                            o.Existants == "remplacer" ? "DROP … IF EXISTS en tête, puis CREATE" : "CREATE");
            options.Add(o.Transaction ? "BEGIN TRANSACTION et COMMIT" : "sans transaction");
            options.Add(o.ClesEtrangeresOff ? "PRAGMA foreign_keys=OFF puis ON" :
                o.Transaction ? "clés étrangères contrôlées au COMMIT" : "clés étrangères laissées en l’état");
            if (o.Donnees) {
                options.Add(o.LignesParInsert + (o.LignesParInsert > 1 ? " lignes par INSERT" : " ligne par INSERT"));
                options.Add(o.Sequence ? "sqlite_sequence inclus" : "sans sqlite_sequence");
            }
            s.Ecrire("-- Options : " + String.Join(" ; ", options) + "\n");
            foreach (string a in avertissements) s.Ecrire("-- Attention : " + Commentaire(a) + "\n");
            s.Ecrire("\n");
        }

        void EcrireObjet(Objet x, string etape, string libelle) {
            s.Etape = etape;
            s.Objet = x.Nom;
            s.Ecrire("\n-- " + libelle + " « " + Commentaire(x.Nom) + " »" +
                (x.Type == "index" || x.Type == "trigger" ? " sur « " + Commentaire(x.Table) + " »" : "") + "\n");
            Ligne(Creation(x.Sql, o.Existants == "si-absent"));
            s.Objets++;
            s.Signaler(false);
        }

        void EcrireDonnees(Donnees d) {
            s.Etape = "donnees";
            s.Objet = d.Table.Nom;
            s.Signaler(false);
            if (d.Nombre == 0) return;
            s.Ecrire("\n-- Données de « " + Commentaire(d.Table.Nom) + " » : " + Scripts.Milliers(d.Nombre) +
                (d.Nombre > 1 ? " lignes" : " ligne") + "\n");
            var b = new StringBuilder();
            int lignes = 0;
            c.Parcourir(d.Selection, null, null, 0, delegate { }, delegate(IntPtr st, int n) {
                b.Append(lignes == 0 ? d.Insertion + "\n(" : ",\n(");
                for (int i = 0; i < n; i++) {
                    if (i > 0) b.Append(',');
                    Valeur(b, st, i);
                }
                b.Append(')');
                lignes++;
                s.Lignes++;
                if (lignes >= o.LignesParInsert || b.Length >= Scripts.TailleInstructionMax) {
                    Clore(b);
                    lignes = 0;
                }
                s.Signaler(false);
            });
            if (lignes > 0) Clore(b);
        }

        void Clore(StringBuilder b) {
            b.Append(";\n");
            s.Ecrire(b.ToString());
            s.Instructions++;
            b.Clear();
        }

        // Compteurs des tables choisies, posés après leurs données : les INSERT ont mis
        // sqlite_sequence à jour, ces lignes rétablissent les valeurs de la base.
        void EcrireSequence(List<string> compteurs, List<object[]> lignes) {
            s.Etape = "sequence";
            s.Objet = "sqlite_sequence";
            s.Ecrire("\n-- Compteurs AUTOINCREMENT (sqlite_sequence)\n");
            var b = new StringBuilder("DELETE FROM \"sqlite_sequence\" WHERE \"name\" IN (");
            // Un compteur effacé dans la source peut avoir été recréé par les INSERT.
            for (int i = 0; i < compteurs.Count; i++) {
                if (i > 0) b.Append(',');
                Texte(b, compteurs[i]);
            }
            Ligne(b.Append(");").ToString());
            b.Clear();
            int nombre = 0;
            foreach (var ligne in lignes) {
                if (nombre == 0) b.Append("INSERT INTO \"sqlite_sequence\" (\"name\",\"seq\") VALUES");
                b.Append(nombre == 0 ? "\n(" : ",\n(");
                Texte(b, (string)ligne[0]);
                b.Append(',');
                ValeurObjet(b, ligne[1]);
                b.Append(')');
                if (++nombre >= o.LignesParInsert || b.Length >= Scripts.TailleInstructionMax) {
                    Clore(b);
                    nombre = 0;
                }
            }
            if (nombre > 0) Clore(b);
            s.Signaler(false);
        }

        void Ligne(string instruction) {
            s.Ecrire(instruction + "\n");
            s.Instructions++;
        }

        // SQLite enregistre « CREATE TABLE nom… » sans IF NOT EXISTS : la clause s'insère après le mot-clé.
        static string Creation(string sql, bool siAbsent) {
            if (siAbsent) {
                var m = Regex.Match(sql, @"^\s*CREATE\s+(?:UNIQUE\s+|VIRTUAL\s+)?(?:TABLE|INDEX|VIEW|TRIGGER)\s+", RegexOptions.IgnoreCase);
                if (m.Success && !Regex.IsMatch(sql.Substring(m.Length), @"^IF\s+NOT\s+EXISTS\b", RegexOptions.IgnoreCase))
                    sql = sql.Substring(0, m.Length) + "IF NOT EXISTS " + sql.Substring(m.Length);
            }
            // Un commentaire final « -- … » absorberait le point-virgule : sqlite3_complete en décide.
            IntPtr z = N.Utf8(sql + ";");
            try { return N.sqlite3_complete(z) == 1 ? sql + ";" : sql + "\n;"; }
            finally { N.Free(z); }
        }

        // Un nom ou un message ne doit pas couper la ligne d'un commentaire « -- ».
        static string Commentaire(string texte) {
            var b = new StringBuilder(texte ?? "");
            for (int i = 0; i < b.Length; i++) {
                char x = b[i];
                if (x < ' ' || (x >= '\x7f' && x <= '\x9f') || x == (char)0x2028 || x == (char)0x2029) b[i] = ' ';
            }
            return b.ToString();
        }

        static string Noms(List<string> noms) {
            return String.Join(", ", noms.Select(n => "« " + n + " »"));
        }

        void Valeur(StringBuilder b, IntPtr st, int i) {
            switch (N.sqlite3_column_type(st, i)) {
                case 1: b.Append(N.sqlite3_column_int64(st, i).ToString(CultureInfo.InvariantCulture)); return;
                case 2: b.Append(Reel(N.sqlite3_column_double(st, i))); return;
                case 3: {
                    IntPtr p = N.sqlite3_column_text(st, i);
                    int n = N.sqlite3_column_bytes(st, i);
                    Copier(p, n);
                    string texte = null;
                    try { texte = Utf8Strict.GetString(tampon, 0, n); }
                    catch (DecoderFallbackException) { }
                    // Octets qui ne forment pas de l'UTF-8 valide : rendus tels quels.
                    if (texte == null) { b.Append("CAST("); Blob(b, tampon, n); b.Append(" AS TEXT)"); }
                    else Texte(b, texte);
                    return;
                }
                case 4: {
                    IntPtr p = N.sqlite3_column_blob(st, i);
                    int n = N.sqlite3_column_bytes(st, i);
                    Copier(p, n);
                    Blob(b, tampon, n);
                    return;
                }
                default: b.Append("NULL"); return;
            }
        }

        void ValeurObjet(StringBuilder b, object v) {
            if (v == null) b.Append("NULL");
            else if (v is long) b.Append(((long)v).ToString(CultureInfo.InvariantCulture));
            else if (v is double) b.Append(Reel((double)v));
            else if (v is byte[]) Blob(b, (byte[])v, ((byte[])v).Length);
            else Texte(b, Convert.ToString(v, CultureInfo.InvariantCulture));
        }

        void Copier(IntPtr p, int n) {
            if (tampon.Length < n) tampon = new byte[Math.Max(n, tampon.Length * 2)];
            if (n > 0) Marshal.Copy(p, tampon, 0, n);
        }

        static void Blob(StringBuilder b, byte[] octets, int n) {
            b.Append("X'");
            for (int k = 0; k < n; k++) b.Append(Hexa[octets[k] >> 4]).Append(Hexa[octets[k] & 15]);
            b.Append('\'');
        }

        // Littéral entre apostrophes ; caractères de contrôle par char(), concaténés par ||, pour
        // qu'aucun éditeur ni aucune conversion des fins de ligne ne modifie la valeur.
        static void Texte(StringBuilder b, string texte) {
            int i = 0;
            while (i < texte.Length && !Controle(texte[i])) i++;
            if (i == texte.Length) { Litteral(b, texte, 0, texte.Length); return; }
            var termes = new List<string>();
            var t = new StringBuilder();
            i = 0;
            while (i < texte.Length) {
                t.Clear();
                if (Controle(texte[i])) {
                    t.Append("char(");
                    // Une longue suite de contrôles peut dépasser la limite d'arguments de char().
                    for (int k = 0; k < 64 && i < texte.Length && Controle(texte[i]); i++, k++) {
                        if (k > 0) t.Append(',');
                        t.Append(((int)texte[i]).ToString(CultureInfo.InvariantCulture));
                    }
                    t.Append(')');
                } else {
                    int debut = i;
                    while (i < texte.Length && !Controle(texte[i])) i++;
                    Litteral(t, texte, debut, i);
                }
                termes.Add(t.ToString());
                // Éviter de construire des millions de termes pour un texte très fragmenté.
                if (termes.Count == 4096) {
                    byte[] octets = Utf8Strict.GetBytes(texte);
                    b.Append("CAST(");
                    Blob(b, octets, octets.Length);
                    b.Append(" AS TEXT)");
                    return;
                }
            }
            if (termes.Count <= TermesEnChaine) b.Append(String.Join("||", termes));
            else Equilibrer(b, termes, 0, termes.Count);
        }

        static void Equilibrer(StringBuilder b, List<string> termes, int debut, int fin) {
            if (fin - debut <= 8) { b.Append(String.Join("||", termes.GetRange(debut, fin - debut))); return; }
            int milieu = (debut + fin) / 2;
            b.Append('(');
            Equilibrer(b, termes, debut, milieu);
            b.Append(")||(");
            Equilibrer(b, termes, milieu, fin);
            b.Append(')');
        }

        static void Litteral(StringBuilder b, string texte, int debut, int fin) {
            b.Append('\'');
            for (int i = debut; i < fin; i++) {
                if (texte[i] == '\'') b.Append('\'');
                b.Append(texte[i]);
            }
            b.Append('\'');
        }

        static bool Controle(char x) { return Char.IsControl(x) || x == '\u2028' || x == '\u2029'; }

        // Écriture décimale arrondie à 15, 16 puis 17 chiffres, la première que SQLite relit à
        // l'identique (contrôle par la DLL elle-même), sinon forme exacte : toujours un réel, jamais
        // un entier, signe de zéro et infinis compris.
        string Reel(double d) {
            if (Double.IsPositiveInfinity(d)) return "1e999";
            if (Double.IsNegativeInfinity(d)) return "-1e999";
            if (Double.IsNaN(d)) return "NULL";
            if (d == 0) return BitConverter.DoubleToInt64Bits(d) < 0 ? "-0.0" : "0.0";
            int exposant;
            string chiffres = Decimales.Exacts(d, out exposant), precedent = null;
            for (int precision = 15; precision <= 17; precision++) {
                int e = exposant;
                string texte = Decimales.Ecrire(Decimales.Arrondir(chiffres, precision, ref e), e, d < 0);
                if (texte == precedent) continue;
                precedent = texte;
                if (Relu(texte, d)) return texte;
            }
            return Scripts.ReelExact(d);
        }

        // Même conversion que le jeton d'un littéral réel (sqlite3AtoF) : CAST d'un texte en REAL.
        bool Relu(string texte, double d) {
            if (relecture == null) relecture = c.Preparer("SELECT CAST(?1 AS REAL)");
            relecture.Reinitialiser();
            relecture.Lier(1, texte);
            object v = relecture.Avancer() ? relecture.LireColonne(0) : null;
            relecture.Reinitialiser();
            return v is double && BitConverter.DoubleToInt64Bits((double)v) == BitConverter.DoubleToInt64Bits(d);
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;

public sealed class TravailImportCsv {
    readonly object verrou = new object();
    readonly Stopwatch chrono = Stopwatch.StartNew();
    volatile bool annulation;
    string etat = "attente", erreur;
    bool valide;
    long lues, inserees, ignorees, rejetees, octets, taille;
    public readonly string Id = Guid.NewGuid().ToString("N");
    internal readonly string CheminRejets;

    internal TravailImportCsv(string dossier) {
        CheminRejets = Path.Combine(dossier, "rejets-j1-" + Id + ".csv");
    }

    internal void VerifierAnnulation() {
        if (annulation) throw new ErreurSql(9, "Import annulé.", -1);
    }

    public bool Annuler() {
        lock (verrou) {
            if (valide || Terminal(etat)) return false;
            annulation = true;
            return true;
        }
    }

    internal void Commencer(long taille) {
        lock (verrou) { this.taille = taille; etat = "analyse"; }
    }

    internal void Avancer(long lues, long inserees, long ignorees, long rejetees, long octets) {
        lock (verrou) {
            etat = "import";
            this.lues = lues;
            this.inserees = inserees;
            this.ignorees = ignorees;
            this.rejetees = rejetees;
            this.octets = Math.Min(octets, taille);
        }
    }

    internal void Valider(Action commit) {
        lock (verrou) {
            VerifierAnnulation();
            commit();
            valide = true;
        }
    }

    internal void Terminer(Exception probleme) {
        lock (verrou) {
            if (Terminal(etat)) return;
            chrono.Stop();
            if (valide) { etat = "termine"; octets = taille; }
            else {
                // Le bilan final compte uniquement les insertions validées.
                inserees = 0;
                erreur = probleme == null ? "Import interrompu." : probleme.Message;
                var sql = probleme as ErreurSql;
                etat = sql != null && sql.Code == 9 ? "annule" : "echec";
            }
        }
    }

    static bool Terminal(string valeur) {
        return valeur == "termine" || valeur == "annule" || valeur == "echec";
    }

    public Hashtable Bilan() {
        lock (verrou) return new Hashtable {
            {"travail", Id}, {"etat", etat}, {"lues", lues}, {"inserees", inserees}, {"ignorees", ignorees},
            {"rejetees", rejetees}, {"octets", octets}, {"taille", taille}, {"dureeMs", chrono.ElapsedMilliseconds},
            {"erreur", erreur}, {"rejets", Terminal(etat) && File.Exists(CheminRejets)}
        };
    }

    public Stream OuvrirRejets() {
        lock (verrou) {
            if (!Terminal(etat) || !File.Exists(CheminRejets)) return null;
            return File.Open(CheminRejets, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete);
        }
    }
}

public sealed partial class Session {
    readonly Dictionary<string, TravailImportCsv> travauxCsv = new Dictionary<string, TravailImportCsv>();
    Task<string> executionCsv;

    Stream OuvrirSourceCsv(string chemin, string televersement) {
        if (!String.IsNullOrEmpty(televersement)) {
            if (!String.IsNullOrEmpty(chemin)) throw new ArgumentException("Choisissez une seule source CSV.");
            return OuvrirTeleversement(televersement);
        }
        if (String.IsNullOrWhiteSpace(chemin)) throw new ArgumentException("Choisissez un fichier CSV.");
        chemin = Path.GetFullPath(chemin);
        if (chemin.Length < 3 || chemin[1] != ':' || chemin[2] != '\\' || chemin.IndexOf(':', 2) >= 0)
            throw new ArgumentException("Choisissez un chemin de fichier local.");
        return new FileStream(chemin, FileMode.Open, FileAccess.Read, FileShare.Read, 65536, FileOptions.SequentialScan);
    }

    public string ApercuCsv(string chemin, string televersement, string nom, IDictionary options) {
        var o = new OptionsImportCsv(options);
        return Planifier(c => {
            using (var flux = OuvrirSourceCsv(chemin, televersement)) {
                var source = new SourceCsv(flux, o.Encodage, c.VerifierAnnulation);
                var a = new ApercuImportCsv(source, o, c.VerifierAnnulation);
                return a.JsonApercu(source, !String.IsNullOrEmpty(chemin) ? chemin : String.IsNullOrEmpty(nom) ? "import.csv" : nom, o);
            }
        }).GetAwaiter().GetResult();
    }

    public string DestinationsCsv() { return Planifier(c => c.TablesCsv()).GetAwaiter().GetResult(); }
    public string ColonnesDestinationCsv(string table) { return Planifier(c => c.ColonnesCsv(table)).GetAwaiter().GetResult(); }

    public string PlanImportCsv(string chemin, string televersement, IDictionary options) {
        var o = new OptionsImportCsv(options);
        return Planifier(c => {
            using (var flux = OuvrirSourceCsv(chemin, televersement)) {
                var source = new SourceCsv(flux, o.Encodage, c.VerifierAnnulation);
                var a = new ApercuImportCsv(source, o, c.VerifierAnnulation);
                return c.PlanCsv(a, o).JsonPlan();
            }
        }).GetAwaiter().GetResult();
    }

    public TravailImportCsv DemarrerImportCsv(string chemin, string televersement, IDictionary options, string racine) {
        var o = new OptionsImportCsv(options);
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            if (LectureSeule) throw new InvalidOperationException("L’import exige une base ouverte en écriture.");
            if (executionCsv != null && !executionCsv.IsCompleted)
                throw new InvalidOperationException("Un import CSV est déjà en cours dans cette session.");
            if (dossierTeleversements == null)
                dossierTeleversements = Directory.CreateDirectory(Path.Combine(racine, "ps-sqlite-" + Id)).FullName;
            var travail = new TravailImportCsv(dossierTeleversements);
            travauxCsv.Add(travail.Id, travail);
            executionCsv = Planifier(c => {
                Action verifier = delegate { c.VerifierAnnulation(); travail.VerifierAnnulation(); };
                try {
                    verifier();
                    using (var flux = OuvrirSourceCsv(chemin, televersement)) {
                        travail.Commencer(flux.Length);
                        var source = new SourceCsv(flux, o.Encodage, verifier);
                        var a = new ApercuImportCsv(source, o, verifier);
                        c.ImporterCsv(source, a, o, travail, verifier);
                    }
                    travail.Terminer(null);
                } catch (Exception e) { travail.Terminer(e); }
                return "";
            });
            // Le socle peut annuler le travail avant même de lancer le rappel.
            executionCsv.ContinueWith(t => travail.Terminer(t.Exception.GetBaseException()),
                TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously);
            return travail;
        }
    }

    public TravailImportCsv TrouverImportCsv(string id) {
        if (String.IsNullOrEmpty(id)) return null;
        lock (verrou) {
            TravailImportCsv travail;
            return travauxCsv.TryGetValue(id, out travail) ? travail : null;
        }
    }
}

public sealed partial class Connexion {
    const int SQLITE_DBSTATUS_DEFERRED_FKS = 10;

    [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
    static extern int sqlite3_db_status(IntPtr db, int operation, out int courant, out int maximum, int reinitialiser);

    bool ClesEtrangeresEnAttenteCsv() {
        int courant, maximum;
        Verifier(sqlite3_db_status(db, SQLITE_DBSTATUS_DEFERRED_FKS, out courant, out maximum, 0), 0);
        return courant != 0;
    }

    static void ExecuterCommandeLigneCsv(Instruction commande) {
        commande.Avancer();
        commande.Reinitialiser();
    }

    internal void ImporterCsv(SourceCsv source, ApercuImportCsv a, OptionsImportCsv o,
                              TravailImportCsv travail, Action verifier) {
        if (N.sqlite3_get_autocommit(db) == 0)
            throw new InvalidOperationException("Terminez la transaction ouverte avant d’importer.");
        long lues = 0, inserees = 0, ignorees = 0, rejetees = 0;
        bool toutImporter = o.Conflit == "ToutImporter";
        bool isolerLigne = toutImporter && o.Mode == "Ajouter";
        StreamWriter rejets = null;
        Lire("BEGIN IMMEDIATE");
        try {
            verifier();
            var plan = PlanCsv(a, o);
            string cible = "main." + CiterCsv(o.Table);
            if (o.Mode == "Creer") {
                if (plan.Remplacement) {
                    if (!o.RemplacerTable) throw new ArgumentException("Confirmez le remplacement de la table existante.");
                    Lire("DROP TABLE " + cible);
                }
                Lire(plan.Creation);
            } else if (o.ViderAvant) Lire("DELETE FROM " + cible);

            // Partir sans violation différée pour pouvoir attribuer la suivante à une ligne.
            if (isolerLigne && ClesEtrangeresEnAttenteCsv())
                throw new InvalidDataException("Le vidage de la table enfreint une contrainte de clé étrangère différée.");

            using (var csv = source.Lire(a.Separateur, verifier, true))
            using (var insert = Preparer(plan.Insertion))
            using (var isoler = isolerLigne ? Preparer("SAVEPOINT ligne_csv") : null)
            using (var liberer = isolerLigne ? Preparer("RELEASE ligne_csv") : null) {
                int cleCsv = o.Mode == "Creer" ? o.ColonneCle - 1 : -1;
                if (!o.SansEntete) csv.Suivant();
                while (csv.Suivant()) {
                    lues++;
                    string motif = ApercuImportCsv.ErreurLigne(csv, a.Entetes.Length);
                    ErreurSql contrainte = null;
                    if (motif == null) {
                        bool pointOuvert = false;
                        int changements = 0;
                        try {
                            for (int i = 0; i < plan.Indices.Length; i++) {
                                object valeur;
                                if (!ValeurImportCsv.Convertir(csv.Champs[plan.Indices[i]], plan.Types[i], a.Virgule, o, out valeur)) {
                                    motif = "Valeur incompatible avec " + plan.Types[i] + " dans « " + plan.Noms[i] + " ».";
                                    break;
                                }
                                if (i == cleCsv && valeur == null) {
                                    motif = "Valeur manquante pour la clé primaire « " + plan.Noms[i] + " ».";
                                    break;
                                }
                                insert.Lier(i + 1, valeur);
                            }
                            if (motif == null) {
                                verifier();
                                if (isolerLigne) {
                                    ExecuterCommandeLigneCsv(isoler);
                                    pointOuvert = true;
                                }
                                insert.Avancer();
                                changements = N.sqlite3_changes(db);
                                if (isolerLigne && ClesEtrangeresEnAttenteCsv())
                                    motif = "Contrainte SQLite : clé étrangère différée.";
                            }
                        } catch (ErreurSql e) {
                            if ((e.Code & 255) != 19) throw;
                            contrainte = e;
                            motif = "Contrainte SQLite : " + e.Message;
                        }
                        try { insert.Reinitialiser(); }
                        catch (ErreurSql e) {
                            if (contrainte == null || e.Code != contrainte.Code) throw;
                        }
                        if (pointOuvert && N.sqlite3_get_autocommit(db) == 0) {
                            // Un déclencheur avec RAISE(FAIL) peut laisser des écritures partielles.
                            if (motif != null) Lire("ROLLBACK TO ligne_csv");
                            ExecuterCommandeLigneCsv(liberer);
                        }
                        if (motif == null) {
                            if (changements == 0) ignorees++;
                            else inserees++;
                        }
                    }
                    if (motif != null) {
                        rejetees++;
                        if (rejets == null) {
                            rejets = new StreamWriter(new FileStream(travail.CheminRejets, FileMode.CreateNew, FileAccess.Write, FileShare.None),
                                new UTF8Encoding(true), 65536);
                            rejets.WriteLine("ligne;motif;contenu");
                        }
                        rejets.Write(csv.Numero.ToString(CultureInfo.InvariantCulture));
                        rejets.Write(';');
                        EcrireChampRejet(rejets, motif);
                        rejets.Write(';');
                        EcrireChampRejet(rejets, csv.ContenuBrut);
                        rejets.WriteLine();
                        if (o.Conflit == "Arreter" || (!toutImporter && contrainte != null) || N.sqlite3_get_autocommit(db) != 0)
                            throw new InvalidDataException("Ligne " + csv.Numero + " : " + motif);
                    }
                    if ((lues & 127) == 0) travail.Avancer(lues, inserees, ignorees, rejetees, source.Position);
                }
            }

            // Signaler aussi les erreurs d’écriture du fichier de rejets avant validation.
            if (rejets != null) { rejets.Dispose(); rejets = null; }
            verifier();
            travail.Valider(() => Lire("COMMIT"));
        } catch {
            AnnulerTransaction();
            throw;
        } finally {
            travail.Avancer(lues, inserees, ignorees, rejetees, source.Position);
            if (rejets != null) rejets.Dispose();
        }
    }

    static void EcrireChampRejet(TextWriter sortie, string valeur) {
        sortie.Write('"');
        sortie.Write(valeur.Replace("\"", "\"\""));
        sortie.Write('"');
    }
}
}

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
'@
$chrono = [Diagnostics.Stopwatch]::StartNew()
if (-not ("PsSqlite.Session" -as [type])) {
    Add-Type -TypeDefinition $source
    Write-Host "Compilation Add-Type en $($chrono.ElapsedMilliseconds) ms"
}
if ($MesurerDemarrage) { Write-Host "Compilation et chargement : $($chrono.ElapsedMilliseconds) ms" }
$modesActifs = @(
    if ($APropos) { "APropos" }
    if ($PSBoundParameters.ContainsKey("ImportCsv")) { "ImportCsv" }
    if ($PSBoundParameters.ContainsKey("Requete")) { "Requete" }
)
if ($modesActifs.Count -gt 1) { throw "Choisissez un seul mode en ligne de commande." }
$modeActif = if ($modesActifs.Count -eq 1) { $modesActifs[0] }
$optionsModule = @{}
if ($PSBoundParameters.ContainsKey("FormatAPropos")) {
    if ($modeActif -notin @("APropos")) { throw "Le paramètre -FormatAPropos exige un mode compatible." }
    $optionsModule["FormatAPropos"] = $FormatAPropos
}
if ($PSBoundParameters.ContainsKey("Table")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Table exige un mode compatible." }
    $optionsModule["Table"] = $Table
}
if ($PSBoundParameters.ContainsKey("Mode")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Mode exige un mode compatible." }
    $optionsModule["Mode"] = $Mode
}
if ($PSBoundParameters.ContainsKey("Separateur")) {
    if ($modeActif -notin @("ImportCsv","Requete")) { throw "Le paramètre -Separateur exige un mode compatible." }
    $optionsModule["Separateur"] = $Separateur
}
if ($PSBoundParameters.ContainsKey("Encodage")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Encodage exige un mode compatible." }
    $optionsModule["Encodage"] = $Encodage
}
if ($PSBoundParameters.ContainsKey("SansEntete")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -SansEntete exige un mode compatible." }
    $optionsModule["SansEntete"] = $SansEntete
}
if ($PSBoundParameters.ContainsKey("VirguleDecimale")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -VirguleDecimale exige un mode compatible." }
    $optionsModule["VirguleDecimale"] = $VirguleDecimale
}
if ($PSBoundParameters.ContainsKey("SeparateurDecimal")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -SeparateurDecimal exige un mode compatible." }
    $optionsModule["SeparateurDecimal"] = $SeparateurDecimal
}
if ($PSBoundParameters.ContainsKey("Conflit")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Conflit exige un mode compatible." }
    $optionsModule["Conflit"] = $Conflit
}
if ($PSBoundParameters.ContainsKey("ViderAvant")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -ViderAvant exige un mode compatible." }
    $optionsModule["ViderAvant"] = $ViderAvant
}
if ($PSBoundParameters.ContainsKey("DatesFrancaises")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -DatesFrancaises exige un mode compatible." }
    $optionsModule["DatesFrancaises"] = $DatesFrancaises
}
if ($PSBoundParameters.ContainsKey("ChaineVide")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -ChaineVide exige un mode compatible." }
    $optionsModule["ChaineVide"] = $ChaineVide
}
if ($PSBoundParameters.ContainsKey("NormaliserNoms")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -NormaliserNoms exige un mode compatible." }
    $optionsModule["NormaliserNoms"] = $NormaliserNoms
}
if ($PSBoundParameters.ContainsKey("RetirerAccents")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -RetirerAccents exige un mode compatible." }
    $optionsModule["RetirerAccents"] = $RetirerAccents
}
if ($PSBoundParameters.ContainsKey("StrictCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -StrictCsv exige un mode compatible." }
    $optionsModule["StrictCsv"] = $StrictCsv
}
if ($PSBoundParameters.ContainsKey("AvecId")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -AvecId exige un mode compatible." }
    $optionsModule["AvecId"] = $AvecId
}
if ($PSBoundParameters.ContainsKey("ColonneCle")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -ColonneCle exige un mode compatible." }
    $optionsModule["ColonneCle"] = $ColonneCle
}
if ($PSBoundParameters.ContainsKey("RemplacerTable")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -RemplacerTable exige un mode compatible." }
    $optionsModule["RemplacerTable"] = $RemplacerTable
}
if ($PSBoundParameters.ContainsKey("NomsCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -NomsCsv exige un mode compatible." }
    $optionsModule["NomsCsv"] = $NomsCsv
}
if ($PSBoundParameters.ContainsKey("TypesCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -TypesCsv exige un mode compatible." }
    $optionsModule["TypesCsv"] = $TypesCsv
}
if ($PSBoundParameters.ContainsKey("CorrespondanceCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -CorrespondanceCsv exige un mode compatible." }
    $optionsModule["CorrespondanceCsv"] = $CorrespondanceCsv
}
if ($PSBoundParameters.ContainsKey("FichierRejets")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -FichierRejets exige un mode compatible." }
    $optionsModule["FichierRejets"] = $FichierRejets
}
if ($PSBoundParameters.ContainsKey("ExportCsv")) {
    if ($modeActif -notin @("Requete")) { throw "Le paramètre -ExportCsv exige un mode compatible." }
    $optionsModule["ExportCsv"] = $ExportCsv
}
if ($modeActif -eq "APropos") {
    $optionsModule["APropos"] = $APropos
    & {
param([switch]$APropos,[ValidateSet('Texte','Json')][string]$FormatAPropos='Texte')
if ($FormatAPropos -eq 'Json') { [PsSqlite.APropos]::Info() }
else {
    # Une seule ligne, lisible dans un journal ; le détail complet est en -FormatAPropos Json.
    $info = [PsSqlite.APropos]::Info() | ConvertFrom-Json
    $ligne = 'PS-SQLITE | SQLite '+$info.sqlite+' | v'+$info.version+' du '+$info.date+' | '+$info.auteur+', '+$info.societe
    if ($info.limitations.Count) { $ligne += ' | Fonctions limitées : '+($info.limitations -join ' ; ') }
    $ligne
}

    } @optionsModule
    return
}
if ($modeActif -eq "ImportCsv") {
    $optionsModule["ImportCsv"] = $ImportCsv
    & {
param(
    [string]$ImportCsv,
    [string]$Table,
    [ValidateSet('Creer','Ajouter')][string]$Mode='Creer',
    [string]$Separateur='Auto',
    [string]$Encodage='Auto',
    [switch]$SansEntete,
    [switch]$VirguleDecimale,
    [ValidateSet('Virgule','Point',',','.')][string]$SeparateurDecimal,
    [ValidateSet('ToutImporter','Arreter','Ignorer','Remplacer')][string]$Conflit='ToutImporter',
    [switch]$ViderAvant,
    [switch]$DatesFrancaises,
    [switch]$ChaineVide,
    [switch]$NormaliserNoms,
    [switch]$RetirerAccents,
    [switch]$StrictCsv,
    [switch]$AvecId,
    [ValidateRange(1,32766)][int]$ColonneCle,
    [switch]$RemplacerTable,
    [string]$NomsCsv,
    [string]$TypesCsv,
    [string]$CorrespondanceCsv,
    [string]$FichierRejets
)
if ($ImportCsv -eq '?') {
    @'
Import CSV
    -Base <base.sqlite> -ImportCsv <fichier.csv> -Table <nom> [-Mode Creer|Ajouter]

    -Separateur <Auto|;|,|Tabulation|barre verticale|autre caractère>
        Détection automatique par défaut. Entourez de guillemets le caractère donné.
    -SeparateurDecimal <Virgule|Point>
        Virgule par défaut, le point reste accepté. Point accepte uniquement le point.
        Si la virgule sépare aussi les champs, écrivez par exemple "12,34".
        -VirguleDecimale et -VirguleDecimale:$false sont aussi acceptés.
    -SansEntete
        Nomme les colonnes colonne_1, colonne_2, etc.
    -NormaliserNoms
        Normalise les noms de colonnes à créer. Par défaut, les noms de l’en-tête sont conservés.
        -RetirerAccents normalise les noms et retire leurs accents.
    -Conflit <ToutImporter|Arreter|Ignorer|Remplacer>
        ToutImporter conserve les doublons acceptés par la table et poursuit après un rejet.
        Arreter annule tout au premier rejet. Ignorer et Remplacer utilisent les politiques de SQLite.
    -FichierRejets <chemin.csv>
        Enregistre les lignes rejetées dans un nouveau fichier.

    Autres options : -Encodage, -DatesFrancaises, -ChaineVide, -StrictCsv, -AvecId,
    -ColonneCle, -RemplacerTable, -ViderAvant, -NomsCsv, -TypesCsv, -CorrespondanceCsv.
'@
    return
}
if ([string]::IsNullOrWhiteSpace($Base) -or [string]::IsNullOrWhiteSpace($ImportCsv) -or
    [string]::IsNullOrWhiteSpace($Table)) {
    throw "Indiquez -Base, -ImportCsv et -Table. Pour l’aide, utilisez -ImportCsv '?'."
}
if ($LectureSeule) { throw "L’import exige une base ouverte en écriture." }

$options = @{
    table=$Table; mode=$Mode; separateur=$Separateur; encodage=$Encodage
    sansEntete=[bool]$SansEntete; conflit=$Conflit; viderAvant=[bool]$ViderAvant
    datesFrancaises=[bool]$DatesFrancaises; chaineVide=[bool]$ChaineVide
    normaliserNoms=[bool]$NormaliserNoms; retirerAccents=[bool]$RetirerAccents; strict=[bool]$StrictCsv
    avecId=[bool]$AvecId; colonneCle=$ColonneCle; remplacerTable=[bool]$RemplacerTable
}
if ($PSBoundParameters.ContainsKey('VirguleDecimale')) { $options.virguleDecimale = [bool]$VirguleDecimale }
if ($PSBoundParameters.ContainsKey('SeparateurDecimal')) { $options.separateurDecimal = $SeparateurDecimal }
foreach ($paire in @{ noms=$NomsCsv; types=$TypesCsv; correspondance=$CorrespondanceCsv }.GetEnumerator()) {
    if (!$paire.Value) { continue }
    # Envelopper le tableau pour conserver un tableau vide ou à un seul élément en PowerShell 5.1.
    $lu = ConvertFrom-Json ('{"liste":' + $paire.Value + '}')
    if ($lu.liste -isnot [array]) { throw 'Attendu : un tableau JSON de chaînes ou de valeurs nulles.' }
    $options[$paire.Key] = $lu.liste
}
$baseLocale = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
$sourceLocale = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ImportCsv)
$racineRejets = if ($DossierTemporaire) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DossierTemporaire)
} else { [IO.Path]::GetTempPath() }
$sessionCsv = [PsSqlite.Session]::new($baseLocale,$false,$false)
try {
    $destinationRejets = if ($FichierRejets) {
        $cheminRejets = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FichierRejets)
        if (![IO.Directory]::Exists([IO.Path]::GetDirectoryName($cheminRejets))) { throw 'Dossier des rejets introuvable.' }
        if ([IO.File]::Exists($cheminRejets) -or [IO.Directory]::Exists($cheminRejets)) { throw 'Le chemin des rejets existe déjà.' }
        $cheminRejets
    }
    $travail = $sessionCsv.DemarrerImportCsv($sourceLocale,$null,$options,$racineRejets)
    do {
        $bilan = $travail.Bilan()
        if ($bilan.etat -in 'attente','analyse','import') { Start-Sleep -Milliseconds 100 }
    } while ($bilan.etat -in 'attente','analyse','import')
    'Import CSV | Lues : {0} | Insérées : {1} | Ignorées : {2} | Rejetées : {3} | Durée : {4} ms' -f
        $bilan.lues,$bilan.inserees,$bilan.ignorees,$bilan.rejetees,$bilan.dureeMs
    if ($destinationRejets -and $bilan.rejets) {
        $lireRejets = $travail.OuvrirRejets()
        try {
            $ecrireRejets = [IO.File]::Open($destinationRejets,[IO.FileMode]::CreateNew)
            try { $lireRejets.CopyTo($ecrireRejets) } finally { $ecrireRejets.Dispose() }
        } finally { $lireRejets.Dispose() }
        "Rejets enregistrés dans $destinationRejets"
    }
    if ($bilan.etat -ne 'termine') { throw $bilan.erreur }
} finally { $sessionCsv.Dispose() }

    } @optionsModule
    return
}
if ($modeActif -eq "Requete") {
    $optionsModule["Requete"] = $Requete
    & {
param([string]$Requete,[string]$ExportCsv,[string]$Separateur=';')

if ([string]::IsNullOrWhiteSpace($Base) -or [string]::IsNullOrWhiteSpace($Requete)) {
    throw 'Indiquez -Base et -Requete.'
}
$cheminBase = (Resolve-Path -LiteralPath $Base).ProviderPath
$cheminSql = (Resolve-Path -LiteralPath $Requete).ProviderPath
$sql = [IO.File]::ReadAllText($cheminSql)
$valeurs = [object[]]@()
$entete = [regex]::Match($sql,'\A-- PS-SQLITE J2 ([^\r\n]*)(?:\r\n|\n|\r|\z)')
if ($entete.Success) {
    $optionsJson = @{}
    if ($PSVersionTable.PSVersion -ge [version]'7.5') { $optionsJson.DateKind = 'String' }
    $metadonnees = ConvertFrom-Json -InputObject ('{"valeurs":'+$entete.Groups[1].Value+'}') @optionsJson
    if ($metadonnees.valeurs -isnot [array]) { throw 'Tableau de paramètres SQL attendu.' }
    $valeurs = $metadonnees.valeurs
    $sql = $sql.Substring($entete.Length)
}

$session = [PsSqlite.Session]::new($cheminBase,$true,$false)
try {
    if (!$PSBoundParameters.ContainsKey('ExportCsv')) {
        $session.ApercuJointures($sql,$valeurs,1000)
        return
    }
    if ([string]::IsNullOrWhiteSpace($ExportCsv)) { throw 'Indiquez le fichier CSV de destination.' }
    $cible = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ExportCsv)
    if ([IO.File]::Exists($cible)) { throw 'Le fichier CSV de destination existe déjà.' }
    $provisoire = Join-Path ([IO.Path]::GetDirectoryName($cible)) ('.pssqlite-j2-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try {
        $flux = [IO.File]::Open($provisoire,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $session.ExporterJointures($sql,$valeurs,$Separateur,$true,$flux) }
        finally { $flux.Dispose() }
        [IO.File]::Move($provisoire,$cible)
    } finally {
        if ([IO.File]::Exists($provisoire)) { [IO.File]::Delete($provisoire) }
    }
} finally { $session.Dispose() }

    } @optionsModule
    return
}
$requete = @'
param($Contexte,$Etat)
$ErrorActionPreference = 'Stop'
$r = $Contexte.Request
$rep = $Contexte.Response
$admise = $arreter = $false
$chrono = [Diagnostics.Stopwatch]::StartNew()

function Send-PsSqlite {
    param([int]$Statut,[string]$Texte,[string]$Type = 'application/json')
    $octets = [Text.Encoding]::UTF8.GetBytes($Texte)
    if ($r.Url.AbsolutePath -eq '/api/schema') {
        $rep.Headers['Server-Timing'] = "pssqlite;dur=$($chrono.ElapsedMilliseconds)"
    }
    $rep.StatusCode = $Statut
    $rep.ContentType = "$Type; charset=utf-8"
    $rep.ContentLength64 = $octets.Length
    $rep.OutputStream.Write($octets,0,$octets.Length)
}

function Write-PsSqliteErreur {
    param([int]$Statut,[string]$Message,[int]$Position = -1,[int]$Code = 0)
    Send-PsSqlite $Statut ([PsSqlite.Json]::Texte(@{
        erreur=$Message; position=$Position; code=$Code; dureeMs=$chrono.ElapsedMilliseconds
    }))
}

function Get-PsSqliteChemin([string]$Chemin) {
    if ([string]::IsNullOrWhiteSpace($Chemin)) { throw 'Chemin manquant.' }
    if (![IO.Path]::IsPathRooted($Chemin)) { $Chemin = [IO.Path]::Combine($Etat.Dossier,$Chemin) }
    $complet = [IO.Path]::GetFullPath($Chemin)
    if ($complet -notmatch '^[a-z]:\\[^:]*$') { throw 'Choisissez un chemin de fichier local.' }
    return $complet
}

function Get-PsSqliteDossier([string]$Chemin,[string]$Type = 'bases',[switch]$ParentSiFichier) {
    $extensions = switch ($Type) {
        'bases' { '.db','.db3','.sqlite','.sqlite3' }
        'sql' { '.sql','.txt' }
        'csv' { '.csv','.tsv','.txt' }
        default { throw 'Type de fichiers inconnu.' }
    }
    $racine = Get-PsSqliteChemin $Chemin
    $d = [IO.DirectoryInfo]::new($racine)
    if ($ParentSiFichier -and $Chemin -notmatch '[\\/]$' -and !$d.Exists -and $d.Parent) {
        $d = $d.Parent
        $racine = $d.FullName
    }
    $liste = [Collections.ArrayList]::new()
    foreach ($f in $d.EnumerateFileSystemInfos()) {
        if ($f.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) { continue }
        $dossier = $f -is [IO.DirectoryInfo]
        if ($dossier -or $f.Extension -in $extensions) {
            [void]$liste.Add(@{nom=$f.Name; chemin=$f.FullName; dossier=$dossier})
            if ($liste.Count -ge 1000) { break }
        }
    }
    return [PsSqlite.Json]::Texte(@{chemin=$racine; parent=$d.Parent.FullName; entrees=$liste})
}

try {
    if ($Etat.Arret.IsCancellationRequested) { Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
    $rep.Headers['Cache-Control'] = 'no-store'
    # Conserver Origin pour les POST de la page, sans transmettre son adresse à un tiers.
    $rep.Headers['Referrer-Policy'] = 'same-origin'
    $rep.Headers['X-Content-Type-Options'] = 'nosniff'
    $rep.Headers['Content-Security-Policy'] = "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; object-src 'none'"
    $autorite = $r.Headers['Host']
    $origine = $r.Headers['Origin']
    if ($autorite -notin @("localhost:$($Etat.Port)","127.0.0.1:$($Etat.Port)") -or
        ($null -ne $origine -and $origine -ne "http://$autorite") -or
        ![Net.IPAddress]::IsLoopback($r.RemoteEndPoint.Address)) {
        Write-PsSqliteErreur 403 'Origine ou hôte interdit.'
        return
    }

    $route = $r.Url.AbsolutePath
    $methode = $r.HttpMethod
    $upload = $methode -eq 'POST' -and $route -eq '/api/televerser'
    if (!$upload -and ($r.ContentLength64 -gt 1048576 -or ($r.HasEntityBody -and $r.ContentLength64 -lt 0))) {
        Write-PsSqliteErreur 413 'Corps trop grand ou longueur inconnue.'
        return
    }
    if ($route -eq '/' -and $methode -eq 'GET' -and $r.QueryString['jeton']) {
        $valide = $false
        [Threading.Monitor]::Enter($Etat)
        try {
            if ($Etat.Jeton -and [string]::Equals($r.QueryString['jeton'],$Etat.Jeton,[StringComparison]::Ordinal)) {
                $Etat.Jeton = $null
                $valide = $true
            }
        } finally { [Threading.Monitor]::Exit($Etat) }
        if (!$valide) { Write-PsSqliteErreur 401 'Jeton invalide ou déjà utilisé.'; return }
        $rep.Headers['Referrer-Policy'] = 'no-referrer'
        $rep.Headers['Set-Cookie'] = "PSQL$($Etat.Port)=$($Etat.Cookie); Path=/; HttpOnly; SameSite=Strict"
        $rep.RedirectLocation = '/'
        Send-PsSqlite 303 ''
        return
    }
    if (![string]::Equals($r.Cookies["PSQL$($Etat.Port)"].Value,$Etat.Cookie,[StringComparison]::Ordinal)) {
        Write-PsSqliteErreur 401 'Ouvrez le lien affiché dans la console.'
        return
    }
    if ($methode -eq 'GET' -and $Etat.Fichiers.ContainsKey($route)) {
        $fichier = $Etat.Fichiers[$route]
        Send-PsSqlite 200 $fichier.Texte $fichier.Type
        return
    }
    $sessions = $Etat.Sessions
    $cle = "$methode $route"
    if ($cle -notin 'POST /api/arret','POST /api/presence') {
        $admise = $Etat.Cycle.Entrer()
        if (!$admise) { Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
    }
    if ($upload) {
        if ($r.ContentType -notmatch '^application/octet-stream(?:\s*;|$)') {
            Write-PsSqliteErreur 415 'Le format application/octet-stream est requis.'
            return
        }
        $s = $null
        if (!$sessions.TryGetValue([string]$r.QueryString['id'],[ref]$s)) {
            Write-PsSqliteErreur 404 'Session introuvable.'
            return
        }
        $fichier = $s.Televerser($r.InputStream,$r.ContentLength64,$Etat.TailleMaxTeleversement,$Etat.RacineTeleversements)
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte($fichier))
        return
    }
    if ($methode -eq 'POST') {
        if ($r.ContentType -notmatch '^application/json(?:\s*;|$)') {
            Write-PsSqliteErreur 415 'Le format JSON est requis.'
            return
        }
        $lecteur = [IO.StreamReader]::new($r.InputStream,[Text.UTF8Encoding]::new($false,$true),$false)
        try { $texte = $lecteur.ReadToEnd() } finally { $lecteur.Dispose() }
        $options = @{}
        if ($PSVersionTable.PSVersion -ge [version]'7.5') { $options.DateKind = 'String' }
        if (!$texte.TrimStart().StartsWith('{')) { throw 'Objet JSON attendu.' }
        $corps = ConvertFrom-Json -InputObject $texte @options
        if ($corps -isnot [PSCustomObject]) { throw 'Objet JSON attendu.' }
    }

    if ($cle -eq 'POST /api/presence') {
        $Etat.Cycle.Presence()
        Send-PsSqlite 200 '{}'
        return
    }
    if ($cle -eq 'POST /api/arret') {
        $motif = $Etat.Cycle.DemanderArret($sessions,$null)
        if ($motif) { Write-PsSqliteErreur 409 $motif; return }
        $arreter = $true
        Send-PsSqlite 200 '{}'
        return
    }
    if ($Etat.Routes.ContainsKey($cle)) {
        $null = & ([scriptblock]::Create($Etat.Routes[$cle]))
        return
    }
    switch ($cle) {
        'GET /api/capacites' { Send-PsSqlite 200 $Etat.Capacites }
        'GET /api/sessions' {
            $liste = [Collections.ArrayList]::new()
            foreach ($s in $sessions.Values) { [void]$liste.Add($s.Info()) }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($liste))
        }
        'GET /api/dossier' {
            $type = $r.QueryString['type']
            if ($null -eq $type) { $type = 'bases' }
            $parentSiFichier = $r.QueryString['parentSiFichier'] -eq '1'
            Send-PsSqlite 200 (Get-PsSqliteDossier $r.QueryString['chemin'] $type -ParentSiFichier:$parentSiFichier)
        }
        { $_ -in 'POST /api/ouvrir','POST /api/creer' } {
            $creer = $route -eq '/api/creer'
            if ($null -ne $corps.lectureSeule -and $corps.lectureSeule -isnot [bool]) { throw 'Mode de lecture invalide.' }
            $ro = $Etat.LectureSeule -or [bool]$corps.lectureSeule
            if ($creer -and $ro) { Write-PsSqliteErreur 403 'Création interdite en lecture seule.'; return }
            $s = [PsSqlite.Session]::new((Get-PsSqliteChemin $corps.chemin),$ro,$creer)
            [Threading.Monitor]::Enter($Etat)
            try {
                $arrete = $Etat.Arret.IsCancellationRequested
                if (!$arrete) { $sessions[$s.Id] = $s }
            } finally { [Threading.Monitor]::Exit($Etat) }
            if ($arrete) { $s.Dispose(); Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($s.Info()))
        }
        { $_ -in 'GET /api/schema','GET /api/schema/complements','GET /api/schema/objet','POST /api/fermer','POST /api/executer','POST /api/interrompre' } {
            $id = if ($methode -eq 'GET') { $r.QueryString['id'] } else { $corps.id }
            $s = $null
            if (!$id -or !$sessions.TryGetValue([string]$id,[ref]$s)) {
                Write-PsSqliteErreur 404 'Session introuvable.'
                return
            }
            switch ($route) {
                '/api/fermer' {
                    if ($sessions.TryRemove($id,[ref]$s)) { $s.Dispose() }
                    Send-PsSqlite 200 '{}'
                }
                '/api/schema' { Send-PsSqlite 200 $s.Schema() }
                '/api/schema/complements' { Send-PsSqlite 200 $s.SchemaComplements() }
                '/api/schema/objet' {
                    # Décodage UTF-8 explicite de l'URL brute : un nom accentué ne doit pas dépendre
                    # de la page de codes de HttpListener.
                    $nom = $r.QueryString['nom']
                    $brute = [string]$r.Url.Query
                    if ($brute) {
                        foreach ($paire in $brute.TrimStart('?').Split('&')) {
                            $kv = $paire.Split([char[]]'=',2)
                            if ($kv.Count -eq 2 -and $kv[0] -eq 'nom') { $nom = [Uri]::UnescapeDataString($kv[1]) }
                        }
                    }
                    Send-PsSqlite 200 $s.DetailObjet([string]$nom)
                }
                '/api/interrompre' { Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$s.Interrompre()})) }
                '/api/executer' {
                    $plafond = 1000
                    if ($null -ne $corps.plafond) {
                        if ($corps.plafond -isnot [long] -and $corps.plafond -isnot [int]) { throw 'Plafond entier attendu.' }
                        $plafond = [int]$corps.plafond
                    }
                    if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                    if ($null -ne $corps.valeurs -and $corps.valeurs -isnot [array]) { throw 'Tableau de valeurs attendu.' }
                    if ($null -ne $corps.noms -and $corps.noms -isnot [PSCustomObject]) { throw 'Objet de paramètres attendu.' }
                    $noms = [hashtable]::new([StringComparer]::Ordinal)
                    foreach ($p in $corps.noms.PSObject.Properties) {
                        if ($null -ne $p) { $noms[$p.Name] = $p.Value }
                    }
                    $json = $s.Executer($corps.sql,$noms,$corps.valeurs,$plafond)
                    Send-PsSqlite 200 $json
                }
            }
        }
        default { Write-PsSqliteErreur 404 'Route inconnue.' }
    }
} catch {
    $e = $_.Exception.GetBaseException()
    try {
        if ($e -is [PsSqlite.ErreurSql]) {
            Write-PsSqliteErreur 400 $e.Message $e.Position $e.Code
        } elseif ($e -is [PsSqlite.CorpsTropGrand]) {
            Write-PsSqliteErreur 413 $e.Message
        } else { Write-PsSqliteErreur 400 $e.Message }
    } catch { }
} finally {
    if ($admise) { $Etat.Cycle.Sortir() }
    try { $rep.Close() } catch { }
    # La boucle d'écoute peut maintenant libérer le préfixe HTTP.
    if ($arreter) { $Etat.Arret.Cancel() }
}
'@
$modulesServeur = [ordered]@{}
$modulesServeur["a-propos"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9hLXByb3BvcycgewogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5BUHJvcG9zXTo6SW5mbygpKQp9DQo="))
$modulesServeur["brouillons"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9icm91aWxsb25zJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkJyb3VpbGxvbnNdOjpMaXN0ZXIoW3N0cmluZ10kci5RdWVyeVN0cmluZ1sncGFnZSddKSkKfQoKUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvYnJvdWlsbG9ucy9lY3JpcmUnIHsKICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAncGFnZScsJ2NsZScsJ2Jhc2UnLCd0ZXh0ZScpIHsKICAgICAgICBpZiAoJGNvcnBzLiRjaGFtcCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgIkNoYcOubmUgYXR0ZW5kdWUgcG91ciAkY2hhbXAuIiB9CiAgICB9CiAgICBmb3JlYWNoICgkY2hhbXAgaW4gJ3RpdHJlJywnZmljaGllcicpIHsKICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy4kY2hhbXAgLWFuZCAkY29ycHMuJGNoYW1wIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAiQ2hhw65uZSBhdHRlbmR1ZSBwb3VyICRjaGFtcC4iIH0KICAgIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmxlY3R1cmVTZXVsZSAtYW5kICRjb3Jwcy5sZWN0dXJlU2V1bGUgLWlzbm90IFtib29sXSkgeyB0aHJvdyAnQm9vbMOpZW4gYXR0ZW5kdSBwb3VyIGxlY3R1cmVTZXVsZS4nIH0KICAgIGlmICgkY29ycHMubnVtZXJvIC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5udW1lcm8gLWlzbm90IFtsb25nXSkgeyB0aHJvdyAnTnVtw6lybyBkJydvcMOpcmF0aW9uIGVudGllciBhdHRlbmR1LicgfQogICAgJGJhc2UgPSBHZXQtUHNTcWxpdGVDaGVtaW4gJGNvcnBzLmJhc2UKICAgIFtQc1NxbGl0ZS5Ccm91aWxsb25zXTo6RWNyaXJlKCRjb3Jwcy5wYWdlLCRjb3Jwcy5jbGUsW2xvbmddJGNvcnBzLm51bWVybywkYmFzZSxbYm9vbF0kY29ycHMubGVjdHVyZVNldWxlLFtzdHJpbmddJGNvcnBzLnRpdHJlLFtzdHJpbmddJGNvcnBzLmZpY2hpZXIsJGNvcnBzLnRleHRlKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJ3t9Jwp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9icm91aWxsb25zL3N1cHByaW1lcicgewogICAgaWYgKCRjb3Jwcy5udW1lcm8gLWlzbm90IFtpbnRdIC1hbmQgJGNvcnBzLm51bWVybyAtaXNub3QgW2xvbmddKSB7IHRocm93ICdOdW3DqXJvIGQnJ29ww6lyYXRpb24gZW50aWVyIGF0dGVuZHUuJyB9CiAgICBbUHNTcWxpdGUuQnJvdWlsbG9uc106OlN1cHByaW1lcihbc3RyaW5nXSRjb3Jwcy5wYWdlLFtzdHJpbmddJGNvcnBzLmNsZSxbbG9uZ10kY29ycHMubnVtZXJvKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJ3t9Jwp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9icm91aWxsb25zL3ByZXNlbmNlJyB7CiAgICBbUHNTcWxpdGUuQnJvdWlsbG9uc106OlZ1KFtzdHJpbmddJGNvcnBzLnBhZ2UpCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAne30nCn0KClJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAnL2FwaS9tb2R1bGVzL2Jyb3VpbGxvbnMvZGVwYXJ0JyB7CiAgICBbUHNTcWxpdGUuQnJvdWlsbG9uc106OlBhcnRpcihbc3RyaW5nXSRjb3Jwcy5wYWdlKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJ3t9Jwp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9icm91aWxsb25zL3JldGlyZXInIHsKICAgIFtQc1NxbGl0ZS5Ccm91aWxsb25zXTo6UmV0aXJlcihbc3RyaW5nXSRjb3Jwcy5pZCkKICAgIFNlbmQtUHNTcWxpdGUgMjAwICd7fScKfQo="))
$modulesServeur["concepteur-table"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAnY2hhcmdlcicsJ3ZhbGlkZXInLCdhcHBsaXF1ZXInKSB7CiAgICAkY2hlbWluTW9kdWxlID0gIi9hcGkvbW9kdWxlcy9jb25jZXB0ZXVyLXRhYmxlLyRvcGVyYXRpb24iCiAgICBSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJGNoZW1pbk1vZHVsZSB7CiAgICAgICAgJG9wID0gJHIuVXJsLkFic29sdXRlUGF0aC5TcGxpdCgnLycpWy0xXQogICAgICAgICRzZXNzaW9uVGFibGUgPSAkbnVsbAogICAgICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kc2Vzc2lvblRhYmxlKSkgewogICAgICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJwogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgaWYgKCRvcCAtZXEgJ2FwcGxpcXVlcicpIHsKICAgICAgICAgICAgaWYgKCRzZXNzaW9uVGFibGUuTGVjdHVyZVNldWxlIC1vciAkRXRhdC5MZWN0dXJlU2V1bGUpIHsKICAgICAgICAgICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAnSW1wb3NzaWJsZSBkZSBtb2RpZmllciBsYSBiYXNlIGVuIGxlY3R1cmUgc2V1bGUuJwogICAgICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgICAgIH0KICAgICAgICAgICAgaWYgKCRjb3Jwcy5jb25maXJtZSAtaXNub3QgW2Jvb2xdIC1vciAhJGNvcnBzLmNvbmZpcm1lKSB7IHRocm93ICdDb25maXJtYXRpb24gZXhwbGljaXRlIHJlcXVpc2UuJyB9CiAgICAgICAgfQogICAgICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnc2NoZW1hJywndGFibGUnLCdhbmNpZW5TcWwnLCdzcWwnKSB7CiAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLiRjaGFtcCAtYW5kICRjb3Jwcy4kY2hhbXAgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgICAgIH0KICAgICAgICAkc2NoZW1hVGFibGUgPSBpZiAoJG51bGwgLWVxICRjb3Jwcy5zY2hlbWEpIHsgJ21haW4nIH0gZWxzZSB7ICRjb3Jwcy5zY2hlbWEgfQogICAgICAgICR0YWJsZSA9IGlmICgkbnVsbCAtZXEgJGNvcnBzLnRhYmxlKSB7IFtOdWxsU3RyaW5nXTo6VmFsdWUgfSBlbHNlIHsgJGNvcnBzLnRhYmxlIH0KICAgICAgICAkc291cmNlcyA9ICRudWxsCiAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuc291cmNlcykgewogICAgICAgICAgICBpZiAoJGNvcnBzLnNvdXJjZXMgLWlzbm90IFthcnJheV0pIHsgdGhyb3cgJ1RhYmxlYXUgZGVzIHNvdXJjZXMgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgZm9yZWFjaCAoJG5vbSBpbiAkY29ycHMuc291cmNlcykgewogICAgICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkbm9tIC1hbmQgKCRub20gLWlzbm90IFtzdHJpbmddIC1vciAhJG5vbSkpIHsgdGhyb3cgJ1NvdXJjZSBpbnZhbGlkZS4nIH0KICAgICAgICAgICAgfQogICAgICAgICAgICAkc291cmNlcyA9IFtzdHJpbmdbXV0kY29ycHMuc291cmNlcwogICAgICAgIH0KICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAkc2Vzc2lvblRhYmxlLkNvbmNldm9pclRhYmxlKCRvcCwkc2NoZW1hVGFibGUsJHRhYmxlLCRjb3Jwcy5hbmNpZW5TcWwsJGNvcnBzLnNxbCwkc291cmNlcywoJG9wIC1lcSAnYXBwbGlxdWVyJykpCiAgICB9Cn0K"))
$modulesServeur["edition-donnees"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvZWRpdGlvbi1kb25uZWVzJyB7CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgIGlmICgkY29ycHMudGFibGUgLWlzbm90IFtzdHJpbmddIC1vciAkY29ycHMuYWN0aW9uIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGFibGUgZXQgb3DDqXJhdGlvbiBhdHRlbmR1ZXMuJyB9CiAgICBpZiAoJGNvcnBzLmFjdGlvbiAtY25vdGluICdsaXJlJywncmVjaGFyZ2VyJyAtYW5kICgkRXRhdC5MZWN0dXJlU2V1bGUgLW9yICRzLkxlY3R1cmVTZXVsZSkpIHsKICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Jhc2Ugb3V2ZXJ0ZSBlbiBsZWN0dXJlIHNldWxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgICRwbGFmb25kID0gMjAwCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5wbGFmb25kKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5wbGFmb25kIC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5wbGFmb25kIC1pc25vdCBbbG9uZ10pIHsgdGhyb3cgJ1BsYWZvbmQgZW50aWVyIGF0dGVuZHUuJyB9CiAgICAgICAgJHBsYWZvbmQgPSBbaW50XSRjb3Jwcy5wbGFmb25kCiAgICB9CiAgICBpZiAoJGNvcnBzLmFjdGlvbiAtY25lICdsaXJlJyAtYW5kICRjb3Jwcy52ZXJzaW9uIC1pc25vdCBbbG9uZ10gLWFuZCAkY29ycHMudmVyc2lvbiAtaXNub3QgW2ludF0pIHsKICAgICAgICB0aHJvdyAnVmVyc2lvbiBkdSBzY2jDqW1hIGF0dGVuZHVlLicKICAgIH0KICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnb3JpZ2luZScsJ3NhaXNpZXMnKSB7CiAgICAgICAgaWYgKCRudWxsIC1lcSAkY29ycHMuJGNoYW1wKSB7IGNvbnRpbnVlIH0KICAgICAgICBpZiAoJGNvcnBzLiRjaGFtcCAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSBjZWxsdWxlcyBhdHRlbmR1LicgfQogICAgICAgIGZvcmVhY2ggKCR2YWxldXIgaW4gJGNvcnBzLiRjaGFtcCkgewogICAgICAgICAgICBpZiAoJHZhbGV1ciAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0NlbGx1bGUgaW52YWxpZGUuJyB9CiAgICAgICAgfQogICAgfQogICAgJGpzb24gPSAkcy5FZGl0ZXJEb25uZWVzKCRjb3Jwcy50YWJsZSwkY29ycHMuYWN0aW9uLCRwbGFmb25kLFtsb25nXSRjb3Jwcy52ZXJzaW9uLCRjb3Jwcy5vcmlnaW5lLCRjb3Jwcy5zYWlzaWVzKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGpzb24KfQo="))
$modulesServeur["historique"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9oaXN0b3JpcXVlJyB7CiAgICAkbm9tYnJlID0gMTAwMAogICAgJGRlbWFuZGUgPSAkci5RdWVyeVN0cmluZ1snbiddCiAgICBpZiAoJGRlbWFuZGUpIHsKICAgICAgICBpZiAoJGRlbWFuZGUgLW5vdG1hdGNoICdeXGR7MSw0fSQnKSB7IHRocm93ICJOb21icmUgZCdlbnRyw6llcyBpbnZhbGlkZS4iIH0KICAgICAgICAkbm9tYnJlID0gW2ludF0kZGVtYW5kZQogICAgfQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5IaXN0b3JpcXVlXTo6TGlzdGVyKCRub21icmUpKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9oaXN0b3JpcXVlL3ZpZGVyJyB7CiAgICBbUHNTcWxpdGUuSGlzdG9yaXF1ZV06OlZpZGVyKCkKICAgIFNlbmQtUHNTcWxpdGUgMjAwICd7fScKfQo="))
$modulesServeur["import-csv"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("JHRyYWl0ZW1lbnQgPSB7CiAgICAkaWQgPSBpZiAoJG1ldGhvZGUgLWVxICdHRVQnKSB7ICRyLlF1ZXJ5U3RyaW5nWydpZCddIH0gZWxzZSB7ICRjb3Jwcy5pZCB9CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRpZCAtb3IgISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkb3BlcmF0aW9uID0gJHJvdXRlLlN1YnN0cmluZygnL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJy5MZW5ndGgpCiAgICBpZiAoJG9wZXJhdGlvbiAtaW4gJ3Byb2dyZXNzaW9uJywnYW5udWxlcicsJ3JlamV0cycpIHsKICAgICAgICAkbnVtZXJvID0gaWYgKCRtZXRob2RlIC1lcSAnR0VUJykgeyAkci5RdWVyeVN0cmluZ1sndHJhdmFpbCddIH0gZWxzZSB7ICRjb3Jwcy50cmF2YWlsIH0KICAgICAgICAkdHJhdmFpbCA9ICRzLlRyb3V2ZXJJbXBvcnRDc3YoW3N0cmluZ10kbnVtZXJvKQogICAgICAgIGlmICghJHRyYXZhaWwpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdJbXBvcnQgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgICAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2FubnVsZXInKSB7CiAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7YW5udWxhdGlvbj0kdHJhdmFpbC5Bbm51bGVyKCl9KSkKICAgICAgICB9IGVsc2VpZiAoJG9wZXJhdGlvbiAtZXEgJ3Byb2dyZXNzaW9uJykgewogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZSgkdHJhdmFpbC5CaWxhbigpKSkKICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAkZmx1eCA9ICR0cmF2YWlsLk91dnJpclJlamV0cygpCiAgICAgICAgICAgIGlmICghJGZsdXgpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdGaWNoaWVyIGRlIHJlamV0cyBpbmRpc3BvbmlibGUuJzsgcmV0dXJuIH0KICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50VHlwZSA9ICd0ZXh0L2NzdjsgY2hhcnNldD11dGYtOCcKICAgICAgICAgICAgICAgICRyZXAuSGVhZGVyc1snQ29udGVudC1EaXNwb3NpdGlvbiddID0gJ2F0dGFjaG1lbnQ7IGZpbGVuYW1lPSJyZWpldHMtaW1wb3J0LWNzdi5jc3YiJwogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50TGVuZ3RoNjQgPSAkZmx1eC5MZW5ndGgKICAgICAgICAgICAgICAgICRmbHV4LkNvcHlUbygkcmVwLk91dHB1dFN0cmVhbSkKICAgICAgICAgICAgfSBmaW5hbGx5IHsgJGZsdXguRGlzcG9zZSgpIH0KICAgICAgICB9CiAgICAgICAgcmV0dXJuCiAgICB9CgogICAgaWYgKCRvcGVyYXRpb24gLWVxICd0YWJsZXMnKSB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5EZXN0aW5hdGlvbnNDc3YoKSk7IHJldHVybiB9CiAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2NvbG9ubmVzJykgeyBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuQ29sb25uZXNEZXN0aW5hdGlvbkNzdigkci5RdWVyeVN0cmluZ1sndGFibGUnXSkpOyByZXR1cm4gfQogICAgaWYgKCRvcGVyYXRpb24gLWVxICdkZW1hcnJlcicgLWFuZCAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICJM4oCZaW1wb3J0IGV4aWdlIHVuZSBiYXNlIG91dmVydGUgZW4gw6ljcml0dXJlLiIKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkY2hlbWluID0gaWYgKCRjb3Jwcy5jaGVtaW4pIHsgR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4gfQogICAgJG9wdGlvbnMgPSBAe30KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLm9wdGlvbnMpIHsKICAgICAgICBpZiAoJGNvcnBzLm9wdGlvbnMgLWlzbm90IFtQU0N1c3RvbU9iamVjdF0pIHsgdGhyb3cgJ0xlcyBvcHRpb25zIENTViBkb2l2ZW50IGZvcm1lciB1biBvYmpldCBKU09OLicgfQogICAgICAgIGZvcmVhY2ggKCRwIGluICRjb3Jwcy5vcHRpb25zLlBTT2JqZWN0LlByb3BlcnRpZXMpIHsgJG9wdGlvbnNbJHAuTmFtZV0gPSAkcC5WYWx1ZSB9CiAgICB9CiAgICBzd2l0Y2ggKCRvcGVyYXRpb24pIHsKICAgICAgICAnYXBlcmN1JyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkY29ycHMubm9tLCRvcHRpb25zKSkgfQogICAgICAgICdwbGFuJyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5QbGFuSW1wb3J0Q3N2KCRjaGVtaW4sJGNvcnBzLnRlbGV2ZXJzZW1lbnQsJG9wdGlvbnMpKSB9CiAgICAgICAgJ2RlbWFycmVyJyB7CiAgICAgICAgICAgICR0cmF2YWlsID0gJHMuRGVtYXJyZXJJbXBvcnRDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkb3B0aW9ucywkRXRhdC5SYWNpbmVUZWxldmVyc2VtZW50cykKICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoJHRyYXZhaWwuQmlsYW4oKSkpCiAgICAgICAgfQogICAgfQp9Cgpmb3JlYWNoICgkbm9tIGluICd0YWJsZXMnLCdjb2xvbm5lcycsJ3Byb2dyZXNzaW9uJywncmVqZXRzJykgewogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgIi9hcGkvbW9kdWxlcy9pbXBvcnQtY3N2LyRub20iICR0cmFpdGVtZW50Cn0KZm9yZWFjaCAoJG5vbSBpbiAnYXBlcmN1JywncGxhbicsJ2RlbWFycmVyJywnYW5udWxlcicpIHsKICAgIFJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAiL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJG5vbSIgJHRyYWl0ZW1lbnQKfQ=="))
$modulesServeur["index"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAnY2hhcmdlcicsJ3ZhbGlkZXInLCdhcHBsaXF1ZXInLCdpbnRlcnJvbXByZScsJ3N1cHByaW1lcicsJ3JlZG9uZGFuY2VzJykgewogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICIvYXBpL21vZHVsZXMvaW5kZXgvJG9wZXJhdGlvbiIgewogICAgICAgICRvcGVyYXRpb25JbmRleCA9ICRyLlVybC5BYnNvbHV0ZVBhdGguU3BsaXQoJy8nKVstMV0KICAgICAgICBpZiAoJG9wZXJhdGlvbkluZGV4IC1lcSAnaW50ZXJyb21wcmUnKSB7CiAgICAgICAgICAgIGlmICgkY29ycHMudHJhdmFpbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0lkZW50aWZpYW50IGRlIHRyYXZhaWwgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtpbnRlcnJvbXB1PVtQc1NxbGl0ZS5Db25jZXB0ZXVySW5kZXhdOjpJbnRlcnJvbXByZSgkY29ycHMudHJhdmFpbCl9KSkKICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgfQogICAgICAgICRiYXNlSW5kZXggPSAkbnVsbAogICAgICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kYmFzZUluZGV4KSkgewogICAgICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJwogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgIyBDaGHDrm5lIGZhY3VsdGF0aXZlIDogJG51bGwgZGV2aWVudCBbTnVsbFN0cmluZ10gcG91ciBuZSBwYXMgYXJyaXZlciBlbiBDIyBzb3VzIGZvcm1lIGRlIGNoYcOubmUgdmlkZS4KICAgICAgICBmdW5jdGlvbiBHZXQtUHNTcWxpdGVDaGFpbmVJbmRleCgkVmFsZXVyLFtzdHJpbmddJENoYW1wKSB7CiAgICAgICAgICAgIGlmICgkbnVsbCAtZXEgJFZhbGV1cikgeyByZXR1cm4gW051bGxTdHJpbmddOjpWYWx1ZSB9CiAgICAgICAgICAgIGlmICgkVmFsZXVyIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAiQ2hhw65uZSBhdHRlbmR1ZSBwb3VyICRDaGFtcC4iIH0KICAgICAgICAgICAgcmV0dXJuICRWYWxldXIKICAgICAgICB9CiAgICAgICAgZnVuY3Rpb24gQ29udmVydFRvLVBzU3FsaXRlRGVmaW5pdGlvbkluZGV4KCRTb3VyY2UpIHsKICAgICAgICAgICAgaWYgKCRTb3VyY2UgLWlzbm90IFtQU0N1c3RvbU9iamVjdF0pIHsgdGhyb3cgIkTDqWZpbml0aW9uIGTigJlpbmRleCBhdHRlbmR1ZS4iIH0KICAgICAgICAgICAgZm9yZWFjaCAoJGNoYW1wIGluICd0YWJsZScsJ25vbScpIHsKICAgICAgICAgICAgICAgIGlmICgkU291cmNlLiRjaGFtcCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgIkNoYcOubmUgYXR0ZW5kdWUgcG91ciAkY2hhbXAuIiB9CiAgICAgICAgICAgIH0KICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkU291cmNlLnVuaXF1ZSAtYW5kICRTb3VyY2UudW5pcXVlIC1pc25vdCBbYm9vbF0pIHsgdGhyb3cgJ0Jvb2zDqWVuIGF0dGVuZHUgcG91ciB1bmlxdWUuJyB9CiAgICAgICAgICAgICRkZWZpbml0aW9uID0gW1BzU3FsaXRlLkRlZmluaXRpb25JbmRleF06Om5ldygpCiAgICAgICAgICAgICRkZWZpbml0aW9uLlRhYmxlID0gJFNvdXJjZS50YWJsZQogICAgICAgICAgICAkZGVmaW5pdGlvbi5Ob20gPSAkU291cmNlLm5vbQogICAgICAgICAgICAkZGVmaW5pdGlvbi5VbmlxdWUgPSBbYm9vbF0kU291cmNlLnVuaXF1ZQogICAgICAgICAgICAkZGVmaW5pdGlvbi5XaGVyZSA9IEdldC1Qc1NxbGl0ZUNoYWluZUluZGV4ICRTb3VyY2Uud2hlcmUgJ3doZXJlJwogICAgICAgICAgICBpZiAoJFNvdXJjZS50ZXJtZXMgLWlzbm90IFthcnJheV0pIHsgdGhyb3cgJ1RhYmxlYXUgZGUgdGVybWVzIGF0dGVuZHUuJyB9CiAgICAgICAgICAgIGlmICgkU291cmNlLnRlcm1lcy5Db3VudCAtZ3QgNjQpIHsgdGhyb3cgJ0F1IHBsdXMgNjQgdGVybWVzIHBhciBpbmRleC4nIH0KICAgICAgICAgICAgZm9yZWFjaCAoJHQgaW4gJFNvdXJjZS50ZXJtZXMpIHsKICAgICAgICAgICAgICAgIGlmICgkdCAtaXNub3QgW1BTQ3VzdG9tT2JqZWN0XSkgeyB0aHJvdyAiVGVybWUgZOKAmWluZGV4IGludmFsaWRlLiIgfQogICAgICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkdC5kZXNjIC1hbmQgJHQuZGVzYyAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdCb29sw6llbiBhdHRlbmR1IHBvdXIgZGVzYy4nIH0KICAgICAgICAgICAgICAgICR0ZXJtZSA9IFtQc1NxbGl0ZS5UZXJtZUluZGV4XTo6bmV3KCkKICAgICAgICAgICAgICAgICR0ZXJtZS5Db2xvbm5lID0gR2V0LVBzU3FsaXRlQ2hhaW5lSW5kZXggJHQuY29sb25uZSAnY29sb25uZScKICAgICAgICAgICAgICAgICR0ZXJtZS5FeHByZXNzaW9uID0gR2V0LVBzU3FsaXRlQ2hhaW5lSW5kZXggJHQuZXhwcmVzc2lvbiAnZXhwcmVzc2lvbicKICAgICAgICAgICAgICAgICR0ZXJtZS5Db2xsYXRpb24gPSBHZXQtUHNTcWxpdGVDaGFpbmVJbmRleCAkdC5jb2xsYXRpb24gJ2NvbGxhdGlvbicKICAgICAgICAgICAgICAgICR0ZXJtZS5EZXNjID0gW2Jvb2xdJHQuZGVzYwogICAgICAgICAgICAgICAgJGRlZmluaXRpb24uVGVybWVzLkFkZCgkdGVybWUpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgcmV0dXJuICwkZGVmaW5pdGlvbgogICAgICAgIH0KICAgICAgICBzd2l0Y2ggKCRvcGVyYXRpb25JbmRleCkgewogICAgICAgICAgICAnY2hhcmdlcicgewogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy50YWJsZSAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ05vbSBkZSB0YWJsZSBhdHRlbmR1LicgfQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGJhc2VJbmRleC5DaGFyZ2VySW5kZXgoJGNvcnBzLnRhYmxlLChHZXQtUHNTcWxpdGVDaGFpbmVJbmRleCAkY29ycHMuaW5kZXggJ2luZGV4JykpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgJ3ZhbGlkZXInIHsKICAgICAgICAgICAgICAgICRkZWZpbml0aW9uID0gQ29udmVydFRvLVBzU3FsaXRlRGVmaW5pdGlvbkluZGV4ICRjb3Jwcy5kZWZpbml0aW9uCiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAkYmFzZUluZGV4LlZhbGlkZXJJbmRleCgkZGVmaW5pdGlvbiwoR2V0LVBzU3FsaXRlQ2hhaW5lSW5kZXggJGNvcnBzLmFuY2llbiAnYW5jaWVuJykpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgJ2FwcGxpcXVlcicgewogICAgICAgICAgICAgICAgaWYgKCRiYXNlSW5kZXguTGVjdHVyZVNldWxlKSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAiQmFzZSBlbiBsZWN0dXJlIHNldWxlIDogbOKAmWluZGV4IG5lIHBldXQgcGFzIMOqdHJlIGFwcGxpcXXDqS4iOyByZXR1cm4gfQogICAgICAgICAgICAgICAgJGRlZmluaXRpb24gPSBDb252ZXJ0VG8tUHNTcWxpdGVEZWZpbml0aW9uSW5kZXggJGNvcnBzLmRlZmluaXRpb24KICAgICAgICAgICAgICAgICRhbmNpZW4gPSBHZXQtUHNTcWxpdGVDaGFpbmVJbmRleCAkY29ycHMuYW5jaWVuICdhbmNpZW4nCiAgICAgICAgICAgICAgICAkYW5jaWVuU3FsID0gR2V0LVBzU3FsaXRlQ2hhaW5lSW5kZXggJGNvcnBzLmFuY2llblNxbCAnYW5jaWVuU3FsJwogICAgICAgICAgICAgICAgaWYgKCRhbmNpZW4gLWlzIFtzdHJpbmddIC1hbmQgJGFuY2llblNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgIkTDqWZpbml0aW9uIGTigJlvcmlnaW5lIGF0dGVuZHVlIHBvdXIgdW5lIG1vZGlmaWNhdGlvbi4iIH0KICAgICAgICAgICAgICAgIGlmICgkY29ycHMudHJhdmFpbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0lkZW50aWZpYW50IGRlIHRyYXZhaWwgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICRiYXNlSW5kZXguQXBwbGlxdWVySW5kZXgoJGRlZmluaXRpb24sJGFuY2llbiwkYW5jaWVuU3FsLCRjb3Jwcy50cmF2YWlsKQogICAgICAgICAgICB9CiAgICAgICAgICAgICdzdXBwcmltZXInIHsKICAgICAgICAgICAgICAgIGlmICgkYmFzZUluZGV4LkxlY3R1cmVTZXVsZSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Jhc2UgZW4gbGVjdHVyZSBzZXVsZS4nOyByZXR1cm4gfQogICAgICAgICAgICAgICAgZm9yZWFjaCAoJGNoYW1wIGluICdub20nLCdzcWwnKSB7CiAgICAgICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy4kY2hhbXAgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGJhc2VJbmRleC5TdXBwcmltZXJJbmRleFByb3Bvc2UoJGNvcnBzLm5vbSwkY29ycHMuc3FsKQogICAgICAgICAgICB9CiAgICAgICAgICAgICdyZWRvbmRhbmNlcycgeyBTZW5kLVBzU3FsaXRlIDIwMCAkYmFzZUluZGV4LlJhcHBvcnRJbmRleCgpIH0KICAgICAgICB9CiAgICB9Cn0K"))
$modulesServeur["jointures"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvY2FwYWNpdGVzJyB7DQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Db25uZXhpb25dOjpDYXBhY2l0ZXNKb2ludHVyZXMoKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2NvbXB0ZXInIHsNCiAgICAkcyA9ICRudWxsDQogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgew0KICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1Nlc3Npb24gaW50cm91dmFibGUuJw0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgaWYgKCRjb3Jwcy5qZXRvbiAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0lkZW50aWZpYW50IGRlIGNvbXB0YWdlIGF0dGVuZHUuJyB9DQogICAgaWYgKCRjb3Jwcy5hcnJldGVyIC1pcyBbYm9vbF0gLWFuZCAkY29ycHMuYXJyZXRlcikgew0KICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9JHMuQXJyZXRlckNvbXB0YWdlSm9pbnR1cmVzKCRjb3Jwcy5qZXRvbil9KSkNCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIGlmICgkY29ycHMucGFpcmVzIC1pc25vdCBbYXJyYXldIC1vciAhJGNvcnBzLnBhaXJlcy5Db3VudCkgeyB0aHJvdyAnUGFpcmVzIGRlIGNvbG9ubmVzIGF0dGVuZHVlcy4nIH0NCiAgICBmb3JlYWNoICgkZWxlbWVudCBpbiBAKCRjb3JwcykgKyAkY29ycHMucGFpcmVzKSB7DQogICAgICAgIGlmICgkZWxlbWVudC5nYXVjaGUgLWlzbm90IFtzdHJpbmddIC1vciAkZWxlbWVudC5kcm9pdGUgLWlzbm90IFtzdHJpbmddKSB7DQogICAgICAgICAgICB0aHJvdyAnTm9tcyBkZXMgdGFibGVzIG91IGNvbG9ubmVzIGludmFsaWRlcy4nDQogICAgICAgIH0NCiAgICB9DQogICAgJHRhY2hlID0gJHMuTGFuY2VyQ29tcHRhZ2VKb2ludHVyZXMoJGNvcnBzLmpldG9uLCRjb3Jwcy5nYXVjaGUsJGNvcnBzLmRyb2l0ZSwNCiAgICAgICAgW3N0cmluZ1tdXSRjb3Jwcy5wYWlyZXMuZ2F1Y2hlLFtzdHJpbmdbXV0kY29ycHMucGFpcmVzLmRyb2l0ZSkNCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHRhY2hlLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2V4cG9ydCcgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnZhbGV1cnMgLWFuZCAkY29ycHMudmFsZXVycyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSB2YWxldXJzIGF0dGVuZHUuJyB9DQogICAgJHNlcGFyYXRldXIgPSAnOycNCiAgICAkYm9tID0gJHRydWUNCiAgICAkZW5jb2RhZ2UgPSAndXRmOCcNCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5zZXBhcmF0ZXVyKSB7DQogICAgICAgIGlmICgkY29ycHMuc2VwYXJhdGV1ciAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1PDqXBhcmF0ZXVyIENTViBhdHRlbmR1LicgfQ0KICAgICAgICAkc2VwYXJhdGV1ciA9ICRjb3Jwcy5zZXBhcmF0ZXVyDQogICAgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmJvbSkgew0KICAgICAgICBpZiAoJGNvcnBzLmJvbSAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdPcHRpb24gQk9NIGJvb2zDqWVubmUgYXR0ZW5kdWUuJyB9DQogICAgICAgICRib20gPSAkY29ycHMuYm9tDQogICAgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmVuY29kYWdlKSB7DQogICAgICAgIGlmICgkY29ycHMuZW5jb2RhZ2UgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdFbmNvZGFnZSBDU1YgYXR0ZW5kdS4nIH0NCiAgICAgICAgJGVuY29kYWdlID0gJGNvcnBzLmVuY29kYWdlDQogICAgfQ0KICAgICR0aWNrZXQgPSAkcy5QcmVwYXJlckV4cG9ydEpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRzZXBhcmF0ZXVyLCRib20sJGVuY29kYWdlKQ0KICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7dGlja2V0PSR0aWNrZXR9KSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvZXhwb3J0JyB7DQogICAgJHMgPSAkbnVsbA0KICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kci5RdWVyeVN0cmluZ1snaWQnXSxbcmVmXSRzKSkgew0KICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1Nlc3Npb24gaW50cm91dmFibGUuJw0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgJGV4cG9ydCA9ICRzLlJldGlyZXJFeHBvcnRKb2ludHVyZXMoJHIuUXVlcnlTdHJpbmdbJ3RpY2tldCddKQ0KICAgIGlmICghJGV4cG9ydCkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1TDqWzDqWNoYXJnZW1lbnQgaW50cm91dmFibGUgb3UgZXhwaXLDqS4nOyByZXR1cm4gfQ0KDQogICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwDQogICAgJHJlcC5Db250ZW50VHlwZSA9ICJ0ZXh0L2NzdjsgY2hhcnNldD0kKCRleHBvcnQuSmV1Q2FyYWN0ZXJlcykiDQogICAgJHJlcC5IZWFkZXJzWydDb250ZW50LURpc3Bvc2l0aW9uJ10gPSAnYXR0YWNobWVudDsgZmlsZW5hbWU9InJlc3VsdGF0cy5jc3YiJw0KICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQ0KICAgIHRyeSB7DQogICAgICAgICRzLkVjcmlyZUV4cG9ydEpvaW50dXJlcygkZXhwb3J0LCRyZXAuT3V0cHV0U3RyZWFtKQ0KICAgIH0gY2F0Y2ggew0KICAgICAgICBpZiAoJGV4cG9ydC5Db21tZW5jZSkgew0KICAgICAgICAgICAgJHJlcC5BYm9ydCgpDQogICAgICAgICAgICByZXR1cm4NCiAgICAgICAgfQ0KICAgICAgICAkcmVwLkhlYWRlcnMuUmVtb3ZlKCdDb250ZW50LURpc3Bvc2l0aW9uJykNCiAgICAgICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICRmYWxzZQ0KICAgICAgICB0aHJvdw0KICAgIH0NCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL3Z1ZScgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpIHsNCiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICdDcsOpYXRpb24gZGUgdnVlIGludGVyZGl0ZSBlbiBsZWN0dXJlIHNldWxlLicNCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIGlmICgkY29ycHMuY29uZmlybWF0aW9uIC1pc25vdCBbYm9vbF0gLW9yICEkY29ycHMuY29uZmlybWF0aW9uKSB7DQogICAgICAgIHRocm93ICdDb25maXJtZXogbGEgY3LDqWF0aW9uIGRlIGxhIHZ1ZS4nDQogICAgfQ0KICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSAtb3IgJGNvcnBzLm5vbSAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ05vbSBldCB0ZXh0ZSBTUUwgYXR0ZW5kdXMuJyB9DQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMudmFsZXVycyAtYW5kICRjb3Jwcy52YWxldXJzIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICdUYWJsZWF1IGRlIHZhbGV1cnMgYXR0ZW5kdS4nIH0NCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuRW5yZWdpc3RyZXJWdWVKb2ludHVyZXMoJGNvcnBzLm5vbSwkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2FwZXJjdScgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBmb3JlYWNoICgkb3B0aW9uIGluICdmbHV4JywnYXJyZXRlcicpIHsNCiAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuJG9wdGlvbiAtYW5kICRjb3Jwcy4kb3B0aW9uIC1pc25vdCBbYm9vbF0pIHsgdGhyb3cgIk9wdGlvbiBib29sw6llbm5lIGF0dGVuZHVlIHBvdXIgJG9wdGlvbi4iIH0NCiAgICB9DQogICAgJGpldG9uID0gW2d1aWRdOjpFbXB0eQ0KICAgIGlmICgoJGNvcnBzLmZsdXggLW9yICRjb3Jwcy5hcnJldGVyKSAtYW5kDQogICAgICAgICgkY29ycHMuamV0b24gLWlzbm90IFtzdHJpbmddIC1vciAhW2d1aWRdOjpUcnlQYXJzZUV4YWN0KCRjb3Jwcy5qZXRvbiwnRCcsW3JlZl0kamV0b24pKSkgew0KICAgICAgICB0aHJvdyAiSWRlbnRpZmlhbnQgZOKAmWFwZXLDp3UgaW52YWxpZGUuIg0KICAgIH0NCiAgICBpZiAoJGNvcnBzLmFycmV0ZXIpIHsNCiAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtpbnRlcnJvbXB1PSRzLkFycmV0ZXJBcGVyY3VKb2ludHVyZXMoJGpldG9uKX0pKQ0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBTUUwgYXR0ZW5kdS4nIH0NCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy52YWxldXJzIC1hbmQgJGNvcnBzLnZhbGV1cnMgLWlzbm90IFthcnJheV0pIHsgdGhyb3cgJ1RhYmxlYXUgZGUgdmFsZXVycyBhdHRlbmR1LicgfQ0KICAgICRwbGFmb25kID0gMTAwMA0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnBsYWZvbmQpIHsNCiAgICAgICAgaWYgKCRjb3Jwcy5wbGFmb25kIC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5wbGFmb25kIC1pc25vdCBbbG9uZ10pIHsgdGhyb3cgJ1BsYWZvbmQgZW50aWVyIGF0dGVuZHUuJyB9DQogICAgICAgICRwbGFmb25kID0gW2ludF0kY29ycHMucGxhZm9uZA0KICAgIH0NCiAgICBpZiAoJGNvcnBzLmZsdXgpIHsNCiAgICAgICAgaWYgKCRudWxsIC1lcSAkY29ycHMucGxhZm9uZCkgeyAkcGxhZm9uZCA9IDAgfQ0KICAgICAgICBlbHNlaWYgKCRwbGFmb25kIC1sdCAxIC1vciAkcGxhZm9uZCAtZ3QgMTAwMDAwKSB7IHRocm93ICdQbGFmb25kIGhvcnMgbGltaXRlcy4nIH0NCiAgICAgICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwDQogICAgICAgICRyZXAuQ29udGVudFR5cGUgPSAnYXBwbGljYXRpb24veC1uZGpzb247IGNoYXJzZXQ9dXRmLTgnDQogICAgICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQ0KICAgICAgICB0cnkgeyAkcy5EaWZmdXNlckFwZXJjdUpvaW50dXJlcygkamV0b24sJGNvcnBzLnNxbCwkY29ycHMudmFsZXVycywkcGxhZm9uZCwkcmVwLk91dHB1dFN0cmVhbSkgfQ0KICAgICAgICBjYXRjaCB7ICRyZXAuU2VuZENodW5rZWQgPSAkZmFsc2U7IHRocm93IH0NCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VKb2ludHVyZXMoJGNvcnBzLnNxbCwkY29ycHMudmFsZXVycywkcGxhZm9uZCkpDQp9DQo="))
$modulesServeur["maintenance"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("IyBNYWludGVuYW5jZSBkZSBsYSBiYXNlIChkb2NzXE1BSU5URU5BTkNFLm1kKSA6IMOpdGF0LCBpbnTDqWdyaXTDqSwgc3RhdGlzdGlxdWVzIGV0IGluZGV4LCBjb21wYWN0YWdlLAojIHBvaW50IGRlIGNvbnRyw7RsZSBXQUwuIExlcyBvcMOpcmF0aW9ucyByw6lwb25kZW50IGVuIGZsdXggTkRKU09OLCBzdXIgdW5lIGNvbm5leGlvbiBkw6lkacOpZS4KClJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAnL2FwaS9tb2R1bGVzL21haW50ZW5hbmNlL2V0YXQnIHsKICAgICRiYXNlID0gJG51bGwKICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kYmFzZSkpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdCYXNlIGludHJvdXZhYmxlLic7IHJldHVybiB9CiAgICAkbW90aWYgPSBbUHNTcWxpdGUuTWFpbnRlbmFuY2VdOjpNb3RpZlRyYW5zYWN0aW9uKCRFdGF0LlNlc3Npb25zLlZhbHVlcywkYmFzZS5DaGVtaW4pCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLk1haW50ZW5hbmNlXTo6RXRhdCgkYmFzZS5DaGVtaW4sKCRiYXNlLkxlY3R1cmVTZXVsZSAtb3IgJEV0YXQuTGVjdHVyZVNldWxlKSwkbW90aWYpKQp9CgojIENvbnRyw7RsZXMgZCdpbnTDqWdyaXTDqSA6IHBlcm1pcyBlbiBsZWN0dXJlIHNldWxlLCBzdXIgdW5lIGNvbm5leGlvbiBvdXZlcnRlIGVuIGxlY3R1cmUgc2V1bGUuClJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAnL2FwaS9tb2R1bGVzL21haW50ZW5hbmNlL2ludGVncml0ZScgewogICAgJGJhc2UgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRiYXNlKSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgICR0cmF2YWlsID0gJGNvcnBzLnRyYXZhaWwKICAgIGlmICgkdHJhdmFpbCAtaXNub3QgW3N0cmluZ10gLW9yICR0cmF2YWlsIC1jbm90bWF0Y2ggJ15bMC05YS1mXXsxNiw2NH0kJykgeyB0aHJvdyAiSWRlbnRpZmlhbnQgZOKAmW9ww6lyYXRpb24gaW52YWxpZGUuIiB9CiAgICAkY29udHJvbGUgPSAkY29ycHMuY29udHJvbGUKICAgIGlmICgkY29udHJvbGUgLWlzbm90IFtzdHJpbmddIC1vciAkY29udHJvbGUgLWNub3RpbiAncXVpY2tfY2hlY2snLCdpbnRlZ3JpdHlfY2hlY2snLCdmb3JlaWduX2tleV9jaGVjaycpIHsKICAgICAgICB0aHJvdyAnQ29udHLDtGxlIGF0dGVuZHUgOiBxdWlja19jaGVjaywgaW50ZWdyaXR5X2NoZWNrIG91IGZvcmVpZ25fa2V5X2NoZWNrLicKICAgIH0KICAgICRtYXhpbXVtID0gMTAwCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5tYXhpbXVtKSB7CiAgICAgICAgaWYgKCgkY29ycHMubWF4aW11bSAtaXNub3QgW2ludF0gLWFuZCAkY29ycHMubWF4aW11bSAtaXNub3QgW2xvbmddKSAtb3IgJGNvcnBzLm1heGltdW0gLWx0IDEgLW9yCiAgICAgICAgICAgICRjb3Jwcy5tYXhpbXVtIC1ndCBbUHNTcWxpdGUuTWFpbnRlbmFuY2VdOjpNYXhpbXVtRXJyZXVycykgewogICAgICAgICAgICB0aHJvdyAiTm9tYnJlIG1heGltYWwgZOKAmWVycmV1cnMgYXR0ZW5kdSA6IGVudGllciBkZSAxIMOgIDEwIDAwMC4iCiAgICAgICAgfQogICAgICAgICRtYXhpbXVtID0gW2ludF0kY29ycHMubWF4aW11bQogICAgfQogICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwCiAgICAkcmVwLkNvbnRlbnRUeXBlID0gJ2FwcGxpY2F0aW9uL3gtbmRqc29uOyBjaGFyc2V0PXV0Zi04JwogICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICR0cnVlCiAgICBbUHNTcWxpdGUuTWFpbnRlbmFuY2VdOjpJbnRlZ3JpdGUoJGJhc2UuQ2hlbWluLCRjb250cm9sZSwkbWF4aW11bSwkdHJhdmFpbCwkcmVwLk91dHB1dFN0cmVhbSwkRXRhdC5BcnJldC5Ub2tlbikKfQoKIyBBTkFMWVpFLCBQUkFHTUEgb3B0aW1pemUsIFJFSU5ERVggOiB0b3V0ZSBsYSBiYXNlLCBvdSB1bmUgdGFibGUgb3UgdW4gaW5kZXggKEYtMDcwKS4KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvbWFpbnRlbmFuY2Uvc3RhdGlzdGlxdWVzJyB7CiAgICAkYmFzZSA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2UpKSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nOyByZXR1cm4gfQogICAgaWYgKCRiYXNlLkxlY3R1cmVTZXVsZSAtb3IgJEV0YXQuTGVjdHVyZVNldWxlKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICJCYXNlIG91dmVydGUgZW4gbGVjdHVyZSBzZXVsZSA6IHNldWxzIGxlcyBjb250csO0bGVzIGTigJlpbnTDqWdyaXTDqSBzb250IHBlcm1pcy4iCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICAkdHJhdmFpbCA9ICRjb3Jwcy50cmF2YWlsCiAgICBpZiAoJHRyYXZhaWwgLWlzbm90IFtzdHJpbmddIC1vciAkdHJhdmFpbCAtY25vdG1hdGNoICdeWzAtOWEtZl17MTYsNjR9JCcpIHsgdGhyb3cgIklkZW50aWZpYW50IGTigJlvcMOpcmF0aW9uIGludmFsaWRlLiIgfQogICAgJGFjdGlvbiA9ICRjb3Jwcy5hY3Rpb24KICAgIGlmICgkYWN0aW9uIC1pc25vdCBbc3RyaW5nXSAtb3IgJGFjdGlvbiAtY25vdGluICdhbmFseXplJywnb3B0aW1pemUnLCdyZWluZGV4JykgeyB0aHJvdyAnQWN0aW9uIGF0dGVuZHVlIDogYW5hbHl6ZSwgb3B0aW1pemUgb3UgcmVpbmRleC4nIH0KICAgICRub20gPSAkdHlwZSA9ICcnCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5ub20gLW9yICRudWxsIC1uZSAkY29ycHMudHlwZSkgewogICAgICAgIGlmICgkY29ycHMubm9tIC1pc25vdCBbc3RyaW5nXSAtb3IgISRjb3Jwcy5ub20gLW9yICRjb3Jwcy5ub20uQ29udGFpbnMoW3N0cmluZ11bY2hhcl0wKSkgeyB0aHJvdyAiTm9tIGTigJlvYmpldCBhdHRlbmR1LiIgfQogICAgICAgIGlmICgkY29ycHMudHlwZSAtaXNub3QgW3N0cmluZ10gLW9yICRjb3Jwcy50eXBlIC1jbm90aW4gJ3RhYmxlJywnaW5kZXgnKSB7IHRocm93ICJUeXBlIGTigJlvYmpldCBhdHRlbmR1IDogdGFibGUgb3UgaW5kZXguIiB9CiAgICAgICAgaWYgKCRhY3Rpb24gLWVxICdvcHRpbWl6ZScpIHsgdGhyb3cgJ1BSQUdNQSBvcHRpbWl6ZSBwb3J0ZSBzdXIgdG91dGUgbGEgYmFzZS4nIH0KICAgICAgICAkbm9tID0gJGNvcnBzLm5vbQogICAgICAgICR0eXBlID0gJGNvcnBzLnR5cGUKICAgIH0KICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgW1BzU3FsaXRlLk1haW50ZW5hbmNlXTo6U3RhdGlzdGlxdWVzKCRiYXNlLkNoZW1pbiwkYWN0aW9uLCR0eXBlLCRub20sJHRyYXZhaWwsJHJlcC5PdXRwdXRTdHJlYW0sJEV0YXQuQXJyZXQuVG9rZW4pCn0KCiMgVkFDVVVNIDogYWNjb3JkIGV4cGxpY2l0ZSBleGlnw6kgOyByZWZ1c8OpIHNpIHVuZSB0cmFuc2FjdGlvbiBlc3Qgb3V2ZXJ0ZSBzdXIgbGEgYmFzZSBkYW5zIGxhIHBhZ2UuClJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAnL2FwaS9tb2R1bGVzL21haW50ZW5hbmNlL3ZhY3V1bScgewogICAgJGJhc2UgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRiYXNlKSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgIGlmICgkYmFzZS5MZWN0dXJlU2V1bGUgLW9yICRFdGF0LkxlY3R1cmVTZXVsZSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAiQmFzZSBvdXZlcnRlIGVuIGxlY3R1cmUgc2V1bGUgOiBzZXVscyBsZXMgY29udHLDtGxlcyBk4oCZaW50w6lncml0w6kgc29udCBwZXJtaXMuIgogICAgICAgIHJldHVybgogICAgfQogICAgJHRyYXZhaWwgPSAkY29ycHMudHJhdmFpbAogICAgaWYgKCR0cmF2YWlsIC1pc25vdCBbc3RyaW5nXSAtb3IgJHRyYXZhaWwgLWNub3RtYXRjaCAnXlswLTlhLWZdezE2LDY0fSQnKSB7IHRocm93ICJJZGVudGlmaWFudCBk4oCZb3DDqXJhdGlvbiBpbnZhbGlkZS4iIH0KICAgIGlmICgkY29ycHMuYWNjb3JkIC1pc25vdCBbYm9vbF0gLW9yICEkY29ycHMuYWNjb3JkKSB7IHRocm93ICJMZSBWQUNVVU0gZGVtYW5kZSBs4oCZYWNjb3JkIGV4cGxpY2l0ZSBkZSBs4oCZdXRpbGlzYXRldXIgKGFjY29yZDp0cnVlKS4iIH0KICAgICRhdXRvVmFjdXVtID0gJycKICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmF1dG9WYWN1dW0pIHsKICAgICAgICBpZiAoJGNvcnBzLmF1dG9WYWN1dW0gLWlzbm90IFtzdHJpbmddIC1vciAkY29ycHMuYXV0b1ZhY3V1bSAtY25vdGluICdub25lJywnZnVsbCcsJ2luY3JlbWVudGFsJykgewogICAgICAgICAgICB0aHJvdyAnYXV0b192YWN1dW0gYXR0ZW5kdSA6IG5vbmUsIGZ1bGwgb3UgaW5jcmVtZW50YWwuJwogICAgICAgIH0KICAgICAgICAkYXV0b1ZhY3V1bSA9ICRjb3Jwcy5hdXRvVmFjdXVtCiAgICB9CiAgICAkbW90aWYgPSBbUHNTcWxpdGUuTWFpbnRlbmFuY2VdOjpNb3RpZlRyYW5zYWN0aW9uKCRFdGF0LlNlc3Npb25zLlZhbHVlcywkYmFzZS5DaGVtaW4pCiAgICBpZiAoJG1vdGlmKSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwOSAkbW90aWY7IHJldHVybiB9CiAgICAkcmVwLlN0YXR1c0NvZGUgPSAyMDAKICAgICRyZXAuQ29udGVudFR5cGUgPSAnYXBwbGljYXRpb24veC1uZGpzb247IGNoYXJzZXQ9dXRmLTgnCiAgICAkcmVwLlNlbmRDaHVua2VkID0gJHRydWUKICAgIFtQc1NxbGl0ZS5NYWludGVuYW5jZV06OlZhY3V1bSgkYmFzZS5DaGVtaW4sJGF1dG9WYWN1dW0sJHRyYXZhaWwsJHJlcC5PdXRwdXRTdHJlYW0sJEV0YXQuQXJyZXQuVG9rZW4pCn0KCiMgVkFDVVVNIElOVE8gOiBtw6ptZXMgY29udHLDtGxlcyBkZSBkZXN0aW5hdGlvbiBxdWUgbGEgc2F1dmVnYXJkZSA7IHJlbXBsYWNlbWVudCBhcHLDqHMgY29uZmlybWF0aW9uLgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9tYWludGVuYW5jZS92YWN1dW0taW50bycgewogICAgJGJhc2UgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRiYXNlKSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgIGlmICgkYmFzZS5MZWN0dXJlU2V1bGUgLW9yICRFdGF0LkxlY3R1cmVTZXVsZSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAiQmFzZSBvdXZlcnRlIGVuIGxlY3R1cmUgc2V1bGUgOiBzZXVscyBsZXMgY29udHLDtGxlcyBk4oCZaW50w6lncml0w6kgc29udCBwZXJtaXMuIgogICAgICAgIHJldHVybgogICAgfQogICAgJHRyYXZhaWwgPSAkY29ycHMudHJhdmFpbAogICAgaWYgKCR0cmF2YWlsIC1pc25vdCBbc3RyaW5nXSAtb3IgJHRyYXZhaWwgLWNub3RtYXRjaCAnXlswLTlhLWZdezE2LDY0fSQnKSB7IHRocm93ICJJZGVudGlmaWFudCBk4oCZb3DDqXJhdGlvbiBpbnZhbGlkZS4iIH0KICAgICRtb3RpZiA9IFtQc1NxbGl0ZS5NYWludGVuYW5jZV06Ok1vdGlmVmFjdXVtSW50bygpCiAgICBpZiAoJG1vdGlmKSB7IHRocm93ICRtb3RpZiB9CiAgICBpZiAoJGNvcnBzLmNoZW1pbiAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0NoZW1pbiBkZSBkZXN0aW5hdGlvbiBhdHRlbmR1LicgfQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMucmVtcGxhY2VyIC1hbmQgJGNvcnBzLnJlbXBsYWNlciAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdCb29sw6llbiBhdHRlbmR1IHBvdXIgcmVtcGxhY2VyLicgfQogICAgJGRlc3RpbmF0aW9uID0gR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4KICAgICRleHRlbnNpb24gPSBbSU8uUGF0aF06OkdldEV4dGVuc2lvbigkZGVzdGluYXRpb24pLlRvTG93ZXJJbnZhcmlhbnQoKQogICAgaWYgKCRleHRlbnNpb24gLW5vdGluICcuc3FsaXRlJywnLnNxbGl0ZTMnLCcuZGInLCcuZGIzJywnLmJhaycpIHsgdGhyb3cgJ0V4dGVuc2lvbiBhdHRlbmR1ZSA6IC5zcWxpdGUsIC5zcWxpdGUzLCAuZGIsIC5kYjMgb3UgLmJhay4nIH0KICAgICRzb3VyY2UgPSAkYmFzZS5DaGVtaW4KICAgIGZvcmVhY2ggKCRhbm5leGUgaW4gJycsJy13YWwnLCctc2htJywnLWpvdXJuYWwnKSB7CiAgICAgICAgaWYgKFtzdHJpbmddOjpFcXVhbHMoJGRlc3RpbmF0aW9uLCRzb3VyY2UrJGFubmV4ZSxbU3RyaW5nQ29tcGFyaXNvbl06Ok9yZGluYWxJZ25vcmVDYXNlKSkgewogICAgICAgICAgICB0aHJvdyAiTGEgZGVzdGluYXRpb24gbmUgcGV1dCDDqnRyZSBuaSBsYSBiYXNlIGVsbGUtbcOqbWUgbmkgbOKAmXVuIGRlIHNlcyBmaWNoaWVycyBhbm5leGVzLiIKICAgICAgICB9CiAgICB9CiAgICAkZG9zc2llciA9IFtJTy5QYXRoXTo6R2V0RGlyZWN0b3J5TmFtZSgkZGVzdGluYXRpb24pCiAgICBpZiAoIVtJTy5EaXJlY3RvcnldOjpFeGlzdHMoJGRvc3NpZXIpKSB7IHRocm93ICJEb3NzaWVyIGludHJvdXZhYmxlIDogJGRvc3NpZXIiIH0KICAgIGlmIChbSU8uRGlyZWN0b3J5XTo6RXhpc3RzKCRkZXN0aW5hdGlvbikpIHsgdGhyb3cgJ0xhIGRlc3RpbmF0aW9uIGTDqXNpZ25lIHVuIGRvc3NpZXIuJyB9CiAgICBpZiAoW0lPLkZpbGVdOjpFeGlzdHMoJGRlc3RpbmF0aW9uKSAtYW5kICEkY29ycHMucmVtcGxhY2VyKSB7CiAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtjb25maXJtZXI9JHRydWU7IGNoZW1pbj0kZGVzdGluYXRpb259KSkKICAgICAgICByZXR1cm4KICAgIH0KICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgW1BzU3FsaXRlLk1haW50ZW5hbmNlXTo6VmFjdXVtSW50bygkc291cmNlLCRkZXN0aW5hdGlvbixbYm9vbF0kY29ycHMucmVtcGxhY2VyLCR0cmF2YWlsLCRyZXAuT3V0cHV0U3RyZWFtLCRFdGF0LkFycmV0LlRva2VuKQp9CgojIFBSQUdNQSBpbmNyZW1lbnRhbF92YWN1dW0oTikgOiBzZXVsZW1lbnQgc2kgYXV0b192YWN1dW0gdmF1dCBJTkNSRU1FTlRBTCA7IDAgbGliw6hyZSB0b3V0ZXMgbGVzIHBhZ2VzIGxpYnJlcy4KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvbWFpbnRlbmFuY2UvdmFjdXVtLWluY3JlbWVudGFsJyB7CiAgICAkYmFzZSA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2UpKSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nOyByZXR1cm4gfQogICAgaWYgKCRiYXNlLkxlY3R1cmVTZXVsZSAtb3IgJEV0YXQuTGVjdHVyZVNldWxlKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICJCYXNlIG91dmVydGUgZW4gbGVjdHVyZSBzZXVsZSA6IHNldWxzIGxlcyBjb250csO0bGVzIGTigJlpbnTDqWdyaXTDqSBzb250IHBlcm1pcy4iCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICAkdHJhdmFpbCA9ICRjb3Jwcy50cmF2YWlsCiAgICBpZiAoJHRyYXZhaWwgLWlzbm90IFtzdHJpbmddIC1vciAkdHJhdmFpbCAtY25vdG1hdGNoICdeWzAtOWEtZl17MTYsNjR9JCcpIHsgdGhyb3cgIklkZW50aWZpYW50IGTigJlvcMOpcmF0aW9uIGludmFsaWRlLiIgfQogICAgJHBhZ2VzID0gMEwKICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnBhZ2VzKSB7CiAgICAgICAgaWYgKCgkY29ycHMucGFnZXMgLWlzbm90IFtpbnRdIC1hbmQgJGNvcnBzLnBhZ2VzIC1pc25vdCBbbG9uZ10pIC1vciAkY29ycHMucGFnZXMgLWx0IDAgLW9yICRjb3Jwcy5wYWdlcyAtZ3QgW2ludF06Ok1heFZhbHVlKSB7CiAgICAgICAgICAgIHRocm93ICdOb21icmUgZGUgcGFnZXMgYXR0ZW5kdSA6IGVudGllciBwb3NpdGlmIG91IG51bCAoMCBsaWLDqHJlIHRvdXRlcyBsZXMgcGFnZXMgbGlicmVzKS4nCiAgICAgICAgfQogICAgICAgICRwYWdlcyA9IFtsb25nXSRjb3Jwcy5wYWdlcwogICAgfQogICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwCiAgICAkcmVwLkNvbnRlbnRUeXBlID0gJ2FwcGxpY2F0aW9uL3gtbmRqc29uOyBjaGFyc2V0PXV0Zi04JwogICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICR0cnVlCiAgICBbUHNTcWxpdGUuTWFpbnRlbmFuY2VdOjpWYWN1dW1JbmNyZW1lbnRhbCgkYmFzZS5DaGVtaW4sJHBhZ2VzLCR0cmF2YWlsLCRyZXAuT3V0cHV0U3RyZWFtLCRFdGF0LkFycmV0LlRva2VuKQp9CgojIFBSQUdNQSB3YWxfY2hlY2twb2ludChQQVNTSVZFIHwgRlVMTCB8IFJFU1RBUlQgfCBUUlVOQ0FURSkgc3VyIHVuZSBiYXNlIGVuIFdBTC4KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvbWFpbnRlbmFuY2UvY2hlY2twb2ludCcgewogICAgJGJhc2UgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRiYXNlKSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgIGlmICgkYmFzZS5MZWN0dXJlU2V1bGUgLW9yICRFdGF0LkxlY3R1cmVTZXVsZSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAiQmFzZSBvdXZlcnRlIGVuIGxlY3R1cmUgc2V1bGUgOiBzZXVscyBsZXMgY29udHLDtGxlcyBk4oCZaW50w6lncml0w6kgc29udCBwZXJtaXMuIgogICAgICAgIHJldHVybgogICAgfQogICAgJHRyYXZhaWwgPSAkY29ycHMudHJhdmFpbAogICAgaWYgKCR0cmF2YWlsIC1pc25vdCBbc3RyaW5nXSAtb3IgJHRyYXZhaWwgLWNub3RtYXRjaCAnXlswLTlhLWZdezE2LDY0fSQnKSB7IHRocm93ICJJZGVudGlmaWFudCBk4oCZb3DDqXJhdGlvbiBpbnZhbGlkZS4iIH0KICAgICRtb2RlID0gJGNvcnBzLm1vZGUKICAgIGlmICgkbW9kZSAtaXNub3QgW3N0cmluZ10gLW9yICRtb2RlIC1jbm90aW4gJ1BBU1NJVkUnLCdGVUxMJywnUkVTVEFSVCcsJ1RSVU5DQVRFJykgeyB0aHJvdyAnTW9kZSBhdHRlbmR1IDogUEFTU0lWRSwgRlVMTCwgUkVTVEFSVCBvdSBUUlVOQ0FURS4nIH0KICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgW1BzU3FsaXRlLk1haW50ZW5hbmNlXTo6Q2hlY2twb2ludCgkYmFzZS5DaGVtaW4sJG1vZGUsJHRyYXZhaWwsJHJlcC5PdXRwdXRTdHJlYW0sJEV0YXQuQXJyZXQuVG9rZW4pCn0KClJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAnL2FwaS9tb2R1bGVzL21haW50ZW5hbmNlL2ludGVycm9tcHJlJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9W1BzU3FsaXRlLk1haW50ZW5hbmNlXTo6SW50ZXJyb21wcmUoW3N0cmluZ10kY29ycHMudHJhdmFpbCl9KSkKfQo="))
$modulesServeur["proprietes"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvcHJvcHJpZXRlcy9vYmpldCcgewogICAgJGJhc2VQcm9wcmlldGVzID0gJG51bGwKICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kYmFzZVByb3ByaWV0ZXMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdCYXNlIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAndHlwZScsJ25vbScpIHsKICAgICAgICBpZiAoJGNvcnBzLiRjaGFtcCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgIkNoYcOubmUgYXR0ZW5kdWUgcG91ciAkY2hhbXAuIiB9CiAgICB9CiAgICAjIExlY3R1cmVzIGNvdXJ0ZXMgc3VyIGxhIGNvbm5leGlvbiBkZSBsYSBiYXNlLCBwYXIgc2EgZmlsZSBkZSB0cmF2YXV4LgogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGJhc2VQcm9wcmlldGVzLlByb3ByaWV0ZXNPYmpldCgkY29ycHMudHlwZSwkY29ycHMubm9tKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9wcm9wcmlldGVzL2Jhc2UnIHsKICAgICRiYXNlUHJvcHJpZXRlcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2VQcm9wcmlldGVzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAkYmFzZVByb3ByaWV0ZXMuUHJvcHJpZXRlc0Jhc2UoKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9wcm9wcmlldGVzL21lc3VyZXInIHsKICAgICRiYXNlUHJvcHJpZXRlcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2VQcm9wcmlldGVzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBmb3JlYWNoICgkY2hhbXAgaW4gJ3R5cGUnLCdub20nLCdtZXN1cmUnKSB7CiAgICAgICAgaWYgKCRjb3Jwcy4kY2hhbXAgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgfQogICAgaWYgKCRjb3Jwcy5tZXN1cmUgLWNub3RpbiAnbGlnbmVzJywndGFpbGxlJykgeyB0aHJvdyAnTWVzdXJlIGF0dGVuZHVlIDogbGlnbmVzIG91IHRhaWxsZS4nIH0KICAgICR0cmF2YWlsID0gJGNvcnBzLnRyYXZhaWwKICAgIGlmICgkdHJhdmFpbCAtaXNub3QgW3N0cmluZ10gLW9yICR0cmF2YWlsIC1jbm90bWF0Y2ggJ15bMC05YS1mXXsxNiw2NH0kJykgeyB0aHJvdyAnSWRlbnRpZmlhbnQgZGUgbWVzdXJlIGludmFsaWRlLicgfQogICAgIyBDb25uZXhpb24gZW5mYW50IG91dmVydGUgcG91ciBsYSBtZXN1cmUgOiBsJ2V4cGxvcmF0ZXVyIHJlc3RlIGRpc3BvbmlibGUgcGVuZGFudCBsZSBjb21wdGFnZS4KICAgIFNlbmQtUHNTcWxpdGUgMjAwICRiYXNlUHJvcHJpZXRlcy5NZXN1cmVyUHJvcHJpZXRlKCRjb3Jwcy5tZXN1cmUsJGNvcnBzLnR5cGUsJGNvcnBzLm5vbSwkdHJhdmFpbCkKfQoKUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvcHJvcHJpZXRlcy9pbnRlcnJvbXByZScgewogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtpbnRlcnJvbXB1PVtQc1NxbGl0ZS5Qcm9wcmlldGVzXTo6SW50ZXJyb21wcmUoW3N0cmluZ10kY29ycHMudHJhdmFpbCl9KSkKfQo="))
$modulesServeur["recherche"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvcmVjaGVyY2hlJyB7CiAgICAjIExlY3R1cmUgc2V1bGUgc3RyaWN0ZSA6IGxhIHJvdXRlIG5lIGxpdCBxdWUgc3FsaXRlX21hc3RlciBldCBsZXMgY29sb25uZXMsIGV0IHJlc3RlIHBlcm1pc2UgYXZlYyAtTGVjdHVyZVNldWxlLgogICAgJGJhc2VSZWNoZXJjaGUgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRiYXNlUmVjaGVyY2hlKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJGNvcnBzLnRleHRlIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgw6AgcmVjaGVyY2hlciBhdHRlbmR1LicgfQogICAgZm9yZWFjaCAoJGNoYW1wIGluICdjYXNzZScsJ2FjY2VudHMnLCdtb3RFbnRpZXInLCdleHByZXNzaW9uJykgewogICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLiRjaGFtcCAtYW5kICRjb3Jwcy4kY2hhbXAgLWlzbm90IFtib29sXSkgeyB0aHJvdyAiQm9vbMOpZW4gYXR0ZW5kdSBwb3VyICRjaGFtcC4iIH0KICAgIH0KICAgICRsaXN0ZXMgPSBAe30KICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAndHlwZXMnLCdsaWV1eCcpIHsKICAgICAgICAkdmFsZXVyID0gJGNvcnBzLiRjaGFtcAogICAgICAgIGlmICgkbnVsbCAtZXEgJHZhbGV1cikgeyAkbGlzdGVzWyRjaGFtcF0gPSAkbnVsbDsgY29udGludWUgfQogICAgICAgIGlmICgkdmFsZXVyIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICJUYWJsZWF1IGF0dGVuZHUgcG91ciAkY2hhbXAuIiB9CiAgICAgICAgZm9yZWFjaCAoJGVsZW1lbnQgaW4gJHZhbGV1cikgewogICAgICAgICAgICBpZiAoJGVsZW1lbnQgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lcyBhdHRlbmR1ZXMgZGFucyAkY2hhbXAuIiB9CiAgICAgICAgfQogICAgICAgICRsaXN0ZXNbJGNoYW1wXSA9IFtzdHJpbmdbXV0kdmFsZXVyCiAgICB9CiAgICAkanNvbiA9ICRiYXNlUmVjaGVyY2hlLlJlY2hlcmNoZXJTY2hlbWEoJGNvcnBzLnRleHRlLFtib29sXSRjb3Jwcy5jYXNzZSxbYm9vbF0kY29ycHMuYWNjZW50cywKICAgICAgICBbYm9vbF0kY29ycHMubW90RW50aWVyLFtib29sXSRjb3Jwcy5leHByZXNzaW9uLCRsaXN0ZXMudHlwZXMsJGxpc3Rlcy5saWV1eCkKICAgIFNlbmQtUHNTcWxpdGUgMjAwICRqc29uCn0K"))
$modulesServeur["reconstruction"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAncGxhbicsJ2V4ZWN1dGVyJywnaW50ZXJyb21wcmUnKSB7CiAgICBSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgIi9hcGkvbW9kdWxlcy9yZWNvbnN0cnVjdGlvbi8kb3BlcmF0aW9uIiB7CiAgICAgICAgJGFjdGlvblJlY29uc3RydWN0aW9uID0gJHIuVXJsLkFic29sdXRlUGF0aC5TcGxpdCgnLycpWy0xXQogICAgICAgIGlmICgkYWN0aW9uUmVjb25zdHJ1Y3Rpb24gLWVxICdpbnRlcnJvbXByZScpIHsKICAgICAgICAgICAgaWYgKCRjb3Jwcy50cmF2YWlsIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnSWRlbnRpZmlhbnQgZGUgdHJhdmFpbCBhdHRlbmR1LicgfQogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9W1BzU3FsaXRlLlJlY29uc3RydWN0aW9uVGFibGVdOjpJbnRlcnJvbXByZSgkY29ycHMudHJhdmFpbCl9KSkKICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgfQogICAgICAgICRzZXNzaW9uUmVjb25zdHJ1Y3Rpb24gPSAkbnVsbAogICAgICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kc2Vzc2lvblJlY29uc3RydWN0aW9uKSkgewogICAgICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJwogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgJGFwcGxpcXVlciA9ICRhY3Rpb25SZWNvbnN0cnVjdGlvbiAtZXEgJ2V4ZWN1dGVyJwogICAgICAgIGlmICgkYXBwbGlxdWVyIC1hbmQgKCRFdGF0LkxlY3R1cmVTZXVsZSAtb3IgJHNlc3Npb25SZWNvbnN0cnVjdGlvbi5MZWN0dXJlU2V1bGUpKSB7CiAgICAgICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAnQmFzZSBlbiBsZWN0dXJlIHNldWxlLicKICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgfQogICAgICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAndGFibGUnLCdjb3JwcycpIHsKICAgICAgICAgICAgaWYgKCRjb3Jwcy4kY2hhbXAgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgICAgIH0KICAgICAgICBmb3JlYWNoICgkY2hhbXAgaW4gJ3NjaGVtYScsJ25vdXZlYXVOb20nLCd0cmF2YWlsJykgewogICAgICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy4kY2hhbXAgLWFuZCAkY29ycHMuJGNoYW1wIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAiQ2hhw65uZSBhdHRlbmR1ZSBwb3VyICRjaGFtcC4iIH0KICAgICAgICB9CiAgICAgICAgZm9yZWFjaCAoJGNoYW1wIGluICdjb25maXJtZScsJ3NhbnNDb3BpZScpIHsKICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuJGNoYW1wIC1hbmQgJGNvcnBzLiRjaGFtcCAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICJCb29sw6llbiBhdHRlbmR1IHBvdXIgJGNoYW1wLiIgfQogICAgICAgIH0KICAgICAgICAkZGVtYW5kZSA9IFtQc1NxbGl0ZS5SZWNvbnN0cnVjdGlvblRhYmxlXTo6bmV3KCkKICAgICAgICAkZGVtYW5kZS5UYWJsZSA9ICRjb3Jwcy50YWJsZQogICAgICAgICRkZW1hbmRlLkNvcnBzID0gJGNvcnBzLmNvcnBzCiAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuc2NoZW1hKSB7ICRkZW1hbmRlLlNjaGVtYSA9ICRjb3Jwcy5zY2hlbWEgfQogICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLm5vdXZlYXVOb20pIHsgJGRlbWFuZGUuTm91dmVhdU5vbSA9ICRjb3Jwcy5ub3V2ZWF1Tm9tIH0KICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy50cmF2YWlsKSB7ICRkZW1hbmRlLlRyYXZhaWwgPSAkY29ycHMudHJhdmFpbCB9CiAgICAgICAgJGRlbWFuZGUuQ29uZmlybWUgPSBbYm9vbF0kY29ycHMuY29uZmlybWUKICAgICAgICAkZGVtYW5kZS5TYW5zQ29waWUgPSBbYm9vbF0kY29ycHMuc2Fuc0NvcGllCiAgICAgICAgaWYgKCRjb3Jwcy5jb2xvbm5lcyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSBjb2xvbm5lcyBhdHRlbmR1LicgfQogICAgICAgIGZvcmVhY2ggKCRjb2xvbm5lIGluICRjb3Jwcy5jb2xvbm5lcykgewogICAgICAgICAgICBpZiAoJGNvbG9ubmUgLWlzbm90IFtQU0N1c3RvbU9iamVjdF0gLW9yICRjb2xvbm5lLmNpYmxlIC1pc25vdCBbc3RyaW5nXSAtb3IKICAgICAgICAgICAgICAgICEkY29sb25uZS5QU09iamVjdC5Qcm9wZXJ0aWVzWydzb3VyY2UnXSkgeyB0aHJvdyAnQ2hhcXVlIGNvbG9ubmUgYXR0ZW5kIHVuZSBjaWJsZSBldCB1bmUgc291cmNlLicgfQogICAgICAgICAgICBpZiAoJG51bGwgLWVxICRjb2xvbm5lLnNvdXJjZSkgeyAkZGVtYW5kZS5Bam91dGVyKCRjb2xvbm5lLmNpYmxlLFtOdWxsU3RyaW5nXTo6VmFsdWUpIH0KICAgICAgICAgICAgZWxzZWlmICgkY29sb25uZS5zb3VyY2UgLWlzIFtzdHJpbmddKSB7ICRkZW1hbmRlLkFqb3V0ZXIoJGNvbG9ubmUuY2libGUsJGNvbG9ubmUuc291cmNlKSB9CiAgICAgICAgICAgIGVsc2UgeyB0aHJvdyAnTm9tIGRlIGNvbG9ubmUgc291cmNlIG91IG51bGwgYXR0ZW5kdS4nIH0KICAgICAgICB9CiAgICAgICAgJHJlc3VsdGF0ID0gJHNlc3Npb25SZWNvbnN0cnVjdGlvbi5MYW5jZXJSZWNvbnN0cnVjdGlvbigkZGVtYW5kZSwkYXBwbGlxdWVyKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICBTZW5kLVBzU3FsaXRlICRkZW1hbmRlLlN0YXR1dCAkcmVzdWx0YXQKICAgIH0KfQo="))
$modulesServeur["requete"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAnb3V2cmlyJywnZXhlY3V0ZXInLCdldGF0JywnaW50ZXJyb21wcmUnLCdmZXJtZXInLCdsaXJlLWZpY2hpZXInLCdlbnJlZ2lzdHJlcicsJ3Z1ZScsJ29iamV0JywncGxhbicsJ3N1aXRlJywnZmVybWVyLWN1cnNldXInKSB7CiAgICBSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgIi9hcGkvbW9kdWxlcy9yZXF1ZXRlLyRvcGVyYXRpb24iIHsKICAgICAgICAkYmFzZVJlcXVldGUgPSAkbnVsbAogICAgICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kYmFzZVJlcXVldGUpKSB7CiAgICAgICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nCiAgICAgICAgICAgIHJldHVybgogICAgICAgIH0KICAgICAgICAkYWN0aW9uUmVxdWV0ZSA9ICRyLlVybC5BYnNvbHV0ZVBhdGguU3BsaXQoJy8nKVstMV0KICAgICAgICBpZiAoJGFjdGlvblJlcXVldGUgLWVxICdvdXZyaXInKSB7CiAgICAgICAgICAgICRvbmdsZXQgPSAkYmFzZVJlcXVldGUuT3V2cmlyUmVxdWV0ZSgpCiAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKCRvbmdsZXQuSW5mbygpKSkKICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgfQogICAgICAgIGlmICgkYWN0aW9uUmVxdWV0ZSAtZXEgJ29iamV0JykgewogICAgICAgICAgICBmb3JlYWNoICgkY2hhbXAgaW4gJ3R5cGUnLCdub20nLCdhY3Rpb24nKSB7CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLiRjaGFtcCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgIkNoYcOubmUgYXR0ZW5kdWUgcG91ciAkY2hhbXAuIiB9CiAgICAgICAgICAgIH0KICAgICAgICAgICAgZm9yZWFjaCAoJGNoYW1wIGluICdhcmd1bWVudCcsJ2FjY29yZCcpIHsKICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLiRjaGFtcCAtYW5kICRjb3Jwcy4kY2hhbXAgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgICAgICAgICB9CiAgICAgICAgICAgIGlmICgkYmFzZVJlcXVldGUuTGVjdHVyZVNldWxlIC1hbmQgJGNvcnBzLmFjdGlvbiAtY25vdGluICdzY3JpcHQnLCdkZWZpbml0aW9uJywndGVzdGVyJykgewogICAgICAgICAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICdCYXNlIGVuIGxlY3R1cmUgc2V1bGUuJwogICAgICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgICAgIH0KICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGJhc2VSZXF1ZXRlLk9iamV0UmVxdWV0ZSgkY29ycHMuYWN0aW9uLCRjb3Jwcy50eXBlLCRjb3Jwcy5ub20sJGNvcnBzLmFyZ3VtZW50LCRjb3Jwcy5hY2NvcmQpCiAgICAgICAgICAgIHJldHVybgogICAgICAgIH0KICAgICAgICBpZiAoJGFjdGlvblJlcXVldGUgLWVxICd2dWUnKSB7CiAgICAgICAgICAgIGlmICgkYmFzZVJlcXVldGUuTGVjdHVyZVNldWxlKSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAnQmFzZSBlbiBsZWN0dXJlIHNldWxlLic7IHJldHVybiB9CiAgICAgICAgICAgIGlmICgkY29ycHMubm9tIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnTm9tIGRlIHZ1ZSBhdHRlbmR1LicgfQogICAgICAgICAgICAkdmVyc2lvbiA9ICRjb3Jwcy52ZXJzaW9uCiAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJHZlcnNpb24gLWFuZCAkdmVyc2lvbiAtaXNub3QgW2xvbmddIC1hbmQgJHZlcnNpb24gLWlzbm90IFtpbnRdKSB7IHRocm93ICdWZXJzaW9uIGludmFsaWRlLicgfQogICAgICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5hbmNpZW4pIHsKICAgICAgICAgICAgICAgIGlmICgkY29ycHMuYW5jaWVuIC1pc25vdCBbc3RyaW5nXSAtb3IgISRjb3Jwcy5hbmNpZW4pIHsgdGhyb3cgJ05vbSBkZSB2dWUgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICRiYXNlUmVxdWV0ZS5Nb2RpZmllclZ1ZSgkY29ycHMubm9tLCRjb3Jwcy5hbmNpZW4sJycsJHZlcnNpb24pCiAgICAgICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGJhc2VSZXF1ZXRlLk1vZGlmaWVyVnVlKCRjb3Jwcy5ub20sW051bGxTdHJpbmddOjpWYWx1ZSwkY29ycHMuc3FsLCR2ZXJzaW9uKQogICAgICAgICAgICB9CiAgICAgICAgICAgIHJldHVybgogICAgICAgIH0KICAgICAgICAkb25nbGV0ID0gJGJhc2VSZXF1ZXRlLlRyb3V2ZXJSZXF1ZXRlKFtzdHJpbmddJGNvcnBzLm9uZ2xldCkKICAgICAgICBpZiAoISRvbmdsZXQpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdPbmdsZXQgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgICAgICBzd2l0Y2ggKCRhY3Rpb25SZXF1ZXRlKSB7CiAgICAgICAgICAgICdsaXJlLWZpY2hpZXInIHsKICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuUmVxdWV0ZUZpY2hpZXJzXTo6TGlyZSgoR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4pKSkKICAgICAgICAgICAgfQogICAgICAgICAgICAnZW5yZWdpc3RyZXInIHsKICAgICAgICAgICAgICAgIGlmICgkY29ycHMudGV4dGUgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBhdHRlbmR1LicgfQogICAgICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMucmVtcGxhY2VyIC1hbmQgJGNvcnBzLnJlbXBsYWNlciAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdDb25maXJtYXRpb24gaW52YWxpZGUuJyB9CiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLlJlcXVldGVGaWNoaWVyc106OkVjcmlyZSgoR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4pLCRjb3Jwcy50ZXh0ZSxbYm9vbF0kY29ycHMucmVtcGxhY2VyKSkKICAgICAgICAgICAgfQogICAgICAgICAgICAnZmVybWVyJyB7CiAgICAgICAgICAgICAgICAkYmFzZVJlcXVldGUuRmVybWVyUmVxdWV0ZSgkb25nbGV0LklkKQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJ3t9JwogICAgICAgICAgICB9CiAgICAgICAgICAgICdpbnRlcnJvbXByZScgeyBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9JG9uZ2xldC5JbnRlcnJvbXByZSgpfSkpIH0KICAgICAgICAgICAgJ2V0YXQnIHsgU2VuZC1Qc1NxbGl0ZSAyMDAgJG9uZ2xldC5FdGF0UmVxdWV0ZSgpIH0KICAgICAgICAgICAgJ2Zlcm1lci1jdXJzZXVyJyB7IFNlbmQtUHNTcWxpdGUgMjAwICRvbmdsZXQuRmVybWVyQ3Vyc2V1cigpIH0KICAgICAgICAgICAgJ3N1aXRlJyB7CiAgICAgICAgICAgICAgICAjIEYtMTAxIDogbGlnbmVzIHN1aXZhbnRlcyBkdSBjdXJzZXVyIGdhcmTDqSwgZW4gZmx1eCBOREpTT04gY29tbWUgbOKAmWV4w6ljdXRpb24uCiAgICAgICAgICAgICAgICAkbm9tYnJlID0gJGNvcnBzLm5vbWJyZQogICAgICAgICAgICAgICAgaWYgKCRub21icmUgLWlzbm90IFtsb25nXSAtYW5kICRub21icmUgLWlzbm90IFtpbnRdKSB7IHRocm93ICdFbnRpZXIgYXR0ZW5kdSBwb3VyIG5vbWJyZS4nIH0KICAgICAgICAgICAgICAgIGlmICgkbm9tYnJlIC1sdCAxIC1vciAkbm9tYnJlIC1ndCAxMDAwMDApIHsgdGhyb3cgJ05vbWJyZSBkZSBsaWduZXMgaG9ycyBsaW1pdGVzICgxIMOgIDEwMCAwMDApLicgfQogICAgICAgICAgICAgICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwCiAgICAgICAgICAgICAgICAkcmVwLkNvbnRlbnRUeXBlID0gJ2FwcGxpY2F0aW9uL3gtbmRqc29uOyBjaGFyc2V0PXV0Zi04JwogICAgICAgICAgICAgICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICR0cnVlCiAgICAgICAgICAgICAgICB0cnkgeyAkb25nbGV0LkRpZmZ1c2VyU3VpdGUoW2ludF0kbm9tYnJlLCRyZXAuT3V0cHV0U3RyZWFtKSB9CiAgICAgICAgICAgICAgICBjYXRjaCB7ICRyZXAuU2VuZENodW5rZWQgPSAkZmFsc2U7IHRocm93IH0KICAgICAgICAgICAgfQogICAgICAgICAgICAncGxhbicgewogICAgICAgICAgICAgICAgIyBQbGFuIGVzdGltw6kgOiBFWFBMQUlOIFFVRVJZIFBMQU4gc3VyIGxhIGNvbm5leGlvbiBkZSBs4oCZb25nbGV0LCBzYW5zIGV4w6ljdXRpb24gbmkgaGlzdG9yaXF1ZS4KICAgICAgICAgICAgICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgU1FMIGF0dGVuZHUuJyB9CiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAkb25nbGV0LlBsYW5Fc3RpbWUoJGNvcnBzLnNxbCkKICAgICAgICAgICAgfQogICAgICAgICAgICAnZXhlY3V0ZXInIHsKICAgICAgICAgICAgICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgU1FMIGF0dGVuZHUuJyB9CiAgICAgICAgICAgICAgICBmb3JlYWNoICgkY2hhbXAgaW4gJ2RlYnV0JywnZmluJywncGxhZm9uZCcpIHsKICAgICAgICAgICAgICAgICAgICAkdiA9ICRjb3Jwcy4kY2hhbXAKICAgICAgICAgICAgICAgICAgICBpZiAoJG51bGwgLW5lICR2IC1hbmQgJHYgLWlzbm90IFtsb25nXSAtYW5kICR2IC1pc25vdCBbaW50XSkgeyB0aHJvdyAiRW50aWVyIGF0dGVuZHUgcG91ciAkY2hhbXAuIiB9CiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5jb3VyYW50ZSAtYW5kICRjb3Jwcy5jb3VyYW50ZSAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICJNb2RlIGTigJlleMOpY3V0aW9uIGludmFsaWRlLiIgfQogICAgICAgICAgICAgICAgJHBsYWZvbmQgPSBpZiAoJG51bGwgLWVxICRjb3Jwcy5wbGFmb25kKSB7IDEwMDAgfSBlbHNlIHsgW2ludF0kY29ycHMucGxhZm9uZCB9CiAgICAgICAgICAgICAgICAkZmluID0gaWYgKCRudWxsIC1lcSAkY29ycHMuZmluKSB7IFtpbnRdJGNvcnBzLmRlYnV0IH0gZWxzZSB7IFtpbnRdJGNvcnBzLmZpbiB9CiAgICAgICAgICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5mbHV4IC1hbmQgJGNvcnBzLmZsdXggLWlzbm90IFtib29sXSkgeyB0aHJvdyAnTW9kZSBkZSBsZWN0dXJlIGludmFsaWRlLicgfQogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy5mbHV4KSB7CiAgICAgICAgICAgICAgICAgICAgaWYgKCRudWxsIC1lcSAkY29ycHMucGxhZm9uZCkgeyAkcGxhZm9uZCA9IDAgfQogICAgICAgICAgICAgICAgICAgIGVsc2VpZiAoJHBsYWZvbmQgLWx0IDEgLW9yICRwbGFmb25kIC1ndCAxMDAwMDApIHsgdGhyb3cgJ1BsYWZvbmQgaG9ycyBsaW1pdGVzLicgfQogICAgICAgICAgICAgICAgICAgICRkZWJ1dCA9IFtpbnRdJGNvcnBzLmRlYnV0CiAgICAgICAgICAgICAgICAgICAgaWYgKCEkY29ycHMuY291cmFudGUpIHsKICAgICAgICAgICAgICAgICAgICAgICAgIyBFbiBmbHV4LCBsZSBjbGllbnQgZW52b2llIHVuaXF1ZW1lbnQgbGUgZnJhZ21lbnQgZXQgc2VzIGNvb3Jkb25uw6llcyBk4oCZb3JpZ2luZS4KICAgICAgICAgICAgICAgICAgICAgICAgaWYgKCRmaW4gLW5lICRkZWJ1dCAtYW5kICgkZGVidXQgLWx0IDAgLW9yICgkZmluLSRkZWJ1dCkgLW5lICRjb3Jwcy5zcWwuTGVuZ3RoKSkgeyB0aHJvdyAnU8OpbGVjdGlvbiBpbnZhbGlkZS4nIH0KICAgICAgICAgICAgICAgICAgICAgICAgJGRlYnV0ID0gJGZpbiA9IDAKICAgICAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICAgICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwCiAgICAgICAgICAgICAgICAgICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICAgICAgICAgICAgICAgICAkcmVwLlNlbmRDaHVua2VkID0gJHRydWUKICAgICAgICAgICAgICAgICAgICB0cnkgeyAkb25nbGV0LkRpZmZ1c2VyUmVxdWV0ZSgkY29ycHMuc3FsLCRkZWJ1dCwkZmluLFtib29sXSRjb3Jwcy5jb3VyYW50ZSwkcGxhZm9uZCwkcmVwLk91dHB1dFN0cmVhbSkgfQogICAgICAgICAgICAgICAgICAgIGNhdGNoIHsgJHJlcC5TZW5kQ2h1bmtlZCA9ICRmYWxzZTsgdGhyb3cgfQogICAgICAgICAgICAgICAgICAgIHJldHVybgogICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgJHRyYXZhaWwgPSAkb25nbGV0LkxhbmNlclJlcXVldGUoJGNvcnBzLnNxbCxbaW50XSRjb3Jwcy5kZWJ1dCwkZmluLFtib29sXSRjb3Jwcy5jb3VyYW50ZSwkcGxhZm9uZCkKICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICR0cmF2YWlsLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKQogICAgICAgICAgICB9CiAgICAgICAgfQogICAgfQp9Cg=="))
$modulesServeur["sauvegarde"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvc2F1dmVnYXJkZS9sYW5jZXInIHsKICAgICRiYXNlU2F1dmVnYXJkZSA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2VTYXV2ZWdhcmRlKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJGNvcnBzLmNoZW1pbiAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0NoZW1pbiBkZSBkZXN0aW5hdGlvbiBhdHRlbmR1LicgfQogICAgZm9yZWFjaCAoJGNoYW1wIGluICdjb21wcmVzc2VyJywndmVyaWZpZXInLCdyZW1wbGFjZXInKSB7CiAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuJGNoYW1wIC1hbmQgJGNvcnBzLiRjaGFtcCAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICJCb29sw6llbiBhdHRlbmR1IHBvdXIgJGNoYW1wLiIgfQogICAgfQogICAgJHRyYXZhaWwgPSAkY29ycHMudHJhdmFpbAogICAgaWYgKCR0cmF2YWlsIC1pc25vdCBbc3RyaW5nXSAtb3IgJHRyYXZhaWwgLWNub3RtYXRjaCAnXlswLTlhLWZdezE2LDY0fSQnKSB7IHRocm93ICdJZGVudGlmaWFudCBkZSBzYXV2ZWdhcmRlIGludmFsaWRlLicgfQogICAgJGRlc3RpbmF0aW9uID0gR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4KICAgICRjb21wcmVzc2VyID0gW2Jvb2xdJGNvcnBzLmNvbXByZXNzZXIKICAgICRleHRlbnNpb24gPSBbSU8uUGF0aF06OkdldEV4dGVuc2lvbigkZGVzdGluYXRpb24pLlRvTG93ZXJJbnZhcmlhbnQoKQogICAgaWYgKCRjb21wcmVzc2VyIC1hbmQgJGV4dGVuc2lvbiAtbmUgJy56aXAnKSB7IHRocm93ICJVbmUgc2F1dmVnYXJkZSBjb21wcmVzc8OpZSBwb3J0ZSBs4oCZZXh0ZW5zaW9uIC56aXAuIiB9CiAgICBpZiAoISRjb21wcmVzc2VyIC1hbmQgJGV4dGVuc2lvbiAtbm90aW4gJy5zcWxpdGUnLCcuc3FsaXRlMycsJy5kYicsJy5kYjMnLCcuYmFrJykgewogICAgICAgIHRocm93ICdFeHRlbnNpb24gYXR0ZW5kdWUgOiAuc3FsaXRlLCAuc3FsaXRlMywgLmRiLCAuZGIzIG91IC5iYWsuJwogICAgfQogICAgJHNvdXJjZSA9ICRiYXNlU2F1dmVnYXJkZS5DaGVtaW4KICAgIGZvcmVhY2ggKCRhbm5leGUgaW4gJycsJy13YWwnLCctc2htJywnLWpvdXJuYWwnKSB7CiAgICAgICAgaWYgKFtzdHJpbmddOjpFcXVhbHMoJGRlc3RpbmF0aW9uLCRzb3VyY2UrJGFubmV4ZSxbU3RyaW5nQ29tcGFyaXNvbl06Ok9yZGluYWxJZ25vcmVDYXNlKSkgewogICAgICAgICAgICB0aHJvdyAiTGEgZGVzdGluYXRpb24gbmUgcGV1dCDDqnRyZSBuaSBsYSBiYXNlIGVsbGUtbcOqbWUgbmkgbOKAmXVuIGRlIHNlcyBmaWNoaWVycyBhbm5leGVzLiIKICAgICAgICB9CiAgICB9CiAgICAkZG9zc2llclNhdXZlZ2FyZGUgPSBbSU8uUGF0aF06OkdldERpcmVjdG9yeU5hbWUoJGRlc3RpbmF0aW9uKQogICAgaWYgKCFbSU8uRGlyZWN0b3J5XTo6RXhpc3RzKCRkb3NzaWVyU2F1dmVnYXJkZSkpIHsgdGhyb3cgIkRvc3NpZXIgaW50cm91dmFibGUgOiAkZG9zc2llclNhdXZlZ2FyZGUiIH0KICAgIGlmIChbSU8uRGlyZWN0b3J5XTo6RXhpc3RzKCRkZXN0aW5hdGlvbikpIHsgdGhyb3cgJ0xhIGRlc3RpbmF0aW9uIGTDqXNpZ25lIHVuIGRvc3NpZXIuJyB9CiAgICBpZiAoW0lPLkZpbGVdOjpFeGlzdHMoJGRlc3RpbmF0aW9uKSAtYW5kICEkY29ycHMucmVtcGxhY2VyKSB7CiAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtjb25maXJtZXI9JHRydWU7IGNoZW1pbj0kZGVzdGluYXRpb259KSkKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAjIEZpY2hpZXJzIGRlIHRyYXZhaWwgY2FjaMOpcyBkYW5zIGxlIGRvc3NpZXIgZGUgZGVzdGluYXRpb24gOiBsZSByZW5vbW1hZ2UgZmluYWwgcmVzdGUgc3VyIGxlIHZvbHVtZS4KICAgICR0ZW1wb3JhaXJlID0gW0lPLlBhdGhdOjpDb21iaW5lKCRkb3NzaWVyU2F1dmVnYXJkZSwnLicrW0lPLlBhdGhdOjpHZXRGaWxlTmFtZSgkZGVzdGluYXRpb24pKycuJyskdHJhdmFpbCsnLnBhcnRpZWwnKQogICAgJGFyY2hpdmUgPSAkdGVtcG9yYWlyZSsnLnppcCcKICAgICRjaHJvbm9TYXV2ZWdhcmRlID0gW0RpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgJGZsdXggPSAkcmVwLk91dHB1dFN0cmVhbQogICAgdHJ5IHsKICAgICAgICAkYmlsYW4gPSBbUHNTcWxpdGUuU2F1dmVnYXJkZV06OkNvcGllcigkc291cmNlLCR0ZW1wb3JhaXJlLCR0cmF2YWlsLCRmbHV4LFtib29sXSRjb3Jwcy52ZXJpZmllcikKICAgICAgICAkcHJvZHVpdCA9ICR0ZW1wb3JhaXJlCiAgICAgICAgaWYgKCRjb21wcmVzc2VyKSB7CiAgICAgICAgICAgIFtQc1NxbGl0ZS5TYXV2ZWdhcmRlXTo6RWNyaXJlKCRmbHV4LEB7ZXRhcGU9J2NvbXByZXNzaW9uJ30pCiAgICAgICAgICAgIHRyeSB7IEFkZC1UeXBlIC1Bc3NlbWJseU5hbWUgU3lzdGVtLklPLkNvbXByZXNzaW9uLFN5c3RlbS5JTy5Db21wcmVzc2lvbi5GaWxlU3lzdGVtIH0KICAgICAgICAgICAgY2F0Y2ggeyBBZGQtVHlwZSAtQXNzZW1ibHlOYW1lIFN5c3RlbS5JTy5Db21wcmVzc2lvbixTeXN0ZW0uSU8uQ29tcHJlc3Npb24uWmlwRmlsZSB9CiAgICAgICAgICAgICRleHRlbnNpb25Tb3VyY2UgPSBbSU8uUGF0aF06OkdldEV4dGVuc2lvbigkc291cmNlKQogICAgICAgICAgICBpZiAoISRleHRlbnNpb25Tb3VyY2UpIHsgJGV4dGVuc2lvblNvdXJjZSA9ICcuc3FsaXRlJyB9CiAgICAgICAgICAgICRlbnRyZWUgPSBbSU8uUGF0aF06OkdldEZpbGVOYW1lV2l0aG91dEV4dGVuc2lvbigkZGVzdGluYXRpb24pKyRleHRlbnNpb25Tb3VyY2UKICAgICAgICAgICAgJHppcCA9IFtJTy5Db21wcmVzc2lvbi5aaXBGaWxlXTo6T3BlbigkYXJjaGl2ZSxbSU8uQ29tcHJlc3Npb24uWmlwQXJjaGl2ZU1vZGVdOjpDcmVhdGUpCiAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICAkbnVsbCA9IFtJTy5Db21wcmVzc2lvbi5aaXBGaWxlRXh0ZW5zaW9uc106OkNyZWF0ZUVudHJ5RnJvbUZpbGUoJHppcCwkdGVtcG9yYWlyZSwkZW50cmVlLFtJTy5Db21wcmVzc2lvbi5Db21wcmVzc2lvbkxldmVsXTo6T3B0aW1hbCkKICAgICAgICAgICAgfSBmaW5hbGx5IHsgJHppcC5EaXNwb3NlKCkgfQogICAgICAgICAgICAkcHJvZHVpdCA9ICRhcmNoaXZlCiAgICAgICAgfQogICAgICAgIGlmIChbSU8uRmlsZV06OkV4aXN0cygkZGVzdGluYXRpb24pKSB7CiAgICAgICAgICAgIGlmICghJGNvcnBzLnJlbXBsYWNlcikgeyB0aHJvdyAnTGUgZmljaGllciBkZSBkZXN0aW5hdGlvbiBlc3QgYXBwYXJ1IHBlbmRhbnQgbGEgc2F1dmVnYXJkZS4nIH0KICAgICAgICAgICAgW0lPLkZpbGVdOjpEZWxldGUoJGRlc3RpbmF0aW9uKQogICAgICAgIH0KICAgICAgICBbSU8uRmlsZV06Ok1vdmUoJHByb2R1aXQsJGRlc3RpbmF0aW9uKQogICAgICAgICRmaW4gPSBAewogICAgICAgICAgICBmaW49JHRydWU7IG1lc3NhZ2VzPUAoKTsgY2hlbWluPSRkZXN0aW5hdGlvbjsgb2N0ZXRzPShbSU8uRmlsZUluZm9dOjpuZXcoJGRlc3RpbmF0aW9uKSkuTGVuZ3RoCiAgICAgICAgICAgIHBhZ2VzPSRiaWxhbi5wYWdlczsgdGFpbGxlUGFnZT0kYmlsYW4udGFpbGxlUGFnZTsgY29tcHJlc3NlPSRjb21wcmVzc2VyOyBkdXJlZU1zPSRjaHJvbm9TYXV2ZWdhcmRlLkVsYXBzZWRNaWxsaXNlY29uZHMKICAgICAgICB9CiAgICAgICAgaWYgKCRiaWxhbi5Db250YWluc0tleSgndmVyaWZpY2F0aW9uJykpIHsgJGZpbi52ZXJpZmljYXRpb24gPSAkYmlsYW4udmVyaWZpY2F0aW9uIH0KICAgICAgICBbUHNTcWxpdGUuU2F1dmVnYXJkZV06OkVjcmlyZSgkZmx1eCwkZmluKQogICAgfSBjYXRjaCB7CiAgICAgICAgIyBMZSBwYXF1ZXQgZmluYWwgcG9ydGUgwqsgbWVzc2FnZXMgwrssIGNvbW1lIGxlIGJpbGFuIGTigJl1bmUgcmVxdcOqdGUgOiBsZSBjbGllbnQgbGUgcmVjb25uYcOudCBhaW5zaS4KICAgICAgICAkZSA9ICRfLkV4Y2VwdGlvbi5HZXRCYXNlRXhjZXB0aW9uKCkKICAgICAgICAkaW50ZXJyb21wdWUgPSAkZSAtaXMgW09wZXJhdGlvbkNhbmNlbGVkRXhjZXB0aW9uXQogICAgICAgIHRyeSB7IFtQc1NxbGl0ZS5TYXV2ZWdhcmRlXTo6RWNyaXJlKCRmbHV4LEB7bWVzc2FnZXM9QCgpOyBlcnJldXI9JGUuTWVzc2FnZTsgaW50ZXJyb21wdWU9JGludGVycm9tcHVlfSkgfSBjYXRjaCB7IH0KICAgIH0gZmluYWxseSB7CiAgICAgICAgW1BzU3FsaXRlLlNhdXZlZ2FyZGVdOjpOZXR0b3llcigkdGVtcG9yYWlyZSkKICAgICAgICBbUHNTcWxpdGUuU2F1dmVnYXJkZV06Ok5ldHRveWVyKCRhcmNoaXZlKQogICAgfQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9zYXV2ZWdhcmRlL2ludGVycm9tcHJlJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9W1BzU3FsaXRlLlNhdXZlZ2FyZGVdOjpJbnRlcnJvbXByZShbc3RyaW5nXSRjb3Jwcy50cmF2YWlsKX0pKQp9Cg=="))
$modulesServeur["scripts"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9zY3JpcHRzL29iamV0cycgewogICAgJGJhc2VTY3JpcHRzID0gJG51bGwKICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kci5RdWVyeVN0cmluZ1snaWQnXSxbcmVmXSRiYXNlU2NyaXB0cykpIHsKICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJwogICAgICAgIHJldHVybgogICAgfQogICAgIyBDb25uZXhpb24gZMOpZGnDqWUgZW4gbGVjdHVyZSBzZXVsZSA6IGxhIHNlc3Npb24gcmVzdGUgbGlicmUgcG91ciBsYSBmZW7DqnRyZSBTUUwuCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLlNjcmlwdHNdOjpPYmpldHMoJGJhc2VTY3JpcHRzLkNoZW1pbikpCn0KClJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAnL2FwaS9tb2R1bGVzL3NjcmlwdHMvZ2VuZXJlcicgewogICAgJGJhc2VTY3JpcHRzID0gJG51bGwKICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kYmFzZVNjcmlwdHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdCYXNlIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgICR0cmF2YWlsID0gJGNvcnBzLnRyYXZhaWwKICAgIGlmICgkdHJhdmFpbCAtaXNub3QgW3N0cmluZ10gLW9yICR0cmF2YWlsIC1jbm90bWF0Y2ggJ15bMC05YS1mXXsxNiw2NH1ceicpIHsgdGhyb3cgJ0lkZW50aWZpYW50IGRlIGfDqW7DqXJhdGlvbiBpbnZhbGlkZS4nIH0KICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnc2NoZW1hJywnZG9ubmVlcycsJ3RyYW5zYWN0aW9uJywnY2xlc0V0cmFuZ2VyZXMnLCdzZXF1ZW5jZScsJ3JlbXBsYWNlcicpIHsKICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy4kY2hhbXAgLWFuZCAkY29ycHMuJGNoYW1wIC1pc25vdCBbYm9vbF0pIHsgdGhyb3cgIkJvb2zDqWVuIGF0dGVuZHUgcG91ciAkY2hhbXAuIiB9CiAgICB9CiAgICAkb3B0aW9ucyA9IFtQc1NxbGl0ZS5PcHRpb25zU2NyaXB0XTo6bmV3KCkKICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnNjaGVtYSkgeyAkb3B0aW9ucy5TY2hlbWEgPSAkY29ycHMuc2NoZW1hIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmRvbm5lZXMpIHsgJG9wdGlvbnMuRG9ubmVlcyA9ICRjb3Jwcy5kb25uZWVzIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnRyYW5zYWN0aW9uKSB7ICRvcHRpb25zLlRyYW5zYWN0aW9uID0gJGNvcnBzLnRyYW5zYWN0aW9uIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmNsZXNFdHJhbmdlcmVzKSB7ICRvcHRpb25zLkNsZXNFdHJhbmdlcmVzT2ZmID0gJGNvcnBzLmNsZXNFdHJhbmdlcmVzIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnNlcXVlbmNlKSB7ICRvcHRpb25zLlNlcXVlbmNlID0gJGNvcnBzLnNlcXVlbmNlIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmV4aXN0YW50cykgewogICAgICAgIGlmICgkY29ycHMuZXhpc3RhbnRzIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVHJhaXRlbWVudCBkZXMgb2JqZXRzIGV4aXN0YW50cyBpbmNvbm51LicgfQogICAgICAgICRvcHRpb25zLkV4aXN0YW50cyA9ICRjb3Jwcy5leGlzdGFudHMKICAgIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmxpZ25lc1Bhckluc2VydCkgewogICAgICAgIGlmICgkY29ycHMubGlnbmVzUGFySW5zZXJ0IC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5saWduZXNQYXJJbnNlcnQgLWlzbm90IFtsb25nXSkgewogICAgICAgICAgICB0aHJvdyAnTm9tYnJlIGVudGllciBhdHRlbmR1IHBvdXIgbGlnbmVzUGFySW5zZXJ0LicKICAgICAgICB9CiAgICAgICAgIyBWYWxldXIgcmFtZW7DqWUganVzdGUgaG9ycyBib3JuZXMgc2kgYmVzb2luIDogVmFsaWRlciBkb25uZSBhbG9ycyBsZSBtZXNzYWdlIGRlcyBsaW1pdGVzLgogICAgICAgICRwbGFmb25kID0gW2xvbmddW1BzU3FsaXRlLlNjcmlwdHNdOjpMaWduZXNQYXJJbnNlcnRNYXggKyAxCiAgICAgICAgJG9wdGlvbnMuTGlnbmVzUGFySW5zZXJ0ID0gW2ludF1bTWF0aF06Ok1heChbbG9uZ10wLFtNYXRoXTo6TWluKFtsb25nXSRjb3Jwcy5saWduZXNQYXJJbnNlcnQsJHBsYWZvbmQpKQogICAgfQogICAgZm9yZWFjaCAoJGNoYW1wIGluICd0YWJsZXMnLCd2dWVzJywnaW5kZXgnLCdkZWNsZW5jaGV1cnMnKSB7CiAgICAgICAgJHZhbGV1ciA9ICRjb3Jwcy4kY2hhbXAKICAgICAgICAkbm9tcyA9IFtDb2xsZWN0aW9ucy5HZW5lcmljLkxpc3Rbc3RyaW5nXV06Om5ldygpCiAgICAgICAgaWYgKCRudWxsIC1uZSAkdmFsZXVyKSB7CiAgICAgICAgICAgIGlmICgkdmFsZXVyIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICJMaXN0ZSBkZSBub21zIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgICAgICAgICBmb3JlYWNoICgkbm9tIGluICR2YWxldXIpIHsKICAgICAgICAgICAgICAgIGlmICgkbm9tIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAiTGlzdGUgZGUgbm9tcyBhdHRlbmR1ZSBwb3VyICRjaGFtcC4iIH0KICAgICAgICAgICAgICAgICRub21zLkFkZCgkbm9tKQogICAgICAgICAgICB9CiAgICAgICAgfQogICAgICAgIHN3aXRjaCAoJGNoYW1wKSB7CiAgICAgICAgICAgICd0YWJsZXMnIHsgJG9wdGlvbnMuVGFibGVzID0gJG5vbXMuVG9BcnJheSgpIH0KICAgICAgICAgICAgJ3Z1ZXMnIHsgJG9wdGlvbnMuVnVlcyA9ICRub21zLlRvQXJyYXkoKSB9CiAgICAgICAgICAgICdpbmRleCcgeyAkb3B0aW9ucy5JbmRleCA9ICRub21zLlRvQXJyYXkoKSB9CiAgICAgICAgICAgICdkZWNsZW5jaGV1cnMnIHsgJG9wdGlvbnMuRGVjbGVuY2hldXJzID0gJG5vbXMuVG9BcnJheSgpIH0KICAgICAgICB9CiAgICB9CiAgICBbUHNTcWxpdGUuU2NyaXB0c106OlZhbGlkZXIoJG9wdGlvbnMpCgogICAgIyBTYW5zIGNoZW1pbiwgbGUgdGV4dGUgZHUgc2NyaXB0IHBhcnQgZGFucyBsZSBmbHV4IHBvdXIgbOKAmWFwZXLDp3UuCiAgICAkZGVzdGluYXRpb24gPSAkbnVsbAogICAgaWYgKCRudWxsIC1uZSAkY29ycHMuY2hlbWluKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5jaGVtaW4gLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdDaGVtaW4gZGUgZGVzdGluYXRpb24gYXR0ZW5kdS4nIH0KICAgICAgICAkZGVzdGluYXRpb24gPSBHZXQtUHNTcWxpdGVDaGVtaW4gJGNvcnBzLmNoZW1pbgogICAgICAgIGlmIChbSU8uUGF0aF06OkdldEV4dGVuc2lvbigkZGVzdGluYXRpb24pIC1uZSAnLnNxbCcpIHsgdGhyb3cgIkxlIHNjcmlwdCBz4oCZZW5yZWdpc3RyZSBkYW5zIHVuIGZpY2hpZXIgLnNxbC4iIH0KICAgICAgICBpZiAoW0lPLlBhdGhdOjpHZXRGaWxlTmFtZSgkZGVzdGluYXRpb24pIC1tYXRjaCAnXihjb258cHJufGF1eHxudWx8Y29tWzEtOV18bHB0WzEtOV0pICpcLicpIHsKICAgICAgICAgICAgdGhyb3cgJ0NlIG5vbSBkZSBmaWNoaWVyIGVzdCByw6lzZXJ2w6kgcGFyIFdpbmRvd3MuJwogICAgICAgIH0KICAgICAgICBmb3JlYWNoICgkc2Vzc2lvbk91dmVydGUgaW4gJEV0YXQuU2Vzc2lvbnMuVmFsdWVzKSB7CiAgICAgICAgICAgIGZvcmVhY2ggKCRhbm5leGUgaW4gJycsJy13YWwnLCctc2htJywnLWpvdXJuYWwnKSB7CiAgICAgICAgICAgICAgICBpZiAoW3N0cmluZ106OkVxdWFscygkZGVzdGluYXRpb24sJHNlc3Npb25PdXZlcnRlLkNoZW1pbiskYW5uZXhlLFtTdHJpbmdDb21wYXJpc29uXTo6T3JkaW5hbElnbm9yZUNhc2UpKSB7CiAgICAgICAgICAgICAgICAgICAgdGhyb3cgIkxhIGRlc3RpbmF0aW9uIG5lIHBldXQgw6p0cmUgbmkgbGEgYmFzZSBlbGxlLW3Dqm1lIG5pIHVuZSBhdXRyZSBiYXNlIG91dmVydGUgbmkgbOKAmXVuIGRlIGxldXJzIGZpY2hpZXJzIGFubmV4ZXMuIgogICAgICAgICAgICAgICAgfQogICAgICAgICAgICB9CiAgICAgICAgfQogICAgICAgICRkb3NzaWVyU2NyaXB0ID0gW0lPLlBhdGhdOjpHZXREaXJlY3RvcnlOYW1lKCRkZXN0aW5hdGlvbikKICAgICAgICBpZiAoIVtJTy5EaXJlY3RvcnldOjpFeGlzdHMoJGRvc3NpZXJTY3JpcHQpKSB7IHRocm93ICJEb3NzaWVyIGludHJvdXZhYmxlIDogJGRvc3NpZXJTY3JpcHQiIH0KICAgICAgICBpZiAoW0lPLkRpcmVjdG9yeV06OkV4aXN0cygkZGVzdGluYXRpb24pKSB7IHRocm93ICdMYSBkZXN0aW5hdGlvbiBkw6lzaWduZSB1biBkb3NzaWVyLicgfQogICAgICAgIGlmIChbSU8uRmlsZV06OkV4aXN0cygkZGVzdGluYXRpb24pIC1hbmQgISRjb3Jwcy5yZW1wbGFjZXIpIHsKICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtjb25maXJtZXI9JHRydWU7IGNoZW1pbj0kZGVzdGluYXRpb259KSkKICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgfQogICAgfQoKICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgJGZsdXggPSAkcmVwLk91dHB1dFN0cmVhbQogICAgdHJ5IHsKICAgICAgICAkYmlsYW4gPSBbUHNTcWxpdGUuU2NyaXB0c106OkdlbmVyZXIoJGJhc2VTY3JpcHRzLkNoZW1pbiwkb3B0aW9ucywkdHJhdmFpbCwkZGVzdGluYXRpb24sW2Jvb2xdJGNvcnBzLnJlbXBsYWNlciwkZmx1eCkKICAgICAgICAkYmlsYW5bJ2ZpbiddID0gJHRydWUKICAgICAgICAkYmlsYW5bJ21lc3NhZ2VzJ10gPSBAKCkKICAgICAgICBbUHNTcWxpdGUuU2NyaXB0c106OkVjcmlyZSgkZmx1eCwkYmlsYW4pCiAgICB9IGNhdGNoIHsKICAgICAgICAjIExlIHBhcXVldCBmaW5hbCBwb3J0ZSDCqyBtZXNzYWdlcyDCuywgY29tbWUgbGUgYmlsYW4gZOKAmXVuZSByZXF1w6p0ZSA6IGxlIGNsaWVudCBsZSByZWNvbm5hw650IGFpbnNpLgogICAgICAgICRlID0gJF8uRXhjZXB0aW9uLkdldEJhc2VFeGNlcHRpb24oKQogICAgICAgICRwYXF1ZXQgPSBAe21lc3NhZ2VzPUAoKTsgZXJyZXVyPSRlLk1lc3NhZ2U7IGludGVycm9tcHVlPSgkZSAtaXMgW09wZXJhdGlvbkNhbmNlbGVkRXhjZXB0aW9uXSl9CiAgICAgICAgaWYgKCRlIC1pcyBbUHNTcWxpdGUuU2NyaXB0VHJvcEdyYW5kXSkgeyAkcGFxdWV0LnRyb3BHcmFuZCA9ICR0cnVlIH0KICAgICAgICB0cnkgeyBbUHNTcWxpdGUuU2NyaXB0c106OkVjcmlyZSgkZmx1eCwkcGFxdWV0KSB9IGNhdGNoIHsgfQogICAgfQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9zY3JpcHRzL2ludGVycm9tcHJlJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9W1BzU3FsaXRlLlNjcmlwdHNdOjpJbnRlcnJvbXByZShbc3RyaW5nXSRjb3Jwcy50cmF2YWlsKX0pKQp9Cg=="))
$chrono.Restart()
$fichiers = @{}
$utf8 = [Text.Encoding]::UTF8
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/application.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/application.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/editeur-sql.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/editeur-sql.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/grille.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/icones.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACp2WwW6cMBCG7yvlHYjPYVFvVQXceqjUQ6r0Bbz27DKpscl4INm3r8x2tZR1DOKEsP9//g+PZVw+aqf43EHWcGvqXRkemZH2VIkjiTAAUte7sgWWmWokeeBK9HzMv4rrsJUtVGJAeO8csciUswyWK/GOmptKw4AK8vHlKUOLjNLkXkkD1ZdQxKD9kxGYSqByVmQNwbESWrL89hTmGdlA/fySv/z6+eP397K4DEyNns8GfAPAV3vnc/9mkGGvvBcLYtl1BpVkdHaNHDQy9BQCrvLi3zodnD7Xu1LjkKGuBEmFFkRdFhqHeld6Rdhx5kldPhb8/tWH6cvETDGA1Y6KjkAq3vetXiFuuF1SMnxwOnj6gQnZidAYSCkITuiZkpriwlPIvCPXuRnYQ7oVRet0b6busSEPs4g71TwjBnQg16Mxzm5EmviTUImcGJZyVkE39oflYb7+a+HuqiQRFzNjoGEXobO5dtbCfMOt5ZwXSWIuJcYosQ2nVq78sA1w4k+yJXKiWFbDx0ai0ZqGiVaPcbw6tNzT1vbd7Emez1NiTK3E8IeRVm3c/NMCSa5UUowsnC6EcHe8rgWb+JNciZwYFoFqgFSzcblu9iTU5ylxprceeDPRxbzAE0+I0XjZD3CSpDcC+Zs/yZTIiWKNYxs309WcBool/K+d3o5msmK875Th1mHq3V/AYixWTgoAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/"] = @{Type="text/html"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACoVTXW/bMAx836/gYw1Uhux0GyD/GtWiHQH6AsU0boP990FNHNupu72K5PHueKr7SCkLLRLFFDNcwGsabVBvmp6EQPFSdZC0MTaM97efVQfa2TGIjG5Qg8NJZNbEHXg9ibM1fFS/f8k0dWBsTk6/q5Gs6WDUaYMc35AGF89Knzh28OdHrZPAwMgIl3/Mtgsr8RqZo7+XDlUHr5EM0lxp0gQ5Omvg2lOq1byMLdN6VxEzq7OMPqu+8KGv+9fzx3ZxTnYwxMAi2w+8DbBo5TO0Mk1VBw6ZkUROui+m1rJFv6ARMlygjy7SbVj3hcF9ocHck01sY/jPzqY4vLG0ZpwYxZbstSNj/wl5PKyKIGGteGdFeS6ggkmHPETy6pQSUq8z7kh9KVLX4q6Eys22NIzbcPw+Cc19tJxsJzVkjWD0yWlG0Ud38iGrVso0gbfB6+lJPjcDVVvYwwOsebzKzcnHNrOhPcdbnEknpcP7+YiEy4i3jKs/J5dQOxxYNfUqGsliAZ8bOG7J3iJfnr/J+77tOze9WvoX2nQ5HBoEAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/a-propos.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACn1WTW7cNhTezykeuAgkWCMD6U7B2IvE/QEaNIW7C7JgyDcWAYqUycexi7GAXCNHMHKALrrz3CQnKUhJI8kZdyXqkfy+7/2RZMEjeHJKEHuz2q8AhDWegDYfrt9bGTT6kvCe0GeMr1tnW+tZ/mYFwP3fRsA2GEHKGrBh55TLhDVpeQ4Ra0RTZmv9ht9xRTCuKHmrMtb0HOdLbJhW9bjvrAgNGspYgmLFnntvhUJ3jd4ra6ot1x4LaY1B9NW+LMu0shC85UIR+uoIeTR1XWLrVgDn5/CzEjXC0zc4fIFeDDz9C5IbD/r7l6/oW6cIJHrwwqmWPMjvX75eOSXgl6C2Wx40QQXGNgXs0EVVBfBAGFwBUezhkQ6PRU/WBuVBIzQ2zoM7PKLWGF0EUXN3c3gEpJ7X7JSLbqXJSIn3h0cRYtTLFUwZcGikw2w/+lnt6+4YENktMyJ4u5FTJODhAfbdMfSeQKsbg5tMq89RWLHjGoPLNxf9YLMxQeu4a/zfMAaXkKxVggGoMybVjhV7obn3FePtOqGyrohTxIq4vBgo8mSUg3Hgm6rBE3hMjm4yUuSwKMsywfl8c1FnbJhd0I22RFj/NGCn7T2dPmpIQAOdQwrORP3ckRIaJ1DBHSEI61q/PtZsV0we18gluoUKNISE06qTkUmi5mt6tNeDQPbhmkXFvuVLF0k5JNYVbM3ygl3/+ftvf12x/BnMclfD3W3ANUo1BIft2Jksh5rNZ5vrjLULNol97ff7ZDn7f3FbKsb1a9YVVDbWWK2oVrcBJ6IhTRmVfWaPQCktGY3Siklkn7GMSskJoxBOOFMwzg7tdwxBiqUczQye/oEUVs6Kfe1wG4OjNNkqBkTY4JxCHR0dx3l+giWdREnGMDrl2jB6nxr+R4z+IIgQt1pFX44Oah0VCivxqF9qnU8rhpi8S1PTz0yoLL1qgkaEV68m1b1pRvmDKK0aRTzK9oWc/12WGs0N1XC5LLSgn7V7E0+XVCqz3WXD20ynrtVq7MA8z6ECKoVtWo0Uu/HFIP5q6USVtPYOna9R63jqz36nUN0pI+1ddGYYTVNCx+gL7U7FAQUFhwl2GF9j0AiXQEtDNRmuhFPxewJPWu8VuoQ3jGNmlmmeTeb/E4u3tmmt54b8xJPFgh3NDw8fP+Up5GJz0SsQZbylxFgsZ30jnMWECzQCzxiwMzH+zdjrjG2tpWcHXKtQphz3fTXCTV0zWVpnZVB0xmB55oz38PTqQOPwRnly6GZPj6K/xD5z5/CPQEr76uNeCWuwSk8DNl4n1XiY4D2KQOiq/iXRfep9adCEt/1NGVC/DDLepi/hWHOjkXy1T8+Nap9Ij+QL0P6C7qKb8eHRrf4DZV597H0JAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACo1US27bMBDd5xRc1gHoJHYbpBLQRdGLUORIGoQi1SFpKzVyIKNH6C65WCFRsj62m24E8TNvZt57w7tb9sPKUIHx7O03+042oNbWOEbvRxnq9yO9Hx17+7Nmt3c364w0z8GAJ2AHlmtoEhG8TZlCV2vxkrRbaXfAFRJIj9Yk0upQmZQVok52gj5xDny7SlmFhpeARemT+7jao/Jlu6iFUmiK0/XPq5TZHVCu7b5P+RrLAePBt9UMJRSEap5rszoB8sx6b6tZGZklBTScPNQNc1ajYvFOe7paZis37MAqQQWattrcGs8d/oIe1/OHx7OYehZSiabv9mlzXzeny6KjzE36mVC6J1En7ee8vz5co5uR8d96TDCkIH+S11gDA0XXuOkJJKEwuB6ROsRMyOeCbDCq386tUdwFyoWEqaQlKgVmXkJStsfsMOBLqy31OEJKMH4hThfV/aHW6DDTMEZryH2yXTQARBCIexLoR5yFoSKHQmNhOHqoXNLmBvq3KA8rtvT6VXdP7l5nLdpoddFtbdSUHg+Nn2nqMY7saLtttN1Z1BiTCTcP2TxOnZqjLLHT5+xGV2EuKtQvPXRtNUrg0qpJAiWWPusCd4JQGM9NqIBQJl5kQQtq124szgYf5yTOVNT30mM0FyWdpltgrTNv2IH1T9Jm07YySHU/U+iKBLMBWrufmkPTeWvipkxb+fyhBVpK+zq+rr9A9cGosG+L5+UD+Cv1Dzmip4V52ZdAI09xWthhZpq4ecm1/XApG5qRGzS5XSCcmXWHKhpv6Ob15i+yjUPbqAYAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/brouillons.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/brouillons.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACp1V247jKBB976+ol5XiUYgcd3e2F2vmR0bzQKBi1zYGBDiXiebfV/gWJ+0e7a4iORYuqk4dzik2MjJlZdugiXB9AmiEr8jwo/ArxpC9ZCU4oRSZ6m6tIcNOpGLN8xL6Fym0XG3z/A9gUMAXuIVn5ROAPaI/aHvioo22BEXBaXHhB43nEtKTKfIoI1nDpdVtY0qohJuqPmfl06+nzRzvN/gC124vN9ZgCQ/f62IN9wvPKd6ayAL9xCF1ZNtd6qhvPC8npOzkhePCXE41+oXsKBR6uMLeeoWe7W2MtuFbd4ZgNamBgPT1RuIYNesK/m5DpMOFSWsimsiDExLZHuMJ0YxlNVUG4brEWwczPUoQKYxRxCZwiSaivyexyGBeeeiotbPEZDQZZH3+pXwPNGz20XwXngRzHkNA9TX6Fn/ceJFWWz8gEDJlyUpYXPyQWRiFooXrfz+cjaYQE1+9NnvN9TGVJ62xV4YTxgwV5oK+lRtZqTypD3q8SwjXySh5OfSe3tJOFrFxWkRMZLSNCbwh04jzKl9vD/4hEVcUxF6jgitYJyTFC9/sXscgY5tR9FvYQpHn7jy1jwfS2Hv50XCNOLMaqaojf9kd6wniJ3odDs8LRW0YmvasyBZKxYQWrv0/0+Ji23jH+Dy2Hiw5W0qNnmqKyDrlc2N7MS9sTiTbQN2QCJHk+6WEaF3i+ScjoxIpSxsVbIKgQDdFbIvXRd6i4ibWTNak1arIPu7bLfO9kSKkqEczj65ZtNci0FG5N0Vu8w5rOsFh4W0Gwtk0GtIO2fpgPa+82N87LOI5JvOPWxI4L8h0dYaT1niIvPj98OpiPhqgn03fZlxN8hyQ3qC/FDPo0qqu08lucxk4j53JP/f8TNLPb0nSD5Lvi6CiiG0a1EOs1KJxq8446+fdsV6/vuTunP3LO2k4MxLaVm3Hekc0mRo9xfEybMis/ky9r//Kj6fPLtEb/rf8U/xqKMWNjavv1qH5kc3m9d3NN4T2UbOg342vKT/fC/muvHVJFEK+V962RnFf7cUqX6ffJqEeVDdNzv87Rx4Z6RH9A/uw5u2RCAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/concepteur-table.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/concepteur-table.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACo1VTW/bMAy951fwUqAGpsBJd9jknzLsoFiMrVWmNEpqkgX974Mi26nTFO3F8Qf1SD6+x6xRm2gcCe2IEAOcQZvgrTrJvcVjA/kqN+VXaMPY5nDZOpsGamAwJHo0XR9lXZ4ORsc+P7yu1qiFS9HY8A2u92DVDm15g8yYGM4ruEmrrOlImIhDkC1SRG6gU16+KH4UAsW2Gks6sPIyX5rV+4SG9u5dIq+0NtS9gYLp9qlqYOdYI4udi9ENcuOPEJw1eozJX6tlKgiRHXVwhkEdx/aftg9LAkrTlxjuDAmL+yhViu4mzJBPEc5QYH5u/XEKCMl7NgPysiFonXU8NXN5WU1H5pidap87don0IlBol45VA+4FeW/doZCp6HTokXFCuZL4lto/LjEpCyENg+LTvSR7R1p4RYQqTTUtxbbu2FiLonUUkUqtoWVnrVhOqRdZDyhKfAU11PD9x0zOXVSIOtOTODiWLVr7SfCa0nA94J0pqksBWQS02EZJjvATlF+KjRKMSjuyp983A4p4jEVmYxqNe5Vs/Ky08RPk84pRLRyzs659bkbJbOr6oYHRkq2y7eN9BgVsfZ79xHM9m2BbNSt4O83IioJXjBSb991kIzqK0lCPbGJ5EiGeLEpyPCib4awhFF+v6tCbiCJ41aL0WYqMwfzDcQCTXmVvtEbK+C7FnGIMKB6W9WjU+6LzBrNAxqKKF29WysSOuFC8WD7FG5MLivdHqIv55xoL8LhVovMfrJQbwKut2hs9ehcu/cgQTft8aiBj1tdBfrDWlvDavMD5i5vwo5rFXpmdzfNfYq/DXyvwGFmZvMnKwptzbCqY/xvmZgdlM4f3nfK6+g8z8X5DpQYAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/edition-donnees.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/edition-donnees.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACq1W267aOhB931/hl0pEwojAbk9PkKr+yhBPkmkd28eecCna/145tw0h0F3pvAQneK5rzWVFtbOeZR4O4iIUBafhnBUaTzsRn1na/UpFHnMma7Lc6qY2O1GTkRVSWXG23om3l9WVqpWyuUTDyCgu4kcTmIqzzK1hNNyql4HB806U4LID+IWUKLfJMz0r9tb810SFudXW92KMJ0a5uRdFBodBXEQNviQTndQUWAY+a8yMNXgnAiFQYDAsLqL0pCRj7TQwyi7okOUaardI0407LcVm+2kp0n/X7pTEbNRwWqyXIi188lizdFDGEPaQ/yy9bYzq4yisUTI0voAcp/KD0HskDpQiU8bj3nqFPp4iIkdSXMWXAcsYxx/SLPMKahfuCACaSiOJsQ5ZHlHwPRmOHlwWHx9U/E2s2lMMYfQx/bx2I8tEKvr3WwUKnY1oDPEOpl6TMfDUnYSCUKES3b/xuyys5/GO9KCoCb20b9kyD4ADYxCaZN6PVW2NHXGQbN9jjyrtAX2h7bHLD5jzsUI/ZZkEhz5v7pLdl1JNZrF9PVRLsf0SiXVTZ+lrm6IbnGeVr0pPWmNfcdh4cRnLeRpYQTpya3A+g4btTtRwGqxuN63Vq3QHq+k6208TPWGE1daYti57GqzXn0bx3GoNLmA2HHYi1rdsmZhpLPihPq6WYv4PNcOflgGdzb1ltvVsXLIA2uv7crwyiqAEV9GCDdT2x8CU/zzvRGTH+hHPup6W7MQvSUbNATPaWAWgQDhJ2O3lkHty/IxTmwjicvP1UCUTAo3AV6QUmv8LaEeoZkfKo+4RVcx1nCl020Tcd4G2Fh95/ByB207tvC09hik/IY/uyOvB0326i3tPGsxV4H3/nZ0mHh0CL2LFyYJ4OUyRNI1gtZMkuU/S+xSYs/xNKDo8ZfzfI/t3vbLzQ/HHBvVwPZLlPbLCGpaBfuEgLNMvSf/5AJ7iJDVNjZ7yjGHfaPDxPdz1Q2Majf5qCQmoi6xfPiZDeg9GITSi0XOzVsb2czOArnpkuvkce+Skib69fK9REYhFvNrx6Z+v7b5weRHX7eoju8d0xbi95e0xtGZnVpGJqXEz+nhxpq2et5ffFwzsgTAKAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/import-csv.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACqVV227jOAx9n68gBligWYwC2+kUWxszP7LYB9lmbAKypEp0426w/76Q706atIN5CWJJPKIODw/3hXHWC9IldnCGRrqKdPoq3YMQKB53GVhZlqSree37LgOpqNLCozqmR4Wd8CwdZ3Cikuu0If3w/Fdku29QSFU8xFH0BwhI4E9YcHe77AtASd4q+ZZWjsoMKmk3N5tXdEdlTqls2WTw35c9dQI1IyOc78QmS9YiN8ymmbcOuwxy40p0005sO/BGUTkmF3Z3F5fVyUJNlMHRaBae/sURlkX8tEpXnJy0qdRvpxodXkDZDdL9kEDy+qWB6gx6wvvz4WeqBTE2figG6gs+DjtYF28A16aBcw+WxhDD4Smy3Xpv7yV5QlE501qEn9PCHJRBQ1oMJY+myFbTSxvO3OA/lGY46bFgMvobhA9p0RXth0XdRAomdtf0rOnIpUdFGq9JWyPHCz2HG5fsc9Zz4YTCI280yega9MD1XrfN8KJpqQxLcB5b45AEkhk7Fn2eqaOq5gwKo4yb1IQdrzMZkcJfa4IicIZLLuGKoDL3y3jeSv136WRVyVzhj6/sWvz6D5yhaJ03Lq2czLOZZ9KBUzHQfYXpTeuK67JsCd+Wacp60VMS7OM2+F6R51mJEcSQJPcDLrS7RCx3xjcgZC8EP5P+/BSOnWpiFN7KAlNtBlFd13UrDxc+CsoVApdwhtx0wteyNKeUtEeGCBLbQTTKURaBmLluvTXAGRwO1oOOqZBqeEKN4cL08XF5gn9RG69ZZ2wd9t3wkQO9SkWlDO+HfS51ibLdYA6nrPHUn5k7hM222u845tLPI8GiNMXdbp5kcq+XF9TRtz5nKePh+vCRzy9tNPvi1tGHzcJoz5KDaIJUhec3FXQSrGg5O03WKPtUkiNoL5wwwW6NrnG+OVlS60cctx6Km2n4Czd/wnE/U6OV3yYfj83OKioGCb6jPGdW4rv9lKDB6wjbP6b5rQ7JTcuDO9z2u4VIRQ0xevBt00j3tjisNXTLua+j21VjL3dABIumhhkV7xNs7pV44OV/KnP4fgQKAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/index.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/index.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/jointures.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACrVW226cSBB991f0SySz6x7B2IkSkPwvBRRQSV9QdzHDrJV/XzUXAx7jiVfal5Hoy+lT59RlDoV1rZcayDAaMAWKF6HB1WTSE7h7KVE+RZkARbWRHlWVVgp76RkcZ+JMJTepJnOfxN/jtn8QBajiPonjL0KKo/hLLCBRlN0JUZJvFVzS2lGZiRrazTO/7w7XhA6apceCyRrx8gHAY5SJFsqSTL0CfWXwNcqEPaGrlD2nJ/KUK9x5sTkuKsSZqKxh6ekfnGBZJt/2yDaPt67uxtk83boaIhyWz0h1w9NGLbW9oNmDbTeov++CnEzscCVm8HQ2mRi1Tws0jC4TPzvPVF1kYQMgp76FAmWOfEY01/qP8MjA11Y5KiWjbhUwysKqThufauhnbKHJaOjv4weRVC7agieLkUHAD2U6bomUgUthlXXzEewZ5dtT5UanOVPk2UGbgrmcG3Q4PXcCR2BYmk6joyJlyDsFLnz7DWhhyyDzcKkCTeoyUWitoiKoUGJ0IwYYMt9fuTXU4cAu/Lzv3lrB46Lg4lTRgG5X0GQUGZT7+bBF3KX+kdzjm8/ioMhzkGfsItCxzUIOyPE7iVHPV4zV+ZCw49aPZSdXtviwKxyXriDZbrM1t65ENywnbS+8VVROIoUtWUFoEq/ES/RMBoZG9CwOHsjTYK/CPk3W3F8LrXW2duj9rd6VRO/ckEH//6VM/4NrDtrWOr6p9XQafadCBTyLkk6hstba7BXXLHNFapxDvWzGTvf4LW77Vf8ek2X074Z3k8kOSur8RNWtqDLkCqETHBrAuSFGOaiXGus0qH2272VV8HFezy2z1e9YzEBKod/N/HGexl8exFMYqlf3OLflRXAjXkRrPYV8TD0DU5GJHIpftbOdKVNjDb6GP5H5kzSfy/LN34AkErGIl/AUVvMEGofrXN1UVW6I7tP9//Oz4HGZBas+N/B8Q2eYAjeG5+b8dh682f17NVY3CbDklbbloMKCsavcJ8vxX0Gdt561CQAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/maintenance.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/maintenance.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACp1V0Y6bMBB8v6/Yl0qhOqeEXE+V+RpjL8GqsX22SUij/ntlAwmQpnfXlwiCd3Z2d3a85cZZT6wz1kkM6OECLXMHqemRuQ0hSF6yEiwTQurD9b/vWQlMyYMmHlVNa4U98YG5UMJJitDQVurNj9fc9s/AmeKbXZ5/AQIFfIUbbpaVTwBCeqvYmR6cFCUcmF1kNkd0tTInyrpgSvj9tLWOoA4YEC7rWCcFCdhaxQISblTXah+ptKzf5M+72mUwwAzcZcDWUx7R3DJzkV1p7hPJsQGkMiGY9npun5VQGSfQTV92tgdvlBQjQPyarXg3xa3LeQm10YF4+QtH2EB2r7PKyckxS5k+nxp0uIKycBnKHqqlO/gGZFfO0IfjjAdptJ+1LM6shDS5lCD+rJswRXtM4fcN/+fpZv9emTEmYB9IcEz72riWdtai48xjCQpDQEe8ZTxqb5u/YFsCN8q4CQL7MAxhmVmoRebHpHfX0CiIjyqqeMltDwtdLWEjo7nExtWYZxIBLn+ppXh38GO4+GuFw1DXY5lTma9qKzUZ1vWqkyNT2Dm4PCTR+TgSVMgDjZTvULgRuEBKc69ZK9V5ZGWNkjy2U2D2UBcDH26sxMQnqiCck5AU9lQbvWwJbSJluAU9z55pbXjnyVF6WSmcwe0mDG2Soaz3xr+pj6r+TYF1S4y1bUZdtKwnDcpDE+i+yG1/Z3EV4z8PznRajHG10YJYpjWy7uo3D4zmCSY/ckzIztOXmOE/R3BqZMC0f0itwySF8hPKGK3HVS7dKyMxbpRi1iOdHt6RwBgfmmGg02tcgKm/he1nfg3xNR+dJWmfKqzDp5z6mvThlibOp2GQr/nNaCd6W23aKulhxsPF42PskTnJdCC6a9FJTgOrOsVcfPcJ7e5q3lZMC2Rdcv3VLV1kkMeiRxZaG83Xgv4DezKG5e0HAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/proprietes.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/proprietes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACpVW0Y6bOhB936+Yl0rLVR2FbLf3FqSr+9jfMDCGaY1NbZOQRvvvV7YDJCRkuy9RhMdnjuecGXtTatNZZrBs0JQNwglabmpS2Z6bZ8aQfUly6HhVkaqnb69JDlxSrZhFKTIhcWDWceNyOFDlmqwl9fztn203fIaSy/I53W4/AYMd/AUzbpLkTwAV2U7yY1YbqnKoeTdleUly0Hs0QupDxnunc2j5wBqkunHZA9wcCj0wS78950KbCg0r9JDD29PGWIbKofMnXU+9mw/NCu2cbq9YTZhhJe0GsFpSdebgV5NFsmY3V3abg9DKeYJ4hnUs/brc0l3tiEtCm7aXnMz79N+eNkttN5aTJWS10X2H8O/4AU7gJczSHFpSLEo45yTpDNqLhD44D1vYwfAu8z9LAnDplQh0TvsRnHTG8XWfy7F05FXg9HcXHBbVuisTE5wKibOkhlfU2zOsGQs5k5dYo6rgNBHYTsnS5K6uHqLUUpvxEw4uKhSCD9HNca1mrT6impIWJLny6nwE1kt47pF08wXbEYyXjrR6X8fY2OSwtVnpvWjumssjKqVViesEz2F7NI6sxRaVs392nLBnDaGXt2MqTWALszGYRDFW9dKDkuxK66fdMLpgraPXPVLw8qd3iKqye+aKuXXxA93DvvUWWjr7opVe7mUSWlXM9kbw0qcqe2O1ySoUvJfubkMHHlnjRyuc1gH3Wl5T33gHifUtKDFY7HpXJnTZW7Yn64sBJ9C9k6Qw2y2KHOL8yI/rTAth0WVs54UZ1av9wqKO79u44BY95upwGftmUSml29Gugrckj+e9nZZUIit1he/08Xh/RWZcHQ8NGhzx3THMwznz35tX37A/eutIHFmplUPlpjacWBXhAogtEK0e78eHfej7S6kPTvLFBP7QJLpKC75af1DNG6j5Xhyc4eSVX2ERbDONvpfXh9fEbrWh03hr3DU5lw6N8pwuniK7MGUXT5Xx8PHKuy3Qy3Qu21OYSaPq4U11fk7FiE72XrX1AE6htg8fGH643HkUtNz83Nhfkjmj+/3MlVSDhkKG/1qsiMOz0KbEKghqbOanwR4TOMHthLjt8e9UN9JXK4c3eHv6H37SLIp4CgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/recherche.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACq07y3LktnZ7fwXEStmkG01J4yQLaqgu37Gu4/KMPdcap+6tvqoKRJ7uhocNUACoaVnuqmzzF16lMllkm330J/mS1MGDBLtbmrl2ZjFNgsDBwXk/oKTTQLRRvDLJ2Sf3nxBSSaENMeXry1ey7hrQuYGNAZ0mCqoVqGoFSXbWT3zzl9cXl+U8Mey6gYQmtxzeJTThooZNQhOj+HIJKrmi5OU3Fz/+uZwnQq4TmlSykULgCn3TJFcDwJff/OHi5cuLy/LegixMbu5aeIPPFIH7gX/m8I7aXfzAN/hM/X5hlXvbIvTjY/L99U9gNFEg6k6TlinSsiVQ0vClAE3qz2BjFOPGfpI4mZKGqSV0itSfdQLcTMJumTBkAeLhP41iS8h75F9/+fVF+ezkBE/79XcXl+UXlLz88oevL378oTz9xxNKXuFL+Q8nw3mFXF8rKEV5/l23vgaViiw38qWsWAOXRnGxTJOFmv7xh5jqNx0ThhsoU0E7Qdum0xw6pbPy3MFLRTZJSDJJxfNnZEY6QQoyzDr7xBHk4d8MM6SBDa9YQ1hH6of3150hNZBqxW66cOC0WrGH/xJAEVtScfPwnpJKrtcgDOMKyLprDLdzM0o0NFKQBrTbpJLiFoThUmgEfFFzA526/NPL/CcwOFggej3pFdeIyZo3HDpLdscKsmSqBqJBk0p2DZ4D6b7oRIWwCRhm9EvLydQxNCMoz4Fk9ns5t5JGSANupEwSN7CQiqRuZkPkgoxBELc8bzu9SvHR8iIA4qXlJ/57t+INkJQ/b/IGxNKsBgiE8AVJj+zqaDDgV5XNnHvshulVWZbJNCGffkqaOZ+cXrn3jFwrYG8Pzj7emf15kpF7f9jPj5MzwiflszPc1XDRwRnZHoLyWUJ++YXg42fJZ+Ex+Zckc5CqeGtoNAwr52FOcuVp60FPJvFrv38/NuDhKNKWTW41/PuFpTnlPdUdou3zkz1C8LKd4GRP/vEC/HBUImJIovD2eU8xpJfnj0X3IJFGYhOwdv8rMJ3yoojft5/EEqo7ZaVKpStqbSpdM3XT7QmqWDCxI6ptkLBITOc1XVyhqO5AcUetz9ssgHJia7fMdcMrSFtaZz0xR7NWabJm6m1C76uGaV2geZ4aJbtbSLY0hlHTRTYAacvFWUQJxx43PSjC49gEMIF+bmJPweNjYhWboNNQD++BgCGiWz+8V9I8vAcaSGufvV3GaawzEm03kIaRVsGaP/yHAiKrqlMKRAVEcwJNAwRQ76VYdtaY9yyz/Lq8aXqOWTkU3RqU3OUe8omVJ5T8XMbnPuvpEY+ee6+Agufh7BkMVr5iZpWv2SY9CZvNT67mJ1dT60Z62v/sJ3Ix2oP2y6PFp1cTu5iyiUchEH/7hAwi+uz8ZIeHqzTRLRODrCg9rWTXoqQk//uv/54E0I+JsFsHjraFdQdblOg9H5EO1M8GAjkgNVx3pmwpWXBRthO7YEf723LBRXjBsyy4eF4yNGt29Xn5c7ZnkLwz4Gv0sz2BF1zQn0fWfzOwyQKjLNvxBpvnDkps9h30dRmYv+CiTtM5XVxl5fnifBOZunDMmgldHh2trczMT66el5vdSXelm0ZmpMd4PT+9ogGBggzL3RiZ2TdS+KPuglxLVQHryj1mo2FIJo6DW+rI7vR5M3WEuHO/g5HYsTU9rk8bHY+BRd4/DgA35d0hS4xM/vkp+/PRsutt0sHjW/OQbOnBj85KJDRhirPpitc1iKQwqoOttyDZsFB0TUM9gm7nYPm+742VJpd/ekkUE8uH9+DiVxeenZGKNVXXPLwnGKQuJHdfbdw0smetgpYpUKkMsoiEkrkfz8Jp+xFHg6AKGBKVqcz1TUNmM5IkWa7bhps0+atIsnzN2rQpz5tcQduwCtLjv6q/O6ZJT8sgyS1TH+HgbBz26G7ooz0kx9E2OyPtpAyB1+Q0OG0fTTBlnUgp4B15xdo029twgxvKfHAPOz51k2NMiiED5iz7FsOCwtOI2HLbZcim2YycZtPT7IyI546WHlXUSH+Uubh6vkFjcEbEZLJvMOoB8iZ3WjaszKbDMyWLwWhZiPFHt/1cXAXlGMdJi+dlvX88H8AGQuYrplORZT1lcw0mFXR+FUHrvy3xW+Y4ZSOX7JDa+lDY5Yb6/4VVIdHcP489TdjLnmaT+9cMZ/sPeKr+Q3y6fgaebVjqzxjYY2kfFrlT9tpV3jtG0EAmbxh0Mc/zvKfdW7jTaXaVa6lMmjJ6nZXnbHqd0YCBdYy6sEbEIyfkWhcjAuUL3hhQ6aY8d9TBYB2Tcae4m/J8F+ftyAKObMI4svXJmwuUJDWy61Mcn6+WkeUZQoqjm9wfuDfSfjM8ipt3k9vDkdmsHOV4N06rMJkd9rnlml83oEtEgcxID58Uw7P3UifU5ehjO3+vQBsodhGbBsghtgqxcwOYBBcHPUDIafE55KxE6TCebAMU0iNuWSHK8yjwDAdFvfXEwEcxOaU3+Y5+ZZlj2pg917xhIlWBJf6koYaQqtxIwxpqImkZvWhXSzA5umv7GK21Tka/sc5a4zJbN/G/Opv4Iybkf/6bJBNfnVCIeCU71fWw+4GJn2pyXa1gzXCgIMlEhff8J8lFmlCS4Nox2LpTAK8s0LVO9kkhu1vFVVqNxVOXVa5Bay59lFjlbuJXsuqQv3Hxi97zuojfDTfK1qnwN2CkcyHX1BJhpJc1Kizo4t7vV2gf/SYJrTCUKhas0UBZVYEw2r+tpbkQhoPy77BplV/vBnpBwrKXLtBwXoJJbXUuo6jtm37QFuIyqkB3jWEePVAKOuWemRBSVDDCmxBWGb4oTijWzAosdFFkuUK74wFntIY1EzUUJxTEC9mpgP9CVh0qBeOaQ7Ldep07PiaBwlh6+unhV2QQKEMKW+hBYtlYR0uBbkFoULc4QEljS1TrlihosaCHA3YXjHcI0WDe8DXIzqRpVp7XfhdUkwunsn+4+6ZOMeqz5J8ix3idzXILJM3oyRCFMX0nqigpZKICldZjGarKOkcPg9Dc6ercE7IcrJlPryyxy6Pa1VZzo/g6zciMmPyW10AKgp+Qk7nmP2OIbnLWVZ14c9f6r5alO19fYsWsiGynrXnYvWy0lPt93c9ZMARVzirTsYZrGAQ+G0dPnrHlZFLn/jkc0nO6xMi2H3MbRec+vIf9ZtTdTkqnSvYODWeVs5anydoVoo93dLAOOpvz2iuRJ6jXpDq3v70u1bl/GoR6UKw6759j9arz4YU65bJKFXnTwCobQWRB26yWjWY5lvlZQQV8tcaR9Kgse/IGVxim1XlQ2FINY1Yph/JjnaN2lqidw5BX07JXUx+LkIqZakXSKC/9aFyCJOVr0Jot4QCWA/O3mJqzprk7tE852meIdwfBsiYkSkufEKU4mjykulAprsBVE+IMSLBbvmRGqrxqeHstmapn+TvFDbyBjRmikv1pwywPdchpFoybGHmv+5XssLhRQnl+T2CA9BUzDINN/E0TBHbcNoyLxMl2dkYAIzCspX8FC9Y1VkntJlb1iA/XelvH6voCZ7/k2gCWHZNKtncJDRhQXBbr4LAUNlC9kGtkil/V24OelcNsBWt5Cx+zV5SdHyHmGTErJd+RC6WkSk1eyZbDD7DoNDjMtvs8tHNUWtObTvKxDZblIH8zH4HMvZJElawjORZo3/JCKpcItPQZHpkRl30WRKI73ynllVbEs8jOm1wzoS9vvNzbuniQaEdhZ9dGYngWAUh3tje4/Qs8MCmIQRzsS+ZDIodVX5t2+nw/QiimaJjp/h/c1aMKFWoQryVHD439MRBoCQkzBrtopO6IllWD6PXQNDRgWSVA2ZZbeu8iN2s/KcZFtrW3zYbGGWzaRiqGovIV160UGA2XVXmOS+SCVLN9sEinIBU21Bsq7dHUtKYfIyWh9WLrIbY7cAijdCBahoz/8JkLmUeHL2QeaFBY5jlK4LCjSJD5QdpXkmtuT0EjlJxdiU2YF/OjsuSxSA5WODgLHsUGA8Bsn2hnHy8mcbLBdNU1Y7o7/Lwfsh6QW/KFkRoaMJCGLa3eDF9ZXae/FZs1iC4F+rfLwJHE6vDRspHXrHmz4jp/ffkKRLdjOQbuDCHtlx2pGnaLgQRGpYgC0Z8xUSnARgX2InwRz68HSm46vhfJkodfiWZkAWqNW9rORB8hMbEEKMGKEyqCJwtuhoYD2U4K8lTcaw89TSZxGDVJpskkHMVr5i0Iu7B0e5IZuR+7oQIj7H3fRF36aN5gB90UbjWtGg7C/Lk48U9/KU62pCDeRToa52yx4Bjqpf3mdO5t3H3Dr7FjU3jTpr6T60lC0hdGNZMXWUJ5JQUU6H44qIQuFRZ1i1OKLq0zoCy2vQ9xBZA+Ed+DfnnT9NBfsZ+e3KEGjRp2C3YL6zmci3hsb1tF7PfO8zz9oNEhMzKPkIzmB7RaJgSwbrpknY2UPXrPxkjsKfsWOwDzq8xVqsZJs5dm1KMdLbJ6c0CVUHfi3tGRGw71zl9+IZCzxnwLd4c8cWVUU0KOP9/CnZu9BsO+hTvUKGMUSv5buJt5gGVZnpIZsWP28sQ7UC+YhhR7BqFVu1Mh6oujI9Soi6CjKI6X3nAOp0HE0EWkHhdUP9suh7ySNqJNvoW7F7ZG7Zl7fEx+FC7E8EqP2t0womWHNx5sIyS6BuEuOzTMRTtEMJQrZwAcDpFhWoK5DOyc5Wk2y430N0ey3ci9Fz7I9YovkANkRly4URCnDXGpcmjtG9WMgfWfLNnx0F8qJd99Jd+JJBu6/Y9M+7HFSdPpY5NesyX0oMrTk6fmeVhPzPonucYKcH9RY3/GhajthCAf09PHZxpQyaP+cn8BwesasVd8FLKuWIt4YghnXUAZSiZnH/R8uwzrob5wy9CwWiFNI9ZjnBPm/fH0xHVVIp8ZagQj6CMh2E9J/Lg2sn2tZMuWDIkUPiBqGOF6pRqLFNaDQFcgaoXN+2kNzcOvoX3PlkCcY3CeE92K1aCO430srx0W/nnPRjxheH4+0nSMPxDmJMqWedy36Q0Ep0/biulp6G/1XGswDUoOxwhj2+rcYrqiNZW7QYqP1wZq0XEhnWJludwpvu/FWbttzJrfhhrmU0EAfQt3ffA6wZbbxAWv4RmjVyUbKBLZ2hA8OLKhoWqhJ5PUIo92xh3Jmpokw9jX3torwvcTUpDpqe+YOv2COuk/J5hE2sU2+u03NNw0UHyM7xx5TJtSYcJ2EXlRD1LBooAGM3SrS9bcOzSwV+fZXAZGxxprA24CTSgk2mddKdk03wgj8d7iLE/vrxtZvS0SAQwbDskWFZj0sYAULxpevXXxQpQB2CyaShHpdAHleaSxPYie0wM7bB/BMyXqPez1Lq5ZvQRi/5+upZDYs0DOJ1sabmfOnSxcoUFxj9kYoFFSLEe7o2/Z0vgSlJOhG/xfZ9H61EFE+rp7pMMuOBbulGbIC585HVm648DeaVx99xneXsp1p2y7wa/KPkgEpadOA5ItDcrw1Cp3zmsFZNi2b5bY814reKrTMtDhJnQUXRH4/MSfbperYVaypdg1HJZd2WZSOkci+2smeLnkSeRDtxSJhfXKF+4diYaXFTC88ZcVYkZGO2ALqj8C1k4+/RR/ct8o2/mS4ifbcTs/sbdx9pJEd+brzhi0MPc2ie5fA6uMINdGTGuuKwXGPrdguLHs67jBJk2wNdPTgX1BzXwpbt9ljY33jhcn20iJdjG3xmYtub3fanLsRwJ2stJJ363qz55NkizpiSaxFWa4szm7/HZS9UWypR7IuMXrXdvQUkM49q2f7h78zb0dX2Qdb3ofLGZR0dCuqrdj13S/2oY7oIOFDSNuCq/xUjMKVTIR1qfETiaeqaIMgoakQo1zCTpE7t4Jhy6u98KUyPJgxc/vAa5tU6JJdVZ92NSJXuiU9P0dNN0aHu+PxPCdDyyrBsrzVZo07BqagW0V0/6eEBdtZ3pBrlZQvb2Wm4TaJ6iLel41cBX5gRUGCE5C3TfMjOLMOvdLMVbzqFvZzKix80fZPPYjFJQpCA1rvFJfNZD9PowDKCv4CO4w8i4mPYg5Xs3yMLDWgzA86ftxXyFyn5485xDooPRX+EcJw5kUpl9StXo69JJij7kCVmNOH1lEEAaMJ8XqmTd+O83eQbCFXNtbXe1h/4PRB6+sdRms5AGbvpBq3TV4tT7xMZYGpqrVjtsOPFtIVfDaNQ0gyYJdBMNvOjAWe+M6Y2PfNdrWZRpTVy+IN7JTgxTw+tBObi3pgwX71VU8A+b0ljXd0KGzF8RWsqntH2swXkc9bOsgWmgaKx+hId4ZWcl1i3JQJHKx6MO/xyO2KFDzedTTkVoUgQUR/gbP7dXPob6nf/ZgZ/tLv4U7zGDt4tEncjihvD/Y4ImsUXxR/0MZuI2NxvnOYfi7OcsH2sHhH+rdWEI+zke3iouKt6xJaM01BmHYyPWtPhrHvf3BUXh7dVVxoHhIc6yBw2BojN2CQ1NrMKPJvayjLsESRN3rt7PnOqNzNIWYbCS+eZzQpO8UJzQZ2sOJC7jcyhjN34SA7Sln1DWb/QUtd7jUN5zpJvvdu9iedEZds3p3F/vR7jLsE9zkoeDkGnu4rCP+d+pmBgvGGlCYd/SO9gn7Z28s9abPMNMh2W1a2PBbSIqklQ3GdRacEx6X3vnngigyI+FqE5kNd6CKcFvChkVh2BUKe5TULMcEBv8C6iPOyTDw28HWWlwHIoZqp3KtbTCsQ/1yiO3BMN7oES3GS3YTt269Zuqu5+d4Msab0eWo8cchWIyCTwu0azy8vSUoIcyFC9zPGWcFrC8Y5MmEOXfoepUssD0SppGBejTBwWBOit2Tf9DcRAbmSI4sy171P+olZL9jE5emDmX/w3v6qn/UYYj2PFzEqD46D3r80DvlylB/C1FJaAPGGY3vIR7MqpEv/nMIcHYVoAfwtzLceSIPDl9svOnV34Y8heljd3QakaeNexWP3a9MN5Rn5XlUesOBD2G5F9J9gaEORi5W2f3GjwDZuT760Wmt0lP8s80o1ol5ej+uYT7uuhFBhDMyCCMMdy+4OrMwJInDnwODULDk2mANcnQt0qJ4zZSC7zvDG13M731PavDeCR2aV9eyM1JQv3FRledHR/09zKibhh+qvB7UIRt6We6a5tYnTFgH86WxDppifu+bX39/QqWqFRTPTuiTKCGARxBClh1V/nprcIa/AUcplg0YXdz3GBT3oxukhzB0mXl/6RhvbdbleXrv9vD31A66wU7UsOAC6kGCrIKaIkp/Z8Nl4GH0w7eCD4O3V3Aj6LNwKXebbe29rOzsk+0n/wf6FFCEeT4AAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/recherche.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/requete.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACt19227cSJbge31FiJhtky2Kkqu7GrV0UwmVrZr2tHxpW1UzC9mzoMhIKWwmmQ6SqvRICdQ/LDBA71M/DUYzwD4NsAs0sA8t7I/UlyzOOXElmZJcXT07WAO2k2RcTkScOHHuEfQtZ20nRdEFjz4rmrrt2BEvul7y1787yi4/Yyx/1/Qdl+E73q/iZf6h513E4ANjVP4d7zP4eEIfk3e8fzubZZdFUzV1zdtUvdfPcSXO4PXJ27huFqeSp3vrR9jeO94n9DFZ9u15mCSJqktvI1uMamZOjYrXZ905lFjHnzHWcbkQNZeh5EXfxqeiymsNNz4AnKtk3sjDvDgPw3exiLJ9+s6YmDOqeCLeRuzF6TtedEnetuKsNu/jy2WVz5u6POg6LuoufZf4L/Tw3ilo1/G7pO1Fx9mMXeKPVL1Ys5RdrtXwGONVy5nuJntHr/VnA5oa8b4zGnoTUd0k78Kdh1GyzGUneJV1sufUhORdL2t2mSQJVo6hcoqV1mYCd3fZV/CRlQ/6mrOKsIKVnNEYwq93Hu49jFjKKg5Lgq9Z9eDmuss7Vvas6GXLe5mwV7y+aARn1QMuJe8lu7m+4HXX86riyWeMzUUt5GtoFJAslnqZ7lpnjYDUaiaTBW/b/Iy3yVzUZbjI9hcJfXOmTr0YrCn0q5YkmHO54DyIF00n5ghWSpWSoil5lmX/mc1YIOqOS9kvO9HUAUtZQGUCvUy4htDhlqQ1TiRvOz7VsUzUVH0NPWdZFsxFHVgkCYpmsax4xwPEk81g+g1pSNRqE3xmefP2Y10wGkWzWEoe8rpoetnGJV/kdcllPBdmx+zusm9qVlSiYEved2wpb66Lm+uSS1b98P3v83Ih2lY0NaBHlTPJP/Q3/9IBqkhAj+5c8rxkr393BBOBLX53LirOdKdhpHuiVQrz73LRMQ1KGEWJAbWP2Knk+Xu9W6joS9ksRMsTmRc8PJmLOq75d/pt2LzP9lveHYsFb/oubN7HX+5F0Vs1Q+vPbDtzUeMcfbZ+9NnuLnuJO+CH73/PVzfXRQ+rzXjbicXNNe6AX34BO6DIu5vrs0YK3B/FORAtBhthyRnvWC5PJSdklbBJlrlkooQvy1zyuksU5YXONNkt8o5ji2HJu1xUPs0ts9edFPWZ+jibBUGUdM03yyWXj/OWhw7G7745Pfjm+MWzg+Onj9+cJj9/c/r0+ZPDv3tzupt0vO3CMoo0jgR53zWLvBMfeh5QC7u77PXjg+fs8Yvnr48Pnh+zVy/+ltUcIIeV61jeF0Afuvy04uwR+9O/Uvnjg6+ODtmf/gizBSgxb+SC40zmF3ndsV8kv/hVYmH8e6g0BRJ9YSG1F81cOJzysCXzvpMc92Jb5LWCX7V+ePDq8W8mh9zyXBbnbuk3p8eHz16yr3aOXx0eTtbppFAVnImTNGWaeH7dyEXewXzQ8v/pjyws+bIXLftF8vkvAW36mtX/57/1JQNyn3ddXpxzdvMHmC4kdnab1R1nZVN3uNtEyS7yvmNtU1NXhEUxa0Xd1KoBmRei5okDxrKC///IQr0ABEQHx3vLKviLFNZvAEgFwB/SxxjWMe+yAF8GPlbWDe/LNlOEepEvwyrbD+GYqWJez/O6g1N/HUUxE3UpCt5msEmf5cswilWHbXbylqaWWrMndO2d0NTjMlPwZBoiNtNtJ2e8C2s4/njd0XSXfC5qXmrKAau93Moy8yFSnZ4s3yYKYOJE6uiROpUJSPPWaWkEyc9+xrY0LOd5G9aJACTSr1oET5Sx0GTIJ9iqK0ONkCrgqLvs5etnTdlXvE06vup4GwZAcuGIwDao2OX5OltKnhedfSdhtbNgQbV3Va3dwJYoRMdlVjeLbP9B8GC7bhaJ5MsqL/hBVYUPggfxgyB4EG0/CB7YSuqYrrP95/3ilMuwBnJ01BR5xRWlCuZy5+tXLnyLphRzwbMy2y8TXooOzlgcTxhtZVmZiFp0Iq8eKW5ENr2oqqZuWcpaLi9EwYHPoLGweV70VZd3Yh6zqmc5fFjwGg4RVj3Il0tesUeszeuWVb2ImRS8BkJWnOf1GeI5QXVqusnCKNu3M63mLIyIvQhPRPk2yvZFCUtuawXRLDl5+DZRELbOzFb8oOJ51wjJse0DKfOPyVw2i7CQH5ddAyj7Kq/LZvFtXvW8DWF7fCPq7kssGn4ZRfFptn+adI2a1Ye/AgavfN3lsgs/j4O9IIqSd42ow4CmuuIdq/sFl0229+gz4Lb6usBjrJN53eb4GwgobSzkWMrE+WapniJ5ZvF4dlL3VRV3iWIO4y7hhRTw8+1JmeRFwVu1mVUbndvydgiNAOVmYbANv7eDCOk3gb52oeVdjnTepTdtl3d9h4hScNnlop519nfqD/Dqqkuc483nhBUqpur/sIxivuJ03qdl0hRFv+SzLrEvgyB22h/0BUcAshQXXHZCOs1eXXmTC4/UOPwyoOv6NMC01HwdkhSnHJupItsB+9P/ZMF2p0u+6KFr2Cj4XTdY9pLztCS2f5bg4zMjkZn3KExIXvYFB7r7Lsr2620txsR70Xq0PLi/wjKmYcUN8sWtXi41zWVSNDVu8CRfihBp0baqAadEmQg46sRcAOWNkyRR7RBl9Dssuj6vRMvlIWKGFRu8Cc6k+0SLrjAzk/S/fmlmNZvnVasQBPZDoOY0YKJmMgJB50Lyx/QSetaTPuDkDdDADYCwBJyiWsizXJY318gJVhypGbxdNsQvl1zWgksUq0imrG+uE3aUs2V+xtnFzbUEfGJtzlAMgB1H/TgYjuf4g5vr4vzmOq8LzvK6buri5hrYtL7Gxomn4AasnJWiXeayZ/WDZj6XnC2rvjVCX+KuwHAa9CSgQDJWEXhI7GHaifmEugNFZSqeS82vl8lC1KCFELo/dVSamplu/OqKAVGyq2eKRGzcTOYIBUCRAT9lU3FphhXFFrqSV7l41m5//sXeUMp7x/sZyXlwGjS4+4A9+iQxE3/CCAJRF01d98EE4k+A6NNuM1zadYaN/8aR4pueAdPeLG+uZU70FVruZcskr1sO9EDmRpq/+QOimqgtx67pFoBbJs2SUzs/dpIf7u15c3rBEcPhm54BkljNPDgl1Pg7+ZFdjgkDyXWaQAVwkARR9EhJfUXeFecs5BG79GgAaktYqRQIGdfKBV0PiIjuKNwEYy4lB93ZcIlo6vwVUp+wCswi/shCbDF0GF8cpfqthVarsrNisuQ42bqzGB7MJDilAsBwEPU1L7sezMl4BgZjVzOyjrTUqYR3GsKjMcogAdCKGD1SvWs9ZK8aWEFf6+gMVusmFTlBaqJLe7MqceTQGf0aouSl/YJwjIcYqz0/scrEFAAYMWyhvO44HSFx0SxQgZEFRlIaTsSWLqPO9sGjQgeFwwadHt21D+Ex9NpG0qCPX6DyTS1OKx5GVNNgfmTlXOccBDYSll+4PV/0/hCsDseBxNE7Tu0au3Gx+YxG2py+493BUoQW5hj7iwMQxrkM4pHIYBCR3YnA3vhMrbmo86oCUFzwVaFpnIcDzl1xV5+kJNSmFdgODg+UeiU/7bsUHxP8DYo293mbfrcfKqXsXLPU9KYWdMYuQRmoe7ft2mnRPYeRQUuoYgu0HI4DLOFy9uZ1tmWaHyKqbhsIx755QAi8pj5Umal2dUVLPIORIX6antiMjZYzaStR8NBvPHY7Bpl+AgvcySd9vIVhxoAJK7WiHs5q0BgYBQBLmRJgTRlnr4XqlasyoK1FlRLRPq07fsalLombS/3+9UPnYR8OvL29CAtswVJ3UixcNajBW/tx1iXnjWyPxEJ0vE275EKUd2yt8U5eOxu4lM1yTIS+E3XZfAcbby7kItRSD5dPZLMESeNfWbBNlUEkgDd/ZLNgkm7s7rInh0eHx4fAcnzz8snB8SHJ4H/7m8NXhzF78urFS/qXPX5x9M2z5zH79uDxN988Q+RGAHAbxqzN+zkroWpfc922w9uz8ub63c0fmOK9GHDAFYcTBKT8i7wSJWgtWxa+enF09NXB498y1MgDLrdACSPL3AyJspkn2sQ/+5kH20HRiQvurh1hX17n1ceWZ4eEoXBglRxUwFi+DUe4G4+38wD9dYEUiCrsZncL6bK+MQnGoyBJKtF2XBEVHE/oCUv4SpfFGSOezg5sM2WnIyIvikaWLi10GTP8RgRezR+XT/SMNHULzJoLqUNm76DOthguH3U1hY8a/+lfAFkbCrVAMRd1NjQd6DJZ894IHj7XghODB7EzK2YLa9VJmSzzuuZ5nwWSt6iuas0nZGGyS7TFnbyNtTELNKZmLx1ZWRHlB1d2UyIlaXdRq8scowVqwZr6DIasTHeE70MxDkbkMk/2cAfo20wRMDPCoukrDrolJY9plmfL1DSfYJd550Go8XkG5mGF2galZ10yl/kZKPHSLgHFANdyn7KCcLBtZksuUfdaFzypm+/808wII8DyAXWWF3lFPJ8ltDSGUTs71IG7k8qkOJdN3cBs0C/cvI+BSam7DBUqhj9bg1hjEWZEnl1WXqln1faY1JQEmg4HU9qS9kMVq7UBzYkmBvG86ldELrQSiNGGUIxytu8x2YZuTChY3IkwqxSBaQdWEmebNXNmDbEu4Vgo5iabYhd0qwsD9362FzH7uKma3viA1qjFyh7GpGDXKGl4kaaXhY9+IwKsa9xvRMqESd39Wo0votnBzk7o0/b2W2A03tRBRDBub9tRL8iuTUaT4ag0UXBEHuPX4Mk8dm3AXve7IwYm948312BjLG+ui7wCvRGocXhrzgnQo1c5O5OiqsDfoJNwdrLqgUBDpTpVjT0TbPA+XAka9rNLQL2SUyfO9vVXzHh5aGvygZRgI5asy2Up5mRYzi8aQbTt5tpTTC3lzT+34EIAXYLafwKc2zw6CL/ejXU0JI2qflAhtZVlYqS5uU1v4zsD2KPX/lKOCsU5L1w/hbZZ8Ak/BfegwDrIJHqjVGf4jAW6MVScD0+V21G55GUvJH+pBYWFh0VNjzgprd8Gcl+gE6Jdw9717Yf+AZkLl7IpznNRc2XWKUgMLXtGZMybiHneAwuUeXzWLf4b8NknDXai9BZe5PJDz+UhVpgloeqDzXRvpj5LUUXokbMtmmfEhUmuGEQZsEkh1wsCDBTwlMs+l2ToN6BPXnEJ+ASaTGggGvFGI6pvqO/r4pwvclfkvFu+1SXXjhvKhqnWKLi1ABUAnihQYvfv37Q/Dx+/Ojw4PrwC9vzq4Oj48FX05nRXkD18QUTz6ioIQGVgx067m6oq1r7pGVbXDMnNNROFUKY3wK/VsmpkjkiF/kSSV0IapPlLz5IvKxEqqBPcbWQomNmmPAZhwh/Le7nRLQun7m/yRS5Q4y5vrmkzMxDzWCsqXheC9yuYoh++/z1o9nnBLnKW920r1O784fvfKy7vmVrimOXzuQArgL8JcQpvPw9jhqR7cPZeXZmjVQ/MoBPaxS81JiHfEdN0pWa6jBCf7jyMSa6xQgSQnFTtHFQA7FGRKGmXlehCPEbVxMZYLrUCsqny8PM9Y4RjHkVq071Ymb3SZ3l3nsimr8twE+8XoXIG5IEnOWoluubp6xfK+BpZAu9w9oYg228DtbLmsBCdB5puhQbkerfksuyth52xyeTWJBODKWcgAtQcTlBoHM5t0BnWQoK7CHQmG3NuDswjSsl4CgbounbV87doE6xcppELDDeG0Tbstz0KfcOO0szauXLVsFabSKKVJ8ht0CVq/sidTUdsuhDKJ6BugPcA2mNkpFTRHXSGORdt10gwpLVKp9C68+Z8TlrxD6DMz+cyF8W5kL+x3zQY67EpsAJ3yVx5UxJDM7LHgfMUaClurhUMoAepW6ANCm4Yg3W4S9iR8eOh3toHpCSv0Ypj2T2+Em0H8lYC+pzjpgf+mdyUeF2c5zf/A81F4BiEvGeLrCT543naDxI4qTPUuZguypvrZd62nD3c22N7e3sKrsRyfsYMgTOhjVNAkjjap+zaWP+MlveiAniPwI2C1GgxW+QrsegXyI+pl4/GmnoYITmaljFIyIRQvq3yfeZzg7GyXroGy/fKSIkHK6zb1RXyo7iWWy5zSVr5TRp615RPLN6khn6TQl7jejyhd/mJFRlGrPe6GKk31BKiFiN9j3O89sV/4yyC62D9Ft7xfjtgwXb4fvthNK1c+P9P6FcSJEy0y0HB2n7o87oDZIY5ZDMPwVnK8OhaiDp038eooQFMcsypehDYDir4lHLM9qdkI+NuvZ95m8wvqrB+pCTuVOnHWrOn3cbC4LJeB8oZ3uklArbR8+RVxyLhsq9cNLysmRczA/pN7AG943Rkm3GYw3voW3A7TypblGe/7nod30ejMvBXd4T6kQe8rXKLGsZ3aHfXaHeXPUYiqsRmn5aCrV8xj01vaXDPY6si1MwjnB/IPTrMuB5HI8WZqLmmjb74dpSDjIByBU6jA/VGtjFJFEVRjJ3qYEbsKDpGBOSrZD+RoyygPPGJ9gs+wpe99aDzzawa/JlSGruYM9Be8LrDsIh+ZY/Kko8O1SoXcBQ6ZzudEXZacVvhLr39NFEmYe1R52yTgSBjP32aGEMMk3UJWvbgoIx6D8mWvC5BwUyeRSi/WbZJB39YXXNyD173iNyOIcqhu7kGBZXvFYUCUX7aghc0zq1lMVLLQdEEI9fbw9g3sLl4gmdZ9t7T+6jgkq1sHGlyC18McTP/UXljfRL7Ze/DMbusatWvwMa8vLlmxc2/ARuKDmipxgYHnZdV3938G4kcIL2KFtQxrLR+5SjNIDfNyqY/rWCtkwmnmQ0T/UlePgTfjvbcG/r7TPn6WMMocHTKG0PLRp/kx+XHAk14jBB0dzhw3cI7+p5Dro/dXW510+a7CU7uU6wVG2fdZaJ+Eg+5QEkgjpJ14wH5aURvA4Ea7+Gx9fGW3eXsJQp+Atm8FV1PQvyf/pXVDWv74lzFz/zpj6wW7uuiqfpFDe9To6HHbVc3C9T4UOOezj6GAx7oJ2oegViTRMUXyI+RU/zNddkLJM8GK8fqYBcvjS726srXxaLkorSBU4gJoQS7f68HFM5SHOoVjexK934l6pKvri4E/w4+VSQjtRCfUBc8SlmYbEd/tSvQGSE0CnP0tXd7oymC+AXYwo7pvek7UbW4n6SENlutwgRuTmuXkiBSCrr4ctGQAmsdkTn6ZM8R+6gfUC3ayci0jYs+KksVWr5gspVE5SIFhpeZeLLHnay2j8CtZXHzLwvwTJBwICJJ/foLJfpbPk698IRxILcOKij00G4HEgISQJDHilaFAWoD64QsQW6X8KKvCFsO/+7l0cHT5+x33xy++i/s5dHB8wm6vazyeuCReYeD2n090ibO1p+IjgGr61qvsr0YxVRf+rvwxTPFxf/Z7mqmQbAtGJ+vR8wA4/iEPWJafCb72rcO10eC0RA+ciAB9eU6m/T5ih1PL3DjGphjAaj7OGiZbibdsWx7ZlReo8ijp8wolJkap1vIugFAuJpyBBjyvEijPD8qiw3KUWqD29+GswzQOYjBtnmPs2ZgZN44DbeZqR1L3Yosde5GdhFwpU3pek7t7K1A+Jr6APOz8q3r9nGqgm/dXv046/ZqyrrNRifNyppMrT4dvWGSJJG0JeNz3kvuqOJj0C8I3uKr17wLKSxlIOLhMj66l2B0b1fRT3YUhb9KewW6Ioh4C7UGahd1NUnXfC1WvAwfRlZvkgRxEAcR6sVg4xeN8qaxwQBVfgEUl8cezeVJ0cnqt/wjOa0ledWpB5685x8xNO87HSkMq9ca/2RtDgUoeN5FDIR/JOpE0WYQO4hkPkh50p6LOTQ9C9qmb4M04LXkZ6LtJHfYv/G03wPSLdv6LYBXmwF3z6M7IFHxedqV1wMKO4auDkFuc+KEDbDg2GphhXPN+DXRN9XA11+gBO+PecO4OBpVx+feYIwTrud+EKke6RpC/3Z32aub6zPyBelZnV+IMzS6xspEhjwo2hF/+O+/tx6YyHH6fIXPUljtfFFpBSBtimAJNFmFmSaTXn84pW54y8ix0pP81MAqiC193TUyP+MQNvm044tw0DtEkQZ1UwePzEY39X1WzHQv+RkEpjiNhGDdn/swoE8lvfbgkHzRXPBJUFT8sFcclNMTZWOEOXKAHoG5yX2S3Cb9qDvXBiB52/Sl5MM46lLkVXPW86xsih5O2qSQPO/4ITGAYUAF7JbWFZKiytv2eb6goOIcbfcfdsrh+np1Wt4ddJ0Up33HwyCXIt+p8lNIB1KefgziYNjCTicgun5w1qrgjyxU4e+nSHNJdZgFQYyQYeiF6wWkmDca16bhUlMO86LKe2p/7Mg/YKnLyBS3k0NfbGmV+AG4jboMVXmnQ520gz6Y03HgT1R3vOOZiYJR8xsHpbgI4iCI1ZLsUEE7gboGvY+D88+DuLPOyU3dHsOMR4kos02r4YNSNHLZ3gMSLDcGBF/HwXIIxlOIFBuse19lg2p9RX2MIMXtYHsbcljkDq19Br70vFioWCVMX30VB5WwjVngKxEHbSeb+gzAR1bnWf6ub4u+AgNXsK24IGvsQo1Ge7KiH283tAnpZoJ4lfBVB2rNEY8EGOd6dO9/Gd05oQeQp6IdmGbcRna+jEBoWXV85/P7r9NB2/UFn6io4jAEL++BHFBsWJUigE1lKBIHSC2o6lneQ9aMIm9HBALevaDqm8iaqJd959QzNZLu45JnARhJ3p82K4PtBE6yhAO4LkNbYTRVVDIO2iXIEV1S85dV3z5RGW0GoKIBKFOWr4HPIr3FoAMLHgIGCSsmDiwyajvctqXVjU0N432hg8v7ZESYeVP07SxxP+pjRMFmMXNE6pu6ANNqlcGRwzhMHOR+esLneV91wB/j0DXMtgV/wU/7rmtwGjXH87s+r8tnfMHj4LSr2WlX75RgjZBBBJ1WoniPORaoebSw+lMu+by3FGvYTc1f5u2h6st2sZTg2rTMK5e5nfftRJf+KhgEPG3Kj5rs61kan6rtefPdM9gU4aAfXAyjXRxHB5uMSeX/Yy4AdJWg7wSabGLU788KgMIEz5lPOPTVif/vc9z/xY/4MbmEU1rNysaT/c86jdED36SqmD5M1Pc48KsNUoZM1PQSZGwHCR6EJS8E5A1zm/uzjwwipsV5I1YY2TskfxNkz1I0rOYSok8mZeRbPOTVCJyQEPUir0B5De1sIEBYDMjOJDlT9Z1OJtbgkvoMOwrlAjL2+MWzZ0+PQbTQn/K67iv4pIPiUO5QjaLEokuSbcdbKPUFvA65dAOHfgp6BxOSVHnbqV36+FxU5Sb6NzQhgkva15rqbNBH+/HWPyLGOoK8ds137FDKBuIxcGdaJq+T+QUkbnPbcXTaGwxOo3K39mHLUW0y3ZtkRKx+AB6EYGwVN9fsQ/9AOYQonqLkEChGyb/0ikFUCPiLGKINeUN6MNbqHsA839eQagQySZC/CBiCmxpNCGR21856mAQps+mRQO+M8AARjyArH5ZI1LuwBBvhhUiKSqMJWZ8MWVLrNpWhSCeFmukeQF9sVD3uPhykF3QnnwpkaDjfqIEhKnG/flUhQlHXB41CFRESR4+jMgdQB4hw3lBvQYdQ6y8h1RE6sUeDkC0EU6OennG9mSZ4CXCEs7tnzrviPAx286XYDbaVjxSRhSC+XPDuvCnT4OWL18dB/J7zZV6JC4pUjc95XnLZppeBOk53jj8ueZAG+XJZKc/s3XctRM9ot20gHOnfvH7xPIH8tPWZmH8MfS+saB0lqCAhzz5NDbysUdbkGZaxZ9C0Zrtf71lvmkRlXvFwhvwXxlp9Izratjw3dV8TZ4TAYNtzMNkOYsrcRPlxyQvSSQ2mCpNVUru+bz+MtkNjWJyRhpie0qn0WUqf7U6COSwzo1NfYFi9ydwGnigT2dscdvGsbtpOFJkbqBM6kSQzdtKZp1iXemvyGZx06hWOeoEZVoHJ73hd9s67Q3xhG9A5zhDx/Xk+D0FMjy+RHUt1jRkqB3BTBGlgscwxECsx21iFVWSeiSM4B/73wrRsZN117A24S8C4+koFYpmRQqSfTv7b0a8j5EC0IP6O9+sgXqAjrGsEcJ0nFwlkhYsip1XzxQtyIJvB8G2WZQ9nXZLP57zoOE/tz9aJllDUZKGzg2FTx8mitccO2JjgLWCLSS1msAGRwMlkMoOpIzEY88XZku5AzkPD/VyC8J2ax6Z+DPxPSuls9B7Mq4pLbxfPlPk9dbajE/TqgqiHMqQPEVFMZZ3f+TP/eOZ9qyLXmV1b+JydULbSWCcijTG7aOylYsUnyQP0PzB7GnNVQhthGYvYxJ8ZRXwmtoM02MYck4yMZRnZ1RC7hEpLCSctuIxgususNokvlVLJc742sGcqV21i89RCdBBmqoXsnvMm67Crx2a0J6ao57BxmqOijLgBUq0TdBhw7gJbckiCjPAqbfqgQF6W6uvICDdJIiAJVRp0knPR8QXMMsiffLUEtC2DVM0Em7Et6sJNIkrSZop0BaDYUYKcpS1DgmFK4sIx8xhsm5mJO9FVPIX5S3JRujHbFpjNO2XYkZ5bPTQSrVMazIwW6Ak+yJSeXtGTu2sIpHvU0ftU97pWFtpZ8MM//q8gDX74x/8dgJOAoQajiZmDB3cF3l0WgM2lT/PyjAfrGGcLH+5VjbA0WMcWYS01xSN3C5k/IGObW8khFq9m9hAIlMtCyWDL6QciNA0ISPgef9FL6AnfwY/IAKHXGeNLCesIENByK5Q9k02/xBHozQrJdnm275MEdLEfsQKOGU+VXMVikF7anuwr52T3T+vVxGm9ck9rXfXtxGGt9RTADPa2k9nkpqFj29kLP+6ssP4Ov96bKYeG1L6M1vFdB8QKjLL6yFrhQY8kHsFeTmAJRm5aHLFVwMa7BK+WHPIP0T56ic/o4wKP3wqQSg2nhJHtKsEwpHLGwPX7dauar/LO3yAORgERHNMPSmTsEw9q7AC+EJMhth/6x6w+GihvtDJ+tLEeQITIWg+RFRKP2VZ0rWPZ1B96zttPHa2qGPn5Z2E/k1/RRDvOxgi2Q42Ts8BSasM/RvF7/jEVt5L6ip9xdFWNgQU2TdtJs/yUlQzUuONVAgYlcPxTVEjZl1TCXfXxUFmGolvY2ZViZ1XLkGQIN92YMMAQR87I8NKIR+MFgEPKzPkBpIL3E3AphsNbhJO7zkel1PQ3vE+HR8vtCsJLijWzj+g6dJtYY5cCGnud10r3D2RhvGWG8OqVntooR/RtHftsH+6BItt3to0vuNzGLSguYcxgvR0yDfc7QKcaUufp1KdKoK0eDhfd09LzVbPZKQbvYdAhnDbZ/vQppNiDTUiGdw1s6PRHU4qnU41E2AcSj4F/iEqwMcxFjXmbTNImHWK+1i75oMm5JbWT2i3Kac24r2HI0zCnh7KLot5NK5SB683272QMqdKO5G2wHeresqyoQIOADi1E3NQEEzovJW9bYIe9Ct5JC45w+mtRTTnBxaVowbuo9FtZk6bboxkdXyzbzBYjFz70QF26WavB3ZR+3Yu60NhbHPw6pqfwODGzGzsTHenvnQlRi22wmPMVAFKuog6dMPpiR/LVYACzCkl2P+yYXOLBOh7v0QZS2Tf1TvuhAnbYST2uaZWKqHU3u21GneoCdXOSz1NeAUNE0asZr9aEoWDmmWTJEUzYIrgYyA/PgiDFR6MQsPt/ipQDtgfxuShLXutVB4csO81rvHiIqAJl6/EI/tRB/Y73weDsvc/5a6KL3XNXR6TqMFEqoR9RWXJMh2aq/nfVJPDnnc7iMX1Kq49RPLwZCoqrVEQwI+Z+n6lmjk0iSr9vNTwdzg7z55XQ6pfWLeHPmeN+/9cYTxdj3Pa74cVVMa8fQ25okwmfrtPS+eKVJ3MqfAAlh8sApMrmke03/YUU0nWRx/Fd4m+jykXj2r2SDkdr9wQ6D4NmcDabDTuBhObb2lBje2qZN4CZkIbIUZ7ilSmDg2gTIzPVMb5fx4rXGhwzTnYIG0lpUkQ8UEnbTUZ4m9mFnDbbnFU314gWXmDPBKo4TN69cmJlkBPLeCIYXlohqjtwHfxlmBTKOaKC3daxCU007aIA5GcF+OH7f4J8VoPrDPwYf3CdyrQvlWr+5B09YzN+XBAi4aXeaqnSwT5Wz3Hd1F+DW7f+8Fw981hfaaG/HKpnvfoUppYaWNHuCHdbQDJ3uNwC7raA33ixxfpEzffgYgyMcJ44L2BKsfwOJi7XB6bKYeUgzmO93wE/IMt/C9EILSbWUEgBTr8Q1LMx1YgNSXY8TSfIyBh7xmHK44xq2hPFRKQqBWDVfACfkz87TYbPSrXZ/XMkKECavmtqzVLN6xj4Ts+N9E4Gy/gJ8U50wTbVVTsBWzNsEI3acFHz2meF7B4bURaVlcDVBA0FDyzy1/BpSkancYYgdqoNh8nhneQowG+YxwNR8mlzxDJvHQpsmtWZIIatxuiFFdsC0PK4uhcci20Mw2XjQSFoJw7IB0y0heSd5cZulRw90jShKiPnupd0/oal9tswF43oNNL03sWlOlN5pLWrhitTn/GaS0R0x6wNiD1KI13j+5pSR9c6afTwZofXsKcrjokfz26u65trCakf66KRHPI75EVH2RUp1ysUVZCTrd7ctGTvXDILvnv09NnTY/am3H70V7txQE/Bdr0dPNK6PKtnQ9U4nvGqmfGUmlC5Isaf+saYXJ6h+0HspydR+6Bw03JgvSC+FGVaJC3HiwfBxoE7Ej+i9yZgqXqsm8WGfiZd6CjHAUSImrXWd3IlzlcnCeOb+k1NFljzdRtMwNt+BdKDYqgUHAYbvFcKybn8tudhAUldh1esLTKVemWJiZNCHN234BsFN09R9JuDbXWz8PEFvDUuuIRJoxeTSWj8oDhv+i/AIDWafJhiiKRUTfv5p7fg7kwVsTDI+TKdTEYqvStMg8447qQa3/bXaNvMv+RzTsG9JnpGd6QAy2Tijd69+7GYSig4vUY6CIqyOm7AZfectJOlOR2IrsVdX9yZ7EmpGGCOAbPXGXbnfpO8hhhv8CFGh2eUs+hVELO2Xy6l8D+bd05Ik65i8UAPZQrpcOyw8AO8054tqiqM0TSTQWT21BBtQm7amPfGzfsSlHvio/b4QBVXpidkBqhFP3HUqZm9GZy26jd98rF34AWIwa2Bh8/Btpl35cfBUcaHMnoQVFB7dow8U3T+EiuoI/FRx7T+qgRcW3hKwPXbJ8nADjZEt/gsCzCGPwBzILB8qX4N4fvm7bc9B4hHH+0mTXWc9jQdMPNydWVBUEuzjZfGHZ9A42/h3rhUqyVxlFoBPNPONkOSEeLQZopyqIwTG4LuTE4qvDHMIKeNYtRwAqobSCNWDJK/En6axdaLmzqek7cToomwvnFuEROvCTfqDTwffa7aMtx3ZZ77SYPubwmqh6DzW2LIMRwCZ8inv+OwexOkikeonx3LsjsQbu99WEpecHDkGV5hwJx7IcNollDqI+OuOJlizD9/3KgdvDwRdkQPGVC0gyAtvT78vTFtyh2gdMGoWcl0q/Q4DNA65wtRmzJunK6S9rEAEuthSjRwRmyF/Fphlp1LkoFARYnIllLPMw2BHw4MYpA0ZbqEfrz+gCJ307dWe0SgwLWH+AMZOf0wMw52b4IoWTbLMLq6Cl7p/JcAi55wn+RT9SFXAAeOdMsRVC7C+F7x0zek2JxFI76DjVMLgEy0o/YpCCYImZukDN14McunUpUaRU+rLujDZFeYEMER4UFbBP+TvoiyAnt3PUwlff3kREqOmnvI9ysEnSxDNng3KyHlwvYyVNmU98O3yw0vUf6yx8iGZBik/bmFsozWyMNctUQkobsLhcTf5SWGSRVvYW3VdtJHvVQIPrpOxyVCnwBmbDpSSWzGJMomW7Dy34YZ2kgatTQ7fKvojR6VtxVLzUyBixdShUwCQ+nU1qQHvz5RrumQPb0pYixrILsPXb47zcOPTuzg3YgJDtMYUD+0DpIiAe5HhqbP8x4KKQVVvgoffhEbZdWX6jflpQaviHu4s5GSiFRCCooGKG5++hTSKqV7rmuHBdMqae073/hnVUq2AH0Bc3BNRqogDc4bKf6hqbscwjLx+wXcYFw33wWpGbD7ZSHqIH34hfcqXwXpl19oAJr6t/zjk+a7OnUC1ax+5fJAyua7b5a2+Z0vYnyHdczb7S/i3zQLDn0d1mX65RfrE8y5oPSvGilr/x7w6QAfWka8DdzsIQvuywZzaY5BpmwRpCrcyiD1ynBn6zA1SD2B6am641ye8S7+h6bmGa/ULebPmxKTHXwFuCHqs8cVrMErXgB0pjFeQVidguZxvsQYGLj+AF88Lf2iTa0+QChUtsj21SDDRVJg8/9lB4BIumYZ/fzh3t4uPp1zcXbeDVuqmrZTrRXUr/LqHPVDtyya8KX1hB5G8hoCsi4tGwQHLFxTvNabC9TeeUcxRMpWcpq3XN2j+wBcaFHhf3NN+bIkX0qBF9yrO02gD5UnEoV01dUsaZHrnjkZ/OnNt31mb3bAN5+myr6P7nqkhzYqaNRIUySi0SRn1OlAO63mdaOS+lbd9NaW/rlRP63ET5Vk0r3uYkLLcS8XrDmvOfg43+pTRUncKKiUjk+w4DkcAVxJObO6ZOd4BBUZRdBp+cgKCRGEFGqzVOfBDk7yogRZNqaJvrpSn0GHp50NjPr6WLG1kLqkqYcdKr4Yu3MYYMcsa5pxIB+24uXYoabaHGwv43YUZz1oAHP1RFOlQXYaFEYZ5db5uZiYm7fOlQ4qrfuUO62rjHdb9ZwplGQyWZ/8dfQ5psuClVHx+9Hd6HQrBlH+NpwUG6QVYWimEw0ej7HEC+KbwBQbyn6Pxk06tMnmJxZSN/faVCRCfM/ccI+QHJqscG6iIfTmCe4E6upqq7QlpkDUCYsGw1dWIuqh6bVld3LgbyeaBUHhEEIuqGE3CxQ0SkmslL8iLZl2aQUaePv0urGjpkMVMUoXLJvoUVpE9Yz4oYpRXgC3zeENjK65E7yuXSWE2agqpHcwdxQ8aOJ8PX8PC7CK+Z2uawOBaQg6q4Iz1wMALVAqmBVbdiJb73TLb2THgfIHX39hQhlpmWj7pQ4qTd4K6PegMghoLxx1Kd65Tvdh+m5z0QogHnhK1mh8C2JQPTyMF/kqVZdLIHOaGmnTnVMUsM6bqsRgCFFVeDWre5IaO+9T6Bv4wqFRccDywdL2HJ1bTGiV44M/YPZBudh5jtvaWd7csH0bAQRerg3itvtY8fQy2NnRrDToURweOvhPwdqjkppmKCZN8SCxJwF5azI2YzfgHIWAGg9JEvPZzHezTCfrK6dQjSiK/KYdsVXKpd/EP5CPhJEV00t1wpFSCm5SJQ8MuGwl7yX41qh85Cp5LvEK8F7mXZej083NH/BSHdUU4+oWFGgSM2XbRL2cFVyXi1kranC3hu8PdBwJgDFMnD7Q7CoHKsMPkzr5knAOLz2BC8eXkB6D9nJbSLHs4ote30dO9cwsrLNLw0qrO8Lu1AH7jB+CgESL+sKfF1ozjJnyuUpt3H5su5t/XnAWth8q0fH/ushha//w/T9FrP7h+9/n+lojFQfbsrwHsV1x96nhI2Defm55doe92FLDx99k+dWNOZfeWgsxOK0AWHwBalg3sprK2Ghq3YyvpXeuIRMXcNYi6+uZX+8xo6CC1PoXrchyBja0ey1lAwmzQTGhhjsLiqavu/DnUZBOjno2eKt8zwuBKTpQm6IDamMWRGnwc2uW0YC9Pjw6fAyWf9v/9oM39devXjxjwSIXdZA82KYWjc092g4JOd3FAZOL9iKgr2B3AXcCrasxd9YpnLq6Yhf3sf/5+wJzVZJiUukoqLlAbYtoOESJN64bv4c38k092z2LnUhuBzTsieLEItOCCiogOenWlmgIAm4mH8hNopzw8h7im+MLQRIF2OPXg7ZtoHx2KUCSg6ZSRV1Eub4LS8k2rb/wthvfc70ZLp0WwIvX1zPuYr+bgFMRyK80fbJpI2aJJrJXVzYE0/PvQzUiLPpxAoZG7eRrkDEdtj4bvhhbFnTwlQMHEeqrK9aZ5AvBdri9XfcLLhvjW6ym2Sg1VVwdOCAqLLUavXTiPkOt8vQmkA6rWKFbaqEKglS91FcAp0FguAfZLFPCebD8wIWMwezSd44Zus60Hyrd4hrNk7GyyQznTHdy0fMUJh/boBqkF063tlwSPaYHUayYjPSX+oZYpbzNLouKp0XFDyqed42QkPQ3XwpnvpZCXRXjx/vp6wuVgI9frQnHeJzlra442oZKk+5JulB0a+sOXYdunIxd1Dotm5o63SN2ALdnmkEr6DM0AapIrlCvq5s4ZHeXPacLBCTkBIbwFbx+5Yfvf+/epIlpWVp1VYqr9ZrjPSL+bZCkOEcfDTtTrtbeFtiCe1CNOUBdHDm6hci1GNi6nmXINxtvvqFk/SmqfmCI0BEApAOaRFSbKUVObFgKtRBarwcy30C1d3V18jY2gkcaOmKzsxoqMRkSx3EidZ0q9gK4DVciRiODzcBOZaatDEY/ijazprCnBpF/Yx8hUyz4Zhkyr2iG0Z3S6Uh7fTaDjWqbnjbVebzIMF2NzTt07PPPLEXeuAan4Lx3UhKBn/HNNfhQ4yX15iJL9khdIww2Gc5K0bH2gajghsZWXSMEkJiGjN38VqwgbcJPmdPBXu5IDTo3J8CVknqPOddtkWJ6zuubf4GzA7w0H4E8oDMu0QWOcB0k7NiczUXV0eW3hFrOVZOYquVZvqS9oTAPTcOQWf8XdOmhOmvyjlO8Yybaxup+Vjbdi2gbNGrgNIr2ef48XEVsxhQfA59ZylYmcNIPmowvoYvXKDoG7XkDciioXdSbBS9Fv4CLWkjNP3RyPAdp17kqE7qmLbWCRZSKGFk/k9Un3UkDkegOWwK63r7i7a6dzFmdfbG3t2ddqvybaFbxJV7txdtUJuoXEgSMk0vBFagTc0PVpeZQYuVtnsKV1PgrRiGdQzNKoAgCfSluYG6y8W2Uq3vYKL15UkbKwSRNJLievqVUp3gaZMh1bzlFvUQL7B/yjG7v0eRyjn1/kVo5ZfQSjVOXbOSLQVpaZS5cZ+CA6WcLM6jE2OrTWS7af8BBAYHibUrCs8aGk7exHbn+plcTIjGNVcu7I5agjPVVB4bvnSbktirRc+8F8RZdYt8Z+r7S6KQdp29Zl8GOhODYyf047ceAxc1ljwOZ1r2v++6duIttBTGk8PKu6bprLyj54z64R4oqp8zYrrgyyhA3wghu1EB6rK6Y9lL1u8y98ngYYu7M84DQ7gAQgc9bSHxBWIWdQEbubB8i9hHvSAAzblk8AYYV4maVJxOkWdqi0KKrK0200QVqACWoa6u+hBuPoLRSillgljQ5kNhyqGNyQvTguge4DEUH6kkJh4pdHGlulZ8gQ3cH2gzNmqQnv1/MTTBlxrxHbM3IEAk4+SmWyEGOgkn9MpKBHUIirWvWuZ58/TGVcRB5GNczLuDooklNrdHV1TjDKtHboX8BEfWJ9VpPatS9aSIkpeBlPXAancmaHas01alGaRfepn6MvJqGkEqMIFRNTMNIsUS8/SpvveBcY0a1VVCCmiIVsVfKO9amLKTG7DKml7H+7DaCu9juc6WHvLqi8Yh5lilUN72tfoy6X1dyWiG2Y6KVtsu7vp1sxj1UDuGdykpCbbm2hOUAHUBlv3CzK5i5GwwUwz1tL09r/OpkgvNmDzQFo9mbsWO3jK16oimrKrmBddWe8H7hfUiOp64qaVPz8xsnB6AiH14tw39jsKdOIyL5QvBxqn1TmCKA3HZXRsc1EQaqaIhyGSVqZyqsY9WveUOtv91o+8Hm6HYEZ6G2BkODyVeLt6UXj9bDmfxh7iNsepRoAwOm7WZxE/+ZTnU2TTtHOq3VOaQG70RR8UE/hBfBdshtth76QDdwutksNNV5clrZzBXm8Au5n8RocsaGaWlUwYmlAtEIrFNGCAt5Ag++SXZTbXRiGvg20PG/js05D48gSuiUo7snb97svt1VqstN/eCBrgJDuE6lAfthAYktvDp6TjfiozruLYRUfh3rX+4y3wqHF6CiH3E/0s+jHnckPhz1o1nkw2xJm2EFZFSF77UUZJf3DvrBiQB3PUpBZ4KLTrH5hJ4FU0p2uFVhAIXnILHUxnR1VVMjwSdvedrksky+k6LjoHVRPJ+XP2syFZTPIjqJas3W+5W2A8Hb7VsqKNr3K7DmQLA+xc446eZ0uGJ/gYFUjlJOv4tF0dQcjx8gs0FccvSCuOBpke0PouJoZBLCb3pZCOAZhleH0Z1YE1eHhRvu2KoxUh1upaKYiN/yj8+DKNbKLYBCs8N0tZw2wCnSbgd1rOm9HpNuI4hNabrlmtIhk77tluGqW8QSVNNdXRVKIandESdhjEfFT/beuoBT8Bl1pmyB6F+igrliCtB6a6UF1eAMbQKOxklnRIC27h3XaKuTLaLNToLHrw4Pjg+DWFkXgzh4+vz14Sv48c3LJ/TpyeHRIf0Aw8VbyhajLNuNLCXICCokRS+H+qrWQpv9sHB8IVqAByZODS/xY9oA9CnIVPdmcpQVkdbytvWIL6noGvJnrGmH7O4ydMwGjV95c11UvC4gSRldb+7r8WMyoLfGgg6uCcqSa5WAdc1Xk4uL9+pSVtkzcOS5x/oqm/i4Na9C5ljPR4t7QPA4E3nr8t1n5T5hotUsv3z9jHQNrjdlaAkOYc0peGa9QHEuPTHECW6eNHvXxZqtLYPy5kxwqJujk1GjcDU30+3cTvnGQ3Y1aNFaOWYteN1jcvVV1/Mq1V5jMA4zKMwWwdOHezSl8GMaIjLQ0bTaUXpTMiRspAi7rQfMVmVnquT96jFcOHArNdP+Lenne3vraAMsw14/H/T6Zw3hF5uHoITae8FPphYLybCbX27uRllKNUKRQS+4o1tVSQX/jPr93Fkh25P2iAZHVtUbhvu7VBPRskD105CC4gHipCy+FUAwGW8A7hf3QB9FaIa0AlxGn/G6V6SkHbX9xZ1tQ1I4CtHVjdtoUrtT9SHoLcMwLYAerA3GjzYD9Pktg9VBxWa4Jnr/R4NkmxjD9Kt7TJKjNFFA2Tc+ck6FM/9UVEWdQP/udEX1+1NRlvEw/kK0ZdzRX4K6TG1gYlE+fQcTK3GvbTPu4j/Cvsn2CS4gmpAggFYgLKK/wGa6+4RX7JyHACBnPm8Wumt6sYGQ3y6KmvbR/0/zJuDyTAlPNYDKe+qV+uBAo8q6F9uqvEvp+G7gWJn70/E1iLrv3V32EsPB0KMUbr8EX17gCllqbR9woRF5AGMmPbgASXNNvuXeiTIre2u/w67UBTttekkbBl0iUmtMoX8vff/bW20ujq+uXmSVxzSFm+nTS20KVJ5hA4maxhZD5rhYXRUe+3dj6TXW51MKARh47x6Fqqr3ZIY30br4L8SBqNqwehLc9DNwM6h4LiHHctNDxO5C1IA6gus0W9CMCidXYYC+B8fkTVAmSYIfl463lcV0UZE11xj22M7P7Ww5zVM6tBEiVsK48B4515qrrqJYKeDWa7SzR48+W3/2fwFxCVMsU78AAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/requete.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACpVS226jMBB971fMy0phtY6AdrsSlvZfJngglozHGpuEtOq/V4SEEJqttC88eOZcOGe2NUuIKmJ/oBbFELxDh9JaXx1QNkqResk0BDTG+nZ++51pQGdbryK5pmocDSomlKThaE3aV531mz+veRh+QY2u3hR5/gMUlPATbrxZpp8AjI3B4alqxRoNLYY7ZT6QNI6PFfaJNXw8beNBkU+URqv/xpY312rHKXE3j54zDTsWQ3KdFGGAyM6ai7lxmq3E9uUtmlxDwz6paN/oQptU8bqGhDvENIrcSz1aPxM02Fl3ulAEdrYmVbOh7KFAuchDHQVDhf503JPQmf1LlduINlpSrXAfCP5eH0Z1R0NVaOisV1Njs0MOybKPi3THZX2GTKrjZ502LE9jIsL6MdG6pmk7CLdCMVr23xZbzIiddfhgV6xRibrgMI1hur7zsepwUDX7RD5B0ciacnY/3sbq/ssMcpjTmURNgneo2bFc26EhLf/msmbuLuC/utuhN4T98oi+OvoE6nKEm78DAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/sauvegarde.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/sauvegarde.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACqVW227bMAx971fwZUA8RIHjdkVnA/sXWaJtDbIkSHIuC/rvgyw7sRMnwbqXFKkknkOeQzIbpq1xxDErjHdwgpbaWqh8R+2KECRvSQGGci5Uff7fj6QAKkWtiENZ5ZXEA3GeWl/AXnDf5K1Qq58fqTmsgVHJVts0/QYEMvgOl7hJUrwAcOGMpMe8toIXUFMzQ9Y7tJXU+5x2Xhfw+bJxjKDy6BFOD95mF9ak1N7r9nz0mhRQasvRjidbcwCnpeADuXCaXIE12aU0aQGVVp448QeHsJ5s3yd0yd5Sk1N13Ddo8SqUmUWKR053loWU+sAVbYU8DqGNloIhYZpjsgicPQXW5W/stX1csFYoEvVL5y9vKx4kL6AXvkcMH6MnhMfW5Sy8sQX87pwX1ZEwrTwqnztDGZIS/R5R3XKIsKXuvFZuDeELZV5o5Z6iL4di1GOtrcCF/K3gxGNrJPWhwLJrlcstGqR+FQxHKuHXoSwtPayCp4OP15BlqTkka9hWNknmuK+3uHC6w0wK19c0/CXOHyXmSissJuYYGy8tHki3DdLRA2lQ1I3Pe3Z3OidCbhh1AXgq17SHrwsbK0OWs1C6hdNd/y1YSqhKj0afGzkkEu/sBMcovtJ9jR523oWMNtdWieWa0fiy7B//IruDTW11Z5CwhrZm8PJIcH4WEpwyfNLN92Lcs1mtAhtHhevdGGG20SafL5v5AhjukRgcfk0eBl/k20VRjdW1ReeEVg/HzEXiUki6cHdRm+DuYX6E6l+HhKkMV+srSyCFdA7KPZyCqbUdPYQHPxs/8RqfGe+xKHSH1gvnsEW1tEZHHuNSklj52T6NYVp0jtZTx0N6Tu/5oKcGLetIKTX7yrSn8fl/TPs5yEyYKcRN7GF2hWZ7e+9/N7ynu+aa5XmmNYLzsD3iHr+3wIctbykXnRto2UHmvxggRAr3CAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/scripts.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/scripts.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/ps-sqlite.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACnVRy04CMRTdT+I/HCcuWoXiVia4c0k00R3BZKAXqBlb7EMMMB/kd/hjZtoZdEzsok3u47yaB0dw3qqlz4tsabTzeHicGhkqcpiAMY7JLQ4ZkJqvp5amHabllvEBPH34fq3IAEs+WI37xQstvVhZoj2xBgmQtFJa2ae4x5QcoFILqipyPHI1R63AErDYlM0Q5/Aba3a4s9ZYlqdtyLCt1Fv4+nTYmmCRXykZ+ZvTAjjykeWPFiFEx1vzdqcexIe0pbVy3pKNm0mxV0b3FZ6PnmflcD9vruvhzXB+eTESnlzDx3E8doH94yElDaXfy0pJggk/fjDue+mQOjO/JPWkt3NjpL+bCSHa0jwNpFDGULLptxGtI2qUfKgzoOZFVnPGi7PsG4S17eglAgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/registre.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACk1SS47bMAzd5xSEVi3gyQHUVdukmAJJkYHTdq2RGYSALDoilRQoCvQ49Tl8sUJyPrPSEx/Jx9+u3XKXA8qywwNFSnv8pSjvjHsaEg8spoHfCwAlTWjN9BfuZs9Ri/MbK3QIu/apfdl83a9NAz0r5mTND0xCHAvdvmxI0TQLgPNsvdOmgc6VfCtXPMDlOfpjfU0Dwp6wOLTsaRp1GmseQa/EcXsVm9+70I1+5hK5jmdKHCP2GPVBfuZ+YHFRxZoHBuxfXTrlaZQq1IVgzSd6DcR6nP6dckl/7WJVuHufGQ7kj4S1aupzQHyw1TCNCAPnBAEFFEVniUA9qSsliTVfONbqZDZPIwoMLoFHVbwJ1030Q0BFsWbPWVFq0sM9WjgqdCQDR3otu65SA18wyRFL4buC24JNAxeKHV/Emp8zKAohWbP8tt6bBgJ6zeUYttyVAVz/LeaA1mzmH0j5ApVRTuO876vj2ieaE9x8UWEar9ZyBCxCmKxZzaCcjSZ3dlSqC+QxerTmCmrqniMH0iOdMlrzPVZ5EJ9oUHg014C4KEBR1IVQxwyRoJvGAWPnokcoF50ilstIZwKMENi7UOf+rDpsSBQjpqVZ/Hn/YfEfU/pkXUADAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACpVVUY7bNhD99ykG/GoBrQ+g/SjaRQIs4DbJett/rjT2EpCHzAxptBsEyDVygyofvQRvkpMUQ1GykmwL5MsmRc578+bN0CRBkMiui+Z683r/q+/TgLLt8eDI8T3+GVF+MA/skxsGT2KadxuA6CJja35ZtoHz2KWQR86jmGYD4Ciyb80NCsQSBXqEA1L+FBkF9m92QJ8/fLRn65AiBCuQx5hHQGI8OokaCd4mSz0MmBiCPSLI5w8fUSIckE95RPAJ3iaE1/ur/Zvd7f2L5YBlzp9iHrdwhxJtYny6GlD0gjuSn5fXkAiW7GCwTiSP4DoHgmwhsA9ed3oE8umMNoFNut09WkfQPVo+4gkpbkvW0ac4A3Jr7n2KwPPaNOX7bcGfv05seLldv954Ojg+6bG6A8r3Hb2/0C2SdhgjwuAkIvwEO1Wq6D3x7/OohYzuXEiCpBDYnfJ4oVvD/05rpJUm32DsPX0HxJJ9axZhTAPW9bgS6lU6s2MYLDxYQUBVLTBSz4pe4XpLAolqJYbh4ie1U0HrfHAa76b8aiLlqmlmnZckK4elGPuJNrLiXbIXxRxwXcQNlN37qQf2eqD0g2lgwC4mxj2mAVtTVyC6NA0cXPdY2L2c/kx9MgxO3IOev/EUkdJlS2nP/392vR5Zcys+f8j/nLRrIhBCwFRbqahSSWsX3C6mh+BTUaYWCnl7ka41peXLQl1fsw+MIngVrKoqW9NMp+/wkASxNTsEsmd3tFH9Z4H1Qx5h0A7vuvy3TF3zVZSq5EskLFru7BcVLQNCk9SMeifBkyoxsZo8qUNhCqS++c3Tq3RGjlOsYqUyZEqEkKos6h6OCG25SPOl5/Gfv7uFuzyiiP0Ln+YhNXtX4orsRI48vejYKcRsZj2mHndy8fUavIGTdQLiaRk8l8o/QyyPCgDtpDl1DieDdJ4E+Ty3I3m6w+iK2t9JZRX4f5mwxs9jlXduHG3//4aYyNWGuT0FL7UndijrgVcHtECwXIKUVyHo65PHHilOBff1RVk4DUkqH5u6RGX2qrO/CP7VpNMg05MU2bqYR9nCH3otaD2eyhtUxkUET8cB49Zs3v94vfkXoOimYFQHAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/brouillons.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/concepteur-table.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACmVUzW4bOQy++ykInlp41nB6nEUaFIa7m62TNHVToEdFQzsKNNRUP0aQRYFc+wi99bTYeYK977xJnmQhaX5c7Gk4FEVS3/eR77cXpgqa3KKinWJlP9KDJ/cCqVJeGf6lMsxEDgv4cwZgwsEqW+KFqdROkQVNDl4tl9BYqlX3tyUHWu05XfDKWyqx+5ZTYQGNFjvDVYnv/x8+AxDSB6GVI1vim9HGAogt7ZXzNp6spx8sQDAHnS5kAwtwoWmsqqNzO5gpvyV5J+w+HnwYTNAit4AF3JtgWegS/8gGbK83WMBBaArWlfgpG6BV1/Ytq4rYK08lnidrpwR7LIBNOJDWVOKbexM8WQhMY6H0LXFz/OtKPILCkSYZUStx27W9zUftLmDlrYbGBAsilyjgQtxnTyzWaLGnRQZWVVTi21dgAlQm3GoCqZXMsfXA5b//pJzzZfZf3mw20dd9k3ei6StlkKP7OijvjxrKAUdMpcrS8E7ZWqSnMJy+hokTwPkLPj09PYEzQEneDwBBGf8d4JznOAjk5RzhDDbkMr/knDLsgBikcFJUBO756btoGq2+BGK/gNWd+BL6nODIisikqrqWwHVtI2zX1jEwQ+Q9ceTxqulam/pNuU2w7vnpLywGnGhQv0xBqYP+ctKelJHKRO2ERtf2TFjyysYcmwE2fn76Tg/K+chYcOBMcCDJ99JKglpgAZZ0GDQzKHlMO0ieXAZ5hPVmUN0Qkq5ACROyRycuZ/Nka8U/z9pj1E6m/zFyXh9hAOIg2EOkYOC2B/VWcFogcT5He5IMJ5AnjIA87MhGbUQEDO81eTjDAqTQMugI3CpZXUuDvrwVij25Mi4oALy8+pi0iyWukqik0bEu0IPaUxqNPNG5RwC8uTy/vlmP8fkUelKqrr3vfoyxq9/Xq3eY+OvjEh2uIRkZFC6+ThrOOy9iogV4cat7pgDw7dWH9flvl/Bu/XmsaSbVHZTRuc3pcTGP1F0LXeut4H1cnQucAXz9GYQSV9Od7fVGJVEqTsKPS4qrOB2PEBjY1Lc2atTH4a8ITqD7ASfLJSyXy15W8o5qUeJ53RjnVNwbVRyycTeDTupttLHCJ0hnX1/+OvsPocyanlYGAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/edition-donnees.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/index.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/maintenance.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/proprietes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACn1VwW4jNwy9+ysInbLowB+gPW3dAC2QpLtxsHdFQ9taaKSJKLneFAVy7Sfk1lNRf0HumT/JlyxIje1JdtGLR6Io8unxkf64vIxt8UjzFlcuuHSDu4x0phLaDSa7QdXAnzOA7HJCra4n5ttYcgwTW4LWBAKPQHYz7DujGugwlP9zeXn4VzUzANz13lmTHUe8ih1BiwTZ3HqkBraFf11ocQeYoR321mOwGyyJGggHdxt9DAGJfTI/BJafLuQk3n7BTE3N3hkXGsjY9ezokeDWEBKYnA2jQprDBdpcEgJh8TgXiBJRK2EIhn/gSFFSDRjXogBvDiggFlgls+4wZGgFimoml6asSPzY8+tJq9/rQjVgDZGwTj3ajAm8qTbOaC2GTK9O+RHVzNTHfB6y40yXMQPK+kB2QiLh+vy4hjTs18W74b+EcDa/Or95V9/9tUfS6oY/0L48PFYyVVPLo9WNVEk1sHX4h1afi2ykWlr9xh/2TW69Ziy/TIsnCbzDsvtOJEoKW8WgjqxqtRiLrBqgO6+V8DrCFCRaCS7O+bXHz4JpWw57waOVoBtNNwdoU11JTCpJK+KNgFy8wSA+W6n80jhyRHjP2s7fS2TOFSu2BKaRA9gN3oMp0EUXCEoQJCd6q+TkxoXD8sMbDImVdcxSL2FYxJJEGKMdMIBlm3RbjarVB/4gRGtLShjseP201+q0Vs3kgKYnXAiBrJV8Dlt2GoUyA+hNYgTlaD1ZVG1Lrcaqk91gZ0irZR0RNUBOMdwV1OrCUUbwrnN52COYsoM+YecwHdocNPRp2Fsn5TBv+elNyg79qzfwSMnGec/dz2VnacSS+akfVisnqqwG6TLv1iLBGdRyaHU97NviEhPV+zK9xv5p2FPx2WQO7rZGOnQGkHA0S4CDS4uvYIunjb3DdMUdsZAlCy3ETlqD90tuhtNRHTchdmKSNhLHYV8bZzTzgDyYD1mucVUIRaW9Y3mtCjHVvalJzdatTcYioiYTqKbGXPmH8PLwaKA38pDjHB4VvcWUuVF4LNKpm8F578jxIIGzbUFwYWu8a2WMdvIfBeaWMOQ6lKw3Wxltv5qSeYz/bKTuVVQuwfMTnIecGLcGGvYeLU/VgPWIemP5pB32vWfKnp9gkZP/aQF6JHQk+Hhyab68OWXynp9g+NtuTA8aEuZYEveo3ZiuP/6xxSR0abV8haP+Fb48PE58RkbPp7cW3t0VvIeeg9tNdOQSWDyJCt6zXk6P/GFkKQtSroVx1MfAdM/V7K9372ffAMWRzYAJCAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/recherche.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/requete.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACnVTS24bMQzd+xSEVgkw8AGUReG6aBEgKdwkzbZQNbRNRCNNKMlIUxTINXKBotN1bzA3yUkKzs92P6uhOCL13uPj6voylNlhnJe4Jk98gw8J44mKJu9wY7hEVcDXGUCixKjV9WG+Qp8PUwzOwGcT8eXpuypmAPhQO7ImUfBaLUNNCOjB0cYj1IbBvTw9L1bnUCLsH5TT9YcLSgh6bAiMMSHkRI6i+ewQavSl8UkuWGlcwH0mYFy79kdCiMFDiewJGdommQQ746hsm3kHLIbMFrV6baIQKTEm8gPOt2S3UnYEShUC2IbMxFqtxrAjCnYbKEp+2QfgENb/7jID2CHTmpC1um2bPpxYwMnqavHuciFk7N0nu0V7dyovhKpmjFGqllMsYs4fqe4p7cdwNBNVgGHGJOkFc/szdTkf8g6dQ63eD9GfOEusDLPZoFYrbpvacCfQQFnQDjNVxcBpnPTAqz+KAiO9sbYnMLhiOoyuqc0Go1bdRxUQM2sVs4BmrGpnrFC5GsNDsfGBYjI+qQLIJ2QOVZ2PXHuYBw0m2+yncv/y9GzELm0DbWOZUu+WhFyRx+NGfbJt9vTlwu6IuoZw12ntb6cb/Zx98DDc7VrMAIwPlXGi6oUZ//0tIUTaeONkS+JUEuEMbPCJ218OH8HkGGland7rk7NEgA1T+rJ3VzLUOeGm+8o+ZBaobzKP4OwWK9ovh3CmErU69yXdZ3z8r+XnqgD0y5A5avXRHy06xiQWllWKc7gQ9QeDAiZYI1fI8ErNvp2ezX4DL0bSE6oEAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/sauvegarde.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/scripts.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAAClVU227jNhB971fYxILhrCaK7MR5oD3RFxT9AIUFvAltZeGQhEhuG0T+94KiqHRfpOHMOWc4F2l9iuYlvFkjDGr4ZPbHT/0SGFH4cNqeVvpfZ4fgOWfRvOrTm9GvbF2C7/Y1XnSbX/UMJS1AsiL7pZTZnOd3fXx/bbMpNEhT9+E9Ma8i9G8el1vB56/jsDK0ODQGjOizf9iHrlHU7E92EMnhaLN3h1BftDmHfu+qKgN7Cp2rKoU2GaoViTdS327kFmOXgwpk6KrKqf09EfWtT9pWPsyHjaK/pu7UR+/fzkYk1zh+XtGC3E2gyUXFD12WSyKPi0hxVmQrxmTfioF0fXTu8iEspgItRuwYQxMvFwWAvnbR92IAtF2j2nz1rRShc7dbRQ2mkmgAkDPSwnXQIQ5m5a+oyeh/Vn8e3X72La0MuTeRdH3WYWo8FFAcRxELE3XtZwBGAEyR+ZSZkNAZg/FrVgY+y2CmsdEGPTGGQ3o46hqF/W/oDRFFzoUZR+HJ14N2l+OLFnd/P/vvz+bZfx+L8e3ujIwBQOty0Q0a9CDvvyQ8tGIO3k9BjLQFuc0IVtc1IyLPuSkaD2iwWRCe8/US2mGD6yZliE+041wIP45rw3mafATOS6qIDXoMKdkjoPl/wGBTAjB14oqWmr09mLKwNi2s5VzMnegFYJonLBt+Stt+MJ1VhXOqKtCUPN1J4URs2SGVpluRBBx1TmGke5C+Ij0tdGzZ7e1cPnuawWVAID3pKq2/HFpNREObRpbZN+wmoceR3WTaQFouEr1I9W1AphkwWoR3GMjP4uxucnMu4mE3jpmb719tFGSRMkdHrmtUEnVYDrmfW2wwpkADkq0myXFkz+nnla3088nW8NvttrkPSw62XlohIj3gnKV8Q1MLryIApHTH4RzftQkeOwUwz+Bp00YZu0Zdr7D/4z99+6daVAUAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/htm.umd.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACt1a33PcOHJ+37+iM1WpSFX02OvcXe72nrSWvDuJd+SSxnG2UnkAyeYMYhDgAaBGzF9/1Q2AAGdGtlN5yz5sWRLZaPSPr7/u5g/wrf9uBtEcED7IBrXDH77y5L+jddJoeLt+U8G/Cj0KO8HbN2/+8OJLB++Hn16/Ph6Pa8HHrI3dv1bhKPf6B3pxd/fw2yPcbG/h3f32drPb3G8f4f39A3x6vKvg4e7jw/3tp3f064qfut087h42P3+i37CAH9dwi53U0kuj3Zp/BwCreKMVuINQCnoUGvwBwaPtHQjdQmN0G96CzlgYHVZgcbCmHRv6dRVF0bOtdN7KeqTfg3DQ0pHYQj3BI/LTDn4Ef7Bm3B/gL2A68AfpoDXN2KP2p3oZe6ZYY4bJyv3BgzlqtGAsoPbSTyBGfzBW/g+fF+VcesMfhAfpYG+F9lLv+aFoh0IB3AsFdyz6TIlR0wVZewTRsJSkhW5BKBXFGH/AqKBEF45ujPbWqAqExfSDYqUrug39dtQtWmhM3xsdJcUH4Sj9IcgJB67hvaE7IQyjHYxDl606Ozz5aBWlrPgqDq7kdXjVHNFW0EqLjSclpA7/rsAbaMTokJ6LUsKf2AIWeqHFHsl5dK4bm0NUrILjAfn69RS0Fyy7tMxRUjQZC1dSXgf3uIMcSFInOz/BgLYh0Vd/fPOP13ycsRgNnwSN3nmhW/KBOwiLLkmU11Cjxk42Uqil9ELP7PLfzbiCK2P5X3Z1XXpdaLbJk2xHkmWhjI8oAJ/RNtKRIgPaXjoCghhnIQnYLWeh9mhG2+CK0qs/jbTBYofWYhv+ShnYiy90RG9a2clGcFYlB0vdqJFNUY8etPGgZC/pdG/Amc4fKbwcHwiNabGac48FRTHhgSrlfyf3o+W/QycVFvBxX/83Nv5cdaGn8DuLblScH501PfTYHISWjUgJ4q3Qjp4M4imU6Tcq/tiBgGAeFlctLxhlnFyzMf0gKaEMKxevuUeNVtAjiwuX6NUY/RTQ25GckLs9tlKAn4by2p+N/XIGCkdjv7DGjEMUaTkFpE7XmBMgmC5eqxctgngSUolapfwvcKkiNKUAbPgK9QRixoWEbtp42eAMb8FS2NLZBCveU21hCyVto4groQGfRT8opBcHa55kfJGevBkG1K18hhqVOV5nK9yilU/CyycEMohbnUYAnXHZBvH2UVKwQVK8Fo6cpzkVWzqDot+aPmAVHcXuolw4HmRzKMAAW+mNpXS3+CTZlRTF2gRvuwpQidqEYA5AEd1cZlMURlUOHWrP1hdwPBjFSQHGyr3UQl3w+TkeJ5yKqDx79NR80XoUzdF3LD5WDYu9kHN+4iAsRwrZha/Ro0U1gZL6CxuulprjRIser5PTpfZoO9FwkUihvzDqmVJkHTRd9vo7gvJY4y96/DQH5pQtzpsNGBMu1dJZDxK28AnHcBuZSJJEtxI+vGXsi8rn2CIDaBIhlEqw7ca6lz6CR+IdHF2sOasXU4EPYhw/oxXJy1zuvlotSqJCqMzHU7zXeBCqA9O9TF6+r9rDar7TKsoK9X6GZdMBKmy8NVo2FXmhForj6GjpPc3kYySkZiCmLCiNnoCJ8seC9C4nC9vfnSD1CUbP2FWeYXShE/RCKnpZSeddVZasmQq5yXns59pHYSOdG5FKSMM1Mj4R3E+VL7CVmWuVRq8KGFlEQWFtslsrXTM6rvJ8Ys94GWkkBUhVlCZ8TkZY3jXFY2O0G2QzmtGpCXphvxD02cyOEuVCJ/easV9q9hEb9mIkElittsaDgDJX16vzFD7h1/O1UwZ+k/KUBiR87E8OhYNwUCNqsNggI3k9Lc7JSejwbyNqr+jYxtiBUBpbJrxF+gUgeruGX4hW0bHv5usnZgWPYyiuMVYvNjNFmpWojKI55CsYCwQh9RRYHPOC380IghjegH4UKoXf0VjVHiVxDW30K/a8k0/846vmIOyeGiczCeWnV51FrEBai0+mISA/q+ax/6MDU7eFFdHBgeL4DOkynA9jrWSjJgrUQYmpyr8Z0IZS6/g3kViUfVtJ82csZrJ8duKFcs7YEhz0z4WDPgoC3f8H3rnC5wYHTwnmfEpGVtCFhugahnDXwnu9+IIVHMQToU+LSSHuo03XEc8z4FCpKv5f9oOxxDl0m3EgEuXIChlm0s3IBMFH6VQxDIraTaPVFKxM2BVVa5SQvYvPFperpyCktO6MmxobdE5YydnZWakDipI2MtW+MvGv3DUIZTRHBzeAfS31zOr5tdMX0oVChxurrTeR5C2Vi0ccyRWp1q1h05H/517IeekppmeneLkPKoi9oD8zyMXG/SoXrJlbW+PcKzYYXaMxI/Gn8LPUIECJoxulp6sq3IciIPysfOYEJ6j4NYDjmhAUd7HVznKa7JwpXSv5g3oaLmKBii0jMVGm1IzGTEmNRs6xWPISqwrVgVKUvJdiRUTagdAKPwffbF3puE9sAxT8YQ0PWE6G1nx0L6aMbKco1JiBA7hs9L/F8tglRBuxlWNfhTgiRiP9wcwVedk2hxL+ApJVuRVig+TQ6hGDlzujlDmG+p6w66dUZ6/Edbjp6DzsSV9SL/QbFhs5SCTQKqnv3B3Sf2cXFVwfTjuJv3IZTWfWxZlhcJOpNPVR1L+HoY6lELKml5riJHSPKUy4JBOVSyFNMql1p7Tni5Oc5clNcbJFL6QmEshPFy08dwd6OrtccfB8YA6IijIsV8cqRndFsNgi8SZ2ZSFE+Jxu8W5hBHFBn1NIXTK3gJ5JBivXGia0A1q6JpkzZJylere4yXmpXhqtvSbQmv0fGz9y9Wp7v9u8u1uBx2fP9qa0i2cQ5S7OKbOrgIALmXJmWfZXISq1ngIsipZ7zBx0eNGsBEqC5ryFmAhqjAzhInyF6nvsWoi5bOGLduVgEx4UCkftVDmlj6/kbB0UNcE/JTVF0jHbOltoEVXZA5d9W4D5IsjKvF4OoEB2GWeoZO5zBTyXb2wZpLP6kesVU67YG1ywEuXfwlUEn09og7P8Qdr2FV1ymn2jaT6n1ETEAoVdw467Du6lyzCMVin8zeQhtNLzkE+oonklhrJUJ+YWI1a4w0wcU9kQbUv/ttTvlBFZSEmqRwt9TyYQxhi9d7JdhA73UzTeaFvU7dgn2rqImAQsof9L7jzFNDZwGmIIdTmZeFoFNRvYeTuexl8wzEt7i4smyl0F01Ye1gcCcDL4KlxBQuI9SpVpJCeJtS5Y7gUGn0d7F1ZGQUyxKzLdBW3osUIMAcDlVqSczs2pxPLo6GKalxU421YtqvDMummWzFSa4mgxlpk7lZNOYOGQP3KzEzcBoVfNLNCt4ZNW6Bw7DZ8HJRtJ7S9LLBYk83xjOmWRxTCrGGO9OLrKTJ9OPB3kBKpXl9Pn/01rFmkWq1kETBARqGuUsI7vb42nl+btDdeX2oSmjNJ2z+0dlRFWzY0DWoct87SQBoVL4kGBXYQBqcfcEu0thsCfYoZwR4bP2BQQz8A7G8TiXtiwVzrtPeIu4E9r2CUC4ggWCx7dGkZOHyh3sREiw8eFWqAvaY0hepqbzYyGpl5on2imH380FmIMh4dT0CaNU6TkNtXi30YZt0dU0J3RXNLZpaPzpqf1NGkjNQ2ZGivr6Iq56aBJ7dl8NmVT8lusBhdKQLDUv6zhVjpunWhp28FnYcku05wEs6o0P6UGljtvarEyDLAXuXnJU7AqOyzmvsuqXpGuNDQ4bVHLp2l8uXDuNc21hIbVzSNsHlfw883j5jEZ9/Nm9+v9px18vnl4uNnuNnePcP9QruXv38PN9nf4t832tgKUYQP8TNNRyoPUnDKutMWYNGcQz0kjOeChejAVN0RlHuXFwm6z+3BXwfZ++2qzff+w2f5y99vddlfBb3cP73692e5uft582Ox+5xB6v9lt7x7D5wM3UcbHm4fd5t2nDzcP8PHTw8f7x7tQbcO2UNFmwaIbjHaStw68mQld4TJcxDBYM1hJ9Jwv3MHIs1KOv4y4xbw0TBudG3vuVRJcS8fI7kwj5zY5gHrcs/I0tly0njezIfb+vIYPs0nppQ9S1FLx8nxDlRfwiWKX9AgytAHFw05/QGOnYtSSNlneWF+ODDTuldyjbvC6mrfdeb9U4vj4zXi/CkSBZvpK1kzoWLk9zSPmvUU60tMXCBSz9oX8COi5KB80lEkuU5IPjhMBdq3oxX45w6e30ycB+eMANyDt1ovts2yJ2IZVAhGYMNOlhVwUmhCaZm6i8TSutmFnTlV8rtW0NT5tdNma44wxhFpc6aIzC1wtJwZXX92JJ63o2sqEgN0b0x6lKmeHX8B5MwyCpoTECUZSvBNSjfQ5Au3kVTfqTG64CF74EoS2ABS8pT3CweiuK45DIuing7goYx6mi/ZJ8pI0WGIwzslohPRxQxQfMuAva7hpqCaQFRLy0sk3uVAXSfH5QNR9ma6ny8KvrtsSC20Ohno8WqYTZ1ws23nmCgI6ZDypQLCGQtMchi4xhDFoRL+J4w57TZ+W5IFYMCuFcLx+reIUinnLa4IdYr5h1SIdF6nYX8mEoHOD8as5UicUWsnZYGzPQnC+H3/RoueMNDpz7rgW4SFu/DUBaYZR1peZTt6iZETPk6IiDOJMmHomyYQ5JHzId7ZNN9umxQ51G944GNVeGJ0L2zMSJXI9WzGn88ifnsRtWZwcC+fQUvrEISqtE05E11MkG/lCE1kg23Qm88m95X5XqKxLCOC77S3V1UufwfHfbz5+vNvebv7jJ3IhTwuGgWbf/PlC+eke/Y1VoaSeu6bdd75Qxc8oltOERKuNVGgHRWgdurk4gwzzMlStA9SNMpS59QQ1bSnRO1j953+lNa1FnkzEajelYGJUjV1f0Umv4erW6H+avxcocjQJ/4dr4G6d21R3MKNqieLPesTuoCjbxW6WcsVN2ovneRHKTX1QYA2fEYRytKAKT8c5aUJxfjbEjXPMWEPbxTRzSMU4rVZrzJ+s8IY0aeLoxdVgqd1pgTB4RbViufmMH7+QmiicnPfx0XJp7zqPZ/KQQ9jmQBvrEAx5mfj2zY9/hl+M2SuEjW7Cn2NQJJ5wHi5V+QEoXNED8zeW138lEan/oMQP5SqOyxNtl7x8H5RkKJwjaKY0RZdvap6OlXPhHLjCp/D+1iemHzbv7raPd6/ert/wK9/DyF/iGiZ8Y0ZiihHa+RdNtCQoH3iJcf8f6XYi2my2R8LKQoUU1ExjOtmAEno/ij3C3jyhZWpbEsw4Hcn8PHPO7J+/A1+HJ/9NLAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/LICENSE-htm.txt"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACl1Ry47bNhTd8ysOZjUDqNM2QDbZcSTaYiuRBkXH8VKW6BELWRREOoP5++LKnjTNStR9nNe1g0MtLSrfuSk6PNbSPjGWh/l98a9DwmP3hE9//Pn5t3lx0U0Jf7UxTKj9OLqFsZ1bLj5GHyb4iMEt7vSO16WdkusznBfnEM7ohnZ5dRlSQDu9Y3YLYYRTav3kp1e06ML8zsIZafARMZzTW7s4tFOPNsbQ+Ta5Hn3orhc3pTYR39mPLuIxDQ4PzX3j4Wkl6V07Mj+Beh8tvPk0hGvC4mJafEcYGfzUjdeeNHy0R3/xdwZaX1OILAVco8tWnRkuofdn+rrV1nw9jT4OGXpP0KdrchkiFddQM/Lxe1gQ3TiyLszeRUrlZ3XrDEmfKdB0jyhS5W0Il/878ZGdr8vk4+DWnT4ghpXxH9clqtD4OYxjeCNrXZh6T47iF8bs4NCewne3erkdeQrJd7e41wPM/1313opDO444uXtgroef0P5kZyH6mNop+XbEHJaV71ebz4zZUqDRG3vgRkA22Bn9VRaiwANvIJuHDAdpS723OHBjuLJH6A24OuJvqYoM4tvOiKaBNkzWu0qKIoNUebUvpNriZW+htEUla2lFAatBhHcoKRoCq4XJS64sf5GVtMeMbaRVhLnRBhw7bqzM9xU32O3NTjcCXBVQWkm1MVJtRS2UfYZUUBriq1AWTcmriqgY39tSG9KHXO+ORm5Li1JXhTANXgQqyV8qcaNSR+QVl3WGgtd8S+oMtC2FYTR2U4dDKahEfFyB51ZqRTZyrazhuc1gtbE/Vg+yERm4kQ0FsjG6zhjFqTc0IhXtKXFDoajXgH5cRJv1f9+szxUQheCVVNuGlsnix/Az+xcMSMaOPwQAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/LICENSE-preact.txt"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACp06/Y/buLG/v79irbcQSHhW68319V3lTITrXtKkTe7SbO5awPAzZJn6iGXSpSjvOiv/7w9DSrK869wVhQGLn8PhcDifHKW1TEyhJJNg+KOnll9EYjxEs98KlV6Ih63SpvJ9r5YrkRZSrLxR17lRq7oUkWHtKB56HbgjBDfL9903iDeryBXZzGvneXMwPDSMyaapRJnyYKtFnBh8PPADM3lRwRFN/riL9YWBAgRoSEFBDQlUEEMOJWxhDztYwT16uTHb8Pr6/v4+uP8uUDq7fjGZTK6rXebB4lz3zZ/+9Kfrh9xsSg8ylHVZwgZ3qlhdTGCJjwdY42wOD3gdJ4VpxAOLwqrJGtlsm0ve6G3eZLpYNeq+ajYyaaS5bwopZkk+b74q1fyf0qumMELH1wV8wB+0jvdBUdnvtNvfxZ07iFRpRvssLgp5YbicFXM0s2I+1cLUWl7IQz/jM9FE+r4MtrEW0vykVuK0FmixUTtxmxflikl+nHrJJNHRkbQlJj4eprS6opUL7q3F3kNUkcZipuahp0Vq66mr1zM1t6VpkbJYZ/VGSFMFpZCZyV+98H1WBwktrIXEZ/3fRSZI4rI8zoQXPBQczjCS3eJKpHFdmo9abasRZrzH9LSLW7QQN7Q+FU+7Z2rOO0reMgm15aRsQBlqNY6/HHVqfCQ8QglbghAaWIt9qEGLNExhsViHGSwW9m8ZTmCxELachBkkSlZG14lROtzAYrELFWIWjcciVLBYFOHVDSwWdTg5dDhRv+8XwU6qlRgNyqzmUB+xfEdH33FET+Zj/0fHTHSDAos2SrCVREkjHgya49gvbmyRMoOY8R7qYhF9YfQB+ivGNzzMpj17Ts1Lal63Bzo14zEvUsYKtM0zM+ct/osF7aSDa+vtds+ddUAFWpiH2RHHH2i/RWrR+UjssFisWnlg19uBQEOQQdNVTelP4R17PIDhU0UjbP9ufAMtRY+kVRxeO8igwNjdSvv/MZDxRlTbOBG/fHoH373wCUYdzcQ8zECDoNP8wgwPBYxGrOvnkHIYrGnLlihUKOao4K9Mg6JhFmk7zMkdGiFGKHz/LVP8cKTA25YCTNoNO+JSKRkQl+rC9ifBMq4EZnYf66BSG8F6UdqetgVhEfgtEHbAgQMhcETnPaHDRvYgfN9Sb4WjCff9NNjWVc4k9/3Rm2Cx0ONx06gRFsFKLFUtE/FJyJXQhcy47zOmzvY0Tc3Zm8GCbxh/NHrfy0cJBm+macd+vCu9MoRCpbRhCQeJaVDlRWoYB4PdGCB2OqSFjMty/9i1osUWJwOi/2yFwTOF4zjvVOsI3xdE6qZZwwJNhxehm+BXVoCBe0hgwSHHyTR/uZjm4zFnW6QLsZ7l7XVhJV7djHBLjOL79zNbmDfNEmwJc1jhayZhC+UTnGBvZwnYBlqkvl/ShyDZGrNV3//kCpDBlkPsjsoOsfCTptnDlnPYWTm0dyjtcM/hDz4NqCOW4E9sCwlIDiWtZ2ETz2T8rBmwtTfa91cjxE2U4Crc+z5LcB9I8WDuimVJ522Xr328+t9ePltJgTtIjufx9Xge7gwGBMCiO90cYyhxYmlv2R+luL+w6pZpDil1vdTTlOiv0MzSlvbeUqlSxPJo5yjfP+7o2BoxrzLEpsddqqbxZL1ZCn3atiyyQg7MKtU0KhjoBcQ7CylSrdxM53jLMlCQ0Y+HH5jip53v4LET+KE6dOOeQCUFSLJk+WpyOlvZ4wDl1AKoYC32oIgDIvsfZk508bCfpCDBdOxkE0r7WVqQy/ENVGiFGv7KFBSQQM6hxgyIiSvfZ/nVFbAai1k1p9te0yk3+ILTKMyahhqI2SJ2dYN2hn4VR+XVVahfxr5fjsdDk+B4BC1TMVq8bvAPnIfVCBPfZxVicnVjQVBxfBOV43HIqleJbSvHYzhOGuwyIzsmt3aF45DYcQgh33HIBJG98O0mut0IpKvPBH5hNefwC6uh5j0PiyPv/uR41/GtAE3LfVMBOjvQyeE1aJxMhe/rl6ITK3o85mKm57TyTM/dwRj8ydbsMj0K5mBF+giN7zNDOsORbmROzEZmkJQuickiKGQltPmzSJUW9goJME2TcT5dqUdDkMzw9h7u86IUrUL5HtEEpFc/0z6OWPSE+LW7xKfWp7ScmKDDDypr9UKM1YDylaU8Ua5CK6FIZyLWTRP7fo1YEQzfT6hkydiJEpoiXrE4ugkn3J6xxuLqBlIsxjdT/QonTZO+7KW2tWQIA4XUF+mrqzAdj0+4wOHym8uqdvdXN8fd/6tjA++KDn02mUcyqIQ1T4U2e2agoPvgeWHBQzkzc+zqnYDpb0HRNA+BEZVhhkdFWIy97YN3XOrPZ6TlVIbEd5XZl4LWp50+E2YFl4EdESRV9ZnMxWIqyko8nhtMvPN0uEDP4yAsoQ0Z6YIXvm9LRdP8qxsPBjzPHmdxHFpwMs1o3yhmZn46nNr5gXC5IFxUS0Lf9+wVmt3MeYpmhMygCbTYlnEiWAne5Y3HOSg0gVHv1b3Qt3ElrE3gfIim8ZR8o5K6+rm20vrY8M5CjlRQlUUi2Asemr4IMiibhsmgJI+VajMzTudYQBGJqJjlcxSzfB4yW9yCDOLV6vVOSPO+qIyQQjMDabQL95BaWeT8tW+N6A9BI97z4RavH8pCrtnbJsz5NXi5x49d1U/xRlxeg1d5DoIl3X2xMjmxku97uSiy3HQV8vNcsSyqrjVVetMWTbx8J1fioa2u1L0sVWyjA77vaXV/t3U61Pe9RJWDmlalaItbtVU7x8stY0hO5t0JwxfTpRbx+kIektgkZFM+Hs6IzKJpGE1pmtENIha+710R4Nkf6G45kv5gjC6WtRFkrdsLN2iBHh0kdG4QC3f/hgb4jwOX66klTZ5V2Up2dLWZsaJgLK1/bGbxnJwr+92Ox/05UMNL4pFWZvSKgxWBIDaI2i/hbfhhgBCZgebfME1hAUt4gEu4hR/gLbyHN/CVLsJ+KyxqQ8OBbLROemXTmxffW6O2tmrVeTi2TldpljjXAKlFzDmw3NqyS+77OTO8lTTPj+srfyyx7v1GvScSLtG0FskDfqWSUU5NDSqBtu4BXCLL8Wvnylo14/t6lpMBO4dbzKPL6NJBC3ZxWYuQukINhGkSLZBtLeqJRT3hpD3J/HwdsofIdWytyfiVLeGWh2zY9tG2wfbE3PpqjW5CDv/B4dL3L4OqXrItjatMbETTsLZkBQWtJlG3Jjs5TrYpJ7d1GyyqJc7mHB58a3NXVtMxV2yh2M6vQSbMj0IXO7G6o9Y3Wm26AEk/o5vSN1iv2BY5hzvXCN+GxZzrUXHrFmzbU1p1YG3nDg3s+W+iZDdBVNtslRTS/KMoyw+qls5oONfBWgr0PT8Wq+GMxSLv/JdnQ46i8veRWo4Qd89Q+CQSUezEkZy/0e9Ywvr6aHlq1zQj64zRtCpXdbm67Sb/sl3FxsV2rLj6xoCO7HDL+aMFPXKg7Tm6mA4NcUzlhrbMdNOFFezNtOW1La9d+Uk0wAURrZmHhh84rC1Zg3i7LfeWPXLHlLznTcet7RX2/bo9Bw4JfmGC92L7Cc0GWz/bM9jz86M/mdyffb8L/nhuOLMSkB/4oUgtn7jo1y0MSbhYfERpvwJHN/CDFWMa3uIEHvh5CsMPvv8DM+TMdze/O5XuTKBf7t+hqFMIK/X4H65wgmZrj1tQvj8ev3354n/49OlOMmFsYPjWwXAyQ+MdswJC8+dDGMmAB98f7ekMMmHuZLytctV6CoMTYvf4zQF0JpzDe8zt0NxqIkR8R+W12JPy/xvLWwHeubo8zCFBCsh8YO959D6cvZ+fUX+wHUStLLtTUOHmjzffZNlFKxhfW8Jgxo/GRpGyTk9h2d7vDCobzsraeKTJhXTeml2swSq6+eMkvHnx/TSxzlDSO0O+nwy9pilP8LSBwJJPO1NBQRbWzylL+Byz7j4nveVrEaBF36DqNOmbq6sp/8zU7E1nIg+kwNRJAQt/IBCahhSN20XT/IX4zYZdnGnBDw6Oi0oP5Vs0BDKUNjzszIK/s1b8DM6ITqi1cKy1sCrSVKxagwHI3HABVpd7CQeRn78MxRS5+S5Caa/shHawWKxdPLQVb3/hg+DhX9v99NFD8qifuNOfnO8sZuNx/+FTokbiotgJMxT0ks+DqdZwtdvOLS2sHn86jvB3KQ8SsgMm6+htoy6HwwDtvx1Nzi4/1/t+smmktXltIObVJJLhByZ5JINNvGV/IyP3iV0XkbMc2ss9jOT+ncnfNyLX8IDa3UiKRd6haEXRJYrekvQow4Z4GSm8D71NbPK2dj7l9v31h9jk9u/Dey9UTcMULjjUHW+7QGlvKVK8lPzyHdZkL/u+N7TivUJe7BBHo0vfZ5fRLihVEpfk+iBeht8h7o5BCf4ocQcEBTOnq0g9EDntpb4cpEFWKrHpqSDRIjaCvFuKl7A7PpX4pPN1Kaj20x1TcAl3QVH5/h0HCmrRIW8cG22YgJpDZfV0jdmhW/EBEe+aprLZrtjEtsba8t3RoqnRI2EcaxETfX3/rktx/UrG7gizKAtruq+W29r0EGFdcRhVvt8T+IFym47KMog7SlZDgj/M2A6HnUR6mxaZ485Z1zbOmpML98B3+DDL5+CtYpkJreqq3N8J805Kod9+/vDeQ8yjLe5CrxPr1NI0dvZd03gWILWRYznYlNf2J7lI1mJ1OuK2bXRjKOqRQwY7UPyI2h3f4Z1FbbhytCdcfgvZkgb0WEUrh3uPRLTGXUhJ8uchyl3TEC0QcdchtQNLHWVDHiWvmmbbRs8p90ymoCs1zbFNBkWHELfs0FexG8StY0M56t6tJLjDoRSO+Zl5Rmy2ZWxoL+7aRlZKGCFNSIp1z6N9ONvPW4FAXr8oMvlz9zbgMlqETkrUUT2bzEPt5O4XpmHCnQIeXN/j1XWqyd7bKZGrZ+ARXjYNy7GlMXhbrTItqsqx9oqMgec+fDuah6uRzfRSbkHO8nnTPJk/WlEgZ9s6oARwZDmU+747klV3JJBjf7CwtmDXIwu0G7ruhvLD81z8p07DtP7suchuG+/Es1HfxaKeaqfBasZB+z5lY+2JLxY1kp5ptboMklpT4BbNcy1COrtH6pcOqTbOaiNtQS035CKRNGqLTHJgGonOKcW1dbeC7/fFkY1Fi6b5xDRkYHg7hRzozhrST4x6B93Gdc53sXN6kB+0s+GIuT7af+nEpFtvPYjR6z7PNh5zPUvnvv8Loy/tu2nOXMs2vj4VTfPZhbad9UCBZ4qiW5Nic6ThP7p4bRfIbrPonWalhxQDbfpPp01PslNTgb2qsKmCXm90hVZzOOPLqQl7lqCQpef4RfMoCzUdjzXinBlWk9mR0N9rJkAiG6W+r5tGUIRjjZfsHWQwk3MOipT4EsRpftsOj2Z6HqooC0WQFrpy9n/3WEMMdUmYQd3O0aGKbOb6ZBakkHD4K6tBUkE+segxOxhcu1gqFPhI04ePklyKoLfYyECZUsxzsXDxee2COJRnJjJYNqP2FPXwgGxK+kwA4LXWZBdZp4figbaDfXuoTY4oy44rDgN+/rFY3RITd7CeddBRNg3FffrpqrMvqP4adXsNDFkm5mByre4v5OEAAiegcWhDdqKnzf8/Sfod4OMgXtbtagCAXnq49xuFC1QuFi68cazYknUVo64x7Artk4p+xLfe69ArBedHFtwNt2fPOUjfv2OFNaSH61JYw3S1aum8M8PhvQ2ucn66sVTppPUmT4gzBOaK5B7Qmm21jRrIbwFug3jv3AuS+tzV+6jVpqhE1H4Hk8mJCpaFXLGuT4tKlTvBKDspzOdiI1RtKJt6ch6Dlxc7MuavTFc6QPsmASokOznQsVypDeOBUS5vzL7nEKO3WKy8cUU6bLGIqVTiNfuoCmko1bE1tRb8smlLl9cFbHECe/yRkRG6o++EwwonIIM+DoUfQQZvdJyRaMJ3IIOkVLKzcod7eJrLg8TxSXvjnRnWPtZyUV33PXmaRfnUNvl3+qILfv8tWtK9RXOJ73qEm4hef4X2fVpL37Nv1JL/5I3aLWuTlAlocsAocZlSwb6s4LRx5xG0cZMTHu1VBalddxehexDltMuTqIvNblDo+U4YYDaAPLOSb26vKpybc1yxZy/R3ttzeng4vMCsu+Hn4pLP79sg0E5Ggi2QDkuVfh0n+RMPuL2S9H7owLuF6uUJ2ILSZEzyaffA6xzOU/n7WyE0VqIURtCVN0efiPxsGDyc68hvDQFvsUhuvfFqPLZOOWXWg49a7QoSDdRSIjPBrZJVvRH6W5e5g23d/WGyAg2YI4t01+myb/kk0ufH99iaYWF2oLm5HZ/vV3p4JBeSssf88Z/0IScfZFBUv8ZlseqW0SADZw9XWABxrBV4/6QYkLIcZN/JPAPZJdKxoJARONu0fzDTC0di1g+UjTbPoyQO0oGHRSfdORSHA5/+1/X1f19UqtaJ+BBvt4XMfvn0Ht1L4KDerIIvFQU1/uv/AfZAkCCzLAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/preact.umd.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAACm2RS27jRhCG9wLmDgXMWpzqZ3Uv+4kxYAcBnGQvU22LA5mU2eTAGHCRa+QG8Tl0k5xkQEt5IpsCGl3/X1/99RF893Dshulw/v1lLhXK88NufJnPb6VuNrelwmn3MpepwuMwj31X4ViA6U+Mf+LINdShn2CeumNXz28VDsNY4dg99aWBVbwv8yvUduxOU4Wf7+Klvx1O3do9lWOFl3mt+3KaL+b7odaujLDv6gT7Au1hBbhiNBAuz2PXlr4tUOq0ih679rCKbm9C+uE+QddP57encXeE/XyVQjuMY6mnod/v+qnZbBb48fKxwC9lrN3QwwK3V98F7j+7LVd6RTj+8etvu7E9dF8LNNPTN1g2C2y3W/ifulngNJZdu9oybLhtDCxwd/MTLOCZCR6dVJRFlCKQ9wKFZY6ki4kiEwmFDzoRWaYSahYIA+bEGBfc2nf3w/QMC4iGNQwWcKddeyhb3iAswCVX3vqUGJNoGZEPzgfKgifBrOU6B60tBkbIAnquKBjjY848Ku8swrKmkq9Zdn07jKdhPL/9I43/bP7Xts38vG++1HVpIf062aDIThitWQzMsyRlsjp59F475hBT9N7qKGQMMUnOPE8GPV5G3F7uuL2aT6/vceakrTISbTCBK3KEQRlyzHidKUvGPSPrpdJaIFmMAj1PwTqTpKco/4zvb1ZyghHphNJH6XJMGKVAw4gi11kQEdM5ZErSR0KflEWSOmrnlJUZzb9YV+cLKEkkrjJxxRMpdJmEiojchKCEtIREPCsmhGDJZm2YwpxiMtmLkBAzLB823wFKDv3XmQMAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/VERSIONS.md"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
if ($MesurerDemarrage) { Write-Host "Ressources frontales : $($chrono.ElapsedMilliseconds) ms" }
function New-PsSqliteSecret {
    $octets = [byte[]]::new(32)
    $generateur = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generateur.GetBytes($octets) } finally { $generateur.Dispose() }
    return [BitConverter]::ToString($octets).Replace('-','')
}

function Register-PsSqliteRoute {
    param([ValidateSet('GET','POST')][string]$Methode,[string]$Chemin,[scriptblock]$Traitement)
    if ($Chemin -cnotmatch '^/api/modules/[a-z][a-z0-9-]*(/[a-z0-9-]+)*$' -or
        (($Chemin -split '/')[3] -cne $module)) {
        throw "La route $Chemin doit appartenir à /api/modules/$module."
    }
    $cle = "$Methode $Chemin"
    if (!$Traitement -or $routes.ContainsKey($cle)) { throw "Traitement manquant ou route dupliquée : $cle" }
    $routes[$cle] = $Traitement.ToString()
}

function New-PsSqliteRoutes {
    $routes = @{}
    foreach ($module in $modulesServeur.Keys) {
        $null = & ([scriptblock]::Create($modulesServeur[$module]))
    }
    return $routes
}

function New-PsSqliteEtat($Port,$LectureSeule,$Dossier,$Fichiers) {
    $temporaire = if ($DossierTemporaire) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DossierTemporaire)
    } else { [IO.Path]::GetTempPath() }
    return @{
        Port=$Port; Jeton=New-PsSqliteSecret; Cookie=New-PsSqliteSecret
        LectureSeule=[bool]$LectureSeule; Dossier=$Dossier; Fichiers=$Fichiers
        Routes=New-PsSqliteRoutes; RacineTeleversements=$temporaire; TailleMaxTeleversement=$TailleMaxTeleversement
        Arret=[Threading.CancellationTokenSource]::new()
        Cycle=[PsSqlite.CycleServeur]::new()
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Close-PsSqliteServeur {
    param($Etat,$Ecoute,$Pool,$Travaux)
    [Threading.Monitor]::Enter($etat)
    try {
        $arretAccepte = $etat.Arret.IsCancellationRequested
        $etat.Arret.Cancel()
    }
    finally { [Threading.Monitor]::Exit($etat) }
    try {
        # En cas d'interruption, débloquer également les lectures HTTP en attente.
        try {
            if ($travaux.Count -and !$arretAccepte -and $ecoute) {
                $ecoute.Close()
                $ecoute = $null
            }
        } finally {
            foreach ($s in $etat.Sessions.Values) { $s.CommencerFermeture($true) }
            foreach ($t in $travaux) { try { $t.Contexte.Response.Abort() } catch { } }
        }
    } finally {
        # La collection de sortie appartient au pipeline jusqu'à la fin d'EndInvoke.
        $erreurFermeture = $null
        foreach ($t in $travaux) {
            try { if ($t.Fin) { $null = $t.PS.EndInvoke($t.Fin) } }
            catch { $erreurFermeture = $_ }
            finally { $t.PS.Dispose() }
        }
        try { $pool.Dispose() }
        finally {
            foreach ($s in $etat.Sessions.Values) {
                try {
                    $s.Dispose()
                    if ($s.ErreurWal) { Write-PsSqliteConsole -Avertissement "Point de contrôle WAL incomplet pour $($s.Chemin). $($s.ErreurWal)" }
                } catch { $erreurFermeture = $_ }
            }
            try { if ($ecoute) { $ecoute.Close() } }
            finally { $etat.Arret.Dispose() }
            if ($erreurFermeture) { throw $erreurFermeture }
        }
    }
}

function Open-PsSqliteEcoute($Etat,[bool]$Explicite) {
    $dernier = if ($Explicite) { $Etat.Port } else { 8789 }
    for ($numero=$Etat.Port; $numero -le $dernier; $numero++) {
        $url = "http://localhost:$numero/"
        $ecoute = [Net.HttpListener]::new()
        try {
            $ecoute.Prefixes.Add($url)
            $ecoute.Start()
            $Etat.Port = $numero
            return $ecoute
        } catch {
            $cause = $_.Exception.GetBaseException()
            $ecoute.Close()
            # HTTP.sys peut signaler un préfixe enregistré ou une adresse occupée.
            $pris = $cause -is [Net.HttpListenerException] -and $cause.NativeErrorCode -in 32,183,10048
            if ($pris -and $numero -lt $dernier) { continue }
            $conseil = if ($Explicite) { "Relancez sans -Port ou avec un autre port." }
                       else { "Essayez un autre port avec -Port." }
            $detail = if ($pris) {
                if ($Explicite) { "Le port $numero est déjà utilisé." }
                else { "Aucun port disponible de $($Etat.Port) à $dernier." }
            } else { $cause.Message }
            throw "Écoute impossible sur $url Vérifiez le port et les droits du compte. $detail $conseil"
        }
    }
}

function Start-PsSqliteServeur {
    param([long]$InactiviteSecondes = 60L * $ArretInactivite)
    # Conserver les flux PowerShell des scripts appelants et des runspaces.
    $arguments = [Environment]::GetCommandLineArgs()
    $i = [Array]::IndexOf([string[]]$arguments.ToLowerInvariant(),'-file')
    $direct = $Host.Name -eq 'ConsoleHost' -and $i -gt 0 -and $PSCommandPath -and
        [IO.Path]::GetFullPath($arguments[$i+1]) -eq $PSCommandPath
    $initial = $null
    try {
        # Le parent décode les flux redirigés avec la page de codes du lancement.
        # OutputEncoding est commun aux deux flux, même si un seul est redirigé.
        if ($direct -and ![Console]::IsOutputRedirected -and ![Console]::IsErrorRedirected -and
            [Console]::OutputEncoding.CodePage -ne 65001) {
            $initial = [Console]::OutputEncoding
            [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        }
        Invoke-PsSqliteServeur $InactiviteSecondes
    } catch {
        if (!$direct) { throw }
        # Afficher le diagnostic avant de rétablir la page de codes.
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    } finally {
        if ($initial) { [Console]::OutputEncoding = $initial }
    }
}

function Write-PsSqliteConsole([string]$Message,[switch]$Avertissement) {
    # Write-Host peut garder le flux OEM ouvert au démarrage de l'hôte.
    if ($Avertissement) {
        if ($direct) { [Console]::Error.WriteLine("Avertissement. $Message") }
        else { Write-Warning $Message }
    } elseif ($direct) { [Console]::WriteLine($Message) }
    else { Write-Host $Message }
}

function Write-PsSqliteBanniere([string]$Sqlite) {
    $p = [PsSqlite.Produit]
    $lignes = @(
        "$($p::Nom) · $($p::Description)"
        "Application web locale · v$($p::Version) du $($p::Date)"
        "SQLite $Sqlite (winsqlite3.dll de Windows)"
        "$($p::Auteur) · $($p::Societe)"
    )
    $largeur = ($lignes | Measure-Object -Property Length -Maximum).Maximum + 4
    $bord = '  +' + ('-' * $largeur) + '+'
    Write-PsSqliteConsole $bord
    foreach ($l in $lignes) { Write-PsSqliteConsole ('  |  ' + $l.PadRight($largeur - 2) + '|') }
    Write-PsSqliteConsole $bord
}

function Invoke-PsSqliteServeur([long]$InactiviteSecondes) {
    $dossier = (Get-Location).ProviderPath
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    # Historique des requêtes : profil local de l'utilisateur ; PSSQLITE_HISTORIQUE le déplace pour les essais.
    [PsSqlite.Historique]::Fichier = if ($SansHistorique) { $null }
        elseif ($env:PSSQLITE_HISTORIQUE) { $env:PSSQLITE_HISTORIQUE }
        else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PS-SQLITE\historique.jsonl' }
    # Brouillons des fenêtres SQL : même profil ; -SansHistorique les coupe aussi, PSSQLITE_BROUILLONS les déplace
    # (un chemin relatif part du dossier courant de PowerShell, pas de celui du processus).
    [PsSqlite.Brouillons]::Dossier = if ($SansHistorique) { $null }
        elseif ($env:PSSQLITE_BROUILLONS) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($env:PSSQLITE_BROUILLONS) }
        else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PS-SQLITE\brouillons' }
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    if ($MesurerDemarrage) { Write-PsSqliteConsole "Capacités et routes : $($chrono.ElapsedMilliseconds) ms" }
    $chrono.Restart()
    $ecoute = $null
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    $lien = $null
    $arretPipeline = $true
    $brouillonsTenus = $false
    try {
        $ecoute = Open-PsSqliteEcoute $etat $portExplicite
        # Tant que ce serveur tourne, son verrou réserve les brouillons de ses pages.
        [PsSqlite.Brouillons]::Demarrer()
        $brouillonsTenus = $true
        $url = "http://localhost:$($etat.Port)/"
        $pool.Open()
        if ($Base) {
            $chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
            $s = [PsSqlite.Session]::new($chemin,$LectureSeule,$false)
            $etat.Sessions[$s.Id] = $s
        }
        if ($MesurerDemarrage) {
            Write-PsSqliteConsole "Écoute, pool et ouverture : $($chrono.ElapsedMilliseconds) ms"
            Write-PsSqliteConsole "Initialisation du script : $($tempsInitialisation.ElapsedMilliseconds) ms"
        }
        $lien = "$($url)?jeton=$($etat.Jeton)"
        $etat.Cycle.Presence()
        Write-PsSqliteBanniere ($etat.Capacites | ConvertFrom-Json).sqlite
        Write-PsSqliteConsole "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-PsSqliteConsole -Avertissement "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $null
        while ($ecoute.IsListening -and !$etat.Arret.IsCancellationRequested) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) }
                    catch { Write-PsSqliteConsole -Avertissement $_.Exception.Message }
                    finally { $travaux.RemoveAt($i); $t.PS.Dispose() }
                }
            }
            # Les imports peuvent se poursuivre après la fin du pipeline HTTP.
            if (!$travaux.Count -and $InactiviteSecondes -gt 0 -and
                !$etat.Cycle.DemanderArret($etat.Sessions,$InactiviteSecondes)) {
                Write-PsSqliteConsole "Arrêt automatique après $InactiviteSecondes secondes sans présence."
                break
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente) { $attente = $ecoute.GetContextAsync() }
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-PsSqliteConsole -Avertissement $_.Exception.GetBaseException().Message
                $attente = $null
                continue
            }
            $attente = $null
            $ps = $travail = $null
            try {
                if ($travaux.Count -ge 64) { $ctx.Response.StatusCode=503; $ctx.Response.Close(); continue }
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
                $travail = @{PS=$ps; Fin=$null; Contexte=$ctx}
                [void]$travaux.Add($travail)
                $travail.Fin = $ps.BeginInvoke()
            } catch {
                try { $ctx.Response.Abort() } catch { }
                if ($travail) {
                    $travaux.Remove($travail)
                    if ($travail.Fin) { try { $null = $ps.EndInvoke($travail.Fin) } catch { } }
                }
                if ($ps) { $ps.Dispose() }
            }
        }
        $arretPipeline = $false
    } catch {
        $arretPipeline = $false
        throw
    } finally {
        # Stop et Ctrl+C passent directement au finally, sans traverser le catch.
        if ($arretPipeline -and $Host.Name -eq 'Default Host') {
            # Après la sortie du script, PowerShell consulte la portée globale du
            # runspace pour transmettre l’arrêt du lot à EndInvoke via une exception.
            $global:ErrorActionPreference = 'Stop'
        }
        # Serveur arrêté, processus peut-être encore ouvert : ses brouillons deviennent visibles ailleurs.
        if ($brouillonsTenus) { [PsSqlite.Brouillons]::Arreter() }
        try {
            Close-PsSqliteServeur $etat $ecoute $pool $travaux
            if ($lien) { Write-PsSqliteConsole "PS-SQLITE est arrêté." }
        }
        catch {
            if (!$arretPipeline) { throw }
            # L’arrêt prendrait le dessus sur une exception relancée ici.
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }
}

$portExplicite = $PSBoundParameters.ContainsKey("Port")
Start-PsSqliteServeur