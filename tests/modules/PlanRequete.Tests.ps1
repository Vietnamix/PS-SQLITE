BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function Ouvrir-Onglet($Base=$base) {
        Invoke-PsSqliteJson $etat /api/modules/requete/ouvrir @{id=$Base.id}
    }
    function Executer-Onglet([string]$Sql,$Onglet=$a,$Base=$base) {
        Invoke-PsSqliteJson $etat /api/modules/requete/executer @{id=$Base.id;onglet=$Onglet.id;sql=$Sql}
    }
    function Plan-Onglet([string]$Sql,$Onglet=$a,$Base=$base) {
        Invoke-PsSqliteJson $etat /api/modules/requete/plan @{id=$Base.id;onglet=$Onglet.id;sql=$Sql}
    }
    function Valeur([string]$Sql,$Onglet=$a,$Base=$base) {
        $r=Executer-Onglet $Sql $Onglet $Base
        @($r.messages | Where-Object { $_.erreur }).Count | Should -Be 0
        return $r.jeux[0].lignes[0][0]
    }
    function Details($Entree) { return @($Entree.lignes | ForEach-Object { $_.detail }) }
    $schemaPlan=@'
CREATE TABLE clients(id INTEGER PRIMARY KEY, nom TEXT, ville TEXT);
CREATE TABLE commandes(id INTEGER PRIMARY KEY, client INTEGER, montant REAL);
CREATE INDEX ix_clients_ville ON clients(ville);
INSERT INTO clients(nom, ville) VALUES ('Léa','Lyon'),('Marc','Nantes'),('Inès','Lyon');
INSERT INTO commandes(client, montant) VALUES (1,10.5),(1,20),(2,7),(3,99);
'@
}

