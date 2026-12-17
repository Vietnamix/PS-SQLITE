#requires -Version 5.1
param(
    [string]$Script="$PSScriptRoot\..\.travail\j4-concepteur\PS-SQLITE.ps1",
    [ValidatePattern('^j2-[\p{L}\p{Nd}_-]+$')][string]$Nom='j2-concepteur',
    [switch]$Sombre,
    [string]$Travail="$PSScriptRoot\..\.travail\j4-concepteur"
)
$ErrorActionPreference = 'Stop'
$travail = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Travail)).FullName
$action = @"
(async () => {
  const trouver = (zone, nom) => [...zone.querySelectorAll("button")].find(b => b.textContent.trim() === nom);
  const attendre = async (test, message) => {
    for (let i=0; i<160; i++) {
      const rep = test();
      if (rep) return rep;
      await new Promise(ok => setTimeout(ok,35));
    }
    throw Error(message);
  };
  const doc = () => document.querySelector(".document-contenu:not([hidden]) .j2-concepteur");
  const cliquer = (zone, nom) => {
    const bouton = trouver(zone,nom);
    if (!bouton || bouton.disabled) throw Error("Bouton indisponible : " + nom);
    bouton.click();
  };
  const changer = (zone, libelle, valeur) => {
    const champ = zone.querySelector('select[aria-label="' + libelle + '"]');
    champ.value = valeur;
    champ.dispatchEvent(new Event("change",{bubbles:true}));
  };
  cliquer(document.querySelector(".barre-outils"),"Concepteur de requête");
  const j2 = await attendre(doc,"Concepteur absent.");
  changer(j2,"Choisir une table","clients");
  await attendre(() => !trouver(j2,"Ajouter une table").disabled,"Table clients indisponible.");
  cliquer(j2,"Ajouter une table");
  await attendre(() => j2.querySelectorAll(".j2-table").length === 1,"Carte clients absente.");

  const commandes = [...document.querySelectorAll(".arbre button")].find(b =>
    b.querySelector(".noeud-nom")?.textContent === "commandes");
  if (!commandes) throw Error("Table commandes absente de l’explorateur.");
  const glisser = new DataTransfer();
  commandes.dispatchEvent(new DragEvent("dragstart",{bubbles:true,dataTransfer:glisser}));
  const plateau = j2.querySelector(".j2-plateau");
  const bord = plateau.getBoundingClientRect();
  plateau.dispatchEvent(new DragEvent("drop",{bubbles:true,cancelable:true,dataTransfer:glisser,
    clientX:bord.left + 406,clientY:bord.top + 34}));
  await attendre(() => j2.querySelectorAll(".j2-table").length === 2,"Dépôt de commandes manquant.");
  changer(j2,"Choisir une table","lignes_commande");
  await attendre(() => j2.querySelector('select[aria-label="Choisir une table"]').value === "lignes_commande","Table de lignes indisponible.");
  cliquer(j2,"Ajouter une table");

  const prefixe = "Proposition · ";
  const valider = async (libelle, type) => {
    const proposition = await attendre(() => trouver(j2,prefixe + libelle),"Proposition absente : " + libelle);
    proposition.click();
    const edition = await attendre(() => j2.querySelector(".j2-edition-lien"),"Éditeur de jointure absent.");
    const radio = await attendre(() => edition.querySelector('input[type="radio"][value="' + type + '"]:enabled'),
      "Type de jointure absent.");
    radio.click();
    await attendre(() => radio.checked && radio.closest(".j2-actif"),"Type de jointure incorrect.");
    cliquer(edition,"Valider");
    await attendre(() => !j2.querySelector(".j2-edition-lien"),"Jointure encore en modification.");
  };
  await valider("clients INNER commandes","LEFT");
  await valider("commandes INNER lignes_commande","FULL");
  for (const nom of ["clients.nom","commandes.numero","lignes_commande.quantite"]) {
    const champ = j2.querySelector('input[aria-label="Afficher la colonne ' + nom + '"]');
    champ.click();
  }
  await attendre(() => j2.querySelector("textarea").value.includes('"lignes_commande"."quantite"'),
    "Le SQL ne contient pas la projection.");
  if (!j2.querySelector("textarea").value.includes("LEFT JOIN")) throw Error("Jointure LEFT absente du SQL.");
  document.dispatchEvent(new KeyboardEvent("keydown",{key:"F5",bubbles:true,cancelable:true}));
  await attendre(() => j2.querySelector(".grille tbody td.num"),"Aucun résultat après F5.");

  commandes.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}));
  cliquer(document.querySelector("#menu-modules"),"Ouvrir dans le concepteur de requête");
  await attendre(() => doc() !== j2 && doc()?.querySelector(".j2-poignee")?.textContent === "commandes",
    "Le menu contextuel n’a pas préposé la table.");
  const onglets = [...document.querySelectorAll(".onglets-docs button")].filter(b =>
    b.textContent.trim() === "Concepteur de requête");
  onglets[0].click();
  await attendre(() => doc() === j2,"Retour au premier concepteur impossible.");
  if ($($Sombre.IsPresent.ToString().ToLowerInvariant())) document.documentElement.dataset.theme = "sombre";
  const traits = j2.querySelectorAll(".j2-trait");
  if (traits.length !== 2 || j2.querySelectorAll(".j2-trait polygon").length !== 3)
    throw Error("Flèches de jointure incorrectes.");
  const rect = traits[0].querySelector(".j2-etiquette").getBoundingClientRect();
  const cible = document.elementFromPoint(rect.x+rect.width/2,rect.y+rect.height/2);
  if (cible.closest(".j2-trait") !== traits[0]) throw Error("Le trait de jointure est inaccessible.");
  cible.dispatchEvent(new MouseEvent("click",{bubbles:true}));
  await attendre(() => traits[0].classList.contains("j2-selection"),"Trait non sélectionné.");
  if (document.activeElement !== traits[0]) throw Error("Le trait ne reçoit pas le focus.");
  if (__SELECTEUR__) {
    cliquer(j2,"Modifier");
    const dialogue = await attendre(() => j2.querySelector(".j2-edition-lien[open]"),"Sélecteur fermé.");
    if (dialogue.querySelectorAll(".j2-venn").length !== 7) throw Error("Diagrammes incomplets.");
    cliquer(dialogue,"Compter");
    await attendre(() => dialogue.querySelectorAll(".j2-bilan strong").length === 3,"Comptage absent.");
  }
  await new Promise(ok => requestAnimationFrame(() => requestAnimationFrame(ok)));
})()
"@
$actionFichier = Join-Path $travail ('j2-action-'+[guid]::NewGuid().ToString('N')+'.js')
try {
    foreach ($selecteur in $false,$true) {
        $vue = if ($selecteur) { "$Nom-selecteur" } else { $Nom }
        $code = $action.Replace('__SELECTEUR__',$selecteur.ToString().ToLowerInvariant())
        [IO.File]::WriteAllText($actionFichier,$code,[Text.UTF8Encoding]::new($false))
        $options = @{Port=8787;PortEdge=8788;Script=$Script;Travail=$travail;Nom=$vue;FichierAction=$actionFichier}
        & "$PSScriptRoot\Capturer.ps1" @options
    }
} finally {
    if ([IO.File]::Exists($actionFichier)) { [IO.File]::Delete($actionFichier) }
}
