/* Silver Wine test: XInput under load while pads come and go. For all the pad edits in
 * runtime/build-wine.sh (silver_pad_notify, silver_pad_slot, silver_pad_wait, silver_bus_unlink): run it while
 * sp-fakepad.c adds and removes pads, and watch for hangs, crashes and processes left behind.
 *   x86_64-w64-mingw32-gcc -O2 -municode -o sp-padstorm.exe sp-padstorm.c -luser32
 *   wine sp-padstorm.exe <mode> <ms> [threads, default 4]
 * Getter 0 calls XInputGetState on all four pads without a pause, the other getters sleep 1 ms between
 * rounds; one thread calls XInputGetCapabilities and XInputSetState, one toggles XInputEnable; two
 * windows on two threads count WM_DEVICECHANGE (one pumps only every 200 ms).
 * mode run: ends after <ms>. exit: a worker calls ExitProcess(7) at <ms> while the others still run.
 * term: TerminateProcess(self, 9) at <ms>. ret: wmain returns 5 at <ms> with the workers running.
 * Prints "ready" once XInput is started, and about every 0.5 s and at the end a line
 * "MAX get=..us caps=..us enable=..us slow=N": the longest single call of each kind and the number of
 * calls over one second.
 * Exit code: run 0, exit 7, term 9, ret 5; 2 = setup failed, 4 = threads did not stop in 10 s,
 * 6 = XInputGetState gave an odd result. */
#include <windows.h>
#include <dbt.h>
#include <stdio.h>
#include <stdlib.h>

typedef DWORD (WINAPI *get_state_t)(DWORD, void *);
typedef DWORD (WINAPI *get_caps_t)(DWORD, DWORD, void *);
typedef DWORD (WINAPI *set_state_t)(DWORD, void *);
typedef void (WINAPI *enable_t)(BOOL);

static get_state_t get_state;
static get_caps_t get_caps;
static set_state_t set_state;
static enable_t enable;
static volatile LONG stop, calls, msgs, changes, odd;
static const char *mode;
/* v3: longest single call per kind, in microseconds, and calls over 1 s */
static volatile LONG max_get, max_caps, max_en, slow_calls;
static LARGE_INTEGER qpf;
static LONGLONG now_us(void) { LARGE_INTEGER c; QueryPerformanceCounter(&c); return c.QuadPart * 1000000 / qpf.QuadPart; }
static void note(volatile LONG *m, LONGLONG us)
{
    LONG v = us > 0x7fffffff ? 0x7fffffff : (LONG)us, o;
    if (us > 1000000) InterlockedIncrement(&slow_calls);
    while ((o = *m) < v && InterlockedCompareExchange(m, v, o) != o) ;
}
static DWORD ms;

static LRESULT CALLBACK proc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    if (msg == WM_DEVICECHANGE) InterlockedIncrement(&msgs);
    return DefWindowProcW(hwnd, msg, wp, lp);
}

static DWORD WINAPI getter(void *arg)
{
    BYTE state[64];
    int last = -1, mask, i;
    while (!stop)
    {
        mask = 0;
        for (i = 0; i < 4; i++)
        {
            LONGLONG t0 = now_us();
            DWORD r = get_state(i, state);
            note(&max_get, now_us() - t0);
            if (!r) mask |= 1 << i;
            else if (r != ERROR_DEVICE_NOT_CONNECTED) InterlockedIncrement(&odd);
            InterlockedIncrement(&calls);
        }
        if (mask != last) InterlockedIncrement(&changes);
        last = mask;
        if ((LONG_PTR)arg) Sleep(1);   /* v2: only getter 0 spins, like a game poll loop */
    }
    return 0;
}

static DWORD WINAPI capser(void *arg)
{
    BYTE caps[64];
    WORD vib[2] = { 1000, 1000 };
    int i;
    while (!stop)
    {
        for (i = 0; i < 4; i++) { LONGLONG t0 = now_us(); get_caps(i, 0, caps); set_state(i, vib); note(&max_caps, now_us() - t0); }
        Sleep(1);
    }
    return 0;
}

