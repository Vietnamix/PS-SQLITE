#requires -Version 5.1
param([string]$Chemin = (Join-Path $PSScriptRoot 'ventes-essai.sqlite'))
$ErrorActionPreference = 'Stop'
if (-not ('PsSqlite.Session' -as [type])) {
    $source = Get-ChildItem "$PSScriptRoot\..\src\interop\*.cs" | Sort-Object Name |
        ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
    Add-Type -TypeDefinition ($source -join [Environment]::NewLine)
}
$chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Chemin)
$session = [PsSqlite.Session]::new($chemin,$false,$true)
try {
    $sql = [IO.File]::ReadAllText("$PSScriptRoot\ventes.sql")
    $null = $session.Executer($sql,$null,$null,1000)
    Write-Host "Base d’essai créée dans $chemin"
} finally { $session.Dispose() }
