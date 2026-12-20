BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe "Suite d’un résultat plafonné avec Preact et DOM simulé (F-101)" {
    It "lit la suite, tout lire avec confirmation, ferme le curseur et suit son état dans la page" {
        $ressources=[ordered]@{}
        foreach ($route in '/icones.js','/vendor/preact.umd.js','/vendor/htm.umd.js','/textes.js',
            '/editeur-sql.js','/grille.js','/registre.js','/textes/requete.js','/modules/requete.js',
            '/textes/jointures.js','/modules/jointures.js','/textes/a-propos.js','/modules/a-propos.js',
            '/textes/import-csv.js','/modules/import-csv.js','/textes/edition-donnees.js','/modules/edition-donnees.js','/application.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $json=Join-Path $TestDrive 'suite.json'
        $fichier=Join-Path $TestDrive 'suite.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
// DOM minimal repris du contrôle RequeteFront. Le rendu et les événements passent par Preact.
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
global.localStorage={getItem:k=>memoire.get(k),setItem:(k,v)=>memoire.set(k,v),removeItem:k=>memoire.delete(k)};
global.location={host:"localhost:8781"};
const base={id:"base",nom:"été.sqlite",chemin:"D:\\été.sqlite"};

// Faux serveur : il garde un curseur comme le thread de l'onglet, placé sur une ligne lue d'avance.
// Un curseur ouvert garantit donc qu'il reste au moins une ligne, et la dernière ligne le ferme.
const appels=[];
const total=250006, colonnes=["n","libellé"];
let numero=0,transaction=false,curseur=null,curseurFerme=null,bloquer=false,liberer=null,couperSuite=0;
const ligne=i=>[i+1,"ligne "+(i+1)+" été"];
const etatServeur=()=>({transaction,acces:transaction?2:curseur?1:0,
  curseur:curseur?{jeu:curseur.jeu,lignes:curseur.position,delaiMs:curseur.delaiMs}:null,curseurFerme});
const fermerCurseur=motif=>{ if(curseur){ curseur=null; curseurFerme=motif; } };
const ok=r=>({ok:true,json:async()=>r});
const flux=(lignes,coupe=false)=>{
  const octets=new TextEncoder().encode(lignes.map(l=>JSON.stringify(l)+"\n").join(""));
  // Des blocs de 64 Kio coupent les lignes et les caractères UTF-8, comme le réseau. Une réponse
  // coupée s'interrompt en erreur après ses paquets, sans bilan, comme une connexion perdue : les blocs
  // partent un à un, car une erreur vide la file d'un ReadableStream.
  let i=0;
  return {ok:true,headers:{get:()=>"application/x-ndjson; charset=utf-8"},body:new ReadableStream({
    pull(c){
      if(i<octets.length){ c.enqueue(octets.slice(i,i+65536)); i+=65536; }
      else if(coupe)c.error(new TypeError("connexion coupée"));
      else c.close();
    }
  })};
};
const paquets=(jeu,debut,fin)=>{
  const l=[];
  for(let i=debut;i<fin;i+=512){
    const lignes=[];
    for(let k=i;k<Math.min(fin,i+512);k++)lignes.push(ligne(k));
    l.push({jeu,colonnes,lignes});
  }
  return l;
};
const message=texte=>({debut:0,texte,modifications:0,dureeMs:1,fin:"2026-12-19T10:00:00Z"});
const jeuBilan=(jeu,nombre,suite)=>({jeu,colonnes,lignes:[],nombre,plafondAtteint:true,suite});
global.fetch=async (url,opt)=>{
  const p=opt?JSON.parse(opt.body):{};
  appels.push({url,...p});
  if(url==="/api/capacites")return ok({sqlite:"3.43",dossier:"D:\\",compile_options:[],function_list:[],module_list:[]});
  if(url==="/api/sessions")return ok([base]);
  if(url==="/api/ouvrir")return ok(base);
  if(url==="/api/presence")return ok({});
  if(url==="/api/schema?id=base")return ok([]);
  if(url==="/api/schema/complements?id=base")return ok({systeme:[],virtuelles:[],index:[],declencheurs:[]});
  if(url.startsWith("/api/dossier?"))return ok({chemin:"D:\\",entrees:[]});
  if(url==="/api/modules/requete/ouvrir")return ok({...base,id:"q"+(++numero)});
  if(url==="/api/modules/requete/fermer"){ fermerCurseur("fermeture"); return ok({}); }
  if(url==="/api/modules/requete/interrompre"){
    if(!liberer)return ok({interrompu:false});
    const l=liberer; liberer=null; l();
    return ok({interrompu:true});
  }
  if(url==="/api/modules/requete/etat"){
    if(curseur && curseur.delaiMs<1000)fermerCurseur("delai");
    return ok(etatServeur());
  }
  if(url==="/api/modules/requete/fermer-curseur"){
    const ouvert=!!curseur;
    fermerCurseur("demande");
    return ok({...etatServeur(),ferme:ouvert});
  }
  if(url==="/api/modules/requete/executer"){
    assert.equal(p.flux,true);
    // Toute exécution de l'onglet ferme d'abord le curseur gardé.
    fermerCurseur("execution");
    const sql=p.sql;
    if(sql.startsWith("BEGIN"))transaction=true;
    if(["COMMIT","ROLLBACK"].includes(sql))transaction=false;
    const m=/SELECT (grand|expire|perime|onglet|exact|coupe)$/.exec(sql);
    if(m){
      const n=p.plafond;
      // « exact » : le jeu s'arrête pile au plafond, la ligne d'avance n'existe pas.
      if(m[1]==="exact")return flux([...paquets(0,0,n),{jeux:[jeuBilan(0,n,"complete")],messages:[message(sql)],...etatServeur(),dureeMs:2}]);
      curseur={jeu:0,position:n,delaiMs:{expire:30,onglet:400}[m[1]] ?? 600000,perime:m[1]==="perime"};
      curseurFerme=null;
      // « coupe » : le serveur garde le curseur mais la page ne reçoit pas le bilan.
      if(m[1]==="coupe")return flux(paquets(0,0,n),true);
      return flux([...paquets(0,0,n),{jeux:[jeuBilan(0,n,"ouverte")],messages:[message(sql)],...etatServeur(),dureeMs:2}]);
    }
    if(sql.startsWith("SELECT a; UPDATE b")){
      const n=p.plafond;
      return flux([...paquets(0,0,n),...paquets(1,0,n),{jeux:[jeuBilan(0,n,"nonFinal"),jeuBilan(1,n,"ecriture")],
        messages:[message("SELECT a"),message("UPDATE b")],...etatServeur(),dureeMs:2}]);
    }
    return ok({jeux:[],messages:[message(sql)],...etatServeur(),dureeMs:1});
  }
  if(url==="/api/modules/requete/suite"){
    assert.ok(Number.isInteger(p.nombre) && p.nombre>=1 && p.nombre<=100000,"nombre hors limites "+p.nombre);
    if(curseur?.perime)fermerCurseur("delai");
    if(!curseur)return {ok:false,json:async()=>({erreur:"Aucune suite à lire : le curseur de cet onglet est fermé. Exécutez de nouveau la requête.",code:0,position:-1})};
    const debut=curseur.position;
    if(bloquer){
      // Lecture lente : deux lignes partent avant l'interruption demandée par Arrêter.
      await new Promise(fin=>liberer=fin);
      bloquer=false;
      curseur.position+=2;
      fermerCurseur("interruption");
      return flux([...paquets(0,debut,debut+2),{...etatServeur(),suite:{jeu:0,lues:2,nombre:debut+2,reste:false},
        messages:[{suite:true,jeu:0,lues:2,erreur:"Requête interrompue.",code:9,codeEtendu:9,position:-1,modifications:0,
          dureeMs:5,fin:"2026-12-19T10:00:05Z"}],dureeMs:5}]);
    }
    // La ligne d'avance dit exactement s'il en reste : la dernière ligne ferme le curseur.
    const fin=Math.min(total,debut+p.nombre), termine=fin>=total;
    curseur.position=fin;
    if(termine)fermerCurseur("fin");
    if(couperSuite){
      // Coupure avant le bilan, après couperSuite paquets : le curseur a avancé de toute la lecture.
      const recus=couperSuite;
      couperSuite=0;
      return flux(paquets(0,debut,fin).slice(0,recus),true);
    }
    return flux([...paquets(0,debut,fin),{...etatServeur(),suite:{jeu:0,lues:fin-debut,nombre:fin,reste:!termine},messages:[],dureeMs:3}]);
  }
  throw Error(url);
};
const tour=()=>new Promise(ok=>setImmediate(ok));
const pause=ms=>new Promise(ok=>setTimeout(ok,ms));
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
const jusqua=async (condition,quoi)=>{
  for(let i=0;i<600 && !condition();i++)await pause(5);
  assert.ok(condition(),"Attente dépassée : "+quoi+" | "+actif()?.textContent.slice(0,600));
};
const libre=()=>!actif().querySelector(".req-execution");
const legende=(k=0)=>actif().querySelectorAll(".req-legende")[k].textContent;
const commandes=()=>actif().querySelector(".req-suite");
const pied=()=>root.querySelector("footer").textContent;
const suites=()=>appels.filter(a=>a.url==="/api/modules/requete/suite");
(async()=>{
  for(const [nom,source] of Object.entries(ressources))vm.runInThisContext(source,{filename:nom});
  await tour();
  // Suivre le jeu alimenté par les paquets pour contrôler l'ordre exact des lignes.
  const lecture=vm.runInThisContext("LectureSQL"), ajouter=lecture.ajouter;
  let jeuVu;
  lecture.ajouter=(jeux,paquet)=>{ ajouter.call(lecture,jeux,paquet); jeuVu=jeux[paquet.jeu]; };
  const sequence=()=>jeuVu.lignes.every((l,i)=>l[0]===i+1 && l[1]==="ligne "+(i+1)+" été");
  await touche("n");
  assert.equal(appels.at(-1).url,"/api/modules/requete/ouvrir");
  const zone=actif().querySelector("textarea");
  saisir(actif().querySelector("input"),"300");
  saisir(zone,"SELECT grand");
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"premier jeu plafonné");
  assert.equal(appels.at(-1).url,"/api/modules/requete/executer");
  assert.equal(appels.at(-1).plafond,300);
  assert.match(legende(),/Jeu 1 · 300 lignes/);
  assert.match(legende(),/Plafond atteint/);
  assert.match(legende(),/Curseur ouvert/);
  assert.match(pied(),/Validation automatique · Curseur ouvert/);
  assert.equal(commandes().role,"group");
  assert.match(commandes()["aria-label"],/Suite du jeu 1/);
  assert.match(commandes().textContent,/verrou de lecture.*10 minutes sans lecture/);
  assert.match(bouton("Lire la suite",commandes()).title,/300 lignes suivantes/);
  bouton("Tout lire",commandes());
  bouton("Fermer le curseur",commandes());
  // Les commandes sont placées sous la légende, au-dessus de la grille du jeu.
  const section=actif().querySelector(".req-jeu");
  assert.equal(section.children[0].className,"req-legende");
  assert.equal(section.children[1],commandes());
  assert.ok(section.children.slice(2).some(e=>e.className.split(" ").includes("grille") || e.querySelector(".grille")),"grille absente sous les commandes");

  bouton("Lire la suite",commandes()).click();
  await jusqua(()=>libre() && suites().length===1 && /600 lignes/.test(legende()),"première suite");
  assert.equal(suites()[0].nombre,300);
  assert.equal(suites()[0].onglet,"q1");
  assert.match(legende(),/Curseur ouvert/);
  assert.equal(jeuVu.lignes.length,600);
  assert.ok(sequence(),"lignes perdues ou doublées après Lire la suite");

  // Tout lire : confirmation avant que la grille dépasse 100 000 lignes, refus puis accord.
  const questions=[];
  global.confirm=texte=>{ questions.push(texte); return false; };
  bouton("Tout lire",commandes()).click();
  await jusqua(()=>libre() && suites().length===2 && questions.length===1,"Tout lire refusé au seuil");
  assert.equal(suites()[1].nombre,100000-600);
  assert.match(questions[0],/100\s000 lignes/);
  assert.match(legende(),/Jeu 1 · 100\s000 lignes/);
  assert.match(legende(),/Curseur ouvert/);
  assert.ok(commandes());
  global.confirm=texte=>{ questions.push(texte); return true; };
  bouton("Tout lire",commandes()).click();
  await jusqua(()=>libre() && suites().length===4,"Tout lire jusqu’à la fin");
  assert.equal(questions.length,2);
  assert.deepEqual(suites().slice(2).map(a=>a.nombre),[100000,100000]);
  assert.match(legende(),/Jeu 1 · 250\s006 lignes/);
  assert.match(legende(),/Toutes les lignes sont lues/);
  assert.doesNotMatch(legende(),/Plafond atteint|Curseur ouvert/);
  assert.equal(commandes(),undefined);
  assert.doesNotMatch(pied(),/Curseur ouvert/);
  assert.equal(jeuVu.lignes.length,total);
  assert.ok(sequence(),"lignes perdues ou doublées après Tout lire");

  // Fermeture sur demande.
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"nouveau curseur");
  assert.equal(jeuVu.lignes.length,300);
  bouton("Fermer le curseur",commandes()).click();
  await jusqua(()=>appels.at(-1).url==="/api/modules/requete/fermer-curseur" && !commandes(),"curseur fermé sur demande");
  assert.match(legende(),/Curseur fermé à votre demande/);
  assert.doesNotMatch(pied(),/Curseur ouvert/);

  // Échéance annoncée par le serveur : la page relit l'état et constate la fermeture.
  saisir(zone,"SELECT expire");
  await touche("F5",false);
  await jusqua(()=>libre() && /Curseur fermé après 10 minutes sans lecture/.test(legende()),"fermeture pour inactivité");
  assert.ok(appels.some(a=>a.url==="/api/modules/requete/etat"));
  assert.equal(commandes(),undefined);
  assert.doesNotMatch(pied(),/Curseur ouvert/);

  // Curseur déjà fermé côté serveur : la suite est refusée et la légende suit l'état relu.
  saisir(zone,"SELECT perime");
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"curseur périmé côté serveur");
  bouton("Lire la suite",commandes()).click();
  await jusqua(()=>libre() && /Curseur fermé après 10 minutes sans lecture/.test(legende()),"suite refusée");
  assert.match(actif().querySelector(".req-echec").textContent,/Aucune suite à lire/);
  assert.equal(jeuVu.lignes.length,300);

  // Arrêter interrompt une lecture de suite comme une exécution.
  saisir(zone,"SELECT grand");
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"curseur avant interruption");
  bloquer=true;
  bouton("Lire la suite",commandes()).click();
  await jusqua(()=>!!liberer && !libre(),"lecture en attente");
  assert.ok(bouton("Lire la suite",commandes()).disabled);
  assert.match(actif().querySelector(".req-execution").textContent,/Lecture de la suite · Jeu 1/);
  assert.match(legende(),/Lecture de la suite…/);
  bouton("Arrêter",actif()).click();
  await jusqua(()=>libre() && /Curseur fermé par l’arrêt de la lecture/.test(legende()),"lecture interrompue");
  assert.ok(appels.some(a=>a.url==="/api/modules/requete/interrompre"));
  assert.match(legende(),/Jeu 1 · 302 lignes/);
  assert.equal(jeuVu.lignes.length,302);
  assert.ok(sequence(),"lignes perdues ou doublées après l’interruption");
  const messages=actif().querySelector(".req-messages");
  assert.equal(messages.hidden,false);
  assert.match(messages.textContent,/Suite du jeu 1 : 2 lignes lues/);
  assert.match(messages.textContent,/Requête interrompue/);

  // Pile au plafond : la ligne d'avance n'existe pas, aucun curseur n'est gardé.
  saisir(zone,"SELECT exact");
  await touche("F5",false);
  await jusqua(()=>libre() && /Toutes les lignes sont lues/.test(legende()),"jeu complet pile au plafond");
  assert.match(legende(),/Jeu 1 · 300 lignes/);
  assert.doesNotMatch(legende(),/Plafond atteint|Curseur ouvert/);
  assert.equal(commandes(),undefined);
  assert.doesNotMatch(pied(),/Curseur ouvert/);

  // Suite coupée après deux paquets : la grille compte moins de lignes que le serveur, la page ferme le curseur.
  saisir(actif().querySelector("input"),"2000");
  saisir(zone,"SELECT grand");
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"curseur avant la coupure");
  const fermetures=()=>appels.filter(a=>a.url==="/api/modules/requete/fermer-curseur").length, fermees=fermetures();
  couperSuite=2;
  bouton("Lire la suite",commandes()).click();
  await jusqua(()=>libre() && fermetures()===fermees+1,"curseur fermé après la coupure");
  assert.equal(curseur,null);
  assert.equal(jeuVu.lignes.length,2000+1024);
  assert.ok(sequence(),"lignes perdues ou doublées après la coupure");
  assert.match(legende(),/Jeu 1 · 3\s024 lignes/);
  assert.match(legende(),/Curseur fermé après une erreur de lecture/);
  assert.equal(commandes(),undefined);
  assert.doesNotMatch(pied(),/Curseur ouvert/);
  assert.match(actif().querySelectorAll("div").find(e=>e.role==="alert")?.textContent ?? "",/Le serveur ne répond pas/);

  // Bilan perdu après toutes les lignes : les comptes concordent, le curseur reste utilisable sans trou.
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"nouveau curseur avant le bilan perdu");
  couperSuite=4;
  bouton("Lire la suite",commandes()).click();
  await jusqua(()=>libre() && suites().at(-1).nombre===2000 && appels.at(-1).url==="/api/modules/requete/etat","suite sans bilan");
  assert.equal(fermetures(),fermees+1);
  assert.equal(jeuVu.lignes.length,4000);
  assert.ok(commandes(),"le curseur cohérent reste proposé");
  bouton("Lire la suite",commandes()).click();
  await jusqua(()=>libre() && jeuVu.lignes.length===6000,"suite après le bilan perdu");
  assert.ok(sequence(),"lignes perdues ou doublées après le bilan perdu");
  assert.match(legende(),/Curseur ouvert/);

  // Exécution coupée avant son bilan : le jeu n'offre pas de suite, la page ferme le curseur gardé.
  saisir(zone,"SELECT coupe");
  await touche("F5",false);
  await jusqua(()=>libre() && fermetures()===fermees+2,"curseur fermé après une exécution coupée");
  assert.equal(curseur,null);
  assert.equal(commandes(),undefined);
  assert.match(legende(),/Lecture incomplète/);
  assert.doesNotMatch(pied(),/Curseur ouvert/);
  saisir(actif().querySelector("input"),"300");

  // Jeu plafonné non final et instruction qui écrit : aucune commande de suite.
  saisir(zone,"SELECT a; UPDATE b SET x=1 WHERE x=0 RETURNING *");
  await touche("F5",false);
  await jusqua(()=>libre() && actif().querySelectorAll(".req-legende").length===2,"deux jeux plafonnés");
  assert.match(legende(0),/Plafond atteint/);
  assert.match(legende(0),/Suite indisponible : d’autres instructions suivaient dans le lot/);
  assert.match(legende(1),/Suite indisponible : l’instruction modifie la base/);
  assert.equal(commandes(),undefined);
  assert.doesNotMatch(pied(),/Curseur ouvert/);

  // Dans une transaction, Valider envoie COMMIT : le serveur ferme d'abord le curseur.
  saisir(zone,"BEGIN; SELECT grand");
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"curseur dans une transaction");
  assert.match(pied(),/Transaction ouverte \(écriture\) · Curseur ouvert/);
  bouton("Valider",actif()).click();
  await jusqua(()=>libre() && appels.at(-1).sql==="COMMIT","validation");
  assert.doesNotMatch(pied(),/Curseur ouvert|Transaction ouverte/);
  assert.match(pied(),/Validation automatique/);

  // La fermeture de l'onglet libère le curseur et annule la vérification programmée.
  saisir(zone,"SELECT onglet");
  await touche("F5",false);
  await jusqua(()=>libre() && commandes(),"curseur avant fermeture de l’onglet");
  const etats=()=>appels.filter(a=>a.url==="/api/modules/requete/etat").length, avant=etats();
  await fermer("Fermer l’onglet Requête 1 · été.sqlite","Fermer sans enregistrer");
  await jusqua(()=>appels.some(a=>a.url==="/api/modules/requete/fermer" && a.onglet==="q1"),"onglet fermé");
  await pause(900);
  assert.equal(etats(),avant);
  assert.equal(curseur,null);
  assert.equal(curseurFerme,"fermeture");
})().then(()=>process.exit(0),e=>{ console.error(e); process.exit(1); });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
