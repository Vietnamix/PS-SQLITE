BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    if (!('EspionFlux' -as [type])) {
        Add-Type -TypeDefinition @'
public class EspionFlux : System.IO.MemoryStream {
    public System.Action AuPremier;
    public override void Write(byte[] tampon, int debut, int nombre) {
        base.Write(tampon, debut, nombre);
        var action = AuPremier;
        AuPremier = null;
        if (action != null) action();
    }
}
'@
    }
    if (!('EspionMotif' -as [type])) {
        Add-Type -TypeDefinition @'
public class EspionMotif : System.IO.MemoryStream {
    public string Motif;
    public System.Action Action;
    public override void Write(byte[] tampon, int debut, int nombre) {
        base.Write(tampon, debut, nombre);
        var action = Action;
        if (action != null && System.Text.Encoding.UTF8.GetString(tampon, debut, nombre).Contains(Motif)) {
            Action = null;
            action();
        }
    }
}
'@
    }
    # Possibilités de la DLL réelle, indépendantes de PSSQLITE_SIMULER_VERSION.
    $sonde=[PsSqlite.Connexion]::new(':memory:',$false,$true)
    try {
        $versionReelle=[version][string]$sonde.Lire('SELECT sqlite_version()')[0][0]
        $fts5=$true
        try { $null=$sonde.Lire('CREATE VIRTUAL TABLE temp.sonde USING fts5(x)') } catch { $fts5=$false }
    } finally { $sonde.Dispose() }
    $versionVue=(ConvertFrom-Json -InputObject ([PsSqlite.Connexion]::Capacites('essai',$false,$racine))).version

    $sqlRiche=@'
CREATE TABLE "petit enfant"(id INTEGER PRIMARY KEY, enfant_id INTEGER REFERENCES enfant(id));
CREATE TABLE enfant(id INTEGER PRIMARY KEY AUTOINCREMENT, parent_id INTEGER REFERENCES parent(id), valeur);
CREATE TABLE parent(id INTEGER PRIMARY KEY, nom TEXT);
CREATE TABLE "a b ""c"""(x, y BLOB, z REAL);
CREATE TABLE "l'apostrophe"(k TEXT PRIMARY KEY, v) WITHOUT ROWID;
CREATE TABLE sansalias(a TEXT, b);
CREATE TABLE colrowid(rowid TEXT, _rowid_ TEXT, oid TEXT, v);
CREATE TABLE oidlibre(rowid TEXT, _rowid_ TEXT, v);
CREATE TABLE cyc1(id INTEGER PRIMARY KEY, c2 REFERENCES cyc2(id));
CREATE TABLE cyc2(id INTEGER PRIMARY KEY, c1 REFERENCES cyc1(id));
CREATE TABLE auto(id INTEGER PRIMARY KEY, pere REFERENCES auto(id));
CREATE TABLE données(clé INTEGER PRIMARY KEY DESC, texte TEXT COLLATE NOCASE);
CREATE TABLE u(a UNIQUE, b);
CREATE TABLE valeurs(v);
CREATE TABLE reels(r REAL);
CREATE TABLE commentaire(a) -- fin
;
CREATE VIEW v2 AS SELECT * FROM v1 WHERE nom <> 'v3';
CREATE VIEW v1 AS SELECT * FROM parent;
CREATE VIEW "v'3" AS SELECT count(*) AS n FROM v2;
CREATE INDEX ix_enfant ON enfant(parent_id);
CREATE UNIQUE INDEX ux ON parent(nom) WHERE nom IS NOT NULL;
CREATE INDEX ix_expr ON "a b ""c"""(lower(x));
CREATE TRIGGER tr AFTER INSERT ON parent BEGIN UPDATE parent SET nom = nom WHERE id = new.id; END;
CREATE TRIGGER tr_vue INSTEAD OF INSERT ON v1 BEGIN INSERT INTO parent(nom) VALUES (new.nom); END;
CREATE VIEW vcom AS SELECT a FROM commentaire -- fin de vue
;
CREATE INDEX ixcom ON commentaire(a) -- index
;
INSERT INTO parent VALUES (1,'un'),(2,'l''apostrophe'),(3,NULL),(5,'cinq');
INSERT INTO enfant(parent_id,valeur) VALUES (1,'a'),(2,'b'),(3,NULL),(5,X'00');
INSERT INTO "petit enfant" VALUES (10,1),(11,4);
INSERT INTO "a b ""c""" VALUES (1,X'00FF10',2.5),(NULL,NULL,NULL),('Texte','',-1.25);
INSERT INTO "l'apostrophe" VALUES ('k1',1),('k''2',X'AB');
INSERT INTO sansalias(rowid,a,b) VALUES (10,'dix',1),(5,'cinq',2),(100,'cent',3);
INSERT INTO colrowid VALUES ('r','_r','o',1);
INSERT INTO oidlibre(oid,rowid,_rowid_,v) VALUES (7,'r','_r',1),(3,'s','_s',2);
INSERT INTO cyc1 VALUES (1,NULL); INSERT INTO cyc2 VALUES (1,1); UPDATE cyc1 SET c2=1;
INSERT INTO auto VALUES (2,1),(1,NULL),(3,3);
INSERT INTO données(rowid,clé,texte) VALUES (100,1,'Été'),(50,2,'été'),(75,3,NULL);
INSERT INTO u VALUES (1,'x'),(2,'y');
INSERT INTO commentaire VALUES (1);
'@
    $sqlValeurs=@'
