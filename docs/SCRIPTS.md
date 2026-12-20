# Génération de scripts

Le module `scripts` produit un script SQL qui recrée tout ou partie d’une base. Pour une restauration complète, choisissez le schéma et les données, puis exécutez le fichier dans une base vide avec un moteur qui accepte les mêmes fonctionnalités SQLite. La fenêtre SQL de PS-SQLITE convient aux petits scripts. Chaque requête HTTP JSON, enveloppe comprise, reste limitée à 1 Mio.

## Ouvrir le document

| Menu contextuel | Document |
| --- | --- |
| Base, **Générer des scripts…** | « Générer des scripts · ventes.sqlite ». Tous les objets sont cochés ; schéma et données ; destination fichier. |
| Table ou vue, **Générer le script complet…** | « Générer des scripts · clients ». L’objet, ses index et ses déclencheurs sont cochés ; schéma seul ; destination aperçu (F-065). Les autres objets de la base restent disponibles. |

Le même menu ramène le document déjà ouvert pour cette base ou cet objet. Les deux entrées sont désactivées quand la base n’est pas disponible. Si l’objet du menu ne figure pas parmi les objets scriptables (table auxiliaire d’une table virtuelle, ou objet supprimé entre-temps), un bandeau le signale.

## Éléments du document

| Élément | Effet |
| --- | --- |
| **Objets** | Quatre catégories : tables, vues, index, déclencheurs, chacune avec une case dans sa légende pour tout cocher ou tout décocher. **Tout cocher**, **Tout décocher** et **Actualiser la liste** portent sur l’ensemble. Actualiser garde les choix des objets toujours présents ; les nouveaux objets restent décochés. Les détails affichés : table virtuelle et son module, WITHOUT ROWID, STRICT, AUTOINCREMENT ; index unique et sa table ; table d’un déclencheur. |
| **Contenu** | Schéma et données, schéma seul, ou données seules. En données seules, seules les tables comptent, et au moins une table ordinaire doit être cochée. |
| **Objets déjà présents dans la base cible** | `CREATE` seul ; `CREATE … IF NOT EXISTS` ; ou `DROP … IF EXISTS` de chaque objet, regroupés en tête, puis `CREATE`. Sans objet en données seules. |
| **Options** | Encadrer par `BEGIN TRANSACTION` et `COMMIT` ; `PRAGMA foreign_keys=OFF` au début et `ON` à la fin ; inclure `sqlite_sequence` ; nombre de lignes par `INSERT`, de 1 à 1 000 (100 par défaut). Toutes cochées par défaut. |
| **Destination** | Fichier `.sql`, ou aperçu avec copie dans le presse-papiers. |
| **Générer le script** | Lance la génération ; la barre suit les objets écrits et les lignes lues. **Arrêter** l’interrompt. Après une génération vers un fichier, **Générer à nouveau** remet l’heure à jour dans un nom horodaté. |
| **Bilan** | Fichier et taille, nombre de tables, vues, index, déclencheurs et lignes, d’instructions et de caractères, durée, puis la liste « À vérifier dans le script » s’il y a des avertissements. |

## Lecture de la base

Toute la lecture passe par une connexion dédiée, ouverte en lecture seule (`SQLITE_OPEN_READONLY` et `PRAGMA query_only=ON`), distincte des fenêtres SQL. Le catalogue, les comptages et toutes les lignes sont lus dans une seule transaction de lecture : le script décrit un état validé unique de la base. Une transaction non validée d’une fenêtre SQL n’y figure pas. La base n’est jamais modifiée ; la génération est permise sur une base ouverte en lecture seule, et avec `-LectureSeule`.

En mode WAL, les autres connexions peuvent écrire pendant la génération ; le script n’en tient pas compte. En mode de journal classique (`DELETE`, `TRUNCATE`, `PERSIST`), la transaction de lecture garde un verrou partagé jusqu’à la fin : la validation d’une écriture par une autre connexion attend alors au plus le délai d’attente de cette connexion (5 secondes dans PS-SQLITE), puis échoue avec « database is locked ». Sur une grosse base, générez le script quand personne n’écrit, ou passez la base en WAL.

## Ordre du script

