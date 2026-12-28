/* sp-appstorm: a few threads do at the same time what launchers, game SDKs, crash reporters and anti cheats ask of
 * the libraries above the kernel: WMI, HTTP (from a small server inside the test), crypto, certificates, crash
 * dumps, COM, XML, pictures, services, RPC, accounts, devices, network lists, timers (sp-storm.h). Nothing here may
 * hang, crash or give a wrong answer on Windows. No window, no sound, nothing leaves the machine.
 *
 * sp-appstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. Files go to %TEMP%.
 * Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-appstorm.exe sp-appstorm.c -lws2_32 -liphlpapi -lwinhttp -lwininet \
 *     -lcrypt32 -lbcrypt -lole32 -loleaut32 -luuid -lwbemuuid -lwindowscodecs -lshell32 -lshlwapi -lsetupapi -lversion \
 *     -ladvapi32 -luser32 -lgdi32 -lpdh -lwinmm -lrpcrt4 -lsecur32
 */
#define _WIN32_WINNT 0x0A00
#define COBJMACROS
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <windows.h>
#include <winhttp.h>
#include <wincrypt.h>
#include <bcrypt.h>
#define SECURITY_WIN32
#include <security.h>
#include <schannel.h>
#include <dbghelp.h>
#include <initguid.h>
#include <wbemidl.h>
#include <msxml2.h>
#include <wincodec.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <setupapi.h>
#include <sddl.h>
#include <rpc.h>
#include <rpcndr.h>
#include <knownfolders.h>
#include <pdh.h>
#include <pdhmsg.h>
#include <mmsystem.h>
#include "sp-storm.h"

static int port;
static CRITICAL_SECTION dbghelp_cs;  /* dbghelp is for one thread at a time */
static CRITICAL_SECTION lowfont_cs;

/* The server: /<n> = n bytes, /chunk/<n> the same in pieces, /to/<n> = redirect to /<n>, /echo = the body that came,
 * /cut = promises more than it sends, /slow = answers after 50 ms. Byte i of a body is i * 7. */
static BOOL send_all( SOCKET s, const char *data, int size )
{
    for (int done = 0, n; done < size; done += n) if ((n = send( s, data + done, size - done, 0 )) <= 0) return FALSE;
    return TRUE;
}

static DWORD WINAPI serve( void *arg )
{
    SOCKET s = (SOCKET)(ULONG_PTR)arg;
    char *buffer = malloc( 0x20000 ), *body = malloc( 0x40000 ), head[300], *end;
    int have = 0, n, size, length;

    for (int i = 0; i < 0x40000; i++) body[i] = i * 7;
    for (;;)
    {
        const char *data = body, *pos;

        buffer[have] = 0;
        while (!(end = strstr( buffer, "\r\n\r\n" )))
        {
            if ((n = recv( s, buffer + have, 0x1ffff - have, 0 )) <= 0) goto done;
            buffer[have += n] = 0;
        }
        end += 4;
        pos = StrStrIA( buffer, "content-length:" );
        length = pos && pos < end ? atoi( pos + 15 ) : 0;
        while (have < end - buffer + length)
        {
            if ((n = recv( s, buffer + have, 0x1ffff - have, 0 )) <= 0) goto done;
            have += n;
        }
        pos = strchr( buffer, '/' ) + 1;
        size = atoi( pos );
        if (!strncmp( pos, "to/", 3 ))
        {
            sprintf( head, "HTTP/1.1 302 Found\r\nLocation: /%d\r\nContent-Length: 0\r\n\r\n", atoi( pos + 3 ) );
            size = 0;
        }
        else if (!strncmp( pos, "chunk/", 6 ))
        {
            if (!send_all( s, head, sprintf( head, "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" ) )) goto done;
            size = atoi( pos + 6 );
            for (int i = 0, part; i < size; i += part)
            {
                part = min( size - i, 1 + size / 3 );
                if (!send_all( s, head, sprintf( head, "%x\r\n", part ) ) || !send_all( s, body + i, part ) || !send_all( s, "\r\n", 2 )) goto done;
            }
            strcpy( head, "0\r\n\r\n" );
            size = 0;
        }
        else
        {
            if (!strncmp( pos, "slow", 4 )) Sleep( 50 );
            if (!strncmp( pos, "echo", 4 )) { size = length; data = end; }
            sprintf( head, "HTTP/1.1 200 OK\r\nContent-Length: %d\r\n\r\n", strncmp( pos, "cut", 3 ) ? size : 5000 );
            if (!strncmp( pos, "cut", 3 )) { send_all( s, head, strlen( head ) ); send_all( s, body, 1000 ); break; }
        }
        if (!send_all( s, head, strlen( head ) ) || !send_all( s, data, size )) break;
        have -= end - buffer + length;
        memmove( buffer, end + length, have );
    }
done:
    shutdown( s, SD_SEND );
    closesocket( s );
    free( buffer );
    free( body );
    return 0;
}

static DWORD WINAPI server( void *arg )
{
    SOCKET s;

    while ((s = accept( (SOCKET)(ULONG_PTR)arg, NULL, NULL )) != INVALID_SOCKET) CloseHandle( CreateThread( NULL, 0x20000, serve, (void *)(ULONG_PTR)s, 0, NULL ) );
    return 0;
}

/* small ones matter: a piece of 1 byte is what WinHTTP in Wine 11.0 took for the end */
static int body_size( void )
{
    static const int max[] = { 3, 200, 60000 };
    return rnd( max[rnd( 3 )] );
}

static BOOL body_ok( const char *data, int size )
{
    for (int i = 0; i < size; i++) if (data[i] != (char)(i * 7)) return FALSE;
    return TRUE;
}

static void op_http( void )
{
    static const WCHAR *const kind[] = { L"/%d", L"/chunk/%d", L"/to/%d", L"/slow%d", L"/cut", L"/echo" };
    HINTERNET session = WinHttpOpen( L"storm", WINHTTP_ACCESS_TYPE_NO_PROXY, NULL, NULL, 0 ), con, req;
    int what = rnd( ARRAYSIZE(kind) ), size = body_size(), got = 0;
    char *data = malloc( 100000 );
    DWORD n = 1, status = 0, len = sizeof(status);
    WCHAR path[40];
    BOOL ok;

    CHECK( session && WinHttpSetTimeouts( session, 20000, 20000, 20000, 20000 ), 0, 0 );
    con = WinHttpConnect( session, L"127.0.0.1", port, 0 );
    for (int i = 0; i < 2; i++)  /* the second one uses the same connection */
    {
        swprintf( path, 40, kind[what], size );
        req = WinHttpOpenRequest( con, what == 5 ? L"POST" : L"GET", path, NULL, NULL, NULL, 0 );
        for (int j = 0; j < size; j++) data[j] = j * 7;
        ok = WinHttpSendRequest( req, NULL, 0, what == 5 ? data : NULL, what == 5 ? size : 0, what == 5 ? size : 0, 0 );
        CHECK( ok, what, size );
        CHECK( WinHttpReceiveResponse( req, NULL ), what, size );
        CHECK( WinHttpQueryHeaders( req, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, NULL, &status, &len, NULL ) && status == 200, status, what );
        memset( data, 0, size );
        for (got = 0; n && (ok = WinHttpReadData( req, data + got, 100000 - got, &n )); got += n) ;
        if (what == 3) size = 0;
        if (what != 4) CHECK( ok && got == size && body_ok( data, size ), got, size );
        else CHECK( got <= 1000 && body_ok( data, got ), got, ok );
        CHECK( WinHttpCloseHandle( req ), 0, 0 );
        n = 1;
    }
    CHECK( WinHttpCloseHandle( con ) && WinHttpCloseHandle( session ), 0, 0 );
    free( data );
}

struct async { HANDLE event, closed; LONG got; DWORD error; char data[8192]; BOOL bad, dropped; CRITICAL_SECTION cs; };

/* The handle may be another request's as soon as it is closed, so nobody uses it after that. */
static void next_step( struct async *async, HINTERNET req, BOOL read )
{
    EnterCriticalSection( &async->cs );
    if (async->dropped) ;
    else if (read ? !WinHttpReadData( req, async->data, sizeof(async->data), NULL ) : !WinHttpReceiveResponse( req, NULL ))
    {
        async->error = GetLastError();
        SetEvent( async->event );
    }
    LeaveCriticalSection( &async->cs );
}

static void CALLBACK http_callback( HINTERNET req, DWORD_PTR context, DWORD status, void *info, DWORD size )
{
    struct async *async = (void *)context;

    if (!async) return;
    switch (status)
    {
    case WINHTTP_CALLBACK_STATUS_SENDREQUEST_COMPLETE:
    case WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE:
        next_step( async, req, status == WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE );
        break;
    case WINHTTP_CALLBACK_STATUS_READ_COMPLETE:
        for (DWORD i = 0; i < size; i++) if (async->data[i] != (char)((async->got + i) * 7)) async->bad = TRUE;
        async->got += size;
        if (size) next_step( async, req, TRUE );
        else SetEvent( async->event );
        break;
    case WINHTTP_CALLBACK_STATUS_REQUEST_ERROR:
        async->error = ((WINHTTP_ASYNC_RESULT *)info)->dwError;
        SetEvent( async->event );
        break;
    case WINHTTP_CALLBACK_STATUS_HANDLE_CLOSING:
        SetEvent( async->closed );
        break;
    }
}

