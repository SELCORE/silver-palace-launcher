/* sp-classrace: window classes and fonts that several threads use at the same moment.
 * Several threads register the same window class at the same time and use it at once, or one thread
 * registers and removes it while the others make windows of it. Windows does each of these calls as a
 * whole. Wine 11.0 told the server about a class before it was filled in and removed it from the server
 * before its own list, so another thread got a window without a window procedure, was told that a
 * registered class does not exist, or waited for ever with the lock of all windows held.
 *
 * sp-classrace [rounds [mode]]: a line for each mode, exit code = number of bad modes. Only message
 * windows, nothing on the screen.
 *   plain, icon  all register, use and remove the same class (with an icon registering takes longer)
 *   churn        one registers and removes it, the others make windows of it
 *   other        one registers and removes it, the others make windows of another class
 *   info         one registers and removes it, the others ask for its GetClassInfoEx
 *   first        the first window class of the program, while a thread that is loading a DLL (it has the loader
 *                lock) comes to register one too: in Wine up to 11.21 both waited for each other for ever
 *   text         all use the same new font for the first time: Wine up to 11.21 breaks its list of text caches
 *
 * Build (i686 for the 32-bit one): x86_64-w64-mingw32-gcc -O2 -Wall -o sp-classrace.exe sp-classrace.c \
 *   -lgdi32 -lusp10
 */
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <usp10.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define THREADS 4
#define CLASS_NAME "sp-classrace"

enum { NO_CLASS, NO_INFO, BAD_INFO, NO_WINDOW, BAD_PROC, NO_MESSAGE, STUCK, NO_TEXT, PROBLEMS };
static const char *class_name = CLASS_NAME;
static const char *const problem_name[PROBLEMS] =
{
    "register failed", "class not found", "wrong class info", "no window", "wrong window procedure",
    "window got no messages", "class can't be removed",
    "wrong text size"
};
static LONG problems[PROBLEMS];
static volatile LONG waiting, generation;
static HICON icon;
static int rounds;
static BOOL use_icon;
static volatile LONG stop, removing;
static DWORD tls_created;

static LRESULT CALLBACK proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    if (msg == WM_NCCREATE) TlsSetValue( tls_created, (void *)1 );
    return DefWindowProcA( hwnd, msg, wp, lp );
}

static void bad( int problem ) { InterlockedIncrement( &problems[problem] ); }

/* TRUE for the last thread to arrive; no system call, so that all go on at the same moment */
static BOOL barrier( void )
{
    LONG old = generation;

    if (InterlockedIncrement( &waiting ) == THREADS)
    {
        waiting = 0;
        InterlockedIncrement( &generation );
        return TRUE;
    }
    while (generation == old) SwitchToThread();
    return FALSE;
}

static BOOL register_class( const char *name )
{
    WNDCLASSEXA wc = { sizeof(wc) };

    wc.lpfnWndProc = proc;
    wc.hInstance = GetModuleHandleA( NULL );
    wc.lpszClassName = name;
    wc.cbWndExtra = 16;
    if (use_icon) wc.hIcon = icon;
    return RegisterClassExA( &wc ) != 0;
}

static void check_info( BOOL must_exist )
{
    WNDCLASSEXA wc = { sizeof(wc) };

    if (!GetClassInfoExA( GetModuleHandleA( NULL ), CLASS_NAME, &wc ))
    {
        if (must_exist) bad( NO_INFO );
    }
    else if (wc.lpfnWndProc != proc || wc.cbWndExtra != 16 || (use_icon && wc.hIcon != icon)) bad( BAD_INFO );
}

