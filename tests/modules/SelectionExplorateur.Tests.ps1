BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe "Sélection d’un objet dans l’explorateur par un module" {
    It 'révèle les objets et prend en charge les commandes du clavier, de la souris et de la recherche' {
        $ressources = [ordered]@{}
        foreach ($route in '/textes.js','/registre.js','/textes/recherche.js','/modules/recherche.js','/application.js') {
            $ressources[$route] = $fichiers[$route].Texte
        }
        $json = Join-Path $TestDrive 'explorateur.json'
        $fichier = Join-Path $TestDrive 'explorateur.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test = @'
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const ressources = JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
const table = {type:"table",nom:'Ventes : "été" [2026]',colonnes:[]};
const vue = {type:"view",nom:"Bilan",colonnes:[]};
const virtuelle = {type:"table",nom:"Textes",colonnes:[]};
const auxiliaire = {type:"table",nom:"Textes_data",colonnes:[]};
const index = {type:"index",nom:"Montants",table:table.nom};
const declencheur = {type:"trigger",nom:"Journal",table:table.nom};
const indexB = {type:"index",nom:index.nom,table:"Autre"};
const appels = [], defilements = [];
let lectures = 0, arbre;
const h = (tag,props,...enfants)=>({tag,props:props||{},enfants});
const noeuds = n=>Array.isArray(n) ? n.flatMap(noeuds) : n?.tag ? [n,...noeuds(n.enfants)] : [];
const classe = (n,c)=>String(n.props.class||"").split(" ").includes(c);
const trouver = predicat=>noeuds(arbre).find(predicat);
const cle = o=>o.type+":"+o.nom;
const cible = o=>({schema:"main",type:o.type,nom:o.nom,table:o.table});
const ligne = o=>trouver(n=>n.props["data-objet"]===cle(o));
const dossier = nom=>trouver(n=>n.props["data-cle"]===nom);
const element = n=>n.element ??= {
  dataset:{cle:n.props["data-cle"],defaut:n.props["data-defaut"],objet:n.props["data-objet"]},
  disabled:n.props.disabled,style:{},offsetHeight:0,offsetWidth:0,
  getAttribute:nom=>n.props[nom],
  getBoundingClientRect:()=>({left:0,bottom:0}),
  focus(options) { document.activeElement=this; this.optionsFocus=options; },
  scrollIntoView(options) { defilements.push({objet:this.dataset.objet,...options}); },
  click() { return n.props.onClick(touche("Click",{currentTarget:this})); },
  querySelectorAll:selecteur=>selecteur==="button" ? noeuds(n).filter(x=>x.tag==="button").map(element) : lignes()
};
const lignes = ()=>noeuds(arbre).filter(n=>classe(n,"noeud-ligne")).map(element);
const racine = {querySelectorAll:selecteur=>selecteur===".noeud-ligne[data-objet]" ? lignes().filter(e=>e.dataset.objet) : []};
const document = {
  getElementById(id) {
    if (id==="racine") return racine;
    const n = trouver(n=>n.props.id===id);
    return n ? element(n) : null;
  },
  addEventListener() {}
};
const touche = (key,options={})=>({key,preventDefault(){ this.empeche=true; },stopPropagation(){},...options});
let livrerComplementsB;
const complementsB = new Promise(ok=>{ livrerComplementsB=ok; });
const resultats = [table,vue,index,declencheur].map(o=>({...cible(o),sql:null,nombre:1,
  occurrences:[{lieu:"nom",debut:0,fin:1}]}));
const routes = new Map([
  ["/api/presence",{}],
  ["/api/capacites",{sqlite:"3.43",dossier:"D:\\"}],
  ["/api/sessions",[{id:"a",nom:"Première",chemin:"a.sqlite"},{id:"b",nom:"Seconde",chemin:"b.sqlite"}]],
  ["/api/schema?id=a",[table,vue,virtuelle,auxiliaire]],
  ["/api/schema?id=b",[{type:"table",nom:"Autre",colonnes:[]}]],
  ["/api/schema/complements?id=a",{index:[index],declencheurs:[declencheur],
    virtuelles:[{nom:virtuelle.nom,module:"fts5",auxiliaires:[auxiliaire.nom]}]}],
  ["/api/schema/complements?id=b",complementsB],
  ["/api/schema/objet?id=a&nom="+encodeURIComponent(table.nom),{type:"table",colonnes:[],
    cles:{primaire:[],etrangeres:[]},contraintes:[],index:[index],declencheurs:[declencheur]}],
  ["/api/schema/objet?id=a&nom="+virtuelle.nom,{type:"table",colonnes:[],
    cles:{primaire:[],etrangeres:[]},index:[],declencheurs:[]}],
  ["/api/modules/recherche",{objets:resultats,total:4,objetsTrouves:4,parcourus:6,schemas:["main"],dureeMs:1}]
]);
const bac = vm.createContext({document,window:{setInterval(){}},location:{host:"localhost"},Grille:null,
  localStorage:{},innerWidth:1000,innerHeight:800,preact:{h,render:app=>{ arbre=app; }},
  htm:{bind:()=>()=>null},setTimeout,requestAnimationFrame:fn=>fn(),
  lirePremieres:()=>{ lectures++; },
  async fetch(route) {
    appels.push(route);
    assert.ok(routes.has(route),"Route inattendue "+route);
    return {ok:true,json:async()=>await routes.get(route)};
  }
});
const evaluer = texte=>vm.runInContext(texte,bac);
const tour = ()=>new Promise(ok=>setImmediate(ok));
for (const [route,source] of Object.entries(ressources)) {
  vm.runInContext(source,bac,{filename:route});
}
evaluer(`PSModules.enregistrer("lecture",{
  menuContextuel:[{libelle:"Premières lignes",premieresLignes:true,
    visible:c=>["table","view"].includes(c.objet?.type),executer:lirePremieres}],
  barreOutils:[{libelle:"Premières lignes",premieresLignes:true,executer:c=>{ if (c.objet) lirePremieres(); }}]
})`);

function verifierFocus(o) {
  assert.equal(ligne(o).props["aria-selected"],"true");
  assert.equal(document.activeElement,element(ligne(o)));
  assert.equal(document.activeElement.optionsFocus.preventScroll,true);
  assert.deepEqual(defilements.at(-1),{objet:cle(o),block:"nearest"});
}

async function verifier() {
  await tour();
  const contexte = evaluer('contexteModule("lecture",{session:sessions[0]})');
  for (const [objet,categorie] of [[table,"tables"],[vue,"vues"],[virtuelle,"virtuelles"],
    [index,"index"],[declencheur,"declencheurs"]]) {
    const nom = "a|dossier:"+categorie;
    if (dossier(nom).props["aria-expanded"]==="true") await dossier(nom).props.onClick();
    assert.equal(dossier(nom).props["aria-expanded"],"false");
    assert.equal(ligne(objet),undefined);
    assert.equal(await contexte.selectionnerObjet(cible(objet)),true);
    assert.equal(dossier(nom).props["aria-expanded"],"true");
    verifierFocus(objet);
  }
  const dernier = document.activeElement;
  assert.equal(await contexte.selectionnerObjet({...cible(table),nom:"absent"}),false);
  assert.equal(await contexte.selectionnerObjet({...cible(index),table:"Autre"}),false);
  for (const schema of ["temp","annexe",undefined])
    assert.equal(await contexte.selectionnerObjet({...cible(vue),schema}),false);
  assert.equal(document.activeElement,dernier);
  assert.equal(ligne(declencheur).props["aria-selected"],"true");

  const champFiltre = ()=>trouver(n=>n.props.type==="search");
  champFiltre().props.onInput({currentTarget:{value:"Bilan"}});
  assert.equal(ligne(table),undefined);
  assert.equal(await contexte.selectionnerObjet(cible(table)),true);
  verifierFocus(table);
  assert.equal(champFiltre().props.value,"");
  assert.equal(lectures,0);
  assert.ok(appels.every(r=>!r.startsWith("/api/schema/objet")));
  assert.equal(await contexte.selectionnerObjet(cible(auxiliaire)),true);
  verifierFocus(auxiliaire);

  // Clic, flèches et activation native du bouton au clavier.
  await element(ligne(index)).click();
  assert.equal(ligne(index).tag,"button");
  assert.equal(ligne(index).props["aria-selected"],"true");
  element(ligne(index)).focus();
  const arbreClavier = trouver(n=>n.props.role==="tree").props.onKeyDown;
  const bas = touche("ArrowDown",{currentTarget:{querySelectorAll:lignes}});
  arbreClavier(bas);
  assert.equal(bas.empeche,true);
  assert.equal(document.activeElement.dataset.cle,"a|dossier:declencheurs");
  arbreClavier(bas);
  assert.equal(document.activeElement,element(ligne(declencheur)));
  await document.activeElement.click();
  assert.equal(ligne(declencheur).tag,"button");
  assert.equal(ligne(declencheur).props["aria-selected"],"true");
  assert.equal(ligne(index).props["aria-selected"],undefined);
  assert.equal(lectures,0);
  await contexte.actualiserSchema();
  await tour();
  assert.equal(ligne(declencheur).props["aria-selected"],"true");

  // La recherche appelle le vrai contexte par les quatre commandes.
  evaluer('PSModules.modules().find(([id])=>id==="recherche")[1].barreOutils[0].executer(contexteModule("recherche"))');
  const rendreRecherche = ()=>evaluer('documents[0].definition.rendre({contexte:contexteModule("recherche"),donnees:documents[0].donnees})');
  const recherche = predicat=>noeuds(rendreRecherche()).find(predicat);
  const champ = recherche(n=>n.props.id==="rs-texte-a");
  champ.props.onInput({currentTarget:{value:"x"}});
  champ.props.onKeyDown(touche("Enter"));
  await tour();
  const rangee = i=>recherche(n=>n.props.id==="rs-objet-a-"+i);
  rangee(0).props.onClick();
  await tour();
  verifierFocus(table);
  const liste = ()=>recherche(n=>n.props.role==="listbox");
  liste().props.onKeyDown(touche("ArrowDown"));
  liste().props.onKeyDown(touche("Enter"));
  await tour();
  verifierFocus(vue);
  await contexte.selectionnerObjet(cible(table));
  const libelle = "Sélectionner dans l’explorateur";
  recherche(n=>n.tag==="button" && n.enfants.includes(libelle)).props.onClick();
  await tour();
  verifierFocus(vue);
  const ligneRecherche = rangee(3);
  ligneRecherche.props.onContextMenu(touche("ContextMenu",{type:"contextmenu",currentTarget:element(ligneRecherche)}));
  await element(trouver(n=>n.props.role==="menuitem" && n.props["aria-label"]===libelle)).click();
  await tour();
  verifierFocus(declencheur);
  assert.equal(lectures,0);

  const autre = evaluer('contexteModule("lecture",{session:sessions[1]})');
  const changement = autre.selectionnerObjet(cible(indexB));
  await tour();
  assert.equal(autre.estActive(),true);
  assert.equal(ligne(indexB),undefined);
  livrerComplementsB({index:[indexB]});
  assert.equal(await changement,true);
  verifierFocus(indexB);
  assert.equal(dossier("b|dossier:index").props["aria-expanded"],"true");
  assert.equal(await autre.selectionnerObjet(cible(table)),false);
  assert.equal(lectures,0);
}
verifier().catch(e=>{ console.error(e); process.exitCode=1; });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie = & node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }
}
