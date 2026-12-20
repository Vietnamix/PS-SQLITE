# Textes de l'en-tête et de l'aide intégrée (Get-Help) du script assemblé.
# build\Assembler.ps1 les combine avec src\interop\Produit.cs (nom, version, date, auteur)
# et refuse l'assemblage si un paramètre du script n'a pas sa description ici.
@{
    Titre = 'PS-SQLITE (application web locale)'

    Synopsis = "Équivalent de SSMS pour la SQLite intégrée à Windows, servi en local dans le navigateur."

    Description = @(
        "PS-SQLITE ouvre, explore, interroge et modifie des bases SQLite avec la bibliothèque"
        "winsqlite3.dll livrée avec Windows, sans rien installer. Le script lance un petit"
        "serveur web local (HttpListener, localhost seulement, lien à usage unique) et ouvre"
        "l'interface dans le navigateur : explorateur d'objets, fenêtres de requête à onglets,"
        "concepteur de jointures, grille éditable, import CSV et scripts des objets."
        ""
        "Sans paramètre, le script démarre l'interface. -APropos, -ImportCsv et -Requete"
        "travaillent en ligne de commande, sans serveur."
    )

    Compatibilite = 'Windows PowerShell 5.1 et PowerShell 7 | FullLanguage requis'
    Moteur = 'winsqlite3.dll de Windows ; fonctions réduites avant 3.39 (-APropos)'

    Nouveautes = @(
        @{ Version = '0.9.0'; Lignes = @(
            "REQ2 : Fenêtre SQL : confirmation avant DELETE ou UPDATE sans WHERE,"
            "       DROP et VACUUM ; plan d'exécution estimé (Ctrl+L) ; lire la"
            "       suite d'un résultat plafonné ; brouillons gardés sur le disque."
            "GRIL2 : Grille : tri multi-colonnes et filtres par colonne."
            "OBJ1 : Propriétés des objets et de la base ; recherche dans le schéma."
            "IDX1 : Concepteur d'index et rapport des index redondants."
            "TAB1 : Concepteur de table : création, modification par ALTER ou par"
            "       reconstruction en 12 étapes, copie de sécurité avant."
            "MAINT1 : Maintenance : intégrité, ANALYZE, REINDEX, VACUUM, VACUUM INTO,"
            "         checkpoint WAL."
            "SCRIPT1 : Génération des scripts de la base, schéma et données."
        ) }
        @{ Version = '0.8.0'; Lignes = @(
            "EDIT1 : Éditeur SQL : rechercher, remplacer, atteindre une ligne (Ctrl+F,"
            "        Ctrl+H, Ctrl+G, F3), commenter (Ctrl+K puis C ou U, Ctrl+/),"
            "        retraits, casse ; mot fautif souligné après une erreur."
            "GRIL1 : Grille de résultats : sélection de cellules, lignes, colonnes ;"
            "        Ctrl+C, Ctrl+Maj+C avec les en-têtes, menu contextuel."
            "SAUV1 : Sauvegarde en ligne d'une base ouverte (API backup de SQLite),"
            "        progression, vérification quick_check, compression .zip."
        ) }
        @{ Version = '0.7.0'; Lignes = @(
            "AUTO1 : Autocomplétion dans l'éditeur SQL : tables après FROM ou JOIN,"
            "        colonnes après « alias. », colonnes des tables de l'instruction,"
            "        mots-clés et fonctions ; Ctrl+Espace, Entrée ou Tab, Échap."
            "HIST1 : Historique des requêtes exécutées, conservé entre les sessions"
            "        dans %LOCALAPPDATA%\PS-SQLITE\historique.jsonl (5 000 dernières) ;"
            "        filtre, réouverture dans une nouvelle requête ; -SansHistorique."
            "BANC1 : Banc de test des lectures sur 16 bases difficiles (outils\banc)."
        ) }
        @{ Version = '0.6.0'; Lignes = @(
            "EXPL1 : Explorateur d'objets complet. Tables, vues, tables virtuelles et"
            "        leurs tables auxiliaires, tables système, index et déclencheurs ;"
            "        sous chaque table : colonnes (type, NOT NULL, défaut, clé, colonne"
            "        générée, AUTOINCREMENT), clés étrangères, contraintes UNIQUE et"
            "        CHECK, index et déclencheurs. Filtre et navigation au clavier."
            "EXPL2 : Menus des index et des déclencheurs : scripts CREATE et DROP,"
            "        suppression confirmée. Tables système lisibles en SELECT."
            "APROP1 : En-tête du script, aide Get-Help, bannière de console et page"
            "         « À propos » refaits ; numéro de version unique (Produit.cs)."
        ) }
        @{ Version = '0.5.0'; Lignes = @(
            "COMPAT1 : Compatibilité avec les winsqlite3 anciennes de Windows 10."
            "          Repli automatique quand une fonction manque à la DLL ; les"
            "          erreurs d'exécution s'affichent dans l'onglet Messages."
        ) }
    )

    Historique = @(
        'v0.0.0  2026-12-16  Socle : serveur local, interop winsqlite3, modules (J0)'
        'v0.1.0  2026-12-16  Import CSV dans l''interface et en ligne de commande (J1)'
        'v0.2.0  2026-12-16  Concepteur de requête et jointures proposées (J2)'
        'v0.3.0  2026-12-16  Fenêtre de requête SQL, grille éditable, arrêt propre (L3)'
        'v0.4.0  2026-12-17  Onglets, concepteur visuel, éditeur SQL, menus SSMS (L4)'
        'v0.5.0  2026-12-18  Compatibilité Windows 10, erreurs visibles (L5)'
        'v0.6.0  2026-12-18  Explorateur complet, en-tête et À propos (L6)'
        'v0.7.0  2026-12-19  Autocomplétion, historique des requêtes, banc de test (L7)'
        'v0.8.0  2026-12-19  Outils de l''éditeur, copie de la grille, sauvegarde (L8)'
        'v0.9.0  2026-12-20  Concepteurs de table et d''index, maintenance, scripts (L9)'
    )

    Parametres = @{
        Port = "Port TCP local de l'interface. Sans -Port, le premier port libre de 8780 à 8789 ; avec -Port, ce port seul."
        Base = "Base SQLite à ouvrir au démarrage. Avec -ImportCsv ou -Requete, base sur laquelle porte la commande."
        LectureSeule = "Ouvre toutes les bases en lecture seule : aucune création, modification ni import."
        NoBrowser = "N'ouvre pas le navigateur ; le lien à usage unique s'affiche dans la console."
        TailleMaxTeleversement = "Taille maximale en octets d'un fichier envoyé depuis le navigateur (64 Mio par défaut)."
        DossierTemporaire = "Dossier des fichiers temporaires (téléversements, rejets d'import). Par défaut, le dossier temporaire de Windows."
        MesurerDemarrage = "Affiche la durée de chaque étape du démarrage."
        ArretInactivite = "Minutes sans page de l'application ouverte avant l'arrêt automatique (30 par défaut, 0 pour ne jamais s'arrêter)."
        SansHistorique = "N'écrit ni l'historique des requêtes exécutées (par défaut %LOCALAPPDATA%\PS-SQLITE\historique.jsonl) ni les brouillons des fenêtres SQL (par défaut %LOCALAPPDATA%\PS-SQLITE\brouillons)."
        APropos = "Affiche la version de PS-SQLITE, celle de SQLite et les fonctions limitées par la DLL, puis s'arrête."
        FormatAPropos = "Texte (par défaut) ou Json, avec -APropos."
        ImportCsv = "Fichier CSV à importer dans la table -Table de -Base, sans interface. -ImportCsv '?' affiche l'aide détaillée de l'import."
        Table = "Table de destination de l'import CSV."
        Mode = "Creer (par défaut) crée la table ; Ajouter insère dans une table existante."
        Separateur = "Import : séparateur des champs du CSV, Auto par défaut. Avec -Requete et -ExportCsv : séparateur du CSV produit, point-virgule par défaut."
        Encodage = "Encodage du CSV : Auto (par défaut), UTF-8, UTF-16, UTF-16 LE, UTF-16 BE ou Windows-1252."
        SansEntete = "La première ligne du CSV est une donnée ; les colonnes sont nommées colonne_1, colonne_2, etc."
        VirguleDecimale = 'Ancienne forme de -SeparateurDecimal : -VirguleDecimale vaut Virgule, -VirguleDecimale:$false vaut Point.'
        SeparateurDecimal = "Virgule (par défaut, le point reste accepté) ou Point (seul le point est accepté)."
        Conflit = "ToutImporter (par défaut) poursuit après un rejet ; Arreter annule tout au premier rejet ; Ignorer et Remplacer appliquent les politiques de SQLite."
        ViderAvant = "Supprime les lignes existantes de la table avant l'import."
        DatesFrancaises = "Convertit les dates JJ/MM/AAAA en AAAA-MM-JJ."
        ChaineVide = "Garde les champs vides comme chaînes vides au lieu de NULL."
        NormaliserNoms = "Normalise les noms des colonnes à créer. Par défaut, les noms de l'en-tête sont conservés."
        RetirerAccents = "Normalise les noms des colonnes à créer et en retire les accents."
        StrictCsv = "Crée une table STRICT (SQLite 3.37 ou plus récent)."
        AvecId = "Ajoute une colonne id INTEGER PRIMARY KEY à la table créée."
        ColonneCle = "Numéro, à partir de 1, de la colonne du CSV qui devient clé primaire ; incompatible avec -AvecId."
        RemplacerTable = "Confirme le remplacement d'une table existante du même nom (mode Creer)."
        NomsCsv = "Noms des colonnes à créer, un par colonne du CSV, en tableau JSON."
        TypesCsv = "Types des colonnes à créer (INTEGER, REAL, TEXT, ou ANY pour une table STRICT), un par colonne, en tableau JSON."
        CorrespondanceCsv = "Colonne de destination de chaque colonne du CSV, en tableau JSON ; null ignore la colonne."
        FichierRejets = "Enregistre les lignes rejetées dans ce nouveau fichier CSV."
        Requete = "Fichier .sql du concepteur de requête, exécuté en lecture seule sur -Base : aperçu de 1 000 lignes, ou export complet avec -ExportCsv."
        ExportCsv = "Fichier CSV où écrire le résultat complet de -Requete."
    }

    Exemples = @(
        @{ Commande = '.\PS-SQLITE.ps1'; Texte = "Démarre l'interface sur le premier port libre et ouvre le navigateur." }
        @{ Commande = '.\PS-SQLITE.ps1 -Base .\ventes.sqlite -LectureSeule'; Texte = "Ouvre ventes.sqlite en lecture seule dès le démarrage." }
        @{ Commande = '.\PS-SQLITE.ps1 -APropos'; Texte = "Affiche la version de PS-SQLITE et de la SQLite de Windows." }
        @{ Commande = '.\PS-SQLITE.ps1 -Base .\ventes.sqlite -ImportCsv .\clients.csv -Table clients'; Texte = "Importe clients.csv dans une nouvelle table clients, séparateur et encodage détectés." }
        @{ Commande = '.\PS-SQLITE.ps1 -Base .\ventes.sqlite -Requete .\ca.sql -ExportCsv .\ca.csv'; Texte = "Exécute la requête enregistrée ca.sql et écrit son résultat dans ca.csv." }
    )
}
