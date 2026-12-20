# Concepteur de table

Le module `concepteur-table` couvre F-129, F-130, F-131 et F-133. Il utilise la connexion de la base sélectionnée dans l’explorateur. Les tables temporaires d’une fenêtre de requête ouverte sur une connexion enfant restent propres à cette fenêtre.

## Créer une table

1. Faites un clic droit sur la **base**, puis choisissez **Nouvelle table…** dans le groupe d’édition. Le dossier Tables de cette version de l’explorateur ne transmet aucune cible de menu. La commande accepte aussi une cible de type `tables` si le socle la fournit.
2. Choisissez le schéma et donnez un nom à la table. Le sélecteur propose `main`, `temp` et les schémas déjà attachés à la connexion. Le socle interdit actuellement ATTACH et DETACH. L’explorateur affiche seulement `main`.
3. Saisissez les colonnes. La touche Tab parcourt les champs et les boutons. Entrée ou Espace active les boutons d’ajout, de retrait et de déplacement. Utilisez Alt+Haut ou Alt+Bas dans une ligne, ou glissez-la par sa poignée. Les flèches permettent aussi de la déplacer à la souris.
4. Vérifiez le CREATE et les messages. **Créer** demande confirmation. Le serveur exécute le CREATE et `PRAGMA foreign_key_check` sur la nouvelle table dans la même transaction. Une erreur annule la création. Après validation, le document relit la table en mode modification et actualise l’explorateur.

Les noms vides ou uniquement blancs, les noms de colonnes en double, le caractère nul et les noms de tables commençant par `sqlite_` sont refusés. Les guillemets internes sont doublés. Schéma, table, colonnes, contraintes et collations sont cités séparément. Exemple de définition utilisable dans l’onglet SQL avec le schéma main.

```sql
CREATE TABLE "main"."lignes d’achat" (
  "commande" INTEGER NOT NULL,
  "produit" TEXT COLLATE "NOCASE",
  "quantité" INTEGER DEFAULT 1 CHECK ("quantité" > 0),
  "prix" REAL NOT NULL,
  "montant" REAL GENERATED ALWAYS AS ("prix" * "quantité") STORED,
  CONSTRAINT "clé ligne" PRIMARY KEY ("commande", "produit"),
  CONSTRAINT "prix positif" CHECK ("prix" >= 0)
) STRICT, WITHOUT ROWID;
```

### Règles des colonnes et options

| Champ | Utilisation |
| --- | --- |
| Type | Saisie libre avec suggestions INTEGER, REAL, TEXT, BLOB et NUMERIC. Sans type, SQLite utilise l’affinité BLOB. En mode STRICT, choisir INT, INTEGER, REAL, TEXT, BLOB ou ANY. |
| NOT NULL et DEFAULT | La valeur par défaut est un fragment SQL. Écrire par exemple `'Paris'`, `0`, `CURRENT_TIMESTAMP` ou `(lower('ABC'))`. Une case vide omet la clause. |
| Clé primaire | Cocher les colonnes dans l’ordre des rangs désirés. Décocher puis recocher pour changer l’ordre. Une seule clé est admise. WITHOUT ROWID impose une clé primaire et rend ses colonnes obligatoires. |
| AUTOINCREMENT | Réservé à une clé simple INTEGER PRIMARY KEY sur une table avec rowid. SQLite conserve le plus grand identifiant attribué dans sqlite_sequence. Cette protection contre la réutilisation entraîne des écritures supplémentaires. |
| UNIQUE et CHECK | Les champs de la grille s’appliquent à une colonne. Pour une contrainte de table, utiliser les boutons sous la grille. Indiquer un nom facultatif et des colonnes ordonnées ou une expression sans le mot CHECK. |
| COLLATE | Liste obtenue par `PRAGMA collation_list`. Le choix par défaut omet la clause. |
| Génération | VIRTUAL évalue l’expression en lecture. STORED l’enregistre à l’écriture. Une colonne générée ne prend ni DEFAULT ni clé primaire. |

La version effective, y compris sous simulation, désactive les colonnes générées avant SQLite 3.31 et STRICT avant 3.37. Le serveur contrôle aussi ces restrictions sur le SQL saisi directement.

### Relations

Indiquez les colonnes locales dans l’ordre de correspondance, la table parente du même schéma et ses colonnes. Laissez vide la liste des colonnes parentes pour référencer implicitement la clé primaire. Une relation simple peut être déclarée directement sur la colonne avec REFERENCES, notamment pour un ajout par ALTER. Une relation composite s’écrit au niveau table.

ON UPDATE et ON DELETE acceptent NO ACTION, RESTRICT, CASCADE, SET NULL et SET DEFAULT. DEFERRABLE INITIALLY DEFERRED reporte la vérification à la validation de la transaction. Un bandeau signale que `foreign_keys` est inactif. Le concepteur ne modifie pas ce réglage. Le contrôle à la création porte sur la table vide et les incompatibilités que SQLite détecte à ce stade. Il ne garantit pas la validité des futurs enregistrements.

