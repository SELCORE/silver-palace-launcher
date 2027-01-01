/* sp-memnumbers: what a program reads about its memory has to follow what it does. Games look at these numbers to decide when
 * to clean up. Takes 512 MB, writes to it, gives it back.
 *
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-memnumbers.exe sp-memnumbers.c
 */
#define PSAPI_VERSION 2
#include <windows.h>
#include <psapi.h>
#include <stdio.h>

#define MB(x) ((unsigned long long)(x) >> 20)
static int wrong;
#define CHECK( ok, ... ) do { if (!(ok)) { wrong++; printf( "WRONG " __VA_ARGS__ ); } } while (0)

static PROCESS_MEMORY_COUNTERS_EX used( void )
{
    PROCESS_MEMORY_COUNTERS_EX m;

    memset( &m, 0x55, sizeof(m) );
    CHECK( GetProcessMemoryInfo( GetCurrentProcess(), (void *)&m, sizeof(m) ), "GetProcessMemoryInfo, error %lu\n", GetLastError() );
    CHECK( m.PrivateUsage == m.PagefileUsage, "PrivateUsage is %llu MB, PagefileUsage %llu\n", MB( m.PrivateUsage ), MB( m.PagefileUsage ) );
    return m;
}

int main( void )
{
    const SIZE_T size = 512 << 20;
    PROCESS_MEMORY_COUNTERS_EX before = used(), full, after;
    MEMORYSTATUSEX all = { sizeof(all) };
    char *p;

    /* a program that knows only the old, shorter answer gets no more than that, and one that asks for less gets nothing */
    memset( &full, 0x55, sizeof(full) );
    CHECK( GetProcessMemoryInfo( GetCurrentProcess(), (void *)&full, sizeof(PROCESS_MEMORY_COUNTERS) ), "short answer, error %lu\n", GetLastError() );
    CHECK( full.PrivateUsage == (SIZE_T)0x5555555555555555ull, "the short answer writes past its end\n" );
    CHECK( !GetProcessMemoryInfo( GetCurrentProcess(), (void *)&full, sizeof(PROCESS_MEMORY_COUNTERS) - 1 ) &&
           GetLastError() == ERROR_INSUFFICIENT_BUFFER, "too small a buffer, error %lu\n", GetLastError() );

    CHECK( GlobalMemoryStatusEx( &all ), "GlobalMemoryStatusEx, error %lu\n", GetLastError() );
    printf( "Mac or PC: %llu MB, %llu free, page file with it %llu MB, %llu free\n", MB( all.ullTotalPhys ), MB( all.ullAvailPhys ),
            MB( all.ullTotalPageFile ), MB( all.ullAvailPageFile ) );
    CHECK( all.ullAvailPhys && all.ullAvailPhys <= all.ullTotalPhys, "free memory\n" );
    CHECK( all.ullTotalPageFile >= all.ullTotalPhys && all.ullAvailPageFile <= all.ullTotalPageFile, "page file\n" );
    CHECK( all.ullAvailPageFile >= all.ullAvailPhys, "less room with the page file than without\n" );

    p = VirtualAlloc( NULL, size, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    CHECK( p != NULL, "VirtualAlloc, error %lu\n", GetLastError() );
    if (!p) return 1;
    for (SIZE_T i = 0; i < size; i += 4096) *(SIZE_T *)(p + i) = i * 2654435761u + 1;
    full = used();
    VirtualFree( p, 0, MEM_RELEASE );
    after = used();
    printf( "this program, private MB: %llu, with 512 more %llu, after %llu, most %llu\n", MB( before.PagefileUsage ),
            MB( full.PagefileUsage ), MB( after.PagefileUsage ), MB( after.PeakPagefileUsage ) );
    CHECK( before.PagefileUsage && before.PagefileUsage < size, "a program that has nothing uses %llu MB\n", MB( before.PagefileUsage ) );
    CHECK( full.PagefileUsage >= before.PagefileUsage + size - (8 << 20) && full.PagefileUsage <= before.PagefileUsage + size + (64 << 20),
           "512 MB more, but %llu -> %llu MB\n", MB( before.PagefileUsage ), MB( full.PagefileUsage ) );
    CHECK( after.PagefileUsage < before.PagefileUsage + (64 << 20), "given back, but still %llu MB\n", MB( after.PagefileUsage ) );
    CHECK( full.PeakPagefileUsage >= full.PagefileUsage, "the most is less than now\n" );
    printf( wrong ? "BAD, %d wrong\n" : "ok\n", wrong );
    return !!wrong;
}
