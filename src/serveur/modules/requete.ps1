foreach ($operation in 'ouvrir','executer','etat','interrompre','fermer') {
    Register-PsSqliteRoute POST "/api/modules/requete/$operation" {
        $baseRequete = $null
        if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseRequete)) {
            Write-PsSqliteErreur 404 'Base introuvable.'
            return
        }
        $actionRequete = $r.Url.AbsolutePath.Split('/')[-1]
        if ($actionRequete -eq 'ouvrir') {
            $onglet = $baseRequete.OuvrirRequete()
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($onglet.Info()))
            return
        }
        $onglet = $baseRequete.TrouverRequete([string]$corps.onglet)
        if (!$onglet) { Write-PsSqliteErreur 404 'Onglet introuvable.'; return }
        switch ($actionRequete) {
            'fermer' {
                $baseRequete.FermerRequete($onglet.Id)
                Send-PsSqlite 200 '{}'
            }
            'interrompre' { Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$onglet.Interrompre()})) }
            'etat' { Send-PsSqlite 200 $onglet.EtatRequete() }
            'executer' {
                if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                foreach ($champ in 'debut','fin','plafond') {
                    $v = $corps.$champ
                    if ($null -ne $v -and $v -isnot [long] -and $v -isnot [int]) { throw "Entier attendu pour $champ." }
                }
                if ($null -ne $corps.courante -and $corps.courante -isnot [bool]) { throw "Mode d’exécution invalide." }
                $plafond = if ($null -eq $corps.plafond) { 1000 } else { [int]$corps.plafond }
                $fin = if ($null -eq $corps.fin) { [int]$corps.debut } else { [int]$corps.fin }
                $travail = $onglet.LancerRequete($corps.sql,[int]$corps.debut,$fin,[bool]$corps.courante,$plafond)
                Send-PsSqlite 200 $travail.GetAwaiter().GetResult()
            }
        }
    }
}
