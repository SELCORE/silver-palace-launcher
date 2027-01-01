/* How long do the other threads of a program stand still while one thread gives a big piece of memory back?
 * usage: sp-bigfree.exe [MB] [rounds]
 * One thread fills MB megabytes and then releases or decommits them. Meanwhile three others do what a game does all
 * the time: small VirtualAlloc + VirtualFree, VirtualQuery, and the first write to fresh pages. Prints the time of the
 * big call and the longest single small call that overlapped it, in ms. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>

static LARGE_INTEGER freq;
static volatile LONG stop, watching;
static volatile LONG64 worst[3];

static LONG64 now( void ) { LARGE_INTEGER t; QueryPerformanceCounter( &t ); return t.QuadPart; }
static double ms( LONG64 t ) { return t * 1000.0 / freq.QuadPart; }

static DWORD WINAPI small_calls( void *arg )
{
    int kind = (int)(INT_PTR)arg;
    char *fresh = NULL;
    SIZE_T used = 0;

    while (!stop)
    {
        MEMORY_BASIC_INFORMATION mbi;
        void *p;
        LONG64 start, took;

        if (kind == 2 && !(used % 0x400000))
        {
            if (fresh) VirtualFree( fresh, 0, MEM_RELEASE );
            if (!(fresh = VirtualAlloc( NULL, 0x400000, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE ))) return 1;
            used = 0;
        }
        start = now();
        if (kind == 0)
        {
            if (!(p = VirtualAlloc( NULL, 0x10000, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE ))) return 1;
            VirtualFree( p, 0, MEM_RELEASE );
        }
        else if (kind == 1) VirtualQuery( &freq, &mbi, sizeof(mbi) );
        else { fresh[used] = 1; used += 0x4000; }
        took = now() - start;
        if (watching && took > worst[kind]) worst[kind] = took;
    }
    return 0;
}

int main( int argc, char **argv )
{
    SIZE_T size = (SIZE_T)(argc > 1 ? atoi( argv[1] ) : 1024) << 20;
    int rounds = argc > 2 ? atoi( argv[2] ) : 3;
    static const char *names[] = { "release ", "decommit", "nothing " };
    HANDLE threads[3];

    QueryPerformanceFrequency( &freq );
    for (int i = 0; i < 3; i++) threads[i] = CreateThread( NULL, 0, small_calls, (void *)(INT_PTR)i, 0, NULL );
    for (int round = 0; round < rounds; round++) for (int how = 0; how < 3; how++)
    {
        char *big = VirtualAlloc( NULL, size, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE );
        LONG64 start, took;
        BOOL ok = TRUE;

        if (!big) { printf( "no memory\n" ); return 1; }
        for (SIZE_T i = 0; i < size; i += 0x1000) *(SIZE_T *)(big + i) = i * 2654435761u + 1;
        for (int i = 0; i < 3; i++) worst[i] = 0;
        Sleep( 50 );
        for (int i = 0; i < 3; i++) worst[i] = 0;
        watching = 1;
        start = now();
        if (how == 0) ok = VirtualFree( big, 0, MEM_RELEASE );
        else if (how == 1) ok = VirtualFree( big, size, MEM_DECOMMIT );
        else Sleep( 100 );
        took = now() - start;
        Sleep( 2 );
        watching = 0;
        if (how) VirtualFree( big, 0, MEM_RELEASE );
        if (!ok) { printf( "WRONG: free failed, error %lu\n", GetLastError() ); return 1; }
        printf( "%s %u MB: %7.2f ms, longest wait of others: alloc %7.2f  query %7.2f  first write %7.2f\n", names[how],
                (unsigned)(size >> 20), ms( took ), ms( worst[0] ), ms( worst[1] ), ms( worst[2] ) );
        fflush( stdout );
    }
    stop = 1;
    WaitForMultipleObjects( 3, threads, TRUE, 5000 );
    return 0;
}
