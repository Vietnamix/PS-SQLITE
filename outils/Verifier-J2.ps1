#requires -Version 5.1
param(
    [switch]$ExigerHTTP,
    [switch]$Captures,
    [ValidateRange(8785,8789)][int]$Port=8785,
    [string]$Script
)
$ErrorActionPreference = 'Stop'
$racine = Split-Path $PSScriptRoot
$travail = Join-Path $racine '.travail\j2'
if (!$Script) {
    $Script = Join-Path $travail 'PS-SQLITE.ps1'
    & "$racine\build\Assembler.ps1" -Sortie $Script
}
$Script = (Resolve-Path -LiteralPath $Script).ProviderPath
& "$racine\tests\Lancer-Tests.ps1" -DeuxHotes -Port $Port -Travail $travail -Script $Script -ExigerHTTP:$ExigerHTTP

if ($Captures) {
    $p7 = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    $exe7 = if ($p7) { $p7.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
    foreach ($hote in @{Exe='powershell.exe';Nom='ps51'},@{Exe=$exe7;Nom='ps7'}) {
        & $hote.Exe -NoProfile -NonInteractive -File "$PSScriptRoot\Capturer-J2.ps1" -Script $Script -Nom "j2-concepteur-$($hote.Nom)"
        if ($LASTEXITCODE) { throw "Échec de la capture sous $($hote.Nom)." }
    }
}
