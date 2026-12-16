BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $portJ2 = if ($env:PSSQLITE_PORT_TEST -in 8785..8789) { [int]$env:PSSQLITE_PORT_TEST } else { 8785 }
    $generateur = "$racine\essais\jointures\Creer-BaseEssaiJointures.ps1"

    function Get-RequeteJointures($Session,[string]$Scenario) {
        $scenarioJson = Join-Path $TestDrive ($Scenario+'.json')
        [IO.File]::WriteAllText($scenarioJson,'{"scenario":"'+$Scenario+'","schema":'+$Session.Schema()+'}')
        $resultatJson = Join-Path $TestDrive ($Scenario+'-resultat.json')
        $arguments = '"{0}" "{1}" "{2}"' -f "$PSScriptRoot\jointures-modele.cjs",$scenarioJson,$resultatJson
        $node = Start-Process -FilePath 'node.exe' -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        if ($node.ExitCode -ne 0) { throw "Échec du scénario JavaScript $Scenario." }
        ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($resultatJson))
    }
}

Describe 'Concepteur de jointures et SQLite système' {
    BeforeAll { $ventes = [PsSqlite.Session]::new($baseEssai,$true,$false) }
    AfterAll { if ($ventes) { $ventes.Dispose() } }

    It "produit par le générateur réel le même résultat qu’un SQL manuel sur trois tables avec LEFT" {
        $q = Get-RequeteJointures $ventes ventes
        $sql = @"
SELECT c.nom AS "N""om", co.id, l.numero_ligne
FROM clients c
LEFT JOIN commandes co ON c.id=co.client_id
INNER JOIN lignes_commande l ON co.id=l.commande_id
WHERE c.ville=?
ORDER BY co.id, l.numero_ligne;
"@
        $genere = $ventes.Executer($q.sql,$null,$q.valeurs,10000) | ConvertFrom-Json
        $manuel = $ventes.Executer($sql,$null,@('Orléans'),10000) | ConvertFrom-Json
        $genere.jeux[0].nombre | Should -Be 2472
        $genere.jeux[0].plafondAtteint | Should -BeFalse
        (ConvertTo-Json -InputObject $genere.jeux -Depth 8 -Compress) |
            Should -BeExactly (ConvertTo-Json -InputObject $manuel.jeux -Depth 8 -Compress)
    }

    It "génère et exécute les agrégats, le GROUP BY et le filtre HAVING paramétré" {
        $q = Get-RequeteJointures $ventes agregats
        $jeu = ($ventes.ApercuJointures($q.sql,$q.valeurs,1000) | ConvertFrom-Json).jeux[0]
        $jeu.nombre | Should -Be 2
        ($jeu.colonnes -join ',') | Should -Be 'statut,COUNT,SUM,AVG,MIN,MAX'
        $jeu.lignes[0][0] | Should -BeExactly 'livree'
        $jeu.lignes[0][1] | Should -BeGreaterThan 1
    }

    It "exécute une auto-jointure avec deux alias et conserve les lignes sans enfant" {
        $q = Get-RequeteJointures $ventes auto
        $jeu = ($ventes.ApercuJointures($q.sql,$q.valeurs,1000) | ConvertFrom-Json).jeux[0]
        $jeu.nombre | Should -Be 3
        $jeu.lignes[0][1] | Should -BeNullOrEmpty
    }

    It "suggère les noms et groupe par contrainte les deux colonnes d’une clé étrangère implicite" {
        $chemin = Join-Path $TestDrive 'propositions.sqlite'
        & $generateur -Chemin $chemin
        $s = [PsSqlite.Session]::new($chemin,$true,$false)
        try {
            $q = Get-RequeteJointures $s propositions
            $q.sql | Should -Match 'LEFT JOIN'
            ($s.ApercuJointures($q.sql,$null,1000) | ConvertFrom-Json).jeux[0].nombre | Should -Be 0
        } finally { $s.Dispose() }
    }

    It "sonde séparément RIGHT et FULL et vérifie leurs lignes sur winsqlite3.dll" {
        $cap = [PsSqlite.Connexion]::CapacitesJointures() | ConvertFrom-Json
        $cap.sqlite | Should -Match '^\d+\.\d+\.\d+'
        Write-Host "SQLite système $($cap.sqlite) | RIGHT $($cap.right) | FULL $($cap.full)"
        foreach ($type in 'RIGHT','FULL') {
            $sql = "WITH g(i) AS (VALUES(1),(2)), d(i) AS (VALUES(2),(3)) SELECT g.i,d.i FROM g $type JOIN d ON g.i=d.i ORDER BY coalesce(g.i,d.i)"
            if (![bool]$cap.($type.ToLowerInvariant())) {
                { $ventes.ApercuJointures($sql,$null,1000) } | Should -Throw
                continue
            }
            $jeu = ($ventes.ApercuJointures($sql,$null,1000) | ConvertFrom-Json).jeux[0]
            $attendu = if ($type -eq 'RIGHT') { 2 } else { 3 }
            $jeu.nombre | Should -Be $attendu
            $jeu.lignes[-1][0] | Should -BeNullOrEmpty
            $jeu.lignes[-1][1] | Should -Be 3
            if ($type -eq 'FULL') { $jeu.lignes[0][0] | Should -Be 1 }
        }
    }

    It "mesure les mille premières lignes d’une jointure indexée sur trois tables de 100 000 lignes" {
        $chemin = Join-Path $TestDrive 'volume-j2.sqlite'
        & $generateur -Chemin $chemin -Volume
        $s = [PsSqlite.Session]::new($chemin,$true,$false)
        try {
            $q = Get-RequeteJointures $s volume
            $plan = ($s.Executer('EXPLAIN QUERY PLAN '+$q.sql,$null,$null,1000) | ConvertFrom-Json).jeux[0]
            ($plan.lignes | ForEach-Object { $_[3] }) -join ' ' | Should -Match 'USING.*INDEX|USING INTEGER PRIMARY KEY'
            $chrono = [Diagnostics.Stopwatch]::StartNew()
            $json = $s.Executer($q.sql,$null,$null,1000)
            $chrono.Stop()
            $jeu = ($json | ConvertFrom-Json).jeux[0]
            Write-Host "J2 | SELECT des mille premières lignes, SQLite et sérialisation | $($chrono.Elapsed.TotalMilliseconds.ToString('0.00')) ms"
            $jeu.nombre | Should -Be 1000
            $jeu.plafondAtteint | Should -BeTrue
            $chrono.Elapsed.TotalSeconds | Should -BeLessThan 2
        } finally { $s.Dispose() }
    }

    It "expose les capacités et la position d’une erreur dans le gestionnaire authentifié" {
        $etat = New-PsSqliteEtat $portJ2 $false $racine $fichiers
        $etat.Sessions[$ventes.Id] = $ventes
        try {
            (Invoke-PsSqliteSimulation $etat /api/modules/jointures/capacites -Anonyme).StatusCode | Should -Be 401
            $cap = Invoke-PsSqliteJson $etat /api/modules/jointures/capacites
            $cap.sqlite | Should -Be (($etat.Capacites | ConvertFrom-Json).sqlite)
            $fichiers['/'].Texte | Should -Match '(?s)/textes/jointures\.js.*?/modules/jointures\.css.*?/modules/jointures\.js'
            $demande = @{id=$ventes.Id;sql="SELECT 'É', FROM clients";valeurs=@();plafond=20} | ConvertTo-Json -Compress
            $r = Invoke-PsSqliteSimulation $etat /api/modules/jointures/apercu $demande
            $r.StatusCode | Should -Be 400
            $erreur = $r.Texte | ConvertFrom-Json
            if (($etat.Capacites | ConvertFrom-Json).positionErreur) { $erreur.position | Should -Be 13 }
        } finally {
            $ignore = $null
            $null = $etat.Sessions.TryRemove($ventes.Id,[ref]$ignore)
            $etat.Arret.Dispose()
        }
    }
}
