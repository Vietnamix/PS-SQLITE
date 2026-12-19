# Corpus du banc de test des lectures

`Creer-Corpus.ps1 -Dossier <dossier> [-SansVolume]` crée ces bases en passant seulement par `C:\Windows\System32\winsqlite3.dll`, par un accès minimal indépendant du produit. Les bases sont recréées à chaque appel. `outils\banc\Lancer-Banc.ps1` les crée dans `.travail\banc\corpus` quand elles manquent, ou avec `-RecreerCorpus`.

| Base | Contenu |
| --- | --- |
| `valeurs.sqlite` | Une valeur piégée par ligne : NULL, entiers au-delà de 2^53 et extrêmes Int64, -0.0, réel maximal, infinis, BLOB avec octets nuls, texte vide, texte de 1 Mo, caractères de contrôle, octet nul dans un texte, emoji et séquences ZWJ, UTF-8 invalide stocké en TEXT, date ISO, nombre en texte. Le banc vérifie l'aller-retour de chaque valeur. |
| `noms.sqlite` | Noms avec espaces, guillemets doubles et simples, crochets, point, accents, mots réservés (`order`, `select`, `group`, `from`), colonne au nom vide, table de 200 colonnes, vue aux colonnes homonymes. |
| `structures.sqlite` | Table sans clé, `INTEGER PRIMARY KEY`, clé composite, WITHOUT ROWID, colonnes générées VIRTUAL et STORED, table STRICT, table vide, table d'une ligne, clé étrangère avec CASCADE, index partiel et sur expression, déclencheur. Sert aussi aux requêtes tapées. |
| `vues.sqlite` | Vues simple, LEFT, RIGHT et FULL JOIN, CTE récursive, fenêtrage, GROUP BY, vue sur vue, colonnes calculées sans alias, et deux vues cassées par la suppression de leur table. |
| `virtuelles.sqlite` | Tables virtuelles FTS5, FTS4 et R*Tree, avec leurs tables auxiliaires. |
| `collation-inconnue.sqlite` | Colonne `COLLATE LOCALIZED`, comme dans les bases Android, écrite par `PRAGMA writable_schema`. |
| `wal.sqlite` | Base en mode WAL. |
| `journal-delete.sqlite` | Base en `journal_mode=DELETE`. |
| `page-512.sqlite`, `page-65536.sqlite` | Tailles de page extrêmes, avec débordement de page pour la première. |
| `volume.sqlite` | Table d'un million de lignes et table de 200 000 lignes de dix colonnes. Absente avec `-SansVolume`. |
| `chemin avec espaces, accents et l'apostrophe é.sqlite` | Chemin difficile. Rejouée aussi par un chemin UNC local, que le produit refuse volontairement. |
| `lecture-seule-attribut.sqlite` | Fichier marqué en lecture seule : lecture, puis écriture refusée. |
| `verrouillee.sqlite` | Le banc y tient un verrou exclusif d'écriture pendant l'ouverture, puis le relâche. |
| `pas-une-base.sqlite` | Fichier texte : erreur propre attendue. |
| `vide-zero-octet.sqlite` | Fichier de 0 octet, que SQLite lit comme une base vide. |
