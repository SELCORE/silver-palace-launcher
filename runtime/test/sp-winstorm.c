/* sp-winstorm: a few threads do random window things to each other's windows at the same time, the way
 * overlays, launchers, controller libraries and the game do inside one program. Nothing here may hang
 * or crash on Windows. Every thread notes what it is doing; when one makes no progress for 20 s the test
 * prints what each of them is stuck in and ends with 1.
 *
 * sp-winstorm [seconds [threads [seed [op,op,...]]]]: all actions or the named ones. The windows appear
 * on the screen, so on a Mac only with the null graphics driver. Exit code 0 = fine, 1 = hung, 2 = no
 * such action, anything else = crashed.
 * Build (i686 for the 32-bit one):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -o sp-winstorm.exe sp-winstorm.c -lgdi32
 */
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_THREADS 32
#define SHARED 24          /* windows that everybody uses */
#define LIMIT_MS 20000

struct state
{
    unsigned int rnd;
    int id, op;
    LONG count;
    HWND own[8];
    HHOOK hook;
    WCHAR class_name[32];
};
static struct state states[MAX_THREADS];
static HWND volatile shared[SHARED];
static volatile LONG stop;
static LONG op_count[64];
static LONG64 op_time[64], op_max[64];
static HINSTANCE instance;
static HANDLE event;

static unsigned int rnd( struct state *s, unsigned int max )
{
    s->rnd = s->rnd * 1103515245 + 12345;
    return (s->rnd >> 12) % max;
}

static HWND any( struct state *s ) { return shared[rnd( s, SHARED )]; }

static LRESULT CALLBACK proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    if (msg == WM_USER) return wp + 1;
    if (msg == WM_USER + 1) return SetWindowTextW( hwnd, L"changed" );
    return DefWindowProcW( hwnd, msg, wp, lp );
}

static LRESULT CALLBACK hook_proc( int code, WPARAM wp, LPARAM lp ) { return CallNextHookEx( 0, code, wp, lp ); }
static BOOL CALLBACK enum_proc( HWND hwnd, LPARAM lp )
{
    WCHAR name[64];
    GetClassNameW( hwnd, name, 64 );
    return --*(int *)lp > 0;
}

static void pump( struct state *s )
{
    MSG msg;
    for (int i = 0; i < 50 && PeekMessageW( &msg, 0, 0, 0, PM_REMOVE ); i++) DispatchMessageW( &msg );
}

