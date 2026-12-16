param([string]$Requete,[string]$ExportCsv,[string]$Separateur=';')

if ([string]::IsNullOrWhiteSpace($Base) -or [string]::IsNullOrWhiteSpace($Requete)) {
    throw 'Indiquez -Base et -Requete.'
}
$cheminBase = (Resolve-Path -LiteralPath $Base).ProviderPath
$cheminSql = (Resolve-Path -LiteralPath $Requete).ProviderPath
$sql = [IO.File]::ReadAllText($cheminSql)
$valeurs = [object[]]@()
$entete = [regex]::Match($sql,'\A-- PS-SQLITE J2 ([^\r\n]*)(?:\r\n|\n|\r|\z)')
if ($entete.Success) {
    $optionsJson = @{}
    if ($PSVersionTable.PSVersion -ge [version]'7.5') { $optionsJson.DateKind = 'String' }
    $metadonnees = ConvertFrom-Json -InputObject ('{"valeurs":'+$entete.Groups[1].Value+'}') @optionsJson
    if ($metadonnees.valeurs -isnot [array]) { throw 'Tableau de paramètres SQL attendu.' }
    $valeurs = $metadonnees.valeurs
    $sql = $sql.Substring($entete.Length)
}

$session = [PsSqlite.Session]::new($cheminBase,$true,$false)
try {
    if (!$PSBoundParameters.ContainsKey('ExportCsv')) {
        $session.ApercuJointures($sql,$valeurs,1000)
        return
    }
    if ([string]::IsNullOrWhiteSpace($ExportCsv)) { throw 'Indiquez le fichier CSV de destination.' }
    $cible = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ExportCsv)
    if ([IO.File]::Exists($cible)) { throw 'Le fichier CSV de destination existe déjà.' }
    $provisoire = Join-Path ([IO.Path]::GetDirectoryName($cible)) ('.pssqlite-j2-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try {
        $flux = [IO.File]::Open($provisoire,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $session.ExporterJointures($sql,$valeurs,$Separateur,$true,$flux) }
        finally { $flux.Dispose() }
        [IO.File]::Move($provisoire,$cible)
    } finally {
        if ([IO.File]::Exists($provisoire)) { [IO.File]::Delete($provisoire) }
    }
} finally { $session.Dispose() }
