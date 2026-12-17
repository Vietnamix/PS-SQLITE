# Concepteur de requête

Ouvrir une base puis choisir **Concepteur de requête** dans la barre d’outils. Le menu contextuel d’une table ou d’une vue ouvre un nouveau document avec cet objet déjà posé. Les cartes peuvent être déplacées par leur en-tête. Le glisser-déposer depuis l’explorateur et **Ajouter une table** acceptent le même objet plusieurs fois. Chaque occurrence reçoit un alias modifiable.

Les jointures proposées apparaissent en pointillé. Sélectionner une proposition, choisir son type, puis la valider. Dans une base qui déclare des clés étrangères, ces déclarations déterminent les propositions. Une contrainte composite forme une proposition avec plusieurs égalités. Dans une base sans clé étrangère, le concepteur rapproche par exemple `client_id` de `clients.id`. Il peut aussi rapprocher deux colonnes nommées `reference` ou `référence`. Il rapproche les autres homonymes entre deux alias de la même table. Entre tables distinctes, `id`, `nom`, `date` et `statut` restent disponibles pour une jointure manuelle. Le glisser-déposer entre colonnes ouvre le même éditeur que **Ajouter une jointure**. L’ordre gauche/droite détermine quelles lignes un LEFT ou RIGHT conserve. L’ajout d’une paire complète la condition avec AND.

## Choisir et contrôler une jointure

Un clic sur un trait ou sur son étiquette sélectionne la relation. **Modifier** ou un double clic ouvre le sélecteur. Au clavier, utiliser Tab pour atteindre le trait, Espace pour le sélectionner et Entrée pour le modifier. Les boutons sous le diagramme ouvrent aussi le sélecteur. **Supprimer** et la touche Suppr dans le diagramme demandent confirmation. Une proposition reste inactive jusqu’à sa validation.

Dans le sélecteur, contrôler les deux tables, leurs alias et chaque paire de colonnes. **Inverser les côtés** échange les tables et les colonnes, en conservant le type choisi. Le cercle de gauche représente la première table du sélecteur, même si sa carte a été déplacée à droite. Chaque zone colorée indique les lignes retenues. Utiliser les flèches du clavier pour parcourir les choix, **Valider** ou **Appliquer** pour enregistrer et Échap pour annuler.

| Choix | Lignes retenues | Trait |
| --- | --- | --- |
| INNER | Une ligne par paire correspondante | Deux points |
| LEFT | Les paires et les lignes isolées à gauche | Flèche vers la première table |
| RIGHT | Les paires et les lignes isolées à droite | Flèche vers la seconde table |
| FULL OUTER | Les paires et toutes les lignes isolées | Deux flèches |
| LEFT sans correspondance | Les lignes isolées à gauche | LEFT ≠ |
| RIGHT sans correspondance | Les lignes isolées à droite | RIGHT ≠ |
| FULL sans correspondance | Les lignes isolées des deux côtés | FULL ≠ |

Le symbole ≠ indique que les paires correspondantes sont exclues. La condition ON conserve les égalités. Par exemple, pour repérer les commandes sans client, mettre `commandes` à gauche, `clients` à droite et choisir **LEFT sans correspondance**.

```sql
SELECT commandes.*, clients.*
FROM commandes LEFT JOIN clients ON commandes.client_id = clients.id
WHERE clients.id IS NULL;
```

**Compter** lit les deux tables de la relation avant les critères, les autres jointures et le plafond d’affichage. Deux lignes de gauche et trois de droite partageant une même clé donnent six correspondances. Les clés NULL ne sont jamais égales dans les conditions proposées. Les deux autres compteurs indiquent les lignes sans partenaire, y compris celles dont une partie de la clé est NULL. Les trois nombres sont indépendants du type choisi. Le calcul s’arrête après cinq secondes et **Arrêter** permet de l’interrompre plus tôt. Une session déjà occupée refuse le comptage. Le sélecteur grise les variantes RIGHT et FULL dont la sonde SQLite a échoué et affiche la raison.

Les exemples SQL du sélecteur portent sur les deux tables choisies. Ils affichent une gouttière numérotée et la coloration de l’éditeur SQL. Avec plusieurs relations, vérifier le panneau **SQL généré** pour lire le plan complet. Chaque choix sans correspondance ajoute un test dans la clause WHERE finale, combiné par AND aux autres conditions. Une jointure ultérieure peut donc modifier le résultat du couple isolé.

