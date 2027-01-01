/* Which single operation makes the other threads of a program stand still?
 * usage: sp-standstill.exe [MB] [rounds]
 * One thread does one big thing at a time: map, unmap, protect, commit, free, copy, flush, delete, start a program ...
 * Four others make small calls of four kinds all the time, each of which needs another lock: memory (VirtualQuery), heap
 * (HeapAlloc), wineserver (CreateEvent), files (ReadFile). Prints the time of the big thing and the longest small call
 * that overlapped it, in ms. "nothing" shows what the machine does by itself.
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-standstill.exe sp-standstill.c -lpsapi
 */
#include <windows.h>
#include <psapi.h>
#include <stdio.h>
#include <stdlib.h>

enum { KINDS = 4 };
static const char *kinds[KINDS] = { "memory", "heap", "server", "file" };
static LARGE_INTEGER freq;
static volatile LONG stop, watching;
static volatile LONG64 worst[KINDS], began[KINDS];
static char dir[MAX_PATH - 40], small_path[MAX_PATH], big_path[MAX_PATH], copy_path[MAX_PATH];
static SIZE_T size;

static LONG64 now( void ) { LARGE_INTEGER t; QueryPerformanceCounter( &t ); return t.QuadPart; }
static double ms( LONG64 t ) { return t * 1000.0 / freq.QuadPart; }

static DWORD WINAPI small_calls( void *arg )
{
    int kind = (int)(INT_PTR)arg;
    HANDLE file = CreateFileA( small_path, GENERIC_READ, 7, NULL, OPEN_EXISTING, 0, NULL );
    MEMORY_BASIC_INFORMATION info;
    char buffer[4096];
    DWORD got;

    while (!stop)
    {
        LONG64 start = now(), took;
        began[kind] = start;
        if (kind == 0) VirtualQuery( &freq, &info, sizeof(info) );
        else if (kind == 1) HeapFree( GetProcessHeap(), 0, HeapAlloc( GetProcessHeap(), 0, 200 + start % 9000 ));
        else if (kind == 2) CloseHandle( CreateEventA( NULL, FALSE, FALSE, NULL ));
        else { SetFilePointer( file, 0, NULL, FILE_BEGIN ); ReadFile( file, buffer, sizeof(buffer), &got, NULL ); }
        took = now() - start;
        if (watching && took > worst[kind]) worst[kind] = took;
        if (kind == 2) Sleep( 0 );
    }
    CloseHandle( file );
    return 0;
}

static void fill( char *p, SIZE_T len ) { for (SIZE_T i = 0; i < len; i += 0x1000) *(SIZE_T *)(p + i) = i * 2654435761u + 1; }

static HANDLE file, map;
static char *mem;
static DWORD old, done;
static PROCESS_INFORMATION pi;

static void get( void ) { mem = VirtualAlloc( NULL, size, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE ); fill( mem, size ); }
static void reserve( void ) { mem = VirtualAlloc( NULL, size, MEM_RESERVE, PAGE_READWRITE ); }
static void release( void ) { VirtualFree( mem, 0, MEM_RELEASE ); }
static void decommit( void ) { VirtualFree( mem, size, MEM_DECOMMIT ); }
static void commit( void ) { VirtualAlloc( mem, size, MEM_COMMIT, PAGE_READWRITE ); }
static void protect( void ) { VirtualProtect( mem, size, PAGE_READONLY, &old ); }
static void reset( void ) { VirtualAlloc( mem, size, MEM_RESET, PAGE_READWRITE ); }
static void lock( void ) { VirtualLock( mem, size ); }
static void heap_get( void ) { mem = HeapAlloc( GetProcessHeap(), 0, size ); fill( mem, size ); }
static void heap_zero( void ) { mem = HeapAlloc( GetProcessHeap(), HEAP_ZERO_MEMORY, size ); }
static void heap_grow( void ) { mem = HeapReAlloc( GetProcessHeap(), 0, mem, size + size / 4 ); }
static void heap_free( void ) { HeapFree( GetProcessHeap(), 0, mem ); }
static void section( void ) { map = CreateFileMappingA( INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, size, NULL ); }
static void view( void ) { mem = MapViewOfFile( map, FILE_MAP_WRITE, 0, 0, 0 ); }
static void section_view( void ) { section(); view(); fill( mem, size ); }
static void unview( void ) { UnmapViewOfFile( mem ); }
static void unsection( void ) { CloseHandle( map ); }
static void big_file( void )
{
    file = CreateFileA( big_path, GENERIC_READ | GENERIC_WRITE | DELETE, 7, NULL, CREATE_ALWAYS, 0, NULL );
    get();
    WriteFile( file, mem, size, &done, NULL );
}
static void close_file( void ) { CloseHandle( file ); release(); }
static void file_read( void ) { SetFilePointer( file, 0, NULL, FILE_BEGIN ); ReadFile( file, mem, size, &done, NULL ); }
static void file_flush( void ) { FlushFileBuffers( file ); }
static void file_cut( void ) { SetFilePointer( file, 0, NULL, FILE_BEGIN ); SetEndOfFile( file ); }
static void file_grow( void ) { LARGE_INTEGER to = { .QuadPart = 2ll * size }; SetFilePointerEx( file, to, NULL, FILE_BEGIN ); SetEndOfFile( file ); }
static void file_delete( void ) { DeleteFileA( big_path ); CloseHandle( file ); }
static void file_copy( void ) { CopyFileA( big_path, copy_path, FALSE ); }
static void file_copied( void ) { DeleteFileA( copy_path ); close_file(); }
static void file_map( void ) { big_file(); release(); map = CreateFileMappingA( file, NULL, PAGE_READWRITE, 0, 0, NULL ); view(); fill( mem, size ); }
static void view_flush( void ) { FlushViewOfFile( mem, size ); }
static void file_unmap( void ) { unview(); unsection(); CloseHandle( file ); }
static void load( void ) { mem = (char *)LoadLibraryA( "mshtml.dll" ); if (!mem) mem = (char *)LoadLibraryA( "windowscodecs.dll" ); }
static void unload( void ) { FreeLibrary( (HMODULE)mem ); }
static void start_program( void )
{
    STARTUPINFOA si = { sizeof(si) };
    char line[] = "cmd.exe /c exit";
    if (CreateProcessA( NULL, line, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, NULL, &si, &pi )) WaitForSingleObject( pi.hProcess, 20000 );
}
static void close_program( void ) { CloseHandle( pi.hProcess ); CloseHandle( pi.hThread ); }
static void memory_info( void )
{
    PROCESS_MEMORY_COUNTERS counters;
    MEMORYSTATUSEX status = { sizeof(status) };
    PERFORMANCE_INFORMATION perf;
    GetProcessMemoryInfo( GetCurrentProcess(), &counters, sizeof(counters) );
    GlobalMemoryStatusEx( &status );
    GetPerformanceInfo( &perf, sizeof(perf) );
}
static DWORD WINAPI short_thread( void *arg ) { return 0; }
static void many_threads( void )
{
    for (int i = 0; i < 50; i++) { HANDLE t = CreateThread( NULL, 0x800000, short_thread, NULL, 0, NULL ); WaitForSingleObject( t, 5000 ); CloseHandle( t ); }
}
static void nothing( void ) { }
static void pause_( void ) { Sleep( 100 ); }

