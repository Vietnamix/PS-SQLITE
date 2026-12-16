#requires -Version 5.1
# PS-SQLITE | Fichier produit par build\Assembler.ps1
param([ValidateRange(1,65535)][int]$Port=8780,
    [string]$Base,
    [switch]$LectureSeule,
    [switch]$NoBrowser,
    [ValidateRange(1,2147483647)][long]$TailleMaxTeleversement=67108864,
    [string]$DossierTemporaire,
    [switch]$MesurerDemarrage,
    [switch]$APropos,
    $FormatAPropos,
    [string]$ImportCsv,
    $Table,
    $Mode,
    $Separateur,
    $Encodage,
    [switch]$SansEntete,
    [switch]$VirguleDecimale,
    $SeparateurDecimal,
    $Conflit,
    [switch]$ViderAvant,
    [switch]$DatesFrancaises,
    [switch]$ChaineVide,
    [switch]$NormaliserNoms,
    [switch]$RetirerAccents,
    [switch]$StrictCsv,
    [switch]$AvecId,
    $ColonneCle,
    [switch]$RemplacerTable,
    $NomsCsv,
    $TypesCsv,
    $CorrespondanceCsv,
    $FichierRejets,
    [string]$Requete,
    $ExportCsv)
$ErrorActionPreference = "Stop"
if ($ExecutionContext.SessionState.LanguageMode -ne "FullLanguage") { throw "La compilation de PS-SQLITE nécessite le mode FullLanguage." }
$tempsInitialisation = [Diagnostics.Stopwatch]::StartNew()
$source = @'
// La DLL fournie par Windows est recherchée dans le répertoire système.
[assembly: System.Runtime.InteropServices.DefaultDllImportSearchPaths(
    System.Runtime.InteropServices.DllImportSearchPath.System32)]

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;

public sealed partial class Connexion {
    public static string Capacites(string powershell, bool lectureSeule, string dossier) {
        using (var c = new Connexion(":memory:",false,true)) {
            var cap = new Hashtable {
                {"sqlite",N.PtrToStr(N.sqlite3_libversion())},
                {"version",N.sqlite3_libversion_number()},
                {"powershell",powershell},{"lectureSeule",lectureSeule},{"dossier",dossier}
            };
            try {
                N.sqlite3_error_offset(c.db);
                cap["positionErreur"] = true;
            } catch (EntryPointNotFoundException) { cap["positionErreur"] = false; }
            foreach (string nom in new[]{"compile_options","function_list","module_list"}) {
                var liste = new SortedSet<string>(StringComparer.Ordinal);
                foreach (var r in c.Lire("PRAGMA "+nom)) liste.Add((string)r[0]);
                cap[nom]=liste;
            }
            return Json.Texte(cap);
        }
    }

    static string Identifiant(string nom) { return "\""+nom.Replace("\"","\"\"")+"\""; }

    public string Schema() {
        var objets = new List<Hashtable>();
        var tables = Lire("SELECT name,type FROM main.sqlite_master WHERE type IN ('table','view') "+
                          "AND name NOT GLOB 'sqlite_*' ORDER BY type,name COLLATE NOCASE");
        foreach (var t in tables) {
            var colonnes = new List<Hashtable>();
            var cles = new List<Hashtable>();
            var objet = new Hashtable {{"nom",t[0]},{"type",t[1]},{"colonnes",colonnes},{"cles",cles},{"nombre",null}};
            objets.Add(objet);
            string id = Identifiant((string)t[0]);
            try {
                var infos = Lire("PRAGMA main.table_xinfo("+id+")");
                if (infos.Count == 0) infos = Lire("PRAGMA main.table_info("+id+")");
                foreach (var r in infos) {
                    if (r.Length > 6 && (long)r[6] == 1) continue;
                    colonnes.Add(new Hashtable {{"nom",r[1]},{"type",r[2]},{"primaire",r[5]},{"obligatoire",r[3]}});
                }
                foreach (var r in Lire("PRAGMA main.foreign_key_list("+id+")"))
                    cles.Add(new Hashtable {{"id",r[0]},{"ordre",r[1]},{"table",r[2]},{"de",r[3]},{"vers",r[4]}});
                objet["nombre"] = Lire("SELECT count(*) FROM main."+id)[0][0];
            } catch (ErreurSql e) {
                if (e.Code == 9) throw;
                objet["erreur"] = e.Message;
            }
        }
        return Json.Texte(objets);
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public sealed class ErreurSql : Exception {
    public readonly int Code, Position;
    public ErreurSql(int code, string message, int position) : base(message) {
        Code = code;
        Position = position;
    }
}

public sealed partial class Connexion : IDisposable {
    IntPtr db;
    readonly object verrou = new object();
    readonly SqProgressCb progression;
    readonly SqAuthCb autoriser;
    volatile bool annule;
    public readonly bool LectureSeule;

    public Connexion(string chemin, bool lectureSeule, bool creer) {
        if (String.IsNullOrWhiteSpace(chemin) || chemin.Contains("\0") || (creer && lectureSeule))
            throw new ArgumentException("Chemin ou mode invalide.");
        IntPtr z = N.Utf8(chemin);
        try {
            // SQLITE_OPEN_URI, READONLY ou READWRITE, éventuellement CREATE.
            Verifier(N.sqlite3_open_v2(z, out db, 64 | (lectureSeule ? 1 : 2) | (creer ? 4 : 0), IntPtr.Zero),0);
            LectureSeule = N.sqlite3_db_readonly(db,IntPtr.Zero) == 1;
            Verifier(N.sqlite3_busy_timeout(db,5000),0);
            N.sqlite3_limit(db,0,16*1024*1024);
            progression = delegate { return annule ? 1 : 0; };
            N.sqlite3_progress_handler(db,1000,progression,IntPtr.Zero);
            // Interdire ATTACH (y compris VACUUM INTO) et les changements de protection.
            autoriser = delegate(IntPtr p, int action, IntPtr a, IntPtr b, IntPtr c, IntPtr d) {
                try {
                    if (action == 24 || action == 25) return 1;
                    if (action == 19 && b != IntPtr.Zero) {
                        string nom = N.PtrToStr(a).ToLowerInvariant();
                        if (nom == "writable_schema" || nom == "trusted_schema" || nom == "query_only"
                            || nom == "temp_store_directory" || nom == "data_store_directory") return 1;
                    }
                    return 0;
                } catch { return 1; } // Aucune exception ne doit franchir le rappel natif.
            };
            Lire("PRAGMA foreign_keys=ON; PRAGMA trusted_schema=OFF;" +
                (LectureSeule ? "PRAGMA query_only=ON;" : "") + "SELECT count(*) FROM main.sqlite_master;");
            Verifier(N.sqlite3_set_authorizer(db,autoriser,IntPtr.Zero),0);
        } catch { Dispose(); throw; }
        finally { N.Free(z); }
    }

    public void Dispose() {
        lock (verrou) {
            if (db != IntPtr.Zero) N.sqlite3_close_v2(db);
            db = IntPtr.Zero;
            GC.KeepAlive(autoriser);
            GC.KeepAlive(progression);
        }
    }

    internal void Reprendre() { annule = false; }
    public void Interrompre() {
        lock (verrou) {
            annule = true;
            if (db != IntPtr.Zero) N.sqlite3_interrupt(db);
        }
    }

    void Verifier(int rc, int debut) {
        if (rc == 0) return;
        int pos = -1;
        string message = db == IntPtr.Zero ? "Ouverture impossible." : N.PtrToStr(N.sqlite3_errmsg(db));
        if (db != IntPtr.Zero) {
            try { pos = N.sqlite3_error_offset(db); }
            catch (EntryPointNotFoundException) { }
        }
        if (rc == 9) message = "Requête interrompue.";
        throw new ErreurSql(rc,message,pos < 0 ? -1 : debut + pos);
    }

    static readonly IntPtr transient = new IntPtr(-1);
    static int Lier(IntPtr st, int i, object v) {
        if (v == null || v is DBNull) return N.sqlite3_bind_null(st,i);
        if (v is byte[]) {
            byte[] buf = (byte[])v;
            return N.sqlite3_bind_blob(st,i,buf.Length == 0 ? new byte[1] : buf,buf.Length,transient);
        }
        if (v is string) {
            byte[] buf = Encoding.UTF8.GetBytes((string)v + "\0");
            return N.sqlite3_bind_text(st,i,buf,buf.Length-1,transient);
        }
        if (v is double || v is decimal || v is float) return N.sqlite3_bind_double(st,i,Convert.ToDouble(v));
        if (v is long || v is int || v is short || v is byte || v is bool)
            return N.sqlite3_bind_int64(st,i,Convert.ToInt64(v));
        throw new ArgumentException("Type de paramètre non pris en charge.");
    }

    static object Colonne(IntPtr st,int i) {
        switch (N.sqlite3_column_type(st,i)) {
            case 1: return N.sqlite3_column_int64(st,i);
            case 2: return N.sqlite3_column_double(st,i);
            case 3: return N.Str(N.sqlite3_column_text(st,i),N.sqlite3_column_bytes(st,i));
            case 4:
                IntPtr p = N.sqlite3_column_blob(st,i);
                byte[] b = new byte[N.sqlite3_column_bytes(st,i)];
                if (b.Length > 0) Marshal.Copy(p,b,0,b.Length);
                return b;
            default: return null;
        }
    }

    // Le curseur et les pointeurs ne quittent jamais le thread propriétaire.
    void Parcourir(string sql, IDictionary noms, object[] valeurs, int plafond,
                   Action<IntPtr,int> debutJeu, Action<IntPtr,int> ligne) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        IntPtr z = N.Utf8(sql);
        try {
            IntPtr cur = z;
            int k = 0;
            while (Marshal.ReadByte(cur) != 0) {
                if (annule) throw new ErreurSql(9,"Requête interrompue.",-1);
                IntPtr st, suite;
                int debut = (int)(cur.ToInt64()-z.ToInt64());
                Verifier(N.sqlite3_prepare_v2(db,cur,-1,out st,out suite),debut);
                cur = suite;
                if (st == IntPtr.Zero) continue;
                try {
                    int n = N.sqlite3_bind_parameter_count(st);
                    for (int i=1;i<=n;i++) {
                        string nom = N.PtrToStr(N.sqlite3_bind_parameter_name(st,i));
                        object v;
                        if (nom != null && nom[0] != '?') {
                            if (noms == null || !noms.Contains(nom)) throw new ArgumentException("Paramètre manquant : "+nom);
                            v = noms[nom];
                        } else {
                            if (valeurs == null || k >= valeurs.Length) throw new ArgumentException("Paramètre positionnel manquant.");
                            v = valeurs[k++];
                        }
                        Verifier(Lier(st,i,v),debut);
                    }
                    int colonnes = N.sqlite3_column_count(st);
                    debutJeu(st,colonnes);
                    for (int j=0;j<plafond;j++) {
                        int rc = N.sqlite3_step(st);
                        if (rc == 101) break;
                        if (rc != 100) Verifier(rc,debut);
                        ligne(st,colonnes);
                    }
                } catch {
                    N.sqlite3_finalize(st);
                    throw;
                }
                // RETURNING peut encore signaler une erreur à la clôture au plafond.
                Verifier(N.sqlite3_finalize(st),debut);
            }
        } finally { N.Free(z); }
    }

    public List<object[]> Lire(string sql) {
        var lignes = new List<object[]>();
        Parcourir(sql,null,null,Int32.MaxValue,
            delegate { lignes.Clear(); },
            delegate(IntPtr st,int n) {
                object[] r = new object[n];
                for (int i=0;i<n;i++) r[i]=Colonne(st,i);
                lignes.Add(r);
            });
        return lignes;
    }

    public string Executer(string sql, IDictionary noms, object[] valeurs, int plafond) {
        if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
        var chrono = Stopwatch.StartNew();
        var b = new StringBuilder("{\"jeux\":[");
        int nombre = 0, jeux = 0;
        Action terminer = delegate {
            if (jeux > 0) b.Append("],\"nombre\":").Append(nombre).Append(",\"plafondAtteint\":")
                .Append(nombre == plafond ? "true}" : "false}");
        };
        Parcourir(sql,noms,valeurs,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
                terminer();
                if (jeux++ > 0) b.Append(',');
                nombre = 0;
                b.Append("{\"colonnes\":[");
                for (int i=0;i<n;i++) {
                    if (i>0) b.Append(',');
                    Json.Ajouter(b,N.PtrToStr(N.sqlite3_column_name(st,i)));
                }
                b.Append("],\"lignes\":[");
            },
            delegate(IntPtr st,int n) {
                if (nombre++ > 0) b.Append(',');
                b.Append('[');
                for (int i=0;i<n;i++) {
                    if (i>0) b.Append(',');
                    Json.Ajouter(b,Colonne(st,i));
                    if (b.Length > 32*1024*1024) throw new ArgumentException("Résultat trop volumineux. Réduisez le plafond.");
                }
                b.Append(']');
            });
        terminer();
        b.Append("],\"modifications\":").Append(N.sqlite3_changes(db)).Append(",\"dernierId\":");
        Json.Ajouter(b,N.sqlite3_last_insert_rowid(db));
        return b.Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }
}
}

namespace PsSqlite {
using System;

public sealed partial class Connexion {
    public Instruction Preparer(string sql) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0"))
            throw new ArgumentException("SQL vide ou invalide.");
        IntPtr z = N.Utf8(sql);
        IntPtr st = IntPtr.Zero;
        try {
            IntPtr suite;
            Verifier(N.sqlite3_prepare_v2(db,z,-1,out st,out suite),0);
            if (st == IntPtr.Zero || !String.IsNullOrWhiteSpace(N.PtrToStr(suite)))
                throw new ArgumentException("Une seule instruction SQL est attendue.");
            var instruction = new Instruction(this,st);
            st = IntPtr.Zero;
            return instruction;
        } finally {
            if (st != IntPtr.Zero) N.sqlite3_finalize(st);
            N.Free(z);
        }
    }

    public void VerifierAnnulation() {
        if (annule) throw new ErreurSql(9,"Requête interrompue.",-1);
    }

    public void AnnulerTransaction() {
        lock (verrou) {
            if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
            if (N.sqlite3_get_autocommit(db) != 0) return;
            bool etaitAnnule = annule;
            try {
                annule = false;
                Lire("ROLLBACK");
            } finally { annule = etaitAnnule; }
        }
    }

    public sealed class Instruction : IDisposable {
        readonly Connexion connexion;
        IntPtr st;
        bool ligne, terminee;

        internal Instruction(Connexion connexion, IntPtr st) {
            this.connexion = connexion;
            this.st = st;
        }

        void VerifierOuverte() {
            if (st == IntPtr.Zero || connexion.db == IntPtr.Zero)
                throw new ObjectDisposedException("Instruction");
        }

        public void Lier(int indice, object valeur) {
            VerifierOuverte();
            connexion.Verifier(Connexion.Lier(st,indice,valeur),0);
        }

        public bool Avancer() {
            VerifierOuverte();
            if (terminee) throw new InvalidOperationException("Réinitialisez l’instruction.");
            connexion.VerifierAnnulation();
            int rc = N.sqlite3_step(st);
            ligne = rc == 100;
            terminee = !ligne;
            if (rc != 101 && !ligne) connexion.Verifier(rc,0);
            return ligne;
        }

        public object LireColonne(int indice) {
            VerifierOuverte();
            if (!ligne) throw new InvalidOperationException("Aucune ligne courante.");
            if (indice < 0 || indice >= N.sqlite3_column_count(st))
                throw new ArgumentOutOfRangeException("indice");
            return Colonne(st,indice);
        }

        public void Reinitialiser() {
            VerifierOuverte();
            int reset = N.sqlite3_reset(st);
            int clear = N.sqlite3_clear_bindings(st);
            ligne = terminee = false;
            connexion.Verifier(reset != 0 ? reset : clear,0);
        }

