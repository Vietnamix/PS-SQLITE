#requires -Version 5.1
param(
    [ValidateRange(8780,8789)][int]$Port=8788,
    [ValidateRange(8780,8789)][int]$PortEdge=8789,
    [string]$Travail="$PSScriptRoot\..\.travail",
    [string]$Sortie,
    [ValidatePattern('^[\p{L}\p{Nd}][\p{L}\p{Nd}_-]*$')][string]$Nom='espace-travail',
    [string]$Page='/',
    [string]$Action,
    [string]$FichierAction,
    [string]$Attendre,
    [string]$Pret,
    [string]$Base="$PSScriptRoot\..\essais\ventes-essai.sqlite",
    [string]$Script="$PSScriptRoot\..\dist\PS-SQLITE.ps1",
    [string]$Edge,
    [switch]$MesurerDemarrage
)
$ErrorActionPreference='Stop'
if ($MesurerDemarrage) {
    $age=[DateTime]::Now-(Get-Process -Id $PID).StartTime
    Write-Host "Hôte $($PSVersionTable.PSVersion) | Début du script après $([int]$age.TotalMilliseconds) ms dans ce processus"
}
if ($FichierAction) {
    if ($Action) { throw 'Choisissez -Action ou -FichierAction.' }
    $Action=[IO.File]::ReadAllText((Resolve-Path -LiteralPath $FichierAction).ProviderPath)
}
. "$PSScriptRoot\Hote-J0.ps1"
Add-Type -AssemblyName System.Net.Http
if (!$Edge) {
    $Edge=@([Environment]::GetFolderPath('ProgramFilesX86'),[Environment]::GetFolderPath('ProgramFiles'),$env:LOCALAPPDATA) |
        ForEach-Object { Join-Path $_ 'Microsoft\Edge\Application\msedge.exe' } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (!$Edge) { throw 'Exécutable de Microsoft Edge introuvable. Utilisez -Edge.' }
$Edge=(Resolve-Path -LiteralPath $Edge).ProviderPath
if ($Port -eq $PortEdge) { throw 'Utilisez deux ports distincts pour le serveur et Edge.' }
if (![Net.HttpListener]::IsSupported) { throw 'HttpListener indisponible. Exécuter hors du bac à sable.' }
function Test-PortEdge {
    $PortEdge -in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port
}
if (Test-PortEdge) { throw "Le port de contrôle $PortEdge est déjà occupé." }
$urlServeur=[uri]"http://localhost:$Port/"
$ciblePage=[uri]::new($urlServeur,$Page)
if (!$Page.StartsWith('/') -or $ciblePage.Scheme -ne 'http' -or $ciblePage.Host -ne 'localhost' -or $ciblePage.Port -ne $Port) {
    throw 'Indiquez un chemin local à PS-SQLITE.'
}

function Invoke-PsSqliteDevTools([string]$Methode,[hashtable]$Options=@{}) {
    $script:numero++
    $commande=@{id=$script:numero;method=$Methode;params=$Options} | ConvertTo-Json -Compress -Depth 8
    $octets=[Text.Encoding]::UTF8.GetBytes($commande)
    $limite=[Threading.CancellationTokenSource]::new(15000)
    try {
        $null=$canal.SendAsync([ArraySegment[byte]]::new($octets),'Text',$true,$limite.Token).GetAwaiter().GetResult()
        $bloc=[byte[]]::new(65536)
        do {
            $memoire=[IO.MemoryStream]::new()
            try {
                do {
                    $trame=$canal.ReceiveAsync([ArraySegment[byte]]::new($bloc),$limite.Token).GetAwaiter().GetResult()
                    if ($trame.MessageType -eq 'Close') { throw 'Edge a fermé la connexion.' }
                    $memoire.Write($bloc,0,$trame.Count)
                } until ($trame.EndOfMessage)
                $message=[Text.Encoding]::UTF8.GetString($memoire.ToArray()) | ConvertFrom-Json
            } finally { $memoire.Dispose() }
        } until ($message.id -eq $script:numero)
        if ($message.error) { throw "$Methode $($message.error.message)" }
        return $message.result
    } finally { $limite.Dispose() }
}

function Invoke-PsSqlitePage([string]$Expression) {
    $rep=Invoke-PsSqliteDevTools 'Runtime.evaluate' @{expression=$Expression;awaitPromise=$true;returnByValue=$true}
    if ($rep.exceptionDetails) {
        $message=$rep.exceptionDetails.exception.description
        if (!$message) { $message=$rep.exceptionDetails.text }
        throw $message
    }
    return $rep.result.value
}

function Wait-PsSqlitePage([string]$Condition) {
    $chronoPage=[Diagnostics.Stopwatch]::StartNew()
    do {
        try {
            if (Invoke-PsSqlitePage "Boolean($Condition)") {
                $null=Invoke-PsSqlitePage 'new Promise(ok=>requestAnimationFrame(()=>requestAnimationFrame(()=>ok(true))))'
                return
            }
        } catch {
            if ($_.Exception.Message -notmatch 'Execution context was destroyed|Cannot find (default )?context|Inspected target navigated') {
                throw
            }
        }
        Start-Sleep -Milliseconds 30
    } until ($chronoPage.Elapsed.TotalSeconds -gt 15)
    throw "La condition d’affichage de la capture n’a pas été atteinte."
}

$script:numero=0
$serveur=$arbre=$canal=$http=$null
$Travail=[IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Travail)).FullName
if (!$Sortie) { $Sortie=Join-Path $Travail 'captures' }
$Sortie=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Sortie)
$avantTemp=$env:TEMP
$avantTmp=$env:TMP
$profil=Join-Path $travail ('edge-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($profil)
try {
    $env:TEMP=$env:TMP=$travail
    if (!('PsSqliteCapture.ArbreCapture' -as [type])) { Add-Type -Path "$PSScriptRoot\ArbreCapture.cs" }
    $canal=[Net.WebSockets.ClientWebSocket]::new()
    $gestion=[Net.Http.HttpClientHandler]::new()
    $gestion.UseProxy=$false
    $http=[Net.Http.HttpClient]::new($gestion)
    $http.Timeout=[TimeSpan]::FromSeconds(2)
    $arguments=@('--headless=new','--no-first-run','--disable-sync','--disable-extensions','--enable-automation',
        '--disable-background-networking','--remote-debugging-address=127.0.0.1',"--remote-debugging-port=$PortEdge",
        ('--user-data-dir="'+$profil+'"'),'--window-size=1600,1000','about:blank')
    $attente=[Diagnostics.Stopwatch]::StartNew()
    $arbre=[PsSqliteCapture.ArbreCapture]::new($Edge,($arguments -join ' '))
    $onglet=$null
    while (!$onglet -and $attente.Elapsed.TotalSeconds -lt 15) {
        Start-Sleep -Milliseconds 100
        try {
            $pages=$http.GetStringAsync("http://127.0.0.1:$PortEdge/json/list").GetAwaiter().GetResult() | ConvertFrom-Json
            $onglet=$pages | Where-Object type -eq 'page' | Select-Object -First 1
        } catch { continue }
    }
    if (!$onglet) { throw 'Edge ne fournit aucune page à contrôler.' }
    $devtools=[uri]$onglet.webSocketDebuggerUrl
    if ($devtools.Scheme -ne 'ws' -or $devtools.Host -ne '127.0.0.1' -or $devtools.Port -ne $PortEdge) {
        throw 'Adresse DevTools inattendue.'
    }
    $canal.Options.Proxy=$null
    $delai=[Threading.CancellationTokenSource]::new(15000)
    try { $null=$canal.ConnectAsync($devtools,$delai.Token).GetAwaiter().GetResult() }
    finally { $delai.Dispose() }
    $commandeEdge=Invoke-PsSqliteDevTools 'Browser.getBrowserCommandLine'
    if (("--user-data-dir=$profil" -notin $commandeEdge.arguments) -and
        (('--user-data-dir="'+$profil+'"') -notin $commandeEdge.arguments)) {
        throw 'Le profil annoncé par Edge diffère du profil de capture.'
    }
    if ($MesurerDemarrage) { Write-Host "Démarrage d’Edge et connexion DevTools : $($attente.ElapsedMilliseconds) ms" }
    $null=Invoke-PsSqliteDevTools 'Emulation.setDeviceMetricsOverride' @{width=1600;height=1000;deviceScaleFactor=1;mobile=$false}

    $serveur=Start-PsSqliteEssai -Port $Port -Base $Base -Script $Script -DossierTemporaire $travail -MesurerDemarrage:$MesurerDemarrage
    $navigation=$serveur.Chrono.ElapsedMilliseconds
    $null=Invoke-PsSqliteDevTools 'Page.navigate' @{url=$serveur.Lien}
    if (!$Pret) {
        $Pret=if ($Base) { 'document.querySelector(".catalogue")' } else { 'document.querySelector(".accueil")' }
    }
    Wait-PsSqlitePage ('location.search === "" && ('+$Pret+')')
    if ($MesurerDemarrage) {
        foreach ($mesure in $serveur.Mesures) { Write-Host $mesure }
        $rendu=$serveur.Chrono.ElapsedMilliseconds
        Write-Host "Lancement du pipeline jusqu’à l’écoute : $($serveur.PretMs) ms"
        Write-Host "Navigation jusqu’à deux images après le premier affichage : $($rendu-$navigation) ms"
        Write-Host "Lancement du pipeline jusqu’au premier affichage : $rendu ms"
        $perf=Invoke-PsSqlitePage @'
(() => {
  const page=performance.getEntriesByType("navigation")[0];
  const schema=performance.getEntriesByType("resource").find(e=>new URL(e.name).pathname==="/api/schema");
  return {pageMs:Math.round(page?.responseEnd||0),schemaMs:Math.round(schema?.duration||0),
    gestionnaireSchemaMs:schema?.serverTiming.find(t=>t.name==="pssqlite")?.duration ?? 0};
})()
'@
        Write-Host "Document HTTP : $($perf.pageMs) ms | Requête de schéma : $($perf.schemaMs) ms, dont gestionnaire : $($perf.gestionnaireSchemaMs) ms"
    }
    if ($ciblePage.AbsoluteUri -ne $urlServeur.AbsoluteUri) {
        $null=Invoke-PsSqliteDevTools 'Page.navigate' @{url=$ciblePage.AbsoluteUri}
        $adresse=$ciblePage.AbsoluteUri | ConvertTo-Json -Compress
        Wait-PsSqlitePage "location.href === $adresse && document.readyState === 'complete'"
    }
    if ($Action) { $null=Invoke-PsSqlitePage $Action }
    if ($Attendre) { Wait-PsSqlitePage $Attendre }
    $png=Invoke-PsSqliteDevTools 'Page.captureScreenshot' @{format='png';fromSurface=$true}
    $null=[IO.Directory]::CreateDirectory($Sortie)
    $fichier=Join-Path $Sortie "$Nom.png"
    [IO.File]::WriteAllBytes($fichier,[Convert]::FromBase64String($png.data))
    Write-Host "Capture enregistrée dans $fichier"
} finally {
    try {
        if ($canal) { $canal.Dispose() }
        if ($http) { $http.Dispose() }
        if ($arbre) {
            $arbre.Dispose()
            $chronoPort=[Diagnostics.Stopwatch]::StartNew()
            while ((Test-PortEdge) -and $chronoPort.Elapsed.TotalSeconds -lt 5) { Start-Sleep -Milliseconds 50 }
            if (Test-PortEdge) { throw "Le port de contrôle $PortEdge reste occupé." }
        }
    } finally {
        try { Stop-PsSqliteEssai $serveur }
        finally {
            $env:TEMP=$avantTemp
            $env:TMP=$avantTmp
            if (Test-Path -LiteralPath $profil) {
                $cible=(Resolve-Path -LiteralPath $profil).ProviderPath
                if ((Split-Path $cible) -eq $Travail -and (Split-Path $cible -Leaf) -cmatch '^edge-[a-f0-9]{32}$') {
                    $chronoProfil=[Diagnostics.Stopwatch]::StartNew()
                    while (Test-Path -LiteralPath $cible) {
                        try { Remove-Item -LiteralPath $cible -Force -Recurse -ErrorAction Stop }
                        catch {
                            if (!(Test-Path -LiteralPath $cible)) { break }
                            if ($chronoProfil.Elapsed.TotalSeconds -ge 5) {
                                throw "Impossible de supprimer le profil Edge temporaire '$cible' après cinq secondes. $($_.Exception.Message)"
                            }
                            Start-Sleep -Milliseconds 100
                        }
                    }
                }
            }
        }
    }
}
