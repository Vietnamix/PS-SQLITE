Register-PsSqliteRoute POST '/api/modules/sauvegarde/lancer' {
    $baseSauvegarde = $null
    if (!$Etat.Sessions.TryGetValue([string]$corps.id,[ref]$baseSauvegarde)) {
        Write-PsSqliteErreur 404 'Base introuvable.'
        return
    }
    if ($corps.chemin -isnot [string]) { throw 'Chemin de destination attendu.' }
    foreach ($champ in 'compresser','verifier','remplacer') {
        if ($null -ne $corps.$champ -and $corps.$champ -isnot [bool]) { throw "Booléen attendu pour $champ." }
    }
    $travail = $corps.travail
    if ($travail -isnot [string] -or $travail -cnotmatch '^[0-9a-f]{16,64}$') { throw 'Identifiant de sauvegarde invalide.' }
    $destination = Get-PsSqliteChemin $corps.chemin
    $compresser = [bool]$corps.compresser
    $extension = [IO.Path]::GetExtension($destination).ToLowerInvariant()
    if ($compresser -and $extension -ne '.zip') { throw "Une sauvegarde compressée porte l’extension .zip." }
    if (!$compresser -and $extension -notin '.sqlite','.sqlite3','.db','.db3','.bak') {
        throw 'Extension attendue : .sqlite, .sqlite3, .db, .db3 ou .bak.'
    }
    $source = $baseSauvegarde.Chemin
    foreach ($annexe in '','-wal','-shm','-journal') {
        if ([string]::Equals($destination,$source+$annexe,[StringComparison]::OrdinalIgnoreCase)) {
            throw "La destination ne peut être ni la base elle-même ni l’un de ses fichiers annexes."
        }
    }
    $dossierSauvegarde = [IO.Path]::GetDirectoryName($destination)
    if (![IO.Directory]::Exists($dossierSauvegarde)) { throw "Dossier introuvable : $dossierSauvegarde" }
    if ([IO.Directory]::Exists($destination)) { throw 'La destination désigne un dossier.' }
    if ([IO.File]::Exists($destination) -and !$corps.remplacer) {
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{confirmer=$true; chemin=$destination}))
        return
    }

    # Fichiers de travail cachés dans le dossier de destination : le renommage final reste sur le volume.
    $temporaire = [IO.Path]::Combine($dossierSauvegarde,'.'+[IO.Path]::GetFileName($destination)+'.'+$travail+'.partiel')
    $archive = $temporaire+'.zip'
    $chronoSauvegarde = [Diagnostics.Stopwatch]::StartNew()
    $rep.StatusCode = 200
    $rep.ContentType = 'application/x-ndjson; charset=utf-8'
    $rep.SendChunked = $true
    $flux = $rep.OutputStream
    try {
        $bilan = [PsSqlite.Sauvegarde]::Copier($source,$temporaire,$travail,$flux,[bool]$corps.verifier)
        $produit = $temporaire
        if ($compresser) {
            [PsSqlite.Sauvegarde]::Ecrire($flux,@{etape='compression'})
            try { Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem }
            catch { Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.ZipFile }
            $extensionSource = [IO.Path]::GetExtension($source)
            if (!$extensionSource) { $extensionSource = '.sqlite' }
            $entree = [IO.Path]::GetFileNameWithoutExtension($destination)+$extensionSource
            $zip = [IO.Compression.ZipFile]::Open($archive,[IO.Compression.ZipArchiveMode]::Create)
            try {
                $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$temporaire,$entree,[IO.Compression.CompressionLevel]::Optimal)
            } finally { $zip.Dispose() }
            $produit = $archive
        }
        if ([IO.File]::Exists($destination)) {
            if (!$corps.remplacer) { throw 'Le fichier de destination est apparu pendant la sauvegarde.' }
            [IO.File]::Delete($destination)
        }
        [IO.File]::Move($produit,$destination)
        $fin = @{
            fin=$true; messages=@(); chemin=$destination; octets=([IO.FileInfo]::new($destination)).Length
            pages=$bilan.pages; taillePage=$bilan.taillePage; compresse=$compresser; dureeMs=$chronoSauvegarde.ElapsedMilliseconds
        }
        if ($bilan.ContainsKey('verification')) { $fin.verification = $bilan.verification }
        [PsSqlite.Sauvegarde]::Ecrire($flux,$fin)
    } catch {
        # Le paquet final porte « messages », comme le bilan d’une requête : le client le reconnaît ainsi.
        $e = $_.Exception.GetBaseException()
        $interrompue = $e -is [OperationCanceledException]
        try { [PsSqlite.Sauvegarde]::Ecrire($flux,@{messages=@(); erreur=$e.Message; interrompue=$interrompue}) } catch { }
    } finally {
        [PsSqlite.Sauvegarde]::Nettoyer($temporaire)
        [PsSqlite.Sauvegarde]::Nettoyer($archive)
    }
}

Register-PsSqliteRoute POST '/api/modules/sauvegarde/interrompre' {
    Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=[PsSqlite.Sauvegarde]::Interrompre([string]$corps.travail)}))
}
