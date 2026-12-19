BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Repérage des instructions destructrices avant exécution' {
    It 'découpe comme sqlite3_complete et repère DELETE ou UPDATE sans WHERE, DROP, DROP COLUMN et VACUUM' {
        $ressources=[ordered]@{}
        foreach ($route in '/vendor/preact.umd.js','/editeur-sql.js') { $ressources[$route]=$fichiers[$route].Texte }
        $json=Join-Path $TestDrive 'destructives.json'
        $fichier=Join-Path $TestDrive 'destructives.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
for (const [nom,source] of Object.entries(ressources)) vm.runInThisContext(source,{filename:nom});
const motifs=(texte,options)=>EditeurSQL.destructives(texte,options).liste.map(x=>x.motif);

// Une instruction seule.
assert.deepEqual(motifs("DELETE FROM t"),["delete"]);
assert.deepEqual(motifs("delete from t where id=1"),[]);
assert.deepEqual(motifs("DELETE FROM t -- WHERE id=1"),["delete"]);
assert.deepEqual(motifs("DELETE FROM t /* WHERE */ RETURNING *"),["delete"]);
assert.deepEqual(motifs("UPDATE t SET a=(SELECT b FROM u WHERE u.id=t.id)"),["update"]);
assert.deepEqual(motifs("UPDATE OR IGNORE t SET \"where\"='WHERE'"),["update"]);
assert.deepEqual(motifs("UPDATE t SET a=1 FROM u WHERE u.id=t.id"),[]);
assert.deepEqual(motifs("WITH x AS (SELECT 1 WHERE 1) DELETE FROM t"),["delete"]);
assert.deepEqual(motifs("WITH x AS MATERIALIZED (SELECT 1) DELETE FROM t WHERE 1"),[]);
assert.deepEqual(motifs("INSERT INTO t VALUES(1) ON CONFLICT DO UPDATE SET a=1"),[]);
assert.deepEqual(motifs("DROP TABLE IF EXISTS t"),["drop"]);
assert.deepEqual(motifs("drop view v; drop index i; drop trigger g"),["drop","drop","drop"]);
assert.deepEqual(motifs("ALTER TABLE t DROP COLUMN c"),["colonne"]);
assert.deepEqual(motifs("ALTER TABLE t RENAME TO u; ALTER TABLE u ADD COLUMN d"),[]);
assert.deepEqual(motifs("VACUUM"),["vacuum"]);
assert.deepEqual(motifs("EXPLAIN DELETE FROM t; EXPLAIN QUERY PLAN UPDATE t SET a=1"),[]);
assert.deepEqual(motifs("SELECT 'DELETE FROM t'; -- DROP TABLE t\nSELECT 1"),[]);

// Corps de déclencheur : ses points-virgules ne terminent pas l'instruction.
const declencheur="CREATE TEMP TRIGGER g AFTER INSERT ON t BEGIN DELETE FROM u; UPDATE v SET a=1; END;\nDROP VIEW w;";
assert.equal(EditeurSQL.instructions(declencheur).length,2);
const r=EditeurSQL.destructives(declencheur);
assert.deepEqual(r.liste.map(x=>[x.motif,x.ligne,x.extrait]),[["drop",2,"DROP VIEW w;"]]);

// Lot : lignes, extraits, validation dans le lot.
const lot="SELECT 1;\nDELETE FROM clients;\n\nUPDATE t SET a=1;\nCOMMIT;";
const b=EditeurSQL.destructives(lot);
assert.equal(b.instructions,4);
assert.deepEqual(b.liste.map(x=>x.ligne),[2,4]);
assert.equal(b.liste[0].extrait,"DELETE FROM clients;");
assert.equal(b.liste[0].debut,lot.indexOf("DELETE"));
assert.equal(b.validation,true);
assert.equal(EditeurSQL.destructives("BEGIN; DELETE FROM t").validation,false);

// Instruction sous le curseur, choisie comme le serveur ; sélection décalée dans le texte.
const p=lot.indexOf("clients");
assert.deepEqual(motifs(lot,{debut:p,courante:true}),["delete"]);
assert.deepEqual(motifs(lot,{debut:3,courante:true}),[]);
assert.deepEqual(motifs(lot,{debut:lot.indexOf(";\n\n")+1,courante:true}),["delete"]);
assert.deepEqual(motifs(lot,{debut:lot.indexOf(";\n\n")+2,courante:true}),["update"]);
assert.deepEqual(motifs("SELECT 1;\nDELETE FROM t",{debut:23,courante:true}),["delete"]);
const s=EditeurSQL.destructives(lot,{debut:lot.indexOf("UPDATE"),fin:lot.indexOf("COMMIT")});
assert.deepEqual(s.liste.map(x=>[x.motif,x.ligne,x.debut]),[["update",4,lot.indexOf("UPDATE")]]);
assert.equal(s.instructions,1);
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
