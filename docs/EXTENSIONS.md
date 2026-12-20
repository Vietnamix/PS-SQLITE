# Développer un module PS-SQLITE

L’identifiant du module est en minuscules ASCII, débute par une lettre et ne contient ensuite que des lettres, des chiffres ou des traits d’union. Les fichiers PowerShell de routes et de commande et les fichiers JavaScript d’un même module portent cet identifiant. Le module `a-propos` illustre les quatre points d’entrée et leur test.

| Point d’entrée | Fichier du module témoin |
| --- | --- |
| Moteur SQLite | `src/interop/modules/APropos.cs` |
| Routes | `src/serveur/modules/a-propos.ps1` |
| Ligne de commande | `src/serveur/cli/a-propos.ps1` |
| Interface et textes | `src/front/modules/a-propos.js`, `src/front/modules/a-propos.css`, `src/front/textes/a-propos.js` |
| Tests | `tests/modules/APropos.Tests.ps1` |

## Assembler et essayer

L’assembleur lit les fichiers communs et les modules depuis les sources. Sans argument, il régénère `dist/PS-SQLITE.ps1` avec un BOM UTF-8. Utilisez une sortie de travail distincte pendant le développement en parallèle.

```powershell
.\build\Assembler.ps1 -Sortie .\.travail\j1\PS-SQLITE.ps1
.\tests\Lancer-Tests.ps1 -DeuxHotes -Port 8783 -Travail .\.travail\j1 -Script .\.travail\j1\PS-SQLITE.ps1
```

Le chargement en développement produit un bloc exécutable à partir des sources, sans fichier de distribution intermédiaire.

```powershell
$dev = & .\build\Assembler.ps1 -Developpement
& $dev -APropos -FormatAPropos Json
& $dev -Base .\essais\ventes-essai.sqlite -Port 8783 -DossierTemporaire .\.travail\j1
```

## Version, en-tête et aide Get-Help

`src/interop/Produit.cs` est la source unique du nom, de la version, de la date, de l’auteur et des composants embarqués. L’assembleur en tire l’en-tête du script, la page « À propos », la bannière de console, le badge de version et la sortie de `-APropos`. Changez la version et la date à cet endroit seulement.

Les textes de l’en-tête (nouveautés, historique) et de l’aide `Get-Help` (synopsis, description, paramètres, exemples) sont dans `src/aide/Aide.psd1`, enregistré en UTF-8 avec BOM. Un module de ligne de commande peut aussi décrire ses paramètres par un bloc d’aide `.PARAMETER` placé avant son `param(...)`. Un paramètre sans description dans l’un ou l’autre est signalé par un avertissement à l’assemblage, et `tests/Entete.Tests.ps1` échoue.

Après une modification C#, ouvrez un hôte PowerShell neuf. Le C# est compilé une fois par processus au premier chargement. Les suites Pester sont découvertes récursivement sous `tests/`, y compris `tests/modules/*.Tests.ps1`. Une suite peut charger `tests/Contexte.ps1` pour appeler le gestionnaire HTTP en mémoire et travailler sur le fichier assemblé choisi par `-Script`. `-ExigerHTTP` impose le passage des vérifications d’écoute.

## Moteur C#

Les fichiers `src/interop/*.cs` et `src/interop/modules/*.cs` forment une seule compilation. Placez les directives `using` à l’intérieur de `namespace PsSqlite` et utilisez la syntaxe C# 5 pour le compilateur de Windows PowerShell 5.1. Une classe autonome peut exposer des opérations publiques. Une extension de `Session` ou de `Connexion` peut accéder aux primitives internes au moyen de `public sealed partial class`.

