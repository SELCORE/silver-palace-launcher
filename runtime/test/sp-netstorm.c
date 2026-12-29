/* sp-netstorm: a few threads use sockets the way games, browsers and downloaders do: completion ports, AcceptEx and
 * ConnectEx, overlapped sends and receives on one socket, sockets that close or reset in the middle, datagrams, names,
 * notifications (sp-storm.h). Every byte is checked. Nothing here may hang, crash or give a wrong answer on Windows,
 * and nothing leaves the machine. Only one at a time on a linux machine: two wineservers there get the same free port.
 *
 * sp-netstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. Files go to %TEMP%.
 * Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-netstorm.exe sp-netstorm.c -lws2_32 -lmswsock
 */
#define _WIN32_WINNT 0x0A00
#include <winsock2.h>
#include <ws2tcpip.h>
#include <mswsock.h>
#include <windows.h>
#include "sp-storm.h"

#ifndef FILE_SKIP_COMPLETION_PORT_ON_SUCCESS
#define FILE_SKIP_COMPLETION_PORT_ON_SUCCESS 1
#endif

static INT (WINAPI *name_result)( OVERLAPPED * );  /* GetAddrInfoExOverlappedResult, not in the i686 import library */
static LPFN_CONNECTEX connect_ex;
static LPFN_DISCONNECTEX disconnect_ex;
static LPFN_ACCEPTEX accept_ex;
static LPFN_GETACCEPTEXSOCKADDRS accept_ex_names;

#define ERR WSAGetLastError()
#define PENDING( call ) (!(call) || ERR == WSA_IO_PENDING)

static SOCKET tcp( void ) { return WSASocketW( AF_INET, SOCK_STREAM, 0, NULL, 0, WSA_FLAG_OVERLAPPED ); }

static SOCKET bound( int type, struct sockaddr_in *addr )
{
    SOCKET s = WSASocketW( AF_INET, type, 0, NULL, 0, WSA_FLAG_OVERLAPPED );
    int len = sizeof(*addr);

    memset( addr, 0, sizeof(*addr) );
    addr->sin_family = AF_INET;
    addr->sin_addr.s_addr = htonl( INADDR_LOOPBACK );
    CHECK( s != INVALID_SOCKET && !bind( s, (void *)addr, len ) && !getsockname( s, (void *)addr, &len ), ERR, type );
    return s;
}

static SOCKET listening( struct sockaddr_in *addr )
{
    SOCKET s = bound( SOCK_STREAM, addr );
    CHECK( !listen( s, 8 ), ERR, 0 );
    return s;
}

static void couple( SOCKET *a, SOCKET *b )
{
    struct sockaddr_in addr;
    SOCKET listener = listening( &addr );

    *a = tcp();
    CHECK( !connect( *a, (void *)&addr, sizeof(addr) ), ERR, 0 );
    *b = accept( listener, NULL, NULL );
    CHECK( *b != INVALID_SOCKET, ERR, 0 );
    closesocket( listener );
}

static void fill( unsigned char *data, int size, unsigned int seed ) { for (int i = 0; i < size; i++) data[i] = (i * 31 + seed) >> (i & 7); }

static BOOL same( const unsigned char *data, int size, unsigned int seed )
{
    for (int i = 0; i < size; i++) if (data[i] != (unsigned char)((i * 31 + seed) >> (i & 7))) return FALSE;
    return TRUE;
}

static BOOL recv_all( SOCKET s, void *data, int size )
{
    for (int done = 0, n; done < size; done += n) if ((n = recv( s, (char *)data + done, size - done, 0 )) <= 0) return FALSE;
    return TRUE;
}

static void nonblocking( SOCKET s, u_long on ) { CHECK( !ioctlsocket( s, FIONBIO, &on ), ERR, on ); }

