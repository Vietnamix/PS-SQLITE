#requires -Version 5.1
param([switch]$DeuxHotes,[switch]$ExigerHTTP,[ValidateRange(8780,8789)][int]$Port=8788,
      [string]$Script,[string]$Travail)
$ErrorActionPreference='Stop'
$racine=Split-Path $PSScriptRoot
$avantTemp=$env:TEMP
$avantTmp=$env:TMP
$avantPort=$env:PSSQLITE_PORT_TEST
$avantScript=$env:PSSQLITE_SCRIPT_TEST
$avantHistorique=$env:PSSQLITE_HISTORIQUE
$avantBrouillons=$env:PSSQLITE_BROUILLONS
try {
    if (!$Travail) { $Travail=Join-Path $racine '.travail' }
    $Travail=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Travail)
    $env:TEMP=$env:TMP=[IO.Directory]::CreateDirectory($Travail).FullName
    # Les serveurs lancés par les essais n'écrivent ni dans l'historique ni dans les brouillons de l'utilisateur.
    $env:PSSQLITE_HISTORIQUE=Join-Path $Travail 'historique-essais.jsonl'
    $env:PSSQLITE_BROUILLONS=Join-Path $Travail 'brouillons-essais'
    $env:PSSQLITE_PORT_TEST=$Port
    if ($Script) { $env:PSSQLITE_SCRIPT_TEST=(Resolve-Path -LiteralPath $Script).ProviderPath }
    if ($DeuxHotes) {
        $p7=Get-Command pwsh.exe -ErrorAction SilentlyContinue
        $exe7=if ($p7) { $p7.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
        $arguments=@('-NoProfile','-NonInteractive','-File',$PSCommandPath,'-Port',$Port,'-Travail',$Travail)
        if ($ExigerHTTP) { $arguments+='-ExigerHTTP' }
        $echecs=@()
        foreach ($exe in 'powershell.exe',$exe7) {
            & $exe @arguments
            if ($LASTEXITCODE) { $echecs+=$exe }
        }
        if ($echecs.Count) { throw "Échec des contrôles sous $($echecs -join ', ')." }
        return
    }
    Import-Module Pester -MinimumVersion 5.0
    Write-Host "PowerShell $($PSVersionTable.PSVersion) | Pester $((Get-Module Pester).Version)"
    $configuration=New-PesterConfiguration
    # La découverte récursive inclut tests\modules\*.Tests.ps1.
    $configuration.Run.Path=$PSScriptRoot
    $configuration.Run.PassThru=$true
    $configuration.Output.Verbosity='Detailed'
    # Aucun contrôle du produit ne nécessite de modifier le registre.
    $configuration.TestRegistry.Enabled=$false
    $resultat=Invoke-Pester -Configuration $configuration
    if ($resultat.Result -ne 'Passed' -or ($ExigerHTTP -and $resultat.SkippedCount)) {
        throw 'Certains contrôles ont échoué ou une vérification HTTP obligatoire a été omise.'
    }
} finally {
    $env:TEMP=$avantTemp
    $env:TMP=$avantTmp
    $env:PSSQLITE_PORT_TEST=$avantPort
    $env:PSSQLITE_SCRIPT_TEST=$avantScript
    $env:PSSQLITE_HISTORIQUE=$avantHistorique
    $env:PSSQLITE_BROUILLONS=$avantBrouillons
}
