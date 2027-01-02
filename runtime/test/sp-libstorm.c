/* sp-libstorm.exe [seconds [threads [seed [op,op,... or -op,op,...]]]]: the libraries that the other storms leave out, used by
 * a few threads at once: media foundation's work queues, timers, events and samples (videos), directwrite (text in
 * the official launcher), web sockets, name lookups, lists of processes and modules while they change, window event hooks, the
 * input method, gdi+ and function tables made at run time (v8, .net). Exit codes: sp-storm.h.
 * x86_64-w64-mingw32-gcc -O2 -static -o sp-libstorm.exe sp-libstorm.c -lws2_32 -lwinhttp -lmfplat -lmfuuid -lgdiplus -limm32 -lcrypt32 -lole32 -luuid -luser32 -lgdi32 -ladvapi32 */
#define COBJMACROS
#include <winsock2.h>
#include <ws2tcpip.h>
#include "sp-storm.h"
#include <initguid.h>
#include <winhttp.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mferror.h>
#include <tlhelp32.h>
#include <imm.h>
#include <wincrypt.h>

/* ---- media foundation ---- */
struct callback
{
    IMFAsyncCallback iface;
    LONG ref, calls, bad;
    IMFMediaEventQueue *queue;  /* for get_event */
    DWORD own;                  /* a work queue that goes with the last reference, as in microsoft's samples */
    LONG *gone;
    HANDLE done;
};
static HRESULT WINAPI cb_qi( IMFAsyncCallback *iface, REFIID iid, void **out )
{
    if (IsEqualGUID( iid, &IID_IUnknown ) || IsEqualGUID( iid, &IID_IMFAsyncCallback )) { *out = iface; IMFAsyncCallback_AddRef( iface ); return S_OK; }
    *out = NULL;
    return E_NOINTERFACE;
}
static ULONG WINAPI cb_addref( IMFAsyncCallback *iface ) { return InterlockedIncrement( &((struct callback *)iface)->ref ); }
static ULONG WINAPI cb_release( IMFAsyncCallback *iface )
{
    struct callback *cb = (struct callback *)iface;
    LONG ref = InterlockedDecrement( &cb->ref );

    if (!ref)
    {
        if (cb->own) MFUnlockWorkQueue( cb->own );
        if (cb->gone) InterlockedExchange( cb->gone, 1 );
        CloseHandle( cb->done );
        memset( cb, 0xdd, sizeof(*cb) );
        free( cb );
    }
    return ref;
}
static HRESULT WINAPI cb_params( IMFAsyncCallback *iface, DWORD *flags, DWORD *queue ) { return E_NOTIMPL; }
static HRESULT WINAPI cb_invoke( IMFAsyncCallback *iface, IMFAsyncResult *result )
{
    struct callback *cb = (struct callback *)iface;
    IUnknown *state = NULL;

    if (cb->queue)
    {
        IMFMediaEvent *event;
        MediaEventType type = 0;

        if (!IMFMediaEventQueue_EndGetEvent( cb->queue, result, &event ))
        {
            IMFMediaEvent_GetType( event, &type );
            IMFMediaEvent_Release( event );
            if (type != MEEndOfStream) { InterlockedIncrement( &cb->calls ); IMFMediaEventQueue_BeginGetEvent( cb->queue, iface, NULL ); return S_OK; }
        }
        SetEvent( cb->done );
        return S_OK;
    }
    if (!IMFAsyncResult_GetState( result, &state ))
    {
        if (state != (IUnknown *)iface) InterlockedIncrement( &cb->bad );
        IUnknown_Release( state );
    }
    InterlockedIncrement( &cb->calls );
    SetEvent( cb->done );
    return S_OK;
}
static IMFAsyncCallbackVtbl cb_vtbl = { cb_qi, cb_addref, cb_release, cb_params, cb_invoke };
static struct callback *new_callback( IMFMediaEventQueue *queue )
{
    struct callback *cb = calloc( 1, sizeof(*cb) );

    cb->iface.lpVtbl = &cb_vtbl;
    cb->ref = 1;
    cb->queue = queue;
    cb->done = CreateEventW( NULL, queue != NULL, FALSE, NULL );
    return cb;
}
/* wait for all the library's references to go */
static BOOL let_go( struct callback *cb )
{
    for (int i = 0; i < 20000 && cb->ref > 1; i++) Sleep( i > 50 );
    return cb->ref == 1;
}

static const DWORD queues[] = { MFASYNC_CALLBACK_QUEUE_STANDARD, MFASYNC_CALLBACK_QUEUE_RT, MFASYNC_CALLBACK_QUEUE_IO, MFASYNC_CALLBACK_QUEUE_LONG_FUNCTION, MFASYNC_CALLBACK_QUEUE_MULTITHREADED };

