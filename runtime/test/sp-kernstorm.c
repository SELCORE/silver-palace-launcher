/* sp-kernstorm: a few threads do random memory, thread, lock, file, pipe, socket and DLL things at the same
 * time and check every result. Nothing here may hang, crash or give a wrong answer on Windows. When a
 * thread makes no progress for 30 s the test prints what each of them is stuck in.
 *
 * sp-kernstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. Temporary files go to
 * %TEMP%, registry keys to HKCU\Software\sp-kernstorm. Exit code 0 = fine, 1 = hung, 2 = no such action,
 * 3 = wrong results (listed), anything else = crashed.
 * Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-kernstorm.exe sp-kernstorm.c -lws2_32 -lsynchronization
 */
#define _WIN32_WINNT 0x0A00
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <tlhelp32.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_THREADS 32
#define LIMIT_MS 30000

struct state
{
    unsigned int rnd;
    int id, op;
    LONG count, apcs, seq;
    char *guard;           /* a page that the vectored handler may open up */
    LONG faults;
    void *main_fiber;
    char dir[MAX_PATH];
};
static struct state states[MAX_THREADS];
static __thread struct state *self;
static volatile LONG stop;
static LONG op_count[64];
static LONG64 op_time[64], op_max[64];
static CRITICAL_SECTION print_cs, shared_cs;
static SRWLOCK shared_srw = SRWLOCK_INIT;
static CONDITION_VARIABLE shared_cv = CONDITION_VARIABLE_INIT;
static HANDLE shared_mutex, shared_sem, spin_thread;
static LONG cs_a, cs_b, srw_a, srw_b, mutex_a, mutex_b, sem_inside, cv_value, problems;
static volatile LONG spin_count;
static LONG address_value;

static const char *op_name( int op );

static void bad( const char *what, unsigned long a, unsigned long b )
{
    if (InterlockedIncrement( &problems ) > 40) return;
    EnterCriticalSection( &print_cs );
    printf( "WRONG in %s: %s (%lu, %lu), error %lu\n", op_name( self->op ), what, a, b, GetLastError() );
    LeaveCriticalSection( &print_cs );
}
#define CHECK( cond, a, b ) do { if (!(cond)) bad( #cond, (unsigned long)(ULONG_PTR)(a), (unsigned long)(ULONG_PTR)(b) ); } while (0)

static unsigned int rnd( unsigned int max )
{
    self->rnd = self->rnd * 1103515245 + 12345;
    return (self->rnd >> 12) % max;
}

static void op_valloc( void )
{
    SIZE_T size = (1 + rnd( 64 )) * 0x10000, page = rnd( size / 0x1000 ) * 0x1000;
    char *mem = VirtualAlloc( NULL, size, MEM_RESERVE, PAGE_NOACCESS );
    MEMORY_BASIC_INFORMATION info;
    DWORD old = 0;

    CHECK( mem, size, 0 );
    if (!mem) return;
    CHECK( VirtualAlloc( mem + page, 0x1000, MEM_COMMIT, PAGE_READWRITE ) == mem + page, size, page );
    CHECK( !mem[page] && !mem[page + 0xfff], page, mem[page] );
    memset( mem + page, 0x55, 0x1000 );
    CHECK( VirtualProtect( mem + page, 0x1000, PAGE_READONLY, &old ) && old == PAGE_READWRITE, old, page );
    CHECK( VirtualQuery( mem + page, &info, sizeof(info) ) && info.Protect == PAGE_READONLY && info.RegionSize == 0x1000, info.Protect, info.RegionSize );
    CHECK( mem[page + 77] == 0x55, mem[page + 77], page );
    if (rnd( 2 ))
    {
        CHECK( VirtualFree( mem + page, 0x1000, MEM_DECOMMIT ), page, 0 );
        CHECK( VirtualAlloc( mem + page, 0x1000, MEM_COMMIT, PAGE_READWRITE ) == mem + page && !mem[page + 77], mem[page + 77], page );
    }
    CHECK( VirtualFree( mem, 0, MEM_RELEASE ), size, 0 );
}

/* A copy-on-write view shows what other views write to a page until the program writes to that page itself.
 * A private mapping on macOS keeps what the page held before, in every Wine there (sp16 too): known, not checked. */
static BOOL on_mac( void )
{
    static int mac = -1;
    void (CDECL *host)( const char **, const char ** ) = (void *)GetProcAddress( GetModuleHandleW( L"ntdll" ), "wine_get_host_version" );
    const char *name = "", *release;

    if (mac >= 0) return mac;
    if (host) host( &name, &release );
    return mac = !strcmp( name, "Darwin" );
}

static void op_map( void )
{
    DWORD size = (1 + rnd( 32 )) * 0x10000;
    HANDLE section = CreateFileMappingW( INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, size, NULL );
    char *a = MapViewOfFile( section, FILE_MAP_WRITE, 0, 0, 0 ), *b = MapViewOfFile( section, FILE_MAP_READ, 0, 0x10000 * rnd( size / 0x10000 ), 0x10000 );
    char *c = MapViewOfFile( section, FILE_MAP_COPY, 0, 0, 0 );

    CHECK( a && b && c, size, 0 );
    if (a && b && c)
    {
        for (DWORD i = 0; i < size; i += 0x1000) a[i] = i >> 12;
        c[0x1000] = 99;
        CHECK( a[0x1000] == 1 && c[0x1000] == 99, a[0x1000], c[0x1000] );
        CHECK( c[0x2000] == 2 || on_mac(), a[0x2000], c[0x2000] );
        CHECK( UnmapViewOfFile( c ), size, 0 );
        c = MapViewOfFile( section, FILE_MAP_COPY, 0, 0, 0 );
        CHECK( c && c[0x1000] == 1 && c[0x2000] == 2, c ? c[0x1000] : -1, c ? c[0x2000] : -1 );
        CHECK( (BYTE)(b[0x1000] - b[0]) == 1, b[0], b[0x1000] );
    }
    CHECK( UnmapViewOfFile( a ) && UnmapViewOfFile( b ) && UnmapViewOfFile( c ), 0, 0 );
    CloseHandle( section );
}

static HANDLE temp_file( char *path, DWORD flags )
{
    HANDLE file;
    sprintf( path, "%s\\f%ld", self->dir, ++self->seq );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_DELETE, NULL, CREATE_ALWAYS, flags, NULL );
    CHECK( file != INVALID_HANDLE_VALUE, 0, 0 );
    return file;
}

