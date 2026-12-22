#requires -Version 5.1
<#PSScriptInfo
.VERSION 0.9.0
.GUID 4b7b5d6d-8a7a-4127-9a73-941865865145
.AUTHOR Eric Guiffault
.COMPANYNAME CL SASU
.COPYRIGHT (c) 2026 Eric Guiffault
.TAGS SQLite SSMS Database GUI WebApp Windows winsqlite3 DBA PSEdition_Desktop PSEdition_Core
.LICENSEURI https://github.com/Vietnamix/PS-SQLITE/blob/master/LICENSE
.PROJECTURI https://github.com/Vietnamix/PS-SQLITE
.ICONURI https://raw.githubusercontent.com/Vietnamix/PS-SQLITE/master/docs/images/logo.png
.RELEASENOTES
REQ2 : Fenêtre SQL : confirmation avant DELETE ou UPDATE sans WHERE,
       DROP et VACUUM ; plan d'exécution estimé (Ctrl+L) ; lire la
       suite d'un résultat plafonné ; brouillons gardés sur le disque.
GRIL2 : Grille : tri multi-colonnes et filtres par colonne.
OBJ1 : Propriétés des objets et de la base ; recherche dans le schéma.
IDX1 : Concepteur d'index et rapport des index redondants.
TAB1 : Concepteur de table : création, modification par ALTER ou par
       reconstruction en 12 étapes, copie de sécurité avant.
MAINT1 : Maintenance : intégrité, ANALYZE, REINDEX, VACUUM, VACUUM INTO,
         checkpoint WAL.
