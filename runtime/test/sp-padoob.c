/* Silver Wine test: a pad that goes away while XInputEnable(FALSE) holds the reads off. Made for
 * silver_pad_slot in runtime/build-wine.sh: with no read pending, only the device message closes the
 * pad, and without the edit xinput closes the wrong slot; with all four slots full it writes one past
 * the end of its pad list (the update thread then dies and no pad change is seen again).
 *   x86_64-w64-mingw32-gcc -O2 -municode -o sp-padoob.exe sp-padoob.c
 *   wine sp-padoob.exe      (with sp-fakepad.c: four pads before the start)
 * After the line "disabled" take one pad away, put it back 3 s later; about 9 s after "disabled" the
 * program calls XInputEnable(TRUE) and waits up to 6 s for all four pads. While disabled it prints the
 * mask of connected pads once a second (a pad that is gone should drop out of it).
 * Exit code: 0 = all four work again, 1 = a pad stayed missing (without the edit), 3 = not four pads at
 * the start (nothing was tested), 4 = an XInput call took over a second. */
#include <windows.h>
#include <stdio.h>
typedef DWORD (WINAPI *get_state_t)(DWORD, void *);
typedef void (WINAPI *enable_t)(BOOL);
static get_state_t get_state;
static int mask(void) { BYTE s[64]; int m = 0, i; for (i = 0; i < 4; i++) if (!get_state(i, s)) m |= 1 << i; return m; }
int wmain(void)
{
    HMODULE x = LoadLibraryW(L"xinput1_4.dll");
    enable_t enable;
    DWORD t, t0, i, slow = 0; int m = 0;
    setvbuf(stdout, NULL, _IONBF, 0);
    get_state = (get_state_t)(void *)GetProcAddress(x, "XInputGetState");
    enable = (enable_t)(void *)GetProcAddress(x, "XInputEnable");
    if (!get_state || !enable) return 2;
    for (i = 0; i < 80 && (m = mask()) != 15; i++) Sleep(100);
    if (m != 15) { printf("NOT 4 PADS at the start: mask %x\n", m); return 3; }
    printf("ready\n");
    t = GetTickCount(); enable(FALSE); if (GetTickCount() - t > 1000) slow = 1;
    printf("disabled\n");
    for (i = 0; i < 90; i++) { t = GetTickCount(); m = mask(); if (GetTickCount() - t > 1000) { printf("SLOW get_state %lu ms\n", GetTickCount() - t); slow = 1; } if (!(i % 10)) printf("while disabled: mask %x\n", m); Sleep(100); }
    t = GetTickCount(); enable(TRUE); if (GetTickCount() - t > 1000) { printf("SLOW enable(TRUE) %lu ms\n", GetTickCount() - t); slow = 1; }
    t0 = GetTickCount();
    while (GetTickCount() - t0 < 6000) { t = GetTickCount(); m = mask(); if (GetTickCount() - t > 1000) slow = 1; if (m == 15) break; Sleep(20); }
    if (slow) { printf("FAIL slow call, mask %x\n", m); return 4; }
    if (m != 15) { printf("MISSED: mask %x %lu ms after XInputEnable(TRUE)\n", m, GetTickCount() - t0); return 1; }
    printf("ok: all 4 work %lu ms after XInputEnable(TRUE)\n", GetTickCount() - t0);
    return 0;
}
