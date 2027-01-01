/* How late is the sound when all cores are busy?
 * usage: sp-audiolate.exe [seconds [busy threads for each core]]
 * Plays silence with XAudio2 and notes when its mixing thread comes, which should be every 10 ms. Then a thread that
 * asks avrt for "Pro Audio" wakes up every 3 ms. Both first alone, then next to threads that only calculate. Prints
 * the longest gap and how many were too long. Also checks what avrt answers. Exit code 3: a wrong answer.
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-audiolate.exe sp-audiolate.c -lavrt -lole32
 */
#define COBJMACROS
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <initguid.h>
#include <xaudio2.h>
#include <avrt.h>

static LARGE_INTEGER freq;
static volatile LONG stop, bad;
static double last, longest, limit = 30;
static int passes, late, prio;
static double now( void ) { LARGE_INTEGER t; QueryPerformanceCounter( &t ); return t.QuadPart * 1000.0 / freq.QuadPart; }
#define CHECK( x ) do { if (!(x)) { bad = 1; printf( "WRONG: %s, error %lu\n", #x, GetLastError() ); } } while (0)

static void came( void )
{
    double t = now();
    if (last && t - last > longest) longest = t - last;
    if (last && t - last > limit) late++;
    last = t;
    passes++;
}
static void WINAPI pass_start( IXAudio2EngineCallback *iface ) { came(); if (passes == 5) prio = GetThreadPriority( GetCurrentThread() ); }
static void WINAPI pass_end( IXAudio2EngineCallback *iface ) { }
static void WINAPI engine_error( IXAudio2EngineCallback *iface, HRESULT hr ) { }
static IXAudio2EngineCallbackVtbl vtbl = { pass_start, pass_end, engine_error };
static IXAudio2EngineCallback callback = { &vtbl };

static DWORD WINAPI busy( void *arg )
{
    volatile double x = 1;
    while (!stop) for (int i = 0; i < 100000; i++) x = x * 1.0000001 + 0.1;
    return 0;
}

static void test( const char *name, int seconds, int count )
{
    HANDLE threads[256];

    if (count > 256) count = 256;
    stop = 0;
    for (int i = 0; i < count; i++) threads[i] = CreateThread( NULL, 0, busy, NULL, 0, NULL );
    Sleep( 300 );
    last = longest = passes = late = 0;
    if (limit > 20) Sleep( seconds * 1000 );
    else for (double end = now() + seconds * 1000; now() < end; came()) Sleep( 3 );
    printf( "%-10s %3d busy threads: %5d times, longest gap %7.2f ms, %4d above %.0f ms, priority %d\n", name, count, passes,
            longest, late, limit, limit > 20 ? prio : GetThreadPriority( GetCurrentThread() ));
    fflush( stdout );
    stop = 1;
    WaitForMultipleObjects( count > 64 ? 64 : count, threads, TRUE, 5000 );
    for (int i = 0; i < count; i++) CloseHandle( threads[i] );
}

static DWORD WINAPI other_thread( void *task ) { CHECK( !AvRevertMmThreadCharacteristics( task ) ); return 0; }

int main( int argc, char **argv )
{
    int seconds = argc > 1 ? atoi( argv[1] ) : 4, each = argc > 2 ? atoi( argv[2] ) : 4;
    HRESULT (WINAPI *create)( IXAudio2 **, UINT32, XAUDIO2_PROCESSOR );
    IXAudio2MasteringVoice *master = NULL;
    IXAudio2 *xa = NULL;
    SYSTEM_INFO info;
    DWORD index = 0, index2 = 0;
    HANDLE task, task2, thread;

    QueryPerformanceFrequency( &freq );
    GetSystemInfo( &info );
    CoInitializeEx( NULL, COINIT_MULTITHREADED );
    create = (void *)GetProcAddress( LoadLibraryA( "xaudio2_9.dll" ), "XAudio2Create" );
    if (!create || create( &xa, 0, XAUDIO2_DEFAULT_PROCESSOR ) ||
        IXAudio2_CreateMasteringVoice( xa, &master, 2, 48000, 0, NULL, NULL, AudioCategory_GameEffects )) printf( "no sound device\n" );
    else
    {
        IXAudio2_RegisterForCallbacks( xa, &callback );
        test( "xaudio2", seconds, 0 );
        test( "xaudio2", seconds, each * info.dwNumberOfProcessors );
        IXAudio2_UnregisterForCallbacks( xa, &callback );
        IXAudio2MasteringVoice_DestroyVoice( master );
        IXAudio2_Release( xa );
    }
    limit = 10;
    test( "plain", seconds, each * info.dwNumberOfProcessors );
    SetThreadPriority( GetCurrentThread(), THREAD_PRIORITY_ABOVE_NORMAL );
    task = AvSetMmThreadCharacteristicsA( "Pro Audio", &index );
    CHECK( task && index );
    test( "pro audio", seconds, each * info.dwNumberOfProcessors );
    thread = CreateThread( NULL, 0, other_thread, task, 0, NULL );
    WaitForSingleObject( thread, INFINITE );
    task2 = AvSetMmThreadCharacteristicsW( L"Games", &index2 );
    CHECK( task2 && index2 && index2 != index && task2 != task );
    CHECK( AvRevertMmThreadCharacteristics( task2 ) );
    CHECK( AvRevertMmThreadCharacteristics( task ) );
    CHECK( GetThreadPriority( GetCurrentThread() ) == THREAD_PRIORITY_ABOVE_NORMAL );
    CHECK( !AvRevertMmThreadCharacteristics( task ) && GetLastError() == ERROR_INVALID_HANDLE );
    CHECK( !AvRevertMmThreadCharacteristics( (HANDLE)0x12345678 ) );
    CHECK( !AvSetMmThreadCharacteristicsW( NULL, &index ) && GetLastError() == ERROR_INVALID_TASK_NAME );
    return bad ? 3 : 0;
}
