Register-PsSqliteRoute POST '/api/modules/proprietes/objet' {
    $baseProprietes = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseProprietes)) {
        Write-PsSqliteErreur 404 'Base introuvable.'
        return
    }
    foreach ($champ in 'type','nom') {
        if ($corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
    }
    # Lectures courtes sur la connexion de la base, par sa file de travaux.
    Send-PsSqlite 200 $baseProprietes.ProprietesObjet($corps.type,$corps.nom)
}

Register-PsSqliteRoute POST '/api/modules/proprietes/base' {
    $baseProprietes = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseProprietes)) {
        Write-PsSqliteErreur 404 'Base introuvable.'
        return
    }
    Send-PsSqlite 200 $baseProprietes.ProprietesBase()
}

Register-PsSqliteRoute POST '/api/modules/proprietes/mesurer' {
    $baseProprietes = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseProprietes)) {
        Write-PsSqliteErreur 404 'Base introuvable.'
        return
    }
    foreach ($champ in 'type','nom','mesure') {
        if ($corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
    }
    if ($corps.mesure -cnotin 'lignes','taille') { throw 'Mesure attendue : lignes ou taille.' }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw 'Identifiant de mesure invalide.' }
    # Connexion enfant ouverte pour la mesure : l'explorateur reste disponible pendant le comptage.
    Send-PsSqlite 200 $baseProprietes.MesurerPropriete($corps.mesure,$corps.type,$corps.nom,$travail)
}

Register-PsSqliteRoute POST '/api/modules/proprietes/interrompre' {
    Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=[PsSqlite.Proprietes]::Interrompre([string]$corps.travail)}))
}