static void work_items( int own )   /* as many calls as items */
{
    struct callback *cb = new_callback( NULL );
    DWORD queue = queues[rnd( ARRAYSIZE(queues) )];
    int count = 1 + rnd( 30 );
    HRESULT hr;

    if (own == 1) CHECK( !(hr = MFAllocateWorkQueueEx( rnd( 2 ) ? MF_STANDARD_WORKQUEUE : MF_MULTITHREADED_WORKQUEUE, &queue )), hr, 0 );
    else if (own == 2) CHECK( !(hr = MFAllocateSerialWorkQueue( queue, &queue )), hr, 0 );
    for (int i = 0; i < count; i++) CHECK( !(hr = MFPutWorkItem( queue, &cb->iface, (IUnknown *)cb )), hr, queue );
    if (own && rnd( 3 ) == 0)   /* nobody waits, the last call ends the queue that it runs on */
    {
        LONG gone = 0;

        cb->gone = &gone;
        cb->own = queue;
        IMFAsyncCallback_Release( &cb->iface );
        for (int i = 0; i < 20000 && !gone; i++) Sleep( i > 50 );
        CHECK( gone, own, count );
        if (!gone) TerminateProcess( GetCurrentProcess(), 1 );   /* it still has the address */
        return;
    }
    while (cb->calls < count && !WaitForSingleObject( cb->done, 20000 )) ;
    if (own && rnd( 2 ))   /* end the queue as soon as the last call was there */
    {
        CHECK( !(hr = MFUnlockWorkQueue( queue )), hr, queue );
        own = 0;
    }
    CHECK( let_go( cb ), cb->ref, cb->calls );
    CHECK( cb->calls == count && !cb->bad, cb->calls, count );
    if (own) CHECK( !(hr = MFUnlockWorkQueue( queue )), hr, queue );
    IMFAsyncCallback_Release( &cb->iface );
}

static void op_mfwork( void ) { work_items( 0 ); }
static void op_mfown( void ) { work_items( 1 ); }
static void op_mfserial( void ) { work_items( 2 ); }

static void op_mftimer( void )  /* a timer fires once or was cancelled, never both and never neither */
{
    struct callback *cb[6];
    MFWORKITEM_KEY keys[6];
    int cancelled[6];
    HRESULT hr;

    for (int i = 0; i < 6; i++)
    {
        cb[i] = new_callback( NULL );
        CHECK( !(hr = MFScheduleWorkItem( &cb[i]->iface, (IUnknown *)cb[i], -(INT64)rnd( 12 ), &keys[i] )), hr, i );
    }
    Sleep( rnd( 8 ) );
    for (int i = 0; i < 6; i++)
    {
        if (rnd( 2 )) { cancelled[i] = -1; continue; }
        hr = MFCancelWorkItem( keys[i] );
        CHECK( !hr || hr == MF_E_NOT_FOUND, hr, i );
        cancelled[i] = !hr;
    }
    for (int i = 0; i < 6; i++)
    {
        if (cancelled[i] != 1) CHECK( !WaitForSingleObject( cb[i]->done, 20000 ), i, cb[i]->calls );
        CHECK( let_go( cb[i] ), cb[i]->ref, cancelled[i] );
        CHECK( cb[i]->calls == (cancelled[i] != 1), cb[i]->calls, cancelled[i] );
        IMFAsyncCallback_Release( &cb[i]->iface );
    }
}

static void op_mfwait( void )   /* a waiting work item hears of its event or that it was cancelled, one of them */
{
    struct callback *cb = new_callback( NULL );
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    IMFAsyncResult *result;
    MFWORKITEM_KEY key;
    BOOL cancel = rnd( 2 );
    HRESULT hr;

    CHECK( !(hr = MFCreateAsyncResult( NULL, &cb->iface, (IUnknown *)cb, &result )), hr, 0 );
    CHECK( !(hr = MFPutWaitingWorkItem( event, rnd( 3 ), result, &key )), hr, 0 );
    if (rnd( 2 )) Sleep( 0 );
    if (!cancel)
    {
        SetEvent( event );
        CHECK( !WaitForSingleObject( cb->done, 20000 ), cb->calls, 0 );
    }
    else
    {
        CHECK( !(hr = MFCancelWorkItem( key )), hr, 0 );
        CHECK( !WaitForSingleObject( cb->done, 20000 ), cb->calls, 1 );
    }
    CHECK( (hr = IMFAsyncResult_GetStatus( result )) == (cancel ? MF_E_OPERATION_CANCELLED : S_OK), hr, cancel );
    IMFAsyncResult_Release( result );
    CHECK( let_go( cb ), cb->ref, cancel );
    CHECK( cb->calls == 1 && !cb->bad, cb->calls, cancel );
    CloseHandle( event );
    IMFAsyncCallback_Release( &cb->iface );
}

struct pool_wait { HANDLE done; LONG calls; };
static void CALLBACK pool_wait( PTP_CALLBACK_INSTANCE instance, void *arg, PTP_WAIT wait, TP_WAIT_RESULT res )
{
    struct pool_wait *w = arg;
    InterlockedIncrement( &w->calls );
    SetEvent( w->done );
}
static void op_poolwait( void )   /* other waits that are given up must not take the signal of this one */
{
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    struct pool_wait w = { CreateEventW( NULL, FALSE, FALSE, NULL ) };
    PTP_WAIT wait = CreateThreadpoolWait( pool_wait, &w, NULL );
    int given_up = 0;

    CHECK( wait, 0, 0 );
    for (int i = 0; i < 4; i++)
    {
        LONG calls = w.calls;

        SetThreadpoolWait( wait, event, NULL );
        if (rnd( 2 )) Sleep( 0 );
        if (rnd( 2 )) { SetThreadpoolWait( wait, NULL, NULL ); given_up++; continue; }
        SetEvent( event );
        if (WaitForSingleObject( w.done, 10000 ))   /* slow, or lost? who took the signal? */
        {
            LONG ran = w.calls - calls, left = !WaitForSingleObject( event, 0 ), late = WaitForSingleObject( w.done, 8000 );

            printf( "poolwait %d: %d given up before, signal %s, callback ran %ld times, now %ld, done %s\n", i, given_up,
                    left ? "still there" : "gone", ran, w.calls - calls, late ? "never" : "late" );
            CHECK( !"the callback of a wait did not come", i, given_up );
        }
    }
    SetThreadpoolWait( wait, NULL, NULL );
    WaitForThreadpoolWaitCallbacks( wait, TRUE );
    CloseThreadpoolWait( wait );
    CloseHandle( event );
    CloseHandle( w.done );
}

