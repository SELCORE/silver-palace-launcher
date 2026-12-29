/* sp-procstorm: programs that work together, as a game with its browser, its anti-cheat, its crash reporter and its
 * launcher do. Every action starts one or two copies of this program, talks to them (pipes, shared memory, messages,
 * windows inside each other's windows, dumps) and often kills them in the middle of it. Whoever is left over has to be told
 * (sp-storm.h).
 *
 * sp-procstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. Exit code 0 = fine, 1 = hung,
 * 2 = no such action, 3 = wrong results (listed), anything else = crashed. Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-procstorm.exe sp-procstorm.c -ldbghelp -luser32
 */
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <dbghelp.h>
#include "sp-storm.h"

#define WAIT_MS 20000

struct shared
{
    volatile LONG turn, sum, stop;
    HWND window, inner;
    DWORD address_ok;
    void *address;
    BYTE data[60000];
};

struct child
{
    PROCESS_INFORMATION info;
    HANDLE section, ping, pong, mutex;
    struct shared *mem;
};

static HANDLE inherit( HANDLE handle )
{
    SetHandleInformation( handle, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT );
    return handle;
}

/* starts this program again as "child <mode>", with a piece of memory, two events and a mutex in common */
static BOOL start_child( struct child *child, const char *mode, HWND window, HANDLE out, DWORD flags )
{
    char path[MAX_PATH], line[MAX_PATH + 200];
    STARTUPINFOA si = { sizeof(si) };
    BOOL ret;

    memset( child, 0, sizeof(*child) );
    child->section = inherit( CreateFileMappingW( INVALID_HANDLE_VALUE, NULL, PAGE_READWRITE, 0, sizeof(struct shared), NULL ));
    child->ping = inherit( CreateEventW( NULL, FALSE, FALSE, NULL ));
    child->pong = inherit( CreateEventW( NULL, FALSE, FALSE, NULL ));
    child->mutex = inherit( CreateMutexW( NULL, FALSE, NULL ));
    child->mem = MapViewOfFile( child->section, FILE_MAP_WRITE, 0, 0, 0 );
    if (out)
    {
        si.dwFlags = STARTF_USESTDHANDLES;
        si.hStdOutput = si.hStdError = out;
    }
    GetModuleFileNameA( NULL, path, MAX_PATH );
    sprintf( line, "\"%s\" child %s %lu %lu %lu %lu %lu", path, mode, HandleToULong( child->section ), HandleToULong( child->ping ),
             HandleToULong( child->pong ), HandleToULong( child->mutex ), HandleToULong( window ) );
    ret = CreateProcessA( path, line, NULL, NULL, TRUE, flags, NULL, NULL, &si, &child->info );
    CHECK( ret, 0, 0 );
    return ret;
}

static void end_child( struct child *child, BOOL kill, DWORD want )
{
    DWORD code = 0;

    if (kill) TerminateProcess( child->info.hProcess, want );
    CHECK( WaitForSingleObject( child->info.hProcess, WAIT_MS ) == WAIT_OBJECT_0, kill, want );
    CHECK( GetExitCodeProcess( child->info.hProcess, &code ) && code == want, code, want );
    CHECK( !WaitForSingleObject( child->info.hThread, WAIT_MS ), 0, 0 );
    CloseHandle( child->info.hProcess );
    CloseHandle( child->info.hThread );
    UnmapViewOfFile( child->mem );
    CloseHandle( child->section );
    CloseHandle( child->ping );
    CloseHandle( child->pong );
    CloseHandle( child->mutex );
}

/* wait for a handle while windows of this thread get their messages */
static BOOL wait_pump( HANDLE handle, DWORD ms )
{
    DWORD start = GetTickCount(), res;
    MSG msg;

    for (;;)
    {
        DWORD gone = GetTickCount() - start;

        if (gone >= ms) return FALSE;
        res = MsgWaitForMultipleObjects( 1, &handle, FALSE, ms - gone, QS_ALLINPUT );
        if (res == WAIT_OBJECT_0) return TRUE;
        while (PeekMessageW( &msg, NULL, 0, 0, PM_REMOVE )) DispatchMessageW( &msg );
    }
}

