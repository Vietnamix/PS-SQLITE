Register-PsSqliteRoute GET '/api/modules/a-propos' {
    Send-PsSqlite 200 ([PsSqlite.APropos]::Info())
}
