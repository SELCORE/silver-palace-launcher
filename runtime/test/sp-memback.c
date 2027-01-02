/* sp-memback: memory that a program gives back has to be gone from its own bill. A game that runs for hours does all of this
 * all the time, and a little that stays behind every time adds up. Every kind of work runs a few rounds to settle and then
 * many more; what the program costs must not grow with them. Costs = private memory as the Mac counts it (Activity Monitor).
 *
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-memback.exe sp-memback.c -lws2_32
 *   sp-memback.exe [seconds per kind] [kind,kind,...]
 */
#define _WIN32_WINNT 0x0a00
#define PSAPI_VERSION 2
#include <winsock2.h>
#include <windows.h>
#include <psapi.h>
#include <stdio.h>
#include <stdlib.h>

#define MB 1048576.0
static volatile LONG sink;
static unsigned int seed = 1;
static unsigned int rnd( unsigned int n ) { seed = seed * 1103515245 + 12345; return (seed >> 8) % n; }
static void touch( void *p, SIZE_T size ) { SIZE_T i; for (i = 0; i < size; i += 4096) ((volatile char *)p)[i] = (char)(i >> 12) | 1; }

static double cost( void )
{
    PROCESS_MEMORY_COUNTERS_EX m = { sizeof(m) };
    GetProcessMemoryInfo( GetCurrentProcess(), (void *)&m, sizeof(m) );
    return m.PagefileUsage / MB;
}
static double in_ram( void )
{
    PROCESS_MEMORY_COUNTERS_EX m = { sizeof(m) };
    GetProcessMemoryInfo( GetCurrentProcess(), (void *)&m, sizeof(m) );
    return m.WorkingSetSize / MB;
}

