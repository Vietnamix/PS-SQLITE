BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    if (!('MinuteurIndex' -as [type])) {
        # Interruption depuis un autre thread pendant que la route attend la fin du travail.
        Add-Type -TypeDefinition @'
public static class MinuteurIndex {
    public static System.Threading.Timer Lancer(System.Reflection.MethodInfo methode, string travail, int delai,
                                                System.Collections.Concurrent.ConcurrentQueue<object> resultats) {
        return new System.Threading.Timer(etat => resultats.Enqueue(methode.Invoke(null, new object[] { travail })),
                                          null, delai, 100);
    }
}
'@
    }
    function New-Travail { -join (1..32 | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) }) }
    function New-Bd([string]$Sql,[string]$Nom='index.sqlite') {
        $dossier=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null=New-Item -ItemType Directory -Path $dossier
        $session=Invoke-PsSqliteJson $etat /api/creer @{chemin=(Join-Path $dossier $Nom)}
        if ($Sql) { $null=Invoke-PsSqliteJson $etat /api/executer @{id=$session.id; sql=$Sql} }
        return $session
    }
    function Invoke-Index([string]$Operation,[hashtable]$Corps) {
        $r=Invoke-PsSqliteSimulation $etat "/api/modules/index/$Operation" (ConvertTo-Json -InputObject $Corps -Compress -Depth 8)
        return [pscustomobject]@{Statut=$r.StatusCode; Json=(ConvertFrom-Json -InputObject $r.Texte); Texte=$r.Texte}
    }
    function Read-Lignes($Session,[string]$Sql) {
        $r=Invoke-PsSqliteJson $etat /api/executer @{id=$Session.id; sql=$Sql; plafond=100000}
        return ,@($r.jeux[0].lignes)
    }
    # Instantané du schéma : objets, définitions et version du schéma.
    function Get-Schema($Session) {
        $lignes=Read-Lignes $Session "SELECT type||'|'||name||'|'||tbl_name||'|'||ifnull(sql,'') FROM sqlite_master ORDER BY type,name"
        $version=(Read-Lignes $Session 'PRAGMA schema_version')[0][0]
        return ((@(foreach ($l in $lignes) { $l[0] }) + "version=$version") -join "`n")
    }
    function Get-SqlIndex($Session,[string]$Nom) {
        $l=Read-Lignes $Session "SELECT sql FROM sqlite_master WHERE type='index' AND name='$($Nom.Replace("'","''"))'"
        if ($l.Count) { return $l[0][0] }
    }
    function Get-Cles($Session,[string]$Nom) {
        $lignes=Read-Lignes $Session "SELECT cid, name, desc, coll FROM pragma_index_xinfo('$($Nom.Replace("'","''"))') WHERE key=1 ORDER BY seqno"
        @(foreach ($l in $lignes) { '{0}/{1}/{2}/{3}' -f $l[0],$l[1],$l[2],$l[3] })
    }
    function Invoke-Appliquer($Session,[hashtable]$Definition,[string]$Ancien,[string]$AncienSql) {
        $corps=@{id=$Session.id; definition=$Definition; travail=(New-Travail)}
        if ($Ancien) { $corps.ancien=$Ancien; $corps.ancienSql=$AncienSql }
        Invoke-Index appliquer $corps
    }
}

