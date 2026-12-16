BeforeAll {
    . "$PSScriptRoot\..\outils\Hote-J0.ps1"
    Add-Type -AssemblyName System.Net.Http
    $portEssai=[int]$env:PSSQLITE_PORT_TEST
    if (!$portEssai) { $portEssai=8788 }
}

Describe 'Fichier unique et écoute réelle' {
    It 'démarre avec -NoBrowser, interroge le serveur, arrête le pipeline et reprend le port' {
        $dist=if ($env:PSSQLITE_SCRIPT_TEST) { $env:PSSQLITE_SCRIPT_TEST } else { "$PSScriptRoot\..\dist\PS-SQLITE.ps1" }
        $copie=Join-Path $TestDrive 'PS-SQLITE.ps1'
        Copy-Item -LiteralPath $dist -Destination $copie
        if (![Net.HttpListener]::IsSupported) {
            { & $copie -NoBrowser -Port $portEssai } | Should -Throw '*HttpListener*'
            Set-ItResult -Skipped -Because 'HttpListener indisponible sur cet hôte'
            return
        }

        $serveur=$null
        $dossierTeleversement=$null
        $gestion=[Net.Http.HttpClientHandler]::new()
        $gestion.AllowAutoRedirect=$false
        $gestion.UseCookies=$false
        $gestion.UseProxy=$false
        $http=[Net.Http.HttpClient]::new($gestion)
        $http.BaseAddress=[uri]"http://localhost:$portEssai/"
        $http.Timeout=[TimeSpan]::FromSeconds(10)
        try {
            $serveur=Start-PsSqliteEssai -Port $portEssai -Script $copie -DossierTemporaire $TestDrive
            $r=$http.GetAsync('api/sessions').GetAwaiter().GetResult()
            [int]$r.StatusCode | Should -Be 401
            $r=$http.GetAsync($serveur.Lien).GetAwaiter().GetResult()
            [int]$r.StatusCode | Should -Be 303
            $r.Headers.Location.OriginalString | Should -Be '/'
            $cookie=($r.Headers.GetValues('Set-Cookie') -join '')
            $cookie | Should -Match 'HttpOnly; SameSite=Strict'
            $http.DefaultRequestHeaders.Add('Cookie',$cookie.Split(';')[0])
            $http.GetStringAsync('/').GetAwaiter().GetResult() | Should -Match 'preact.umd.js'
            $http.DefaultRequestHeaders.Add('Origin','https://ailleurs.invalid')
            $r=$http.GetAsync('api/sessions').GetAwaiter().GetResult()
            [int]$r.StatusCode | Should -Be 403
            $null=$http.DefaultRequestHeaders.Remove('Origin')
            $s=($http.GetStringAsync('api/sessions').GetAwaiter().GetResult() | ConvertFrom-Json)[0]
            $s.lectureSeule | Should -BeTrue
            $octets=[byte[]]::new(1048577)
            $octets[$octets.Length-1]=255
            $contenuBinaire=[Net.Http.ByteArrayContent]::new($octets)
            try {
                $contenuBinaire.Headers.ContentType=[Net.Http.Headers.MediaTypeHeaderValue]::new('application/octet-stream')
                $reponseBinaire=$http.PostAsync("api/televerser?id=$($s.id)",$contenuBinaire).GetAwaiter().GetResult()
                try {
                    [int]$reponseBinaire.StatusCode | Should -Be 200
                    $fichier=$reponseBinaire.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
                    $fichier.taille | Should -Be $octets.Length
                    $dossierTeleversement=Join-Path $TestDrive "ps-sqlite-$($s.id)"
                    $recu=[IO.File]::ReadAllBytes((Join-Path $dossierTeleversement $fichier.id))
                    $recu[$recu.Length-1] | Should -Be 255
                } finally { $reponseBinaire.Dispose() }
            } finally { $contenuBinaire.Dispose() }
            $objets=$http.GetStringAsync("api/schema?id=$($s.id)").GetAwaiter().GetResult() | ConvertFrom-Json
            $objets.nom | Should -Contain 'commandes'
            $corps=@{id=$s.id;sql='SELECT * FROM commandes; SELECT * FROM categories'}|ConvertTo-Json
            $contenu=[Net.Http.StringContent]::new($corps,[Text.Encoding]::UTF8,'application/json')
            $r=$http.PostAsync('api/executer',$contenu).GetAwaiter().GetResult()
            [int]$r.StatusCode | Should -Be 200
            $j=$r.Content.ReadAsStringAsync().GetAwaiter().GetResult()|ConvertFrom-Json
            $j.jeux[0].nombre | Should -Be 1000
            $j.jeux[0].plafondAtteint | Should -BeTrue
            $j.jeux[1].plafondAtteint | Should -BeFalse

            $sql='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<100000000) SELECT sum(i) FROM n'
            $requete=@{id=$s.id;sql=$sql} | ConvertTo-Json
            $longue=$http.PostAsync('api/executer',[Net.Http.StringContent]::new($requete,[Text.Encoding]::UTF8,'application/json'))
            $arret=@{id=$s.id} | ConvertTo-Json
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            do {
                Start-Sleep -Milliseconds 50
                $r=$http.PostAsync('api/interrompre',[Net.Http.StringContent]::new($arret,[Text.Encoding]::UTF8,'application/json')).GetAwaiter().GetResult()
                $retour=$r.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
            } until ($retour.interrompu -or $longue.IsCompleted -or $chrono.Elapsed.TotalSeconds -gt 4)
            $retour.interrompu | Should -BeTrue
            $e=$longue.GetAwaiter().GetResult().Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
            $e.code | Should -Be 9
            $http.GetStringAsync('api/capacites').GetAwaiter().GetResult() | Should -Match 'sqlite'
        } finally {
            $http.Dispose()
            Stop-PsSqliteEssai $serveur
        }
        Test-Path -LiteralPath $dossierTeleversement | Should -BeFalse
    }

    It 'arrête 20 serveurs successifs avec des requêtes en vol et rend le port à chaque arrêt' {
        if (![Net.HttpListener]::IsSupported) {
            Set-ItResult -Skipped -Because 'HttpListener indisponible sur cet hôte'
            return
        }
        $scriptServeur=if ($env:PSSQLITE_SCRIPT_TEST) { $env:PSSQLITE_SCRIPT_TEST } else { "$PSScriptRoot\..\dist\PS-SQLITE.ps1" }
        $sql='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<100000000) SELECT sum(i) FROM n'
        $gestion=[Net.Http.HttpClientHandler]::new()
        $gestion.UseProxy=$false
        $gestion.MaxConnectionsPerServer=32
        $http=[Net.Http.HttpClient]::new($gestion)
        $http.Timeout=[TimeSpan]::FromSeconds(10)
        try {
            foreach ($cycle in 1..20) {
                $serveur=$null
                $travaux=@()
                try {
                    $serveur=Start-PsSqliteEssai -Port $portEssai -Script $scriptServeur -DossierTemporaire $TestDrive
                    $url="http://localhost:$portEssai/api/"
                    $page=$http.GetAsync($serveur.Lien).GetAwaiter().GetResult()
                    $page.Dispose()
                    $s=($http.GetStringAsync($url+'sessions').GetAwaiter().GetResult() | ConvertFrom-Json)[0]
                    $corps=@{id=$s.id;sql=$sql} | ConvertTo-Json -Compress
                    $travaux=@(foreach ($i in 1..20) {
                        $message=[Net.Http.StringContent]::new($corps,[Text.Encoding]::UTF8,'application/json')
                        @{Message=$message;Fin=$http.PostAsync($url+'executer',$message)}
                    })
                    Start-Sleep -Milliseconds 80
                    @($travaux | Where-Object { !$_.Fin.IsCompleted }).Count | Should -BeGreaterThan 0 -Because "cycle $cycle"
                } finally {
                    try { Stop-PsSqliteEssai $serveur }
                    finally {
                        foreach ($t in $travaux) {
                            try { $t.Fin.GetAwaiter().GetResult().Dispose() }
                            catch { }
                            finally { $t.Message.Dispose() }
                        }
                    }
                }
            }
        } finally { $http.Dispose() }
    }
}
