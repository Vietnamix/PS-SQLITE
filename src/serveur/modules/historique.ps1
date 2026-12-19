Register-PsSqliteRoute GET '/api/modules/historique' {
    $nombre = 1000
    $demande = $r.QueryString['n']
    if ($demande) {
        if ($demande -notmatch '^\d{1,4}$') { throw "Nombre d'entrées invalide." }
        $nombre = [int]$demande
    }
    Send-PsSqlite 200 ([PsSqlite.Historique]::Lister($nombre))
}

Register-PsSqliteRoute POST '/api/modules/historique/vider' {
    [PsSqlite.Historique]::Vider()
    Send-PsSqlite 200 '{}'
}