static DWORD WINAPI enabler(void *arg)
{
    while (!stop) { LONGLONG t0 = now_us(); enable(FALSE); note(&max_en, now_us() - t0); Sleep(3); t0 = now_us(); enable(TRUE); note(&max_en, now_us() - t0); Sleep(37); }
    enable(TRUE);
    return 0;
}

static HWND window(const WCHAR *name)
{
    return CreateWindowW(L"sp_padstorm", name, WS_OVERLAPPEDWINDOW, 0, 0, 100, 100, 0, 0, GetModuleHandleW(NULL), 0);
}

static DWORD WINAPI slow_window(void *arg)
{
    MSG msg;
    if (!window(L"slow")) return 1;
    while (!stop)
    {
        while (PeekMessageW(&msg, 0, 0, 0, PM_REMOVE)) DispatchMessageW(&msg);
        Sleep(200);
    }
    return 0;
}

static DWORD WINAPI ender(void *arg)
{
    Sleep(ms);
    ExitProcess(7);
}

int wmain(int argc, WCHAR **argv)
{
    static char m[16];
    int threads = argc > 3 ? _wtoi(argv[3]) : 4, i;
    WNDCLASSW cls = { .lpfnWndProc = proc, .lpszClassName = L"sp_padstorm", .hInstance = GetModuleHandleW(NULL) };
    HMODULE x = LoadLibraryW(L"xinput1_4.dll");
    HANDLE h[16];
    DWORD start, n = 0, tick = 0;
    BYTE state[64];
    MSG msg;

    setvbuf(stdout, NULL, _IONBF, 0);
    QueryPerformanceFrequency(&qpf);
    if (argc < 3) return 2;
    WideCharToMultiByte(CP_ACP, 0, argv[1], -1, m, sizeof(m), NULL, NULL);
    mode = m;
    ms = _wtoi(argv[2]);
    if (threads < 1 || threads > 12) threads = 4;
    get_state = (get_state_t)(void *)GetProcAddress(x, "XInputGetState");
    get_caps = (get_caps_t)(void *)GetProcAddress(x, "XInputGetCapabilities");
    set_state = (set_state_t)(void *)GetProcAddress(x, "XInputSetState");
    enable = (enable_t)(void *)GetProcAddress(x, "XInputEnable");
    RegisterClassW(&cls);
    if (!get_state || !get_caps || !set_state || !enable || !window(L"main")) { printf("setup failed\n"); return 2; }
    get_state(0, state);  /* starts XInput's update thread */
    printf("ready\n");
    start = GetTickCount();
    for (i = 0; i < threads; i++) h[n++] = CreateThread(NULL, 0, getter, (void *)(LONG_PTR)i, 0, NULL);
    h[n++] = CreateThread(NULL, 0, capser, NULL, 0, NULL);
    h[n++] = CreateThread(NULL, 0, enabler, NULL, 0, NULL);
    h[n++] = CreateThread(NULL, 0, slow_window, NULL, 0, NULL);
    if (!strcmp(mode, "exit")) CreateThread(NULL, 0, ender, NULL, 0, NULL);
    while (GetTickCount() - start < ms + (strcmp(mode, "exit") ? 0 : 30000))
    {
        while (PeekMessageW(&msg, 0, 0, 0, PM_REMOVE)) DispatchMessageW(&msg);
        Sleep(5);
        if (!(++tick % 100)) printf("MAX get=%ldus caps=%ldus enable=%ldus slow=%ld\n", max_get, max_caps, max_en, slow_calls);
    }
    if (!strcmp(mode, "term")) TerminateProcess(GetCurrentProcess(), 9);
    if (!strcmp(mode, "ret")) return 5;
    stop = 1;
    if (WaitForMultipleObjects(n, h, TRUE, 10000)) { printf("FAIL: threads did not stop in 10 s\n"); return 4; }
    printf("MAX get=%ldus caps=%ldus enable=%ldus slow=%ld\n", max_get, max_caps, max_en, slow_calls);
    printf("%s: %ld calls, %ld changes, %ld odd results, %ld messages, %lu ms\n",
           odd ? "ODD" : "ok", calls, changes, odd, msgs, GetTickCount() - start);
    return odd ? 6 : 0;
}