static void op_release( void )   /* whole areas */
{
    char *p = VirtualAlloc( NULL, 32 << 20, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    if (p) { touch( p, 32 << 20 ); VirtualFree( p, 0, MEM_RELEASE ); }
}
static void op_decommit( void )   /* pieces of a big area, as a game's own memory pool does */
{
    static char *area; static BYTE used[4096];   /* 256 MB in 64 KB pieces */
    int i, k;
    if (!area) area = VirtualAlloc( NULL, 256 << 20, MEM_RESERVE, PAGE_NOACCESS );
    for (k = 0; k < 2000; k++)
    {
        i = rnd( 4096 );
        if (used[i]) VirtualFree( area + i * 65536, 65536, MEM_DECOMMIT );
        else if (VirtualAlloc( area + i * 65536, 65536, MEM_COMMIT, PAGE_READWRITE )) touch( area + i * 65536, 65536 );
        used[i] = !used[i];
    }
    for (i = 0; i < 4096; i++) if (used[i]) { VirtualFree( area + i * 65536, 65536, MEM_DECOMMIT ); used[i] = 0; }
}
static void op_pages( void )   /* the same in single pages */
{
    static char *area; static BYTE used[16384];
    int i, k;
    if (!area) area = VirtualAlloc( NULL, 64 << 20, MEM_RESERVE, PAGE_NOACCESS );
    for (k = 0; k < 20000; k++)
    {
        i = rnd( 16384 );
        if (used[i]) VirtualFree( area + i * 4096, 4096, MEM_DECOMMIT );
        else if (VirtualAlloc( area + i * 4096, 4096, MEM_COMMIT, PAGE_READWRITE )) area[i * 4096] = 1;
        used[i] = !used[i];
    }
    for (i = 0; i < 16384; i++) if (used[i]) { VirtualFree( area + i * 4096, 4096, MEM_DECOMMIT ); used[i] = 0; }
}
static void op_protect( void )   /* areas whose rights change before they go */
{
    DWORD old; int i;
    char *p = VirtualAlloc( NULL, 16 << 20, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    if (!p) return;
    touch( p, 16 << 20 );
    for (i = 0; i < 256; i += 3) VirtualProtect( p + i * 65536, 65536, i & 1 ? PAGE_READONLY : PAGE_NOACCESS, &old );
    VirtualFree( p, 0, MEM_RELEASE );
}
static void op_code( void )   /* code made at run time */
{
    static const BYTE ret[] = { 0xb8, 1, 0, 0, 0, 0xc3 };
    int i;
    char *p = VirtualAlloc( NULL, 1 << 20, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE );
    if (!p) return;
    for (i = 0; i < 256; i++) { memcpy( p + i * 4096, ret, sizeof(ret) ); sink += ((int (*)( void ))(void *)(p + i * 4096))(); }
    FlushInstructionCache( GetCurrentProcess(), p, 1 << 20 );
    VirtualFree( p, 0, MEM_RELEASE );
}
static void op_watch( void )
{
    void *hit[64]; ULONG_PTR n = 64; DWORD size;
    char *p = VirtualAlloc( NULL, 8 << 20, MEM_RESERVE | MEM_COMMIT | MEM_WRITE_WATCH, PAGE_READWRITE );
    if (!p) return;
    touch( p, 8 << 20 ); GetWriteWatch( WRITE_WATCH_FLAG_RESET, p, 8 << 20, hit, &n, &size ); touch( p, 4 << 20 );
    VirtualFree( p, 0, MEM_RELEASE );
}
static void heap_work( HANDLE heap, int count, int max )
{
    void **p = calloc( count, sizeof(*p) ); int i, k;
    for (k = 0; k < count * 4; k++)
    {
        SIZE_T size = 16 + rnd( max );
        i = rnd( count );
        if (p[i]) { HeapFree( heap, 0, p[i] ); p[i] = NULL; }
        else if ((p[i] = HeapAlloc( heap, 0, size ))) memset( p[i], 1, size );
    }
    for (i = 0; i < count; i++) if (p[i]) HeapFree( heap, 0, p[i] );
    free( p );
}
static void op_small( void ) { heap_work( GetProcessHeap(), 20000, 1000 ); }
static void op_middle( void ) { heap_work( GetProcessHeap(), 500, 200000 ); }
static void op_large( void ) { heap_work( GetProcessHeap(), 20, 4000000 ); }
static void op_heaps( void )
{
    HANDLE h = HeapCreate( 0, 0, 0 );
    heap_work( h, 2000, 4000 ); HeapDestroy( h );
}
static DWORD WINAPI thread_proc( void *arg )
{
    volatile char stack[200000]; SIZE_T i;
    for (i = 0; i < sizeof(stack); i += 4096) stack[sizeof(stack) - 1 - i] = 1;
    sink += stack[5];
    if (arg) { void *p[200]; int k; for (k = 0; k < 200; k++) p[k] = HeapAlloc( GetProcessHeap(), 0, 40 + k ); for (k = 0; k < 200; k++) HeapFree( GetProcessHeap(), 0, p[k] ); }
    return 0;
}
static void threads( void *arg )
{
    HANDLE h[32]; int i;
    for (i = 0; i < 32; i++) h[i] = CreateThread( NULL, 1 << 20, thread_proc, arg, 0, NULL );
    WaitForMultipleObjects( 32, h, TRUE, INFINITE );
    for (i = 0; i < 32; i++) CloseHandle( h[i] );
}
static void op_threads( void ) { threads( NULL ); }
static void op_heapthreads( void ) { threads( (void *)1 ); }
static void op_sections( void )
{
    HANDLE h = CreateFileMappingA( INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, 16 << 20, NULL );
    char *a = MapViewOfFile( h, FILE_MAP_WRITE, 0, 0, 0 ), *b = MapViewOfFile( h, FILE_MAP_WRITE, 0, 1 << 20, 0 );
    if (a) { touch( a, 16 << 20 ); UnmapViewOfFile( a ); }
    if (b) { sink += *b; UnmapViewOfFile( b ); }
    CloseHandle( h );
}
static char file_name[MAX_PATH];
static void op_filemap( void )
{
    HANDLE f = CreateFileA( file_name, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, 0 ), h = CreateFileMappingA( f, NULL, PAGE_READONLY, 0, 0, NULL );
    char *p = MapViewOfFile( h, FILE_MAP_READ, 0, 0, 0 ); SIZE_T i;
    if (p) { for (i = 0; i < 8 << 20; i += 4096) sink += p[i]; UnmapViewOfFile( p ); }
    p = MapViewOfFile( h, FILE_MAP_COPY, 0, 0, 0 );
    if (p) { touch( p, 8 << 20 ); UnmapViewOfFile( p ); }
    CloseHandle( h ); CloseHandle( f );
}
static void op_read( void )   /* streaming: many reads at once through a completion port */
{
    HANDLE f = CreateFileA( file_name, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_FLAG_OVERLAPPED, 0 ), port = CreateIoCompletionPort( f, NULL, 1, 0 );
    OVERLAPPED o[32] = {{ 0 }}, *done; DWORD n; ULONG_PTR key; int i, open = 0;
    char *p = VirtualAlloc( NULL, 32 * 65536, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    for (i = 0; i < 32; i++) { o[i].Offset = rnd( 127 ) * 65536; if (ReadFile( f, p + i * 65536, 65536, NULL, o + i ) || GetLastError() == ERROR_IO_PENDING) open++; }
    while (open-- && GetQueuedCompletionStatus( port, &n, &key, &done, 5000 )) ;
    CloseHandle( f ); CloseHandle( port ); VirtualFree( p, 0, MEM_RELEASE );
}
static void op_objects( void )
{
    HANDLE h[300]; int i;
    for (i = 0; i < 300; i++) h[i] = i % 3 == 0 ? CreateEventA( NULL, 1, 0, NULL ) : i % 3 == 1 ? CreateSemaphoreA( NULL, 0, 9, NULL ) : CreateMutexA( NULL, 0, NULL );
    for (i = 0; i < 300; i++) { WaitForSingleObject( h[i], 0 ); CloseHandle( h[i] ); }
}
static void op_modules( void )
{
    static const char *const names[] = { "dsound.dll", "wininet.dll", "mfplat.dll", "dinput8.dll", "d3dcompiler_47.dll", "xaudio2_9.dll" };
    HMODULE h = LoadLibraryA( names[rnd( ARRAYSIZE(names) )] );
    if (h) FreeLibrary( h );
}
static void op_sockets( void )
{
    SOCKET s[20]; int i; struct sockaddr_in a = { AF_INET };
    a.sin_addr.s_addr = htonl( INADDR_LOOPBACK );
    for (i = 0; i < 20; i++) { s[i] = socket( AF_INET, SOCK_DGRAM, 0 ); bind( s[i], (void *)&a, sizeof(a) ); }
    for (i = 0; i < 20; i++) closesocket( s[i] );
}
static void CALLBACK work_proc( TP_CALLBACK_INSTANCE *i, void *arg, TP_WORK *w ) { sink++; }
static void op_pool( void )
{
    TP_POOL *pool = CreateThreadpool( NULL ); TP_CALLBACK_ENVIRON env; TP_WORK *w; int i;
    InitializeThreadpoolEnvironment( &env ); SetThreadpoolCallbackPool( &env, pool ); SetThreadpoolThreadMaximum( pool, 4 );
    w = CreateThreadpoolWork( work_proc, NULL, &env );
    for (i = 0; i < 200; i++) SubmitThreadpoolWork( w );
    WaitForThreadpoolWorkCallbacks( w, FALSE ); CloseThreadpoolWork( w ); CloseThreadpool( pool );
}

static const struct { const char *name; void (*run)( void ); } kinds[] =
{
    { "release", op_release }, { "decommit", op_decommit }, { "pages", op_pages }, { "protect", op_protect }, { "code", op_code },
    { "watch", op_watch }, { "small", op_small }, { "middle", op_middle }, { "large", op_large }, { "heaps", op_heaps },
    { "threads", op_threads }, { "heapthreads", op_heapthreads }, { "sections", op_sections }, { "filemap", op_filemap },
    { "read", op_read }, { "objects", op_objects }, { "modules", op_modules }, { "sockets", op_sockets }, { "pool", op_pool },
};

int main( int argc, char **argv )
{
    int secs = argc > 1 ? atoi( argv[1] ) : 5, bad = 0; unsigned int i; WSADATA data; DWORD n; HANDLE f;
    char *p;

    WSAStartup( 0x202, &data );
    GetTempPathA( sizeof(file_name) - 20, file_name ); strcat( file_name, "sp-memback.bin" );
    f = CreateFileA( file_name, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, 0 );
    p = malloc( 8 << 20 ); memset( p, 7, 8 << 20 ); WriteFile( f, p, 8 << 20, &n, NULL ); free( p ); CloseHandle( f );

    for (i = 0; i < ARRAYSIZE(kinds); i++)
    {
        double a, b, c; DWORD t; int rounds = 0, k;
        if (argc > 2 && !strstr( argv[2], kinds[i].name )) continue;
        for (t = GetTickCount(), k = 0; k < 10 || GetTickCount() - t < secs * 300; k++) kinds[i].run();
        Sleep( 200 ); a = cost();
        for (t = GetTickCount(); GetTickCount() - t < secs * 500; rounds++) kinds[i].run();
        Sleep( 200 ); b = cost();
        for (t = GetTickCount(), k = 0; k < rounds && GetTickCount() - t < secs * 2000; k++) kinds[i].run();
        Sleep( 200 ); c = cost();
        /* it has to grow in both halves: one step is a cache that fills */
        k = b - a > 1.5 && c - b > 1.5;
        printf( "%-12s %6d + %6d rounds: %7.1f MB, then %7.1f, then %7.1f%s\n", kinds[i].name, rounds, rounds, a, b, c, k ? "   WRONG, it grows" : "" );
        fflush( stdout ); bad += k;
    }
    if (argc < 3 || strstr( argv[2], "reset" ))
    {   /* memory a program says it doesn't need any more, but keeps. just the numbers: windows takes it when it is short */
        double a, b, c;
        p = VirtualAlloc( NULL, 256 << 20, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
        touch( p, 256 << 20 ); a = cost();
        VirtualAlloc( p, 256 << 20, MEM_RESET, PAGE_READWRITE ); b = cost();
        printf( "reset: %.1f MB with 256 MB in use, %.1f after MEM_RESET, in ram %.1f\n", a, b, in_ram() );
        touch( p, 256 << 20 ); c = cost();
        printf( "       %.1f when it is used again\n", c );
        if (c > a + 20) { bad++; puts( "WRONG, counted twice" ); }
        VirtualFree( p, 0, MEM_RELEASE );
    }
    DeleteFileA( file_name );
    printf( "%s\n", bad ? "BAD" : "ok" );
    return bad != 0;
}
