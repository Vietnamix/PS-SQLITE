BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function Invoke-Table([string]$Operation,[hashtable]$Corps=@{},[int]$Statut=200) {
        if (!$Corps.id) { $Corps.id=$bd.id }
        $r=Invoke-PsSqliteSimulation $etat "/api/modules/concepteur-table/$Operation" (ConvertTo-Json -InputObject $Corps -Depth 10 -Compress)
        $r.StatusCode | Should -Be $Statut -Because $r.Texte
        return (ConvertFrom-Json -InputObject $r.Texte)
    }
    function Invoke-SqlTable([string]$Sql) {
        $r=Invoke-PsSqliteJson $etat /api/executer @{id=$bd.id;sql=$Sql}
        if ($r.jeux.Count) { return ,$r.jeux[0].lignes }
    }
    function New-TableEssai([string]$Sql) {
        Invoke-Table appliquer @{sql=$Sql;confirme=$true}
    }
    function Get-PlanTable([string]$Sql,[string[]]$Sources) {
        $o=Invoke-Table charger @{table='t'}
        Invoke-Table valider @{table='t';ancienSql=$o.ancienSql;sql=$Sql;sources=$Sources}
    }
    function Get-EmpreinteTable([string]$Nom) {
        $resultat=@()
        foreach ($pragma in 'table_xinfo','foreign_key_list','index_list') {
            $lignes=Invoke-SqlTable "PRAGMA $pragma('$Nom')"
            if ($pragma -eq 'index_list') {
                foreach ($ligne in $lignes) {
                    $detail=Invoke-SqlTable "PRAGMA index_xinfo('$($ligne[1])')"
                    $resultat+=ConvertTo-Json -InputObject $detail -Depth 6 -Compress
                    $ligne[1]=$ligne[1].Replace($Nom,'table')
                }
            }
            $resultat+=ConvertTo-Json -InputObject $lignes -Depth 6 -Compress
        }
        return $resultat -join '|'
    }
}