SCRIPT1 : Génération des scripts de la base, schéma et données.
#>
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
    public const string GuidPublication = "4b7b5d6d-8a7a-4127-9a73-941865865145";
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ2WQW7bMBBF9wVyB4XryEJ3RSF510WBLhqkF6DJsTUJRSrDkRLfvpRUI6rM0IIWBuHR//MfRZpmea+d4nMLWc2N2X8phyEz0p4qcSQxFEDqMDTAMlO1JA9ciY6P+TdxKVvZQCV6hLfWEYtMOctgg+wNNdeVhh4V5OOXhwwtMkqTeyUNVF+HJgbtS0ZgKoHBKrKa4FgJLVl+fxieM7KB/e+n/Onx188/P8piKsyNns8GfA3AF3vrc/9qkGGnvBc3xLJtDSrJ6OwaOejQt6Mh4CIv/r2ng9PnMGjsM9SVIKnQgtiXRaiEuleELWee1DRZ8LtnPzyeHiwUPVjtqGgJpOJd1+gV4rCAt5QM75wOnk8wITsRGgMpBcEJPVNSU0w8hcxbcq1bgN2ll6JonO7M3D0uyN0i4kq1zIgBHch1YYLObkSa+ZNQiZwYVtg2CtpxfVgelu9/LdxVlyTizcwY6LCLwi8q185aWG64tZzLJknMW4kxSmyGUytXvt8GOPMn2RI5USyr4X0j0WhNw0S7xzieHVruaOvyfdiTPJ+nxJgaicM/jAx7chvVvEGSK5UUIxtOF0K4Ol7Xgs38Sa5ETgyLQNVA4bON6sOehPo8Jc702oUJbCWazDd44gkxGi+7Hk6S9EagmT/JlMiJYo21jZvpYk4DxRL+185vRwtZMd53ymK6Pf4FwGIsVk4KAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/"] = @{Type="text/html"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAIVSzW7bMAy+7yl0rIHKsJ10A+SnUS3aESBLAsU0boe9+6glTmzXwS46kPx+SH1lFzAmqWXEEEMSv8WocbBefWh8kRLksWhF1MZYP9xrb1zTzg5eJnC96h1MMpFGahk9yYs1dFK/flZxaoWxKTr9qQa0phWDjivm8AHYu3BR+kyhFX9+lDpK8AQEbOU5tnm4ku+BKIz31oFb7wEN4Nyp4yRScNaI60zuFrMYWcKlVl5m3s4SjEl12Q9+11/iT83jclUr+uBJJvsFNwDJpnoVDR+EcQ6I+WSKustHLasGxgcbAjFVF1zAG1h32cFd0EDq0Eaywf9Hsz4Wm5OWBBOx+xXwOpGg+0d5OiyaohLLjXckcjmTSkLtUx9wVOcYATudYGfVY151udzV0KHY2jBu5fF5Euo7NH/ZTmr4ZZWRSyzE0ufRJ9VU/BditJ7z+lK91j0Wa9rDhtZsf+V2ye2YWdme4y0vyNzaf15OgPCAjJywtELMoXbQk6rLRTSihUw+D1CIe5HP5Sd53z/7zp9eT/oX2nQ5HBoEAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/a-propos.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAH1WzW7cNhC++ykIHgIJ1spAepOx8SFxf4AGTbG9BTkw5OyKAEUqJLV2sRaQ1+gjGH2AHnrzvkmfpENSWknxOgd7qeHwm2++IYeknQPivJXc0+uLwwUh3GjniV9/2Lw3olPgSg/3HlxG2aq1pjWO5tfox9yfmpNtp7mXRhPT7a20Ga6O7jkJWCOa1Fvj1uyOSU9Gj5K1MqNNinG1xCaTV8J9Z3jXgPYZjVC0ODDnDJdgN+Acxq+2TDkohNEawFWHsiyjZ8FZy7hE/tUJ8mTq+xitx7+rK/Kj5DWQp7/J8StJZMjTv0Qw7Yj67+tf4FqL9AU44riVrXdEoPkWpSM/dXK7ZZ3ypCLaNAXZgw2sCsI6D50tSCB7fPTHxyIFazuJsEAaE+aJPT6CUhBSJLxmdnd8JOBTXL2XNqQVJ0NIuD8+8i6oXiLYqQIWtLCQHcY8q0PdnwQR/bIiqMFaTEqQhwdy6K9nDkruNKwzJT8HYsWeKeSZr9+kwXqtO6XCqvF7TSm5IdFaRRhC6owKucdacYXVqihrVxGV9kWY8rQI7sUQIo9GMRiHePmckoOY6Drz0lsosMQRziErXDrMLsKNthiw/mHAjstTOHXiEIGGcBZ8Z3Xgz6yXXMEEytECyMe2bnXas30xZVwDE2AXLLBu4GHyOqtMJDX3SWivB4L0w4YGxq5l+pt1yBbX0RXNC7r5/ddf/rjF0RJmuaph9ksHKxByEIfu6aUohz2b5wue7SIa7v6499M6Uc6+X1wWN+PqNfr7sjHaKOlriQSmQEOZMl+myp6AYlnQPB6niWQxTgnmIRDBn/z5wuH4nSSIWorRTMnTPyTKypBubWEbxJHKmyoIwk1nrQQVEh3HeX4mSuxEkcYwOpfaMHofD/xzjNQIAsQXFAhmCSJjZMiNgBN/tOWTx6DJuzg1fcyIIqpssM8CefVqYp1Ms5DPSCnZSM8CbYdus6+bUoHe+ZrcLDdap7457k3oLnGrzFaXDWszFU+tkuMJRGWxe3pUumkVaui+I+LPKNZztq25w+RrbCah688+J6nupBbmLiQzjKYproL6+P+cDhi2w40ZYIfxBlA87Hh+aagmwy2ejPB7Bk8YvLTARrxhHCqzLPNsMv+OFm9RL+OY9m6Kk4koYzI/PHz8lEfJ+fpNYsDLcEvxcbNcpoNwGQrOQXNAA73k49csOjLcGhR/2eBaCSLWOJ2rEW46NZMFO6bopEfDsueM9/D06gBtYSfxaQJ29vQo0iX2mVkLv+EdqFz18SDxfoAqPg3oeJ1UYzOBe8DLEmyVXhL9p5QL3qbd23RTdqBeBhlv05dwjN7hbsUXR3xuVIcY9BR8AZou6D6kGR4e/cX/ZV597H0JAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAI1US27bMBDd5xRc1gHk2E4btDLQRdGLUORIGoQi1SFlyy1yoKBH6C65WEmJtj62624s8zMzb957w4d79t2IpgLt2Ntv9o1Mg0oZbRm9v4qmfn/1X8ve/izZ/cPdMiOV5KDBEbBfLFfQprxxZssk2lrxQxq2tt1BIpFAODQ6FUY1ld6ygtfpjtOHJIHkcbFlFeqkBCxKl6761R6lK8Oi5lKiLk7XP/rrZgeUK7OPJV96OB45uIDmCKEglNNam8UpYZIZ50w1gZEZkkDHk3XdMmsUStbfCaeLebVy4wtWnArUAW1utEss/oSY1yXrp7OYehJS8TZ2+3mzqtvTZd5RZkf9jCjdk+8q/Jz3F8MV2gkZ/63HKIfg5E7yaqPhSNE1biKBxCU2NmakLmPGxXPhPaVl3PZMycQ2lHMBY0lLlBL0FEJahmMPJOb3sA3FPFwIT+tMnC6q++c9jBYzBUO0gtylj7MGgAgaShxxdEOemaF6DrnCQifooLJpqA30b1HWCzb3+lV3j+5eZ6230eKi20LUmB4HrZto6rAf2cF2j73tzqKGmIzbacjmaezUHEWJnT5nNzqEOa9QHWLq2pMuwEsoRwUkn/usC/QRyP1X+2eJUKSOZ43iFNZ2AGf8I9DNST9Tvb6XHqOpKNtxuVmuZea0TxifpM0mtHKUajVR6IoEkwFa2h9+9tvOWyM3ZcqI55sWCJRGHF+Wn6C6MSrs6+x5uZH+Cv5jjd7TXB/2JdDAUz8tvs7YNP3mJdfG4ZKmaQduUOdmluHMrDuUMOnm5e4vso1D26gGAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/brouillons.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/brouillons.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ1V246bMBB971f4pVJSxQiy2XRr1P2R1T449gTcNTYyJpdd9d875hIgIau2ikQsMz4zc3zOEAlPpRV1AcaTjy+EFNxlyrADdwtKgW6WKSm5lMpkk71CGXpU0ucsTkm7EFyLRRLHXwkla/KNDOHLFIHtAdxe2yPjtbcpkaoqNT+zvYZTSsKTSuVAeGUNE1bXhUlJxstL1gdE+f0lGtf7jFk+mrPMWAMpuXqfr1dkuvEQ4q3xtFLv0EF7mmxDR23j2E5fKT06zM/N+ZiDm0EHLsEh4M46XNCd9d4WLClPpLJayY6A8HYgsY8adUV+1ZVX+zMVWBgCs6rkAugO/BHA9Gm1ygxgshnemjLDIyU8hFHloaiYQCxwUxLXSzLO3HVU2xGwMloZoC3+HN4VDdHOmxfuFKelg6oC+dO7Gl4HXvAyresq4CKgYObZzRtkbiTwGqH++XIirSof+Gq12Wqujcmc0hpaZZTcmC7DWNBDup4VPCRv9DgBRIzeKHiu7T2swkmKBCKMB9oqu2KYruCnRbxK9u4KiGFOvtMgEdGiFJQ/s2j72AcZW/SiT0hC1nFcni7tw15paL18bThMR3NQWe7ZZnvILyXe0Wt3eY5LVVdd0w71M5PKh2oxYfNPkS1b+wnj49i8s+RoKzR6zFFktFE+erkV88zhQLKtVDMk0DTi7ZwSb8vA8ztVqBYkZe6gJFHFVaUGRSTrx1nevGTG51TkSssF2uXm3Hae70jwKkRdm7l3zay9ZgvtlTsoMombWsMNdhtPoyJKG0ZDOCFqV6GrMsd3U4d5OHkYXV4oznFlmjzdTWvYe7b+fHg1MbcGaGfT84irizy7SofSN+tR6cJKmLh7LAMcJ7QVwj3PjyT98BQkfSX5NglIxKzDoO5iheZFuWiMs3pAK6weN7hc/uU3qbszxbXN6ob1hmhlsCbl+48hXt7ie+h99SM+HO99RIf6n+K79fep0Bd+8WJLMK/L0byefPm60DZqFPTZ+Lrgsx0Xb9LZMogCl5mztZHMZTuOgyr8os3l1DA5/3eOXDPSVvQH+7Dm7ZEIAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/concepteur-table.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/concepteur-table.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAI1U227bMAx9z1foZUADTEHS7mGzP2XYg2LRNlda0nRpkhX991GRncRJuxQBHF+oQ/LwHK5AY0RrpLbGAATxKjQGR+pQtQT7WuRrtSn/UqOHJodXjaU0mFoMaGQP2PWxWpenHerY54e3xQq0tCkiha/ifC9IbYHKG/AekhevC3GVVhF2RmKEIVQNmAi+Fp1y1YvyD1KCfFyOJe08v82XenGbEE1rbxI5pTWa7gJKTLdPjLq1XoOXWxujHaqN24tgCfUYk78u56lEiN6ajpkb1H5s/+nxy5yA0vQxxnfMEkEbK5WivQpD41LksALz49Htp4CQnPM4gJ83JHgS1k/NHF8upyOnmK1qnjtvk9GzQB562nO0fQHfkt0VMpU57HrwMKGcSbyk9rdN3igSIQ3c0uG9JK01WjrFulJpqmkutlXnkQhkY3nCptQaGm+J5HxKvcx6AFnil2LNv2/fT+S8iyqizvQkH5ifBojuBK9MGs4HnMWiuhRYDQGIhV8Za+AOyk/lUUkPij/R4dfVgCLsY5HZmEZDqxLFe6WNn0Q+rxh85pgt2ea5HiWzWa9ZeqMlG0XNw/sMSsHa4jomntfiwloMfjHN6JUJjtMarvOmm2xEHl+FhkWDsTzJEA8EzJcfFGU4Qs79+ap2PVtfctIGKpel6CHgXxgHMOm16lFrMBmfpZlTjAHFw7yEFv8RnUPIAhmLKl68WikTO/JI8Wz5FG9MLijeH6GO5j/VWIDHrRKt+2ClXAGebXWtR2fDsZ8qRGyeD7XImOv63lqbw2t8YejPbcKPapatwi3BDfYq/CHJyvAK42nhnXJs2Lw3zbJI6EOnvC3+ATPxfkOlBgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/edition-donnees.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/edition-donnees.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAK1W227bMAx971foZUACREGcdDcHKPYrjEXb2mRJk+RcOvTfR/nWxHazFhgCOLIsHt4OSa1lZY0LPPNH9ocJ6a2CS5orPO9ZfKZJ+8+FdJgFaXSaGVVXes8qqXmJsihDutmzl4f1FdRamIyjDhiQYH/WPsj8wjNDOzo08NwHcGHPCrDpEdyCc+S75T2cdXBG/64jIJlgXCcW8ByQb6eiGMCip9MVuELqaKSSPpDii8JUG40TEfCeToAOJFU4KQi8ooAQfuu0TzMFlV0kydaeV2y7+7RiyfeNPS9jNCo4Lza0kbupMQMyt1BEFw6Q/SqcqbXo/MiNFtzXLocMx/K90KsnFoSQuojLg3ECXVzFjJykCGV86XMZ/fhHmHlWkld+QgBQstBcUhDI8ZgF15Hh5AguPt4J/MTWzSq6MNiYfKbA9Sxj9GvfbwEEWhOz0fvbq3pcDo4n9swE+BIFa7/GfQqnC8MZ7kDI2nfSrmHLfAIsaI1QTxxp7VhXRpshDzyYV98jpDmiy5U5tfEBfTmV6MYs48RKl9WTYHelRPFZ7B6P5YrtvkRi3dRZ8tiE6CbPs+BryrpS2FUc1o7U9eU8diyXKnKrNz6FOhjSAede627baL0KtzdKXkf7bqBHjKDSpRBHsnU02Gw+DeL0VYH1mPaLPYv1zRsmpgrz8CZeoJDNfxAz/Nm+mnwwIZhq1i+egzyoaTleKUUQ9IwajJdNf6Rel/26kOHEjs1bPGt7GgE/c6nFXGIGHWsP0kscBez2sM+ctOEep7Yxiavtt2O5HBFoSHwphUD9vxJtJYrZkfJW94gQcx1nnLrdkk27QFOLb1l8PwO3ndo6Uzj0Y35CFs3h14On3Zr4fZAK9JXjXf+dnSYOLUJYxIrjuQyrfookSUxWM0mW0yC9ToE5zU+k+XiX8R/P7Md6ZWuHCO8b1P1xcTPfSAFNavmMvTBPviy7bdqRcZLqukInszTAoVbg4ruf9EOta4Xu6hLiUeVpd/kYDekDUClCzWo1N2t5bD83A+iqRybbz7FHjproy8OPCoUEtohHWz59/dbcF/48MPbBu8f4inF7ypmTb9TOXEVGqoab0fuLM2lwXh7+AhcM7IEwCgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/import-csv.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAKVVy27bMBC85yuIAgXiIjQkOQ0SCc2PFD1Q0loiQJEMScV2i/57l3pRsiMnQS+CTXJnl7PD2W2hjLaUyxKO5A9pmKm4TF+ZuaUU6P0mI5qVJZfVtPYd15jglaQWxD7dCzhS65hxGTnw0tVpw+Xt02Okj3ekYKK4jaPoK6EkId9IwN1sshtCSm61YKe0MrzMSMX0IrN6BbMX6pCy1qmM/L3Z8iMF6cABlroem4Sqaa6cU820tcOtXJkSzLgT6yOxSvByKM7vbs6S1UmgJsrIXklHLf8NA6yj8cOsXHowWAyTp0MNBs6g9ALpeogneX5TTzVm94R35/1n7AV30Ni+GSDP+NhtyLx5PbhUDUL7gDQmMdk9YMPme1vLuOVAK6NaDeR5XJiCMoKNpn3LozGylfyl9WdW+E+m/BYKx5W8I/4P02CK9t2mLiKp485c0jOnI2coUS7hkrQ5chzo2a0k2eZOTo2jAvZuoUkHpgFLXL2VbdPfaFwq/RKG9jztEk+yg6OjXZ2p4VWND6dQQplRTbg7r2RA8j+18oqACS45hyu8ysyn8axm8mdpWFWxXMCPL8608OUXpilaYxGoMizPJp659JzSnu4LTKtaU1y2ZUn4sk1j1UFPyeNMjZfgW8Gtm5QYoXyT5HrAmXZDRMgZr0CwTgh2Iv3pwR871Fg7ReIKSKXqRXXZ16U8jP9TcKQYdYF4ucICa1aiw3FpwZGIYEPx2xPFCk/M1LfOGjDKQG89YBxHf+2vUINPmN7fhyvYF7HwmnnF2gDta77uQK94m5L5++MTYDgjWLvA7E9pZXl3ZnohTi27/YZjhvc8EExLVVx9zaNMrr3lgDr41scsZThc797z+d15yPOZo/ebBd7HMedF46WK8/EkvE68FYWz42SNsg8VOYB2wvETbG10DfPNsJK3dsAx86G4mIafyPwBx/1Ij2Z+m7w/No9aoMwX8popz6iZ+NavEm/eitDdZf7vheQK50DnDut+F4gUvMEUlti2wbSn4LDoxGvOfRndzh52yIG+ETTVz6h4m0BzrcU9L/8AKnP4fgQKAAA="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEALVW2W7bMBB8z1fwpUDchoZkp0ErA/kXilxJbHkIJOWjRf+9Sx2WZFtxE6AvMngNh7Ozu15z62pPNZMmgGGGA/lNNHOlNNmeuUdKgT6vdoQpWRrqQRVZoeBIfWAu7MhBilBlWprHNPmW1McnwpniOEg+EUo25DMZQVar3QMhQvpasVNWOil2pGT17Jo/D+trQmsd8GYepDVIbhlgiwA1E0KacgJ6ZvAVl+0eXKHsIdtLL3MFCzdWm1GFZEcKa5CB/AU9bKDpyxLZanvv6OI7q+d7R+ML2+kDyLIK/UJJtT2BWYKtZ6i4BeUMMjiYiBljOgRZBtA+44AAbkd+ND7I4kS5jYAh8zXjQHMIBwBzrX8HD4GF61DhlyI2TgVAPNVo4zPNjgM2QR/h8DF5ImnhVnPwdEWmRnlTps2ciIhc8D7rhi1wRAaXu8RMp8Ep9OCQBTOnQwUO+usQRjL8NY0GJ3kWWN4o5uLYz0C5FVHm9lDBtFSnnkJtleRRBQGrO29grfP9VbTaPGzZxc/t6E0V3IwKjpHiFdP1BFoaJQ3QZT/MERepvyV3d+crWSvpQ5SnqyKsCXYXPUC7cZqAHo4Yq3M3bv0+ruTK8jerwmasCjTYuVtz6wS4djqtj8RjUEQvUlzCkMUicSYuAHPBsLYQIX3PsIi04UW1snTK/ZxotbOlA+/v1a50deMEjfr/lzT9QNTQY7V1N9L6Qut+N/hGxQx4xe37mFlTbZaSa5C5kKrrQ0dadZVu+4LdZVK/O7N08bsTuz7IjgnZ+J6qm1DF5FXAGhJiAThUqCtt1cuMdZqpZba3XJVO3JbbEKy+EeLApFLgF53f9dPk0xN5jk316lzIrTiRUCFAbb2MfsywIQfJ8bWM/yydbYxA/gbOz+/J/IvNh7S8+BuAFTghyfg8BUXIps11yG5ZFA78R+r/+3vBduwFkzrX8ryg03aBO81ztl/c6Jvn1S+TtjozwOgrjbXdzzAWlXtnOv4FQZ23nrUJAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/maintenance.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAOU8TXPcRnZ3/woItVkBJgiRlCK7RguqaIraKCtRjkhps6G4KhDo4cDGlxsAJYU7VTnlB+SSyi23xMk1VXvIzfon+0vy3utvDGZI21vJIa4yBTS6X79+/b779fhDx7yu50XW+48+u/7M87Km7nqvT74+edHkQ8m6uGcfetYFfpUWdc/qtM6YHz6CrvfueU+auv70Peu8fPDyJhsqVvdeM1wx3nttM3AvW6TfDcy7SGGemTfUHvSArn/6h39pLr5hvcdZz7G/VzIDIAecUhoTa4zUxy6p2XvvRdoGhIP4WDfVBWdJnewfD9UF40Edxn3zvMnSkp3A6urLwJ/z7aevBOLzoc76oqm9JutZ30FvD5fuecXcC+okqYeyDBG1gddeHxc1zFIPj6iLmHCoC6BJctbHAsSLpo/83xSNH/kv6O+v6e8p/D0X40pYbJHsiJf3iwLWG7xI+0WcXiAC+8nuzt4D75e/9IpfCeBxyerLfrG9C8h59T36/sgrtrYeeUsCIvELCu+xV69ZbnRdpR+Kaqie8pSW/KS4LPputrsMYTsE2WD2cMv3/C0x71lBGC8N5QfOWFJ1yT78T7SBCX0fxlfdr3Z3dnZwfgGp6hBS1eFHeLmHX9ftxAbUAEbnm93N2fAB91aOh71t0/ykT3kf7EX+jm8xwqLhTZ726SVLgpw45UnasyAMk/08vmT9U8D+dyzlQbiFUANqfNHU/QJadu1GOW7Lf+dbrX8FPN1hszW6qAeUD6fxhAE+OTYa3Ioc2LeYF2ndJwEgdMB5+jGe86YKMv6x7Rsc+Cqt86Z6k5YDgET8X4PQfUldg92HYRhdwEpwmgsgqyQItofxN01RB75NjJJlwCHshIEYJ1myf+dOkMUd6zog9uPY/ur94Q9eFmdpm2bIAu5HC2JWXJTsJQqugKfBIePiqxBqfAFwTQliw/AtkF/i/mPLkiTx+xQA+WJa90tR5+yDvYoq/WboMtRECbBgB8wml90hZ71uW8YPQVMEyNCOrIJ6Oqq93x48j4CDOq8Fpui8q7QsctJYLQO1A8rm03/0nHkt//R9B6/wAcQAVJZQRGndoWb6Bra9Tkujjfq0KEv2Js2GoUpYsk+SDPwcMKkQcGk7EbyKafEt/BxexcCvoVG0ufroouE1aC9Akg08qoo6AphRzubp0CsdJTVeQlPOy6bhgVR6YpgAqdWD+BYX3dMCxRt13WNPoAv8guA17jgf6AKgo5jRVQNdnwLfgqBDn2S/1poAWkh79KjJkIJCsWyhDvC3tIqhPqhck10Y1MdlcVkz2jJ66gBrsWeHTVswmLMCZuxxY5q26WDHvE//6mWf/qv/9D3ahzJVNuWKdi3uvithed6f/vGfZMs7BeLd3s7ew929vZ13uzv3QSHJrrFNeECT5g2yBQMyjGjdVIloj7sWhgb+27c+KKEGbFAEZg4kNIE+cZl2/TNk35fzwI/90DYYoOOKmiXUeV9qzLgri4wFOxG1SoUceWBuJ/uJXqRN31s87/vOfitEJWj5Km0JYUmP4ZbACPSbppO/ZdQnqEOC6nnBmS8pBgZNPt3Hx/xC/L3vn6PYlQNIWQDIhxNYI54KSij4yiZ/jooCRmeK8Ggt80TbfNSMRnfFRS5pi/b6Tq4GeTDkWvaZ6d4RA8adIbNG0uDMwCxFwN+NkN+Z70ckpbMdELWuL+oUkZoZntATS+6I5HRI9G4oAX43u15GFfQiOPDctGLKnPG6YJxelo8Umnpd3WhdkVrZ0lofaNKanLDQM89J5mx7roTV+DbDFS+4Iam0pYmhteTPWPR8IpFyHb3oushnbktfgMKcgcbGf0Gsf/gjSLZZBPKwnGOWR6TcxeqdPYubNvSA6wbQxx3jR0DDIA+nlgR/0u5jnZmVrQxzVpglhkio+SuwqCy5lsSHb4uUX5J6T+RHRQcDV9NCYtTzj5rHxCzIVEn6Pi16HNgWQDXhLt+zaHUPewkS5tYmK0oIWtgY3UkUTsr91CwT04z4x2riHBQ+EoGUseQcL0v7bOEFDB3H8QyJNYMDgMWSfZV7OQc5KEuz7k2QrrVAOD0MUjcRWDH8Um05GILXYB+a9tP3nMQR1T8o/XlToCnnWoZi73nqQQgBuh9MeAtel8fA6j3565OXx6B1roFiLfAB+GOwOy+6pYxIxBQduWnwuR0KMvQXRZnW3iOcCb7MC16JyTFggeCFs6ot00w4B8Gbg8PXr194z45PXwIvc15AGANz08xdAT3JxoyYt0TG4EEewdzYEBHuUdbwtovK4oKBe2CHI0JSpEgYgk7xes/TK3AvEsvRVPTN1e52Z3Lec2t38ljrsenPTYuKVeArcYzkbJGi7GxnebMgoV7nFmhbsPjN8uRvCWqNJUojE8cxUXIZzdOyY1GV7BveVOR8HMvuIG7yCZ2xKlZLcSPARxZzN63pZPqbHsS2XgaWzyuq6tP3eZH26Gn25GBm0MC4V95lNWeXBcTd0s0c1N4RawMfAumuQDLjFdxhpwQHQUjAwK4ibTiEEC04WXl4a2FzNBCXeiCcZJNr4q6Z6hQV9byZ3bkDLqWaemDasjEgutDwPJYCxLirHyZY7Rq2jSvGWj5yFs3jFFd6mvK8mG/EsLd7CjR7buG2nFCPG8BphbhcpxFJLmwdJxb+2F55HksPILlWgkPxNMgLdJSPIEMLls1wKMyhEd60h8Y/4BRuTZJbyNMaK0vMenB88Px3f3ckWDQDFgX2FG7aO/T3d8HO2e8PIu+q6DAI7GRsBHqRfWjLBpS0xa9i43DEISwQnHtPi7ZG5gSdqfRxHIQx7UiAMfH10lmfVHtcOTcjXeoyv+MFwM7g9lguh1GjonEsSwlpjHX2Xikno2/XaykLLTD+UrJnMJ98NNK3goMjVjYlLKbV3KdZF8Bs4F7d32C+ka3I/sqUBQy45LD7CRgsHM4bsE7JvjZivu7hO8/XqrP2ufNYPi0NICf2RW4BlYixdweQRU5I+I+r4dh1CqL48e/ZzJcc7IPH3RdVgU1fvzr49YsDTzX4EWeUVZj5r46eHT85+lt/eSbAn9vGVMpnInIYJrANphIUFMN2A6d4j8JYeDnFrAZGuj/8J4wTwwSUH/4bwmEllTQ1gtIYitl04IzBNID7KlX8KOXAkN0mlj9+VQu4ljREzGdmERFMMtPILdFJEh2X2v9YI29XFC+NRY0lwjlFG6rcbLTzIkzpjWIS4ZYiT25HDIJEWzp9ckfnGb0AKCnStHbSBSQBCB1SksGHp5iINppqz4h/HpuADxWm/Q5uALNeQ4H5VuK7MA+gB22OyUgFzjj4CE6q8z13v8e+pZDeAyc17xX8QEzqv63f1hNLuR+udwLR4QGJyOAht03eeN2h6Gq1JPbnNawm0wOgSoDRBAf40l31hQfsb+aXZ3XfACDlO3OhaBUPoREC3+jfMe+GaR9M/oAdGoA1wKUdKDWj0rqfvgf0Pv1bA3oYDc8CLA6TyaAaDxGAOwSE2FBZTyt2XXsfsVkXGmwYJIy1jv8T5w10d1GBqeKMoAX33r3Nr79c4t+Hy+BtfPb7+O3b863wF/cif5xI8X+x6yaDRBphcgKLP9xUlK3wLdyN82PBegMRgNb7Kpq+rfofW7yNnLANOr9BdU+4mj1eKt6g6Mi3lmW7R7glYymINQylKLhMu5CO8B77RhIc/kLGdxMI69wG8LHBccfkyMbUAZKJlRt2ydlM5eBkC4hQC/60yBbg9QXXpHx9zFWCZgZvAV6M989NNkWOkwm7mZhcJZpQY4uW1Qwkql2dqsrHqarV/sspHrMdI1cKRI+bIjuTJi7qTEQ1KZDO9hSmuUd3BiYSSbhcpMyX6E/or++k6UGzQZ9R99sHE+A/fysysTAXktnxUt4jfN90wsMn6LOkL+9MO8DHdglc5Aikz4CesPKWRTaAeXSK4TWDSg+Qa+AFT7d3vtjBlGdJqkwoHK+DPul8DnzB9LmCSmKImUCTWW6kleWO1JFqOngXrANMJxIL4DDQyUyQSd9pnPjTCUHbOqBXPKFgbIfCVjHfpEf1IZ6BbZFhpohUOg1AtNifCLtupXi8VePmRADTzqEQLvsEiXwb1YDejUk2A4G34T/vVdq2De87enOy0OL85OS7MriyMzBXiTzrAEHD5wF2GcI0lms95B+/fv7cMu2ISTOnzj6ikvW+0Vkx7ujDB8bD+er5y6/Qj8G8UdzR2VYx/wg4OMrMhik6odfo3/W3roxRunvvMvLv3kWH6C6ClCdlV1pGTXYYKfQ1b4CBKxa09nrvtLH0uvUJOKJ8VPeg0NjYvwvaKc+40G5xr3xif0vCNXRqxVc0A/IRXDE9u/bCAvSH6LMEI59D3wYljxvNuEi6b9QsR8o3l7LYf4VAWcnWkkdC6QwD4LETwgfTAlztHPyweYdEgn+BeiDXdBh4dh5CPNQCb+1feY+RYjRfAfLPR1bMDyzEO3nMC2tD99dz590KcDZ5wqOcZ2pyRkmn2dXbgvk7teakTfbbWDaKDVIoAGALH1xFAG9RARoX/gVCJ4CSkSUN5aw418fUiIk8u7KJzoVsPlOBZLCIuEN7vtYLxjM/YEdu1JE4mKAUS8BVqsU2fjwWp5Ma5iLw8+IK3Zky7Tq02sDGqHPFv9vdkOH+Vf22ciMhtoRAdkYB2ND5S2WwFSQ6A4IXkNgGJFa89+B0Z0OtSB1GElWxhND1LvDcm8et7AuauUGGxM0BAw1rQsGDTq6DKSB1CY6G7TojMaDoNKLH53jkKh4PVdsbsUvnsC2i/zHBFx/JsojHJwzjsHOHR8eEQwqJrVwlyTripmThbkHbG6grT5z15ooYXr3q82dFUVJSmryhdbbnec6+IAycB8uZHqtPvWqiWfTUMtURylhe9tkTcmfmmCAbmhbYzSUuSxRJ6K/0CgSDXvJxRJN+wdLcUKXn8llyA4nqh2SfegLYDqIeIC9sKcD5EIb22rHPRZN/lBBsBkQoE/znPbYIZ8+OzworqbpD1aiWJggHaICebN4XuS4u6OMOXKVX2GbMmezk7pWYVE3kau+V+aqmbmC2kc7DnqFO05A0CfmZWM41kO2kTevZg2UEQYugRXemqHKOSl69hLIWolX+1WiWddS6CazTeWzQp4kzIoCFEf23ejIvxfjE9r9ur5RFaUdydm7Ff7HJf8m8HJgC0TFuh24RaCmij1p+6U2LL729YjQNHyDymk00dmE4PbFOvBnn18YAumJ6sWOWLcXAVLZi9EEbavVDqUiT/dT4Yr9X0cK9IkKpdy0fgCtYffBKweSjExlaytGHFGIvJrNhLpV6t4tbbjMaH64eGsiqG9zX3Wnw4o0UP9bj2YcCzkwWIFMzYjdbri4qTfs4YR2kB6FUldLbtBDDcaDxLXTATlC8AtM7hw7KAQKrhe92tlAo7xVQDxSoB6Miqj+DY+DYLKP/HdNlOy9kNxivqEZn2pWx7chQOmYEgqwe9amkHHJnSZq/LORc5RqBl6bllHKtKOt5xNxIkifTaTQ3Jyncw4Q/jtOrtMZ09Bm4FfQM66R/zyNsaQEWtuC/5+daMXKZlZMDKQyGzYHYM2M0kL4eytqliIv3c3JfECxlS0pKH0TQPKWVznpZjofHxDLHXMkEdHiuiHsmRQFr9jrsWYkMhGWjZNGhqaiVXYAhK7viDxny0z8blrc/Kl9B1xMLXrXRIJjPiwvu4CEaboGN6Bier7huN/oZ4pEYwvHn1jkc0sOgZ1hD5AYLZ5TyOg8nPZFo7BFQ59B1mmzXxOJwCVmadTXBCCk1GbgQGroxlSNMo0pBmXJWKiC3mCuonOrTG4zpoRaZn21KSbQgOpPyEzrVOvK7e6RiOjvt9hm9mPAyLerEBbHtjjQH9a7lEKwiLZKUKxcQMrsIXc1nC7C2I2RLEJH9HYm4BcTod+xB4iOh4TtMgQkAKm7lzVDn1Pr57s7OvVVc/kKZhlE50nhllhyNDa4AaQuaXqPpQ2u0+4ysPn16Iqqqps2+hKVrdnciZ+ptZ5JQKRU1JeOMdaM5xWjnNEwBsY+OXEKYL5IO1pnXKkhDCrfbeJIRZrLqGh02TOCOcYC2A4QgB6+6OPJUxx0lzIZwCKQTJ46MzCHDH22+FB8Nq9BXvaPiq1T2Fq1Bf/+/9SCklvttWv4I9ZYtivkcosnAVuFRWlAi/wyX3quoSKhsbJpSyirlKWvhx/0o2be9Bx0J9uY0htokij8uykaG/k7GgpjI3UXyMP8PdzJ3d1KS1smgyDaQB7GsSK0vUi0HSJ6pAT1PK/LY5INqWTuAM5ISGmOerfbRSGez47k4SANuOkCtQhK/fve12IoHNWrC3pgOBFGDVE6LRojHeCSESuj01evjw4PTI19WXEmOgBcY207xmE79wDzTssLqHIh0rY5IZpmpnV66bvf1YqlqvlerwNdXYkifvUnsKz1YFQ597txhzk0fe0STZUPLkjt3TBmVusaEd7GQsUAPbvnbdiVHkds9LxpQ7XUiKhuiOZ7XkHC3IKFZ0YJmF0WaOeswNL9i4n2ZXC+F13Ux9ADAj9QhqnyVG6OEtK9BPjVM8gqgbVu3SNOOigOkUKCQFx26tvlMLBOJobGImvqwLLJvZ/MadpDq7h0iZ7ygxBcqkGSfN+I6i0XGr2jdMCv2sIfKZAumZU1dqvyUWPVc8P18dC5WSTZbp5+qGE/ebO2E745yEvWbQAjSRmaAVEvYFZQmpWyr2F63w0ktby652G6xDlFRK+vPQEyykk3hCvxiDV2fFrY60Xmq1HtMKVH1/SIFx95PeZFulykoSn9mH0YaHWtoxVFDbEy+WnNvk93bmILu2rSW+sI9ByV9zeQ5aeAUDZvMsVDgzkeV9HBmWSMDhvmJ2anyFcsJFO9iMaVbHonaSHYL3TMGtXdBhmcBJB9Y01lkVAEgaqrxVHoQUim7G8plKe8ZGjz5xSPdgMCs/QFhu/joz4ocZwnt7V/cF1ck9Cdp4S0cNulYq1to4RpZm0lw1fUcehGn+85ljjMTaEubgzyUge7XmzyqrbBjc5lIUJ7iZDgubY/xJtX1QJUg0/vuuplrHMwtN5nAfnoygd02k8DcAMe9z+gW6zldPx8hp8ItGyHp7UdOdZ1sDE1lIFhSN5+I6zROgh0GWkPC1flM3BGtK+izu9sVCJFGDJCYSkgylZDckGlkMtNoJw7sCasGK6oj/+RvnuPFRiqOBIeTFOP4uq68/AjNuEgn2SXPRVHOWJqjitgktqL3eu2MiSCUTuHELva0m+ZcBnNKO3+kOvONbUbfw9wmclTbSk37MrL72iaZ6Gv6OwZgjdPmqJS1fjVd7lrS9cI16acNcQs1ySDl3HI2m0123jHtY9Pk+iAaIkP3vO7E2cdtgIuoZgzdAWMBF07FbeBK90MCVp6GgqBB2pfSfjrYnvzgZzXwUtvUxYVOR9ngR1ZAl6+fSHso5SKwC9v7WL/Yz0eWvVwvOoJ6jh8hfGSIkr4bgLcPsRItUrZblEDkkU/fRJma4x7owar3xzUA9PdNQOYNZ+D0/IatgyI7vPuWTcHB1AA5Ym7smVYt7Yc8ErdPJRdI2XbozYguLbqCdJKM6ETtul/TJXYfb8TPdvFKAV7h3dmJup610HCFP5dgbhiMvXv3JBTUyCKtL9mMXYET7ulRibx8z67ibOBYTnOK6qSPCXq0G4kp4W/4aF0lpLdcWpnqiWoW++RE03bEh7alWWFFt9LfNUunpH7ctp/LmOZ+BbLDqAzPl7cwIKYQod1MBUeYIhTfRHCvg6sZb5arzLd6ZWNqNnNqOzGd+ni7+dRFkMl59LH0xDTy29Qs430fnZnbW2/POPZFIazIWLLiSNIPrsjQgrocswwd2oIz2+dZvSNhDTllFSBGQ9RBLYvzBkvtufmmHLmJT+iDjEEZbyyyXa9xN4VJSQ6hOojVR7ISHxtbvP5iJiRHcvJaiNPDnca5IeI7MQ8YMywcB0KbKnK6DzqMDjLVWc2KKNoFzb11Duqk9SaPUzdI4kXZZKM4c/FAZaXUdQvn8xofRqzKEv8tQaVRou1mRXCjZjcOM6XSVupOOoaOiRksMstaaVt++ERWhjcuvAn9bV1nmdbdm9T1GPrZmS+MfEaTnEdnft1gIsA/fnl85OP7HPYC3p9izS++O0Xs/rPjw1dHL46OTw/g67l0DK+iUh4kopoi/1cs/2op0ug2Gtogiy0kFaVvXkXXOq9FZdaODlI5PctVc9cn1NmmlJXrLgI8hQZqvOXm2rVNvNtbYnY6OnS9iYlxzNGES47+J0RJxfyN7vaTvecVSBvkRHgp25e8QSaloj19X2JFctZ4OFh/pUXAGj8tA/hXaayoa1lZkv81E/lTJwvmXAQaez7PEBktOPY1j3WSs1yGowX9mAhu7RrsWM6+joObrt/D2+oqLTFY6MPpJowlNeJ+EEjOWFQ0NtYCb5YQNQp6rLLfzFvDtD9LdCwNM5YdO18havCNMhKVi38OFU+pnANxgMxXFPxPcOJXXHea4ScaAFGOs9l934n2dh988eDL+w8ffBHd5MFPauNSrl6ERZrKK5wVrfiMVm/yG5er9Z9r9J81chTLbriFunbY3oqL6lSiTFd1jdzT92m54gjR7So6j3dcHzY+wMdSrlsofehquy1rMn/o5EHPU1VrMpn1Q69vKqm+XibO/K8PTk6evTlSFj6CWOHk9ODVKf6cozoAFHa9SvZXGUXYa+tKWR5VN3CIqqHo6aSxO6vOw+W4Gnt0Ok8dfzy69vH9+MC5wnsIIzRsJJxjfZtXYBfCc4uh1ybqraQpqpROpWunM76qy55bWSW50ZzYp7wvMrt+je4mb9s/WbWUJfDROMUTTcTa0YrLHxmmN0e45vdRreuc49/OIlTxF08PxXntwMqZEoFr4T/MvtiJGp4DP+ztRAUsEs+4UjxR7/HMXl3JB7uOcCL58xuziZ9flNfezI4ZnsPeWWw0QYCnKywbesZn4lqgtgYKrQcKrb/UaImoeITRKxEQG8T0T0TeDhHU8aOjaYMbdLeuNZrAfD22DzW2l8CwC9zYMcYHIjHxv4KxTpAsZWof5K1k+HNxFqPMrp2fVJviAlEnoDUr/qJdLo5e8XcexOz4m3XrDyKJ1cH529CDMr8FF9c3LYHWv2GDc2kwss2BFZhm+kkbknR4agaRhpeHuaH4DRwLiCxjoR+j0JtLZWRPYQjKOsMFUzEC0n/l1vgcu3F5OVVrLWmzZ+KqbL7yY1DO7wvaZQwh/rpZaP1QXw5BbM/cPqb+UVz+nv4tpuWSflQF3pef/Q/5wTWGb1kAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/maintenance.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ1VXbObIBB976/gpTOxc0k1Se908NcgrMoUgQLmo53+9y5qEjVN721fVJA9e3b37LIV1rtAnbfOK4gQyE/Scd8ow47cbygFeshK4riUyjS3vS+4x7VqDA2ga1ZrONMQuY8lOSkZW9Yps/n6mrvzCxFci02R5x8JJTvyidxxs6z8QIhUwWl+YY1XsiQNdwvP9gi+1vbEeB9tSX592DpPwUTkilRXtvikETrcikCF1X1nQqLS8fMmfylqn5ERZuSu8GxgIqH5pedddqO5H0hOCaCVjdF2bPaTVNZL8Nc/hTuTYLWSE0D6m614t7t7lvOS1NZEGtQPmGAjLV5nkdOTR2bcXE4teFhBOUQawh6jZQX5TGhRztDH41xEZU2YpSzVDH2nyg0O0mOdhKt1gMH8MeF/Pd3u3woz2UQ4Rxo9N6G2vmO9c+AFDxiohoiFocFxkbS3zQ/QlQQDtf4KgbZjEZaepV54fk66uJkmQbxXUbsDCpssdLWE3WdLiU2tMfckIzp7jGX3ZuEnc/nHCMeirssypzJvVYyAju1608mRa+g9Yj8j0YdUEtCYaZYoP6AIK2GBNNS95p3Sl4mVw/4QKZ0Ssqe6GPkI6xQMfJIK4mUQEobAjDXLlLA2USZ3o5fZN6ut6AM9qqAqDTO44oph7DBQ1n0Tvuv3qh5POr/EWI/NpAvUDG1BNW1k+x3q6GHEVVx8a7ztjZzsMEGSOm4M8P42b54MGhxV0zzyXKo+sEPy8J8lOLWomaH/gGFodBwR71fGNHp85Yd7ZSKGotfcBWDXjzckMNnHdizodZka4JrfHebinmOSlvk0WQbtMw11/KdJfXP6tEsHzqexkK95vjaUW2O7atDDjIdPxydbBFQc36bvwCvBIq96zX1ahwHt4WreVtxIFMEw9Ve3NN5YObmzMNgfYi3o33syhuXtBwAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/proprietes.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/proprietes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVWy5KbMBC85yt0SZWdilyG3c0DqlI55jcEGrB2hUQk4UdS+feMEI8Fg717sA9I09Pq6Rlpl2tTW2ogP4DBH/lLKmZKoZIjMxtKgT5uU1IzzoUqh29P+I1JUSpqQRZJIeFMrWPGpeQkuDsklVCb79/29fkzyZnMN9F+/5FQEpNPZMTdbtMPhHBha8kuSWkET0nJ6iHLA2bRRzCF1KeENU6nyO1MDyDKg0tu4KYk00hI/PGcM204GIpfUvLvw85YCsqB8yddTx2Ph8ZI53Q1YTVgtitRfSZWS8E7Dn51O0t2iEdl9ykptHKeIHSwjkZf5iH1JCIsFdpUjWTC3KePAfPa7iwTVgAtjW5qID/6D4jlS5hEKLBQNJRwzCmkM2BfJfSb0zaEngym9X9zAuS1VwJQl/Y9ONGI43Uf5Zg7crKRvNIBHRaqtVgmWjCRSRhLahgXje1gTS/kSF5CCYrjGXoCezJSWKyrh8i11Kb/BGcXKtRuPgU3h7WSVvoCakiaCcmUr857YH0Jux6Jdo9Q9WAsd0Kr+3UMjS0cVDbJvRfNork8olJa5bBOsNuGPeyEtVAhmn3bcdqYNYRGXo8pNMCejMagEgqXXHtQCrvS+miP9JZVbnokY/mLd4jiyZK5Qm6dPYO72bfRwqyNpy1wlQnF5NQ2pmC5T5U3xqKKHArWSLfY0C2P5OBHK7JZBTxqOaW+8w4q1kNAQmuxaVRS6Lyx9IiDBsXAaN04KRQk8Uzkdp8f+WGd6qKwGE7j+jxWr/QLMx3v2zhjSA4xV4dL3zczpZSuersWrBLy0sXWSDsHmmsOd/q4v78CM6YuJ5zF0OO7SzsPx8xfd0++YZ8bi0pfMAG2n3JDGw6sMjPe1MHq4X682Ye+v5R65ySfTeB3TaJJWuLVeoOaV1DjvXh2hgm3PkBa2wyj7+Hp5jURrzZ0FG6NRZMziYVQsJ08ReJ2ys6eKv3hw5V3LdDDcC7biHYm9VVv31TdcyrsqGVjb25ggsO9B0a0/CjAmJed/S2pw8MeR65C4QbRZvhZAReMbPD1kQNvC2ps4qfBEbYYcD0hrnv8FyolvVoIiJD/AX7SLIp4CgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/recherche.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAK1bW3PcRnZ+968AUak14MFApJzkASNQ5ZW5XlUkW7Hk1G5xWRUQ6CHbxgAjXChSs1O1r/sv8pSK85DXvEf/JL8k3zl9xcyQktdxyRoA3X369LlfWuHYi6AfOlkO4eKzzWdBULZNPwRD/ur1y7Yaa9Gng7gdRB+FnSivRYf/w3hhJ77546uz1/l5OBSXtQiT8EaKd/iRTSVu8QvIV1eiCy+S4MXzsx/+gJlNu8JA2dZt09CK/m0dXjiAL57/9uzFC8DcMMhsSIe7tXhDzwkB1x/+BY8J76I/PKfnRO9nVqm3LUF/9Cj47vJHMfRBJ5pq7IN10eH/K5EEtbxqRB9Un+OgXSEHHmppMsaK7kqMHQbHRqiZQXFTNEOwFM2H/8T8K5Fa5F999c1Z/vj4mE77zbc4xJd4+ur7b85++D4/+Ud8fkkv+T8cu/OCHJedyJv89NtxdSm6qInToX3RlkUtXuM4zVUULrv57773qf52BAZyEHnUJGOTrOuxl8Cyj/NTBQ9QZmEQzqLmyePgaTA2QRa4WYvPFEE+/HUohqAWtxK7BcUYVB9+vhyHoBJBeV28Hc2BI7x9+K8GpAL0oJTDh58TYLJaiWYoZCeC1VgPkufGSdALsBZQe7UJML7BPAnECfBZBbzH7vU/v0hBYPqYEXqW9J3sCZMVwImRya5YEVwVHZb3YFTZQi5xDqL7cmxKgh0IHKV/wZyMFEPjgOTZkIzH83OWtADYqS95GKoPy7bDMXlmHbTLYAoiUMvT9dhfR/QYL/R3AiTzY/P67lrWoJd8Uqe1aK6GawchCOQyiI54tffR4Ffm9bm8WHjfaXqZ53k4D4Pf/CbA8OzkQr3HAXhc/HRw9qOd2V9g9kYf9otH4SKQs/zxgnYdZDOKRbA9BOXzMPjznwN6/Dz83DyG/wpYDKn0txY1jIhdeW7mhBfhBMHZbDE9tdrffnN4KIqs8zplDf9uyTRPZLyY0HL95HiPEDJfz2iyJv90AQ0c5YQYkci8fWEpRvTS/GF0DxJpIjYGa/V3J4ax06JI49vPfAntx46lqouuE7apyarooGS7gtosodxTUV0bCfPE9LxKlhckqjtQ1FGr03VsQCmx5S3TvpaliNZJFVtiTmZdRyHg/RQmm7Iu+j4j8zwfuna8EeE28WFg+9gBWefLhUcJxR413SjC/dgYMIZ+aqKlIIwIK3ZATqP78LMAhYNmXH34uWthimCWNGn5WdtlmlaMQ0u2G3asgGURK/nhP2Ct2rIcO3iBEuZEQnqhsYL0vm2uRjExKsyv129ryzGWQ2wtunaXe8SnIoeNf5/7515YevhfT7VXIMHTcPYMRpG/LIbrdFXcRsdms/PjC/yZsxuxtH+vJ8pmskdil3uLTy5mvDgpZhoFQ/ztAzJI6Benx/GerPTronGy0vVz2OY1SUr4v3/599CAvk+E1TqhaJuxO9iSRO/5iMhRP3YEUkAqAZeVr8F42UD5ecGO9kM4ZbPwtAOvT/KCzBqvPs3fx3sGSTsDuSI/awmMlcn7ifW/dWxiYElhh7U3uH2ioPhmX0Ff5Yb5gFtF0TlUGj58eXrrmTpzzKpo+vzoaMUyA14+yW93J93lahpcvsV4BZ4nBoEscMvVN0ylN4yo912Qq7YrRTHme8wmwxDOFAe3iSK70ufbuSLEnfqNvbNM5Mfi+rDR0Rgw8vrRAbzN7w5ZYmLy+4fszyfLrrZJB4/P5gELDg4qK4EAt+hkMb+WVSWaMBu6EdRSY7Fb2Ix1nWgE1c7G8n1njVUfQCGCrmiuYNtU/KrCM/ipoi7H+sPPAQWpy1b2LoSd2DPYQAzAA7VGFolQbaq/x+a09svCMwoqJMoxHccLnj4NwjBO+3Uthyj8U4PnVbGO6vy0TrG2LiAIj/7U/d2jJLS0NJIMyJ/g4DgOu3c38tEakuLoOl4E61luAq/ZyWJi0jCTnUjeiHdQjnUU7214Sxu2qXMPOz71NqWYlEIGyln2LQaDotM0vuXmZcQmnOEknp8AzeaJoqVGlTRSH+W8uXhyS8YAk2azfYNROci3qdIytzKeu2eYQ2e0GKI/qLbHk1GOaZy0fJJX+8fTAawhZHpd9EgzYkvZtBcD8pHzCw+aHbuisVhxiiOX+JDa6lBY5Yb9/wurTKK5fx4+jdmLT3Ob6tc4tkjwqeyAfzo748qfYc5o2MO0v5j4WKtd+UYxIjFk0oahz87TNLW0+0nc9VF8kfZtN0RRkVzCRRTzyzgxGLBj7DM2Iho5JGp9NiEQ8KgHqP5tfqqoQ8E6JeNKcfF5F+ftxAJObMI0stXJmwqU2gRB1zCNad/mnuVxIcXR21Qf2BppvRkdRc17m/LhoD35JMd7m+oUzTctN7KXl8g8c0IBjsXCh+9weykvdZyoHH1q5zcdQkGR7SI2N5BNbGVi51pQEpwd9AAmp6Vnk7MG8DP6OxyH1RMLnljRwIa6wNMclPRWE4Mem9kJXnf0C/9t99lzKeuiiTrDEn1SU0OIunRoh6JOBk9aJi+9qiUMKblrfvTWspPp37Cz7mkZ1030L1bqI4bB//w3FurqREeIgyTdaGHbDzM9dUj78lqsCvqQ4b0z7+mPLWxamARhPNsFW42dEC8Z6KoP90kBLDvZReVUPPu8hJr3PWZoaUrVxK/bciT++sWvZCOrzH8HITquU9GvwahPgVPCRJjoZUUKK/pso/fLeh39hmFSUiiVLQuk00lRlti312+rdjgDwUWn38Ut9EmtVx+sIFHZC5YAhvM1JIKrc3FC2n5rP3IhLk4AYKwhTQo9AVaPnXoumqYF2yd4Ix0BBZfZcUI1s4wKXQmxvBvcbjF80apAxo5ZonkGbhr8l6AjKUUBMUfAtNU6h/DGUJhKTz9++LdAwQTDqdBDxOJYp4fpZl6J7oY+JAgaqES1WkOa11TQow+8S8qQYbTfyJWAFYgiWMtK70JqcqZU9rd3z6uIoj4m/5w4Jqv4acpAcJRjF4UV/V1TeklhAeJ0UTWVoTKvUvIwBE2drko1IXNnzXR6xcTOjypVW02HTq6iGPZqSG8kstUsoCHiZNrL94IHirEcmzf4pkaZpTujL6hilnm2k2sevBdHS6neV/0sjCEoU7B2LGoJ6lqBj6fRk2ZsPptVqX42h9Sczimytd/URt65D+/BY0N3t5PSdXnxjgwnVq0lcgNViH60o4OV0VkwTiuRJqjWJDCE00ujS2CIenJC7RSrSu2zr144i31JlHKxUnne1LCKI4jYaBtr2WSWYpmetY39MESTFPGKJa9xhWZalRqFzTv3jZXSlR+rlLQzJ+10n7Sa5lZNdSyCrGEoryEhO5WjT8HFSFK6Ammw5QEsHfO3lJoXdX13aJ98so+Ld51gsQnx0tIHRMmPJg+prihh1IWqJvgZUFPcyKtiaLu0rOX6si266mn6roOHe4OpLirZn+Zmaagup1lChH3kte7Dyw1Mu/x0EwgH6etiKCjYpN8oJGCPkEVJxBQaMCZDEqmW/rVYFiAyKSlvwqoX6HDN2rqiqs5o9guJiIbKjoiF13dhYjBIaJmvg26puBXls3ZFTNGrrD2wrHSzO7Fqb8Sn7OVl50eEeRwM1137LjjruraLBhjQtRTfi+XYC6Ht7x4PeQ7Mb/J2bOXUBre5k7+nOgI510riVbKO2qlA65YXUTknoLnO8GBZVfaZ4RfufKeUl7OIx56dR8iCCAlhm5rJdXEj0YrCyq5NxHDhAYh2th9o+2d0YOAwEA78EuuQSGFla9NKnzcThHyKLia5lnNX9yqUqUG8QsA1qP6YaMgSBsUwUBctwJ++LWtCz0LrERQzqyAH3HKLNipyY/uZUFzErb1t7BpnMLJ12xUkKl/Lft02FA3nZX5KS5DqlU/3wRKdjFRwqOcq7d5UCMqnSIn05KPl7sAhjCJHtDj2KXjvmZGDeYfHm6FBxsxTlKDPiiJG5p20X7eImfgUiYeSsiu+CdNiDrMt44Ohh3EW0osNHMB4n2iLTxcTP9ko+hLeekJ3hZ/2Q+wBJZPPfKmwNZIJsyXrjRuFHYv+VmzweYxE8stl4Kil6vDRVd1eFvWba9mnr16/BLAdy+G440Lar8YASeANBRIUlRIKQf85gsZOUKOCehG6iKfXiwTJmNyLZAOEw30RLEW3oi1F6uFPAISA/yVxyrnMwWShzchwENuhkw/FvXxoxL1+GDUL8UFOUmpyOLwwV3sC+GbqhjKKsPd9U6LSx+ENddCHTK1O4O7w7Q/IENTTH7PjLRDVLlLROC2WS0mhXmQ3T861jdvU8pI6Npk2bd237QrWMHo2dPXsWRwmEmgjm1KDYXLVUVE3O0nIpcEVdYyt9SGqAGIT8T3osOUW+svixwd3qERPGnYjeAv2HMpF3Lc3VxHt3mmaRh81OqD+uYekN9+gtYbmi2KcXyEloEhZo/d4isSesm+pA3B+EV84w+9skJJm0qMdLWK9OaBKpDvnE23iz6beiVHobz38k7g75IlLUBuiTT+YoWZDBQq8kEYNSLNzroo91QChACegDH/jyxPvRPes6EVEPQPTqt2pENni6AS1REXQXhQnc2043WkIMXIRkcaF1C9UaJYtR7QhUH0Weq0qmIUfGhViaKUn7YYl6BHiSmS61AjxrkGoyw4YZ2lB4ElylXrRs2eYoF2vDTufphFy2KHVN0fi3cjdCh9c1rVcEgdAOBVugFSsDX6p0rX2ceYpMDvEZKdDf4Uo7t3X7bsmjF23/55pP6xp0nx+36RX4IIFlZ8cPzRPw3pg1u/bFVWA7UWN/RlnTcUTjHzMT+6fCSUK7/WX+wsCuq7he8V7IfdlsRahytXZBeSmZLL4qOfbZZiF+kwte8meAUIaeaynOMfM+93JseqqeD7T1Agm0CdCsJ+S6O/90K5fdS20qSAiRV7ZV3LOx0o1FSmqB4keKXrVUfN+jrgAWqLb92B0oByD8pzkVliDRkn3sbR2MPxTy0Y6oXl+MtH0WCfLMy9bln7fxhoImTxsK+YnsY1ONNdqSoPCwzHC1LYqtxgBWNLuBik6XnPUSqaF9IQqy/lO8X0vztptY1byxtQwHwoCEoiFDV5n1HKbqeDVPFP02rVwQ2G75hDcODLXUGXo4Sxi5MnOqCOxqQljin351l5mxo8xMD/RHVOlX6IK7XBISSQv5ujXbjjIAWh8iu+ceExOqShhO/O8qAbZiWUmasrQWZfY3Cs0qFen2ZwbRvsaywE3FMUUEvm5L0Gp+nkztHRvEUZ6c1m35U9ZCFdNDYdwSwoc2FigbZ7VEuMcL3gZAGfRCUadTmciP/U01oKwnHbs4D6CZorXe9jrXVwWFVSL/56v2qalngVxHovM7cxzJQsXZFDUYzwFOHRtczXZnXzLNvEvQSkZekt/97G3PmptWKvukbpd6Ju5UxoTL3TmdMR0pw97p1H13cd0eynF7txu0KvijxIBeCsNwHKjDA+tUue8hPly29pmCZ8XYw91Whwd3qauBSnfi9NjfbpdrppZ2Im6hm7ZBTeTonMisr5mQpdLHkTedEuJWFSvfKbeiWh0WYHCG31ZwWektwO1oOwRqHYCpPGT6kbZzkhEQ9xxw/HoNs5ekqjOfDkOA1mYDSfR9tWwakDaOTTzSkLPELLR81qA5My+EaQPna2BfbEUMGqmS3H7LmtqvHe8eLD1lGgXczY2q1by/dYhpX6koE5WNLPdKnv2eBbGoSVaS62wQYr6EL+VVH0J/mgg0xavdm2upUZw+M1OVw9xfMgXseONNsZiZmVi2lXVduqaNtdbcwfUWVjzRU2RFV1qJqHC7uxTfCfjz+y8DCIxSUU3zSUSF7lrJ2y6uNoLY2F+sOKn9xCqbZOTSd3oioTZVIme6ZTY/s5CxTv39kd8+MoH5mUNWQLT6gIpmmNbiWRE3ROSzXocrCDDnpQ/Xba3EGV6ElVWnQPEhecHrilAUBKqxigz8jPrVC9d2DMyclv4V54/yeapH4GMJRJNL1Z0pR4z4l+HsQHFgl96RnWKvIpJD2JOV7M0DKr1EAxNevtdV4jU0IPndIEOSX9J/yjBnamj9Kvt1v3c9ZJ8j3ktiopyes8iAlvsrEhx/Vgbv51mrxNsaBff6lof9j8UfciSrYuzkgds+rLtVmNNV+tDHWP1CBTK6x23bXiG6ZmsVNMA0YixizCBMMnDoMy5CoIm6yfbqkxjruoF/kY81UgB4sYDO6m1gQ0WeFRVPA3myU1Rj65DxxfErtu64n+sUchK+BvCQaxFXbN8mIb4OLRlu1qTHCDkXC7D6YJDEZsXqOk86uFIzYvAjAg/p3Nr9VOo7+kfH2yxvxQJFmWwvHgyFBxOKDcHGzyeNdruQHkoA+fYaJrvHIa/m7N8pB1s/iO9m0rIp/nodSebUq4LiC3cNQVh1MjVrb7Ej3vtwUl4rbp28QMiTJrDBq7fk98lHGHVi2Ey2co66ZK4gvuz+q3seR8n5yE3kekep2oe48l2ivHs2sOhCrjUyniXPL8UAe4px4lqNusLWupwkW44J7fxr96Fe9JxoprVu7vwIO/i9jFu8lBwckk93GIM9O9czTQWrEDgRHmHdbQP2D++sWRNHzz02JuLtLW8EWEWrttasmGzwqPSO/2cBR3ezdUmPNo7UJm5LcFhkfkc65TUpH9PU0pg6F9AfcI5Cwr8drBli6tA+FB5qoQ8kVb1pn7pYnsxFLLuJ7SYLtlN3MYVAu87y8/pZIo3vctR00EXLHrBJwMdaw1vbwlJSKHCBannTLOCwhYM0nBWKHeoepWFYbsnTBMDdW+CU3B0unvyj5obz8ActRPLslf993oJ8a/YRKWprux/eE9d9fc6DN6eh4sY5SfnQfcfeqdcaepvJioxbUA/o9E9xINZNfFFD5sAZ1cBLIBfynDliTQ4euF4U6s/hzzZYGN3chqep/V7Fffdr4xukb7lp17pjT58DMu9kO5LCnUocmFl1xvfA2Tn+ugnp7XYgf7Zphfr+DzdTGuY97tuQpDgTAzCBMPdC67KLLgk0f1zYNF04gpMoRrk5Foko3hZQMu/GwdYsex8o3tSznuHiWteXSInbptEb5yV+enRkb2H6XXTaKBMK6cOsetlqWuaW50wUR1Ml8ZGUWN/3fz6++Ok7ZDaZo+PkwdRIgD3IEQsw5u63mqc4d+AY9tcIYTts43FINtMbpAewlBl5vbSMd3arPLTaKP20PfUDrrBES5qKRtROQliBQUAl/4+dZeB3deP3wo+DJ6v4GZ+T1Bfyt3GW76XBaHafvZ/+hRQhHk+AAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/recherche.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/requete.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/requete.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVSy26DMBC89yv2UilUdQRpm0pY6r9s8EIsGduyTUJa9d9rAiFA0kq9WNY+ZmZ3dl0YZz3z2ByoQicIvqBGV0mdH9CtGCP2mnCwKITU1Rh7izFUstLMkyrzUlHLfEAXOBylCPu8lnr1vk1t+wwFqmKVpekjMNjAE1xxk4Q/AAjprcJTXjkpOFRoZ8zmQK5U5phjEwyH74e1PzDSgUIn9ffezVU125kQTD2mXmJqZ+Ks7pLJbAveKCkGcV02WZDtN9fVpBxKowPz8pMG2MCy7bLFzjr6lDeNKzrpZ4ASa6lOA4SNCgpihRGU3CXYTPbBji5Oi/p03JOjM/qNlWuP0ktilTONJfi4BDr26FiecYg+sd6xUaGxQRrtJ9vtivm5pWftnuW2YXoaPRAW94GWNvXV1pnKkfex5U9js7FjJxXeqY0vC1THUOiWqZpa+7zGNv6jLTpAVrolJExvY3H/cbYU0jmpCJE3Yht3cYfaMJ1mKBOzC/iXdzvUgrCZHtGtoh/qcoSbvwMAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/sauvegarde.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/sauvegarde.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAKVW246bMBB971f4pVKo4gjY7WoLUv/FwABeGduyTS6t+u8dc0mAQKJuX5KA7TnHc87M5JAroy21ueHaWfKbNMxUXCZHZnaUAn0NUqJZUXBZXd99x3dM8EpSC6JMSgFnah0zLiUnXrg6abjc/XgP9XlPcibyXRSGXwklMflGbnGDIP1CSMGtFuySVIYXKamYniGrI5hSqFPCWqdS8ufLweYUpAMHSHX7bHxjTTPlnGquSy+4lClTgBlXIn0mVgleDOT8arAAq+NbasKUlEo6avkvGMI6Gr1N6NKTQTJMXk41GFiE0rNI/ZJVrcn9lbrAJWu4uAyhNTLLgeaqgGAVOH4KrLIP6LR9nDBUjfb6hfOT9xn3kiMZL3yH6D9GT3AHjU1yf8ak5KO1jpcX5I/P0iVWM7xNBu4EIO859LCZQrml3RP/wHLH8eEp+nqonDmolOGwcn/8pEgWXzmfYNE20iYGNDC384ajJXd7n5aGnXfe097HexLH6OxgT6LSoIdnuC/3uAi7zkxw2+XUf2P5XAQkUkkU7WaOsfDw57Z0kZeOnWkNvKpd0rHbqJwe8pAz64Gnck1reJnYPjN0/RZSNRhqy38rluKyVKPR50aOrkGPvIBefKm6HD2svBsZpZdW6dM1o/Fp2d//RXZLDpVRrUaEmjV68PJIcL7mLzhl+KSat2Js2aySno1l3HZu7GGi3ia4Zz4Ahn20D05+Tg56XyTRqqjaqMqAtUjsYZu5SZxxwVb2rmrj3T30D5/9ZUgylWExvuKAhCScgxYOcTG2MqOH4Oxm7affVsyM91gUhquOWwsNklwZoyOPcSgJKN1snvZhGswhq6aOx2NTTZ+w0GDylmZC5Z/p9sPx/+j2cxByXx89xF3soXf5Ynt96/43vIXHesny2tNqXhR+evRzfGuAD1PesIK3dqBlBpn/AhggRAr3CAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/scripts.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/scripts.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEANV9y5LsRnbY/n4F1IwJdnOqwHp1dXVf8oY5nJE8Do5EmZTC9oQXKCCrC7yoQhFANe+dq/4ArbX1YnaaliO88k47dfhH/CU+5+Q7kYkC+hbHNqUhu5CZJ9/nlefx+WfRl+f451UURd9+N/7ub7/57fe/ie6i+n3dPP9px6IM/7/O7/f4n2iX/HhkTcNqrD8+xz8I6C/zdJuzKjrucwA/iupkX0fZ89OB7bNkn8KX5z9GBdbI2OGY11G6xXFEh+SeRXcIIYq+KPL926hixZcXdfO+YPWWseYi2lZs8+VFUtesqT8/1OP6xyJvWJzW9cUbbPj9lmaZFkleAbwKu90kxyZ6HTW8qC5364pR2RfbZldEWdIk42bLdgy6osKLNzHC+qsqLwpasUV0eAeL2JTHhsGaVfcwhS1AZccqYk3E6kOSQvs9/tnAtKPdsWjyQ8EQjGx/+ZBUebKGqcBKs/FnV3H0DfyNk65hVNA4LffP/3zEbyUAni4nk+hdNJ3Afw7vaETflbsdTIzxJZrG0d8rkJc/sKbc11dRdpQzpUXgVWdmVV2DT5dXmcfRr5IaJta8P5T3VXKALRxFxyaHBcY+a15tEUdflz8e+cp8mhwORZ4mTV7uo8t1UsHC0rqMohJb1qPoD+WewX94Wfbp81OTNFcc1DX0CNVg1Pz3EkBvk90Bqhd53WCzFEYE/8n3Dauq4wEXXFS+iaNvk/2eJcd3I1gvONDPT1i1hmOWVIlRcxVHf7O/L+DARJdZmR5xn6Bi9fxUwy4l+DffA9ioQ1UeqhwGCYVilLdx9FW1LmEBUgZnN7pk7w5FyXuACZVrWHhRdzqJo+d/zHIqgqsX1QAerwAvhf3SR0p3zwtnZqE5DF5Mu5PdMxps3WBF+BMOZLrlC7Qp10f+cZ3sM1wW3hD263dsf8S5Pz9V5bFIYPZ4aOGwNexdc2SFHD3tx/P/aPhSZHlSlPd4feG2wXZAuxEO7B5Woob9HkX7ssk3YvfFMGELv4UeYF3Yu+en9NhQRQAFB2q3Yzh42rOoSGBuVVKMok0OV/DTr+Bw7sU6wdZ+nVS0//IcNHhyYU5Rne8OfOpwBPG/dKDq6CHP+Ak9C/aMPvv81avPPzsfRpz675+6oWfpCEd9V5VlE30AmGkJp3Rcp4jY7mAh77fN61fwHab1vb7h2Aa7P5Rwj9n4mN9FF9+x+5JFf/dbNeSLkf4IfyMtYTuoyzH7uGZVvnltgknLDPq8+Dqp0wQ2P/pduS8RiPrwNVSAD1/DwSmLBLZxBzUIi3I4zXg6vYMbc3j3OqIhF89P90A9+Pnm92B/3OGJpsMK09uruUDjGTSeqcaEg6DaHpAJoPGkAqQ3iu7puo2sy+YgKgPiHCDOFUS8OViLENMGhg3Lfazoijw/GQhAt19A+4VunzeVwDgCieHfm7ICwoHI1mi4hIZLT8N1+6rqVrPJXTSb2K14b/eEttP0yODeifr34z30nBR30WIyeS0+7cr3bH8XLfUXODL1XXQjP9DcaeFhhPFCHq7fKGIIOOfeIqFXskM2ht3F1RC/YLtW+tdcbJ74uRALIH5ei5mJn7A8MwPS6i6aG22nE5wT/uaD+3UOA0PsxU9NAtsmaJkY2XZMB2CMVEw2Nb9zsgadLN0SBufFHMt2XBLVGQPNMQelvsM+Qv2V/g5Lxho2FifCLqN1HtPJhYKZW8DX2S5JkZbaUNZEbn3fxgcGh8QcfzE2CB02WekSfmVgsDiD26VRgISYMbG5fM3/Y/Ie11sscIVbr0ZZ4dYv9C/Y+qX+tTCORTWuyn12F93e3mrQf4PsiwJNzAyCn0SAOLCTqLpfJ5fT5QjmNYLdHEXxZHX12qg9w9owADpxnurThVV9TsBhiHQ0PPVnWJ8P7rsjYQbEOIDxDwXQYLYHjrapkryJEv0peQDEISexgVmOga26iz5htyzbzF5H6h8Amm6rEgjHHcdTNee2kJwDJ0JH04KjjtInm+vNzeb2tYJj7K2NAa32NZ8Ctqd/dHuDkZIIT2LUeqQQkg0tKQBh7AnaapNs1hoaR98HwnxwLwXWMNvyu4GLwjazzfVrvSJsP26e/0VgQtES10OhVndGD2WBcOawvIJq8dGlwM1AQXbNFowZBTUrWIqMDBSmKbTjywBdA68pirC7/f/6p2M2alEjG8aYKAdAWt9kN2xldPNQ5niD6UjN4CjNVqNoDv+LFzN1pH5VVtnROPHAlmbjTZKvC1qaBVux7LUqwcnMsls2eW1ULiu45Z8kbL1K54ofIGomiYcY4HQ1m87Wr/U3vCufLBbXk2tmnElaBwbMZGbRLWoAt+WT681yfXPrNMjyOoWLAEw4yEss+uqrCPYlWgPnmEaX16PF3fTKhgSEH/fnAQd2u0pmSWYOLN8/sKo2jqmY11ewXftGiKF4ZwoGtw7OeVXq45VQJWg72SyTlZgw/6hPy2R9vbpZWGUH5IOxz8lqcXPNrDK5htAsu0nMcw7UZyS4B173+PxEk8czIMRWa2BAPo7vcHMnbGOde2rQMKDCAMFuIjZ/tUnn2VIesfRYG5PkC/Q1yAMoKCl+py4Jod7xIY54JzgCGDShLdFRfYSeEN50fTOf3742PqoBzzYzdmOVEAgomrHb6bU4lQlsHX672VzPJ+Y3CQf2c5YtzAIJJpuuNrIJiIdEpj5ZT2bLaWZ+VIBStmQLq0RBup0ns41kazYlTiy9TpKl/qSmBchhkxjfJYx5crPOJuqmWmwkXH/AEYX4xTmPmotRiiWCEsWGfTLJrpc3cmpYAr3s6QoQGlptrhWnRsWIXQAxAJ45Eiq4XixWN8yooNYnmc8W09SELM6qfXV+mz7/zz1pJypUCDAp6UaXdOQYkbQ8bUou2EUZqniKT4lBUXc3T4E34nfEuFvwlcQ5PAjJcpas1OeHIyGe2Wqy3KiPOXD9uPC3yTJRrGcKGCEtQB7f8lndrBeJAQhlnz1RGoF+VAF1m9zcrA1Q8HGMVHl/z5C7+mSRLderRPdUwkYxWrvJTTJL9XDzCsVnArlKrpNbpoq4iIQFy83NzWqmLxxRXdx3FA8ulbAAK7suypSIGEpPag3rHwuiD8YOyc/3QPGbnI95s9gsNytPmdrfVXJ7ncx0Dc44CrGFQEwBRKIrWHRvw643RuNd2fClnKwXm8ToF88K3R4YzVJ/Bl40p/1I5vPldK0L9sRX0Ym/ub42ekjLHfIXSFRwG9nNZLl4ba6IHNpNMk9ujWHnIOehXiIhpG5SMad0nOY075tsoQ4WVikPTDK9ktypMlQt7eCs0FRW09trYzvUFZPYhG+5T+XDGTbafAMFcOZFYm82BXQlRi5K9seioAGvbm4XVsmuzGBSTNzjRXbrLfViTlEnB+G4YpyN2CzYra/Qi8BFlfp4AB5yx4ewZjfs2l+sz+NmDochVMlBzI/nVcd0qkOB+oUVw6/Oqaz5vaeH/+pR3mRJ9ZaOU1jGAYaR/3+8CMg3i3bV65Oyja67vBIjMASU6c10PZsaPKyWN6Yp3DuTvdWixAwo9MxksLVcMJvP1Jmw2X5oks2XNjzOms3W8/k88zDyM+B+FkmAkZ9uFsl16itUB3S2uk5vZgEO3VjEa7kyNjcOM5nOE4sbny/m6WLZ5sYX6+vr5UxAkd0z4J5Y6vLf6/k6S1fmV2Syb6e3WWLx6ibDDDQwuVn6GeYJm86nK9G1YoUX6Xqe2eyuWu9lCuu68bPCq002l0KNwwp7mgmOano7v1nYnYn1mm00FZEMrIRjs6HLTbpZpT42dHozn0w3Voni2IByLWc2G7qZpLPrxMOGzhezZGpWVmDS29tEnmdFAzaz1Xo187Gh82SaSQrosKFscn2zyCw2dJWsAVW32VC4eMnC/C5hLEC2zlKxPg5TuQFytgoylTfJYtXJVC6W83Rpso5qtqtkupne+phKkNU38nhpdtA8XwY7uGTJgi3VZ84OLjapEvcMdpCBbLUwmDSLHVzf3i6YweApdvAWePr13GEHGYjC14n50WIHV5v1JDMYT8UOZlNgqYzhGuxgen2bZJof1ewgDGCOs3F5O9jPyUxKSw5vFyxTy0xcrsGFtXi72UwjVpe3m80B/2Qe3m4JEzf5TcHbXW/SVWZ0pni7zSSZ3xj1FW8HJ3JpMok2b3ezuV2sjFKDt8tAQNgYrJnN25kYMsDbwdYCz+7n7UxU6vJ2m8kqTY2O9b2GlV5Oxf7ZDBsQqIUkRDbDBuzaLLHZJYNhAzZoMvWzc14c02LYpqv5TKK4AMNmojoPwzZfw/3N/MWaIMEtl4x2kGGTKOzMDFuvx+mz9IZ82Wej6LO7uzUD8szoz2QDHEr0IVqX78Z1/od8f38X4a6zCjb/3esIZosc4wg+Zu+JgUMjgRyOMO36T3nWbO/wJf8X+HPL8DFO/y6BnGyK8qe7aJtncIZNZRnX9fyQ7JKcP/U8P22ACyFbA65HoCcdPPjPf+L6NxiMGgbcpQZYkl1evL+LHpLq0njpI+aPKsCUmCzGpy4qKeBSj+VQeZl+8aEaxKSqdnhK6PM6Sd/eV+UR8RovkywjZzd/Yuu3eTPmPe/KstnSesKtzZMih13mx2c7HUXbGfxvDv9bjKIDrL9eVVjy7RS+eMY/m1y95t9/skYvnrSuqO3M33a67NF2Hmi76NF2EWg7O9UW15cTbHwlvIv25Z699mzBeEYdHeEwloW9ZIcky2ip4W98WB+TYY0E9fhqDWQFn+vz/eHYjCJOI7i2MqlYIkZ+B+VbVuWN6l39fnyFlawxmVygnAXQaqEE0X0nd1u8BtC8VQUOEp46Xg91I6Po7TrDVwsyLdodgAnH52O5st7jTjoVCcDeg0l8e812dInviMsESl4jEw/VgNIWRNxQ0KoBVKaONFQEgKLCuNxsaoZ3+sDRgaFCy/c/wDqidQpp0/IUX6PjH1DL+kXOhUz69uUF8UEXb774PH+DFzmmz3SPJQYRj2MKg4jfmwJ5IlpL+JXl9aFI3uPG0NhQsfQWC5BtzdOkAIkLLvFdNJ7z5nVTlW9hkukRyNy+ISUVgc2RfEmwvNZYDiWeXxtfsaM0AaGQLr5T8EOJJ1CUPIp5wZmHBZbQ6LFeTWvGV1FUnE10Rf6oLSvyX7riwqi4sCourIpzo+u51TX/5U51im3z3+u9Aim9tcy4CeISq4uFnLc8D9+T4hR17XlIuco3nbhk9yKJz1diFpxn9lSi76oWsNCeOvBV1SB+2lOHvqtaBnvtqWuUqhaC5/bUFiW6pnceaWHV0By5v64u12PmjLpvvLxEr5Lk3H1rJctUbcHMe+qKEl2T5E23oimFqqokUraQp5YzVUXOibo1TUHS2NpN2RqlkhV11/yVzIu4r+Th/TvNaiHfsctrZDo483EprR1ry9Aj5s+gxkXhN4SQzxj48x1I7tgJq15H94g7xFwECePtx9OXQJiaEOYvgTDnEPQxdiDgv8cZrIeQVaDicbf3T0QA8Q2kFxh7LOPFC8EsOJhDeawJv3DWAMT8DSC+5NiUVIyUei/pHycsU/g/Xr6D+gIrTvgviTiJJYs3+TvdTNL2OGPIsyI5VZyu6g4w7f7Ho10o2WBiBfRnuIX5oc7r19FPW9i6MRkaYTc/gUDAgXEOyD3LJmMk6sz9deZmHTKJ6eDXVEVYhzxQb2rW68IHZr0wMjBrdWECs14IDVg9duAAxbyp2llVwvpLXk0wExVZGGIltBOTyxFmheN0m282FVNVyTwa/rs/7oCdTO/Q6PNYJBV+qHmLBGiMefjxhEV/ke8OZYX2qfx40/4rXte5igfa+VbpXJYufKXi4uwaAi2uTVO2LzrUmAdqzFWNRaCG6KWuxuW+eI/jKOucX+dkDbznsYHbJFkSi13CH+3bk8JtgW0BlHA5iej/FDb/FTcecuVJtMp4/hMZ3CZZcuA8a6KeR1AyhmFBpbIo1rAxYjAowL02PltnSOm5ryKSXoDnYXynzqogCJqln00xgIBiAPyKhPItS0AqibWxoJbXd2hujYakNdp4oA4eRaoMx4O2FqPoN9w0mgnb/Cx/iE3jQkP0l8aookCbbBfCaH+X5PsYzVvHhyrfp/khgfnzf0wz9X/Q9lrwd8u6HO5f2ajZoAK3PQRuukBbC8fCtmg4q/IF15hkHn38K1YkuI49dCkGgUL/CS7fmHQK3Sn4V4VF7qucJBb8LyC7HXwFJFeVP9XyEJtWoVfON743V9jJLnmHD0PTTeVWwjXtoxxp3eJXxoUVxn530a4EOvN+ty7RfPnkcdOW+LS8xpH9YK4CMRLwwcca4eI4fA1ukNInGAXGj3mfGSs1WtOUO8JllpyNxVfOxk5IiAQUSnzDWeYwrkwyJQsFlnbKpua4K4WC/cO2BFA97DHZznSLtQ4TJRruy53W7LnUFSlvUK3HH4YLdPeqiHeivYsnM7br0Ob5WK1X9nCgcN8hPsiqTFg7fAiMbxpQKspzRAvesdRyR5IsP6qbW4XP6rSt5uT6FBwyucwMEBs4+4vNqJgmqbZTGDF774s5tcnJaZiXySSn4f1LAQfgd+DBExDTOrdUjp7r4lCtJr/E5VHwpIHrzJ+Hr+xVONmKnuo5V2LipRiXtvrou23JNwaX5cMmXNmJMjRXvnjUaMMH4B4Ao9fZQn5L3o2VJmpy6qAEFx9tK85wTbyHqL08IFivhb4kJPSEhSsXFmG0k9KC2wokgYcKsYlPjA12TnpZTRwVX5MxZY/JLRmTyPBm5Ho51eyjT8fUQxpOoofWjqE/RL8tD+PUMDoJCL0d6EMvUEz32vhgmxJoCyduruY/2W0TBHMxbJnXV/XEiAzbhwHjMVp1j8au+GijN/69HrN3TDBmL1RxeTU4rwzzY4/gYDCBovTFaHYaZgN/Ts4PYR706PsvnXxWqJl0EdZAfII158Pa0+BD009r1p44bJu10jH5s0Jvqoelfi/6L6jMMMQ4vJIlOsdztR83GmXHd9rbmbbSlf6s3fSLNlw7qFCJ5el1pT4KX66AZGOUqw/KK0ztm9YOtjbyxPl4xCX5e64SIo+EijV5hSEDjtG///5330SoblZLk6xrRvUuYZHQpUEt0hU5zsd6bOOKHYqcEUxbRpZNHHGZ/KkjaoWFl7MVargJKrm/mkDgnztb1tYwXbG71TowyPBYOBRCqfY/ZiMsh3U5FAzIFBC26p522XN0vP1/OPPp4bzQY7vz1lp29PyiE9mjz6Er0HtunOz1A0Now73VbyJUvTkKd1sbLzG/dVrRTUO4wX1revldcpdg+SJ8JagCtJUT95OFwEPDi2RuV4MaRgliCibZ4DQvQDQe3bnENN2xnC5/U69AHt0jk4nO6uptvCq62R//y4JJB01liK3Akewmrht5XjmeQZf8xXgUGezDKBKcDd1kNoqEht+g46SxO03Fa1iCJt2qXZkMmKi26gzsk2FqGuYS2zTAp/AyZhW7zJRXlmxzXJEHisOD9mQ5fZDUy0sAhPkGQx9qdk8a9vMIDicFBVcnxX1Kr69Hkf5XPF35uStzwHdFUjfjdJsXGVm/meAn7elJgxXFTFk2GFNpg2G2QTkOhuB5ahzwHKiWlFu6+EzXbEVsaxT4QNFDCLXaJE3D9qZ9hXeZb1ZXZ3/ssAPnnA1svG72kfuP4dt7acRTuoq4BWT0S+4jKlQQEowmXQKMuL2aoo2i416gNLKDQYKnWgv/YD0IlMmxuxEPjSSc35V8g0wfRYrREMgYRE8jkW7agASPaVPlxlj5qdX/cPMciW5T6Ov5KcJThToP+JM0BMiZjosEPhFfTpZBMggPQv49zAFNcbL/CodAeWPgcw+QX/oBkC6TY13nfE7/9t9JM1Efyj09vlMvP+V7HuFqHmdFEf3bv17pFabXaf3PjIJMZVxlcbZzwalMs38J6vrhWIPQ/X5M0icaDvZSh6j7Sic8hPBO64T5o+MgjWpApRbQrIZNZwO0z6OKPdaoiyfVljS0e6T1VuaQPfStWF0crx6aVtrNuEpSdA9I87AdREiz51WrTqUW17r7H7wLLN8GAvoTo9hRynShZ1g3vzudOyQFdLKeLqa3ckl0lY6lt3yhYMbh4bsbZIDv2CrLn6obvqrjwvfurZc0ccrUa9WCMKdTgIbRKojWXRunwCAcH9CGnWy7SeLO0TkDJRMyk7Si9H32uWovacCH1jFxNJVD30QeLfi9L1p4DJENkesaRxYl+z2RC75n2ZcXQIPI0/PUbe3Yf6GDUqvF6Z3/wgUeCRy1pWVC2OL/BUurVo/661g8w+lNH1LeKiZdRFcraaB4epwWijjFv70yyD1JgJxN7aQ47eXqe/weje4GonPeyCDzH/xj5aUGEhCV/bRU1fYLEB12biTBEgxtvBJd/uX1FfI+XwF/9C8NBfP0vZvguLiimxbAS8udgTw6rZRcIXbAslOXtbHbpm3ua8piZjUXpvdw8Zn/WnNso+g9NNgBYqxJASl91QwNJF+FX3/zjZy9xQnCb80NjsRbKZmpGp+jmIcIM/jGD15spt18Tz3n+G6S4a9sPRXvSzTqAxmLe+JYeMyZCz+ora8SE5pT0sfamFUPrKqIkO5lMLa21Pbdyyi6NTrjJ8Xdu8AB8sLLTb7+g8+wqVVLOCqIb316eUWxJvBlhEcHJPkwEsKqCOwVi5+WEaXlvvBo1OF8v8s+TxwOcDw9eNrdbfLKozposeBkmGhw5DbsiQewVyUhx2ZCNjtpw+FUuosLE6TrNA3uspn17fUfpBPz9OyagQEhdM/SJx0qCjT4Qpt0EigcNbYA+CYi8RouHqMguk0TsjeY+W/1SZ862dW45alA72Yhdf0Ugz+2lPa93RrMLsUch89LwUly15+tpxkGb65Umb0AKGLqbHVrS72LgQxYneQ1uu7Kl1CP4E8D66Po/H9O7neV25at6qOc/N0dLF3KtmWRtdkV21KG1ydfQ7lk/Jfpmsifmn1oSjopktvyNslQa8pNwXHh7Dqqu96+lB1uEQJSvn+Ag5C16XyA2Q+Psu3fxLuwOA9anz5cgnpOOkVVO7iIx1fSL1YMxWC7uQK79R40vbJQAQiDtHh8/064W+spS/nFS1r6mEK4kN5oDsf5ngecEGzVTwBLzYn60RzG7AGfog2rCHcAagnl2yDvgh5Ujfrc8qNNalo1TJD9eQ8fGD8PFOYzvLwR0vhvCOHpIOwUZ4qr/jDuY11/eUEH+OJNlDywFGb2/Cd0d8nQLo1MCLhPnUSbyeHAkgrTKWgXXceaWVqW6WswznfJPYUDhwtQob1wlsPWXC6uM3Y/Mvnv6Hryi5FDdvDb1ajVeDrnrduVWxAd1DvWpytNivQSMWU0pkDbor35+VZ8dWDwW4ThreB/I/mHU6lisFqkYxV/EkKm1YxRoIMrb9nl0FtVt0D8NdohPv8Rzj5sE4/gx0VkXJcSd5fTdrG5yIddvPmCnOvJ6xc+bVn6FtAebDmFYP3ic2rBnb9TincRc2Ahdr0f0xGgWC2FNPexglmJCACicz7k0Jk74ZpuBcKw/dR7UvHThNpdG2n1RHS2/fxgzTKMIITrnrUGbl08jfaq3dGmssxePfm1Q97oFDWuAr2o0CTEroh5XlwY+3Jrb8u1uBli6XVYA2X4yMdAthmWPbphyGWEoaA/kT1GRhjR3VVUlQ3+HhNO6VLMd0zHWQpTV+9ZVd3MXAO5AkvzEZp++DbR3BauTAyOu3MEFhxj2MZkUfqDysAtJk3XO8CwE2FB7V6RlWXk6No4ytmbwCVT5Zxq+bkPq9XJS1FflrqIurFURb00IL81xNwWCjZl4CAq/oLcWUSLA6fIX3yOH31Y2gT5M2HpR6cXiYp8nFmJbj3NexKktUht+2hbwOKDYig6/e1k/oLuyCMnLdW9prQa1xM2EYPQdaN4OquFQXdr6B0Y0LNA2Ed5UAkIBJfJf5ihSMyZzkyUaSENZ0YShZqzUKgyMAmbOvxS7UcXUugHQ6MAH7r+T5e4g10PgIO6CGE9DxCFM4zJqmMbL67bukxSCGCmhDTJKh7sXNqAi6IPJ7iJLnXA3G+8N79qcS8DjCHd8A0+Qyt7Cm/gMGKGG/8TybRD3u5UcQXVR2dVO/ZNxnWWDmn/pVHrQCPVl9qkmwaoXpNFUUEErP1YlwpXJWZnhgk7NLYMZMLWnZ22FB1WroEF4iMc5Ndhko72CnKL3Y+zCwyFCXG7Ml6FT4SPki1f6jkzc1y9/KqhfotoPt0F1jItq0MdCONiMAWesCwSwiEn7s50ajElBP/mek2hjYP5AmW3GE98nxx5DJA+/tdmQxWzpIf9uECP30rfDWkbzqO4s0wmkdqLnI97nl3r+E47pBCO4u4I44fT7BXvXXswdNw06T4lhXfocsxViXzrZacvY4wEW6NWxxijwxdJjtAMZTKWbKFDa6euPsbP/mk2YOnM5aRJlrIzwY37TpOdaFtW+R9g+kkh9slMuWBE5Oevo8ovbNuxZ6Ys2WaBezm9dVyeARhUHoGq/Mk8AuY0Bp8CvvPiGMhhGqdApkQzxcdXjq/1WDoyv+QYuBMYtvW/zjF4Y7k37+ynx73yhwKZUB+APZmpjKzEDHuMpEGnIROg8P72fdt0EKsVnYQiYUmY2zZM+xnUfDtqB9o6K/emE6SelUeTLo2YZ1i7oz3/MSpFNlZaZFXwZ+LkPGZwna5EPSN9wN6KaWG+vz6cAU2N8ViZ2h3H5fx0DsHuMBZn8rW1cZmX09Uj6kCRHxG1QdEXGbxHB0iYrcIBEjzMr8BJctLjqa371Ivgt5WS7bqjcjjvSZ2880Cfeo/FuLX+Q4wKdStp+DLoini0dt6JnhYtPGORobaHEim5oeJmyp+CE/GSqSHb2GG4bl8DEcFigGDitMeIFvxCddriu0sqve2iRzusBbqS8Ajyz0/Rv/0rkDx6h4242S2mXk/404jMgQqs8TvCxuagNqzaMX+sC/t9pXWpzZhG5hb4mQLjucV/d+btBedjO3X+pRW175g6d0IE3FezVsZ9VqjBE626zrGheTeWZNVXtejiku5x0Lro0QybBF/U9gJYwaT5keNcAxB3OFxGRruEXLtMp00eB4i1zphMZe54ePqeKVZ9Hm7ENbXC5jrxGCwqHWeMQHLnTF84DU63alZsLAMKaN1XuO7JOfqNQvUq104GsUtkU/n93bD987+IBM8V+/GI1thXxlqjL3sfjsTwDw6wIZUI7RA0zPLosn42hZEe05/Jr1YOcBZiHF5A+AeE5zLSRkvEdwKzQVVl5uqtak0s8Mp4yoLS2AaypGgCb3V9yJh1YGP0p6z91/JF4ZwHa53M23f//LR/fqrQEBWjaST3In27nTy+nZPduoj+S+i7ND2vRNAz0ntXzhy4au5qM91708mAf8R1Gnxpel6Yn/2yGOdJ6CeO76JLhb//5kC+JE5CbulWUztIfYBaQkc/8sZFbhlg6y7Mk9MKZ2c+jvliGKrn1U4567RRXfiM+cY6XCwyGne4Bfg883CGYesMAzqPP6LsFweaa3fp040/EYKbJ+Z4OLAKrStee0J/LkTek3Nqk27j6KsKlofVsBAgY1yaMX1Eoov66myaJgT0xVGZeFAC4osIE3yjmyUTKTuhTpHLOvuSHTPBk5pVEfddcMd+GDPGj5GumgIGQMnyBwsMt+PXFaCKaT8CtzY9FoysTaxULyJ8oQilznO+CCsTA5QvPYwyZhG5PnjbQP98jCCfXrxJMfl4U7c7addHwnvxZjqLFquJU/+Lz2EF9C+98Lwl228S6ESuKp33izdRHMfQ8ljIvfi84CNW376tSrxe3GjnQaRmhQOyBz44OVKC9HSbYLzf2Fj2iLwvRtEM4PM4X2c5UjwKNR6kDr8M3xMeIM+2Qz8iAnPMiEnlxEKGBS9/KeYZL3gabgNvClRM1rTGgH8p2vHRAHmJuFXIq5YpsU3YQ+qq3iFoT+jg7CUbgtCpWazSG3Lrcmv5g1BkGxMQd7Zog+hwtqB4QfzW90ndNFC3Egzl6TB8agitmDyeTEshg6XaWAkRytdZCk8/Bu0RlqC3EzIENVcmfuBuIZRpCzPLvNdaM7X5IjAsTQxN9dXjtC6OKUVyK+uY5UWjcZrzkO2RK+zrYvJIA4Nk9MxowcdGOaD0TP3JVgaoF88X0CO20LpXleQ/Hp4WSnMkmlAcX/c8WTt/QvLkYGSapy5IIbafQ2A1MPQHD6Y4caYiGdm8Kt2g5lOh67Sji7cD/S56qER7h8Z1oqWEthXRAxGIsbiE3nwnA87QTLKdIhOM4e8HjOVf5oXQTRWfcqJ6yfZRg0oq/tEKH4mkd0MtxpICe0WWIfYxrgrQgt/23jrl+6Haq3eUj6DfvkQw06DOyKMjt/2Nz513dTqJo+d/FO/l3/3tN1ENRw91IOfl3w2umvHOFNtuFKm8x8JI+81UMKcWCyuzHl+8mYli4A5NtvWLA2y7qpwxx+S7uHjz3W+++c3X30fUTnG/X2Mx1+2ABIO+9SBB6XzJ/G/C5LHOisz/5omQEUjspD/mH2QUCf7LSGMs6sOKqMYqgzH/qZIW85/CnfeyLo+ExEixDdzNsXh+Op/MRbdUbNSQR+DWm72jOvciO5kkW1+KDqfUwL3xZLSVr1HeN2510jhe92fXHBgS1Xzvl7Y0bmIIgzX3ivehh0krK3gbR3iShve0bLBsDINKbH8UM72IIkGIHVZ7cNRuDS+Wd7yDtBu1Zf4Rb740fWtC6jueVIWcVCh3rPfcWrowv2xoHTbZzpKkADF5987ACNxNIllLr0fuzYbjigsPs2UvuV9bHGkI5sL6T5mdWd5uLJy0w3JWKyYUb6kkr2CvjmzGm6FY6fe6EZNvO8BMzVdEVztpH6FWrlziCuyMQGMVUF6TAc/x4iU9nlIUBfEAwe+6lqAunnq8RNfktMdXk5cYMA2y5AOsixUfyNPc5g2sUargKGrmASLLdK8mtfM0sI6+GmnevvpOZaqjW2iq6WmmCnV9TVY99VVhzy2ViAdvbjC5dfRT8vDeg5PajcbNNk/f7lmtLSqphgKlklHPjVKjff02P4A8/FbjagzvBXeGnG3wbkkuL7pMYG2e//lICVLSKj80I2IDs09LuAN40LivMjSiW0eT7MaFtin4aZL/cQltXsgwzNoMw1QQax/GbuP1Ezj80VizmNQDpTjSRwqYUDHaQEKlrlZionCg09xLAey2C04H/AGovCAdoxY+vHyfVsRbyiG+MgxeRKVLEbniVbcRlxkoRT4stdOK9uNohMCpzCE+xd3AN2ngfgkjXcqDPVJjIgN/EEj5yEjTjNHYOXPLT7eCwlS2GP+MVGCnmTmr+VIaPn1c9qa+gW2MMCq8hPD8yftwzAfdhnge5J6d9aKkCmK92k+W/Xxjbdk8EL+wu+v4VIhch8nomkWcMSCEhd82oUtzMjSezjQwFu6VcyrCzClnA60hGagxPOnsfW41xDSO/qriyV0tKyg4cvXPp4u4py5FAAnuM05Pbna5et+isjda1dBsEZGOoibD/0aR9A4ii3j4gqFg+PM+f8yCYh4Y5vmPEfdzIpEdm3MmTsYyL8gvCasJr6bXvI+iiKK//rtvvkF8RkwZknAYZP38JADBGTdChqesKDD+OpTL9xLEhvggwGvygdnFBKmSZoMMQ7zEOexCJf6uj4dDle8YDJeSWvAkayL3Iw1UNj2vPsLdrOFub6fwc4hu8p6dQMVFcqjh2khXFgNtq/f3yXkZFKnRCLzCnU7IoeKUiQk121Gk/s68sdq4OMjr9LKhC+gaxOb19YByq5sMA6JiLpG3Eyu2yVUUfEWxFoIlGfzbIf01CIhv3xMMFS1FswAdFN+wfexHj4f46bbXL5SQ2zvFGAVNbOHhJbvN99znD4dhIFn5pbTRGWiMzpb88NW0L9ombdHuWTrvtqdatcLfO+E7u57GHHAIrV8AftlwXWbvAWPe7ZstD2h6iXHSruiuBcEUwCDtmRdQZ0ONxcyhcwKlLzkRqtApNxh2I4RpW51poJRFb44+lJayfW2iv8h3Bzi/iZGocihH287hPOSS8FXSizC3FlWR6w+eafd9GDZ3pCjcUyrwHxaFdTEaBFzfdedzpq76Q91HcSPrczah89gpptrcNh8MsahBfa4aIlb/0CFOyR5Fa+e4mOIRsi2NiDU5U7EmTS8f3SsgwvtewoMzT2CDn//RZYM0v2KyUqGFFLstq3WspAFJLGd7unOYqA586MA2I2zquSuwgTd5oSH3LS2qSId0pnjJE4shanWshYYzbClEO//gNHPbPTxVzx6g7xKrquq0t5SERM6aLXR0v+0Y0LB5Gv2Kmbb6VS/muj+hy+zdmT9bg1nmHjadXO3kTW1HhdUD3aNFiuRcu+VbG3OeoJ+hA5fFKr+9mT1iAL75+J5lZDDLd9xJZqvMtLuyQOBQt0CZGntQVnh+J/6wNSA0LBlvcjNyqpK6rMGJQBuozshIVC0o8S33IxmhzWd1zx+xD1V5j+lT8o0p7XFFyEtNMOaWCeXMfY0NiDAnYjecDiD0gtyStnUfLNn3OddwHvfRD+zoaEVgi3Z5dCiOdU5ZznHBoNZYhNR56XI5Se1PpS3vacDSI7iQJ/3nCc8Y03cn+h0cG/LXwXXYyR8fEeG6LXafjHjjCbGjRhLv6vu2YrSlA21bE9RNUjUeWPGWHdtPVxbHZzWI/U/jJn6265OHZUt0wo++2uXbFkd5BJxX/wx6wpmpJ7S8aC55sinla2Nmwz2zZQz2O5ZKoeAhsvBgS28k/3odkVZxDAcDEC7se/6OZTywkdEL1I5TYesoJa/lL1rViBSqczvrUKUPMq87R0Qua5T8Z8h00xxgH9OVgFHv9VWw54ek8FwHQxgJN/qo6PlTD3Sek3qMnv33JWoYhCbOP6m+Lrcv0SqdHFlvU3OvdXgYVzm99hc5fa1lMuUeex3oXzrMtyCcsB6iyhnjz+gOoxigGj1CrQ3Nh2IGcjv9itMedN1U5d4iV0I56L0rjgfoTIfDPwu6JZw/j6NfJdk9xpuU8QTgz6bEBxRKfCOysqJ/Ljp1Jcd358X3a+z9xb61C8cvpM2F+mOqyVffU9bCJ666rSrteCg4jVTCbF23CcejXMI+CERWFmJTj8BgXfrd08mdVH+cZ/GbqFGRtz/F6dg9tRKd8SkJtioU0sI7IcF19YHflbfcMs3zs4F9uhBuNu0OsMALHgt6Ag/njVQytOkD0Q0zlPfU6skTf55XGETmuyIeyGWTed6C8navVDX8jmVJvWUe0xEpbgssSRpJoMEqQBB18fwU1cf8IefCJXUkIu6KVsOjnC+7HCrCQVp5f0Ycm5Ox7AcEiTGUQLZ3iOw35lfX6D548Q0FlGpN97KzsR2mxmzLb1xn47bqS7XGC9XZlq6id8x0i7oHbbi3q3YpjKVmgXbWIVanNL722d3SfoiNvTE39kYzDt8TYSdTxSJ5QM8vPJ1v19kogn95yTDnUJzH7jadtZyxetpgiRdWO0TqQHeulhXYRzxp2eT8uv361ulKOlOqk99Krin6+rvvAEEkTVPl66Ob6Z7s5fafcsUki348Am/+/FQ8P6HOjjyyv5U2U2aa5zvKalQe69iBhwmBvrzAqJz/wE1b/oEbwlwQrK9+KCkfLMYsI28cHiOGtyRXUkwnXR6pxibHhMgY7QywXAqHMLpMkwPy/lcxHpnf2z1jujC/fYdb0RtSFdfn0q7YYfqoXg6vJ/ph1Yy5qtMe/TKSHtn+MP5jmVVJHEE0exCjCllB9I4+fTpz3ifTzexmPjOO0yeb+Wa5uf1IW8NOsqlacsU9/+yxUFyETEMckiOb+98/TppUepOcvYrMXBzwy+Pp/MpOFSHqo991FM+v63DmnOCJtPeG3TK2mWueCFiYZDbxHmkRMY7AjFrw27dM96hmOX1tzVFU9PSm7/iFMXI69sIOS0iLrUsQgiWCaBjQjHAHFgAV49p7m/6zuE2hfgQuavXDhy10UefudJ3U41DHEwukZGGCYELrZI3fD9OmCVWOJFh7CSiUj68QmLKVkDBGAZQoVyTLkQB62FAvJi7+WoTwV9ul4Hz4y4ueuhBCR0IVNfu+99RoYykWvXpD8uLgCg7g3bElIDYivWwvTUyTIwoN9bG2o2KPgAzva9iwCBsdC3LyEboNDvD0o5HxIuF/OOq7baddPSjqkjwVJwK7/gxvclJlwVdGKS1MV+6pUlWISolIE98nml0gm24rCKUA3k/m9mk6XEHAAmikBXW+54Hc5yFwvTUnvjG2RSwHbHg84aY9FS1e7ZArtdkww6MJNuytlfENpy0HOmDDAwo3VXoWJ0CbGoL0rBQ5euc/h1p3EUe/Y3vEVCplao05G4i5fdeApHHmlEKACI99CNPcDTc/CxKmsMf2/yXPHw+Ge+QzN6JTncM4YBk0DphftSwFhlms+4KiGzMw8Jb1NTf0ysuALfJMPl+rdtyUxdVLc4WWrTfSjTg3bfU/1PnIHEGVpOhvneZ+4uF/CFwOd+pxukXxfJCDk9Xeytx4Uh00Cbf24y5f+kerfbK/bwf8tA0aoHLNDsaL+FR7eDtXOJiyRD4xS4AyaVWXiN21B8GlPS9uvY6jX7VD1Y6ipK7zGg3MRtreqtyP4JCj62pK3OS5sW6ZJSCj4CXoQL5kOefani/t4HknIqcFLt5DmReCo+NDGZqIRGaZXRj5KpQ++s/l+rnoJACcu/b6avI5xwXa2WkEd0vjjnQ5a2T6LGXYb9f46MR3Nv1oRUYxSYbxY2EuytAA4vbItzOPx5jvni6uzHnLKPDeIFqu1deQcL0mumjl/5G9f5z9Y0Aum1/51/fjDR+9609z0Ind7BAbLwz3HcqnezLc91cSA6LmGF/HDowCPSnMiPwF459/aXweY0Rw7i2uan5wcBP9G3rcHVDvM+a7XaMlFtwl3GNAHRTRdFO199w9mbB+YhgD8VVnHsJ5SxPc2yKzOz+Sjh0gQhvQ4OkY0F/nQhwnY5KfjhYxzDLXExLBmZo/LYiMkkBVTAV+z7Qp4rVgYPjQF5uJ9KNOQw17rUcvGznQusTAYDX+F+D//d/+6cLHlw23xQgpC/gIOiMinU4zcyo+jN1Jv6fXDhuH1iNtQBcZ7NZj8MDrtt6k9Vb8hXcjhluUhNQSDpIdFvXeJKNeGh2KsirRLFKFbyhPNTeXQJRLylNuExddQr/AFTfVMZXK1ulMko4RXsQ9Mtm7BF+J9sk+FZrVAmGOJQ7vOycHix4S7i5oAXsTFXmfsHwSV4TI0qJFlVR4Gw8GdlLJCD3w0NB2A+yO/cgXV6Rb29Faq24EfUjq/w/Qc88kO530OWAO0F6wOC36oKpONaplZNdloucdwMfShR4UIOSw4BkN21NEvG5bIe3m1YWxLdzudobRxD7GtjzA+XotsAZls+NPT1Ul3S6k5kC6Q6jfYazkJNUNsGmVigr28Qfen8fdGOwbfPmouD6nrZVQOglCipQ0sMeu+ycU2T3H6mlDDaCX7ZkBQWn/OyB4bMgMCKhkAbQEBIAxE458d8P37GSf74SthNF0/JDAiR0/YL4JNMOoI4YJDoHOlscG7bHzfd6Q0vTfvWXvNxhMrw62/xBNfqEeqsfU6yM5zaiPwpPQGf+4YPdsn3nYhR+ONTBs78cKZ9DJH69Z8xPDcz7w9gQiOKs3c5WVES3WtD8jhc3TPz+8OpkpIJAlUBxzN46l+2baoKuGD+Ug6dbb2AAeQ+3vqiZrmqTS+9Xi0Y3dE83QjCPypQCYL2UOALEuf21qFMnjU4btERmYVXCjUWQ8WotUSIRphPEqLqSln+xQIzrJLKR2wzA34UXbMfVBgdZ1lgxscGVpIG/86TtOCN8232RHiXu0J2OLxacYtrYaoYth8wj/Z1BVuu/09EJv1TKficOYXloEvPBJy1rEWKrlO6WxcJIACxQZRAf90kxsIP0VbADaEuCUw6cPs8zaY4r1+3ooKVWbVvgADHlJt9qr5/RgUiz37dvTfMDLudXaiBcQ6L1N53wAhjyUW+2HWUWc9yFnGUffkoD5KXv3/JQeG3quyfLkHvDyDsNcckUdoM3m+alKilG0yQuo/hUGoDlvBDbUnlJKhezIpd47Mz8Ufrl480WRvzEj7OHXMSXTuNBh+qEV/wH/pVRR9BfnJQuKJN47KZPjT/coIBwLrbGXcaAXHZFRqREK1Z0VAGpYnOyTznphJLCemKSpnVSvSw/njgeWuuEBpkwBRYDmag6L12hPyGPwPHQ+kosxXbt6PC04c+Jn5aPzWIr0lIaG3c1pSGFrTiswhlDDQbZpmtxaM+fBj7pFSJNmTpSNTkszyKGWB526ZngUwg7dBPd79Wvip13L0teFOayvEBOL6zQJeIud9KYzoQATnG5f7PdnQEKO7UW+cQYMkjVf6sAn4ajotWfUJBjg05Ki0LzIxuHXknQB9RB3IPrxmGToff38hCFhkkqYLVBghNoK5FzrSM4jgaCR1YKP3/39XxEBUaSxQxXhye7gJi7xBZLUe+ImhnMfzHRFkLvu2R2SYSFu4b3JUPC9bGs88R6PTAMa/HA18rYmr/qRR23qB+IMS0RxBJQt8PajuXL1w32sF7dbOfLaH4yI//J6TkQdfR0SCvYILEwha6M/+lvWPk78u/L2imfXJyEL5GpDVBjTBjgjaHQYeRrODqlTaY5Xfx5jkG7RKewvPgurxYyJvowEueGuOHUcWSMTso25qHHafLRliZ0o83SUp7Plqzd5m5YQLLK3nlbuO6v/cLRXJajfgR6gbmtJ44e8QuPZYgAY2aJzf2IRjtVrMtg7cmw/StEagxOvtq+ZCHZyMkVO4Fhil7HI1hKacU/SysPlDpttz1gJnqbx4e0pVYinIUYTM82cjCh8bgrqFxH+bx1BNbps8qrMqytgAw6sAsxqRTy33FeEfzoBGKNODNuH8bGWryqDpFuylg7jfG1g8MVk4iRtPa3x643sewh23RZ+Kt2iEu9lNsVxwn++8IYMNKTyPie1Uswbw4q5GW74/Lt1e559o1kgQ+ysDV/YRISCP524NtZDWKNj9KmTegkjT9kBHwTqkRWhzLC+JY6VJ4/ntgLQ/KPJ4Lwl87bcFiZO5d6EbrB1jzGh7TQgKyx6mM8YcF7uYtUKrmcnMD2Lgoy0dTdx9DWJL6OI3nUxTBEi2OQIC5tjeg/8cszpvyJ5AvofnNnkmlD7ULNB6wL7RKIzvhv4GdoOxvQ8xsfnvhtW8kT7/FvD3s49lsdupYBq3NDn8OpBe2TEpeezPzY6i2uQJcc7YUFuxr4lOGb9UN6agWHPtN/Fi671wBhohgGYSNVSRynmVuH6h8vq+Qkh16haT7c5Q8S+hfplhc7RprGX4pB77sOj1fBsb4EvuxFz16XLoxB90dXw+XMZ0+beVB2eU8fqoSyu3NWSYmovdytzlWOgyPs0PyTFKS75DHEvrY5rNCTMRP7FgUz0uceyY00yfBSefAfdveHWHAJJvo1T1Uu8GPi4qwdsmCscDyBrpAnGXQXmqzGz9cSTBdv1QBiDQqeKkEacCRA8QHSpnfABlcCCYXAdxTMgFpKIhiMXwUNEH3rHlA1x9I8a2LBsN9NBKhZfTJbBEUnPrq7xupuaK2JFz12dK3pu6ILobkU+kVFkbM45cowYPZwhaq2CVgmMfSIbjULauuHQ0K5GSwb0dnfojvavW8QYYB7kBaiuV1V/NBMKzRbauV2GltaJPCgt6vb5aZeYkt1VdCcZ+yh5YCnafe2AK8v3IOjdY6B2896OZfj+xuKNrOcyY+xmdWC98jo3ToZVSPiiNZXQ3e8Ilth+2XDjM7a6V3vZMURdR47Up1QWJsKdrytWciNPP0MzrPSAc7fJK/msHn1UnhVPP8NyoJyG8rLBejKh+PZwcEqU8+VBOTGcl027nRjFe/kAXXCHRU90vcDYXpyTRLAJpBngdqT5ZlORHEKx7TWPAIicMtfauiXBJ/D2fd0SK3ZgSXO5GDlyxJVHQHwU0EOCZ7fk3yH3n05n1tIs8oEATlmzcAT+7ucFAcKO7G1DmE1OsZx9qLATsW7mNyC0h1PvkqIITGsWGpR6a+m2WxS2UHa/DQOpBGjbsKUMWEPiQf4PyfGeRVsQkP8A8NDnXnK+DarCMJkJnsackkigDVvVkBpVvPnz0/wDAfngxH7t5gY7bE48EpRxspQ/PO/1DdqMW8mMRRB0+327O3wqgVLGjwLg6TCx/LEEhUS8/BgRR5wLivIl1BQYaBOttkkhShpktul98acLnz+y8yxgXe8OeQI7zvzq9LFZJVN6W7rH/mjyAVe9F4u8vOczcL8qzRvpa2nF6Y+BStaAZqblsTDMn3/l+vP7Ed+rUKDYDjNrmuSb1oPM3HqQ4b9cg4yps8l2nGoOWSUbCBwe38j0k+J3z088+S53vqj5entC3dF+1TJroLAVP2vMgaG6CXEzrDHpqI1WHGxXcWxFs+kRt4YwixsF51Q7I3CPcWkfX/0fYc1y7L8iAQA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/ps-sqlite.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAHVRQU7DMBC8R+IPQ8TBhjTlSqty41iBBLeqSGm8aY2CXRyborZ5EO/gYzhxUggSF1vyzszOjGNXESprZG7jaZRrVVk8PM61cCVVmIExjtktDhEQhq+nkaId5tmW8QSWPuzwbeoJhqwzCverF8ptWhiiPbFGCRBUSCXNU8tjUiQo5YpKL8wREIAswIJwuskaEOewG6N3uDNGGxYHNoTblvLNfX1W2GpnEF956LQT6QQqsu2WP17SNO331rzj1El7kTK0lr4ZMi0zOLZSq6HD8/HzIhvtl81xPboZLS8vxqlf2ezjOB77wv7JEJqGVO9ZKQVBu588mAyz9Ep9mF+WBtY73ATh7xY+Zfe0DIBQygRSNPOuojWdLB9qD6u9aM39T55F34S17eglAgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/registre.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAK1YTXMctxG961eg9iRVJFpJbnTlQJFLm5UVKZNrqXIEZ7FLKLOYETBDra1ila75CbnlZItJVSrXlG/af+Jfkve6MdghRd9yIBdofDW6X79uTNWE1Jm5+ZP58MiYtY3verc/eXXxbPLUtLFZ9L7bn1x8NzuZTyFJ72rfORHgl4IrV9eY37x38YJtyBaUvPdBJ/9xb0EpNq+uGr95YRPWH6KZfDR9cOYSErOwIZn6149/d5u2bqLtXB+xlQ8Ln9om+Msaq05GPdkxNGG6aRvuOLPmaDYzdVPZ2hlsu2z6GHxnbF/xFBe6uL11poXYVK7rnKl96tyebNT+9RBy3PTVn3Hqcugds3dZN5f7kxezsxeikK0ql5IqNHMmuXgNXXki9odyC9PatGdeb2+jX3r3o6mtqWDkBmrtzLSX9V+fu3e9T3o3mB7THcVm4bhQbLP9h6moe8QiGNGtfXholY7cW9j019FHPQ2a987X+2ZyoC1s51JrKwfRVBpc3UV7bWWw813k2Jlsgr2yHju3DTjA7uzPXNX1WDKhl3m2ix1ND/VkANbq6brm8q3rzh3uucbkM/ZMlO72VjaTCRd920a/m5G0zykGO9O6UUb2JyNru0RHLCFwAZ4yuEzoeC84ofOhd9kaep6L+5OsSPz14090votozy18fixNyGwPQ6RBIGeoiGiPjYREHoPNVSKHiAXPwqqmknN2xD/AeSNCrI9uVduVSzoLh5xvb1WCqcnoPB7UwSm1K9Pm0s0wimtLPJ5qgzBp1vAn9TrMLQhrG1fAKoNFGgj3jecC87jdPOEqaL6B95q+awRJYgx6TgF0lO+6/Vguaew3iLArFa6kSVgFXAvhFWnf6a6DIdj62FdXniOnBHpvltofQuIkXNvaL9wI3n0YgiLPNTpFeYO4bRCTg2sXTdWvEfCw0tHQLJ4dvDH4cuwL2MkjVDOoDrQH3OVpFCs8ZcFJAKRCD1f80EKDshFIQgZUmXVDLkMUvZQGBjs4GBAlVN6A4Jr3VE4DdRdsQ4iJV5zjyCkDCj7PcjIqR1RNjB9qcOboL3uWcd2Zhsj2N5PjwfIgrViB9ESFV0O70Da4+rgs2pH3znPG4sK1ixzbkGG0K7ED/s2LyyhlxZWC1Y6M+rA7ldjkYGW4gpjCP8MCTDrSFi8EvyvgxHgCtUAb2ruQcxu3bmsS3UtL4trTxKWWt2Pjjq5srgG/PTNDiGZJwkZAOdgGkAHXIH1ub5ke8H+gnEpQaYQfhacoEBoRM53LBIzPJPqRv7afwDLizzTwKbinxeXs9t9d5DG+8rp901/WaoPpcgkyFyhIkpOIvPaYHtxaT5iO+8RKK2AnTLSllLlufS0mkBOWTaiGacdDm07ABmvUCiBGAbq0YKHY9a7m7WIjl7qTBEx8PxIibGCN6AvZYD+nm+XYktvLqGZ5DF7k5Ct9UiQA4gQoNqxwf2azq+2ntSvRT8Vz4JcwQSpFOQA6+k4bynUxkgNQCGnxg0zZUbj9J8IX6b3pE2uJa5CT7syiIhPDkG67HiSV5NCD0qGtSSS01HRX7OgdZWBAgxsiJSfb7H/d3C+GzCz0WKZoiv7xGZIupVLu2CUhChWJos5e0jnMp/RR7zI4VY4959Jgju2l/7rXnp6YFZLZJnhOGqKWNRW12BvTBr20vWX+90Sb6qqroSw7ZYd75Z9uU/tVEDW0QeezMQgIPI6uOdLWFghdkMG0ZSx08oLvpTAIcmvq6852Au0603kbwSvuvqqa539vnj9/rjM0Fose6MhWabyvqEHkQAdiJVeXxGQNymf9Yr1geFmE21uUXGHF7aXC1KxiNK0EJmJEBnK3FD4B6Uyi6fTzf7KdmczjOJSCIX0nrWcEyDJ+AqqJEfeWc9DUvLT9G7BR5boxorCE2i7z1QLlV0hqDl7zjkC0YRiefj8jAzSoMsQa2rjH/ffA/CDTa4mjbH2Za6XB3FVT81Tuf5ibQygxEDQ3mw42y6aTkulSthNIC4bde0W0mo67sEjiltIUE+dUNqIKZ9ao+VGTaeWZNCW81pZAoWt6NRAbzOwEsx3KbJyVyXAcYiMZX1I/gKjXbjdKQeYu22987Qmc0eqRUE5AKeE24mb88vLRrxQYR8QPquErfVQtXOmle6NiaNWR0FS74+VkPdOU2mnoaUbwtRR5LCWkJUFTeEzBmVPOYekoMlcOIHK88Wp7G1Cwg7i0Eum8I65ySwkPJekamYjPUzMZ9eRCbU58uIs0yS1RpdnTba5dpCHXYmOKiwwXYx+vBYSC8GN41jEQpPJGPXzhdsRAH0Bk0pgt8jmCTEzIrRFwX+Lxkaq+Ho2mQRFRgS2YYCTcqTeMPajgcMF5bNpvQCVC1DsqAxKa1qxkQBMCAA0SSMk9a20rpcu++YMQHf8qQLJXhIFS+5wf5IRzt+yTuAxP32Cv/UqTF4kDIyCzjPvtJ11+5xTd6KuvzDx6JiAFjzxzVpGRn0ZvRdJBxCoUo7R3zDWdFHSBXaEJXs5L1OL3EG8ShGnopmBiXSRPGpHplCNXPTCJBLubx8uql2rlA2Q+zJKY8BVMVeY+vbMS0MWj3DRxEXPJggj0ILyvzUv79ndVXkzKTw5htdBMoBctupfL/rbmZcoXeg+ZXoORwDkYcj8iYm0TAkZDVG0vzyIN3MMC3RLJ1oxRjNdzjuPclCjeccBrPCT7MROk8qXlWoaYdDZVDd+WqVPtfzFN69fdLUpBO9a8HJ3KoWmk6dxtOo017cvXju5UMhaLuZy1kiiS+jh44gCqBFl5D6bl21MSgresKXLaHL5vLEqBMKpezhQGDBp270Djg78BbJrkJVDVfXxofGhv1KEs+V79Vl0DONX8YCNq1m7QVOq+yFugtnX6foViH8JNVk55mXyyNzql8O5QSLAUQZW0/QTf/J9OAt+jyJevSqiZpOKPDxUeOutgVOVKrRiGJ/DSBcyO8gXKNNv/5pcgn0Y1swJLi6zj4zffTs+nT6h4pVd4fHZ+ND03L/7yhI4ku9Nto9oOKiCk0rmoIV+0duqKZViVtWDVJtFZ+6q09Xj25Y8CUqDCzz6kLvZKw2O/L0TDtw4vUla9gGNrk9Gl8pnDbn/GkrT9JeZ6WrefNYxAGKBuuoJ0gd3opCTay+4L+SyZa9OnGtIo/IhkVGCVfhcVRTZGvlyMNhlr9oUicy205C2nxruz9mI6mx7On5rXB7Pvpxcknzcn828NKCMP6RM5DkYt+JDNUf4xppl8PKuSkkNNYnppW2IAyz//C1Br1jfm8y97k0c3Xz/6H3f249vOFgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAE1SS47bMAzd5xSEVi0wkwN4Vm0nxRTIDFI4bdcam0EIyKJGopMCRYEepz6HL1ZKSpyuRPHz+PjIXfvM/egwrXs8kKe4x5+C6Z2x9yFy4GTu4NcKQEgiNmb+A4u7Yy85+T8v9Ai79r79uv2y32jKwIJjbMx3jInY57DGSNDcKeapepewFvQ24z3anAF2rNUfyquOxB1hTmjVmCeZp4KTsBMtf740q+/S6Bp+4ly58SeK7D0O6OUW/MSD0rdeUmNuNuDwauPbOE+pNOqda8xHenXEcpz/vo0Z/jLFY44tc45woO5IWFjToALjLVoc84QQWHmq9qCKS23haCCxmZIy+cy+sEvVrSUJgo3QoQheG5dNDMGpMFqyZxUrFdDDUp10U9BTCuyVvO66tAp8VoQjZuK7bLfZVrgz+Z7PCvajGrmDU2HXL5u92k4lG/Mx6OXg7d+iTtmYbf2psPoFylIq7zpbDW26SBXgmosC83Tx5iPglFQ6vYNq5LORaE+WMjtHHfpOqy9GgR7YsyM5ku6kMd98aQ9JMYPAbThdhlU9yCexzhWZwRP08xTQ91bRIF909JgvI54I0IPjzrqi+5NI2FIS9BjXZvX7/cPqH1P6ZF1AAwAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVVXW4TMRB+zylG+wRSmwOkDwgqKkUKUJLAu7s7SS1t7MU/EbSqxDW4AeGBS+xNOAnf2LvZbWkRSFU3tmfm+/zNj4vomXxwugzF2eRy9cZWsWY/rXijjXZr/hzYPyuunI26rq3xxcnthCjo4HhWvDpuk2sPZWzaA76wgYk2wdlZcc6eQopCFdOGTfsDrp5W7xdkfn39pvZKswnUKE/tIbQHYuN4q8EJkehTVKaimqODxRZU4cI+IJDbtQcmG2HCdLk6RcD5+vXRQDkHpPYwpSWWKjq+OcXFxEFvje2XZxQNHW9HtdLeg4MuNXl2ihpnGys7IG9s3LOKhD9sl9dKG8J/t+UdbjBNtw42hh7QzYo1luT6dXGSzucJvz/NbNzRuzs9t2aj3U7Muh0SvrfmbqCbJC05BKYagjG9oIUolfTO/Kv2IIkMep9Iko9N4zSkmz4E/GDGSCNN/sBYYfPfIdygxnIkhNIVj4R6F/dOA1jRlUJFsqjWODaVE/QOrlK4cjRdJup6qCcpp4RW2kZLvPP0lYskVwDqXvV5L3jicEzGKtOGUzm+vRdMhBklETCyu849sBKD1A+IWHMZYLRiNNGs6FaQCUucbnR5ndhd5B+5T2roqq/EHjkPbOKwJbT73y9BVtppxC3V+VX7cyddEwjCNBy7VkqqdKSlC+bHoqfGxqSM7288HaRDUSapZSFV390eqfCeTxslqnrYZ+slbzA/4LRATtReb1WQ+lMAxgH8a+nwsmy/+9w1D6J0Sl6w4aTlQt3LaBoQckm5UaV9Y40okVnlmpShkANJ3by1BoXELuRYqZTSkEkRmtjJYrMNzZKj6Z0ex3/cF2MF48d79YVv+iHV1y4ID2SnPcbr0umQlMrFLGZS49oPdT0GP6EdhhF55LkfPEPmHyGG+QsAmmXNTYmpmjBKzAl2+74dwWTJQTv+fyqjwH9l4iQ+kj+71//S/k9DZHJdw8x3mLldTyww9EYDrxvQQFMuBUmvQiOvT3uoMH5ywm33ohw51dF3fFQso0mz16eJ+vQ0lSD5SQpOaXz9lD6KWyP5uElvUBoXAabbmvEETO6en01+A6DopmBUBwAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/brouillons.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/concepteur-table.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAGVUzU4bMRC+8xQjn0DQKHDcKkUoCi0lhN9U6tF4nWDk9W7t3QhRIXHlEXrjVDVP0Hv3Tfok/WzvT1Avyex4fr/5Zi6uz/K00tINUrlQRtkb+VBKt81kqkqVm3dpboyUju3R9y2ivFpZZRMGJ7VQ0hI86WA4pMLKTNW/LD61WprgUKrSyoTVLzEUNIXmi9ykCbv43xzRuSgrrpWTyHDUyfCTxsqlcgiHl0n/gSduDMr3DlGAylVFYVXmldetGOJbKe64XfqHq1YkzWMJcLzPK2u4TtjnKND15RTqFdeysi5hX6IA+3rdlKxSadAn2jwJ0kJxU8LHACmpNfRHiFoiT2Vklyj8J2y6+Yn4G1A4qaXwqKGHet3IZqPcAY1Lq6lApcRjij064/dR45MB7KUcRGBRZsKODzA/SvPqVksSWolom7Wz/PM7xNwdRv1sPp16Xf0CqIomUwTZqy8rVZYbBUUDuTkcZBa5WSib8dCKodEH6mdCbHfbjEajfTokJiSiNQBR4r8d3s0uawmyA/GQplCH+UrnENIhIQnuBE8lub/PP3hRaPWtwigA0B2H1FQHInE/SZViduTqdcFtvc68YYQI6Y2f43lRr22oN8RGU4j7E1NqcJIt+0UwChU0zoF7QvhRhtH2aCDnoKFgqayPMW1hM6haPsDIT6xCdzl+gEZDrUAo+MJTVy1nWiZ3YVvKI3UAuYN1bjoAoklwAcA9shsvLkbDWDNl3u7ao+dOHP+jn3m2gQHxFYqkVPar14B6y004IH4/O7mnjAkg9xgR2l4gOWw8ArlZavwdonvBtUBqADAOEoxbfpWWK4DvEn+giNjs/CZwl8E2kErk2ucloLyUYTXiRsca4TGfnVzOJ519fKVmKODLff3a2Y4/TcanLMyvsQvjcAVWFBPkzneHquLN85jgu+RYuS7E8fnV5OTjjE4nX7ucec+6lcp1LLNvzscRaJrqNTRm6U/ngCHc01sQEK73wfVSgZTKBOL7I4W6sBOPCA/ws1vrOVr65UeCfapfaR/HfDgcNrQSdzLjcMuKHPvm70bql6y7zaQDewudo/gA6dbTzvutf6HMmp5WBgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/edition-donnees.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAI1XzY4jtxG+71MQOs3A0hizmzjBbOxAq5UNIbOzE0kZw7B94HRzNBx0szskWx4nNuBTgFxz882nxEqAXHPwzf0m+yT+qordaim2YV1EVhWrWH8fq69Xr6q8KUw4y82dddavzWM04WRky7rycZKF7Wis/vpEqWijNxdqtGCG8apxara6GY3B01m0lVvr2+JHJFSuXVCZidGoSCJ8xERdm3ChPh69b7N7azzMjKa18e2/Glq+NCFap0kvbeeP7S5rePfp/vg0y0wIFjqhadT+nYkqN6p489XX4gEbC1XjM7raihcqb9RdZxXs7N6U1oE944UqqkwXzKm1z3DEejCvu/Wbr/6ZjlU2WJ/uz8eZQH4n9X2ExMTU5nSLS5P2qjZNVO2/EVmlb0NVNKpqlDcF/L5TulF5BfeghlzSLjOlcZE216vJ6o+Xi/X8jLXf9VdYt7ui3W2ND2Z4D5bKTV1FyLxsd3V1yOc82cyS+cKoAC2Gc+qMFxPB1BQ/HNVeR9PwnbJ7Xdah4ycGJfXj0bSJFeex3UVRBX9iVcKzPzcGSUTmn5PAdWVdnGyt36AM1cnzU+GNiXfTUceJihJrir4oBjvmfkHEF9ojmohAtMgizn6RzuJG3nCV0UJluG4W229B+5RLShN51btB+exFKCId48jda8QacdKFDcgt6Ord9w4D9f1/1Ei9xay3sPr+O2kAl8HE3GVVrjemI/Hml0fwT+v3J78lIVn0tPN3OuL5O0pvTaZevH41ZKvL+UCiNujuyW2FBgvRHMi9GMptvHb5kdyH1uXVZ2Fy/vTXT0n0YC+RDQCAuYsmpuKnYnPIQOWipYKuNZoWHWvcJKIZJBg5gkddPascJ9OjMINQuX8rj0ioh4e3y/JtjR+ip+h/UpaThwdWsUW7JRUod2hhFVK0wsQdypLruP2vM4nIZ11V0tEr/CkRLKgbgmq/UZlvd6mnqpoSE65YGkl77e0GsNU8UigO7XbeBYnbFTlARRNItN+JLFkXsRViRzDn4rGciUAKxCUd0UlIQg4FS1MX9kKd2DHtxqqsACqnXJ0zcYbL0kpR/o83LMOEN3/7R1e4OD0s3NxkFnc4RgPgM5GHIqmQUxcfNHRNXa/a3QZSDGp0/Tq2u9SsjAo9PACpqOZJMPmX8CIkREV1AZrNXwiUNo0tSGkMXShvPScQFeg0KzPd+f7aZkxYr8yjKWuQPxmdPx0/+9Uno4SvXGwvDfUhzJ2gUcfUz+NOD4cV1GEspd9POku/F87NsWF+PLcoqJG6EBFxuRMY+n5Kl4EzTWnoqcyaC+XIsiNDTv3uXXXOdgq7gY/6jtC918zEsKcGUadZ0dpXDlaoP9GIIgMkUniF8TKh3jftTtWI8bCFUESbIE9G6NRH336LjfaAsbNuOGikZKF92m/4jdbdgw+5suJUYh4xjAaD95tYUkszb2RUmHEPShMgZfzqdvOFwP0DYEpkl8cSyDMADLVg9u3STS9oZXluB8NKTDyWIW4+nE72o4D0xP7pHNxpP4bMwvZi34LdgDDQOODikbcJD+PnNV8Bf0Myol4BAtIBmr6EkAauBFtySfZhVlAmPUrLeqHrJsM9Z8yd8hqiEDKPiFoGQ+rEV5/Z/LTTsshJUuKrbK4WV+v5B/Olul4uXk2XH6k/zD8Sf6O3GU0cKVn7+K/Wy8VsPRBauNyGunJWAn1JlUSSIYlSxjaEE+K6enb27DdUeXXRBAXthH1Sbujzu8JGBgU88jwOJtqQL+W0hg/duMoTBfbKdgSpI4wTiYslAbhXAJso3BRt4naBR+VI/50srlbz5Vq9XqrFB1evl/OEbVyOOhvUJm1+9Nxyfn05ndFBLtM4uG4/S8LDqrlFmkMPooHBrCth1B0Cl8ljBOaZutz3qzd3TSA02EuBwQSe23G8mxFzFn8AsKbGpne5vz+V3vG9Zb4NTU31ljQku30HBuphArsC+HmfhPgIjfbkleE8Zjo3Z/2zTuZu6H/vpd4SuB9N/pRt62EbwsAzGQaEQicHdqhOKL4mDOHs55V2zhM4/5zqurGEiYgejQ7c5EOMGcuIRmZpdnexMUXx01GQtsm8rcnoihdc5Z1uiZLx9k4+Cm7anazJ4jF0ddU++HCT7DqHd4oxW1bHUWCBDrCm/QYGSkyJ9OzwFxR8NrnE55oatd3RTnxoLIWXnJBVmryardENQzFWhRraBKY5HiNn9/TEUOC7zzF8ElJX07fqUFCc4ulQaOg6jXH988B4J6uDL8Jk8OAsffnJYIguNB7fbgPdQmh3rJlitWfxvt2N8S6im3Qa44VINzEo+Yy/XWlx9OkKa1+SyaLhMfZSSpJ2kjlqaMOshUMPe37U94+CcGjZM7h9hbGkZc/IMT3RtV82vssc5o5oXpFoOTgc+o/MjDMgA4GwWIobBzOSO5g4+e4yTf7fvPnky9PnT34AMoO4gIkQAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVYy24bRxbd+ysK3ISCCQHOzIrBIODQHEcYyaNQsgeeTVBqFqUSmt1UVZfM2DCQ35jdrCZhAgRZZDc795/kS+acW1XdTVlZZGGzul733HvPfZTOL87qVSiNP16Zta2suzS7xvjxyFYrsxtN1PsnSm1MFV7W4d6U01H8VbL823f/xQ6u4hK7tsZNR3mkyt+++/eDXUu93daumY5OOK+cWdXVSleNly0Q1NjGmbSMM/L5u4fkREU4OlzGg0NwlJmwpNVPoVGGviqxdskffJb2ujJ+Ooq/IqK40e7aAD8wnJqiCc6olVGljmcz9qreEMBG1gYCtq7e1p6mOU8jFSruHqzN7AoYlubewANKBy6nxXavVrhNb137g++EKtMoOE0VdVlXGWio7F3APa9ennz9aqGmsNU6UN7KhF3SjOg27Y8bo4qy3Wfgr0X+c171LqFT7X96NY6BFXNLg9vuDc3g+U35Gxim/R7+UFvt1MeflL8rbWO+UR//p3yNadfueQr/88qLr0+xepwFL/xWF7T30jTWQTiVMnGSdli1+6vQUFvC0QoUVSsxT4J07ixOz41ANr7hiVvs3WJeEEEbHeB+VV/d4prouCvtE4bGuA3lz5MhKcrsts54b+vKkyCyI3roFAap3Qq3QfFtY2Dj69J6L1Yz0cQi1Wu1rfHV7s1E1UGFxmIfts3K5ulXOqrE8V+1T8YIG+NqMOjjLxDq6+AK08HiFT0qrAuI6egf/MEnaFDqBktyIg4xrQsOoN0sDkRQf890tOjGMUj7tahvv07HTUQ1szObLRhY1m+NG8PsRyNZeG7W0Gs6GnMTvMCvI5G4AQ1iauAvdq+ML0wlGjzPQ0w74YDLZOBOMaLBvhdiZoeJILdvS1CEO/RtHeT2WRyII1JY9B6OBL/kUL2vPsBvxU1tfe+6oje018OF3iRknA5FqOSaLPAdabqpbeUf3vPJaYB5e2Oo9bzUCEz1z68Wy4UaS4jRhI01Ja0pu6IH/qaLUDZw6L05VheGmVpiJEXzXbDkM6LLMbUh3PDP8Rcp0vcBfOg6jwtBwb+oz8iQ9WcRm94aVwTohd/2+8A4g9OFXVtJ7XP5xcS9obQiMe51FB4/RQ5y1R6/MhGJda9LUeek8o0LwsY0p8ZpN0IFpgfo9keGq9m1+yI0mD2K8Gz12CWS4rBJuOJtRHSeRh1Uok8wqYAouy2ZLUmcPKR/HUgok84BR5zjelZ21n88TPSmmoOc/nCPqWA+zIrQMlYPceN0hNAnT4AQiQT70qryXAZDu7vV1sBb0SxFXdE3yB7J5+2evvVZoXYfrUVLzm90lQvXjMQ1qSImbEiTnRniKdy+tiC3mzuT8wkdMyiZ6kt1KuPeBz7YexQAInd64Dg1Pbz0bCCcQb6JQTy4G+XjPTLKBxYPyJFyhdI1EOY7aZ7iWGB6gT6ynopGIzYO3zELJjDXrkZoX8aif5qracrmzAwpsKYMKyDvtRx6O3oEoc3MxUBpoIw/Vq/r4CVFSSlj2U40muSqA8L6hmbSZe08NCvoJGBPDnAm9z8Yt3uW6NzG9B2QGE6WDAxpyHPL1OqgRjjkXz9vok4CoiI0oU27h+GShA7FmgnOLTKfX8Geesj7zgwsuJnhx8KLrDAZGq9RXwJeHJ5lRWZXuloxTzpJZkNWsrGoejbHjmXAPgHoYk+I8tRH5hxKIudYL77y0t94GcWTuAa2BteTz8fny9mLs1lc/WZnq3V9FNuqrsVLrQzT5bPj1LqoqqML7UdkwetrM5CE4mIyRG5PDusPmJ1GVMoJLEDllUwKjbtSoStdfutprDiI9Txo9hFOSnoa5yYWnoq/QgcAmQvMadfKr4KwCz+SMCnj3hQXrC6+YRZg7no5O33zr0Vuo7rYYk8CpI9vvtUb2H24mXcz48wZQTrnn2Qfql4HIJ1IpVjbnREL9K1a6Nt8wSjBWLIVTk1WNJHcQt+fHN4rnbXhvXnpUTksbWW3xaOxeCiGWh9onLbSZ8OFIZpYt8/YY2cSglW55x7U/bsw1LkjaW7xo4pJj3jpOZhk2x/coPHPCqW0VCL/YOF68pjAL7KjpInqDsXnQso/ZRIVFY2X52yaexuxFGO9tFrC09Vv7UqNT15eLl4slup8eXI2W75Rf1+8SbV7aKt4f6pHsWOWrD0MNqYqI7ER84KBRIm7qtLtz00MJE6i9DNe7b1tcuWDOeuNbuJTaPARu1S2WNNRGkhD1784Jd/LUyWCDtvcvKWXGzZe9JPdAy124DhqS6YhGZA53Go3DNaLPIzdkISGGVyVAQzgwgQp77+jW5v214bUYGONZ3pXkQ7I0lXag6s74b9faP9YQc+K9ZEj34ibqbygN/AjYuU0DlgeUzKMTZBMP4uPyMFTK74WC8nikveFZnRywz9JoCy4DRMexIwLjSI+UVcgSOEn6jrYskSj0/gjmE1aBkB2lnmcJe6O+pSGTcMkPlmVfvqMYfnsqZ6QWSKbrHKGJANNjwdgPydYGKPy/btvrNXzxcX8SGop6yBPe9BZM4FEIX3WQbmBoKsj/EOXrujfVE7QntzIm5FF1A7CMr2/TYUG8QDNn1iRD2KXCTNRuoOTQz3/EeEhomHa4CuibwlQnYpG2kbS69M8MsTy5+hG+3haPLDsunboWeRaW/E9LF1WIhdfxqmYaFKPFrsN1+xLn3w4+uLJ/wH3KOEypxIAAA=="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAH1VzW4TMRC+9ymsPRUR5QGWE4RKILXlJxV3x+ukRl57658QipC48gjcOCHyBNzJm/AkfDPezW5LxSGxPR7PfPPNz75eXvgmWx3njV4bZ8KV3iUdT6ug1bUO+FUz8elEiGRS0HX1diJe+Zy8m8iCaKSLwmoR1fVh30ootdrl/6n8+fKjmsG+3nXWKJkMWbz0bRSNjiLJFbDNxDbTv3GN3gmdRHPYK6sd7OUAuRvUlbfeOWygkygQsXxzzjd+9V4nqLL3Vho3g0LbkSIciJWM+JcpSUIFNsS5VikHwNRgZ84Q2WJdMUPi8F0cKQqIU5pGM/DZgEL4LNZBbsAAEDMU6I2Ppqywfd9R9LGuXpUNtJWMkVmPHfCAPSuLjDwqBcvxzi0FUcREvU9nLhnydOGT0LwfyA46Rub67LgX4bDfZGsOPxH36fzy7OpRiftjp+HmihbR/PnyrZAJD5we3HCWcN4a/aGu3mU+cLbq6iUtpBvMZkNYnk+Txw6s0Xn3T5FUnNhSDNWR1bpa9EmGLN7YumJee5hXBRDjIp8QvWNMKKD+/LLAMgMsejVAm9YV24wZ0kgHBrm4h4F1tpz5pTTRIDG3VNvp3xKZU8ayyo5oJAMQ3kKCLBmUZHaMZKS3lBy/OIfnB18QJKqso5fySLuFB7UTQiECf5BxtxWrdfWUFpSpUjkERN0/H891Ne7xbDzE6Q0lgiFDSMtwjP255LiTgRDko3SUVKUtQX/JOiaDbiXOyzIiioEUvLvJwHRuIsi1pjUJrYpgdgIV3KK2hzYXNSRIpeF0yPv8wDE6wd6JgUZKksZa6n5RMp4w3yjUp+u14aosAu4yazZcgjDH6QDZh32TTSCiOpunz0gfcGK2SSYybrbS9bSg9YqYDQwqyOkUNmsq3yHES+qIBW+p0NAg3Bp0XlIzjFdl3ECBRdxGrHjYl8bpxTQgB/Hg5a1e56h1bw04cCSqQRw7lVuzkQk9QkUdkbTiGrOU+RcORSyhzYEc53Bf0VsN9tEobRleQzcLcI8OokEiTtGtGB9badFaNEZb/kYJuYp4VIaSskBBPftC5kRj/JnkvJeiMkH8/iUw/QLhrgXgW4xIQ67KVeykohvkHR+eIlykYB8vIFRTgo83F/L9vVsiD7eHr+padrgJGiUSqEchaLvjh80Hpgts38FRPoUga6LTM3o2fbWwBpV/Kzoyrq49eMKqx6IST6hexiAftMxp0TGVxJjYeUd0z6uTz4+enPwFxZHNgAkIAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/recherche.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/requete.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAHVTS27bQAzd5xSEVglg+ADKonBdtAjgFG6cZltMJNomPBop8zHcFAVyjVygqLvuDXSTnCRv9LNdNBuLQz9y3uM8zhfXZR40u3HOSzFib3nn2Z0nToUtr5TNORnRjzMiL95ymiyO8wWbcJyypBXdK8cvT7+SEYp4V2nJlJfSpMm0rISJDWlZGaZKAf7y9DyZX1HOdLgwnhZfZuKZ0r4hWXY4By9anLrXKGeTK+MjIIuNR/QQBLClrn8D6UqDPtYISNV7rzxtlZa83o8bYq4MNoOc9+gNITm6i+l4fpRsHctOSAEEwhnKxKbJvA8boZStS3ExP20DAr/l/7vg7i1bWeKvNLmr9204qKDz+c3k0/Ukisk237I1Z5uLeENZVBiBi1XTIY7DHD9K1Uo6PMPJm6BaWcs+pifW1n98kzMlEFpjBp+76F+eORcoVCtA5rbeQ34zoE5yZNu9KY6tpv6lO13tMU6gl9fXtgI6VwyH3jUV7nRp0nwAdwHM8YPQclFplUUpN314PGzeifNwBaBioNOieThx7XEe9lIhC2YoB4NnFe1S7/GbWfGtW1BRiOHTRm2y3h/kR8D2RHpK5aaZtbkbEO07I0UdtmmBW5QpC3gUkJmi7VsjJIftUTpuiRtKHF3iX+Nt/VfzI1RhnsPqtF4fnBUHsIK07wd3eSWNE26bb9yHYCPVD8H25ICF2mE5ombJAbkyuTwE3PmW5TFB2HQKDnjSr+Zk0bF10cJxldyYZnH6nUGJPS0xYETvkrOfF5dnry9G0hOqBAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/sauvegarde.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/scripts.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAFVU227bMAx931ckwuBKM+vm0vTBieovGPYBrgdkjRJnSCRBl11Q599HWZK7vtgSeXhIHtKeH718dWclqQTB3oj68VO8OsK5+6uFOs7EH62Ms0VBvDyI41mKA5ln51Ud/EU08VUlKBeU1STTvjPF6KKI72p/PTTxSAWrZdW7a4i8UdefLUxVsbdfezOTfDIIcODBRrvZunbR8cX2qAwNBs2XW71z1UXIk+u3uiwjsOeuxUsHKhy6hoa4gffNsl6Bb6OzY7Vry1J32zXn6LOBW9WP6bLs+LdRnWpv7fkkaTANw9sNFKs3I2g08WxnbaQLJE8TSTaWXJWE1BhkOMqh9eUvVRAaVNhgSwhIf7l0jIGttLc9NQwUVtTE0lc19qDvV9g9hJa4YaxOSMVuRjhv5MzeQHApfs++7vU22SYpXdTGY/qTcKPwLIP8MFCfI0FUNgHAY0HBk24xkgV0xIB/n5Vkb3kw49j4EizHxkx4aI59QP8BvUSVfFFQiXyW28oIfdm/Cvrw/cV+eZH4GPLh88MJCGGMNTo2vQCJa1Gv3yksa2hyrkcnVrBi9SoiSFVVuJ0cd1tmjkeELSYEeuaTawMLmC9CBv/MN5iA2mGYy6IIk/cMDQnoEWjBhWRPDOT/DiTPDjYqgauDy6t2Mi+sCgurMCYp0VMGYZ5s2vBj2PadbFWXY44Yg0NGS3vsYAxsyC60JhoaCFBp3WHWNS5IycW40Ai5v0/tk+cEzgNCHBdlWP/aNAJ9pgkji9F35C6gh4HcxTBc33qiCPmQBlXCJgifiDfguE3k5GE0I8DvNsgzxsb6y2XHIkmeo+Ya6wikGvIl6rlCNX1w4MTIjKSiXtx0ktPJfKhuFXWYcpD5JAVW+ggpS/6GRgnxv4Qzw3R7c/JXIZ2FFr/NNIPnZeNrj0G3G9t++gd9+6daVAUAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/htm.umd.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/LICENSE-htm.txt"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAF1SW2+bMBR+96846lMrse4i7WVvDjiNN8DIOM3ySMAJngiOsLOo/37nkHRdJ0WKzu27GdNbKKSB3LV2DBbusXhgLPWnl8kd+gj37QN8+fT564fTZIMdI3xvgh+hcMNgJ8YqOx1dCA5bLkBvJ7t7gcPUjNF2Cewna8Hvoe2b6WATiB6a8QVOdiIMv4uNG914gAZaJGS4GXuECX4fL81kcbmDJgTfugbxoPPt+Ygamkh8ezfYAPcRHdzVt4u7h5mks83A3Ag0ex3BxcXenyOgjzi5ljAScGM7nDvS8Doe3NHdGOh8TiEwBD0HdEA6Ezj6zu3p3862Tufd4EKfQOcIeneO2AzUnENNyMdHP0Gww8AQwaHu2eubunmHpJ8o0HiLKFDn0vvjeycusP15GpHSzjedx8hmxl+2jdSh9b0fBn8ha60fO0eOwjfGDI6anf9tZy/XRx59RKlXCfQAp7dXvY1C3wwD7OwtMOTFeJt/7ExEHyI+vGsGOPlp5vvf5iPyrwTUamk2XAuQNVRaPctMZHDHa6zvEthIs1JrA7iheWm2oJbAyy38kGWWgPhZaVHXoDSTRZVLgT1Zpvk6k+UTLPCuVPg9S/yQEdQoIMIblBQ1gRVCpyss+ULm0mwTtpSmJMyl0sCh4trIdJ1zDdVaV6oWSJ8hbCnLpUYWUYjSPCIr9kA8YwH1iuc5UTG+RvWa9EGqqq2WTysDK5VnApsLgcr4IhdXKjSV5lwWCWS84E9ivlKIohmtXdXBZiWoRXwcf6mRqiQbqSqNxjJBl9r8Pd3IWiTAtawpkKVWRcIoTrxQMwjeleKKQlHDuxfBFarXtfgLCJngOWLVdEwWX5cf2R8MSMaOPwQAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/LICENSE-preact.txt"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/preact.umd.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAG1RS27bMBTcG+gdCHRt9fFPLvlFAyRFgbTdOzITq1AkRZKLoPCi1+gNmnP4Jj1Jn2L3iy5EkY8z8+YNXxLf3LRNP++O3x72ZSLl/mYzPuyPT2VarS6xMGywPk/ktt+PXTORthCqXlH2igFTZOq7meznpm2m49NEdv2IiOauKxVZyNuyfyRTPTYDKry/iid83Q/Ngp5LOxFUbxfgsD+Jb/tpaspIts00Y5nUu8XA2UZFwunYNnXp6kIKgpB029S7hXR5EdKb60Sabj4+3Y2blmz3Zyp2HccyDX233XRztVodyNvTxYF8KOPU9B3uLs+6B3L92q2ZVIuF9vuXr5sRO3wqpJrvPpMDktfrNfnPijfDWDb1IkuhYrYyuLu6eIerpyZ4cELqzKPgQXvPgVvqtHAx6Uh5Au6DSlpbKhMoGjQEyIlSxpm1z+q7+R6leEUrin83bOpdWbMK8MAEk976hHgBlmrtg/MBm7HEqbVM5aCUhUA10ACeSR2M8TFnFqV3FiWWVPI5y6bDxIZ+PD79kcY/k/+attrfb6uP0zI0F37pbIBnx41SNAbqaRIiWZU8eK8cdQApem9V5CKGmASjniUDHk4tzu+4PovPj89x5qSsNDhaMAHNOwxHGu2o8SrrLCjzVFsvpFIctIXIccYUrDMJLUXxM77fXrXjmJJKIHwULscE+CxgsBYxLK61pphZ1siPGnySFrRQUTknrchg/vK6KJ+MagGayYwfS1qCy5rLCMBMCJILq0FrliXlnNNkszJU4hvHZLLnIQFkcnix+gFKDv3XmQMAAA=="))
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