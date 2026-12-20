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
    if (!('FluxCoupe' -as [type])) {
        # Page fermée pendant l'opération : toute écriture échoue.
        Add-Type -TypeDefinition @'
public class FluxCoupe : System.IO.MemoryStream {
    public int Ecritures;
    public override void Write(byte[] tampon, int debut, int nombre) {
        Ecritures++;
        throw new System.IO.IOException("Connexion fermée par le navigateur.");
    }
}
'@
    }
    function New-Travail { -join (1..32 | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) }) }
    function Read-Paquets([string]$Texte) {
        @($Texte -split "`n" | Where-Object { $_ } | ForEach-Object { ConvertFrom-Json -InputObject $_ })
    }
    # Appel brut d'une route de maintenance : statut et texte.
    function Invoke-Maintenance([string]$Route,[hashtable]$Corps,$Serveur) {
        if (!$Serveur) { $Serveur=$etat }
        Invoke-PsSqliteSimulation $Serveur "/api/modules/maintenance/$Route" (ConvertTo-Json -InputObject $Corps -Compress)
    }
    # Opération en flux NDJSON : au moins une étape, puis le bilan, qui est rendu.
    function Invoke-Operation([string]$Route,[hashtable]$Corps,$Serveur) {
        if (!$Corps.ContainsKey('travail')) { $Corps.travail=New-Travail }
        $r=Invoke-Maintenance $Route $Corps $Serveur
        $r.StatusCode | Should -Be 200 -Because $r.Texte
        $r.ContentType | Should -Match 'application/x-ndjson'
        $paquets=Read-Paquets $r.Texte
        $paquets.Count | Should -BeGreaterThan 1 -Because $r.Texte
        foreach ($etape in $paquets[0..($paquets.Count-2)]) {
            $etape.etape | Should -Not -BeNullOrEmpty
            $etape.ecouleMs | Should -BeGreaterOrEqual 0
        }
        $fin=$paquets[-1]
        $fin.PSObject.Properties['messages'] | Should -Not -BeNullOrEmpty
        $fin.dureeMs | Should -BeGreaterOrEqual 0
        return $fin
    }
    function Get-Etat($Id,$Serveur) {
        if (!$Serveur) { $Serveur=$etat }
        Invoke-PsSqliteJson $Serveur /api/modules/maintenance/etat @{id=$Id}
    }
    function Read-Valeur([string]$Chemin,[string]$Sql) {
        $c=[PsSqlite.Connexion]::new($Chemin,$true,$false)
        try { return $c.Lire($Sql)[0][0] } finally { $c.Dispose() }
    }
    function New-Base([string]$Chemin,[string]$Sql) {
        $c=[PsSqlite.Connexion]::new($Chemin,$false,$true)
        try { $null=$c.Lire($Sql) } finally { $c.Dispose() }
    }
    # Noms des fichiers du dossier, triés, en une seule chaîne.
    function Get-Fichiers([string]$Dossier) { (Get-ChildItem -LiteralPath $Dossier -Force | ForEach-Object Name | Sort-Object) -join ' | ' }
    function Get-Empreinte([string]$Chemin) {
        $f=[IO.FileInfo]::new($Chemin)
        "$($f.Length) $($f.LastWriteTimeUtc.Ticks)"
    }
    function New-Dossier {
        $d=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null=New-Item -ItemType Directory -Path $d
        $d
    }
    function Close-Serveur($Serveur) {
        foreach ($session in $Serveur.Sessions.Values) { $session.Dispose() }
        $Serveur.Arret.Dispose()
    }
    $remplir="WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<{0}) INSERT INTO t(x) SELECT printf('%0500d',i) FROM n"
}