static const struct { const char *name; void (*before)( void ), (*big)( void ), (*after)( void ); } things[] =
{
    { "nothing", nothing, pause_, nothing },
    { "commit", reserve, commit, release }, { "protect", get, protect, release }, { "MEM_RESET", get, reset, release },
    { "lock", get, lock, release }, { "decommit", get, decommit, release }, { "release", get, release, nothing },
    { "heap alloc zeroed", nothing, heap_zero, heap_free }, { "heap grow", heap_get, heap_grow, heap_free }, { "heap free", heap_get, heap_free, nothing },
    { "make section", nothing, section, unsection }, { "map section", section, view, unview }, { "unmap section", section_view, unview, unsection },
    { "close section", section_view, unsection, unview },
    { "read file", big_file, file_read, close_file }, { "flush file", big_file, file_flush, close_file }, { "cut file", big_file, file_cut, close_file },
    { "grow file", big_file, file_grow, close_file }, { "delete file", big_file, file_delete, release }, { "copy file", big_file, file_copy, file_copied },
    { "flush view", file_map, view_flush, file_unmap }, { "unmap file", file_map, file_unmap, nothing },
    { "load dll", nothing, load, unload }, { "unload dll", load, unload, nothing }, { "start program", nothing, start_program, close_program },
    { "memory info", get, memory_info, release }, { "50 threads", nothing, many_threads, nothing },
};

int main( int argc, char **argv )
{
    int rounds = argc > 2 ? atoi( argv[2] ) : 2;
    HANDLE threads[KINDS], small;

    size = (SIZE_T)(argc > 1 ? atoi( argv[1] ) : 512) << 20;
    QueryPerformanceFrequency( &freq );
    GetTempPathA( sizeof(dir), dir );
    sprintf( small_path, "%sstandstill-small", dir );
    sprintf( big_path, "%sstandstill-big", dir );
    sprintf( copy_path, "%sstandstill-copy", dir );
    small = CreateFileA( small_path, GENERIC_WRITE, 7, NULL, CREATE_ALWAYS, 0, NULL );
    WriteFile( small, big_path, sizeof(big_path), &done, NULL );
    CloseHandle( small );
    for (int i = 0; i < KINDS; i++) threads[i] = CreateThread( NULL, 0, small_calls, (void *)(INT_PTR)i, 0, NULL );
    printf( "%u MB, longest small call in ms%26s", (unsigned)(size >> 20), "took" );
    for (int i = 0; i < KINDS; i++) printf( " %9s", kinds[i] );
    printf( "\n" );
    for (int t = 0; t < ARRAYSIZE(things); t++) for (int round = 0; round < rounds; round++)
    {
        LONG64 start, took;

        things[t].before();
        Sleep( 30 );
        for (int i = 0; i < KINDS; i++) worst[i] = 0;
        watching = 1;
        start = now();
        things[t].big();
        took = now() - start;
        for (int i = 0; i < KINDS; i++) for (LONG64 was = began[i]; was == began[i] && now() - start < 20 * freq.QuadPart; ) Sleep( 1 );
        watching = 0;
        things[t].after();
        printf( "%-50s %9.2f", things[t].name, ms( took ) );
        for (int i = 0; i < KINDS; i++) printf( " %9.2f", ms( worst[i] ) );
        printf( "\n" );
        fflush( stdout );
    }
    stop = 1;
    WaitForMultipleObjects( KINDS, threads, TRUE, 5000 );
    DeleteFileA( small_path );
    DeleteFileA( big_path );
    return 0;
}