Describe 'Plan d''exécution estimé de la fenêtre SQL (F-145)' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $chemin=Join-Path $TestDrive (([guid]::NewGuid().ToString('N'))+'.sqlite')
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $a=Ouvrir-Onglet
        $r=Executer-Onglet $schemaPlan
        @($r.messages | Where-Object { $_.erreur }).Count | Should -Be 0
        $capacites=ConvertFrom-Json (Invoke-PsSqliteSimulation $etat /api/capacites).Texte
    }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'signale un SCAN sur une table sans index, un SEARCH par index et par clé primaire' {
        $r=Plan-Onglet "SELECT * FROM commandes WHERE montant > 10;`nSELECT nom FROM clients WHERE ville = 'Lyon';`nSELECT * FROM clients WHERE id = 2"
        @($r.instructions).Count | Should -Be 3
        $r.transaction | Should -BeFalse
        foreach ($x in $r.instructions) {
            $x.format | Should -Be 'arbre'
            $x.PSObject.Properties['erreur'] | Should -BeNullOrEmpty
            foreach ($l in $x.lignes) {
                $l.PSObject.Properties.Name | Should -Be @('id','parent','detail')
            }
        }
        Details $r.instructions[0] | Should -Match '^SCAN (TABLE )?commandes$'
        Details $r.instructions[1] | Should -Match '^SEARCH (TABLE )?clients USING INDEX ix_clients_ville \(ville=\?\)$'
        Details $r.instructions[2] | Should -Match '^SEARCH (TABLE )?clients USING INTEGER PRIMARY KEY \(rowid=\?\)$'
        $r.instructions[1].debut | Should -Be ("SELECT * FROM commandes WHERE montant > 10;`n".Length)
        $r.instructions[1].texte | Should -BeExactly "SELECT nom FROM clients WHERE ville = 'Lyon';"
        $r.instructions[2].fin | Should -Be ($r.instructions[2].debut + 'SELECT * FROM clients WHERE id = 2'.Length)
    }

    It 'montre un AUTOMATIC INDEX sur une jointure sans index et un USE TEMP B-TREE pour un ORDER BY sans index' {
        $r=Plan-Onglet 'SELECT * FROM clients c JOIN commandes o ON o.client = c.nom; SELECT * FROM commandes ORDER BY montant'
        @(Details $r.instructions[0] | Where-Object { $_ -match 'USING AUTOMATIC (PARTIAL )?(COVERING )?INDEX' }).Count | Should -Be 1
        Details $r.instructions[0] | Where-Object { $_ -match '^SCAN' } | Should -Not -BeNullOrEmpty
        Details $r.instructions[1] | Should -Contain 'USE TEMP B-TREE FOR ORDER BY'
        (Details $r.instructions[1])[0] | Should -Match '^SCAN (TABLE )?commandes$'
    }

    It 'construit l''arbre d''une sous-requête corrélée par id et parent' {
        $r=Plan-Onglet 'SELECT nom, (SELECT sum(montant) FROM commandes o WHERE o.client = c.id) AS total FROM clients c'
        $lignes=@($r.instructions[0].lignes)
        $sousRequete=@($lignes | Where-Object { $_.detail -match 'CORRELATED SCALAR SUBQUERY' })
        $sousRequete.Count | Should -Be 1
        $sousRequete[0].parent | Should -Be 0
        $enfants=@($lignes | Where-Object { $_.parent -eq $sousRequete[0].id })
        $enfants.Count | Should -BeGreaterThan 0
        $enfants[0].detail | Should -Match '^SCAN (TABLE )?(commandes|o)( AS o)?$'
        @($lignes | Where-Object { $_.parent -eq 0 -and $_.detail -match '^SCAN (TABLE )?(clients|c)( AS c)?$' }).Count | Should -Be 1
    }

    It 'traite chaque instruction du lot à part : une instruction qui dépend d''une précédente échoue seule' {
        $sql="CREATE TABLE nouvelle(x);`nSELECT * FROM nouvelle;`nSELEC 1;`n/* suite */ SELECT * FROM clients WHERE id = 1;`nATTACH 'autre.sqlite' AS autre"
        $r=Plan-Onglet $sql
        @($r.instructions).Count | Should -Be 5
        $x=$r.instructions
        $x[0].sansPlan | Should -Be 'vide'
        $x[0].texte | Should -BeExactly 'CREATE TABLE nouvelle(x);'
        $x[1].erreur | Should -Be 'no such table: nouvelle'
        $x[1].code | Should -Be 1
        $x[1].debut | Should -Be $sql.IndexOf('SELECT * FROM nouvelle')
        $x[1].position | Should -Be -1
        $x[2].erreur | Should -Match 'syntax error'
        $x[2].texte | Should -BeExactly 'SELEC 1;'
        if ($capacites.positionErreur) { $x[2].position | Should -Be $sql.IndexOf('SELEC 1') }
        else { $x[2].position | Should -Be -1 }
        # Comme pour l'exécution, le commentaire qui précède l'instruction n'en fait pas partie.
        $x[3].debut | Should -Be $sql.IndexOf('SELECT * FROM clients WHERE id = 1')
        $x[3].texte | Should -BeExactly 'SELECT * FROM clients WHERE id = 1;'
        Details $x[3] | Should -Match '^SEARCH (TABLE )?clients USING INTEGER PRIMARY KEY'
        # L'autorisateur s'applique à la préparation : ATTACH reste refusé.
        $x[4].erreur | Should -Be 'not authorized'
        $x[4].code | Should -Be 23
        Valeur "SELECT count(*) FROM sqlite_master WHERE name = 'nouvelle'" | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Split-Path $chemin) 'autre.sqlite') | Should -BeFalse
    }

    It 'signale les instructions sans plan et ne prépare jamais un PRAGMA' {
        $sql='BEGIN; PRAGMA foreign_keys=OFF; PRAGMA user_version = 7; COMMIT; EXPLAIN PRAGMA journal_mode=WAL; EXPLAIN QUERY PLAN SELECT * FROM clients WHERE id = 1; /* fin */'
        $r=Plan-Onglet $sql
        @($r.instructions).Count | Should -Be 6
        @($r.instructions[0..4] | ForEach-Object { $_.sansPlan }) | Should -Be @('vide','pragma','pragma','vide','pragma')
        $r.instructions[5].PSObject.Properties['sansPlan'] | Should -BeNullOrEmpty
        Details $r.instructions[5] | Should -Match '^SEARCH (TABLE )?clients USING INTEGER PRIMARY KEY'
        $r.transaction | Should -BeFalse
        Valeur 'PRAGMA foreign_keys' | Should -Be 1
        Valeur 'PRAGMA user_version' | Should -Be 0
        Valeur 'PRAGMA journal_mode' | Should -Not -Be 'wal'
    }

    It 'n''exécute aucune instruction : INSERT, DELETE, UPDATE et DROP TABLE passés au plan ne changent rien, hors historique' {
        $avantHistorique=[PsSqlite.Historique]::Fichier
        $fichierHistorique=Join-Path $TestDrive ('historique-'+[guid]::NewGuid().ToString('N')+'.jsonl')
        [PsSqlite.Historique]::Fichier=$fichierHistorique
        try {
            $version=Valeur 'PRAGMA schema_version'
            Test-Path -LiteralPath $fichierHistorique | Should -BeTrue
            Remove-Item -LiteralPath $fichierHistorique
            $sql=@'
INSERT INTO clients(nom, ville) VALUES ('Nouveau','Paris');
INSERT INTO commandes(client, montant) SELECT id, 1 FROM clients;
DELETE FROM commandes;
UPDATE clients SET nom = NULL;
DROP TABLE commandes;
DROP INDEX ix_clients_ville;
CREATE TABLE plus(x);
VACUUM
'@
            $r=Plan-Onglet $sql
            @($r.instructions).Count | Should -Be 8
            @($r.instructions | Where-Object { $_.erreur }).Count | Should -Be 0
            Details $r.instructions[1] | Should -Match '^SCAN (TABLE )?clients'
            Test-Path -LiteralPath $fichierHistorique | Should -BeFalse
            Valeur 'SELECT count(*) FROM clients' | Should -Be 3
            Valeur 'SELECT count(*) FROM commandes' | Should -Be 4
            Valeur 'SELECT count(*) FROM clients WHERE nom IS NULL' | Should -Be 0
            Valeur "SELECT count(*) FROM sqlite_master WHERE name IN ('commandes','ix_clients_ville')" | Should -Be 2
            Valeur "SELECT count(*) FROM sqlite_master WHERE name = 'plus'" | Should -Be 0
            Valeur 'PRAGMA schema_version' | Should -Be $version
        } finally { [PsSqlite.Historique]::Fichier=$avantHistorique }
    }

    It 'fonctionne en lecture seule sans rien écrire et garde l''autorisateur' {
        $lecture=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin;lectureSeule=$true}
        $lecture.lectureSeule | Should -BeTrue
        $l=Ouvrir-Onglet $lecture
        $l.lectureSeule | Should -BeTrue
        $r=Plan-Onglet "SELECT * FROM clients WHERE ville = 'Lyon'; INSERT INTO clients(nom) VALUES ('x'); DROP TABLE commandes; ATTACH 'x.sqlite' AS x" $l $lecture
        @($r.instructions).Count | Should -Be 4
        Details $r.instructions[0] | Should -Match '^SEARCH (TABLE )?clients USING INDEX ix_clients_ville'
        $r.instructions[1].PSObject.Properties['erreur'] | Should -BeNullOrEmpty
        $r.instructions[2].PSObject.Properties['erreur'] | Should -BeNullOrEmpty
        $r.instructions[3].erreur | Should -Be 'not authorized'
        Valeur 'SELECT count(*) FROM clients' $l $lecture | Should -Be 3
        Valeur "SELECT count(*) FROM sqlite_master WHERE name = 'commandes'" $l $lecture | Should -Be 1
        # La lecture seule reste imposée à l'exécution.
        $e=Executer-Onglet "INSERT INTO clients(nom) VALUES ('x')" $l $lecture
        $e.messages[0].erreur | Should -Match 'readonly'
    }

    It 'utilise la connexion de l''onglet : transaction ouverte, tables créées et temporaires visibles, autre onglet isolé' {
        $r=Executer-Onglet 'BEGIN; CREATE TABLE tx(k INTEGER PRIMARY KEY, v); CREATE TEMP TABLE tmp(a, b); CREATE INDEX temp.ix_tmp ON tmp(a)'
        @($r.messages | Where-Object { $_.erreur }).Count | Should -Be 0
        $r.transaction | Should -BeTrue
        $p=Plan-Onglet 'SELECT * FROM tx WHERE k = 1; SELECT * FROM tmp WHERE a = 1; SELECT * FROM tmp WHERE b = 1'
        $p.transaction | Should -BeTrue
        @($p.instructions | Where-Object { $_.erreur }).Count | Should -Be 0
        Details $p.instructions[0] | Should -Match '^SEARCH (TABLE )?tx USING INTEGER PRIMARY KEY'
        Details $p.instructions[1] | Should -Match '^SEARCH (TABLE )?tmp USING INDEX ix_tmp'
        Details $p.instructions[2] | Should -Match '^SCAN (TABLE )?tmp$'
        # Le plan ne termine pas la transaction.
        (Invoke-PsSqliteJson $etat /api/modules/requete/etat @{id=$base.id;onglet=$a.id}).transaction | Should -BeTrue
        $b=Ouvrir-Onglet
        $autre=Plan-Onglet 'SELECT * FROM tx; SELECT * FROM tmp' $b
        $autre.instructions[0].erreur | Should -Be 'no such table: tx'
        $autre.instructions[1].erreur | Should -Be 'no such table: tmp'
        $autre.transaction | Should -BeFalse
        $fin=Executer-Onglet 'ROLLBACK'
        $fin.transaction | Should -BeFalse
        (Plan-Onglet 'SELECT * FROM tx').instructions[0].erreur | Should -Be 'no such table: tx'
    }

    It 'refuse un texte vide, une session ou un onglet absents' {
        foreach ($sql in '','   ') {
            (Invoke-PsSqliteSimulation $etat /api/modules/requete/plan (@{id=$base.id;onglet=$a.id;sql=$sql}|ConvertTo-Json)).StatusCode | Should -Be 400
        }
        (Invoke-PsSqliteSimulation $etat /api/modules/requete/plan (@{id=$base.id;onglet=$a.id;sql=5}|ConvertTo-Json)).StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat /api/modules/requete/plan (@{id=$base.id;onglet='absent';sql='SELECT 1'}|ConvertTo-Json)).StatusCode | Should -Be 404
        (Invoke-PsSqliteSimulation $etat /api/modules/requete/plan (@{id='absent';onglet=$a.id;sql='SELECT 1'}|ConvertTo-Json)).StatusCode | Should -Be 404
        $r=Plan-Onglet '-- seulement un commentaire'
        @($r.instructions).Count | Should -Be 0
    }

    It 'lit les colonnes par leur nom et prévoit la liste à plat d''avant 3.24' {
        $lignes=[Collections.Generic.List[object[]]]::new()
        $lignes.Add([object[]]@(0L,0L,0L,'SCAN TABLE a'))
        $lignes.Add([object[]]@(0L,1L,1L,'SEARCH TABLE b USING AUTOMATIC COVERING INDEX (z=?)'))
        $ancien=[PsSqlite.PlanRequete]::Convertir([string[]]@('selectid','order','from','detail'),$lignes)
        $ancien['format'] | Should -Be 'plat'
        $ancien['lignes'].Count | Should -Be 2
        @($ancien['lignes'][1].Keys) | Should -Be @('selectid','order','from','detail')
        $ancien['lignes'][1]['from'] | Should -Be 1
        $ancien['lignes'][1]['detail'] | Should -BeExactly 'SEARCH TABLE b USING AUTOMATIC COVERING INDEX (z=?)'
        # Ordre et casse des colonnes indifférents.
        $recent=[Collections.Generic.List[object[]]]::new()
        $recent.Add([object[]]@('SCAN a',0L,2L,0L))
        $arbre=[PsSqlite.PlanRequete]::Convertir([string[]]@('DETAIL','notused','ID','Parent'),$recent)
        $arbre['format'] | Should -Be 'arbre'
        @($arbre['lignes'][0].Keys) | Should -Be @('id','parent','detail')
        $arbre['lignes'][0]['id'] | Should -Be 2
        $arbre['lignes'][0]['detail'] | Should -BeExactly 'SCAN a'
        { [PsSqlite.PlanRequete]::Convertir([string[]]@('id','parent'),$recent) } | Should -Throw '*detail*'
    }
}
