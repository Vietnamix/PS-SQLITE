#requires -Version 5.1
param([switch]$SansAdministration,[ValidateRange(8780,8789)][int]$Port=8788)
$ErrorActionPreference='Stop'
$racine=Split-Path $PSScriptRoot
$identite=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=[Security.Principal.WindowsPrincipal]::new($identite)
$admin=$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Host "Compte $($identite.Name) | Administrateur actif : $admin"
if ($SansAdministration -and $admin) {
    throw "Le jeton est élevé. Relancez ce script depuis un compte standard ou avec runas /trustlevel:0x20000."
}
if (![Net.HttpListener]::IsSupported) { throw 'HttpListener indisponible. Exécuter hors du bac à sable.' }
# D-03 et D-12 demandent une mesure séparée sur les deux préfixes.
foreach ($nom in 'localhost','127.0.0.1') {
    $url='http://{0}:{1}/' -f $nom,$Port
    $sonde=[Net.HttpListener]::new()
    try {
        $sonde.Prefixes.Add($url)
        $sonde.Start()
        Write-Host "Écoute possible sur $url"
    } catch {
        Write-Warning "Écoute impossible sur $url $($_.Exception.Message)"
        if ($nom -eq 'localhost') { throw }
    } finally { $sonde.Close() }
}
& "$racine\tests\Lancer-Tests.ps1" -DeuxHotes -ExigerHTTP -Port $Port
Write-Host 'Contrôles HTTP terminés sous les deux hôtes.'
