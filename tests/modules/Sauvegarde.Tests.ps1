BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    if (!('EspionFlux' -as [type])) {
        Add-Type -TypeDefinition @'
public class EspionFlux : System.IO.MemoryStream {
    public System.Action AuPremier;
    public override void Write(byte[] tampon, int debut, int nombre) {
        base.Write(tampon, debut, nombre);
        var action = AuPremier;
        AuPremier = null;
        if (action != null) action();
    }
}
'@
    }
    function New-Travail { -join (1..32 | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) }) }
    function Invoke-Sauvegarde([hashtable]$Corps) {
        Invoke-PsSqliteSimulation $etat /api/modules/sauvegarde/lancer (ConvertTo-Json -InputObject $Corps -Compress)
    }
    function Read-Paquets([string]$Texte) {
        @($Texte -split "`n" | Where-Object { $_ } | ForEach-Object { ConvertFrom-Json -InputObject $_ })
    }
    function Read-Compte([string]$Chemin) {
        $c=[PsSqlite.Connexion]::new($Chemin,$true,$false)
        try { return $c.Lire("SELECT count(*), max(x) FROM t")[0] } finally { $c.Dispose() }
    }
}

Describe 'Sauvegarde en ligne d''une base ouverte' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $dossier=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null=New-Item -ItemType Directory -Path $dossier
        $chemin=Join-Path $dossier 'ventes été.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        # Environ 1,6 Mio : plusieurs étapes de 256 pages.
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql=
            "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<3000) INSERT INTO t(x) SELECT printf('%0500d',i) FROM n"}
    }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'copie page à page, rend compte de la progression, vérifie la copie et la rend lisible' {
        $destination=Join-Path $dossier 'copie.sqlite'
        $r=Invoke-Sauvegarde @{id=$base.id; chemin=$destination; verifier=$true; travail=(New-Travail)}
        $r.StatusCode | Should -Be 200
        $paquets=Read-Paquets $r.Texte
        $copies=@($paquets | Where-Object { $_.etape -eq 'copie' })
        $copies.Count | Should -BeGreaterThan 1
        $copies[-1].pages | Should -Be $copies[-1].total
        @($paquets | Where-Object { $_.etape -eq 'verification' }).Count | Should -Be 1
        $fin=$paquets[-1]
        $fin.fin | Should -BeTrue
        $fin.verification | Should -BeExactly 'ok'
        $fin.chemin | Should -Be $destination
        $fin.compresse | Should -BeFalse
        $fin.octets | Should -Be ([IO.FileInfo]::new($destination)).Length
        ($fin.pages * $fin.taillePage) | Should -Be $fin.octets
        $ligne=Read-Compte $destination
        $ligne[0] | Should -Be 3000
        $ligne[1] | Should -BeExactly '3000'.PadLeft(500,'0')
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like '*.partiel*').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like 'copie.sqlite-*').Count | Should -Be 0
    }

    It 'sauvegarde une base en WAL, écritures récentes comprises, sans laisser de fichiers -wal ni -shm' {
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="PRAGMA journal_mode=WAL"}
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="INSERT INTO t(x) VALUES ('wal')"}
        Test-Path -LiteralPath "$chemin-wal" | Should -BeTrue
        $destination=Join-Path $dossier 'copie-wal.db'
        $r=Invoke-Sauvegarde @{id=$base.id; chemin=$destination; verifier=$true; travail=(New-Travail)}
        $fin=(Read-Paquets $r.Texte)[-1]
        $fin.fin | Should -BeTrue
        $fin.verification | Should -BeExactly 'ok'
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like 'copie-wal.db-*').Count | Should -Be 0
        (Read-Compte $destination)[0] | Should -Be 3001
    }

    It 'compresse en .zip une copie nommée d''après la sauvegarde' {
        $destination=Join-Path $dossier 'archive.zip'
        $r=Invoke-Sauvegarde @{id=$base.id; chemin=$destination; compresser=$true; travail=(New-Travail)}
        $paquets=Read-Paquets $r.Texte
        @($paquets | Where-Object { $_.etape -eq 'compression' }).Count | Should -Be 1
        $fin=$paquets[-1]
        $fin.fin | Should -BeTrue
        $fin.compresse | Should -BeTrue
        $fin.PSObject.Properties['verification'] | Should -BeNullOrEmpty
        try { Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem }
        catch { Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.ZipFile }
        $extrait=Join-Path $dossier 'extrait'
        [IO.Compression.ZipFile]::ExtractToDirectory($destination,$extrait)
        $entrees=@(Get-ChildItem -LiteralPath $extrait)
        $entrees.Name | Should -Be @('archive.sqlite')
        (Read-Compte $entrees[0].FullName)[0] | Should -Be 3000
        $fin.octets | Should -BeLessThan ($fin.pages * $fin.taillePage)
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like '*.partiel*').Count | Should -Be 0
    }

    It 'demande confirmation avant de remplacer un fichier existant' {
        $destination=Join-Path $dossier 'existe.sqlite'
        [IO.File]::WriteAllText($destination,'ancien')
        $r=Invoke-Sauvegarde @{id=$base.id; chemin=$destination; travail=(New-Travail)}
        $r.StatusCode | Should -Be 200
        $reponse=ConvertFrom-Json -InputObject $r.Texte
        $reponse.confirmer | Should -BeTrue
        $reponse.chemin | Should -Be $destination
        [IO.File]::ReadAllText($destination) | Should -BeExactly 'ancien'
        $r=Invoke-Sauvegarde @{id=$base.id; chemin=$destination; remplacer=$true; travail=(New-Travail)}
        (Read-Paquets $r.Texte)[-1].fin | Should -BeTrue
        (Read-Compte $destination)[0] | Should -Be 3000
    }

    It 'refuse une destination dangereuse ou mal formée' {
        $travail=New-Travail
        foreach ($cas in @(
            @{chemin=$chemin; attendu='ni la base'},
            @{chemin="$chemin-journal"; attendu='Extension'},
            @{chemin=(Join-Path $dossier 'copie.zip'); attendu='Extension'},
            @{chemin=(Join-Path $dossier 'copie.sqlite'); compresser=$true; attendu='.zip'},
            @{chemin=(Join-Path $dossier 'absent\copie.sqlite'); attendu='Dossier introuvable'},
            @{chemin='\\serveur\partage\copie.sqlite'; attendu='local'}
        )) {
            $corps=@{id=$base.id; chemin=$cas.chemin; travail=$travail}
            if ($cas.compresser) { $corps.compresser=$true }
            $r=Invoke-Sauvegarde $corps
            $r.StatusCode | Should -Be 400 -Because $cas.chemin
            (ConvertFrom-Json -InputObject $r.Texte).erreur | Should -Match ([regex]::Escape($cas.attendu))
        }
        (Invoke-Sauvegarde @{id=$base.id; chemin=(Join-Path $dossier 'x.sqlite'); travail='ABC'}).StatusCode | Should -Be 400
        (Invoke-Sauvegarde @{id='inconnue'; chemin=(Join-Path $dossier 'x.sqlite'); travail=$travail}).StatusCode | Should -Be 404
        (Invoke-Sauvegarde @{id=$base.id; chemin=(Join-Path $dossier 'x.sqlite'); travail=$travail; verifier='oui'}).StatusCode | Should -Be 400
        Test-Path -LiteralPath (Join-Path $dossier 'x.sqlite') | Should -BeFalse
        (Invoke-PsSqliteJson $etat /api/modules/sauvegarde/interrompre @{travail=$travail}).interrompu | Should -BeFalse
    }

    It 'interrompt la copie à la demande sans laisser de fichier' {
        $travail=New-Travail
        $destination=Join-Path $dossier 'interrompue.sqlite'
        $json=ConvertTo-Json -Compress -InputObject @{id=$base.id; chemin=$destination; verifier=$true; travail=$travail}
        $ctx=New-PsSqliteSimulation $etat /api/modules/sauvegarde/lancer $json
        $espion=[EspionFlux]::new()
        $espion.AuPremier=[Action]{ $null=[PsSqlite.Sauvegarde]::Interrompre($travail) }.GetNewClosure()
        $ctx.Response.OutputStream=$espion
        & ([scriptblock]::Create($requete)) $ctx $etat
        $paquets=Read-Paquets ([Text.Encoding]::UTF8.GetString($espion.ToArray()))
        $paquets[0].etape | Should -Be 'copie'
        $paquets[0].pages | Should -BeLessThan $paquets[0].total
        $paquets[-1].interrompue | Should -BeTrue
        $paquets[-1].erreur | Should -Match 'interrompue'
        @($paquets | Where-Object { $_.fin }).Count | Should -Be 0
        Test-Path -LiteralPath $destination | Should -BeFalse
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like '*.partiel*').Count | Should -Be 0
        # La base source reste utilisable.
        (Read-Compte $chemin)[0] | Should -Be 3000
    }
}