/*** turns taken over shared memory and events, and a mutex whose owner is killed ***/
static void op_share( void )
{
    struct child child;
    int rounds = 1 + rnd( 200 );
    BOOL kill = rnd( 2 );
    DWORD res;

    if (!start_child( &child, "share", 0, 0, 0 )) return;
    for (int i = 1; i <= rounds; i++)
    {
        child.mem->turn = i;
        SetEvent( child.ping );
        if (WaitForSingleObject( child.pong, WAIT_MS )) { CHECK( FALSE, i, rounds ); break; }
        CHECK( child.mem->turn == -i, child.mem->turn, i );
    }
    /* it keeps the mutex now until it ends */
    CHECK( WaitForSingleObject( child.mutex, 0 ) == WAIT_TIMEOUT, 0, 0 );
    if (kill) TerminateProcess( child.info.hProcess, 7 );
    else { child.mem->stop = 1; SetEvent( child.ping ); }
    res = WaitForSingleObject( child.mutex, WAIT_MS );
    CHECK( res == WAIT_ABANDONED, res, kill );
    ReleaseMutex( child.mutex );
    end_child( &child, FALSE, 7 );
}

/*** a pipe whose other end dies ***/
static void op_pipe( void )
{
    char name[80], buffer[4096];
    struct child child;
    HANDLE pipe, event = CreateEventW( NULL, TRUE, FALSE, NULL );
    OVERLAPPED ov = { 0 };
    DWORD size, total = 0, want = 1000 * (1 + rnd( 300 ));
    BOOL kill = rnd( 2 ), ret;

    sprintf( name, "\\\\.\\pipe\\procstorm-%lu-%d-%ld", GetCurrentProcessId(), self->id, self->count );
    pipe = CreateNamedPipeA( name, PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED, PIPE_TYPE_BYTE | PIPE_WAIT, 1, 4096, 4096, 0, NULL );
    CHECK( pipe != INVALID_HANDLE_VALUE, 0, 0 );
    if (!start_child( &child, "pipe", 0, 0, CREATE_SUSPENDED )) { CloseHandle( pipe ); return; }
    strcpy( (char *)child.mem->data, name );
    child.mem->sum = kill ? 0x7fffffff : want;
    ResumeThread( child.info.hThread );
    ov.hEvent = event;
    if (!ConnectNamedPipe( pipe, &ov ) && GetLastError() == ERROR_IO_PENDING)
        CHECK( GetOverlappedResultEx( pipe, &ov, &size, WAIT_MS, FALSE ), 0, 0 );
    for (;;)
    {
        ResetEvent( event );
        ret = ReadFile( pipe, buffer, sizeof(buffer), NULL, &ov );
        if (!ret && GetLastError() == ERROR_IO_PENDING) ret = TRUE;
        if (ret) ret = GetOverlappedResultEx( pipe, &ov, &size, WAIT_MS, FALSE );
        if (!ret) break;
        for (DWORD i = 0; i < size; i++) if (buffer[i] != (char)(total + i)) { CHECK( FALSE, total + i, buffer[i] ); break; }
        total += size;
        if (kill && total >= want) TerminateProcess( child.info.hProcess, 7 );
    }
    CHECK( GetLastError() == ERROR_BROKEN_PIPE, total, want );
    CHECK( kill ? total >= want : total == want, total, want );
    CloseHandle( pipe );
    CloseHandle( event );
    end_child( &child, FALSE, 7 );
}

