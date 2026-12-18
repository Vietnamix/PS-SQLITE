BeforeAll {
    . "$PSScriptRoot\Contexte.ps1"
    $texteProduit=[IO.File]::ReadAllText("$racine\src\interop\Produit.cs")
    $version=[regex]::Match($texteProduit,'const string Version = "([^"]+)"').Groups[1].Value
    $date=[regex]::Match($texteProduit,'const string Date = "([^"]+)"').Groups[1].Value
    $texteDist=[IO.File]::ReadAllText($dist)
}

Describe 'En-tête, aide Get-Help et version unique du script assemblé' {
    It 'reprend la version de Produit.cs dans l''en-tête et l''historique' {
        $version | Should -Match '^\d+\.\d+\.\d+$'
        $date | Should -Match '^\d{4}-\d{2}-\d{2}$'
        ($texteDist -split '\r?\n')[0] | Should -BeExactly '#requires -Version 5.1'
        $v=[regex]::Escape($version)
        $texteDist | Should -Match "(?m)^#  Version     : $v\r?$"
        $texteDist | Should -Match "(?m)^#  Date        : $([regex]::Escape($date))\r?$"
        $texteDist | Should -Match '(?m)^#  Auteur      : Eric Guiffault \(eric@guiffault\.com\)\r?$'
        $texteDist | Should -Match '(?m)^#  Société     : CL SASU\r?$'
        $texteDist | Should -Match "(?m)^#  NOUVEAUTÉS v$v :\r?$"
        $texteDist | Should -Match "(?m)^#    v$v  "
        $texteDist | Should -Match '(?m)^#\s+embarqués : Preact [0-9.]+ \(MIT\), htm [0-9.]+ \(Apache-2\.0\)\r?$'
    }

    It 'décrit chaque paramètre du script dans Get-Help' {
        $aide=Get-Help $dist -Full
        $aide.Synopsis | Should -Match 'SQLite'
        $noms=@((Get-Command $dist).Parameters.Keys)
        $noms.Count | Should -BeGreaterThan 30
        foreach ($nom in $noms) {
            $p=@($aide.parameters.parameter | Where-Object { $_.name -eq $nom })
            $p.Count | Should -Be 1 -Because $nom
            $texte=(($p[0].description | ForEach-Object { $_.Text }) -join '').Trim()
            $texte | Should -Not -BeNullOrEmpty -Because $nom
            $texte | Should -Not -BeLike '*sans description*' -Because $nom
        }
        @($aide.examples.example).Count | Should -BeGreaterOrEqual 3
    }

    It 'expose la même version en ligne de commande, dans les capacités et dans À propos' {
        $info=& $dist -APropos -FormatAPropos Json | ConvertFrom-Json
        $info.version | Should -BeExactly $version
        $info.date | Should -BeExactly $date
        $info.auteur | Should -BeExactly 'Eric Guiffault'
        $info.courriel | Should -BeExactly 'eric@guiffault.com'
        $info.societe | Should -BeExactly 'CL SASU'
        ($info.composants | Where-Object { $_.nom -eq 'Preact' }).licence | Should -BeExactly 'MIT'
        ($info.composants | Where-Object { $_.nom -eq 'htm' }).licence | Should -BeExactly 'Apache-2.0'
        $info.dll | Should -Match '\\winsqlite3\.dll$'
        $ligne=@(& $dist -APropos)
        $ligne.Count | Should -Be 1
        $ligne[0] | Should -BeLike "PS-SQLITE | SQLite $($info.sqlite) | v$version du $date | Eric Guiffault, CL SASU*"
        $etat=New-PsSqliteEtat 8788 $false $racine $fichiers
        try {
            ($etat.Capacites | ConvertFrom-Json).produitVersion | Should -BeExactly $version
            (Invoke-PsSqliteJson $etat /api/modules/a-propos).version | Should -BeExactly $version
        } finally { $etat.Arret.Dispose() }
    }

    It 'reprend l''aide d''un module CLI et signale un paramètre sans description' {
        $projet=Join-Path $TestDrive 'projet'
        $null=[IO.Directory]::CreateDirectory($projet)
        Copy-Item -LiteralPath "$racine\src","$racine\build" -Destination $projet -Recurse
        $module="<#`n.PARAMETER EssaiDecrit`nMode d'essai décrit par son module.`n#>`nparam([switch]`$EssaiDecrit,[switch]`$EssaiMuet) 'essai'"
        [IO.File]::WriteAllText("$projet\src\serveur\cli\essai.ps1",$module,[Text.UTF8Encoding]::new($true))
        $sortie=Join-Path $TestDrive 'essai.ps1'
        $alertes=& "$projet\build\Assembler.ps1" -Sortie $sortie 3>&1 | Where-Object { $_ -is [Management.Automation.WarningRecord] }
        @($alertes | Where-Object { $_.Message -like '*-EssaiMuet sans description*' }).Count | Should -Be 1
        @($alertes | Where-Object { $_.Message -like '*-EssaiDecrit*' }).Count | Should -Be 0
        $aide=Get-Help $sortie -Full
        (($aide.parameters.parameter | Where-Object { $_.name -eq 'EssaiDecrit' }).description.Text -join '') | Should -BeExactly "Mode d'essai décrit par son module."
        (($aide.parameters.parameter | Where-Object { $_.name -eq 'EssaiMuet' }).description.Text -join '') | Should -BeLike '*sans description*'
    }
}
