BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $generateur = Join-Path $racine 'essais\csv\Creer-Volume.ps1'
    $fichiersCsv = @{}
}

Describe 'Module J1 | Volumes et annulation' {
    It 'importe <Volume> lignes et dix colonnes avec mesure de durée et de mémoire' -TestCases @(
        @{ Volume=100000 }
        @{ Volume=1000000 }
    ) {
        param($Volume)
        $fichier = & $generateur -Lignes $Volume -Sortie (Join-Path $TestDrive "volume-$Volume.csv")
        $fichiersCsv[$Volume] = $fichier
        $base = Join-Path $TestDrive "volume-$Volume.sqlite"
        $session = [PsSqlite.Session]::new($base,$false,$true)
        try {
            $options = @{table='volume';colonneCle=1;datesFrancaises=$true}
            $apercu = $session.ApercuCsv($fichier,$null,$null,$options) | ConvertFrom-Json
            $apercu.lignes.Count | Should -Be 100
            $apercu.entetes.Count | Should -Be 10
            [GC]::Collect()
            $processus = [Diagnostics.Process]::GetCurrentProcess()
            try {
                $initial = $pic = $processus.PrivateMemorySize64
                $picLong = 0L
                $travail = $session.DemarrerImportCsv($fichier,$null,$options,$TestDrive)
                $limite = [Diagnostics.Stopwatch]::StartNew()
                do {
                    $bilan = $travail.Bilan()
                    $processus.Refresh()
                    $memoire = $processus.PrivateMemorySize64
                    $pic = [Math]::Max($pic,$memoire)
                    if ($bilan.lues -gt ($Volume / 2)) { $picLong = [Math]::Max($picLong,$memoire) }
                    if ($bilan.etat -in 'attente','analyse','import') { Start-Sleep -Milliseconds 30 }
                } while ($limite.Elapsed.TotalSeconds -lt 180 -and $bilan.etat -in 'attente','analyse','import')
                $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
                $bilan.inserees | Should -Be $Volume
                $verification = $session.Executer('SELECT count(*), min("code postal"), max(prix), min(date) FROM volume',$null,$null,100) | ConvertFrom-Json
                $verification.jeux[0].lignes[0][0] | Should -Be $Volume
                $verification.jeux[0].lignes[0][1] | Should -BeExactly '01000'
                $verification.jeux[0].lignes[0][2] | Should -Be 12.34
                $verification.jeux[0].lignes[0][3] | Should -BeExactly '2026-12-31'
                $delta = [Math]::Round(($pic - $initial) / 1MB, 1)
                $seconde = [Math]::Round(($picLong - $initial) / 1MB, 1)
                Write-Host "J1 | $Volume lignes | $($bilan.dureeMs) ms | mémoire privée initiale $([Math]::Round($initial / 1MB, 1)) Mio | hausse maximale $delta Mio | seconde moitié $seconde Mio"
                ($pic - $initial) | Should -BeLessThan 96MB
                if ($Volume -eq 100000) { $bilan.dureeMs | Should -BeLessThan 30000 }
            } finally { $processus.Dispose() }
        } finally { $session.Dispose() }
    }

    It 'annule un import actif par sa route et rétablit une table vidée au début' {
        $fichier = $fichiersCsv[1000000]
        if (!$fichier) { $fichier = & $generateur -Lignes 1000000 -Sortie (Join-Path $TestDrive 'annulation.csv') }
        $session = [PsSqlite.Session]::new((Join-Path $TestDrive 'annulation.sqlite'),$false,$true)
        $etat = New-PsSqliteEtat 8780 $false $racine $fichiers
        $etat.RacineTeleversements = $TestDrive
        $etat.Sessions[$session.Id] = $session
        try {
            $null = $session.Executer("CREATE TABLE cible (identifiant INTEGER PRIMARY KEY); INSERT INTO cible VALUES(42);",$null,$null,100)
            $lance = Invoke-PsSqliteJson $etat /api/modules/import-csv/demarrer @{
                id=$session.Id; chemin=$fichier; options=@{table='cible'; mode='Ajouter'; viderAvant=$true}
            }
            $travail = $session.TrouverImportCsv($lance.travail)
            $limite = [Diagnostics.Stopwatch]::StartNew()
            do {
                $bilan = $travail.Bilan()
                if ($bilan.lues -lt 128) { Start-Sleep -Milliseconds 10 }
            } while ($bilan.lues -lt 128 -and $bilan.etat -in 'attente','analyse','import' -and $limite.Elapsed.TotalSeconds -lt 30)
            $bilan.lues | Should -BeGreaterOrEqual 128
            $retour = Invoke-PsSqliteJson $etat /api/modules/import-csv/annuler @{id=$session.Id;travail=$lance.travail}
            $retour.annulation | Should -BeTrue
            $limite.Restart()
            do {
                $bilan = $travail.Bilan()
                if ($bilan.etat -in 'attente','analyse','import') { Start-Sleep -Milliseconds 10 }
            } while ($bilan.etat -in 'attente','analyse','import' -and $limite.Elapsed.TotalSeconds -lt 30)
            $bilan.etat | Should -BeExactly 'annule'
            $bilan.inserees | Should -Be 0
            $reste = $session.Executer('SELECT identifiant FROM cible',$null,$null,100) | ConvertFrom-Json
            $reste.jeux[0].nombre | Should -Be 1
            $reste.jeux[0].lignes[0][0] | Should -Be 42
        } finally { $session.Dispose(); $etat.Arret.Dispose() }
    }
}
