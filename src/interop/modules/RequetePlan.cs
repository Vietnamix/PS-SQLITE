namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;

// Plan d’exécution estimé (F-145) : EXPLAIN QUERY PLAN de chaque instruction du texte.
// L’instruction elle-même n’est jamais exécutée : seule sa forme EXPLAIN QUERY PLAN est
// préparée puis parcourue, et ce parcours ne fait que décrire le plan choisi par SQLite.
public static class PlanRequete {
    public const int LignesMax = 10000;
    public const int InstructionsMax = 1000;
    public const int TexteMax = 1000;

    // Lit les colonnes par leur nom. Depuis 3.24 : id, parent, notused, detail (arbre).
    // Avant 3.24 : selectid, order, from, detail, sans lien de parenté (liste à plat).
    public static OrderedDictionary Convertir(string[] colonnes, IList<object[]> lignes) {
        if (colonnes == null || lignes == null) throw new ArgumentNullException("colonnes");
        Func<string,int> indice = delegate(string nom) {
            for (int i=0;i<colonnes.Length;i++)
                if (String.Equals(colonnes[i],nom,StringComparison.OrdinalIgnoreCase)) return i;
            return -1;
        };
        int detail = indice("detail"), id = indice("id"), parent = indice("parent");
        if (detail < 0) throw new ArgumentException("Format de plan inconnu : colonne detail absente.");
        bool arbre = id >= 0 && parent >= 0;
        int selectid = indice("selectid"), ordre = indice("order"), depuis = indice("from");
        var sortie = new ArrayList();
        foreach (object[] l in lignes) {
            var ligne = new OrderedDictionary();
            if (arbre) {
                ligne["id"] = l[id];
                ligne["parent"] = l[parent];
            } else {
                ligne["selectid"] = selectid < 0 ? null : l[selectid];
                ligne["order"] = ordre < 0 ? null : l[ordre];
                ligne["from"] = depuis < 0 ? null : l[depuis];
            }
            ligne["detail"] = l[detail] == null ? "" : Convert.ToString(l[detail],CultureInfo.InvariantCulture);
            sortie.Add(ligne);
        }
        var resultat = new OrderedDictionary();
        resultat["format"] = arbre ? "arbre" : "plat";
        resultat["lignes"] = sortie;
        return resultat;
    }
}

