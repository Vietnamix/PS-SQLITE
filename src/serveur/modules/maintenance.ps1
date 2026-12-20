# Maintenance de la base (docs\MAINTENANCE.md) : état, intégrité, statistiques et index, compactage,
# point de contrôle WAL. Les opérations répondent en flux NDJSON, sur une connexion dédiée.

Register-PsSqliteRoute POST '/api/modules/maintenance/etat' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    $motif = [PsSqlite.Maintenance]::MotifTransaction($Etat.Sessions.Values,$base.Chemin)
    Send-PsSqlite 200 ([PsSqlite.Maintenance]::Etat($base.Chemin,($base.LectureSeule -or $Etat.LectureSeule),$motif))
}

# Contrôles d'intégrité : permis en lecture seule, sur une connexion ouverte en lecture seule.
Register-PsSqliteRoute POST '/api/modules/maintenance/integrite' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw "Identifiant d’opération invalide." }
    $controle = $corps.controle
    if ($controle -isnot [string] -or $controle -cnotin 'quick_check','integrity_check','foreign_key_check') {
        throw 'Contrôle attendu : quick_check, integrity_check ou foreign_key_check.'
    }
    $maximum = 100
    if ($null -ne $corps.maximum) {
        if (($corps.maximum -isnot [int] -and $corps.maximum -isnot [long]) -or $corps.maximum -lt 1 -or
            $corps.maximum -gt [PsSqlite.Maintenance]::MaximumErreurs) {
            throw "Nombre maximal d’erreurs attendu : entier de 1 à 10 000."
        }
        $maximum = [int]$corps.maximum
    }
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    [PsSqlite.Maintenance]::Integrite($base.Chemin,$controle,$maximum,$travail,$rep.OutputStream,$Etat.Arret.Token)
}

# ANALYZE, PRAGMA optimize, REINDEX : toute la base, ou une table ou un index (F-070).
Register-PsSqliteRoute POST '/api/modules/maintenance/statistiques' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    if ($base.LectureSeule -or $Etat.LectureSeule) {
        Write-PsSqliteErreur 403 "Base ouverte en lecture seule : seuls les contrôles d’intégrité sont permis."
        return
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw "Identifiant d’opération invalide." }
    $action = $corps.action
    if ($action -isnot [string] -or $action -cnotin 'analyze','optimize','reindex') { throw 'Action attendue : analyze, optimize ou reindex.' }
    $nom = $type = ''
    if ($null -ne $corps.nom -or $null -ne $corps.type) {
        if ($corps.nom -isnot [string] -or !$corps.nom -or $corps.nom.Contains([string][char]0)) { throw "Nom d’objet attendu." }
        if ($corps.type -isnot [string] -or $corps.type -cnotin 'table','index') { throw "Type d’objet attendu : table ou index." }
        if ($action -eq 'optimize') { throw 'PRAGMA optimize porte sur toute la base.' }
        $nom = $corps.nom
        $type = $corps.type
    }
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    [PsSqlite.Maintenance]::Statistiques($base.Chemin,$action,$type,$nom,$travail,$rep.OutputStream,$Etat.Arret.Token)
}

# VACUUM : accord explicite exigé ; refusé si une transaction est ouverte sur la base dans la page.
Register-PsSqliteRoute POST '/api/modules/maintenance/vacuum' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    if ($base.LectureSeule -or $Etat.LectureSeule) {
        Write-PsSqliteErreur 403 "Base ouverte en lecture seule : seuls les contrôles d’intégrité sont permis."
        return
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw "Identifiant d’opération invalide." }
    if ($corps.accord -isnot [bool] -or !$corps.accord) { throw "Le VACUUM demande l’accord explicite de l’utilisateur (accord:true)." }
    $autoVacuum = ''
    if ($null -ne $corps.autoVacuum) {
        if ($corps.autoVacuum -isnot [string] -or $corps.autoVacuum -cnotin 'none','full','incremental') {
            throw 'auto_vacuum attendu : none, full ou incremental.'
        }
        $autoVacuum = $corps.autoVacuum
    }
    $motif = [PsSqlite.Maintenance]::MotifTransaction($Etat.Sessions.Values,$base.Chemin)
    if ($motif) { Write-PsSqliteErreur 409 $motif; return }
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    [PsSqlite.Maintenance]::Vacuum($base.Chemin,$autoVacuum,$travail,$rep.OutputStream,$Etat.Arret.Token)
}

