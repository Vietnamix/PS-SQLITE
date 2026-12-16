#requires -Version 5.1
param([string]$Script="$PSScriptRoot\..\.travail\j1\PS-SQLITE.ps1",[string]$Edge)
$ErrorActionPreference='Stop'
$racine=Split-Path $PSScriptRoot
$travail=[IO.Directory]::CreateDirectory((Join-Path $racine '.travail\j1')).FullName
$source=(Resolve-Path -LiteralPath "$racine\essais\csv\utf8.csv").ProviderPath
$baseCapture='j1-capture-' + [guid]::NewGuid().ToString('N')
$action=@'
(async () => {
  const etape = __ETAPE__;
  async function attendre(test) {
    for (let i=0; i<160; i++) {
      const rep=test();
      if (rep) return rep;
      const erreur=document.querySelector(".import-csv [role=alert], .alerte");
      if (erreur) throw Error(erreur.textContent);
      await new Promise(ok=>setTimeout(ok,35));
    }
    throw Error("Élément attendu dans l’assistant CSV.");
  }
  const assistant=".document-contenu:not([hidden]) .import-csv";
  const bouton=(zone,libelle)=>[...document.querySelectorAll(zone+" button")].find(b=>!b.disabled && b.textContent.trim()===libelle);
  const clic=async (zone, nom)=>(await attendre(()=>bouton(zone,nom))).click();
  function saisir(element, valeur) {
    element.value=valeur;
    element.dispatchEvent(new Event("input",{bubbles:true}));
  }
  saisir(document.querySelector("#nouveau"), __BASE__);
  document.querySelector("#nouveau").dispatchEvent(new KeyboardEvent("keydown",{key:"Enter",bubbles:true}));
  await clic(".barre-outils","Importer un CSV");
  const champ=await attendre(()=>document.querySelector(assistant+" input[type=text]"));
  if (etape===0) return;
  saisir(champ,__SOURCE__);
  await clic(assistant,"Suivant");
  await attendre(()=>document.querySelector(assistant+" .import-csv-apercu td"));
  if (etape===1) return;
  await clic(assistant,"Suivant");
  await clic(assistant,"Vérifier la destination");
  await attendre(()=>document.querySelector(assistant+" .import-csv-script"));
  if (etape===2) return;
  await clic(assistant,"Importer");
  await attendre(()=>document.querySelector(assistant+" h3[role=status]")?.textContent==="Import terminé");
  (await attendre(()=>document.querySelector('.panneau.gauche button[aria-label="Actualiser"]'))).click();
  const noeud=await attendre(()=>[...document.querySelectorAll(".arbre button")].find(b=>b.querySelector(".noeud-nom")?.textContent==="utf8"));
  noeud.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}));
  await clic("#menu-modules","Importer un CSV dans cette table");
  const choixSource=await attendre(()=>document.querySelector(assistant+" select"));
  choixSource.value="fichier";
  choixSource.dispatchEvent(new Event("change",{bubbles:true}));
  const entree=await attendre(()=>document.querySelector(assistant+" input[type=file]"));
  const transfert=new DataTransfer();
  transfert.items.add(new File(["nom;code postal;prix;date;note\nClémence;01700;10,25;31/12/2026;"],"clients.csv",{type:"text/csv"}));
  entree.files=transfert.files;
  entree.dispatchEvent(new Event("change",{bubbles:true}));
  await clic(assistant,"Suivant");
  await attendre(()=>document.querySelector(assistant+" .import-csv-apercu td"));
  await clic(assistant,"Suivant");
  await clic(assistant,"Importer");
  await attendre(()=>document.querySelector(assistant+" h3[role=status]")?.textContent==="Import terminé");
  const comptes=[...document.querySelectorAll(assistant+" .import-csv-bilan dd")];
  if (comptes[1]?.textContent!=="1") throw Error("Une ligne ajoutée était attendue.");
})()
'@
$noms=@('fichier','apercu','destination','execution')
for ($i=0; $i -lt $noms.Count; $i++) {
    $nom=$noms[$i]
    $base=Join-Path $travail "$baseCapture-$nom.sqlite"
    $fichierAction=Join-Path $travail "$baseCapture-$nom.js"
    $code=$action.Replace('__ETAPE__',[string]$i).Replace('__BASE__',(ConvertTo-Json -InputObject $base -Compress))
    $code=$code.Replace('__SOURCE__',(ConvertTo-Json -InputObject $source -Compress))
    [IO.File]::WriteAllText($fichierAction,$code,[Text.UTF8Encoding]::new($false))
    $arguments=@{Port=8782;PortEdge=8783;Travail=$travail;Script=$Script;Base='';Nom="j1-$($PSVersionTable.PSVersion.Major)-$nom";FichierAction=$fichierAction}
    if ($Edge) { $arguments.Edge=$Edge }
    try { & "$PSScriptRoot\Capturer.ps1" @arguments }
    finally { [IO.File]::Delete($fichierAction) }
}