BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $routeEdition = '/api/modules/edition-donnees'
    function Invoke-EditionTest($Action,$Origine,$Saisies,$Table='articles',$Version=$page.version) {
        $objet = @{id=$session.Id;table=$Table;action=$Action;version=$Version;origine=$Origine;saisies=$Saisies}
        Invoke-PsSqliteJson $etat $routeEdition $objet
    }
    function Invoke-SqlEditionTest([string]$Sql) {
        $null = $session.Executer($Sql,$null,$null,100)
    }
}

Describe 'Édition des données par la route du script assemblé' {
    BeforeEach {
        $etat = New-PsSqliteEtat 8786 $false $racine $fichiers
        $base = Join-Path $TestDrive ("édition-"+[guid]::NewGuid()+".sqlite")
        $session = [PsSqlite.Session]::new($base,$false,$true)
        $etat.Sessions[$session.Id] = $session
        Invoke-SqlEditionTest @'
CREATE TABLE parents(id INTEGER PRIMARY KEY);
INSERT INTO parents VALUES(1);
CREATE TABLE articles(libelle TEXT COLLATE NOCASE NOT NULL UNIQUE ON CONFLICT REPLACE,
  quantite INTEGER CHECK(quantite>0), note TEXT DEFAULT 'défaut', ref INTEGER REFERENCES parents(id) DEFERRABLE INITIALLY DEFERRED,
  photo BLOB, double_q INTEGER AS (quantite*2));
INSERT INTO articles VALUES('Été',1,NULL,1,X'00ABFF'),('Autre',2,'',NULL,NULL);
'@
        $page = Invoke-EditionTest lire
        $ligne = $page.lignes[0]
    }
    AfterEach {
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'lie un entier et le texte Unicode par rowid, distingue chaîne vide et NULL et relit le calcul' {
        $page.identite[0] | Should -BeExactly 'rowid'
        $valeur = 'O''Neil "été" 東京 🐈 ?; DROP TABLE articles;'
        $r = Invoke-EditionTest modifier $ligne @(("s"+$valeur),'s003','s','-','-','-')
        $r.ligne[1] | Should -BeExactly ("s"+$valeur)
        $r.ligne[2] | Should -BeExactly 'i3'
        $r.ligne[3] | Should -BeExactly 's'
        $r.ligne[5] | Should -BeExactly 'bAKv/'
        $r.ligne[6] | Should -BeExactly 'i6'
        $r.journal[0].sql | Should -Match 'WHERE "rowid" IS \?'
        $r.journal[0].sql | Should -Not -Match 'DROP'
        $r.journal[0].valeurs[0] | Should -BeExactly $valeur
        ($r.journal[0].valeurs[1] -is [string]) | Should -BeFalse
        $r.journal[0].valeurs[1] | Should -Be 3
        $suite = Invoke-EditionTest modifier $r.ligne @('-','-','n','-','-','-')
        $suite.ligne[3] | Should -BeExactly 'n'
        (Invoke-EditionTest lire).lignes[1][1] | Should -BeExactly 'sAutre'
    }

    It 'ajoute avec défaut, limite la lecture et supprime seulement la ligne ajoutée' {
        $r = Invoke-EditionTest ajouter $null @('sNouvelle','s7','-','-','-','-')
        $r.ligne[3] | Should -BeExactly 'sdéfaut'
        $r.ligne[6] | Should -BeExactly 'i14'
        (Invoke-EditionTest lire).lignes.Count | Should -Be 3
        $limite = Invoke-PsSqliteJson $etat $routeEdition @{id=$session.Id;table='articles';action='lire';plafond=1}
        $limite.lignes.Count | Should -Be 1
        $d = Invoke-EditionTest supprimer $r.ligne
        $d.journal[0].sql | Should -Match 'DELETE FROM.*COLLATE BINARY IS \?'
        (Invoke-EditionTest lire).lignes.Count | Should -Be 2
        (Invoke-EditionTest recharger $r.ligne).ligne | Should -BeNullOrEmpty
    }

    It 'modifie une clé primaire simple WITHOUT ROWID en préservant les Int64 et les affinités' {
        Invoke-SqlEditionTest "CREATE TABLE t(id INTEGER PRIMARY KEY, f REAL, s TEXT, q NUMERIC) WITHOUT ROWID; INSERT INTO t VALUES(9223372036854775807,1.25,'002',4)"
        $p = Invoke-EditionTest lire -Table t
        $p.lignes[0][1] | Should -BeExactly 'i9223372036854775807'
        $r = Invoke-EditionTest modifier $p.lignes[0] @('s5','s1.75','s003','s004') t $p.version
        ($r.ligne -join '|') | Should -BeExactly 'n|i5|r1.75|s003|i4'
        $r.journal[0].valeurs[1] | Should -Be 1.75
        $r.journal[0].valeurs[2] | Should -BeExactly '003'
    }

    It 'cite les identifiants et cible la clé composite dans son ordre déclaré' {
        Invoke-SqlEditionTest @'
CREATE TABLE "été""s" ("clé""1" TEXT, b INTEGER, valeur TEXT, PRIMARY KEY(b,"clé""1")) WITHOUT ROWID;
INSERT INTO "été""s" VALUES ('x',1,'a'),('x',2,'a'),('y',1,'a');
'@
        $nom = 'été"s'
        $p = Invoke-EditionTest lire -Table $nom
        ($p.identite -join '|') | Should -BeExactly 'b|clé"1'
        $r = Invoke-EditionTest modifier $p.lignes[0] @('szz','-','sà') $nom $p.version
        $r.journal[0].sql | Should -Match 'WHERE "b" IS \? AND "clé""1" IS \?'
        $r.ligne[1] | Should -BeExactly 'szz'
        $null = Invoke-EditionTest supprimer $r.ligne -Table $nom -Version $p.version
        (Invoke-EditionTest lire -Table $nom).lignes.Count | Should -Be 2
    }

    It 'détecte le conflit de <Action> même sur une différence de casse, puis recharge' -TestCases @(
        @{Action='modifier'}
        @{Action='supprimer'}
    ) {
        param($Action)
        $autre = [PsSqlite.Session]::new($base,$false,$false)
        try { $null = $autre.Executer("UPDATE articles SET libelle='ÉTé' WHERE rowid=1",$null,$null,100) }
        finally { $autre.Dispose() }
        $r = Invoke-EditionTest $Action $ligne @('-','s8','-','-','-','-')
        $r.conflit | Should -Match 'changé'
        $relue = Invoke-EditionTest recharger $ligne
        $relue.ligne[1] | Should -BeExactly 'sÉTé'
        $relue.ligne[2] | Should -BeExactly 'i1'
    }

    It 'annule la ligne en erreur <Contrainte> et accepte sa correction' -TestCases @(
        @{Contrainte='NOT NULL';Indice=0;Valeur='n'}
        @{Contrainte='UNIQUE';Indice=0;Valeur='sAutre'}
        @{Contrainte='CHECK';Indice=1;Valeur='s0'}
        @{Contrainte='FOREIGN KEY';Indice=3;Valeur='s42'}
    ) {
        param($Contrainte,$Indice,$Valeur)
        $saisies = @('-','-','sincorrect','-','-','-')
        $saisies[$Indice] = $Valeur
        $r = Invoke-EditionTest modifier $ligne $saisies
        $r.code | Should -Be 19
        $r.erreur | Should -Match $Contrainte
        $r.journal[0].sql | Should -Match 'UPDATE'
        $r = Invoke-EditionTest modifier $ligne @('-','s4','-','-','-','-')
        $r.ligne[2] | Should -BeExactly 'i4'
        $r.ligne[3] | Should -BeExactly 'n'
        (Invoke-EditionTest lire).lignes.Count | Should -Be 2
    }

    It 'refuse les écritures sur une colonne générée ou un BLOB et une vue' {
        $page.colonnes[4].modifiable | Should -BeFalse
        $page.colonnes[5].generee | Should -BeTrue
        { Invoke-EditionTest modifier $ligne @('-','-','-','-','sabc','-') } | Should -Throw '*BLOB*'
        { Invoke-EditionTest modifier $ligne @('-','-','-','-','-','sabc') } | Should -Throw '*générée*'
        Invoke-SqlEditionTest 'CREATE VIEW v AS SELECT * FROM articles'
        { Invoke-EditionTest lire -Table v } | Should -Throw '*introuvable*'
        { Invoke-EditionTest supprimer $ligne } | Should -Throw '*schéma*'
    }

    It 'trouve un alias de rowid, puis passe en lecture seule quand les trois noms sont masqués' {
        Invoke-SqlEditionTest "CREATE TABLE t(ROWID, v); INSERT INTO t VALUES(0,'a'),(0,'b')"
        $p = Invoke-EditionTest lire -Table t
        $m = Invoke-EditionTest modifier $p.lignes[1] @('-','sx') t $p.version
        $m.journal[0].sql | Should -Match '"_rowid_" IS'
        (Invoke-EditionTest lire -Table t).lignes[0][2] | Should -BeExactly 'sa'
        Invoke-SqlEditionTest 'ALTER TABLE t ADD COLUMN _rowid_; ALTER TABLE t ADD COLUMN oid'
        $p = Invoke-EditionTest lire -Table t
        $p.raison | Should -Match 'masqués'
        { Invoke-EditionTest supprimer $p.lignes[0] -Table t -Version $p.version } | Should -Throw '*lecture seule*'
    }

    It 'applique la lecture seule de la session sur la route et dans le moteur' {
        $ro = [PsSqlite.Session]::new($base,$true,$false)
        $etat.Sessions[$ro.Id]=$ro
        $obj = @{id=$ro.Id;table='articles';action='lire'}
        (Invoke-PsSqliteJson $etat $routeEdition $obj).raison | Should -Match 'lecture seule'
        $obj.action = 'supprimer'
        (Invoke-PsSqliteSimulation $etat $routeEdition (ConvertTo-Json $obj)).StatusCode | Should -Be 403
        { $ro.EditerDonnees('articles','supprimer',200,$page.version,$ligne,$null) } | Should -Throw '*lecture seule*'
    }

    It 'respecte la transaction externe, conserve la ligne précédente et annule les effets de RAISE(IGNORE)' {
        Invoke-SqlEditionTest 'BEGIN; UPDATE articles SET note=''en attente'' WHERE rowid=1'
        { Invoke-EditionTest supprimer $ligne } | Should -Throw '*transaction ouverte*'
        Invoke-SqlEditionTest 'ROLLBACK'
        Invoke-SqlEditionTest @'
CREATE TRIGGER refus BEFORE UPDATE ON articles WHEN new.quantite=9 BEGIN
  DELETE FROM articles WHERE rowid=2;
  SELECT RAISE(IGNORE);
END;
'@
        $page = Invoke-EditionTest lire
        $ok = Invoke-EditionTest modifier $ligne @('-','s3','-','-','-','-')
        $r = Invoke-EditionTest modifier $ok.ligne @('-','s9','-','-','-','-')
        $r.conflit | Should -Not -BeNullOrEmpty
        $apres = Invoke-EditionTest lire
        $apres.lignes.Count | Should -Be 2
        $apres.lignes[0][2] | Should -BeExactly 'i3'
    }

    It 'relit la clé entière après changement et les effets du déclencheur AFTER' {
        Invoke-SqlEditionTest @'
CREATE TABLE t(id INTEGER PRIMARY KEY, nom TEXT DEFAULT 'été');
CREATE TRIGGER corriger AFTER UPDATE ON t WHEN new.nom='abc' BEGIN
  UPDATE t SET nom='ABC' WHERE id=new.id;
END;
'@
        $p = Invoke-EditionTest lire -Table t
        $a = Invoke-EditionTest ajouter $null @('-','-') t $p.version
        ($a.ligne -join '|') | Should -BeExactly 'i1|i1|sété'
        $m = Invoke-EditionTest modifier $a.ligne @('s9','sabc') t $p.version
        ($m.ligne -join '|') | Should -BeExactly 'i9|i9|sABC'
    }

    It 'distingue un alias de rowid explicite et une clé DESC quand les trois noms sont masqués' {
        Invoke-SqlEditionTest @'
CREATE TABLE t(rowid, oid, _rowid_, identifiant INTEGER PRIMARY KEY);
CREATE TABLE u(rowid, oid, _rowid_, identifiant INTEGER PRIMARY KEY DESC);
INSERT INTO t VALUES(0,0,0,1),(0,0,0,2);
'@
        $p = Invoke-EditionTest lire -Table t
        $p.identite[0] | Should -BeExactly 'identifiant'
        $r = Invoke-EditionTest modifier $p.lignes[1] @('smodifié','-','-','-') t $p.version
        $r.ligne[1] | Should -BeExactly 'smodifié'
        (Invoke-EditionTest lire -Table u).raison | Should -Match 'lecture seule'
    }
}