# VACUUM INTO : mêmes contrôles de destination que la sauvegarde ; remplacement après confirmation.
Register-PsSqliteRoute POST '/api/modules/maintenance/vacuum-into' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    if ($base.LectureSeule -or $Etat.LectureSeule) {
        Write-PsSqliteErreur 403 "Base ouverte en lecture seule : seuls les contrôles d’intégrité sont permis."
        return
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw "Identifiant d’opération invalide." }
    $motif = [PsSqlite.Maintenance]::MotifVacuumInto()
    if ($motif) { throw $motif }
    if ($corps.chemin -isnot [string]) { throw 'Chemin de destination attendu.' }
    if ($null -ne $corps.remplacer -and $corps.remplacer -isnot [bool]) { throw 'Booléen attendu pour remplacer.' }
    $destination = Get-PsSqliteChemin $corps.chemin
    $extension = [IO.Path]::GetExtension($destination).ToLowerInvariant()
    if ($extension -notin '.sqlite','.sqlite3','.db','.db3','.bak') { throw 'Extension attendue : .sqlite, .sqlite3, .db, .db3 ou .bak.' }
    $source = $base.Chemin
    foreach ($annexe in '','-wal','-shm','-journal') {
        if ([string]::Equals($destination,$source+$annexe,[StringComparison]::OrdinalIgnoreCase)) {
            throw "La destination ne peut être ni la base elle-même ni l’un de ses fichiers annexes."
        }
    }
    $dossier = [IO.Path]::GetDirectoryName($destination)
    if (![IO.Directory]::Exists($dossier)) { throw "Dossier introuvable : $dossier" }
    if ([IO.Directory]::Exists($destination)) { throw 'La destination désigne un dossier.' }
    if ([IO.File]::Exists($destination) -and !$corps.remplacer) {
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{confirmer=$true; chemin=$destination}))
        return
    }
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    [PsSqlite.Maintenance]::VacuumInto($source,$destination,[bool]$corps.remplacer,$travail,$rep.OutputStream,$Etat.Arret.Token)
}

# PRAGMA incremental_vacuum(N) : seulement si auto_vacuum vaut INCREMENTAL ; 0 libère toutes les pages libres.
Register-PsSqliteRoute POST '/api/modules/maintenance/vacuum-incremental' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    if ($base.LectureSeule -or $Etat.LectureSeule) {
        Write-PsSqliteErreur 403 "Base ouverte en lecture seule : seuls les contrôles d’intégrité sont permis."
        return
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw "Identifiant d’opération invalide." }
    $pages = 0L
    if ($null -ne $corps.pages) {
        if (($corps.pages -isnot [int] -and $corps.pages -isnot [long]) -or $corps.pages -lt 0 -or $corps.pages -gt [int]::MaxValue) {
            throw 'Nombre de pages attendu : entier positif ou nul (0 libère toutes les pages libres).'
        }
        $pages = [long]$corps.pages
    }
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    [PsSqlite.Maintenance]::VacuumIncremental($base.Chemin,$pages,$travail,$rep.OutputStream,$Etat.Arret.Token)
}

# PRAGMA wal_checkpoint(PASSIVE | FULL | RESTART | TRUNCATE) sur une base en WAL.
Register-PsSqliteRoute POST '/api/modules/maintenance/checkpoint' {
    $base = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$base)) { Write-PsSqliteErreur 404 'Base introuvable.'; return }
    if ($base.LectureSeule -or $Etat.LectureSeule) {
        Write-PsSqliteErreur 403 "Base ouverte en lecture seule : seuls les contrôles d’intégrité sont permis."
        return
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw "Identifiant d’opération invalide." }
    $mode = $corps.mode
    if ($mode -isnot [string] -or $mode -cnotin 'PASSIVE','FULL','RESTART','TRUNCATE') { throw 'Mode attendu : PASSIVE, FULL, RESTART ou TRUNCATE.' }
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    [PsSqlite.Maintenance]::Checkpoint($base.Chemin,$mode,$travail,$rep.OutputStream,$Etat.Arret.Token)
}

Register-PsSqliteRoute POST '/api/modules/maintenance/interrompre' {
    Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=[PsSqlite.Maintenance]::Interrompre([string]$corps.travail)}))
}
