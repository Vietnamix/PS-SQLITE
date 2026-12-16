namespace PsSqlite {
using System;
using System.Globalization;
using System.IO;
using System.Text;

public sealed class ExportCsvJointures {
    readonly string sql;
    readonly object[] valeurs;
    readonly char separateur;
    readonly Encoding encodage;
    public string JeuCaracteres { get { return encodage.WebName; } }
    public bool Commence { get; private set; }

    internal ExportCsvJointures(string sql, object[] valeurs, string separateur, bool bom, string encodage = "utf8") {
        if (separateur == null || separateur.Length != 1 || Char.IsSurrogate(separateur[0]) ||
            separateur[0] == '"' || (Char.IsControl(separateur[0]) && separateur[0] != '\t'))
            throw new ArgumentException("Choisissez un séparateur CSV d’un caractère, distinct des guillemets et des fins de ligne.");
        this.sql = sql;
        this.valeurs = valeurs;
        this.separateur = separateur[0];
        switch (encodage) {
            case "utf8": this.encodage = new UTF8Encoding(bom); break;
            case "utf16le": this.encodage = new UnicodeEncoding(false,bom); break;
            default: throw new ArgumentException("Encodage CSV inconnu.");
        }
    }

    internal void Verifier(Connexion c) { c.VerifierRequeteJointures(sql,valeurs); }

    internal string Ecrire(Connexion c, Stream destination) {
        c.EcrireCsvJointures(sql,valeurs,destination,separateur,encodage,() => Commence = true);
        return null;
    }
}

public sealed partial class Connexion {
    internal void EcrireCsvJointures(string sql, object[] valeurs, Stream destination,
                                    char separateur, Encoding encodage, Action commencer) {
        IntPtr instruction = PreparerLectureJointures(sql,valeurs);
        try {
            int colonnes = N.sqlite3_column_count(instruction);
            int code = N.sqlite3_step(instruction);
            if (code != 100 && code != 101) Verifier(code,0);

            commencer();
            var sortie = new StreamWriter(destination,encodage,32768,true);
            sortie.NewLine = "\r\n";
            for (int i = 0; i < colonnes; i++) {
                if (i > 0) sortie.Write(separateur);
                EcrireChampJointures(sortie,N.PtrToStr(N.sqlite3_column_name(instruction,i)),separateur);
            }
            sortie.WriteLine();
            while (code == 100) {
                VerifierAnnulation();
                for (int i = 0; i < colonnes; i++) {
                    if (i > 0) sortie.Write(separateur);
                    object valeur = Colonne(instruction,i);
                    if (valeur is byte[]) valeur = Convert.ToBase64String((byte[])valeur);
                    if (valeur is double) valeur = ((double)valeur).ToString("R",CultureInfo.InvariantCulture);
                    EcrireChampJointures(sortie,Convert.ToString(valeur,CultureInfo.InvariantCulture),separateur);
                }
                sortie.WriteLine();
                code = N.sqlite3_step(instruction);
                if (code != 100 && code != 101) Verifier(code,0);
            }
            // Seul le succès vide le dernier tampon.
            sortie.Flush();
        } finally { N.sqlite3_finalize(instruction); }
    }

    static void EcrireChampJointures(TextWriter sortie, string texte, char separateur) {
        if (texte.IndexOf(separateur) < 0 && texte.IndexOf('"') < 0 &&
            texte.IndexOf('\r') < 0 && texte.IndexOf('\n') < 0) {
            sortie.Write(texte);
            return;
        }
        sortie.Write('"');
        foreach (char c in texte) {
            if (c == '"') sortie.Write('"');
            sortie.Write(c);
        }
        sortie.Write('"');
    }
}
}
