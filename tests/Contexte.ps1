param([switch]$Mesurer)
# Charger les définitions du fichier livré sans appeler sa dernière instruction.
$racine=Split-Path $PSScriptRoot
$dist=if ($env:PSSQLITE_SCRIPT_TEST) { $env:PSSQLITE_SCRIPT_TEST } else { Join-Path $racine 'dist\PS-SQLITE.ps1' }
$baseEssai=Join-Path $racine 'essais\ventes-essai.sqlite'
$contenu=[IO.File]::ReadAllText($dist).TrimEnd()
if (!$contenu.EndsWith('Start-PsSqliteServeur')) { throw "Point d’entrée manquant." }
. ([scriptblock]::Create($contenu.Substring(0,$contenu.LastIndexOf('Start-PsSqliteServeur')))) -NoBrowser -MesurerDemarrage:$Mesurer
$longue='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<100000000) SELECT sum(i) FROM n'

function New-PsSqliteSimulation {
    param($Etat,[string]$Route,[string]$Json,[switch]$Anonyme,[string]$Autorite,
          [string]$Origine,[hashtable]$Parametres=@{},[long]$Taille=[long]::MinValue,
          [string]$Type='application/json',[byte[]]$Binaire)
    if (!$Autorite) { $Autorite = "localhost:$($Etat.Port)" }
    $entetes = [Net.WebHeaderCollection]::new()
    $entetes['Host']=$Autorite
    if ($Origine) { $entetes['Origin']=$Origine }
    $cookies = [Net.CookieCollection]::new()
    if (!$Anonyme) { $cookies.Add([Net.Cookie]::new("PSQL$($Etat.Port)",$Etat.Cookie)) }
    $query=[Collections.Specialized.NameValueCollection]::new()
    foreach ($cle in $Parametres.Keys) { $query.Add($cle,$Parametres[$cle]) }
    $post = $Json -or $PSBoundParameters.ContainsKey('Binaire')
    $octets = if ($PSBoundParameters.ContainsKey('Binaire')) { ,$Binaire } else { ,([Text.Encoding]::UTF8.GetBytes($Json)) }
    if ($Taille -eq [long]::MinValue) { $Taille=$octets.Length }
    $demande = @{
        Headers=$entetes; Url=@{AbsolutePath=$Route}; QueryString=$query; Cookies=$cookies
        RemoteEndPoint=@{Address=[Net.IPAddress]::Loopback}
        HttpMethod=$(if ($post) {'POST'} else {'GET'})
        InputStream=[IO.MemoryStream]::new($octets); ContentLength64=$Taille; ContentType=$Type
        HasEntityBody=[bool]$post
    }
    $reponse = @{Headers=[Net.WebHeaderCollection]::new(); OutputStream=[IO.MemoryStream]::new()}
    return @{Request=$demande; Response=$reponse}
}

function Invoke-PsSqliteSimulation {
    Set-StrictMode -Off
    $ctx=New-PsSqliteSimulation @args
    & ([scriptblock]::Create($requete)) $ctx $args[0]
    $reponse=$ctx.Response
    $reponse.Texte = [Text.Encoding]::UTF8.GetString($reponse.OutputStream.ToArray())
    return $reponse
}

function Invoke-PsSqliteJson($Etat,[string]$Route,$Objet) {
    $json=if ($Objet) { ConvertTo-Json -InputObject $Objet -Compress -Depth 6 } else { '' }
    $r=Invoke-PsSqliteSimulation $Etat $Route $json
    if ($r.StatusCode -ne 200) { throw "$Route $($r.StatusCode) $($r.Texte)" }
    return ,(ConvertFrom-Json -InputObject $r.Texte)
}
