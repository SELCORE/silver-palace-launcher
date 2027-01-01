/* a memory call whose result can't be written fails alone. on a wine that keeps its memory lock then, the next memory
 * call of every other thread never comes back.
 *
 * x86_64-w64-mingw32-gcc -O2 -static -o sp-badresult.exe sp-badresult.c -lntdll      exit code = calls that left the others waiting */
#include <windows.h>
#include <winternl.h>
#include <stdio.h>

typedef LONG (WINAPI *any_t)();
static char *ro, *none;
static HANDLE go, done;
static int bad, tried;

static DWORD WINAPI other( void *arg )
{
    for (;;)
    {
        WaitForSingleObject( go, INFINITE );
        VirtualFree( VirtualAlloc( NULL, 65536, MEM_COMMIT, PAGE_READWRITE ), 0, MEM_RELEASE );
        SetEvent( done );
    }
    return 0;
}

static void check( const char *what, const char *where, LONG status )
{
    tried++;
    SetEvent( go );
    if (!WaitForSingleObject( done, 4000 )) return;
    printf( "WRONG: %s (%s, status %08lx): another thread's memory call never comes back\n", what, where, (unsigned long)status );
    TerminateProcess( GetCurrentProcess(), ++bad );
}

/* read only memory that holds these two values */
static void *cell( void *addr, SIZE_T size )
{
    DWORD old;
    VirtualProtect( ro, 4096, PAGE_READWRITE, &old );
    ((void **)ro)[0] = addr;
    ((SIZE_T *)ro)[1] = size;
    VirtualProtect( ro, 4096, PAGE_READONLY, &old );
    return ro;
}

