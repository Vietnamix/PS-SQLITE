namespace PsSqlite {
using System;
using System.Collections;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

// F-101 : lire la suite du dernier jeu plafonné de la fenêtre SQL sans réexécuter la requête.
// Le curseur reste une instruction préparée de l'onglet, utilisée seulement sur son thread propriétaire.
// Il est toujours placé sur une ligne lue d'avance et pas encore envoyée : un curseur ouvert garantit
// donc qu'il reste au moins une ligne, et la fin du jeu le ferme aussitôt, avec son verrou de lecture.
public sealed partial class Connexion {
    static int delaiCurseurMs = 10 * 60 * 1000;
    // Inactivité après laquelle le thread de l'onglet ferme le curseur : 10 minutes, réglable pour les essais.
    public static int DelaiCurseurMs {
        get { return delaiCurseurMs; }
        set {
            if (value < 1) throw new ArgumentOutOfRangeException("value","Délai d’au moins 1 ms attendu.");
            delaiCurseurMs = value;
        }
    }

    IntPtr curseur;
    int curseurJeu;
    // Lignes déjà envoyées pour ce jeu, ligne d'avance exclue.
    long curseurLignes;
    string curseurEntete, curseurFerme;
    readonly Stopwatch curseurInactif = new Stopwatch();

    internal bool CurseurOuvert { get { return curseur != IntPtr.Zero; } }

    // Vrai si le reste du lot ne contient que des blancs, des commentaires et des points-virgules :
    // SQLite n'y préparerait plus aucune instruction. Au moindre doute, la réponse est non.
    static bool FinDeLot(IntPtr p) {
        int i = 0;
        while (true) {
            byte c = Marshal.ReadByte(p,i);
            if (c == 0) return true;
            if (c == 32 || c == 9 || c == 10 || c == 12 || c == 13 || c == 59) { i++; continue; }
            byte d = Marshal.ReadByte(p,i+1);
            if (c == 45 && d == 45) {
                i += 2;
                while ((c = Marshal.ReadByte(p,i)) != 0 && c != 10) i++;
                continue;
            }
            // « /* » final est une barre oblique pour SQLite, un commentaire non fermé va jusqu'à la fin.
            if (c == 47 && d == 42 && Marshal.ReadByte(p,i+2) != 0) {
                int k = i + 2;
                while (true) {
                    byte e = Marshal.ReadByte(p,k);
                    if (e == 0) return true;
                    if (e == 42 && Marshal.ReadByte(p,k+1) == 47) break;
                    k++;
                }
                i = k + 2;
                continue;
            }
            return false;
        }
    }

    // Appelé au plafond, une fois les lignes du plafond envoyées : lit la ligne d'avance. Vrai si elle
    // existe, l'instruction devient alors le curseur ; faux si le jeu s'arrête pile au plafond. Une erreur
    // ou une interruption de cette lecture reste celle de l'instruction : la finalisation la signale.
    bool GarderSiReste(IntPtr st, int jeu, string entete, long lignes, out bool complet) {
        VerifierAnnulation();
        int rc = N.sqlite3_step(st);
        complet = rc == 101;
        if (rc != 100) return false;
        GarderCurseur(st,jeu,entete,lignes);
        return true;
    }

    // L'instruction appartient au curseur dès l'affectation finale : rien ne doit lever d'erreur ensuite.
    void GarderCurseur(IntPtr st, int jeu, string entete, long lignes) {
        curseurJeu = jeu;
        curseurEntete = entete;
        curseurLignes = lignes;
        curseurFerme = null;
        curseurInactif.Restart();
        curseur = st;
    }

    // Motifs : fin, demande, delai, execution, interruption, erreur, fermeture.
    internal void FermerCurseur(string motif) {
        if (curseur == IntPtr.Zero) return;
        IntPtr st = curseur;
        curseur = IntPtr.Zero;
        curseurEntete = null;
        curseurInactif.Reset();
        curseurFerme = motif;
        // Une instruction en lecture seule ne valide rien : son code de retour n'apporte rien ici.
        N.sqlite3_finalize(st);
    }

    // Attente maximale du thread propriétaire avant de contrôler l'inactivité, -1 sans curseur.
    internal int AttenteCurseur() {
        if (curseur == IntPtr.Zero) return -1;
        long reste = DelaiCurseurMs - curseurInactif.ElapsedMilliseconds;
        return reste <= 0 ? 0 : (int)Math.Min(reste,(long)Int32.MaxValue);
    }

    internal void ExpirerCurseur() {
        if (curseur != IntPtr.Zero && curseurInactif.ElapsedMilliseconds >= DelaiCurseurMs) FermerCurseur("delai");
    }

    // Après chaque travail de l'onglet. Un Arrêter reçu pendant un autre travail (état, plan) laisse le
    // drapeau d'interruption de SQLite levé tant qu'une instruction reste active : le curseur ne
    // pourrait plus avancer et toute instruction de la connexion échouerait. Il est donc fermé.
    internal void FermerCurseurInterrompu() {
        if (annule) FermerCurseur("interruption");
    }

    Hashtable DecrireCurseur() {
        if (curseur == IntPtr.Zero) return null;
        return new Hashtable {
            {"jeu",curseurJeu}, {"lignes",curseurLignes},
            {"delaiMs",Math.Max(0L,DelaiCurseurMs - curseurInactif.ElapsedMilliseconds)}
        };
    }

    // Lit au plus « nombre » lignes du curseur, par paquets NDJSON comme l'exécution, puis dit s'il en reste :
    // la première est la ligne d'avance déjà lue, et une nouvelle ligne d'avance suit la dernière envoyée.
    // Une erreur ou une interruption ferme le curseur : SQLite reprendrait sinon l'instruction au début.
    internal string LireSuite(int nombre, Action<string> envoyer) {
        if (nombre < 1 || nombre > 100000) throw new ArgumentException("Nombre de lignes hors limites (1 à 100 000).");
        if (curseur == IntPtr.Zero)
            throw new ArgumentException("Aucune suite à lire : le curseur de cet onglet est fermé. Exécutez de nouveau la requête.");
        var chrono = Stopwatch.StartNew();
        var delai = Stopwatch.StartNew();
        var lignes = new StringBuilder();
        string entete = curseurEntete;
        int jeu = curseurJeu, colonnes = N.sqlite3_column_count(curseur), taille = 0;
        long avant = curseurLignes, envoyees = 0;
        bool fin = false;
        Exception erreur = null;
        Action publier = delegate {
            VerifierAnnulation();
            envoyer(entete + lignes + "]}");
            envoyees += taille;
            lignes.Clear();
            taille = 0;
            delai.Restart();
        };
        try {
            for (long lues = 1; ; lues++) {
                // La ligne courante du curseur est lue mais pas encore envoyée.
                if (taille++ > 0) lignes.Append(',');
                lignes.Append('[');
                for (int i=0;i<colonnes;i++) {
                    if (i>0) lignes.Append(',');
                    Json.Ajouter(lignes,Colonne(curseur,i));
                    if (lignes.Length > 32*1024*1024) throw new ArgumentException("Ligne trop volumineuse.");
                }
                lignes.Append(']');
                // Le dernier paquet part avant la ligne d'avance, dont la recherche peut prendre du temps.
                if (lues == nombre || taille >= 512 || lignes.Length >= 262144 || delai.ElapsedMilliseconds >= 80) publier();
                VerifierAnnulation();
                int rc = N.sqlite3_step(curseur);
                if (rc == 101) { fin = true; break; }
                if (rc != 100) Verifier(rc,0);
                if (lues == nombre) break;
            }
            if (taille > 0) publier();
        } catch (Exception e) {
            var sql = e as ErreurSql;
            FermerCurseur(sql != null && sql.Code == 9 ? "interruption" : "erreur");
            if (sql == null && !(e is ArgumentException)) throw;
            erreur = e;
        }
        if (erreur == null) {
            if (fin) FermerCurseur("fin");
            // Arrêter reçu après la dernière ligne : le drapeau d'interruption de SQLite resterait levé
            // tant que le curseur est actif et ferait échouer la lecture suivante.
            else if (annule) FermerCurseur("interruption");
            else {
                curseurLignes = avant + envoyees;
                curseurInactif.Restart();
            }
        }
        var messages = new ArrayList();
        if (erreur != null) {
            var e = erreur as ErreurSql;
            messages.Add(new Hashtable {
                {"suite",true}, {"jeu",jeu}, {"lues",envoyees}, {"erreur",erreur.Message},
                {"code",e == null ? 0 : e.Code}, {"codeEtendu",e == null ? 0 : e.CodeEtendu}, {"position",-1},
                {"modifications",0L}, {"dureeMs",chrono.ElapsedMilliseconds},
                {"fin",DateTimeOffset.Now.ToString("o",CultureInfo.InvariantCulture)}
            });
        }
        var etat = EtatRequete();
        etat["suite"] = new Hashtable {
            {"jeu",jeu}, {"lues",envoyees}, {"nombre",avant + envoyees}, {"reste",CurseurOuvert}
        };
        etat["messages"] = messages;
        etat["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(etat);
    }
}

public sealed partial class Session {
    // Même transport que l'exécution : paquets bornés, interruption par la route interrompre.
    public void DiffuserSuite(int nombre, Stream sortie) {
        DiffuserLots((c,envoyer) => c.LireSuite(nombre,envoyer),sortie);
    }

    public string FermerCurseur() {
        return Planifier(c => {
            bool ouvert = c.CurseurOuvert;
            c.FermerCurseur("demande");
            var etat = c.EtatRequete();
            etat["ferme"] = ouvert;
            return Json.Texte(etat);
        }).GetAwaiter().GetResult();
    }

    // Écriture HTTP en échec après la fin du travail : le curseur peut compter des lignes que le client
    // n'a pas reçues. Une session déjà en fermeture ferme son curseur avec elle.
    void FermerCurseurApresCoupure() {
        try { Planifier(c => { c.FermerCurseur("erreur"); return null; }).GetAwaiter().GetResult(); }
        catch (Exception) { }
    }
}
}
