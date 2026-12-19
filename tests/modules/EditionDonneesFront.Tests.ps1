BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Grille éditable dans un DOM simulé' {
    It 'exerce le menu, le clavier, les erreurs, le rechargement et la sélection sans changer la lecture' {
        $ressources = [ordered]@{}
        foreach ($route in '/textes.js','/grille.js','/registre.js','/editeur-sql.js','/textes/edition-donnees.js','/modules/edition-donnees.js') {
            $ressources[$route] = $fichiers[$route].Texte
        }
        $json = Join-Path $TestDrive 'edition.json'
        $fichier = Join-Path $TestDrive 'edition.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test = @'
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const ressources = JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
class Element {
  constructor(tag) {
    this.tag = tag;
    this.children = [];
    this.style = {};
    this.className = "";
    this.classList = {add:c => { this.className += " "+c; },remove:c=>{this.className=this.className.replace(c,"");}};
    this.scrollTop = 0;
    this.clientHeight = 250;
  }
  addEventListener(nom,fn) { this["on"+nom] = fn; }
  append(c) { this.children.push(c); c.parent = this; return c; }
  replaceChildren(...enfants) { this.children = []; enfants.forEach(e=>this.append(e)); }
  createTHead() { return this.append(new Element("thead")); }
  createTBody() { return this.append(new Element("tbody")); }
  insertRow() { return this.append(new Element("tr")); }
  insertCell() { return this.append(new Element("td")); }
  setAttribute(n,v) { this[n] = v; }
  contains(e) { return e === this || !!e?.parent && this.contains(e.parent); }
  focus() {
    const avant = document.activeElement;
    if (avant === this) return;
    document.activeElement = this;
    for (let e = avant; e; e=e.parent) e.onfocusout?.({relatedTarget:this});
  }
  select() {}
  setSelectionRange() {}
  scrollIntoView() {}
}
const document = {createElement:tag=>new Element(tag),documentElement:{}};
class Component {
  constructor(props) { this.props = props; }
  setState(delta) { Object.assign(this.state,typeof delta==="function" ? delta(this.state) : delta); }
}
const h = (tag,props,...enfants)=>({tag,props,enfants});
const bac = vm.createContext({document,preact:{Component,h},atob,window:{confirm:()=>false},
  getComputedStyle:()=>({getPropertyValue:()=>"22px"}),ResizeObserver:class {observe() {} disconnect() {}}});
for (const [route,texte] of Object.entries(ressources)) vm.runInContext(texte,bac,{filename:route});
const lire = code=>vm.runInContext(code,bac);
const tour = ()=>new Promise(ok=>setImmediate(ok));

async function verifier() {
  const Grille = lire("Grille");
  const lecture = lire("creerGrille")({colonnes:["x"],lignes:[[{base64:"AKv/"}]]});
  const corps = zone=>zone.children[0].children[2];
  assert.equal(corps(lecture.element).children[0].children[1].textContent,"BLOB (3 octets)");
  // Grille en lecture : le clavier choisit des cellules pour la copie, sans jamais ouvrir de saisie.
  const presser = (zone,key)=>zone.onkeydown({key,preventDefault(){},stopPropagation(){}});
  presser(lecture.element,"ArrowDown");
  presser(lecture.element,"a");
  presser(lecture.element,"F2");
  assert.equal(corps(lecture.element).children[0].children[1].className,"blob sel");
  assert.equal(corps(lecture.element).children[0].children[1].children.length,0);
  lecture.liberer();
  const droits = {lectureSeule:true};
  const protegee = lire("creerGrille")({colonnes:["x"],lignes:[["a"]]},droits);
  presser(protegee.element,"ArrowDown");
  presser(protegee.element,"b");
  presser(protegee.element,"F2");
  assert.equal(droits.commandes,undefined);
  assert.equal(corps(protegee.element).children[0].children[1].children.length,0);
  assert.equal(corps(protegee.element).children[0].children[1].textContent,"a");
  protegee.liberer();
  const definition = lire("PSModules.modules()[0][1]");
  const menu = definition.menuContextuel[0];
  const session = {id:"session"};
  const objet = {nom:"été",type:"table"};
  assert.equal(menu.visible({session,objet}),true);
  assert.equal(menu.visible({session:{lectureSeule:true},objet}),false);
  assert.equal(menu.visible({session,objet:{type:"view"}}),false);
  assert.equal(menu.visible({session,objet,colonne:{}}),false);
  let options;
  menu.executer({objet,ouvrirDocument:(type,o)=>{ assert.equal(type,"table"); options=o; }});
  const appels = [];
  let erreur;
  const contexte = {Grille,h,session,actualiserSchema:async()=>{},api:async (route,requete)=>{
    assert.equal(route,"modules/edition-donnees");
    assert.equal(requete.table,objet.nom);
    appels.push(requete);
    if (requete.action==="lire") return {version:4,identite:["rowid"],journal:[],
      colonnes:["libellé","note","photo"].map((nom,i)=>({nom,modifiable:i<2})),
      lignes:[["i1","sun","sancien","bAKv/"],["i2","sdeux","n","n"]]};
    if (erreur) return erreur;
    if (requete.action==="recharger") return {ligne:["i1","srelue","n","n"]};
    if (requete.action==="supprimer") return {};
    if (requete.action==="ajouter") return {ligne:["i3",requete.saisies[0],"sdéfaut","n"]};
    return {ligne:["i1",...requete.saisies.map((v,k)=>v==="-" ? requete.origine[k+1] : v)],
      journal:[{sql:'UPDATE "été"\nSET "note" = ?',valeurs:["été"]}]};
  }};
  const onglet = definition.onglets.table.rendre({contexte,donnees:options.donnees});
  const doc = new onglet.tag(onglet.props);
  doc.componentDidMount();
  await tour();
  assert.equal(appels[0].plafond,200);
  const props = doc.render().enfants.find(n=>n?.tag===Grille).props;
  const grille = new Grille(props);
  grille.base = new Element("div");
  grille.componentDidMount();
  const zone = grille.base.children[0];
  const ligne = i=>corps(zone).children[i];
  const cellule = (i,j)=>ligne(i).children[j+1];
  const touche = (key,options={})=>zone.onkeydown({key,preventDefault(){},stopPropagation(){},...options});
  const saisir = valeur=>{ document.activeElement.value=valeur; document.activeElement.oninput(); };
  zone.focus();
  assert.equal(cellule(0,2).textContent,"0x00ABFF");
  touche("F2");
  assert.equal(document.activeElement.value,"un");
  saisir("à annuler");
  touche("Escape");
  assert.equal(cellule(0,0).textContent,"un");
  touche("é");
  assert.equal(document.activeElement.value,"é");
  saisir("été");
  touche("Tab");
  assert.equal(appels.length,1);
  touche("0",{ctrlKey:true});
  assert.equal(cellule(0,1).textContent,"NULL");
  touche("ArrowDown");
  await tour();
  assert.deepEqual(Array.from(appels[1].saisies),["sété","n","-"]);
  assert.equal(appels[1].origine[1],"sun");
  const descendants = n => !n?.enfants ? [] : n.enfants.flat(Infinity).flatMap(e => [e,...descendants(e)]);
  const journal = descendants(doc.render()).find(n => n?.props?.class === "ed-journal");
  const elements = descendants(journal);
  assert.deepEqual(elements.filter(n => n?.props?.class === "sql-numero").map(n => n.enfants[0]),[1,2]);
  assert.deepEqual(elements.filter(n => n?.props?.class === "sql-mot").map(n => n.enfants[0]),["UPDATE","SET"]);
  cellule(0,2).ondblclick({});
  touche("F2");
  assert.equal(document.activeElement,zone);
  cellule(0,0).onmousedown({detail:1,preventDefault(){}});
  cellule(0,0).onmousedown({detail:2,preventDefault(){}});
  assert.equal(document.activeElement.value,"été");
  saisir("");
  erreur = {erreur:"CHECK",code:19};
  new Element("button").focus();
  await tour();
  assert.equal(appels[2].saisies[0],"s");
  assert.match(ligne(0).className,/erreur/);
  assert.equal(doc.enAttente(),true);
  assert.equal(definition.onglets.table.etat(options.donnees).avertir,true);
  assert.equal(await definition.onglets.table.avantFermeture(options.donnees),false);
  assert.equal(cellule(0,0).textContent,"");
  zone.focus();
  touche("F2");
  saisir("corrigée");
  erreur = {conflit:"modification concurrente"};
  touche("Enter");
  await tour();
  assert.equal(doc.conflit,true);
  erreur = null;
  await doc.commandes.appliquer(()=>doc.recharger());
  assert.equal(cellule(0,0).textContent,"relue");
  assert.equal(doc.enAttente(),false);
  const numero = (i,ctrlKey=false)=>cellule(i,-1).onmousedown({ctrlKey,preventDefault(){}});
  numero(0);
  numero(1,true);
  touche("Delete");
  assert.equal(appels.length,5);
  bac.window.confirm = texte=>texte.includes("2 lignes");
  touche("Delete");
  await tour();
  assert.deepEqual(appels.slice(5).map(a=>a.origine[0]),["i2","i1"]);
  assert.equal(cellule(0,-1).textContent,"+");
  touche("A");
  touche("Enter");
  await tour();
  assert.equal(appels[7].action,"ajouter");
  assert.deepEqual(Array.from(appels[7].saisies),["sA","-","-"]);
  assert.equal(cellule(0,1).textContent,"défaut");
  assert.equal(cellule(1,-1).textContent,"+");
  grille.componentWillUnmount();
}
verifier().catch(e=>{ console.error(e); process.exitCode=1; });
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        $sortie = & node.exe $fichier $json 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }
}
