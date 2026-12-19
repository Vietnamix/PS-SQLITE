# Banc de test des lectures de PS-SQLITE

- Script : `D:\Dev\PS-SQLITE\code\dist\PS-SQLITE.ps1`, SHA-256 `0A2EEDBD84FCC510956B23FACE7B12584B2A1B5CD5E62FC1142A70252CB82538`
- Corpus : `D:\Dev\PS-SQLITE\code\.travail\banc\corpus`
- Du 19/12/2026 00:59 au 19/12/2026 01:01

## Synthèse

| Configuration | SQLite vue | Cas | OK | Attendu en erreur | KO | Durée | Mémoire de pointe |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 5.1 | 3.43.2 | 443 | 427 | 16 | 0 | 37 s | 208 Mo |
| 7 | 3.43.2 | 443 | 427 | 16 | 0 | 29 s | 290 Mo |
| sim-3.29.0 | 3.29.0 (simulée, réelle 3.43.2) | 443 | 427 | 16 | 0 | 35 s | 207 Mo |

## Matrice bases x actions (5.1)

| Base | détail | 200 lignes | 1 000 lignes | toutes les lignes | compter | script CREATE | modifier la vue | ouvrir | select en minuscules | commentaires en tête | point-virgule final | plusieurs instructions | WITH | VALUES | PRAGMA table_info | EXPLAIN QUERY PLAN | SELECT de 50 000 caractères | paramètre ? non lié | erreur de syntaxe | table absente | aller-retour | ouvrir pendant un verrou exclusif | écriture refusée (attribut lecture seule) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| chemin avec espaces, accents et l'apostrophe é.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| collation-inconnue.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| journal-delete.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| lecture-seule-attribut.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  | 1 att. |
| noms.sqlite | 6 OK | 7 OK | 7 OK | 7 OK | 7 OK | 6 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| page-512.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| page-65536.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| pas-une-base.sqlite |  |  |  |  |  |  |  | 1 att. |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| structures.sqlite | 10 OK | 11 OK | 11 OK | 11 OK | 11 OK | 10 OK |  |  | 1 OK | 1 OK | 1 OK | 1 OK | 1 OK | 1 OK | 1 OK | 1 OK | 1 OK | 1 OK | 1 att. | 1 att. |  |  |  |
| valeurs.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  | 19 OK |  |  |
| verrouillee.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  | 1 att. |  |
| vide-zero-octet.sqlite |  | 1 OK | 1 OK | 1 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| virtuelles.sqlite | 16 OK | 17 OK | 17 OK | 17 OK | 17 OK | 16 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| volume.sqlite | 2 OK | 3 OK | 3 OK | 3 OK | 3 OK | 2 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| vues.sqlite | 11 OK, 2 att. | 12 OK, 2 att. | 12 OK, 2 att. | 12 OK, 2 att. | 12 OK, 2 att. | 13 OK | 11 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| wal.sqlite | 1 OK | 2 OK | 2 OK | 2 OK | 2 OK | 1 OK |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| chemin UNC local |  |  |  |  |  |  |  | 1 att. |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |

## Cas en échec (KO)

Aucun.

## Erreurs attendues, vérifiées propres

- pas-une-base.sqlite ·  · ouvrir : `file is not a database`
- structures.sqlite · requête tapée · erreur de syntaxe : `near "SELEC": syntax error`
- structures.sqlite · requête tapée · table absente : `no such table: absente`
- verrouillee.sqlite ·  · ouvrir pendant un verrou exclusif : `database is locked`
- vues.sqlite · cassee_colonne · détail : `no such table: main.temporaire`
- vues.sqlite · cassee_colonne · 200 lignes : `no such table: main.temporaire`
- vues.sqlite · cassee_colonne · 1 000 lignes : `no such table: main.temporaire`
- vues.sqlite · cassee_colonne · toutes les lignes : `no such table: main.temporaire`
- vues.sqlite · cassee_colonne · compter : `no such table: main.temporaire`
- vues.sqlite · cassee_table · détail : `no such table: main.temporaire`
- vues.sqlite · cassee_table · 200 lignes : `no such table: main.temporaire`
- vues.sqlite · cassee_table · 1 000 lignes : `no such table: main.temporaire`
- vues.sqlite · cassee_table · toutes les lignes : `no such table: main.temporaire`
- vues.sqlite · cassee_table · compter : `no such table: main.temporaire`
- chemin UNC local ·  · ouvrir : `Choisissez un chemin de fichier local.`
- lecture-seule-attribut.sqlite · t · écriture refusée (attribut lecture seule) : `attempt to write a readonly database`

---
Produit par claude-opus-5-5