INSERT INTO valeurs(v) VALUES (NULL),(-9223372036854775808),(9223372036854775807),(9007199254740992),(9007199254740993),
(-9007199254740993),(0.1),(-0.0),(0.0),(1e308),(5e-324),(2.2250738585072014e-308),(1e999),(-1e999),
('l''apostrophe'),('a'||char(0)||'b'),(char(13,10)),(char(9)||'tab'||char(127)),('émoji 😀 àéîõü'),
(CAST(X'FF00FE41' AS TEXT)),(X''),(''),(X'00FF'),(-268199926108067.125),(100.0),(1e21),(123.456),(0.30000000000000004),
('--'||char(10)||'/* */ ; ''');
'@
    $sqlRiche+="`n"+$sqlValeurs+"`nUPDATE sqlite_sequence SET seq = 1000 WHERE name='enfant';"
    if ($versionReelle -ge [version]'3.31.0') {
        $sqlRiche+="`nCREATE TABLE gen(a INTEGER, b INTEGER GENERATED ALWAYS AS (a*2) VIRTUAL, c TEXT GENERATED ALWAYS AS (upper(d)) STORED, d TEXT);"
        $sqlRiche+="`nINSERT INTO gen(a,d) VALUES (1,'x'),(2,'y');"
    }
    if ($versionReelle -ge [version]'3.37.0') {
        $sqlRiche+="`nCREATE TABLE st(i INTEGER, t TEXT, r REAL, b BLOB, a ANY) STRICT;"
        $sqlRiche+="`nINSERT INTO st VALUES (1,'t',1.5,X'01',3),(NULL,NULL,NULL,NULL,'x');"
    }
    if ($fts5) {
        $sqlRiche+="`nCREATE VIRTUAL TABLE ft USING fts5(texte);"
        $sqlRiche+="`nINSERT INTO ft VALUES ('bonjour le monde');"
        # Préfixée par une table virtuelle, mais ordinaire : elle reste dans le script.
        $sqlRiche+="`nCREATE TABLE ft_notes(k PRIMARY KEY, v) WITHOUT ROWID;"
        $sqlRiche+="`nINSERT INTO ft_notes VALUES ('n1',1);"
    }
    $sqlRiche+="`nANALYZE;"

    function New-Travail { -join (1..32 | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) }) }
    function Read-Paquets([string]$Texte) {
        @($Texte -split "`n" | Where-Object { $_ } | ForEach-Object { ConvertFrom-Json -InputObject $_ })
    }
    function Invoke-Generation([hashtable]$Corps) {
        Invoke-PsSqliteSimulation $etat /api/modules/scripts/generer (ConvertTo-Json -InputObject $Corps -Compress -Depth 5)
    }
    function Get-Catalogue([string]$Id) {
        $r=Invoke-PsSqliteSimulation $etat /api/modules/scripts/objets -Parametres @{id=$Id}
        if ($r.StatusCode -ne 200) { throw "objets $($r.StatusCode) $($r.Texte)" }
        ConvertFrom-Json -InputObject $r.Texte
    }
    # Tous les objets du catalogue et les options par défaut, sauf mention contraire.
    function New-Corps([string]$Id,[hashtable]$Options=@{}) {
        $cat=Get-Catalogue $Id
        $corps=@{id=$Id; travail=(New-Travail)
            tables=@($cat.tables | ForEach-Object { $_.nom }); vues=@($cat.vues | ForEach-Object { $_.nom })
            index=@($cat.index | ForEach-Object { $_.nom }); declencheurs=@($cat.declencheurs | ForEach-Object { $_.nom })}
        foreach ($cle in $Options.Keys) { $corps[$cle]=$Options[$cle] }
        $corps
    }
    function Get-Script([hashtable]$Corps) {
        $r=Invoke-Generation $Corps
        if ($r.StatusCode -ne 200) { throw "generer $($r.StatusCode) $($r.Texte)" }
        $paquets=Read-Paquets $r.Texte
        $fin=$paquets[-1]
        if (!$fin.fin) { throw "Génération en échec : $($fin.erreur)" }
        [pscustomobject]@{Texte=(-join @($paquets | ForEach-Object { $_.texte })); Fin=$fin; Paquets=$paquets}
    }
    function New-Base([string]$Nom,[string]$Sql,[scriptblock]$Remplir,[switch]$Fermee) {
        $chemin=Join-Path $dossier $Nom
        $c=[PsSqlite.Connexion]::new($chemin,$false,$true)
        try {
            if ($Sql) { $null=$c.Lire($Sql) }
            if ($Remplir) { & $Remplir $c }
        } finally { $c.Dispose() }
        if ($Fermee) { return $chemin }
        Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin}
    }
    function Add-Valeurs($c) {
        $i=$c.Preparer('INSERT INTO valeurs(v) VALUES (?1)')
        try {
            $i.Lier(1,((1..300 | ForEach-Object { "ligne $_" }) -join "`n")); $null=$i.Avancer(); $i.Reinitialiser()
            # Plus de 1 000 termes concaténés : au-delà de la profondeur d'expression de SQLite sans regroupement.
            $i.Lier(1,((1..2000 | ForEach-Object { 'a' }) -join [char]1)); $null=$i.Avancer(); $i.Reinitialiser()
            $alea=[Random]::new(20261220)
            for ($k=0; $k -lt 1500; $k++) {
                $octets=[byte[]]::new(8)
                $alea.NextBytes($octets)
                $d=[BitConverter]::ToDouble($octets,0)
                if ([double]::IsNaN($d)) { continue }
                $i.Lier(1,$d); $null=$i.Avancer(); $i.Reinitialiser()
            }
        } finally { $i.Dispose() }
        $null=$c.Lire("INSERT INTO reels(r) SELECT v FROM valeurs WHERE typeof(v) IN ('real','integer')")
    }
    function Invoke-Script([string]$Texte,[string]$Cible) {
        if (!$Cible) { $Cible=Join-Path $dossier ('cible-'+[guid]::NewGuid().ToString('N')+'.sqlite') }
        $c=[PsSqlite.Connexion]::new($Cible,$false,$true)
        try { $null=$c.Lire($Texte) } finally { $c.Dispose() }
        $Cible
    }
    function Get-Schema([string]$Chemin) {
        $c=[PsSqlite.Connexion]::new($Chemin,$true,$false)
        try {
            (@($c.Lire("SELECT type,name,tbl_name,sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_stat%' ORDER BY type,name") |
                ForEach-Object { ($_[0],$_[1],$_[2],(([string]$_[3]) -replace '\s+',' ').Trim()) -join ' | ' })) -join "`n"
        } finally { $c.Dispose() }
    }
    # Tables comparables : ni virtuelles, ni auxiliaires de leur module, ni statistiques.
    function Get-Tables([string]$Chemin) {
        $c=[PsSqlite.Connexion]::new($Chemin,$true,$false)
        try {
            $lignes=$c.Lire("SELECT name,sql FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_stat%' ORDER BY name")
            $exclues=@{}
            foreach ($l in $lignes) {
                if ([string]$l[1] -match '^\s*CREATE\s+VIRTUAL') {
                    $exclues[[string]$l[0]]=$true
                    foreach ($s in 'data','idx','content','docsize','config','segments','segdir','stat','node','rowid','parent') { $exclues["$($l[0])_$s"]=$true }
                }
            }
            @($lignes | ForEach-Object { [string]$_[0] } | Where-Object { !$exclues.ContainsKey($_) })
        } finally { $c.Dispose() }
    }
    # Lignes avec leur type et leur valeur exacte : rowid, typeof, hex ou bits du réel.
    function Get-Lignes([string]$Chemin,[string]$Table) {
        $c=[PsSqlite.Connexion]::new($Chemin,$true,$false)
        try {
            $id='"'+$Table.Replace('"','""')+'"'
            $infos=$c.Lire("PRAGMA table_xinfo($id)")
            if ($infos.Count -eq 0) { $infos=$c.Lire("PRAGMA table_info($id)") }
            $expressions=[Collections.Generic.List[string]]::new()
            if ($Table -ne 'sqlite_sequence') {
                try { $null=$c.Lire("SELECT rowid FROM $id LIMIT 0"); $expressions.Add('rowid') } catch { }
            }
            foreach ($r in $infos) {
                $col='"'+([string]$r[1]).Replace('"','""')+'"'
                $expressions.Add("typeof($col)")
                $expressions.Add("CASE typeof($col) WHEN 'real' THEN $col ELSE hex($col) END")
            }
            $ordre=(1..$expressions.Count) -join ','
            (@($c.Lire("SELECT $($expressions -join ',') FROM $id ORDER BY $ordre") | ForEach-Object {
                (@($_ | ForEach-Object { if ($_ -is [double]) { 'R'+[BitConverter]::DoubleToInt64Bits($_) } else { [string]$_ } })) -join '|'
            })) -join "`n"
        } finally { $c.Dispose() }
    }
    function Assert-Identiques([string]$Source,[string]$Cible,[string[]]$Tables) {
        Get-Schema $Cible | Should -BeExactly (Get-Schema $Source)
        if (!$Tables) { $Tables=Get-Tables $Source }
        foreach ($table in $Tables) {
            Get-Lignes $Cible $table | Should -BeExactly (Get-Lignes $Source $table) -Because "table $table"
        }
    }
    function Get-Partiels { @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like '*.partiel*') }
}

