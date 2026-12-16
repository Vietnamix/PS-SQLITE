"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const ressources = JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
const sessionA = {id:"base A",nom:"Première",chemin:"D:\\premiere.sqlite"};
const sessionB = {id:"base B",nom:"Seconde",chemin:"D:\\seconde.sqlite"};
const objet = (nom, type = "table") => ({nom,type,nombre:1,cles:[],colonnes:[{nom:"nom",type:"TEXT"}]});
const source = objet("source");
const importee = objet("importée");
const autre = objet("autre");
const vue = objet("vue_importée","view");
const racine = {querySelectorAll:() => []};
const racineServeur = "D:\\";
const donnees = {nom:"Données été",chemin:racineServeur+"Données été",dossier:true};
const archives = {nom:"Archives",chemin:donnees.chemin+"\\Archives",dossier:true};
const ventes = {nom:"ventes.csv",chemin:donnees.chemin+"\\ventes.csv",dossier:false};
const notes = {nom:"notes.tsv",chemin:archives.chemin+"\\notes.tsv",dossier:false};
const dossiers = new Map([
  [racineServeur,{chemin:racineServeur,parent:null,entrees:[donnees]}],
  [donnees.chemin,{chemin:donnees.chemin,parent:racineServeur,entrees:[ventes,archives]}],
  [archives.chemin,{chemin:archives.chemin,parent:donnees.chemin,entrees:[notes]}]
]);
const documentFictif = {
  getElementById:id => id === "choix-fichier" ? dialogue : racine,
  addEventListener() {}
};
const boutonParcourir = {isConnected:true,focus() { documentFictif.activeElement = this; }};
const entreeFocus = {focus() { documentFictif.activeElement = this; }};
const dialogue = {
  open:false,
  showModal() { this.open = true; documentFictif.activeElement = this; },
  close() { this.open = false; },
  querySelector() { return entreeFocus; }
};
const appels = [];
const sondes = [];
let arbre;
let schemaA = [source];
let schemaDiffere;
let creerVueDifferee;
let progression;
let etatInitial;

class Composant {
  constructor(props) { this.props = props; }
  setState(delta) { Object.assign(this.state,typeof delta === "function" ? delta(this.state) : delta); }
}

function fetchFictif(route, options) {
  appels.push(route);
  const ok = json => ({ok:true,json:async () => json});
  if (route.startsWith("/api/dossier?")) {
    const parametres = new URL(route,"http://localhost").searchParams;
    const chemin = parametres.get("chemin");
    const dossier = dossiers.get(chemin) ||
      (parametres.get("parentSiFichier") === "1" && chemin === ventes.chemin && dossiers.get(donnees.chemin));
    if (parametres.get("type") === "csv" && dossier) return ok(dossier);
    return {ok:false,json:async () => ({erreur:"Dossier introuvable."})};
  }
  switch (route) {
    case "/api/presence": return ok({});
    case "/api/sessions": return ok([sessionA,sessionB]);
    case "/api/capacites": return ok({sqlite:"3.43",dossier:"D:\\"});
    case "/api/schema?id=base%20B": return ok([autre]);
    case "/api/schema?id=base%20A": return schemaDiffere ? schemaDiffere.then(ok) : ok(schemaA);
    case "/api/modules/import-csv/demarrer": return ok({travail:"import",etat:etatInitial});
    case "/api/modules/import-csv/progression?travail=import&id=base%20A":
      return ok({travail:"import",etat:progression.shift()});
    case "/api/modules/jointures/vue": {
      const {id,nom,confirmation,sql} = JSON.parse(options.body);
      assert.equal(id,sessionA.id);
      assert.equal(nom,vue.nom);
      assert.equal(confirmation,true);
      assert.match(sql,/INNER JOIN "main"\."importée"/);
      return creerVueDifferee.then(ok);
    }
    default: throw Error("Route inattendue " + route);
  }
}

const bac = vm.createContext({
  window:{setInterval() {}}, document:documentFictif, localStorage:{}, location:{}, Grille:null,
  preact:{Component:Composant,h:(tag, props, ...enfants) => ({tag,props,enfants}),render:app => { arbre = app; }},
  htm:{bind:() => () => null}, fetch:fetchFictif,
  setTimeout:fn => sondes.push(fn), sessionA, sessionB, source, importee
});
const evaluer = texte => vm.runInContext(texte,bac);
const schemaPublie = () => evaluer("schema");
const dernierOnglet = () => evaluer("documentActif");
const nombreLectures = () => appels.filter(r => r === "/api/schema?id=base%20A").length;
const tour = () => new Promise(ok => setImmediate(ok));

