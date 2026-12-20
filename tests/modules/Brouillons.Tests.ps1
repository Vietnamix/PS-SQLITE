BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    . "$PSScriptRoot\..\..\outils\Hote-J0.ps1"
    $utf8=[Text.UTF8Encoding]::new($false)
    $debutProcessus=(Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks
    function New-Page { -join (1..32 | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) }) }
    function Get-NomBrouillon([string]$Page,[string]$Cle) {
        "$([PsSqlite.Brouillons]::Instance)_$($PID)_$($debutProcessus)_$($Page)_$Cle"
    }
    function Get-FichierBrouillon([string]$Page,[string]$Cle) { Join-Path $dossier "$(Get-NomBrouillon $Page $Cle).json" }
    function Write-Brouillon([string]$Page,[string]$Cle,[long]$Numero,[string]$Texte) {
        [PsSqlite.Brouillons]::Ecrire($Page,$Cle,$Numero,'C:\bases\ventes été.sqlite',$false,'Requête 1','',$Texte)
    }
    function Read-Contenu([string]$Chemin) { ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Chemin,$utf8)) }
    function Read-Brouillons([string]$Page) { ConvertFrom-Json -InputObject ([PsSqlite.Brouillons]::Lister($Page)) }
    function Get-Noms { @(Get-ChildItem -LiteralPath $dossier -Force | Sort-Object Name | ForEach-Object { $_.Name }) -join ' ' }
    # Identifiants proposés à une page, dans l'ordre de la liste, séparés par une espace.
    function Get-Proposes([string]$Page) { @((Read-Brouillons $Page).brouillons | ForEach-Object { $_.id }) -join ' ' }
    # Recule la dernière présence d'une page sans attendre 120 s (méthode interne prévue pour les essais).
    function Set-Silence([string]$Page,[double]$Secondes) {
        $methode=[PsSqlite.Brouillons].GetMethod('Vieillir',[Reflection.BindingFlags]'NonPublic,Static')
        $null=$methode.Invoke($null,[object[]]@($Page,$Secondes))
    }
    function Read-Route([string]$Page) {
        $r=Invoke-PsSqliteSimulation $etat '/api/modules/brouillons' -Parametres @{page=$Page}
        if ($r.StatusCode -ne 200) { throw "brouillons $($r.StatusCode) $($r.Texte)" }
        return ,(ConvertFrom-Json -InputObject $r.Texte)
    }
    function Send-Route([string]$Action,$Corps) {
        Invoke-PsSqliteSimulation $etat "/api/modules/brouillons/$Action" (ConvertTo-Json -InputObject $Corps -Compress)
    }
}

