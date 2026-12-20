# Maintenance de la base

Clic droit sur une base dans l’explorateur, puis **Maintenance…** : le document « Maintenance · nom de la base » s’ouvre. Il n’y a qu’un document par base : le rouvrir ramène le même, avec ses derniers résultats.

Clic droit sur une table ou sur un index : **Reconstruire les index (REINDEX)** et **Analyser (ANALYZE)** portent sur cet objet seul. Le document de maintenance de la base s’ouvre au besoin et affiche le résultat dans sa partie « Statistiques et index ». Les index créés par SQLite pour les contraintes (`sqlite_autoindex_…`) n’ont pas de menu : ils sont reconstruits ou analysés avec leur table.

Le document a un en-tête et quatre parties : Intégrité, Statistiques et index, Compactage, Journal WAL.

## En-tête

L’en-tête donne l’état de la base : fichier, taille, nombre et taille des pages, pages libres, mode de journal et taille du fichier `-wal`, mode `auto_vacuum`, nombre de lignes de `sqlite_stat1` et de `sqlite_stat4`, version de SQLite. **Actualiser** relit cet état, qui est aussi relu après chaque opération. Des bandeaux signalent une base en lecture seule, une transaction ouverte qui empêche le VACUUM, ou une base illisible ; dans ce dernier cas, les contrôles d’intégrité restent possibles.

## Déroulement des opérations

- Chaque opération ouvre sa propre connexion à la base, sur un thread à part, et la ferme à la fin. L’explorateur, les fenêtres de requête et les autres documents restent utilisables pendant ce temps. Les contrôles d’intégrité ouvrent cette connexion en lecture seule.
- La connexion dédiée demande à SQLite un cache de pages de 128 Mio pour limiter les relectures des index pendant `integrity_check`. SQLite alloue la mémoire au fil des lectures et la libère à la fermeture.
- Une seule opération à la fois par document : les autres boutons restent désactivés jusqu’à la fin. Une barre de progression indique l’opération et le temps écoulé. L’onglet du document montre l’indicateur d’exécution, puis le résultat et la durée de la dernière opération dans la barre d’état. Quitter la page pendant une opération demande une confirmation au navigateur.
- **Arrêter** interrompt l’opération. Une opération qui écrit est alors annulée par SQLite : la base reste dans son état d’avant. Deux phases ne s’interrompent pas : l’attente d’un verrou tenu par une autre connexion (5 secondes au plus) et la recopie finale du VACUUM dans le fichier d’origine. Un arrêt demandé pendant cette recopie arrive trop tard : le VACUUM va à son terme et le document le signale.
- Fermer le document pendant une opération demande une confirmation, puis arrête l’opération. Fermer la base dans l’explorateur l’arrête aussi. Si la page se ferme ou si le serveur s’arrête, le serveur arrête l’opération dès qu’il ne peut plus envoyer le paquet de progression, émis chaque seconde.
- Comme toutes les connexions de PS-SQLITE, la connexion dédiée attend au plus 5 secondes un verrou tenu par une autre connexion. Au-delà, l’opération échoue avec un message SQLITE_BUSY qui dit quoi faire.

## Intégrité

| Bouton | Contrôle |
| --- | --- |
| **Vérification rapide (quick_check)** | `PRAGMA quick_check(N)` : structure des pages et des enregistrements, contraintes NOT NULL et CHECK, types des tables STRICT. |
| **Vérification complète (integrity_check)** | `PRAGMA integrity_check(N)` : en plus, chaque index est comparé à sa table et les contraintes UNIQUE sont vérifiées. Plus long. |
| **Clés étrangères (foreign_key_check)** | `PRAGMA foreign_key_check` : lignes dont la clé étrangère ne trouve pas de ligne parente. |

**Nombre maximal d’erreurs** (de 1 à 10 000, 100 par défaut) : SQLite arrête quick_check et integrity_check après ce nombre d’erreurs ; la liste de foreign_key_check s’arrête au même nombre. Le rapport signale alors que la limite est atteinte et qu’il peut rester d’autres erreurs.

