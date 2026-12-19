BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function Executer-Onglet([string]$Sql,[hashtable]$Options=@{}) {
        $corps=@{id=$base.id;onglet=$onglet.id;sql=$Sql} + $Options
        Invoke-PsSqliteJson $etat /api/modules/requete/executer $corps
    }
    function Lire-Historique([int]$Nombre=1000) {
        $r=Invoke-PsSqliteSimulation $etat '/api/modules/historique' -Parametres @{n=[string]$Nombre}
        if ($r.StatusCode -ne 200) { throw "historique $($r.StatusCode) $($r.Texte)" }
        return ,(ConvertFrom-Json -InputObject $r.Texte)
    }
}

Describe 'Historique des requêtes de la fenêtre SQL' {
    BeforeEach {
        $fichierHistorique=Join-Path $TestDrive ("historique-"+[guid]::NewGuid().ToString('N')+'.jsonl')
        [PsSqlite.Historique]::Fichier=$fichierHistorique
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $chemin=Join-Path $TestDrive (([guid]::NewGuid().ToString('N'))+'.sqlite')
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $onglet=Invoke-PsSqliteJson $etat /api/modules/requete/ouvrir @{id=$base.id}
    }
    AfterEach {
        [PsSqlite.Historique]::Fichier=$null
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'note chaque exécution, la plus récente en tête, avec base, durée, lignes et erreur' {
        $null=Executer-Onglet 'CREATE TABLE t(x)'
        $null=Executer-Onglet "INSERT INTO t VALUES ('été'),(2); SELECT * FROM t; SELECT 1"
        $null=Executer-Onglet 'SELEC 1'
        $h=Lire-Historique
        $h.actif | Should -BeTrue
        $h.fichier | Should -Be $fichierHistorique
        @($h.entrees).Count | Should -Be 3
        $h.entrees[0].sql | Should -BeExactly 'SELEC 1'
        $h.entrees[0].erreur | Should -Match 'syntax error'
        $h.entrees[1].sql | Should -BeExactly "INSERT INTO t VALUES ('été'),(2); SELECT * FROM t; SELECT 1"
        $h.entrees[1].lignes | Should -Be 3
        $h.entrees[1].base | Should -Be $base.chemin
        $h.entrees[1].PSObject.Properties['erreur'] | Should -BeNullOrEmpty
        $h.entrees[2].sql | Should -BeExactly 'CREATE TABLE t(x)'
        ([DateTimeOffset]$h.entrees[1].date) | Should -BeGreaterThan ([DateTimeOffset]::Now.AddMinutes(-5))
        @(Get-Content -LiteralPath $fichierHistorique -Encoding UTF8).Count | Should -Be 3
    }

    It 'note la seule instruction exécutée sous le curseur ou dans la sélection' {
        $texte="SELECT 1;`nSELECT 'deux'"
        $null=Executer-Onglet $texte @{debut=$texte.Length-2;courante=$true}
        $null=Executer-Onglet $texte @{debut=0;fin=8}
        $h=Lire-Historique
        $h.entrees[0].sql | Should -BeExactly 'SELECT 1'
        $h.entrees[1].sql | Should -BeExactly "SELECT 'deux'"
    }

    It 'limite le nombre lu, tronque un texte géant, vide et se désactive' {
        $null=Executer-Onglet ("SELECT '" + ('x' * 100010) + "'")
        foreach ($i in 1..3) { $null=Executer-Onglet "SELECT $i" }
        @((Lire-Historique 2).entrees).Count | Should -Be 2
        $geant=(Lire-Historique).entrees[3]
        $geant.tronque | Should -BeTrue
        $geant.sql.Length | Should -Be 100000
        (Invoke-PsSqliteSimulation $etat '/api/modules/historique' -Parametres @{n='0'}).StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat '/api/modules/historique' -Parametres @{n='abc'}).StatusCode | Should -Be 400
        $null=Invoke-PsSqliteJson $etat /api/modules/historique/vider @{}
        @((Lire-Historique).entrees).Count | Should -Be 0
        Test-Path -LiteralPath $fichierHistorique | Should -BeFalse
        [PsSqlite.Historique]::Fichier=$null
        $null=Executer-Onglet 'SELECT 1'
        (Lire-Historique).actif | Should -BeFalse
        Test-Path -LiteralPath $fichierHistorique | Should -BeFalse
    }

    It 'compacte le fichier au-delà du maximum en gardant les plus récentes' {
        $anciennes=foreach ($i in 1..6100) { '{"date":"2026-01-01T00:00:00+01:00","base":"x","sql":"SELECT ' + $i + '","dureeMs":0,"lignes":1}' }
        [IO.File]::WriteAllLines($fichierHistorique,[string[]]$anciennes,[Text.UTF8Encoding]::new($false))
        # Une ligne interrompue est ignorée à la lecture.
        [IO.File]::AppendAllText($fichierHistorique,'{"date":"2026',[Text.UTF8Encoding]::new($false))
        [IO.File]::AppendAllText($fichierHistorique,"`n",[Text.UTF8Encoding]::new($false))
        foreach ($i in 1..50) { $null=Executer-Onglet "SELECT 'n$i'" }
        $lignes=@(Get-Content -LiteralPath $fichierHistorique -Encoding UTF8)
        $lignes.Count | Should -Be ([PsSqlite.Historique]::Maximum)
        $lignes[-1] | Should -Match "SELECT 'n50'"
        $h=Lire-Historique 5000
        @($h.entrees).Count | Should -Be 5000
        $h.entrees[0].sql | Should -BeExactly "SELECT 'n50'"
    }
}
