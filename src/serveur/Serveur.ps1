function New-PsSqliteSecret {
    $octets = [byte[]]::new(32)
    $generateur = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generateur.GetBytes($octets) } finally { $generateur.Dispose() }
    return [BitConverter]::ToString($octets).Replace('-','')
}

function New-PsSqliteEtat($Port,$LectureSeule,$Dossier,$Fichiers) {
    return @{
        Port=$Port; Jeton=New-PsSqliteSecret; Cookie=New-PsSqliteSecret
        LectureSeule=[bool]$LectureSeule; Dossier=$Dossier; Fichiers=$Fichiers
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Start-PsSqliteServeur {
    $dossier = (Get-Location).ProviderPath
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    $url = "http://localhost:$Port/"
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $ecoute = [Net.HttpListener]::new()
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    try {
        $ecoute.Prefixes.Add($url)
        try { $ecoute.Start() }
        catch { throw "Écoute impossible sur $url Vérifiez le port et les droits du compte. $($_.Exception.Message)" }
        $pool.Open()
        if ($Base) {
            $chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
            $s = [PsSqlite.Session]::new($chemin,$LectureSeule,$false)
            $etat.Sessions[$s.Id] = $s
        }
        $lien = "$($url)?jeton=$($etat.Jeton)"
        Write-Host "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-Warning "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $ecoute.GetContextAsync()
        while ($ecoute.IsListening) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) } catch { Write-Warning $_.Exception.Message }
                    $t.PS.Dispose()
                    $travaux.RemoveAt($i)
                }
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-Warning $_.Exception.GetBaseException().Message
                $attente = $ecoute.GetContextAsync()
                continue
            }
            $attente = $ecoute.GetContextAsync()
            $ps = $null
            try {
                if ($travaux.Count -ge 64) { $ctx.Response.StatusCode=503; $ctx.Response.Close(); continue }
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
                [void]$travaux.Add(@{PS=$ps; Fin=$ps.BeginInvoke()})
            } catch {
                if ($ps) { $ps.Dispose() }
                try { $ctx.Response.Abort() } catch { }
            }
        }
    } finally {
        $ecoute.Close()
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        foreach ($t in $travaux) { $t.PS.Dispose() }
        $pool.Dispose()
        # Une ouverture déjà lancée a pu finir pendant la fermeture du pool.
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
    }
}
