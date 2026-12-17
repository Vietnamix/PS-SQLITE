#requires -Version 5.1
param([string]$Script="$PSScriptRoot\..\dist\PS-SQLITE.ps1",[string]$Edge,
      [string]$Travail="$PSScriptRoot\..\.travail\j1",[switch]$ParcoursIntegration)
$ErrorActionPreference='Stop'
$Script=(Resolve-Path -LiteralPath $Script).ProviderPath
$racine=Split-Path $PSScriptRoot
$travail=[IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Travail)).FullName
$source=(Resolve-Path -LiteralPath "$racine\essais\csv\utf8.csv").ProviderPath
$baseCapture='j1-capture-' + [guid]::NewGuid().ToString('N')
$action=@'
(async () => {
  const etape = __ETAPE__;
  const integration = __INTEGRATION__;
  async function attendre(test, message="Élément attendu dans la capture J1.") {
    for (let i=0; i<160; i++) {
      const rep=test();
      if (rep) return rep;
      const erreur=document.querySelector(".document-contenu:not([hidden]) [role=alert], .alerte");
      if (erreur) throw Error(erreur.textContent);
      await new Promise(ok=>setTimeout(ok,35));
    }
    throw Error(message);
  }
  const assistant=".document-contenu:not([hidden]) .import-csv";
  const concepteur=".document-contenu:not([hidden]) .j2-concepteur";
  const ongletActif=()=>document.querySelector('[role=tab][aria-selected=true]');
  const bouton=(zone,libelle)=>[...document.querySelectorAll(zone+" button")].find(b=>!b.disabled && b.textContent.trim()===libelle);
  const clic=async (zone, nom)=>(await attendre(()=>bouton(zone,nom))).click();
  function saisir(element, valeur) {
    element.value=valeur;
    element.dispatchEvent(new Event("input",{bubbles:true}));
  }
  saisir(document.querySelector("#nouveau"), __BASE__);
  document.querySelector("#nouveau").dispatchEvent(new KeyboardEvent("keydown",{key:"Enter",bubbles:true}));
  let ongletJ2;
  if (integration) {
    await clic(".barre-outils","Concepteur de requête");
    await attendre(()=>document.querySelector(concepteur));
    ongletJ2=ongletActif();
  }
  await clic(".barre-outils","Importer un CSV");
  const champ=await attendre(()=>document.querySelector(assistant+" input[type=text]"));
  if (etape===0) return;
  saisir(champ,__SOURCE__);
  if (etape===4) {
    await clic(assistant,"Parcourir…");
    await attendre(()=>bouton("#choix-fichier[open] .parcours","utf8.csv"),
      "Le fichier utf8.csv manque dans le navigateur ouvert depuis l’assistant.");
    return;
  }
  await clic(assistant,"Suivant");
  await attendre(()=>document.querySelector(assistant+" .import-csv-apercu td"));
  if (etape===1) return;
  await clic(assistant,"Suivant");
  await clic(assistant,"Vérifier la destination");
  const script=await attendre(()=>document.querySelector(assistant+" .import-csv-script"));
  await attendre(()=>script.querySelector(".sql-mot")?.textContent==="CREATE" &&
    script.querySelector(".sql-gouttiere")?.textContent.startsWith("1\n2") &&
    script.querySelector("textarea")?.readOnly,"Script CREATE TABLE coloré et numéroté absent.");
  if (etape===2) script.scrollIntoView({block:"nearest"});
  if (etape===2) return;
  await clic(assistant,"Importer");
  await attendre(()=>document.querySelector(assistant+" h3[role=status]")?.textContent==="Import terminé");
  const noeud=await attendre(()=>[...document.querySelectorAll(".arbre button")].find(b=>b.querySelector(".noeud-nom")?.textContent==="utf8"),
    "La table importée manque dans l’explorateur.");
  if (!document.querySelector(assistant)) throw Error("L’assistant CSV a perdu l’onglet actif après l’import.");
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
  if (integration) {
    const ongletJ1=ongletActif();
    ongletJ2.click();
    const liste=await attendre(()=>document.querySelector(concepteur+' select[aria-label="Choisir une table"]'));
    await attendre(()=>[...liste.options].some(o=>o.value==="utf8"),"La table importée manque dans le concepteur déjà ouvert.");
    for (let i=0; i<2; i++) {
      liste.value="utf8";
      liste.dispatchEvent(new Event("change",{bubbles:true}));
      await clic(concepteur,"Ajouter une table");
      await attendre(()=>document.querySelectorAll(concepteur+" .j2-table").length===i+1);
    }
    const proposition=await attendre(()=>[...document.querySelectorAll(concepteur+" .j2-liens button")]
      .find(b=>b.title.endsWith("utf8.nom = utf8_2.nom")));
    proposition.click();
    await clic(concepteur,"Valider");
    (await attendre(()=>document.querySelector(concepteur+' input[aria-label="Afficher la colonne utf8.nom"]'))).click();
    await attendre(()=>document.querySelector(concepteur+" textarea")?.value.includes("INNER JOIN"));
    await clic(concepteur,"Exécuter");
    await attendre(()=>[...document.querySelectorAll(concepteur+" .grille td")].some(td=>td.textContent==="Élodie"),
      "La jointure de la table importée ne renvoie pas la ligne attendue.");
    await clic(concepteur,"Créer une vue…");
    saisir(await attendre(()=>document.querySelector(concepteur+" .j2-vue input")),"vue_integration");
    await clic(concepteur,"Créer la vue");
    await attendre(()=>[...document.querySelectorAll(".arbre button")].some(b=>
      b.querySelector('[data-nom="vue"]') && b.querySelector(".noeud-nom")?.textContent==="vue_integration"),
      "La vue créée manque dans l’explorateur.");
    if (ongletActif()!==ongletJ2) throw Error("Le concepteur a perdu l’onglet actif après la création de la vue.");
    ongletJ1.click();
    await attendre(()=>document.querySelector(assistant+" .import-csv-bilan"));
  }
})()
'@
$noms=@('fichier','apercu','destination','execution','parcourir')
for ($i=0; $i -lt $noms.Count; $i++) {
    $nom=$noms[$i]
    $base=Join-Path $travail "$baseCapture-$nom.sqlite"
    $fichierAction=Join-Path $travail "$baseCapture-$nom.js"
    $code=$action.Replace('__ETAPE__',[string]$i).Replace('__BASE__',(ConvertTo-Json -InputObject $base -Compress))
    $code=$code.Replace('__SOURCE__',(ConvertTo-Json -InputObject $source -Compress))
    $code=$code.Replace('__INTEGRATION__',(ConvertTo-Json -InputObject ([bool]($ParcoursIntegration -and $nom -eq 'execution')) -Compress))
    [IO.File]::WriteAllText($fichierAction,$code,[Text.UTF8Encoding]::new($false))
    $arguments=@{Port=8782;PortEdge=8783;Travail=$travail;Script=$Script;Base='';Nom="j1-$($PSVersionTable.PSVersion.Major)-$nom";FichierAction=$fichierAction}
    if ($Edge) { $arguments.Edge=$Edge }
    try { & "$PSScriptRoot\Capturer.ps1" @arguments }
    finally { [IO.File]::Delete($fichierAction) }
}
