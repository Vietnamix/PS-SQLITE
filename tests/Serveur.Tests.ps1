BeforeAll { . "$PSScriptRoot\Contexte.ps1" }

Describe 'Gestionnaire du fichier assemblé, transport en mémoire' {
    BeforeEach { $etat=New-PsSqliteEtat 8788 $false $racine $fichiers }
    AfterEach { foreach ($session in $etat.Sessions.Values) { $session.Dispose() } }

    It 'embarque le code, les ressources et les deux licences en UTF-8' {
        ([IO.File]::ReadAllBytes($dist)[0..2] -join ',') | Should -Be '239,187,191'
        $requete.Trim() | Should -BeExactly ([IO.File]::ReadAllText("$racine\src\serveur\Requete.ps1").Trim())
        $cs=foreach ($d in "$racine\src\interop","$racine\src\interop\modules") {
            Get-ChildItem -LiteralPath $d -Filter '*.cs' | Sort-Object Name | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
        }
        ($source.Trim() -replace '\r\n', "`n") | Should -BeExactly ((($cs -join [Environment]::NewLine).Trim()) -replace '\r\n', "`n")
        foreach ($f in Get-ChildItem "$racine\src\front" -Recurse -File) {
            $route=$f.FullName.Substring("$racine\src\front".Length).Replace('\','/')
            if ($route -eq '/index.html') { $route='/' }
            $r=Invoke-PsSqliteSimulation $etat $route
            $r.StatusCode | Should -Be 200
            if ($route -eq '/') {
                $r.Texte | Should -Match '(?s)registre\.js.*modules/a-propos\.js.*application\.js'
            } else { $r.Texte | Should -BeExactly ([IO.File]::ReadAllText($f.FullName)) }
        }
        foreach ($nom in 'preact','htm') {
            $fichiers['/'].Texte | Should -Match "vendor/$nom.umd.js"
            $fichiers["/vendor/LICENSE-$nom.txt"].Texte.Length | Should -BeGreaterThan 1000
        }
    }

    It 'refuse les accès anonymes et échange un secret de 32 octets une seule fois' {
        $jeton=$etat.Jeton
        $jeton | Should -Match '^[0-9A-F]{64}$'
        $etat.Cookie | Should -Not -Be $jeton
        foreach ($route in '/','/application.js','/api/sessions','/api/capacites','/api/dossier') {
            (Invoke-PsSqliteSimulation $etat $route -Anonyme).StatusCode | Should -Be 401
        }
        (Invoke-PsSqliteSimulation $etat / -Anonyme -Parametres @{jeton='invalide'}).StatusCode | Should -Be 401
        $r=Invoke-PsSqliteSimulation $etat / -Anonyme -Parametres @{jeton=$jeton}
        $r.StatusCode | Should -Be 303
        $r.RedirectLocation | Should -BeExactly '/'
        $r.Headers['Set-Cookie'] | Should -BeExactly "PSQL8788=$($etat.Cookie); Path=/; HttpOnly; SameSite=Strict"
        (Invoke-PsSqliteSimulation $etat / -Anonyme -Parametres @{jeton=$jeton}).StatusCode | Should -Be 401
        (Invoke-PsSqliteSimulation $etat /).StatusCode | Should -Be 200
    }

    It 'filtre Host et Origin avant de consommer le jeton' {
        $jeton=$etat.Jeton
        (Invoke-PsSqliteSimulation $etat / -Autorite 'ailleurs.invalid:8788' -Parametres @{jeton=$jeton}).StatusCode | Should -Be 403
        $etat.Jeton | Should -BeExactly $jeton
        (Invoke-PsSqliteSimulation $etat /api/sessions -Autorite 'localhost:8787').StatusCode | Should -Be 403
        (Invoke-PsSqliteSimulation $etat /api/sessions -Origine 'https://ailleurs.invalid').StatusCode | Should -Be 403
        (Invoke-PsSqliteSimulation $etat /api/sessions -Origine 'null').StatusCode | Should -Be 403
        (Invoke-PsSqliteSimulation $etat /api/sessions -Origine 'http://localhost:8788').StatusCode | Should -Be 200
        (Invoke-PsSqliteSimulation $etat /api/sessions -Autorite '127.0.0.1:8788').StatusCode | Should -Be 200
    }

    It 'rejette les corps non bornés ou invalides et répond encore après une erreur' {
        (Invoke-PsSqliteSimulation $etat /api/ouvrir '{}' -Taille 1048577).StatusCode | Should -Be 413
        (Invoke-PsSqliteSimulation $etat /api/ouvrir '{}' -Taille -2).StatusCode | Should -Be 413
        (Invoke-PsSqliteSimulation $etat /api/ouvrir '{}' -Type 'text/plain').StatusCode | Should -Be 415
        (Invoke-PsSqliteSimulation $etat /api/ouvrir '{').StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat /api/ouvrir '[]').StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat /api/ouvrir '{"chemin":"//serveur/base.db"}').StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat /api/inconnue).StatusCode | Should -Be 404
        (Invoke-PsSqliteJson $etat /api/capacites).powershell | Should -Be $PSVersionTable.PSVersion.ToString()
    }

    It 'parcourt seulement les dossiers et les fichiers de base' {
        $d=Join-Path $TestDrive 'été'
        $null=[IO.Directory]::CreateDirectory("$d\enfant")
        [IO.File]::WriteAllText("$d\notes.txt",'test')
        [IO.File]::WriteAllText("$d\fichier.sqlite",'')
        $r=Invoke-PsSqliteSimulation $etat /api/dossier -Parametres @{chemin=$d}
        $r.StatusCode | Should -Be 200
        $liste=$r.Texte | ConvertFrom-Json
        $liste.entrees.nom | Should -Contain 'enfant'
        $liste.entrees.nom | Should -Contain 'fichier.sqlite'
        $liste.entrees.nom | Should -Not -Contain 'notes.txt'
        $liste.parent | Should -Be $TestDrive
    }

    It 'applique les filtres de parcours déclarés pour les bases et les fichiers CSV' {
        $d=Join-Path $TestDrive 'filtres'
        $null=[IO.Directory]::CreateDirectory("$d\enfant")
        $bases=@('a.db','b.db3','c.sqlite','d.sqlite3')
        $csv=@('a.csv','b.TSV','c.txt')
        foreach ($nom in ($bases + $csv + 'd.log')) {
            [IO.File]::WriteAllText((Join-Path $d $nom),'')
        }
        foreach ($type in 'bases','csv') {
            $r=Invoke-PsSqliteSimulation $etat /api/dossier -Parametres @{chemin=$d;type=$type}
            $r.StatusCode | Should -Be 200
            $liste=$r.Texte | ConvertFrom-Json
            $attendus=if ($type -eq 'bases') { $bases } else { $csv }
            (($liste.entrees.nom | Sort-Object) -join ',') | Should -BeExactly (($attendus + 'enfant' | Sort-Object) -join ',')
            ($liste.entrees | Where-Object dossier).nom | Should -BeExactly 'enfant'
        }
        foreach ($type in '','.csv','csv,bases') {
            $r=Invoke-PsSqliteSimulation $etat /api/dossier -Parametres @{chemin=$d;type=$type}
            $r.StatusCode | Should -Be 400
            ($r.Texte | ConvertFrom-Json).erreur | Should -BeExactly 'Type de fichiers inconnu.'
        }
    }

    It "ouvre le dossier d’un chemin de fichier fourni au navigateur" {
        $d=Join-Path $TestDrive 'fichiers'
        $null=[IO.Directory]::CreateDirectory("$d\enfant")
        $etat.Dossier=$d
        $parametres=@{chemin='enfant\à importer.csv';type='csv';parentSiFichier='1'}
        $r=Invoke-PsSqliteSimulation $etat /api/dossier -Parametres $parametres
        $r.StatusCode | Should -Be 200
        ($r.Texte | ConvertFrom-Json).chemin | Should -BeExactly "$d\enfant"
        $parametres.chemin='enfant'
        $r=Invoke-PsSqliteSimulation $etat /api/dossier -Parametres $parametres
        $r.StatusCode | Should -Be 200
        ($r.Texte | ConvertFrom-Json).chemin | Should -BeExactly "$d\enfant"
        $parametres.chemin='absent\fichier.csv'
        (Invoke-PsSqliteSimulation $etat /api/dossier -Parametres $parametres).StatusCode | Should -Be 400
        $parametres.chemin='absent\'
        (Invoke-PsSqliteSimulation $etat /api/dossier -Parametres $parametres).StatusCode | Should -Be 400
    }

    It 'crée, liste, ferme et rouvre une base avec un identifiant SQL cité' {
        $f=Join-Path $TestDrive 'base été.sqlite'
        $s=Invoke-PsSqliteJson $etat /api/creer @{chemin=$f}
        $s.lectureSeule | Should -BeFalse
        $sql='CREATE TABLE "D""été" (id INTEGER PRIMARY KEY, nom TEXT); INSERT INTO "D""été" VALUES(?,:nom); SELECT * FROM "D""été"'
        $nom='Jean d''été <table> & "'
        $j=Invoke-PsSqliteJson $etat /api/executer @{id=$s.id;sql=$sql;valeurs=@(7);noms=@{':nom'=$nom}}
        $j.jeux[0].lignes[0][1] | Should -BeExactly $nom
        $null=Invoke-PsSqliteJson $etat /api/fermer @{id=$s.id}
        (Invoke-PsSqliteSimulation $etat /api/sessions).Texte | Should -BeExactly '[]'
        (Invoke-PsSqliteSimulation $etat /api/schema -Parametres @{id=$s.id}).StatusCode | Should -Be 404
        $s=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$f;lectureSeule=$true}
        $s.lectureSeule | Should -BeTrue
        (Invoke-PsSqliteJson $etat /api/sessions)[0].id | Should -Be $s.id
        $schema=(Invoke-PsSqliteSimulation $etat /api/schema -Parametres @{id=$s.id}).Texte | ConvertFrom-Json
        $schema.nom | Should -BeExactly 'D"été'
        $schema.nombre | Should -Be 1
    }

    It 'impose la lecture seule globale même si le client demande une écriture' {
        $etat=New-PsSqliteEtat 8788 $true $racine $fichiers
        (Invoke-PsSqliteSimulation $etat /api/creer '{}').StatusCode | Should -Be 403
        $s=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$baseEssai;lectureSeule=$false}
        $s.lectureSeule | Should -BeTrue
        $r=Invoke-PsSqliteSimulation $etat /api/executer (@{id=$s.id;sql='CREATE TABLE essai(x)'}|ConvertTo-Json)
        $r.StatusCode | Should -Be 400
        ($r.Texte|ConvertFrom-Json).code | Should -Be 8
    }

    It 'retourne schéma, vues, clés composites, clés étrangères et effectifs' {
        $s=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$baseEssai;lectureSeule=$true}
        $r=Invoke-PsSqliteSimulation $etat /api/schema -Parametres @{id=$s.id}
        $r.StatusCode | Should -Be 200
        $schema=$r.Texte|ConvertFrom-Json
        ($schema | Where-Object type -eq 'table' | Measure-Object nombre -Sum).Sum | Should -Be 10005
        ($schema | Where-Object nom -eq 'v_commandes_detail').type | Should -Be 'view'
        $lignes=$schema | Where-Object nom -eq 'lignes_commande'
        $lignes.colonnes[1].primaire | Should -Be 2
        $lignes.colonnes[0].type | Should -Be 'INTEGER'
        $lignes.cles.table | Should -Contain 'produits'
        $lignes.cles.table | Should -Contain 'commandes'
        $produits=$schema | Where-Object nom -eq 'produits'
        $attendues=@('id','reference','libelle','description','categorie_id',
                     'fournisseur_id','prix_ht','taux_tva')
        if (($etat.Capacites | ConvertFrom-Json).version -ge 3026000) {
            $attendues+='prix_ttc'
        }
        $attendues+=@('poids_g','vignette','actif')
        ($produits.colonnes.nom -join ',') | Should -BeExactly ($attendues -join ',')
    }

    It 'applique le plafond par jeu et fournit la durée et les erreurs structurées' {
        $s=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$baseEssai;lectureSeule=$true}
        $r=Invoke-PsSqliteJson $etat /api/executer @{id=$s.id;sql='SELECT * FROM commandes; SELECT * FROM categories'}
        $r.jeux[0].nombre | Should -Be 1000
        $r.jeux[0].lignes.Count | Should -Be 1000
        $r.jeux[0].plafondAtteint | Should -BeTrue
        $r.jeux[1].nombre | Should -Be 3
        $r.jeux[1].plafondAtteint | Should -BeFalse
        $r.dureeMs | Should -BeGreaterOrEqual 0
        $j=Invoke-PsSqliteJson $etat /api/executer @{id=$s.id;sql='SELECT * FROM categories';plafond=3}
        $j.jeux[0].plafondAtteint | Should -BeTrue
        $r=Invoke-PsSqliteSimulation $etat /api/executer (@{id=$s.id;sql='SELECT 1';plafond=0}|ConvertTo-Json)
        $r.StatusCode | Should -Be 400
        $r=Invoke-PsSqliteSimulation $etat /api/executer (@{id=$s.id;sql='SELECT FROM'}|ConvertTo-Json)
        $r.StatusCode | Should -Be 400
        $e=$r.Texte | ConvertFrom-Json
        $e.erreur | Should -Not -BeNullOrEmpty
        if (($etat.Capacites|ConvertFrom-Json).positionErreur) { $e.position | Should -Be 7 }
        $e.code | Should -Be 1
        $e.dureeMs | Should -BeGreaterOrEqual 0
    }

    It 'interrompt via un autre runspace pendant une exécution et accepte le travail suivant' {
        $s=Invoke-PsSqliteJson $etat /api/ouvrir @{chemin=$baseEssai;lectureSeule=$true}
        $ctx=New-PsSqliteSimulation $etat /api/executer (@{id=$s.id;sql=$longue}|ConvertTo-Json)
        $pool=[RunspaceFactory]::CreateRunspacePool(2,4)
        $pool.Open()
        $execution=[PowerShell]::Create()
        $stop=[PowerShell]::Create()
        try {
            $execution.RunspacePool=$pool
            $stop.RunspacePool=$pool
            $null=$execution.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
            $fin=$execution.BeginInvoke()
            $chrono=[Diagnostics.Stopwatch]::StartNew()
            do {
                Start-Sleep -Milliseconds 50
                $annulation=New-PsSqliteSimulation $etat /api/interrompre (@{id=$s.id}|ConvertTo-Json)
                $stop.Commands.Clear()
                $null=$stop.AddScript($requete,$true).AddArgument($annulation).AddArgument($etat).Invoke()
                $reponse=[Text.Encoding]::UTF8.GetString($annulation.Response.OutputStream.ToArray()) | ConvertFrom-Json
            } until ($reponse.interrompu -or $fin.IsCompleted -or $chrono.ElapsedMilliseconds -gt 4000)
            $reponse.interrompu | Should -BeTrue
            $fin.AsyncWaitHandle.WaitOne(3000) | Should -BeTrue
            $null=$execution.EndInvoke($fin)
            $e=[Text.Encoding]::UTF8.GetString($ctx.Response.OutputStream.ToArray())|ConvertFrom-Json
            $e.code | Should -Be 9
            $r=Invoke-PsSqliteJson $etat /api/executer @{id=$s.id;sql='SELECT 42'}
            $r.jeux[0].lignes[0][0] | Should -Be 42
        } finally {
            $etat.Sessions[$s.id].Dispose()
            $execution.Dispose()
            $stop.Dispose()
            $pool.Dispose()
        }
    }
}