static void op_mfevents( void )
{
    IMFMediaEventQueue *queue;
    struct callback *cb;
    int count = rnd( 20 );
    HRESULT hr;

    CHECK( !(hr = MFCreateEventQueue( &queue )), hr, 0 );
    cb = new_callback( queue );
    if (rnd( 2 )) CHECK( !(hr = IMFMediaEventQueue_BeginGetEvent( queue, &cb->iface, NULL )), hr, 0 );
    else
    {
        IMFMediaEvent *event;
        CHECK( (hr = IMFMediaEventQueue_GetEvent( queue, MF_EVENT_FLAG_NO_WAIT, &event )) == MF_E_NO_EVENTS_AVAILABLE, hr, 0 );
        CHECK( !(hr = IMFMediaEventQueue_BeginGetEvent( queue, &cb->iface, NULL )), hr, 0 );
    }
    for (int i = 0; i < count; i++) CHECK( !(hr = IMFMediaEventQueue_QueueEventParamVar( queue, MEMediaSample, &GUID_NULL, S_OK, NULL )), hr, i );
    if (rnd( 4 ))
    {
        CHECK( !(hr = IMFMediaEventQueue_QueueEventParamVar( queue, MEEndOfStream, &GUID_NULL, S_OK, NULL )), hr, 0 );
        CHECK( !WaitForSingleObject( cb->done, 20000 ), cb->calls, count );
        CHECK( cb->calls == count, cb->calls, count );
        IMFMediaEventQueue_Shutdown( queue );
    }
    else   /* shut down in the middle */
    {
        IMFMediaEventQueue_Shutdown( queue );
        CHECK( cb->calls <= count, cb->calls, count );
    }
    CHECK( let_go( cb ), cb->ref, count );
    CHECK( !IMFMediaEventQueue_Release( queue ), 0, 0 );
    IMFAsyncCallback_Release( &cb->iface );
}

static void op_mfsample( void )
{
    IMFSample *sample;
    IMFMediaBuffer *buffer, *all;
    IMFMediaType *type, *copy;
    DWORD total = 0, len, max;
    int count = 1 + rnd( 4 );
    UINT64 size = 0;
    HRESULT hr;
    BYTE *data;
    BOOL same;
    BYTE fill = rnd( 256 );
    DWORD flags;

    CHECK( !(hr = MFCreateSample( &sample )), hr, 0 );
    for (int i = 0; i < count; i++)
    {
        len = 1 + rnd( 70000 );
        CHECK( !(hr = MFCreateAlignedMemoryBuffer( len, MF_64_BYTE_ALIGNMENT, &buffer )), hr, len );
        CHECK( !(hr = IMFMediaBuffer_Lock( buffer, &data, &max, NULL )), hr, 0 );
        CHECK( !((ULONG_PTR)data & 63) && max >= len, data, max );
        memset( data, fill + i, len );
        IMFMediaBuffer_Unlock( buffer );
        IMFMediaBuffer_SetCurrentLength( buffer, len );
        IMFSample_AddBuffer( sample, buffer );
        IMFMediaBuffer_Release( buffer );
        total += len;
    }
    CHECK( !(hr = IMFSample_ConvertToContiguousBuffer( sample, &all )), hr, 0 );
    CHECK( !(hr = IMFMediaBuffer_Lock( all, &data, NULL, &len )), hr, 0 );
    CHECK( len == total && data[0] == fill && data[len - 1] == (BYTE)(fill + count - 1), len, total );
    IMFMediaBuffer_Unlock( all );
    IMFMediaBuffer_Release( all );
    CHECK( !IMFSample_Release( sample ), 0, 0 );

    MFCreateMediaType( &type );
    MFCreateMediaType( &copy );
    IMFMediaType_SetGUID( type, &MF_MT_MAJOR_TYPE, &MFMediaType_Video );
    IMFMediaType_SetGUID( type, &MF_MT_SUBTYPE, &MFVideoFormat_NV12 );
    IMFMediaType_SetUINT64( type, &MF_MT_FRAME_SIZE, (UINT64)1920 << 32 | self->id );
    CHECK( !(hr = IMFMediaType_CopyAllItems( type, (IMFAttributes *)copy )), hr, 0 );
    CHECK( !(hr = IMFMediaType_GetUINT64( copy, &MF_MT_FRAME_SIZE, &size )) && (DWORD)size == self->id, hr, size );
    CHECK( !(hr = IMFMediaType_Compare( type, (IMFAttributes *)copy, MF_ATTRIBUTES_MATCH_ALL_ITEMS, &same )) && same, hr, same );
    CHECK( !(hr = IMFMediaType_IsEqual( type, copy, &flags )), hr, flags );
    CHECK( !IMFMediaType_Release( type ) && !IMFMediaType_Release( copy ), 0, 0 );
}

