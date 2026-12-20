# Recherche dans le schéma

Le module `recherche` (fiche F-072 du cahier des charges) cherche un texte dans le schéma de la base active : noms des tables, vues, index et déclencheurs, noms des colonnes des tables et des vues, et texte SQL des objets (`sqlite_master.sql`). La recherche porte sur tous les schémas de la connexion de la base : `main`, `temp` et les bases attachées.

## Ouvrir le document

- Bouton **Rechercher dans le schéma** de la barre d’outils, visible quand une base est active.
- **Rechercher dans le schéma…** dans le menu contextuel du nœud de la base dans l’explorateur (clic droit ou Maj+F10).

Le document s’intitule « Recherche · nom de la base ». Il en existe un par base ; une seconde ouverture rend actif le document existant et redonne le focus au champ de saisie. Aucun raccourci clavier global n’est défini : Ctrl+F, Ctrl+H et Ctrl+Maj+F appartiennent déjà à l’éditeur SQL et à la grille.

## Options

| Option | Effet |
| --- | --- |
| Respecter la casse | Sans elle, la comparaison ignore la casse (règles invariantes de .NET). |
| Respecter les accents | Sans elle, les diacritiques sont retirés du motif et des textes avant la comparaison : `evry` trouve `Évry`, `eleve` trouve `Élèves`. Les positions rendues restent celles du texte d’origine, marques combinantes comprises. |
| Mot entier | L’occurrence ne doit être ni précédée ni suivie d’une lettre, d’une marque, d’un chiffre ou d’un `_`. `ville` trouve `c.ville` mais pas `ix_clients_ville`. |
| Expression régulière (.NET) | Le texte est une expression régulière .NET, en mode multiligne (`^` et `$` valent aussi en début et fin de ligne). Sans cette option, le texte est cherché littéralement. |

Deux filtres complètent les options : les **types d’objets** (tables, vues, index, déclencheurs) et les **lieux** (noms, colonnes, SQL). Au moins une case doit rester cochée dans chacun. Changer une option ou un filtre relance la recherche si une recherche a déjà eu lieu.

### Garde-fous

- Le texte est limité à 500 caractères et ne peut être vide.
- Une expression invalide est refusée avec le message de .NET. Elle est validée seule avant l’ajout de l’habillage « mot entier » : `a)(b` reste refusée.
- Chaque évaluation d’un texte par l’expression a un délai de 250 ms (`Regex` avec délai). Un motif catastrophique comme `(a+)+$` est arrêté et la réponse nomme l’objet en cause.
- La recherche entière a un budget de 5 000 ms (`MotifRecherche.BudgetMs`). Au-delà, elle s’arrête avec un message.
- Une occurrence vide (par exemple `\b` ou `x*` sur un texte sans `x`) n’est pas comptée.

## Résultats

Les résultats sont groupés par objet, dans l’ordre des schémas (`main`, `temp`, puis les bases attachées), puis par type (tables, vues, index, déclencheurs) et par nom sans casse. Chaque objet affiche :

- son type, son nom (occurrences surlignées), la table visée pour un index ou un déclencheur, son schéma et son nombre d’occurrences ;
- les colonnes trouvées, surlignées ;
- un extrait du SQL : les lignes qui contiennent une occurrence, numérotées et colorées comme dans l’éditeur, occurrences surlignées. Trois lignes sont montrées d’abord, **Afficher toutes les lignes** déplie le reste. Une ligne de plus de 160 caractères est réduite à une fenêtre autour de la première occurrence, signalée par « … ».

Le bilan donne le nombre total d’occurrences, le nombre d’objets trouvés, le nombre d’objets parcourus, les schémas lus et la durée côté moteur. La barre d’état reprend le total et la durée. La liste affiche 200 objets à la fois ; **Afficher les résultats suivants** ou la flèche Bas au bout de la liste chargent la suite.

Les objets internes dont le nom commence par `sqlite_` (dont les index automatiques) sont exclus, comme dans `/api/schema`. Une vue invalide ou une table virtuelle dont le module manque ne bloque pas la recherche : ses colonnes sont ignorées et l’objet figure dans « Colonnes illisibles ». Son nom et son SQL restent cherchés.

### Clavier et copie

