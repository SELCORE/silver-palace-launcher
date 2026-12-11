/* spwin.exe: 실버 팰리스 공식 실행기 창을 숨기거나 다시 보여줘요. silverctl.sh가 Wine 안에서 불러요.
 *
 * 공식 실행기(SilverPalaceLauncherGlobal.exe)는 게임 받기와 패치에만 뒤에서 쓰고, 화면은 맥 런처만 보이게 해요.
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
 *
 * 빌드: x86_64-w64-mingw32-gcc -O2 -municode -mconsole -o spwin.exe spwin.c
 */
#include <windows.h>
#include <tlhelp32.h>
#include <stdio.h>
#include <wchar.h>

enum { LIST, HIDE, SHOW, PICK };
static int mode = LIST, count;
static HWND best, small; static LONG best_area, small_area;

static const wchar_t *targets[] = { L"SilverPalaceLauncherGlobal.exe", L"Launcher.exe", NULL };

static BOOL is_target_name(const wchar_t *name)
{
    for (int i = 0; targets[i]; i++)
        if (!_wcsicmp(name, targets[i])) return TRUE;
    return FALSE;
}

static BOOL is_target(DWORD pid)
{
    HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    wchar_t path[MAX_PATH];
    DWORD n = MAX_PATH;
    BOOL ok = FALSE;

    if (!p) return FALSE;
    if (QueryFullProcessImageNameW(p, 0, path, &n))
    {
        const wchar_t *base = wcsrchr(path, L'\\');
        ok = is_target_name(base ? base + 1 : path);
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
    if (!is_target(pid)) return TRUE;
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
            if (a >= 30000 && (!small || a < small_area)) { small_area = a; small = hwnd; }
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

static int count_procs(void)
{
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    PROCESSENTRY32W pe = { sizeof(pe) };
    int n = 0;

    if (snap == INVALID_HANDLE_VALUE) return 0;
    if (Process32FirstW(snap, &pe))
        do { if (is_target_name(pe.szExeFile)) n++; } while (Process32NextW(snap, &pe));
    CloseHandle(snap);
    return n;
}

static int click(double fx, double fy, BOOL dialog)
{
    RECT r; LPARAM at; int x, y;

    mode = PICK; EnumWindows(each_window, 0);
    if (dialog) best = (small && small_area < best_area) ? small : NULL;
    if (!best) { wprintf(L"clicked=none\n"); return 1; }
    GetClientRect(best, &r);
    x = (int)(fx * (r.right - r.left)); y = (int)(fy * (r.bottom - r.top));
    at = MAKELPARAM(x, y);
    PostMessageW(best, WM_MOUSEMOVE, 0, at);
    Sleep(80);
    PostMessageW(best, WM_LBUTTONDOWN, MK_LBUTTON, at);
    Sleep(80);
    PostMessageW(best, WM_LBUTTONUP, 0, at);
    wprintf(L"clicked=%d,%d size=%ldx%ld\n", x, y, r.right - r.left, r.bottom - r.top);
    return 0;
}

int wmain(int argc, wchar_t **argv)
{
    if (argc > 3 && !_wcsicmp(argv[1], L"/click")) return click(_wtof(argv[2]), _wtof(argv[3]), FALSE);
    if (argc > 3 && !_wcsicmp(argv[1], L"/dialog")) return click(_wtof(argv[2]), _wtof(argv[3]), TRUE);
    if (argc > 1 && !_wcsicmp(argv[1], L"/count")) { wprintf(L"procs=%d\n", count_procs()); return 0; }
    if (argc > 1 && !_wcsicmp(argv[1], L"/hide")) mode = HIDE;
    else if (argc > 1 && !_wcsicmp(argv[1], L"/show")) mode = SHOW;
    EnumWindows(each_window, 0);
    if (mode != LIST) wprintf(L"windows=%d\n", count);
    return count ? 0 : 1;
}
