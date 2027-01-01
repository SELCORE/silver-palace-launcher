/* does memory get slower the more blocks a program has? time per call with 1000 to N blocks of 64 KB alive.
 *
 * sp-manyblocks.exe [blocks]
 *
 * x86_64-w64-mingw32-gcc -O2 -static -o sp-manyblocks.exe sp-manyblocks.c */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>

#define BLOCK 0x10000
static LARGE_INTEGER freq;
static double now( void ) { LARGE_INTEGER t; QueryPerformanceCounter( &t ); return t.QuadPart * 1e6 / freq.QuadPart; }

int main( int argc, char **argv )
{
    int max = argc > 1 ? atoi( argv[1] ) : 64000, have = 0, probes = 1000;
    char **blocks = malloc( (max + probes) * sizeof(*blocks) );
    unsigned int seed = 1;

    QueryPerformanceFrequency( &freq );
    {   /* without the timer in every turn: what a call costs before it does anything */
        LONG (WINAPI *nothing)( void ) = (void *)GetProcAddress( GetModuleHandleA( "ntdll.dll" ), "NtGetCurrentProcessorNumber" );
        MEMORY_BASIC_INFORMATION info;
        double x = now(), y;
        for (int i = 0; i < 20000; i++) now();
        y = now(); printf( "timer %.2f us", (y - x) / 20000 ); x = now();
        for (int i = 0; i < 20000; i++) nothing();
        y = now(); printf( ", NtGetCurrentProcessorNumber %.2f", (y - x) / 20000 ); x = now();
        for (int i = 0; i < 20000; i++) VirtualQuery( &info, &info, sizeof(info) );
        y = now(); printf( ", VirtualQuery %.2f", (y - x) / 20000 ); x = now();
        for (int i = 0; i < 20000; i++) SetEvent( (HANDLE)(ULONG_PTR)0xdead0 );
        y = now(); printf( ", SetEvent on nothing %.2f us\n", (y - x) / 20000 );
    }
    printf( "blocks   alloc  worst | touch | query | protect | decommit | free   worst  (us a call)\n" );
    for (int want = 1000; want <= max; want *= 4)
    {
        double a = 0, aw = 0, t = 0, q = 0, p = 0, d = 0, f = 0, fw = 0, x, y;
        DWORD old;

        for (; have < want; have++) if (!(blocks[have] = VirtualAlloc( NULL, BLOCK, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE ))) return 1;
        /* free some in the middle and get them again, as a game that has run for a while does */
        for (int i = 0; i < probes; i++)
        {
            MEMORY_BASIC_INFORMATION info;
            int n = (seed = seed * 1103515245 + 12345) / 65536 % have;

            x = now(); VirtualQuery( blocks[n], &info, sizeof(info) ); q += now() - x;
            x = now(); VirtualProtect( blocks[n], BLOCK, PAGE_READONLY, &old ); VirtualProtect( blocks[n], BLOCK, PAGE_READWRITE, &old ); p += (now() - x) / 2;
            x = now(); VirtualFree( blocks[n], BLOCK, MEM_DECOMMIT ); d += now() - x;
            x = now(); VirtualFree( blocks[n], 0, MEM_RELEASE ); y = now() - x; f += y; if (y > fw) fw = y;
            x = now(); blocks[n] = VirtualAlloc( NULL, BLOCK, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE ); y = now() - x; a += y; if (y > aw) aw = y;
            x = now(); for (int o = 0; o < BLOCK; o += 4096) blocks[n][o] = 1; t += now() - x;
        }
        printf( "%6d  %6.1f %6.0f | %5.1f | %5.2f | %7.1f | %8.1f | %5.1f %6.0f\n", have, a / probes, aw, t / probes, q / probes, p / probes, d / probes, f / probes, fw );
        fflush( stdout );
    }
    { double x = now(); for (int i = 0; i < have; i++) VirtualFree( blocks[i], 0, MEM_RELEASE ); printf( "all %d given back: %.1f ms\n", have, (now() - x) / 1000 ); }
    return 0;
}
