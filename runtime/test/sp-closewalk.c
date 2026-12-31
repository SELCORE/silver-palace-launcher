/* sp-closewalk: asks for the neighbours of a window that is not in its parent's list, because it is just being made
 * (WM_NCCREATE) or already on its way out (WM_NCDESTROY). In an unfixed Wine the wineserver walks that list for ever then
 * and every program freezes, so give this one a time limit from outside and end the server by force (wineserver -k9).
 *
 * sp-closewalk [way]: all ways or a single one (0-3). Exit code 0 = fine, 3 = wrong answers (listed), otherwise it never
 * comes back.
 * Build (i686 for the 32-bit one): x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-closewalk.exe sp-closewalk.c
 */
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <stdio.h>

static LONG (WINAPI *build_list)( HDESK, HWND, BOOL, BOOL, ULONG, ULONG, HWND *, ULONG * );
static int way, failed, asked;
static HWND parent, brothers[3];

#define CHECK( cond ) do { if (!(cond)) { failed++; printf( "way %d, %s: %s, error %lu\n", way, when, #cond, GetLastError() ); } } while (0)

static void ask( HWND hwnd, const char *when )
{
    HWND found, list[32] = {0};
    ULONG count = 0;

    asked++;
    switch (way)
    {
    case 0:  /* what Wine does itself for the children of a window: the first one, then all after it */
        if (build_list && !build_list( 0, hwnd, FALSE, TRUE, 0, ARRAYSIZE(list), list, &count ))
        {
            CHECK( count == 2 && list[0] == hwnd );
        }
        break;
    case 1:
        found = FindWindowExW( parent, hwnd, NULL, NULL );
        CHECK( !found || found == brothers[0] || found == brothers[1] || found == brothers[2] );
        break;
    case 2:
        CHECK( !GetWindow( hwnd, GW_HWNDNEXT ) && !GetWindow( hwnd, GW_HWNDPREV ) );
        break;
    case 3:  /* put another one behind it, which must not get lost with it */
        SetWindowPos( brothers[1], hwnd, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE );
        found = GetWindow( parent, GW_CHILD );
        for (int i = 0; found && found != brothers[1] && i < 10; i++) found = GetWindow( found, GW_HWNDNEXT );
        CHECK( found == brothers[1] );
        break;
    }
}

static LRESULT CALLBACK proc( HWND hwnd, UINT msg, WPARAM wp, LPARAM lp )
{
    if (msg == WM_NCCREATE) ask( hwnd, "WM_NCCREATE" );
    if (msg == WM_NCDESTROY) ask( hwnd, "WM_NCDESTROY" );
    return DefWindowProcW( hwnd, msg, wp, lp );
}

int main( int argc, char **argv )
{
    WNDCLASSW class = { 0, proc, 0, 0, GetModuleHandleW( NULL ), 0, 0, 0, 0, L"sp-closewalk" };
    int first = argc > 1 ? atoi( argv[1] ) : 0, last = argc > 1 ? first : 3;

    setvbuf( stdout, NULL, _IONBF, 0 );
    RegisterClassW( &class );
    *(void **)&build_list = (void *)GetProcAddress( LoadLibraryW( L"win32u.dll" ), "NtUserBuildHwndList" );
    for (way = first; way <= last; way++) for (int top = 0; top < 2; top++)
    {
        DWORD style = top ? WS_POPUP : WS_CHILD;

        parent = CreateWindowExW( 0, L"static", L"parent", WS_POPUP, 0, 0, 100, 100, 0, 0, 0, NULL );
        for (int i = 0; i < 3; i++)
            brothers[i] = CreateWindowExW( 0, L"static", L"brother", style, 0, 0, 10, 10, top ? 0 : parent, 0, 0, NULL );
        if (top) { DestroyWindow( parent ); parent = GetDesktopWindow(); }
        printf( "way %d, %s\n", way, top ? "top level" : "child" );
        if (!top || way != 1)   /* any window can come after a top level one */
            DestroyWindow( CreateWindowExW( 0, L"sp-closewalk", L"in the middle", style, 0, 0, 10, 10, top ? 0 : parent, 0, 0, NULL ));
        for (int i = 0; i < 3; i++) DestroyWindow( brothers[i] );
        if (!top) DestroyWindow( parent );
    }
    printf( "%d questions, %d wrong\n", asked, failed );
    return failed ? 3 : 0;
}
