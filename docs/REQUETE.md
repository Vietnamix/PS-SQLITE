# Fenêtre de requête SQL

Choisissez une base dans l’explorateur puis **Nouvelle requête** dans la barre d’outils ou dans le menu de la base. Ctrl+N et Ctrl+Alt+N ouvrent aussi un onglet. Le second raccourci est utile quand le navigateur réserve le premier.

Chaque onglet possède sa propre connexion. Le serveur reprend le chemin et le mode de la base. La lecture seule reste imposée même si le client demande une connexion en écriture. L’astérisque indique une différence avec le texte initial, ouvert ou enregistré. Exécuter ne marque pas le texte comme enregistré.

## Éditeur et fichiers

Les numéros de ligne restent visibles pendant le défilement. Les mots-clés SQLite apparaissent en bleu, les chaînes en rouge, les commentaires en vert, les fonctions en magenta et la ponctuation en gris. Tab insère une tabulation, Maj+Tab permet de quitter la zone et Ctrl+Z annule la dernière saisie.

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

L’indication près de F5 annonce la portée de l’exécution. Pendant le traitement, l’éditeur passe en lecture seule et une animation signale l’activité dans l’onglet et au-dessus des résultats, à côté du chronomètre. Pour redimensionner l’éditeur, faites glisser le séparateur ou placez-y le focus puis utilisez les flèches haut et bas, Début ou Fin. Chaque document conserve sa position. Les autres onglets restent utilisables. Le serveur prépare les instructions du lot dans l’ordre avec SQLite. Il s’arrête à la première erreur. Les instructions précédentes peuvent avoir modifié la base. Encadrez le lot avec une transaction explicite pour maîtriser sa validation.

**Résultats** reçoit les lignes par lots et indique le total à la fin de chaque jeu. Laissez **Plafond par jeu** vide pour tout lire, ou indiquez une limite de 1 à 100 000 lignes. La grille ne dessine que les lignes visibles mais conserve les données reçues en mémoire. Utilisez une limite pour les volumes importants. **Arrêter** conserve les lots déjà affichés avec la mention « Lecture incomplète ». F5 pendant la lecture demande son arrêt avant de relancer. SQLite finalise chaque instruction même si vous laissez l’onglet ouvert. Une transaction explicite peut conserver des verrous jusqu’à sa validation ou son annulation. Le signal de plafond apparaît aussi lorsque le nombre de lignes est exactement égal à la limite. **Messages** donne un extrait numéroté de chaque instruction, les lignes affectées directement, la durée côté moteur et l’heure de fin. Un clic sur une erreur ramène au caractère signalé par SQLite ou au début de l’instruction si la position est inconnue. Les positions correspondent au texte exécuté.

Dans le menu d’une table ou d’une vue, **Sélectionner les 1 000 premières lignes** ouvre et exécute un SELECT modifiable qui énumère les colonnes. Le clic sur l’objet et la barre d’outils utilisent la même commande. Sans sélection, la barre cible le premier objet. Tant que le texte généré reste intact, changer le plafond ajuste aussi son LIMIT. Après modification manuelle, le LIMIT écrit et le plafond du lecteur sont indépendants. Relancez pour appliquer la nouvelle limite. Utilisez **Actualiser** après un changement du schéma validé.

## Vues

**Enregistrer comme vue…** utilise le texte entier et demande le nom de la vue. Une seule instruction SELECT ou WITH … SELECT est acceptée. Une base en lecture seule désactive cette action. Le menu contextuel d’une vue de l’explorateur propose **Renommer…**. Ces opérations utilisent la connexion de la base. Validez d’abord les changements de schéma effectués dans la requête.

Le remplacement exige une confirmation. Avant un renommage qui affecte des objets, la liste des vues et déclencheurs citant le nom est aussi présentée. Le repérage des citations directes est prudent et peut signaler une colonne ou un littéral homonyme. Les déclencheurs attachés à la vue sont recréés. Vérifiez le corps des déclencheurs et les définitions qui utilisent l’ancien nom ou les anciennes colonnes, car ils peuvent devenir invalides. Ces références restent à corriger manuellement. Le serveur recrée et vérifie la vue dans une transaction. En cas d’échec, il rétablit l’état précédent. L’explorateur se recharge après réussite.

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

En cas de fermeture directe de la page ou de rechargement, le navigateur contrôle l’avertissement natif et ses boutons. Utilisez **Quitter** pour disposer des trois choix. Si vous confirmez le départ dans le navigateur, la page demande la fermeture de ses connexions sans validation. Cet envoi peut échouer, notamment si le processus est arrêté brutalement.

Sans signal de présence pendant 30 minutes par défaut, le serveur s’arrête dès qu’il n’y a plus de transaction ni de travail en cours. Une transaction restée ouverte empêche cet arrêt, même si sa page a disparu. Ctrl+C force la fermeture et annule les transactions restantes. Consultez les [options d’arrêt du serveur](API.md#arrêter-le-serveur) pour adapter le délai ou le désactiver.

## Repères techniques

Le module utilise les [routes documentées de la fenêtre SQL](API.md#fenêtres-de-requête). Le découpage sous le curseur vérifie les séparateurs par `sqlite3_complete` sans préparer le préfixe. Une dernière instruction sans point-virgule est acceptée. Entre deux instructions, les blancs et commentaires introduisent la suivante, sauf immédiatement après un point-virgule suivi de blancs. À la fin du texte, la dernière instruction est retenue.

L’[éditeur partagé](EXTENSIONS.md#éditeur-sql-partagé) utilise les décalages UTF-16. Les grilles reçoivent le jeu et le nombre de lignes lues. Les résultats d’un SQL libre sont consultables en lecture seule.
