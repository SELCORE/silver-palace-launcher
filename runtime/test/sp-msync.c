/* sp-msync: the corner cases of waiting that Wine's msync (the shared memory waits on macOS) got wrong.
 *
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-msync.exe sp-msync.c
 *   wine sp-msync.exe [seconds [mode]]
 *
 *   waitall  a wait for all of many objects that comes too late for one of them puts the others back. Another
 *            thread that waits for one of those has to notice: an event must not stay set with a waiter on it.
 *            Also done with a mutex and a semaphore.
 *   owner    the same with a mutex that the waiting thread already owns: it has to keep it.
 *   any      many waits for one of two objects, the second is never signalled. Nothing to check in here: the
 *            wineserver must not grow (ci-msync.sh looks at that).
 *   create   making an event must not get slower with the number of objects there are.
 *
 * Exit code: 0 fine, 1 something was wrong.
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>

#define MANY 60
static double seconds = 10;
static volatile LONG stop;
static HANDLE obj[MANY + 2];     /* obj[0] = the one with a waiter, then many semaphores, last = the stolen one */
static int failed;

static double now( void )
{
    LARGE_INTEGER t, f;
    QueryPerformanceCounter( &t );
    QueryPerformanceFrequency( &f );
    return (double)t.QuadPart / f.QuadPart;
}

static HANDLE run( LPTHREAD_START_ROUTINE proc, void *arg )
{
    HANDLE thread = CreateThread( NULL, 0, proc, arg, 0, NULL );
    if (!thread) printf( "no thread: %lu\n", GetLastError() ), exit( 1 );
    return thread;
}

static DWORD WINAPI steal( void *arg )   /* takes the last object away at any moment */
{
    while (!stop) WaitForSingleObject( arg, 0 );
    return 0;
}

static volatile LONG all_got;
static DWORD WINAPI wait_all( void *kind )
{
    while (!stop)
        if (WaitForMultipleObjects( MANY + 2, obj, TRUE, 100 ) == WAIT_OBJECT_0)
        {
            InterlockedIncrement( &all_got );
            if (kind) ReleaseMutex( obj[0] );
            for (int i = 1; i <= MANY; i++) ReleaseSemaphore( obj[i], 1, NULL );
        }
    return 0;
}

static volatile LONG single_got;
static DWORD WINAPI wait_first( void *arg )
{
    while (!stop) if (WaitForSingleObject( obj[0], INFINITE ) == WAIT_OBJECT_0) InterlockedIncrement( &single_got );
    return 0;
}

static void make_objects( HANDLE first )
{
    obj[0] = first;
    for (int i = 1; i <= MANY; i++) obj[i] = CreateSemaphoreW( NULL, 1000000, 1000000, NULL );
    obj[MANY + 1] = CreateEventW( NULL, FALSE, FALSE, NULL );
}

static void close_objects(void)
{
    for (int i = 0; i < MANY + 2; i++) CloseHandle( obj[i] );
}

/* first = an auto-reset event or a semaphore: each time it is signalled, the thread that waits for it alone
 * or the one that waits for all must take it soon */
