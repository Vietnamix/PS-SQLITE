BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    . "$racine\outils\Hote-J0.ps1"
    $csv = Join-Path $racine 'essais\csv'

    function Attendre-BilanCsv($Travail) {
        $limite = [Diagnostics.Stopwatch]::StartNew()
        do {
            $bilan = $Travail.Bilan()
            if ($bilan.etat -in 'termine','echec','annule') { return $bilan }
            Start-Sleep -Milliseconds 15
        } while ($limite.Elapsed.TotalSeconds -lt 30)
        throw "Délai dépassé en attendant la fin de l’import."
    }

    function Lire-ResultatCsv([string]$Sql) {
        $resultat = $session.Executer($Sql,$null,$null,1000) | ConvertFrom-Json
        return ,$resultat.jeux[0].lignes
    }

    function Demarrer-Csv([string]$Fichier, [hashtable]$Options) {
        $session.DemarrerImportCsv($Fichier,$null,$Options,$TestDrive)
    }
}

Describe 'Module J1 | Lecture et import CSV' {
    BeforeEach {
        $base = Join-Path $TestDrive ("csv-" + [guid]::NewGuid().ToString('N') + '.sqlite')
        $session = [PsSqlite.Session]::new($base,$false,$true)
    }

    AfterEach { if ($session) { $session.Dispose() } }

    It 'importe <Fichier> et conserve le texte, le code postal et le type numérique' -TestCases @(
        @{ Fichier='utf8.csv'; Encodage='UTF-8'; Note='déjà' }
        @{ Fichier='utf8-bom.csv'; Encodage='UTF-8'; Note='déjà' }
        @{ Fichier='utf16.csv'; Encodage='UTF-16 LE'; Note='déjà' }
        @{ Fichier='windows-1252.csv'; Encodage='Windows-1252'; Note='déjà à 5 €' }
    ) {
        param($Fichier,$Encodage,$Note)
        $source = Join-Path $csv $Fichier
        $options = @{table='clients'; datesFrancaises=$true}
        $apercu = $session.ApercuCsv($source,$null,$null,$options) | ConvertFrom-Json
        $apercu.encodage | Should -BeExactly $Encodage
        $apercu.separateur | Should -BeExactly ';'
        $apercu.virguleDecimale | Should -BeTrue
        $apercu.noms[1] | Should -BeExactly 'code postal'
        $apercu.types[1] | Should -BeExactly 'TEXT'
        $apercu.types[2] | Should -BeExactly 'REAL'
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source $options)
        $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
        $bilan.inserees | Should -Be 2
        $lignes = Lire-ResultatCsv 'SELECT nom,"code postal",prix,date,note,typeof(prix) FROM clients ORDER BY rowid'
        $lignes[0][0] | Should -BeExactly 'Élodie'
        $lignes[0][1] | Should -BeExactly '01000'
        $lignes[0][2] | Should -Be 12.34
        $lignes[0][3] | Should -BeExactly '2026-12-31'
        $lignes[0][4] | Should -BeNullOrEmpty
        $lignes[0][5] | Should -BeExactly 'real'
        $lignes[1][4] | Should -BeExactly $Note
    }

    It 'traite les guillemets, la virgule dans un champ et les retours LF et CRLF' {
        foreach ($couple in @(@{Table='lf';Fin="`n"},@{Table='crlf';Fin="`r`n"})) {
            $fichier = Join-Path $TestDrive ($couple.Table + '.csv')
            $texte = [IO.File]::ReadAllText((Join-Path $csv 'virgule.csv')).Replace("`n",$couple.Fin)
            [IO.File]::WriteAllText($fichier,$texte)
            $options = @{table=$couple.Table}
            $apercu = $session.ApercuCsv($fichier,$null,$null,$options) | ConvertFrom-Json
            $apercu.separateur | Should -BeExactly ','
            $bilan = Attendre-BilanCsv (Demarrer-Csv $fichier $options)
            $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
            $lignes = Lire-ResultatCsv ('SELECT nom, note FROM ' + $couple.Table + ' ORDER BY rowid')
            $lignes[0][0] | Should -BeExactly 'Durand, Léa'
            $lignes[0][1] | Should -BeExactly 'Il a dit "bonjour"'
            $lignes[1][1] | Should -BeExactly ('Première ligne' + $couple.Fin + 'Seconde ligne')
        }
    }

    It 'détecte la tabulation et propose des noms accentués ou désaccentués' {
        $source = Join-Path $csv 'tabulation.tsv'
        $apercu = $session.ApercuCsv($source,$null,$null,@{}) | ConvertFrom-Json
        $apercu.separateur | Should -BeExactly "`t"
        $apercu.noms[0] | Should -BeExactly 'Étiquette'
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source @{table='thés';retirerAccents=$true})
        $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
        (Lire-ResultatCsv 'SELECT Etiquette, Quantite FROM thés')[0][1] | Should -Be 120
    }

    It 'conserve les en-têtes tels quels et annonce les noms de repli sans écraser un nom réel' {
        $source = Join-Path $TestDrive 'en-tetes.csv'
        $entete = '"  RéF du Client  ";"Nom ""visible""";NOM;nom;nom_2;;colonne_6;É;é;" "'
        [IO.File]::WriteAllText($source, "$entete`n1;2;3;4;5;6;7;8;9;10")
        $options = @{table='cible'}
        $apercu = $session.ApercuCsv($source,$null,$null,$options) | ConvertFrom-Json
        $attendus = '  RéF du Client  ', 'Nom "visible"', 'NOM', 'nom_3', 'nom_2', 'colonne_6_2', 'colonne_6', 'É', 'é', ' '
        ($apercu.noms -join '|') | Should -BeExactly ($attendus -join '|')
        ($apercu.nomsRepli.colonne -join ',') | Should -BeExactly '4,6'
        $apercu.nomsRepli[0].motif | Should -BeExactly 'Nom en double'
        $apercu.nomsRepli[1].motif | Should -BeExactly 'Nom vide'
        $plan = $session.PlanImportCsv($source,$null,$options) | ConvertFrom-Json
        $plan.creation | Should -Match '"  RéF du Client  " INTEGER'
        $plan.creation | Should -Match '"Nom ""visible""" INTEGER'
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -BeExactly 'termine'
        ((Lire-ResultatCsv 'PRAGMA table_info(cible)') | ForEach-Object { $_[1] }) -join '|' |
            Should -BeExactly ($attendus -join '|')
        (Lire-ResultatCsv 'SELECT "  RéF du Client  ", "Nom ""visible""", "É", "é", " " FROM cible')[0] -join ',' |
            Should -BeExactly '1,2,8,9,10'
        $options.mode = 'Ajouter'
        $plan = $session.PlanImportCsv($source,$null,$options) | ConvertFrom-Json
        $plan.correspondance[0] | Should -BeExactly '  RéF du Client  '
        $plan.correspondance[7] | Should -BeExactly 'É'
        $plan.correspondance[8] | Should -BeExactly 'é'
    }

    It 'normalise les noms à la demande en conservant les accents' {
        $source = Join-Path $TestDrive 'normaliser.csv'
        [IO.File]::WriteAllText($source, "  ÉTÉ chaud !  ;Réf.`n1;2")
        $options = @{table='cible';normaliserNoms=$true}
        $apercu = $session.ApercuCsv($source,$null,$null,$options) | ConvertFrom-Json
        ($apercu.noms -join ',') | Should -BeExactly 'ÉTÉ_chaud__,Réf_'
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -BeExactly 'termine'
        (Lire-ResultatCsv 'SELECT "ÉTÉ_chaud__", "Réf_" FROM cible')[0] -join ',' | Should -BeExactly '1,2'
    }

    It 'accepte la virgule décimale par défaut avec <Separateur> et propose le point seul' -TestCases @(
        @{ Separateur=','; Choix='Auto' }
        @{ Separateur="`t"; Choix='Tabulation' }
        @{ Separateur='|'; Choix='Auto' }
        @{ Separateur='^'; Choix='^' }
    ) {
        param($Separateur,$Choix)
        $source = Join-Path $TestDrive 'decimales.csv'
        $entete = @('nom','prix','ancien') -join $Separateur
        $ligne = @('Léa','"12,34"','7.50') -join $Separateur
        [IO.File]::WriteAllText($source, "$entete`n$ligne")
        $options = @{table='cible';separateur=$Choix}
        $apercu = $session.ApercuCsv($source,$null,$null,$options) | ConvertFrom-Json
        $apercu.separateur | Should -BeExactly $Separateur
        $apercu.virguleDecimale | Should -BeTrue
        ($apercu.types -join ',') | Should -BeExactly 'TEXT,REAL,REAL'
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -BeExactly 'termine'
        $ligneInseree = (Lire-ResultatCsv 'SELECT prix, ancien, typeof(prix) FROM cible')[0]
        $ligneInseree[0] | Should -Be 12.34
        $ligneInseree[1] | Should -Be 7.5
        $ligneInseree[2] | Should -BeExactly 'real'

        $options.table = 'point'
        $options.separateurDecimal = 'Point'
        $apercu = $session.ApercuCsv($source,$null,$null,$options) | ConvertFrom-Json
        $apercu.virguleDecimale | Should -BeFalse
        ($apercu.types -join ',') | Should -BeExactly 'TEXT,TEXT,REAL'
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -BeExactly 'termine'
        (Lire-ResultatCsv 'SELECT prix, typeof(prix) FROM point')[0] -join '|' | Should -BeExactly '12,34|text'
    }

    It 'lit UTF-16 grand-boutiste, la barre verticale, les champs vides et les noms modifiés sans en-tête' {
        $source = Join-Path $TestDrive 'noms.csv'
        [IO.File]::WriteAllText($source,"Léa||9`r`nNoé|b|3",[Text.Encoding]::BigEndianUnicode)
        $options = @{table='essai'; sansEntete=$true; chaineVide=$true; noms=@('Prénom','note','clé'); types=@('TEXT','TEXT','INTEGER'); colonneCle=3}
        $apercu = $session.ApercuCsv($source,$null,$null,$options) | ConvertFrom-Json
        $apercu.encodage | Should -BeExactly 'UTF-16 BE'
        $apercu.separateur | Should -BeExactly '|'
        $apercu.lignes.Count | Should -Be 2
        ($apercu.noms -join ',') | Should -BeExactly 'colonne_1,colonne_2,colonne_3'
        ($apercu.nomsRepli.colonne -join ',') | Should -BeExactly '1,2,3'
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source $options)
        $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
        $lignes = Lire-ResultatCsv "SELECT Prénom,note,typeof(note),clé FROM essai WHERE clé=9"
        $lignes[0][1] | Should -BeExactly ''
        $lignes[0][2] | Should -BeExactly 'text'
        (Lire-ResultatCsv 'PRAGMA table_info(essai)')[2][5] | Should -Be 1
    }

    It "propose dix colonnes et plafonne l’aperçu à cent lignes sans inférer les valeurs après" {
        $source = Join-Path $TestDrive 'apercu.csv'
        $null = & "$csv\Creer-Volume.ps1" -Lignes 102 -Sortie $source
        $a = $session.ApercuCsv($source,$null,$null,@{}) | ConvertFrom-Json
        $a.entetes.Count | Should -Be 10
        $a.lignes.Count | Should -Be 100
        $a.lignes[99][0] | Should -BeExactly '100'
    }

    It "affiche le SQL d’une table STRICT avec id et refuse son remplacement sans accord" {
        $source = Join-Path $csv 'tabulation.tsv'
        $options = @{table='essai'; strict=$true; avecId=$true}
        $plan = $session.PlanImportCsv($source,$null,$options) | ConvertFrom-Json
        $plan.creation | Should -Match '"id" INTEGER PRIMARY KEY'
        $plan.creation | Should -Match '\) STRICT;'
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -Be 'termine'
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -Be 'echec'
        (Lire-ResultatCsv 'SELECT count(*) FROM essai')[0][0] | Should -Be 2
        $options.remplacerTable = $true
        (Attendre-BilanCsv (Demarrer-Csv $source $options)).etat | Should -Be 'termine'
        (Lire-ResultatCsv 'SELECT id FROM essai ORDER BY id')[1][0] | Should -Be 2
    }

    It 'rétablit la table et ses données si le remplacement confirmé échoue' {
        $null = $session.Executer('CREATE TABLE cible(ancien TEXT); INSERT INTO cible VALUES (''à préserver'');',$null,$null,100)
        $bilan = Attendre-BilanCsv (Demarrer-Csv (Join-Path $csv 'cas-limites.csv') @{table='cible';remplacerTable=$true;conflit='Arreter'})
        $bilan.etat | Should -Be 'echec'
        $bilan.inserees | Should -Be 0
        (Lire-ResultatCsv 'SELECT ancien FROM cible')[0][0] | Should -BeExactly 'à préserver'
    }

    It 'rejette une clé primaire CSV manquante sans générer son identifiant' {
        $source = Join-Path $TestDrive 'cles.csv'
        [IO.File]::WriteAllText($source,"id;note`n1;une ligne`n;clé manquante")
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source @{table='cible';colonneCle=1})
        $bilan.etat | Should -BeExactly 'termine'
        $bilan.rejetees | Should -Be 1
        $bilan.inserees | Should -Be 1
        $bilan.rejets | Should -BeTrue
        (Lire-ResultatCsv 'SELECT id FROM cible')[0][0] | Should -Be 1
    }

    It 'conserve les doublons en création et en ajout par défaut' {
        $source = Join-Path $TestDrive 'doublons-libres.csv'
        [IO.File]::WriteAllText($source,"id;note`n1;identique`n1;identique")
        $options = @{table='cible'}
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source $options)
        $bilan.inserees | Should -Be 2
        $options.mode = 'Ajouter'
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source $options)
        $bilan.etat | Should -BeExactly 'termine'
        $bilan.inserees | Should -Be 2
        $bilan.rejetees | Should -Be 0
        $bilan.ignorees | Should -Be 0
        (Lire-ResultatCsv 'SELECT count(*) FROM cible WHERE id=1 AND note=''identique''')[0][0] | Should -Be 4
    }

    It 'consigne les cinq contraintes et poursuit avec une clé étrangère <TypeCle>' -TestCases @(
        @{ TypeCle='immédiate'; Clause='' }
        @{ TypeCle='différée'; Clause=' DEFERRABLE INITIALLY DEFERRED' }
    ) {
        param($TypeCle,$Clause)
        $null = $session.Executer(@"
CREATE TABLE parent (id INTEGER PRIMARY KEY);
INSERT INTO parent VALUES (1);
CREATE TABLE cible (id INTEGER PRIMARY KEY ON CONFLICT ROLLBACK, code TEXT UNIQUE ON CONFLICT IGNORE,
  note TEXT NOT NULL, score INTEGER CHECK(score > 0), ref INTEGER REFERENCES parent(id)$Clause);
"@,$null,$null,100)
        $source = Join-Path $TestDrive 'contraintes.csv'
        [IO.File]::WriteAllText($source, @'
id;code;note;score;ref
1;A;avant;1;1
1;B;doublon de clé;1;1
2;A;doublon de code;1;1
2;B;;1;1
2;B;score invalide;0;1
2;B;parent absent;1;99
2;B;après;1;1
'@)
        $travail = Demarrer-Csv $source @{table='cible';mode='Ajouter'}
        $bilan = Attendre-BilanCsv $travail
        $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
        $bilan.inserees | Should -Be 2
        $bilan.ignorees | Should -Be 0
        $bilan.rejetees | Should -Be 5
        $lecture = [IO.StreamReader]::new($travail.OuvrirRejets())
        try { $rejets = $lecture.ReadToEnd() | ConvertFrom-Csv -Delimiter ';' } finally { $lecture.Dispose() }
        ($rejets.ligne -join ',') | Should -BeExactly '3,4,5,6,7'
        $rejets[4].contenu | Should -BeExactly '2;B;parent absent;1;99'
        ($rejets.motif -join '|') | Should -Match 'UNIQUE.*UNIQUE.*NOT NULL.*CHECK.*(FOREIGN KEY|clé étrangère)'
        ((Lire-ResultatCsv 'SELECT note FROM cible ORDER BY id') | ForEach-Object { $_[0] }) -join ',' |
            Should -BeExactly 'avant,après'
    }

    It 'applique la politique <Conflit> et prend les valeurs par défaut des colonnes non mappées' -TestCases @(
        @{Conflit='Arreter'; Etat='echec'; Insertions=0; Ignorees=0; Note='original'; Total=1}
        @{Conflit='Ignorer'; Etat='termine'; Insertions=1; Ignorees=1; Note='original'; Total=2}
        @{Conflit='Remplacer'; Etat='termine'; Insertions=2; Ignorees=0; Note='nouveau'; Total=2}
    ) {
        param($Conflit,$Etat,$Insertions,$Ignorees,$Note,$Total)
        $source = Join-Path $TestDrive 'doublons.csv'
        [IO.File]::WriteAllText($source,"IDENTIFIANT;NOTE;inutile`n2;autre;non`n1;nouveau;non")
        $null = $session.Executer("CREATE TABLE cible(identifiant INTEGER PRIMARY KEY,nôte TEXT,origine TEXT DEFAULT 'défaut', facultatif TEXT); INSERT INTO cible(identifiant,nôte) VALUES (1,'original');",$null,$null,100)
        $options = @{table='cible';mode='Ajouter';conflit=$Conflit}
        $plan = $session.PlanImportCsv($source,$null,$options) | ConvertFrom-Json
        $plan.correspondance[0] | Should -BeExactly 'identifiant'
        $plan.correspondance[1] | Should -BeExactly 'nôte'
        $plan.correspondance[2] | Should -BeNullOrEmpty
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source $options)
        $bilan.etat | Should -BeExactly $Etat -Because $bilan.erreur
        $bilan.inserees | Should -Be $Insertions
        $bilan.ignorees | Should -Be $Ignorees
        $lignes = Lire-ResultatCsv 'SELECT nôte,origine,facultatif FROM cible ORDER BY identifiant'
        $lignes.Count | Should -Be $Total
        $lignes[0][0] | Should -BeExactly $Note
        $lignes[0][1] | Should -BeExactly 'défaut'
        $lignes[0][2] | Should -BeNullOrEmpty
    }

    It 'signale les incompatibilités et exclut une colonne générée' {
        $source = Join-Path $csv 'tabulation.tsv'
        $null = $session.Executer("CREATE TABLE cible(entree INTEGER, libelle TEXT, calcule TEXT GENERATED ALWAYS AS (libelle));",$null,$null,100)
        $options = @{table='cible';mode='Ajouter';correspondance=@('entree','libelle')}
        $plan = $session.PlanImportCsv($source,$null,$options) | ConvertFrom-Json
        $plan.alertes[0] | Should -Match 'Étiquette.*INTEGER'
        ($session.ColonnesDestinationCsv('cible') | ConvertFrom-Json).Count | Should -Be 2
    }

    It 'annule aussi le vidage après un rejet avec la politique Arrêter tout' {
        $null = $session.Executer("CREATE TABLE cible(identifiant INTEGER PRIMARY KEY,note TEXT); INSERT INTO cible VALUES (8,'avant');",$null,$null,100)
        $source = Join-Path $csv 'cas-limites.csv'
        $a = $session.ApercuCsv($source,$null,$null,@{}) | ConvertFrom-Json
        @($a.anomalies | ForEach-Object ligne) -join ',' | Should -BeExactly '4,5,6'
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source @{table='cible';mode='Ajouter';viderAvant=$true;conflit='Arreter'})
        $bilan.etat | Should -Be 'echec'
        $bilan.lues | Should -Be 2
        $bilan.rejetees | Should -Be 1
        (Lire-ResultatCsv 'SELECT identifiant,note FROM cible')[0][1] | Should -BeExactly 'avant'
    }

    It 'écrit les rejets en flux avec les numéros physiques et le contenu brut' {
        $null = $session.Executer('CREATE TABLE cible(identifiant INTEGER PRIMARY KEY,note TEXT);',$null,$null,100)
        $travail = Demarrer-Csv (Join-Path $csv 'cas-limites.csv') @{table='cible';mode='Ajouter';conflit='Ignorer'}
        $bilan = Attendre-BilanCsv $travail
        $bilan.etat | Should -Be 'termine' -Because $bilan.erreur
        $bilan.lues | Should -Be 5
        $bilan.inserees | Should -Be 2
        $bilan.rejetees | Should -Be 3
        $lecture = [IO.StreamReader]::new($travail.OuvrirRejets())
        try { $rejets = $lecture.ReadToEnd() | ConvertFrom-Csv -Delimiter ';' } finally { $lecture.Dispose() }
        ($rejets.ligne -join ',') | Should -BeExactly '4,5,6'
        $rejets[0].motif | Should -Match 'Guillemets'
        $rejets[0].contenu | Should -BeExactly '2;"fermé"x'
        $rejets[1].contenu | Should -BeExactly '3;deux;en trop'
        $rejets[2].contenu | Should -BeExactly '4'
    }

    It "ne prend pas possession d’une transaction déjà ouverte" {
        $null = $session.Executer('CREATE TABLE garde(id INTEGER); BEGIN; INSERT INTO garde VALUES(12);',$null,$null,100)
        $bilan = Attendre-BilanCsv (Demarrer-Csv (Join-Path $csv 'utf8.csv') @{table='cible'})
        $bilan.etat | Should -Be 'echec'
        $bilan.erreur | Should -Match 'transaction ouverte'
        (Lire-ResultatCsv 'SELECT id FROM garde')[0][0] | Should -Be 12
        $null = $session.Executer('ROLLBACK',$null,$null,100)
        (Lire-ResultatCsv 'SELECT count(*) FROM garde')[0][0] | Should -Be 0
    }

    It "annule les effets d'un déclencheur avec RAISE(FAIL) sous <Conflit>" -TestCases @(
        @{Conflit='Ignorer'; Etat='echec'; Ids=''}
        @{Conflit='ToutImporter'; Etat='termine'; Ids='1,3'}
    ) {
        param($Conflit,$Etat,$Ids)
        $sql = @"
CREATE TABLE cible(identifiant INTEGER);
CREATE TABLE journal(identifiant INTEGER);
CREATE TRIGGER controle AFTER INSERT ON cible BEGIN
  INSERT INTO journal VALUES(new.identifiant);
  SELECT RAISE(FAIL, 'refus du déclencheur') WHERE new.identifiant = 2;
END;
"@
        $null = $session.Executer($sql,$null,$null,100)
        $source = Join-Path $TestDrive 'declencheur.csv'
        [IO.File]::WriteAllText($source,"identifiant`n1`n2`n3")
        $bilan = Attendre-BilanCsv (Demarrer-Csv $source @{table='cible';mode='Ajouter';conflit=$Conflit})
        $bilan.etat | Should -BeExactly $Etat -Because $bilan.erreur
        $bilan.rejetees | Should -Be 1
        foreach ($table in 'cible','journal') {
            ((Lire-ResultatCsv "SELECT identifiant FROM $table ORDER BY identifiant") | ForEach-Object { $_[0] }) -join ',' |
                Should -BeExactly $Ids
        }
    }

    It 'exerce les routes authentifiées, le téléversement, le plan, la progression et les rejets' {
        $etat = New-PsSqliteEtat 8780 $false $racine $fichiers
        $etat.RacineTeleversements = $TestDrive
        $etat.Sessions[$session.Id] = $session
        $null = $session.Executer('CREATE TABLE destination(identifiant INTEGER,note TEXT);',$null,$null,100)
        try {
            (Invoke-PsSqliteSimulation $etat /api/modules/import-csv/tables -Anonyme).StatusCode | Should -Be 401
            $envoi = Invoke-PsSqliteSimulation $etat /api/televerser -Type 'application/octet-stream' -Parametres @{id=$session.Id} -Binaire (
                [IO.File]::ReadAllBytes((Join-Path $csv 'cas-limites.csv')))
            $envoi.StatusCode | Should -Be 200
            $charge = $envoi.Texte | ConvertFrom-Json
            $objet = @{id=$session.Id; televersement=$charge.id; nom='Épreuve.csv'; options=@{table='destination';mode='Ajouter'}}
            $apercu = Invoke-PsSqliteJson $etat /api/modules/import-csv/apercu $objet
            $apercu.table | Should -BeExactly 'Épreuve'
            $plan = Invoke-PsSqliteJson $etat /api/modules/import-csv/plan $objet
            $plan.correspondance[1] | Should -BeExactly 'note'
            $lance = Invoke-PsSqliteJson $etat /api/modules/import-csv/demarrer $objet
            $bilan = Attendre-BilanCsv ($session.TrouverImportCsv($lance.travail))
            $bilan.etat | Should -Be 'termine' -Because $bilan.erreur
            $cles = @{id=$session.Id;travail=$lance.travail}
            $progression = Invoke-PsSqliteSimulation $etat /api/modules/import-csv/progression -Parametres $cles
            ($progression.Texte | ConvertFrom-Json).rejetees | Should -Be 3
            $rejets = Invoke-PsSqliteSimulation $etat /api/modules/import-csv/rejets -Parametres $cles
            $rejets.StatusCode | Should -Be 200
            $rejets.Headers['Content-Disposition'] | Should -Match 'attachment'
            $rejets.Texte | Should -Match 'ligne;motif;contenu'
            $reponseAnnulation = Invoke-PsSqliteJson $etat /api/modules/import-csv/annuler $cles
            $reponseAnnulation.annulation | Should -BeFalse
            (Invoke-PsSqliteSimulation $etat /api/modules/import-csv/tables -Parametres @{id='inconnue'}).StatusCode | Should -Be 404
        } finally { $etat.Arret.Dispose() }
    }

    It 'importe et ajoute par le script autonome puis signale un échec' {
        $source = Join-Path $csv 'utf8-bom.csv'
        $commun = @{Base=$base; DossierTemporaire=$TestDrive; ImportCsv=$source; Table='cli'}
        $sortie = & $dist @commun -Mode Creer -Separateur ';' -Encodage 'UTF-8' -DatesFrancaises
        $sortie -join ' ' | Should -Match 'Insérées : 2'
        & $dist @commun -Mode Ajouter -ViderAvant -Conflit Ignorer | Out-Null
        (Lire-ResultatCsv 'SELECT count(*) FROM cli')[0][0] | Should -Be 2
        { & $dist @commun -Mode Creer } | Should -Throw '*remplacement de la table*'
    }

    It "affiche l’aide CLI et applique les nouveaux paramètres et défauts" {
        $aide = & $dist -ImportCsv '?'
        $aide | Should -Match 'SeparateurDecimal'
        $aide | Should -Match 'ToutImporter'
        $source = Join-Path $TestDrive 'cli-decimales.csv'
        [IO.File]::WriteAllText($source, 'Identifiant,Prix TTC' + "`n" + '1,"12,34"' + "`n" + '1,"15,00"' + "`n" + '2,"17,50"')
        $commun = @{Base=$base; DossierTemporaire=$TestDrive; ImportCsv=$source; Separateur=','}
        $rejets = Join-Path $TestDrive 'rejets-cli.csv'
        & $dist @commun -Table cli -ColonneCle 1 -FichierRejets $rejets | Out-Null
        (Lire-ResultatCsv 'SELECT "Prix TTC", typeof("Prix TTC") FROM cli ORDER BY Identifiant')[0][0] | Should -Be 12.34
        (Import-Csv $rejets -Delimiter ';').ligne | Should -BeExactly '3'

        & $dist @commun -Table point -SeparateurDecimal Point -NormaliserNoms -Conflit ToutImporter | Out-Null
        (Lire-ResultatCsv 'SELECT count(*), min(Prix_TTC), typeof(min(Prix_TTC)) FROM point')[0] -join '|' |
            Should -BeExactly '3|12,34|text'
    }

    It 'importe par HTTP réel et libère le port à la fermeture' {
        if (![Net.HttpListener]::IsSupported) {
            Set-ItResult -Skipped -Because 'HttpListener est indisponible sur cet hôte.'
            return
        }
        Add-Type -AssemblyName System.Net.Http
        $port = [int]$env:PSSQLITE_PORT_TEST
        if ($port -notin (8780..8784)) { $port = 8780 }
        $gestion = [Net.Http.HttpClientHandler]::new()
        $gestion.UseProxy = $false
        $http = [Net.Http.HttpClient]::new($gestion)
        $http.BaseAddress = [uri]"http://localhost:$port/"
        $http.Timeout = [TimeSpan]::FromSeconds(15)

        function Envoyer-J1([string]$Route,[hashtable]$Corps) {
            $json = ConvertTo-Json -InputObject $Corps -Depth 6 -Compress
            $contenu = [Net.Http.StringContent]::new($json,[Text.Encoding]::UTF8,'application/json')
            try {
                $reponse = $http.PostAsync($Route,$contenu).GetAwaiter().GetResult()
                try {
                    $texte = $reponse.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                    if (!$reponse.IsSuccessStatusCode) { throw $texte }
                    return ($texte | ConvertFrom-Json)
                } finally { $reponse.Dispose() }
            } finally { $contenu.Dispose() }
        }

        $serveur = $null
        try {
            $serveur = Start-PsSqliteEssai -Port $port -Base '' -Script $dist -DossierTemporaire $TestDrive
            $null = $http.GetStringAsync($serveur.Lien).GetAwaiter().GetResult()
            $s = Envoyer-J1 'api/creer' @{chemin=(Join-Path $TestDrive 'http.sqlite')}
            $objet = @{id=$s.id; chemin=(Join-Path $csv 'utf16.csv'); options=@{table='http_csv'}}
            $apercu = Envoyer-J1 'api/modules/import-csv/apercu' $objet
            $apercu.encodage | Should -BeExactly 'UTF-16 LE'
            $lancement = Envoyer-J1 'api/modules/import-csv/demarrer' $objet
            $limite = [Diagnostics.Stopwatch]::StartNew()
            do {
                $json = $http.GetStringAsync("api/modules/import-csv/progression?id=$($s.id)&travail=$($lancement.travail)").GetAwaiter().GetResult()
                $bilan = $json | ConvertFrom-Json
                if ($bilan.etat -in 'attente','analyse','import') { Start-Sleep -Milliseconds 50 }
            } while ($bilan.etat -in 'attente','analyse','import' -and $limite.Elapsed.TotalSeconds -lt 15)
            $bilan.etat | Should -BeExactly 'termine' -Because $bilan.erreur
            $bilan.inserees | Should -Be 2
        } finally {
            $http.Dispose()
            Stop-PsSqliteEssai $serveur
        }
    }
}
