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
        Cycle=[PsSqlite.CycleServeur]::new()
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Close-PsSqliteServeur {
    param($Etat,$Ecoute,$Pool,$Travaux)
    [Threading.Monitor]::Enter($etat)
    try {
        $arretAccepte = $etat.Arret.IsCancellationRequested
        $etat.Arret.Cancel()
    }
    finally { [Threading.Monitor]::Exit($etat) }
    try {
        # En cas d'interruption, débloquer également les lectures HTTP en attente.
        try {
            if ($travaux.Count -and !$arretAccepte -and $ecoute) {
                $ecoute.Close()
                $ecoute = $null
            }
        } finally {
            foreach ($s in $etat.Sessions.Values) { $s.CommencerFermeture($true) }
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
                try {
                    $s.Dispose()
                    if ($s.ErreurWal) { Write-PsSqliteConsole -Avertissement "Point de contrôle WAL incomplet pour $($s.Chemin). $($s.ErreurWal)" }
                } catch { $erreurFermeture = $_ }
            }
            try { if ($ecoute) { $ecoute.Close() } }
            finally { $etat.Arret.Dispose() }
            if ($erreurFermeture) { throw $erreurFermeture }
        }
    }
}

function Open-PsSqliteEcoute($Etat,[bool]$Explicite) {
    $dernier = if ($Explicite) { $Etat.Port } else { 8789 }
    for ($numero=$Etat.Port; $numero -le $dernier; $numero++) {
        $url = "http://localhost:$numero/"
        $ecoute = [Net.HttpListener]::new()
        try {
            $ecoute.Prefixes.Add($url)
            $ecoute.Start()
            $Etat.Port = $numero
            return $ecoute
        } catch {
            $cause = $_.Exception.GetBaseException()
            $ecoute.Close()
            # HTTP.sys peut signaler un préfixe enregistré ou une adresse occupée.
            $pris = $cause -is [Net.HttpListenerException] -and $cause.NativeErrorCode -in 32,183,10048
            if ($pris -and $numero -lt $dernier) { continue }
            $conseil = if ($Explicite) { "Relancez sans -Port ou avec un autre port." }
                       else { "Essayez un autre port avec -Port." }
            $detail = if ($pris) {
                if ($Explicite) { "Le port $numero est déjà utilisé." }
                else { "Aucun port disponible de $($Etat.Port) à $dernier." }
            } else { $cause.Message }
            throw "Écoute impossible sur $url Vérifiez le port et les droits du compte. $detail $conseil"
        }
    }
}

