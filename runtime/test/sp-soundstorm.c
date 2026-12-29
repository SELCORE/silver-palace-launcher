/* sp-soundstorm: a few threads play silence at the same time in all the ways a game and its libraries do: WASAPI with and
 * without events, XAudio2, DirectSound, waveOut, plus device lists, device notifications and volume (sp-storm.h).
 * It only looks at outputs, never at a microphone: that would bring up a question on a Mac. No volume of the computer
 * is changed.
 *
 * sp-soundstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. Exit code 0 = fine, 1 = hung,
 * 2 = no such action, 3 = wrong results (listed), anything else = crashed. Without a sound device it only checks that
 * every way to open one says so (action "missing").
 * Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-soundstorm.exe sp-soundstorm.c -lole32 -loleaut32 -luuid -ldsound \
 *     -lwinmm -ldxguid
 */
#define _WIN32_WINNT 0x0A00
#define COBJMACROS
#define INITGUID
#include <winsock2.h>
#include <windows.h>
#include <initguid.h>
#include <mmdeviceapi.h>
#include <functiondiscoverykeys_devpkey.h>
#include <audioclient.h>
#include <audiopolicy.h>
#include <dsound.h>
#include <mmsystem.h>
#include <xaudio2.h>
#include "sp-storm.h"

static IMMDeviceEnumerator *get_devices( void )
{
    IMMDeviceEnumerator *devices = NULL;
    HRESULT hr = CoCreateInstance( &CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL, &IID_IMMDeviceEnumerator, (void **)&devices );

    CHECK( hr == S_OK && devices, hr, 0 );
    return devices;
}

static void *activate( REFIID iid )
{
    IMMDeviceEnumerator *devices = get_devices();
    IMMDevice *device = NULL;
    void *ret = NULL;
    HRESULT hr;

    if (!devices) return NULL;
    hr = IMMDeviceEnumerator_GetDefaultAudioEndpoint( devices, eRender, rnd( 3 ), &device );
    CHECK( hr == S_OK, hr, 0 );
    if (device)
    {
        hr = IMMDevice_Activate( device, iid, CLSCTX_ALL, NULL, &ret );
        CHECK( hr == S_OK && ret, hr, 0 );
        IMMDevice_Release( device );
    }
    IMMDeviceEnumerator_Release( devices );
    return ret;
}