Describe 'Concepteur de table par les routes en mémoire' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8797 $false $racine $fichiers
        $chemin=Join-Path $TestDrive ([guid]::NewGuid().ToString()+'.sqlite')
        $bd=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $init=Invoke-Table charger
        $version=$init.version
    }
    AfterEach {
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'expose les schémas, collations et clés, y compris le schéma temporaire' {
        $init.schemas | Should -Contain 'main'
        $init.schemas | Should -Contain 'temp'
        $init.collations | Should -Contain 'NOCASE'
        $init.foreignKeys | Should -BeTrue
        $null=Invoke-SqlTable 'PRAGMA foreign_keys=OFF'
        (Invoke-Table charger).foreignKeys | Should -BeFalse
        $null=Invoke-Table appliquer @{schema='temp';sql='CREATE TABLE temp.t(a TEXT UNIQUE)';confirme=$true}
        (Invoke-Table charger @{schema='temp';table='t'}).definition.colonnes[0].nom | Should -Be 'a'
        (Invoke-SqlTable 'SELECT count(*) FROM main.sqlite_master')[0][0] | Should -Be 0
    }

    It 'prépare sans écrire, exige une confirmation et cite chaque identifiant' {
        $sql='CREATE TABLE "main"."été ""select""" ("from" INTEGER PRIMARY KEY AUTOINCREMENT, "où ""a" TEXT NOT NULL COLLATE NOCASE UNIQUE DEFAULT ''été'', b NUMERIC(8,2) DEFAULT (1+2), CHECK (b>0))'
        $v=Invoke-Table valider @{sql=$sql}
        $v.definition.nom | Should -BeExactly 'été "select"'
        $v.definition.colonnes[0].clauses[0].auto | Should -BeTrue
        $v.definition.colonnes[1].clauses[1].valeur | Should -Be 'NOCASE'
        (Invoke-Table appliquer @{sql=$sql} 400).erreur | Should -Match 'confirmation'
        (Invoke-SqlTable 'PRAGMA schema_version')[0][0] | Should -Be 0
        $r=New-TableEssai $sql
        $r.ok | Should -BeTrue
        $r.verificationCles.Count | Should -Be 0
        $null=Invoke-SqlTable 'INSERT INTO "été ""select""" DEFAULT VALUES'
        $ligne=(Invoke-SqlTable 'SELECT * FROM "été ""select"""')[0]
        $ligne[0] | Should -Be 1
        $ligne[1] | Should -BeExactly 'été'
        $ligne[2] | Should -Be 3
        (Invoke-Table charger @{table='été "select"'}).definition.colonnes[1].nom | Should -BeExactly 'où "a'
        (Invoke-Table valider @{sql=$sql} 400).erreur | Should -Match 'existe déjà'
    }

    It 'refuse les noms et options invalides et les lots sans toucher au schéma' {
        foreach ($cas in @(
            @{sql='CREATE TABLE ""(a)';motif='vide'}
            @{sql='CREATE TABLE sqlite_test(a)';motif='réservé'}
            @{sql='CREATE TABLE t("")';motif='vide'}
            @{sql='CREATE TABLE t(a,A)';motif='double'}
            @{sql='CREATE TABLE t(a) WITHOUT ROWID';motif='clé primaire'}
            @{sql='CREATE TABLE t(a INT PRIMARY KEY AUTOINCREMENT)';motif='AUTOINCREMENT'}
            @{sql='CREATE TABLE t(a INTEGER AUTOINCREMENT)';motif='AUTOINCREMENT'}
            @{sql='CREATE TABLE t(a INTEGER PRIMARY KEY AUTOINCREMENT) WITHOUT ROWID';motif='AUTOINCREMENT'}
            @{sql='CREATE TABLE t(a NUMERIC) STRICT';motif='STRICT'}
            @{sql='CREATE TABLE t(a); DROP TABLE t';motif='seule instruction'}
            @{sql='CREATE TABLE t(a CHECK (a+))';motif='syntaxe'}
            @{sql='CREATE TABLE t(a CHECK (absente>0))';motif='absente'}
            @{sql='CREATE TABLE temp.t(x)';motif='schéma'}
        )) {
            (Invoke-Table appliquer @{sql=$cas.sql;confirme=$true} 400).erreur | Should -Match $cas.motif
        }
        (Invoke-SqlTable 'PRAGMA schema_version')[0][0] | Should -Be 0
        $null=Invoke-Table charger @{id='absente'} 404
        $null=Invoke-Table valider @{sql=12} 400
    }

    It 'respecte la version effective pour STRICT et les deux stockages générés' {
        if ($env:PSSQLITE_SIMULER_VERSION -eq '3.23.2') { $version | Should -Be 3023002 }
        if ($env:PSSQLITE_SIMULER_VERSION -eq '3.29.0') { $version | Should -Be 3029000 }
        $strict='CREATE TABLE s(a INT,b INTEGER,c REAL,d TEXT,e BLOB,f ANY) STRICT'
        $calcul='CREATE TABLE g(a INTEGER, b INT AS (a+1) VIRTUAL, c INTEGER GENERATED ALWAYS AS (a*2) STORED)'
        if ($version -ge 3037000) {
            (New-TableEssai $strict).definition.strict | Should -BeTrue
            (Invoke-Table charger @{table='s'}).definition.strict | Should -BeTrue
        } else { (Invoke-Table valider @{sql=$strict} 400).erreur | Should -Match '3.37' }
        if ($version -ge 3031000) {
            $null=New-TableEssai $calcul
            $null=Invoke-SqlTable 'INSERT INTO g(a) VALUES (6)'
            (Invoke-SqlTable 'SELECT b,c FROM g')[0] | Should -Be @(7,12)
            $d=(Invoke-Table charger @{table='g'}).definition
            $d.colonnes[2].clauses[0].genre | Should -Be 'STORED'
        } else { (Invoke-Table valider @{sql=$calcul} 400).erreur | Should -Match '3.31' }
    }

    It 'annule la création si foreign_key_check rencontre une clé parente non unique' {
        $null=Invoke-SqlTable 'CREATE TABLE p(a INT)'
        $sql='CREATE TABLE f(b INT REFERENCES p(a))'
        $null=Invoke-Table valider @{sql=$sql}
        (Invoke-Table appliquer @{sql=$sql;confirme=$true} 400).erreur | Should -Match 'clé étrangère'
        (Invoke-SqlTable "SELECT count(*) FROM sqlite_master WHERE name='f'")[0][0] | Should -Be 0
    }

    It 'préserve le CREATE original pour les constructions non représentables' {
        $sql='CREATE TABLE délicat(a INTEGER PRIMARY KEY DESC, b TEXT UNIQUE ON CONFLICT IGNORE)'
        $null=Invoke-SqlTable $sql
        $r=Invoke-Table charger @{table='délicat'}
        $r.refus | Should -Match 'délicat.*CREATE'
        $r.script | Should -BeExactly ($sql+';')
        $null=Invoke-Table appliquer @{table='délicat';ancienSql=$sql;sql='CREATE TABLE délicat(a,b)';confirme=$true} 400
        (Invoke-SqlTable "SELECT sql FROM sqlite_master WHERE name='délicat'")[0][0] | Should -BeExactly $sql
    }

    It 'relit les contraintes et recrée sous un autre nom par le générateur réel du navigateur' {
        $null=Invoke-SqlTable 'CREATE TABLE p(x,y,PRIMARY KEY(x,y))'
        $cas=@(
            '(a INTEGER CONSTRAINT identité PRIMARY KEY AUTOINCREMENT, b TEXT COLLATE RTRIM NOT NULL DEFAULT ''l''''été, )'' UNIQUE CHECK(length(b)>1), c DOUBLE PRECISION DEFAULT -3.2)',
            '(a TEXT, b INT, CONSTRAINT pk PRIMARY KEY(b,a), CONSTRAINT u UNIQUE(a,b), CONSTRAINT "vérifier" CHECK (length(a)>0 AND b IN (1,2))) WITHOUT ROWID',
            '(a,b,c, CONSTRAINT fk FOREIGN KEY (a,b) REFERENCES p(x,y) ON UPDATE CASCADE ON DELETE SET NULL DEFERRABLE INITIALLY DEFERRED, FOREIGN KEY(b,c) REFERENCES p ON DELETE RESTRICT)',
            '(a TEXT, b INTEGER CONSTRAINT lien REFERENCES originale0(a) ON DELETE CASCADE, c BLOB DEFAULT X''ABCD'', d TEXT DEFAULT (lower(''A'')))'
        )
        if ($version -ge 3037000) { $cas+='(a INT, b TEXT AS (printf(''%d'',a)) VIRTUAL, c INTEGER AS (a*2) STORED, CHECK (c>=0)) STRICT' }
        $fichier=Join-Path $TestDrive 'regenerer.cjs'
        $donnees=Join-Path $TestDrive 'definitions.json'
        $scriptNode=@'
const fs=require("node:fs"),vm=require("node:vm");
const [registre,textes,moduleTable,definitions]=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
for (const s of [registre,textes,moduleTable]) vm.runInThisContext(s);
const outil=new Map(PSModules.modules()).get("concepteur-table").outils;
fs.writeFileSync(process.argv[2],JSON.stringify(definitions.map((d,i)=>outil.sqlTable("main",{...d,nom:"copie"+i}))));
'@
        $utf8=[Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText($fichier,$scriptNode,$utf8)
        $definitions=@(for ($i=0;$i -lt $cas.Count;$i++) {
            $null=New-TableEssai "CREATE TABLE originale$i $($cas[$i])"
            $r=Invoke-Table charger @{table="originale$i"}
            $r.refus | Should -BeNullOrEmpty
            $r.definition
        })
        $definitions[2].contraintes[0].differee | Should -BeTrue
        $definitions[2].contraintes[0].nom | Should -Be 'fk'
        $entree=@($fichiers['/registre.js'].Texte,$fichiers['/textes/concepteur-table.js'].Texte,$fichiers['/modules/concepteur-table.js'].Texte,$definitions)
        [IO.File]::WriteAllText($donnees,(ConvertTo-Json -InputObject $entree -Depth 15 -Compress),$utf8)
        & node.exe $fichier $donnees
        $LASTEXITCODE | Should -Be 0
        $scripts=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($donnees))
        function Get-ClausesTable($d) {
            $clauses=@($d.contraintes)+@($d.colonnes | ForEach-Object { $_.clauses })
            return (@($clauses | ForEach-Object { "$($_.nom)|$($_.genre)|$($_.valeur)|$($_.differee)" }) -join '/')
        }
        for ($i=0;$i -lt $cas.Count;$i++) {
            $null=New-TableEssai $scripts[$i]
            Get-EmpreinteTable "copie$i" | Should -BeExactly (Get-EmpreinteTable "originale$i")
            $copie=(Invoke-Table charger @{table="copie$i"}).definition
            Get-ClausesTable $copie | Should -BeExactly (Get-ClausesTable $definitions[$i])
        }
    }

    It 'choisit les ALTER natifs selon la version et construit le contrat de copie' {
        $null=Invoke-SqlTable 'CREATE TABLE t(a INT,b TEXT)'
        $v=Get-PlanTable 'CREATE TABLE z(a INT,b TEXT,c INT NOT NULL DEFAULT 2)'
        $v.instructions | Should -Be @('ALTER TABLE "main"."t" ADD COLUMN c INT NOT NULL DEFAULT 2;','ALTER TABLE "main"."t" RENAME TO "z";')
        $r=Get-PlanTable 'CREATE TABLE t(a INT,n TEXT)' @('a','b')
        if ($version -ge 3025000) { $r.instructions[0] | Should -Match 'RENAME COLUMN "b" TO "n"' }
        else { $r.motif | Should -Match '3.25'; $r.reconstruction.colonnes[1].source | Should -Be 'b' }
        $r=Get-PlanTable 'CREATE TABLE t(a INT)'
        if ($version -ge 3035000) { $r.instructions[0] | Should -Match 'DROP COLUMN "b"' }
        else { $r.motif | Should -Match '3.35' }
        $r=Get-PlanTable 'CREATE TABLE z(n TEXT,a INT,c BLOB)' @('b','a',$null)
        $r.reconstruction.nouveauNom | Should -Be 'z'
        $r.reconstruction.corps | Should -BeExactly '(n TEXT,a INT,c BLOB)'
        $r.reconstruction.colonnes[0].source | Should -BeExactly 'b'
        $r.reconstruction.colonnes[2].source | Should -BeNullOrEmpty
        if ($version -ge 3031000) {
            $r=Get-PlanTable 'CREATE TABLE t(a INT,b TEXT,c INT AS (a*2) STORED)'
            $r.motif | Should -Match 'STORED'
            $r.reconstruction.colonnes.Count | Should -Be 2
            $r.reconstruction.colonnes[0].source | Should -Be 'a'
            (Get-PlanTable 'CREATE TABLE t(a INT,b TEXT,c INT AS (a*2) VIRTUAL)').instructions[0] | Should -Match 'ADD COLUMN'
        }
    }

    It 'écarte les ajouts interdits et les suppressions de colonnes indexées' {
        $null=Invoke-SqlTable 'CREATE TABLE p(id INTEGER PRIMARY KEY); CREATE TABLE t(a,b); CREATE INDEX ix ON t(b)'
        foreach ($clause in 'PRIMARY KEY','UNIQUE','DEFAULT CURRENT_TIMESTAMP','DEFAULT (1+2)','NOT NULL','NOT NULL DEFAULT NULL','DEFAULT 1 REFERENCES p') {
            $r=Get-PlanTable "CREATE TABLE t(a,b,c INT $clause)"
            $r.motif | Should -Match 'Ajout'
            $r.instructions.Count | Should -Be 0
        }
        (Get-PlanTable 'CREATE TABLE t(a)').motif | Should -Not -BeNullOrEmpty
        (Get-PlanTable 'CREATE TABLE t(a,b,c INT DEFAULT NULL REFERENCES p)').instructions[0] | Should -Match 'ADD COLUMN'
        $null=Invoke-SqlTable 'PRAGMA foreign_keys=OFF'
        (Get-PlanTable 'CREATE TABLE t(a,b,c INT DEFAULT 1 REFERENCES p)').instructions[0] | Should -Match 'ADD COLUMN'
    }

    It 'annule tous les ALTER si le dernier échoue et refuse un schéma périmé' {
        $null=Invoke-SqlTable 'CREATE TABLE t(a); INSERT INTO t VALUES (1)'
        $corps=@{table='t';ancienSql='CREATE TABLE t(a)';sql='CREATE TABLE t(a,b,c CHECK(a<0))';confirme=$true}
        $null=Invoke-Table appliquer $corps 400
        (Invoke-SqlTable 'PRAGMA table_info(t)').Count | Should -Be 1
        (Invoke-SqlTable 'SELECT a FROM t')[0][0] | Should -Be 1
        $corps.sql='CREATE TABLE t(a,b DEFAULT 42)'
        $null=Invoke-Table appliquer $corps
        (Invoke-SqlTable 'SELECT b FROM t')[0][0] | Should -Be 42
        (Invoke-Table appliquer $corps 400).erreur | Should -Match 'changé'
    }

    It 'applique les renommages et suppressions autorisés sans altérer la valeur conservée' {
        $null=Invoke-SqlTable "CREATE TABLE t(a,b); INSERT INTO t VALUES ('été',2)"
        $nom=if ($version -ge 3025000) { 'nouveau' } else { 'a' }
        $colonnes=if ($version -ge 3035000) { @('a') } else { @('a','b') }
        $fin=if ($version -ge 3035000) { '' } else { ',b' }
        $null=Invoke-Table appliquer @{table='t';ancienSql='CREATE TABLE t(a,b)';sql="CREATE TABLE z($nom$fin)";sources=@($colonnes);confirme=$true}
        (Invoke-SqlTable "SELECT $nom FROM z")[0][0] | Should -BeExactly 'été'
        (Invoke-SqlTable 'PRAGMA table_info(z)').Count | Should -Be @($colonnes).Count
    }

    It 'respecte la lecture seule et la transaction de la session' {
        $ro=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin;lectureSeule=$true}
        $corps=@{id=$ro.id;sql='CREATE TABLE t(a)';confirme=$true}
        $null=Invoke-Table valider $corps
        $null=Invoke-Table appliquer $corps 403
        $null=Invoke-SqlTable 'BEGIN'
        (Invoke-Table appliquer @{sql=$corps.sql;confirme=$true} 400).erreur | Should -Match 'transaction'
        $null=Invoke-SqlTable 'ROLLBACK'
    }
}

Describe 'Dépendances du concepteur de table' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8797 $false $racine $fichiers
        $bd=Invoke-PsSqliteJson $etat /api/creer @{chemin=(Join-Path $TestDrive ([guid]::NewGuid().ToString()+'.sqlite'))}
    }
    AfterEach {
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'évite une suppression qui rendrait une vue invalide et protège son renommage ancien' {
        $null=Invoke-SqlTable 'CREATE TABLE t(a,b); CREATE VIEW lecture AS SELECT b FROM t'
        (Get-PlanTable 'CREATE TABLE t(a)').motif | Should -Not -BeNullOrEmpty
        $v=Get-PlanTable 'CREATE TABLE z(a,b)'
        if ($v.version -lt 3025000) { $v.motif | Should -Match 'lecture' }
        else { $v.instructions[0] | Should -Match 'RENAME TO' }
    }

    It 'refuse une colonne disparue que SQLite pourrait traiter comme une chaîne dans CHECK' {
        $sql='CREATE TABLE t(a,b,CHECK ("b" IS NOT NULL))'
        $null=Invoke-SqlTable $sql
        $corps=@{table='t';ancienSql=$sql;sql='CREATE TABLE t(a,CHECK ("b" IS NOT NULL))'}
        (Invoke-Table valider $corps 400).erreur | Should -Match 'CHECK.*b'
    }

    It 'ne lance jamais une reconstruction par la route des ALTER' {
        $sql='CREATE TABLE t(a TEXT,b)'
        $null=Invoke-SqlTable $sql
        $corps=@{table='t';ancienSql=$sql;sql='CREATE TABLE t(a INT,b)';confirme=$true}
        (Invoke-Table appliquer $corps 400).erreur | Should -Match 'Reconstruction.*type'
        (Invoke-Table charger @{table='t'}).ancienSql | Should -BeExactly $sql
    }

    It 'écarte les tables système, virtuelles, auxiliaires et les vues' {
        $null=Invoke-SqlTable 'CREATE TABLE t(a INTEGER PRIMARY KEY AUTOINCREMENT); CREATE VIRTUAL TABLE v USING fts5(texte); CREATE VIEW w AS SELECT * FROM t'
        foreach ($nom in 'sqlite_sequence','v','v_data','w') {
            $null=Invoke-Table charger @{table=$nom} 400
        }
    }
}
