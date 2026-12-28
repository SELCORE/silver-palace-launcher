/* The first sound call of a program, from eight threads at almost the same moment: each has to get the whole list of devices, with
 * names, and open the first one. And a program that let go of winmm has to live on when the output device changes later.
 * One start is one chance, so it starts itself again and again. Nothing is played. Only for throwaway prefixes, it changes
 * wine's default output device for a moment.
 *
 * sp-soundfirst [starts]: exit code 0, or 1 if a start crashed, hung or got half a list.
 * Build: x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-soundfirst.exe sp-soundfirst.c
 */
#include <windows.h>
#include <mmsystem.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define THREADS 8
enum { FINE, WRONG, CRASHED, NO_DEVICE, STAYS, HUNG };

/* not imported: winmm has to go away in between */
static UINT (WINAPI *get_count)( void );
static UINT (WINAPI *get_mixer_count)( void );
static MMRESULT (WINAPI *get_caps)( UINT_PTR, WAVEOUTCAPSW *, UINT );
static MMRESULT (WINAPI *open_wave)( HWAVEOUT *, UINT, const WAVEFORMATEX *, DWORD_PTR, DWORD_PTR, DWORD );
static MMRESULT (WINAPI *close_wave)( HWAVEOUT );
static HANDLE go;
static LONG wrong;

static LONG WINAPI on_crash( EXCEPTION_POINTERS *info )
{
    printf( "crash %lx at %p\n", info->ExceptionRecord->ExceptionCode, info->ExceptionRecord->ExceptionAddress );
    fflush( stdout );
    TerminateProcess( GetCurrentProcess(), CRASHED );
    return 0;
}

static HMODULE load( void )
{
    HMODULE winmm = LoadLibraryW( L"winmm.dll" );

    get_count = (void *)GetProcAddress( winmm, "waveOutGetNumDevs" );
    get_mixer_count = (void *)GetProcAddress( winmm, "mixerGetNumDevs" );
    get_caps = (void *)GetProcAddress( winmm, "waveOutGetDevCapsW" );
    open_wave = (void *)GetProcAddress( winmm, "waveOutOpen" );
    close_wave = (void *)GetProcAddress( winmm, "waveOutClose" );
    return winmm;
}

static DWORD WINAPI first_call( void *arg )
{
    WAVEFORMATEX format = { WAVE_FORMAT_PCM, 2, 48000, 192000, 4, 16 };
    int me = (int)(INT_PTR)arg, step = GetCurrentProcessId() / 4 % 12;  /* quarter milliseconds from thread to thread */
    LARGE_INTEGER freq, start, now;
    WAVEOUTCAPSW caps = { 0 };
    HWAVEOUT wave;
    UINT count, caps_error, open_error;

    QueryPerformanceFrequency( &freq );
    WaitForSingleObject( go, INFINITE );
    QueryPerformanceCounter( &start );
    do { Sleep( 0 ); QueryPerformanceCounter( &now ); } while ((now.QuadPart - start.QuadPart) * 4000 < me * step * freq.QuadPart);

    count = me % 2 ? get_mixer_count() : get_count();
    caps_error = get_caps( 0, &caps, sizeof(caps) );
    if (!(open_error = open_wave( &wave, 0, &format, 0, 0, CALLBACK_NULL ))) close_wave( wave );
    if (!count || caps_error || !caps.szPname[0] || open_error)
    {
        InterlockedIncrement( &wrong );
        printf( "thread %d: %u devices, error %u, %s, open error %u\n", me, count, caps_error, caps.szPname[0] ? "named" : "no name", open_error );
    }
    return 0;
}

static int first( void )
{
    HANDLE threads[THREADS];

    load();
    go = CreateEventW( NULL, TRUE, FALSE, NULL );
    for (int i = 0; i < THREADS; i++) threads[i] = CreateThread( NULL, 0, first_call, (void *)(INT_PTR)i, 0, NULL );
    Sleep( 20 );
    SetEvent( go );
    WaitForMultipleObjects( THREADS, threads, TRUE, INFINITE );
    return wrong ? WRONG : FINE;
}

/* a new default output device, for every sound driver that was used */
static void change_output( void )
{
    static const char drivers[] = "Software\\Wine\\Drivers";
    char name[64], path[128], old[256];
    HKEY key;

    for (DWORD i = 0; ; i++)
    {
        DWORD size = sizeof(old), error, type;

        if (RegOpenKeyA( HKEY_CURRENT_USER, drivers, &key )) return;
        error = RegEnumKeyA( key, i, name, sizeof(name) );
        RegCloseKey( key );
        if (error) return;
        snprintf( path, sizeof(path), "%s\\%s", drivers, name );
        if (RegOpenKeyA( HKEY_CURRENT_USER, path, &key )) continue;
        error = RegQueryValueExA( key, "DefaultOutput", NULL, &type, (BYTE *)old, &size );
        RegSetValueExA( key, "DefaultOutput", 0, REG_SZ, (const BYTE *)"other headphones", 17 );
        Sleep( 300 );
        if (error) RegDeleteValueA( key, "DefaultOutput" );
        else RegSetValueExA( key, "DefaultOutput", 0, type, (BYTE *)old, size );
        RegCloseKey( key );
        Sleep( 300 );
    }
}

static int gone( void )
{
    UINT count = 0;

    for (int i = 0; i < 3; i++)
    {
        HMODULE winmm = load();
        count = get_count();
        FreeLibrary( winmm );
    }
    if (GetModuleHandleW( L"winmm.dll" )) return STAYS;
    change_output();
    return count ? FINE : NO_DEVICE;
}

static int start( const char *self, const char *what )
{
    STARTUPINFOA info = { sizeof(info) };
    PROCESS_INFORMATION process;
    char command[MAX_PATH + 16];
    DWORD code = WRONG;

    snprintf( command, sizeof(command), "\"%s\" %s", self, what );
    if (!CreateProcessA( NULL, command, NULL, NULL, TRUE, 0, NULL, NULL, &info, &process )) return WRONG;
    if (!WaitForSingleObject( process.hProcess, 20000 )) GetExitCodeProcess( process.hProcess, &code );
    else
    {
        code = HUNG;
        TerminateProcess( process.hProcess, 1 );
    }
    CloseHandle( process.hThread );
    CloseHandle( process.hProcess );
    return code;
}

int main( int argc, char **argv )
{
    int starts = argc > 1 ? atoi( argv[1] ) : 60, count[HUNG + 1] = { 0 }, code;
    char self[MAX_PATH];
    HMODULE winmm;

    if (argc > 1 && !starts)
    {
        SetUnhandledExceptionFilter( on_crash );
        code = strcmp( argv[1], "gone" ) ? first() : gone();
        fflush( stdout );
        return code;
    }

    winmm = load();
    if (!get_count())
    {
        printf( "no sound here, nothing to test\n" );
        return 0;
    }
    FreeLibrary( winmm );

    GetModuleFileNameA( NULL, self, sizeof(self) );
    for (int i = 0; i < starts; i++) count[start( self, "first" )]++;
    printf( "%d starts: %d got half a list, %d crashed, %d hung\n", starts, count[WRONG], count[CRASHED], count[HUNG] );
    code = start( self, "gone" );
    printf( "winmm gone, then another output: %s\n", code == FINE ? "fine" : code == STAYS ? "winmm stays, not tested" :
            code == CRASHED ? "crashed" : code == HUNG ? "hung" : "failed" );
    return count[FINE] != starts || (code != FINE && code != STAYS);
}