static void test_waitall( const char *name, BOOL semaphore )
{
    HANDLE threads[4];
    double start = now(), end = start + seconds, longest = 0;
    LONG rounds = 0, lost = 0;

    stop = all_got = single_got = 0;
    make_objects( semaphore ? CreateSemaphoreW( NULL, 0, 1000, NULL ) : CreateEventW( NULL, FALSE, FALSE, NULL ) );
    threads[0] = run( wait_all, NULL );
    threads[1] = run( wait_all, NULL );
    threads[2] = run( wait_first, NULL );
    threads[3] = run( steal, obj[MANY + 1] );
    while (now() < end && lost < 5)
    {
        LONG got = all_got + single_got;
        double t = now(), waited;

        rounds++;
        SetEvent( obj[MANY + 1] );
        if (semaphore) ReleaseSemaphore( obj[0], 1, NULL ); else SetEvent( obj[0] );
        while (all_got + single_got == got && now() - t < 2) if (now() - t > 0.001) Sleep( 1 );
        if ((waited = now() - t) > longest) longest = waited;
        if (waited < 2) continue;
        lost++;
        if (semaphore) ReleaseSemaphore( obj[0], 1, NULL ); else { ResetEvent( obj[0] ); SetEvent( obj[0] ); }  /* once more */
    }
    stop = 1;
    if (semaphore) ReleaseSemaphore( obj[0], 5, NULL ); else { ResetEvent( obj[0] ); SetEvent( obj[0] ); }
    WaitForSingleObject( threads[2], 2000 );
    WaitForMultipleObjects( 4, threads, TRUE, 5000 );
    for (int i = 0; i < 4; i++) CloseHandle( threads[i] );
    printf( "waitall %-9s %s: %ld rounds, taken by the wait for all %ld, by the single wait %ld; signalled with a sleeping waiter %ld, longest %.0f ms\n",
            name, lost ? "BAD" : "ok ", rounds, all_got, single_got, lost, longest * 1000 );
    if (lost) failed = 1;
    close_objects();
}

/* the first object is a mutex; everybody else who takes it gives it back at once */
static volatile LONG mutex_got, mutex_stuck;
static volatile double mutex_since;
static DWORD WINAPI wait_mutex( void *arg )
{
    while (!stop)
    {
        mutex_since = now();
        if (WaitForSingleObject( obj[0], 3000 ) == WAIT_OBJECT_0) { InterlockedIncrement( &mutex_got ); ReleaseMutex( obj[0] ); }
        else mutex_stuck++;
    }
    return 0;
}

static void test_waitall_mutex(void)
{
    HANDLE threads[4];
    double end = now() + seconds;

    stop = all_got = mutex_got = mutex_stuck = 0;
    make_objects( CreateMutexW( NULL, FALSE, NULL ) );
    threads[0] = run( wait_all, (void *)1 );
    threads[1] = run( wait_mutex, NULL );
    threads[2] = run( wait_mutex, NULL );
    threads[3] = run( steal, obj[MANY + 1] );
    while (now() < end && !mutex_stuck) for (int i = 0; i < 1000; i++) { SetEvent( obj[MANY + 1] ); YieldProcessor(); }
    stop = 1;
    WaitForMultipleObjects( 4, threads, TRUE, 10000 );
    for (int i = 0; i < 4; i++) CloseHandle( threads[i] );
    printf( "waitall mutex     %s: taken by the wait for all %ld, by single waits %ld; free but not given for 3 s %ld\n",
            mutex_stuck ? "BAD" : "ok ", all_got, mutex_got, mutex_stuck );
    if (mutex_stuck) failed = 1;
    close_objects();
}

static volatile LONG intruder;
static DWORD WINAPI take_mutex( void *arg )
{
    while (!stop) if (WaitForSingleObject( arg, 0 ) == WAIT_OBJECT_0) { InterlockedIncrement( &intruder ); ReleaseMutex( arg ); }
    return 0;
}

static void test_owner(void)
{
    HANDLE threads[3], mutex = CreateMutexW( NULL, TRUE, NULL );
    double end = now() + seconds;
    LONG rounds = 0, lost = 0, got = 0;

    stop = intruder = 0;
    make_objects( mutex );
    threads[0] = run( take_mutex, mutex );
    threads[1] = run( steal, obj[MANY + 1] );
    while (now() < end && !lost)
    {
        rounds++;
        SetEvent( obj[MANY + 1] );
        if (WaitForMultipleObjects( MANY + 2, obj, TRUE, 0 ) == WAIT_OBJECT_0)
        {
            got++;
            for (int i = 1; i <= MANY; i++) ReleaseSemaphore( obj[i], 1, NULL );
            if (!ReleaseMutex( mutex )) lost++;
        }
        if (!(rounds & 63))  /* still ours? */
        {
            if (!ReleaseMutex( mutex )) lost++;
            else if (WaitForSingleObject( mutex, 1000 )) lost++;
            if (!lost) intruder = 0;   /* it was free for a moment just now */
        }
        else if (intruder) lost++;
    }
    stop = 1;
    WaitForMultipleObjects( 2, threads, TRUE, 5000 );
    printf( "owner             %s: %ld waits, %ld got everything, the mutex was lost %ld times\n", lost ? "BAD" : "ok ", rounds, got, lost );
    if (lost) failed = 1;
    close_objects();
}

