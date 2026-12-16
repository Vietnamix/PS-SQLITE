BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $module = Join-Path $TestDrive 'jointures.cjs'
    $programme = Join-Path $TestDrive 'propositions.cjs'
    [IO.File]::WriteAllText($module, $fichiers['/modules/jointures.js'].Texte)
    [IO.File]::WriteAllText($programme, @'
const fs = require("node:fs");
global.PSModules = {textes: () => ({})};
const j2 = require("./jointures.cjs");
const {schemaJson, tables, generer} = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const schema = JSON.parse(schemaJson);
const modele = (tables ?? schema.map(o => o.nom)).reduce(
  (m, nom) => j2.ajouterTable(m, nom, schema), j2.nouveauModele());
const alias = id => modele.tables.find(t => t.id === id).alias;
const propositions = modele.liens.map(lien => {
  const paires = lien.paires.map(p => `${alias(lien.gauche)}.${p.gauche}=${alias(lien.droite)}.${p.droite}`);
  return `${lien.source}|${lien.type}|${lien.proposee}|${paires.join("&")}`;
});
let sql;
if (generer) {
  Object.assign(modele.liens[0], {type: "LEFT", proposee: false});
  sql = j2.generer(modele, schema, {}).sql;
}
fs.writeFileSync(process.argv[3], JSON.stringify({propositions, sql}));
'@)

    function Get-PropositionsJ2([string]$SchemaJson, [string[]]$Tables, [switch]$Generer) {
        $entree = Join-Path $TestDrive 'schema-j2.json'
        $sortie = Join-Path $TestDrive 'propositions-j2.json'
        $donnees = @{schemaJson=$SchemaJson; tables=$Tables; generer=[bool]$Generer} | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($entree, $donnees)
        $arguments = '"{0}" "{1}" "{2}"' -f $programme,$entree,$sortie
        $node = Start-Process -FilePath 'node.exe' -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        if ($node.ExitCode -ne 0) { throw 'Échec du calcul des propositions J2.' }
        ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($sortie))
    }

    function Assert-PropositionsJ2($Resultat, [string[]]$Attendu) {
        $Resultat.propositions.Count | Should -Be $Attendu.Count
        ($Resultat.propositions | Sort-Object) -join "`n" | Should -BeExactly (($Attendu | Sort-Object) -join "`n")
    }
}

Describe 'Propositions du concepteur sur les catalogues SQLite' {
    It 'propose exactement les cinq liens intertables déclarés dans la base des ventes' {
        $ventes = [PsSqlite.Session]::new($baseEssai,$true,$false)
        try { $schemaJson = $ventes.Schema() } finally { $ventes.Dispose() }
        $schema = $schemaJson | ConvertFrom-Json
        @($schema.cles | Where-Object { $_ }).Count | Should -Be 6
        Assert-PropositionsJ2 (Get-PropositionsJ2 $schemaJson) @(
            'cle|INNER|true|categories.id=produits.categorie_id'
            'cle|INNER|true|clients.id=commandes.client_id'
            'cle|INNER|true|commandes.id=lignes_commande.commande_id'
            'cle|INNER|true|fournisseurs.id=produits.fournisseur_id'
            'cle|INNER|true|lignes_commande.produit_id=produits.id'
        )
    }

    It 'propose la clé autoréférente dans les deux orientations entre alias' {
        $ventes = [PsSqlite.Session]::new($baseEssai,$true,$false)
        try { $schemaJson = $ventes.Schema() } finally { $ventes.Dispose() }
        Assert-PropositionsJ2 (Get-PropositionsJ2 $schemaJson -Tables 'categories','categories') @(
            'cle|INNER|true|categories.id=categories_2.parent_id'
            'cle|INNER|true|categories.parent_id=categories_2.id'
        )
    }

    It 'ne propose que la clé implicite composite de la base générée et la traduit en SQL' {
        $chemin = Join-Path $TestDrive 'propositions.sqlite'
        & "$racine\essais\jointures\Creer-BaseEssaiJointures.ps1" -Chemin $chemin
        $session = [PsSqlite.Session]::new($chemin,$true,$false)
        try {
            $schemaJson = $session.Schema()
            $schema = $schemaJson | ConvertFrom-Json
            @($schema.cles | Where-Object { $_ }).Count | Should -Be 2
            Assert-PropositionsJ2 (Get-PropositionsJ2 $schemaJson) @(
                'cle|INNER|true|enfants.secteur=parents.zone&enfants.identifiant=parents.code'
            )
            $resultat = Get-PropositionsJ2 $schemaJson -Tables 'parents','enfants' -Generer
            Assert-PropositionsJ2 $resultat @(
                'cle|INNER|true|parents.zone=enfants.secteur&parents.code=enfants.identifiant'
            )
            $resultat.sql | Should -Match 'LEFT JOIN'
            $resultat.sql | Should -Match '"parents"\."zone" = "enfants"\."secteur" AND "parents"\."code" = "enfants"\."identifiant"'
            ($session.ApercuJointures($resultat.sql,$null,1000) | ConvertFrom-Json).jeux[0].nombre | Should -Be 0
        } finally { $session.Dispose() }
    }

    It 'trouve uniquement les deux liens attendus entre les tables CSV créées par J1' {
        $chemin = Join-Path $TestDrive 'import-j1.sqlite'
        $session = [PsSqlite.Session]::new($chemin,$false,$true)
        try {
            foreach ($table in 'clients','commandes','lignes') {
                $csv = Join-Path $racine "essais\jointures\csv\$table.csv"
                $import = $session.DemarrerImportCsv($csv,$null,@{table=$table;mode='Creer'},$TestDrive)
                $chrono = [Diagnostics.Stopwatch]::StartNew()
                do {
                    $bilan = $import.Bilan()
                    if ($bilan.etat -in 'termine','echec','annule') { break }
                    Start-Sleep -Milliseconds 15
                } while ($chrono.Elapsed.TotalSeconds -lt 30)
                $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
                $bilan.inserees | Should -Be 2
            }
            $schemaJson = $session.Schema()
            $schema = $schemaJson | ConvertFrom-Json
            @($schema.cles | Where-Object { $_ }).Count | Should -Be 0
            @($schema.colonnes | Where-Object { $_.primaire }).Count | Should -Be 0
            Assert-PropositionsJ2 (Get-PropositionsJ2 $schemaJson) @(
                'noms|INNER|true|clients.id=commandes.client_id'
                'noms|INNER|true|commandes.id=lignes.commande_id'
            )
            Assert-PropositionsJ2 (Get-PropositionsJ2 $schemaJson -Tables 'clients','clients') @(
                'noms|INNER|true|clients.id=clients_2.id'
                'noms|INNER|true|clients.nom=clients_2.nom'
                'noms|INNER|true|clients.date=clients_2.date'
                'noms|INNER|true|clients.statut=clients_2.statut'
            )
        } finally { $session.Dispose() }
    }

    It 'conserve le rapprochement de deux colonnes référence dans une base sans clé étrangère' {
        $chemin = Join-Path $TestDrive 'references.sqlite'
        $session = [PsSqlite.Session]::new($chemin,$false,$true)
        try {
            $null = $session.Executer('CREATE TABLE articles (reference TEXT); CREATE TABLE stocks (reference TEXT);',$null,$null,1000)
            Assert-PropositionsJ2 (Get-PropositionsJ2 ($session.Schema())) @('noms|INNER|true|articles.reference=stocks.reference')
        } finally { $session.Dispose() }
    }
}