static void op_mfstart( void )  /* a player that starts and stops while another one runs */
{
    HRESULT hr;

    CHECK( !(hr = MFStartup( MF_VERSION, MFSTARTUP_LITE )), hr, 0 );
    if (rnd( 2 )) op_mfwork();
    CHECK( !(hr = MFShutdown()), hr, 0 );
}

/* ---- directwrite, in C++ only headers: the few methods by their place ---- */
static HRESULT (WINAPI *pDWriteCreateFactory)( int, REFIID, void ** );
DEFINE_GUID( iid_dwfactory, 0xb859ee5a, 0xd838, 0x4b5b, 0xa2, 0xe8, 0x1a, 0xdc, 0x7d, 0x93, 0xdb, 0x48 );
#define VT( obj, n ) (((void ***)(obj))[0][n])
#define REL( obj ) ((ULONG (WINAPI *)( void * ))VT( obj, 2 ))( obj )
static void *dw_shared;
struct dw_metrics { float left, top, width, trail_width, height, layout_width, layout_height; UINT32 bidi, lines; };

static void op_dwrite( void )
{
    static const WCHAR *const words[] = { L"Silver Palace", L"\xc2e4\xbc84 \xd330\xb9ac\xc2a4 \xac8c\xc784 \xc2dc\xc791", L"\x9280\x4e4b\x5bae\x6bbf 123", L"" };
    const WCHAR *text = words[rnd( 4 )];
    void *factory = dw_shared, *format = NULL, *layout = NULL, *fonts = NULL;
    struct dw_metrics a, b;
    UINT32 families;
    HRESULT hr;
    int own = rnd( 4 ) == 0;

    if (!pDWriteCreateFactory) return;
    if (own) CHECK( !(hr = pDWriteCreateFactory( 1 /* isolated */, &iid_dwfactory, &factory )), hr, 0 );
    CHECK( !(hr = ((HRESULT (WINAPI *)( void *, void **, BOOL ))VT( factory, 3 ))( factory, &fonts, FALSE )), hr, 0 );
    if (fonts)
    {
        families = ((UINT32 (WINAPI *)( void * ))VT( fonts, 3 ))( fonts );
        CHECK( families < 10000, families, 0 );
        REL( fonts );
    }
    CHECK( !(hr = ((HRESULT (WINAPI *)( void *, const WCHAR *, void *, int, int, int, float, const WCHAR *, void ** ))VT( factory, 15 ))
                  ( factory, rnd( 2 ) ? L"Tahoma" : L"Malgun Gothic", NULL, 400, 0, 5, 10 + rnd( 20 ), L"ko-kr", &format )), hr, 0 );
    if (format)
    {
        float width = 20 + rnd( 400 );

        CHECK( !(hr = ((HRESULT (WINAPI *)( void *, const WCHAR *, UINT32, void *, float, float, void ** ))VT( factory, 18 ))
                      ( factory, text, lstrlenW( text ), format, width, 200.0f, &layout )), hr, 0 );
        if (layout)
        {
            memset( &a, 0, sizeof(a) ); memset( &b, 1, sizeof(b) );
            CHECK( !(hr = ((HRESULT (WINAPI *)( void *, struct dw_metrics * ))VT( layout, 60 ))( layout, &a )), hr, 0 );
            CHECK( !(hr = ((HRESULT (WINAPI *)( void *, struct dw_metrics * ))VT( layout, 60 ))( layout, &b )), hr, 0 );
            CHECK( a.layout_width == width && a.width == b.width && a.height == b.height && a.lines >= 1, a.width, b.width );
            CHECK( !REL( layout ), 0, 0 );
        }
        CHECK( !REL( format ), 0, 0 );
    }
    if (own) REL( factory );
}

/* ---- names ---- */
INT WSAAPI GetAddrInfoExOverlappedResult( OVERLAPPED * );
static void op_names( void )
{
    struct addrinfo hints = { .ai_socktype = SOCK_STREAM }, *res = NULL;
    char host[300], serv[32], port[8];
    int ret, which = rnd( 4 );

    sprintf( port, "%u", 1 + rnd( 65000 ) );
    if (which == 0)
    {
        ret = getaddrinfo( "localhost", port, &hints, &res );
        CHECK( !ret && res, ret, 0 );
        if (!ret && res)
        {
            CHECK( ntohs( ((struct sockaddr_in *)res->ai_addr)->sin_port ) == atoi( port ), 0, 0 );
            CHECK( !(ret = getnameinfo( res->ai_addr, res->ai_addrlen, host, sizeof(host), serv, sizeof(serv), NI_NUMERICHOST | NI_NUMERICSERV )), ret, 0 );
            CHECK( atoi( serv ) == atoi( port ), 0, 0 );
        }
    }
    else if (which == 1)
    {
        hints.ai_flags = AI_NUMERICHOST;
        ret = getaddrinfo( "127.0.0.1", port, &hints, &res );
        CHECK( !ret && res && ((struct sockaddr_in *)res->ai_addr)->sin_addr.s_addr == htonl( INADDR_LOOPBACK ), ret, 0 );
    }
    else if (which == 2)
    {
        struct hostent *ent = gethostbyname( "localhost" );
        CHECK( ent && ent->h_length == 4 && *(DWORD *)ent->h_addr == htonl( INADDR_LOOPBACK ), WSAGetLastError(), 0 );
    }
    else
    {
        OVERLAPPED ov = { .hEvent = CreateEventW( NULL, TRUE, FALSE, NULL ) };
        ADDRINFOEXW *wres = NULL;
        ret = GetAddrInfoExW( L"localhost", L"80", NS_DNS, NULL, NULL, &wres, NULL, &ov, NULL, NULL );
        CHECK( !ret || ret == WSA_IO_PENDING, ret, 0 );
        if (ret == WSA_IO_PENDING)
        {
            CHECK( !WaitForSingleObject( ov.hEvent, 20000 ), 0, 0 );
            CHECK( !(ret = GetAddrInfoExOverlappedResult( &ov )) && wres, ret, 0 );
        }
        if (wres) FreeAddrInfoExW( wres );
        CloseHandle( ov.hEvent );
    }
    if (res) freeaddrinfo( res );
}

