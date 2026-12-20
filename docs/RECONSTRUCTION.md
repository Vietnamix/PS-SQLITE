# Reconstruire une table

Le module intervient quand le concepteur de table ne peut pas appliquer un changement par un simple ALTER. Les trois [routes de reconstruction](API.md#reconstruction-de-table) utilisent la connexion de la session sur son thread propriétaire. Une transaction ouverte sur cette connexion doit être terminée avant le plan comme avant l’exécution.

## Lire le plan

Le serveur valide une seule définition CREATE TABLE, sous un nom provisoire unique, et lit ses colonnes dans une base en mémoire. Les noms de colonnes ne sont jamais interprétés comme des expressions. Une source inexistante, une cible inconnue, générée, omise ou répétée et une seconde instruction sont refusées.

Le plan copie les pages de la session en mémoire avec l’API de sauvegarde de SQLite, y compris les objets temporaires s’il y en a. Il répète la procédure sur ces données puis annule la transaction d’essai. Il n’écrit aucun fichier de sécurité. Prévoir de la mémoire pour la base, la nouvelle table, les index et la transaction d’essai. Une grande base peut rendre le plan coûteux. L’identifiant de travail permet de l’interrompre.

Le tableau `avertissements` signale notamment un CHECK, un NOT NULL ou une unicité déjà violés, un index impossible à recréer, une vue invalide ou des clés étrangères incohérentes. Après un échec de copie des lignes, la répétition poursuit les contrôles de structure sur la table vide. Des défauts supplémentaires peuvent donc n’apparaître qu’après correction du premier. Une modification ultérieure des données ou du schéma peut changer le résultat. Relire le plan après une correction.

## Exécuter

Après confirmation explicite, le moteur prépare la copie de sécurité. Il compare le compteur `data_version` relevé avant la préparation à celui lu sous verrou. Si une autre session a validé des modifications dans cet intervalle, il demande de recommencer. Une base occupée produit un message dédié après l’attente sur verrou de la connexion.

| Étape | Opération |
| --- | --- |
| 1 | Mémoriser les réglages, suspendre les clés étrangères hors transaction et désactiver le mode historique de renommage si nécessaire. |
| 2 | Prendre le verrou d’écriture avec `BEGIN IMMEDIATE`. |
| 3 | Appliquer les renommages de colonnes non ambigus pris en charge puis relever les objets de `sqlite_master`. |
| 4 | Créer la table provisoire dans le schéma demandé. |
| 5 | Copier les données par `INSERT OR ABORT … SELECT` et reporter le maximum historique d’AUTOINCREMENT. |
| 6 | Retirer les déclencheurs et vues concernés, puis supprimer l’ancienne table et ses index. |
| 7 | Renommer la table provisoire sous le nom initial. |
| 8 | Recréer les index explicites et les déclencheurs des tables. Les contraintes de la nouvelle définition produisent leurs propres index automatiques. |
| 9 | Recréer les vues et leurs déclencheurs, contrôler les références, puis appliquer le nouveau nom éventuel par ALTER natif. |
| 10 | Si les clés étaient actives, exécuter `foreign_key_check` sur tout le schéma. Toute ligne, même issue d’une violation antérieure, annule l’opération. |
| 11 | Valider après le dernier contrôle d’interruption. |
| 12 | Rétablir les réglages initiaux, y compris après un retour arrière ou une interruption. |

Le journal de transaction doit être actif et les contraintes CHECK respectées. Le moteur refuse `journal_mode=OFF` et `ignore_check_constraints=ON`. Une demande d’arrêt cible le travail identifié, même dans la file. Elle utilise `sqlite3_interrupt` sur la connexion active. Une erreur avant validation entraîne un retour arrière. Les éventuelles lignes fautives figurent dans `verificationCles`, avec un rowid nul pour une table WITHOUT ROWID. Si les clés étaient désactivées, elles le restent et le contrôle est omis.

### Lignes et dépendances

Les colonnes générées sont recalculées. Les cibles à source nulle sont omises pour laisser SQLite appliquer leur défaut. Quand aucune valeur ne peut être fournie, le premier défaut est exprimé dans le SELECT pour produire une ligne par ligne source. Le moteur impose ABORT pour éviter qu’un IGNORE ou un REPLACE déclaré dans la table ne fasse disparaître des lignes.

Le moteur conserve le rowid lorsqu’il reste accessible et que la nouvelle clé entière ne reçoit pas une autre valeur explicite. Il distingue le véritable alias INTEGER PRIMARY KEY du cas INTEGER PRIMARY KEY DESC avec index. Si les trois noms `rowid`, `_rowid_` et `oid` sont masqués et qu’il n’y a aucun alias, il refuse la reconstruction. Une table WITHOUT ROWID n’a pas cet identifiant. Pour AUTOINCREMENT, la valeur déjà atteinte dans `sqlite_sequence` est conservée si elle dépasse les identifiants recopiés.

Les vues liées sont recherchées par noms dans le texte SQL, puis de proche en proche dans les autres vues. Le moteur inclut les déclencheurs de la table, ceux qui la citent depuis d’autres tables et ceux des vues concernées. Cette sélection prudente peut inclure une mention homonyme ou un littéral. Les objets sont retirés avant le DROP pour éviter qu’ALTER ne tente de résoudre une vue ou un déclencheur pendant l’absence de la table. Leurs déclarations sont qualifiées par schéma à la recréation.

La préparation d’un SELECT sur chaque vue et d’un EXPLAIN de l’événement des déclencheurs contrôle les références sans exécuter les déclencheurs. Le module vérifie aussi les noms disparus entre guillemets doubles dans les index et vues, ainsi que les colonnes disparues de UPDATE OF. Ces contrôles ne prouvent pas que la logique métier des objets reste identique après changement de types, de noms ou de collations.

### Versions de SQLite

- Le catalogue passe par `sqlite_master`. Pour main, les fonctions du socle choisissent les PRAGMA de colonnes et de tables disponibles. Les colonnes générées nécessitent la version 3.31 et STRICT la version 3.37.
- À partir de 3.25, si une source disparaît au profit d’une seule cible nouvelle, RENAME COLUMN met à jour les références avant leur relevé. Les autres correspondances servent à la copie. Le module ne substitue pas aveuglément des mots dans les définitions SQL.
- Le renommage final intervient après restauration des objets. Avant 3.25, un renommage avec vues ou déclencheurs concernés est refusé. Avant 3.26, il est également refusé en présence de clés étrangères entrantes ou autoréférentes à réécrire puisque les clés sont temporairement désactivées. Reconstruire sous le même nom reste possible. Le mode `legacy_alter_table` est sauvegardé et restauré à partir de 3.25.2.
- La variable de test `PSSQLITE_SIMULER_VERSION` abaisse les capacités vues par le module. La DLL système reste celle de Windows.

## Copie de sécurité

La destination par défaut est `%LOCALAPPDATA%\PS-SQLITE\copies`. Définir `PSSQLITE_COPIES` sur un dossier local absolu pour la changer. Le module estime l’espace nécessaire à partir du nombre et de la taille des pages, avec une marge de 1 Mio. Les droits et l’espace réellement disponibles restent vérifiés lors de la copie. L’estimation ne réserve pas la place pour la reconstruction elle-même.

À partir de 3.27, `VACUUM INTO ?` reçoit le chemin par paramètre. L’autorisateur permet l’attachement interne uniquement pendant cette instruction du moteur, puis la protection habituelle est rétablie. Avant 3.27, l’API de sauvegarde copie 256 pages à la fois depuis la connexion propriétaire. Les deux méthodes incluent les données validées du journal WAL. Une copie est une base SQLite autonome. La version compactée peut avoir une disposition de pages différente.

Le module rouvre le fichier provisoire avant de le publier sous la forme `pssqlite-EMPREINTE-AAAAMMJJ-HHMMSS+BASE+TABLE+IDENTIFIANT.sqlite`. L’empreinte de 20 chiffres hexadécimaux est calculée à partir du chemin absolu de la base en majuscules. La date et l’heure sont en UTC et l’identifiant est un GUID encodé en Base64 URL sans remplissage. Les fragments de la base (extension comprise) et de la table conservent les lettres, les chiffres décimaux, le point et le trait d’union. Les autres caractères deviennent des traits de soulignement.

Le chemin absolu est limité à **259 caractères** sous Windows PowerShell 5.1 et PowerShell 7. Chaque fragment contient de 1 à 16 caractères, selon la place disponible. Le dossier peut occuper jusqu’à 179 caractères, hors séparateur final. Au-delà, le plan signale que la copie est impossible et l’exécution demande de choisir un dossier plus court ou de donner un accord explicite pour continuer sans copie.

Après publication, la purge conserve au plus **dix copies par base pendant trente jours**, toutes tables confondues, selon la date de dernière modification UTC. Le même quota s’applique aux noms conformes des deux formats, y compris les anciens noms dont le chemin dépasse 259 caractères. Un fichier inaccessible peut subsister jusqu’à une purge ultérieure. La copie terminée reste disponible si la reconstruction échoue.

Pour une base en mémoire, une table temporaire, une destination indisponible ou un espace insuffisant, l’exécution est bloquée. L’utilisateur peut accepter explicitement de continuer sans protection avec `sansCopie:true`. Ce paramètre saute entièrement la copie. Le module ne relance jamais une opération de lui-même sans copie.
