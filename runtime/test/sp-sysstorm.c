/* sp-sysstorm.exe [seconds [threads [seed [op,op,... or -op,op,...]]]]: more libraries that games, engines and protection
 * code use, by a few threads at once: bcrypt (hashes, aes, signatures, random), certificates and signature checks, network
 * adapters and their change notices, device lists, xaudio2, wmi, the shader compiler, known folders and shell links,
 * module versions, xinput, windows.gaming.input, power and thread priorities, c++ threads. Exit codes: sp-storm.h.
 * x86_64-w64-mingw32-gcc -O2 -static -o sp-sysstorm.exe sp-sysstorm.c -lbcrypt -lcrypt32 -lwintrust -liphlpapi -lsetupapi -lole32 -loleaut32 -luuid -lwbemuuid -lshell32 -lversion -lpowrprof -lavrt -lws2_32 -ladvapi32 -lshlwapi -lwininet -lsecur32 */
#define COBJMACROS
#define _WIN32_WINNT 0x0a00
#include <winsock2.h>
#include <ws2tcpip.h>
#include "sp-storm.h"
#include <initguid.h>
#include <bcrypt.h>
#include <wincrypt.h>
#include <wintrust.h>
#include <softpub.h>
#include <iphlpapi.h>
#include <setupapi.h>
#include <shlobj.h>
#include <knownfolders.h>
#include <shlwapi.h>
#include <wbemidl.h>
#include <powrprof.h>
#include <avrt.h>
#include <xaudio2.h>
#include <xinput.h>
#include <d3dcommon.h>
#include <wininet.h>

typedef struct { ULONG Number, MaxMhz, CurrentMhz, MhzLimit, MaxIdleState, CurrentIdleState; } CPU_POWER;  /* not in mingw */

static void fill( BYTE *p, int n, unsigned int s ) { for (int i = 0; i < n; i++) { s = s * 1103515245 + 12345; p[i] = s >> 16; } }

/* ---- bcrypt ---- */
static BCRYPT_ALG_HANDLE shared_sha, shared_aes;

static void op_hash( void )
{
    static const BYTE abc[32] = { 0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad };
    BCRYPT_ALG_HANDLE alg = shared_sha;
    BCRYPT_HASH_HANDLE hash, copy;
    BYTE out[32], out2[32], data[3000];
    BOOL own = rnd( 2 );
    int n = rnd( sizeof(data) ), at = rnd( n + 1 );
    NTSTATUS status;

    if (own) CHECK( !(status = BCryptOpenAlgorithmProvider( &alg, BCRYPT_SHA256_ALGORITHM, NULL, 0 )), status, 0 );
    CHECK( !(status = BCryptCreateHash( alg, &hash, NULL, 0, NULL, 0, 0 )), status, 0 );
    BCryptHashData( hash, (BYTE *)"a", 1, 0 );
    CHECK( !(status = BCryptDuplicateHash( hash, &copy, NULL, 0, 0 )), status, 0 );
    BCryptHashData( copy, (BYTE *)"bc", 2, 0 );
    CHECK( !(status = BCryptFinishHash( copy, out, 32, 0 )) && !memcmp( out, abc, 32 ), status, out[0] );
    BCryptDestroyHash( copy );
    BCryptDestroyHash( hash );
    fill( data, n, self->rnd );
    BCryptCreateHash( alg, &hash, NULL, 0, NULL, 0, 0 );
    BCryptHashData( hash, data, at, 0 );
    BCryptHashData( hash, data + at, n - at, 0 );
    BCryptFinishHash( hash, out, 32, 0 );
    BCryptDestroyHash( hash );
    CHECK( !(status = BCryptHash( alg, NULL, 0, data, n, out2, 32 )) && !memcmp( out, out2, 32 ), status, n );
    if (own) CHECK( !(status = BCryptCloseAlgorithmProvider( alg, 0 )), status, 0 );
}

static void op_aes( void )
{
    BCRYPT_KEY_HANDLE key;
    BYTE secret[16], iv[16], iv2[16], plain[2048], cipher[2064], back[2064];
    int n = rnd( 2000 ) + 1;
    ULONG len, len2;
    NTSTATUS status;

    fill( secret, 16, self->rnd );
    fill( iv, 16, self->rnd + 1 );
    fill( plain, n, self->rnd + 2 );
    CHECK( !(status = BCryptGenerateSymmetricKey( shared_aes, &key, NULL, 0, secret, 16, 0 )), status, 0 );
    memcpy( iv2, iv, 16 );
    CHECK( !(status = BCryptEncrypt( key, plain, n, NULL, iv2, 16, cipher, sizeof(cipher), &len, BCRYPT_BLOCK_PADDING )), status, n );
    CHECK( len == (n / 16 + 1) * 16, len, n );
    memcpy( iv2, iv, 16 );
    CHECK( !(status = BCryptDecrypt( key, cipher, len, NULL, iv2, 16, back, sizeof(back), &len2, BCRYPT_BLOCK_PADDING )), status, len );
    CHECK( len2 == n && !memcmp( plain, back, n ), len2, n );
    BCryptDestroyKey( key );
}

