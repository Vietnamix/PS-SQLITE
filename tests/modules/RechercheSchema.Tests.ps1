BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    # L'autorisateur de l'application refuse ATTACH. Pour l'essai seulement, la connexion de la session
    # l'exécute sur son propre thread, autorisateur retiré le temps de l'instruction puis remis : réflexion
    # sur Session.Planifier, Connexion.db, Connexion.autoriser et N.sqlite3_set_authorizer (même DLL système).
    if (!('EssaiAttache' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Reflection;
using System.Threading.Tasks;
public static class EssaiAttache {
    const BindingFlags Interne = BindingFlags.NonPublic | BindingFlags.Instance;
    public sealed class Action {
        public string Sql;
        public string Agir(object c) {
            Type tc = c.GetType();
            MethodInfo poser = tc.Assembly.GetType("PsSqlite.N").GetMethod("sqlite3_set_authorizer");
            IntPtr db = (IntPtr)tc.GetField("db", Interne).GetValue(c);
            object autoriser = tc.GetField("autoriser", Interne).GetValue(c);
            poser.Invoke(null, new object[] {db, null, IntPtr.Zero});
            try { tc.GetMethod("Lire").Invoke(c, new object[] {Sql}); }
            finally { poser.Invoke(null, new object[] {db, autoriser, IntPtr.Zero}); }
            return null;
        }
    }
    public static void Executer(object session, string sql) {
        Type ts = session.GetType();
        Type tc = ts.Assembly.GetType("PsSqlite.Connexion");
        Type tf = typeof(Func<,>).MakeGenericType(tc, typeof(string));
        Delegate d = Delegate.CreateDelegate(tf, new Action { Sql = sql }, typeof(Action).GetMethod("Agir"));
        var tache = (Task<string>)ts.GetMethod("Planifier", Interne).Invoke(session, new object[] {d});
        tache.GetAwaiter().GetResult();
    }
}
'@
    }
    function Find-Schema([hashtable]$Corps, $Etat = $script:etat, [int]$Statut = 200) {
        if (!$Corps.ContainsKey('id')) { $Corps.id = $script:baseRecherche.id }
        $r = Invoke-PsSqliteSimulation $Etat /api/modules/recherche (ConvertTo-Json -InputObject $Corps -Compress -Depth 4)
        $r.StatusCode | Should -Be $Statut -Because $r.Texte
        return ,(ConvertFrom-Json -InputObject $r.Texte)
    }
    function Get-Noms($Resultat) { @($Resultat.objets | ForEach-Object { "$($_.schema).$($_.nom)" }) }
    function New-Base($Etat, [string]$Nom, [string]$Sql) {
        $chemin = Join-Path $TestDrive $Nom
        $b = Invoke-PsSqliteJson $Etat /api/creer @{chemin=$chemin}
        if ($Sql) { $null = Invoke-PsSqliteJson $Etat /api/executer @{id=$b.id; sql=$Sql} }
        return $b
    }
    $script:ddl = @"
CREATE TABLE clients(id INTEGER PRIMARY KEY, prénom TEXT NOT NULL, ville TEXT, code_postal TEXT);
CREATE TABLE commandes(id INTEGER PRIMARY KEY, client_id INTEGER REFERENCES clients(id), montant REAL CHECK (montant >= 0));
CREATE VIEW v_ventes_evry AS
  SELECT c.prénom, sum(m.montant) AS total
  FROM clients c JOIN commandes m ON m.client_id = c.id
  WHERE c.ville = 'Évry' GROUP BY c.id;
CREATE INDEX ix_clients_ville ON clients(ville);
CREATE UNIQUE INDEX ux_commandes ON commandes(client_id, montant) WHERE montant > 0;
CREATE TRIGGER tr_commandes_audit AFTER INSERT ON commandes BEGIN
  SELECT RAISE(ABORT, 'Montant négatif') WHERE NEW.montant < 0;
END;
CREATE TABLE "Élèves"(nom TEXT, "Prénom de l'élève" TEXT);
CREATE TABLE lent(x TEXT DEFAULT '$('a' * 40)!');
"@
    $script:versionVue = (ConvertFrom-Json -InputObject ([PsSqlite.Connexion]::Capacites('essai',$false,$TestDrive))).version
}

