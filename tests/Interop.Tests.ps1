BeforeAll {
    . "$PSScriptRoot\Contexte.ps1"
}

Describe 'Interop avec la DLL de Windows' {
    It 'charge la DLL système et détecte les capacités réellement disponibles' {
        $cap=[PsSqlite.Connexion]::Capacites('test',$false,$racine) | ConvertFrom-Json
        $cap.sqlite | Should -Match '^\d+\.\d+'
        $cap.compile_options.Count | Should -BeGreaterThan 0
        if ($cap.version -ge 3030000) {
            $cap.function_list | Should -Contain 'count'
            $cap.module_list.Count | Should -BeGreaterThan 0
        }
        $dll=(Get-Process -Id $PID).Modules | Where-Object ModuleName -eq 'winsqlite3.dll'
        $dll.FileName | Should -Be (Join-Path ([Environment]::SystemDirectory) 'winsqlite3.dll')
    }

    It 'crée sans écraser, applique les PRAGMA et conserve les données après fermeture' {
        $f=Join-Path $TestDrive 'forêt et été.sqlite'
        { [PsSqlite.Session]::new($f,$false,$false) } | Should -Throw
        $s=[PsSqlite.Session]::new($f,$false,$true)
        try {
            $json=$s.Executer('PRAGMA foreign_keys; PRAGMA busy_timeout; CREATE TABLE t(id INTEGER PRIMARY KEY); INSERT INTO t DEFAULT VALUES;',$null,$null,5) | ConvertFrom-Json
            $json.jeux[0].lignes[0][0] | Should -Be 1
            $json.jeux[1].lignes[0][0] | Should -Be 5000
            $json.modifications | Should -Be 1
            $json.dernierId | Should -Be 1
        } finally { $s.Dispose() }
        { [PsSqlite.Session]::new($f,$false,$true) } | Should -Throw
        $uri=([uri]$f).AbsoluteUri+'?mode=ro'
        $c=[PsSqlite.Connexion]::new($uri,$false,$false)
        try {
            $c.LectureSeule | Should -BeTrue
            $c.Lire('SELECT count(*) FROM t')[0][0] | Should -Be 1
            { $c.Lire('INSERT INTO t DEFAULT VALUES') } | Should -Throw
            { $c.Lire('PRAGMA query_only=OFF') } | Should -Throw
            { $c.Lire("ATTACH ':memory:' AS autre") } | Should -Throw
        } finally { $c.Dispose() }
    }

    It 'lie les paramètres et conserve les types, les accents, les octets nuls et Unicode' {
        $c=[PsSqlite.Connexion]::new(':memory:',$false,$true)
        try {
            $mot="Été $([char]0) à Nîmes $([char]::ConvertFromUtf32(128578))"
            $sql='CREATE TABLE t(a,b,c,d,e); INSERT INTO t VALUES(:nom,?,@reel,?,?); SELECT :nom AS "Prénom", ?, ?;'
            $v=[object[]]@([long]::MaxValue,[byte[]]@(0,128,255),$null,[byte[]]@(),'')
            $brut=$c.Executer($sql,@{':nom'=$mot;'@reel'=1.25},$v,10)
            $brut | Should -Match '\\u0000'
            $r=($brut|ConvertFrom-Json).jeux[0].lignes[0]
            $r[0] | Should -BeExactly $mot
            $r[1].base64 | Should -BeExactly ''
            $r[2] | Should -BeExactly ''
            $ligne=$c.Lire('SELECT * FROM t')[0]
            $ligne[0] | Should -BeExactly $mot
            $ligne[1] | Should -BeOfType ([long])
            $ligne[1] | Should -Be ([long]::MaxValue)
            $ligne[2] | Should -BeOfType ([double])
            $ligne[2] | Should -Be 1.25
            [Convert]::ToBase64String($ligne[3]) | Should -BeExactly 'AID/'
            ($null -eq $ligne[4]) | Should -BeTrue
            $brut=$c.Executer('SELECT * FROM t',$null,$null,10)
            $brut | Should -Match '"9223372036854775807"'
            $brut | Should -Match '"base64":"AID/"'
            { $c.Executer('SELECT :absent',$null,$null,1) } | Should -Throw
        } finally { $c.Dispose() }
    }

    It 'réutilise une instruction préparée, efface les liaisons et retrouve un état valide après une contrainte' {
        $c=[PsSqlite.Connexion]::new(':memory:',$false,$true)
        try {
            $null=$c.Lire('CREATE TABLE t(id INTEGER PRIMARY KEY, valeur TEXT)')
            $ins=$c.Preparer('INSERT INTO t VALUES (?1,?2)')
            try {
                $ins.Lier(1,1); $ins.Lier(2,'Été')
                $ins.Avancer() | Should -BeFalse
                $ins.Reinitialiser()
                $ins.Lier(1,2)
                $ins.Avancer() | Should -BeFalse
                $ins.Reinitialiser()
                $ins.Lier(1,1)
                { $ins.Avancer() } | Should -Throw
                { $ins.Reinitialiser() } | Should -Throw
                $ins.Lier(1,3)
                $ins.Avancer() | Should -BeFalse
            } finally { $ins.Dispose() }
            { $ins.Avancer() } | Should -Throw
            { $c.Preparer('SELECT 1; SELECT 2') } | Should -Throw
            $lecture=$c.Preparer('SELECT valeur FROM t ORDER BY id')
            try {
                $lecture.Avancer() | Should -BeTrue
                $lecture.LireColonne(0) | Should -BeExactly 'Été'
                $lecture.Avancer() | Should -BeTrue
                ($null -eq $lecture.LireColonne(0)) | Should -BeTrue
            } finally { $lecture.Dispose() }
            $c.Interrompre()
            $annulee=$c.Preparer('INSERT INTO t VALUES (4,NULL)')
            try { { $annulee.Avancer() } | Should -Throw '*interrompue*' }
            finally { $annulee.Dispose() }
        } finally { $c.Dispose() }
    }

    It "annule une transaction sans perdre le signal d’interruption" {
        $f=Join-Path $TestDrive 'retour-arriere.sqlite'
        $c=[PsSqlite.Connexion]::new($f,$false,$true)
        try {
            $null=$c.Lire('CREATE TABLE t(v); BEGIN; INSERT INTO t VALUES (1)')
            $c.Interrompre()
            $c.AnnulerTransaction()
            $c.AnnulerTransaction()
            { $c.VerifierAnnulation() } | Should -Throw '*interrompue*'
            $lecteur=[PsSqlite.Connexion]::new($f,$true,$false)
            try { $lecteur.Lire('SELECT count(*) FROM t')[0][0] | Should -Be 0 }
            finally { $lecteur.Dispose() }
        } finally { $c.Dispose() }
    }

    It 'situe une erreur dans le lot en octets UTF-8 et réutilise la connexion' {
        $c=[PsSqlite.Connexion]::new(':memory:',$false,$true)
        try {
            $prefixe="SELECT 'île'; /* été */ "
            $e=$null
            try { $c.Lire($prefixe+'SELEC 2') } catch { $e=$_.Exception.GetBaseException() }
            $e.Code | Should -Be 1
            $e.Message | Should -Not -BeNullOrEmpty
            $cap=[PsSqlite.Connexion]::Capacites('test',$false,$racine) | ConvertFrom-Json
            if ($cap.positionErreur) { $e.Position | Should -Be ([Text.Encoding]::UTF8.GetByteCount($prefixe)) }
            else { $e.Position | Should -Be -1 }
            $c.Lire('SELECT 2')[0][0] | Should -Be 2
        } finally { $c.Dispose() }
    }

    It 'ne lit pas une ligne de plus au plafond et libère le verrou de lecture' {
        $f=Join-Path $TestDrive 'plafond.sqlite'
        $a=[PsSqlite.Session]::new($f,$false,$true)
        try {
            $null=$a.Executer('CREATE TABLE t(v); INSERT INTO t VALUES(1),(2);',$null,$null,1)
            $j=$a.Executer('SELECT CASE v WHEN 1 THEN v ELSE abs(-9223372036854775808) END FROM t',$null,$null,1)|ConvertFrom-Json
            $j.jeux[0].plafondAtteint | Should -BeTrue
            $b=[PsSqlite.Session]::new($f,$false,$false)
            try { $null=$b.Executer('INSERT INTO t VALUES(3)',$null,$null,1) }
            finally { $b.Dispose() }
        } finally { $a.Dispose() }
    }

    It 'interrompt le travail en cours et laisse la file et les autres sessions disponibles' {
        $a=[PsSqlite.Session]::new($baseEssai,$true,$false)
        $b=[PsSqlite.Session]::new($baseEssai,$true,$false)
        try {
            $t=$a.Lancer($longue,$null,$null,1)
            $suite=$a.Lancer('SELECT 42',$null,$null,1)
            $b.Schema() | Should -Match 'clients'
            $suite.IsCompleted | Should -BeFalse
            $a.Interrompre() | Should -BeTrue
            { $t.GetAwaiter().GetResult() } | Should -Throw
            $t.Exception.GetBaseException().Code | Should -Be 9
            $suite.GetAwaiter().GetResult() | Should -Match '\[\[42\]\]'
        } finally { $a.Dispose(); $b.Dispose() }
    }

    It 'maintient huit sessions avec des transactions et des tables temporaires indépendantes' {
        $f=Join-Path $TestDrive 'concurrence.sqlite'
        Copy-Item -LiteralPath $baseEssai -Destination $f
        $lot=[Collections.ArrayList]::new()
        try {
            foreach ($i in 1..8) {
                $s=[PsSqlite.Session]::new($f,$false,$false)
                [void]$lot.Add($s)
            }
            $travaux=foreach ($i in 0..7) {
                $lot[$i].Lancer('BEGIN; CREATE TEMP TABLE tmp AS SELECT ? AS valeur; SELECT count(*) FROM clients', $null,@($i),1)
            }
            foreach ($i in 0..7) {
                $travaux[$i].GetAwaiter().GetResult() | Should -Match '2000'
                $j=$lot[$i].Executer('SELECT valeur FROM tmp; ROLLBACK',$null,$null,2) | ConvertFrom-Json
                $j.jeux[0].lignes[0][0] | Should -Be $i
            }
        } finally { foreach ($s in $lot) { $s.Dispose() } }
    }

    It 'reconstruit le jeu de ventes et contrôle son intégrité et ses clés étrangères' {
        $f=Join-Path $TestDrive 'ventes.sqlite'
        & "$racine\essais\Creer-BaseEssai.ps1" -Chemin $f
        foreach ($chemin in $f,$baseEssai) {
            $c=[PsSqlite.Connexion]::new($chemin,$true,$false)
            try {
                $c.Lire('PRAGMA quick_check')[0][0] | Should -Be 'ok'
                $c.Lire('PRAGMA foreign_key_check').Count | Should -Be 0
                $c.Lire("SELECT count(*) FROM sqlite_master WHERE type='index' AND sql IS NOT NULL")[0][0] | Should -BeGreaterThan 2
                $c.Lire('SELECT count(*) FROM v_commandes_detail')[0][0] | Should -Be 5000
                $c.Lire('SELECT prenom FROM clients WHERE id=5')[0][0] | Should -BeExactly 'Léa'
            } finally { $c.Dispose() }
        }
    }
}
