BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function Invoke-ObjetTest($Action,$Type,$Nom,$Argument='',$Accord='') {
        Invoke-PsSqliteJson $etat /api/modules/requete/objet @{
            id=$base.id;type=$Type;nom=$Nom;action=$Action;argument=$Argument;accord=$Accord
        }
    }
    function Ouvrir-Onglet {
        Invoke-PsSqliteJson $etat /api/modules/requete/ouvrir @{id=$base.id;lectureSeule=$false}
    }
    function Executer-Onglet([string]$Sql,[hashtable]$Options=@{},$Onglet=$a) {
        $corps=@{id=$base.id;onglet=$Onglet.id;sql=$Sql} + $Options
        Invoke-PsSqliteJson $etat /api/modules/requete/executer $corps
    }
}

Describe 'Fenêtres SQL du script assemblé' {
    BeforeEach {
        $etat=New-PsSqliteEtat 8781 $false $racine $fichiers
        $chemin=Join-Path $TestDrive (([guid]::NewGuid().ToString('N'))+'.sqlite')
        $base=Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $a=Ouvrir-Onglet
        $null=Executer-Onglet 'CREATE TABLE objets(x TEXT UNIQUE)'
    }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }


    It 'reproduit les définitions et prépare les modèles sur une clé composite WITHOUT ROWID' {
        $null=Executer-Onglet @'
CREATE TABLE "t""é"(a TEXT,b INTEGER,"n""om" TEXT, g AS (b+1), PRIMARY KEY(b,a)) WITHOUT ROWID;
CREATE INDEX ix ON "t""é"("n""om");
CREATE TRIGGER tr AFTER INSERT ON "t""é" BEGIN INSERT INTO objets VALUES(new.a); END;
'@
        $definitions=(Executer-Onglet "SELECT sql FROM sqlite_schema WHERE name IN ('t`"é','ix','tr') ORDER BY rowid").jeux[0].lignes
        $definitions.Count | Should -Be 3
        $attendus=@{
            CREATE=(($definitions | ForEach-Object { $_[0] }) -join ";`n`n")+';'
            SELECT='SELECT "a", "b", "n""om", "g"|FROM "main"."t""é";'
            INSERT='INSERT INTO "main"."t""é" ("a", "b", "n""om")|VALUES (@p1, @p2, @p3);'
            UPDATE='UPDATE "main"."t""é"|SET "n""om" = @p1|WHERE "b" = @cle1 AND "a" = @cle2;'
            DELETE='DELETE FROM "main"."t""é"|WHERE "b" = @cle1 AND "a" = @cle2;'
            DROP='DROP TABLE "main"."t""é";'
        }
        foreach ($script in $attendus.Keys) {
            (Invoke-ObjetTest script table 't"é' $script).sql | Should -BeExactly $attendus[$script].Replace('|',"`n")
        }
        (Invoke-ObjetTest script table objets DELETE).sql | Should -Match 'WHERE "rowid" = @cle1;'
        (Executer-Onglet 'SELECT count(*) FROM "t""é"').jeux[0].lignes[0][0] | Should -Be 0
    }

    It 'lit les 2 105 lignes de la table par lots sans LIMIT ni plafond' {
        $null=Executer-Onglet 'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<2105) INSERT INTO objets SELECT i FROM n'
        $sql=(Invoke-ObjetTest script table objets SELECT).sql
        $sql | Should -Not -Match 'LIMIT'
        $corps=@{id=$base.id;onglet=$a.id;sql=$sql;flux=$true}
        $r=Invoke-PsSqliteSimulation $etat /api/modules/requete/executer ($corps|ConvertTo-Json)
        $lots=@($r.Texte.Trim().Split([char]10) | ForEach-Object { ConvertFrom-Json $_ })
        $lots.Count | Should -BeGreaterThan 4
        $lots[-1].jeux[0].nombre | Should -Be 2105
        $lots[-1].jeux[0].plafondAtteint | Should -BeFalse
        $lots[-2].lignes[-1][0] | Should -Be '2105'
    }

    It 'teste la sélection, remplace la vue confirmée et restaure la définition et son déclencheur sur erreur' {
        $null=Executer-Onglet 'CREATE VIEW v(x) AS SELECT 1; CREATE VIEW autre AS SELECT * FROM [V]; CREATE TRIGGER suivi INSTEAD OF INSERT ON v BEGIN INSERT INTO objets VALUES(new.x); END;'
        (Invoke-ObjetTest definition view v).sql | Should -BeExactly 'CREATE VIEW "v"(x) AS SELECT 1'
        (Invoke-ObjetTest script view v CREATE).sql | Should -BeExactly 'CREATE VIEW v(x) AS SELECT 1;'
        (Invoke-ObjetTest script view v DROP).sql | Should -BeExactly 'DROP VIEW "main"."v";'
        { Invoke-ObjetTest script view v UPDATE } | Should -Throw '*400*'
        foreach ($sql in 'DELETE FROM objets','CREATE TABLE v(x)','CREATE VIEW autre AS SELECT 2','CREATE VIEW v AS SELECT 2; DROP TABLE objets','CREATE TEMP VIEW v AS SELECT 2') {
            { Invoke-ObjetTest modifier view v $sql } | Should -Throw '*400*'
        }
        $sql='/* AS */ CREATE VIEW "v"(x) AS WITH n(i) AS (SELECT 2) SELECT i FROM n; -- fin'
        $essai=Invoke-ObjetTest tester view v $sql
        $essai.sql | Should -BeExactly 'WITH n(i) AS (SELECT 2) SELECT i FROM n;'
        $essai.debut | Should -Be $sql.IndexOf('WITH')
        $r=Invoke-ObjetTest modifier view v $sql
        $r.confirmer | Should -BeTrue
        $r.dependances | Should -Contain 'Vue autre'
        $r.dependances | Should -Contain 'Déclencheur suivi'
        (Executer-Onglet 'SELECT * FROM autre').jeux[0].lignes[0][0] | Should -Be 1
        (Invoke-ObjetTest modifier view v $sql $r.accord).confirmer | Should -BeFalse
        $invalide='CREATE VIEW v AS SELECT * FROM absente'
        $r=Invoke-ObjetTest modifier view v $invalide
        { Invoke-ObjetTest modifier view v $invalide $r.accord } | Should -Throw '*400*'
        $bilan=Executer-Onglet 'INSERT INTO v VALUES(12); SELECT * FROM autre; SELECT * FROM objets;'
        $bilan.jeux[0].lignes[0][0] | Should -Be 2
        $bilan.jeux[1].lignes[0][0] | Should -Be '12'
        $r=Invoke-ObjetTest renommer view v suite
        $r.dependances | Should -Contain 'Vue autre'
        (Invoke-ObjetTest renommer view v suite $r.accord).confirmer | Should -BeFalse
        $r=Invoke-ObjetTest supprimer view suite
        $r.dependances | Should -Contain 'Déclencheur suivi'
        (Invoke-ObjetTest supprimer view suite '' $r.accord).confirmer | Should -BeFalse
        { Invoke-ObjetTest definition view suite } | Should -Throw '*400*'
    }

    It 'contrôle les dépendances, le nombre de lignes, la confirmation et la transaction lors du DROP' {
        $null=Executer-Onglet @'
INSERT INTO objets VALUES('a');
CREATE VIEW liste AS SELECT x FROM objets;
CREATE TRIGGER trace AFTER DELETE ON objets BEGIN SELECT 1; END;
CREATE TABLE enfant(y REFERENCES objets(x) DEFERRABLE INITIALLY DEFERRED);
INSERT INTO enfant VALUES('a');
'@
        $r=Invoke-ObjetTest renommer table objets 'd"ici'
        $r.confirmer | Should -BeTrue
        $r.dependances | Should -Contain 'Vue liste'
        $r.dependances | Should -Contain 'Déclencheur trace'
        (Invoke-ObjetTest renommer table objets 'd"ici' $r.accord).confirmer | Should -BeFalse
        $r=Invoke-ObjetTest supprimer table 'd"ici'
        $r.confirmer | Should -BeTrue
        $r.lignes | Should -Be 1
        $r.dependances | Should -Contain 'Vue liste'
        $r.dependances | Should -Contain 'Déclencheur trace'
        $r.dependances | Should -Contain 'Clé étrangère de enfant (y, ON DELETE NO ACTION)'
        $null=Executer-Onglet 'INSERT INTO "d""ici" VALUES(2)'
        $r=Invoke-ObjetTest supprimer table 'd"ici' '' $r.accord
        $r.confirmer | Should -BeTrue
        $r.lignes | Should -Be 2
        { Invoke-ObjetTest supprimer table 'd"ici' '' $r.accord } | Should -Throw '*400*'
        (Executer-Onglet 'SELECT * FROM liste').jeux[0].nombre | Should -Be 2
        $null=Executer-Onglet 'DELETE FROM enfant'
        $r=Invoke-ObjetTest supprimer table 'd"ici'
        (Invoke-ObjetTest supprimer table 'd"ici' '' $r.accord).confirmer | Should -BeFalse
        (Executer-Onglet 'SELECT * FROM "d""ici"').messages[0].erreur | Should -Match 'no such table'
    }

    It 'autorise la lecture du SQL et refuse les changements de schéma en lecture seule' {
        $null=Executer-Onglet 'CREATE VIEW v AS SELECT 1'
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin;lectureSeule=$true}
        (Invoke-ObjetTest definition view v).sql | Should -BeExactly 'CREATE VIEW "v" AS SELECT 1'
        (Invoke-ObjetTest tester view v 'CREATE VIEW v AS SELECT 2').sql | Should -Be 'SELECT 2'
        foreach ($action in 'renommer','supprimer','modifier') {
            { Invoke-ObjetTest $action view v 'CREATE VIEW v AS SELECT 2' } | Should -Throw '*403*'
            { Invoke-ObjetTest $action table objets autre } | Should -Throw '*403*'
            { $etat.Sessions[$base.id].ObjetRequete($action,'view','v','','') } | Should -Throw '*lecture seule*'
        }
    }

    It 'exécute uniquement la sélection avec ses propres jeux et leur plafond' {
        $sql="INSERT INTO objets VALUES('été'); SELECT 1 UNION ALL SELECT 2; SELECT 3; SELECT 4;"
        $r=Executer-Onglet $sql @{debut=$sql.IndexOf('SELECT');fin=$sql.IndexOf('SELECT 4');plafond=1}
        $r.jeux.Count | Should -Be 2
        $r.jeux[0].plafondAtteint | Should -BeTrue
        $r.jeux[0].nombre | Should -Be 1
        $r.jeux[1].lignes[0][0] | Should -Be 3
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 0
    }

    It 'reconnaît les chaînes, les noms cités, les commentaires et la dernière instruction sans séparateur' {
        $sql=@'
INSERT INTO objets VALUES('ne pas lancer');
-- ; début
SELECT 'l''été;ici' AS "é"";té", 2 AS [a;b], 3 AS `a;b` /* ; */; -- ;
SELECT 4
'@
        foreach ($mot in 'ici','é""','[a;b]','`a;b`','/* ;') {
            $r=Executer-Onglet $sql @{debut=$sql.IndexOf($mot);courante=$true}
            $r.messages.Count | Should -Be 1
            $r.jeux[0].colonnes[0] | Should -BeExactly 'é";té'
            $r.jeux[0].lignes[0][0] | Should -BeExactly "l'été;ici"
        }
        (Executer-Onglet $sql @{debut=$sql.Length;courante=$true}).jeux[0].lignes[0][0] | Should -Be 4
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 0
    }

    It 'ignore le préfixe invalide et conserve BEGIN, CASE et END du déclencheur entier' {
        $sql=@'
SELECT * FROM absente;
CREATE TRIGGER ajouter AFTER INSERT ON objets BEGIN
  UPDATE objets SET x=CASE WHEN x='a' THEN 'b;c' ELSE x END;
  INSERT INTO objets VALUES('trace');
END;
DROP TABLE objets;
'@
        $r=Executer-Onglet $sql @{debut=$sql.IndexOf('trace');courante=$true}
        $r.messages.Count | Should -Be 1
        $r.messages[0].texte | Should -Match '^CREATE TRIGGER'
        $r=Executer-Onglet "INSERT INTO objets VALUES('a'); SELECT x FROM objets ORDER BY x;"
        $r.jeux[0].nombre | Should -Be 2
        $r.jeux[0].lignes[0][0] | Should -BeExactly 'b;c'
        $r.messages[0].modifications | Should -Be 1
    }

    It 'conserve les bilans et les résultats antérieurs à une contrainte UNIQUE' {
        $r=Executer-Onglet "INSERT INTO objets VALUES('à'),('b'); SELECT x FROM objets; INSERT INTO objets VALUES('à'); DELETE FROM objets;"
        $r.messages.Count | Should -Be 3
        $r.messages[0].modifications | Should -Be 2
        $r.messages[1].modifications | Should -Be 0
        $r.messages[2].texte | Should -BeExactly "INSERT INTO objets VALUES('à');"
        $r.messages[2].code | Should -Be 19
        $r.messages[2].codeEtendu | Should -Be 2067
        $r.messages[2].erreur | Should -Match 'UNIQUE'
        $r.jeux[0].nombre | Should -Be 2
        foreach ($m in $r.messages) {
            $m.texte | Should -Not -BeNullOrEmpty
            $m.dureeMs | Should -BeGreaterOrEqual 0
            $m.fin | Should -Not -BeNullOrEmpty
        }
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 2
    }

    It "place le diagnostic dans le texte entier en unités UTF-16 même après une sélection" {
        $sql="ignoré 🐈 SELECT 'été 🐈'; SELECT 'è', FROM objets; fin"
        $r=Executer-Onglet $sql @{debut=$sql.IndexOf('SELECT');fin=$sql.IndexOf(' fin')}
        $r.messages[1].position | Should -Be $sql.IndexOf('FROM')
        $r.messages[1].debut | Should -Be $sql.LastIndexOf('SELECT')
        $r=Executer-Onglet $sql @{debut=$sql.IndexOf('FROM');courante=$true}
        $r.messages[0].position | Should -Be $sql.IndexOf('FROM')
    }

    It 'isole deux sessions, maintient la transaction, annule puis valide' {
        $b=Ouvrir-Onglet
        $b.id | Should -Not -Be $a.id
        (Invoke-PsSqliteJson $etat /api/sessions).Count | Should -Be 1
        $r=Executer-Onglet 'BEGIN'
        $r.transaction | Should -BeTrue
        $r.acces | Should -Be 0
        (Executer-Onglet 'SELECT * FROM objets').acces | Should -Be 1
        (Executer-Onglet "INSERT INTO objets VALUES('a')").acces | Should -Be 2
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 1
        $r=Executer-Onglet 'SELECT * FROM objets' @{} $b
        $r.transaction | Should -BeFalse
        $r.jeux[0].nombre | Should -Be 0
        (Executer-Onglet 'ROLLBACK').transaction | Should -BeFalse
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 0
        $null=Executer-Onglet "BEGIN; INSERT INTO objets VALUES('b')"
        (Executer-Onglet 'COMMIT').transaction | Should -BeFalse
        (Executer-Onglet 'SELECT * FROM objets' @{} $b).jeux[0].nombre | Should -Be 1
    }

    It 'actualise la transaction après une erreur avec et sans retour arrière automatique' {
        $r=Executer-Onglet "BEGIN; INSERT INTO objets VALUES(1); INSERT INTO objets VALUES(1)"
        $r.transaction | Should -BeTrue
        (Invoke-PsSqliteJson $etat /api/modules/requete/etat @{id=$base.id;onglet=$a.id}).transaction | Should -BeTrue
        $r=Executer-Onglet 'INSERT OR ROLLBACK INTO objets VALUES(1)'
        $r.messages[0].codeEtendu | Should -Be 2067
        $r.transaction | Should -BeFalse
    }

    It 'conserve une transaction après un échec de validation et permet son annulation' {
        $null=Executer-Onglet 'CREATE TABLE ref(id INTEGER PRIMARY KEY); CREATE TABLE enfant(x REFERENCES ref DEFERRABLE INITIALLY DEFERRED)'
        $null=Executer-Onglet 'BEGIN; INSERT INTO enfant VALUES(1)'
        $r=Executer-Onglet 'COMMIT'
        $r.messages[0].codeEtendu | Should -Be 787
        $r.transaction | Should -BeTrue
        (Executer-Onglet 'ROLLBACK').transaction | Should -BeFalse
    }

    It 'lit les mille premières lignes dans la session de la fenêtre SQL' {
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$baseEssai;lectureSeule=$true}
        $a=Ouvrir-Onglet
        $r=Executer-Onglet 'SELECT "id", "commentaire" FROM "main"."commandes" LIMIT 1000;'
        $r.jeux[0].nombre | Should -Be 1000
        $r.jeux[0].plafondAtteint | Should -BeTrue
    }

    It 'interrompt le travail demandé et réutilise la connexion' {
        $onglet=$etat.Sessions[$base.id].TrouverRequete($a.id)
        $travail=$onglet.LancerRequete($longue,0,0,$false,1000)
        Start-Sleep -Milliseconds 80
        $r=Invoke-PsSqliteJson $etat /api/modules/requete/interrompre @{id=$base.id;onglet=$a.id}
        $r.interrompu | Should -BeTrue
        ($travail.GetAwaiter().GetResult() | ConvertFrom-Json).messages[0].code | Should -Be 9
        (Executer-Onglet 'SELECT 42').jeux[0].lignes[0][0] | Should -Be 42
    }

    It 'refuse les écritures sur une base ouverte en lecture seule même si le client demande le contraire' {
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin;lectureSeule=$true}
        $a=Ouvrir-Onglet
        $a.lectureSeule | Should -BeTrue
        (Executer-Onglet 'INSERT INTO objets VALUES(2)').messages[0].code | Should -Be 8
        (Executer-Onglet 'PRAGMA query_only=OFF').messages[0].code | Should -Be 23
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 0
    }

    It 'ferme les connexions avec leur base et refuse une sélection ou un plafond invalide' {
        { Executer-Onglet 'SELECT 1' @{plafond=0} } | Should -Throw '*400*'
        { Executer-Onglet 'SELECT 1' @{fin=99} } | Should -Throw '*400*'
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/fermer @{id=$base.id;onglet=$a.id}
        { Executer-Onglet 'SELECT 1' } | Should -Throw '*404*'
        $a=Ouvrir-Onglet
        $null=Executer-Onglet 'BEGIN; INSERT INTO objets VALUES(2)'
        $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$base.id}
        $base=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin}
        $a=Ouvrir-Onglet
        (Executer-Onglet 'SELECT * FROM objets').jeux[0].nombre | Should -Be 0
    }

    It 'diffuse sans plafond, clôt chaque jeu et libère la lecture avant une écriture concurrente' {
        $sql='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<3107) SELECT i FROM n, (SELECT count(*) FROM objets); SELECT * FROM objets;'
        $corps=@{id=$base.id;onglet=$a.id;sql=$sql;flux=$true}
        $r=Invoke-PsSqliteSimulation $etat /api/modules/requete/executer ($corps|ConvertTo-Json)
        $r.ContentType | Should -Match 'ndjson'
        $lots=@($r.Texte.Trim().Split([char]10) | ForEach-Object { ConvertFrom-Json $_ })
        $lots.Count | Should -BeGreaterThan 6
        $lots[0].lignes.Count | Should -BeLessOrEqual 512
        $lots[-2].lignes[-1][0] | Should -Be 3107
        $lots[-1].jeux.Count | Should -Be 2
        $lots[-1].jeux[0].nombre | Should -Be 3107
        $lots[-1].jeux[0].plafondAtteint | Should -BeFalse
        $lots[-1].jeux[1].nombre | Should -Be 0
        $lots[-1].acces | Should -Be 0
        $b=Ouvrir-Onglet
        (Executer-Onglet 'INSERT INTO objets VALUES(1)' @{} $b).messages[0].modifications | Should -Be 1
        $corps.plafond=51
        $r=Invoke-PsSqliteSimulation $etat /api/modules/requete/executer ($corps|ConvertTo-Json)
        ($r.Texte.Trim().Split([char]10)[-1]|ConvertFrom-Json).jeux[0].plafondAtteint | Should -BeTrue
    }

    It 'arrête une diffusion en cours, libère le verrou et réutilise la connexion' {
        $b=Ouvrir-Onglet
        $sql='WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n) SELECT i FROM n, (SELECT count(*) FROM objets)'
        $ctx=New-PsSqliteSimulation $etat /api/modules/requete/executer (@{id=$base.id;onglet=$a.id;flux=$true;sql=$sql}|ConvertTo-Json)
        $ps=[PowerShell]::Create()
        try {
            $null=$ps.AddScript($requete).AddArgument($ctx).AddArgument($etat)
            $travail=$ps.BeginInvoke()
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            while (!$ctx.Response.OutputStream.Length -and !$travail.IsCompleted -and $chrono.Elapsed.TotalSeconds -lt 6) { Start-Sleep -Milliseconds 10 }
            $ctx.Response.OutputStream.Length | Should -BeGreaterThan 0
            (Invoke-PsSqliteJson $etat /api/modules/requete/interrompre @{id=$base.id;onglet=$a.id}).interrompu | Should -BeTrue
            $travail.AsyncWaitHandle.WaitOne(5000) | Should -BeTrue
            $null=$ps.EndInvoke($travail)
            $fin=[Text.Encoding]::UTF8.GetString($ctx.Response.OutputStream.ToArray()).Trim().Split([char]10)[-1]|ConvertFrom-Json
            $fin.messages[0].code | Should -Be 9
            $fin.acces | Should -Be 0
            (Executer-Onglet 'INSERT INTO objets VALUES(2)' @{} $b).messages[0].modifications | Should -Be 1
            (Executer-Onglet 'SELECT 42').jeux[0].nombre | Should -Be 1
        } finally {
            $null=$etat.Sessions[$base.id].TrouverRequete($a.id).Interrompre()
            $ps.Dispose()
        }
    }

    It 'ouvre les encodages SQL, demande confirmation et limite les extensions' {
        $f=Join-Path $TestDrive 'requête.sql'
        $idFichier=@{id=$base.id;onglet=$a.id;chemin=$f}
        $texte="SELECT 'été €'"
        foreach ($enc in [Text.UTF8Encoding]::new($false),[Text.Encoding]::UTF8,[Text.Encoding]::Unicode,
            [Text.Encoding]::BigEndianUnicode,[Text.UnicodeEncoding]::new($false,$false),[Text.Encoding]::GetEncoding(1252)) {
            [IO.File]::WriteAllText($f,$texte,$enc)
            (Invoke-PsSqliteJson $etat /api/modules/requete/lire-fichier $idFichier).texte | Should -BeExactly $texte
        }
        $liste=Invoke-PsSqliteSimulation $etat /api/dossier -Parametres @{chemin=$TestDrive;type='sql'}
        ($liste.Texte | ConvertFrom-Json).entrees.nom | Should -Contain 'requête.sql'
        $idFichier.texte="SELECT 'où'"
        (Invoke-PsSqliteJson $etat /api/modules/requete/enregistrer $idFichier).confirmer | Should -BeTrue
        (Invoke-PsSqliteJson $etat /api/modules/requete/lire-fichier $idFichier).texte | Should -BeExactly $texte
        $idFichier.remplacer='true'
        { Invoke-PsSqliteJson $etat /api/modules/requete/enregistrer $idFichier } | Should -Throw '*400*'
        $idFichier.remplacer=$true
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/enregistrer $idFichier
        [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($f)) | Should -BeExactly $idFichier.texte
        $idFichier.chemin="$f.txt"
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/enregistrer $idFichier
        [IO.File]::ReadAllText("$f.txt") | Should -BeExactly $idFichier.texte
        foreach ($p in "$f.ps1","$f.db",($f+':x.sql')) {
            $idFichier.chemin=$p
            { Invoke-PsSqliteJson $etat /api/modules/requete/enregistrer $idFichier } | Should -Throw '*400*'
        }
    }

    It "limite les vues à une sélection et préserve la vue en cas d’échec" {
        $v=@{id=$base.id;nom='v';sql='/* début */ WITH x AS (SELECT 1) SELECT * FROM x; -- fin'}
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/vue $v
        foreach ($sql in 'DELETE FROM objets','WITH x AS (SELECT 1) DELETE FROM objets RETURNING x','SELECT 1; DROP TABLE objets','PRAGMA user_version','VALUES(1)') {
            $v.sql=$sql
            { Invoke-PsSqliteJson $etat /api/modules/requete/vue $v } | Should -Throw '*400*'
        }
        $v.sql='SELECT * FROM v'
        $v.version=(Invoke-PsSqliteJson $etat /api/modules/requete/vue $v).version
        { Invoke-PsSqliteJson $etat /api/modules/requete/vue $v } | Should -Throw '*400*'
        (Executer-Onglet 'SELECT * FROM v').jeux[0].lignes[0][0] | Should -Be 1
        $v.id=(Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin;lectureSeule=$true}).id
        { Invoke-PsSqliteJson $etat /api/modules/requete/vue $v } | Should -Throw '*403*'
    }

    It 'signale les citations avant remplacement et renommage et rétablit le déclencheur' {
        $v=@{id=$base.id;nom='v';sql='SELECT 1 AS x'}
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/vue $v
        $null=Executer-Onglet 'CREATE VIEW autre AS SELECT * FROM [V]; CREATE TRIGGER suivi INSTEAD OF INSERT ON v BEGIN INSERT INTO objets VALUES(new.x); END;'
        (Executer-Onglet 'ALTER TABLE v RENAME TO suite').messages[0].erreur | Should -Match 'view'
        $v.sql='SELECT 2 AS x'
        $r=Invoke-PsSqliteJson $etat /api/modules/requete/vue $v
        $r.dependances | Should -Contain 'Vue autre'
        $r.dependances | Should -Contain 'Déclencheur suivi'
        (Executer-Onglet 'SELECT x FROM autre').jeux[0].lignes[0][0] | Should -Be 1
        $v.version=$r.version
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/vue $v
        (Executer-Onglet 'SELECT x FROM autre').jeux[0].lignes[0][0] | Should -Be 2
        $v=@{id=$base.id;ancien='v';nom='v"ue'}
        $r=Invoke-PsSqliteJson $etat /api/modules/requete/vue $v
        $r.confirmer | Should -BeTrue
        $r.dependances | Should -Contain 'Vue autre'
        $v.version=$r.version
        $null=Invoke-PsSqliteJson $etat /api/modules/requete/vue $v
        $r=Executer-Onglet 'INSERT INTO "v""ue" VALUES(32); SELECT * FROM objets; SELECT * FROM "v""ue"'
        $r.jeux[0].lignes[0][0] | Should -Be '32'
        $r.jeux[1].lignes[0][0] | Should -Be 2
    }
}