static void op_class( struct state *s )
{
    WNDCLASSEXW wc = { sizeof(wc), 0, proc, 8, 16, instance };
    wc.lpszClassName = s->class_name;
    if (rnd( s, 2 )) wc.hIcon = LoadIconW( 0, (const WCHAR *)IDI_APPLICATION );
    RegisterClassExW( &wc );
    if (rnd( s, 2 )) DestroyWindow( CreateWindowExW( 0, s->class_name, L"", 0, 0, 0, 9, 9, HWND_MESSAGE, 0, instance, 0 ));
    UnregisterClassW( s->class_name, instance );
}
static void op_message_window( struct state *s )
{
    DestroyWindow( CreateWindowExW( 0, L"winstorm", L"m", 0, 0, 0, 9, 9, HWND_MESSAGE, 0, instance, 0 ));
}
static void op_window( struct state *s )
{
    int i = rnd( s, 8 ), j = rnd( s, SHARED );
    if (s->own[i])
    {
        for (int k = 0; k < SHARED; k++) if (shared[k] == s->own[i]) shared[k] = 0;
        DestroyWindow( s->own[i] );
    }
    s->own[i] = CreateWindowExW( rnd( s, 4 ) ? 0 : WS_EX_LAYERED, L"winstorm", L"top", rnd( s, 2 ) ? WS_POPUP : WS_OVERLAPPEDWINDOW,
                                 rnd( s, 200 ), rnd( s, 200 ), 64, 64, rnd( s, 3 ) ? 0 : any( s ), 0, instance, 0 );
    shared[j] = s->own[i];
}
static void op_child( struct state *s )
{
    HWND child = CreateWindowExW( 0, rnd( s, 2 ) ? L"Static" : L"winstorm", L"child", WS_CHILD | WS_VISIBLE, 0, 0, 20, 20, any( s ), 0, instance, 0 );
    if (rnd( s, 4 )) DestroyWindow( child );
}
static void op_post( struct state *s ) { for (int i = 0; i < 20; i++) PostMessageW( any( s ), WM_USER + rnd( s, 2 ), i, 0 ); }
static void op_send( struct state *s )
{
    DWORD_PTR res;
    SendMessageTimeoutW( any( s ), WM_USER, 1, 0, rnd( s, 2 ) ? SMTO_ABORTIFHUNG : SMTO_NORMAL, 100, &res );
    SendNotifyMessageW( any( s ), WM_USER, 1, 0 );
}
static void op_timer( struct state *s ) { SetTimer( any( s ), rnd( s, 4 ), rnd( s, 3 ), NULL ); KillTimer( any( s ), rnd( s, 4 )); }
static void op_long( struct state *s )
{
    HWND hwnd = any( s );
    SetWindowLongPtrW( hwnd, GWLP_USERDATA, rnd( s, 100 ));
    GetWindowLongPtrW( hwnd, GWLP_WNDPROC );
    SetWindowLongPtrW( hwnd, 0, 5 );
    GetClassLongPtrW( hwnd, GCLP_WNDPROC );
}
static void op_move( struct state *s )
{
    SetWindowPos( any( s ), rnd( s, 2 ) ? HWND_TOP : HWND_BOTTOM, rnd( s, 300 ), rnd( s, 300 ), 30 + rnd( s, 90 ), 30 + rnd( s, 90 ),
                  SWP_NOACTIVATE | (rnd( s, 2 ) ? SWP_ASYNCWINDOWPOS : 0) );
}
static void op_text( struct state *s )
{
    WCHAR text[64];
    GetWindowTextW( any( s ), text, 64 );
    InternalGetWindowText( any( s ), text, 64 );
    if (rnd( s, 2 )) SetWindowTextW( any( s ), L"text" );
}
static void op_dc( struct state *s )
{
    HWND hwnd = any( s );
    HDC dc = rnd( s, 2 ) ? GetDC( hwnd ) : GetWindowDC( hwnd ), mem = CreateCompatibleDC( dc );
    HBITMAP bmp = CreateCompatibleBitmap( dc, 32, 32 ), old = SelectObject( mem, bmp );
    HFONT font = CreateFontW( 8 + rnd( s, 20 ), 0, 0, 0, 400, 0, 0, 0, 0, 0, 0, 0, 0, L"Tahoma" );
    HGDIOBJ prev = SelectObject( mem, font );
    TextOutW( mem, 0, 0, L"storm", 5 );
    BitBlt( dc, 0, 0, 32, 32, mem, 0, 0, SRCCOPY );
    DeleteObject( SelectObject( mem, prev ));
    DeleteObject( SelectObject( mem, old ));
    DeleteDC( mem );
    ReleaseDC( hwnd, dc );
}
static void op_prop( struct state *s ) { SetPropW( any( s ), L"storm", instance ); GetPropW( any( s ), L"storm" ); RemovePropW( any( s ), L"storm" ); }
static void op_enum( struct state *s )
{
    int n = 20;
    EnumWindows( enum_proc, (LPARAM)&n );
    FindWindowExW( 0, 0, L"winstorm", NULL );
    GetWindowThreadProcessId( any( s ), NULL );
}
static void op_hook( struct state *s )
{
    if (s->hook) UnhookWindowsHookEx( s->hook );
    s->hook = SetWindowsHookExW( rnd( s, 2 ) ? WH_GETMESSAGE : WH_CALLWNDPROC, hook_proc, 0, GetCurrentThreadId() );
}
static void op_input( struct state *s )
{
    BYTE keys[256];
    POINT pt;
    DWORD other = GetWindowThreadProcessId( any( s ), NULL );
    if (other && other != GetCurrentThreadId() && AttachThreadInput( GetCurrentThreadId(), other, TRUE ))
    {
        SetFocus( s->own[0] );
        AttachThreadInput( GetCurrentThreadId(), other, FALSE );
    }
    GetKeyboardState( keys );
    GetAsyncKeyState( 'A' );
    GetCursorPos( &pt );
    SetCapture( s->own[1] );
    ReleaseCapture();
    GetForegroundWindow();
}
static void op_icon( struct state *s )
{
    static const BYTE bits[128];
    HICON icon = CreateIcon( instance, 32, 32, 1, 1, bits, bits ), old;
    old = SetCursor( icon );
    SendMessageTimeoutW( s->own[2], WM_SETICON, ICON_BIG, (LPARAM)icon, 0, 100, NULL );
    SendMessageTimeoutW( s->own[2], WM_SETICON, ICON_BIG, 0, 0, 100, NULL );
    SetCursor( old );
    DestroyIcon( icon );
}
static void op_raw( struct state *s )
{
    RAWINPUTDEVICE dev = { 1, 2 + 4 * rnd( s, 2 ), RIDEV_INPUTSINK, s->own[3] };
    UINT count = 0;
    if (!s->own[3]) return;
    RegisterRawInputDevices( &dev, 1, sizeof(dev) );
    GetRawInputDeviceList( NULL, &count, sizeof(RAWINPUTDEVICELIST) );
    dev.dwFlags = RIDEV_REMOVE;
    dev.hwndTarget = 0;
    RegisterRawInputDevices( &dev, 1, sizeof(dev) );
}
static void op_wait( struct state *s )
{
    if (rnd( s, 2 )) SetEvent( event );
    MsgWaitForMultipleObjectsEx( 1, &event, rnd( s, 3 ), QS_ALLINPUT, MWMO_INPUTAVAILABLE );
}
static void op_clipboard( struct state *s )
{
    if (!OpenClipboard( s->own[4] )) return;
    EmptyClipboard();
    SetClipboardData( CF_UNICODETEXT, GlobalAlloc( GMEM_MOVEABLE | GMEM_ZEROINIT, 16 ));
    GetClipboardData( CF_UNICODETEXT );
    CloseClipboard();
}
static void op_parent( struct state *s ) { SetParent( s->own[5], rnd( s, 2 ) ? any( s ) : 0 ); }
static DWORD WINAPI short_thread( void *arg )
{
    HWND hwnd = CreateWindowExW( 0, L"winstorm", L"short", WS_POPUP, 0, 0, 30, 30, (HWND)arg, 0, instance, 0 );
    MSG msg;
    SetTimer( hwnd, 1, 1, NULL );
    PostMessageW( hwnd, WM_USER, 0, 0 );
    PeekMessageW( &msg, 0, 0, 0, PM_REMOVE );
    return 0;  /* with the window and the timer still there */
}
static void op_thread( struct state *s ) { CloseHandle( CreateThread( NULL, 0, short_thread, rnd( s, 2 ) ? any( s ) : 0, 0, NULL )); }
static void op_redraw( struct state *s )
{
    RedrawWindow( any( s ), NULL, 0, RDW_INVALIDATE | RDW_ALLCHILDREN | (rnd( s, 2 ) ? RDW_UPDATENOW : 0) );
    ValidateRect( any( s ), NULL );
}
static void op_show( struct state *s ) { ShowWindowAsync( any( s ), rnd( s, 2 ) ? SW_SHOWNOACTIVATE : SW_HIDE ); }
static void op_display( struct state *s )
{
    MONITORINFO mi = { sizeof(mi) };
    DEVMODEW mode = { .dmSize = sizeof(mode) };
    GetMonitorInfoW( MonitorFromWindow( any( s ), MONITOR_DEFAULTTONEAREST ), &mi );
    EnumDisplaySettingsW( NULL, ENUM_CURRENT_SETTINGS, &mode );
    GetSystemMetrics( SM_CXSCREEN );
}

