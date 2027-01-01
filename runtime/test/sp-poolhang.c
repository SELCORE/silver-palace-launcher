/* sp-poolhang: ways to make the thread pool stand still or end the program
 *
 * usage: sp-poolhang [rounds]      every case in a process of its own, 30 s each at most
 *        sp-poolhang case <name>
 * ends with 0 when every case came through
 */
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static volatile LONG timeouts, signals, calls, stop;
static int bad;
static int rounds = 300;

static void check( int ok, const char *what )
{
    if (ok) return;
    printf( "  wrong: %s\n", what ); fflush( stdout );
    bad++;
}

/* a wait without WT_EXECUTEONLYONCE times out again and again and still takes a signal */
static void CALLBACK wait_cb( void *arg, BOOLEAN timeout ) { InterlockedIncrement( timeout ? &timeouts : &signals ); }
static void repeat( ULONG flags )
{
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL ), wait;

    timeouts = signals = 0;
    RegisterWaitForSingleObject( &wait, event, wait_cb, NULL, 50, flags );
    Sleep( 600 );
    printf( "  %ld timeouts in 600 ms\n", timeouts );
    check( timeouts >= 4 && timeouts <= 13, "a wait of 50 ms does not time out about every 50 ms" );
    SetEvent( event );
    Sleep( 200 );
    check( signals == 1, "no signal after the first timeout" );
    UnregisterWaitEx( wait, INVALID_HANDLE_VALUE );

    /* zero must not turn into a loop that never rests */
    timeouts = signals = 0;
    RegisterWaitForSingleObject( &wait, event, wait_cb, NULL, 0, flags );
    Sleep( 200 );
    printf( "  %ld timeouts with 0 ms\n", timeouts );
    check( timeouts >= 1 && timeouts < 1000, "a wait of 0 ms" );
    UnregisterWaitEx( wait, INVALID_HANDLE_VALUE );
    CloseHandle( event );
}
static void c_repeat(void) { repeat( WT_EXECUTEDEFAULT ); }
static void c_repeatin(void) { repeat( WT_EXECUTEINWAITTHREAD ); }

/* callbacks in the wait thread take back the waits that time out together with them */
static HANDLE many[20];
static void CALLBACK remove_others( void *arg, BOOLEAN timeout )
{
    int i;
    for (i = 0; i < 20; i++)
    {
        HANDLE h;
        if (i == (INT_PTR)arg) continue;
        if ((h = InterlockedExchangePointer( &many[i], NULL ))) UnregisterWait( h );
    }
    InterlockedIncrement( &calls );
}
static void c_together(void)
{
    HANDLE event = CreateEventW( NULL, TRUE, FALSE, NULL ), h;
    int r, i;

    for (r = 0; r < rounds / 3; r++)
    {
        for (i = 0; i < 20; i++)
            RegisterWaitForSingleObject( &many[i], event, remove_others, (void *)(INT_PTR)i, 10,
                                         WT_EXECUTEINWAITTHREAD | WT_EXECUTEONLYONCE );
        Sleep( 15 );
        for (i = 0; i < 20; i++) if ((h = InterlockedExchangePointer( &many[i], NULL ))) UnregisterWaitEx( h, INVALID_HANDLE_VALUE );
    }
    printf( "  %ld callbacks\n", calls );
    check( calls >= r, "callbacks are missing" );
}

/* one thread waits for a callback, another one cancels it */
static HANDLE gate;
static void CALLBACK blocker( PTP_CALLBACK_INSTANCE inst, void *arg, PTP_WORK work ) { WaitForSingleObject( gate, INFINITE ); }
static void CALLBACK count_work( PTP_CALLBACK_INSTANCE inst, void *arg, PTP_WORK work ) { InterlockedIncrement( &calls ); }
static DWORD WINAPI wait_work( void *work ) { WaitForThreadpoolWorkCallbacks( work, FALSE ); return 0; }
static void c_cancel(void)
{
    TP_CALLBACK_ENVIRON env;
    PTP_POOL pool = CreateThreadpool( NULL );
    PTP_WORK block, work;
    HANDLE thread;
    int r, stuck = 0;

    gate = CreateEventW( NULL, FALSE, FALSE, NULL );
    SetThreadpoolThreadMaximum( pool, 1 );
    InitializeThreadpoolEnvironment( &env );
    SetThreadpoolCallbackPool( &env, pool );
    block = CreateThreadpoolWork( blocker, NULL, &env );
    for (r = 0; r < 20; r++)
    {
        work = CreateThreadpoolWork( count_work, NULL, &env );
        SubmitThreadpoolWork( block );
        SubmitThreadpoolWork( work );
        thread = CreateThread( NULL, 0, wait_work, work, 0, NULL );
        Sleep( 20 );
        WaitForThreadpoolWorkCallbacks( work, TRUE );
        if (WaitForSingleObject( thread, 500 )) stuck++;
        SetEvent( gate );
        WaitForThreadpoolWorkCallbacks( block, FALSE );
    }
    printf( "  %d of %d threads still waited for a cancelled callback\n", stuck, r );
    check( !stuck, "a thread waits for ever for a cancelled callback" );
}

