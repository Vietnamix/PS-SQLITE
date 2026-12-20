BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Tri et filtre de la grille en lecture' {
    It 'trie comme SQLite, filtre, réécrit la requête, copie selon le tri et le filtre affichés, et laisse la grille modifiable inchangée' {
        $ressources = [ordered]@{}
        foreach ($route in '/textes.js','/editeur-sql.js','/grille.js') { $ressources[$route] = $fichiers[$route].Texte }
        $json = Join-Path $TestDrive 'tri.json'
        $fichier = Join-Path $TestDrive 'tri.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test = @'
"use strict";
const assert = require("node:assert/strict");
const vm = require("node:vm");
const ressources = JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
// DOM simulé : arbre, attributs, événements, focus et presse-papiers.
class Element {
  constructor(tag) {
    this.localName = tag; this.childNodes = []; this.style = {}; this.className = ""; this.events = {};
    this.attributs = {}; this.texte = ""; this.hidden = false; this.disabled = false; this.title = "";
    this.scrollTop = 0; this.scrollLeft = 0; this.clientHeight = 250; this.clientWidth = 800; this.value = "";
    this.classList = {add:c => { this.className += " " + c; }, remove:c => { this.className = this.className.replace(" " + c, ""); }};
  }
  get children() { return this.childNodes; }
  get textContent() { return this.texte + this.childNodes.map(c => c.textContent).join(""); }
  set textContent(s) { this.texte = String(s); this.childNodes = []; }
  append(...enfants) { for (const c of enfants) { c.parentNode?.childNodes.splice(c.parentNode.childNodes.indexOf(c),1); this.childNodes.push(c); c.parentNode = this; } }
  replaceChildren(...enfants) { this.childNodes = []; this.append(...enfants); }
  createTHead() { const e = new Element("thead"); this.append(e); return e; }
  createTBody() { const e = new Element("tbody"); this.append(e); return e; }
  insertRow() { const e = new Element("tr"); this.append(e); return e; }
  insertCell() { const e = new Element("td"); this.append(e); return e; }
  setAttribute(n, v) { this.attributs[n] = String(v); }
  getAttribute(n) { return this.attributs[n]; }
  addEventListener(n, f) { this.events[n] = f; }
  focus() { document.activeElement = this; }
  tous() { return this.childNodes.flatMap(c => [c, ...c.tous()]); }
  classe(nom) { return this.tous().filter(e => e.className.split(" ").includes(nom)); }
}
let copie = null, ecouteCopie = null;
const document = {
  createElement: tag => new Element(tag), documentElement: {}, activeElement: null,
  addEventListener: (n, f) => { if (n === "copy") ecouteCopie = f; },
  removeEventListener: () => { ecouteCopie = null; },
  execCommand: () => { ecouteCopie?.({clipboardData:{setData:(_, v) => { copie = v; }}, preventDefault() {}}); return true; }
};
let menu = null;
const h = (tag, props, ...enfants) => ({tag, props, enfants});
class Component { constructor(props) { this.props = props; } }
const bac = vm.createContext({document, atob, preact:{Component, h}, PSMenu:{afficher:(e, actions) => { menu = actions; }},
  getComputedStyle:() => ({getPropertyValue:() => "22px"}), ResizeObserver:class { observe() {} disconnect() {} },
  setTimeout, clearTimeout, navigator:{}, performance, console});
for (const [route, texte] of Object.entries(ressources)) vm.runInContext(texte, bac, {filename:route});
const lire = code => vm.runInContext(code, bac);
const TriGrille = lire("TriGrille"), creerGrille = lire("creerGrille"), Grille = lire("Grille"), T = lire("T");

// ---------------------------------------------------------------- Ordre des types
const ordre = [null, "-Infinity", "-9223372036854775808", -9007199254740991, -1.5, -0, 2, 9007199254740991,
  9007199254740992, "9007199254740993", "9223372036854775807", "Infinity",
  "", "-9007199254740991", "09007199254740993", "12", "9007199254740993 ", "A", "Infinityx", "a", "é", "�", "😀",
  {base64:""}, {base64:"AA=="}, {base64:"AAE="}, {base64:"/w=="}];
assert.equal(TriGrille.grandNombre("9007199254740992"), true);
assert.equal(TriGrille.grandNombre("9007199254740991"), false);
assert.equal(TriGrille.grandNombre("9223372036854775808"), false);
for (let k = 1; k < ordre.length; k++) {
  const r = TriGrille.comparerValeurs(ordre[k-1], ordre[k]);
  assert.ok(r < 0, "ordre " + (k-1) + " / " + k + " : " + r);
}
assert.equal(TriGrille.comparerValeurs(0, -0), 0);
assert.equal(TriGrille.comparerValeurs("9007199254740992", 9007199254740992), 0);
assert.ok(TriGrille.comparerValeurs("9007199254740993", 9007199254740992) > 0);
assert.ok(TriGrille.comparerValeurs("-9007199254740993", -9007199254740992) < 0);
assert.ok(TriGrille.comparerValeurs("😀", "￿") > 0, "point de code et non unité UTF-16");
// Un tri réel de la colonne rend le même ordre, quel que soit l'ordre d'arrivée.
{
  const melange = ordre.map((v, k) => [k, v]).reverse();
  const g = creerGrille({colonnes:["k","v"], lignes:melange});
  const hote = new Element("div");
  hote.append(...g.elements);
  const bouton = g.element.classe("tri")[1];
  bouton.onclick({});
  const lus = g.element.classe("tri")[0].parentNode.parentNode.parentNode.parentNode.children[2].children
    .filter(r => r.children.length > 1).map(r => Number(r.children[1].textContent));
  assert.deepEqual(lus.slice(0, 11), [...ordre.keys()].slice(0, 11));
}

// ---------------------------------------------------------------- Grille de démonstration
const colonnes = ["id","nom","note","ville"];
const lignes = [
  [1,"Hélène",12.5,"Paris"],
  [2,"élégant",null,"Lyon"],
  [3,"Zoé",12.5,"Paris"],
  [4,null,"9007199254740993","Nice"],
  [5,"alain",-3,"Lyon"],
  [6,"Élise",12.5,null]];
const jeu = {colonnes, lignes, nombre:6};
const avant = JSON.stringify(lignes);
let reecrit = null;
const sql = "-- tête\nSELECT * FROM \"clients\" LIMIT 6 -- fin\n;\n";
const bilan = {jeux:[jeu], messages:[{debut:8, texte:"SELECT * FROM \"clients\" LIMIT 6 -- fin\n;"}], envoi:{sql, decalage:0}};
const g = creerGrille(jeu, undefined, {bilan, indice:0, reecrire:t => { reecrit = t; }});
const hote = new Element("div");
hote.append(...g.elements);
const zone = g.element, barre = g.elements[0];
assert.equal(g.elements.length, 2);
const thead = zone.children[0].children[1], tbody = zone.children[0].children[2];
const entetes = thead.children[0].children, filtres = thead.children[1];
const boutons = zone.classe("tri"), saisies = zone.classe("grille-filtre");
const affiches = () => tbody.children.filter(r => !r.children[0].attributs["aria-hidden"]).map(r => Number(r.children[0].textContent));
const evt = (props = {}) => ({target:zone, preventDefault() {}, stopPropagation() {}, ...props});
const touche = (key, props = {}) => zone.events.keydown(evt({key, ...props}));
assert.equal(boutons.length, 4);
assert.equal(boutons[2].getAttribute("aria-label"), "Trier par « note »");
assert.equal(entetes[3].getAttribute("aria-sort"), "none");
assert.equal(filtres.hidden, true);
assert.equal(barre.hidden, true);
assert.deepEqual(affiches(), [1,2,3,4,5,6]);

// Tri croissant, décroissant, puis ordre d'origine ; tri stable dans les deux sens.
boutons[2].onclick({});
assert.deepEqual(affiches(), [2,5,1,3,6,4]);
assert.equal(entetes[3].getAttribute("aria-sort"), "ascending");
assert.equal(entetes[3].className, "trie");
assert.equal(boutons[2].textContent, "▲");
const numero = tbody.children[0].children[0];
assert.equal(numero.title, "Ligne d’origine 2, position affichée 1");
boutons[2].onclick({});
assert.deepEqual(affiches(), [4,1,3,6,5,2]);
assert.equal(entetes[3].getAttribute("aria-sort"), "descending");
boutons[2].onclick({});
assert.deepEqual(affiches(), [1,2,3,4,5,6]);
assert.equal(entetes[3].getAttribute("aria-sort"), "none");
assert.equal(tbody.children[0].children[0].title, "");
// Clé secondaire par Maj+clic, sens changé à son rang, puis retirée.
boutons[3].onclick({});
boutons[2].onclick({shiftKey:true});
assert.deepEqual(affiches(), [6,2,5,4,1,3]);
assert.equal(boutons[3].textContent, "▲1");
assert.equal(boutons[2].textContent, "▲2");
boutons[2].onclick({shiftKey:true});
assert.deepEqual(affiches(), [6,5,2,4,1,3]);
assert.equal(boutons[2].textContent, "▼2");
assert.match(boutons[2].title, /Tri décroissant \(clé 2\)/);
boutons[2].onclick({shiftKey:true});
assert.equal(boutons[2].textContent, "↕");
assert.deepEqual(affiches(), [6,2,5,4,1,3]);
// Un clic simple sur une autre colonne repart d'une seule clé.
boutons[0].onclick({});
assert.deepEqual(affiches(), [1,2,3,4,5,6]);
assert.equal(entetes[4].getAttribute("aria-sort"), "none");
boutons[0].onclick({});
assert.deepEqual(affiches(), [6,5,4,3,2,1]);
boutons[0].onclick({});
assert.equal(JSON.stringify(lignes), avant, "jeu.lignes n'est jamais réordonné");

// ---------------------------------------------------------------- Filtres
touche("F", {ctrlKey:true, shiftKey:true});
assert.equal(filtres.hidden, false);
assert.equal(document.activeElement, saisies[0]);
assert.equal(zone.classe("grille-bouton-filtres")[0].getAttribute("aria-pressed"), "true");
const saisir = (k, v) => { saisies[k].value = v; saisies[k].oninput(); };
saisir(1, "ELE");
assert.deepEqual(affiches(), [1,2]);
assert.equal(barre.hidden, false);
assert.equal(barre.classe("grille-compte")[0].textContent, "2 lignes sur 6");
assert.match(barre.textContent, /« nom » contient « ELE »/);
saisir(1, "  null ");
assert.deepEqual(affiches(), [4]);
assert.equal(barre.classe("grille-compte")[0].textContent, "1 ligne sur 6");
saisir(1, "");
saisir(2, "12,5");
assert.deepEqual(affiches(), []);
saisir(2, "12.5");
assert.deepEqual(affiches(), [1,3,6]);
saisir(2, "nul");
assert.deepEqual(affiches(), [], "une valeur NULL ne répond qu'au filtre NULL");
saisir(2, "");
saisir(1, "e");
saisir(3, "PAR");
assert.deepEqual(affiches(), [1,3]);
// Dans un champ, les touches restent au champ ; Échap rend le focus à la grille.
let pris = false;
zone.events.keydown(evt({key:"ArrowDown", target:saisies[3], preventDefault() { pris = true; }}));
assert.equal(pris, false);
zone.events.keydown(evt({key:"Escape", target:saisies[3]}));
assert.equal(document.activeElement, zone);
touche("f", {ctrlKey:true, shiftKey:true});
assert.equal(filtres.hidden, true);
assert.deepEqual(affiches(), [1,3], "masquer la rangée garde les filtres, rappelés dans le bandeau");
barre.children.find(b => b.textContent === "Effacer les filtres").onclick();
assert.deepEqual(affiches(), [1,2,3,4,5,6]);
assert.equal(saisies[1].value, "");
assert.equal(barre.hidden, true);

// ---------------------------------------------------------------- Menu contextuel
const cellule = (pos, c) => tbody.children.filter(r => !r.children[0].attributs["aria-hidden"])[pos].children[c+1];
const menuSur = (pos, c) => {
  cellule(pos, c).onmousedown({button:2, preventDefault() {}});
  menu = null;
  zone.events.contextmenu(evt());
  return libelle => menu.find(a => a.libelle === libelle);
};
let choix = menuSur(0, 3);
assert.deepEqual(Array.from(menu, a => a.libelle), ["Copier (Ctrl+C)","Copier avec les en-têtes (Ctrl+Maj+C)","Tout sélectionner (Ctrl+A)",
  "Filtrer sur cette valeur","Exclure cette valeur","Effacer les filtres","Trier croissant","Trier décroissant"]);
assert.equal(choix("Effacer les filtres").desactive(), true);
choix("Filtrer sur cette valeur").executer();
assert.deepEqual(affiches(), [1,3]);
assert.match(barre.textContent, /« ville » = « Paris »/);
choix = menuSur(0, 0);
choix("Exclure cette valeur").executer();
assert.deepEqual(affiches(), [3]);
choix = menuSur(0, 0);
assert.equal(choix("Effacer les filtres").desactive(), false);
choix("Effacer les filtres").executer();
choix = menuSur(3, 3);
choix("Exclure cette valeur").executer();
assert.deepEqual(affiches(), [1,2,3,5,6], "exclure une valeur garde les NULL");
choix = menuSur(4, 3);
choix("Exclure cette valeur").executer();
assert.deepEqual(affiches(), [1,2,3,5]);
assert.match(barre.textContent, /« ville » ≠ « Nice » ; « ville » ≠ NULL/);
choix = menuSur(0, 2);
choix("Trier décroissant").executer();
assert.deepEqual(affiches(), [1,3,5,2]);
choix = menuSur(0, 1);
choix("Trier croissant").executer();
assert.deepEqual(affiches(), [1,3,5,2], "« Hélène » < « Zoé » < « alain » < « élégant » en BINARY");
assert.equal(barre.classe("grille-avert").length, 0, "jeu complet : pas d'avertissement");

// ---------------------------------------------------------------- Copie et clavier après tri et filtre
zone.focus();
touche("Home", {ctrlKey:true});
touche("ArrowDown", {shiftKey:true});
touche("ArrowRight", {shiftKey:true});
touche("c", {ctrlKey:true, shiftKey:true});
assert.equal(copie, "id\tnom\r\n1\tHélène\r\n3\tZoé");
touche("End", {ctrlKey:true});
const active = tbody.children.find(r => r.children.some(c => c.className.split(" ").includes("sel")));
assert.equal(active.children[0].textContent, "2", "Ctrl+Fin va à la dernière ligne affichée");
touche("a", {ctrlKey:true});
touche("c", {ctrlKey:true});
assert.equal(copie.split("\r\n").map(l => l.split("\t")[0]).join(","), "1,3,5,2");
// Choisir une colonne par son en-tête suit aussi la vue filtrée.
entetes[2].onmousedown({target:entetes[2], button:0, preventDefault() {}});
touche("c", {ctrlKey:true});
assert.equal(copie, "Hélène\r\nZoé\r\nalain\r\nélégant");

// ---------------------------------------------------------------- Avertissement et réécriture
jeu.plafondAtteint = true;
g.regler({bilan:{...bilan}, indice:0});
assert.match(barre.classe("grille-avert")[0].textContent, /Plafond atteint : le tri et le filtre ne portent que sur les 6 lignes chargées/);
const reecrire = () => barre.children.find(b => b.textContent === "Réécrire la requête");
saisir(1, "ÉL");
reecrire().onclick();
assert.equal(reecrit, 'SELECT * FROM (\nSELECT * FROM "clients" LIMIT 6\n) AS r\nWHERE "nom" LIKE \'%ÉL%\' ESCAPE \'\\\'\n' +
  '  AND "ville" IS NOT \'Nice\'\n  AND "ville" IS NOT NULL\nORDER BY "nom" ASC;');
jeu.partiel = true;
g.regler({bilan, indice:0});
assert.match(barre.classe("grille-avert")[0].textContent, /^Lecture incomplète/);
// Les cas où la correspondance n'est pas sûre : la réécriture n'est pas proposée et le bandeau dit pourquoi.
const raison = b => { g.regler({bilan:b, indice:0}); assert.equal(reecrire(), undefined); return barre.classe("grille-raison")[0].textContent; };
assert.equal(raison({jeux:[jeu], messages:bilan.messages}), "Réécriture non proposée : " + T.raisonInconnue);
assert.equal(raison({...bilan, messages:[...bilan.messages, {debut:40, texte:"INSERT INTO t VALUES (1);"}]}), "Réécriture non proposée : " + T.raisonLot);
assert.equal(raison({jeux:[jeu], messages:[{debut:0, texte:"PRAGMA table_info(t);"}], envoi:{sql:"PRAGMA table_info(t);", decalage:0}}),
  "Réécriture non proposée : " + T.raisonType);
assert.equal(raison({...bilan, messages:[{debut:9, texte:"ELECT"}]}), "Réécriture non proposée : " + T.raisonInconnue);
assert.equal(raison({...bilan, messages:[{debut:8, texte:"SELECT * FROM autre"}]}), "Réécriture non proposée : " + T.raisonInconnue);
g.regler({bilan, indice:0, reecrire:undefined});
assert.equal(reecrire(), undefined);
// Instructions et littéraux, hors de la grille.
assert.equal(TriGrille.instruction({jeux:[1,2], messages:[{debut:0, texte:"SELECT 1;"}, {debut:10, texte:"SELECT 2;"}],
  envoi:{sql:"SELECT 2;", decalage:10}}, 1).sql, "SELECT 2");
assert.equal(TriGrille.instruction({jeux:[1], messages:[{debut:0, texte:"WITH x(a) AS (SELECT 1) SELECT a FROM x"}],
  envoi:{sql:"WITH x(a) AS (SELECT 1) SELECT a FROM x", decalage:0}}, 0).sql, "WITH x(a) AS (SELECT 1) SELECT a FROM x");
assert.equal(TriGrille.instruction({jeux:[1], messages:[{debut:0, texte:"VALUES (1),(2);"}],
  envoi:{sql:"VALUES (1),(2);", decalage:0}}, 0).sql, "VALUES (1),(2)");
assert.equal(TriGrille.instruction({jeux:[1], messages:[{debut:0, texte:"WITH x AS (SELECT 1) DELETE FROM t RETURNING *"}],
  envoi:{sql:"WITH x AS (SELECT 1) DELETE FROM t RETURNING *", decalage:0}}, 0).raison, T.raisonType);
assert.equal(TriGrille.instruction({jeux:[1], messages:[{debut:0, texte:"EXPLAIN SELECT 1"}],
  envoi:{sql:"EXPLAIN SELECT 1", decalage:0}}, 0).raison, T.raisonType);
assert.equal(TriGrille.litteral(null), "NULL");
assert.equal(TriGrille.litteral(-2.5), "-2.5");
assert.equal(TriGrille.litteral("9007199254740993"), "9007199254740993");
assert.equal(TriGrille.litteral("Infinity"), "9e999");
assert.equal(TriGrille.litteral("-Infinity"), "-9e999");
assert.equal(TriGrille.litteral("l'été"), "'l''été'");
assert.equal(TriGrille.litteral({base64:"AKv/"}), "X'00ABFF'");
assert.equal(TriGrille.requete("SELECT 1", ["a\"b","c"], [{c:1, desc:true}],
  [{c:0, mode:"contient", texte:"50%_a'b\\"}, {c:1, mode:"egal", v:null}, {c:0, mode:"contient", texte:"Null"}]).sql,
  'SELECT * FROM (\nSELECT 1\n) AS r\nWHERE "a""b" LIKE \'%50\\%\\_a\'\'b\\\\%\' ESCAPE \'\\\'\n  AND "c" IS NULL\n  AND "a""b" IS NULL\nORDER BY "c" DESC;');
assert.equal(TriGrille.requete("SELECT 1", ["Nom","x","nom"], [{c:1, desc:false}], []).sql !== undefined, true);
assert.equal(TriGrille.requete("SELECT 1", ["Nom","x","nom"], [{c:2, desc:false}], []).raison, T.raisonNoms.replace("{nom}", "nom"));

// ---------------------------------------------------------------- Réception en cours
const recu = {colonnes:["a"], lignes:[[2],[1]], nombre:2};
const r = creerGrille(recu, undefined, {enCours:true});
new Element("div").append(...r.elements);
const [br] = r.element.classe("tri");
assert.equal(br.disabled, true);
assert.equal(br.title, T.triAttente);
assert.equal(r.element.classe("grille-bouton-filtres")[0].disabled, true);
assert.equal(r.element.classe("grille-filtre")[0].disabled, true);
br.onclick({});
const corpsR = () => r.element.children[0].children[2].children.filter(x => !x.children[0].attributs["aria-hidden"]).map(x => x.children[0].textContent);
assert.deepEqual(corpsR(), ["1","2"]);
r.element.events.keydown({key:"F", ctrlKey:true, shiftKey:true, target:r.element, preventDefault() {}, stopPropagation() {}});
assert.equal(r.element.children[0].children[1].children[1].hidden, true);
r.element.children[0].children[2].children[0].children[1].onmousedown({button:2, preventDefault() {}});
r.element.events.contextmenu({target:r.element});
assert.equal(menu.find(a => a.libelle === "Trier croissant").desactive(), true);
assert.equal(menu.find(a => a.libelle === "Trier croissant").raison(), T.triAttente);
recu.lignes.push([0]);
r.regler({enCours:false});
assert.equal(br.disabled, false);
br.onclick({});
assert.deepEqual(corpsR(), ["3","2","1"]);

// ---------------------------------------------------------------- Composant : un nouveau résultat remet à zéro
const composant = new Grille({jeu:{colonnes:["a"], lignes:[[2],[1]]}, enCours:false});
composant.base = new Element("div");
composant.componentDidMount();
assert.equal(composant.base.children.length, 2);
composant.base.children[1].classe("tri")[0].onclick({});
assert.equal(composant.base.children[1].children[0].children[1].children[0].children[1].getAttribute("aria-sort"), "ascending");
const props = composant.props;
composant.props = {...props, enCours:true};
composant.componentDidUpdate(props);
assert.equal(composant.base.children[1].classe("tri")[0].disabled, true);
const props2 = composant.props;
composant.props = {jeu:{colonnes:["a"], lignes:[[3]]}, enCours:false};
composant.componentDidUpdate(props2);
assert.equal(composant.base.children[1].children[0].children[1].children[0].children[1].getAttribute("aria-sort"), "none");

// ---------------------------------------------------------------- Grille modifiable inchangée
const edition = {lectureSeule:false, decorer() {}, modifiable:() => true, modifiee:() => false, defaut:() => "", hex:() => "0x",
  occupe:() => false, enAttente:() => false, selectionMultiple:() => false, selectionner() {}};
const e1 = creerGrille({colonnes:["a","b"], lignes:[[1,"x"],[2,"y"]]}, edition);
assert.equal(e1.elements.length, 1);
assert.equal(e1.element.className, "grille-conteneur");
assert.equal(e1.element.children[0].children[1].children.length, 1, "pas de rangée de filtres");
assert.deepEqual(e1.element.children[0].children[1].children[0].children.map(th => th.children.map(x => x.className).join(",")), ["","prise","prise"]);
assert.equal(e1.element.children[0].children[1].children[0].children[1].getAttribute("aria-sort"), undefined);
assert.equal(typeof edition.commandes.enregistrer, "function");
e1.liberer();
const e2 = creerGrille({colonnes:["a"], lignes:[[1]]}, {lectureSeule:true});
assert.equal(e2.elements.length, 1);
assert.equal(e2.element.classe("tri").length, 0);
e2.element.children[0].children[2].children[0].children[1].onmousedown({button:2, preventDefault() {}});
e2.element.events.contextmenu({target:e2.element});
assert.deepEqual(Array.from(menu, a => a.libelle), ["Copier (Ctrl+C)","Copier avec les en-têtes (Ctrl+Maj+C)","Tout sélectionner (Ctrl+A)"]);
e2.element.events.keydown({key:"F", ctrlKey:true, shiftKey:true, target:e2.element, preventDefault() { throw Error("pris"); }, stopPropagation() {}});

// ---------------------------------------------------------------- Grande grille mesurée
const villes = ["Paris","Lyon","Marseille","Nîmes","Besançon","Orléans","Évreux","Saint-Étienne"];
let graine = 7;
const hasard = () => (graine = (graine * 1103515245 + 12345) % 2147483648) / 2147483648;
const grandes = Array.from({length:100000}, (_, i) => [i+1, "Client " + Math.floor(hasard()*1e6).toString(36) + (i % 7 ? "" : " été"),
  i % 50 ? Math.round(hasard()*1e6)/100 : null, villes[i % villes.length], i % 1000 ? Math.floor(hasard()*1e9) : "9007199254740993"]);
const grand = creerGrille({colonnes:["id","nom","montant","ville","code"], lignes:grandes}, undefined, {});
new Element("div").append(...grand.elements);
const gb = grand.element.classe("tri"), gs = grand.element.classe("grille-filtre");
const corpsG = grand.element.children[0].children[2];
const mesurer = (nom, action) => {
  const t0 = performance.now();
  action();
  const ms = performance.now() - t0;
  console.log("MESURE " + nom + " : " + ms.toFixed(1) + " ms");
  assert.ok(ms < 1000, nom + " en " + ms.toFixed(1) + " ms");
  return ms;
};
mesurer("tri texte croissant (clés construites)", () => gb[1].onclick({}));
mesurer("tri texte décroissant (clés en cache)", () => gb[1].onclick({}));
mesurer("tri réel croissant (clés construites)", () => gb[2].onclick({}));
mesurer("tri entier avec grands entiers", () => gb[4].onclick({}));
mesurer("tri sur deux clés (ville puis montant)", () => { gb[3].onclick({}); gb[2].onclick({shiftKey:true}); });
mesurer("filtre « contient » sans accent sur 100 000 lignes (textes pliés)", () => { gs[1].value = "ete"; gs[1].oninput(); });
mesurer("second filtre « contient » avec accent", () => { gs[3].value = "É"; gs[3].oninput(); });
mesurer("effacer les filtres", () => { gs[1].value = gs[3].value = ""; gs[1].oninput(); gs[3].oninput(); });
const premiers = corpsG.children.filter(x => !x.children[0].attributs["aria-hidden"]).slice(0, 3).map(x => x.children[4].textContent);
assert.deepEqual(premiers, ["Besançon","Besançon","Besançon"]);
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        # Sous Windows PowerShell 5.1, la sortie d'erreur de node deviendrait une exception qui ne garde
        # que sa première ligne : la lire en entier pour que l'échec d'une assertion reste lisible.
        $ancien = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $sortie = & node.exe $fichier $json 2>&1 | ForEach-Object { "$_" }
        } finally { $ErrorActionPreference = $ancien }
        $sortie | Where-Object { "$_" -like 'MESURE *' } | ForEach-Object { Write-Host "    $_" }
        $LASTEXITCODE | Should -Be 0 -Because ($sortie -join [Environment]::NewLine)
    }
}
