BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
}
Describe 'Chemins des copies de sécurité de reconstruction' {
    BeforeEach {
        $ancienDossier = $env:PSSQLITE_COPIES
        $nomBase = 'Données ' + ('b' * 40) + '.sqlite'
        $cheminBase = Join-Path $TestDrive $nomBase
        $table = 'été : * ? < > | " ' + ('t' * 40)
        $identifiant = '"' + $table.Replace('"','""') + '"'
        $connexion = [PsSqlite.Connexion]::new($cheminBase,$false,$true)
        $null = $connexion.Lire("CREATE TABLE $identifiant(a); INSERT INTO $identifiant VALUES(42)")
        $demande = [PsSqlite.ReconstructionTable]::new()
        $demande.Table = $table
        $demande.Corps = '(a TEXT)'
        $demande.Confirme = $true
        $demande.Ajouter('a','a')
    }
    AfterEach {
        if ($connexion) { $connexion.Dispose() }
        $env:PSSQLITE_COPIES = $ancienDossier
        if ([IO.File]::Exists($cheminBase)) { [IO.File]::Delete($cheminBase) }
    }
    It 'publie une copie ouvrable malgré les noms longs et les caractères interdits' {
        $env:PSSQLITE_COPIES = (Join-Path $TestDrive 'copie').PadRight(175,'p')
        ($env:PSSQLITE_COPIES.Length + 1 + 159) | Should -BeGreaterThan 259
        $bilan = $connexion.Reconstruire($demande,$true) | ConvertFrom-Json
        $bilan.ok | Should -BeTrue -Because $bilan.erreur
        $bilan.copie.Length | Should -BeLessOrEqual 259
        [IO.Path]::GetDirectoryName($bilan.copie) | Should -BeExactly $env:PSSQLITE_COPIES
        [IO.Path]::GetFileName($bilan.copie).IndexOfAny([IO.Path]::GetInvalidFileNameChars()) | Should -Be (-1)
        $copie = [PsSqlite.Connexion]::new($bilan.copie,$true,$false)
        try {
            $copie.Lire("SELECT typeof(a), a FROM $identifiant")[0] | Should -Be @('integer',42)
            $connexion.Lire("SELECT typeof(a), a FROM $identifiant")[0] | Should -Be @('text','42')
        } finally { $copie.Dispose() }
        @(Get-ChildItem -LiteralPath $env:PSSQLITE_COPIES -Force).Count | Should -Be 1
    }
    It 'signale le dossier trop long dès le plan sans écrire de copie' {
        $env:PSSQLITE_COPIES = (Join-Path $TestDrive 'destination').PadRight(200,'p')
        $plan = $connexion.Reconstruire($demande,$false) | ConvertFrom-Json
        $plan.copie.possible | Should -BeFalse
        $plan.copie.motif | Should -Match 'chemin du dossier.*trop long'
        $bilan = $connexion.Reconstruire($demande,$true) | ConvertFrom-Json
        $bilan.ok | Should -BeFalse
        $bilan.erreur | Should -Match 'chemin du dossier.*trop long.*sansCopie'
        Test-Path -LiteralPath $env:PSSQLITE_COPIES | Should -BeFalse
        $connexion.Lire("SELECT typeof(a) FROM $identifiant")[0][0] | Should -Be 'integer'
        $demande.SansCopie = $true
        ($connexion.Reconstruire($demande,$true) | ConvertFrom-Json).ok | Should -BeTrue
    }
    It 'applique la même rétention aux anciens et aux nouveaux noms de la base' {
        $env:PSSQLITE_COPIES = (Join-Path $TestDrive 'copies').PadRight(132,'p')
        $null = [IO.Directory]::CreateDirectory($env:PSSQLITE_COPIES)
        $premiere = $connexion.Reconstruire($demande,$true) | ConvertFrom-Json
        $premiere.ok | Should -BeTrue -Because $premiere.erreur
        $maintenant = [DateTime]::UtcNow
        [IO.File]::SetLastWriteTimeUtc($premiere.copie,$maintenant.AddDays(-20))
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $empreinte = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($cheminBase.ToUpperInvariant())),0,10).Replace('-','')
            $autreChemin = Join-Path (Join-Path $TestDrive 'autre') $nomBase
            $autreEmpreinte = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($autreChemin.ToUpperInvariant())),0,10).Replace('-','')
        } finally { $sha.Dispose() }
        $ancienFragment = 'Données_' + ('b' * 24)
        $dateNom = '20260101-120000-0000000'
        $suffixe = "$dateNom-échantillon-$([guid]::NewGuid().ToString('N')).sqlite"
        $fichierAutreBase = [IO.Path]::Combine($env:PSSQLITE_COPIES,"pssqlite-$ancienFragment-$autreEmpreinte-$suffixe")
        $fichierAutreBase.Length | Should -BeGreaterThan 259
        # Simuler des fichiers publiés sous PowerShell 7 avant la limitation de longueur.
        $dossierEtendu = '\\?\' + $env:PSSQLITE_COPIES
        $fichierAutreBase = '\\?\' + $fichierAutreBase
        $archives = @(foreach ($jour in @(1..9) + 31) {
            $nom = "pssqlite-$ancienFragment-$empreinte-$dateNom-échantillon-$([guid]::NewGuid().ToString('N')).sqlite"
            [IO.Path]::Combine($dossierEtendu,$nom)
        })
        try {
            [IO.File]::Copy($premiere.copie,$fichierAutreBase)
            [IO.File]::SetLastWriteTimeUtc($fichierAutreBase,$maintenant.AddDays(-40))
            $jours = @(1..9) + 31
            for ($i = 0; $i -lt $archives.Count; $i++) {
                [IO.File]::Copy($premiere.copie,$archives[$i])
                [IO.File]::SetLastWriteTimeUtc($archives[$i],$maintenant.AddDays(-$jours[$i]))
            }
            $deuxieme = $connexion.Reconstruire($demande,$true) | ConvertFrom-Json
            $deuxieme.ok | Should -BeTrue -Because $deuxieme.erreur
            [IO.File]::Exists($archives[-1]) | Should -BeFalse
            Test-Path -LiteralPath $premiere.copie | Should -BeFalse
            [IO.File]::Exists($fichierAutreBase) | Should -BeTrue
            [IO.Directory]::GetFiles($dossierEtendu,'pssqlite-*.sqlite').Count | Should -Be 11
            foreach ($archive in $archives[0..8]) { [IO.File]::Exists($archive) | Should -BeTrue }
        } finally {
            foreach ($archive in $archives + $fichierAutreBase) { [IO.File]::Delete($archive) }
        }
    }
}
