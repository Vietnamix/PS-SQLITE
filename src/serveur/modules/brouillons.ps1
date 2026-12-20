Register-PsSqliteRoute GET '/api/modules/brouillons' {
    Send-PsSqlite 200 ([PsSqlite.Brouillons]::Lister([string]$r.QueryString['page']))
}

Register-PsSqliteRoute POST '/api/modules/brouillons/ecrire' {
    foreach ($champ in 'page','cle','base','texte') {
        if ($corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
    }
    foreach ($champ in 'titre','fichier') {
        if ($null -ne $corps.$champ -and $corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
    }
    if ($null -ne $corps.lectureSeule -and $corps.lectureSeule -isnot [bool]) { throw 'Booléen attendu pour lectureSeule.' }
    if ($corps.numero -isnot [int] -and $corps.numero -isnot [long]) { throw 'Numéro d''opération entier attendu.' }
    $base = Get-PsSqliteChemin $corps.base
    [PsSqlite.Brouillons]::Ecrire($corps.page,$corps.cle,[long]$corps.numero,$base,[bool]$corps.lectureSeule,[string]$corps.titre,[string]$corps.fichier,$corps.texte)
    Send-PsSqlite 200 '{}'
}

Register-PsSqliteRoute POST '/api/modules/brouillons/supprimer' {
    if ($corps.numero -isnot [int] -and $corps.numero -isnot [long]) { throw 'Numéro d''opération entier attendu.' }
    [PsSqlite.Brouillons]::Supprimer([string]$corps.page,[string]$corps.cle,[long]$corps.numero)
    Send-PsSqlite 200 '{}'
}

Register-PsSqliteRoute POST '/api/modules/brouillons/presence' {
    [PsSqlite.Brouillons]::Vu([string]$corps.page)
    Send-PsSqlite 200 '{}'
}

Register-PsSqliteRoute POST '/api/modules/brouillons/depart' {
    [PsSqlite.Brouillons]::Partir([string]$corps.page)
    Send-PsSqlite 200 '{}'
}

Register-PsSqliteRoute POST '/api/modules/brouillons/retirer' {
    [PsSqlite.Brouillons]::Retirer([string]$corps.id)
    Send-PsSqlite 200 '{}'
}