/* What the SDKs do: asynchronous, and now and then the request is dropped half way. */
static void op_ahttp( void )
{
    HINTERNET session = WinHttpOpen( L"storm", WINHTTP_ACCESS_TYPE_NO_PROXY, NULL, NULL, WINHTTP_FLAG_ASYNC ), con, req;
    struct async async = { CreateEventW( NULL, FALSE, FALSE, NULL ), CreateEventW( NULL, FALSE, FALSE, NULL ) };
    int size = body_size(), drop = !rnd( 3 );
    WCHAR path[40];

    InitializeCriticalSection( &async.cs );
    WinHttpSetStatusCallback( session, http_callback, WINHTTP_CALLBACK_FLAG_ALL_NOTIFICATIONS, 0 );
    con = WinHttpConnect( session, L"127.0.0.1", port, 0 );
    swprintf( path, 40, rnd( 2 ) ? L"/%d" : L"/chunk/%d", size );
    req = WinHttpOpenRequest( con, L"GET", path, NULL, NULL, NULL, 0 );
    CHECK( req, 0, 0 );
    CHECK( WinHttpSendRequest( req, NULL, 0, NULL, 0, 0, (DWORD_PTR)&async ), size, 0 );
    if (drop)
    {
        Sleep( rnd( 4 ) );
        EnterCriticalSection( &async.cs );
        async.dropped = TRUE;
        LeaveCriticalSection( &async.cs );
    }
    else
    {
        CHECK( WaitForSingleObject( async.event, 25000 ) == WAIT_OBJECT_0, async.got, size );
        CHECK( !async.error && !async.bad && async.got == size, async.got, async.error );
    }
    CHECK( WinHttpCloseHandle( req ), 0, 0 );
    CHECK( WaitForSingleObject( async.closed, 25000 ) == WAIT_OBJECT_0, drop, async.got );
    CHECK( WinHttpCloseHandle( con ) && WinHttpCloseHandle( session ), 0, 0 );
    DeleteCriticalSection( &async.cs );
    CloseHandle( async.event );
    CloseHandle( async.closed );
}

/* wininet.h and winhttp.h don't fit in one file */
void *WINAPI InternetOpenA( const char *, DWORD, const char *, const char *, DWORD );
void *WINAPI InternetOpenUrlA( void *, const char *, const char *, DWORD, DWORD, DWORD_PTR );
BOOL WINAPI InternetReadFile( void *, void *, DWORD, DWORD * );
BOOL WINAPI InternetCloseHandle( void * );

static void op_inet( void )
{
    void *session = InternetOpenA( "storm", 1 /* direct */, NULL, NULL, 0 ), *req;
    int size = body_size(), got = 0;
    char url[80], *data = malloc( 70000 );
    DWORD n;

    sprintf( url, "http://127.0.0.1:%d/%s%d", port, rnd( 2 ) ? "chunk/" : rnd( 2 ) ? "to/" : "", size );
    req = InternetOpenUrlA( session, url, NULL, 0, 0x84000000 /* reload, no cache */, 0 );
    CHECK( req, size, 0 );
    while (InternetReadFile( req, data + got, 70000 - got, &n ) && n) got += n;
    CHECK( got == size && body_ok( data, size ), got, size );
    CHECK( InternetCloseHandle( req ) && InternetCloseHandle( session ), 0, 0 );
    free( data );
}

static void op_wmi( void )
{
    static const WCHAR *const classes[] = { L"Win32_OperatingSystem", L"Win32_Processor", L"Win32_BIOS", L"Win32_ComputerSystem",
        L"Win32_DiskDrive", L"Win32_LogicalDisk", L"Win32_BaseBoard", L"Win32_Process", L"Win32_NetworkAdapter", L"Win32_PhysicalMemory" };
    IWbemLocator *locator = NULL;
    IWbemServices *services = NULL;
    IEnumWbemClassObject *result = NULL;
    IWbemClassObject *object;
    int which = rnd( ARRAYSIZE(classes) ), rows = 0, props = 0;
    BSTR path = SysAllocString( L"ROOT\\CIMV2" ), wql = SysAllocString( L"WQL" ), query, name;
    WCHAR text[80];
    VARIANT value;
    ULONG n;
    HRESULT hr;

    CoInitializeEx( NULL, COINIT_MULTITHREADED );
    hr = CoCreateInstance( &CLSID_WbemLocator, NULL, CLSCTX_INPROC_SERVER, &IID_IWbemLocator, (void **)&locator );
    CHECK( hr == S_OK, hr, 0 );
    hr = IWbemLocator_ConnectServer( locator, path, NULL, NULL, NULL, 0, NULL, NULL, &services );
    CHECK( hr == S_OK, hr, 0 );
    swprintf( text, 80, L"SELECT * FROM %ls", classes[which] );
    query = SysAllocString( text );
    hr = IWbemServices_ExecQuery( services, wql, query, WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY, NULL, &result );
    CHECK( hr == S_OK, hr, which );
    while (result && IEnumWbemClassObject_Next( result, 20000, 1, &object, &n ) == S_OK)
    {
        rows++;
        IWbemClassObject_BeginEnumeration( object, 0 );
        while (IWbemClassObject_Next( object, 0, &name, &value, NULL, NULL ) == S_OK)
        {
            props++;
            SysFreeString( name );
            VariantClear( &value );
        }
        IWbemClassObject_EndEnumeration( object );
        IWbemClassObject_Release( object );
    }
    CHECK( rows && props, rows, which );
    if (result) IEnumWbemClassObject_Release( result );
    SysFreeString( path );
    SysFreeString( wql );
    SysFreeString( query );
    IWbemServices_Release( services );
    IWbemLocator_Release( locator );
    CoUninitialize();
}

static void op_crypt( void )
{
    static const UCHAR want[] = { 0xba, 0x78, 0x16, 0xbf, 0x8f, 0x01, 0xcf, 0xea };  /* sha256 of "abc" */
    BCRYPT_ALG_HANDLE sha, aes, rng;
    BCRYPT_HASH_HANDLE hash;
    BCRYPT_KEY_HANDLE key;
    UCHAR out[32], secret[16], iv[16], iv2[16], plain[1000], coded[1100], back[1100];
    HCRYPTPROV prov;
    HCRYPTHASH old;
    ULONG n, size = 1 + rnd( sizeof(plain) );
    DWORD len = 16;

    CHECK( !BCryptOpenAlgorithmProvider( &sha, BCRYPT_SHA256_ALGORITHM, NULL, 0 ), 0, 0 );
    CHECK( !BCryptCreateHash( sha, &hash, NULL, 0, NULL, 0, 0 ) && !BCryptHashData( hash, (UCHAR *)"ab", 2, 0 ) &&
           !BCryptHashData( hash, (UCHAR *)"c", 1, 0 ) && !BCryptFinishHash( hash, out, 32, 0 ), 0, 0 );
    CHECK( !memcmp( out, want, sizeof(want) ), out[0], out[1] );
    BCryptDestroyHash( hash );
    BCryptCloseAlgorithmProvider( sha, 0 );
    CHECK( !BCryptOpenAlgorithmProvider( &rng, BCRYPT_RNG_ALGORITHM, NULL, 0 ) && !BCryptGenRandom( rng, secret, 16, 0 ) &&
           !BCryptGenRandom( rng, iv, 16, 0 ) && !BCryptGenRandom( rng, plain, sizeof(plain), 0 ), 0, 0 );
    BCryptCloseAlgorithmProvider( rng, 0 );
    memcpy( iv2, iv, 16 );
    CHECK( !BCryptOpenAlgorithmProvider( &aes, BCRYPT_AES_ALGORITHM, NULL, 0 ), 0, 0 );
    CHECK( !BCryptGenerateSymmetricKey( aes, &key, NULL, 0, secret, 16, 0 ), 0, 0 );
    CHECK( !BCryptEncrypt( key, plain, size, NULL, iv, 16, coded, sizeof(coded), &n, BCRYPT_BLOCK_PADDING ) && n == (size & ~15) + 16, n, size );
    CHECK( !BCryptDecrypt( key, coded, n, NULL, iv2, 16, back, sizeof(back), &n, BCRYPT_BLOCK_PADDING ) && n == size && !memcmp( plain, back, size ), n, size );
    BCryptDestroyKey( key );
    BCryptCloseAlgorithmProvider( aes, 0 );
    CHECK( CryptAcquireContextW( &prov, NULL, NULL, PROV_RSA_AES, CRYPT_VERIFYCONTEXT ), 0, 0 );
    CHECK( CryptCreateHash( prov, CALG_MD5, 0, 0, &old ) && CryptHashData( old, (BYTE *)"abc", 3, 0 ) &&
           CryptGetHashParam( old, HP_HASHVAL, out, &len, 0 ) && out[0] == 0x90 && out[1] == 0x01, out[0], out[1] );
    CryptDestroyHash( old );
    CryptReleaseContext( prov, 0 );
}

/* a certificate of our own, for op_tls */
static const CERT_CONTEXT *make_certificate(void)
{
    static WCHAR container[40];   /* several of these programs may run in one prefix */
    CRYPT_KEY_PROV_INFO info = { container, NULL, PROV_RSA_SCHANNEL, 0, 0, NULL, AT_KEYEXCHANGE };
    BYTE name[64];
    CERT_NAME_BLOB subject = { sizeof(name), name };
    const CERT_CONTEXT *cert;
    HCRYPTPROV prov;
    HCRYPTKEY key;

    swprintf( container, ARRAYSIZE(container), L"sp-appstorm-%lu", GetCurrentProcessId() );
    CryptAcquireContextW( &prov, info.pwszContainerName, NULL, PROV_RSA_SCHANNEL, CRYPT_DELETEKEYSET );
    if (!CryptAcquireContextW( &prov, info.pwszContainerName, NULL, PROV_RSA_SCHANNEL, CRYPT_NEWKEYSET )) return NULL;
    if (!CryptGenKey( prov, AT_KEYEXCHANGE, 2048 << 16 | CRYPT_EXPORTABLE, &key )) return NULL;
    CryptDestroyKey( key );
    if (!CertStrToNameW( X509_ASN_ENCODING, L"CN=storm", CERT_X500_NAME_STR, NULL, name, &subject.cbData, NULL )) return NULL;
    cert = CertCreateSelfSignCertificate( prov, &subject, 0, &info, NULL, NULL, NULL, NULL );
    CryptReleaseContext( prov, 0 );
    return cert;
}

