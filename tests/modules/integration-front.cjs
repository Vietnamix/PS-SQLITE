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
  switch (route) {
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
  window:{}, document:{getElementById:() => racine,addEventListener() {}}, localStorage:{}, location:{}, Grille:null,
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
