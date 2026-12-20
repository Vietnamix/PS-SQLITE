# Concepteur d’index et index redondants

Le module `index` réunit le concepteur d’index (F-134) et le rapport des index redondants (F-191). Il travaille sur le schéma `main` de la base, par la connexion de la base dans l’explorateur.

## Concepteur d’index

Clic droit sur une table dans l’explorateur, puis **Nouvel index…**, ou clic droit sur un index, puis **Modifier l’index…** : un document « Index · table » s’ouvre. Les index automatiques (`sqlite_autoindex_*`, créés par une contrainte PRIMARY KEY ou UNIQUE) n’ont pas d’entrée **Modifier** : il faut changer la définition de la table. Les vues, les tables virtuelles et les tables internes `sqlite_*` ne peuvent pas être indexées. Rouvrir le même index active le document déjà ouvert.

| Élément | Effet |
| --- | --- |
| **Nom de l’index** | Proposé d’après la table et les colonnes : `ix_clients_ville`, `ux_clients_code` pour un index UNIQUE, `expr` pour une expression, suivi de `_2`, `_3`… si le nom est pris. Le nom proposé suit les changements tant qu’il n’a pas été saisi ; **Proposer un nom** y revient. Le nom est contrôlé : non vide, sans espace au début ni à la fin, hors préfixe réservé `sqlite_`, et libre parmi tous les objets de la base (casse ASCII ignorée, comme SQLite). |
| **UNIQUE** | Refuse deux lignes de même clé. Les valeurs NULL restent permises en plusieurs exemplaires, comme dans SQLite. |
| **Colonnes et expressions** | Liste ordonnée. Chaque ligne choisit une colonne de la table ou **Expression…** (par exemple `lower(nom)`), l’ordre ASC ou DESC et une collation parmi celles du moteur (`PRAGMA collation_list` : BINARY, NOCASE, RTRIM et les éventuelles autres). « (par défaut) » garde la collation déclarée de la colonne. |
| **Réordonner** | Au clavier : Alt+Haut et Alt+Bas depuis n’importe quel champ de la ligne, ou les boutons **Monter** et **Descendre** ; le focus reste sur la ligne déplacée. À la souris : glisser la ligne par sa poignée. |
| **Clause WHERE** | Facultative : condition d’un index partiel, avec ou sans le mot WHERE. |
| **Aperçu du SQL** | `CREATE INDEX` tenu à jour à chaque saisie, précédé de `DROP INDEX` pour une modification. Les noms sont toujours cités entre guillemets doubles, les guillemets internes doublés : `"ventes ""été"" 2026"`. **Copier** le place dans le presse-papiers. |
| **Vérification** | Après chaque saisie (350 ms) ou par **Vérifier**, le serveur prépare l’instruction avec `sqlite3_prepare_v2` sans l’exécuter. Une erreur s’affiche en français avec le texte d’origine de SQLite et, si le moteur la donne, la position dans l’aperçu : colonne, fonction ou collation inconnue, fonction non déterministe, sous-requête, nom déjà pris, erreur de syntaxe. **Appliquer** reste grisé tant que l’instruction n’est pas valide. |
| **Appliquer** | Après confirmation, qui reprend le SQL exact à exécuter, crée l’index, ou pour une modification exécute `DROP INDEX` puis `CREATE INDEX` dans une seule transaction (`BEGIN IMMEDIATE` … `COMMIT`). La durée s’affiche pendant l’application et à la fin. |
| **Arrêter** | Interrompt la construction (`sqlite3_interrupt`) : retour arrière complet, la base reste inchangée. La confirmation signale d’avance une table d’au moins 100 000 lignes. |

Après une application réussie, l’explorateur est relu (`contexte.actualiserSchema`) et le document passe en modification de l’index créé. Un index renommé par le concepteur, ou supprimé depuis le rapport, est signalé aux autres documents qui lui sont associés.

Le serveur reconstruit toujours lui-même le SQL à partir de la définition : l’aperçu du navigateur et le serveur produisent le même texte, ce que vérifie un test. Une expression ou une clause WHERE ne peut contenir ni point-virgule, ni commentaire, ni chaîne ou nom cité non fermé, ni parenthèse déséquilibrée ; une expression ne peut pas contenir de virgule hors parenthèses (ajouter un terme par expression). Une expression réduite à un nom cité qui ne désigne aucune colonne est refusée : SQLite en ferait une chaîne constante.

Échecs propres, sans aucune modification de la base :
- **UNIQUE impossible** : SQLite refuse la création à cause de doublons (code 19). Le message indique le nombre de groupes de valeurs en double et en cite un ; pour une modification, l’ancien index reste en place.
- **Index modifié entre-temps** : si le SQL stocké de l’index n’est plus celui lu à l’ouverture, l’application est refusée ; rouvrir l’index.
- **Transaction ouverte** sur la base (par exemple un BEGIN dans une fenêtre SQL) : la terminer d’abord.
- **Lecture seule** : le document s’ouvre et vérifie l’instruction, mais **Appliquer** est grisé et le serveur refuse (403).

Une définition stockée que le concepteur ne sait pas relire (forme inhabituelle de `CREATE INDEX`) est signalée : la modifier dans une fenêtre SQL.

## Rapport des index redondants

Clic droit sur une base, puis **Index redondants…** : un document « Index redondants · base » liste, table par table, les constats ci-dessous. Le rapport ne fait que lire (`PRAGMA index_list`, `PRAGMA index_xinfo`, `sqlite_master`, `sqlite_stat1`). Pour chaque constat il donne l’explication, l’index conservé le cas échéant, et le SQL de suppression proposé `DROP INDEX "main"."…";`, avec **Copier** et **Supprimer…**. La suppression n’a lieu qu’après confirmation, hors lecture seule, et seulement si l’index est resté identique depuis le rapport ; le rapport et l’explorateur sont ensuite relus. **Actualiser** relance l’analyse.