static void op_sign( void )
{
    BCRYPT_ALG_HANDLE alg;
    BCRYPT_KEY_HANDLE key, pub;
    BYTE hash[32], sig[64], blob[200];
    ULONG len;
    NTSTATUS status;

    fill( hash, 32, self->rnd );
    CHECK( !(status = BCryptOpenAlgorithmProvider( &alg, BCRYPT_ECDSA_P256_ALGORITHM, NULL, 0 )), status, 0 );
    CHECK( !(status = BCryptGenerateKeyPair( alg, &key, 256, 0 )), status, 0 );
    CHECK( !(status = BCryptFinalizeKeyPair( key, 0 )), status, 0 );
    CHECK( !(status = BCryptSignHash( key, NULL, hash, 32, sig, 64, &len, 0 )) && len == 64, status, len );
    CHECK( !(status = BCryptExportKey( key, NULL, BCRYPT_ECCPUBLIC_BLOB, blob, sizeof(blob), &len, 0 )), status, len );
    CHECK( !(status = BCryptImportKeyPair( alg, NULL, BCRYPT_ECCPUBLIC_BLOB, &pub, blob, len, 0 )), status, len );
    CHECK( !(status = BCryptVerifySignature( pub, NULL, hash, 32, sig, 64, 0 )), status, 0 );
    hash[rnd( 32 )] ^= 1;
    CHECK( BCryptVerifySignature( pub, NULL, hash, 32, sig, 64, 0 ) == (NTSTATUS)0xc000a000, 0, 0 );
    BCryptDestroyKey( pub );
    BCryptDestroyKey( key );
    BCryptCloseAlgorithmProvider( alg, 0 );
}

static void op_random( void )
{
    BYTE a[64] = {0}, b[64] = {0};
    HCRYPTPROV prov;

    CHECK( !BCryptGenRandom( NULL, a, 64, BCRYPT_USE_SYSTEM_PREFERRED_RNG ), 0, 0 );
    CHECK( CryptAcquireContextA( &prov, NULL, NULL, PROV_RSA_AES, CRYPT_VERIFYCONTEXT ), 0, 0 );
    CHECK( CryptGenRandom( prov, 64, b ), 0, 0 );
    CHECK( memcmp( a, b, 64 ), 0, 0 );
    CHECK( CryptReleaseContext( prov, 0 ), 0, 0 );
}

/* ---- certificates ---- */
static void op_certs( void )
{
    HCERTSTORE store = CertOpenSystemStoreA( 0, rnd( 2 ) ? "ROOT" : "CA" ), mem;
    PCCERT_CONTEXT cert = NULL, other;
    int count = 0;
    char name[300];

    CHECK( store != NULL, 0, 0 );
    mem = CertOpenStore( CERT_STORE_PROV_MEMORY, 0, 0, CERT_STORE_CREATE_NEW_FLAG, NULL );
    while ((cert = CertEnumCertificatesInStore( store, cert )) && count < 12)
    {
        count++;
        CHECK( CertGetNameStringA( cert, CERT_NAME_SIMPLE_DISPLAY_TYPE, 0, NULL, name, sizeof(name) ) > 0, count, 0 );
        CHECK( CertAddCertificateContextToStore( mem, cert, CERT_STORE_ADD_ALWAYS, &other ), count, 0 );
        if (other) CHECK( other->cbCertEncoded == cert->cbCertEncoded && !memcmp( other->pbCertEncoded, cert->pbCertEncoded, cert->cbCertEncoded ), count, 0 );
        if (other && !rnd( 4 ))
        {
            CERT_CHAIN_PARA para = { sizeof(para) };
            PCCERT_CHAIN_CONTEXT chain;
            CHECK( CertGetCertificateChain( NULL, other, NULL, mem, &para, CERT_CHAIN_CACHE_ONLY_URL_RETRIEVAL, NULL, &chain ), count, 0 );
            if (chain) CertFreeCertificateChain( chain );
        }
        if (other) CertFreeCertificateContext( other );
    }
    if (cert) CertFreeCertificateContext( cert );
    for (cert = NULL; (cert = CertEnumCertificatesInStore( mem, cert )); ) count--;
    CHECK( !count, count, 0 );
    CertCloseStore( mem, 0 );
    CHECK( CertCloseStore( store, 0 ), 0, 0 );
}

