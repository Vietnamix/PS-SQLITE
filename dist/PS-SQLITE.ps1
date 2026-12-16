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

    internal string ExecuterRequete(string texte, int debut, int fin, bool courante, int plafond) {
        if (plafond < 1 || plafond > 100000) throw new ArgumentException("Plafond hors limites.");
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
            EcrireJeux(jeux,sql,null,null,plafond,
                delegate(int offset) {
                    depart = offset;
                    sauvegarde = jeux.Length;
                    avant = N.sqlite3_total_changes64(db);
                    mesure.Restart();
                },
                delegate(int suite) { bilan(suite,null); });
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

namespace PsSqlite {
using System;
using System.Collections.Generic;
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
$modulesServeur["jointures"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("UmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBHRVQgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvY2FwYWNpdGVzJyB7CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkNvbm5leGlvbl06OkNhcGFjaXRlc0pvaW50dXJlcygpKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIFBPU1QgJy9hcGkvbW9kdWxlcy9qb2ludHVyZXMvZXhwb3J0JyB7CiAgICAkcyA9ICRudWxsCiAgICBpZiAoISRFdGF0LlNlc3Npb25zLlRyeUdldFZhbHVlKFtzdHJpbmddJGNvcnBzLmlkLFtyZWZdJHMpKSB7CiAgICAgICAgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdTZXNzaW9uIGludHJvdXZhYmxlLicKICAgICAgICByZXR1cm4KICAgIH0KICAgIGlmICgkY29ycHMuc3FsIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnVGV4dGUgU1FMIGF0dGVuZHUuJyB9CiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy52YWxldXJzIC1hbmQgJGNvcnBzLnZhbGV1cnMgLWlzbm90IFthcnJheV0pIHsgdGhyb3cgJ1RhYmxlYXUgZGUgdmFsZXVycyBhdHRlbmR1LicgfQogICAgJHNlcGFyYXRldXIgPSAnOycKICAgICRib20gPSAkdHJ1ZQogICAgJGVuY29kYWdlID0gJ3V0ZjgnCiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5zZXBhcmF0ZXVyKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5zZXBhcmF0ZXVyIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnU8OpcGFyYXRldXIgQ1NWIGF0dGVuZHUuJyB9CiAgICAgICAgJHNlcGFyYXRldXIgPSAkY29ycHMuc2VwYXJhdGV1cgogICAgfQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMuYm9tKSB7CiAgICAgICAgaWYgKCRjb3Jwcy5ib20gLWlzbm90IFtib29sXSkgeyB0aHJvdyAnT3B0aW9uIEJPTSBib29sw6llbm5lIGF0dGVuZHVlLicgfQogICAgICAgICRib20gPSAkY29ycHMuYm9tCiAgICB9CiAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5lbmNvZGFnZSkgewogICAgICAgIGlmICgkY29ycHMuZW5jb2RhZ2UgLWlzbm90IFtzdHJpbmddKSB7IHRocm93ICdFbmNvZGFnZSBDU1YgYXR0ZW5kdS4nIH0KICAgICAgICAkZW5jb2RhZ2UgPSAkY29ycHMuZW5jb2RhZ2UKICAgIH0KICAgICR0aWNrZXQgPSAkcy5QcmVwYXJlckV4cG9ydEpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRzZXBhcmF0ZXVyLCRib20sJGVuY29kYWdlKQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKFtQc1NxbGl0ZS5Kc29uXTo6VGV4dGUoQHt0aWNrZXQ9JHRpY2tldH0pKQp9CgpSZWdpc3Rlci1Qc1NxbGl0ZVJvdXRlIEdFVCAnL2FwaS9tb2R1bGVzL2pvaW50dXJlcy9leHBvcnQnIHsKICAgICRzID0gJG51bGwKICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kci5RdWVyeVN0cmluZ1snaWQnXSxbcmVmXSRzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICAkZXhwb3J0ID0gJHMuUmV0aXJlckV4cG9ydEpvaW50dXJlcygkci5RdWVyeVN0cmluZ1sndGlja2V0J10pCiAgICBpZiAoISRleHBvcnQpIHsgV3JpdGUtUHNTcWxpdGVFcnJldXIgNDA0ICdUw6lsw6ljaGFyZ2VtZW50IGludHJvdXZhYmxlIG91IGV4cGlyw6kuJzsgcmV0dXJuIH0KCiAgICAkcmVwLlN0YXR1c0NvZGUgPSAyMDAKICAgICRyZXAuQ29udGVudFR5cGUgPSAidGV4dC9jc3Y7IGNoYXJzZXQ9JCgkZXhwb3J0LkpldUNhcmFjdGVyZXMpIgogICAgJHJlcC5IZWFkZXJzWydDb250ZW50LURpc3Bvc2l0aW9uJ10gPSAnYXR0YWNobWVudDsgZmlsZW5hbWU9InJlc3VsdGF0cy5jc3YiJwogICAgJHJlcC5TZW5kQ2h1bmtlZCA9ICR0cnVlCiAgICB0cnkgewogICAgICAgICRzLkVjcmlyZUV4cG9ydEpvaW50dXJlcygkZXhwb3J0LCRyZXAuT3V0cHV0U3RyZWFtKQogICAgfSBjYXRjaCB7CiAgICAgICAgaWYgKCRleHBvcnQuQ29tbWVuY2UpIHsKICAgICAgICAgICAgJHJlcC5BYm9ydCgpCiAgICAgICAgICAgIHJldHVybgogICAgICAgIH0KICAgICAgICAkcmVwLkhlYWRlcnMuUmVtb3ZlKCdDb250ZW50LURpc3Bvc2l0aW9uJykKICAgICAgICAkcmVwLlNlbmRDaHVua2VkID0gJGZhbHNlCiAgICAgICAgdGhyb3cKICAgIH0KfQoKUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL3Z1ZScgewogICAgJHMgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJEV0YXQuTGVjdHVyZVNldWxlIC1vciAkcy5MZWN0dXJlU2V1bGUpIHsKICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDMgJ0Nyw6lhdGlvbiBkZSB2dWUgaW50ZXJkaXRlIGVuIGxlY3R1cmUgc2V1bGUuJwogICAgICAgIHJldHVybgogICAgfQogICAgaWYgKCRjb3Jwcy5jb25maXJtYXRpb24gLWlzbm90IFtib29sXSAtb3IgISRjb3Jwcy5jb25maXJtYXRpb24pIHsKICAgICAgICB0aHJvdyAnQ29uZmlybWV6IGxhIGNyw6lhdGlvbiBkZSBsYSB2dWUuJwogICAgfQogICAgaWYgKCRjb3Jwcy5zcWwgLWlzbm90IFtzdHJpbmddIC1vciAkY29ycHMubm9tIC1pc25vdCBbc3RyaW5nXSkgeyB0aHJvdyAnTm9tIGV0IHRleHRlIFNRTCBhdHRlbmR1cy4nIH0KICAgIGlmICgkbnVsbCAtbmUgJGNvcnBzLnZhbGV1cnMgLWFuZCAkY29ycHMudmFsZXVycyAtaXNub3QgW2FycmF5XSkgeyB0aHJvdyAnVGFibGVhdSBkZSB2YWxldXJzIGF0dGVuZHUuJyB9CiAgICBTZW5kLVBzU3FsaXRlIDIwMCAoJHMuRW5yZWdpc3RyZXJWdWVKb2ludHVyZXMoJGNvcnBzLm5vbSwkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzKSkKfQoKUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICcvYXBpL21vZHVsZXMvam9pbnR1cmVzL2FwZXJjdScgewogICAgJHMgPSAkbnVsbAogICAgaWYgKCEkRXRhdC5TZXNzaW9ucy5UcnlHZXRWYWx1ZShbc3RyaW5nXSRjb3Jwcy5pZCxbcmVmXSRzKSkgewogICAgICAgIFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnU2Vzc2lvbiBpbnRyb3V2YWJsZS4nCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQogICAgaWYgKCRudWxsIC1uZSAkY29ycHMudmFsZXVycyAtYW5kICRjb3Jwcy52YWxldXJzIC1pc25vdCBbYXJyYXldKSB7IHRocm93ICdUYWJsZWF1IGRlIHZhbGV1cnMgYXR0ZW5kdS4nIH0KICAgICRwbGFmb25kID0gMTAwMAogICAgaWYgKCRudWxsIC1uZSAkY29ycHMucGxhZm9uZCkgewogICAgICAgIGlmICgkY29ycHMucGxhZm9uZCAtaXNub3QgW2ludF0gLWFuZCAkY29ycHMucGxhZm9uZCAtaXNub3QgW2xvbmddKSB7IHRocm93ICdQbGFmb25kIGVudGllciBhdHRlbmR1LicgfQogICAgICAgICRwbGFmb25kID0gW2ludF0kY29ycHMucGxhZm9uZAogICAgfQogICAgU2VuZC1Qc1NxbGl0ZSAyMDAgKCRzLkFwZXJjdUpvaW50dXJlcygkY29ycHMuc3FsLCRjb3Jwcy52YWxldXJzLCRwbGFmb25kKSkKfQo="))
$modulesServeur["requete"] = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("Zm9yZWFjaCAoJG9wZXJhdGlvbiBpbiAnb3V2cmlyJywnZXhlY3V0ZXInLCdldGF0JywnaW50ZXJyb21wcmUnLCdmZXJtZXInKSB7DQogICAgUmVnaXN0ZXItUHNTcWxpdGVSb3V0ZSBQT1NUICIvYXBpL21vZHVsZXMvcmVxdWV0ZS8kb3BlcmF0aW9uIiB7DQogICAgICAgICRiYXNlUmVxdWV0ZSA9ICRudWxsDQogICAgICAgIGlmICghJEV0YXQuU2Vzc2lvbnMuVHJ5R2V0VmFsdWUoW3N0cmluZ10kY29ycHMuaWQsW3JlZl0kYmFzZVJlcXVldGUpKSB7DQogICAgICAgICAgICBXcml0ZS1Qc1NxbGl0ZUVycmV1ciA0MDQgJ0Jhc2UgaW50cm91dmFibGUuJw0KICAgICAgICAgICAgcmV0dXJuDQogICAgICAgIH0NCiAgICAgICAgJGFjdGlvblJlcXVldGUgPSAkci5VcmwuQWJzb2x1dGVQYXRoLlNwbGl0KCcvJylbLTFdDQogICAgICAgIGlmICgkYWN0aW9uUmVxdWV0ZSAtZXEgJ291dnJpcicpIHsNCiAgICAgICAgICAgICRvbmdsZXQgPSAkYmFzZVJlcXVldGUuT3V2cmlyUmVxdWV0ZSgpDQogICAgICAgICAgICBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZSgkb25nbGV0LkluZm8oKSkpDQogICAgICAgICAgICByZXR1cm4NCiAgICAgICAgfQ0KICAgICAgICAkb25nbGV0ID0gJGJhc2VSZXF1ZXRlLlRyb3V2ZXJSZXF1ZXRlKFtzdHJpbmddJGNvcnBzLm9uZ2xldCkNCiAgICAgICAgaWYgKCEkb25nbGV0KSB7IFdyaXRlLVBzU3FsaXRlRXJyZXVyIDQwNCAnT25nbGV0IGludHJvdXZhYmxlLic7IHJldHVybiB9DQogICAgICAgIHN3aXRjaCAoJGFjdGlvblJlcXVldGUpIHsNCiAgICAgICAgICAgICdmZXJtZXInIHsNCiAgICAgICAgICAgICAgICAkYmFzZVJlcXVldGUuRmVybWVyUmVxdWV0ZSgkb25nbGV0LklkKQ0KICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICd7fScNCiAgICAgICAgICAgIH0NCiAgICAgICAgICAgICdpbnRlcnJvbXByZScgeyBTZW5kLVBzU3FsaXRlIDIwMCAoW1BzU3FsaXRlLkpzb25dOjpUZXh0ZShAe2ludGVycm9tcHU9JG9uZ2xldC5JbnRlcnJvbXByZSgpfSkpIH0NCiAgICAgICAgICAgICdldGF0JyB7IFNlbmQtUHNTcWxpdGUgMjAwICRvbmdsZXQuRXRhdFJlcXVldGUoKSB9DQogICAgICAgICAgICAnZXhlY3V0ZXInIHsNCiAgICAgICAgICAgICAgICBpZiAoJGNvcnBzLnNxbCAtaXNub3QgW3N0cmluZ10pIHsgdGhyb3cgJ1RleHRlIFNRTCBhdHRlbmR1LicgfQ0KICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRjaGFtcCBpbiAnZGVidXQnLCdmaW4nLCdwbGFmb25kJykgew0KICAgICAgICAgICAgICAgICAgICAkdiA9ICRjb3Jwcy4kY2hhbXANCiAgICAgICAgICAgICAgICAgICAgaWYgKCRudWxsIC1uZSAkdiAtYW5kICR2IC1pc25vdCBbbG9uZ10gLWFuZCAkdiAtaXNub3QgW2ludF0pIHsgdGhyb3cgIkVudGllciBhdHRlbmR1IHBvdXIgJGNoYW1wLiIgfQ0KICAgICAgICAgICAgICAgIH0NCiAgICAgICAgICAgICAgICBpZiAoJG51bGwgLW5lICRjb3Jwcy5jb3VyYW50ZSAtYW5kICRjb3Jwcy5jb3VyYW50ZSAtaXNub3QgW2Jvb2xdKSB7IHRocm93ICJNb2RlIGTigJlleMOpY3V0aW9uIGludmFsaWRlLiIgfQ0KICAgICAgICAgICAgICAgICRwbGFmb25kID0gaWYgKCRudWxsIC1lcSAkY29ycHMucGxhZm9uZCkgeyAxMDAwIH0gZWxzZSB7IFtpbnRdJGNvcnBzLnBsYWZvbmQgfQ0KICAgICAgICAgICAgICAgICRmaW4gPSBpZiAoJG51bGwgLWVxICRjb3Jwcy5maW4pIHsgW2ludF0kY29ycHMuZGVidXQgfSBlbHNlIHsgW2ludF0kY29ycHMuZmluIH0NCiAgICAgICAgICAgICAgICAkdHJhdmFpbCA9ICRvbmdsZXQuTGFuY2VyUmVxdWV0ZSgkY29ycHMuc3FsLFtpbnRdJGNvcnBzLmRlYnV0LCRmaW4sW2Jvb2xdJGNvcnBzLmNvdXJhbnRlLCRwbGFmb25kKQ0KICAgICAgICAgICAgICAgIFNlbmQtUHNTcWxpdGUgMjAwICR0cmF2YWlsLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKQ0KICAgICAgICAgICAgfQ0KICAgICAgICB9DQogICAgfQ0KfQ0K"))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJ2UQU7DMBBF90i9g/G6qcUOoaQ7FkgsQOUCxp42UxzbtScpvT1JQ0QJwa26sjLzv//zWHF+q52igwdWUmWWN3m3MCPtpuDrwLsCSN0uFZBkqpQhAhW8pnV2z4eylRUUvEHYexeIM+UsgW1le9RUFhoaVJAdP+YMLRJKk0UlDRR33SYG7QcLYAqOrZWzMsC64FqSfJh3fUIysHxZZavX56e3x1z0hVNjpIOBWALQYPcxizuDBAsVIz8jlt4bVJLQ2UEuvg/+7vShXTQ2DHXBg1RogS9z0VbaelQBPbEYVE8PcbGNXbtvjBQNWO2C8AGkokVd6QvE7Y2cUxJ8Ujp4E9AYSCkCbDBSSGpEHyRk5oPzbpQ4S89YVE7X5tR9nPRsFPFHNc6YAgKN3d1l2lkL40lcyjXeJIl3LnGKEqvu/8hUbK4DPPEn2RI5U1hbh5bqcO3YfuxJqP9TppgC7GoguI5oMCd5JhN+a09fhZFMHJ+FXBxfzdnNF4CjJtFHBQAA"))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEALUa227rNvJ9v4LWQyHBjDYpigK1j2MU53QXvZy2QFD0IQgWskTHTGTKlSjnZFN/177vl+0MbyIpOSnQbl5ikcPhcO4zZJpmZHVNXv5GSNJ3jHSy5aVMlvBdNqKThFdkRRJWcckbcVE1QjDWJZRIGP755mNT9TXrcsk+SdalvMqGlVVT9nsmZAeQgj2RX1nx+LE4pB5Isd3ycsdagKj5vWBIivqRdzUvWXqV5XtYcYRxWEMI/FgBNSIhayL6uiYLcry9vNOjGxx92RQd+/KLxdFhOCGQ+4LNcfe66DryjT7UB30mgkcQVUcOLStKmb9v9odGAP2KOYbiti9l06aHtjl0mZkgpOsPzA4uzZjc8S7vZCHhUOTlUBfbRlSL5PPLy4Q+NH0rinpxe0f3rOuKe7ZIklO4ktWsROoM826YTEPc5a4Q98xnsGOug4Fz8CMScBkubcS25ijBbVF3LJjb9N1zOHEyxzfs+MCrj00vgBx3fidpIFumCo1iRm7UheLQiPr2HpiWTe7xK6/rX8TebqOXbFm7x7OAENjS27MCVkk2sW22NHjvmSTIzr5lNwz0VeFsGXwLMpvphSCEvC141wi7qilLkKsP6xhkQZyUPva15Id6DO0g8o7/m5FrkIRZy8TXEhROjtd4kh2t2jcV33LGUk4fvHVcmYAv888+GyPbFV36kIWoik1tkRn5WMbEfHEo1VjZ1Mjl7vbhLh8whTDKlLtbfrfObx/mV3doqjNtqr7YK7Ytepl6JGjvAFuQ1fSWy5BWmMnvmWAtY+ADZF4WdQlyZmD6OKU3IOs1SYKNd+xTehx25VuSHnMYLDKLWH8uA7KaUjJlc4VsNrBAe5wsBNrUTYkwt47UbdOSFDSV8NXlkr/TWPKaiXu5W/L56ovLr74caCEaQ37ou136ddsWz/m2bfapWabdGad8rpbRcnVdKpt631Tsa5leZrlsbsCXi/v06ssM+FfdyKKV6ec0uUyyLH9ouEiTJHNkn8x/fWL0+ZefkrkmwgIDzl8O4Orew4kHTzPBKo2s6J5FSQpYUYOlF8oMaHPAf10s6xf4p4IINcZ7cqJHkw6Zi/GieCo4qohelRcHniZ7HY3+nsx5RQdO8mrh4Drwt2iNAEAkauzC7JerL0oMmeTIWgRcOPVb52aIkjzPzTEs8xwzUIfa3Dj4zPoAeYOBIO0wvqUvzv0DHgdrRJrlLcN94BeF6c5O35n5S/rFZXbKov1Y27K+9bXHWFCBMX1FWrCdiikfcfUV2uhPmwdwS/kje+5SifFAgo0Di7os33JRpaBPFisGsVZ2v3K5S8thY7uFCWCwid5Mmd+A71aN3oEhahqABKAgBIJJa5c6PrTNE/mmbSHQWuxru888If/9D0nmljqF2Bw/VmXNGxPsfOZEQVAFlMnth9UxbqP0baDvEGGKmnesvYGkZl94EdILToPKjsDBb8lyl6o0KNSclwKUQvKuU558IfNOLQFuJHOWG944tXDRFIBLDLIhHSbE+8dW4w2YduHlHD+DwwHy0pZ1TX1UVJlQLCEUc3C3P3krDNTSM4boDEOuQ8PjQPITUA4qyM9RPc5YRsTEiRLwoRAV69ZgW6JqWXqOwJCKDqJXgZ6LUR7RYnQPEjtOlTAXgxDePHy4y5FX4wwgCHcqBdZpeg/HAOawygVx7WNdNhXEMsc2G86W8aRjDfqEmXap4UTORMvuOWS+iD5GpF2ASW6BHT/2+w3ADblvbuYCfzXTYDnvvgVTQLotFPn9d4vt3ZX3cX11iX8jGx6zV+ZcHMGqKnbyXFVI9SnWDmMlTnLtc7zRQbs4j0M2rCU1b1lCbYZ/GjlInQQFiYweUnK1FZC3TLEoTr4yg0cnBGpWa062DCl9YD3qpVWexRl9KlGdylw0+4xqzKcIkasd9Jco26CQiOuUvKxZ4TExthQs16K5M2XIiSg3SFLmUv/BFJ3iKy9R1PWzhQn8w3nPMGHzBmOU0sM6SLAEFBltQ1loWVylsVG6rWXmpfXjeOy44fHmzzNM02RzgMh+Y5cXKL+T8cdC7nLgVTpSUp2gUg1QfIIEhIfZx0yzCK11Bkom2/p79qz4AdnWjm8lfGZvKAviMWhgISfvxsai6fBZqg7tbTHMvK2bXjr+uAoPrzQdDrkkj+9W7tjx1Hw+OlNRVemjt8eJMBDSmCxrStwnx7nkAR9Wa8DreBtT7vLgNGqnCXp8qNOUBpwLfhUrG3T5LVqAH/9M4wbSUtRDr+4cC8tuDRhyyWWtPKhaiPmfaPojq2vM/uRAta8RChZ9gEIAYfY9pk4C903myRIzSuzj/ADRSR02sSgTz0u8wtjRegBJAp3kcLqpojow8hiNPWLCRYcVaYL5ra3bQ/yexa9zzUvuK/KIQg2beFKd4M0M2BMNR/BGGN72uoMXOomg44DO8IFCaA0KjdCLOI1+3fxsdY8VCdEY1dFVR2+t2nvAsS6Z67kRwyZ7CwoD4rQe0Ot7GJN5cBQM5hL0WphMH6jCERwEQuqw3e3DnaM6cIO+h85e8eXnEpdIr5SNWK1RFVJooIUApCiVSBgBsRNZB46uXeN1iqEZWuSQYJxrOsZSfePEr/Uc386SW7aHBKtUWqgIDeNxNEQmT216zON8KYBxnNE4h6RE6YxyCu/+QHAagXQH07K5msjYXgEa+TEPXG/7mgvORluczR9ft9kgcp3JHTg9R8X/U4f8OsgvVnioIhPZma24vDo4KJswpQmt2qwINNg0BVt+zwWbNrgQtIOEnkcVQVjr/QvbsbYH4LPrnqk2KTYyL5KIq2/VMabPpog6Tdcy9hBrF69a5YpVRIPf9MVAUHOGU6zLYzsd1QuxqeuLH/R2XV+WwBfMB4DRUFaxEf5xzyQu8gJxvlpKqEQukOi50sL0I8JCQWtcy8a1t7k4iwIs/8vFlbjNB8ksJtTvr5VSy+qenROSsjTjjd8Q2Nuy+WPSIEHnRHuloI3THw4t3489wtjO/Tuisz0TP0YPDsKWW9owVO13vkVh69KTU8DhMEZ5RMXLwUdEt0hrgq3jcOYu75pWpmlBN9nqenNRQBgfxHIuZCEqjt3Z4Z5CidDsb6GwtnuCseZJ+ULe7nXXGH/pwjpckI06RcH9luMWaHLNf+vxdkBZ03AZ/bqpEKIqN0pEs9+M+hKBHZlK75E0W8vVsFT0RKtuGDMCGIvHZQAyZX1OsV6zvsfA+iYs8JFimItg9LHmc3/05H5PWI4Lxo/LkSk9eqbiGVNUfOotY9acVWF7eNbZlZPnfM1f+0cioWmPatbzRj5cvthMETRr7I1fdvSfLYfaMLxXct34METbKxpqunr2mj7sWztUqtUZ9UR1w9DpA6gqfOp7pMki2VwbQqBV3fRUX4ZtBQU70eddqSBFVUXIVkmibGWXJptewprEu/CSzwdIoe24WgCfUkBdqFfTind43VUtAifotqIOVSM+Nn3HPjRPYsFW1wzYxo74CgCvVGuZZrQR7yFpfVxshZWHbonH94M7rK+VqwJSDU2jZyVJ0fLiAulJBtJOAzmApOJHH8EFcIzXXeIBKTBIAhtxP0DiJ3gagPOkH9z9ZRGGutiwOlHmSaVtZFOY4OLQywGzdvkJ1VwXqredUHDwiyu6Lz4tdO8aS+eeLSyawFTG0gCufou7IM8jG7RPSRhQDbFf5grxKQtRNuJ79myl9mJ6ZY/sGWqF5BuBydxQJ5uHGOR0ygIsWhnB0w9WTNPMEOTWBUuU2mPvL3o3cBsQ5xB7+bqHefrugfqpOEV1vgAPJEp+KOokOv1Aua6Sp5DbAjo7t9b593ncQDJBOCFpMp+YmieZSptjqghxZAxJiefQMjoTLqUwNr9aDUNe5kFR84cAlHn73Hm7an8ziGHCfLjYNmAU/lXDsN6vx6aXm4YUbZsalB8jjhyb4qEQ1o78hHi2Mh0fqV2ius1MA5D5VWZufBVDg/Xay9A4htgiEeh1onSJ8qQiuCTETXpZfebrR+D+A46E5w/gInnoZToY0ReozBe2RKfGHaoB36Bjvt+rxRcHzirLeQxBfeQFh92cN1RCEJrRAu/iB+7nsvmhebKPO1SCrwPVH7PwSM45r+DoXLoLewVuB82LEkqSLPa6sbKo2IREFlr3gTD7KADsIp0kR4HDXtoIs4iTTBYYMHwtNuEe2IcU9KAZ7bM7iZmcK3O3rzV08EZLDw5gp7GMB2qhOlpdW+kpdPBxwPtC9aEh8u63OvIUSMUe0jRHg+43dlm4/rubn37MO/XKh2+fzYYOVv0NqdEJHz4OLzaDVol9LQPq2r/XGVHP6sWtTSlqvsG+OuR9TX9seUs5WBmziphY4o8QCPFJTfpintnQZvPAJDXdDVoWh6IE8YNyY+4ymxkwJUD7MscvwmDC8WXmVq9jGKK2WecYgTHAqXCeKKx2a9v4/cRKbGUAiZo0fZ4P5jGhpiscSw268EGRWo3XpxT0uVVFHf632j5MmxRj8aJfG7kJdxujfffpTpMIVgqljQN/CbCfYTsotLTPmML6yT3EhYxyeDCJXST3RDKCNX0fgJ/NAKhcx/WuGvOeVLiCd9SIeTG4jDdsFxa3xaJyO5fF29MUx0LIf2AlhiJe6MLwT59OVbUANNn109Mwa15L6GoPv92TmDHoBA9Q44a1b7yhiCiwry5xZcTyUeVdbACvuqHORuzT970Lld8iu6JHR7s0fPVM9avlk/IQgO2UYfn1PyHfOpwWLgAA"))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAJVVy27bMBC8F+g/8BIgBkpXcpykpdEvCXKgyZW0LUUqfNhyi/57SUuqpUhGkosfS3F2dmZ3tbbwQgvQ4C2QP6RQ0DIevNkRia5R/MRSaHc+oBItCI9GM2FUqPWO1KhpBVhWnm22WdN2kSNKX7FsR/5+/rROCUzwqFzEn4JyhaWm6KF2TID2YPtER8sblj52pIy/DtzeUgp0s9qRhkuJupzE9lz8Kq0JWvbhwmhJG6418JDOjZVg6d54b2qWNy1xRqEk3cPpdDXjqvgeVGRcc1vGkhQUflGYpRpec45qGdtHPLS+i0aSnjr8DcMJzTdzHqib4COPTtPvm6Txq0eerFHww2MN9jl5mHAjJPL4rUOMomCe74PiNv13U0JcJNodr1F696KGfshJTu4ebnY9hzzLbibOP35LpDqRk+vvkttCVzpYj4KrubF3vUQs3zbt102C6Y6aCCaACiNhSdur/eCCLbhI51GMTvjtpF5WGBEcPaDDvUrTEPVVqIGaonDgGZ2Iz1HCl/MvBSVomS58yOh5J5Nx7UOenxDaLk8NzvES3NiX+230wkQVC2WOfYOOrbkfU05QTBt/+1ShlKCfV7ORvDLnI4TFK5FLRvLH/xugT59dBfzQSMaszGh1oqJCJfvy6Z47dOMtc/HhrYUwLWA8rmPlBzznrdHlK3t56tzRwyNzBmOzkZ9RnruHpI5CF5vBnxQwCQLr1PozDIUjmMmme1M2WvDUvatLV3TblOvTsQILiUFs6d6gfP2wkD6N1rBICl6jOrGl0RvugahAXCE8lgyshWCX5rM7odKEdoa7D7FWnUy9LJjLfW00XEYpGxKijrWij6Mep5CedzRLK7wPROWN5eeGjCBgkyTXBRv4FGBr8OH8oqx527/m4vISt3EnHo6Ekk3cVasFPtP9NANkLJUkrWmuNu/BoFq8S9a1kVwBTS8ff15b1+v4B989jP7vBwAA"))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAG1WQW4cNxC8G/AfiD3HCwe5KcjBliVAyNqyLUU5c2e4KyYccszhSIqDAL7mCbnlFFg5BHlD9id+Saq6h7NrwRep2U02mzXV1dukOBRzab4zvz5+ZExn87vRHS1eXzxZfGX6nNrRl6PFxZvV2eUJPMO74IsTB/7Tce1CwP506/IFbfhaem591M3fLFt6mb25Tv7uuR2Q4Bjm4LMZozNreExr42DCpw9/uLs+pGyLGzNy+dj6oU/RrwNOnR2sNGVM8eSuT0y5subFamVCamxwBnk3aczRF2PHhte4WPLu3pkebtO4UpwJfihuqZn6n48RwGNff497N3V1ytU6pPXR4vnq/LmUZJvGDYOWtHJmcPkG1fJKXIDyWtPbYWmudvfZb7x7b4I1DYBOqGuP1LK+oHvr3o1+0OcBfux3dJvW8aTAs/vTNKw+4xRwdJ2PXzqlkQcH03iTfZ6uQ+2j8+HILJ6phXxu6G3j4DoRg8dLtjdWgsWXzNi5ZEGyqZD9p6tkYPo2NWMHpFHXi2oSTpc7l8/jNjhiKiv52klc2GGb4gHR+fon7nimKzOM0za69QY9cRYBaByPFpe/9Ch4zoSvI4HptV0ij1D9SzEQLbv7LeonLj+CXOmW5SlC+0fWpxHr7Bwjr7AHH636hc4MaaXYcKyoTLjPSee4piYWvrn2kvNULXaazQ34JjW8rva+adApp/OpfevUVIQPbw4uM3bHb6tLBkj+6fAcpa8eBjO73hayWZuQBEigt6uUUVLJzcqucT4768B0ApteqMUn4eMjBCYLfh0PRsJox33lvMDdua4PJNlLS3lYqnIo+vYQ34NHmxvfuqVZuaF6BiRCQ1tQzgwpFujX7p7Nib/TU7JrhJxmwXsG9isdbqhIvZUNiDNv66Afu48Z5lq2s/iM3cb2eJ7d/VMy7/GNn/KncR0UhpPNBq0kfBCVYZvFG4/90XV6xcnhmoTphfTkilpsRH4dHwQEvWKTYlP3nVabHwIZOuh1cIPwXSyAlMvoAt+XkzyrKWOmZo2UUJNvD5xoH+CRPRe1f1qn2aYmEwAkrEKL4MUkf7KmYIAlTthi4xYIUE2udx87N+sAK58kYO4WaBkUOR8t3qgxqVXOlAOMIx1BkKpC5+5v9DEUNo0D9fwG6qepKeyTRMyCV0aLTyDXPpsXxJuiQrBO9iNHXymBSglXO2aSu4kEU3bfVnFEDQd7VCXfP3FRvDJ07IZMRZHkUrFrfiCUy9XN6CpHNYCkl2KgDAaxvhp1pVdOJcluEz031f7laGMZy88UhJ9qdx+cMCZO1epxlMvFnOLBHJ7yBL+NUogapACN6iD/GO0Y6YMFUVvKmVrGoiovPN+ImLxFV46h2CIUD1Xe+wyNcQ+LBVMA0tfm6dOnukO7ci4EC8k1HCaWOsgfFEHG1DlPbgaMgD77znrh8mZ27u4x+uKW+WXW65gxOmfwa8O0aJFg8XEpbRhw0lav/vu3Ym3zVsqfmyoayvnw6cNfZBQJLfEzyE7OeLpcBFMH1e53MKSZJnjGiEfhropX6yEVgyLCl37mkHrYkK9+WFEMUlOU3mo8mAUPSP1l5S/4CSC6DPVeZ/lhMEPepMBrecHxZNaeYkPowDYFsE3ocUW2VWYLld2tEntCj2lQreQUU2CehtuBbDjT4ReY3UoSKL+OiCu1hA8ljQoRDU57cnr68bN4/Oi3bx8/+h/Fzhao/AoAAA=="))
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
$buf = [IO.MemoryStream]::new([Convert]::FromBase64String("H4sIAAAAAAAEAF1VvW4bMQzeA+QdiJsSNDWcIct1KAwjBlokQVqn2RUdbSuQJUc/RpCiQNc8Qreu1xfo3nuTPklJSXe2Ox1NkR/5fSLlKnoEH5ySoXp3fHQ7v7ZN1OhHDS6UUe4OnwP6k8rhU8SA1dnX4yOAoILDuvpMzu4Xe8HYuEWtyXlTLHC7U2xUwOjqqnvNFsw/XVVnDCVUg+yXTm3xBbaWkIdUDgMl1SjH4jPKGJBwLp+7NpkMnrzKmsFNNqABaaPzFOBRo8wB864tNtgIgclRZFDo4GR2cQbT4PSby9NcjvOFCdTeB0MSxZzXexnYRj+lGona0FJyAwkg8xGcZFQTXNdiwRbOYWIycY6ZMpGNFgtrmrq6zQZshINHjHS0ss5fqTVp5+tqurLKK+9Jrmj6rJ5Gg3AO3U84H49hPB4X5bZJ5bnY5SGoPVKkM0USN22N4RqTKDmmOKBRfmONetA4gokMUWjFMETSy1XXrkWps0bvxZIBrotFqIKxCmQfwdWIWl19TPyQ5Egipi+3o/LgBDQNRUlLvLo2/cqVtFoaopQ+u845MhnkUkaSFcl3uSaRJK5Jot5LXdGMOuoNmq59iIGF03+//9hTpdzUYkETg32t8ptukpmVM18O/e6UidMG1dVMmTSDVJbvwGfUQDPkRZnKu90P4O1xiTsPauQ1KwbLQVuSfTRr2Uz6BrsWQT0x13u6mkYkqD1/LkrcCVtwV91rEInzXiO9NgRJPaiF4vm879psJnXoCkTgc66SjrPBXVCmThOdjVxygW7Nzln6gqdiNKkOl4pkTnlL4RLSDdK8+5JQpsk2XLqurrDsavZ0LdBFeHQipQx4XVvGsEFJk87Slv5420uDoMUBabGlbWYlcmV4P1zQVihdV1+oFO69Kz4MbwvtQt7el7cEyiUCTygthhd8+f9j98+YXKEkUod9MHCw8ZGB+ykYwdQaH3VIu+aH9eqH1ZqlxtCT5h31Ko/U7IL7yQ8PbAiTafuD10/j4QP45zfsP1Ql63Aldq/f8dG3U/rD+Ad+U2AKQAYAAA=="))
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