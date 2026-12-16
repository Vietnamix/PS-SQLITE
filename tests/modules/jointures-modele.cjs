"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
let textes;
global.PSModules = {definirTextes: (_id,libelles) => { textes = libelles; }, textes: () => textes};
require("../../src/front/textes/jointures.js");
const j = require("../../src/front/modules/jointures.js");
const {schema,scenario} = JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
const cap = {right:true,full:true};
const modele = (...noms) => noms.reduce((m,nom) => j.ajouterTable(m,nom,schema),j.nouveauModele());
const critere = (m,n,colonne,options = {}) => ({
  id:m.suivant++,table:m.tables[n].id,colonne,alias:"",sortie:true,tri:"",ordre:1,
  op:"",valeur:"",valeur2:"",combinaison:"AND",groupe:false,agregat:"",...options
});
function joindre(m,g,d,type) {
  const lien = m.liens.find(l => l.gauche === m.tables[g].id && l.droite === m.tables[d].id);
  assert.ok(lien);
  Object.assign(lien,{type,proposee:false});
  return lien;
}
function verifierVentes() {
  const m = modele("clients","commandes","lignes_commande");
  assert.throws(() => j.generer(m,schema,cap),/relier toutes les tables/);
  const lien = joindre(m,0,1,"LEFT");
  assert.deepEqual(lien.paires,[{gauche:"id",droite:"client_id"}]);
  joindre(m,1,2,"INNER");
  for (const type of ["INNER","LEFT","RIGHT","FULL"]) {
    lien.type = type;
    assert.ok(j.generer(m,schema,cap).sql.includes(type+" JOIN"));
  }
  assert.throws(() => j.generer(m,schema,{right:true,full:false}),/sonde/);
  lien.type = "LEFT";
  lien.gauche = m.tables[1].id;
  lien.droite = m.tables[0].id;
  lien.paires = [{gauche:"client_id",droite:"id"}];
  assert.match(j.generer(m,schema,{right:false,full:false}).sql,/FROM "main"\."commandes"/);
  Object.assign(lien,{type:"LEFT",gauche:m.tables[0].id,droite:m.tables[1].id,paires:[{gauche:"id",droite:"client_id"}]});
  m.tables[0].alias = 'cl"ient';
  m.criteres = [
    critere(m,0,"nom",{alias:'N"om'}),
    critere(m,1,"id",{tri:"ASC",ordre:1}),
    critere(m,2,"numero_ligne",{tri:"ASC",ordre:2}),
    critere(m,0,"ville",{sortie:false,op:"=",valeur:"Orléans"})
  ];
  const q = j.generer(m,schema,cap);
  assert.match(q.sql,/"cl""ient"\."nom" AS "N""om"/);
  assert.match(q.sql,/WHERE "cl""ient"\."ville" = \?/);
  assert.deepEqual(q.valeurs,["Orléans"]);
  const etat = {format:"PS-SQLITE-J2",version:1,modele:m,mode:"visuel",sql:"",parametres:"[]",
    plafond:1000,separateur:";",bom:true};
  assert.deepEqual(j.generer(j.lireEtat(JSON.stringify(etat),schema).modele,schema,cap),q);
  assert.deepEqual(j.lireFichierSql('-- PS-SQLITE J2 ["Orléans"]\r\n'+q.sql),q);
  return q;
}

function verifierAgregats() {
  const m = modele("commandes");
  const agr = ["COUNT","SUM","AVG","MIN","MAX"];
  m.criteres = [
    critere(m,0,"statut",{groupe:true,tri:"ASC",op:"IN",valeur:'["livree","payee"]'}),
    ...agr.map(agregat => critere(m,0,"total_ttc",{agregat,alias:agregat,op:agregat === "COUNT" ? ">=" : "",valeur:"2"}))
  ];
  const q = j.generer(m,schema,cap);
  for (const agregat of agr) assert.ok(q.sql.includes(agregat+"("));
  assert.match(q.sql,/GROUP BY "commandes"\."statut"/);
  assert.match(q.sql,/HAVING COUNT\("commandes"\."total_ttc"\) >= CAST\(\? AS NUMERIC\)/);
  assert.deepEqual(q.valeurs,["livree","payee","2"]);
  const expr = {
    "=":" = ?", "<>":" <> ?", "<":" < ?", ">":" > ?", "<=":" <= ?", ">=":" >= ?",
    LIKE:" LIKE ?", IN:" IN (?, ?)", "IS NULL":" IS NULL","IS NOT NULL":" IS NOT NULL",BETWEEN:" BETWEEN ? AND ?"
  };
  m.criteres = Object.keys(expr).map((op,i) => critere(m,0,"statut",{
    op,combinaison:i === 1 ? "OR" : "AND",valeur:op === "IN" ? '["a","b"]' : "x' OR 1=1",valeur2:"ñ"
  }));
  const filtres = j.generer(m,schema,cap);
  Object.values(expr).forEach(s => assert.ok(filtres.sql.includes(s)));
  assert.match(filtres.sql,/ = \? OR /);
  assert.ok(!filtres.sql.includes("1=1"));
  assert.ok(filtres.valeurs.includes("x' OR 1=1"));
  return q;
}

function verifierAutoJointure() {
  const m = modele("categories","categories");
  assert.equal(m.tables[1].alias,"categories_2");
  const lien = m.liens.find(l => l.paires[0].gauche === "id");
  lien.proposee = false;
  lien.type = "LEFT";
  m.criteres = [critere(m,0,"nom"),critere(m,1,"nom",{alias:"enfant"})];
  const q = j.generer(m,schema,cap);
  assert.match(q.sql,/"categories"\."id" = "categories_2"\."parent_id"/);
  return q;
}

function verifierPropositions() {
  const a = modele("clients","commandes");
  const b = modele("articles","stocks");
  const c = modele("parents","enfants");
  assert.equal(a.liens.length,1);
  assert.equal(a.liens[0].source,"noms");
  assert.deepEqual(a.liens[0].paires,[{gauche:"id",droite:"client_id"}]);
  assert.deepEqual(b.liens[0].paires,[{gauche:"reference",droite:"reference"}]);
  assert.equal(c.liens.length,1);
  assert.equal(c.liens[0].source,"cle");
  assert.deepEqual(c.liens[0].paires,[{gauche:"zone",droite:"secteur"},{gauche:"code",droite:"identifiant"}]);
  joindre(c,0,1,"LEFT");
  const q = j.generer(c,schema,cap);
  assert.match(q.sql,/"parents"\."zone" = "enfants"\."secteur" AND "parents"\."code" = "enfants"\."identifiant"/);
  return q;
}

function volume() {
  const m = modele("clients","commandes","lignes");
  joindre(m,0,1,"LEFT");
  joindre(m,1,2,"INNER");
  m.criteres = [critere(m,0,"id",{tri:"ASC"}),critere(m,1,"id",{alias:"commande"}),critere(m,2,"quantite")];
  return j.generer(m,schema,cap);
}

const scenarios = {ventes:verifierVentes, agregats:verifierAgregats, auto:verifierAutoJointure,
  propositions:verifierPropositions, volume};
const resultat = scenarios[scenario]();
fs.writeFileSync(process.argv[3],JSON.stringify(resultat).replace(/[^\x00-\x7F]/g,c => "\\u"+c.charCodeAt(0).toString(16).padStart(4,"0")));