static void op_trust( void )
{
    WCHAR path[MAX_PATH];
    WINTRUST_FILE_INFO file = { sizeof(file), path };
    WINTRUST_DATA data = { sizeof(data), NULL, NULL, WTD_UI_NONE, WTD_REVOKE_NONE, WTD_CHOICE_FILE };
    GUID action = WINTRUST_ACTION_GENERIC_VERIFY_V2;
    LONG res;

    GetSystemDirectoryW( path, MAX_PATH );
    lstrcatW( path, rnd( 2 ) ? L"\\kernel32.dll" : L"\\nothing-here.dll" );
    data.pFile = &file;
    data.dwStateAction = WTD_STATEACTION_VERIFY;
    res = WinVerifyTrust( INVALID_HANDLE_VALUE, &action, &data );
    CHECK( res, res, 0 );   /* wine's files have no signature */
    data.dwStateAction = WTD_STATEACTION_CLOSE;
    WinVerifyTrust( INVALID_HANDLE_VALUE, &action, &data );
}

/* ---- network ---- */
static void op_adapters( void )
{
    ULONG size = 0, res;
    IP_ADAPTER_ADDRESSES *list = NULL;
    FIXED_INFO *info;
    MIB_IPFORWARDTABLE *routes;

    for (int i = 0; i < 4; i++)
    {
        res = GetAdaptersAddresses( rnd( 2 ) ? AF_UNSPEC : AF_INET, GAA_FLAG_INCLUDE_PREFIX, NULL, list, &size );
        if (res != ERROR_BUFFER_OVERFLOW) break;
        list = realloc( list, size );
    }
    CHECK( !res || res == ERROR_NO_DATA || res == ERROR_BUFFER_OVERFLOW, res, size );
    if (!res) for (IP_ADAPTER_ADDRESSES *a = list; a; a = a->Next) CHECK( a->AdapterName && a->AdapterName[0], a, 0 );
    free( list );
    size = 0;
    GetNetworkParams( NULL, &size );
    info = malloc( size + 200 );
    size += 200;
    CHECK( !(res = GetNetworkParams( info, &size )) || res == ERROR_BUFFER_OVERFLOW, res, size );
    free( info );
    size = 0;
    GetIpForwardTable( NULL, &size, FALSE );
    size += 500;
    routes = malloc( size );
    res = GetIpForwardTable( routes, &size, TRUE );
    CHECK( !res || res == ERROR_NO_DATA || res == ERROR_INSUFFICIENT_BUFFER, res, size );
    free( routes );
}

static void WINAPI address_changed( void *ctx, MIB_UNICASTIPADDRESS_ROW *row, MIB_NOTIFICATION_TYPE type )
{
    CHECK( *(LONG *)ctx == 1234, *(LONG *)ctx, type );
}
static void op_notify( void )
{
    LONG *ctx = malloc( sizeof(*ctx) );
    HANDLE handle = NULL, h;
    OVERLAPPED ov = { .hEvent = CreateEventA( NULL, TRUE, FALSE, NULL ) };
    DWORD res, got;

    *ctx = 1234;
    res = NotifyUnicastIpAddressChange( AF_UNSPEC, address_changed, ctx, rnd( 2 ), &handle );
    CHECK( !res, res, 0 );
    if (rnd( 2 )) Sleep( rnd( 3 ) );
    if (!res) CHECK( !(res = CancelMibChangeNotify2( handle )), res, 0 );
    *ctx = 0;   /* nobody may come after the cancel */
    free( ctx );
    res = NotifyAddrChange( &h, &ov );
    CHECK( res == ERROR_IO_PENDING, res, 0 );
    CHECK( CancelIPChangeNotify( &ov ), 0, 0 );
    CHECK( !GetOverlappedResult( h, &ov, &got, TRUE ) && GetLastError() == ERROR_OPERATION_ABORTED, GetLastError(), 0 );
    CloseHandle( ov.hEvent );
}

/* ---- devices ---- */
static void op_devices( void )
{
    HDEVINFO set = SetupDiGetClassDevsA( NULL, rnd( 2 ) ? "PCI" : NULL, NULL, DIGCF_ALLCLASSES | DIGCF_PRESENT );
    SP_DEVINFO_DATA dev = { sizeof(dev) };
    char id[300];
    DWORD type;
    int i;

    CHECK( set != INVALID_HANDLE_VALUE, 0, 0 );
    for (i = 0; SetupDiEnumDeviceInfo( set, i, &dev ); i++)
    {
        CHECK( SetupDiGetDeviceInstanceIdA( set, &dev, id, sizeof(id), NULL ), i, 0 );
        SetupDiGetDeviceRegistryPropertyA( set, &dev, SPDRP_HARDWAREID, &type, (BYTE *)id, sizeof(id), NULL );
        SetupDiGetDeviceRegistryPropertyA( set, &dev, SPDRP_FRIENDLYNAME, &type, (BYTE *)id, sizeof(id), NULL );
    }
    CHECK( GetLastError() == ERROR_NO_MORE_ITEMS, GetLastError(), i );
    CHECK( SetupDiDestroyDeviceInfoList( set ), 0, 0 );
}

