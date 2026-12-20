BeforeAll {
    . "$PSScriptRoot\Contexte.ps1"
    . "$PSScriptRoot\..\outils\Hote-J0.ps1"
    Add-Type -AssemblyName System.Net.Http
    $portCycle = [int]$env:PSSQLITE_PORT_TEST
    if ($portCycle -notin 8781..8788) { $portCycle=8783 }

    function Send-Cycle($Client,$Route,$Objet=@{},$Statut=200) {
        $json=ConvertTo-Json -InputObject $Objet -Compress
        $corps=[Net.Http.StringContent]::new($json,[Text.Encoding]::UTF8,'application/json')
        try {
            $r=$Client.PostAsync("api/$Route",$corps).GetAwaiter().GetResult()
            try {
                $texte=$r.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                [int]$r.StatusCode | Should -Be $Statut -Because $texte
                return ($texte | ConvertFrom-Json)
            } finally { $r.Dispose() }
        } finally { $corps.Dispose() }
    }
}

Describe "Décision d’arrêt du serveur" {
    BeforeEach {
        $etat=New-PsSqliteEtat $portCycle $false $racine $fichiers
        $s=[PsSqlite.Session]::new((Join-Path $TestDrive "$([guid]::NewGuid()).sqlite"),$false,$true)
        $etat.Sessions[$s.Id]=$s
    }
    AfterEach {
        $s.Dispose()
        $etat.Arret.Dispose()
    }

    It 'protège <Route> par les contrôles communs' -TestCases @(
        @{Route='/api/arret'}, @{Route='/api/presence'}
    ) {
        param($Route)
        (Invoke-PsSqliteSimulation $etat $Route '{}' -Anonyme).StatusCode | Should -Be 401
        (Invoke-PsSqliteSimulation $etat $Route '{}' -Autorite "tiers.invalid:$portCycle").StatusCode | Should -Be 403
        (Invoke-PsSqliteSimulation $etat $Route '{}' -Origine 'https://tiers.invalid').StatusCode | Should -Be 403
        (Invoke-PsSqliteSimulation $etat $Route '{}' -Type 'text/plain').StatusCode | Should -Be 415
        (Invoke-PsSqliteSimulation $etat $Route).StatusCode | Should -Be 404
        $etat.Arret.IsCancellationRequested | Should -BeFalse
    }

    It 'protège la base même si une erreur suit BEGIN et bloque le travail après accord' {
        { $s.Executer('BEGIN; SELECT * FROM absente',$null,$null,1) } | Should -Throw
        $r=Invoke-PsSqliteSimulation $etat /api/arret '{}'
        $r.StatusCode | Should -Be 409
        $r.Texte | Should -Match 'transaction'
        $etat.Arret.IsCancellationRequested | Should -BeFalse
        $null=$s.Executer('ROLLBACK',$null,$null,1)
        $etat.Cycle.Entrer() | Should -BeTrue
        try { (Invoke-PsSqliteSimulation $etat /api/arret '{}').StatusCode | Should -Be 409 }
        finally { $etat.Cycle.Sortir() }
        (Invoke-PsSqliteSimulation $etat /api/arret '{}').StatusCode | Should -Be 200
        $etat.Arret.IsCancellationRequested | Should -BeTrue
        $etat.Cycle.Entrer() | Should -BeFalse
        (Invoke-PsSqliteSimulation $etat /api/executer '{}').StatusCode | Should -Be 503
    }

    It 'respecte la désactivation, la présence, les transactions enfants et les travaux en file' {
        $ArretInactivite | Should -Be 30
        $onglet=$s.OuvrirRequete()
        $null=$onglet.Executer('BEGIN',$null,$null,1)
        Start-Sleep -Milliseconds 1100
        $etat.Cycle.DemanderArret($etat.Sessions,0) | Should -Match 'Délai'
        $etat.Cycle.DemanderArret($etat.Sessions,1) | Should -Match 'transaction'
        (Invoke-PsSqliteSimulation $etat /api/arret '{}').StatusCode | Should -Be 409
        $null=$onglet.Executer('ROLLBACK',$null,$null,1)
        $execution=$onglet.Lancer($longue,$null,$null,1)
        $suite=$onglet.Lancer('SELECT 2',$null,$null,1)
        $etat.Cycle.DemanderArret($etat.Sessions,1) | Should -Match 'exécution'
        $execution.IsCompleted | Should -BeFalse
        $chrono=[Diagnostics.Stopwatch]::StartNew()
        do {
            $accepte=$onglet.Interrompre()
            if ($accepte -or $execution.IsCompleted) { break }
            Start-Sleep -Milliseconds 10
        } while ($chrono.ElapsedMilliseconds -lt 4000)
        $accepte | Should -BeTrue
        { $execution.GetAwaiter().GetResult() } | Should -Throw
        $execution.Exception.GetBaseException().Code | Should -Be 9
        ($suite.GetAwaiter().GetResult() | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 2
        (Invoke-PsSqliteSimulation $etat /api/presence '{}').StatusCode | Should -Be 200
        $etat.Cycle.DemanderArret($etat.Sessions,1) | Should -Match 'Délai'
    }

    It 'attend un import asynchrone bloqué sur une autre connexion' {
        $verrou=$s.OuvrirRequete()
        $null=$verrou.Executer('BEGIN IMMEDIATE',$null,$null,1)
        $csv=Join-Path $TestDrive 'donnees.csv'
        [IO.File]::WriteAllText($csv,"numero;nom`n1;Léa`n")
        $import=$s.DemarrerImportCsv($csv,$null,@{table='ventes'},$TestDrive)
        Start-Sleep -Milliseconds 1100
        $etat.Cycle.DemanderArret($etat.Sessions,1) | Should -Match 'import'
        $null=$verrou.Executer('ROLLBACK',$null,$null,1)
        $null=$s.Executer('SELECT * FROM ventes',$null,$null,1)
        $import.Bilan().etat | Should -Be 'termine'
        $etat.Cycle.DemanderArret($etat.Sessions,1) | Should -BeNullOrEmpty
    }
}

Describe 'Cycle de vie sur HTTP local' {
    BeforeEach {
        if (![Net.HttpListener]::IsSupported) {
            Set-ItResult -Skipped -Because 'HttpListener indisponible sur cet hôte'
        }
    }

    It 'répond avant de tronquer le WAL, termine le script et rend le port' {
        $serveur=$temoin=$null
        $gestion=[Net.Http.HttpClientHandler]::new()
        $gestion.UseProxy=$false
        $http=[Net.Http.HttpClient]::new($gestion)
        $http.BaseAddress=[uri]"http://localhost:$portCycle/"
        $http.Timeout=[TimeSpan]::FromSeconds(10)
        try {
            $serveur=Start-PsSqliteEssai -Port $portCycle -Script $dist -Base '' -DossierTemporaire $TestDrive
            $null=Send-Cycle $http arret @{} 401
            $null=$http.GetStringAsync($serveur.Lien).GetAwaiter().GetResult()
            $http.DefaultRequestHeaders.Add('Origin','https://tiers.invalid')
            $null=Send-Cycle $http arret @{} 403
            $null=$http.DefaultRequestHeaders.Remove('Origin')
            $chemin=Join-Path $TestDrive 'controle.sqlite'
            $base=Send-Cycle $http creer @{chemin=$chemin}
            $null=Send-Cycle $http executer @{id=$base.id;sql='PRAGMA journal_mode=WAL; CREATE TABLE t(x)'}
            # Une seconde connexion empêche le nettoyage implicite du dernier close.
            $temoin=[PsSqlite.Session]::new($chemin,$true,$false)
            $q=Send-Cycle $http modules/requete/ouvrir @{id=$base.id}
            $lot=@{id=$base.id;onglet=$q.id;sql='BEGIN; INSERT INTO t VALUES (7)'}
            (Send-Cycle $http modules/requete/executer $lot).transaction | Should -BeTrue
            (Send-Cycle $http arret @{} 409).erreur | Should -Match 'transaction'
            $lot.sql='COMMIT'
            (Send-Cycle $http modules/requete/executer $lot).transaction | Should -BeFalse
            (Get-Item -LiteralPath "$chemin-wal").Length | Should -BeGreaterThan 0
            $null=Send-Cycle $http arret
            $serveur.Fin.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
            $serveur.PS.InvocationStateInfo.State.ToString() | Should -Be 'Completed'
            (Get-Item -LiteralPath "$chemin-wal").Length | Should -Be 0
            ($temoin.Executer('SELECT x FROM t',$null,$null,1) | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 7
        } finally {
            $http.Dispose()
            if ($temoin) { $temoin.Dispose() }
            Stop-PsSqliteEssai $serveur
        }
    }

    It 'choisit le port suivant après un véritable conflit et respecte un port explicite' {
        $premier=[Net.HttpListener]::new()
        $second=$null
        try {
            $premier.Prefixes.Add("http://localhost:$portCycle/")
            $premier.Start()
            { & $dist -Port $portCycle -NoBrowser } | Should -Throw '*Écoute impossible*Vérifiez*sans -Port*autre port*'
            $voisin=$portCycle+1
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            do {
                $sonde=[Net.HttpListener]::new()
                try {
                    $sonde.Prefixes.Add("http://localhost:$voisin/")
                    $sonde.Start()
                    break
                } catch {
                    $cause=$_.Exception.GetBaseException()
                    if ($cause -isnot [Net.HttpListenerException] -or
                        $cause.NativeErrorCode -notin 32,183,10048) { throw }
                    if ($chrono.ElapsedMilliseconds -ge 4000) {
                        throw "Précondition non satisfaite, port voisin $voisin occupé."
                    }
                } finally { $sonde.Close() }
                Start-Sleep -Milliseconds 50
            } while ($true)
            $essai=@{Port=$portCycle}
            $second=Open-PsSqliteEcoute $essai $false
            $essai.Port | Should -Be ($portCycle+1)
            $second.IsListening | Should -BeTrue
            $premier.IsListening | Should -BeTrue
        } finally {
            if ($second) { $second.Close() }
            $premier.Close()
        }
    }

    It "s’arrête automatiquement après la dernière présence et conserve une transaction ouverte" {
        $ps=[PowerShell]::Create()
        $gestion=[Net.Http.HttpClientHandler]::new()
        $gestion.UseProxy=$false
        $http=[Net.Http.HttpClient]::new($gestion)
        $http.BaseAddress=[uri]"http://localhost:$portCycle/"
        $http.Timeout=[TimeSpan]::FromSeconds(10)
        $fin=$null
        try {
            # Le délai en secondes reste interne à la fonction du serveur.
            $null=$ps.AddScript($contenu+' -InactiviteSecondes 2').AddParameter('NoBrowser').AddParameter('Port',$portCycle)
            $fin=$ps.BeginInvoke()
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            $lien=$null
            do {
                foreach ($m in $ps.Streams.Information.ReadAll()) {
                    if ($m.ToString() -match "http://localhost:$portCycle/\?jeton=[0-9A-F]{64}") { $lien=$Matches[0] }
                }
                Start-Sleep -Milliseconds 20
            } until ($lien -or $fin.IsCompleted -or $chrono.Elapsed.TotalSeconds -gt 15)
            [bool]$lien | Should -BeTrue
            $null=$http.GetStringAsync($lien).GetAwaiter().GetResult()
            $base=Send-Cycle $http creer @{chemin=(Join-Path $TestDrive 'inactivite.sqlite')}
            $null=Send-Cycle $http executer @{id=$base.id;sql='BEGIN'}
            $fin.AsyncWaitHandle.WaitOne(2300) | Should -BeFalse
            $null=Send-Cycle $http presence
            $null=Send-Cycle $http executer @{id=$base.id;sql='ROLLBACK'}
            $sql=ConvertTo-Json @{id=$base.id;sql=$longue}
            $message=[Net.Http.StringContent]::new($sql,[Text.Encoding]::UTF8,'application/json')
            try {
                $execution=$http.PostAsync('api/executer',$message)
                $fin.AsyncWaitHandle.WaitOne(2300) | Should -BeFalse
                $execution.IsCompleted | Should -BeFalse
                $null=Send-Cycle $http presence
                (Send-Cycle $http interrompre @{id=$base.id}).interrompu | Should -BeTrue
                $reponse=$execution.GetAwaiter().GetResult()
                try { ($reponse.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json).code | Should -Be 9 }
                finally { $reponse.Dispose() }
            } finally { $message.Dispose() }
            $fin.AsyncWaitHandle.WaitOne(800) | Should -BeFalse
            $fin.AsyncWaitHandle.WaitOne(4000) | Should -BeTrue
            $null=$ps.EndInvoke($fin)
            ($ps.Streams.Information -join ' ') | Should -Match 'Arrêt automatique.*PS-SQLITE est arrêté'
        } finally {
            if ($fin -and !$fin.IsCompleted) { $ps.Stop() }
            $ps.Dispose()
            $http.Dispose()
        }
    }

    It "rétablit la page de codes 850 après l’échec du lancement avec -File" {
        $essai=Join-Path $TestDrive 'console.ps1'
        # Le processus intermédiaire hérite des flux redirigés du test.
        $sourceEssai=@'
param($Script,$Port)
$initial=[Console]::OutputEncoding
try {
    [Console]::OutputEncoding=[Text.Encoding]::GetEncoding(850)
    $exe=(Get-Process -Id $PID).Path
    # Décoder ici en 850. Le lanceur de Pester lit son propre flux en UTF-8.
    $capture=& $exe -NoProfile -File $Script -Port $Port -NoBrowser -MesurerDemarrage 2>&1
    $code=$LASTEXITCODE
    # Une nouvelle console .NET relit la page active sans utiliser le cache du parent.
    $apres=& powershell.exe -NoProfile -Command '[Console]::OutputEncoding.CodePage'
} finally { [Console]::OutputEncoding=$initial }
foreach ($ligne in $capture) { [Console]::WriteLine($ligne.ToString()) }
"Sortie $code, encodage $apres"
'@
        [IO.File]::WriteAllText($essai,$sourceEssai,[Text.UTF8Encoding]::new($true))
        $ecoute=[Net.HttpListener]::new()
        $ancien=$ErrorActionPreference
        $initial=[Console]::OutputEncoding
        try {
            $ecoute.Prefixes.Add("http://localhost:$portCycle/")
            $ecoute.Start()
            [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
            $ErrorActionPreference='Continue'
            $exe=(Get-Process -Id $PID).Path
            $sortie=& $exe -NoProfile -File $essai $dist $portCycle 2>&1
        } finally {
            $ErrorActionPreference=$ancien
            [Console]::OutputEncoding=$initial
            $ecoute.Close()
        }
        ($sortie -join ' ') | Should -Match 'Capacités et routes'
        ($sortie -join ' ') | Should -Match 'Écoute impossible.*Vérifiez.*déjà utilisé'
        ($sortie -join ' ') | Should -Match 'Sortie 1, encodage 850'
    }

    # Avec -DeuxHotes, chaque exécutable est lancé depuis 5.1, 7 et cmd.exe.
    It 'conserve les accents avec <Exe> -File (via cmd.exe = <Cmd>)' -TestCases @(
        @{Exe='powershell.exe'; Cmd=$false}, @{Exe='pwsh.exe'; Cmd=$false},
        @{Exe='powershell.exe'; Cmd=$true},  @{Exe='pwsh.exe'; Cmd=$true}
    ) {
        param($Exe,$Cmd)
        $commande=Get-Command $Exe -ErrorAction SilentlyContinue
        $chemin=if ($commande) { $commande.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
        $arguments=@('-NoProfile','-NonInteractive','-File',$dist,'-NoBrowser','-Port',$portCycle,'-MesurerDemarrage')
        $ecoute=[Net.HttpListener]::new()
        $ancien=$ErrorActionPreference
        $encodage=[Console]::OutputEncoding
        try {
            $ecoute.Prefixes.Add("http://localhost:$portCycle/")
            $ecoute.Start()
            # Le processus parent décode les sorties redirigées en UTF-8.
            [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
            $ErrorActionPreference='Continue'
            $sortie=if ($Cmd) {
                & $env:ComSpec /d /c $chemin @arguments 2>&1
            } else {
                & $chemin @arguments 2>&1
            }
            $code=$LASTEXITCODE
        } finally {
            $ErrorActionPreference=$ancien
            [Console]::OutputEncoding=$encodage
            $ecoute.Close()
        }
        $code | Should -Not -Be 0
        ($sortie -join ' ') | Should -Match "Capacités et routes.*Écoute impossible sur http://localhost:$portCycle/ Vérifiez.*sans -Port.*autre port"

        # Lire la sortie au fil de l'eau sans écrire le lien secret dans un journal.
        $ps=[PowerShell]::Create()
        $lignes=[Collections.Concurrent.ConcurrentQueue[string]]::new()
        $gestion=[Net.Http.HttpClientHandler]::new()
        $gestion.UseProxy=$false
        $http=[Net.Http.HttpClient]::new($gestion)
        $http.BaseAddress=[uri]"http://localhost:$portCycle/"
        $http.Timeout=[TimeSpan]::FromSeconds(10)
        $fin=$null
        try {
            [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
            $null=$ps.AddScript({
                param($Exe,$Arguments,$Cmd,$Lignes)
                if ($Cmd) {
                    & $env:ComSpec /d /c $Exe @Arguments | ForEach-Object { $Lignes.Enqueue($_) }
                } else {
                    & $Exe @Arguments | ForEach-Object { $Lignes.Enqueue($_) }
                }
                $LASTEXITCODE
            }.ToString()).AddArgument($chemin).AddArgument($arguments+@('-ArretInactivite',1)).AddArgument($Cmd).AddArgument($lignes)
            $fin=$ps.BeginInvoke()
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            $lien=$null
            do {
                $ligne=$null
                while ($lignes.TryDequeue([ref]$ligne)) {
                    if ($ligne -match "Ctrl\+C pour arrêter \| (http://localhost:$portCycle/\?jeton=[0-9A-F]{64})") {
                        $lien=$Matches[1]
                    }
                }
                Start-Sleep -Milliseconds 25
            } until ($lien -or $fin.IsCompleted -or $chrono.Elapsed.TotalSeconds -gt 20)
            [bool]$lien | Should -BeTrue
            $null=$http.GetStringAsync($lien).GetAwaiter().GetResult()
            $null=Send-Cycle $http arret
            $fin.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
            $ps.EndInvoke($fin)[0] | Should -Be 0
            $lignes.ToArray() | Should -Contain 'PS-SQLITE est arrêté.'
        } finally {
            if ($fin -and !$fin.IsCompleted) { $ps.Stop() }
            $ps.Dispose()
            $http.Dispose()
            [Console]::OutputEncoding=$encodage
        }
    }
}
