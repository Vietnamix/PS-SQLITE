#requires -Version 5.1
# Banc de test des lectures de PS-SQLITE sur un corpus de bases difficiles.
# Sans -Configuration : prépare le corpus si besoin, copie le script, lance une configuration
# par processus (5.1, 7, simulation 3.29.0) puis écrit RAPPORT-BANC.md et resultats.json.
# Avec -Configuration : exécute le banc dans l'hôte courant, par les routes HTTP de l'interface.
param(
    [string]$Script = (Join-Path $PSScriptRoot '..\..\dist\PS-SQLITE.ps1'),
    [string]$Corpus = (Join-Path $PSScriptRoot '..\..\.travail\banc\corpus'),
    [string]$Sortie = (Join-Path $PSScriptRoot '..\..\.travail\banc\sortie'),
    [ValidateRange(8786,8789)][int]$Port = 8787,
    [string[]]$Configurations = @('5.1','7','sim-3.29.0'),
    [string]$Configuration,
    [switch]$SansVolume,
    [switch]$RecreerCorpus
)
$ErrorActionPreference = 'Stop'
$Script = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Script)
$Corpus = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Corpus)
$Sortie = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Sortie)
$null = New-Item -ItemType Directory -Force -Path $Sortie

# ---------------------------------------------------------------- Orchestration
if (!$Configuration) {
    $debut = Get-Date
    if ($RecreerCorpus -or !(Test-Path -LiteralPath (Join-Path $Corpus 'valeurs.sqlite'))) {
        $argsCorpus = @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PSScriptRoot '..\..\essais\banc\Creer-Corpus.ps1'),'-Dossier',$Corpus)
        if ($SansVolume) { $argsCorpus += '-SansVolume' }
        & powershell.exe @argsCorpus
        if ($LASTEXITCODE) { throw "Création du corpus impossible (code $LASTEXITCODE)." }
    }
    $copie = Join-Path $Sortie 'PS-SQLITE.ps1'
    if ($Script -ne $copie) { Copy-Item -LiteralPath $Script -Destination $copie -Force }
    $empreinte = (Get-FileHash -LiteralPath $copie -Algorithm SHA256).Hash
    $bilans = [ordered]@{}
    foreach ($conf in $Configurations) {
        $exe = if ($conf -eq '7') { (Get-Command pwsh.exe -ErrorAction Stop).Source } else { (Get-Command powershell.exe).Source }
        $info = [Diagnostics.ProcessStartInfo]::new($exe)
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Text.Encoding]::UTF8
        $info.StandardErrorEncoding = [Text.Encoding]::UTF8
        $info.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Configuration {1} -Script "{2}" -Corpus "{3}" -Sortie "{4}" -Port {5}{6}' -f
            $PSCommandPath,$conf,$copie,$Corpus,$Sortie,$Port,$(if ($SansVolume) { ' -SansVolume' } else { '' })
        $info.EnvironmentVariables.Remove('PSSQLITE_SIMULER_VERSION')
        if ($conf -like 'sim-*') { $info.EnvironmentVariables['PSSQLITE_SIMULER_VERSION'] = $conf.Substring(4) }
        Write-Host "=== Configuration $conf ($exe) $(Get-Date -Format HH:mm:ss)"
        $p = [Diagnostics.Process]::Start($info)
        $erreurs = $p.StandardError.ReadToEndAsync()
        while (($ligne = $p.StandardOutput.ReadLine()) -ne $null) { Write-Host "  $ligne" }
        $p.WaitForExit()
        $texteErreur = $erreurs.Result
        if ($texteErreur.Trim()) { Write-Host "  [erreur] $($texteErreur.Trim())" }
        $fichier = Join-Path $Sortie "resultats-$conf.json"
        $bilans[$conf] = if (Test-Path -LiteralPath $fichier) {
            [IO.File]::ReadAllText($fichier) | ConvertFrom-Json
        } else { [pscustomobject]@{ configuration=$conf; erreur="Aucun résultat (code $($p.ExitCode)). $texteErreur"; cas=@() } }
    }

    # Résultats regroupés et rapport.
    $tout = [ordered]@{ script=$Script; empreinte=$empreinte; debut=$debut.ToString('s'); fin=(Get-Date).ToString('s'); configurations=$bilans }
    [IO.File]::WriteAllText((Join-Path $Sortie 'resultats.json'),($tout | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
    $r = [Text.StringBuilder]::new()
    $null = $r.AppendLine('# Banc de test des lectures de PS-SQLITE').AppendLine()
    $null = $r.AppendLine("- Script : ``$Script``, SHA-256 ``$empreinte``")
    $null = $r.AppendLine("- Corpus : ``$Corpus``")
    $null = $r.AppendLine("- Du $($debut.ToString('dd/MM/yyyy HH:mm')) au $((Get-Date).ToString('dd/MM/yyyy HH:mm'))").AppendLine()
    $null = $r.AppendLine('## Synthèse').AppendLine()
    $null = $r.AppendLine('| Configuration | SQLite vue | Cas | OK | Attendu en erreur | KO | Durée | Mémoire de pointe |')
    $null = $r.AppendLine('| --- | --- | --- | --- | --- | --- | --- | --- |')
    foreach ($conf in $bilans.Keys) {
        $b = $bilans[$conf]
        $cas = @($b.cas)
        $null = $r.AppendLine(('| {0} | {1} | {2} | {3} | {4} | {5} | {6} s | {7} Mo |' -f $conf,$b.sqlite,$cas.Count,
            @($cas | Where-Object statut -eq 'OK').Count,@($cas | Where-Object statut -eq 'ATTENDU').Count,
            @($cas | Where-Object statut -eq 'KO').Count,[math]::Round($b.dureeMs/1000),[math]::Round($b.memoireMo)))
        if ($b.erreur) { $null = $r.AppendLine("|  | Erreur du banc : $($b.erreur) |  |  |  |  |  |  |") }
    }
    $null = $r.AppendLine()
    $premier = $bilans[@($bilans.Keys)[0]]
    if (@($premier.cas).Count) {
        $null = $r.AppendLine("## Matrice bases x actions ($(@($bilans.Keys)[0]))").AppendLine()
        $actions = @($premier.cas | ForEach-Object action | Select-Object -Unique)
        $null = $r.AppendLine('| Base | ' + ($actions -join ' | ') + ' |')
        $null = $r.AppendLine('| --- |' + (' --- |' * $actions.Count))
        foreach ($base in @($premier.cas | ForEach-Object base | Select-Object -Unique)) {
            $cellules = foreach ($a in $actions) {
                $c = @($premier.cas | Where-Object { $_.base -eq $base -and $_.action -eq $a })
                if (!$c.Count) { '' } else {
                    $ko = @($c | Where-Object statut -eq 'KO').Count
                    $att = @($c | Where-Object statut -eq 'ATTENDU').Count
                    $ok = @($c | Where-Object statut -eq 'OK').Count
                    (@($(if ($ok) { "$ok OK" }),$(if ($att) { "$att att." }),$(if ($ko) { "**$ko KO**" })) | Where-Object { $_ }) -join ', '
                }
            }
            $null = $r.AppendLine("| $base | " + ($cellules -join ' | ') + ' |')
        }
        $null = $r.AppendLine()
    }
    $null = $r.AppendLine('## Cas en échec (KO)').AppendLine()
    $aucun = $true
    foreach ($conf in $bilans.Keys) {
        foreach ($c in @($bilans[$conf].cas | Where-Object statut -eq 'KO')) {
            $aucun = $false
            $null = $r.AppendLine("- **$conf** · $($c.base) · $($c.objet) · $($c.action) : attendu $($c.attendu) ; obtenu $($c.obtenu).")
            if ($c.message) { $null = $r.AppendLine("  Message : ``$($c.message)``") }
            if ($c.requete) { $null = $r.AppendLine("  Reproduction : ``$($c.requete)``") }
        }
    }
    if ($aucun) { $null = $r.AppendLine('Aucun.') }
    $nonJoues = @($bilans.Values | ForEach-Object { @($_.cas) } | Where-Object statut -eq 'NON JOUÉ' | ForEach-Object { "$($_.base) · $($_.action) : $($_.obtenu)" } | Select-Object -Unique)
    if ($nonJoues.Count) {
        $null = $r.AppendLine().AppendLine('## Cas non joués').AppendLine()
        foreach ($n in $nonJoues) { $null = $r.AppendLine("- $n") }
    }
    $null = $r.AppendLine().AppendLine('## Erreurs attendues, vérifiées propres').AppendLine()
    foreach ($c in @($premier.cas | Where-Object statut -eq 'ATTENDU')) {
        $null = $r.AppendLine("- $($c.base) · $($c.objet) · $($c.action) : ``$($c.message)``")
    }
    $null = $r.AppendLine().AppendLine('---').AppendLine('Produit par claude-opus-5-5')
    [IO.File]::WriteAllText((Join-Path $Sortie 'RAPPORT-BANC.md'),$r.ToString(),[Text.UTF8Encoding]::new($true))
    Write-Host "Rapport : $(Join-Path $Sortie 'RAPPORT-BANC.md')"
    return
}

# ---------------------------------------------------------------- Exécution d'une configuration
if (-not ('BancSqlite.Reference' -as [type])) {
    Add-Type -TypeDefinition @'
namespace BancSqlite {
using System;
using System.Runtime.InteropServices;
using System.Text;
// Lectures de référence et verrou, par un accès indépendant du produit à winsqlite3.dll.
public sealed class Reference : IDisposable {
    const string L = "winsqlite3.dll";
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_open_v2(byte[] nom, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_close_v2(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_prepare_v2(IntPtr db, byte[] sql, int n, out IntPtr stmt, IntPtr reste);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_step(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern long sqlite3_column_int64(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern IntPtr sqlite3_errmsg(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern int sqlite3_exec(IntPtr db, byte[] sql, IntPtr rappel, IntPtr arg, out IntPtr erreur);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern void sqlite3_free(IntPtr p);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] static extern IntPtr sqlite3_libversion();
    IntPtr db;
    static byte[] Utf8(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
    static string Texte(IntPtr p) {
        if (p == IntPtr.Zero) return null;
        int n = 0; while (Marshal.ReadByte(p, n) != 0) n++;
        var b = new byte[n]; Marshal.Copy(p, b, 0, n);
        return Encoding.UTF8.GetString(b);
    }
    public static string Version { get { return Texte(sqlite3_libversion()); } }
    public Reference(string chemin, bool ecriture) {
        int rc = sqlite3_open_v2(Utf8(chemin), out db, ecriture ? 2 : 1, IntPtr.Zero);
        if (rc != 0) { string m = Texte(sqlite3_errmsg(db)); sqlite3_close_v2(db); db = IntPtr.Zero; throw new InvalidOperationException(m); }
    }
    public long Compter(string sql) {
        IntPtr st;
        if (sqlite3_prepare_v2(db, Utf8(sql), -1, out st, IntPtr.Zero) != 0) throw new InvalidOperationException(Texte(sqlite3_errmsg(db)));
        try {
            int rc = sqlite3_step(st);
            if (rc != 100) throw new InvalidOperationException(Texte(sqlite3_errmsg(db)));
            return sqlite3_column_int64(st, 0);
        } finally { sqlite3_finalize(st); }
    }
    public void Executer(string sql) {
        IntPtr erreur;
        if (sqlite3_exec(db, Utf8(sql), IntPtr.Zero, IntPtr.Zero, out erreur) != 0) {
            string m = Texte(erreur); sqlite3_free(erreur); throw new InvalidOperationException(m);
        }
    }
    public void Dispose() { if (db != IntPtr.Zero) { sqlite3_close_v2(db); db = IntPtr.Zero; } }
}
}
'@
}
Add-Type -AssemblyName System.Net.Http
. (Join-Path $PSScriptRoot '..\Hote-J0.ps1')
if ($PSVersionTable.PSVersion.Major -lt 6) {
    Add-Type -AssemblyName System.Web.Extensions
    $lecteurJson = [Web.Script.Serialization.JavaScriptSerializer]::new()
    $lecteurJson.MaxJsonLength = [int]::MaxValue
    $lecteurJson.RecursionLimit = 256
    # La virgule garde un tableau JSON vide ou à un élément tel quel à la sortie de la fonction.
    function ConvertFrom-BancJson([string]$Texte) { ,$lecteurJson.DeserializeObject($Texte) }
} else {
    $optionsJson = @{ AsHashtable = $true; NoEnumerate = $true; Depth = 256 }
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $optionsJson.DateKind = 'String' }
    function ConvertFrom-BancJson([string]$Texte) { ConvertFrom-Json -InputObject $Texte @optionsJson }
}
function Test-Cle($Objet,[string]$Cle) {
    if ($Objet -is [Collections.IDictionary]) { return ([Collections.IDictionary]$Objet).Contains($Cle) }
    return $null -ne $Objet.PSObject.Properties[$Cle]
}

$chrono = [Diagnostics.Stopwatch]::StartNew()
$script:garderLignes = $false
$erreurBanc = $null
$capacites = $null
$cas = [Collections.Generic.List[object]]::new()
$exceptionBrute = '(System\.\w+(\.\w+)*Exception|Exception de type|   (at|à) |StackTrace|Object reference not set|Référence d''objet non définie)'
$referencesPortees = 'pas-une-base.sqlite','vide-zero-octet.sqlite'

function Add-Cas($Base,$Objet,$Action,$Statut,$Attendu,$Obtenu,$Message,$Requete,$DureeMs) {
    $cas.Add([ordered]@{ base=$Base; objet=$Objet; action=$Action; statut=$Statut; attendu=[string]$Attendu
        obtenu=[string]$Obtenu; message=[string]$Message; requete=[string]$Requete; dureeMs=[long]$DureeMs })
    if ($Statut -eq 'KO') { Write-Host "KO  $Base · $Objet · $Action : attendu $Attendu, obtenu $Obtenu $Message" }
}

# Le banc n'écrit ni dans l'historique des requêtes ni dans les brouillons de l'utilisateur.
$env:PSSQLITE_HISTORIQUE = Join-Path $Sortie "historique-$Configuration.jsonl"
$env:PSSQLITE_BROUILLONS = Join-Path $Sortie "brouillons-$Configuration"
$serveur = Start-PsSqliteEssai -Port $Port -Base '' -Script $Script
$racine = "http://localhost:$Port"
$poignee = [Net.Http.HttpClientHandler]::new()
$poignee.CookieContainer = [Net.CookieContainer]::new()
$client = [Net.Http.HttpClient]::new($poignee)
$client.Timeout = [TimeSpan]::FromMinutes(10)

function Invoke-Banc([string]$Methode,[string]$Chemin,$Corps) {
    $demande = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($Methode),"$racine$Chemin")
    if ($null -ne $Corps) {
        $demande.Content = [Net.Http.StringContent]::new(($Corps | ConvertTo-Json -Compress -Depth 5),[Text.UTF8Encoding]::new($false),'application/json')
    }
    $reponse = $client.SendAsync($demande,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
    $type = if ($reponse.Content.Headers.ContentType) { $reponse.Content.Headers.ContentType.MediaType } else { '' }
    $resultat = @{ Statut=[int]$reponse.StatusCode; Type=$type; Json=$null; Texte=$null; Lignes=@{}; Bilan=$null
        Paquets=0; Invalides=0; Garde=[Collections.Generic.List[object]]::new() }
    $flux = $reponse.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
    $lecteur = [IO.StreamReader]::new($flux,[Text.UTF8Encoding]::new($false))
    try {
        if ($type -eq 'application/x-ndjson') {
            while ($null -ne ($ligne = $lecteur.ReadLine())) {
                if (!$ligne) { continue }
                try { $objet = ConvertFrom-BancJson $ligne } catch { $resultat.Invalides++; continue }
                if (Test-Cle $objet 'messages') { $resultat.Bilan = $objet; continue }
                $resultat.Paquets++
                $jeu = [int]$objet['jeu']
                $resultat.Lignes[$jeu] = [long]$resultat.Lignes[$jeu] + @($objet['lignes']).Count
                if ($script:garderLignes) { foreach ($l in @($objet['lignes'])) { $resultat.Garde.Add($l) } }
            }
        } else {
            $resultat.Texte = $lecteur.ReadToEnd()
            if ($type -eq 'application/json' -and $resultat.Texte) { $resultat.Json = ConvertFrom-BancJson $resultat.Texte }
        }
    } finally { $lecteur.Dispose(); $reponse.Dispose() }
    return $resultat
}

function Get-Erreur($R) {
    if ($R.Json -and (Test-Cle $R.Json 'erreur')) { return [string]$R.Json['erreur'] }
    if ($R.Bilan) {
        foreach ($m in @($R.Bilan['messages'])) { if ($m -and (Test-Cle $m 'erreur')) { return [string]$m['erreur'] } }
    }
    if ($R.Statut -ge 400) { return "HTTP $($R.Statut) $($R.Texte)" }
    return $null
}

function Test-Vivant {
    $r = Invoke-Banc GET '/api/capacites'
    return $r.Statut -eq 200
}

function Invoke-Flux([string]$Session,[string]$Sql,$Plafond) {
    $onglet = (Invoke-Banc POST '/api/modules/requete/ouvrir' @{ id=$Session }).Json['id']
    try {
        $corps = @{ id=$Session; onglet=$onglet; sql=$Sql; flux=$true }
        if ($Plafond) { $corps.plafond = $Plafond }
        $montre = [Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-Banc POST '/api/modules/requete/executer' $corps
        $r.DureeMs = $montre.ElapsedMilliseconds
        return $r
    } finally { $null = Invoke-Banc POST '/api/modules/requete/fermer' @{ id=$Session; onglet=$onglet } }
}

function Test-Lecture($Base,$Session,$Objet,$Action,[string]$Sql,$Attendu,$Reference) {
    $r = Invoke-Flux $Session $Sql $null
    $repro = "POST /api/modules/requete/executer {flux:true, sql:" + ($Sql -replace '\s+',' ') + '}'
    if ($repro.Length -gt 300) { $repro = $repro.Substring(0,300) + '…' }
    $erreur = Get-Erreur $r
    if ($r.Invalides) { Add-Cas $Base $Objet $Action 'KO' 'NDJSON valide' "$($r.Invalides) ligne(s) invalide(s)" $erreur $repro $r.DureeMs; return $r }
    if ($r.Type -eq 'application/x-ndjson' -and !$r.Bilan) { Add-Cas $Base $Objet $Action 'KO' 'bilan terminal' 'flux sans bilan' $erreur $repro $r.DureeMs; return $r }
    if ($Reference -is [string]) {
        # La lecture de référence échoue aussi : une erreur propre est attendue.
        if ($erreur -and $erreur -notmatch $exceptionBrute -and (Test-Vivant)) {
            Add-Cas $Base $Objet $Action 'ATTENDU' "erreur propre ($Reference)" 'erreur propre' $erreur $repro $r.DureeMs
        } else {
            Add-Cas $Base $Objet $Action 'KO' "erreur propre ($Reference)" $(if ($erreur) { 'erreur brute' } else { 'aucune erreur' }) $erreur $repro $r.DureeMs
        }
        return $r
    }
    if ($erreur) { Add-Cas $Base $Objet $Action 'KO' "$Attendu ligne(s)" 'erreur' $erreur $repro $r.DureeMs; return $r }
    $recu = [long]$r.Lignes[0]
    $annonce = $(if ($r.Bilan -and @($r.Bilan['jeux']).Count) { [long]@($r.Bilan['jeux'])[0]['nombre'] } else { -1 })
    if ($recu -ne $Attendu -or $annonce -ne $Attendu) {
        Add-Cas $Base $Objet $Action 'KO' "$Attendu ligne(s)" "$recu ligne(s) reçue(s), $annonce annoncée(s)" $null $repro $r.DureeMs
    } else {
        Add-Cas $Base $Objet $Action 'OK' "$Attendu ligne(s)" "$recu ligne(s)" $null $null $r.DureeMs
    }
    return $r
}

function Get-ReferenceCompte([string]$Chemin,[string]$Nom) {
    try {
        $ref = [BancSqlite.Reference]::new($Chemin,$false)
        try { return $ref.Compter('SELECT count(*) FROM "main".' + (Get-Cite $Nom)) } finally { $ref.Dispose() }
    } catch { return [string]$_.Exception.GetBaseException().Message }
}
function Get-Cite([string]$Nom) { '"' + $Nom.Replace('"','""') + '"' }

# Valeurs attendues de valeurs.sqlite, par nature, après passage par le JSON.
$valeursAttendues = [ordered]@{
    'null'={ param($v) $null -eq $v }
    'entier 2^53+1'={ param($v) "$v" -eq '9007199254740993' -and $v -is [string] }
    'entier max'={ param($v) "$v" -eq '9223372036854775807' -and $v -is [string] }
    'entier min'={ param($v) "$v" -eq '-9223372036854775808' -and $v -is [string] }
    'moins zéro'={ param($v) $v -isnot [string] -and [double]$v -eq 0 }
    'très grand'={ param($v) $v -isnot [string] -and [double]$v -eq 1.7976931348623157e308 }
    'infini'={ param($v) $v -is [string] -and "$v" -match 'inf' }
    'moins infini'={ param($v) $v -is [string] -and "$v" -match '^-.*inf' }
    'blob avec octets nuls'={ param($v) $v -isnot [string] -and $null -ne $v -and (Test-Cle $v 'base64') -and $v['base64'] -eq 'AP8AQQBC' }
    'texte vide'={ param($v) $v -is [string] -and $v.Length -eq 0 }
    'texte 1 Mo'={ param($v) $v -is [string] -and $v.Length -eq 1048576 }
    'contrôles'={ param($v) $v -eq (-join [char[]](1,2,3,9,10,13,27,31)) }
    'nul dans le texte'={ param($v) $v -eq "A$([char]0)B" }
    'emoji'={ param($v) $v -eq ([char]::ConvertFromUtf32(128512) + "`n" + [char]::ConvertFromUtf32(128104) + [char]0x200D + [char]::ConvertFromUtf32(128105) + [char]0x200D + [char]::ConvertFromUtf32(128103)) }
    'UTF-8 invalide'={ param($v) $v -is [string] }
    'date ISO'={ param($v) $v -is [string] -and $v -eq '2026-12-18T21:30:00Z' }
    'nombre en texte'={ param($v) $v -is [string] -and $v -eq '00123' }
    'réel'={ param($v) $v -isnot [string] -and [double]$v -eq 3.14159 }
    'entier'={ param($v) $v -isnot [string] -and [long]$v -eq 42 }
}

$verrou = $null
try {
    $connexion = Invoke-Banc GET ('/?jeton=' + ($serveur.Lien -replace '^.*jeton=',''))
    if ($connexion.Statut -ne 200) { throw "Connexion au serveur refusée ($($connexion.Statut))." }
    $capacites = (Invoke-Banc GET '/api/capacites').Json
    Write-Host "Configuration $Configuration : PowerShell $($PSVersionTable.PSVersion), SQLite vue $($capacites['sqlite']), DLL de référence $([BancSqlite.Reference]::Version)"

    $fichiers = @(Get-ChildItem -LiteralPath $Corpus -File -Filter '*.sqlite' | Sort-Object Name)
    if ($SansVolume) { $fichiers = @($fichiers | Where-Object Name -ne 'volume.sqlite') }
    $chemins = [Collections.Generic.List[object]]::new()
    foreach ($f in $fichiers) { $chemins.Add(@{ Nom=$f.Name; Chemin=$f.FullName }) }
    # Même base par un chemin UNC local, si le partage administratif est accessible.
    $wal = Join-Path $Corpus 'chemin avec espaces, accents et l''apostrophe é.sqlite'
    if ($wal -match '^([A-Za-z]):\\(.*)$') {
        $unc = "\\localhost\$($Matches[1])`$\$($Matches[2])"
        if (Test-Path -LiteralPath $unc) { $chemins.Add(@{ Nom='chemin UNC local'; Chemin=$unc }) }
        else { Add-Cas 'chemin UNC local' '' 'ouvrir' 'NON JOUÉ' 'partage accessible' 'partage administratif inaccessible' 'Test-Path a échoué' $unc 0 }
    }

    foreach ($fichier in $chemins) {
        $nomBase = $fichier.Nom
        $montreBase = [Diagnostics.Stopwatch]::StartNew()
        $references = @{}
        $refSchema = $null
        try {
            $ref = [BancSqlite.Reference]::new($fichier.Chemin,$false)
            try { $null = $ref.Compter('SELECT count(*) FROM sqlite_master') } finally { $ref.Dispose() }
        } catch { $refSchema = [string]$_.Exception.GetBaseException().Message }

        if ($nomBase -eq 'verrouillee.sqlite') {
            $verrou = [BancSqlite.Reference]::new($fichier.Chemin,$true)
            $verrou.Executer('BEGIN EXCLUSIVE; UPDATE t SET x = x;')
        }

        $ouvre = Invoke-Banc POST '/api/ouvrir' @{ chemin=$fichier.Chemin; lectureSeule=$true }
        if ($verrou -and $ouvre.Statut -ne 200) {
            # Base tenue par une autre connexion : l'ouverture peut échouer, proprement, puis réussir après.
            $msg = Get-Erreur $ouvre
            $statut = if ($msg -and $msg -notmatch $exceptionBrute -and (Test-Vivant)) { 'ATTENDU' } else { 'KO' }
            Add-Cas $nomBase '' 'ouvrir pendant un verrou exclusif' $statut 'erreur propre (base verrouillée)' "HTTP $($ouvre.Statut)" $msg 'POST /api/ouvrir' $montreBase.ElapsedMilliseconds
            $verrou.Dispose(); $verrou = $null
            $ouvre = Invoke-Banc POST '/api/ouvrir' @{ chemin=$fichier.Chemin; lectureSeule=$true }
        }
        if ($ouvre.Statut -ne 200) {
            $msg = Get-Erreur $ouvre
            # Le produit refuse volontairement les chemins UNC (Requete.ps1, Session.cs) : refus propre attendu.
            $refusVoulu = $fichier.Chemin.StartsWith('\\') -and $msg -match 'chemin de fichier local'
            $statut = if (($refSchema -or $refusVoulu) -and $msg -notmatch $exceptionBrute -and (Test-Vivant)) { 'ATTENDU' } else { 'KO' }
            Add-Cas $nomBase '' 'ouvrir' $statut $(if ($refSchema) { "erreur propre ($refSchema)" } else { 'ouverture' }) "HTTP $($ouvre.Statut)" $msg "POST /api/ouvrir {chemin:'$($fichier.Chemin)', lectureSeule:true}" $montreBase.ElapsedMilliseconds
            continue
        }
        $session = $ouvre.Json['id']
        try {
            $schema = Invoke-Banc GET "/api/schema?id=$session"
            if ($verrou) {
                $msg = Get-Erreur $schema
                if ($schema.Statut -ne 200 -and $msg -and $msg -notmatch $exceptionBrute -and (Test-Vivant)) {
                    Add-Cas $nomBase '' 'schéma pendant un verrou exclusif' 'ATTENDU' 'erreur propre (base verrouillée)' "HTTP $($schema.Statut)" $msg "GET /api/schema?id=…" 0
                } else {
                    Add-Cas $nomBase '' 'schéma pendant un verrou exclusif' 'KO' 'erreur propre (base verrouillée)' "HTTP $($schema.Statut)" $msg "GET /api/schema?id=…" 0
                }
                $verrou.Dispose(); $verrou = $null
                $schema = Invoke-Banc GET "/api/schema?id=$session"
            }
            if ($schema.Statut -ne 200) {
                $msg = Get-Erreur $schema
                $statut = if ($refSchema -and $msg -and $msg -notmatch $exceptionBrute -and (Test-Vivant)) { 'ATTENDU' } else { 'KO' }
                Add-Cas $nomBase '' 'schéma' $statut $(if ($refSchema) { "erreur propre ($refSchema)" } else { 'schéma lu' }) "HTTP $($schema.Statut)" $msg "GET /api/schema?id=…" 0
                continue
            }
            if ($refSchema) { Add-Cas $nomBase '' 'schéma' 'KO' "erreur ($refSchema)" 'schéma lu sans erreur' $null 'GET /api/schema' 0 }
            $complements = Invoke-Banc GET "/api/schema/complements?id=$session"
            if ($complements.Statut -ne 200) { Add-Cas $nomBase '' 'compléments' 'KO' 'HTTP 200' "HTTP $($complements.Statut)" (Get-Erreur $complements) 'GET /api/schema/complements' 0 }

            $objets = @($schema.Json)
            if ($complements.Statut -eq 200 -and $complements.Json) {
                foreach ($s in @($complements.Json['systeme'] | Where-Object { $_ })) { $objets += @{ nom=$s['nom']; type='systeme'; colonnes=@() } }
            }
            foreach ($o in $objets) {
                $nom = [string]$o['nom']; $type = [string]$o['type']
                $colonnes = @($o['colonnes'])
                $reference = Get-ReferenceCompte $fichier.Chemin $nom
                # Détail de l'explorateur, lu à l'ouverture du nœud.
                if ($type -ne 'systeme') {
                    $detail = Invoke-Banc GET ("/api/schema/objet?id=$session&nom=" + [Uri]::EscapeDataString($nom))
                    if ($detail.Statut -eq 200) { Add-Cas $nomBase $nom 'détail' 'OK' 'HTTP 200' 'HTTP 200' $null $null 0 }
                    else {
                        $msg = Get-Erreur $detail
                        $statut = if ($reference -is [string] -and $msg -and $msg -notmatch $exceptionBrute) { 'ATTENDU' } else { 'KO' }
                        Add-Cas $nomBase $nom 'détail' $statut 'HTTP 200' "HTTP $($detail.Statut)" $msg "GET /api/schema/objet?nom=$nom" 0
                    }
                }
                # Comme l'interface : sans colonne au catalogue, la lecture est refusée avant l'envoi.
                if ($type -ne 'systeme' -and !$colonnes.Count) {
                    $motif = [string]$o['erreur']
                    foreach ($action in '200 lignes','1 000 lignes','toutes les lignes') {
                        if ($reference -is [string] -and $motif -and $motif -notmatch $exceptionBrute) {
                            Add-Cas $nomBase $nom $action 'ATTENDU' "refus de l'interface ($reference)" 'refus' $motif $null 0
                        } else {
                            Add-Cas $nomBase $nom $action 'KO' 'lecture' "aucune colonne au catalogue, référence : $reference" $motif $null 0
                        }
                    }
                } else {
                    $projection = if ($colonnes.Count) { ($colonnes | ForEach-Object { Get-Cite $_['nom'] }) -join ', ' } else { '*' }
                    $source = '"main".' + (Get-Cite $nom)
                    foreach ($l in @(@{ A='200 lignes'; N=200 },@{ A='1 000 lignes'; N=1000 },@{ A='toutes les lignes'; N=$null })) {
                        $sql = "SELECT $projection`nFROM $source" + $(if ($l.N) { "`nLIMIT $($l.N)" } else { '' }) + ';'
                        $attendu = if ($reference -is [string]) { $null } elseif ($l.N) { [math]::Min([long]$l.N,[long]$reference) } else { [long]$reference }
                        $script:garderLignes = $nomBase -eq 'valeurs.sqlite' -and $nom -eq 'valeurs' -and !$l.N
                        $r = Test-Lecture $nomBase $session $nom $l.A $sql $attendu $reference
                        if ($script:garderLignes -and !(Get-Erreur $r)) {
                            $indice = [array]::IndexOf([string[]]@($colonnes | ForEach-Object { $_['nom'] }),'nature')
                            $iv = [array]::IndexOf([string[]]@($colonnes | ForEach-Object { $_['nom'] }),'v')
                            foreach ($ligne in $r.Garde) {
                                $nature = [string]@($ligne)[$indice]; $valeur = @($ligne)[$iv]
                                if (!$valeursAttendues.Contains($nature)) { continue }
                                $apercu = if ($valeur -is [string]) { '"' + $(if ($valeur.Length -gt 40) { $valeur.Substring(0,40) + '…(' + $valeur.Length + ')' } else { $valeur }) + '"' } else { ($valeur | ConvertTo-Json -Compress) }
                                if (& $valeursAttendues[$nature] $valeur) { Add-Cas $nomBase "valeurs[$nature]" 'aller-retour' 'OK' 'valeur exacte' $apercu $null $null 0 }
                                else { Add-Cas $nomBase "valeurs[$nature]" 'aller-retour' 'KO' 'valeur exacte' $apercu $null "SELECT v FROM valeurs WHERE nature='$nature'" 0 }
                            }
                        }
                        $script:garderLignes = $false
                    }
                }
                $r = Invoke-Flux $session "SELECT count(*)`nFROM `"main`".$(Get-Cite $nom);" $null
                $erreur = Get-Erreur $r
                if ($reference -is [string]) {
                    $statut = if ($erreur -and $erreur -notmatch $exceptionBrute) { 'ATTENDU' } else { 'KO' }
                    Add-Cas $nomBase $nom 'compter' $statut "erreur propre ($reference)" $(if ($erreur) { 'erreur' } else { 'aucune erreur' }) $erreur 'SELECT count(*)' $r.DureeMs
                } elseif ($erreur) { Add-Cas $nomBase $nom 'compter' 'KO' $reference 'erreur' $erreur 'SELECT count(*)' $r.DureeMs }
                else {
                    # Le flux ne garde pas les valeurs : relire le comptage au format JSON historique.
                    $j = Invoke-Banc POST '/api/executer' @{ id=$session; sql="SELECT count(*) FROM `"main`".$(Get-Cite $nom)" }
                    $valeur = if ($j.Json -and (Test-Cle $j.Json 'jeux')) { [string]@(@($j.Json['jeux'])[0]['lignes'])[0][0] } else { Get-Erreur $j }
                    $statut = if ($valeur -eq [string]$reference) { 'OK' } else { 'KO' }
                    Add-Cas $nomBase $nom 'compter' $statut $reference $valeur $null 'POST /api/executer SELECT count(*)' $r.DureeMs
                }
                if ($type -in 'table','view') {
                    $s = Invoke-Banc POST '/api/modules/requete/objet' @{ id=$session; type=$type; nom=$nom; action='script'; argument='CREATE' }
                    $sqlScript = if ($s.Json -and (Test-Cle $s.Json 'sql')) { [string]$s.Json['sql'] } else { $null }
                    if ($s.Statut -eq 200 -and $sqlScript -match '(?i)\bCREATE\b') { Add-Cas $nomBase $nom 'script CREATE' 'OK' 'CREATE' 'CREATE' $null $null 0 }
                    else { Add-Cas $nomBase $nom 'script CREATE' 'KO' 'CREATE' "HTTP $($s.Statut)" (Get-Erreur $s) "POST /api/modules/requete/objet {type:'$type', nom:'$nom', action:'script', argument:'CREATE'}" 0 }
                }
                if ($type -eq 'view') {
                    $d = Invoke-Banc POST '/api/modules/requete/objet' @{ id=$session; type='view'; nom=$nom; action='definition' }
                    $sqlVue = if ($d.Json -and (Test-Cle $d.Json 'sql')) { [string]$d.Json['sql'] } else { $null }
                    if ($d.Statut -eq 200 -and $sqlVue -match '(?i)CREATE\s+VIEW') { Add-Cas $nomBase $nom 'modifier la vue' 'OK' 'CREATE VIEW' 'CREATE VIEW' $null $null 0 }
                    else { Add-Cas $nomBase $nom 'modifier la vue' 'KO' 'CREATE VIEW' "HTTP $($d.Statut)" (Get-Erreur $d) "POST /api/modules/requete/objet {action:'definition', nom:'$nom'}" 0 }
                }
            }

            # Requêtes tapées, sur une base de structures.
            if ($nomBase -eq 'structures.sqlite') {
                $long = "SELECT '" + ('x' * 49990) + "' AS long"
                $requetes = @(
                    @{ A='select en minuscules'; Sql='select 1'; Jeux=@(1) }
                    @{ A='commentaires en tête'; Sql="  -- commentaire`n/* bloc */`n  SELECT 1 AS un"; Jeux=@(1) }
                    @{ A='point-virgule final'; Sql='SELECT 1;'; Jeux=@(1) }
                    @{ A='plusieurs instructions'; Sql='SELECT 1; SELECT 2, 3; SELECT * FROM ipk'; Jeux=@(1,1,2) }
                    @{ A='WITH'; Sql='WITH x(n) AS (VALUES (1),(2),(3)) SELECT n FROM x'; Jeux=@(3) }
                    @{ A='VALUES'; Sql="VALUES (1,'a'),(2,'b')"; Jeux=@(2) }
                    @{ A='PRAGMA table_info'; Sql='PRAGMA table_info(ipk)'; Jeux=@(2) }
                    @{ A='EXPLAIN QUERY PLAN'; Sql="EXPLAIN QUERY PLAN SELECT * FROM ipk WHERE v = 'un'"; Jeux=$null }
                    @{ A='SELECT de 50 000 caractères'; Sql=$long; Jeux=@(1) }
                    @{ A='paramètre ? non lié'; Sql='SELECT ? AS p'; Jeux='libre' }
                    @{ A='erreur de syntaxe'; Sql='SELEC 1'; Jeux='erreur' }
                    @{ A='table absente'; Sql='SELECT * FROM absente'; Jeux='erreur' }
                )
                foreach ($q in $requetes) {
                    $r = Invoke-Flux $session $q.Sql $null
                    $erreur = Get-Erreur $r
                    $obtenu = if ($erreur) { "erreur : $erreur" } else { ((@($r.Bilan['jeux']) | ForEach-Object { [long]$_['nombre'] }) -join ',') + ' ligne(s) par jeu' }
                    $vivant = Test-Vivant
                    if (!$vivant) { Add-Cas $nomBase 'requête tapée' $q.A 'KO' 'serveur en vie' 'serveur arrêté' $erreur $q.Sql 0; break }
                    if ($r.Invalides) { Add-Cas $nomBase 'requête tapée' $q.A 'KO' 'NDJSON valide' "$($r.Invalides) ligne(s) invalide(s)" $erreur $q.Sql $r.DureeMs; continue }
                    if ($q.Jeux -eq 'erreur') {
                        $statut = if ($erreur -and $erreur -notmatch $exceptionBrute) { 'ATTENDU' } else { 'KO' }
                        Add-Cas $nomBase 'requête tapée' $q.A $statut 'erreur propre' $obtenu $erreur $q.Sql $r.DureeMs
                    } elseif ($q.Jeux -eq 'libre') {
                        $statut = if (!$erreur -or $erreur -notmatch $exceptionBrute) { 'OK' } else { 'KO' }
                        Add-Cas $nomBase 'requête tapée' $q.A $statut 'erreur propre ou NULL' $obtenu $erreur $q.Sql $r.DureeMs
                    } elseif ($erreur) {
                        Add-Cas $nomBase 'requête tapée' $q.A 'KO' 'résultat' $obtenu $erreur $q.Sql $r.DureeMs
                    } else {
                        $nombres = @(@($r.Bilan['jeux']) | ForEach-Object { [long]$_['nombre'] })
                        $ok = if ($null -eq $q.Jeux) { $nombres.Count -eq 1 -and $nombres[0] -ge 1 } else { ($nombres -join ',') -eq ($q.Jeux -join ',') }
                        if ($q.A -eq 'SELECT de 50 000 caractères' -and $ok) {
                            $j = Invoke-Banc POST '/api/executer' @{ id=$session; sql=$q.Sql }
                            $ok = ([string]@(@($j.Json['jeux'])[0]['lignes'])[0][0]).Length -eq 49990
                        }
                        Add-Cas $nomBase 'requête tapée' $q.A $(if ($ok) { 'OK' } else { 'KO' }) $(if ($null -eq $q.Jeux) { 'au moins une ligne' } else { ($q.Jeux -join ',') + ' ligne(s) par jeu' }) $obtenu $null $q.Sql $r.DureeMs
                    }
                }
            }
        } catch {
            # Une erreur du banc sur une base n'empêche pas de passer aux suivantes.
            Add-Cas $nomBase '' 'erreur du banc' 'KO' 'déroulement complet' 'exception' ($_.Exception.GetBaseException().Message + ' ' + $_.InvocationInfo.PositionMessage) $null 0
        } finally {
            if ($verrou) { $verrou.Dispose(); $verrou = $null }
            $null = Invoke-Banc POST '/api/fermer' @{ id=$session }
        }
        $memoire = [math]::Round([Diagnostics.Process]::GetCurrentProcess().WorkingSet64 / 1MB)
        Write-Host ("{0,-55} {1,7} ms  {2,5} Mo" -f $nomBase,$montreBase.ElapsedMilliseconds,$memoire)
    }

    # Écriture refusée sur une base en lecture seule par attribut, ouverte en écriture par l'interface.
    $attribut = Join-Path $Corpus 'lecture-seule-attribut.sqlite'
    if (Test-Path -LiteralPath $attribut) {
        $o = Invoke-Banc POST '/api/ouvrir' @{ chemin=$attribut; lectureSeule=$false }
        if ($o.Statut -eq 200) {
            $sid = $o.Json['id']
            $r = Invoke-Flux $sid "INSERT INTO t VALUES ('non')" $null
            $erreur = Get-Erreur $r
            $statut = if ($erreur -and $erreur -notmatch $exceptionBrute) { 'ATTENDU' } else { 'KO' }
            Add-Cas 'lecture-seule-attribut.sqlite' 't' 'écriture refusée (attribut lecture seule)' $statut 'erreur propre' $(if ($erreur) { 'erreur' } else { 'écriture acceptée' }) $erreur "INSERT INTO t VALUES ('non')" $r.DureeMs
            $null = Invoke-Banc POST '/api/fermer' @{ id=$sid }
        } else {
            $msg = Get-Erreur $o
            Add-Cas 'lecture-seule-attribut.sqlite' '' 'ouvrir en écriture' $(if ($msg -and $msg -notmatch $exceptionBrute) { 'ATTENDU' } else { 'KO' }) 'ouverture ou erreur propre' "HTTP $($o.Statut)" $msg 'POST /api/ouvrir {lectureSeule:false}' 0
        }
    }
} catch {
    $erreurBanc = $_.Exception.GetBaseException().Message + ' ' + $_.InvocationInfo.PositionMessage
    Write-Host "Erreur du banc : $erreurBanc"
} finally {
    if ($verrou) { $verrou.Dispose() }
    $client.Dispose()
    try { Stop-PsSqliteEssai $serveur }
    catch { Add-Cas '(serveur)' '' 'arrêt du serveur' 'KO' 'arrêt sans erreur' 'erreur' $_.Exception.GetBaseException().Message $null 0 }
}

$process = [Diagnostics.Process]::GetCurrentProcess()
$resultat = [ordered]@{
    configuration=$Configuration; powershell=$PSVersionTable.PSVersion.ToString()
    sqlite=$(if ($capacites) { $capacites['sqlite'] } else { $null }); dureeMs=$chrono.ElapsedMilliseconds
    memoireMo=[math]::Round($process.PeakWorkingSet64 / 1MB); erreur=$erreurBanc; cas=$cas
}
[IO.File]::WriteAllText((Join-Path $Sortie "resultats-$Configuration.json"),($resultat | ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
$ko = @($cas | Where-Object { $_.statut -eq 'KO' }).Count
Write-Host "Bilan $Configuration : $($cas.Count) cas, $ko KO, $([math]::Round($chrono.Elapsed.TotalSeconds)) s"
