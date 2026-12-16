Register-PsSqliteRoute POST '/api/modules/edition-donnees' {
    $s = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }
    if ($corps.table -isnot [string] -or $corps.action -isnot [string]) { throw 'Table et opération attendues.' }
    if ($corps.action -cnotin 'lire','recharger' -and ($Etat.LectureSeule -or $s.LectureSeule)) {
        Write-PsSqliteErreur 403 'Base ouverte en lecture seule.'
        return
    }
    $plafond = 200
    if ($null -ne $corps.plafond) {
        if ($corps.plafond -isnot [int] -and $corps.plafond -isnot [long]) { throw 'Plafond entier attendu.' }
        $plafond = [int]$corps.plafond
    }
    if ($corps.action -cne 'lire' -and $corps.version -isnot [long] -and $corps.version -isnot [int]) {
        throw 'Version du schéma attendue.'
    }
    foreach ($champ in 'origine','saisies') {
        if ($null -eq $corps.$champ) { continue }
        if ($corps.$champ -isnot [array]) { throw 'Tableau de cellules attendu.' }
        foreach ($valeur in $corps.$champ) {
            if ($valeur -isnot [string]) { throw 'Cellule invalide.' }
        }
    }
    $json = $s.EditerDonnees($corps.table,$corps.action,$plafond,[long]$corps.version,$corps.origine,$corps.saisies)
    Send-PsSqlite 200 $json
}
