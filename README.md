**🇫🇷 Français** · [🇬🇧 English](README.en.md)

<p align="center"><img src="docs/images/logo.png" width="88" alt="Logo de PS-SQLITE"></p>

<h1 align="center">PS-SQLITE</h1>

<p align="center">Un atelier SQLite dans votre navigateur, dans l’esprit de SQL Server Management Studio.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PowerShell-5.1%20et%207-2671be" alt="PowerShell 5.1 et 7">
  <img src="https://img.shields.io/badge/Windows-10%20et%2011-0078d4" alt="Windows 10 et 11">
  <a href="LICENSE"><img src="https://img.shields.io/badge/Licence-MIT-2d7a46" alt="Licence MIT"></a>
</p>

![Vue d’ensemble de PS-SQLITE avec trois bases ouvertes et une requête construite visuellement](docs/images/01-apercu.png)

## Pourquoi PS-SQLITE ?

PS-SQLITE utilise le moteur SQLite déjà fourni avec Windows (`C:\Windows\System32\winsqlite3.dll`). Un seul script PowerShell lance une page web locale pour explorer, interroger et administrer vos bases. Aucun logiciel à installer, aucun droit administrateur requis.

## Démarrage rapide

Téléchargez [PS-SQLITE.ps1](dist/PS-SQLITE.ps1) avec le bouton **Raw**, puis enregistrez-le sous `PS-SQLITE.ps1`. Ouvrez PowerShell dans le dossier du script.

```powershell
powershell.exe -File .\PS-SQLITE.ps1
powershell.exe -File .\PS-SQLITE.ps1 -Base .\ventes.sqlite -LectureSeule -Port 8785
Get-Help .\PS-SQLITE.ps1 -Full
```

Le premier appel ouvre l’interface dans le navigateur. `-Base` ouvre un fichier dès le démarrage, `-LectureSeule` bloque les écritures dans les bases ouvertes et `-Port` choisit le port local. Sans `-Port`, le script prend le premier port libre de 8780 à 8789. Avec PowerShell 7, utilisez `pwsh.exe`.

**PowerShell Gallery (bientôt)** · `Install-Script PS-SQLITE`

## Fonctions principales

### Écrire et analyser une requête

Écrivez du SQL dans un éditeur à onglets avec autocomplétion, ou assemblez les tables et les jointures dans le concepteur visuel présenté en haut de page. Triez et filtrez la grille de résultats, puis affichez le plan d’exécution estimé avec **Ctrl+L** pour voir les accès aux tables et aux index. [Fenêtre SQL](docs/REQUETE.md) · [Concepteur de requête](docs/JOINTURES.md)

<img src="docs/images/02-requete-sql.png" width="720" alt="Éditeur SQL, grille de résultats et plan d’exécution estimé">

La grille et le plan s’ouvrent dans des onglets distincts, réunis ici dans la même illustration.

### Combiner les tables par des jointures

Dans le concepteur de requête, choisissez pour chaque relation l’un des sept types de jointure : INNER, LEFT, RIGHT, FULL OUTER et leurs variantes LEFT, RIGHT ou FULL sans correspondance. Le diagramme les distingue par leur symbole : deux points pour INNER, une flèche vers la table dont toutes les lignes sont conservées, deux flèches pour FULL OUTER et le signe ≠ quand les paires correspondantes sont exclues. RIGHT et FULL demandent SQLite 3.39 ou plus. [Concepteur de requête](docs/JOINTURES.md)

<img src="docs/images/08-jointures.png" width="720" alt="Concepteur de requête reliant cinq tables par des jointures INNER, RIGHT, FULL OUTER et LEFT sans correspondance, avec la liste des sept types de jointure ouverte, le SQL généré et les lignes sans correspondance">

Le choix du type s’ouvre dans une fenêtre ; il est réduit ici pour tenir dans la même illustration.

### Concevoir une table

Créez ou modifiez les colonnes, les clés étrangères et les contraintes. PS-SQLITE prépare un ALTER lorsque SQLite le permet et réalise une copie de sécurité avant toute reconstruction. [Concepteur de table](docs/CONCEPTEUR-TABLE.md)

<img src="docs/images/03-concepteur-table.png" width="720" alt="Concepteur de table avec colonnes, contraintes et clés étrangères">

### Explorer le schéma

Parcourez les tables, les vues, les index et les déclencheurs de plusieurs bases ouvertes. Le panneau de propriétés donne accès à la structure de l’objet et à son SQL d’origine. [Propriétés](docs/PROPRIETES.md) · [Recherche](docs/RECHERCHE.md)

<img src="docs/images/04-explorateur-proprietes.png" width="720" alt="Explorateur des objets et propriétés d’une table">

### Importer un CSV

Prévisualisez les lignes, vérifiez le séparateur et l’encodage détectés, puis ajustez les types ou la correspondance des colonnes. L’assistant crée une table ou ajoute les lignes à une table existante.

<img src="docs/images/05-import-csv.png" width="720" alt="Assistant d’import CSV avec aperçu des données">

### Entretenir une base

Contrôlez l’intégrité du fichier et les clés étrangères. Actualisez les statistiques avec `ANALYZE`, reconstruisez les index ou compactez la base. [Maintenance](docs/MAINTENANCE.md)

<img src="docs/images/06-maintenance.png" width="720" alt="Maintenance SQLite avec le résultat d’un contrôle d’intégrité">

### Générer des scripts et sauvegarder

Sélectionnez les objets à recréer et générez le SQL du schéma, des données ou des deux. Vous pouvez aussi sauvegarder une base ouverte, vérifier la copie et la compresser en ZIP. [Génération de scripts](docs/SCRIPTS.md) · [Sauvegarde](docs/SAUVEGARDE.md)

<img src="docs/images/07-generation-scripts.png" width="720" alt="Aperçu du script SQL généré pour une table">

## Ligne de commande

Ces commandes s’exécutent sans ouvrir l’interface. Enregistrez votre instruction de lecture dans `requete.sql` pour les deux derniers exemples.

```powershell
# Créer la table catalogue à partir du CSV
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -ImportCsv .\catalogue.csv -Table catalogue

# Exécuter une requête en lecture seule et afficher jusqu’à 1 000 lignes en JSON
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -Requete .\requete.sql

# Exporter le résultat complet dans un nouveau fichier CSV
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -Requete .\requete.sql -ExportCsv .\resultats.csv
```

## Compatibilité et sécurité

PS-SQLITE cible Windows 10 et 11, avec Windows PowerShell 5.1 ou PowerShell 7 en mode de langage `FullLanguage`. Le serveur écoute uniquement sur `localhost`. Le lien de démarrage contient un jeton à usage unique, échangé contre un cookie de session.

Les anciennes versions de SQLite livrées avec Windows 10 (3.23 à 3.29) bénéficient de mécanismes de repli, selon les fonctions disponibles. Ces replis ont été testés en simulation. Un essai sur un vrai Windows 10 reste à faire. Pour afficher la version de SQLite et les fonctions disponibles sur votre poste, lancez `.\PS-SQLITE.ps1 -APropos`. [Compatibilité détaillée](docs/COMPATIBILITE.md)

## Auteur et licence

Éric Guiffault, consultant, expert DBA et systèmes. [Profil GitHub Vietnamix](https://github.com/Vietnamix)

PS-SQLITE est distribué sous [licence MIT](LICENSE). Il embarque [Preact (MIT)](src/front/vendor/LICENSE-preact.txt) et [htm (Apache-2.0)](src/front/vendor/LICENSE-htm.txt).