/* one side of a TLS connection takes what the other one said and answers */
static SECURITY_STATUS tls_step( CredHandle *cred, CtxtHandle *ctx, BOOL *have, BOOL server, BYTE *in, DWORD *in_size, BYTE *out, DWORD *out_size )
{
    SecBuffer inb[2] = { { *in_size, SECBUFFER_TOKEN, in }, { 0, SECBUFFER_EMPTY, NULL } }, outb = { 0, SECBUFFER_TOKEN, NULL };
    SecBufferDesc ind = { SECBUFFER_VERSION, 2, inb }, outd = { SECBUFFER_VERSION, 1, &outb };
    SECURITY_STATUS status;
    ULONG attr;

    if (server) status = AcceptSecurityContext( cred, *have ? ctx : NULL, &ind, ASC_REQ_ALLOCATE_MEMORY | ASC_REQ_STREAM | ASC_REQ_CONFIDENTIALITY,
                                                0, ctx, &outd, &attr, NULL );
    else status = InitializeSecurityContextW( cred, *have ? ctx : NULL, (WCHAR *)L"storm", ISC_REQ_ALLOCATE_MEMORY | ISC_REQ_STREAM |
                                              ISC_REQ_CONFIDENTIALITY | ISC_REQ_MANUAL_CRED_VALIDATION, 0, 0, *in_size ? &ind : NULL, 0, ctx, &outd, &attr, NULL );
    if (status < 0) return status;
    *have = TRUE;
    if (inb[1].BufferType != SECBUFFER_EXTRA) inb[1].cbBuffer = 0;
    memmove( in, in + *in_size - inb[1].cbBuffer, inb[1].cbBuffer );
    *in_size = inb[1].cbBuffer;
    if (outb.pvBuffer)
    {
        CHECK( *out_size + outb.cbBuffer <= 20000, *out_size, outb.cbBuffer );
        memcpy( out + *out_size, outb.pvBuffer, outb.cbBuffer );
        *out_size += outb.cbBuffer;
        FreeContextBuffer( outb.pvBuffer );
    }
    return status;
}

static const CERT_CONTEXT *tls_cert;
static CredHandle tls_shared[2];

static SECURITY_STATUS tls_cred( CredHandle *cred, BOOL server )
{
    SCHANNEL_CRED data = { SCHANNEL_CRED_VERSION, server, server ? &tls_cert : NULL };

    data.dwFlags = SCH_CRED_MANUAL_CRED_VALIDATION | SCH_CRED_NO_DEFAULT_CREDS;
    return AcquireCredentialsHandleW( NULL, (WCHAR *)UNISP_NAME_W, server ? SECPKG_CRED_INBOUND : SECPKG_CRED_OUTBOUND, NULL, &data, NULL, NULL, cred, NULL );
}

/* both sides of a secure connection, as winhttp and the launchers of games make them, without a network between them */
static void op_tls( void )
{
    BYTE *mem = malloc( 100000 ), *said[2] = { mem, mem + 20000 }, *text = mem + 40000, *copy = mem + 70000;
    DWORD size[2] = { 0, 0 };
    BOOL have[2] = { 0 }, done[2] = { 0 }, own = rnd( 2 );
    CredHandle cred[2];
    CtxtHandle ctx[2];
    SECURITY_STATUS status = 0;
    SecPkgContext_StreamSizes sizes;
    const CERT_CONTEXT *cert = NULL;

    for (int i = 0; i < 2; i++)
    {
        if (own) CHECK( !(status = tls_cred( &cred[i], i )), status, i );
        else cred[i] = tls_shared[i];
    }
    for (int step = 0; step < 20 && !(done[0] && done[1] && !size[0] && !size[1]); step++)
    {
        int side = step & 1;

        if (step && !size[side]) continue;
        status = tls_step( &cred[side], &ctx[side], &have[side], side, said[side], &size[side], said[!side], &size[!side] );
        CHECK( status >= 0, status, step );
        if (status < 0) break;
        if (status == SEC_E_OK) done[side] = TRUE;
    }
    CHECK( done[0] && done[1], done[0], done[1] );
    if (done[0] && done[1])
    {
        CHECK( !(status = QueryContextAttributesW( &ctx[0], SECPKG_ATTR_REMOTE_CERT_CONTEXT, &cert )) && cert, status, 0 );
        if (cert) CHECK( cert->cbCertEncoded == tls_cert->cbCertEncoded, cert->cbCertEncoded, tls_cert->cbCertEncoded );
        CertFreeCertificateContext( cert );
        for (int i = rnd( 6 ); i; i--)
        {
            int side = rnd( 2 );
            DWORD len;

            CHECK( !(status = QueryContextAttributesW( &ctx[side], SECPKG_ATTR_STREAM_SIZES, &sizes )), status, side );
            len = 1 + rnd( min( sizes.cbMaximumMessage, 16000 ) );
            for (int j = 0; j < len; j++) text[sizes.cbHeader + j] = copy[j] = rnd( 256 );
            SecBuffer buf[4] = { { sizes.cbHeader, SECBUFFER_STREAM_HEADER, text }, { len, SECBUFFER_DATA, text + sizes.cbHeader },
                                 { sizes.cbTrailer, SECBUFFER_STREAM_TRAILER, text + sizes.cbHeader + len }, { 0, SECBUFFER_EMPTY, NULL } };
            SecBufferDesc desc = { SECBUFFER_VERSION, 4, buf };
            CHECK( !(status = EncryptMessage( &ctx[side], 0, &desc, 0 )), status, len );
            len = buf[0].cbBuffer + buf[1].cbBuffer + buf[2].cbBuffer;
            memset( buf, 0, sizeof(buf) );
            buf[0].BufferType = SECBUFFER_DATA;
            buf[0].cbBuffer = len;
            buf[0].pvBuffer = text;
            CHECK( !(status = DecryptMessage( &ctx[!side], &desc, 0, NULL )), status, len );
            CHECK( buf[1].BufferType == SECBUFFER_DATA && !memcmp( buf[1].pvBuffer, copy, buf[1].cbBuffer ), buf[1].BufferType, buf[1].cbBuffer );
        }
    }
    for (int i = 0; i < 2; i++)
    {
        if (have[i]) DeleteSecurityContext( &ctx[i] );
        if (own) FreeCredentialsHandle( &cred[i] );
    }
    free( mem );
}

/* secrets that only this user can read back */
static void op_protect( void )
{
    BYTE secret[300];
    DATA_BLOB in = { 1 + rnd( 300 ), secret }, coded = {0}, back = {0};
    WCHAR *about = NULL;

    for (int i = 0; i < in.cbData; i++) secret[i] = rnd( 256 );
    CHECK( CryptProtectData( &in, L"storm", NULL, NULL, NULL, CRYPTPROTECT_UI_FORBIDDEN, &coded ), in.cbData, 0 );
    CHECK( CryptUnprotectData( &coded, &about, NULL, NULL, NULL, CRYPTPROTECT_UI_FORBIDDEN, &back ), coded.cbData, 0 );
    CHECK( back.cbData == in.cbData && !memcmp( back.pbData, secret, in.cbData ) && about && !wcscmp( about, L"storm" ), back.cbData, in.cbData );
    LocalFree( about );
    LocalFree( coded.pbData );
    LocalFree( back.pbData );
}

static void op_cert( void )
{
    HCERTSTORE store = CertOpenSystemStoreW( 0, rnd( 2 ) ? L"ROOT" : L"CA" ), mem = CertOpenStore( CERT_STORE_PROV_MEMORY, 0, 0, 0, NULL );
    CERT_CHAIN_PARA para = { sizeof(para) };
    const CERT_CHAIN_CONTEXT *chain;
    const CERT_CONTEXT *cert = NULL, *copy;
    int count = 0, stop_at = rnd( 40 );
    char name[256];

    CHECK( store && mem, 0, 0 );
    while ((cert = CertEnumCertificatesInStore( store, cert )))
    {
        CertGetNameStringA( cert, CERT_NAME_SIMPLE_DISPLAY_TYPE, 0, NULL, name, sizeof(name) );
        CHECK( CertAddCertificateContextToStore( mem, cert, CERT_STORE_ADD_ALWAYS, &copy ), count, 0 );
        if (count++ == stop_at)
        {
            CHECK( CertGetCertificateChain( NULL, copy, NULL, mem, &para, CERT_CHAIN_CACHE_ONLY_URL_RETRIEVAL, NULL, &chain ), count, 0 );
            CHECK( chain->cChain >= 1, chain->cChain, 0 );
            CertFreeCertificateChain( chain );
        }
        CertFreeCertificateContext( copy );
    }
    CHECK( CertCloseStore( mem, 0 ) && CertCloseStore( store, 0 ), 0, 0 );
}

/* A crash reporter writes a dump of another process. */
static void op_dump( void )
{
    static BOOL (WINAPI *write_dump)( HANDLE, DWORD, HANDLE, MINIDUMP_TYPE, void *, void *, void * );
    char path[MAX_PATH + 20], self_name[MAX_PATH], cmd[MAX_PATH + 20], magic[4] = "";
    STARTUPINFOA si = { sizeof(si) };
    PROCESS_INFORMATION pi;
    HANDLE file;
    DWORD n;

    if (!write_dump) write_dump = (void *)GetProcAddress( LoadLibraryA( "dbghelp" ), "MiniDumpWriteDump" );
    GetModuleFileNameA( NULL, self_name, MAX_PATH );
    sprintf( cmd, "\"%s\" wait", self_name );
    sprintf( path, "%s\\d%ld.dmp", self->dir, ++self->seq );
    CHECK( CreateProcessA( NULL, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi ), 0, 0 );
    Sleep( rnd( 200 ) );
    file = CreateFileA( path, GENERIC_READ | GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL );
    EnterCriticalSection( &dbghelp_cs );
    CHECK( write_dump( pi.hProcess, pi.dwProcessId, file, rnd( 2 ) ? MiniDumpNormal : MiniDumpWithDataSegs, NULL, NULL, NULL ), 0, 0 );
    LeaveCriticalSection( &dbghelp_cs );
    CHECK( GetFileSize( file, NULL ) > 1000, GetFileSize( file, NULL ), 0 );
    SetFilePointer( file, 0, NULL, FILE_BEGIN );
    CHECK( ReadFile( file, magic, 4, &n, NULL ) && !memcmp( magic, "MDMP", 4 ), n, magic[0] );
    CloseHandle( file );
    CHECK( DeleteFileA( path ), 0, 0 );
    CHECK( TerminateProcess( pi.hProcess, 9 ), 0, 0 );
    CHECK( WaitForSingleObject( pi.hProcess, 20000 ) == WAIT_OBJECT_0, 0, 0 );
    CloseHandle( pi.hProcess );
    CloseHandle( pi.hThread );
}

