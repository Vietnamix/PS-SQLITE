BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Copie de la grille de résultats' {
    It 'met une plage en texte tabulé, avec ou sans en-têtes' {
        $ressources=[ordered]@{}
        foreach ($route in '/vendor/preact.umd.js','/textes.js','/grille.js') { $ressources[$route]=$fichiers[$route].Texte }
        $json=Join-Path $TestDrive 'grille.json'
        $fichier=Join-Path $TestDrive 'grille.cjs'
        [IO.File]::WriteAllText($json,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
        $test=@'
"use strict";
const vm=require("node:vm"), assert=require("node:assert/strict");
const ressources=JSON.parse(require("node:fs").readFileSync(process.argv[2],"utf8"));
global.window=global;
for (const [nom,source] of Object.entries(ressources)) vm.runInThisContext(source,{filename:nom});
const colonnes=["id","nom","note","donnée"];
const lignes=[
  [1,"Ana",null,{base64:"AAH/"}],
  [2,"Bé\tto",12.5,"a\"b"],
  [3,"\"cité\"",-0,"ligne 1\nligne 2"],
  ["9007199254740993","",0,"NULL"]
];
const tout={l1:0,l2:3,c1:0,c2:3};
assert.equal(texteGrille(colonnes,lignes,{l1:0,l2:0,c1:0,c2:0}),"1");
assert.equal(texteGrille(colonnes,lignes,{l1:0,l2:0,c1:0,c2:3}),"1\tAna\tNULL\t0x0001FF");
assert.equal(texteGrille(colonnes,lignes,{l1:1,l2:2,c1:1,c2:3},true),
  "nom\tnote\tdonnée\r\n\"Bé\tto\"\t12.5\ta\"b\r\n\"\"\"cité\"\"\"\t0\t\"ligne 1\nligne 2\"");
assert.equal(texteGrille(colonnes,lignes,{l1:3,l2:3,c1:0,c2:3}),"9007199254740993\t\t0\tNULL");
assert.equal(texteGrille(colonnes,lignes,tout,true).split("\r\n").length,5);
assert.equal(texteGrille(["a\tb"],[[1]],{l1:0,l2:0,c1:0,c2:0},true),"\"a\tb\"\r\n1");
'@
        [IO.File]::WriteAllText($fichier,$test,[Text.UTF8Encoding]::new($false))
        & node.exe $fichier $json
        $LASTEXITCODE | Should -Be 0
    }
}