Describe 'Maintenance : état et contrôles d''intégrité' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $dossier=New-Dossier
    }
    AfterEach { Close-Serveur $etat }

    It 'décrit la base : tailles, pages, modes, statistiques et disponibilités' {
        $chemin=Join-Path $dossier 'ventes été.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); CREATE INDEX ix ON t(x); $($remplir -f 500)"}
        $e=Get-Etat $base.id
        $e.chemin | Should -Be $chemin
        $e.lectureSeule | Should -BeFalse
        $e.journal | Should -Be 'delete'
        $e.autoVacuum | Should -Be 'none'
        $e.taillePage | Should -BeGreaterThan 0
        $e.octets | Should -Be ([IO.FileInfo]::new($chemin)).Length
        ($e.pages*$e.taillePage) | Should -Be $e.octets
        $e.pagesLibres | Should -Be 0
        $e.octetsWal | Should -BeNullOrEmpty
        $e.stat1 | Should -BeNullOrEmpty
        $e.stat4 | Should -BeNullOrEmpty
        $e.tables | Should -Be 1
        $e.index | Should -Be 1
        $e.transaction | Should -BeNullOrEmpty
        $e.espaceLibre | Should -BeGreaterThan 0
        $e.dossierTemporaire | Should -Be ([IO.Path]::GetTempPath())
        $e.PSObject.Properties['erreur'] | Should -BeNullOrEmpty
        $avant327=[version]$e.version -lt [version]'3.27.0'
        $e.vacuumInto | Should -Be (!$avant327)
        if ($avant327) { $e.motifVacuumInto | Should -Match 'VACUUM INTO demande SQLite 3\.27 ou plus récent' }
        else { $e.motifVacuumInto | Should -BeNullOrEmpty }
        (Invoke-Maintenance etat @{id='inconnue'}).StatusCode | Should -Be 404
    }

    It 'dit explicitement qu''une base saine n''a aucun problème' {
        $chemin=Join-Path $dossier 'saine.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql=
            "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); CREATE INDEX ix ON t(x); $($remplir -f 300); CREATE TABLE e(id INTEGER PRIMARY KEY, t INTEGER REFERENCES t(id)); INSERT INTO e(t) VALUES (1),(2),(NULL)"}
        foreach ($controle in 'quick_check','integrity_check','foreign_key_check') {
            $fin=Invoke-Operation integrite @{id=$base.id; controle=$controle}
            $fin.fin | Should -BeTrue -Because $controle
            $fin.operation | Should -Be $controle
            $fin.controle | Should -Be $controle
            $fin.maximum | Should -Be 100
            $fin.nombre | Should -Be 0
            @($fin.problemes).Count | Should -Be 0
            $fin.tronque | Should -BeFalse
        }
        (Invoke-Operation integrite @{id=$base.id; controle='integrity_check'; maximum=10000}).nombre | Should -Be 0
    }

    It 'signale les pages abîmées d''une copie, nomme l''objet touché et respecte la limite d''erreurs' {
        $saine=Join-Path $dossier 'saine.sqlite'
        # Index créé après les lignes : les feuilles de la table t occupent les pages 3 et suivantes.
        New-Base $saine "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT NOT NULL); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<3000) INSERT INTO t(x) SELECT printf('valeur-%06d',i) FROM n; CREATE INDEX ix ON t(x);"
        Read-Valeur $saine "SELECT rootpage FROM sqlite_master WHERE name='t'" | Should -Be 2
        $taillePage=Read-Valeur $saine 'PRAGMA page_size'
        $copie=Join-Path $dossier 'abimee.sqlite'
        [IO.File]::Copy($saine,$copie)
        # Pointeurs de cellules de la page 3 écrasés par 0xFF.
        $octets=[IO.File]::ReadAllBytes($copie)
        $debut=2*$taillePage
        for ($i=$debut+8; $i -lt $debut+208; $i++) { $octets[$i]=0xFF }
        [IO.File]::WriteAllBytes($copie,$octets)
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$copie}
        foreach ($controle in 'quick_check','integrity_check') {
            $fin=Invoke-Operation integrite @{id=$base.id; controle=$controle}
            $fin.fin | Should -BeTrue
            $fin.nombre | Should -BeGreaterThan 0 -Because $controle
            $fin.nombre | Should -Be @($fin.problemes).Count
            @($fin.problemes | Where-Object { $_.message -match '^\*\*\*' -or !$_.message }).Count | Should -Be 0
            $structure=@($fin.problemes | Where-Object nature -eq 'structure')
            $structure.Count | Should -BeGreaterThan 0 -Because ($fin.problemes.message -join ' | ')
            foreach ($p in $structure | Where-Object { $_.message -match '^Tree 2 ' }) {
                $p.objet | Should -Be 't'
                $p.type | Should -Be 'table'
                $p.table | Should -Be 't'
            }
            @($structure | Where-Object { $_.message -match '^Tree 2 page 3 ' -or $_.message -match '^On (tree )?page 3 ' }).Count | Should -BeGreaterThan 0
        }
        $fin=Invoke-Operation integrite @{id=$base.id; controle='integrity_check'; maximum=3}
        $fin.maximum | Should -Be 3
        $fin.nombre | Should -Be 3
        $fin.tronque | Should -BeTrue
        # La base saine, elle, n'a rien.
        Read-Valeur $saine 'PRAGMA integrity_check' | Should -Be 'ok'
    }

    It 'compare index et table : integrity_check voit l''index incohérent, quick_check non, REINDEX le répare' {
        $saine=Join-Path $dossier 'saine.sqlite'
        New-Base $saine "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT NOT NULL); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<3000) INSERT INTO t(x) SELECT printf('valeur-%06d',i) FROM n; INSERT INTO t(x) VALUES ('MARQUEUR-UNIQUE-0001'); CREATE INDEX ix ON t(x);"
        $copie=Join-Path $dossier 'index.sqlite'
        [IO.File]::Copy($saine,$copie)
        # Première occurrence du marqueur : la feuille de la table (l'index vient après).
        $octets=[IO.File]::ReadAllBytes($copie)
        $texte=[Text.Encoding]::GetEncoding(28591).GetString($octets)
        $position=$texte.IndexOf('MARQUEUR-UNIQUE-0001')
        $position | Should -BeGreaterThan 0
        $octets[$position+19]=[byte][char]'9'
        [IO.File]::WriteAllBytes($copie,$octets)
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$copie}
        (Invoke-Operation integrite @{id=$base.id; controle='quick_check'}).nombre | Should -Be 0
        $fin=Invoke-Operation integrite @{id=$base.id; controle='integrity_check'}
        $fin.nombre | Should -BeGreaterThan 0
        $p=$fin.problemes[0]
        $p.nature | Should -Be 'index'
        $p.objet | Should -Be 'ix'
        $p.type | Should -Be 'index'
        $p.table | Should -Be 't'
        $p.message | Should -Match 'missing from index ix|wrong # of entries in index ix'
        $r=Invoke-Operation statistiques @{id=$base.id; action='reindex'; type='index'; nom='ix'}
        $r.fin | Should -BeTrue
        $r.index | Should -Be 1
        (Invoke-Operation integrite @{id=$base.id; controle='integrity_check'}).nombre | Should -Be 0
    }

    It 'rapporte les clés étrangères orphelines avec la ligne fautive, la limite et un schéma incohérent' {
        $chemin=Join-Path $dossier 'commandes.sqlite'
        New-Base $chemin @'
PRAGMA foreign_keys=OFF;
CREATE TABLE clients(id INTEGER PRIMARY KEY, nom TEXT);
CREATE TABLE commandes(id INTEGER PRIMARY KEY, client INTEGER REFERENCES clients, montant REAL);
CREATE TABLE lignes(cmd INTEGER, num INTEGER, produit TEXT, PRIMARY KEY(cmd, num), FOREIGN KEY(cmd) REFERENCES commandes(id)) WITHOUT ROWID;
INSERT INTO clients VALUES (1,'Anne'),(2,'Paul');
INSERT INTO commandes VALUES (10,1,5.5),(11,2,7),(12,42,9.25),(13,NULL,1);
INSERT INTO lignes VALUES (10,1,'pain'),(99,1,'sel');
'@
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin}
        $fin=Invoke-Operation integrite @{id=$base.id; controle='foreign_key_check'}
        $fin.fin | Should -BeTrue
        $fin.nombre | Should -Be 2
        $fin.tronque | Should -BeFalse
        $commande=$fin.problemes | Where-Object table -eq 'commandes'
        $commande.nature | Should -Be 'cle'
        $commande.rowid | Should -Be 12
        $commande.parent | Should -Be 'clients'
        $commande.fkid | Should -Be 0
        @($commande.colonnes) | Should -Be @('client')
        @($commande.references).Count | Should -Be 1
        [string]::IsNullOrEmpty($commande.references[0]) | Should -BeTrue
        @($commande.valeurs) | Should -Be @(42)
        $ligne=$fin.problemes | Where-Object table -eq 'lignes'
        $ligne.nature | Should -Be 'cle'
        $ligne.rowid | Should -BeNullOrEmpty
        $ligne.parent | Should -Be 'commandes'
        @($ligne.colonnes) | Should -Be @('cmd')
        @($ligne.references) | Should -Be @('id')
        $ligne.PSObject.Properties['valeurs'] | Should -BeNullOrEmpty
        $fin=Invoke-Operation integrite @{id=$base.id; controle='foreign_key_check'; maximum=1}
        $fin.nombre | Should -Be 1
        $fin.tronque | Should -BeTrue
        # Clé étrangère vers une colonne ni clé primaire ni unique : SQLite ne peut pas vérifier.
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='CREATE TABLE p(a); CREATE TABLE e(x REFERENCES p(a))'}
        $fin=Invoke-Operation integrite @{id=$base.id; controle='foreign_key_check'}
        $fin.fin | Should -BeTrue
        $fin.nombre | Should -Be 1
        $fin.problemes[0].nature | Should -Be 'schema'
        $fin.problemes[0].message | Should -Match 'foreign key mismatch'
    }

    It 'retrouve la bonne ligne malgré une colonne qui masque _rowid_' {
        $chemin=Join-Path $dossier 'alias.sqlite'
        New-Base $chemin @'
PRAGMA foreign_keys=OFF;
CREATE TABLE p(id INTEGER PRIMARY KEY);
CREATE TABLE e(_rowid_ INTEGER, parent INTEGER REFERENCES p(id));
INSERT INTO p VALUES(10);
INSERT INTO e VALUES(2,10),(1,42);
'@
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin}
        $fin=Invoke-Operation integrite @{id=$base.id; controle='foreign_key_check'}
        $fin.nombre | Should -Be 1
        $fin.problemes[0].rowid | Should -Be 2
        $fin.problemes[0].valeurs[0] | Should -Be 42
    }

    It 'rapporte une base devenue illisible au lieu d''échouer' {
        $chemin=Join-Path $dossier 'illisible.sqlite'
        New-Base $chemin "CREATE TABLE t(x); INSERT INTO t VALUES (1)"
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin}
        # En-tête « SQLite format 3 » écrasé pendant que la base est ouverte dans l'explorateur.
        $flux=[IO.FileStream]::new($chemin,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::ReadWrite)
        try { $flux.Write([byte[]](,0x41*16),0,16) } finally { $flux.Dispose() }
        $e=Get-Etat $base.id
        $e.erreur | Should -Match 'abîmée ou illisible'
        $e.code | Should -Be 26
        $e.octets | Should -BeGreaterThan 0
        $fin=Invoke-Operation integrite @{id=$base.id; controle='quick_check'}
        $fin.fin | Should -BeTrue
        $fin.nombre | Should -Be 1
        $fin.problemes[0].nature | Should -Be 'illisible'
        $fin.problemes[0].message | Should -Match 'code SQLite 26'
    }

    It 'valide les paramètres des contrôles' {
        $chemin=Join-Path $dossier 'parametres.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        foreach ($corps in @(
            @{id=$base.id; travail='ABC'; controle='quick_check'},
            @{id=$base.id; controle='quick_check'},
            @{id=$base.id; travail=(New-Travail); controle='QUICK_CHECK'},
            @{id=$base.id; travail=(New-Travail); controle='vacuum'},
            @{id=$base.id; travail=(New-Travail)},
            @{id=$base.id; travail=(New-Travail); controle='quick_check'; maximum=0},
            @{id=$base.id; travail=(New-Travail); controle='quick_check'; maximum=10001},
            @{id=$base.id; travail=(New-Travail); controle='quick_check'; maximum='5'},
            @{id=$base.id; travail=(New-Travail); controle='quick_check'; maximum=2.5})) {
            (Invoke-Maintenance integrite $corps).StatusCode | Should -Be 400 -Because (ConvertTo-Json $corps -Compress)
        }
        (Invoke-Maintenance integrite @{id='inconnue'; travail=(New-Travail); controle='quick_check'}).StatusCode | Should -Be 404
    }
}

