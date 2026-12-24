/* spwin.exe: 실버 팰리스 공식 실행기 창을 숨기거나 다시 보여줘요. silverctl.sh가 Wine 안에서 불러요.
 *
 * 공식 실행기(SilverPalaceLauncherGlobal.exe)는 게임 받기와 패치, 게임시작에만 뒤에서 쓰고, 화면은 맥 런처만 보이게 해요.
 *
 *   spwin.exe /hide   실행기의 보이는 창을 모두 숨겨요 (숨긴 창이 없으면 종료 코드 1)
 *   spwin.exe /show   숨긴 실행기 창을 다시 보여주고 앞으로 가져와요 (화면 확인용)
 *   spwin.exe /list   실행기 창만 보여주고 아무것도 바꾸지 않아요
 *   spwin.exe /wait <초>
 *                     실행기 본 창이 뜰 때까지 기다렸다가 곧바로 숨겨요 (실행기를 창 없이 켤 때 창이 깜빡이지 않게).
 *                     출력: event=window ms=… 다음 result=ok, 제한 시간이 지나면 result=nowindow (종료 코드 1)
 *   spwin.exe /gamewin
 *                     게임 창이 떠 있는지만 알려줘요 (출력: gamewin=<W>x<H>, 없으면 gamewin=none과 종료 코드 1).
 *                     실행기는 게임 창이 뜬 뒤에만 꺼요. 그 전에 끄면 게임이 꺼지거나 창이 뜨지 않아요.
 *   spwin.exe /closegame
 *                     게임 창에 닫기(WM_CLOSE)를 보내요. 창의 X를 누른 것과 같아서 게임이 스스로 끝내요 (셰이더 미리 데우기 끝).
 *                     출력: closegame=sent, 창이 없으면 closegame=none과 종료 코드 1
 *   spwin.exe /start <x> <y> <dx> <dy> <초> [<받는 폴더>]
 *                     게임시작을 프로세스 하나 안에서 0.1초마다 살피며 해요. 실행기 본 창(가장 큰 창)이 보이면 곧바로
 *                     숨기고, 그 창의 (x, y) 자리를 마우스로 눌러요. x, y는 창 너비·높이에 대한 비율(0~1)이고, 숨긴
 *                     채로도 눌러요 (게임 시작 단추를 실행기가 직접 누르게 해서, 실행기가 게임에 넘기는 일회용 실행 확인
 *                     값을 우리가 다루지 않아요). 게임 프로세스가 뜰 때까지 간격을 두고 다시 누르고, 그 뒤에 뜬 알림
 *                     창(예: 기기 사양 알림)은 (dx, dy)를 눌러 닫아요 (누르기 전부터 있던 창은 약관일 수 있어서 건드리지
 *                     않아요). 받는 폴더(C:\나 Z:\로 시작하는 Windows 경로)가 새로 생기거나 크기가 바뀌면 실행기가
 *                     업데이트를 받는 중이라 더 누르지 않아요 (다시 누르면 받기가 멈출 수 있어요). 받다 만 폴더가
 *                     처음부터 있으면 10초 간격으로만 다시 눌러요. 게임 창이 보이면 끝나요.
 *                     단계마다 한 줄을 곧바로 내보내요 (ms는 1970년부터의 밀리초):
 *                       event=window ms=…            실행기 본 창이 있어요
 *                       event=click ms=… n=… id=…    게임 시작을 n번째로 눌렀어요 (id: 누른 창)
 *                       event=dialog ms=… id=… n=…   알림 창의 확인을 눌렀어요 (n: 그 창을 몇 번째로 눌렀는지)
 *                       event=wnd ms=… id=… vis=… owned=… size=… class=… title=[…]
 *                                                    실행기 창이 뜨거나 바뀌었어요 (vis=0: 우리가 숨겼어요)
 *                       event=wnd ms=… id=… gone=1   실행기 창이 닫혔어요
 *                       event=shown ms=… on=1|0      사용자가 ‘실행기 보기’로 실행기를 열었어요(1) 또는 다시 숨겼어요(0).
 *                                                    여는 동안에는 숨기지 않고, 게임 시작은 10초 간격으로만 눌러요
 *                                                    (SPWIN_SHOW_FLAG)
 *                       event=game ms=… n=…          게임 프로세스가 떴어요 (n: 게임 프로세스 수)
 *                       event=gamewin ms=… size=…    게임 창이 보여요 (WxH)
 *                     마지막 줄: result=ok (종료 코드 0), nowindow 또는 nogame (1), nogamewin (3), download (4),
 *                     gameexit (5: 게임 창이 뜨기 전에 게임이 꺼졌어요).
 *                     처음 누르기까지 기다리는 시간과 다시 누르는 간격, 그 간격으로 누르는 횟수는 환경 값
 *                     SPWIN_FIRST_MS(1500), SPWIN_EVERY_MS(2500), SPWIN_MAX_CLICKS(6)로 바꿀 수 있어요 (창이 처음부터
 *                     있으면 곧바로 눌러요). 실행기가 알림 창으로 답하지 않은 채 그 횟수를 넘으면 제한 시간까지
 *                     10초(SPWIN_SLOW_MS)마다 눌러요 (알림 창을 닫으면 다시 처음 간격으로 눌러요).
 *                     SPWIN_NO_DIALOG=1이면 누른 뒤에 뜬 창을 누르지 않고, 그 창이 뜨면 곧바로 result=dialog (6)로 끝나요
 *                     (단추를 다시 누르지도 않아요). SPWIN_SKIP_IF_DIALOG=1이면 누르기 전부터 알림 창이 떠 있을 때 아무것도
 *                     누르지 않고 result=dialog (6)로 끝나요. SPWIN_DIALOG_SIZE=<W>x<H>이면 그 크기(±8)의 알림 창만 눌러요.
 *                     게임 프로세스가 뜬 뒤 게임 창을 기다리는 동안에는 실행기 본 창만 다시 숨겨요 (그때 뜬 다른 창은
 *                     사용자가 봐야 할 수도 있어서 그대로 둬요).
 *   spwin.exe /note <dx> <dy> [hide]
 *                     실행기에 떠 있는 알림 창(SPWIN_NOTE_SIZE 크기 ±8, 본 창보다 작은 보이는 창)의 (dx, dy)를 한 번 눌러요.
 *                     기기 사양 알림(DeviceCheckDialog, ‘기기가 요구 사양을 만족하지 않아요’)처럼 진행을 막지 않는 안내를
 *                     닫으려고 숨김 지기가 몇 초마다 불러요. 창마다 세 번까지만 눌러요 (창에 남긴 표시로 세요: 눌러도 안
 *                     닫히는 창을 계속 누르지 않게). hide를 붙이면 그 뒤에 /hide도 해요 (Wine 프로세스를 하나 덜 띄워요).
 *                     SPWIN_NOTE_SIZE가 없으면 아무것도 누르지 않아요. 누르면 event=note ms=… id=… n=… 줄을 내보내요.
 *                     /start도 SPWIN_NOTE_SIZE와 SPWIN_NOTE_AT="<dx> <dy>"가 있으면 그 창을 언제 떴든 그 자리에서 눌러 닫고,
 *                     SPWIN_SKIP_IF_DIALOG와 SPWIN_DIALOG_SIZE의 알림 창으로 치지 않아요 (처음 받기에서 사양 알림이 먼저 떠도 이어 가요).
 *   환경 값 SPWIN_SHOW_FLAG에 silverctl이 ‘실행기 보기’ 표시 파일 경로를 넘겨요. 그 파일이 있으면 사용자가 실행기를
 *   보는 중이라 어느 명령도 창을 숨기지 않아요.
 *   출력은 모두 UTF-8이에요 (창 제목에 한국어가 있어도 줄이 깨지지 않게).
 *
 * 빌드: x86_64-w64-mingw32-gcc -O2 -municode -mconsole -o spwin.exe spwin.c
 */
