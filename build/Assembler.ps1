#requires -Version 5.1
param([switch]$Developpement,[string]$Sortie)
$ErrorActionPreference = 'Stop'
$racine = Split-Path $PSScriptRoot
$src = Join-Path $racine 'src'
if (!$Sortie) { $Sortie = Join-Path $racine 'dist\PS-SQLITE.ps1' }
$Sortie = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Sortie)

function Add-PsSqliteSource([string]$Nom,[string]$Texte) {
    if ($Texte -match "(?m)^'@") { throw "Fin de chaîne prématurée dans $Nom." }
    '$'+$Nom+" = @'"+[Environment]::NewLine+$Texte.TrimEnd()+[Environment]::NewLine+"'@"
}

function Get-PsSqliteModules([string]$Dossier,[string]$Extension) {
    if (!(Test-Path -LiteralPath $Dossier -PathType Container)) { return }
    foreach ($f in (Get-ChildItem -LiteralPath $Dossier -File -Filter "*.$Extension" | Sort-Object Name)) {
        if ($f.BaseName -cnotmatch '^[a-z][a-z0-9-]*$') { throw "Nom de module invalide dans $($f.FullName)." }
        $f
    }
}

foreach ($nom in 'preact.umd.js','htm.umd.js','LICENSE-preact.txt','LICENSE-htm.txt','VERSIONS.md') {
    if (!(Test-Path -LiteralPath "$src\front\vendor\$nom" -PathType Leaf)) { throw "Fichier tiers manquant : $nom" }
}

$declarations = [Collections.Generic.List[string]]::new()
$declarations.AddRange([string[]]@(
    '[ValidateRange(1,65535)][int]$Port=8780','[string]$Base','[switch]$LectureSeule','[switch]$NoBrowser',
    '[ValidateRange(1,2147483647)][long]$TailleMaxTeleversement=67108864',
    '[string]$DossierTemporaire','[switch]$MesurerDemarrage',
    '[ValidateRange(0,2147483647)][int]$ArretInactivite=30'
))
$nomsSocle = @('Port','Base','LectureSeule','NoBrowser','TailleMaxTeleversement','DossierTemporaire','MesurerDemarrage','ArretInactivite')
$modes = [ordered]@{}
$options = [ordered]@{}
foreach ($f in (Get-PsSqliteModules "$src\serveur\cli" 'ps1')) {
    $lignes = [IO.File]::ReadAllText($f.FullName)
    $ast = [scriptblock]::Create($lignes).Ast
    $parametres = @($ast.ParamBlock.Parameters)
    $mode = $parametres[0].Name.VariablePath.UserPath
    if (!$mode -or $parametres[0].StaticType -notin [switch],[string] -or $parametres[0].DefaultValue -or $options.Contains($mode)) {
        throw "$($f.Name) doit commencer par un mode unique [switch] ou [string] sans valeur par défaut."
    }
    $modes[$mode] = @{Texte=$lignes; Switch=$parametres[0].StaticType -eq [switch]}
    foreach ($p in $parametres) {
        $nom = $p.Name.VariablePath.UserPath
        if ($nom -notmatch '^[A-Za-z][A-Za-z0-9]*$' -or $nom -in $nomsSocle -or
            ($nom -ne $mode -and $modes.Contains($nom))) { throw "Paramètre CLI invalide ou réservé : $nom" }
        $estSwitch = $p.StaticType -eq [switch]
        if (!$options.Contains($nom)) {
            $options[$nom] = @{Switch=$estSwitch; Modes=@()}
            $type = if ($estSwitch) { '[switch]' } elseif ($nom -eq $mode) { '[string]' } else { '' }
            $declarations.Add($type+'$'+$nom)
        }
        if ($estSwitch -ne $options[$nom].Switch -or $mode -in $options[$nom].Modes) {
            throw "Déclarations incompatibles du paramètre CLI $nom."
        }
        $options[$nom].Modes += $mode
    }
}

$insertions = foreach ($f in (Get-PsSqliteModules "$src\front\modules" 'js')) {
    $id = $f.BaseName
    if (Test-Path -LiteralPath "$src\front\textes\$id.js" -PathType Leaf) { '<script src="/textes/'+$id+'.js"></script>' }
    if (Test-Path -LiteralPath "$src\front\modules\$id.css" -PathType Leaf) { '<link rel="stylesheet" href="/modules/'+$id+'.css">' }
    '<script src="/modules/'+$id+'.js"></script>'
}
$cs = foreach ($d in "$src\interop","$src\interop\modules") {
    if (Test-Path -LiteralPath $d -PathType Container) {
        Get-ChildItem -LiteralPath $d -File -Filter '*.cs' | Sort-Object Name | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
    }
}

