BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Outils de l''éditeur SQL : rechercher, remplacer, commenter, retraits' {
    It 'cherche, remplace et transforme les lignes comme prévu' {
        $ressources=[ordered]@{}
        foreach ($route in '/vendor/preact.umd.js','/editeur-sql.js') { $ressources[$route]=$fichiers[$route].Texte }
        $json=Join-Path $TestDrive 'outils.json'
        $fichier=Join-Path $TestDrive 'outils.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
for (const [nom,source] of Object.entries(ressources)) vm.runInThisContext(source,{filename:nom});
const o=EditeurSQL.outils;
const n=(t,m,opt)=>o.occurrences(t,m,opt).liste.length;

// Recherche : casse, mot entier (accents compris), expression régulière.
assert.equal(n("SELECT a FROM t; select b","select"),2);
assert.equal(n("SELECT a FROM t; select b","select",{casse:true}),1);
assert.equal(n("SELECTION select","select",{mot:true}),1);
assert.equal(n("été étés","été",{mot:true}),1);
assert.equal(n("a.b axb","a.b"),1);
assert.equal(n("a1 b22","\\d+",{regex:true}),2);
assert.match(o.occurrences("x","(",{regex:true}).erreur,/./);
assert.deepEqual(o.occurrences("abc abc","bc").liste,[{debut:1,fin:3},{debut:5,fin:7}]);
assert.equal(n("x",""),0);

// Remplacement : littéral sans interprétation de $, groupes en expression régulière.
assert.deepEqual(o.remplacerTout("a.b a.b","a.b","$1"),{texte:"$1 $1",nombre:2});
assert.deepEqual(o.remplacerTout("x@y, u@v","(\\w+)@(\\w+)","$2.$1",{regex:true}),{texte:"y.x, v.u",nombre:2});
assert.deepEqual(o.remplacerTout("Nom nom NOM","nom","n",{casse:true}),{texte:"Nom n NOM",nombre:1});
assert.equal(o.remplacement("x@y","(\\w+)@(\\w+)","$2",{regex:true}),"y");

// Commentaires au retrait commun, réversibles ; une sélection finie en début de ligne s'arrête avant.
const texte="SELECT 1\n  FROM t\n\nWHERE x";
let r=o.commenter(texte,0,texte.length);
assert.equal(r.texte,"-- SELECT 1\n--   FROM t\n\n-- WHERE x");
assert.equal(o.commentees(r.texte,0,r.texte.length),true);
assert.equal(o.commenter(r.texte,0,r.texte.length,true).texte,texte);
r=o.commenter("  a\n  b\nc",0,"  a\n".length);
assert.equal(r.texte,"  -- a\n  b\nc");
assert.equal(o.commentees("-- a\nb",0,6),false);
assert.equal(o.commenter("a\n  b",3,3).texte,"a\n  -- b");

// Retraits par tabulation, retrait inverse d'une tabulation ou de quatre espaces au plus.
assert.equal(o.indenter("A\nB\n\nC",0,7).texte,"\tA\n\tB\n\n\tC");
assert.equal(o.indenter("    A\n\tB\n  C",0,12,true).texte,"A\nB\nC");
assert.deepEqual(o.plageLignes("ab\ncd\nef",4,4),{a:3,z:5});
assert.equal(o.positionLigne("a\nbb\nc",3),5);
assert.equal(o.positionLigne("a\nbb\nc",9),5);
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
