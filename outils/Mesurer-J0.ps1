#requires -Version 5.1
# À lancer dans un hôte neuf. Cette mesure locale exclut le transport HTTP et le navigateur.
$ErrorActionPreference='Stop'
if ('PsSqlite.Session' -as [type]) { throw 'Relancez la mesure dans un nouveau processus.' }
$temps=[Diagnostics.Stopwatch]::StartNew()
. "$PSScriptRoot\..\tests\Contexte.ps1"
$etat=New-PsSqliteEtat 8788 $true $racine $fichiers
$s=[PsSqlite.Session]::new($baseEssai,$true,$false)
try {
    $etat.Sessions[$s.Id]=$s
    $rep=Invoke-PsSqliteSimulation $etat /api/schema -Parametres @{id=$s.Id}
    $schemaMs=$temps.ElapsedMilliseconds
    if ($rep.StatusCode -ne 200) { throw $rep.Texte }
    $objets=$rep.Texte | ConvertFrom-Json
    if ($objets.nom -notcontains 'commandes') { throw 'Table commandes absente.' }
    $demande=@{id=$s.Id;sql='SELECT * FROM main."commandes"'} | ConvertTo-Json -Compress
    $temps.Restart()
    $rep=Invoke-PsSqliteSimulation $etat /api/executer $demande
    $cout=$temps.ElapsedMilliseconds
    if ($rep.StatusCode -ne 200) { throw $rep.Texte }
    $r=$rep.Texte|ConvertFrom-Json
    if ($r.jeux[0].nombre -ne 1000 -or !$r.jeux[0].plafondAtteint) { throw 'Résultat incomplet.' }
    Write-Host "PowerShell $($PSVersionTable.PSVersion) | $($objets.Count) objets en $schemaMs ms | 1 000 commandes en $cout ms dont SQL et JSON en $($r.dureeMs) ms"
} finally { $s.Dispose() }
