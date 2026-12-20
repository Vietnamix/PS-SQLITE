BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    . "$PSScriptRoot\..\..\outils\Hote-J0.ps1"
    Add-Type -AssemblyName System.Net.Http
    $portSuite = if ($env:PSSQLITE_PORT_TEST -in 8780..8789) { [int]$env:PSSQLITE_PORT_TEST } else { 8787 }
    $delaiInitial = [PsSqlite.Connexion]::DelaiCurseurMs
    # Réponse HTTP coupée : l’écriture qui contient le motif échoue, comme une connexion fermée par le client.
    if (!('FluxCoupeF101' -as [type])) {
        Add-Type -TypeDefinition @'
public sealed class FluxCoupeF101 : System.IO.MemoryStream {
    readonly string motif;
    public FluxCoupeF101(string motif) { this.motif = motif; }
    public override void Write(byte[] tampon, int debut, int nombre) {
        if (System.Text.Encoding.UTF8.GetString(tampon, debut, nombre).Contains(motif))
            throw new System.IO.IOException("Connexion coupée pour l’essai.");
        base.Write(tampon, debut, nombre);
    }
}
'@
    }

    function Ouvrir-Onglet { Invoke-PsSqliteJson $etat /api/modules/requete/ouvrir @{id=$base.id} }

    # Découpe une réponse NDJSON comme la page : lignes reçues par jeu, dans l’ordre, puis bilan final.
    function ConvertFrom-Flux($Reponse) {
        $Reponse.StatusCode | Should -Be 200 -Because $Reponse.Texte
        $jeux = @{}
        $bilan = $null
        foreach ($ligne in $Reponse.Texte.Split([char]10)) {
            if (!$ligne) { continue }
            $paquet = ConvertFrom-Json $ligne
            if ($null -ne $paquet.messages) { $bilan = $paquet; continue }
            $bilan | Should -BeNullOrEmpty -Because 'le bilan termine le flux'
            $lignes = [object[]]@($paquet.lignes)
            $lignes.Count | Should -BeLessOrEqual 512
            $k = [int]$paquet.jeu
            if (!$jeux.ContainsKey($k)) { $jeux[$k] = [Collections.Generic.List[object]]::new() }
            $jeux[$k].AddRange($lignes)
        }
        $bilan | Should -Not -BeNullOrEmpty -Because 'un flux sans bilan est incomplet'
        [pscustomobject]@{Jeux=$jeux; Bilan=$bilan}
    }
    function Invoke-Execution([string]$Sql,$Plafond,$Onglet=$a) {
        $corps = @{id=$base.id;onglet=$Onglet.id;sql=$Sql;flux=$true}
        if ($null -ne $Plafond) { $corps.plafond = $Plafond }
        ConvertFrom-Flux (Invoke-PsSqliteSimulation $etat /api/modules/requete/executer (ConvertTo-Json $corps -Compress))
    }
    function Invoke-Suite([int]$Nombre,$Onglet=$a) {
        $corps = @{id=$base.id;onglet=$Onglet.id;nombre=$Nombre}
        ConvertFrom-Flux (Invoke-PsSqliteSimulation $etat /api/modules/requete/suite (ConvertTo-Json $corps -Compress))
    }
    function Get-Etat($Onglet=$a) { Invoke-PsSqliteJson $etat /api/modules/requete/etat @{id=$base.id;onglet=$Onglet.id} }
    function Assert-SansSuite($Onglet=$a) {
        $r = Invoke-PsSqliteSimulation $etat /api/modules/requete/suite (ConvertTo-Json @{id=$base.id;onglet=$Onglet.id;nombre=10} -Compress)
        $r.StatusCode | Should -Be 400
        $r.Texte | Should -Match 'Aucune suite à lire'
    }
    function Get-Erreurs($Resultat) { @($Resultat.Bilan.messages | Where-Object { $_.erreur }) }

    # Seconde connexion au délai d’attente court : son écriture échoue vite tant qu’un verrou de lecture la bloque.
    function New-Temoin {
        $t = [PsSqlite.Session]::new($chemin,$false,$false)
        $temoins.Add($t)
        $null = $t.Executer('PRAGMA busy_timeout=50',$null,$null,1)
        $t
    }
    function Test-Ecriture($Temoin) {
        try {
            $null = $Temoin.Executer('INSERT INTO temoin DEFAULT VALUES',$null,$null,1)
            return $true
        } catch {
            if ($_.Exception.Message -match 'locked') { return $false }
            throw
        }
    }

    function Send-Suite($Client,$Route,$Objet=@{},$Statut=200) {
        $json = ConvertTo-Json -InputObject $Objet -Compress
        $corps = [Net.Http.StringContent]::new($json,[Text.Encoding]::UTF8,'application/json')
        try {
            $r = $Client.PostAsync("api/$Route",$corps).GetAwaiter().GetResult()
            try {
                $texte = $r.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                [int]$r.StatusCode | Should -Be $Statut -Because $texte
                return ($texte | ConvertFrom-Json)
            } finally { $r.Dispose() }
        } finally { $corps.Dispose() }
    }
    # Renvoie le bilan d’un flux NDJSON reçu par HTTP.
    function Send-Flux($Client,$Route,$Objet) {
        $json = ConvertTo-Json -InputObject $Objet -Compress
        $corps = [Net.Http.StringContent]::new($json,[Text.Encoding]::UTF8,'application/json')
        try {
            $r = $Client.PostAsync("api/$Route",$corps).GetAwaiter().GetResult()
            try {
                $texte = $r.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                [int]$r.StatusCode | Should -Be 200 -Because $texte
                $r.Content.Headers.ContentType.MediaType | Should -Be 'application/x-ndjson'
                $bilan = $texte.Trim().Split([char]10)[-1] | ConvertFrom-Json
                $null -ne $bilan.messages | Should -BeTrue
                return $bilan
            } finally { $r.Dispose() }
        } finally { $corps.Dispose() }
    }
}