1. En-tête en commentaires : produit et version, date, nom de la base et version de SQLite, contenu, options, puis une ligne `-- Attention : …` par avertissement.
2. `PRAGMA foreign_keys=OFF;` (option). Ce PRAGMA est sans effet dans une transaction : il précède donc `BEGIN`.
3. `BEGIN TRANSACTION;` (option). Avec la transaction mais sans `foreign_keys=OFF`, `PRAGMA defer_foreign_keys=ON;` reporte le contrôle des clés étrangères au `COMMIT`.
4. Avec `DROP … IF EXISTS` : section « Suppression des objets existants », dans l’ordre inverse des créations : déclencheurs, vues, index, puis tables, enfants avant parents.
5. Tables ordinaires, parents avant enfants, puis tables virtuelles.
6. Données, table par table, dans l’ordre des tables.
7. Compteurs `sqlite_sequence` des tables choisies (option).
8. Index, dans l’ordre de création.
9. Vues, chacune après les vues qu’elle cite.
10. Déclencheurs, dans l’ordre de création.
11. `COMMIT;` puis `PRAGMA foreign_keys=ON;`.

Les index viennent après les données (chargement plus rapide) et les déclencheurs en dernier : le chargement ne les déclenche pas. En données seules sur une base existante, au contraire, les déclencheurs, index et contraintes déjà présents dans la base cible s’appliquent pendant le chargement.

### Tables et clés étrangères

L’ordre des tables suit les clés étrangères (`PRAGMA foreign_key_list`) entre tables cochées : une table vient après les tables qu’elle référence. À égalité, l’ordre de création départage. Une référence vers une table non cochée est ignorée.

Les tables liées en cycle (composantes fortement connexes du graphe des clés) sont écrites ensemble, dans leur ordre de création, et un avertissement les nomme. Le chargement de leurs données reste possible grâce à `PRAGMA foreign_keys=OFF` ou, dans une transaction sans ce PRAGMA, grâce à `defer_foreign_keys=ON`. Sans l’un ni l’autre, l’avertissement précise que le chargement peut échouer. Les lignes d’une table qui se référence elle-même suivent le rowid lorsqu’il est accessible. Sans `foreign_keys=OFF` ni transaction, un avertissement signale qu’une ligne peut alors référencer une ligne écrite après elle.

Gardez la désactivation temporaire des clés étrangères si une clé parent tient son unicité d’un index explicite. Cet index est créé après les données et le report des contrôles au COMMIT ne suffit pas en son absence. Après restauration, `PRAGMA foreign_key_check` permet de rechercher les références manquantes, notamment en cas de sélection partielle. Réactiver les clés étrangères ne contrôle pas les lignes déjà chargées.

### Vues

Quand plusieurs vues sont cochées, le module prépare un `SELECT *` sur chacune sans l’exécuter. Le rappel d’autorisation de SQLite indique les vues consultées pendant la préparation. Une vue vient après ses dépendances sélectionnées. À égalité, l’ordre de création départage.

Si une vue ne se prépare pas, par exemple à cause d’une fonction absente, le module le signale et recherche les noms dans le SQL en ignorant les commentaires et les chaînes entre apostrophes. Ce repli peut confondre une colonne avec une vue. En cas de cycle, la première vue restante dans l’ordre de création est émise et le tri reprend. SQLite accepte la définition d’une vue incomplète mais sa lecture peut échouer.

### Texte des CREATE

Chaque objet est recréé avec le texte enregistré par SQLite dans `sqlite_master` : mise en forme et commentaires intérieurs compris. Avec `IF NOT EXISTS`, la clause s’insère après le mot-clé (`CREATE TABLE IF NOT EXISTS …`). SQLite conserve un commentaire `-- …` en fin de texte d’une vue ou d’un index : le point-virgule passe alors à la ligne suivante, d’après `sqlite3_complete`.

Un index ou un déclencheur coché dont la table ou la vue n’est pas cochée reste dans le script, avec un avertissement.

## Format des valeurs

| Type | Écriture |
| --- | --- |
| NULL | `NULL` |
| INTEGER | Entier décimal sur 64 bits, bornes comprises : `-9223372036854775808`, `9223372036854775807`. |
| REAL | Le module essaie 15, 16 puis 17 chiffres significatifs et garde la première écriture relue bit pour bit. À défaut, il utilise une expression exacte. Le point ou l’exposant conserve le type REAL, comme dans `100.0`, `0.1` et `1e+21`. `-0.0` garde son signe. Les infinis s’écrivent `1e999` et `-1e999`. |
| TEXT | Apostrophes doublées dans `'…'`. Les contrôles U+0000 à U+001F, U+007F à U+009F et les séparateurs U+2028 et U+2029 passent par `char(…)` avec 64 arguments au maximum, comme dans `'ligne 1'||char(13,10)||'ligne 2'`. Au-delà de 64 morceaux, un arbre de parenthèses limite la profondeur de l’expression. Dès 4 096 morceaux ou en cas d’UTF-8 invalide, `CAST(X'…' AS TEXT)` restitue les octets dans une base cible UTF-8. |
| BLOB | `X'…'` en hexadécimal majuscule ; `X''` pour un BLOB vide. |

