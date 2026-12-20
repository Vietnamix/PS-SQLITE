BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Documents Propriétés dans un DOM simulé' {
    It 'ouvre, mesure, arrête, copie et signale un objet disparu' {
        $ressources = [ordered]@{}
        foreach ($route in '/registre.js','/textes/proprietes.js','/modules/proprietes.js') { $ressources[$route] = $fichiers[$route].Texte }
        $json = Join-Path $TestDrive 'proprietes.json'
        $fichier = Join-Path $TestDrive 'proprietes.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test = @'
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const ressources = JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
const presse = [];
const pressePapiers = {refus:false, writeText:async texte => { if (pressePapiers.refus) throw Error("refus"); presse.push(texte); }};
const bac = vm.createContext({crypto:require("node:crypto").webcrypto, setTimeout, navigator:{clipboard:pressePapiers}});
for (const [route,texte] of Object.entries(ressources)) vm.runInContext(texte,bac,{filename:route});
const tour = () => new Promise(ok => setImmediate(ok));
// Les objets du module viennent d'un autre domaine vm : on compare leur JSON.
const egal = (a,b,message) => assert.equal(JSON.stringify(a),JSON.stringify(b),message);
const h = (tag,props,...enfants) => ({tag,props:props || {},enfants});
const noeuds = n => !n || typeof n !== "object" ? [] : [n,...(n.enfants || []).flat(Infinity).flatMap(noeuds)];
const texte = n => n == null || n === false ? "" : typeof n !== "object" ? String(n) : (n.enfants || []).flat(Infinity).map(texte).join(" ");
const bouton = (arbre,libelle) => noeuds(arbre).find(n => n.tag === "button" && texte(n).trim() === libelle);
const section = (arbre,id) => noeuds(arbre).find(n => n.tag === "section" && n.props.class === "pr-section pr-" + id);

// Fausse API : chaque appel est noté ; les mesures restent en attente jusqu'à leur résolution.
const appels = [];
const attentes = [];
let reponseObjet;
async function api(route,corps) {
  appels.push({route,corps});
  if (route === "modules/proprietes/objet") return reponseObjet;
  if (route === "modules/proprietes/base") return BASE;
  if (route === "modules/proprietes/interrompre") return {interrompu:true};
  if (route === "modules/proprietes/mesurer") return new Promise(ok => attentes.push({corps,ok}));
  throw Error("route inattendue " + route);
}
const INFO = {nom:"t", type:"table", nature:"table", typeSqlite:"table", schema:"main", table:null, parent:null,
  sql:"CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, x)", version:"3.43.2", dureeMs:3,
  options:{strict:false, sansRowid:false, autoincrement:true, sequence:50, virtuelle:false, module:null, source:"liste"},
  structure:{colonnes:2, generees:0, cachees:0, index:1, indexAutomatiques:0, clesEtrangeres:0, declencheurs:1},
  lignes:{applicable:true, analyse:true, stat4:false, estimation:50, index:null}, comptable:true, stockage:true, dbstat:true};
const TAILLE = {mesure:"taille", nom:"t", disponible:true, pages:3, octets:12288, debordement:0, utile:86, libre:12128,
  pagesBase:13, part:3/13, dureeMs:4, arbres:[{nom:"t", role:"table", pages:2, octets:8192, debordement:0},
  {nom:"ix", role:"index", pages:1, octets:4096, debordement:0}]};
const BASE = {chemin:"D:\\Données\\ventes.sqlite", nom:"ventes.sqlite", lectureSeule:false, lectureSeuleSqlite:false, fichierLectureSeule:false,
  fichier:{present:true, octets:53248}, wal:{present:false, octets:null}, shm:{present:false, octets:null}, journal:{present:false, octets:null},
  sqlite:"3.43.2", version:"3.43.2", simulee:false, dureeMs:1,
  options:{page_size:4096, page_count:13, freelist_count:0, tailleCalculee:53248, encoding:"UTF-8", journal_mode:"delete", auto_vacuum:0,
    user_version:7, application_id:0, schema_version:13, data_version:1, foreign_keys:1, synchronous:2, cache_size:-2000}};

async function verifier() {
  const definition = vm.runInContext("PSModules.modules()",bac).find(([id]) => id === "proprietes")[1];
  const [menuObjet, menuBase] = definition.menuContextuel;
  const session = {id:"s1", nom:"ventes.sqlite"};
  for (const type of ["table","view","index","trigger","systeme"]) assert.equal(menuObjet.visible({session,objet:{type,nom:"x"}}),true,type);
  assert.equal(menuObjet.visible({session,objet:{type:"table",nom:"t"},colonne:{nom:"x"}}),false);
  assert.equal(menuObjet.visible({session}),false);
  assert.equal(menuBase.visible({session}),true);
  assert.equal(menuBase.visible({session,objet:{type:"table",nom:"t"}}),false);
  assert.equal(menuObjet.groupe,90);
  assert.equal(menuBase.groupe,90);
  assert.equal(menuObjet.libelle,"Propriétés…");
  assert.equal(menuBase.libelle,"Propriétés de la base…");
  assert.equal(menuObjet.desactive({disponible:() => false}),true);

  // Ouverture : un seul document par objet, lu au premier rendu.
  const ouverts = [];
  let rendus = 0;
  const contexte = {session, objet:{type:"table",nom:"t"}, h, api, actualiserDocument:() => { rendus++; },
    ouvrirDocument:(type,options) => { ouverts.push({type,options}); return 7; }};
  menuObjet.executer(contexte);
  assert.equal(ouverts[0].type,"objet");
  assert.equal(ouverts[0].options.id,"objet:table:t");
  assert.equal(ouverts[0].options.titre,"Propriétés · t");
  const d = ouverts[0].options.donnees;
  const rendre = () => definition.onglets.objet.rendre({contexte:{...contexte,objet:undefined},donnees:d});
  reponseObjet = INFO;
  rendre();
  await tour();
  egal(appels[0],{route:"modules/proprietes/objet",corps:{id:"s1",type:"table",nom:"t"}});
  // La taille se mesure d'elle-même.
  assert.equal(appels[1].route,"modules/proprietes/mesurer");
  assert.equal(appels[1].corps.mesure,"taille");
  assert.match(appels[1].corps.travail,/^[0-9a-f]{32}$/);
  assert.match(texte(section(rendre(),"taille")),/dbstat/);
  attentes.shift().ok(TAILLE);
  await tour();
  let arbre = rendre();
  assert.match(texte(section(arbre,"general")),/Table/);
  assert.match(texte(section(arbre,"options")),/STRICT Non/);
  assert.match(texte(section(arbre,"options")),/AUTOINCREMENT Oui · dernière valeur de sqlite_sequence : 50/);
  assert.match(texte(section(arbre,"options")),/liste des tables de SQLite/);
  const lignes = texte(section(arbre,"lignes"));
  assert.match(lignes,/environ 50 lignes \(d’après la table\)/);
  assert.match(lignes,/date du dernier ANALYZE/);
  const taille = texte(section(arbre,"taille"));
  assert.match(taille,/Pages 3/);
  assert.match(taille,/Part de la base 23,08 %/);
  assert.match(taille,/12 Kio/);
  assert.equal(noeuds(section(arbre,"taille")).filter(n => n.tag === "tr").length,3);
  assert.match(texte(section(arbre,"structure")),/Déclencheurs 1/);

  // Comptage, arrêt, puis comptage complet.
  bouton(arbre,"Compter").props.onClick();
  await tour();
  const comptage = appels.at(-1);
  assert.equal(comptage.corps.mesure,"lignes");
  arbre = rendre();
  assert.match(texte(section(arbre,"lignes")),/Comptage en cours/);
  assert.equal(bouton(arbre,"Compter"),undefined);
  bouton(arbre,"Arrêter").props.onClick();
  await tour();
  egal(appels.at(-1),{route:"modules/proprietes/interrompre",corps:{travail:comptage.corps.travail}});
  attentes.shift().ok({mesure:"lignes",interrompu:true,dureeMs:300});
  await tour();
  arbre = rendre();
  assert.match(texte(section(arbre,"lignes")),/Comptage arrêté/);
  bouton(arbre,"Compter").props.onClick();
  await tour();
  assert.notEqual(appels.at(-1).corps.travail,comptage.corps.travail);
  attentes.shift().ok({mesure:"lignes",nom:"t",nombre:50,dureeMs:12});
  await tour();
  arbre = rendre();
  assert.match(texte(section(arbre,"lignes")),/50 lignes · comptées en 12 ms/);

  // Copie du SQL, d'une valeur et de tout le document.
  bouton(section(arbre,"sql"),"Copier").props.onClick();
  await tour();
  assert.equal(presse.at(-1),INFO.sql);
  const copieValeur = noeuds(section(arbre,"general")).find(n => n.tag === "button" && /Nom$/.test(n.props.title));
  copieValeur.props.onClick();
  await tour();
  assert.equal(presse.at(-1),"t");
  bouton(arbre,"Copier les propriétés").props.onClick();
  await tour();
  const tout = presse.at(-1);
  assert.match(tout,/^Propriétés · t\r\n/);
  assert.match(tout,/\r\nSTRICT\tNon\r\n/);
  assert.match(tout,/\r\nComptage exact\t50 lignes/);
  assert.ok(tout.endsWith(INFO.sql));
  assert.match(texte(rendre()),/Copié dans le presse-papiers/);
  pressePapiers.refus = true;
  bouton(arbre,"Copier les propriétés").props.onClick();
  await tour();
  assert.match(texte(rendre()),/refusé l’accès au presse-papiers/);
  pressePapiers.refus = false;

  // Rouvrir le même objet actualise le document existant sans en créer un autre.
  const avant = appels.length;
  menuObjet.executer(contexte);
  await tour();
  assert.equal(appels[avant].route,"modules/proprietes/objet");
  assert.equal(ouverts[1].options.donnees === d,false);
  attentes.shift().ok(TAILLE);
  await tour();

  // Objet renommé ou supprimé : message clair, plus de sections ni de mesures.
  reponseObjet = {disparu:true, nom:"t", type:"table", message:"« t » n’existe plus dans la base."};
  bouton(rendre(),"Actualiser").props.onClick();
  await tour();
  arbre = rendre();
  const alerte = noeuds(arbre).find(n => n.props.role === "alert");
  assert.match(texte(alerte),/Objet introuvable/);
  assert.match(texte(alerte),/n’existe plus/);
  assert.equal(section(arbre,"options"),undefined);
  assert.equal(bouton(arbre,"Compter"),undefined);
  assert.equal(bouton(arbre,"Copier les propriétés").props.disabled,true);

  // Fermer pendant un comptage l'arrête.
  reponseObjet = INFO;
  bouton(arbre,"Actualiser").props.onClick();
  await tour();
  attentes.shift().ok(TAILLE);
  await tour();
  bouton(rendre(),"Compter").props.onClick();
  await tour();
  const enCours = appels.at(-1).corps.travail;
  await definition.onglets.objet.liberer(d);
  egal(appels.at(-1),{route:"modules/proprietes/interrompre",corps:{travail:enCours}});
  attentes.shift().ok({mesure:"lignes",interrompu:true});
  await tour();

  // Propriétés de la base.
  const contexteBase = {session, h, api, actualiserDocument:() => {},
    ouvrirDocument:(type,options) => { ouverts.push({type,options}); return 8; }};
  menuBase.executer(contexteBase);
  const b = ouverts.at(-1);
  assert.equal(b.type,"base");
  assert.equal(b.options.objet,null);
  assert.equal(b.options.titre,"Propriétés de la base · ventes.sqlite");
  const rendreBase = () => definition.onglets.base.rendre({contexte:contexteBase,donnees:b.options.donnees});
  rendreBase();
  await tour();
  egal(appels.at(-1),{route:"modules/proprietes/base",corps:{id:"s1"}});
  arbre = rendreBase();
  const general = texte(section(arbre,"general"));
  assert.match(general,/Fichier -wal Absent/);
  assert.match(general,/Lecture seule Non : lecture et écriture/);
  assert.match(general,/52 Kio \(53\s248 octets\)/u);
  const options = texte(section(arbre,"options"));
  assert.match(options,/page_size 4\s096 · taille d’une page/u);
  assert.match(options,/journal_mode delete/);
  assert.match(options,/cache_size -2000/);
  assert.match(options,/Taille calculée \(page_size × page_count\) 52 Kio/);
  assert.match(texte(section(arbre,"options")),/PRAGMA sans argument/);
  assert.equal(attentes.length,0);
}
verifier().catch(e => { console.error(e); process.exitCode = 1; });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie = & node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }

    It 'rend les documents avec Preact dans un DOM minimal et réagit aux clics' {
        $ressources = [ordered]@{}
        foreach ($route in '/vendor/preact.umd.js','/registre.js','/textes/proprietes.js','/modules/proprietes.js') { $ressources[$route] = $fichiers[$route].Texte }
        $json = Join-Path $TestDrive 'proprietes-dom.json'
        $fichier = Join-Path $TestDrive 'proprietes-dom.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test = @'
"use strict";
const vm = require("node:vm"), assert = require("node:assert/strict");
const ressources = JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
// DOM minimal repris de PlanRequeteFront.Tests.ps1.
class Element {
  constructor(tag,data="") {
    this.localName=tag; this.nodeType=tag ? 1 : 3; this.data=data;
    this.childNodes=[]; this.dataset={}; this.className=""; this.style={setProperty(n,v){this[n]=v}};
    this.events={}; this.onclick=null; this.disabled=false; this.hidden=false;
  }
  get children(){return this.childNodes}
  get firstChild(){return this.childNodes[0]}
  get nextSibling(){return this.parentNode?.childNodes[this.parentNode.childNodes.indexOf(this)+1]}
  get textContent(){return this.data+this.children.map(c=>c.textContent).join(this.nodeType===1 ? " " : "")}
  setAttribute(n,v){if(n==="class")this.className=v;else if(n.indexOf("data-")===0)this.dataset[n.slice(5)]=v;else this[n]=v}
  getAttribute(n){return n.indexOf("data-")===0?this.dataset[n.slice(5)]:this[n]}
  removeAttribute(n){delete this[n]}
  insertBefore(el,avant){if(el===avant)return;el.remove();this.childNodes.splice(avant?this.childNodes.indexOf(avant):this.childNodes.length,0,el);el.parentNode=this;return el}
  removeChild(el){this.childNodes.splice(this.childNodes.indexOf(el),1);el.parentNode=null}
  remove(){this.parentNode?.removeChild(this)}
  appendChild(el){return this.insertBefore(el)}
  addEventListener(n,e){this.events[n]=e}
  removeEventListener(n){delete this.events[n]}
  click(){if(!this.disabled)return this.events.click?.call(this,{type:"click",target:this,currentTarget:this})}
  querySelectorAll(s){
    const l=this.children.flatMap(e=>[e,...e.querySelectorAll("*")]);
    if(s==="*")return l;
    return l.filter(e=>s.startsWith(".")?e.className.split(" ").includes(s.slice(1)):e.localName===s);
  }
  querySelector(s){return this.querySelectorAll(s)[0]}
}
global.window=global;
global.document={createElement:n=>new Element(n),createElementNS:(_,n)=>new Element(n),createTextNode:s=>new Element(null,s)};
const presse=[];
Object.defineProperty(global,"navigator",{value:{clipboard:{writeText:async t=>{presse.push(t);}}},configurable:true});
for (const [nom,source] of Object.entries(ressources)) vm.runInThisContext(source,{filename:nom});
const tour = () => new Promise(ok => setImmediate(ok));
const definition = vm.runInThisContext("PSModules.modules()").find(([id]) => id === "proprietes")[1];
const [menuObjet, menuBase] = definition.menuContextuel;

const attentes=[], appels=[];
let reponseObjet={nom:"fille été", type:"table", nature:"table", typeSqlite:"table", schema:"main", table:null, parent:null,
  sql:"CREATE TABLE \"fille été\"(id INTEGER PRIMARY KEY, x) WITHOUT ROWID", version:"3.29.0", dureeMs:2,
  options:{strict:false, sansRowid:true, autoincrement:false, sequence:null, virtuelle:false, module:null, source:"create"},
  structure:{colonnes:2, generees:0, cachees:0, index:1, indexAutomatiques:1, clesEtrangeres:0, declencheurs:0},
  lignes:{applicable:true, analyse:false, stat4:false, estimation:null, index:null}, comptable:true, stockage:true, dbstat:false};
async function api(route,corps) {
  appels.push({route,corps});
  if (route==="modules/proprietes/objet") return reponseObjet;
  if (route==="modules/proprietes/interrompre") return {interrompu:true};
  if (route==="modules/proprietes/mesurer") return new Promise(ok=>attentes.push({corps,ok}));
  if (route==="modules/proprietes/base") return {chemin:"D:\\été.sqlite", nom:"été.sqlite", lectureSeule:true, lectureSeuleSqlite:true,
    fichierLectureSeule:false, fichier:{present:true, octets:8192}, wal:{present:true, octets:0}, shm:{present:true, octets:32768},
    journal:{present:false, octets:null}, sqlite:"3.29.0 (simulée, réelle 3.43.2)", version:"3.29.0", simulee:true, dureeMs:1,
    options:{page_size:4096, page_count:2, freelist_count:0, tailleCalculee:8192, encoding:"UTF-8", journal_mode:"wal", auto_vacuum:0,
      user_version:0, application_id:0, schema_version:1, data_version:1, foreign_keys:1, synchronous:2, cache_size:-2000}};
  throw Error("route inattendue "+route);
}
const racine=new Element("div");
const session={id:"s1", nom:"été.sqlite"};
let doc;
const contexte={session, objet:{type:"table",nom:"fille été"}, h:preact.h, api, disponible:()=>true,
  actualiserDocument:()=>doc && dessiner(),
  ouvrirDocument:(type,options)=>{ doc={type,options}; return 1; }};
function dessiner() { preact.render(preact.h(definition.onglets[doc.type].rendre,{contexte,donnees:doc.options.donnees}),racine); }
const bouton = libelle => racine.querySelectorAll("button").find(b => b.textContent.trim()===libelle);
const section = id => racine.querySelector(".pr-"+id);

async function verifier() {
  menuObjet.executer(contexte);
  dessiner();
  await tour(); await tour();
  assert.equal(racine.querySelector("h2").textContent.trim(),"Propriétés · fille été");
  assert.match(section("options").textContent,/WITHOUT ROWID\s+Oui/);
  assert.match(section("options").textContent,/analyse du texte CREATE/);
  assert.match(section("lignes").textContent,/la table sqlite_stat1 n’existe pas/);
  assert.match(section("taille").textContent,/Non disponible dans cette SQLite/);
  assert.equal(bouton("Calculer"),undefined, "pas de mesure de taille sans dbstat");
  assert.equal(attentes.length,0);
  assert.match(section("sql").querySelector("pre").textContent,/WITHOUT ROWID/);

  // Compter, puis Arrêter : les deux boutons alternent dans le vrai rendu.
  bouton("Compter").click();
  await tour();
  assert.match(section("lignes").textContent,/Comptage en cours/);
  const travail=attentes[0].corps.travail;
  bouton("Arrêter").click();
  await tour();
  assert.deepEqual(appels.at(-1),{route:"modules/proprietes/interrompre",corps:{travail}});
  attentes.shift().ok({mesure:"lignes",interrompu:true,dureeMs:10});
  await tour();
  assert.match(section("lignes").textContent,/Comptage arrêté/);
  assert.ok(bouton("Compter"));

  // Copie d'une valeur par son bouton, sans texte visible.
  racine.querySelectorAll("button").find(b => b.title==="Copier la valeur : Nom").click();
  await tour();
  assert.equal(presse.at(-1),"fille été");
  bouton("Copier").click();
  await tour();
  assert.equal(presse.at(-1),reponseObjet.sql);

  // Objet disparu après Actualiser.
  reponseObjet={disparu:true, nom:"fille été", type:"table", message:"« fille été » n’existe plus dans la base."};
  bouton("Actualiser").click();
  await tour(); await tour();
  const alerte=racine.querySelectorAll("*").find(e => e.role==="alert");
  assert.match(alerte.textContent,/Objet introuvable/);
  assert.equal(section("options"),undefined);
  assert.equal(bouton("Copier les propriétés").disabled,true);

  // Document de la base, en WAL et lecture seule.
  contexte.objet=undefined;
  menuBase.executer(contexte);
  dessiner();
  await tour(); await tour();
  const general=section("general").textContent;
  assert.match(general,/Fichier -wal\s+Présent · 0 octets/);
  assert.match(general,/Fichier -shm\s+Présent · 32 Kio/);
  assert.match(general,/3\.29\.0 \(simulée, réelle 3\.43\.2\)/);
  assert.match(general,/Lecture seule\s+Oui : session ouverte en lecture seule/);
  assert.match(section("options").textContent,/journal_mode\s+wal/);
}
verifier().catch(e => { console.error(e); process.exitCode = 1; });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie = & node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }
}
