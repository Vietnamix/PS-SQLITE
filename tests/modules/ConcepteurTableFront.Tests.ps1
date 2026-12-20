BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Concepteur de table dans un DOM simulé' {
    It 'synchronise le SQL, protège les données et dialogue avec la reconstruction' {
        $ressources=[ordered]@{}
        foreach ($route in '/textes.js','/registre.js','/editeur-sql.js','/textes/concepteur-table.js','/modules/concepteur-table.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $json=Join-Path $TestDrive 'table.json'
        $fichier=Join-Path $TestDrive 'table.cjs'
        $utf8=[Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),$utf8)
        $test=@'
"use strict";
const vm=require("node:vm"),fs=require("node:fs"),assert=require("node:assert/strict");
const h=(tag,props,...enfants)=>({tag,props:props || {},enfants});
const questions=[],appels=[],accords=[],titres=[];
const bac=vm.createContext({preact:{h},setTimeout,clearTimeout,document:{getElementById:()=>null},
  window:{confirm:s=>{questions.push(s);return accords.shift();}}});
for (const s of Object.values(JSON.parse(fs.readFileSync(process.argv[2],"utf8")))) vm.runInContext(s,bac);
const mod=new Map(vm.runInContext("PSModules.modules()",bac)).get("concepteur-table");
const [creer,modifier]=mod.menuContextuel,onglet=mod.onglets.table;
const copie=x=>JSON.parse(JSON.stringify(x));
const texte=x=>Array.isArray(x)?x.map(texte).join(""):x?.tag?texte(x.enfants):typeof x==="string"?x:"";
const noeuds=x=>Array.isArray(x)?x.flatMap(noeuds):x?.tag?[x,...noeuds(x.enfants)]:[];
const colonne=(nom,type="TEXT")=>({nom,type,source:nom,clauses:[]});
const definition=()=>({nom:"café",strict:false,sansRowid:false,colonnes:[colonne("id","INTEGER")],contraintes:[]});
let d,documentTable,version=3043002,actualisations=0,modification=false,copiePossible=true,echec=false,reconstruire=false;
const contrat={schema:"main",table:"café",nouveauNom:null,corps:'("id" TEXT)',colonnes:[{cible:"id",source:"id"}]};
const c={h,disponible:()=>true,session:{id:"s"},actualiserDocument:()=>{},actualiserSchema:async()=>actualisations++,
  ouvrirDocument:(type,o)=>{documentTable=o;d=o.donnees;return 34;},titreDocument:(id,s)=>titres.push(s),
  api:async(route,b)=>{
    appels.push([route,copie(b)]);
    if (route==="modules/concepteur-table/charger") return {version,schemas:["main","temp"],collations:["NOCASE"],tables:["p"],
      foreignKeys:false,...(b.table?{definition:definition(),ancienSql:"CREATE TABLE café(id INTEGER)"}:{})};
    if (route==="modules/concepteur-table/valider") {
      if (b.sql.includes("CONFLICT")) throw Error("Construction ON CONFLICT inconnue.");
      const m=definition();
      if (b.sql.includes("manuel")) m.colonnes.push(colonne("manuel"));
      return {definition:m,foreignKeys:false,instructions:b.table?[]:[b.sql],...(reconstruire?
        {motif:"Changement de type",reconstruction:contrat}:{})};
    }
    if (route==="modules/concepteur-table/appliquer") { assert.equal(b.confirme,true);modification=true;return {ok:true}; }
    if (route==="modules/reconstruction/plan") {
      assert.deepEqual(copie(b),{id:"s",...contrat});
      return {etapes:[{numero:1,sql:"PRAGMA foreign_keys=OFF",explication:"Suspendre les contrôles"}],
        recrees:{index:[],declencheurs:[],vues:[]},avertissements:["Attention aux vues"],copie:{possible:copiePossible,dossier:"D:/copies"}};
    }
    if (route==="modules/reconstruction/executer") {
      assert.deepEqual(copie(b),{id:"s",...contrat,confirme:true,...(!copiePossible?{sansCopie:true}:{})});
      if (echec) return {ok:false,erreur:"Contrainte refusée",etape:5,verificationCles:[]};
      reconstruire=false;
      return {ok:true,duree:18,copie:copiePossible?"D:/copies/base.sqlite":null,verificationCles:[]};
    }
    throw Error(route);
  }};
const vue=()=>onglet.rendre({contexte:c,donnees:d});
const trouver=pred=>{const x=noeuds(vue()).find(pred);assert.ok(x,String(pred));return x;};
const champ=n=>trouver(x=>x.props["aria-label"]===n);
const bouton=n=>trouver(x=>x.tag==="button" && texte(x)===n);
const cliquer=n=>{const b=bouton(n);assert.ok(!b.props.disabled,n);return b.props.onClick();};
const valeur=v=>({currentTarget:{value:v,checked:v}});
const saisir=(n,v)=>champ(n).props.onInput(valeur(v));
const cocher=(n,v)=>champ(n).props.onChange(valeur(v));
const executer=()=>appels.filter(x=>x[0]==="modules/reconstruction/executer").length;
async function verifier() {
  assert.ok(creer.visible(c));
  assert.ok(creer.visible({...c,objet:{type:"tables"}}));
  const table={type:"table",nom:"clients"};
  assert.ok(modifier.visible({...c,objet:table}));
  for (const o of [{type:"view"}, {...table,nom:"sqlite_stat1"},{...table,virtuelle:true},{type:"systeme"}])
    assert.ok(!modifier.visible({...c,objet:o}));
  assert.ok(!modifier.visible({...c,objet:table,complements:{virtuelles:[{nom:"clients"}]}}));
  await creer.executer(c);
  assert.equal(documentTable.titre,"Nouvelle table · main");
  assert.match(texte(vue()),/foreign_keys/);
  saisir("Nom de la table",'été "select"');
  saisir("Colonne 1","id");saisir("Type 1","INTEGER");cocher("Clé primaire 1",true);cocher("AUTOINCREMENT",true);
  assert.match(d.editeur.texte(),/"été ""select"""[\s\S]*"id" INTEGER PRIMARY KEY AUTOINCREMENT/);
  assert.ok(champ("WITHOUT ROWID").props.disabled);
  cocher("AUTOINCREMENT",false);
  cliquer("Ajouter une colonne");saisir("Colonne 2","nom");
  cocher("Clé primaire 2",true);
  assert.match(d.editeur.texte(),/PRIMARY KEY \("id", "nom"\)/);
  cocher("Clé primaire 2",false);
  cocher("COLLATE 2","NOCASE");saisir("DEFAULT 2","'abc'");cocher("NOT NULL 2",true);
  assert.match(d.editeur.texte(),/COLLATE "NOCASE" DEFAULT 'abc' NOT NULL/);
  const lignes=()=>noeuds(vue()).filter(n=>n.tag==="tr" && n.props.onKeyDown);
  lignes()[1].props.onKeyDown({altKey:true,key:"ArrowUp",preventDefault:()=>{}});
  assert.equal(d.modele.colonnes[0].nom,"nom");
  trouver(n=>n.props.draggable).props.onDragStart({dataTransfer:{setData:()=>{}}});
  lignes()[1].props.onDrop({preventDefault:()=>{}});
  assert.equal(d.modele.colonnes[0].nom,"id");
  cliquer("Relations (0)");cliquer("Ajouter une relation");
  saisir("Table parente","p");cliquer("Ajouter une colonne parente");saisir("Colonne parente 1","code");
  cocher("ON UPDATE","CASCADE");cocher("DEFERRABLE INITIALLY DEFERRED",true);
  assert.match(d.editeur.texte(),/FOREIGN KEY \("id"\) REFERENCES "p" \("code"\).*ON UPDATE CASCADE DEFERRABLE/);
  cliquer("Fermer");cliquer("SQL");
  saisir("Définition SQL","CREATE TABLE t(a UNIQUE ON CONFLICT IGNORE)");
  await cliquer("Vérifier");cliquer("Colonnes et contraintes");
  assert.ok(trouver(n=>n.tag==="fieldset").props.disabled);
  assert.match(texte(vue()),/ON CONFLICT inconnue/);
  assert.ok(bouton("Créer").props.disabled);
  cliquer("SQL");saisir("Définition SQL","CREATE TABLE café(id INTEGER,manuel TEXT)");
  await cliquer("Vérifier");cliquer("Colonnes et contraintes");
  assert.equal(champ("Colonne 2").props.value,"manuel");
  accords.push(false,true);
  await cliquer("Créer");assert.ok(!modification);
  await cliquer("Créer");assert.ok(modification);
  assert.equal(actualisations,1);assert.equal(d.table,"café");assert.match(titres.at(-1),/Modifier/);
  reconstruire=true;saisir("Type 1","TEXT");await cliquer("Vérifier");
  assert.match(texte(vue()),/Changement de type/);assert.match(texte(vue()),/PRAGMA foreign_keys=OFF/);
  assert.match(texte(vue()),/Attention aux vues/);
  accords.push(true);await cliquer("Appliquer");
  assert.match(texte(vue()),/D:\/copies\/base.sqlite/);assert.equal(actualisations,2);
  reconstruire=true;copiePossible=false;echec=true;saisir("Type 1","TEXT");await cliquer("Vérifier");
  accords.push(true,false,true,true);
  await cliquer("Appliquer");assert.equal(executer(),1);assert.match(questions.at(-1),/sans copie/);
  await cliquer("Appliquer");assert.equal(executer(),2);assert.equal(actualisations,2);
  assert.match(texte(vue()),/étape 5.*Contrainte refusée/);
  onglet.liberer(d);
  reconstruire=false;version=3023002;c.session.lectureSeule=true;
  await creer.executer(c);
  assert.ok(champ("STRICT").props.disabled);assert.ok(champ("Génération 1").props.disabled);
  assert.match(texte(vue()),/3.37.*3.31/);
  saisir("Nom de la table","x");saisir("Colonne 1","a");await cliquer("Vérifier");
  assert.ok(bouton("Créer").props.disabled);
  onglet.liberer(d);
}
verifier().catch(e=>{console.error(e);process.exitCode=1;});
'@
        [IO.File]::WriteAllText($fichier,$test,$utf8)
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
