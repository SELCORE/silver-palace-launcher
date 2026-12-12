/* Silver Wine test: behaves like a game that locks the mouse to its full-screen window. Made for the
 * Retina and refresh rate fix (silver_retina_refresh in runtime/build-wine.sh): run it in a prefix with
 * RetinaMode=y and change the display's refresh rate meanwhile (sp-display toggle). Before the fix the
 * screen size halves and the clip rectangle with it; after it nothing but the rate changes.
 *   x86_64-w64-mingw32-gcc -O1 -o sp-cliptest.exe sp-cliptest.c -lgdi32
 * Usage: wine sp-cliptest.exe [seconds] [follow] [always]
 *   Makes a borderless window over the primary monitor. While it is the foreground window it calls
 *   ClipCursor(window) five times a second and once a second tries to put the cursor near the window's
 *   bottom right corner. It prints a line whenever what Windows reports changes: screen size, display
 *   mode, window, clip rectangle, where the cursor ended up. It ends after [seconds] (default 40) or
 *   when the window is closed.
 *   follow: resize the window to the primary monitor when that changes.
 *   always: clip and move the cursor also while another window is in front (for a run started from a
 *           script, where macOS may not bring the window to the front). */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static DWORD start;
static void say(const char *fmt, ...)
{
    va_list ap;
    printf("%6lu ms  ", GetTickCount() - start);
    va_start(ap, fmt); vprintf(fmt, ap); va_end(ap);
    printf("\n"); fflush(stdout);
}

static LRESULT CALLBACK wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    if (msg == WM_DISPLAYCHANGE) say("WM_DISPLAYCHANGE %d x %d, %d bpp", LOWORD(lp), HIWORD(lp), (int)wp);
    if (msg == WM_DESTROY) PostQuitMessage(0);
    if (msg == WM_ERASEBKGND)
    {
        RECT r; GetClientRect(hwnd, &r);
        FillRect((HDC)wp, &r, (HBRUSH)GetStockObject(DKGRAY_BRUSH));
        return 1;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

static RECT primary_rect(void)
{
    MONITORINFO mi; POINT zero = {0, 0};
    mi.cbSize = sizeof(mi);
    GetMonitorInfoW(MonitorFromPoint(zero, MONITOR_DEFAULTTOPRIMARY), &mi);
    return mi.rcMonitor;
}

struct state { int sw, sh; DWORD mw, mh, hz; RECT mon, win, clip; POINT cur; int fg; };

int main(int argc, char **argv)
{
    int secs = argc > 1 ? atoi(argv[1]) : 40, follow = 0, always = 0, quit = 0, clipping = 0, i;
    HMODULE user = GetModuleHandleA("user32.dll");
    BOOL (WINAPI *set_ctx)(HANDLE) = (void *)GetProcAddress(user, "SetProcessDpiAwarenessContext");
    WNDCLASSW wc; HWND hwnd; MSG msg; RECT r; DEVMODEW dm;
    struct state old, now; DWORD tick = 0, last_warp = 0;

    start = GetTickCount();
    for (i = 2; i < argc; i++)
    {
        if (!strcmp(argv[i], "follow")) follow = 1;
        if (!strcmp(argv[i], "always")) always = 1;
    }
    if (secs <= 0) secs = 40;
    if (set_ctx) set_ctx((HANDLE)-4);   /* per-monitor aware v2, as the game is */
    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = wndproc; wc.hInstance = GetModuleHandleW(NULL); wc.lpszClassName = L"SilverClipTest";
    wc.hCursor = LoadCursorW(NULL, (LPCWSTR)IDC_ARROW);
    RegisterClassW(&wc);
    r = primary_rect();
    hwnd = CreateWindowExW(0, wc.lpszClassName, L"Silver Wine clip test", WS_POPUP | WS_VISIBLE,
                           r.left, r.top, r.right - r.left, r.bottom - r.top, NULL, NULL, wc.hInstance, NULL);
    if (!hwnd) { say("CreateWindow failed %lu", GetLastError()); return 1; }
    SetForegroundWindow(hwnd);
    memset(&old, 0xff, sizeof(old));
    while (!quit && GetTickCount() - start < (DWORD)secs * 1000)
    {
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE))
        {
            if (msg.message == WM_QUIT) quit = 1;
            TranslateMessage(&msg); DispatchMessageW(&msg);
        }
        if (quit || !IsWindow(hwnd)) break;
        if (GetTickCount() - tick >= 200)
        {
            tick = GetTickCount();
            memset(&now, 0, sizeof(now));
            now.sw = GetSystemMetrics(SM_CXSCREEN); now.sh = GetSystemMetrics(SM_CYSCREEN);
            memset(&dm, 0, sizeof(dm)); dm.dmSize = sizeof(dm);
            if (EnumDisplaySettingsW(NULL, ENUM_CURRENT_SETTINGS, &dm)) { now.mw = dm.dmPelsWidth; now.mh = dm.dmPelsHeight; now.hz = dm.dmDisplayFrequency; }
            now.mon = primary_rect();
            if (follow && !EqualRect(&now.mon, &old.mon))
                SetWindowPos(hwnd, NULL, now.mon.left, now.mon.top, now.mon.right - now.mon.left, now.mon.bottom - now.mon.top, SWP_NOZORDER | SWP_NOACTIVATE);
            if (!GetWindowRect(hwnd, &now.win)) break;
            now.fg = GetForegroundWindow() == hwnd;
            if (now.fg || always)
            {
                ClipCursor(&now.win);           /* what a game does to keep the mouse in its window */
                clipping = 1;
                if (GetTickCount() - last_warp >= 1000)
                {
                    last_warp = GetTickCount();
                    SetCursorPos(now.win.right - 20, now.win.bottom - 20);
                }
            }
            else if (clipping)                  /* another window came to the front: let the mouse go */
            {
                ClipCursor(NULL);
                clipping = 0;
            }
            GetClipCursor(&now.clip);
            GetCursorPos(&now.cur);
            if (memcmp(&now, &old, sizeof(now)))
            {
                say("screen %d x %d | mode %lu x %lu @ %lu Hz | monitor %ld,%ld-%ld,%ld | window %ld,%ld-%ld,%ld | clip %ld,%ld-%ld,%ld | cursor %ld,%ld | %s",
                    now.sw, now.sh, now.mw, now.mh, now.hz,
                    now.mon.left, now.mon.top, now.mon.right, now.mon.bottom,
                    now.win.left, now.win.top, now.win.right, now.win.bottom,
                    now.clip.left, now.clip.top, now.clip.right, now.clip.bottom,
                    now.cur.x, now.cur.y, now.fg ? "foreground" : "not foreground");
                old = now;
            }
        }
        Sleep(10);
    }
    ClipCursor(NULL);
    if (IsWindow(hwnd)) DestroyWindow(hwnd);
    say("done");
    return 0;
}
