#requires -Version 5.1
param([Parameter(Mandatory)][string]$Chemin,[switch]$Volume)
$ErrorActionPreference = 'Stop'
$s = [PsSqlite.Session]::new($Chemin,$false,$true)
try {
    if ($Volume) {
        $sql = @"
BEGIN;
CREATE TABLE clients (id INTEGER PRIMARY KEY, nom TEXT NOT NULL);
CREATE TABLE commandes (id INTEGER PRIMARY KEY, client_id INTEGER NOT NULL REFERENCES clients(id));
CREATE TABLE lignes (id INTEGER PRIMARY KEY, commande_id INTEGER NOT NULL REFERENCES commandes(id), quantite INTEGER NOT NULL);
WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<100000)
INSERT INTO clients SELECT i,'Client '||i FROM n;
INSERT INTO commandes SELECT id,id FROM clients;
INSERT INTO lignes SELECT id,id,2 FROM commandes;
CREATE INDEX commandes_client ON commandes(client_id);
CREATE INDEX lignes_commande ON lignes(commande_id);
COMMIT;
"@
    } else {
        $sql = @"
BEGIN;
CREATE TABLE clients (id INTEGER PRIMARY KEY, nom TEXT);
CREATE TABLE commandes (id INTEGER, client_id INTEGER);
CREATE TABLE articles (reference TEXT);
CREATE TABLE stocks (reference TEXT);
INSERT INTO clients VALUES(1,'Éloïse'),(2,'François');
INSERT INTO commandes VALUES(10,1),(20,3);
CREATE TABLE parents (zone TEXT, code TEXT, PRIMARY KEY(zone,code));
CREATE TABLE enfants (secteur TEXT, identifiant TEXT, FOREIGN KEY(secteur,identifiant) REFERENCES parents);
COMMIT;
"@
    }
    $null = $s.Executer($sql,$null,$null,1000)
} finally { $s.Dispose() }
