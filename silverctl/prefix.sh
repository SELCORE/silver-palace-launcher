# shellcheck shell=bash
# prefix: the Windows environment (Wine prefix): make it, tell a half made one, back it up around an arm64 switch

# arm64 Wine은 Windows 환경(prefix)의 시스템 DLL을 arm64로 바꿔요. 그대로 두면 기본 Wine은 kernel32.dll을 못 읽어서 wineboot조차
# 못 켜요. 그래서 arm64로 바꾸기 전에 windows 폴더와 레지스트리를 떠 두고, 돌아올 때 되돌려요. APFS에서는 복제라 자리를 거의 안 써요.
ARM64_BK="$APP_HOME/prefix-before-arm64"
KK_CACHE="$APP_HOME/cache/kosmickrisp"   # arm64 Wine DX12 셰이더 저장분 (지워도 돼요, 다시 만들어요)
prefix_arm64() { # Windows 환경의 시스템 DLL이 arm64인가요 (PE 머리의 machine 값, aa64)
  local f="$DRIVE_C/windows/system32/kernel32.dll" off
  [ -f "$f" ] || return 1
  off="$(od -An -tu4 -j60 -N4 "$f" | tr -d ' ')"
  [ "$(od -An -tx2 -j$((off + 4)) -N2 "$f" | tr -d ' ')" = aa64 ]
}
clone_dir() { cp -cRp "$1" "$2" 2>/dev/null || { rm -rf "$2"; cp -Rp "$1" "$2"; }; }
prefix_stop() { wine_end 2>/dev/null; }   # 레지스트리를 다 쓰고 꺼지게 해요
prefix_save() { # arm64 Wine으로 바꾸기 전에
  local f
  [ -d "$DRIVE_C/windows" ] && ! prefix_arm64 || return 0
  prefix_stop
  rm -rf "$ARM64_BK" "$ARM64_BK.new"; mkdir -p "$ARM64_BK.new"
  clone_dir "$DRIVE_C/windows" "$ARM64_BK.new/windows" || return 1
  for f in system.reg user.reg userdef.reg .update-timestamp; do
    [ ! -f "$PREFIX/$f" ] || cp -p "$PREFIX/$f" "$ARM64_BK.new/" || return 1
  done
  mv "$ARM64_BK.new" "$ARM64_BK"
}
# x86_64 Wine으로 돌아오기 전에. system.reg는 windows 폴더와 짝이라 같이 되돌리고, user.reg(게임과 실행기가 적은 값)는 지금 것을 둬요.
# 떠 둔 게 없으면 windows 폴더만 비켜 둬서 Wine이 새로 만들게 해요.
# 쓰던 arm64 환경은 windows.arm64로 남겨 둬요: Wine 바꾸기가 끝까지 되면 prefix_restored가 지우고, 안 되면 prefix_unrestore가 되돌려요.
prefix_restore() {
  local w="$DRIVE_C/windows"
  prefix_arm64 || return 0
  prefix_stop
  rm -rf "$w.arm64" "$w.new" "$w.drop"; rm -f "$PREFIX/system.reg.arm64"
  if [ -d "$ARM64_BK/windows" ]; then clone_dir "$ARM64_BK/windows" "$w.new" || { rm -rf "$w.new"; return 1; }; fi
  if [ -f "$PREFIX/system.reg" ]; then cp -p "$PREFIX/system.reg" "$PREFIX/system.reg.arm64" || { rm -rf "$w.new"; return 1; }; fi
  mv "$w" "$w.arm64" || return 1
  if [ -d "$w.new" ]; then
    { mv "$w.new" "$w" && { [ ! -f "$ARM64_BK/system.reg" ] || cp -p "$ARM64_BK/system.reg" "$PREFIX/system.reg"; }; } || { prefix_unrestore; return 1; }
  fi
  rm -f "$PREFIX/.update-timestamp" "$APPLIED"   # wineboot이 환경을 이 Wine에 다시 맞추고, 설정(레지스트리 값)도 다시 써요
}
prefix_restored() { # 새 Wine이 도는 걸 본 다음: 비켜 둔 arm64 환경을 지워요
  local w="$DRIVE_C/windows"
  # 이름부터 바꿔요: 지우다 끊긴 폴더를 온전한 것으로 알고 되돌리지 않게. 끊겨서 .drop만 남은 것도 여기서 지워요
  if [ -d "$w.arm64" ]; then rm -rf "$w.drop"; mv "$w.arm64" "$w.drop" || return 0; fi
  rm -rf "$w.drop"; rm -f "$PREFIX/system.reg.arm64"
}
prefix_unrestore() { # prefix_restore를 하기 전으로 되돌려요. 하다 끊겼어도 돼요 (비켜 둔 arm64 환경이 없으면 할 일이 없어요)
  local w="$DRIVE_C/windows"
  if [ -d "$w.arm64" ]; then
    rm -rf "$w.new"; [ ! -d "$w" ] || rm -rf "$w"
    # 레지스트리가 먼저예요: windows 폴더부터 옮기고 끊기면 다음번에는 비켜 둔 게 없는 줄 알고 system.reg.arm64를 지웠어요
    [ ! -f "$PREFIX/system.reg.arm64" ] || mv -f "$PREFIX/system.reg.arm64" "$PREFIX/system.reg" || return 1
    mv "$w.arm64" "$w" || return 1
  fi
  rm -rf "$w.new" "$w.drop"; rm -f "$PREFIX/system.reg.arm64"
}
# 32비트 프로그램을 돌리는 DLL 이름(Wow64\x86)은 wineboot이 이미 있는 값을 안 바꿔요. 안 맞으면 32비트가 하나도 안 켜지고 wineboot의
# 32비트 쪽도 빠져서, Wine을 켜기 전에 파일에서 바꿔요 (Wine이 꺼져 있을 때만 불러요).
prefix_wow() {
  local from=xtajit.dll to=wow64cpu.dll f="$PREFIX/system.reg"
  if runtime_arm64; then from=wow64cpu.dll; to=xtajit.dll; translator_put || true; fi
  LC_ALL=C grep -qxF "@=\"$from\"" "$f" 2>/dev/null || return 0
  write_from "$f" env LC_ALL=C sed "s/^@=\"$from\"\$/@=\"$to\"/" "$f"
}

