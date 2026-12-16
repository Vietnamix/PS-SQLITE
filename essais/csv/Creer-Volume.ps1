#requires -Version 5.1
param(
    [ValidateRange(1,2147483647)][int]$Lignes=100000,
    [string]$Sortie
)
$ErrorActionPreference='Stop'
if (!$Sortie) { $Sortie = "$PSScriptRoot\..\..\.travail\j1\volume-$Lignes.csv" }
$Sortie = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Sortie)
$null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Sortie))
$flux = [IO.File]::Open($Sortie,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
$ecrivain = [IO.StreamWriter]::new($flux,[Text.UTF8Encoding]::new($false),65536)
try {
    $ecrivain.WriteLine('identifiant;client;ville;code postal;date;prix;quantite;rayon;reference;note')
    for ($i=1L; $i -le $Lignes; $i++) {
        $ecrivain.Write($i)
        $ecrivain.WriteLine(';Élodie;Bourg-en-Bresse;01000;31/12/2026;12,34;7;Papeterie;REF-01;"Référence, série A"')
    }
} finally { $ecrivain.Dispose() }
$Sortie