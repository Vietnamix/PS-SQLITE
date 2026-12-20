# API locale de PS-SQLITE J0.1

## Démarrer

Depuis le dossier du code, ouvrir la base d’essai en lecture seule avec le navigateur par défaut.

```powershell
.\dist\PS-SQLITE.ps1 -Base .\essais\ventes-essai.sqlite -LectureSeule
```

Sans `-Base`, l’application démarre sur l’accueil. `-Base` attend un fichier existant. `-NoBrowser` conserve le lien dans la console sans lancer de navigateur.

Sans `-Port`, le script essaie de démarrer l’écoute sur 8780. En cas de conflit, il passe au port suivant, jusqu’à 8789 inclus. Un autre échec, par exemple un refus d’accès, arrête la tentative. Avec `-Port`, seul le port demandé est essayé. Utilisez toujours le lien affiché par la console. L’adresse et le nom du cookie dépendent du port retenu.

Avec `powershell.exe -File` ou `pwsh -File`, le serveur écrit les messages de démarrage et d’arrêt sur la sortie standard. Il envoie les avertissements et les erreurs sur la sortie d’erreur. Un échec de l’écoute renvoie le code 1.

Si les deux flux aboutissent directement à la console, le serveur utilise temporairement UTF-8 et rétablit l’encodage initial à la fin, y compris si l’écoute échoue. Dès qu’un flux est redirigé, les deux gardent la page de codes de sortie de la console au lancement. Cela vaut aussi pour une capture PowerShell avec `2>&1`. Sous `cmd.exe`, lisez les fichiers redirigés avec cette même page de codes.

Un programme qui décode les octets avec un autre encodage, par exemple Windows-1252 pour une console IBM437, peut encore afficher des caractères incorrects. Le serveur ne peut pas détecter ce choix du lecteur. Les caractères absents de la page de codes peuvent aussi être remplacés.

## Arrêter le serveur

