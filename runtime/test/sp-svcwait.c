/* sp-svcwait: a service that takes long to start (the first start of anything under Rosetta does) must not make
 * another program's StartService fail. Starts a service that sleeps before it answers, and meanwhile a quick one and
 * one that runs already, which has to say so at once.
 *
 * sp-svcwait [seconds that the slow one takes, default 6]: exit code 0 = fine, 3 = a service did not start.
 * Build (i686 for the 32-bit one): x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-svcwait.exe sp-svcwait.c -ladvapi32
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static SERVICE_STATUS_HANDLE status_handle;
static HANDLE stop_event;
static int failed;

static void report( DWORD state )
{
    SERVICE_STATUS status = { SERVICE_WIN32_OWN_PROCESS, state, SERVICE_ACCEPT_STOP };

    SetServiceStatus( status_handle, &status );
}

static void WINAPI handler( DWORD control )
{
    if (control == SERVICE_CONTROL_STOP) SetEvent( stop_event );
}

static void WINAPI service_main( DWORD argc, char **argv )
{
    status_handle = RegisterServiceCtrlHandlerA( argv[0], handler );
    report( SERVICE_RUNNING );
    WaitForSingleObject( stop_event, INFINITE );
    report( SERVICE_STOPPED );
}

static DWORD WINAPI start( void *service )
{
    DWORD begin = GetTickCount();
    BOOL ok = StartServiceA( service, 0, NULL );

    printf( "%s after %lu ms, error %lu\n", ok ? "started" : "FAILED", GetTickCount() - begin, ok ? 0 : GetLastError() );
    if (!ok) failed = 1;
    return 0;
}

int main( int argc, char **argv )
{
    static const char *const names[] = { "slow", "quick", "running" };
    SC_HANDLE manager, services[3];
    char exe[MAX_PATH], name[64], cmd[MAX_PATH + 40];
    SERVICE_STATUS status;
    DWORD begin, error;
    HANDLE slow;

    if (argc > 2 && !strcmp( argv[1], "service" ))
    {
        SERVICE_TABLE_ENTRYA table[] = { { argv[1], service_main }, { NULL, NULL } };

        stop_event = CreateEventA( NULL, TRUE, FALSE, NULL );
        Sleep( atoi( argv[2] ) * 1000 );
        return !StartServiceCtrlDispatcherA( table );
    }
    setvbuf( stdout, NULL, _IONBF, 0 );
    GetModuleFileNameA( NULL, exe, sizeof(exe) );
    manager = OpenSCManagerA( NULL, NULL, SC_MANAGER_ALL_ACCESS );
    for (int i = 0; i < 3; i++)
    {
        sprintf( name, "sp-svc-%lu-%s", GetCurrentProcessId(), names[i] );
        sprintf( cmd, "\"%s\" service %d", exe, i ? 0 : argc > 1 ? atoi( argv[1] ) : 6 );
        services[i] = CreateServiceA( manager, name, name, SERVICE_ALL_ACCESS, SERVICE_WIN32_OWN_PROCESS, SERVICE_DEMAND_START,
                                      SERVICE_ERROR_NORMAL, cmd, NULL, NULL, NULL, NULL, NULL );
        if (!services[i]) { printf( "no service, error %lu\n", GetLastError() ); return 3; }
    }
    start( services[2] );
    slow = CreateThread( NULL, 0, start, services[0], 0, NULL );
    Sleep( 500 );
    begin = GetTickCount();
    error = StartServiceA( services[2], 0, NULL ) ? 0 : GetLastError();
    printf( "one that runs already: error %lu after %lu ms\n", error, GetTickCount() - begin );
    if (error != ERROR_SERVICE_ALREADY_RUNNING || GetTickCount() - begin > 1000) failed = 1;
    start( services[1] );
    WaitForSingleObject( slow, INFINITE );
    for (int i = 0; i < 3; i++)
    {
        ControlService( services[i], SERVICE_CONTROL_STOP, &status );
        DeleteService( services[i] );
    }
    return failed ? 3 : 0;
}
