/* ci-imecomp.c: does a program see a letter while the Mac's input method still puts it together (korean, japanese, chinese)?
 * It types into a window of its own with SendInput, so the keys go through winemac and the real input method, and says after
 * every key what a text box would show. It decides the way Unreal Engine games do: text services are asked for the active
 * keyboard (GetActiveProfile), and only a plain keyboard layout makes the game draw the letters in the making from IMM's
 * messages. Any other answer leaves them to the system, and nobody draws them.
 *   ci-imecomp.exe <keys> <text at the end, as hex> [ms between keys]
 * _ is space, < backspace, ! return (000a in the text when the program gets it), ~ closes the chat and drops what is being put
 * together, = closes it and keeps that; both open the chat again. ( closes it without a word, ) opens it.
 * * waits for ci-imecomp.sh to press real keys, which also go through the driver's own keyboard code. With a time between keys only the text at the end counts.
 * Exit code 0 = every key showed up at once and the text is right, 1 = not, 2 = the test itself didn't work.
 * x86_64-w64-mingw32-gcc -O1 -Wall -o ci-imecomp.exe ci-imecomp.c -limm32 -lole32 -luuid */
#define COBJMACROS
#include <initguid.h>
#include <windows.h>
#include <imm.h>
#include <msctf.h>
#include <stdio.h>
#include <stdlib.h>

DEFINE_GUID(TIP_KEYBOARD, 0x34745c63, 0xb2f0, 0x4784, 0x8b, 0x67, 0x5e, 0x12, 0xc8, 0x70, 0x1a, 0x31);

static WCHAR text[256], making[64]; /* what is in the box, what is still being put together */
static BOOL draws;                  /* the program draws the letters in the making itself */
static int starts, ends, updates;

static const char *hex( const WCHAR *s )
{
    static char buf[4][1024];
    static int n;
    char *out = buf[n++ & 3], *p = out;
    for (*p = 0; *s; s++) p += sprintf( p, "%04x", *s );
    return *out ? out : "-";
}

static void add( const WCHAR *s ) { if (wcslen( text ) + wcslen( s ) < ARRAYSIZE(text)) wcscat( text, s ); }

static void composition( HWND hwnd, DWORD what, WCHAR *s, int count )
{
    HIMC imc = ImmGetContext( hwnd );
    LONG size = ImmGetCompositionStringW( imc, what, s, (count - 1) * sizeof(WCHAR) );
    s[size > 0 ? size / sizeof(WCHAR) : 0] = 0;
    ImmReleaseContext( hwnd, imc );
}

static LRESULT CALLBACK proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    WCHAR s[64] = {0};
    switch (msg)
    {
    case WM_KEYDOWN:
        if (wp == VK_RETURN) add( L"\n" );
        break;
    case WM_CHAR:
        if (wp >= ' ') { s[0] = wp; add( s ); }
        return 0;
    case WM_IME_SETCONTEXT:
        if (draws) lp &= ~ISC_SHOWUICOMPOSITIONWINDOW;
        break;
    case WM_IME_STARTCOMPOSITION:
        starts++;
        if (draws) return 0;
        break;
    case WM_IME_COMPOSITION:
        updates++;
        if (!draws) break;
        if (lp & GCS_RESULTSTR) { composition( hwnd, GCS_RESULTSTR, s, ARRAYSIZE(s) ); add( s ); making[0] = 0; }
        if (lp & GCS_COMPSTR) composition( hwnd, GCS_COMPSTR, making, ARRAYSIZE(making) );
        return 0;
    case WM_IME_ENDCOMPOSITION:
        ends++;
        if (!draws) break;
        making[0] = 0;
        return 0;
    }
    return DefWindowProcW( hwnd, msg, wp, lp );
}

static void pump( DWORD ms )
{
    DWORD end = GetTickCount() + ms, left;
    MSG msg;
    while ((int)(left = end - GetTickCount()) > 0)
    {
        MsgWaitForMultipleObjects( 0, NULL, FALSE, left, QS_ALLINPUT );
        while (PeekMessageW( &msg, NULL, 0, 0, PM_REMOVE )) { TranslateMessage( &msg ); DispatchMessageW( &msg ); }
    }
}

