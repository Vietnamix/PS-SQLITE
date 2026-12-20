foreach ($operation in 'charger','valider','appliquer') {
    $cheminModule = "/api/modules/concepteur-table/$operation"
    Register-PsSqliteRoute POST $cheminModule {
        $op = $r.Url.AbsolutePath.Split('/')[-1]
        $sessionTable = $null
        if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$sessionTable)) {
            Write-PsSqliteErreur 404 'Base introuvable.'
            return
        }
        if ($op -eq 'appliquer') {
            if ($sessionTable.LectureSeule -or $Etat.LectureSeule) {
                Write-PsSqliteErreur 403 'Impossible de modifier la base en lecture seule.'
                return
            }
            if ($corps.confirme -isnot [bool] -or !$corps.confirme) { throw 'Confirmation explicite requise.' }
        }
        foreach ($champ in 'schema','table','ancienSql','sql') {
            if ($null -ne $corps.$champ -and $corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
        }
        $schemaTable = if ($null -eq $corps.schema) { 'main' } else { $corps.schema }
        $table = if ($null -eq $corps.table) { [NullString]::Value } else { $corps.table }
        $sources = $null
        if ($null -ne $corps.sources) {
            if ($corps.sources -isnot [array]) { throw 'Tableau des sources attendu.' }
            foreach ($nom in $corps.sources) {
                if ($null -ne $nom -and ($nom -isnot [string] -or !$nom)) { throw 'Source invalide.' }
            }
            $sources = [string[]]$corps.sources
        }
        Send-PsSqlite 200 $sessionTable.ConcevoirTable($op,$schemaTable,$table,$corps.ancienSql,$corps.sql,$sources,($op -eq 'appliquer'))
    }
}
