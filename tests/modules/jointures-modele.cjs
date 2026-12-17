"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const entree = JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
const {scenario,ressources} = entree;
const schema = entree.schema ?? JSON.parse(entree.schemaJson);
let textes;
global.PSModules = {definirTextes: (_id,libelles) => { textes = libelles; }, textes: () => textes};
const charge = chemin => ressources?.[chemin] ?? fs.readFileSync(__dirname+"/../../src/front"+chemin,"utf8");
vm.runInThisContext(charge("/textes/jointures.js"));
const chargeur = {exports:{}};
vm.runInThisContext("(function(module){"+charge("/modules/jointures.js")+"\n})")(chargeur);
const j = chargeur.exports;
const cap = {right:true,full:true};
const modele = (...noms) => noms.reduce((m,nom) => j.ajouterTable(m,nom,schema),j.nouveauModele());
const critere = (m,n,colonne,options = {}) => ({
  id:m.suivant++,table:m.tables[n].id,colonne,alias:"",sortie:true,tri:"",ordre:1,
  op:"",valeur:"",valeur2:"",combinaison:"AND",groupe:false,agregat:"",...options
});
function joindre(m,g,d,type) {
  const lien = m.liens.find(l => l.gauche === m.tables[g].id && l.droite === m.tables[d].id);
  assert.ok(lien);
  Object.assign(lien,{type,proposee:false});
  return lien;
}
function verifierVentes() {
  const m = modele("clients","commandes","lignes_commande");
  assert.throws(() => j.generer(m,schema,cap),/relier toutes les tables/);
  const lien = joindre(m,0,1,"LEFT");
  assert.deepEqual(lien.paires,[{gauche:"id",droite:"client_id"}]);
  joindre(m,1,2,"INNER");
  for (const type of ["INNER","LEFT","RIGHT","FULL"]) {
    lien.type = type;
    assert.ok(j.generer(m,schema,cap).sql.includes(type+" JOIN"));
  }
  assert.throws(() => j.generer(m,schema,{right:true,full:false}),/sonde/);
  lien.type = "LEFT";
  lien.gauche = m.tables[1].id;
  lien.droite = m.tables[0].id;
  lien.paires = [{gauche:"client_id",droite:"id"}];
  assert.match(j.generer(m,schema,{right:false,full:false}).sql,/FROM "main"\."commandes"/);
  Object.assign(lien,{type:"LEFT",gauche:m.tables[0].id,droite:m.tables[1].id,paires:[{gauche:"id",droite:"client_id"}]});
  m.tables[0].alias = 'cl"ient';
  m.criteres = [
    critere(m,0,"nom",{alias:'N"om'}),
    critere(m,1,"id",{tri:"ASC",ordre:1}),
    critere(m,2,"numero_ligne",{tri:"ASC",ordre:2}),
    critere(m,0,"ville",{sortie:false,op:"=",valeur:"Orléans"})
  ];
  const q = j.generer(m,schema,cap);
  assert.match(q.sql,/"cl""ient"\."nom" AS "N""om"/);
  assert.match(q.sql,/WHERE "cl""ient"\."ville" = \?/);
  assert.deepEqual(q.valeurs,["Orléans"]);
  const etat = {format:"PS-SQLITE-J2",version:1,modele:m,mode:"visuel",sql:"",parametres:"[]",
    plafond:1000,separateur:";",bom:true};
  assert.deepEqual(j.generer(j.lireEtat(JSON.stringify(etat),schema).modele,schema,cap),q);
  assert.equal(j.lireEtat(JSON.stringify({...etat,plafond:null}),schema).plafond,null);
  assert.throws(()=>j.lireEtat(JSON.stringify({...etat,plafond:0}),schema),/fichier/i);
  assert.deepEqual(j.lireFichierSql('-- PS-SQLITE J2 ["Orléans"]\r\n'+q.sql),q);
  return q;
}

