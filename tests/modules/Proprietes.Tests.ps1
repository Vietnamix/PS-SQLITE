BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function New-Travail { -join (1..32 | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) }) }
    function Get-Objet($Etat,$Session,[string]$Type,[string]$Nom) {
        Invoke-PsSqliteJson $Etat /api/modules/proprietes/objet @{id=$Session.id; type=$Type; nom=$Nom}
    }
    function Get-Mesure($Etat,$Session,[string]$Type,[string]$Nom,[string]$Mesure,[string]$Travail=(New-Travail)) {
        Invoke-PsSqliteJson $Etat /api/modules/proprietes/mesurer @{id=$Session.id; type=$Type; nom=$Nom; mesure=$Mesure; travail=$Travail}
    }
    function Invoke-Sql($Etat,$Session,[string]$Sql) {
        $null=Invoke-PsSqliteJson $Etat /api/executer @{id=$Session.id; sql=$Sql}
    }
    # Lance la mesure dans un autre runspace : la route est synchrone, comme sous HttpListener.
    function Start-Mesure($Session,[string]$Type,[string]$Nom,[string]$Travail) {
        $ps=[powershell]::Create()
        $null=$ps.AddScript('param($s,$t,$n,$w) $s.MesurerPropriete("lignes",$t,$n,$w)').AddArgument($Session).AddArgument($Type).AddArgument($Nom).AddArgument($Travail)
        return @{Ps=$ps; Fin=$ps.BeginInvoke()}
    }
    function Wait-Inscription([string]$Travail) {
        $chrono=[Diagnostics.Stopwatch]::StartNew()
        while (![PsSqlite.Proprietes]::EnCours($Travail)) {
            if ($chrono.ElapsedMilliseconds -gt 10000) { throw 'Mesure jamais inscrite.' }
            Start-Sleep -Milliseconds 20
        }
        # Laisser le comptage commencer sur la connexion enfant.
        Start-Sleep -Milliseconds 300
    }
    function Get-Empreinte([string]$Chemin) { (Get-FileHash -LiteralPath $Chemin -Algorithm SHA256).Hash }
    $objetsSql=@'
CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, x TEXT UNIQUE, y REAL);
CREATE TABLE s(a INTEGER PRIMARY KEY, b TEXT) STRICT;
CREATE TABLE w(k TEXT PRIMARY KEY, v) WITHOUT ROWID;
CREATE TABLE "fille été"(id INTEGER PRIMARY KEY, t_id INTEGER REFERENCES t(id), c AS (id*2));
CREATE INDEX ix_t_y ON t(y) WHERE y > 40;
CREATE VIEW v AS SELECT * FROM t;
CREATE TRIGGER tr AFTER INSERT ON t BEGIN SELECT 1; END;
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<50) INSERT INTO t(x,y) SELECT 'x'||i, i FROM n;
'@
}

