/* programs that end in the middle of something: does the one that asked get an answer, and does the server live on?
 *
 * remote   another program works on the memory of one that is crashing or ending. every call comes back.
 * job      a program ends itself by ending the one that holds its job, by ending its job, by closing it
 *
 * x86_64-w64-mingw32-gcc -O2 -static -o sp-dying.exe sp-dying.c      sp-dying.exe [rounds] */
#define _WIN32_WINNT 0x0602
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>

static int wrong, calls;
static volatile LONG last;       /* when the last call came back */
static const char *volatile doing = "start";

static DWORD WINAPI watchdog( void *arg )
{
    for (;;)
    {
        Sleep( 500 );
        if (GetTickCount() - last < 20000) continue;
        printf( "WRONG: %s never came back (after %d calls)\n", doing, calls );
        TerminateProcess( GetCurrentProcess(), 3 );
    }
    return 0;
}
static void did( const char *next ) { last = GetTickCount(); doing = next; calls++; }

static BOOL start( const char *args, PROCESS_INFORMATION *pi, BOOL inherit, DWORD flags )
{
    char cmd[MAX_PATH + 100];
    STARTUPINFOA si = { sizeof(si) };

    cmd[0] = '"';
    GetModuleFileNameA( NULL, cmd + 1, MAX_PATH );
    strcat( cmd, "\" " );
    strcat( cmd, args );
    if (CreateProcessA( NULL, cmd, NULL, NULL, inherit, flags, NULL, NULL, &si, pi )) return TRUE;
    printf( "WRONG: can't start a program, error %lu\n", GetLastError() );
    wrong++;
    return FALSE;
}

static DWORD WINAPI busy( void *arg )
{
    for (;;) VirtualFree( VirtualAlloc( NULL, 65536, MEM_COMMIT, PAGE_READWRITE ), 0, MEM_RELEASE );
    return 0;
}

static DWORD WINAPI ender( void *arg )
{
    Sleep( (ULONG_PTR)arg / 4 % 40 );
    switch ((ULONG_PTR)arg % 4)
    {
    case 0: ExitProcess( 1 );
    case 1: TerminateProcess( GetCurrentProcess(), 1 );
    case 2: SetErrorMode( SEM_NOGPFAULTERRORBOX ); *(volatile int *)0 = 1;
    default: Sleep( INFINITE );   /* the other program ends it */
    }
    return 0;
}

static DWORD WINAPI kill_it( void *process ) { Sleep( GetTickCount() % 30 ); TerminateProcess( process, 1 ); return 0; }

static void remote( int round )
{
    char args[40];
    PROCESS_INFORMATION pi;

    sprintf( args, "dies %d", round );
    if (!start( args, &pi, FALSE, 0 )) return;
    did( "the start of a program" );
    if (round % 4 == 3) CloseHandle( CreateThread( NULL, 0, kill_it, pi.hProcess, 0, NULL ));
    for (;;)
    {
        MEMORY_BASIC_INFORMATION info;
        DWORD old;
        SIZE_T got;
        HANDLE thread;
        char *p;

        doing = "VirtualAllocEx"; p = VirtualAllocEx( pi.hProcess, NULL, 65536, MEM_COMMIT, PAGE_READWRITE ); did( "WriteProcessMemory" );
        if (!p) { if (!WaitForSingleObject( pi.hProcess, 0 )) break; continue; }
        WriteProcessMemory( pi.hProcess, p, args, sizeof(args), &got ); did( "VirtualProtectEx" );
        VirtualProtectEx( pi.hProcess, p, 4096, PAGE_READONLY, &old ); did( "VirtualQueryEx" );
        VirtualQueryEx( pi.hProcess, p, &info, sizeof(info) ); did( "CreateRemoteThread" );
        if (!(calls % 8) && (thread = CreateRemoteThread( pi.hProcess, NULL, 0, (void *)GetCurrentProcessId, NULL, 0, NULL ))) CloseHandle( thread );
        did( "VirtualFreeEx" );
        VirtualFreeEx( pi.hProcess, p, 0, MEM_RELEASE ); did( "the end of a program" );
        if (!WaitForSingleObject( pi.hProcess, 0 )) break;
    }
    WaitForSingleObject( pi.hProcess, INFINITE ); did( "close" );
    CloseHandle( pi.hProcess );
    CloseHandle( pi.hThread );
}

