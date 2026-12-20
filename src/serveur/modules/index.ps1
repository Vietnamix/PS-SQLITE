foreach ($operation in 'charger','valider','appliquer','interrompre','supprimer','redondances') {
    Register-PsSqliteRoute POST "/api/modules/index/$operation" {
        $operationIndex = $r.Url.AbsolutePath.Split('/')[-1]
        if ($operationIndex -eq 'interrompre') {
            if ($corps.travail -isnot [string]) { throw 'Identifiant de travail attendu.' }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=[PsSqlite.ConcepteurIndex]::Interrompre($corps.travail)}))
            return
        }
        $baseIndex = $null
        if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseIndex)) {
            Write-PsSqliteErreur 404 'Base introuvable.'
            return
        }
        # Chaîne facultative : $null devient [NullString] pour ne pas arriver en C# sous forme de chaîne vide.
        function Get-PsSqliteChaineIndex($Valeur,[string]$Champ) {
            if ($null -eq $Valeur) { return [NullString]::Value }
            if ($Valeur -isnot [string]) { throw "Chaîne attendue pour $Champ." }
            return $Valeur
        }
        function ConvertTo-PsSqliteDefinitionIndex($Source) {
            if ($Source -isnot [PSCustomObject]) { throw "Définition d’index attendue." }
            foreach ($champ in 'table','nom') {
                if ($Source.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
            }
            if ($null -ne $Source.unique -and $Source.unique -isnot [bool]) { throw 'Booléen attendu pour unique.' }
            $definition = [PsSqlite.DefinitionIndex]::new()
            $definition.Table = $Source.table
            $definition.Nom = $Source.nom
            $definition.Unique = [bool]$Source.unique
            $definition.Where = Get-PsSqliteChaineIndex $Source.where 'where'
            if ($Source.termes -isnot [array]) { throw 'Tableau de termes attendu.' }
            if ($Source.termes.Count -gt 64) { throw 'Au plus 64 termes par index.' }
            foreach ($t in $Source.termes) {
                if ($t -isnot [PSCustomObject]) { throw "Terme d’index invalide." }
                if ($null -ne $t.desc -and $t.desc -isnot [bool]) { throw 'Booléen attendu pour desc.' }
                $terme = [PsSqlite.TermeIndex]::new()
                $terme.Colonne = Get-PsSqliteChaineIndex $t.colonne 'colonne'
                $terme.Expression = Get-PsSqliteChaineIndex $t.expression 'expression'
                $terme.Collation = Get-PsSqliteChaineIndex $t.collation 'collation'
                $terme.Desc = [bool]$t.desc
                $definition.Termes.Add($terme)
            }
            return ,$definition
        }
        switch ($operationIndex) {
            'charger' {
                if ($corps.table -isnot [string]) { throw 'Nom de table attendu.' }
                Send-PsSqlite 200 $baseIndex.ChargerIndex($corps.table,(Get-PsSqliteChaineIndex $corps.index 'index'))
            }
            'valider' {
                $definition = ConvertTo-PsSqliteDefinitionIndex $corps.definition
                Send-PsSqlite 200 $baseIndex.ValiderIndex($definition,(Get-PsSqliteChaineIndex $corps.ancien 'ancien'))
            }
            'appliquer' {
                if ($baseIndex.LectureSeule) { Write-PsSqliteErreur 403 "Base en lecture seule : l’index ne peut pas être appliqué."; return }
                $definition = ConvertTo-PsSqliteDefinitionIndex $corps.definition
                $ancien = Get-PsSqliteChaineIndex $corps.ancien 'ancien'
                $ancienSql = Get-PsSqliteChaineIndex $corps.ancienSql 'ancienSql'
                if ($ancien -is [string] -and $ancienSql -isnot [string]) { throw "Définition d’origine attendue pour une modification." }
                if ($corps.travail -isnot [string]) { throw 'Identifiant de travail attendu.' }
                Send-PsSqlite 200 $baseIndex.AppliquerIndex($definition,$ancien,$ancienSql,$corps.travail)
            }
            'supprimer' {
                if ($baseIndex.LectureSeule) { Write-PsSqliteErreur 403 'Base en lecture seule.'; return }
                foreach ($champ in 'nom','sql') {
                    if ($corps.$champ -isnot [string]) { throw "Chaîne attendue pour $champ." }
                }
                Send-PsSqlite 200 $baseIndex.SupprimerIndexPropose($corps.nom,$corps.sql)
            }
            'redondances' { Send-PsSqlite 200 $baseIndex.RapportIndex() }
        }
    }
}