/*** output of a program read until its end, also from its own child ***/
static void op_output( void )
{
    char buffer[5000];
    DWORD size, total = 0, lines = 0;
    HANDLE out, in;
    struct child child;

    CHECK( CreatePipe( &out, &in, NULL, 1 + rnd( 8192 )), 0, 0 );
    if (!start_child( &child, rnd( 2 ) ? "output" : "output2", 0, inherit( in ), 0 )) { CloseHandle( in ); CloseHandle( out ); return; }
    CloseHandle( in );
    while (ReadFile( out, buffer, sizeof(buffer), &size, NULL ) && size)
    {
        total += size;
        for (DWORD i = 0; i < size; i++) lines += buffer[i] == '\n';
    }
    CloseHandle( out );
    end_child( &child, FALSE, 7 );
    /* another thread can start a program just then, which gets the pipe too, so this can take longer but not be less */
    CHECK( lines == 500, lines, total );
}

static LRESULT CALLBACK window_proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    if (msg == WM_COPYDATA)
    {
        COPYDATASTRUCT *copy = (void *)lp;
        DWORD sum = 0;

        for (DWORD i = 0; i < copy->cbData; i++) sum = sum * 31 + ((BYTE *)copy->lpData)[i];
        return sum;
    }
    if (msg == WM_USER) return wp + lp;
    if (msg == WM_USER + 1) return SendMessageW( (HWND)wp, WM_USER, lp, 1 );   /* and back */
    return DefWindowProcW( hwnd, msg, wp, lp );
}

static void register_class( void )
{
    WNDCLASSW class = { 0, window_proc, 0, 0, GetModuleHandleW( NULL ), 0, 0, 0, 0, L"sp-procstorm" };
    RegisterClassW( &class );
}

/*** windows of another program, one of them inside a window of this one (a browser does that), and its death ***/
static void op_window( void )
{
    HWND outer = CreateWindowExW( 0, L"sp-procstorm", L"outer", WS_POPUP, 0, 0, 200, 200, 0, 0, 0, NULL ), found;
    struct child child;
    BOOL kill = rnd( 3 );
    DWORD_PTR res;

    CHECK( outer, 0, 0 );
    if (!start_child( &child, "window", outer, 0, 0 )) { DestroyWindow( outer ); return; }
    if (!wait_pump( child.pong, WAIT_MS )) CHECK( FALSE, 0, 0 );
    else
    {
        HWND window = child.mem->window, inner = child.mem->inner;

        CHECK( IsWindow( window ) && IsWindow( inner ) && GetParent( inner ) == outer, IsWindow( window ), IsWindow( inner ) );
        for (int i = rnd( 30 ); i; i--)
        {
            HWND to = rnd( 2 ) ? window : inner;

            switch (rnd( 5 ))
            {
            case 0: CHECK( SendMessageW( to, WM_USER, i, 5 ) == i + 5, i, 0 ); break;
            case 1: CHECK( SendMessageW( to, WM_USER + 1, (WPARAM)outer, i ) == i + 1, i, 1 ); break;
            case 2:
            {
                COPYDATASTRUCT copy = { 1, 1 + rnd( 40000 ), child.mem->data };
                DWORD sum = 0;

                for (DWORD j = 0; j < copy.cbData; j++) sum = sum * 31 + (child.mem->data[j] = rnd( 256 ));
                CHECK( (DWORD)SendMessageW( to, WM_COPYDATA, 0, (LPARAM)&copy ) == sum, i, copy.cbData );
                break;
            }
            case 3: SetWindowPos( to, 0, i, i, 50 + i, 50, SWP_NOACTIVATE | SWP_NOZORDER | (rnd( 2 ) ? SWP_ASYNCWINDOWPOS : 0) ); break;
            case 4: SetWindowTextW( to, L"somebody else's title" ); break;
            }
        }
        if (kill && rnd( 2 ))   /* with a message on its way */
        {
            SendNotifyMessageW( window, WM_USER + 1, (WPARAM)outer, 3 );
            PostMessageW( inner, WM_USER + 1, (WPARAM)outer, 3 );
        }
        if (kill) TerminateProcess( child.info.hProcess, 7 );
        else PostMessageW( window, WM_CLOSE, 0, 0 );
        SendMessageTimeoutW( window, WM_USER, 0, 0, 0, WAIT_MS / 2, &res );    /* must come back as soon as it is gone */
        CHECK( wait_pump( child.info.hProcess, WAIT_MS ), kill, 0 );
        CHECK( !IsWindow( window ) && !IsWindow( inner ), IsWindow( window ), IsWindow( inner ) );
        found = GetWindow( outer, GW_CHILD );
        CHECK( !found, (DWORD_PTR)found, 0 );
    }
    DestroyWindow( outer );
    end_child( &child, FALSE, 7 );
}