Une conversion des fins de ligne du fichier préserve ainsi les valeurs exportées. Les instructions CREATE, elles, gardent leurs propres fins de ligne.

Les chiffres décimaux d’un réel sont calculés exactement par le module (arithmétique entière), puis arrondis au plus proche. Chaque candidat est contrôlé par `SELECT CAST(?1 AS REAL)`, la conversion qu’applique SQLite au littéral d’un script. Le texte ne dépend donc pas de .NET : il est identique sous PowerShell 5.1 et 7. Certaines DLL relisent mal les très grands ou très petits exposants : la forme exacte `(CAST(m AS REAL)*2^k…)` sert alors, avec une mantisse entière `m` et des facteurs puissances de deux d’au plus 2^52, par exemple `(CAST(4503599627370497 AS REAL)/4503599627370496/…)`. Chaque étape est exacte en binaire, donc la valeur relue l’est aussi.

La relecture est contrôlée avec la DLL qui génère le script. Une autre version de SQLite qui convertirait différemment un littéral pourrait, en théorie, relire un réel au dernier bit près différemment.

## Tables particulières

| Cas | Traitement |
| --- | --- |
| Clé `INTEGER PRIMARY KEY` | La colonne porte le rowid ; lignes écrites dans son ordre. |
| Table avec rowid sans alias | Le rowid est conservé dans une première colonne `rowid` (ou `_rowid_`, `oid` si `rowid` est un vrai nom de colonne). Si les trois noms désignent des colonnes, le rowid n’est pas conservé et un avertissement le signale. |
| WITHOUT ROWID | Colonnes seules, sans rowid. |
| Colonnes générées (VIRTUAL, STORED) et colonnes cachées | Jamais insérées : SQLite les recalcule. |
| STRICT | Texte du CREATE conservé ; chaque valeur garde sa classe de stockage. |
| AUTOINCREMENT | Après les données, `DELETE FROM "sqlite_sequence" WHERE "name" IN (…)` puis `INSERT INTO "sqlite_sequence"` des compteurs des tables cochées. Sans l’option, le compteur repart de la plus grande clé chargée. La table `sqlite_sequence` elle-même n’est jamais créée par le script : SQLite la crée avec la première table AUTOINCREMENT. |
| Tables virtuelles | `CREATE VIRTUAL TABLE` seul, après les tables ordinaires. Un avertissement signale l’omission des données. Le module SQLite recrée ses tables auxiliaires (`ft_data`, `ft_idx`…). Rechargez le contenu séparément, par exemple avec `INSERT INTO ft SELECT …`. Avant SQLite 3.37, le repérage des auxiliaires repose sur le préfixe et les suffixes connus de l’explorateur. |
| Objets internes | `sqlite_sequence` (sauf ses lignes, voir plus haut), `sqlite_stat1` à `sqlite_stat4` et les index automatiques ne sont pas scriptés. Lancez `ANALYZE` après le chargement si besoin. |

Le script ne fixe pas les réglages propres au fichier : encodage, taille de page, `user_version`, `application_id`, mode de journal, `auto_vacuum`.

## Destination

**Fichier `.sql`**. Le document propose un nom horodaté dans le dossier de la base, par exemple `ventes_20261220_103000.sql` ou `ventes_clients_20261220_103000.sql`. **Parcourir…** ouvre le sélecteur de fichiers. Le chemin doit être local et se terminer par `.sql`. Le serveur refuse les chemins des bases ouvertes, de leurs annexes et les noms réservés de Windows. Il écrit en flux en UTF-8 sans BOM dans un fichier temporaire du même dossier (`.nom.sql.<travail>.partiel`). Il déplace ce fichier à la fin ou remplace la destination après confirmation. Si la génération échoue ou est interrompue avant le remplacement, la destination reste intacte. Un fichier temporaire préexistant est préservé.