/* a connection made with AcceptEx and ConnectEx on a completion port, the first bytes come with the connection */
static void op_acceptex( void )
{
    struct sockaddr_in addr, any = { .sin_family = AF_INET }, *local, *remote;
    SOCKET listener = listening( &addr ), a = tcp(), b = tcp();
    HANDLE port = CreateIoCompletionPort( (HANDLE)listener, NULL, 1, 0 );
    char first[100 + 2 * (sizeof(addr) + 16)], hello[50], again[10];
    int size = 1 + rnd( 50 ), len, local_len, remote_len;
    OVERLAPPED accepting = {0}, connecting = {0}, leaving = {0}, *done;
    DWORD count, flags, sent = 0, seen = 0;
    ULONG_PTR key;

    CreateIoCompletionPort( (HANDLE)a, port, 2, 0 );
    CHECK( !bind( a, (void *)&any, sizeof(any) ), ERR, 0 );
    CHECK( !accept_ex( listener, b, first, 100, sizeof(addr) + 16, sizeof(addr) + 16, &count, &accepting ) && ERR == WSA_IO_PENDING, ERR, 0 );
    fill( (void *)hello, size, size );
    CHECK( connect_ex( a, (void *)&addr, sizeof(addr), hello, size, &sent, &connecting ) || ERR == WSA_IO_PENDING, ERR, 0 );
    for (int i = 0; i < 2; i++)
    {
        BOOL ret = GetQueuedCompletionStatus( port, &count, &key, &done, 20000 );
        CHECK( ret && count == size && ((key == 1 && done == &accepting) || (key == 2 && done == &connecting)), count, GetLastError() );
        seen |= key;
    }
    CHECK( seen == 3, seen, 0 );
    CHECK( same( (void *)first, size, size ), size, 0 );
    CHECK( !setsockopt( b, SOL_SOCKET, SO_UPDATE_ACCEPT_CONTEXT, (char *)&listener, sizeof(listener) ), ERR, 0 );
    CHECK( !setsockopt( a, SOL_SOCKET, SO_UPDATE_CONNECT_CONTEXT, NULL, 0 ), ERR, 0 );
    accept_ex_names( first, 100, sizeof(addr) + 16, sizeof(addr) + 16, (void *)&local, &local_len, (void *)&remote, &remote_len );
    CHECK( local->sin_port == addr.sin_port, local->sin_port, addr.sin_port );
    len = sizeof(any);
    CHECK( !getsockname( a, (void *)&any, &len ) && any.sin_port == remote->sin_port, any.sin_port, remote->sin_port );
    CHECK( send( b, "back", 4, 0 ) == 4 && recv_all( a, again, 4 ) && !memcmp( again, "back", 4 ), ERR, 0 );
    if (rnd( 2 ))
    {
        CHECK( disconnect_ex( a, &leaving, 0, 0 ) || ERR == WSA_IO_PENDING, ERR, 0 );
        CHECK( GetQueuedCompletionStatus( port, &count, &key, &done, 20000 ) && key == 2 && done == &leaving, key, GetLastError() );
        flags = 0;
        CHECK( recv( b, again, 4, 0 ) == 0, ERR, flags );
    }
    closesocket( a );
    closesocket( b );
    closesocket( listener );
    CloseHandle( port );
}

/* a port that says no. Not one that a socket is bound to without listening: macOS lets those time out. */
static const struct sockaddr_in *nobody( void )
{
    static struct sockaddr_in addr = { .sin_family = AF_INET };

    addr.sin_port = htons( 1 );
    addr.sin_addr.s_addr = htonl( INADDR_LOOPBACK );
    return &addr;
}

/* an accept that never gets its connection, and a connect to a port where nobody listens */
static void op_refused( void )
{
    struct sockaddr_in addr, any = { .sin_family = AF_INET };
    SOCKET listener = listening( &addr ), a = tcp(), b = tcp();
    char first[2 * (sizeof(addr) + 16)];
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    fd_set writes, errors;
    struct timeval wait = { 20, 0 };
    int error = 0, len = sizeof(error);
    DWORD count, flags;
    WSANETWORKEVENTS events;

    CHECK( !accept_ex( listener, b, first, 0, sizeof(addr) + 16, sizeof(addr) + 16, &count, &ov ) && ERR == WSA_IO_PENDING, ERR, 0 );
    if (rnd( 2 )) closesocket( b ), b = tcp();
    closesocket( listener );
    CHECK( !WSAWaitForMultipleEvents( 1, &ov.hEvent, TRUE, 20000, FALSE ), 0, 0 );
    CHECK( !GetOverlappedResult( (HANDLE)a, &ov, &count, FALSE ) && GetLastError() == ERROR_OPERATION_ABORTED, GetLastError(), 0 );
    addr = *nobody();

    /* Windows tries for about two seconds before it says no */
    switch (rnd( 4 ))
    {
    case 0:
        CHECK( connect( a, (void *)&addr, sizeof(addr) ) == SOCKET_ERROR && ERR == WSAECONNREFUSED, ERR, 0 );
        break;
    case 1:
        nonblocking( a, 1 );
        CHECK( connect( a, (void *)&addr, sizeof(addr) ) == SOCKET_ERROR && ERR == WSAEWOULDBLOCK, ERR, 0 );
        FD_ZERO( &writes );
        FD_ZERO( &errors );
        FD_SET( a, &writes );
        FD_SET( a, &errors );
        CHECK( select( 0, NULL, &writes, &errors, &wait ) == 1 && FD_ISSET( a, &errors ), ERR, 0 );
        CHECK( !getsockopt( a, SOL_SOCKET, SO_ERROR, (char *)&error, &len ) && error == WSAECONNREFUSED, error, 0 );
        break;
    case 2:
        CHECK( !bind( a, (void *)&any, sizeof(any) ), ERR, 0 );
        ResetEvent( ov.hEvent );
        CHECK( !connect_ex( a, (void *)&addr, sizeof(addr), NULL, 0, NULL, &ov ) && ERR == WSA_IO_PENDING, ERR, 0 );
        CHECK( !WSAWaitForMultipleEvents( 1, &ov.hEvent, TRUE, 20000, FALSE ), 0, 0 );
        CHECK( !WSAGetOverlappedResult( a, &ov, &count, FALSE, &flags ) && ERR == WSAECONNREFUSED, ERR, 0 );
        break;
    case 3:  /* every no is told, not only the first */
        ResetEvent( ov.hEvent );
        CHECK( !WSAEventSelect( a, ov.hEvent, FD_CONNECT ), ERR, 0 );
        for (int i = 0; i < 3; i++)
        {
            CHECK( connect( a, (void *)&addr, sizeof(addr) ) == SOCKET_ERROR && ERR == WSAEWOULDBLOCK, ERR, i );
            if (WSAWaitForMultipleEvents( 1, &ov.hEvent, TRUE, 20000, FALSE )) { CHECK( 0, WSA_WAIT_TIMEOUT, i ); break; }
            CHECK( !WSAEnumNetworkEvents( a, ov.hEvent, &events ) && events.lNetworkEvents == FD_CONNECT &&
                   events.iErrorCode[FD_CONNECT_BIT] == WSAECONNREFUSED, events.iErrorCode[FD_CONNECT_BIT], i );
        }
        break;
    }
    closesocket( a );
    closesocket( b );
    CloseHandle( ov.hEvent );
}

