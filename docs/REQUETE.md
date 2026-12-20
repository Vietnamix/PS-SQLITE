# Fenêtre de requête SQL

Choisissez une base dans l’explorateur puis **Nouvelle requête** dans la barre d’outils ou dans le menu de la base. Ctrl+N et Ctrl+Alt+N ouvrent aussi un onglet. Le second raccourci est utile quand le navigateur réserve le premier.

Chaque onglet possède sa propre connexion. Le serveur reprend le chemin et le mode de la base. La lecture seule reste imposée même si le client demande une connexion en écriture. L’astérisque indique une différence avec le texte initial, ouvert ou enregistré. Exécuter ne marque pas le texte comme enregistré.

## Éditeur et fichiers

Les numéros de ligne restent visibles pendant le défilement. Les mots-clés SQLite apparaissent en bleu, les chaînes en rouge, les commentaires en vert, les fonctions en magenta et la ponctuation en gris. Tab insère une tabulation ; sur une sélection de plusieurs lignes, Tab et Maj+Tab ajoutent ou retirent un retrait. Hors de ce cas, Maj+Tab permet de quitter la zone. Ctrl+Z annule la dernière saisie.

### Rechercher, remplacer, commenter

| Raccourci | Effet |
| --- | --- |
| Ctrl+F | Ouvre la barre de recherche. Le texte choisi sur une seule ligne devient le motif, cherché littéralement (la case **.*** se décoche). |
| Ctrl+H | Ouvre la barre avec le champ de remplacement (pas dans un éditeur en lecture seule). |
| Ctrl+G | Atteindre une ligne par son numéro. |
| Entrée, F3 | Occurrence suivante ; Maj+Entrée ou Maj+F3 : précédente. La recherche reprend au début après la dernière. |
| Échap | Ferme la barre et rend le focus à l’éditeur. |
| Ctrl+K puis Ctrl+C | Commente les lignes choisies (`-- ` au retrait commun). |
| Ctrl+K puis Ctrl+U | Retire ces commentaires. |
| Ctrl+/ (Ctrl+: sur un clavier AZERTY) | Commente ou décommente selon l’état des lignes. |
| Ctrl+Maj+U, Ctrl+Maj+L | Met la sélection en majuscules ou en minuscules. |

Les cases **Aa**, **Mot** et **.*** règlent le respect de la casse, le mot entier et l’expression régulière (syntaxe JavaScript). Toutes les occurrences sont surlignées, l’occurrence courante plus fortement, et le compteur indique « 3 sur 12 résultats ». En mode expression régulière, `$1` dans le remplacement reprend le premier groupe ; en mode texte, le remplacement est inséré tel quel. **Tout remplacer** forme une seule étape d’annulation : Ctrl+Z dans l’éditeur rétablit le texte d’avant. Les commentaires, les retraits et la casse s’annulent de la même façon.

### Autocomplétion

L’éditeur propose des noms pendant la saisie, d’après le catalogue de la base active :

- après `FROM`, `JOIN`, `INTO`, `UPDATE` ou une virgule de la liste `FROM` : les tables et les vues ;
- après un alias ou un nom de table suivi d’un point (`c.`) : les colonnes de cette table, avec leur type ;
- ailleurs : d’abord les colonnes des tables citées dans l’instruction courante, même après le curseur, puis les alias, les tables, les mots-clés et les fonctions.

La liste s’ouvre après un point ou dès deux caractères. **Ctrl+Espace** l’ouvre à tout moment. Les flèches, Page précédente et Page suivante choisissent, **Entrée** ou **Tab** insèrent, **Échap** ferme. La comparaison ignore la casse et les accents. Un nom qui l’exige est inséré entre guillemets doubles, par exemple `"Données été"` ou `"order"`. Aucune proposition n’apparaît dans une chaîne, un nom cité ou un commentaire, ni après un alias inconnu.

### Historique des requêtes

Chaque exécution d’une fenêtre SQL est notée : l’instruction réellement exécutée (texte entier, sélection ou instruction courante), la base, la date, la durée, le nombre de lignes lues ou la première erreur. Les validations et annulations de transaction le sont aussi ; le plan estimé (Ctrl+L), qui n’exécute rien, ne l’est pas. **Historique** dans la barre d’outils ouvre la liste, la plus récente en tête et limitée par défaut à la base active ; **Toutes les bases** élargit la liste, le champ de filtre cherche dans le texte SQL. **Ouvrir** ou un double-clic reprend la requête dans un nouvel onglet sans l’exécuter ; **Copier** la place dans le presse-papiers. **Vider l’historique** efface tout après confirmation.

