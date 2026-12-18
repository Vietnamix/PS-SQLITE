namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;

public static class APropos {
    public static string Info() {
        var composants = new List<Hashtable>();
        foreach (var c in Produit.Composants)
            composants.Add(new Hashtable {{"nom",c[0]},{"version",c[1]},{"licence",c[2]}});
        return Json.Texte(new Hashtable {
            {"produit",Produit.Nom},{"version",Produit.Version},{"date",Produit.Date},
            {"description",Produit.Description},{"auteur",Produit.Auteur},{"courriel",Produit.Courriel},
            {"societe",Produit.Societe},
            {"sqlite",N.VersionAffichee},{"simulee",N.Simulee},{"limitations",N.Limitations()},
            {"dll",Produit.CheminDll},{"versionDll",Produit.VersionFichierDll},
            {"windows",Environment.OSVersion.VersionString},{"clr",Environment.Version.ToString()},
            {"composants",composants}
        });
    }
}
}
