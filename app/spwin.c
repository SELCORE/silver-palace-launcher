/* spwin.exe: 실버 팰리스 공식 실행기 창을 숨기거나 다시 보여줘요. silverctl.sh가 Wine 안에서 불러요.
 *
 * 공식 실행기(SilverPalaceLauncherGlobal.exe)는 게임 받기와 패치, 게임시작에만 뒤에서 쓰고, 화면은 맥 런처만 보이게 해요.
 *
 *   spwin.exe /hide   실행기의 보이는 창을 모두 숨겨요 (숨긴 창이 없으면 종료 코드 1)
 *   spwin.exe /show   숨긴 실행기 창을 다시 보여주고 앞으로 가져와요 (화면 확인용)
 *   spwin.exe /list   실행기 창만 보여주고 아무것도 바꾸지 않아요
 *   spwin.exe /count  실행기 프로세스가 몇 개 떠 있는지만 알려줘요 (출력: procs=<수>)
 *   spwin.exe /click <x> <y>
 *                     실행기 본 창(가장 큰 창)의 그 자리를 마우스로 눌러요. x, y는 창 너비·높이에 대한 비율(0~1)이에요.
 *                     창을 숨겨 둔 채로도 눌러요 (게임 시작 단추를 실행기가 직접 누르게 해서, 실행기가 게임에
 *                     넘기는 일회용 실행 확인 값을 우리가 다루지 않아요). 출력: clicked=<x>,<y> size=<w>x<h>
 *   spwin.exe /dialog <x> <y>
 *                     본 창이 아닌 작은 알림 창(예: 기기 사양 알림)이 있으면 그 창의 그 자리를 눌러요.
 *                     알림 창이 없으면 clicked=none, 종료 코드 1.
 *   spwin.exe /wait <초>
 *                     실행기 본 창이 뜰 때까지 기다렸다가 곧바로 숨겨요 (실행기를 창 없이 켤 때 창이 깜빡이지 않게).
 *                     출력: event=window ms=… 다음 result=ok, 제한 시간이 지나면 result=nowindow (종료 코드 1)
 *   spwin.exe /gamewin
 *                     게임 창이 떠 있는지만 알려줘요 (출력: gamewin=<W>x<H>, 없으면 gamewin=none과 종료 코드 1).
 *                     실행기는 게임 창이 뜬 뒤에만 꺼요. 그 전에 끄면 게임이 꺼지거나 창이 뜨지 않아요.
 *   spwin.exe /start <x> <y> <dx> <dy> <초> [<받는 폴더>]
 *                     게임시작을 프로세스 하나 안에서 0.1초마다 살피며 해요. 실행기 본 창이 보이면 곧바로 숨기고 (x, y)를
 *                     눌러요. 게임 프로세스가 뜰 때까지 간격을 두고 다시 누르고, 그 뒤에 뜬 알림 창은 (dx, dy)를 눌러
 *                     닫아요 (누르기 전부터 있던 창은 약관일 수 있어서 건드리지 않아요). 받는 폴더(C:\나 Z:\로 시작하는
 *                     Windows 경로)가 새로 생기거나 크기가 바뀌면 실행기가 업데이트를 받는 중이라 더 누르지 않아요 (다시
 *                     누르면 받기가 멈출 수 있어요). 받다 만 폴더가 처음부터 있으면 10초 간격으로만 다시 눌러요.
 *                     게임 창이 보이면 끝나요.
 *                     단계마다 한 줄을 곧바로 내보내요 (ms는 1970년부터의 밀리초):
 *                       event=window ms=…            실행기 본 창이 있어요
 *                       event=click ms=… n=…         게임 시작을 n번째로 눌렀어요
 *                       event=dialog ms=…            알림 창의 확인을 눌렀어요
 *                       event=game ms=… n=…          게임 프로세스가 떴어요 (n: 게임 프로세스 수)
 *                       event=gamewin ms=… size=…    게임 창이 보여요 (WxH)
 *                     마지막 줄: result=ok (종료 코드 0), nowindow 또는 nogame (1), nogamewin (3), download (4),
 *                     gameexit (5: 게임 창이 뜨기 전에 게임이 꺼졌어요).
 *                     처음 누르기까지 기다리는 시간과 다시 누르는 간격, 그 간격으로 누르는 횟수는 환경 값
 *                     SPWIN_FIRST_MS(1500), SPWIN_EVERY_MS(2500), SPWIN_MAX_CLICKS(6)로 바꿀 수 있어요 (창이 처음부터
 *                     있으면 곧바로 눌러요). 그 횟수를 넘으면 제한 시간까지 10초(SPWIN_SLOW_MS)마다 눌러요.
 *
 * 빌드: x86_64-w64-mingw32-gcc -O2 -municode -mconsole -o spwin.exe spwin.c
 */