/* ---- web sockets: a server that echoes each message ---- */
static USHORT port;
static BOOL recv_all( SOCKET s, void *buf, int len )
{
    for (int n; len > 0; len -= n, buf = (char *)buf + n) if ((n = recv( s, buf, len, 0 )) <= 0) return FALSE;
    return TRUE;
}
static DWORD WINAPI serve( void *arg )
{
    static const char magic[] = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
    SOCKET s = (SOCKET)arg;
    char head[2048], key[128], *pos;
    BYTE hash[20], frame[14], *data = malloc( 200000 );
    DWORD size = sizeof(hash), len = 0;
    HCRYPTPROV prov;
    HCRYPTHASH h;
    char b64[64];

    for (;;)
    {
        if (len >= sizeof(head) - 1 || recv( s, head + len, 1, 0 ) != 1) goto done;
        head[++len] = 0;
        if (len > 4 && !memcmp( head + len - 4, "\r\n\r\n", 4 )) break;
    }
    if (!(pos = strstr( head, "Sec-WebSocket-Key: " ))) goto done;
    sscanf( pos + 19, "%60[^\r]", key );
    strcat( key, magic );
    CryptAcquireContextA( &prov, NULL, NULL, PROV_RSA_FULL, CRYPT_VERIFYCONTEXT );
    CryptCreateHash( prov, CALG_SHA1, 0, 0, &h );
    CryptHashData( h, (BYTE *)key, strlen( key ), 0 );
    CryptGetHashParam( h, HP_HASHVAL, hash, &size, 0 );
    CryptDestroyHash( h ); CryptReleaseContext( prov, 0 );
    size = sizeof(b64);
    CryptBinaryToStringA( hash, 20, CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF, b64, &size );
    sprintf( head, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: %s\r\n\r\n", b64 );
    send( s, head, strlen( head ), 0 );
    while (recv_all( s, frame, 2 ))
    {
        ULONG64 n = frame[1] & 127;
        BYTE mask[4], out[10];
        int o = 2;

        if (n == 126) { recv_all( s, out, 2 ); n = out[0] << 8 | out[1]; }
        else if (n == 127) { recv_all( s, out, 8 ); n = 0; for (int i = 0; i < 8; i++) n = n << 8 | out[i]; }
        if (n > 199999 || !(frame[1] & 128) || !recv_all( s, mask, 4 ) || !recv_all( s, data, n )) break;
        for (ULONG64 i = 0; i < n; i++) data[i] ^= mask[i & 3];
        if ((frame[0] & 15) == 10) continue;
        out[0] = (frame[0] & 15) == 9 ? 0x8a : frame[0];
        if (n < 126) out[1] = n;
        else if (n < 65536) { out[1] = 126; out[2] = n >> 8; out[3] = n; o = 4; }
        else { out[1] = 127; for (int i = 0; i < 8; i++) out[2 + i] = n >> (56 - 8 * i); o = 10; }
        send( s, (char *)out, o, 0 );
        for (ULONG64 i = 0; i < n; ) { int r = send( s, (char *)data + i, n - i, 0 ); if (r <= 0) goto done; i += r; }
        if ((frame[0] & 15) == 8) break;
    }
done:
    shutdown( s, SD_SEND );
    closesocket( s );
    free( data );
    return 0;
}
static DWORD WINAPI __attribute__((noreturn)) server( void *arg )
{
    for (;;)
    {
        SOCKET s = accept( (SOCKET)arg, NULL, NULL );
        if (s != INVALID_SOCKET) CloseHandle( CreateThread( NULL, 0, serve, (void *)s, 0, NULL ) );
    }
}

static HINTERNET ws_session;
static void op_websocket( void )
{
    HINTERNET con, req, ws;
    BYTE *out = malloc( 70000 ), *in = malloc( 70000 );
    USHORT status = 0;
    BYTE reason[32];
    DWORD err, got, used;

    con = WinHttpConnect( ws_session, L"127.0.0.1", port, 0 );
    req = WinHttpOpenRequest( con, NULL, L"/x", NULL, NULL, NULL, 0 );
    CHECK( WinHttpSetOption( req, WINHTTP_OPTION_UPGRADE_TO_WEB_SOCKET, NULL, 0 ), 0, 0 );
    DWORD start = GetTickCount();   /* failed on github now and then: at once, or after a wait? */
    CHECK( WinHttpSendRequest( req, NULL, 0, NULL, 0, 0, 0 ), GetTickCount() - start, port );
    CHECK( WinHttpReceiveResponse( req, NULL ), GetTickCount() - start, port );
    ws = WinHttpWebSocketCompleteUpgrade( req, 0 );
    CHECK( ws, 0, 0 );
    WinHttpCloseHandle( req );
    if (ws)
    {
        for (int n = rnd( 5 ); n; n--)
        {
            static const DWORD sizes[] = { 1, 125, 126, 127, 65535, 65536, 69999 };
            DWORD size = rnd( 2 ) ? sizes[rnd( 7 )] : 1 + rnd( 4000 ), total = 0;
            WINHTTP_WEB_SOCKET_BUFFER_TYPE type = 9;

            for (DWORD i = 0; i < size; i++) out[i] = i * 7 + n;
            if (size > 10 && rnd( 2 ))
            {
                CHECK( !(err = WinHttpWebSocketSend( ws, WINHTTP_WEB_SOCKET_BINARY_FRAGMENT_BUFFER_TYPE, out, 5 )), err, size );
                CHECK( !(err = WinHttpWebSocketSend( ws, WINHTTP_WEB_SOCKET_BINARY_MESSAGE_BUFFER_TYPE, out + 5, size - 5 )), err, size );
            }
            else CHECK( !(err = WinHttpWebSocketSend( ws, WINHTTP_WEB_SOCKET_BINARY_MESSAGE_BUFFER_TYPE, out, size )), err, size );
            do
            {
                got = 0;
                err = WinHttpWebSocketReceive( ws, in + total, min( 70000 - total, 1 + rnd( 9000 ) ), &got, &type );
                if (err) break;
                total += got;
            } while (type == WINHTTP_WEB_SOCKET_BINARY_FRAGMENT_BUFFER_TYPE && total < 70000);
            CHECK( !err, err, size );
            CHECK( total == size && type == WINHTTP_WEB_SOCKET_BINARY_MESSAGE_BUFFER_TYPE, total, size );
            CHECK( !memcmp( in, out, size ), total, size );
        }
        if (rnd( 3 ))
        {
            CHECK( !(err = WinHttpWebSocketClose( ws, 1000, (void *)"bye", 3 )), err, 0 );
            CHECK( !(err = WinHttpWebSocketQueryCloseStatus( ws, &status, reason, sizeof(reason), &used )), err, 0 );
            CHECK( status == 1000 && used == 3 && !memcmp( reason, "bye", 3 ), status, used );
        }
        WinHttpCloseHandle( ws );
    }
    WinHttpCloseHandle( con );
    free( out ); free( in );
}

/* ---- lists of processes and modules ---- */
static void op_snapshot( void )
{
    PROCESSENTRY32W pe = { sizeof(pe) };
    MODULEENTRY32W me = { sizeof(me) };
    THREADENTRY32 te = { sizeof(te) };
    BOOL found = FALSE, ntdll = FALSE, thread = FALSE;
    HANDLE snap;

    snap = CreateToolhelp32Snapshot( TH32CS_SNAPPROCESS | TH32CS_SNAPTHREAD, 0 );
    CHECK( snap != INVALID_HANDLE_VALUE, 0, 0 );
    for (BOOL ok = Process32FirstW( snap, &pe ); ok; ok = Process32NextW( snap, &pe )) found |= pe.th32ProcessID == GetCurrentProcessId();
    for (BOOL ok = Thread32First( snap, &te ); ok; ok = Thread32Next( snap, &te )) thread |= te.th32ThreadID == GetCurrentThreadId();
    CHECK( found && thread, found, thread );
    CloseHandle( snap );
    for (int i = 0; i < 10 && (snap = CreateToolhelp32Snapshot( TH32CS_SNAPMODULE, GetCurrentProcessId() )) == INVALID_HANDLE_VALUE; i++) ;
    CHECK( snap != INVALID_HANDLE_VALUE, 0, 0 );
    if (snap == INVALID_HANDLE_VALUE) return;
    for (BOOL ok = Module32FirstW( snap, &me ); ok; ok = Module32NextW( snap, &me )) ntdll |= !lstrcmpiW( me.szModule, L"ntdll.dll" );
    CHECK( ntdll, 0, 0 );
    CloseHandle( snap );
}
static void op_modules( void )
{
    static const WCHAR *const names[] = { L"cabinet.dll", L"wtsapi32.dll", L"msimg32.dll", L"cryptnet.dll", L"dxva2.dll", L"avrt.dll", L"hid.dll", L"mscat32.dll" };
    const WCHAR *name = names[rnd( 8 )];
    WCHAR path[MAX_PATH];
    HMODULE mod = LoadLibraryW( name ), again;

    CHECK( mod, 0, 0 );
    CHECK( GetModuleFileNameW( mod, path, MAX_PATH ), mod, 0 );
    CHECK( GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (WCHAR *)((char *)mod + 0x40), &again ) && again == mod, again, mod );
    if (again) FreeLibrary( again );
    CHECK( FreeLibrary( mod ), 0, 0 );
}

