BEGIN;
CREATE TABLE categories (
  id         INTEGER PRIMARY KEY,
  nom        TEXT NOT NULL UNIQUE COLLATE NOCASE,
  parent_id  INTEGER REFERENCES categories(id)
);

CREATE TABLE fournisseurs (
  id              INTEGER PRIMARY KEY,
  raison_sociale  TEXT NOT NULL,
  siret           TEXT UNIQUE,
  ville           TEXT,
  pays            TEXT NOT NULL DEFAULT 'France',
  email           TEXT
);

CREATE TABLE produits (
  id              INTEGER PRIMARY KEY,
  reference       TEXT NOT NULL UNIQUE,
  libelle         TEXT NOT NULL,
  description     TEXT,
  categorie_id    INTEGER NOT NULL REFERENCES categories(id),
  fournisseur_id  INTEGER REFERENCES fournisseurs(id),
  prix_ht         REAL NOT NULL CHECK (prix_ht >= 0),
  taux_tva        REAL NOT NULL DEFAULT 0.2,
  prix_ttc        REAL GENERATED ALWAYS AS (round(prix_ht * (1 + taux_tva), 2)) VIRTUAL,
  poids_g         INTEGER,
  vignette        BLOB,
  actif           INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE clients (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  code_client  TEXT NOT NULL UNIQUE,
  civilite     TEXT CHECK (civilite IN ('M.', 'Mme')),
  nom          TEXT NOT NULL COLLATE NOCASE,
  prenom       TEXT,
  email        TEXT UNIQUE,
  tel          TEXT,
  adresse      TEXT,
  code_postal  INTEGER,
  ville        TEXT,
  cree_le      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
  actif        INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE commandes (
  id             INTEGER PRIMARY KEY,
  numero         TEXT NOT NULL UNIQUE,
  client_id      INTEGER NOT NULL REFERENCES clients(id),
  date_commande  TEXT NOT NULL,
  statut         TEXT NOT NULL DEFAULT 'en_attente'
                 CHECK (statut IN ('en_attente', 'payee', 'expediee', 'livree', 'annulee')),
  mode_paiement  TEXT,
  total_ht       REAL NOT NULL DEFAULT 0,
  total_ttc      REAL NOT NULL DEFAULT 0,
  commentaire    TEXT,
  details_json   TEXT
);

CREATE TABLE lignes_commande (
  commande_id       INTEGER NOT NULL REFERENCES commandes(id) ON DELETE CASCADE,
  numero_ligne      INTEGER NOT NULL,
  produit_id        INTEGER NOT NULL REFERENCES produits(id),
  quantite          INTEGER NOT NULL CHECK (quantite > 0),
  prix_unitaire_ht  REAL NOT NULL,
  remise            REAL NOT NULL DEFAULT 0,
  PRIMARY KEY (commande_id, numero_ligne)
) WITHOUT ROWID;
INSERT INTO clients(id,code_client,civilite,nom,prenom,email,tel,code_postal,ville,cree_le,actif) VALUES
(1,'C-000001','Mme','Martin','Sophie','sophie.martin@exemple.fr','04 72 18 45 90',69003,'Lyon','2024-03-12T08:14:22Z',1),
(2,'C-000002','M.','Bernard','Lucas','l.bernard@exemple.fr','03 20 55 12 07',59000,'Lille','2024-03-12T09:02:51Z',1),
(3,'C-000003','Mme','Dubois','Camille','camille.dubois@exemple.fr','02 40 33 91 14',44000,'Nantes','2024-03-13T16:40:05Z',1),
(4,'C-000004','M.','Thomas','Hugo',NULL,'05 56 81 22 43',33000,'Bordeaux','2024-03-15T11:27:38Z',1),
(5,'C-000005','Mme','Robert','Léa','lea.robert@exemple.fr','05 61 47 08 66',31000,'Toulouse','2024-03-18T10:05:11Z',0),
(6,'C-000006','Mme','Richard','Nathalie','n.richard@exemple.fr','04 91 76 30 28',13008,'Marseille','2024-03-21T14:12:47Z',1),
(7,'C-000007','M.','Petit','Julien','julien.petit@exemple.fr','03 88 24 61 95',67000,'Strasbourg','2024-04-02T08:55:30Z',1),
(8,'C-000008','Mme','Durand','Chloé','chloe.durand@exemple.fr','02 99 31 74 50',35000,'Rennes','2024-04-05T17:21:09Z',1),
(9,'C-000009','M.','Leroy','Antoine','a.leroy@exemple.fr','04 67 52 18 83',34000,'Montpellier','2024-04-09T13:48:16Z',1),
(10,'C-000010','Mme','Moreau','Inès','ines.moreau@exemple.fr',NULL,38000,'Grenoble','2024-04-11T09:30:44Z',1),
(11,'C-000011','Mme','Simon','Éloïse','eloise.simon@exemple.fr','04 50 45 27 19',74000,'Annecy','2024-04-16T15:03:57Z',1),
(12,'C-000012','M.','Laurent','Mathis','m.laurent@exemple.fr','04 74 23 88 01',1000,'Bourg-en-Bresse','2024-04-19T10:44:02Z',1),
(13,'C-000013','M.','Michel','Théo','theo.michel@exemple.fr','04 93 87 14 62',6000,'Nice','2024-04-23T12:16:35Z',1),
(14,'C-000014','Mme','Lefèvre','Manon','manon.lefevre@exemple.fr','04 95 21 70 38',20000,'Ajaccio','2024-05-02T07:58:13Z',1);
CREATE TEMP TABLE nombres(n INTEGER PRIMARY KEY);
WITH RECURSIVE serie(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM serie WHERE n<2500)
INSERT INTO nombres SELECT n FROM serie;
INSERT INTO categories VALUES (1,'Papeterie',NULL),(2,'Mobilier',NULL),(3,'Informatique',NULL);
INSERT INTO fournisseurs(id,raison_sociale,ville) VALUES (1,'Ateliers de l’Est','Nancy'),(2,'Comptoir du Rhône','Lyon');
INSERT INTO produits(id,reference,libelle,description,categorie_id,fournisseur_id,prix_ht,vignette)
SELECT n,printf('P-%06d',n),
       CASE n%3 WHEN 0 THEN 'Cahier quadrillé' WHEN 1 THEN 'Siège réglable' ELSE 'Clavier français' END || ' ' || n,
       CASE WHEN n%4=0 THEN 'Série limitée' END, 1+n%3,1+n%2,round(5.5+n*0.33,2),
       CASE WHEN n%5=0 THEN x'0123AB' END FROM nombres WHERE n<=500;
INSERT INTO clients(id,code_client,civilite,nom,prenom,email,ville,cree_le)
SELECT n,printf('C-%06d',n),CASE n%2 WHEN 0 THEN 'Mme' ELSE 'M.' END,
       CASE n%3 WHEN 0 THEN 'Lévêque' WHEN 1 THEN 'François' ELSE 'Roux' END,
       CASE n%2 WHEN 0 THEN 'Élodie' ELSE 'André' END,
       CASE WHEN n%4<>0 THEN printf('client%d@exemple.fr',n) END,
       CASE n%2 WHEN 0 THEN 'Orléans' ELSE 'Nîmes' END,
       strftime('%Y-%m-%dT%H:%M:%SZ','2025-01-01','+'||n||' minutes')
FROM nombres WHERE n BETWEEN 15 AND 2000;
INSERT INTO commandes(id,numero,client_id,date_commande,statut,mode_paiement,commentaire)
SELECT n,printf('CMD-2026-%06d',n),1+(n-1)%2000,
       strftime('%Y-%m-%dT%H:%M:%SZ','2026-01-01','+'||n||' hours'),
       CASE n%5 WHEN 0 THEN 'payee' WHEN 1 THEN 'expediee' WHEN 2 THEN 'en_attente'
            WHEN 3 THEN 'livree' ELSE 'annulee' END,
       CASE n%2 WHEN 0 THEN 'carte' ELSE 'virement' END,
       CASE WHEN n%3=0 THEN 'Livraison au bureau' END FROM nombres;
INSERT INTO lignes_commande(commande_id,numero_ligne,produit_id,quantite,prix_unitaire_ht)
SELECT n,i,p.id,1+n%4,p.prix_ht FROM nombres CROSS JOIN (SELECT 1 i UNION ALL SELECT 2)
JOIN produits p ON p.id=1+(n+i)%500;
UPDATE commandes SET total_ht=(SELECT round(sum(quantite*prix_unitaire_ht),2)
FROM lignes_commande WHERE commande_id=commandes.id);
UPDATE commandes SET total_ttc=round(total_ht*1.2,2);
CREATE INDEX idx_clients_ville_nom ON clients(ville,nom);
CREATE INDEX idx_commandes_client_date ON commandes(client_id,date_commande);
CREATE INDEX idx_lignes_produit ON lignes_commande(produit_id);
CREATE VIEW v_commandes_detail AS
SELECT c.numero,c.date_commande,cl.nom,cl.prenom,p.libelle,l.quantite,l.prix_unitaire_ht
FROM commandes c JOIN clients cl ON cl.id=c.client_id
JOIN lignes_commande l ON l.commande_id=c.id JOIN produits p ON p.id=l.produit_id;
CREATE VIEW v_ca_mensuel AS
SELECT strftime('%Y-%m',date_commande) AS mois,round(sum(total_ttc),2) AS ca_ttc,count(*) AS nb_commandes
FROM commandes WHERE statut<>'annulee' GROUP BY mois;
COMMIT;