static void op_xml( void )
{
    IXMLDOMDocument *doc = NULL;
    IXMLDOMNodeList *list = NULL;
    BSTR text, find;
    VARIANT_BOOL ok = 0;
    char *xml = malloc( 0x10000 );
    WCHAR *wide = malloc( 0x20000 );
    LONG count = 1 + rnd( 100 ), got = 0;
    HRESULT hr;
    int pos;

    CoInitializeEx( NULL, rnd( 2 ) ? COINIT_MULTITHREADED : COINIT_APARTMENTTHREADED );
    pos = sprintf( xml, "<?xml version=\"1.0\"?><a>" );
    for (int i = 0; i < count; i++) pos += sprintf( xml + pos, "<b id=\"%d\"><c>text &amp; %d</c></b>", i, i );
    strcpy( xml + pos, "</a>" );
    MultiByteToWideChar( CP_UTF8, 0, xml, -1, wide, 0x10000 );
    text = SysAllocString( wide );
    find = SysAllocString( L"/a/b[c]" );
    hr = CoCreateInstance( &CLSID_DOMDocument30, NULL, CLSCTX_INPROC_SERVER, &IID_IXMLDOMDocument, (void **)&doc );
    CHECK( hr == S_OK, hr, 0 );
    if (doc)
    {
        hr = IXMLDOMDocument_loadXML( doc, text, &ok );
        CHECK( hr == S_OK && ok == VARIANT_TRUE, hr, ok );
        hr = IXMLDOMDocument_selectNodes( doc, find, &list );
        CHECK( hr == S_OK && IXMLDOMNodeList_get_length( list, &got ) == S_OK && got == count, got, count );
        if (list) IXMLDOMNodeList_Release( list );
        IXMLDOMDocument_Release( doc );
    }
    SysFreeString( text );
    SysFreeString( find );
    CoUninitialize();
    free( xml );
    free( wide );
}

/* An object of one apartment used from another one: calls go through the message loop of its owner. */
static DWORD WINAPI other_apartment( void *arg )
{
    IStream *stream = arg;
    IUnknown *unknown = NULL;
    IStream *remote = NULL;
    LARGE_INTEGER zero = {0};
    char data[32] = "";
    ULONG n = 0;
    HRESULT hr;

    CoInitializeEx( NULL, COINIT_MULTITHREADED );
    hr = CoGetInterfaceAndReleaseStream( stream, &IID_IStream, (void **)&remote );
    if (hr == S_OK) hr = IStream_Seek( remote, zero, STREAM_SEEK_SET, NULL );
    if (hr == S_OK) hr = IStream_Read( remote, data, 10, &n );
    if (hr == S_OK && (n != 10 || memcmp( data, "0123456789", 10 ))) hr = E_FAIL;
    if (hr == S_OK) hr = IStream_QueryInterface( remote, &IID_IUnknown, (void **)&unknown );
    if (unknown) IUnknown_Release( unknown );
    if (remote) IStream_Release( remote );
    CoUninitialize();
    return hr;
}

static void op_marshal( void )
{
    IStream *object, *stream = NULL;
    DWORD start = GetTickCount(), code = 0, wait;
    HANDLE thread;
    HRESULT hr;
    MSG msg;

    CoInitializeEx( NULL, COINIT_APARTMENTTHREADED );
    hr = CreateStreamOnHGlobal( NULL, TRUE, &object );
    IStream_Write( object, "0123456789", 10, NULL );
    hr = CoMarshalInterThreadInterfaceInStream( &IID_IStream, (IUnknown *)object, &stream );
    CHECK( hr == S_OK, hr, 0 );
    if (hr == S_OK)
    {
        thread = CreateThread( NULL, 0, other_apartment, stream, 0, NULL );
        while ((wait = MsgWaitForMultipleObjects( 1, &thread, FALSE, 20000, QS_ALLINPUT )) == WAIT_OBJECT_0 + 1)
            while (PeekMessageW( &msg, NULL, 0, 0, PM_REMOVE )) DispatchMessageW( &msg );
        CHECK( wait == WAIT_OBJECT_0, wait, GetTickCount() - start );
        GetExitCodeThread( thread, &code );
        CHECK( code == S_OK, code, 0 );
        CloseHandle( thread );
    }
    IStream_Release( object );
    CoUninitialize();
}

static void op_picture( void )
{
    IWICImagingFactory *factory = NULL;
    IWICBitmapEncoder *encoder = NULL;
    IWICBitmapDecoder *decoder = NULL;
    IWICBitmapFrameEncode *out = NULL;
    IWICBitmapFrameDecode *in = NULL;
    UINT w = 1 + rnd( 200 ), h = 1 + rnd( 200 ), gw = 0, gh = 0;
    BYTE *pixels = malloc( w * h * 4 ), *back = calloc( w * h, 4 );
    WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;
    LARGE_INTEGER zero = {0};
    IStream *stream;
    HRESULT hr;

    for (UINT i = 0; i < w * h * 4; i++) pixels[i] = i * 31 >> 3;
    CoInitializeEx( NULL, COINIT_MULTITHREADED );
    hr = CoCreateInstance( &CLSID_WICImagingFactory, NULL, CLSCTX_INPROC_SERVER, &IID_IWICImagingFactory, (void **)&factory );
    CHECK( hr == S_OK, hr, 0 );
    CreateStreamOnHGlobal( NULL, TRUE, &stream );
    hr = IWICImagingFactory_CreateEncoder( factory, &GUID_ContainerFormatPng, NULL, &encoder );
    if (hr == S_OK) hr = IWICBitmapEncoder_Initialize( encoder, stream, WICBitmapEncoderNoCache );
    if (hr == S_OK) hr = IWICBitmapEncoder_CreateNewFrame( encoder, &out, NULL );
    if (hr == S_OK) hr = IWICBitmapFrameEncode_Initialize( out, NULL );
    if (hr == S_OK) hr = IWICBitmapFrameEncode_SetSize( out, w, h );
    if (hr == S_OK) hr = IWICBitmapFrameEncode_SetPixelFormat( out, &format );
    if (hr == S_OK) hr = IWICBitmapFrameEncode_WritePixels( out, h, w * 4, w * h * 4, pixels );
    if (hr == S_OK) hr = IWICBitmapFrameEncode_Commit( out );
    if (hr == S_OK) hr = IWICBitmapEncoder_Commit( encoder );
    CHECK( hr == S_OK, hr, w * h );
    IStream_Seek( stream, zero, STREAM_SEEK_SET, NULL );
    hr = IWICImagingFactory_CreateDecoderFromStream( factory, stream, NULL, WICDecodeMetadataCacheOnLoad, &decoder );
    if (hr == S_OK) hr = IWICBitmapDecoder_GetFrame( decoder, 0, &in );
    if (hr == S_OK) hr = IWICBitmapFrameDecode_GetSize( in, &gw, &gh );
    if (hr == S_OK) hr = IWICBitmapFrameDecode_CopyPixels( in, NULL, w * 4, w * h * 4, back );
    CHECK( hr == S_OK && gw == w && gh == h && !memcmp( pixels, back, w * h * 4 ), hr, gw );
    if (in) IWICBitmapFrameDecode_Release( in );
    if (decoder) IWICBitmapDecoder_Release( decoder );
    if (out) IWICBitmapFrameEncode_Release( out );
    if (encoder) IWICBitmapEncoder_Release( encoder );
    IStream_Release( stream );
    IWICImagingFactory_Release( factory );
    CoUninitialize();
    free( pixels );
    free( back );
}

static void op_shell( void )
{
    WCHAR *path = NULL, from[MAX_PATH], to[MAX_PATH], dir[MAX_PATH];
    SHFILEOPSTRUCTW op = { .fFlags = FOF_NO_UI };
    HANDLE file;
    HRESULT hr = SHGetKnownFolderPath( rnd( 2 ) ? &FOLDERID_LocalAppData : &FOLDERID_SavedGames, KF_FLAG_CREATE, NULL, &path );

    CHECK( hr == S_OK && path && GetFileAttributesW( path ) != INVALID_FILE_ATTRIBUTES, hr, 0 );
    CoTaskMemFree( path );
    self->seq++;
    memset( from, 0, sizeof(from) );
    memset( to, 0, sizeof(to) );
    memset( dir, 0, sizeof(dir) );
    swprintf( dir, MAX_PATH - 1, L"%hs\\s%ld", self->dir, self->seq );
    swprintf( from, MAX_PATH - 1, L"%ls\\in\\deep", dir );
    CHECK( !SHCreateDirectoryExW( NULL, from, NULL ), 0, 0 );
    wcscat( from, L"\\file.txt" );
    file = CreateFileW( from, GENERIC_WRITE, 0, NULL, CREATE_NEW, 0, NULL );
    CHECK( file != INVALID_HANDLE_VALUE, 0, 0 );
    CloseHandle( file );
    swprintf( to, MAX_PATH - 1, L"%ls\\out", dir );
    swprintf( from, MAX_PATH - 1, L"%ls\\in", dir );
    from[wcslen( from ) + 1] = 0;
    op.wFunc = FO_COPY;
    op.pFrom = from;
    op.pTo = to;
    CHECK( !SHFileOperationW( &op ), 0, 0 );
    wcscat( to, L"\\deep\\file.txt" );
    CHECK( PathFileExistsW( to ), 0, 0 );
    op.wFunc = FO_DELETE;
    op.pFrom = dir;
    op.pTo = NULL;
    CHECK( !SHFileOperationW( &op ) && !PathFileExistsW( dir ), 0, 0 );
}