Describe 'Concepteur d''index et rapport des index redondants' {
    BeforeEach { $etat=New-PsSqliteEtat 8782 $false $racine $fichiers }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    Context 'Création' {
        BeforeEach {
            $bd=New-Bd @"
CREATE TABLE clients(id INTEGER PRIMARY KEY, nom TEXT, ville TEXT, note REAL, code TEXT);
INSERT INTO clients(nom,ville,note,code) VALUES ('Léa','Lyon',12,'A1'),('léa','Paris',8,'A2'),('Marc','Lyon',15,'A3'),('Zoé',NULL,9,'A4');
"@
        }

        It 'lit la table, ses colonnes et les collations disponibles' {
            $r=Invoke-Index charger @{id=$bd.id; table='clients'}
            $r.Statut | Should -Be 200
            $r.Json.table | Should -BeExactly 'clients'
            @($r.Json.colonnes.nom) | Should -Be @('id','nom','ville','note','code')
            @($r.Json.collations)[0..2] | Should -Be @('BINARY','NOCASE','RTRIM')
            @($r.Json.noms) | Should -Contain 'clients'
            $r.Json.PSObject.Properties['index'] | Should -BeNullOrEmpty
        }

        It 'crée un index simple, en citant le nom, et rend la durée' {
            $r=Invoke-Appliquer $bd @{table='clients'; nom='ix_clients_ville'; termes=@(@{colonne='ville'})}
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly 'CREATE INDEX "main"."ix_clients_ville" ON "clients" ("ville" ASC);'
            $r.Json.stocke | Should -BeExactly 'CREATE INDEX "ix_clients_ville" ON "clients" ("ville" ASC)'
            $r.Json.modification | Should -BeFalse
            $r.Json.dureeMs | Should -BeGreaterOrEqual 0
            Get-Cles $bd 'ix_clients_ville' | Should -Be @('2/ville/0/BINARY')
        }

        It 'crée un index composite avec DESC et COLLATE NOCASE' {
            $def=@{table='clients'; nom='ix_comp'; termes=@(@{colonne='ville'},@{colonne='nom'; desc=$true; collation='NOCASE'},@{colonne='note'; desc=$true})}
            $r=Invoke-Appliquer $bd $def
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly 'CREATE INDEX "main"."ix_comp" ON "clients" ("ville" ASC, "nom" COLLATE NOCASE DESC, "note" DESC);'
            Get-Cles $bd 'ix_comp' | Should -Be @('2/ville/0/BINARY','1/nom/1/NOCASE','3/note/1/BINARY')
        }

        It 'crée un index sur expression et un index partiel' {
            $r=Invoke-Appliquer $bd @{table='clients'; nom='ix_expr'; termes=@(@{expression=' lower(nom) '; collation='RTRIM'})}
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly 'CREATE INDEX "main"."ix_expr" ON "clients" (lower(nom) COLLATE RTRIM ASC);'
            Get-Cles $bd 'ix_expr' | Should -Be @('-2//0/RTRIM')
            $r=Invoke-Appliquer $bd @{table='clients'; nom='ix_partiel'; where=" WHERE ville IS NOT NULL "; termes=@(@{colonne='note'})}
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly "CREATE INDEX `"main`".`"ix_partiel`" ON `"clients`" (`"note`" ASC)`nWHERE ville IS NOT NULL;"
            (Read-Lignes $bd "SELECT partial FROM pragma_index_list('clients') WHERE name='ix_partiel'")[0][0] | Should -Be 1
            # Relu par le concepteur : expression, collation et clause WHERE retrouvées.
            $relu=(Invoke-Index charger @{id=$bd.id; table='clients'; index='ix_expr'}).Json.index
            $relu.termes[0].expression | Should -BeExactly 'lower(nom)'
            $relu.termes[0].collation | Should -BeExactly 'RTRIM'
            (Invoke-Index charger @{id=$bd.id; table='clients'; index='ix_partiel'}).Json.index.where | Should -BeExactly 'ville IS NOT NULL'
        }

        It 'crée un index UNIQUE sur des valeurs distinctes' {
            $r=Invoke-Appliquer $bd @{table='clients'; nom='ux_code'; unique=$true; termes=@(@{colonne='code'})}
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly 'CREATE UNIQUE INDEX "main"."ux_code" ON "clients" ("code" ASC);'
            (Read-Lignes $bd "SELECT ""unique"" FROM pragma_index_list('clients') WHERE name='ux_code'")[0][0] | Should -Be 1
        }

        It 'refuse proprement un UNIQUE impossible à cause de doublons, sans rien changer' {
            $avant=Get-Schema $bd
            $r=Invoke-Appliquer $bd @{table='clients'; nom='ux_nom'; unique=$true; termes=@(@{colonne='nom'; collation='NOCASE'})}
            $r.Statut | Should -Be 400
            $r.Json.code | Should -Be 19
            $r.Json.erreur | Should -Match 'doublons'
            $r.Json.erreur | Should -Match '1 groupe de valeurs en double'
            $r.Json.erreur | Should -Match 'Aucune modification'
            Get-Schema $bd | Should -BeExactly $avant
            # La connexion reste utilisable, hors transaction.
            (Invoke-Appliquer $bd @{table='clients'; nom='ix_nom'; termes=@(@{colonne='nom'})}).Statut | Should -Be 200
        }

        It 'refuse si une transaction est ouverte sur la base' {
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$bd.id; sql='BEGIN'}
            $r=Invoke-Appliquer $bd @{table='clients'; nom='ix_v'; termes=@(@{colonne='ville'})}
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'transaction'
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$bd.id; sql='ROLLBACK'}
            Get-SqlIndex $bd 'ix_v' | Should -BeNullOrEmpty
        }
    }

    Context 'Validation par préparation' {
        BeforeEach {
            $bd=New-Bd "CREATE TABLE t(a, b TEXT, c); CREATE INDEX i_a ON t(a); CREATE VIEW v AS SELECT a FROM t; INSERT INTO t VALUES (1,'x',2);"
        }

        It 'prépare sans exécuter et explique chaque refus' {
            $avant=Get-Schema $bd
            $ok=Invoke-Index valider @{id=$bd.id; definition=@{table='t'; nom='i_b'; termes=@(@{colonne='b'})}}
            $ok.Json.valide | Should -BeTrue
            $ok.Json.sql | Should -BeExactly 'CREATE INDEX "main"."i_b" ON "t" ("b" ASC);'
            $cas=@(
                @{def=@{table='t'; nom='i_x'; termes=@(@{expression='upper(inconnue)'})}; motif='Colonne inconnue'}
                @{def=@{table='t'; nom='i_x'; termes=@(@{colonne='a'; collation='FRANCAIS'})}; motif='collation inconnue'}
                @{def=@{table='t'; nom='i_x'; where='random() > 0'; termes=@(@{colonne='a'})}; motif='non déterministe'}
                @{def=@{table='t'; nom='i_x'; termes=@(@{expression='(SELECT 1)'})}; motif='sous-requête'}
                @{def=@{table='t'; nom='i_a'; termes=@(@{colonne='b'})}; motif='existe déjà'}
                @{def=@{table='t'; nom='T'; termes=@(@{colonne='b'})}; motif='déjà pris'}
                @{def=@{table='t'; nom='sqlite_x'; termes=@(@{colonne='b'})}; motif='réservés'}
                @{def=@{table='t'; nom=''; termes=@(@{colonne='b'})}; motif='nom'}
                @{def=@{table='t'; nom='i_x'; termes=@()}; motif='au moins une'}
                @{def=@{table='t'; nom='i_x'; termes=@(@{colonne='zz'})}; motif='introuvable'}
                @{def=@{table='t'; nom='i_x'; termes=@(@{expression='"inconnue"'})}; motif='constante'}
                @{def=@{table='t'; nom='i_x'; termes=@(@{expression='a); DROP TABLE t; --'})}; motif='parenthèse'}
                @{def=@{table='t'; nom='i_x'; termes=@(@{expression='a, b'})}; motif='virgule'}
                @{def=@{table='t'; nom='i_x'; where='1; DROP TABLE t'; termes=@(@{colonne='a'})}; motif='point-virgule'}
                @{def=@{table='t'; nom='i_x'; where='a > 0 -- fin'; termes=@(@{colonne='a'})}; motif='commentaire'}
                @{def=@{table='v'; nom='i_x'; termes=@(@{colonne='a'})}; motif='vue'}
                @{def=@{table='absente'; nom='i_x'; termes=@(@{colonne='a'})}; motif='introuvable'}
            )
            foreach ($c in $cas) {
                $r=Invoke-Index valider @{id=$bd.id; definition=$c.def}
                $r.Statut | Should -Be 200 -Because $c.motif
                $r.Json.valide | Should -BeFalse -Because $c.motif
                $r.Json.erreur | Should -Match $c.motif -Because ($c.def | ConvertTo-Json -Compress -Depth 5)
            }
            # Préparer n'exécute rien : schéma, version et données inchangés.
            Get-Schema $bd | Should -BeExactly $avant
            (Read-Lignes $bd 'SELECT count(*) FROM t')[0][0] | Should -Be 1
        }

        It 'valide une modification qui garde le nom et situe une erreur de syntaxe' {
            $r=Invoke-Index valider @{id=$bd.id; ancien='i_a'; definition=@{table='t'; nom='i_a'; termes=@(@{colonne='a'},@{colonne='b'})}}
            $r.Json.valide | Should -BeTrue
            $r.Json.sql | Should -BeExactly 'CREATE INDEX "main"."i_a" ON "t" ("a" ASC, "b" ASC);'
            $r=Invoke-Index valider @{id=$bd.id; ancien='i_a'; definition=@{table='t'; nom='i_a'; termes=@(@{expression='a +'})}}
            $r.Json.valide | Should -BeFalse
            $r.Json.erreur | Should -Match 'SQLite'
            if ($r.Json.position -ge 0) {
                # Position ramenée au texte affiché, malgré le nom d'essai.
                $r.Json.sql.Substring($r.Json.position) | Should -BeLike 'ASC*'
            }
        }

        It 'refuse une définition mal formée avec le statut 400' {
            foreach ($corps in @(
                @{id=$bd.id; definition='CREATE INDEX x ON t(a)'},
                @{id=$bd.id; definition=@{table='t'; nom='x'; termes='a'}},
                @{id=$bd.id; definition=@{table='t'; nom='x'; unique='oui'; termes=@(@{colonne='a'})}},
                @{id=$bd.id; definition=@{table='t'; nom='x'; termes=@(@{colonne=1})}}
            )) {
                (Invoke-Index valider $corps).Statut | Should -Be 400
            }
            (Invoke-Index valider @{id='inconnue'; definition=@{}}).Statut | Should -Be 404
        }
    }

    Context 'Modification' {
        BeforeEach {
            $bd=New-Bd @"
CREATE TABLE t(id INTEGER PRIMARY KEY, a TEXT, b INT, code TEXT UNIQUE);
INSERT INTO t(a,b,code) VALUES ('x',1,'c1'),('x',2,'c2'),('y',3,'c3');
CREATE INDEX i_a ON t(a);
"@
            $sqlA=Get-SqlIndex $bd 'i_a'
        }

        It 'relit un index existant pour le concepteur' {
            $r=Invoke-Index charger @{id=$bd.id; table='t'; index='i_a'}
            $r.Statut | Should -Be 200
            $r.Json.index.nom | Should -BeExactly 'i_a'
            $r.Json.index.sql | Should -BeExactly $sqlA
            $r.Json.index.termes[0].colonne | Should -BeExactly 'a'
            $r.Json.index.unique | Should -BeFalse
        }

        It 'remplace par DROP puis CREATE dans une seule transaction' {
            $r=Invoke-Appliquer $bd @{table='t'; nom='i_a'; termes=@(@{colonne='a'},@{colonne='b'; desc=$true})} 'i_a' $sqlA
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.modification | Should -BeTrue
            $r.Json.script | Should -BeExactly ("DROP INDEX `"main`".`"i_a`";`n" + 'CREATE INDEX "main"."i_a" ON "t" ("a" ASC, "b" DESC);')
            Get-Cles $bd 'i_a' | Should -Be @('1/a/0/BINARY','2/b/1/BINARY')
            # Renommage : l'ancien disparaît.
            $sql2=Get-SqlIndex $bd 'i_a'
            $r=Invoke-Appliquer $bd @{table='t'; nom='i_a_b'; termes=@(@{colonne='a'})} 'i_a' $sql2
            $r.Statut | Should -Be 200 -Because $r.Texte
            Get-SqlIndex $bd 'i_a' | Should -BeNullOrEmpty
            Get-SqlIndex $bd 'i_a_b' | Should -Not -BeNullOrEmpty
        }

        It 'laisse l''ancien index intact quand la création échoue' {
            $avant=Get-Schema $bd
            $r=Invoke-Appliquer $bd @{table='t'; nom='i_a'; unique=$true; termes=@(@{colonne='a'})} 'i_a' $sqlA
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'doublons'
            Get-Schema $bd | Should -BeExactly $avant
            Get-SqlIndex $bd 'i_a' | Should -BeExactly $sqlA
        }

        It 'refuse si l''index a changé depuis son ouverture' {
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$bd.id; sql='DROP INDEX i_a; CREATE INDEX i_a ON t(b)'}
            $avant=Get-Schema $bd
            $r=Invoke-Appliquer $bd @{table='t'; nom='i_a'; termes=@(@{colonne='a'})} 'i_a' $sqlA
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'a changé'
            Get-Schema $bd | Should -BeExactly $avant
        }

        It 'refuse les index automatiques' {
            $auto=(Read-Lignes $bd "SELECT name FROM sqlite_master WHERE type='index' AND sql IS NULL")[0][0]
            $auto | Should -BeLike 'sqlite_autoindex_*'
            $avant=Get-Schema $bd
            $r=Invoke-Index charger @{id=$bd.id; table='t'; index=$auto}
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'automatique'
            $r=Invoke-Appliquer $bd @{table='t'; nom='i_code'; termes=@(@{colonne='code'})} $auto ''
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'automatique'
            $r=Invoke-Index supprimer @{id=$bd.id; nom=$auto; sql=''}
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'automatique'
            Get-Schema $bd | Should -BeExactly $avant
        }

        It 'interrompt une création longue sans rien modifier' {
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$bd.id; sql=
                "CREATE TABLE grande(x INTEGER); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<1500000) INSERT INTO grande SELECT i FROM n"}
            $avant=Get-Schema $bd
            $travail=New-Travail
            $corps=@{id=$bd.id; travail=$travail; definition=@{table='grande'; nom='ix_lent'
                termes=@(@{expression="printf('%012d', x) || hex(x * 7919)"})}}
            $resultats=[Collections.Concurrent.ConcurrentQueue[object]]::new()
            $minuteur=[MinuteurIndex]::Lancer([PsSqlite.ConcepteurIndex].GetMethod('Interrompre'),$travail,400,$resultats)
            try {
                $chrono=[Diagnostics.Stopwatch]::StartNew()
                $r=Invoke-Index appliquer $corps
                $chrono.Stop()
            } finally { $minuteur.Dispose() }
            $r.Statut | Should -Be 400 -Because $r.Texte
            $r.Json.code | Should -Be 9
            $r.Json.erreur | Should -Match 'interrompue'
            @($resultats.ToArray()) | Should -Contain $true
            Get-Schema $bd | Should -BeExactly $avant
            (Invoke-Index interrompre @{travail=$travail}).Json.interrompu | Should -BeFalse
            # La session reste disponible.
            (Read-Lignes $bd 'SELECT count(*) FROM grande')[0][0] | Should -Be 1500000
        }
    }

    Context 'Noms à citer' {
        It 'crée, relit et modifie un index dont les noms contiennent guillemets, espaces et accents' {
            $bd=New-Bd @"
CREATE TABLE "ventes ""été"" 2026"("prix unitaire" REAL, "qté""x" INT, "Élément" TEXT, "fin " TEXT);
INSERT INTO "ventes ""été"" 2026" VALUES (1.5, 2, 'a', 'b');
"@
            $table='ventes "été" 2026'
            $charge=Invoke-Index charger @{id=$bd.id; table=$table}
            @($charge.Json.colonnes.nom) | Should -Be @('prix unitaire','qté"x','Élément','fin ')
            $def=@{table=$table; nom='ix "spécial" été'; termes=@(@{colonne='qté"x'; desc=$true},@{colonne='Élément'},@{colonne='fin '}); where='"prix unitaire" > 0'}
            $r=Invoke-Appliquer $bd $def
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly ("CREATE INDEX `"main`".`"ix `"`"spécial`"`" été`" ON `"ventes `"`"été`"`" 2026`" (`"qté`"`"x`" DESC, `"Élément`" ASC, `"fin `" ASC)`nWHERE `"prix unitaire`" > 0;")
            $relu=(Invoke-Index charger @{id=$bd.id; table=$table; index='ix "spécial" été'}).Json.index
            $relu.nom | Should -BeExactly 'ix "spécial" été'
            @($relu.termes.colonne) | Should -Be @('qté"x','Élément','fin ')
            $relu.termes[0].desc | Should -BeTrue
            $relu.where | Should -BeExactly '"prix unitaire" > 0'
            $r=Invoke-Appliquer $bd @{table=$table; nom="ix l'été « 2 »"; termes=@(@{colonne='prix unitaire'})} 'ix "spécial" été' $relu.sql
            $r.Statut | Should -Be 200 -Because $r.Texte
            Get-SqlIndex $bd 'ix "spécial" été' | Should -BeNullOrEmpty
            Get-Cles $bd "ix l'été « 2 »" | Should -Be @('0/prix unitaire/0/BINARY')
        }
    }

    Context 'Lecture seule' {
        It 'permet de concevoir et vérifier, refuse d''appliquer et de supprimer' {
            $bd=New-Bd "CREATE TABLE t(a, b); CREATE INDEX i_a ON t(a); CREATE INDEX i_a2 ON t(a);"
            $chemin=$bd.chemin
            $ro=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin; lectureSeule=$true}
            $ro.lectureSeule | Should -BeTrue
            (Invoke-Index charger @{id=$ro.id; table='t'; index='i_a'}).Json.index.nom | Should -BeExactly 'i_a'
            (Invoke-Index valider @{id=$ro.id; definition=@{table='t'; nom='i_b'; termes=@(@{colonne='b'})}}).Json.valide | Should -BeTrue
            $r=Invoke-Appliquer $ro @{table='t'; nom='i_b'; termes=@(@{colonne='b'})}
            $r.Statut | Should -Be 403
            $r.Json.erreur | Should -Match 'lecture seule'
            $rapport=(Invoke-Index redondances @{id=$ro.id}).Json
            $doublon=@($rapport.constats | Where-Object type -eq 'doublon')[0]
            $doublon.index | Should -BeExactly 'i_a2'
            $r=Invoke-Index supprimer @{id=$ro.id; nom='i_a2'; sql=$doublon.sql}
            $r.Statut | Should -Be 403
            Get-SqlIndex $bd 'i_a2' | Should -Not -BeNullOrEmpty
            Get-SqlIndex $bd 'i_b' | Should -BeNullOrEmpty
        }
    }

    Context 'Rapport des index redondants' {
        BeforeEach {
            $bd=New-Bd @"
CREATE TABLE t(id INTEGER PRIMARY KEY, a, b, c, d TEXT COLLATE NOCASE, UNIQUE(c));
CREATE INDEX t_a ON t(a);
CREATE INDEX t_a_b ON t(a, b);
CREATE INDEX t_a_b_bis ON t(a, b);
CREATE INDEX t_c ON t(c);
CREATE UNIQUE INDEX t_b_u ON t(b);
CREATE INDEX t_b ON t(b);
CREATE INDEX t_b_c ON t(b, c);
CREATE INDEX t_d ON t(d);
CREATE INDEX t_d_nocase ON t(d COLLATE NOCASE);
CREATE INDEX t_a_nocase ON t(a COLLATE NOCASE);
CREATE INDEX t_a_desc ON t(a DESC);
CREATE INDEX t_a_partiel ON t(a) WHERE b > 0;
CREATE INDEX t_pa ON t(b) WHERE a > 0;
CREATE INDEX t_pab ON t(b, a) WHERE a  >  0;
CREATE INDEX t_pa_autre ON t(b) WHERE a > 1;
CREATE INDEX t_id ON t(id);
CREATE TABLE w(k INTEGER PRIMARY KEY, v) WITHOUT ROWID;
CREATE INDEX w_k ON w(k);
CREATE TABLE u(x, y, z);
CREATE INDEX u_xy ON u(x, y);
CREATE INDEX u_yx ON u(y, x);
CREATE INDEX u_expr1 ON u(lower(y));
CREATE INDEX u_expr2 ON u(LOWER( "y" ));
CREATE INDEX u_lowerx ON u(lower(x));
CREATE INDEX u_x_desc ON u(x DESC);
CREATE INDEX u_x_nocase ON u(x COLLATE NOCASE);
CREATE INDEX u_z_partiel ON u(z) WHERE z IS NOT NULL;
CREATE INDEX u_zx ON u(z, x);
INSERT INTO t(a,b,c,d) VALUES (1,1,1,'a'),(2,2,2,'b');
INSERT INTO w VALUES (1,'a');
INSERT INTO u VALUES (1,'A',3);
"@
        }

        It 'signale doublons, préfixes et clé de ligne sans faux positifs' {
            $r=Invoke-Index redondances @{id=$bd.id}
            $r.Statut | Should -Be 200 -Because $r.Texte
            $rapport=$r.Json
            $rapport.tables | Should -Be 3
            $rapport.analyse | Should -BeFalse
            $principaux=@($rapport.constats | Where-Object type -ne 'statistiques' |
                ForEach-Object { '{0}:{1}>{2}' -f $_.type,$_.index,$_.autre } | Sort-Object)
            $principaux | Should -Be @(
                'cle:t_id>'
                'doublon:t_a_b_bis>t_a_b'
                'doublon:t_b>t_b_u'
                'doublon:t_c>sqlite_autoindex_t_1'
                'doublon:t_d_nocase>t_d'
                'doublon:u_expr2>u_expr1'
                'doublon:w_k>sqlite_autoindex_w_1'
                'prefixe:t_a>t_a_b'
                'prefixe:t_pa>t_pab'
            )
            $t_c=$rapport.constats | Where-Object { $_.type -eq 'doublon' -and $_.index -eq 't_c' }
            $t_c.suppression | Should -BeExactly 'DROP INDEX "main"."t_c";'
            $t_c.explication | Should -Match 'UNIQUE de la table'
            ($rapport.constats | Where-Object { $_.index -eq 'w_k' -and $_.type -eq 'doublon' }).explication | Should -Match 'PRIMARY KEY'
            ($rapport.constats | Where-Object { $_.index -eq 't_d_nocase' -and $_.type -eq 'doublon' }).colonnes | Should -BeExactly '(d COLLATE NOCASE)'
            ($rapport.constats | Where-Object { $_.index -eq 't_pa' -and $_.type -eq 'prefixe' }).explication | Should -Match 'WHERE'
            # Sans ANALYZE, aucun index n'a de statistiques ; un index automatique n'a pas de suppression proposée.
            $stats=@($rapport.constats | Where-Object type -eq 'statistiques')
            $stats.Count | Should -Be $rapport.index
            ($stats | Where-Object index -eq 'sqlite_autoindex_t_1').suppression | Should -BeNullOrEmpty
            ($stats | Where-Object index -eq 't_a').conseil | Should -BeExactly 'ANALYZE "main"."t_a";'
            # Rien n'a été exécuté.
            # 28 index selon PRAGMA index_list ; la clé primaire de la table WITHOUT ROWID n'a pas de ligne dans sqlite_master.
            $rapport.index | Should -Be 28
            (Read-Lignes $bd "SELECT count(*) FROM sqlite_master WHERE type='index'")[0][0] | Should -Be 27
        }

        It 'ne signale après ANALYZE que les index créés depuis' {
            $null=Invoke-PsSqliteJson $etat /api/executer @{id=$bd.id; sql='ANALYZE; CREATE INDEX u_y ON u(y)'}
            $rapport=(Invoke-Index redondances @{id=$bd.id}).Json
            $rapport.analyse | Should -BeTrue
            @($rapport.constats | Where-Object type -eq 'statistiques' | ForEach-Object index) | Should -Be @('u_y')
        }

        It 'supprime après confirmation un index proposé, seulement s''il est inchangé' {
            $rapport=(Invoke-Index redondances @{id=$bd.id}).Json
            $x=$rapport.constats | Where-Object { $_.type -eq 'doublon' -and $_.index -eq 't_a_b_bis' }
            $r=Invoke-Index supprimer @{id=$bd.id; nom='t_c'; sql='CREATE INDEX t_c ON t(a)'}
            $r.Statut | Should -Be 400
            $r.Json.erreur | Should -Match 'a changé'
            $r=Invoke-Index supprimer @{id=$bd.id; nom=$x.index; sql=$x.sql}
            $r.Statut | Should -Be 200 -Because $r.Texte
            $r.Json.sql | Should -BeExactly $x.suppression
            Get-SqlIndex $bd 't_a_b_bis' | Should -BeNullOrEmpty
            (Invoke-Index supprimer @{id=$bd.id; nom=$x.index; sql=$x.sql}).Json.erreur | Should -Match "n’existe plus"
            $apres=(Invoke-Index redondances @{id=$bd.id}).Json
            @($apres.constats | Where-Object { $_.type -eq 'doublon' -and $_.index -eq 't_a_b_bis' }).Count | Should -Be 0
        }
    }
}
