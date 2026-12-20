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
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_total_changes(IntPtr db);
    // 3.7.4 : seule une instruction qui n'écrit pas peut garder son curseur ouvert (F-101).
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_stmt_readonly(IntPtr stmt);
    // Fonctions récentes : ne jamais les appeler directement, passer par Changes, TotalChanges,
    // EtatTransaction et PositionErreur. Windows 10 fournit une winsqlite3 bien plus ancienne
    // (3.23 et 3.29 constatées) où ces points d'entrée n'existent pas.
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_changes64(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern long sqlite3_total_changes64(IntPtr db);
    [DllImport(L, CallingConvention = CallingConvention.StdCall)] public static extern int sqlite3_txn_state(IntPtr db, IntPtr schema);

    public static readonly int VersionReelle = sqlite3_libversion_number();
    // PSSQLITE_SIMULER_VERSION sert aux tests : elle ne peut que baisser la version vue par l'application.
    public static readonly int Version = VersionVue(Environment.GetEnvironmentVariable("PSSQLITE_SIMULER_VERSION"));
    public static bool Simulee { get { return Version != VersionReelle; } }
    public static string VersionTexte { get { return Texte(Version); } }
    // Texte unique pour la barre d'état, « À propos » et la console.
    public static string VersionAffichee { get {
        string reelle = PtrToStr(sqlite3_libversion());
        return Simulee ? VersionTexte + " (simulée, réelle " + reelle + ")" : reelle;
    } }
    public static string Texte(int v) { return (v / 1000000) + "." + (v / 1000 % 1000) + "." + (v % 1000); }
    static int VersionVue(string s) {
        if (String.IsNullOrEmpty(s)) return VersionReelle;
        string[] p = s.Trim().Split('.');
        int a, b, c = 0;
        if (p.Length < 2 || p.Length > 3 || !Int32.TryParse(p[0], out a) || !Int32.TryParse(p[1], out b) ||
            (p.Length == 3 && !Int32.TryParse(p[2], out c)) || a != 3 || b < 0 || b > 999 || c < 0 || c > 999)
            return VersionReelle;
        int v = a * 1000000 + b * 1000 + c;
        return v < VersionReelle ? v : VersionReelle;
    }
    static volatile bool sans64, sansEtat, sansPosition;
    public static long Changes(IntPtr db) {
        if (Version >= 3037000 && !sans64) {
            try { return sqlite3_changes64(db); } catch (EntryPointNotFoundException) { sans64 = true; }
        }
        return sqlite3_changes(db);
    }
    public static long TotalChanges(IntPtr db) {
        if (Version >= 3037000 && !sans64) {
            try { return sqlite3_total_changes64(db); } catch (EntryPointNotFoundException) { sans64 = true; }
        }
        return sqlite3_total_changes(db);
    }
    // 0 aucune, 1 lecture, 2 écriture ; -1 : transaction ouverte dont la DLL ne sait pas dire le mode.
    public static int EtatTransaction(IntPtr db) {
        if (Version >= 3034000 && !sansEtat) {
            try { return sqlite3_txn_state(db, IntPtr.Zero); } catch (EntryPointNotFoundException) { sansEtat = true; }
        }
        return sqlite3_get_autocommit(db) != 0 ? 0 : -1;
    }
    // Fonctions réduites par une DLL plus ancienne que celle de développement (3.43).
    public static string[] Limitations() {
        var l = new System.Collections.Generic.List<string>();
        if (Version < 3034000 || sansEtat) l.Add("Mode de transaction (lecture ou écriture) inconnu, avant 3.34");
        if (Version < 3035000) l.Add("Grille éditable en lecture seule, RETURNING arrive en 3.35");
        if (Version < 3037000) l.Add("Tables STRICT indisponibles, avant 3.37");
        if (Version < 3038000 || sansPosition) l.Add("Position des erreurs inconnue, avant 3.38");
        if (Version < 3039000) l.Add("Jointures RIGHT et FULL refusées par le moteur, avant 3.39");
        return l.ToArray();
    }
    public static bool PositionDisponible { get { return Version >= 3038000 && !sansPosition; } }
    // -1 si la position de l'erreur est inconnue.
    public static int PositionErreur(IntPtr db) {
        if (!PositionDisponible) return -1;
        try { return sqlite3_error_offset(db); } catch (EntryPointNotFoundException) { sansPosition = true; return -1; }
    }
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