$requeteSource = [IO.File]::ReadAllText("$src\serveur\Requete.ps1")
$null = [scriptblock]::Create($requeteSource)
$script = @(
    '#requires -Version 5.1'
    '# PS-SQLITE | Fichier produit par build\Assembler.ps1'
    ('param('+($declarations -join ",`n    ")+')')
    '$ErrorActionPreference = "Stop"'
    'if ($ExecutionContext.SessionState.LanguageMode -ne "FullLanguage") { throw "La compilation de PS-SQLITE nécessite le mode FullLanguage." }'
    '$tempsInitialisation = [Diagnostics.Stopwatch]::StartNew()'
    Add-PsSqliteSource 'source' ($cs -join [Environment]::NewLine)
    '$chrono = [Diagnostics.Stopwatch]::StartNew()'
    'if (-not ("PsSqlite.Session" -as [type])) {'
    '    Add-Type -TypeDefinition $source'
    '    Write-Host "Compilation Add-Type en $($chrono.ElapsedMilliseconds) ms"'
    '}'
    'if ($MesurerDemarrage) { Write-Host "Compilation et chargement : $($chrono.ElapsedMilliseconds) ms" }'
    '$modesActifs = @('
    foreach ($mode in $modes.Keys) {
        if ($modes[$mode].Switch) { '    if ($'+$mode+') { "'+$mode+'" }' }
        else { '    if ($PSBoundParameters.ContainsKey("'+$mode+'")) { "'+$mode+'" }' }
    }
    ')'
    'if ($modesActifs.Count -gt 1) { throw "Choisissez un seul mode en ligne de commande." }'
    '$modeActif = if ($modesActifs.Count -eq 1) { $modesActifs[0] }'
    '$optionsModule = @{}'
    foreach ($nom in $options.Keys) {
        if ($modes.Contains($nom)) { continue }
        $liste = ($options[$nom].Modes | ForEach-Object { '"'+$_+'"' }) -join ','
        'if ($PSBoundParameters.ContainsKey("'+$nom+'")) {'
        '    if ($modeActif -notin @('+$liste+')) { throw "Le paramètre -'+$nom+' exige un mode compatible." }'
        '    $optionsModule["'+$nom+'"] = $'+$nom
        '}'
    }
    foreach ($mode in $modes.Keys) {
        'if ($modeActif -eq "'+$mode+'") {'
        '    $optionsModule["'+$mode+'"] = $'+$mode
        '    & {'
        $modes[$mode].Texte
        '    } @optionsModule'
        '    return'
        '}'
    }
    Add-PsSqliteSource 'requete' $requeteSource
    '$modulesServeur = [ordered]@{}'
    foreach ($f in (Get-PsSqliteModules "$src\serveur\modules" 'ps1')) {
        $texte = [IO.File]::ReadAllText($f.FullName)
        $null = [scriptblock]::Create($texte)
        $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($texte))
        '$modulesServeur["'+$f.BaseName+'"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("'+$b64+'"))'
    }
    '$chrono.Restart()'
    '$fichiers = @{}'
    '$utf8 = [Text.Encoding]::UTF8'
    foreach ($f in (Get-ChildItem "$src\front" -File -Recurse | Sort-Object FullName)) {
        $route = $f.FullName.Substring("$src\front".Length).Replace('\','/')
        if ($route -notmatch '^/[a-zA-Z0-9_./-]+$') { throw "Nom de ressource invalide : $route" }
        $type = switch ($f.Extension) {
            '.css' { 'text/css' }
            '.js'  { 'application/javascript' }
            '.html' { 'text/html' }
            default { 'text/plain' }
        }
        if ($route -eq '/index.html') {
            $route = '/'
            $page = [IO.File]::ReadAllText($f.FullName).Replace('<!-- modules -->',($insertions -join [Environment]::NewLine))
            $b = [Text.Encoding]::UTF8.GetBytes($page)
        } else { $b = [IO.File]::ReadAllBytes($f.FullName) }
        $flux = [IO.MemoryStream]::new()
        $gzip = [IO.Compression.GZipStream]::new($flux,[IO.Compression.CompressionMode]::Compress,$true)
        try {
            $gzip.Write($b,0,$b.Length)
            $gzip.Dispose()
            '$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("'+[Convert]::ToBase64String($flux.ToArray())+'"))'
        } finally { $gzip.Dispose(); $flux.Dispose() }
        '$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)'
        '$lecteur = [IO.StreamReader]::new($gz,$utf8)'
        '$fichiers["'+$route+'"] = @{Type="'+$type+'"; Texte=$lecteur.ReadToEnd()}'
        '$lecteur.Dispose()'
    }
    'if ($MesurerDemarrage) { Write-Host "Ressources frontales : $($chrono.ElapsedMilliseconds) ms" }'
    [IO.File]::ReadAllText("$src\serveur\Serveur.ps1")
    '$portExplicite = $PSBoundParameters.ContainsKey("Port")'
    'Start-PsSqliteServeur'
)
$contenu = $script -join [Environment]::NewLine
$bloc = [scriptblock]::Create($contenu)
if ($Developpement) { return $bloc }
$null = [IO.Directory]::CreateDirectory((Split-Path $sortie))
[IO.File]::WriteAllText($sortie,$contenu,[Text.UTF8Encoding]::new($true))
Write-Host "Script assemblé dans $sortie"
