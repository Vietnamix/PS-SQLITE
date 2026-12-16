function New-PsSqliteSecret {
    $octets = [byte[]]::new(32)
    $generateur = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generateur.GetBytes($octets) } finally { $generateur.Dispose() }
    return [BitConverter]::ToString($octets).Replace('-','')
}

function Register-PsSqliteRoute {
    param([ValidateSet('GET','POST')][string]$Methode,[string]$Chemin,[scriptblock]$Traitement)
    if ($Chemin -cnotmatch '^/api/modules/[a-z][a-z0-9-]*(/[a-z0-9-]+)*$' -or
        (($Chemin -split '/')[3] -cne $module)) {
        throw "La route $Chemin doit appartenir à /api/modules/$module."
    }
    $cle = "$Methode $Chemin"
    if (!$Traitement -or $routes.ContainsKey($cle)) { throw "Traitement manquant ou route dupliquée : $cle" }
    $routes[$cle] = $Traitement.ToString()
}

function New-PsSqliteRoutes {
    $routes = @{}
    foreach ($module in $modulesServeur.Keys) {
        $null = & ([scriptblock]::Create($modulesServeur[$module]))
    }
    return $routes
}

function New-PsSqliteEtat($Port,$LectureSeule,$Dossier,$Fichiers) {
    $temporaire = if ($DossierTemporaire) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DossierTemporaire)
    } else { [IO.Path]::GetTempPath() }
    return @{
        Port=$Port; Jeton=New-PsSqliteSecret; Cookie=New-PsSqliteSecret
        LectureSeule=[bool]$LectureSeule; Dossier=$Dossier; Fichiers=$Fichiers
        Routes=New-PsSqliteRoutes; RacineTeleversements=$temporaire; TailleMaxTeleversement=$TailleMaxTeleversement
        Arret=[Threading.CancellationTokenSource]::new()
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Close-PsSqliteServeur {
    param($Etat,$Ecoute,$Pool,$Travaux)
    [Threading.Monitor]::Enter($etat)
    try { $etat.Arret.Cancel() }
    finally { [Threading.Monitor]::Exit($etat) }
    try {
        try { $ecoute.Close() }
        finally {
            foreach ($s in $etat.Sessions.Values) { $s.CommencerFermeture() }
            foreach ($t in $travaux) { try { $t.Contexte.Response.Abort() } catch { } }
        }
    } finally {
        # La collection de sortie appartient au pipeline jusqu'à la fin d'EndInvoke.
        $erreurFermeture = $null
        foreach ($t in $travaux) {
            try { if ($t.Fin) { $null = $t.PS.EndInvoke($t.Fin) } }
            catch { $erreurFermeture = $_ }
            finally { $t.PS.Dispose() }
        }
        try { $pool.Dispose() }
        finally {
            foreach ($s in $etat.Sessions.Values) {
                try { $s.Dispose() } catch { $erreurFermeture = $_ }
            }
            $etat.Arret.Dispose()
            if ($erreurFermeture) { throw $erreurFermeture }
        }
    }
}

function Start-PsSqliteServeur {
    $dossier = (Get-Location).ProviderPath
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    if ($MesurerDemarrage) { Write-Host "Capacités et routes : $($chrono.ElapsedMilliseconds) ms" }
    $chrono.Restart()
    $url = "http://localhost:$Port/"
    $ecoute = [Net.HttpListener]::new()
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    $arretPipeline = $true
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
        if ($MesurerDemarrage) {
            Write-Host "Écoute, pool et ouverture : $($chrono.ElapsedMilliseconds) ms"
            Write-Host "Initialisation du script : $($tempsInitialisation.ElapsedMilliseconds) ms"
        }
        $lien = "$($url)?jeton=$($etat.Jeton)"
        Write-Host "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-Warning "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $null
        while ($ecoute.IsListening) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) }
                    catch { Write-Warning $_.Exception.Message }
                    finally { $travaux.RemoveAt($i); $t.PS.Dispose() }
                }
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente) { $attente = $ecoute.GetContextAsync() }
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-Warning $_.Exception.GetBaseException().Message
                $attente = $null
                continue
            }
            $attente = $null
            $ps = $travail = $null
            try {
                if ($travaux.Count -ge 64) { $ctx.Response.StatusCode=503; $ctx.Response.Close(); continue }
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
                $travail = @{PS=$ps; Fin=$null; Contexte=$ctx}
                [void]$travaux.Add($travail)
                $travail.Fin = $ps.BeginInvoke()
            } catch {
                try { $ctx.Response.Abort() } catch { }
                if ($travail) {
                    $travaux.Remove($travail)
                    if ($travail.Fin) { try { $null = $ps.EndInvoke($travail.Fin) } catch { } }
                }
                if ($ps) { $ps.Dispose() }
            }
        }
        $arretPipeline = $false
    } catch {
        $arretPipeline = $false
        throw
    } finally {
        # Stop et Ctrl+C passent directement au finally, sans traverser le catch.
        if ($arretPipeline -and $Host.Name -eq 'Default Host') {
            # Après la sortie du script, PowerShell consulte la portée globale du
            # runspace pour transmettre l’arrêt du lot à EndInvoke via une exception.
            $global:ErrorActionPreference = 'Stop'
        }
        try { Close-PsSqliteServeur $etat $ecoute $pool $travaux }
        catch {
            if (!$arretPipeline) { throw }
            # L’arrêt prendrait le dessus sur une exception relancée ici.
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }
}
