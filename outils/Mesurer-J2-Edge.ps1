#requires -Version 5.1
param(
    [string]$Script = "$PSScriptRoot\..\dist\PS-SQLITE.ps1",
    [switch]$HoteCourant
)

$ErrorActionPreference = 'Stop'
$Script = (Resolve-Path -LiteralPath $Script).ProviderPath
if (!$HoteCourant) {
    $pwsh = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    $exe7 = if ($pwsh) { $pwsh.Source } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe' }
    $echecs = [Collections.Generic.List[string]]::new()
    foreach ($hote in @(
        @{Nom='Windows PowerShell 5.1'; Exe="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"}
        @{Nom='PowerShell 7'; Exe=$exe7}
    )) {
        Write-Host $hote.Nom
        if (!(Test-Path -LiteralPath $hote.Exe -PathType Leaf)) { $echecs.Add($hote.Nom); continue }
        & $hote.Exe -NoProfile -NonInteractive -File $PSCommandPath -Script $Script -HoteCourant
        if ($LASTEXITCODE -ne 0) { $echecs.Add($hote.Nom) }
    }
    if ($echecs) { throw "Mesure incomplète sous $($echecs -join ', ')." }
    return
}

function Lire-MesurePage([uri]$DevTools, [string]$Cle) {
    $canal = [Net.WebSockets.ClientWebSocket]::new()
    $delai = [Threading.CancellationTokenSource]::new(5000)
    try {
        $canal.Options.Proxy = $null
        $null = $canal.ConnectAsync($DevTools,$delai.Token).GetAwaiter().GetResult()
        $expression = "(() => { const mesure = globalThis['$Cle']; delete globalThis['$Cle']; return mesure; })()"
        $message = @{id=1; method='Runtime.evaluate'; params=@{expression=$expression; returnByValue=$true}}
        $commande = [Text.Encoding]::UTF8.GetBytes(($message | ConvertTo-Json -Compress -Depth 4))
        $null = $canal.SendAsync([ArraySegment[byte]]::new($commande),'Text',$true,$delai.Token).GetAwaiter().GetResult()

        $bloc = [byte[]]::new(4096)
        do {
            $memoire = [IO.MemoryStream]::new()
            try {
                do {
                    $trame = $canal.ReceiveAsync([ArraySegment[byte]]::new($bloc),$delai.Token).GetAwaiter().GetResult()
                    if ($trame.MessageType -eq 'Close') { throw 'Edge a fermé la connexion de mesure.' }
                    $memoire.Write($bloc,0,$trame.Count)
                } until ($trame.EndOfMessage)
                $reponse = [Text.Encoding]::UTF8.GetString($memoire.ToArray()) | ConvertFrom-Json
            } finally { $memoire.Dispose() }
        } until ($reponse.id -eq 1)
        if ($reponse.error -or $reponse.result.exceptionDetails -or !$reponse.result.result.value) {
            throw "Edge n’a pas renvoyé la mesure attendue."
        }
        $reponse.result.result.value
    } finally {
        $delai.Dispose()
        $canal.Dispose()
    }
}

