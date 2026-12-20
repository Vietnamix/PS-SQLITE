BeforeAll {
    $portConsole=[int]$env:PSSQLITE_PORT_TEST
    if ($portConsole -notin 8781..8789) { $portConsole=8783 }
    $dist=if ($env:PSSQLITE_SCRIPT_TEST) { $env:PSSQLITE_SCRIPT_TEST }
          else { Join-Path (Split-Path $PSScriptRoot) 'dist\PS-SQLITE.ps1' }
    $utf8=[Text.UTF8Encoding]::new($true)
    # Même point d’entrée que la distribution, avec le délai interne du test d’inactivité.
    $court=Join-Path $TestDrive 'arret-rapide.ps1'
    [IO.File]::WriteAllText($court,[IO.File]::ReadAllText($dist).TrimEnd()+' -InactiviteSecondes 1',$utf8)

    # Une console neuve évite de reprendre l’UTF-8 éventuel du lanceur de Pester.
    # Les deux parents et les deux enfants conservent leur encodage de démarrage.
    $parent=Join-Path $TestDrive 'parent.ps1'
    $source=@'
param($Exe,$Script,$Port,$Fichier,[int]$Cmd)
$encodage=[Console]::OutputEncoding
if ($Cmd) {
    $ligne='""{0}" -NoProfile -File "{1}" -Port {2} -NoBrowser -MesurerDemarrage 1>"{3}.out" 2>"{3}.err""' -f $Exe,$Script,$Port,$Fichier
    & $env:ComSpec /d /s /c $ligne
    $code=$LASTEXITCODE
    $sortie=$encodage.GetString([IO.File]::ReadAllBytes("$Fichier.out"))
    $erreur=$encodage.GetString([IO.File]::ReadAllBytes("$Fichier.err"))
} else {
    $r=& $Exe -NoProfile -File $Script -Port $Port -NoBrowser -MesurerDemarrage 2>&1
    $code=$LASTEXITCODE
    $sortie=($r | Where-Object { $_ -is [string] }) -join ' '
    $erreur=($r | Where-Object { $_ -is [Management.Automation.ErrorRecord] }) -join ' '
}
$bilan=@{Page=$encodage.CodePage; Code=$code; Erreur=$erreur; Sortie=($sortie -replace 'jeton=\S+','jeton=...')}
[IO.File]::WriteAllText($Fichier,($bilan | ConvertTo-Json -Compress))
'@
    [IO.File]::WriteAllText($parent,$source,$utf8)

    function Read-CaptureConsole($Exe,$Script,$Cmd) {
        $fichier=Join-Path $TestDrive "$([guid]::NewGuid()).json"
        $arguments='-NoProfile -File "{0}" "{1}" "{2}" {3} "{4}" {5}' -f $parent,$Exe,$Script,$portConsole,$fichier,$Cmd
        $p=Start-Process -FilePath (Get-Process -Id $PID).Path -WindowStyle Hidden -ArgumentList $arguments -PassThru
        try {
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            $termine=$p.WaitForExit(30000)
            $phase=if ($Script -eq $dist) { 'conflit' } else { 'arrêt automatique' }
            $detail="phase $phase, enfant $Exe, cmd=$Cmd, port $portConsole, parent $($p.Id)"
            $termine | Should -BeTrue -Because "$detail, attente $($chrono.ElapsedMilliseconds) ms"
            $p.ExitCode | Should -Be 0
            [IO.File]::ReadAllText($fichier) | ConvertFrom-Json
        } finally { $p.Dispose() }
    }
}

Describe 'Accents dans les flux redirigés avec la page de codes par défaut' {
    It 'distingue les deux flux de <Exe> -File (fichiers cmd.exe = <Cmd>)' -TestCases @(
        @{Exe='powershell.exe'; Cmd=0}, @{Exe='pwsh.exe'; Cmd=0},
        @{Exe='powershell.exe'; Cmd=1}, @{Exe='pwsh.exe'; Cmd=1}
    ) {
        param($Exe,$Cmd)
        if (![Net.HttpListener]::IsSupported) { Set-ItResult -Skipped -Because 'HttpListener indisponible sur cet hôte' }
        $commande=Get-Command $Exe -ErrorAction SilentlyContinue
        $chemin=if ($commande) { $commande.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
        $ecoute=[Net.HttpListener]::new()
        try {
            $ecoute.Prefixes.Add("http://localhost:$portConsole/")
            $ecoute.Start()
            $conflit=Read-CaptureConsole $chemin $dist $Cmd
        } finally { $ecoute.Close() }
        $conflit.Code | Should -Be 1
        $conflit.Sortie.Contains('Capacités et routes') | Should -BeTrue -Because "page $($conflit.Page), sortie $($conflit.Sortie)"
        $conflit.Erreur.Contains("Écoute impossible sur http://localhost:$portConsole/ Vérifiez") | Should -BeTrue -Because $conflit.Erreur
        $conflit.Erreur.Contains("Le port $portConsole est déjà utilisé.") | Should -BeTrue -Because $conflit.Erreur

        $succes=Read-CaptureConsole $chemin $court $Cmd
        $succes.Code | Should -Be 0
        $succes.Erreur | Should -BeNullOrEmpty
        $succes.Sortie.Contains('Ctrl+C pour arrêter') | Should -BeTrue -Because $succes.Sortie
        $produit=[IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot) 'src\interop\Produit.cs'))
        $version=[regex]::Match($produit,'const string Version = "([^"]+)"').Groups[1].Value
        $succes.Sortie.Contains("v$version du") | Should -BeTrue -Because $succes.Sortie
        $succes.Sortie.Contains('Eric Guiffault') | Should -BeTrue -Because $succes.Sortie
        $succes.Sortie.Contains('PS-SQLITE est arrêté.') | Should -BeTrue -Because $succes.Sortie
    }
}