/* the server isn't up yet: the same socket asks again */
static void op_again( void )
{
    static LONG ports;
    struct sockaddr_in there, own, from;
    BOOL own_port = rnd( 2 ), on = TRUE;
    SOCKET listener = listening( &there ), a = tcp(), b;
    WSANETWORKEVENTS events;
    WSAPOLLFD fd = { a, POLLOUT };
    fd_set writes, errors;
    struct timeval wait = { 20, 0 };
    HANDLE event = WSACreateEvent();
    int way = rnd( 5 ), error = -1, len = sizeof(error);
    OVERLAPPED ov = { .hEvent = event };
    DWORD count, flags;

    if (way == 4) own_port = TRUE;  /* ConnectEx wants that */
    own = there;
    /* a port of its own for each call: macOS gives the port of a refused socket free, until it tries again */
    if (own_port) do own.sin_port = htons( 20000 + (GetTickCount() / 1000 * 97 + InterlockedIncrement( &ports )) % 10000 );
    while (bind( a, (void *)&own, sizeof(own) ));
    CHECK( !setsockopt( a, IPPROTO_TCP, TCP_NODELAY, (char *)&on, sizeof(on) ), ERR, way );
    if (way == 1) CHECK( !WSAEventSelect( a, event, FD_CONNECT ), ERR, 0 );
    else if (way) nonblocking( a, 1 );
    for (int i = 0, tries = 1 + rnd( 3 ); i <= tries; i++)
    {
        const struct sockaddr_in *to = i == tries ? &there : nobody();
        int wanted = i == tries ? 0 : WSAECONNREFUSED;

        if (!way)
        {
            CHECK( (connect( a, (const void *)to, sizeof(*to) ) ? ERR : 0) == wanted, ERR, i );
            continue;
        }
        if (way == 4)
        {
            CHECK( connect_ex( a, (const void *)to, sizeof(*to), NULL, 0, NULL, &ov ) || ERR == WSA_IO_PENDING, ERR, i );
            CHECK( !WSAWaitForMultipleEvents( 1, &event, TRUE, 20000, FALSE ), 0, i );
            CHECK( (WSAGetOverlappedResult( a, &ov, &count, FALSE, &flags ) ? 0 : ERR) == wanted, ERR, i );
            continue;
        }
        CHECK( connect( a, (const void *)to, sizeof(*to) ) == SOCKET_ERROR && ERR == WSAEWOULDBLOCK, ERR, i );
        switch (way)
        {
        case 1:
            CHECK( WSAWaitForMultipleEvents( 1, &event, TRUE, 20000, FALSE ) == WSA_WAIT_EVENT_0, i, 0 );
            CHECK( !WSAEnumNetworkEvents( a, event, &events ) && events.lNetworkEvents == FD_CONNECT, events.lNetworkEvents, i );
            CHECK( events.iErrorCode[FD_CONNECT_BIT] == wanted, events.iErrorCode[FD_CONNECT_BIT], i );
            break;
        case 2:
            FD_ZERO( &writes );
            FD_ZERO( &errors );
            FD_SET( a, &writes );
            FD_SET( a, &errors );
            CHECK( select( 0, NULL, &writes, &errors, &wait ) == 1 && (FD_ISSET( a, &errors ) ? 1 : 0) == !!wanted && (FD_ISSET( a, &writes ) ? 1 : 0) == !wanted, FD_ISSET( a, &errors ), i );
            break;
        case 3:
            CHECK( WSAPoll( &fd, 1, 20000 ) == 1 && (fd.revents & POLLERR ? 1 : 0) == !!wanted, fd.revents, i );
            break;
        }
        if (way != 1) CHECK( !getsockopt( a, SOL_SOCKET, SO_ERROR, (char *)&error, &len ) && error == wanted, error, i );
    }
    if (way == 4) CHECK( !setsockopt( a, SOL_SOCKET, SO_UPDATE_CONNECT_CONTEXT, NULL, 0 ), ERR, 0 );
    len = sizeof(from);
    b = accept( listener, (void *)&from, &len );
    CHECK( b != INVALID_SOCKET, ERR, way );
    CHECK( !own_port || from.sin_port == own.sin_port, from.sin_port, own.sin_port );
    len = sizeof(on);
    CHECK( !getsockopt( a, IPPROTO_TCP, TCP_NODELAY, (char *)&on, &len ) && on, ERR, way );
    CHECK( send( a, "x", 1, 0 ) == 1 && recv_all( b, &error, 1 ) && *(char *)&error == 'x', ERR, way );
    closesocket( a );
    closesocket( b );
    closesocket( listener );
    WSACloseEvent( event );
}

