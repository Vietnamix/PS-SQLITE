BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

# Plan d’exécution estimé (F-145) côté navigateur : Ctrl+L, bouton, onglet Plan, arbre, couleurs.
Describe 'Plan estimé de la fenêtre SQL avec Preact et DOM simulé' {
    It "demande le plan sans exécuter, construit l’arbre coloré et signale l’instruction en échec" {
        $ressources=[ordered]@{}
        foreach ($route in '/icones.js','/vendor/preact.umd.js','/vendor/htm.umd.js','/textes.js',
            '/editeur-sql.js','/grille.js','/registre.js','/textes/requete.js','/modules/requete.js',
            '/textes/jointures.js','/modules/jointures.js','/textes/a-propos.js','/modules/a-propos.js',
            '/textes/import-csv.js','/modules/import-csv.js','/textes/edition-donnees.js','/modules/edition-donnees.js','/application.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $json=Join-Path $TestDrive 'plan.json'
        $fichier=Join-Path $TestDrive 'plan.cjs'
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
let presence;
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
let confirmations=0;
global.confirm=()=>{ confirmations++; return false; };
const base={id:"base",nom:"été.sqlite",chemin:"D:\\été.sqlite"};
const appels=[];
let numero=0;
// Réponse du serveur : positions relatives au texte reçu, comme la vraie route.
const entree=(sql,morceau,suite={})=>{
  const debut=sql.indexOf(morceau);
  return {debut,fin:debut+morceau.length,texte:morceau,...suite};
};
function plan(sql) {
  if(sql.startsWith("SELECT * FROM a, b")) return {instructions:[entree(sql,sql,{format:"plat",lignes:[
    {selectid:0,order:0,from:0,detail:"SCAN TABLE a"},
    {selectid:0,order:1,from:1,detail:"SEARCH TABLE b USING AUTOMATIC COVERING INDEX (z=?)"}]})],
    transaction:false,acces:0,dureeMs:1};
  const instructions=[];
  for(const morceau of ["CREATE TABLE c(q);","SELECT * FROM a JOIN b ON a.y=b.z ORDER BY 1;","DROP TABLE a;","SELECT * FROM c"]){
    if(!sql.includes(morceau))continue;
    if(morceau.startsWith("CREATE")||morceau.startsWith("DROP")) instructions.push(entree(sql,morceau,{sansPlan:"vide"}));
    else if(morceau==="SELECT * FROM c") instructions.push(entree(sql,morceau,{erreur:"no such table: c",code:1,codeEtendu:1,position:-1}));
    else instructions.push(entree(sql,morceau,{format:"arbre",lignes:[
      {id:3,parent:0,detail:"SCAN a"},
      {id:7,parent:0,detail:"BLOOM FILTER ON b (z=?)"},
      {id:16,parent:0,detail:"SEARCH b USING AUTOMATIC COVERING INDEX (z=?)"},
      {id:20,parent:0,detail:"CORRELATED SCALAR SUBQUERY 1"},
      {id:25,parent:20,detail:"SEARCH t USING INDEX ix (k=?)"},
      {id:26,parent:25,detail:"SCAN CONSTANT ROW"},
      {id:40,parent:0,detail:"USE TEMP B-TREE FOR ORDER BY"}]}));
  }
  if(sql.trim()==="PRAGMA foreign_keys=OFF") instructions.push(entree(sql,sql.trim(),{sansPlan:"pragma"}));
  return {instructions,transaction:true,acces:2,dureeMs:2};
}
global.fetch=async (url,opt)=>{
  const p=opt?JSON.parse(opt.body):{};
  const ok=r=>({ok:true,json:async()=>r});
  if(url.startsWith("/api/schema/complements?"))return ok({systeme:[],virtuelles:[],index:[],declencheurs:[]});
  appels.push({url,...p});
  if(url==="/api/capacites")return ok({sqlite:"3.43",dossier:"D:\\",compile_options:[],function_list:[],module_list:[]});
  if(url==="/api/sessions")return ok([base]);
  if(url==="/api/presence")return ok({});
  if(url==="/api/schema?id=base")return ok([]);
  if(url.startsWith("/api/dossier?"))return ok({chemin:"D:\\",entrees:[]});
  if(url==="/api/modules/requete/ouvrir")return ok({...base,id:"q"+(++numero)});
  if(url.endsWith("/fermer"))return ok({});
  if(url.endsWith("/plan"))return ok(plan(p.sql));
  if(url.endsWith("/executer"))return ok({jeux:[{colonnes:["x"],lignes:[[42]],nombre:1}],
    messages:[{debut:0,modifications:0,fin:"2026-01-01T10:01:02Z",dureeMs:1,texte:p.sql}],transaction:false,acces:0,dureeMs:4});
  if(url.startsWith("/api/modules/historique"))return ok({actif:true,entrees:[]});
  throw Error(url);
};
const tour=()=>new Promise(ok=>setImmediate(ok));
const actif=()=>root.querySelectorAll(".document-contenu").find(e=>!e.hidden);
const bouton=(texte,zone=root)=>{
  const b=zone.querySelectorAll("button").find(e=>e.textContent===texte||e.title===texte);
  assert.ok(b,"Bouton absent "+texte+" | "+zone.textContent.slice(0,400));
  return b;
};
const touche=async (key,ctrlKey=true)=>{
  let capture=false;
  ecoute.keydown({key,ctrlKey,altKey:false,shiftKey:false,preventDefault(){capture=true}});
  assert.equal(capture,true,"Touche non prise en charge : "+key);
  await tour();await tour();
};
const saisir=(zone,texte)=>{
  zone.value=texte;
  zone.events.input.call(zone,{type:"input",target:zone,currentTarget:zone});
};
const geste=(el,type)=>el.events[type].call(el,{type,target:el,currentTarget:el,preventDefault(){}});
const executions=()=>appels.filter(a=>a.url.endsWith("/executer")).length;
const plans=()=>appels.filter(a=>a.url.endsWith("/plan"));
const arbre=()=>actif().querySelector(".req-plan").querySelectorAll(".req-plan-arbre");
const noeudDe=detail=>actif().querySelector(".req-plan").querySelectorAll(".req-plan-element")
  .find(li=>li.children[0].querySelector(".req-plan-detail").textContent===detail);
(async()=>{
  for(const [nom,source] of Object.entries(ressources))vm.runInThisContext(source,{filename:nom});
  await tour();

  // Catégories de D-16, formes récentes et formes d’avant 3.36 (« SCAN TABLE »).
  const PlanSQL=vm.runInThisContext("PlanSQL");
  const attendu={"SCAN a":"scan","SCAN TABLE a":"scan","SCAN a USING COVERING INDEX ia":"scan",
    "SEARCH b USING INTEGER PRIMARY KEY (rowid=?)":"search","SEARCH TABLE a USING INDEX ia (x=?)":"search",
    "SEARCH b USING AUTOMATIC COVERING INDEX (z=?)":"automatique","SEARCH TABLE b USING AUTOMATIC PARTIAL COVERING INDEX (z=?)":"automatique",
    "USE TEMP B-TREE FOR ORDER BY":"tri","USE TEMP B-TREE FOR GROUP BY":"tri","UNION USING TEMP B-TREE":"tri",
    "SCAN CONSTANT ROW":"autre","CO-ROUTINE n":"autre","MATERIALIZE g":"autre","CORRELATED SCALAR SUBQUERY 1":"autre",
    "COMPOUND QUERY":"autre","MULTI-INDEX OR":"autre","BLOOM FILTER ON b (z=?)":"autre"};
  for(const [detail,categorie] of Object.entries(attendu)) assert.equal(PlanSQL.categorie(detail),categorie,detail);
  // Arbre par id et parent ; un parent inconnu rattache le nœud à la racine ; format plat sans arbre.
  const r=PlanSQL.arbre([{id:2,parent:0,detail:"A"},{id:5,parent:2,detail:"B"},{id:6,parent:5,detail:"C"},{id:9,parent:77,detail:"D"}]);
  assert.deepEqual(r.map(n=>n.detail),["A","D"]);
  assert.equal(r[0].enfants[0].enfants[0].detail,"C");
  assert.equal(PlanSQL.arbre([{selectid:0,detail:"X"},{selectid:1,detail:"Y"}],"plat").length,2);

  await touche("n");
  const zone=actif().querySelector("textarea");
  assert.ok(zone,"Fenêtre SQL absente");
  const texte="CREATE TABLE c(q);\nSELECT * FROM a JOIN b ON a.y=b.z ORDER BY 1;\nDROP TABLE a;\nSELECT * FROM c";
  saisir(zone,texte);
  assert.ok(bouton("Plan estimé",actif()), "Bouton Plan estimé absent");
  assert.match(bouton("Plan estimé",actif()).title,/Ctrl\+L/);

  // Ctrl+L : texte entier, aucune exécution, aucune confirmation malgré le DROP TABLE.
  const avant=executions();
  await touche("l");
  assert.equal(plans().length,1);
  assert.equal(plans()[0].sql,texte);
  assert.equal(plans()[0].onglet,"q1");
  assert.equal(executions(),avant);
  assert.equal(confirmations,0);
  assert.ok(!document.body.querySelector("dialog")?.open,"Aucune confirmation attendue");
  assert.ok(!appels.some(a=>a.url.startsWith("/api/modules/historique")),"Le plan ne relit pas l’historique");

  // Onglet Plan actif, à côté de Résultats et Messages.
  const ongletsRes=actif().querySelector(".onglets-res").querySelectorAll(".onglet-res").map(b=>b.textContent);
  assert.deepEqual(ongletsRes,["Résultats","Messages","Plan"]);
  assert.ok(bouton("Plan",actif()).className.includes("actif"));
  assert.equal(actif().querySelector(".req-plan").hidden,false);
  assert.equal(actif().querySelector(".req-jeux").hidden,true);
  assert.equal(actif().querySelector(".req-messages").hidden,true);
  assert.equal(actif().querySelectorAll(".req-plan-instruction").length,4);
  // Transaction signalée par la réponse du plan.
  assert.ok(root.querySelector(".pastille-transaction"));

  // Légende : cinq catégories avec infobulle.
  const legende=actif().querySelector(".req-plan-legende").querySelectorAll("li");
  assert.deepEqual(legende.map(l=>l.className.split(" ").at(-1)),["req-plan-scan","req-plan-search","req-plan-tri","req-plan-automatique","req-plan-autre"]);
  assert.ok(legende.every(l=>l.title.length>20));
  assert.match(legende[3].title,/AUTOMATIC INDEX/);

  // Arbre et couleurs.
  assert.equal(arbre().length,1);
  const classe=detail=>noeudDe(detail).children[0].className;
  assert.match(classe("SCAN a"),/req-plan-scan/);
  assert.match(classe("SEARCH b USING AUTOMATIC COVERING INDEX (z=?)"),/req-plan-automatique/);
  assert.match(classe("SEARCH t USING INDEX ix (k=?)"),/req-plan-search/);
  assert.match(classe("USE TEMP B-TREE FOR ORDER BY"),/req-plan-tri/);
  assert.match(classe("BLOOM FILTER ON b (z=?)"),/req-plan-autre/);
  assert.match(classe("SCAN CONSTANT ROW"),/req-plan-autre/);
  assert.match(noeudDe("SCAN a").children[0].title,/parcours complet/);
  assert.equal(noeudDe("SCAN a").children[0].querySelector(".req-plan-badge").textContent,"SCAN");
  // Racines : cinq nœuds ; la sous-requête corrélée porte la recherche, qui porte la ligne constante.
  const racines=arbre()[0].children;
  assert.equal(racines.length,5);
  const sousRequete=noeudDe("CORRELATED SCALAR SUBQUERY 1");
  assert.equal(String(sousRequete["aria-expanded"]),"true");
  assert.ok(sousRequete.querySelector("ul").textContent.includes("SEARCH t USING INDEX ix (k=?)"));
  assert.ok(noeudDe("SEARCH t USING INDEX ix (k=?)").querySelector("ul").textContent.includes("SCAN CONSTANT ROW"));

  // Nœuds repliables.
  bouton("Replier",sousRequete.children[0]).click();await tour();
  assert.equal(String(noeudDe("CORRELATED SCALAR SUBQUERY 1")["aria-expanded"]),"false");
  assert.equal(noeudDe("SEARCH t USING INDEX ix (k=?)"),undefined);
  bouton("Déplier",noeudDe("CORRELATED SCALAR SUBQUERY 1").children[0]).click();await tour();
  assert.ok(noeudDe("SEARCH t USING INDEX ix (k=?)"));

  // Instructions sans plan et instruction en échec, qui n’empêche pas les autres.
  const sections=actif().querySelectorAll(".req-plan-instruction");
  assert.match(sections[0].textContent,/Sans plan/);
  assert.match(sections[0].querySelector(".sql-extrait").textContent,/CREATE TABLE c\(q\);/);
  assert.match(sections[2].textContent,/DROP TABLE a;[\s\S]*Sans plan/);
  assert.ok(sections[3].className.includes("req-plan-echec"));
  const erreur=sections[3].querySelector(".req-echec").querySelector("button");
  assert.match(erreur.textContent,/no such table: c/);
  assert.match(erreur.textContent,/ligne 4, colonne 15 \(déduit du nom cité\)/);
  assert.match(sections[3].querySelector(".req-legende").textContent,/Instruction 4 · ligne 4/);
  erreur.click();
  assert.equal(zone.selectionStart,texte.lastIndexOf("c"));

  // Bouton Plan estimé sur une sélection : seul le fragment part, positions ramenées au texte entier.
  const debut=texte.indexOf("DROP TABLE a;");
  zone.setSelectionRange(debut,texte.length);
  geste(zone,"select");
  bouton("Plan estimé",actif()).click();await tour();await tour();
  assert.equal(plans().length,2);
  assert.equal(plans()[1].sql,"DROP TABLE a;\nSELECT * FROM c");
  assert.equal(executions(),avant);
  assert.equal(confirmations,0);
  const fragment=actif().querySelectorAll(".req-plan-instruction");
  assert.equal(fragment.length,2);
  assert.match(fragment[0].querySelector(".req-legende").textContent,/ligne 3/);
  assert.match(actif().querySelector(".req-plan-entete").textContent,/Sélection/);
  fragment[1].querySelector(".req-echec").querySelector("button").click();
  assert.equal(zone.selectionStart,texte.lastIndexOf("c"));

  // Repli d’avant 3.24 : liste à plat, colonnes selectid, order et from.
  saisir(zone,"SELECT * FROM a, b WHERE a.y=b.z");
  zone.setSelectionRange(0,0);
  geste(zone,"select");
  await touche("l");
  assert.match(actif().querySelector(".req-plan").textContent,/Liste à plat/);
  const plat=arbre()[0].children;
  assert.equal(plat.length,2);
  assert.ok(plat.every(li=>!li.querySelector("ul")));
  assert.match(plat[1].textContent,/selectid 0 · order 1 · from 1/);
  assert.match(plat[1].children[0].className,/req-plan-automatique/);
  assert.match(plat[0].children[0].className,/req-plan-scan/);

  // PRAGMA : sans plan, signalé.
  saisir(zone,"PRAGMA foreign_keys=OFF");
  await touche("l");
  assert.match(actif().querySelector(".req-plan").textContent,/PRAGMA n’est jamais préparée/);

  // F5 revient aux résultats ; l’onglet Plan garde le dernier plan.
  await touche("F5",false);
  assert.equal(executions(),avant+1);
  assert.equal(actif().querySelector(".req-plan").hidden,true);
  assert.equal(actif().querySelector(".req-jeux").hidden,false);
  bouton("Plan",actif()).click();await tour();
  assert.equal(actif().querySelector(".req-plan").hidden,false);
  assert.match(actif().querySelector(".req-plan").textContent,/PRAGMA n’est jamais préparée/);
  bouton("Messages",actif()).click();await tour();
  assert.equal(actif().querySelector(".req-messages").hidden,false);
  assert.equal(actif().querySelector(".req-plan").hidden,true);
})().catch(e=>{console.error(e);process.exitCode=1;});
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
