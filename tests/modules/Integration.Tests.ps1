BeforeAll { . "$PSScriptRoot\..\Contexte.ps1" }

Describe 'Parcours CSV et actualisation du schéma par J1 et J2' {
    It "choisit et annule dans le navigateur, actualise le bon explorateur et conserve l’onglet" {
        $ressources=[ordered]@{}
        foreach ($route in '/textes.js','/registre.js','/editeur-sql.js','/textes/import-csv.js','/textes/jointures.js',
            '/modules/import-csv.js','/modules/jointures.js','/application.js') {
            $ressources[$route]=$fichiers[$route].Texte
        }
        $entree=Join-Path $TestDrive 'interface.json'
        [IO.File]::WriteAllText($entree, (ConvertTo-Json -InputObject $ressources -Compress), [Text.UTF8Encoding]::new($false))
        $arguments='"{0}" "{1}"' -f "$PSScriptRoot\integration-front.cjs", $entree
        $node=Start-Process -FilePath 'node.exe' -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        $node.ExitCode | Should -Be 0
    }
}
