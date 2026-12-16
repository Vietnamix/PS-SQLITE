BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Module À propos découvert par le fichier unique' {
    It 'exige le cookie, expose la route et charge les textes avant le module' {
        $etat=New-PsSqliteEtat 8788 $false $racine $fichiers
        try {
            (Invoke-PsSqliteSimulation $etat /api/modules/a-propos -Anonyme).StatusCode | Should -Be 401
            $info=Invoke-PsSqliteJson $etat /api/modules/a-propos
            $info.produit | Should -Be 'PS-SQLITE'
            $info.sqlite | Should -Be (($etat.Capacites | ConvertFrom-Json).sqlite)
            $fichiers['/'].Texte | Should -Match '(?s)/textes/a-propos\.js.*?/modules/a-propos\.js'
            $fichiers['/modules/a-propos.js'].Texte | Should -Match 'PSModules\.enregistrer'
        } finally { $etat.Arret.Dispose() }
    }

    It 'assemble un mode à valeur et des paramètres partagés avec des valeurs par défaut distinctes' {
        $projet=Join-Path $TestDrive 'projet'
        $null=[IO.Directory]::CreateDirectory($projet)
        Copy-Item -LiteralPath "$racine\src","$racine\build" -Destination $projet -Recurse
        $cli=Join-Path $projet 'src\serveur\cli'
        [IO.File]::WriteAllText("$cli\premier.ps1",'param([string]$Premier,[string]$Separateur=";") "$Premier$Separateur"')
        [IO.File]::WriteAllText("$cli\second.ps1",'param([string]$Second,[string]$Separateur=",",[int]$Numero=3) "$Second$Separateur$Numero"')
        $livre=Join-Path $TestDrive 'module.ps1'
        & "$projet\build\Assembler.ps1" -Sortie $livre
        (& $livre -Premier fichier) | Should -BeExactly 'fichier;'
        (& $livre -Second fichier) | Should -BeExactly 'fichier,3'
        (& $livre -Second fichier -Separateur '|' -Numero 4) | Should -BeExactly 'fichier|4'
        { & $livre -Premier fichier -Numero 4 } | Should -Throw '*mode compatible*'
        { & $livre -Premier un -Second deux } | Should -Throw '*un seul mode*'
    }

    It 'exécute le mode CLI assemblé et le mode de développement' {
        $info = & $dist -APropos -FormatAPropos Json | ConvertFrom-Json
        $info.produit | Should -Be 'PS-SQLITE'
        $dev = & "$racine\build\Assembler.ps1" -Developpement
        (& $dev -APropos) | Should -Match '^PS-SQLITE \| SQLite '
        { & $dist -FormatAPropos Json } | Should -Throw '*mode compatible*'
    }
}