Le fichier est `%LOCALAPPDATA%\PS-SQLITE\historique.jsonl`, une ligne JSON par exécution, commun à toutes les instances. Il garde les 5 000 dernières entrées ; un texte de plus de 100 000 caractères y est tronqué. Il contient le texte SQL tel quel, valeurs littérales comprises : lancez le script avec `-SansHistorique` pour ne rien écrire (ce paramètre coupe aussi les [brouillons](#brouillons)). La variable d’environnement `PSSQLITE_HISTORIQUE` désigne un autre fichier, ce que font les essais automatiques et le banc.

**Ouvrir** charge un fichier SQL dans la requête active après accord si le texte a changé. La connexion et une éventuelle transaction restent ouvertes. **Enregistrer** ou Ctrl+S écrit le texte entier en UTF-8 sans BOM. Au premier enregistrement ou avec **Enregistrer sous…** (Ctrl+Maj+S), choisissez un dossier et saisissez le nom complet avec son extension `.sql` ou `.txt`. Le serveur demande confirmation avant chaque remplacement. Même sur une base en lecture seule, vous pouvez enregistrer le texte dans un fichier local accessible en écriture.

L’ouverture reconnaît UTF-8 avec ou sans BOM et UTF-16 dans les deux ordres d’octets. Sans BOM, les zéros alternés permettent de repérer un texte UTF-16 usuel. Un texte sans BOM non reconnu et invalide en UTF-8 est lu en Windows-1252. Les fins de ligne deviennent LF. Le corps JSON d’enregistrement ou d’exécution reste limité à 1 Mio.

L’onglet affiche le nom du fichier. Pour conserver un titre personnalisé, double-cliquez sur le titre ou choisissez **Renommer…** dans le menu contextuel. Ce choix vaut jusqu’à la fermeture, sans renommer le fichier. Glissez un onglet sur un autre pour changer l’ordre. Le clic milieu et la croix ferment le document. Le menu permet aussi de fermer les autres documents ou ceux situés à droite. La roue dentée règle la taille, la largeur maximale et le côté de la croix pour tous les documents. Le navigateur conserve ces réglages pour cette adresse locale.

## Exécuter

| Commande | Effet |
| --- | --- |
| **Exécuter**, F5 ou Ctrl+E | Exécute la sélection, ou tout le texte si la sélection est vide. |
| **Exécuter la sélection** | Disponible sur une sélection non vide. Seul le fragment sélectionné est transmis, comme avec F5. |
| **Instruction courante** ou Ctrl+Entrée | Exécute uniquement l’instruction sous le curseur. |
| **Arrêter** | Interrompt le travail en cours sur la connexion de cet onglet. |
| **Plan estimé** ou Ctrl+L | Affiche le [plan d’exécution estimé](#plan-dexécution-estimé) de la sélection, ou de tout le texte, sans rien exécuter. |

L’indication près de F5 annonce la portée de l’exécution. Pendant le traitement, l’éditeur passe en lecture seule et une animation signale l’activité dans l’onglet et au-dessus des résultats, à côté du chronomètre. Pour redimensionner l’éditeur, faites glisser le séparateur ou placez-y le focus puis utilisez les flèches haut et bas, Début ou Fin. Chaque document conserve sa position. Les autres onglets restent utilisables. Le serveur prépare les instructions du lot dans l’ordre avec SQLite. Il s’arrête à la première erreur. Les instructions précédentes peuvent avoir modifié la base. Encadrez le lot avec une transaction explicite pour maîtriser sa validation.

**Résultats** reçoit les lignes par lots et indique le total à la fin de chaque jeu. Laissez **Plafond par jeu** vide pour tout lire, ou indiquez une limite de 1 à 100 000 lignes. La grille ne dessine que les lignes visibles mais conserve les données reçues en mémoire. Utilisez une limite pour les volumes importants. **Arrêter** conserve les lots déjà affichés avec la mention « Lecture incomplète ». F5 pendant la lecture demande son arrêt avant de relancer. SQLite finalise chaque instruction même si vous laissez l’onglet ouvert, sauf l’instruction du dernier jeu plafonné quand il lui reste des lignes, gardée pour [lire la suite](#lire-la-suite). Une transaction explicite peut conserver des verrous jusqu’à sa validation ou son annulation. Le signal de plafond apparaît aussi lorsque le nombre de lignes est exactement égal à la limite, sauf si le serveur a constaté que le jeu était complet (voir [Lire la suite](#lire-la-suite)). **Messages** donne un extrait numéroté de chaque instruction, les lignes affectées directement, la durée côté moteur et l’heure de fin. Un clic sur une erreur ramène au caractère signalé par SQLite ou au début de l’instruction si la position est inconnue. Les positions correspondent au texte exécuté. L’éditeur souligne aussi d’un trait ondulé rouge le mot fautif de la première erreur, jusqu’à la prochaine modification du texte. SQLite ne donne pas de position pour « no such table » ni « no such column » : l’éditeur retrouve alors le nom cité dans l’instruction et l’emplacement porte la mention « (déduit du nom cité) ».

### Lire la suite

Quand le dernier jeu d’un lot s’arrête au plafond et que son instruction ne fait que lire (`SELECT`, `WITH … SELECT`, `VALUES`, selon `sqlite3_stmt_readonly`), le serveur lit une ligne d’avance, sans l’envoyer. Si elle existe, il garde cette instruction préparée ouverte sur la connexion de l’onglet au lieu de la finaliser. La légende du jeu indique « Curseur ouvert », la barre d’état ajoute « · Curseur ouvert » et trois commandes apparaissent sous la légende. Si le jeu s’arrête pile au plafond, l’instruction est finalisée comme avant et la légende indique « Toutes les lignes sont lues » au lieu de « Plafond atteint ».

| Commande | Effet |
| --- | --- |
| **Lire la suite** | Lit les lignes suivantes sans réexécuter la requête, autant que le plafond de l’exécution. Elles s’ajoutent à la grille existante. |
| **Tout lire** | Enchaîne les lectures, par paquets de 100 000 lignes au plus, jusqu’à la fin du jeu. Une confirmation est demandée avant que la grille dépasse 100 000 lignes ; la refuser laisse le curseur ouvert. |
| **Fermer le curseur** | Abandonne la suite et relâche le verrou de lecture. |

Le serveur envoie ces lignes en flux, par lots, comme une exécution. La première est la ligne d’avance déjà lue ; après la dernière envoyée, le serveur lit de nouveau une ligne d’avance. Un curseur ouvert garantit donc qu’il reste au moins une ligne, et la dernière ligne du jeu ferme aussitôt le curseur et son verrou : la légende indique alors « Toutes les lignes sont lues ». Cette ligne d’avance coûte la recherche d’une ligne de plus. Quand la ligne suivante est longue à trouver, par exemple avec un filtre très sélectif sur une grande table, l’exécution ou la lecture dure d’autant plus longtemps, et **Arrêter** reste disponible.

**Arrêter** interrompt une lecture de suite comme une exécution : les lignes reçues restent affichées, l’onglet **Messages** signale l’interruption et le curseur se ferme. Une erreur pendant la lecture le ferme aussi : SQLite reprendrait sinon l’instruction depuis le début et la grille recevrait des doublons. Une erreur ou une interruption pendant la recherche de la ligne d’avance d’une exécution est celle de l’instruction : l’onglet **Messages** l’affiche et le jeu porte la mention « Lecture incomplète ».

La suite n’est pas proposée dans ces cas, qui gardent le comportement précédent :

- l’instruction écrit, `INSERT`, `UPDATE` ou `DELETE … RETURNING` compris : elle est finalisée au plafond comme avant, les modifications sont appliquées en entier et la légende indique « Suite indisponible : l’instruction modifie la base » ;
- le jeu plafonné n’est pas le dernier du lot : les instructions suivantes s’exécutent et la légende indique « Suite indisponible : d’autres instructions suivaient dans le lot ». Seuls des blancs, des commentaires et des points-virgules peuvent suivre l’instruction gardée ;
- l’exécution n’a pas de plafond, ou le jeu n’atteint pas son plafond. Un jeu qui s’arrête pile au plafond est complet et ne garde rien non plus, comme décrit plus haut ;
- l’aperçu du concepteur de jointures et l’appel JSON de la route `executer` sans `flux` (voir [API.md](API.md#fenêtres-de-requête)).

Le curseur se ferme :

- à la prochaine exécution dans l’onglet, quelle qu’elle soit, y compris `COMMIT`, `ROLLBACK` ou `BEGIN` lancés par **Valider**, **Annuler** ou depuis l’éditeur : le serveur le ferme avant de préparer le nouveau lot ;
- dès la dernière ligne du jeu envoyée, après une erreur ou une interruption de lecture ;
- si l’envoi des lignes vers la page est coupé : des lignes comptées comme envoyées pourraient manquer à la grille. La page ferme aussi le curseur quand elle n’a pas reçu toutes les lignes annoncées ;
- après un **Arrêter** reçu pendant un autre travail de l’onglet (état, plan estimé) : SQLite garderait sinon l’interruption en attente et la lecture suivante échouerait ;
- sur demande, par **Fermer le curseur**, ou à l’ouverture d’un fichier SQL dans l’onglet, qui efface les résultats ;
- à la fermeture de l’onglet ou de la base, et à l’arrêt du serveur (**Quitter**, arrêt automatique ou Ctrl+C) ;
- après 10 minutes sans lecture de suite. Chaque lecture relance ce délai ; la consultation de l’état de l’onglet et le plan estimé ne le relancent pas. La page vérifie l’état à l’échéance et la légende indique alors « Curseur fermé après 10 minutes sans lecture ».

Le plan estimé (Ctrl+L) n’exécute rien et laisse le curseur ouvert : **Résultats** garde la grille et ses commandes de suite.

Un curseur ouvert garde une transaction de lecture sur le fichier de la base. En journal classique (`DELETE`, mode par défaut), son verrou partagé empêche les autres connexions, autres onglets compris, de valider une écriture : une connexion PS-SQLITE attend jusqu’à 5 secondes puis échoue avec « database is locked ». En mode WAL, les écrivains continuent, mais un point de contrôle ne peut pas recopier les pages au-delà de l’instantané du lecteur : le fichier `-wal` grossit et un point de contrôle `TRUNCATE` d’une autre connexion échoue tant que le curseur reste ouvert. À l’arrêt, le serveur ferme les curseurs de ses onglets avant son propre point de contrôle. Fermez le curseur dès que la suite ne vous intéresse plus. Le curseur n’empêche pas `COMMIT` dans le même onglet : SQLite l’accepterait avec une lecture en cours, mais le serveur ferme de toute façon le curseur avant chaque exécution de l’onglet. Dans une transaction explicite, la suite voit les modifications non validées de l’onglet, comme les premières lignes.

L’historique ne note que l’exécution : son entrée garde le nombre de lignes lues jusqu’au plafond, sans les lectures de suite.

### Confirmation des instructions destructrices

Avant d’exécuter, la fenêtre SQL repère dans ce qui va partir (texte entier, sélection ou instruction courante) :

- `DELETE` ou `UPDATE` sans `WHERE` au niveau de l’instruction (un `WHERE` dans une sous-requête ne compte pas), y compris après `WITH` ;
- `DROP TABLE`, `DROP VIEW`, `DROP INDEX`, `DROP TRIGGER` ;
- `ALTER TABLE … DROP COLUMN` ;
- `VACUUM`.

Une fenêtre liste alors ces instructions avec leur ligne. **Ne pas exécuter** a le focus et Échap l’active : rien n’est envoyé au serveur. **Exécuter quand même** lance le lot tel quel. Aucune confirmation n’est demandée dans une transaction déjà ouverte (après `BEGIN`) si le lot ne contient ni `COMMIT` ni `END` : `ROLLBACK` reste possible. L’onglet ouvert par **Supprimer…** garde sa propre question et n’en pose pas une seconde.

Le découpage suit la règle de `sqlite3_complete` : chaînes, noms cités et commentaires sont ignorés, et le corps d’un `CREATE TRIGGER` n’est pas pris pour des instructions séparées. `EXPLAIN` et `EXPLAIN QUERY PLAN` ne déclenchent rien. La case **Ne plus demander dans ce navigateur** désactive la confirmation ; elle se réactive dans ⚙, rubrique **Fenêtre SQL**. Ce réglage est propre au navigateur et à l’adresse locale du serveur.

Le cahier des charges proposait de repérer les `DROP` par l’autorisateur de SQLite pendant la préparation. Ce repérage est fait ici par l’analyse des jetons de chaque instruction, avant tout envoi : préparer à l’avance les instructions d’un lot échoue dès que l’une dépend d’une précédente (une table créée puis supprimée dans le même lot). Les instructions portant sur plusieurs tables ne sont pas signalées.

Après l’exécution d’un `CREATE`, d’un `DROP` ou d’un `ALTER`, l’explorateur est relu.

### Plan d’exécution estimé

**Plan estimé** ou Ctrl+L montre comment SQLite compte lire les tables, comme « Afficher le plan d’exécution estimé » de SSMS. La portée est celle de F5 : la sélection si elle n’est pas vide, sinon tout le texte. Dans l’onglet d’une vue, c’est le SELECT de la définition. Le résultat s’affiche dans l’onglet **Plan**, à côté de **Résultats** et **Messages**, et y reste jusqu’au plan suivant : F5 revient aux résultats sans l’effacer.

Rien n’est exécuté. Pour chaque instruction, le serveur prépare seulement `EXPLAIN QUERY PLAN` suivi de l’instruction et lit les lignes décrivant le plan. Un `INSERT`, un `DELETE` ou un `DROP TABLE` passé au plan ne modifie donc rien. C’est pourquoi le plan ne passe pas par la [confirmation des instructions destructrices](#confirmation-des-instructions-destructrices) et n’est pas noté dans l’historique. Il utilise la connexion de l’onglet : une transaction ouverte, les tables créées dans cette transaction et les tables temporaires de l’onglet sont prises en compte. Le mode lecture seule et l’autorisateur restent appliqués : `ATTACH` est refusé comme à l’exécution.

Chaque instruction a son bloc : un extrait numéroté, puis son arbre, construit par les colonnes `id` et `parent` de SQLite. Le triangle devant une étape qui en contient d’autres la replie ou la déplie. Chaque étape porte un badge et une couleur selon sa catégorie ; la légende en tête de l’onglet et l’infobulle de chaque étape en rappellent le sens.

| Badge | Couleur | Catégorie | Repère dans le texte de SQLite |
| --- | --- | --- | --- |
| **SCAN** | orange (alerte) | Parcours complet de la table ou de l’index, ligne par ligne | commence par `SCAN`, sauf `SCAN CONSTANT ROW` |
| **SEARCH** | vert | Accès direct par un index ou par la clé primaire | commence par `SEARCH` |
| **TEMP B-TREE** | bleu | Tri ou regroupement temporaire (ORDER BY, GROUP BY, DISTINCT, UNION) | contient `TEMP B-TREE` |
| **AUTOMATIC INDEX** | rouge, trait épais (alerte forte) | Index temporaire construit à chaque exécution faute d’index permanent | contient `AUTOMATIC` puis `INDEX`, prioritaire sur `SEARCH` |
| **ÉTAPE** | neutre | Structure du plan : CO-ROUTINE, MATERIALIZE, SUBQUERY, COMPOUND, MULTI-INDEX OR, BLOOM FILTER, SCAN CONSTANT ROW… | tout le reste |

La couleur n’est jamais le seul repère : le badge écrit la catégorie. Un **AUTOMATIC INDEX** signale presque toujours un index permanent à créer ; un **SCAN** est normal sur une petite table ou quand toutes les lignes sont utiles.

Une instruction qui échoue n’arrête pas le plan des suivantes. Son bloc affiche l’erreur de SQLite ; un clic ramène au caractère signalé, ou au nom cité pour « no such table ». C’est le cas d’une instruction qui dépend d’une précédente du même texte : `CREATE TABLE t(x); SELECT * FROM t;` donne « no such table: t » pour le SELECT, puisque le CREATE n’a pas été exécuté. Exécutez d’abord les instructions de création, puis demandez le plan.

Certaines instructions n’ont pas de plan et le disent :
- `BEGIN`, `COMMIT`, `CREATE`, `DROP`, `INSERT … VALUES`, `VACUUM`… ne lisent aucune table ;
- `PRAGMA` n’est jamais préparé, même sous `EXPLAIN` : certains, comme `foreign_keys`, agissent dès leur préparation.

Un `EXPLAIN` ou `EXPLAIN QUERY PLAN` déjà écrit devant l’instruction est retiré : le plan est celui de l’instruction qui suit.

#### SQLite antérieure à 3.24

Avant 3.24, `EXPLAIN QUERY PLAN` rend les colonnes `selectid`, `order`, `from` et `detail`, sans `id` ni `parent`. Le serveur lit les colonnes par leur nom et repère ce format. L’onglet Plan affiche alors une liste à plat, dans l’ordre de SQLite, avec les valeurs `selectid`, `order` et `from` de chaque étape et la même mise en couleur (`SCAN TABLE`, `SEARCH TABLE` et `EXECUTE CORRELATED SCALAR SUBQUERY` y sont reconnus). Windows 10 fournit parfois une 3.23 : ce repli n’a été vérifié qu’avec des lignes d’essai, faute d’une telle DLL sur le poste de développement. La simulation `PSSQLITE_SIMULER_VERSION` ne change pas le format rendu par le moteur réel.

#### Limites

- Le plan est celui que SQLite choisit maintenant, avec les statistiques présentes (`ANALYZE`) : il peut changer quand les données ou les index changent. Aucun coût ni nombre de lignes estimé n’est fourni par SQLite.
- Les paramètres (`?`, `:nom`) restent non liés : le plan est celui d’une valeur inconnue.
- Le corps d’un déclencheur n’apparaît pas dans le plan de l’instruction qui le déclenche. Les contrôles et actions des clés étrangères y figurent : un `DELETE FROM commandes` montre aussi la recherche dans `lignes_commande`.
- Au plus 1 000 instructions et 10 000 étapes par instruction ; l’extrait d’une instruction est limité à 1 000 caractères.
- Le rendu est l’arbre HTML indenté prévu au MVP par la décision D-16 ; le graphe SVG à la manière de SSMS est prévu en V2.

### Choisir et copier des résultats

Dans une grille de résultats, un clic choisit une cellule ; Maj+clic ou un glisser étend le rectangle. Un clic sur un numéro de ligne choisit la ligne entière, sur un en-tête la colonne entière, sur le coin N° toute la grille ; Maj étend ces choix. Au clavier : flèches, Page précédente et Page suivante, Début et Fin (avec Ctrl : première ou dernière ligne), Maj pour étendre, Ctrl+A pour tout choisir.

**Ctrl+C** copie la sélection, **Ctrl+Maj+C** la copie précédée des noms de colonnes ; le clic droit propose les mêmes commandes. Le texte copié sépare les colonnes par une tabulation et les lignes par un retour à la ligne Windows, ce qu’Excel et la plupart des éditeurs collent en tableau. Une valeur NULL devient `NULL` (comme une chaîne qui vaudrait « NULL »), un BLOB devient `0x` suivi de ses octets en hexadécimal, et une valeur qui contient une tabulation ou un saut de ligne, ou qui commence par un guillemet, est mise entre guillemets à la manière d’Excel. La copie porte sur les lignes reçues, dans l’ordre et avec le filtre affichés (voir ci-dessous) ; elle est refusée au-delà de 2 000 000 de cellules. Un message bref confirme le nombre de lignes et de colonnes copiées. La grille d’édition des données garde son propre fonctionnement.

### Tri et filtre

Le tri et le filtre s’appliquent dans le navigateur, sur les lignes déjà reçues, à toute grille en lecture : résultats de la fenêtre SQL, du concepteur de jointures, aperçu de l’import CSV. La grille d’édition des données n’en a pas, même ouverte en lecture seule. Les lignes reçues ne sont jamais déplacées : la grille affiche une liste d’indices.

**Trier.** Chaque en-tête de colonne porte un petit bouton ↕ à droite. Un clic trie par ordre croissant (▲), un deuxième par ordre décroissant (▼), un troisième rend l’ordre d’origine. Maj+clic ajoute la colonne comme clé secondaire, numérotée (▲2), puis change son sens, puis la retire. Un clic simple sur une autre colonne repart d’une seule clé. Le clic sur le texte de l’en-tête garde son rôle : choisir la colonne. L’en-tête trié porte `aria-sort` et le bouton un `aria-label` (« Trier par « nom » »).

L’ordre est celui de SQLite sans `COLLATE` : NULL, puis les nombres, puis les textes, puis les BLOB.

- Les nombres se comparent par leur valeur, entiers et réels mêlés.
- Les textes se comparent par point de code Unicode, comme la collation BINARY : les majuscules passent avant les minuscules et « é » après « z ». Les caractères hors du plan de base, comme les émojis, passent après tous les autres, comme en UTF-8.
- Les BLOB se comparent octet par octet.
- Le tri est stable dans les deux sens : des valeurs égales gardent l’ordre de réception.

**Grands entiers et infinis.** Un nombre JavaScript ne représente exactement que les entiers jusqu’à 9 007 199 254 740 991 (2^53 moins 1). Au-delà, et pour les réels infinis, le serveur envoie la valeur en chaîne JSON. La grille traite donc comme un nombre toute chaîne qui a exactement l’une de ces formes :

- un entier décimal canonique, sans zéro initial, signe plus ni espace, hors de ±9 007 199 254 740 991 et dans les entiers 64 bits ;
- `Infinity` ou `-Infinity`.

La comparaison de ces entiers est exacte : 9007199254740993 passe après le réel 9007199254740992. Un texte stocké sous l’une de ces formes ne se distingue pas dans la réponse du serveur : il est trié parmi les nombres.

**Filtrer.** Le bouton en forme d’entonnoir du coin N°, ou Ctrl+Maj+F quand la grille a le focus, affiche ou masque une rangée de champs sous les en-têtes. Chaque champ garde les lignes dont la valeur affichée contient le texte saisi, sans tenir compte de la casse ni des accents : « ele » trouve « Hélène ». Les espaces autour de la saisie sont ignorés. Un nombre se filtre sur son texte affiché (`12.5`) et un BLOB sur « BLOB (n octets) ». Une valeur NULL ne répond qu’à la saisie `NULL`, quelle que soit sa casse, qui ne garde que les NULL. Les champs de plusieurs colonnes se cumulent. Dans un champ, Échap rend le focus à la grille. Masquer la rangée garde les filtres, qui restent rappelés au-dessus de la grille.

Le clic droit sur une cellule propose aussi :

| Commande | Effet |
| --- | --- |
| **Filtrer sur cette valeur** | Garde les lignes égales à la valeur de la cellule, NULL compris. Remplace une égalité déjà posée sur la même colonne. |
| **Exclure cette valeur** | Retire ces lignes. Les exclusions se cumulent. Exclure une valeur garde les NULL. |
| **Effacer les filtres** | Vide les champs et retire égalités et exclusions. |
| **Trier croissant**, **Trier décroissant** | Trie sur cette seule colonne. |

L’égalité suit l’ordre du tri : 1 et 1.0 sont égaux, le texte « 1 » et l’entier 1 ne le sont pas. Dès qu’un filtre est actif, un bandeau au-dessus de la grille affiche « n lignes sur m », le résumé des filtres et **Effacer les filtres**.

**Sélection et numéros.** La sélection, la copie (Ctrl+C, Ctrl+Maj+C avec les en-têtes) et la navigation au clavier suivent l’ordre et le filtre affichés : Ctrl+Fin va à la dernière ligne affichée, Ctrl+A choisit les lignes retenues. Changer le tri ou le filtre efface la sélection et remonte en haut de la grille. La colonne N° garde le numéro de réception de chaque ligne. Quand un tri ou un filtre est actif, son infobulle donne aussi la position affichée : « Ligne d’origine 5, position affichée 2 ».

**Pendant la réception.** Le tri et le filtre restent désactivés tant que le lot s’exécute : boutons et champs grisés, commandes du menu indisponibles, infobulle « Tri et filtre disponibles à la fin de la lecture des lignes. ». Ils deviennent disponibles à la fin de l’exécution, y compris après **Arrêter**. Un tri recalculé à chaque lot déplacerait les lignes sous le pointeur et coûterait un tri complet par lot. Une nouvelle exécution remet le tri et le filtre à zéro.

**Lignes chargées seulement.** Le tri ou le filtre ne porte alors que sur une partie du résultat dans deux cas : jeu plafonné (« Plafond atteint ») ou lecture incomplète. Un bandeau le dit et propose **Réécrire la requête**. Cette commande ouvre une nouvelle fenêtre SQL, sans l’exécuter, où SQLite applique le même filtre et le même tri à toutes les lignes :

```sql
SELECT * FROM (
SELECT * FROM "clients"
) AS r
WHERE "nom" LIKE '%ele%' ESCAPE '\'
  AND "ville" = 'Paris'
  AND "pays" IS NOT 'France'
ORDER BY "nom" ASC, "id" DESC;
```

Le texte saisi devient `LIKE '%…%' ESCAPE '\'`, avec `%`, `_` et `\` échappés, et la saisie `NULL` devient `IS NULL`. Une égalité devient `=` et une exclusion `IS NOT`, qui garde les NULL comme la grille ; pour la valeur NULL, `IS NULL` et `IS NOT NULL`. Les nombres et les grands entiers sont écrits en chiffres, les infinis `9e999` et `-9e999`, les textes entre apostrophes et les BLOB en `X'…'`. Le résultat peut différer de la grille sur quatre points :

- `LIKE` ignore la casse des seules lettres ASCII et ne neutralise pas les accents ;
- un BLOB est filtré sur ses octets ;
- `ORDER BY` suit la collation déclarée de la colonne source et n’est pas stable ;
- le plafond de la nouvelle fenêtre s’applique comme à toute exécution.

La réécriture n’est proposée que si l’instruction d’origine du jeu est connue de façon sûre. Il faut d’abord que chaque instruction du lot ait produit un jeu de résultats : sinon, rien ne relie sûrement un jeu à son instruction. Le serveur note le début de chaque instruction : ce début doit ouvrir une instruction du texte envoyé, et le texte de cette instruction doit concorder avec celui que le serveur a noté. Seules les instructions `SELECT`, `VALUES` et `WITH … SELECT` sont réécrites. Les colonnes triées ou filtrées doivent avoir des noms distincts, sans tenir compte de la casse ASCII. Sinon, le bandeau donne la raison après « Réécriture non proposée : ». Le concepteur de jointures et l’aperçu de l’import CSV ne transmettent pas d’instruction : leurs grilles ne proposent pas la réécriture.

## Menu des tables et des vues

Faites un clic droit sur l’objet ou placez-y le focus et appuyez sur Maj+F10. Les flèches Haut et Bas déplacent le focus. Ouvrez **Générer un script** avec Droite ou Entrée. Gauche revient au menu principal. Entrée active la commande et Échap ferme un niveau.

| Commande | Effet dans un nouvel onglet |
| --- | --- |
| **Sélectionner les 200 premières lignes** | Exécute la projection des colonnes visibles avec `LIMIT 200`. |
| **Sélectionner les 1 000 premières lignes** | Exécute la même projection avec `LIMIT 1000`. |
| **Sélectionner toutes les lignes** | Exécute cette projection sans LIMIT ni plafond de lecture. Les lots restent en mémoire. |
| **Compter les lignes** | Exécute `SELECT count(*) FROM "main"."clients";` pour la table clients. |
| **Générer un script** | Prépare le texte sans l’exécuter. Vérifiez-le avant de le lancer. |

Le clic simple et la barre d’outils gardent la sélection de 1 000 lignes. Sans sélection, la barre cible le premier objet. Dans une sélection limitée encore intacte, saisir un plafond numérique ajuste aussi le LIMIT. Après modification manuelle, le LIMIT et le plafond du lecteur sont indépendants. Relancez pour appliquer la nouvelle limite. Sans ORDER BY, SQLite choisit l’ordre de lecture.

Pour une table, **CREATE** reprend les définitions de `main.sqlite_schema` dans l’ordre table, index explicites, déclencheurs. SQLite reconstruit les index implicites des contraintes. **SELECT** énumère les colonnes visibles. **INSERT** et **UPDATE** omettent les colonnes générées. Remplacez les paramètres `@p1`, `@p2` et suivants par les valeurs voulues. **UPDATE** et **DELETE** ciblent la clé primaire dans son ordre déclaré, avec `@cle1`, `@cle2` et suivants. Sans clé primaire, le modèle utilise le premier nom disponible parmi `rowid`, `_rowid_` et `oid`. Si tous sont masqués, aucun modèle de modification ou de suppression de ligne n’est produit. **DROP** prépare la suppression de l’objet et l’onglet demande confirmation avant exécution. Une vue propose CREATE, SELECT et DROP.

Les tables disposent aussi de [l’édition des 200 premières lignes](EDITION.md) et de l’import CSV. Les deux menus donnent accès au concepteur de requête et à **Actualiser**. Cette dernière commande recharge le catalogue en gardant les documents ouverts.

### Renommer ou supprimer

**Renommer…** demande le nouveau nom, puis une confirmation explicite. Pour une table, SQLite applique `ALTER TABLE … RENAME TO`. **Supprimer…** nomme la cible et, pour une table, affiche le nombre de lignes et les clés étrangères entrantes avec leur action ON DELETE. Une cascade peut supprimer des lignes dans d’autres tables. Les déclencheurs attachés disparaissent avec l’objet. Les vues et déclencheurs qui citent son nom sont signalés avant la décision. Les citations sont recherchées directement dans le SQL. Un homonyme peut apparaître et les dépendances indirectes ne sont pas calculées.

Le serveur reprend ses vérifications dans une transaction après confirmation et redemande l’accord si les informations ont changé. Une erreur, y compris à la validation, annule l’opération. Après succès, l’explorateur est actualisé. Un point d’exclamation et un message préviennent les onglets ouverts depuis l’objet renommé ou supprimé. Vérifiez leur SQL avant de le réutiliser.

En lecture seule, les actions de renommage, de suppression, d’import, d’édition des lignes et d’enregistrement de vue sont grisées. Survolez-les pour lire la raison.

## Vues

Choisissez **Modifier la vue…** pour ouvrir **Vue · nom** avec la définition conservée par SQLite. Le nom est entouré de guillemets doubles et la liste éventuelle des colonnes est conservée. L’astérisque indique une modification. **Tester le SELECT**, F5 ou Ctrl+E lance uniquement la sélection de la définition, même en lecture seule. La commande fonctionne aussi avec une sélection commençant par WITH.

**Enregistrer la vue** ou Ctrl+S accepte une seule instruction CREATE VIEW sur le même nom. Utilisez **Renommer…** pour changer ce nom. Après affichage des dépendances et confirmation, le serveur supprime la vue, la recrée, vérifie ses colonnes et rétablit ses déclencheurs dans la même transaction. En cas d’erreur, l’ancienne vue et ses déclencheurs restent en place et le brouillon reste ouvert.

Dans un onglet SQL ordinaire, **Enregistrer comme vue…** utilise le texte entier et demande le nom de la vue. Une seule instruction SELECT ou WITH … SELECT est acceptée. Validez d’abord les changements de schéma effectués dans la requête. Toute substitution d’une vue existante nécessite confirmation. Les opérations sur les vues utilisent la connexion de la base. Vérifiez les références à l’ancien nom ou aux anciennes colonnes, notamment dans les autres vues et dans le corps des déclencheurs. Elles restent à corriger manuellement.

## Transactions et fermeture

Dans un premier onglet, exécutez les instructions suivantes sur une base ouverte en écriture.

```sql
BEGIN;
CREATE TABLE essai_transaction (id INTEGER PRIMARY KEY);
INSERT INTO essai_transaction VALUES (1);
SELECT * FROM essai_transaction;
```

La pastille et la barre d’état signalent la transaction. Un autre onglet ne voit pas la nouvelle table avant validation. Les verrous SQLite restent ceux du fichier. **Valider** envoie COMMIT et **Annuler** envoie ROLLBACK sur la connexion de l’onglet. Une erreur de validation peut laisser la transaction ouverte. Consultez alors **Messages** et la barre d’état.

La croix de l’onglet, **Fermer la base** et **Quitter** demandent une décision pour chaque transaction ouverte. **Ne pas fermer** ou Échap laisse les onglets ouverts. Les décisions sont recueillies avant leur exécution. Chaque connexion est ensuite traitée séparément. Si une validation échoue, les validations déjà effectuées restent acquises. La fermeture interrompt la lecture en cours avant de vérifier l’état de la transaction.

**Fermer la base** laisse le serveur disponible. **Quitter** demande l’arrêt du serveur PowerShell pour toutes les pages. Si une transaction reste ouverte dans une autre connexion, le serveur refuse et les onglets restent accessibles. Terminez la transaction depuis la page ou le client qui l’a ouverte. Si un travail reste actif sur le serveur, attendez sa fin et réessayez. Après accord, la page affiche « PS-SQLITE est arrêté. Vous pouvez fermer cet onglet. ».

En cas de fermeture directe de la page ou de rechargement, le navigateur contrôle l’avertissement natif et ses boutons. Utilisez **Quitter** pour disposer des trois choix. Si vous confirmez le départ dans le navigateur, la page demande la fermeture de ses connexions sans validation. Cet envoi peut échouer, notamment si le processus est arrêté brutalement. Le texte des onglets modifiés reste en [brouillon](#brouillons) et vous est proposé au chargement suivant.

Sans signal de présence pendant 30 minutes par défaut, le serveur s’arrête dès qu’il n’y a plus de transaction ni de travail en cours. Une transaction restée ouverte empêche cet arrêt, même si sa page a disparu. Ctrl+C force la fermeture et annule les transactions restantes. Consultez les [options d’arrêt du serveur](API.md#arrêter-le-serveur) pour adapter le délai ou le désactiver.

## Brouillons

Le texte d’une fenêtre SQL modifiée est copié sur le disque deux secondes après la dernière frappe, pour survivre à une fermeture de la page, à une panne du navigateur ou à l’arrêt du serveur. Rien n’est restauré d’office : au chargement suivant de la page, s’il reste des brouillons, le document **Brouillons récupérés** s’ouvre et vous décidez onglet par onglet.

### Principe

Un onglet a un brouillon tant que son texte diffère du texte initial (ouvert, enregistré ou généré) et n’est pas vide ni fait seulement de blancs. Le brouillon garde le texte, le chemin de la base, son mode de lecture, le titre de l’onglet et le fichier `.sql` éventuel. Il est réécrit à chaque changement, deux secondes après la dernière frappe ; les écritures d’un même onglet partent l’une après l’autre. Il est supprimé quand le texte revient à l’état initial ou devient vide, par exemple après **Enregistrer** ou **Ouvrir**, et à la fermeture de l’onglet : fermeture sans enregistrer, validation ou annulation de sa transaction, fermeture de la base, **Quitter**. Une fermeture annulée par **Ne pas fermer** sur un autre onglet ne supprime rien. En revanche, si la fermeture échoue après ces décisions (validation refusée sur un autre onglet, arrêt refusé par le serveur), les onglets déjà traités restent ouverts sans brouillon jusqu’à leur changement suivant.

Chaque carte du document **Brouillons récupérés** indique le titre de l’onglet, la base (chemin complet en infobulle) et sa lecture seule éventuelle, la date de la dernière écriture, le fichier `.sql` s’il y en avait un et les six premières lignes du texte.

| Commande | Effet |
| --- | --- |
| **Restaurer** | Ouvre la base dans le mode noté, ou reprend la session déjà ouverte sur le même chemin, sans tenir compte de la casse, dans son mode à elle. Le texte revient dans une nouvelle fenêtre SQL, comptée comme modifiée (astérisque), rattachée au fichier `.sql` éventuel et titrée par son nom, sinon par l’ancien titre de l’onglet. Le brouillon de ce nouvel onglet est écrit tout de suite ; l’ancien n’est retiré qu’ensuite. |
| **Copier le texte** | Place le texte dans le presse-papiers, sans rien retirer. |
| **Ignorer** | Supprime définitivement le brouillon. |
| **Tout restaurer**, **Tout ignorer** | Traitent les cartes restantes l’une après l’autre. **Tout ignorer** demande confirmation. |

Si la base ne peut pas être ouverte (fichier déplacé ou supprimé, par exemple) ou si l’écriture du nouveau brouillon échoue, l’ancien brouillon reste et l’erreur s’affiche sur sa carte : copiez le texte ou ignorez-le. Un brouillon abîmé est signalé comme illisible et ne peut qu’être ignoré. Un brouillon laissé dans la liste est proposé de nouveau au chargement suivant.

Un onglet de vue (**Modifier la vue…**) a aussi son brouillon, mais il revient comme fenêtre SQL ordinaire, sous son titre « Vue · nom » : le texte `CREATE VIEW` n’est plus relié à la vue et **Enregistrer** l’écrit dans un fichier. Pour l’appliquer, recopiez-le dans **Modifier la vue…** de cette vue.

### Dossier et durée de vie

Les brouillons sont rangés dans `%LOCALAPPDATA%\PS-SQLITE\brouillons`, un fichier JSON par onglet, nommé `<instance>_<processus>_<démarrage>_<page>_<onglet>.json` : l’instance, tirée une fois par processus PowerShell (un serveur relancé dans la même console garde la sienne), le numéro et l’heure de démarrage de ce processus, la page du navigateur, tirée à chaque chargement, et la clé aléatoire de l’onglet. Chaque écriture passe par un fichier temporaire `.json.tmp` du même dossier, qui remplace ensuite le brouillon : un brouillon n’est jamais à moitié écrit. Dès son premier brouillon, un serveur en marche tient aussi le fichier `<instance>_<processus>_<démarrage>.verrou`, effacé à son arrêt ou à la fin du processus. Comme l’historique, un brouillon contient le SQL tel quel, valeurs littérales comprises. `-SansHistorique` coupe aussi les brouillons : rien n’est écrit et la page n’envoie rien. La variable d’environnement `PSSQLITE_BROUILLONS` désigne un autre dossier, ce que font les essais automatiques et le banc.

Quand une page lit la liste, les brouillons de pages fermées dont la dernière écriture date de plus de 30 jours sont supprimés au lieu d’être proposés, ainsi que les fichiers temporaires de plus d’un jour et les verrous laissés par un processus disparu, par exemple lors d’un arrêt brutal de Windows. Un fichier dont le nom n’est ni celui d’un brouillon ni celui d’un verrou n’est jamais touché.

### Présence : quels brouillons sont proposés

Une page ne voit jamais ses propres brouillons, ni ceux d’une autre page encore ouverte. Une page compte comme ouverte tant qu’elle a signalé sa présence depuis moins de 120 secondes et n’est pas partie. Une page qui a au moins un brouillon le signale toutes les 30 secondes, et aussi au retour au premier plan ou depuis le cache de navigation. Quand elle se ferme ou se recharge, elle envoie ses derniers changements puis son départ ; une page mise en cache de navigation ne part pas.

Au chargement, la page reçoit les brouillons des pages parties ou silencieuses depuis 120 secondes de ce serveur, et ceux d’une autre instance de PS-SQLITE arrêtée : son processus n’existe plus, reconnu par son numéro et son heure de démarrage, ou son serveur n’a plus de verrou, par exemple dans une console restée ouverte après Ctrl+C, **Quitter** ou l’arrêt automatique. Les brouillons d’une autre instance encore en marche restent réservés à ses pages. Le serveur refuse de retirer le brouillon d’une page encore ouverte. Une page déjà chargée ne reçoit pas les brouillons d’une page fermée ensuite : ils attendent le chargement suivant.

### Limites

- Un texte dont le corps JSON d’écriture dépasserait 1 000 000 d’octets, soit un peu moins d’un million de caractères sans accent, n’a pas de brouillon, et l’ancien est supprimé : enregistrez-le dans un fichier.
- À la fermeture de la page, les changements pas encore écrits partent en `keepalive`. Le navigateur limite ces envois à 64 Kio en tout : la page n’envoie que ceux qui tiennent sous 60 000 octets avec le départ. Un onglet plus long garde son brouillon précédent, sans la frappe qui a suivi sa dernière écriture. La livraison de ces envois n’est pas garantie.
- L’écriture attend une pause de deux secondes : pendant une frappe continue, rien n’est écrit. Après une panne du navigateur ou du serveur, la frappe qui a suivi la dernière pause est perdue.
- Après une panne du navigateur, ou un départ qui n’est pas parvenu au serveur, la page précédente compte encore comme ouverte jusqu’à 120 secondes après son dernier signal : ses brouillons ne sont proposés qu’à un chargement postérieur. Rechargez alors la page deux minutes plus tard.
- Un onglet de navigateur mis en veille ou gelé ne signale plus sa présence : au-delà de 120 secondes, ses brouillons sont proposés aux pages qui se chargent, alors qu’il est encore ouvert. **Restaurer** en crée une copie ; **Ignorer** supprime le fichier, que l’onglet réécrit à son changement suivant.
- Une écriture qui échoue, par exemple serveur injoignable, n’interrompt rien et n’est pas signalée : elle est retentée au changement suivant de l’onglet. Seul l’échec de la lecture de la liste au chargement s’affiche, dans l’alerte commune.
- Après un arrêt du serveur, la page restée ouverte ne peut plus rien écrire. Ouvrez le lien du serveur relancé : les brouillons de l’instance arrêtée y sont proposés. Un serveur relancé dans la même console reprend la même instance : il attend comme d’habitude 120 secondes de silence de la page restée ouverte.

### Écarts au cahier des charges

- Le cahier des charges prévoyait le stockage dans la base de l’outil. Cette base n’existe pas encore : les brouillons sont des fichiers JSON dans le profil de l’utilisateur, comme l’historique est déjà un fichier.
- Le cahier des charges prévoyait une sauvegarde toutes les 30 secondes. Le brouillon est écrit deux secondes après la dernière frappe : aucune écriture tant que rien ne change, mais aucune non plus pendant une frappe continue.

Ces deux écarts ont été décidés par le superviseur du projet. La restauration reste proposée onglet par onglet, comme le prévoyait le cahier, avec en plus **Tout restaurer** et **Tout ignorer**.

## Repères techniques

Le module utilise les [routes documentées de la fenêtre SQL](API.md#fenêtres-de-requête). Le découpage sous le curseur vérifie les séparateurs par `sqlite3_complete` sans préparer le préfixe. Une dernière instruction sans point-virgule est acceptée. Entre deux instructions, les blancs et commentaires introduisent la suivante, sauf immédiatement après un point-virgule suivi de blancs. À la fin du texte, la dernière instruction est retenue.

L’[éditeur partagé](EXTENSIONS.md#éditeur-sql-partagé) utilise les décalages UTF-16. Les grilles reçoivent le jeu et le nombre de lignes lues. Elles reçoivent aussi l’état de la lecture, le bilan du lot (avec le SQL envoyé et le décalage de ses positions), le rang du jeu et la fonction qui ouvre la requête réécrite. Les résultats d’un SQL libre sont consultables en lecture seule.

Le curseur de la suite est une instruction préparée de la connexion de l’onglet, utilisée seulement par le thread de cette connexion. Au plafond, le serveur le garde si `sqlite3_stmt_readonly` vaut 1, si le reste du texte ne contient que des blancs, des commentaires et des points-virgules, et si une ligne d’avance existe : le curseur est toujours placé sur une ligne lue mais pas encore envoyée. En attente, ce thread borne son attente au délai d’inactivité restant, puis finalise le curseur ; une demande traitée après l’échéance trouve le curseur fermé. Toute interruption ferme le curseur, même reçue après la dernière ligne envoyée ou pendant un autre travail de l’onglet : SQLite ne baisse son drapeau d’interruption que lorsqu’aucune instruction n’est active sur la connexion. Une écriture HTTP en échec pendant une exécution ou une lecture de suite le ferme aussi. Le thread de la base ferme ses onglets, curseurs compris, avant son point de contrôle WAL. Le délai de 10 minutes est la propriété statique `[PsSqlite.Connexion]::DelaiCurseurMs`, que les essais automatiques abaissent.