function instancier(module, type, donnees) {
  const ouvrir = evaluer(`PSModules.modules().find(([id]) => id === ${JSON.stringify(module)})[1].onglets.${type}.rendre`);
  const contexte = evaluer(`contexteModule(${JSON.stringify(module)})`);
  const {tag, props} = ouvrir({contexte,donnees});
  return new tag(props);
}

function trouver(noeud, predicat) {
  if (Array.isArray(noeud)) {
    for (const enfant of noeud) {
      const resultat = trouver(enfant,predicat);
      if (resultat) return resultat;
    }
    return;
  }
  if (!noeud?.tag) return;
  return predicat(noeud) ? noeud : trouver(noeud.enfants,predicat);
}

async function verifierParcours(j1) {
  const modale = () => trouver(arbre,n => n.tag === "dialog");
  const entree = fichier => trouver(modale(),n => n.tag === "button" && n.props.title === fichier.chemin);
  const bouton = (zone, texte) => trouver(zone,n => n.tag === "button" && n.enfants.includes(texte));
  const champ = () => trouver(j1.pageFichier(),n => n.tag === "input" && n.props.type === "text");
  const ouvrir = () => {
    boutonParcourir.focus();
    return bouton(j1.pageFichier(),"Parcourir…").props.onClick();
  };
  const debut = appels.length;
  champ().props.onInput({currentTarget:{value:ventes.chemin}});
  const premierChoix = ouvrir();
  assert.equal(dialogue.open,true);
  await tour();
  assert.equal(appels.at(-1),"/api/dossier?chemin="+encodeURIComponent(ventes.chemin)+"&type=csv&parentSiFichier=1");
  assert.ok(entree(ventes));
  await entree(archives).props.onClick({currentTarget:dialogue});
  assert.ok(entree(notes));
  assert.equal(documentFictif.activeElement,entreeFocus);
  await trouver(modale(),n => n.props?.title === "Dossier parent").props.onClick({currentTarget:entreeFocus});
  assert.ok(entree(ventes));
  await entree(archives).props.onClick({currentTarget:entreeFocus});
  let entreeInterceptee = false;
  entree(notes).props.onKeyDown({key:"Enter",preventDefault() { entreeInterceptee = true; }});
  await premierChoix;
  assert.equal(entreeInterceptee,true);
  assert.equal(dialogue.open,false);
  assert.equal(champ().props.value,notes.chemin);
  assert.equal(documentFictif.activeElement,boutonParcourir);

  const cheminInvalide = "D:\\Introuvable\\absent.csv";
  champ().props.onInput({currentTarget:{value:cheminInvalide}});
  const deuxiemeChoix = ouvrir();
  await tour();
  assert.equal(appels.at(-1),"/api/dossier?chemin="+encodeURIComponent(archives.chemin)+"&type=csv");
  assert.ok(entree(notes));
  let annulationInterceptee = false;
  modale().props.onCancel({preventDefault() { annulationInterceptee = true; }});
  await deuxiemeChoix;
  assert.equal(annulationInterceptee,true);
  assert.equal(dialogue.open,false);
  assert.equal(champ().props.value,cheminInvalide);
  assert.equal(documentFictif.activeElement,boutonParcourir);

  champ().props.onInput({currentTarget:{value:""}});
  const troisiemeChoix = ouvrir();
  await tour();
  await entree(notes).props.onClick();
  assert.equal(champ().props.value,"");
  assert.equal(bouton(modale(),"Ouvrir").props.disabled,false);
  await entree(notes).props.onDblClick();
  await troisiemeChoix;
  assert.equal(champ().props.value,notes.chemin);

  evaluer('derniersDossiers.clear()');
  champ().props.onInput({currentTarget:{value:cheminInvalide}});
  const quatriemeChoix = ouvrir();
  await tour();
  assert.equal(appels.at(-1),"/api/dossier?chemin="+encodeURIComponent(racineServeur)+"&type=csv");
  assert.ok(entree(donnees));
  bouton(modale(),"Annuler").props.onClick();
  await quatriemeChoix;
  assert.equal(champ().props.value,cheminInvalide);
  assert.equal(j1.state.etape,0);
  assert.equal(j1.state.source,null);
  assert.ok(appels.slice(debut).every(route => route.startsWith("/api/dossier?")));
  j1.setState({sourceMode:"fichier"});
  assert.equal(bouton(j1.pageFichier(),"Parcourir…"),undefined);
  j1.setState({sourceMode:"chemin"});
}

