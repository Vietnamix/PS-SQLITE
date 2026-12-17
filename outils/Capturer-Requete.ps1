#requires -Version 5.1
param(
    [string]$Travail="$PSScriptRoot\..\.travail\j4-requete",
    [string]$Script="$Travail\PS-SQLITE.ps1",
    [ValidateRange(8781,8784)][int]$Port=8783,
    [ValidateRange(8781,8784)][int]$PortEdge=8784
)
$ErrorActionPreference='Stop'
$dossier=[IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Travail)).FullName
$dossierCopie=[IO.Directory]::CreateDirectory((Join-Path $dossier ([guid]::NewGuid().ToString('N'))))
$copie=Join-Path $dossierCopie.FullName 'ventes-menu.sqlite'
Copy-Item -LiteralPath "$PSScriptRoot\..\essais\ventes-essai.sqlite" -Destination $copie
$action=@'
(async()=>{
  async function attendre(test,erreur) {
    for(let i=0;i<200;i++) {
      const element=test();
      if(element) return element;
      await new Promise(ok=>setTimeout(ok,40));
    }
    throw Error(erreur);
  }
  const bouton=(zone,nom)=>[...zone.querySelectorAll("button")].find(b=>b.textContent.trim()===nom);
  bouton(document.querySelector(".barre-outils"),"Nouvelle requête").click();
  const fenetre=await attendre(()=>document.querySelector(".req-fenetre"),"Onglet absent.");
  const editeur=fenetre.querySelector("textarea");
  editeur.value=[
    "BEGIN;",
    "SELECT id, prenom, ville FROM clients ORDER BY id LIMIT 5;",
    "SELECT ville, count(*) AS effectif FROM clients",
    "GROUP BY ville ORDER BY effectif DESC LIMIT 5;"
  ].join("\n");
  editeur.dispatchEvent(new Event("input",{bubbles:true}));
  document.dispatchEvent(new KeyboardEvent("keydown",{key:"F5",cancelable:true,bubbles:true}));
  await attendre(()=>fenetre.querySelectorAll(".grille tbody td.num").length===10 &&
    !fenetre.querySelector(".req-execution") && document.querySelector(".barre-etat.etat-transaction"),"Résultats ou état de transaction absents.");
  bouton(fenetre,"Messages").click();
  if (fenetre.querySelectorAll(".req-messages li").length!==3 || fenetre.querySelector(".req-echec"))
    throw Error("Bilan inattendu.");
  bouton(fenetre,"Résultats").click();
})()
'@
& "$PSScriptRoot\Capturer.ps1" -Port $Port -PortEdge $PortEdge -Travail $Travail -Script $Script -Base $copie -Nom 'j3-requete' -Action $action -Attendre 'document.querySelector(".req-jeux:not([hidden]) .grille")'

# Deuxième image pendant une lecture réelle. La première grille précède le calcul long.
$enCours=@'
(async()=>{
  const attendre=async test=>{
    for(let i=0;i<200;i++){
      if(test())return;
      await new Promise(ok=>setTimeout(ok,40));
    }
    throw Error("Exécution ou coloration absente.");
  };
  const nouveau=[...document.querySelectorAll(".barre-outils button")].find(b=>b.textContent.trim()==="Nouvelle requête");
  for(let i=1;i<=3;i++){
    nouveau.click();
    await attendre(()=>document.querySelectorAll(".req-fenetre").length===i);
  }
  const zone=document.querySelector(".document-contenu:not([hidden]) .req-fenetre");
  const editeur=zone.querySelector("textarea");
  editeur.value=[
    "-- Répartition des clients par ville",
    "SELECT ville, COUNT(*) AS effectif, ROUND(AVG(id), 2) AS moyenne",
    "FROM clients",
    "WHERE ville <> 'Paris'",
    "GROUP BY ville",
    "ORDER BY effectif DESC;",
    "",
    "-- Calcul en cours sur la même connexion",
    "WITH RECURSIVE suite(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM suite WHERE n < 100000000)",
    "SELECT SUM(n) FROM suite;"
  ].join("\n");
  editeur.dispatchEvent(new Event("input",{bubbles:true}));
  document.dispatchEvent(new KeyboardEvent("keydown",{key:"F5",cancelable:true,bubbles:true}));
  await attendre(()=>zone.querySelector(".sql-mot") && zone.querySelector(".sql-gouttiere").textContent.includes("10")
    && zone.querySelector(".req-execution .rotation-sql") && document.querySelector(".onglet-doc.actif .rotation-sql")
    && zone.querySelector(".grille tbody td.num"));
  await new Promise(ok=>setTimeout(ok,400));
})()
'@
& "$PSScriptRoot\Capturer.ps1" -Port $Port -PortEdge $PortEdge -Travail $Travail -Script $Script -Base $copie -Nom 'j4-requete' -Action $enCours -Attendre 'document.querySelector(".req-execution .rotation-sql")'

# Menu de table et éditeur lié à une vue, sur la même copie en lecture seule.
$menu=@'
(()=>{
  const cible=[...document.querySelectorAll(".arbre .noeud-nom")].find(n=>n.textContent==="clients").parentNode;
  const rect=cible.getBoundingClientRect();
  cible.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true,clientX:rect.right-36,clientY:rect.top}));
  const menu=document.getElementById("menu-modules");
  const scripts=[...menu.querySelectorAll("button")].find(b=>b.textContent==="Générer un script");
  scripts.focus();
  scripts.dispatchEvent(new KeyboardEvent("keydown",{key:"ArrowRight",bubbles:true,cancelable:true}));
  if (document.activeElement.textContent!=="CREATE") throw Error("Le sous-menu n’a pas reçu le focus.");
})()
'@
& "$PSScriptRoot\Capturer.ps1" -Base $copie -Port $Port -PortEdge $PortEdge -Travail $Travail -Script $Script -Nom 'j4-menu-table' -Action $menu -Attendre 'document.querySelectorAll("#sous-menu-modules button").length===6'

$vue=@'
(async()=>{
  const cible=[...document.querySelectorAll(".arbre .noeud-nom")].find(n=>n.textContent==="v_commandes_detail").parentNode;
  cible.dispatchEvent(new KeyboardEvent("keydown",{key:"F10",shiftKey:true,bubbles:true,cancelable:true}));
  const choisir=nom=>[...document.querySelectorAll("button")].find(b=>b.textContent===nom);
  choisir("Modifier la vue…").click();
  for(let i=0;i<200;i++){
    if(choisir("Tester le SELECT")){
      if(!choisir("Enregistrer la vue").disabled) throw Error("Écriture proposée en lecture seule.");
      choisir("Tester le SELECT").click();
      return;
    }
    await new Promise(ok=>setTimeout(ok,40));
  }
  throw Error("La définition de la vue n’a pas été ouverte.");
})()
'@
& "$PSScriptRoot\Capturer.ps1" -Base $copie -Port $Port -PortEdge $PortEdge -Travail $Travail -Script $Script -Nom 'j4-modifier-vue' -Action $vue -Attendre 'document.querySelector(".sql-mot") && document.querySelector(".sql-gouttiere") && document.querySelector(".req-jeux .grille td") && !document.querySelector(".req-execution")'
