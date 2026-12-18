BeforeAll {
    $script:Racine = Split-Path -Parent $PSScriptRoot
    $script:Sources = Get-ChildItem -LiteralPath (Join-Path $script:Racine 'src') -Recurse -File -Include *.cs,*.ps1,*.js |
        Where-Object { $_.FullName -notmatch '\\vendor\\' }
    function Get-LignesCode([string]$Motif, [string[]]$Exclus = @()) {
        $script:Sources | Where-Object { $Exclus -notcontains $_.Name } |
            Select-String -Pattern $Motif |
            Where-Object { $_.Line.Trim() -notmatch '^(//|#)' } |
            ForEach-Object { '{0}:{1}: {2}' -f $_.Filename, $_.LineNumber, $_.Line.Trim() }
    }
}

Describe 'Compatibilité avec les winsqlite3.dll anciennes de Windows 10' {
    It 'n''appelle les fonctions récentes de SQLite qu''à travers la couche protégée de Natif.cs' {
        # changes64 et total_changes64 (3.37), txn_state (3.34), error_offset (3.38).
        $directs = Get-LignesCode '\bsqlite3_(changes64|total_changes64|txn_state|error_offset)\s*\(' @('Natif.cs')
        $directs | Should -BeNullOrEmpty
    }
    It 'n''émet pas sqlite_schema, apparu en 3.33 : sqlite_master convient à toutes les versions' {
        Get-LignesCode '\bsqlite_schema\b' | Should -BeNullOrEmpty
    }
    It 'ne lit PRAGMA table_list (3.37) que dans les replis prévus' {
        $lignes = Get-LignesCode 'table_list' @('Catalogue.cs','ImportCsv.cs')
        $lignes | Should -BeNullOrEmpty
    }
    It 'ne lit PRAGMA table_xinfo (3.26) que par InfosColonnes ou avec repli sur table_info' {
        $lignes = Get-LignesCode 'table_xinfo' @('Catalogue.cs','ImportCsv.cs')
        $lignes | Should -BeNullOrEmpty
    }
    It 'ne laisse la simulation de version que baisser la version vue' {
        $natif = Get-Content -LiteralPath (Join-Path $script:Racine 'src\interop\Natif.cs') -Raw -Encoding UTF8
        $natif | Should -Match 'return v < VersionReelle \? v : VersionReelle;'
    }
}
