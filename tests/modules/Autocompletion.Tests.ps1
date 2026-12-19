BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Autocomplétion de l''éditeur SQL' {
    It 'propose tables, colonnes, alias, mots et fonctions selon le contexte' {
        $ressources=[ordered]@{}
        foreach ($route in '/vendor/preact.umd.js','/editeur-sql.js') { $ressources[$route]=$fichiers[$route].Texte }
        $json=Join-Path $TestDrive 'autocompletion.json'
        $fichier=Join-Path $TestDrive 'autocompletion.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
for (const [nom,source] of Object.entries(ressources)) vm.runInThisContext(source,{filename:nom});
const catalogue=[
  {nom:"clients",type:"table",colonnes:[{nom:"id",type:"INTEGER"},{nom:"nom",type:"TEXT"},{nom:"ville",type:"TEXT"}]},
  {nom:"commandes",type:"table",colonnes:[{nom:"id"},{nom:"client_id"},{nom:"montant",type:"REAL"},{nom:"order"}]},
  {nom:"Données été",type:"view",colonnes:[{nom:"année"}]}];
// Le curseur est à la place de la barre verticale.
const p=(texte,manuel=false)=>EditeurSQL.proposer(texte.replace("|",""),texte.indexOf("|"),catalogue,manuel);
const libelles=r=>r.elements.map(e=>e.libelle);

let r=p("SELECT * FROM cl|");
assert.deepEqual(libelles(r),["clients"]);
assert.equal(r.elements[0].genre,"table");
assert.equal(r.debut,14); assert.equal(r.prefixe,"cl");

r=p("SELECT * FROM clients c WHERE c.|");
assert.equal(r.qualifie,true);
assert.deepEqual(libelles(r),["id","nom","ville"]);
assert.equal(r.elements[1].detail,"TEXT · clients");

r=p("SELECT c.nom FROM clients c JOIN commandes AS m ON m.cl|");
assert.deepEqual(libelles(r),["client_id"]);

// Colonnes des tables citées après le curseur, avant les mots-clés.
r=p("SELECT no| FROM clients");
assert.equal(r.elements[0].libelle,"nom");
assert.equal(r.elements[0].genre,"colonne");
assert.ok(r.elements.some(e=>e.genre==="mot" && e.libelle==="NOT"));

assert.equal(p("SELECT 'cl|"),null);
assert.equal(p("SELECT 1 -- FROM cl|"),null);
assert.equal(p('SELECT "cl|'),null);

// Comparaison sans accents, nom cité à l'insertion.
r=p("SELECT * FROM don|");
assert.deepEqual(libelles(r),["Données été"]);
assert.equal(r.elements[0].genre,"vue");
assert.equal(r.elements[0].insertion,'"Données été"');

// Chaque instruction a ses propres tables.
r=p("SELECT * FROM commandes; SELECT mo| FROM clients");
assert.ok(!libelles(r).includes("montant"));

r=p("SELECT * FROM clients, com|");
assert.deepEqual(libelles(r),["commandes"]);

r=p("SELECT cou|");
const compte=r.elements.find(e=>e.libelle==="COUNT");
assert.equal(compte.genre,"fonction");
assert.equal(compte.insertion,"COUNT(");

// Mot réservé cité ; alias proposé avec ses colonnes.
r=p("SELECT m.or| FROM commandes m");
assert.equal(r.elements[0].insertion,'"order"');
r=p("SELECT | FROM commandes m",true);
assert.ok(libelles(r).includes("montant"));
assert.ok(r.elements.some(e=>e.genre==="alias" && e.libelle==="m"));

// Qualifiant inconnu : aucune proposition plutôt qu'une liste trompeuse.
assert.equal(p("SELECT x.| FROM clients"),null);
assert.deepEqual(libelles(p("SELECT * FROM main.co|")),["commandes"]);
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
