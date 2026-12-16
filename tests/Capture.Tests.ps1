BeforeAll {
    if (!('PsSqliteCapture.ArbreCapture' -as [type])) { Add-Type -Path "$PSScriptRoot\..\outils\ArbreCapture.cs" }
    function ConvertTo-CommandeCapture([string]$Texte) {
        [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Texte))
    }
}

Describe "Fin de l’arbre isolé de capture" {
    It 'termine un descendant dont les parents sont sortis et préserve le processus voisin' {
        $exe=(Get-Command powershell.exe).Source
        $marque=Join-Path $TestDrive 'petit-enfant.txt'
        $mot=ConvertTo-CommandeCapture ('[IO.File]::WriteAllText("'+$marque+'",$PID); Start-Sleep -Seconds 30')
        $enfant=ConvertTo-CommandeCapture ('Start-Process -FilePath "'+$exe+'" -ArgumentList "-NoProfile -NonInteractive -EncodedCommand '+$mot+'" -WindowStyle Hidden')
        $parent=ConvertTo-CommandeCapture ('Start-Process -FilePath "'+$exe+'" -ArgumentList "-NoProfile -NonInteractive -EncodedCommand '+$enfant+'" -WindowStyle Hidden')
        $voisin=$arbre=$descendant=$null
        try {
            $voisin=Start-Process -FilePath $exe -ArgumentList '-NoProfile -NonInteractive -Command "Start-Sleep -Seconds 30"' -WindowStyle Hidden -PassThru
            $arbre=[PsSqliteCapture.ArbreCapture]::new($exe,"-NoProfile -NonInteractive -EncodedCommand $parent")
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            $pidEnfant=0
            do {
                if (Test-Path -LiteralPath $marque) {
                    $null=[int]::TryParse([IO.File]::ReadAllText($marque),[ref]$pidEnfant)
                }
                $racineFinie=!(Get-Process -Id $arbre.ProcessusRacine -ErrorAction SilentlyContinue)
                if ($pidEnfant -and $racineFinie) { break }
                Start-Sleep -Milliseconds 25
            } while ($chrono.Elapsed.TotalSeconds -lt 10)
            $pidEnfant | Should -BeGreaterThan 0
            $racineFinie | Should -BeTrue
            # Garder le handle du même processus et ne transmettre à Pester que des booléens.
            $descendant=Get-Process -Id $pidEnfant -ErrorAction Stop
            $null=$descendant.Handle
            $descendant.HasExited | Should -BeFalse
            $arbre.Dispose()
            $descendant.WaitForExit(5000) | Should -BeTrue
            $voisin.HasExited | Should -BeFalse
        } finally {
            try { if ($arbre) { $arbre.Dispose() } }
            finally {
                if ($descendant) { $descendant.Dispose() }
                if ($voisin) {
                    if (!$voisin.HasExited) { $voisin.Kill(); $voisin.WaitForExit() }
                    $voisin.Dispose()
                }
            }
        }
    }
}