static void op_display( void )
{
    DISPLAY_DEVICEA adapter = { sizeof(adapter) }, monitor = { sizeof(monitor) };
    MEMORYSTATUSEX mem = { sizeof(mem) };
    DEVMODEA mode = { .dmSize = sizeof(mode) };

    for (int i = 0; EnumDisplayDevicesA( NULL, i, &adapter, 0 ) && i < 8; i++) EnumDisplayDevicesA( adapter.DeviceName, 0, &monitor, EDD_GET_DEVICE_INTERFACE_NAME );
    EnumDisplaySettingsA( NULL, ENUM_CURRENT_SETTINGS, &mode );
    CHECK( GlobalMemoryStatusEx( &mem ) && mem.ullTotalPhys, 0, 0 );
}

/* ---- xaudio2 ---- */
typedef HRESULT (WINAPI *create_t)( IXAudio2 **, UINT32, XAUDIO2_PROCESSOR );
static create_t xaudio_create;
struct voice_cb { IXAudio2VoiceCallback iface; HANDLE ended; volatile LONG ends, alive; };
static void WINAPI vc_start( IXAudio2VoiceCallback *i, UINT32 n ) { CHECK( ((struct voice_cb *)i)->alive == 77, 0, 0 ); }
static void WINAPI vc_void( IXAudio2VoiceCallback *i ) { CHECK( ((struct voice_cb *)i)->alive == 77, 1, 0 ); }
static void WINAPI vc_ptr( IXAudio2VoiceCallback *i, void *p ) { CHECK( ((struct voice_cb *)i)->alive == 77, 2, 0 ); }
static void WINAPI vc_end( IXAudio2VoiceCallback *i, void *p )
{
    struct voice_cb *cb = (struct voice_cb *)i;
    CHECK( cb->alive == 77, 3, 0 );
    InterlockedIncrement( &cb->ends );
    SetEvent( cb->ended );
}
static void WINAPI vc_error( IXAudio2VoiceCallback *i, void *p, HRESULT hr ) { }
static IXAudio2VoiceCallbackVtbl vc_vtbl = { vc_start, vc_void, vc_void, vc_ptr, vc_end, vc_ptr, vc_error };
static IXAudio2 *shared_xa;
static IXAudio2MasteringVoice *shared_master;

static void op_xaudio( void )
{
    WAVEFORMATEX fmt = { WAVE_FORMAT_PCM, 2, 48000, 192000, 4, 16 };
    struct voice_cb cb = { { &vc_vtbl }, CreateEventA( NULL, FALSE, FALSE, NULL ), 0, 77 };
    IXAudio2SourceVoice *voice = NULL;
    short *data = calloc( 4800, 4 );
    XAUDIO2_BUFFER buf = { XAUDIO2_END_OF_STREAM, 4800, (BYTE *)data };
    XAUDIO2_VOICE_STATE state;
    HRESULT hr;
    int count = 1 + rnd( 4 );

    if (!shared_master) { CloseHandle( cb.ended ); free( data ); return; }
    hr = IXAudio2_CreateSourceVoice( shared_xa, &voice, &fmt, 0, 2.0f, rnd( 2 ) ? &cb.iface : NULL, NULL, NULL );
    CHECK( hr == S_OK, hr, 0 );
    if (voice)
    {
        for (int i = 0; i < count; i++) CHECK( !(hr = IXAudio2SourceVoice_SubmitSourceBuffer( voice, &buf, NULL )), hr, i );
        IXAudio2SourceVoice_GetState( voice, &state, 0 );
        CHECK( state.BuffersQueued == count, state.BuffersQueued, count );
        IXAudio2SourceVoice_SetVolume( voice, 0.5f, 0 );
        IXAudio2SourceVoice_SetFrequencyRatio( voice, 0.5f + rnd( 100 ) / 70.0f, 0 );
        CHECK( !(hr = IXAudio2SourceVoice_Start( voice, 0, 0 )), hr, 0 );
        Sleep( rnd( 30 ) );
        if (rnd( 2 )) IXAudio2SourceVoice_Stop( voice, 0, 0 );
        if (rnd( 2 )) IXAudio2SourceVoice_FlushSourceBuffers( voice );
        IXAudio2SourceVoice_DestroyVoice( voice );
    }
    cb.alive = 0;
    CloseHandle( cb.ended );
    free( data );
}

