BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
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
}
