BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    $portJ2 = if ($env:PSSQLITE_PORT_TEST -in 8780..8789) { [int]$env:PSSQLITE_PORT_TEST } else { 8785 }
}

Describe 'Exports complets et vue du concepteur' {
    BeforeAll { $s = [PsSqlite.Session]::new($baseEssai,$true,$false) }
    AfterAll { if ($s) { $s.Dispose() } }

    It "exporte les 2 500 commandes, les accents, séparateurs, retours, guillemets et NULL" {
        $cible = Join-Path $TestDrive 'complet.csv'
        $sql = "SELECT id, CASE WHEN id=1 THEN ? ELSE commentaire END AS note, NULL AS absent, x'0123AB' AS binaire FROM commandes ORDER BY id"
        $note = 'Été; un "mot"'+[char]10+'seconde ligne'
        $flux = [IO.File]::Create($cible)
        try { $s.ExporterJointures($sql,@($note),';',$true,$flux) } finally { $flux.Dispose() }
        $octets = [IO.File]::ReadAllBytes($cible)
        ($octets[0..2] -join ',') | Should -BeExactly '239,187,191'
        $csv = Import-Csv -LiteralPath $cible -Delimiter ';' -Encoding UTF8
        $csv.Count | Should -Be 2500
        $csv[0].note | Should -BeExactly $note
        $csv[0].absent | Should -BeNullOrEmpty
        $csv[0].binaire | Should -BeExactly 'ASOr'
        $csv[-1].id | Should -BeExactly '2500'
    }

    It "accepte un autre séparateur, produit les en-têtes sans ligne et omet le BOM à la demande" {
        $flux = [IO.MemoryStream]::new()
        try {
            $s.ExporterJointures('SELECT id, nom FROM clients WHERE id = ?',@(-1),'|',$false,$flux)
            [Text.Encoding]::UTF8.GetString($flux.ToArray()) | Should -BeExactly ('id|nom'+[Environment]::NewLine)
        } finally { $flux.Dispose() }
    }

    It "refuse une écriture et un lot de plusieurs requêtes avant d’écrire le CSV" {
        $flux = [IO.MemoryStream]::new()
        try {
            { $s.ExporterJointures('DELETE FROM clients RETURNING id',$null,';',$true,$flux) } | Should -Throw
            { $s.ExporterJointures('SELECT 1; SELECT 2;',$null,';',$true,$flux) } | Should -Throw
            { $s.ExporterJointures('SELECT ?',$null,';',$true,$flux) } | Should -Throw
            $flux.Length | Should -Be 0
        } finally { $flux.Dispose() }
    }

    It "remet un ticket à usage unique et transmet le CSV sur le flux HTTP simulé" {
        $etat = New-PsSqliteEtat $portJ2 $false $racine $fichiers
        $etat.Sessions[$s.Id] = $s
        try {
            $route = '/api/modules/jointures/export'
            $demande = @{id=$s.Id;sql='SELECT ? AS intitulé';valeurs=@('Été');bom=$false;separateur=','}
            $ticket = (Invoke-PsSqliteJson $etat $route $demande).ticket
            $params = @{id=$s.Id;ticket=$ticket}
            (Invoke-PsSqliteSimulation $etat $route -Parametres $params -Anonyme).StatusCode | Should -Be 401
            $r = Invoke-PsSqliteSimulation $etat $route -Parametres $params
            $r.StatusCode | Should -Be 200
            $r.SendChunked | Should -BeTrue
            $r.Headers['Content-Disposition'] | Should -Match 'attachment'
            $r.Texte | Should -BeExactly (('intitulé','Été','') -join [Environment]::NewLine)
            (Invoke-PsSqliteSimulation $etat $route -Parametres $params).StatusCode | Should -Be 404
            $demande.encodage = 'utf16le'
            $demande.bom = $true
            $params.ticket = (Invoke-PsSqliteJson $etat $route $demande).ticket
            $autre = Invoke-PsSqliteSimulation $etat $route -Parametres $params
            $autre.ContentType | Should -Match 'charset=utf-16'
            $octets = $autre.OutputStream.ToArray()
            ($octets[0..1] -join ',') | Should -BeExactly '255,254'
            [Text.Encoding]::Unicode.GetString($octets,2,$octets.Length-2) |
                Should -BeExactly (('intitulé','Été','') -join [Environment]::NewLine)
        } finally {
            $ignore = $null
            $null = $etat.Sessions.TryRemove($s.Id,[ref]$ignore)
            $etat.Arret.Dispose()
        }
    }

    It "crée une vue confirmée, cite le nom et demande à SQLite de figer les valeurs liées" {
        $chemin = Join-Path $TestDrive 'vues-j2.sqlite'
        $w = [PsSqlite.Session]::new($chemin,$false,$true)
        $etat = New-PsSqliteEtat $portJ2 $false $racine $fichiers
        $etat.Sessions[$w.Id] = $w
        try {
            $route = '/api/modules/jointures/vue'
            $nom = 'une vue "citée"'
            $valeur = "Été; 'citation'"
            $corps = @{id=$w.Id;nom=$nom;sql="SELECT ? AS texte; -- commentaire final";valeurs=@($valeur);confirmation=$false}
            (Invoke-PsSqliteSimulation $etat $route ($corps | ConvertTo-Json -Compress)).StatusCode | Should -Be 400
            $corps.confirmation = $true
            (Invoke-PsSqliteJson $etat $route $corps).nom | Should -BeExactly $nom
            $jeu = ($w.ApercuJointures('SELECT texte FROM "une vue ""citée"""',$null,1000) | ConvertFrom-Json).jeux[0]
            $jeu.lignes[0][0] | Should -BeExactly $valeur
            (Invoke-PsSqliteSimulation $etat $route ($corps | ConvertTo-Json -Compress)).StatusCode | Should -Be 400
            $corps.nom = 'sqlite_reserve'
            (Invoke-PsSqliteSimulation $etat $route ($corps | ConvertTo-Json -Compress)).StatusCode | Should -Be 400
            $corps.id=$s.Id
            $etat.Sessions[$s.Id]=$s
            (Invoke-PsSqliteSimulation $etat $route ($corps | ConvertTo-Json -Compress)).StatusCode | Should -Be 403
        } finally { $w.Dispose(); $etat.Arret.Dispose() }
    }

    It "télécharge le CSV complet par le serveur HTTP réel et libère son port" {
        if (![Net.HttpListener]::IsSupported) {
            Set-ItResult -Skipped -Because 'HttpListener est indisponible sur cet hôte.'
            return
        }
        . "$racine\outils\Hote-J0.ps1"
        Add-Type -AssemblyName System.Net.Http
        $options = [Net.Http.HttpClientHandler]::new()
        $options.UseProxy = $false
        $client = [Net.Http.HttpClient]::new($options)
        $client.BaseAddress = [uri]"http://localhost:$portJ2/"
        $serveur = $null
        try {
            $serveur = Start-PsSqliteEssai -Port $portJ2 -Base $baseEssai -Script $dist -DossierTemporaire $TestDrive
            $client.GetAsync($serveur.Lien).GetAwaiter().GetResult().Dispose()
            $sessionHttp = ($client.GetStringAsync('api/sessions').GetAwaiter().GetResult() | ConvertFrom-Json)[0]
            $route = 'api/modules/jointures/export'
            $demande = @{id=$sessionHttp.id;sql='SELECT id FROM commandes ORDER BY id'} | ConvertTo-Json -Compress
            $corps = [Net.Http.StringContent]::new($demande,[Text.Encoding]::UTF8,'application/json')
            try {
                $rep = $client.PostAsync($route,$corps).GetAwaiter().GetResult()
                try {
                    [int]$rep.StatusCode | Should -Be 200
                    $ticket = ($rep.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json).ticket
                } finally { $rep.Dispose() }
            } finally { $corps.Dispose() }

            $url = $route + '?id=' + $sessionHttp.id + '&ticket=' + $ticket
            $rep = $client.GetAsync($url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
            try {
                [int]$rep.StatusCode | Should -Be 200
                $rep.Headers.TransferEncodingChunked | Should -BeTrue
                $rep.Content.Headers.ContentDisposition.FileName | Should -Match 'resultats.csv'
                $lecteur = [IO.StreamReader]::new($rep.Content.ReadAsStreamAsync().GetAwaiter().GetResult())
                try {
                    $lecteur.ReadLine() | Should -BeExactly 'id'
                    $nombre = 0
                    $derniere = ''
                    while ($null -ne ($ligne = $lecteur.ReadLine())) { $nombre++; $derniere = $ligne }
                    $nombre | Should -Be 2500
                    $derniere | Should -BeExactly '2500'
                } finally { $lecteur.Dispose() }
            } finally { $rep.Dispose() }
            $rep = $client.GetAsync($url).GetAwaiter().GetResult()
            try { [int]$rep.StatusCode | Should -Be 404 } finally { $rep.Dispose() }
        } finally {
            $client.Dispose()
            Stop-PsSqliteEssai $serveur
        }
        [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port |
            Should -Not -Contain $portJ2
    }

    It "exécute le fichier .sql avec paramètres en CLI et sort en échec sans CSV partiel" {
        $sql = Join-Path $TestDrive 'requete.sql'
        $csv = Join-Path $TestDrive 'cli.csv'
        $echec = Join-Path $TestDrive 'echec.csv'
        [IO.File]::WriteAllText($sql,"-- PS-SQLITE J2 [""Été"",null]$([Environment]::NewLine)SELECT ? AS saison, ? AS absent;")
        $hote = if ($PSVersionTable.PSVersion.Major -eq 5) { 'powershell.exe' } else {
            $p7 = Get-Command pwsh.exe -ErrorAction SilentlyContinue
            if ($p7) { $p7.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
        }
        $arguments = '-NoProfile -NonInteractive -File "{0}" -Base "{1}" -Requete "{2}" -ExportCsv "{3}" -Separateur "|"' -f $dist,$baseEssai,$sql,$csv
        $cli = Start-Process -FilePath $hote -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        $cli.ExitCode | Should -Be 0
        $contenu = Import-Csv -LiteralPath $csv -Delimiter '|' -Encoding UTF8
        $contenu.saison | Should -BeExactly 'Été'
        $contenu.absent | Should -BeNullOrEmpty
        [IO.File]::WriteAllText($sql,'SELECT colonne_inconnue FROM clients;')
        $arguments = '-NoProfile -NonInteractive -File "{0}" -Base "{1}" -Requete "{2}" -ExportCsv "{3}"' -f $dist,$baseEssai,$sql,$echec
        $cli = Start-Process -FilePath $hote -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
        $cli.ExitCode | Should -Not -Be 0
        Test-Path -LiteralPath $echec | Should -BeFalse
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '.pssqlite-j2-*.tmp' -Force).Count | Should -Be 0
    }
}
