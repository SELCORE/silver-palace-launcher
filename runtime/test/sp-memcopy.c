/* ntdll's own memcpy, memmove, memcmp and RtlCompareMemory: are they right, and how fast?
 * Every size up to 200 with every alignment and overlap, random big ones, and buffers that end or begin right at a page
 * that can't be read. Prints wrong answers and the speed next to the C runtime's. "quick" leaves the speed out.
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-memcopy.exe sp-memcopy.c
 */
#include <windows.h>
#include <stdio.h>
#include <string.h>

typedef void *(__cdecl *copy_t)( void *, const void *, size_t );
typedef int (__cdecl *compare_t)( const void *, const void *, size_t );
static SIZE_T (WINAPI *same)( const void *, const void *, SIZE_T );
static unsigned int seed = 1;
static int bad;

static unsigned int rnd( unsigned int max ) { seed = seed * 1103515245 + 12345; return (seed >> 8) % max; }
static void slow_move( volatile unsigned char *d, const volatile unsigned char *s, size_t n )
{
    if (d < s) for (size_t i = 0; i < n; i++) d[i] = s[i];
    else while (n--) d[n] = s[n];
}
static int sign( int i ) { return (i > 0) - (i < 0); }

#define ROOM 0x3000
static unsigned char *room( void )   /* ROOM bytes between two pages that can't be touched */
{
    unsigned char *p = VirtualAlloc( NULL, ROOM + 0x2000, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    DWORD old;
    VirtualProtect( p, 0x1000, PAGE_NOACCESS, &old );
    VirtualProtect( p + 0x1000 + ROOM, 0x1000, PAGE_NOACCESS, &old );
    return p + 0x1000;
}

static unsigned char *work, *other, expect[ROOM];

static void copy_once( copy_t copy, const char *name, size_t to, size_t from, size_t n )
{
    for (int i = 0; i < ROOM; i++) expect[i] = work[i] = rnd( 256 );
    slow_move( expect + to, expect + from, n );
    if (copy( work + to, work + from, n ) != work + to || memcmp( work, expect, ROOM ))
        if (bad++ < 20) printf( "WRONG: %s to %u from %u, %u bytes\n", name, (unsigned)to, (unsigned)from, (unsigned)n );
}

static void compare_once( compare_t compare, size_t one, size_t two, size_t n )
{
    size_t at = rnd( n + 1 );
    int want;

    for (size_t i = 0; i < n; i++) work[one + i] = other[two + i] = rnd( 256 );
    if (at < n) other[two + at] += 1 + rnd( 255 );
    want = at < n ? sign( work[one + at] - other[two + at] ) : 0;
    if (at < n) for (size_t i = at + 1; i < n && rnd( 2 ); i++) other[two + i] = rnd( 256 );
    if (sign( compare( work + one, other + two, n )) != want || same( work + one, other + two, n ) != at)
        if (bad++ < 20) printf( "WRONG: compare at %u and %u, %u bytes, differ at %u\n", (unsigned)one, (unsigned)two, (unsigned)n, (unsigned)at );
}

static double now( void ) { LARGE_INTEGER t, f; QueryPerformanceCounter( &t ); QueryPerformanceFrequency( &f ); return t.QuadPart / (double)f.QuadPart; }

static void speed( const char *name, HMODULE mod )
{
    static const unsigned int sizes[] = { 1, 16, 64, 300, 4096, 65536, 1 << 20, 32 << 20 };
    copy_t copy = (copy_t)(void *)GetProcAddress( mod, "memcpy" );
    compare_t compare = (compare_t)(void *)GetProcAddress( mod, "memcmp" );
    static char *from, *to;

    if (!from)
    {
        from = VirtualAlloc( NULL, 33 << 20, MEM_COMMIT, PAGE_READWRITE );
        to = VirtualAlloc( NULL, 33 << 20, MEM_COMMIT, PAGE_READWRITE );
        memset( from, 1, 33 << 20 );
        memset( to, 1, 33 << 20 );
    }
    for (int what = 0; what < 2; what++)
    {
        printf( "%-9s %s GB/s:", name, what ? "memcmp" : "memcpy" );
        for (int i = 0; i < ARRAYSIZE(sizes); i++)
        {
            double start = now(), done = 0, took;
            do for (int n = sizes[i] > 100000 ? 1 : 500; n; n--, done += sizes[i])
                if (what) compare( to, from, sizes[i] );
                else copy( to, from + 1, sizes[i] );
            while ((took = now() - start) < 0.03);
            memset( to, 1, sizes[i] );
            printf( "  %u: %.1f", sizes[i], done / took / 1e9 );
        }
        printf( "\n" );
    }
}

int main( int argc, char **argv )
{
    HMODULE ntdll = GetModuleHandleA( "ntdll" );
    copy_t copy[2] = { (copy_t)(void *)GetProcAddress( ntdll, "memcpy" ), (copy_t)(void *)GetProcAddress( ntdll, "memmove" ) };
    compare_t compare = (compare_t)(void *)GetProcAddress( ntdll, "memcmp" );
    static const char *names[2] = { "memcpy", "memmove" };
    unsigned int count = 0;

    same = (void *)GetProcAddress( ntdll, "RtlCompareMemory" );
    work = room();
    other = room();
    for (int i = 0; i < 2; i++)
    {
        for (size_t n = 0; n <= 200; n++) for (int far_ = 0; far_ < 24; far_++, count++)
        {
            size_t to = rnd( 64 ), from = far_ < 16 ? to + rnd( 40 ) : 1000 + rnd( 64 );
            if (far_ & 1) { size_t t = to; to = from; from = t; }
            copy_once( copy[i], names[i], to, from, n );
        }
        for (int j = 0; j < 4000; j++, count++)
        {
            size_t n = rnd( rnd( 2 ) ? ROOM : 400 ), to = rnd( ROOM - n + 1 ), from = rnd( ROOM - n + 1 );
            if (!rnd( 4 )) to = 0;
            if (!rnd( 4 )) from = ROOM - n;
            if (!rnd( 4 )) to = ROOM - n;
            if (!rnd( 4 )) from = 0;
            copy_once( copy[i], names[i], to, from, n );
        }
    }
    for (int j = 0; j < 60000; j++, count++)
    {
        size_t n = rnd( rnd( 8 ) ? 100 : ROOM ), one = rnd( 2 ) ? ROOM - n : rnd( ROOM - n + 1 ), two = rnd( 2 ) ? ROOM - n : rnd( ROOM - n + 1 );
        compare_once( compare, one, two, n );
    }
    copy[0]( NULL, NULL, 0 );
    printf( "%u tries, %d wrong\n", count, bad );
    if (argc < 2)
    {
        speed( "ntdll", ntdll );
        speed( "ucrtbase", LoadLibraryA( "ucrtbase" ));
    }
    return bad != 0;
}