        public void Dispose() {
            if (st == IntPtr.Zero) return;
            N.sqlite3_finalize(st);
            st = IntPtr.Zero;
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Globalization;
using System.Text;

// Un seul écrivain pour les métadonnées et les lignes, sans dépendance au moteur PowerShell.
public static class Json {
    public static string Texte(object valeur) {
        var b = new StringBuilder();
        Ajouter(b, valeur);
        return b.ToString();
    }

    static void Chaine(StringBuilder b, string s) {
        b.Append('"');
        foreach (char c in s) {
            if (c == '"' || c == '\\') b.Append('\\').Append(c);
            else if (c < 32 || Char.IsSurrogate(c)) b.Append("\\u").Append(((int)c).ToString("x4"));
            else b.Append(c);
        }
        b.Append('"');
    }

    internal static void Ajouter(StringBuilder b, object v) {
        if (v == null || v is DBNull) b.Append("null");
        else if (v is string) Chaine(b, (string)v);
        else if (v is bool) b.Append((bool)v ? "true" : "false");
        else if (v is byte[]) b.Append("{\"base64\":\"").Append(Convert.ToBase64String((byte[])v)).Append("\"}");
        else if (v is double) {
            double d = (double)v;
            string s = d.ToString("R", CultureInfo.InvariantCulture);
            if (Double.IsInfinity(d) || Double.IsNaN(d)) Chaine(b,s);
            else b.Append(s);
        } else if (v is long && ((long)v > 9007199254740991L || (long)v < -9007199254740991L)) {
            Chaine(b, ((long)v).ToString(CultureInfo.InvariantCulture));
        } else if (v is IDictionary) {
            b.Append('{');
            bool premier = true;
            foreach (DictionaryEntry p in (IDictionary)v) {
                if (!premier) b.Append(',');
                premier = false;
                Chaine(b, (string)p.Key);
                Ajouter(b.Append(':'), p.Value);
            }
            b.Append('}');
        } else if (v is IEnumerable) {
            b.Append('[');
            bool premier = true;
            foreach (object item in (IEnumerable)v) {
                if (!premier) b.Append(',');
                premier = false;
                Ajouter(b,item);
            }
            b.Append(']');
        } else if (v is int || v is long || v is decimal) b.Append(Convert.ToString(v,CultureInfo.InvariantCulture));
        else throw new ArgumentException("Type JSON inattendu : " + v.GetType());
    }
}
}

// Adapté de la sonde du projet. Les chaînes natives sont en UTF-8.
namespace PsSqlite {
using System;
using System.Text;
using System.Runtime.InteropServices;
[UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int SqProgressCb(IntPtr arg);
[UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int SqAuthCb(IntPtr arg, int action, IntPtr a, IntPtr b, IntPtr c, IntPtr d);
internal static class N {
    const string L = "winsqlite3.dll";
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_libversion();
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_libversion_number();
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_open_v2(IntPtr filename, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_close_v2(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_prepare_v2(IntPtr db, IntPtr sql, int nByte, out IntPtr stmt, out IntPtr tail);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_step(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_reset(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_clear_bindings(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_column_count(IntPtr stmt);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_name(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_text(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_column_type(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_decltype(IntPtr stmt, int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_errmsg(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_error_offset(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_limit(IntPtr db, int id, int val);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern void sqlite3_progress_handler(IntPtr db, int n, SqProgressCb cb, IntPtr arg);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern void sqlite3_interrupt(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_set_authorizer(IntPtr db, SqAuthCb cb, IntPtr arg);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_busy_timeout(IntPtr db,int ms);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_db_readonly(IntPtr db,IntPtr name);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_parameter_count(IntPtr st);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_bind_parameter_name(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_null(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_double(IntPtr st,int i,double d);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_int64(IntPtr st,int i,long n);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_text(IntPtr st,int i,byte[] buf,int n,IntPtr libre);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_bind_blob(IntPtr st,int i,byte[] buf,int n,IntPtr libre);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_column_int64(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern double sqlite3_column_double(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern IntPtr sqlite3_column_blob(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_column_bytes(IntPtr st,int i);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_get_autocommit(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_changes(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_last_insert_rowid(IntPtr db);
    public static IntPtr Utf8(string s)
    {
        if (s == null) return IntPtr.Zero;
        byte[] b = Encoding.UTF8.GetBytes(s);
        IntPtr p = Marshal.AllocHGlobal(b.Length + 1);
        Marshal.Copy(b, 0, p, b.Length);
        Marshal.WriteByte(p, b.Length, 0);
        return p;
    }
    public static void Free(IntPtr p) { if (p != IntPtr.Zero) Marshal.FreeHGlobal(p); }
    public static string Str(IntPtr p, int n)
    {
        if (p == IntPtr.Zero || n <= 0) return "";
        byte[] b = new byte[n];
        Marshal.Copy(p, b, 0, n);
        return Encoding.UTF8.GetString(b);
    }
    public static string PtrToStr(IntPtr p)
    {
        if (p == IntPtr.Zero) return null;
        int n = 0;
        while (Marshal.ReadByte(p, n) != 0) n++;
        return Str(p, n);
    }
}}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

public sealed partial class Session : IDisposable {
    readonly BlockingCollection<Action<Connexion>> file = new BlockingCollection<Action<Connexion>>();
    readonly Thread thread;
    readonly object verrou = new object();
    readonly object verrouDisposition = new object();
    Connexion courante;
    bool fermeture, disposee;
    public readonly string Id = Guid.NewGuid().ToString("N");
    public readonly string Chemin;
    public readonly bool LectureSeule;

    public Session(string chemin, bool lectureSeule, bool creer) {
        if (String.IsNullOrWhiteSpace(chemin) || (creer && lectureSeule))
            throw new ArgumentException("Chemin ou mode invalide.");
        Chemin = Path.GetFullPath(chemin);
        if (Chemin.StartsWith(@"\\") || Chemin.IndexOf(':',2) >= 0)
            throw new ArgumentException("Choisissez un chemin de fichier local.");
        var pret = new TaskCompletionSource<bool>();
        thread = new Thread(delegate() {
            try {
                // Réserver le nom sans écraser un fichier existant.
                if (creer) File.Open(Chemin,FileMode.CreateNew,FileAccess.Write).Dispose();
                using (var c = new Connexion(Chemin,lectureSeule,false)) {
                    if (creer) c.Lire("PRAGMA user_version=0");
                    pret.SetResult(c.LectureSeule);
                    foreach (var travail in file.GetConsumingEnumerable()) {
                        lock (verrou) {
                            c.Reprendre();
                            courante = c;
                            if (fermeture) c.Interrompre();
                        }
                        try { travail(c); }
                        finally { lock (verrou) courante = null; }
                    }
                }
            } catch (Exception e) { pret.TrySetException(e); }
        });
        thread.Name = "PS-SQLITE " + Id;
        thread.IsBackground = true;
        thread.Start();
        try { LectureSeule = pret.Task.GetAwaiter().GetResult(); }
        catch { Dispose(); throw; }
    }

    public Hashtable Info() {
        return new Hashtable {{"id",Id},{"chemin",Chemin},{"nom",Path.GetFileName(Chemin)},{"lectureSeule",LectureSeule}};
    }

    internal Task<string> Planifier(Func<Connexion,string> action) {
        var resultat = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously);
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            file.Add(delegate(Connexion c) {
                try {
                    c.VerifierAnnulation();
                    resultat.SetResult(action(c));
                }
                catch (Exception e) { resultat.SetException(e); }
            });
        }
        return resultat.Task;
    }

    public Task<string> Lancer(string sql, IDictionary noms, object[] valeurs, int plafond) {
        return Planifier(c => c.Executer(sql,noms,valeurs,plafond));
    }
    public string Executer(string sql, IDictionary noms, object[] valeurs, int plafond) {
        return Lancer(sql,noms,valeurs,plafond).GetAwaiter().GetResult();
    }
    public string Schema() { return Planifier(c => c.Schema()).GetAwaiter().GetResult(); }
    public bool Interrompre() {
        lock (verrou) {
            if (courante == null) return false;
            courante.Interrompre();
            return true;
        }
    }
    public void CommencerFermeture() {
        lock (verrou) {
            if (fermeture) return;
            fermeture = true;
            file.CompleteAdding();
            Interrompre();
        }
    }

    public void Dispose() {
        CommencerFermeture();
        lock (verrouDisposition) {
            if (disposee) return;
            thread.Join();
            file.Dispose();
            NettoyerTeleversements();
            disposee = true;
        }
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;

public sealed class CorpsTropGrand : IOException {
    public CorpsTropGrand() : base("Le téléversement dépasse la taille maximale.") { }
}

public sealed partial class Session {
    readonly HashSet<string> fichiersRecus = new HashSet<string>(StringComparer.Ordinal);
    readonly HashSet<FileStream> ecritures = new HashSet<FileStream>();
    readonly HashSet<FileStream> lectures = new HashSet<FileStream>();
    string dossierTeleversements;

    public Hashtable Televerser(Stream entree, long longueur, long limite, string racine) {
        if (longueur > limite) throw new CorpsTropGrand();
        string id = Guid.NewGuid().ToString("N");
        string chemin;
        FileStream sortie;
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            if (dossierTeleversements == null)
                dossierTeleversements = Directory.CreateDirectory(Path.Combine(racine,"ps-sqlite-" + Id)).FullName;
            chemin = Path.Combine(dossierTeleversements,id);
            sortie = new FileStream(chemin,FileMode.CreateNew,FileAccess.Write,FileShare.None);
            ecritures.Add(sortie);
        }
        bool termine = false;
        long taille = 0;
        try {
            byte[] bloc = new byte[65536];
            while (true) {
                int lus = entree.Read(bloc,0,(int)(Math.Min(bloc.Length-1L,limite-taille)+1));
                if (lus == 0) break;
                if (lus > limite-taille) throw new CorpsTropGrand();
                lock (verrou) {
                    if (fermeture) throw new InvalidOperationException("Session fermée.");
                    sortie.Write(bloc,0,lus);
                }
                taille += lus;
            }
            if (longueur >= 0 && longueur != taille) throw new IOException("Téléversement incomplet.");
            lock (verrou) {
                if (fermeture) throw new InvalidOperationException("Session fermée.");
                sortie.Dispose();
                fichiersRecus.Add(id);
                termine = true;
            }
            return new Hashtable {{"id",id},{"taille",taille}};
        } finally {
            lock (verrou) {
                if (ecritures.Remove(sortie)) {
                    sortie.Dispose();
                    if (!termine) File.Delete(chemin);
                }
            }
        }
    }

    public Stream OuvrirTeleversement(string id) {
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            if (!fichiersRecus.Contains(id)) throw new FileNotFoundException("Téléversement introuvable.");
            lectures.RemoveWhere(f => !f.CanRead);
            var lecture = File.Open(Path.Combine(dossierTeleversements,id),FileMode.Open,FileAccess.Read,FileShare.Read);
            lectures.Add(lecture);
            return lecture;
        }
    }

    void NettoyerTeleversements() {
        lock (verrou) {
            foreach (var sortie in ecritures) sortie.Dispose();
            ecritures.Clear();
            foreach (var entree in lectures) entree.Dispose();
            lectures.Clear();
            if (Directory.Exists(dossierTeleversements))
                Directory.Delete(dossierTeleversements,true);
        }
    }
}
}

namespace PsSqlite {
using System.Collections;

public static class APropos {
    public static string Info() {
        return Json.Texte(new Hashtable {{"produit","PS-SQLITE"},{"sqlite",N.PtrToStr(N.sqlite3_libversion())}});
    }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

internal sealed class OptionsImportCsv {
    public readonly string Encodage, Separateur, Table, Mode, Conflit;
    public readonly bool SansEntete, DatesFrancaises, ChaineVide, NormaliserNoms, RetirerAccents;
    public readonly bool Strict, AvecId, ViderAvant, RemplacerTable;
    public readonly bool VirguleDecimale;
    public readonly int ColonneCle;
    public readonly string[] Noms, Types, Correspondance;

    public OptionsImportCsv(IDictionary d) {
        Encodage = Choix(d, "encodage", "Auto", "UTF-8", "UTF-16", "UTF-16 LE", "UTF-16 BE", "Windows-1252");
        Separateur = LireSeparateur(Texte(d["separateur"]));
        Mode = Choix(d, "mode", "Creer", "Ajouter");
        Conflit = Choix(d, "conflit", "ToutImporter", "Arreter", "Ignorer", "Remplacer");
        Table = Texte(d["table"]);
        SansEntete = Bool(d, "sansEntete");
        DatesFrancaises = Bool(d, "datesFrancaises");
        ChaineVide = Bool(d, "chaineVide");
        RetirerAccents = Bool(d, "retirerAccents");
        NormaliserNoms = Bool(d, "normaliserNoms") || RetirerAccents;
        Strict = Bool(d, "strict");
        AvecId = Bool(d, "avecId");
        ViderAvant = Bool(d, "viderAvant");
        RemplacerTable = Bool(d, "remplacerTable");
        string decimalChoisi = Choix(d, "separateurDecimal", "", "Virgule", "Point", ",", ".");
        VirguleDecimale = decimalChoisi == ""
            ? d["virguleDecimale"] == null || Bool(d, "virguleDecimale")
            : decimalChoisi == "Virgule" || decimalChoisi == ",";
        if (d["colonneCle"] != null) {
            if (!(d["colonneCle"] is long || d["colonneCle"] is int))
                throw new ArgumentException("Indice entier attendu pour la clé primaire.");
            ColonneCle = Convert.ToInt32(d["colonneCle"]);
        }
        Noms = Liste(d["noms"]);
        Types = Liste(d["types"]);
        Correspondance = Liste(d["correspondance"]);
    }

    static string LireSeparateur(string choix) {
        if (String.IsNullOrEmpty(choix) || String.Equals(choix, "Auto", StringComparison.OrdinalIgnoreCase))
            return "Auto";
        if (String.Equals(choix, "Tabulation", StringComparison.OrdinalIgnoreCase)) return "\t";
        if (choix.Length == 1 && !"\0\r\n\"".Contains(choix) && !Char.IsSurrogate(choix[0])) return choix;
        throw new ArgumentException("Indiquez un seul caractère valide comme séparateur de champs.");
    }

    static string Texte(object valeur) {
        if (valeur != null && !(valeur is string)) throw new ArgumentException("Texte attendu dans les options CSV.");
        return (string)valeur;
    }

    static string Choix(IDictionary d, string cle, params string[] valeurs) {
        string choix = Texte(d[cle]);
        if (String.IsNullOrEmpty(choix)) return valeurs[0];
        foreach (string valeur in valeurs)
            if (String.Equals(choix, valeur, StringComparison.OrdinalIgnoreCase)) return valeur;
        throw new ArgumentException("Valeur CSV inconnue pour « " + cle + " ».");
    }

    static bool Bool(IDictionary d, string cle) {
        object valeur = d[cle];
        if (valeur == null) return false;
        if (!(valeur is bool)) throw new ArgumentException("Booléen attendu pour « " + cle + " ».");
        return (bool)valeur;
    }

    static string[] Liste(object valeur) {
        if (valeur == null) return null;
        var liste = valeur as IList;
        if (liste == null) throw new ArgumentException("Tableau attendu dans les options CSV.");
        return liste.Cast<object>().Select(Texte).ToArray();
    }
}

internal sealed class ApercuImportCsv {
    public readonly char Separateur;
    public readonly bool Virgule;
    public readonly string[] Entetes, Noms, Types;
    public readonly bool[] Alimentees;
    public bool Tronque { get; private set; }
    public readonly List<string[]> Lignes = new List<string[]>();
    public readonly List<Hashtable> Anomalies = new List<Hashtable>();
    public readonly List<Hashtable> NomsRepli = new List<Hashtable>();

    public ApercuImportCsv(SourceCsv source, OptionsImportCsv o, Action verifier) {
        Separateur = o.Separateur == "Auto" ? source.DetecterSeparateur(verifier) : o.Separateur[0];
        Virgule = o.VirguleDecimale;
        using (var csv = source.Lire(Separateur, verifier, false)) {
            if (!csv.Suivant()) throw new ArgumentException("Le fichier CSV est vide.");
            if (!o.SansEntete && csv.Erreur != null)
                throw new ArgumentException("En-tête CSV invalide : " + csv.Erreur);
            Entetes = csv.Champs.ToArray();
            if (o.SansEntete)
                for (int i = 0; i < Entetes.Length; i++) Entetes[i] = "Colonne " + (i + 1);
            var types = new int[Entetes.Length];
            Alimentees = new bool[Entetes.Length];
            int budget = 2 * 1024 * 1024;
            int cellules = 100000;
            for (int i = 0; i < 100 && (i == 0 && o.SansEntete || csv.Suivant()); i++) {
                string erreur = ErreurLigne(csv, Entetes.Length);
                if (erreur != null) Anomalies.Add(new Hashtable { {"ligne", csv.Numero}, {"motif", erreur} });
                else {
                    for (int j = 0; j < Entetes.Length; j++) {
                        string valeur = csv.Champs[j];
                        Alimentees[j] |= valeur.Length > 0;
                        types[j] = Math.Max(types[j], ValeurImportCsv.Type(valeur, Virgule, o.ChaineVide));
                    }
                }
                int afficher = Math.Min(csv.Champs.Count, cellules);
                var valeurs = new string[afficher];
                cellules -= afficher;
                Tronque |= afficher != csv.Champs.Count;
                for (int j = 0; j < afficher; j++) {
                    string valeur = csv.Champs[j];
                    int limite = Math.Min(1024, budget);
                    valeurs[j] = valeur.Length <= limite ? valeur : valeur.Substring(0, limite) + "…";
                    budget -= Math.Min(limite, valeur.Length);
                    Tronque |= valeur.Length > limite;
                }
                Lignes.Add(valeurs);
            }
            Noms = ProposerNoms(o);
            Types = types.Select(type => type == 1 ? "INTEGER" : type == 2 ? "REAL" : "TEXT").ToArray();
        }
    }

    string[] ProposerNoms(OptionsImportCsv o) {
        var noms = new string[Entetes.Length];
        var reserves = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < noms.Length; i++) {
            string nom = o.SansEntete ? "" : Entetes[i];
            if (o.NormaliserNoms) nom = Nom(nom, o.RetirerAccents);
            noms[i] = nom;
            if (nom.Length > 0 && !nom.Contains("\0")) reserves.Add(Connexion.CleNomCsv(nom));
        }

        var suffixes = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < noms.Length; i++) {
            string nom = noms[i];
            string motif;
            string repli;
            string cle = Connexion.CleNomCsv(nom);
            int suffixe;
            bool nomValide = nom.Length > 0 && !nom.Contains("\0");
            if (!nomValide) {
                motif = o.SansEntete ? "En-tête absent" : nom.Length == 0 ? "Nom vide" : "Nom invalide";
                repli = nom = "colonne_" + (i + 1);
                suffixe = 2;
            } else {
                if (!suffixes.TryGetValue(cle, out suffixe)) {
                    suffixes.Add(cle, 2);
                    continue;
                }
                motif = "Nom en double";
                repli = nom + "_" + suffixe++;
            }
            while (!reserves.Add(Connexion.CleNomCsv(repli))) repli = nom + "_" + suffixe++;
            if (nomValide) suffixes[cle] = suffixe;
            noms[i] = repli;
            NomsRepli.Add(new Hashtable { {"colonne", i + 1}, {"nom", repli}, {"motif", motif} });
        }
        return noms;
    }

    public static string ErreurLigne(LecteurCsv csv, int largeur) {
        if (csv.Erreur != null) return csv.Erreur;
        if (csv.Champs.Count == largeur) return null;
        return String.Format(CultureInfo.InvariantCulture, "{0} colonne(s) lue(s), {1} attendue(s).", csv.Champs.Count, largeur);
    }

    public static string SansAccents(string valeur) {
        var b = new StringBuilder();
        foreach (char c in valeur.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) b.Append(c);
        return b.ToString().Normalize(NormalizationForm.FormC);
    }

    public static string Nom(string valeur, bool retirerAccents) {
        if (retirerAccents) valeur = SansAccents(valeur);
        var b = new StringBuilder();
        foreach (char c in valeur.Trim()) b.Append(Char.IsLetterOrDigit(c) || c == '_' ? c : '_');
        return b.ToString();
    }

    public string JsonApercu(SourceCsv source, string nomFichier, OptionsImportCsv o) {
        string table = Nom(Path.GetFileNameWithoutExtension(nomFichier), o.RetirerAccents);
        if (String.IsNullOrEmpty(table) || table.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            table = "Import_CSV";
        return Json.Texte(new Hashtable {
            {"encodage", source.NomEncodage}, {"separateur", Separateur.ToString()}, {"taille", source.Taille},
            {"virguleDecimale", Virgule}, {"table", table}, {"entetes", Entetes}, {"noms", Noms}, {"nomsRepli", NomsRepli},
            {"types", Types}, {"lignes", Lignes}, {"anomalies", Anomalies}, {"tronque", Tronque}
        });
    }
}

internal static class ValeurImportCsv {
    static readonly CultureInfo Invariant = CultureInfo.InvariantCulture;
    static readonly NumberFormatInfo Francais = CultureInfo.GetCultureInfo("fr-FR").NumberFormat;

    static bool Reel(string texte, bool virgule, out double nombre) {
        return Double.TryParse(texte, NumberStyles.Float, virgule && texte.IndexOf(',') >= 0 ? Francais : Invariant.NumberFormat, out nombre)
            && !Double.IsNaN(nombre) && !Double.IsInfinity(nombre);
    }

    static bool ZeroInitial(string texte) {
        texte = texte.Trim();
        int i = texte.Length > 0 && (texte[0] == '-' || texte[0] == '+') ? 1 : 0;
        return texte.Length > i + 1 && texte[i] == '0' && texte[i + 1] >= '0' && texte[i + 1] <= '9';
    }

    public static int Type(string texte, bool virgule, bool chaineVide) {
        if (texte.Length == 0 && !chaineVide) return 0;
        if (ZeroInitial(texte)) return 3;
        long entier;
        if (Int64.TryParse(texte, NumberStyles.Integer, Invariant, out entier)) return 1;
        double reel;
        // Préserver les entiers trop grands au lieu de les convertir en flottants.
        if (texte.IndexOfAny(new[] { '.', ',', 'e', 'E' }) >= 0 && Reel(texte, virgule, out reel)) return 2;
        return 3;
    }

    public static bool Convertir(string texte, string type, bool virgule, OptionsImportCsv o, out object valeur) {
        valeur = texte;
        if (texte.Length == 0 && !o.ChaineVide) { valeur = null; return true; }
        DateTime date;
        if (o.DatesFrancaises && texte.Length == 10 && texte[2] == '/' && texte[5] == '/' &&
            DateTime.TryParseExact(texte, "dd/MM/yyyy", Invariant, DateTimeStyles.None, out date))
            valeur = date.ToString("yyyy-MM-dd", Invariant);
        if (type == "TEXT" || type == "ANY" || type == "LIBRE") return true;
        if (type == "BLOB") return false;
        long entier;
        if (type != "REAL" && Int64.TryParse(texte, NumberStyles.Integer, Invariant, out entier)) {
            valeur = entier;
            return true;
        }
        double reel;
        if ((type == "REAL" || type == "NUMERIC") && Reel(texte, virgule, out reel)) {
            valeur = reel;
            return true;
        }
        return type == "NUMERIC";
    }
}

internal sealed class DestinationImportCsv {
    public string Table, Creation, Insertion;
    public bool Remplacement;
    public string[] Noms, Types, Correspondance;
    public int[] Indices;
    public readonly List<string> Alertes = new List<string>();

    public string JsonPlan() {
        return Json.Texte(new Hashtable {
            {"table", Table}, {"creation", Creation}, {"remplacement", Remplacement},
            {"correspondance", Correspondance}, {"alertes", Alertes}
        });
    }
}

public sealed partial class Connexion {
    // SQLite compare les identifiants en ignorant la casse ASCII uniquement.
    internal static string CleNomCsv(string nom) {
        var b = new StringBuilder(nom.Length);
        foreach (char c in nom) b.Append(c >= 'A' && c <= 'Z' ? (char)(c + 'a' - 'A') : c);
        return b.ToString();
    }

    static string CiterCsv(string nom) {
        if (String.IsNullOrEmpty(nom) || nom.Contains("\0"))
            throw new ArgumentException("Nom de table ou de colonne vide ou invalide.");
        return "\"" + nom.Replace("\"", "\"\"") + "\"";
    }

    internal string TablesCsv() {
        List<object[]> tables = N.sqlite3_libversion_number() >= 3037000
            ? Lire("PRAGMA main.table_list").Where(r => (string)r[2] == "table" || (string)r[2] == "virtual").Select(r => new[] { r[1] }).ToList()
            : Lire("SELECT name FROM main.sqlite_master WHERE type='table'");
        return Json.Texte(tables.Select(r => (string)r[0])
            .Where(n => !n.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase)).OrderBy(n => n).ToArray());
    }

    internal DestinationImportCsv PlanCsv(ApercuImportCsv a, OptionsImportCsv o) {
        var p = new DestinationImportCsv { Table = o.Table };
        string cible = "main." + CiterCsv(o.Table);
        if (o.Table.StartsWith("sqlite_", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Ce nom de table est réservé à SQLite.");

        string nature = null;
        using (var rechercher = Preparer("SELECT type FROM main.sqlite_master WHERE name=? COLLATE NOCASE AND type IN ('table','view')")) {
            rechercher.Lier(1, o.Table);
            if (rechercher.Avancer()) nature = (string)rechercher.LireColonne(0);
        }
        if (o.Mode == "Creer") {
            if (nature == "view") throw new ArgumentException("Une vue utilise déjà ce nom.");
            p.Remplacement = nature != null;
            if (p.Remplacement) p.Alertes.Add("Une table utilise déjà ce nom.");
            PreparerCreationCsv(a, o, p, cible);
        } else {
            if (nature != "table") throw new ArgumentException("La table à remplir est introuvable.");
            PreparerAjoutCsv(a, o, p);
        }

        string tactique = o.Conflit == "Ignorer" ? "OR IGNORE " :
            o.Conflit == "Remplacer" ? "OR REPLACE " : "OR ABORT ";
        string insertion = "INSERT " + tactique + "INTO " + cible;
        p.Insertion = p.Noms.Length == 0 ? insertion + " DEFAULT VALUES" :
            insertion + " (" + String.Join(", ", p.Noms.Select(CiterCsv)) + ") VALUES (" +
            String.Join(", ", Enumerable.Repeat("?", p.Noms.Length)) + ")";
        return p;
    }

    static void PreparerCreationCsv(ApercuImportCsv a, OptionsImportCsv o, DestinationImportCsv p, string cible) {
        p.Noms = o.Noms ?? a.Noms;
        p.Types = o.Types ?? a.Types;
        p.Indices = Enumerable.Range(0, a.Entetes.Length).ToArray();
        if (p.Noms.Length != a.Entetes.Length || p.Types.Length != a.Entetes.Length)
            throw new ArgumentException("Donnez un nom et un type pour chaque colonne du CSV.");
        if (o.ColonneCle < 0 || o.ColonneCle > p.Noms.Length || o.AvecId && o.ColonneCle > 0)
            throw new ArgumentException("Le choix de clé primaire est invalide.");
        if (o.Strict && N.sqlite3_libversion_number() < 3037000)
            throw new ArgumentException("Les tables STRICT exigent SQLite 3.37 ou plus récent.");
        var definitions = new List<string>();
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        if (o.AvecId) {
            definitions.Add("\"id\" INTEGER PRIMARY KEY");
            utilises.Add("id");
        }
        for (int i = 0; i < p.Noms.Length; i++) {
            string cite = CiterCsv(p.Noms[i]);
            if (!utilises.Add(CleNomCsv(p.Noms[i]))) throw new ArgumentException("Nom de colonne utilisé plusieurs fois : " + p.Noms[i]);
            string type = p.Types[i];
            if (type != "INTEGER" && type != "REAL" && type != "TEXT" && type != "ANY")
                throw new ArgumentException("Type de création inconnu. Choisissez INTEGER, REAL, TEXT ou ANY.");
            if (!o.Strict && type == "ANY")
                throw new ArgumentException("Le type ANY est proposé pour les tables STRICT.");
            string cle = o.ColonneCle == i + 1 ? " NOT NULL PRIMARY KEY" : "";
            definitions.Add(cite + " " + type + cle);
        }
        p.Creation = "CREATE TABLE " + cible + " (\n  " + String.Join(",\n  ", definitions) + "\n)" + (o.Strict ? " STRICT" : "") + ";";
    }

    void PreparerAjoutCsv(ApercuImportCsv a, OptionsImportCsv o, DestinationImportCsv p) {
        string argument = "(" + CiterCsv(o.Table) + ")";
        bool strict = N.sqlite3_libversion_number() >= 3037000 &&
            Lire("PRAGMA main.table_list" + argument).Any(r => (long)r[5] != 0);
        var colonnes = Lire("PRAGMA main.table_xinfo" + argument);
        if (colonnes.Count == 0) colonnes = Lire("PRAGMA main.table_info" + argument);
        var ecrites = colonnes.Where(r => r.Length == 6 || (long)r[6] == 0).ToArray();
        p.Correspondance = o.Correspondance ?? CorrespondanceCsv(a.Entetes, ecrites);
        if (p.Correspondance.Length != a.Entetes.Length)
            throw new ArgumentException("Donnez une destination ou ignorez chaque colonne CSV.");
        var noms = new List<string>();
        var types = new List<string>();
        var indices = new List<int>();
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < p.Correspondance.Length; i++) {
            if (String.IsNullOrEmpty(p.Correspondance[i])) continue;
            string cle = CleNomCsv(p.Correspondance[i]);
            var col = ecrites.FirstOrDefault(r => CleNomCsv((string)r[1]) == cle);
            if (col == null) throw new ArgumentException("Colonne de destination non modifiable ou introuvable : " + p.Correspondance[i]);
            if (!utilises.Add(cle)) throw new ArgumentException("Une colonne de destination est associée plusieurs fois : " + col[1]);
            string type = AffiniteCsv((string)col[2], strict);
            string declare = (string)col[2];
            string propose = a.Types[i];
            bool incompatible = type == "BLOB" || type == "INTEGER" && propose != "INTEGER" ||
                (type == "REAL" || type == "NUMERIC") && propose == "TEXT";
            if (incompatible && a.Alimentees[i])
                p.Alertes.Add(a.Entetes[i] + " (" + propose + ") → " + col[1] + " (" + declare + "). Vérifiez les valeurs.");
            noms.Add((string)col[1]);
            types.Add(type);
            indices.Add(i);
        }
        foreach (var col in ecrites)
            if ((long)col[3] != 0 && col[4] == null && !utilises.Contains(CleNomCsv((string)col[1])))
                p.Alertes.Add("Aucune valeur ni valeur par défaut pour la colonne obligatoire « " + col[1] + " ».");
        p.Noms = noms.ToArray();
        p.Types = types.ToArray();
        p.Indices = indices.ToArray();
    }

    internal string ColonnesCsv(string table) {
        string argument = "(" + CiterCsv(table) + ")";
        var colonnes = Lire("PRAGMA main.table_xinfo" + argument);
        if (colonnes.Count == 0) colonnes = Lire("PRAGMA main.table_info" + argument);
        return Json.Texte(colonnes.Where(r => r.Length == 6 || (long)r[6] == 0)
            .Select(r => new Hashtable { {"nom", r[1]}, {"type", r[2]} }));
    }

    static string[] CorrespondanceCsv(string[] entetes, object[][] colonnes) {
        var resultat = new string[entetes.Length];
        var utilises = new HashSet<string>(StringComparer.Ordinal);
        var noms = colonnes.Select(r => (string)r[1]).ToDictionary(CleNomCsv, StringComparer.Ordinal);
        for (int i = 0; i < entetes.Length; i++) {
            string cle = CleNomCsv(entetes[i]);
            string nom;
            if (noms.TryGetValue(cle, out nom) && utilises.Add(cle)) resultat[i] = nom;
        }
        Func<string, string>[] normalisations = {
            s => s, ApercuImportCsv.SansAccents, s => ApercuImportCsv.Nom(s, true)
        };
        foreach (var normaliser in normalisations) {
            for (int i = 0; i < entetes.Length; i++) {
                if (resultat[i] != null) continue;
                string entete = entetes[i].Trim();
                string cle = normaliser(entete);
                var candidats = noms.Values.Where(n =>
                    String.Equals(normaliser(n), cle, StringComparison.OrdinalIgnoreCase)).ToArray();
                if (candidats.Length == 1 && utilises.Add(CleNomCsv(candidats[0]))) resultat[i] = candidats[0];
            }
        }
        return resultat;
    }

    static string AffiniteCsv(string type, bool strict) {
        type = type.ToUpperInvariant();
        if (strict) return type == "INT" ? "INTEGER" : type;
        if (type.Contains("INT")) return "INTEGER";
        if (type.Contains("CHAR") || type.Contains("CLOB") || type.Contains("TEXT")) return "TEXT";
        if (type == "" || type.Contains("BLOB")) return "LIBRE";
        if (type.Contains("REAL") || type.Contains("FLOA") || type.Contains("DOUB")) return "REAL";
        return "NUMERIC";
    }
}
}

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

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;

public sealed class TravailImportCsv {
    readonly object verrou = new object();
    readonly Stopwatch chrono = Stopwatch.StartNew();
    volatile bool annulation;
    string etat = "attente", erreur;
    bool valide;
    long lues, inserees, ignorees, rejetees, octets, taille;
    public readonly string Id = Guid.NewGuid().ToString("N");
    internal readonly string CheminRejets;

    internal TravailImportCsv(string dossier) {
        CheminRejets = Path.Combine(dossier, "rejets-j1-" + Id + ".csv");
    }

    internal void VerifierAnnulation() {
        if (annulation) throw new ErreurSql(9, "Import annulé.", -1);
    }

    public bool Annuler() {
        lock (verrou) {
            if (valide || Terminal(etat)) return false;
            annulation = true;
            return true;
        }
    }

    internal void Commencer(long taille) {
        lock (verrou) { this.taille = taille; etat = "analyse"; }
    }

    internal void Avancer(long lues, long inserees, long ignorees, long rejetees, long octets) {
        lock (verrou) {
            etat = "import";
            this.lues = lues;
            this.inserees = inserees;
            this.ignorees = ignorees;
            this.rejetees = rejetees;
            this.octets = Math.Min(octets, taille);
        }
    }

    internal void Valider(Action commit) {
        lock (verrou) {
            VerifierAnnulation();
            commit();
            valide = true;
        }
    }

    internal void Terminer(Exception probleme) {
        lock (verrou) {
            if (Terminal(etat)) return;
            chrono.Stop();
            if (valide) { etat = "termine"; octets = taille; }
            else {
                // Le bilan final compte uniquement les insertions validées.
                inserees = 0;
                erreur = probleme == null ? "Import interrompu." : probleme.Message;
                var sql = probleme as ErreurSql;
                etat = sql != null && sql.Code == 9 ? "annule" : "echec";
            }
        }
    }

    static bool Terminal(string valeur) {
        return valeur == "termine" || valeur == "annule" || valeur == "echec";
    }

    public Hashtable Bilan() {
        lock (verrou) return new Hashtable {
            {"travail", Id}, {"etat", etat}, {"lues", lues}, {"inserees", inserees}, {"ignorees", ignorees},
            {"rejetees", rejetees}, {"octets", octets}, {"taille", taille}, {"dureeMs", chrono.ElapsedMilliseconds},
            {"erreur", erreur}, {"rejets", Terminal(etat) && File.Exists(CheminRejets)}
        };
    }

    public Stream OuvrirRejets() {
        lock (verrou) {
            if (!Terminal(etat) || !File.Exists(CheminRejets)) return null;
            return File.Open(CheminRejets, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete);
        }
    }
}

public sealed partial class Session {
    readonly Dictionary<string, TravailImportCsv> travauxCsv = new Dictionary<string, TravailImportCsv>();
    Task<string> executionCsv;

    Stream OuvrirSourceCsv(string chemin, string televersement) {
        if (!String.IsNullOrEmpty(televersement)) {
            if (!String.IsNullOrEmpty(chemin)) throw new ArgumentException("Choisissez une seule source CSV.");
            return OuvrirTeleversement(televersement);
        }
        if (String.IsNullOrWhiteSpace(chemin)) throw new ArgumentException("Choisissez un fichier CSV.");
        chemin = Path.GetFullPath(chemin);
        if (chemin.Length < 3 || chemin[1] != ':' || chemin[2] != '\\' || chemin.IndexOf(':', 2) >= 0)
            throw new ArgumentException("Choisissez un chemin de fichier local.");
        return new FileStream(chemin, FileMode.Open, FileAccess.Read, FileShare.Read, 65536, FileOptions.SequentialScan);
    }

    public string ApercuCsv(string chemin, string televersement, string nom, IDictionary options) {
        var o = new OptionsImportCsv(options);
        return Planifier(c => {
            using (var flux = OuvrirSourceCsv(chemin, televersement)) {
                var source = new SourceCsv(flux, o.Encodage, c.VerifierAnnulation);
                var a = new ApercuImportCsv(source, o, c.VerifierAnnulation);
                return a.JsonApercu(source, !String.IsNullOrEmpty(chemin) ? chemin : String.IsNullOrEmpty(nom) ? "import.csv" : nom, o);
            }
        }).GetAwaiter().GetResult();
    }

    public string DestinationsCsv() { return Planifier(c => c.TablesCsv()).GetAwaiter().GetResult(); }
    public string ColonnesDestinationCsv(string table) { return Planifier(c => c.ColonnesCsv(table)).GetAwaiter().GetResult(); }

    public string PlanImportCsv(string chemin, string televersement, IDictionary options) {
        var o = new OptionsImportCsv(options);
        return Planifier(c => {
            using (var flux = OuvrirSourceCsv(chemin, televersement)) {
                var source = new SourceCsv(flux, o.Encodage, c.VerifierAnnulation);
                var a = new ApercuImportCsv(source, o, c.VerifierAnnulation);
                return c.PlanCsv(a, o).JsonPlan();
            }
        }).GetAwaiter().GetResult();
    }

    public TravailImportCsv DemarrerImportCsv(string chemin, string televersement, IDictionary options, string racine) {
        var o = new OptionsImportCsv(options);
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            if (LectureSeule) throw new InvalidOperationException("L’import exige une base ouverte en écriture.");
            if (executionCsv != null && !executionCsv.IsCompleted)
                throw new InvalidOperationException("Un import CSV est déjà en cours dans cette session.");
            if (dossierTeleversements == null)
                dossierTeleversements = Directory.CreateDirectory(Path.Combine(racine, "ps-sqlite-" + Id)).FullName;
            var travail = new TravailImportCsv(dossierTeleversements);
            travauxCsv.Add(travail.Id, travail);
            executionCsv = Planifier(c => {
                Action verifier = delegate { c.VerifierAnnulation(); travail.VerifierAnnulation(); };
                try {
                    verifier();
                    using (var flux = OuvrirSourceCsv(chemin, televersement)) {
                        travail.Commencer(flux.Length);
                        var source = new SourceCsv(flux, o.Encodage, verifier);
                        var a = new ApercuImportCsv(source, o, verifier);
                        c.ImporterCsv(source, a, o, travail, verifier);
                    }
                    travail.Terminer(null);
                } catch (Exception e) { travail.Terminer(e); }
                return "";
            });
            // Le socle peut annuler le travail avant même de lancer le rappel.
            executionCsv.ContinueWith(t => travail.Terminer(t.Exception.GetBaseException()),
                TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously);
            return travail;
        }
    }

    public TravailImportCsv TrouverImportCsv(string id) {
        if (String.IsNullOrEmpty(id)) return null;
        lock (verrou) {
            TravailImportCsv travail;
            return travauxCsv.TryGetValue(id, out travail) ? travail : null;
        }
    }
}

public sealed partial class Connexion {
    const int SQLITE_DBSTATUS_DEFERRED_FKS = 10;

    [DllImport("winsqlite3.dll", CallingConvention = CallingConvention.StdCall)]
    static extern int sqlite3_db_status(IntPtr db, int operation, out int courant, out int maximum, int reinitialiser);

    bool ClesEtrangeresEnAttenteCsv() {
        int courant, maximum;
        Verifier(sqlite3_db_status(db, SQLITE_DBSTATUS_DEFERRED_FKS, out courant, out maximum, 0), 0);
        return courant != 0;
    }

    static void ExecuterCommandeLigneCsv(Instruction commande) {
        commande.Avancer();
        commande.Reinitialiser();
    }

    internal void ImporterCsv(SourceCsv source, ApercuImportCsv a, OptionsImportCsv o,
                              TravailImportCsv travail, Action verifier) {
        if (N.sqlite3_get_autocommit(db) == 0)
            throw new InvalidOperationException("Terminez la transaction ouverte avant d’importer.");
        long lues = 0, inserees = 0, ignorees = 0, rejetees = 0;
        bool toutImporter = o.Conflit == "ToutImporter";
        bool isolerLigne = toutImporter && o.Mode == "Ajouter";
        StreamWriter rejets = null;
        Lire("BEGIN IMMEDIATE");
        try {
            verifier();
            var plan = PlanCsv(a, o);
            string cible = "main." + CiterCsv(o.Table);
            if (o.Mode == "Creer") {
                if (plan.Remplacement) {
                    if (!o.RemplacerTable) throw new ArgumentException("Confirmez le remplacement de la table existante.");
                    Lire("DROP TABLE " + cible);
                }
                Lire(plan.Creation);
            } else if (o.ViderAvant) Lire("DELETE FROM " + cible);

            // Partir sans violation différée pour pouvoir attribuer la suivante à une ligne.
            if (isolerLigne && ClesEtrangeresEnAttenteCsv())
                throw new InvalidDataException("Le vidage de la table enfreint une contrainte de clé étrangère différée.");

            using (var csv = source.Lire(a.Separateur, verifier, true))
            using (var insert = Preparer(plan.Insertion))
            using (var isoler = isolerLigne ? Preparer("SAVEPOINT ligne_csv") : null)
            using (var liberer = isolerLigne ? Preparer("RELEASE ligne_csv") : null) {
                int cleCsv = o.Mode == "Creer" ? o.ColonneCle - 1 : -1;
                if (!o.SansEntete) csv.Suivant();
                while (csv.Suivant()) {
                    lues++;
                    string motif = ApercuImportCsv.ErreurLigne(csv, a.Entetes.Length);
                    ErreurSql contrainte = null;
                    if (motif == null) {
                        bool pointOuvert = false;
                        int changements = 0;
                        try {
                            for (int i = 0; i < plan.Indices.Length; i++) {
                                object valeur;
                                if (!ValeurImportCsv.Convertir(csv.Champs[plan.Indices[i]], plan.Types[i], a.Virgule, o, out valeur)) {
                                    motif = "Valeur incompatible avec " + plan.Types[i] + " dans « " + plan.Noms[i] + " ».";
                                    break;
                                }
                                if (i == cleCsv && valeur == null) {
                                    motif = "Valeur manquante pour la clé primaire « " + plan.Noms[i] + " ».";
                                    break;
                                }
                                insert.Lier(i + 1, valeur);
                            }
                            if (motif == null) {
                                verifier();
                                if (isolerLigne) {
                                    ExecuterCommandeLigneCsv(isoler);
                                    pointOuvert = true;
                                }
                                insert.Avancer();
                                changements = N.sqlite3_changes(db);
                                if (isolerLigne && ClesEtrangeresEnAttenteCsv())
                                    motif = "Contrainte SQLite : clé étrangère différée.";
                            }
                        } catch (ErreurSql e) {
                            if ((e.Code & 255) != 19) throw;
                            contrainte = e;
                            motif = "Contrainte SQLite : " + e.Message;
                        }
                        try { insert.Reinitialiser(); }
                        catch (ErreurSql e) {
                            if (contrainte == null || e.Code != contrainte.Code) throw;
                        }
                        if (pointOuvert && N.sqlite3_get_autocommit(db) == 0) {
                            // Un déclencheur avec RAISE(FAIL) peut laisser des écritures partielles.
                            if (motif != null) Lire("ROLLBACK TO ligne_csv");
                            ExecuterCommandeLigneCsv(liberer);
                        }
                        if (motif == null) {
                            if (changements == 0) ignorees++;
                            else inserees++;
                        }
                    }
                    if (motif != null) {
                        rejetees++;
                        if (rejets == null) {
                            rejets = new StreamWriter(new FileStream(travail.CheminRejets, FileMode.CreateNew, FileAccess.Write, FileShare.None),
                                new UTF8Encoding(true), 65536);
                            rejets.WriteLine("ligne;motif;contenu");
                        }
                        rejets.Write(csv.Numero.ToString(CultureInfo.InvariantCulture));
                        rejets.Write(';');
                        EcrireChampRejet(rejets, motif);
                        rejets.Write(';');
                        EcrireChampRejet(rejets, csv.ContenuBrut);
                        rejets.WriteLine();
                        if (o.Conflit == "Arreter" || (!toutImporter && contrainte != null) || N.sqlite3_get_autocommit(db) != 0)
                            throw new InvalidDataException("Ligne " + csv.Numero + " : " + motif);
                    }
                    if ((lues & 127) == 0) travail.Avancer(lues, inserees, ignorees, rejetees, source.Position);
                }
            }

            // Signaler aussi les erreurs d’écriture du fichier de rejets avant validation.
            if (rejets != null) { rejets.Dispose(); rejets = null; }
            verifier();
            travail.Valider(() => Lire("COMMIT"));
        } catch {
            AnnulerTransaction();
            throw;
        } finally {
            travail.Avancer(lues, inserees, ignorees, rejetees, source.Position);
            if (rejets != null) rejets.Dispose();
        }
    }

    static void EcrireChampRejet(TextWriter sortie, string valeur) {
        sortie.Write('"');
        sortie.Write(valeur.Replace("\"", "\"\""));
        sortie.Write('"');
    }
}
}

namespace PsSqlite {
using System;
using System.Collections.Generic;
using System.IO;

public sealed partial class Session {
    sealed class TicketJointures {
        internal readonly DateTime Expiration = DateTime.UtcNow.AddMinutes(2);
        internal readonly ExportCsvJointures Export;
        internal TicketJointures(ExportCsvJointures export) { Export = export; }
    }

    readonly Dictionary<string,TicketJointures> ticketsJointures = new Dictionary<string,TicketJointures>();

    public string PreparerExportJointures(string sql, object[] valeurs, string separateur, bool bom, string encodage) {
        var export = new ExportCsvJointures(sql,valeurs,separateur,bom,encodage);
        Planifier(c => { export.Verifier(c); return null; }).GetAwaiter().GetResult();

        lock (ticketsJointures) {
            DateTime maintenant = DateTime.UtcNow;
            var expires = new List<string>();
            foreach (var entree in ticketsJointures)
                if (entree.Value.Expiration <= maintenant) expires.Add(entree.Key);
            foreach (string cle in expires) ticketsJointures.Remove(cle);
            if (ticketsJointures.Count >= 16)
                throw new InvalidOperationException("Trop de téléchargements en attente.");
            string ticket = Guid.NewGuid().ToString("N");
            ticketsJointures.Add(ticket,new TicketJointures(export));
            return ticket;
        }
    }

    public ExportCsvJointures RetirerExportJointures(string ticket) {
        lock (ticketsJointures) {
            TicketJointures entree;
            if (ticket == null || !ticketsJointures.TryGetValue(ticket,out entree)) return null;
            ticketsJointures.Remove(ticket);
            return entree.Expiration > DateTime.UtcNow ? entree.Export : null;
        }
    }

    public void EcrireExportJointures(ExportCsvJointures export, Stream destination) {
        Planifier(c => export.Ecrire(c,destination)).GetAwaiter().GetResult();
    }

    public void ExporterJointures(string sql, object[] valeurs, string separateur, bool bom, Stream destination) {
        EcrireExportJointures(new ExportCsvJointures(sql,valeurs,separateur,bom),destination);
    }

    public string ApercuJointures(string sql, object[] valeurs, int plafond) {
        return Planifier(c => {
            c.VerifierRequeteJointures(sql,valeurs);
            return c.Executer(sql,null,valeurs,plafond);
        }).GetAwaiter().GetResult();
    }

    public string EnregistrerVueJointures(string nom, string sql, object[] valeurs) {
        return Planifier(c => c.CreerVueJointures(nom,sql,valeurs)).GetAwaiter().GetResult();
    }
}
}
'@
$chrono = [Diagnostics.Stopwatch]::StartNew()
if (-not ("PsSqlite.Session" -as [type])) {
    Add-Type -TypeDefinition $source
    Write-Host "Compilation Add-Type en $($chrono.ElapsedMilliseconds) ms"
}
if ($MesurerDemarrage) { Write-Host "Compilation et chargement : $($chrono.ElapsedMilliseconds) ms" }
$modesActifs = @(
    if ($APropos) { "APropos" }
    if ($PSBoundParameters.ContainsKey("ImportCsv")) { "ImportCsv" }
    if ($PSBoundParameters.ContainsKey("Requete")) { "Requete" }
)
if ($modesActifs.Count -gt 1) { throw "Choisissez un seul mode en ligne de commande." }
$modeActif = if ($modesActifs.Count -eq 1) { $modesActifs[0] }
$optionsModule = @{}
if ($PSBoundParameters.ContainsKey("FormatAPropos")) {
    if ($modeActif -notin @("APropos")) { throw "Le paramètre -FormatAPropos exige un mode compatible." }
    $optionsModule["FormatAPropos"] = $FormatAPropos
}
if ($PSBoundParameters.ContainsKey("Table")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Table exige un mode compatible." }
    $optionsModule["Table"] = $Table
}
if ($PSBoundParameters.ContainsKey("Mode")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Mode exige un mode compatible." }
    $optionsModule["Mode"] = $Mode
}
if ($PSBoundParameters.ContainsKey("Separateur")) {
    if ($modeActif -notin @("ImportCsv","Requete")) { throw "Le paramètre -Separateur exige un mode compatible." }
    $optionsModule["Separateur"] = $Separateur
}
if ($PSBoundParameters.ContainsKey("Encodage")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Encodage exige un mode compatible." }
    $optionsModule["Encodage"] = $Encodage
}
if ($PSBoundParameters.ContainsKey("SansEntete")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -SansEntete exige un mode compatible." }
    $optionsModule["SansEntete"] = $SansEntete
}
if ($PSBoundParameters.ContainsKey("VirguleDecimale")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -VirguleDecimale exige un mode compatible." }
    $optionsModule["VirguleDecimale"] = $VirguleDecimale
}
if ($PSBoundParameters.ContainsKey("SeparateurDecimal")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -SeparateurDecimal exige un mode compatible." }
    $optionsModule["SeparateurDecimal"] = $SeparateurDecimal
}
if ($PSBoundParameters.ContainsKey("Conflit")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -Conflit exige un mode compatible." }
    $optionsModule["Conflit"] = $Conflit
}
if ($PSBoundParameters.ContainsKey("ViderAvant")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -ViderAvant exige un mode compatible." }
    $optionsModule["ViderAvant"] = $ViderAvant
}
if ($PSBoundParameters.ContainsKey("DatesFrancaises")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -DatesFrancaises exige un mode compatible." }
    $optionsModule["DatesFrancaises"] = $DatesFrancaises
}
if ($PSBoundParameters.ContainsKey("ChaineVide")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -ChaineVide exige un mode compatible." }
    $optionsModule["ChaineVide"] = $ChaineVide
}
if ($PSBoundParameters.ContainsKey("NormaliserNoms")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -NormaliserNoms exige un mode compatible." }
    $optionsModule["NormaliserNoms"] = $NormaliserNoms
}
if ($PSBoundParameters.ContainsKey("RetirerAccents")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -RetirerAccents exige un mode compatible." }
    $optionsModule["RetirerAccents"] = $RetirerAccents
}
if ($PSBoundParameters.ContainsKey("StrictCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -StrictCsv exige un mode compatible." }
    $optionsModule["StrictCsv"] = $StrictCsv
}
if ($PSBoundParameters.ContainsKey("AvecId")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -AvecId exige un mode compatible." }
    $optionsModule["AvecId"] = $AvecId
}
if ($PSBoundParameters.ContainsKey("ColonneCle")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -ColonneCle exige un mode compatible." }
    $optionsModule["ColonneCle"] = $ColonneCle
}
if ($PSBoundParameters.ContainsKey("RemplacerTable")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -RemplacerTable exige un mode compatible." }
    $optionsModule["RemplacerTable"] = $RemplacerTable
}
if ($PSBoundParameters.ContainsKey("NomsCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -NomsCsv exige un mode compatible." }
    $optionsModule["NomsCsv"] = $NomsCsv
}
if ($PSBoundParameters.ContainsKey("TypesCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -TypesCsv exige un mode compatible." }
    $optionsModule["TypesCsv"] = $TypesCsv
}
if ($PSBoundParameters.ContainsKey("CorrespondanceCsv")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -CorrespondanceCsv exige un mode compatible." }
    $optionsModule["CorrespondanceCsv"] = $CorrespondanceCsv
}
if ($PSBoundParameters.ContainsKey("FichierRejets")) {
    if ($modeActif -notin @("ImportCsv")) { throw "Le paramètre -FichierRejets exige un mode compatible." }
    $optionsModule["FichierRejets"] = $FichierRejets
}
if ($PSBoundParameters.ContainsKey("ExportCsv")) {
    if ($modeActif -notin @("Requete")) { throw "Le paramètre -ExportCsv exige un mode compatible." }
    $optionsModule["ExportCsv"] = $ExportCsv
}
if ($modeActif -eq "APropos") {
    $optionsModule["APropos"] = $APropos
    & {
param([switch]$APropos,[ValidateSet('Texte','Json')][string]$FormatAPropos='Texte')
if ($FormatAPropos -eq 'Json') { [PsSqlite.APropos]::Info() }
else { 'PS-SQLITE | SQLite '+([PsSqlite.APropos]::Info() | ConvertFrom-Json).sqlite }

    } @optionsModule
    return
}
if ($modeActif -eq "ImportCsv") {
    $optionsModule["ImportCsv"] = $ImportCsv
    & {
param(
    [string]$ImportCsv,
    [string]$Table,
    [ValidateSet('Creer','Ajouter')][string]$Mode='Creer',
    [string]$Separateur='Auto',
    [string]$Encodage='Auto',
    [switch]$SansEntete,
    [switch]$VirguleDecimale,
    [ValidateSet('Virgule','Point',',','.')][string]$SeparateurDecimal,
    [ValidateSet('ToutImporter','Arreter','Ignorer','Remplacer')][string]$Conflit='ToutImporter',
    [switch]$ViderAvant,
    [switch]$DatesFrancaises,
    [switch]$ChaineVide,
    [switch]$NormaliserNoms,
    [switch]$RetirerAccents,
    [switch]$StrictCsv,
    [switch]$AvecId,
    [ValidateRange(1,32766)][int]$ColonneCle,
    [switch]$RemplacerTable,
    [string]$NomsCsv,
    [string]$TypesCsv,
    [string]$CorrespondanceCsv,
    [string]$FichierRejets
)
if ($ImportCsv -eq '?') {
    @'
Import CSV
    -Base <base.sqlite> -ImportCsv <fichier.csv> -Table <nom> [-Mode Creer|Ajouter]

    -Separateur <Auto|;|,|Tabulation|barre verticale|autre caractère>
        Détection automatique par défaut. Entourez de guillemets le caractère donné.
    -SeparateurDecimal <Virgule|Point>
        Virgule par défaut, le point reste accepté. Point accepte uniquement le point.
        Si la virgule sépare aussi les champs, écrivez par exemple "12,34".
        -VirguleDecimale et -VirguleDecimale:$false sont aussi acceptés.
    -SansEntete
        Nomme les colonnes colonne_1, colonne_2, etc.
    -NormaliserNoms
        Normalise les noms de colonnes à créer. Par défaut, les noms de l’en-tête sont conservés.
        -RetirerAccents normalise les noms et retire leurs accents.
    -Conflit <ToutImporter|Arreter|Ignorer|Remplacer>
        ToutImporter conserve les doublons acceptés par la table et poursuit après un rejet.
        Arreter annule tout au premier rejet. Ignorer et Remplacer utilisent les politiques de SQLite.
    -FichierRejets <chemin.csv>
        Enregistre les lignes rejetées dans un nouveau fichier.

    Autres options : -Encodage, -DatesFrancaises, -ChaineVide, -StrictCsv, -AvecId,
    -ColonneCle, -RemplacerTable, -ViderAvant, -NomsCsv, -TypesCsv, -CorrespondanceCsv.
'@
    return
}
if ([string]::IsNullOrWhiteSpace($Base) -or [string]::IsNullOrWhiteSpace($ImportCsv) -or
    [string]::IsNullOrWhiteSpace($Table)) {
    throw "Indiquez -Base, -ImportCsv et -Table. Pour l’aide, utilisez -ImportCsv '?'."
}
if ($LectureSeule) { throw "L’import exige une base ouverte en écriture." }

$options = @{
    table=$Table; mode=$Mode; separateur=$Separateur; encodage=$Encodage
    sansEntete=[bool]$SansEntete; conflit=$Conflit; viderAvant=[bool]$ViderAvant
    datesFrancaises=[bool]$DatesFrancaises; chaineVide=[bool]$ChaineVide
    normaliserNoms=[bool]$NormaliserNoms; retirerAccents=[bool]$RetirerAccents; strict=[bool]$StrictCsv
    avecId=[bool]$AvecId; colonneCle=$ColonneCle; remplacerTable=[bool]$RemplacerTable
}
if ($PSBoundParameters.ContainsKey('VirguleDecimale')) { $options.virguleDecimale = [bool]$VirguleDecimale }
if ($PSBoundParameters.ContainsKey('SeparateurDecimal')) { $options.separateurDecimal = $SeparateurDecimal }
foreach ($paire in @{ noms=$NomsCsv; types=$TypesCsv; correspondance=$CorrespondanceCsv }.GetEnumerator()) {
    if (!$paire.Value) { continue }
    # Envelopper le tableau pour conserver un tableau vide ou à un seul élément en PowerShell 5.1.
    $lu = ConvertFrom-Json ('{"liste":' + $paire.Value + '}')
    if ($lu.liste -isnot [array]) { throw 'Attendu : un tableau JSON de chaînes ou de valeurs nulles.' }
    $options[$paire.Key] = $lu.liste
}
$baseLocale = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
$sourceLocale = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ImportCsv)
$racineRejets = if ($DossierTemporaire) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DossierTemporaire)
} else { [IO.Path]::GetTempPath() }
$sessionCsv = [PsSqlite.Session]::new($baseLocale,$false,$false)
try {
    $destinationRejets = if ($FichierRejets) {
        $cheminRejets = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FichierRejets)
        if (![IO.Directory]::Exists([IO.Path]::GetDirectoryName($cheminRejets))) { throw 'Dossier des rejets introuvable.' }
        if ([IO.File]::Exists($cheminRejets) -or [IO.Directory]::Exists($cheminRejets)) { throw 'Le chemin des rejets existe déjà.' }
        $cheminRejets
    }
    $travail = $sessionCsv.DemarrerImportCsv($sourceLocale,$null,$options,$racineRejets)
    do {
        $bilan = $travail.Bilan()
        if ($bilan.etat -in 'attente','analyse','import') { Start-Sleep -Milliseconds 100 }
    } while ($bilan.etat -in 'attente','analyse','import')
    'Import CSV | Lues : {0} | Insérées : {1} | Ignorées : {2} | Rejetées : {3} | Durée : {4} ms' -f
        $bilan.lues,$bilan.inserees,$bilan.ignorees,$bilan.rejetees,$bilan.dureeMs
    if ($destinationRejets -and $bilan.rejets) {
        $lireRejets = $travail.OuvrirRejets()
        try {
            $ecrireRejets = [IO.File]::Open($destinationRejets,[IO.FileMode]::CreateNew)
            try { $lireRejets.CopyTo($ecrireRejets) } finally { $ecrireRejets.Dispose() }
        } finally { $lireRejets.Dispose() }
        "Rejets enregistrés dans $destinationRejets"
    }
    if ($bilan.etat -ne 'termine') { throw $bilan.erreur }
} finally { $sessionCsv.Dispose() }

    } @optionsModule
    return
}
if ($modeActif -eq "Requete") {
    $optionsModule["Requete"] = $Requete
    & {
param([string]$Requete,[string]$ExportCsv,[string]$Separateur=';')

if ([string]::IsNullOrWhiteSpace($Base) -or [string]::IsNullOrWhiteSpace($Requete)) {
    throw 'Indiquez -Base et -Requete.'
}
$cheminBase = (Resolve-Path -LiteralPath $Base).ProviderPath
$cheminSql = (Resolve-Path -LiteralPath $Requete).ProviderPath
$sql = [IO.File]::ReadAllText($cheminSql)
$valeurs = [object[]]@()
$entete = [regex]::Match($sql,'\A-- PS-SQLITE J2 ([^\r\n]*)(?:\r\n|\n|\r|\z)')
if ($entete.Success) {
    $optionsJson = @{}
    if ($PSVersionTable.PSVersion -ge [version]'7.5') { $optionsJson.DateKind = 'String' }
    $metadonnees = ConvertFrom-Json -InputObject ('{"valeurs":'+$entete.Groups[1].Value+'}') @optionsJson
    if ($metadonnees.valeurs -isnot [array]) { throw 'Tableau de paramètres SQL attendu.' }
    $valeurs = $metadonnees.valeurs
    $sql = $sql.Substring($entete.Length)
}

$session = [PsSqlite.Session]::new($cheminBase,$true,$false)
try {
    if (!$PSBoundParameters.ContainsKey('ExportCsv')) {
        $session.ApercuJointures($sql,$valeurs,1000)
        return
    }
    if ([string]::IsNullOrWhiteSpace($ExportCsv)) { throw 'Indiquez le fichier CSV de destination.' }
    $cible = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ExportCsv)
    if ([IO.File]::Exists($cible)) { throw 'Le fichier CSV de destination existe déjà.' }
    $provisoire = Join-Path ([IO.Path]::GetDirectoryName($cible)) ('.pssqlite-j2-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try {
        $flux = [IO.File]::Open($provisoire,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $session.ExporterJointures($sql,$valeurs,$Separateur,$true,$flux) }
        finally { $flux.Dispose() }
        [IO.File]::Move($provisoire,$cible)
    } finally {
        if ([IO.File]::Exists($provisoire)) { [IO.File]::Delete($provisoire) }
    }
} finally { $session.Dispose() }

    } @optionsModule
    return
}
$requete = @'
param($Contexte,$Etat)
$ErrorActionPreference = 'Stop'
$r = $Contexte.Request
$rep = $Contexte.Response
$chrono = [Diagnostics.Stopwatch]::StartNew()

function Send-PsSqlite {
    param([int]$Statut,[string]$Texte,[string]$Type = 'application/json')
    $octets = [Text.Encoding]::UTF8.GetBytes($Texte)
    if ($r.Url.AbsolutePath -eq '/api/schema') {
        $rep.Headers['Server-Timing'] = "pssqlite;dur=$($chrono.ElapsedMilliseconds)"
    }
    $rep.StatusCode = $Statut
    $rep.ContentType = "$Type; charset=utf-8"
    $rep.ContentLength64 = $octets.Length
    $rep.OutputStream.Write($octets,0,$octets.Length)
}

function Write-PsSqliteErreur {
    param([int]$Statut,[string]$Message,[int]$Position = -1,[int]$Code = 0)
    Send-PsSqlite $Statut ([PsSqlite.Json]::Texte(@{
        erreur=$Message; position=$Position; code=$Code; dureeMs=$chrono.ElapsedMilliseconds
    }))
}

function Get-PsSqliteChemin([string]$Chemin) {
    if ([string]::IsNullOrWhiteSpace($Chemin)) { throw 'Chemin manquant.' }
    if (![IO.Path]::IsPathRooted($Chemin)) { $Chemin = [IO.Path]::Combine($Etat.Dossier,$Chemin) }
    $complet = [IO.Path]::GetFullPath($Chemin)
    if ($complet -notmatch '^[a-z]:\\[^:]*$') { throw 'Choisissez un chemin de fichier local.' }
    return $complet
}

function Get-PsSqliteDossier([string]$Chemin,[string]$Type = 'bases',[switch]$ParentSiFichier) {
    $extensions = switch ($Type) {
        'bases' { '.db','.db3','.sqlite','.sqlite3' }
        'csv' { '.csv','.tsv','.txt' }
        default { throw 'Type de fichiers inconnu.' }
    }
    $racine = Get-PsSqliteChemin $Chemin
    $d = [IO.DirectoryInfo]::new($racine)
    if ($ParentSiFichier -and $Chemin -notmatch '[\\/]$' -and !$d.Exists -and $d.Parent) {
        $d = $d.Parent
        $racine = $d.FullName
    }
    $liste = [Collections.ArrayList]::new()
    foreach ($f in $d.EnumerateFileSystemInfos()) {
        if ($f.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) { continue }
        $dossier = $f -is [IO.DirectoryInfo]
        if ($dossier -or $f.Extension -in $extensions) {
            [void]$liste.Add(@{nom=$f.Name; chemin=$f.FullName; dossier=$dossier})
            if ($liste.Count -ge 1000) { break }
        }
    }
    return [PsSqlite.Json]::Texte(@{chemin=$racine; parent=$d.Parent.FullName; entrees=$liste})
}

try {
    if ($Etat.Arret.IsCancellationRequested) { Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
    $rep.Headers['Cache-Control'] = 'no-store'
    # Conserver Origin pour les POST de la page, sans transmettre son adresse à un tiers.
    $rep.Headers['Referrer-Policy'] = 'same-origin'
    $rep.Headers['X-Content-Type-Options'] = 'nosniff'
    $rep.Headers['Content-Security-Policy'] = "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; object-src 'none'"
    $autorite = $r.Headers['Host']
    $origine = $r.Headers['Origin']
    if ($autorite -notin @("localhost:$($Etat.Port)","127.0.0.1:$($Etat.Port)") -or
        ($null -ne $origine -and $origine -ne "http://$autorite") -or
        ![Net.IPAddress]::IsLoopback($r.RemoteEndPoint.Address)) {
        Write-PsSqliteErreur 403 'Origine ou hôte interdit.'
        return
    }

    $route = $r.Url.AbsolutePath
    $methode = $r.HttpMethod
    $upload = $methode -eq 'POST' -and $route -eq '/api/televerser'
    if (!$upload -and ($r.ContentLength64 -gt 1048576 -or ($r.HasEntityBody -and $r.ContentLength64 -lt 0))) {
        Write-PsSqliteErreur 413 'Corps trop grand ou longueur inconnue.'
        return
    }
    if ($route -eq '/' -and $methode -eq 'GET' -and $r.QueryString['jeton']) {
        $valide = $false
        [Threading.Monitor]::Enter($Etat)
        try {
            if ($Etat.Jeton -and [string]::Equals($r.QueryString['jeton'],$Etat.Jeton,[StringComparison]::Ordinal)) {
                $Etat.Jeton = $null
                $valide = $true
            }
        } finally { [Threading.Monitor]::Exit($Etat) }
        if (!$valide) { Write-PsSqliteErreur 401 'Jeton invalide ou déjà utilisé.'; return }
        $rep.Headers['Referrer-Policy'] = 'no-referrer'
        $rep.Headers['Set-Cookie'] = "PSQL$($Etat.Port)=$($Etat.Cookie); Path=/; HttpOnly; SameSite=Strict"
        $rep.RedirectLocation = '/'
        Send-PsSqlite 303 ''
        return
    }
    if (![string]::Equals($r.Cookies["PSQL$($Etat.Port)"].Value,$Etat.Cookie,[StringComparison]::Ordinal)) {
        Write-PsSqliteErreur 401 'Ouvrez le lien affiché dans la console.'
        return
    }
    if ($methode -eq 'GET' -and $Etat.Fichiers.ContainsKey($route)) {
        $fichier = $Etat.Fichiers[$route]
        Send-PsSqlite 200 $fichier.Texte $fichier.Type
        return
    }
    $sessions = $Etat.Sessions
    if ($upload) {
        if ($r.ContentType -notmatch '^application/octet-stream(?:\s*;|$)') {
            Write-PsSqliteErreur 415 'Le format application/octet-stream est requis.'
            return
        }
        $s = $null
        if (!$sessions.TryGetValue([string]$r.QueryString['id'],[ref]$s)) {
            Write-PsSqliteErreur 404 'Session introuvable.'
            return
        }
        $fichier = $s.Televerser($r.InputStream,$r.ContentLength64,$Etat.TailleMaxTeleversement,$Etat.RacineTeleversements)
        Send-PsSqlite 200 ([PsSqlite.Json]::Texte($fichier))
        return
    }
    if ($methode -eq 'POST') {
        if ($r.ContentType -notmatch '^application/json(?:\s*;|$)') {
            Write-PsSqliteErreur 415 'Le format JSON est requis.'
            return
        }
        $lecteur = [IO.StreamReader]::new($r.InputStream,[Text.UTF8Encoding]::new($false,$true),$false)
        try { $texte = $lecteur.ReadToEnd() } finally { $lecteur.Dispose() }
        $options = @{}
        if ($PSVersionTable.PSVersion -ge [version]'7.5') { $options.DateKind = 'String' }
        if (!$texte.TrimStart().StartsWith('{')) { throw 'Objet JSON attendu.' }
        $corps = ConvertFrom-Json -InputObject $texte @options
        if ($corps -isnot [PSCustomObject]) { throw 'Objet JSON attendu.' }
    }

    $cle = "$methode $route"
    if ($Etat.Routes.ContainsKey($cle)) {
        $null = & ([scriptblock]::Create($Etat.Routes[$cle]))
        return
    }
    switch ($cle) {
        'GET /api/capacites' { Send-PsSqlite 200 $Etat.Capacites }
        'GET /api/sessions' {
            $liste = [Collections.ArrayList]::new()
            foreach ($s in $sessions.Values) { [void]$liste.Add($s.Info()) }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($liste))
        }
        'GET /api/dossier' {
            $type = $r.QueryString['type']
            if ($null -eq $type) { $type = 'bases' }
            $parentSiFichier = $r.QueryString['parentSiFichier'] -eq '1'
            Send-PsSqlite 200 (Get-PsSqliteDossier $r.QueryString['chemin'] $type -ParentSiFichier:$parentSiFichier)
        }
        { $_ -in 'POST /api/ouvrir','POST /api/creer' } {
            $creer = $route -eq '/api/creer'
            if ($null -ne $corps.lectureSeule -and $corps.lectureSeule -isnot [bool]) { throw 'Mode de lecture invalide.' }
            $ro = $Etat.LectureSeule -or [bool]$corps.lectureSeule
            if ($creer -and $ro) { Write-PsSqliteErreur 403 'Création interdite en lecture seule.'; return }
            $s = [PsSqlite.Session]::new((Get-PsSqliteChemin $corps.chemin),$ro,$creer)
            [Threading.Monitor]::Enter($Etat)
            try {
                $arrete = $Etat.Arret.IsCancellationRequested
                if (!$arrete) { $sessions[$s.Id] = $s }
            } finally { [Threading.Monitor]::Exit($Etat) }
            if ($arrete) { $s.Dispose(); Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($s.Info()))
        }
        { $_ -in 'GET /api/schema','POST /api/fermer','POST /api/executer','POST /api/interrompre' } {
            $id = if ($methode -eq 'GET') { $r.QueryString['id'] } else { $corps.id }
            $s = $null
            if (!$id -or !$sessions.TryGetValue([string]$id,[ref]$s)) {
                Write-PsSqliteErreur 404 'Session introuvable.'
                return
            }
            switch ($route) {
                '/api/fermer' {
                    if ($sessions.TryRemove($id,[ref]$s)) { $s.Dispose() }
                    Send-PsSqlite 200 '{}'
                }
                '/api/schema' { Send-PsSqlite 200 $s.Schema() }
                '/api/interrompre' { Send-PsSqlite 200 ([PsSqlite.Json]::Texte(@{interrompu=$s.Interrompre()})) }
                '/api/executer' {
                    $plafond = 1000
                    if ($null -ne $corps.plafond) {
                        if ($corps.plafond -isnot [long] -and $corps.plafond -isnot [int]) { throw 'Plafond entier attendu.' }
                        $plafond = [int]$corps.plafond
                    }
                    if ($corps.sql -isnot [string]) { throw 'Texte SQL attendu.' }
                    if ($null -ne $corps.valeurs -and $corps.valeurs -isnot [array]) { throw 'Tableau de valeurs attendu.' }
                    if ($null -ne $corps.noms -and $corps.noms -isnot [PSCustomObject]) { throw 'Objet de paramètres attendu.' }
                    $noms = [hashtable]::new([StringComparer]::Ordinal)
                    foreach ($p in $corps.noms.PSObject.Properties) {
                        if ($null -ne $p) { $noms[$p.Name] = $p.Value }
                    }
                    $json = $s.Executer($corps.sql,$noms,$corps.valeurs,$plafond)
                    Send-PsSqlite 200 $json
                }
            }
        }
        default { Write-PsSqliteErreur 404 'Route inconnue.' }
    }
} catch {
    $e = $_.Exception.GetBaseException()
    try {
        if ($e -is [PsSqlite.ErreurSql]) {
            Write-PsSqliteErreur 400 $e.Message $e.Position $e.Code
        } elseif ($e -is [PsSqlite.CorpsTropGrand]) {
            Write-PsSqliteErreur 413 $e.Message
        } else { Write-PsSqliteErreur 400 $e.Message }
    } catch { }
} finally {
    try { $rep.Close() } catch { }
}
'@
$modulesServeur = [ordered]@{}
$modulesServeur["a-propos"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9hLXByb3BvcycgewogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5BUHJvcG9zXTo6SW5mbygpKQp9DQo="))
$modulesServeur["import-csv"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("JHRyYWl0ZW1lbnQgPSB7CiAgICAkaWQgPSBpZiAoJG1ldGhvZGUgLWVxICdHRVQnKSB7ICRyLlF1ZXJ5U3RyaW5nWydpZCddIH0gZWxzZSB7ICRjb3Jwcy5pZCB9CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRpZCAtb3IgISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkb3BlcmF0aW9uID0gJHJvdXRlLlN1YnN0cmluZygnL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJy5MZW5ndGgpCiAgICBpZiAoJG9wZXJhdGlvbiAtaW4gJ3Byb2dyZXNzaW9uJywnYW5udWxlcicsJ3JlamV0cycpIHsKICAgICAgICAkbnVtZXJvID0gaWYgKCRtZXRob2RlIC1lcSAnR0VUJykgeyAkci5RdWVyeVN0cmluZ1sndHJhdmFpbCddIH0gZWxzZSB7ICRjb3Jwcy50cmF2YWlsIH0KICAgICAgICAkdHJhdmFpbCA9ICRzLlRyb3V2ZXJJbXBvcnRDc3YoW3N0cmluZ10kbnVtZXJvKQogICAgICAgIGlmICghJHRyYXZhaWwpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdJbXBvcnQgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgICAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2FubnVsZXInKSB7CiAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7YW5udWxhdGlvbj0kdHJhdmFpbC5Bbm51bGVyKCl9KSkKICAgICAgICB9IGVsc2VpZiAoJG9wZXJhdGlvbiAtZXEgJ3Byb2dyZXNzaW9uJykgewogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZSgkdHJhdmFpbC5CaWxhbigpKSkKICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAkZmx1eCA9ICR0cmF2YWlsLk91dnJpclJlamV0cygpCiAgICAgICAgICAgIGlmICghJGZsdXgpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdGaWNoaWVyIGRlIHJlamV0cyBpbmRpc3BvbmlibGUuJzsgcmV0dXJuIH0KICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50VHlwZSA9ICd0ZXh0L2NzdjsgY2hhcnNldD11dGYtOCcKICAgICAgICAgICAgICAgICRyZXAuSGVhZGVyc1snQ29udGVudC1EaXNwb3NpdGlvbiddID0gJ2F0dGFjaG1lbnQ7IGZpbGVuYW1lPSJyZWpldHMtaW1wb3J0LWNzdi5jc3YiJwogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50TGVuZ3RoNjQgPSAkZmx1eC5MZW5ndGgKICAgICAgICAgICAgICAgICRmbHV4LkNvcHlUbygkcmVwLk91dHB1dFN0cmVhbSkKICAgICAgICAgICAgfSBmaW5hbGx5IHsgJGZsdXguRGlzcG9zZSgpIH0KICAgICAgICB9CiAgICAgICAgcmV0dXJuCiAgICB9CgogICAgaWYgKCRvcGVyYXRpb24gLWVxICd0YWJsZXMnKSB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5EZXN0aW5hdGlvbnNDc3YoKSk7IHJldHVybiB9CiAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2NvbG9ubmVzJykgeyBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuQ29sb25uZXNEZXN0aW5hdGlvbkNzdigkci5RdWVyeVN0cmluZ1sndGFibGUnXSkpOyByZXR1cm4gfQogICAgaWYgKCRvcGVyYXRpb24gLWVxICdkZW1hcnJlcicgLWFuZCAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICJM4oCZaW1wb3J0IGV4aWdlIHVuZSBiYXNlIG91dmVydGUgZW4gw6ljcml0dXJlLiIKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkY2hlbWluID0gaWYgKCRjb3Jwcy5jaGVtaW4pIHsgR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4gfQogICAgJG9wdGlvbnMgPSBAe30KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLm9wdGlvbnMpIHsKICAgICAgICBpZiAoJGNvcnBzLm9wdGlvbnMgLWlzbm90IFtQU0N1c3RvbU9iamVjdF0pIHsgdGhyb3cgJ0xlcyBvcHRpb25zIENTViBkb2l2ZW50IGZvcm1lciB1biBvYmpldCBKU09OLicgfQogICAgICAgIGZvcmVhY2ggKCRwIGluICRjb3Jwcy5vcHRpb25zLlBTT2JqZWN0LlByb3BlcnRpZXMpIHsgJG9wdGlvbnNbJHAuTmFtZV0gPSAkcC5WYWx1ZSB9CiAgICB9CiAgICBzd2l0Y2ggKCRvcGVyYXRpb24pIHsKICAgICAgICAnYXBlcmN1JyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkY29ycHMubm9tLCRvcHRpb25zKSkgfQogICAgICAgICdwbGFuJyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5QbGFuSW1wb3J0Q3N2KCRjaGVtaW4sJGNvcnBzLnRlbGV2ZXJzZW1lbnQsJG9wdGlvbnMpKSB9CiAgICAgICAgJ2RlbWFycmVyJyB7CiAgICAgICAgICAgICR0cmF2YWlsID0gJHMuRGVtYXJyZXJJbXBvcnRDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkb3B0aW9ucywkRXRhdC5SYWNpbmVUZWxldmVyc2VtZW50cykKICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoJHRyYXZhaWwuQmlsYW4oKSkpCiAgICAgICAgfQogICAgfQp9Cgpmb3JlYWNoICgkbm9tIGluICd0YWJsZXMnLCdjb2xvbm5lcycsJ3Byb2dyZXNzaW9uJywncmVqZXRzJykgewogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgIi9hcGkvbW9kdWxlcy9pbXBvcnQtY3N2LyRub20iICR0cmFpdGVtZW50Cn0KZm9yZWFjaCAoJG5vbSBpbiAnYXBlcmN1JywncGxhbicsJ2RlbWFycmVyJywnYW5udWxlcicpIHsKICAgIFJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAiL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJG5vbSIgJHRyYWl0ZW1lbnQKfQ=="))
$modulesServeur["jointures"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvY2FwYWNpdGVzJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkNvbm5leGlvbl06OkNhcGFjaXRlc0pvaW50dXJlcygpKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvZXhwb3J0JyB7CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgU1FMIGF0dGVuZHUuJyB9CiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy52YWxldXJzIC1hbmQgJGNvcnBzLnZhbGV1cnMgLWlzbm90IFthcnJheV0pIHsgdGhyb3cgJ1RhYmxlYXUgZGUgdmFsZXVycyBhdHRlbmR1LicgfQogICAgJHNlcGFyYXRldXIgPSAnOycKICAgICRib20gPSAkdHJ1ZQogICAgJGVuY29kYWdlID0gJ3V0ZjgnCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5zZXBhcmF0ZXVyKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5zZXBhcmF0ZXVyIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnU8OpcGFyYXRldXIgQ1NWIGF0dGVuZHUuJyB9CiAgICAgICAgJHNlcGFyYXRldXIgPSAkY29ycHMuc2VwYXJhdGV1cgogICAgfQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMuYm9tKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5ib20gLWlzbm90IFtib29sXSkgeyB0aHJvdyAnT3B0aW9uIEJPTSBib29sw6llbm5lIGF0dGVuZHVlLicgfQogICAgICAgICRib20gPSAkY29ycHMuYm9tCiAgICB9CiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5lbmNvZGFnZSkgewogICAgICAgIGlmICgkY29ycHMuZW5jb2RhZ2UgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdFbmNvZGFnZSBDU1YgYXR0ZW5kdS4nIH0KICAgICAgICAkZW5jb2RhZ2UgPSAkY29ycHMuZW5jb2RhZ2UKICAgIH0KICAgICR0aWNrZXQgPSAkcy5QcmVwYXJlckV4cG9ydEpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRzZXBhcmF0ZXVyLCRib20sJGVuY29kYWdlKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHt0aWNrZXQ9JHRpY2tldH0pKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIEdFVCAnL2FwaS9tb2R1bGVzL2pvaW50dXJlcy9leHBvcnQnIHsKICAgICRzID0gJG51bGwKICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kci5RdWVyeVN0cmluZ1snaWQnXSxbcmVmXSRzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICAkZXhwb3J0ID0gJHMuUmV0aXJlckV4cG9ydEpvaW50dXJlcygkci5RdWVyeVN0cmluZ1sndGlja2V0J10pCiAgICBpZiAoISRleHBvcnQpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdUw6lsw6ljaGFyZ2VtZW50IGludHJvdXZhYmxlIG91IGV4cGlyw6kuJzsgcmV0dXJuIH0KCiAgICAkcmVwLlN0YXR1c0NvZGUgPSAyMDAKICAgICRyZXAuQ29udGVudFR5cGUgPSAidGV4dC9jc3Y7IGNoYXJzZXQ9JCgkZXhwb3J0LkpldUNhcmFjdGVyZXMpIgogICAgJHJlcC5IZWFkZXJzWydDb250ZW50LURpc3Bvc2l0aW9uJ10gPSAnYXR0YWNobWVudDsgZmlsZW5hbWU9InJlc3VsdGF0cy5jc3YiJwogICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICR0cnVlCiAgICB0cnkgewogICAgICAgICRzLkVjcmlyZUV4cG9ydEpvaW50dXJlcygkZXhwb3J0LCRyZXAuT3V0cHV0U3RyZWFtKQogICAgfSBjYXRjaCB7CiAgICAgICAgaWYgKCRleHBvcnQuQ29tbWVuY2UpIHsKICAgICAgICAgICAgJHJlcC5BYm9ydCgpCiAgICAgICAgICAgIHJldHVybgogICAgICAgIH0KICAgICAgICAkcmVwLkhlYWRlcnMuUmVtb3ZlKCdDb250ZW50LURpc3Bvc2l0aW9uJykKICAgICAgICAkcmVwLlNlbmRDaHVua2VkID0gJGZhbHNlCiAgICAgICAgdGhyb3cKICAgIH0KfQoKUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL3Z1ZScgewogICAgJHMgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpIHsKICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Nyw6lhdGlvbiBkZSB2dWUgaW50ZXJkaXRlIGVuIGxlY3R1cmUgc2V1bGUuJwogICAgICAgIHJldHVybgogICAgfQogICAgaWYgKCRjb3Jwcy5jb25maXJtYXRpb24gLWlzbm90IFtib29sXSAtb3IgISRjb3Jwcy5jb25maXJtYXRpb24pIHsKICAgICAgICB0aHJvdyAnQ29uZmlybWV6IGxhIGNyw6lhdGlvbiBkZSBsYSB2dWUuJwogICAgfQogICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddIC1vciAkY29ycHMubm9tIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnTm9tIGV0IHRleHRlIFNRTCBhdHRlbmR1cy4nIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnZhbGV1cnMgLWFuZCAkY29ycHMudmFsZXVycyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSB2YWxldXJzIGF0dGVuZHUuJyB9CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuRW5yZWdpc3RyZXJWdWVKb2ludHVyZXMoJGNvcnBzLm5vbSwkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzKSkKfQoKUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2FwZXJjdScgewogICAgJHMgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMudmFsZXVycyAtYW5kICRjb3Jwcy52YWxldXJzIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICdUYWJsZWF1IGRlIHZhbGV1cnMgYXR0ZW5kdS4nIH0KICAgICRwbGFmb25kID0gMTAwMAogICAgaWYgKCRudWxsIC1uZSAkY29ycHMucGxhZm9uZCkgewogICAgICAgIGlmICgkY29ycHMucGxhZm9uZCAtaXNub3QgW2ludF0gLWFuZCAkY29ycHMucGxhZm9uZCAtaXNub3QgW2xvbmddKSB7IHRocm93ICdQbGFmb25kIGVudGllciBhdHRlbmR1LicgfQogICAgICAgICRwbGFmb25kID0gW2ludF0kY29ycHMucGxhZm9uZAogICAgfQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKCRzLkFwZXJjdUpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRwbGFmb25kKSkKfQo="))
$chrono.Restart()
$fichiers = @{}
$utf8 = [Text.Encoding]::UTF8
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ1Y247bNhB9D9B/IFIEsBHTsOVkdyujRf8jyAMt0hITimRJypcE+fcOSUmmLo6zeVnb0sxwLmfODPdPQwouGfqOKsbLyuXbzebdHv14s6aqaGomHS6UdEw2IEK51YJc86Nglz3yf/Nt/MSUG1Y4rmReKNHUco9qLnFrc7NH6sTMUahzThqnZu1/qjilTH5OzpFKsiCrZCmYsxh0LLzvjOHLzVwU8RIgEFwbaWPLRHRxEgkRvJSYO1bbvACXmNmjkuj8RMwCY4az5R5BWMrkXFbMcBfMgvMNrhVtBPNOaWV5SMCRXxjdo2+YSwpu/LXvTysNhxeaUMpl2VvfgvUDKb6WRjWSto+PSlJsG3MkBfPvlaHM5Ft9QVYJTlGU8o/D2wu2FaGQ3vhc1QcT3R77eWicCxn40ljHj9c2+y5kAltHTAyOaA1CvoZnTl3lSzgsKMh8gwRjbbgsuCaCrb9sQMXHiCGTELBjOILBtm4JzC4a0ghvGrP0BmtyWWxW26OJroKFdUmaovKAjDFjE2E5H3mrIxVrKPZV9IrR4whkyCNUnn9jrQsOb7OxnlT1Cq2dUfK/ho2j7oEb4blHjl0c7p8yIbi23O7RuQIAYauhYAC9syF6ekwHzQ3aoh65Nwl31eF8YkpwQbCjG7QLOEmKomFcwDdNTKEaY2fb8mE7+gpHUz7Rs+DTREpGmmXb6NGRaRu3ZrBvG8de3VofltOG+LBE3dePv9wbgAhAdv0ToIw8taeyx8qHjQZf2/TEH4kCQFoI1tVuC7XbjHv6lSHNN8mtH9ZPx3F/jLtlaMKoc6+/yyCAqBOrlJT+Y9YFF5pXNSfDTde1YCQH/EqU3SSYPHWvo5upRAFs4d032nbZuQeTBK6J3CNaiwRAKG86CjGB1ZKIoM3biPoj1h0RPAL2ryIHyNPzW1EpfsFHXlScmR474MviyWNmhQoiigU4dDojjHaZviyXPaq82MeRWJWIdYjZdKOm5StgGxa9GBwPFOMWn5SGgbmcm5hD4dxnghql7yblpLiYOwe1wQ+rvJ0TTErcxhyL3GlMGGj+IM0ZvTefmKRBkzni53np9wfgzhofiE255yBU8XWPBGw23ZEx1gokDYxGb8DjiFxaps/arceTcdwhHtGOd0M6wyIuLL8PuH7xmOWhteNg5Zd53DNN1iL+xClD/0DmeeEUWnPI1W3+7bKE0+KPFFge3eCecdGprmUGs69/vrakjTAtZioXUzEJIh3F441qbjSE4Rpe5H78TYk0SzOfV55oVsBDjghVwvB2B0WvyJn45mdVPCmRmkK2JkJMITTpRbyLarAqOQ4QhZUhrV07Dmb53TDNiFvsOgZP8jFn1PqNpJy6NLPSPC27HQFFUAxYtnvTzzFHDtBoYFI1rltXxwVNNXJuF65aOboM20nXMz3ZwA4Y2q9fgckBiLRx8NZ0/e6U9h+DW0Y08xygCcQBiYZUYWgGCM5rwCKISYT/8Kz75YXmgoK2RNbDol8mwb4gGgx0X4YQHSi5Kg0JqlJ8vfZxDCVpeinxq19O5PUMVwU2krxlMpeughJYuP9UXNAFlu8zn96kA0Lu2npDdJzAp4Q7k+FFDiVsBDH+t717hvd/0j8oxdzjCYiPhB/CaJj05jRb890WiW4510y+nUN855SlS7iuXJkcV7G/u/zu7S2FSDpZYeyYsLveq+FdYG+fPHg9Jl7CGtJd+l7S2fLkofWbNzwG06ox2BnC3cxeuXt0+/u3ZpSTxc2ZbeYXJoDGG4SmG+5rrxJ31r2p6bgrjq/maG5r2D6HVI4Fb4MbxhGDUUcJeDaz+8wE/fxyi/kVt9bHK/cueze9xvbOVpAPiDxMmNUwArjigt6M970ycDMXdpVqzf7nw3NimP83W1yGzSf5N01rvWN0XKmZu9qdRa3dLz5RaER/if37bSFCBmtfgLef0fe0u3iBC08XP/548z9AehKSXBIAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/application.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/application.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAIVX3W7bNhS+91OwvJIqW0mDrOviecWWFWuAdRvadBtQ9IKWji0WNCmQVH6W+oX2GnuxHf5Iojw3u7El8vyf832kTk7Iz4w0rLPQaVKDIYJvJf6BJcK9Mb3FHUM0GAvSEmPZ2m3gswZU6O7IBuQ/f+ObwVeUk3VXzirBjCE/aS4EELhD1dqQVgOrbHmpdq2SztjDjJCqf/uR129UJ22W+3VCbMNNuQ0mVqTSADoYzPxOq1Vryk/Q5ctRfM0MlBpawSq4bLioMZ4sMVSCgB068zr7A/fv25pZyNgNQ4EYBN+QsOA8kSerFTlwHuUm4ZaCr0GDzmJocfNIqmF/fxjMH2jlvdz15fiCba/jCu7eUEqD7bTsy9xktOY3dE4efDMuaNBfNMoC3Xvt/Wy26WRluZKT+j5USiiJYzCP47DPY6+kse4X++nmZUVqVXWuniWqY+1eheoGzz65Qbj0UfzCdq6ZfSzDLp3K4pBdYVp3KHq6HBz70XvEqd8Pbv3jMZcHjljbYv0yL56PnrZade1jrrBAXib1Fm0F3cQYKoB1xmJQ3tL1a2B1lpdcGtD2rbrNEo1K6dYcKvyg6vtUqAftirRMG7jCsLZgHbhwvX5n77GRQ/j9Q0wgL1H0N5xh9H3/OxMdZHSxaBa+24tYqXz+7DQnnz+Ts7PR60AIK/Lh/MWclGXZD0u5Y22WSbWbE56T1XcRGX3vIo7fMNug5J0TLAXIrW28lTBopRG8gux0Ts5Pc29QO0vvrOZym+kP/CN5+ZJQmkfVPCIojv5g/MX5PL5wmZ19g/ZiAE/J1+VXpCBnL4LqPv/o/gYYsE8dEp3O+JzIHtt9zs57TAB7jK2W0XtoeVlFwkG50rj6l7e8tg3qpBYKQts7GjnLN/i4LNJY3WEtMjZf+3KyAv9HbQf+D9elxL5qNU/68LHcKP2KVU1oxpFeNI+BqKEDoZYWqfvSg8W6ccQFbn0X0XAQCsM94KiZViQuP4Ii2ndwLHxSrLjnSPgJD0Q4BTVmT5ex+4EP+yRbzc1jCDYtk32mXnbI7dpVnqOU4a6eOpWZOPdLdChWTNavTgwr2SqOddK1upWoCGNDsIB4lsCNOxRgwzphxzMjKBsEatC+ZC2mCRlqhIWrepANOTu+dDFyNPfnvJ+k6fxNrQ+h7dSNy2nnB23EwAAoh/XeXkF2vROyIHd5fmhTKGOj3SoEjaazMIdfcCw7IbCB8TwMyFzOUmQCdgzhINOT+Qm+xeYnra/cdcFRaMqu8fkShOhLXDnIvMM58PKRxAKvFM96kQDOyphrxILr+lppPHAvTpctq2tkJXxqgG8be0GxMvJpz8spzivXxu8tstgaNzPKNGeLhtc1SDqnVnfx2HIDLMANL1RQB9RROiWozYZXTTjxJ+MOOw56YNiNUEpn40FnKq2EuFbtSYwvTytWA8aVkvPpvDe4eD6R3HA5yCG1RtaOPO7NFH6zAi6y9PB34/La12mIoHh2ngA8yRlvWcEUPaEFepw2OS3ORKyP03X+8A4YHcUh8mpxCcmSZK7ofOWXl4R/64wRXhTj7S5kr49N1hSDgY9RTh+ZOBK3j5DYdH9KvLwfxxht8HTDhJsztYmXNMeXQ7wpFo5HEqoejbiSOwimBjxApnEKQZeT/Wmc7jQSo8CegEAOdm7sfQsYaOKNqvUnqCx91ONaqPX/eHQiBSUZLZhV65iP/w54ft7fEnCfFtelqvCsMgXN6X9iTGP4QrzYGbx4Y7yHVVG7tYZHowxmEqezRDKeOhOdXnQ/G3/j6E4Qt3DgGD9lerRh5z3c0WxPF+MNTq1xFm5YvDtKuCVvwfC/4Fe/jsTSq3jDiXQZnmGEtZcYCWk5Gy5iD/E762KQdZ8S/sPlIhwEqeGam8qxb4WnH3L/fvYv0km1xJcOAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/grille.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/icones.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ2UTU7DMBCF95V6B+N1U4sdQnF3LJBYgMoFjD1tpji2sScpvT35oSKEklZdjTLzvbwXe5T8xnhNhwCsoNKuZnlbmFVuK/km8rYByjSlBFJMFyomIMkr2mR3/Nh2qgTJa4R98JE4094RuAbbo6FCGqhRQ9Y9LBg6JFQ2S1pZkLftSyy6dxbBSo6NlLMiwkZyo0jdL9o5IVlYPa+z9cvT4+tDLvrGUJjoYCEVAHSUh5SlD4sES50SPwOrECxqRejdERffH/7mzaEpBmuGRvKoNDrgq1w0naafdMRALEXdp4e03KV23A9GRA3O+ChCBKVpWZXmAri5kXMkwSdNG28jWgtTRIQtJoqTjOiNhMpC9MGPHOfTZyxKbyo7VHcnPR9Z/KHGHqcCYdluXqZTfV2kgX4y1ITPqVg7j46qOL6aS1P9yCdD/ePymx5u+AgT3YrnovsDzGdf+JxinRMEAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/"] = @{Type="text/html"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEANNLzi8qKNZN1C0oyi/IL1aoVshNLErPzLMqSyzS0NVN1TXRtFYoSExJycxLRxFLzMlMz9MtTs1Js0rLSa3QLS5JLCqxVqjl5QIARdykulMAAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/a-propos.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAIWSMU/DMBCF90r8B8tTorpBYnRVFlgRSB0Rg+tcW0uuHXw2FEX571ztmtIBMXiJX7733p15QmAYg9GRL2fjjDHtHUYW4RgBVy/rJ98nC9iVDw1XiyH4wSNvlyRW+OU02yano/GO+fQRTGgIkeUtOwEr0ritx5X6VCayqujUYBp+KB6312x2URXuo9fpAC42PKO4GBWi1wbCGhDJX26VRRC9dw4AZVZNmTXRuXQBF2BnqDWEX4VECbtRIcBzisaifB0NZQCZDbmwZgPWgiyz6KIhgoAj6BQhyBJyehMZQ0HTQ8mfwP5DqkX/gnm3sxBRjrmSLEEZywGu01y5nGUBXE+6Zqw2ctxPdUpTu7rfNxwhb5CGoC1NVXKtQgTaQBhw8TOiqSIZo3/2d1y4ZG1FdaTqk4mtoMvhfHdOd/ARUphzxudVje/W0BtpM3I6bei0q+lm9g1R4ttolAIAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAK1W227bMAx971fopUACVEGctN3mAMV+hbFoR6ssaZKcS4v++yhfUsd2egGGAI4si4e3Q1ILWVrjAs/8nr0yIb1VcEpzhccNi880af65kA6zII1OM6OqUm9YKTXfoSx2IV1u2NvNoge1ECbjqAMGJNg/lQ8yP/HM0I4ONTz3AVzYsAJsugc34xz5ev4RziI4o/9WEZBMMK4VC3gMyFdjUQxg0dPpElwhdTRSSR9I8Ulhqo3GkQh4TydAB5IqnBQEXlJACL9x2qeZgtLOkmRlj3dstb69Y8mvpT3OYzRKOM6WtJG7sTFnZG6hiC5sIXsunKm0aP3IjRbcVy6HDIfyndC7JxaEkLqIy61xAl1cxYwcpAi7+NLlMvrxSZh5tiOv/IgAoGShuaQgkOMxC64lw8ERXHx8EfiJLepVdOFsY/JAgetYxujXvF8CCLQmZqPzt1N1Pz87ntgjE+B3KFjzNe5TOF04n+EOhKx8K+1qtkwnwILWCNXIkcaORWm0OeeBB/Pue4Q0e3S5MocmPqBPhx26Ics4sdJl1SjYbSlRfGbr+/3ujq0fI7Eu6iy5r0N0kedJ8AVlXSlsKw4rR+q6ch46lksVudUZn0IVDOmAY6d1vaq19sLtjZL9aH8Y6AEjqHQpxJFsLQ2Wy9uzOH1VYD2m3WLDYn3zmompwjxcxQsUsukPYoI/q3eTtyYEU076xXOQWzUux55SBEHPqMF4WfdH6nXZ84kMJ3Ysr/Gs6WkE/MKlFlOJOetYeJBe4iBgl4d95qQNkx2iX5yfcf46B1b/kwNWopicNtcaS4SYakZjH9m4QdRles3ij5Nz2cStM4VDP6QuZNEc3p9JzdbI761UoHuOt615ctA4tAhhFhPBcxnuugGTJMs4euKQmY+D9J7+Kc1PpHn/YTF8P7Pfa6ONHSJ8bYZ3x8UFsUkBDXH5gp0wTx7n7TbtyDhkdVWik1kaYFspcPHdj1ql1pVC17ufeFR52t5LBvN7C1SlULFKTRUZj53pYjb1SidZPcTSGdTW283vEoUENotHGz79+FlfJV5vGPvmtWR4+7g85czB12onbikDVedL09eLM6lx3v4B8r1mQkoKAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/import-csv.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVW227bOBB9z1cIBRZogNCwlTRNFXR/ZNEHShxLTChSJSnbadB/7/Cmu9vuS2LxMrdz5gx3LzmplKygs9Dr7P0myxg3naBvxVHA5Rm/3f/ikH4RxjVUlitZVEr0rXQbLZfkzJltir37LGn1WmvVS1acqP5IyFFJRkyvj7SC2+ebnzc7dKt6y4W5y9zvjkoJtPf+S6UZaFIqa1VbHLpLZpTgLAum3O6mCWDcRUUEBxlWWjCG1mC81Y4yxmUdAwKS/9HIrBi15sylVtNuMHG4vZ5sTGhwIngtIfgQvAQh4seph6tFJ2eN3twft0KdCcIttKaoQFrQy3jyubdsZyg3HP6zbx18/SD7tgT94Vv2ngWonp66y3MWLpRUshDI2nEDvG5sQXurEtZxKThuiJK1AEs0GF+RWGpSClW9zqoVnJ149NVSXXMZOLPGJ0s/771VZJvScdvCxYb1YBFLZxN9Ymx5/tD5SqoT6KNQ55hAuBC5GKIYEzrs9//M+ZxWOmU8MwoN6IufIFlinNaati2WO2wpaQKltUqXsOTGavUKhFHTUK0R6MfsIRXf0lLg9coSB6vFqIYkJhCtTu1K6yynanMpuIRpuWdtGa10ylFjTHzStUOhGs4YyCkooat9X4bfAQwuG9DcLrpAKgluyYFEBqNIed4ZbtzOuUEaE9MhAng68Qz7xk5NVr026ASrW3pzqq8aQoP0BB+zlAq3dXLFm1wsMfqUOjYQnWvBPpu2zkgdz5zppdhJQ+t4VsyOr0DCCuHxhVzEU656KA9DvwV1XcCxoKQDN9E03y+oPSL2f4s+K/IsuqJxZjAHb5JBpbRnd4EYg3bhbCe9c3KD11p6iel8fnQFWgZ7LdQsSRhIsymNawleasfhdgHspgYED+tWjTx3g8e1K0wnD4q7tgOOLlPyori0vZ6njFh+dMjdHZ4QqxF4pDZoN5EWIfmrCfHP+Uio4cbOV9lp3IyDi1O2CWNlXGDuwhr6lfklww+PW0H8fqJ82grc6sikeHkZ4LAtuPHaF+f/VO/D0F9ZZtk47N4nk2ueo5vpy7eNH02+K2YqPxkFXx5DjyVQvBT/zZzCyPgP1GHQlldULJVz+7lQKYaF2XgsXRl9gfdICeKdPST9DJ/xJDmMEzIWoTiqqjc4gQ13PYs07K1XFnU8GrAFmSBovovs31mFf99nacJQHIdgA8vHbrj/go1w9yk/nYeTeKQXltrtNg/CmO2zPMnd3z0/g218rwlx/Wk1Km7C9z4fRR+0vvYY3n6FvfTG8uObe0lbXCx8q5ES7BkWg3QhTFNkg9cA8PbLMp5gqr8MwHJ5VG7mrSgSEPkF+j8Tw+ALAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/jointures.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/ps-sqlite.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAHVRQU7DMBC8R+IPQ8TBhjTlSqty41iBBLeqSGm8aY2CXRyborZ5EO/gYzhxUggSF1vyzszOjGNXESprZG7jaZRrVVk8PM61cCVVmIExjtktDhEQhq+nkaId5tmW8QSWPuzwbeoJhqwzCverF8ptWhiiPbFGCRBUSCXNU8tjUiQo5YpKL8wREIAswIJwuskaEOewG6N3uDNGGxYHNoTblvLNfX1W2GpnEF956LQT6QQqsu2WP17SNO331rzj1El7kTK0lr4ZMi0zOLZSq6HD8/HzIhvtl81xPboZLS8vxqlf2ezjOB77wv7JEJqGVO9ZKQVBu588mAyz9Ep9mF+WBtY73ATh7xY+Zfe0DIBQygRSNPOuojWdLB9qD6u9aM39T55F34S17eglAgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/registre.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAG1WzW4kNRC+R+IdrDmzoyBuQRzyM5EiZpOQhHD2dNdMzLrtjtudhEVIe+URuHFCOxwQz0C/yT4JX1W5e4ZoLzPlKrv8+fNX5a5i6LK5M9+aXw6MaWx67Olodn37ZvalaVOse5ePZrffLy/uFvB0j95lEgf+2fFA3mN+fKZ0yzZ8NXueXdDJX89r9iJ59RDdy4ntsP4UZueS6QOZFTymtqEz/tOH3+ml9THZTH1CKhdq17UxuJXHqou9kWQMMSxe2sgZl9acLZfGx8p6Mki7jn0KLhvbV7wLhZyGLZkWblNRzmS86zLNJVH77hR+nPT6O+y6HkfnPFr5uDqanSyvTgSQrSrqOgW0JNNRegJW3hH5Aa42re3m5n7YJrd29N54ayqQHAFrR9O84G9u6LF3nZ4N1GM6sdvUxAuFm+EPUzH2hEUgkRoXPrdKI68Wxv4puaS7AXlPzh+Z2bFaSEddayuCayEGr87JPlkJZpcTx64kCXIVHLtrG3WA7HWs+gYsA9XZaDKXlBpKV2HjiQmVkVx0FBdm2Co78HO1+olnHOvIdH2Zxm7ZQBdcBJAZ+qPZ3c8t4E6JcDMS0KM2kQUE6G/FQDAP2w3AMyc/QlXxmcEpO7sTjudinhMRRy4xB/c1+lnGHFGYiJ8qI4XyKecU18xMhKsenKQ8V4sLzKYKShMI16M91QoK5HxatKuYMRNThwN7Shx74WvVIQdY9GXxFGXfuBiSbFqbWcZae3z3EbqmIhZVk2yssuqnpVPxlwWYdKYWHwj3jhAkLOQ1vDAwh7bfAUd+eqGm9ayut5Z7wly7hTJv98ndO7J5cjXNzZK60dMhEcrYQmymiyGjZw1brkn86kESVaJKM+NtOq5SdlA30nQjExDntDWhaQwfE8yVTGfoCbONbXE4O/ydE2/jKqfpY7/yysFivUYFiRSks3B1hSeH6YEa3WGxP2attCJ2lolaXH98M84LBbLDOoZqnHY+2nwJSNCgQXvqROhigaGUe/J8uhTlUFXuE/epnpumSc97TpQN2EiOB6VuatJkpbbk9BLV1orgbel4MuYuAYGQCMWGDc7PLeRh+NjQVP0MvBS+3dUR6r63YErix9OAaeGa50Mtdo+BwpHAeHE0iro0o3JVmtzVY+dCd9yboi3s/RsK4pXnwK5ZTYDHF57tinkENTx66qnoSP3IeScGQHAM4/teR7pjASSzTXA8aSwwfnMYxXy/wpnQYetJrjUUrLoaYHkwZXj1PGoa7zZBYKjB98TG6GCNcLThSOstxFRzs1HLWGByIsW1FPsNyqb32WZRoS+dt01oAfQaKm4TBH1lDg8PdYaWzYQDA0nV7ecVGIm4GK7T8FfJ/47l49Gd2+Qa60Ru68k5bPEkhQ2nlxdYHwCjLwA+AUwNEXuLe+XGg5dHhH/57z+FZ5s2An5SfTDcabtPH/5kKSXAkfgFukJKOLfsA1OfkOE3aKMq72rCwwvYVFpL7VDJndLBx/yfQ9BwxVz+sORijVVWWavxqk2/EvNnm3LGuyw9E411leS1nuiuouddOf9pMcdS4kLQZ9RkcFao4xHrbJS0aJieVdFKHWcBVkkpplBcXp29qibT4JvIbiQHmrJ273u1RAo59koQG/wIs5jLB8ns4Ndvvjj4D6RYtdyJCgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAAsI9s1PKc1JLdZLSU3LzMssCkmtKEkt1lBK1C0oyi/IL1bSUajmUlAoySwpSrVSOtygABdOzs8rASlGElVISVUICNYNDvTxDHEFKsnNL0ktLbJSCkstKs7MzwNJA+UyS1KVuGo1rXm5AHvQXsB+AAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAH1XzW4cRRC+5ylGe0qk2DJCXMwBmbXjONokxuuYA+HQnm2vO5rpGXfPGMcIKa/BjRNi4cqNG/MmPAnfV9XzsybhstvT1V3/9VX1rI02i01weTP78tHp8mW1agsbd1f2ynkXzu1dY+Pj2bvK+aYNNs6eZj8+yrLGNcHuz+aVz23d2DZkK5sFe9N2vzcWZ/LKN7y6P3vd3gYHsvExKywJH70BnpWc7G/88+FX8Ik3xTOXXzuL/SMf7NpBVxvIafnNAgdsY5pPnRhlCf/blhqHbgNq6y2/VUgerA0XE2phSAQFv3MQQQEZ57oN6NgvbE5vLC18hVu2aWx2aeBJG5vM+p6eRR7YFem+KkXEq6qk5YMIKHnlQpkUWJh+wzSu8pl5V7XgnYsEXMi6X3iVssCWTE/8rSncCndP/MrdtPYexpFAKbyhZFXCeA+F4KkDXYDFlaXw/dkz+afL27oOTvaW/RLbpq4Lsuflfik87Z3NoSPdf9dtZInjweR51YbcTbazx8++eEJWIVi5cBACo8/zdWGuKr/an53qYtz6uIGJCGc3CD1t/Yy++WxvL9vb21NrV86sgylLXD3slxQvPqV4XUgyNOaykHBcVy4i7/mJyOrX1gkoY2KiH3CdwpnoTDRoezjKVjH3IxNcqFsXealAtlpkfrbGKtr7Hez11H8+/Gzv6qIKhimsJumxMK+Kynsb92fHek+Y57qLCKrGpkUlZDXCgISMKLaCroIwNVLukZDuRS3Sv//Ipo7pKz/7+6/kVQvf5/TfYbfRJS3JTZDKj5bJj9xNOsL+qysUaDqlm5qMKuVFErAdj14sOL4bDrwYN9emBc/92XlyaNoAZRUq10wpuiEik/jjdDmpuHU9HTlMXCZHej5ZbdxDdWVLgy/JCu9c6IIuYSHYuSRU0W2ybtME49fdb2KJUgELUcBB0qmPCIWFqq4iIehUVo6+FUnO39oQKeokrTSa3Z9Nt+FVBFxQ5OgOWWY8zXkzjaioCkDTzMiwfIcSypkItr3TXI0a9P7OWIzzMYcmp4HHSLusxPE4OmZqEqoyNs7nTYKk3NQmh19h/UW3CQ65otC3wtmh7UhOI38OFwviK6ElaeYACrGuvNOCRYm9r0XgYKaBw5HxLT0v6BkBHHLkB2h5U0D457urokj6BHxLb8OCIYpjUgzp0MPABAFiFYBEEk8uAJ79BporsjE4LKuwIuvX/BNpV66QRvpM/tlxTIFil+yRvpVdVoGCv+YfsZk+sloDeVVeOm8c7KFmwwfLI1RtjWvH8i/4vUZvNA00XqONYZWsRRQjcoP2piVryE4IKPN8QrPYOjqnMS0seTMt5fnguwrF9BBc2hGQt0FoBxEV/HI7CDrqIe5mS0JRnkLwlFHrZ4XMKJ5kDWXGLSEphIraIwANhTpwpEOQxidw3NL0eQy6ZDES+MXy9SsWemB7K2sAyXdvZ6cmuPgWV9/OFu8r/3b2feqq4DT/byzYtlOAWRM13J53mxU6lgJtBBwWhvPXt8+Pzo7ok+cHFyevjpWrtIax3hYDr5NXmcE4gOb3QGHp+JI3EQOAlz7U87L+pfE3rQRUkemeAk3qTcVWsXloikCwdKP2j9Q7Ji6fokP+Pi8EXHSV3bROJkBHW7eaCGdCJnKg+uxwUhEPat3Ae+tWWQt9bBEJ6e63ucIQOLcKa+Nd39R68EsGtI2DQxNEEiIEiBJuKLzokAWESVFlZR+2OuqgCphLkiNCSDhPvOsBjeiSXxucVufsjsBxcBntgL/52FKmac3R0eg51krMr7tNaZIubQ6DlwlZUnVt4eyEqQLQ7oACZ5DgYo8FD6pS/YImEImrepX+TFMDwSvDCBJvWo4jhfgKkUXyQrBJUKJKAkpRTd8ssnW3QQaBRPDTVwCeFVbXxDiE8HzYB+JPB3oSL1xsLZid2VuLRwgtnc7y+KhxZ0l5c1kO1/k0IefEV8oGwyaN2WKCzVJmF/FGKafzlC9wPnjtZnNmsMeYm30ljIEGprSoQPjylOvut0YLRJuyt0XMHk8L8okMC/2tvpbj/2DOtISjI/CkErvSN86IB+nRo611MMslOkOInKzKGkZxDjK3NqeXUlrJteHZoiKgYlvgOQX9zjBA6BoWlISCNdV+mVZET2bkWboxzvj3WyktSWSG8Y9VOTBWmRZjImwdGLDx9/1dH2eFWxPD5a//jOlbtMNHGTVA+iY4gFmOONe/EYxu6KwVT/uXBj/oknp4cSRVyV+XrAtNKgG+cew+/2/v4VtKADosko7a1NVw1Zf4ENbKlaU1nj0P7pMnZXBlmh8HV8iUo0kvMbV+p6GzY18XSpbiA09/oIfRBRmxMQCCVkJKkbirUfz6jNMVfTNfXnDMQB6K+yyzuZEBZYnhP33wFDOdcHzhwloexaf82rnVT9Z1T7jot+hWc9kqTMu8ntacevhGxNTDP0JCg+oUNhZJvUIO8rGvqyT9siphIz3y9euXPChWLAxKA7y7TcEhEC61JZsS7SpA6zbJesihVUfyr89yb+9EsQXf8eGWhhYV1BCkRq/P2SNdAvoeBHA8ZWq/M4wh07cPXt+Y9t8siHgrODEuyJmJcMgv1sA1pzyVaGePfnry5aN/AcyldaSsEQAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAFVU227bMAx931ckwuBKM+vm0vTBieovGPYBrgdkjRJnSCRBl11Q599HWZK7vtgSeXhIHtKeH718dWclqQTB3oj68VO8OsK5+6uFOs7EH62Ms0VBvDyI41mKA5ln51Ud/EU08VUlKBeU1STTvjPF6KKI72p/PTTxSAWrZdW7a4i8UdefLUxVsbdfezOTfDIIcODBRrvZunbR8cX2qAwNBs2XW71z1UXIk+u3uiwjsOeuxUsHKhy6hoa4gffNsl6Bb6OzY7Vry1J32zXn6LOBW9WP6bLs+LdRnWpv7fkkaTANw9sNFKs3I2g08WxnbaQLJE8TSTaWXJWE1BhkOMqh9eUvVRAaVNhgSwhIf7l0jIGttLc9NQwUVtTE0lc19qDvV9g9hJa4YaxOSMVuRjhv5MzeQHApfs++7vU22SYpXdTGY/qTcKPwLIP8MFCfI0FUNgHAY0HBk24xkgV0xIB/n5Vkb3kw49j4EizHxkx4aI59QP8BvUSVfFFQiXyW28oIfdm/Cvrw/cV+eZH4GPLh88MJCGGMNTo2vQCJa1Gv3yksa2hyrkcnVrBi9SoiSFVVuJ0cd1tmjkeELSYEeuaTawMLmC9CBv/MN5iA2mGYy6IIk/cMDQnoEWjBhWRPDOT/DiTPDjYqgauDy6t2Mi+sCgurMCYp0VMGYZ5s2vBj2PadbFWXY44Yg0NGS3vsYAxsyC60JhoaCFBp3WHWNS5IycW40Ai5v0/tk+cEzgNCHBdlWP/aNAJ9pgkji9F35C6gh4HcxTBc33qiCPmQBlXCJgifiDfguE3k5GE0I8DvNsgzxsb6y2XHIkmeo+Ya6wikGvIl6rlCNX1w4MTIjKSiXtx0ktPJfKhuFXWYcpD5JAVW+ggpS/6GRgnxv4Qzw3R7c/JXIZ2FFr/NNIPnZeNrj0G3G9t++gd9+6daVAUAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/htm.umd.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/LICENSE-htm.txt"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAF1SW2+bMBR+96846lMrse4i7WVvDjiNN8DIOM3ySMAJngiOsLOo/37nkHRdJ0WKzu27GdNbKKSB3LV2DBbusXhgLPWnl8kd+gj37QN8+fT564fTZIMdI3xvgh+hcMNgJ8YqOx1dCA5bLkBvJ7t7gcPUjNF2Cewna8Hvoe2b6WATiB6a8QVOdiIMv4uNG914gAZaJGS4GXuECX4fL81kcbmDJgTfugbxoPPt+Ygamkh8ezfYAPcRHdzVt4u7h5mks83A3Ag0ex3BxcXenyOgjzi5ljAScGM7nDvS8Doe3NHdGOh8TiEwBD0HdEA6Ezj6zu3p3862Tufd4EKfQOcIeneO2AzUnENNyMdHP0Gww8AQwaHu2eubunmHpJ8o0HiLKFDn0vvjeycusP15GpHSzjedx8hmxl+2jdSh9b0fBn8ha60fO0eOwjfGDI6anf9tZy/XRx59RKlXCfQAp7dXvY1C3wwD7OwtMOTFeJt/7ExEHyI+vGsGOPlp5vvf5iPyrwTUamk2XAuQNVRaPctMZHDHa6zvEthIs1JrA7iheWm2oJbAyy38kGWWgPhZaVHXoDSTRZVLgT1Zpvk6k+UTLPCuVPg9S/yQEdQoIMIblBQ1gRVCpyss+ULm0mwTtpSmJMyl0sCh4trIdJ1zDdVaV6oWSJ8hbCnLpUYWUYjSPCIr9kA8YwH1iuc5UTG+RvWa9EGqqq2WTysDK5VnApsLgcr4IhdXKjSV5lwWCWS84E9ivlKIohmtXdXBZiWoRXwcf6mRqiQbqSqNxjJBl9r8Pd3IWiTAtawpkKVWRcIoTrxQMwjeleKKQlHDuxfBFarXtfgLCJngOWLVdEwWX5cf2R8MSMaOPwQAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/LICENSE-preact.txt"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/preact.umd.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAG1RS27bMBTcG+gdCHRt9fFPLvlFAyRFgbTdOzITq1AkRZKLoPCi1+gNmnP4Jj1Jn2L3iy5EkY8z8+YNXxLf3LRNP++O3x72ZSLl/mYzPuyPT2VarS6xMGywPk/ktt+PXTORthCqXlH2igFTZOq7meznpm2m49NEdv2IiOauKxVZyNuyfyRTPTYDKry/iid83Q/Ngp5LOxFUbxfgsD+Jb/tpaspIts00Y5nUu8XA2UZFwunYNnXp6kIKgpB029S7hXR5EdKb60Sabj4+3Y2blmz3Zyp2HccyDX233XRztVodyNvTxYF8KOPU9B3uLs+6B3L92q2ZVIuF9vuXr5sRO3wqpJrvPpMDktfrNfnPijfDWDb1IkuhYrYyuLu6eIerpyZ4cELqzKPgQXvPgVvqtHAx6Uh5Au6DSlpbKhMoGjQEyIlSxpm1z+q7+R6leEUrin83bOpdWbMK8MAEk976hHgBlmrtg/MBm7HEqbVM5aCUhUA10ACeSR2M8TFnFqV3FiWWVPI5y6bDxIZ+PD79kcY/k/+attrfb6uP0zI0F37pbIBnx41SNAbqaRIiWZU8eK8cdQApem9V5CKGmASjniUDHk4tzu+4PovPj89x5qSsNDhaMAHNOwxHGu2o8SrrLCjzVFsvpFIctIXIccYUrDMJLUXxM77fXrXjmJJKIHwULscE+CxgsBYxLK61pphZ1siPGnySFrRQUTknrchg/vK6KJ+MagGayYwfS1qCy5rLCMBMCJILq0FrliXlnNNkszJU4hvHZLLnIQFkcnix+gFKDv3XmQMAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/vendor/VERSIONS.md"] = @{Type="text/plain"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
if ($MesurerDemarrage) { Write-Host "Ressources frontales : $($chrono.ElapsedMilliseconds) ms" }
function New-PsSqliteSecret {
    $octets = [byte[]]::new(32)
    $generateur = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generateur.GetBytes($octets) } finally { $generateur.Dispose() }
    return [BitConverter]::ToString($octets).Replace('-','')
}

function Register-PsSqliteRoute {
    param([ValidateSet('GET','POST')][string]$Methode,[string]$Chemin,[scriptblock]$Traitement)
    if ($Chemin -cnotmatch '^/api/modules/[a-z][a-z0-9-]*(/[a-z0-9-]+)*$' -or
        (($Chemin -split '/')[3] -cne $module)) {
        throw "La route $Chemin doit appartenir à /api/modules/$module."
    }
    $cle = "$Methode $Chemin"
    if (!$Traitement -or $routes.ContainsKey($cle)) { throw "Traitement manquant ou route dupliquée : $cle" }
    $routes[$cle] = $Traitement.ToString()
}

function New-PsSqliteRoutes {
    $routes = @{}
    foreach ($module in $modulesServeur.Keys) {
        $null = & ([scriptblock]::Create($modulesServeur[$module]))
    }
    return $routes
}

function New-PsSqliteEtat($Port,$LectureSeule,$Dossier,$Fichiers) {
    $temporaire = if ($DossierTemporaire) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DossierTemporaire)
    } else { [IO.Path]::GetTempPath() }
    return @{
        Port=$Port; Jeton=New-PsSqliteSecret; Cookie=New-PsSqliteSecret
        LectureSeule=[bool]$LectureSeule; Dossier=$Dossier; Fichiers=$Fichiers
        Routes=New-PsSqliteRoutes; RacineTeleversements=$temporaire; TailleMaxTeleversement=$TailleMaxTeleversement
        Arret=[Threading.CancellationTokenSource]::new()
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Close-PsSqliteServeur {
    param($Etat,$Ecoute,$Pool,$Travaux)
    [Threading.Monitor]::Enter($etat)
    try { $etat.Arret.Cancel() }
    finally { [Threading.Monitor]::Exit($etat) }
    try {
        try { $ecoute.Close() }
        finally {
            foreach ($s in $etat.Sessions.Values) { $s.CommencerFermeture() }
            foreach ($t in $travaux) { try { $t.Contexte.Response.Abort() } catch { } }
        }
    } finally {
        # La collection de sortie appartient au pipeline jusqu'à la fin d'EndInvoke.
        $erreurFermeture = $null
        foreach ($t in $travaux) {
            try { if ($t.Fin) { $null = $t.PS.EndInvoke($t.Fin) } }
            catch { $erreurFermeture = $_ }
            finally { $t.PS.Dispose() }
        }
        try { $pool.Dispose() }
        finally {
            foreach ($s in $etat.Sessions.Values) {
                try { $s.Dispose() } catch { $erreurFermeture = $_ }
            }
            $etat.Arret.Dispose()
            if ($erreurFermeture) { throw $erreurFermeture }
        }
    }
}

function Start-PsSqliteServeur {
    $dossier = (Get-Location).ProviderPath
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    if ($MesurerDemarrage) { Write-Host "Capacités et routes : $($chrono.ElapsedMilliseconds) ms" }
    $chrono.Restart()
    $url = "http://localhost:$Port/"
    $ecoute = [Net.HttpListener]::new()
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    $arretPipeline = $true
    try {
        $ecoute.Prefixes.Add($url)
        try { $ecoute.Start() }
        catch { throw "Écoute impossible sur $url Vérifiez le port et les droits du compte. $($_.Exception.Message)" }
        $pool.Open()
        if ($Base) {
            $chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
            $s = [PsSqlite.Session]::new($chemin,$LectureSeule,$false)
            $etat.Sessions[$s.Id] = $s
        }
        if ($MesurerDemarrage) {
            Write-Host "Écoute, pool et ouverture : $($chrono.ElapsedMilliseconds) ms"
            Write-Host "Initialisation du script : $($tempsInitialisation.ElapsedMilliseconds) ms"
        }
        $lien = "$($url)?jeton=$($etat.Jeton)"
        Write-Host "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-Warning "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $null
        while ($ecoute.IsListening) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) }
                    catch { Write-Warning $_.Exception.Message }
                    finally { $travaux.RemoveAt($i); $t.PS.Dispose() }
                }
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente) { $attente = $ecoute.GetContextAsync() }
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-Warning $_.Exception.GetBaseException().Message
                $attente = $null
                continue
            }
            $attente = $null
            $ps = $travail = $null
            try {
                if ($travaux.Count -ge 64) { $ctx.Response.StatusCode=503; $ctx.Response.Close(); continue }
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
                $travail = @{PS=$ps; Fin=$null; Contexte=$ctx}
                [void]$travaux.Add($travail)
                $travail.Fin = $ps.BeginInvoke()
            } catch {
                try { $ctx.Response.Abort() } catch { }
                if ($travail) {
                    $travaux.Remove($travail)
                    if ($travail.Fin) { try { $null = $ps.EndInvoke($travail.Fin) } catch { } }
                }
                if ($ps) { $ps.Dispose() }
            }
        }
        $arretPipeline = $false
    } catch {
        $arretPipeline = $false
        throw
    } finally {
        # Stop et Ctrl+C passent directement au finally, sans traverser le catch.
        if ($arretPipeline -and $Host.Name -eq 'Default Host') {
            # Après la sortie du script, PowerShell consulte la portée globale du
            # runspace pour transmettre l’arrêt du lot à EndInvoke via une exception.
            $global:ErrorActionPreference = 'Stop'
        }
        try { Close-PsSqliteServeur $etat $ecoute $pool $travaux }
        catch {
            if (!$arretPipeline) { throw }
            # L’arrêt prendrait le dessus sur une exception relancée ici.
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }
}

Start-PsSqliteServeur