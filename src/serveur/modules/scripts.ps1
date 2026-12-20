Register-PsSqliteRoute GET '/api/modules/scripts/objets' {
    $baseScripts = $null
    if (!$Etat.Sessions.TryGetValue([string]$r.QueryString['id'],[ref]$baseScripts)) {
        Write-PsSqliteErreur 404 'Base introuvable.'
        return
    }
    # Connexion dédiée en lecture seule : la session reste libre pour la fenêtre SQL.
    Send-PsSqlite 200 ([PsSqlite.Scripts]::Objets($baseScripts.Chemin))
}

Register-PsSqliteRoute POST '/api/modules/scripts/generer' {
    $baseScripts = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseScripts)) {
        Write-PsSqliteErreur 404 'Base introuvable.'
        return
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}\z') { throw 'Identifiant de génération invalide.' }
    foreach ($champ in 'schema','donnees','transaction','clesEtrangeres','sequence','remplacer') {
        if ($null -ne $corps.$champ -and $corps.$champ -isnot [bool]) { throw "Booléen attendu pour $champ." }
    }
    $options = [PsSqlite.OptionsScript]::new()
    if ($null -ne $corps.schema) { $options.Schema = $corps.schema }
    if ($null -ne $corps.donnees) { $options.Donnees = $corps.donnees }
    if ($null -ne $corps.transaction) { $options.Transaction = $corps.transaction }
    if ($null -ne $corps.clesEtrangeres) { $options.ClesEtrangeresOff = $corps.clesEtrangeres }
    if ($null -ne $corps.sequence) { $options.Sequence = $corps.sequence }
    if ($null -ne $corps.existants) {
        if ($corps.existants -isnot [string]) { throw 'Traitement des objets existants inconnu.' }
        $options.Existants = $corps.existants
    }
    if ($null -ne $corps.lignesParInsert) {
        if ($corps.lignesParInsert -isnot [int] -and $corps.lignesParInsert -isnot [long]) {
            throw 'Nombre entier attendu pour lignesParInsert.'
        }
        # Valeur ramenée juste hors bornes si besoin : Valider donne alors le message des limites.
        $plafond = [long][PsSqlite.Scripts]::LignesParInsertMax + 1
        $options.LignesParInsert = [int][Math]::Max([long]0,[Math]::Min([long]$corps.lignesParInsert,$plafond))
    }
    foreach ($champ in 'tables','vues','index','declencheurs') {
        $valeur = $corps.$champ
        $noms = [Collections.Generic.List[string]]::new()
        if ($null -ne $valeur) {
            if ($valeur -isnot [array]) { throw "Liste de noms attendue pour $champ." }
            foreach ($nom in $valeur) {
                if ($nom -isnot [string]) { throw "Liste de noms attendue pour $champ." }
                $noms.Add($nom)
            }
        }
        switch ($champ) {
            'tables' { $options.Tables = $noms.ToArray() }
            'vues' { $options.Vues = $noms.ToArray() }
            'index' { $options.Index = $noms.ToArray() }
            'declencheurs' { $options.Declencheurs = $noms.ToArray() }
        }
    }
    [PsSqlite.Scripts]::Valider($options)

    # Sans chemin, le texte du script part dans le flux pour l’aperçu.
    $destination = $null
    if ($null -ne $corps.chemin) {
        if ($corps.chemin -isnot [string]) { throw 'Chemin de destination attendu.' }
        $destination = Get-PsSqliteChemin $corps.chemin
        if ([IO.Path]::GetExtension($destination) -ne '.sql') { throw "Le script s’enregistre dans un fichier .sql." }
        if ([IO.Path]::GetFileName($destination) -match '^(con|prn|aux|nul|com[1-9]|lpt[1-9]) *\.') {
            throw 'Ce nom de fichier est réservé par Windows.'
        }
        foreach ($sessionOuverte in $Etat.Sessions.Values) {
            foreach ($annexe in '','-wal','-shm','-journal') {
                if ([string]::Equals($destination,$sessionOuverte.Chemin+$annexe,[StringComparison]::OrdinalIgnoreCase)) {
                    throw "La destination ne peut être ni la base elle-même ni une autre base ouverte ni l’un de leurs fichiers annexes."
                }
            }
        }
        $dossierScript = [IO.Path]::GetDirectoryName($destination)
        if (![IO.Directory]::Exists($dossierScript)) { throw "Dossier introuvable : $dossierScript" }
        if ([IO.Directory]::Exists($destination)) { throw 'La destination désigne un dossier.' }
        if ([IO.File]::Exists($destination) -and !$corps.remplacer) {
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{confirmer=$true; chemin=$destination}))
            return
        }
    }

    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    $flux = $rep.OutputStream
    try {
        $bilan = [PsSqlite.Scripts]::Generer($baseScripts.Chemin,$options,$travail,$destination,[bool]$corps.remplacer,$flux)
        $bilan['fin'] = $true
        $bilan['messages'] = @()
        [PsSqlite.Scripts]::Ecrire($flux,$bilan)
    } catch {
        # Le paquet final porte « messages », comme le bilan d’une requête : le client le reconnaît ainsi.
        $e = $_.Exception.GetBaseException()
        $paquet = @{messages=@(); erreur=$e.Message; interrompue=($e -is [OperationCanceledException])}
        if ($e -is [PsSqlite.ScriptTropGrand]) { $paquet.tropGrand = $true }
        try { [PsSqlite.Scripts]::Ecrire($flux,$paquet) } catch { }
    }
}

Register-PsSqliteRoute POST '/api/modules/scripts/interrompre' {
    Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=[PsSqlite.Scripts]::Interrompre([string]$corps.travail)}))
}
