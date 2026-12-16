namespace PsSqlite {
using System;
using System.Collections;
using System.Runtime.InteropServices;

public sealed partial class Connexion {
    static class NatifJointures {
        [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
        internal static extern int sqlite3_stmt_readonly(IntPtr instruction);
        [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
        internal static extern IntPtr sqlite3_expanded_sql(IntPtr instruction);
        [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
        internal static extern void sqlite3_free(IntPtr adresse);
    }

    public static string CapacitesJointures() {
        using (var c = new Connexion(":memory:",false,true)) {
            return Json.Texte(new Hashtable {
                {"sqlite",N.PtrToStr(N.sqlite3_libversion())},
                {"right",c.SonderJointure("RIGHT",1,2)},
                {"full",c.SonderJointure("FULL",2,3)}
            });
        }
    }

    bool SonderJointure(string type, int nombre, int somme) {
        try {
            var ligne = Lire("WITH a(x) AS (VALUES(1)), b(x) AS (VALUES(2)) " +
                "SELECT count(*),sum(coalesce(a.x,b.x)) FROM a " + type + " JOIN b ON a.x=b.x")[0];
            return (long)ligne[0] == nombre && (long)ligne[1] == somme;
        } catch (ErreurSql) { return false; }
    }

    // Prépare une requête en lecture, éventuellement entourée de commentaires.
    IntPtr PreparerLectureJointures(string sql, object[] valeurs) {
        VerifierAnnulation();
        if (String.IsNullOrWhiteSpace(sql) || sql.IndexOf('\0') >= 0)
            throw new ArgumentException("SQL vide ou invalide.");
        IntPtr texte = N.Utf8(sql);
        IntPtr instruction = IntPtr.Zero;
        try {
            IntPtr suite = texte;
            while (Marshal.ReadByte(suite) != 0) {
                int debut = (int)(suite.ToInt64() - texte.ToInt64());
                IntPtr morceau;
                int code = N.sqlite3_prepare_v2(db,suite,-1,out morceau,out suite);
                if (morceau != IntPtr.Zero) {
                    if (instruction != IntPtr.Zero) {
                        N.sqlite3_finalize(morceau);
                        throw new ArgumentException("Une seule requête SQL est attendue.");
                    }
                    instruction = morceau;
                }
                Verifier(code,debut);
            }
            if (instruction == IntPtr.Zero || N.sqlite3_column_count(instruction) == 0 ||
                NatifJointures.sqlite3_stmt_readonly(instruction) == 0 || !CommenceParLectureJointures(sql))
                throw new ArgumentException("Une seule requête de lecture avec résultat est attendue.");

            valeurs = valeurs ?? new object[0];
            int nombre = N.sqlite3_bind_parameter_count(instruction);
            if (nombre != valeurs.Length)
                throw new ArgumentException("Le nombre de valeurs ne correspond pas aux paramètres SQL.");
            for (int i = 1; i <= nombre; i++) {
                string nom = N.PtrToStr(N.sqlite3_bind_parameter_name(instruction,i));
                if (nom != null && nom[0] != '?')
                    throw new ArgumentException("Utilisez des paramètres positionnels avec cette opération.");
                Verifier(Lier(instruction,i,valeurs[i-1]),0);
            }
            IntPtr resultat = instruction;
            instruction = IntPtr.Zero;
            return resultat;
        } finally {
            if (instruction != IntPtr.Zero) N.sqlite3_finalize(instruction);
            N.Free(texte);
        }
    }

    static bool CommenceParLectureJointures(string sql) {
        int position = 0;
        while (position < sql.Length) {
            char courant = sql[position];
            if (Char.IsWhiteSpace(courant) || courant == '\uFEFF' || courant == ';') { position++; continue; }
            if (position + 1 < sql.Length && courant == '-' && sql[position+1] == '-') {
                int fin = sql.IndexOf('\n',position+2);
                if (fin < 0) return false;
                position = fin+1;
                continue;
            }
            if (position + 1 < sql.Length && courant == '/' && sql[position+1] == '*') {
                int fin = sql.IndexOf("*/",position+2,StringComparison.Ordinal);
                if (fin < 0) return false;
                position = fin+2;
                continue;
            }
            int debut = position;
            while (position < sql.Length && Char.IsLetter(sql[position])) position++;
            string premier = sql.Substring(debut,position-debut).ToUpperInvariant();
            return premier == "SELECT" || premier == "WITH" || premier == "VALUES";
        }
        return false;
    }

    internal void VerifierRequeteJointures(string sql, object[] valeurs) {
        N.sqlite3_finalize(PreparerLectureJointures(sql,valeurs));
    }

    internal string CreerVueJointures(string nom, string sql, object[] valeurs) {
        if (LectureSeule) throw new InvalidOperationException("La base est en lecture seule.");
        if (String.IsNullOrWhiteSpace(nom) || nom.Length > 255 || nom.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Nom de vue vide, trop long ou réservé par SQLite.");
        foreach (char c in nom) {
            if (Char.IsControl(c)) throw new ArgumentException("Le nom de la vue contient un caractère de contrôle.");
        }

        // SQLite interdit les paramètres dans les vues. La DLL produit les littéraux
        // à partir des liaisons et tronque les chaînes qui contiennent NUL.
        foreach (object valeur in valeurs ?? new object[0]) {
            string chaine = valeur as string;
            if ((chaine != null && chaine.IndexOf('\0') >= 0) ||
                (valeur is double && (Double.IsNaN((double)valeur) || Double.IsInfinity((double)valeur))))
                throw new ArgumentException("Une valeur ne peut pas être représentée fidèlement dans une vue.");
        }
        IntPtr instruction = PreparerLectureJointures(sql,valeurs);
        string developpe;
        try {
            IntPtr adresse = NatifJointures.sqlite3_expanded_sql(instruction);
            if (adresse == IntPtr.Zero) throw new ArgumentException("Impossible de développer les paramètres de la vue.");
            try { developpe = N.PtrToStr(adresse); }
            finally { NatifJointures.sqlite3_free(adresse); }
        } finally { N.sqlite3_finalize(instruction); }

        string cible = "main." + Identifiant(nom);
        Lire("SAVEPOINT pssqlite_jointures_vue");
        try {
            Lire("CREATE VIEW " + cible + " AS " + developpe);
            Lire("SELECT * FROM " + cible + " LIMIT 0");
            Lire("RELEASE pssqlite_jointures_vue");
        } catch {
            bool etaitAnnule = annule;
            try {
                annule = false;
                Lire("ROLLBACK TO pssqlite_jointures_vue; RELEASE pssqlite_jointures_vue");
            } finally { annule = etaitAnnule; }
            throw;
        }
        return Json.Texte(new Hashtable {{"nom",nom}});
    }
}
}
