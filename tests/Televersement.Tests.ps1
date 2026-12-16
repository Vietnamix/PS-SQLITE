BeforeAll { . "$PSScriptRoot\Contexte.ps1" }

Describe 'Téléversement en flux et stockage par session' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8788 $true $racine $fichiers
        $etat.RacineTeleversements=$TestDrive
        $etat.TailleMaxTeleversement=4
        $a=[PsSqlite.Session]::new($baseEssai,$true,$false)
        $b=[PsSqlite.Session]::new($baseEssai,$true,$false)
        $etat.Sessions[$a.Id]=$a
        $etat.Sessions[$b.Id]=$b
        $opts=@{Type='application/octet-stream';Parametres=@{id=$a.Id}}
        $dossier=Join-Path $TestDrive "ps-sqlite-$($a.Id)"
    }
    AfterEach { $a.Dispose(); $b.Dispose(); $etat.Arret.Dispose() }

    It 'préserve les octets et supprime le dossier à la fermeture de la session' {
        $rep=Invoke-PsSqliteSimulation $etat /api/televerser -Binaire ([byte[]](0,255,1,13)) @opts
        $rep.StatusCode | Should -Be 200
        $fichier=$rep.Texte | ConvertFrom-Json
        $fichier.taille | Should -Be 4
        $flux=$a.OuvrirTeleversement($fichier.id)
        try {
            $lu=[IO.MemoryStream]::new()
            try { $flux.CopyTo($lu); $lu.ToArray() -join ',' | Should -Be '0,255,1,13' }
            finally { $lu.Dispose() }
        } finally { $flux.Dispose() }
        { $b.OuvrirTeleversement($fichier.id) } | Should -Throw '*introuvable*'
        $encoreOuvert=$a.OuvrirTeleversement($fichier.id)
        try {
            $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$a.Id}
            $encoreOuvert.CanRead | Should -BeFalse
            Test-Path -LiteralPath $dossier | Should -BeFalse
        } finally { $encoreOuvert.Dispose() }
    }

    It 'borne la taille annoncée, la taille réelle et efface les fichiers incomplets' {
        $binaire=[byte[]](0,1,2,3,4)
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire $binaire @opts).StatusCode | Should -Be 413
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire $binaire -Taille -1 @opts).StatusCode | Should -Be 413
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire ([byte[]](1,2)) -Taille 4 @opts).StatusCode | Should -Be 400
        @(Get-ChildItem -LiteralPath $dossier).Count | Should -Be 0
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire ([byte[]](1,2)) -Taille -1 @opts).StatusCode | Should -Be 200
    }

    It 'protège la route et valide le type et la session' {
        $binaire=[byte[]](1,2)
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire $binaire -Anonyme @opts).StatusCode | Should -Be 401
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire $binaire -Origine 'https://ailleurs.invalid' @opts).StatusCode | Should -Be 403
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire $binaire -Type text/plain -Parametres $opts.Parametres).StatusCode | Should -Be 415
        (Invoke-PsSqliteSimulation $etat /api/televerser -Binaire $binaire -Type $opts.Type).StatusCode | Should -Be 404
        Test-Path -LiteralPath $dossier | Should -BeFalse
    }
}