/* the no comes while another thread already waits for it, as it does from any server that is not this machine */
static DWORD WINAPI late_wait( void *arg )
{
    struct { SOCKET s; BOOL poll; } *late = arg;
    WSAPOLLFD fd = { late->s, POLLOUT };
    struct timeval wait = { 20, 0 };
    fd_set errors;

    FD_ZERO( &errors );
    FD_SET( late->s, &errors );
    if (late->poll) return WSAPoll( &fd, 1, 20000 ) == 1 && fd.revents & (POLLERR | POLLHUP);
    return select( 0, NULL, NULL, &errors, &wait ) == 1 && FD_ISSET( late->s, &errors );
}

static void op_late( void )
{
    struct { SOCKET s; BOOL poll; } late = { tcp(), rnd( 2 ) };
    int error = 0, len = sizeof(error);
    HANDLE thread;
    DWORD told;

    nonblocking( late.s, 1 );
    thread = CreateThread( NULL, 0, late_wait, &late, 0, NULL );
    Sleep( rnd( 20 ) );
    CHECK( connect( late.s, (const void *)nobody(), sizeof(struct sockaddr_in) ) == SOCKET_ERROR && ERR == WSAEWOULDBLOCK, ERR, late.poll );
    WaitForSingleObject( thread, INFINITE );
    CHECK( GetExitCodeThread( thread, &told ) && told, told, late.poll );
    CHECK( !getsockopt( late.s, SOL_SOCKET, SO_ERROR, (char *)&error, &len ) && error == WSAECONNREFUSED, error, late.poll );
    CloseHandle( thread );
    closesocket( late.s );
}

/* both ways at the same time on a completion port, many buffers, sends larger than the socket's own buffer */
static void op_duplex( void )
{
    enum { SIZE = 300000, PARTS = 5 };
    SOCKET s[2];
    HANDLE port = CreateIoCompletionPort( INVALID_HANDLE_VALUE, NULL, 0, 0 );
    unsigned char *out[2], *in[2];
    OVERLAPPED sends[2] = {{0}}, reads[2] = {{0}};
    OVERLAPPED_ENTRY entries[4];
    WSABUF buf[2][PARTS];
    DWORD got[2] = {0}, sent[2] = {0}, flags;
    ULONG n;

    couple( &s[0], &s[1] );
    for (int i = 0; i < 2; i++)
    {
        out[i] = malloc( SIZE );
        in[i] = malloc( SIZE );
        fill( out[i], SIZE, i + 5 );
        CreateIoCompletionPort( (HANDLE)s[i], port, i, 0 );
        for (int j = 0; j < PARTS; j++) buf[i][j].buf = (char *)out[i] + j * (SIZE / PARTS), buf[i][j].len = SIZE / PARTS;
    }
    for (int i = 0; i < 2; i++)
    {
        WSABUF first = { 1000 + rnd( 50000 ), (char *)in[i] };
        flags = 0;
        CHECK( PENDING( WSARecv( s[i], &first, 1, NULL, &flags, &reads[i], NULL ) ), ERR, i );
        CHECK( PENDING( WSASend( s[i], buf[i], PARTS, NULL, 0, &sends[i], NULL ) ), ERR, i );
    }
    while (got[0] < SIZE || got[1] < SIZE || !sent[0] || !sent[1])
    {
        if (!GetQueuedCompletionStatusEx( port, entries, 4, &n, 20000, FALSE ))
        {
            CHECK( 0, got[0], got[1] );
            break;
        }
        for (ULONG i = 0; i < n; i++)
        {
            int k = entries[i].lpCompletionKey;
            DWORD bytes = entries[i].dwNumberOfBytesTransferred;

            if (entries[i].lpOverlapped == &sends[k]) { sent[k] = bytes; continue; }
            CHECK( entries[i].lpOverlapped == &reads[k] && bytes, k, bytes );
            got[k] += bytes;
            if (got[k] < SIZE)
            {
                WSABUF next[2] = {{ min( SIZE - got[k], 1000 + rnd( 60000 ) ), (char *)in[k] + got[k] }};
                next[1].buf = next[0].buf + next[0].len;
                next[1].len = SIZE - got[k] - next[0].len;
                flags = 0;
                CHECK( PENDING( WSARecv( s[k], next, next[1].len ? 2 : 1, NULL, &flags, &reads[k], NULL ) ), ERR, got[k] );
            }
        }
    }
    CHECK( sent[0] == SIZE && sent[1] == SIZE, sent[0], sent[1] );
    CHECK( same( in[0], SIZE, 6 ) && same( in[1], SIZE, 5 ), got[0], got[1] );
    for (int i = 0; i < 2; i++) closesocket( s[i] ), free( out[i] ), free( in[i] );
    CloseHandle( port );
}

