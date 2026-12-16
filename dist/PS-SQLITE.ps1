#requires -Version 5.1
# PS-SQLITE | Fichier produit par build\Assembler.ps1
param([ValidateRange(1,65535)][int]$Port=8780,[string]$Base,[switch]$LectureSeule,[switch]$NoBrowser)
$ErrorActionPreference = "Stop"
if ($ExecutionContext.SessionState.LanguageMode -ne "FullLanguage") { throw "La compilation de PS-SQLITE nécessite le mode FullLanguage." }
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

public sealed class Session : IDisposable {
    readonly BlockingCollection<Action<Connexion>> file = new BlockingCollection<Action<Connexion>>();
    readonly Thread thread;
    readonly object verrou = new object();
    Connexion courante;
    bool fermeture;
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
        var resultat = new TaskCompletionSource<string>();
        lock (verrou) {
            if (fermeture) throw new InvalidOperationException("Session fermée.");
            file.Add(delegate(Connexion c) {
                try { resultat.SetResult(action(c)); }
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
    public void Dispose() {
        lock (verrou) {
            if (fermeture) return;
            fermeture = true;
            file.CompleteAdding();
            Interrompre();
        }
        thread.Join();
        file.Dispose();
    }
}
}
'@
$chrono = [Diagnostics.Stopwatch]::StartNew()
if (-not ("PsSqlite.Session" -as [type])) {
    Add-Type -TypeDefinition $source
    Write-Host "Compilation Add-Type en $($chrono.ElapsedMilliseconds) ms"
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

function Get-PsSqliteDossier([string]$Chemin) {
    $racine = Get-PsSqliteChemin $Chemin
    $d = [IO.DirectoryInfo]::new($racine)
    $liste = [Collections.ArrayList]::new()
    foreach ($f in $d.EnumerateFileSystemInfos()) {
        if ($f.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) { continue }
        $dossier = $f -is [IO.DirectoryInfo]
        if ($dossier -or $f.Extension -in '.db','.db3','.sqlite','.sqlite3') {
            [void]$liste.Add(@{nom=$f.Name; chemin=$f.FullName; dossier=$dossier})
            if ($liste.Count -ge 1000) { break }
        }
    }
    return [PsSqlite.Json]::Texte(@{chemin=$racine; parent=$d.Parent.FullName; entrees=$liste})
}

try {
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
    if ($r.ContentLength64 -gt 1048576 -or ($r.HasEntityBody -and $r.ContentLength64 -lt 0)) {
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

    $sessions = $Etat.Sessions
    switch ("$methode $route") {
        'GET /api/capacites' { Send-PsSqlite 200 $Etat.Capacites }
        'GET /api/sessions' {
            $liste = [Collections.ArrayList]::new()
            foreach ($s in $sessions.Values) { [void]$liste.Add($s.Info()) }
            Send-PsSqlite 200 ([PsSqlite.Json]::Texte($liste))
        }
        'GET /api/dossier' { Send-PsSqlite 200 (Get-PsSqliteDossier $r.QueryString['chemin']) }
        { $_ -in 'POST /api/ouvrir','POST /api/creer' } {
            $creer = $route -eq '/api/creer'
            if ($null -ne $corps.lectureSeule -and $corps.lectureSeule -isnot [bool]) { throw 'Mode de lecture invalide.' }
            $ro = $Etat.LectureSeule -or [bool]$corps.lectureSeule
            if ($creer -and $ro) { Write-PsSqliteErreur 403 'Création interdite en lecture seule.'; return }
            $s = [PsSqlite.Session]::new((Get-PsSqliteChemin $corps.chemin),$ro,$creer)
            $sessions[$s.Id] = $s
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
        } else { Write-PsSqliteErreur 400 $e.Message }
    } catch { }
} finally {
    try { $rep.Close() } catch { }
}
'@
$fichiers = @{}
$utf8 = [Text.Encoding]::UTF8
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVX247jKBB9769Asxop0YYocc90txztav9jtQ8EiM02Bi/gXHo0/74FGJvEznT3U2IDRV3OOVX+zRAqFEc/UM1FVbtyu9l83aGfD2vStvC2EQqfBHN1udmFh37bJux504rj1ghFRUskX/+7gSOVEQw73rSSOI6pll2jbHkkZoGxxPzcSm1gpTNLb7Ah58VmtT2YZbAIFtYV6WjtXdprw7jBJjrWnpHVUjAUTfnF8YzSvGNYiirEEj2OoRy0ctiKN9674PC2uD2ndLNCa2e0+q/jt1HrIzcHqU9lLRjjaoccPzs8vOVSitYKu0OnWkDAtiWUl0qfDGmn14Dxg+TncoO2iHRO3+xwlzbcT0wFLkh+cOWwi2kKThJKOy4k/GuJobozFvYzYSHbl9Kb3oULMBOGUye0KmMFZqrXm/KJJvS1MrpTrE8SJI3hlijFSbeMFntHhrgHv3ozmCvHHZ94Q3xRMGSmsSX1e8wOVaTtL+L4G9hvCWNCVdk7lP5+h+V592xnDpBqvx5xstfO6eYXQLnx1B6rASvfNi342qcnPmQHANJS8lS7LdQOMpjC9Hj/dEjzJBn5sH463PLjli3XJow+DecfCwggnolVykr/vUjBBfLq7miESawFIyXgV6Fi3MHVMS1HN/MdlJjgvmltys49mGRwzfbF0t2rWRIAwkSXJMRgT98sIqB5H9FwxToJwXvA/ihyuCMgIrxqADpA1Qbvic2hvpeavu6QBClNbkUTNew0BrIIBrzb5NwLS9HLrOc+MPuuryPKvRvKGc7XtNbCivvxWS4j92dhv3YCrHxYNjywiz7BR8E4+hOkR1Cn0VpQncntY5FRKD6ADW3KMZngnnHRqVShK6kd3q8t6SOMjNtN9sVUTILIlT+npMfMnBIFLQ8LpVfbKW+LPPNl7XG9Atg7InUFvcLtNbsgZ+LKr6p41DI3hWxDpJxCKE+Zd47jx3jMAoKEdQI6VF67Xn1m5cTwlhO3eEyCkeVjzqj1DbCaujTTQZ+WqSWhCIorUqeVQTYd2UuOwaTuXHkQZ86mBc1PlMIuXL1ybBmaYeKMArhFohsR6NdqKwJYyR542zlYNanBOd36n6uxJpp5DtAEnYBEQ6owkAGC8ydg7sAkwv/6rvvlBXJBQZe9GiZYDLML2JekBQPpzzVErw65Og8JqkJfL0Mc1zsZ7EwSi/2kURJ1OdXc8JudYyZL5WoogXWY1kKyBVa/Fz69GQNC7vp6Q3SCwK/qGm4ELaGEnSTGP9u7d3j/J/xBOebeF1x8IALQspzh5jRb82yLQrecI5Onc4jvlKt0hRt94eq2ivsOvFSfnmiKm5sjRKIDvSJLbsKodK+Gd4G9ffLg9Zh4CV3vDQvFgHgveW958tD62NA0KQGHbtUZ7AwRbmaMiTU8Y1sTBt09vtbN3iSl/KvhTJDF6My28P0ZoPGA0HSg+uzkeme6mJqOo0nSpcRmdDU2J214Dqm83Tg2bmhHHFodI+BZ5nPaOxP088sY8yc+kt6f8B6Lr9OvpsHZGvIBkYcOs7qOAL6o4NyM98Nh0GYh7So/lQF01HaviaH/j7aECpPPWMRkPSk6rvXMp0He27Mvk36++JsBEf030x9fqAwZbHwBvvyDfuTsEhRTLxc/H/4H5vTNz8wOAAA="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAI2SsW7DIBCG9z4FZY6NulWV8dahUodW6Qtc4Rxfg4HCxanfvjiupShD0ukX//8dBwfNvQ2Gp4ii58G1d80swoHfadklORsItsiADML0kDKylgfuqke52h4G1HIkPMaQWAoTPKMv2JEs99riSAar02IjyBMTuCobcKgf5k0c+b1I6LSkUipFn7DT0gLD02bOmdhh+7attu+vLx/PjVqM88LMk8PcI/JaHnOVvx0x1iZneQOGGB0ZYAp+xdXfxT+DnYpYGgVZLRMY8ijbRhWn+NkkiixyMsvpMddfeY6X4IIY0duQVEwIhuvDYP8Blxe5RTL+8PXGu0TO4TXifAQXmDrNoFHLF/kFtgqG1DMCAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/"] = @{Type="text/html"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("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"))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/ps-sqlite.css"] = @{Type="text/css"; Texte=$lecteur.ReadToEnd()}
$lecteur.Dispose()
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAG1WwW4bNxC9+ysInRvBRW8uerAdGTCq2K7tumdqdySz4ZJrkiu7KQrk2k/oLaci6qHIN2T/JF/SNzO7a8XoxRrOkI+PM29mXcWQi7k1P5jfD4xpbHro6Gh2dfNq9o1pU6w7V45mNz8tz28X8OQH7wqJA7/suCfvsT8+UrphG76aPY8u6Obv5jV7AV7dR/d0YjPOn8LMLpkukFnBY2obsvFf3v9FT62PyRbqEqBcqF1uY3Arj1PneytBDDEsntrIiEtrXi+XxsfKejKAXccuBVeM7Sq+hUJJ/Y5MC7epqBQy3uVCcwFq357Cj5de/Yhb1+PqjFcrH1dHs5Pl5YkQslVFOSuhJZlMaQuufCPwQa42rc1zc9fvkls7eme8NRWSHEHrOU3zgX9zTQ+dy/o2pB7bid2mJj4ouek/mIq5JxxCEqlx4f9OaeTFwdhtk0t6G5h35PyRmR2rBTjKra0IroUYfLoku7USLK4kjl0KCLAGHs9lG3XA0olcM+x+IwYyVfrdBvuZxi8oZHzMwFRCz6AjFD8tEXHkAnuQotHPyuHIcVVcDIifKonhlRPmFFdkrqOr7p1AnqnFmrapQnGFwtVoD/Lk/DH+kMhuBJieaeqI0gvia7UYD9JCCEUT7g0fDPwEOwEIPj1R03rO5xvLXTDX/tCH2/23ISnT1VtX09wsKY+eDCAI14aSTY6hoEv7HasQf7XOiSpQykDjazLrkh3E6ZduuJYNiDNsTWiT/mOCuZLtTD1ht7EtHmf7f0via1zlFD52K685WKzX0IxUQnqJ9RS2DtsDNXrDYn/NpWr5ocztUi1WXBWb1nlJgdywjqEat52NNhcBAA1GkqcsOhMLGUqlI8+vS1EeVZUucWd2PCZMetxzUjHIRnK8GGRbk4JB/Jg/+nqJ6jBB8GbocVlzX0AgJEKxYYP3c9Pc9x8bPrOm1KjkxHhWqTRg6SwyJfHjacFpWf1KUrHF8/hTOhIYC8eXHus8k/YbSqXgrh57FfNgb4s27btXFMQrA9CuWU2gxwUvdsV5RGp4te1o0JH6gXkrBkhwDOu7Tld640BIdpvgeJOOc52yzGI+zf8sjXfT7zxJWcPAVU+DLC8mhBcfBIXxbhOEhhpcJzZGB2uEow1HWm8hppp7XS1jwcmJFNfS7Ndom84XW0SFnop+DxJGAL2kimoiQd+aw8ND3aFtM/HAQqDyPq7QSMTNcJX6fwb8tywfj+HYJtdYJ3JbT85+hyEcNgwv3xx8P0LHhfit5a8DZhNE7C3qyoOng85Y+BefPw15tmkj5CfVB8ODLn95/zdLKYGOxM8xFVLCu+UemDrB+z+hjWr4kiR8akCbhtFSO3Ry1nTwM79yCBvumIufl9yssSoqazVGGZ9Nc3lfzINmxhk7atB5mZkYrKsk36cp3VX0fCvjnw7m2ErcCPzLzYqcDanjFetslLRomB5V0Zo6RgFXgRRTUmyRfv9VV5Np8F+A3QgGhrJO7zu1RAoldpogNvgbyGIePsGzgz++P/gPYsXQUXoJAAA="))
$gz = [IO.Compression.GZipStream]::new($buf,[IO.Compression.CompressionMode]::Decompress)
$lecteur = [IO.StreamReader]::new($gz,$utf8)
$fichiers["/textes.js"] = @{Type="application/javascript"; Texte=$lecteur.ReadToEnd()}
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
function New-PsSqliteSecret {
    $octets = [byte[]]::new(32)
    $generateur = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generateur.GetBytes($octets) } finally { $generateur.Dispose() }
    return [BitConverter]::ToString($octets).Replace('-','')
}

function New-PsSqliteEtat($Port,$LectureSeule,$Dossier,$Fichiers) {
    return @{
        Port=$Port; Jeton=New-PsSqliteSecret; Cookie=New-PsSqliteSecret
        LectureSeule=[bool]$LectureSeule; Dossier=$Dossier; Fichiers=$Fichiers
        Sessions=[Collections.Concurrent.ConcurrentDictionary[string,PsSqlite.Session]]::new()
        Capacites=[PsSqlite.Connexion]::Capacites($PSVersionTable.PSVersion.ToString(),$LectureSeule,$Dossier)
    }
}

function Start-PsSqliteServeur {
    $dossier = (Get-Location).ProviderPath
    $etat = New-PsSqliteEtat $Port $LectureSeule $dossier $fichiers
    $url = "http://localhost:$Port/"
    if (![Net.HttpListener]::IsSupported) { throw "HttpListener est indisponible dans cet environnement." }
    $ecoute = [Net.HttpListener]::new()
    $pool = [RunspaceFactory]::CreateRunspacePool(2,16)
    $travaux = [Collections.ArrayList]::new()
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
        $lien = "$($url)?jeton=$($etat.Jeton)"
        Write-Host "PS-SQLITE | Ctrl+C pour arrêter | $lien"
        if (!$NoBrowser) {
            try { Start-Process -FilePath $lien } catch { Write-Warning "Ouvrez le lien dans votre navigateur." }
        }
        $attente = $ecoute.GetContextAsync()
        while ($ecoute.IsListening) {
            for ($i=$travaux.Count-1; $i -ge 0; $i--) {
                $t = $travaux[$i]
                if ($t.Fin.IsCompleted) {
                    try { $null = $t.PS.EndInvoke($t.Fin) } catch { Write-Warning $_.Exception.Message }
                    $t.PS.Dispose()
                    $travaux.RemoveAt($i)
                }
            }
            # Rendre régulièrement la main à PowerShell pour traiter Ctrl+C.
            try {
                if (!$attente.Wait(100)) { continue }
                $ctx = $attente.Result
            } catch {
                # Une déconnexion pendant la réception peut faire échouer cette attente.
                if (!$ecoute.IsListening) { break }
                Write-Warning $_.Exception.GetBaseException().Message
                $attente = $ecoute.GetContextAsync()
                continue
            }
            $attente = $ecoute.GetContextAsync()
            $ps = $null
            try {
                if ($travaux.Count -ge 64) { $ctx.Response.StatusCode=503; $ctx.Response.Close(); continue }
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($requete,$true).AddArgument($ctx).AddArgument($etat)
                [void]$travaux.Add(@{PS=$ps; Fin=$ps.BeginInvoke()})
            } catch {
                if ($ps) { $ps.Dispose() }
                try { $ctx.Response.Abort() } catch { }
            }
        }
    } finally {
        $ecoute.Close()
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
        foreach ($t in $travaux) { $t.PS.Dispose() }
        $pool.Dispose()
        # Une ouverture déjà lancée a pu finir pendant la fermeture du pool.
        foreach ($s in $etat.Sessions.Values) { $s.Dispose() }
    }
}

Start-PsSqliteServeur