static void op_file( void )
{
    char path[MAX_PATH], other[MAX_PATH], out[5000], in[5000] = {0};
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    HANDLE file = temp_file( path, FILE_FLAG_OVERLAPPED ), section;
    DWORD count = 0, offset = rnd( 100000 );
    WIN32_FIND_DATAA data;
    HANDLE find;
    char *view;

    memset( out, 1 + rnd( 200 ), sizeof(out) );
    ov.Offset = offset;
    CHECK( WriteFile( file, out, sizeof(out), NULL, &ov ) || GetLastError() == ERROR_IO_PENDING, offset, 0 );
    CHECK( GetOverlappedResult( file, &ov, &count, TRUE ) && count == sizeof(out), count, offset );
    CHECK( ReadFile( file, in, sizeof(in), NULL, &ov ) || GetLastError() == ERROR_IO_PENDING, offset, 0 );
    CHECK( GetOverlappedResult( file, &ov, &count, TRUE ) && count == sizeof(in) && !memcmp( in, out, sizeof(in) ), count, offset );
    ov.Offset = offset + sizeof(in);
    CHECK( !ReadFile( file, in, 1, NULL, &ov ) && (GetLastError() == ERROR_HANDLE_EOF || (GetLastError() == ERROR_IO_PENDING &&
           !GetOverlappedResult( file, &ov, &count, TRUE ) && GetLastError() == ERROR_HANDLE_EOF)), offset, 0 );
    section = CreateFileMappingW( file, NULL, PAGE_READONLY, 0, 0, NULL );
    view = MapViewOfFile( section, FILE_MAP_READ, 0, 0, 0 );
    CHECK( view && !memcmp( view + offset, out, sizeof(out) ), offset, 0 );
    UnmapViewOfFile( view );
    CloseHandle( section );
    CloseHandle( file );
    find = FindFirstFileA( path, &data );
    CHECK( find != INVALID_HANDLE_VALUE && data.nFileSizeLow == offset + sizeof(out), data.nFileSizeLow, offset );
    FindClose( find );
    sprintf( other, "%s\\moved", self->dir );
    CHECK( MoveFileExA( path, other, MOVEFILE_REPLACE_EXISTING ), 0, 0 );
    CHECK( GetFileAttributesA( path ) == INVALID_FILE_ATTRIBUTES && GetFileAttributesA( other ) != INVALID_FILE_ATTRIBUTES, 0, 0 );
    CHECK( DeleteFileA( other ), 0, 0 );
    CloseHandle( ov.hEvent );
}

static void op_iocp( void )
{
    char path[MAX_PATH], buffer[4][3000];
    HANDLE file = temp_file( path, FILE_FLAG_OVERLAPPED | FILE_FLAG_DELETE_ON_CLOSE ), port = CreateIoCompletionPort( file, NULL, 7, 0 );
    OVERLAPPED ov[4] = {{0}}, *done;
    DWORD count, seen = 0;
    ULONG_PTR key;

    CHECK( port, 0, 0 );
    for (int i = 0; i < 4; i++)
    {
        ov[i].Offset = i * 3000;
        CHECK( WriteFile( file, buffer[i], 3000, NULL, &ov[i] ) || GetLastError() == ERROR_IO_PENDING, i, 0 );
    }
    PostQueuedCompletionStatus( port, 1234, 8, NULL );
    for (int i = 0; i < 5; i++)
    {
        BOOL ret = GetQueuedCompletionStatus( port, &count, &key, &done, 10000 );
        CHECK( ret && ((key == 7 && done && count == 3000) || (key == 8 && !done && count == 1234)), key, count );
        seen |= ret && done ? 1 << (done - ov) : 16;
    }
    CHECK( seen == 31, seen, 0 );
    CHECK( !GetQueuedCompletionStatus( port, &count, &key, &done, 0 ) && GetLastError() == WAIT_TIMEOUT, 0, 0 );
    CloseHandle( file );
    CloseHandle( port );
}

static void op_pipe( void )
{
    char name[64], in[100] = {0};
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    HANDLE server, client;
    DWORD count = 0;

    sprintf( name, "\\\\.\\pipe\\storm-%lu-%d", GetCurrentProcessId(), self->id );
    server = CreateNamedPipeA( name, PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED, PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE, 1, 4096, 4096, 0, NULL );
    client = CreateFileA( name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL );
    CHECK( server != INVALID_HANDLE_VALUE && client != INVALID_HANDLE_VALUE, 0, 0 );
    CHECK( !ConnectNamedPipe( server, &ov ) && GetLastError() == ERROR_PIPE_CONNECTED, 0, 0 );
    CHECK( !ReadFile( server, in, sizeof(in), NULL, &ov ) && GetLastError() == ERROR_IO_PENDING, 0, 0 );
    if (rnd( 2 ))
    {
        CHECK( WriteFile( client, "hello", 5, &count, NULL ) && count == 5, count, 0 );
        CHECK( GetOverlappedResult( server, &ov, &count, TRUE ) && count == 5 && !memcmp( in, "hello", 5 ), count, 0 );
    }
    else if (rnd( 2 ))
    {
        CHECK( CancelIoEx( server, &ov ), 0, 0 );
        CHECK( !GetOverlappedResult( server, &ov, &count, TRUE ) && GetLastError() == ERROR_OPERATION_ABORTED, count, 0 );
    }
    else
    {
        CloseHandle( client );
        client = 0;
        CHECK( !GetOverlappedResult( server, &ov, &count, TRUE ) && GetLastError() == ERROR_BROKEN_PIPE, count, 0 );
    }
    if (client) CloseHandle( client );
    CloseHandle( server );
    CloseHandle( ov.hEvent );
}

static void op_sock( void )
{
    SOCKET listener = socket( AF_INET, SOCK_STREAM, 0 ), a = WSASocketW( AF_INET, SOCK_STREAM, 0, NULL, 0, WSA_FLAG_OVERLAPPED ), b;
    struct sockaddr_in addr = { .sin_family = AF_INET };
    WSAOVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    static char out[70000];
    char in[1000];
    WSABUF buf = { sizeof(in), in };
    DWORD count = 0, flags = 0;
    int len = sizeof(addr), total = 0, ret;

    addr.sin_addr.s_addr = htonl( INADDR_LOOPBACK );
    CHECK( !bind( listener, (struct sockaddr *)&addr, len ) && !listen( listener, 1 ) && !getsockname( listener, (struct sockaddr *)&addr, &len ), 0, 0 );
    CHECK( !connect( a, (struct sockaddr *)&addr, sizeof(addr) ), ntohs( addr.sin_port ), 0 );
    b = accept( listener, NULL, NULL );
    CHECK( b != INVALID_SOCKET, 0, 0 );
    CHECK( WSARecv( a, &buf, 1, NULL, &flags, &ov, NULL ) == SOCKET_ERROR && WSAGetLastError() == WSA_IO_PENDING, 0, 0 );
    switch (rnd( 3 ))
    {
    case 0:
        CHECK( send( b, "hi", 2, 0 ) == 2, 0, 0 );
        CHECK( WSAGetOverlappedResult( a, &ov, &count, TRUE, &flags ) && count == 2, count, 0 );
        CHECK( send( b, out, 30000, 0 ) == 30000, 0, 0 );
        shutdown( b, SD_SEND );
        while ((ret = recv( a, in, sizeof(in), 0 )) > 0) total += ret;
        CHECK( total == 30000 && !ret, total, ret );
        break;
    case 1:
        CHECK( CancelIoEx( (HANDLE)a, (OVERLAPPED *)&ov ), 0, 0 );
        CHECK( !WSAGetOverlappedResult( a, &ov, &count, TRUE, &flags ) && WSAGetLastError() == WSA_OPERATION_ABORTED, count, 0 );
        break;
    case 2:
        closesocket( a );
        a = INVALID_SOCKET;
        CHECK( WaitForSingleObject( ov.hEvent, 10000 ) == WAIT_OBJECT_0, 0, 0 );
        break;
    }
    if (a != INVALID_SOCKET) closesocket( a );
    closesocket( b );
    closesocket( listener );
    CloseHandle( ov.hEvent );
}

static DWORD WINAPI short_thread( void *arg )
{
    static __thread int tls;
    void *mem = malloc( 100 );
    DWORD index = FlsAlloc( NULL );
    FlsSetValue( index, mem );
    if (++tls != 1 || FlsGetValue( index ) != mem) return 0;
    FlsFree( index );
    free( mem );
    return (DWORD)(ULONG_PTR)arg;
}

