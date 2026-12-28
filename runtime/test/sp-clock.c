/* Every way to wait for three seconds, all at once. After one second the file on the command line is made, which tells ci-clock.c to change
 * the system clock. That must not matter: a relative time counts on a clock of its own on Windows. Timers that repeat go on, too.
 *
 * sp-clock [file]: exit code 0 = all of them ended after three seconds.
 * Build: x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-clock.exe sp-clock.c -lwinmm -lsynchronization
 */
#define _WIN32_WINNT 0x0a00
#include <windows.h>
#include <stdio.h>

#define LENGTH 3000

static CRITICAL_SECTION cs;
static CONDITION_VARIABLE cv;
static SRWLOCK srw;
static HANDLE never;
static LARGE_INTEGER relative = { .QuadPart = -LENGTH * 10000ll };

static void do_sleep( void )    { Sleep( LENGTH ); }
static void do_sleepex( void )  { SleepEx( LENGTH, TRUE ); }
static void do_wait( void )     { WaitForSingleObject( never, LENGTH ); }
static void do_alertable( void ) { WaitForSingleObjectEx( never, LENGTH, TRUE ); }
static void do_message( void )  { MsgWaitForMultipleObjects( 1, &never, FALSE, LENGTH, QS_ALLINPUT ); }
static void do_cv( void )       { EnterCriticalSection( &cs ); SleepConditionVariableCS( &cv, &cs, LENGTH ); LeaveCriticalSection( &cs ); }
static void do_srw( void )      { AcquireSRWLockExclusive( &srw ); SleepConditionVariableSRW( &cv, &srw, LENGTH, 0 ); ReleaseSRWLockExclusive( &srw ); }
static void do_address( void )  { static LONG value; LONG same = 0; WaitOnAddress( &value, &same, sizeof(value), LENGTH ); }
static void do_timer( void )    { HANDLE t = CreateWaitableTimerW( NULL, FALSE, NULL ); SetWaitableTimer( t, &relative, 0, NULL, NULL, FALSE ); WaitForSingleObject( t, INFINITE ); }

static void do_window_timer( void )
{
    MSG msg;

    SetTimer( NULL, 0, LENGTH, NULL );
    while (GetMessageW( &msg, NULL, 0, 0 ) && msg.message != WM_TIMER) {}
}

static void do_pipe( void )
{
    HANDLE pipe = CreateNamedPipeW( L"\\\\.\\pipe\\sp-clock", PIPE_ACCESS_DUPLEX, 0, 1, 0, 0, 0, NULL ), client = CreateFileW( L"\\\\.\\pipe\\sp-clock", GENERIC_READ, 0, NULL, OPEN_EXISTING, 0, NULL );

    WaitNamedPipeW( L"\\\\.\\pipe\\sp-clock", LENGTH );  /* the only one is taken */
    CloseHandle( client );
    CloseHandle( pipe );
}

static void CALLBACK pool_timer( PTP_CALLBACK_INSTANCE instance, void *event, PTP_TIMER t ) { SetEvent( event ); }
static void CALLBACK pool_wait( PTP_CALLBACK_INSTANCE instance, void *event, PTP_WAIT w, TP_WAIT_RESULT result ) { SetEvent( event ); }
static void CALLBACK old_timer( void *event, BOOLEAN timeout ) { SetEvent( event ); }

static void do_pool_timer( void )
{
    HANDLE done = CreateEventW( NULL, FALSE, FALSE, NULL );
    SetThreadpoolTimer( CreateThreadpoolTimer( pool_timer, done, NULL ), (FILETIME *)&relative, 0, 0 );
    WaitForSingleObject( done, INFINITE );
}

static void do_pool_wait( void )
{
    HANDLE done = CreateEventW( NULL, FALSE, FALSE, NULL );
    SetThreadpoolWait( CreateThreadpoolWait( pool_wait, done, NULL ), never, (FILETIME *)&relative );
    WaitForSingleObject( done, INFINITE );
}

static void do_registered( void )
{
    HANDLE wait, done = CreateEventW( NULL, FALSE, FALSE, NULL );
    RegisterWaitForSingleObject( &wait, never, old_timer, done, LENGTH, WT_EXECUTEONLYONCE );
    WaitForSingleObject( done, INFINITE );
}