Le rapport affiche :
- « Aucun problème », avec le contrôle et sa durée, quand SQLite répond `ok` ou ne trouve aucune ligne orpheline ;
- sinon le nombre de problèmes et un tableau. Pour quick_check et integrity_check : nature, objet concerné et message de SQLite. L’objet est retrouvé d’après la page racine citée par le message (`Tree 5 page 12 cell 0: …`) ou d’après le nom cité (`row 3 missing from index ix`, `NULL value in t.x`). Natures : structure des pages, index, NOT NULL, type (STRICT), CHECK, pages libres ou orphelines, base illisible, autre ;
- pour foreign_key_check : table, `rowid` de la ligne fautive (« sans rowid » pour une table WITHOUT ROWID), clé étrangère (colonnes, table parente et colonnes référencées, ou « clé primaire ») et valeurs de la ligne fautive. Une clé étrangère dont la table parente n’a ni clé primaire ni index UNIQUE sur les colonnes référencées empêche SQLite de vérifier : elle apparaît comme un problème de schéma (« foreign key mismatch »).

Une base trop abîmée pour être lue (fichier qui n’est pas une base, pages illisibles) donne un problème « Base illisible » avec le message de SQLite, plutôt qu’un échec du contrôle.

Chaque contrôle lit un instantané des données validées. Les messages, le catalogue et les valeurs des clés étrangères correspondent ainsi au même état de la base. Si les trois noms `_rowid_`, `rowid` et `oid` sont masqués par des colonnes, le rapport conserve le numéro fourni par SQLite et omet les valeurs impossibles à retrouver avec certitude. Les contrôles sont permis en lecture seule.

## Statistiques et index

| Bouton | Effet |
| --- | --- |
| **ANALYZE** | `ANALYZE main` : recalcule les statistiques de toutes les tables et de tous les index, dans `sqlite_stat1` et, si le moteur la gère, `sqlite_stat4`. La première exécution crée `sqlite_stat1` ; l’explorateur relit alors le schéma. |
| **PRAGMA optimize** | Réanalyse seulement les tables qui en ont besoin : tables indexées sans statistiques, ou qui ont beaucoup changé depuis la dernière analyse. Le résultat liste les tables réanalysées, ou indique qu’il n’y avait rien à faire. |
| **REINDEX** | Reconstruit tous les index de la base. Le résultat donne le nombre d’index reconstruits. |

Par objet : REINDEX d’une table reconstruit tous ses index, REINDEX d’un index le reconstruit seul ; ANALYZE d’une table analyse tous ses index, ANALYZE d’un index l’analyse seul, et le résultat donne en plus le nombre de lignes de l’objet dans `sqlite_stat1` et `sqlite_stat4`. Une table virtuelle est refusée : SQLite ne lui associe ni index à reconstruire ni statistiques.

`PRAGMA optimize` et la connexion dédiée : avant SQLite 3.46, cette commande n’examine que les tables dont un index a servi aux requêtes de la connexion qui l’exécute, donc aucune sur une connexion neuve. Le module prépare, sans l’exécuter, une requête d’égalité sur la première colonne de chaque index (`SELECT 1 FROM t WHERE c = ?`), ce qui signale ces index à SQLite, puis SQLite choisit seul les tables à réanalyser. Le résultat donne le nombre de requêtes ainsi préparées (« Index examinés »). À partir de 3.46, le module passe en plus le masque `0x10002`, qui demande d’examiner toutes les tables.

## Compactage

Le tableau donne la taille du fichier, les pages (nombre et taille) et les pages libres : l’état actuel, puis l’avant et l’après de la dernière opération, ou la base et sa copie compacte après un VACUUM INTO.

### VACUUM

**VACUUM…** reconstruit la base dans un fichier temporaire puis la recopie dans le fichier d’origine : les pages libres disparaissent, les pages à moitié vides sont regroupées et le fichier rétrécit.

