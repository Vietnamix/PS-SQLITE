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
#  Version     : 0.8.0
#  Date        : 2026-12-19
#  Auteur      : Eric Guiffault (eric@guiffault.com)
#  Société     : CL SASU
# --------------------------------------------------------------
#  Compatibilité : Windows PowerShell 5.1 et PowerShell 7 | FullLanguage requis
#  Moteur        : winsqlite3.dll de Windows ; fonctions réduites avant 3.39 (-APropos)
#  Dépendances   : aucune à installer
#                  embarqués : Preact 10.29.8 (MIT), htm 3.1.1 (Apache-2.0)
# --------------------------------------------------------------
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
#    v0.3.0  2026-12-16  Fenêtre de requête SQL, grille éditable, arrêt propre (J3)
#    v0.4.0  2026-12-17  Onglets, concepteur visuel, éditeur SQL, menus SSMS (J4)
#    v0.5.0  2026-12-18  Compatibilité Windows 10, erreurs visibles (J5)
#    v0.6.0  2026-12-18  Explorateur complet, en-tête et À propos (J6)
#    v0.7.0  2026-12-19  Autocomplétion, historique des requêtes, banc de test (J7)
#    v0.8.0  2026-12-19  Outils de l'éditeur, copie de la grille, sauvegarde (J8)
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
N'écrit pas l'historique des requêtes exécutées (par défaut %LOCALAPPDATA%\PS-SQLITE\historique.jsonl).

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
PS-SQLITE v0.8.0 du 2026-12-19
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
    void Parcourir(string sql, IDictionary noms, object[] valeurs, int plafond,
                   Action<IntPtr,int> debutJeu, Action<IntPtr,int> ligne,
                   Action<int> avant = null, Action<int> apres = null) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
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
                    for (long j=0;plafond == 0 || j<plafond;j++) {
                        VerifierAnnulation();
                        int rc = N.sqlite3_step(st);
                        if (rc == 101) break;
                        if (rc != 100) Verifier(rc,debut);
                        ligne(st,colonnes);
                    }
                } catch {
                    N.sqlite3_finalize(st);
                    throw;
                }
                // RETURNING peut encore signaler une erreur à la clôture au plafond.
                Verifier(N.sqlite3_finalize(st),debut);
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
    public const string Version = "0.8.0";
    public const string Date = "2026-12-19";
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
                    foreach (var travail in file.GetConsumingEnumerable()) {
                        lock (verrou) {
                            c.Reprendre();
                            courante = c;
                            if (fermeture) c.Interrompre();
                        }
                        try { travail(c); }
                        finally { lock (verrou) courante = null; }
                    }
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
using System.Diagnostics;
using System.Globalization;
using System.Text;

public sealed partial class Connexion {
    internal Hashtable EtatRequete() {
        return new Hashtable {
            {"transaction",N.sqlite3_get_autocommit(db) == 0},
            {"acces",N.EtatTransaction(db)}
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
            else DiffuserJeux(jeux,sql,valeurs,plafond,debutInstruction,finInstruction,envoyer);
        } catch (Exception e) {
            if (!(e is ErreurSql) && !(e is ArgumentException)) throw;
            // Une ligne ou un jeu incomplet ne doit pas invalider les résultats précédents.
            jeux.Length = sauvegarde;
            bilan(octets.Length,e);
        }
        var etat = EtatRequete();
        return jeux.Append("],\"messages\":[").Append(messages)
            .Append("],\"transaction\":").Append((bool)etat["transaction"] ? "true" : "false")
            .Append(",\"acces\":").Append(etat["acces"])
            .Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }

    // Les lignes ne sont jamais accumulées dans le bilan terminal.
    void DiffuserJeux(StringBuilder jeux, string sql, object[] valeurs, int plafond, Action<int> avant,
                      Action<int> apres, Action<string> envoyer) {
        int numero = 0, taille = 0;
        long nombre = 0;
        string entete = null;
        var lignes = new StringBuilder();
        var delai = Stopwatch.StartNew();
        Action publier = delegate {
            VerifierAnnulation();
            envoyer(entete + lignes + "]}");
            lignes.Clear();
            taille = 0;
            delai.Restart();
        };
        Parcourir(sql,null,valeurs,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
                string[] noms = new string[n];
                for (int i=0;i<n;i++) noms[i] = N.PtrToStr(N.sqlite3_column_name(st,i));
                if (numero > 0) jeux.Append(',');
                entete = "{\"jeu\":" + numero++ + ",\"colonnes\":" + Json.Texte(noms) + ",\"lignes\":[";
                nombre = 0;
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
                // Parcourir a déjà finalisé l’instruction, même pour le dernier lot partiel.
                if (entete != null) {
                    if (taille > 0) publier();
                    LignesLues += nombre;
                    jeux.Append(entete).Append("],\"nombre\":").Append(nombre)
                        .Append(",\"plafondAtteint\":").Append(plafond > 0 && nombre == plafond ? "true}" : "false}");
                    entete = null;
                }
                apres(fin);
            });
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