int main( void )
{
    HMODULE nt = GetModuleHandleA( "ntdll.dll" );
    HANDLE me = GetCurrentProcess(), map;
    any_t alloc = (any_t)GetProcAddress( nt, "NtAllocateVirtualMemory" ), release = (any_t)GetProcAddress( nt, "NtFreeVirtualMemory" );
    any_t protect = (any_t)GetProcAddress( nt, "NtProtectVirtualMemory" ), query = (any_t)GetProcAddress( nt, "NtQueryVirtualMemory" );
    any_t flush = (any_t)GetProcAddress( nt, "NtFlushVirtualMemory" ), lock = (any_t)GetProcAddress( nt, "NtLockVirtualMemory" );
    any_t unlock = (any_t)GetProcAddress( nt, "NtUnlockVirtualMemory" ), watch = (any_t)GetProcAddress( nt, "NtGetWriteWatch" );
    any_t view = (any_t)GetProcAddress( nt, "NtMapViewOfSection" ), section = (any_t)GetProcAddress( nt, "NtQuerySection" );
    any_t read = (any_t)GetProcAddress( nt, "NtReadVirtualMemory" ), info = (any_t)GetProcAddress( nt, "NtQueryInformationProcess" );
    any_t thread = (any_t)GetProcAddress( nt, "NtQueryInformationThread" ), sys = (any_t)GetProcAddress( nt, "NtQuerySystemInformation" );

    go = CreateEventA( NULL, FALSE, FALSE, NULL );
    done = CreateEventA( NULL, FALSE, FALSE, NULL );
    CloseHandle( CreateThread( NULL, 0, other, NULL, 0, NULL ));
    ro = VirtualAlloc( NULL, 4096, MEM_COMMIT, PAGE_READWRITE );
    none = VirtualAlloc( NULL, 4096, MEM_RESERVE, PAGE_NOACCESS );
    map = CreateFileMappingA( INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, 0x100000, NULL );
    check( "nothing", "control", 0 );

    for (int round = 0; round < 40; round++)
    {
        void *bads[] = { ro, none, (void *)8, ro + 4096 - 4 };
        static const char *names[] = { "read only", "reserved", "low address", "end of a page" };
        char *out = bads[round % 4];
        const char *w = names[round % 4];
        char *p = VirtualAlloc( NULL, 0x40000, MEM_COMMIT, PAGE_READWRITE ), *big;
        void *addr;
        SIZE_T size;
        ULONG old;
        ULONG_PTR count;
        struct { void *addr; SIZE_T attr; } ws[200];

        addr = NULL; size = 65536;
        check( "alloc, size", w, alloc( me, &addr, 0, out, MEM_COMMIT, PAGE_READWRITE ));
        check( "alloc, both", w, alloc( me, cell( NULL, 65536 ), 0, ro + sizeof(void *), MEM_COMMIT, PAGE_READWRITE ));
        check( "alloc, commit again", w, alloc( me, cell( p, 4096 ), 0, ro + sizeof(void *), MEM_COMMIT, PAGE_READWRITE ));
        addr = p; size = 4096;
        check( "protect, old", w, protect( me, &addr, &size, PAGE_READONLY, out ));
        check( "protect, both", w, protect( me, cell( p, 4096 ), ro + sizeof(void *), PAGE_READWRITE, &old ));
        check( "query basic", w, query( me, p, 0, out, sizeof(MEMORY_BASIC_INFORMATION), NULL ));
        check( "query basic, length", w, query( me, p, 0, ws, sizeof(MEMORY_BASIC_INFORMATION), out ));
        check( "query region", w, query( me, p, 3, out, 7 * sizeof(void *), NULL ));
        check( "query image", w, query( me, nt, 6, out, 3 * sizeof(void *), NULL ));
        check( "query file name", w, query( me, nt, 2, out, 0x200, NULL ));
        for (int i = 0; i < 200; i++) ws[i].addr = p + i * 4096 % 0x40000;
        check( "working set", w, query( me, NULL, 4, out, sizeof(ws[0]), NULL ));
        cell( p, 0 );
        check( "working set, read only", w, query( me, NULL, 4, ro, sizeof(ws[0]), NULL ));
        check( "working set, length", w, query( me, NULL, 4, ws, sizeof(ws), out ));
        check( "flush", w, flush( me, cell( p, 4096 ), ro + sizeof(void *), &ws ));
        check( "flush, all", w, flush( me, cell( p, 0 ), ro + sizeof(void *), &ws ));
        check( "lock", w, lock( me, cell( p, 4096 ), ro + sizeof(void *), 1 ));
        check( "unlock", w, unlock( me, cell( p, 4096 ), ro + sizeof(void *), 1 ));
        check( "read", w, read( me, p, out, (SIZE_T)4096, NULL ));
        check( "read, length", w, read( me, p, ws, (SIZE_T)64, out ));
        addr = NULL; size = 0;
        check( "map a section, size", w, view( map, me, &addr, (ULONG_PTR)0, (SIZE_T)0, NULL, out, 1, 0, PAGE_READWRITE ));
        check( "map a section, both", w, view( map, me, cell( NULL, 0 ), (ULONG_PTR)0, (SIZE_T)0, NULL, ro + sizeof(void *), 1, 0, PAGE_READWRITE ));
        check( "query a section", w, section( map, 0, out, (SIZE_T)(3 * sizeof(void *)), NULL ));
        for (int i = 0; i < 52; i++) check( "query process", w, info( me, i, out, 48, NULL ));
        for (int i = 0; i < 40; i++) if (i != 17) check( "query thread", w, thread( GetCurrentThread(), i, out, 48, NULL ));
        for (int i = 0; i < 70; i++) check( "query system", w, sys( i, out, 4000, NULL ));
        big = VirtualAlloc( NULL, 65536, MEM_COMMIT | MEM_RESERVE | MEM_WRITE_WATCH, PAGE_READWRITE );
        if (big)
        {
            big[0] = big[9000] = 1; count = 16;
            check( "write watch", w, watch( me, 0, big, (SIZE_T)65536, out, &count, &old ));
            count = 16;
            check( "write watch, size", w, watch( me, 1, big, (SIZE_T)65536, ws, &count, out ));
            check( "write watch, count", w, watch( me, 1, big, (SIZE_T)65536, ws, cell( (void *)16, 0 ), &old ));
            /* and the right answer after all that */
            big[20000] = 1; count = 16;
            if (watch( me, 0, big, (SIZE_T)65536, ws, &count, &old ) || count != 1 || *(void **)ws != big + 16384 || old != 4096)
            { printf( "WRONG: write watch says %lu pages\n", (unsigned long)count ); bad++; }
            check( "free, both", w, release( me, cell( big, 0 ), ro + sizeof(void *), MEM_RELEASE ));
        }
        check( "decommit", w, release( me, cell( p, 4096 ), ro + sizeof(void *), MEM_DECOMMIT ));
        check( "free", w, release( me, cell( p, 0 ), ro + sizeof(void *), MEM_RELEASE ));
        addr = VirtualAlloc( NULL, 64 << 20, MEM_COMMIT, PAGE_READWRITE );   /* big enough for the way without the lock */
        check( "free 64 MB", w, release( me, cell( addr, 0 ), ro + sizeof(void *), MEM_RELEASE ));
    }
    printf( "%d calls, %d wrong\n", tried, bad );
    return bad;
}