/*** the other way round: its window sits in mine, and mine goes away first ***/
static void op_orphan( void )
{
    HWND outer = CreateWindowExW( 0, L"sp-procstorm", L"outer", WS_POPUP, 0, 0, 200, 200, 0, 0, 0, NULL );
    struct child child;

    if (!start_child( &child, "window", outer, 0, 0 )) { DestroyWindow( outer ); return; }
    CHECK( wait_pump( child.pong, WAIT_MS ), 0, 0 );
    DestroyWindow( outer );
    for (DWORD start = GetTickCount(); IsWindow( child.mem->inner ) && GetTickCount() - start < WAIT_MS;) Sleep( 1 );
    CHECK( !IsWindow( child.mem->inner ), 0, 0 );
    CHECK( SendMessageW( child.mem->window, WM_USER, 1, 2 ) == 3, 0, 0 );   /* the rest of it lives on */
    PostMessageW( child.mem->window, WM_CLOSE, 0, 0 );
    end_child( &child, FALSE, 7 );
}

/*** everything started in a job ends with it ***/
static void op_job( void )
{
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limit;
    HANDLE job = CreateJobObjectW( NULL, NULL ), grandchild;
    struct child child;
    DWORD code;

    memset( &limit, 0, sizeof(limit) );
    limit.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    CHECK( SetInformationJobObject( job, JobObjectExtendedLimitInformation, &limit, sizeof(limit) ), 0, 0 );
    if (!start_child( &child, "parent", 0, 0, CREATE_SUSPENDED )) { CloseHandle( job ); return; }
    CHECK( AssignProcessToJobObject( job, child.info.hProcess ), 0, 0 );
    ResumeThread( child.info.hThread );
    CHECK( !WaitForSingleObject( child.pong, WAIT_MS ), 0, 0 );
    grandchild = OpenProcess( SYNCHRONIZE | PROCESS_QUERY_INFORMATION, FALSE, child.mem->turn );
    CHECK( grandchild, child.mem->turn, 0 );
    CHECK( WaitForSingleObject( grandchild, 0 ) == WAIT_TIMEOUT, 0, 0 );
    if (rnd( 2 )) TerminateJobObject( job, 0 );
    CloseHandle( job );
    CHECK( !WaitForSingleObject( grandchild, WAIT_MS ), 0, 0 );
    CHECK( GetExitCodeProcess( grandchild, &code ) && !code, code, 0 );
    CloseHandle( grandchild );
    end_child( &child, FALSE, 0 );
}