function verifierAgregats() {
  const m = modele("commandes");
  const agr = ["COUNT","SUM","AVG","MIN","MAX"];
  m.criteres = [
    critere(m,0,"statut",{groupe:true,tri:"ASC",op:"IN",valeur:'["livree","payee"]'}),
    ...agr.map(agregat => critere(m,0,"total_ttc",{agregat,alias:agregat,op:agregat === "COUNT" ? ">=" : "",valeur:"2"}))
  ];
  const q = j.generer(m,schema,cap);
  for (const agregat of agr) assert.ok(q.sql.includes(agregat+"("));
  assert.match(q.sql,/GROUP BY "commandes"\."statut"/);
  assert.match(q.sql,/HAVING COUNT\("commandes"\."total_ttc"\) >= CAST\(\? AS NUMERIC\)/);
  assert.deepEqual(q.valeurs,["livree","payee","2"]);
  const expr = {
    "=":" = ?", "<>":" <> ?", "<":" < ?", ">":" > ?", "<=":" <= ?", ">=":" >= ?",
    LIKE:" LIKE ?", IN:" IN (?, ?)", "IS NULL":" IS NULL","IS NOT NULL":" IS NOT NULL",BETWEEN:" BETWEEN ? AND ?"
  };
  m.criteres = Object.keys(expr).map((op,i) => critere(m,0,"statut",{
    op,combinaison:i === 1 ? "OR" : "AND",valeur:op === "IN" ? '["a","b"]' : "x' OR 1=1",valeur2:"ñ"
  }));
  const filtres = j.generer(m,schema,cap);
  Object.values(expr).forEach(s => assert.ok(filtres.sql.includes(s)));
  assert.match(filtres.sql,/ = \? OR /);
  assert.ok(!filtres.sql.includes("1=1"));
  assert.ok(filtres.valeurs.includes("x' OR 1=1"));
  return q;
}

function verifierAutoJointure() {
  const m = modele("categories","categories");
  assert.equal(m.tables[1].alias,"categories_2");
  const lien = m.liens.find(l => l.paires[0].gauche === "id");
  lien.proposee = false;
  lien.type = "LEFT";
  m.criteres = [critere(m,0,"nom"),critere(m,1,"nom",{alias:"enfant"})];
  const q = j.generer(m,schema,cap);
  assert.match(q.sql,/"categories"\."id" = "categories_2"\."parent_id"/);
  return q;
}

function verifierPropositions() {
  const a = modele("clients","commandes");
  const b = modele("articles","stocks");
  const c = modele("parents","enfants");
  assert.equal(a.liens.length,1);
  assert.equal(a.liens[0].source,"noms");
  assert.deepEqual(a.liens[0].paires,[{gauche:"id",droite:"client_id"}]);
  assert.deepEqual(b.liens[0].paires,[{gauche:"reference",droite:"reference"}]);
  assert.equal(c.liens.length,1);
  assert.equal(c.liens[0].source,"cle");
  assert.deepEqual(c.liens[0].paires,[{gauche:"zone",droite:"secteur"},{gauche:"code",droite:"identifiant"}]);
  joindre(c,0,1,"LEFT");
  const q = j.generer(c,schema,cap);
  assert.match(q.sql,/"parents"\."zone" = "enfants"\."secteur" AND "parents"\."code" = "enfants"\."identifiant"/);
  return q;
}

function volume() {
  const m = modele("clients","commandes","lignes");
  joindre(m,0,1,"LEFT");
  joindre(m,1,2,"INNER");
  m.criteres = [critere(m,0,"id",{tri:"ASC"}),critere(m,1,"id",{alias:"commande"}),critere(m,2,"quantite")];
  return j.generer(m,schema,cap);
}

function septTypes() {
  const m = modele("clients","commandes");
  const lien = joindre(m,0,1,"INNER");
  lien.paires.push({gauche:"zone",droite:"secteur"});
  m.criteres = [critere(m,0,"ligne",{tri:"ASC",alias:"g"}),critere(m,1,"ligne",{tri:"ASC",ordre:2,alias:"d"})];
  const requetes = {};
  for (const type of ["INNER","LEFT","RIGHT","FULL","LEFT_ONLY","RIGHT_ONLY","FULL_ONLY"]) {
    lien.type = type;
    const {sql} = j.generer(m,schema,cap);
    assert.ok(sql.includes(type.split("_")[0]+" JOIN"));
    assert.equal(sql.includes("IS NULL"),type.endsWith("_ONLY"));
    if (/^(RIGHT|FULL)/.test(type)) assert.throws(() => j.generer(m,schema,{}),/sonde/);
    requetes[type] = sql;
  }
  m.criteres.push(critere(m,0,"zone",{sortie:false,op:"=",valeur:"est"}),
    critere(m,1,"secteur",{sortie:false,op:"=",combinaison:"OR",valeur:"ouest"}));
  const q = j.generer(m,schema,cap);
  assert.match(q.sql,/IS NULL OR .* IS NULL\) AND \(.* = \? OR .* = \?\)/);
  assert.deepEqual(q.valeurs,["est","ouest"]);
  return requetes;
}