static void op_services( void )
{
    SC_HANDLE manager = OpenSCManagerW( NULL, NULL, SC_MANAGER_CONNECT | SC_MANAGER_ENUMERATE_SERVICE ), service;
    static char buffers[MAX_THREADS][0x20000];
    ENUM_SERVICE_STATUSW *list = (void *)buffers[self->id];
    SERVICE_STATUS status;
    DWORD need = 0, count = 0, resume = 0, one;

    CHECK( manager, 0, 0 );
    CHECK( EnumServicesStatusW( manager, SERVICE_WIN32 | SERVICE_DRIVER, SERVICE_STATE_ALL, list, sizeof(buffers[0]), &need, &count, &resume ) && count > 5, count, need );
    if (count)
    {
        one = rnd( count );
        service = OpenServiceW( manager, list[one].lpServiceName, SERVICE_QUERY_STATUS | SERVICE_QUERY_CONFIG );
        CHECK( service, one, count );
        CHECK( QueryServiceStatus( service, &status ) && status.dwServiceType == list[one].ServiceStatus.dwServiceType, status.dwServiceType, one );
        CHECK( QueryServiceConfigW( service, (void *)buffers[self->id], 8192, &need ), need, 0 );
        CloseServiceHandle( service );
    }
    CHECK( !OpenServiceW( manager, L"NoSuchService", SERVICE_QUERY_STATUS ) && GetLastError() == ERROR_SERVICE_DOES_NOT_EXIST, 0, 0 );
    CloseServiceHandle( manager );
}

static void op_account( void )
{
    char buffer[512], *text = NULL;
    WCHAR name[128], domain[128], user[128];
    DWORD size = sizeof(buffer), nlen = 128, dlen = 128, ulen = 128;
    SID_NAME_USE use;
    HANDLE token;
    PSID sid = NULL;

    CHECK( OpenProcessToken( GetCurrentProcess(), TOKEN_QUERY | TOKEN_DUPLICATE, &token ), 0, 0 );
    CHECK( GetTokenInformation( token, TokenUser, buffer, sizeof(buffer), &size ), size, 0 );
    CHECK( ConvertSidToStringSidA( ((TOKEN_USER *)buffer)->User.Sid, &text ) && !strncmp( text, "S-1-5-21-", 9 ), 0, 0 );
    CHECK( ConvertStringSidToSidA( text, &sid ) && EqualSid( sid, ((TOKEN_USER *)buffer)->User.Sid ), 0, 0 );
    CHECK( LookupAccountSidW( NULL, sid, name, &nlen, domain, &dlen, &use ) && GetUserNameW( user, &ulen ) && !lstrcmpiW( name, user ), nlen, ulen );
    LocalFree( sid );
    LocalFree( text );
    size = sizeof(buffer);
    CHECK( GetTokenInformation( token, TokenIntegrityLevel, buffer, sizeof(buffer), &size ), size, 0 );
    CloseHandle( token );
}

static void op_devices( void )
{
    HDEVINFO set = SetupDiGetClassDevsW( NULL, NULL, NULL, DIGCF_ALLCLASSES | DIGCF_PRESENT );
    SP_DEVINFO_DATA data = { sizeof(data) };
    DISPLAY_DEVICEW display = { sizeof(display) };
    WCHAR text[512];
    int count = 0;

    CHECK( set != INVALID_HANDLE_VALUE, 0, 0 );
    while (SetupDiEnumDeviceInfo( set, count, &data ))
    {
        CHECK( SetupDiGetDeviceInstanceIdW( set, &data, text, 512, NULL ) && text[0], count, 0 );
        SetupDiGetDeviceRegistryPropertyW( set, &data, SPDRP_HARDWAREID, NULL, (BYTE *)text, sizeof(text), NULL );
        count++;
    }
    CHECK( GetLastError() == ERROR_NO_MORE_ITEMS, count, 0 );
    CHECK( SetupDiDestroyDeviceInfoList( set ), 0, 0 );
    for (int i = 0; EnumDisplayDevicesW( NULL, i, &display, 0 ); i++) ;
}

static void op_network( void )
{
    ULONG size = 0x10000, tcp = 0x10000;
    IP_ADAPTER_ADDRESSES *list = malloc( size );
    MIB_TCPTABLE_OWNER_PID *table = malloc( tcp );
    ADDRINFOW hints = { .ai_family = AF_INET, .ai_socktype = SOCK_STREAM }, *found = NULL;
    WCHAR host[256];
    ULONG error;
    int ours = 0;

    error = GetAdaptersAddresses( AF_UNSPEC, GAA_FLAG_INCLUDE_PREFIX, NULL, list, &size );
    CHECK( !error || error == ERROR_NO_DATA, error, size );
    error = GetExtendedTcpTable( table, &tcp, FALSE, AF_INET, TCP_TABLE_OWNER_PID_ALL, 0 );
    CHECK( !error || error == ERROR_INSUFFICIENT_BUFFER, error, tcp );
    if (!error)
    {
        for (DWORD i = 0; i < table->dwNumEntries; i++) ours += table->table[i].dwState == MIB_TCP_STATE_LISTEN && ntohs( table->table[i].dwLocalPort ) == port;
        CHECK( ours == 1, ours, table->dwNumEntries );
    }
    CHECK( !GetAddrInfoW( L"localhost", L"80", &hints, &found ) && found && ((struct sockaddr_in *)found->ai_addr)->sin_addr.s_addr == htonl( INADDR_LOOPBACK ), 0, 0 );
    if (found) FreeAddrInfoW( found );
    CHECK( !GetHostNameW( host, 256 ) && host[0], 0, 0 );
    free( list );
    free( table );
}

static void op_select( void )
{
    SOCKET a[16], b[16], listener = socket( AF_INET, SOCK_STREAM, 0 );
    struct sockaddr_in addr = { .sin_family = AF_INET, .sin_addr.s_addr = htonl( INADDR_LOOPBACK ) };
    int len = sizeof(addr), one = rnd( 16 );
    WSANETWORKEVENTS events;
    WSAEVENT event = WSACreateEvent();
    struct timeval wait = { 20, 0 };
    WSAPOLLFD fds[16];
    fd_set set;
    char c = 0;

    CHECK( !bind( listener, (void *)&addr, len ) && !listen( listener, 16 ) && !getsockname( listener, (void *)&addr, &len ), WSAGetLastError(), 0 );
    FD_ZERO( &set );
    for (int i = 0; i < 16; i++)
    {
        a[i] = socket( AF_INET, SOCK_STREAM, 0 );
        CHECK( !connect( a[i], (void *)&addr, len ), WSAGetLastError(), i );
        b[i] = accept( listener, NULL, NULL );
        fds[i].fd = b[i];
        fds[i].events = POLLIN;
        FD_SET( b[i], &set );
    }
    CHECK( !WSAPoll( fds, 16, 0 ), one, 0 );
    CHECK( !WSAEventSelect( b[one], event, FD_READ | FD_CLOSE ), WSAGetLastError(), 0 );
    CHECK( send( a[one], "x", 1, 0 ) == 1, WSAGetLastError(), 0 );
    CHECK( WSAWaitForMultipleEvents( 1, &event, FALSE, 20000, FALSE ) == WSA_WAIT_EVENT_0, 0, 0 );
    CHECK( !WSAEnumNetworkEvents( b[one], event, &events ) && events.lNetworkEvents == FD_READ, events.lNetworkEvents, 0 );
    CHECK( select( 0, &set, NULL, NULL, &wait ) == 1 && FD_ISSET( b[one], &set ), one, 0 );
    CHECK( WSAPoll( fds, 16, 20000 ) == 1 && fds[one].revents == POLLRDNORM, fds[one].revents, one );
    CHECK( recv( b[one], &c, 1, 0 ) == 1 && c == 'x', c, one );
    closesocket( a[one] );
    CHECK( WSAWaitForMultipleEvents( 1, &event, FALSE, 20000, FALSE ) == WSA_WAIT_EVENT_0, 0, 0 );
    CHECK( !WSAEnumNetworkEvents( b[one], event, &events ) && events.lNetworkEvents == FD_CLOSE, events.lNetworkEvents, 0 );
    for (int i = 0; i < 16; i++)
    {
        if (i != one) closesocket( a[i] );
        closesocket( b[i] );
    }
    closesocket( listener );
    WSACloseEvent( event );
}

static void CALLBACK count_up( void *arg, BOOLEAN fired ) { InterlockedIncrement( arg ); }
static void CALLBACK mm_count( UINT id, UINT msg, DWORD_PTR user, DWORD_PTR a, DWORD_PTR b ) { InterlockedIncrement( (LONG *)user ); }

static void CALLBACK count_slowly( void *arg, BOOLEAN fired ) { InterlockedIncrement( arg ); Sleep( 20 ); InterlockedIncrement( (LONG *)arg + 1 ); }

static void op_timers( void )
{
    HANDLE queue = CreateTimerQueue(), timer[10], wait;
    LONG slow[2] = {0};
    static LONG ticks[MAX_THREADS];  /* a late multimedia timer may still write here */
    LONG count[10] = {0}, called = 0, after;
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    DWORD start = GetTickCount();
    UINT id;

    for (int i = 0; i < 10; i++) CHECK( CreateTimerQueueTimer( &timer[i], queue, count_up, &count[i], 1 + i, i % 2 ? 1 : 0, 0 ), i, 0 );
    ticks[self->id] = 0;
    id = timeSetEvent( 1, 0, mm_count, (DWORD_PTR)&ticks[self->id], TIME_PERIODIC | TIME_KILL_SYNCHRONOUS );
    CHECK( id, 0, 0 );
    CHECK( RegisterWaitForSingleObject( &wait, event, count_up, &called, INFINITE, WT_EXECUTEDEFAULT ), 0, 0 );
    SetEvent( event );
    while ((!called || !ticks[self->id] || !count[0] || count[1] < 2) && GetTickCount() - start < 20000) Sleep( 1 );
    CHECK( called == 1 && ticks[self->id] && count[0] == 1 && count[1] >= 2, count[0], count[1] );
    CHECK( UnregisterWaitEx( wait, INVALID_HANDLE_VALUE ), 0, 0 );
    CHECK( !timeKillEvent( id ), 0, 0 );
    for (int i = 0; i < 5; i++) CHECK( DeleteTimerQueueTimer( queue, timer[i], INVALID_HANDLE_VALUE ), i, 0 );
    after = count[1];
    CHECK( DeleteTimerQueueEx( queue, INVALID_HANDLE_VALUE ), 0, 0 );
    CHECK( after == count[1], after, count[1] );

    queue = CreateTimerQueue();    /* and once more, sure to hit the moment when three of them are at work */
    for (int i = 0; i < 3; i++) CHECK( CreateTimerQueueTimer( &timer[i], queue, count_slowly, slow, 1, 0, WT_EXECUTELONGFUNCTION ), i, 0 );
    for (start = GetTickCount(); slow[0] < 3 && GetTickCount() - start < 20000;) Sleep( 1 );
    CHECK( DeleteTimerQueueEx( queue, INVALID_HANDLE_VALUE ), 0, 0 );
    CHECK( slow[0] == 3 && slow[1] == 3, slow[0], slow[1] );
    CloseHandle( event );
}

