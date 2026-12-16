#requires -Version 5.1
param([string]$Script,[switch]$ExigerHTTP,[switch]$Captures)

$ErrorActionPreference='Stop'
$racine=Split-Path $PSScriptRoot
$travail=Join-Path $racine ('.travail\integration-'+[guid]::NewGuid().ToString('N'))
$echecs=[Collections.Generic.List[string]]::new()

try {
    if (!$Script) {
        $Script=Join-Path $racine 'dist\PS-SQLITE.ps1'
        & "$racine\build\Assembler.ps1" -Sortie $Script
    }
    $Script=(Resolve-Path -LiteralPath $Script).ProviderPath

    try { & "$racine\tests\Lancer-Tests.ps1" -DeuxHotes -Script $Script -Travail $travail -ExigerHTTP:$ExigerHTTP }
    catch { $echecs.Add("Tests d’intégration en échec. $($_.Exception.Message)") }

    if ($Captures) {
        $p7=Get-Command pwsh.exe -ErrorAction SilentlyContinue
        $exe7=if ($p7) { $p7.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
        foreach ($hote in @{Exe='powershell.exe';Nom='ps51'},@{Exe=$exe7;Nom='ps7'}) {
            foreach ($jalon in 'J1','J2') {
                try {
                    # Affecter le tableau dans chaque branche pour conserver l’argument unique de J1.
                    if ($jalon -eq 'J1') {
                        $options=@('-ParcoursIntegration')
                    } else {
                        $options=@('-Nom',"j2-concepteur-$($hote.Nom)")
                    }
                    & $hote.Exe -NoProfile -NonInteractive -File "$PSScriptRoot\Capturer-$jalon.ps1" -Script $Script -Travail $travail @options
                    if ($LASTEXITCODE) { throw "Code de sortie $LASTEXITCODE." }
                } catch { $echecs.Add("Capture $jalon sous $($hote.Nom) en échec. $($_.Exception.Message)") }
            }
        }
    }
} catch { $echecs.Add($_.Exception.Message) }
finally {
    try {
        $ports=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port |
            Where-Object { $_ -in (8780..8789) } | Sort-Object -Unique)
        if ($ports.Count) { throw "Ports de test encore en écoute : $($ports -join ', ')." }
        Write-Host 'Ports TCP 8780 à 8789 libres.'
    } catch { $echecs.Add($_.Exception.Message) }

    if ($Captures) {
        try {
            # Chaque capture a déjà contrôlé les descendants de son Job Object.
            # Le chemin unique permet de retrouver uniquement les profils de cette campagne.
            if (Get-Process -Name msedge -ErrorAction SilentlyContinue) {
                $profil='(?i)(?:^|\s)"?--user-data-dir="?'+[regex]::Escape($travail+'\')+'edge-[a-f0-9]{32}(?:"|\s|$)'
                $edge=@(Get-CimInstance -ClassName Win32_Process -Filter "Name = 'msedge.exe'" |
                    Where-Object { $_.CommandLine -match $profil })
                if ($edge.Count) { throw "Processus Edge de capture encore actifs : $($edge.ProcessId -join ', ')." }
            }
            Write-Host 'Aucun processus Edge de cette campagne encore actif.'
        } catch { $echecs.Add("Contrôle final des processus Edge en échec. $($_.Exception.Message)") }
    }
}

if ($echecs.Count) { throw ($echecs -join [Environment]::NewLine) }