static void check_window( BOOL must_exist )
{
    HWND hwnd;

    TlsSetValue( tls_created, NULL );
    hwnd = CreateWindowExA( 0, class_name, "", 0, 0, 0, 0, 0, HWND_MESSAGE, 0, GetModuleHandleA( NULL ), NULL );
    if (!hwnd)
    {
        if (must_exist) bad( NO_WINDOW );
        return;
    }
    if (!TlsGetValue( tls_created )) bad( NO_MESSAGE );
    if ((WNDPROC)GetWindowLongPtrA( hwnd, GWLP_WNDPROC ) != proc) bad( BAD_PROC );
    DestroyWindow( hwnd );
}

static DWORD WINAPI together( void *arg )
{
    for (int i = 0; i < rounds; i++)
    {
        barrier();
        if (!register_class( CLASS_NAME ) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) bad( NO_CLASS );
        check_info( TRUE );
        check_window( TRUE );
        if (barrier() && !UnregisterClassA( CLASS_NAME, GetModuleHandleA( NULL ) )) bad( STUCK );
    }
    return 0;
}

static DWORD WINAPI use_window( void *arg )
{
    BOOL other = strcmp( class_name, CLASS_NAME );

    while (!stop)
    {
        if (other || !removing) check_window( other );
        else SwitchToThread();
    }
    return 0;
}

static DWORD WINAPI use_info( void *arg )
{
    while (!stop) check_info( FALSE );
    return 0;
}

static HANDLE loading;

static DWORD WINAPI first_class( void *arg )
{
    LONG (WINAPI *lock)( ULONG, ULONG *, ULONG_PTR * ) = (void *)GetProcAddress( GetModuleHandleA( "ntdll" ), "LdrLockLoaderLock" );
    LONG (WINAPI *unlock)( ULONG, ULONG_PTR ) = (void *)GetProcAddress( GetModuleHandleA( "ntdll" ), "LdrUnlockLoaderLock" );
    WNDCLASSEXA wc = { sizeof(wc) };
    ULONG_PTR cookie = 0;
    HWND hwnd;

    if (arg)  /* the one that loads a DLL */
    {
        lock( 0, NULL, &cookie );
        SetEvent( loading );
        Sleep( 200 );
    }
    else WaitForSingleObject( loading, INFINITE );
    class_name = CLASS_NAME;
    if (!register_class( arg ? CLASS_NAME "-dll" : CLASS_NAME )) bad( NO_CLASS );
    if (arg) unlock( 0, cookie );
    if (!(hwnd = CreateWindowExA( 0, "Edit", "text", 0, 0, 0, 0, 0, HWND_MESSAGE, 0, 0, NULL ))) bad( NO_WINDOW );
    if (GetWindowTextLengthA( hwnd ) != 4) bad( NO_MESSAGE );
    if (GetClassLongPtrA( hwnd, GCLP_HCURSOR ) != (ULONG_PTR)LoadCursorA( 0, (const char *)IDC_IBEAM )) bad( BAD_INFO );
    if (!GetClassInfoExA( 0, "Button", &wc ) || wc.hCursor != LoadCursorA( 0, (const char *)IDC_ARROW )) bad( BAD_INFO );
    DestroyWindow( hwnd );
    return 0;
}

static DWORD WINAPI use_font( void *arg )
{
    HDC dc = CreateCompatibleDC( 0 );

    for (int i = 0; i < rounds; i++)
    {
        HFONT font = CreateFontA( 10 + i % 100, 0, 0, 0, 100 + i / 100, FALSE, 0, 0, DEFAULT_CHARSET, 0, 0, 0, 0, "Tahoma" );
        HGDIOBJ old = SelectObject( dc, font );
        SCRIPT_CACHE cache = NULL;
        TEXTMETRICA tm;
        long height = 0;

        GetTextMetricsA( dc, &tm );
        barrier();
        if (ScriptCacheGetHeight( dc, &cache, &height ) != S_OK || height != tm.tmHeight) bad( NO_TEXT );
        barrier();
        ScriptFreeCache( &cache );
        SelectObject( dc, old );
        DeleteObject( font );
    }
    DeleteDC( dc );
    return 0;
}

