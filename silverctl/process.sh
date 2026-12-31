# shellcheck shell=bash
# process: finding our own processes (game, official launcher, wineserver) and nobody else's

# 게임과 공식 실행기는 명령줄로 찾아요. 이름이 인자에 들어 있을 뿐인 다른 프로그램(터미널, 편집기, grep)을 게임으로 보지 않게
# 명령줄의 앞부분도 봐요. Wine 프로그램의 명령줄은 셋 중 하나로 시작해요 (맥 2026-12-27에 모은 것):
#   C:\…  C:/…            공식 실행기가 켠 것 (경로에 빈칸이 있어도 따옴표는 없어요)
#   /Users/…/이름.exe     맥 경로로 켠 것
#   …/wine <경로>.exe     막 켜져서 아직 Wine 로더인 것 (…/wine.app/Contents/MacOS/wine 처럼 임시 폴더에 있기도 해요)
EXE_AT='^"?([A-Za-z]:[\\/].*|/(Users|Volumes|System|private|var|tmp|home)/([^ ]| [^/])*/|/([^ ]| [^/-])*/wine[a-z0-9-]* "?(/|[A-Za-z]:[\\/]).*)'
LAUNCHER_PAT="$EXE_AT"'(SilverPalace(Launcher|Monitor)Global\.exe|SilverPalaceLauncherGlobal.Launcher\.exe)'
res_exe() { # <이름>  앱에 함께 든 Windows 도우미 (앱 안에서는 이 스크립트 옆, 저장소에서는 build/ 아래)
  local d f; d="$(cd "$(dirname "$SELF")" && pwd)"
  for f in "$d/$1" "$d/build/app.noindex/Silver Palace Launcher.app/Contents/Resources/$1"; do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  return 1
}
spwin_exe() { res_exe spwin.exe; }
# ‘실행기 보기’ 표시 파일 경로도 넘겨요: 사용자가 실행기를 보는 중이면 spwin이 숨기지 않아요 (확인과 숨기기 사이에 누른 경우도)
spwin() { local e; e="$(spwin_exe)" || return 2; SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" "$@" 2>/dev/null | LC_ALL=C tr -d '\r'; return "${PIPESTATUS[0]}"; }
GAME_PAT="$EXE_AT"'SilverPalaceClient(-Win64-Shipping)?\.exe'
GAME_WINDOW_PAT="$EXE_AT"'SilverPalaceClient-Win64-Shipping\.exe'; GAME_STARTER_PAT="$EXE_AT"'SilverPalaceClient\.exe'
# 한 번에 찾기: pgrep 한 번이 맥에서 12ms쯤이라, 몇 초마다 도는 status와 download-status는 처음에 proc_snap으로 게임,
# 공식 실행기, 이 런처의 wineserver를 한 번에 찾아 두고, game_up, launcher_pids, launcher_up, wine_running, procs_named가
# 그걸 봐요. 찾아 둔 건 1~2초만 믿어요 (SECONDS: 이 스크립트가 켜진 뒤 흐른 초). 그래서 오래 도는 명령과, 무언가를
# 끄기 전의 확인은 예전처럼 그때그때 다시 찾아요.
PROC_AT=-100; PROC_GAME=0; PROC_LAUNCHERS=""; PROC_WINE=0
proc_list() { # <패턴>  <( ) 안에서만 불러요 (exec가 셸을 갈아 끼워요). "pid 명령줄" 줄들 (명령줄까지 찍는 pgrep 옵션이 맥은 -lf, 리눅스는 -af예요)
  case "$OSTYPE" in darwin*) exec pgrep -lf "$1" 2>/dev/null ;; *) exec pgrep -af "$1" 2>/dev/null ;; esac
}
proc_snap() {
  local CORE_FACTS=""   # 부른 쪽이 모으던 값을 건드리지 않아요
  if core_on; then
    core_fact game_pattern "$GAME_PAT"; core_fact launcher_pattern "$LAUNCHER_PAT"
    proc_take < <(core_answer processes proc_lines)
  else proc_look; fi
  PROC_AT=$SECONDS
}
proc_lines() { # 찾은 것을 줄로 (Swift 판: core/Processes.swift)
  local p; proc_look
  echo "game=$PROC_GAME"; echo "wine=$PROC_WINE"
  for p in $(printf '%s' "$PROC_LAUNCHERS" | sort -n); do echo "launcher=$p"; done
}
proc_take() { # proc_lines의 줄을 PROC_* 변수로
  local l
  PROC_GAME=0; PROC_LAUNCHERS=""; PROC_WINE=0
  while IFS= read -r l; do
    case "$l" in game=*) PROC_GAME="${l#*=}" ;; wine=*) PROC_WINE="${l#*=}" ;; launcher=*) PROC_LAUNCHERS="$PROC_LAUNCHERS${l#*=}"$'\n' ;; esac
  done
}
proc_look() {
  local pid args real base mid lib
  PROC_GAME=0; PROC_LAUNCHERS=""; PROC_WINE=0; real=""
  while read -r pid args; do
    [[ "$pid" =~ ^[0-9]+$ ]] || continue
    # launcher_pids처럼: 게임 이름에도 맞는 프로세스는 게임이에요
    if [[ "$args" =~ $GAME_PAT ]]; then PROC_GAME=1
    elif [[ "$args" =~ $LAUNCHER_PAT ]]; then PROC_LAUNCHERS="$PROC_LAUNCHERS$pid"$'\n'; fi
    case "$args" in *bin/wineserver*)   # wine_running의 패턴을 풀어 쓴 것. 진짜 경로는 wineserver가 보일 때만 구해요
      [ -n "$real" ] || real="$(home_real)/wine"
      for base in "$WINE_DIR" "$real"; do for mid in "" "wine.app/Contents/SharedSupport/wine/"; do for lib in "" "lib/wine/../../"; do
        case "$args" in *"$base/$mid${lib}bin/wineserver"*) PROC_WINE=1 ;; esac
      done; done; done ;;
    esac
  done < <(proc_list 'SilverPalace(Client|Launcher|Monitor)|bin/wineserver')   # 이름만으로 먼저 추려요: 긴 패턴은 pgrep이 모든 프로세스에 대 보느라 맥에서 10ms쯤 더 걸렸어요
}
proc_fresh() { [ $((SECONDS - PROC_AT)) -le 1 ]; }
procs_named() { if proc_fresh; then [ "$PROC_GAME" = 1 ] || [ -n "$PROC_LAUNCHERS" ]; else pgrep -f "$GAME_PAT|$LAUNCHER_PAT" >/dev/null 2>&1; fi; }   # 게임이나 실행기 이름의 프로세스가 하나라도 있나요
# 공식 실행기 프로세스. 명령줄이 게임 패턴에도 맞는 프로세스(게임)는 빼요.
launcher_pids() {
  local p g
  if proc_fresh; then printf '%s' "$PROC_LAUNCHERS"; return 0; fi
  g=" $(pgrep -f "$GAME_PAT" 2>/dev/null | tr '\n' ' ' || true)"
  for p in $(pgrep -f "$LAUNCHER_PAT" 2>/dev/null || true); do
    case "$g" in *" $p "*) ;; *) echo "$p" ;; esac
  done
}
launcher_up() { if proc_fresh; then [ -n "$PROC_LAUNCHERS" ]; else [ -n "$(launcher_pids)" ]; fi; }
# 이 런처의 Wine에서 도는 프로세스인가요? 작업 폴더가 이 prefix 안이거나 (보통), 이 런처의 Wine 파일을 올려 쓰고 있으면요
# (설치 프로그램이 다운로드 폴더에서 띄운 실행기는 작업 폴더가 거기일 수 있어요). CrossOver 같은 다른 Wine은 둘 다 아니에요
pid_ours() { # <pid>
  local real; wine_pid_in_prefix "$1" && return 0
  real="$(home_real)/wine/"
  [ "$(timed 3 env LC_ALL=en_US.UTF-8 lsof -a -p "$1" -d txt -Fn 2>/dev/null | grep -cE "^n($(re_escape "$WINE_DIR/")|$(re_escape "$real"))" || true)" -gt 0 ]
}
launcher_ours() { local p; for p in $(launcher_pids); do pid_ours "$p" && return 0; done; return 1; }   # 이 런처의 Wine에서 도는 실행기만
game_up() { if proc_fresh; then [ "$PROC_GAME" = 1 ]; else pgrep -f "$GAME_PAT" >/dev/null 2>&1; fi; }
# wineserver가 먼저 없어지면(강제 종료, 튕김) 그 Wine의 프로그램들은 스스로 안 꺼지고 계속 남아요 (sp16에서 9개가 11분 넘게, 맥 2026-12-28).
# 이 런처의 Wine으로 돈 것만 골라요. macOS의 ps는 다른 프로세스의 환경 변수(WINEPREFIX)를 보여 주지 않고 (맥 2026-12-12), 이름에 .exe가
# 없는 것도 있어요 (cmd가 켠 ping, 맥 2026-12-28). 그래서 이름은 안 보고, Wine 프로세스가 모두 메모리에 올리는 두 파일(ntdll.so와
# locale.nls)을 이 런처의 Wine 폴더에서 올린 것을 찾아요. 읽기만 하는 다른 프로그램(압축, 검색)은 둘을 함께 올리지 않아요.
# 업데이트 전에 켜진 것은 비켜 둔 이전 Wine 폴더의 파일을 올리고 있어요.
wine_orphans() { # [이보다 오래된 것만, 초]  찍기만 해요 (한 줄에 pid 하나)
  local d f p files=()
  for d in "$APP_HOME/wine" "$APP_HOME/wine-previous" "$APP_HOME/.runtime-old"; do
    for f in "$d"/{,wine.app/Contents/SharedSupport/wine/}{lib/wine/*-unix/ntdll.so,share/wine/nls/locale.nls}; do
      [ ! -f "$f" ] || files+=("$f")
    done
  done
  [ ${#files[@]} -gt 0 ] || return 0
  # 올린 파일은 맥에서 txt, 리눅스에서 mem으로 나와요. 한 번만 물어서 다른 Wine의 프로그램이 많아도 느려지지 않아요
  for p in $(timed 5 env LC_ALL=en_US.UTF-8 lsof -a -u "$(id -u)" -d txt,mem -Fpn -- "${files[@]}" 2>/dev/null | awk '
    /^p/ { pid = substr($0, 2); so = nls = 0 }
    /\/ntdll\.so$/ { so = 1 }
    /\/locale\.nls$/ { nls = 1 }
    so && nls && !seen[pid]++ { print pid }' || true); do
    [ -z "${1:-}" ] || [ "$(pid_age "$p")" -ge "$1" ] || continue
    echo "$p"
  done
  return 0
}
wine_orphans_kill() { local p; for p in $(wine_orphans); do kill -KILL "$p" 2>/dev/null || true; done; }
# Wine을 새로 켜기 전에 불러요. 막 켜지는 Wine의 프로그램은 wineserver보다 먼저 보일 수 있어서 1분 넘은 것만 끄고, 찾는 사이
# wineserver가 떴으면 그만둬요. 게임이 보이면 아무것도 안 해요
WINE_ORPHAN_AGE=60
wine_orphans_clear() {
  local p found
  PROC_AT=-9   # 조금 전에 본 목록 말고 지금을 봐요
  if game_up || wine_running; then return 0; fi
  found="$(wine_orphans "$WINE_ORPHAN_AGE")"
  if [ -z "$found" ] || wine_running; then return 0; fi
  for p in $found; do kill -KILL "$p" 2>/dev/null || true; done
}
# <파일>에 한 줄에 하나씩 적힌 pid 가운데 살아 있는 게 있나요
pid_file_alive() {
  local p
  [ -f "$1" ] || return 1
  while read -r p || [ -n "$p" ]; do [[ "$p" =~ ^[0-9]+$ ]] && kill -0 "$p" 2>/dev/null && return 0; done < "$1" 2>/dev/null
  return 1
}
game_pid() { # 게임 창을 가진 프로세스 (Shipping exe, 없으면 맨 위 exe)
  local p=""
  read -r p < <(exec pgrep -f "$GAME_WINDOW_PAT" 2>/dev/null) || true
  [ -n "$p" ] || read -r p < <(exec pgrep -f "$GAME_STARTER_PAT" 2>/dev/null) || true
  echo "$p"
}
# 게임 프로세스가 뜬 지 몇 초 됐나요 (없으면 0). ps의 etime은 [[일-]시:]분:초예요.
game_age() { pid_age "$(game_pid)"; }
pid_age() { # <pid>  뜬 지 몇 초 (없으면 0)
  local p="$1"
  [ -n "$p" ] || { echo 0; return 0; }
  ps -o etime= -p "$p" 2>/dev/null | awk -F'[-:]' '{ n = NF; s = $n + 60 * $(n-1); if (n > 2) s += 3600 * $(n-2); if (n > 3) s += 86400 * $(n-3); print s + 0; f = 1 } END { if (!f) print 0 }'
}
front_pid() { lsappinfo info -only pid "$(lsappinfo front 2>/dev/null)" 2>/dev/null | awk -F= '{gsub(/[^0-9]/, "", $2); print $2; exit}' || true; }

# 게임 창이 뜨기 전에 메모리가 끝없이 늘면 macOS가 앱을 멈추고 강제로 끄기 전에 게임을 꺼요. 감시꾼(play-watch)이 게임 창을
# 볼 때까지 MEM_GUARD_EVERY초마다 재요. 재는 것은 이 런처의 Wine으로 도는 프로세스 모두(게임, 공식 실행기, wineserver,
# Wine 서비스)의 메모리 합이에요. 값은 Activity Monitor의 '메모리'와 같은 것(압축되거나 스왑으로 나간 몫, 그래픽 메모리까지)
# 이라 top으로 재요. RSS는 그 절반도 안 될 때가 있어요 (맥에서 잰 값: 541MB 대 224MB).

# 명령이 <초> 안에 끝나지 않으면 끄고 실패(124)로 쳐요. macOS에는 timeout 명령이 없어요. lsof는 응답 없는 네트워크 디스크가
# 붙어 있으면 멈출 수 있고, 메모리가 모자라면 무엇이든 느려져서, 지킴이가 그 때문에 서 있지 않게 해요.
timed() { # <초> <명령…>
  local t="$1" p i; shift
  "$@" & p=$!
  for ((i = 0; i < t * 5 + 4; i++)); do kill -0 "$p" 2>/dev/null || break; if [ $i -lt 4 ]; then sleep 0.05; else sleep 0.2; fi; done
  if kill -0 "$p" 2>/dev/null; then kill_tree "$p"; wait "$p" 2>/dev/null || true; return 124; fi
  wait "$p"
}
# timed에 넘긴 것이 우리 함수면 진짜 프로그램은 그 아래에 있어요: 위만 끄면 멈춘 Wine 명령이 뒤에 남아요
kill_tree() { # <pid>
  local c; for c in $(pgrep -P "$1" 2>/dev/null || true); do kill_tree "$c"; done
  kill -KILL "$1" 2>/dev/null || true
}
# 실패해도 부른 명령은 이어 갈 일을 따로 돌려요. 끝 코드는 APART_RC에 둬요. if나 || 안에서 부르면 안 돼요: 그 안에서는
# set -e가 꺼져서 실패한 줄을 지나쳐 버려요. 앱의 멈추기는 안에서 도는 것까지 같이 꺼요
APART_RC=0
apart() { # <함수> [인자…]
  local i
  ( "$@" ) & i=$!
  # shellcheck disable=SC2064  # 지금 번호를 적어 둬요
  trap "kill_tree $i; exit 143" HUP INT TERM
  APART_RC=0; wait "$i" || APART_RC=$?
  trap - HUP INT TERM
}
# Wine이 이 Windows 환경(prefix)에 만든 서버 폴더: /tmp/.wine-<uid>/server-<장치 번호 16진>-<inode 16진>
wine_server_dir() {
  local di
  di="$(stat -L -f '%d %i' "$PREFIX" 2>/dev/null)" || return 1
  # shellcheck disable=SC2086  # 숫자 두 개로 나눠 넘겨요
  printf '/tmp/.wine-%s/server-%x-%x\n' "$(id -u)" $di
}
# 이 런처의 Wine 프로세스 (한 줄에 pid 하나). Windows 프로그램은 ps에 C:\… 이름으로 보이고 실행 파일도 임시 폴더의 복사본이라
# 경로로는 못 찾아요. 그래서 두 가지로 찾아 합쳐요: 서버 폴더를 열고 있는 프로세스와, 런타임의 locale.nls를 올린 프로세스
# (Wine 프로세스는 모두 올려요). 둘 다 이 런처의 것만 잡아서 다른 Wine(CrossOver 같은)의 프로세스는 섞이지 않아요.
# both를 주면 두 방법 모두에 잡힌 것만 찍어요 (이름을 보지 않고 꺼야 할 때: 그 파일을 잠깐 읽던 다른 프로그램은 빠져요).
wine_pids_lsof() { # [both]
  local srv nls="$WINE_DIR/share/wine/nls/locale.nls"
  srv="$(wine_server_dir || true)"
  {
    if [ -n "$srv" ] && [ -d "$srv" ]; then timed 5 lsof -t +d "$srv" 2>/dev/null || true; fi
    if [ -f "$nls" ]; then timed 5 lsof -t -- "$nls" 2>/dev/null || true; fi
  } | awk -v need="${1:+2}" '/^[0-9]+$/ && ++n[$1] == (need ? need : 1)' || true
}
# 프로세스 하나의 작업 폴더가 이 런처의 프리픽스 안인가요 (Wine의 Windows 프로그램은 drive_c 아래에서 돌아요).
# lsof 전체 검색이 답하지 않았을 때 게임 프로세스를 하나씩 확인하는 데 써요.
wine_pid_in_prefix() { # <pid>
  local pr; pr="$(home_real)/prefix"
  timed 3 env LC_ALL=en_US.UTF-8 lsof -a -p "$1" -d cwd -Fn 2>/dev/null | grep -F "n$pr/" >/dev/null
}
# 메모리를 잴 프로세스: 위 목록에 확인된 게임 프로세스를 더한 것. 확인된 게임이 하나도 없으면 (lsof가 답하지 않았어요)
# 명령줄로 찾은 것을 더해서 게임은 꼭 재요.
wine_pids_all() { # [wine_pids_lsof가 찍은 pid들 [game_pids_wine이 찍은 pid들]]
  local lw="${1-}" gm="${2-}"
  [ $# -gt 0 ] || lw="$(wine_pids_lsof)"
  [ $# -gt 1 ] || gm="$(game_pids_wine "$lw")"
  [ -n "$gm" ] || gm="$(pgrep -f "$GAME_PAT" 2>/dev/null || true)"
  printf '%s\n%s\n' "$lw" "$gm" | awk '/^[0-9]+$/ && !seen[$1]++'
}
# 신호를 보내도 되는 게임 프로세스: 명령줄이 게임이면서 이 런처의 Wine 프로세스로 확인된 것만 (위 목록에 있거나, 작업
# 폴더가 이 런처의 프리픽스 안). 명령줄에 게임 이름이 들어간 다른 프로세스(터미널에서 친 명령, 다른 Wine의 게임)는
# 멈추거나 끄지 않아요.
game_pids_wine() { # <wine_pids_lsof가 찍은 pid들>
  local w p; w=" $(echo $1 | tr '\n' ' ') "
  for p in $(pgrep -f "$GAME_PAT" 2>/dev/null || true); do
    case "$w" in
      *" $p "*) echo "$p" ;;
      *) if wine_pid_in_prefix "$p"; then echo "$p"; fi ;;
    esac
  done
  return 0
}

# 게임(약 42GB)이 든 데이터 폴더를 외장 SSD 같은 다른 디스크로 옮기고, 원래 자리에는 그곳을 가리키는 링크를 둬요.
home_real() { (cd "$APP_HOME" 2>/dev/null && pwd -P) || echo "$APP_HOME"; }
re_escape() { printf '%s' "$1" | sed 's/[][\.*^$+?(){}|]/\\&/g'; }
wine_running() { # 이 런처의 Wine(wineserver)이 떠 있나요? 데이터 폴더를 옮겼으면 진짜 경로로도 찾아요
  local a b
  if proc_fresh; then [ "$PROC_WINE" = 1 ]; return; fi
  a="$(re_escape "$WINE_DIR")"; b="$(re_escape "$(home_real)/wine")"
  # arm64 시험판 Wine은 wine.app/Contents/SharedSupport/wine/ 아래에 있어요 (맥 2026-12-19)
  pgrep -f "($a|$b)/(wine\.app/Contents/SharedSupport/wine/)?(lib/wine/\.\./\.\./)?bin/wineserver" >/dev/null 2>&1
}
