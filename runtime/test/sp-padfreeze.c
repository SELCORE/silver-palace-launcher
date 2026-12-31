/* Silver Wine test: does a connected pad stop a game's main thread? The main thread does what a game does each
 * frame (messages, XInputGetState for 4 pads, XInputSetState with a changing rumble). Another thread
 * looks how long the last frame has been going, and sends a key every 50 ms to see that keys still arrive.
 * Uses sp-fakepad.c; SP_FAKEPAD_RUMBLE_MS=600000 is a pad that never answers (silver_pad_rumble).
 *   wine sp-padfreeze.exe [seconds] [rumble 0|1]
 * "STUCK in set" = XInputSetState doesn't come back. Exit code 1 = the main thread stood still or keys got lost. */
#include <windows.h>
#include <dbt.h>
#include <stdio.h>
#include <stdlib.h>
typedef DWORD (WINAPI *call_t)(DWORD, void *);
static volatile LONG frames, keys, sent, changes, packets, stop, worst, step, stuck;
static volatile DWORD at;
static LRESULT CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l)
{
    if (m == WM_KEYDOWN) InterlockedIncrement(&keys);
    if (m == WM_DEVICECHANGE) InterlockedIncrement(&changes);
    if (m == WM_INPUT) InterlockedIncrement(&packets);
    return DefWindowProcW(h, m, w, l);
}
static DWORD WINAPI watch(void *p)
{
    static const char *names[] = {"messages", "get", "set", "sleep"};
    INPUT in = {.type = INPUT_KEYBOARD};
    BOOL told = FALSE;
    in.ki.wVk = 'W';
    while (!stop)
    {
        DWORD now = GetTickCount(), n = now - at;
        if ((LONG)n > worst && (LONG)n > 0) worst = n;
        if ((LONG)n > 2000 && !told) { printf("STUCK in %s after %ld frames\n", names[step], frames); told = TRUE; stuck++; }
        if ((LONG)n < 1000) told = FALSE;
        in.ki.dwFlags = 0; SendInput(1, &in, sizeof(in)); sent++;
        in.ki.dwFlags = KEYEVENTF_KEYUP; SendInput(1, &in, sizeof(in));
        Sleep(50);
    }
    return 0;
}
int main(int argc, char **argv)
{
    int secs = argc > 1 ? atoi(argv[1]) : 10, rumble = argc > 2 ? atoi(argv[2]) : 1, i;
    WNDCLASSW cls = {.lpfnWndProc = proc, .lpszClassName = L"sp_padfreeze"};
    HMODULE m = LoadLibraryA("xinput1_4.dll");
    call_t get = (call_t)(void *)GetProcAddress(m, (char *)2), set = (call_t)(void *)GetProcAddress(m, (char *)3);
    RAWINPUTDEVICE rid[2] = {{1, 2, 0, 0}, {1, 5, 0, 0}};
    DWORD seen = 0, end, last = 0, moved = 0; BYTE st[4][64]; WORD v[2]; MSG msg; HWND h; HANDLE t;
    setvbuf(stdout, NULL, _IONBF, 0);
    RegisterClassW(&cls);
    h = CreateWindowW(cls.lpszClassName, L"", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 0, 0, 100, 100, 0, 0, 0, 0);
    SetForegroundWindow(h); SetFocus(h);
    rid[0].hwndTarget = rid[1].hwndTarget = h;
    RegisterRawInputDevices(rid, 2, sizeof(rid[0]));
    at = GetTickCount(); end = at + secs * 1000;
    t = CreateThread(0, 0, watch, 0, 0, 0);
    puts("ready");
    while ((LONG)(end - GetTickCount()) > 0)
    {
        at = GetTickCount(); frames++;
        step = 0; while (PeekMessageW(&msg, 0, 0, 0, PM_REMOVE)) DispatchMessageW(&msg);
        step = 1; for (i = 0; i < 4; i++) if (!get(i, st[i])) { seen |= 1 << i; if (!i && *(DWORD *)st[0] != last) { last = *(DWORD *)st[0]; moved++; } }
        if (rumble) { step = 2; v[0] = v[1] = (frames / 6 & 1) * 20000; for (i = 0; i < 4; i++) set(i, v); }
        step = 3; Sleep(8);
    }
    if (rumble) { v[0] = v[1] = 1234; for (i = 0; i < 4; i++) set(i, v); v[0] = v[1] = 0; for (i = 0; i < 4; i++) set(i, v); }
    stop = 1; WaitForSingleObject(t, 3000);
    if (rumble) Sleep(300);  /* the last rumble, off, has to arrive */
    printf("pads %lx frames %ld worst %ld ms stuck %ld keys %ld/%ld changes %ld wm_input %ld pad reports %lu\n", seen, frames, worst, stuck, keys, sent, changes, packets, moved);
    return stuck || worst > 500 || keys < sent / 2;
}