/* ---- windows: event hooks and the input method ---- */
static __thread int events;
static void CALLBACK win_event( HWINEVENTHOOK hook, DWORD event, HWND hwnd, LONG obj, LONG child, DWORD tid, DWORD time ) { if (obj == OBJID_WINDOW) events++; }
static void op_winevent( void )
{
    HWINEVENTHOOK hook = SetWinEventHook( EVENT_OBJECT_CREATE, EVENT_OBJECT_DESTROY, 0, win_event, GetCurrentProcessId(), GetCurrentThreadId(), WINEVENT_OUTOFCONTEXT );
    HWND hwnd;
    MSG msg;
    int count = 1 + rnd( 4 );

    events = 0;
    CHECK( hook, 0, 0 );
    for (int i = 0; i < count; i++)
    {
        hwnd = CreateWindowExW( 0, L"static", L"x", WS_POPUP, 0, 0, 10, 10, NULL, NULL, NULL, NULL );
        CHECK( hwnd, i, 0 );
        DestroyWindow( hwnd );
    }
    for (DWORD end = GetTickCount() + 10000; events < 2 * count && GetTickCount() < end; )
    {
        while (PeekMessageW( &msg, NULL, 0, 0, PM_REMOVE )) DispatchMessageW( &msg );
        if (events < 2 * count) MsgWaitForMultipleObjects( 0, NULL, FALSE, 100, QS_ALLINPUT );
    }
    CHECK( events >= 2 * count, events, count );
    CHECK( UnhookWinEvent( hook ), 0, 0 );
}
/* also finds a window that wipes the new object of another thread when it closes (silver_handle_reuse) */
static void op_ime( void )
{
    HWND hwnd = CreateWindowExW( 0, L"edit", L"", WS_POPUP, 0, 0, 100, 20, NULL, NULL, NULL, NULL );
    HIMC imc, own, old;
    WCHAR buf[32];
    DWORD conv, sent;
    COMPOSITIONFORM form = { CFS_POINT, { 3, 4 } }, back;
    MSG msg;

    CHECK( hwnd, 0, 0 );
    SetFocus( hwnd );
    imc = ImmGetContext( hwnd );
    CHECK( imc, 0, 0 );
    CHECK( ImmSetCompositionWindow( imc, &form ) && ImmGetCompositionWindow( imc, &back ) && back.ptCurrentPos.y == 4, 0, 0 );
    ImmSetOpenStatus( imc, TRUE );
    ImmGetConversionStatus( imc, &conv, &sent );
    ImmSetConversionStatus( imc, IME_CMODE_NATIVE, sent );
    if (ImmSetCompositionStringW( imc, SCS_SETSTR, L"\xd55c", 2, NULL, 0 ))
    {
        buf[0] = 0;
        CHECK( ImmGetCompositionStringW( imc, GCS_COMPSTR, buf, sizeof(buf) ) == 2 && buf[0] == 0xd55c, buf[0], 0 );
        ImmNotifyIME( imc, NI_COMPOSITIONSTR, rnd( 2 ) ? CPS_COMPLETE : CPS_CANCEL, 0 );
    }
    ImmReleaseContext( hwnd, imc );
    own = ImmCreateContext();
    old = ImmAssociateContext( hwnd, own );
    CHECK( own && old == imc, old, imc );
    CHECK( ImmAssociateContext( hwnd, old ) == own, 0, 0 );
    CHECK( ImmDestroyContext( own ), 0, 0 );
    if (rnd( 2 )) { ImmAssociateContext( hwnd, NULL ); CHECK( !ImmGetContext( hwnd ), 0, 0 ); }
    while (PeekMessageW( &msg, NULL, 0, 0, PM_REMOVE )) DispatchMessageW( &msg );
    CHECK( DestroyWindow( hwnd ), 0, 0 );
}

