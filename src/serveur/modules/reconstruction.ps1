foreach ($operation in 'plan','executer','interrompre') {
    Register-PsSqliteRoute POST "/api/modules/reconstruction/$operation" {
        $actionReconstruction = $r.Url.AbsolutePath.Split('/')[-1]
        if ($actionReconstruction -eq 'interrompre') {
            if ($corps.travail -isnot [string]) { throw 'Identifiant de travail attendu.' }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=[PsSqlite.ReconstructionTable]::Interrompre($corps.travail)}))
            return
        }
        $sessionReconstruction = $null
        if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$sessionReconstruction)) {
            Write-PsSqliteErreur 404 'Base introuvable.'
            return
        }
        $appliquer = $actionReconstruction -eq 'executer'
        if ($appliquer -and ($Etat.LectureSeule -or $sessionReconstruction.LectureSeule)) {
            Write-PsSqliteErreur 403 'Base en lecture seule.'
            return
        }
        foreach ($champ in 'table','corps') {
            if ($corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
        }
        foreach ($champ in 'schema','nouveauNom','travail') {
            if ($null -ne $corps.$champ -and $corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
        }
        foreach ($champ in 'confirme','sansCopie') {
            if ($null -ne $corps.$champ -and $corps.$champ -isnot [bool]) { throw "Booléen attendu pour $champ." }
        }
        $demande = [PsSqlite.ReconstructionTable]::new()
        $demande.Table = $corps.table
        $demande.Corps = $corps.corps
        if ($null -ne $corps.schema) { $demande.Schema = $corps.schema }
        if ($null -ne $corps.nouveauNom) { $demande.NouveauNom = $corps.nouveauNom }
        if ($null -ne $corps.travail) { $demande.Travail = $corps.travail }
        $demande.Confirme = [bool]$corps.confirme
        $demande.SansCopie = [bool]$corps.sansCopie
        if ($corps.colonnes -isnot [array]) { throw 'Tableau de colonnes attendu.' }
        foreach ($colonne in $corps.colonnes) {
            if ($colonne -isnot [PSCustomObject] -or $colonne.cible -isnot [string] -or
                !$colonne.PSObject.Properties['source']) { throw 'Chaque colonne attend une cible et une source.' }
            if ($null -eq $colonne.source) { $demande.Ajouter($colonne.cible,[NullString]::Value) }
            elseif ($colonne.source -is [string]) { $demande.Ajouter($colonne.cible,$colonne.source) }
            else { throw 'Nom de colonne source ou null attendu.' }
        }
        $resultat = $sessionReconstruction.LancerReconstruction($demande,$appliquer).GetAwaiter().GetResult()
        Send-PsSqlite $demande.Statut $resultat
    }
}
