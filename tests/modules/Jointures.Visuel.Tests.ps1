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
    foreach ($route in '/vendor/preact.umd.js','/editeur-sql.js','/textes/jointures.js','/modules/jointures.js','/modules/jointures.css',
        '/textes/requete.js','/modules/requete.js','/textes.js','/registre.js','/textes/import-csv.js','/modules/import-csv.js') {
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

    It 'diffuse plus de 1 000 lignes avec leurs paramètres, un total exact et un plafond facultatif' {
        $sql='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<?) SELECT i FROM n;'
        $route='/api/modules/jointures/apercu'
        $demande=@{id=$sessionJ4.Id;jeton=[guid]::NewGuid().ToString();flux=$true;sql=$sql;valeurs=@(2503)}
        $r=Invoke-PsSqliteSimulation $etatJ4 $route ($demande | ConvertTo-Json)
        $r.ContentType | Should -Match 'ndjson'
        $lots=@($r.Texte.Trim().Split([char]10) | ForEach-Object { ConvertFrom-Json $_ })
        $lots.Count | Should -BeGreaterThan 5
        $lots[0].lignes.Count | Should -BeLessOrEqual 512
        $lots[-2].lignes[-1][0] | Should -Be 2503
        ($lots[0..($lots.Count-2)] | ForEach-Object { $_.lignes.Count } | Measure-Object -Sum).Sum | Should -Be 2503
        $lots[-1].jeux[0].nombre | Should -Be 2503
        $lots[-1].jeux[0].plafondAtteint | Should -BeFalse
        $demande.plafond=51
        $r=Invoke-PsSqliteSimulation $etatJ4 $route ($demande | ConvertTo-Json)
        $fin=$r.Texte.Trim().Split([char]10)[-1] | ConvertFrom-Json
        $fin.jeux[0].nombre | Should -Be 51
        $fin.jeux[0].plafondAtteint | Should -BeTrue
    }

    It 'conserve les restrictions de lecture et les positions dans le flux' {
        $route='/api/modules/jointures/apercu'
        $demande=@{id=$sessionJ4.Id;jeton=[guid]::NewGuid().ToString();flux=$true}
        foreach ($sql in 'DELETE FROM clients RETURNING id','SELECT 1; SELECT 2','SELECT :nom') {
            $demande.sql=$sql
            $r=Invoke-PsSqliteSimulation $etatJ4 $route ($demande | ConvertTo-Json)
            $fin=$r.Texte.Trim() | ConvertFrom-Json
            $fin.jeux.Count | Should -Be 0
            $fin.messages[0].erreur | Should -Not -BeNullOrEmpty
        }
        $demande.sql="SELECT 'été', FROM clients"
        $r=Invoke-PsSqliteSimulation $etatJ4 $route ($demande | ConvertTo-Json)
        $fin=$r.Texte.Trim() | ConvertFrom-Json
        if ($fin.messages[0].position -ge 0) { $fin.messages[0].position | Should -Be $demande.sql.IndexOf('FROM') }
        ($sessionJ4.Executer('SELECT count(*) FROM clients',$null,$null,1) | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 4
    }

    It 'arrête uniquement la diffusion désignée et libère la session' {
        $route='/api/modules/jointures/apercu'
        $jeton=[guid]::NewGuid().ToString()
        $sql='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n) SELECT i FROM n'
        $ctx=New-PsSqliteSimulation $etatJ4 $route (@{id=$sessionJ4.Id;jeton=$jeton;flux=$true;sql=$sql} | ConvertTo-Json)
        $ps=[PowerShell]::Create()
        try {
            $null=$ps.AddScript($requete).AddArgument($ctx).AddArgument($etatJ4)
            $travail=$ps.BeginInvoke()
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            while (!$ctx.Response.OutputStream.Length -and !$travail.IsCompleted -and $chrono.Elapsed.TotalSeconds -lt 6) {
                Start-Sleep -Milliseconds 10
            }
            $ctx.Response.OutputStream.Length | Should -BeGreaterThan 0
            $demande=@{id=$sessionJ4.Id;jeton=[guid]::NewGuid().ToString();arreter=$true}
            (Invoke-PsSqliteJson $etatJ4 $route $demande).interrompu | Should -BeFalse
            $demande.jeton=$jeton
            (Invoke-PsSqliteJson $etatJ4 $route $demande).interrompu | Should -BeTrue
            $travail.AsyncWaitHandle.WaitOne(5000) | Should -BeTrue
            $null=$ps.EndInvoke($travail)
            $fin=[Text.Encoding]::UTF8.GetString($ctx.Response.OutputStream.ToArray()).Trim().Split([char]10)[-1] | ConvertFrom-Json
            $fin.messages[0].code | Should -Be 9
            (Invoke-PsSqliteJson $etatJ4 $route $demande).interrompu | Should -BeFalse
            $sessionJ4.Executer('SELECT 42',$null,$null,1) | Should -Match '42'
        } finally {
            $null=$sessionJ4.ArreterApercuJointures([guid]$jeton)
            $ps.Dispose()
        }
    }
}