Describe 'Maintenance : statistiques et index' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $dossier=New-Dossier
        $chemin=Join-Path $dossier 'stats.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql=
            "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT, y INTEGER); CREATE TABLE u(a TEXT UNIQUE, b); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<2000) INSERT INTO t(x,y) SELECT printf('valeur-%06d',i), i % 50 FROM n; INSERT INTO u SELECT x, y FROM t WHERE id <= 100; CREATE INDEX ix ON t(x); CREATE INDEX iy ON t(y);"}
    }
    AfterEach { Close-Serveur $etat }

    It 'ANALYZE de toute la base crée sqlite_stat1, que l''état voit ensuite' {
        (Get-Etat $base.id).stat1 | Should -BeNullOrEmpty
        $fin=Invoke-Operation statistiques @{id=$base.id; action='analyze'}
        $fin.fin | Should -BeTrue
        $fin.operation | Should -Be 'analyze'
        $fin.action | Should -Be 'analyze'
        $fin.statCreees | Should -BeTrue
        $fin.stat1 | Should -BeGreaterThan 0
        $fin.PSObject.Properties['objet'] | Should -BeNullOrEmpty
        Read-Valeur $chemin "SELECT count(*) FROM sqlite_stat1 WHERE idx IN ('ix','iy','sqlite_autoindex_u_1')" | Should -Be 3
        (Get-Etat $base.id).stat1 | Should -Be $fin.stat1
        (Invoke-Operation statistiques @{id=$base.id; action='analyze'}).statCreees | Should -BeFalse
    }

    It 'ANALYZE et REINDEX limités à une table ou à un index (F-070)' {
        $fin=Invoke-Operation statistiques @{id=$base.id; action='analyze'; type='table'; nom='u'}
        $fin.objet | Should -Be 'u'
        $fin.type | Should -Be 'table'
        $fin.table | Should -Be 'u'
        $fin.lignesStat1 | Should -Be 1
        Read-Valeur $chemin "SELECT count(*) FROM sqlite_stat1 WHERE tbl='t'" | Should -Be 0
        $fin=Invoke-Operation statistiques @{id=$base.id; action='analyze'; type='index'; nom='ix'}
        $fin.objet | Should -Be 'ix'
        $fin.type | Should -Be 'index'
        $fin.table | Should -Be 't'
        $fin.lignesStat1 | Should -Be 1
        Read-Valeur $chemin "SELECT count(*) FROM sqlite_stat1 WHERE idx='iy'" | Should -Be 0
        $fin=Invoke-Operation statistiques @{id=$base.id; action='reindex'; type='table'; nom='t'}
        $fin.fin | Should -BeTrue
        $fin.index | Should -Be 2
        $fin=Invoke-Operation statistiques @{id=$base.id; action='reindex'; type='index'; nom='iy'}
        $fin.index | Should -Be 1
        $fin.table | Should -Be 't'
        $fin=Invoke-Operation statistiques @{id=$base.id; action='reindex'}
        $fin.index | Should -Be 3
        (Invoke-Operation integrite @{id=$base.id; controle='integrity_check'}).nombre | Should -Be 0
    }

    It 'PRAGMA optimize réanalyse les tables indexées sans statistiques, puis plus rien' {
        $fin=Invoke-Operation statistiques @{id=$base.id; action='optimize'}
        $fin.fin | Should -BeTrue
        $fin.indexExamines | Should -Be 3
        @($fin.analyses) | Should -Contain 'ANALYZE "main"."t"'
        $fin.statCreees | Should -BeTrue
        Read-Valeur $chemin "SELECT count(*) FROM sqlite_stat1 WHERE tbl='t'" | Should -Be 2
        $fin=Invoke-Operation statistiques @{id=$base.id; action='optimize'}
        @($fin.analyses).Count | Should -Be 0
    }

    It 'refuse un objet inconnu, d''un autre type, une table virtuelle et un objet pour optimize' {
        foreach ($cas in @(
            @{type='table'; nom='absente'; action='analyze'; attendu='Table introuvable : absente'},
            @{type='table'; nom='ix'; action='reindex'; attendu='Table introuvable : ix'},
            @{type='index'; nom='t'; action='analyze'; attendu='Index introuvable : t'})) {
            $fin=Invoke-Operation statistiques @{id=$base.id; action=$cas.action; type=$cas.type; nom=$cas.nom}
            $fin.erreur | Should -Be $cas.attendu
            $fin.PSObject.Properties['fin'] | Should -BeNullOrEmpty
        }
        foreach ($corps in @(
            @{action='optimize'; type='table'; nom='t'},
            @{action='vacuum'},
            @{action='ANALYZE'},
            @{action='analyze'; type='vue'; nom='t'},
            @{action='analyze'; nom='t'},
            @{action='analyze'; type='table'},
            @{action='analyze'; type='table'; nom=''})) {
            $corps.id=$base.id
            $corps.travail=New-Travail
            (Invoke-Maintenance statistiques $corps).StatusCode | Should -Be 400 -Because (ConvertTo-Json $corps -Compress)
        }
        $virtuelle=$true
        try { $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="CREATE VIRTUAL TABLE doc USING fts5(texte)"} }
        catch { $virtuelle=$false }
        if ($virtuelle) {
            foreach ($action in 'analyze','reindex') {
                $fin=Invoke-Operation statistiques @{id=$base.id; action=$action; type='table'; nom='doc'}
                $fin.erreur | Should -Match '« doc » est une table virtuelle'
            }
        }
    }
}