static const struct { const char *name; void (*func)( struct state * ); } ops[] =
{
    { "class", op_class }, { "message window", op_message_window }, { "window", op_window }, { "child", op_child },
    { "post", op_post }, { "send", op_send }, { "timer", op_timer }, { "long", op_long }, { "move", op_move },
    { "text", op_text }, { "dc", op_dc }, { "prop", op_prop }, { "enum", op_enum }, { "hook", op_hook },
    { "input", op_input }, { "icon", op_icon }, { "raw", op_raw }, { "wait", op_wait }, { "clipboard", op_clipboard },
    { "parent", op_parent }, { "thread", op_thread }, { "redraw", op_redraw }, { "show", op_show }, { "display", op_display },
};
static int used_ops[ARRAYSIZE(ops)], used_count;

static DWORD WINAPI worker( void *arg )
{
    struct state *s = arg;

    swprintf( s->class_name, 32, L"winstorm-%d", s->id );
    while (!stop)
    {
        LARGE_INTEGER begin, end;

        s->op = used_ops[rnd( s, used_count )];
        QueryPerformanceCounter( &begin );
        ops[s->op].func( s );
        QueryPerformanceCounter( &end );
        InterlockedIncrement( &op_count[s->op] );
        InterlockedExchangeAdd64( &op_time[s->op], end.QuadPart - begin.QuadPart );
        if (end.QuadPart - begin.QuadPart > op_max[s->op]) op_max[s->op] = end.QuadPart - begin.QuadPart;
        s->op = -1;
        pump( s );
        InterlockedIncrement( &s->count );
    }
    for (int i = 0; i < 8; i++) DestroyWindow( s->own[i] );
    s->op = -2;
    return 0;
}