#include <windows.h>
#include <tlhelp32.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>

enum { LIST, HIDE, SHOW, PICK };
static int mode = LIST, count;
/* PICK: 본 창(가장 큰 창), 숨겨야 할 보이는 맨 위 창 수, 알림 창 후보(너무 작지 않은 창. 본 창보다 작은 것만 알림 창이에요) */
static HWND best; static LONG best_area; static int shown;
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

/* 프로세스 목록을 한 번 찍어서 실행기와 게임 프로세스 id를 모아요 (창마다 프로세스를 열어 보지 않게) */
#define MAX_PIDS 64
static DWORD launcher_ids[MAX_PIDS], game_ids[MAX_PIDS];
static int nlauncher, ngame;

static void snap_procs(void)
{
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    PROCESSENTRY32W pe = { sizeof(pe) };

    nlauncher = ngame = 0;
    if (snap == INVALID_HANDLE_VALUE) return;
    if (Process32FirstW(snap, &pe))
        do
        {
            if (name_in(pe.szExeFile, targets)) { if (nlauncher < MAX_PIDS) launcher_ids[nlauncher++] = pe.th32ProcessID; }
            else if (name_in(pe.szExeFile, games)) { if (ngame < MAX_PIDS) game_ids[ngame++] = pe.th32ProcessID; }
        } while (Process32NextW(snap, &pe));
    CloseHandle(snap);
}

