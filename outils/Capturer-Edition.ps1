#requires -Version 5.1
param(
    [string]$Script="$PSScriptRoot\..\dist\PS-SQLITE.ps1",
    [ValidateRange(8785,8789)][int]$Port=8786,
    [ValidateRange(8785,8789)][int]$PortEdge=8787,
    [string]$Travail="$PSScriptRoot\..\.travail\j3-edition"
)
$ErrorActionPreference='Stop'
$travail=[IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Travail)).FullName
$scriptLivre=(Resolve-Path -LiteralPath $Script).ProviderPath
# Hote-J0 ouvre en lecture seule toute base fournie au démarrage.
# Partir de l’accueil et ouvrir une copie temporaire par le formulaire.
$copie=Join-Path $travail ("ventes-édition-"+[guid]::NewGuid().ToString('N')+".sqlite")
$action=@'
(async () => {
  // Runtime.evaluate attend la promesse et dispose de 15 secondes pour toute l’action.
  const limite=performance.now()+12000;
  const attendre = async (test,message) => {
    while (performance.now()<limite) {
      const erreur=document.querySelector(".ed-erreur,.alerte,.edition-donnees .ed-info");
      if (erreur) throw Error(message+" "+erreur.textContent.trim());
      const resultat=test();
      if (resultat) return resultat;
      await new Promise(ok=>setTimeout(ok,35));
    }
    throw Error(message);
  };
  const apresRendu=()=>new Promise(ok=>requestAnimationFrame(()=>requestAnimationFrame(ok)));
  const chemin=document.querySelector("#chemin");
  const bouton=document.querySelector(".zone-ouvrir button.btn-principal");
  if (!chemin || !bouton || bouton.disabled) throw Error("Formulaire d’ouverture indisponible.");
  chemin.focus();
  chemin.value=CHEMIN_COPIE;
  chemin.dispatchEvent(new Event("input",{bubbles:true}));
  bouton.click();
  const clients=await attendre(()=>[...document.querySelectorAll(".arbre button")].find(b=>
    b.querySelector(".noeud-nom")?.textContent==="clients"),"Table clients absente.");
  clients.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}));
  const menu=await attendre(()=>[...document.querySelectorAll("#menu-modules button")].find(b=>
    b.textContent.trim()==="Modifier les 200 premières lignes"),"Commande d’édition absente.");
  if (menu.disabled) throw Error("Commande d’édition désactivée.");
  menu.click();
  const doc=await attendre(()=>document.querySelector(".edition-donnees .grille tbody td.num")?.closest(".edition-donnees"),
    "Grille absente.");
  const colonne=[...doc.querySelectorAll("th")].findIndex(c=>c.textContent==="nom");
  if (colonne<1) throw Error("Colonne nom introuvable.");
  const cellule=i=>doc.querySelectorAll("tbody tr")[i]?.cells[colonne];
  const ouvrir=i=>{
    const cible=cellule(i);
    if (!cible) throw Error("Cellule nom absente à la ligne "+(i+1)+".");
    cible.dispatchEvent(new MouseEvent("dblclick",{bubbles:true,cancelable:true,detail:2}));
    const champ=cellule(i)?.querySelector("textarea");
    if (!champ) throw Error("Saisie du nom impossible à la ligne "+(i+1)+".");
    return champ;
  };
  const saisie=ouvrir(0);
  saisie.value="Lévêque";
  saisie.dispatchEvent(new Event("input",{bubbles:true}));
  saisie.dispatchEvent(new KeyboardEvent("keydown",{key:"Enter",bubbles:true,cancelable:true}));
  const journal=doc.querySelector(".ed-journal");
  const resume=journal?.querySelector("summary");
  if (!resume) throw Error("Journal SQL introuvable.");
  await attendre(()=>doc.getAttribute("aria-busy")!=="true" && cellule(0)?.textContent==="Lévêque" &&
    doc.querySelector(".grille-pied")?.textContent.includes("Ligne enregistrée.") &&
    journal.textContent.includes("UPDATE") && resume.textContent==="Journal SQL (3)",
    "Écriture non confirmée.");
  resume.click();
  // Le redimensionnement reconstruit les lignes et ferme toute saisie déjà ouverte.
  await apresRendu();
  ouvrir(1);
  await apresRendu();
})().catch(e=>{
  document.documentElement.dataset.erreurCaptureEdition=e?.message || String(e);
})
'@
# Capturer.ps1 évalue cette condition après la résolution de l’action.
$attendre=@'
(() => {
  const erreur=document.documentElement.dataset.erreurCaptureEdition;
  if (erreur) throw Error(erreur);
  const journal=document.querySelector(".edition-donnees .ed-journal");
  if (!journal?.open) throw Error("Journal SQL fermé.");
  const modification=[...journal.querySelectorAll(".sql-extrait")].find(extrait =>
    [...extrait.querySelectorAll(".sql-mot")].some(mot=>mot.textContent==="UPDATE"));
  if (modification?.querySelector(".sql-numero")?.textContent!=="1") throw Error("Journal SQL coloré et numéroté absent.");
  const champ=document.querySelector('.edition-donnees textarea[aria-label="nom"]');
  if (!champ || champ!==document.activeElement || champ.closest("tr").cells[0].textContent!=="2")
    throw Error("Le champ nom de la deuxième ligne n’est plus actif après le rendu.");
  return true;
})()
'@
try {
    [IO.File]::Copy("$PSScriptRoot\..\essais\ventes-essai.sqlite",$copie,$false)
    $action=$action.Replace('CHEMIN_COPIE',(ConvertTo-Json -InputObject $copie -Compress))
    $options=@{
        Port=$Port;PortEdge=$PortEdge;Travail=$travail;Script=$scriptLivre;Base=''
        Nom='j3-edition';Action=$action;Attendre=$attendre
    }
    & "$PSScriptRoot\Capturer.ps1" @options
} finally {
    if ([IO.File]::Exists($copie)) { [IO.File]::Delete($copie) }
}
