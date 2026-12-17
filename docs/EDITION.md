# Modifier les données d’une table

Ouvrez une base en lecture et écriture. Dans l’explorateur, faites un clic droit sur une table et choisissez **Modifier les 200 premières lignes**. Pour ouvrir le menu au clavier, utilisez Maj+F10. Chaque table dispose de son propre onglet dans la session.

Modifiez **Premières lignes** puis cliquez sur **Actualiser** pour relire entre 1 et 100 000 lignes. La limite porte sur la lecture. Une insertion peut faire dépasser ce nombre à l’écran jusqu’à la prochaine actualisation. SQLite choisit l’ordre de parcours sans tri imposé.

## Saisir et enregistrer

| Geste | Effet |
| --- | --- |
| Double clic ou F2 | Ouvre la cellule sur sa valeur actuelle. |
| Saisie directe | Commence un nouveau texte dans la cellule active. |
| Tab ou Maj+Tab | Change de colonne. Le passage à une autre ligne valide la ligne en cours. |
| Ctrl+0 | Affecte la valeur SQL NULL. Pour écrire une chaîne vide, effacez le contenu du champ. |
| Échap | Annule la saisie active. Hors du champ, annule les changements en attente de la ligne. |
| Entrée, déplacement vertical ou clic sur une autre ligne | Enregistre les cellules modifiées ensemble. Le bouton **Enregistrer** permet de rester sur la ligne. |
| Ctrl+Fin | Atteint la dernière cellule de la grille, sur la ligne d’ajout si la table est modifiable. |
| Clic sur un numéro, Ctrl+clic ou Maj+clic | Sélectionne une ligne, bascule des sélections individuelles ou étend une plage. |
| Suppr hors du champ de saisie | Demande confirmation pour les lignes sélectionnées ou, à défaut, la ligne active. |

La ligne **+** sert à ajouter un enregistrement. Laissez les champs intacts pour obtenir les valeurs par défaut de SQLite. Les expressions par défaut disponibles sont indiquées sur la ligne. Les colonnes générées et les BLOB sont protégés. La représentation hexadécimale d’un BLOB commence par `0x`.

Saisissez les nombres avec un point décimal. Les affinités INTEGER et NUMERIC privilégient un entier signé sur 64 bits, puis un réel. REAL privilégie un réel. TEXT conserve par exemple les zéros initiaux. Une saisie non numérique reste du texte, sous réserve des règles de la table, notamment en mode STRICT.

## Erreurs et concurrence

Une ligne modifiée est marquée dans la grille. Une contrainte refusée laisse la saisie à corriger, marque le numéro par **!** et affiche le diagnostic SQLite avec le numéro de ligne. Corrigez la valeur et réessayez, ou annulez la ligne. Les changements déjà validés sur d’autres lignes sont conservés.

Si le contenu a changé depuis la lecture, **Recharger la ligne** abandonne le brouillon local et relit la ligne par son identifiant initial. Si elle a disparu ou a changé de clé, elle quitte la grille. Utilisez **Actualiser** pour revoir toute la page, notamment après une cascade. Pour actualiser après un changement de structure, annulez d’abord toute saisie refusée.

Les suppressions multiples s’effectuent du bas vers le haut et s’arrêtent à la première erreur. Chaque suppression a sa propre transaction. Les actions de clé étrangère configurées dans la base s’appliquent.

Dépliez **Journal SQL** pour consulter les 40 dernières instructions de données de l’onglet, les plus récentes en premier. Chaque instruction est colorée et numérotée à partir de la ligne 1. Les valeurs liées figurent sous l’instruction dans l’ordre des points d’interrogation. Le journal peut contenir des données sensibles. Il reste en mémoire dans l’onglet.

## Fonctionnement interne

Le module utilise le menu contextuel et un document associé à la session. L’option `edition` de `Grille` fournit les fonctions de présentation, de sélection et de validation. Sans cette option, la grille conserve son affichage de lecture, dont le nombre d’octets des BLOB.

Le serveur accepte un POST JSON authentifié sur `/api/modules/edition-donnees`. Les champs communs sont `id`, `table` et `action`.

| Action | Champs supplémentaires | Réponse utile |
| --- | --- | --- |
| `lire` | `plafond` facultatif, 200 par défaut | `version`, `colonnes`, `identite`, `raison`, `lignes` |
| `modifier` | `version`, `origine`, `saisies` | `ligne` relue après écriture |
| `ajouter` | `version`, `saisies` | `ligne` avec les défauts et calculs |
| `supprimer` | `version`, `origine` | Journal de la suppression |
| `recharger` | `version`, `origine` | `ligne` actuelle ou `null` |

Chaque ligne d’origine est un tableau de chaînes. Le premier élément contient le rowid caché, ou `n` si la clé est dans les colonnes. Les éléments suivants correspondent aux colonnes visibles. Les préfixes sont `i` pour un entier, `r` pour un réel, `s` pour du texte, `b` pour un BLOB en base64. Le code `n` seul désigne NULL. La grille renvoie la ligne originale intacte. Le tableau `saisies` contient uniquement les colonnes visibles, chacune codée par `-` si inchangée, `n` pour NULL ou `s` suivi du texte saisi. Ce codage protège notamment les entiers dépassant la précision de JavaScript.

Le serveur reconstruit les identifiants depuis les métadonnées de `main` et lie les valeurs. Il vérifie la version du schéma avant chaque opération sur une ligne. Pour une table ordinaire, il choisit le premier nom de rowid non masqué parmi `rowid`, `_rowid_` et `oid`, puis cherche un véritable alias INTEGER PRIMARY KEY. Pour WITHOUT ROWID, il utilise tous les éléments de la clé primaire dans leur ordre déclaré. Les tables virtuelles, auxiliaires ou sans identité sûre restent en lecture seule avec une explication.

Une opération est planifiée sur le thread SQLite de la session. Chaque écriture ouvre sa propre transaction par `BEGIN IMMEDIATE`. Une transaction externe déjà ouverte est préservée et l’opération refusée. UPDATE et DELETE comparent la clé et toutes les valeurs d’origine avec `IS` et une collation binaire sur le contenu. Zéro ligne touchée entraîne un retour arrière et un conflit. INSERT et UPDATE utilisent `RETURNING`, puis une relecture par clé avant validation pour tenir compte des déclencheurs AFTER.

Une réponse avec `conflit` ou `erreur` contient le diagnostic et le journal disponible. Les refus d’accès, paramètres invalides et autres erreurs du gestionnaire suivent les statuts de l’[API locale](API.md).

## Limites

Le corps JSON est limité à 1 Mio par le socle, y compris les valeurs d’origine. Un très gros BLOB peut ainsi empêcher une écriture sur sa ligne. Réduire le plafond aide pour la limite de lecture de 32 Mio de caractères, sans réduire la taille d’une ligne individuelle. La comparaison du contenu ne distingue pas deux versions dont la clé et toutes les valeurs comparées sont identiques.