/* ---- gdi+ (flat api by hand) ---- */
struct gp_in { UINT32 version; void *debug; BOOL a, b; };
int WINAPI GdiplusStartup( ULONG_PTR *, const struct gp_in *, void * );
void WINAPI GdiplusShutdown( ULONG_PTR );
int WINAPI GdipCreateBitmapFromScan0( INT, INT, INT, INT, BYTE *, void ** );
int WINAPI GdipGetImageGraphicsContext( void *, void ** );
int WINAPI GdipGraphicsClear( void *, DWORD );
int WINAPI GdipCreateSolidFill( DWORD, void ** );
int WINAPI GdipFillRectangleI( void *, void *, INT, INT, INT, INT );
int WINAPI GdipBitmapGetPixel( void *, INT, INT, DWORD * );
int WINAPI GdipDeleteBrush( void * );
int WINAPI GdipDeleteGraphics( void * );
int WINAPI GdipDisposeImage( void * );
int WINAPI GdipCreateFontFamilyFromName( const WCHAR *, void *, void ** );
int WINAPI GdipCreateFont( void *, float, INT, INT, void ** );
int WINAPI GdipDrawString( void *, const WCHAR *, INT, void *, const float *, void *, void * );
int WINAPI GdipDeleteFont( void * );
int WINAPI GdipDeleteFontFamily( void * );
static void op_gdiplus( void )
{
    struct gp_in in = { 1 };
    ULONG_PTR token = 0;
    void *image, *graphics, *brush, *family = NULL, *font = NULL;
    DWORD color = 0, want = 0xff000000 | rnd( 0xffffff );
    float rect[4] = { 20, 0, 60, 40 };
    int st, own = !rnd( 4 );

    if (own) CHECK( !(st = GdiplusStartup( &token, &in, NULL )), st, 0 );
    CHECK( !(st = GdipCreateBitmapFromScan0( 80, 40, 0, 0x26200a, NULL, &image )), st, 0 );
    CHECK( !(st = GdipGetImageGraphicsContext( image, &graphics )), st, 0 );
    GdipGraphicsClear( graphics, 0xffffffff );
    GdipCreateSolidFill( want, &brush );
    CHECK( !(st = GdipFillRectangleI( graphics, brush, 2, 2, 10, 10 )), st, 0 );
    if (!(st = GdipCreateFontFamilyFromName( L"Tahoma", NULL, &family )))
    {
        CHECK( !(st = GdipCreateFont( family, 12, 0, 3, &font )), st, 0 );
        CHECK( !(st = GdipDrawString( graphics, L"abc \xac00", 5, font, rect, NULL, brush )), st, 0 );
        GdipDeleteFont( font );
        GdipDeleteFontFamily( family );
    }
    CHECK( !(st = GdipBitmapGetPixel( image, 5, 5, &color )) && color == want, color, want );
    GdipDeleteBrush( brush ); GdipDeleteGraphics( graphics ); GdipDisposeImage( image );
    if (own) GdiplusShutdown( token );
}