- Une confirmation est toujours demandée. Elle rappelle la taille de la base et les conséquences : écritures bloquées pendant l’opération, lectures aussi pendant la recopie finale, `rowid` des tables sans INTEGER PRIMARY KEY explicite susceptibles de changer, espace disque nécessaire. Le serveur refuse un VACUUM demandé sans cet accord.
- **auto_vacuum après le VACUUM** propose Inchangé, NONE, FULL ou INCREMENTAL. Le passage entre NONE et un mode de récupération automatique exige de reconstruire les tables existantes. SQLite peut appliquer directement une bascule entre FULL et INCREMENTAL, même si le VACUUM qui suit est interrompu.
- Prévoyez jusqu’à la taille de la base dans le dossier temporaire du compte, puis autant sur le disque de la base pour le journal. Le document indique l’espace disponible et retient la plus grande des deux tailles, celle du fichier principal et celle des pages logiques. En WAL, certaines pages peuvent encore se trouver uniquement dans le journal.
- Une transaction ouverte sur cette base dans une fenêtre de requête ou sur la connexion de l’explorateur bloque le VACUUM : le bouton est désactivé avec le motif. Validez (COMMIT) ou annulez (ROLLBACK) cette transaction, puis relancez.
- Une transaction ouverte ailleurs (autre page, autre programme) n’est pas visible d’avance : SQLite attend 5 secondes, puis le VACUUM échoue avec SQLITE_BUSY et le message l’explique (« Le VACUUM a besoin d’un accès exclusif à la base… »). La base n’est pas modifiée.
- En mode WAL, le VACUUM passe par le journal. Le fichier de la base rétrécit dès la fin si le point de contrôle automatique a pu tout recopier, mais le fichier `-wal` garde au moins la taille de la base compactée jusqu’à un point de contrôle TRUNCATE (partie « Journal WAL »).

### Copie compacte (VACUUM INTO)

Écrit une copie compactée de la base dans un nouveau fichier ; la base n’est pas modifiée.

- Le fichier est proposé dans le dossier de la base, avec un nom horodaté : `ventes.sqlite` donne `ventes_compacte_20261220_103000.sqlite`. **Parcourir…** choisit un autre dossier ou un autre nom. Extensions admises : `.sqlite`, `.sqlite3`, `.db`, `.db3`, `.bak`. Après une copie, l’heure d’un nom horodaté est mise à jour pour la copie suivante.
- Mêmes règles que la sauvegarde : la destination ne peut être ni la base elle-même ni ses fichiers `-wal`, `-shm` ou `-journal`, et doit se trouver sur un disque local. Un fichier existant n’est remplacé qu’après confirmation.
- Le serveur réserve un nom aléatoire dans le dossier de destination (`.….partiel`). Il ouvre la copie pour relever ses pages avant de la livrer. Le remplacement utilise `File.Replace` sans suppression préalable de l’ancienne copie. Si un fichier annexe de la destination existe, la livraison échoue pour éviter de réutiliser un ancien journal. Choisissez alors un autre nom.
- La copie reflète le dernier état validé, y compris les écritures encore dans le journal `-wal`. Elle est en mode de journal DELETE même si la base est en WAL (constaté avec SQLite 3.43.2).
- VACUUM INTO demande SQLite 3.27 ou plus récent. Avant, la partie est désactivée avec l’explication, et **Sauvegarder la base…** reste le moyen de copier la base.

### Vacuum incrémental

Proposé seulement quand `auto_vacuum` vaut INCREMENTAL ; sinon, le document indique le mode de la base et comment activer INCREMENTAL (le choisir pour un VACUUM). **Libérer les pages** lance `PRAGMA incremental_vacuum(N)`, qui rend au système N pages libres sans réécrire la base ; 0 les rend toutes. Le résultat donne les pages libres avant et après, et le nombre de pages libérées.

## Journal WAL

Cette partie n’est active que si `journal_mode` vaut WAL ; sinon, elle indique le mode de journal de la base. Les quatre boutons lancent `PRAGMA wal_checkpoint(mode)` :

