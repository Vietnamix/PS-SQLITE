[🇫🇷 Français](README.md) · **🇬🇧 English**

<p align="center"><img src="docs/images/logo.png" width="88" alt="PS-SQLITE logo"></p>

<h1 align="center">PS-SQLITE</h1>

<p align="center">A SQLite workbench in your browser, in the spirit of SQL Server Management Studio.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PowerShell-5.1%20%26%207-2671be" alt="PowerShell 5.1 and 7">
  <img src="https://img.shields.io/badge/Windows-10%20%26%2011-0078d4" alt="Windows 10 and 11">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2d7a46" alt="MIT License"></a>
</p>

![PS-SQLITE overview with three open databases and a visually built query](docs/images/01-apercu.png)

> The interface and the detailed documentation are in French.

## Why PS-SQLITE?

PS-SQLITE uses the SQLite engine that already ships with Windows (`C:\Windows\System32\winsqlite3.dll`). A single PowerShell script starts a local web page to explore, query and manage your databases. Nothing to install, no administrator rights required.

## Quick start

Download [PS-SQLITE.ps1](dist/PS-SQLITE.ps1) with the **Raw** button, then save it as `PS-SQLITE.ps1`. Open PowerShell in the script's folder.

```powershell
powershell.exe -File .\PS-SQLITE.ps1
powershell.exe -File .\PS-SQLITE.ps1 -Base .\ventes.sqlite -LectureSeule -Port 8785
Get-Help .\PS-SQLITE.ps1 -Full
```

The first call opens the interface in your browser. `-Base` opens a file at startup, `-LectureSeule` (read-only) blocks writes to the open databases and `-Port` picks the local port. Without `-Port`, the script takes the first free port from 8780 to 8789. With PowerShell 7, use `pwsh.exe`.

**PowerShell Gallery (coming soon)** · `Install-Script PS-SQLITE`

## Main features

### Write and analyze a query

Write SQL in a tabbed editor with autocompletion, or assemble tables and joins in the visual designer shown at the top of this page. Sort and filter the results grid, then display the estimated execution plan with **Ctrl+L** to see how tables and indexes are accessed. [SQL window](docs/REQUETE.md) · [Query designer](docs/JOINTURES.md) (in French)

<img src="docs/images/02-requete-sql.png" width="720" alt="SQL editor, results grid and estimated execution plan">

The grid and the plan open in separate tabs, combined here in a single illustration.

### Combine tables with joins

In the query designer, pick one of seven join types for each relation: INNER, LEFT, RIGHT, FULL OUTER and their LEFT, RIGHT or FULL *sans correspondance* (no match) variants. The diagram shows each type with its symbol: two dots for INNER, an arrow towards the table whose rows are all kept, two arrows for FULL OUTER and the ≠ sign when matching pairs are excluded. RIGHT and FULL require SQLite 3.39 or later. [Query designer](docs/JOINTURES.md) (in French)

<img src="docs/images/08-jointures.png" width="720" alt="Query designer joining five tables with INNER, RIGHT, FULL OUTER and LEFT no-match joins, with the list of the seven join types open, the generated SQL and the unmatched rows">

The join type picker opens in a dialog; it is shown smaller here to fit in the same illustration.

### Design a table

Create or change columns, foreign keys and constraints. PS-SQLITE prepares an ALTER when SQLite allows it and makes a safety copy before any rebuild. [Table designer](docs/CONCEPTEUR-TABLE.md) (in French)

<img src="docs/images/03-concepteur-table.png" width="720" alt="Table designer with columns, constraints and foreign keys">

### Explore the schema

Browse the tables, views, indexes and triggers of several open databases. The properties panel shows the object's structure and its original SQL. [Properties](docs/PROPRIETES.md) · [Search](docs/RECHERCHE.md) (in French)

<img src="docs/images/04-explorateur-proprietes.png" width="720" alt="Object explorer and table properties">

### Import a CSV

Preview the rows, check the detected separator and encoding, then adjust the types or the column mapping. The wizard creates a table or appends the rows to an existing one.

<img src="docs/images/05-import-csv.png" width="720" alt="CSV import wizard with a data preview">

### Maintain a database

Check the file integrity and the foreign keys. Refresh statistics with `ANALYZE`, rebuild indexes or compact the database. [Maintenance](docs/MAINTENANCE.md) (in French)

<img src="docs/images/06-maintenance.png" width="720" alt="SQLite maintenance with the result of an integrity check">

### Generate scripts and back up

Select the objects to recreate and generate the SQL for the schema, the data or both. You can also back up an open database, verify the copy and compress it to ZIP. [Script generation](docs/SCRIPTS.md) · [Backup](docs/SAUVEGARDE.md) (in French)

<img src="docs/images/07-generation-scripts.png" width="720" alt="Preview of the SQL script generated for a table">

## Command line

These commands run without opening the interface. Save your read query in `requete.sql` for the last two examples.

```powershell
# Create the catalogue table from the CSV
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -ImportCsv .\catalogue.csv -Table catalogue

# Run a read-only query and print up to 1,000 rows as JSON
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -Requete .\requete.sql

# Export the full result to a new CSV file
.\PS-SQLITE.ps1 -Base .\ventes.sqlite -Requete .\requete.sql -ExportCsv .\resultats.csv
```

## Compatibility and security

PS-SQLITE targets Windows 10 and 11, with Windows PowerShell 5.1 or PowerShell 7 in `FullLanguage` mode. The server only listens on `localhost`. The startup link carries a single-use token, exchanged for a session cookie.

The older SQLite versions shipped with Windows 10 (3.23 to 3.29) get fallback mechanisms, depending on the available features. These fallbacks were tested in simulation. A test on a real Windows 10 machine is still to be done. To display your SQLite version and the available features, run `.\PS-SQLITE.ps1 -APropos`. [Detailed compatibility](docs/COMPATIBILITE.md) (in French)

## Author and license

Éric Guiffault, consultant, DBA and systems expert. [GitHub profile Vietnamix](https://github.com/Vietnamix)

PS-SQLITE is released under the [MIT license](LICENSE). It embeds [Preact (MIT)](src/front/vendor/LICENSE-preact.txt) and [htm (Apache-2.0)](src/front/vendor/LICENSE-htm.txt).