#include <windows.h>
#include <tlhelp32.h>
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>

enum { LIST, HIDE, SHOW, PICK };
static int mode = LIST, count;
static HWND best, small; static LONG best_area, small_area;
/* PICK: 알림 창 후보 (본 창이 아닌, 너무 작지 않은 창). 본 창보다 작은 것만 알림 창으로 봐요. */
#define MAX_CAND 32
static HWND cand[MAX_CAND]; static LONG cand_area[MAX_CAND]; static int ncand;

static const wchar_t *targets[] = { L"SilverPalaceLauncherGlobal.exe", L"Launcher.exe", NULL };
static const wchar_t *games[] = { L"SilverPalaceClient-Win64-Shipping.exe", L"SilverPalaceClient.exe", NULL };

static BOOL name_in(const wchar_t *name, const wchar_t **names)
{
    for (int i = 0; names[i]; i++)
        if (!_wcsicmp(name, names[i])) return TRUE;
    return FALSE;
}

static BOOL pid_in(DWORD pid, const wchar_t **names)
{
    HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    wchar_t path[MAX_PATH];
    DWORD n = MAX_PATH;
    BOOL ok = FALSE;

    if (!p) return FALSE;
    if (QueryFullProcessImageNameW(p, 0, path, &n))
    {
        const wchar_t *base = wcsrchr(path, L'\\');
        ok = name_in(base ? base + 1 : path, names);
    }
    CloseHandle(p);
    return ok;
}

static BOOL CALLBACK each_window(HWND hwnd, LPARAM unused)
{
    DWORD pid = 0;
    wchar_t title[256] = L"", cls[256] = L"";
    BOOL visible = IsWindowVisible(hwnd);

    GetWindowThreadProcessId(hwnd, &pid);
    if (!pid_in(pid, targets)) return TRUE;
    /* 딸린 창(툴팁, 메뉴, 알림 창)은 주인 창을 따라가요. 숨기기·보이기는 맨 위 창만 다루고,
       누르기(/dialog)에는 보이는 딸린 창도 넣어요 (기기 사양 알림 같은 창이 딸린 창이에요). */
    if (GetWindow(hwnd, GW_OWNER) || GetParent(hwnd))
    {
        if (!(mode == PICK && visible) && mode != LIST) return TRUE;
        if (mode == LIST && !visible) return TRUE;
    }
    GetWindowTextW(hwnd, title, 256);
    GetClassNameW(hwnd, cls, 256);

    switch (mode)
    {
    case LIST:
        wprintf(L"%p visible=%d hidden_by_us=%d class=%ls title=[%ls]\n", (void *)hwnd, visible, GetPropW(hwnd, L"spwin.hidden") != NULL, cls, title);
        count++;
        break;
    case HIDE:
        /* 숨긴 창에 표시를 남겨요. /show는 이 표시가 있는 창만 되살려요 (실행기가 스스로 숨긴 창은 그대로). */
        if (visible) { SetPropW(hwnd, L"spwin.hidden", (HANDLE)1); ShowWindowAsync(hwnd, SW_HIDE); count++; }
        break;
    case PICK:
        /* 보이는 창이나 우리가 숨긴 창 가운데 가장 큰 것이 본 창이에요 */
        if (visible || GetPropW(hwnd, L"spwin.hidden"))
        {
            RECT r; GetClientRect(hwnd, &r);
            LONG a = (r.right - r.left) * (r.bottom - r.top);
            if (a > best_area) { best_area = a; best = hwnd; }
            /* 알림 창: 본 창보다 작고 너무 작지 않은 창 (트레이·IME 창은 보이지 않아서 빠져요) */
            if (a >= 30000)
            {
                if (!small || a < small_area) { small_area = a; small = hwnd; }
                if (ncand < MAX_CAND) { cand[ncand] = hwnd; cand_area[ncand++] = a; }
            }
        }
        break;
    case SHOW:
        if (!visible && GetPropW(hwnd, L"spwin.hidden"))
        {
            RemovePropW(hwnd, L"spwin.hidden");
            ShowWindowAsync(hwnd, SW_SHOW);
            ShowWindowAsync(hwnd, SW_RESTORE);
            SetForegroundWindow(hwnd);
            count++;
        }
        break;
    }
    return TRUE;
}