Describe 'Maintenance : compactage' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $dossier=New-Dossier
        $chemin=Join-Path $dossier 'ventes été.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        # Environ 1,6 Mio.
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); $($remplir -f 3000)"}
        $versionInto=(Get-Etat $base.id).vacuumInto
    }
    AfterEach { Close-Serveur $etat }

    It 'VACUUM exige l''accord explicite puis réduit le fichier après suppression de lignes' {
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='DELETE FROM t WHERE id % 3 <> 0'}
        $empreinte=Get-Empreinte $chemin
        foreach ($corps in @(@{id=$base.id}, @{id=$base.id; accord=$false}, @{id=$base.id; accord='oui'}, @{id=$base.id; accord=1})) {
            $corps.travail=New-Travail
            $r=Invoke-Maintenance vacuum $corps
            $r.StatusCode | Should -Be 400
            (ConvertFrom-Json $r.Texte).erreur | Should -Match 'accord explicite'
        }
        (Invoke-Maintenance vacuum @{id=$base.id; travail=(New-Travail); accord=$true; autoVacuum='INCREMENTAL'}).StatusCode | Should -Be 400
        (Invoke-Maintenance vacuum @{id=$base.id; travail='court'; accord=$true}).StatusCode | Should -Be 400
        (Invoke-Maintenance vacuum @{id='inconnue'; travail=(New-Travail); accord=$true}).StatusCode | Should -Be 404
        Get-Empreinte $chemin | Should -Be $empreinte
        $e=Get-Etat $base.id
        $e.pagesLibres | Should -BeGreaterThan 0
        $fin=Invoke-Operation vacuum @{id=$base.id; accord=$true}
        $fin.fin | Should -BeTrue
        $fin.operation | Should -Be 'vacuum'
        $fin.journal | Should -Be 'delete'
        $fin.avant.octets | Should -Be $e.octets
        $fin.avant.pagesLibres | Should -Be $e.pagesLibres
        $fin.apres.pagesLibres | Should -Be 0
        $fin.apres.pages | Should -BeLessThan $fin.avant.pages
        $fin.apres.octets | Should -BeLessThan ($fin.avant.octets/2)
        $fin.apres.octets | Should -Be ([IO.FileInfo]::new($chemin)).Length
        $fin.apres.autoVacuum | Should -Be 'none'
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 1000
        Read-Valeur $chemin 'PRAGMA integrity_check' | Should -Be 'ok'
        Get-Fichiers $dossier | Should -Be 'ventes été.sqlite'
    }

    It 'VACUUM change auto_vacuum ; incremental_vacuum libère les pages demandées' {
        $fin=Invoke-Operation vacuum-incremental @{id=$base.id; pages=1}
        $fin.erreur | Should -Match 'auto_vacuum = INCREMENTAL ; cette base est en NONE'
        $fin=Invoke-Operation vacuum @{id=$base.id; accord=$true; autoVacuum='incremental'}
        $fin.avant.autoVacuum | Should -Be 'none'
        $fin.apres.autoVacuum | Should -Be 'incremental'
        Read-Valeur $chemin 'PRAGMA auto_vacuum' | Should -Be 2
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='DELETE FROM t WHERE id > 1000'}
        $e=Get-Etat $base.id
        $e.autoVacuum | Should -Be 'incremental'
        $e.pagesLibres | Should -BeGreaterThan 3
        $fin=Invoke-Operation vacuum-incremental @{id=$base.id; pages=3}
        $fin.fin | Should -BeTrue
        $fin.pagesDemandees | Should -Be 3
        $fin.journal | Should -Be 'delete'
        $fin.avant.pagesLibres | Should -Be $e.pagesLibres
        $fin.apres.pagesLibres | Should -Be ($e.pagesLibres-3)
        $fin.apres.pages | Should -Be ($fin.avant.pages-3)
        $fin.apres.octets | Should -Be ($fin.avant.octets-3*$fin.avant.taillePage)
        $fin=Invoke-Operation vacuum-incremental @{id=$base.id}
        $fin.pagesDemandees | Should -Be 0
        $fin.apres.pagesLibres | Should -Be 0
        ([IO.FileInfo]::new($chemin)).Length | Should -Be ($fin.apres.pages*$fin.apres.taillePage)
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 1000
        foreach ($pages in -1,'3',2.5,([long][int]::MaxValue+1)) {
            (Invoke-Maintenance vacuum-incremental @{id=$base.id; travail=(New-Travail); pages=$pages}).StatusCode | Should -Be 400 -Because "$pages"
        }
    }

    It 'VACUUM est refusé (409) tant qu''une transaction est ouverte dans la page' {
        $empreinte=Get-Empreinte $chemin
        # Transaction de la connexion de la base (explorateur).
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='BEGIN; DELETE FROM t WHERE id > 2000'}
        (Get-Etat $base.id).transaction | Should -Match 'transaction est ouverte'
        $r=Invoke-Maintenance vacuum @{id=$base.id; travail=(New-Travail); accord=$true}
        $r.StatusCode | Should -Be 409
        (ConvertFrom-Json $r.Texte).erreur | Should -Match 'Validez-la \(COMMIT\) ou annulez-la \(ROLLBACK\)'
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='ROLLBACK'}
        # Transaction d'une fenêtre de requête.
        $onglet=Invoke-PsSqliteJson $etat /api/modules/requete/ouvrir @{id=$base.id}
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/executer @{id=$base.id; onglet=$onglet.id; sql="BEGIN; INSERT INTO t(x) VALUES ('onglet')"}
        (Invoke-Maintenance vacuum @{id=$base.id; travail=(New-Travail); accord=$true}).StatusCode | Should -Be 409
        Get-Empreinte $chemin | Should -Be $empreinte
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/executer @{id=$base.id; onglet=$onglet.id; sql='COMMIT'}
        (Get-Etat $base.id).transaction | Should -BeNullOrEmpty
        (Invoke-Operation vacuum @{id=$base.id; accord=$true}).fin | Should -BeTrue
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 3001
    }

    It 'VACUUM sans accès exclusif : SQLITE_BUSY expliqué, base intacte' {
        $autre=[PsSqlite.Connexion]::new($chemin,$false,$false)
        try {
            $null=$autre.Lire("BEGIN IMMEDIATE; INSERT INTO t(x) VALUES ('autre programme')")
            $fin=Invoke-Operation vacuum @{id=$base.id; accord=$true}
            $fin.PSObject.Properties['fin'] | Should -BeNullOrEmpty
            $fin.code | Should -Be 5
            $fin.interrompue | Should -BeFalse
            $fin.erreur | Should -Match '^Le VACUUM a besoin d''un accès exclusif à la base\. Base occupée \(SQLITE_BUSY\)'
            $fin.dureeMs | Should -BeGreaterOrEqual 4000
        } finally {
            $null=$autre.Lire('ROLLBACK')
            $autre.Dispose()
        }
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 3000
        Read-Valeur $chemin 'PRAGMA integrity_check' | Should -Be 'ok'
    }

    It 'VACUUM INTO est refusé avant 3.27 avec une explication' {
        if ($versionInto) { Set-ItResult -Skipped -Because 'SQLite 3.27 ou plus récent : VACUUM INTO disponible' }
        $e=Get-Etat $base.id
        $e.motifVacuumInto | Should -Match '^VACUUM INTO demande SQLite 3\.27 ou plus récent ; version présente : 3\.2'
        $r=Invoke-Maintenance vacuum-into @{id=$base.id; travail=(New-Travail); chemin=(Join-Path $dossier 'copie.sqlite')}
        $r.StatusCode | Should -Be 400
        (ConvertFrom-Json $r.Texte).erreur | Should -Be $e.motifVacuumInto
        Get-Fichiers $dossier | Should -Be 'ventes été.sqlite'
    }

    It 'VACUUM INTO écrit une copie compacte, lisible et complète, sans toucher la base' {
        if (!$versionInto) { Set-ItResult -Skipped -Because 'VACUUM INTO demande SQLite 3.27' }
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='DELETE FROM t WHERE id % 2 = 0'}
        $avant=Get-Etat $base.id
        $empreinte=Get-Empreinte $chemin
        $destination=Join-Path $dossier 'copie compacte.sqlite'
        $fin=Invoke-Operation vacuum-into @{id=$base.id; chemin=$destination}
        $fin.fin | Should -BeTrue
        $fin.operation | Should -Be 'vacuum-into'
        $fin.chemin | Should -Be $destination
        $fin.copie.chemin | Should -Be $destination
        $fin.copie.octets | Should -Be ([IO.FileInfo]::new($destination)).Length
        ($fin.copie.pages*$fin.copie.taillePage) | Should -Be $fin.copie.octets
        $fin.copie.pagesLibres | Should -Be 0
        $fin.copie.octets | Should -BeLessThan $avant.octets
        $fin.source.pagesLibres | Should -Be $avant.pagesLibres
        Get-Empreinte $chemin | Should -Be $empreinte
        Get-Fichiers $dossier | Should -Be 'copie compacte.sqlite | ventes été.sqlite'
        Read-Valeur $destination 'SELECT count(*) FROM t' | Should -Be 1500
        Read-Valeur $destination 'SELECT max(x) FROM t' | Should -BeExactly '2999'.PadLeft(500,'0')
        Read-Valeur $destination 'PRAGMA integrity_check' | Should -Be 'ok'
        # Base en WAL : les écritures récentes, encore dans le journal, sont dans la copie.
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="PRAGMA journal_mode=WAL; INSERT INTO t(x) VALUES ('wal')"}
        Test-Path -LiteralPath "$chemin-wal" | Should -BeTrue
        $copieWal=Join-Path $dossier 'copie-wal.db'
        $fin=Invoke-Operation vacuum-into @{id=$base.id; chemin=$copieWal}
        $fin.fin | Should -BeTrue
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like 'copie-wal.db-*').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $dossier -Force | Where-Object Name -like '*.partiel*').Count | Should -Be 0
        Read-Valeur $copieWal "SELECT count(*) FROM t WHERE x='wal'" | Should -Be 1
    }

    It 'préserve les fichiers préexistants et refuse une copie avec un journal résiduel' {
        if (!$versionInto) { Set-ItResult -Skipped -Because 'VACUUM INTO demande SQLite 3.27' }
        $destination=Join-Path $dossier 'copie.db'
        $travail=New-Travail
        $autre=Join-Path $dossier ".copie.db.$travail.partiel"
        [IO.File]::WriteAllText($autre,'à conserver')
        (Invoke-Operation vacuum-into @{id=$base.id; chemin=$destination; travail=$travail}).fin | Should -BeTrue
        [IO.File]::ReadAllText($autre) | Should -BeExactly 'à conserver'
        [IO.File]::WriteAllText($destination,'ancienne copie')
        [IO.File]::WriteAllText("$destination-wal",'journal')
        $fin=Invoke-Operation vacuum-into @{id=$base.id; chemin=$destination; remplacer=$true}
        $fin.erreur | Should -Match 'journal ou fichier annexe'
        [IO.File]::ReadAllText($destination) | Should -BeExactly 'ancienne copie'
        [IO.File]::ReadAllText("$destination-wal") | Should -BeExactly 'journal'
        Get-Fichiers $dossier | Should -Be ".copie.db.$travail.partiel | copie.db | copie.db-wal | ventes été.sqlite"
    }

    It 'conserve la copie précédente quand le remplacement est impossible' {
        if (!$versionInto) { Set-ItResult -Skipped -Because 'VACUUM INTO demande SQLite 3.27' }
        $destination=Join-Path $dossier 'verrou.db'
        [IO.File]::WriteAllText($destination,'copie précédente')
        $verrou=[IO.File]::Open($destination,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::None)
        try {
            $fin=Invoke-Operation vacuum-into @{id=$base.id; chemin=$destination; remplacer=$true}
            $fin.erreur | Should -Not -BeNullOrEmpty
        } finally { $verrou.Dispose() }
        [IO.File]::ReadAllText($destination) | Should -BeExactly 'copie précédente'
        Get-Fichiers $dossier | Should -Be 'ventes été.sqlite | verrou.db'
    }

    It 'VACUUM INTO demande confirmation avant de remplacer et refuse les destinations interdites' {
        if (!$versionInto) { Set-ItResult -Skipped -Because 'VACUUM INTO demande SQLite 3.27' }
        $existe=Join-Path $dossier 'existe.sqlite'
        [IO.File]::WriteAllText($existe,'ancien')
        $r=Invoke-Maintenance vacuum-into @{id=$base.id; travail=(New-Travail); chemin=$existe}
        $r.StatusCode | Should -Be 200
        $reponse=ConvertFrom-Json $r.Texte
        $reponse.confirmer | Should -BeTrue
        $reponse.chemin | Should -Be $existe
        [IO.File]::ReadAllText($existe) | Should -BeExactly 'ancien'
        $fin=Invoke-Operation vacuum-into @{id=$base.id; chemin=$existe; remplacer=$true}
        $fin.fin | Should -BeTrue
        Read-Valeur $existe 'SELECT count(*) FROM t' | Should -Be 3000
        $null=New-Item -ItemType Directory -Path (Join-Path $dossier 'dossier.sqlite')
        $travail=New-Travail
        foreach ($cas in @(
            @{chemin=$chemin; attendu='ni la base'},
            @{chemin=$chemin.ToUpperInvariant(); attendu='ni la base'},
            @{chemin=(Join-Path $dossier 'sous\..\ventes été.sqlite'); attendu='ni la base'},
            @{chemin="$chemin-wal"; attendu='Extension'},
            @{chemin="$chemin-journal"; attendu='Extension'},
            @{chemin=(Join-Path $dossier 'copie.zip'); attendu='Extension'},
            @{chemin=(Join-Path $dossier 'absent\copie.sqlite'); attendu='Dossier introuvable'},
            @{chemin=(Join-Path $dossier 'dossier.sqlite'); attendu='désigne un dossier'},
            @{chemin='\\serveur\partage\copie.sqlite'; attendu='local'},
            @{chemin=''; attendu='Chemin manquant'}
        )) {
            $r=Invoke-Maintenance vacuum-into @{id=$base.id; travail=$travail; chemin=$cas.chemin}
            $r.StatusCode | Should -Be 400 -Because $cas.chemin
            (ConvertFrom-Json $r.Texte).erreur | Should -Match ([regex]::Escape($cas.attendu))
        }
        foreach ($corps in @(
            @{id=$base.id; travail='ABC'; chemin=(Join-Path $dossier 'x.sqlite')},
            @{id=$base.id; travail=$travail; chemin=(Join-Path $dossier 'x.sqlite'); remplacer='oui'},
            @{id=$base.id; travail=$travail})) {
            (Invoke-Maintenance vacuum-into $corps).StatusCode | Should -Be 400
        }
        (Invoke-Maintenance vacuum-into @{id='inconnue'; travail=$travail; chemin=(Join-Path $dossier 'x.sqlite')}).StatusCode | Should -Be 404
        Get-Fichiers $dossier | Should -Be 'dossier.sqlite | existe.sqlite | ventes été.sqlite'
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 3000
    }
}

