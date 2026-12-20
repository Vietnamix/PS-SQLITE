BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $ressources=[ordered]@{}
    # Ordre de la page : modules par ordre alphabétique, chacun après ses textes, puis le socle.
    foreach ($route in '/icones.js','/vendor/preact.umd.js','/vendor/htm.umd.js','/textes.js','/editeur-sql.js','/grille.js',
        '/registre.js','/textes/brouillons.js','/modules/brouillons.js','/textes/requete.js','/modules/requete.js','/application.js') {
        $ressources[$route]=$fichiers[$route].Texte
    }
    $entree=Join-Path $TestDrive 'brouillons-front.json'
    [IO.File]::WriteAllText($entree,(ConvertTo-Json -InputObject $ressources -Compress),[Text.UTF8Encoding]::new($false))
    $essai="$PSScriptRoot\brouillons-front.cjs"
}

Describe 'Brouillons des fenêtres SQL dans la page, avec Preact et DOM simulé' {
    It 'écrit deux secondes après la dernière frappe, supprime, met en file, signale la présence et part en keepalive' {
        & node.exe $essai $entree ecriture
        $LASTEXITCODE | Should -Be 0
    }
    It 'propose les brouillons récupérés, restaure après la nouvelle écriture, copie, ignore et signale l''échec d''ouverture' {
        & node.exe $essai $entree recuperation
        $LASTEXITCODE | Should -Be 0
    }
    It 'n''envoie rien quand le serveur a coupé les brouillons' {
        & node.exe $essai $entree inactif
        $LASTEXITCODE | Should -Be 0
    }
    It 'signale une liste illisible dans l''alerte commune sans bloquer le chargement ni les écritures' {
        & node.exe $essai $entree lecture
        $LASTEXITCODE | Should -Be 0
    }
    It 'oublie le brouillon quand le socle libère l''onglet sans passer par avantFermeture' {
        & node.exe $essai $entree liberation
        $LASTEXITCODE | Should -Be 0
    }
}
