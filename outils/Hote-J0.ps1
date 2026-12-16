# Démarrage du fichier livré dans un pipeline indépendant, sans exposer son jeton dans un journal.
function Start-PsSqliteEssai {
    param([ValidateRange(8780,8789)][int]$Port=8788,
          [string]$Base="$PSScriptRoot\..\essais\ventes-essai.sqlite",
          [string]$Script="$PSScriptRoot\..\dist\PS-SQLITE.ps1")
    $chrono=[Diagnostics.Stopwatch]::StartNew()
    $ps=[PowerShell]::Create()
    try {
        $null=$ps.AddCommand('Set-Location').AddParameter('LiteralPath',"$PSScriptRoot\..\essais").AddStatement()
        $null=$ps.AddCommand($Script).AddParameter('NoBrowser').AddParameter('Port',$Port)
        if ($Base) { $null=$ps.AddParameter('Base',$Base).AddParameter('LectureSeule') }
        $fin=$ps.BeginInvoke()
        while (!$fin.IsCompleted -and $chrono.Elapsed.TotalSeconds -lt 30) {
            foreach ($m in $ps.Streams.Information.ReadAll()) {
                if ($m.ToString() -match 'http://localhost:\d+/\?jeton=[0-9A-F]{64}') {
                    return @{PS=$ps; Fin=$fin; Lien=$Matches[0]; Chrono=$chrono; Port=$Port}
                }
            }
            Start-Sleep -Milliseconds 15
        }
        if ($fin.IsCompleted) { $null=$ps.EndInvoke($fin) }
        throw "Le serveur ne fournit aucune URL. $($ps.Streams.Error)"
    } catch {
        $ps.Stop()
        $ps.Dispose()
        throw
    }
}

function Stop-PsSqliteEssai($Serveur) {
    if (!$Serveur) { return }
    # PowerShell.Stop déclenche le bloc finally comme un arrêt du pipeline au clavier.
    try { $Serveur.PS.Stop() } finally { $Serveur.PS.Dispose() }
    $sonde=[Net.HttpListener]::new()
    try {
        $sonde.Prefixes.Add("http://localhost:$($Serveur.Port)/")
        $sonde.Start()
    } finally { $sonde.Close() }
}