static BOOL ask_text_services(void)
{
    ITfInputProcessorProfiles *profiles;
    ITfInputProcessorProfileMgr *mgr;
    TF_INPUTPROCESSORPROFILE p;
    HRESULT hr;
    memset( &p, 0xcc, sizeof(p) );
    if (FAILED(hr = CoCreateInstance( &CLSID_TF_InputProcessorProfiles, NULL, CLSCTX_INPROC_SERVER, &IID_ITfInputProcessorProfiles, (void **)&profiles )) ||
        FAILED(hr = ITfInputProcessorProfiles_QueryInterface( profiles, &IID_ITfInputProcessorProfileMgr, (void **)&mgr )))
    { printf( "no text services: %08lx\n", hr ); exit( 2 ); }
    hr = ITfInputProcessorProfileMgr_GetActiveProfile( mgr, &TIP_KEYBOARD, &p );
    printf( "GetActiveProfile: %08lx", hr );
    if (hr == S_OK) printf( ", type %lu, language %04x, layout %p (GetKeyboardLayout %p), flags %lx", p.dwProfileType, p.langid, p.hkl, GetKeyboardLayout( 0 ), p.dwFlags );
    printf( "\n" );
    ITfInputProcessorProfileMgr_Release( mgr ); ITfInputProcessorProfiles_Release( profiles );
    return hr == S_OK && p.dwProfileType == TF_PROFILETYPE_KEYBOARDLAYOUT && p.hkl;
}

int main( int argc, char **argv )
{
    WNDCLASSW wc = { .lpfnWndProc = proc, .lpszClassName = L"imecomp", .hbrBackground = (HBRUSH)(COLOR_WINDOW + 1) };
    const char *k;
    int late = 0, wait = argc > 3 ? atoi( argv[3] ) : 0;
    HIMC chat;
    BOOL walking = FALSE;
    HWND hwnd;

    if (argc < 3) return 2;
    setvbuf( stdout, NULL, _IONBF, 0 );
    CoInitialize( NULL );
    RegisterClassW( &wc );
    hwnd = CreateWindowW( L"imecomp", L"imecomp", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 100, 100, 500, 300, 0, 0, 0, 0 );
    SetForegroundWindow( hwnd );
    SetFocus( hwnd );
    pump( 7000 ); /* ci-imecomp.sh brings it to the front */
    printf( "focus %d, foreground %d\n", GetFocus() == hwnd, GetForegroundWindow() == hwnd );
    draws = ask_text_services();
    printf( "the program %s\n", draws ? "draws the letters in the making" : "leaves the letters in the making to the system" );
    ImmAssociateContext( hwnd, chat = ImmCreateContext() );  /* the chat opens */
    pump( 300 );

    for (k = argv[1]; *k; k++)
    {
        WCHAR before[320];
        INPUT in[2] = {{0}};
        if (*k == '~' || *k == '=')
        {
            ImmNotifyIME( chat, NI_COMPOSITIONSTR, *k == '~' ? CPS_CANCEL : CPS_COMPLETE, 0 );
            pump( 200 );
            ImmAssociateContext( hwnd, NULL ); pump( 200 );
            ImmAssociateContext( hwnd, chat ); pump( 200 );
            printf( "  %c  text %s making %s\n", *k, hex( text ), hex( making ) );
            continue;
        }
        if (*k == '*')
        {
            printf( "outside\n" ); pump( 4000 );
            printf( "  %c  text %s making %s\n", *k, hex( text ), hex( making ) );
            continue;
        }
        if (*k == '(' || *k == ')')
        {
            ImmAssociateContext( hwnd, *k == '(' ? NULL : chat ); pump( 200 );
            printf( "  %c  text %s making %s\n", *k, hex( text ), hex( making ) );
            walking = *k == '(';
            continue;
        }
        wcscpy( before, text ); wcscat( before, making );
        in[0].type = in[1].type = INPUT_KEYBOARD;
        in[0].ki.wVk = in[1].ki.wVk = *k == '_' ? VK_SPACE : *k == '<' ? VK_BACK : *k == '!' ? VK_RETURN : *k;
        in[0].ki.wScan = in[1].ki.wScan = MapVirtualKeyW( in[0].ki.wVk, MAPVK_VK_TO_VSC );
        in[1].ki.dwFlags = KEYEVENTF_KEYUP;
        SendInput( 1, in, sizeof(*in) ); pump( wait ? wait : 60 );
        SendInput( 1, in + 1, sizeof(*in) ); pump( wait ? wait : 400 );
        if (wait) continue;
        printf( "  %c  text %s making %s\n", *k, hex( text ), hex( making ) );
        if (*k != '!' && !walking && !wcsncmp( before, text, wcslen( before ) + 1 ) && !making[0]) late++;
    }
    pump( 500 );
    printf( "%d started, %d ended, %d updates. %d keys showed nothing. text %s, should be %s\n", starts, ends, updates, late, hex( text ), argv[2] );
    if (!updates) { printf( "the input method never said anything, is it on?\n" ); return 2; }
    return late || strcmp( hex( text ), argv[2] );
}
