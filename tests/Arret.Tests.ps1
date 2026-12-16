BeforeAll { . "$PSScriptRoot\Contexte.ps1" }

Describe 'Fermeture du gestionnaire avec des pipelines en vol' {
    It "exécute le nettoyage dans le finally d’un pipeline arrêté par son hôte" {
        $ps=[PowerShell]::Create()
        $signal=[Threading.ManualResetEventSlim]::new()
        $ecoute=[IO.MemoryStream]::new()
        $etat=New-PsSqliteEtat 8788 $true $racine $fichiers
        $s=[PsSqlite.Session]::new($baseEssai,$true,$false)
        $etat.Sessions[$s.Id]=$s
        $pool=[RunspaceFactory]::CreateRunspacePool(1,2)
        $fin=$null
        try {
            $pool.Open()
            $nettoyage="function Close-PsSqliteServeur {`n$((Get-Command Close-PsSqliteServeur).Definition)`n}"
            $null=$ps.AddScript({
                param($Etat,$Ecoute,$Pool,$Signal,$Nettoyage)
                . ([scriptblock]::Create($Nettoyage))
                try {
                    $Signal.Set()
                    while ($true) { [Threading.Thread]::Sleep(20) }
                } finally { Close-PsSqliteServeur $Etat $Ecoute $Pool @() }
            }.ToString()).AddArgument($etat).AddArgument($ecoute).AddArgument($pool).AddArgument($signal).AddArgument($nettoyage)
            $fin=$ps.BeginInvoke()
            $signal.Wait(5000) | Should -BeTrue
            $ps.Stop()
            try { $null=$ps.EndInvoke($fin) }
            catch {
                if ($_.Exception.GetBaseException() -isnot [System.Management.Automation.PipelineStoppedException]) { throw }
            }
            $ecoute.CanRead | Should -BeFalse
            { $s.Lancer('SELECT 1',$null,$null,1) } | Should -Throw '*Session fermée*'
        } finally {
            if ($fin -and !$fin.IsCompleted) { $ps.Stop() }
            $s.Dispose()
            $ecoute.Dispose()
            $pool.Dispose()
            $etat.Arret.Dispose()
            $ps.Dispose()
            $signal.Dispose()
        }
    }

    It 'annule, attend et libère 20 pools et sessions successifs en mémoire' {
        foreach ($cycle in 1..20) {
            $etat=New-PsSqliteEtat 8788 $true $racine $fichiers
            $s=[PsSqlite.Session]::new($baseEssai,$true,$false)
            $etat.Sessions[$s.Id]=$s
            $pool=[RunspaceFactory]::CreateRunspacePool(1,2)
            $travaux=[Collections.ArrayList]::new()
            $ecoute=[IO.MemoryStream]::new()
            $signal=[Threading.ManualResetEventSlim]::new()
            try {
                $pool.Open()
                foreach ($i in 1..4) {
                    $ps=[PowerShell]::Create()
                    $ps.RunspacePool=$pool
                    $null=$ps.AddScript({
                        param($Session,$Sql,$Signal)
                        $prochain=$Session.Lancer($Sql,$null,$null,1)
                        $Signal.Set()
                        try { $prochain.GetAwaiter().GetResult() }
                        catch { 'annulé' }
                    }.ToString()).AddArgument($s).AddArgument($longue).AddArgument($signal)
                    $t=@{PS=$ps;Fin=$null;Contexte=$null}
                    [void]$travaux.Add($t)
                    $t.Fin=$ps.BeginInvoke()
                }
                $signal.Wait(5000) | Should -BeTrue -Because "cycle $cycle"
                $travaux[0].Fin.IsCompleted | Should -BeFalse
            } finally {
                Close-PsSqliteServeur $etat $ecoute $pool $travaux
                $signal.Dispose()
            }
            $ecoute.CanRead | Should -BeFalse
            foreach ($t in $travaux) { $t.Fin.IsCompleted | Should -BeTrue }
            { $s.Lancer('SELECT 1',$null,$null,1) } | Should -Throw '*Session fermée*'
        }
    }
}