**Quitter** est disponible même sans base ouverte. La page recueille les [décisions de fermeture](REQUETE.md#transactions-et-fermeture), puis demande l’arrêt de toute l’instance. Les autres pages connectées perdent aussi l’accès. Une transaction ouverte dans une autre page ou sur une connexion de base bloque cet arrêt. Terminez-la depuis la connexion concernée et réessayez.

`-ArretInactivite` fixe le délai en minutes entières depuis le démarrage ou le dernier signal de présence reçu. Il vaut 30 par défaut. La valeur 0 désactive l’arrêt automatique. Chaque page émet un signal au chargement, toutes les 30 secondes, lors des changements de visibilité et à la restauration depuis le cache de navigation. Un navigateur peut espacer les signaux en arrière-plan ou suspendre complètement la page. Choisissez un délai suffisant pour les absences prévues. Un client HTTP qui souhaite conserver l’instance doit aussi envoyer des signaux.

À l’expiration du délai, le serveur attend la fin des demandes, des travaux SQLite et des imports. Une transaction ouverte maintient le serveur en marche sans validation ni annulation automatique. Si le délai reste dépassé après la levée du dernier blocage, le serveur annonce l’arrêt dans la console et termine le script.

Un arrêt accepté interdit les nouveaux travaux. Le serveur clôt la réponse HTTP, demande `PRAGMA wal_checkpoint(TRUNCATE)` pour chaque base ouverte en écriture, libère les connexions et les fichiers téléversés, puis rend le port. Une connexion externe peut empêcher la troncature du journal. Un avertissement le signale dans la console. Le serveur ne change pas le mode de journalisation.

Ctrl+C force l’arrêt. Il interrompt les travaux, débloque les échanges HTTP en cours et attend les pipelines. Le même nettoyage libère les bases et le port. Les transactions encore ouvertes sont annulées.

Le fichier livré requiert Windows, le mode PowerShell `FullLanguage`, la DLL système `winsqlite3.dll` et le droit d’écouter le préfixe local. Il ne configure aucune réservation d’URL.

## Accès et conventions

- Seul le préfixe `http://localhost:<port>/` est enregistré. Utiliser le lien de la console une seule fois dans le navigateur ou dans un client HTTP. Ne pas le transmettre ni le journaliser.
- `GET /?jeton=<secret>` échange les 32 octets aléatoires encodés en hexadécimal contre un secret de session distinct. Le serveur envoie `303`, `Location: /` et le cookie `PSQL<port>` avec `Path=/`, `HttpOnly` et `SameSite=Strict`. Le jeton est consommé. Les autres accès, ressources comprises, exigent le cookie. Redémarrer le serveur pour obtenir un nouveau lien si le cookie a été perdu.
- Le serveur accepte les requêtes de boucle locale. Le gestionnaire contrôle `Host` contre `localhost:<port>` et `127.0.0.1:<port>`. Un en-tête `Origin` présent doit valoir `http://` suivi du même hôte et du même port. HTTP.sys peut refuser un hôte avant le gestionnaire.
- Les POST JSON attendent un objet en UTF-8, le type `application/json` et une longueur connue de 1 048 576 octets au maximum. La route de téléversement accepte un flux binaire à longueur connue ou en transfert segmenté. Les réponses JSON utilisent le type `application/json` en UTF-8.
- Le cookie donne accès aux fichiers du compte qui a lancé le script, y compris en écriture hors lecture seule. La route SQL accepte des lots arbitraires. Réserver ce service à une session locale de confiance.
- L’identifiant `id` est opaque et valable jusqu’à la fermeture de la session ou du serveur. Tous les clients possédant le même cookie voient les mêmes sessions. Les travaux d’une session s’exécutent en série sur son thread propriétaire.

## Routes

| Méthode et route | Entrée | Réponse |
| --- | --- | --- |
| `POST /api/presence` | `{}` | `{}` après remise à zéro du délai commun à toutes les pages |
| `POST /api/arret` | `{}` | `{}` si l’arrêt est accepté, avant le nettoyage. Un refus laisse le serveur accessible. |
| `GET /api/capacites` | Aucune | Objet des capacités du moteur et de l’hôte |
| `GET /api/dossier?chemin=…&type=…` | Chemin encodé dans l’URL, `type` et `parentSiFichier` facultatifs | Objet avec `chemin`, `parent` et `entrees` |
| `GET /api/sessions` | Aucune | Tableau des sessions ouvertes |
| `POST /api/ouvrir` | `{"chemin":"essais/ventes-essai.sqlite","lectureSeule":true}` | Session ouverte sur un fichier existant |
| `POST /api/creer` | `{"chemin":"nouvelle.sqlite"}` | Session ouverte sur une base vide. Un fichier existant est préservé et provoque une erreur |
| `POST /api/fermer` | `{"id":"…"}` | `{}` après interruption et fermeture |
| `GET /api/schema?id=…` | Identifiant de session | Tableau des tables et vues de `main` |
| `GET /api/schema/complements?id=…` | Identifiant de session | Objet `{systeme, virtuelles, index, declencheurs}` pour l'explorateur : tables système avec leur nombre de lignes, tables virtuelles avec module et tables auxiliaires, index explicites (table, `unique`, `partiel`), déclencheurs (table, `moment`, `evenement`) |
| `GET /api/schema/objet?id=…&nom=…` | Session et nom d'une table ou d'une vue, encodés en UTF-8 dans l'URL | Détail lu à l'ouverture du nœud : `colonnes` (type, `nonNul`, `defaut`, `primaire`, `generee`, `autoincrement`), `cles` (`primaire`, `etrangeres` avec `surMaj` et `surSuppr`), `contraintes` (UNIQUE, CHECK lues dans le CREATE), `index` (colonnes, DESC, COLLATE, expression, `automatique`), `declencheurs`. 400 si l'objet n'existe pas |
| `POST /api/executer` | `id`, `sql`, éventuellement `noms`, `valeurs`, `plafond` | Jeux de lignes et bilan du lot |
| `POST /api/interrompre` | `{"id":"…"}` | `{"interrompu":true}` si un travail était en cours, sinon `false` dans le même objet |
| `POST /api/televerser?id=…` | Session dans la requête d’URL, octets dans le corps | Identifiant du téléversement et taille en octets |
| `GET /api/modules/historique?n=…` | Nombre d’entrées de 1 à 5 000, 1 000 par défaut | `{actif, fichier, maximum, erreur?, entrees[{date, base, sql, tronque?, dureeMs, lignes, erreur?}]}`, la plus récente en tête. `actif` vaut `false` avec `-SansHistorique` |
| `POST /api/modules/historique/vider` | `{}` | `{}` après suppression du fichier d’historique |
| `GET /api/modules/brouillons?page=…` | `page` : 32 chiffres hexadécimaux minuscules tirés par la page à son chargement | `{actif, dossier, brouillons[{id, date, contenu}]}` : [brouillons](#brouillons-des-fenêtres-sql) des pages fermées, le plus récent en tête. `actif` vaut `false` avec `-SansHistorique` |
| `POST /api/modules/brouillons/ecrire` | `{page, cle, numero, base, texte}`, éventuellement `lectureSeule`, `titre`, `fichier` | `{}` après écriture atomique du brouillon de l’onglet |
| `POST /api/modules/brouillons/supprimer` | `{page, cle, numero}` | `{}`, y compris pour un brouillon absent |
| `POST /api/modules/brouillons/presence` | `{page}` | `{}` : la page compte comme ouverte 120 s de plus |
| `POST /api/modules/brouillons/depart` | `{page}` | `{}` : la page est partie, ses brouillons seront proposés |
| `POST /api/modules/brouillons/retirer` | `{id}` d’un brouillon reçu dans la liste | `{}`, ou 400 si sa page est encore ouverte |
| `POST /api/modules/sauvegarde/lancer` | `{id, chemin, travail, verifier?, compresser?, remplacer?}` ; `travail` : 16 à 64 chiffres hexadécimaux minuscules choisis par le client | Si le fichier existe sans `remplacer` : `{confirmer:true, chemin}`. Sinon flux NDJSON : `{etape:"copie", pages, total}` au plus toutes les 150 ms, `{etape:"verification"}`, `{etape:"compression"}`, puis `{fin:true, messages:[], chemin, octets, pages, taillePage, compresse, dureeMs, verification?}` ou `{messages:[], erreur, interrompue}` |
| `POST /api/modules/sauvegarde/interrompre` | `{travail}` | `{interrompu}` : `false` si aucune sauvegarde de ce nom n’est en cours |
| `POST /api/modules/maintenance/etat` | `{id}` | État de la base pour le document de maintenance, voir [Maintenance](#maintenance) |
| `POST /api/modules/maintenance/integrite` | `{id, travail, controle, maximum?}` | Flux NDJSON du contrôle d’intégrité, permis en lecture seule |
| `POST /api/modules/maintenance/statistiques` | `{id, travail, action, type?, nom?}` | Flux NDJSON d’ANALYZE, de `PRAGMA optimize` ou de REINDEX |
| `POST /api/modules/maintenance/vacuum` | `{id, travail, accord:true, autoVacuum?}` | Flux NDJSON du VACUUM, ou 409 si une transaction est ouverte sur la base |
| `POST /api/modules/maintenance/vacuum-into` | `{id, travail, chemin, remplacer?}` | `{confirmer:true, chemin}` si le fichier existe sans `remplacer`, sinon flux NDJSON de VACUUM INTO |
| `POST /api/modules/maintenance/vacuum-incremental` | `{id, travail, pages?}` | Flux NDJSON de `PRAGMA incremental_vacuum` |
| `POST /api/modules/maintenance/checkpoint` | `{id, travail, mode}` | Flux NDJSON de `PRAGMA wal_checkpoint` |
| `POST /api/modules/maintenance/interrompre` | `{travail}` | `{interrompu}` : `false` si aucune opération de maintenance de ce nom n’est en cours |
| `GET /api/modules/scripts/objets?id=…` | Identifiant de session | `{tables[{nom, virtuelle, module, sansRowid, strict, autoincrement}], vues[{nom}], index[{nom, table, unique}], declencheurs[{nom, table}], sequence}` dans l’ordre de création, lu sur une connexion dédiée en lecture seule. Ni objets `sqlite_*`, ni index automatiques, ni tables auxiliaires des tables virtuelles. 404 si la base est introuvable |
| `POST /api/modules/scripts/generer` | `{id, travail, tables?, vues?, index?, declencheurs?, schema?, donnees?, existants?, transaction?, clesEtrangeres?, lignesParInsert?, sequence?, chemin?, remplacer?}`. Le client choisit pour `travail` 16 à 64 chiffres hexadécimaux minuscules. Voir les [options et valeurs par défaut](SCRIPTS.md#route-de-génération). | `{confirmer:true, chemin}` si le fichier existe sans accord de remplacement. Sinon, flux NDJSON de paquets `{etape, objet, objets, totalObjets, lignes, totalLignes, caracteres, texte?}`, puis `{fin:true, messages:[], tables, vues, index, declencheurs, lignes, avertissements[], caracteres, instructions, dureeMs, chemin?, octets?}` ou `{messages:[], erreur, interrompue, tropGrand?}`. Sans `chemin`, concaténer les champs `texte` de l’aperçu limité à 4 194 304 unités UTF-16. |
| `POST /api/modules/scripts/interrompre` | `{travail}` | `{interrompu}` : `false` si aucune génération de ce nom n’est en cours |
| `POST /api/modules/proprietes/objet` | `{id, type, nom}` ; `type` : `table`, `view`, `index`, `trigger` ou `systeme` | Propriétés de l’objet de `main`, ou `{disparu:true, …}` : voir [Propriétés](#propriétés) |
| `POST /api/modules/proprietes/base` | `{id}` | Fichiers, version, lecture seule et PRAGMA de la base |
| `POST /api/modules/proprietes/mesurer` | `{id, type, nom, mesure, travail}` ; `mesure` : `lignes` ou `taille` ; `travail` comme pour la sauvegarde | Comptage ou taille `dbstat` sur une connexion enfant, `{interrompu:true}` après un arrêt |
| `POST /api/modules/proprietes/interrompre` | `{travail}` | `{interrompu}` : `false` si aucune mesure de ce nom n’est en cours |
| `POST /api/modules/recherche` | `{id, texte, casse?, accents?, motEntier?, expression?, types?, lieux?}` | `{objets[], total, objetsTrouves, parcourus, schemas[], tronque, avertissements[], dureeMs}` : [recherche dans le schéma](#recherche-dans-le-schéma), lecture seule, permise avec `-LectureSeule` |
| `POST /api/modules/index/…` | `charger`, `valider`, `appliquer`, `interrompre`, `supprimer`, `redondances` | Concepteur d’index et rapport des index redondants : voir [Index](#index) |
| `POST /api/modules/reconstruction/plan` | `{id, schema?, table, nouveauNom?, corps, colonnes, travail?}` | [Reconstruction de table](#reconstruction-de-table) en douze étapes, objets à recréer, avertissements et possibilité de copie |
| `POST /api/modules/reconstruction/executer` | Même définition avec `confirme:true` et éventuellement `sansCopie:true` | `{ok, duree, dureeMs, dureeCopie, copie, verificationCles}`, avec les détails de l’erreur en cas d’échec du moteur |
| `POST /api/modules/reconstruction/interrompre` | `{travail}` | `{interrompu}` pour le travail en attente ou en cours |
| `POST /api/modules/concepteur-table/…` | `charger`, `valider`, `appliquer` | Création et modification de table, voir [Concepteur de table](#concepteur-de-table) |
| `GET /api/modules/a-propos` | Aucune | Objet `{produit, version, date, description, auteur, courriel, societe, sqlite, simulee, limitations[], dll, versionDll, windows, clr, composants[{nom, version, licence}]}` |

### Capacités

`sqlite` et `version` donnent la version textuelle et le numéro entier SQLite. `produitVersion` donne la version de PS-SQLITE (`Produit.cs`). `powershell`, `lectureSeule` et `dossier` décrivent le serveur. `compile_options`, `function_list` et `module_list` sont des listes triées de noms distincts relevés au lancement. Un PRAGMA inconnu peut produire une liste vide. `positionErreur` indique si la DLL expose `sqlite3_error_offset`.

### Chemins et sessions

Les chemins relatifs de l’API partent du dossier de lancement. Les chemins locaux absolus sont acceptés. Les URI SQLite sont réservées au constructeur C# de bas niveau. Le navigateur de dossiers retourne au maximum 1 000 entrées contenant `nom`, `chemin` et le booléen `dossier`. Il ignore les entrées masquées et système. À la racine, `parent` vaut `null`.

La liste contient les dossiers et les fichiers du type demandé. Le serveur accepte `type=bases` (par défaut) pour `.db`, `.db3`, `.sqlite` et `.sqlite3`, `type=csv` pour `.csv`, `.tsv` et `.txt` ou `type=sql` pour `.sql` et `.txt`. Toute autre valeur donne une réponse `400`. La saisie directe reste disponible pour les autres extensions.

Avec `parentSiFichier=1`, un chemin qui ne désigne pas un dossier existant et qui se termine par un nom est interprété comme un chemin de fichier. La réponse liste alors son dossier parent, s’il est accessible, même si le fichier n’existe pas encore. Un chemin de dossier se terminant par une barre oblique ou une barre oblique inverse reste traité comme tel.

Exemple de session avec un identifiant fictif

```json
{"id":"00000000000000000000000000000001","nom":"ventes.sqlite","chemin":"D:\\Données\\ventes.sqlite","lectureSeule":true}
```

Le mode global `-LectureSeule` prime sur le mode demandé pour la session. Par défaut, l’ouverture demande la lecture et l’écriture. Utiliser le champ `lectureSeule` de la réponse pour connaître le mode effectif. Les clés étrangères sont activées et l’attente sur verrou est de 5 000 ms à l’ouverture. Aucun passage automatique en WAL. L’autorisateur refuse notamment ATTACH, DETACH et les modifications de `query_only`, `trusted_schema` et `writable_schema`.

### Téléversement

Envoyer les octets du fichier dans le corps avec `Content-Type: application/octet-stream`. Le serveur lit le flux par blocs et produit par exemple `{"id":"ee019aa557fa4a11b869c2dd3411710f","taille":532}`. Cet identifiant désigne un fichier dans la session de la requête. Le module peut le relire avec `Session.OuvrirTeleversement(id)`. Le serveur retire les écritures incomplètes et le dossier de la session à sa fermeture.

`-TailleMaxTeleversement` fixe la limite **par fichier**, en octets, de 1 à 2 147 483 647. La valeur par défaut est 67 108 864 octets (64 Mio). `-DossierTemporaire` choisit la racine des dossiers de session. Par défaut, le serveur utilise le répertoire temporaire Windows du compte. Les fichiers sont stockés sous un nom généré par le serveur. Le téléversement est disponible même pour une session SQLite en lecture seule. La politique de lecture seule continue de régir les opérations SQL.

Le serveur renvoie `404` si la session est introuvable, `413` si la longueur annoncée ou le flux reçu dépasse la limite et `415` si le type du corps est incorrect. Une longueur connue qui ne correspond pas au flux lu produit une erreur. Les contrôles de boucle locale, d’origine et de cookie s’appliquent à cette route.

### Schéma

Chaque objet porte `nom`, `type` (`table` ou `view`), `colonnes`, `cles` et `nombre`. Les noms internes commençant par `sqlite_` sont exclus. Les colonnes générées visibles sont incluses si `table_xinfo` est disponible. Les comptages sont exacts au moment de chaque lecture. Une vue complexe peut prendre du temps. En cas d’erreur sur un objet, `nombre` reste nul et `erreur` contient le diagnostic. Une interruption arrête toute la lecture.

| Tableau | Champs |
| --- | --- |
| `colonnes` | `nom`, `type` déclaré, `primaire` (0 ou rang dans la clé à partir de 1), `obligatoire` (indicateur NOT NULL de SQLite, 0 ou 1) |
| `cles` | `id` de contrainte dans la table, `ordre` à partir de 0, colonne source `de`, `table` cible, colonne cible `vers` (peut être nulle pour une référence implicite à la clé primaire) |

Pour reconstituer une clé étrangère composite, regrouper par table source et par `id`, puis ordonner par `ordre`.

### Recherche dans le schéma

`POST /api/modules/recherche` cherche un texte dans les noms d’objets, les noms de colonnes et le SQL de `sqlite_master`, sur tous les schémas de la connexion de la base (`main`, `temp`, bases attachées). Le guide [RECHERCHE.md](RECHERCHE.md) décrit l’interface.

| Champ | Contrat |
| --- | --- |
| `id` | Session de la base, 404 si elle est absente |
| `texte` | Chaîne de 1 à 500 caractères, non blanche |
| `casse`, `accents` | Booléens, `false` par défaut : la comparaison ignore la casse et les accents. `true` les respecte. |
| `motEntier` | Booléen : l’occurrence n’est ni précédée ni suivie d’une lettre, d’une marque, d’un chiffre ou d’un `_` |
| `expression` | Booléen : `texte` est une expression régulière .NET (mode multiligne), avec un délai de 250 ms par texte évalué |
| `types` | Tableau parmi `table`, `view`, `index`, `trigger` ; tous par défaut |
| `lieux` | Tableau parmi `nom`, `colonne`, `sql` ; tous par défaut |

Exemple de réponse, abrégée, avec une durée illustrative

```json
{"objets":[
  {"schema":"main","type":"table","nom":"commandes","table":"commandes","sql":"CREATE TABLE commandes(id, montant REAL)",
   "nombre":2,"partiel":false,"occurrences":[
     {"lieu":"colonne","colonne":"montant","debut":0,"fin":7},
     {"lieu":"sql","ligne":1,"debut":27,"fin":34}]}],
 "total":2,"objetsTrouves":1,"parcourus":9,"schemas":["main","temp"],"tronque":false,"avertissements":[],"dureeMs":3}
```

- Les objets sont rangés par schéma (`main`, `temp`, puis l’ordre de `PRAGMA database_list`), par type puis par nom sans casse. Les noms commençant par `sqlite_` sont exclus. `table` reprend `tbl_name`, `sql` le texte complet de `sqlite_master` (ou `null`).
- `debut` (inclus) et `fin` (exclue) sont en **unités UTF-16** dans le nom, la colonne ou le SQL selon `lieu`. `ligne` numérote à partir de 1 la ligne du SQL où commence l’occurrence. Sans respect des accents, ces positions restent celles du texte d’origine.
- `nombre` compte toutes les occurrences de l’objet, `occurrences` en détaille au plus 100 (`partiel:true` au-delà). `total` additionne les `nombre`, `objetsTrouves` compte les objets trouvés, `parcourus` les objets examinés après le filtre de type. Au-delà de 5 000 objets trouvés, la liste est coupée et `tronque` vaut `true`.
- `avertissements` liste `{schema, type, nom, erreur}` pour chaque table ou vue dont les colonnes n’ont pu être lues (vue invalide, module virtuel absent). La recherche continue.
- Une entrée invalide, une expression régulière invalide, un motif plus lent que le délai ou une recherche qui dépasse le budget de 5 000 ms donnent 400 avec `erreur`.
- La route ne fait que lire. Elle est permise en lecture seule et avec `-LectureSeule`.

### Exécution et interruption

Exemple de corps POST sur la base d’essai

```json
{
  "id": "00000000000000000000000000000001",
  "sql": "SELECT id, prenom FROM clients WHERE ville = :ville AND id <= ? ORDER BY id",
  "noms": {":ville": "Toulouse"},
  "valeurs": [14],
  "plafond": 1000
}
```

Exemple de réponse sur une session neuve, avec une durée illustrative

```json
{
  "jeux": [{
    "colonnes": ["id", "prenom"],
    "lignes": [[5, "Léa"]],
    "nombre": 1,
    "plafondAtteint": false
  }],
  "modifications": 0,
  "dernierId": 0,
  "dureeMs": 2
}
```

- Les clés nommées conservent le préfixe SQLite (`:`, `@`, `$`) et la casse. Les valeurs des `?` sont consommées dans l’ordre du lot. Préférer les `?` simples aux indices explicites. Un paramètre manquant produit une erreur. Les valeurs JSON simples admises sont les chaînes, nombres, booléens et valeurs nulles. La liaison de BLOB en entrée s’utilise en C# avec `byte[]`.
- Citer les identifiants séparément en doublant les guillemets doubles internes et en entourant le nom de guillemets doubles. Les valeurs sont liées par paramètres. Chaque instruction qui renvoie des colonnes produit un jeu. L’ordre des colonnes et les noms en double sont conservés.
- Le plafond est un entier de 1 à 100 000 par jeu, avec 1 000 par défaut. Le lecteur s’arrête à la ligne du plafond et finalise l’instruction. `plafondAtteint` vaut donc aussi `true` si la dernière ligne est exactement celle du plafond. Aucun curseur ne reste ouvert pour une page suivante sur cette route : seule la fenêtre SQL en flux garde un curseur, voir [Lire la suite d’un jeu plafonné](#lire-la-suite-dun-jeu-plafonné).
- SQLite lit les entiers en Int64. Hors de l’intervalle exact JavaScript de -9 007 199 254 740 991 à 9 007 199 254 740 991, ils deviennent des chaînes décimales. Les réels finis sont des nombres, les infinis des chaînes, les BLOB des objets `{"base64":"…"}` et les NULL des `null`. La grille affiche les dates UTC stockées.
- `modifications` et `dernierId` reflètent `sqlite3_changes` et `sqlite3_last_insert_rowid` de la connexion. Un SELECT peut donc conserver les compteurs d’une écriture précédente. `dureeMs` couvre l’exécution et la construction du JSON sur le thread SQLite. La file, le transport et le rendu sont exclus.
- La réponse est construite en C# pendant la lecture, puis envoyée en un bloc. La limite SQLite de longueur est fixée à 16 Mio et l’écrivain contrôle la taille après chaque valeur de ligne à 32 × 1 024 × 1 024 caractères. Réduire le plafond pour les jeux larges.
- L’interruption vise le travail en cours. Les travaux en attente reprennent ensuite. Un lot ne crée aucune transaction implicite commune aux instructions. Utiliser explicitement BEGIN, COMMIT et, selon l’état transactionnel, ROLLBACK pour un traitement atomique.

### Propriétés

Les routes du module `proprietes` sont en lecture seule, y compris sur une base ouverte en écriture. `objet` et `base` s’exécutent sur la connexion de la session, dans sa file de travaux. `mesurer` ouvre une connexion enfant dans le même mode que la base, y exécute la mesure et la ferme : la connexion de la base reste disponible pendant un comptage. La fermeture de la base ou du serveur interrompt la mesure. Voir le [guide](PROPRIETES.md).

| Route | Réponse 200 |
| --- | --- |
| `objet` | `{nom, type, nature, typeSqlite, schema, table, parent, sql, version, options?, structure, lignes, comptable, stockage, dbstat, dureeMs}` |
| `base` | `{chemin, nom, fichier, wal, shm, journal, lectureSeule, lectureSeuleSqlite, fichierLectureSeule, sqlite, version, simulee, options, dureeMs}` |
| `mesurer` avec `lignes` | `{mesure, nom, nombre, dureeMs}` |
| `mesurer` avec `taille` | `{mesure, nom, disponible:false, dureeMs}` sans `dbstat`, sinon `{mesure, nom, disponible:true, pages, octets, debordement, utile, libre, pagesBase, part, arbres[{nom, role, pages, octets, debordement}], dureeMs}` |
| `mesurer` arrêtée | `{mesure, interrompu:true, dureeMs}`, avec `motif` si la base était fermée |

- `nature` vaut `table`, `view`, `index`, `trigger`, `systeme` (table `sqlite_…`), `schema` (catalogue `sqlite_master`), `virtuelle` ou `auxiliaire` (table interne d’une table virtuelle, nommée dans `parent`). `table` est la table d’un index ou d’un déclencheur. `sql` est `null` pour le catalogue et les index automatiques.
- `options` (tables seulement, pas le catalogue) : `{strict, sansRowid, autoincrement, sequence, virtuelle, module, source}` ; `source` vaut `liste` (`PRAGMA table_list`, depuis 3.37), sinon `create` (analyse du texte CREATE).
- `structure` : pour une table ou une vue `{colonnes, generees, cachees, declencheurs}` et, pour une table, `{index, indexAutomatiques, clesEtrangeres}` ; pour un index `{colonnes, unique, partiel, automatique}` ; pour un déclencheur `{moment, evenement}`. `erreur` remplace ces champs si SQLite ne peut plus décrire l’objet (vue orpheline).
- `lignes` : `{applicable, analyse, stat4, estimation, index}`. `analyse` indique la présence de `sqlite_stat1`, `estimation` le nombre de lignes qu’elle donne (ou `null`) et `index` l’arbre retenu (`null` pour la table elle-même). SQLite n’enregistre pas la date de l’analyse.
- `fichier`, `wal`, `shm` et `journal` : `{chemin, present, octets}`. `options` de la base : `page_size`, `page_count`, `freelist_count`, `tailleCalculee`, `encoding`, `journal_mode`, `auto_vacuum`, `user_version`, `application_id`, `schema_version`, `data_version`, `foreign_keys`, `synchronous`, `cache_size`, lus par des PRAGMA sans argument.
- Un objet renommé, supprimé ou remplacé par un objet d’un autre type donne, sur `objet` et `mesurer`, une réponse 200 `{disparu:true, nom, type, message}`. Une erreur SQL de la mesure (vue orpheline) donne 400 ; un `type`, une `mesure` ou un `travail` invalides aussi ; une session inconnue 404. Un `travail` déjà en cours est refusé (400). Compter un index ou un déclencheur est refusé (400).

### Brouillons des fenêtres SQL

Le module `brouillons` garde le texte des onglets SQL modifiés, un fichier JSON par onglet, dans `%LOCALAPPDATA%\PS-SQLITE\brouillons` ou dans le dossier de la variable `PSSQLITE_BROUILLONS`. Le [guide](REQUETE.md#brouillons) décrit leur usage dans la page. Avec `-SansHistorique`, le serveur n’écrit rien, les routes répondent `{}` après validation de leur entrée, et la liste vaut `{"actif":false,"dossier":null,"brouillons":[]}`.

- `page` est un identifiant de 32 chiffres hexadécimaux minuscules, tiré par la page à chaque chargement. `cle` désigne l’onglet : 1 à 64 lettres ASCII, chiffres ou traits d’union. `base` est un chemin local, normalisé comme pour `/api/ouvrir`. `texte` ne peut pas être vide. Une valeur invalide donne 400.
- Le fichier se nomme `<instance>_<pid>_<début>_<page>_<cle>.json` : identifiant de l’instance, tiré une fois par processus PowerShell (un serveur relancé dans la même console garde le sien), numéro de ce processus et son heure de démarrage en ticks UTC. Il contient `{"base","lectureSeule","titre","fichier","texte"}` en UTF-8 sans BOM. L’écriture prépare `<nom>.json.tmp` dans le même dossier puis remplace le brouillon.
- Dès son premier brouillon, un serveur en marche tient aussi `<instance>_<pid>_<début>.verrou`, ouvert sans partage et effacé à son arrêt ou à la fin du processus.
- `numero` est un entier positif ou nul, croissant pour chaque onglet. Le serveur ignore, en répondant `{}`, une écriture ou une suppression dont le numéro ne dépasse pas celui de la dernière opération appliquée à ce brouillon par cette instance. Les requêtes sont traitées en parallèle : la dernière version envoyée en `keepalive` à la fermeture de la page n’est pas écrasée par une requête plus ancienne arrivée après elle.
- Toute route qui reçoit `page`, sauf `depart`, compte comme signal de présence. Une page est ouverte tant que son dernier signal date de moins de 120 s et qu’elle n’a pas envoyé `depart`. Le départ est définitif : une page partie ne redevient jamais ouverte, mais ses écritures tardives sont encore acceptées.
- La liste ne contient que les brouillons des pages fermées : page partie ou silencieuse de cette instance, ou autre instance arrêtée. Une autre instance compte comme en marche tant que son verrou existe et que son processus existe encore, à numéro et heure de démarrage égaux. La lecture compte la page demandeuse comme ouverte. `id` est le nom du fichier sans `.json`, `date` la date de dernière écriture au format ISO 8601 avec le décalage local. `contenu` reprend le texte brut du fichier, en chaîne JSON à décoder par le client : un fichier abîmé n’empêche pas de lire les autres. Un fichier de plus de 16 Mio, qui ne vient pas de l’application, est rendu par une chaîne vide.
- Pendant la lecture de la liste, le serveur supprime les brouillons de pages fermées dont la dernière écriture date de plus de 30 jours, les fichiers `.json.tmp` de plus d’un jour et les verrous d’un processus disparu sans les effacer, par exemple lors d’un arrêt brutal de Windows. Les fichiers dont le nom n’est ni celui d’un brouillon ni celui d’un verrou ne sont jamais touchés.
- `retirer` supprime un brouillon de la liste après restauration ou abandon. Il refuse en 400 celui d’une page encore ouverte ou d’une autre instance encore en marche.

## Erreurs

Les erreurs du gestionnaire contiennent `erreur`, `code` SQLite (0 pour une erreur applicative), `position` et `dureeMs` depuis le début de la requête. La position est un décalage en octets UTF-8 à partir de zéro dans le lot complet. La valeur -1 indique une position inconnue. Convertir ce décalage avant de sélectionner du texte dans un éditeur JavaScript.

| Statut | Interprétation |
| --- | --- |
| 400 | Erreur SQL, code 9 pour une interruption, paramètres ou chemin invalides |
| 401 | Cookie absent ou incorrect, jeton invalide ou consommé |
| 403 | Hôte ou origine refusés, création en lecture seule |
| 404 | Route ou session absente |
| 409 | Arrêt refusé en raison d’une transaction ouverte, d’une demande ou d’un travail en cours, ou d’un arrêt déjà accepté |
| 413 | Taille excessive ou inconnue |
| 415 | Type de contenu incorrect |
| 503 | Serveur en cours d’arrêt, ou 64 demandes déjà prises en charge. Dans ce dernier cas la réponse ne contient pas de JSON. |

## Fenêtres de requête

Les routes du module `requete` reçoivent des POST JSON authentifiés. Le champ `id` désigne la session de la base dans l’explorateur. Une connexion enfant appartient exclusivement à cette base et ne figure pas dans `GET /api/sessions`. La fermeture de la base ou du serveur interrompt et libère aussi ces connexions.

| Route sous `/api/modules/requete/` | Entrée | Réponse |
| --- | --- | --- |
| `ouvrir` | `{id}` | Session enfant avec son propre `id`, le même fichier et le mode de lecture effectif de la base. Utiliser cet identifiant enfant comme `onglet` ensuite. |
| `executer` | `{id, onglet, sql}` et éventuellement `debut`, `fin`, `courante`, `plafond`, `flux` | `{jeux, messages, transaction, acces, curseur, dureeMs}` ou flux NDJSON |
| `lire-fichier` | `{id, onglet, chemin}` | `{chemin, nom, texte, encodage}` |
| `enregistrer` | `{id, onglet, chemin, texte}`, éventuellement `remplacer:true` | `{chemin, nom}` avec `confirmer:true` si la destination existe et reste à confirmer |
| `objet` | `{id, type, nom, action, argument?, accord?}` | Script, définition, sélection ou confirmation selon [l’action](#actions-sur-les-objets) |
| `vue` | `{id, nom, sql}` ou `{id, nom, ancien}`, éventuellement `version` | `{confirmer:false}` en cas de succès ou `{confirmer:true, version, dependances}` |
| `plan` | `{id, onglet, sql}` | `{instructions, transaction, acces, dureeMs}` : [plan d’exécution estimé](#plan-dexécution-estimé) de chaque instruction, sans exécution ni historique |
| `etat` | `{id, onglet}` | `{transaction, acces, curseur, curseurFerme}` sur le thread propriétaire |
| `suite` | `{id, onglet, nombre}` | Flux NDJSON des `nombre` lignes suivantes du curseur gardé, puis bilan avec `suite.reste`, voir [Lire la suite d’un jeu plafonné](#lire-la-suite-dun-jeu-plafonné) |
| `fermer-curseur` | `{id, onglet}` | `{transaction, acces, curseur, curseurFerme, ferme}`, `ferme` indiquant si un curseur était ouvert |
| `interrompre` | `{id, onglet}` | `{interrompu}` pour le travail en cours, exécution ou lecture de suite |
| `fermer` | `{id, onglet}` | `{}` après libération. Une transaction non validée est annulée et le curseur gardé est fermé. |

Sans `flux:true`, envoyer le texte entier dans `sql`. Les décalages de ce module sont en **unités UTF-16** à partir de zéro, comme dans une zone de texte JavaScript. Le segment commence à `debut` inclus et se termine à `fin` exclue. Une sélection vide ou absente exécute tout. Avec `courante:true`, `debut` désigne le curseur. Le format JSON historique conserve son plafond de 1 000 par défaut et ne garde jamais de curseur. Les commandes de transaction passent par `executer` avec `sql` égal à `COMMIT` ou `ROLLBACK`.

Le serveur renvoie un bilan HTTP 200 même en cas d’erreur d’instruction. Vérifier `messages` avant de conclure au succès. Le lot s’arrête à la première erreur et conserve les jeux terminés. Chaque message contient `debut`, `texte` (au plus 120 unités), `modifications`, `dureeMs` et `fin` au format ISO 8601. Une erreur ajoute `erreur`, `code`, `codeEtendu` et `position` dans le texte entier, ou -1 si indisponible. Les entrées invalides et les sessions absentes suivent les statuts habituels 400 et 404. La route commune `/api/executer` conserve sa convention en octets UTF-8.

`transaction` indique si la validation automatique est désactivée. Le champ `acces` distingue 0 sans accès actif, 1 en lecture et 2 en écriture. Juste après BEGIN, `transaction` peut être vrai avec `acces` à 0. Voir aussi le [guide des fenêtres SQL](REQUETE.md).

### Lecture progressive de la fenêtre SQL

Avec `flux:true`, omettez `plafond` pour lire toutes les lignes ou fournissez un entier de 1 à 100 000 par jeu. Pour une sélection non vide, envoyez dans `sql` uniquement le fragment à exécuter. Les coordonnées facultatives `debut` et `fin` de la sélection d’origine servent à contrôler sa longueur. Les positions retournées sont relatives au fragment. Ajoutez son décalage d’origine aux positions connues avant d’afficher les diagnostics. Pour l’instruction courante, envoyez le texte entier avec `courante:true` et la position du curseur dans `debut`.

La réponse HTTP segmentée de type `application/x-ndjson` contient un objet JSON UTF-8 par ligne. Reconstituez les lignes à travers les limites des blocs HTTP. Exemple simplifié pour un jeu de deux lignes.

```json
{"jeu":0,"colonnes":["id"],"lignes":[[1],[2]]}
{"jeux":[{"jeu":0,"colonnes":["id"],"lignes":[],"nombre":2,"plafondAtteint":false}],"messages":[{"debut":0,"texte":"SELECT id FROM exemple","modifications":0,"dureeMs":1,"fin":"2026-12-17T10:00:00+01:00"}],"transaction":false,"acces":0,"curseur":null,"dureeMs":1}
```

- Les paquets contiennent au plus 512 lignes. Une taille de 262 144 caractères ou une durée de 80 ms peut déclencher un envoi plus tôt, après lecture d’une ligne. Les jeux sont numérotés à partir de zéro. Un jeu vide figure uniquement dans le bilan terminal.
- Le bilan fournit les totaux des jeux terminés et les messages des instructions. Conservez les lignes des paquets. Une interruption peut laisser un jeu partiel absent du bilan. Un flux sans bilan est incomplet. Interrogez `etat` avant de décider de la suite.
- La lecture s’effectue sur le thread SQLite. Quatre paquets au maximum peuvent attendre l’écriture HTTP. La limite de 32 Mio de caractères est contrôlée par lot. La limite globale du format JSON historique reste inchangée. À la fin, à l’arrêt ou en cas d’erreur, SQLite finalise l’instruction, sauf le curseur gardé du dernier jeu plafonné décrit ci-dessous. Cette finalisation ne valide pas une transaction explicite. Pour relancer, demandez `interrompre` et attendez la fin du flux précédent.

### Lire la suite d’un jeu plafonné

En flux, chaque jeu arrêté au plafond porte dans le bilan un champ `suite` :

| Valeur | Sens |
| --- | --- |
| `ouverte` | Dernier jeu du lot, instruction en lecture seule (`sqlite3_stmt_readonly`), et une ligne d’avance existe : l’instruction préparée reste ouverte sur la connexion de l’onglet, placée sur cette ligne qui n’est pas encore envoyée. |
| `complete` | Mêmes conditions, mais la ligne d’avance n’existe pas : le jeu s’arrête pile au plafond, l’instruction est finalisée et aucun curseur n’est gardé. `plafondAtteint` reste `true`. |
| `ecriture` | L’instruction écrit, `RETURNING` compris : elle est finalisée au plafond comme avant. |
| `nonFinal` | D’autres instructions suivaient dans le lot : elle est finalisée comme avant. |

Le champ `curseur` du bilan fait foi : un `interrompre` reçu juste après la lecture de la ligne d’avance ferme le curseur, et `curseur` vaut alors `null` même si le jeu indique `ouverte`. Une erreur ou une interruption pendant la recherche de la ligne d’avance est celle de l’instruction : son message porte l’erreur et le jeu, inachevé, manque au bilan comme après toute erreur de lecture.

Le bilan d’`executer` et la réponse d’`etat` donnent `curseur`, nul sans curseur, sinon `{jeu, lignes, delaiMs}` : numéro du jeu, lignes déjà envoyées pour ce jeu et millisecondes restantes avant la fermeture pour inactivité. `etat` ajoute `curseurFerme`, motif de la dernière fermeture : `fin`, `demande`, `delai`, `execution`, `interruption`, `erreur` ou `fermeture`, nul si aucun curseur n’a été fermé depuis le dernier gardé.

`POST /api/modules/requete/suite` attend `{id, onglet, nombre}`, `nombre` étant un entier de 1 à 100 000, le plafond maximal. La réponse est un flux NDJSON comme celui de l’exécution : des paquets `{"jeu":k,"colonnes":[…],"lignes":[…]}` qui gardent le numéro du jeu d’origine, puis un bilan.

```json
{"jeu":0,"colonnes":["id"],"lignes":[[3],[4]]}
{"transaction":false,"acces":1,"curseur":{"jeu":0,"lignes":4,"delaiMs":600000},"curseurFerme":null,"suite":{"jeu":0,"lues":2,"nombre":4,"reste":true},"messages":[],"dureeMs":1}
```

- `suite.lues` compte les lignes de cet appel et `suite.nombre` le total envoyé pour le jeu. La première ligne envoyée est la ligne d’avance gardée ; après la dernière, le serveur en lit une nouvelle. `suite.reste` vaut donc `true` seulement s’il reste au moins une ligne : à la dernière ligne du jeu, le curseur se ferme aussitôt, avec `reste:false` et `curseurFerme:"fin"`. Un appel ne renvoie jamais zéro ligne avec succès.
- Une erreur ou une interruption pendant la lecture ferme le curseur, car SQLite reprendrait l’instruction au début. Le bilan contient alors un message `{suite:true, jeu, lues, erreur, code, codeEtendu, position:-1, modifications:0, dureeMs, fin}`, avec le code 9 pour une interruption demandée par `interrompre`, et `reste:false`.
- Sans curseur ouvert, la route répond 400 avec « Aucune suite à lire : le curseur de cet onglet est fermé. Exécutez de nouveau la requête. » Un `nombre` absent, non entier ou hors limites donne aussi 400.
- `fermer-curseur` ferme le curseur sur demande et relâche son verrou. Le curseur se ferme aussi avant toute exécution de l’onglet (`COMMIT`, `ROLLBACK` et `BEGIN` compris), à la fin du jeu, après une erreur ou une interruption, à la fermeture de l’onglet ou de la base, à l’arrêt du serveur et après 10 minutes sans lecture de suite. Le thread de l’onglet applique ce délai même sans requête ; `etat` et `plan` ne le relancent pas, et une demande traitée après l’échéance trouve le curseur fermé. Les essais le règlent par `[PsSqlite.Connexion]::DelaiCurseurMs`.
- Il se ferme encore (motif `erreur`) quand l’écriture HTTP d’une exécution ou d’une lecture de suite échoue, car le client peut avoir perdu des lignes comptées dans `curseur.lignes`, et (motif `interruption`) après un `interrompre` reçu pendant un autre travail de l’onglet, `etat` ou `plan` : SQLite garde son drapeau d’interruption tant qu’une instruction reste active. Un client qui n’a pas reçu le bilan d’une lecture, ou dont la grille ne compte pas `curseur.lignes` lignes, doit fermer le curseur plutôt que lire la suite. `plan` ne ferme pas le curseur.
- Un curseur ouvert garde une transaction de lecture : en journal classique, il empêche les autres connexions de valider une écriture, et en WAL il retient le point de contrôle. Voir le [guide](REQUETE.md#lire-la-suite).
- L’historique ne note pas les lectures de suite.

### Plan d’exécution estimé

`POST /api/modules/requete/plan` reçoit `{id, onglet, sql}`. Pour une sélection, envoyez seulement le fragment : les positions retournées lui sont relatives. Le travail passe par la file et le thread de l’onglet, comme `executer` : même connexion, même transaction, mêmes tables temporaires. `interrompre` l’arrête.

Le serveur découpe le texte comme `sqlite3_prepare_v2` et son reste. Pour chaque instruction, il prépare `EXPLAIN QUERY PLAN` suivi de l’instruction, lit ses lignes et la finalise. L’instruction elle-même n’est jamais exécutée et rien n’est écrit dans l’historique. Si la préparation échoue, la fin de l’instruction est cherchée par `sqlite3_complete` et le plan continue avec la suivante. Un `PRAGMA`, même précédé de `EXPLAIN`, n’est jamais préparé. Un `EXPLAIN` ou `EXPLAIN QUERY PLAN` déjà écrit est ignoré. L’autorisateur et la lecture seule de la connexion s’appliquent.

Exemple de réponse, avec une durée illustrative

```json
{"instructions":[
  {"debut":0,"fin":18,"texte":"CREATE TABLE c(q);","sansPlan":"vide"},
  {"debut":19,"fin":35,"texte":"SELECT * FROM c;","erreur":"no such table: c","code":1,"codeEtendu":1,"position":-1},
  {"debut":36,"fin":62,"texte":"SELECT * FROM a ORDER BY y","format":"arbre","lignes":[
    {"id":3,"parent":0,"detail":"SCAN a"},
    {"id":10,"parent":0,"detail":"USE TEMP B-TREE FOR ORDER BY"}]}
],"transaction":false,"acces":0,"dureeMs":1}
```

- `debut` et `fin` (exclue) sont en unités UTF-16 dans le texte reçu. `texte` reprend l’instruction, au plus 1 000 unités, avec `tronque:true` au-delà.
- `format` vaut `arbre` quand SQLite fournit les colonnes `id` et `parent` (3.24 et suivantes) : `parent` 0 désigne la racine. Il vaut `plat` avant 3.24 : chaque ligne contient alors `selectid`, `order`, `from` et `detail`, sans lien de parenté. Les colonnes sont lues par leur nom.
- `sansPlan` vaut `pragma` pour un PRAGMA non préparé, `vide` pour une instruction dont le plan ne contient aucune ligne (`BEGIN`, `CREATE`, `INSERT … VALUES`…).
- Une erreur ajoute `erreur`, `code`, `codeEtendu` et `position` dans le texte reçu, ou -1. Elle ne concerne que son instruction et la réponse reste en statut 200.
- Au plus 1 000 instructions (`instructionsTronquees:true` au-delà) et 10 000 lignes par instruction (`lignesTronquees:true`). Un texte vide ou non textuel donne 400, une base ou un onglet absents 404, une interruption une erreur de code 9.

### Fichiers et vues

Les chemins des fichiers de requête suivent les règles locales du socle. Seuls `.sql` et `.txt` sont acceptés. La lecture détecte UTF-8, UTF-16 ou Windows-1252 selon les règles du [guide](REQUETE.md#éditeur-et-fichiers). L’écriture prépare un fichier temporaire dans le même dossier puis le déplace ou remplace la destination. Si `confirmer` vaut vrai, recueillez l’accord explicite de l’utilisateur avant de renvoyer le même contenu avec le booléen `remplacer:true`. La lecture seule de SQLite ne s’étend pas aux fichiers de texte. La limite commune de 1 Mio par POST JSON s’applique.

La route `vue` utilise la connexion de base, en écriture et hors transaction. Fournissez le SELECT complet pour créer ou remplacer une vue de `main`. Pour renommer une vue, fournissez `ancien` et le nouveau `nom`. Tout remplacement ou renommage exige une confirmation. Affichez `dependances` puis, après accord, répétez la demande avec la `version` reçue. Le serveur compare cette valeur à `main.schema_version` dans une transaction immédiate. Une modification du schéma peut nécessiter un nouvel accord. Aucun verrou n’est conservé pendant la décision. Les citations sont recherchées dans les vues et déclencheurs persistants de `main`. Les déclencheurs attachés sont recréés. Les autres citations, y compris dans le corps des déclencheurs, doivent être vérifiées manuellement. Après réussite, relisez `/api/schema`.

### Actions sur les objets

`POST /api/modules/requete/objet` cible le schéma `main`. Fournissez `id` pour la session, `type` égal à `table` ou `view`, le `nom` de l’objet et une `action`. Les champs facultatifs `argument` et `accord` sont des chaînes.

| Action | Argument | Résultat |
| --- | --- | --- |
| `script` | CREATE, SELECT, DROP ou, pour une table, INSERT, UPDATE, DELETE | `sql` généré sans exécution |
| `definition` | Aucun | `sql` de la vue avec son nom cité |
| `tester` | Texte CREATE VIEW de l’onglet | `sql` de la sélection seule et position `debut` en unités UTF-16 dans le texte envoyé |
| `modifier` | Une instruction CREATE VIEW sur la vue désignée | Confirmation puis remplacement transactionnel |
| `renommer` | Nouveau nom | Confirmation puis renommage |
| `supprimer` | Aucun | Confirmation puis suppression |

Les trois premières actions sont accessibles en lecture seule. Pour tester une vue, transmettez le fragment renvoyé par `tester` à `executer` en mode flux sur la connexion enfant. Les trois autres actions refusent la lecture seule (HTTP 403) et les transactions déjà ouvertes sur la connexion de base.

Un premier appel d’écriture retourne `{confirmer:true, accord, dependances, lignes}`. Le nombre `lignes` est renseigné pour la suppression d’une table et vaut `null` autrement. Affichez la cible, le nouveau nom éventuel, les dépendances et le nombre de lignes avant de demander l’accord explicite de l’utilisateur. En cas de refus, arrêtez-vous. Après accord, répétez la demande avec le jeton `accord`. Seule la dernière proposition de cette connexion est en attente. Le serveur compare la demande, la version du schéma, les dépendances et le comptage sous `BEGIN IMMEDIATE`. Un écart donne une nouvelle proposition à confirmer. Aucun verrou n’est conservé pendant la décision. Une réussite renvoie `{confirmer:false}` après COMMIT. Une erreur entraîne un retour arrière. Relisez le schéma après réussite.

Le remplacement d’une vue conserve ses déclencheurs attachés. Le renommage d’une table s’appuie sur ALTER TABLE. Pour une table, la liste des dépendances inclut les clés étrangères entrantes de `main` et leur action ON DELETE. Le repérage des citations dans les vues et déclencheurs est lexical et direct.

## Maintenance

Les routes du module `maintenance` reçoivent des POST JSON authentifiés et portent sur le schéma `main` de la base désignée par `id`, la session de l’explorateur. Le guide d’utilisation est [MAINTENANCE.md](MAINTENANCE.md). Chaque opération ouvre sa propre connexion au fichier de la base, sur un thread à part, hors de la file de la session : elle ne bloque ni `/api/executer` ni les fenêtres de requête. `travail` est un identifiant de 16 à 64 chiffres hexadécimaux minuscules choisi par le client ; `interrompre` l’utilise pour arrêter l’opération.

| Champ | Valeurs |
| --- | --- |
| `controle` | `quick_check`, `integrity_check` ou `foreign_key_check` |
| `maximum` | Entier de 1 à 10 000, 100 par défaut : argument de `quick_check` et d’`integrity_check`, nombre maximal de lignes de `foreign_key_check` |
| `action` | `analyze`, `optimize` ou `reindex`. Sans `nom`, toute la base. Avec `nom` et `type` (`table` ou `index`), cet objet seul, sauf pour `optimize`. Une table virtuelle est refusée dans le bilan |
| `accord` | `true` obligatoire pour `vacuum`, après confirmation de l’utilisateur |
| `autoVacuum` | `none`, `full` ou `incremental`, appliqué au fichier réécrit par ce VACUUM. Absent : inchangé |
| `chemin`, `remplacer` | Destination de VACUUM INTO, avec les règles de la sauvegarde : chemin local, extension `.sqlite`, `.sqlite3`, `.db`, `.db3` ou `.bak`, ni la base ni ses fichiers `-wal`, `-shm`, `-journal`, dossier existant. Si `confirmer` vaut vrai, recueillez l’accord de l’utilisateur avant de renvoyer la demande avec `remplacer:true` |
| `pages` | Entier de 0 à 2 147 483 647, 0 par défaut : toutes les pages libres |
| `mode` | `PASSIVE`, `FULL`, `RESTART` ou `TRUNCATE`, en majuscules |

| Statut HTTP | Motif du refus avant le début du flux |
| --- | --- |
| 400 | Entrée invalide, VACUUM sans accord, VACUUM INTO avant SQLite 3.27 ou destination interdite |
| 403 | Écriture demandée en lecture seule, au niveau de la session ou du serveur |
| 404 | Session introuvable |
| 409 | VACUUM demandé pendant une transaction ouverte dans l’explorateur ou dans une fenêtre de requête sur le même fichier |

`etat` répond en JSON : `chemin`, `version`, `lectureSeule`, `vacuumInto` et `motifVacuumInto`, `transaction` (motif de refus du VACUUM ou `null`), `octets` et `octetsWal` (tailles des fichiers, `null` si absents), `espaceLibre` sur le disque de la base, `dossierTemporaire` et `espaceTemporaire`, puis les mesures lues par une connexion en lecture seule : `taillePage`, `pages`, `pagesLibres`, `autoVacuum` (`none`, `full` ou `incremental`), `journal` (valeur de `journal_mode` en minuscules), `stat1` et `stat4` (lignes de `sqlite_stat1` et `sqlite_stat4`, `null` si la table n’existe pas), `tables` et `index`. Une base illisible garde les tailles et ajoute `erreur` et `code`.

La route `interrompre` et la demande de confirmation pour un remplacement renvoient aussi du JSON simple. Les six opérations renvoient en HTTP 200 un flux segmenté de type `application/x-ndjson`, avec un objet JSON UTF-8 par ligne.
- `{"etape":"<opération>","ecouleMs":…}` dès l’ouverture de la connexion dédiée, au plus une seconde après la demande, puis chaque seconde ;
- un bilan final, qui porte `messages` (toujours vide), `operation` et `dureeMs`. En cas de succès, `fin:true` et les champs de l’opération, avec `arretTardif:true` si un arrêt est arrivé après la validation par SQLite (l’opération est alors allée à son terme). Sinon, `erreur`, `interrompue` et, pour une erreur SQLite, `code` et `codeEtendu`. Une interruption porte `interrompue:true` et, en général, le code 9. SQLITE_BUSY (code 5) signale un verrou tenu plus de 5 secondes par une autre connexion.

Vérifiez `fin` avant de conclure au succès. Un flux sans bilan est incomplet. Par exemple, la présence à destination d’un fichier `-journal`, `-wal` ou `-shm` empêche la livraison de la copie et produit un bilan d’erreur en HTTP 200, même avec `remplacer:true`. Le champ `operation` vaut le contrôle (`quick_check`…), l’action (`analyze`, `optimize`, `reindex`), `vacuum`, `vacuum-into`, `vacuum-incremental` ou `checkpoint`.

| Opération | Champs du bilan de succès |
| --- | --- |
| Contrôles | `controle`, `maximum`, `nombre`, `tronque` (limite atteinte) et `problemes`. Un problème d’`integrity_check` ou de `quick_check` porte `message` et `nature` (`structure`, `index`, `nul`, `type`, `check`, `pages`, `illisible` ou `autre`), avec selon le cas `objet`, `type` (`table` ou `index`), `table` et `colonne`. Une ligne orpheline de `foreign_key_check` porte `nature:"cle"`, `table`, `rowid` (`null` pour une table WITHOUT ROWID), `parent`, `fkid`, `colonnes`, `references` (un élément `null` désigne la clé primaire de la table parente) et `valeurs` de la ligne fautive ; une clé étrangère incohérente donne `nature:"schema"` et `message` |
| `analyze`, `optimize`, `reindex` | `action`, `stat1`, `stat4`, `statCreees` (vrai si `sqlite_stat1` vient d’être créée) ; pour un objet, `objet`, `type` et `table` ; pour `reindex`, `index` (nombre d’index reconstruits) ; pour `optimize`, `analyses` (instructions ANALYZE exécutées par SQLite) et `indexExamines` ; pour ANALYZE d’un objet, `lignesStat1` et `lignesStat4` |
| `vacuum` | `avant`, `apres` et `journal` |
| `vacuum-into` | `chemin`, `source` (mesures de la base) et `copie` (`chemin`, `octets`, `taillePage`, `pages`, `pagesLibres`, `journal`) |
| `vacuum-incremental` | `pagesDemandees`, `avant`, `apres` et `journal` ; une base dont `auto_vacuum` ne vaut pas INCREMENTAL donne un bilan d’erreur |
| `checkpoint` | `mode`, `bloque` (0 ou 1), `trames` (trames du journal), `recopiees` (trames recopiées dans la base), `octetsWalAvant`, `octetsWalApres`, `octets`, `taillePage` ; une base hors WAL donne un bilan d’erreur |

Les mesures `avant`, `apres` et `source` contiennent `taillePage`, `pages`, `pagesLibres`, `autoVacuum`, `octets` et `octetsWal`.

Exemple de flux d’un VACUUM, avec des durées illustratives

```json
{"etape":"vacuum","ecouleMs":0}
{"etape":"vacuum","ecouleMs":1001}
{"fin":true,"messages":[],"operation":"vacuum","dureeMs":1450,"journal":"delete","avant":{"taillePage":4096,"pages":806,"pagesLibres":775,"autoVacuum":"none","octets":3301376,"octetsWal":null},"apres":{"taillePage":4096,"pages":31,"pagesLibres":0,"autoVacuum":"none","octets":126976,"octetsWal":null}}
```

`interrompre` demande l’arrêt de l’opération désignée, quelle que soit la base. L’attente d’un verrou et la recopie finale du VACUUM ne s’interrompent pas : l’arrêt prend effet ensuite, ou arrive trop tard (`arretTardif`). Une réponse que le client ne lit plus, par exemple après la fermeture de la page, arrête aussi l’opération au paquet suivant, comme l’arrêt du serveur. En revanche, `/api/fermer` n’arrête pas une opération de maintenance en cours sur la base : demandez d’abord `interrompre`. Deux opérations ne peuvent pas porter le même `travail` en même temps ; la seconde reçoit un bilan d’erreur.

## Reconstruction de table

Les trois POST sous `/api/modules/reconstruction/` suivent les conventions de session et d’erreur communes. Le [guide de reconstruction](RECONSTRUCTION.md) explique la transaction, les contrôles de compatibilité et la rétention des copies.

Exemple de demande de plan pour une table existante

```json
{
  "id": "00000000000000000000000000000001",
  "schema": "main",
  "table": "clients",
  "nouveauNom": null,
  "corps": "(id INTEGER PRIMARY KEY, nom TEXT NOT NULL, actif INT DEFAULT 1)",
  "colonnes": [
    {"cible":"id","source":"id"},
    {"cible":"nom","source":"nom_complet"},
    {"cible":"actif","source":null}
  ],
  "travail": "0123456789abcdef"
}
```

- `schema` vaut `main` par défaut, ou `temp`. `nouveauNom` est le nom final souhaité ou `null`. `corps` commence par la liste entre parenthèses et peut inclure les options de table. Chaque colonne non générée doit apparaître une fois dans `colonnes`. Indiquez un nom source existant ou `null` pour la valeur par défaut, sinon NULL.
- `plan` retourne `{etapes[{numero,sql,explication}], recrees:{index[],declencheurs[],vues[]}, avertissements[], copie:{possible,dossier,methode,motif}}`. Les objets et avertissements sont des chaînes. La répétition en mémoire est disponible en lecture seule. La disponibilité du stockage est estimée à cet instant.
- `executer` exige le booléen `confirme:true`. Envoyer `sansCopie:true` uniquement après accord explicite pour renoncer à la copie. Le serveur réévalue la demande. Les durées sont en millisecondes. `duree` et `dureeMs` incluent `dureeCopie`. `copie` est le chemin absolu du fichier créé ou `null`. Après une réussite, relire le schéma.
- `travail` est facultatif pour le plan et l’exécution. Choisir 16 à 64 chiffres hexadécimaux minuscules uniques pour pouvoir appeler `interrompre` depuis une autre requête. Attendre la réponse finale avant de relancer. La réponse `interrompu:false` indique que le travail est absent ou déjà en phase de validation.
- Les refus HTTP de la route suivent les [erreurs communes](#erreurs), dont 403 en écriture sur une base en lecture seule et 404 pour une session inconnue. Une erreur du moteur renvoie HTTP 400, `ok:false`, `erreur`, `code`, `position`, `etape` (0 avant la procédure), les durées, `copie` et `verificationCles`. Ce dernier tableau contient les anomalies `{table,rowid,parent,id}` de la vérification des clés étrangères. Le code 9 indique une interruption. La copie déjà terminée reste disponible après annulation.

## Index

Les routes du module `index` reçoivent des POST JSON authentifiés et travaillent sur le schéma `main` de la session `id`, par son thread propriétaire. Le [guide du module](INDEX.md) décrit l’interface et les règles du rapport.

Une définition d’index est un objet `{table, nom, unique?, where?, termes[]}`. Chaque terme vaut `{colonne}` ou `{expression}`, avec `desc?` (booléen) et `collation?` (nom pris dans `collations`). `where` est la condition d’un index partiel, le mot WHERE initial étant toléré. Au plus 64 termes. Le serveur construit toujours lui-même le SQL : `CREATE [UNIQUE] INDEX "main"."nom" ON "table" (terme ASC|DESC, …)` puis, le cas échéant, `WHERE condition` sur une seconde ligne. Les noms de table, d’index et de colonnes sont cités en doublant les guillemets internes ; une collation qui n’est pas un identifiant simple l’est aussi.

| Route sous `/api/modules/index/` | Entrée | Réponse |
| --- | --- | --- |
| `charger` | `{id, table, index?}` | `{table, colonnes[{nom, type, primaire}], collations[], noms[], index?}`. `noms` liste tous les noms de `sqlite_master` pour le contrôle du nom. Avec `index`, `index` vaut `{nom, table, unique, where, sql, termes[{colonne, expression, desc, collation}]}` relu depuis `sqlite_master`. 400 pour un index automatique, une vue, une table virtuelle ou interne, ou une définition que le concepteur ne sait pas relire |
| `valider` | `{id, definition, ancien?}` | `{valide, sql, erreur?, position?, code?}`. Préparation par `sqlite3_prepare_v2` sans exécution. `position` est en unités UTF-16 dans `sql`, ou -1. Avec `ancien` égal au nouveau nom, la préparation se fait sous un nom d’essai pour ne pas buter sur l’index existant |
| `appliquer` | `{id, definition, travail, ancien?, ancienSql?}` ; `travail` : 16 à 64 chiffres hexadécimaux minuscules | `{sql, script, nom, table, modification, stocke, dureeMs}` après COMMIT. `ancienSql` est obligatoire avec `ancien` |
| `interrompre` | `{travail}` | `{interrompu}` : `false` si aucune application de ce nom n’est en cours ou en attente |
| `supprimer` | `{id, nom, sql}` | `{supprime:true, sql}` après `DROP INDEX` |
| `redondances` | `{id}` | `{analyse, tables, index, dureeMs, constats[]}` sans aucune écriture |

`appliquer` refuse la lecture seule (403) et une transaction déjà ouverte sur la connexion de base (400). Il ouvre `BEGIN IMMEDIATE`. Pour une modification (`ancien`), il vérifie que l’index existe, n’est pas automatique, appartient à la même table et que son SQL stocké est encore exactement `ancienSql`, puis exécute `DROP INDEX` et `CREATE INDEX` dans la même transaction. Toute erreur, dont les doublons d’un UNIQUE (code 19), entraîne un retour arrière complet : l’ancien index reste en place. Le message est traduit en français, complété pour un UNIQUE du nombre de groupes en double et d’un exemple, et suivi du texte d’origine de SQLite. Une interruption donne le code 9 et le message « Application interrompue : la base n’a pas été modifiée. ». L’identifiant `travail` est inscrit avant la mise en file : une interruption demandée pendant l’attente est prise en compte au démarrage. La confirmation est demandée par l’interface avant l’appel.

`supprimer` refuse la lecture seule (403), une transaction ouverte, un index automatique et un index dont le SQL stocké n’est plus exactement `sql` (« a changé depuis le rapport »). C’est la seule route du rapport qui écrit ; l’interface ne l’appelle qu’après confirmation explicite.

Chaque élément de `constats` contient `type` (`doublon`, `prefixe`, `cle` ou `statistiques`), `table`, `index`, `autre` (index conservé, ou `null`), `unique`, `partiel`, `automatique`, `colonnes` et `colonnesAutre` (libellés entre parenthèses), `where`, `sql` (SQL stocké, `null` pour un index automatique), `explication`, `suppression` (`DROP INDEX "main"."…";`, `null` pour un index automatique) et `conseil` (`ANALYZE "main"."…";` pour un index sans statistiques). `analyse` indique si `sqlite_stat1` existe.

## Concepteur de table

Ces trois POST JSON passent par le thread de la session de base `id`. Leur préfixe est `/api/modules/concepteur-table/`. `schema` vaut `main` par défaut. `table` est le nom exact de la table d’origine, absent ou nul pour une création. Le guide [Concepteur de table](CONCEPTEUR-TABLE.md) décrit les limites de lecture et les choix entre ALTER et reconstruction.

| Route | Corps en plus de `id`, `schema?`, `table?` | Réponse HTTP 200 |
| --- | --- | --- |
| `charger` | Aucun champ supplémentaire | `{schema, version, foreignKeys, schemas[], collations[], tables[], definition?, ancienSql?, refus?, script?}` |
| `valider` | `{sql, ancienSql?, sources?}` | `{schema, version, foreignKeys, definition, sql, instructions[], supprimees?, motif?, reconstruction?}` |
| `appliquer` | Corps de validation et `confirme:true` | Même résultat avec `ok:true` et, pour une création, `verificationCles:[]` après COMMIT |

La version est le numéro entier effectif de SQLite, simulation comprise. `foreignKeys` indique si la connexion applique les clés étrangères. Pour une table non représentable, `charger` renvoie `refus` et `script` à la place du modèle modifiable. Les tables internes, virtuelles, auxiliaires ou absentes sont refusées.

`definition` contient `nom`, `strict`, `sansRowid`, `colonnes[{nom,type,source,clauses[]}]` et `contraintes[]`. Les clauses de colonne et les contraintes de table gardent leur ordre. Elles portent `genre`, `nom`, `valeur`, `auto`, `colonnes[]`, `parente`, `vers[]`, `suppression`, `maj` et `differee`. Un nom de contrainte absent vaut la chaîne vide. Une liste `vers` vide désigne la clé primaire implicite. `VIRTUAL` et `STORED` ont pour valeur l’expression de calcul.

La grille et l’éditeur envoient le même champ `sql`, un seul CREATE TABLE décrivant la cible complète. Voici une validation de création.

```json
{"id":"SESSION","schema":"main","sql":"CREATE TABLE clients (id INTEGER PRIMARY KEY, nom TEXT NOT NULL)"}
```

En modification, restituer exactement le texte `ancienSql` reçu à l’ouverture. Fournir dans `sources` un nom d’origine ou `null` par colonne cible, dans l’ordre du CREATE, colonnes générées comprises. Sans ce tableau, seules les colonnes de même nom sont associées, avec la comparaison ASCII de SQLite. Un nom nouveau sans source désigne un ajout. Vérifier `supprimees` avant confirmation. Exemple de renommage de colonne et d’ajout.

```json
{"id":"SESSION","schema":"main","table":"clients","ancienSql":"CREATE TABLE clients(id INTEGER, nom TEXT)","sql":"CREATE TABLE clients(id INTEGER, libelle TEXT, actif INT DEFAULT 1)","sources":["id","nom",null]}
```

La validation prépare le CREATE sans l’exécuter. `instructions` contient le CREATE qualifié ou les ALTER proposés, dans l’ordre. Une liste vide sans `motif` indique une absence de changement. Avec `motif`, `reconstruction` contient `{schema,table,nouveauNom,corps,colonnes:[{cible,source}]}` pour le module de reconstruction. Les colonnes générées sont alors exclues. L’interface ajoute `id` pour le POST `/api/reconstruction/plan`, puis `confirme:true` pour `/api/reconstruction/executer`. Elle ajoute `sansCopie:true` uniquement après accord distinct si la copie est impossible. Ces deux routes relèvent du module de reconstruction.

`appliquer` relit l’original, prépare et recalcule les opérations sous `BEGIN IMMEDIATE`. Les instructions proposées par le client ne sont jamais acceptées comme un lot d’ALTER. Une erreur provoque un retour arrière complet. Une session absente donne 404. L’écriture en lecture seule donne 403. Une transaction ouverte, une définition ou une source invalide, une erreur SQLite, un original modifié, l’absence de confirmation ou une reconstruction envoyée à `appliquer` donnent 400 avec le format commun des erreurs.