## Organiser le document

Le diagramme, les critères, le SQL et les résultats ont chacun un titre et un repère de couleur. Les couleurs des cartes se retrouvent aux extrémités des traits et devant les colonnes de la grille. Faire glisser un séparateur ou le sélectionner avec Tab et utiliser Haut ou Bas. Maj accélère le déplacement. Début et Fin atteignent les limites. Chaque onglet conserve ses proportions tant qu’il reste ouvert, avec une disposition distincte en mode texte.

La grille **Critères** configure la projection, les alias, le tri, les filtres et les agrégats. Sans ligne de critère, la requête sélectionne toutes les colonnes. Après ajout d’un critère, cocher **Sortie** pour les colonnes à afficher. La liste **Ajouter un critère** permet d’utiliser plusieurs fois la même colonne, par exemple pour calculer sa somme et sa moyenne. Le champ **Ordre** règle la priorité du tri. Saisir un tableau JSON non vide pour IN, par exemple `["Paris","Lyon"]`. Pour BETWEEN, remplir les deux bornes. ET et OU sont regroupés de gauche à droite dans chaque clause. Les filtres ordinaires vont dans WHERE et les filtres sur agrégat dans HAVING.

**Exécuter** ou **F5** lit les résultats par lots en mode visuel et en mode texte. Le champ **Plafond** affiche **Aucun** quand il est vide, ce qui lit toutes les lignes. Une valeur de 1 à 100 000 limite l’affichage. La grille indique l’exécution en cours et le nombre de lignes reçues. **Arrêter** interrompt la lecture et conserve les lots déjà affichés avec la mention **résultat partiel**. Le tri, le filtre et la copie portent sur les lignes chargées. Les horodatages ISO en UTC peuvent être affichés en heure locale. La copie et l’export conservent les valeurs stockées.

Le bouton CSV relance la requête entière sur la même session, avec les paramètres courants. La lecture prend le contenu de la base au moment de ce nouvel export et respecte tout LIMIT écrit dans le SQL. Le CSV contient les en-têtes et des fins de ligne CRLF. NULL et la chaîne vide donnent un champ vide. Les BLOB donnent du Base64. Le séparateur par défaut est le point-virgule. Choisir UTF-8 ou UTF-16 LE et activer ou désactiver le BOM. UTF-8 avec BOM est proposé par défaut.

Le panneau **SQL généré** permet de sélectionner et copier le texte en lecture seule. **Modifier le SQL** ouvre le mode texte avec la requête générée et ses paramètres. Les deux modes utilisent l’éditeur partagé avec numéros de ligne et coloration SSMS. Lorsqu’une erreur SQLite fournit une position, le concepteur affiche la ligne et la colonne et sélectionne le caractère correspondant.

L’exécution est limitée à une requête de lecture avec résultat. En mode texte, saisissez les paramètres positionnels dans le tableau JSON séparé. Le concepteur conserve le diagramme précédent jusqu’au retour en mode visuel. Les identifiants générés sont cités et les valeurs des filtres restent liées. **Créer une vue** demande un nom et une confirmation. Puisque SQLite interdit les paramètres dans la définition persistante d’une vue, SQLite sérialise les valeurs déjà liées avant le CREATE VIEW. La création vérifie que la vue peut être préparée et annule l’opération en cas d’erreur. Après création, le concepteur demande au socle de rafraîchir le schéma. Si la session n’est plus active, il recharge son catalogue local.

## Fichiers

**Enregistrer le SQL** crée un fichier UTF-8. Lorsque des valeurs sont liées, la première ligne porte le marqueur `-- PS-SQLITE J2 ` suivi du tableau JSON des paramètres dans l’ordre des points d’interrogation. Par exemple

```sql
-- PS-SQLITE J2 ["Orléans"]
SELECT "c"."nom" FROM "main"."clients" AS "c" WHERE "c"."ville" = ?;
```

Le navigateur et la CLI relisent cette première ligne. Un autre client SQLite peut employer la requête et lier ces valeurs de son côté.

**Enregistrer le concepteur** crée un fichier JSON UTF-8 nommé `requete.j2.json`. Le marqueur `format` vaut `PS-SQLITE-J2` et `version` vaut `1`. Le contenu comprend les clés suivantes.