Describe 'Propriétés des objets' {
    BeforeAll {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $capacites=Invoke-PsSqliteJson $etat /api/capacites
        $versionVue=[int]$capacites.version
        $sourceAttendue=if ($versionVue -ge 3037000) { 'liste' } else { 'create' }
        $dossierEssai=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null=New-Item -ItemType Directory -Path $dossierEssai
        $fichierEssai=Join-Path $dossierEssai 'propriétés.sqlite'
        $sessionEssai=Invoke-PsSqliteJson $etat /api/creer @{chemin=$fichierEssai}
        Invoke-Sql $etat $sessionEssai $objetsSql
        $fts5=@($capacites.module_list) -contains 'fts5'
        if ($fts5) { Invoke-Sql $etat $sessionEssai "CREATE VIRTUAL TABLE f USING fts5(contenu); INSERT INTO f VALUES ('un'),('deux')" }
    }
    AfterAll {
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'décrit une table ordinaire avec AUTOINCREMENT, sa structure et son SQL' {
        $p=Get-Objet $etat $sessionEssai 'table' 't'
        $p.nom | Should -BeExactly 't'
        $p.nature | Should -Be 'table'
        $p.schema | Should -Be 'main'
        $p.table | Should -BeNullOrEmpty
        $p.options.strict | Should -BeFalse
        $p.options.sansRowid | Should -BeFalse
        $p.options.autoincrement | Should -BeTrue
        $p.options.sequence | Should -Be 50
        $p.options.virtuelle | Should -BeFalse
        $p.options.source | Should -Be $sourceAttendue
        $p.structure.colonnes | Should -Be 3
        $p.structure.index | Should -Be 2
        $p.structure.indexAutomatiques | Should -Be 1
        $p.structure.clesEtrangeres | Should -Be 0
        $p.structure.declencheurs | Should -Be 1
        $p.sql | Should -BeExactly 'CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, x TEXT UNIQUE, y REAL)'
        $p.comptable | Should -BeTrue
        $p.stockage | Should -BeTrue
    }

    It 'reconnaît STRICT et WITHOUT ROWID, par PRAGMA table_list ou par le CREATE selon la version' {
        $strict=Get-Objet $etat $sessionEssai 'table' 's'
        $strict.options.strict | Should -BeTrue
        $strict.options.sansRowid | Should -BeFalse
        $strict.options.autoincrement | Should -BeFalse
        $strict.options.source | Should -Be $sourceAttendue
        $sans=Get-Objet $etat $sessionEssai 'table' 'w'
        $sans.options.sansRowid | Should -BeTrue
        $sans.options.strict | Should -BeFalse
        $sans.options.source | Should -Be $sourceAttendue
    }

    It 'compte clés étrangères et colonnes générées d''une table au nom accentué' {
        $p=Get-Objet $etat $sessionEssai 'table' 'fille été'
        $p.nom | Should -BeExactly 'fille été'
        $p.structure.clesEtrangeres | Should -Be 1
        if ($versionVue -ge 3026000) {
            $p.structure.colonnes | Should -Be 3
            $p.structure.generees | Should -Be 1
        } else {
            # Avant 3.26, table_info ne montre pas les colonnes générées.
            $p.structure.colonnes | Should -Be 2
        }
    }

    It 'décrit une table virtuelle, son module et ses tables auxiliaires' {
        if (!$fts5) { Set-ItResult -Skipped -Because 'fts5 absent de cette winsqlite3'; return }
        $p=Get-Objet $etat $sessionEssai 'table' 'f'
        $p.nature | Should -Be 'virtuelle'
        $p.options.virtuelle | Should -BeTrue
        $p.options.module | Should -Be 'fts5'
        $p.lignes.applicable | Should -BeFalse
        (Get-Mesure $etat $sessionEssai 'table' 'f' 'lignes').nombre | Should -Be 2
        $taille=Get-Mesure $etat $sessionEssai 'table' 'f' 'taille'
        if ($taille.disponible) {
            @($taille.arbres | ForEach-Object nom) | Should -Contain 'f_data'
            @($taille.arbres | ForEach-Object role | Select-Object -Unique) | Should -Be @('auxiliaire')
        }
        $aux=Get-Objet $etat $sessionEssai 'table' 'f_data'
        $aux.nature | Should -Be 'auxiliaire'
        $aux.parent | Should -BeExactly 'f'
    }

    It 'décrit une vue, sans stockage ni estimation, mais comptable' {
        $p=Get-Objet $etat $sessionEssai 'view' 'v'
        $p.nature | Should -Be 'view'
        $p.options | Should -BeNullOrEmpty
        $p.stockage | Should -BeFalse
        $p.lignes.applicable | Should -BeFalse
        $p.structure.colonnes | Should -Be 3
        $p.sql | Should -BeExactly 'CREATE VIEW v AS SELECT * FROM t'
        (Get-Mesure $etat $sessionEssai 'view' 'v' 'lignes').nombre | Should -Be 50
    }

    It 'décrit un index et un déclencheur avec leur table associée' {
        $i=Get-Objet $etat $sessionEssai 'index' 'ix_t_y'
        $i.nature | Should -Be 'index'
        $i.table | Should -BeExactly 't'
        $i.structure.partiel | Should -BeTrue
        $i.structure.unique | Should -BeFalse
        $i.structure.colonnes | Should -Be 1
        $i.comptable | Should -BeFalse
        $d=Get-Objet $etat $sessionEssai 'trigger' 'tr'
        $d.table | Should -BeExactly 't'
        $d.structure.moment | Should -Be 'AFTER'
        $d.structure.evenement | Should -Be 'INSERT'
        $d.stockage | Should -BeFalse
        $r=Invoke-PsSqliteSimulation $etat /api/modules/proprietes/mesurer (ConvertTo-Json -Compress @{id=$sessionEssai.id; type='index'; nom='ix_t_y'; mesure='lignes'; travail=(New-Travail)})
        $r.StatusCode | Should -Be 400
    }

    It 'décrit les tables système, catalogue compris' {
        $m=Get-Objet $etat $sessionEssai 'systeme' 'sqlite_master'
        $m.nature | Should -Be 'schema'
        $m.sql | Should -BeNullOrEmpty
        $m.options | Should -BeNullOrEmpty
        if ($m.dbstat) {
            # Le catalogue est reconnu sans dépendre du nom que lui donne dbstat selon la version.
            $catalogue=Get-Mesure $etat $sessionEssai 'systeme' 'sqlite_master' 'taille'
            $catalogue.pages | Should -BeGreaterOrEqual 1
            @($catalogue.arbres | ForEach-Object nom) | Should -Be @('sqlite_master')
        }
        $m.structure.colonnes | Should -Be 5
        (Get-Mesure $etat $sessionEssai 'systeme' 'sqlite_master' 'lignes').nombre | Should -BeGreaterThan 5
        $q=Get-Objet $etat $sessionEssai 'systeme' 'sqlite_sequence'
        $q.nature | Should -Be 'systeme'
        (Get-Mesure $etat $sessionEssai 'systeme' 'sqlite_sequence' 'lignes').nombre | Should -Be 1
    }

    It 'garde le document lisible quand une vue ne se décrit plus' {
        Invoke-Sql $etat $sessionEssai 'CREATE TABLE support(x); CREATE VIEW orpheline AS SELECT x FROM support; DROP TABLE support'
        try {
            $p=Get-Objet $etat $sessionEssai 'view' 'orpheline'
            $p.nature | Should -Be 'view'
            $p.structure.erreur | Should -Match 'support'
            $p.sql | Should -BeExactly 'CREATE VIEW orpheline AS SELECT x FROM support'
            $r=Invoke-PsSqliteSimulation $etat /api/modules/proprietes/mesurer (ConvertTo-Json -Compress @{id=$sessionEssai.id; type='view'; nom='orpheline'; mesure='lignes'; travail=(New-Travail)})
            $r.StatusCode | Should -Be 400
            (ConvertFrom-Json $r.Texte).erreur | Should -Match 'support'
        } finally { Invoke-Sql $etat $sessionEssai 'DROP VIEW orpheline' }
    }

    It 'dit qu''il n''y a pas d''estimation sans sqlite_stat1, puis estime d''après sqlite_stat1' {
        $avant=Get-Objet $etat $sessionEssai 'table' 't'
        $avant.lignes.applicable | Should -BeTrue
        $avant.lignes.analyse | Should -BeFalse
        $avant.lignes.estimation | Should -BeNullOrEmpty
        Invoke-Sql $etat $sessionEssai 'ANALYZE'
        $apres=Get-Objet $etat $sessionEssai 'table' 't'
        $apres.lignes.analyse | Should -BeTrue
        # L'index partiel ne voit que 10 lignes : l'estimation retient le plus grand arbre.
        $apres.lignes.estimation | Should -Be 50
        $index=Get-Objet $etat $sessionEssai 'index' 'ix_t_y'
        $index.lignes.estimation | Should -Be 10
        $vide=Get-Objet $etat $sessionEssai 'table' 'w'
        $vide.lignes.analyse | Should -BeTrue
        $vide.lignes.estimation | Should -BeNullOrEmpty
    }

    It 'mesure la taille par dbstat, ou dit que le module manque' {
        $p=Get-Objet $etat $sessionEssai 'table' 't'
        $p.dbstat | Should -Be (@($capacites.module_list) -contains 'dbstat')
        if ($p.dbstat) {
            $taille=Get-Mesure $etat $sessionEssai 'table' 't' 'taille'
            $taille.disponible | Should -BeTrue
            $taille.pages | Should -Be 3
            $taille.octets | Should -Be (3 * 4096)
            $taille.debordement | Should -Be 0
            $taille.part | Should -BeGreaterThan 0
            $taille.part | Should -BeLessThan 1
            @($taille.arbres | ForEach-Object nom) | Should -Be @('t','ix_t_y','sqlite_autoindex_t_1')
        }
        [PsSqlite.Proprietes]::SimulerSansDbstat=$true
        try {
            (Get-Objet $etat $sessionEssai 'table' 't').dbstat | Should -BeFalse
            $absent=Get-Mesure $etat $sessionEssai 'table' 't' 'taille'
            $absent.disponible | Should -BeFalse
            $absent.PSObject.Properties['pages'] | Should -BeNullOrEmpty
        } finally { [PsSqlite.Proprietes]::SimulerSansDbstat=$false }
    }

    It 'compte des pages de débordement' {
        if (!(Get-Objet $etat $sessionEssai 'table' 't').dbstat) { Set-ItResult -Skipped -Because 'dbstat absent'; return }
        Invoke-Sql $etat $sessionEssai "CREATE TABLE gros(b BLOB); INSERT INTO gros VALUES (zeroblob(20000))"
        $taille=Get-Mesure $etat $sessionEssai 'table' 'gros' 'taille'
        $taille.debordement | Should -BeGreaterThan 3
        $taille.pages | Should -Be ($taille.debordement + 1)
    }

    It 'signale clairement un objet renommé ou supprimé, sans erreur brute' {
        Invoke-Sql $etat $sessionEssai 'CREATE TABLE ephemere(x); CREATE VIEW vue_ephemere AS SELECT 1'
        (Get-Objet $etat $sessionEssai 'table' 'ephemere').nature | Should -Be 'table'
        Invoke-Sql $etat $sessionEssai 'ALTER TABLE ephemere RENAME TO renommee; DROP VIEW vue_ephemere'
        foreach ($cas in @(@{type='table'; nom='ephemere'},@{type='view'; nom='vue_ephemere'})) {
            $p=Get-Objet $etat $sessionEssai $cas.type $cas.nom
            $p.disparu | Should -BeTrue
            $p.message | Should -Match 'n.existe plus dans la base'
            foreach ($mesure in 'lignes','taille') {
                $m=Get-Mesure $etat $sessionEssai $cas.type $cas.nom $mesure
                $m.disparu | Should -BeTrue
            }
        }
        # Même nom, autre type : l'objet d'origine a été remplacé.
        $autre=Get-Objet $etat $sessionEssai 'view' 'renommee'
        $autre.disparu | Should -BeTrue
        $autre.message | Should -Match 'autre type \(table\)'
    }

    It 'refuse les demandes mal formées' {
        $travail=New-Travail
        foreach ($cas in @(
            @{route='objet'; corps=@{id=$sessionEssai.id; type='colonne'; nom='t'}; statut=400},
            @{route='objet'; corps=@{id=$sessionEssai.id; type='table'}; statut=400},
            @{route='objet'; corps=@{id='inconnue'; type='table'; nom='t'}; statut=404},
            @{route='base'; corps=@{id='inconnue'}; statut=404},
            @{route='mesurer'; corps=@{id=$sessionEssai.id; type='table'; nom='t'; mesure='tout'; travail=$travail}; statut=400},
            @{route='mesurer'; corps=@{id=$sessionEssai.id; type='table'; nom='t'; mesure='lignes'; travail='ABC'}; statut=400},
            @{route='mesurer'; corps=@{id='inconnue'; type='table'; nom='t'; mesure='lignes'; travail=$travail}; statut=404}
        )) {
            $r=Invoke-PsSqliteSimulation $etat "/api/modules/proprietes/$($cas.route)" (ConvertTo-Json -Compress $cas.corps)
            $r.StatusCode | Should -Be $cas.statut -Because ($cas.corps | ConvertTo-Json -Compress)
        }
        (Invoke-PsSqliteJson $etat /api/modules/proprietes/interrompre @{travail=$travail}).interrompu | Should -BeFalse
    }
}

Describe 'Comptage interruptible sur une connexion à part' {
    BeforeAll {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $fichierEssai=Join-Path $TestDrive 'comptage.sqlite'
        $sessionEssai=Invoke-PsSqliteJson $etat /api/creer @{chemin=$fichierEssai}
        Invoke-Sql $etat $sessionEssai "CREATE TABLE t(x); INSERT INTO t VALUES (1); CREATE VIEW longue AS $longue"
        $s=$null
        $null=$etat.Sessions.TryGetValue($sessionEssai.id,[ref]$s)
        $sessionObjet=$s
    }
    AfterAll {
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'compte sans bloquer l''explorateur, et s''arrête à la demande' {
        $travail=New-Travail
        $tache=Start-Mesure $sessionObjet 'view' 'longue' $travail
        try {
            Wait-Inscription $travail
            # La connexion de la base reste libre pendant le comptage.
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            $complements=Invoke-PsSqliteSimulation $etat /api/schema/complements -Parametres @{id=$sessionEssai.id}
            $p=Get-Objet $etat $sessionEssai 'table' 't'
            $complements.StatusCode | Should -Be 200
            $chrono.ElapsedMilliseconds | Should -BeLessThan 2000
            $p.nom | Should -Be 't'
            $tache.Fin.IsCompleted | Should -BeFalse
            (Invoke-PsSqliteJson $etat /api/modules/proprietes/interrompre @{travail=$travail}).interrompu | Should -BeTrue
            $resultat=ConvertFrom-Json -InputObject ($tache.Ps.EndInvoke($tache.Fin) | Select-Object -First 1)
        } finally { $tache.Ps.Dispose() }
        $resultat.interrompu | Should -BeTrue
        $resultat.mesure | Should -Be 'lignes'
        [PsSqlite.Proprietes]::EnCours($travail) | Should -BeFalse
        # La connexion enfant de la mesure est fermée et retirée de la base.
        $enfants=[PsSqlite.Session].GetField('requetes',[Reflection.BindingFlags]'NonPublic,Instance').GetValue($sessionObjet)
        $enfants.Count | Should -Be 0
        (Get-Mesure $etat $sessionEssai 'table' 't' 'lignes').nombre | Should -Be 1
    }

    It 'refuse une seconde mesure sous le même identifiant' {
        $travail=New-Travail
        $tache=Start-Mesure $sessionObjet 'view' 'longue' $travail
        try {
            Wait-Inscription $travail
            $r=Invoke-PsSqliteSimulation $etat /api/modules/proprietes/mesurer (ConvertTo-Json -Compress @{id=$sessionEssai.id; type='view'; nom='longue'; mesure='lignes'; travail=$travail})
            $r.StatusCode | Should -Be 400
            $null=[PsSqlite.Proprietes]::Interrompre($travail)
            $null=$tache.Ps.EndInvoke($tache.Fin)
        } finally { $tache.Ps.Dispose() }
    }

    It 'interrompt le comptage quand la base se ferme' {
        $fichier2=Join-Path $TestDrive 'fermeture.sqlite'
        $autre=Invoke-PsSqliteJson $etat /api/creer @{chemin=$fichier2}
        Invoke-Sql $etat $autre "CREATE VIEW longue AS $longue"
        $s=$null
        $null=$etat.Sessions.TryGetValue($autre.id,[ref]$s)
        $travail=New-Travail
        $tache=Start-Mesure $s 'view' 'longue' $travail
        try {
            Wait-Inscription $travail
            $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$autre.id}
            $resultat=ConvertFrom-Json -InputObject ($tache.Ps.EndInvoke($tache.Fin) | Select-Object -First 1)
        } finally { $tache.Ps.Dispose() }
        $resultat.interrompu | Should -BeTrue
    }
}

Describe 'Propriétés de la base' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $fichierEssai=Join-Path $TestDrive ([guid]::NewGuid().ToString('N')+'.sqlite')
        $sessionEssai=Invoke-PsSqliteJson $etat /api/creer @{chemin=$fichierEssai}
        Invoke-Sql $etat $sessionEssai 'CREATE TABLE t(x); INSERT INTO t VALUES (1); PRAGMA user_version=7; PRAGMA application_id=1234'
    }
    AfterEach {
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'lit les options en journal DELETE, sans fichier -wal' {
        $p=Invoke-PsSqliteJson $etat /api/modules/proprietes/base @{id=$sessionEssai.id}
        $p.chemin | Should -Be $fichierEssai
        $p.fichier.present | Should -BeTrue
        $p.fichier.octets | Should -Be ([IO.FileInfo]::new($fichierEssai)).Length
        $p.wal.present | Should -BeFalse
        $p.shm.present | Should -BeFalse
        $p.journal.present | Should -BeFalse
        $p.wal.chemin | Should -Be "$fichierEssai-wal"
        $p.lectureSeule | Should -BeFalse
        $o=$p.options
        $o.journal_mode | Should -Be 'delete'
        $o.page_size | Should -Be 4096
        $o.tailleCalculee | Should -Be ($o.page_size * $o.page_count)
        $o.tailleCalculee | Should -Be $p.fichier.octets
        $o.freelist_count | Should -Be 0
        $o.encoding | Should -Be 'UTF-8'
        $o.user_version | Should -Be 7
        $o.application_id | Should -Be 1234
        $o.auto_vacuum | Should -Be 0
        $o.foreign_keys | Should -Be 1
        foreach ($cle in 'schema_version','data_version','synchronous','cache_size') { $o.$cle | Should -Not -BeNullOrEmpty -Because $cle }
        $p.sqlite | Should -Not -BeNullOrEmpty
    }

    It 'montre les fichiers -wal et -shm en WAL, y compris un -wal vidé' {
        Invoke-Sql $etat $sessionEssai 'PRAGMA journal_mode=WAL'
        Invoke-Sql $etat $sessionEssai 'INSERT INTO t VALUES (2)'
        $p=Invoke-PsSqliteJson $etat /api/modules/proprietes/base @{id=$sessionEssai.id}
        $p.options.journal_mode | Should -Be 'wal'
        $p.wal.present | Should -BeTrue
        $p.wal.octets | Should -BeGreaterThan 0
        $p.shm.present | Should -BeTrue
        $p.journal.present | Should -BeFalse
        Invoke-Sql $etat $sessionEssai 'PRAGMA wal_checkpoint(TRUNCATE)'
        $vide=Invoke-PsSqliteJson $etat /api/modules/proprietes/base @{id=$sessionEssai.id}
        $vide.wal.present | Should -BeTrue
        $vide.wal.octets | Should -Be 0
    }

    It 'fonctionne en lecture seule, sans rien écrire' {
        $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$sessionEssai.id}
        $empreinte=Get-Empreinte $fichierEssai
        $ro=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$fichierEssai; lectureSeule=$true}
        $p=Invoke-PsSqliteJson $etat /api/modules/proprietes/base @{id=$ro.id}
        $p.lectureSeule | Should -BeTrue
        $p.lectureSeuleSqlite | Should -BeTrue
        (Get-Objet $etat $ro 'table' 't').nature | Should -Be 'table'
        (Get-Mesure $etat $ro 'table' 't' 'lignes').nombre | Should -Be 1
        $null=Get-Mesure $etat $ro 'table' 't' 'taille'
        $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$ro.id}
        Get-Empreinte $fichierEssai | Should -Be $empreinte
    }

    It 'ne modifie pas la base, en lecture et écriture' {
        Invoke-Sql $etat $sessionEssai 'CREATE INDEX ix ON t(x); CREATE VIEW v AS SELECT x FROM t; CREATE TRIGGER tr AFTER DELETE ON t BEGIN SELECT 1; END'
        $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$sessionEssai.id}
        $empreinte=Get-Empreinte $fichierEssai
        $date=[IO.File]::GetLastWriteTimeUtc($fichierEssai)
        $rw=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$fichierEssai}
        $rw.lectureSeule | Should -BeFalse
        $null=Invoke-PsSqliteJson $etat /api/modules/proprietes/base @{id=$rw.id}
        foreach ($o in @(@{type='table'; nom='t'},@{type='index'; nom='ix'},@{type='view'; nom='v'},@{type='trigger'; nom='tr'},@{type='systeme'; nom='sqlite_master'})) {
            $null=Get-Objet $etat $rw $o.type $o.nom
            if ($o.type -in 'table','view','systeme') { $null=Get-Mesure $etat $rw $o.type $o.nom 'lignes' }
            if ($o.type -in 'table','index','systeme') { $null=Get-Mesure $etat $rw $o.type $o.nom 'taille' }
        }
        $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$rw.id}
        Get-Empreinte $fichierEssai | Should -Be $empreinte
        [IO.File]::GetLastWriteTimeUtc($fichierEssai) | Should -Be $date
        foreach ($annexe in '-wal','-shm','-journal') { Test-Path -LiteralPath "$fichierEssai$annexe" | Should -BeFalse }
    }
}