// DOM minimal adapté du contrôle du socle. Le rendu et les événements passent par Preact.
class Element {
  constructor(tag,data="") {
    this.localName=tag;this.nodeType=tag?1:3;this.data=data;
    this.childNodes=[];this.dataset={}; this.className="";
    this.style={setProperty(n,v){this[n]=v}}; this.scrollTop=0;this.clientHeight=790;
    this.events={};this.ondblclick=null;this.onkeydown=null;this.onpointerdown=null;this.oncontextmenu=null;this.value='';this.readOnly=false;this.disabled=false;this.hidden=false;this.onclick=null;this.oninput=null;this.onchange=null;
  }
  get children(){return this.childNodes}
  get firstChild(){return this.childNodes[0]}
  get nextSibling(){return this.parentNode?.childNodes[this.parentNode.childNodes.indexOf(this)+1]}
  get textContent(){return this.data+this.children.map(c=>c.textContent).join("")}
  set textContent(s){this.data=String(s);this.replaceChildren()}
  setAttribute(n,v){if(n==='class')this.className=v;else if(n.indexOf('data-')===0)this.dataset[n.slice(5)]=v;else this[n]=v}
  getAttribute(n){return n.indexOf('data-')===0?this.dataset[n.slice(5)]:this[n]}
  removeAttribute(n){delete this[n]}
  insertBefore(el,avant){if(el===avant)return;el.remove();this.childNodes.splice(avant?this.childNodes.indexOf(avant):this.childNodes.length,0,el);el.parentNode=this;return el}
  removeChild(el){this.childNodes.splice(this.childNodes.indexOf(el),1);el.parentNode=null}
  remove(){this.parentNode?.removeChild(this)}
  appendChild(el){return this.insertBefore(el)}
  append(el){this.appendChild(el)}
  replaceChildren(...enfants){this.childNodes=[];enfants.forEach(e=>this.appendChild(e))}
  replaceChild(n,v){this.insertBefore(n,v);v.remove()}
  addEventListener(n,e){this.events[n]=e}
  removeEventListener(n){delete this.events[n]}
  emettre(type,options={}) {
    const fn=this.events[type];
    assert.ok(fn,type);
    fn.call(this,{type,currentTarget:this,target:this,preventDefault(){},...options});
  }
  click(){assert.ok(!this.disabled,this.textContent);this.emettre("click")}
  setPointerCapture(){}
  closest(){return null}
  createTHead(){return this.appendChild(new Element("thead"))}
  createTBody(){return this.appendChild(new Element("tbody"))}
  insertRow(){return this.appendChild(new Element("tr"))}
  insertCell(){return this.appendChild(new Element("td"))}
  set innerHTML(v){assert.equal(this.localName,"template");assert.match(v,/^<svg/);this.content={firstChild:new Element("svg")}}
  get lastElementChild(){return this.children.at(-1)}
  setSelectionRange(a,b){this.selectionStart=a;this.selectionEnd=b}
  focus(){document.activeElement=this}
  showModal(){this.open=true}
  close(){this.open=false}
  getBoundingClientRect(){return {left:4,bottom:10}}
  querySelectorAll(s){
    const l=this.children.flatMap(e=>[e,...e.querySelectorAll("*")]);
    if(s==="*")return l;
    if(s==="i[data-icone]")return l.filter(e=>e.localName==="i"&&e.dataset.icone);
    return l.filter(e=>s.startsWith(".")?e.className.split(" ").includes(s.slice(1)):e.localName===s)
  }
  querySelector(s){return this.querySelectorAll(s)[0]}
}
const root=new Element("div");

