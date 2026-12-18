param($Contexte,$Etat)
$ErrorActionPreference = 'Stop'
$r = $Contexte.Request
$rep = $Contexte.Response
$admise = $arreter = $false
$chrono = [Diagnostics.Stopwatch]::StartNew()

function Send-PsSqlite {
    param([int]$Statut,[string]$Texte,[string]$Type = 'application/json')
    $octets = [Text.Encoding]::UTF8.GetBytes($Texte)
    if ($r.Url.AbsolutePath -eq '/api/schema') {
        $rep.Headers['Server-Timing'] = "pssqlite;dur=$($chrono.ElapsedMilliseconds)"
    }
    $rep.StatusCode = $Statut
    $rep.ContentType = "$Type; charset=utf-8"
    $rep.ContentLength64 = $octets.Length
    $rep.OutputStream.Write($octets,0,$octets.Length)
}

function Write-PsSqliteErreur {
    param([int]$Statut,[string]$Message,[int]$Position = -1,[int]$Code = 0)
    Send-PsSqlite $Statut ([PsSqlite.Json]::Texte(@{
        erreur=$Message; position=$Position; code=$Code; dureeMs=$chrono.ElapsedMilliseconds
    }))
}

function Get-PsSqliteChemin([string]$Chemin) {
    if ([string]::IsNullOrWhiteSpace($Chemin)) { throw 'Chemin manquant.' }
    if (![IO.Path]::IsPathRooted($Chemin)) { $Chemin = [IO.Path]::Combine($Etat.Dossier,$Chemin) }
    $complet = [IO.Path]::GetFullPath($Chemin)
    if ($complet -notmatch '^[a-z]:\\[^:]*$') { throw 'Choisissez un chemin de fichier local.' }
    return $complet
}

function Get-PsSqliteDossier([string]$Chemin,[string]$Type = 'bases',[switch]$ParentSiFichier) {
    $extensions = switch ($Type) {
        'bases' { '.db','.db3','.sqlite','.sqlite3' }
        'sql' { '.sql','.txt' }
        'csv' { '.csv','.tsv','.txt' }
        default { throw 'Type de fichiers inconnu.' }
    }
    $racine = Get-PsSqliteChemin $Chemin
    $d = [IO.DirectoryInfo]::new($racine)
    if ($ParentSiFichier -and $Chemin -notmatch '[\\/]$' -and !$d.Exists -and $d.Parent) {
        $d = $d.Parent
        $racine = $d.FullName
    }
    $liste = [Collections.ArrayList]::new()
    foreach ($f in $d.EnumerateFileSystemInfos()) {
        if ($f.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) { continue }
        $dossier = $f -is [IO.DirectoryInfo]
        if ($dossier -or $f.Extension -in $extensions) {
            [void]$liste.Add(@{nom=$f.Name; chemin=$f.FullName; dossier=$dossier})
            if ($liste.Count -ge 1000) { break }
        }
    }
    return [PsSqlite.Json]::Texte(@{chemin=$racine; parent=$d.Parent.FullName; entrees=$liste})
}