Describe 'Lecture seule stricte du module' {
    It 'n''émet aucun PRAGMA avec argument ni affectation pour la base' {
        $source=[IO.File]::ReadAllText((Join-Path $racine 'src\interop\modules\Proprietes.cs'))
        $debut=$source.IndexOf('PragmasBase = {')
        $debut | Should -BeGreaterThan 0
        $liste=$source.Substring($debut,$source.IndexOf('};',$debut)-$debut)
        [regex]::Matches($liste,'"([a-z_]+)"') | ForEach-Object { $_.Groups[1].Value } | Should -Be @(
            'page_size','page_count','freelist_count','encoding','journal_mode','auto_vacuum','user_version',
            'application_id','schema_version','data_version','foreign_keys','synchronous','cache_size')
        # Chaînes C# ordinaires (les @"…" sont des motifs d'analyse du CREATE, jamais exécutés).
        $chaines=[regex]::Matches($source,'(?<!@)"((?:[^"\\\r\n]|\\.)*)"') | ForEach-Object { $_.Groups[1].Value }
        @($chaines | Where-Object { $_ -match '(?i)\bPRAGMA\b' }).Count | Should -BeGreaterOrEqual 5
        @($chaines | Where-Object { $_ -match '(?i)\bPRAGMA\b' -and $_ -match '=' }) | Should -BeNullOrEmpty
        @($chaines | Where-Object { $_ -match '(?i)\b(INSERT|UPDATE|DELETE|REPLACE|CREATE|DROP|ALTER|VACUUM|ANALYZE|REINDEX|ATTACH)\s' }) | Should -BeNullOrEmpty
    }
}
