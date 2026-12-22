# Publier PS-SQLITE sur PowerShell Gallery

Éric publie d’abord la version sur le dépôt GitHub `Vietnamix/PS-SQLITE`. À la première publication, vérifier que les liens `.PROJECTURI`, `.LICENSEURI` et `.ICONURI` sont accessibles publiquement et que `dist\PS-SQLITE.ps1` correspond à la version annoncée sur GitHub.

## Construire et contrôler

Depuis la racine du dépôt, assembler avec Windows PowerShell 5.1. Exécuter ensuite le contrôle dans Windows PowerShell 5.1 et dans PowerShell 7, avec `PowerShellGet` disponible dans chaque hôte.

```powershell
powershell.exe -NoProfile -File .\build\Assembler.ps1
if ($LASTEXITCODE -ne 0) { throw "Échec de l’assemblage." }

$script = (Resolve-Path .\dist\PS-SQLITE.ps1).ProviderPath
$info = Test-ScriptFileInfo -LiteralPath $script -ErrorAction Stop
$info | Format-List Name, Version, Guid, Description, ReleaseNotes
Get-Help $script -Full
Get-Item -LiteralPath $script | Select-Object Name, Length
Get-FileHash -LiteralPath $script -Algorithm SHA256
```

## Vérifier le nom avant le premier envoi

Ces commandes interrogent le dépôt public `PSGallery`. Chercher le nom parmi les scripts et les modules, y compris les versions préliminaires.

```powershell
Find-Script -Name PS-SQLITE -Repository PSGallery -AllVersions -AllowPrerelease
Find-Module -Name PS-SQLITE -Repository PSGallery -AllVersions -AllowPrerelease
```

Si l’une des recherches renvoie un paquet, vérifier son propriétaire sur la Gallery avant de poursuivre. Si le service répond qu’il n’existe aucun résultat aux deux recherches, le nom semble disponible. Une erreur de connexion, un paquet non répertorié ou un nom réservé peuvent empêcher de conclure.

## Publier et vérifier la version

Depuis PowerShell 7 avec `Microsoft.PowerShell.PSResourceGet`, utiliser une clé du compte d’Éric autorisée à publier `PS-SQLITE`. Reprendre `$script` et `$info` du contrôle dans la même session. Saisir la clé à l’invite masquée et la conserver hors des fichiers et des journaux.

```powershell
$cle = Read-Host 'Clé API de PowerShell Gallery' -AsSecureString
try {
    Publish-PSResource -Path $script -Repository PSGallery `
        -ApiKey ([System.Net.NetworkCredential]::new('', $cle).Password) -ErrorAction Stop
} finally {
    $cle.Dispose()
    Remove-Variable cle
}
```

Avec PowerShellGet, utiliser la même saisie de clé et remplacer la commande `Publish-PSResource` par celle-ci.

```powershell
Publish-Script -Path $script -Repository PSGallery `
    -NuGetApiKey ([System.Net.NetworkCredential]::new('', $cle).Password) -ErrorAction Stop
```

Attendre l’indexation de la version, puis vérifier sa présence et l’essayer sous le compte courant.

```powershell
$version = $info.Version.ToString()
Find-Script -Name PS-SQLITE -Repository PSGallery -RequiredVersion $version -ErrorAction Stop
Install-Script -Name PS-SQLITE -Repository PSGallery -RequiredVersion $version -Scope CurrentUser -ErrorAction Stop
$installe = Get-InstalledScript -Name PS-SQLITE -RequiredVersion $version -ErrorAction Stop
& (Join-Path $installe.InstalledLocation 'PS-SQLITE.ps1') -APropos
```

## Publier une version suivante

1. Augmenter `Version` dans `src\interop\Produit.cs` et actualiser la date. Conserver `GuidPublication` et le nom `PS-SQLITE.ps1`.
2. Ajouter la nouvelle version aux `Nouveautes` et à l’`Historique` dans `src\aide\Aide.psd1`. L’assembleur reprend ces nouveautés dans `.RELEASENOTES`.
3. Reconstruire, contrôler dans les deux hôtes, publier la version sur GitHub puis reprendre les commandes d’envoi et de vérification ci-dessus.

## Pièges connus

- **Taille.** Le script embarque son interface et ses composants. Mesurer le fichier assemblé et, si l’envoi est refusé pour sa taille, vérifier la limite appliquée par le serveur au paquet `.nupkg`. La taille du paquet compressé diffère de celle du `.ps1`.
- **Nom.** Publier le fichier `PS-SQLITE.ps1`. Le nom du paquet est dérivé du nom de fichier. Un module du même nom peut bloquer la première publication.
- **Version déjà publiée.** Une version existante ne se remplace pas. Pour corriger une version publiée, incrémenter `Version` dans les sources, mettre à jour les nouveautés et reconstruire.
- **Encodage.** L’assembleur écrit en UTF-8 avec BOM pour que Windows PowerShell 5.1 lise correctement les accents. Conserver cet encodage et le bloc `<#PSScriptInfo` en tête du fichier.
