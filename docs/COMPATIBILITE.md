# Compatibilité avec les winsqlite3.dll de Windows

PS-SQLITE n'utilise que `C:\Windows\System32\winsqlite3.dll`, la SQLite fournie par Windows. Sa version dépend du Windows installé :
- ce poste de développement (Windows build 26100) a la 3.43.2 ;
- une 3.23.2 a été signalée sur un Windows 10 ;
- le SDK Windows 10.0.19041 fournit l'en-tête de la 3.29.0.

Les autres versions de Windows n'ont pas encore été relevées.

## Fonctions natives récentes

P/Invoke ne résout un point d'entrée qu'au premier appel. Une fonction absente de la DLL lève donc `EntryPointNotFoundException` au moment de l'appel, pas au démarrage. Avant le correctif, sur une DLL antérieure à la 3.37, l'explorateur s'affichait mais toute requête échouait, et la zone Résultats restait vide.

Ces fonctions ne sont appelées que par la couche protégée de `src\interop\Natif.cs`. Un test statique (`tests\Compatibilite.Tests.ps1`) vérifie qu'il n'y a aucun appel direct ailleurs.

| Fonction | Apparue en | Accès protégé | Repli |
|---|---|---|---|
| `sqlite3_changes64` | 3.37.0 | `N.Changes` | `sqlite3_changes` (32 bits) |
| `sqlite3_total_changes64` | 3.37.0 | `N.TotalChanges` | `sqlite3_total_changes` (32 bits) |
| `sqlite3_txn_state` | 3.34.0 | `N.EtatTransaction` | `sqlite3_get_autocommit` : on sait si une transaction est ouverte, pas si elle lit ou écrit (valeur -1) |
| `sqlite3_error_offset` | 3.38.0 | `N.PositionErreur` | position inconnue : le message renvoie au début de l'instruction |

La règle de protection est la même pour les quatre : la fonction n'est appelée que si la version vue est assez récente. Si le point d'entrée manque quand même, l'appel est rattrapé, la fonction est marquée absente et le repli prend le relais.

Les autres fonctions déclarées sont toutes antérieures à la 3.23 : `prepare_v2`, `close_v2` (3.7.14), `stmt_readonly` (3.7.4), `expanded_sql` (3.14.0), `db_status`, `db_readonly`, `set_authorizer`, `progress_handler`, `limit`, `complete` et les fonctions de liaison et de lecture de colonnes.

## SQL émis par l'application

| Fonctionnalité | Apparue en | Traitement |
|---|---|---|
| `sqlite_schema` | 3.33.0 | remplacé par `sqlite_master` partout |
| `PRAGMA table_xinfo` | 3.26.0 | `InfosColonnes` : repli sur `table_info` (une SQLite ancienne ignore un PRAGMA inconnu sans erreur) |
| `PRAGMA table_list` | 3.37.0 | `InfoTable` : type, WITHOUT ROWID, table virtuelle ou auxiliaire reconstitués depuis `sqlite_master` ; l'import CSV avait déjà son repli |
| `RETURNING` (édition des lignes) | 3.35.0 | grille ouverte en lecture seule, avec le motif et la version présente |
| Tables `STRICT` (import) | 3.37.0 | déjà refusées avec un message clair |
| Jointures RIGHT et FULL (concepteur) | 3.39.0 | le concepteur sonde le moteur réel et ne les propose que s'il les accepte |
| `EXPLAIN QUERY PLAN` en arbre (`id`, `parent`) | 3.24.0 | plan estimé : colonnes lues par leur nom ; avant 3.24, liste à plat (`selectid`, `order`, `from`, `detail`), vérifiée seulement sur des lignes d'essai |
| `SCAN` et `SEARCH` sans le mot `TABLE` | 3.36.0 | plan estimé : les deux formes sont reconnues pour la mise en couleur |
| Table virtuelle `dbstat` | option de compilation, pas de version | Propriétés : présence testée en préparant `SELECT name FROM dbstat LIMIT 0`, sinon « non disponible dans cette SQLite » ; le catalogue est reconnu sans écrire `sqlite_schema` (voir [PROPRIETES.md](PROPRIETES.md)) |
| STRICT et WITHOUT ROWID d'une table (Propriétés) | 3.37.0 pour `table_list` | analyse du texte CREATE avant 3.37, source indiquée dans le document |

Une requête tapée par l'utilisateur part telle quelle. Si le moteur la refuse, son message s'affiche dans l'onglet Messages.

## Erreurs visibles

Quand une exécution échoue hors de SQLite (point d'entrée manquant, serveur arrêté, erreur interne) :
- la fenêtre de requête ajoute une ligne dans l'onglet Messages, « Aucun résultat : l'exécution a échoué », avec la cause ;
- elle affiche cet onglet ;
- la zone Résultats ne peut donc plus rester vide sans explication.

## Simulation pour les tests

La variable d'environnement `PSSQLITE_SIMULER_VERSION`, par exemple `3.29.0`, ne sert qu'aux tests. Elle ne peut que baisser la version vue par l'application. Avec elle :
- les fonctions plus récentes que cette version sont traitées comme absentes ;
- les replis et les restrictions s'appliquent ;
- la barre d'état affiche par exemple « 3.29.0 (simulée, réelle 3.43.2) ».

Le moteur reste la vraie DLL. La simulation couvre donc les fonctions natives et les choix faits selon la version, mais pas une syntaxe SQL que seul un moteur ancien refuserait. Pour cette partie, on s'appuie sur la revue du SQL émis (tableau ci-dessus) et sur les tests statiques.

## Pas encore vérifié

- Aucun essai sur un vrai Windows 10, Windows 11 ancien ou Windows Server : seulement la simulation et une copie du script où les quatre points d'entrée étaient réellement introuvables.
- Le relevé des versions de winsqlite3 par version de Windows.
- Le concepteur de requête peut produire un `HAVING` sans `GROUP BY`, accepté seulement depuis la 3.39.0 : sur un moteur plus ancien, l'erreur s'affiche, mais l'option n'est pas grisée.
- Avant la 3.25.0, renommer une table ne met pas à jour les vues et les déclencheurs qui la citent.
- `PRAGMA trusted_schema=OFF` n'existe qu'à partir de la 3.31.0 et passe inaperçu avant : c'est une protection en moins sur les DLL anciennes.