/* a completion that comes at once is not queued a second time when the program asked for that */
static void op_skip( void )
{
    SOCKET a, b;
    HANDLE port;
    char in[100];
    WSABUF buf = { sizeof(in), in };
    OVERLAPPED ov = {0}, *done;
    DWORD count = 0, flags = 0;
    ULONG_PTR key;
    int ret;

    couple( &a, &b );
    port = CreateIoCompletionPort( (HANDLE)a, NULL, 3, 0 );
    CHECK( SetFileCompletionNotificationModes( (HANDLE)a, FILE_SKIP_COMPLETION_PORT_ON_SUCCESS ), GetLastError(), 0 );
    CHECK( send( b, "12345", 5, 0 ) == 5, ERR, 0 );
    ret = WSARecv( a, &buf, 1, &count, &flags, &ov, NULL );
    if (!ret)
    {
        CHECK( count == 5, count, 0 );
        CHECK( !GetQueuedCompletionStatus( port, &count, &key, &done, rnd( 5 ) ) && GetLastError() == WAIT_TIMEOUT, count, GetLastError() );
    }
    else
    {
        CHECK( ERR == WSA_IO_PENDING, ERR, 0 );
        CHECK( GetQueuedCompletionStatus( port, &count, &key, &done, 20000 ) && count == 5 && key == 3, count, GetLastError() );
    }
    memset( &ov, 0, sizeof(ov) );
    flags = 0;
    CHECK( WSARecv( a, &buf, 1, &count, &flags, &ov, NULL ) && ERR == WSA_IO_PENDING, ERR, 0 );
    CHECK( send( b, "123", 3, 0 ) == 3, ERR, 0 );
    CHECK( GetQueuedCompletionStatus( port, &count, &key, &done, 20000 ) && count == 3 && done == &ov, count, GetLastError() );
    closesocket( a );
    closesocket( b );
    CloseHandle( port );
}

/* the other end is reset, closed or shut down while a receive waits */
static void op_reset( void )
{
    SOCKET a, b;
    char in[100];
    WSABUF buf = { sizeof(in), in };
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    LINGER hard = { 1, 0 };
    DWORD count = 0, flags = 0;
    int how = rnd( 3 );
    BOOL ret;

    couple( &a, &b );
    CHECK( WSARecv( a, &buf, 1, NULL, &flags, &ov, NULL ) && ERR == WSA_IO_PENDING, ERR, 0 );
    if (how == 0) CHECK( !setsockopt( b, SOL_SOCKET, SO_LINGER, (char *)&hard, sizeof(hard) ), ERR, 0 );
    if (how == 1) shutdown( b, SD_SEND ); else closesocket( b );
    CHECK( !WSAWaitForMultipleEvents( 1, &ov.hEvent, TRUE, 20000, FALSE ), how, 0 );
    ret = WSAGetOverlappedResult( a, &ov, &count, FALSE, &flags );
    if (how == 0)
    {
        CHECK( !ret && ERR == WSAECONNRESET, ERR, ret );
        CHECK( recv( a, in, 1, 0 ) == SOCKET_ERROR, ERR, 0 );
        CHECK( send( a, in, 1, 0 ) == SOCKET_ERROR, ERR, 0 );
    }
    else
    {
        CHECK( ret && !count, ERR, count );
        CHECK( recv( a, in, 1, 0 ) == 0, ERR, 0 );
    }
    if (how == 1)
    {
        CHECK( send( a, "late", 4, 0 ) == 4 && recv_all( b, in, 4 ) && !memcmp( in, "late", 4 ), ERR, 0 );
        CHECK( send( b, in, 1, 0 ) == SOCKET_ERROR && ERR == WSAESHUTDOWN, ERR, 0 );
        closesocket( b );
    }
    closesocket( a );
    CloseHandle( ov.hEvent );
}

/* A thread that comes late to a closed socket must not find a new one of another action under the same number, so
 * these two actions are alone while they do that. */
static SRWLOCK alone = SRWLOCK_INIT;

static DWORD WINAPI blocked_recv( void *arg )
{
    char in[10];
    int ret = recv( (SOCKET)arg, in, sizeof(in), 0 );
    return ret == SOCKET_ERROR ? WSAGetLastError() : ret;
}

static DWORD WINAPI blocked_accept( void *arg ) { return accept( (SOCKET)arg, NULL, NULL ) == INVALID_SOCKET ? WSAGetLastError() : 0; }

/* what waits on a socket while it is closed: a datagram or an accept (cancelled), a stream (aborted) */
static void op_closewait( void )
{
    struct sockaddr_in addr;
    SOCKET a, b = INVALID_SOCKET;
    char in[10];
    WSABUF buf = { sizeof(in), in };
    OVERLAPPED ov = {0}, *done;
    DWORD count, flags = 0, code = 0, stream = rnd( 2 );
    HANDLE port, thread;
    ULONG_PTR key;

    AcquireSRWLockShared( &alone );
    if (stream) couple( &a, &b );
    else a = bound( SOCK_DGRAM, &addr );
    port = CreateIoCompletionPort( (HANDLE)a, NULL, 5, 0 );
    CHECK( WSARecv( a, &buf, 1, NULL, &flags, &ov, NULL ) && ERR == WSA_IO_PENDING, ERR, stream );
    closesocket( a );
    CHECK( !GetQueuedCompletionStatus( port, &count, &key, &done, 20000 ) && done == &ov && key == 5, key, stream );
    CHECK( GetLastError() == (stream ? ERROR_CONNECTION_ABORTED : ERROR_OPERATION_ABORTED), GetLastError(), stream );
    CloseHandle( port );
    if (stream) closesocket( b );
    ReleaseSRWLockShared( &alone );

    /* the thread may also be late, then the socket is no socket any more */
    AcquireSRWLockExclusive( &alone );
    a = stream ? listening( &addr ) : bound( SOCK_DGRAM, &addr );
    thread = CreateThread( NULL, 0, stream ? blocked_accept : blocked_recv, (void *)a, 0, NULL );
    if (rnd( 2 )) Sleep( rnd( 3 ) );
    closesocket( a );
    CHECK( !WaitForSingleObject( thread, 20000 ) && GetExitCodeThread( thread, &code ), 0, 0 );
    CHECK( code == WSAEINTR || code == WSAENOTSOCK, code, stream );
    CloseHandle( thread );
    ReleaseSRWLockExclusive( &alone );
}