| Touche | Action |
| --- | --- |
| Entrée dans le champ | Lancer la recherche |
| Bas dans le champ | Aller à la liste des résultats |
| Haut, Bas, Page précédente, Page suivante, Début, Fin | Parcourir les objets |
| Espace | Déplier ou replier l’extrait SQL |
| Entrée | Sélectionner l’objet dans l’explorateur, si le socle le permet |
| Ctrl+C | Copier le nom de l’objet (sauf si du texte est sélectionné à la souris) |
| Ctrl+Maj+C | Copier le SQL de l’objet |
| Maj+F10 ou touche Menu | Menu contextuel : Copier le nom, Copier le SQL |
| Échap | Revenir au champ de saisie |

Les boutons **Copier le nom** et **Copier le SQL** au-dessus de la liste agissent sur l’objet choisi. Le nom est copié tel quel, sans guillemets ; le SQL est celui de `sqlite_master`, sans point-virgule final.

### Sélection dans l’explorateur

Le contexte des modules ne permet pas encore de sélectionner un objet de l’explorateur. Le module appelle `contexte.selectionnerObjet({schema, type, nom, table})` si cette fonction existe ; sinon un clic choisit seulement le résultat dans la liste. Le point d’extension attendu du socle (`src/front/application.js`) est décrit dans le rapport de la tâche : déplier la catégorie, sélectionner et rendre visible le nœud, lui donner le focus, et renvoyer `false` pour un objet absent de l’arbre (schéma `temp` ou base attachée, que l’explorateur n’affiche pas).

## Lecture seule

La route ne lit que `PRAGMA database_list`, `sqlite_master` de chaque schéma et les colonnes (`InfosColonnes` pour `main`, `PRAGMA table_info` pour les autres schémas). Elle n’écrit rien et reste permise avec `-LectureSeule` et sur une base ouverte en lecture seule. Le travail passe par la file de la session, comme les autres lectures du schéma. Le motif et les filtres sont vérifiés avant d’entrer dans la file.

## Compatibilité

- Les colonnes générées de `main` sont trouvées à partir de SQLite 3.26 (lecture par `InfosColonnes`) ; avant, et pour `temp` et les bases attachées, seules les colonnes de `table_info` sont lues. Le SQL des objets reste cherché dans tous les cas.
- Le moteur n’emploie que `sqlite_master` et des PRAGMA antérieurs à la 3.23. Les expressions régulières sont celles de .NET, pas une fonction SQLite.

## Limites connues

- La recherche porte sur la connexion de la base de l’explorateur. Les objets temporaires créés dans une fenêtre SQL vivent sur la connexion de cette fenêtre et ne sont pas vus.
- Une seule base à la fois. La fiche F-072 évoque une recherche dans toutes les bases ouvertes : il suffit d’ouvrir le document de chaque base.
- L’autorisateur de l’application refuse ATTACH : une base attachée n’apparaît que si une autre voie l’a attachée à la connexion (cas des essais).
- Au plus 100 occurrences détaillées par objet (`partiel:true` au-delà, le nombre reste exact) et 5 000 objets rendus (`tronque:true`).

## Route

`POST /api/modules/recherche`, décrite dans [l’API](API.md#recherche-dans-le-schéma).

## Mesures

Base de 2 000 objets (800 tables de 5 colonnes, 400 vues, 500 index, 300 déclencheurs), poste de développement partagé avec d’autres travaux, Windows PowerShell 5.1 et PowerShell 7, SQLite 3.43.2 réelle et versions simulées 3.29.0 et 3.23.2. Le test `tests\modules\RechercheSchema.Tests.ps1` affiche ses mesures (médiane de trois appels après un appel de chauffe). Durée côté moteur (`dureeMs`) relevée sur six passages :

| Recherche | Moteur | Route simulée et décodage JSON PowerShell |
| --- | --- | --- |
| Noms seulement, 111 objets trouvés | 5 à 22 ms | 18 à 64 ms |
| Texte absent, tous les lieux | 71 à 284 ms | 93 à 248 ms |
| Texte fréquent, 2 500 occurrences dans 1 700 objets | 92 à 261 ms | 239 à 765 ms |
| Expression en mot entier, 2 400 occurrences dans 1 600 objets | 66 à 265 ms | 197 à 513 ms |

Un motif catastrophique est arrêté en 258 à 272 ms.
