#requires -Version 5.1
# À lancer dans un hôte neuf. Le transport et le rendu sont mesurés par Capturer.ps1.
$ErrorActionPreference='Stop'
if ('PsSqlite.Session' -as [type]) { throw 'Relancez la mesure dans un nouveau processus.' }
$avantTemp=$env:TEMP
$avantTmp=$env:TMP
$temps=[Diagnostics.Stopwatch]::StartNew()
$etat=$s=$null
try {
    $env:TEMP=$env:TMP=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath("$PSScriptRoot\..\.travail")).FullName
    . "$PSScriptRoot\..\tests\Contexte.ps1" -Mesurer
    $definitionsMs=$temps.ElapsedMilliseconds
    $temps.Restart()
    $etat=New-PsSqliteEtat 8788 $true $racine $fichiers
    $capacitesMs=$temps.ElapsedMilliseconds
    $temps.Restart()
    $s=[PsSqlite.Session]::new($baseEssai,$true,$false)
    $etat.Sessions[$s.Id]=$s
    $ouvertureMs=$temps.ElapsedMilliseconds
    $temps.Restart()
    $rep=Invoke-PsSqliteSimulation $etat /api/schema -Parametres @{id=$s.Id}
    $schemaMs=$temps.ElapsedMilliseconds
    if ($rep.StatusCode -ne 200) { throw $rep.Texte }
    $objets=$rep.Texte | ConvertFrom-Json
    if ($objets.nom -notcontains 'commandes') { throw 'Table commandes absente.' }
    $total=$definitionsMs+$capacitesMs+$ouvertureMs+$schemaMs
    Write-Host "PowerShell $($PSVersionTable.PSVersion) | Définitions $definitionsMs ms | Capacités et routes $capacitesMs ms | Ouverture $ouvertureMs ms | Schéma $schemaMs ms | Total $total ms"
} finally {
    if ($s) { $s.Dispose() }
    if ($etat) { $etat.Arret.Dispose() }
    $env:TEMP=$avantTemp
    $env:TMP=$avantTmp
}
