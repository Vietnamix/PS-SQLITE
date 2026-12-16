param([switch]$APropos,[ValidateSet('Texte','Json')][string]$FormatAPropos='Texte')
if ($FormatAPropos -eq 'Json') { [PsSqlite.APropos]::Info() }
else { 'PS-SQLITE | SQLite '+([PsSqlite.APropos]::Info() | ConvertFrom-Json).sqlite }