async function verifierInterface() {
  global.window=global;
  global.document={addEventListener(){},removeEventListener(){},createElement:n=>new Element(n),
    createElementNS:(_,n)=>new Element(n),createTextNode:s=>new Element(null,s)};
  let confirmation=false;
  for (const chemin of ["/registre.js","/textes.js","/vendor/preact.umd.js","/editeur-sql.js",
    "/textes/jointures.js","/modules/jointures.js","/textes/requete.js","/modules/requete.js",
    "/textes/import-csv.js","/modules/import-csv.js"]) vm.runInThisContext(charge(chemin));
  const definition=new Map(PSModules.modules()).get("jointures");
  global.confirm=()=>confirmation;
  global.getComputedStyle=()=>({lineHeight:"21px"});
  global.ResizeObserver=class { observe(){} disconnect(){} };
  const capacites={right:false,full:false};
  global.crypto ??= require("node:crypto").webcrypto;
  const appels=[];
  global.fetch=async (route,options)=>{
    if (route.endsWith("capacites")) return {ok:true,json:async()=>capacites};
    assert.equal(route,"/api/modules/jointures/compter");
    appels.push(JSON.parse(options.body));
    return {ok:true,json:async()=>({correspondances:4,gauche:2,droite:3})};
  };
  const demandes=[];
  let attendreArret, diagnostic;
  const api=async (route,corps,binaire,recevoir)=>{
    assert.equal(route,"modules/jointures/apercu");
    demandes.push(corps);
    if (corps.arreter) {
      if (demandes.filter(d=>d.arreter).length===1) return {interrompu:false};
      attendreArret();
      return {interrompu:true};
    }
    if (diagnostic) return {jeux:[],messages:[diagnostic],dureeMs:1};
    assert.equal(corps.flux,true);
    const nombre=corps.plafond ?? 2503;
    for (let debut=0;debut<nombre;debut+=512) {
      recevoir({jeu:0,colonnes:["i"],lignes:Array.from({length:Math.min(512,nombre-debut)},(_,i)=>[debut+i+1])});
      if (corps.sql.includes("longue")) {
        await new Promise(ok=>attendreArret=ok);
        return {jeux:[],messages:[{code:9,position:-1,erreur:"Requête interrompue."}],dureeMs:5};
      }
    }
    return {jeux:[{colonnes:["i"],lignes:[],nombre,plafondAtteint:corps.plafond!==null}],messages:[],dureeMs:6};
  };
  const tour=()=>new Promise(ok=>setImmediate(ok));
  const bouton=texte=>{
    const b=root.querySelectorAll("button").find(b=>b.textContent===texte);
    assert.ok(b,texte);
    return b;
  };
  const changer=async (nom,valeur)=>{
    const champ=root.querySelectorAll("select").find(el=>el["aria-label"]===nom);
    champ.value=valeur;
    champ.emettre("change");
    await tour();
  };
  const clic=async nom=>{bouton(nom).click();await tour()};
  const trait=()=>root.querySelector(".j2-trait");
  const sql=()=>root.querySelector("textarea").value;
  const radios=()=>root.querySelectorAll("input").filter(el=>el.type==="radio");
  const rendu=definition.onglets.concepteur.rendre;
  const donnees={numero:1,nom:"clients"};
  const Grille=()=>null;
  preact.render(rendu({donnees,contexte:{schema,session:{id:"essai"},api,Grille}}),root);
  await tour();
  const colorie=(zone,mot)=>{
    assert.match(zone.querySelector(".sql-gouttiere").textContent,/^1\n2/);
    assert.ok(zone.querySelectorAll(".sql-mot").some(el=>el.textContent===mot));
  };
  colorie(root.querySelector(".j2-sql"),"SELECT");
  assert.equal(root.querySelector("textarea").readOnly,true);
  const plafond=root.querySelectorAll("input").find(el=>el["aria-label"]==="Plafond");
  assert.equal(plafond.value,"");
  assert.equal(plafond.placeholder,"Aucun");
  await clic("Exécuter");
  assert.equal(demandes[0].plafond,null);
  assert.equal(donnees.concepteur.state.resultats.jeux[0].nombre,2503);
  assert.deepEqual(donnees.concepteur.state.resultats.jeux[0].lignes.at(-1),[2503]);
  await changer("Choisir une table","commandes");
  await clic("Ajouter une table");
  for (const [libelle,classe] of [["Ajouter une table","ajouter"],["Ajouter une jointure","ajouter"],
    ["Modifier","modifier"],["Supprimer","supprimer"],["Exécuter","executer"]]) {
    assert.ok(bouton(libelle).className.includes("j2-"+classe));
    assert.ok(bouton(libelle).querySelector("svg"));
    assert.ok(ressources["/modules/jointures.css"].includes(".j2-"+classe) || classe==="executer");
  }
  const cartes=root.querySelectorAll(".j2-table");
  assert.notEqual(cartes[0].style["--j2-table"],cartes[1].style["--j2-table"]);
  assert.equal(trait().querySelector(".j2-segment").style.stroke,cartes[0].style["--j2-table"]);
  assert.match(trait().className,/j2-proposition/);
  assert.equal(Number(trait().getAttribute("tabindex")),0);
  trait().click();await tour();
  assert.match(trait().className,/j2-selection/);
  await clic("Modifier");
  assert.ok(root.querySelector("dialog").open);
  assert.deepEqual(radios().filter(el=>el.disabled).map(el=>el.value),["RIGHT","FULL","RIGHT_ONLY","FULL_ONLY"]);
  assert.equal(root.querySelectorAll(".j2-raison").length,4);
  const choix=root.querySelectorAll(".j2-choix");
  assert.equal(choix.length,7);
  assert.deepEqual(choix.map(el=>el.querySelector(".j2-venn").querySelectorAll("path")
    .map(p=>Number(p.className==="j2-retenue")).join("")),["001","101","011","111","100","010","110"]);
  for (const el of choix) {
    assert.match(el.querySelector(".j2-description").textContent,/clients/);
    assert.match(el.querySelector(".j2-description").textContent,/commandes/);
    assert.match(el.querySelector("code").textContent,/JOIN.*ON/);
    assert.equal(el.querySelector(".sql-numero").textContent,"1");
    assert.equal(el.querySelector(".sql-mot").textContent,"SELECT");
  }
  await clic("Ajouter une paire");
  const paire=root.querySelector(".j2-paires").querySelectorAll("select").slice(-2);
  for (const [champ,v] of [[paire[0],"zone"],[paire[1],"secteur"]]) {
    champ.value=v;champ.emettre("change");await tour();
  }
  await clic("Compter");
  assert.equal(appels[0].paires.length,2);
  assert.deepEqual(root.querySelector(".j2-bilan").querySelectorAll("strong").map(el=>el.textContent),["4","2","3"]);
  radios()[4].emettre("change");await tour();
  await clic("Valider");
  assert.match(sql(),/LEFT JOIN.* AND .*\nWHERE "commandes"."client_id" IS NULL/);
  assert.equal(trait().querySelectorAll("polygon").length,2);
  assert.equal(trait().querySelectorAll(".j2-cible").length,2);
  assert.match(trait().querySelector("text").textContent,/≠/);
  capacites.right=capacites.full=true;
  trait().emettre("dblclick");await tour();
  radios()[3].emettre("change");await tour();
  await clic("Appliquer");
  assert.match(sql(),/FULL JOIN/);
  assert.equal(trait().querySelectorAll("polygon").length,4);
  await changer("Ajouter un critère","0");
  assert.equal(root.querySelector(".j2-reference").style["--j2-table"],cartes[0].style["--j2-table"]);
  const separateurs=root.querySelectorAll(".j2-separateur");
  assert.equal(separateurs.length,3);
  const sep=separateurs[0], avant=Number(sep["aria-valuenow"]);
  sep.emettre("keydown",{key:"ArrowDown"});await tour();
  assert.equal(Number(sep["aria-valuenow"]),avant+1);
  sep.emettre("pointerdown",{button:0,clientY:100});
  sep.onpointermove({clientY:24});await tour();
  const apres=Number(sep["aria-valuenow"]);
  assert.ok(apres<avant);
  const editeur=root.querySelector("textarea");
  await clic("Modifier le SQL");
  assert.ok(root.querySelector("textarea")===editeur,"L’éditeur doit conserver le focus en mode texte.");
  assert.equal(document.activeElement,editeur);
  assert.equal(editeur.readOnly,false);
  assert.equal(root.querySelectorAll(".j2-separateur").length,1);
  await clic("Revenir au concepteur");
  assert.equal(Number(root.querySelector(".j2-separateur")["aria-valuenow"]),apres);
  await clic("Modifier le SQL");
  const saisir=(champ,valeur)=>{ champ.value=valeur; champ.emettre("input"); };
  saisir(editeur,"-- longue\nSELECT ?;");
  saisir(root.querySelector(".j2-parametres"),"[42]");
  await tour();
  colorie(root.querySelector(".j2-sql"),"SELECT");
  assert.equal(root.querySelector(".sql-commentaire").textContent,"-- longue");
  await clic("Exécuter");
  assert.deepEqual(demandes.at(-1).valeurs,[42]);
  assert.ok(root.querySelector(".rotation-sql"));
  await clic("Arrêter");
  for (let i=0;i<80 && !bouton("Arrêter").disabled;i++) await new Promise(ok=>setTimeout(ok,10));
  assert.equal(bouton("Arrêter").disabled,true);
  assert.equal(demandes.at(-1).jeton,demandes.at(-3).jeton);
  assert.equal(donnees.concepteur.state.resultats.jeux[0].partiel,true);
  assert.match(root.textContent,/résultat partiel/);
  saisir(editeur,"-- été\nSELECT FROM t;");
  await tour();
  diagnostic={erreur:"Erreur SQLite",position:14,code:1};
  await clic("Exécuter");
  assert.match(root.textContent,/Ligne 2, colonne 8/);
  assert.equal(editeur.selectionStart,14);
  assert.equal(editeur.selectionEnd,15);
  diagnostic=null;
  saisir(editeur,"SELECT 1");
  saisir(plafond,"7");
  await tour();
  await clic("Exécuter");
  assert.equal(demandes.at(-1).plafond,7);
  assert.match(root.textContent,/plafond atteint/);
  confirmation=true;
  await clic("Revenir au concepteur");
  confirmation=false;
  await clic("Supprimer");
  assert.ok(trait());
  confirmation=true;
  root.querySelector(".j2-diagramme").emettre("keydown",{key:"Delete",target:trait()});await tour();
  assert.ok(!trait());
  await clic("Ajouter une jointure");
  await changer("Colonne de gauche","id");
  await changer("Colonne de droite","client_id");
  await clic("Valider");
  assert.ok(trait());
  await clic("Supprimer");
  assert.ok(!trait());
  const assistant=new Map(PSModules.modules()).get("import-csv").onglets.assistant;
  const vue=assistant.rendre({contexte:{session:{nom:"Essai"},capacites:{version:3040000}},donnees:{}});
  let csv;
  vue.ref=instance=>csv=instance;
  preact.render(vue,root);
  await tour();
  const creation='CREATE TABLE "été" (\n  "note" TEXT DEFAULT \'prévue\'\n);';
  csv.setState({etape:2,apercu:{entetes:[],noms:[]},plan:{creation,alertes:[]}});
  await tour();
  const script=root.querySelector(".import-csv-script");
  colorie(script,"CREATE");
  assert.equal(script.querySelector("textarea").readOnly,true);
  assert.equal(script.querySelector("textarea").value,creation);
  assert.equal(script.querySelector(".sql-chaine").textContent,"'prévue'");
  return {verifie:true};
}

const scenarios = {ventes:verifierVentes, agregats:verifierAgregats, auto:verifierAutoJointure,
  propositions:verifierPropositions, volume, septTypes, interface:verifierInterface};
Promise.resolve(scenarios[scenario]()).then(resultat => {
  fs.writeFileSync(process.argv[3],JSON.stringify(resultat).replace(/[^\x00-\x7F]/g,c => "\\u"+c.charCodeAt(0).toString(16).padStart(4,"0")));
}).catch(e=>{console.error(e);process.exitCode=1});
