BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $sessionJ4 = [PsSqlite.Session]::new((Join-Path $TestDrive 'liens.sqlite'),$false,$true)
    $null = $sessionJ4.Executer(@"
CREATE TABLE clients(ligne INTEGER NOT NULL, id INTEGER, zone TEXT COLLATE NOCASE);
CREATE TABLE commandes(ligne INTEGER NOT NULL, client_id INTEGER, secteur TEXT);
INSERT INTO clients VALUES(1,1,'EST'),(2,1,'est'),(3,NULL,'nord'),(4,2,'ouest');
INSERT INTO commandes VALUES(10,1,'est'),(11,1,'est'),(12,NULL,'nord'),(13,2,'sud'),(14,3,'sud');
CREATE TABLE volume(cle INTEGER);
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<60000)
INSERT INTO volume SELECT 1 FROM n;
"@,$null,$null,10)
    $etatJ4 = New-PsSqliteEtat 8785 $false $racine $fichiers
    $etatJ4.Sessions[$sessionJ4.Id]=$sessionJ4
    $routeJ4 = '/api/modules/jointures/compter'
    $ressources = @{}
    foreach ($route in '/vendor/preact.umd.js','/textes/jointures.js','/modules/jointures.js','/modules/jointures.css') {
        $ressources[$route]=$fichiers[$route].Texte
    }
    function Invoke-ScenarioJointures([string]$Scenario) {
        $entree=Join-Path $TestDrive "$Scenario.json"
        $sortie=Join-Path $TestDrive "$Scenario.sortie.json"
        $donnees=@{scenario=$Scenario;schemaJson=$sessionJ4.Schema();ressources=$ressources}
        [IO.File]::WriteAllText($entree,($donnees | ConvertTo-Json -Compress -Depth 10))
        $arguments='"{0}" "{1}" "{2}"' -f "$PSScriptRoot\jointures-modele.cjs",$entree,$sortie
        $journal=Join-Path $TestDrive "$Scenario.log"
        $node=Start-Process -FilePath node.exe -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru -RedirectStandardError $journal
        if ($node.ExitCode) { throw [IO.File]::ReadAllText($journal) }
        [IO.File]::ReadAllText($sortie) | ConvertFrom-Json
    }
}

AfterAll {
    $sessionJ4.Dispose()
    $etatJ4.Arret.Dispose()
}

Describe 'Concepteur visuel et lignes isolées' {
    BeforeAll {
        $sqlJ4 = Invoke-ScenarioJointures septTypes
        $capacitesJ4 = [PsSqlite.Connexion]::CapacitesJointures() | ConvertFrom-Json
    }

    It 'compare chaque ligne du type <Type> avec le SQL manuel, clés NULL et doublons compris' -TestCases @(
        @{Type='INNER'; Operation='INNER'; Filtre=''; Nombre=4}
        @{Type='LEFT'; Operation='LEFT'; Filtre=''; Nombre=6}
        @{Type='RIGHT'; Operation='RIGHT'; Filtre=''; Nombre=7}
        @{Type='FULL'; Operation='FULL OUTER'; Filtre=''; Nombre=9}
        @{Type='LEFT_ONLY'; Operation='LEFT'; Filtre='WHERE d.ligne IS NULL'; Nombre=2}
        @{Type='RIGHT_ONLY'; Operation='RIGHT'; Filtre='WHERE g.ligne IS NULL'; Nombre=3}
        @{Type='FULL_ONLY'; Operation='FULL OUTER'; Filtre='WHERE d.ligne IS NULL OR g.ligne IS NULL'; Nombre=5}
    ) {
        param($Type,$Operation,$Filtre,$Nombre)
        $manuel = "SELECT g.ligne AS g,d.ligne AS d FROM clients g $Operation JOIN commandes d ON g.id=d.client_id AND g.zone=d.secteur $Filtre ORDER BY 1,2"
        if (($Operation -eq 'RIGHT' -and !$capacitesJ4.right) -or ($Operation -like 'FULL*' -and !$capacitesJ4.full)) {
            { $sessionJ4.ApercuJointures($manuel,$null,100) } | Should -Throw
            { $sessionJ4.ApercuJointures($sqlJ4.$Type,$null,100) } | Should -Throw
            return
        }
        $attendu = ($sessionJ4.ApercuJointures($manuel,$null,100) | ConvertFrom-Json).jeux[0]
        $obtenu = ($sessionJ4.ApercuJointures($sqlJ4.$Type,$null,100) | ConvertFrom-Json).jeux[0]
        $obtenu.nombre | Should -Be $Nombre
        ($obtenu | ConvertTo-Json -Compress -Depth 6) | Should -BeExactly ($attendu | ConvertTo-Json -Compress -Depth 6)
    }

    It 'compte les paires et les lignes isolées sur la session authentifiée' {
        $demande=@{id=$sessionJ4.Id;jeton=[guid]::NewGuid().ToString();gauche='clients';droite='commandes'
            paires=@(@{gauche='id';droite='client_id'},@{gauche='zone';droite='secteur'})}
        (Invoke-PsSqliteSimulation $etatJ4 $routeJ4 ($demande | ConvertTo-Json) -Anonyme).StatusCode | Should -Be 401
        $bilan=Invoke-PsSqliteJson $etatJ4 $routeJ4 $demande
        $bilan.correspondances | Should -Be 4
        $bilan.gauche | Should -Be 2
        $bilan.droite | Should -Be 3
        $demande.gauche='clients"; DROP TABLE clients; --'
        (Invoke-PsSqliteSimulation $etatJ4 $routeJ4 ($demande | ConvertTo-Json)).StatusCode | Should -Be 400
        ($sessionJ4.Executer('SELECT count(*) FROM clients',$null,$null,10) | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 4
    }

    It 'interrompt uniquement le comptage désigné et rend la session disponible' {
        $jeton=[guid]::NewGuid().ToString()
        $tache=$sessionJ4.LancerComptageJointures($jeton,'volume','volume',@('cle'),@('cle'))
        Start-Sleep -Milliseconds 50
        $sessionJ4.ArreterComptageJointures([guid]::NewGuid().ToString()) | Should -BeFalse
        $arret=Invoke-PsSqliteJson $etatJ4 $routeJ4 @{id=$sessionJ4.Id;jeton=$jeton;arreter=$true}
        $arret.interrompu | Should -BeTrue
        { $tache.GetAwaiter().GetResult() } | Should -Throw '*interrompu*'
        $sessionJ4.ArreterComptageJointures($jeton) | Should -BeFalse
        $sessionJ4.Executer('SELECT 42',$null,$null,1) | Should -Match '42'
    }

    It 'arrête aussi un comptage après cinq secondes sans intervention' {
        $chrono=[Diagnostics.Stopwatch]::StartNew()
        $tache=$sessionJ4.LancerComptageJointures([guid]::NewGuid().ToString(),'volume','volume',@('cle'),@('cle'))
        try {
            [Threading.Tasks.Task]::WaitAny(@($tache),9000) | Should -Be 0
            { $tache.GetAwaiter().GetResult() } | Should -Throw '*cinq secondes*'
            $chrono.Elapsed.TotalSeconds | Should -BeGreaterOrEqual 5
        } finally { if (!$tache.IsCompleted) { $null=$sessionJ4.Interrompre() } }
        $sessionJ4.Executer('SELECT 43',$null,$null,1) | Should -Match '43'
    }

    It 'exerce les sept diagrammes, les traits, les boutons et les séparateurs dans un DOM simulé' {
        (Invoke-ScenarioJointures interface).verifie | Should -BeTrue
    }
}
