#requires -Version 5.1
param(
    [string]$Travail="$PSScriptRoot\..\.travail\j3-requete",
    [string]$Script="$Travail\PS-SQLITE.ps1",
    [ValidateRange(8781,8784)][int]$Port=8783,
    [ValidateRange(8781,8784)][int]$PortEdge=8784
)
$ErrorActionPreference='Stop'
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
    document.querySelector(".barre-etat.etat-transaction"),"Résultats ou état de transaction absents.");
  bouton(fenetre,"Messages").click();
  if (fenetre.querySelectorAll(".req-messages li").length!==3 || fenetre.querySelector(".req-echec"))
    throw Error("Bilan inattendu.");
  bouton(fenetre,"Résultats").click();
})()
'@
& "$PSScriptRoot\Capturer.ps1" -Port $Port -PortEdge $PortEdge -Travail $Travail -Script $Script -Nom 'j3-requete' -Action $action -Attendre 'document.querySelector(".req-jeux:not([hidden]) .grille")'