static void op_xaudio2( void )   /* engines of its own */
{
    IXAudio2 *xa = NULL;
    IXAudio2MasteringVoice *master = NULL;
    IXAudio2SubmixVoice *mix = NULL;
    HRESULT hr;

    if (!xaudio_create) return;
    hr = xaudio_create( &xa, 0, XAUDIO2_DEFAULT_PROCESSOR );
    CHECK( hr == S_OK, hr, 0 );
    if (!xa) return;
    hr = IXAudio2_CreateMasteringVoice( xa, &master, 2, 48000, 0, NULL, NULL, AudioCategory_GameEffects );
    if (!hr)
    {
        CHECK( !(hr = IXAudio2_CreateSubmixVoice( xa, &mix, 2, 48000, 0, 0, NULL, NULL )), hr, 0 );
        if (mix) IXAudio2SubmixVoice_DestroyVoice( mix );
        if (rnd( 2 )) IXAudio2_StopEngine( xa );
        if (rnd( 2 )) IXAudio2MasteringVoice_DestroyVoice( master );
    }
    IXAudio2_Release( xa );
}

/* ---- wmi ---- */
static void op_wmi( void )
{
    static const WCHAR *queries[] = { L"SELECT * FROM Win32_Processor", L"SELECT Name, AdapterRAM FROM Win32_VideoController", L"SELECT * FROM Win32_OperatingSystem",
                                      L"SELECT * FROM Win32_ComputerSystem", L"SELECT * FROM Win32_BaseBoard", L"SELECT * FROM Win32_PhysicalMemory", L"SELECT Caption FROM Win32_DiskDrive" };
    IWbemLocator *locator;
    IWbemServices *services = NULL;
    IEnumWbemClassObject *list = NULL;
    IWbemClassObject *obj;
    BSTR path, lang = SysAllocString( L"WQL" ), query = SysAllocString( queries[rnd( ARRAYSIZE(queries) )] );
    ULONG got;
    HRESULT hr;
    int count = 0;

    hr = CoCreateInstance( &CLSID_WbemLocator, NULL, CLSCTX_INPROC_SERVER, &IID_IWbemLocator, (void **)&locator );
    CHECK( hr == S_OK, hr, 0 );
    if (hr) return;
    path = SysAllocString( L"ROOT\\CIMV2" );
    hr = IWbemLocator_ConnectServer( locator, path, NULL, NULL, NULL, 0, NULL, NULL, &services );
    CHECK( hr == S_OK, hr, 0 );
    if (!hr)
    {
        hr = IWbemServices_ExecQuery( services, lang, query, WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY, NULL, &list );
        CHECK( hr == S_OK, hr, 0 );
        while (!hr && IEnumWbemClassObject_Next( list, 10000, 1, &obj, &got ) == S_OK && got)
        {
            VARIANT v;
            count++;
            VariantInit( &v );
            if (!IWbemClassObject_Get( obj, L"Name", 0, &v, NULL, NULL )) VariantClear( &v );
            IWbemClassObject_Release( obj );
        }
        CHECK( count, rnd( 1 ), 0 );
        if (list) IEnumWbemClassObject_Release( list );
        IWbemServices_Release( services );
    }
    IWbemLocator_Release( locator );
    SysFreeString( path );
    SysFreeString( lang );
    SysFreeString( query );
}

/* ---- the shader compiler ---- */
typedef HRESULT (WINAPI *compile_t)( const void *, SIZE_T, const char *, const void *, void *, const char *, const char *, UINT, UINT, ID3DBlob **, ID3DBlob ** );
static compile_t compile;
static void op_shader( void )
{
    static const char good[] = "cbuffer c : register(b0) { float4x4 m; float4 k[8]; };\n"
        "struct V { float4 p : SV_Position; float2 t : TEXCOORD0; };\n"
        "V main( float3 p : POSITION, float2 t : TEXCOORD0 ) { V v; v.p = mul( m, float4( p, 1 ) ); v.t = t;\n"
        "  for (int i = 0; i < 4; i++) v.p += k[i] * t.x; return v; }\n";
    static const char wrong[] = "float4 main() : SV_Target { return nothing; }";
    ID3DBlob *code = NULL, *errors = NULL;
    BOOL fine = rnd( 4 );
    HRESULT hr;

    if (!compile) return;
    hr = compile( fine ? good : wrong, fine ? sizeof(good) - 1 : sizeof(wrong) - 1, NULL, NULL, NULL, "main", fine ? "vs_5_0" : "ps_5_0", 0, 0, &code, &errors );
    CHECK( fine ? hr == S_OK && code : FAILED( hr ), hr, fine );
    if (code && fine) CHECK( !memcmp( ID3D10Blob_GetBufferPointer( code ), "DXBC", 4 ), ID3D10Blob_GetBufferSize( code ), 0 );
    if (code) ID3D10Blob_Release( code );
    if (errors) ID3D10Blob_Release( errors );
}

