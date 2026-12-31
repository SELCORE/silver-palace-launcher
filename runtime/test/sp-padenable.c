/* Silver Wine test: one pad goes away and comes back while XInputEnable(FALSE) holds the reads off.
 * Made for silver_pad_slot in runtime/build-wine.sh: without it the removed pad's slot keeps its old
 * handle and path, the pad that comes back counts as "already opened", and it works only after
 * XInputEnable(TRUE) when a read fails and the next scan opens it again (0.5-0.75 s late; 0 ms with it).
 *   x86_64-w64-mingw32-gcc -O2 -municode -o sp-padenable.exe sp-padenable.c
 *   wine sp-padenable.exe   (with sp-fakepad.c: one pad before the start)
 * After the line "disabled" take the pad away, put it back 2 s later; 8 s after "disabled" the program
 * calls XInputEnable(TRUE) and polls pad 0 for up to 6 s, then prints how long it took.
 * Exit code: 0 = pad 0 works again, 1 = it never came back, 3 = no pad at the start (nothing was
 * tested), 4 = an XInput call took over a second. */
#include <windows.h>
#include <stdio.h>
typedef DWORD (WINAPI *get_state_t)(DWORD, void *);
typedef void (WINAPI *enable_t)(BOOL);
static DWORD ticks(void) { return GetTickCount(); }
int wmain(void)
{
    HMODULE x = LoadLibraryW(L"xinput1_4.dll");
    get_state_t get_state = (get_state_t)(void *)GetProcAddress(x, "XInputGetState");
    enable_t enable = (enable_t)(void *)GetProcAddress(x, "XInputEnable");
    BYTE state[64]; DWORD t, t0, i, r = 1, slow = 0;
    setvbuf(stdout, NULL, _IONBF, 0);
    if (!get_state || !enable) return 2;
    for (i = 0; i < 60 && get_state(0, state); i++) Sleep(100);   /* up to 6 s for the first pad */
    if (get_state(0, state)) { printf("NO PAD at the start\n"); return 3; }
    printf("ready\n");
    t = ticks(); enable(FALSE); if (ticks() - t > 1000) { printf("SLOW XInputEnable(FALSE) %lu ms\n", ticks() - t); slow = 1; }
    printf("disabled\n");
    for (i = 0; i < 80; i++) { t = ticks(); get_state(0, state); if (ticks() - t > 1000) { printf("SLOW XInputGetState while disabled %lu ms\n", ticks() - t); slow = 1; } Sleep(100); }
    t = ticks(); enable(TRUE); if (ticks() - t > 1000) { printf("SLOW XInputEnable(TRUE) %lu ms\n", ticks() - t); slow = 1; }
    t0 = ticks();
    while (ticks() - t0 < 6000) { t = ticks(); r = get_state(0, state); if (ticks() - t > 1000) slow = 1; if (!r) break; Sleep(20); }
    if (slow) { printf("FAIL slow call\n"); return 4; }
    if (r) { printf("MISSED: pad 0 not back %lu ms after XInputEnable(TRUE)\n", ticks() - t0); return 1; }
    printf("ok: pad 0 works %lu ms after XInputEnable(TRUE)\n", ticks() - t0);
    return 0;
}