/* the ends of buffers and numbers */
static void op_edges( void )
{
    static const char full[] = "[1111:2222:3333:4444:5555:6666:7777:8888%4294967295]:65535";
    static void *(CDECL *aligned_malloc)( size_t, size_t ), *(CDECL *aligned_realloc)( void *, size_t, size_t ), (CDECL *aligned_free)( void * );
    SOCKADDR_IN6 addr = { AF_INET6, 0xffff };
    WCHAR name[MAX_PATH], pathW[MAX_PATH], shortW[10];
    char path[MAX_PATH + 20], text[100], longA[700];
    WNDCLASSA cls = { 0, DefWindowProcA, 0, 0, GetModuleHandleA( NULL ) };
    WNDCLASSW clsW = { 0, DefWindowProcW, 0, 0, cls.hInstance };
    WCHAR longW[700];
    WNDCLASSA infoA;
    WNDCLASSW infoW;
    WIN32_FIND_DATAA data;
    DWORD len, size;
    void *ptr, *more;
    HANDLE find, dup;
    struct timeval wait = { 0, 1000 };
    BOOL off = FALSE;
    SOCKET s;
    fd_set set;

    len = GetModuleFileNameW( NULL, name, MAX_PATH );
    size = 1 + rnd( 9 );
    memset( shortW, 0x55, sizeof(shortW) );
    CHECK( GetModuleFileNameW( NULL, shortW, size ) == size && GetLastError() == ERROR_INSUFFICIENT_BUFFER, len, size );
    CHECK( !shortW[size - 1] && !wcsncmp( shortW, name, size - 1 ), size, shortW[size - 1] );
    size = 1 + rnd( 9 );
    memset( text, 0x55, sizeof(text) );
    CHECK( GetModuleFileNameA( NULL, text, size ) == size && !text[size - 1], size, text[size - 1] );

    sprintf( path, "%s\\listed", self->dir );
    CHECK( CreateDirectoryA( path, NULL ), 0, 0 );
    strcat( path, "\\*" );
    find = FindFirstFileA( path, &data );
    CHECK( find != INVALID_HANDLE_VALUE, 0, 0 );
    path[strlen( path ) - 2] = 0;
    CHECK( RemoveDirectoryA( path ), 0, 0 );
    FindClose( find );

    if (!aligned_malloc)
    {
        HMODULE crt = LoadLibraryA( "ucrtbase" );
        aligned_realloc = (void *)GetProcAddress( crt, "_aligned_realloc" );
        aligned_free = (void *)GetProcAddress( crt, "_aligned_free" );
        aligned_malloc = (void *)GetProcAddress( crt, "_aligned_malloc" );
    }
    CHECK( !(ptr = aligned_malloc( (size_t)0 - 1 - rnd( 24 ), 16 )), 0, 0 );
    ptr = aligned_malloc( 100, 16 );
    memset( ptr, 7, 100 );
    CHECK( !(more = aligned_realloc( ptr, (size_t)0 - 1 - rnd( 24 ), 16 )), 0, 0 );
    if (!more) CHECK( ((char *)ptr)[99] == 7 && !((DWORD_PTR)ptr & 15), 0, 0 );
    aligned_free( more ? more : ptr );

    for (int i = 0; i < 16; i++) addr.sin6_addr.s6_addr[i] = (i / 2 + 1) * 0x11;
    addr.sin6_scope_id = ~0u;
    len = sizeof(text);
    CHECK( !WSAAddressToStringA( (SOCKADDR *)&addr, sizeof(addr), NULL, text, &len ) && !strcmp( text, full ) && len == sizeof(full), len, 0 );
    len = MAX_PATH;
    CHECK( !WSAAddressToStringW( (SOCKADDR *)&addr, sizeof(addr), NULL, pathW, &len ) && len == sizeof(full), len, 0 );

    /* a socket that ws2_32 didn't make, and things that are no socket */
    s = socket( AF_INET, SOCK_DGRAM, 0 );
    CHECK( !WSAIoctl( s, _WSAIOW( IOC_VENDOR, 15 ) /* SIO_UDP_NETRESET */, &off, sizeof(off), NULL, 0, &len, NULL, NULL ), WSAGetLastError(), 0 );
    CHECK( DuplicateHandle( GetCurrentProcess(), (HANDLE)s, GetCurrentProcess(), &dup, 0, FALSE, DUPLICATE_SAME_ACCESS ), 0, 0 );
    CHECK( !closesocket( (SOCKET)dup ), WSAGetLastError(), 0 );
    CHECK( !closesocket( s ), WSAGetLastError(), 0 );
    dup = rnd( 2 ) ? CreateEventW( NULL, TRUE, FALSE, NULL ) : CreateFileW( name, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, 0 );
    FD_ZERO( &set );
    FD_SET( (SOCKET)dup, &set );
    CHECK( select( 0, &set, NULL, NULL, &wait ) == SOCKET_ERROR && WSAGetLastError() == WSAENOTSOCK, WSAGetLastError(), 0 );
    CHECK( closesocket( (SOCKET)dup ) == SOCKET_ERROR && WSAGetLastError() == WSAENOTSOCK, WSAGetLastError(), 0 );
    CHECK( CloseHandle( dup ), 0, 0 );

    /* a window class may have up to 255 letters in its name */
    size = 200 + rnd( 400 );
    memset( longA, 'c', sizeof(longA) );
    sprintf( longA, "%08lx", GetCurrentThreadId() );
    longA[8] = 'c';
    longA[size] = 0;
    for (len = 0; len <= size; len++) longW[len] = longA[len];
    cls.lpszClassName = longA;
    clsW.lpszClassName = longW;
    CHECK( !RegisterClassA( &cls ) == (size > 255), size, 0 );
    CHECK( !GetClassInfoA( clsW.hInstance, longA, &infoA ) == (size > 255), size, 1 );
    CHECK( !UnregisterClassA( longA, cls.hInstance ) == (size > 255), size, 2 );
    CHECK( !RegisterClassW( &clsW ) == (size > 255), size, 3 );
    CHECK( !GetClassInfoW( clsW.hInstance, longW, &infoW ) == (size > 255), size, 4 );
    CHECK( !UnregisterClassW( longW, cls.hInstance ) == (size > 255), size, 5 );
}

static void op_version( void )
{
    WCHAR path[MAX_PATH], text[200];
    OSVERSIONINFOEXW info = { sizeof(info), 10 };
    ULARGE_INTEGER avail, total;
    VS_FIXEDFILEINFO *fixed;
    SYSTEM_POWER_STATUS power;
    DWORD size, handle, serial;
    void *data;
    UINT len;

    GetSystemDirectoryW( path, MAX_PATH );
    CHECK( GetDiskFreeSpaceExW( path, &avail, &total, NULL ) && total.QuadPart >= avail.QuadPart, 0, 0 );
    CHECK( GetVolumeInformationW( L"C:\\", text, 200, &serial, NULL, NULL, NULL, 0 ), 0, 0 );
    CHECK( GetDriveTypeW( L"C:\\" ) == DRIVE_FIXED, GetDriveTypeW( L"C:\\" ), 0 );
    wcscat( path, rnd( 2 ) ? L"\\user32.dll" : L"\\dbghelp.dll" );
    size = GetFileVersionInfoSizeW( path, &handle );
    CHECK( size, 0, 0 );
    data = malloc( size + 1 );
    CHECK( GetFileVersionInfoW( path, 0, size, data ) && VerQueryValueW( data, L"\\", (void **)&fixed, &len ) && fixed->dwSignature == 0xfeef04bd, size, 0 );
    free( data );
    VerifyVersionInfoW( &info, VER_MAJORVERSION, VerSetConditionMask( 0, VER_MAJORVERSION, VER_GREATER_EQUAL ) );
    CHECK( FormatMessageW( FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, ERROR_FILE_NOT_FOUND, 0x409, text, 200, NULL ) && !wcsncmp( text, L"File not found", 14 ), text[0], 0 );
    GetSystemPowerStatus( &power );
}

static LRESULT CALLBACK language_proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    if (msg == WM_INPUTLANGCHANGE) *(WPARAM *)GetWindowLongPtrW( hwnd, GWLP_USERDATA ) = wp;
    return DefWindowProcW( hwnd, msg, wp, lp );
}

static INT_PTR CALLBACK result_proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    return msg == WM_INITDIALOG && EndDialog( hwnd, lp );
}