/* one thread sits in recv, another one closes the socket */
static void op_close( void )
{
    SOCKET a, b;
    HANDLE thread;
    DWORD code = 0;

    AcquireSRWLockExclusive( &alone );
    couple( &a, &b );
    thread = CreateThread( NULL, 0, blocked_recv, (void *)a, 0, NULL );
    if (rnd( 2 )) Sleep( rnd( 3 ) );
    closesocket( a );
    CHECK( !WaitForSingleObject( thread, 20000 ) && GetExitCodeThread( thread, &code ), 0, 0 );
    CHECK( code == WSAECONNABORTED || code == WSAENOTSOCK, code, 0 );
    CloseHandle( thread );
    closesocket( b );
    ReleaseSRWLockExclusive( &alone );
}

/* a non-blocking sender that fills the buffer and waits for FD_WRITE */
static void op_fdwrite( void )
{
    enum { SIZE = 400000 };
    SOCKET a, b;
    WSAEVENT event = WSACreateEvent();
    WSANETWORKEVENTS events;
    unsigned char *out = malloc( SIZE ), *in = malloc( SIZE );
    int sent = 0, got = 0, ret, waits = 0;

    couple( &a, &b );
    fill( out, SIZE, 77 );
    CHECK( !WSAEventSelect( a, event, FD_WRITE | FD_CLOSE ), ERR, 0 );
    nonblocking( b, 1 );
    while (got < SIZE)
    {
        while (sent < SIZE && (ret = send( a, (char *)out + sent, min( SIZE - sent, 1 + rnd( 70000 ) ), 0 )) > 0) sent += ret;
        if (sent < SIZE) CHECK( ret == SOCKET_ERROR && ERR == WSAEWOULDBLOCK, ERR, sent );
        if (sent < SIZE) CHECK( !WSAEnumNetworkEvents( a, event, &events ), ERR, 0 );
        while ((ret = recv( b, (char *)in + got, SIZE - got, 0 )) > 0) got += ret;
        CHECK( got == SIZE || (ret == SOCKET_ERROR && ERR == WSAEWOULDBLOCK), ERR, got );
        if (sent == SIZE) { if (got < SIZE) Sleep( 0 ); continue; }
        /* the reader took everything, so there is room again */
        if (WSAWaitForMultipleEvents( 1, &event, FALSE, 20000, FALSE ))
        {
            CHECK( 0, sent, got );
            break;
        }
        CHECK( !WSAEnumNetworkEvents( a, event, &events ) && (events.lNetworkEvents & FD_WRITE), events.lNetworkEvents, waits );
        waits++;
    }
    CHECK( got != SIZE || same( in, SIZE, 77 ), got, sent );
    free( out );
    free( in );
    closesocket( a );
    closesocket( b );
    WSACloseEvent( event );
}

/* datagrams: order, sizes, one that is too long for the buffer, one that waits, peeking, timeouts */
static void op_udp( void )
{
    struct sockaddr_in to, from, me;
    SOCKET a = bound( SOCK_DGRAM, &me ), b = bound( SOCK_DGRAM, &to );
    char out[1400], in[1400];
    WSABUF buf = { sizeof(in), in };
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    DWORD count = 0, flags = 0, start, limit = 30;
    int len = sizeof(from), ret, sizes[20];
    u_long avail = 0;

    fill( (void *)out, sizeof(out), 3 );
    CHECK( WSARecvFrom( b, &buf, 1, NULL, &flags, (void *)&from, &len, &ov, NULL ) && ERR == WSA_IO_PENDING, ERR, 0 );
    CHECK( sendto( a, out, 500, 0, (void *)&to, sizeof(to) ) == 500, ERR, 0 );
    CHECK( !WSAWaitForMultipleEvents( 1, &ov.hEvent, TRUE, 20000, FALSE ), 0, 0 );
    CHECK( WSAGetOverlappedResult( b, &ov, &count, FALSE, &flags ) && count == 500 && same( (void *)in, 500, 3 ), ERR, count );
    CHECK( from.sin_port == me.sin_port && len == sizeof(from), from.sin_port, len );

    for (int i = 0; i < 20; i++)
    {
        sizes[i] = rnd( sizeof(out) );
        CHECK( sendto( a, out, sizes[i], 0, (void *)&to, sizeof(to) ) == sizes[i], ERR, sizes[i] );
    }
    for (int i = 0; i < 20; i++)
    {
        if (!rnd( 4 )) CHECK( recv( b, in, sizeof(in), MSG_PEEK ) == sizes[i], ERR, sizes[i] );
        if (i == 7 && sizes[i] > 10)
        {
            CHECK( recvfrom( b, in, 10, 0, NULL, NULL ) == SOCKET_ERROR && ERR == WSAEMSGSIZE && same( (void *)in, 10, 3 ), ERR, sizes[i] );
            continue;
        }
        len = sizeof(from);
        ret = recvfrom( b, in, sizeof(in), 0, (void *)&from, &len );
        CHECK( ret == sizes[i] && same( (void *)in, ret, 3 ), ret, sizes[i] );
    }
    CHECK( !ioctlsocket( b, FIONREAD, &avail ) && !avail, avail, 0 );
    CHECK( !setsockopt( b, SOL_SOCKET, SO_RCVTIMEO, (char *)&limit, sizeof(limit) ), ERR, 0 );
    start = GetTickCount();
    CHECK( recv( b, in, 1, 0 ) == SOCKET_ERROR && ERR == WSAETIMEDOUT, ERR, 0 );
    CHECK( GetTickCount() - start >= 15, GetTickCount() - start, 0 );
    closesocket( a );
    closesocket( b );
    CloseHandle( ov.hEvent );
}

