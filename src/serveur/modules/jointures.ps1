Register-PsSqliteRoute GET '/api/modules/jointures/capacites' {
    Send-PsSqlite 200 ([PsSqlite.Connexion]::CapacitesJointures())
}

Register-PsSqliteRoute POST '/api/modules/jointures/compter' {
    $s = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    if ($corps.jeton -isnot [string]) { throw 'Identifiant de comptage attendu.' }
    if ($corps.arreter -is [bool] -and $corps.arreter) {
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$s.ArreterComptageJointures($corps.jeton)}))
        return
    }
    if ($corps.paires -isnot [array] -or !$corps.paires.Count) { throw 'Paires de colonnes attendues.' }
    foreach ($element in @($corps) + $corps.paires) {
        if ($element.gauche -isnot [string] -or $element.droite -isnot [string]) {
            throw 'Noms des tables ou colonnes invalides.'
        }
    }
    $tache = $s.LancerComptageJointures($corps.jeton,$corps.gauche,$corps.droite,
        [string[]]$corps.paires.gauche,[string[]]$corps.paires.droite)
    Send-PsSqlite 200 ($tache.GetAwaiter().GetResult())
}

Register-PsSqliteRoute POST '/api/modules/jointures/export' {
    $s = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
    if ($null -ne $corps.valeurs -and $corps.valeurs -isnot [array]) { throw 'Tableau de valeurs attendu.' }
    $separateur = ';'
    $bom = $true
    $encodage = 'utf8'
    if ($null -ne $corps.separateur) {
        if ($corps.separateur -isnot [string]) { throw 'Séparateur CSV attendu.' }
        $separateur = $corps.separateur
    }
    if ($null -ne $corps.bom) {
        if ($corps.bom -isnot [bool]) { throw 'Option BOM booléenne attendue.' }
        $bom = $corps.bom
    }
    if ($null -ne $corps.encodage) {
        if ($corps.encodage -isnot [string]) { throw 'Encodage CSV attendu.' }
        $encodage = $corps.encodage
    }
    $ticket = $s.PreparerExportJointures($corps.sql,$corps.valeurs,$separateur,$bom,$encodage)
    Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{ticket=$ticket}))
}

Register-PsSqliteRoute GET '/api/modules/jointures/export' {
    $s = $null
    if (!$Etat.Sessions.TryGetValue([string]$r.QueryString['id'],[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    $export = $s.RetirerExportJointures($r.QueryString['ticket'])
    if (!$export) { Write-PsSqliteErreur 404 'Téléchargement introuvable ou expiré.'; return }

    $rep.StatusCode = 200
    $rep.ContentType = "text/csv; charset=$($export.JeuCaracteres)"
    $rep.Headers['Content-Disposition'] = 'attachment; filename="resultats.csv"'
    $rep.SendChunked = $true
    try {
        $s.EcrireExportJointures($export,$rep.OutputStream)
    } catch {
        if ($export.Commence) {
            $rep.Abort()
            return
        }
        $rep.Headers.Remove('Content-Disposition')
        $rep.SendChunked = $false
        throw
    }
}

Register-PsSqliteRoute POST '/api/modules/jointures/vue' {
    $s = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    if ($Etat.LectureSeule -or $s.LectureSeule) {
        Write-PsSqliteErreur 403 'Création de vue interdite en lecture seule.'
        return
    }
    if ($corps.confirmation -isnot [bool] -or !$corps.confirmation) {
        throw 'Confirmez la création de la vue.'
    }
    if ($corps.sql -isnot [string] -or $corps.nom -isnot [string]) { throw 'Nom et texte SQL attendus.' }
    if ($null -ne $corps.valeurs -and $corps.valeurs -isnot [array]) { throw 'Tableau de valeurs attendu.' }
    Send-PsSqlite 200 ($s.EnregistrerVueJointures($corps.nom,$corps.sql,$corps.valeurs))
}

Register-PsSqliteRoute POST '/api/modules/jointures/apercu' {
    $s = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    foreach ($option in 'flux','arreter') {
        if ($null -ne $corps.$option -and $corps.$option -isnot [bool]) { throw "Option booléenne attendue pour $option." }
    }
    $jeton = [guid]::Empty
    if (($corps.flux -or $corps.arreter) -and
        ($corps.jeton -isnot [string] -or ![guid]::TryParseExact($corps.jeton,'D',[ref]$jeton))) {
        throw "Identifiant d’aperçu invalide."
    }
    if ($corps.arreter) {
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$s.ArreterApercuJointures($jeton)}))
        return
    }
    if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
    if ($null -ne $corps.valeurs -and $corps.valeurs -isnot [array]) { throw 'Tableau de valeurs attendu.' }
    $plafond = 1000
    if ($null -ne $corps.plafond) {
        if ($corps.plafond -isnot [int] -and $corps.plafond -isnot [long]) { throw 'Plafond entier attendu.' }
        $plafond = [int]$corps.plafond
    }
    if ($corps.flux) {
        if ($null -eq $corps.plafond) { $plafond = 0 }
        elseif ($plafond -lt 1 -or $plafond -gt 100000) { throw 'Plafond hors limites.' }
        $rep.StatusCode = 200
        $rep.ContentType = 'application/x-ndjson; charset=utf-8'
        $rep.SendChunked = $true
        try { $s.DiffuserApercuJointures($jeton,$corps.sql,$corps.valeurs,$plafond,$rep.OutputStream) }
        catch { $rep.SendChunked = $false; throw }
        return
    }
    Send-PsSqlite 200 ($s.ApercuJointures($corps.sql,$corps.valeurs,$plafond))
}