static int report( const char *mode )
{
    int ret = 0;

    for (int i = 0; i < PROBLEMS; i++)
    {
        if (!problems[i]) continue;
        printf( "%-6s %ldx %s\n", mode, problems[i], problem_name[i] );
        ret = 1;
    }
    return ret;
}

static int run( const char *mode )
{
    BOOL info = !strcmp( mode, "info" ), other = !strcmp( mode, "other" );
    BOOL churn = other || !strcmp( mode, "churn" );
    HANDLE threads[THREADS];

    if (!strcmp( mode, "first" ))
    {
        loading = CreateEventA( NULL, TRUE, FALSE, NULL );
        for (int i = 0; i < 2; i++) threads[i] = CreateThread( NULL, 0, first_class, (void *)(ULONG_PTR)i, 0, NULL );
        WaitForMultipleObjects( 2, threads, TRUE, INFINITE );
        return report( mode );
    }
    use_icon = !strcmp( mode, "icon" );
    icon = LoadIconA( 0, (const char *)IDI_APPLICATION );
    tls_created = TlsAlloc();
    if (other)
    {
        class_name = "sp-classrace-other";
        if (!register_class( class_name )) bad( NO_CLASS );
    }
    for (int i = 0; i < THREADS; i++)
        threads[i] = CreateThread( NULL, 0, churn ? use_window : info ? use_info : !strcmp( mode, "text" ) ? use_font : together, NULL, 0, NULL );
    for (int i = 0; (churn || info) && i < rounds; i++)
    {
        if (!register_class( CLASS_NAME )) bad( NO_CLASS );
        removing = 1;  /* or there would always be a window */
        for (int j = 0; !UnregisterClassA( CLASS_NAME, GetModuleHandleA( NULL ) ); j++)
        {
            if (GetLastError() != ERROR_CLASS_HAS_WINDOWS || j == 100000)
            {
                bad( STUCK );
                break;
            }
            SwitchToThread();
        }
        removing = 0;
    }
    stop = 1;
    WaitForMultipleObjects( THREADS, threads, TRUE, INFINITE );
    return report( mode );
}

int main( int argc, char **argv )
{
    static const char *const modes[] = { "plain", "icon", "churn", "other", "info", "first", "text" };
    char exe[MAX_PATH], cmd[MAX_PATH + 64];
    int count = 0;

    setvbuf( stdout, NULL, _IONBF, 0 );
    rounds = argc > 1 ? atoi( argv[1] ) : 2000;
    if (argc > 3)  /* the child */
    {
        SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
        return run( argv[2] );
    }
    GetModuleFileNameA( NULL, exe, sizeof(exe) );
    GetDesktopWindow();  /* or the first child has to wait for its start */
    for (int i = 0, tries = 0; i < ARRAYSIZE(modes); i++, tries = 0)
    {
        BOOL first = !strcmp( modes[i], "first" );  /* one try for each start of the program */
        STARTUPINFOA si = { sizeof(si) };
        PROCESS_INFORMATION pi;
        DWORD code;

        if (argc > 2 && strcmp( argv[2], modes[i] )) continue;
        sprintf( cmd, "\"%s\" %d %s child", exe, rounds, modes[i] );
        do
        {
            if (!CreateProcessA( exe, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi )) return 100;
            if (WaitForSingleObject( pi.hProcess, first ? 15000 : 60000 )) TerminateProcess( pi.hProcess, WAIT_TIMEOUT );
            WaitForSingleObject( pi.hProcess, INFINITE );
            GetExitCodeProcess( pi.hProcess, &code );
            CloseHandle( pi.hProcess );
            CloseHandle( pi.hThread );
        }
        while (first && !code && ++tries < 10);
        printf( "%-6s %s, exit code %#lx\n", modes[i], code == WAIT_TIMEOUT ? "HUNG" : code ? "BAD" : "ok", code );
        if (code) count++;
    }
    return count;
}
