namespace PsSqlite {
using System;
using System.Collections;
using System.Diagnostics;
using System.IO;

// Identité du produit. Source unique de la version : build\Assembler.ps1 la reprend dans
// l'en-tête du script, la page « À propos », la console et la barre de l'application.
public static class Produit {
    public const string Nom = "PS-SQLITE";
    public const string Version = "0.9.0";
    public const string GuidPublication = "4b7b5d6d-8a7a-4127-9a73-941865865145";
    public const string Date = "2026-12-20";
    public const string Description = "Équivalent de SSMS pour la SQLite intégrée à Windows";
    public const string Auteur = "Eric Guiffault";
    public const string Courriel = "eric@guiffault.com";
    public const string Societe = "CL SASU";

    // Bibliothèques embarquées (voir src\front\vendor\VERSIONS.md).
    public static readonly string[][] Composants = {
        new[] {"Preact", "10.29.8", "MIT"},
        new[] {"htm", "3.1.1", "Apache-2.0"}
    };

    // Chemin de la winsqlite3.dll réellement chargée dans le processus, sinon celui attendu.
    public static string CheminDll {
        get {
            try {
                // N.Version charge la DLL avant la recherche du module.
                if (N.Version > 0)
                using (var p = Process.GetCurrentProcess())
                    foreach (ProcessModule m in p.Modules)
                        if (String.Equals(m.ModuleName, "winsqlite3.dll", StringComparison.OrdinalIgnoreCase)) return m.FileName;
            } catch (Exception) { }
            return Path.Combine(Environment.SystemDirectory, "winsqlite3.dll");
        }
    }

    public static string VersionFichierDll {
        get {
            try { return FileVersionInfo.GetVersionInfo(CheminDll).FileVersion; }
            catch (Exception) { return null; }
        }
    }
}
}