/* one shared stream of silence: the events come, the position moves on, and it can be started again */
static void render( BOOL events )
{
    IAudioClient *client = activate( &IID_IAudioClient );
    REFERENCE_TIME duration = (10 + rnd( 100 )) * 10000, period, latency;
    HANDLE event = CreateEventW( NULL, FALSE, FALSE, NULL );
    IAudioRenderClient *out = NULL;
    IAudioClock *clock = NULL;
    WAVEFORMATEX *format = NULL;
    UINT32 frames = 0, padding;
    UINT64 pos, last = 0, freq = 0;
    BYTE *data;
    HRESULT hr;

    if (!client) { CloseHandle( event ); return; }
    CHECK( (hr = IAudioClient_GetMixFormat( client, &format )) == S_OK && format && format->nChannels && format->nSamplesPerSec, hr, 0 );
    CHECK( (hr = IAudioClient_GetDevicePeriod( client, &period, NULL )) == S_OK && period, hr, period );
    hr = IAudioClient_Initialize( client, AUDCLNT_SHAREMODE_SHARED, events ? AUDCLNT_STREAMFLAGS_EVENTCALLBACK : 0, duration, 0, format, NULL );
    CHECK( hr == S_OK, hr, duration );
    if (hr == S_OK)
    {
        if (events) CHECK( (hr = IAudioClient_SetEventHandle( client, event )) == S_OK, hr, 0 );
        CHECK( (hr = IAudioClient_GetBufferSize( client, &frames )) == S_OK && frames, hr, frames );
        CHECK( (hr = IAudioClient_GetStreamLatency( client, &latency )) == S_OK, hr, 0 );
        CHECK( (hr = IAudioClient_GetService( client, &IID_IAudioRenderClient, (void **)&out )) == S_OK, hr, 0 );
        CHECK( (hr = IAudioClient_GetService( client, &IID_IAudioClock, (void **)&clock )) == S_OK, hr, 0 );
        CHECK( (hr = IAudioClock_GetFrequency( clock, &freq )) == S_OK && freq, hr, 0 );
        for (int round = 1 + rnd( 2 ); round; round--)
        {
            CHECK( (hr = IAudioRenderClient_GetBuffer( out, frames, &data )) == S_OK && data, hr, frames );
            if (hr == S_OK) IAudioRenderClient_ReleaseBuffer( out, frames, AUDCLNT_BUFFERFLAGS_SILENT );
            CHECK( (hr = IAudioClient_Start( client )) == S_OK, hr, 0 );
            last = 0;
            for (int i = 2 + rnd( 10 ); i; i--)
            {
                if (events) CHECK( !WaitForSingleObject( event, 5000 ), i, 0 );
                else Sleep( 5 );
                CHECK( (hr = IAudioClient_GetCurrentPadding( client, &padding )) == S_OK && padding <= frames, hr, padding );
                if (padding < frames)
                {
                    CHECK( (hr = IAudioRenderClient_GetBuffer( out, frames - padding, &data )) == S_OK && data, hr, frames - padding );
                    if (hr == S_OK)
                    {
                        if (rnd( 2 )) memset( data, 0, (frames - padding) * format->nBlockAlign );
                        CHECK( (hr = IAudioRenderClient_ReleaseBuffer( out, frames - padding, AUDCLNT_BUFFERFLAGS_SILENT )) == S_OK, hr, 0 );
                    }
                }
                CHECK( (hr = IAudioClock_GetPosition( clock, &pos, NULL )) == S_OK && pos >= last, pos, last );
                last = pos;
            }
            CHECK( (hr = IAudioClient_Stop( client )) == S_OK, hr, 0 );
            CHECK( (hr = IAudioClient_Reset( client )) == S_OK, hr, 0 );
            CHECK( (hr = IAudioClient_GetCurrentPadding( client, &padding )) == S_OK && !padding, hr, padding );
        }
        if (clock) IAudioClock_Release( clock );
        if (rnd( 2 )) { if (out) IAudioRenderClient_Release( out ); out = NULL; }
    }
    CoTaskMemFree( format );
    IAudioClient_Release( client );
    if (out) IAudioRenderClient_Release( out );    /* may live longer than its client */
    CloseHandle( event );
}
static void op_events( void ) { render( TRUE ); }
static void op_push( void ) { render( FALSE ); }

static void op_list( void )
{
    IMMDeviceEnumerator *devices = get_devices();
    IMMDeviceCollection *list = NULL;
    IMMDevice *device, *same;
    UINT count = 0;
    HRESULT hr;

    if (!devices) return;
    CHECK( (hr = IMMDeviceEnumerator_EnumAudioEndpoints( devices, eRender, DEVICE_STATE_ACTIVE, &list )) == S_OK, hr, 0 );
    CHECK( IMMDeviceCollection_GetCount( list, &count ) == S_OK && count, count, 0 );
    for (UINT i = 0; i < count; i++)
    {
        IPropertyStore *props = NULL;
        PROPVARIANT name;
        WCHAR *id = NULL;
        DWORD state = 0;

        CHECK( (hr = IMMDeviceCollection_Item( list, i, &device )) == S_OK, hr, i );
        CHECK( (hr = IMMDevice_GetId( device, &id )) == S_OK && id && id[0], hr, i );
        CHECK( IMMDevice_GetState( device, &state ) == S_OK && state == DEVICE_STATE_ACTIVE, state, i );
        CHECK( (hr = IMMDevice_OpenPropertyStore( device, STGM_READ, &props )) == S_OK, hr, i );
        PropVariantInit( &name );
        CHECK( (hr = IPropertyStore_GetValue( props, &PKEY_Device_FriendlyName, &name )) == S_OK && name.vt == VT_LPWSTR, hr, name.vt );
        PropVariantClear( &name );
        IPropertyStore_Release( props );
        CHECK( (hr = IMMDeviceEnumerator_GetDevice( devices, id, &same )) == S_OK, hr, i );
        if (hr == S_OK) IMMDevice_Release( same );
        CoTaskMemFree( id );
        IMMDevice_Release( device );
    }
    IMMDeviceCollection_Release( list );
    IMMDeviceEnumerator_Release( devices );
}

