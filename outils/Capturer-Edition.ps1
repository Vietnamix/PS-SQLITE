#requires -Version 5.1
param(
    [string]$Script="$PSScriptRoot\..\.travail\j3-edition\PS-SQLITE.ps1",
    [ValidateRange(8785,8789)][int]$Port=8786,
    [ValidateRange(8785,8789)][int]$PortEdge=8787
)
$ErrorActionPreference='Stop'
$travail=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath("$PSScriptRoot\..\.travail\j3-edition")).FullName
$scriptLivre=(Resolve-Path -LiteralPath $Script).ProviderPath
# Hote-J0 ouvre en lecture seule toute base fournie au démarrage.
# Partir de l’accueil et ouvrir une copie temporaire par le formulaire.
$copie=Join-Path $travail ("ventes-édition-"+[guid]::NewGuid().ToString('N')+".sqlite")
$action=@'
(async () => {
  const attendre = async (test,message) => {
    for (let i=0;i<200;i++) {
      const resultat=test();
      if (resultat) return resultat;
      const erreur=document.querySelector(".ed-erreur,.alerte");
      if (erreur) throw Error(erreur.textContent);
      await new Promise(ok=>setTimeout(ok,35));
    }
    throw Error(message);
  };
  const chemin=document.querySelector("#chemin");
  chemin.value=CHEMIN_COPIE;
  chemin.dispatchEvent(new Event("input",{bubbles:true}));
  chemin.dispatchEvent(new KeyboardEvent("keydown",{key:"Enter",bubbles:true,cancelable:true}));
  const clients=await attendre(()=>[...document.querySelectorAll(".arbre button")].find(b=>
    b.querySelector(".noeud-nom")?.textContent==="clients"),"Table clients absente.");
  clients.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}));
  const menu=await attendre(()=>[...document.querySelectorAll("#menu-modules button")].find(b=>
    b.textContent.trim()==="Modifier les 200 premières lignes"),"Commande d’édition absente.");
  menu.click();
  const doc=await attendre(()=>document.querySelector(".edition-donnees .grille tbody td.num")?.closest(".edition-donnees"),
    "Grille absente.");
  const colonne=[...doc.querySelectorAll("th")].findIndex(c=>c.textContent==="nom");
  if (colonne<1) throw Error("Colonne nom introuvable.");
  const cellule=i=>doc.querySelectorAll("tbody tr")[i].cells[colonne];
  const ouvrir=i=>cellule(i).dispatchEvent(new MouseEvent("dblclick",{bubbles:true,cancelable:true,detail:2}));
  const touche=key=>document.activeElement.dispatchEvent(new KeyboardEvent("keydown",{key,bubbles:true,cancelable:true}));
  ouvrir(0);
  const saisie=doc.querySelector("textarea");
  saisie.value="Lévêque";
  saisie.dispatchEvent(new Event("input",{bubbles:true}));
  touche("Enter");
  await attendre(()=>doc.getAttribute("aria-busy")!=="true" && cellule(0).textContent==="Lévêque" &&
    doc.querySelector(".ed-journal").textContent.includes("UPDATE"),"Écriture non confirmée.");
  doc.querySelector(".ed-journal").open=true;
  ouvrir(1);
  touche("F2");
})()
'@
try {
    [IO.File]::Copy("$PSScriptRoot\..\essais\ventes-essai.sqlite",$copie,$false)
    $action=$action.Replace('CHEMIN_COPIE',(ConvertTo-Json -InputObject $copie -Compress))
    $options=@{
        Port=$Port;PortEdge=$PortEdge;Travail=$travail;Script=$scriptLivre;Base=''
        Nom='j3-edition';Action=$action;Attendre='document.querySelector(".edition-donnees textarea")'
    }
    & "$PSScriptRoot\Capturer.ps1" @options
} finally {
    if ([IO.File]::Exists($copie)) { [IO.File]::Delete($copie) }
}