static void enum_as(int m)
{
    mode = m; count = ncand = 0; best = small = NULL; best_area = small_area = 0;
    EnumWindows(each_window, 0);
}

static int count_procs(const wchar_t **names)
{
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    PROCESSENTRY32W pe = { sizeof(pe) };
    int n = 0;

    if (snap == INVALID_HANDLE_VALUE) return 0;
    if (Process32FirstW(snap, &pe))
        do { if (name_in(pe.szExeFile, names)) n++; } while (Process32NextW(snap, &pe));
    CloseHandle(snap);
    return n;
}

static void press(HWND w, double fx, double fy, BOOL quiet)
{
    RECT r; LPARAM at; int x, y;

    GetClientRect(w, &r);
    x = (int)(fx * (r.right - r.left)); y = (int)(fy * (r.bottom - r.top));
    at = MAKELPARAM(x, y);
    PostMessageW(w, WM_MOUSEMOVE, 0, at);
    Sleep(80);
    PostMessageW(w, WM_LBUTTONDOWN, MK_LBUTTON, at);
    Sleep(80);
    PostMessageW(w, WM_LBUTTONUP, 0, at);
    if (!quiet) wprintf(L"clicked=%d,%d size=%ldx%ld\n", x, y, r.right - r.left, r.bottom - r.top);
}

static int click(double fx, double fy, BOOL dialog)
{
    enum_as(PICK);
    if (dialog) best = (small && small_area < best_area) ? small : NULL;
    if (!best) { wprintf(L"clicked=none\n"); return 1; }
    press(best, fx, fy, FALSE);
    return 0;
}

/* ---------- 게임시작 (/start, /wait) ---------- */

static ULONGLONG unix_ms(void)
{
    FILETIME ft; ULARGE_INTEGER u;
    GetSystemTimeAsFileTime(&ft);
    u.LowPart = ft.dwLowDateTime; u.HighPart = ft.dwHighDateTime;
    return (u.QuadPart - 116444736000000000ULL) / 10000;
}

static void event(const wchar_t *what, const wchar_t *extra)
{
    wprintf(L"event=%ls ms=%I64u%ls%ls\n", what, unix_ms(), extra ? L" " : L"", extra ? extra : L"");
    fflush(stdout);
}

static int result(const wchar_t *what, int code)
{
    wprintf(L"result=%ls\n", what);
    fflush(stdout);
    return code;
}

static int env_int(const wchar_t *name, int def)
{
    const wchar_t *v = _wgetenv(name);
    return v && *v ? _wtoi(v) : def;
}

static HWND game_win; static LONG game_w, game_h;

