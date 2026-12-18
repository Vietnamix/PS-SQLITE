BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    function Get-Explorateur([string]$Route,[hashtable]$Parametres) {
        $r = Invoke-PsSqliteSimulation $etat $Route -Parametres $Parametres
        if ($r.StatusCode -ne 200) { throw "$Route $($r.StatusCode) $($r.Texte)" }
        return ,(ConvertFrom-Json -InputObject $r.Texte)
    }
    function Invoke-ObjetExplorateur($Action,$Type,$Nom,$Argument='',$Accord='') {
        Invoke-PsSqliteJson $etat /api/modules/requete/objet @{
            id=$base.id;type=$Type;nom=$Nom;action=$Action;argument=$Argument;accord=$Accord
        }
    }
}

Describe "Explorateur d'objets complet" {
    BeforeEach {
        $etat = New-PsSqliteEtat 8783 $false $racine $fichiers
        $chemin = Join-Path $TestDrive (([guid]::NewGuid().ToString('N')) + '.sqlite')
        $base = Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $sql = [IO.File]::ReadAllText((Join-Path $racine 'essais\explorateur.sql'))
        $r = Invoke-PsSqliteJson $etat /api/executer @{id=$base.id;sql=$sql;plafond=1}
        @($r.messages | Where-Object erreur) | Should -BeNullOrEmpty
    }
    AfterEach {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'range tables système, tables virtuelles et auxiliaires, index explicites et déclencheurs' {
        $c = Get-Explorateur /api/schema/complements @{id=$base.id}
        $c.systeme.nom | Should -Be @('sqlite_master','sqlite_sequence','sqlite_stat1','sqlite_stat4')
        ($c.systeme | Where-Object nom -eq 'sqlite_sequence').nombre | Should -Be 1
        $modules = $c.virtuelles | ForEach-Object { "$($_.nom):$($_.module)" }
        $modules | Should -Be @('recherche:fts5','zones:rtree')
        ($c.virtuelles | Where-Object nom -eq 'zones').auxiliaires | Should -Be @('zones_node','zones_parent','zones_rowid')
        ($c.virtuelles | Where-Object nom -eq 'recherche').auxiliaires.Count | Should -Be 5
        $c.index.nom | Should -Be @('ix grosses commandes','ix_clients_nom_bas','ix_commandes_client','ux_lignes_article')
        ($c.index | Where-Object nom -eq 'ix grosses commandes').partiel | Should -BeTrue
        ($c.index | Where-Object nom -eq 'ux_lignes_article').unique | Should -BeTrue
        $quand = $c.declencheurs | ForEach-Object { "$($_.nom)|$($_.table)|$($_.moment)|$($_.evenement)" }
        $quand | Should -Be @('trg clients avant suppression|clients|BEFORE|DELETE',
            'trg_commandes_maj|commandes|AFTER|UPDATE','trg_vue_insertion|v_clients_actifs|INSTEAD OF|INSERT')
    }

    It 'détaille colonnes, clés, contraintes, index et déclencheurs d''une table' {
        $d = Get-Explorateur /api/schema/objet @{id=$base.id;nom='clients'}
        $d.type | Should -Be 'table'
        ($d.colonnes | Where-Object nom -eq 'id').autoincrement | Should -BeTrue
        ($d.colonnes | Where-Object nom -eq 'nom').nonNul | Should -BeTrue
        ($d.colonnes | Where-Object nom -eq 'pays').defaut | Should -Be "'FR'"
        $d.cles.primaire | Should -Be @('id')
        $d.contraintes.definition | Should -Contain 'UNIQUE (courriel)'
        ($d.contraintes | Where-Object type -eq 'CHECK').nom | Should -Be 'ck pays'
        ($d.contraintes | Where-Object type -eq 'CHECK').definition | Should -Be 'CHECK (length(pays) = 2)'
        ($d.index | Where-Object nom -eq 'ix_clients_nom_bas').colonnes | Should -Be @('(expression)')
        ($d.index | Where-Object origine -eq 'u').automatique | Should -BeTrue
        $d.declencheurs.nom | Should -Be @('trg clients avant suppression')

        $c = Get-Explorateur /api/schema/objet @{id=$base.id;nom='commandes'}
        ($c.colonnes | Where-Object nom -eq 'ttc').generee | Should -Be 'STORED'
        ($c.colonnes | Where-Object nom -eq 'libellé').generee | Should -Be 'VIRTUAL'
        ($c.colonnes | Where-Object nom -eq 'id').autoincrement | Should -BeFalse
        $fk = $c.cles.etrangeres[0]
        "$($fk.table)|$($fk.de -join ',')|$($fk.vers -join ',')|$($fk.surSuppr)|$($fk.surMaj)" |
            Should -Be 'clients|client_id|id|CASCADE|NO ACTION'
        ($c.index | Where-Object nom -eq 'ix_commandes_client').colonnes | Should -Be @('client_id','montant DESC')
        ($c.index | Where-Object nom -eq 'ix grosses commandes').partiel | Should -BeTrue
        $c.contraintes.definition | Should -Be @('CHECK (montant >= 0)')

        $l = Get-Explorateur /api/schema/objet @{id=$base.id;nom='lignes'}
        $l.cles.primaire | Should -Be @('commande_id','rang')
        ($l.index | Where-Object nom -eq 'ux_lignes_article').colonnes | Should -Be @('commande_id','article COLLATE NOCASE')

        $v = Get-Explorateur /api/schema/objet @{id=$base.id;nom='v_clients_actifs'}
        $v.type | Should -Be 'view'
        $v.colonnes.nom | Should -Be @('id','nom','nb')
        $v.declencheurs[0].moment | Should -Be 'INSTEAD OF'
    }

    It 'refuse proprement un objet absent et lit un nom accentué avec espace' {
        $r = Invoke-PsSqliteSimulation $etat /api/schema/objet -Parametres @{id=$base.id;nom='absente'}
        $r.StatusCode | Should -Be 400
        ($r.Texte | ConvertFrom-Json).erreur | Should -Be 'Objet introuvable. Actualisez le schéma.'
        $null = Invoke-PsSqliteJson $etat /api/executer @{id=$base.id;sql='CREATE TABLE "équipe é"(x CHECK (x <> ''a)b''))';plafond=1}
        $d = Get-Explorateur /api/schema/objet @{id=$base.id;nom='équipe é'}
        $d.contraintes[0].definition | Should -Be "CHECK (x <> 'a)b')"
    }

    It 'génère CREATE et DROP d''un index et d''un déclencheur, puis les supprime après accord' {
        (Invoke-ObjetExplorateur script index ix_commandes_client CREATE).sql |
            Should -Be 'CREATE INDEX ix_commandes_client ON commandes(client_id, montant DESC);'
        (Invoke-ObjetExplorateur script index 'ix grosses commandes' DROP).sql | Should -Be 'DROP INDEX "main"."ix grosses commandes";'
        (Invoke-ObjetExplorateur script trigger trg_commandes_maj DROP).sql | Should -Be 'DROP TRIGGER "main"."trg_commandes_maj";'
        { Invoke-ObjetExplorateur renommer index ix_commandes_client autre } | Should -Throw '*Opération indisponible*'
        { Invoke-ObjetExplorateur script index sqlite_autoindex_clients_1 CREATE } | Should -Throw '*utilisateur attendu*'

        $question = Invoke-ObjetExplorateur supprimer trigger trg_commandes_maj
        $question.confirmer | Should -BeTrue
        $question.dependances.Count | Should -Be 0
        (Invoke-ObjetExplorateur supprimer trigger trg_commandes_maj '' $question.accord).confirmer | Should -BeFalse
        $question = Invoke-ObjetExplorateur supprimer index 'ix grosses commandes'
        (Invoke-ObjetExplorateur supprimer index 'ix grosses commandes' '' $question.accord).confirmer | Should -BeFalse
        $c = Get-Explorateur /api/schema/complements @{id=$base.id}
        $c.declencheurs.nom | Should -Not -Contain 'trg_commandes_maj'
        $c.index.nom | Should -Not -Contain 'ix grosses commandes'
    }

    It 'refuse la suppression d''un index en lecture seule' {
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Sessions.Clear()
        $base = Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$chemin;lectureSeule=$true}
        (Invoke-ObjetExplorateur script index ix_commandes_client CREATE).sql | Should -Match '^CREATE INDEX'
        { Invoke-ObjetExplorateur supprimer index ix_commandes_client } | Should -Throw '*lecture seule*'
    }
}