# Windows 환경을 쓸 수 있나요: drive_c는 Wine이 wineboot보다 먼저 만들어서, wineboot이 중간에 실패해도 남아요. 그러면 예전에는
# 준비가 끝난 걸로 보고 2단계(공식 실행기 설치)로 넘어갔는데, 설치 프로그램이 "could not load kernel32.dll"로 켜지지도 않았어요 (이슈 #17).
# 파일은 있는데 Wine이 못 읽었던 환경은 .silver-broken으로 표시해 둬요 (설치할 때 알게 돼요). 다시 만들면 표시도 같이 치워져요.
prefix_ok() { [ -s "$DRIVE_C/windows/system32/kernel32.dll" ] && [ ! -e "$PREFIX/.silver-broken" ] && reg_files_ok; }
# 레지스트리 파일(system.reg, user.reg)이 있는데 비었거나 머리가 깨졌으면(디스크가 가득 찬 채 꺼지는 등) 환경이 망가진 거예요.
# 아직 없는 파일은 Wine이 만들어서 괜찮아요. 망가졌으면 준비 단추가 환경을 다시 만들어요 (이슈 #17과 같은 길)
reg_files_ok() {
  local f h
  for f in "$PREFIX/system.reg" "$PREFIX/user.reg"; do
    [ -e "$f" ] || continue
    h=""; IFS= read -r -d '' -n 64 h < "$f" 2>/dev/null || true   # 앞 64글자 안에 그 머리줄이 있어야 해요
    case $'\n'"$h" in *$'\n''WINE REGISTRY Version'*) ;; *) return 1 ;; esac
  done
  return 0
}
# 덜 만들어진 환경은 통째로 비켜 두고 새로 만들어요. windows 폴더만 치우면 Wine이 아직 환경이 있다고 보고 다시 만들지 않아서
# 계속 kernel32.dll을 못 읽어요 (맥 2026-12-20 시험). 새 환경이 생기면 예전 drive_c에서 새 환경에 없는 것(Program Files 안의
# 설치된 프로그램, users 안의 저장 파일 같은)만 되돌려 둬요 (prefix_bring_back). 레지스트리는 안 옮겨서 로그인은 다시 해야 할 수 있어요.
# 비켜 둔 자리는 파일에 적어 둬요: 만드는 중에 또 끊겨도 다음 준비가 이어서 되돌려요 (한 줄에 하나, 새것이 아래).
PREFIX_PENDING="$APP_HOME/.prefix-bring-back"
PREFIX_LEFT="$APP_HOME/.prefix-left"   # 다 못 옮긴 환경. 고치기가 이어서 옮겨요
prefix_set_aside() {
  local bk; bk="$BACKUP_DIR/prefix-broken-$(date +%Y%m%d-%H%M%S)-$$"
  prefix_stop
  mkdir -p "$BACKUP_DIR"
  echo "$bk" >> "$PREFIX_PENDING" || return 1
  mv "$PREFIX" "$bk" || return 1
  echo "prefix_broken_moved=$bk"
}
prefix_bring_back() {
  local l left=""
  [ -f "$PREFIX_PENDING" ] || [ -f "$PREFIX_LEFT" ] || return 0
  while IFS= read -r l; do prefix_bring_back_from "$l" || left="$l${left:+$'\n'$left}"; done < <(cat "$PREFIX_LEFT" "$PREFIX_PENDING" 2>/dev/null | tail -r)
  [ -n "$left" ] || { rm -f "$PREFIX_PENDING" "$PREFIX_LEFT"; return 0; }
  # 못 옮긴 게 있는 환경은 따로 적어 둬요 (PREFIX_PENDING이 남으면 환경이 없는 걸로 보여서 게임을 못 켜요)
  if write_from "$PREFIX_LEFT" echo "$left"; then rm -f "$PREFIX_PENDING"; else missed "note what is left to bring back"; fi
  warn "예전 Windows 환경의 파일을 다 옮기지 못했어요. 파일은 그대로 있어요. 저장 공간을 확인하고 ‘자동으로 고치기’를 눌러 주세요: %s" "${left%%$'\n'*}"
}
merge_into() { # <폴더> <이미 있는 폴더>  거기 없는 것만 옮겨요. 이름만 바꿔서 자리가 안 들고 반쪽 파일도 안 생겨요. 하나라도 못 옮기면 1
  local e d bad=0
  for e in "$1"/* "$1"/.[!.]*; do
    [ -e "$e" ] || [ -L "$e" ] || continue
    d="$2/${e##*/}"
    if [ -e "$d" ] || [ -L "$d" ]; then   # 둘 다 진짜 폴더일 때만 안을 봐요
      if [ -d "$d" ] && [ ! -L "$d" ] && [ -d "$e" ] && [ ! -L "$e" ]; then merge_into "$e" "$d" || bad=1; fi
    else mv "$e" "$d" 2>/dev/null || { missed "bring back ${d#"$DRIVE_C"/}"; bad=1; }; fi
  done
  return $bad
}
prefix_bring_back_from() { # <비켜 둔 환경>  비켜 둔 환경의 drive_c에서 새 환경에 없는 것만 옮겨요 (Program Files와 users는 한 칸 안까지 봐요)
  local old="$1/drive_c" e d sub bad=0
  [ -d "$old" ] || return 0
  for e in "$old"/* "$old"/*/*; do
    [ -e "$e" ] || continue
    sub="${e#"$old"/}"
    case "$sub" in windows|windows/*) continue ;; esac
    d="$DRIVE_C/$sub"
    case "$sub" in "Program Files"|"Program Files (x86)"|users|ProgramData) [ -d "$d" ] && continue ;; esac
    case "$sub" in */*) case "${sub%%/*}" in "Program Files"|"Program Files (x86)"|users|ProgramData) ;; *) continue ;; esac ;; esac
    [ -e "$d" ] && continue
    { mkdir -p "$(dirname "$d")" && mv "$e" "$d"; } 2>/dev/null || { missed "bring back $sub"; bad=1; }
  done
  # 사용자 폴더는 새 환경에도 늘 있어서 위에서 안 옮겨져요. 저장 파일(AppData)은 새 환경에 없는 것만 채워 넣어요
  for e in "$old"/users/*/AppData; do
    [ -d "$e" ] || continue
    d="$DRIVE_C/${e#"$old"/}"
    { mkdir -p "$d" 2>/dev/null && merge_into "$e" "$d"; } || bad=1
  done
  return $bad
}
# 환경을 만드는 동안 Wine을 끄면(강제 종료 단추, 고치기, 다른 명령이 부른 wineserver -k) system32가 빈 채로 레지스트리만 저장돼서,
# 다음부터 Wine이 환경이 다 있는 줄 알고 kernel32.dll을 못 읽어요 (이슈 #17과 같은 증상). 그래서 만드는 동안에는 다른 명령이
# Wine을 못 건드리게 하고, 만들기 전에 .silver-broken을 붙여 뒀다가 끝까지 된 다음에 떼요: 어디서 끊겨도 다음에 다시 만들어요.
PREFIX_MAKING="$APP_HOME/.prefix-making"   # 환경을 만드는 스크립트의 pid
PREFIX_MAKING_MAX=10                       # 이만큼(분) 지나면 걸린 걸로 보고 끌 수 있게 해요
prefix_making() { pid_file_runs "$PREFIX_MAKING" "${SELF##*/}" && [ -n "$(find "$PREFIX_MAKING" -mmin -$PREFIX_MAKING_MAX 2>/dev/null)" ]; }
prefix_free() { ! prefix_making || die "Windows 환경을 만드는 중이에요. 중간에 끊으면 망가질 수 있어서, 끝날 때까지 1~2분 기다려 주세요."; }
# 준비 기록: 문제 보고에 저절로 들어가서 영어로 적어요. 실패한 준비의 증거(종료 코드, 남은 공간, 만들어진 파일 수, Wine 오류 줄)예요
SETUP_LOG="$LOG_DIR/setup-history.txt"
setup_note() {
  mkdir -p "$LOG_DIR" 2>/dev/null || true
  { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$SETUP_LOG"; } 2>/dev/null || true
  # 200줄까지만
  if [ "$(cat "$SETUP_LOG" 2>/dev/null | wc -l)" -gt 200 ]; then trim_file "$SETUP_LOG" 120; fi
  return 0
}
prefix_facts() {
  local w="$DRIVE_C/windows" f; f="$(free_bytes "$APP_HOME")"
  echo "kernel32=$(stat -f%z "$w/system32/kernel32.dll" 2>/dev/null || echo none) system32=$(ls "$w/system32" 2>/dev/null | wc -l | tr -d ' ') files, syswow64=$(ls "$w/syswow64" 2>/dev/null | wc -l | tr -d ' ') files, system.reg=$(stat -f%z "$PREFIX/system.reg" 2>/dev/null || echo none), free=$(( ${f:-0} / 1048576 )) MB, memory pressure=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo '?')"
}
wineboot_log() { grep -av 'trace:wineboot' "$LOG_DIR/wineboot.log" 2>/dev/null | LC_ALL=C tr -d '\r' | LC_ALL=C cut -c1-240 || true; }
setup_note_log() { # wineboot.log에서 처음 오류 4줄과 마지막 8줄 (처음 것이 원인일 때가 많아요), 디스크가 찼다는 줄 수
  local l n; n="$(grep -acE 'error=112|error 112|No space left' "$LOG_DIR/wineboot.log" 2>/dev/null || true)"
  [ "${n:-0}" = 0 ] || setup_note "  disk full errors in the wineboot log: $n"
  { wineboot_log | grep -a 'err:' | head -n 4 || true; echo "..."; wineboot_log | tail -n 8; } | while IFS= read -r l; do setup_note "  wineboot: $l"; done
}
# wineboot이 끝까지 갔나요: 도중에 Wine이 꺼져도 종료 코드는 0이고 kernel32.dll도 먼저 놓여서(맥 2026-12-22, 806개 중 363개) 둘 다 못 믿어요.
# 끝에 스스로 찍는 줄을 봐요. 추적 줄이 하나도 없으면(추적을 뺀 Wine) 알 수 없으니 된 걸로 봐요.
wineboot_done() { ! grep -aq 'trace:wineboot' "$LOG_DIR/wineboot.log" 2>/dev/null || grep -aq 'Operation done' "$LOG_DIR/wineboot.log"; }
# 환경은 디스크를 1.6GB쯤 써요 (sp15, 맥 2026-12-22). 만들다 디스크가 차면 kernel32.dll이 빠진 환경이 남아서 이슈 #17과 똑같은 오류가
# 나요: 시작하기 전에 보고, 만들다 찬 경우에도 그렇게 말해 줘요.
PREFIX_NEED_MB=2500
prefix_space() { # <이보다 적으면 멈출 MB>
  local f; f="$(free_bytes "$APP_HOME")"; [[ "$f" =~ ^[0-9]+$ ]] || return 0
  [ $(( f / 1048576 )) -ge "$1" ] || die "공간이 모자라요: %s GB가 필요한데 %s GB 남았어요." "$(( (PREFIX_NEED_MB * 1048576 + 999999999) / 1000000000 ))" "$(( f / 1000000000 ))"
}
prefix_make() {
  local rc=0 t0
  mkdir -p "$PREFIX"; : > "$PREFIX/.silver-broken"; echo $$ > "$PREFIX_MAKING"; t0="$(date +%s)"
  setup_note "making the Windows environment: $(runtime_active), $(prefix_facts)"
  # 오류 줄은 켜 둬요 (보통은 -all): 실패하면 이게 이유를 알려 줘요
  WINEDEBUG="err+all,fixme-all,trace+wineboot" wineboot_run -i >"$LOG_DIR/wineboot.log" 2>&1 || rc=$?
  wine_settle
  rm -f "$PREFIX_MAKING"
  if [ -s "$DRIVE_C/windows/system32/kernel32.dll" ] && wineboot_done; then
    rm -f "$PREFIX/.silver-broken"
    setup_note "made: wineboot exit $rc after $(( $(date +%s) - t0 )) s, $(prefix_facts)"
  else
    setup_note "FAILED: wineboot exit $rc ($(wineboot_done && echo finished || echo 'never finished')) after $(( $(date +%s) - t0 )) s, $(prefix_facts)"; setup_note_log
  fi
}
cmd_init_prefix() {
  local held=$CHANGE_MINE
  need_wine; mkdir -p "$LOG_DIR"
  prefix_free; change_must init-prefix
  if [ -d "$DRIVE_C" ] && ! prefix_ok; then
    # 비켜 두기 전에 어떤 상태였는지 남겨요. .prefix-making이 남아 있으면 지난번에 만들다가 스크립트째 끊긴 거예요 (로그아웃, 전원)
    setup_note "found a half made environment ($([ -f "$PREFIX_MAKING" ] && echo 'the last setup was cut off in the middle' || echo 'the last setup ended')), last written $(date -r "$DRIVE_C" '+%Y-%m-%d %H:%M' 2>/dev/null || echo '?'), $(prefix_facts)"
    setup_note_log
    warn "Windows 환경이 덜 만들어져 있어서 다시 만들어요."
    prefix_set_aside || die "덜 만들어진 Windows 환경을 비켜 두지 못했어요."
  fi
  if ! prefix_ok; then
    prefix_space $PREFIX_NEED_MB
    say "Windows 환경 만들기 (1~2분)"
    prefix_make
  fi
  if ! prefix_ok; then
    wineboot_log | tail -n 15 | sed 's/^/wineboot: /' >&2 || true
    prefix_space 300
    die "Windows 환경을 만들지 못했어요. 로그: %s/wineboot.log" "$LOG_DIR"
  fi
  prefix_bring_back
  reg_add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win10
  apply_settings
  mkdir -p "$GAME_ROOT"
  [ "$held" = 1 ] || change_end   # 공식 실행기 설치 도중에 부르면 여기까지만 쥐어요: 설치는 사람이 창을 닫을 때까지 걸려요
  note "Windows 환경: %s" "$PREFIX"
}