static BOOL CALLBACK each_game_window(HWND hwnd, LPARAM unused)
{
    DWORD pid = 0; RECT r;

    if (!IsWindowVisible(hwnd) || GetWindow(hwnd, GW_OWNER) || GetParent(hwnd)) return TRUE;
    GetWindowThreadProcessId(hwnd, &pid);
    if (!pid_in(pid, games)) return TRUE;
    GetClientRect(hwnd, &r);
    /* 게임 본 창만 셀게요 (작은 시작 그림 창은 빼요) */
    if (r.right - r.left < 800 || r.bottom - r.top < 450) return TRUE;
    game_win = hwnd; game_w = r.right - r.left; game_h = r.bottom - r.top;
    return FALSE;
}

static BOOL find_game_window(void)
{
    game_win = NULL; EnumWindows(each_game_window, 0);
    return game_win != NULL;
}

static int wait_window(int seconds)
{
    ULONGLONG end = GetTickCount64() + (ULONGLONG)seconds * 1000;

    while (GetTickCount64() < end)
    {
        enum_as(PICK);
        if (best) { enum_as(HIDE); event(L"window", NULL); return result(L"ok", 0); }
        Sleep(100);
    }
    return result(L"nowindow", 1);
}

/* 폴더 안 파일 크기의 합 (하위 폴더까지, 바이트). 폴더가 없으면 -1이에요. */
static LONGLONG dir_bytes(const wchar_t *dir)
{
    wchar_t pat[MAX_PATH * 2], sub[MAX_PATH * 2];
    WIN32_FIND_DATAW f;
    HANDLE h;
    LONGLONG n = 0, s;

    if (GetFileAttributesW(dir) == INVALID_FILE_ATTRIBUTES) return -1;
    swprintf(pat, MAX_PATH * 2, L"%ls\\*", dir);
    if ((h = FindFirstFileW(pat, &f)) == INVALID_HANDLE_VALUE) return 0;
    do
    {
        if (!(f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY))
            n += ((LONGLONG)f.nFileSizeHigh << 32) | f.nFileSizeLow;
        else if (wcscmp(f.cFileName, L".") && wcscmp(f.cFileName, L".."))
        {
            swprintf(sub, MAX_PATH * 2, L"%ls\\%ls", dir, f.cFileName);
            if ((s = dir_bytes(sub)) > 0) n += s;
        }
    } while (FindNextFileW(h, &f));
    FindClose(h);
    return n;
}

/* 알림 창마다: 처음 본 때가 게임 시작을 누른 뒤였는지, 몇 번 눌렀는지, 마지막으로 누른 때 */
#define MAX_NOTES 32
static struct { HWND w; BOOL after_click; int presses; ULONGLONG at; } notes[MAX_NOTES];
static int nnotes;

/* 이번에 누를 알림 창: 게임 시작을 누른 뒤에 뜬 창만, 창마다 세 번까지 0.5초 간격으로 */
static HWND note_to_press(int clicks, ULONGLONG now)
{
    HWND pick = NULL;

    for (int i = 0; i < ncand; i++)
    {
        int k = 0;
        if (cand_area[i] >= best_area) continue;
        while (k < nnotes && notes[k].w != cand[i]) k++;
        if (k == nnotes)
        {
            if (nnotes == MAX_NOTES) continue;
            notes[k].w = cand[i]; notes[k].after_click = clicks > 0; notes[k].presses = 0; notes[k].at = 0; nnotes++;
        }
        if (!pick && notes[k].after_click && notes[k].presses < 3 && now - notes[k].at >= 500)
        {
            pick = cand[i]; notes[k].presses++; notes[k].at = now;
        }
    }
    return pick;
}

