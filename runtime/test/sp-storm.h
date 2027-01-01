/* The part that the storm tests share (sp-kernstorm, sp-appstorm): a few threads pick random actions until the
 * time is up. Each action checks its own results with CHECK( condition, value, value ). When a thread makes no
 * progress for 30 s, storm() prints what each of them is stuck in and the last CHECK it got past.
 * storm() ends the program: 0 = fine, 1 = hung, 2 = no such action, 3 = wrong results (listed). */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#undef min   /* the macro asks rnd() twice in min( size, rnd( n ) ) */
static inline unsigned int min( unsigned int a, unsigned int b ) { return a < b ? a : b; }

#define MAX_THREADS 32
#define LIMIT_MS 30000

struct storm_op { const char *name; void (*func)( void ); };
struct state
{
    unsigned int rnd;
    int id, op, line;       /* line: the last CHECK that it came to */
    LONG count, seq;
    char dir[MAX_PATH];    /* the thread's own folder for temporary files */
};
static struct state states[MAX_THREADS];
static __thread struct state *self;
static const struct storm_op *storm_ops;
static volatile LONG stop;
static int used_ops[64], used_count;
static LONG op_count[64], problems;
static LONG64 op_time[64], op_max[64];
static CRITICAL_SECTION print_cs;

static const char *op_name( int op ) { return op >= 0 ? storm_ops[op].name : "done"; }

static void bad( const char *what, unsigned long a, unsigned long b )
{
    DWORD error = GetLastError();

    if (InterlockedIncrement( &problems ) > 40) return;
    EnterCriticalSection( &print_cs );
    printf( "WRONG in %s: %s (%lu, %lu), error %lu\n", op_name( self ? self->op : -1 ), what, a, b, error );
    LeaveCriticalSection( &print_cs );
}
static void passed( int line )
{
    DWORD error = GetLastError();  /* the next check may be about it */

    if (self) self->line = line;
    SetLastError( error );
}
#define CHECK( cond, a, b ) do { if (cond) passed( __LINE__ ); else bad( #cond, (unsigned long)(ULONG_PTR)(a), (unsigned long)(ULONG_PTR)(b) ); } while (0)

static unsigned int rnd( unsigned int max )
{
    self->rnd = self->rnd * 1103515245 + 12345;
    return (self->rnd >> 12) % max;
}

static DWORD WINAPI worker( void *arg )
{
    self = arg;
    while (!stop)
    {
        LARGE_INTEGER begin, end;

        self->line = 0;
        self->op = used_ops[rnd( used_count )];
        QueryPerformanceCounter( &begin );
        storm_ops[self->op].func();
        QueryPerformanceCounter( &end );
        InterlockedIncrement( &op_count[self->op] );
        InterlockedExchangeAdd64( &op_time[self->op], end.QuadPart - begin.QuadPart );
        if (end.QuadPart - begin.QuadPart > op_max[self->op]) op_max[self->op] = end.QuadPart - begin.QuadPart;
        self->count++;
    }
    RemoveDirectoryA( self->dir );
    self->op = -1;
    return 0;
}

/* program [seconds [threads [seed [op,op,...]]]], or -op,op,... for all but those */
static void storm( int argc, char **argv, const struct storm_op *ops, int count )
{
    int seconds = argc > 1 ? atoi( argv[1] ) : 30, threads = argc > 2 ? atoi( argv[2] ) : 8;
    unsigned int seed = argc > 3 ? atoi( argv[3] ) : GetTickCount();
    LONG last[MAX_THREADS] = {0}, total = 0;
    DWORD start = GetTickCount(), since[MAX_THREADS];
    HANDLE handles[MAX_THREADS];
    char temp[MAX_PATH - 40];
    LARGE_INTEGER freq;

    setvbuf( stdout, NULL, _IONBF, 0 );
    const char *names = argc > 4 ? argv[4] : "-";
    int but = *names == '-';

    storm_ops = ops;
    names += but;
    for (int i = 0; i < count; i++)
    {
        const char *pos = strstr( names, ops[i].name );

        while (pos && ((pos != names && pos[-1] != ',') || !strchr( ",", pos[strlen( ops[i].name )] ))) pos = strstr( pos + 1, ops[i].name );
        if (but ? !pos : pos != NULL) used_ops[used_count++] = i;
    }
    if (!used_count) TerminateProcess( GetCurrentProcess(), 2 );
    if (threads > MAX_THREADS) threads = MAX_THREADS;
    InitializeCriticalSection( &print_cs );
    GetTempPathA( sizeof(temp), temp );
    for (int i = 0; i < threads; i++)
    {
        states[i].id = i;
        states[i].rnd = seed * 7919 + i * 104729;
        sprintf( states[i].dir, "%sstorm-%lu-%d", temp, GetCurrentProcessId(), i );
        CreateDirectoryA( states[i].dir, NULL );
        since[i] = GetTickCount();
        handles[i] = CreateThread( NULL, 0, worker, &states[i], 0, NULL );
    }
    for (;;)
    {
        int running = 0;

        Sleep( 200 );
        if (GetTickCount() - start > seconds * 1000) stop = 1;
        for (int i = 0; i < threads; i++)
        {
            if (!WaitForSingleObject( handles[i], 0 )) continue;
            running++;
            if (states[i].count != last[i])
            {
                last[i] = states[i].count;
                since[i] = GetTickCount();
            }
            else if (GetTickCount() - since[i] > LIMIT_MS)
            {
                printf( "HUNG after %lu ms, seed %u:\n", GetTickCount() - start, seed );
                for (int j = 0; j < threads; j++)
                    printf( "  thread %d: %s, last check in line %d, %lu ms\n", j, op_name( states[j].op ), states[j].line, GetTickCount() - since[j] );
                TerminateProcess( GetCurrentProcess(), 1 );
            }
        }
        if (!running) break;
    }
    for (int i = 0; i < count; i++) total += op_count[i];
    printf( "%s, %ld calls, %ld wrong, seed %u; count, average us, longest ms:\n", problems ? "BAD" : "ok", total, problems, seed );
    QueryPerformanceFrequency( &freq );
    for (int i = 0; i < count; i++)
        if (op_count[i]) printf( "  %-14s %6ld %8.0f %8.1f\n", ops[i].name, op_count[i], op_time[i] * 1e6 / freq.QuadPart / op_count[i],
                                 op_max[i] * 1e3 / freq.QuadPart );
    TerminateProcess( GetCurrentProcess(), problems ? 3 : 0 );
}