Describe "Suite d’un résultat plafonné dans la fenêtre SQL (F-101)" {
    BeforeEach {
        [PsSqlite.Connexion]::DelaiCurseurMs = $delaiInitial
        $etat = New-PsSqliteEtat $portSuite $false $racine $fichiers
        $chemin = Join-Path $TestDrive (([guid]::NewGuid().ToString('N'))+'.sqlite')
        $base = Invoke-PsSqliteJson $etat /api/creer @{chemin=$chemin}
        $a = Ouvrir-Onglet
        $temoins = [Collections.Generic.List[object]]::new()
        $preparation = Invoke-Execution @'
CREATE TABLE temoin(id INTEGER PRIMARY KEY);
CREATE TABLE t(id INTEGER PRIMARY KEY, texte TEXT, reel REAL, octets BLOB, grand INTEGER);
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<2345)
INSERT INTO t SELECT i, CASE WHEN i%7=0 THEN NULL ELSE 'ligne '||i||' été € 😀' END, i/3.0,
  CASE WHEN i%5=0 THEN randomblob(1+i%4) END, 9007199254740993+i FROM n;
'@
        (Get-Erreurs $preparation).Count | Should -Be 0
    }
    AfterEach {
        [PsSqlite.Connexion]::DelaiCurseurMs = $delaiInitial
        foreach ($t in $temoins) { $t.Dispose() }
        foreach ($session in $etat.Sessions.Values) { $session.Dispose() }
        $etat.Arret.Dispose()
    }

    It "lit la suite par paquets jusqu’à la fin sans perdre ni doubler de ligne" {
        $sql = 'SELECT id, texte, reel, octets, grand FROM t WHERE id % 3 <> 1 ORDER BY reel DESC'
        $complete = Invoke-Execution $sql
        $attendu = $complete.Jeux[0]
        $attendu.Count | Should -Be 1563
        $complete.Bilan.jeux[0].plafondAtteint | Should -BeFalse
        $complete.Bilan.curseur | Should -BeNullOrEmpty

        $r = Invoke-Execution $sql 250
        $r.Bilan.jeux[0].nombre | Should -Be 250
        $r.Bilan.jeux[0].plafondAtteint | Should -BeTrue
        $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
        $r.Bilan.curseur.jeu | Should -Be 0
        $r.Bilan.curseur.lignes | Should -Be 250
        $r.Bilan.curseur.delaiMs | Should -BeGreaterThan 0
        $r.Bilan.transaction | Should -BeFalse
        (Get-Etat).curseur.lignes | Should -Be 250
        $lues = [Collections.Generic.List[object]]::new()
        $lues.AddRange($r.Jeux[0])
        $tailles = 1, 777, 250, 100000
        $appels = 0
        do {
            $n = $tailles[$appels++ % $tailles.Count]
            $s = Invoke-Suite $n
            (Get-Erreurs $s).Count | Should -Be 0
            # Affectation directe : la sortie d’un if déroulerait une liste d’une seule ligne.
            $recues = [Collections.Generic.List[object]]::new()
            if ($s.Jeux.ContainsKey(0)) { $recues = $s.Jeux[0] }
            @($s.Jeux.Keys | Where-Object { $_ -ne 0 }).Count | Should -Be 0
            $s.Bilan.suite.jeu | Should -Be 0
            $s.Bilan.suite.lues | Should -Be $recues.Count
            $recues.Count | Should -BeLessOrEqual $n
            $lues.AddRange($recues)
            $s.Bilan.suite.nombre | Should -Be $lues.Count
            if ($s.Bilan.suite.reste) {
                $recues.Count | Should -Be $n
                $s.Bilan.curseur.lignes | Should -Be $lues.Count
            }
        } while ($s.Bilan.suite.reste -and $appels -lt 50)
        $appels | Should -Be 4
        $s.Bilan.suite.reste | Should -BeFalse
        $s.Bilan.curseur | Should -BeNullOrEmpty
        $s.Bilan.curseurFerme | Should -Be 'fin'
        $lues.Count | Should -Be $attendu.Count
        (ConvertTo-Json -InputObject $lues.ToArray() -Compress -Depth 5) |
            Should -BeExactly (ConvertTo-Json -InputObject $attendu.ToArray() -Compress -Depth 5)
        $e = Get-Etat
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -Be 'fin'
        Assert-SansSuite
    }

    It "tout lire : enchaîne les lectures de 100 000 lignes jusqu’à la dernière" {
        $null = Invoke-Execution 'CREATE TABLE grand(i INTEGER); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<230017) INSERT INTO grand SELECT i FROM n'
        $r = Invoke-Execution 'SELECT i FROM grand' 1000
        $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
        $suivant = [long]1
        $ecarts = 0
        foreach ($l in $r.Jeux[0]) { if ([long]$l[0] -ne $suivant) { $ecarts++ }; $suivant++ }
        $appels = 0
        do {
            $s = Invoke-Suite 100000
            $appels++
            (Get-Erreurs $s).Count | Should -Be 0
            foreach ($l in $s.Jeux[0]) { if ([long]$l[0] -ne $suivant) { $ecarts++ }; $suivant++ }
        } while ($s.Bilan.suite.reste -and $appels -lt 10)
        $appels | Should -Be 3
        $ecarts | Should -Be 0
        ($suivant - 1) | Should -Be 230017
        $s.Bilan.suite.lues | Should -Be 29017
        $s.Bilan.suite.nombre | Should -Be 230017
        $s.Bilan.curseurFerme | Should -Be 'fin'
    }

    It "lit une ligne d’avance : rien n’est gardé pile au plafond et la dernière ligne ferme le curseur" {
        $temoin = New-Temoin
        $r = Invoke-Execution 'SELECT id FROM t WHERE id <= 40' 40
        $r.Jeux[0].Count | Should -Be 40
        $r.Bilan.jeux[0].plafondAtteint | Should -BeTrue
        $r.Bilan.jeux[0].suite | Should -Be 'complete'
        $r.Bilan.curseur | Should -BeNullOrEmpty
        Test-Ecriture $temoin | Should -BeTrue -Because 'un jeu complet ne garde ni curseur ni verrou'
        Assert-SansSuite
        $r = Invoke-Execution 'SELECT id FROM t WHERE id <= 40' 15
        $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
        $r.Bilan.curseur.lignes | Should -Be 15
        foreach ($n in 0, 100001, '12', 2.5, $null) {
            $corps = @{id=$base.id;onglet=$a.id}
            if ($null -ne $n) { $corps.nombre = $n }
            $refus = Invoke-PsSqliteSimulation $etat /api/modules/requete/suite (ConvertTo-Json $corps -Compress)
            $refus.StatusCode | Should -Be 400 -Because "nombre = $n"
        }
        (Invoke-PsSqliteSimulation $etat /api/modules/requete/suite (ConvertTo-Json @{id=$base.id;onglet='absent';nombre=5} -Compress)).StatusCode | Should -Be 404
        # Un refus ne touche pas au curseur.
        (Get-Etat).curseur.lignes | Should -Be 15
        $s = Invoke-Suite 10
        (@($s.Jeux[0] | ForEach-Object { $_[0] }) -join ',') | Should -Be ((16..25) -join ',')
        $s.Bilan.suite.reste | Should -BeTrue
        $s.Bilan.curseur.lignes | Should -Be 25
        Test-Ecriture $temoin | Should -BeFalse
        # Les 15 dernières lignes exactement : la ligne d’avance constate la fin, sans appel vide.
        $s = Invoke-Suite 15
        (@($s.Jeux[0] | ForEach-Object { $_[0] }) -join ',') | Should -Be ((26..40) -join ',')
        $s.Bilan.suite.lues | Should -Be 15
        $s.Bilan.suite.nombre | Should -Be 40
        $s.Bilan.suite.reste | Should -BeFalse
        $s.Bilan.curseur | Should -BeNullOrEmpty
        $s.Bilan.curseurFerme | Should -Be 'fin'
        Test-Ecriture $temoin | Should -BeTrue
        Assert-SansSuite
    }

    It "garde le curseur pendant un plan estimé et le ferme après un Arrêter reçu pendant un autre travail" {
        $temoin = New-Temoin
        $null = Invoke-Execution 'SELECT id FROM t' 10
        $p = Invoke-PsSqliteJson $etat /api/modules/requete/plan @{id=$base.id;onglet=$a.id;sql='SELECT * FROM t WHERE id > 5 ORDER BY texte'}
        $p.instructions.Count | Should -Be 1
        $p.instructions[0].erreur | Should -BeNullOrEmpty
        (Get-Etat).curseur.lignes | Should -Be 10
        Test-Ecriture $temoin | Should -BeFalse
        $s = Invoke-Suite 10
        (@($s.Jeux[0] | ForEach-Object { $_[0] }) -join ',') | Should -Be ((11..20) -join ',')
        $s.Bilan.suite.reste | Should -BeTrue
        # Plan d’environ une seconde : un Arrêter le vise pendant que le curseur reste ouvert.
        $jointure = 'SELECT * FROM t AS t0' + ((1..9 | ForEach-Object { " JOIN t AS t$_ ON t$_.reel = t$($_-1).grand" }) -join '') + ' WHERE t0.texte = 1;'
        $plan = ConvertTo-Json @{id=$base.id;onglet=$a.id;sql=((1..1000 | ForEach-Object { $jointure }) -join "`n")} -Compress
        $ctx = New-PsSqliteSimulation $etat /api/modules/requete/plan $plan
        $ps = [PowerShell]::Create()
        try {
            $null = $ps.AddScript($requete).AddArgument($ctx).AddArgument($etat)
            $travail = $ps.BeginInvoke()
            $interrompu = $false
            while (!$interrompu -and !$travail.IsCompleted) {
                $interrompu = (Invoke-PsSqliteJson $etat /api/modules/requete/interrompre @{id=$base.id;onglet=$a.id}).interrompu
            }
            $interrompu | Should -BeTrue -Because 'le plan doit encore tourner'
            $travail.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
            $null = $ps.EndInvoke($travail)
        } finally { $ps.Dispose() }
        $ctx.Response.StatusCode | Should -Be 400
        ([Text.Encoding]::UTF8.GetString($ctx.Response.OutputStream.ToArray()) | ConvertFrom-Json).code | Should -Be 9
        $e = Get-Etat
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -Be 'interruption'
        Test-Ecriture $temoin | Should -BeTrue
        Assert-SansSuite
        # Le drapeau d’interruption de SQLite est retombé : la connexion sert de nouveau.
        $p = Invoke-PsSqliteJson $etat /api/modules/requete/plan @{id=$base.id;onglet=$a.id;sql='SELECT * FROM t'}
        $p.instructions[0].erreur | Should -BeNullOrEmpty
        (Invoke-Execution 'SELECT id FROM t' 5).Bilan.jeux[0].suite | Should -Be 'ouverte'
        (@((Invoke-Suite 3).Jeux[0] | ForEach-Object { $_[0] }) -join ',') | Should -Be '6,7,8'
    }

    It "ferme le curseur quand l’envoi d’une exécution ou d’une suite vers le client est coupé" {
        $temoin = New-Temoin
        $onglet = $etat.Sessions[$base.id].TrouverRequete($a.id)
        # Le bilan, qui seul contient « messages », ne part pas : toutes les lignes sont pourtant écrites.
        $flux = [FluxCoupeF101]::new('"messages":')
        { $onglet.DiffuserRequete('SELECT id FROM t',0,0,$false,10,$flux) } | Should -Throw
        $paquets = @([Text.Encoding]::UTF8.GetString($flux.ToArray()).Split([char]10) | Where-Object { $_ } | ConvertFrom-Json)
        @($paquets | ForEach-Object { $_.lignes }).Count | Should -Be 10
        $e = Get-Etat
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -Be 'erreur'
        Test-Ecriture $temoin | Should -BeTrue
        Assert-SansSuite
        # Même chose pour une lecture de suite : le client n’apprendrait pas où reprendre.
        $null = Invoke-Execution 'SELECT id FROM t' 10
        $flux = [FluxCoupeF101]::new('"messages":')
        { $onglet.DiffuserSuite(5,$flux) } | Should -Throw
        $e = Get-Etat
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -Be 'erreur'
        Test-Ecriture $temoin | Should -BeTrue
        # Coupure dès le premier paquet : la lecture est interrompue ou déjà finie, le curseur se ferme.
        $null = Invoke-Execution 'SELECT id FROM t' 10
        $flux = [FluxCoupeF101]::new('"lignes":')
        { $onglet.DiffuserSuite(2000,$flux) } | Should -Throw
        $e = Get-Etat
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -BeIn 'interruption','erreur'
        Test-Ecriture $temoin | Should -BeTrue
        # Un envoi complet laisse le curseur ouvert.
        $null = Invoke-Execution 'SELECT id FROM t' 10
        $flux = [IO.MemoryStream]::new()
        $onglet.DiffuserSuite(5,$flux)
        (Get-Etat).curseur.lignes | Should -Be 15
    }

    It "ferme le curseur avant toute exécution de l’onglet, BEGIN, COMMIT et ROLLBACK compris" {
        $temoin = New-Temoin
        foreach ($commande in 'SELECT 1', 'BEGIN', 'COMMIT', 'ROLLBACK') {
            if ($commande -in 'COMMIT','ROLLBACK') { $null = Invoke-Execution 'BEGIN' 1 }
            $r = Invoke-Execution 'SELECT id, texte FROM t' 10
            $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
            Test-Ecriture $temoin | Should -BeFalse -Because 'le curseur garde un verrou de lecture'
            # Plafond non atteint : l’exécution suivante ne garde pas elle-même de curseur.
            $c = Invoke-Execution $commande 10
            (Get-Erreurs $c).Count | Should -Be 0 -Because $commande
            $c.Bilan.curseur | Should -BeNullOrEmpty
            (Get-Etat).curseurFerme | Should -Be 'execution'
            Assert-SansSuite
            if ($commande -eq 'BEGIN') {
                $c.Bilan.transaction | Should -BeTrue
                $null = Invoke-Execution 'ROLLBACK' 1
            }
            Test-Ecriture $temoin | Should -BeTrue -Because "le verrou est relâché après $commande"
        }
    }

    It "ferme le curseur à la fermeture de l’onglet puis de la base et relâche le verrou" {
        $temoin = New-Temoin
        $null = Invoke-Execution 'SELECT id FROM t' 10
        Test-Ecriture $temoin | Should -BeFalse
        $null = Invoke-PsSqliteJson $etat /api/modules/requete/fermer @{id=$base.id;onglet=$a.id}
        Test-Ecriture $temoin | Should -BeTrue
        $a = Ouvrir-Onglet
        $b = Ouvrir-Onglet
        (Invoke-Execution 'SELECT id FROM t' 10).Bilan.jeux[0].suite | Should -Be 'ouverte'
        (Invoke-Execution 'SELECT texte FROM t' 10 $b).Bilan.jeux[0].suite | Should -Be 'ouverte'
        Test-Ecriture $temoin | Should -BeFalse
        $null = Invoke-PsSqliteJson $etat /api/fermer @{id=$base.id}
        Test-Ecriture $temoin | Should -BeTrue
    }

    It 'ferme le curseur sur demande et le signale' {
        $temoin = New-Temoin
        $null = Invoke-Execution 'SELECT id FROM t' 10
        (Get-Etat).curseur.lignes | Should -Be 10
        $f = Invoke-PsSqliteJson $etat /api/modules/requete/fermer-curseur @{id=$base.id;onglet=$a.id}
        $f.ferme | Should -BeTrue
        $f.curseur | Should -BeNullOrEmpty
        $f.curseurFerme | Should -Be 'demande'
        $f.transaction | Should -BeFalse
        Test-Ecriture $temoin | Should -BeTrue
        (Invoke-PsSqliteJson $etat /api/modules/requete/fermer-curseur @{id=$base.id;onglet=$a.id}).ferme | Should -BeFalse
        Assert-SansSuite
    }

    It 'ne garde jamais ouverte une instruction qui écrit, RETURNING compris' {
        $temoin = New-Temoin
        $version = [version](Invoke-Execution 'SELECT sqlite_version()').Jeux[0][0][0]
        # RETURNING n’existe qu’à partir de SQLite 3.35 : les DLL de Windows 10 (3.23 à 3.29) le refusent.
        if ($version -ge [version]'3.35.0') {
            $valeurs = (1..30 | ForEach-Object { "($(100000+$_))" }) -join ','
            $r = Invoke-Execution "INSERT INTO temoin(id) VALUES $valeurs RETURNING id" 5
            (Get-Erreurs $r).Count | Should -Be 0
            $r.Jeux[0].Count | Should -Be 5
            $r.Bilan.jeux[0].plafondAtteint | Should -BeTrue
            $r.Bilan.jeux[0].suite | Should -Be 'ecriture'
            $r.Bilan.curseur | Should -BeNullOrEmpty
            Assert-SansSuite
            (Invoke-Execution 'SELECT count(*) FROM temoin WHERE id BETWEEN 100001 AND 100030').Jeux[0][0][0] | Should -Be 30
            Test-Ecriture $temoin | Should -BeTrue
            $r = Invoke-Execution 'UPDATE t SET reel = reel + 1 WHERE id <= 20 RETURNING id, reel' 3
            $r.Bilan.jeux[0].suite | Should -Be 'ecriture'
            $r.Bilan.curseur | Should -BeNullOrEmpty
            (Invoke-Execution 'SELECT count(*) FROM t WHERE id <= 20 AND reel = id/3.0 + 1').Jeux[0][0][0] | Should -Be 20
            $r = Invoke-Execution 'DELETE FROM temoin WHERE id > 100000 RETURNING id' 2
            $r.Bilan.jeux[0].suite | Should -Be 'ecriture'
            (Invoke-Execution 'SELECT count(*) FROM temoin WHERE id > 100000').Jeux[0][0][0] | Should -Be 0
        }
        # Un SELECT qui n’atteint pas son plafond ne garde rien non plus.
        $r = Invoke-Execution 'SELECT id FROM t WHERE id <= 3' 10
        $r.Bilan.jeux[0].plafondAtteint | Should -BeFalse
        $r.Bilan.jeux[0].suite | Should -BeNullOrEmpty
        $r.Bilan.curseur | Should -BeNullOrEmpty
        Test-Ecriture $temoin | Should -BeTrue
    }

    It "finalise un jeu plafonné suivi d’autres instructions et le signale" {
        $temoin = New-Temoin
        $r = Invoke-Execution 'SELECT id FROM t; INSERT INTO temoin DEFAULT VALUES; SELECT 7 AS sept' 10
        (Get-Erreurs $r).Count | Should -Be 0
        $r.Bilan.jeux[0].plafondAtteint | Should -BeTrue
        $r.Bilan.jeux[0].suite | Should -Be 'nonFinal'
        $r.Bilan.jeux[1].suite | Should -BeNullOrEmpty
        $r.Bilan.curseur | Should -BeNullOrEmpty
        Test-Ecriture $temoin | Should -BeTrue
        (Invoke-Execution 'SELECT count(*) FROM temoin').Jeux[0][0][0] | Should -Be 2
        $r = Invoke-Execution 'SELECT id FROM t; SELECT texte FROM t' 10
        $r.Bilan.jeux[0].suite | Should -Be 'nonFinal'
        $r.Bilan.jeux[1].suite | Should -Be 'ouverte'
        $r.Bilan.curseur.jeu | Should -Be 1
        $s = Invoke-Suite 3
        $s.Jeux.Count | Should -Be 1
        $s.Jeux.ContainsKey(1) | Should -BeTrue
        $s.Jeux[1][0][0] | Should -BeExactly 'ligne 11 été € 😀'
        $s.Jeux[1][2][0] | Should -BeExactly 'ligne 13 été € 😀'
        # Blancs, commentaires et points-virgules après la dernière instruction n’empêchent pas la suite.
        $r = Invoke-Execution "SELECT id FROM t ; ;`n-- fin`n/* bloc */ ;`n/* non fermé" 10
        $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
        $r = Invoke-Execution "SELECT id FROM t; /* suite */ SELECT 2" 10
        $r.Bilan.jeux[0].suite | Should -Be 'nonFinal'
        $r.Bilan.curseur | Should -BeNullOrEmpty
    }

    It 'lit la suite dans une transaction ouverte et laisse COMMIT valider' {
        $temoin = New-Temoin
        $r = Invoke-Execution 'BEGIN; INSERT INTO temoin(id) VALUES (1),(2),(3),(4),(5); SELECT id FROM temoin' 2
        $r.Bilan.transaction | Should -BeTrue
        $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
        $s = Invoke-Suite 2
        (@($s.Jeux[0] | ForEach-Object { $_[0] }) -join ',') | Should -Be '3,4'
        $s.Bilan.transaction | Should -BeTrue
        $s.Bilan.suite.reste | Should -BeTrue
        Test-Ecriture $temoin | Should -BeFalse
        $c = Invoke-Execution 'COMMIT' 1
        (Get-Erreurs $c).Count | Should -Be 0
        $c.Bilan.transaction | Should -BeFalse
        $c.Bilan.curseur | Should -BeNullOrEmpty
        (Get-Etat).curseurFerme | Should -Be 'execution'
        ($temoin.Executer('SELECT count(*) FROM temoin',$null,$null,1) | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 5
        Test-Ecriture $temoin | Should -BeTrue

        # SQLite accepte lui-même COMMIT pendant une lecture en cours sur la même connexion.
        $connexion = [PsSqlite.Connexion]::new($chemin,$false,$false)
        try {
            $null = $connexion.Lire('BEGIN')
            $null = $connexion.Lire('INSERT INTO temoin DEFAULT VALUES')
            $lecture = $connexion.Preparer('SELECT id FROM temoin ORDER BY id')
            try {
                $lecture.Avancer() | Should -BeTrue
                { $null = $connexion.Lire('COMMIT') } | Should -Not -Throw
                $lecture.Avancer() | Should -BeTrue
                $lecture.LireColonne(0) | Should -Be 2
            } finally { $lecture.Dispose() }
        } finally { $connexion.Dispose() }
        ($temoin.Executer('SELECT count(*) FROM temoin',$null,$null,1) | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 7
    }

    It 'interrompt une lecture de suite comme une exécution, ferme le curseur et réutilise la connexion' {
        $temoin = New-Temoin
        $sql = 'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n) SELECT i FROM n WHERE i % 50000 = 0'
        $r = Invoke-Execution $sql 2
        (@($r.Jeux[0] | ForEach-Object { $_[0] }) -join ',') | Should -Be '50000,100000'
        $r.Bilan.jeux[0].suite | Should -Be 'ouverte'
        $ctx = New-PsSqliteSimulation $etat /api/modules/requete/suite (ConvertTo-Json @{id=$base.id;onglet=$a.id;nombre=100000} -Compress)
        $ps = [PowerShell]::Create()
        try {
            $null = $ps.AddScript($requete).AddArgument($ctx).AddArgument($etat)
            $travail = $ps.BeginInvoke()
            $chrono = [Diagnostics.Stopwatch]::StartNew()
            while (!$ctx.Response.OutputStream.Length -and !$travail.IsCompleted -and $chrono.Elapsed.TotalSeconds -lt 10) { Start-Sleep -Milliseconds 10 }
            $travail.IsCompleted | Should -BeFalse
            (Invoke-PsSqliteJson $etat /api/modules/requete/interrompre @{id=$base.id;onglet=$a.id}).interrompu | Should -BeTrue
            $travail.AsyncWaitHandle.WaitOne(5000) | Should -BeTrue
            $null = $ps.EndInvoke($travail)
        } finally {
            $null = $etat.Sessions[$base.id].TrouverRequete($a.id).Interrompre()
            $ps.Dispose()
        }
        $ctx.Response.Texte = [Text.Encoding]::UTF8.GetString($ctx.Response.OutputStream.ToArray())
        $s = ConvertFrom-Flux $ctx.Response
        $valeurs = @($s.Jeux[0] | ForEach-Object { [long]$_[0] })
        $valeurs.Count | Should -BeGreaterThan 0
        $ecarts = 0
        for ($k = 0; $k -lt $valeurs.Count; $k++) { if ($valeurs[$k] -ne 150000 + 50000 * $k) { $ecarts++ } }
        $ecarts | Should -Be 0
        $s.Bilan.messages.Count | Should -Be 1
        $s.Bilan.messages[0].suite | Should -BeTrue
        $s.Bilan.messages[0].code | Should -Be 9
        $s.Bilan.messages[0].lues | Should -Be $valeurs.Count
        $s.Bilan.suite.lues | Should -Be $valeurs.Count
        $s.Bilan.suite.reste | Should -BeFalse
        $s.Bilan.curseur | Should -BeNullOrEmpty
        (Get-Etat).curseurFerme | Should -Be 'interruption'
        Test-Ecriture $temoin | Should -BeTrue
        Assert-SansSuite
        (Invoke-Execution 'SELECT 42').Jeux[0][0][0] | Should -Be 42
        (Invoke-Execution $sql 1).Bilan.jeux[0].suite | Should -Be 'ouverte'
        (Invoke-Suite 1).Jeux[0][0][0] | Should -Be 100000
    }

    It "ferme le curseur après le délai d’inactivité, relancé par chaque lecture mais pas par l’état" {
        $temoin = New-Temoin
        [PsSqlite.Connexion]::DelaiCurseurMs = 2000
        $r = Invoke-Execution 'SELECT id FROM t' 10
        $r.Bilan.curseur.delaiMs | Should -BeLessOrEqual 2000
        Start-Sleep -Milliseconds 1200
        $s = Invoke-Suite 10
        $s.Bilan.suite.reste | Should -BeTrue
        $s.Bilan.curseur.delaiMs | Should -BeGreaterThan 1500
        $chrono = [Diagnostics.Stopwatch]::StartNew()
        Start-Sleep -Milliseconds 1200
        # 2,4 s après l’exécution, mais 1,2 s seulement après la dernière lecture.
        (Get-Etat).curseur.lignes | Should -Be 20
        do {
            Start-Sleep -Milliseconds 100
            $e = Get-Etat
        } while ($e.curseur -and $chrono.ElapsedMilliseconds -lt 10000)
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -Be 'delai'
        $chrono.ElapsedMilliseconds | Should -BeGreaterOrEqual 1800
        $chrono.ElapsedMilliseconds | Should -BeLessThan 6000
        Test-Ecriture $temoin | Should -BeTrue
        Assert-SansSuite
        # Sans aucune demande à l’onglet, son thread relâche seul le verrou à l’échéance.
        $null = Invoke-Execution 'SELECT id FROM t' 10
        Test-Ecriture $temoin | Should -BeFalse
        Start-Sleep -Milliseconds 2600
        Test-Ecriture $temoin | Should -BeTrue
        (Get-Etat).curseurFerme | Should -Be 'delai'
        { [PsSqlite.Connexion]::DelaiCurseurMs = 0 } | Should -Throw
        [PsSqlite.Connexion]::DelaiCurseurMs | Should -Be 2000
    }

    It "constate l’échéance avant une demande arrivée pendant un long travail de l’onglet" {
        $temoin = New-Temoin
        # Plan d’environ une seconde sur ce poste : 370 jointures de 63 tables indexées, environ 880 000
        # caractères, sous la limite de 1 Mio du corps JSON. Le plan ne touche pas au curseur.
        $null = Invoke-Execution 'CREATE INDEX t_reel ON t(reel); CREATE INDEX t_grand ON t(grand); CREATE INDEX t_reel_grand ON t(reel, grand); CREATE INDEX t_grand_reel ON t(grand, reel); CREATE INDEX t_texte ON t(texte, reel)'
        $jointure = 'SELECT * FROM t AS t0' + ((1..62 | ForEach-Object { " JOIN t AS t$_ ON t$_.reel = t$($_-1).grand" }) -join '') + ' WHERE t0.texte = 1;'
        $ctxPlan = New-PsSqliteSimulation $etat /api/modules/requete/plan (ConvertTo-Json @{id=$base.id;onglet=$a.id;sql=((1..370 | ForEach-Object { $jointure }) -join "`n")} -Compress)
        $ctxEtat = New-PsSqliteSimulation $etat /api/modules/requete/etat (ConvertTo-Json @{id=$base.id;onglet=$a.id} -Compress)
        # Nombre de travaux en file ou en cours sur le thread de l’onglet.
        $onglet = $etat.Sessions[$base.id].TrouverRequete($a.id)
        $travaux = [PsSqlite.Session].GetField('travaux',[Reflection.BindingFlags]'NonPublic,Instance')
        $psPlan = [PowerShell]::Create()
        $psEtat = [PowerShell]::Create()
        try {
            # Runspace de l’état ouvert d’avance : sa demande part aussitôt, pendant le plan.
            $null = $psEtat.AddScript('$null').Invoke()
            $psEtat.Commands.Clear()
            $null = $psEtat.AddScript($requete).AddArgument($ctxEtat).AddArgument($etat)
            $null = $psPlan.AddScript($requete).AddArgument($ctxPlan).AddArgument($etat)
            # Curseur gardé avec le délai normal de 10 minutes.
            (Invoke-Execution 'SELECT id FROM t' 10).Bilan.jeux[0].suite | Should -Be 'ouverte'
            $travailPlan = $psPlan.BeginInvoke()
            while ($travaux.GetValue($onglet) -lt 1 -and !$travailPlan.IsCompleted) { Start-Sleep -Milliseconds 1 }
            # L’échéance passe pendant le plan : pendant un travail, le thread ne surveille pas le délai.
            [PsSqlite.Connexion]::DelaiCurseurMs = 1
            $travailEtat = $psEtat.BeginInvoke()
            $file = 0
            while ($file -lt 2 -and !$travailEtat.IsCompleted -and !$travailPlan.IsCompleted) { $file = [int]$travaux.GetValue($onglet) }
            $file | Should -Be 2 -Because "la demande d’état doit attendre derrière le plan en cours"
            $travailPlan.AsyncWaitHandle.WaitOne(60000) | Should -BeTrue
            $travailEtat.AsyncWaitHandle.WaitOne(60000) | Should -BeTrue
            $null = $psPlan.EndInvoke($travailPlan)
            $null = $psEtat.EndInvoke($travailEtat)
        } finally {
            $psPlan.Dispose()
            $psEtat.Dispose()
        }
        $ctxPlan.Response.StatusCode | Should -Be 200
        $ctxEtat.Response.StatusCode | Should -Be 200
        $e = [Text.Encoding]::UTF8.GetString($ctxEtat.Response.OutputStream.ToArray()) | ConvertFrom-Json
        $e.curseur | Should -BeNullOrEmpty
        $e.curseurFerme | Should -Be 'delai'
        Test-Ecriture $temoin | Should -BeTrue
        Assert-SansSuite
    }
}

Describe 'Curseur de suite et arrêt du serveur sur HTTP local' {
    BeforeEach {
        if (![Net.HttpListener]::IsSupported) {
            Set-ItResult -Skipped -Because 'HttpListener indisponible sur cet hôte'
        }
    }

    It "ferme le curseur avant le point de contrôle WAL de l’arrêt et relâche la base" {
        $serveur = $temoin = $apres = $null
        $gestion = [Net.Http.HttpClientHandler]::new()
        $gestion.UseProxy = $false
        $http = [Net.Http.HttpClient]::new($gestion)
        $http.BaseAddress = [uri]"http://localhost:$portSuite/"
        $http.Timeout = [TimeSpan]::FromSeconds(15)
        try {
            $serveur = Start-PsSqliteEssai -Port $portSuite -Script $dist -Base '' -DossierTemporaire $TestDrive
            $null = $http.GetStringAsync($serveur.Lien).GetAwaiter().GetResult()
            $chemin = Join-Path $TestDrive 'arret-suite.sqlite'
            $base = Send-Suite $http creer @{chemin=$chemin}
            $null = Send-Suite $http executer @{id=$base.id;sql='PRAGMA journal_mode=WAL; CREATE TABLE t(x); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<3000) INSERT INTO t SELECT i FROM n'}
            # Une seconde connexion empêche le nettoyage implicite du dernier close.
            $temoin = [PsSqlite.Session]::new($chemin,$false,$false)
            $null = $temoin.Executer('PRAGMA busy_timeout=50',$null,$null,1)
            $q = Send-Suite $http modules/requete/ouvrir @{id=$base.id}
            $bilan = Send-Flux $http modules/requete/executer @{id=$base.id;onglet=$q.id;sql='SELECT x FROM t';plafond=100;flux=$true}
            $bilan.jeux[0].suite | Should -Be 'ouverte'
            $bilan = Send-Flux $http modules/requete/suite @{id=$base.id;onglet=$q.id;nombre=100}
            $bilan.suite.nombre | Should -Be 200
            $bilan.suite.reste | Should -BeTrue
            (Get-Item -LiteralPath "$chemin-wal").Length | Should -BeGreaterThan 0
            # Le curseur retient le point de contrôle TRUNCATE d’une autre connexion.
            ($temoin.Executer('PRAGMA wal_checkpoint(TRUNCATE)',$null,$null,1) | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 1
            $null = Send-Suite $http arret
            $serveur.Fin.AsyncWaitHandle.WaitOne(15000) | Should -BeTrue
            $serveur.PS.InvocationStateInfo.State.ToString() | Should -Be 'Completed'
            (Get-Item -LiteralPath "$chemin-wal").Length | Should -Be 0
            $apres = [PsSqlite.Session]::new($chemin,$false,$false)
            $null = $apres.Executer('PRAGMA busy_timeout=50',$null,$null,1)
            ($apres.Executer('INSERT INTO t VALUES (0)',$null,$null,1) | ConvertFrom-Json).modifications | Should -Be 1
        } finally {
            $http.Dispose()
            if ($temoin) { $temoin.Dispose() }
            if ($apres) { $apres.Dispose() }
            Stop-PsSqliteEssai $serveur
        }
    }
}