| Clé | Contenu |
| --- | --- |
| `modele.tables` | Occurrences `{id, nom, alias, x, y}`. Les coordonnées sont en pixels dans le diagramme. |
| `modele.liens` | Relations `{id, gauche, droite, type, paires, proposee, source}`. Le champ `type` vaut `INNER`, `LEFT`, `RIGHT`, `FULL`, `LEFT_ONLY`, `RIGHT_ONLY` ou `FULL_ONLY`. Les côtés référencent les identifiants de table et chaque paire `{gauche, droite}` contient les noms de colonnes. `source` est facultative et vaut `cle` ou `noms` pour une proposition. |
| `modele.criteres` | Lignes `{id, table, colonne, alias, sortie, tri, ordre, op, valeur, valeur2, combinaison, groupe, agregat}`. `table` est l’ID d’occurrence. `tri` vaut `ASC`, `DESC` ou la chaîne vide. `combinaison` vaut `AND` ou `OR`. |
| `modele.suivant` | Prochain identifiant entier. |
| `mode`, `sql`, `parametres` | Mode `visuel` ou `texte`, contenu de l’éditeur et tableau de paramètres sous forme de texte JSON. |
| `plafond`, `separateur`, `bom`, `encodage` | Options d’exécution et de téléchargement. Le plafond enregistré vaut `null` pour **Aucun** ou un entier de 1 à 100 000. |

Rouvrir ce document sur une base dont le schéma fournit les tables et colonnes sauvegardées. Les résultats restent propres à chaque exécution.

## Ligne de commande

```powershell
.\.travail\j4-concepteur\PS-SQLITE.ps1 -Base .\essais\ventes-essai.sqlite -Requete .\requete.sql
.\.travail\j4-concepteur\PS-SQLITE.ps1 -Base .\essais\ventes-essai.sqlite -Requete .\requete.sql -ExportCsv .\resultats.csv -Separateur ';'
```

La commande ouvre la base en lecture seule. Sans `-ExportCsv`, elle retourne l’aperçu en JSON. Avec `-ExportCsv`, elle écrit le résultat complet en UTF-8 avec BOM et refuse une destination existante. Une erreur laisse la destination absente et produit un code de sortie non nul dans un processus PowerShell lancé avec `-File`.

## API du module

Les routes utilisent le cookie et les contrôles d’accès du socle. Le champ `id` désigne la session SQLite. Les données JSON sont encodées en UTF-8.

| Méthode et route | Entrée et résultat |
| --- | --- |
| GET `/api/modules/jointures/capacites` | Version `sqlite` et booléens `right`, `full` établis par exécution sur la DLL. |
| POST `/api/modules/jointures/compter` | `{id, jeton, gauche, droite, paires}`. Jeton UUID, noms réels et liste de paires `{gauche, droite}`. Renvoie `{correspondances, gauche, droite}`. Pour interrompre, envoyer `{id, jeton, arreter:true}` au même chemin. |
| POST `/api/modules/jointures/apercu` | `{id, sql, valeurs, plafond, flux:true, jeton}`. Une seule requête de lecture, paramètres positionnels, jeton UUID. Plafond absent ou `null` pour toutes les lignes. Renvoie le [flux NDJSON de la fenêtre SQL](API.md#lecture-progressive-de-la-fenêtre-sql). Envoyez `{id, jeton, arreter:true}` à la même route pour l’interrompre. Le mode JSON sans `flux:true` garde son API et son plafond par défaut de 1 000 lignes. |
| POST `/api/modules/jointures/export` | `{id, sql, valeurs, separateur, bom, encodage}`. Prépare la requête et émet `{ticket}`. Le séparateur, le BOM et l’encodage sont facultatifs. `encodage` vaut `utf8` ou `utf16le`. |
| GET `/api/modules/jointures/export?id=…&ticket=…` | Téléchargement `text/csv` en flux. Ticket lié à la session, valable deux minutes et consommé une fois. |
| POST `/api/modules/jointures/vue` | `{id, nom, sql, valeurs, confirmation:true}`. Renvoie `{nom}`. Le mode lecture seule renvoie 403. |

Une erreur SQLite avant le début de l’export produit l’erreur JSON commune. Un échec pendant l’écriture interrompt le téléchargement. Le bilan de l’aperçu en flux fournit les positions d’erreur en unités UTF-16 à partir de zéro, ou `-1` si SQLite n’a pas précisé de position. Une interruption apparaît dans le bilan avec le code SQLite 9.