Describe 'Génération de scripts d''une base' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8793 $false $racine $fichiers
        $dossier=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null=New-Item -ItemType Directory -Path $dossier
    }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'présente le catalogue des objets scriptables, sans objets internes ni tables auxiliaires' {
        $base=New-Base 'riche.sqlite' $sqlRiche
        $cat=Get-Catalogue $base.id
        $noms=@($cat.tables | ForEach-Object { $_.nom })
        $noms[0..2] | Should -Be @('petit enfant','enfant','parent')
        $noms | Should -Contain 'données'
        $noms | Should -Contain "l'apostrophe"
        $noms | Should -Not -Contain 'sqlite_sequence'
        $noms | Should -Not -Contain 'sqlite_stat1'
        ($cat.tables | Where-Object nom -eq "l'apostrophe").sansRowid | Should -BeTrue
        ($cat.tables | Where-Object nom -eq 'enfant').autoincrement | Should -BeTrue
        ($cat.tables | Where-Object nom -eq 'parent').autoincrement | Should -BeFalse
        if ($fts5) {
            $ft=$cat.tables | Where-Object nom -eq 'ft'
            $ft.virtuelle | Should -BeTrue
            $ft.module | Should -BeExactly 'fts5'
            $noms | Should -Not -Contain 'ft_data'
            $noms | Should -Not -Contain 'ft_config'
            ($cat.tables | Where-Object nom -eq 'ft_notes').sansRowid | Should -BeTrue
        }
        if ($versionReelle -ge [version]'3.37.0') {
            ($cat.tables | Where-Object nom -eq 'st').strict | Should -Be ($versionVue -ge 3037000)
        }
        @($cat.vues | ForEach-Object { $_.nom }) | Should -Be @('v2','v1',"v'3",'vcom')
        @($cat.index | ForEach-Object { $_.nom }) | Should -Be @('ix_enfant','ux','ix_expr','ixcom')
        ($cat.index | Where-Object nom -eq 'ux').unique | Should -BeTrue
        ($cat.index | Where-Object nom -eq 'ux').table | Should -BeExactly 'parent'
        ($cat.index | Where-Object nom -eq 'ix_enfant').unique | Should -BeFalse
        @($cat.declencheurs | ForEach-Object { "$($_.nom)/$($_.table)" }) | Should -Be @('tr/parent','tr_vue/v1')
        $cat.sequence | Should -BeTrue
        (Invoke-PsSqliteSimulation $etat /api/modules/scripts/objets -Parametres @{id='inconnue'}).StatusCode | Should -Be 404
    }

    It 'recrée à l''identique schéma et données, dans l''ordre attendu' {
        $base=New-Base 'riche.sqlite' $sqlRiche { param($c) Add-Valeurs $c }
        $s=Get-Script (New-Corps $base.id)
        $texte=$s.Texte
        $texte | Should -Match '^-- Script généré par PS-SQLITE '
        $texte | Should -Match "(?m)^-- Base : riche\.sqlite · SQLite "
        $texte.Contains("`r") | Should -BeFalse
        $texte | Should -Not -Match 'sqlite_stat'
        $s.Fin.caracteres | Should -Be $texte.Length
        # Enveloppe : PRAGMA, transaction, puis l'inverse à la fin.
        $instructions=@($texte -split "`n" | Where-Object { $_ -and $_ -notmatch '^--' })
        $instructions[0..1] | Should -Be @('PRAGMA foreign_keys=OFF;','BEGIN TRANSACTION;')
        $instructions[-2..-1] | Should -Be @('COMMIT;','PRAGMA foreign_keys=ON;')
        # Tables parents avant enfants, données avant index, puis vues dans l'ordre de dépendance, puis déclencheurs.
        $position={ param($motif) $texte.IndexOf($motif,[StringComparison]::Ordinal) }
        (& $position 'CREATE TABLE parent') | Should -BeLessThan (& $position 'CREATE TABLE enfant')
        (& $position 'CREATE TABLE enfant') | Should -BeLessThan (& $position 'CREATE TABLE "petit enfant"')
        (& $position 'INSERT INTO "parent"') | Should -BeLessThan (& $position 'INSERT INTO "enfant"')
        (& $position 'INSERT INTO "enfant"') | Should -BeLessThan (& $position 'INSERT INTO "petit enfant"')
        # Le corps d'un déclencheur peut contenir INSERT : seules les instructions en début de ligne comptent.
        ([regex]::Matches($texte,'(?m)^INSERT INTO ') | Select-Object -Last 1).Index | Should -BeLessThan ([regex]::Match($texte,'(?m)^CREATE (?:UNIQUE )?INDEX ').Index)
        (& $position 'CREATE INDEX ix_expr') | Should -BeLessThan (& $position 'CREATE VIEW')
        (& $position 'CREATE VIEW v1') | Should -BeLessThan (& $position 'CREATE VIEW v2')
        (& $position 'CREATE VIEW v2') | Should -BeLessThan (& $position 'CREATE VIEW "v''3"')
        (& $position 'CREATE VIEW "v''3"') | Should -BeLessThan (& $position 'CREATE TRIGGER tr ')
        (& $position 'CREATE TRIGGER tr ') | Should -BeLessThan (& $position 'CREATE TRIGGER tr_vue')
        # SQLite garde le commentaire final d'une vue ou d'un index : il ne doit pas absorber le point-virgule.
        $texte | Should -Match "CREATE VIEW vcom AS SELECT a FROM commentaire -- fin de vue\n;"
        $texte | Should -Match "CREATE INDEX ixcom ON commentaire\(a\) -- index\n;"
        # Colonnes générées jamais insérées ; rowid conservé sans alias ; WITHOUT ROWID sans rowid.
        if ($versionReelle -ge [version]'3.31.0') { $texte | Should -Match 'INSERT INTO "gen" \("rowid","a","d"\) VALUES' }
        $texte | Should -Match 'INSERT INTO "sansalias" \("rowid","a","b"\) VALUES'
        $texte | Should -Match 'INSERT INTO "oidlibre" \("oid","rowid","_rowid_","v"\) VALUES'
        $texte | Should -Match 'INSERT INTO "données" \("rowid","clé","texte"\) VALUES'
        $texte | Should -Match 'INSERT INTO "l''apostrophe" \("k","v"\) VALUES'
        $texte | Should -Match 'INSERT INTO "parent" \("id","nom"\) VALUES'
        # Compteur AUTOINCREMENT rétabli après les données.
        $texte | Should -Match 'DELETE FROM "sqlite_sequence" WHERE "name" IN \(''enfant''\);'
        $texte | Should -Match 'INSERT INTO "sqlite_sequence" \("name","seq"\) VALUES\n\(''enfant'',1000\);'
        # Avertissements : en tête du script et dans le bilan.
        $avertissements=@($s.Fin.avertissements)
        ($avertissements -join "`n") | Should -Match 'cycle entre « cyc1 », « cyc2 »'
        ($avertissements -join "`n") | Should -Match '« colrowid » : rowid non conservé'
        if ($fts5) {
            ($avertissements -join "`n") | Should -Match 'table virtuelle « ft » \(module fts5\)'
            $texte | Should -Match 'CREATE VIRTUAL TABLE ft USING fts5\(texte\);'
            $texte | Should -Not -Match 'INSERT INTO "ft"'
            $texte | Should -Not -Match 'CREATE TABLE ''?ft_data'
        }
        ([regex]::Matches($texte,'(?m)^-- Attention : ')).Count | Should -Be $avertissements.Count
        $s.Fin.tables | Should -Be (Get-Catalogue $base.id).tables.Count
        $s.Fin.vues | Should -Be 4
        $s.Fin.index | Should -Be 4
        $s.Fin.declencheurs | Should -Be 2
        $cible=Invoke-Script $texte
        Assert-Identiques (Join-Path $dossier 'riche.sqlite') $cible
        $c=[PsSqlite.Connexion]::new($cible,$true,$false)
        try { $c.Lire('SELECT n FROM "v''3"')[0][0] | Should -Be 3 } finally { $c.Dispose() }
    }

    It 'écrit chaque valeur sous une forme relue à l''identique, indépendante de la version de PowerShell' {
        $base=New-Base 'valeurs.sqlite' ("CREATE TABLE valeurs(v); CREATE TABLE reels(r REAL);`n"+$sqlValeurs) { param($c) Add-Valeurs $c }
        $s=Get-Script (New-Corps $base.id @{lignesParInsert=1})
        $texte=$s.Texte
        foreach ($attendu in '(1,NULL)','(2,-9223372036854775808)','(3,9223372036854775807)','(7,0.1)','(8,-0.0)','(9,0.0)',
                            '(13,1e999)','(14,-1e999)','(15,''l''''apostrophe'')','(16,''a''||char(0)||''b'')','(17,char(13,10))',
                            '(18,char(9)||''tab''||char(127))','(19,''émoji 😀 àéîõü'')','(20,CAST(X''FF00FE41'' AS TEXT))',
                            '(21,X'''')','(22,'''')','(23,X''00FF'')','(24,-268199926108067.12)','(25,100.0)','(26,1e+21)',
                            '(27,123.456)','(28,0.30000000000000004)','(29,''--''||char(10)||''/* */ ; '''''')') {
            $texte.Contains("INSERT INTO ""valeurs"" (""rowid"",""v"") VALUES`n$attendu;") | Should -BeTrue -Because $attendu
        }
        # Lignes multiples : une seule concaténation ; très nombreux caractères de contrôle : arbre de parenthèses.
        $texte | Should -Match "'ligne 1'\|\|char\(10\)\|\|'ligne 2'"
        $texte | Should -Match "\)\|\|\("
        $c=[PsSqlite.Connexion]::new((Join-Path $dossier 'valeurs.sqlite'),$true,$false)
        try { $nombre=$c.Lire('SELECT count(*) FROM valeurs')[0][0] } finally { $c.Dispose() }
        ([regex]::Matches($texte,'(?m)^INSERT INTO "valeurs"')).Count | Should -Be $nombre
        Assert-Identiques (Join-Path $dossier 'valeurs.sqlite') (Invoke-Script $texte)
    }

    It 'refait à l''identique une copie de la base d''essai, en passant par un fichier .sql UTF-8 sans BOM' {
        $empreinte=(Get-FileHash -LiteralPath $baseEssai -Algorithm SHA256).Hash
        $copie=Join-Path $dossier 'ventes copie.sqlite'
        Copy-Item -LiteralPath $baseEssai -Destination $copie
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$copie}
        $destination=Join-Path $dossier 'ventes.sql'
        $r=Invoke-Generation (New-Corps $base.id @{chemin=$destination})
        $r.StatusCode | Should -Be 200
        $paquets=Read-Paquets $r.Texte
        @($paquets | Where-Object { $_.PSObject.Properties['texte'] }).Count | Should -Be 0
        $fin=$paquets[-1]
        $fin.fin | Should -BeTrue
        $fin.chemin | Should -Be $destination
        $octets=[IO.File]::ReadAllBytes($destination)
        $fin.octets | Should -Be $octets.Length
        $octets[0] | Should -Not -Be 0xEF
        $texte=[Text.UTF8Encoding]::new($false,$true).GetString($octets)
        $texte.Contains("`r") | Should -BeFalse
        $fin.caracteres | Should -Be $texte.Length
        $fin.lignes | Should -Be 10005
        $fin.tables | Should -Be 6
        $fin.vues | Should -Be 2
        $fin.index | Should -Be 3
        Assert-Identiques $copie (Invoke-Script $texte)
        Get-Partiels | Should -BeNullOrEmpty
        (Get-FileHash -LiteralPath $baseEssai -Algorithm SHA256).Hash | Should -Be $empreinte
    }

    It 'sépare schéma seul et données seules, qui se complètent' {
        $source=New-Base 'riche.sqlite' $sqlRiche -Fermee
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$source}
        $schema=Get-Script (New-Corps $base.id @{donnees=$false})
        $schema.Texte | Should -Not -Match '(?m)^INSERT INTO'
        $schema.Texte | Should -Not -Match '"sqlite_sequence"'
        $schema.Fin.lignes | Should -Be 0
        $cible=Invoke-Script $schema.Texte
        Get-Schema $cible | Should -BeExactly (Get-Schema $source)
        $donnees=Get-Script (New-Corps $base.id @{schema=$false})
        $donnees.Texte | Should -Not -Match '(?m)^CREATE '
        $donnees.Fin.vues | Should -Be 0
        $donnees.Fin.index | Should -Be 0
        $donnees.Fin.declencheurs | Should -Be 0
        $null=Invoke-Script $donnees.Texte $cible
        Assert-Identiques $source $cible
    }

    It 'ajoute IF NOT EXISTS ou des DROP … IF EXISTS en tête, rejouables sur la même base' {
        $source=New-Base 'riche.sqlite' $sqlRiche -Fermee
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$source}
        $siAbsent=Get-Script (New-Corps $base.id @{donnees=$false; existants='si-absent'})
        $creations=([regex]::Matches($siAbsent.Texte,'(?m)^CREATE ')).Count
        $creations | Should -Be ($siAbsent.Fin.tables+$siAbsent.Fin.vues+$siAbsent.Fin.index+$siAbsent.Fin.declencheurs)
        ([regex]::Matches($siAbsent.Texte,'(?m)^CREATE (?:UNIQUE |VIRTUAL )?(?:TABLE|INDEX|VIEW|TRIGGER) IF NOT EXISTS ')).Count | Should -Be $creations
        $cible=Invoke-Script $siAbsent.Texte
        $null=Invoke-Script $siAbsent.Texte $cible
        Get-Schema $cible | Should -BeExactly (Get-Schema $source)

        $remplacer=Get-Script (New-Corps $base.id @{existants='remplacer'})
        $texte=$remplacer.Texte
        $position={ param($motif) $texte.IndexOf($motif,[StringComparison]::Ordinal) }
        (& $position 'DROP TRIGGER IF EXISTS "tr_vue";') | Should -BeLessThan (& $position 'DROP TRIGGER IF EXISTS "tr";')
        (& $position 'DROP TRIGGER IF EXISTS "tr";') | Should -BeLessThan (& $position 'DROP VIEW IF EXISTS "v''3";')
        (& $position 'DROP VIEW IF EXISTS "v''3";') | Should -BeLessThan (& $position 'DROP VIEW IF EXISTS "v2";')
        (& $position 'DROP VIEW IF EXISTS "v2";') | Should -BeLessThan (& $position 'DROP VIEW IF EXISTS "v1";')
        (& $position 'DROP VIEW IF EXISTS "v1";') | Should -BeLessThan (& $position 'DROP INDEX IF EXISTS')
        (& $position 'DROP TABLE IF EXISTS "petit enfant";') | Should -BeLessThan (& $position 'DROP TABLE IF EXISTS "enfant";')
        (& $position 'DROP TABLE IF EXISTS "enfant";') | Should -BeLessThan (& $position 'DROP TABLE IF EXISTS "parent";')
        $texte.LastIndexOf('DROP ',[StringComparison]::Ordinal) | Should -BeLessThan (& $position 'CREATE TABLE')
        $cible=Invoke-Script $texte
        $null=Invoke-Script $texte $cible
        Assert-Identiques $source $cible
    }

    It 'respecte les options de transaction, de clés étrangères, de lignes par INSERT et de sqlite_sequence' {
        $source=New-Base 'riche.sqlite' $sqlRiche -Fermee
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$source}
        # Sans PRAGMA ni transaction, avec clés étrangères actives : l'ordre parent, enfant suffit.
        $tables='parent','enfant','petit enfant','auto'
        $sans=Get-Script (New-Corps $base.id @{tables=$tables; vues=@(); index=@(); declencheurs=@(); transaction=$false; clesEtrangeres=$false; lignesParInsert=1})
        # Les avertissements d'en-tête citent ces PRAGMA : seules les instructions comptent.
        (@($sans.Texte -split "`n" | Where-Object { $_ -notmatch '^--' }) -join "`n") | Should -Not -Match 'BEGIN TRANSACTION|COMMIT;|PRAGMA foreign_keys|defer_foreign_keys'
        (@($sans.Fin.avertissements) -join "`n") | Should -Match '« auto » se référence elle-même'
        ([regex]::Matches($sans.Texte,'(?m)^INSERT INTO "parent"')).Count | Should -Be 4
        $cible=Invoke-Script $sans.Texte
        foreach ($t in $tables) { Get-Lignes $cible $t | Should -BeExactly (Get-Lignes $source $t) -Because $t }
        # Transaction sans PRAGMA foreign_keys=OFF : contrôle des clés reporté au COMMIT, cycles compris.
        $differe=Get-Script (New-Corps $base.id @{clesEtrangeres=$false; lignesParInsert=1000})
        $instructions=@($differe.Texte -split "`n" | Where-Object { $_ -and $_ -notmatch '^--' })
        $instructions[0..1] | Should -Be @('BEGIN TRANSACTION;','PRAGMA defer_foreign_keys=ON;')
        $instructions[-1] | Should -Be 'COMMIT;'
        (@($differe.Fin.avertissements) -join "`n") | Should -Match 'defer_foreign_keys=ON reporte le contrôle'
        ([regex]::Matches($differe.Texte,'(?m)^INSERT INTO "parent"')).Count | Should -Be 1
        Assert-Identiques $source (Invoke-Script $differe.Texte)
        # Sans sqlite_sequence : le compteur repart de la plus grande clé.
        $sansSequence=Get-Script (New-Corps $base.id @{sequence=$false})
        $sansSequence.Texte | Should -Not -Match '"sqlite_sequence"'
        $cible=Invoke-Script $sansSequence.Texte
        $c=[PsSqlite.Connexion]::new($cible,$true,$false)
        try { $c.Lire("SELECT seq FROM sqlite_sequence WHERE name='enfant'")[0][0] | Should -Be 4 } finally { $c.Dispose() }
    }

    It 'scripte un objet avec ses index et déclencheurs, et signale ce qui dépend d''un objet absent' {
        $base=New-Base 'riche.sqlite' $sqlRiche
        $s=Get-Script @{id=$base.id; travail=(New-Travail); tables=@('PARENT'); index=@('ux'); declencheurs=@('tr'); donnees=$false; existants='si-absent'}
        $s.Texte | Should -Match 'CREATE TABLE IF NOT EXISTS parent\(id INTEGER PRIMARY KEY, nom TEXT\);'
        $s.Texte | Should -Match 'CREATE UNIQUE INDEX IF NOT EXISTS ux ON parent\(nom\) WHERE nom IS NOT NULL;'
        $s.Texte | Should -Match 'CREATE TRIGGER IF NOT EXISTS tr AFTER INSERT ON parent'
        ([regex]::Matches($s.Texte,'(?m)^CREATE ')).Count | Should -Be 3
        @($s.Fin.avertissements).Count | Should -Be 0
        $cible=Invoke-Script $s.Texte
        $c=[PsSqlite.Connexion]::new($cible,$true,$false)
        try { @($c.Lire("SELECT name FROM sqlite_master ORDER BY name") | ForEach-Object { $_[0] }) | Should -Be @('parent','tr','ux') }
        finally { $c.Dispose() }
        $orphelin=Get-Script @{id=$base.id; travail=(New-Travail); index=@('ix_enfant'); declencheurs=@('tr_vue')}
        (@($orphelin.Fin.avertissements) -join "`n") | Should -Match "l’index « ix_enfant » porte sur « enfant », qui ne figure pas dans le script"
        (@($orphelin.Fin.avertissements) -join "`n") | Should -Match 'le déclencheur « tr_vue » porte sur « v1 »'
        $r=Invoke-Generation @{id=$base.id; travail=(New-Travail); tables=@('absente')}
        $fin=(Read-Paquets $r.Texte)[-1]
        $fin.erreur | Should -Match 'Objet introuvable : « absente »'
        $fin.PSObject.Properties['fin'] | Should -BeNullOrEmpty
    }

    It 'demande confirmation avant de remplacer un fichier existant' {
        $base=New-Base 'riche.sqlite' $sqlRiche
        $destination=Join-Path $dossier 'existe.sql'
        [IO.File]::WriteAllText($destination,'ancien')
        $corps=New-Corps $base.id @{chemin=$destination}
        $r=Invoke-Generation $corps
        $r.StatusCode | Should -Be 200
        $reponse=ConvertFrom-Json -InputObject $r.Texte
        $reponse.confirmer | Should -BeTrue
        $reponse.chemin | Should -Be $destination
        [IO.File]::ReadAllText($destination) | Should -BeExactly 'ancien'
        $corps.remplacer=$true
        $corps.travail=New-Travail
        $fin=(Read-Paquets (Invoke-Generation $corps).Texte)[-1]
        $fin.fin | Should -BeTrue
        [IO.File]::ReadAllText($destination) | Should -Match '^-- Script généré par PS-SQLITE'
        Get-Partiels | Should -BeNullOrEmpty
        # Le même script en aperçu, à la date d'en-tête près.
        $apercu=Get-Script (New-Corps $base.id)
        $fichier=[IO.File]::ReadAllText($destination)
        $apercu.Texte.Substring($apercu.Texte.IndexOf("`n")) | Should -BeExactly $fichier.Substring($fichier.IndexOf("`n"))
    }

    It 'interrompt la génération à la demande sans laisser de fichier' {
        $base=New-Base 'riche.sqlite' $sqlRiche
        $travail=New-Travail
        $destination=Join-Path $dossier 'interrompu.sql'
        $corps=New-Corps $base.id @{chemin=$destination}
        $corps.travail=$travail
        $ctx=New-PsSqliteSimulation $etat /api/modules/scripts/generer (ConvertTo-Json -InputObject $corps -Compress -Depth 5)
        $espion=[EspionFlux]::new()
        $espion.AuPremier=[Action]{ $null=[PsSqlite.Scripts]::Interrompre($travail) }.GetNewClosure()
        $ctx.Response.OutputStream=$espion
        & ([scriptblock]::Create($requete)) $ctx $etat
        $paquets=Read-Paquets ([Text.Encoding]::UTF8.GetString($espion.ToArray()))
        $paquets[0].etape | Should -Be 'lecture'
        $paquets[-1].interrompue | Should -BeTrue
        $paquets[-1].erreur | Should -Match 'interrompue'
        @($paquets | Where-Object { $_.fin }).Count | Should -Be 0
        Test-Path -LiteralPath $destination | Should -BeFalse
        Get-Partiels | Should -BeNullOrEmpty
        (Invoke-PsSqliteJson $etat /api/modules/scripts/interrompre @{travail=$travail}).interrompu | Should -BeFalse
        (Get-Script (New-Corps $base.id)).Fin.fin | Should -BeTrue
    }

    It 'interrompt en cours de données, en aperçu' {
        $base=New-Base 'grande.sqlite' "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<20000) INSERT INTO t(x) SELECT printf('%0100d',i) FROM n"
        $travail=New-Travail
        $corps=New-Corps $base.id
        $corps.travail=$travail
        $ctx=New-PsSqliteSimulation $etat /api/modules/scripts/generer (ConvertTo-Json -InputObject $corps -Compress -Depth 5)
        $espion=[EspionMotif]::new()
        $espion.Motif='"etape":"donnees"'
        $espion.Action=[Action]{ $null=[PsSqlite.Scripts]::Interrompre($travail) }.GetNewClosure()
        $ctx.Response.OutputStream=$espion
        & ([scriptblock]::Create($requete)) $ctx $etat
        $paquets=Read-Paquets ([Text.Encoding]::UTF8.GetString($espion.ToArray()))
        $paquets[-1].interrompue | Should -BeTrue
        @($paquets | Where-Object { $_.fin }).Count | Should -Be 0
        $donnees=@($paquets | Where-Object { $_.etape -eq 'donnees' })
        $donnees.Count | Should -BeGreaterThan 0
        $donnees[-1].lignes | Should -BeLessThan 20000
    }

    It 'lit une base ouverte en lecture seule sans rien y écrire' {
        $chemin=New-Base 'lecture.sqlite' $sqlRiche -Fermee
        $empreinte=(Get-FileHash -LiteralPath $chemin -Algorithm SHA256).Hash
        $date=[IO.File]::GetLastWriteTimeUtc($chemin)
        [IO.File]::SetAttributes($chemin,[IO.FileAttributes]::ReadOnly)
        try {
            $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin; lectureSeule=$true}
            $base.lectureSeule | Should -BeTrue
            $destination=Join-Path $dossier 'lecture.sql'
            $fin=(Read-Paquets (Invoke-Generation (New-Corps $base.id @{chemin=$destination})).Texte)[-1]
            $fin.fin | Should -BeTrue
            $apercu=Get-Script (New-Corps $base.id)
            $apercu.Fin.fin | Should -BeTrue
            Assert-Identiques $chemin (Invoke-Script ([IO.File]::ReadAllText($destination)))
        } finally {
            foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
            [IO.File]::SetAttributes($chemin,[IO.FileAttributes]::Normal)
        }
        (Get-FileHash -LiteralPath $chemin -Algorithm SHA256).Hash | Should -Be $empreinte
        [IO.File]::GetLastWriteTimeUtc($chemin) | Should -Be $date
        foreach ($annexe in '-journal','-wal','-shm') { Test-Path -LiteralPath "$chemin$annexe" | Should -BeFalse }
    }

    It 'refuse un aperçu trop grand en proposant un fichier' {
        $base=New-Base 'grande.sqlite' "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<5000) INSERT INTO t(x) SELECT printf('%01000d',i) FROM n"
        $r=Invoke-Generation (New-Corps $base.id)
        $paquets=Read-Paquets $r.Texte
        $fin=$paquets[-1]
        $fin.tropGrand | Should -BeTrue
        $fin.erreur | Should -Match "limite de l’aperçu \(4 194 304 caractères\) : choisissez un fichier \.sql"
        @($paquets | Where-Object { $_.fin }).Count | Should -Be 0
        (-join @($paquets | ForEach-Object { $_.texte })).Length | Should -BeLessOrEqual 4194304
        $destination=Join-Path $dossier 'grande.sql'
        (Read-Paquets (Invoke-Generation (New-Corps $base.id @{chemin=$destination})).Texte)[-1].fin | Should -BeTrue
        ([IO.FileInfo]::new($destination)).Length | Should -BeGreaterThan 4194304
    }

    It 'préserve un fichier temporaire préexistant et la destination confirmée en cas de collision' {
        $base=New-Base 'source.sqlite' 'CREATE TABLE t(x)'
        $destination=Join-Path $dossier 'sortie.sql'
        $corps=New-Corps $base.id @{chemin=$destination; remplacer=$true}
        $partiel=Join-Path $dossier ('.sortie.sql.'+$corps.travail+'.partiel')
        [IO.File]::WriteAllText($destination,'ancien script')
        [IO.File]::WriteAllText($partiel,'autre travail')
        $fin=(Read-Paquets (Invoke-Generation $corps).Texte)[-1]
        $fin.erreur | Should -Not -BeNullOrEmpty
        [IO.File]::ReadAllText($partiel) | Should -BeExactly 'autre travail'
        [IO.File]::ReadAllText($destination) | Should -BeExactly 'ancien script'
    }

    It 'restaure les longues suites de contrôles, les lots de compteurs et un compteur absent' {
        $base=New-Base 'compteurs.sqlite' @'
CREATE TABLE a(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
CREATE TABLE b(id INTEGER PRIMARY KEY AUTOINCREMENT);
CREATE TABLE c(id INTEGER PRIMARY KEY AUTOINCREMENT);
INSERT INTO a(v) VALUES (CAST(zeroblob(512) AS TEXT)||char(133,8232,8233));
INSERT INTO a(v) VALUES (replace(printf('%03000d',0),'0','é'||char(9)));
INSERT INTO b DEFAULT VALUES;
INSERT INTO c DEFAULT VALUES;
DELETE FROM sqlite_sequence WHERE name='c';
'@
        $s=Get-Script (New-Corps $base.id @{lignesParInsert=1})
        ([regex]::Matches($s.Texte,'(?m)^INSERT INTO "sqlite_sequence"')).Count | Should -Be 2
        Assert-Identiques $base.chemin (Invoke-Script $s.Texte)
    }

    It 'résout les vues sans confondre un alias et une dépendance et conserve les vues incomplètes' {
        $base=New-Base 'vues.sqlite' @'
CREATE VIEW finale AS SELECT * FROM 'intermédiaire';
CREATE VIEW intermédiaire AS SELECT count(*) AS total FROM origine;
CREATE VIEW origine AS SELECT 1 AS finale;
CREATE VIEW orpheline AS SELECT * FROM absente;
'@
        $s=Get-Script (New-Corps $base.id)
        $s.Texte.IndexOf('CREATE VIEW origine') | Should -BeLessThan $s.Texte.IndexOf('CREATE VIEW intermédiaire')
        $s.Texte.IndexOf('CREATE VIEW intermédiaire') | Should -BeLessThan $s.Texte.IndexOf('CREATE VIEW finale')
        ($s.Fin.avertissements -join ' ') | Should -Match 'orpheline'
        Assert-Identiques $base.chemin (Invoke-Script $s.Texte)
    }

    It 'conserve le même instantané en WAL si une écriture est validée après le comptage' {
        $base=New-Base 'instantane.sqlite' 'PRAGMA journal_mode=WAL; CREATE TABLE t(x); INSERT INTO t VALUES (1)'
        $corps=New-Corps $base.id
        $ctx=New-PsSqliteSimulation $etat /api/modules/scripts/generer (ConvertTo-Json -InputObject $corps -Compress)
        $espion=[EspionMotif]::new()
        $espion.Motif='"totalLignes":1'
        $espion.Action=[Action]{
            $autre=[PsSqlite.Connexion]::new($base.chemin,$false,$false)
            try { $null=$autre.Lire('INSERT INTO t VALUES (2)') } finally { $autre.Dispose() }
        }.GetNewClosure()
        $ctx.Response.OutputStream=$espion
        & ([scriptblock]::Create($requete)) $ctx $etat
        $paquets=Read-Paquets ([Text.Encoding]::UTF8.GetString($espion.ToArray()))
        $paquets[-1].fin | Should -BeTrue
        $paquets[-1].lignes | Should -Be 1
        $cible=Invoke-Script (-join @($paquets | ForEach-Object { $_.texte }))
        $c=[PsSqlite.Connexion]::new($cible,$true,$false)
        try { $c.Lire('SELECT sum(x) FROM t')[0][0] | Should -Be 1 } finally { $c.Dispose() }
        (Get-Script (New-Corps $base.id)).Fin.lignes | Should -Be 2
    }

    It 'refuse les demandes mal formées ou dangereuses sans rien écrire' {
        $base=New-Base 'riche.sqlite' $sqlRiche
        $travail=New-Travail
        $tables=@('parent')
        foreach ($cas in @(
            @{corps=@{travail='ABC'}; attendu='Identifiant de génération invalide'},
            @{corps=@{schema='oui'}; attendu='Booléen attendu pour schema'},
            @{corps=@{remplacer=1}; attendu='Booléen attendu pour remplacer'},
            @{corps=@{existants='tout'}; attendu='objets existants inconnu'},
            @{corps=@{lignesParInsert=0}; attendu='de 1 à 1 000'},
            @{corps=@{lignesParInsert=1001}; attendu='de 1 à 1 000'},
            @{corps=@{lignesParInsert=99999999999}; attendu='de 1 à 1 000'},
            @{corps=@{lignesParInsert='10'}; attendu='Nombre entier attendu'},
            @{corps=@{lignesParInsert=2.5}; attendu='Nombre entier attendu'},
            @{corps=@{tables='parent'}; attendu='Liste de noms attendue pour tables'},
            @{corps=@{vues=@(1)}; attendu='Liste de noms attendue pour vues'},
            @{corps=@{tables=@()}; attendu='Aucun objet sélectionné'},
            @{corps=@{tables=@('')}; attendu="Nom d’objet invalide"},
            @{corps=@{schema=$false; donnees=$false}; attendu='schéma, les données ou les deux'},
            @{corps=@{chemin=(Join-Path $dossier 'script.txt')}; attendu='fichier .sql'},
            @{corps=@{chemin=(Join-Path $dossier 'nul.sql')}; attendu='réservé par Windows'},
            @{corps=@{chemin=(Join-Path $dossier 'absent\script.sql')}; attendu='Dossier introuvable'},
            @{corps=@{chemin='\\serveur\partage\script.sql'}; attendu='local'},
            @{corps=@{chemin=5}; attendu='Chemin de destination attendu'}
        )) {
            $corps=@{id=$base.id; travail=$travail; tables=$tables}
            foreach ($cle in $cas.corps.Keys) { $corps[$cle]=$cas.corps[$cle] }
            $r=Invoke-Generation $corps
            $r.StatusCode | Should -Be 400 -Because ($cas.corps | ConvertTo-Json -Compress)
            (ConvertFrom-Json -InputObject $r.Texte).erreur | Should -Match ([regex]::Escape($cas.attendu))
        }
        $dossierSql=Join-Path $dossier 'dossier.sql'
        $null=New-Item -ItemType Directory -Path $dossierSql
        $r=Invoke-Generation @{id=$base.id; travail=$travail; tables=$tables; chemin=$dossierSql}
        (ConvertFrom-Json -InputObject $r.Texte).erreur | Should -Match 'désigne un dossier'
        # Une base nommée en .sql ne peut pas recevoir son propre script.
        $baseSql=New-Base 'base.sql' 'CREATE TABLE t(x)'
        $r=Invoke-Generation @{id=$baseSql.id; travail=$travail; tables=@('t'); chemin=$baseSql.chemin}
        $r.StatusCode | Should -Be 400
        (ConvertFrom-Json -InputObject $r.Texte).erreur | Should -Match 'ni la base elle-même'
        (Invoke-Generation @{id='inconnue'; travail=$travail; tables=$tables}).StatusCode | Should -Be 404
        @(Get-ChildItem -LiteralPath $dossier -Force -File | Where-Object Extension -ne '.sqlite' | Where-Object Name -ne 'base.sql') | Should -BeNullOrEmpty
        (Invoke-PsSqliteJson $etat /api/modules/scripts/interrompre @{travail=$travail}).interrompu | Should -BeFalse
    }
}