$port = 8785
$portEdge = 8789
$racine = Split-Path $PSScriptRoot
$capturer = Join-Path $PSScriptRoot 'Capturer.ps1'
$version = $PSVersionTable.PSVersion.ToString()
$nom = if ($PSVersionTable.PSVersion.Major -eq 5) { 'j2-volume-ps51' } else { 'j2-volume-ps7' }
$cle = 'mesureJ2_' + [guid]::NewGuid().ToString('N')
$travail = Join-Path $racine ".travail\j4-concepteur\$nom-$($cle.Substring(9))"
$base = Join-Path $travail 'volume.sqlite'
$action = @'
(async () => {
  const cle = "__CLE__";
  const limite = performance.now() + 12000;
  const image = () => new Promise(ok => requestAnimationFrame(ok));
  const trouver = (zone, nom) => [...zone.querySelectorAll("button")].find(b => b.textContent.trim() === nom);
  const attendre = async (test, message) => {
    do {
      const resultat = test();
      if (resultat) return resultat;
      await image();
    } while (performance.now() < limite);
    throw Error(message);
  };
  const bouton = (zone, nom) => attendre(() => {
    const b = trouver(zone, nom);
    return b && !b.disabled && b;
  }, "Bouton indisponible : " + nom);
  const changer = (champ, valeur) => {
    champ.value = valeur;
    champ.dispatchEvent(new Event("change", {bubbles: true}));
  };

  (await bouton(document.querySelector(".barre-outils"), "Concepteur de requête")).click();
  const j2 = await attendre(() => document.querySelector(".document-contenu:not([hidden]) .j2-concepteur"),
    "Le concepteur de requête est absent.");
  for (const nom of ["clients", "commandes", "lignes"]) {
    changer(j2.querySelector('select[aria-label="Choisir une table"]'), nom);
    (await bouton(j2, "Ajouter une table")).click();
    await attendre(() => [...j2.querySelectorAll(".j2-poignee")].some(b => b.textContent === nom),
      "Carte absente : " + nom);
  }
  for (const [libelle, type] of [["clients INNER commandes", "LEFT"], ["commandes INNER lignes", "INNER"]]) {
    (await bouton(j2, "Proposition · " + libelle)).click();
    const edition = await attendre(() => j2.querySelector(".j2-edition-lien"), "L’éditeur de jointure est absent.");
    const radio = await attendre(() => edition.querySelector('input[type="radio"][value="' + type + '"]:enabled'),
      "Type de jointure absent.");
    radio.click();
    await attendre(() => radio.checked && radio.closest(".j2-actif"), "Type de jointure incorrect.");
    await attendre(() => trouver(edition, "Valider")?.disabled === false, "La jointure ne peut pas être validée.");
    trouver(edition, "Valider").click();
    await attendre(() => !j2.querySelector(".j2-edition-lien"), "La jointure est encore en édition.");
  }
  for (const colonne of ["clients.id", "commandes.id", "lignes.quantite"]) {
    j2.querySelector(`input[aria-label="Afficher la colonne ${colonne}"]`).click();
  }
  const tri = await attendre(() => j2.querySelector('select[aria-label="Tri · clients.id"]'),
    "Le critère de tri sur clients.id est absent.");
  changer(tri, "ASC");
  await attendre(() => {
    const sql = j2.querySelector("textarea").value;
    return sql.includes('LEFT JOIN "main"."commandes"') && sql.includes('INNER JOIN "main"."lignes"') &&
      sql.includes('ORDER BY "clients"."id" ASC');
  }, "Le SQL attendu sur les trois tables est absent.");
  if (j2.querySelector('input[aria-label="Plafond"]').value !== "1000") throw Error("Le plafond doit être de 1 000 lignes.");

  const executer = await bouton(j2, "Exécuter");
  const resultats = j2.querySelector(".j2-resultats");
  resultats.scrollIntoView({block: "start"});
  await image();
  const debut = performance.now();
  executer.click();
  const lignes = await attendre(() => {
    const erreur = j2.querySelector(".j2-erreur");
    if (erreur) throw Error(erreur.textContent);
    const pied = resultats.querySelector(".grille-pied");
    const statut = resultats.querySelector('[role="status"]');
    const premiere = resultats.querySelector(".grille tbody td.num");
    if (pied?.textContent.replace(/\s/g, "") !== "1000lignesaffichées" ||
        !statut?.textContent.includes("plafond atteint") || premiere?.textContent !== "1") return false;
    return 1000;
  }, "La grille n’affiche pas les 1 000 premières lignes.");
  await image();
  await image();
  globalThis[cle] = {dureeMs: performance.now() - debut, lignes};
  const titre = document.title;
  document.title = cle;
  await attendre(() => !globalThis[cle], "La mesure n’a pas été récupérée par le script.");
  document.title = titre;
})()
'@
$options = @{Port=$port; PortEdge=$portEdge; Script=$Script; Base=$base; Travail=$travail; Sortie=$travail
    Nom=$nom; Action=$action.Replace('__CLE__',$cle)}

if (![Net.HttpListener]::IsSupported) {
    # Laisser le script commun valider ses arguments et signaler l’absence de HTTP.sys.
    & $capturer @options
    return
}