/*** a crash reporter: looks into the memory of a program with a problem and writes a dump of it ***/
static CRITICAL_SECTION dump_cs;    /* dbghelp is for one thread at a time */
static void op_dump( void )
{
    char path[MAX_PATH];
    struct child child;
    LONG value = 0;
    SIZE_T size = 0;
    LARGE_INTEGER len = { .QuadPart = 0 };
    HANDLE file, thread;
    CONTEXT context;
    BOOL ret;

    if (!start_child( &child, "busy", 0, 0, 0 )) return;
    CHECK( !WaitForSingleObject( child.pong, WAIT_MS ), 0, 0 );
    CHECK( ReadProcessMemory( child.info.hProcess, child.mem->address, &value, 4, &size ) && value == 0x5350, value, size );
    value = 0x1234;
    CHECK( WriteProcessMemory( child.info.hProcess, child.mem->address, &value, 4, &size ) && size == 4, size, 0 );

    thread = child.info.hThread;
    for (int i = rnd( 5 ); i; i--)
    {
        CHECK( SuspendThread( thread ) == 0, i, 0 );
        context.ContextFlags = CONTEXT_FULL;
        CHECK( GetThreadContext( thread, &context ), i, 0 );
        CHECK( SetThreadContext( thread, &context ), i, 0 );
        CHECK( ResumeThread( thread ) == 1, i, 0 );
    }
    sprintf( path, "%s\\child.dmp", self->dir );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_FLAG_DELETE_ON_CLOSE, 0 );
    EnterCriticalSection( &dump_cs );
    ret = MiniDumpWriteDump( child.info.hProcess, child.info.dwProcessId, file, MiniDumpNormal, NULL, NULL, NULL );
    LeaveCriticalSection( &dump_cs );
    CHECK( ret && GetFileSizeEx( file, &len ) && len.QuadPart > 1000, ret, len.QuadPart );
    CloseHandle( file );
    child.mem->stop = 1;    /* it still runs and sees both */
    CHECK( !WaitForSingleObject( child.info.hProcess, WAIT_MS ), 0, 0 );
    end_child( &child, FALSE, 0x1234 );
}

/*** a program that crashes, told by its exit code ***/
static void op_crash( void )
{
    struct child child;

    if (start_child( &child, "crash", 0, 0, 0 )) end_child( &child, FALSE, STATUS_ACCESS_VIOLATION );
}

/*** killed at any moment of its start ***/
static void op_early( void )
{
    struct child child;

    if (!start_child( &child, "busy", 0, 0, rnd( 4 ) ? 0 : CREATE_SUSPENDED )) return;
    if (rnd( 3 )) Sleep( rnd( 40 ));
    end_child( &child, TRUE, 9 );
}

/*** handles handed over, used after their first owner is dead ***/
static void op_handles( void )
{
    HANDLE theirs, mine = NULL;
    struct child child;

    if (!start_child( &child, "handles", 0, 0, 0 )) return;
    CHECK( !WaitForSingleObject( child.pong, WAIT_MS ), 0, 0 );
    theirs = child.mem->address;
    CHECK( DuplicateHandle( child.info.hProcess, theirs, GetCurrentProcess(), &mine, 0, FALSE, DUPLICATE_SAME_ACCESS ), (DWORD_PTR)theirs, 0 );
    CHECK( DuplicateHandle( GetCurrentProcess(), child.ping, child.info.hProcess, &theirs, 0, FALSE, DUPLICATE_SAME_ACCESS ), 0, 0 );
    end_child( &child, TRUE, 9 );
    CHECK( WaitForSingleObject( mine, 0 ) == WAIT_TIMEOUT && SetEvent( mine ) && !WaitForSingleObject( mine, 0 ), 0, 0 );
    CloseHandle( mine );
}

