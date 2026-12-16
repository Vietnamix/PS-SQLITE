#requires -Version 5.1
param([switch]$DeuxHotes,[switch]$ExigerHTTP,[switch]$Captures,[ValidateRange(8780,8784)][int]$Port=8780)
$ErrorActionPreference='Stop'
$racine=Split-Path $PSScriptRoot
$travail=[IO.Directory]::CreateDirectory((Join-Path $racine '.travail\j1')).FullName
$scriptJ1=Join-Path $travail 'PS-SQLITE.ps1'

if ($DeuxHotes) {
    $commande7=Get-Command pwsh.exe -ErrorAction SilentlyContinue
    $exe7=if ($commande7) { $commande7.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
    $arguments=@('-NoProfile','-NonInteractive','-File',$PSCommandPath,'-Port',$Port)
    if ($ExigerHTTP) { $arguments+='-ExigerHTTP' }
    if ($Captures) { $arguments+='-Captures' }
    $echecs=@()
    foreach ($exe in 'powershell.exe',$exe7) {
        & $exe @arguments
        if ($LASTEXITCODE) { $echecs += $exe }
    }
    if ($echecs.Count) { throw "Échec des vérifications J1 sous $($echecs -join ', ')." }
    return
}

$avantTemp=$env:TEMP
$avantTmp=$env:TMP
$avantScript=$env:PSSQLITE_SCRIPT_TEST
$avantPort=$env:PSSQLITE_PORT_TEST
try {
    $env:TEMP=$env:TMP=[IO.Directory]::CreateDirectory((Join-Path $travail "tests-ps$($PSVersionTable.PSVersion.Major)")).FullName
    $env:PSSQLITE_SCRIPT_TEST=$scriptJ1
    $env:PSSQLITE_PORT_TEST=$Port
    & "$racine\build\Assembler.ps1" -Sortie $scriptJ1
    Import-Module Pester -MinimumVersion 5.0
    Write-Host "J1 | PowerShell $($PSVersionTable.PSVersion) | Pester $((Get-Module Pester).Version)"
    $configuration=New-PesterConfiguration
    $configuration.Run.Path=@("$racine\tests\modules\ImportCsv.Tests.ps1","$racine\tests\modules\ImportCsv.Volume.Tests.ps1")
    $configuration.Run.PassThru=$true
    $configuration.Output.Verbosity='Detailed'
    $configuration.TestRegistry.Enabled=$false
    $resultat=Invoke-Pester -Configuration $configuration
    if ($resultat.Result -ne 'Passed' -or ($ExigerHTTP -and $resultat.SkippedCount)) {
        throw 'Des vérifications J1 ont échoué ou une vérification HTTP obligatoire a été omise.'
    }
    if ($Captures) { & "$PSScriptRoot\Capturer-J1.ps1" -Script $scriptJ1 }
} finally {
    $env:TEMP=$avantTemp
    $env:TMP=$avantTmp
    $env:PSSQLITE_SCRIPT_TEST=$avantScript
    $env:PSSQLITE_PORT_TEST=$avantPort
}