## SQL, lecture et fidélité

Chaque saisie dans la grille produit un aperçu. **SQL** ouvre l’éditeur partagé. Après 300 ms sans nouvelle saisie ou sur **Vérifier**, le serveur lit la définition et prépare une instruction sans l’exécuter. Pour modifier à nom inchangé, il emploie un nom d’essai. Les réponses périmées sont ignorées. La préparation du CREATE ne vérifie ni les données existantes ni tous les effets d’un ALTER. Une erreur à l’exécution annule la transaction.

Une saisie SQL reconnue remet la grille à jour. Un texte non compris reste intact dans l’éditeur. Un message explique le verrouillage de la grille et de l’application. Corrigez le SQL pour les réactiver. Le même lecteur traite le CREATE du catalogue. Si ce dernier ne se représente pas fidèlement, le document indique la table et affiche son script d’origine pour le reprendre dans une fenêtre SQL.

Le lecteur conserve l’ordre et les noms des clauses, les types à plusieurs mots ou paramétrés, les expressions entre parenthèses, les valeurs DEFAULT, les collations, les contraintes de colonne et de table, les références implicites et explicites, la génération et les options. Il accepte les identifiants délimités et les guillemets doublés. Le SQL réémis peut expliciter VIRTUAL et les actions NO ACTION. Les blancs entre clauses et les citations des noms peuvent changer.

Les colonnes de main sont contrôlées avec `InfosColonnes` et son repli sur `table_info` avant 3.26. Pour les autres schémas, `table_info` décrit les colonnes ordinaires et le CREATE conserve les colonnes générées. Le module confronte les clés aux résultats de `index_list`, `index_xinfo` et `foreign_key_list`. Les index explicites ne deviennent pas des contraintes UNIQUE.

Sont notamment refusés les commentaires, ON CONFLICT, les directions ASC ou DESC et les collations dans une liste de clé, MATCH, les variantes de différabilité autres que celle proposée, les clauses NULL explicites, certaines clauses répétées, les retours chariot dans les citations et les suites d’instructions. Les scripts IF NOT EXISTS et CREATE TABLE AS SELECT ne sont pas des entrées du concepteur. Les tables système, virtuelles et auxiliaires sont exclues.

## Modifier une table

Sur une table ordinaire, choisissez **Modifier la table…**. Le document montre la définition cible et les instructions prévues. La colonne **Source** est le nom qui fournit les données existantes. Renommer dans la grille conserve cette association. En SQL, un nom inconnu est traité comme un ajout. Sélectionnez alors sa source dans la grille pour indiquer un renommage. Vérifiez les correspondances et l’avertissement de perte de données avant de confirmer. Adaptez manuellement les expressions qui nomment une colonne renommée.

| Changement | Choix du concepteur |
| --- | --- |
| Ajout en fin de table | ADD COLUMN si la colonne ne déclare ni PRIMARY KEY ni UNIQUE ni STORED. DEFAULT doit être constant sans parenthèses, hors CURRENT_DATE, CURRENT_TIME et CURRENT_TIMESTAMP. NOT NULL exige un défaut non nul. Avec `foreign_keys` actif, REFERENCES impose un défaut nul ou absent. |
| Renommage de colonne | RENAME COLUMN à partir de 3.25 si la source est connue, les autres propriétés inchangées et la destination libre à cette étape. |
| Suppression de colonne | DROP COLUMN à partir de 3.35 si une colonne ordinaire subsiste. Les clés, expressions dépendantes, index, références, vues et déclencheurs détectés écartent cette voie. |
| Renommage de table | RENAME TO en dernier. Avant 3.25, une vue ou un déclencheur qui cite la table motive une reconstruction. Avant 3.26, même précaution pour les références avec `foreign_keys` inactif. Un simple changement de casse est orienté vers la reconstruction. |
| Autres changements | Les types, contraintes, expressions, options ou positions modifiés et les changements combinés non représentables par la séquence précédente nécessitent une reconstruction. |

La recherche de dépendances est lexicale et prudente. Elle peut retenir un homonyme et manquer une dépendance indirecte ou temporaire. SQLite garde la décision finale. Le concepteur ne tente pas automatiquement une reconstruction après un échec.

**Appliquer** demande confirmation. Hors reconstruction, le serveur compare le CREATE d’origine à celui du catalogue et recalcule les instructions sous verrou d’écriture. Tous les ALTER sont validés ensemble ou annulés. Une transaction déjà ouverte et une connexion en lecture seule interdisent l’application.

Quand une reconstruction est requise, l’interface affiche le motif et demande le plan au module E2. Vérifiez les étapes et avertissements. Si la copie est impossible, un deuxième accord explicite est requis. Le chemin de la copie réalisée est affiché après réussite. Si le service de reconstruction est absent, l’application reste désactivée. Voir le [contrat des routes](API.md#concepteur-de-table).