Describe 'Brouillons des fenêtres SQL' {
    BeforeEach {
        $dossier=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        [PsSqlite.Brouillons]::Dossier=$dossier
        $page=New-Page
        $autre=New-Page
    }
    AfterEach { [PsSqlite.Brouillons]::Dossier=$null }

    It 'écrit un fichier par onglet, le remplace à chaque changement et écarte une opération dépassée' {
        Write-Brouillon $page 'onglet-1' 1 "SELECT 'été';"
        $fichier=Get-FichierBrouillon $page 'onglet-1'
        Get-Noms | Should -BeExactly (Split-Path $fichier -Leaf)
        $octets=[IO.File]::ReadAllBytes($fichier)
        $octets[0] | Should -Be 0x7B
        $e=Read-Contenu $fichier
        $e.base | Should -BeExactly 'C:\bases\ventes été.sqlite'
        $e.lectureSeule | Should -BeFalse
        $e.titre | Should -BeExactly 'Requête 1'
        $e.fichier | Should -BeExactly ''
        $e.texte | Should -BeExactly "SELECT 'été';"
        [PsSqlite.Brouillons]::Ecrire($page,'onglet-1',2,'C:\bases\ventes été.sqlite',$true,'calcul.sql','C:\scripts\calcul.sql',"SELECT 2`n")
        $e=Read-Contenu $fichier
        $e.texte | Should -BeExactly "SELECT 2`n"
        $e.lectureSeule | Should -BeTrue
        $e.titre | Should -BeExactly 'calcul.sql'
        $e.fichier | Should -BeExactly 'C:\scripts\calcul.sql'
        # Une écriture ou une suppression plus ancienne, arrivée après coup, ne change rien.
        Write-Brouillon $page 'onglet-1' 1 'SELECT 1'
        [PsSqlite.Brouillons]::Supprimer($page,'onglet-1',2)
        (Read-Contenu $fichier).texte | Should -BeExactly "SELECT 2`n"
        Write-Brouillon $page 'onglet-2' 1 'SELECT 3'
        @(Get-ChildItem -LiteralPath $dossier -Force).Count | Should -Be 2
        [PsSqlite.Brouillons]::Supprimer($page,'onglet-1',3)
        Test-Path -LiteralPath $fichier | Should -BeFalse
        Get-Noms | Should -BeExactly (Split-Path (Get-FichierBrouillon $page 'onglet-2') -Leaf)
        # Supprimer un brouillon absent ne fait rien.
        [PsSqlite.Brouillons]::Supprimer($page,'onglet-3',1)
    }

    It 'garde le brouillon précédent intact quand le remplacement échoue' {
        Write-Brouillon $page 'k' 1 'SELECT 1'
        $fichier=Get-FichierBrouillon $page 'k'
        # Un lecteur qui interdit la suppression empêche le remplacement, même après les nouvelles tentatives.
        $flux=[IO.File]::Open($fichier,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        try { { Write-Brouillon $page 'k' 2 'SELECT 2' } | Should -Throw }
        finally { $flux.Dispose() }
        (Read-Contenu $fichier).texte | Should -BeExactly 'SELECT 1'
        # Ni fichier temporaire ni copie partielle.
        Get-Noms | Should -BeExactly (Split-Path $fichier -Leaf)
        Write-Brouillon $page 'k' 3 'SELECT 3'
        (Read-Contenu $fichier).texte | Should -BeExactly 'SELECT 3'
    }

    It 'ne laisse jamais voir un brouillon à moitié écrit pendant les réécritures' {
        Write-Brouillon $page 'k' 1 ('x'*200000)
        $fichier=Get-FichierBrouillon $page 'k'
        $arret=[Threading.ManualResetEventSlim]::new($false)
        # Un lecteur concurrent qui n'empêche ni le remplacement ni la suppression.
        $lecteur=[PowerShell]::Create()
        $null=$lecteur.AddScript({
            param($Chemin,$Arret)
            $lus=0
            $partiels=0
            while (!$Arret.IsSet) {
                try {
                    $flux=[IO.FileStream]::new($Chemin,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]'ReadWrite,Delete')
                    try { $texte=[IO.StreamReader]::new($flux,[Text.UTF8Encoding]::new($false)).ReadToEnd() }
                    finally { $flux.Dispose() }
                    $lus++
                    if (!$texte.StartsWith('{"base":') -or !$texte.EndsWith('"}')) { $partiels++ }
                } catch [IO.IOException] { } catch [UnauthorizedAccessException] { }
            }
            [pscustomobject]@{Lus=$lus;Partiels=$partiels}
        }).AddArgument($fichier).AddArgument($arret)
        $fin=$lecteur.BeginInvoke()
        try {
            foreach ($n in 2..121) { Write-Brouillon $page 'k' $n ([string][char](97+$n%26)*(150000+1000*($n%50))) }
        } finally {
            $arret.Set()
            $bilan=$lecteur.EndInvoke($fin)[0]
            $lecteur.Dispose()
            $arret.Dispose()
        }
        $bilan.Lus | Should -BeGreaterThan 0
        $bilan.Partiels | Should -Be 0
        (Read-Contenu $fichier).texte | Should -BeExactly ([string][char](97+121%26)*(150000+1000*(121%50)))
        Get-Noms | Should -BeExactly (Split-Path $fichier -Leaf)
    }

    It 'cache les brouillons d''une page encore ouverte, à elle comme aux autres' {
        Write-Brouillon $page 'k' 1 'SELECT 1'
        Get-Proposes $page | Should -BeExactly ''
        Get-Proposes $autre | Should -BeExactly ''
        # Cent secondes de silence : la page compte encore comme ouverte, et un signal la rafraîchit.
        Set-Silence $page 100
        Get-Proposes $autre | Should -BeExactly ''
        [PsSqlite.Brouillons]::Vu($page)
        Set-Silence $page 100
        Get-Proposes $autre | Should -BeExactly ''
    }

    It 'propose les brouillons d''une page partie ou silencieuse depuis plus de 120 s, le plus récent en tête' {
        Write-Brouillon $page 'a' 1 'SELECT 1'
        Write-Brouillon $autre 'b' 1 'SELECT 2'
        [IO.File]::SetLastWriteTimeUtc((Get-FichierBrouillon $page 'a'),[DateTime]::UtcNow.AddMinutes(-10))
        [IO.File]::SetLastWriteTimeUtc((Get-FichierBrouillon $autre 'b'),[DateTime]::UtcNow.AddMinutes(-5))
        [PsSqlite.Brouillons]::Partir($page)
        $l=Read-Brouillons (New-Page)
        $l.actif | Should -BeTrue
        $l.dossier | Should -BeExactly $dossier
        @($l.brouillons).Count | Should -Be 1
        $b=@($l.brouillons)[0]
        $b.id | Should -BeExactly (Get-NomBrouillon $page 'a')
        $c=ConvertFrom-Json -InputObject $b.contenu
        $c.texte | Should -BeExactly 'SELECT 1'
        $c.base | Should -BeExactly 'C:\bases\ventes été.sqlite'
        ([DateTimeOffset]$b.date).UtcDateTime | Should -BeLessThan ([DateTime]::UtcNow.AddMinutes(-9))
        ([DateTimeOffset]$b.date).UtcDateTime | Should -BeGreaterThan ([DateTime]::UtcNow.AddMinutes(-11))
        # Une page partie ne redevient pas active ; sa dernière écriture, arrivée après le départ, est proposée.
        [PsSqlite.Brouillons]::Vu($page)
        Write-Brouillon $page 'c' 1 'SELECT 3'
        Get-Proposes (New-Page) | Should -BeExactly "$(Get-NomBrouillon $page 'c') $(Get-NomBrouillon $page 'a')"
        Set-Silence $autre 121
        Get-Proposes (New-Page) | Should -BeExactly "$(Get-NomBrouillon $page 'c') $(Get-NomBrouillon $autre 'b') $(Get-NomBrouillon $page 'a')"
        # Une page silencieuse qui se signale de nouveau reprend ses brouillons pour elle.
        [PsSqlite.Brouillons]::Vu($autre)
        Get-Proposes (New-Page) | Should -BeExactly "$(Get-NomBrouillon $page 'c') $(Get-NomBrouillon $page 'a')"
    }

    It 'propose les brouillons d''une autre instance arrêtée et cache ceux d''une instance en marche' {
        $instance=[guid]::NewGuid().ToString('N')
        $console=[guid]::NewGuid().ToString('N')
        $contenu='{"base":"C:\\b.sqlite","lectureSeule":false,"titre":"","fichier":"","texte":"SELECT 9"}'
        $vivant="$($instance)_$($PID)_$($debutProcessus)_$(New-Page)_x"
        # Même numéro de processus mais autre heure de démarrage : le numéro a été réutilisé.
        $reutilise="$($instance)_$($PID)_$($debutProcessus+1)_$(New-Page)_y"
        # Numéro impair : jamais attribué par Windows.
        $disparu="$($instance)_4194303_$($debutProcessus)_$(New-Page)_z"
        # Processus encore vivant dont le serveur est arrêté (console restée ouverte) : pas de verrou.
        $arrete="$($console)_$($PID)_$($debutProcessus)_$(New-Page)_w"
        $null=New-Item -ItemType Directory -Path $dossier
        foreach ($nom in $vivant,$reutilise,$disparu,$arrete) { [IO.File]::WriteAllText((Join-Path $dossier "$nom.json"),$contenu,$utf8) }
        # Verrou du serveur en marche, verrous laissés par des processus disparus, fichier étranger.
        $verrou=Join-Path $dossier "$($instance)_$($PID)_$($debutProcessus).verrou"
        $verrouReutilise=Join-Path $dossier "$($instance)_$($PID)_$($debutProcessus+1).verrou"
        $verrouDisparu=Join-Path $dossier "$($instance)_4194303_$($debutProcessus).verrou"
        $etranger=Join-Path $dossier 'notes.verrou'
        foreach ($f in $verrou,$verrouReutilise,$verrouDisparu,$etranger) { [IO.File]::WriteAllText($f,'',$utf8) }
        $ids=@((Read-Brouillons $page).brouillons | ForEach-Object { $_.id })
        $ids.Count | Should -Be 3
        $ids | Should -Contain $reutilise
        $ids | Should -Contain $disparu
        $ids | Should -Contain $arrete
        (ConvertFrom-Json -InputObject (Read-Brouillons $page).brouillons[0].contenu).texte | Should -BeExactly 'SELECT 9'
        { [PsSqlite.Brouillons]::Retirer($vivant) } | Should -Throw '*encore ouverte*'
        [PsSqlite.Brouillons]::Retirer($disparu)
        [PsSqlite.Brouillons]::Retirer($arrete)
        Test-Path -LiteralPath (Join-Path $dossier "$disparu.json") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $dossier "$arrete.json") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $dossier "$vivant.json") | Should -BeTrue
        # Les verrous de processus disparus sont effacés au passage ; les autres fichiers restent.
        Test-Path -LiteralPath $verrou | Should -BeTrue
        Test-Path -LiteralPath $verrouReutilise | Should -BeFalse
        Test-Path -LiteralPath $verrouDisparu | Should -BeFalse
        Test-Path -LiteralPath $etranger | Should -BeTrue
        # Le serveur s'arrête, son processus reste : ses brouillons sont proposés et peuvent être retirés.
        Remove-Item -LiteralPath $verrou
        @((Read-Brouillons $page).brouillons | ForEach-Object { $_.id }) | Should -Contain $vivant
        [PsSqlite.Brouillons]::Retirer($vivant)
        Test-Path -LiteralPath (Join-Path $dossier "$vivant.json") | Should -BeFalse
    }

    It 'tient un verrou dès le premier brouillon d''un serveur en marche et l''efface au dernier arrêt' {
        $nomVerrou="$([PsSqlite.Brouillons]::Instance)_$($PID)_$($debutProcessus).verrou"
        $verrou=Join-Path $dossier $nomVerrou
        # Sans serveur en marche, comme dans les autres essais : aucun verrou.
        Write-Brouillon $page 'a' 1 'SELECT 1'
        Test-Path -LiteralPath $verrou | Should -BeFalse
        [PsSqlite.Brouillons]::Demarrer()
        [PsSqlite.Brouillons]::Demarrer()
        try {
            Test-Path -LiteralPath $verrou | Should -BeFalse
            Write-Brouillon $page 'a' 2 'SELECT 2'
            Test-Path -LiteralPath $verrou | Should -BeTrue
            # Ouvert sans partage : ni lecture ni suppression par un autre.
            { [IO.File]::Open($verrou,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]'ReadWrite,Delete').Dispose() } | Should -Throw
            { [IO.File]::Delete($verrou) } | Should -Throw
            Test-Path -LiteralPath $verrou | Should -BeTrue
            # Un serveur s'arrête, l'autre tourne encore.
            [PsSqlite.Brouillons]::Arreter()
            Test-Path -LiteralPath $verrou | Should -BeTrue
            # Le verrou suit le dossier, repris au brouillon suivant.
            $second=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            [PsSqlite.Brouillons]::Dossier=$second
            Test-Path -LiteralPath $verrou | Should -BeFalse
            Write-Brouillon $page 'b' 1 'SELECT 3'
            Test-Path -LiteralPath (Join-Path $second $nomVerrou) | Should -BeTrue
            [PsSqlite.Brouillons]::Arreter()
            Test-Path -LiteralPath (Join-Path $second $nomVerrou) | Should -BeFalse
            # Après le dernier arrêt, une écriture ne reprend pas de verrou.
            Write-Brouillon $page 'b' 2 'SELECT 4'
            Test-Path -LiteralPath (Join-Path $second $nomVerrou) | Should -BeFalse
        } finally {
            # Aucun serveur compté ne doit rester pour les essais suivants (le compte ne descend pas sous zéro).
            [PsSqlite.Brouillons]::Arreter()
            [PsSqlite.Brouillons]::Arreter()
        }
    }

    It 'refuse de retirer le brouillon d''une page encore ouverte' {
        Write-Brouillon $page 'k' 1 'SELECT 1'
        $id=Get-NomBrouillon $page 'k'
        $fichier=Get-FichierBrouillon $page 'k'
        { [PsSqlite.Brouillons]::Retirer($id) } | Should -Throw '*encore ouverte*'
        Test-Path -LiteralPath $fichier | Should -BeTrue
        Set-Silence $page 121
        [PsSqlite.Brouillons]::Retirer($id)
        Test-Path -LiteralPath $fichier | Should -BeFalse
        [PsSqlite.Brouillons]::Retirer($id)
    }

    It 'supprime au passage les brouillons de plus de 30 jours et les fichiers temporaires oubliés' {
        Write-Brouillon $page 'vieux' 1 'SELECT 1'
        Write-Brouillon $page 'recent' 1 'SELECT 2'
        Write-Brouillon $autre 'ouvert' 1 'SELECT 3'
        [IO.File]::SetLastWriteTimeUtc((Get-FichierBrouillon $page 'vieux'),[DateTime]::UtcNow.AddDays(-31))
        [IO.File]::SetLastWriteTimeUtc((Get-FichierBrouillon $page 'recent'),[DateTime]::UtcNow.AddDays(-29))
        [IO.File]::SetLastWriteTimeUtc((Get-FichierBrouillon $autre 'ouvert'),[DateTime]::UtcNow.AddDays(-31))
        $tmpVieux="$(Get-FichierBrouillon $page 'x').tmp"
        $tmpRecent="$(Get-FichierBrouillon $page 'y').tmp"
        $etranger=Join-Path $dossier 'notes.json'
        $etrangerTmp=Join-Path $dossier 'notes.json.tmp'
        foreach ($f in $tmpVieux,$tmpRecent,$etranger,$etrangerTmp) { [IO.File]::WriteAllText($f,'{',$utf8) }
        [IO.File]::SetLastWriteTimeUtc($tmpVieux,[DateTime]::UtcNow.AddDays(-2))
        [IO.File]::SetLastWriteTimeUtc($etranger,[DateTime]::UtcNow.AddDays(-40))
        [IO.File]::SetLastWriteTimeUtc($etrangerTmp,[DateTime]::UtcNow.AddDays(-40))
        [PsSqlite.Brouillons]::Partir($page)
        Get-Proposes (New-Page) | Should -BeExactly (Get-NomBrouillon $page 'recent')
        Test-Path -LiteralPath (Get-FichierBrouillon $page 'vieux') | Should -BeFalse
        Test-Path -LiteralPath (Get-FichierBrouillon $page 'recent') | Should -BeTrue
        # Le brouillon d'une page encore ouverte reste à elle, quel que soit son âge.
        Test-Path -LiteralPath (Get-FichierBrouillon $autre 'ouvert') | Should -BeTrue
        Test-Path -LiteralPath $tmpVieux | Should -BeFalse
        Test-Path -LiteralPath $tmpRecent | Should -BeTrue
        # Un fichier dont le nom n'est pas celui d'un brouillon n'est jamais touché, même temporaire.
        Test-Path -LiteralPath $etranger | Should -BeTrue
        Test-Path -LiteralPath $etrangerTmp | Should -BeTrue
    }

    It 'refuse les pages, clés, numéros et identifiants mal formés' {
        $pages=@($null,'',('a'*31),('a'*33),('A'*32),"$('a'*32)`n","$('a'*31)g",(('a'*15)+'\..\'+('a'*13)))
        foreach ($p in $pages) {
            { [PsSqlite.Brouillons]::Vu($p) } | Should -Throw -Because "page « $p »"
            { [PsSqlite.Brouillons]::Partir($p) } | Should -Throw
            { [PsSqlite.Brouillons]::Lister($p) } | Should -Throw
            { [PsSqlite.Brouillons]::Ecrire($p,'k',1,'C:\b.sqlite',$false,'','','SELECT 1') } | Should -Throw
            { [PsSqlite.Brouillons]::Supprimer($p,'k',1) } | Should -Throw
        }
        foreach ($k in @($null,'','a/b','..','a.b',('a'*65),"a`n",'é','a b','a_b')) {
            { [PsSqlite.Brouillons]::Ecrire($page,$k,1,'C:\b.sqlite',$false,'','','SELECT 1') } | Should -Throw -Because "clé « $k »"
            { [PsSqlite.Brouillons]::Supprimer($page,$k,1) } | Should -Throw
        }
        { [PsSqlite.Brouillons]::Ecrire($page,'k',-1,'C:\b.sqlite',$false,'','','SELECT 1') } | Should -Throw
        { [PsSqlite.Brouillons]::Supprimer($page,'k',-1) } | Should -Throw
        { [PsSqlite.Brouillons]::Ecrire($page,'k',1,'',$false,'','','SELECT 1') } | Should -Throw
        { [PsSqlite.Brouillons]::Ecrire($page,'k',1,'C:\b.sqlite',$false,'','','') } | Should -Throw
        $nom=Get-NomBrouillon $page 'k'
        foreach ($id in @($null,'','notes',"$nom.json","$nom`n","..\$nom","$($nom)/x",($nom -replace '_k$','_'))) {
            { [PsSqlite.Brouillons]::Retirer($id) } | Should -Throw -Because "identifiant « $id »"
        }
        Test-Path -LiteralPath $dossier | Should -BeFalse
    }

    It 'rend en chaîne un contenu abîmé sans empêcher de lire les autres' {
        Write-Brouillon $page 'bon' 1 'SELECT 1'
        $tronque=Get-NomBrouillon $page 'tronque'
        $binaire=Get-NomBrouillon $page 'binaire'
        $vide=Get-NomBrouillon $page 'vide'
        $geant=Get-NomBrouillon $page 'geant'
        [IO.File]::WriteAllText((Join-Path $dossier "$tronque.json"),'{"base":"C:\\b.sqlite","texte":"SEL',$utf8)
        # UTF-8 invalide, caractère nul, guillemet et barre oblique inverse.
        [IO.File]::WriteAllBytes((Join-Path $dossier "$binaire.json"),[byte[]](0x7B,0xC3,0x28,0x00,0x80,0x22,0x5C))
        [IO.File]::WriteAllText((Join-Path $dossier "$vide.json"),'',$utf8)
        # Plus de 16 Mio : ce fichier ne vient pas de l'application, il est rendu vide.
        $flux=[IO.File]::Create((Join-Path $dossier "$geant.json"))
        try { $flux.SetLength(17MB) } finally { $flux.Dispose() }
        [PsSqlite.Brouillons]::Partir($page)
        $l=Read-Brouillons (New-Page)
        @($l.brouillons).Count | Should -Be 5
        $contenus=@{}
        foreach ($b in $l.brouillons) { $contenus[$b.id]=$b.contenu }
        (ConvertFrom-Json -InputObject $contenus[(Get-NomBrouillon $page 'bon')]).texte | Should -BeExactly 'SELECT 1'
        $contenus[$tronque] | Should -BeExactly '{"base":"C:\\b.sqlite","texte":"SEL'
        $contenus[$binaire] | Should -BeExactly ('{' + [char]0xFFFD + '(' + [char]0 + [char]0xFFFD + '"\')
        $contenus[$vide] | Should -BeExactly ''
        $contenus[$geant] | Should -BeExactly ''
        Test-Path -LiteralPath (Join-Path $dossier "$geant.json") | Should -BeTrue
    }

    It 'n''écrit rien sans dossier' {
        [PsSqlite.Brouillons]::Dossier=' '
        [PsSqlite.Brouillons]::Dossier | Should -BeNullOrEmpty
        Write-Brouillon $page 'k' 1 'SELECT 1'
        [PsSqlite.Brouillons]::Supprimer($page,'k',2)
        [PsSqlite.Brouillons]::Partir($page)
        [PsSqlite.Brouillons]::Retirer((Get-NomBrouillon $page 'k'))
        $l=Read-Brouillons (New-Page)
        $l.actif | Should -BeFalse
        $l.dossier | Should -BeNullOrEmpty
        @($l.brouillons).Count | Should -Be 0
        Test-Path -LiteralPath $dossier | Should -BeFalse
    }
}

Describe 'Routes /api/modules/brouillons' {
    BeforeEach {
        $dossier=Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        [PsSqlite.Brouillons]::Dossier=$dossier
        $etat=New-PsSqliteEtat 8780 $false $racine $fichiers
        $page=New-Page
        $base='C:\bases\ventes été.sqlite'
    }
    AfterEach {
        [PsSqlite.Brouillons]::Dossier=$null
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It 'écrit, cache le brouillon à sa page, le propose après le départ puis le retire' {
        $corps=@{page=$page;cle='k1';numero=1;base=$base;lectureSeule=$true;titre='calcul.sql';fichier='C:\scripts\calcul.sql';texte="SELECT 'é'`n"}
        (Send-Route ecrire $corps).StatusCode | Should -Be 200
        $l=Read-Route $page
        $l.actif | Should -BeTrue
        $l.dossier | Should -BeExactly $dossier
        @($l.brouillons).Count | Should -Be 0
        (Send-Route presence @{page=$page}).StatusCode | Should -Be 200
        @((Read-Route (New-Page)).brouillons).Count | Should -Be 0
        (Send-Route depart @{page=$page}).StatusCode | Should -Be 200
        $l=Read-Route (New-Page)
        @($l.brouillons).Count | Should -Be 1
        $b=@($l.brouillons)[0]
        $b.id | Should -BeExactly (Get-NomBrouillon $page 'k1')
        $c=ConvertFrom-Json -InputObject $b.contenu
        $c.base | Should -BeExactly $base
        $c.lectureSeule | Should -BeTrue
        $c.titre | Should -BeExactly 'calcul.sql'
        $c.fichier | Should -BeExactly 'C:\scripts\calcul.sql'
        $c.texte | Should -BeExactly "SELECT 'é'`n"
        (Send-Route retirer @{id=$b.id}).StatusCode | Should -Be 200
        @((Read-Route (New-Page)).brouillons).Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $dossier -Force).Count | Should -Be 0
    }

    It 'supprime le brouillon d''un onglet revenu à l''état initial et écarte une opération dépassée' {
        $corps=@{page=$page;cle='k1';numero=1;base=$base;texte='SELECT 1'}
        $fichier=Get-FichierBrouillon $page 'k1'
        (Send-Route ecrire $corps).StatusCode | Should -Be 200
        $c=Read-Contenu $fichier
        $c.lectureSeule | Should -BeFalse
        $c.titre | Should -BeExactly ''
        $c.fichier | Should -BeExactly ''
        (Send-Route supprimer @{page=$page;cle='k1';numero=3}).StatusCode | Should -Be 200
        Test-Path -LiteralPath $fichier | Should -BeFalse
        $corps.numero=2
        (Send-Route ecrire $corps).StatusCode | Should -Be 200
        Test-Path -LiteralPath $fichier | Should -BeFalse
        $corps.numero=4
        (Send-Route ecrire $corps).StatusCode | Should -Be 200
        (Read-Contenu $fichier).texte | Should -BeExactly 'SELECT 1'
    }

    It 'refuse une demande mal formée sans rien écrire' {
        $bon=@{page=$page;cle='k1';numero=1;base=$base;texte='SELECT 1'}
        $cas=@(
            @{texte=12},@{texte=''},@{texte=$null},@{numero=$null},@{numero=1.5},@{numero='1'},@{numero=-1},
            @{lectureSeule='oui'},@{titre=3},@{fichier=@('x')},@{base='\\serveur\partage\b.sqlite'},@{base=$null},
            @{cle='../x'},@{cle=7},@{page='ABC'})
        foreach ($c in $cas) {
            $corps=$bon.Clone()
            foreach ($k in $c.Keys) { $corps[$k]=$c[$k] }
            $r=Send-Route ecrire $corps
            $r.StatusCode | Should -Be 400 -Because (ConvertTo-Json -InputObject $c -Compress)
            (ConvertFrom-Json -InputObject $r.Texte).erreur | Should -Not -BeNullOrEmpty
        }
        (Send-Route supprimer @{page=$page;cle='k1'}).StatusCode | Should -Be 400
        (Send-Route supprimer @{page=$page;cle='k1';numero='2'}).StatusCode | Should -Be 400
        (Send-Route presence @{page='x'}).StatusCode | Should -Be 400
        (Send-Route depart @{}).StatusCode | Should -Be 400
        (Send-Route retirer @{id='..\x'}).StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat '/api/modules/brouillons').StatusCode | Should -Be 400
        (Invoke-PsSqliteSimulation $etat '/api/modules/brouillons' -Parametres @{page='x'}).StatusCode | Should -Be 400
        Test-Path -LiteralPath $dossier | Should -BeFalse
        (Send-Route ecrire $bon).StatusCode | Should -Be 200
        $r=Send-Route retirer @{id=(Get-NomBrouillon $page 'k1')}
        $r.StatusCode | Should -Be 400
        (ConvertFrom-Json -InputObject $r.Texte).erreur | Should -Match 'encore ouverte'
        Test-Path -LiteralPath (Get-FichierBrouillon $page 'k1') | Should -BeTrue
    }
}

Describe 'Brouillons sur un serveur réel' {
    It 'range les brouillons dans PSSQLITE_BROUILLONS et n''écrit rien avec -SansHistorique' {
        if (![Net.HttpListener]::IsSupported) {
            Set-ItResult -Skipped -Because 'HttpListener indisponible sur cet hôte'
            return
        }
        Add-Type -AssemblyName System.Net.Http
        $port=[int]$env:PSSQLITE_PORT_TEST
        if ($port -notin 8780..8789) { $port=8780 }
        $script=if ($env:PSSQLITE_SCRIPT_TEST) { $env:PSSQLITE_SCRIPT_TEST } else { Join-Path $racine 'dist\PS-SQLITE.ps1' }
        $avant=$env:PSSQLITE_BROUILLONS
        $dossierServeur=Join-Path $TestDrive 'brouillons-serveur'
        $env:PSSQLITE_BROUILLONS=$dossierServeur
        try {
            foreach ($sans in $false,$true) {
                $serveur=$null
                $http=$null
                try {
                    $serveur=Start-PsSqliteEssai -Port $port -Script $script -DossierTemporaire $TestDrive -SansHistorique:$sans
                    $gestion=[Net.Http.HttpClientHandler]::new()
                    $gestion.AllowAutoRedirect=$false
                    $gestion.UseCookies=$false
                    $gestion.UseProxy=$false
                    $http=[Net.Http.HttpClient]::new($gestion)
                    $http.BaseAddress=[uri]"http://localhost:$port/"
                    $http.Timeout=[TimeSpan]::FromSeconds(10)
                    $r=$http.GetAsync($serveur.Lien).GetAwaiter().GetResult()
                    $http.DefaultRequestHeaders.Add('Cookie',($r.Headers.GetValues('Set-Cookie') -join '').Split(';')[0])
                    $poster={
                        param([string]$Route,$Corps)
                        $contenu=[Net.Http.StringContent]::new((ConvertTo-Json -InputObject $Corps -Compress),[Text.Encoding]::UTF8,'application/json')
                        [int]$http.PostAsync($Route,$contenu).GetAwaiter().GetResult().StatusCode
                    }
                    $session=($http.GetStringAsync('api/sessions').GetAwaiter().GetResult() | ConvertFrom-Json)[0]
                    $p=New-Page
                    $l=$http.GetStringAsync("api/modules/brouillons?page=$p").GetAwaiter().GetResult() | ConvertFrom-Json
                    & $poster 'api/modules/brouillons/ecrire' @{page=$p;cle='serveur';numero=1;base=$session.chemin;lectureSeule=$true;texte='SELECT 42'} | Should -Be 200
                    if ($sans) {
                        $l.actif | Should -BeFalse
                        $l.dossier | Should -BeNullOrEmpty
                        @(Get-ChildItem -LiteralPath $dossierServeur -Force).Count | Should -Be 0
                    } else {
                        $l.actif | Should -BeTrue
                        $l.dossier | Should -BeExactly $dossierServeur
                        $f=@(Get-ChildItem -LiteralPath $dossierServeur -Filter "*_$($p)_serveur.json")
                        $f.Count | Should -Be 1
                        $e=Read-Contenu $f[0].FullName
                        $e.texte | Should -BeExactly 'SELECT 42'
                        $e.base | Should -BeExactly $session.chemin
                        & $poster 'api/modules/brouillons/depart' @{page=$p} | Should -Be 200
                        $l=$http.GetStringAsync("api/modules/brouillons?page=$(New-Page)").GetAwaiter().GetResult() | ConvertFrom-Json
                        (@($l.brouillons | ForEach-Object { $_.id }) -join ' ') | Should -BeExactly $f[0].BaseName
                        & $poster 'api/modules/brouillons/retirer' @{id=$f[0].BaseName} | Should -Be 200
                        # Reste le verrou du serveur en marche, au nom de son instance et de son processus.
                        $verrou=(($f[0].BaseName -split '_')[0..2] -join '_')+'.verrou'
                        (@(Get-ChildItem -LiteralPath $dossierServeur -Force | ForEach-Object { $_.Name }) -join ' ') | Should -BeExactly $verrou
                    }
                } finally {
                    if ($http) { $http.Dispose() }
                    Stop-PsSqliteEssai $serveur
                }
                # Serveur arrêté : son verrou est effacé.
                if (!$sans) { @(Get-ChildItem -LiteralPath $dossierServeur -Force).Count | Should -Be 0 }
            }
        } finally { $env:PSSQLITE_BROUILLONS=$avant }
    }
}