int main( int argc, char **argv )
{
    int seconds = argc > 1 ? atoi( argv[1] ) : 30, threads = argc > 2 ? atoi( argv[2] ) : 8;
    unsigned int seed = argc > 3 ? atoi( argv[3] ) : GetTickCount();
    LONG last[MAX_THREADS] = {0}, total = 0;
    DWORD start = GetTickCount(), since[MAX_THREADS];
    HANDLE handles[MAX_THREADS];
    LARGE_INTEGER freq;
    WNDCLASSW wc = {0};

    setvbuf( stdout, NULL, _IONBF, 0 );
    SetErrorMode( SEM_NOGPFAULTERRORBOX | SEM_FAILCRITICALERRORS );
    for (int i = 0; i < ARRAYSIZE(ops); i++)
    {
        const char *pos = argc > 4 ? strstr( argv[4], ops[i].name ) : NULL;
        if (argc <= 4 || (pos && (pos == argv[4] || pos[-1] == ',') && strchr( ",", pos[strlen( ops[i].name )] )))
            used_ops[used_count++] = i;
    }
    if (!used_count) return 2;
    if (threads > MAX_THREADS) threads = MAX_THREADS;
    instance = GetModuleHandleW( NULL );
    event = CreateEventW( NULL, FALSE, FALSE, NULL );
    wc.lpfnWndProc = proc;
    wc.hInstance = instance;
    wc.lpszClassName = L"winstorm";
    wc.cbWndExtra = 16;
    RegisterClassW( &wc );
    for (int i = 0; i < threads; i++)
    {
        states[i].id = i;
        states[i].rnd = seed * 7919 + i * 104729;
        since[i] = GetTickCount();
        handles[i] = CreateThread( NULL, 0, worker, &states[i], 0, NULL );
    }
    for (;;)
    {
        int running = 0;

        Sleep( 200 );
        if (GetTickCount() - start > seconds * 1000) stop = 1;
        for (int i = 0; i < threads; i++)
        {
            if (!WaitForSingleObject( handles[i], 0 )) continue;
            running++;
            if (states[i].count != last[i])
            {
                last[i] = states[i].count;
                since[i] = GetTickCount();
            }
            else if (GetTickCount() - since[i] > LIMIT_MS)
            {
                printf( "HUNG after %lu ms, seed %u:\n", GetTickCount() - start, seed );
                for (int j = 0; j < threads; j++)
                    printf( "  thread %d: %s, %lu ms\n", j, states[j].op >= 0 ? ops[states[j].op].name : states[j].op == -1 ? "pump" : "done",
                            GetTickCount() - since[j] );
                TerminateProcess( GetCurrentProcess(), 1 );
            }
        }
        if (!running) break;
    }
    for (int i = 0; i < ARRAYSIZE(ops); i++) total += op_count[i];
    printf( "ok, %ld calls, seed %u; count, average us, longest ms:\n", total, seed );
    QueryPerformanceFrequency( &freq );
    for (int i = 0; i < ARRAYSIZE(ops); i++)
        if (op_count[i]) printf( "  %-14s %6ld %8.0f %8.1f\n", ops[i].name, op_count[i], op_time[i] * 1e6 / freq.QuadPart / op_count[i],
                                 op_max[i] * 1e3 / freq.QuadPart );
    return 0;
}