static void do_timer_queue( void )
{
    HANDLE timer, done = CreateEventW( NULL, FALSE, FALSE, NULL );
    CreateTimerQueueTimer( &timer, NULL, old_timer, done, LENGTH, 0, 0 );
    WaitForSingleObject( done, INFINITE );
}

/* thirty calls, one every hundred ms */
static LONG mm_calls;
static void CALLBACK mm_proc( UINT id, UINT msg, DWORD_PTR event, DWORD_PTR a, DWORD_PTR b ) { if (InterlockedIncrement( &mm_calls ) == LENGTH / 100) SetEvent( (HANDLE)event ); }
static void do_mm_timer( void )
{
    HANDLE done = CreateEventW( NULL, FALSE, FALSE, NULL );
    timeSetEvent( 100, 0, mm_proc, (DWORD_PTR)done, TIME_PERIODIC );
    WaitForSingleObject( done, INFINITE );
}

static LONG pool_calls;
static void CALLBACK pool_repeat( PTP_CALLBACK_INSTANCE instance, void *event, PTP_TIMER t ) { if (InterlockedIncrement( &pool_calls ) == LENGTH / 100) SetEvent( event ); }
static void do_pool_repeat( void )
{
    LARGE_INTEGER first = { .QuadPart = -100 * 10000 };
    HANDLE done = CreateEventW( NULL, FALSE, FALSE, NULL );
    SetThreadpoolTimer( CreateThreadpoolTimer( pool_repeat, done, NULL ), (FILETIME *)&first, 100, 0 );
    WaitForSingleObject( done, INFINITE );
}

static struct { const char *name; void (*func)( void ); LONG ms; } ways[] =
{
    { "Sleep", do_sleep }, { "SleepEx, alertable", do_sleepex }, { "WaitForSingleObject", do_wait }, { "WaitForSingleObjectEx, alertable", do_alertable },
    { "MsgWaitForMultipleObjects", do_message }, { "SleepConditionVariableCS", do_cv }, { "SleepConditionVariableSRW", do_srw }, { "WaitOnAddress", do_address },
    { "waitable timer", do_timer }, { "SetTimer", do_window_timer }, { "WaitNamedPipe", do_pipe }, { "SetThreadpoolTimer", do_pool_timer }, { "SetThreadpoolWait", do_pool_wait },
    { "RegisterWaitForSingleObject", do_registered }, { "CreateTimerQueueTimer", do_timer_queue }, { "timeSetEvent, 30 times", do_mm_timer }, { "SetThreadpoolTimer, 30 times", do_pool_repeat },
};

static double now( void ) { LARGE_INTEGER t, f; QueryPerformanceCounter( &t ); QueryPerformanceFrequency( &f ); return t.QuadPart * 1e3 / f.QuadPart; }

static DWORD WINAPI waiter( void *arg )
{
    double start = now();
    ways[(INT_PTR)arg].func();
    InterlockedExchange( &ways[(INT_PTR)arg].ms, now() - start );
    return 0;
}

int main( int argc, char **argv )
{
    SYSTEMTIME before, after;
    int bad = 0;

    never = CreateEventW( NULL, TRUE, FALSE, NULL );
    InitializeCriticalSection( &cs );
    GetSystemTime( &before );
    for (INT_PTR i = 0; i < ARRAYSIZE(ways); i++) CloseHandle( CreateThread( NULL, 0, waiter, (void *)i, 0, NULL ) );
    Sleep( 1000 );
    if (argc > 1) CloseHandle( CreateFileA( argv[1], GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL ) );
    Sleep( 1000 );
    GetSystemTime( &after );
    for (int i = 0; i < 100; i++)  /* ten seconds, none of these may end */
    {
        int left = 0;
        for (int j = 0; j < ARRAYSIZE(ways); j++) left += !ways[j].ms;
        if (!left) break;
        Sleep( 100 );
    }
    printf( "clock %02d:%02d -> %02d:%02d\n", before.wHour, before.wMinute, after.wHour, after.wMinute );
    for (int i = 0; i < ARRAYSIZE(ways); i++)
    {
        LONG ms = ways[i].ms, ok = ms > LENGTH - 100 && ms < LENGTH + 1000;
        if (!ok) bad++;
        if (!ms) printf( "BAD   %s: still waiting\n", ways[i].name );
        else printf( "%s %s: %ld ms\n", ok ? "ok   " : "BAD  ", ways[i].name, ms );
    }
    fflush( stdout );
    TerminateProcess( GetCurrentProcess(), bad != 0 );
}
