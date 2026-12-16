#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$racine = Split-Path $PSScriptRoot
$src = Join-Path $racine 'src'
$sortie = Join-Path $racine 'dist\PS-SQLITE.ps1'
$null = [IO.Directory]::CreateDirectory((Split-Path $sortie))

function Add-PsSqliteSource([string]$Nom,[string]$Texte) {
    if ($Texte -match "(?m)^'@") { throw "Fin de chaîne prématurée dans $Nom." }
    '$'+$Nom+" = @'@@NL@@"+$Texte.TrimEnd()+"@@NL@@'@"
}

foreach ($nom in 'preact.umd.js','htm.umd.js','LICENSE-preact.txt','LICENSE-htm.txt','VERSIONS.md') {
    if (!(Test-Path -LiteralPath "$src\front\vendor\$nom" -PathType Leaf)) { throw "Fichier tiers manquant : $nom" }
}
$cs = Get-ChildItem "$src\interop\*.cs" | Sort-Object Name | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
$script = @(
    '#requires -Version 5.1'
    '# PS-SQLITE | Fichier produit par build\Assembler.ps1'
    'param([ValidateRange(1,65535)][int]$Port=8780,[string]$Base,[switch]$LectureSeule,[switch]$NoBrowser)'
    '$ErrorActionPreference = "Stop"'
    'if ($ExecutionContext.SessionState.LanguageMode -ne "FullLanguage") { throw "La compilation de PS-SQLITE nécessite le mode FullLanguage." }'
    Add-PsSqliteSource 'source' ($cs -join [Environment]::NewLine)
    '$chrono = [Diagnostics.Stopwatch]::StartNew()'
    'if (-not ("PsSqlite.Session" -as [type])) {'
    '    Add-Type -TypeDefinition $source'
    '    Write-Host "Compilation Add-Type en $($chrono.ElapsedMilliseconds) ms"'
    '}'
    Add-PsSqliteSource 'requete' ([IO.File]::ReadAllText("$src\serveur\Requete.ps1"))
    '$fichiers = @{}'
    '$utf8 = [Text.Encoding]::UTF8'
    foreach ($f in (Get-ChildItem "$src\front" -File -Recurse | Sort-Object FullName)) {
        $route = $f.FullName.Substring("$src\front".Length).Replace('\','/')
        $type = switch ($f.Extension) {
            '.css' { 'text/css' }
            '.js'  { 'application/javascript' }
            '.html' { 'text/html' }
            default { 'text/plain' }
        }
        if ($route -eq '/index.html') { $route = '/' }
        $flux = [IO.MemoryStream]::new()
        $gzip = [IO.Compression.GZipStream]::new($flux,[IO.Compression.CompressionMode]::Compress)
        $b = [IO.File]::ReadAllBytes($f.FullName)
        $gzip.Write($b,0,$b.Length)
        $gzip.Dispose()
        '$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("'+[Convert]::ToBase64String($flux.ToArray())+'"))'
        '$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)'
        '$lecteur = [IO.StreamReader]::new($gz,$utf8)'
        '$fichiers["'+$route+'"] = @{Type="'+$type+'"; Texte=$lecteur.ReadToEnd()}'
        '$lecteur.Dispose()'
        $flux.Dispose()
    }
    [IO.File]::ReadAllText("$src\serveur\Serveur.ps1")
    'Start-PsSqliteServeur'
)
$contenu = ($script -join [Environment]::NewLine).Replace('@@NL@@',[Environment]::NewLine)
$null = [scriptblock]::Create($contenu)
[IO.File]::WriteAllText($sortie,$contenu,[Text.UTF8Encoding]::new($true))
Write-Host "Script assemblé dans $sortie"