/* ---- the shell ---- */
static void op_folders( void )
{
    static const KNOWNFOLDERID *ids[] = { &FOLDERID_LocalAppData, &FOLDERID_Documents, &FOLDERID_SavedGames, &FOLDERID_RoamingAppData, &FOLDERID_ProgramData };
    WCHAR *path = NULL, *again = NULL;
    int i = rnd( ARRAYSIZE(ids) );
    IShellItem *item;
    HRESULT hr;

    CHECK( !(hr = SHGetKnownFolderPath( ids[i], KF_FLAG_CREATE, NULL, &path )) && path[1] == ':', hr, i );
    CHECK( !(hr = SHGetKnownFolderPath( ids[i], 0, NULL, &again )) && !lstrcmpW( path, again ), hr, i );
    CHECK( !(hr = SHCreateItemFromParsingName( path, NULL, &IID_IShellItem, (void **)&item )), hr, i );
    if (!hr) IShellItem_Release( item );
    CoTaskMemFree( path );
    CoTaskMemFree( again );
}

static void op_link( void )
{
    IShellLinkW *link;
    IPersistFile *file;
    WCHAR path[MAX_PATH], got[MAX_PATH];
    HRESULT hr = CoCreateInstance( &CLSID_ShellLink, NULL, CLSCTX_INPROC_SERVER, &IID_IShellLinkW, (void **)&link );

    CHECK( !hr, hr, 0 );
    if (hr) return;
    wsprintfW( path, L"%hs\\%u.lnk", self->dir, rnd( 9 ) );
    IShellLinkW_SetPath( link, L"C:\\windows\\system32\\cmd.exe" );
    IShellLinkW_SetArguments( link, L"/c" );
    IShellLinkW_QueryInterface( link, &IID_IPersistFile, (void **)&file );
    CHECK( !(hr = IPersistFile_Save( file, path, TRUE )), hr, 0 );
    CHECK( !(hr = IPersistFile_Load( file, path, STGM_READ )), hr, 0 );
    CHECK( !IShellLinkW_GetPath( link, got, MAX_PATH, NULL, 0 ) && StrStrIW( got, L"cmd.exe" ), got[0], 0 );
    IPersistFile_Release( file );
    IShellLinkW_Release( link );
    for (int i = 0; !DeleteFileW( path ) && i < 100; i++) Sleep( 20 );  /* wine's menubuilder may be reading it */
    CHECK( GetFileAttributesW( path ) == INVALID_FILE_ATTRIBUTES, 0, 0 );
}

static void op_version( void )
{
    static const char *names[] = { "kernel32.dll", "d3d11.dll", "ntdll.dll", "user32.dll" };
    const char *name = names[rnd( ARRAYSIZE(names) )];
    DWORD zero, size = GetFileVersionInfoSizeA( name, &zero );
    VS_FIXEDFILEINFO *info;
    void *data = malloc( size );
    UINT len;

    CHECK( size, size, 0 );
    CHECK( GetFileVersionInfoA( name, 0, size, data ), size, 0 );
    CHECK( VerQueryValueA( data, "\\", (void **)&info, &len ) && info->dwSignature == 0xfeef04bd, len, 0 );
    free( data );
}

/* ---- controllers, power, priorities ---- */
static DWORD (WINAPI *xi_state)( DWORD, XINPUT_STATE * );
static DWORD (WINAPI *xi_caps)( DWORD, DWORD, XINPUT_CAPABILITIES * );
static void op_xinput( void )
{
    XINPUT_STATE state;
    XINPUT_CAPABILITIES caps;
    DWORD res;

    for (int i = 0; i < 4; i++) { res = xi_state( i, &state ); CHECK( !res || res == ERROR_DEVICE_NOT_CONNECTED, res, i ); }
    res = xi_caps( rnd( 4 ), 0, &caps );
    CHECK( !res || res == ERROR_DEVICE_NOT_CONNECTED, res, 0 );
    CHECK( xi_state( 4, &state ) == ERROR_BAD_ARGUMENTS, 0, 0 );
}