/* in a program of its own: ends itself in one of these ways, returns if it is still there */
static void suicide( int how )
{
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limit = {{{{0}}}};
    SECURITY_ATTRIBUTES sa = { sizeof(sa), NULL, TRUE };
    HANDLE job = CreateJobObjectA( how == 0 ? &sa : NULL, NULL ), copy;
    PROCESS_INFORMATION pi[3];

    limit.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    SetInformationJobObject( job, JobObjectExtendedLimitInformation, &limit, sizeof(limit) );
    switch (how)
    {
    case 0:  /* another program holds the last handle of the job that this one is in, and this one ends it */
        if (!start( "waits", &pi[0], TRUE, 0 )) return;
        AssignProcessToJobObject( job, GetCurrentProcess() );
        CloseHandle( job );
        TerminateProcess( pi[0].hProcess, 1 );
        break;
    case 1:  /* this program holds it itself */
        AssignProcessToJobObject( job, GetCurrentProcess() );
        CloseHandle( job );
        break;
    case 2:
        AssignProcessToJobObject( job, GetCurrentProcess() );
        TerminateJobObject( job, 1 );
        break;
    case 3:  /* three programs in the job, each with a handle of the job in the next one */
        AssignProcessToJobObject( job, GetCurrentProcess() );
        for (int i = 0; i < 3; i++) start( "waits", &pi[i], FALSE, 0 );
        for (int i = 0; i < 3; i++)
        {
            DuplicateHandle( GetCurrentProcess(), job, pi[i].hProcess, &copy, 0, FALSE, DUPLICATE_SAME_ACCESS );
            DuplicateHandle( GetCurrentProcess(), pi[(i + 1) % 3].hProcess, pi[i].hProcess, &copy, 0, FALSE, DUPLICATE_SAME_ACCESS );
        }
        TerminateJobObject( job, 1 );
        break;
    }
    Sleep( 5000 );
}

int main( int argc, char **argv )
{
    int rounds = argc > 1 ? atoi( argv[1] ) : 40;

    SetErrorMode( SEM_NOGPFAULTERRORBOX );
    if (argc > 1 && !strcmp( argv[1], "waits" )) { Sleep( 20000 ); return 0; }
    if (argc > 1 && !strcmp( argv[1], "suicide" )) { suicide( atoi( argv[2] )); return 77; }
    if (argc > 1 && !strcmp( argv[1], "dies" ))
    {
        for (int i = 0; i < 4; i++) CreateThread( NULL, 0, busy, NULL, 0, NULL );
        CreateThread( NULL, 0, ender, (void *)(ULONG_PTR)atoi( argv[2] ), 0, NULL );
        Sleep( 30000 );
        return 0;
    }

    last = GetTickCount();
    CreateThread( NULL, 0, watchdog, NULL, 0, NULL );
    for (int how = 0; how < 4; how++) for (int i = 0; i < 1 + rounds / 8; i++)
    {
        static const char *names[] = { "ending the holder of the own job", "closing the own job", "ending the own job", "ending a job of four" };
        char args[40];
        PROCESS_INFORMATION pi;
        DWORD code = 0;

        doing = names[how];
        sprintf( args, "suicide %d", how );
        if (!start( args, &pi, FALSE, CREATE_BREAKAWAY_FROM_JOB )) break;
        WaitForSingleObject( pi.hProcess, INFINITE );
        GetExitCodeProcess( pi.hProcess, &code );
        if (code == 77) { printf( "WRONG: still there after %s\n", names[how] ); wrong++; }
        CloseHandle( pi.hProcess );
        CloseHandle( pi.hThread );
        did( "next" );
    }
    printf( "jobs done, %d wrong\n", wrong );
    fflush( stdout );
    for (int i = 0; i < rounds; i++) remote( i );
    printf( "%d calls, %d wrong\n", calls, wrong );
    return wrong != 0;
}