function Start-PsSqliteServeur {
    param([long]$InactiviteSecondes = 60L * $ArretInactivite)
    # Conserver les flux PowerShell des scripts appelants et des runspaces.
    $arguments = [Environment]::GetCommandLineArgs()
    $i = [Array]::IndexOf([string[]]$arguments.ToLowerInvariant(),'-file')
    $direct = $Host.Name -eq 'ConsoleHost' -and $i -gt 0 -and $PSCommandPath -and
        [IO.Path]::GetFullPath($arguments[$i+1]) -eq $PSCommandPath
    $initial = $null
    try {
        # Le parent décode les flux redirigés avec la page de codes du lancement.
        # OutputEncoding est commun aux deux flux, même si un seul est redirigé.
        if ($direct -and ![Console]::IsOutputRedirected -and ![Console]::IsErrorRedirected -and
            [Console]::OutputEncoding.CodePage -ne 65001) {
            $initial = [Console]::OutputEncoding
            [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        }
        Invoke-PsSqliteServeur $InactiviteSecondes
    } catch {
        if (!$direct) { throw }
        # Afficher le diagnostic avant de rétablir la page de codes.
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    } finally {
        if ($initial) { [Console]::OutputEncoding = $initial }
    }
}

function Write-PsSqliteConsole([string]$Message,[switch]$Avertissement) {
    # Write-Host peut garder le flux OEM ouvert au démarrage de l'hôte.
    if ($Avertissement) {
        if ($direct) { [Console]::Error.WriteLine("Avertissement. $Message") }
        else { Write-Warning $Message }
    } elseif ($direct) { [Console]::WriteLine($Message) }
    else { Write-Host $Message }
}

function Write-PsSqliteBanniere([string]$Sqlite) {
    $p = [PsSqlite.Produit]
    $lignes = @(
        "$($p::Nom) · $($p::Description)"
        "Application web locale · v$($p::Version) du $($p::Date)"
        "SQLite $Sqlite (winsqlite3.dll de Windows)"
        "$($p::Auteur) · $($p::Societe)"
    )
    $largeur = ($lignes | Measure-Object -Property Length -Maximum).Maximum + 4
    $bord = '  +' + ('-' * $largeur) + '+'
    Write-PsSqliteConsole $bord
    foreach ($l in $lignes) { Write-PsSqliteConsole ('  |  ' + $l.PadRight($largeur - 2) + '|') }
    Write-PsSqliteConsole $bord
}

function Invoke-PsSqliteServeur([long]$InactiviteSecondes) {
    $dossier = (Get-Location).ProviderPath
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    # Historique des requêtes : profil local de l'utilisateur ; PSSQLITE_HISTORIQUE le déplace pour les essais.
    [PsSqlite.Historique]::Fichier = if ($SansHistorique) { $null }
        elseif ($env:PSSQLITE_HISTORIQUE) { $env:PSSQLITE_HISTORIQUE }
        else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PS-SQLITE\historique.jsonl' }
    # Brouillons des fenêtres SQL : même profil ; -SansHistorique les coupe aussi, PSSQLITE_BROUILLONS les déplace
    # (un chemin relatif part du dossier courant de PowerShell, pas de celui du processus).
    [PsSqlite.Brouillons]::Dossier = if ($SansHistorique) { $null }
        elseif ($env:PSSQLITE_BROUILLONS) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($env:PSSQLITE_BROUILLONS) }
        else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PS-SQLITE\brouillons' }
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    if ($MesurerDemarrage) { Write-PsSqliteConsole "Capacités et routes : $($chrono.ElapsedMilliseconds) ms" }
    $chrono.Restart()
    $ecoute = $null
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    $lien = $null
    $arretPipeline = $true
    $brouillonsTenus = $false
    try {
        $ecoute = Open-PsSqliteEcoute $etat $portExplicite
        # Tant que ce serveur tourne, son verrou réserve les brouillons de ses pages.
        [PsSqlite.Brouillons]::Demarrer()
        $brouillonsTenus = $true
        $url = "http://localhost:$($etat.Port)/"
        $pool.Open()
        if ($Base) {
            $chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
            $s = [PsSqlite.Session]::new($chemin,$LectureSeule,$false)
            $etat.Sessions[$s.Id] = $s
        }
        if ($MesurerDemarrage) {
            Write-PsSqliteConsole "Écoute, pool et ouverture : $($chrono.ElapsedMilliseconds) ms"
            Write-PsSqliteConsole "Initialisation du script : $($tempsInitialisation.ElapsedMilliseconds) ms"
        }
        $lien = "$($url)?jeton=$($etat.Jeton)"
        $etat.Cycle.Presence()
        Write-PsSqliteBanniere ($etat.Capacites | ConvertFrom-Json).sqlite
        Write-PsSqliteConsole "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-PsSqliteConsole -Avertissement "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $null
        while ($ecoute.IsListening -and !$etat.Arret.IsCancellationRequested) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) }
                    catch { Write-PsSqliteConsole -Avertissement $_.Exception.Message }
                    finally { $travaux.RemoveAt($i); $t.PS.Dispose() }
                }
            }
            # Les imports peuvent se poursuivre après la fin du pipeline HTTP.
            if (!$travaux.Count -and $InactiviteSecondes -gt 0 -and
                !$etat.Cycle.DemanderArret($etat.Sessions,$InactiviteSecondes)) {
                Write-PsSqliteConsole "Arrêt automatique après $InactiviteSecondes secondes sans présence."
                break
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente) { $attente = $ecoute.GetContextAsync() }
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-PsSqliteConsole -Avertissement $_.Exception.GetBaseException().Message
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
        # Serveur arrêté, processus peut-être encore ouvert : ses brouillons deviennent visibles ailleurs.
        if ($brouillonsTenus) { [PsSqlite.Brouillons]::Arreter() }
        try {
            Close-PsSqliteServeur $etat $ecoute $pool $travaux
            if ($lien) { Write-PsSqliteConsole "PS-SQLITE est arrêté." }
        }
        catch {
            if (!$arretPipeline) { throw }
            # L’arrêt prendrait le dessus sur une exception relancée ici.
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }
}