Describe 'Maintenance : point de contrôle WAL' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $dossier=New-Dossier
        $chemin=Join-Path $dossier 'journal.sqlite'
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql="PRAGMA journal_mode=WAL; CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); $($remplir -f 500)"}
    }
    AfterEach { Close-Serveur $etat }

    It 'exécute PASSIVE, FULL, RESTART et TRUNCATE et rend bloqué, trames du journal et trames recopiées' {
        (Get-Etat $base.id).journal | Should -Be 'wal'
        foreach ($mode in 'PASSIVE','FULL','RESTART','TRUNCATE') {
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql=($remplir -f 200)}
            $walAvant=([IO.FileInfo]::new("$chemin-wal")).Length
            $walAvant | Should -BeGreaterThan 0
            $fin=Invoke-Operation checkpoint @{id=$base.id; mode=$mode}
            $fin.fin | Should -BeTrue -Because $mode
            $fin.operation | Should -Be 'checkpoint'
            $fin.mode | Should -Be $mode
            $fin.bloque | Should -Be 0
            $fin.octetsWalAvant | Should -Be $walAvant
            $fin.taillePage | Should -BeGreaterThan 0
            $fin.octets | Should -Be ([IO.FileInfo]::new($chemin)).Length
            if ($mode -eq 'TRUNCATE') {
                $fin.trames | Should -Be 0
                $fin.recopiees | Should -Be 0
                $fin.octetsWalApres | Should -Be 0
                ([IO.FileInfo]::new("$chemin-wal")).Length | Should -Be 0
            } else {
                $fin.trames | Should -BeGreaterThan 0 -Because $mode
                $fin.recopiees | Should -Be $fin.trames
                $fin.octetsWalApres | Should -Be $walAvant
            }
        }
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 1300
    }

    It 'signale bloqué = 1 quand un lecteur retient un ancien instantané' {
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql=($remplir -f 100)}
        $lecteur=[PsSqlite.Connexion]::new($chemin,$true,$false)
        try {
            $null=$lecteur.Lire('BEGIN; SELECT count(*) FROM t')
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql=($remplir -f 100)}
            $fin=Invoke-Operation checkpoint @{id=$base.id; mode='PASSIVE'}
            $fin.bloque | Should -Be 0
            $fin.recopiees | Should -BeLessThan $fin.trames
            $fin=Invoke-Operation checkpoint @{id=$base.id; mode='FULL'}
            $fin.fin | Should -BeTrue
            $fin.bloque | Should -Be 1
            $fin.recopiees | Should -BeLessThan $fin.trames
        } finally {
            $null=$lecteur.Lire('COMMIT')
            $lecteur.Dispose()
        }
        $fin=Invoke-Operation checkpoint @{id=$base.id; mode='TRUNCATE'}
        $fin.bloque | Should -Be 0
        $fin.octetsWalApres | Should -Be 0
    }

    It 'refuse le point de contrôle hors WAL et les modes inconnus' {
        foreach ($mode in 'passive','NORMAL','',1) {
            (Invoke-Maintenance checkpoint @{id=$base.id; travail=(New-Travail); mode=$mode}).StatusCode | Should -Be 400 -Because "$mode"
        }
        (Invoke-Maintenance checkpoint @{id=$base.id; travail=(New-Travail)}).StatusCode | Should -Be 400
        $null=Invoke-PsSqliteJson $etat /api/executer @{id=$base.id; sql='PRAGMA journal_mode=DELETE'}
        $fin=Invoke-Operation checkpoint @{id=$base.id; mode='PASSIVE'}
        $fin.PSObject.Properties['fin'] | Should -BeNullOrEmpty
        $fin.erreur | Should -Be "La base n'est pas en mode WAL (journal_mode = delete) : aucun point de contrôle à faire."
    }
}