struct notify { IMMNotificationClient iface; LONG ref; };
static HRESULT WINAPI notify_query( IMMNotificationClient *iface, REFIID iid, void **out ) { *out = iface; return S_OK; }
static ULONG WINAPI notify_addref( IMMNotificationClient *iface ) { return InterlockedIncrement( &((struct notify *)iface)->ref ); }
static ULONG WINAPI notify_release( IMMNotificationClient *iface ) { return InterlockedDecrement( &((struct notify *)iface)->ref ); }
static HRESULT WINAPI notify_state( IMMNotificationClient *iface, const WCHAR *id, DWORD state ) { return S_OK; }
static HRESULT WINAPI notify_added( IMMNotificationClient *iface, const WCHAR *id ) { return S_OK; }
static HRESULT WINAPI notify_removed( IMMNotificationClient *iface, const WCHAR *id ) { return S_OK; }
static HRESULT WINAPI notify_default( IMMNotificationClient *iface, EDataFlow flow, ERole role, const WCHAR *id ) { return S_OK; }
static HRESULT WINAPI notify_property( IMMNotificationClient *iface, const WCHAR *id, const PROPERTYKEY key ) { return S_OK; }
static IMMNotificationClientVtbl notify_vtbl =
{
    notify_query, notify_addref, notify_release, notify_state, notify_added, notify_removed, notify_default, notify_property
};

static void op_notify( void )
{
    IMMDeviceEnumerator *devices = get_devices();
    struct notify clients[4];

    if (!devices) return;
    for (int i = 0; i < 4; i++)
    {
        clients[i].iface.lpVtbl = &notify_vtbl;
        clients[i].ref = 1;
        CHECK( IMMDeviceEnumerator_RegisterEndpointNotificationCallback( devices, &clients[i].iface ) == S_OK, i, 0 );
    }
    if (rnd( 2 )) Sleep( rnd( 20 ));
    for (int i = 0; i < 4; i++) CHECK( IMMDeviceEnumerator_UnregisterEndpointNotificationCallback( devices, &clients[i].iface ) == S_OK, i, 0 );
    IMMDeviceEnumerator_Release( devices );
}

/* the volume of this program's own session, and the list of sessions */
static void op_session( void )
{
    IAudioSessionManager2 *sessions = activate( &IID_IAudioSessionManager2 );
    GUID id = { 0x53500000 + GetCurrentThreadId(), 1, 2, { rnd( 4 ) } };
    IAudioSessionEnumerator *list = NULL;
    ISimpleAudioVolume *volume = NULL;
    float level = -1, want = rnd( 100 ) / 100.0f;
    BOOL mute = -1;
    int count = 0;
    HRESULT hr;

    if (!sessions) return;
    CHECK( (hr = IAudioSessionManager2_GetSimpleAudioVolume( sessions, &id, 0, &volume )) == S_OK, hr, 0 );
    if (volume)
    {
        CHECK( ISimpleAudioVolume_SetMasterVolume( volume, want, NULL ) == S_OK, 0, 0 );
        CHECK( ISimpleAudioVolume_GetMasterVolume( volume, &level ) == S_OK && level > want - 0.01f && level < want + 0.01f, level * 100, want * 100 );
        CHECK( ISimpleAudioVolume_SetMute( volume, FALSE, NULL ) == S_OK && ISimpleAudioVolume_GetMute( volume, &mute ) == S_OK && !mute, mute, 0 );
        ISimpleAudioVolume_Release( volume );
    }
    CHECK( (hr = IAudioSessionManager2_GetSessionEnumerator( sessions, &list )) == S_OK, hr, 0 );
    if (list)
    {
        CHECK( IAudioSessionEnumerator_GetCount( list, &count ) == S_OK && count >= 1, count, 0 );
        for (int i = 0; i < count; i++)
        {
            IAudioSessionControl *control = NULL;
            AudioSessionState state;

            if (IAudioSessionEnumerator_GetSession( list, i, &control ) != S_OK) continue;
            CHECK( IAudioSessionControl_GetState( control, &state ) == S_OK && state <= AudioSessionStateExpired, state, i );
            IAudioSessionControl_Release( control );
        }
        IAudioSessionEnumerator_Release( list );
    }
    IAudioSessionManager2_Release( sessions );
}

