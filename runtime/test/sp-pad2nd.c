/* Silver Wine test: one pad in use all the time (polled every 1 ms, rumble now and then) and a second pad that
 * sp-fakepad.c adds after <plug ms> (write 1 to the pad file, then 2). Is the second pad found, and does the
 * first one stay?
 *   x86_64-w64-mingw32-gcc -O1 -municode -o sp-pad2nd.exe sp-pad2nd.c
 *   wine sp-pad2nd.exe <ms> <plug ms>
 * Lines: "ready", "second <t>" when a second slot first reads, "firstlost <t>" if pad 1 ever drops, summary.
 * Exit 0 = both found and pad 1 never dropped, 1 = second not found or pad 1 dropped, 2 = setup failed. */
#include <windows.h>
#include <stdio.h>
typedef DWORD (WINAPI *get_state_t)(DWORD, void *);
typedef DWORD (WINAPI *set_state_t)(DWORD, void *);
int wmain(int argc, WCHAR **argv)
{
    HMODULE x = LoadLibraryW(L"xinput1_4.dll");
    DWORD ms = argc > 1 ? _wtoi(argv[1]) : 30000, plug = argc > 2 ? _wtoi(argv[2]) : 10000, t0, now, i, polls = 0;
    DWORD second = 0, firstpad = 0, lost = 0, maxm = 0;
    get_state_t get_state; set_state_t set_state;
    BYTE s[64]; WORD vib[2];
    setvbuf(stdout, NULL, _IONBF, 0);
    get_state = (get_state_t)(void *)GetProcAddress(x, "XInputGetState");
    set_state = (set_state_t)(void *)GetProcAddress(x, "XInputSetState");
    if (!get_state || !set_state) return 2;
    get_state(0, s);
    printf("ready\n");
    t0 = GetTickCount();
    while ((now = GetTickCount()) - t0 < ms)
    {
        DWORD m = 0, n = 0;
        for (i = 0; i < 4; i++) if (!get_state(i, s)) { m |= 1 << i; n++; }
        if (n > maxm) maxm = n;
        if (n && !firstpad) firstpad = now - t0 + 1;
        if (firstpad && !n && !lost) { lost = now - t0 + 1; printf("firstlost %lu\n", now - t0); }
        if (n >= 2 && !second) { second = now - t0 + 1; printf("second %lu (%lu after the plug)\n", now - t0, now - t0 - plug); }
        if (!(polls % 500)) { vib[0] = vib[1] = (polls / 500) & 1 ? 20000 : 0; for (i = 0; i < 4; i++) if (m & (1 << i)) set_state(i, vib); }
        polls++; Sleep(1);
    }
    printf("ok: %lu polls, first pad %lu ms, second %s %lu ms, pad 1 dropped %s, most pads %lu\n", polls,
           firstpad ? firstpad - 1 : 0, second ? "at" : "never", second ? second - 1 : 0, lost ? "yes" : "no", maxm);
    return second && !lost ? 0 : 1;
}