Describe 'Maintenance : interruption' {
    BeforeAll {
        # Environ 20 Mio, dont la moitié en pages libres.
        $modele=Join-Path $TestDrive 'modele-interruption.sqlite'
        New-Base $modele "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); CREATE INDEX ix ON t(x); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<20000) INSERT INTO t(x) SELECT printf('%0500d',i) FROM n; DELETE FROM t WHERE id % 2 = 0;"
        # Exécute la route et demande l'arrêt dès le premier paquet du flux.
        function Invoke-Interrompue([string]$Route,[hashtable]$Corps) {
            $travail=New-Travail
            $Corps.travail=$travail
            $ctx=New-PsSqliteSimulation $etat "/api/modules/maintenance/$Route" (ConvertTo-Json -Compress -InputObject $Corps)
            $espion=[EspionFlux]::new()
            $espion.AuPremier=[Action]{ $null=[PsSqlite.Maintenance]::Interrompre($travail) }.GetNewClosure()
            $ctx.Response.OutputStream=$espion
            & ([scriptblock]::Create($requete)) $ctx $etat
            $ctx.Response.StatusCode | Should -Be 200
            Read-Paquets ([Text.Encoding]::UTF8.GetString($espion.ToArray()))
        }
    }
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $dossier=New-Dossier
        $chemin=Join-Path $dossier 'ventes.sqlite'
        [IO.File]::Copy($modele,$chemin)
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin}
    }
    AfterEach { Close-Serveur $etat }

    It 'arrête integrity_check : aucun résultat, message clair' {
        $paquets=Invoke-Interrompue integrite @{id=$base.id; controle='integrity_check'}
        $paquets[0].etape | Should -Be 'integrity_check'
        $fin=$paquets[-1]
        $fin.interrompue | Should -BeTrue
        $fin.erreur | Should -Be 'Contrôle interrompu avant la fin : aucun résultat.'
        $fin.code | Should -Be 9
        $fin.operation | Should -Be 'integrity_check'
        @($paquets | Where-Object { $_.fin }).Count | Should -Be 0
    }

    It 'arrête le VACUUM : SQLite annule, la base est inchangée' {
        $avant=Get-Etat $base.id
        $empreinte=Get-Empreinte $chemin
        $fin=(Invoke-Interrompue vacuum @{id=$base.id; accord=$true})[-1]
        $fin.interrompue | Should -BeTrue
        $fin.erreur | Should -Be 'Opération interrompue : SQLite a annulé sa transaction, la base est inchangée.'
        Get-Empreinte $chemin | Should -Be $empreinte
        $apres=Get-Etat $base.id
        $apres.pages | Should -Be $avant.pages
        $apres.pagesLibres | Should -Be $avant.pagesLibres
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 10000
        Read-Valeur $chemin 'PRAGMA quick_check' | Should -Be 'ok'
        Get-Fichiers $dossier | Should -Be 'ventes.sqlite'
    }

    It 'arrête VACUUM INTO sans laisser de fichier' {
        if (!(Get-Etat $base.id).vacuumInto) { Set-ItResult -Skipped -Because 'VACUUM INTO demande SQLite 3.27' }
        $destination=Join-Path $dossier 'copie.sqlite'
        $fin=(Invoke-Interrompue vacuum-into @{id=$base.id; chemin=$destination})[-1]
        $fin.interrompue | Should -BeTrue
        $fin.erreur | Should -Be "VACUUM INTO interrompu : aucun fichier n'a été écrit."
        Test-Path -LiteralPath $destination | Should -BeFalse
        Get-Fichiers $dossier | Should -Be 'ventes.sqlite'
    }

    It 'arrête l''opération quand la page se ferme (écriture du flux impossible)' {
        $avant=Get-Etat $base.id
        $ctx=New-PsSqliteSimulation $etat /api/modules/maintenance/vacuum (ConvertTo-Json -Compress -InputObject @{id=$base.id; accord=$true; travail=(New-Travail)})
        $coupe=[FluxCoupe]::new()
        $ctx.Response.OutputStream=$coupe
        & ([scriptblock]::Create($requete)) $ctx $etat
        $coupe.Ecritures | Should -BeGreaterThan 0
        $apres=Get-Etat $base.id
        $apres.pagesLibres | Should -Be $avant.pagesLibres
        Read-Valeur $chemin 'SELECT count(*) FROM t' | Should -Be 10000
    }

    It 'ne fait rien pour un travail inconnu ou terminé' {
        (Invoke-PsSqliteJson $etat /api/modules/maintenance/interrompre @{travail=(New-Travail)}).interrompu | Should -BeFalse
        (Invoke-PsSqliteJson $etat /api/modules/maintenance/interrompre @{}).interrompu | Should -BeFalse
        $travail=New-Travail
        (Invoke-Operation integrite @{id=$base.id; controle='quick_check'; travail=$travail}).nombre | Should -Be 0
        (Invoke-PsSqliteJson $etat /api/modules/maintenance/interrompre @{travail=$travail}).interrompu | Should -BeFalse
    }
}