async function verifier() {
  for (const [route, texte] of Object.entries(ressources)) vm.runInContext(texte,bac,{filename:route});
  await tour();
  assert.equal(schemaPublie()[0],source);
  evaluer('selection=source; ouvrirDocument("import-csv","assistant",{},sessionA)');
  const onglet = dernierOnglet();
  const actualiser = evaluer('contexteModule("import-csv",{session:sessionA}).actualiserSchema');
  schemaA = [objet(source.nom,"view"),objet(source.nom),importee];
  assert.equal(await actualiser(),schemaA);
  assert.equal(evaluer("selection"),schemaA[1]);
  assert.equal(dernierOnglet(),onglet);

  let repondre;
  schemaDiffere = new Promise(ok => { repondre = ok; });
  const premiereLecture = actualiser();
  schemaDiffere = null;
  assert.equal(await actualiser(),schemaA);
  repondre([source]);
  assert.equal(await premiereLecture,schemaA);
  assert.equal(schemaPublie(),schemaA);

  schemaDiffere = Promise.resolve([importee]);
  const lecture = actualiser();
  await evaluer("choisir(sessionB)");
  const rendu = arbre;
  assert.equal(await lecture,undefined);
  assert.equal(arbre,rendu);
  assert.equal(schemaPublie()[0],autre);
  const lectures = nombreLectures();
  assert.equal(await actualiser(),undefined);
  assert.equal(await evaluer('contexteModule("import-csv",{session:null}).actualiserSchema()'),undefined);
  assert.equal(nombreLectures(),lectures);

  await evaluer("choisir(sessionA)");
  let rejeter;
  schemaDiffere = new Promise((_, rejet) => { rejeter = rejet; });
  const lectureEchouee = actualiser();
  await evaluer("choisir(sessionB)");
  rejeter(Error("Session fermée"));
  assert.equal(await lectureEchouee,undefined);
  schemaDiffere = null;

  schemaA = [source];
  await evaluer("choisir(sessionA)");
  evaluer('selection=source; ouvrirDocument("jointures","concepteur",{donnees:{numero:1}},sessionA)');
  const j2 = instancier("jointures","concepteur",{numero:1});
  const j1 = instancier("import-csv","assistant",{});
  await verifierParcours(j1);
  j1.options = () => ({});
  const debut = nombreLectures();
  etatInitial = "attente";
  progression = ["import","termine"];
  schemaA = [objet(source.nom,"view"),importee];
  await j1.demarrer();
  await sondes.shift()();
  assert.equal(nombreLectures(),debut);
  await sondes.shift()();
  assert.equal(nombreLectures(),debut+1);
  assert.equal(sondes.length,0);
  assert.equal(evaluer("selection"),null);
  assert.equal(schemaPublie(),schemaA);

  etatInitial = "termine";
  await j1.demarrer();
  assert.equal(nombreLectures(),debut+2);
  etatInitial = "annule";
  await j1.demarrer();
  assert.equal(nombreLectures(),debut+2);

  const anciennesProps = j2.props;
  j2.props = {...j2.props,contexte:evaluer('contexteModule("jointures")')};
  j2.componentDidUpdate(anciennesProps);
  // Le composant réel prépare une jointure entre les deux occurrences de la table importée.
  j2.poserTable(importee.nom);
  j2.poserTable(importee.nom);
  j2.ouvrirLien(j2.state.modele.liens[0]);
  j2.enregistrerLien();
  j2.setState({nomVue:vue.nom});
  const concepteur = dernierOnglet();
  let confirmer;
  creerVueDifferee = new Promise(ok => { confirmer = ok; });
  const creation = j2.creerVue({preventDefault() {}});
  await tour();
  assert.equal(nombreLectures(),debut+2);
  schemaA = [...schemaA,vue];
  confirmer({nom:vue.nom});
  await creation;
  assert.equal(j2.state.erreur,"");
  assert.equal(nombreLectures(),debut+3);
  assert.equal(schemaPublie().at(-1),vue);
  assert.equal(dernierOnglet(),concepteur);

  const propsAvantRetrait = j2.props;
  j2.props = {...j2.props,contexte:{...j2.props.contexte,schema:[vue]}};
  j2.componentDidUpdate(propsAvantRetrait);
  j2.ouvrirLien(j2.state.modele.liens[0]);
  assert.doesNotThrow(() => j2.render());
}

verifier().catch(e => { console.error(e); process.exitCode = 1; });