/* ---- function tables made at run time ---- */
#ifdef __x86_64__
static PRUNTIME_FUNCTION CALLBACK find_function( DWORD64 pc, void *context ) { return context; }
static void op_jit( void )
{
    char *code = VirtualAlloc( NULL, 0x10000, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE );
    RUNTIME_FUNCTION *table = (void *)(code + 0x8000), *found;
    DWORD64 base = 0;
    int count = 1 + rnd( 20 ), how = rnd( 3 ), at;
    void *grow = NULL;
    static NTSTATUS (WINAPI *add)( void **, RUNTIME_FUNCTION *, DWORD, DWORD, ULONG_PTR, ULONG_PTR );
    static void (WINAPI *del)( void * );

    if (!add) { del = (void *)GetProcAddress( GetModuleHandleA( "ntdll" ), "RtlDeleteGrowableFunctionTable" ); add = (void *)GetProcAddress( GetModuleHandleA( "ntdll" ), "RtlAddGrowableFunctionTable" ); }
    for (int i = 0; i < count; i++)
    {
        table[i].BeginAddress = i * 0x100; table[i].EndAddress = i * 0x100 + 0x80; table[i].UnwindData = 0x9000;
    }
    *(DWORD *)(code + 0x9000) = 1;   /* version 1, no codes */
    at = rnd( count );
    if (how == 0) CHECK( RtlAddFunctionTable( table, count, (DWORD64)code ), 0, 0 );
    else if (how == 1) CHECK( !add( &grow, table, count, count, (ULONG_PTR)code, (ULONG_PTR)code + 0x8000 ), 0, 0 );
    else CHECK( RtlInstallFunctionTableCallback( (DWORD64)code | 3, (DWORD64)code, 0x8000, find_function, &table[at], NULL ), 0, 0 );
    found = RtlLookupFunctionEntry( (DWORD64)code + at * 0x100 + 0x10, &base, NULL );
    CHECK( found == &table[at] && base == (DWORD64)code, found, &table[at] );
    if (how < 2) CHECK( !(found = RtlLookupFunctionEntry( (DWORD64)code + at * 0x100 + 0x90, &base, NULL )), found, 0 );
    if (how == 0) CHECK( RtlDeleteFunctionTable( table ), 0, 0 );
    else if (how == 1) del( grow );
    else CHECK( RtlDeleteFunctionTable( (void *)((DWORD64)code | 3) ), 0, 0 );
    CHECK( !(found = RtlLookupFunctionEntry( (DWORD64)code + at * 0x100 + 0x10, &base, NULL )), found, how );
    VirtualFree( code, 0, MEM_RELEASE );
}
#endif

static const struct storm_op ops[] =
{
    { "mfwork", op_mfwork }, { "mfown", op_mfown }, { "mfserial", op_mfserial }, { "mftimer", op_mftimer }, { "mfwait", op_mfwait }, { "poolwait", op_poolwait }, { "mfevents", op_mfevents }, { "mfsample", op_mfsample }, { "mfstart", op_mfstart },
    { "dwrite", op_dwrite }, { "names", op_names }, { "websocket", op_websocket }, { "snapshot", op_snapshot }, { "modules", op_modules },
    { "winevent", op_winevent }, { "ime", op_ime }, { "gdiplus", op_gdiplus },
#ifdef __x86_64__
    { "jit", op_jit },
#endif
};

int main( int argc, char **argv )
{
    struct sockaddr_in addr = { .sin_family = AF_INET, .sin_addr.s_addr = htonl( INADDR_LOOPBACK ) };
    int len = sizeof(addr);
    struct gp_in in = { 1 };
    ULONG_PTR token;
    SOCKET listener;
    WSADATA wsa;
    HMODULE dw;

    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    WSAStartup( MAKEWORD( 2, 2 ), &wsa );
    if (MFStartup( MF_VERSION, MFSTARTUP_FULL ) || GdiplusStartup( &token, &in, NULL )) return 4;
    if ((dw = LoadLibraryA( "dwrite.dll" )) && (pDWriteCreateFactory = (void *)GetProcAddress( dw, "DWriteCreateFactory" )))
        if (pDWriteCreateFactory( 0, &iid_dwfactory, &dw_shared )) return 4;
    if (!(ws_session = WinHttpOpen( L"sp", WINHTTP_ACCESS_TYPE_NO_PROXY, NULL, NULL, 0 ))) return 4;
    listener = socket( AF_INET, SOCK_STREAM, 0 );
    if (bind( listener, (void *)&addr, len ) || listen( listener, 64 ) || getsockname( listener, (void *)&addr, &len )) return 4;
    port = ntohs( addr.sin_port );
    CloseHandle( CreateThread( NULL, 0, server, (void *)listener, 0, NULL ) );
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
