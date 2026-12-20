BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function Invoke-Reconstruction([string]$action,[int]$statut=200,$parametresE2=$d) {
        $json=ConvertTo-Json -InputObject $parametresE2 -Depth 6 -Compress
        $rep=Invoke-PsSqliteSimulation $etat "/api/modules/reconstruction/$action" $json
        $rep.StatusCode | Should -Be $statut -Because $rep.Texte
        $rep.Texte | ConvertFrom-Json
    }
    function Invoke-SqlReconstruction([string]$sql) {
        $s.Executer($sql,$null,$null,100000) | ConvertFrom-Json
    }
    function Get-LignesReconstruction([string]$sql) {
        ConvertTo-Json -InputObject (Invoke-SqlReconstruction $sql).jeux[0].lignes -Compress -Depth 6
    }
    function Get-EtatReconstruction([string]$sql='SELECT rowid,* FROM t ORDER BY rowid') {
        $jeux=(Invoke-SqlReconstruction "SELECT * FROM sqlite_master ORDER BY rowid; PRAGMA schema_version; PRAGMA foreign_keys; $sql").jeux
        ConvertTo-Json -InputObject $jeux -Depth 9 -Compress
    }
    function Set-DefinitionReconstruction([string]$definition,[string[]]$noms) {
        $d.corps=$definition
        $d.colonnes=@(foreach ($n in $noms) { @{cible=$n;source=$n} })
    }
}
Describe 'Reconstruction de table et copie de sécurité' {
    BeforeEach {
        $ancienDossier=$env:PSSQLITE_COPIES
        $dossier=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null=[IO.Directory]::CreateDirectory($dossier)
        $env:PSSQLITE_COPIES=Join-Path $dossier 'copies'
        $etat=New-PsSqliteEtat 8799 $false $racine $fichiers
        $bd=Invoke-PsSqliteJson $etat /api/creer @{chemin=(Join-Path $dossier 'Données.sqlite')}
        $s=$etat.Sessions[$bd.id]
        $version=[int]($etat.Capacites | ConvertFrom-Json).version
        $d=@{id=$bd.id;schema='main';table='t';nouveauNom=$null;confirme=$true;travail=[guid]::NewGuid().ToString('N')}
        Set-DefinitionReconstruction '(a INTEGER, b TEXT)' a,b
    }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
        $env:PSSQLITE_COPIES=$ancienDossier
    }
    It 'prévisualise 12 étapes puis change type, ordre, NOT NULL, CHECK et collation, renomme et applique DEFAULT' {
        $null=Invoke-SqlReconstruction @'
CREATE TABLE t(a TEXT NOT NULL, b TEXT NOT NULL, note BLOB);
INSERT INTO t(rowid,a,b,note) VALUES(-5,'3','léo',X'00FF'),(91,'8','Alice',NULL),(200,'13','Bob',X'');
'@
        $avant=Get-EtatReconstruction
        Set-DefinitionReconstruction '(b TEXT COLLATE NOCASE, a INTEGER CHECK(a>0), note BLOB, actif INTEGER DEFAULT 1, libre)' b,a,note
        $d.colonnes+=@(@{cible='actif';source=$null},@{cible='libre';source=$null})
        $d.nouveauNom='résultat'
        $plan=Invoke-Reconstruction plan
        $plan.etapes.numero | Should -Be @(1..12)
        $plan.etapes[4].sql | Should -Match 'INSERT .*SELECT .*rowid'
        $plan.copie.possible | Should -BeTrue
        $plan.copie.dossier | Should -BeExactly $env:PSSQLITE_COPIES
        $plan.avertissements.Count | Should -Be 0
        Get-EtatReconstruction | Should -BeExactly $avant
        Test-Path -LiteralPath $env:PSSQLITE_COPIES | Should -BeFalse
        $bilan=Invoke-Reconstruction executer
        $bilan.ok | Should -BeTrue
        $bilan.duree | Should -BeGreaterOrEqual 0
        Get-LignesReconstruction 'SELECT rowid,*,typeof(a) FROM résultat ORDER BY rowid' | Should -BeExactly '[[-5,"léo",3,{"base64":"AP8="},1,null,"integer"],[91,"Alice",8,null,1,null,"integer"],[200,"Bob",13,{"base64":""},1,null,"integer"]]'
        Get-LignesReconstruction "SELECT a FROM résultat WHERE b='ALICE'" | Should -Be '[[8]]'
        $null=Invoke-SqlReconstruction 'INSERT INTO résultat(b) VALUES(NULL)'
        { Invoke-SqlReconstruction 'INSERT INTO résultat(a) VALUES(-1)' } | Should -Throw '*CHECK*'
    }
    It 'ajoute une clé primaire, la change et passe en WITHOUT ROWID' {
        $null=Invoke-SqlReconstruction "CREATE TABLE t(a,b); INSERT INTO t VALUES(2,'z'),(1,'x'),(3,'y')"
        $avant=Get-LignesReconstruction 'SELECT a,b FROM t ORDER BY a'
        foreach ($definition in '(a INTEGER PRIMARY KEY, b TEXT)','(a INT, b TEXT PRIMARY KEY) WITHOUT ROWID') {
            $d.corps=$definition
            (Invoke-Reconstruction executer).ok | Should -BeTrue
            Get-LignesReconstruction 'SELECT a,b FROM t ORDER BY a' | Should -BeExactly $avant
        }
        { Invoke-SqlReconstruction 'SELECT rowid FROM t' } | Should -Throw '*rowid*'
    }
    It 'garde les trous de rowid malgré un nom masqué et INTEGER PRIMARY KEY DESC' {
        $null=Invoke-SqlReconstruction "CREATE TABLE t(rowid TEXT, a INTEGER PRIMARY KEY DESC); INSERT INTO t(_rowid_,rowid,a) VALUES(41,'x',9),(84,'y',10)"
        Set-DefinitionReconstruction '(rowid TEXT, a INTEGER PRIMARY KEY DESC)' rowid,a
        $null=Invoke-Reconstruction executer
        Get-LignesReconstruction 'SELECT _rowid_,* FROM t ORDER BY _rowid_' | Should -BeExactly '[[41,"x",9],[84,"y",10]]'
    }
    It 'rétablit les vues en chaîne, les déclencheurs, les index, les références externes et la séquence sans cascade' {
        $null=Invoke-SqlReconstruction @'
CREATE TABLE parent(id INTEGER PRIMARY KEY);
INSERT INTO parent VALUES(10),(20);
CREATE TABLE t(a INTEGER PRIMARY KEY AUTOINCREMENT, b INTEGER REFERENCES parent(id));
CREATE TABLE enfant(id INTEGER PRIMARY KEY, ref INTEGER REFERENCES t(a) ON DELETE CASCADE);
CREATE TABLE journal(val);
INSERT INTO t VALUES(2,10),(7,20),(125,10);
DELETE FROM t WHERE a=125;
INSERT INTO enfant VALUES(1,2),(2,7);
CREATE INDEX ix ON t(b) WHERE b IS NOT NULL;
CREATE VIEW v AS SELECT a,b FROM t;
CREATE VIEW vv AS SELECT * FROM v;
CREATE TRIGGER ins AFTER INSERT ON t BEGIN INSERT INTO journal VALUES(new.a); END;
CREATE TRIGGER ext AFTER INSERT ON parent BEGIN INSERT INTO t(b) VALUES(new.id); END;
CREATE TRIGGER via INSTEAD OF DELETE ON vv BEGIN DELETE FROM t WHERE a=old.a; END;
PRAGMA legacy_alter_table=ON;
'@
        $d.corps='(a INTEGER PRIMARY KEY AUTOINCREMENT, b INT NOT NULL REFERENCES parent(id))'
        $nom='t'
        if ($version -ge 3026000) { $nom=$d.nouveauNom='nouvelle' }
        $plan=Invoke-Reconstruction plan
        $plan.recrees.index | Should -Be @('ix')
        $plan.recrees.vues | Should -Be @('v','vv')
        $plan.recrees.declencheurs | Should -Be @('ins','ext','via')
        $plan.avertissements.Count | Should -Be 0
        $null=Invoke-Reconstruction executer
        Get-LignesReconstruction 'SELECT * FROM enfant ORDER BY id' | Should -Be '[[1,2],[2,7]]'
        Get-LignesReconstruction 'SELECT * FROM vv ORDER BY a' | Should -Be '[[2,10],[7,20]]'
        Get-LignesReconstruction "SELECT seq FROM sqlite_sequence WHERE name='$nom'" | Should -Be '[[125]]'
        Get-LignesReconstruction 'SELECT * FROM journal' | Should -Be '[]'
        Get-LignesReconstruction 'PRAGMA foreign_key_check' | Should -Be '[]'
        Get-LignesReconstruction 'PRAGMA foreign_keys' | Should -Be '[[1]]'
        if ($version -ge 3025002) { Get-LignesReconstruction 'PRAGMA legacy_alter_table' | Should -Be '[[1]]' }
        $null=Invoke-SqlReconstruction 'INSERT INTO parent VALUES(30)'
        # SQLite exige le prédicat de l'index partiel lorsque b devient NOT NULL.
        Get-LignesReconstruction "SELECT a FROM $nom INDEXED BY ix WHERE b=30 AND b IS NOT NULL" | Should -Be '[[126]]'
        Get-LignesReconstruction 'SELECT * FROM journal' | Should -Be '[[126]]'
        $null=Invoke-SqlReconstruction 'DELETE FROM vv WHERE a=126'
        Get-LignesReconstruction 'SELECT count(*) FROM vv' | Should -Be '[[2]]'
    }
    It 'cite les noms et renomme une colonne avec accents, espaces, guillemets et mots réservés' {
        $null=Invoke-SqlReconstruction @'
CREATE TABLE "l'été ""ici"""("select" TEXT, "âge" INT);
INSERT INTO "l'été ""ici""" VALUES('Élodie',35);
'@
        $d.table='l''été "ici"'
        $d.corps='("nom ""complet""" TEXT, "âge" INTEGER)'
        $d.colonnes=@(@{cible='nom "complet"';source='select'},@{cible='âge';source='âge'})
        $d.nouveauNom='order'
        (Invoke-Reconstruction executer).copie | Should -Match 'Données.*été.*ici'
        Get-LignesReconstruction 'SELECT "nom ""complet""" FROM "order" WHERE "âge"=35' | Should -BeExactly '[["Élodie"]]'
    }
    It 'applique les seuils de STRICT et des colonnes générées et vérifie leur calcul' {
        $null=Invoke-SqlReconstruction "CREATE TABLE t(a,b); INSERT INTO t VALUES(1,'x'),(2,'y')"
        $d.corps='(a INTEGER, b TEXT) STRICT'
        if ($version -lt 3037000) { (Invoke-Reconstruction plan 400).erreur | Should -Match 'STRICT' }
        else {
            $null=Invoke-Reconstruction executer
            { Invoke-SqlReconstruction "INSERT INTO t VALUES('abc','q')" } | Should -Throw
        }
        $d.corps='(a INTEGER, b TEXT, double INT AS (a*2) STORED, nom TEXT AS (upper(b)))'
        if ($version -lt 3031000) { (Invoke-Reconstruction plan 400).erreur | Should -Match 'générées' }
        else {
            $null=Invoke-Reconstruction executer
            Get-LignesReconstruction 'SELECT * FROM t ORDER BY a' | Should -BeExactly '[[1,"x",2,"X"],[2,"y",4,"Y"]]'
            $d.colonnes+=@{cible='double';source='double'}
            (Invoke-Reconstruction plan 400).erreur | Should -Match 'générée'
        }
    }

    It 'nomme les objets devenus invalides et annule une vue cassée après DROP et RENAME' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a,b,c); INSERT INTO t VALUES(1,2,3); CREATE VIEW cassée AS SELECT c FROM t; CREATE INDEX perdu ON t(c)'
        $plan=Invoke-Reconstruction plan
        ($plan.avertissements -join ' ') | Should -Match 'perdu'
        ($plan.avertissements -join ' ') | Should -Match 'cassée'
        $avant=Get-EtatReconstruction
        (Invoke-Reconstruction executer 400).etape | Should -Be 8
        Get-EtatReconstruction | Should -BeExactly $avant
        $null=Invoke-SqlReconstruction 'DROP INDEX perdu'
        $avant=Get-EtatReconstruction
        $r=Invoke-Reconstruction executer 400
        $r.etape | Should -Be 9
        $r.erreur | Should -Match 'cassée'
        Get-EtatReconstruction | Should -BeExactly $avant
    }
    It 'rend les violations de clé étrangère et restaure le parent et toutes les lignes' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE p(id INTEGER PRIMARY KEY); INSERT INTO p VALUES(1); CREATE TABLE t(a,b); INSERT INTO t(rowid,a,b) VALUES(77,2,20),(91,3,33)'
        $d.corps='(a INTEGER REFERENCES p(id), b INTEGER)'
        $avant=Get-EtatReconstruction 'SELECT rowid,* FROM t; SELECT * FROM p'
        ((Invoke-Reconstruction plan).avertissements -join ' ') | Should -Match 'étrangère'
        $r=Invoke-Reconstruction executer 400
        $r.ok | Should -BeFalse
        $r.etape | Should -Be 10
        $r.verificationCles.rowid | Should -Be @(77,91)
        $r.verificationCles[0].parent | Should -Be 'p'
        $r.verificationCles[0].table | Should -Be 't'
        Get-EtatReconstruction 'SELECT rowid,* FROM t; SELECT * FROM p' | Should -BeExactly $avant
    }
    It 'détecte les noms entre guillemets qui deviendraient des chaînes et les UPDATE OF ignorés' {
        $null=Invoke-SqlReconstruction @'
CREATE TABLE t(a,b,supprimee);
INSERT INTO t VALUES(1,'x',9);
CREATE INDEX ix_perdu ON t("supprimee");
CREATE VIEW v_perdue AS SELECT "supprimee" FROM t;
CREATE TRIGGER tr_perdu AFTER UPDATE OF supprimee ON t BEGIN SELECT 1; END;
'@
        $avant=Get-EtatReconstruction
        $messages=(Invoke-Reconstruction plan).avertissements -join ' '
        foreach ($nom in 'ix_perdu','v_perdue','tr_perdu') { $messages | Should -Match $nom }
        (Invoke-Reconstruction executer 400).etape | Should -Be 8
        Get-EtatReconstruction | Should -BeExactly $avant
    }
    It 'préserve la colonne renommée dans un index et une vue ou refuse les références non réécrites' {
        $null=Invoke-SqlReconstruction "CREATE TABLE t(a,b); INSERT INTO t VALUES(1,'avant'); CREATE INDEX ix ON t(b); CREATE VIEW liee AS SELECT b FROM t"
        $d.corps='(a INTEGER, nom TEXT NOT NULL)'
        $d.colonnes[1].cible='nom'
        $avant=Get-EtatReconstruction
        $plan=Invoke-Reconstruction plan
        if ($version -ge 3025000) {
            $plan.avertissements.Count | Should -Be 0
            $null=Invoke-Reconstruction executer
            Get-LignesReconstruction 'SELECT nom FROM liee' | Should -BeExactly '[["avant"]]'
            Get-LignesReconstruction 'SELECT nom FROM t INDEXED BY ix' | Should -BeExactly '[["avant"]]'
        } else {
            ($plan.avertissements -join ' ') | Should -Match 'liee'
            (Invoke-Reconstruction executer 400).erreur | Should -Match 'ix'
            Get-EtatReconstruction | Should -BeExactly $avant
        }
    }
    It 'refuse un renommage qui laisserait une clé entrante obsolète sur une ancienne SQLite' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a INTEGER PRIMARY KEY,b); CREATE TABLE enfant(x REFERENCES t(a)); INSERT INTO t VALUES(1,2); INSERT INTO enfant VALUES(1)'
        $d.corps='(a INTEGER PRIMARY KEY,b INT)'
        $d.nouveauNom='cible'
        $avant=Get-EtatReconstruction 'SELECT * FROM t; SELECT * FROM enfant'
        if ($version -lt 3026000) {
            ((Invoke-Reconstruction plan).avertissements -join ' ') | Should -Match 'enfant'
            (Invoke-Reconstruction executer 400).erreur | Should -Match 'enfant'
            Get-EtatReconstruction 'SELECT * FROM t; SELECT * FROM enfant' | Should -BeExactly $avant
        } else {
            $null=Invoke-Reconstruction executer
            (Invoke-SqlReconstruction 'PRAGMA foreign_key_list(enfant)').jeux[0].lignes[0][2] | Should -Be 'cible'
        }
    }
    It 'annule UNIQUE, même avec ON CONFLICT REPLACE, et respecte les clés initialement désactivées' {
        $null=Invoke-SqlReconstruction "CREATE TABLE t(a,b); INSERT INTO t VALUES(1,'x'),(2,'x'); PRAGMA foreign_keys=OFF"
        $avant=Get-EtatReconstruction
        $d.corps='(a INTEGER, b TEXT UNIQUE ON CONFLICT REPLACE)'
        ((Invoke-Reconstruction plan).avertissements -join ' ') | Should -Match 'UNIQUE.*t\.b'
        $r=Invoke-Reconstruction executer 400
        $r.etape | Should -Be 5
        $r.code | Should -Be 19
        Get-EtatReconstruction | Should -BeExactly $avant
        $d.corps='(a INTEGER, b TEXT)'
        $null=Invoke-Reconstruction executer
        Get-LignesReconstruction 'PRAGMA foreign_keys' | Should -Be '[[0]]'
    }
    It 'refuse les corps invalides ou multiples, les sources et cibles inconnues, manquantes ou en double' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a,b); INSERT INTO t VALUES(4,5)'
        $avant=Get-EtatReconstruction
        foreach ($corps in '(a,b); DROP TABLE t','(a,','AS SELECT * FROM t','(a,b,c)') {
            $d.corps=$corps
            (Invoke-Reconstruction plan 400).erreur | Should -Not -BeNullOrEmpty
        }
        $d.corps='(a,b)'
        $d.colonnes[0].source='inconnue'
        (Invoke-Reconstruction executer 400).erreur | Should -Match 'source'
        $d.colonnes[0].source='a'
        foreach ($nom in 'b','inconnue') {
            $d.colonnes[0].cible=$nom
            (Invoke-Reconstruction plan 400).erreur | Should -Match 'cible'
        }
        Get-EtatReconstruction | Should -BeExactly $avant
    }
    It 'refuse sans confirmation, dans une transaction ouverte et en lecture seule' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a,b)'
        $d.confirme='true'
        (Invoke-Reconstruction executer 400).erreur | Should -Match 'booléen'
        $d.Remove('confirme')
        (Invoke-Reconstruction executer 400).erreur | Should -Match 'confirmation'
        $d.confirme=$true
        $null=Invoke-SqlReconstruction 'BEGIN; INSERT INTO t VALUES(1,2)'
        foreach ($action in 'plan','executer') { (Invoke-Reconstruction $action 400).erreur | Should -Match 'transaction' }
        Get-LignesReconstruction 'SELECT * FROM t' | Should -Be '[[1,2]]'
        $null=Invoke-SqlReconstruction 'ROLLBACK'
        Get-LignesReconstruction 'SELECT * FROM t' | Should -Be '[]'
        $d.id=(Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$bd.chemin;lectureSeule=$true}).id
        (Invoke-Reconstruction executer 403).erreur | Should -Match 'lecture seule'
        (Invoke-Reconstruction plan).etapes.Count | Should -Be 12
        Test-Path -LiteralPath $env:PSSQLITE_COPIES | Should -BeFalse
    }
    It 'signale le verrou concurrent et restaure les clés' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a,b); INSERT INTO t VALUES(1,2); PRAGMA busy_timeout=20'
        $avant=Get-EtatReconstruction
        $autre=[PsSqlite.Connexion]::new($bd.chemin,$false,$false)
        try {
            $null=$autre.Lire('BEGIN IMMEDIATE')
            (Invoke-Reconstruction executer 400).erreur | Should -Match 'occupée'
        } finally { $autre.Dispose() }
        Get-EtatReconstruction | Should -BeExactly $avant
    }
    It 'exige un accord sans copie pour la mémoire et le schéma temporaire' {
        $c=[PsSqlite.Connexion]::new(':memory:',$false,$true)
        try {
            $null=$c.Lire('CREATE TABLE t(a); INSERT INTO t VALUES(42)')
            $demande=[PsSqlite.ReconstructionTable]::new()
            $demande.Table='t'
            $demande.Corps='(a TEXT)'
            $demande.Ajouter('a','a')
            $demande.Confirme=$true
            ($c.Reconstruire($demande,$false) | ConvertFrom-Json).copie.possible | Should -BeFalse
            ($c.Reconstruire($demande,$true) | ConvertFrom-Json).erreur | Should -Match 'mémoire'
            $demande.SansCopie=$true
            ($c.Reconstruire($demande,$true) | ConvertFrom-Json).ok | Should -BeTrue
            $c.Lire('SELECT typeof(a) FROM t')[0][0] | Should -Be 'text'
        } finally { $c.Dispose() }
        $d.schema='temp'
        $null=Invoke-SqlReconstruction "CREATE TEMP TABLE t(a,b); INSERT INTO temp.t VALUES(4,'b')"
        (Invoke-Reconstruction plan).copie.possible | Should -BeFalse
        (Invoke-Reconstruction executer 400).erreur | Should -Match 'sansCopie'
        $d.sansCopie=$true
        (Invoke-Reconstruction executer).copie | Should -BeNullOrEmpty
        Get-LignesReconstruction 'SELECT * FROM temp.t' | Should -Be '[[4,"b"]]'
    }
    It 'bloque un dossier de copie indisponible sans accord et refuse les pseudo-booléens' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a,b); INSERT INTO t VALUES(41,42)'
        $avant=Get-EtatReconstruction
        [IO.File]::WriteAllText($env:PSSQLITE_COPIES,'intact')
        (Invoke-Reconstruction plan).copie.possible | Should -BeFalse
        (Invoke-Reconstruction executer 400).erreur | Should -Match 'sansCopie'
        $d.sansCopie='false'
        (Invoke-Reconstruction executer 400).erreur | Should -Match 'booléen'
        Get-EtatReconstruction | Should -BeExactly $avant
        $d.sansCopie=$true
        (Invoke-Reconstruction executer).ok | Should -BeTrue
        [IO.File]::ReadAllText($env:PSSQLITE_COPIES) | Should -BeExactly 'intact'
    }
    It "ouvre une copie de l’état initial, conserve dix copies par base et purge après trente jours" {
        $null=Invoke-SqlReconstruction "PRAGMA journal_mode=WAL; CREATE TABLE t(a TEXT,b); INSERT INTO t VALUES('01','avant')"
        $plan=Invoke-Reconstruction plan
        if ($version -ge 3027000) { $plan.copie.methode | Should -Be 'VACUUM INTO' }
        else { $plan.copie.methode | Should -Be 'backup' }
        $premiere=(Invoke-Reconstruction executer).copie
        $copie=[PsSqlite.Connexion]::new($premiere,$true,$false)
        try {
            $copie.Lire("SELECT sql FROM sqlite_master WHERE name='t'")[0][0] | Should -BeExactly 'CREATE TABLE t(a TEXT,b)'
            $copie.Lire("SELECT a||b FROM t")[0][0] | Should -BeExactly '01avant'
        } finally { $copie.Dispose() }
        Get-LignesReconstruction 'SELECT * FROM t' | Should -Be '[[1,"avant"]]'
        [IO.File]::SetLastWriteTimeUtc($premiere,[DateTime]::UtcNow.AddDays(-31))
        $etranger=Join-Path $env:PSSQLITE_COPIES 'personnel.sqlite'
        [IO.File]::WriteAllText($etranger,'à conserver')
        $null=Invoke-Reconstruction executer
        Test-Path -LiteralPath $premiere | Should -BeFalse
        foreach ($i in 1..10) { $null=Invoke-Reconstruction executer }
        @(Get-ChildItem -LiteralPath $env:PSSQLITE_COPIES -Filter 'pssqlite-*.sqlite').Count | Should -Be 10
        [IO.File]::ReadAllText($etranger) | Should -BeExactly 'à conserver'
        { Invoke-SqlReconstruction "ATTACH ':memory:' AS autre" } | Should -Throw
    }
    It 'interrompt la copie des données et restaure le schéma et le contenu complet' {
        $null=Invoke-SqlReconstruction 'CREATE TABLE t(a,b); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<10000) INSERT INTO t SELECT i,i*3 FROM n'
        $avant=Get-EtatReconstruction
        $demande=[PsSqlite.ReconstructionTable]::new()
        $demande.Table='t'
        $demande.Travail=$d.travail
        $demande.Confirme=$true
        # Une expression constante serait évaluée une seule fois pour les 10 000 lignes.
        $demande.Corps='(a INTEGER, b INTEGER CHECK(length(hex(zeroblob(64000+a)))=128000+2*a))'
        $demande.Ajouter('a','a')
        $demande.Ajouter('b','b')
        $tache=$s.LancerReconstruction($demande,$true)
        $chrono=[Diagnostics.Stopwatch]::StartNew()
        while (!$tache.IsCompleted -and $demande.Etape -ne 5 -and $chrono.Elapsed.TotalSeconds -lt 30) { Start-Sleep -Milliseconds 1 }
        $demande.Etape | Should -Be 5
        (Invoke-Reconstruction interrompre).interrompu | Should -BeTrue
        $bilan=$tache.GetAwaiter().GetResult() | ConvertFrom-Json
        $bilan.code | Should -Be 9
        $bilan.etape | Should -Be 5
        Get-EtatReconstruction | Should -BeExactly $avant
        (Invoke-Reconstruction interrompre).interrompu | Should -BeFalse
    }
}
