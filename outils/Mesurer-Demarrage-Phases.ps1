#requires -Version 5.1
<#
.SYNOPSIS
    Mesure le fichier livré dans des processus neufs, sans écoute HTTP.
.EXAMPLE
    .\outils\Mesurer-Demarrage-Phases.ps1 -Repetitions 6 | Format-Table -AutoSize
.EXAMPLE
    .\outils\Mesurer-Demarrage-Phases.ps1 -Hote 5.1 -ComparerPool | Format-List
.DESCRIPTION
    Le rang 1 est le premier de cette série. Les caches de Windows restent intacts.
    Les colonnes de durée sont en millisecondes. CscMs est inclus dans AddTypeMs.
    ComparerPool alterne l'ordre des deux variantes à chaque paire de processus.
    Seule la variante anticipée ouvre le pool pendant le chargement du script.
#>
[CmdletBinding(DefaultParameterSetName='Serie')]
param(
    [Parameter(ParameterSetName='Serie')][ValidateSet('5.1','7','Deux')][string]$Hote='Deux',
    [Parameter(ParameterSetName='Serie')][ValidateRange(1,100)][int]$Repetitions=6,
    [Parameter(ParameterSetName='Serie')][switch]$ComparerPool,
    [Parameter(ParameterSetName='Enfant',Mandatory)][guid]$Enfant,
    [Parameter(ParameterSetName='Enfant')][switch]$Anticiper
)
$entree = [Diagnostics.Stopwatch]::GetTimestamp()
$ErrorActionPreference = 'Stop'
$racine = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$travail = "$racine\.travail\demarrage"

