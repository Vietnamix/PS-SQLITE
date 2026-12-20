"use strict";
// Brouillons des fenêtres SQL dans la page (F-093), avec Preact, la fenêtre SQL et un DOM simulé.
// node brouillons-front.cjs <ressources.json> <ecriture|recuperation|inactif|lecture|liberation>
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
const scenario=process.argv[3];

// DOM minimal repris du contrôle de la fenêtre SQL.
class Element {
  constructor(tag,data="") {
    this.localName=tag;this.nodeType=tag?1:3;this.data=data;
    this.childNodes=[];this.dataset={}; this.className="";
    this.style={setProperty(n,v){this[n]=v}}; this.scrollTop=0;this.clientHeight=790;
    for (const n of ["select","dragstart","drop","auxclick","dblclick","keydown","scroll"]) this["on"+n]=null;
    this.events={};this.oncontextmenu=null;this.value='';this.readOnly=false;this.disabled=false;this.hidden=false;this.onclick=null;this.oninput=null;this.onchange=null;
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
  click(){if(!this.disabled)return this.events.click?.call(this,{type:"click",target:this,currentTarget:this})}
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

// Plusieurs écouteurs par événement, dans l'ordre d'inscription : le socle, puis le module.
const ecoutes={fenetre:{},document:{}};
const inscrire=cible=>(n,f)=>{ (ecoutes[cible][n] ??= []).push(f); };
const emettre=async (cible,n,e={})=>{ for (const f of ecoutes[cible][n] || []) await f(e); };
global.window=global;
global.addEventListener=inscrire("fenetre");
global.removeEventListener=()=>{};
// Les délais de 2 s des brouillons et les intervalles de 30 s sont déclenchés par l'essai.
const vraiDelai=global.setTimeout, vraiEffacerDelai=global.clearTimeout;
const vraiIntervalle=global.setInterval, vraiEffacerIntervalle=global.clearInterval;
const delais=new Map(), intervalles=new Map();
let prochainId=0;
global.setTimeout=(fn,ms,...a)=>{
  if (ms!==2000) return vraiDelai(fn,ms,...a);
  const id="delai-"+(++prochainId);
  delais.set(id,fn);
  return id;
};
global.clearTimeout=id=>{ if (typeof id==="string") delais.delete(id); else vraiEffacerDelai(id); };
global.setInterval=(fn,ms)=>{
  if (ms!==30000) return vraiIntervalle(fn,ms);
  const id="intervalle-"+(++prochainId);
  intervalles.set(id,fn);
  return id;
};
global.clearInterval=id=>{ if (typeof id==="string") intervalles.delete(id); else vraiEffacerIntervalle(id); };
global.innerWidth=1200;
global.innerHeight=800;
global.document={body:new Element("body"),documentElement:new Element("html"),readyState:"loading",visibilityState:"visible",
  addEventListener:inscrire("document"),removeEventListener:()=>{},
  getElementById:id=>id==="racine"?root:root.querySelectorAll("*").find(e=>e.id===id),
  createElement:n=>new Element(n),createElementNS:(_,n)=>new Element(n),createTextNode:s=>new Element(null,s)};
global.getComputedStyle=()=>({lineHeight:"21px",getPropertyValue:()=>"22px"});
global.ResizeObserver=class{observe(){} disconnect(){}};
const memoire=new Map();
global.localStorage={getItem:k=>memoire.get(k),setItem:(k,v)=>memoire.set(k,v)};
global.location={host:"localhost:8780"};
global.confirm=()=>true;
let copie=null;
Object.defineProperty(globalThis,"navigator",{configurable:true,value:{clipboard:{writeText:async t=>{ copie=t; }}}});

// Serveur simulé.
const base={id:"base",nom:"été.sqlite",chemin:"D:\\été.sqlite"};
const autre={id:"autre",nom:"Autre.sqlite",chemin:"D:\\Autre.sqlite",lectureSeule:true};
const appels=[], inattendues=[];
const ok=r=>({ok:true,json:async()=>r});
const refus=erreur=>({ok:false,json:async()=>({erreur})});
let liste={actif:true,dossier:"D:\\brouillons",brouillons:[]};
// Message d'erreur de la lecture de la liste, ou null pour la rendre.
let refusListe=null;
// regle(action, corps) : réponse des routes POST des brouillons ; undefined pour {}.
let regle=null;
let numeroOnglet=0;
global.fetch=async (url,opt)=>{
  const corps=opt?.body!==undefined ? JSON.parse(opt.body) : undefined;
  appels.push({url,corps,methode:opt?.method || "GET",keepalive:!!opt?.keepalive,
    octets:opt?.body!==undefined ? Buffer.byteLength(opt.body) : 0});
  if (url.startsWith("/api/modules/brouillons?page=")) return refusListe ? refus(refusListe) : ok(liste);
  if (url.startsWith("/api/modules/brouillons/")) {
    const r=regle?.(url.slice("/api/modules/brouillons/".length),corps);
    return r===undefined ? ok({}) : r;
  }
  if (url==="/api/capacites") return ok({sqlite:"3.43",dossier:"D:\\",compile_options:[],function_list:[],module_list:[]});
  if (url==="/api/sessions") return ok([base]);
  if (url==="/api/presence" || url==="/api/arret") return ok({});
  if (url==="/api/ouvrir") return corps.chemin===autre.chemin ? ok(autre) : refus("Fichier introuvable : "+corps.chemin);
  if (url.startsWith("/api/schema?")) return ok([]);
  if (url.startsWith("/api/schema/complements?")) return ok({systeme:[],virtuelles:[],index:[],declencheurs:[]});
  if (url.startsWith("/api/dossier?")) return ok({chemin:"D:\\",entrees:[]});
  if (url==="/api/modules/requete/ouvrir") return ok({id:"q"+(++numeroOnglet),nom:corps.id===autre.id ? autre.nom : base.nom});
  if (url==="/api/modules/requete/fermer") return ok({});
  if (url==="/api/modules/requete/enregistrer") return ok({nom:"été.sql",chemin:corps.chemin,confirmer:!corps.remplacer});
  inattendues.push(url);
  return refus("Route inattendue "+url);
};

const tour=()=>new Promise(ok=>setImmediate(ok));
const tours=async (n=8)=>{ for (let i=0;i<n;i++) await tour(); };
const actif=()=>root.querySelectorAll(".document-contenu").find(e=>!e.hidden);
const bouton=(texte,zone=root)=>{
  const b=zone.querySelectorAll("button").find(e=>e.textContent===texte||e.title===texte);
  assert.ok(b,"Bouton absent "+texte+" | "+zone.textContent.slice(0,400));
  return b;
};
const touche=async (key,ctrlKey=true,altKey=false)=>{
  let capture=false;
  await emettre("document","keydown",{key,ctrlKey,altKey,preventDefault(){capture=true}});
  assert.equal(capture,true,"raccourci "+key);
  await tours();
};
const saisir=(zone,texte)=>{
  zone.value=texte;
  zone.events.input.call(zone,{type:"input",target:zone,currentTarget:zone});
};
const choisirDialogue=async choix=>{
  const dialogue=document.body.querySelector("dialog");
  assert.ok(dialogue?.open,"dialogue attendu pour "+choix);
  bouton(choix,dialogue).onclick();
  await tours();
};
// Fin du délai de 2 s de tous les onglets en attente.
const ecouler=async ()=>{
  const liste=[...delais.values()];
  delais.clear();
  for (const f of liste) f();
  await tours();
};
const envois=action=>appels.filter(a=>a.url==="/api/modules/brouillons/"+action);
const tousEnvois=()=>appels.filter(a=>a.url.startsWith("/api/modules/brouillons/"));
const charger=async ()=>{
  for (const [nom,source] of Object.entries(ressources)) vm.runInThisContext(source,{filename:nom});
  await tours(12);
};
const onglets=()=>root.querySelector(".onglets-docs").textContent;

async function ecriture() {
  await charger();
  // Le crochet demarrer lit les brouillons une fois, après le chargement initial.
  const lectures=appels.filter(a=>a.url.startsWith("/api/modules/brouillons?page="));
  assert.equal(lectures.length,1);
  assert.equal(lectures[0].methode,"GET");
  const page=lectures[0].url.slice(lectures[0].url.indexOf("=")+1);
  assert.match(page,/^[0-9a-f]{32}$/);
  assert.ok(appels.indexOf(lectures[0])>appels.findIndex(a=>a.url==="/api/schema?id=base"));
  assert.equal(root.querySelectorAll(".brl-carte").length,0);
  assert.doesNotMatch(onglets(),/Brouillons récupérés/);
  // Seule la présence du socle tourne tant qu'aucun brouillon n'est écrit.
  assert.equal(intervalles.size,1);
  const socle=[...intervalles.keys()][0];
  const presences=()=>[...intervalles].filter(([id])=>id!==socle).map(([,f])=>f);

  await touche("n");
  const zone1=actif().querySelector("textarea");
  saisir(zone1,"SELECT 1");
  saisir(zone1,"SELECT 12");
  // Écriture différée : une seule minuterie par onglet, relancée à chaque frappe.
  assert.equal(tousEnvois().length,0);
  assert.equal(delais.size,1);
  await ecouler();
  assert.equal(envois("ecrire").length,1);
  const premier=envois("ecrire")[0];
  const cle1=premier.corps.cle;
  assert.match(cle1,/^[0-9a-f]{16}$/);
  assert.deepEqual(premier.corps,{page,cle:cle1,numero:1,base:"D:\\été.sqlite",lectureSeule:false,
    titre:"Requête 1 · été.sqlite",fichier:"",texte:"SELECT 12"});
  assert.equal(premier.keepalive,false);
  // Présence toutes les 30 s tant qu'un brouillon de la page est écrit.
  assert.equal(presences().length,1);
  await presences()[0]();
  await tours();
  assert.deepEqual(envois("presence").at(-1).corps,{page});
  await emettre("document","visibilitychange");
  await tours();
  assert.equal(envois("presence").length,2);
  await emettre("fenetre","pageshow",{persisted:true});
  await tours();
  assert.equal(envois("presence").length,3);

  // Retour au texte initial : le brouillon est supprimé et la présence s'arrête.
  saisir(zone1,"");
  await ecouler();
  assert.deepEqual(envois("supprimer").at(-1).corps,{page,cle:cle1,numero:2});
  assert.equal(presences().length,0);
  await emettre("document","visibilitychange");
  await tours();
  assert.equal(envois("presence").length,3);
  // Un texte blanc ne fait pas de brouillon.
  const avantBlanc=tousEnvois().length;
  saisir(zone1,"  \n ");
  await ecouler();
  assert.equal(tousEnvois().length,avantBlanc);

  // File des écritures : la suivante attend la précédente et reprend le texte du moment.
  let liberer=null;
  regle=action=>action==="ecrire" ? new Promise(r=>{ liberer=()=>r(ok({})); }) : undefined;
  saisir(zone1,"SELECT 2");
  await ecouler();
  assert.equal(envois("ecrire").length,2);
  assert.equal(envois("ecrire")[1].corps.numero,3);
  saisir(zone1,"SELECT 3");
  await ecouler();
  saisir(zone1,"SELECT 4");
  await ecouler();
  assert.equal(envois("ecrire").length,2);
  regle=null;
  liberer();
  await tours();
  assert.equal(envois("ecrire").length,3);
  assert.equal(envois("ecrire")[2].corps.texte,"SELECT 4");
  assert.equal(envois("ecrire")[2].corps.numero,4);

  // Une erreur réseau n'interrompt rien et ne s'affiche pas : nouvel essai au changement suivant.
  regle=action=>action==="ecrire" ? Promise.reject(new TypeError("Failed to fetch")) : undefined;
  saisir(zone1,"SELECT 5");
  await ecouler();
  assert.equal(envois("ecrire").at(-1).corps.texte,"SELECT 5");
  assert.equal(root.querySelector(".alerte"),undefined);
  assert.equal(zone1.readOnly,false);
  assert.equal(presences().length,1);
  regle=null;
  saisir(zone1,"SELECT 6");
  await ecouler();
  assert.equal(envois("ecrire").at(-1).corps.texte,"SELECT 6");
  assert.equal(envois("ecrire").at(-1).corps.numero,6);

  // Corps JSON de plus de 1 000 000 octets : pas de brouillon, l'ancien est supprimé.
  saisir(zone1,"SELECT 1;\n".repeat(100001));
  await ecouler();
  assert.deepEqual(envois("supprimer").at(-1).corps,{page,cle:cle1,numero:7});
  assert.equal(presences().length,0);
  saisir(zone1,"SELECT 7");
  await ecouler();
  assert.equal(envois("ecrire").at(-1).corps.numero,8);
  assert.equal(presences().length,1);

  // Deuxième onglet, puis enregistrement dans un fichier : brouillon supprimé, puis rattaché au fichier.
  await touche("n");
  const zone2=actif().querySelector("textarea");
  saisir(zone2,"SELECT 'deux'");
  await ecouler();
  const cle2=envois("ecrire").at(-1).corps.cle;
  assert.notEqual(cle2,cle1);
  assert.equal(envois("ecrire").at(-1).corps.titre,"Requête 2 · été.sqlite");
  await touche("s");
  const choix=document.getElementById("choix-fichier");
  assert.ok(choix.open);
  saisir(choix.querySelector("input"),"été.sql");
  bouton("Enregistrer",choix).click();
  await tours();
  assert.equal(appels.filter(a=>a.url==="/api/modules/requete/enregistrer").at(-1).corps.remplacer,true);
  await ecouler();
  assert.deepEqual(envois("supprimer").at(-1).corps,{page,cle:cle2,numero:2});
  saisir(zone2,"SELECT 'deux';");
  await ecouler();
  assert.deepEqual(envois("ecrire").at(-1).corps,{page,cle:cle2,numero:3,base:"D:\\été.sqlite",lectureSeule:false,
    titre:"été.sql",fichier:"D:\\été.sql",texte:"SELECT 'deux';"});

  // Fermeture de la base annulée par le second onglet : le premier ne perd pas son brouillon.
  const avantFermeture=envois("supprimer").length;
  bouton("Fermer la base").click();
  await tours();
  await choisirDialogue("Fermer sans enregistrer");
  await choisirDialogue("Ne pas fermer");
  assert.equal(envois("supprimer").length,avantFermeture);
  assert.equal(root.querySelectorAll("textarea").length,2);
  // Fermer sans enregistrer : le brouillon est supprimé avant la fermeture de la connexion.
  bouton("Fermer l’onglet Requête 1 · été.sqlite").click();
  await tours();
  await choisirDialogue("Fermer sans enregistrer");
  const oubli=envois("supprimer").at(-1);
  assert.deepEqual(oubli.corps,{page,cle:cle1,numero:9});
  const fermeture=appels.filter(a=>a.url==="/api/modules/requete/fermer").at(-1);
  assert.equal(fermeture.corps.onglet,"q1");
  assert.ok(appels.indexOf(oubli)<appels.indexOf(fermeture));
  assert.equal(envois("supprimer").length,avantFermeture+1);
  assert.equal(root.querySelectorAll("textarea").length,1);

  // Départ de la page : un onglet en attente, un à jour, un trop long pour keepalive.
  await touche("n");
  const zone3=actif().querySelector("textarea");
  saisir(zone3,"SELECT 'trois'");
  await ecouler();
  const cle3=envois("ecrire").at(-1).corps.cle;
  await touche("n");
  const zone4=actif().querySelector("textarea");
  saisir(zone4,"SELECT 'y';\n".repeat(6000));
  saisir(zone2,"SELECT 'deux';;");
  assert.equal(delais.size,2);
  const avantDepart=appels.length;
  await emettre("fenetre","pagehide",{persisted:true});
  assert.equal(appels.length,avantDepart);
  await emettre("fenetre","pagehide",{persisted:false});
  await tours();
  const depart=appels.slice(avantDepart);
  const derniers=depart.filter(a=>a.url.startsWith("/api/modules/brouillons/"));
  assert.deepEqual(derniers.map(a=>a.url),["/api/modules/brouillons/ecrire","/api/modules/brouillons/depart"]);
  assert.ok(derniers.every(a=>a.keepalive && a.methode==="POST"));
  assert.deepEqual(derniers[0].corps,{page,cle:cle2,numero:4,base:"D:\\été.sqlite",lectureSeule:false,
    titre:"été.sql",fichier:"D:\\été.sql",texte:"SELECT 'deux';;"});
  assert.deepEqual(derniers[1].corps,{page});
  assert.ok(derniers.reduce((n,a)=>n+a.octets,0)<60000);
  // Les fermetures de connexions du socle partent d'abord.
  assert.ok(depart.findIndex(a=>a.url==="/api/modules/requete/fermer")<depart.indexOf(derniers[0]));
  assert.equal(delais.size,0);

  // Quitter : chaque onglet abandonné perd son brouillon avant l'arrêt du serveur.
  const avantQuitter=appels.length;
  bouton("Quitter").click();
  await tours();
  for (let i=0;i<3;i++) await choisirDialogue("Fermer sans enregistrer");
  const quitter=appels.slice(avantQuitter);
  const suppressions=quitter.filter(a=>a.url==="/api/modules/brouillons/supprimer");
  assert.deepEqual(suppressions.map(a=>a.corps),[{page,cle:cle2,numero:5},{page,cle:cle3,numero:2}]);
  assert.equal(quitter.at(-1).url,"/api/arret");
  assert.equal(root.textContent,"PS-SQLITE est arrêté. Vous pouvez fermer cet onglet.");
}

async function recuperation() {
  const id=n=>"a".repeat(32)+"_1234_5678_"+"b".repeat(32)+"_k"+n;
  const date="2026-12-18T10:00:00.0000000+01:00";
  const brouillon=(n,contenu)=>({id:id(n),date,contenu:typeof contenu==="string" ? contenu : JSON.stringify(contenu)});
  const huit="L1\nL2\nL3\nL4\nL5\nL6\nL7\nL8";
  liste={actif:true,dossier:"D:\\brouillons",brouillons:[
    brouillon(1,{base:"D:\\ÉTÉ.SQLITE",lectureSeule:false,titre:"calcul.sql",fichier:"D:\\scripts\\calcul.sql",texte:"SELECT 1;\nSELECT 2;"}),
    brouillon(2,{base:"D:\\Autre.sqlite",lectureSeule:true,titre:"Requête 4 · Autre.sqlite",fichier:"",texte:huit}),
    brouillon(3,{base:"D:\\absente.sqlite",lectureSeule:false,titre:"",fichier:"",texte:"SELECT 3"}),
    brouillon(4,"{abime"),
    brouillon(5,{base:"D:\\été.sqlite",lectureSeule:false,titre:"Requête 9 · été.sqlite",fichier:"",texte:"SELECT 5"})]};
  await charger();
  assert.deepEqual(inattendues,[]);
  // Document global, ouvert après le chargement initial, sans session.
  assert.match(onglets(),/Brouillons récupérés/);
  const fenetre=root.querySelector(".brl-fenetre");
  assert.ok(fenetre);
  assert.equal(actif().querySelector(".brl-fenetre"),fenetre);
  const cartes=()=>root.querySelectorAll(".brl-carte");
  const carte=titre=>cartes().find(c=>c.querySelector(".brl-titre").textContent===titre);
  const libelles=c=>c.querySelectorAll("button").map(b=>b.textContent);
  assert.equal(cartes().length,5);
  const c1=carte("calcul.sql");
  assert.equal(c1.querySelector(".brl-base").textContent,"ÉTÉ.SQLITE");
  assert.equal(c1.querySelector(".brl-base").title,"D:\\ÉTÉ.SQLITE");
  assert.equal(c1.querySelector(".brl-fichier").textContent,"Fichier calcul.sql");
  assert.equal(c1.querySelector(".brl-fichier").title,"D:\\scripts\\calcul.sql");
  assert.ok(!isNaN(new Date(date)));
  assert.equal(c1.querySelector(".brl-date").textContent,new Date(date).toLocaleString("fr-FR",{dateStyle:"short",timeStyle:"medium"}));
  assert.deepEqual(libelles(c1),["Restaurer","Copier le texte","Ignorer"]);
  assert.match(c1.querySelector(".sql-extrait").textContent,/SELECT 1;.*SELECT 2;/s);
  const c2=carte("Requête 4 · Autre.sqlite");
  assert.equal(c2.querySelector(".brl-base").textContent,"Autre.sqlite · lecture seule");
  assert.equal(c2.querySelector(".brl-fichier"),undefined);
  // Extrait des premières lignes seulement.
  assert.match(c2.querySelector(".sql-extrait").textContent,/L6.*…/s);
  assert.doesNotMatch(c2.querySelector(".sql-extrait").textContent,/L7/);
  assert.ok(carte("Sans titre"));
  const c4=carte("Contenu illisible");
  assert.match(c4.className,/brl-illisible/);
  assert.deepEqual(libelles(c4),["Ignorer"]);
  assert.match(c4.textContent,/abîmé/);

  // Copier le texte.
  bouton("Copier le texte",c1).click();
  await tours();
  assert.equal(copie,"SELECT 1;\nSELECT 2;");
  assert.match(carte("calcul.sql").textContent,/Texte copié/);

  // Base introuvable : l'erreur reste sur la carte, rien n'est retiré ni ouvert.
  bouton("Restaurer",carte("Sans titre")).click();
  await tours();
  assert.deepEqual(appels.filter(a=>a.url==="/api/ouvrir").map(a=>a.corps),[{chemin:"D:\\absente.sqlite",lectureSeule:false}]);
  assert.equal(carte("Sans titre").querySelector(".brl-erreur").textContent,
    "La base n’a pas pu être ouverte : Fichier introuvable : D:\\absente.sqlite");
  assert.ok(libelles(carte("Sans titre")).includes("Restaurer"));
  assert.equal(envois("retirer").length,0);
  assert.equal(root.querySelectorAll("textarea").length,0);

  // Restaurer sur la base déjà ouverte (casse ignorée) : retrait seulement après l'écriture du nouveau brouillon.
  let liberer=null;
  regle=action=>action==="ecrire" ? new Promise(r=>{ liberer=()=>r(ok({})); }) : undefined;
  bouton("Restaurer",carte("calcul.sql")).click();
  await tours();
  assert.equal(appels.filter(a=>a.url==="/api/ouvrir").length,1);
  assert.equal(envois("ecrire").length,1);
  const nouveau=envois("ecrire")[0];
  assert.equal(nouveau.keepalive,false);
  assert.match(nouveau.corps.cle,/^[0-9a-f]{16}$/);
  assert.deepEqual({...nouveau.corps,page:undefined,cle:undefined},{page:undefined,cle:undefined,numero:1,
    base:"D:\\été.sqlite",lectureSeule:false,titre:"calcul.sql",fichier:"D:\\scripts\\calcul.sql",texte:"SELECT 1;\nSELECT 2;"});
  assert.equal(envois("retirer").length,0);
  // Pendant la restauration, les autres commandes de la liste attendent.
  assert.equal(bouton("Ignorer",carte("Sans titre")).disabled,true);
  assert.equal(bouton("Tout ignorer",fenetre).disabled,true);
  regle=null;
  liberer();
  await tours();
  assert.deepEqual(envois("retirer").map(a=>a.corps),[{id:id(1)}]);
  assert.ok(appels.indexOf(nouveau)<appels.indexOf(envois("retirer")[0]));
  assert.equal(carte("calcul.sql"),undefined);
  // L'onglet restauré compte comme modifié, porte le nom du fichier et en garde le chemin.
  assert.match(onglets(),/calcul\.sql\*/);
  assert.equal(actif().querySelector("textarea").value,"SELECT 1;\nSELECT 2;");
  assert.ok(actif().querySelectorAll("span").some(s=>s.title==="D:\\scripts\\calcul.sql"));

  // Base à ouvrir, puis écriture refusée : l'ancien brouillon est conservé.
  regle=action=>action==="ecrire" ? refus("Disque plein.") : undefined;
  bouton("Restaurer",carte("Requête 4 · Autre.sqlite")).click();
  await tours();
  regle=null;
  assert.deepEqual(appels.filter(a=>a.url==="/api/ouvrir").at(-1).corps,{chemin:"D:\\Autre.sqlite",lectureSeule:true});
  assert.equal(envois("ecrire").at(-1).corps.base,"D:\\Autre.sqlite");
  assert.equal(envois("ecrire").at(-1).corps.lectureSeule,true);
  assert.match(carte("Requête 4 · Autre.sqlite").querySelector(".brl-erreur").textContent,/nouveau brouillon n’a pas pu être écrit/);
  assert.deepEqual(libelles(carte("Requête 4 · Autre.sqlite")),["Copier le texte","Ignorer"]);
  assert.equal(envois("retirer").length,1);
  // Le document de récupération reste listé quand la base active change.
  assert.match(onglets(),/Brouillons récupérés/);

  // Ignorer un brouillon illisible.
  bouton("Ignorer",carte("Contenu illisible")).click();
  await tours();
  assert.deepEqual(envois("retirer").at(-1).corps,{id:id(4)});
  assert.equal(carte("Contenu illisible"),undefined);

  // Tout restaurer : le brouillon déjà repris est laissé, la base absente échoue encore, le dernier passe.
  bouton("Tout restaurer",fenetre).click();
  await tours(20);
  assert.deepEqual(envois("retirer").at(-1).corps,{id:id(5)});
  assert.equal(carte("Requête 9 · été.sqlite"),undefined);
  // Sans fichier, l'onglet restauré reprend son ancien titre et le nouveau brouillon le garde.
  assert.match(onglets(),/Requête 9 · été\.sqlite\*/);
  assert.equal(envois("ecrire").at(-1).corps.titre,"Requête 9 · été.sqlite");
  assert.equal(envois("ecrire").at(-1).corps.fichier,"");
  assert.match(carte("Sans titre").querySelector(".brl-erreur").textContent,/Fichier introuvable/);
  assert.match(carte("Requête 4 · Autre.sqlite").querySelector(".brl-erreur").textContent,/nouveau brouillon/);
  assert.equal(envois("retirer").length,3);

  // Tout ignorer, avec confirmation.
  let question=null;
  global.confirm=q=>{ question=q; return false; };
  bouton("Tout ignorer",fenetre).click();
  await tours();
  assert.equal(question,"Ignorer les 2 brouillons de cette liste ? Leur texte sera définitivement supprimé.");
  assert.equal(envois("retirer").length,3);
  global.confirm=q=>{ question=q; return true; };
  bouton("Tout ignorer",fenetre).click();
  await tours(12);
  assert.deepEqual(envois("retirer").slice(3).map(a=>a.corps),[{id:id(2)},{id:id(3)}]);
  assert.equal(cartes().length,0);
  assert.match(fenetre.textContent,/Tous les brouillons de cette liste ont été traités/);
  assert.deepEqual(inattendues,[]);
}

async function inactif() {
  // -SansHistorique : le serveur répond actif:false, la page n'envoie plus rien.
  liste={actif:false,dossier:null,brouillons:[]};
  await charger();
  assert.equal(appels.filter(a=>a.url.startsWith("/api/modules/brouillons?page=")).length,1);
  await touche("n");
  saisir(actif().querySelector("textarea"),"SELECT 1");
  assert.equal(delais.size,0);
  await ecouler();
  await emettre("fenetre","pagehide",{persisted:false});
  await tours();
  assert.equal(tousEnvois().length,0);
  assert.equal(intervalles.size,1);
  assert.equal(root.querySelectorAll(".brl-carte").length,0);
}

async function lecture() {
  // Liste refusée par le serveur : l'alerte commune le dit, sans bloquer le chargement ni les écritures.
  refusListe="Accès refusé au dossier des brouillons.";
  await charger();
  assert.equal(appels.filter(a=>a.url.startsWith("/api/modules/brouillons?page=")).length,1);
  const alerte=root.querySelector(".alerte");
  assert.ok(alerte,"alerte attendue");
  assert.equal(alerte.textContent,"Les brouillons laissés par une page précédente n’ont pas pu être lus : Accès refusé au dossier des brouillons.");
  assert.doesNotMatch(onglets(),/Brouillons récupérés/);
  // La base active est chargée et la fenêtre SQL écrit toujours son brouillon.
  assert.ok(appels.some(a=>a.url==="/api/schema?id=base"));
  await touche("n");
  saisir(actif().querySelector("textarea"),"SELECT 1");
  await ecouler();
  assert.equal(envois("ecrire").length,1);
  assert.equal(envois("ecrire")[0].corps.texte,"SELECT 1");
}

async function liberation() {
  // liberer, appelé seul par le socle, oublie aussi le brouillon avant de rendre la connexion.
  await charger();
  const page=appels.find(a=>a.url.startsWith("/api/modules/brouillons?page=")).url.split("=")[1];
  await touche("n");
  saisir(actif().querySelector("textarea"),"SELECT 1");
  await ecouler();
  const cle=envois("ecrire").at(-1).corps.cle;
  const documents=vm.runInThisContext("documents");
  const doc=documents.find(d=>d.module==="requete" && d.type==="sql");
  const sql=vm.runInThisContext("PSModules").modules().find(([id])=>id==="requete")[1].onglets.sql;
  await sql.liberer(doc.donnees);
  await tours();
  assert.deepEqual(envois("supprimer").map(a=>a.corps),[{page,cle,numero:2}]);
  assert.deepEqual(appels.filter(a=>a.url==="/api/modules/requete/fermer").map(a=>a.corps.onglet),["q1"]);
}

const scenarios={ecriture,recuperation,inactif,lecture,liberation};
assert.ok(scenarios[scenario],"Scénario inconnu "+scenario);
scenarios[scenario]().then(()=>{
  assert.deepEqual(inattendues,[]);
  console.log("Scénario "+scenario+" : réussi");
}).catch(e=>{ console.error(e); process.exitCode=1; });
