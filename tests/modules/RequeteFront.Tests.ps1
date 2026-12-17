BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Fenêtres SQL avec Preact et DOM simulé' {
    It 'exerce les menus, les raccourcis, la grille, les diagnostics et les choix de fermeture' {
        $ressources=[ordered]@{}
        foreach ($route in '/icones.js','/vendor/preact.umd.js','/vendor/htm.umd.js','/textes.js',
            '/editeur-sql.js','/grille.js','/registre.js','/textes/requete.js','/modules/requete.js','/application.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $json=Join-Path $TestDrive 'requete.json'
        $fichier=Join-Path $TestDrive 'requete.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
// DOM minimal adapté du contrôle du socle. Le rendu et les événements passent par Preact.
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
  click(){if(!this.disabled)return this.events.click?.call(this,{type:"click",target:this})}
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

const ecoute={},page={};
global.window=global;
const intervalle=global.setInterval, effacer=global.clearInterval;
let presence,refus=true;
global.setInterval=(fn,ms)=>ms===30000 ? (presence=fn) : intervalle(fn,ms);
global.clearInterval=id=>id===presence ? (presence=null) : effacer(id);
global.addEventListener=(n,f)=>page[n]=f;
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
const base={id:"base",nom:"été.sqlite",chemin:"D:\\été.sqlite"};
const objet={nom:'v"ue',type:"view",nombre:1,cles:[],colonnes:[{nom:'n"om'},{nom:"taille"}]};
const appels=[];
let numero=0,attendre,transaction=false;
global.fetch=async (url,opt)=>{
  const p=opt?JSON.parse(opt.body):{};
  appels.push({url,...p});
  const ok=r=>({ok:true,json:async()=>r});
  if(url==="/api/capacites")return ok({sqlite:"3.43",dossier:"D:\\",compile_options:[],function_list:[],module_list:[]});
  if(url==="/api/sessions")return ok([base]);
  if(url==="/api/ouvrir")return ok(base);
  if(url==="/api/presence" || url==="/api/arret"){
    assert.equal(opt.method,"POST");
    assert.deepEqual(p,{});
    if(url==="/api/arret" && refus)return {ok:false,json:async()=>({erreur:"Transaction dans une autre page."})};
    return ok({});
  }
  if(url==="/api/schema?id=base")return ok([objet]);
  if(url.startsWith("/api/dossier?"))return ok({chemin:"D:\\",entrees:[]});
  if(url==="/api/modules/requete/ouvrir")return ok({...base,id:"q"+(++numero)});
  if(url.endsWith("/enregistrer"))return ok({nom:"été.sql",chemin:p.chemin,confirmer:!p.remplacer});
  if(url.endsWith("/fermer"))return ok({});
  if(url.endsWith("/interrompre")){attendre();return ok({interrompu:true});}
  if(url.endsWith("/executer")){
    const jeu={colonnes:["x"],lignes:[[42]],nombre:1};
    const m={debut:0,modifications:0,fin:"2026-01-01T10:01:02Z",dureeMs:1,texte:p.sql};
    if(p.sql==="SELECT 2;"){
      const texte=[{jeu:0,colonnes:["été"],lignes:[[11]]},{jeu:0,colonnes:["été"],lignes:[[22]]},
        {jeux:[{nombre:2,lignes:[],colonnes:["été"]}],messages:[m],transaction:false,acces:0,dureeMs:3}]
        .map(l=>JSON.stringify(l)+"\n").join("");
      const octets=new TextEncoder().encode(texte);
      return {ok:true,headers:{get:()=>"application/x-ndjson"},body:new ReadableStream({
        start(c){ const i=octets.indexOf(195)+1;c.enqueue(octets.slice(0,i));c.enqueue(octets.slice(i));c.close(); }
      })};
    }
    if(p.sql==="durée")await new Promise(ok=>attendre=ok);
    if(p.sql==="BEGIN")transaction=true;
    if(["COMMIT","ROLLBACK"].includes(p.sql))transaction=false;
    if(p.sql.includes("FAUTE"))Object.assign(m,{erreur:"syntaxe",code:1,codeEtendu:1,position:p.sql.indexOf("FAUTE")});
    return ok({jeux:p.sql.includes("SELECT")?[jeu,jeu]:[],messages:[m],transaction,acces:transaction?2:0,dureeMs:4});
  }
  throw Error(url);
};
const tour=()=>new Promise(ok=>setImmediate(ok));
const actif=()=>root.querySelectorAll(".document-contenu").find(e=>!e.hidden);
const bouton=(texte,zone=root)=>{
  const b=zone.querySelectorAll("button").find(e=>e.textContent===texte||e.title===texte);
  assert.ok(b,"Bouton absent "+texte+" | "+zone.textContent.slice(0,400));
  return b;
};
const touche=async (key,ctrlKey=true,altKey=false)=>{
  let capture=false;
  ecoute.keydown({key,ctrlKey,altKey,preventDefault(){capture=true}});
  assert.equal(capture,true);
  await tour();
};
const geste=(el,type,props={})=>el.events[type].call(el,{type,target:el,currentTarget:el,preventDefault(){},...props});
const saisir=(zone,texte)=>{
  zone.value=texte;
  zone.events.input.call(zone,{type:"input",target:zone,currentTarget:zone});
};
const fermer=async (texte,choix)=>{
  bouton(texte).click();await tour();
  const dialogue=document.body.querySelector("dialog");
  assert.ok(dialogue?.open);
  bouton(choix,dialogue).onclick();await tour();
};
const menu=async (element,texte)=>{
  element.events.contextmenu.call(element,{type:"contextmenu",currentTarget:element,target:element,preventDefault(){}});
  bouton(texte,root.querySelector(".menu-modules")).click();await tour();
};
(async()=>{
  for(const [nom,source] of Object.entries(ressources))vm.runInThisContext(source,{filename:nom});
  await tour();
  assert.equal(appels.filter(a=>a.url==="/api/presence").length,1);
  await presence();
  await ecoute.visibilitychange();
  assert.equal(appels.filter(a=>a.url==="/api/presence").length,3);
  assert.deepEqual(EditeurSQL.jetons("SELECT sum(x), 'l''été', 2 -- fin").filter(j=>j.classe).map(j=>j.classe),
    ["mot","fonction","operateur","identifiant","operateur","operateur","chaine","operateur","nombre","commentaire"]);
  assert.equal(EditeurSQL.jetons('"SELECT"')[0].classe,"identifiant");
  assert.equal(creerEditeur("SQL").rendre(true).props.children[1].props.children[1].props.readOnly,true);
  const premier="Sélectionner les 1 000 premières lignes";
  await menu(root.querySelector(".arbre").querySelectorAll("button")[1],premier);
  assert.equal(appels.at(-1).sql,'SELECT "n""om", "taille"\nFROM "main"."v""ue"\nLIMIT 1000;');
  assert.equal(appels.at(-1).onglet,"q1");
  assert.equal(appels.at(-1).flux,true);
  assert.equal(appels.at(-1).plafond,undefined);
  assert.equal(actif().querySelector(".sql-gouttiere").textContent,"1\n2\n3");
  assert.equal(actif().querySelector(".sql-mot").textContent,"SELECT");
  assert.equal(actif().querySelector("textarea").value,appels.at(-1).sql);
  assert.equal(actif().querySelectorAll(".grille").length,2);
  assert.match(actif().textContent,/42/);
  saisir(actif().querySelector("input"),"2500");
  assert.match(actif().querySelector("textarea").value,/LIMIT 2500;$/);
  await touche("F5",false);
  assert.equal(appels.at(-1).plafond,2500);
  assert.match(appels.at(-1).sql,/LIMIT 2500;$/);
  bouton(premier,root.querySelector(".barre-outils")).click();await tour();
  assert.equal(appels.at(-1).onglet,"q2");
  await menu(root.querySelector(".arbre").querySelector("button"),"Nouvelle requête");
  await touche("n");await touche("N",true,true);
  assert.equal(root.querySelectorAll("textarea").length,5);
  const zone=actif().querySelector("textarea");
  saisir(zone,"/* début\nfin */ SELECT 'test';\n"+"SELECT 1;\n".repeat(5000));
  assert.equal(actif().querySelectorAll(".sql-commentaire").length,2);
  assert.ok(actif().querySelectorAll(".sql-mot").length<60);
  zone.scrollTop=4999*21;geste(zone,"scroll");
  assert.match(actif().querySelector(".sql-gouttiere").textContent,/5003/);
  zone.scrollTop=0;
  saisir(zone,"SELECT 1; SELECT 2;");
  assert.match(root.querySelector(".onglets-docs").textContent,/Requête 5 · été.sqlite\*/);
  assert.equal(bouton("Exécuter la sélection",actif()).disabled,true);
  zone.setSelectionRange(10,19);
  geste(zone,"select");
  assert.equal(bouton("Exécuter la sélection",actif()).disabled,false);
  bouton("Exécuter la sélection",actif()).click();await tour();
  assert.equal(appels.at(-1).sql,"SELECT 2;");
  assert.match(actif().querySelector(".grille").textContent,/été.*11.*22/);
  assert.equal(actif().querySelector(".sql-numero").textContent,"1");
  await touche("F5",false);
  assert.equal(appels.at(-1).onglet,"q5");
  assert.equal(appels.at(-1).sql,"SELECT 2;");
  assert.equal(appels.at(-1).debut,10);
  assert.equal(appels.at(-1).fin,19);
  zone.setSelectionRange(11,11);
  await touche("Enter");
  assert.equal(appels.at(-1).courante,true);
  assert.equal(appels.at(-1).debut,11);
  saisir(actif().querySelector("input"),"55");
  saisir(zone,"SELECT 'é';\nFAUTE");
  await touche("e");
  assert.equal(appels.at(-1).plafond,55);
  const erreur=actif().querySelector(".req-echec").querySelector("button");
  assert.match(erreur.textContent,/ligne 2, colonne 1/);
  erreur.click();
  assert.equal(zone.selectionStart,zone.value.indexOf("FAUTE"));
  saisir(zone,"durée");
  await touche("F5",false);
  assert.ok(zone.readOnly);
  assert.equal(root.querySelectorAll(".rotation-sql").length,2);
  assert.ok(actif().querySelectorAll("*").some(e=>e.role==="timer"));
  bouton("Arrêter",actif()).click();await tour();
  assert.equal(appels.at(-1).url,"/api/modules/requete/interrompre");
  assert.equal(zone.readOnly,false);
  const croix="Fermer l’onglet Requête 5 · été.sqlite";
  await fermer(croix,"Ne pas fermer");
  saisir(zone,"BEGIN");await touche("e");
  assert.ok(root.querySelector(".pastille-transaction"));
  assert.match(root.querySelector("footer").className,/etat-transaction/);
  assert.match(root.querySelector("footer").textContent,/Transaction ouverte \(écriture\)/);
  let averti=false;
  page.beforeunload({preventDefault(){averti=true}});
  assert.ok(averti);
  await fermer("Fermer la base","Ne pas fermer");
  await fermer("Quitter","Ne pas fermer");
  assert.equal(root.querySelectorAll("textarea").length,5);
  await fermer(croix,"Valider");
  assert.equal(appels.at(-2).sql,"COMMIT");
  assert.equal(appels.at(-1).onglet,"q5");
  assert.equal(root.querySelectorAll("textarea").length,4);
  const autre=actif().querySelector("textarea");
  saisir(autre,"BEGIN");await touche("e");
  await touche("n");
  const derniere=actif().querySelector("textarea");
  saisir(derniere,"SELECT 7");
  await fermer("Quitter","Valider");
  bouton("Ne pas fermer",document.body.querySelector("dialog")).onclick();await tour();
  assert.equal(appels.filter(a=>a.sql==="COMMIT").length,1);
  assert.equal(root.querySelectorAll("textarea").length,5);
  await fermer("Fermer l’onglet Requête 6 · été.sqlite","Fermer sans enregistrer");
  await fermer("Fermer la base","Annuler");
  assert.ok(appels.some(a=>a.sql==="ROLLBACK" && a.onglet==="q4"));
  assert.equal(appels.at(-1).url.startsWith("/api/dossier?"),true);
  assert.equal(root.querySelectorAll("textarea").length,0);
  assert.ok(!appels.some(a=>a.url==="/api/arret"));
  bouton("Quitter");
  root.querySelector(".accueil").querySelectorAll("button").find(b=>b.textContent.includes("été.sqlite")).click();await tour();
  await touche("n");
  await touche("s");
  const choisir=document.getElementById("choix-fichier");
  assert.ok(choisir.open);
  saisir(choisir.querySelector("input"),"été.sql");
  global.confirm=()=>true;
  bouton("Enregistrer",choisir).click();await tour();
  assert.equal(appels.at(-1).chemin,"D:\\été.sql");
  assert.equal(appels.at(-1).remplacer,true);
  const onglets=()=>root.querySelectorAll(".onglet-doc").slice(1);
  assert.equal(onglets()[0].querySelector(".nom").textContent,"été.sql");
  saisir(actif().querySelector("textarea"),"SELECT 7");
  assert.match(onglets()[0].textContent,/été.sql\*/);
  await touche("s");
  assert.doesNotMatch(onglets()[0].textContent,/\*/);
  global.prompt=()=>"Calcul été";
  await menu(onglets()[0],"Renommer…");
  assert.equal(onglets()[0].querySelector(".nom").textContent,"Calcul été");
  const sep=actif().querySelector(".req-separateur");
  geste(sep,"keydown",{key:"ArrowDown"});
  assert.equal(sep["aria-valuenow"],45);
  await touche("n");await touche("n");
  assert.equal(actif().querySelector(".req-separateur")["aria-valuenow"],40);
  geste(onglets()[0],"dragstart",{dataTransfer:{setData(){}}});
  geste(onglets()[1],"drop");
  assert.equal(onglets()[1].querySelector(".nom").textContent,"Calcul été");
  const reglages=root.querySelector(".reglages-contenu");
  const modifier=(el,valeur)=>{el.value=valeur;geste(el,"change")};
  modifier(reglages.querySelector("select"),"1");
  modifier(reglages.querySelector("input"),"248");
  modifier(reglages.querySelectorAll("select")[1],"1");
  assert.deepEqual(JSON.parse(memoire.get("psql.onglets")),{compact:true,largeur:248,gauche:true});
  assert.match(root.querySelector(".onglets-docs").className,/compacts/);
  assert.match(onglets()[0].className,/croix-gauche/);
  await menu(onglets()[1],"Fermer à droite");
  assert.equal(onglets().length,2);
  await menu(onglets()[1],"Fermer les autres");
  assert.equal(onglets().length,1);
  assert.equal(onglets()[0].querySelector(".nom").textContent,"Calcul été");
  assert.equal(actif().querySelector(".req-separateur")["aria-valuenow"],45);
  await touche("n");
  geste(onglets()[1],"auxclick",{button:1});await tour();
  assert.equal(onglets().length,1);
  saisir(actif().querySelector("textarea"),"BEGIN");await touche("e");
  await fermer("Quitter","Valider");
  assert.equal(appels.at(-2).sql,"COMMIT");
  assert.equal(appels.at(-1).url,"/api/arret");
  assert.match(root.textContent,/Transaction dans une autre page/);
  assert.equal(actif().querySelector("textarea").value,"BEGIN");
  await presence();
  refus=false;
  saisir(actif().querySelector("textarea"),"BEGIN");await touche("e");
  await fermer("Quitter","Annuler");
  assert.equal(appels.at(-2).sql,"ROLLBACK");
  assert.equal(appels.at(-1).url,"/api/arret");
  assert.equal(root.textContent,"PS-SQLITE est arrêté. Vous pouvez fermer cet onglet.");
  assert.equal(presence,null);
  await ecoute.visibilitychange();
  page.pagehide({persisted:false});
  assert.equal(appels.at(-1).url,"/api/arret");
})().catch(e=>{console.error(e);process.exitCode=1;});
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
