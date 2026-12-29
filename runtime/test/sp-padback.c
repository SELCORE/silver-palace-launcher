/* Silver Wine test: a controller goes away and comes back, as programs with DirectInput and the old joyGetPosEx see it. It has to be
 * the same controller afterwards: DirectInput has the same guidInstance (games store their button settings under it), and joyGetPosEx
 * finds it at its old number and at no second one. Made for silver_joystick_id and patch 1115.
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-padback.exe sp-padback.c -ldinput8 -ldxguid -lwinmm
 *   wine sp-padback.exe <file of $SP_FAKEPAD as a windows path, Z:\...> [pads, default 1]
 * Needs sp-fakepad.c, this program itself writes the number of pads. Takes about half a minute.
 * Exit code: 0 = fine, 1 = something was wrong, 3 = no pad at all (nothing was tested). */
#define DIRECTINPUT_VERSION 0x0800
#include <windows.h>
#include <dinput.h>
#include <mmsystem.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct list { int count; GUID ids[16]; };

static IDirectInput8W *dinput;
static int wrong;

static void check( BOOL ok, const char *what )
{
    printf( "%s %s\n", ok ? "ok   " : "WRONG", what );
    wrong += !ok;
}

static BOOL CALLBACK add( const DIDEVICEINSTANCEW *instance, void *context )
{
    struct list *list = context;

    if (list->count < 16) list->ids[list->count++] = instance->guidInstance;
    return DIENUM_CONTINUE;
}

static struct list find( void )
{
    struct list list = { 0 };

    IDirectInput8_EnumDevices( dinput, DI8DEVCLASS_GAMECTRL, add, &list, DIEDFL_ATTACHEDONLY );
    return list;
}

static BOOL has( const struct list *list, const GUID *id )
{
    for (int i = 0; i < list->count; i++) if (IsEqualGUID( &list->ids[i], id )) return TRUE;
    return FALSE;
}

/* the file for sp-fakepad.c */
static void plug( const char *file, int pads )
{
    FILE *f = fopen( file, "w" );

    if (!f) { printf( "can't write %s\n", file ); exit( 2 ); }
    fprintf( f, "%d\n", pads );
    fclose( f );
}

/* what joyGetPosEx says about the first <count> numbers after asking for a while: wine looks again every two seconds */
static int there( int count, int seconds )
{
    JOYINFOEX info = { .dwSize = sizeof(info), .dwFlags = JOY_RETURNALL };
    DWORD start = GetTickCount();
    int mask;

    do
    {
        mask = 0;
        for (int i = 0; i < count; i++) if (!joyGetPosEx( i, &info )) mask |= 1 << i;
        Sleep( 20 );
    }
    while (GetTickCount() - start < seconds * 1000);
    return mask;
}

int main( int argc, char **argv )
{
    int pads = argc > 2 ? atoi( argv[2] ) : 1, all = (1 << pads) - 1;
    struct list before, after;
    BOOL same = TRUE;

    setvbuf( stdout, NULL, _IONBF, 0 );
    if (argc < 2 || DirectInput8Create( GetModuleHandleW( NULL ), DIRECTINPUT_VERSION, &IID_IDirectInput8W, (void **)&dinput, NULL )) return 2;

    plug( argv[1], pads );
    for (int i = 0; i < 100 && find().count != pads; i++) Sleep( 100 );
    before = find();
    if (before.count != pads) { printf( "%d pads, not %d, nothing tested\n", before.count, pads ); return 3; }
    check( there( pads, 3 ) == all, "joyGetPosEx finds every pad" );

    plug( argv[1], 0 );
    Sleep( 1000 );
    check( !find().count, "DirectInput: all gone" );
    check( !there( pads, 5 ), "joyGetPosEx: all gone" );

    plug( argv[1], pads );
    Sleep( 1000 );
    after = find();
    for (int i = 0; i < before.count; i++) same &= has( &after, &before.ids[i] );
    check( after.count == pads && same, "DirectInput: the same pads again" );
    /* a program that knows how many there are asks for no others */
    check( there( pads, 5 ) == all, "joyGetPosEx: back at the old numbers" );
    check( there( 16, 5 ) == all, "joyGetPosEx: and nowhere else" );
    return wrong ? 1 : 0;
}
