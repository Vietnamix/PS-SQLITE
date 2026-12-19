#requires -Version 5.1
# Corpus du banc de test : bases difficiles pour les lectures (voir CORPUS.md).
# Passe uniquement par C:\Windows\System32\winsqlite3.dll, par un accès minimal indépendant du
# produit : le corpus doit pouvoir contenir ce que PS-SQLITE refuse d'écrire (writable_schema).
param([Parameter(Mandatory)][string]$Dossier, [switch]$SansVolume)
$ErrorActionPreference = 'Stop'
if (-not ('BancSqlite.Natif' -as [type])) {
    Add-Type -TypeDefinition @'
namespace BancSqlite {
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Natif {
    const string L = "winsqlite3.dll";
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_open_v2(byte[] nom, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_exec(IntPtr db, byte[] sql, IntPtr rappel, IntPtr arg, out IntPtr erreur);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_close_v2(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern void sqlite3_free(IntPtr p);
    static byte[] Utf8(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
    public static void Executer(string chemin, string sql) {
        IntPtr db;
        int rc = sqlite3_open_v2(Utf8(chemin), out db, 6, IntPtr.Zero);
        try {
            if (rc != 0) throw new InvalidOperationException("Ouverture impossible : " + rc);
            IntPtr erreur;
            rc = sqlite3_exec(db, Utf8(sql), IntPtr.Zero, IntPtr.Zero, out erreur);
            if (rc != 0) {
                string message = erreur == IntPtr.Zero ? "code " + rc : Marshal.PtrToStringAnsi(erreur);
                sqlite3_free(erreur);
                throw new InvalidOperationException(message);
            }
        } finally { sqlite3_close_v2(db); }
    }
}
}
'@
}
$Dossier = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Dossier)
New-Item -ItemType Directory -Force -Path $Dossier | Out-Null

function New-Base([string]$Nom,[string]$Sql) {
    $chemin = Join-Path $Dossier $Nom
    foreach ($f in $chemin,"$chemin-wal","$chemin-shm","$chemin-journal") {
        if (Test-Path -LiteralPath $f) {
            (Get-Item -LiteralPath $f).IsReadOnly = $false
            Remove-Item -LiteralPath $f -Force
        }
    }
    try { [BancSqlite.Natif]::Executer($chemin,$Sql) }
    catch { throw "$Nom : $($_.Exception.GetBaseException().Message)" }
    return $chemin
}

# 1. Valeurs piégées.
$null = New-Base 'valeurs.sqlite' @"
CREATE TABLE valeurs(id INTEGER PRIMARY KEY, nature TEXT, v);
INSERT INTO valeurs(nature,v) VALUES
 ('null',NULL),('entier 2^53+1',9007199254740993),('entier max',9223372036854775807),('entier min',-9223372036854775808),
 ('moins zéro',-0.0),('très grand',1.7976931348623157e308),('infini',1e999),('moins infini',-1e999),
 ('blob avec octets nuls',x'00FF00410042'),('texte vide',''),('texte 1 Mo',printf('%.*c',1048576,'x')),
 ('contrôles',char(1,2,3,9,10,13,27,31)),('nul dans le texte',char(65,0,66)),('emoji',char(128512,10,128104,8205,128105,8205,128103)),
 ('UTF-8 invalide',CAST(x'C328A0' AS TEXT)),('date ISO','2026-12-18T21:30:00Z'),('nombre en texte','00123'),
 ('réel',3.14159),('entier',42);
"@

# 2. Noms difficiles.
$colonnes = (1..200 | ForEach-Object { "c$_ INTEGER DEFAULT $_" }) -join ', '
$null = New-Base 'noms.sqlite' @"
CREATE TABLE "table avec espaces"("colonne avec espaces" TEXT, "guillemet""double" TEXT, 'apostrophe''simple' TEXT, [crochets] TEXT, "point.dans" TEXT);
INSERT INTO "table avec espaces" VALUES ('a','b','c','d','e');
CREATE TABLE "Données été"(élément TEXT, "année" INTEGER);
INSERT INTO "Données été" VALUES ('été',2026);
CREATE TABLE "order"("select" INTEGER, "group" TEXT, "from" TEXT);
INSERT INTO "order" VALUES (1,'g','f');
CREATE TABLE "nom vide"("" TEXT, x TEXT);
INSERT INTO "nom vide" VALUES ('sans nom','x');
CREATE TABLE large($colonnes);
INSERT INTO large DEFAULT VALUES;
CREATE VIEW homonymes AS SELECT a."select", b."select" FROM "order" a, "order" b;
"@

# 3. Structures.
$null = New-Base 'structures.sqlite' @"
PRAGMA foreign_keys=ON;
CREATE TABLE sans_cle(a TEXT, b TEXT);
INSERT INTO sans_cle VALUES ('a','b'),('a','b');
CREATE TABLE ipk(id INTEGER PRIMARY KEY, v TEXT);
INSERT INTO ipk(v) VALUES ('un'),('deux');
CREATE TABLE composite(a INTEGER, b TEXT, v TEXT, PRIMARY KEY(a,b));
INSERT INTO composite VALUES (1,'x','v1'),(1,'y','v2');
CREATE TABLE sans_rowid(k TEXT PRIMARY KEY, v INTEGER) WITHOUT ROWID;
INSERT INTO sans_rowid VALUES ('k1',1),('k2',2);
CREATE TABLE generees(a INTEGER, b AS (a*2) VIRTUAL, c AS (a*3) STORED);
INSERT INTO generees(a) VALUES (1),(2);
CREATE TABLE stricte(id INTEGER PRIMARY KEY, n INTEGER, t TEXT, x ANY) STRICT;
INSERT INTO stricte VALUES (1,10,'t',x'01');
CREATE TABLE vide(x TEXT);
CREATE TABLE une_ligne(x TEXT);
INSERT INTO une_ligne VALUES ('seule');
CREATE TABLE parents(id INTEGER PRIMARY KEY);
CREATE TABLE enfants(id INTEGER PRIMARY KEY, parent INTEGER REFERENCES parents(id) ON DELETE CASCADE);
INSERT INTO parents VALUES (1); INSERT INTO enfants VALUES (1,1);
CREATE INDEX ix_partiel ON ipk(v) WHERE v <> 'un';
CREATE INDEX ix_expression ON ipk(lower(v));
CREATE TRIGGER tr AFTER INSERT ON ipk BEGIN SELECT 1; END;
"@

# 4. Vues, dont deux cassées après coup.
$null = New-Base 'vues.sqlite' @"
CREATE TABLE a(id INTEGER PRIMARY KEY, x TEXT);
CREATE TABLE b(id INTEGER PRIMARY KEY, a_id INTEGER, y TEXT);
CREATE TABLE temporaire(id INTEGER, z TEXT);
INSERT INTO a VALUES (1,'a1'),(2,'a2'),(3,'a3');
INSERT INTO b VALUES (1,1,'b1'),(2,1,'b2'),(3,9,'b3');
INSERT INTO temporaire VALUES (1,'z');
CREATE VIEW simple AS SELECT * FROM a;
CREATE VIEW jointure_gauche AS SELECT a.x, b.y FROM a LEFT JOIN b ON b.a_id = a.id;
CREATE VIEW jointure_droite AS SELECT a.x, b.y FROM a RIGHT JOIN b ON b.a_id = a.id;
CREATE VIEW jointure_complete AS SELECT a.x, b.y FROM a FULL JOIN b ON b.a_id = a.id;
CREATE VIEW cte AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 10) SELECT i FROM n;
CREATE VIEW fenetre AS SELECT x, row_number() OVER (ORDER BY x DESC) AS rang FROM a;
CREATE VIEW groupes AS SELECT a_id, count(*) FROM b GROUP BY a_id;
CREATE VIEW sur_vue AS SELECT * FROM simple WHERE id > 1;
CREATE VIEW calculees AS SELECT id+1, upper(x), x||'!' FROM a;
CREATE VIEW cassee_table AS SELECT * FROM temporaire;
CREATE VIEW cassee_colonne AS SELECT z FROM temporaire;
DROP TABLE temporaire;
"@

# 5. Tables virtuelles.
$null = New-Base 'virtuelles.sqlite' @"
CREATE VIRTUAL TABLE fts5_doc USING fts5(titre, corps);
INSERT INTO fts5_doc VALUES ('Bonjour','Premier document'),('Été','Deuxième document');
CREATE VIRTUAL TABLE fts4_doc USING fts4(titre, corps);
INSERT INTO fts4_doc VALUES ('Bonjour','Premier document');
CREATE VIRTUAL TABLE zones USING rtree(id, minx, maxx, miny, maxy);
INSERT INTO zones VALUES (1,0,10,0,10);
"@

# 6. Collation inconnue, comme dans les bases Android (COLLATE LOCALIZED), sur une base dédiée.
$null = New-Base 'collation-inconnue.sqlite' @"
CREATE TABLE contacts(id INTEGER PRIMARY KEY, nom TEXT);
INSERT INTO contacts VALUES (1,'Émile'),(2,'albert');
PRAGMA writable_schema=ON;
UPDATE sqlite_master SET sql = 'CREATE TABLE contacts(id INTEGER PRIMARY KEY, nom TEXT COLLATE LOCALIZED)' WHERE name = 'contacts';
PRAGMA writable_schema=OFF;
"@

# 7. Journaux et tailles de page.
$null = New-Base 'wal.sqlite' "PRAGMA journal_mode=WAL; CREATE TABLE t(x); INSERT INTO t VALUES (1),(2),(3);"
$null = New-Base 'journal-delete.sqlite' "PRAGMA journal_mode=DELETE; CREATE TABLE t(x); INSERT INTO t VALUES (1),(2);"
$null = New-Base 'page-512.sqlite' "PRAGMA page_size=512; VACUUM; CREATE TABLE t(x TEXT); INSERT INTO t SELECT printf('%.*c',2000,'p') FROM (SELECT 1 UNION ALL SELECT 2);"
$null = New-Base 'page-65536.sqlite' "PRAGMA page_size=65536; VACUUM; CREATE TABLE t(x TEXT); INSERT INTO t VALUES ('grande page');"

# 8. Volume.
if (-not $SansVolume) {
    $null = New-Base 'volume.sqlite' @"
CREATE TABLE million(id INTEGER PRIMARY KEY, libelle TEXT, montant REAL);
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 1000000)
INSERT INTO million SELECT i, 'ligne ' || i, i * 1.5 FROM n;
CREATE TABLE larges(id INTEGER PRIMARY KEY, a TEXT, b TEXT, c TEXT, d TEXT, e TEXT, f REAL, g REAL, h INTEGER, i INTEGER);
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 200000)
INSERT INTO larges SELECT i, hex(randomblob(16)), hex(randomblob(16)), 'texte ' || i, 'été ' || i, printf('%08d',i), i/3.0, i*2.5, i, -i FROM n;
"@
}

# 9. Cas d'ouverture.
$null = New-Base "chemin avec espaces, accents et l'apostrophe é.sqlite" "CREATE TABLE t(x); INSERT INTO t VALUES ('ok');"
$lecture = New-Base 'lecture-seule-attribut.sqlite' "CREATE TABLE t(x); INSERT INTO t VALUES ('ok');"
(Get-Item -LiteralPath $lecture).IsReadOnly = $true
$null = New-Base 'verrouillee.sqlite' "CREATE TABLE t(x); INSERT INTO t VALUES ('ok');"
[IO.File]::WriteAllText((Join-Path $Dossier 'pas-une-base.sqlite'),"Ceci n'est pas une base SQLite.`r`n")
[IO.File]::WriteAllBytes((Join-Path $Dossier 'vide-zero-octet.sqlite'),[byte[]]@())
Write-Host "Corpus créé dans $Dossier"
