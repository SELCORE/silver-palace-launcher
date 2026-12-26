# shellcheck shell=bash
# install: the official installer, finding or linking the game, first setup

# 런처가 받아 둔 공식 설치 파일(데이터 폴더의 cache/installer)을 찾아요. 가장 최근 것 하나.
# 다운로드 폴더와 바탕화면은 보지 않아요: 상태를 볼 때마다 읽으면 macOS가 런처를 켤 때마다(새 버전마다) 접근 권한을 물어요.
# 사용자가 직접 받은 설치 파일은 ‘설치 파일로 설치…’에서 고르면 돼요.
installer_any() { # 받아 둔 설치 파일이 하나라도 있나요 (없으면 installer_find가 find를 띄울 일도 없어요)
  local f
  for f in "$INSTALLER_DIR"/*.[eE][xX][eE] "$INSTALLER_DIR"/*/*.[eE][xX][eE] "$INSTALLER_DIR"/.*.[eE][xX][eE] "$INSTALLER_DIR"/.*/*.[eE][xX][eE]; do
    if [ -e "$f" ]; then return 0; fi
  done
  return 1
}
installer_find() {
  local f n t best="" bt=0
  if [ -d "$INSTALLER_DIR" ]; then
    while IFS= read -r -d '' f; do
      # 맥 파일 이름의 한글은 자모가 풀린(NFD) 꼴이라 맞추기 전에 모아 써요
      n="$(basename "$f" | iconv -f UTF-8-MAC -t UTF-8 2>/dev/null || basename "$f")"
      n="$(printf '%s' "$n" | tr '[:upper:]' '[:lower:]')"
      case "$n" in
        *silver*palace*|*실버*팰리스*|elementa*)
          t="$(stat -f%m "$f" 2>/dev/null || echo 0)"
          if [ "$t" -gt "$bt" ]; then bt="$t"; best="$f"; fi ;;
      esac
    done < <(find "$INSTALLER_DIR" -maxdepth 2 -type f -iname '*.exe' -print0 2>/dev/null)
  fi
  echo "$best"
}
cmd_install_launcher() { # [설치 프로그램 .exe]
  need_prefix
  { prefix_ok && [ ! -f "$PREFIX_PENDING" ]; } || cmd_init_prefix   # 덜 만들어진 환경이면 먼저 다시 만들어요 (이슈 #17)
  local exe log; log="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"
  exe="${1:-$(installer_find)}"
  [ -n "$exe" ] || die "설치 파일을 찾지 못했어요. 받은 .exe를 직접 골라 주세요."
  [ -f "$exe" ] || die "파일이 없어요: %s" "$exe"
  xattr -d com.apple.quarantine "$exe" 2>/dev/null || true
  say "설치 프로그램 실행: %s" "$(basename "$exe")"
  # 설치 위치는 처음 값(C:\Program Files\SilverPalaceLauncherGlobal)을 그대로 둬요. C: 안은 데이터 폴더를 외장 디스크로
  # 옮겼어도 그 디스크에 써져요. Z:\Volumes\… (외장 디스크를 직접 고른 경로)는 실버 와인 sp11까지는 설치 창이 남은 공간을
  # 못 읽어 -1B로 보여서 막혀요 (silver_volume_root, runtime/build-wine.sh).
  progress - "설치 창이 뜨면 ‘설치’를 눌러 주세요. 설치 위치는 바꾸지 말고 그대로 두세요."
  apply_settings
  # 설치 프로그램은 마지막에 공식 실행기를 켜요. 예전에는 모든 Wine 프로세스가 끝나기를(wineserver -w) 기다려서, 공식 실행기를
  # 닫아도(트레이로 숨어요) ‘설치 프로그램 실행’에서 계속 멈춰 있었어요 (12/16 폴란드 보고). 이제 설치 프로그램이 끝나거나,
  # 실행기가 설치되어 떠 있으면 다음으로 넘어가요. 떠 있는 실행기는 다운로드가 그대로 이어 써요 (game_update_start).
  local pid rc=0 t=0
  (cd "$(dirname "$exe")" && w "$exe") >"$log" 2>&1 & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 2
    if launcher_ours; then
      device_note >/dev/null 2>&1 || true   # 설치 끝에 뜬 실행기의 기기 사양 알림을 닫아요
      t=$((t + 2)); [ "$t" -ge 10 ] && break   # 실행기가 뜬 뒤 10초 (설치 프로그램이 마무리할 시간)
    fi
  done
  if ! kill -0 "$pid" 2>/dev/null; then
    wait "$pid" || rc=$?
    [ "$rc" = 0 ] || warn "설치 프로그램이 오류로 끝났어요. 로그: %s" "$log"
  fi
  # Wine이 Windows 프로그램을 하나도 못 켜는 상태 (이슈 #17: kernel32.dll을 못 읽음). 설치 창이 안 떠서 2단계에서 멈춘 것처럼 보였어요.
  # 표시를 남겨서 고치기(와 준비 시작)가 환경을 새로 만들게 해요.
  if grep -q 'could not load kernel32.dll' "$log" 2>/dev/null; then
    touch "$PREFIX/.silver-broken"
    die "Wine이 설치 프로그램을 켜지 못했어요 (kernel32.dll). 고치기를 누른 뒤 다시 해 주세요. 로그: %s" "$log"
  fi
  # 실행기가 떠 있지 않을 때만 남은 Wine 프로세스를 기다려요 (최대 60초)
  if ! launcher_ours; then
    wserver -w >/dev/null 2>&1 & pid=$!
    t=0; while kill -0 "$pid" 2>/dev/null && [ "$t" -lt 60 ]; do sleep 1; t=$((t + 1)); done
    kill "$pid" 2>/dev/null || true
  fi
  say "설치된 실행 파일 찾기"
  EXES_WHY=install find_exes
  if [ -z "$(exe_of game)" ] && [ -z "$(exe_of launcher)" ]; then
    warn "설치된 실행 파일을 찾지 못했어요. 이 .exe가 설치 프로그램이 아니라 게임 자체라면 '실행 파일 직접 고르기'로 정해 주세요."
  fi
}
# 공식 설치 파일의 마지막 주소와 크기를 알아내요: PROBE_URL, PROBE_TOTAL (모르면 빈 값과 0).
# 예전에는 크기만 묻는 요청(HEAD) 하나를 시간 제한 없이 보냈어요. 폴란드 사용자(12/16)는 몇 분 기다린 뒤 실패했어요.
# 이제 한 번에 45초까지만 기다리고, HEAD가 안 되면 첫 1바이트만 받는 요청(Range)으로 다시 물어요.
# 그래도 안 되면 공식 CDN의 설치 파일 주소(INSTALLER_FALLBACK_URL)로 바로 물어요.
# 실패하면 curl의 마지막 오류 줄을 로그에 남겨요 (다음 보고에서 원인을 보려고요).
PROBE_URL=""; PROBE_TOTAL=0
installer_probe() {
  local hdr err try rc url total src
  hdr="$(mktemp "$INSTALLER_DIR/.head.XXXXXX")"; err="$(mktemp "$INSTALLER_DIR/.err.XXXXXX")"
  PROBE_URL=""; PROBE_TOTAL=0
  for try in head range "head cdn" "range cdn"; do
    rc=0; : > "$hdr"; src="$INSTALLER_URL"
    case "$try" in *cdn) src="$INSTALLER_FALLBACK_URL" ;; esac
    case "$try" in
      head*)  url="$(curl -fsSIL --proto '=https' --proto-redir '=https' --max-redirs 5 --connect-timeout 15 --max-time 45 \
                -A "Mozilla/5.0" -D "$hdr" -o /dev/null -w '%{url_effective}' "$src" 2>"$err")" || rc=$? ;;
      # 서버가 Range를 무시하고 전체를 보내면 --max-filesize가 머리만 받고 끊어요 (curl 63)
      range*) url="$(curl -fsSL -r 0-0 --max-filesize 1048576 --proto '=https' --proto-redir '=https' --max-redirs 5 \
                --connect-timeout 15 --max-time 45 -A "Mozilla/5.0" -D "$hdr" -o /dev/null -w '%{url_effective}' "$src" 2>"$err")" || rc=$? ;;
    esac
    total="$(hdr_total "$hdr")"
    if { [ $rc = 0 ] || [ $rc = 63 ]; } && [ "${total:-0}" -gt 0 ] && [[ "$url" == https://* ]]; then
      PROBE_URL="$url"; PROBE_TOTAL="$total"; break
    fi
    echo "installer_probe ${try}: curl rc=$rc $(tr -d '\r' < "$err" | head -1)"
  done
  rm -f "$hdr" "$err"
}
# 공식 설치 파일을 받아요 (데이터 폴더의 cache/installer). 거기에 같은 이름, 같은 크기의 파일이 있으면 그걸 써요.
# 받은 경로는 installer= 줄과 INSTALLER_GOT에 남겨요.
INSTALLER_GOT=""
cmd_get_installer() {
  local hdr final host name total f part
  mkdir -p "$INSTALLER_DIR"
  say "공식 설치 파일 확인"
  installer_probe
  final="$PROBE_URL"; total="$PROBE_TOTAL"
  [ -n "$final" ] || die "공식 설치 파일 주소에 연결하지 못했어요. 인터넷 연결을 확인하거나, 공식 사이트에서 PC 설치 파일을 직접 받아 ‘설치 파일로 설치…’로 골라 주세요."
  host="${final#https://}"; host="${host%%/*}"
  [[ "$final" == https://* && "$host" =~ ^([a-z0-9-]+\.)*elementagames\.com$ ]] \
    || die "공식 설치 파일 주소가 예상과 달라서 받지 않았어요: %s" "$host"
  [ "${total:-0}" -gt 10485760 ] || die "공식 설치 파일의 크기를 알 수 없어서 받지 않았어요."
  name="$(basename "${final%%\?*}")"
  [[ "$name" =~ ^[A-Za-z0-9._-]+\.exe$ ]] || name="SilverPalace-installer.exe"
  f="$INSTALLER_DIR/$name"
  if [ -f "$f" ] && [ "$(stat -f%z "$f" 2>/dev/null || echo 0)" = "$total" ] && [ "$(head -c2 "$f")" = MZ ]; then
    note "받아 둔 설치 파일을 써요."; INSTALLER_GOT="$f"; echo "installer=$f"; return 0
  fi
  part="$INSTALLER_DIR/$name.part"; rm -f "$part"
  say "공식 설치 파일 받기 (%sMB)" "$((total / 1048576))"
  download "$final" "$part" "공식 설치 파일" || { rm -f "$part"; die "공식 설치 파일을 받지 못했어요."; }
  [ "$(stat -f%z "$part" 2>/dev/null || echo 0)" = "$total" ] || { rm -f "$part"; die "받은 설치 파일의 크기가 맞지 않아요."; }
  [ "$(head -c2 "$part")" = MZ ] || { rm -f "$part"; die "받은 파일이 Windows 설치 파일이 아니에요."; }
  mv -f "$part" "$INSTALLER_DIR/$name"
  INSTALLER_GOT="$INSTALLER_DIR/$name"; echo "installer=$INSTALLER_GOT"
}
# 다운로드 단추: 공식 실행기가 없으면 설치 파일(받아 둔 것이 있으면 그것, 없으면 공식 사이트에서 받아요)로 설치하고,
# 이어서 공식 실행기가 창 없이 게임을 받아요. 설치 창의 안내와 약관 동의는 사용자가 직접 해요.
cmd_get_game() { # [--force]  --force: 남은 공간이 모자라도 받아요
  local l exe a force=0
  for a in "$@"; do [ "$a" = --force ] && force=1; done
  need_prefix
  [ $force = 1 ] || space_check
  l="$(exe_of launcher)"
  if [ -z "$l" ] || [ ! -f "$l" ]; then
    exe="$(installer_find)"
    if [ -z "$exe" ]; then cmd_get_installer; exe="$INSTALLER_GOT"; fi
    cmd_install_launcher "$exe"
    l="$(exe_of launcher)"
    if [ -z "$l" ] || [ ! -f "$l" ]; then echo "launcher_missing=1"; return 0; fi
    # 런처가 받은 설치 파일은 공식 실행기가 깔리면 쓸 일이 없어요 (공식 실행기는 스스로 업데이트해요)
    case "$exe" in "$INSTALLER_DIR"/*) rm -f "$exe" ;; esac
  fi
  game_update_start 0
  first_download_press
}
# 처음 설치: 새로 깔린 공식 실행기는 노란 ‘게임 다운로드’ 단추(게임 시작과 같은 자리)를 누를 때까지 아무것도 받지 않아요
# (12/16 폴란드 보고: 다운로드를 눌러도 아무 일이 없었어요). 게임이 없고 받다 만 파일도 없으면 그 단추를 실행기가 직접
# 누르게 해요 (게임시작처럼 spwin /start). 받는 폴더가 생기면 바로 멈춰요: 다시 누르면 받기가 멈출 수 있어요.
# 누르면 ‘설치 경로 선택’ 창(544x354)이 떠요 (12/18 맥에서 확인): 추천 경로(C:\Program Files\SilverPalaceLauncherGlobal\
# Silver Palace), 필요한 공간 115GB와 남은 공간, ‘지금 검색하기’ 링크, 노란 ‘설치하기’ 단추(창의 0.5, 0.87). 약관은 없어요.
# 그 크기의 창에서만 설치하기를 눌러요 (FIRST_DL_OK_AT, SPWIN_DIALOG_SIZE; ‘로컬 게임 찾기’ 창은 더 작아요; 바로 위 0.79에 ‘지금 검색하기’ 링크가 있어서 게임시작 알림의 0.83은 안 써요).
# 받기가 시작되지 않으면 실행기 창을 보여 줘서 사용자가 마저 누르게 해요.
# 결과는 first_download=ok | manual 줄로 남겨요 (manual이면 앱이 안내를 띄워요).
FIRST_DL_OK_AT=(0.5 0.87)
FIRST_DL_WAIT=30   # 단추를 누르고 받기가 시작되기를 기다리는 시간 (초). 지나면 실행기 창을 보여 줘요
first_download_press() {
  local e dl r log
  [ -z "$(exe_of game)" ] || return 0
  dl="$(game_dir)/Downloading"
  if [ -n "$(find "$dl" -type f 2>/dev/null | head -1)" ]; then return 0; fi   # 받다 만 파일이 있으면 실행기가 스스로 이어 받거나, ‘이어 받기’가 맡아요
  e="$(spwin_exe)" || return 0
  log="$LOG_DIR/first-download-$(date +%Y%m%d-%H%M%S).log"
  say "공식 실행기의 게임 다운로드 누르기"
  r=nowindow
  if spwin /wait 60 >"$log" 2>&1; then
    sleep 4   # 새 실행기는 공지와 버전을 받아 온 뒤에야 단추가 눌려요
    # 받기가 시작되면 큰 단추가 일시정지로 바뀌어서, 큰 단추는 20초 뒤에야 다시 눌러요 (그 사이 받는 폴더가 생기면 끝나요).
    # 누르기 전부터 창이 떠 있으면(사용자가 열어 둔 설치 경로 창) 누르지 않고 실행기를 보여 줘요 (result=dialog)
    # 사양 알림(444x290)은 언제 떴든 0.5 0.83을 눌러 닫고 이어 가요. 설치 경로 창에는 0.83을 쓰면 안 돼요 (바로 위가 ‘지금 검색하기’)
    r="$(SPWIN_NOTE_SIZE="$DEVICE_NOTE_SIZE" SPWIN_NOTE_AT="${DIALOG_OK_AT[*]}" SPWIN_DIALOG_SIZE=544x354 SPWIN_SKIP_IF_DIALOG=1 SPWIN_EVERY_MS=20000 SPWIN_MAX_CLICKS=2 SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" \
        w "$e" /start "${START_AT[@]}" "${FIRST_DL_OK_AT[@]}" "$FIRST_DL_WAIT" "$(winpath "$dl")" 2>/dev/null | tr -d '\r' | tee -a "$log" | awk -F= '$1=="result" {print $2}')" || true   # spwin은 download(4), dialog(6)도 0이 아닌 코드로 끝나요 (set -e)
  fi
  if [ "$r" = download ]; then say "공식 실행기가 게임을 받기 시작했어요"; echo "first_download=ok"; return 0; fi
  # 실행기 창(과 누른 뒤에 뜬 창)을 보여 줘요. 사용자가 거기서 마저 진행해요
  touch "$SHOW_FLAG"; launcher_resume; spwin /show >/dev/null 2>&1 || true
  warn "공식 실행기 창을 열었어요. 거기서 게임 다운로드를 마저 진행해 주세요 (%s). 기록: %s" "${r:-none}" "$log"
  echo "first_download=manual"
}
cmd_set_exe() { # <game|launcher> <파일>
  local k="${1:?game 또는 launcher}" f="${2:?.exe 파일을 주세요}" g l
  case "$k" in game|launcher) ;; *) die "game 또는 launcher" ;; esac
  [ -f "$f" ] || die "파일이 없어요: %s" "$f"
  case "$f" in *.exe|*.EXE|*.Exe) ;; *) die ".exe 파일이 아니에요: %s" "$f" ;; esac
  g="$(exe_of game)"; l="$(exe_of launcher)"
  if [ "$k" = game ]; then g="$f"; else l="$f"; fi
  mkdir -p "$APP_HOME"; { echo "game=$g"; echo "launcher=$l"; echo "manual=1"; } | write_file "$APP_HOME/exes.conf" \
    || die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"
  echo "$k=$f"
}
cmd_link_game() { # <게임 폴더>
  need_prefix
  local src="${1:?게임 폴더를 주세요}"; [ -d "$src" ] || die "폴더가 없어요: %s" "$src"
  # 고른 폴더가 가져올 자리 자신이거나 그 안팎이면 아래의 지우기가 원본을 지워요: 진짜 경로로 비교해서 거절해요
  local rs rg
  rs="$(cd "$src" && pwd -P)"; rg="$(mkdir -p "$GAME_ROOT" && cd "$GAME_ROOT" && pwd -P)" || rg="$GAME_ROOT"
  case "$rs/" in "$rg/"*) die "이 폴더는 이미 런처의 게임 자리예요. 다른 곳에 있는 게임 폴더를 골라 주세요: %s" "$src" ;; esac
  case "$rg/" in "$rs/"*) die "이 폴더는 이미 런처의 게임 자리예요. 다른 곳에 있는 게임 폴더를 골라 주세요: %s" "$src" ;; esac
  # 외장 디스크, 다운로드, 문서 폴더는 macOS가 앱마다 허락을 받아요: 못 읽으면 지우기 전에 멈추고 어디서 허락하는지 알려요
  ls "$src" >/dev/null 2>&1 || die "맥이 이 폴더를 읽지 못하게 막았어요. 시스템 설정 > 개인정보 보호 및 보안 > 파일 및 폴더에서 Silver Palace Launcher를 허용해 주세요: %s" "$src"
  say "게임 파일 가져오기"
  rm -rf "$GAME_ROOT"; mkdir -p "$(dirname "$GAME_ROOT")"
  # 같은 APFS 디스크면 복제(공간 거의 안 씀), 아니면 복사
  if ! { cp -cR "$src" "$GAME_ROOT" 2>/dev/null || ditto "$src" "$GAME_ROOT"; }; then
    rm -rf "$GAME_ROOT"
    die "게임 폴더를 가져오지 못했어요. 남은 공간과 원본 폴더를 확인해 주세요: %s" "$src"
  fi
  note "가져왔어요: %s" 'C:\Games\SilverPalace'
  EXES_WHY=link-game find_exes
}
# 실행기와 게임 exe를 찾아 기록해요. 게임은 공식 실행기가 켜는 맨 위 SilverPalaceClient.exe를 먼저 써요.
# 이 파일이 <프로젝트>/Binaries/Win64/SilverPalaceClient-Win64-Shipping.exe를 띄우고, 안티치트(ACE)도 이 순서로 올라와요.
# Shipping exe를 바로 켜면 그 과정을 건너뛰어서, 맨 위 파일이 없을 때만 써요.
find_exes() {
  local game launcher
  game="$(find "$DRIVE_C" -type f -iname 'SilverPalaceClient.exe' -not -path '*/windows/*' 2>/dev/null | head -1 || true)"
  [ -n "$game" ] || game="$(find "$DRIVE_C" -type f -iname '*-Win64-Shipping.exe' -not -path '*/windows/*' 2>/dev/null | head -1 || true)"
  # 공식 실행기: 이름이 딱 Launcher.exe인 것을 먼저, 없으면 비슷한 이름. 감시/업데이트/크래시 도우미는 빼요.
  launcher="$(find "$DRIVE_C" -maxdepth 6 -type f \( -iname '*launcher*.exe' -o -iname 'silver*palace*.exe' -o -iname 'elementa*.exe' \) \
     -not -path '*/windows/*' -not -iname '*uninst*' -not -iname '*crash*' -not -iname '*monitor*' -not -iname '*update*' \
     -not -iname '*helper*' -not -iname '*client*' -not -iname '*-Win64-Shipping.exe' 2>/dev/null \
     | awk '{ n=tolower($0); sub(/.*\//, "", n); print (n=="launcher.exe" ? 0 : 1) "\t" $0 }' | sort -s -n -k1,1 | head -1 | cut -f2- || true)"
  if [ -z "$game$launcher" ] && grep -q '^manual=1' "$APP_HOME/exes.conf" 2>/dev/null; then
    note "직접 정한 실행 파일을 그대로 둬요."; return 0
  fi
  exes_note "${EXES_WHY:-find}" "$game" "$launcher"
  { echo "game=$game"; echo "launcher=$launcher"; } | write_file "$APP_HOME/exes.conf" \
    || warn "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"
  note "게임: %s" "${game:-못 찾음}"; note "실행기: %s" "${launcher:-못 찾음}"
}
# 실행 파일 찾기 기록 (문제 보고에 실려요): "<때> <까닭> 전 game=… launcher=… -> 후 game=… launcher=…", 50줄까지.
# 로그 정리에 지워지지 않게 데이터 폴더에 둬요. 이슈 #11처럼 게임을 못 찾게 된 때와 그 전 경로를 보려는 거예요.
EXES_HISTORY="$APP_HOME/.exes-history"
exes_note() { # <까닭> <새 game> <새 launcher>
  local og="" ol=""
  if [ -f "$APP_HOME/exes.conf" ]; then
    og="$(awk -F= '$1=="game" {sub(/^[^=]*=/, ""); print}' "$APP_HOME/exes.conf")"
    ol="$(awk -F= '$1=="launcher" {sub(/^[^=]*=/, ""); print}' "$APP_HOME/exes.conf")"
  fi
  [ "$og|$ol" = "$2|$3" ] && return 0   # 그대로면 적지 않아요
  mkdir -p "$APP_HOME"
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1 game=${og:--} launcher=${ol:--} -> game=${2:--} launcher=${3:--}" >> "$EXES_HISTORY"
  trim_file "$EXES_HISTORY" 50
  return 0
}
# 적어 둔 실행 파일이 비었거나 없으면 (직접 고른 게 아닐 때) 다시 찾아요. 공식 실행기가 패치나 자체 업데이트로 파일을
# 잠깐 바꾸는 사이에 찾은 빈 결과가 남으면 앱이 '설치' 화면(게임 다시 받기)에 갇혀요 (이슈 #11). 상태(6초마다)가
# 부르니 30초에 한 번까지만 찾아요.
EXES_RESCAN="$APP_HOME/.exes-rescan"
exes_refresh() {
  local g l now last=0 REPLY
  [ -d "$DRIVE_C" ] && [ -f "$APP_HOME/exes.conf" ] || return 0   # 없으면 exe_of가 처음 찾아요
  has_line "$APP_HOME/exes.conf" 'manual=1' && return 0
  exe_read game; g="$REPLY"; exe_read launcher; l="$REPLY"
  if [ -n "$g" ] && [ -f "$g" ] && [ -n "$l" ] && [ -f "$l" ]; then return 0; fi
  now="$(date +%s)"; if [ -f "$EXES_RESCAN" ]; then read -r last < "$EXES_RESCAN" || true; fi
  [[ "$last" =~ ^[0-9]+$ ]] || last=0
  [ $((now - last)) -ge 30 ] || return 0
  echo "$now" > "$EXES_RESCAN"
  EXES_WHY=rescan find_exes >/dev/null 2>&1 || true
}
exe_read() { # <game|launcher>  exes.conf에 적힌 경로를 REPLY에 (없으면 먼저 찾아요)
  local l n=0
  REPLY=""
  [ -s "$APP_HOME/exes.conf" ] || find_exes >/dev/null 2>&1 || true
  [ -f "$APP_HOME/exes.conf" ] || return 0
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in "$1="*) l="${l#*=}" ;; "$1") ;; *) continue ;; esac
    if [ "$n" = 0 ]; then REPLY="$l"; else REPLY="$REPLY"$'\n'"$l"; fi; n=1
  done 2>/dev/null < "$APP_HOME/exes.conf" || true
}
exe_of() { local REPLY; exe_read "$1"; echo "$REPLY"; }

# 게임 폴더 검사: 사전 다운로드가 열리면 가장 먼저 돌려 볼 명령이에요.
cmd_probe() { # [폴더]
  local dir="${1:-}" g l
  if [ -z "$dir" ]; then   # 따로 안 주면 찾아 둔 게임(없으면 실행기) 폴더를 검사해요
    g="$(exe_of game)"; l="$(exe_of launcher)"
    if [ -n "$g" ] && [ -f "$g" ]; then
      case "$g" in *-Win64-Shipping.exe|*-Win64-Shipping.EXE) dir="$(cd "$(dirname "$g")/../../.." && pwd)" ;; *) dir="$(dirname "$g")" ;; esac
    elif [ -n "$l" ] && [ -f "$l" ]; then dir="$(dirname "$l")"
    else dir="$GAME_ROOT"; fi
  fi
  [ -d "$dir" ] || die "폴더가 없어요: %s" "$dir"
  local exe s dx11=0 dx12=0 sm6=0 verdict=ok ac=""
  say "게임 폴더 검사: %s" "$dir"
  exe="$(find "$dir" -type f -iname '*-Win64-Shipping.exe' 2>/dev/null | head -1 || true)"
  [ -n "$exe" ] || exe="$(find "$dir" -type f -iname 'SilverPalaceClient.exe' 2>/dev/null | head -1 || true)"
  if [ -n "$exe" ]; then
    echo "엔진: Unreal Engine ($(basename "$exe"), $(du -h "$exe" | cut -f1))"
    s="$(mktemp)"; strings -a -n 6 "$exe" 2>/dev/null > "$s"; LC_ALL=C strings -a -el -n 6 "$exe" 2>/dev/null >> "$s" || true
    grep -q 'D3D11RHI' "$s" && dx11=1; grep -q 'D3D12RHI' "$s" && dx12=1
    grep -qE 'PCD3D_SM6|SF_VULKAN_SM6|SM6' "$s" && sm6=1
    local uev; uev="$(grep -oE '\+\+UE5\+Release-5\.[0-9]+' "$s" | head -1 || true)"; [ -n "$uev" ] && echo "UE 버전: $uev"
    rm -f "$s"
    echo "렌더러: D3D11 $([ $dx11 = 1 ] && echo 있음 || echo 없음) / D3D12 $([ $dx12 = 1 ] && echo 있음 || echo 없음) / SM6 셰이더 $([ $sm6 = 1 ] && echo 있음 || echo 없음)"
  else
    echo "엔진: UE Shipping exe를 못 찾았어요 (아직 실행기만 있거나 다른 엔진)"
  fi
  # 안티치트: 커널 드라이버를 쓰는 것들. Wine은 일부 드라이버를 사용자 모드 ntoskrnl로 올리지만, 빠진 커널 함수가 많아 대개 막혀요.
  local pat
  for pat in 'ACE-*:Anti-Cheat Expert(텐센트)' 'SGuard*:Anti-Cheat Expert(텐센트)' 'AntiCheatExpert:Anti-Cheat Expert(텐센트)' \
             'EasyAntiCheat*:Easy Anti-Cheat' 'BEService*:BattlEye' 'BattlEye:BattlEye' 'x3.xem:XIGNCODE3(커널)' \
             'GameGuard*:nProtect GameGuard(커널)' 'TP3Helper*:TenProtect(커널)' 'mhyprot*:mhyprot(커널)' 'vgk*:Vanguard(커널)' ; do
    case "$ac" in *"${pat#*:}"*) continue ;; esac
    [ -z "$(find "$dir" -iname "${pat%%:*}" -print -quit 2>/dev/null)" ] || ac="$ac${pat#*:}, "
  done
  if [ -n "$ac" ]; then
    echo "안티치트: ${ac%, }"
    case "$ac" in *커널*) verdict=blocked ;; *'Anti-Cheat Expert'*) verdict=ace ;; *'Easy Anti-Cheat'*|*BattlEye*) verdict=maybe ;; esac
  else echo "안티치트: 알려진 것 없음"; fi
  # 권장 실행 방법
  echo
  if [ "$verdict" = ace ] && ace_builtin; then
    echo "판정: ACE가 있지만 지금 쓰는 Wine($(runtime_active))에 ACE 패치가 들어 있어요. 켜 볼 만해요."
    verdict=ok
  fi
  case "$verdict" in
    blocked) echo "판정: 커널 안티치트가 있어서 Wine으로는 돌 가능성이 낮아요. GeForce NOW/클라우드나 iOS판(맥에서 실행 허용 시)을 먼저 보세요." ;;
    ace)     echo "판정: ACE가 있어요. 지금 Wine($(runtime_active))에는 ACE 패치가 없어서 막힐 가능성이 높아요."
             echo "      ACE 패치가 든 실버 와인으로 바꾸려면: ./silverctl.sh install-runtime" ;;
    maybe)   echo "판정: EAC/BattlEye는 개발사가 Wine/Proton을 허용해야 돌아요. 켜서 확인해야 해요." ;;
    *)       [ -n "$ac" ] || echo "판정: 막는 요소는 안 보여요. 켜 볼 만해요." ;;
  esac
  if [ $dx12 = 1 ] && [ $dx11 = 0 ]; then echo "그래픽: DX12 전용 → engine d3dmetal 필요"
  elif [ $dx11 = 1 ] && [ $dx12 = 1 ]; then echo "그래픽: 둘 다 있음 → 먼저 d3dmetal(DX12), 안 되면 dxmt + dx=11(-dx11) 시도"
  elif [ $dx11 = 1 ]; then echo "그래픽: DX11 전용 → dxmt로도 돼요"; fi
  echo "probe verdict=$verdict dx11=$dx11 dx12=$dx12"
}
SETUP_STEP=""
setup_end() { # <끝 코드>  준비가 어디서 왜 끝났는지 남겨요
  local f; f="$(free_bytes "$APP_HOME" || true)"
  if [ "$1" != 0 ]; then setup_note "setup stopped at '$SETUP_STEP' (exit $1), free=$(( ${f:-0} / 1048576 )) MB: ${SILVER_ERR:-no error text}"; fi
  return 0
}
cmd_setup() {
  trap '_rc=$?; setup_end $_rc; silver_report $_rc' EXIT
  SETUP_STEP="mac check"; check_mac
  SETUP_STEP="wine download"; [ -x "$WINE_DIR/bin/wine" ] || cmd_install_runtime
  SETUP_STEP="windows environment"; cmd_init_prefix
  SETUP_STEP="graphics"
  if [ ! -d "$ENGINE_DIR/d3dmetal" ] && [ -n "$(gptk_find)" ]; then cmd_gptk_import || warn "D3DMetal을 가져오지 못했어요."; fi
  [ -d "$ENGINE_DIR/d3dmetal" ] || { warn "D3DMetal이 없어서 DXMT(DX11 전용)로 둬요. UE5 DX12 게임에는 GPTK가 필요해요."; engine_auto_dxmt; }
  engine_apply "$(setting engine)"
  note "엔진: %s" "$(engine_current)"
  [ "${SILVER_UI:-0}" = 1 ] || echo "준비 끝. 다음: install <설치파일.exe> 또는 link-game <폴더> → probe → play"
}
# 처음 설치를 단추 한 번으로 (앱의 ‘설치 시작’): 공간 확인 → 게임 실행 도구 준비(setup) → 공식 실행기 설치 → 게임 받기.
# 끝난 단계는 건너뛰어요. 단계마다 install_step=<n>/3 줄을 찍어서 앱 카드가 지금 몇 번째인지 보여 줘요.
# 결과 줄은 get-game과 같아요 (space_short, launcher_missing, first_download). --force: 공간이 모자라도 받아요.
cmd_install_all() {
  local a force=0
  for a in "$@"; do [ "$a" = --force ] && force=1; done
  [ $force = 1 ] || space_check
  if ! { [ -x "$WINE_DIR/bin/wine" ] && prefix_ok && [ ! -f "$PREFIX_PENDING" ]; }; then
    echo "install_step=1/3"
    cmd_setup
    trap 'silver_report $?' EXIT   # 준비는 끝났어요: 이 뒤의 실패는 준비 기록에 적지 않아요
  fi
  if [ -n "$(exe_of game)" ] && [ -f "$(exe_of game)" ]; then echo "game_ready=1"; return 0; fi
  local l; l="$(exe_of launcher)"
  if [ -z "$l" ] || [ ! -f "$l" ]; then echo "install_step=2/3"; else echo "install_step=3/3"; fi
  cmd_get_game --force   # 공간은 위에서 봤어요
}