| Mode | Effet |
| --- | --- |
| PASSIVE | Recopie ce qui peut l’être, sans attendre ni bloquer les autres connexions. |
| FULL | Attend la fin de l’écriture en cours, bloque les nouvelles écritures et recopie tout le journal. |
| RESTART | Comme FULL, puis attend la fin des lectures pour que le journal reparte de son début. |
| TRUNCATE | Comme RESTART, puis ramène le fichier `-wal` à zéro octet. |

Le résultat donne les trois nombres rendus par SQLite, chacun avec son explication, et la taille du fichier `-wal` avant et après :
- **Bloqué** : 1 si le point de contrôle n’a pas pu aller au bout parce qu’une autre connexion lisait ou écrivait (FULL, RESTART et TRUNCATE attendent d’abord 5 secondes) ; 0 sinon ;
- **Trames du journal** : nombre de trames présentes dans le fichier `-wal`, une page modifiée par trame ;
- **Trames recopiées** : nombre de ces trames déjà reportées dans la base. Quand il égale le nombre de trames du journal, la base contient toutes les écritures validées.

Après un TRUNCATE réussi, le journal est vide : SQLite rend 0 trame et 0 trame recopiée. Un point de contrôle ne perd jamais d’écriture validée ; interrompu, il laisse simplement les trames non recopiées dans le journal.

## Lecture seule

Sur une base ouverte en lecture seule, ou quand le serveur est lancé avec `-LectureSeule`, seuls les trois contrôles d’intégrité sont permis. ANALYZE, PRAGMA optimize, REINDEX, VACUUM, VACUUM INTO, vacuum incrémental et point de contrôle sont désactivés dans le document et dans les menus des tables et des index, avec le motif, et le serveur les refuse. VACUUM INTO ne modifie pas la base, mais il écrit un fichier : il suit la règle commune de ce module, qui ne permet en lecture seule que les contrôles. Pour copier une base ouverte en lecture seule, utilisez **Sauvegarder la base…**, permise dans ce mode.

## Versions de SQLite

| Point | Version | Traitement |
| --- | --- | --- |
| VACUUM INTO | 3.27.0 | Désactivé avant, avec le motif et la version présente ; le serveur refuse la route avec le même texte. |
| `PRAGMA optimize`, bit `0x10000` (toutes les tables) | 3.46.0 | Avant : signalement des index puis masque `0xfffe`. À partir de 3.46 : masque `0x10002`, en plus du signalement. |
| Messages d’integrity_check | | Plusieurs erreurs dans une même ligne, séparées par des sauts de ligne (constaté avec 3.43.2), ou une erreur par ligne : les deux formes sont lues. Le format récent `Tree N page M …` cite la page racine, d’où l’objet ; le format ancien `On tree page M …` cite la page fautive, et l’objet reste alors indéterminé. |
| Tables STRICT | 3.37.0 | Les messages de type (`TEXT value in t.x`) sont classés « Type (STRICT) ». |
| `sqlite_stat4` | selon la compilation | N’existe que si la DLL est compilée avec `SQLITE_ENABLE_STAT4` ; sinon l’état indique « absente ». |

Sous Windows 10 (SQLite 3.23 à 3.29 selon les versions relevées), VACUUM INTO n’est donc disponible qu’à partir de la 3.27 ; tout le reste du module fonctionne dès la 3.23.

## Limites

- Pas d’avancement chiffré : SQLite ne dit pas quelle part d’un contrôle ou d’un VACUUM est faite ; seul le temps écoulé s’affiche.
- **Arrêter** n’agit ni pendant l’attente d’un verrou (5 secondes au plus) ni pendant la recopie finale du VACUUM.
- VACUUM INTO vérifie que la copie s’ouvre et relève ses pages, sans contrôle d’intégrité : ouvrez la copie dans l’explorateur et lancez quick_check pour la vérifier.
- La fermeture d’une session par l’API (`/api/fermer`) n’arrête pas une opération en cours : l’interface l’arrête d’abord par la route `interrompre`.

Routes : voir [Maintenance](API.md#maintenance) dans API.md.
