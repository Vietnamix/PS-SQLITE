foreach ($operation in 'ouvrir','executer','etat','interrompre','fermer','lire-fichier','enregistrer','vue','objet','plan','suite','fermer-curseur') {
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
        if ($actionRequete -eq 'objet') {
            foreach ($champ in 'type','nom','action') {
                if ($corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
            }
            foreach ($champ in 'argument','accord') {
                if ($null -ne $corps.$champ -and $corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
            }
            if ($baseRequete.LectureSeule -and $corps.action -cnotin 'script','definition','tester') {
                Write-PsSqliteErreur 403 'Base en lecture seule.'
                return
            }
            Send-PsSqlite 200 $baseRequete.ObjetRequete($corps.action,$corps.type,$corps.nom,$corps.argument,$corps.accord)
            return
        }
        if ($actionRequete -eq 'vue') {
            if ($baseRequete.LectureSeule) { Write-PsSqliteErreur 403 'Base en lecture seule.'; return }
            if ($corps.nom -isnot [string]) { throw 'Nom de vue attendu.' }
            $version = $corps.version
            if ($null -ne $version -and $version -isnot [long] -and $version -isnot [int]) { throw 'Version invalide.' }
            if ($null -ne $corps.ancien) {
                if ($corps.ancien -isnot [string] -or !$corps.ancien) { throw 'Nom de vue attendu.' }
                Send-PsSqlite 200 $baseRequete.ModifierVue($corps.nom,$corps.ancien,'',$version)
            } else {
                if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                Send-PsSqlite 200 $baseRequete.ModifierVue($corps.nom,[NullString]::Value,$corps.sql,$version)
            }
            return
        }
        $onglet = $baseRequete.TrouverRequete([string]$corps.onglet)
        if (!$onglet) { Write-PsSqliteErreur 404 'Onglet introuvable.'; return }
        switch ($actionRequete) {
            'lire-fichier' {
                Send-PsSqlite 200 ([PsSqlite.RequeteFichiers]::Lire((Get-PsSqliteChemin $corps.chemin)))
            }
            'enregistrer' {
                if ($corps.texte -isnot [string]) { throw 'Texte attendu.' }
                if ($null -ne $corps.remplacer -and $corps.remplacer -isnot [bool]) { throw 'Confirmation invalide.' }
                Send-PsSqlite 200 ([PsSqlite.RequeteFichiers]::Ecrire((Get-PsSqliteChemin $corps.chemin),$corps.texte,[bool]$corps.remplacer))
            }
            'fermer' {
                $baseRequete.FermerRequete($onglet.Id)
                Send-PsSqlite 200 '{}'
            }
            'interrompre' { Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$onglet.Interrompre()})) }
            'etat' { Send-PsSqlite 200 $onglet.EtatRequete() }
            'fermer-curseur' { Send-PsSqlite 200 $onglet.FermerCurseur() }
            'suite' {
                # F-101 : lignes suivantes du curseur gardé, en flux NDJSON comme l’exécution.
                $nombre = $corps.nombre
                if ($nombre -isnot [long] -and $nombre -isnot [int]) { throw 'Entier attendu pour nombre.' }
                if ($nombre -lt 1 -or $nombre -gt 100000) { throw 'Nombre de lignes hors limites (1 à 100 000).' }
                $rep.StatusCode = 200
                $rep.ContentType = 'application/x-ndjson; charset=utf-8'
                $rep.SendChunked = $true
                try { $onglet.DiffuserSuite([int]$nombre,$rep.OutputStream) }
                catch { $rep.SendChunked = $false; throw }
            }
            'plan' {
                # Plan estimé : EXPLAIN QUERY PLAN sur la connexion de l’onglet, sans exécution ni historique.
                if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                Send-PsSqlite 200 $onglet.PlanEstime($corps.sql)
            }
            'executer' {
                if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                foreach ($champ in 'debut','fin','plafond') {
                    $v = $corps.$champ
                    if ($null -ne $v -and $v -isnot [long] -and $v -isnot [int]) { throw "Entier attendu pour $champ." }
                }
                if ($null -ne $corps.courante -and $corps.courante -isnot [bool]) { throw "Mode d’exécution invalide." }
                $plafond = if ($null -eq $corps.plafond) { 1000 } else { [int]$corps.plafond }
                $fin = if ($null -eq $corps.fin) { [int]$corps.debut } else { [int]$corps.fin }
                if ($null -ne $corps.flux -and $corps.flux -isnot [bool]) { throw 'Mode de lecture invalide.' }
                if ($corps.flux) {
                    if ($null -eq $corps.plafond) { $plafond = 0 }
                    elseif ($plafond -lt 1 -or $plafond -gt 100000) { throw 'Plafond hors limites.' }
                    $debut = [int]$corps.debut
                    if (!$corps.courante) {
                        # En flux, le client envoie uniquement le fragment et ses coordonnées d’origine.
                        if ($fin -ne $debut -and ($debut -lt 0 -or ($fin-$debut) -ne $corps.sql.Length)) { throw 'Sélection invalide.' }
                        $debut = $fin = 0
                    }
                    $rep.StatusCode = 200
                    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
                    $rep.SendChunked = $true
                    try { $onglet.DiffuserRequete($corps.sql,$debut,$fin,[bool]$corps.courante,$plafond,$rep.OutputStream) }
                    catch { $rep.SendChunked = $false; throw }
                    return
                }
                $travail = $onglet.LancerRequete($corps.sql,[int]$corps.debut,$fin,[bool]$corps.courante,$plafond)
                Send-PsSqlite 200 $travail.GetAwaiter().GetResult()
            }
        }
    }
}