static void op_power( void )
{
    SYSTEM_POWER_STATUS status;
    SYSTEM_INFO info;
    CPU_POWER *cpus;
    DWORD index = 0;
    HANDLE task;
    LONG res;

    GetSystemInfo( &info );
    cpus = calloc( 256, sizeof(*cpus) );
    CHECK( !(res = CallNtPowerInformation( ProcessorInformation, NULL, 0, cpus, 256 * sizeof(*cpus) )), res, 0 );
    CHECK( cpus[0].MaxMhz, cpus[0].MaxMhz, info.dwNumberOfProcessors );
    free( cpus );
    CHECK( GetSystemPowerStatus( &status ), 0, 0 );
    task = AvSetMmThreadCharacteristicsA( rnd( 2 ) ? "Pro Audio" : "Games", &index );
    CHECK( task != NULL && index, index, 0 );
    if (task) CHECK( AvRevertMmThreadCharacteristics( task ), index, 0 );
    SetThreadPriority( GetCurrentThread(), rnd( 2 ) ? THREAD_PRIORITY_HIGHEST : THREAD_PRIORITY_NORMAL );
    SetThreadExecutionState( ES_CONTINUOUS | (rnd( 2 ) ? ES_DISPLAY_REQUIRED : 0) );
}

/* ---- wininet, security ---- */
static void op_wininet( void )
{
    HINTERNET net = InternetOpenA( "storm", INTERNET_OPEN_TYPE_DIRECT, NULL, NULL, 0 ), con, req;
    char cookie[200], name[40];
    DWORD size = sizeof(cookie), flags;

    CHECK( net != NULL, 0, 0 );
    con = InternetConnectA( net, "127.0.0.1", 9, NULL, NULL, INTERNET_SERVICE_HTTP, 0, 0 );
    CHECK( con != NULL, 0, 0 );
    req = HttpOpenRequestA( con, "GET", "/", NULL, NULL, NULL, INTERNET_FLAG_RELOAD, 0 );
    CHECK( req != NULL, 0, 0 );
    if (!rnd( 4 )) CHECK( !HttpSendRequestA( req, NULL, 0, NULL, 0 ), 0, 0 );  /* nobody listens there */
    sprintf( name, "http://t%d.example/", self->id );
    CHECK( InternetSetCookieA( name, "a", "b" ), 0, 0 );
    CHECK( InternetGetCookieA( name, NULL, cookie, &size ) && !strcmp( cookie, "a=b" ), size, 0 );
    InternetGetConnectedState( &flags, 0 );
    if (rnd( 2 )) { InternetCloseHandle( req ); InternetCloseHandle( con ); }
    CHECK( InternetCloseHandle( net ), 0, 0 );
}

static void op_user( void )
{
    HANDLE token;
    BYTE buf[2000];
    char name[300], domain[300], *text = NULL;
    DWORD len, size = sizeof(name), size2 = sizeof(domain);
    SID_NAME_USE use;
    PSECURITY_DESCRIPTOR sd;

    CHECK( OpenProcessToken( GetCurrentProcess(), TOKEN_QUERY, &token ), 0, 0 );
    CHECK( GetTokenInformation( token, TokenUser, buf, sizeof(buf), &len ), len, 0 );
    CHECK( LookupAccountSidA( NULL, ((TOKEN_USER *)buf)->User.Sid, name, &size, domain, &size2, &use ), 0, 0 );
    size = sizeof(domain);
    CHECK( GetUserNameA( domain, &size ) && !strcmp( name, domain ), size, 0 );
    CHECK( GetTokenInformation( token, TokenGroups, buf, sizeof(buf), &len ), len, 0 );
    CloseHandle( token );
    len = 0;
    GetFileSecurityA( self->dir, DACL_SECURITY_INFORMATION, NULL, 0, &len );
    sd = malloc( len );
    CHECK( GetFileSecurityA( self->dir, DACL_SECURITY_INFORMATION, sd, len, &len ), len, 0 );
    free( sd );
    LocalFree( text );
}

