-- Base d'essai de l'explorateur : une instance de chaque catégorie d'objet.
PRAGMA foreign_keys=ON;
CREATE TABLE clients (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nom TEXT NOT NULL COLLATE NOCASE,
  courriel TEXT UNIQUE,
  pays TEXT NOT NULL DEFAULT 'FR',
  CONSTRAINT "ck pays" CHECK (length(pays) = 2)
);
CREATE TABLE commandes (
  id INTEGER PRIMARY KEY,
  client_id INTEGER NOT NULL REFERENCES clients(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  montant REAL NOT NULL CHECK (montant >= 0),
  ttc REAL GENERATED ALWAYS AS (montant * 1.2) STORED,
  libellé TEXT GENERATED ALWAYS AS ('Commande ' || id) VIRTUAL,
  créée TEXT DEFAULT (datetime('now'))
);
CREATE TABLE lignes (
  commande_id INTEGER NOT NULL,
  rang INTEGER NOT NULL,
  article TEXT,
  PRIMARY KEY (commande_id, rang),
  FOREIGN KEY (commande_id) REFERENCES commandes(id) ON DELETE CASCADE
) WITHOUT ROWID;
CREATE INDEX ix_commandes_client ON commandes(client_id, montant DESC);
CREATE INDEX "ix grosses commandes" ON commandes(montant) WHERE montant > 1000;
CREATE INDEX ix_clients_nom_bas ON clients(lower(nom));
CREATE UNIQUE INDEX ux_lignes_article ON lignes(commande_id, article COLLATE NOCASE);
CREATE VIEW v_clients_actifs AS SELECT c.id, c.nom, count(o.id) AS nb FROM clients c JOIN commandes o ON o.client_id = c.id GROUP BY c.id;
CREATE TRIGGER trg_commandes_maj AFTER UPDATE OF montant ON commandes BEGIN SELECT 1; END;
CREATE TRIGGER "trg clients avant suppression" BEFORE DELETE ON clients BEGIN SELECT 1; END;
CREATE TRIGGER trg_vue_insertion INSTEAD OF INSERT ON v_clients_actifs BEGIN INSERT INTO clients(nom) VALUES (NEW.nom); END;
CREATE VIRTUAL TABLE recherche USING fts5(titre, corps);
CREATE VIRTUAL TABLE zones USING rtree(id, minx, maxx, miny, maxy);
INSERT INTO clients(nom, courriel) VALUES ('Dupont', 'dupont@exemple.fr'), ('Émile', 'emile@exemple.fr');
INSERT INTO commandes(client_id, montant) VALUES (1, 120.5), (1, 2400), (2, 80);
INSERT INTO lignes VALUES (1, 1, 'Stylo'), (1, 2, 'Cahier');
INSERT INTO recherche VALUES ('Bonjour', 'Premier document');
INSERT INTO zones VALUES (1, 0, 10, 0, 10);
ANALYZE;