SQLite ne compte pas l’usage des index (pas d’équivalent de `sys.dm_db_index_usage_stats`) : le rapport compare des définitions, il ne sait pas quels index servent réellement.

### Clé comparée

Chaque index est réduit à la suite de ses colonnes clés (`index_xinfo`, `key=1`), chacune avec trois composantes : la colonne (numéro `cid`, ou pour une expression son texte normalisé : blancs et commentaires retirés, mots et noms cités en minuscules ASCII sans guillemets, chaînes inchangées), le sens (ASC ou DESC) et la collation effective rapportée par SQLite (celle déclarée sur la colonne si l’index n’en précise pas). La clause WHERE d’un index partiel est normalisée de la même façon. Une clause illisible n’est jamais jugée égale à une autre.

### Règles

| Constat | Règle | Index proposé à la suppression |
| --- | --- | --- |
| **Index en double** | Même clé complète (colonnes ou expressions, ordre, sens, collations) et même clause WHERE (ou aucune) qu’un autre index de la table. | Dans chaque groupe, l’index conservé est d’abord un index automatique, sinon un index UNIQUE, sinon le plus ancien (ordre de `sqlite_master`). Les autres sont proposés, jamais un index automatique. Un index UNIQUE en double d’un autre UNIQUE ou d’une contrainte est proposé : la contrainte reste assurée par l’index conservé. |
| **Index préfixe d’un autre** | Sa clé forme le début de la clé d’un index plus long de la même table, dans le même ordre, avec les mêmes sens et collations, et la même clause WHERE (ou aucune). | Seulement s’il n’est ni UNIQUE ni automatique : un index UNIQUE sur (a) impose une contrainte que (a, b) n’impose pas. L’index plus long retenu est le plus long, puis un automatique, puis le plus ancien. |
| **Index sur la clé de ligne** | Index explicite, non partiel, d’une seule colonne, sur l’alias de rowid (`INTEGER PRIMARY KEY`) d’une table rowid. | Toujours proposé : la table est déjà rangée selon cette colonne, dont les valeurs sont uniques. |
| **Index sans statistiques** | Aucune ligne dans `sqlite_stat1` pour cet index (ou, pour la clé primaire d’une table WITHOUT ROWID, sous le nom de la table), ou table `sqlite_stat1` absente. | Aucune suppression : le conseil est `ANALYZE "main"."index";`. Un index sans statistiques n’est pas inutile pour autant. |

Un index déjà signalé comme doublon n’est pas repris comme préfixe, ni comme index sur la clé de ligne.

### Faux positifs évités

- Index partiels : un index partiel n’est comparé qu’à un index de même clause WHERE. Ni `(a) WHERE b > 0` face à `(a)`, ni `(b) WHERE a > 1` face à `(b, a) WHERE a > 0` ne sont signalés.
- UNIQUE : un index UNIQUE n’est jamais signalé comme préfixe d’un index plus long.
- Collation et sens : `(a COLLATE NOCASE)` ou `(a DESC)` ne sont pas des doublons de `(a)`. En revanche `(d COLLATE NOCASE)` est un doublon de `(d)` si la colonne `d` est déclarée `COLLATE NOCASE`.
- Ordre des colonnes : `(x, y)` et `(y, x)` ne sont pas redondants.
- Expressions distinctes : `lower(x)` et `lower(y)` ne sont pas comparés comme égaux ; `lower(y)` et `LOWER( "y" )` le sont.

### Limites

- Les expressions sont comparées sur leur texte normalisé : deux écritures équivalentes mais différentes (`a+1` et `1+a`, `lower(x)` et `lower(x COLLATE BINARY)`) ne sont pas reconnues comme égales.
- Le sens compte toujours : `(a DESC)` n’est pas signalé comme préfixe de `(a, b)`, bien que SQLite sache parcourir un index à l’envers.
- Une clause WHERE plus restrictive n’est pas déduite d’une autre : deux index partiels de conditions différentes ne sont jamais comparés.
- Un index « préfixe » peut rester utile : plus petit, il coûte moins à parcourir, et un index couvrant peut être préféré. Le rapport propose, l’utilisateur décide après examen des plans d’exécution.
- Les index des schémas attachés et de `temp` ne sont pas analysés.

## Compatibilité

Le module n’emploie que des fonctions et PRAGMA antérieurs à la 3.23 : `PRAGMA index_list` avec `origin` et `partial` (3.8.9), `PRAGMA index_xinfo` (3.9.0), `PRAGMA collation_list`, `sqlite_master` plutôt que `sqlite_schema`. La lecture des colonnes passe par `InfosColonnes` (`table_xinfo` avec repli sur `table_info` avant la 3.26) et le caractère WITHOUT ROWID par `InfoTable` (`table_list` avec repli sur `sqlite_master` avant la 3.37). La position d’une erreur de préparation n’est connue qu’à partir de la 3.38 (`sqlite3_error_offset`) ; avant, seul le message s’affiche.

## Non réalisé

La fiche F-134 prévoit aussi une estimation de l’apport par `EXPLAIN QUERY PLAN` sur la dernière requête d’une fenêtre SQL. Elle n’est pas faite : le module de requête n’expose pas sa dernière requête aux autres modules, et SQLite n’a pas d’index hypothétique, si bien que l’estimation exigerait de construire l’index dans une transaction annulée ensuite.

Routes : voir la section [Index](API.md#index) de l’API.
