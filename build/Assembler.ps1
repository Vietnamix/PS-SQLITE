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
    '[ValidateRange(0,2147483647)][int]$ArretInactivite=30','[switch]$SansHistorique'
))
$nomsSocle = @('Port','Base','LectureSeule','NoBrowser','TailleMaxTeleversement','DossierTemporaire','MesurerDemarrage','ArretInactivite','SansHistorique')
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

# En-tête et aide Get-Help : identité dans Produit.cs, textes dans src\aide\Aide.psd1.
$texteProduit = [IO.File]::ReadAllText("$src\interop\Produit.cs")
$produit = @{}
foreach ($m in [regex]::Matches($texteProduit,'const string (\w+) = "([^"]*)";')) { $produit[$m.Groups[1].Value] = $m.Groups[2].Value }
foreach ($cle in 'Nom','Version','GuidPublication','Date','Description','Auteur','Courriel','Societe') {
    if (!$produit[$cle]) { throw "Constante $cle manquante dans src\interop\Produit.cs." }
}
$composants = foreach ($m in [regex]::Matches($texteProduit,'new\[\] \{"([^"]+)", "([^"]+)", "([^"]+)"\}')) {
    "$($m.Groups[1].Value) $($m.Groups[2].Value) ($($m.Groups[3].Value))"
}
$aide = Import-PowerShellDataFile "$src\aide\Aide.psd1"
$notesPublication = foreach ($nouveaute in $aide.Nouveautes) {
    if ($nouveaute.Version -eq $produit.Version) { $nouveaute.Lignes }
}
if (!$notesPublication) { throw "Nouveautés de la version $($produit.Version) manquantes dans src\aide\Aide.psd1." }
$uriProjet = 'https://github.com/Vietnamix/PS-SQLITE'
$metadonnees = @(
    '<#PSScriptInfo'
    ".VERSION $($produit.Version)"
    ".GUID $($produit.GuidPublication)"
    ".AUTHOR $($produit.Auteur)"
    ".COMPANYNAME $($produit.Societe)"
    ".COPYRIGHT (c) 2026 $($produit.Auteur)"
    '.TAGS SQLite SSMS Database GUI WebApp Windows winsqlite3 DBA PSEdition_Desktop PSEdition_Core'
    ".LICENSEURI $uriProjet/blob/master/LICENSE"
    ".PROJECTURI $uriProjet"
    '.ICONURI https://raw.githubusercontent.com/Vietnamix/PS-SQLITE/master/docs/images/logo.png'
    '.RELEASENOTES'
    $notesPublication
    '#>'
)
if ($notesPublication -match '#>') { throw "Notes de publication contenant #>." }
$nomsParametres = foreach ($d in $declarations) { if ($d -match '\$([A-Za-z][A-Za-z0-9]*)') { $Matches[1] } }
# Description : Aide.psd1, sinon l'aide .PARAMETER du module CLI qui déclare le paramètre.
$descriptions = @{}
foreach ($nom in $nomsParametres) { if ($aide.Parametres.ContainsKey($nom)) { $descriptions[$nom] = $aide.Parametres[$nom] } }
foreach ($mode in $modes.Keys) {
    $aideModule = [scriptblock]::Create($modes[$mode].Texte).Ast.GetHelpContent()
    if (!$aideModule) { continue }
    foreach ($nom in $nomsParametres) {
        $texte = $aideModule.Parameters[$nom.ToUpperInvariant()]
        if (!$descriptions.ContainsKey($nom) -and $texte) { $descriptions[$nom] = $texte.Trim() }
    }
}
foreach ($nom in $nomsParametres) {
    if (!$descriptions.ContainsKey($nom)) {
        Write-Warning "Paramètre -$nom sans description : ajoutez-la dans src\aide\Aide.psd1 ou dans l'aide de son module."
        $descriptions[$nom] = 'Paramètre de module, sans description.'
    }
}
foreach ($nom in $aide.Parametres.Keys) {
    if ($nom -notin $nomsParametres) { Write-Warning "Paramètre -$nom décrit dans src\aide\Aide.psd1 mais absent du script." }
}
$cadre = '# ' + ('=' * 62)
$trait = '# ' + ('-' * 62)
$entete = @(
    $cadre
    '#  ____  ____    ____   ___  _     ___ _____ _____'
    '# |  _ \/ ___|  / ___| / _ \| |   |_ _|_   _| ____|'
    '# | |_) \___ \  \___ \| | | | |    | |  | | |  _|'
    '# |  __/ ___) |  ___) | |_| | |___ | |  | | | |___'
    '# |_|   |____/  |____/ \__\_\_____|___| |_| |_____|'
    '#'
    $cadre
    '#  Script      : ' + $aide.Titre
    '#  Description : ' + $produit.Description
    '#  Version     : ' + $produit.Version
    '#  Date        : ' + $produit.Date
    '#  Auteur      : ' + $produit.Auteur + ' (' + $produit.Courriel + ')'
    '#  Société     : ' + $produit.Societe
    $trait
    '#  Compatibilité : ' + $aide.Compatibilite
    '#  Moteur        : ' + $aide.Moteur
    '#  Dépendances   : aucune à installer'
    '#                  embarqués : ' + ($composants -join ', ')
    $trait
    foreach ($n in $aide.Nouveautes) {
        '#  NOUVEAUTÉS v' + $n.Version + ' :'
        foreach ($l in $n.Lignes) { '#    ' + $l }
    }
    $trait
    '#  Historique :'
    foreach ($l in $aide.Historique) { '#    ' + $l }
    $trait
    '#  Fichier produit par build\Assembler.ps1 : modifier les sources dans src\.'
    '#  Aide complète : Get-Help .\PS-SQLITE.ps1 -Full'
    $cadre
    ''
    '<#'
    '.SYNOPSIS'
    $aide.Synopsis
    ''
    '.DESCRIPTION'
    $aide.Description
    foreach ($nom in $nomsParametres) { ''; '.PARAMETER ' + $nom; $descriptions[$nom] }
    foreach ($e in $aide.Exemples) { ''; '.EXAMPLE'; $e.Commande; ''; $e.Texte }
    ''
    '.NOTES'
    $produit.Nom + ' v' + $produit.Version + ' du ' + $produit.Date
    $produit.Auteur + ' (' + $produit.Courriel + '), ' + $produit.Societe
    '#>'
)
if ($entete -match '#>' | Select-Object -SkipLast 1) { throw "Texte d'aide contenant #>." }

$script = @(
    '#requires -Version 5.1'
    $metadonnees
    $entete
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