static HANDLE never, work;
static volatile LONG taken;
static DWORD WINAPI wait_any( void *arg )
{
    HANDLE both[2] = { work, never };
    while (!stop) if (WaitForMultipleObjects( 2, both, FALSE, 100 ) == WAIT_OBJECT_0) InterlockedIncrement( &taken );
    return 0;
}

static void test_any(void)
{
    HANDLE threads[4];
    double end = now() + seconds;
    LONG sent = 0;

    stop = taken = 0;
    work = CreateSemaphoreW( NULL, 0, 0x7fffffff, NULL );
    never = CreateEventW( NULL, TRUE, FALSE, NULL );
    for (int i = 0; i < 4; i++) threads[i] = run( wait_any, NULL );
    while (now() < end)
        for (int i = 0; i < 100; i++)
        {
            ReleaseSemaphore( work, 1, NULL );
            sent++;
            for (int j = rand() % 2000; j > 0; j--) YieldProcessor();
        }
    Sleep( 200 );
    stop = 1;
    WaitForMultipleObjects( 4, threads, TRUE, 5000 );
    printf( "any               %s: %ld signals, %ld taken\n", sent == taken ? "ok " : "BAD", sent, taken );
    if (sent != taken) failed = 1;
}

static HANDLE new_event(void)
{
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    if (!event) printf( "no event: %lu\n", GetLastError() ), exit( 1 );
    return event;
}

/* closes an old event and makes two new ones, over and over; the time for each of these three */
enum { ROUNDS = 1000 };
static double churn( HANDLE *old, HANDLE *made )
{
    double t = now();
    for (int i = 0; i < ROUNDS; i++) { CloseHandle( old[i] ); made[2 * i] = new_event(); made[2 * i + 1] = new_event(); }
    return (now() - t) * 1e6 / ROUNDS / 3;
}

static void test_create(void)
{
    static const int lives[] = { 0, 5000, 20000, 80000 };
    static HANDLE live[80000], old[ROUNDS], made[2 * ROUNDS];
    double us[ARRAYSIZE(lives)] = {0}, now;

    /* The best of three tours, a busy machine alone can double the time of one. The server looks for the next free place
     * one by one, which shows with 80000 others (on a mac 10 -> 90 us): only printed, no program has that many. */
    for (unsigned int tour = 0; tour < 3 * ARRAYSIZE(lives); tour++)
    {
        unsigned int n = tour % ARRAYSIZE(lives);

        for (int i = 0; i < ROUNDS; i++) old[i] = new_event();
        for (int i = 0; i < lives[n]; i++) live[i] = new_event();
        now = churn( old, made );
        if (!us[n] || now < us[n]) us[n] = now;
        for (int i = 0; i < 2 * ROUNDS; i++) CloseHandle( made[i] );
        for (int i = 0; i < lives[n]; i++) CloseHandle( live[i] );
    }
    printf( "create            %s: us to make or close an event", us[2] > us[0] * 4 + 5 ? "BAD" : "ok " );
    for (unsigned int n = 0; n < ARRAYSIZE(lives); n++) printf( "%s %.1f with %d others", n ? "," : "", us[n], lives[n] );
    printf( "\n" );
    if (us[2] > us[0] * 4 + 5) failed = 1;
}

int main( int argc, char **argv )
{
    const char *mode = argc > 2 ? argv[2] : "";

    if (argc > 1) seconds = atof( argv[1] );
    setvbuf( stdout, NULL, _IONBF, 0 );
#define MODE(m) if (!*mode || !strcmp( mode, m ))
    MODE( "waitall" ) { test_waitall( "event", FALSE ); test_waitall( "semaphore", TRUE ); test_waitall_mutex(); }
    MODE( "owner" ) test_owner();
    MODE( "any" ) test_any();
    MODE( "create" ) test_create();
    return failed;
}