struct voice { IXAudio2VoiceCallback iface; LONG ended; HANDLE event; };
static void WINAPI voice_start( IXAudio2VoiceCallback *iface, UINT32 bytes ) {}
static void WINAPI voice_end( IXAudio2VoiceCallback *iface ) {}
static void WINAPI voice_stream( IXAudio2VoiceCallback *iface ) {}
static void WINAPI voice_buffer( IXAudio2VoiceCallback *iface, void *context ) {}
static void WINAPI voice_buffer_end( IXAudio2VoiceCallback *iface, void *context )
{
    InterlockedIncrement( &((struct voice *)iface)->ended );
    SetEvent( ((struct voice *)iface)->event );
}
static void WINAPI voice_error( IXAudio2VoiceCallback *iface, void *context, HRESULT error ) {}
static IXAudio2VoiceCallbackVtbl voice_vtbl = { voice_start, voice_end, voice_stream, voice_buffer, voice_buffer_end, voice_buffer, voice_error };

static HRESULT (WINAPI *create_xaudio)( IXAudio2 **, UINT32, XAUDIO2_PROCESSOR );

static void op_xaudio( void )
{
    static const short silence[4800 * 2];
    WAVEFORMATEX format = { WAVE_FORMAT_PCM, 2, 48000, 48000 * 4, 4, 16, 0 };
    IXAudio2MasteringVoice *master = NULL;
    XAUDIO2_VOICE_STATE state;
    IXAudio2 *xaudio = NULL;
    HRESULT hr = create_xaudio( &xaudio, 0, XAUDIO2_DEFAULT_PROCESSOR );

    CHECK( hr == S_OK && xaudio, hr, 0 );
    if (!xaudio) return;
    CHECK( (hr = IXAudio2_CreateMasteringVoice( xaudio, &master, 2, 48000, 0, NULL, NULL, AudioCategory_GameEffects )) == S_OK, hr, 0 );
    if (hr == S_OK)
    {
        for (int round = 1 + rnd( 3 ); round; round--)
        {
            struct voice callback = { { &voice_vtbl }, 0, CreateEventW( NULL, FALSE, FALSE, NULL ) };
            LONG count = 1 + rnd( 4 );
            IXAudio2SourceVoice *voice = NULL;

            CHECK( (hr = IXAudio2_CreateSourceVoice( xaudio, &voice, &format, 0, 2.0f, &callback.iface, NULL, NULL )) == S_OK, hr, 0 );
            if (hr != S_OK) break;
            for (int i = 0; i < count; i++)
            {
                XAUDIO2_BUFFER buffer = { i == count - 1 ? XAUDIO2_END_OF_STREAM : 0, 480 * 4 * (1 + rnd( 10 )), (const BYTE *)silence };

                CHECK( (hr = IXAudio2SourceVoice_SubmitSourceBuffer( voice, &buffer, NULL )) == S_OK, hr, i );
            }
            CHECK( IXAudio2SourceVoice_Start( voice, 0, XAUDIO2_COMMIT_NOW ) == S_OK, 0, 0 );
            if (rnd( 3 ))
            {
                while (callback.ended < count) if (WaitForSingleObject( callback.event, 5000 )) break;
                CHECK( callback.ended == count, callback.ended, count );
                IXAudio2SourceVoice_GetState( voice, &state, 0 );
                CHECK( !state.BuffersQueued, state.BuffersQueued, count );
            }
            else if (rnd( 2 )) IXAudio2SourceVoice_Stop( voice, 0, XAUDIO2_COMMIT_NOW );
            IXAudio2SourceVoice_DestroyVoice( voice );   /* no callback after this */
            CloseHandle( callback.event );
        }
        if (rnd( 2 )) IXAudio2MasteringVoice_DestroyVoice( master );
    }
    IXAudio2_Release( xaudio );
}