Describe 'Recherche dans le schéma (F-072)' {
    BeforeAll {
        $script:etat = New-PsSqliteEtat 8798 $false $TestDrive $fichiers
        $script:baseRecherche = New-Base $etat 'recherche été.sqlite' $ddl
    }
    AfterAll {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'cherche dans les noms d''objets seulement quand le lieu est « nom »' {
        $r = Find-Schema @{texte='ventes'; lieux=@('nom')}
        Get-Noms $r | Should -Be @('main.v_ventes_evry')
        $o = $r.objets[0]
        $o.type | Should -BeExactly 'view'
        @($o.occurrences).Count | Should -Be 1
        $o.occurrences[0].lieu | Should -BeExactly 'nom'
        $o.occurrences[0].debut | Should -Be 2
        $o.occurrences[0].fin | Should -Be 8
        $r.total | Should -Be 1
        $r.objetsTrouves | Should -Be 1
        $o.sql | Should -Match '^CREATE VIEW v_ventes_evry'
    }

    It 'cherche dans les noms de colonnes des tables et des vues' {
        $r = Find-Schema @{texte='code_postal'; lieux=@('colonne')}
        Get-Noms $r | Should -Be @('main.clients')
        $r.objets[0].occurrences[0].lieu | Should -BeExactly 'colonne'
        $r.objets[0].occurrences[0].colonne | Should -BeExactly 'code_postal'
        # Colonne d'une vue : son alias.
        $r = Find-Schema @{texte='total'; lieux=@('colonne')}
        Get-Noms $r | Should -Be @('main.v_ventes_evry')
        $r.objets[0].occurrences[0].colonne | Should -BeExactly 'total'
    }

    It 'cherche dans le texte SQL avec position et numéro de ligne' {
        $r = Find-Schema @{texte='RAISE'; lieux=@('sql')}
        Get-Noms $r | Should -Be @('main.tr_commandes_audit')
        $x = $r.objets[0].occurrences[0]
        $x.lieu | Should -BeExactly 'sql'
        $x.ligne | Should -Be 2
        $r.objets[0].sql.Substring($x.debut,$x.fin-$x.debut) | Should -BeExactly 'RAISE'
        $r.objets[0].table | Should -BeExactly 'commandes'
    }

    It 'compte toutes les occurrences, regroupées par objet, dans tous les lieux par défaut' {
        $r = Find-Schema @{texte='montant'}
        Get-Noms $r | Should -Be @('main.commandes','main.v_ventes_evry','main.ux_commandes','main.tr_commandes_audit')
        $commandes = $r.objets[0]
        # Colonne « montant » et deux fois dans le CREATE TABLE (colonne et CHECK).
        $commandes.nombre | Should -Be 3
        @($commandes.occurrences | Where-Object lieu -eq 'colonne').Count | Should -Be 1
        @($commandes.occurrences | Where-Object lieu -eq 'sql').Count | Should -Be 2
        # « Montant négatif » compte aussi sans respect de la casse.
        ($r.objets | Where-Object nom -eq 'tr_commandes_audit').nombre | Should -Be 2
        $r.total | Should -Be (($r.objets | Measure-Object nombre -Sum).Sum)
        $r.objetsTrouves | Should -Be 4
        $r.parcourus | Should -Be 8
        $r.tronque | Should -BeFalse
        @($r.schemas) | Should -Contain 'main'
        @($r.schemas) | Should -Contain 'temp'
    }

    It 'filtre par type d''objet' {
        $r = Find-Schema @{texte='commandes'; types=@('index')}
        Get-Noms $r | Should -Be @('main.ux_commandes')
        $r.parcourus | Should -Be 2
        $r = Find-Schema @{texte='commandes'; types=@('trigger','table')}
        Get-Noms $r | Should -Be @('main.commandes','main.tr_commandes_audit')
    }

    It 'respecte la casse sur demande' {
        (Find-Schema @{texte='raise'; lieux=@('sql')}).total | Should -Be 1
        (Find-Schema @{texte='raise'; lieux=@('sql'); casse=$true}).total | Should -Be 0
        (Find-Schema @{texte='RAISE'; lieux=@('sql'); casse=$true}).total | Should -Be 1
    }

    It 'ignore les accents par défaut et renvoie les positions du texte d''origine' {
        $r = Find-Schema @{texte='evry'; lieux=@('sql'); types=@('view')}
        $x = @($r.objets[0].occurrences | Where-Object { $r.objets[0].sql.Substring($_.debut,$_.fin-$_.debut) -ceq 'Évry' })
        $x.Count | Should -Be 1
        (Find-Schema @{texte='evry'; lieux=@('sql'); types=@('view'); accents=$true}).objets[0].occurrences.Count | Should -Be 1
        (Find-Schema @{texte='Évry'; lieux=@('sql'); types=@('view'); accents=$true; casse=$true}).total | Should -Be 1
        $r = Find-Schema @{texte='ELEVE'; lieux=@('nom','colonne')}
        Get-Noms $r | Should -Be @('main.Élèves')
        $o = $r.objets[0]
        ($o.occurrences | Where-Object lieu -eq 'nom').debut | Should -Be 0
        ($o.occurrences | Where-Object lieu -eq 'nom').fin | Should -Be 5
        ($o.occurrences | Where-Object lieu -eq 'colonne').colonne | Should -BeExactly "Prénom de l'élève"
        (Find-Schema @{texte='ELEVE'; lieux=@('nom','colonne'); accents=$true}).total | Should -Be 0
        (Find-Schema @{texte='élève'; lieux=@('nom','colonne'); accents=$true}).total | Should -Be 2
        # Texte décomposé (e + accent combinant) : l'occurrence couvre la marque.
        $r = Find-Schema @{texte="pre$([char]0x301)nom"; lieux=@('colonne'); types=@('table')}
        Get-Noms $r | Should -Be @('main.clients','main.Élèves')
    }

    It 'cherche un mot entier' {
        (Find-Schema @{texte='ville'; lieux=@('nom')}).total | Should -Be 1
        (Find-Schema @{texte='ville'; lieux=@('nom'); motEntier=$true}).total | Should -Be 0
        $r = Find-Schema @{texte='ville'; lieux=@('sql'); motEntier=$true}
        Get-Noms $r | Should -Be @('main.clients','main.v_ventes_evry','main.ix_clients_ville')
        ($r.objets | Where-Object nom -eq 'ix_clients_ville').nombre | Should -Be 1
        # Au milieu d'un mot accentué, pas de faux mot entier.
        (Find-Schema @{texte='nom'; lieux=@('colonne'); motEntier=$true}).total | Should -Be 1
    }

    It 'accepte une expression régulière .NET valide, avec mot entier' {
        $r = Find-Schema @{texte='^CREATE\s+UNIQUE'; lieux=@('sql'); expression=$true}
        Get-Noms $r | Should -Be @('main.ux_commandes')
        $r.objets[0].occurrences[0].debut | Should -Be 0
        $r = Find-Schema @{texte='client(s|_id)'; lieux=@('colonne'); expression=$true; motEntier=$true}
        Get-Noms $r | Should -Be @('main.commandes')
        # Une expression qui ne trouve que des chaînes vides ne compte rien.
        (Find-Schema @{texte='\b'; lieux=@('nom'); expression=$true}).total | Should -Be 0
    }

    It 'refuse une expression régulière invalide, même habillée en mot entier' {
        $r = Find-Schema @{texte='(abc'; expression=$true} -Statut 400
        $r.erreur | Should -Match '^Expression régulière invalide'
        $r = Find-Schema @{texte='a)(b'; expression=$true; motEntier=$true} -Statut 400
        $r.erreur | Should -Match '^Expression régulière invalide'
        # Sans expression, les mêmes caractères sont cherchés littéralement.
        (Find-Schema @{texte='(abc'}).total | Should -Be 0
    }

    It 'arrête une expression régulière catastrophique au délai maximal' {
        $chrono = [Diagnostics.Stopwatch]::StartNew()
        $r = Find-Schema @{texte='(a+)+$'; lieux=@('sql'); types=@('table'); expression=$true} -Statut 400
        $chrono.Stop()
        $r.erreur | Should -Match 'trop lente'
        $r.erreur | Should -Match 'main\.lent'
        $chrono.ElapsedMilliseconds | Should -BeLessThan 5000
        Write-Host "Motif catastrophique arrêté en $($chrono.ElapsedMilliseconds) ms."
    }

    It 'applique le budget global de la recherche' {
        $avant = [PsSqlite.MotifRecherche]::BudgetMs
        try {
            [PsSqlite.MotifRecherche]::BudgetMs = -1
            $r = Find-Schema @{texte='a'} -Statut 400
            $r.erreur | Should -Match 'Recherche trop longue'
        } finally { [PsSqlite.MotifRecherche]::BudgetMs = $avant }
    }

    It 'cherche dans le schéma temp de la connexion de la base' {
        $null = Invoke-PsSqliteJson $etat /api/executer @{id=$script:baseRecherche.id; sql='CREATE TEMP TABLE tmp_prenoms(prénom_temp); CREATE TEMP VIEW tmp_vue AS SELECT 1 AS un'}
        $r = Find-Schema @{texte='prenom'}
        Get-Noms $r | Should -Contain 'temp.tmp_prenoms'
        $o = $r.objets | Where-Object nom -eq 'tmp_prenoms'
        $o.schema | Should -BeExactly 'temp'
        @($o.occurrences.lieu) | Should -Contain 'nom'
        @($o.occurrences.lieu) | Should -Contain 'colonne'
        (Find-Schema @{texte='tmp_vue'; types=@('view')}).objets[0].schema | Should -BeExactly 'temp'
        @((Find-Schema @{texte='prenom'}).schemas)[0..1] | Should -Be @('main','temp')
    }

    It 'cherche dans une base attachée par la connexion d''essai' {
        $chemin = Join-Path $TestDrive 'archives.sqlite'
        $c = [PsSqlite.Connexion]::new($chemin,$false,$true)
        try { $null = $c.Lire('CREATE TABLE archives_2025(ancien_client TEXT); CREATE INDEX ix_archives ON archives_2025(ancien_client)') }
        finally { $c.Dispose() }
        # Par l'application, ATTACH reste refusé.
        $refus = Invoke-PsSqliteSimulation $etat /api/executer (ConvertTo-Json -Compress -InputObject @{id=$script:baseRecherche.id; sql="ATTACH '$chemin' AS arch"})
        $refus.StatusCode | Should -Be 400
        [EssaiAttache]::Executer($etat.Sessions[$script:baseRecherche.id],"ATTACH '$($chemin.Replace("'","''"))' AS arch")
        $r = Find-Schema @{texte='ancien'}
        @($r.schemas) | Should -Contain 'arch'
        Get-Noms $r | Should -Be @('arch.archives_2025','arch.ix_archives')
        ($r.objets[0].occurrences | Where-Object lieu -eq 'colonne').colonne | Should -BeExactly 'ancien_client'
        # L'autorisateur est rétabli après l'essai.
        $refus = Invoke-PsSqliteSimulation $etat /api/executer (ConvertTo-Json -Compress -InputObject @{id=$script:baseRecherche.id; sql="DETACH arch"})
        $refus.StatusCode | Should -Be 400
    }

    It 'signale une vue dont les colonnes sont illisibles sans arrêter la recherche' {
        $b = New-Base $etat 'vue-cassee.sqlite' 'CREATE TABLE t(a); CREATE VIEW v_cassee AS SELECT a FROM t; DROP TABLE t; CREATE TABLE autre(cassee_aussi)'
        $r = Find-Schema @{id=$b.id; texte='cassee'}
        Get-Noms $r | Should -Be @('main.autre','main.v_cassee')
        @($r.avertissements).Count | Should -Be 1
        $r.avertissements[0].nom | Should -BeExactly 'v_cassee'
        $r.avertissements[0].erreur | Should -Match 'no such table'
    }

    It 'trouve une colonne générée de main quand la version vue lit table_xinfo' {
        $b = New-Base $etat 'generee.sqlite' 'CREATE TABLE g(a INTEGER, double_calcule INTEGER GENERATED ALWAYS AS (a * 2))'
        $r = Find-Schema @{id=$b.id; texte='double_calcule'; lieux=@('colonne')}
        $attendu = if ($versionVue -ge 3026000) { 1 } else { 0 }
        $r.total | Should -Be $attendu
    }

    It 'valide les entrées' {
        (Find-Schema @{id='inconnue'; texte='x'} -Statut 404).erreur | Should -Match 'Session introuvable'
        (Find-Schema @{texte=''} -Statut 400).erreur | Should -Match 'Texte à rechercher attendu'
        (Find-Schema @{texte='   '} -Statut 400).erreur | Should -Match 'Texte à rechercher attendu'
        (Find-Schema @{texte=12} -Statut 400).erreur | Should -Match 'Texte à rechercher attendu'
        (Find-Schema @{texte=('x' * 501)} -Statut 400).erreur | Should -Match 'trop long'
        (Find-Schema @{texte='x'; casse='oui'} -Statut 400).erreur | Should -Match 'Booléen attendu pour casse'
        (Find-Schema @{texte='x'; types='table'} -Statut 400).erreur | Should -Match 'Tableau attendu pour types'
        (Find-Schema @{texte='x'; types=@('table','procedure')} -Statut 400).erreur | Should -Match 'inconnu : procedure'
        (Find-Schema @{texte='x'; lieux=@(1)} -Statut 400).erreur | Should -Match 'Chaînes attendues'
        $vide = Invoke-PsSqliteSimulation $etat /api/modules/recherche ('{"id":"' + $script:baseRecherche.id + '","texte":"x","lieux":[]}')
        $vide.StatusCode | Should -Be 400
        (ConvertFrom-Json $vide.Texte).erreur | Should -Match 'au moins une valeur'
        (Invoke-PsSqliteSimulation $etat /api/modules/recherche '').StatusCode | Should -Be 404
    }
}

Describe 'Recherche en lecture seule' {
    It 'est permise avec -LectureSeule et ne modifie pas le fichier' {
        $ecriture = New-PsSqliteEtat 8798 $false $TestDrive $fichiers
        $chemin = Join-Path $TestDrive 'lecture.sqlite'
        try {
            $b = Invoke-PsSqliteJson $ecriture /api/creer @{chemin=$chemin}
            $null = Invoke-PsSqliteJson $ecriture /api/executer @{id=$b.id; sql=$ddl}
        } finally {
            foreach ($s in $ecriture.Sessions.Values) { $s.Dispose() }
            $ecriture.Arret.Dispose()
        }
        $empreinte = (Get-FileHash -LiteralPath $chemin -Algorithm SHA256).Hash
        $date = [IO.File]::GetLastWriteTimeUtc($chemin)
        $lecture = New-PsSqliteEtat 8798 $true $TestDrive $fichiers
        try {
            $b = Invoke-PsSqliteJson $lecture /api/ouvrir @{chemin=$chemin}
            $b.lectureSeule | Should -BeTrue
            $r = Find-Schema @{id=$b.id; texte='montant'; expression=$true} -Etat $lecture
            $r.objetsTrouves | Should -Be 4
            $r = Find-Schema @{id=$b.id; texte='(abc'; expression=$true} -Etat $lecture -Statut 400
        } finally {
            foreach ($s in $lecture.Sessions.Values) { $s.Dispose() }
            $lecture.Arret.Dispose()
        }
        (Get-FileHash -LiteralPath $chemin -Algorithm SHA256).Hash | Should -BeExactly $empreinte
        [IO.File]::GetLastWriteTimeUtc($chemin) | Should -Be $date
        Test-Path -LiteralPath "$chemin-journal" | Should -BeFalse
        Test-Path -LiteralPath "$chemin-wal" | Should -BeFalse
    }

    It 'ne contient dans le moteur que des lectures' {
        $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\..\src\interop\modules\RechercheSchema.cs'))
        $source | Should -Not -Match '(?i)\b(INSERT|UPDATE|DELETE|CREATE|DROP|ALTER|ATTACH|REPLACE)\s'
        $source | Should -Not -Match 'Executer\('
    }
}

Describe 'Recherche sur une base de 2 000 objets' {
    BeforeAll {
        $script:etat = New-PsSqliteEtat 8798 $false $TestDrive $fichiers
        $script:baseRecherche = New-Base $etat 'volume.sqlite' $null
        $sql = [Text.StringBuilder]::new('BEGIN;')
        for ($i = 1; $i -le 800; $i++) {
            $p = [Math]::Max(1,$i-1)
            [void]$sql.Append("CREATE TABLE t$i(id INTEGER PRIMARY KEY, nom_$i TEXT, montant_$i REAL, date_$i TEXT, ref_$i INTEGER REFERENCES t$p(id));`n")
        }
        for ($i = 1; $i -le 400; $i++) {
            [void]$sql.Append("CREATE VIEW v$i AS`n  SELECT id, nom_$i AS libellé`n  FROM t$i`n  WHERE montant_$i > 0;`n")
        }
        for ($i = 1; $i -le 500; $i++) {
            $t = ($i % 800) + 1
            [void]$sql.Append("CREATE INDEX i$i ON t$t(montant_$t, date_$t);`n")
        }
        for ($i = 1; $i -le 300; $i++) {
            [void]$sql.Append("CREATE TRIGGER g$i AFTER UPDATE ON t$i BEGIN`n  UPDATE t$i SET date_$i = datetime('now') WHERE id = NEW.id;`nEND;`n")
        }
        [void]$sql.Append('COMMIT;')
        $null = $etat.Sessions[$script:baseRecherche.id].Executer($sql.ToString(),$null,$null,10)
        $script:mesures = [Collections.Generic.List[string]]::new()
    }
    AfterAll {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
        Write-Host ("Mesures (SQLite vue {0}) : {1}" -f $versionVue,($mesures -join ' ; '))
    }

    It 'parcourt les 2 000 objets rapidement pour <nom>' -ForEach @(
        @{nom='un texte fréquent dans tous les lieux'; corps=@{texte='montant'}; trouves=1700}
        @{nom='un texte absent'; corps=@{texte='introuvable'}; trouves=0}
        @{nom='une expression régulière en mot entier'; corps=@{texte='date_\d+'; expression=$true; motEntier=$true}; trouves=1600}
        @{nom='les noms seulement'; corps=@{texte='t1'; lieux=@('nom')}; trouves=111}
    ) {
        # Premier passage pour chauffer le compilateur des expressions, puis trois mesures.
        $null = Find-Schema $corps.Clone()
        $durees = foreach ($k in 1..3) {
            $chrono = [Diagnostics.Stopwatch]::StartNew()
            $r = Find-Schema $corps.Clone()
            $chrono.Stop()
            $chrono.ElapsedMilliseconds
        }
        $r.parcourus | Should -Be 2000
        $r.objetsTrouves | Should -Be $trouves
        $mediane = ($durees | Sort-Object)[1]
        $mesures.Add("$nom : route $mediane ms (moteur $($r.dureeMs) ms, $($r.total) occurrences)")
        $mediane | Should -BeLessThan 3000
    }
}