static BOOL id_in(DWORD pid, const DWORD *ids, int n)
{
    for (int i = 0; i < n; i++)
        if (ids[i] == pid) return TRUE;
    return FALSE;
}

/* 한 줄을 UTF-8로 내보내요. wprintf는 한국어 같은 글자에서 멈춰서 줄이 끊기고 다음 줄과 붙어요. */
static void out(const wchar_t *fmt, ...)
{
    wchar_t w[1024]; char u[4096]; va_list ap;

    va_start(ap, fmt);
    _vsnwprintf(w, ARRAYSIZE(w), fmt, ap);
    va_end(ap);
    w[ARRAYSIZE(w) - 1] = 0;
    if (WideCharToMultiByte(CP_UTF8, 0, w, -1, u, sizeof(u), NULL, NULL) > 0) fputs(u, stdout);
    fflush(stdout);
}

static ULONGLONG unix_ms(void)
{
    FILETIME ft; ULARGE_INTEGER u;
    GetSystemTimeAsFileTime(&ft);
    u.LowPart = ft.dwLowDateTime; u.HighPart = ft.dwHighDateTime;
    return (u.QuadPart - 116444736000000000ULL) / 10000;
}

/* event=<what> ms=<지금> 한 줄. fmt가 있으면 그 값들을 뒤에 붙여요. */
static void event(const wchar_t *what, const wchar_t *fmt, ...)
{
    wchar_t tail[768] = L""; va_list ap;

    if (fmt)
    {
        va_start(ap, fmt);
        _vsnwprintf(tail, ARRAYSIZE(tail), fmt, ap);
        va_end(ap);
        tail[ARRAYSIZE(tail) - 1] = 0;
    }
    out(L"event=%ls ms=%I64u%ls%ls\n", what, unix_ms(), *tail ? L" " : L"", tail);
}

static int result(const wchar_t *what, int code)
{
    out(L"result=%ls\n", what);
    return code;
}

/* 사용자가 ‘실행기 보기’로 실행기를 보는 중인가요 (SPWIN_SHOW_FLAG가 가리키는 표시 파일이 있어요) */
static const wchar_t *show_flag;
static BOOL showing_now(void)
{
    return show_flag && *show_flag && GetFileAttributesW(show_flag) != INVALID_FILE_ATTRIBUTES;
}

/* /start용: 바뀔 때마다 event=shown을 남겨요 */
static BOOL user_showing(void)
{
    static BOOL was;
    BOOL now = showing_now();

    if (now != was) { event(L"shown", now ? L"on=1" : L"on=0"); was = now; }
    return now;
}

/* 게임시작(/start) 동안 실행기 창이 뜨고, 바뀌고(숨김·크기), 닫히는 것을 한 줄씩 남겨요. 어떤 알림 창이 떴고
   얼마 만에 숨겨졌는지 기록(logs/play-*.log)에서 볼 수 있어요. PICK이 보는 창(보이는 창과 우리가 숨긴 창)만 적어요. */
#define MAX_JOT 64
static struct { HWND w; LONG cw, ch; int vis; BOOL here; } jots[MAX_JOT];
static int njot; static BOOL jotting;