- Une opération publique ajoutée à `Session` peut appeler `Planifier(c => ...)`, qui retourne un `Task<string>`. Pour une réponse synchrone, attendez ce résultat côté appelant avec `.GetAwaiter().GetResult()`. Exécutez toute la transaction et l’utilisation des instructions préparées dans une seule opération. Gardez les flux et les pointeurs natifs sur le thread propriétaire pendant leur utilisation par SQLite.
- `c.Preparer(sql)` accepte une instruction et un éventuel point-virgule suivi de blancs. Placez le résultat dans un bloc C# `using`. `Lier(indice, valeur)` utilise l’indice SQLite à partir de 1 et les mêmes types que le socle, dont `byte[]` et `null`.
- `Avancer()` retourne `true` sur une ligne et `false` quand SQLite signale la fin. `LireColonne(indice)` lit la ligne courante, avec un indice à partir de 0. Une contrainte ou une interruption lève `ErreurSql`.
- `Reinitialiser()` appelle `sqlite3_reset` et `sqlite3_clear_bindings`. Il remet le curseur au début et efface les paramètres, y compris si SQLite renvoie à nouveau l’erreur du dernier `Avancer()`. Si votre politique de traitement prévoit de poursuivre après cette erreur, gérez-la aussi au moment de la réinitialisation.
- `VerifierAnnulation()` lève une erreur SQLite de code 9. Appelez-la aussi entre deux lectures CSV ou traitements longs. Dans le traitement d’erreur d’une opération, `AnnulerTransaction()` effectue le retour arrière même après une interruption et préserve le signal d’annulation. Si SQLite a déjà annulé la transaction, cet appel se termine immédiatement.
- Une classe partielle de `Connexion` peut utiliser `Parcourir` et `Colonne` pour traiter une ligne à la fois, par exemple pour un export. `Parcourir` prend un plafond, un rappel de début pour chaque instruction préparée et un rappel pour chaque ligne. Le rappel de début reçoit le pointeur d’instruction et le nombre de colonnes. La connexion finalise chaque instruction après le parcours de ses lignes ou en cas d’erreur. Seule la fenêtre SQL passe le rappel facultatif `garder`, appelé au plafond, qui peut prendre l’instruction en charge comme curseur de suite ([F-101](REQUETE.md#lire-la-suite)). Tout appel de `Parcourir`, donc aussi `Lire`, commence par fermer ce curseur.

## Routes HTTP

Déclarez chaque traitement dans `src/serveur/modules/<module>.ps1`. Le serveur lit ces déclarations à la construction de son état. Les clés méthode et chemin doivent être uniques. Les chemins commencent par `/api/modules/<module>` et utilisent des segments minuscules, avec chiffres et traits d’union admis.

```powershell
Register-PsSqliteRoute GET '/api/modules/a-propos' {
    Send-PsSqlite 200 ([PsSqlite.APropos]::Info())
}
```

Le traitement s’exécute dans le runspace de la requête, après les contrôles d’accès et la lecture éventuelle du JSON. Il dispose de `$r` (requête), `$rep` (réponse), `$corps` (objet JSON pour POST), `$Etat.Sessions`, `$Etat.LectureSeule` et `$Etat.Arret.IsCancellationRequested`. Pour retrouver une session, appelez `$Etat.Sessions.TryGetValue([string]$id,[ref]$s)` après avoir initialisé `$s=$null`. Utilisez `Send-PsSqlite` pour une réponse en texte UTF-8 et `Write-PsSqliteErreur` pour une erreur JSON. Pour un téléchargement en flux, renseignez les en-têtes et écrivez dans `$rep.OutputStream`. Le routeur clôt la réponse. Déclarez les fonctions auxiliaires du traitement dans son bloc ou dans le module C#. Le bloc n’emporte pas les variables locales du fichier d’enregistrement dans le runspace.

Le POST commun `/api/televerser?id=<session>` accepte un corps `application/octet-stream`. Passez l’identifiant retourné à une opération de module, puis ouvrez le flux avec `Session.OuvrirTeleversement(id)`. Fermez le flux dès la fin du traitement, par exemple avec `using` dans une opération planifiée. Le dossier et ses fichiers sont propres à la session. Le serveur les efface à sa fermeture. La [documentation de l’API](API.md) décrit les limites et les statuts.

## Cycle de vie

Les POST JSON `/api/presence` et `/api/arret` sont réservés au socle et passent par les contrôles d’accès communs. Les modules de la page n’ont pas à envoyer de présence. Le démarrage et le paramètre `-ArretInactivite` sont décrits dans [l’API](API.md#arrêter-le-serveur).

Le serveur refuse l’arrêt demandé pendant le traitement d’une route du module. Pour un travail asynchrone qui se poursuit après la réponse, utilisez `Session.Planifier`, comme l’import CSV. Le compteur couvre aussi l’attente dans la file. Le thread propriétaire relève l’état transactionnel à la fin de chaque travail, même après une exception. La vérification inclut les connexions enfants du module de requête. Une fois l’arrêt accepté, les nouvelles demandes de travail sont refusées.

## Interface

`src/front/textes/<module>.js` appelle `PSModules.definirTextes(id, libelles)`. L’assembleur charge ces textes et l’éventuel `src/front/modules/<module>.css` avant `src/front/modules/<module>.js`. Celui-ci appelle `PSModules.enregistrer(id, definition)`. Chaque définition accepte les clés suivantes.

| Clé | Contrat |
| --- | --- |
| `barreOutils` | Tableau d’actions, affiché dans la barre commune |
| `menuContextuel` | Tableau d’actions sur les nœuds de l’explorateur, accessible au clic droit ou avec Maj+F10 |
| `onglets` | Objet indexé par type local d’onglet. Chaque entrée fournit `titre`, éventuellement `icone`, puis `rendre({contexte, donnees})`, un composant Preact |
| `demarrer` | Fonction `demarrer(contexte)`, éventuellement asynchrone, appelée une fois après le chargement initial de la page (capacités, sessions, schéma de la base active). Le contexte est celui de la base active à ce moment, ou sans base. Le socle ne l’attend pas : une erreur levée s’affiche dans l’alerte commune sans interrompre le chargement ni les autres modules |
| `services` | Objet de fonctions offertes aux autres modules |

Un module lit les `services` d’un autre au moment de l’appel, sans dépendre de l’ordre de chargement des modules, et fonctionne sans eux s’ils sont absents.

```js
const brouillons=()=>PSModules.modules().find(([id])=>id==="brouillons")?.[1].services;
brouillons()?.changer(suivi);
```

La fenêtre SQL offre `ouvrirTexte(contexte, texte, {brouillon})`, qui ouvre le texte dans une nouvelle fenêtre SQL de la base du contexte. Avec `brouillon:{fichier,titre}`, l’onglet compte comme modifié, reprend le chemin du fichier `.sql` éventuel et prend son nom pour titre, sinon `titre` ; la promesse dit alors si son brouillon a été écrit. Le module `brouillons` offre `changer(suivi, immediat)` et `oublier(cle)`. Un `suivi` décrit un onglet : `{cle, api, texte(), modifie(), base(), lectureSeule(), titre(), fichier()}`. `changer` écrit le brouillon deux secondes après le dernier appel, ou tout de suite avec `immediat` en renvoyant une promesse booléenne ; `oublier` supprime le brouillon de l’onglet. Voir le [guide des brouillons](REQUETE.md#brouillons).

Une action fournit `libelle`, éventuellement `icone`, et `executer(contexte)`, qui peut être asynchrone. Les prédicats facultatifs `visible(contexte)` et `desactive(contexte)` contrôlent sa présence et sa disponibilité. Le contexte expose `session`, `objet` et `colonne` selon la cible, le `schema` chargé pour la session active, `capacites`, `textes`, `h`, `html` et `Grille`. Les nœuds de table et de vue peuvent être glissés. Leur `dataTransfer` contient du JSON sous le type `application/x-ps-sqlite-objet`, avec `id` de la session, `nom` et `type`.

- `contexte.api("modules/<module>/…")` fait un GET. Un second argument objet envoie un POST JSON. `contexte.televerser(fichier)` envoie un `File` ou `Blob` pour la session du contexte. Un second argument peut donner explicitement l’identifiant de session.
- `await contexte.choisirFichier({type, titre, chemin})` ouvre le navigateur de dossiers dans une boîte de dialogue. Les options sont facultatives. `type` vaut `bases` par défaut et peut aussi valoir `csv` ou `sql` selon les filtres de l’[API](API.md). `titre` personnalise le titre et `chemin` désigne le fichier ou le dossier de départ, éventuellement relatif au dossier de lancement du serveur. Le navigateur se replie sur le dernier dossier visité pour ce type depuis le chargement de la page, puis sur le dossier par défaut du serveur. La promesse renvoie le chemin absolu choisi avec Entrée, un double clic ou le bouton « Ouvrir », ou `null` avec « Annuler » ou Échap.
- `await contexte.actualiserSchema()` recharge le catalogue de la session du contexte et rend l’explorateur en conservant l’onglet actif et la sélection si son nom et son type existent encore. La promesse renvoie le schéma publié, ou `undefined` si la session est absente, inactive ou a changé pendant la requête. Une réponse arrivée en retard laisse en place le schéma d’une lecture plus récente. Une erreur de lecture est transmise au module si la session est toujours active et qu’aucune lecture plus récente n’a abouti.
- `await contexte.selectionnerObjet({schema, type, nom, table})` révèle un objet de la session du contexte, qu’elle active au besoin. Passez `schema:"main"` et un `type` parmi `table` (y compris les tables virtuelles), `view`, `index` et `trigger`. Pour un index ou un déclencheur, `table` peut préciser sa table ou sa vue. La méthode déplie la catégorie, efface le filtre s’il masque le nœud, sélectionne l’objet sans exécuter d’action et place le focus sur le nœud avec un défilement limité à sa mise en vue. La promesse renvoie `true` si le nœud a reçu le focus, ou `false` si le schéma est différent de `main`, si l’objet est absent ou si la session est indisponible.
- `contexte.ouvrirDocument(type, {id, titre, donnees, associerSession})` rend l’onglet actif et retourne son identifiant numérique. Fournissez des valeurs `id` différentes pour ouvrir plusieurs documents du même type dans la même session. Par défaut, le type sert d’identifiant local. L’option `associerSession:false` crée un document global.
- `await contexte.ouvrirBase(chemin, lectureSeule, module)` reprend la session déjà ouverte sur ce chemin, sans tenir compte de la casse, ou ouvre la base par `/api/ouvrir`, en lecture seule si `lectureSeule` est vrai ou si le serveur l’impose. Une base ouverte ainsi rejoint l’explorateur et les fichiers récents. La base devient active et la promesse renvoie le contexte du module `module`, par défaut celui de l’appelant, pour cette session. Une erreur d’ouverture ou de lecture du schéma rejette la promesse. Pendant une autre ouverture, un chargement ou une fermeture, l’appel échoue aussitôt.
- Les documents restent montés lorsqu’on change d’onglet. `contexte.fermerDocument(id)` ferme l’onglet indiqué. Depuis un composant d’onglet, un appel sans argument ferme cet onglet. La fermeture d’une base retire ses documents associés.

Le mode `enregistrer` propose un champ de nom dans le dossier courant. Par exemple, `await contexte.choisirFichier({type:"sql",mode:"enregistrer",nom:"Analyse.sql"})` renvoie un chemin ou `null`. La route d’écriture du module reste responsable du contrôle du chemin et de la confirmation du remplacement.

### Ordre et sous-menus de l’explorateur

Le socle trie les actions visibles de `menuContextuel` par `groupe` numérique croissant (100 par défaut), puis par `ordre` numérique croissant (0 par défaut), puis par libellé en français. Un trait sépare deux groupes visibles. Réservez 10 aux lectures, 20 à l’édition, 30 aux scripts, 40 aux outils, 50 au renommage et à la suppression, 60 à l’actualisation, 70 à la sauvegarde, 90 aux propriétés (toujours en dernier). Une action sans groupe, comme « À propos de PS-SQLITE », reste en fin de menu.

Fournissez `sousMenu` à la place de `executer` pour ouvrir un second niveau. Ses entrées suivent les mêmes règles de visibilité, de disponibilité et de tri avec le contexte du parent. Une action indisponible peut donner une infobulle par `raison(contexte)`. À défaut, le socle signale la lecture seule de la session ou une indisponibilité générale. Ne mettez aucune écriture dans les prédicats.

```js
menuContextuel:[{
  groupe:30, ordre:10, libelle:t.scripts, icone:"script",
  visible:c=>!!c.objet && !c.colonne,
  sousMenu:[
    {ordre:10, libelle:"CREATE", executer:c=>generer(c,"CREATE")},
    {ordre:20, libelle:"INSERT", visible:c=>c.objet.type==="table", executer:c=>generer(c,"INSERT")}
  ]
}]
```

Le clic droit et Maj+F10 placent le focus sur la première commande disponible. Haut et Bas parcourent les commandes disponibles en boucle. Début et Fin vont aux extrémités. Droite, Entrée ou Espace ouvrent le sous-menu, Gauche revient au parent. Entrée ou Espace active la commande choisie. Échap ferme un niveau et restaure le focus. Tab ferme le menu.

Par défaut, un document ouvert par une action du menu reste associé à l’objet ciblé. L’option `objet` de `ouvrirDocument` permet d’indiquer un autre objet ou `null`. Après une suppression ou un renommage réussi, appelez `contexte.signalerObjet(objet, nouveauNom)` avec `null` pour la suppression, puis `await contexte.actualiserSchema()`. Les onglets associés à cet objet dans cette session affichent un avertissement et gardent leur contenu.

## Éditeur SQL partagé

La page charge `editeur-sql.js` et `editeur-sql.css` avant les modules. Gardez une instance par document. Sa zone parente doit lui donner une hauteur, par exemple dans une colonne flex avec `min-height:0`. La sélection, le presse-papiers et l’annulation restent ceux de la zone de texte native. La couche colorée et la gouttière suivent son défilement. Les fonctions de la DLL sont ajoutées à la liste courante à partir de `function_list`.

```js
// À l’ouverture du document
donnees.editeur = creerEditeur("SELECT 1", () => {
  donnees.modifie = true;
  contexte.actualiserDocument();
}, {
  libelle:"SQL du document", aide:"Saisissez une requête",
  selection:({debut,fin}) => { donnees.selection = fin > debut; }
});

// Dans le composant de l’onglet
function rendre({donnees}) {
  return donnees.editeur.rendre(donnees.lectureSeule);
}
```

- `texte()` lit le texte. `definir(texte)` le remplace sans appeler le rappel de saisie. Les fins de ligne sont normalisées en LF.
- `selection()` fournit les bornes `debut` incluse et `fin` exclue. `position()` donne le côté actif de la sélection. Après montage, `aller(position, fin)` fait défiler la zone et sélectionne jusqu’à `fin`. Omettez `fin` pour placer le curseur. Les indices sont en unités UTF-16 à partir de zéro.
- `rendre(true)` conserve la sélection et la copie en lecture seule, comme pour le SQL généré du concepteur et le script de création CSV. Passez un second argument à `rendre` pour définir le libellé accessible à chaque rendu, par exemple lors du passage en mode texte.
- `EditeurSQL.extrait(texte, premiereLigne)` produit du texte coloré et numéroté à partir de 1 par défaut. Les jetons sont des nœuds texte. Ce rendu convient aux messages de la fenêtre SQL, aux exemples du sélecteur de jointures et aux instructions du journal d’édition.
- Pour afficher les résultats progressifs, `contexte.api(route,corps,false,recevoir)` appelle `recevoir(paquet)` pour chaque lot NDJSON et renvoie le bilan final. Conservez le même objet `jeu` et son tableau `lignes`, puis passez `nombre:jeu.lignes.length` à `Grille` en plus de `jeu` pour actualiser la hauteur sans perdre le défilement.
- Une `Grille` sans option `edition` offre le [tri et le filtre](REQUETE.md#tri-et-filtre) sur les lignes reçues. Passez `enCours:true` tant que des lignes arrivent : le tri et le filtre restent désactivés jusqu’au rendu suivant avec `enCours:false`. Les options `bilan`, `indice` et `reecrire(texte)` servent seulement à proposer la réécriture d’un jeu plafonné ou incomplet. `bilan` est le bilan d’exécution, avec `envoi:{sql,decalage}`, le SQL envoyé et le décalage de ses positions. `indice` est le rang du jeu. `reecrire(texte)` ouvre le texte réécrit. Sans elles, le bandeau dit que la réécriture n’est pas proposée. Un nouvel objet `jeu` remet le tri et le filtre à zéro.

## Ligne de commande

Dans `src/serveur/cli/<module>.ps1`, commencez par un bloc `param`. Le premier paramètre sélectionne le mode. Il doit être unique, de type `[switch]` ou `[string]`, sans valeur par défaut. Les paramètres suivants sont les options de ce mode. Le bloc de paramètres du fichier unique contient l’union des noms déclarés. Après sélection du mode, le bloc du module applique ses types, défauts et validations aux options explicites. Une seule commande de module est acceptée à la fois.

Deux modes peuvent déclarer une option de même nom, par exemple `-Separateur`, avec des défauts distincts. Les deux déclarations doivent s’accorder sur la nature commutateur ou valeur. Choisissez des options nommées simples. Les attributs gérant des alias ou des jeux de paramètres dans l’appel externe ne font pas partie de ce contrat. Les paramètres communs comme `$Base` et `$LectureSeule` sont visibles en lecture dans le corps du module. Pour signaler un échec depuis un script invoqué avec `-File`, levez une erreur avec `throw`.

```powershell
param([string]$Requete,[string]$Separateur=';')
# $Requete contient le chemin fourni avec -Requete. $Base vient du socle.
```

## Capturer un module

```powershell
.\outils\Capturer.ps1 -Nom a-propos -Port 8783 -PortEdge 8784 -Travail .\.travail\j1 `
    -Action 'Array.from(document.querySelectorAll(".barre-outils button")).find(b=>b.textContent==="À propos").click()' `
    -Attendre 'document.querySelector(".corps-a-propos")'
```

`-Page` sélectionne un chemin sur le serveur local après authentification. `-Action` et `-FichierAction` acceptent du JavaScript exécuté dans la page. `-Attendre` reçoit une condition JavaScript facultative. `-Nom` choisit le nom du PNG et `-Sortie` son dossier, par défaut `captures` sous `-Travail`. `-Script` permet d’utiliser un assemblage privé. Les ports de test et de contrôle doivent être distincts et compris entre 8780 et 8789.

## Commandes et fermeture des documents

Les modules peuvent fournir des actions de barre avec `raccourci(evenement)`. La première action disponible dont le prédicat renvoie vrai reçoit la commande. L’action de menu marquée `premieresLignes:true` reçoit également le clic sur une table ou une vue de l’explorateur ou du catalogue.

`contexte.disponible()` vérifie la présence de la base et l’absence de chargement ou de fermeture. `await contexte.activerSession()` sélectionne la base ciblée. Vérifier `contexte.estActive()` après une ouverture asynchrone. `contexte.actualiserDocument()` relance le rendu commun, notamment celui des onglets et de la barre d’état.

La barre commune gère les titres personnalisés et la réorganisation de tous les documents. `contexte.titreDocument(id,titre)` met à jour le titre automatique tant que l’utilisateur ne l’a pas personnalisé. Les réglages de taille, de largeur et de position de la croix sont enregistrés sous `psql.onglets`.

Chaque définition d’onglet peut ajouter les fonctions suivantes. Voir `src/front/modules/requete.js` pour un exemple.

| Fonction | Contrat |
| --- | --- |
| `etat(donnees)` | Retourne les indicateurs `modifie` et `avertir`, le libellé `transaction` si ouverte, le libellé `execution` pour animer l’onglet occupé, le `statut`, la `duree` en ms et le nombre de `lignes`. |
| `renommer(donnees,titre)` | Informe le module d’un renommage manuel, par exemple pour ses dialogues de fermeture. |
| `clavier(evenement,donnees)` | Renvoie vrai si l’onglet actif prend la touche en charge. |
| `avantFermeture(donnees)` | Peut être asynchrone. Renvoie faux pour conserver tous les documents, vrai pour autoriser la fermeture, ou une fonction à attendre après accord sur tous les documents. Lever une erreur bloque la fermeture. |
| `liberer(donnees)` | Libère les ressources lors de la fermeture d’un document ou d’une base. La fermeture attend son résultat. À l’arrêt global, le serveur libère lui-même toutes les connexions. |
| `depart(donnees)` | Dernière tentative de libération sur `pagehide` hors mise en cache. Le navigateur ne garantit pas la livraison. |

Le socle interroge les documents concernés pour une fermeture individuelle, une fermeture de base ou la sortie de l’application. Pour **Quitter**, les fonctions retournées par `avantFermeture` s’exécutent après accord sur tous les documents et avant le POST d’arrêt. Un refus HTTP préserve les documents montés. Les décisions déjà exécutées restent acquises. Un départ direct déclenche l’avertissement natif `beforeunload` si au moins un document indique `avertir`. La fermeture dans le serveur doit rester sûre même sans notification de la page.
