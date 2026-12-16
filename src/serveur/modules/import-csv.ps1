$traitement = {
    $id = if ($methode -eq 'GET') { $r.QueryString['id'] } else { $corps.id }
    $s = $null
    if (!$id -or !$Etat.Sessions.TryGetValue([string]$id,[ref]$s)) {
        Write-PsSqliteErreur 404 'Session introuvable.'
        return
    }

    $operation = $route.Substring('/api/modules/import-csv/'.Length)
    if ($operation -in 'progression','annuler','rejets') {
        $numero = if ($methode -eq 'GET') { $r.QueryString['travail'] } else { $corps.travail }
        $travail = $s.TrouverImportCsv([string]$numero)
        if (!$travail) { Write-PsSqliteErreur 404 'Import introuvable.'; return }
        if ($operation -eq 'annuler') {
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{annulation=$travail.Annuler()}))
        } elseif ($operation -eq 'progression') {
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($travail.Bilan()))
        } else {
            $flux = $travail.OuvrirRejets()
            if (!$flux) { Write-PsSqliteErreur 404 'Fichier de rejets indisponible.'; return }
            try {
                $rep.StatusCode = 200
                $rep.ContentType = 'text/csv; charset=utf-8'
                $rep.Headers['Content-Disposition'] = 'attachment; filename="rejets-import-csv.csv"'
                $rep.ContentLength64 = $flux.Length
                $flux.CopyTo($rep.OutputStream)
            } finally { $flux.Dispose() }
        }
        return
    }

    if ($operation -eq 'tables') { Send-PsSqlite 200 ($s.DestinationsCsv()); return }
    if ($operation -eq 'colonnes') { Send-PsSqlite 200 ($s.ColonnesDestinationCsv($r.QueryString['table'])); return }
    if ($operation -eq 'demarrer' -and ($Etat.LectureSeule -or $s.LectureSeule)) {
        Write-PsSqliteErreur 403 "L’import exige une base ouverte en écriture."
        return
    }

    $chemin = if ($corps.chemin) { Get-PsSqliteChemin $corps.chemin }
    $options = @{}
    if ($null -ne $corps.options) {
        if ($corps.options -isnot [PSCustomObject]) { throw 'Les options CSV doivent former un objet JSON.' }
        foreach ($p in $corps.options.PSObject.Properties) { $options[$p.Name] = $p.Value }
    }
    switch ($operation) {
        'apercu' { Send-PsSqlite 200 ($s.ApercuCsv($chemin,$corps.televersement,$corps.nom,$options)) }
        'plan' { Send-PsSqlite 200 ($s.PlanImportCsv($chemin,$corps.televersement,$options)) }
        'demarrer' {
            $travail = $s.DemarrerImportCsv($chemin,$corps.televersement,$options,$Etat.RacineTeleversements)
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($travail.Bilan()))
        }
    }
}

foreach ($nom in 'tables','colonnes','progression','rejets') {
    Register-PsSqliteRoute GET "/api/modules/import-csv/$nom" $traitement
}
foreach ($nom in 'apercu','plan','demarrer','annuler') {
    Register-PsSqliteRoute POST "/api/modules/import-csv/$nom" $traitement
}