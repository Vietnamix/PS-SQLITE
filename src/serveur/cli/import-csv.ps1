param(
    [string]$ImportCsv,
    [string]$Table,
    [ValidateSet('Creer','Ajouter')][string]$Mode='Creer',
    [string]$Separateur='Auto',
    [string]$Encodage='Auto',
    [switch]$SansEntete,
    [switch]$VirguleDecimale,
    [ValidateSet('Virgule','Point',',','.')][string]$SeparateurDecimal,
    [ValidateSet('ToutImporter','Arreter','Ignorer','Remplacer')][string]$Conflit='ToutImporter',
    [switch]$ViderAvant,
    [switch]$DatesFrancaises,
    [switch]$ChaineVide,
    [switch]$NormaliserNoms,
    [switch]$RetirerAccents,
    [switch]$StrictCsv,
    [switch]$AvecId,
    [ValidateRange(1,32766)][int]$ColonneCle,
    [switch]$RemplacerTable,
    [string]$NomsCsv,
    [string]$TypesCsv,
    [string]$CorrespondanceCsv,
    [string]$FichierRejets
)
if ($ImportCsv -eq '?') {
    @'
Import CSV
    -Base <base.sqlite> -ImportCsv <fichier.csv> -Table <nom> [-Mode Creer|Ajouter]

    -Separateur <Auto|;|,|Tabulation|barre verticale|autre caractère>
        Détection automatique par défaut. Entourez de guillemets le caractère donné.
    -SeparateurDecimal <Virgule|Point>
        Virgule par défaut, le point reste accepté. Point accepte uniquement le point.
        Si la virgule sépare aussi les champs, écrivez par exemple "12,34".
        -VirguleDecimale et -VirguleDecimale:$false sont aussi acceptés.
    -SansEntete
        Nomme les colonnes colonne_1, colonne_2, etc.
    -NormaliserNoms
        Normalise les noms de colonnes à créer. Par défaut, les noms de l’en-tête sont conservés.
        -RetirerAccents normalise les noms et retire leurs accents.
    -Conflit <ToutImporter|Arreter|Ignorer|Remplacer>
        ToutImporter conserve les doublons acceptés par la table et poursuit après un rejet.
        Arreter annule tout au premier rejet. Ignorer et Remplacer utilisent les politiques de SQLite.
    -FichierRejets <chemin.csv>
        Enregistre les lignes rejetées dans un nouveau fichier.

    Autres options : -Encodage, -DatesFrancaises, -ChaineVide, -StrictCsv, -AvecId,
    -ColonneCle, -RemplacerTable, -ViderAvant, -NomsCsv, -TypesCsv, -CorrespondanceCsv.
'@
    return
}
if ([string]::IsNullOrWhiteSpace($Base) -or [string]::IsNullOrWhiteSpace($ImportCsv) -or
    [string]::IsNullOrWhiteSpace($Table)) {
    throw "Indiquez -Base, -ImportCsv et -Table. Pour l’aide, utilisez -ImportCsv '?'."
}
if ($LectureSeule) { throw "L’import exige une base ouverte en écriture." }

$options = @{
    table=$Table; mode=$Mode; separateur=$Separateur; encodage=$Encodage
    sansEntete=[bool]$SansEntete; conflit=$Conflit; viderAvant=[bool]$ViderAvant
    datesFrancaises=[bool]$DatesFrancaises; chaineVide=[bool]$ChaineVide
    normaliserNoms=[bool]$NormaliserNoms; retirerAccents=[bool]$RetirerAccents; strict=[bool]$StrictCsv
    avecId=[bool]$AvecId; colonneCle=$ColonneCle; remplacerTable=[bool]$RemplacerTable
}
if ($PSBoundParameters.ContainsKey('VirguleDecimale')) { $options.virguleDecimale = [bool]$VirguleDecimale }
if ($PSBoundParameters.ContainsKey('SeparateurDecimal')) { $options.separateurDecimal = $SeparateurDecimal }
foreach ($paire in @{ noms=$NomsCsv; types=$TypesCsv; correspondance=$CorrespondanceCsv }.GetEnumerator()) {
    if (!$paire.Value) { continue }
    # Envelopper le tableau pour conserver un tableau vide ou à un seul élément en PowerShell 5.1.
    $lu = ConvertFrom-Json ('{"liste":' + $paire.Value + '}')
    if ($lu.liste -isnot [array]) { throw 'Attendu : un tableau JSON de chaînes ou de valeurs nulles.' }
    $options[$paire.Key] = $lu.liste
}
$baseLocale = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
$sourceLocale = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ImportCsv)
$racineRejets = if ($DossierTemporaire) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DossierTemporaire)
} else { [IO.Path]::GetTempPath() }
$sessionCsv = [PsSqlite.Session]::new($baseLocale,$false,$false)
try {
    $destinationRejets = if ($FichierRejets) {
        $cheminRejets = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FichierRejets)
        if (![IO.Directory]::Exists([IO.Path]::GetDirectoryName($cheminRejets))) { throw 'Dossier des rejets introuvable.' }
        if ([IO.File]::Exists($cheminRejets) -or [IO.Directory]::Exists($cheminRejets)) { throw 'Le chemin des rejets existe déjà.' }
        $cheminRejets
    }
    $travail = $sessionCsv.DemarrerImportCsv($sourceLocale,$null,$options,$racineRejets)
    do {
        $bilan = $travail.Bilan()
        if ($bilan.etat -in 'attente','analyse','import') { Start-Sleep -Milliseconds 100 }
    } while ($bilan.etat -in 'attente','analyse','import')
    'Import CSV | Lues : {0} | Insérées : {1} | Ignorées : {2} | Rejetées : {3} | Durée : {4} ms' -f
        $bilan.lues,$bilan.inserees,$bilan.ignorees,$bilan.rejetees,$bilan.dureeMs
    if ($destinationRejets -and $bilan.rejets) {
        $lireRejets = $travail.OuvrirRejets()
        try {
            $ecrireRejets = [IO.File]::Open($destinationRejets,[IO.FileMode]::CreateNew)
            try { $lireRejets.CopyTo($ecrireRejets) } finally { $ecrireRejets.Dispose() }
        } finally { $lireRejets.Dispose() }
        "Rejets enregistrés dans $destinationRejets"
    }
    if ($bilan.etat -ne 'termine') { throw $bilan.erreur }
} finally { $sessionCsv.Dispose() }