/* a timer that is due after its pool was closed */
static void CALLBACK count_timer( PTP_CALLBACK_INSTANCE inst, void *arg, PTP_TIMER timer ) { InterlockedIncrement( &calls ); }
static void c_closed(void)
{
    int r;
    for (r = 0; r < 20; r++)
    {
        LARGE_INTEGER when = {.QuadPart = -200000};
        TP_CALLBACK_ENVIRON env;
        PTP_POOL pool = CreateThreadpool( NULL );
        PTP_TIMER timer;

        InitializeThreadpoolEnvironment( &env );
        SetThreadpoolCallbackPool( &env, pool );
        timer = CreateThreadpoolTimer( count_timer, NULL, &env );
        SetThreadpoolTimer( timer, (FILETIME *)&when, 0, 0 );
        CloseThreadpool( pool );
        Sleep( 40 );
        WaitForThreadpoolTimerCallbacks( timer, FALSE );
        CloseThreadpoolTimer( timer );
    }
}

/* groups are released while their waits, timers and work run and end */
static void CALLBACK group_wait( PTP_CALLBACK_INSTANCE inst, void *arg, PTP_WAIT wait, TP_WAIT_RESULT res ) { InterlockedIncrement( &calls ); }
static void CALLBACK simple( PTP_CALLBACK_INSTANCE inst, void *arg ) { InterlockedIncrement( &calls ); }
static DWORD WINAPI groups( void *arg )
{
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    int r, i;

    for (r = 0; r < rounds * 4 && !bad; r++)
    {
        TP_CALLBACK_ENVIRON env;
        PTP_CLEANUP_GROUP group = CreateThreadpoolCleanupGroup();
        PTP_WAIT waits[6];

        InitializeThreadpoolEnvironment( &env );
        SetThreadpoolCallbackCleanupGroup( &env, group, NULL );
        for (i = 0; i < 6; i++)
        {
            LARGE_INTEGER when = {.QuadPart = -(r % 7) * 1000};
            PTP_TIMER timer = CreateThreadpoolTimer( count_timer, NULL, &env );
            waits[i] = CreateThreadpoolWait( group_wait, NULL, &env );
            SetThreadpoolWait( waits[i], event, (FILETIME *)&when );
            SetThreadpoolTimer( timer, (FILETIME *)&when, 0, 0 );
            TrySubmitThreadpoolCallback( simple, NULL, &env );
        }
        SetEvent( event );
        for (i = 0; i < 3; i++) CloseThreadpoolWait( waits[i] );
        CloseThreadpoolCleanupGroupMembers( group, r & 1, NULL );
        CloseThreadpoolCleanupGroup( group );
    }
    CloseHandle( event );
    return 0;
}
static void c_groups(void)
{
    HANDLE t[8];
    int i;
    for (i = 0; i < 8; i++) t[i] = CreateThread( NULL, 0, groups, NULL, 0, NULL );
    WaitForMultipleObjects( 8, t, TRUE, INFINITE );
    printf( "  %ld callbacks\n", calls );
}

/* callbacks that keep their dll loaded, while the loader lock holder uses the pool as a DllMain would */
static LONG (WINAPI *lock_loader)( ULONG, ULONG *, ULONG_PTR * );
static LONG (WINAPI *unlock_loader)( ULONG, ULONG_PTR );
static DWORD WINAPI with_lock( void *arg )
{
    int r;

    for (r = 0; r < rounds * 30 && !stop; r++)   /* bounded: without that it fills the pool faster than it empties */
    {
        ULONG_PTR magic;
        ULONG result;
        int i;
        lock_loader( 0, &result, &magic );
        for (i = 0; i < 20; i++) TrySubmitThreadpoolCallback( simple, NULL, NULL );
        unlock_loader( 0, magic );
        Sleep( 0 );
    }
    return 0;
}
static void c_library(void)
{
    HANDLE t = CreateThread( NULL, 0, with_lock, NULL, 0, NULL );
    int r, i;
    for (r = 0; r < rounds; r++)
    {
        TP_CALLBACK_ENVIRON env;
        LARGE_INTEGER when = {0};
        HMODULE lib = LoadLibraryA( "version.dll" );
        PTP_WORK work;
        PTP_WAIT wait;

        InitializeThreadpoolEnvironment( &env );
        SetThreadpoolCallbackLibrary( &env, lib );
        work = CreateThreadpoolWork( count_work, NULL, &env );
        wait = CreateThreadpoolWait( group_wait, NULL, &env );
        SetThreadpoolWait( wait, GetCurrentProcess(), (FILETIME *)&when );
        for (i = 0; i < 10; i++) { SubmitThreadpoolWork( work ); TrySubmitThreadpoolCallback( simple, NULL, &env ); }
        CloseThreadpoolWait( wait );
        CloseThreadpoolWork( work );
        FreeLibrary( lib );
    }
    stop = 1;
    WaitForSingleObject( t, INFINITE );
    printf( "  %ld callbacks\n", calls );
}

