/* How late do timed waits end? Every way a game waits for a moment, some hundred times each: the median, the 99th percentile and the
 * worst, in microseconds after the asked moment. A frame at 120 fps is 8333 us long. Early ones (more than 20 us) are counted: never on Windows.
 *
 * sp-late [rounds [name]]: exit code 0, or 1 if a wait ended early.
 * Build: x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-late.exe sp-late.c -lwinmm -lsynchronization
 */
#define _WIN32_WINNT 0x0a00
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static LARGE_INTEGER freq;
static HANDLE never, timer, exact;
static CRITICAL_SECTION cs;
static CONDITION_VARIABLE cv;
static SRWLOCK srw;

static double now( void ) { LARGE_INTEGER t; QueryPerformanceCounter( &t ); return t.QuadPart * 1e6 / freq.QuadPart; }

static void set_and_wait( HANDLE t, int us ) { LARGE_INTEGER due = { .QuadPart = -us * 10ll }; SetWaitableTimer( t, &due, 0, NULL, NULL, FALSE ); WaitForSingleObject( t, INFINITE ); }

static void do_sleep( int us )     { Sleep( us / 1000 ); }
static void do_sleepex( int us )   { SleepEx( us / 1000, TRUE ); }
static void do_wait( int us )      { WaitForSingleObject( never, us / 1000 ); }
static void do_waits( int us )     { HANDLE h[2] = { never, timer }; WaitForMultipleObjects( 2, h, TRUE, us / 1000 ); }
static void do_timer( int us )     { set_and_wait( timer, us ); }
static void do_exact( int us )     { set_and_wait( exact, us ); }
static void do_cv( int us )        { EnterCriticalSection( &cs ); SleepConditionVariableCS( &cv, &cs, us / 1000 ); LeaveCriticalSection( &cs ); }
static void do_srw( int us )       { AcquireSRWLockExclusive( &srw ); SleepConditionVariableSRW( &cv, &srw, us / 1000, 0 ); ReleaseSRWLockExclusive( &srw ); }
static void do_address( int us )   { static LONG value; LONG same = 0; WaitOnAddress( &value, &same, sizeof(value), us / 1000 ); }

static int by_value( const void *a, const void *b ) { double d = *(const double *)a - *(const double *)b; return (d > 0) - (d < 0); }

static int measure( const char *name, void (*func)( int ), int us, int rounds )
{
    double *late = malloc( rounds * sizeof(*late) );
    int early = 0;

    for (int i = 0; i < rounds; i++)
    {
        double start = now();
        func( us );
        late[i] = now() - start - us;
        if (late[i] < -20) early++;
    }
    qsort( late, rounds, sizeof(*late), by_value );
    printf( "%-28s %5.1f ms: median %6.0f, 99%% %6.0f, worst %6.0f us late%s", name, us / 1e3, late[rounds / 2], late[rounds * 99 / 100], late[rounds - 1], early ? "" : "\n" );
    if (early) printf( ", %d EARLY by up to %.0f us\n", early, -late[0] );
    free( late );
    return early;
}

/* timers that call back again and again: the distance between two calls */
static double calls[1000];
static volatile LONG called;
static void called_back( void ) { LONG n = InterlockedIncrement( &called ); if (n <= ARRAYSIZE(calls)) calls[n - 1] = now(); }
static void CALLBACK mm_proc( UINT id, UINT msg, DWORD_PTR user, DWORD_PTR a, DWORD_PTR b ) { called_back(); }
static void CALLBACK pool_proc( PTP_CALLBACK_INSTANCE instance, void *arg, PTP_TIMER t ) { called_back(); }

static void distances( const char *name, int ms )
{
    double gap[1000];
    int n = min( called, (LONG)ARRAYSIZE(calls) ) - 1;

    if (n < 2) { printf( "%-28s %5d ms: %ld calls only\n", name, ms, called ); return; }
    for (int i = 0; i < n; i++) gap[i] = calls[i + 1] - calls[i];
    qsort( gap, n, sizeof(*gap), by_value );
    printf( "%-28s %5d ms: %ld calls, every %.0f us, shortest %.0f, 99%% %.0f, longest %.0f\n", name, ms, called, (calls[n] - calls[0]) / n, gap[0], gap[n * 99 / 100], gap[n - 1] );
}

int main( int argc, char **argv )
{
    static const struct { const char *name; void (*func)( int ); } ways[] =
    {
        { "Sleep", do_sleep }, { "SleepEx, alertable", do_sleepex }, { "WaitForSingleObject", do_wait }, { "WaitForMultipleObjects, all", do_waits },
        { "waitable timer", do_timer }, { "waitable timer, high res", do_exact }, { "SleepConditionVariableCS", do_cv },
        { "SleepConditionVariableSRW", do_srw }, { "WaitOnAddress", do_address },
    };
    static const int times[] = { 1000, 4000, 8000 };
    int rounds = argc > 1 ? atoi( argv[1] ) : 200, early = 0;
    const char *only = argc > 2 ? argv[2] : "";
    LARGE_INTEGER due = { .QuadPart = -50000 };
    TP_TIMER *pool;
    UINT id;

    setvbuf( stdout, NULL, _IONBF, 0 );
    QueryPerformanceFrequency( &freq );
    timeBeginPeriod( 1 );
    never = CreateEventW( NULL, TRUE, FALSE, NULL );
    timer = CreateWaitableTimerW( NULL, FALSE, NULL );
    exact = CreateWaitableTimerExW( NULL, NULL, 2 /* CREATE_WAITABLE_TIMER_HIGH_RESOLUTION */, TIMER_ALL_ACCESS );
    InitializeCriticalSection( &cs );
    for (int i = 0; i < ARRAYSIZE(ways); i++)
        for (int j = 0; j < ARRAYSIZE(times); j++)
            if (strstr( ways[i].name, only )) early += measure( ways[i].name, ways[i].func, times[j], rounds );
    if (*only) return early != 0;
    id = timeSetEvent( 5, 0, mm_proc, 0, TIME_PERIODIC );
    Sleep( rounds * 5 );
    timeKillEvent( id );
    distances( "timeSetEvent", 5 );
    called = 0;
    pool = CreateThreadpoolTimer( pool_proc, NULL, NULL );
    SetThreadpoolTimer( pool, (FILETIME *)&due, 5, 0 );
    Sleep( rounds * 5 );
    SetThreadpoolTimer( pool, NULL, 0, 0 );
    WaitForThreadpoolTimerCallbacks( pool, TRUE );
    distances( "thread pool timer", 5 );
    return early != 0;
}