/* The keyboard's language, and settings of the own process. No window appears, but it has the focus of its thread. */
static void op_settings( void )
{
    static const struct { WORD id; BYTE charset; } languages[] =
    {
        { 0x0412, HANGUL_CHARSET }, { 0x0411, SHIFTJIS_CHARSET }, { 0x0804, GB2312_CHARSET }, { 0x0404, CHINESEBIG5_CHARSET },
        { 0x0419, RUSSIAN_CHARSET }, { 0x0408, GREEK_CHARSET }, { 0x041f, TURKISH_CHARSET }, { 0x040d, HEBREW_CHARSET },
        { 0x0401, ARABIC_CHARSET }, { 0x0415, EASTEUROPE_CHARSET }, { 0x0407, ANSI_CHARSET }, { 0x041e, THAI_CHARSET },
    };
    static DPI_AWARENESS_CONTEXT (WINAPI *process_context)( HANDLE );
    HKL layout = GetKeyboardLayout( 0 ), now, set[2] = { (HKL)(ULONG_PTR)0x55555555, (HKL)(ULONG_PTR)0x55555555 };
    int n = rnd( ARRAYSIZE(languages) );
    struct { DLGTEMPLATE head; WORD menu, class, title; } dialog = { { WS_POPUP, 0, 0, 0, 0, 10, 10 } };
    INT_PTR result = (INT_PTR)((ULONG_PTR)rnd( 0x7fffffff ) << (rnd( 2 ) * 16)) + 1, got;
    WPARAM charset = ~0u;
    HANDLE process;
    HWND hwnd;

    CHECK( SystemParametersInfoW( SPI_GETDEFAULTINPUTLANG, 0, set, 0 ), 0, 0 );
    CHECK( LOWORD( set[0] ) == LOWORD( layout ) && set[1] == (HKL)(ULONG_PTR)0x55555555, LOWORD( set[0] ), (ULONG_PTR)set[1] );

    if (!process_context)
    {
        BOOL (WINAPI *set_context)( DPI_AWARENESS_CONTEXT ) = (void *)GetProcAddress( GetModuleHandleA( "user32" ), "SetProcessDpiAwarenessContext" );
        set_context( DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE );  /* only the first time counts */
        process_context = (void *)GetProcAddress( GetModuleHandleA( "user32" ), "GetDpiAwarenessContextForProcess" );
    }
    process = OpenProcess( PROCESS_QUERY_INFORMATION, FALSE, GetCurrentProcessId() );
    CHECK( process_context( process ) == process_context( GetCurrentProcess() ), (ULONG_PTR)process_context( process ), 0 );
    CloseHandle( process );

    got = DialogBoxIndirectParamW( NULL, &dialog.head, 0, result_proc, result );
    CHECK( got == result, got >> 16, result >> 16 );

    hwnd = CreateWindowW( L"Static", L"language", WS_POPUP, 0, 0, 10, 10, 0, 0, 0, NULL );
    SetWindowLongPtrW( hwnd, GWLP_USERDATA, (LONG_PTR)&charset );
    SetWindowLongPtrW( hwnd, GWLP_WNDPROC, (LONG_PTR)language_proc );
    SetFocus( hwnd );
    now = (HKL)(ULONG_PTR)MAKELONG( LOWORD( layout ), languages[n].id );  /* these keys, in the language of the program */
    if (GetFocus() == hwnd && now != layout && ActivateKeyboardLayout( now, 0 ) && GetKeyboardLayout( 0 ) == now)
    {
        CHECK( charset == languages[n].charset, charset, languages[n].id );
        ActivateKeyboardLayout( layout, 0 );
    }
    DestroyWindow( hwnd );
}

static DWORD big_endian( const BYTE *data, int size ) { return size ? big_endian( data, size - 1 ) << 8 | data[size - 1] : 0; }

/* A font whose quotes are above what it says is its top: the box of such a letter can't be higher than the letter. */
static void op_lowfont( void )
{
    static const UINT formats[] = { GGO_METRICS, GGO_BITMAP, GGO_GRAY2_BITMAP, GGO_GRAY4_BITMAP, GGO_GRAY8_BITMAP, GGO_NATIVE };
    static const MAT2 same = { { 0, 1 }, { 0, 0 }, { 0, 0 }, { 0, 1 } };
    static BYTE *file;
    static DWORD size;
    HDC dc = CreateCompatibleDC( 0 );
    int height = 10 + rnd( 60 );
    HGDIOBJ font, old, memory;
    DWORD count = 0;
    char name[40];

    EnterCriticalSection( &lowfont_cs );
    if (!file)
    {
        BYTE *data, *end;

        old = SelectObject( dc, CreateFontA( -20, 0, 0, 0, 0, 0, 0, 0, ANSI_CHARSET, 0, 0, 0, 0, "Tahoma" ) );
        size = GetFontData( dc, 0, 0, NULL, 0 );
        CHECK( size && size != GDI_ERROR, size, 0 );
        data = malloc( size );
        GetFontData( dc, 0, 0, data, size );
        DeleteObject( SelectObject( dc, old ) );
        end = data + size;
        for (BYTE *table = data + 12; table < data + 12 + 16 * big_endian( data + 4, 2 ); table += 16)
        {
            BYTE *start = data + big_endian( table + 8, 4 );
            if (!memcmp( table, "OS/2", 4 )) start[74] = 1;  /* the top is at 256 to 511 of 2048 */
            if (!memcmp( table, "hhea", 4 )) start[4] = 1;
            if (!memcmp( table, "name", 4 ))
                for (BYTE *p = start; p < start + big_endian( table + 12, 4 ) && p + 12 <= end; p++)
                {
                    if (!memcmp( p, "\0T\0a\0h\0o\0m\0a", 12 )) p[1] = 'L';
                    if (!memcmp( p, "Tahoma", 6 )) p[0] = 'L';
                }
        }
        file = data;
    }
    LeaveCriticalSection( &lowfont_cs );

    memory = AddFontMemResourceEx( file, size, NULL, &count );
    CHECK( memory && count, count, 0 );
    font = CreateFontA( -height, 0, 0, 0, 0, 0, 0, 0, ANSI_CHARSET, 0, 0, 0, 0, "Lahoma" );
    old = SelectObject( dc, font );
    GetTextFaceA( dc, sizeof(name), name );
    if (!strcmp( name, "Lahoma" ))
    {
        for (int i = 0; i < 6; i++)
        {
            GLYPHMETRICS box = { 0 };
            DWORD need = GetGlyphOutlineA( dc, "\"'^A"[i % 4], formats[i], &box, 0, NULL, &same );
            CHECK( need != GDI_ERROR && need < 0x10000, need, formats[i] );
            CHECK( box.gmBlackBoxY <= 2 * height, box.gmBlackBoxY, height );
        }
    }
    DeleteObject( SelectObject( dc, old ) );
    DeleteDC( dc );
    RemoveFontMemResourceEx( memory );
}

/* Text and time for one language, which every thread changes for itself only. */
static void op_locale( void )
{
    static const WCHAR word[] = { 0xc2e4, 0xbc84, ' ', 'P', 'a', 'l', 'a', 'c', 'e', ' ', 0xe9, 0x4e2d, 0 };
    SYSTEMTIME st = { 2026, 12, 1, 28, 23, 59, 58, 0 }, local, back;
    TIME_ZONE_INFORMATION tz;
    WCHAR text[100], round[100];
    char utf8[100];
    int n;

    CHECK( GetTimeZoneInformation( &tz ) != TIME_ZONE_ID_INVALID, 0, 0 );
    CHECK( SystemTimeToTzSpecificLocalTime( &tz, &st, &local ) && TzSpecificLocalTimeToSystemTime( &tz, &local, &back ), 0, 0 );
    CHECK( back.wDay == 28 && back.wHour == 23 && back.wMinute == 59, back.wHour, back.wMinute );
    CHECK( GetDateFormatEx( L"en-US", 0, &st, L"yyyy-MM-dd dddd", text, 100, NULL ) && !wcscmp( text, L"2026-12-28 Monday" ), text[0], 0 );
    CHECK( GetNumberFormatEx( L"en-US", 0, L"1234567.891", NULL, text, 100 ) && !wcscmp( text, L"1,234,567.89" ), text[0], 0 );
    n = WideCharToMultiByte( CP_UTF8, 0, word, -1, utf8, 100, NULL, NULL );
    CHECK( n == 20 && MultiByteToWideChar( CP_UTF8, 0, utf8, n, round, 100 ) == ARRAYSIZE(word) && !wcscmp( word, round ), n, 0 );
    CHECK( LCMapStringEx( L"en-US", LCMAP_UPPERCASE, word, -1, text, 100, NULL, NULL, 0 ) && text[10] == 0xe9 - 0x20 && text[4] == 'A', text[10], text[4] );
    CHECK( CompareStringEx( L"en-US", NORM_IGNORECASE, L"palace", -1, L"PALACE", -1, NULL, NULL, 0 ) == CSTR_EQUAL, 0, 0 );
}

/* Side by side manifests: which comctl32 a thread gets depends on what it has activated. */
static void op_actctx( void )
{
    static const char manifest[] = "<assembly xmlns=\"urn:schemas-microsoft-com:asm.v1\" manifestVersion=\"1.0\"><dependency><dependentAssembly>"
        "<assemblyIdentity type=\"win32\" name=\"Microsoft.Windows.Common-Controls\" version=\"6.0.0.0\" processorArchitecture=\"*\" "
        "publicKeyToken=\"6595b64144ccf1df\" language=\"*\"/></dependentAssembly></dependency></assembly>";
    char path[MAX_PATH + 20];
    WCHAR name[MAX_PATH] = {0};
    ACTCTXA ctx = { sizeof(ctx), 0, path };
    ULONG_PTR cookie;
    HANDLE file, act;
    HMODULE dll;
    DWORD n;

    sprintf( path, "%s\\m%ld.manifest", self->dir, ++self->seq );
    file = CreateFileA( path, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL );
    CHECK( WriteFile( file, manifest, sizeof(manifest) - 1, &n, NULL ), 0, 0 );
    CloseHandle( file );
    act = CreateActCtxA( &ctx );
    CHECK( act != INVALID_HANDLE_VALUE, 0, 0 );
    if (act != INVALID_HANDLE_VALUE)
    {
        CHECK( ActivateActCtx( act, &cookie ), 0, 0 );
        dll = LoadLibraryW( L"comctl32.dll" );
        CHECK( dll && GetModuleFileNameW( dll, name, MAX_PATH ) && StrStrIW( name, L"common-controls_6595b64144ccf1df_6." ), 0, 0 );
        FreeLibrary( dll );
        CHECK( DeactivateActCtx( 0, cookie ), 0, 0 );
        ReleaseActCtx( act );
    }
    CHECK( DeleteFileA( path ), 0, 0 );
}