/* ---- c++ threads: what msvcp140 gives std::thread, std::mutex and std::condition_variable ---- */
static int (__cdecl *mtx_init)( void **, int ), (__cdecl *mtx_lock)( void * ), (__cdecl *mtx_unlock)( void * ), (__cdecl *cnd_init)( void ** ), (__cdecl *cnd_wait)( void *, void * ), (__cdecl *cnd_signal)( void * ), (__cdecl *cnd_broadcast)( void * );
static void (__cdecl *mtx_destroy)( void * ), (__cdecl *cnd_destroy)( void * );
struct queue { void *mtx, *cnd; int items, taken; };
static DWORD WINAPI taker( void *arg )
{
    struct queue *q = arg;
    for (int i = 0; i < 50; i++)
    {
        mtx_lock( q->mtx );
        while (!q->items) cnd_wait( q->cnd, q->mtx );
        q->items--;
        q->taken++;
        mtx_unlock( q->mtx );
    }
    return 0;
}
static void op_cpp( void )
{
    struct queue q = {0};
    HANDLE threads[2];
    DWORD res;

    if (!mtx_init) return;
    CHECK( !mtx_init( &q.mtx, 1 ), 0, 0 );
    CHECK( !cnd_init( &q.cnd ), 0, 0 );
    for (int i = 0; i < 2; i++) threads[i] = CreateThread( NULL, 0, taker, &q, 0, NULL );
    for (int i = 0; i < 100; i++)
    {
        mtx_lock( q.mtx );
        q.items++;
        if (rnd( 2 )) cnd_signal( q.cnd );
        else cnd_broadcast( q.cnd );
        mtx_unlock( q.mtx );
    }
    res = WaitForMultipleObjects( 2, threads, TRUE, 20000 );
    CHECK( res == WAIT_OBJECT_0, res, q.items );
    CHECK( q.taken == 100 && !q.items, q.taken, q.items );
    for (int i = 0; i < 2; i++) CloseHandle( threads[i] );
    cnd_destroy( q.cnd );
    mtx_destroy( q.mtx );
}

static const struct storm_op ops[] =
{
    { "hash", op_hash }, { "aes", op_aes }, { "sign", op_sign }, { "random", op_random }, { "certs", op_certs }, { "trust", op_trust },
    { "adapters", op_adapters }, { "notify", op_notify }, { "devices", op_devices }, { "display", op_display },
    { "voices", op_xaudio }, { "engines", op_xaudio2 }, { "wmi", op_wmi }, { "shader", op_shader }, { "folders", op_folders },
    { "link", op_link }, { "version", op_version }, { "xinput", op_xinput }, { "power", op_power }, { "wininet", op_wininet },
    { "user", op_user }, { "cpp", op_cpp },
};


int main( int argc, char **argv )
{
    HMODULE xaudio = LoadLibraryA( "xaudio2_8.dll" ), pad = LoadLibraryA( "xinput1_4.dll" ), cpp = LoadLibraryA( "msvcp140.dll" );
    WSADATA wsa;
    HRESULT hr;

    setvbuf( stdout, NULL, _IONBF, 0 );
    WSAStartup( 0x202, &wsa );
    CoInitializeEx( NULL, COINIT_MULTITHREADED );   /* one is enough: the other threads are in the mta too */
    CoInitializeSecurity( NULL, -1, NULL, NULL, RPC_C_AUTHN_LEVEL_DEFAULT, RPC_C_IMP_LEVEL_IMPERSONATE, NULL, EOAC_NONE, NULL );
    BCryptOpenAlgorithmProvider( &shared_sha, BCRYPT_SHA256_ALGORITHM, NULL, 0 );
    BCryptOpenAlgorithmProvider( &shared_aes, BCRYPT_AES_ALGORITHM, NULL, 0 );
    compile = (compile_t)(void *)GetProcAddress( LoadLibraryA( "d3dcompiler_47.dll" ), "D3DCompile" );
    xi_state = (void *)GetProcAddress( pad, "XInputGetState" );
    xi_caps = (void *)GetProcAddress( pad, "XInputGetCapabilities" );
    mtx_init = (void *)GetProcAddress( cpp, "_Mtx_init" );
    mtx_lock = (void *)GetProcAddress( cpp, "_Mtx_lock" );
    mtx_unlock = (void *)GetProcAddress( cpp, "_Mtx_unlock" );
    mtx_destroy = (void *)GetProcAddress( cpp, "_Mtx_destroy" );
    cnd_init = (void *)GetProcAddress( cpp, "_Cnd_init" );
    cnd_wait = (void *)GetProcAddress( cpp, "_Cnd_wait" );
    cnd_signal = (void *)GetProcAddress( cpp, "_Cnd_signal" );
    cnd_broadcast = (void *)GetProcAddress( cpp, "_Cnd_broadcast" );
    cnd_destroy = (void *)GetProcAddress( cpp, "_Cnd_destroy" );
    xaudio_create = (create_t)(void *)GetProcAddress( xaudio, "XAudio2Create" );
    if (xaudio_create && !xaudio_create( &shared_xa, 0, XAUDIO2_DEFAULT_PROCESSOR ))
    {
        hr = IXAudio2_CreateMasteringVoice( shared_xa, &shared_master, 2, 48000, 0, NULL, NULL, AudioCategory_GameEffects );
        if (hr) { printf( "note: no sound device (%lx), no voices\n", (unsigned long)hr ); shared_master = NULL; }
    }

    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