public sealed partial class Session {
    // Même connexion et même thread que l’exécution : transaction et tables temporaires de
    // l’onglet. Rien n’est noté dans l’historique.
    public string PlanEstime(string sql) {
        return Planifier(c => c.PlanEstime(sql)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    static readonly byte[] prefixePlan = Encoding.ASCII.GetBytes("EXPLAIN QUERY PLAN ");

    // Blancs et commentaires au sens de SQLite, sans franchir un point-virgule.
    static int BlancsPlan(string sql, int i) {
        while (i < sql.Length) {
            char c = sql[i];
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f') { i++; continue; }
            if (i+1 < sql.Length && c == '-' && sql[i+1] == '-') {
                int n = sql.IndexOf('\n',i+2);
                if (n < 0) return sql.Length;
                i = n+1;
            } else if (i+1 < sql.Length && c == '/' && sql[i+1] == '*') {
                int n = sql.IndexOf("*/",i+2,StringComparison.Ordinal);
                if (n < 0) return sql.Length;
                i = n+2;
            } else break;
        }
        return i;
    }

    static string MotPlan(string sql, int i) {
        int j = i;
        while (j < sql.Length) {
            char c = sql[j];
            bool lettre = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
            if (!lettre && !(j > i && ((c >= '0' && c <= '9') || c == '$'))) break;
            j++;
        }
        return sql.Substring(i,j-i).ToUpperInvariant();
    }

    internal string PlanEstime(string sql) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        var chrono = Stopwatch.StartNew();
        char[] car = sql.ToCharArray();
        byte[] octets = Encoding.UTF8.GetBytes(sql);
        int marge = prefixePlan.Length;
        var instructions = new ArrayList();
        bool tronque = false;
        // Zone native : une marge, puis le texte entier. Pour préparer une instruction, le préfixe
        // EXPLAIN QUERY PLAN est écrit juste avant elle, sur la marge ou sur le texte déjà traité :
        // aucune copie du reste du lot, quel que soit le nombre d’instructions.
        IntPtr zone = Marshal.AllocHGlobal(marge + octets.Length + 1);
        try {
            Marshal.Copy(octets,0,new IntPtr(zone.ToInt64()+marge),octets.Length);
            Marshal.WriteByte(zone,marge+octets.Length,0);
            int c = 0, b = 0;
            int i = DebutSql(sql,0);
            while (i < sql.Length) {
                if (instructions.Count >= PlanRequete.InstructionsMax) { tronque = true; break; }
                VerifierAnnulation();
                b += Encoding.UTF8.GetByteCount(car,c,i-c);
                c = i;
                int fin;
                instructions.Add(PlanInstruction(sql,car,octets,zone,i,b,out fin));
                if (fin <= i) fin = Math.Min(sql.Length,i+1);
                b += Encoding.UTF8.GetByteCount(car,c,fin-c);
                c = fin;
                i = DebutSql(sql,fin);
            }
        } finally { Marshal.FreeHGlobal(zone); }
        var etat = EtatRequete();
        var reponse = new OrderedDictionary();
        reponse["instructions"] = instructions;
        if (tronque) reponse["instructionsTronquees"] = true;
        reponse["transaction"] = etat["transaction"];
        reponse["acces"] = etat["acces"];
        reponse["dureeMs"] = chrono.ElapsedMilliseconds;
        return Json.Texte(reponse);
    }

    static OrderedDictionary EntreePlan(string sql, int debut, int fin) {
        int longueur = Math.Max(0,Math.Min(PlanRequete.TexteMax,fin-debut));
        if (longueur > 0 && Char.IsHighSurrogate(sql[debut+longueur-1])) longueur--;
        var entree = new OrderedDictionary();
        entree["debut"] = debut;
        entree["fin"] = fin;
        entree["texte"] = sql.Substring(debut,longueur).TrimEnd();
        if (fin-debut > PlanRequete.TexteMax) entree["tronque"] = true;
        return entree;
    }

    // L’échec d’une instruction (table créée plus haut dans le lot, faute de syntaxe…) ne
    // concerne qu’elle : le plan des suivantes est quand même demandé.
    OrderedDictionary ErreurPlan(string sql, int debut, out int fin, int code, int position) {
        string message = N.PtrToStr(N.sqlite3_errmsg(db)) ?? "Erreur SQLite.";
        int etendu = N.sqlite3_extended_errcode(db);
        fin = FinSql(sql,debut);
        var entree = EntreePlan(sql,debut,fin);
        entree["erreur"] = message;
        entree["code"] = code;
        entree["codeEtendu"] = etendu == 0 ? code : etendu;
        entree["position"] = position;
        return entree;
    }

    // debut : instruction en caractères UTF-16 ; octet : même position en octets UTF-8.
    OrderedDictionary PlanInstruction(string sql, char[] car, byte[] octets, IntPtr zone,
                                      int debut, int octet, out int fin) {
        // EXPLAIN ou EXPLAIN QUERY PLAN déjà écrit : planifier l’instruction qui le suit.
        int corps = debut;
        if (MotPlan(sql,debut) == "EXPLAIN") {
            corps = BlancsPlan(sql,debut+7);
            if (MotPlan(sql,corps) == "QUERY") {
                int plan = BlancsPlan(sql,corps+5);
                if (MotPlan(sql,plan) == "PLAN") corps = BlancsPlan(sql,plan+4);
            }
        }
        // Certaines pragmas agissent dès la préparation, même sous EXPLAIN (foreign_keys,
        // cache_size…) : une PRAGMA n’est jamais préparée ici.
        if (MotPlan(sql,corps) == "PRAGMA") {
            fin = FinSql(sql,debut);
            var pragma = EntreePlan(sql,debut,fin);
            pragma["sansPlan"] = "pragma";
            return pragma;
        }
        int octetCorps = octet + Encoding.UTF8.GetByteCount(car,debut,corps-debut);
        int marge = prefixePlan.Length;
        // Le préfixe recouvre la marge ou des octets d’instructions déjà traitées.
        Marshal.Copy(prefixePlan,0,new IntPtr(zone.ToInt64()+octetCorps),marge);
        IntPtr depart = new IntPtr(zone.ToInt64()+octetCorps);
        IntPtr st = IntPtr.Zero;
        try {
            IntPtr suite;
            int rc = N.sqlite3_prepare_v2(db,depart,-1,out st,out suite);
            if (rc != 0) {
                if (rc == 9 || annule) throw new ErreurSql(9,"Requête interrompue.",-1);
                int pos = N.PositionErreur(db);
                int position = -1;
                if (pos >= marge && pos - marge <= octets.Length - octetCorps)
                    position = corps + Encoding.UTF8.GetCharCount(octets,octetCorps,pos-marge);
                return ErreurPlan(sql,debut,out fin,rc,position);
            }
            int finOctets = (int)(suite.ToInt64()-zone.ToInt64()) - marge;
            finOctets = Math.Max(octetCorps,Math.Min(octets.Length,finOctets));
            fin = corps + Encoding.UTF8.GetCharCount(octets,octetCorps,finOctets-octetCorps);
            if (fin <= debut) fin = FinSql(sql,debut);
            var entree = EntreePlan(sql,debut,fin);
            if (st == IntPtr.Zero) {
                entree["sansPlan"] = "vide";
                return entree;
            }
            int n = N.sqlite3_column_count(st);
            string[] noms = new string[n];
            for (int k=0;k<n;k++) noms[k] = N.PtrToStr(N.sqlite3_column_name(st,k));
            var lignes = new List<object[]>();
            bool tronque = false;
            while (true) {
                VerifierAnnulation();
                int pas = N.sqlite3_step(st);
                if (pas == 101) break;
                if (pas != 100) {
                    if (pas == 9 || annule) throw new ErreurSql(9,"Requête interrompue.",-1);
                    int ignore;
                    var echec = ErreurPlan(sql,debut,out ignore,pas,-1);
                    echec["fin"] = fin;
                    return echec;
                }
                if (lignes.Count >= PlanRequete.LignesMax) { tronque = true; break; }
                object[] l = new object[n];
                for (int k=0;k<n;k++) l[k] = Colonne(st,k);
                lignes.Add(l);
            }
            if (lignes.Count == 0) {
                // BEGIN, COMMIT, CREATE TABLE, INSERT … VALUES : aucun accès à décrire.
                entree["sansPlan"] = "vide";
                return entree;
            }
            var plan = PlanRequete.Convertir(noms,lignes);
            entree["format"] = plan["format"];
            entree["lignes"] = plan["lignes"];
            if (tronque) entree["lignesTronquees"] = true;
            return entree;
        } finally {
            if (st != IntPtr.Zero) N.sqlite3_finalize(st);
        }
    }
}
}