static void op_stack( void )
{
    void *frames[32];
    USHORT n = RtlCaptureStackBackTrace( 0, 32, frames, NULL );
    HMODULE module = NULL;

    CHECK( n >= 2 || sizeof(void *) == 4, n, 0 );  /* 32-bit code may have no frame pointers */
    for (int i = 0; i < n; i++)
        CHECK( GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, frames[i], &module ), i, frames[i] );
}

static void op_counters( void )
{
    PDH_FMT_COUNTERVALUE value;
    HQUERY query = NULL;
    HCOUNTER counter = NULL;
    LONG error = PdhOpenQueryW( NULL, 0, &query );

    CHECK( !error, error, 0 );
    error = PdhAddEnglishCounterW( query, L"\\System\\System Up Time", 0, &counter );
    CHECK( !error, error, 0 );
    CHECK( !PdhCollectQueryData( query ), 0, 0 );
    error = PdhGetFormattedCounterValue( counter, PDH_FMT_LARGE, NULL, &value );
    CHECK( !error || error == PDH_INVALID_DATA, error, 0 );
    CHECK( !PdhCloseQuery( query ), 0, 0 );
}

/* A tiny RPC service in a child process: call 0 opens a handle, call 1 gives its number back. */
static LONG rpc_opened;
static void __RPC_USER rpc_rundown( void *context ) { }

static void __RPC_STUB rpc_dispatch( PRPC_MESSAGE msg )
{
    DWORD in[5], value;
    NDR_SCONTEXT context;

    if (msg->ProcNum) memcpy( in, msg->Buffer, sizeof(in) );
    context = NDRSContextUnmarshall2( msg->Handle, msg->ProcNum ? in : NULL, msg->DataRepresentation, NULL, RPC_CONTEXT_HANDLE_DEFAULT_FLAGS );
    if (!msg->ProcNum) *NDRSContextValue( context ) = ULongToPtr( InterlockedIncrement( &rpc_opened ) );
    value = PtrToUlong( *NDRSContextValue( context ) );
    msg->BufferLength = 24;
    if (I_RpcGetBuffer( msg )) return;
    NDRSContextMarshall2( msg->Handle, context, msg->Buffer, rpc_rundown, NULL, RPC_CONTEXT_HANDLE_DEFAULT_FLAGS );
    ((DWORD *)msg->Buffer)[5] = value;
}

static RPC_DISPATCH_FUNCTION rpc_functions[] = { rpc_dispatch, rpc_dispatch, NULL };
static RPC_DISPATCH_TABLE rpc_table = { 2, rpc_functions };
static RPC_SERVER_INTERFACE rpc_interface = { sizeof(rpc_interface),
    {{ 0x51e0a9d2, 0x3b0c, 0x4f6e, { 0x9d, 0x55, 0x1b, 0x7a, 0x60, 0x2f, 0xc4, 0x18 }}, { 1, 0 }},
    {{ 0x8a885d04, 0x1ceb, 0x11c9, { 0x9f, 0xe8, 0x08, 0x00, 0x2b, 0x10, 0x48, 0x60 }}, { 2, 0 }}, &rpc_table };

static int rpc_server( char *name )
{
    HANDLE ready = OpenEventA( EVENT_MODIFY_STATE, FALSE, name );

    if (RpcServerUseProtseqEpA( (RPC_CSTR)"ncalrpc", RPC_C_PROTSEQ_MAX_REQS_DEFAULT, (RPC_CSTR)name, NULL )) return 5;
    if (RpcServerRegisterIf( &rpc_interface, NULL, NULL ) || RpcServerListen( 1, 20, TRUE )) return 6;
    SetEvent( ready );
    Sleep( 60000 );
    return 0;
}

static RPC_STATUS rpc_call( RPC_BINDING_HANDLE binding, int proc, DWORD data[6] )
{
    RPC_MESSAGE msg = { .Handle = binding, .ProcNum = proc, .DataRepresentation = 0x10, .BufferLength = 20,
                        .RpcInterfaceInformation = &rpc_interface };
    RPC_STATUS status;

    if ((status = I_RpcGetBuffer( &msg ))) return status;
    memcpy( msg.Buffer, data, 20 );
    if ((status = I_RpcSendReceive( &msg ))) return status;
    memcpy( data, msg.Buffer, 24 );
    I_RpcFreeBuffer( &msg );
    return RPC_S_OK;
}

static DWORD WINAPI rpc_client( void *binding )
{
    DWORD data[6] = {0}, value;
    RPC_STATUS status = rpc_call( binding, 0, data );

    value = data[5];
    for (int i = 0; i < 4 && !status; i++) if (!(status = rpc_call( binding, 1, data )) && data[5] != value) status = 1;
    return status;
}

/* every thread copies the same connection description and frees its copy */
static RPC_BINDING_HANDLE rpc_shared;

static void op_rpccopy( void )
{
    RPC_BINDING_HANDLE copy;
    RPC_CSTR string = NULL;

    for (int i = 0; i < 200; i++)
    {
        CHECK( !RpcBindingCopy( rpc_shared, &copy ), i, 0 );
        if (!i) CHECK( !RpcBindingToStringBindingA( copy, &string ) && !strcmp( (char *)string, "ncalrpc:[sp-rpc-shared]" ), 0, 0 );
        CHECK( !RpcBindingFree( &copy ) && !copy, i, 0 );
    }
    RpcStringFreeA( &string );
}

/* a service that is not there yet, that two threads talk to at the same moment, and that dies and comes back */
static void op_rpc( void )
{
    static LONG number;
    PROCESS_INFORMATION pi;
    STARTUPINFOA si = { sizeof(si) };
    char self_name[MAX_PATH], cmd[MAX_PATH + 60], name[40];
    RPC_BINDING_HANDLE binding;
    DWORD data[6] = {0}, code;
    RPC_CSTR string;
    RPC_STATUS status;
    HANDLE ready, threads[2];

    sprintf( name, "sp-rpc-%lx-%lx", GetCurrentProcessId(), InterlockedIncrement( &number ) );
    GetModuleFileNameA( NULL, self_name, MAX_PATH );
    sprintf( cmd, "\"%s\" rpc %s", self_name, name );
    ready = CreateEventA( NULL, FALSE, FALSE, name );
    RpcStringBindingComposeA( NULL, (RPC_CSTR)"ncalrpc", NULL, (RPC_CSTR)name, NULL, &string );
    CHECK( !(status = RpcBindingFromStringBindingA( string, &binding )), status, 0 );
    RpcStringFreeA( &string );

    for (int i = rnd( 3 ); i; i--) CHECK( (status = rpc_call( binding, 0, data )) == RPC_S_SERVER_UNAVAILABLE, status, i );
    for (int life = 0; life < 2; life++)
    {
        CHECK( CreateProcessA( NULL, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi ), life, 0 );
        CHECK( !WaitForSingleObject( ready, 25000 ), life, 0 );
        /* the connections of its first life are broken, and each of them may say so once */
        for (int i = 0; life && i < 3 && (status = rpc_call( binding, 0, data )); i++) ;
        CHECK( !life || !status, status, life );
        for (int i = 0; i < 2; i++) threads[i] = CreateThread( NULL, 0, rpc_client, binding, 0, NULL );
        for (int i = 0; i < 2; i++)
        {
            CHECK( !WaitForSingleObject( threads[i], 25000 ) && GetExitCodeThread( threads[i], &code ), life, i );
            CHECK( !code, code, life );
            CloseHandle( threads[i] );
        }
        TerminateProcess( pi.hProcess, 0 );
        WaitForSingleObject( pi.hProcess, 25000 );
        CloseHandle( pi.hProcess );
        CloseHandle( pi.hThread );
    }
    RpcBindingFree( &binding );
    CloseHandle( ready );
}

static const struct storm_op ops[] =
{
    { "http", op_http }, { "ahttp", op_ahttp }, { "inet", op_inet }, { "wmi", op_wmi }, { "crypt", op_crypt }, { "cert", op_cert },
    { "tls", op_tls }, { "protect", op_protect },
    { "dump", op_dump }, { "xml", op_xml }, { "marshal", op_marshal }, { "picture", op_picture }, { "shell", op_shell },
    { "services", op_services }, { "rpc", op_rpc }, { "rpccopy", op_rpccopy }, { "account", op_account }, { "devices", op_devices }, { "network", op_network },
    { "select", op_select }, { "timers", op_timers }, { "version", op_version }, { "edges", op_edges }, { "settings", op_settings }, { "lowfont", op_lowfont }, { "locale", op_locale }, { "actctx", op_actctx },
    { "stack", op_stack }, { "counters", op_counters },
};

int main( int argc, char **argv )
{
    struct sockaddr_in addr = { .sin_family = AF_INET, .sin_addr.s_addr = htonl( INADDR_LOOPBACK ) };
    int len = sizeof(addr);
    SOCKET listener;
    WSADATA wsa;

    if (argc > 1 && !strcmp( argv[1], "wait" )) Sleep( 60000 );
    if (argc > 2 && !strcmp( argv[1], "rpc" )) return rpc_server( argv[2] );
    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    WSAStartup( MAKEWORD( 2, 2 ), &wsa );
    InitializeCriticalSection( &dbghelp_cs );
    InitializeCriticalSection( &lowfont_cs );
    if (RpcBindingFromStringBindingA( (RPC_CSTR)"ncalrpc:[sp-rpc-shared]", &rpc_shared )) return 4;
    if (!(tls_cert = make_certificate()) || tls_cred( &tls_shared[0], FALSE ) || tls_cred( &tls_shared[1], TRUE )) return 5;
    listener = socket( AF_INET, SOCK_STREAM, 0 );
    if (bind( listener, (void *)&addr, len ) || listen( listener, 64 ) || getsockname( listener, (void *)&addr, &len )) return 4;
    port = ntohs( addr.sin_port );
    CloseHandle( CreateThread( NULL, 0, server, (void *)(ULONG_PTR)listener, 0, NULL ) );
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