static void jot(HWND hwnd, int vis, BOOL owned, LONG cw, LONG ch)
{
    int k = 0;
    wchar_t title[128] = L"", cls[64] = L"";

    while (k < njot && jots[k].w != hwnd) k++;
    if (k == njot)
    {
        if (njot == MAX_JOT) return;
        jots[k].w = hwnd; jots[k].vis = -1; njot++;
    }
    jots[k].here = TRUE;
    if (jots[k].vis == vis && jots[k].cw == cw && jots[k].ch == ch) return;
    jots[k].vis = vis; jots[k].cw = cw; jots[k].ch = ch;
    GetWindowTextW(hwnd, title, ARRAYSIZE(title));   /* 다른 프로세스 창이라 메시지를 보내지 않고 바로 읽어요 */
    GetClassNameW(hwnd, cls, ARRAYSIZE(cls));
    event(L"wnd", L"id=%p vis=%d owned=%d size=%ldx%ld class=%ls title=[%ls]", (void *)hwnd, vis, owned, cw, ch, cls, title);
}

/* PICK이 끝나면 불러요: 이번에 보이지 않은 창은 닫힌 거예요 (실행기가 스스로 숨긴 창도요). 그 칸은 마지막 칸으로 채워요. */
static void jot_gone(void)
{
    for (int k = njot - 1; k >= 0; k--)
        if (jots[k].here) jots[k].here = FALSE;
        else { event(L"wnd", L"id=%p gone=1", (void *)jots[k].w); jots[k] = jots[--njot]; }
}

/* 숨긴 창에 표시를 남겨요. /show는 이 표시가 있는 창만 되살려요 (실행기가 스스로 숨긴 창은 그대로). */
static void hide_window(HWND hwnd)
{
    SetPropW(hwnd, L"spwin.hidden", (HANDLE)1);
    ShowWindowAsync(hwnd, SW_HIDE);
}

