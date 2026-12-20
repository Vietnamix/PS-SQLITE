BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

# Maintenance de la base côté navigateur : menus de l’explorateur, document, flux NDJSON, Arrêter,
# confirmations, rapports d’intégrité, compactage et journal WAL, lecture seule.
Describe 'Document de maintenance avec Preact et DOM simulé' {
    It 'publie le module dans la page' {
        $page=$fichiers['/'].Texte
        foreach ($route in '/textes/maintenance.js','/modules/maintenance.js','/modules/maintenance.css') {
            $page | Should -Match ([regex]::Escape($route))
            $fichiers[$route] | Should -Not -BeNullOrEmpty
        }
    }

    It 'ouvre le document par les menus, suit les opérations, les arrête et rend les rapports' {
        $ressources=[ordered]@{}
        foreach ($route in '/icones.js','/vendor/preact.umd.js','/vendor/htm.umd.js','/textes.js',
            '/editeur-sql.js','/grille.js','/registre.js','/textes/sauvegarde.js','/modules/sauvegarde.js',
            '/textes/maintenance.js','/modules/maintenance.js','/application.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $json=Join-Path $TestDrive 'maintenance.json'
        $fichier=Join-Path $TestDrive 'maintenance.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
// DOM minimal repris de RequeteFront.Tests.ps1.
class Element {
  constructor(tag,data="") {
    this.localName=tag;this.nodeType=tag?1:3;this.data=data;
    this.childNodes=[];this.dataset={}; this.className="";
    this.style={setProperty(n,v){this[n]=v}}; this.scrollTop=0;this.clientHeight=790;
    for (const n of ["select","dragstart","drop","auxclick","dblclick","keydown","scroll"]) this["on"+n]=null;
    this.events={};this.oncontextmenu=null;this.value='';this.readOnly=false;this.disabled=false;this.hidden=false;this.onclick=null;this.oninput=null;this.onchange=null;
  }
  get children(){return this.childNodes}
  // null et non undefined en l’absence de nœud, comme le DOM réel : Preact place les Fragments d’après ces valeurs.
  get firstChild(){return this.childNodes[0] ?? null}
  get nextSibling(){return this.parentNode?.childNodes[this.parentNode.childNodes.indexOf(this)+1] ?? null}
  get textContent(){return this.data+this.children.map(c=>c.textContent).join("")}
  set textContent(s){this.data=String(s);this.replaceChildren()}
  get isConnected(){return true}
  setAttribute(n,v){if(n==='class')this.className=v;else if(n.indexOf('data-')===0)this.dataset[n.slice(5)]=v;else this[n]=v}
  getAttribute(n){return n.indexOf('data-')===0?this.dataset[n.slice(5)]:this[n]}
  removeAttribute(n){delete this[n]}
  // Comme le DOM réel, rendre le nœud inséré, même placé devant lui-même : Preact s’en sert.
  insertBefore(el,avant){if(el===avant)return el;el.remove();this.childNodes.splice(avant?this.childNodes.indexOf(avant):this.childNodes.length,0,el);el.parentNode=this;return el}
  removeChild(el){this.childNodes.splice(this.childNodes.indexOf(el),1);el.parentNode=null}
  remove(){this.parentNode?.removeChild(this)}
  appendChild(el){return this.insertBefore(el)}
  append(el){this.appendChild(el)}
  replaceChildren(...enfants){this.childNodes=[];enfants.forEach(e=>this.appendChild(e))}
  replaceChild(n,v){this.insertBefore(n,v);v.remove()}
  addEventListener(n,e){this.events[n]=e}
  removeEventListener(n){delete this.events[n]}
  click(){if(!this.disabled)return this.events.click?.call(this,{type:"click",target:this,currentTarget:this})}
  set innerHTML(v){assert.equal(this.localName,"template");assert.match(v,/^<svg/);this.content={firstChild:new Element("svg")}}
  get lastElementChild(){return this.children.at(-1)}
  setSelectionRange(a,b){this.selectionStart=a;this.selectionEnd=b}
  focus(){document.activeElement=this}
  showModal(){this.open=true}
  close(){this.open=false}
  getBoundingClientRect(){return {left:4,bottom:10,right:200,top:4}}
  querySelectorAll(s){
    const l=this.children.flatMap(e=>[e,...e.querySelectorAll("*")]);
    if(s==="*")return l;
    if(s==="i[data-icone]")return l.filter(e=>e.localName==="i"&&e.dataset.icone);
    return l.filter(e=>s.startsWith(".")?e.className.split(" ").includes(s.slice(1)):e.localName===s)
  }
  querySelector(s){return this.querySelectorAll(s)[0]}
}
const root=new Element("div");
const ecoute={},page={};
global.window=global;
const intervalle=global.setInterval, effacer=global.clearInterval;
let presence;
global.setInterval=(fn,ms)=>ms===30000 ? (presence=fn) : intervalle(fn,ms);
global.clearInterval=id=>id===presence ? (presence=null) : effacer(id);
global.addEventListener=(n,f)=>page[n]=f;
global.requestAnimationFrame=fn=>setImmediate(fn);
global.innerWidth=1200;
global.innerHeight=800;
global.document={body:new Element("body"),documentElement:new Element("html"),readyState:"loading",
  addEventListener:(n,f)=>ecoute[n]=f,getElementById:id=>id==="racine"?root:root.querySelectorAll("*").find(e=>e.id===id),
  createElement:n=>new Element(n),createElementNS:(_,n)=>new Element(n),createTextNode:s=>new Element(null,s)};
global.getComputedStyle=()=>({lineHeight:"21px",getPropertyValue:()=>"22px"});
global.ResizeObserver=class{observe(){} disconnect(){}};
const memoire=new Map();
global.localStorage={getItem:k=>memoire.get(k),setItem:(k,v)=>memoire.set(k,v)};
global.location={host:"localhost:8781"};
const confirmations=[];
let accord=true;
global.confirm=texte=>{ confirmations.push(texte); return accord; };

const base={id:"base",nom:"ventes été.sqlite",chemin:"D:\\essais\\ventes été.sqlite",lectureSeule:false};
const archive={id:"ro",nom:"archives.sqlite",chemin:"D:\\essais\\archives.sqlite",lectureSeule:true};
const table={nom:"clients",type:"table",nombre:3,cles:[],colonnes:[{nom:"id"},{nom:"nom"}]};
const complements={systeme:[],virtuelles:[],declencheurs:[],index:[
  {nom:"ix_nom",table:"clients",colonnes:["nom"],unique:false,partiel:false,automatique:false},
  {nom:"sqlite_autoindex_clients_1",table:"clients",colonnes:["nom"],unique:true,partiel:false,automatique:true}]};
const etats={
  base:{chemin:base.chemin,version:"3.43.2",lectureSeule:false,vacuumInto:true,motifVacuumInto:null,transaction:null,
    octets:3301376,octetsWal:280192,espaceLibre:39123300352,dossierTemporaire:"C:\\Temp\\",espaceTemporaire:14897729536,
    taillePage:4096,pages:806,pagesLibres:775,autoVacuum:"none",journal:"wal",stat1:null,stat4:null,tables:1,index:2},
  ro:{chemin:archive.chemin,version:"3.43.2",lectureSeule:true,vacuumInto:true,motifVacuumInto:null,transaction:null,
    octets:8192,octetsWal:null,espaceLibre:1000000,dossierTemporaire:"C:\\Temp\\",espaceTemporaire:1000000,
    taillePage:4096,pages:2,pagesLibres:0,autoVacuum:"none",journal:"delete",stat1:1,stat4:null,tables:1,index:0}};

const appels=[];
const encodeur=new TextEncoder();
const ok=r=>({ok:true,headers:{get:()=>"application/json; charset=utf-8"},json:async()=>r});
// Réponse NDJSON : paquets d’étape puis bilan ; « garder » laisse le flux ouvert jusqu’à finir().
let ouvert=null;
function flux(paquets,garder=false) {
  let controleur;
  const body=new ReadableStream({start(c){
    controleur=c;
    for(const p of paquets)c.enqueue(encodeur.encode(JSON.stringify(p)+"\n"));
    if(!garder)c.close();
  }});
  if(garder) ouvert=p=>{ ouvert=null; controleur.enqueue(encodeur.encode(JSON.stringify(p)+"\n")); controleur.close(); };
  return {ok:true,headers:{get:()=>"application/x-ndjson; charset=utf-8"},body};
}
// Réponses des opérations, dans l’ordre des appels.
const prevues=[];
const prevoir=(route,reponse)=>prevues.push({route,reponse});
global.fetch=async (url,opt)=>{
  const p=opt?JSON.parse(opt.body):{};
  if(url.startsWith("/api/schema/complements?"))return ok(complements);
  appels.push({url,...p});
  if(url==="/api/capacites")return ok({sqlite:"3.43.2",dossier:"D:\\essais",powershell:"7.5",lectureSeule:false,compile_options:[],function_list:[],module_list:[]});
  if(url==="/api/sessions")return ok([base,archive]);
  if(url==="/api/presence")return ok({});
  if(url.startsWith("/api/schema?id="))return ok([table]);
  if(url.startsWith("/api/dossier?"))return ok({chemin:"D:\\essais",entrees:[]});
  if(url==="/api/modules/maintenance/etat")return ok(structuredClone(etats[p.id]));
  if(url==="/api/modules/maintenance/interrompre"){
    const fin=ouvert;
    fin?.({messages:[],erreur:"Contrôle interrompu avant la fin : aucun résultat.",interrompue:true,operation:"integrity_check",dureeMs:1500});
    return ok({interrompu:!!fin});
  }
  if(url.startsWith("/api/modules/maintenance/")){
    const attendu=prevues.shift();
    assert.ok(attendu,"Appel imprévu : "+url+" "+JSON.stringify(p));
    assert.equal(url,"/api/modules/maintenance/"+attendu.route);
    return typeof attendu.reponse==="function" ? attendu.reponse(p) : attendu.reponse;
  }
  throw Error(url);
};
const tour=()=>new Promise(ok=>setImmediate(ok));
const attendre=async (condition,message)=>{
  for(let i=0;i<300;i++){ if(condition()) return; await tour(); }
  assert.fail(message);
};
const actif=()=>root.querySelectorAll(".document-contenu").find(e=>!e.hidden);
const bouton=(texte,zone=root)=>{
  const b=zone.querySelectorAll("button").find(e=>e.textContent===texte||e.title===texte);
  assert.ok(b,"Bouton absent "+texte+" | "+zone.textContent.slice(0,400));
  return b;
};
const geste=(el,type,props={})=>el.events[type].call(el,{type,target:el,currentTarget:el,preventDefault(){},stopPropagation(){},...props});
const touche=async (key)=>{
  let capture=false;
  ecoute.keydown({key,ctrlKey:false,altKey:false,shiftKey:false,preventDefault(){capture=true}});
  assert.equal(capture,true);
  await tour();
};
const noeud=nom=>root.querySelector(".arbre")?.querySelectorAll(".noeud-ligne").find(el=>el.querySelector(".noeud-nom")?.textContent===nom);
const menuDe=el=>{ geste(el,"contextmenu"); return document.getElementById("menu-modules"); };
const libelles=zone=>zone.querySelectorAll("button").map(b=>b.textContent);
const appelsDe=route=>appels.filter(a=>a.url==="/api/modules/maintenance/"+route);
const texte=(classe,zone=actif())=>zone.querySelectorAll("."+classe).map(e=>e.textContent).join(" | ");
const lignesTableau=zone=>zone.querySelector("tbody").children.map(tr=>tr.children.map(td=>td.textContent));
const entetesTableau=zone=>zone.querySelector("thead").querySelectorAll("th").map(th=>th.textContent);
const section=cle=>actif().querySelector(".mt-"+cle);
const fin=(bilan,dureeMs=40)=>flux([{etape:bilan.operation||"x",ecouleMs:3},{...bilan,fin:true,messages:[],dureeMs}]);
const saisir=(el,valeur,type="input")=>{ el.value=valeur; geste(el,type); };

(async()=>{
  for(const [nom,source] of Object.entries(ressources))vm.runInThisContext(source,{filename:nom});
  await attendre(()=>noeud(table.nom),"Explorateur non rendu");

  // Menus : « Maintenance… » sur la base seulement, REINDEX et ANALYZE sur les tables et les index.
  let menu=menuDe(noeud(base.nom));
  const surBase=libelles(menu);
  assert.ok(surBase.includes("Maintenance…"),surBase.join(", "));
  assert.ok(surBase.indexOf("Maintenance…")>surBase.indexOf("Sauvegarder la base…"));
  assert.ok(!surBase.includes("Reconstruire les index (REINDEX)"));
  await touche("Escape");
  menu=menuDe(noeud(table.nom));
  const surTable=libelles(menu);
  assert.ok(surTable.includes("Reconstruire les index (REINDEX)") && surTable.includes("Analyser (ANALYZE)"),surTable.join(", "));
  assert.ok(!surTable.includes("Maintenance…"));
  assert.equal(bouton("Reconstruire les index (REINDEX)",menu).disabled,false);
  await touche("Escape");
  noeud("Index").click();await tour();
  menu=menuDe(noeud("ix_nom"));
  assert.ok(libelles(menu).includes("Analyser (ANALYZE)"));
  await touche("Escape");
  // Un index automatique n’a pas de menu.
  assert.equal(noeud("sqlite_autoindex_clients_1").events.contextmenu,undefined);

  // Ouverture : titre, état lu sur la connexion dédiée, sections.
  bouton("Maintenance…",menuDe(noeud(base.nom))).click();
  await attendre(()=>actif()?.querySelector(".corps-maintenance") && appelsDe("etat").length===1 && !actif().textContent.includes("Lecture…"),"Document non ouvert");
  assert.equal(appelsDe("etat")[0].id,"base");
  assert.equal(actif().querySelector("h2").textContent,"Maintenance · ventes été.sqlite");
  assert.ok(root.querySelectorAll(".onglet-doc").some(o=>o.querySelector(".nom")?.textContent==="Maintenance · ventes été.sqlite"));
  const entete=actif().querySelector(".mt-etat").textContent;
  assert.match(entete,/D:\\essais\\ventes été\.sqlite/);
  assert.match(entete,/3,1\sMio · 806 pages × 4\s096 octets/);
  assert.match(entete,/775 \(3\sMio\)/);
  assert.match(entete,/WAL · fichier -wal : 273,6\sKio/);
  assert.match(entete,/sqlite_stat1 absente · sqlite_stat4 absente/);
  assert.match(entete,/SQLite 3\.43\.2/);
  assert.deepEqual(actif().querySelectorAll("h3").map(e=>e.textContent),["Intégrité","Statistiques et index","Compactage","Journal WAL"]);

  // quick_check : progression puis « Aucun problème » explicite ; l’état est relu après l’opération.
  prevoir("integrite",fin({operation:"quick_check",controle:"quick_check",maximum:100,nombre:0,problemes:[],tronque:false},1234));
  bouton("Vérification rapide (quick_check)",actif()).click();
  await attendre(()=>section("integrite").querySelector(".bandeau-succes") && appelsDe("etat").length===2,"Bilan quick_check absent");
  const q=appelsDe("integrite")[0];
  assert.equal(q.id,"base");
  assert.equal(q.controle,"quick_check");
  assert.equal(q.maximum,100);
  assert.match(q.travail,/^[0-9a-f]{32}$/);
  assert.match(texte("bandeau-succes",section("integrite")),/^Aucun problème · quick_check · 1,2 s$/);
  assert.match(root.querySelector(".barre-etat").textContent,/quick_check terminé/);

  // integrity_check en cours : progression, autres boutons bloqués, Arrêter interrompt le même travail.
  prevoir("integrite",()=>flux([{etape:"integrity_check",ecouleMs:1200}],true));
  bouton("Vérification complète (integrity_check)",actif()).click();
  await attendre(()=>section("integrite").querySelector(".mt-progression")?.textContent.includes("1,2 s"),"Progression absente");
  assert.match(section("integrite").querySelector(".mt-progression").textContent,/integrity_check en cours · 1,2 s/);
  assert.ok(section("integrite").querySelector(".progression"));
  assert.equal(bouton("REINDEX",actif()).disabled,true);
  assert.equal(bouton("TRUNCATE",actif()).disabled,true);
  assert.ok(root.querySelector(".rotation-sql"),"Onglet sans indicateur d’exécution");
  const enCours=appelsDe("integrite")[1].travail;
  bouton("Arrêter",section("integrite")).click();
  await attendre(()=>!section("integrite").querySelector(".mt-progression"),"Arrêt sans effet");
  assert.equal(appels.find(a=>a.url==="/api/modules/maintenance/interrompre").travail,enCours);
  assert.match(texte("bandeau-info",section("integrite")),/Contrôle interrompu avant la fin : aucun résultat\./);
  assert.equal(bouton("REINDEX",actif()).disabled,false);

  // integrity_check limité à 5 erreurs : rapport par nature, objet et détail.
  const maximum=section("integrite").querySelectorAll("input").find(e=>e.type==="number");
  saisir(maximum,"5","change");
  prevoir("integrite",fin({operation:"integrity_check",controle:"integrity_check",maximum:5,nombre:5,tronque:true,problemes:[
    {nature:"structure",message:"Tree 2 page 3 cell 0: Offset 65535 out of range 8..4092",objet:"clients",type:"table",table:"clients"},
    {nature:"index",message:"row 12 missing from index ix_nom",objet:"ix_nom",type:"index",table:"clients"},
    {nature:"nul",message:"NULL value in clients.nom",objet:"clients",type:"table",table:"clients",colonne:"nom"},
    {nature:"pages",message:"Page 9: never used"},
    {nature:"autre",message:"Fragmentation of 3 bytes reported as 0 on page 3"}]}));
  bouton("Vérification complète (integrity_check)",actif()).click();
  await attendre(()=>section("integrite").querySelector(".mt-tableau"),"Rapport integrity_check absent");
  assert.equal(appelsDe("integrite")[2].maximum,5);
  assert.match(texte("bandeau-avert",section("integrite")),/^5 problèmes · integrity_check · 40 ms · limite atteinte : le contrôle s’est arrêté après 5 erreurs/);
  assert.deepEqual(entetesTableau(section("integrite")),["Nature","Objet","Détail"]);
  assert.deepEqual(lignesTableau(section("integrite")),[
    ["Structure des pages","table clients","Tree 2 page 3 cell 0: Offset 65535 out of range 8..4092"],
    ["Index","index ix_nom (table clients)","row 12 missing from index ix_nom"],
    ["NOT NULL","table clients, colonne nom","NULL value in clients.nom"],
    ["Pages libres ou orphelines","base entière","Page 9: never used"],
    ["Autre","base entière","Fragmentation of 3 bytes reported as 0 on page 3"]]);

  // foreign_key_check : table, ligne fautive, clé et valeurs.
  prevoir("integrite",fin({operation:"foreign_key_check",controle:"foreign_key_check",maximum:5,nombre:2,tronque:false,problemes:[
    {nature:"cle",table:"commandes",rowid:7,parent:"clients",fkid:0,colonnes:["client"],references:[null],valeurs:[42]},
    {nature:"cle",table:"lignes",rowid:null,parent:"commandes",fkid:0,colonnes:["cmd","num"],references:["id","num"]}]}));
  bouton("Clés étrangères (foreign_key_check)",actif()).click();
  await attendre(()=>texte("bandeau-avert",section("integrite")).startsWith("2 problèmes"),"Rapport foreign_key_check absent");
  assert.deepEqual(entetesTableau(section("integrite")),["Table","Ligne (rowid)","Clé étrangère","Valeurs de la ligne fautive"]);
  assert.deepEqual(lignesTableau(section("integrite")),[
    ["commandes","7","(client) → clients (clé primaire)","client = 42"],
    ["lignes","sans rowid","(cmd, num) → commandes (id, num)",""]]);

  // Statistiques : ANALYZE crée sqlite_stat1 et relit le schéma ; optimize nomme les tables réanalysées.
  const schemas=()=>appels.filter(a=>a.url==="/api/schema?id=base").length;
  const schemasAvant=schemas();
  prevoir("statistiques",fin({operation:"analyze",action:"analyze",stat1:2,stat4:null,statCreees:true},42));
  bouton("ANALYZE",actif()).click();
  await attendre(()=>section("statistiques").querySelector(".bandeau-succes") && schemas()>schemasAvant,"Bilan ANALYZE absent");
  assert.deepEqual(Object.keys(appelsDe("statistiques")[0]).sort(),["action","id","travail","url"]);
  assert.equal(appelsDe("statistiques")[0].action,"analyze");
  assert.match(texte("bandeau-succes",section("statistiques")),/ANALYZE de toute la base terminé · 42 ms/);
  assert.match(texte("bandeau-succes",section("statistiques")),/sqlite_stat1 : 2 lignes \(créée par cette opération\) · sqlite_stat4 absente/);
  prevoir("statistiques",fin({operation:"optimize",action:"optimize",indexExamines:2,analyses:['ANALYZE "main"."clients"'],stat1:2,stat4:null,statCreees:false}));
  bouton("PRAGMA optimize",actif()).click();
  await attendre(()=>texte("bandeau-succes",section("statistiques")).includes("PRAGMA optimize terminé"),"Bilan optimize absent");
  assert.match(texte("bandeau-succes",section("statistiques")),/Tables réanalysées : "main"\."clients"/);
  assert.match(texte("bandeau-succes",section("statistiques")),/Index examinés : 2/);
  prevoir("statistiques",fin({operation:"reindex",action:"reindex",index:2,stat1:2,stat4:null,statCreees:false}));
  bouton("REINDEX",actif()).click();
  await attendre(()=>texte("bandeau-succes",section("statistiques")).includes("REINDEX de toute la base terminé"),"Bilan REINDEX absent");
  assert.match(texte("bandeau-succes",section("statistiques")),/2 index reconstruits/);

  // VACUUM : confirmation explicite ; un refus n’envoie rien.
  const compactage=()=>section("compactage");
  assert.deepEqual(entetesTableau(compactage()),["","Actuellement"]);
  assert.deepEqual(lignesTableau(compactage()).map(l=>l[0]),["Taille du fichier","Pages","Pages libres"]);
  assert.match(compactage().textContent,/Espace nécessaire : jusqu’à 3,1\sMio dans le dossier temporaire \(C:\\Temp\\, 13,9\sGio libres\)/);
  accord=false;
  bouton("VACUUM…",actif()).click();await tour();
  assert.equal(appelsDe("vacuum").length,0);
  assert.match(confirmations.at(-1),/^Le VACUUM réécrit toute la base « ventes été\.sqlite » \(3,1\sMio\)\. /);
  assert.match(confirmations.at(-1),/Lancer le VACUUM \?$/);
  accord=true;
  saisir(compactage().querySelector("select"),"incremental","change");
  prevoir("vacuum",fin({operation:"vacuum",journal:"wal",
    avant:{octets:3301376,pages:806,pagesLibres:775,taillePage:4096,autoVacuum:"none",octetsWal:0},
    apres:{octets:126976,pages:31,pagesLibres:0,taillePage:4096,autoVacuum:"incremental",octetsWal:0}},143));
  bouton("VACUUM…",actif()).click();
  await attendre(()=>compactage().querySelector(".bandeau-succes"),"Bilan VACUUM absent");
  assert.match(confirmations.at(-1),/auto_vacuum passera de NONE à INCREMENTAL\./);
  assert.equal(appelsDe("vacuum")[0].accord,true);
  assert.equal(appelsDe("vacuum")[0].autoVacuum,"incremental");
  assert.deepEqual(entetesTableau(compactage()),["","Avant","Après"]);
  assert.deepEqual(lignesTableau(compactage())[2],["Pages libres","775","0"]);
  const bilanVacuum=texte("bandeau-succes",compactage());
  assert.match(bilanVacuum,/VACUUM terminé · 143 ms/);
  assert.match(bilanVacuum,/Taille du fichier : 3,1\sMio → 124\sKio \(gain 3\sMio, 96 %\)/);
  assert.match(bilanVacuum,/auto_vacuum : NONE → INCREMENTAL/);
  assert.match(bilanVacuum,/le fichier -wal garde au moins la taille de la base compactée jusqu’à un point de contrôle TRUNCATE/);

  // Transaction ouverte : refus du serveur (409) affiché, puis bouton désactivé d’après l’état.
  const motif="Une transaction est ouverte sur cette base dans un onglet de la page (fenêtre de requête ou connexion de la base). Validez-la (COMMIT) ou annulez-la (ROLLBACK), puis relancez le VACUUM.";
  prevoir("vacuum",{ok:false,status:409,headers:{get:()=>"application/json"},json:async()=>({erreur:motif,position:-1,code:0,dureeMs:0})});
  bouton("VACUUM…",actif()).click();
  await attendre(()=>compactage().querySelector(".bandeau-erreur"),"Refus 409 non affiché");
  assert.equal(texte("bandeau-erreur",compactage()),motif);
  etats.base.transaction=motif;
  bouton("Actualiser",actif()).click();
  await attendre(()=>actif().querySelector(".mt-entete").querySelector(".bandeau-avert"),"Transaction non signalée");
  assert.equal(actif().querySelector(".mt-entete").querySelector(".bandeau-avert").textContent,motif);
  assert.equal(bouton("VACUUM…",actif()).disabled,true);
  assert.equal(bouton("VACUUM…",actif()).title,motif);
  etats.base.transaction=null;

  // VACUUM INTO : nom proposé à côté de la base, confirmation du remplacement, bilan de la copie.
  const destination=()=>compactage().querySelector(".mt-destination").querySelector("input");
  assert.match(destination().value,/^D:\\essais\\ventes été_compacte_\d{8}_\d{6}\.sqlite$/);
  const copie="D:\\essais\\copie.sqlite";
  saisir(destination(),copie);
  prevoir("vacuum-into",p=>{ assert.equal(p.chemin,copie); assert.equal(p.remplacer,false); return ok({confirmer:true,chemin:copie}); });
  prevoir("vacuum-into",p=>{ assert.equal(p.remplacer,true); return fin({operation:"vacuum-into",chemin:copie,
    source:{octets:126976,pages:31,pagesLibres:0,taillePage:4096,autoVacuum:"incremental"},
    copie:{chemin:copie,octets:176128,pages:43,pagesLibres:0,taillePage:4096,journal:"delete"}}); });
  bouton("Créer la copie compacte",actif()).click();
  await attendre(()=>texte("bandeau-succes",compactage()).includes("VACUUM INTO terminé"),"Bilan VACUUM INTO absent");
  assert.ok(confirmations.includes("Remplacer le fichier existant « D:\\essais\\copie.sqlite » ?"));
  assert.match(texte("bandeau-succes",compactage()),/Copie compacte créée : D:\\essais\\copie\.sqlite · 172\sKio · 43 pages/);
  assert.deepEqual(entetesTableau(compactage()),["","Base","Copie compacte"]);
  // Destination vide : message, aucun appel.
  saisir(destination(),"  ");
  const intos=appelsDe("vacuum-into").length;
  bouton("Créer la copie compacte",actif()).click();await tour();
  assert.equal(appelsDe("vacuum-into").length,intos);
  assert.equal(texte("bandeau-erreur",compactage()),"Indiquez le fichier de la copie compacte.");
  // Parcourir : dialogue d’enregistrement du socle, dans le dossier de la destination.
  saisir(destination(),"D:\\essais\\copie.sqlite");
  bouton("Parcourir…",compactage()).click();
  await attendre(()=>document.getElementById("choix-fichier")?.open && appels.some(a=>a.url.startsWith("/api/dossier?")),"Dialogue absent");
  assert.ok(appels.some(a=>a.url==="/api/dossier?chemin="+encodeURIComponent("D:\\essais\\copie.sqlite")+"&type=bases&parentSiFichier=1"));
  const dialogue=document.getElementById("choix-fichier");
  const enregistrer=()=>dialogue.querySelector(".modale-pied").querySelector(".btn-principal");
  await attendre(()=>!enregistrer().disabled && dialogue.querySelector("input")?.value==="copie.sqlite","Nom proposé absent");
  assert.match(dialogue.querySelector("h2").textContent,/Choisir le fichier de la copie compacte/);
  saisir(dialogue.querySelector("input"),"autre copie.db");
  enregistrer().click();
  await attendre(()=>destination().value==="D:\\essais\\autre copie.db","Destination non reprise");

  // Avant 3.27 : VACUUM INTO désactivé, avec l’explication du serveur.
  etats.base.vacuumInto=false;
  etats.base.motifVacuumInto="VACUUM INTO demande SQLite 3.27 ou plus récent ; version présente : 3.23.2.";
  bouton("Actualiser",actif()).click();
  await attendre(()=>texte("bandeau-info",compactage()).includes("3.27"),"Motif VACUUM INTO absent");
  assert.equal(bouton("Créer la copie compacte",actif()).disabled,true);
  assert.equal(destination().disabled,true);
  etats.base.vacuumInto=true;
  etats.base.motifVacuumInto=null;

  // incremental_vacuum : seulement en auto_vacuum INCREMENTAL.
  assert.match(compactage().textContent,/Disponible seulement quand auto_vacuum vaut INCREMENTAL ; cette base est en INCREMENTAL|cette base est en NONE/);
  etats.base.autoVacuum="incremental";
  bouton("Actualiser",actif()).click();
  await attendre(()=>compactage().querySelectorAll("button").some(b=>b.textContent==="Libérer les pages"),"incremental_vacuum absent");
  saisir(compactage().querySelectorAll("input").find(e=>e.type==="number"),"3","change");
  // Arrêt arrivé après la validation par SQLite (arretTardif) : bilan affiché, avec une information.
  prevoir("vacuum-incremental",fin({operation:"vacuum-incremental",pagesDemandees:3,journal:"wal",arretTardif:true,
    avant:{octets:126976,pages:56,pagesLibres:7,taillePage:4096,autoVacuum:"incremental"},
    apres:{octets:126976,pages:53,pagesLibres:4,taillePage:4096,autoVacuum:"incremental"}}));
  bouton("Libérer les pages",actif()).click();
  await attendre(()=>texte("bandeau-succes",compactage()).includes("incremental_vacuum(3) terminé"),"Bilan incremental_vacuum absent");
  assert.equal(appelsDe("vacuum-incremental")[0].pages,3);
  assert.match(texte("bandeau-succes",compactage()),/Pages libres : 7 → 4/);
  assert.match(texte("bandeau-succes",compactage()),/3 pages libérées/);
  assert.equal(texte("bandeau-info",compactage()),"L’arrêt est arrivé trop tard : SQLite avait déjà validé l’opération, qui est allée à son terme.");

  // Journal WAL : quatre modes, trois nombres expliqués, TRUNCATE ramène le journal à zéro.
  const wal=()=>section("wal");
  for(const m of ["PASSIVE","FULL","RESTART","TRUNCATE"]) assert.equal(bouton(m,wal()).disabled,false);
  prevoir("checkpoint",fin({operation:"checkpoint",mode:"TRUNCATE",bloque:0,trames:0,recopiees:0,octetsWalAvant:280192,octetsWalApres:0,octets:217088,taillePage:4096}));
  bouton("TRUNCATE",wal()).click();
  await attendre(()=>wal().querySelector(".bandeau-succes"),"Bilan checkpoint absent");
  assert.equal(appelsDe("checkpoint")[0].mode,"TRUNCATE");
  const chiffres=wal().querySelector(".mt-chiffres");
  assert.deepEqual(chiffres.querySelectorAll("dt").map(e=>e.textContent),["Bloqué","Trames du journal","Trames recopiées","Fichier -wal"]);
  assert.match(chiffres.textContent,/273,6\sKio → 0 octets/);
  assert.match(chiffres.textContent,/1 si le point de contrôle n’a pas pu aller au bout/);
  assert.match(wal().textContent,/Après un TRUNCATE réussi, le journal est vide/);
  prevoir("checkpoint",fin({operation:"checkpoint",mode:"FULL",bloque:1,trames:12,recopiees:5,octetsWalAvant:53000,octetsWalApres:53000,octets:217088,taillePage:4096}));
  bouton("FULL",wal()).click();
  await attendre(()=>wal().querySelector(".bandeau-avert"),"Point de contrôle bloqué non signalé");
  assert.deepEqual(wal().querySelector(".mt-chiffres").querySelectorAll("dd").filter(e=>e.className==="nombre").map(e=>e.textContent).slice(0,3),["1","12","5"]);

  // Par objet : REINDEX d’une table, ANALYZE d’un index, dans le même document.
  const documents=()=>root.querySelectorAll(".document-contenu").length;
  const nombreDocuments=documents();
  prevoir("statistiques",p=>{ assert.deepEqual([p.action,p.type,p.nom],["reindex","table","clients"]);
    return fin({operation:"reindex",action:"reindex",objet:"clients",type:"table",table:"clients",index:1,stat1:2,stat4:null,statCreees:false}); });
  bouton("Reconstruire les index (REINDEX)",menuDe(noeud(table.nom))).click();
  await attendre(()=>texte("bandeau-succes",section("statistiques")).includes("REINDEX de la table « clients » terminé"),"REINDEX de table absent");
  assert.equal(documents(),nombreDocuments);
  assert.ok(section("statistiques").querySelector(".bandeau-succes").querySelectorAll("li").some(li=>li.textContent==="1 index reconstruit"));
  prevoir("statistiques",p=>{ assert.deepEqual([p.action,p.type,p.nom],["analyze","index","ix_nom"]);
    return fin({operation:"analyze",action:"analyze",objet:"ix_nom",type:"index",table:"clients",lignesStat1:1,stat1:2,stat4:null,statCreees:false}); });
  bouton("Analyser (ANALYZE)",menuDe(noeud("ix_nom"))).click();
  await attendre(()=>texte("bandeau-succes",section("statistiques")).includes("ANALYZE de l’index « ix_nom » terminé"),"ANALYZE d’index absent");
  assert.match(texte("bandeau-succes",section("statistiques")),/Lignes de l’objet dans sqlite_stat1 : 1/);
  // Une opération en cours : la demande par objet est refusée avec un message, sans appel.
  prevoir("integrite",()=>flux([{etape:"integrity_check",ecouleMs:10}],true));
  bouton("Vérification complète (integrity_check)",actif()).click();
  await attendre(()=>section("integrite").querySelector(".mt-progression"),"Opération longue absente");
  const stats=appelsDe("statistiques").length;
  bouton("Analyser (ANALYZE)",menuDe(noeud(table.nom))).click();
  await attendre(()=>texte("bandeau-info",section("statistiques")).includes("déjà en cours"),"Refus non signalé");
  assert.equal(appelsDe("statistiques").length,stats);
  // Fermer pendant l’opération : confirmation ; un refus garde le document.
  const fermer=()=>root.querySelectorAll(".onglet-doc").find(o=>o.querySelector(".nom")?.textContent==="Maintenance · ventes été.sqlite")?.querySelector(".btn-icone");
  accord=false;
  fermer().click();
  await attendre(()=>confirmations.at(-1)==="Une opération de maintenance est en cours. L’arrêter et fermer ?","Confirmation de fermeture absente");
  await tour();
  assert.ok(fermer(),"Document fermé malgré le refus");
  accord=true;
  const interruptions=appels.filter(a=>a.url==="/api/modules/maintenance/interrompre").length;
  fermer().click();
  await attendre(()=>!fermer(),"Document non fermé");
  assert.equal(appels.filter(a=>a.url==="/api/modules/maintenance/interrompre").length,interruptions+1);
  assert.equal(ouvert,null,"Flux non terminé par l’arrêt");

  // Lecture seule : menus d’objet désactivés, écritures désactivées, contrôles permis.
  noeud(archive.nom).click();
  await attendre(()=>appels.some(a=>a.url==="/api/schema?id=ro") && noeud(table.nom),"Base en lecture seule non choisie");
  await tour();
  menu=menuDe(noeud(table.nom));
  assert.equal(bouton("Reconstruire les index (REINDEX)",menu).disabled,true);
  assert.equal(bouton("Analyser (ANALYZE)",menu).disabled,true);
  await touche("Escape");
  bouton("Maintenance…",menuDe(noeud(archive.nom))).click();
  await attendre(()=>actif()?.querySelector("h2")?.textContent==="Maintenance · archives.sqlite" && appelsDe("etat").some(a=>a.id==="ro") && !actif().textContent.includes("Lecture…"),"Document de la base en lecture seule absent");
  assert.match(texte("bandeau-info"),/Base ouverte en lecture seule : seuls les contrôles d’intégrité sont permis\./);
  for(const b of ["ANALYZE","PRAGMA optimize","REINDEX","VACUUM…","Créer la copie compacte"]) assert.equal(bouton(b,actif()).disabled,true,b);
  assert.match(bouton("ANALYZE",actif()).title,/Indisponible en lecture seule/);
  assert.equal(compactage().querySelector("select").disabled,true);
  assert.match(section("wal").textContent,/La base n’est pas en mode WAL \(journal_mode = DELETE\)/);
  prevoir("integrite",p=>{ assert.equal(p.id,"ro"); return fin({operation:"quick_check",controle:"quick_check",maximum:100,nombre:0,problemes:[],tronque:false}); });
  bouton("Vérification rapide (quick_check)",actif()).click();
  await attendre(()=>section("integrite").querySelector(".bandeau-succes"),"quick_check en lecture seule refusé");
  assert.equal(prevues.length,0,"Réponses prévues non consommées");
  // Repère sans accent : la console de Windows PowerShell 5.1 peut décoder la sortie de node autrement qu’en UTF-8.
  console.log("Parcours complet");
})().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>process.exit());
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie=& node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join "`n")
        # Le scénario doit aller jusqu’au bout : une sortie anticipée ne passe pas pour un succès.
        ($sortie -join "`n") | Should -Match 'Parcours complet'
    }
}