Describe 'Maintenance : lecture seule' {
    BeforeEach {
        $dossier=New-Dossier
        $chemin=Join-Path $dossier 'lecture.sqlite'
        New-Base $chemin "CREATE TABLE t(id INTEGER PRIMARY KEY, x TEXT); CREATE INDEX ix ON t(x); INSERT INTO t(x) VALUES ('a'),('b');"
        $ecritures=@(
            @('statistiques',@{action='analyze'}),
            @('statistiques',@{action='optimize'}),
            @('statistiques',@{action='reindex'; type='index'; nom='ix'}),
            @('vacuum',@{accord=$true}),
            @('vacuum-into',@{chemin=(Join-Path $dossier 'copie.sqlite')}),
            @('vacuum-incremental',@{pages=1}),
            @('checkpoint',@{mode='TRUNCATE'}))
    }

    It 'base ouverte en lecture seule : écritures refusées (403), contrôles d''intégrité permis' {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        try {
            $empreinte=Get-Empreinte $chemin
            $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin; lectureSeule=$true}
            $base.lectureSeule | Should -BeTrue
            (Get-Etat $base.id).lectureSeule | Should -BeTrue
            foreach ($cas in $ecritures) {
                $corps=$cas[1].Clone()
                $corps.id=$base.id
                $corps.travail=New-Travail
                $r=Invoke-Maintenance $cas[0] $corps
                $r.StatusCode | Should -Be 403 -Because $cas[0]
                (ConvertFrom-Json $r.Texte).erreur | Should -Match 'lecture seule : seuls les contrôles'
            }
            foreach ($controle in 'quick_check','integrity_check','foreign_key_check') {
                (Invoke-Operation integrite @{id=$base.id; controle=$controle}).nombre | Should -Be 0
            }
            Get-Empreinte $chemin | Should -Be $empreinte
            Get-Fichiers $dossier | Should -Be 'lecture.sqlite'
        } finally { Close-Serveur $etat }
    }

    It 'serveur lancé avec -LectureSeule : mêmes refus, contrôles permis' {
        $serveur=New-PsSqliteEtat 8781 $true $racine $fichiers
        try {
            $empreinte=Get-Empreinte $chemin
            $base=Invoke-PsSqliteJson $serveur /api/ouvrir @{chemin=$chemin}
            $base.lectureSeule | Should -BeTrue
            (Get-Etat $base.id $serveur).lectureSeule | Should -BeTrue
            foreach ($cas in $ecritures) {
                $corps=$cas[1].Clone()
                $corps.id=$base.id
                $corps.travail=New-Travail
                (Invoke-Maintenance $cas[0] $corps $serveur).StatusCode | Should -Be 403 -Because $cas[0]
            }
            (Invoke-Operation integrite @{id=$base.id; controle='integrity_check'} $serveur).nombre | Should -Be 0
            Get-Empreinte $chemin | Should -Be $empreinte
        } finally { Close-Serveur $serveur }
    }
}