/* reads whose callbacks are cancelled before the program takes the read back */
static void CALLBACK count_io( PTP_CALLBACK_INSTANCE inst, void *arg, void *ov, ULONG res, ULONG_PTR n, PTP_IO io ) { InterlockedIncrement( &calls ); }
static DWORD WINAPI wait_io( void *io ) { WaitForThreadpoolIoCallbacks( io, FALSE ); return 0; }
static void c_io(void)
{
    char name[64], buf[16];
    int r, stuck = 0;

    sprintf( name, "\\\\.\\pipe\\sp-poolhang-%lu", GetCurrentProcessId() );
    for (r = 0; r < 20; r++)
    {
        HANDLE server = CreateNamedPipeA( name, PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED, 0, 1, 4096, 4096, 0, NULL );
        HANDLE client = CreateFileA( name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL ), t;
        PTP_IO io = CreateThreadpoolIo( server, count_io, NULL, NULL );
        OVERLAPPED ov = {0};
        LONG before;
        DWORD n;

        StartThreadpoolIo( io );                       /* an operation that then is not started */
        WaitForThreadpoolIoCallbacks( io, TRUE );
        CancelThreadpoolIo( io );
        t = CreateThread( NULL, 0, wait_io, io, 0, NULL );
        if (WaitForSingleObject( t, 300 )) stuck++;

        before = calls;                                /* and the object still works */
        StartThreadpoolIo( io );
        ReadFile( server, buf, sizeof(buf), NULL, &ov );
        WriteFile( client, "x", 1, &n, NULL );
        GetOverlappedResult( server, &ov, &n, TRUE );
        Sleep( 10 );
        check( calls == before + 1, "a read without its callback" );
        CloseHandle( client );
        CloseHandle( server );
        CloseThreadpoolIo( io );
    }
    printf( "  %d of %d waits for reads never ended\n", stuck, r );
    check( !stuck, "a wait for reads never ends" );
}

static const struct { const char *name; void (*func)(void); } cases[] =
{
    { "repeat", c_repeat }, { "repeatin", c_repeatin }, { "together", c_together }, { "cancel", c_cancel },
    { "closed", c_closed }, { "groups", c_groups }, { "library", c_library }, { "io", c_io },
};

int main( int argc, char **argv )
{
    HMODULE ntdll = GetModuleHandleA( "ntdll.dll" );
    int i, wrong = 0;

    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    lock_loader = (void *)GetProcAddress( ntdll, "LdrLockLoaderLock" );
    unlock_loader = (void *)GetProcAddress( ntdll, "LdrUnlockLoaderLock" );
    if (argc > 2 && !strcmp( argv[1], "case" ))
    {
        if (argc > 3) rounds = atoi( argv[3] );
        for (i = 0; i < ARRAYSIZE(cases); i++) if (!strcmp( argv[2], cases[i].name )) cases[i].func();
        fflush( stdout );
        return bad ? 1 : 0;
    }
    if (argc > 1) rounds = atoi( argv[1] );
    for (i = 0; i < ARRAYSIZE(cases); i++)
    {
        STARTUPINFOA si = { sizeof(si) };
        PROCESS_INFORMATION pi;
        char cmd[MAX_PATH + 64], self[MAX_PATH];
        DWORD code = 0, start = GetTickCount();

        GetModuleFileNameA( NULL, self, MAX_PATH );
        sprintf( cmd, "\"%s\" case %s %d", self, cases[i].name, rounds );
        if (!CreateProcessA( NULL, cmd, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi )) { wrong++; continue; }
        if (WaitForSingleObject( pi.hProcess, 30000 ))
        {
            TerminateProcess( pi.hProcess, 99 );
            printf( "WRONG %s: stands still\n", cases[i].name );
            wrong++;
        }
        else
        {
            GetExitCodeProcess( pi.hProcess, &code );
            printf( "%s %s: code %lx, %lu ms\n", code ? "WRONG" : "ok   ", cases[i].name, code, GetTickCount() - start );
            if (code) wrong++;
        }
        fflush( stdout );
        CloseHandle( pi.hProcess );
        CloseHandle( pi.hThread );
    }
    printf( "%d cases, %d wrong\n", i, wrong );
    return wrong != 0;
}