$occupes = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port
if ($port -in $occupes -or $portEdge -in $occupes) { throw "Les ports $port et $portEdge doivent être libres." }
$null = [IO.Directory]::CreateDirectory($travail)
$avantTemp = $env:TEMP
$avantTmp = $env:TMP
$capture = $finCapture = $http = $null
try {
    $env:TEMP = $env:TMP = $travail
    & {
        $contenu = [IO.File]::ReadAllText($Script).TrimEnd()
        $appel = 'Start-PsSqliteServeur'
        if (!$contenu.EndsWith($appel)) { throw "Point d’entrée de PS-SQLITE introuvable." }
        . ([scriptblock]::Create($contenu.Substring(0,$contenu.Length-$appel.Length))) -NoBrowser -Base $base
        & "$racine\essais\jointures\Creer-BaseEssaiJointures.ps1" -Chemin $base -Volume
    }

    Add-Type -AssemblyName System.Net.Http
    $gestion = [Net.Http.HttpClientHandler]::new()
    $gestion.UseProxy = $false
    $http = [Net.Http.HttpClient]::new($gestion)
    $http.Timeout = [TimeSpan]::FromSeconds(1)
    $capture = [PowerShell]::Create()
    $null = $capture.AddCommand($capturer).AddParameters($options)
    $finCapture = $capture.BeginInvoke()
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $mesure = $null
    # Capturer.ps1 garde sa connexion. Une deuxième connexion lit le résultat juste avant la capture.
    while (!$finCapture.IsCompleted -and $chrono.Elapsed.TotalSeconds -lt 65) {
        try { $liste = $http.GetStringAsync("http://127.0.0.1:$portEdge/json/list").GetAwaiter().GetResult() }
        catch [Net.Http.HttpRequestException], [Threading.Tasks.TaskCanceledException] {
            Start-Sleep -Milliseconds 50
            continue
        }
        # Sous Windows PowerShell 5.1, ConvertFrom-Json émet le tableau en un seul bloc.
        $cibles = $liste | ConvertFrom-Json
        $cible = $cibles | Where-Object {
            $_.type -eq 'page' -and $_.url -eq "http://localhost:$port/" -and $_.title -eq $cle
        } | Select-Object -First 1
        if ($cible) {
            $devtools = [uri]$cible.webSocketDebuggerUrl
            if ($devtools.Scheme -ne 'ws' -or $devtools.Host -ne '127.0.0.1' -or $devtools.Port -ne $portEdge) {
                throw 'Adresse DevTools inattendue.'
            }
            $mesure = Lire-MesurePage $devtools $cle
            break
        }
        Start-Sleep -Milliseconds 50
    }
    if (!$finCapture.IsCompleted -and !$finCapture.AsyncWaitHandle.WaitOne(15000)) { throw "La capture Edge n’a pas abouti à temps." }
    $null = $capture.EndInvoke($finCapture)
    if ($capture.Streams.Error.Count) { throw $capture.Streams.Error[0] }
    $png = Join-Path $travail "$nom.png"
    if (!$mesure -or $mesure.lignes -ne 1000 -or $null -eq $mesure.dureeMs -or $mesure.dureeMs -lt 0 -or
        !(Test-Path -LiteralPath $png -PathType Leaf)) {
        throw 'La mesure de la grille ou la capture est absente.'
    }
    $resultat = [ordered]@{
        powershell=$version; dureeMs=$mesure.dureeMs; lignes=$mesure.lignes
        cibleMs=2000; cibleAtteinte=($mesure.dureeMs -lt 2000); capture="$nom.png"
    }
    $fichier = Join-Path $travail 'mesure.json'
    [IO.File]::WriteAllText($fichier, ($resultat | ConvertTo-Json))
    Write-Host ('PowerShell {0} | 1 000 lignes en {1:N2} ms | Cible atteinte : {2}' -f $version,$mesure.dureeMs,$resultat.cibleAtteinte)
    Write-Host "Mesure et capture enregistrées dans $travail"
} finally {
    try {
        if ($capture) {
            try { if ($finCapture -and !$finCapture.IsCompleted) { $capture.Stop() } }
            finally { $capture.Dispose() }
        }
        if ($http) { $http.Dispose() }
    } finally {
        $env:TEMP = $avantTemp
        $env:TMP = $avantTmp
        if ([IO.File]::Exists($base)) { [IO.File]::Delete($base) }
    }
}