static int child_main( int argc, char **argv )
{
    HANDLE section = ULongToHandle( strtoul( argv[3], NULL, 10 )), ping = ULongToHandle( strtoul( argv[4], NULL, 10 ));
    HANDLE pong = ULongToHandle( strtoul( argv[5], NULL, 10 )), mutex = ULongToHandle( strtoul( argv[6], NULL, 10 ));
    HWND outer = ULongToHandle( strtoul( argv[7], NULL, 10 ));
    struct shared *mem = MapViewOfFile( section, FILE_MAP_WRITE, 0, 0, 0 );
    const char *mode = argv[2];

    SetErrorMode( SEM_NOGPFAULTERRORBOX );
    if (!mem) return 100;
    if (!strcmp( mode, "share" ))
    {
        WaitForSingleObject( mutex, INFINITE );
        while (!WaitForSingleObject( ping, INFINITE ) && !mem->stop)
        {
            mem->turn = -mem->turn;
            SetEvent( pong );
        }
        return 7;
    }
    if (!strcmp( mode, "pipe" ))
    {
        HANDLE pipe = CreateFileA( (char *)mem->data, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, 0 );
        LONG total = 0;
        BYTE data[1000];
        DWORD size;

        if (pipe == INVALID_HANDLE_VALUE) return 101;
        while (total < mem->sum)
        {
            for (int i = 0; i < sizeof(data); i++) data[i] = total + i;
            if (!WriteFile( pipe, data, sizeof(data), &size, NULL )) return 102;
            total += size;
        }
        return 7;
    }
    if (!strncmp( mode, "output", 6 ))
    {
        if (mode[6])
        {
            char line[MAX_PATH + 200];
            STARTUPINFOA si = { sizeof(si) };
            PROCESS_INFORMATION info;

            /* the same with one more program in between, which ends at once */
            sprintf( line, "\"%s\" child output %s %s %s %s %s", argv[0], argv[3], argv[4], argv[5], argv[6], argv[7] );
            si.dwFlags = STARTF_USESTDHANDLES;
            si.hStdOutput = si.hStdError = GetStdHandle( STD_OUTPUT_HANDLE );
            return CreateProcessA( NULL, line, NULL, NULL, TRUE, 0, NULL, NULL, &si, &info ) ? 7 : 103;
        }
        for (int i = 0; i < 500; i++) printf( "line %d of a program that has a lot to say\n", i );
        return 7;
    }
    if (!strcmp( mode, "window" ))
    {
        MSG msg;

        register_class();
        mem->window = CreateWindowExW( 0, L"sp-procstorm", L"window", WS_POPUP, 0, 0, 100, 100, 0, 0, 0, NULL );
        mem->inner = CreateWindowExW( 0, L"sp-procstorm", L"inner", WS_CHILD | WS_VISIBLE, 0, 0, 100, 100, outer, 0, 0, NULL );
        SetEvent( pong );
        while (IsWindow( mem->window ) && GetMessageW( &msg, NULL, 0, 0 ) > 0) DispatchMessageW( &msg );
        DestroyWindow( mem->inner );
        return 7;
    }
    if (!strcmp( mode, "parent" ))
    {
        char line[MAX_PATH + 200];
        STARTUPINFOA si = { sizeof(si) };
        PROCESS_INFORMATION info;

        sprintf( line, "\"%s\" child wait %s %s %s %s %s", argv[0], argv[3], argv[4], argv[5], argv[6], argv[7] );
        if (!CreateProcessA( NULL, line, NULL, NULL, TRUE, 0, NULL, NULL, &si, &info )) return 104;
        mem->turn = info.dwProcessId;
        SetEvent( pong );
        Sleep( INFINITE );
    }
    if (!strcmp( mode, "wait" )) Sleep( INFINITE );
    if (!strcmp( mode, "busy" ))
    {
        static volatile LONG value = 0x5350;

        mem->address = (void *)&value;
        SetEvent( pong );
        while (!mem->stop) mem->sum++;
        return value;
    }
    if (!strcmp( mode, "crash" )) RaiseException( STATUS_ACCESS_VIOLATION, 0, 0, NULL );
    if (!strcmp( mode, "handles" ))
    {
        mem->address = CreateEventW( NULL, TRUE, FALSE, NULL );
        SetEvent( pong );
        Sleep( INFINITE );
    }
    return 105;
}

static const struct storm_op ops[] =
{
    { "share", op_share }, { "pipe", op_pipe }, { "output", op_output }, { "window", op_window }, { "orphan", op_orphan },
    { "job", op_job }, { "dump", op_dump }, { "crash", op_crash }, { "early", op_early }, { "handles", op_handles },
};

int main( int argc, char **argv )
{
    if (argc > 7 && !strcmp( argv[1], "child" )) return child_main( argc, argv );
    register_class();
    InitializeCriticalSection( &dump_cs );
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
