Register-PsSqliteRoute POST '/api/modules/recherche' {
    # Lecture seule stricte : la route ne lit que sqlite_master et les colonnes, et reste permise avec -LectureSeule.
    $baseRecherche = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseRecherche)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    if ($corps.texte -isnot [string]) { throw 'Texte à rechercher attendu.' }
    foreach ($champ in 'casse','accents','motEntier','expression') {
        if ($null -ne $corps.$champ -and $corps.$champ -isnot [bool]) { throw "Booléen attendu pour $champ." }
    }
    $listes = @{}
    foreach ($champ in 'types','lieux') {
        $valeur = $corps.$champ
        if ($null -eq $valeur) { $listes[$champ] = $null; continue }
        if ($valeur -isnot [array]) { throw "Tableau attendu pour $champ." }
        foreach ($element in $valeur) {
            if ($element -isnot [string]) { throw "Chaînes attendues dans $champ." }
        }
        $listes[$champ] = [string[]]$valeur
    }
    $json = $baseRecherche.RechercherSchema($corps.texte,[bool]$corps.casse,[bool]$corps.accents,
        [bool]$corps.motEntier,[bool]$corps.expression,$listes.types,$listes.lieux)
    Send-PsSqlite 200 $json
}
