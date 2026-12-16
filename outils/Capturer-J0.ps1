#requires -Version 5.1
param(
    [ValidateRange(8780,8788)][int]$Port=8788,
    [string]$Sortie="$PSScriptRoot\..\..\cadrage\taches\j0-socle\captures",
    [string]$Edge=''
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Hote-J0.ps1"
Add-Type -AssemblyName System.Net.Http
if (!$Edge) {
    $Edge=@([Environment]::GetFolderPath('ProgramFilesX86'),[Environment]::GetFolderPath('ProgramFiles'),$env:LOCALAPPDATA) |
        ForEach-Object { Join-Path $_ 'Microsoft\Edge\Application\msedge.exe' } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (!$Edge) { throw 'Exécutable de Microsoft Edge introuvable. Utilisez -Edge.' }
if (![Net.HttpListener]::IsSupported) { throw 'HttpListener indisponible. Exécuter hors du bac à sable.' }
if (8789 -in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port) {
    throw 'Le port de contrôle 8789 est déjà occupé.'
}

# Le protocole DevTools de la fenêtre temporaire permet de tester le véritable parcours.
function Invoke-PsSqliteDevTools([string]$Methode,[hashtable]$Options=@{}) {
    $script:numero++
    $commande=@{id=$script:numero;method=$Methode;params=$Options} | ConvertTo-Json -Compress -Depth 8
    $octets=[Text.Encoding]::UTF8.GetBytes($commande)
    $limite=[Threading.CancellationTokenSource]::new(15000)
    try {
        $null=$canal.SendAsync([ArraySegment[byte]]::new($octets),'Text',$true,$limite.Token).GetAwaiter().GetResult()
        if ($Methode -eq 'Browser.close') { return }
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
    if ($rep.exceptionDetails) { throw $rep.exceptionDetails.exception.description }
    return $rep.result.value
}
function Wait-PsSqlitePage([string]$Condition) {
    $chronoPage=[Diagnostics.Stopwatch]::StartNew()
    do {
        if (Invoke-PsSqlitePage "Boolean($Condition)") {
            $null=Invoke-PsSqlitePage 'new Promise(ok=>requestAnimationFrame(()=>requestAnimationFrame(()=>ok(true))))'
            return
        }
        Start-Sleep -Milliseconds 30
    } until ($chronoPage.Elapsed.TotalSeconds -gt 15)
    $etatPage=Invoke-PsSqlitePage 'document.body?.innerText.slice(0,350)'
    throw "Affichage attendu introuvable. $etatPage"
}
function Save-PsSqliteCapture([string]$Nom) {
    $png=Invoke-PsSqliteDevTools 'Page.captureScreenshot' @{format='png';fromSurface=$true}
    $fichier=Join-Path $Sortie "$Nom.png"
    [IO.File]::WriteAllBytes($fichier,[Convert]::FromBase64String($png.data))
    Write-Host "Capture enregistrée dans $fichier"
}

$script:numero=0
$serveur=$processus=$null
$canal=[Net.WebSockets.ClientWebSocket]::new()
$gestion=[Net.Http.HttpClientHandler]::new()
$gestion.UseProxy=$false
$http=[Net.Http.HttpClient]::new($gestion)
$http.Timeout=[TimeSpan]::FromSeconds(2)
$null=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($Sortie))
$travail=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath("$PSScriptRoot\..\.travail")).FullName
$profil=Join-Path $travail ('edge-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($profil)
try {
    $arguments=@('--headless=new','--no-first-run','--disable-sync','--disable-extensions',
        '--disable-background-networking','--remote-debugging-address=127.0.0.1','--remote-debugging-port=8789',
        ('--user-data-dir="'+$profil+'"'),'--window-size=1600,1000','about:blank')
    $processus=Start-Process -FilePath $Edge -ArgumentList $arguments -WindowStyle Hidden -PassThru
    $page=$null
    $attente=[Diagnostics.Stopwatch]::StartNew()
    while (!$page -and !$processus.HasExited -and $attente.Elapsed.TotalSeconds -lt 15) {
        Start-Sleep -Milliseconds 100
        try {
            $pages=$http.GetStringAsync('http://127.0.0.1:8789/json/list').GetAwaiter().GetResult() | ConvertFrom-Json
            $page=$pages | Where-Object type -eq 'page' | Select-Object -First 1
        } catch { continue }
    }
    if (!$page) { throw 'Edge ne fournit aucune page à contrôler.' }
    $canal.Options.Proxy=$null
    $null=$canal.ConnectAsync([uri]$page.webSocketDebuggerUrl,[Threading.CancellationToken]::None).GetAwaiter().GetResult()
    $null=Invoke-PsSqliteDevTools 'Emulation.setDeviceMetricsOverride' @{width=1600;height=1000;deviceScaleFactor=1;mobile=$false}

    $serveur=Start-PsSqliteEssai -Port $Port
    $null=Invoke-PsSqliteDevTools 'Page.navigate' @{url=$serveur.Lien}
    Wait-PsSqlitePage 'document.querySelector(".catalogue")?.innerText.includes("commandes")'
    $duree=$serveur.Chrono.ElapsedMilliseconds
    Write-Host "PowerShell $($PSVersionTable.PSVersion) | Lancement du script jusqu’aux tables affichées en $duree ms (Edge déjà démarré)"
    if (Invoke-PsSqlitePage 'location.search !== ""') { throw "Le jeton figure encore dans l’adresse." }
    $null=Invoke-PsSqlitePage '[...document.querySelectorAll(".catalogue button")].find(b=>b.textContent.trim()==="commandes").click()'
    Wait-PsSqlitePage 'document.querySelector(".grille tbody td.null")'
    Write-Host (Invoke-PsSqlitePage 'document.querySelector(".grille-pied").innerText')
    Save-PsSqliteCapture 'espace-travail'
    $null=Invoke-PsSqlitePage 'document.querySelector(".grille-conteneur").scrollTop=100000'
    Wait-PsSqlitePage '[...document.querySelectorAll(".grille tbody .num")].some(n=>n.textContent==="1000")'
    if (Invoke-PsSqlitePage 'document.querySelectorAll(".grille tbody tr").length>100') { throw 'Trop de lignes dans le DOM.' }
    $null=Invoke-PsSqlitePage 'document.querySelector(".barre-haut button").click()'
    Wait-PsSqlitePage 'document.querySelector(".parcours .entree")'
    Save-PsSqliteCapture 'accueil'
} finally {
    try {
        if ($canal.State -eq 'Open') { Invoke-PsSqliteDevTools 'Browser.close' }
    } catch { Write-Warning $_.Exception.Message }
    $canal.Dispose()
    $http.Dispose()
    if ($processus -and !$processus.WaitForExit(5000)) { $processus.Kill(); $processus.WaitForExit() }
    Stop-PsSqliteEssai $serveur
    $cible=(Resolve-Path -LiteralPath $profil).ProviderPath
    if ((Split-Path $cible) -eq $travail -and (Split-Path $cible -Leaf) -match '^edge-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $cible -Force -Recurse -ErrorAction SilentlyContinue
    }
}
