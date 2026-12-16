namespace PsSqlite {
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

internal sealed class SourceCsv {
    static readonly Encoding Utf8 = new UTF8Encoding(false, true);
    static readonly Encoding Utf16LE = new UnicodeEncoding(false, false, true);
    static readonly Encoding Utf16BE = new UnicodeEncoding(true, false, true);
    readonly Stream flux;
    readonly Encoding encodage;
    readonly int bom;
    public readonly string NomEncodage;
    public long Taille { get { return flux.Length; } }
    // La lecture anticipée du flux rend ce compteur approximatif.
    public long Position { get { return flux.Position; } }

    public SourceCsv(Stream flux, string choix, Action verifier) {
        this.flux = flux;
        var debut = new byte[3];
        int n = 0, lus;
        while (n < debut.Length && (lus = flux.Read(debut, n, debut.Length - n)) > 0) n += lus;
        bool bomUtf8 = n == 3 && debut[0] == 239 && debut[1] == 187 && debut[2] == 191;
        bool bomLE = n >= 2 && debut[0] == 255 && debut[1] == 254;
        bool bomBE = n >= 2 && debut[0] == 254 && debut[1] == 255;
        NomEncodage = choix;
        if (choix == "Auto") {
            if (bomLE || bomBE) NomEncodage = bomLE ? "UTF-16 LE" : "UTF-16 BE";
            else if (ValiderUtf8(flux, verifier)) NomEncodage = "UTF-8";
            else NomEncodage = "Windows-1252";
        } else if (choix == "UTF-16") {
            if (!bomLE && !bomBE) throw new ArgumentException("Indiquez le sens des octets pour un fichier UTF-16 sans BOM.");
            NomEncodage = bomLE ? "UTF-16 LE" : "UTF-16 BE";
        }
        switch (NomEncodage) {
            case "UTF-8": encodage = Utf8; bom = bomUtf8 ? 3 : 0; break;
            case "UTF-16 LE": encodage = Utf16LE; bom = bomLE ? 2 : 0; break;
            case "UTF-16 BE": encodage = Utf16BE; bom = bomBE ? 2 : 0; break;
            case "Windows-1252": encodage = Encoding.GetEncoding(1252); bom = bomUtf8 ? 3 : 0; break;
            default: throw new ArgumentException("Encodage CSV inconnu.");
        }
    }

    static bool ValiderUtf8(Stream flux, Action verifier) {
        flux.Position = 0;
        var octets = new byte[65536];
        var caracteres = new char[Utf8.GetMaxCharCount(octets.Length)];
        Decoder decodeur = Utf8.GetDecoder();
        try {
            int lus;
            do {
                verifier();
                lus = flux.Read(octets, 0, octets.Length);
                decodeur.GetChars(octets, 0, lus, caracteres, 0, lus == 0);
            } while (lus != 0);
            return true;
        } catch (DecoderFallbackException) { return false; }
    }

    public LecteurCsv Lire(char separateur, Action verifier, bool conserverBrut) {
        flux.Position = bom;
        return new LecteurCsv(new StreamReader(flux, encodage, false, 16384, true), separateur, verifier, conserverBrut);
    }

    public char DetecterSeparateur(Action verifier) {
        char meilleur = ',';
        int meilleurScore = 0;
        foreach (char candidat in new[] { ';', ',', '\t', '|' }) {
            var effectifs = new Dictionary<int, int>();
            int score = 0, valides = 0;
            using (var lecteur = Lire(candidat, verifier, false)) {
                for (int i = 0; i < 50 && lecteur.Suivant(); i++) {
                    if (lecteur.Erreur != null) continue;
                    valides++;
                    int largeur = lecteur.Champs.Count;
                    int effectif;
                    effectifs.TryGetValue(largeur, out effectif);
                    effectifs[largeur] = effectif + 1;
                }
            }
            // Les largeurs répétées priment sur les séparateurs occasionnels dans les valeurs.
            foreach (var e in effectifs)
                if (e.Key > 1)
                    score = Math.Max(score, 200 * e.Value + 40 * valides);
            if (score > meilleurScore) { meilleur = candidat; meilleurScore = score; }
        }
        return meilleur;
    }

}

internal sealed class LecteurCsv : IDisposable {
    enum Etat { Debut, Simple, EntreGuillemets, ApresGuillemet }
    readonly StreamReader lecteur;
    readonly char separateur;
    readonly Action verifier;
    readonly StringBuilder champ = new StringBuilder();
    readonly StringBuilder brut;
    long ligne = 1;
    public long Numero { get; private set; }
    public string Erreur { get; private set; }
    public readonly List<string> Champs = new List<string>();

    public LecteurCsv(StreamReader lecteur, char separateur, Action verifier, bool conserverBrut) {
        this.lecteur = lecteur;
        this.separateur = separateur;
        this.verifier = verifier;
        if (conserverBrut) brut = new StringBuilder();
    }

    public string ContenuBrut { get { return brut.ToString(); } }

    void AjouterChamp() {
        Champs.Add(champ.ToString());
        champ.Clear();
    }

    public bool Suivant() {
        verifier();
        Champs.Clear();
        champ.Clear();
        if (brut != null) brut.Clear();
        Erreur = null;
        Numero = ligne;
        Etat etat = Etat.Debut;
        int longueur = 0;
        int code;
        while ((code = lecteur.Read()) != -1) {
            char c = (char)code;
            bool finLigne = c == '\r' || c == '\n';
            if (finLigne && etat != Etat.EntreGuillemets) {
                if (c == '\r' && lecteur.Peek() == '\n') lecteur.Read();
                ligne++;
                AjouterChamp();
                return true;
            }
            if (++longueur > 16 * 1024 * 1024)
                throw new IOException("Un enregistrement CSV dépasse 16 millions de caractères, ligne " + Numero + ".");
            if ((longueur & 65535) == 0) verifier();
            if (brut != null) brut.Append(c);
            if (etat == Etat.EntreGuillemets) {
                if (c == '"') etat = Etat.ApresGuillemet;
                else {
                    champ.Append(c);
                    if (finLigne) {
                        if (c == '\r' && lecteur.Peek() == '\n') {
                            lecteur.Read();
                            champ.Append('\n');
                            if (brut != null) brut.Append('\n');
                            longueur++;
                        }
                        ligne++;
                    }
                }
            } else if (c == separateur) {
                if (Champs.Count >= 32766) throw new IOException("Trop de colonnes CSV, ligne " + Numero + ".");
                AjouterChamp();
                etat = Etat.Debut;
            } else if (c == '"' && etat == Etat.Debut) {
                etat = Etat.EntreGuillemets;
            } else if (c == '"' && etat == Etat.ApresGuillemet) {
                champ.Append(c);
                etat = Etat.EntreGuillemets;
            } else {
                if (c == '"' || etat == Etat.ApresGuillemet)
                    Erreur = "Guillemets mal placés.";
                champ.Append(c);
                etat = Etat.Simple;
            }
        }
        if (longueur == 0) return false;
        if (etat == Etat.EntreGuillemets) Erreur = "Champ entre guillemets non fermé.";
        AjouterChamp();
        return true;
    }

    public void Dispose() { lecteur.Dispose(); }
}
}