/* snap_procs() 다음에 불러요 */
static BOOL CALLBACK each_window(HWND hwnd, LPARAM unused)
{
    DWORD pid = 0;
    BOOL visible, owned;

    GetWindowThreadProcessId(hwnd, &pid);
    if (!id_in(pid, launcher_ids, nlauncher)) return TRUE;
    visible = IsWindowVisible(hwnd);
    /* 딸린 창(툴팁, 메뉴, 알림 창)은 주인 창을 따라가요. 숨기기·보이기는 맨 위 창만 다루고,
       본 창·알림 창 찾기(PICK)와 목록에는 보이는 딸린 창도 넣어요 (기기 사양 알림 같은 창이 딸린 창이에요). */
    owned = GetWindow(hwnd, GW_OWNER) || GetParent(hwnd);
    if (owned && (!visible || mode == HIDE || mode == SHOW)) return TRUE;

    switch (mode)
    {
    case LIST:
    {
        wchar_t title[256] = L"", cls[256] = L"";
        GetWindowTextW(hwnd, title, 256);
        GetClassNameW(hwnd, cls, 256);
        out(L"%p visible=%d hidden_by_us=%d class=%ls title=[%ls]\n", (void *)hwnd, visible, GetPropW(hwnd, L"spwin.hidden") != NULL, cls, title);
        count++;
        break;
    }
    case HIDE:
        if (visible) { hide_window(hwnd); count++; }
        break;
    case PICK:
        /* 보이는 창이나 우리가 숨긴 창 가운데 가장 큰 것이 본 창이에요 */
        if (visible || GetPropW(hwnd, L"spwin.hidden"))
        {
            RECT r; GetClientRect(hwnd, &r);
            LONG cw = r.right - r.left, ch = r.bottom - r.top, a = cw * ch;
            if (jotting) jot(hwnd, visible, owned, cw, ch);
            if (visible && !owned) shown++;
            if (a > best_area) { best_area = a; best = hwnd; }
            /* 알림 창 후보: 너무 작지 않은 창 (트레이·IME 창은 보이지 않아서 빠져요) */
            if (a >= 30000 && ncand < MAX_CAND) { cand[ncand] = hwnd; cand_area[ncand++] = a; }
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
    mode = m; count = ncand = shown = 0; best = NULL; best_area = 0;
    if (m == HIDE && showing_now()) return;   /* 사용자가 ‘실행기 보기’로 보는 중이면 숨기지 않아요 */
    EnumWindows(each_window, 0);
    if (m == PICK && jotting) jot_gone();
}

static void press(HWND w, double fx, double fy)
{
    RECT r; LPARAM at;

    GetClientRect(w, &r);
    at = MAKELPARAM((int)(fx * (r.right - r.left)), (int)(fy * (r.bottom - r.top)));
    PostMessageW(w, WM_MOUSEMOVE, 0, at);
    Sleep(80);
    PostMessageW(w, WM_LBUTTONDOWN, MK_LBUTTON, at);
    Sleep(80);
    PostMessageW(w, WM_LBUTTONUP, 0, at);
}

/* ---------- 게임시작 (/start, /wait, /gamewin) ---------- */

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
    if (!id_in(pid, game_ids, ngame)) return TRUE;
    GetClientRect(hwnd, &r);
    /* 게임 본 창만 셀게요 (작은 시작 그림 창은 빼요) */
    if (r.right - r.left < 800 || r.bottom - r.top < 450) return TRUE;
    game_win = hwnd; game_w = r.right - r.left; game_h = r.bottom - r.top;
    return FALSE;
}

/* snap_procs() 다음에 불러요 */
static BOOL find_game_window(void)
{
    game_win = NULL;
    if (ngame) EnumWindows(each_game_window, 0);
    return game_win != NULL;
}

static int wait_window(int seconds)
{
    ULONGLONG end = GetTickCount64() + (ULONGLONG)seconds * 1000;

    while (GetTickCount64() < end)
    {
        snap_procs(); enum_as(PICK);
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

/* 사양 알림 같은 진행을 막지 않는 창 (SPWIN_NOTE_SIZE, 누를 자리 note_x, note_y) */
static LONG note_w, note_h; static double note_x, note_y; static ULONGLONG note_at;
static BOOL is_note(HWND w)
{
    RECT r;
    if (note_w <= 0 || !IsWindowVisible(w)) return FALSE;
    GetClientRect(w, &r);
    return labs(r.right - r.left - note_w) <= 8 && labs(r.bottom - r.top - note_h) <= 8;
}
/* enum_as(PICK) 다음에 불러요. 알림 창마다 세 번까지, 0.5초 간격으로 눌러요 (창에 남긴 표시로 세요). 누른 창 수를 돌려줘요. */
static int press_notes(void)
{
    int n = 0;
    ULONGLONG now = GetTickCount64();

    if (note_at && now - note_at < 500) return 0;
    for (int i = 0; i < ncand; i++)
    {
        INT_PTR times;
        if (cand_area[i] >= best_area || !is_note(cand[i])) continue;
        times = (INT_PTR)GetPropW(cand[i], L"spwin.note");
        if (times >= 3) continue;
        SetPropW(cand[i], L"spwin.note", (HANDLE)(times + 1));
        press(cand[i], note_x, note_y); n++; note_at = now;
        event(L"note", L"id=%p n=%d", (void *)cand[i], (int)times + 1);
    }
    return n;
}

/* 알림 창마다: 처음 본 때가 게임 시작을 누른 뒤였는지, 몇 번 눌렀는지, 마지막으로 누른 때 */
#define MAX_NOTES 32
static struct { HWND w; BOOL after_click; int presses; ULONGLONG at; } notes[MAX_NOTES];
static int nnotes;

/* 이번에 누를 알림 창: 게임 시작을 누른 뒤에 뜬 창만, 창마다 세 번까지 0.5초 간격으로 (*nth: 그 창을 몇 번째로 누르는지) */
static LONG want_w, want_h;   /* SPWIN_DIALOG_SIZE (예: 544x354). 없으면 크기를 보지 않아요 */
static HWND note_to_press(int clicks, ULONGLONG now, int *nth)
{
    HWND pick = NULL;

    for (int i = 0; i < ncand; i++)
    {
        int k = 0;
        if (cand_area[i] >= best_area || is_note(cand[i])) continue;
        if (want_w > 0)   /* SPWIN_DIALOG_SIZE: 이 크기(±8)의 창만 눌러요 */
        {
            RECT r; GetClientRect(cand[i], &r);
            if (labs(r.right - r.left - want_w) > 8 || labs(r.bottom - r.top - want_h) > 8) continue;
        }
        while (k < nnotes && notes[k].w != cand[i]) k++;
        if (k == nnotes)
        {
            if (nnotes == MAX_NOTES) continue;
            notes[k].w = cand[i]; notes[k].after_click = clicks > 0; notes[k].presses = 0; notes[k].at = 0; nnotes++;
        }
        if (!pick && notes[k].after_click && notes[k].presses < 3 && now - notes[k].at >= 500)
        {
            pick = cand[i]; *nth = ++notes[k].presses; notes[k].at = now;
        }
    }
    return pick;
}

static int start(double sx, double sy, double dx, double dy, int seconds, const wchar_t *dl_dir)
{
    ULONGLONG t0 = GetTickCount64(), end = t0 + (ULONGLONG)seconds * 1000, seen = 0, last = 0, gone = 0, dl_at = t0, pick_at = 0, now;
    int first = env_int(L"SPWIN_FIRST_MS", 1500), every = env_int(L"SPWIN_EVERY_MS", 2500);
    int max_clicks = env_int(L"SPWIN_MAX_CLICKS", 6), slow = env_int(L"SPWIN_SLOW_MS", 10000), clicks = 0, dialogs = 0;
    int no_dialog = env_int(L"SPWIN_NO_DIALOG", 0), skip_if_dialog = env_int(L"SPWIN_SKIP_IF_DIALOG", 0);   /* 1이면 뒤에 뜬 창도 누르지 않아요 (처음 받기: 그 창이 무엇인지 아직 몰라요) */
    int unanswered = 0;   /* 알림 창이 뜨지 않은 채 누른 횟수 (알림 창이 뜨면 실행기가 답한 거라 다시 세요) */
    BOOL showing;
    HWND main_win = NULL;   /* 게임 시작을 누르는 실행기 본 창 */
    /* 받는 폴더가 처음에 어땠는지 (-1: 없음). 받다 만 폴더가 그대로 남아 있는 건 받는 중이 아니에요. */
    LONGLONG dl0 = dl_dir ? dir_bytes(dl_dir) : -1, dl;

    jotting = TRUE;
    for (;;)
    {
        now = GetTickCount64();
        snap_procs();
        if (ngame > 0) { event(L"game", L"n=%d", ngame); break; }
        if (dl_dir && now - dl_at >= 500)
        {
            dl_at = now;
            if ((dl = dir_bytes(dl_dir)) >= 0 && dl != dl0) return result(L"download", 4);
        }
        if (now > end) return result(seen ? L"nogame" : L"nowindow", 1);
        enum_as(PICK);
        showing = user_showing();
        if (best && !seen)
        {
            /* 처음부터 떠 있던 실행기(미리 켜 둔 것)는 준비가 끝났으니 바로 눌러요 */
            seen = now;
            if (now - t0 < 300) first = 0;
            event(L"window", NULL);
        }
        /* 사용자가 ‘실행기 보기’로 창을 열어 둔 동안에도 게임 시작은 눌러요 (숨기지만 않아요). 실행기가 검증 같은 일을
           하느라 단추가 잠깐 바뀌어 있다가 다시 ‘게임 시작’이 되면, 보고 있던 사람이 따로 누르지 않아도 이어서 켜지게.
           창을 보는 동안에는 느린 간격(10초)으로만 눌러요. */
        if (best)
        {
            int nth = 0;
            HWND note;
            if (press_notes()) { Sleep(100); continue; }   /* 사양 알림을 먼저 닫아요 (닫힌 뒤에 다시 살펴요) */
            note = note_to_press(clicks, now, &nth);
            ULONGLONG gap = !showing && unanswered < max_clicks && dl0 < 0 ? (ULONGLONG)every : (ULONGLONG)slow;
            main_win = best;
            /* 누르기 전부터 떠 있는 창(사용자가 열어 둔 설치 경로 창 같은)이 있으면 누르지 않고 끝내요 (SPWIN_SKIP_IF_DIALOG).
               큰 단추를 다시 누르면 그 창을 닫은 사람에게 창이 곧바로 다시 떠요. */
            if (clicks == 0 && skip_if_dialog)
                for (int i = 0; i < ncand; i++)
                    if (cand_area[i] < best_area && !is_note(cand[i]))
                    {
                        event(L"dialog", L"id=%p n=0 before=1", (void *)cand[i]);
                        return result(L"dialog", 6);
                    }
            if (shown && !showing) enum_as(HIDE);   /* 실행기가 창을 다시 띄워도 곧바로 숨겨요 */
            if (note && no_dialog)
            {
                event(L"dialog", L"id=%p n=0", (void *)note);   /* 누르지 않고 끝내요: 그 창은 사용자가 봐요 */
                return result(L"dialog", 6);
            }
            if (note && dialogs < 10)
            {
                press(note, dx, dy); dialogs++; last = now;
                if (nth == 1) unanswered = 0;   /* 새 알림 창은 실행기가 답한 거예요 (같은 창을 다시 누른 건 빼요) */
                event(L"dialog", L"id=%p n=%d", (void *)note, nth);
            }
            else if (now - seen >= (ULONGLONG)first && (clicks == 0 || now - last >= gap))
            {
                press(main_win, sx, sy); clicks++; unanswered++; last = now;
                event(L"click", L"n=%d id=%p", clicks, (void *)main_win);
            }
        }
        Sleep(100);
    }
    /* 게임 창이 보일 때까지 (게임이 꺼지면 바로 알려요). 그동안 실행기가 본 창을 다시 띄우면 숨겨요. 게임이 한창 뜨는
       중이라 Wine에 덜 묻게 창 기록은 0.5초마다만 해요. */
    end = GetTickCount64() + 90000;
    for (;;)
    {
        now = GetTickCount64();
        snap_procs();
        if (now - pick_at >= 500) { pick_at = now; enum_as(PICK); }
        if (!user_showing() && IsWindowVisible(main_win)) hide_window(main_win);
        if (find_game_window()) { event(L"gamewin", L"size=%ldx%ld", game_w, game_h); return result(L"ok", 0); }
        if (ngame == 0) { if (!gone) gone = now; else if (now - gone >= 3000) return result(L"gameexit", 5); }
        else gone = 0;
        if (now > end) return result(L"nogamewin", 3);
        Sleep(100);
    }
}

int wmain(int argc, wchar_t **argv)
{
    int m = LIST;

    show_flag = _wgetenv(L"SPWIN_SHOW_FLAG");
    {
        const wchar_t *ds = _wgetenv(L"SPWIN_DIALOG_SIZE");
        if (ds && swscanf(ds, L"%ldx%ld", &want_w, &want_h) != 2) want_w = want_h = 0;
        ds = _wgetenv(L"SPWIN_NOTE_SIZE");
        if (ds && swscanf(ds, L"%ldx%ld", &note_w, &note_h) != 2) note_w = note_h = 0;
        ds = _wgetenv(L"SPWIN_NOTE_AT");
        if (!ds || swscanf(ds, L"%lf %lf", &note_x, &note_y) != 2) note_w = note_h = 0;   /* /start: 자리가 없으면 누르지 않아요 */
    }
    if (argc > 6 && !_wcsicmp(argv[1], L"/start"))
        return start(_wtof(argv[2]), _wtof(argv[3]), _wtof(argv[4]), _wtof(argv[5]), _wtoi(argv[6]), argc > 7 ? argv[7] : NULL);
    if (argc > 2 && !_wcsicmp(argv[1], L"/wait")) return wait_window(_wtoi(argv[2]));
    snap_procs();
    if (argc > 3 && !_wcsicmp(argv[1], L"/note"))
    {
        int n;
        const wchar_t *ns = _wgetenv(L"SPWIN_NOTE_SIZE");
        if (!ns || swscanf(ns, L"%ldx%ld", &note_w, &note_h) != 2) note_w = note_h = 0;
        note_x = _wtof(argv[2]); note_y = _wtof(argv[3]);
        enum_as(PICK);
        n = press_notes();
        if (argc > 4 && !_wcsicmp(argv[4], L"hide")) enum_as(HIDE);
        return n ? 0 : 1;
    }
    if (argc > 1 && !_wcsicmp(argv[1], L"/gamewin"))
    {
        if (!find_game_window()) { out(L"gamewin=none\n"); return 1; }
        out(L"gamewin=%ldx%ld\n", game_w, game_h);
        return 0;
    }
    if (argc > 1 && !_wcsicmp(argv[1], L"/closegame"))
    {
        if (!find_game_window()) { out(L"closegame=none\n"); return 1; }
        PostMessageW(game_win, WM_CLOSE, 0, 0);
        out(L"closegame=sent\n");
        return 0;
    }
    if (argc > 1 && !_wcsicmp(argv[1], L"/hide")) m = HIDE;
    else if (argc > 1 && !_wcsicmp(argv[1], L"/show")) m = SHOW;
    enum_as(m);
    if (m != LIST) out(L"windows=%d\n", count);
    return count ? 0 : 1;
}
