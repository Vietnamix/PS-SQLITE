# Sauvegarde en ligne

Clic droit sur une base dans l’explorateur, puis **Sauvegarder la base…** : un document « Sauvegarde » s’ouvre pour cette base.

La copie passe par l’API de sauvegarde de SQLite (`sqlite3_backup_*`), par étapes de 256 pages, depuis une connexion de lecture distincte de celle des fenêtres de requête. La base reste utilisable pendant la copie. La sauvegarde reflète le dernier état validé : une transaction ouverte et non validée n’y figure pas. Si une autre connexion écrit dans la base pendant la copie, SQLite reprend la copie au début ; une base verrouillée en écriture pendant plus de 30 secondes fait échouer la sauvegarde.

| Élément | Effet |
| --- | --- |
| **Fichier de sauvegarde** | Proposé dans le dossier de la base, avec un nom horodaté : `ventes.sqlite` → `ventes_20261219_103000.sqlite`. **Parcourir…** choisit un autre dossier ou un autre nom. Extensions admises : `.sqlite`, `.sqlite3`, `.db`, `.db3`, `.bak`, ou `.zip` avec la compression. |
| **Vérifier la copie** | Exécute `PRAGMA quick_check` sur la copie avant de la livrer. Le résultat s’affiche ; une anomalie n’empêche pas de garder le fichier. |
| **Compresser en .zip** | Range la copie dans une archive `.zip` dont l’unique entrée porte le nom de la sauvegarde et l’extension de la base. |
| **Sauvegarder** | Lance la copie ; la barre de progression suit les pages copiées. Un fichier existant n’est remplacé qu’après confirmation. Après une sauvegarde, **Nouvelle sauvegarde** remet l’heure à jour dans un nom horodaté. |
| **Arrêter** | Interrompt la copie ou la vérification ; aucun fichier n’est alors écrit. La compression, brève, va à son terme. |

La copie se fait d’abord dans un fichier caché du dossier de destination (`.nom.….partiel`), renommé à la fin : en cas d’échec, d’arrêt ou de fermeture de la page, aucun fichier incomplet ne reste. La destination ne peut pas être la base elle-même ni ses fichiers `-wal`, `-shm` ou `-journal`, et doit se trouver sur un disque local (pas de chemin réseau `\\serveur\partage`).

Une base en mode WAL est copiée avec ses écritures validées encore présentes dans le fichier `-wal`. La copie garde le mode de journal de la base ; la vérification la referme proprement, sans laisser de fichier `-wal` ni `-shm` à côté d’elle.

La sauvegarde est permise même sur une base ouverte en lecture seule, y compris quand le serveur est lancé avec `-LectureSeule` : elle ne modifie aucune base existante, elle crée seulement le fichier de destination.

Routes : voir `POST /api/modules/sauvegarde/lancer` et `/interrompre` dans [API.md](API.md).