static void op_thread( void )
{
    HANDLE threads[3];
    DWORD code;

    for (int i = 0; i < 3; i++) threads[i] = CreateThread( NULL, rnd( 2 ) * 0x100000, short_thread, (void *)(ULONG_PTR)(i + 5), 0, NULL );
    CHECK( WaitForMultipleObjects( 3, threads, TRUE, 20000 ) == WAIT_OBJECT_0, 0, 0 );
    for (int i = 0; i < 3; i++)
    {
        CHECK( GetExitCodeThread( threads[i], &code ) && code == i + 5, code, i );
        CloseHandle( threads[i] );
    }
}

static DWORD WINAPI spinner( void *arg )
{
    for (;;) InterlockedIncrement( (LONG *)arg );
    return 0;
}

static void op_kill( void )
{
    volatile LONG count = 0;
    HANDLE thread = CreateThread( NULL, 0, spinner, (void *)&count, 0, NULL );
    DWORD code;

    while (!count) Sleep( 0 );  /* before that it may hold the loader lock, which it would never give back */
    CHECK( TerminateThread( thread, 77 ), 0, 0 );
    CHECK( WaitForSingleObject( thread, 20000 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( GetExitCodeThread( thread, &code ) && code == 77, code, 0 );
    CloseHandle( thread );
}

static void op_suspend( void )
{
    CONTEXT ctx = { .ContextFlags = CONTEXT_CONTROL | CONTEXT_INTEGER };
    DWORD prev = SuspendThread( spin_thread );

    CHECK( prev != ~0u, prev, 0 );
    CHECK( GetThreadContext( spin_thread, &ctx ), 0, 0 );
#ifdef _WIN64
    CHECK( ctx.Rip, 0, 0 );
#else
    CHECK( ctx.Eip, 0, 0 );
#endif
    CHECK( ResumeThread( spin_thread ) != ~0u, 0, 0 );
}

static void CALLBACK apc( ULONG_PTR arg ) { ((struct state *)arg)->apcs++; }
static void CALLBACK timer_apc( void *arg, DWORD low, DWORD high ) { ((struct state *)arg)->apcs++; }

static void op_apc( void )
{
    HANDLE timer = CreateWaitableTimerW( NULL, FALSE, NULL );
    LARGE_INTEGER due = { .QuadPart = -10000 };

    self->apcs = 0;
    for (int i = 0; i < 5; i++) QueueUserAPC( apc, GetCurrentThread(), (ULONG_PTR)self );
    CHECK( SleepEx( 1000, TRUE ) == WAIT_IO_COMPLETION && self->apcs == 5, self->apcs, 0 );
    CHECK( SetWaitableTimer( timer, &due, 0, timer_apc, self, FALSE ), 0, 0 );
    CHECK( SleepEx( 5000, TRUE ) == WAIT_IO_COMPLETION && self->apcs == 6, self->apcs, 0 );
    CHECK( SetWaitableTimer( timer, &due, 0, NULL, NULL, FALSE ), 0, 0 );
    CHECK( WaitForSingleObject( timer, 5000 ) == WAIT_OBJECT_0, 0, 0 );
    due.QuadPart = -100000000;
    CHECK( SetWaitableTimer( timer, &due, 0, timer_apc, self, FALSE ) && CancelWaitableTimer( timer ), 0, 0 );
    CHECK( !SleepEx( 0, TRUE ) && self->apcs == 6, self->apcs, 0 );
    CloseHandle( timer );
}

static void CALLBACK timer_cb( void *arg, BOOLEAN fired ) { InterlockedIncrement( arg ); }
static void CALLBACK work_cb( TP_CALLBACK_INSTANCE *instance, void *arg, TP_WORK *work ) { InterlockedIncrement( arg ); }

static void op_pool( void )
{
    LONG count = 0, ticks = 0;
    TP_WORK *work = CreateThreadpoolWork( work_cb, &count, NULL );
    HANDLE timer = 0;

    for (int i = 0; i < 20; i++) SubmitThreadpoolWork( work );
    CHECK( CreateTimerQueueTimer( &timer, NULL, timer_cb, &ticks, 0, 1, 0 ), 0, 0 );
    WaitForThreadpoolWorkCallbacks( work, FALSE );
    CHECK( count == 20, count, 0 );
    CloseThreadpoolWork( work );
    if (rnd( 2 )) Sleep( 3 );
    CHECK( DeleteTimerQueueTimer( NULL, timer, INVALID_HANDLE_VALUE ), 0, 0 );
    ticks = -1;
    if (rnd( 4 ) == 0) Sleep( 2 );
    CHECK( ticks == -1, ticks, 0 );
}

static void op_lock( void )
{
    EnterCriticalSection( &shared_cs );
    cs_a++;
    if (!rnd( 50 )) SwitchToThread();
    CHECK( cs_a == ++cs_b, cs_a, cs_b );
    LeaveCriticalSection( &shared_cs );

    if (rnd( 4 ))
    {
        AcquireSRWLockShared( &shared_srw );
        CHECK( srw_a == srw_b, srw_a, srw_b );
        ReleaseSRWLockShared( &shared_srw );
    }
    else
    {
        AcquireSRWLockExclusive( &shared_srw );
        srw_a++;
        cv_value++;
        srw_b++;
        ReleaseSRWLockExclusive( &shared_srw );
        if (rnd( 2 )) WakeConditionVariable( &shared_cv );
        else WakeAllConditionVariable( &shared_cv );
    }
}

static void op_cv( void )
{
    LONG old;

    AcquireSRWLockExclusive( &shared_srw );
    old = cv_value;
    while (cv_value == old && SleepConditionVariableSRW( &shared_cv, &shared_srw, 5, 0 )) ;
    CHECK( srw_a == srw_b, srw_a, srw_b );
    ReleaseSRWLockExclusive( &shared_srw );
}

static void op_address( void )
{
    LONG old = address_value;

    WaitOnAddress( &address_value, &old, sizeof(old), rnd( 3 ));
    InterlockedIncrement( &address_value );
    if (rnd( 2 )) WakeByAddressAll( &address_value );
    else WakeByAddressSingle( &address_value );
}

static void op_mutex( void )
{
    HANDLE both[2] = { shared_mutex, shared_sem }, event = CreateEventW( NULL, rnd( 2 ), TRUE, NULL ), dup = 0;
    DWORD ret = WaitForMultipleObjects( 2, both, TRUE, 20000 );

    CHECK( ret == WAIT_OBJECT_0, ret, 0 );
    CHECK( InterlockedIncrement( &sem_inside ) <= 2, sem_inside, 0 );
    mutex_a++;
    CHECK( mutex_a == ++mutex_b, mutex_a, mutex_b );
    InterlockedDecrement( &sem_inside );
    CHECK( ReleaseSemaphore( shared_sem, 1, NULL ) && ReleaseMutex( shared_mutex ), 0, 0 );
    CHECK( DuplicateHandle( GetCurrentProcess(), event, GetCurrentProcess(), &dup, 0, FALSE, DUPLICATE_SAME_ACCESS ), 0, 0 );
    CHECK( WaitForSingleObject( dup, 0 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( ResetEvent( event ) && WaitForSingleObject( dup, 0 ) == WAIT_TIMEOUT, 0, 0 );
    CHECK( SignalObjectAndWait( event, dup, 0, FALSE ) == WAIT_OBJECT_0, 0, 0 );
    CloseHandle( dup );
    CloseHandle( event );
}

static void op_heap( void )
{
    HANDLE heap = rnd( 2 ) ? GetProcessHeap() : HeapCreate( 0, 0, 0 );
    BYTE *mem[24];
    SIZE_T size[24];

    for (int i = 0; i < 24; i++)
    {
        size[i] = rnd( 8 ) ? 1 + rnd( 600 ) : 1 + rnd( 900000 );
        mem[i] = HeapAlloc( heap, 0, size[i] );
        CHECK( mem[i], size[i], i );
        memset( mem[i], i, size[i] < 2000 ? size[i] : 2000 );
    }
    for (int k = 0; k < 30; k++)
    {
        int i = rnd( 24 );
        SIZE_T old = size[i];
        size[i] = rnd( 8 ) ? 1 + rnd( 600 ) : 1 + rnd( 900000 );
        mem[i] = HeapReAlloc( heap, 0, mem[i], size[i] );
        old = old < size[i] ? old : size[i];
        if (old > 2000) old = 2000;
        CHECK( mem[i] && mem[i][0] == i && mem[i][old - 1] == i, size[i], i );
        memset( mem[i], i, size[i] < 2000 ? size[i] : 2000 );
    }
    if (rnd( 4 ) == 0 && heap != GetProcessHeap()) CHECK( HeapValidate( heap, 0, NULL ), 0, 0 );
    for (int i = 0; i < 24; i++) CHECK( mem[i][0] == i && HeapFree( heap, 0, mem[i] ), i, 0 );
    if (heap != GetProcessHeap()) CHECK( HeapDestroy( heap ), 0, 0 );
}

static void op_dll( void )
{
    static const char *const names[] = { "version.dll", "winmm.dll", "dbghelp.dll", "wininet.dll", "setupapi.dll", "propsys.dll", "iphlpapi.dll" };
    static const char *const procs[] = { "VerQueryValueA", "timeGetTime", "StackWalk64", "InternetOpenA", "SetupDiGetClassDevsA", "PropVariantToBoolean", "GetAdaptersInfo" };
    int i = rnd( ARRAYSIZE(names) );
    HMODULE module = LoadLibraryA( names[i] );

    CHECK( module && GetProcAddress( module, procs[i] ), i, 0 );
    CHECK( !GetProcAddress( module, "nope" ), i, 0 );
    CHECK( FreeLibrary( module ), i, 0 );
}

static void op_reg( void )
{
    char path[80];
    DWORD value = rnd( 1000 ), got = 0, size = sizeof(got), type;
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    HKEY key;

    sprintf( path, "Software\\sp-kernstorm\\%d", self->id );
    CHECK( !RegCreateKeyExA( HKEY_CURRENT_USER, path, 0, NULL, 0, KEY_ALL_ACCESS, NULL, &key, NULL ), 0, 0 );
    CHECK( !RegNotifyChangeKeyValue( key, FALSE, REG_NOTIFY_CHANGE_LAST_SET, event, TRUE ), 0, 0 );
    CHECK( !RegSetValueExA( key, "v", 0, REG_DWORD, (BYTE *)&value, 4 ), 0, 0 );
    CHECK( WaitForSingleObject( event, 10000 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( !RegQueryValueExA( key, "v", NULL, &type, (BYTE *)&got, &size ) && got == value, got, value );
    CHECK( !RegDeleteValueA( key, "v" ), 0, 0 );
    RegCloseKey( key );
    if (rnd( 2 )) CHECK( !RegDeleteKeyA( HKEY_CURRENT_USER, path ), 0, 0 );
    CloseHandle( event );
}

static LONG CALLBACK vectored( EXCEPTION_POINTERS *info )
{
    EXCEPTION_RECORD *rec = info->ExceptionRecord;
    DWORD old;

    if (rec->ExceptionCode == 0xe0001234) return EXCEPTION_CONTINUE_EXECUTION;
    if (!self || !self->guard) return EXCEPTION_CONTINUE_SEARCH;
    if (rec->ExceptionCode == EXCEPTION_ACCESS_VIOLATION && (char *)rec->ExceptionInformation[1] >= self->guard &&
        (char *)rec->ExceptionInformation[1] < self->guard + 0x1000)
    {
        self->faults++;
        VirtualProtect( self->guard, 0x1000, PAGE_READWRITE, &old );
        return EXCEPTION_CONTINUE_EXECUTION;
    }
    if (rec->ExceptionCode == STATUS_GUARD_PAGE_VIOLATION)
    {
        self->faults++;
        return EXCEPTION_CONTINUE_EXECUTION;
    }
    return EXCEPTION_CONTINUE_SEARCH;
}

static void op_fault( void )
{
    DWORD old;

    self->faults = 0;
    self->guard = VirtualAlloc( NULL, 0x1000, MEM_RESERVE | MEM_COMMIT, PAGE_NOACCESS );
    *(volatile char *)self->guard = 1;
    CHECK( self->faults == 1 && *self->guard == 1, self->faults, *self->guard );
    VirtualProtect( self->guard, 0x1000, PAGE_READWRITE | PAGE_GUARD, &old );
    *(volatile char *)self->guard = 2;
    CHECK( self->faults == 2 && *self->guard == 2, self->faults, *self->guard );
    VirtualProtect( self->guard, 0x1000, PAGE_READONLY, &old );
    *(volatile char *)self->guard = 3;
    CHECK( self->faults == 3 && *self->guard == 3, self->faults, *self->guard );
    RaiseException( 0xe0001234, 0, 0, NULL );
    VirtualFree( self->guard, 0, MEM_RELEASE );
    self->guard = NULL;
}

static void CALLBACK fiber( void *arg )
{
    for (;;)
    {
        ++*(int *)arg;
        SwitchToFiber( states[((int *)arg)[1]].main_fiber );
    }
}

static void op_fiber( void )
{
    int data[2] = { 0, self->id };
    void *f;

    self->main_fiber = ConvertThreadToFiber( NULL );
    f = CreateFiber( 0, fiber, data );
    CHECK( f, 0, 0 );
    for (int i = 0; i < 5; i++) SwitchToFiber( f );
    CHECK( data[0] == 5, data[0], 0 );
    DeleteFiber( f );
    ConvertFiberToThread();
}

static void op_clock( void )
{
    LARGE_INTEGER freq, a, b;
    ULONGLONG t = GetTickCount64();
    FILETIME f1, f2;

    QueryPerformanceFrequency( &freq );
    GetSystemTimePreciseAsFileTime( &f1 );
    QueryPerformanceCounter( &a );
    Sleep( 2 );
    QueryPerformanceCounter( &b );
    GetSystemTimePreciseAsFileTime( &f2 );
    CHECK( (b.QuadPart - a.QuadPart) * 1000000 / freq.QuadPart >= 1500, (b.QuadPart - a.QuadPart), 0 );
    CHECK( CompareFileTime( &f1, &f2 ) < 0, 0, 0 );
    CHECK( GetTickCount64() >= t, 0, 0 );
}

static void op_process( void )
{
    STARTUPINFOA si = { sizeof(si) };
    PROCESS_INFORMATION pi;
    char exe[MAX_PATH], cmd[MAX_PATH + 20];
    DWORD code = 0;

    if (rnd( 6 )) return;
    GetModuleFileNameA( NULL, exe, sizeof(exe) );
    sprintf( cmd, "\"%s\" child", exe );
    CHECK( CreateProcessA( exe, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi ), 0, 0 );
    CHECK( WaitForSingleObject( pi.hProcess, 25000 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( GetExitCodeProcess( pi.hProcess, &code ) && code == 55, code, 0 );
    CloseHandle( pi.hProcess );
    CloseHandle( pi.hThread );
}

/* --- what launchers, anti-cheat and engines ask the system about, while everything above goes on --- */

static void op_snapshot( void )
{
    HANDLE snap = CreateToolhelp32Snapshot( TH32CS_SNAPPROCESS | TH32CS_SNAPTHREAD | TH32CS_SNAPMODULE, 0 );
    PROCESSENTRY32 process = { sizeof(process) };
    THREADENTRY32 thread = { sizeof(thread) };
    MODULEENTRY32 module = { sizeof(module) };
    BOOL own_process = FALSE, own_thread = FALSE, own_module = FALSE;

    CHECK( snap != INVALID_HANDLE_VALUE, 0, 0 );
    if (snap == INVALID_HANDLE_VALUE) return;
    for (BOOL ok = Process32First( snap, &process ); ok; ok = Process32Next( snap, &process ))
        own_process |= process.th32ProcessID == GetCurrentProcessId();
    for (BOOL ok = Thread32First( snap, &thread ); ok; ok = Thread32Next( snap, &thread ))
        own_thread |= thread.th32ThreadID == GetCurrentThreadId() && thread.th32OwnerProcessID == GetCurrentProcessId();
    for (BOOL ok = Module32First( snap, &module ); ok; ok = Module32Next( snap, &module ))
        own_module |= module.hModule == GetModuleHandleW( NULL );
    CHECK( own_process && own_thread && own_module, own_process, own_thread * 2 + own_module );
    CloseHandle( snap );
}

static void op_query( void )
{
    MEMORY_BASIC_INFORMATION info;
    char *addr = NULL, *stack = (char *)&info;
    int count = 0, seen = 0;

    if (rnd( 4 )) return;
    while (VirtualQuery( addr, &info, sizeof(info) ) == sizeof(info))
    {
        CHECK( info.BaseAddress == addr && info.RegionSize, addr, info.RegionSize );
        if (info.BaseAddress != addr || !info.RegionSize || ++count > 200000) break;
        if (stack >= addr && stack < addr + info.RegionSize) seen = info.State == MEM_COMMIT && info.Protect == PAGE_READWRITE;
        addr += info.RegionSize;
        if (!addr) break;
    }
    CHECK( count > 20 && count <= 200000 && seen, count, seen );
}

static void op_handles( void )
{
    static LONG (WINAPI *query)( int, void *, ULONG, ULONG * );
    struct { ULONG_PTR count, reserved; struct { void *object; ULONG_PTR pid, handle; ULONG access; USHORT trace, type; ULONG attr, reserved; } h[1]; } *info = NULL;
    HANDLE event = CreateEventW( NULL, TRUE, FALSE, NULL );
    ULONG size = 0x10000, needed = 0;
    LONG status = -1;
    BOOL found = FALSE;

    if (!query) query = (void *)GetProcAddress( GetModuleHandleW( L"ntdll" ), "NtQuerySystemInformation" );
    for (int i = 0; i < 20; i++, size = max( size * 2, needed + 0x4000 ))
    {
        info = HeapAlloc( GetProcessHeap(), 0, size );
        if ((status = query( 64 /* SystemExtendedHandleInformation */, info, size, &needed )) != (LONG)0xc0000004) break;
        HeapFree( GetProcessHeap(), 0, info );
        info = NULL;
    }
    CHECK( !status && info, status, size );
    if (!status && info)
        for (ULONG_PTR i = 0; i < info->count; i++)
            found |= info->h[i].pid == GetCurrentProcessId() && info->h[i].handle == (ULONG_PTR)event;
    CHECK( found, info ? info->count : 0, event );
    HeapFree( GetProcessHeap(), 0, info );
    CloseHandle( event );
}

static BOOL start_child( const char *arg, DWORD flags, PROCESS_INFORMATION *pi )
{
    STARTUPINFOA si = { sizeof(si) };
    char exe[MAX_PATH], cmd[MAX_PATH + 20];
    BOOL ret;

    GetModuleFileNameA( NULL, exe, sizeof(exe) );
    sprintf( cmd, "\"%s\" %s", exe, arg );
    ret = CreateProcessA( exe, cmd, NULL, NULL, FALSE, flags, NULL, NULL, &si, pi );
    CHECK( ret, 0, 0 );
    return ret;
}

static void op_job( void )
{
    JOBOBJECT_BASIC_ACCOUNTING_INFORMATION info = {0};
    PROCESS_INFORMATION pi;
    DWORD code = 0;
    BOOL in = FALSE;
    HANDLE job;

    if (rnd( 6 ) || !start_child( "wait", rnd( 2 ) ? CREATE_SUSPENDED : 0, &pi )) return;
    job = CreateJobObjectW( NULL, NULL );
    CHECK( AssignProcessToJobObject( job, pi.hProcess ), 0, 0 );
    CHECK( IsProcessInJob( pi.hProcess, job, &in ) && in, in, 0 );
    CHECK( QueryInformationJobObject( job, JobObjectBasicAccountingInformation, &info, sizeof(info), NULL ) && info.ActiveProcesses == 1, info.ActiveProcesses, 0 );
    if (rnd( 2 )) Sleep( rnd( 20 ) );
    CHECK( TerminateJobObject( job, 77 ), 0, 0 );
    CHECK( WaitForSingleObject( pi.hProcess, 25000 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( GetExitCodeProcess( pi.hProcess, &code ) && code == 77, code, 0 );
    CloseHandle( pi.hProcess );
    CloseHandle( pi.hThread );
    CloseHandle( job );
}

static void op_remote( void )
{
    char out[3000], in[3000] = {0}, *mem;
    MEMORY_BASIC_INFORMATION info;
    PROCESS_INFORMATION pi;
    SIZE_T done = 0;
    DWORD old = 0, code = 0, suspended = rnd( 2 ) ? CREATE_SUSPENDED : 0;

    if (rnd( 6 ) || !start_child( "wait", suspended, &pi )) return;
    memset( out, 1 + rnd( 200 ), sizeof(out) );
    mem = VirtualAllocEx( pi.hProcess, NULL, 0x10000, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE );
    CHECK( mem, 0, 0 );
    CHECK( WriteProcessMemory( pi.hProcess, mem + 0xffe, out, sizeof(out), &done ) && done == sizeof(out), done, 0 );
    CHECK( VirtualProtectEx( pi.hProcess, mem, 0x10000, PAGE_READONLY, &old ) && old == PAGE_READWRITE, old, 0 );
    CHECK( ReadProcessMemory( pi.hProcess, mem + 0xffe, in, sizeof(in), &done ) && !memcmp( in, out, sizeof(in) ), done, in[0] );
    CHECK( VirtualFreeEx( pi.hProcess, mem, 0, MEM_RELEASE ), 0, 0 );
    CHECK( VirtualQueryEx( pi.hProcess, mem, &info, sizeof(info) ) && (info.State == MEM_FREE || !suspended), info.State, 0 );  /* a running one may use it again */
    CHECK( TerminateProcess( pi.hProcess, 78 ), 0, 0 );
    CHECK( WaitForSingleObject( pi.hProcess, 25000 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( GetExitCodeProcess( pi.hProcess, &code ) && code == 78, code, 0 );
    CloseHandle( pi.hProcess );
    CloseHandle( pi.hThread );
}

static void op_cancel( void )
{
    char name[80], buffer[64], byte = 7;
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    HANDLE server, client;
    DWORD count = 0;
    BOOL ret;

    sprintf( name, "\\\\.\\pipe\\cancel-%lu-%d-%ld", GetCurrentProcessId(), self->id, ++self->seq );
    server = CreateNamedPipeA( name, PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED, PIPE_TYPE_BYTE, 1, 4096, 4096, 0, NULL );
    client = CreateFileA( name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL );
    CHECK( server != INVALID_HANDLE_VALUE && client != INVALID_HANDLE_VALUE, 0, 0 );
    CHECK( !ReadFile( server, buffer, sizeof(buffer), NULL, &ov ) && GetLastError() == ERROR_IO_PENDING, 0, 0 );
    switch (rnd( 3 ))
    {
    case 0:
        CHECK( CancelIoEx( server, &ov ), 0, 0 );
        CHECK( !GetOverlappedResult( server, &ov, &count, TRUE ) && GetLastError() == ERROR_OPERATION_ABORTED, count, 0 );
        CHECK( !CancelIoEx( server, &ov ) && GetLastError() == ERROR_NOT_FOUND, 0, 0 );
        break;
    case 1:
        WriteFile( client, &byte, 1, &count, NULL );
        CancelIo( server );  /* may be too late */
        ret = GetOverlappedResult( server, &ov, &count, TRUE );
        CHECK( ret ? count == 1 && buffer[0] == 7 : GetLastError() == ERROR_OPERATION_ABORTED, ret, count );
        break;
    case 2:
        CloseHandle( client );
        client = 0;
        CHECK( !GetOverlappedResult( server, &ov, &count, TRUE ) && GetLastError() == ERROR_BROKEN_PIPE, count, 0 );
        break;
    }
    if (client) CloseHandle( client );
    CloseHandle( server );
    CloseHandle( ov.hEvent );
}

static void op_dirwatch( void )
{
    char path[MAX_PATH], sub[MAX_PATH], buffer[2048];
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    FILE_NOTIFY_INFORMATION *info = (void *)buffer;
    HANDLE dir, file;
    DWORD count = 0;

    sprintf( sub, "%s\\w%ld", self->dir, ++self->seq );
    CHECK( CreateDirectoryA( sub, NULL ), 0, 0 );
    dir = CreateFileA( sub, FILE_LIST_DIRECTORY, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL, OPEN_EXISTING,
                       FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED, NULL );
    CHECK( ReadDirectoryChangesW( dir, buffer, sizeof(buffer), FALSE, FILE_NOTIFY_CHANGE_FILE_NAME, NULL, &ov, NULL ), 0, 0 );
    if (rnd( 2 ))
    {
        sprintf( path, "%s\\new", sub );
        file = CreateFileA( path, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_FLAG_DELETE_ON_CLOSE, NULL );
        CHECK( file != INVALID_HANDLE_VALUE, 0, 0 );
        CHECK( WaitForSingleObject( ov.hEvent, 10000 ) == WAIT_OBJECT_0, 0, 0 );
        CHECK( GetOverlappedResult( dir, &ov, &count, FALSE ) && count && info->Action == FILE_ACTION_ADDED &&
               info->FileNameLength == 6 && !memcmp( info->FileName, L"new", 6 ), count, info->Action );
        CloseHandle( file );
    }
    else CHECK( CancelIoEx( dir, NULL ) && !GetOverlappedResult( dir, &ov, &count, TRUE ), count, 0 );
    CloseHandle( dir );
    CHECK( RemoveDirectoryA( sub ), 0, 0 );
    CloseHandle( ov.hEvent );
}

static void op_regnotify( void )
{
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    char name[80];
    DWORD value = 1;
    HKEY key;

    sprintf( name, "Software\\sp-kernstorm\\n%lu-%d", GetCurrentProcessId(), self->id );
    CHECK( !RegCreateKeyExA( HKEY_CURRENT_USER, name, 0, NULL, 0, KEY_ALL_ACCESS, NULL, &key, NULL ), 0, 0 );
    CHECK( !RegNotifyChangeKeyValue( key, FALSE, REG_NOTIFY_CHANGE_LAST_SET, event, TRUE ), 0, 0 );
    CHECK( WaitForSingleObject( event, 0 ) == WAIT_TIMEOUT, 0, 0 );
    CHECK( !RegSetValueExA( key, "v", 0, REG_DWORD, (BYTE *)&value, sizeof(value) ), 0, 0 );
    CHECK( WaitForSingleObject( event, 10000 ) == WAIT_OBJECT_0, 0, 0 );
    RegCloseKey( key );
    CHECK( !RegDeleteKeyA( HKEY_CURRENT_USER, name ), 0, 0 );
    CloseHandle( event );
}

static void WINAPI fls_gone( void *arg ) { InterlockedIncrement( arg ); }
static DWORD WINAPI fls_thread( void *arg )
{
    DWORD *index = arg;
    FlsSetValue( index[0], &index[1] );
    return FlsGetValue( index[0] ) == &index[1];
}

static void op_tls( void )
{
    DWORD tls = TlsAlloc(), code = 0, fls[2] = { FlsAlloc( fls_gone ), 0 };
    HANDLE thread;

    CHECK( tls != TLS_OUT_OF_INDEXES && !TlsGetValue( tls ), tls, 0 );
    CHECK( TlsSetValue( tls, &tls ) && TlsGetValue( tls ) == &tls, tls, 0 );
    CHECK( TlsFree( tls ), tls, 0 );
    CHECK( fls[0] != FLS_OUT_OF_INDEXES && !FlsGetValue( fls[0] ), fls[0], 0 );
    thread = CreateThread( NULL, 0, fls_thread, fls, 0, NULL );
    CHECK( WaitForSingleObject( thread, 25000 ) == WAIT_OBJECT_0 && GetExitCodeThread( thread, &code ) && code == 1, code, 0 );
    CHECK( fls[1] == 1, fls[1], 0 );
    CloseHandle( thread );
    FlsSetValue( fls[0], &fls[1] );
    CHECK( FlsFree( fls[0] ) && fls[1] == 2, fls[1], 0 );
}

struct meet { SYNCHRONIZATION_BARRIER barrier; INIT_ONCE once; LONG last, inits, wrong; };
static BOOL CALLBACK init_once( INIT_ONCE *once, void *arg, void **context )
{
    if (((struct meet *)arg)->inits++) return FALSE;
    SwitchToThread();
    *context = arg;
    return TRUE;
}
static DWORD WINAPI meet_thread( void *arg )
{
    struct meet *m = arg;
    void *context = NULL;

    if (EnterSynchronizationBarrier( &m->barrier, 0 )) InterlockedIncrement( &m->last );
    if (!InitOnceExecuteOnce( &m->once, init_once, m, &context ) || context != m) InterlockedIncrement( &m->wrong );
    if (EnterSynchronizationBarrier( &m->barrier, SYNCHRONIZATION_BARRIER_FLAGS_BLOCK_ONLY )) InterlockedIncrement( &m->last );
    return 0;
}

static void op_meet( void )
{
    struct meet m = { .once = INIT_ONCE_STATIC_INIT };
    HANDLE threads[3];

    CHECK( InitializeSynchronizationBarrier( &m.barrier, 4, rnd( 2 ) ? -1 : 100 ), 0, 0 );
    for (int i = 0; i < 3; i++) threads[i] = CreateThread( NULL, 0, meet_thread, &m, 0, NULL );
    meet_thread( &m );
    CHECK( WaitForMultipleObjects( 3, threads, TRUE, 25000 ) == WAIT_OBJECT_0, 0, 0 );
    CHECK( m.last == 2 && m.inits == 1 && !m.wrong, m.last, m.inits * 100 + m.wrong );
    DeleteSynchronizationBarrier( &m.barrier );
    for (int i = 0; i < 3; i++) CloseHandle( threads[i] );
}

static LONG named_a[3], named_b[3];
static void op_named( void )
{
    int n = rnd( 3 );
    WCHAR name[40];
    HANDLE mutex, again;

    swprintf( name, ARRAYSIZE(name), L"Local\\kernstorm-%lu-%d", GetCurrentProcessId(), n );
    mutex = CreateMutexW( NULL, FALSE, name );
    CHECK( mutex && WaitForSingleObject( mutex, 25000 ) == WAIT_OBJECT_0, n, 0 );
    named_a[n]++;
    again = OpenMutexW( SYNCHRONIZE, FALSE, name );
    CHECK( again && WaitForSingleObject( again, 0 ) == WAIT_OBJECT_0 && ReleaseMutex( mutex ), n, 0 );
    CHECK( named_a[n] == ++named_b[n], named_a[n], named_b[n] );
    CHECK( ReleaseMutex( again ), 0, 0 );
    CHECK( CloseHandle( again ) && CloseHandle( mutex ), 0, 0 );
}

static void CALLBACK tpwait_cb( TP_CALLBACK_INSTANCE *instance, void *arg, TP_WAIT *wait, TP_WAIT_RESULT result ) { InterlockedIncrement( arg ); }
static void CALLBACK tptimer_cb( TP_CALLBACK_INSTANCE *instance, void *arg, TP_TIMER *timer ) { InterlockedIncrement( arg ); }

static void op_tpwait( void )
{
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    LONG waits = 0, ticks = 0;
    TP_WAIT *wait = CreateThreadpoolWait( tpwait_cb, &waits, NULL );
    TP_TIMER *timer = CreateThreadpoolTimer( tptimer_cb, &ticks, NULL );
    ULARGE_INTEGER due = { .QuadPart = -(LONGLONG)rnd( 30000 ) };
    FILETIME ft = { due.LowPart, due.HighPart };
    DWORD start = GetTickCount();

    SetThreadpoolWait( wait, event, NULL );
    SetThreadpoolTimer( timer, &ft, rnd( 2 ), 0 );
    SetEvent( event );
    while (!waits && GetTickCount() - start < 25000) Sleep( 0 );
    CHECK( waits == 1, waits, 0 );
    if (rnd( 2 )) while (!ticks && GetTickCount() - start < 25000) Sleep( 1 );
    SetThreadpoolWait( wait, NULL, NULL );
    WaitForThreadpoolWaitCallbacks( wait, TRUE );
    SetThreadpoolTimer( timer, NULL, 0, 0 );
    WaitForThreadpoolTimerCallbacks( timer, TRUE );
    CloseThreadpoolWait( wait );
    CloseThreadpoolTimer( timer );
    ticks = waits = -1;
    if (!rnd( 4 )) Sleep( 2 );
    CHECK( ticks == -1 && waits == -1, ticks, waits );
    CloseHandle( event );
}

static DWORD WINAPI pong( void *arg )
{
    HANDLE *events = arg;
    for (int i = 0; i < 50; i++)
    {
        if (i ? SignalObjectAndWait( events[1], events[0], 25000, FALSE ) : WaitForSingleObject( events[0], 25000 )) return 1;
        events[2] = (HANDLE)((ULONG_PTR)events[2] + 1);
    }
    SetEvent( events[1] );
    return 0;
}

static void op_pingpong( void )
{
    HANDLE events[3] = { CreateEventW( NULL, FALSE, FALSE, NULL ), CreateEventW( NULL, FALSE, FALSE, NULL ), 0 };
    HANDLE thread = CreateThread( NULL, 0, pong, events, 0, NULL );
    DWORD code = 1;

    for (int i = 0; i < 50; i++)
    {
        DWORD ret = SignalObjectAndWait( events[0], events[1], 25000, FALSE );
        CHECK( !ret && (ULONG_PTR)events[2] == i + 1, ret, events[2] );
        if (ret) break;
    }
    CHECK( !WaitForSingleObject( thread, 25000 ) && GetExitCodeThread( thread, &code ) && !code, code, 0 );
    CloseHandle( thread );
    CloseHandle( events[0] );
    CloseHandle( events[1] );
}

static void op_heaps( void )
{
    HANDLE heap = HeapCreate( rnd( 2 ) ? HEAP_NO_SERIALIZE : 0, 0, 0 );
    BYTE *blocks[60];
    DWORD sizes[60];

    CHECK( heap, 0, 0 );
    if (!heap) return;
    for (int i = 0; i < 60; i++)
    {
        sizes[i] = rnd( 5 ) ? rnd( 3000 ) + 1 : rnd( 800000 ) + 1;
        blocks[i] = HeapAlloc( heap, HEAP_ZERO_MEMORY, sizes[i] );
        CHECK( blocks[i] && !blocks[i][0] && !blocks[i][sizes[i] - 1], sizes[i], 0 );
        if (blocks[i]) memset( blocks[i], i + 1, sizes[i] );
        if (i && !rnd( 3 )) { int k = rnd( i ); if (blocks[k]) { CHECK( HeapFree( heap, 0, blocks[k] ), k, 0 ); blocks[k] = NULL; } }
    }
    for (int i = 0; i < 60; i++)
        if (blocks[i]) CHECK( blocks[i][0] == i + 1 && blocks[i][sizes[i] - 1] == i + 1 && HeapSize( heap, 0, blocks[i] ) == sizes[i], i, sizes[i] );
    CHECK( HeapValidate( heap, 0, NULL ), 0, 0 );
    CHECK( HeapDestroy( heap ), 0, 0 );
}

static void op_mapfile( void )
{
    char path[MAX_PATH], moved[MAX_PATH], buffer[0x1000];
    HANDLE file = temp_file( path, 0 ), section;
    DWORD size = 0x10000 * (1 + rnd( 8 )) + rnd( 5000 ), offset = rnd( size - sizeof(buffer) ), count = 0, high = 0;
    char *view;

    section = CreateFileMappingW( file, NULL, PAGE_READWRITE, 0, size, NULL );
    CHECK( section && GetFileSize( file, &high ) == size, size, high );
    view = MapViewOfFile( section, FILE_MAP_WRITE, 0, 0, 0 );
    CHECK( view && !view[offset], offset, 0 );
    memset( view + offset, 0x5a, sizeof(buffer) );
    SetFilePointer( file, offset, NULL, FILE_BEGIN );
    CHECK( ReadFile( file, buffer, sizeof(buffer), &count, NULL ) && count == sizeof(buffer) && !memcmp( buffer, view + offset, sizeof(buffer) ), offset, buffer[0] );
    memset( buffer, 0x33, sizeof(buffer) );
    SetFilePointer( file, offset, NULL, FILE_BEGIN );
    CHECK( WriteFile( file, buffer, sizeof(buffer), &count, NULL ) && view[offset] == 0x33 && view[offset + 0xfff] == 0x33, offset, view[offset] );
    CHECK( SetFilePointer( file, 0, NULL, FILE_BEGIN ) == 0 && !SetEndOfFile( file ) && GetLastError() == ERROR_USER_MAPPED_FILE, 0, 0 );
    CHECK( FlushViewOfFile( view, 0 ) && UnmapViewOfFile( view ), 0, 0 );
    CloseHandle( section );
    sprintf( moved, "%s.moved", path );
    CHECK( MoveFileExA( path, moved, MOVEFILE_REPLACE_EXISTING ), 0, 0 );
    CHECK( DeleteFileA( moved ), 0, 0 );
    CloseHandle( file );
    CHECK( GetFileAttributesA( moved ) == INVALID_FILE_ATTRIBUTES, 0, 0 );
}

static void op_image( void )
{
    static const char *names[] = { "ntdll.dll", "kernel32.dll", "user32.dll", "shell32.dll" };
    const char *name = names[rnd( ARRAYSIZE(names) )];
    char path[MAX_PATH];
    HANDLE file, section;
    BYTE *view;
    HMODULE module;

    GetSystemDirectoryA( path, sizeof(path) - 20 );
    sprintf( path + strlen( path ), "\\%s", name );
    file = CreateFileA( path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE, NULL, OPEN_EXISTING, 0, NULL );
    section = CreateFileMappingW( file, NULL, PAGE_READONLY | SEC_IMAGE, 0, 0, NULL );
    view = MapViewOfFile( section, FILE_MAP_READ, 0, 0, 0 );
    CHECK( view && view[0] == 'M' && *(DWORD *)(view + *(DWORD *)(view + 0x3c)) == IMAGE_NT_SIGNATURE, view, 0 );
    UnmapViewOfFile( view );
    CloseHandle( section );
    CloseHandle( file );
    module = LoadLibraryExA( path, NULL, LOAD_LIBRARY_AS_DATAFILE );
    CHECK( module && FindResourceA( module, MAKEINTRESOURCEA(1), (LPCSTR)RT_VERSION ), module, 0 );
    CHECK( FreeLibrary( module ), 0, 0 );
}

static void op_env( void )
{
    char name[40], value[60], got[60] = "", *all;
    BOOL found = FALSE;

    sprintf( name, "STORM%d", self->id );
    sprintf( value, "%ld-%u", ++self->seq, rnd( 1000000 ) );
    CHECK( SetEnvironmentVariableA( name, value ), 0, 0 );
    CHECK( GetEnvironmentVariableA( name, got, sizeof(got) ) == strlen( value ) && !strcmp( got, value ), strlen( got ), 0 );
    all = GetEnvironmentStringsA();
    for (char *p = all; *p; p += strlen( p ) + 1)
        found |= !strncmp( p, name, strlen( name ) ) && p[strlen( name )] == '=' && !strcmp( p + strlen( name ) + 1, value );
    CHECK( found, self->id, 0 );
    FreeEnvironmentStringsA( all );
    CHECK( SetEnvironmentVariableA( name, NULL ) && !GetEnvironmentVariableA( name, got, sizeof(got) ), 0, 0 );
}

static void op_dup( void )
{
    HANDLE event = CreateEventW( NULL, TRUE, FALSE, NULL ), dups[30];

    for (int i = 0; i < 30; i++)
        CHECK( DuplicateHandle( GetCurrentProcess(), i ? dups[i - 1] : event, GetCurrentProcess(), &dups[i], 0, FALSE,
                                DUPLICATE_SAME_ACCESS | (i % 3 ? 0 : DUPLICATE_CLOSE_SOURCE) ) && dups[i], i, dups[i] );
    CHECK( SetEvent( dups[29] ), 0, 0 );
    CHECK( WaitForSingleObject( dups[28], 0 ) == WAIT_OBJECT_0, 0, 0 );
    for (int i = 0; i < 30; i++) if (i == 29 || (i + 1) % 3) CHECK( CloseHandle( dups[i] ), i, dups[i] );
}

static const struct { const char *name; void (*func)( void ); } ops[] =
{
    { "valloc", op_valloc }, { "map", op_map }, { "file", op_file }, { "iocp", op_iocp }, { "pipe", op_pipe },
    { "sock", op_sock }, { "thread", op_thread }, { "kill", op_kill }, { "suspend", op_suspend }, { "apc", op_apc },
    { "pool", op_pool }, { "lock", op_lock }, { "cv", op_cv }, { "address", op_address }, { "mutex", op_mutex },
    { "heap", op_heap }, { "dll", op_dll }, { "reg", op_reg }, { "fault", op_fault }, { "fiber", op_fiber },
    { "clock", op_clock }, { "process", op_process }, { "snapshot", op_snapshot }, { "query", op_query },
    { "handles", op_handles }, { "job", op_job }, { "remote", op_remote }, { "cancel", op_cancel },
    { "dirwatch", op_dirwatch }, { "regnotify", op_regnotify }, { "tls", op_tls }, { "meet", op_meet },
    { "named", op_named }, { "tpwait", op_tpwait }, { "pingpong", op_pingpong }, { "heaps", op_heaps },
    { "mapfile", op_mapfile }, { "image", op_image }, { "env", op_env }, { "dup", op_dup },
};
static int used_ops[ARRAYSIZE(ops)], used_count;

static const char *op_name( int op ) { return op >= 0 ? ops[op].name : "done"; }

static DWORD WINAPI worker( void *arg )
{
    self = arg;
    while (!stop)
    {
        LARGE_INTEGER begin, end;

        self->op = used_ops[rnd( used_count )];
        QueryPerformanceCounter( &begin );
        ops[self->op].func();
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

int main( int argc, char **argv )
{
    int seconds = argc > 1 ? atoi( argv[1] ) : 30, threads = argc > 2 ? atoi( argv[2] ) : 8;
    unsigned int seed = argc > 3 ? atoi( argv[3] ) : GetTickCount();
    LONG last[MAX_THREADS] = {0}, total = 0;
    DWORD start = GetTickCount(), since[MAX_THREADS];
    HANDLE handles[MAX_THREADS];
    char temp[MAX_PATH - 40];
    LARGE_INTEGER freq;
    WSADATA wsa;

    if (argc > 1 && !strcmp( argv[1], "child" )) return 55;
    if (argc > 1 && !strcmp( argv[1], "wait" )) Sleep( 60000 );
    setvbuf( stdout, NULL, _IONBF, 0 );
    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    for (int i = 0; i < ARRAYSIZE(ops); i++)
    {
        const char *pos = argc > 4 ? strstr( argv[4], ops[i].name ) : NULL;
        if (argc <= 4 || (pos && (pos == argv[4] || pos[-1] == ',') && strchr( ",", pos[strlen( ops[i].name )] )))
            used_ops[used_count++] = i;
    }
    if (!used_count) return 2;
    if (threads > MAX_THREADS) threads = MAX_THREADS;
    WSAStartup( MAKEWORD( 2, 2 ), &wsa );
    InitializeCriticalSection( &print_cs );
    InitializeCriticalSectionAndSpinCount( &shared_cs, 100 );
    shared_mutex = CreateMutexW( NULL, FALSE, NULL );
    shared_sem = CreateSemaphoreW( NULL, 2, 2, NULL );
    spin_thread = CreateThread( NULL, 0, spinner, (void *)&spin_count, 0, NULL );
    SetThreadPriority( spin_thread, THREAD_PRIORITY_IDLE );
    AddVectoredExceptionHandler( TRUE, vectored );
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
                    printf( "  thread %d: %s, %lu ms\n", j, op_name( states[j].op ), GetTickCount() - since[j] );
                TerminateProcess( GetCurrentProcess(), 1 );
            }
        }
        if (!running) break;
    }
    for (int i = 0; i < ARRAYSIZE(ops); i++) total += op_count[i];
    printf( "%s, %ld calls, %ld wrong, seed %u; count, average us, longest ms:\n", problems ? "BAD" : "ok", total, problems, seed );
    QueryPerformanceFrequency( &freq );
    for (int i = 0; i < ARRAYSIZE(ops); i++)
        if (op_count[i]) printf( "  %-14s %6ld %8.0f %8.1f\n", ops[i].name, op_count[i], op_time[i] * 1e6 / freq.QuadPart / op_count[i],
                                 op_max[i] * 1e3 / freq.QuadPart );
    TerminateProcess( GetCurrentProcess(), problems ? 3 : 0 );
}
