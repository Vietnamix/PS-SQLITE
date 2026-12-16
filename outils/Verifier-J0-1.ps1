#requires -Version 5.1
param(
    [switch]$SansAdministration,
    [switch]$Captures,
    [ValidateRange(1,10)][int]$Repetitions=2,
    [ValidateRange(8780,8789)][int]$Port=8788,
    [ValidateRange(8780,8789)][int]$PortEdge=8789,
    [string]$Sortie="$PSScriptRoot\..\.travail\captures-j0-1"
)
$ErrorActionPreference='Stop'
& "$PSScriptRoot\Verifier-J0.ps1" -SansAdministration:$SansAdministration -Port $Port
if (!$Captures) { return }
$Sortie=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Sortie)
$pwsh=Get-Command pwsh.exe -ErrorAction SilentlyContinue
$exe7=if ($pwsh) { $pwsh.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
$action=@'
(async () => {
  async function attendre(test) {
    for (let i=0;i<100;i++) {
      const rep=test();
      if (rep) return rep;
      await new Promise(ok=>setTimeout(ok,30));
    }
    throw Error("Contrôle des onglets : affichage attendu introuvable.");
  }
  const bouton=(zone,libelle)=>[...document.querySelectorAll(zone+" button")].find(b=>b.textContent===libelle);
  const aProposVisible=()=>document.querySelector(".document-contenu:not([hidden]) .corps-a-propos");
  bouton(".barre-outils","À propos").click();
  await attendre(aProposVisible);
  bouton(".onglets-docs","Espace de travail").click();
  const commandes=await attendre(()=>bouton(".catalogue","commandes"));
  commandes.click();
  await attendre(()=>document.querySelector(".grille tbody td.null"));
  document.querySelector(".grille-conteneur").scrollTop=100000;
  await attendre(()=>[...document.querySelectorAll(".grille tbody .num")].some(n=>n.textContent==="1000"));
  document.querySelector('button[aria-label="Fermer l’onglet À propos"]').click();
  if (document.querySelector(".corps-a-propos")) throw Error("L’onglet À propos est encore présent.");
  const noeud=[...document.querySelectorAll(".arbre button")].find(b=>b.querySelector(".noeud-nom")?.textContent==="commandes");
  noeud.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}));
  bouton("#menu-modules","À propos de PS-SQLITE").click();
  await attendre(aProposVisible);
})()
'@
# Le fichier d’action conserve les guillemets à travers les deux hôtes Windows.
$travail=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath("$PSScriptRoot\..\.travail")).FullName
$fichierAction=Join-Path $travail ('capture-'+[guid]::NewGuid().ToString('N')+'.js')
try {
    [IO.File]::WriteAllText($fichierAction,$action,[Text.UTF8Encoding]::new($false))
    foreach ($hote in @{Nom='ps51';Exe='powershell.exe'},@{Nom='ps7';Exe=$exe7}) {
        foreach ($n in 1..$Repetitions) {
            Write-Host "Capture $n sous $($hote.Nom)"
            & $hote.Exe -NoProfile -NonInteractive -File "$PSScriptRoot\Capturer.ps1" -Port $Port -PortEdge $PortEdge `
                -Sortie $Sortie -Nom "a-propos-$($hote.Nom)-$n" -FichierAction $fichierAction -MesurerDemarrage
            if ($LASTEXITCODE) { throw "Échec de la capture sous $($hote.Nom)." }
        }
    }
} finally {
    if ([IO.File]::Exists($fichierAction)) { [IO.File]::Delete($fichierAction) }
}