    partial void FermerRequetes() {
        Session[] reste;
        lock (verrou) {
            reste = new List<Session>(requetes.Values).ToArray();
            requetes.Clear();
        }
        foreach (var onglet in reste) onglet.Dispose();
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
            bool annuler = false;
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
                    sortie.Write(octets,0,octets.Length);
                    sortie.Flush();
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
$modulesServeur["edition-donnees"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvZWRpdGlvbi1kb25uZWVzJyB7CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgIGlmICgkY29ycHMudGFibGUgLWlzbm90IFtzdHJpbmddIC1vciAkY29ycHMuYWN0aW9uIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGFibGUgZXQgb3DDqXJhdGlvbiBhdHRlbmR1ZXMuJyB9CiAgICBpZiAoJGNvcnBzLmFjdGlvbiAtY25vdGluICdsaXJlJywncmVjaGFyZ2VyJyAtYW5kICgkRXRhdC5MZWN0dXJlU2V1bGUgLW9yICRzLkxlY3R1cmVTZXVsZSkpIHsKICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Jhc2Ugb3V2ZXJ0ZSBlbiBsZWN0dXJlIHNldWxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgICRwbGFmb25kID0gMjAwCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5wbGFmb25kKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5wbGFmb25kIC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5wbGFmb25kIC1pc25vdCBbbG9uZ10pIHsgdGhyb3cgJ1BsYWZvbmQgZW50aWVyIGF0dGVuZHUuJyB9CiAgICAgICAgJHBsYWZvbmQgPSBbaW50XSRjb3Jwcy5wbGFmb25kCiAgICB9CiAgICBpZiAoJGNvcnBzLmFjdGlvbiAtY25lICdsaXJlJyAtYW5kICRjb3Jwcy52ZXJzaW9uIC1pc25vdCBbbG9uZ10gLWFuZCAkY29ycHMudmVyc2lvbiAtaXNub3QgW2ludF0pIHsKICAgICAgICB0aHJvdyAnVmVyc2lvbiBkdSBzY2jDqW1hIGF0dGVuZHVlLicKICAgIH0KICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnb3JpZ2luZScsJ3NhaXNpZXMnKSB7CiAgICAgICAgaWYgKCRudWxsIC1lcSAkY29ycHMuJGNoYW1wKSB7IGNvbnRpbnVlIH0KICAgICAgICBpZiAoJGNvcnBzLiRjaGFtcCAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSBjZWxsdWxlcyBhdHRlbmR1LicgfQogICAgICAgIGZvcmVhY2ggKCR2YWxldXIgaW4gJGNvcnBzLiRjaGFtcCkgewogICAgICAgICAgICBpZiAoJHZhbGV1ciAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0NlbGx1bGUgaW52YWxpZGUuJyB9CiAgICAgICAgfQogICAgfQogICAgJGpzb24gPSAkcy5FZGl0ZXJEb25uZWVzKCRjb3Jwcy50YWJsZSwkY29ycHMuYWN0aW9uLCRwbGFmb25kLFtsb25nXSRjb3Jwcy52ZXJzaW9uLCRjb3Jwcy5vcmlnaW5lLCRjb3Jwcy5zYWlzaWVzKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGpzb24KfQo="))
$modulesServeur["historique"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9oaXN0b3JpcXVlJyB7CiAgICAkbm9tYnJlID0gMTAwMAogICAgJGRlbWFuZGUgPSAkci5RdWVyeVN0cmluZ1snbiddCiAgICBpZiAoJGRlbWFuZGUpIHsKICAgICAgICBpZiAoJGRlbWFuZGUgLW5vdG1hdGNoICdeXGR7MSw0fSQnKSB7IHRocm93ICJOb21icmUgZCdlbnRyw6llcyBpbnZhbGlkZS4iIH0KICAgICAgICAkbm9tYnJlID0gW2ludF0kZGVtYW5kZQogICAgfQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5IaXN0b3JpcXVlXTo6TGlzdGVyKCRub21icmUpKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9oaXN0b3JpcXVlL3ZpZGVyJyB7CiAgICBbUHNTcWxpdGUuSGlzdG9yaXF1ZV06OlZpZGVyKCkKICAgIFNlbmQtUHNTcWxpdGUgMjAwICd7fScKfQo="))
$modulesServeur["import-csv"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("JHRyYWl0ZW1lbnQgPSB7CiAgICAkaWQgPSBpZiAoJG1ldGhvZGUgLWVxICdHRVQnKSB7ICRyLlF1ZXJ5U3RyaW5nWydpZCddIH0gZWxzZSB7ICRjb3Jwcy5pZCB9CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRpZCAtb3IgISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkb3BlcmF0aW9uID0gJHJvdXRlLlN1YnN0cmluZygnL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJy5MZW5ndGgpCiAgICBpZiAoJG9wZXJhdGlvbiAtaW4gJ3Byb2dyZXNzaW9uJywnYW5udWxlcicsJ3JlamV0cycpIHsKICAgICAgICAkbnVtZXJvID0gaWYgKCRtZXRob2RlIC1lcSAnR0VUJykgeyAkci5RdWVyeVN0cmluZ1sndHJhdmFpbCddIH0gZWxzZSB7ICRjb3Jwcy50cmF2YWlsIH0KICAgICAgICAkdHJhdmFpbCA9ICRzLlRyb3V2ZXJJbXBvcnRDc3YoW3N0cmluZ10kbnVtZXJvKQogICAgICAgIGlmICghJHRyYXZhaWwpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdJbXBvcnQgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgICAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2FubnVsZXInKSB7CiAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7YW5udWxhdGlvbj0kdHJhdmFpbC5Bbm51bGVyKCl9KSkKICAgICAgICB9IGVsc2VpZiAoJG9wZXJhdGlvbiAtZXEgJ3Byb2dyZXNzaW9uJykgewogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZSgkdHJhdmFpbC5CaWxhbigpKSkKICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAkZmx1eCA9ICR0cmF2YWlsLk91dnJpclJlamV0cygpCiAgICAgICAgICAgIGlmICghJGZsdXgpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdGaWNoaWVyIGRlIHJlamV0cyBpbmRpc3BvbmlibGUuJzsgcmV0dXJuIH0KICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50VHlwZSA9ICd0ZXh0L2NzdjsgY2hhcnNldD11dGYtOCcKICAgICAgICAgICAgICAgICRyZXAuSGVhZGVyc1snQ29udGVudC1EaXNwb3NpdGlvbiddID0gJ2F0dGFjaG1lbnQ7IGZpbGVuYW1lPSJyZWpldHMtaW1wb3J0LWNzdi5jc3YiJwogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50TGVuZ3RoNjQgPSAkZmx1eC5MZW5ndGgKICAgICAgICAgICAgICAgICRmbHV4LkNvcHlUbygkcmVwLk91dHB1dFN0cmVhbSkKICAgICAgICAgICAgfSBmaW5hbGx5IHsgJGZsdXguRGlzcG9zZSgpIH0KICAgICAgICB9CiAgICAgICAgcmV0dXJuCiAgICB9CgogICAgaWYgKCRvcGVyYXRpb24gLWVxICd0YWJsZXMnKSB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5EZXN0aW5hdGlvbnNDc3YoKSk7IHJldHVybiB9CiAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2NvbG9ubmVzJykgeyBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuQ29sb25uZXNEZXN0aW5hdGlvbkNzdigkci5RdWVyeVN0cmluZ1sndGFibGUnXSkpOyByZXR1cm4gfQogICAgaWYgKCRvcGVyYXRpb24gLWVxICdkZW1hcnJlcicgLWFuZCAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICJM4oCZaW1wb3J0IGV4aWdlIHVuZSBiYXNlIG91dmVydGUgZW4gw6ljcml0dXJlLiIKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkY2hlbWluID0gaWYgKCRjb3Jwcy5jaGVtaW4pIHsgR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4gfQogICAgJG9wdGlvbnMgPSBAe30KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLm9wdGlvbnMpIHsKICAgICAgICBpZiAoJGNvcnBzLm9wdGlvbnMgLWlzbm90IFtQU0N1c3RvbU9iamVjdF0pIHsgdGhyb3cgJ0xlcyBvcHRpb25zIENTViBkb2l2ZW50IGZvcm1lciB1biBvYmpldCBKU09OLicgfQogICAgICAgIGZvcmVhY2ggKCRwIGluICRjb3Jwcy5vcHRpb25zLlBTT2JqZWN0LlByb3BlcnRpZXMpIHsgJG9wdGlvbnNbJHAuTmFtZV0gPSAkcC5WYWx1ZSB9CiAgICB9CiAgICBzd2l0Y2ggKCRvcGVyYXRpb24pIHsKICAgICAgICAnYXBlcmN1JyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkY29ycHMubm9tLCRvcHRpb25zKSkgfQogICAgICAgICdwbGFuJyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5QbGFuSW1wb3J0Q3N2KCRjaGVtaW4sJGNvcnBzLnRlbGV2ZXJzZW1lbnQsJG9wdGlvbnMpKSB9CiAgICAgICAgJ2RlbWFycmVyJyB7CiAgICAgICAgICAgICR0cmF2YWlsID0gJHMuRGVtYXJyZXJJbXBvcnRDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkb3B0aW9ucywkRXRhdC5SYWNpbmVUZWxldmVyc2VtZW50cykKICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoJHRyYXZhaWwuQmlsYW4oKSkpCiAgICAgICAgfQogICAgfQp9Cgpmb3JlYWNoICgkbm9tIGluICd0YWJsZXMnLCdjb2xvbm5lcycsJ3Byb2dyZXNzaW9uJywncmVqZXRzJykgewogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgIi9hcGkvbW9kdWxlcy9pbXBvcnQtY3N2LyRub20iICR0cmFpdGVtZW50Cn0KZm9yZWFjaCAoJG5vbSBpbiAnYXBlcmN1JywncGxhbicsJ2RlbWFycmVyJywnYW5udWxlcicpIHsKICAgIFJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAiL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJG5vbSIgJHRyYWl0ZW1lbnQKfQ=="))
$modulesServeur["jointures"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvY2FwYWNpdGVzJyB7DQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Db25uZXhpb25dOjpDYXBhY2l0ZXNKb2ludHVyZXMoKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2NvbXB0ZXInIHsNCiAgICAkcyA9ICRudWxsDQogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgew0KICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1Nlc3Npb24gaW50cm91dmFibGUuJw0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgaWYgKCRjb3Jwcy5qZXRvbiAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0lkZW50aWZpYW50IGRlIGNvbXB0YWdlIGF0dGVuZHUuJyB9DQogICAgaWYgKCRjb3Jwcy5hcnJldGVyIC1pcyBbYm9vbF0gLWFuZCAkY29ycHMuYXJyZXRlcikgew0KICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9JHMuQXJyZXRlckNvbXB0YWdlSm9pbnR1cmVzKCRjb3Jwcy5qZXRvbil9KSkNCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIGlmICgkY29ycHMucGFpcmVzIC1pc25vdCBbYXJyYXldIC1vciAhJGNvcnBzLnBhaXJlcy5Db3VudCkgeyB0aHJvdyAnUGFpcmVzIGRlIGNvbG9ubmVzIGF0dGVuZHVlcy4nIH0NCiAgICBmb3JlYWNoICgkZWxlbWVudCBpbiBAKCRjb3JwcykgKyAkY29ycHMucGFpcmVzKSB7DQogICAgICAgIGlmICgkZWxlbWVudC5nYXVjaGUgLWlzbm90IFtzdHJpbmddIC1vciAkZWxlbWVudC5kcm9pdGUgLWlzbm90IFtzdHJpbmddKSB7DQogICAgICAgICAgICB0aHJvdyAnTm9tcyBkZXMgdGFibGVzIG91IGNvbG9ubmVzIGludmFsaWRlcy4nDQogICAgICAgIH0NCiAgICB9DQogICAgJHRhY2hlID0gJHMuTGFuY2VyQ29tcHRhZ2VKb2ludHVyZXMoJGNvcnBzLmpldG9uLCRjb3Jwcy5nYXVjaGUsJGNvcnBzLmRyb2l0ZSwNCiAgICAgICAgW3N0cmluZ1tdXSRjb3Jwcy5wYWlyZXMuZ2F1Y2hlLFtzdHJpbmdbXV0kY29ycHMucGFpcmVzLmRyb2l0ZSkNCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHRhY2hlLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2V4cG9ydCcgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnZhbGV1cnMgLWFuZCAkY29ycHMudmFsZXVycyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSB2YWxldXJzIGF0dGVuZHUuJyB9DQogICAgJHNlcGFyYXRldXIgPSAnOycNCiAgICAkYm9tID0gJHRydWUNCiAgICAkZW5jb2RhZ2UgPSAndXRmOCcNCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5zZXBhcmF0ZXVyKSB7DQogICAgICAgIGlmICgkY29ycHMuc2VwYXJhdGV1ciAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1PDqXBhcmF0ZXVyIENTViBhdHRlbmR1LicgfQ0KICAgICAgICAkc2VwYXJhdGV1ciA9ICRjb3Jwcy5zZXBhcmF0ZXVyDQogICAgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmJvbSkgew0KICAgICAgICBpZiAoJGNvcnBzLmJvbSAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdPcHRpb24gQk9NIGJvb2zDqWVubmUgYXR0ZW5kdWUuJyB9DQogICAgICAgICRib20gPSAkY29ycHMuYm9tDQogICAgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmVuY29kYWdlKSB7DQogICAgICAgIGlmICgkY29ycHMuZW5jb2RhZ2UgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdFbmNvZGFnZSBDU1YgYXR0ZW5kdS4nIH0NCiAgICAgICAgJGVuY29kYWdlID0gJGNvcnBzLmVuY29kYWdlDQogICAgfQ0KICAgICR0aWNrZXQgPSAkcy5QcmVwYXJlckV4cG9ydEpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRzZXBhcmF0ZXVyLCRib20sJGVuY29kYWdlKQ0KICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7dGlja2V0PSR0aWNrZXR9KSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvZXhwb3J0JyB7DQogICAgJHMgPSAkbnVsbA0KICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kci5RdWVyeVN0cmluZ1snaWQnXSxbcmVmXSRzKSkgew0KICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1Nlc3Npb24gaW50cm91dmFibGUuJw0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgJGV4cG9ydCA9ICRzLlJldGlyZXJFeHBvcnRKb2ludHVyZXMoJHIuUXVlcnlTdHJpbmdbJ3RpY2tldCddKQ0KICAgIGlmICghJGV4cG9ydCkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1TDqWzDqWNoYXJnZW1lbnQgaW50cm91dmFibGUgb3UgZXhwaXLDqS4nOyByZXR1cm4gfQ0KDQogICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwDQogICAgJHJlcC5Db250ZW50VHlwZSA9ICJ0ZXh0L2NzdjsgY2hhcnNldD0kKCRleHBvcnQuSmV1Q2FyYWN0ZXJlcykiDQogICAgJHJlcC5IZWFkZXJzWydDb250ZW50LURpc3Bvc2l0aW9uJ10gPSAnYXR0YWNobWVudDsgZmlsZW5hbWU9InJlc3VsdGF0cy5jc3YiJw0KICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQ0KICAgIHRyeSB7DQogICAgICAgICRzLkVjcmlyZUV4cG9ydEpvaW50dXJlcygkZXhwb3J0LCRyZXAuT3V0cHV0U3RyZWFtKQ0KICAgIH0gY2F0Y2ggew0KICAgICAgICBpZiAoJGV4cG9ydC5Db21tZW5jZSkgew0KICAgICAgICAgICAgJHJlcC5BYm9ydCgpDQogICAgICAgICAgICByZXR1cm4NCiAgICAgICAgfQ0KICAgICAgICAkcmVwLkhlYWRlcnMuUmVtb3ZlKCdDb250ZW50LURpc3Bvc2l0aW9uJykNCiAgICAgICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICRmYWxzZQ0KICAgICAgICB0aHJvdw0KICAgIH0NCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL3Z1ZScgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpIHsNCiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICdDcsOpYXRpb24gZGUgdnVlIGludGVyZGl0ZSBlbiBsZWN0dXJlIHNldWxlLicNCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIGlmICgkY29ycHMuY29uZmlybWF0aW9uIC1pc25vdCBbYm9vbF0gLW9yICEkY29ycHMuY29uZmlybWF0aW9uKSB7DQogICAgICAgIHRocm93ICdDb25maXJtZXogbGEgY3LDqWF0aW9uIGRlIGxhIHZ1ZS4nDQogICAgfQ0KICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSAtb3IgJGNvcnBzLm5vbSAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ05vbSBldCB0ZXh0ZSBTUUwgYXR0ZW5kdXMuJyB9DQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMudmFsZXVycyAtYW5kICRjb3Jwcy52YWxldXJzIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICdUYWJsZWF1IGRlIHZhbGV1cnMgYXR0ZW5kdS4nIH0NCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuRW5yZWdpc3RyZXJWdWVKb2ludHVyZXMoJGNvcnBzLm5vbSwkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2FwZXJjdScgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBmb3JlYWNoICgkb3B0aW9uIGluICdmbHV4JywnYXJyZXRlcicpIHsNCiAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuJG9wdGlvbiAtYW5kICRjb3Jwcy4kb3B0aW9uIC1pc25vdCBbYm9vbF0pIHsgdGhyb3cgIk9wdGlvbiBib29sw6llbm5lIGF0dGVuZHVlIHBvdXIgJG9wdGlvbi4iIH0NCiAgICB9DQogICAgJGpldG9uID0gW2d1aWRdOjpFbXB0eQ0KICAgIGlmICgoJGNvcnBzLmZsdXggLW9yICRjb3Jwcy5hcnJldGVyKSAtYW5kDQogICAgICAgICgkY29ycHMuamV0b24gLWlzbm90IFtzdHJpbmddIC1vciAhW2d1aWRdOjpUcnlQYXJzZUV4YWN0KCRjb3Jwcy5qZXRvbiwnRCcsW3JlZl0kamV0b24pKSkgew0KICAgICAgICB0aHJvdyAiSWRlbnRpZmlhbnQgZOKAmWFwZXLDp3UgaW52YWxpZGUuIg0KICAgIH0NCiAgICBpZiAoJGNvcnBzLmFycmV0ZXIpIHsNCiAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtpbnRlcnJvbXB1PSRzLkFycmV0ZXJBcGVyY3VKb2ludHVyZXMoJGpldG9uKX0pKQ0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBTUUwgYXR0ZW5kdS4nIH0NCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy52YWxldXJzIC1hbmQgJGNvcnBzLnZhbGV1cnMgLWlzbm90IFthcnJheV0pIHsgdGhyb3cgJ1RhYmxlYXUgZGUgdmFsZXVycyBhdHRlbmR1LicgfQ0KICAgICRwbGFmb25kID0gMTAwMA0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnBsYWZvbmQpIHsNCiAgICAgICAgaWYgKCRjb3Jwcy5wbGFmb25kIC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5wbGFmb25kIC1pc25vdCBbbG9uZ10pIHsgdGhyb3cgJ1BsYWZvbmQgZW50aWVyIGF0dGVuZHUuJyB9DQogICAgICAgICRwbGFmb25kID0gW2ludF0kY29ycHMucGxhZm9uZA0KICAgIH0NCiAgICBpZiAoJGNvcnBzLmZsdXgpIHsNCiAgICAgICAgaWYgKCRudWxsIC1lcSAkY29ycHMucGxhZm9uZCkgeyAkcGxhZm9uZCA9IDAgfQ0KICAgICAgICBlbHNlaWYgKCRwbGFmb25kIC1sdCAxIC1vciAkcGxhZm9uZCAtZ3QgMTAwMDAwKSB7IHRocm93ICdQbGFmb25kIGhvcnMgbGltaXRlcy4nIH0NCiAgICAgICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwDQogICAgICAgICRyZXAuQ29udGVudFR5cGUgPSAnYXBwbGljYXRpb24veC1uZGpzb247IGNoYXJzZXQ9dXRmLTgnDQogICAgICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQ0KICAgICAgICB0cnkgeyAkcy5EaWZmdXNlckFwZXJjdUpvaW50dXJlcygkamV0b24sJGNvcnBzLnNxbCwkY29ycHMudmFsZXVycywkcGxhZm9uZCwkcmVwLk91dHB1dFN0cmVhbSkgfQ0KICAgICAgICBjYXRjaCB7ICRyZXAuU2VuZENodW5rZWQgPSAkZmFsc2U7IHRocm93IH0NCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VKb2ludHVyZXMoJGNvcnBzLnNxbCwkY29ycHMudmFsZXVycywkcGxhZm9uZCkpDQp9DQo="))
$modulesServeur["requete"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAnb3V2cmlyJywnZXhlY3V0ZXInLCdldGF0JywnaW50ZXJyb21wcmUnLCdmZXJtZXInLCdsaXJlLWZpY2hpZXInLCdlbnJlZ2lzdHJlcicsJ3Z1ZScsJ29iamV0JykgewogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICIvYXBpL21vZHVsZXMvcmVxdWV0ZS8kb3BlcmF0aW9uIiB7CiAgICAgICAgJGJhc2VSZXF1ZXRlID0gJG51bGwKICAgICAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2VSZXF1ZXRlKSkgewogICAgICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJwogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgJGFjdGlvblJlcXVldGUgPSAkci5VcmwuQWJzb2x1dGVQYXRoLlNwbGl0KCcvJylbLTFdCiAgICAgICAgaWYgKCRhY3Rpb25SZXF1ZXRlIC1lcSAnb3V2cmlyJykgewogICAgICAgICAgICAkb25nbGV0ID0gJGJhc2VSZXF1ZXRlLk91dnJpclJlcXVldGUoKQogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZSgkb25nbGV0LkluZm8oKSkpCiAgICAgICAgICAgIHJldHVybgogICAgICAgIH0KICAgICAgICBpZiAoJGFjdGlvblJlcXVldGUgLWVxICdvYmpldCcpIHsKICAgICAgICAgICAgZm9yZWFjaCAoJGNoYW1wIGluICd0eXBlJywnbm9tJywnYWN0aW9uJykgewogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy4kY2hhbXAgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICJDaGHDrm5lIGF0dGVuZHVlIHBvdXIgJGNoYW1wLiIgfQogICAgICAgICAgICB9CiAgICAgICAgICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnYXJndW1lbnQnLCdhY2NvcmQnKSB7CiAgICAgICAgICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy4kY2hhbXAgLWFuZCAkY29ycHMuJGNoYW1wIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAiQ2hhw65uZSBhdHRlbmR1ZSBwb3VyICRjaGFtcC4iIH0KICAgICAgICAgICAgfQogICAgICAgICAgICBpZiAoJGJhc2VSZXF1ZXRlLkxlY3R1cmVTZXVsZSAtYW5kICRjb3Jwcy5hY3Rpb24gLWNub3RpbiAnc2NyaXB0JywnZGVmaW5pdGlvbicsJ3Rlc3RlcicpIHsKICAgICAgICAgICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwMyAnQmFzZSBlbiBsZWN0dXJlIHNldWxlLicKICAgICAgICAgICAgICAgIHJldHVybgogICAgICAgICAgICB9CiAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICRiYXNlUmVxdWV0ZS5PYmpldFJlcXVldGUoJGNvcnBzLmFjdGlvbiwkY29ycHMudHlwZSwkY29ycHMubm9tLCRjb3Jwcy5hcmd1bWVudCwkY29ycHMuYWNjb3JkKQogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgaWYgKCRhY3Rpb25SZXF1ZXRlIC1lcSAndnVlJykgewogICAgICAgICAgICBpZiAoJGJhc2VSZXF1ZXRlLkxlY3R1cmVTZXVsZSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Jhc2UgZW4gbGVjdHVyZSBzZXVsZS4nOyByZXR1cm4gfQogICAgICAgICAgICBpZiAoJGNvcnBzLm5vbSAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ05vbSBkZSB2dWUgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgJHZlcnNpb24gPSAkY29ycHMudmVyc2lvbgogICAgICAgICAgICBpZiAoJG51bGwgLW5lICR2ZXJzaW9uIC1hbmQgJHZlcnNpb24gLWlzbm90IFtsb25nXSAtYW5kICR2ZXJzaW9uIC1pc25vdCBbaW50XSkgeyB0aHJvdyAnVmVyc2lvbiBpbnZhbGlkZS4nIH0KICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuYW5jaWVuKSB7CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLmFuY2llbiAtaXNub3QgW3N0cmluZ10gLW9yICEkY29ycHMuYW5jaWVuKSB7IHRocm93ICdOb20gZGUgdnVlIGF0dGVuZHUuJyB9CiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAkYmFzZVJlcXVldGUuTW9kaWZpZXJWdWUoJGNvcnBzLm5vbSwkY29ycHMuYW5jaWVuLCcnLCR2ZXJzaW9uKQogICAgICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBTUUwgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICRiYXNlUmVxdWV0ZS5Nb2RpZmllclZ1ZSgkY29ycHMubm9tLFtOdWxsU3RyaW5nXTo6VmFsdWUsJGNvcnBzLnNxbCwkdmVyc2lvbikKICAgICAgICAgICAgfQogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgJG9uZ2xldCA9ICRiYXNlUmVxdWV0ZS5Ucm91dmVyUmVxdWV0ZShbc3RyaW5nXSRjb3Jwcy5vbmdsZXQpCiAgICAgICAgaWYgKCEkb25nbGV0KSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnT25nbGV0IGludHJvdXZhYmxlLic7IHJldHVybiB9CiAgICAgICAgc3dpdGNoICgkYWN0aW9uUmVxdWV0ZSkgewogICAgICAgICAgICAnbGlyZS1maWNoaWVyJyB7CiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLlJlcXVldGVGaWNoaWVyc106OkxpcmUoKEdldC1Qc1NxbGl0ZUNoZW1pbiAkY29ycHMuY2hlbWluKSkpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgJ2VucmVnaXN0cmVyJyB7CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLnRleHRlIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnJlbXBsYWNlciAtYW5kICRjb3Jwcy5yZW1wbGFjZXIgLWlzbm90IFtib29sXSkgeyB0aHJvdyAnQ29uZmlybWF0aW9uIGludmFsaWRlLicgfQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5SZXF1ZXRlRmljaGllcnNdOjpFY3JpcmUoKEdldC1Qc1NxbGl0ZUNoZW1pbiAkY29ycHMuY2hlbWluKSwkY29ycHMudGV4dGUsW2Jvb2xdJGNvcnBzLnJlbXBsYWNlcikpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgJ2Zlcm1lcicgewogICAgICAgICAgICAgICAgJGJhc2VSZXF1ZXRlLkZlcm1lclJlcXVldGUoJG9uZ2xldC5JZCkKICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICd7fScKICAgICAgICAgICAgfQogICAgICAgICAgICAnaW50ZXJyb21wcmUnIHsgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtpbnRlcnJvbXB1PSRvbmdsZXQuSW50ZXJyb21wcmUoKX0pKSB9CiAgICAgICAgICAgICdldGF0JyB7IFNlbmQtUHNTcWxpdGUgMjAwICRvbmdsZXQuRXRhdFJlcXVldGUoKSB9CiAgICAgICAgICAgICdleGVjdXRlcicgewogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBTUUwgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnZGVidXQnLCdmaW4nLCdwbGFmb25kJykgewogICAgICAgICAgICAgICAgICAgICR2ID0gJGNvcnBzLiRjaGFtcAogICAgICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJHYgLWFuZCAkdiAtaXNub3QgW2xvbmddIC1hbmQgJHYgLWlzbm90IFtpbnRdKSB7IHRocm93ICJFbnRpZXIgYXR0ZW5kdSBwb3VyICRjaGFtcC4iIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmNvdXJhbnRlIC1hbmQgJGNvcnBzLmNvdXJhbnRlIC1pc25vdCBbYm9vbF0pIHsgdGhyb3cgIk1vZGUgZOKAmWV4w6ljdXRpb24gaW52YWxpZGUuIiB9CiAgICAgICAgICAgICAgICAkcGxhZm9uZCA9IGlmICgkbnVsbCAtZXEgJGNvcnBzLnBsYWZvbmQpIHsgMTAwMCB9IGVsc2UgeyBbaW50XSRjb3Jwcy5wbGFmb25kIH0KICAgICAgICAgICAgICAgICRmaW4gPSBpZiAoJG51bGwgLWVxICRjb3Jwcy5maW4pIHsgW2ludF0kY29ycHMuZGVidXQgfSBlbHNlIHsgW2ludF0kY29ycHMuZmluIH0KICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmZsdXggLWFuZCAkY29ycHMuZmx1eCAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdNb2RlIGRlIGxlY3R1cmUgaW52YWxpZGUuJyB9CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLmZsdXgpIHsKICAgICAgICAgICAgICAgICAgICBpZiAoJG51bGwgLWVxICRjb3Jwcy5wbGFmb25kKSB7ICRwbGFmb25kID0gMCB9CiAgICAgICAgICAgICAgICAgICAgZWxzZWlmICgkcGxhZm9uZCAtbHQgMSAtb3IgJHBsYWZvbmQgLWd0IDEwMDAwMCkgeyB0aHJvdyAnUGxhZm9uZCBob3JzIGxpbWl0ZXMuJyB9CiAgICAgICAgICAgICAgICAgICAgJGRlYnV0ID0gW2ludF0kY29ycHMuZGVidXQKICAgICAgICAgICAgICAgICAgICBpZiAoISRjb3Jwcy5jb3VyYW50ZSkgewogICAgICAgICAgICAgICAgICAgICAgICAjIEVuIGZsdXgsIGxlIGNsaWVudCBlbnZvaWUgdW5pcXVlbWVudCBsZSBmcmFnbWVudCBldCBzZXMgY29vcmRvbm7DqWVzIGTigJlvcmlnaW5lLgogICAgICAgICAgICAgICAgICAgICAgICBpZiAoJGZpbiAtbmUgJGRlYnV0IC1hbmQgKCRkZWJ1dCAtbHQgMCAtb3IgKCRmaW4tJGRlYnV0KSAtbmUgJGNvcnBzLnNxbC5MZW5ndGgpKSB7IHRocm93ICdTw6lsZWN0aW9uIGludmFsaWRlLicgfQogICAgICAgICAgICAgICAgICAgICAgICAkZGVidXQgPSAkZmluID0gMAogICAgICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgICAgICAkcmVwLlN0YXR1c0NvZGUgPSAyMDAKICAgICAgICAgICAgICAgICAgICAkcmVwLkNvbnRlbnRUeXBlID0gJ2FwcGxpY2F0aW9uL3gtbmRqc29uOyBjaGFyc2V0PXV0Zi04JwogICAgICAgICAgICAgICAgICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgICAgICAgICAgICAgICAgIHRyeSB7ICRvbmdsZXQuRGlmZnVzZXJSZXF1ZXRlKCRjb3Jwcy5zcWwsJGRlYnV0LCRmaW4sW2Jvb2xdJGNvcnBzLmNvdXJhbnRlLCRwbGFmb25kLCRyZXAuT3V0cHV0U3RyZWFtKSB9CiAgICAgICAgICAgICAgICAgICAgY2F0Y2ggeyAkcmVwLlNlbmRDaHVua2VkID0gJGZhbHNlOyB0aHJvdyB9CiAgICAgICAgICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICAkdHJhdmFpbCA9ICRvbmdsZXQuTGFuY2VyUmVxdWV0ZSgkY29ycHMuc3FsLFtpbnRdJGNvcnBzLmRlYnV0LCRmaW4sW2Jvb2xdJGNvcnBzLmNvdXJhbnRlLCRwbGFmb25kKQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJHRyYXZhaWwuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpCiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9Cn0K"))
$modulesServeur["sauvegarde"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvc2F1dmVnYXJkZS9sYW5jZXInIHsKICAgICRiYXNlU2F1dmVnYXJkZSA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJGJhc2VTYXV2ZWdhcmRlKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnQmFzZSBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJGNvcnBzLmNoZW1pbiAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0NoZW1pbiBkZSBkZXN0aW5hdGlvbiBhdHRlbmR1LicgfQogICAgZm9yZWFjaCAoJGNoYW1wIGluICdjb21wcmVzc2VyJywndmVyaWZpZXInLCdyZW1wbGFjZXInKSB7CiAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuJGNoYW1wIC1hbmQgJGNvcnBzLiRjaGFtcCAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICJCb29sw6llbiBhdHRlbmR1IHBvdXIgJGNoYW1wLiIgfQogICAgfQogICAgJHRyYXZhaWwgPSAkY29ycHMudHJhdmFpbAogICAgaWYgKCR0cmF2YWlsIC1pc25vdCBbc3RyaW5nXSAtb3IgJHRyYXZhaWwgLWNub3RtYXRjaCAnXlswLTlhLWZdezE2LDY0fSQnKSB7IHRocm93ICdJZGVudGlmaWFudCBkZSBzYXV2ZWdhcmRlIGludmFsaWRlLicgfQogICAgJGRlc3RpbmF0aW9uID0gR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4KICAgICRjb21wcmVzc2VyID0gW2Jvb2xdJGNvcnBzLmNvbXByZXNzZXIKICAgICRleHRlbnNpb24gPSBbSU8uUGF0aF06OkdldEV4dGVuc2lvbigkZGVzdGluYXRpb24pLlRvTG93ZXJJbnZhcmlhbnQoKQogICAgaWYgKCRjb21wcmVzc2VyIC1hbmQgJGV4dGVuc2lvbiAtbmUgJy56aXAnKSB7IHRocm93ICJVbmUgc2F1dmVnYXJkZSBjb21wcmVzc8OpZSBwb3J0ZSBs4oCZZXh0ZW5zaW9uIC56aXAuIiB9CiAgICBpZiAoISRjb21wcmVzc2VyIC1hbmQgJGV4dGVuc2lvbiAtbm90aW4gJy5zcWxpdGUnLCcuc3FsaXRlMycsJy5kYicsJy5kYjMnLCcuYmFrJykgewogICAgICAgIHRocm93ICdFeHRlbnNpb24gYXR0ZW5kdWUgOiAuc3FsaXRlLCAuc3FsaXRlMywgLmRiLCAuZGIzIG91IC5iYWsuJwogICAgfQogICAgJHNvdXJjZSA9ICRiYXNlU2F1dmVnYXJkZS5DaGVtaW4KICAgIGZvcmVhY2ggKCRhbm5leGUgaW4gJycsJy13YWwnLCctc2htJywnLWpvdXJuYWwnKSB7CiAgICAgICAgaWYgKFtzdHJpbmddOjpFcXVhbHMoJGRlc3RpbmF0aW9uLCRzb3VyY2UrJGFubmV4ZSxbU3RyaW5nQ29tcGFyaXNvbl06Ok9yZGluYWxJZ25vcmVDYXNlKSkgewogICAgICAgICAgICB0aHJvdyAiTGEgZGVzdGluYXRpb24gbmUgcGV1dCDDqnRyZSBuaSBsYSBiYXNlIGVsbGUtbcOqbWUgbmkgbOKAmXVuIGRlIHNlcyBmaWNoaWVycyBhbm5leGVzLiIKICAgICAgICB9CiAgICB9CiAgICAkZG9zc2llclNhdXZlZ2FyZGUgPSBbSU8uUGF0aF06OkdldERpcmVjdG9yeU5hbWUoJGRlc3RpbmF0aW9uKQogICAgaWYgKCFbSU8uRGlyZWN0b3J5XTo6RXhpc3RzKCRkb3NzaWVyU2F1dmVnYXJkZSkpIHsgdGhyb3cgIkRvc3NpZXIgaW50cm91dmFibGUgOiAkZG9zc2llclNhdXZlZ2FyZGUiIH0KICAgIGlmIChbSU8uRGlyZWN0b3J5XTo6RXhpc3RzKCRkZXN0aW5hdGlvbikpIHsgdGhyb3cgJ0xhIGRlc3RpbmF0aW9uIGTDqXNpZ25lIHVuIGRvc3NpZXIuJyB9CiAgICBpZiAoW0lPLkZpbGVdOjpFeGlzdHMoJGRlc3RpbmF0aW9uKSAtYW5kICEkY29ycHMucmVtcGxhY2VyKSB7CiAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtjb25maXJtZXI9JHRydWU7IGNoZW1pbj0kZGVzdGluYXRpb259KSkKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAjIEZpY2hpZXJzIGRlIHRyYXZhaWwgY2FjaMOpcyBkYW5zIGxlIGRvc3NpZXIgZGUgZGVzdGluYXRpb24gOiBsZSByZW5vbW1hZ2UgZmluYWwgcmVzdGUgc3VyIGxlIHZvbHVtZS4KICAgICR0ZW1wb3JhaXJlID0gW0lPLlBhdGhdOjpDb21iaW5lKCRkb3NzaWVyU2F1dmVnYXJkZSwnLicrW0lPLlBhdGhdOjpHZXRGaWxlTmFtZSgkZGVzdGluYXRpb24pKycuJyskdHJhdmFpbCsnLnBhcnRpZWwnKQogICAgJGFyY2hpdmUgPSAkdGVtcG9yYWlyZSsnLnppcCcKICAgICRjaHJvbm9TYXV2ZWdhcmRlID0gW0RpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgJHJlcC5Db250ZW50VHlwZSA9ICdhcHBsaWNhdGlvbi94LW5kanNvbjsgY2hhcnNldD11dGYtOCcKICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgJGZsdXggPSAkcmVwLk91dHB1dFN0cmVhbQogICAgdHJ5IHsKICAgICAgICAkYmlsYW4gPSBbUHNTcWxpdGUuU2F1dmVnYXJkZV06OkNvcGllcigkc291cmNlLCR0ZW1wb3JhaXJlLCR0cmF2YWlsLCRmbHV4LFtib29sXSRjb3Jwcy52ZXJpZmllcikKICAgICAgICAkcHJvZHVpdCA9ICR0ZW1wb3JhaXJlCiAgICAgICAgaWYgKCRjb21wcmVzc2VyKSB7CiAgICAgICAgICAgIFtQc1NxbGl0ZS5TYXV2ZWdhcmRlXTo6RWNyaXJlKCRmbHV4LEB7ZXRhcGU9J2NvbXByZXNzaW9uJ30pCiAgICAgICAgICAgIHRyeSB7IEFkZC1UeXBlIC1Bc3NlbWJseU5hbWUgU3lzdGVtLklPLkNvbXByZXNzaW9uLFN5c3RlbS5JTy5Db21wcmVzc2lvbi5GaWxlU3lzdGVtIH0KICAgICAgICAgICAgY2F0Y2ggeyBBZGQtVHlwZSAtQXNzZW1ibHlOYW1lIFN5c3RlbS5JTy5Db21wcmVzc2lvbixTeXN0ZW0uSU8uQ29tcHJlc3Npb24uWmlwRmlsZSB9CiAgICAgICAgICAgICRleHRlbnNpb25Tb3VyY2UgPSBbSU8uUGF0aF06OkdldEV4dGVuc2lvbigkc291cmNlKQogICAgICAgICAgICBpZiAoISRleHRlbnNpb25Tb3VyY2UpIHsgJGV4dGVuc2lvblNvdXJjZSA9ICcuc3FsaXRlJyB9CiAgICAgICAgICAgICRlbnRyZWUgPSBbSU8uUGF0aF06OkdldEZpbGVOYW1lV2l0aG91dEV4dGVuc2lvbigkZGVzdGluYXRpb24pKyRleHRlbnNpb25Tb3VyY2UKICAgICAgICAgICAgJHppcCA9IFtJTy5Db21wcmVzc2lvbi5aaXBGaWxlXTo6T3BlbigkYXJjaGl2ZSxbSU8uQ29tcHJlc3Npb24uWmlwQXJjaGl2ZU1vZGVdOjpDcmVhdGUpCiAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICAkbnVsbCA9IFtJTy5Db21wcmVzc2lvbi5aaXBGaWxlRXh0ZW5zaW9uc106OkNyZWF0ZUVudHJ5RnJvbUZpbGUoJHppcCwkdGVtcG9yYWlyZSwkZW50cmVlLFtJTy5Db21wcmVzc2lvbi5Db21wcmVzc2lvbkxldmVsXTo6T3B0aW1hbCkKICAgICAgICAgICAgfSBmaW5hbGx5IHsgJHppcC5EaXNwb3NlKCkgfQogICAgICAgICAgICAkcHJvZHVpdCA9ICRhcmNoaXZlCiAgICAgICAgfQogICAgICAgIGlmIChbSU8uRmlsZV06OkV4aXN0cygkZGVzdGluYXRpb24pKSB7CiAgICAgICAgICAgIGlmICghJGNvcnBzLnJlbXBsYWNlcikgeyB0aHJvdyAnTGUgZmljaGllciBkZSBkZXN0aW5hdGlvbiBlc3QgYXBwYXJ1IHBlbmRhbnQgbGEgc2F1dmVnYXJkZS4nIH0KICAgICAgICAgICAgW0lPLkZpbGVdOjpEZWxldGUoJGRlc3RpbmF0aW9uKQogICAgICAgIH0KICAgICAgICBbSU8uRmlsZV06Ok1vdmUoJHByb2R1aXQsJGRlc3RpbmF0aW9uKQogICAgICAgICRmaW4gPSBAewogICAgICAgICAgICBmaW49JHRydWU7IG1lc3NhZ2VzPUAoKTsgY2hlbWluPSRkZXN0aW5hdGlvbjsgb2N0ZXRzPShbSU8uRmlsZUluZm9dOjpuZXcoJGRlc3RpbmF0aW9uKSkuTGVuZ3RoCiAgICAgICAgICAgIHBhZ2VzPSRiaWxhbi5wYWdlczsgdGFpbGxlUGFnZT0kYmlsYW4udGFpbGxlUGFnZTsgY29tcHJlc3NlPSRjb21wcmVzc2VyOyBkdXJlZU1zPSRjaHJvbm9TYXV2ZWdhcmRlLkVsYXBzZWRNaWxsaXNlY29uZHMKICAgICAgICB9CiAgICAgICAgaWYgKCRiaWxhbi5Db250YWluc0tleSgndmVyaWZpY2F0aW9uJykpIHsgJGZpbi52ZXJpZmljYXRpb24gPSAkYmlsYW4udmVyaWZpY2F0aW9uIH0KICAgICAgICBbUHNTcWxpdGUuU2F1dmVnYXJkZV06OkVjcmlyZSgkZmx1eCwkZmluKQogICAgfSBjYXRjaCB7CiAgICAgICAgIyBMZSBwYXF1ZXQgZmluYWwgcG9ydGUgwqsgbWVzc2FnZXMgwrssIGNvbW1lIGxlIGJpbGFuIGTigJl1bmUgcmVxdcOqdGUgOiBsZSBjbGllbnQgbGUgcmVjb25uYcOudCBhaW5zaS4KICAgICAgICAkZSA9ICRfLkV4Y2VwdGlvbi5HZXRCYXNlRXhjZXB0aW9uKCkKICAgICAgICAkaW50ZXJyb21wdWUgPSAkZSAtaXMgW09wZXJhdGlvbkNhbmNlbGVkRXhjZXB0aW9uXQogICAgICAgIHRyeSB7IFtQc1NxbGl0ZS5TYXV2ZWdhcmRlXTo6RWNyaXJlKCRmbHV4LEB7bWVzc2FnZXM9QCgpOyBlcnJldXI9JGUuTWVzc2FnZTsgaW50ZXJyb21wdWU9JGludGVycm9tcHVlfSkgfSBjYXRjaCB7IH0KICAgIH0gZmluYWxseSB7CiAgICAgICAgW1BzU3FsaXRlLlNhdXZlZ2FyZGVdOjpOZXR0b3llcigkdGVtcG9yYWlyZSkKICAgICAgICBbUHNTcWxpdGUuU2F1dmVnYXJkZV06Ok5ldHRveWVyKCRhcmNoaXZlKQogICAgfQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9zYXV2ZWdhcmRlL2ludGVycm9tcHJlJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9W1BzU3FsaXRlLlNhdXZlZ2FyZGVdOjpJbnRlcnJvbXByZShbc3RyaW5nXSRjb3Jwcy50cmF2YWlsKX0pKQp9Cg=="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ2VwW7cIBCG75XyDpRzvKi3qrL3lkOkHlqlL0Bgdj0JBjKMne7bB6+7qut62dWekIf/5/8YbFx/tsHwIYJouXPbT/U4CKf9vpE7kmMBtM1DB6yFaTUl4Eb2vKu+ylPZ6w4aOSC8x0AshQmewWfZO1puGwsDGqiOD/cCPTJqVyWjHTRfxkUc+ldB4BqJ2SpFS7BrpNWsv92P84zsYPvjqXr6+f3x10OtpsLcmPjgILUAfLLHVKU3hwwbk5K8INYxOjSaMfhr5GDzuj2NASe5+tOn52APebA4CLSNJG3Qg9zWKldyPRnCyCKRmTYLafOSxulpYqEYwNtAKhJow5u+s1eI8wFeUjL85nLwfIMF2Z7QOSgpCPaYmIoaNfEoXUUKMSzA7spHobpgezd3Hw/kbhHxn2qZsQY0diG/EZUN3sOyYddyLRcp4l1KXKPEbvzqKpOG2wBn/iJbIWcN6yWg555ubdtfexHqfMoaE8FbDwy3EZ3MRZ5zCWs0SfcD7DXZG4Fm/iLTuZx/5fMrcCFTx0utVtMv4gPCo6TJMwYAAA=="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAK1X247bOAx9368wCiwwAVaBnbm0tbH7I0UfFJm21cqSR5KTTIv996UsOZYvmQuwL21Glg/JQ/KQ3mt4JhVIsBqS30kl4JLT3qoiKbnpBH3J3VExPCAl18AsVzJnSvStLJKWS9IArxubHx7S7uJPzry0TZ4Wyb9/7B2+6i0XBuHnmFTwWhJuoTU5A2lBBztnTbvc/VMkNf46UX1HCJDDrkg6WpZc1rOzI2U/a616WYbjSsmSdFRKoL17rnQJmhyVtarNs+6SGCV4mfjL7ulu6aqgRxDocEt1jQEJqOwmLVshLF1GrpQOJxYu1p+ij5YY/gvGJyQ7rNzgsustuuEJ/XpwBIcbv5QEM2Ysm2ciGzLxrgTGaP/szbMgUGI4vR6h0yQLRDVIAD4geGk3s/f0GPlllLYcVrke3Xy7jrL0IYaDjmoaOyTR1SIJl7+4q9v5d9mwEKVfKPbzVvZZr9HxXKsz0eCyUiRW9awh1Pvpja58yvMjVGroHIb5RJP5p08T84PJIhRRjtlLfA35dD48OefHnG0G4rzDaLTdbRlv1An0X8vTSrHekBM3/CicYytQylylTogd4gN4nIqzhoM2icH2cYxvV+l2SQe8K8bvsVsD93Fer5f2R+sMhSR5YKupRAc0ujkjZXa+BeQp2Qp6KAnT65MSG57urVbyuYeon1xYZGjvXLsMXV+CC7DeFUXyTSsBf1vegv4+coXWOMX/ZY+nnOWWHntBtfvbzHnzafD0TS5RXoZUCKhBlr60PiAga4FMxp/3k5kf0F+8mRaMoXUkJdjvjw9/FoljshLqHHQv6tDPcb87JGwPe/et4WUJ8vtus/dvSw8C3FCLBLXn83WoBOPpTbyPyDwazZUULwQLQJQhdnKkhptobk0peGvEzN2PJ0BE+ghnXLXVi8RSpDtqyigtY0bTKJFIzf0gH4IbrAL7IiAvgfGWijWE4BHKbHC+yRipqJOR3VQOfjhT+XJuQINzQMJVuvdPa+tMDQwO5VrRlouX4EOHthgQ93yKG1gD7Ia7MV2gNYrd1vD3T0ip+ssS9thjoJPauExHr3uNv7I92uMSA+V2pghuHwgHyLpC5XWFiCCgHR+32RqFB3QLth8GR0svYWFiVLC7LE1P54QkB1TL3YY7kQzs1ng4kDCgUqvuZtGeFBdbryb7VpVUQBic+P4rQTSu7P6XtTFdr4wenIsIO4tvZV+8KFyJezikkSKF3cnD4BS3QxfFm1z63jVunFgDFC4GKOpXKIeyrNJsLra3d7wQ4jB+NhX+PrrnenzJxMTeQqc31SJ26l0JWu6woysnXkYMxHo03UH+NMB8XQsNd0OUgw5pWvLeBFT9ymqPc7yiLFal3A+fpRPTPhCvF7P5O82F6L3we1CS6e2hdu4XIQS5wdWE2wgntNDHvhbud4tmGJPpVse3v3iuG+9Ht7bB45LaRdLesdCML+PknGtZ+BocIM6+Vr3hmtSami1vIl/C8HCIMR2rbA8KfD0FIXiHExwX7AZJJrgqMsBY/Jfk5vQYDfo1f6kTW4oW5yvbFTFfS7Cw2o4b/rDir9vz9Y/BuKP859llKLWNERmJj3vZ5SKY/rp/hHazWf4DOFJzVv8PAAA="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/ps-sqlite.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAHVRQU7DMBC8R+IPQ8TBhjTlSqty41iBBLeqSGm8aY2CXRyborZ5EO/gYzhxUggSF1vyzszOjGNXESprZG7jaZRrVVk8PM61cCVVmIExjtktDhEQhq+nkaId5tmW8QSWPuzwbeoJhqwzCverF8ptWhiiPbFGCRBUSCXNU8tjUiQo5YpKL8wREIAswIJwuskaEOewG6N3uDNGGxYHNoTblvLNfX1W2GpnEF956LQT6QQqsu2WP17SNO331rzj1El7kTK0lr4ZMi0zOLZSq6HD8/HzIhvtl81xPboZLS8vxqlf2ezjOB77wv7JEJqGVO9ZKQVBu588mAyz9Ep9mF+WBtY73ATh7xY+Zfe0DIBQygRSNPOuojWdLB9qD6u9aM39T55F34S17eglAgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/registre.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAE1SS47bMAzd5xSEVi0wkwN4Vm0nxRTIDFI4bdcam0EIyKJGopMCRYEepz6HL1ZKSpyuRPHz+PjIXfvM/egwrXs8kKe4x5+C6Z2x9yFy4GTu4NcKQEgiNmb+A4u7Yy85+T8v9Ai79r79uv2y32jKwIJjbMx3jInY57DGSNDcKeapepewFvQ24z3anAF2rNUfyquOxB1hTmjVmCeZp4KTsBMtf740q+/S6Bp+4ly58SeK7D0O6OUW/MSD0rdeUmNuNuDwauPbOE+pNOqda8xHenXEcpz/vo0Z/jLFY44tc45woO5IWFjToALjLVoc84QQWHmq9qCKS23haCCxmZIy+cy+sEvVrSUJgo3QoQheG5dNDMGpMFqyZxUrFdDDUp10U9BTCuyVvO66tAp8VoQjZuK7bLfZVrgz+Z7PCvajGrmDU2HXL5u92k4lG/Mx6OXg7d+iTtmYbf2psPoFylIq7zpbDW26SBXgmosC83Tx5iPglFQ6vYNq5LORaE+WMjtHHfpOqy9GgR7YsyM5ku6kMd98aQ9JMYPAbThdhlU9yCexzhWZwRP08xTQ91bRIF909JgvI54I0IPjzrqi+5NI2FIS9BjXZvX7/cPqH1P6ZF1AAwAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAGVUzU4bMRC+8xQjn0DQKHDcKkUoCi0lhN9U6tF4nWDk9W7t3QhRIXHlEXrjVDVP0Hv3Tfok/WzvT1Avyex4fr/5Zi6uz/K00tINUrlQRtkb+VBKt81kqkqVm3dpboyUju3R9y2ivFpZZRMGJ7VQ0hI86WA4pMLKTNW/LD61WprgUKrSyoTVLzEUNIXmi9ykCbv43xzRuSgrrpWTyHDUyfCTxsqlcgiHl0n/gSduDMr3DlGAylVFYVXmldetGOJbKe64XfqHq1YkzWMJcLzPK2u4TtjnKND15RTqFdeysi5hX6IA+3rdlKxSadAn2jwJ0kJxU8LHACmpNfRHiFoiT2Vklyj8J2y6+Yn4G1A4qaXwqKGHet3IZqPcAY1Lq6lApcRjij064/dR45MB7KUcRGBRZsKODzA/SvPqVksSWolom7Wz/PM7xNwdRv1sPp16Xf0CqIomUwTZqy8rVZYbBUUDuTkcZBa5WSib8dCKodEH6mdCbHfbjEajfTokJiSiNQBR4r8d3s0uawmyA/GQplCH+UrnENIhIQnuBE8lub/PP3hRaPWtwigA0B2H1FQHInE/SZViduTqdcFtvc68YYQI6Y2f43lRr22oN8RGU4j7E1NqcJIt+0UwChU0zoF7QvhRhtH2aCDnoKFgqayPMW1hM6haPsDIT6xCdzl+gEZDrUAo+MJTVy1nWiZ3YVvKI3UAuYN1bjoAoklwAcA9shsvLkbDWDNl3u7ao+dOHP+jn3m2gQHxFYqkVPar14B6y004IH4/O7mnjAkg9xgR2l4gOWw8ArlZavwdonvBtUBqADAOEoxbfpWWK4DvEn+giNjs/CZwl8E2kErk2ucloLyUYTXiRsca4TGfnVzOJ519fKVmKODLff3a2Y4/TcanLMyvsQvjcAVWFBPkzneHquLN85jgu+RYuS7E8fnV5OTjjE4nX7ucec+6lcp1LLNvzscRaJrqNTRm6U/ngCHc01sQEK73wfVSgZTKBOL7I4W6sBOPCA/ws1vrOVr65UeCfapfaR/HfDgcNrQSdzLjcMuKHPvm70bql6y7zaQDewudo/gA6dbTzvutf6HMmp5WBgAA"))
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
$fichiers["/textes/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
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
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    if ($MesurerDemarrage) { Write-PsSqliteConsole "Capacités et routes : $($chrono.ElapsedMilliseconds) ms" }
    $chrono.Restart()
    $ecoute = $null
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    $lien = $null
    $arretPipeline = $true
    try {
        $ecoute = Open-PsSqliteEcoute $etat $portExplicite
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