**Aperçu et presse-papiers**. Le texte arrive par morceaux dans les paquets de progression, puis s’affiche dans un éditeur SQL en lecture seule, avec **Copier dans le presse-papiers**. La limite de 4 194 304 unités UTF-16 borne la mémoire nécessaire à l’éditeur et à la copie. Au-delà, la génération s’arrête avec un message et un bouton **Enregistrer dans un fichier**. Le document vérifie que la longueur reçue égale celle que le serveur a comptée.

## Progression et interruption

Le serveur signale le début, la fin du comptage et la fin de la génération. Entre ces étapes, il envoie la progression toutes les 150 ms environ ou dès que 65 536 caractères d’aperçu sont prêts. La barre rapporte les objets écrits et les lignes lues aux totaux comptés dans la même transaction. Chaque `INSERT` regroupe au plus le nombre de lignes choisi. Après chaque ligne, le module termine aussi l’instruction si elle atteint 1 048 576 unités UTF-16. Une ligne volumineuse peut donc dépasser ce seuil.

**Arrêter** interrompt la lecture SQLite en cours (`sqlite3_interrupt`) et la génération entre deux lignes. Le serveur annule la transaction de lecture et supprime le fichier temporaire. Fermer le document pendant une génération demande confirmation, l’interrompt et attend sa fin. Si l’écriture d’un paquet de progression échoue, la génération s’arrête aussi.

## Route de génération

`POST /api/modules/scripts/generer` reçoit un objet JSON :

| Champ | Valeur |
| --- | --- |
| `id` | Session de la base, comme pour les autres routes. 404 si elle est introuvable. |
| `travail` | 16 à 64 chiffres hexadécimaux minuscules choisis par le client ; sert à `interrompre`. |
| `tables`, `vues`, `index`, `declencheurs` | Tableaux de noms, tels que les renvoie `objets`. À défaut de correspondance exacte, la casse des lettres ASCII est ignorée, comme dans SQLite. Un nom inconnu termine le flux par « Objet introuvable ». |
| `schema`, `donnees` | Booléens, vrais par défaut ; au moins l’un des deux. |
| `existants` | `aucun` (par défaut), `si-absent` ou `remplacer`. |
| `transaction`, `clesEtrangeres`, `sequence` | Booléens, vrais par défaut. `clesEtrangeres` ajoute `PRAGMA foreign_keys=OFF` puis `ON`. |
| `lignesParInsert` | Entier de 1 à 1 000, 100 par défaut. |
| `chemin` | Fichier `.sql` de destination. Sans `chemin`, le texte part dans le flux (champ `texte` des paquets). |
| `remplacer` | Booléen : remplace un fichier existant après confirmation de l’utilisateur. |

Une entrée invalide donne 400 avec `erreur`, avant toute lecture. Si `chemin` désigne un fichier existant sans `remplacer`, la réponse vaut `{confirmer:true, chemin}` : recueillez l’accord explicite de l’utilisateur avant de répéter la demande avec `remplacer:true`.

Sinon la réponse est un flux NDJSON (`application/x-ndjson`, transfert segmenté), un objet JSON par ligne. Exemple simplifié, avec des valeurs illustratives :

```json
{"etape":"donnees","objet":"commandes","objets":6,"totalObjets":11,"lignes":4096,"totalLignes":10005,"caracteres":262144}
{"fin":true,"messages":[],"tables":6,"vues":2,"index":3,"declencheurs":0,"lignes":10005,"avertissements":[],"chemin":"D:\\Données\\ventes_20261220_103000.sql","octets":812345,"caracteres":801234,"instructions":131,"dureeMs":420}
```

- `etape` vaut `lecture`, `suppression`, `tables`, `donnees`, `sequence`, `index`, `vues`, `declencheurs` puis `fin`. `objet` nomme l’objet en cours.
- En aperçu, les paquets portent aussi `texte` : concaténez-les dans l’ordre. Le bilan donne `caracteres`, la longueur totale à retrouver.
- Le dernier paquet porte toujours `messages`. Un bilan contient `fin:true` ; un échec contient `erreur`, `interrompue` (vrai après `interrompre`) et `tropGrand` si l’aperçu dépasse sa limite. Un flux sans l’un ni l’autre est incomplet.

`POST /api/modules/scripts/interrompre` reçoit `{travail}` et renvoie `{interrompu}`, faux si aucune génération de ce nom n’est en cours. `GET /api/modules/scripts/objets?id=…` renvoie le catalogue décrit dans [API.md](API.md#routes).
