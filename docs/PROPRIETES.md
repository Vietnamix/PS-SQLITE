# Propriétés des objets et de la base

Le module `proprietes` (F-062, F-164) ouvre un document en lecture seule depuis le menu contextuel de l'explorateur :
- **Propriétés…** sur une table, une vue, une table virtuelle, une table auxiliaire, une table système, un index ou un déclencheur (pas sur une colonne ni sur un index automatique, qui n'a pas de nœud propre) ;
- **Propriétés de la base…** sur le nœud de la base.

Les deux commandes sont dans le groupe 90 du menu, après l'actualisation (60) et la sauvegarde (70) ; seul « À propos de PS-SQLITE », sans groupe, reste après elles. Rouvrir les propriétés d'un objet déjà affiché active son document et l'actualise.

Fichiers : `src\interop\modules\Proprietes.cs`, `src\serveur\modules\proprietes.ps1`, `src\front\modules\proprietes.js`, `src\front\modules\proprietes.css`, `src\front\textes\proprietes.js`. Routes : voir [l'API](API.md#propriétés).

## Document « Propriétés · nom »

| Section | Contenu | Source |
| --- | --- | --- |
| Général | nom, type (table, vue, index, déclencheur, table système, catalogue, table virtuelle et son module, table auxiliaire et sa table virtuelle), schéma `main`, table associée d'un index ou d'un déclencheur | `sqlite_master` |
| Options de table | STRICT, WITHOUT ROWID, AUTOINCREMENT avec la dernière valeur de `sqlite_sequence`, table virtuelle et module | `PRAGMA table_list` depuis 3.37, sinon analyse du CREATE (voir plus bas) |
| Lignes | estimation par `sqlite_stat1`, puis bouton **Compter** (`count(*)`), remplacé par **Arrêter** pendant le comptage | `sqlite_stat1`, connexion à part |
| Taille | pages, octets, pages de débordement, contenu utile, octets inutilisés, part de la base, détail par arbre B (table, index, tables auxiliaires) et durée de la mesure | module `dbstat`, connexion à part |
| Structure | colonnes (générées, cachées), index (dont automatiques), clés étrangères, déclencheurs ; pour un index : colonnes, unique, partiel ; pour un déclencheur : moment et événement | `table_xinfo` ou `table_info`, `index_list`, `foreign_key_list`, `index_info` |
| SQL d'origine | texte CREATE tel qu'enregistré, avec **Copier** | `sqlite_master.sql` |

Chaque valeur est sélectionnable et a un bouton de copie, visible au survol ou au clavier. **Copier les propriétés** met tout le document dans le presse-papiers, une ligne « libellé, tabulation, valeur » par propriété. **Actualiser** relit tout et relance la mesure de taille.

### Lignes

- L'estimation est le premier entier de la colonne `stat` de `sqlite_stat1` : le nombre de lignes de l'arbre analysé. Pour une table, on retient le plus grand des arbres de la table (un index partiel en voit moins) ; pour un index, sa propre ligne.
- Le document dit qu'il s'agit d'une estimation. **SQLite n'enregistre pas la date du dernier ANALYZE** : le document le dit aussi, plutôt que d'inventer une date.
- Sans `sqlite_stat1`, le document le dit (« elle est créée par ANALYZE »). Si la table existe sans entrée pour l'objet, il le dit aussi.
- Une vue, une table virtuelle et le catalogue n'ont pas d'estimation. Une vue, une table virtuelle et une table système se comptent ; un index et un déclencheur non.
- **Compter** lance `count(*)` sur une connexion enfant (voir plus bas). **Arrêter** l'interrompt ; le document affiche « Comptage arrêté. ». Le résultat garde l'heure du comptage. Fermer le document ou la base arrête aussi le comptage.

### Taille

- La taille est calculée à l'ouverture et à chaque actualisation, sur une connexion enfant, par une seule requête `dbstat` groupée par arbre et par type de page. **Calculer** la relance, **Arrêter** l'interrompt.
- Une vue ou un déclencheur n'a pas de stockage propre : le document le dit.
- Si le module `dbstat` manque (`SQLITE_ENABLE_DBSTAT_VTAB` absent à la compilation), le document affiche « Non disponible dans cette SQLite : le module dbstat est absent. ». La présence est testée en préparant `SELECT name FROM dbstat LIMIT 0`. Une table utilisateur nommée `dbstat` masquerait le module : elle est traitée comme une absence.
- La part de la base est `pages de l'objet / PRAGMA page_count`.
- `dbstat` nomme le catalogue `sqlite_schema` depuis 3.33 et `sqlite_master` avant. Pour ne pas émettre ce nom récent, le catalogue est reconnu comme le seul arbre absent de `sqlite_master` : sa mesure parcourt donc toute la base (environ la durée d'une mesure de la plus grosse table, voir ci-dessous), alors que celle d'un autre objet ne lit que ses arbres.

### Mesures (3.43.2, Windows Server 2025, base de 176 Mo)

Table de 2 000 000 lignes avec un index, base ouverte en lecture seule, trois essais de suite (`essais-manuels\Mesurer-Proprietes.ps1` du dossier de tâche) :

| Opération | 1er essai | 2e essai | 3e essai |
| --- | --- | --- | --- |
| Propriétés de l'objet (connexion de la base) | 67 ms | 10 ms | 39 ms |
| `count(*)` | 701 ms | 63 ms | 99 ms |
| Taille par `dbstat` (42 995 pages, table et index) | 3 111 ms | 646 ms | 606 ms |
| Propriétés de la base | 17 ms | 6 ms | 3 ms |

Mesures du 20 décembre 2026, durées vues par l'appelant de la route ; une série du 19 décembre donnait le même ordre de grandeur (`count(*)` de 72 à 1 306 ms, `dbstat` de 558 à 3 923 ms).

Les écarts viennent du cache de fichiers de Windows : la lecture froide de 176 Mo domine. Sur une table d'une page dans la même base, `dbstat` répond en 0 à 16 ms : en 3.43, le filtre sur `name` limite le parcours aux arbres de l'objet. Le comportement des versions anciennes n'a pas été mesuré (une winsqlite3 ancienne pourrait parcourir toute la base) ; la mesure se fait de toute façon hors de la connexion de l'explorateur et reste interruptible.

## Document « Propriétés de la base · nom »

- **Général** : chemin, taille du fichier, présence et taille des fichiers `-wal`, `-shm` et `-journal`, version SQLite (avec la mention de simulation éventuelle), lecture seule (session ouverte en lecture seule, attribut lecture seule du fichier).
- **Options** : `page_size`, `page_count`, `freelist_count`, taille calculée (`page_size × page_count`), `encoding`, `journal_mode`, `auto_vacuum`, `user_version`, `application_id`, `schema_version`, `data_version`, `foreign_keys`, `synchronous`, `cache_size`, chacun avec une courte explication.

**Lecture seule stricte** : ces valeurs viennent de `PRAGMA nom` sans argument ni affectation, sur la connexion de la session. Aucun ne modifie la base ni la connexion. Un test statique vérifie la liste et l'absence d'affectation ou d'instruction d'écriture dans les chaînes SQL du module ; un autre compare l'empreinte SHA-256 et la date du fichier avant et après toutes les routes.

`foreign_keys`, `synchronous`, `cache_size` et `data_version` décrivent la connexion de la session (PS-SQLITE active `foreign_keys` à l'ouverture), pas un réglage stocké dans le fichier. En WAL, `page_count` compte aussi les pages encore dans le `-wal` : la taille calculée peut dépasser celle du fichier principal.

## Exécution

- **Lectures courtes** (propriétés d'un objet, de la base) : sur la connexion de la session, par sa file de travaux (`Session.Planifier`), comme le détail de l'explorateur. Elles s'interrompent avec la base.
- **Mesures** (comptage, taille) : `Session.MesurerPropriete` ouvre une connexion enfant par `OuvrirRequete()`, dans le même mode (lecture seule ou non) que la base, y exécute la mesure, puis la ferme. La connexion de la base reste libre : l'explorateur, les autres documents et les fenêtres SQL continuent pendant un comptage. La connexion enfant est interrompue et fermée avec la base ou le serveur, comme celles des fenêtres SQL.
- Chaque mesure porte un identifiant de travail choisi par le client (16 à 64 chiffres hexadécimaux minuscules), comme la sauvegarde. `POST /api/modules/proprietes/interrompre` le désigne. Le drapeau d'arrêt est posé avant l'interruption de la connexion enfant et relu au démarrage du travail : un arrêt arrivé entre l'ouverture de la connexion et le début du comptage n'est pas perdu. Le client réessaie l'arrêt pendant deux secondes si le serveur n'a pas encore inscrit la mesure.

## Objet disparu

Si l'objet a été renommé ou supprimé depuis l'ouverture du document, les routes répondent **200** avec `{disparu:true, nom, type, message}` au lieu d'une erreur SQL : « « t » n'existe plus dans la base : il a été renommé ou supprimé depuis l'ouverture de ce document. Actualisez l'explorateur. ». Si le même nom désigne maintenant un objet d'un autre type, le message le dit. Le document affiche ce message, retire les sections et désactive les mesures ; **Actualiser** relit l'objet s'il est revenu.

Une vue dont une table a disparu reste décrite : la section Structure affiche l'erreur de SQLite, et **Compter** affiche l'erreur à la place du résultat.

## Selon la version de SQLite

| Point | Depuis 3.37 | Avant 3.37 (3.23 à 3.36) |
| --- | --- | --- |
| STRICT, WITHOUT ROWID | `PRAGMA table_list` | Analyse du texte du CREATE, après la dernière parenthèse fermante, commentaires et littéraux neutralisés |
| Table virtuelle, module | `CREATE VIRTUAL TABLE … USING module` dans les deux cas (`table_list` ne donne pas le module) | idem |
| Table auxiliaire | nommage `<virtuelle>_<suffixe>` connu (`data`, `idx`, `content`, `docsize`, `config`, `segments`, `segdir`, `stat`, `node`, `rowid`, `parent`), comme l'explorateur | idem |
| Colonnes générées et cachées | `PRAGMA table_xinfo` (3.26) | `table_info` avant 3.26 : colonnes générées et cachées non vues |

Le document indique la source utilisée : « liste des tables de SQLite (3.37 et plus) », c'est-à-dire `PRAGMA table_list` lu par `InfoTable` de `Catalogue.cs` (seul endroit autorisé par `tests\Compatibilite.Tests.ps1`), ou « analyse du texte CREATE ». Le catalogue `sqlite_master` n'a pas de section Options. **Limite de l'analyse du CREATE** : elle reconnaît les mots STRICT et WITHOUT ROWID placés après la parenthèse fermante de la définition ; elle ne valide pas la syntaxe. En pratique, une base contenant une table STRICT n'est pas lisible par une SQLite antérieure à 3.37 (« malformed database schema »), si bien que STRICT n'apparaît jamais vrai sur un vrai moteur ancien ; la détection sert sous la simulation `PSSQLITE_SIMULER_VERSION`.

AUTOINCREMENT est cherché dans le CREATE pour toutes les versions ; `sqlite_sequence` donne sa dernière valeur.

## Tests

- `tests\modules\Proprietes.Tests.ps1` : table ordinaire, STRICT, WITHOUT ROWID, AUTOINCREMENT, nom accentué, clés étrangères et colonnes générées, table virtuelle fts5 et tables auxiliaires, vue, vue orpheline, index, déclencheur, catalogue et `sqlite_sequence`, estimation sans puis avec `sqlite_stat1`, `dbstat` présent puis absent (drapeau `[PsSqlite.Proprietes]::SimulerSansDbstat`, réservé aux tests), pages de débordement, objet renommé, supprimé ou remplacé, demandes mal formées ; comptage dans un autre runspace pendant que la connexion de la base répond, arrêt, identifiant en double, fermeture de la base pendant le comptage ; base en DELETE et en WAL (avec `-wal` vidé), lecture seule, empreinte du fichier inchangée ; contrôle statique des PRAGMA.
- `tests\modules\ProprietesFront.Tests.ps1` : module front sous `node`, en deux cas. Le premier, avec un rendu simulé : menus, ouverture, mesure de taille automatique, Compter, Arrêter, copie d'une valeur, du SQL et de tout le document, refus du presse-papiers, réouverture, objet disparu, fermeture pendant un comptage, propriétés de la base. Le second rend les documents avec le vrai Preact dans un DOM minimal et clique sur les boutons : options lues par le CREATE, absence de `sqlite_stat1` et de `dbstat`, Compter puis Arrêter, copies, objet disparu, base en WAL, simulée et en lecture seule.

## Pas encore vérifié

- Aucun essai dans un vrai navigateur : la mise en page, le survol des boutons de copie, le focus et le presse-papiers réel n'ont été vus que par le test `node`.
- Le comportement de `dbstat` (filtre sur `name`) et sa présence dans les winsqlite3 de Windows 10 : seule la 3.43.2 a été essayée, les autres versions ne sont que simulées.
