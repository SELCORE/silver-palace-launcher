/* WinHTTP calls on a request whose connection failed or is not there yet: they have to fail, not crash the program.
 * Prints one line per call, ends with 0 when all of them were refused. */
#include <winsock2.h>
#include <windows.h>
#include <winhttp.h>
#include <stdio.h>

static int wrong;
static LONG CALLBACK crashed( EXCEPTION_POINTERS *e )
{
    printf( "CRASHED with %lx\n", e->ExceptionRecord->ExceptionCode );
    ExitProcess( 5 );
}
static void refused( const char *what, BOOL ok )
{
    DWORD error = GetLastError();
    int good = !ok && error == ERROR_WINHTTP_INCORRECT_HANDLE_STATE;
    printf( "%s: %s, error %lu%s\n", what, ok ? "worked" : "refused", error, good ? "" : "  WRONG" );
    wrong |= !good;
}

int main(void)
{
    struct sockaddr_in addr = { .sin_family = AF_INET, .sin_addr.s_addr = htonl( INADDR_LOOPBACK ) };
    int len = sizeof(addr);
    HINTERNET ses, con, req;
    DWORD n = 0;
    WSADATA wsa;
    SOCKET s;

    setvbuf( stdout, NULL, _IONBF, 0 );
    AddVectoredExceptionHandler( 1, crashed );
    WSAStartup( MAKEWORD( 2, 2 ), &wsa );
    s = socket( AF_INET, SOCK_STREAM, 0 );   /* a port that nobody listens on */
    bind( s, (void *)&addr, len );
    getsockname( s, (void *)&addr, &len );
    ses = WinHttpOpen( L"sp", WINHTTP_ACCESS_TYPE_NO_PROXY, NULL, NULL, 0 );
    con = WinHttpConnect( ses, L"127.0.0.1", ntohs( addr.sin_port ), 0 );
    for (int sent = 0; sent < 2; sent++)
    {
        req = WinHttpOpenRequest( con, L"POST", L"/", NULL, NULL, NULL, 0 );
        WinHttpSetOption( req, WINHTTP_OPTION_UPGRADE_TO_WEB_SOCKET, NULL, 0 );
        if (sent && WinHttpSendRequest( req, NULL, 0, NULL, 0, 1, 0 )) return 2;
        SetLastError( 0 );
        refused( sent ? "write after a failed connect" : "write before the send", WinHttpWriteData( req, "x", 1, &n ) );
        SetLastError( 0 );
        refused( sent ? "websocket after a failed connect" : "websocket before the send", WinHttpWebSocketCompleteUpgrade( req, 0 ) != NULL );
        WinHttpCloseHandle( req );
    }
    WinHttpCloseHandle( con );
    WinHttpCloseHandle( ses );
    return wrong;
}