struct tpio { HANDLE done; DWORD count, error; };
static void CALLBACK tpio_done( TP_CALLBACK_INSTANCE *inst, void *ctx, void *ov, ULONG error, ULONG_PTR count, TP_IO *io )
{
    struct tpio *t = ctx;
    t->count = count;
    t->error = error;
    SetEvent( t->done );
}

/* sockets in the thread pool */
static void op_tpio( void )
{
    struct tpio t = { CreateEventW( NULL, FALSE, FALSE, NULL ) };
    SOCKET a, b;
    TP_IO *io;
    char in[100];
    WSABUF buf = { sizeof(in), in };
    OVERLAPPED ov;
    DWORD flags;

    couple( &a, &b );
    io = CreateThreadpoolIo( (HANDLE)a, tpio_done, &t, NULL );
    CHECK( io, GetLastError(), 0 );
    for (int i = 1; i < 6; i++)
    {
        memset( &ov, 0, sizeof(ov) );
        flags = 0;
        StartThreadpoolIo( io );
        if (WSARecv( a, &buf, 1, NULL, &flags, &ov, NULL ) && ERR != WSA_IO_PENDING) CancelThreadpoolIo( io ), bad( "WSARecv", ERR, i );
        if (i == 5) CHECK( CancelIoEx( (HANDLE)a, &ov ), GetLastError(), 0 );
        else CHECK( send( b, "123456789", i, 0 ) == i, ERR, i );
        CHECK( !WaitForSingleObject( t.done, 20000 ), i, 0 );
        CHECK( i == 5 ? t.error == ERROR_OPERATION_ABORTED : !t.error && t.count == i, t.error, t.count );
    }
    closesocket( a );
    WaitForThreadpoolIoCallbacks( io, FALSE );
    CloseThreadpoolIo( io );
    closesocket( b );
    CloseHandle( t.done );
}

/* a file sent with TransmitFile */
static void op_transmit( void )
{
    enum { SIZE = 90000 };
    char path[MAX_PATH], head[] = "head", tail[] = "tail";
    TRANSMIT_FILE_BUFFERS around = { head, 4, tail, 4 };
    unsigned char *data = malloc( SIZE + 8 );
    OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    DWORD count = 0, flags;
    SOCKET a, b;
    HANDLE file;

    sprintf( path, "%s\\transmit", self->dir );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE | DELETE, FILE_SHARE_DELETE, NULL, CREATE_ALWAYS, FILE_FLAG_DELETE_ON_CLOSE, NULL );
    CHECK( file != INVALID_HANDLE_VALUE, GetLastError(), 0 );
    fill( data, SIZE, 9 );
    CHECK( WriteFile( file, data, SIZE, &count, NULL ) && count == SIZE, GetLastError(), count );
    SetFilePointer( file, 0, NULL, FILE_BEGIN );
    couple( &a, &b );
    CHECK( TransmitFile( a, file, 0, 0, &ov, &around, 0 ) || ERR == WSA_IO_PENDING, ERR, 0 );
    memset( data, 0, SIZE );
    CHECK( recv_all( b, data, SIZE + 8 ), ERR, 0 );
    CHECK( !memcmp( data, "head", 4 ) && same( data + 4, SIZE, 9 ) && !memcmp( data + SIZE + 4, "tail", 4 ), 0, 0 );
    CHECK( !WSAWaitForMultipleEvents( 1, &ov.hEvent, TRUE, 20000, FALSE ), 0, 0 );
    CHECK( WSAGetOverlappedResult( a, &ov, &count, FALSE, &flags ) && count == SIZE + 8, ERR, count );
    CloseHandle( file );
    closesocket( a );
    closesocket( b );
    CloseHandle( ov.hEvent );
    free( data );
}

struct name { OVERLAPPED ov; HANDLE done; };
static void CALLBACK name_found( DWORD error, DWORD bytes, OVERLAPPED *ov ) { SetEvent( CONTAINING_RECORD( ov, struct name, ov )->done ); }