static void op_dsound( void )
{
    WAVEFORMATEX format = { WAVE_FORMAT_PCM, 2, 44100, 44100 * 4, 4, 16, 0 };
    DSBUFFERDESC desc = { sizeof(desc), DSBCAPS_GETCURRENTPOSITION2 | DSBCAPS_CTRLVOLUME | DSBCAPS_GLOBALFOCUS, 44100, 0, &format };
    IDirectSoundBuffer *buffer = NULL;
    IDirectSound8 *sound = NULL;
    HRESULT hr = DirectSoundCreate8( NULL, &sound, NULL );
    DWORD play = 0, first, size, status, start;
    void *data;

    CHECK( hr == S_OK, hr, 0 );
    if (hr != S_OK) return;
    CHECK( (hr = IDirectSound8_SetCooperativeLevel( sound, GetDesktopWindow(), DSSCL_PRIORITY )) == S_OK, hr, 0 );
    CHECK( (hr = IDirectSound8_CreateSoundBuffer( sound, &desc, &buffer, NULL )) == S_OK, hr, 0 );
    if (buffer)
    {
        CHECK( (hr = IDirectSoundBuffer_Lock( buffer, 0, 0, &data, &size, NULL, NULL, DSBLOCK_ENTIREBUFFER )) == S_OK && size == 44100, hr, size );
        if (hr == S_OK) { memset( data, 0, size ); IDirectSoundBuffer_Unlock( buffer, data, size, NULL, 0 ); }
        CHECK( (hr = IDirectSoundBuffer_Play( buffer, 0, 0, DSBPLAY_LOOPING )) == S_OK, hr, 0 );
        CHECK( IDirectSoundBuffer_GetStatus( buffer, &status ) == S_OK && (status & DSBSTATUS_PLAYING), status, 0 );
        IDirectSoundBuffer_GetCurrentPosition( buffer, &first, NULL );
        for (start = GetTickCount(); GetTickCount() - start < 5000; Sleep( 5 ))
        {
            CHECK( (hr = IDirectSoundBuffer_GetCurrentPosition( buffer, &play, NULL )) == S_OK && play < 44100, hr, play );
            if (play != first) break;
        }
        CHECK( play != first, play, first );   /* it moves */
        IDirectSoundBuffer_SetVolume( buffer, -(LONG)rnd( 5000 ));
        if (rnd( 2 )) CHECK( (hr = IDirectSoundBuffer_Stop( buffer )) == S_OK, hr, 0 );
        IDirectSoundBuffer_Release( buffer );
    }
    IDirectSound8_Release( sound );
}

static void CALLBACK wave_done( HWAVEOUT wave, UINT msg, DWORD_PTR user, DWORD_PTR a, DWORD_PTR b )
{
    if (msg == WOM_DONE) ReleaseSemaphore( (HANDLE)user, 1, NULL );
}