static int start(double sx, double sy, double dx, double dy, int seconds, const wchar_t *dl_dir)
{
    ULONGLONG t0 = GetTickCount64(), end = t0 + (ULONGLONG)seconds * 1000, seen = 0, last = 0, gone = 0, dl_at = t0, now;
    int first = env_int(L"SPWIN_FIRST_MS", 1500), every = env_int(L"SPWIN_EVERY_MS", 2500);
    int max_clicks = env_int(L"SPWIN_MAX_CLICKS", 6), slow = env_int(L"SPWIN_SLOW_MS", 10000), clicks = 0, dialogs = 0, n;
    /* 받는 폴더가 처음에 어땠는지 (-1: 없음). 받다 만 폴더가 그대로 남아 있는 건 받는 중이 아니에요. */
    LONGLONG dl0 = dl_dir ? dir_bytes(dl_dir) : -1, dl;
    wchar_t buf[64];

    for (;;)
    {
        now = GetTickCount64();
        if ((n = count_procs(games)) > 0) { swprintf(buf, 64, L"n=%d", n); event(L"game", buf); break; }
        if (dl_dir && now - dl_at >= 500)
        {
            dl_at = now;
            if ((dl = dir_bytes(dl_dir)) >= 0 && dl != dl0) { event(L"download", NULL); return result(L"download", 4); }
        }
        if (now > end) return result(seen ? L"nogame" : L"nowindow", 1);
        enum_as(PICK);
        if (best && !seen)
        {
            /* 처음부터 떠 있던 실행기(미리 켜 둔 것)는 준비가 끝났으니 바로 눌러요 */
            seen = now;
            if (now - t0 < 300) first = 0;
            event(L"window", NULL);
        }
        if (best)
        {
            HWND main = best, note = note_to_press(clicks, now);
            ULONGLONG gap = clicks < max_clicks && dl0 < 0 ? (ULONGLONG)every : (ULONGLONG)slow;
            enum_as(HIDE);   /* 실행기가 창을 다시 띄워도 곧바로 숨겨요 */
            if (note && dialogs < 10)
            {
                press(note, dx, dy, TRUE); dialogs++; last = now;
                event(L"dialog", NULL);
            }
            else if (now - seen >= (ULONGLONG)first && (clicks == 0 || now - last >= gap))
            {
                press(main, sx, sy, TRUE); clicks++; last = now;
                swprintf(buf, 64, L"n=%d", clicks); event(L"click", buf);
            }
        }
        Sleep(100);
    }
    /* 게임 창이 보일 때까지 (게임이 꺼지면 바로 알려요) */
    end = GetTickCount64() + 90000;
    for (;;)
    {
        now = GetTickCount64();
        if (find_game_window()) { swprintf(buf, 64, L"size=%ldx%ld", game_w, game_h); event(L"gamewin", buf); return result(L"ok", 0); }
        if (count_procs(games) == 0) { if (!gone) gone = now; else if (now - gone >= 3000) return result(L"gameexit", 5); }
        else gone = 0;
        if (now > end) return result(L"nogamewin", 3);
        Sleep(100);
    }
}

int wmain(int argc, wchar_t **argv)
{
    if (argc > 6 && !_wcsicmp(argv[1], L"/start"))
        return start(_wtof(argv[2]), _wtof(argv[3]), _wtof(argv[4]), _wtof(argv[5]), _wtoi(argv[6]), argc > 7 ? argv[7] : NULL);
    if (argc > 2 && !_wcsicmp(argv[1], L"/wait")) return wait_window(_wtoi(argv[2]));
    if (argc > 1 && !_wcsicmp(argv[1], L"/gamewin"))
    {
        if (!find_game_window()) { wprintf(L"gamewin=none\n"); return 1; }
        wprintf(L"gamewin=%ldx%ld\n", game_w, game_h);
        return 0;
    }
    if (argc > 3 && !_wcsicmp(argv[1], L"/click")) return click(_wtof(argv[2]), _wtof(argv[3]), FALSE);
    if (argc > 3 && !_wcsicmp(argv[1], L"/dialog")) return click(_wtof(argv[2]), _wtof(argv[3]), TRUE);
    if (argc > 1 && !_wcsicmp(argv[1], L"/count")) { wprintf(L"procs=%d\n", count_procs(targets)); return 0; }
    if (argc > 1 && !_wcsicmp(argv[1], L"/hide")) mode = HIDE;
    else if (argc > 1 && !_wcsicmp(argv[1], L"/show")) mode = SHOW;
    EnumWindows(each_window, 0);
    if (mode != LIST) wprintf(L"windows=%d\n", count);
    return count ? 0 : 1;
}
