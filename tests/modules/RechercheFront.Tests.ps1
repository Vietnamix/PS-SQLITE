BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Document de recherche dans le schéma, DOM simulé' {
    It 'ouvre le document, interroge la route, surligne, navigue au clavier et copie' {
        $ressources = [ordered]@{}
        foreach ($route in '/textes.js','/registre.js','/editeur-sql.js','/textes/recherche.js','/modules/recherche.js') {
            $ressources[$route] = $fichiers[$route].Texte
        }
        $json = Join-Path $TestDrive 'recherche.json'
        $fichier = Join-Path $TestDrive 'recherche.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test = @'
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const ressources = JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
const h = (tag,props,...enfants)=>({tag,props:props||{},enfants});
const focalises = [], copies = [], menus = [], ancres = [];
const element = id=>({id,focus(){ focalises.push(id); },scrollIntoView(){}});
const document = {getElementById:id=>element(id),addEventListener(){},removeEventListener(){},execCommand(){ return false; }};
const bac = vm.createContext({document,preact:{h,Component:class {}},setTimeout:fn=>fn(),
  navigator:{clipboard:{writeText:async texte=>{ copies.push(texte); }}},
  PSMenu:{afficher:(e,actions)=>{ menus.push(actions); ancres.push(e.currentTarget?.id); }},getSelection:()=>({toString:()=>""})});
for (const [route,texte] of Object.entries(ressources)) vm.runInContext(texte,bac,{filename:route});
const lire = code=>vm.runInContext(code,bac);
const tour = ()=>new Promise(ok=>setImmediate(ok));
const enfants = n=>!n || typeof n!=="object" ? [] : (n.enfants||[]).flat(Infinity).filter(x=>x!=null && x!==false);
const tous = n=>enfants(n).flatMap(e=>[e,...tous(e)]);
const texte = n=>n==null || n===false ? "" : typeof n!=="object" ? String(n) : enfants(n).map(texte).join("");
const classe = (n,c)=>tous(n).filter(x=>typeof x==="object" && String(x.props?.class||"").split(" ").includes(c));
const touche = (key,options={})=>({key,preventDefault(){ this.empeche=true; },stopPropagation(){},currentTarget:{},...options});

const sqlVue = "CREATE VIEW v_montants AS\n  SELECT 'texte ' || montant AS m, /* début\n  montant en commentaire */ montant\n  FROM commandes;";
const longue = "CREATE INDEX ix AS "+"x".repeat(300)+" montant "+"y".repeat(300);
function reponse(n=2) {
  const objets = [
    {schema:"main",type:"table",nom:"commandes",table:"commandes",sql:"CREATE TABLE commandes(id, montant REAL)",nombre:2,partiel:false,
      occurrences:[{lieu:"colonne",colonne:"montant",debut:0,fin:7},{lieu:"sql",debut:27,fin:34,ligne:1}]},
    {schema:"temp",type:"view",nom:"v_montants",table:"v_montants",sql:sqlVue,nombre:6,partiel:false,
      occurrences:[{lieu:"nom",debut:2,fin:9},{lieu:"sql",debut:14,fin:21,ligne:1},{lieu:"sql",debut:sqlVue.indexOf("|| montant")+3,fin:sqlVue.indexOf("|| montant")+10,ligne:2},
        {lieu:"sql",debut:sqlVue.indexOf("  montant en")+2,fin:sqlVue.indexOf("  montant en")+9,ligne:3},
        {lieu:"sql",debut:sqlVue.lastIndexOf("montant"),fin:sqlVue.lastIndexOf("montant")+7,ligne:3},
        {lieu:"sql",debut:sqlVue.indexOf("commandes"),fin:sqlVue.indexOf("commandes")+9,ligne:4}]},
    {schema:"arch",type:"index",nom:"ix",table:"t",sql:longue,nombre:1,partiel:false,
      occurrences:[{lieu:"sql",debut:longue.indexOf("montant"),fin:longue.indexOf("montant")+7,ligne:1}]}];
  for (let i=objets.length;i<n;i++) objets.push({schema:"main",type:"trigger",nom:"g"+i,table:"t",sql:null,nombre:1,partiel:false,
    occurrences:[{lieu:"nom",debut:0,fin:1}]});
  return {objets,total:objets.reduce((s,o)=>s+o.nombre,0),objetsTrouves:objets.length,parcourus:2000,
    schemas:["main","temp","arch"],tronque:false,avertissements:[],dureeMs:42};
}

async function verifier() {
  const [id,definition] = lire("PSModules.modules()").find(([id])=>id==="recherche");
  assert.equal(id,"recherche");
  const t = lire('PSModules.textes("recherche")');
  const session = {id:"s1",nom:"ventes.sqlite",lectureSeule:true};
  // Barre d'outils : visible avec une base active ; menu du nœud de base seulement.
  const bouton = definition.barreOutils[0];
  assert.equal(bouton.libelle,"Rechercher dans le schéma");
  assert.equal(bouton.visible({session}),true);
  assert.equal(bouton.visible({session:null}),false);
  assert.equal(bouton.desactive({disponible:()=>false}),true);
  assert.equal(bouton.raccourci,undefined);
  const menu = definition.menuContextuel[0];
  assert.equal(menu.libelle,"Rechercher dans le schéma…");
  assert.equal(menu.visible({session,objet:null}),true);
  assert.equal(menu.visible({session,objet:{nom:"t",type:"table"}}),false);
  let ouverture;
  menu.executer({session,ouvrirDocument:(type,options)=>{ ouverture={type,options}; return 7; }});
  assert.equal(ouverture.type,"recherche");
  assert.equal(ouverture.options.titre,"Recherche · ventes.sqlite");
  assert.equal(ouverture.options.objet,null);
  assert.deepEqual(focalises,["rs-texte-s1"]);
  const d = ouverture.options.donnees;

  const appels = [];
  let rendus = 0, reponseSuivante = reponse(), erreur = null;
  const contexte = {h,session,actualiserDocument:()=>{ rendus++; },api:async (route,corps)=>{
    appels.push({route,corps});
    if (erreur) throw erreur;
    return reponseSuivante;
  }};
  const rendre = ()=>definition.onglets.recherche.rendre({contexte,donnees:d});
  let vue = rendre();
  const saisie = ()=>classe(vue,"rs-texte")[0];
  // Le premier rendu donne le focus au champ.
  const champ = element("champ");
  saisie().props.ref(champ);
  assert.equal(focalises.at(-1),"champ");
  assert.equal(d.focus,null);

  // Texte vide ou filtres vides : message, aucune requête.
  saisie().props.onKeyDown(touche("Enter"));
  await tour();
  assert.equal(d.erreur,t.vide);
  assert.equal(appels.length,0);
  saisie().props.onInput({currentTarget:{value:"montant"}});
  d.types.clear();
  saisie().props.onKeyDown(touche("Enter"));
  assert.equal(d.erreur,t.aucunType);
  d.types.add("table").add("view").add("index").add("trigger");

  // Recherche : corps de la requête, bilan, total dans la barre d'état.
  saisie().props.onKeyDown(touche("Enter"));
  assert.equal(d.enCours,true);
  assert.equal(definition.onglets.recherche.etat(d).execution,t.enCours);
  await tour();
  assert.equal(appels.length,1);
  assert.equal(appels[0].route,"modules/recherche");
  assert.deepEqual(JSON.parse(JSON.stringify(appels[0].corps)),{id:"s1",texte:"montant",casse:false,accents:false,motEntier:false,
    expression:false,types:["table","view","index","trigger"],lieux:["nom","colonne","sql"]});
  assert.equal(d.enCours,false);
  assert.equal(d.erreur,null);
  vue = rendre();
  assert.match(texte(classe(vue,"rs-bilan")[0]),/^9 occurrences dans 3 objets · 2 000 objets parcourus · Schémas : main, temp, arch · 42 ms$/);
  const etat = definition.onglets.recherche.etat(d);
  assert.equal(etat.statut,"9 occurrences");
  assert.equal(etat.duree,42);

  // Résultats groupés par objet : type, schéma, nombre, colonne et extraits surlignés.
  const rangees = classe(vue,"rs-objet");
  assert.equal(rangees.length,3);
  assert.equal(classe(vue,"rs-liste")[0].props.role,"listbox");
  assert.deepEqual(rangees.map(r=>texte(classe(r,"rs-type")[0])),["table","vue","index"]);
  assert.deepEqual(rangees.map(r=>texte(classe(r,"rs-schema")[0])),["main","temp","arch"]);
  assert.equal(texte(classe(rangees[0],"rs-nombre")[0]),"2 occurrences");
  assert.equal(texte(classe(rangees[2],"rs-nombre")[0]),"1 occurrence");
  assert.equal(texte(classe(rangees[2],"rs-ligne-objet")[0]).includes("sur t"),true);
  const marques = r=>tous(r).filter(x=>x.tag==="mark").map(texte);
  assert.deepEqual(marques(classe(rangees[0],"rs-colonnes")[0]),["montant"]);
  assert.deepEqual(marques(classe(rangees[0],"rs-extrait")[0]),["montant"]);
  assert.deepEqual(marques(classe(rangees[1],"rs-nom")[0]),["montant"]);
  assert.equal(texte(classe(rangees[1],"rs-nom")[0]),"v_montants");
  // Vue : trois lignes visibles sur quatre, numérotées ; la ligne 3 commence dans un commentaire.
  const extrait = classe(rangees[1],"rs-extrait")[0];
  assert.deepEqual(classe(extrait,"sql-numero").map(texte),["1","2","3"]);
  const ligne3 = classe(extrait,"sql-ligne")[2];
  const marque3 = tous(ligne3).filter(x=>x.tag==="mark");
  assert.equal(marque3.length,2);
  assert.equal(marque3[0].enfants[0].props.class,"sql-commentaire");
  assert.equal(marque3[1].enfants[0].props.class,"sql-identifiant");
  assert.deepEqual(classe(classe(extrait,"sql-ligne")[1],"sql-chaine").map(texte),["'texte '"]);
  const suite = classe(rangees[1],"rs-suite")[0];
  assert.equal(texte(suite),t.toutes+" (+1)");
  // Ligne longue : fenêtre autour de l'occurrence, coupures signalées.
  const ligneLongue = classe(rangees[2],"sql-ligne")[0];
  assert.equal(classe(ligneLongue,"rs-coupe").length,2);
  assert.ok(texte(ligneLongue).length<200);
  assert.deepEqual(marques(ligneLongue),["montant"]);

  // Clavier : Bas, Fin, Début, focus de la rangée active, Espace pour déplier.
  const liste = ()=>classe(rendre(),"rs-liste")[0];
  let e = touche("ArrowDown");
  liste().props.onKeyDown(e);
  assert.equal(e.empeche,true);
  assert.equal(d.actif,1);
  vue = rendre();
  const active = classe(vue,"rs-objet")[1];
  assert.equal(active.props.tabIndex,0);
  assert.equal(active.props["aria-selected"],"true");
  assert.equal(classe(vue,"rs-objet")[0].props.tabIndex,-1);
  active.props.ref(element("rangee-1"));
  assert.equal(focalises.at(-1),"rangee-1");
  liste().props.onKeyDown(touche("End"));
  assert.equal(d.actif,2);
  liste().props.onKeyDown(touche("Home"));
  assert.equal(d.actif,0);
  liste().props.onKeyDown(touche("ArrowUp"));
  assert.equal(d.actif,0);
  liste().props.onKeyDown(touche("ArrowDown"));
  liste().props.onKeyDown(touche(" "));
  assert.equal(d.ouverts.has(1),true);
  vue = rendre();
  assert.deepEqual(classe(classe(vue,"rs-objet")[1],"sql-numero").map(texte),["1","2","3","4"]);
  assert.equal(texte(classe(classe(vue,"rs-objet")[1],"rs-suite")[0]),t.moins);

  // Copier le nom et le SQL : boutons, Ctrl+C, Ctrl+Maj+C et menu contextuel.
  liste().props.onKeyDown(touche("c",{ctrlKey:true}));
  await tour();
  assert.deepEqual(copies,["v_montants"]);
  assert.equal(d.annonce,t.nomCopie+" : v_montants");
  liste().props.onKeyDown(touche("C",{ctrlKey:true,shiftKey:true}));
  await tour();
  assert.equal(copies.at(-1),sqlVue);
  vue = rendre();
  const [copierNom,copierSql] = tous(classe(vue,"rs-actions")[0]).filter(x=>x.tag==="button");
  assert.equal(texte(copierNom),"Copier le nom");
  assert.equal(texte(copierSql),"Copier le SQL");
  liste().props.onKeyDown(touche("Home"));
  rendre();
  tous(classe(rendre(),"rs-actions")[0]).filter(x=>x.tag==="button")[1].props.onClick();
  await tour();
  assert.equal(copies.at(-1),"CREATE TABLE commandes(id, montant REAL)");
  liste().props.onKeyDown(touche("F10",{shiftKey:true}));
  assert.equal(menus.length,1);
  assert.deepEqual(ancres,["rs-objet-s1-0"]);
  assert.deepEqual(Array.from(menus[0],a=>a.libelle),["Copier le nom (Ctrl+C)","Copier le SQL (Ctrl+Maj+C)"]);
  menus[0][0].executer();
  await tour();
  assert.equal(copies.at(-1),"commandes");
  // Un texte choisi à la souris garde la copie native.
  bac.getSelection = ()=>({toString:()=>"montant"});
  e = touche("c",{ctrlKey:true});
  liste().props.onKeyDown(e);
  assert.equal(e.empeche,undefined);
  bac.getSelection = ()=>({toString:()=>""});
  // Échap rend le focus au champ.
  liste().props.onKeyDown(touche("Escape"));
  assert.equal(d.focus,"saisie");

  // Sans point d'extension du socle, le clic choisit le résultat sans erreur ; avec lui, il sélectionne.
  classe(rendre(),"rs-objet")[2].props.onClick();
  assert.equal(d.actif,2);
  assert.match(classe(rendre(),"rs-objet")[2].props.title,/n’est pas disponible/);
  const selections = [];
  contexte.selectionnerObjet = o=>selections.push(o);
  classe(rendre(),"rs-objet")[1].props.onClick();
  assert.deepEqual(JSON.parse(JSON.stringify(selections)),[{schema:"temp",type:"view",nom:"v_montants",table:"v_montants"}]);
  liste().props.onKeyDown(touche("Enter"));
  assert.equal(selections.length,2);
  delete contexte.selectionnerObjet;

  // Changer une option relance la recherche.
  const casse = tous(rendre()).find(x=>x.tag==="input" && x.props.type==="checkbox");
  casse.props.onChange({currentTarget:{checked:true}});
  await tour();
  assert.equal(appels.length,2);
  assert.equal(appels[1].corps.casse,true);

  // Erreur du serveur : bandeau, résultats retirés.
  erreur = Error("Expression régulière invalide : motif");
  saisie().props.onKeyDown(touche("Enter"));
  await tour();
  vue = rendre();
  assert.equal(texte(classe(vue,"bandeau-erreur")[0]),"Expression régulière invalide : motif");
  assert.equal(classe(vue,"rs-objet").length,0);
  erreur = null;

  // Une réponse en retard est ignorée.
  let liberer;
  contexte.api = (route,corps)=>new Promise(ok=>{ appels.push({route,corps}); liberer ??= ok; if (corps.texte==="récent") ok({...reponse(),total:1}); });
  saisie().props.onInput({currentTarget:{value:"ancien"}});
  saisie().props.onKeyDown(touche("Enter"));
  saisie().props.onInput({currentTarget:{value:"récent"}});
  saisie().props.onKeyDown(touche("Enter"));
  await tour();
  liberer({...reponse(),total:99});
  await tour();
  assert.equal(d.resultat.total,1);

  // Pagination : 200 rangées, la flèche Bas au bout charge la page suivante.
  contexte.api = async ()=>reponse(450);
  saisie().props.onKeyDown(touche("Enter"));
  await tour();
  vue = rendre();
  assert.equal(classe(vue,"rs-objet").length,200);
  assert.match(texte(classe(vue,"rs-plus")[0]),/\(250\)$/);
  liste().props.onKeyDown(touche("End"));
  assert.equal(d.actif,199);
  liste().props.onKeyDown(touche("ArrowDown"));
  assert.equal(d.actif,200);
  assert.equal(classe(rendre(),"rs-objet").length,400);
  // Un déclencheur sans SQL : bouton désactivé et annonce.
  assert.equal(tous(classe(rendre(),"rs-actions")[0]).filter(x=>x.tag==="button")[1].props.disabled,true);
  liste().props.onKeyDown(touche("c",{ctrlKey:true,shiftKey:true}));
  await tour();
  assert.equal(d.annonce,t.sansSql);
  assert.ok(rendus>10);
}
verifier().catch(e=>{ console.error(e); process.exitCode=1; });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie = & node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }
}