static void op_wave( void )
{
    static short silence[441 * 2 * 4];
    WAVEFORMATEX format = { WAVE_FORMAT_PCM, 2, 44100, 44100 * 4, 4, 16, 0 };
    HANDLE done = CreateSemaphoreW( NULL, 0, 100, NULL );
    WAVEHDR headers[4] = {{0}};
    HWAVEOUT wave = NULL;
    MMRESULT res = waveOutOpen( &wave, WAVE_MAPPER, &format, (DWORD_PTR)wave_done, (DWORD_PTR)done, CALLBACK_FUNCTION );
    int count = 1 + rnd( 4 ), left = count;

    CHECK( res == MMSYSERR_NOERROR, res, 0 );
    if (!res)
    {
        for (int i = 0; i < count; i++)
        {
            headers[i].lpData = (char *)silence;
            headers[i].dwBufferLength = sizeof(silence);
            CHECK( !(res = waveOutPrepareHeader( wave, &headers[i], sizeof(headers[i]) )), res, i );
            CHECK( !(res = waveOutWrite( wave, &headers[i], sizeof(headers[i]) )), res, i );
        }
        if (rnd( 2 )) while (left && !WaitForSingleObject( done, 5000 )) left--;
        else
        {
            CHECK( !(res = waveOutReset( wave )), res, 0 );    /* gives all of them back */
            while (left && !WaitForSingleObject( done, 5000 )) left--;
        }
        CHECK( !left, left, count );
        for (int i = 0; i < count; i++) CHECK( !(res = waveOutUnprepareHeader( wave, &headers[i], sizeof(headers[i]) )), res, i );
        CHECK( !(res = waveOutClose( wave )), res, 0 );
    }
    CloseHandle( done );
}

static void op_caps( void )
{
    WAVEOUTCAPSW caps;

    CHECK( waveOutGetNumDevs(), 0, 0 );
    CHECK( !waveOutGetDevCapsW( 0, &caps, sizeof(caps) ) && caps.wChannels, caps.wChannels, 0 );
}

/* no output at all, like the moment the last headphones go away on a Mac without speakers: errors, no crash */
static void op_missing( void )
{
    WAVEFORMATEX format = { WAVE_FORMAT_PCM, 2, 48000, 48000 * 4, 4, 16, 0 };
    IXAudio2MasteringVoice *master = (void *)1;
    IMMDeviceEnumerator *devices = get_devices();
    BOOL defaults = rnd( 2 );
    IMMDevice *device = NULL;
    IXAudio2 *xaudio = NULL;
    IDirectSound8 *sound = NULL;
    HWAVEOUT wave = NULL;
    HRESULT hr;

    hr = IMMDeviceEnumerator_GetDefaultAudioEndpoint( devices, eRender, rnd( 3 ), &device );
    CHECK( hr == HRESULT_FROM_WIN32( ERROR_NOT_FOUND ) && !device, hr, 0 );
    IMMDeviceEnumerator_Release( devices );

    CHECK( (hr = create_xaudio( &xaudio, 0, XAUDIO2_DEFAULT_PROCESSOR )) == S_OK && xaudio, hr, 0 );
    if (xaudio)
    {
        hr = IXAudio2_CreateMasteringVoice( xaudio, &master, defaults ? XAUDIO2_DEFAULT_CHANNELS : 2,
                                            defaults ? XAUDIO2_DEFAULT_SAMPLERATE : 48000, 0, NULL, NULL, AudioCategory_GameEffects );
        CHECK( FAILED( hr ) && !master, hr, defaults );
        IXAudio2_Release( xaudio );
    }
    CHECK( FAILED( hr = DirectSoundCreate8( NULL, &sound, NULL )) && !sound, hr, 0 );
    CHECK( waveOutOpen( &wave, WAVE_MAPPER, &format, 0, 0, CALLBACK_NULL ) && !wave, 0, 0 );
}

static const struct storm_op missing[] = { { "missing", op_missing } };
static const struct storm_op ops[] =
{
    { "events", op_events }, { "push", op_push }, { "list", op_list }, { "notify", op_notify }, { "session", op_session },
    { "xaudio", op_xaudio }, { "dsound", op_dsound }, { "wave", op_wave }, { "caps", op_caps },
};

int main( int argc, char **argv )
{
    HMODULE module = LoadLibraryW( L"xaudio2_9.dll" );

    CoInitializeEx( NULL, COINIT_MULTITHREADED );    /* the other threads use this apartment too */
    create_xaudio = (void *)GetProcAddress( module, "XAudio2Create" );
    if (!create_xaudio) { printf( "no xaudio2_9.dll\n" ); return 3; }
    if (!waveOutGetNumDevs()) storm( argc, argv, missing, ARRAYSIZE(missing) );
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