try {
    if ($Etat.Arret.IsCancellationRequested) { Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
    $rep.Headers['Cache-Control'] = 'no-store'
    # Conserver Origin pour les POST de la page, sans transmettre son adresse à un tiers.
    $rep.Headers['Referrer-Policy'] = 'same-origin'
    $rep.Headers['X-Content-Type-Options'] = 'nosniff'
    $rep.Headers['Content-Security-Policy'] = "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; object-src 'none'"
    $autorite = $r.Headers['Host']
    $origine = $r.Headers['Origin']
    if ($autorite -notin @("localhost:$($Etat.Port)","127.0.0.1:$($Etat.Port)") -or
        ($null -ne $origine -and $origine -ne "http://$autorite") -or
        ![Net.IPAddress]::IsLoopback($r.RemoteEndPoint.Address)) {
        Write-PsSqliteErreur 403 'Origine ou hôte interdit.'
        return
    }

    $route = $r.Url.AbsolutePath
    $methode = $r.HttpMethod
    $upload = $methode -eq 'POST' -and $route -eq '/api/televerser'
    if (!$upload -and ($r.ContentLength64 -gt 1048576 -or ($r.HasEntityBody -and $r.ContentLength64 -lt 0))) {
        Write-PsSqliteErreur 413 'Corps trop grand ou longueur inconnue.'
        return
    }
    if ($route -eq '/' -and $methode -eq 'GET' -and $r.QueryString['jeton']) {
        $valide = $false
        [Threading.Monitor]::Enter($Etat)
        try {
            if ($Etat.Jeton -and [string]::Equals($r.QueryString['jeton'],$Etat.Jeton,[StringComparison]::Ordinal)) {
                $Etat.Jeton = $null
                $valide = $true
            }
        } finally { [Threading.Monitor]::Exit($Etat) }
        if (!$valide) { Write-PsSqliteErreur 401 'Jeton invalide ou déjà utilisé.'; return }
        $rep.Headers['Referrer-Policy'] = 'no-referrer'
        $rep.Headers['Set-Cookie'] = "PSQL$($Etat.Port)=$($Etat.Cookie); Path=/; HttpOnly; SameSite=Strict"
        $rep.RedirectLocation = '/'
        Send-PsSqlite 303 ''
        return
    }
    if (![string]::Equals($r.Cookies["PSQL$($Etat.Port)"].Value,$Etat.Cookie,[StringComparison]::Ordinal)) {
        Write-PsSqliteErreur 401 'Ouvrez le lien affiché dans la console.'
        return
    }
    if ($methode -eq 'GET' -and $Etat.Fichiers.ContainsKey($route)) {
        $fichier = $Etat.Fichiers[$route]
        Send-PsSqlite 200 $fichier.Texte $fichier.Type
        return
    }
    $sessions = $Etat.Sessions
    $cle = "$methode $route"
    if ($cle -notin 'POST /api/arret','POST /api/presence') {
        $admise = $Etat.Cycle.Entrer()
        if (!$admise) { Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
    }
    if ($upload) {
        if ($r.ContentType -notmatch '^application/octet-stream(?:\s*;|$)') {
            Write-PsSqliteErreur 415 'Le format application/octet-stream est requis.'
            return
        }
        $s = $null
        if (!$sessions.TryGetValue([string]$r.QueryString['id'],[ref]$s)) {
            Write-PsSqliteErreur 404 'Session introuvable.'
            return
        }
        $fichier = $s.Televerser($r.InputStream,$r.ContentLength64,$Etat.TailleMaxTeleversement,$Etat.RacineTeleversements)
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte($fichier))
        return
    }
    if ($methode -eq 'POST') {
        if ($r.ContentType -notmatch '^application/json(?:\s*;|$)') {
            Write-PsSqliteErreur 415 'Le format JSON est requis.'
            return
        }
        $lecteur = [IO.StreamReader]::new($r.InputStream,[Text.UTF8Encoding]::new($false,$true),$false)
        try { $texte = $lecteur.ReadToEnd() } finally { $lecteur.Dispose() }
        $options = @{}
        if ($PSVersionTable.PSVersion -ge [version]'7.5') { $options.DateKind = 'String' }
        if (!$texte.TrimStart().StartsWith('{')) { throw 'Objet JSON attendu.' }
        $corps = ConvertFrom-Json -InputObject $texte @options
        if ($corps -isnot [PSCustomObject]) { throw 'Objet JSON attendu.' }
    }

    if ($cle -eq 'POST /api/presence') {
        $Etat.Cycle.Presence()
        Send-PsSqlite 200 '{}'
        return
    }
    if ($cle -eq 'POST /api/arret') {
        $motif = $Etat.Cycle.DemanderArret($sessions,$null)
        if ($motif) { Write-PsSqliteErreur 409 $motif; return }
        $arreter = $true
        Send-PsSqlite 200 '{}'
        return
    }
    if ($Etat.Routes.ContainsKey($cle)) {
        $null = & ([scriptblock]::Create($Etat.Routes[$cle]))
        return
    }
    switch ($cle) {
        'GET /api/capacites' { Send-PsSqlite 200 $Etat.Capacites }
        'GET /api/sessions' {
            $liste = [Collections.ArrayList]::new()
            foreach ($s in $sessions.Values) { [void]$liste.Add($s.Info()) }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($liste))
        }
        'GET /api/dossier' {
            $type = $r.QueryString['type']
            if ($null -eq $type) { $type = 'bases' }
            $parentSiFichier = $r.QueryString['parentSiFichier'] -eq '1'
            Send-PsSqlite 200 (Get-PsSqliteDossier $r.QueryString['chemin'] $type -ParentSiFichier:$parentSiFichier)
        }
        { $_ -in 'POST /api/ouvrir','POST /api/creer' } {
            $creer = $route -eq '/api/creer'
            if ($null -ne $corps.lectureSeule -and $corps.lectureSeule -isnot [bool]) { throw 'Mode de lecture invalide.' }
            $ro = $Etat.LectureSeule -or [bool]$corps.lectureSeule
            if ($creer -and $ro) { Write-PsSqliteErreur 403 'Création interdite en lecture seule.'; return }
            $s = [PsSqlite.Session]::new((Get-PsSqliteChemin $corps.chemin),$ro,$creer)
            [Threading.Monitor]::Enter($Etat)
            try {
                $arrete = $Etat.Arret.IsCancellationRequested
                if (!$arrete) { $sessions[$s.Id] = $s }
            } finally { [Threading.Monitor]::Exit($Etat) }
            if ($arrete) { $s.Dispose(); Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($s.Info()))
        }
        { $_ -in 'GET /api/schema','GET /api/schema/complements','GET /api/schema/objet','POST /api/fermer','POST /api/executer','POST /api/interrompre' } {
            $id = if ($methode -eq 'GET') { $r.QueryString['id'] } else { $corps.id }
            $s = $null
            if (!$id -or !$sessions.TryGetValue([string]$id,[ref]$s)) {
                Write-PsSqliteErreur 404 'Session introuvable.'
                return
            }
            switch ($route) {
                '/api/fermer' {
                    if ($sessions.TryRemove($id,[ref]$s)) { $s.Dispose() }
                    Send-PsSqlite 200 '{}'
                }
                '/api/schema' { Send-PsSqlite 200 $s.Schema() }
                '/api/schema/complements' { Send-PsSqlite 200 $s.SchemaComplements() }
                '/api/schema/objet' {
                    # Décodage UTF-8 explicite de l'URL brute : un nom accentué ne doit pas dépendre
                    # de la page de codes de HttpListener.
                    $nom = $r.QueryString['nom']
                    $brute = [string]$r.Url.Query
                    if ($brute) {
                        foreach ($paire in $brute.TrimStart('?').Split('&')) {
                            $kv = $paire.Split([char[]]'=',2)
                            if ($kv.Count -eq 2 -and $kv[0] -eq 'nom') { $nom = [Uri]::UnescapeDataString($kv[1]) }
                        }
                    }
                    Send-PsSqlite 200 $s.DetailObjet([string]$nom)
                }
                '/api/interrompre' { Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$s.Interrompre()})) }
                '/api/executer' {
                    $plafond = 1000
                    if ($null -ne $corps.plafond) {
                        if ($corps.plafond -isnot [long] -and $corps.plafond -isnot [int]) { throw 'Plafond entier attendu.' }
                        $plafond = [int]$corps.plafond
                    }
                    if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                    if ($null -ne $corps.valeurs -and $corps.valeurs -isnot [array]) { throw 'Tableau de valeurs attendu.' }
                    if ($null -ne $corps.noms -and $corps.noms -isnot [PSCustomObject]) { throw 'Objet de paramètres attendu.' }
                    $noms = [hashtable]::new([StringComparer]::Ordinal)
                    foreach ($p in $corps.noms.PSObject.Properties) {
                        if ($null -ne $p) { $noms[$p.Name] = $p.Value }
                    }
                    $json = $s.Executer($corps.sql,$noms,$corps.valeurs,$plafond)
                    Send-PsSqlite 200 $json
                }
            }
        }
        default { Write-PsSqliteErreur 404 'Route inconnue.' }
    }
} catch {
    $e = $_.Exception.GetBaseException()
    try {
        if ($e -is [PsSqlite.ErreurSql]) {
            Write-PsSqliteErreur 400 $e.Message $e.Position $e.Code
        } elseif ($e -is [PsSqlite.CorpsTropGrand]) {
            Write-PsSqliteErreur 413 $e.Message
        } else { Write-PsSqliteErreur 400 $e.Message }
    } catch { }
} finally {
    if ($admise) { $Etat.Cycle.Sortir() }
    try { $rep.Close() } catch { }
    # La boucle d'écoute peut maintenant libérer le préfixe HTTP.
    if ($arreter) { $Etat.Arret.Cancel() }
}