/* names and addresses, also asked for in the background */
static void op_names( void )
{
    ADDRINFOW *list, hints = { .ai_family = AF_INET, .ai_socktype = SOCK_STREAM };
    ADDRINFOEXW *found = NULL, wanted = { .ai_family = AF_INET };
    struct sockaddr_in *sin;
    struct name name = { .done = CreateEventW( NULL, TRUE, FALSE, NULL ) };
    BOOL routine = rnd( 2 );
    WCHAR text[60], port[8];
    HANDLE cancel;
    DWORD len = ARRAYSIZE(text);
    int ret;

    swprintf( port, 8, L"%u", 1 + rnd( 60000 ) );
    ret = GetAddrInfoW( L"localhost", port, &hints, &list );
    CHECK( !ret && list, ret, 0 );
    if (!ret)
    {
        sin = (void *)list->ai_addr;
        CHECK( sin->sin_family == AF_INET && ntohs( sin->sin_port ) == _wtoi( port ) && sin->sin_addr.s_addr == htonl( INADDR_LOOPBACK ), sin->sin_addr.s_addr, sin->sin_port );
        CHECK( !WSAAddressToStringW( list->ai_addr, list->ai_addrlen, NULL, text, &len ) && !wcsncmp( text, L"127.0.0.1:", 10 ), ERR, len );
        FreeAddrInfoW( list );
    }
    if (!routine) name.ov.hEvent = name.done;
    ret = GetAddrInfoExW( L"localhost", port, NS_DNS, NULL, &wanted, &found, NULL, &name.ov, routine ? name_found : NULL, &cancel );
    CHECK( ret == WSA_IO_PENDING || !ret, ret, routine );
    if (ret == WSA_IO_PENDING)
    {
        CHECK( !WaitForSingleObject( name.done, 25000 ), routine, 0 );
        ret = name_result( &name.ov );
    }
    CHECK( !ret && found && ((struct sockaddr_in *)found->ai_addr)->sin_addr.s_addr == htonl( INADDR_LOOPBACK ), ret, routine );
    if (found) FreeAddrInfoExW( found );
    CloseHandle( name.done );
}

/* a listener with connections nobody has taken yet goes away */
static void op_backlog( void )
{
    struct sockaddr_in addr;
    SOCKET listener = listening( &addr ), a[4];
    char c;

    for (int i = 0; i < 4; i++)
    {
        a[i] = tcp();
        CHECK( !connect( a[i], (void *)&addr, sizeof(addr) ), ERR, i );
        CHECK( send( a[i], "x", 1, 0 ) == 1, ERR, i );
    }
    if (rnd( 2 ))
    {
        SOCKET b = accept( listener, NULL, NULL );
        CHECK( b != INVALID_SOCKET && recv( b, &c, 1, 0 ) == 1 && c == 'x', ERR, c );
        closesocket( b );
        CHECK( recv( a[0], &c, 1, 0 ) <= 0, ERR, 0 );
    }
    closesocket( listener );
    for (int i = 0; i < 4; i++)
    {
        CHECK( recv( a[i], &c, 1, 0 ) <= 0, ERR, i );
        closesocket( a[i] );
    }
}

#define SHARED( name ) static void do_##name( void ) { AcquireSRWLockShared( &alone ); op_##name(); ReleaseSRWLockShared( &alone ); }
SHARED( acceptex ) SHARED( refused ) SHARED( again ) SHARED( late ) SHARED( duplex ) SHARED( skip ) SHARED( reset ) SHARED( fdwrite ) SHARED( udp )
SHARED( tpio ) SHARED( transmit ) SHARED( names ) SHARED( backlog )

static const struct storm_op ops[] =
{
    { "acceptex", do_acceptex }, { "refused", do_refused }, { "again", do_again }, { "late", do_late }, { "duplex", do_duplex }, { "skip", do_skip }, { "reset", do_reset },
    { "close", op_close }, { "closewait", op_closewait }, { "fdwrite", do_fdwrite }, { "udp", do_udp }, { "tpio", do_tpio },
    { "transmit", do_transmit }, { "names", do_names }, { "backlog", do_backlog },
};

int main( int argc, char **argv )
{
    static const struct { GUID guid; void *func; } wanted[] =
    {
        { WSAID_CONNECTEX, &connect_ex }, { WSAID_DISCONNECTEX, &disconnect_ex }, { WSAID_ACCEPTEX, &accept_ex },
        { WSAID_GETACCEPTEXSOCKADDRS, &accept_ex_names },
    };
    WSADATA wsa;
    DWORD count;
    SOCKET s;

    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    if (WSAStartup( MAKEWORD( 2, 2 ), &wsa )) return 4;
    name_result = (void *)GetProcAddress( GetModuleHandleW( L"ws2_32" ), "GetAddrInfoExOverlappedResult" );
    s = tcp();
    for (int i = 0; i < ARRAYSIZE(wanted); i++)
        if (WSAIoctl( s, SIO_GET_EXTENSION_FUNCTION_POINTER, (void *)&wanted[i].guid, sizeof(GUID), wanted[i].func, sizeof(void *), &count, NULL, NULL )) return 4;
    closesocket( s );
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