if ($Enfant) {
    if ('PsSqlite.Session' -as [type]) { throw 'La mesure exige un processus neuf.' }
    $ancienTemp = $env:TEMP
    $ancienTmp = $env:TMP
    $env:TEMP = $env:TMP = [IO.Directory]::CreateDirectory($travail).FullName
    $processus = [Diagnostics.Process]::GetCurrentProcess()
    $baseEssai = "$racine\essais\ventes-essai.sqlite"
    $pool = $etat = $s = $null
    try {
        $debutLecture = [Diagnostics.Stopwatch]::GetTimestamp()
        $texte = [IO.File]::ReadAllText("$racine\dist\PS-SQLITE.ps1")
        $finLecture = [Diagnostics.Stopwatch]::GetTimestamp()

        # Comme tests\Contexte.ps1, retirer uniquement l'appel final du serveur.
        # Placer les deux bornes dans le texte en mémoire, sans modifier dist.
        $fin = 'Start-PsSqliteServeur'
        $appel = 'Add-Type -TypeDefinition $source'
        $code = $texte.TrimEnd()
        if (!$code.EndsWith($fin) -or !$code.Contains($appel) -or
            $code.IndexOf($appel) -ne $code.LastIndexOf($appel)) {
            throw "Le point d’entrée ou la compilation du fichier livré a changé."
        }
        $bornes = @'
$cpuAvant = $processus.TotalProcessorTime
$avantUtc = [DateTime]::UtcNow.Ticks
$avant = [Diagnostics.Stopwatch]::GetTimestamp()
Add-Type -TypeDefinition $source
$apres = [Diagnostics.Stopwatch]::GetTimestamp()
$apresUtc = [DateTime]::UtcNow.Ticks
$cpuCompilation = ($processus.TotalProcessorTime - $cpuAvant).TotalMilliseconds
'@
        $code = $code.Substring(0,$code.Length-$fin.Length).Replace($appel,$bornes)
        $debutAnalyse = [Diagnostics.Stopwatch]::GetTimestamp()
        $bloc = [scriptblock]::Create($code)
        $finAnalyse = [Diagnostics.Stopwatch]::GetTimestamp()
        if ($Anticiper) {
            $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
            $ouverture = $pool.BeginOpen($null,$null)
        }
        $debutBloc = [Diagnostics.Stopwatch]::GetTimestamp()
        . $bloc -NoBrowser -Port 8780 -Base $baseEssai -LectureSeule 6>$null
        $finBloc = [Diagnostics.Stopwatch]::GetTimestamp()
        $ressources = $chrono.Elapsed.TotalMilliseconds
        $initialisation = $tempsInitialisation.Elapsed.TotalMilliseconds
        if (!$apres -or !$requete -or !$fichiers.ContainsKey('/')) { throw 'Initialisation incomplète.' }
        $etat = New-PsSqliteEtat $Port $LectureSeule $racine $fichiers
        $finEtat = [Diagnostics.Stopwatch]::GetTimestamp()
        if ($Anticiper) { $pool.EndOpen($ouverture) }
        else {
            $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
            $pool.Open()
        }
        $finPool = [Diagnostics.Stopwatch]::GetTimestamp()
        $chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
        $s = [PsSqlite.Session]::new($chemin,$LectureSeule,$false)
        $etat.Sessions[$s.Id] = $s
        $finBase = [Diagnostics.Stopwatch]::GetTimestamp()

        # Réutiliser la fabrique de requêtes des tests sans recharger le produit.
        $aide = [scriptblock]::Create([IO.File]::ReadAllText("$racine\tests\Contexte.ps1"))
        $fabrique = $aide.Ast.Find({
            param($noeud)
            $noeud -is [Management.Automation.Language.FunctionDefinitionAst] -and
                $noeud.Name -eq 'New-PsSqliteSimulation'
        },$false)
        if (!$fabrique) { throw 'Fabrique de requêtes de test introuvable.' }
        . ([scriptblock]::Create($fabrique.Extent.Text))
        foreach ($numero in 1,2) {
            $ctx = New-PsSqliteSimulation $etat /api/schema -Parametres @{id=$s.Id}
            $debut = [Diagnostics.Stopwatch]::GetTimestamp()
            $ps = [PowerShell]::Create()
            try {
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
                $null = $ps.EndInvoke($ps.BeginInvoke())
                $recu = [Diagnostics.Stopwatch]::GetTimestamp()
                if ($ps.HadErrors) { throw $ps.Streams.Error[0] }
                $reponse = $ctx.Response
                $json = [Text.Encoding]::UTF8.GetString($reponse.OutputStream.ToArray())
                if ($reponse.StatusCode -ne 200 -or ($json | ConvertFrom-Json).nom -notcontains 'commandes') {
                    throw "Réponse de schéma incorrecte au passage $numero."
                }
                if ($numero -eq 1) {
                    $debutSchema = $debut
                    $finSchema = $recu
                    if ($reponse.Headers['Server-Timing'] -notmatch '^pssqlite;dur=(\d+)$') {
                        throw 'Chronométrage interne du schéma absent.'
                    }
                    $gestionnaire = [int]$Matches[1]
                }
            } finally {
                $ps.Dispose()
                $ctx.Request.InputStream.Dispose()
                $ctx.Response.OutputStream.Dispose()
            }
        }
        $dll = @($processus.Modules | Where-Object ModuleName -eq 'winsqlite3.dll')
        if ($dll.Count -ne 1 -or $dll[0].FileName -ne 'C:\Windows\System32\winsqlite3.dll') {
            throw "La DLL SQLite attendue dans System32 n’a pas été identifiée."
        }
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $empreinte = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($texte))).Replace('-','') }
        finally { $sha.Dispose() }
        $unite = 1000.0 / [Diagnostics.Stopwatch]::Frequency
        $mesure = [ordered]@{
            Version=$PSVersionTable.PSVersion.ToString()
            PID=$PID
            Entree=$entree
            AvantUtc=$avantUtc
            ApresUtc=$apresUtc
            LectureMs=($finLecture-$debutLecture)*$unite
            AnalyseMs=($finAnalyse-$debutAnalyse)*$unite
            AddTypeMs=($apres-$avant)*$unite
            CpuHoteAddTypeMs=$cpuCompilation
            RessourcesMs=$ressources
            AutresDefinitionsMs=(($finBloc-$debutBloc)-($apres-$avant))*$unite-$ressources
            EntreeBlocMs=($finBloc-$debutBloc)*$unite-$initialisation
            EtatMs=($finEtat-$finBloc)*$unite
            PoolMs=(($debutBloc-$finAnalyse)+($finPool-$finEtat))*$unite
            BaseMs=($finBase-$finPool)*$unite
            SchemaMs=($finSchema-$debutSchema)*$unite
            GestionnaireMs=$gestionnaire
            DeuxiemeSchemaMs=($recu-$debut)*$unite
            SondeMs=(($debutLecture-$entree)+($debutAnalyse-$finLecture)+($debutSchema-$finBase))*$unite
            TotalBrutMs=($finSchema-$entree)*$unite
            Sha256Texte=$empreinte
            HttpDisponible=[Net.HttpListener]::IsSupported
        }
        # Le bac peut refuser la redirection des canaux de processus sous .NET.
        # Transmettre les chiffres seulement après la fin des deux mesures.
        [IO.File]::WriteAllText("$travail\$Enfant.json",(ConvertTo-Json $mesure -Compress))
    } catch {
        [IO.File]::WriteAllText("$travail\$Enfant.json",$_.Exception.Message)
        throw
    } finally {
        $env:TEMP = $ancienTemp
        $env:TMP = $ancienTmp
        if ($pool) { $pool.Dispose() }
        if ($s) { $s.Dispose() }
        if ($etat) { $etat.Arret.Dispose() }
        $processus.Dispose()
    }
    return
}

