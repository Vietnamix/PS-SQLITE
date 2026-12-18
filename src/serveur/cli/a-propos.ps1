param([switch]$APropos,[ValidateSet('Texte','Json')][string]$FormatAPropos='Texte')
if ($FormatAPropos -eq 'Json') { [PsSqlite.APropos]::Info() }
else {
    # Une seule ligne, lisible dans un journal ; le détail complet est en -FormatAPropos Json.
    $info = [PsSqlite.APropos]::Info() | ConvertFrom-Json
    $ligne = 'PS-SQLITE | SQLite '+$info.sqlite+' | v'+$info.version+' du '+$info.date+' | '+$info.auteur+', '+$info.societe
    if ($info.limitations.Count) { $ligne += ' | Fonctions limitées : '+($info.limitations -join ' ; ') }
    $ligne
}
