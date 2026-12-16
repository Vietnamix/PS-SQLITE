# Fenêtre de requête SQL

Choisissez une base dans l’explorateur puis **Nouvelle requête** dans la barre d’outils ou dans le menu de la base. Ctrl+N et Ctrl+Alt+N ouvrent aussi un onglet. Le second raccourci est utile quand le navigateur réserve le premier.

Chaque onglet possède sa propre connexion. Le serveur reprend le chemin et le mode de la base. La lecture seule reste imposée même si le client demande une connexion en écriture. L’astérisque indique une différence avec le texte initial. Exécuter ne marque pas le texte comme enregistré. Pour conserver le SQL, copiez-le avant de fermer.

## Exécuter

| Commande | Effet |
| --- | --- |
| **Exécuter**, F5 ou Ctrl+E | Exécute la sélection, ou tout le texte si la sélection est vide. |
| **Instruction courante** ou Ctrl+Entrée | Exécute uniquement l’instruction sous le curseur. |
| **Arrêter** | Interrompt le travail en cours sur la connexion de cet onglet. |

Pendant l’exécution, le texte est en lecture seule et le chronomètre indique le temps écoulé depuis la demande. Les autres onglets restent utilisables. Le serveur prépare les instructions du lot dans l’ordre avec SQLite. Il s’arrête à la première erreur. Les instructions précédentes peuvent avoir modifié la base. Encadrez le lot avec une transaction explicite pour maîtriser sa validation.

**Résultats** empile une grille par jeu terminé. Le plafond de 1 à 100 000 lignes s’applique séparément à chaque jeu. Le signal de plafond apparaît aussi lorsque le nombre de lignes est exactement égal à la limite. **Messages** donne le début de chaque instruction, les lignes affectées directement, la durée côté moteur et l’heure de fin. Un clic sur une erreur ramène au caractère signalé par SQLite ou au début de l’instruction si la position est inconnue. Les positions correspondent au texte exécuté.

Dans le menu d’une table ou d’une vue, **Sélectionner les 1 000 premières lignes** ouvre et exécute un SELECT modifiable qui énumère les colonnes. Le clic sur l’objet et la barre d’outils utilisent la même commande. Sans sélection, la barre cible le premier objet. Tant que le texte généré reste intact, changer le plafond ajuste aussi son LIMIT. Après modification manuelle, le LIMIT écrit et le plafond du lecteur sont indépendants. Relancez pour appliquer la nouvelle limite. Utilisez **Actualiser** après un changement du schéma validé.

## Transactions et fermeture

Dans un premier onglet, exécutez les instructions suivantes sur une base ouverte en écriture.

```sql
BEGIN;
CREATE TABLE essai_transaction (id INTEGER PRIMARY KEY);
INSERT INTO essai_transaction VALUES (1);
SELECT * FROM essai_transaction;
```

La pastille et la barre d’état signalent la transaction. Un autre onglet ne voit pas la nouvelle table avant validation. Les verrous SQLite restent ceux du fichier. **Valider** envoie COMMIT et **Annuler** envoie ROLLBACK sur la connexion de l’onglet. Une erreur de validation peut laisser la transaction ouverte. Consultez alors **Messages** et la barre d’état.

La croix de l’onglet, **Fermer la base** et **Quitter** demandent une décision pour chaque transaction ouverte. **Ne pas fermer** ou Échap laisse les onglets ouverts. Les décisions sont recueillies avant leur exécution. Chaque connexion est ensuite traitée séparément. Si une validation échoue, les validations déjà effectuées restent acquises. Une exécution en cours doit se terminer ou être interrompue avant fermeture.

**Quitter** ferme les bases de l’application et revient à l’accueil. Le serveur PowerShell reste en écoute. Pour une fermeture directe de page ou un rechargement, le navigateur contrôle l’avertissement natif et ses boutons. Utilisez **Quitter** pour disposer des trois choix. Si vous confirmez le départ dans le navigateur, la page demande la fermeture des connexions sans validation. Cet envoi peut échouer, notamment si le processus est arrêté brutalement. Fermer la base ou arrêter le serveur libère les connexions restantes et annule les transactions en attente.

## Repères techniques

Le module utilise les [routes documentées de la fenêtre SQL](API.md#fenêtres-de-requête). Le découpage sous le curseur vérifie les séparateurs par `sqlite3_complete` sans préparer le préfixe. Une dernière instruction sans point-virgule est acceptée. Entre deux instructions, les blancs et commentaires introduisent la suivante, sauf immédiatement après un point-virgule suivi de blancs. À la fin du texte, la dernière instruction est retenue.

L’adaptateur `creerEditeur` de `src/front/modules/requete.js` expose `texte`, `definir`, `selection`, `position`, `aller` et `rendre`. Les décalages sont exprimés en unités UTF-16. Les grilles reçoivent uniquement la propriété `jeu`. Les résultats d’un SQL libre sont consultables en lecture seule.