function Invoke-Mesure([string]$Exe,[int]$Rang,[bool]$Avance,[bool]$ObserverCsc) {
    $lancement = [Diagnostics.ProcessStartInfo]::new()
    $lancement.FileName = $Exe
    $idMesure = [guid]::NewGuid()
    $fichier = "$travail\$idMesure.json"
    $lancement.Arguments = '-NoLogo -NoProfile -NonInteractive -File "'+$PSCommandPath+'" -Enfant '+$idMesure
    if ($Avance) { $lancement.Arguments += ' -Anticiper' }
    $lancement.UseShellExecute = $false
    $lancement.CreateNoWindow = $true
    $lancement.EnvironmentVariables['TEMP'] = $travail
    $lancement.EnvironmentVariables['TMP'] = $travail
    $vus = @{}
    $depart = [Diagnostics.Stopwatch]::GetTimestamp()
    $p = [Diagnostics.Process]::Start($lancement)
    try {
        # Garder le handle pour lire les temps système après la sortie de csc.
        # Aucun arrêt de processus observé. Écarter les fenêtres ambiguës.
        while (!$p.WaitForExit(10)) {
            if (!$ObserverCsc) { continue }
            foreach ($c in [Diagnostics.Process]::GetProcessesByName('csc')) {
                try {
                    if (!$vus.ContainsKey($c.Id)) {
                        $null = $c.Handle
                        $vus[$c.Id] = $c
                        continue
                    }
                } catch { } # Processus déjà terminé ou inaccessible.
                $c.Dispose()
            }
        }
        if (![IO.File]::Exists($fichier)) { throw "Aucun résultat de $Exe (code $($p.ExitCode))." }
        $ligne = [IO.File]::ReadAllText($fichier)
        if ($p.ExitCode -ne 0) { throw "Échec de $Exe. $ligne" }
        $m = ConvertFrom-Json -InputObject $ligne
        $candidats = @(foreach ($c in $vus.Values) {
            try {
                if ($c.HasExited -and $c.StartTime.ToUniversalTime().Ticks -ge $m.AvantUtc -and
                    $c.ExitTime.ToUniversalTime().Ticks -le $m.ApresUtc) {
                    $c
                }
            } catch { } # Le temps de csc restera inconnu.
        })
        $hoteMs = ($m.Entree-$depart)*1000.0/[Diagnostics.Stopwatch]::Frequency
        $resultat = [ordered]@{
            Version=$m.Version
            Rang=$Rang
            Pool=if ($Avance) { 'Anticipé' } else { 'Normal' }
            PID=$m.PID
            HoteMs=$hoteMs
            LectureMs=$m.LectureMs
            AnalyseMs=$m.AnalyseMs
            AddTypeMs=$m.AddTypeMs
            AvantCscMs=$null
            CscMs=$null
            ApresCscMs=$null
            CpuCscMs=$null
            CpuHoteAddTypeMs=$m.CpuHoteAddTypeMs
            RessourcesMs=$m.RessourcesMs
            AutresDefinitionsMs=$m.AutresDefinitionsMs
            EntreeBlocMs=$m.EntreeBlocMs
            EtatMs=$m.EtatMs
            PoolMs=$m.PoolMs
            BaseMs=$m.BaseMs
            SchemaMs=$m.SchemaMs
            GestionnaireMs=$m.GestionnaireMs
            TotalMs=$m.TotalBrutMs+$hoteMs-$m.SondeMs
            SondeMs=$m.SondeMs
            BrutMs=$m.TotalBrutMs+$hoteMs
            DeuxiemeSchemaMs=$m.DeuxiemeSchemaMs
            Sha256Texte=$m.Sha256Texte
            HttpDisponible=$m.HttpDisponible
        }
        if ($candidats.Count -eq 1) {
            $c = $candidats[0]
            $resultat.AvantCscMs = ($c.StartTime.ToUniversalTime().Ticks-$m.AvantUtc)/10000.0
            $resultat.CscMs = ($c.ExitTime.ToUniversalTime()-$c.StartTime.ToUniversalTime()).TotalMilliseconds
            $resultat.ApresCscMs = ($m.ApresUtc-$c.ExitTime.ToUniversalTime().Ticks)/10000.0
            $resultat.CpuCscMs = $c.TotalProcessorTime.TotalMilliseconds
        } elseif ($ObserverCsc) {
            Write-Warning "Rang $Rang, PID $($m.PID), csc.exe non isolé ($($candidats.Count) candidat(s))."
        }
        foreach ($nom in @($resultat.Keys)) {
            if ($nom -like '*Ms' -and $null -ne $resultat[$nom]) {
                $resultat[$nom] = [Math]::Round($resultat[$nom],2)
            }
        }
        [pscustomobject]$resultat
    } finally {
        foreach ($c in $vus.Values) { $c.Dispose() }
        $p.Dispose()
        [IO.File]::Delete($fichier)
    }
}

$null = [IO.Directory]::CreateDirectory($travail)
$executables = [ordered]@{}
if ($Hote -ne '7') { $executables['5.1'] = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" }
if ($Hote -ne '5.1') {
    $exe7 = Get-Command pwsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $chemin7 = if ($exe7) { $exe7.Source } else { "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe" }
    if (!(Test-Path -LiteralPath $chemin7)) { throw 'PowerShell 7 introuvable. Utilisez -Hote 5.1 pour mesurer cet hôte seul.' }
    $executables['7'] = $chemin7
}
$reference = $null
foreach ($rang in 1..$Repetitions) {
    $ordre = if (!$ComparerPool) { $false } elseif ($rang % 2) { $false,$true } else { $true,$false }
    foreach ($version in $executables.Keys) {
        foreach ($avance in $ordre) {
            $r = Invoke-Mesure $executables[$version] $rang $avance ($version -eq '5.1')
            if (!$r.Version.StartsWith("$version.")) { throw "Version inattendue de PowerShell $($r.Version)." }
            if ($reference -and $reference -ne $r.Sha256Texte) { throw 'Le fichier livré a changé pendant la série.' }
            $reference = $r.Sha256Texte
            $r
        }
    }
}
