# Démarrage du fichier livré dans un pipeline indépendant, sans exposer son jeton dans un journal.
function Start-PsSqliteEssai {
    param([ValidateRange(8780,8789)][int]$Port=8788,
          [string]$Base="$PSScriptRoot\..\essais\ventes-essai.sqlite",
          [string]$Script="$PSScriptRoot\..\dist\PS-SQLITE.ps1",
          [string]$DossierTemporaire,[switch]$MesurerDemarrage,[switch]$SansHistorique)
    $chrono=[Diagnostics.Stopwatch]::StartNew()
    # Les essais n'écrivent ni dans l'historique des requêtes ni dans les brouillons de l'utilisateur.
    if (!$env:PSSQLITE_HISTORIQUE) { $env:PSSQLITE_HISTORIQUE=Join-Path ([IO.Path]::GetTempPath()) 'ps-sqlite-historique-essais.jsonl' }
    if (!$env:PSSQLITE_BROUILLONS) { $env:PSSQLITE_BROUILLONS=Join-Path ([IO.Path]::GetTempPath()) 'ps-sqlite-brouillons-essais' }
    $ps=[PowerShell]::Create()
    $fin=$null
    $mesures=[Collections.Generic.List[string]]::new()
    try {
        $null=$ps.AddCommand('Set-Location').AddParameter('LiteralPath',"$PSScriptRoot\..\essais").AddStatement()
        $null=$ps.AddCommand($Script).AddParameter('NoBrowser').AddParameter('Port',$Port)
        if ($Base) { $null=$ps.AddParameter('Base',$Base).AddParameter('LectureSeule') }
        if ($DossierTemporaire) { $null=$ps.AddParameter('DossierTemporaire',$DossierTemporaire) }
        if ($MesurerDemarrage) { $null=$ps.AddParameter('MesurerDemarrage') }
        if ($SansHistorique) { $null=$ps.AddParameter('SansHistorique') }
        $fin=$ps.BeginInvoke()
        while (!$fin.IsCompleted -and $chrono.Elapsed.TotalSeconds -lt 30) {
            foreach ($m in $ps.Streams.Information.ReadAll()) {
                if ($m.ToString() -match 'http://localhost:\d+/\?jeton=[0-9A-F]{64}') {
                    return @{PS=$ps; Fin=$fin; Lien=$Matches[0]; Chrono=$chrono; Port=$Port
                        PretMs=$chrono.ElapsedMilliseconds; Mesures=$mesures}
                } else {
                    $mesures.Add($m.ToString())
                }
            }
            Start-Sleep -Milliseconds 15
        }
        if ($fin.IsCompleted) { $null=$ps.EndInvoke($fin) }
        throw "Le serveur ne fournit aucune URL. $($ps.Streams.Error)"
    } catch {
        if ($fin -and !$fin.IsCompleted) {
            $ps.Stop()
            try { $null=$ps.EndInvoke($fin) } catch { }
        }
        $ps.Dispose()
        throw
    }
}

function Stop-PsSqliteEssai($Serveur) {
    if (!$Serveur) { return }
    # PowerShell.Stop déclenche le bloc finally comme un arrêt du pipeline au clavier.
    try {
        $Serveur.PS.Stop()
        try { $null=$Serveur.PS.EndInvoke($Serveur.Fin) }
        catch {
            if ($_.Exception.GetBaseException() -isnot [System.Management.Automation.PipelineStoppedException]) { throw }
        }
        if ($Serveur.PS.Streams.Error.Count) { throw $Serveur.PS.Streams.Error[0] }
    } finally { $Serveur.PS.Dispose() }
    $sonde=[Net.HttpListener]::new()
    try {
        $sonde.Prefixes.Add("http://localhost:$($Serveur.Port)/")
        $sonde.Start()
    } finally { $sonde.Close() }
}
