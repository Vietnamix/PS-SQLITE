#requires -Version 5.1
# PS-SQLITE | Fichier produit par build\Assembler.ps1
param([ValidateRange(1,65535)][int]$Port=8780,
    [string]$Base,
    [switch]$LectureSeule,
    [switch]$NoBrowser,
    [ValidateRange(1,2147483647)][long]$TailleMaxTeleversement=67108864,
    [string]$DossierTemporaire,
    [switch]$MesurerDemarrage,
    [ValidateRange(0,2147483647)][int]$ArretInactivite=30,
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
    public readonly int Code, Position, CodeEtendu;
    public ErreurSql(int code, string message, int position, int etendu = 0) : base(message) {
        CodeEtendu = etendu == 0 ? code : etendu;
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

    internal bool TransactionOuverte { get { return N.sqlite3_get_autocommit(db) == 0; } }

    internal void ControlerWal() {
        Reprendre();
        // Seul un arrêt forcé (Ctrl+C) peut encore avoir une transaction.
        if (TransactionOuverte) AnnulerTransaction();
        var bilan = Lire("PRAGMA wal_checkpoint(TRUNCATE)");
        if (bilan.Count != 1 || Convert.ToInt32(bilan[0][0]) != 0)
            throw new InvalidOperationException("Journal WAL encore utilisé par une autre connexion.");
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
        int etendu = db == IntPtr.Zero ? rc : N.sqlite3_extended_errcode(db);
        throw new ErreurSql(rc,message,pos < 0 ? -1 : debut + pos,etendu);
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
                   Action<IntPtr,int> debutJeu, Action<IntPtr,int> ligne,
                   Action<int> avant = null, Action<int> apres = null) {
        if (db == IntPtr.Zero) throw new ObjectDisposedException("Connexion");
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        IntPtr z = N.Utf8(sql);
        try {
            IntPtr cur = z;
            int k = 0;
            while (Marshal.ReadByte(cur) != 0) {
                IntPtr st, suite;
                int debut = (int)(cur.ToInt64()-z.ToInt64());
                if (avant != null) avant(debut);
                VerifierAnnulation();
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
                    for (long j=0;plafond == 0 || j<plafond;j++) {
                        VerifierAnnulation();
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
                if (apres != null) apres((int)(cur.ToInt64()-z.ToInt64()));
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
        EcrireJeux(b,sql,noms,valeurs,plafond,null,null);
        b.Append("],\"modifications\":").Append(N.sqlite3_changes(db)).Append(",\"dernierId\":");
        Json.Ajouter(b,N.sqlite3_last_insert_rowid(db));
        return b.Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }

    void EcrireJeux(StringBuilder b, string sql, IDictionary noms, object[] valeurs, int plafond,
                    Action<int> avant, Action<int> apres) {
        int nombre = -1, jeux = 0;
        Parcourir(sql,noms,valeurs,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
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
            },avant,delegate(int fin) {
                if (nombre >= 0) {
                    b.Append("],\"nombre\":").Append(nombre).Append(",\"plafondAtteint\":")
                        .Append(nombre == plafond ? "true}" : "false}");
                    nombre = -1;
                }
                if (apres != null) apres(fin);
            });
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
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_complete(IntPtr sql);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_extended_errcode(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_changes64(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_total_changes64(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_txn_state(IntPtr db, IntPtr schema);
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

// L'admission et la décision d'arrêt partagent le même verrou. Aucun travail
// HTTP ne peut démarrer entre la vérification des sessions et la réponse.
public sealed class CycleServeur {
    readonly object verrou = new object();
    readonly System.Diagnostics.Stopwatch absence = System.Diagnostics.Stopwatch.StartNew();
    int demandes;
    bool arret;

    public bool Entrer() {
        lock (verrou) {
            if (arret) return false;
            demandes++;
            return true;
        }
    }

    public void Sortir() { lock (verrou) demandes--; }
    public void Presence() { lock (verrou) absence.Restart(); }

    // Sans délai, il s'agit d'une demande explicite. null indique l'accord.
    public string DemanderArret(ConcurrentDictionary<string,Session> sessions, long? secondes) {
        lock (verrou) {
            if (arret) return "Arrêt déjà demandé.";
            if (secondes.HasValue && (secondes.Value == 0 || absence.Elapsed.TotalSeconds < secondes.Value))
                return "Délai non atteint.";
            if (demandes != 0) return "Une demande est en cours. Réessayez après sa fin.";
            foreach (var s in sessions.Values) {
                string motif = s.ObstacleArret();
                if (motif != null) return motif;
            }
            arret = true;
            return null;
        }
    }
}

public sealed partial class Session : IDisposable {
    readonly BlockingCollection<Action<Connexion>> file = new BlockingCollection<Action<Connexion>>();
    readonly Thread thread;
    readonly object verrou = new object();
    readonly object verrouDisposition = new object();
    Connexion courante;
    bool fermeture, disposee, controleWal, transaction;
    int travaux;
    public string ErreurWal { get; private set; }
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
                    if (controleWal && !c.LectureSeule) {
                        try { c.ControlerWal(); }
                        catch (Exception e) { ErreurWal = e.Message; }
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
            travaux++;
            file.Add(delegate(Connexion c) {
                string valeur = null;
                Exception erreur = null;
                try {
                    c.VerifierAnnulation();
                    valeur = action(c);
                }
                catch (Exception e) { erreur = e; }
                // Inclure les échecs après BEGIN. Seul ce thread consulte SQLite.
                lock (verrou) {
                    transaction = c.TransactionOuverte;
                    travaux--;
                }
                if (erreur == null) resultat.SetResult(valeur);
                else resultat.SetException(erreur);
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
    partial void InterrompreRequetes();
    partial void FermerRequetes();

    partial void VerifierRequetes(ref string motif);

    internal string ObstacleArret() {
        lock (verrou) {
            if (travaux != 0) return "Une exécution ou un import est en cours.";
            if (transaction) return "Une transaction est ouverte. Validez-la ou annulez-la avant de quitter.";
            string motif = null;
            VerifierRequetes(ref motif);
            return motif;
        }
    }

    public void CommencerFermeture(bool pointDeControle = false) {
        lock (verrou) {
            if (fermeture) return;
            fermeture = true;
            controleWal = pointDeControle;
            file.CompleteAdding();
            InterrompreRequetes();
            Interrompre();
        }
    }

    public void Dispose() {
        CommencerFermeture();
        lock (verrouDisposition) {
            if (disposee) return;
            FermerRequetes();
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
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

public sealed partial class Session {
    public string EditerDonnees(string table, string action, int plafond, long version,
                                string[] origine, string[] saisies) {
        return Planifier(c => c.EditerDonnees(table,action,plafond,version,origine,saisies))
            .GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    internal string EditerDonnees(string table, string action, int plafond, long version,
                                 string[] origine, string[] saisies) {
        bool lecture = action == "lire" || action == "recharger";
        if (!lecture && action != "ajouter" && action != "modifier" && action != "supprimer")
            throw new ArgumentException("Opération d’édition inconnue.");
        if (!lecture && LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (N.sqlite3_get_autocommit(db) == 0)
            throw new InvalidOperationException("Terminez la transaction ouverte dans cette session avant de continuer.");

        // Une seule tâche et un seul instantané pour le schéma, la ligne et sa relecture.
        var edition = new Edition(this);
        Lire(lecture ? "BEGIN" : "BEGIN IMMEDIATE");
        try {
            edition.Decrire(table);
            string resultat = action == "lire" ? edition.LirePage(plafond)
                : edition.Traiter(action,version,origine,saisies);
            VerifierAnnulation();
            if (edition.Ignorer) AnnulerTransaction();
            else Lire("COMMIT");
            return resultat;
        } catch (ErreurSql e) {
            AnnulerTransaction();
            if (e.Code == 9 || edition.Journal.Count == 0) throw;
            // Une clé étrangère différée peut encore échouer à la validation.
            return Json.Texte(new Hashtable {{"erreur",e.Message},{"code",e.Code},{"journal",edition.Journal}});
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    sealed class Edition {
        internal bool Ignorer;
        readonly Connexion c;
        readonly List<Hashtable> colonnes = new List<Hashtable>();
        readonly List<string> noms = new List<string>();
        readonly List<int> cle = new List<int>();
        internal readonly List<Hashtable> Journal = new List<Hashtable>();
        static readonly CultureInfo Culture = CultureInfo.InvariantCulture;
        string cible, raison, projection;
        long version;

        internal Edition(Connexion connexion) { c = connexion; }

        static string Affinite(string type, bool stricte) {
            string t = type.ToUpperInvariant();
            if (stricte && t == "ANY") return "ANY";
            if (t.Contains("INT")) return "INTEGER";
            if (t.Contains("CHAR") || t.Contains("CLOB") || t.Contains("TEXT")) return "TEXT";
            if (t.Contains("BLOB") || t.Length == 0) return "BLOB";
            if (t.Contains("REAL") || t.Contains("FLOA") || t.Contains("DOUB")) return "REAL";
            return "NUMERIC";
        }

        internal void Decrire(string table) {
            object[] info = c.Lire("PRAGMA main.table_list").Find(r => (string)r[1] == table);
            if (info == null || (string)info[2] == "view" || table.StartsWith("sqlite_",StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("Table utilisateur introuvable.");
            bool sansRowid = (long)info[4] != 0;
            version = (long)c.Lire("PRAGMA main.schema_version")[0][0];
            string id = Identifiant(table);
            cible = "main."+id;
            var primaires = new SortedDictionary<long,int>();
            var declares = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            // L’indice zéro est réservé à l’identité cachée, même pour WITHOUT ROWID.
            noms.Add("NULL");
            foreach (var r in c.Lire("PRAGMA main.table_xinfo("+id+")")) {
                string nom = (string)r[1], type = (string)r[2];
                declares.Add(nom);
                if ((long)r[6] == 1) continue;
                long rang = (long)r[5];
                if (rang > 0) primaires.Add(rang,noms.Count);
                string affinite = Affinite(type,(long)info[5] != 0);
                colonnes.Add(new Hashtable {
                    {"nom",nom},{"type",type},{"affinite",affinite},{"primaire",rang},{"defaut",r[4]},
                    {"generee",(long)r[6] != 0},{"modifiable",(long)r[6] == 0 && !(type.Length > 0 && affinite == "BLOB")}
                });
                noms.Add(Identifiant(nom));
            }
            if ((string)info[2] != "table")
                raison = "Lecture seule. L’identité des lignes de cette table virtuelle ou auxiliaire n’est pas garantie.";
            else if (sansRowid) {
                cle.AddRange(primaires.Values);
                if (cle.Count == 0) raison = "Lecture seule. Aucune clé primaire accessible.";
            } else {
                foreach (string alias in new[]{"rowid","_rowid_","oid"}) {
                    if (declares.Contains(alias)) continue;
                    noms[0] = Identifiant(alias);
                    cle.Add(0);
                    break;
                }
                // Une vraie INTEGER PRIMARY KEY est encore un alias si les trois noms sont masqués.
                // INTEGER PRIMARY KEY DESC possède au contraire son propre index.
                if (cle.Count == 0 && primaires.Count == 1 &&
                    String.Equals((string)colonnes[primaires[1]-1]["type"],"INTEGER",StringComparison.OrdinalIgnoreCase) &&
                    !c.Lire("PRAGMA main.index_list("+id+")").Exists(r => (string)r[3] == "pk"))
                    cle.Add(primaires[1]);
                if (cle.Count == 0)
                    raison = "Lecture seule. Les trois noms du rowid sont masqués et aucun alias entier ne permet d’identifier la ligne.";
            }
            if (c.LectureSeule) raison = "Base ouverte en lecture seule.";
            projection = String.Join(", ",noms);
        }

        // Les préfixes gardent les Int64, les dates textuelles, NULL et les BLOB intacts
        // au passage par JSON, JavaScript et les deux versions de PowerShell.
        static string Encoder(object valeur) {
            if (valeur == null) return "n";
            if (valeur is byte[]) return "b"+Convert.ToBase64String((byte[])valeur);
            if (valeur is long) return "i"+((long)valeur).ToString(Culture);
            if (valeur is double) return "r"+((double)valeur).ToString("R",Culture);
            return "s"+(string)valeur;
        }

        static object Decoder(string valeur) {
            if (valeur == "n") return null;
            if (!String.IsNullOrEmpty(valeur)) {
                string contenu = valeur.Substring(1);
                switch (valeur[0]) {
                    case 'b': return Convert.FromBase64String(contenu);
                    case 'i': return Int64.Parse(contenu,Culture);
                    case 'r': return Double.Parse(contenu,NumberStyles.Float,Culture);
                    case 's': return contenu;
                }
            }
            throw new ArgumentException("Valeur d’origine invalide.");
        }

        static object Convertir(string saisie, string affinite) {
            if (saisie == "n") return null;
            if (String.IsNullOrEmpty(saisie) || saisie[0] != 's')
                throw new ArgumentException("Texte ou NULL attendu.");
            string texte = saisie.Substring(1);
            if (affinite == "TEXT" || affinite == "BLOB" || affinite == "ANY" || texte.Contains("\0")) return texte;
            long entier;
            double reel;
            if (affinite != "REAL" && Int64.TryParse(texte,NumberStyles.Integer,Culture,out entier)) return entier;
            if (Double.TryParse(texte,NumberStyles.Float,Culture,out reel) &&
                !Double.IsNaN(reel) && !Double.IsInfinity(reel)) return reel;
            return texte;
        }

        Instruction Preparer(string sql, List<object> parametres) {
            Journal.Add(new Hashtable {{"sql",sql},{"valeurs",parametres}});
            var st = c.Preparer(sql);
            try {
                for (int i=0;i<parametres.Count;i++) st.Lier(i+1,parametres[i]);
                return st;
            } catch { st.Dispose(); throw; }
        }

        string[] Ligne(Instruction st) {
            var ligne = new string[noms.Count];
            for (int i=0;i<ligne.Length;i++) ligne[i] = Encoder(st.LireColonne(i));
            return ligne;
        }

        internal string LirePage(int plafond) {
            if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
            var b = new StringBuilder("{\"lignes\":[");
            using (var st = Preparer("SELECT "+projection+" FROM "+cible+" LIMIT ?",new List<object>{plafond})) {
                bool debut = true;
                while (st.Avancer()) {
                    if (!debut) b.Append(',');
                    debut = false;
                    Json.Ajouter(b,Ligne(st));
                    if (b.Length > 32*1024*1024) throw new ArgumentException("Résultat trop volumineux. Réduisez le plafond.");
                }
            }
            b.Append("],\"colonnes\":").Append(Json.Texte(colonnes));
            b.Append(",\"raison\":").Append(Json.Texte(raison));
            b.Append(",\"identite\":").Append(Json.Texte(cle.ConvertAll(i => i == 0 ? "rowid" : (string)colonnes[i-1]["nom"])));
            b.Append(",\"version\":").Append(version);
            return b.Append(",\"journal\":").Append(Json.Texte(Journal)).Append('}').ToString();
        }

        string Filtre(string[] origine, List<object> valeurs, bool verifier) {
            if (origine == null || origine.Length != noms.Count) throw new ArgumentException("Ligne d’origine incomplète.");
            var tests = new List<string>();
            foreach (int i in cle) {
                tests.Add(noms[i]+" IS ?");
                valeurs.Add(Decoder(origine[i]));
            }
            // Une collation NOCASE ne doit pas masquer un changement de casse.
            if (verifier) {
                for (int i=1;i<noms.Count;i++) {
                    tests.Add(noms[i]+" COLLATE BINARY IS ?");
                    valeurs.Add(Decoder(origine[i]));
                }
            }
            return " WHERE "+String.Join(" AND ",tests);
        }

        string[] Relire(string[] origine) {
            var valeurs = new List<object>();
            string sql = "SELECT "+projection+" FROM "+cible+Filtre(origine,valeurs,false);
            using (var st = Preparer(sql,valeurs)) {
                if (!st.Avancer()) return null;
                string[] ligne = Ligne(st);
                if (st.Avancer()) throw new InvalidOperationException("Identité ambiguë.");
                return ligne;
            }
        }

        internal string Traiter(string action, long attendue, string[] origine, string[] saisies) {
            if (raison != null) throw new InvalidOperationException(raison);
            if (attendue != version) throw new InvalidOperationException("Le schéma a changé. Actualisez la grille.");
            var resultat = new Hashtable {{"journal",Journal}};
            if (action == "recharger") {
                resultat["ligne"] = Relire(origine);
                return Json.Texte(resultat);
            }
            bool ajout = action == "ajouter", suppression = action == "supprimer";
            var valeurs = new List<object>();
            string sql;
            if (suppression) sql = "DELETE FROM "+cible;
            else {
                if (saisies == null || saisies.Length != colonnes.Count ||
                    (!ajout && (origine == null || origine.Length != noms.Count)))
                    throw new ArgumentException("Ligne incomplète.");
                var champs = new List<string>();
                for (int i=0;i<colonnes.Count;i++) {
                    if (saisies[i] == "-") continue;
                    if (!(bool)colonnes[i]["modifiable"] || (!ajout && Decoder(origine[i+1]) is byte[]))
                        throw new ArgumentException("Colonne générée ou BLOB en lecture seule.");
                    champs.Add(noms[i+1]);
                    valeurs.Add(Convertir(saisies[i],(string)colonnes[i]["affinite"]));
                }
                if (ajout) sql = "INSERT OR ABORT INTO "+cible+(champs.Count == 0 ? " DEFAULT VALUES" :
                    " ("+String.Join(", ",champs)+") VALUES ("+String.Join(", ",champs.ConvertAll(x => "?"))+")");
                else {
                    if (champs.Count == 0) throw new ArgumentException("Aucune modification.");
                    sql = "UPDATE OR ABORT "+cible+" SET "+String.Join(", ",champs.ConvertAll(x => x+" = ?"));
                }
            }
            if (!ajout) sql += Filtre(origine,valeurs,true);
            if (!suppression) sql += " RETURNING "+projection;
            string[] retour = null;
            using (var st = Preparer(sql,valeurs)) {
                while (st.Avancer()) {
                    if (retour != null || suppression) throw new InvalidOperationException("Résultat d’écriture inattendu.");
                    retour = Ligne(st);
                }
            }
            int touchees = N.sqlite3_changes(c.db);
            if (touchees == 0) {
                // RAISE(IGNORE) peut avoir déjà produit des effets dans un déclencheur.
                Ignorer = true;
                resultat[ajout ? "erreur" : "conflit"] = ajout ? "Insertion ignorée." :
                    "La ligne a changé ou a disparu. Rechargez-la pour consulter sa version actuelle.";
            } else {
                if (touchees != 1) throw new InvalidOperationException("Nombre de lignes modifiées inattendu.");
                // RETURNING précède les déclencheurs AFTER. Relire avant la validation.
                if (!suppression) resultat["ligne"] = Relire(retour);
            }
            return Json.Texte(resultat);
        }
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

    internal string CompterJointure(string gauche, string droite, string[] clesG, string[] clesD,
                                    Func<bool> arret) {
        if (clesG == null || clesD == null || clesG.Length == 0 || clesG.Length != clesD.Length)
            throw new ArgumentException("Paires de colonnes invalides.");
        string g = "main." + Identifiant(gauche) + " AS g";
        string d = "main." + Identifiant(droite) + " AS d";
        string[] tests = new string[clesG.Length];
        for (int i = 0; i < tests.Length; i++)
            tests[i] = "g." + Identifiant(clesG[i]) + " = d." + Identifiant(clesD[i]);
        string condition = String.Join(" AND ",tests);
        // Une seule lecture cohérente, même sans RIGHT ni FULL. Garder l’ordre des
        // opérandes pour la collation. Une égalité vraie exclut les clés NULL.
        string sql = "SELECT (SELECT count(*) FROM " + g + " JOIN " + d + " ON " + condition +
            "), (SELECT count(*) FROM " + g + " LEFT JOIN " + d + " ON " + condition +
            " WHERE d." + Identifiant(clesD[0]) + " IS NULL), (SELECT count(*) FROM " + d +
            " LEFT JOIN " + g + " ON " + condition + " WHERE g." + Identifiant(clesG[0]) + " IS NULL)";
        var chrono = System.Diagnostics.Stopwatch.StartNew();
        SqProgressCb limiter = delegate { return annule || arret() || chrono.ElapsedMilliseconds >= 5000 ? 1 : 0; };
        // SQLite ne rappelle pas la progression pendant l’attente d’un verrou.
        int attente = Convert.ToInt32(Lire("PRAGMA busy_timeout")[0][0]);
        if (attente > 100) Verifier(N.sqlite3_busy_timeout(db,100),0);
        N.sqlite3_progress_handler(db,1000,limiter,IntPtr.Zero);
        try {
            if (arret()) throw new ErreurSql(9,"Comptage interrompu.",-1);
            object[] bilan = Lire(sql)[0];
            if (limiter(IntPtr.Zero) != 0) throw new ErreurSql(9,"Comptage interrompu.",-1);
            return Json.Texte(new Hashtable {
                {"correspondances",bilan[0]}, {"gauche",bilan[1]}, {"droite",bilan[2]}
            });
        } catch (ErreurSql) {
            if (chrono.ElapsedMilliseconds >= 5000)
                throw new ErreurSql(9,"Comptage interrompu après cinq secondes.",-1);
            throw;
        } finally {
            N.sqlite3_progress_handler(db,1000,progression,IntPtr.Zero);
            GC.KeepAlive(limiter);
            if (attente > 100) Verifier(N.sqlite3_busy_timeout(db,attente),0);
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
using System.Diagnostics;
using System.Globalization;
using System.Text;

public sealed partial class Connexion {
    internal Hashtable EtatRequete() {
        return new Hashtable {
            {"transaction",N.sqlite3_get_autocommit(db) == 0},
            {"acces",N.sqlite3_txn_state(db,IntPtr.Zero)}
        };
    }

    // Ignorer le préambule pour l’aperçu et les fins de lot sans instruction.
    static int DebutSql(string sql, int i) {
        while (i < sql.Length) {
            if (" \t\n\r\f;\uFEFF".IndexOf(sql[i]) >= 0) { i++; continue; }
            if (i+1 == sql.Length) break;
            if (sql[i] == '-' && sql[i+1] == '-') {
                i = sql.IndexOf('\n',i+2);
                if (i < 0) return sql.Length;
            } else if (sql[i] == '/' && sql[i+1] == '*') {
                i = sql.IndexOf("*/",i+2,StringComparison.Ordinal);
                if (i < 0) return sql.Length;
                i += 2;
            } else break;
        }
        return i;
    }

    int FinSql(string sql, int i) {
        for (int p=i;p<sql.Length;p++) {
            char c = sql[p];
            // Éviter de rescanner de longs littéraux ou commentaires riches en séparateurs.
            if (c == '\'' || c == '"' || c == '\x60' || c == '[') {
                p = sql.IndexOf(c == '[' ? ']' : c,p+1);
                if (p < 0) break;
            } else if (c == '-' && p+1 < sql.Length && sql[p+1] == '-') {
                p = sql.IndexOf('\n',p+2);
                if (p < 0) break;
            } else if (c == '/' && p+1 < sql.Length && sql[p+1] == '*') {
                p = sql.IndexOf("*/",p+2,StringComparison.Ordinal);
                if (p < 0) break;
                p++;
            } else if (c == ';') {
                VerifierAnnulation();
                IntPtr texte = N.Utf8(sql.Substring(i,p+1-i));
                try {
                    int complet = N.sqlite3_complete(texte);
                    if (complet == 1) return p+1;
                    if (complet != 0) throw new ErreurSql(complet,"Découpage SQL impossible.",-1);
                } finally { N.Free(texte); }
            }
        }
        return sql.Length;
    }

    // Ne jamais préparer le SQL qui précède le curseur (PRAGMA, objets absents).
    // Seul sqlite3_complete décide si le point-virgule finit l’instruction.
    void Courante(string sql, int curseur, out int debut, out int fin) {
        debut = fin = 0;
        int i = DebutSql(sql,0);
        while (i < sql.Length) {
            debut = i;
            fin = FinSql(sql,i);
            if (curseur < fin || (curseur == fin && (fin == sql.Length || Char.IsWhiteSpace(sql[fin])))) return;
            i = DebutSql(sql,fin);
        }
        if (fin == 0) throw new ArgumentException("Aucune instruction sous le curseur.");
    }

    internal string ExecuterRequete(string texte, int debut, int fin, bool courante, int plafond, Action<string> envoyer = null) {
        if (plafond < (envoyer == null ? 1 : 0) || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
        if (String.IsNullOrWhiteSpace(texte) || texte.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        if (debut < 0 || fin < debut || fin > texte.Length) throw new ArgumentException("Sélection invalide.");
        var chrono = Stopwatch.StartNew();
        if (courante) Courante(texte,debut,out debut,out fin);
        else if (debut == fin) { debut = 0; fin = texte.Length; }
        string sql = texte.Substring(debut,fin-debut);
        byte[] octets = Encoding.UTF8.GetBytes(sql);
        var jeux = new StringBuilder("{\"jeux\":[");
        var messages = new StringBuilder();
        var mesure = new Stopwatch();
        int depart = 0, indice = 0, sauvegarde = jeux.Length;
        long avant = 0;

        Action<int,Exception> bilan = delegate(int limite, Exception erreur) {
            int premier = DebutSql(sql,indice);
            int suivant = indice + Encoding.UTF8.GetCharCount(octets,depart,limite-depart);
            if (erreur != null && !annule && premier < suivant) {
                // La préparation peut échouer bien avant la fin du lot.
                suivant = FinSql(sql,premier);
            }
            int longueur = Math.Min(120,Math.Max(0,suivant-premier));
            if (longueur > 0 && Char.IsHighSurrogate(sql[premier+longueur-1])) longueur--;
            var message = new Hashtable {
                {"debut",debut+premier}, {"texte",sql.Substring(premier,longueur).TrimEnd()},
                {"dureeMs",mesure.ElapsedMilliseconds},
                {"fin",DateTimeOffset.Now.ToString("o",CultureInfo.InvariantCulture)},
                // changes64 conserve la dernière écriture après un SELECT ou un DDL.
                {"modifications",N.sqlite3_total_changes64(db) == avant ? 0L : N.sqlite3_changes64(db)}
            };
            if (erreur != null) {
                var e = erreur as ErreurSql;
                message["erreur"] = erreur.Message;
                message["code"] = e == null ? 0 : e.Code;
                message["codeEtendu"] = e == null ? 0 : e.CodeEtendu;
                message["position"] = e == null || e.Position < 0 || e.Position > octets.Length
                    ? -1 : debut + Encoding.UTF8.GetCharCount(octets,0,e.Position);
            }
            if (messages.Length > 0) messages.Append(',');
            Json.Ajouter(messages,message);
            indice = suivant;
        };
        try {
            Action<int> debutInstruction =
                delegate(int offset) {
                    depart = offset;
                    sauvegarde = jeux.Length;
                    avant = N.sqlite3_total_changes64(db);
                    mesure.Restart();
                };
            Action<int> finInstruction = delegate(int suite) { bilan(suite,null); };
            if (envoyer == null) EcrireJeux(jeux,sql,null,null,plafond,debutInstruction,finInstruction);
            else DiffuserJeux(jeux,sql,plafond,debutInstruction,finInstruction,envoyer);
        } catch (Exception e) {
            if (!(e is ErreurSql) && !(e is ArgumentException)) throw;
            // Une ligne ou un jeu incomplet ne doit pas invalider les résultats précédents.
            jeux.Length = sauvegarde;
            bilan(octets.Length,e);
        }
        var etat = EtatRequete();
        return jeux.Append("],\"messages\":[").Append(messages)
            .Append("],\"transaction\":").Append((bool)etat["transaction"] ? "true" : "false")
            .Append(",\"acces\":").Append(etat["acces"])
            .Append(",\"dureeMs\":").Append(chrono.ElapsedMilliseconds).Append('}').ToString();
    }

    // Les lignes ne sont jamais accumulées dans le bilan terminal.
    void DiffuserJeux(StringBuilder jeux, string sql, int plafond, Action<int> avant,
                      Action<int> apres, Action<string> envoyer) {
        int numero = 0, taille = 0;
        long nombre = 0;
        string entete = null;
        var lignes = new StringBuilder();
        var delai = Stopwatch.StartNew();
        Action publier = delegate {
            VerifierAnnulation();
            envoyer(entete + lignes + "]}");
            lignes.Clear();
            taille = 0;
            delai.Restart();
        };
        Parcourir(sql,null,null,plafond,
            delegate(IntPtr st,int n) {
                if (n == 0) return;
                string[] noms = new string[n];
                for (int i=0;i<n;i++) noms[i] = N.PtrToStr(N.sqlite3_column_name(st,i));
                if (numero > 0) jeux.Append(',');
                entete = "{\"jeu\":" + numero++ + ",\"colonnes\":" + Json.Texte(noms) + ",\"lignes\":[";
                nombre = 0;
            },
            delegate(IntPtr st,int n) {
                if (taille++ > 0) lignes.Append(',');
                lignes.Append('[');
                for (int i=0;i<n;i++) {
                    if (i>0) lignes.Append(',');
                    Json.Ajouter(lignes,Colonne(st,i));
                    if (lignes.Length > 32*1024*1024) throw new ArgumentException("Ligne trop volumineuse.");
                }
                lignes.Append(']');
                nombre++;
                if (taille >= 512 || lignes.Length >= 262144 || delai.ElapsedMilliseconds >= 80) publier();
            },avant,delegate(int fin) {
                // Parcourir a déjà finalisé l’instruction, même pour le dernier lot partiel.
                if (entete != null) {
                    if (taille > 0) publier();
                    jeux.Append(entete).Append("],\"nombre\":").Append(nombre)
                        .Append(",\"plafondAtteint\":").Append(plafond > 0 && nombre == plafond ? "true}" : "false}");
                    entete = null;
                }
                apres(fin);
            });
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

public static class RequeteFichiers {
    static readonly Encoding Utf8 = new UTF8Encoding(false,true);

    static Hashtable Fichier(string chemin) {
        string nom = Path.GetFileName(chemin);
        if (!Regex.IsMatch(nom,@"\.(sql|txt)\z",RegexOptions.IgnoreCase | RegexOptions.CultureInvariant) ||
            Regex.IsMatch(nom,@"^(con|prn|aux|nul|com[1-9]|lpt[1-9]) *\.",RegexOptions.IgnoreCase))
            throw new ArgumentException("Choisissez un fichier .sql ou .txt.");
        return new Hashtable {{"chemin",chemin},{"nom",nom}};
    }

    public static string Lire(string chemin) {
        var resultat = Fichier(chemin);
        byte[] b = File.ReadAllBytes(chemin);
        int debut = 0;
        Encoding enc = Utf8;
        if (b.Length >= 3 && b[0]==239 && b[1]==187 && b[2]==191) debut = 3;
        else if (b.Length >= 2 && ((b[0]==255 && b[1]==254) || (b[0]==254 && b[1]==255))) {
            enc = new UnicodeEncoding(b[0]==254,false,true);
            debut = 2;
        } else if (b.Length % 2 == 0) {
            // Sans BOM, rechercher les zéros alternés du préambule SQL.
            int pairs = 0, impairs = 0;
            for (int i=0;i<Math.Min(1024,b.Length);i+=2) {
                if (b[i]==0) pairs++;
                if (b[i+1]==0) impairs++;
            }
            if (pairs > 2*impairs || impairs > 2*pairs) enc = new UnicodeEncoding(pairs>impairs,false,true);
        }
        string texte;
        try { texte = enc.GetString(b,debut,b.Length-debut); }
        catch (DecoderFallbackException) {
            if (enc != Utf8 || debut != 0) throw;
            enc = Encoding.GetEncoding(1252);
            texte = enc.GetString(b);
        }
        if (texte.Contains("\0")) throw new ArgumentException("Le fichier contient des caractères nuls.");
        resultat["texte"] = texte;
        resultat["encodage"] = enc.WebName;
        return Json.Texte(resultat);
    }

    public static string Ecrire(string chemin, string texte, bool remplacer) {
        var resultat = Fichier(chemin);
        bool existe = File.Exists(chemin);
        if (existe && !remplacer) {
            resultat["confirmer"] = true;
            return Json.Texte(resultat);
        }
        // Préserver le fichier précédent en cas d’erreur et refuser une création concurrente.
        string temporaire = Path.Combine(Path.GetDirectoryName(chemin),Path.GetRandomFileName());
        var flux = new FileStream(temporaire,FileMode.CreateNew,FileAccess.Write,FileShare.None);
        try {
            using (flux) {
                byte[] octets = Utf8.GetBytes(texte);
                flux.Write(octets,0,octets.Length);
            }
            if (existe) File.Replace(temporaire,chemin,null);
            else File.Move(temporaire,chemin);
        } finally {
            if (File.Exists(temporaire)) File.Delete(temporaire);
        }
        return Json.Texte(resultat);
    }
}
}

namespace PsSqlite {
using System;
using System.Collections;
using System.Collections.Generic;

public sealed partial class Session {
    public string ModifierVue(string nom, string ancien, string sql, long? confirmation) {
        return Planifier(c => c.ModifierVue(nom,ancien,sql,confirmation)).GetAwaiter().GetResult();
    }
}

public sealed partial class Connexion {
    // Conserver les positions exactes pour réécrire seulement les noms déclarés.
    sealed class MotVue {
        public int Debut, Fin;
        public string Valeur;
        public bool Cite;
        public bool Est(string mot) { return !Cite && String.Equals(Valeur,mot,StringComparison.OrdinalIgnoreCase); }
        public string Remplacer(string sql,string nom) {
            return sql.Substring(0,Debut) + Identifiant(nom) + sql.Substring(Fin);
        }
    }

    static IEnumerable<MotVue> MotsVue(string sql) {
        int i = 0;
        while ((i = DebutSql(sql,i)) < sql.Length) {
            int debut = i;
            char c = sql[i++];
            bool cite = "'\"[\x60".IndexOf(c) >= 0;
            string valeur;
            if (cite) {
                char fin = c == '[' ? ']' : c;
                while (true) {
                    int p = sql.IndexOf(fin,i);
                    if (p < 0) throw new ArgumentException("Délimiteur SQL non fermé.");
                    i = p+1;
                    if (c == '[' || i >= sql.Length || sql[i] != fin) break;
                    i++;
                }
                valeur = sql.Substring(debut+1,i-debut-2).Replace(new string(fin,2),fin.ToString());
            } else {
                if (CaractereNom(c)) while (i < sql.Length && CaractereNom(sql[i])) i++;
                valeur = sql.Substring(debut,i-debut);
            }
            yield return new MotVue {Debut=debut,Fin=i,Valeur=valeur,Cite=cite};
        }
    }

    static bool CaractereNom(char c) {
        return c >= 128 || Char.IsLetterOrDigit(c) || c == '_' || c == '$';
    }

    string SelectionVue(string sql) {
        if (String.IsNullOrWhiteSpace(sql) || sql.Contains("\0")) throw new ArgumentException("SQL vide ou invalide.");
        int debut = DebutSql(sql,0), fin = FinSql(sql,debut);
        if (DebutSql(sql,fin) != sql.Length) throw new ArgumentException("Une seule instruction SELECT est attendue.");
        sql = sql.Substring(debut,fin-debut);
        bool premier = true, selection = false;
        int profondeur = 0;
        foreach (var mot in MotsVue(sql)) {
            if (premier && !mot.Est("WITH") && !mot.Est("SELECT")) break;
            premier = false;
            if (mot.Est("(")) profondeur++;
            else if (mot.Est(")")) profondeur--;
            else if (profondeur == 0) {
                if (mot.Est("SELECT")) { selection = true; break; }
                if (mot.Est("DELETE") || mot.Est("UPDATE") || mot.Est("REPLACE") || mot.Est("INSERT") || mot.Est("VALUES")) break;
            }
        }
        if (!selection) throw new ArgumentException("Une seule instruction SELECT ou WITH … SELECT est attendue.");
        using (Preparer(sql)) { } // SQLite valide le texte, sans exécuter la sélection.
        return sql;
    }

    static string RenommerDeclaration(string sql,string nom,bool declencheur) {
        bool suivant = false;
        foreach (var mot in MotsVue(sql)) {
            if (suivant) return mot.Remplacer(sql,nom);
            suivant = mot.Est(declencheur ? "ON" : "VIEW");
        }
        throw new ArgumentException("Définition SQL impossible à relire.");
    }

    void ExecuterDefinition(string sql) {
        using (var instruction = Preparer(sql)) instruction.Avancer();
    }

    internal string ModifierVue(string nom,string ancien,string sql,long? confirmation) {
        if (LectureSeule) throw new InvalidOperationException("Base en lecture seule.");
        if (TransactionOuverte) throw new InvalidOperationException("Terminez la transaction avant de modifier une vue.");
        if (String.IsNullOrWhiteSpace(nom) || nom.Contains("\0")) throw new ArgumentException("Nom de vue invalide.");
        bool renommer = ancien != null;
        string cible = ancien ?? nom;
        Lire("BEGIN IMMEDIATE");
        try {
            long version = (long)Lire("PRAGMA main.schema_version")[0][0];
            string definition = null;
            var objets = Lire("SELECT type,name,tbl_name,sql FROM main.sqlite_schema WHERE type IN ('view','trigger','table')");
            foreach (var r in objets) {
                if ((string)r[0] == "trigger") continue;
                if (MemeNom((string)r[1],cible) && (string)r[0] == "view") definition = (string)r[3];
                else if (MemeNom((string)r[1],nom)) throw new ArgumentException("Ce nom est déjà utilisé.");
            }
            if (renommer && definition == null) throw new ArgumentException("Vue introuvable.");
            string creation = renommer ? RenommerDeclaration(definition,nom,false)
                : "CREATE VIEW main." + Identifiant(nom) + " AS " + SelectionVue(sql);
            var dependances = new List<string>();
            var declencheurs = new List<string>();
            if (definition != null) {
                foreach (var r in objets) {
                    bool trigger = (string)r[0] == "trigger";
                    if (!trigger && ((string)r[0] != "view" || MemeNom((string)r[1],cible))) continue;
                    bool attache = trigger && MemeNom((string)r[2],cible);
                    if (attache) declencheurs.Add((string)r[3]);
                    foreach (var mot in MotsVue((string)r[3])) {
                        if (attache || MemeNom(mot.Valeur,cible)) {
                            dependances.Add((trigger ? "Déclencheur " : "Vue ") + r[1]);
                            break;
                        }
                    }
                }
                if ((!renommer || dependances.Count > 0) && confirmation != version) {
                    AnnulerTransaction();
                    return Json.Texte(new Hashtable {{"confirmer",true},{"version",version},{"dependances",dependances}});
                }
                ExecuterDefinition("DROP VIEW main." + Identifiant(cible));
            }
            ExecuterDefinition(creation);
            using (Preparer("SELECT * FROM main." + Identifiant(nom) + " LIMIT 0")) { }
            foreach (string trigger in declencheurs)
                ExecuterDefinition(renommer ? RenommerDeclaration(trigger,nom,true) : trigger);
            Lire("COMMIT");
            return "{\"confirmer\":false}";
        } catch {
            AnnulerTransaction();
            throw;
        }
    }

    // NOCASE de SQLite ne replie que les lettres ASCII.
    static bool MemeNom(string a,string b) {
        if (a.Length != b.Length) return false;
        for (int i=0;i<a.Length;i++) {
            if (a[i] == b[i]) continue;
            if (a[i] >= 128 || b[i] >= 128 || Char.ToUpperInvariant(a[i]) != Char.ToUpperInvariant(b[i])) return false;
        }
        return true;
    }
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
    string comptage;
    volatile bool arretComptage;

    public System.Threading.Tasks.Task<string> LancerComptageJointures(string jeton, string gauche,
            string droite, string[] clesG, string[] clesD) {
        Guid id;
        if (!Guid.TryParseExact(jeton,"D",out id)) throw new ArgumentException("Identifiant de comptage invalide.");
        lock (verrou) {
            // Ne pas placer le contrôle derrière une requête de durée inconnue.
            if (travaux != 0) throw new InvalidOperationException("Session occupée. Réessayez après l’exécution.");
            comptage = jeton;
            arretComptage = false;
            return Planifier(c => {
                try { return c.CompterJointure(gauche,droite,clesG,clesD,() => arretComptage); }
                finally { lock (verrou) comptage = null; }
            });
        }
    }

    public bool ArreterComptageJointures(string jeton) {
        lock (verrou) {
            if (jeton == null || comptage != jeton) return false;
            arretComptage = true;
            return true;
        }
    }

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

namespace PsSqlite {
using System;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.IO;
using System.Text;
using System.Threading.Tasks;

public sealed partial class Session {
    // Seules les bases de l’explorateur sont dans le registre HTTP commun.
    readonly Dictionary<string,Session> requetes = new Dictionary<string,Session>();

    public Session OuvrirRequete() {
        var onglet = new Session(Chemin,LectureSeule,false);
        lock (verrou) {
            if (!fermeture) {
                requetes.Add(onglet.Id,onglet);
                return onglet;
            }
        }
        onglet.Dispose();
        throw new InvalidOperationException("Base fermée.");
    }

    public Session TrouverRequete(string id) {
        lock (verrou) {
            Session onglet;
            return id != null && requetes.TryGetValue(id,out onglet) ? onglet : null;
        }
    }

    public void FermerRequete(string id) {
        Session onglet;
        lock (verrou) {
            if (!requetes.TryGetValue(id,out onglet)) return;
            requetes.Remove(id);
        }
        onglet.Dispose();
    }

    partial void VerifierRequetes(ref string motif) {
        foreach (var onglet in requetes.Values) {
            motif = onglet.ObstacleArret();
            if (motif != null) return;
        }
    }

    partial void InterrompreRequetes() {
        foreach (var onglet in requetes.Values) onglet.CommencerFermeture();
    }

    partial void FermerRequetes() {
        Session[] reste;
        lock (verrou) {
            reste = new List<Session>(requetes.Values).ToArray();
            requetes.Clear();
        }
        foreach (var onglet in reste) onglet.Dispose();
    }

    public Task<string> LancerRequete(string sql, int debut, int fin, bool courante, int plafond) {
        return Planifier(c => c.ExecuterRequete(sql,debut,fin,courante,plafond));
    }

    // Le thread SQLite peut finaliser indépendamment des dernières écritures HTTP.
    // La file bornée évite d’accumuler les données d’un navigateur lent.
    public void DiffuserRequete(string sql, int debut, int fin, bool courante, int plafond, Stream sortie) {
        using (var lots = new BlockingCollection<string>(4)) {
            var travail = Planifier(c => c.ExecuterRequete(sql,debut,fin,courante,plafond,delegate(string paquet) {
                while (!lots.TryAdd(paquet,50)) c.VerifierAnnulation();
            }));
            var termine = travail.ContinueWith(delegate(Task<string> t) { lots.CompleteAdding(); },
                                 TaskContinuationOptions.ExecuteSynchronously);
            Action<string> ecrire = delegate(string paquet) {
                byte[] octets = Encoding.UTF8.GetBytes(paquet + "\n");
                sortie.Write(octets,0,octets.Length);
                sortie.Flush();
            };
            try {
                foreach (string lot in lots.GetConsumingEnumerable()) ecrire(lot);
                ecrire(travail.GetAwaiter().GetResult());
            } finally {
                if (!travail.IsCompleted) {
                    Interrompre();
                }
                termine.GetAwaiter().GetResult();
            }
        }
    }

    public string EtatRequete() {
        return Planifier(c => Json.Texte(c.EtatRequete())).GetAwaiter().GetResult();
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
$admise = $arreter = $false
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
        'sql' { '.sql','.txt' }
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
    $cle = "$methode $route"
    if ($cle -notin 'POST /api/arret','POST /api/presence') {
        $admise = $Etat.Cycle.Entrer()
        if (!$admise) { Write-PsSqliteErreur 503 "Serveur en cours d’arrêt."; return }
    }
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

    if ($cle -eq 'POST /api/presence') {
        $Etat.Cycle.Presence()
        Send-PsSqlite 200 '{}'
        return
    }
    if ($cle -eq 'POST /api/arret') {
        $motif = $Etat.Cycle.DemanderArret($sessions,$null)
        if ($motif) { Write-PsSqliteErreur 409 $motif; return }
        $arreter = $true
        Send-PsSqlite 200 '{}'
        return
    }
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
    if ($admise) { $Etat.Cycle.Sortir() }
    try { $rep.Close() } catch { }
    # La boucle d'écoute peut maintenant libérer le préfixe HTTP.
    if ($arreter) { $Etat.Arret.Cancel() }
}
'@
$modulesServeur = [ordered]@{}
$modulesServeur["a-propos"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9hLXByb3BvcycgewogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5BUHJvcG9zXTo6SW5mbygpKQp9DQo="))
$modulesServeur["edition-donnees"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvZWRpdGlvbi1kb25uZWVzJyB7CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgIGlmICgkY29ycHMudGFibGUgLWlzbm90IFtzdHJpbmddIC1vciAkY29ycHMuYWN0aW9uIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGFibGUgZXQgb3DDqXJhdGlvbiBhdHRlbmR1ZXMuJyB9CiAgICBpZiAoJGNvcnBzLmFjdGlvbiAtY25vdGluICdsaXJlJywncmVjaGFyZ2VyJyAtYW5kICgkRXRhdC5MZWN0dXJlU2V1bGUgLW9yICRzLkxlY3R1cmVTZXVsZSkpIHsKICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Jhc2Ugb3V2ZXJ0ZSBlbiBsZWN0dXJlIHNldWxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgICRwbGFmb25kID0gMjAwCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5wbGFmb25kKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5wbGFmb25kIC1pc25vdCBbaW50XSAtYW5kICRjb3Jwcy5wbGFmb25kIC1pc25vdCBbbG9uZ10pIHsgdGhyb3cgJ1BsYWZvbmQgZW50aWVyIGF0dGVuZHUuJyB9CiAgICAgICAgJHBsYWZvbmQgPSBbaW50XSRjb3Jwcy5wbGFmb25kCiAgICB9CiAgICBpZiAoJGNvcnBzLmFjdGlvbiAtY25lICdsaXJlJyAtYW5kICRjb3Jwcy52ZXJzaW9uIC1pc25vdCBbbG9uZ10gLWFuZCAkY29ycHMudmVyc2lvbiAtaXNub3QgW2ludF0pIHsKICAgICAgICB0aHJvdyAnVmVyc2lvbiBkdSBzY2jDqW1hIGF0dGVuZHVlLicKICAgIH0KICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnb3JpZ2luZScsJ3NhaXNpZXMnKSB7CiAgICAgICAgaWYgKCRudWxsIC1lcSAkY29ycHMuJGNoYW1wKSB7IGNvbnRpbnVlIH0KICAgICAgICBpZiAoJGNvcnBzLiRjaGFtcCAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSBjZWxsdWxlcyBhdHRlbmR1LicgfQogICAgICAgIGZvcmVhY2ggKCR2YWxldXIgaW4gJGNvcnBzLiRjaGFtcCkgewogICAgICAgICAgICBpZiAoJHZhbGV1ciAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0NlbGx1bGUgaW52YWxpZGUuJyB9CiAgICAgICAgfQogICAgfQogICAgJGpzb24gPSAkcy5FZGl0ZXJEb25uZWVzKCRjb3Jwcy50YWJsZSwkY29ycHMuYWN0aW9uLCRwbGFmb25kLFtsb25nXSRjb3Jwcy52ZXJzaW9uLCRjb3Jwcy5vcmlnaW5lLCRjb3Jwcy5zYWlzaWVzKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJGpzb24KfQo="))
$modulesServeur["import-csv"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("JHRyYWl0ZW1lbnQgPSB7CiAgICAkaWQgPSBpZiAoJG1ldGhvZGUgLWVxICdHRVQnKSB7ICRyLlF1ZXJ5U3RyaW5nWydpZCddIH0gZWxzZSB7ICRjb3Jwcy5pZCB9CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRpZCAtb3IgISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkb3BlcmF0aW9uID0gJHJvdXRlLlN1YnN0cmluZygnL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJy5MZW5ndGgpCiAgICBpZiAoJG9wZXJhdGlvbiAtaW4gJ3Byb2dyZXNzaW9uJywnYW5udWxlcicsJ3JlamV0cycpIHsKICAgICAgICAkbnVtZXJvID0gaWYgKCRtZXRob2RlIC1lcSAnR0VUJykgeyAkci5RdWVyeVN0cmluZ1sndHJhdmFpbCddIH0gZWxzZSB7ICRjb3Jwcy50cmF2YWlsIH0KICAgICAgICAkdHJhdmFpbCA9ICRzLlRyb3V2ZXJJbXBvcnRDc3YoW3N0cmluZ10kbnVtZXJvKQogICAgICAgIGlmICghJHRyYXZhaWwpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdJbXBvcnQgaW50cm91dmFibGUuJzsgcmV0dXJuIH0KICAgICAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2FubnVsZXInKSB7CiAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7YW5udWxhdGlvbj0kdHJhdmFpbC5Bbm51bGVyKCl9KSkKICAgICAgICB9IGVsc2VpZiAoJG9wZXJhdGlvbiAtZXEgJ3Byb2dyZXNzaW9uJykgewogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZSgkdHJhdmFpbC5CaWxhbigpKSkKICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAkZmx1eCA9ICR0cmF2YWlsLk91dnJpclJlamV0cygpCiAgICAgICAgICAgIGlmICghJGZsdXgpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdGaWNoaWVyIGRlIHJlamV0cyBpbmRpc3BvbmlibGUuJzsgcmV0dXJuIH0KICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICRyZXAuU3RhdHVzQ29kZSA9IDIwMAogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50VHlwZSA9ICd0ZXh0L2NzdjsgY2hhcnNldD11dGYtOCcKICAgICAgICAgICAgICAgICRyZXAuSGVhZGVyc1snQ29udGVudC1EaXNwb3NpdGlvbiddID0gJ2F0dGFjaG1lbnQ7IGZpbGVuYW1lPSJyZWpldHMtaW1wb3J0LWNzdi5jc3YiJwogICAgICAgICAgICAgICAgJHJlcC5Db250ZW50TGVuZ3RoNjQgPSAkZmx1eC5MZW5ndGgKICAgICAgICAgICAgICAgICRmbHV4LkNvcHlUbygkcmVwLk91dHB1dFN0cmVhbSkKICAgICAgICAgICAgfSBmaW5hbGx5IHsgJGZsdXguRGlzcG9zZSgpIH0KICAgICAgICB9CiAgICAgICAgcmV0dXJuCiAgICB9CgogICAgaWYgKCRvcGVyYXRpb24gLWVxICd0YWJsZXMnKSB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5EZXN0aW5hdGlvbnNDc3YoKSk7IHJldHVybiB9CiAgICBpZiAoJG9wZXJhdGlvbiAtZXEgJ2NvbG9ubmVzJykgeyBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuQ29sb25uZXNEZXN0aW5hdGlvbkNzdigkci5RdWVyeVN0cmluZ1sndGFibGUnXSkpOyByZXR1cm4gfQogICAgaWYgKCRvcGVyYXRpb24gLWVxICdkZW1hcnJlcicgLWFuZCAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICJM4oCZaW1wb3J0IGV4aWdlIHVuZSBiYXNlIG91dmVydGUgZW4gw6ljcml0dXJlLiIKICAgICAgICByZXR1cm4KICAgIH0KCiAgICAkY2hlbWluID0gaWYgKCRjb3Jwcy5jaGVtaW4pIHsgR2V0LVBzU3FsaXRlQ2hlbWluICRjb3Jwcy5jaGVtaW4gfQogICAgJG9wdGlvbnMgPSBAe30KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLm9wdGlvbnMpIHsKICAgICAgICBpZiAoJGNvcnBzLm9wdGlvbnMgLWlzbm90IFtQU0N1c3RvbU9iamVjdF0pIHsgdGhyb3cgJ0xlcyBvcHRpb25zIENTViBkb2l2ZW50IGZvcm1lciB1biBvYmpldCBKU09OLicgfQogICAgICAgIGZvcmVhY2ggKCRwIGluICRjb3Jwcy5vcHRpb25zLlBTT2JqZWN0LlByb3BlcnRpZXMpIHsgJG9wdGlvbnNbJHAuTmFtZV0gPSAkcC5WYWx1ZSB9CiAgICB9CiAgICBzd2l0Y2ggKCRvcGVyYXRpb24pIHsKICAgICAgICAnYXBlcmN1JyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkY29ycHMubm9tLCRvcHRpb25zKSkgfQogICAgICAgICdwbGFuJyB7IFNlbmQtUHNTcWxpdGUgMjAwICgkcy5QbGFuSW1wb3J0Q3N2KCRjaGVtaW4sJGNvcnBzLnRlbGV2ZXJzZW1lbnQsJG9wdGlvbnMpKSB9CiAgICAgICAgJ2RlbWFycmVyJyB7CiAgICAgICAgICAgICR0cmF2YWlsID0gJHMuRGVtYXJyZXJJbXBvcnRDc3YoJGNoZW1pbiwkY29ycHMudGVsZXZlcnNlbWVudCwkb3B0aW9ucywkRXRhdC5SYWNpbmVUZWxldmVyc2VtZW50cykKICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoJHRyYXZhaWwuQmlsYW4oKSkpCiAgICAgICAgfQogICAgfQp9Cgpmb3JlYWNoICgkbm9tIGluICd0YWJsZXMnLCdjb2xvbm5lcycsJ3Byb2dyZXNzaW9uJywncmVqZXRzJykgewogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgIi9hcGkvbW9kdWxlcy9pbXBvcnQtY3N2LyRub20iICR0cmFpdGVtZW50Cn0KZm9yZWFjaCAoJG5vbSBpbiAnYXBlcmN1JywncGxhbicsJ2RlbWFycmVyJywnYW5udWxlcicpIHsKICAgIFJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAiL2FwaS9tb2R1bGVzL2ltcG9ydC1jc3YvJG5vbSIgJHRyYWl0ZW1lbnQKfQ=="))
$modulesServeur["jointures"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvY2FwYWNpdGVzJyB7DQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Db25uZXhpb25dOjpDYXBhY2l0ZXNKb2ludHVyZXMoKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2NvbXB0ZXInIHsNCiAgICAkcyA9ICRudWxsDQogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgew0KICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1Nlc3Npb24gaW50cm91dmFibGUuJw0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgaWYgKCRjb3Jwcy5qZXRvbiAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ0lkZW50aWZpYW50IGRlIGNvbXB0YWdlIGF0dGVuZHUuJyB9DQogICAgaWYgKCRjb3Jwcy5hcnJldGVyIC1pcyBbYm9vbF0gLWFuZCAkY29ycHMuYXJyZXRlcikgew0KICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9JHMuQXJyZXRlckNvbXB0YWdlSm9pbnR1cmVzKCRjb3Jwcy5qZXRvbil9KSkNCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIGlmICgkY29ycHMucGFpcmVzIC1pc25vdCBbYXJyYXldIC1vciAhJGNvcnBzLnBhaXJlcy5Db3VudCkgeyB0aHJvdyAnUGFpcmVzIGRlIGNvbG9ubmVzIGF0dGVuZHVlcy4nIH0NCiAgICBmb3JlYWNoICgkZWxlbWVudCBpbiBAKCRjb3JwcykgKyAkY29ycHMucGFpcmVzKSB7DQogICAgICAgIGlmICgkZWxlbWVudC5nYXVjaGUgLWlzbm90IFtzdHJpbmddIC1vciAkZWxlbWVudC5kcm9pdGUgLWlzbm90IFtzdHJpbmddKSB7DQogICAgICAgICAgICB0aHJvdyAnTm9tcyBkZXMgdGFibGVzIG91IGNvbG9ubmVzIGludmFsaWRlcy4nDQogICAgICAgIH0NCiAgICB9DQogICAgJHRhY2hlID0gJHMuTGFuY2VyQ29tcHRhZ2VKb2ludHVyZXMoJGNvcnBzLmpldG9uLCRjb3Jwcy5nYXVjaGUsJGNvcnBzLmRyb2l0ZSwNCiAgICAgICAgW3N0cmluZ1tdXSRjb3Jwcy5wYWlyZXMuZ2F1Y2hlLFtzdHJpbmdbXV0kY29ycHMucGFpcmVzLmRyb2l0ZSkNCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHRhY2hlLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2V4cG9ydCcgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnZhbGV1cnMgLWFuZCAkY29ycHMudmFsZXVycyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSB2YWxldXJzIGF0dGVuZHUuJyB9DQogICAgJHNlcGFyYXRldXIgPSAnOycNCiAgICAkYm9tID0gJHRydWUNCiAgICAkZW5jb2RhZ2UgPSAndXRmOCcNCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5zZXBhcmF0ZXVyKSB7DQogICAgICAgIGlmICgkY29ycHMuc2VwYXJhdGV1ciAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1PDqXBhcmF0ZXVyIENTViBhdHRlbmR1LicgfQ0KICAgICAgICAkc2VwYXJhdGV1ciA9ICRjb3Jwcy5zZXBhcmF0ZXVyDQogICAgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmJvbSkgew0KICAgICAgICBpZiAoJGNvcnBzLmJvbSAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdPcHRpb24gQk9NIGJvb2zDqWVubmUgYXR0ZW5kdWUuJyB9DQogICAgICAgICRib20gPSAkY29ycHMuYm9tDQogICAgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmVuY29kYWdlKSB7DQogICAgICAgIGlmICgkY29ycHMuZW5jb2RhZ2UgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdFbmNvZGFnZSBDU1YgYXR0ZW5kdS4nIH0NCiAgICAgICAgJGVuY29kYWdlID0gJGNvcnBzLmVuY29kYWdlDQogICAgfQ0KICAgICR0aWNrZXQgPSAkcy5QcmVwYXJlckV4cG9ydEpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRzZXBhcmF0ZXVyLCRib20sJGVuY29kYWdlKQ0KICAgIFNlbmQtUHNTcWxpdGUgMjAwIChbUHNTcWxpdGUuSnNvbl06OlRleHRlKEB7dGlja2V0PSR0aWNrZXR9KSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvZXhwb3J0JyB7DQogICAgJHMgPSAkbnVsbA0KICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kci5RdWVyeVN0cmluZ1snaWQnXSxbcmVmXSRzKSkgew0KICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1Nlc3Npb24gaW50cm91dmFibGUuJw0KICAgICAgICByZXR1cm4NCiAgICB9DQogICAgJGV4cG9ydCA9ICRzLlJldGlyZXJFeHBvcnRKb2ludHVyZXMoJHIuUXVlcnlTdHJpbmdbJ3RpY2tldCddKQ0KICAgIGlmICghJGV4cG9ydCkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ1TDqWzDqWNoYXJnZW1lbnQgaW50cm91dmFibGUgb3UgZXhwaXLDqS4nOyByZXR1cm4gfQ0KDQogICAgJHJlcC5TdGF0dXNDb2RlID0gMjAwDQogICAgJHJlcC5Db250ZW50VHlwZSA9ICJ0ZXh0L2NzdjsgY2hhcnNldD0kKCRleHBvcnQuSmV1Q2FyYWN0ZXJlcykiDQogICAgJHJlcC5IZWFkZXJzWydDb250ZW50LURpc3Bvc2l0aW9uJ10gPSAnYXR0YWNobWVudDsgZmlsZW5hbWU9InJlc3VsdGF0cy5jc3YiJw0KICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQ0KICAgIHRyeSB7DQogICAgICAgICRzLkVjcmlyZUV4cG9ydEpvaW50dXJlcygkZXhwb3J0LCRyZXAuT3V0cHV0U3RyZWFtKQ0KICAgIH0gY2F0Y2ggew0KICAgICAgICBpZiAoJGV4cG9ydC5Db21tZW5jZSkgew0KICAgICAgICAgICAgJHJlcC5BYm9ydCgpDQogICAgICAgICAgICByZXR1cm4NCiAgICAgICAgfQ0KICAgICAgICAkcmVwLkhlYWRlcnMuUmVtb3ZlKCdDb250ZW50LURpc3Bvc2l0aW9uJykNCiAgICAgICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICRmYWxzZQ0KICAgICAgICB0aHJvdw0KICAgIH0NCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL3Z1ZScgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpIHsNCiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDAzICdDcsOpYXRpb24gZGUgdnVlIGludGVyZGl0ZSBlbiBsZWN0dXJlIHNldWxlLicNCiAgICAgICAgcmV0dXJuDQogICAgfQ0KICAgIGlmICgkY29ycHMuY29uZmlybWF0aW9uIC1pc25vdCBbYm9vbF0gLW9yICEkY29ycHMuY29uZmlybWF0aW9uKSB7DQogICAgICAgIHRocm93ICdDb25maXJtZXogbGEgY3LDqWF0aW9uIGRlIGxhIHZ1ZS4nDQogICAgfQ0KICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSAtb3IgJGNvcnBzLm5vbSAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ05vbSBldCB0ZXh0ZSBTUUwgYXR0ZW5kdXMuJyB9DQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMudmFsZXVycyAtYW5kICRjb3Jwcy52YWxldXJzIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICdUYWJsZWF1IGRlIHZhbGV1cnMgYXR0ZW5kdS4nIH0NCiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuRW5yZWdpc3RyZXJWdWVKb2ludHVyZXMoJGNvcnBzLm5vbSwkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzKSkNCn0NCg0KUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2FwZXJjdScgew0KICAgICRzID0gJG51bGwNCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7DQogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nDQogICAgICAgIHJldHVybg0KICAgIH0NCiAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQ0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnZhbGV1cnMgLWFuZCAkY29ycHMudmFsZXVycyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSB2YWxldXJzIGF0dGVuZHUuJyB9DQogICAgJHBsYWZvbmQgPSAxMDAwDQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMucGxhZm9uZCkgew0KICAgICAgICBpZiAoJGNvcnBzLnBsYWZvbmQgLWlzbm90IFtpbnRdIC1hbmQgJGNvcnBzLnBsYWZvbmQgLWlzbm90IFtsb25nXSkgeyB0aHJvdyAnUGxhZm9uZCBlbnRpZXIgYXR0ZW5kdS4nIH0NCiAgICAgICAgJHBsYWZvbmQgPSBbaW50XSRjb3Jwcy5wbGFmb25kDQogICAgfQ0KICAgIFNlbmQtUHNTcWxpdGUgMjAwICgkcy5BcGVyY3VKb2ludHVyZXMoJGNvcnBzLnNxbCwkY29ycHMudmFsZXVycywkcGxhZm9uZCkpDQp9DQo="))
$modulesServeur["requete"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAnb3V2cmlyJywnZXhlY3V0ZXInLCdldGF0JywnaW50ZXJyb21wcmUnLCdmZXJtZXInLCdsaXJlLWZpY2hpZXInLCdlbnJlZ2lzdHJlcicsJ3Z1ZScpIHsKICAgIFJlZ2lzdGVyLVBzU3FsaXRlUm91dGUgUE9TVCAiL2FwaS9tb2R1bGVzL3JlcXVldGUvJG9wZXJhdGlvbiIgewogICAgICAgICRiYXNlUmVxdWV0ZSA9ICRudWxsCiAgICAgICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRiYXNlUmVxdWV0ZSkpIHsKICAgICAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdCYXNlIGludHJvdXZhYmxlLicKICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgfQogICAgICAgICRhY3Rpb25SZXF1ZXRlID0gJHIuVXJsLkFic29sdXRlUGF0aC5TcGxpdCgnLycpWy0xXQogICAgICAgIGlmICgkYWN0aW9uUmVxdWV0ZSAtZXEgJ291dnJpcicpIHsKICAgICAgICAgICAgJG9uZ2xldCA9ICRiYXNlUmVxdWV0ZS5PdXZyaXJSZXF1ZXRlKCkKICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoJG9uZ2xldC5JbmZvKCkpKQogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgaWYgKCRhY3Rpb25SZXF1ZXRlIC1lcSAndnVlJykgewogICAgICAgICAgICBpZiAoJGJhc2VSZXF1ZXRlLkxlY3R1cmVTZXVsZSkgeyBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Jhc2UgZW4gbGVjdHVyZSBzZXVsZS4nOyByZXR1cm4gfQogICAgICAgICAgICBpZiAoJGNvcnBzLm5vbSAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ05vbSBkZSB2dWUgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgJHZlcnNpb24gPSAkY29ycHMudmVyc2lvbgogICAgICAgICAgICBpZiAoJG51bGwgLW5lICR2ZXJzaW9uIC1hbmQgJHZlcnNpb24gLWlzbm90IFtsb25nXSAtYW5kICR2ZXJzaW9uIC1pc25vdCBbaW50XSkgeyB0aHJvdyAnVmVyc2lvbiBpbnZhbGlkZS4nIH0KICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkY29ycHMuYW5jaWVuKSB7CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLmFuY2llbiAtaXNub3QgW3N0cmluZ10gLW9yICEkY29ycHMuYW5jaWVuKSB7IHRocm93ICdOb20gZGUgdnVlIGF0dGVuZHUuJyB9CiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAkYmFzZVJlcXVldGUuTW9kaWZpZXJWdWUoJGNvcnBzLm5vbSwkY29ycHMuYW5jaWVuLCcnLCR2ZXJzaW9uKQogICAgICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBTUUwgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICRiYXNlUmVxdWV0ZS5Nb2RpZmllclZ1ZSgkY29ycHMubm9tLFtOdWxsU3RyaW5nXTo6VmFsdWUsJGNvcnBzLnNxbCwkdmVyc2lvbikKICAgICAgICAgICAgfQogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICAgICAgJG9uZ2xldCA9ICRiYXNlUmVxdWV0ZS5Ucm91dmVyUmVxdWV0ZShbc3RyaW5nXSRjb3Jwcy5vbmdsZXQpCiAgICAgICAgaWYgKCEkb25nbGV0KSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnT25nbGV0IGludHJvdXZhYmxlLic7IHJldHVybiB9CiAgICAgICAgc3dpdGNoICgkYWN0aW9uUmVxdWV0ZSkgewogICAgICAgICAgICAnbGlyZS1maWNoaWVyJyB7CiAgICAgICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLlJlcXVldGVGaWNoaWVyc106OkxpcmUoKEdldC1Qc1NxbGl0ZUNoZW1pbiAkY29ycHMuY2hlbWluKSkpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgJ2VucmVnaXN0cmVyJyB7CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLnRleHRlIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnJlbXBsYWNlciAtYW5kICRjb3Jwcy5yZW1wbGFjZXIgLWlzbm90IFtib29sXSkgeyB0aHJvdyAnQ29uZmlybWF0aW9uIGludmFsaWRlLicgfQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5SZXF1ZXRlRmljaGllcnNdOjpFY3JpcmUoKEdldC1Qc1NxbGl0ZUNoZW1pbiAkY29ycHMuY2hlbWluKSwkY29ycHMudGV4dGUsW2Jvb2xdJGNvcnBzLnJlbXBsYWNlcikpCiAgICAgICAgICAgIH0KICAgICAgICAgICAgJ2Zlcm1lcicgewogICAgICAgICAgICAgICAgJGJhc2VSZXF1ZXRlLkZlcm1lclJlcXVldGUoJG9uZ2xldC5JZCkKICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICd7fScKICAgICAgICAgICAgfQogICAgICAgICAgICAnaW50ZXJyb21wcmUnIHsgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHtpbnRlcnJvbXB1PSRvbmdsZXQuSW50ZXJyb21wcmUoKX0pKSB9CiAgICAgICAgICAgICdldGF0JyB7IFNlbmQtUHNTcWxpdGUgMjAwICRvbmdsZXQuRXRhdFJlcXVldGUoKSB9CiAgICAgICAgICAgICdleGVjdXRlcicgewogICAgICAgICAgICAgICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdUZXh0ZSBTUUwgYXR0ZW5kdS4nIH0KICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnZGVidXQnLCdmaW4nLCdwbGFmb25kJykgewogICAgICAgICAgICAgICAgICAgICR2ID0gJGNvcnBzLiRjaGFtcAogICAgICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJHYgLWFuZCAkdiAtaXNub3QgW2xvbmddIC1hbmQgJHYgLWlzbm90IFtpbnRdKSB7IHRocm93ICJFbnRpZXIgYXR0ZW5kdSBwb3VyICRjaGFtcC4iIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmNvdXJhbnRlIC1hbmQgJGNvcnBzLmNvdXJhbnRlIC1pc25vdCBbYm9vbF0pIHsgdGhyb3cgIk1vZGUgZOKAmWV4w6ljdXRpb24gaW52YWxpZGUuIiB9CiAgICAgICAgICAgICAgICAkcGxhZm9uZCA9IGlmICgkbnVsbCAtZXEgJGNvcnBzLnBsYWZvbmQpIHsgMTAwMCB9IGVsc2UgeyBbaW50XSRjb3Jwcy5wbGFmb25kIH0KICAgICAgICAgICAgICAgICRmaW4gPSBpZiAoJG51bGwgLWVxICRjb3Jwcy5maW4pIHsgW2ludF0kY29ycHMuZGVidXQgfSBlbHNlIHsgW2ludF0kY29ycHMuZmluIH0KICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLmZsdXggLWFuZCAkY29ycHMuZmx1eCAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICdNb2RlIGRlIGxlY3R1cmUgaW52YWxpZGUuJyB9CiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLmZsdXgpIHsKICAgICAgICAgICAgICAgICAgICBpZiAoJG51bGwgLWVxICRjb3Jwcy5wbGFmb25kKSB7ICRwbGFmb25kID0gMCB9CiAgICAgICAgICAgICAgICAgICAgZWxzZWlmICgkcGxhZm9uZCAtbHQgMSAtb3IgJHBsYWZvbmQgLWd0IDEwMDAwMCkgeyB0aHJvdyAnUGxhZm9uZCBob3JzIGxpbWl0ZXMuJyB9CiAgICAgICAgICAgICAgICAgICAgJGRlYnV0ID0gW2ludF0kY29ycHMuZGVidXQKICAgICAgICAgICAgICAgICAgICBpZiAoISRjb3Jwcy5jb3VyYW50ZSkgewogICAgICAgICAgICAgICAgICAgICAgICAjIEVuIGZsdXgsIGxlIGNsaWVudCBlbnZvaWUgdW5pcXVlbWVudCBsZSBmcmFnbWVudCBldCBzZXMgY29vcmRvbm7DqWVzIGTigJlvcmlnaW5lLgogICAgICAgICAgICAgICAgICAgICAgICBpZiAoJGZpbiAtbmUgJGRlYnV0IC1hbmQgKCRkZWJ1dCAtbHQgMCAtb3IgKCRmaW4tJGRlYnV0KSAtbmUgJGNvcnBzLnNxbC5MZW5ndGgpKSB7IHRocm93ICdTw6lsZWN0aW9uIGludmFsaWRlLicgfQogICAgICAgICAgICAgICAgICAgICAgICAkZGVidXQgPSAkZmluID0gMAogICAgICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgICAgICAkcmVwLlN0YXR1c0NvZGUgPSAyMDAKICAgICAgICAgICAgICAgICAgICAkcmVwLkNvbnRlbnRUeXBlID0gJ2FwcGxpY2F0aW9uL3gtbmRqc29uOyBjaGFyc2V0PXV0Zi04JwogICAgICAgICAgICAgICAgICAgICRyZXAuU2VuZENodW5rZWQgPSAkdHJ1ZQogICAgICAgICAgICAgICAgICAgIHRyeSB7ICRvbmdsZXQuRGlmZnVzZXJSZXF1ZXRlKCRjb3Jwcy5zcWwsJGRlYnV0LCRmaW4sW2Jvb2xdJGNvcnBzLmNvdXJhbnRlLCRwbGFmb25kLCRyZXAuT3V0cHV0U3RyZWFtKSB9CiAgICAgICAgICAgICAgICAgICAgY2F0Y2ggeyAkcmVwLlNlbmRDaHVua2VkID0gJGZhbHNlOyB0aHJvdyB9CiAgICAgICAgICAgICAgICAgICAgcmV0dXJuCiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICAkdHJhdmFpbCA9ICRvbmdsZXQuTGFuY2VyUmVxdWV0ZSgkY29ycHMuc3FsLFtpbnRdJGNvcnBzLmRlYnV0LCRmaW4sW2Jvb2xdJGNvcnBzLmNvdXJhbnRlLCRwbGFmb25kKQogICAgICAgICAgICAgICAgU2VuZC1Qc1NxbGl0ZSAyMDAgJHRyYXZhaWwuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpCiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9Cn0K"))
$chrono.Restart()
$fichiers = @{}
$utf8 = [Text.Encoding]::UTF8
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/application.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/application.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAI1U227bOBB9z1cIDQrE22XXcrJdh0KLBRYI+gF9K/pAkUOLCEWqJGWnW/TfOyR1iyMXtQFJ5NzPnJm3/qsm3PYaeueL71dFQUi8am2g11v8PTxUwxVvmDJArx8e4v10a9sWTGDKQTTYR9HkRVrDg7ImG82ubAeOBQxJr/fb+B8FAZ5C8pOcoHmg5V339Neu7J6KI3M3hHRWKw4YV8CmSioEBYrhW6sDC70DT401ED1wq62j2XDyj2Y1448HZ3sjBiH6EcT3TjIe5YHVxKv/gd5VVz+uPgsWGAkNtPD+lbdt7eDVl+Ltr6Db39ZMynPopLy/29er0N3fiX/2t2vQoVEp9yvQ1WXN+f4MOrmT72Qds36eXzqZlPufKxIlMBMlI4zF94uwDU6xwhUlvJ1VcsUrWlmwUJxBWNOepbPJCM2K/iialSe8VrQn2awOQg3KQvlOs29UanhCnuGTllXRKkMaUIcm0G0+nZQITTwMHg62D0HBCHOCDt111qvUTweaBXWEqrBHcFLbE22UQPhfekCz7J0zzW9y3rxRUiLFN8UfRcmb4k2xwwG5SOmOGQOsj3LrBDjiUu5xnDwOkhiGKgo3LxP4INQxl2H6Fpw9wzDVRnZxXvCLMJw/rC8GqIreYzAPGnjI07jqfAkMqzGjPqDmkOO2Q+BPDTaE+A7nknYOhR0TQpkDCbYbVAbHI9Jjq0ayKmeVWzYjPpkDlmZ2JfyLkGkPKdOAU+HXK2deHKM6hmiZOygTKTLknvIuyl1MPrclChcYapAYSCDr8w7QwU0TnetJwCkTEGQ44oSM8S/Cns0GzAcGx616Bt8zbJTxkHieWVhut6+r0TYfsPBYbI408Zn1wc7bNzhmEEyHWVYFx3cgv7GWl1ZXqylSmutcboKPmJuO+X1CpWf+JsmFginFaefQWI3tWOX57eaSqbS89+SovKp1ZCAyXOOSI1bKCCDZLWBGG8dU3J+JRwm+8naF6eTkWDeDmo6UmW8n5NXc1mkux3WlTApda8sflwvqb95UAxPHHRBvxmlaXP3eovi3xVXJihtpHQeRO+op43G1bRJ7nrN1zG8k5SA/Z92A+3/MHJnPTfyB7f8JJj93iacIAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/editeur-sql.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/editeur-sql.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/grille.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/icones.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ2UwW7cIBCG75HyDoRzvCi3qrL3lkOlHhKlL0Bhdj0JBjKMne7bF6+7qus67GpPiOH7+X8Gm/rOBsOHCKLlzm1v6nEQTvt9I3ckxwJom4cOWAvTakrAjex5V32Rp7LXHTRyQPiIgVgKEzyDz9gHWm4bCwMaqI6Te4EeGbWrktEOmodxE4f+TRC4RmKWStES7BppNeuv9+M6IzvYPr1UL8/fv/14rNVUmAsTHxykFoBP8piq9O6QYWNSkmdgHaNDoxmDvwQHm/ftaTQ44epPn34Ge8iDxUGgbSRpgx7ktla5kuvJEEYWicx0WEib1zQuTwsLYgBvA6lIoA1v+s5eAOcLPEcy/OKy8fyABWxP6ByUCII9JqYio6Y8SleRQgyLYLflq1BdsL2bq48Xcruw+I9aeqwFGruQv4jKBu9h2bBLcy03KcY757iWErvxr6tMGq4LONMXsxV81mK9BvTc07Vt+ysvhvrcZS0TwXsPDNclOomLeVYd/mXnb80CU8fXo1bTW/wbFuNDgZwFAAA="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAI1U247aMBB95yv8UmmRagTbPrTJp1R9MPEkme7EtnxZoKv9945xAgSWskIKuYzPzJw5Z1agMaI1UltjAIJ4ExqDI3WoWoJ9LfK12pR/qdFDk8OrxlIaTC0GNLIH7PpYrcvTDnXs88P7YgVa2hSRwldxvhektkDlDXgPyYu3hbhKqwg7IzHCEKoGTARfi0656lX5JylBPi/Hknae3+ZLvbhNiKa1N4mc0hpNdwElpttvjLq1XoOXWxujHaqN24tgCfUYk78u56lEiN6ajpkb1H5s/9vzlzkBpeljjO+YJYI2VipFexWGxqXIYQXm57PbTwEhOedxAD9vSPAkrJ+aOb5cTkdOMVvVvHTeJqNngTz0tOdo+wq+JbsrZCpz2PXgYUI5k3hJ7R+bvFEkQhq4pcNHSVprtHSKdaXSVNNcbKvOIxHIxvKETak1NN4SyfmUepn1ALLEL8Waf99/nMj5EFVEnelJPjA/DRA9CF6ZNJwPOItFdSmwGgIQC78y1sADlF/Ko5IeFH+iw++rAUXYxyKzMY2GViWKj0obP4l8XjH4zDFbss1LPUpms16z9EZLNoqap48ZlIK1xXVMPK/FhbUY/GKa0SsTHKc1XOdNN9mIPL4KDYsGY3mSIR4ImC8/KMpwhJz781Xtera+5KQNVC5L0UPAvzAOYNJr1aPWYDI+SzOnGAOKh3kJLf4jOoeQBTIWVbx4tVImduSR4tnyKd6YXFC8P0IdzX+qsQCPWyVad2elXAGebXWtR2fDsZ8qRGxeDrXImOv60Vqbw2t8ZejPbcJ7NctW4ZbgBpvnlRfYfIKy8Hlv0xwVNIpKbk51OE7Z5PWgc5qyOk/VbngN3NDGcqO7nntf/AOFRocy7wYAAA=="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/edition-donnees.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/edition-donnees.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/jointures.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVW2Y7bOBB8368gAiwwBpaG7UwmuxKSHwnyQJMtiRuK1PDwkSD/nqZI2ZQtY5IXHyRVXV3V3dTawittQIO3QH6QRsGpYsGbmgjpBsXOVVyqxw0qpAXupdEVNyr0uia91LQD2Xa+2j1vhlNaOUrhu2pTk59/rSO+CV4qh/BzTKZkq6n00LuKg/Zgc5yjZUMVP2rS4q8Ds0+UAt2tajIwIaRuZ2t7xr+11gQt8nJjtKAD0xpYiPvGCrB0b7w3fbUdTsQZJQVJh+Pu6paqYntQSLhntsWEFDR+UZalFG4po1bG5hUPJ59WkaOnTn6HaYdud3c0pB6CRxpJ0P92UeB84rvR4CbHtnMntqMTv2VgifZ57V4VBYHpBDtBb8g2C9WhALhB8dBqFu/lQ8HLGesl3Hk90Xy7jrab5xIOBmZZSUgj1Zrkw//Go8v+Rzc8FPYrw789cp8Hi8Qra47UQnSlJt4E3lGWeKagd5yqag+NGTuHo58Ysnr37qr8GLLORVSheyTVULLz+SWSnzxbTCSyw2ysXy0F78wB7D+3q43hwdGDdHKvIrE7UMZjpV4RB8QHSDiN5J0E64jD9omKL1fpcklnvAvGj6lbs/alr5dD672PgbJJCdhbppGARZozUWbrS0BJkqWkx5JwwR6MWmC69tbo1wBFP8W06NjelY0OXR6CE/AQi4J8sUbBJy97sF8nrTCaZPitA65KXnm2D4rZ+N/NdUs2JPmulJgU2QoFLWiRSusPBsj9gCTTz/fXMP9DOKUwPTjH2mKUYL9/eP67JlHJRpljnntFh34s+z0iYXv4py+dFAL019Vi7z8ePQjwYFoQnD0fL5dKDr55iPcnYx6DVkarM8UCUCLnTvfMSVfcW1cL3rpi5vTLG6AQfYJzsdraG2MZyl00ZWHL5OimMBKleT+ODyUdVoE/K6gEcNkzdQ+hZIEyuzjfVIw2LI6R1bUc0uXM9PnYgYVIQMNldK9f7qNzMyo4lmvDeqnOmcOAsTjQuH/NG3gH/AHdUi6wFofd0uWfdqgw4XQLuw+Y6HXaRKeLx9OMv6g9xZMaE5V+NhHi+0BeQNUNTt5YiAgCNurxWK1p8IDtwYfx4ujZKb8wcab403azORwJJTuclqsFOsUYWN3j4YWECQlrhodFezBSLT1K1r0RTEG+OPH5x0n8Auq0aEg2CgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/requete.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/modules/requete.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAG1WzW4bNxC++ykInVqgEVL05qIH/8iFUcVObNc9UytKZsslN/yR1RQFfM0j9NZTEfVQ9Bm6b5In6Tcz3JVi5CINZ7jD4cw337AJPmV1p75Tvx0p1er4tpjjyevbF5OvVBfDsth8PLl9M7+8m0GT3jqbDSvwT4oH4xz2h0cTb0mGbkmaR+tl8zfTJWnhvHkIdnuqE74/g5hsVMUbtYBGLbVPyn18+sNsOxeizqZEuLJ+aVMXvF04fHV5sGKPPvjZtgvkca7V+XyuXGi0MwpuV6FEb7PSpaFTjM+x3xnVQa0ak7NRzqZspuyo++UMetz09Q84dTWsLmi1cGFxPDmdX59yQLppTEoS0NyoZOIGsdKJ8I/glqrTaaru+120K2veKadVgyQHhLVP07TG396Yt8UmuRtSj+2G1Gpp6EPOTf+naij2iI+QRNNa/7mvxPLsw1A20UY5DZEXY92xmpyIBHcmdboxUM1YoK9z1BvNxmxzJNs1O4GvGse+bAMO4D0ahN2aeDy5qdLHp78omSZCvtPI4QWL0OkCx2lQIPhUVYSeGBhi1YY7iIYP4Yiu/doZVOeOFnxf4CawEt9Hs3Z6bZLswiE3/U402JqU7KODMi7pzLjtjpe1LLHVVN8rESjtoUV+KK6zKkHpdFyj9gQ+FtA+W0sfqC+67Zf0FSLfAjuh5MCV4WTkEuUcfV7v2j+Nl1T6eyD2QZRrFqlMHtcCXCPld7ZfwIRcX9jmwZLlioBT1ErWA8Qu/UY7uzQHcCl+AFndq2SL9CHhIADjpgJnGZrSooGQpfNBHCs7VGOo5WEtkCcL6F8vfqYdJ7JSqdRtpOYD5INLjz7xBaX4tUMEoyM0HRskmDYQNwCVr1iAMaPAwCVB5ScQRnik4AT4e/AOkOWqGEOWK+xBKw56YiiySJiwnwnYazeNPke7eKZE1PyrycWQeZBAbEAiHMLrQR5pENx3MX60J8N95ZTGhZ2JZNtSx8qSewd8Vj8eraQbS8lYzcRQny+nEAUfLIwxImbs5+EDbDoXiS6EugvgOHkMNU851J9CzmxN2zkijlea6H4qg0Ayrw+Te3BltQH8pmqOFq2aBEdAuQbYVAo+Yxz1O6Jb/E4r5TSMSjWhYxIRMCmYRjhNN7wB9jl3P+ZB/wEsw/VMVE4TM3FPh8vp/p8c6RjbWHEfysJJDmarFciRocBDgztyY7Hdm1ZOmB2uCSsdg51gIhI1G1XGOk4Bn7AKvhm2XQwyFQEOWsxeECMDnSVkKOZiHN0uBr5UQ1SCEVSYo+LjgRJtg2xEO5IN/BlxVnuLb89WmZow3tZhxmuiSADEMFC0X+P+NB0e+g+tGbufAq+NP7YJRhPGK+jojQjCdTESB+BhIY8JTJ5Myv5vtC/GZSiJZvMG5CSeaUhXYhjGVy4gqcSHnowLyjURCWVqtn88yB3ZMKDBDJ1Sh1etvzi3y2HSMT2OW2TkvXthPGv5+aBXBFGESCjKekHFQbC02hRTwSl6+LxjAUGQDev7Iis5sQbEu5W3tGnoWnqjUBTTQ9qgKvU7ZxgrvsYqXyNYWowenj2nxI2za89hiEDFJ2FQEPDI2pKlcxoIXRKDiaQ0YrKM7xUzCGZrKi7rzNB2lc67CF4xz0OVOf+1evnypeyQXhzjwIJdpUO/HAYhBzEQVuprjTDpQPldxLy1jOHVqOx3eML4NbnnF5tMFSVjxdMgRmdgdvc7YjOMM+6mq//+rXmmYR4PW8krou8k7xkGMtsvQTUx4t58DkSZS/17YKOp77CIhxrCHp5ISwt6SJIOuuYnCo6G2vDqxzkxQMArg7MhwjPufwbmzzK9PHGErRf1rTSkuwmOTiX/Z1UcWokaQWazyshZTR0/mRbsjiHNGDaPgmhJHXmhRxK5ZJFTXEfZAVUY1eINjTcZ+QDTy0i4F4mhkEORBJFAk53AXB+wk6Pfvz36H2Rf+NO4DAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAAsI9s1PKc1JLdZLSU3LzMssCkmtKEkt1lBK1C0oyi/IL1bSUajmUlAoySwpSrVSOtygABdOzs8rASlGElVISVUICNYNDvTxDHEFKsnNL0ktLbJSCkstKs7MzwNJA+UyS1KVuGo1rXm5AHvQXsB+AAAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/a-propos.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAGVUzU4bMRC+8xQjn0DQKHDcKkUoCi0lhN9U6tF4nWDk9W7t3QhRIXHlEXrjVDVP0Hv3Tfok/WzvT1Avyex4fr/5Zi6uz/K00tINUrlQRtkb+VBKt81kqkqVm3dpboyUju3R9y2ivFpZZRMGJ7VQ0hI86WA4pMLKTNW/LD61WprgUKrSyoTVLzEUNIXmi9ykCbv43xzRuSgrrpWTyHDUyfCTxsqlcgiHl0n/gSduDMr3DlGAylVFYVXmldetGOJbKe64XfqHq1YkzWMJcLzPK2u4TtjnKND15RTqFdeysi5hX6IA+3rdlKxSadAn2jwJ0kJxU8LHACmpNfRHiFoiT2Vklyj8J2y6+Yn4G1A4qaXwqKGHet3IZqPcAY1Lq6lApcRjij064/dR45MB7KUcRGBRZsKODzA/SvPqVksSWolom7Wz/PM7xNwdRv1sPp16Xf0CqIomUwTZqy8rVZYbBUUDuTkcZBa5WSib8dCKodEH6mdCbHfbjEajfTokJiSiNQBR4r8d3s0uawmyA/GQplCH+UrnENIhIQnuBE8lub/PP3hRaPWtwigA0B2H1FQHInE/SZViduTqdcFtvc68YYQI6Y2f43lRr22oN8RGU4j7E1NqcJIt+0UwChU0zoF7QvhRhtH2aCDnoKFgqayPMW1hM6haPsDIT6xCdzl+gEZDrUAo+MJTVy1nWiZ3YVvKI3UAuYN1bjoAoklwAcA9shsvLkbDWDNl3u7ao+dOHP+jn3m2gQHxFYqkVPar14B6y004IH4/O7mnjAkg9xgR2l4gOWw8ArlZavwdonvBtUBqADAOEoxbfpWWK4DvEn+giNjs/CZwl8E2kErk2ucloLyUYTXiRsca4TGfnVzOJ519fKVmKODLff3a2Y4/TcanLMyvsQvjcAVWFBPkzneHquLN85jgu+RYuS7E8fnV5OTjjE4nX7ucec+6lcp1LLNvzscRaJrqNTRm6U/ngCHc01sQEK73wfVSgZTKBOL7I4W6sBOPCA/ws1vrOVr65UeCfapfaR/HfDgcNrQSdzLjcMuKHPvm70bql6y7zaQDewudo/gA6dbTzvutf6HMmp5WBgAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/edition-donnees.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/import-csv.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/jointures.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAF1WS24jNxDd+xREr2zEETyL2WgWgSFYQALPJ9bEe4pdkmh0kzI/guEgwGznCNllFUS5QPbpm8xJ8qpISa2sxC6SVa+q3iuqyZFUTMGa1Ly7+LR479vcUZy0tLLOhs/0kiheNoGeMyVqrn+9UCrZFGjaPMA2/M1G5XzeUdfB+KGuVDjtUmsT5TBthq9lpRY/3zfX8KRtS2w2we7oVe08HB9v8illjZ3IUXohkxOFBXVkkvVu2ty9DHuxqU6rOOzrRnO9Cnrdk0vTZjGywmAJKCQnVb7E9VYHrLtpc4+jGQisM77fdsNfDN92ne0Be9rcZpPhJxIu6JLRA3JDpIgAruB49a4g1zsyCqVUKzgyGyw2OidFSS11lLgoVbBh8YzIH2WpslMrazYAVkoUNaqJMHcu0NqiTdi4nKXQfbe4wq7P8XyPLd++/Flqu9SuFVhAflwLot63FnE01yWqrUdHChZl6Ajgh+Y6EKqgDYV5sXG+1QI/h5MSbZfpHAoq2BObBY/z/WMWevSqJa4TdtiM/HSGtTJHZ3Dp7Ah8d6UtC8rMsFkY9oKcT+EIutXauPXOLjtu6+G4inxeHBzzEAyjHGoM493Khp6CAHkgx9jDGEJLW3KtdoZQ8Y/LJ0pRxRwNbROHjYylHfZ8CJHP4QdaUaBy9Z6PgrUdvjdgUFQ6JW02wx7+KHiXFNJLetnZOFF8GpwJ+IF1NeyLG3iMCfxlnm60Ww972MCrLaGCMDsEoBgtKyODjcaHUERwLqWRglilYh0Li2uMehrwA4QFvqPyTrICcVQaCUpdzt9eK6Ho3ZVE4+vasX5+dKBGLtcOVvYL0s4QQgR10jSbmWWmbFXe37mEUlBxrZGX5HEbAk8MTgOtXXnXTptPZcHqVk+UsbXxId6LltGJ2cbbaGPE2IHq6q1DEmjgGzX8od7c3Kibm5tStp0Mq4U+XWPunVKCYnEQmXWstFjnBR0M6sTSiboFRTV6DDdIMTIBel3C9GidXvP993UFp5pdVY+HExwMiU2bnyQ7QjGkgvLLaGyZvqBKi1PGIytwi7+KrOzaISH5OeHmg7KAieegc6LsIpm+so6tAIU5HwCNGb3EaGPaf/vy+6gmpUurFbhCh1D1G03kvOperJvxtMtp4w2aNnPrhH2Iyg0oszOBPVFXOn4+ffAgoyCJ1zkAz2XBtcBDU2xgWVlKcZPvMVKeOdNHtKUt82Vkl5hIHK41Yxq+Ji0Jj3AcCgOPgIABy8x8hGhlKaVhaSfe5yCyXRYMAjc74XJZSEQMjp5tc/lVEbFA0eOQxbW1DuLoA4HosV4oPJIhTzxzqkKLZdgrx8MxaLlxdDfsJ3XUGRulrBUcS7yi47E2zljvoGEuQ4nLb0bpzU5bvGq/IBCNZklMx3kCCRTNvn4PnxwhMTOhh6i57f93XScXhqZBRuco2G/y+Yn9Hvo/UTO8bblLorB4VNWBpN6tO0o1YxYmxqUkPX/LaMqsKU/j2Z8L3uzofOT9+48az6Z661wJp4F38dvVu4v/AA9SAJZ3CQAA"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes/requete.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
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
        Cycle=[PsSqlite.CycleServeur]::new()
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Close-PsSqliteServeur {
    param($Etat,$Ecoute,$Pool,$Travaux)
    [Threading.Monitor]::Enter($etat)
    try {
        $arretAccepte = $etat.Arret.IsCancellationRequested
        $etat.Arret.Cancel()
    }
    finally { [Threading.Monitor]::Exit($etat) }
    try {
        # En cas d'interruption, débloquer également les lectures HTTP en attente.
        try {
            if ($travaux.Count -and !$arretAccepte -and $ecoute) {
                $ecoute.Close()
                $ecoute = $null
            }
        } finally {
            foreach ($s in $etat.Sessions.Values) { $s.CommencerFermeture($true) }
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
                try {
                    $s.Dispose()
                    if ($s.ErreurWal) { Write-PsSqliteConsole -Avertissement "Point de contrôle WAL incomplet pour $($s.Chemin). $($s.ErreurWal)" }
                } catch { $erreurFermeture = $_ }
            }
            try { if ($ecoute) { $ecoute.Close() } }
            finally { $etat.Arret.Dispose() }
            if ($erreurFermeture) { throw $erreurFermeture }
        }
    }
}

function Open-PsSqliteEcoute($Etat,[bool]$Explicite) {
    $dernier = if ($Explicite) { $Etat.Port } else { 8789 }
    for ($numero=$Etat.Port; $numero -le $dernier; $numero++) {
        $url = "http://localhost:$numero/"
        $ecoute = [Net.HttpListener]::new()
        try {
            $ecoute.Prefixes.Add($url)
            $ecoute.Start()
            $Etat.Port = $numero
            return $ecoute
        } catch {
            $cause = $_.Exception.GetBaseException()
            $ecoute.Close()
            # HTTP.sys peut signaler un préfixe enregistré ou une adresse occupée.
            $pris = $cause -is [Net.HttpListenerException] -and $cause.NativeErrorCode -in 32,183,10048
            if ($pris -and $numero -lt $dernier) { continue }
            $conseil = if ($Explicite) { "Relancez sans -Port ou avec un autre port." }
                       else { "Essayez un autre port avec -Port." }
            $detail = if ($pris) {
                if ($Explicite) { "Le port $numero est déjà utilisé." }
                else { "Aucun port disponible de $($Etat.Port) à $dernier." }
            } else { $cause.Message }
            throw "Écoute impossible sur $url Vérifiez le port et les droits du compte. $detail $conseil"
        }
    }
}

function Start-PsSqliteServeur {
    param([long]$InactiviteSecondes = 60L * $ArretInactivite)
    # Conserver les flux PowerShell des scripts appelants et des runspaces.
    $arguments = [Environment]::GetCommandLineArgs()
    $i = [Array]::IndexOf([string[]]$arguments.ToLowerInvariant(),'-file')
    $direct = $Host.Name -eq 'ConsoleHost' -and $i -gt 0 -and $PSCommandPath -and
        [IO.Path]::GetFullPath($arguments[$i+1]) -eq $PSCommandPath
    $initial = $null
    try {
        # Le parent décode les flux redirigés avec la page de codes du lancement.
        # OutputEncoding est commun aux deux flux, même si un seul est redirigé.
        if ($direct -and ![Console]::IsOutputRedirected -and ![Console]::IsErrorRedirected -and
            [Console]::OutputEncoding.CodePage -ne 65001) {
            $initial = [Console]::OutputEncoding
            [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        }
        Invoke-PsSqliteServeur $InactiviteSecondes
    } catch {
        if (!$direct) { throw }
        # Afficher le diagnostic avant de rétablir la page de codes.
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    } finally {
        if ($initial) { [Console]::OutputEncoding = $initial }
    }
}

function Write-PsSqliteConsole([string]$Message,[switch]$Avertissement) {
    # Write-Host peut garder le flux OEM ouvert au démarrage de l'hôte.
    if ($Avertissement) {
        if ($direct) { [Console]::Error.WriteLine("Avertissement. $Message") }
        else { Write-Warning $Message }
    } elseif ($direct) { [Console]::WriteLine($Message) }
    else { Write-Host $Message }
}

function Invoke-PsSqliteServeur([long]$InactiviteSecondes) {
    $dossier = (Get-Location).ProviderPath
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    if ($MesurerDemarrage) { Write-PsSqliteConsole "Capacités et routes : $($chrono.ElapsedMilliseconds) ms" }
    $chrono.Restart()
    $ecoute = $null
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
    $lien = $null
    $arretPipeline = $true
    try {
        $ecoute = Open-PsSqliteEcoute $etat $portExplicite
        $url = "http://localhost:$($etat.Port)/"
        $pool.Open()
        if ($Base) {
            $chemin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Base)
            $s = [PsSqlite.Session]::new($chemin,$LectureSeule,$false)
            $etat.Sessions[$s.Id] = $s
        }
        if ($MesurerDemarrage) {
            Write-PsSqliteConsole "Écoute, pool et ouverture : $($chrono.ElapsedMilliseconds) ms"
            Write-PsSqliteConsole "Initialisation du script : $($tempsInitialisation.ElapsedMilliseconds) ms"
        }
        $lien = "$($url)?jeton=$($etat.Jeton)"
        $etat.Cycle.Presence()
        Write-PsSqliteConsole "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-PsSqliteConsole -Avertissement "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $null
        while ($ecoute.IsListening -and !$etat.Arret.IsCancellationRequested) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) }
                    catch { Write-PsSqliteConsole -Avertissement $_.Exception.Message }
                    finally { $travaux.RemoveAt($i); $t.PS.Dispose() }
                }
            }
            # Les imports peuvent se poursuivre après la fin du pipeline HTTP.
            if (!$travaux.Count -and $InactiviteSecondes -gt 0 -and
                !$etat.Cycle.DemanderArret($etat.Sessions,$InactiviteSecondes)) {
                Write-PsSqliteConsole "Arrêt automatique après $InactiviteSecondes secondes sans présence."
                break
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente) { $attente = $ecoute.GetContextAsync() }
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-PsSqliteConsole -Avertissement $_.Exception.GetBaseException().Message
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
        try {
            Close-PsSqliteServeur $etat $ecoute $pool $travaux
            if ($lien) { Write-PsSqliteConsole "PS-SQLITE est arrêté." }
        }
        catch {
            if (!$arretPipeline) { throw }
            # L’arrêt prendrait le dessus sur une exception relancée ici.
            Write-Error -ErrorRecord $_ -ErrorAction Continue
        }
    }
}

$portExplicite = $PSBoundParameters.ContainsKey("Port")
Start-PsSqliteServeur