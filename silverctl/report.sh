# shellcheck shell=bash
# report: problem reports

# 그래픽 점검 (spgfx.exe): 게임 없이 Wine 안에서, 지금 그래픽 엔진(DXMT나 D3DMetal)이 게임에게 알려 주는 값과 GPU 시계가
# 언리얼 엔진이 묻는 방식에 답하는지를 찍어요. "ZERO"로 시작하는 줄이 문제예요. 창을 띄우지 않고 아무것도 바꾸지 않아요.
# 스스로 25초 안에 끝나고, 여기서도 40초까지만 기다려요. 결과는 logs/gfx-probe-*.txt에 남고 문제 보고에 들어가요.
gfx_probe_exe() { res_exe spgfx.exe; }
gfx_probe_run() { w "$1" 2>&1 | LC_ALL=C tr -d '\r'; return "${PIPESTATUS[0]}"; }
cmd_gfx_probe() {
  local e f rc=0 p lw
  e="$(gfx_probe_exe)" || die "그래픽 점검 파일(spgfx.exe)이 없어요."
  need_prefix
  mkdir -p "$LOG_DIR"; f="$LOG_DIR/gfx-probe-$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "Graphics check-up, $(date '+%Y-%m-%d %H:%M:%S %z'): engine=$(engine_current) runtime=$(runtime_active) macOS $(sw_vers -productVersion 2>/dev/null || echo '?') $(sysctl -n hw.model 2>/dev/null || echo '?')"
    timed 40 gfx_probe_run "$e" || rc=$?
    echo "exit=$rc"
  } 2>/dev/null > "$f"
  if [ "$rc" = 124 ]; then   # 시간 안에 안 끝났어요: 이 런처의 Wine으로 확인된 점검 프로세스만 꺼요
    # shellcheck disable=SC2046
    lw=" $(echo $(wine_pids_lsof)) "
    for p in $(pgrep -f 'spgfx\.exe' 2>/dev/null || true); do
      case "$lw" in *" $p "*) kill -KILL "$p" 2>/dev/null || true ;; esac
    done
  fi
  echo "probe=$f"
  echo "zero_lines=$(grep -c '^ZERO' "$f" 2>/dev/null || true)"
}

# GitHub 이슈에 붙일 보고서를 영어로 만들어요. 개인 정보(이메일, 사용자 이름, 홈 폴더, -Key 같은 실행 토큰, 긴 토큰)는 가려요.
# 앱의 기록 화면에서 복사할 때도 이걸 거쳐요 (./silverctl.sh redact). 거기에는 사용자가 붙인 계정 이름이 든 명령 줄이 있어요.
# macOS의 GPU 오류 이름은 40자가 넘어서 긴 토큰으로 가려졌어요 (이슈 #22). 앞부분이 그 이름이면 뒤에 표시(\001)를 넣어 끊고,
# 가린 다음 표시를 지워요. 이름 뒤에 긴 토큰이 붙어 있으면 그건 그대로 가려져요.
REDACT_MARK=$'\001'
REDACT_SED='s/^([$] silverctl account save ).*/\1<hidden>/
s/(-[Kk][Ee][Yy][=:])[^[:space:]"&;,]+/\1<hidden>/g
s/([Bb][Ee][Aa][Rr][Ee][Rr][[:space:]]+)[^[:space:]"]+/\1<hidden>/g
s/(([Tt][Oo][Kk][Ee][Nn]|[Tt][Ii][Cc][Kk][Ee][Tt]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Ss][Ii][Gg][Nn][Aa][Tt][Uu][Rr][Ee]|[Ss][Ee][Ss][Ss][Ii][Oo][Nn][A-Za-z_]*)"?[[:space:]]*[=:][[:space:]]*"?)[^[:space:]"&;,]+/\1<hidden>/g
s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z][A-Za-z]+/<email>/g
s/(^|[^A-Za-z0-9+=_-])(kIOGPUCommandBufferCallbackError)/\1\2'"$REDACT_MARK"'/g
s/[A-Za-z0-9+=_-]{40,}/<blob>/g
s/'"$REDACT_MARK"'//g'
# sample이 찍은 함수 이름("이름  (in 라이브러리)")도 40자가 넘는 게 많아요. 어디서 멈췄는지가 그 이름이라 같은 표시로 끊어 둬요.
redact() {
  local -x LC_ALL=C   # 기록에는 글자가 아닌 바이트도 있어요: 바이트 그대로 다뤄야 awk가 경고하거나 멈추지 않아요
  R_HOME="$HOME" R_USER="$(id -un 2>/dev/null || true)" R_FULL="$(id -F 2>/dev/null || true)" R_MARK="$REDACT_MARK" awk '
    function rep(s, a, b,   i, out, ls, la) {   # 대소문자 없이 a를 b로 (정규식 아님)
      if (length(a) < 2) return s
      out = ""; la = tolower(a)
      while ((i = index(tolower(s), la)) > 0) { out = out substr(s, 1, i - 1) b; s = substr(s, i + length(a)) }
      return out s
    }
    function keep(s,   i, n, out, w, a, m) {   # "  (in " 바로 앞의 이름만
      if (!index(s, "  (in ")) return s
      n = split(s, a, "  [(]in "); out = ""
      for (i = 1; i < n; i++) {
        match(a[i], /[A-Za-z0-9_]*$/); w = substr(a[i], RSTART); out = out substr(a[i], 1, RSTART - 1)
        while (length(w) > 24) { out = out substr(w, 1, 24) m1; w = substr(w, 25) }
        out = out w "  (in "
      }
      return out a[n]
    }
    BEGIN { m1 = ENVIRON["R_MARK"] }
    {
      $0 = rep($0, ENVIRON["R_HOME"], "~")
      if (length(ENVIRON["R_FULL"]) >= 2) $0 = rep($0, ENVIRON["R_FULL"], "<name>")
      u = ENVIRON["R_USER"]
      if (u != "") { $0 = rep($0, "/Users/" u, "/Users/<user>"); $0 = rep($0, "users/" u, "users/<user>"); $0 = rep($0, "users\\" u, "users\\<user>") }
      print keep($0)
    }' | sed -E "$REDACT_SED"
}
# 지금 Windows 환경(C:)에 있는 게임과 공식 실행기 파일: 기록된 경로와 달라도 보이게 (이슈 #11)
exes_on_disk() {
  local out
  [ -d "$DRIVE_C" ] || { echo "no Windows environment (drive_c missing)"; return 0; }
  out="$(find "$DRIVE_C" -maxdepth 8 -type f \( -iname 'SilverPalaceClient*[.]exe' -o -iname 'Launcher.exe' -o -iname 'SilverPalaceLauncher*.exe' \) \
          -not -path '*/windows/*' 2>/dev/null | sed "s|^$DRIVE_C/|C:/|" | head -6 | tr '\n' ';' || true)"
  printf '%s' "${out:-none found under C:}"
  if [ -d "$DRIVE_C/Program Files/SilverPalaceLauncherGlobal" ]; then
    echo " (Program Files/SilverPalaceLauncherGlobal: $(( $(kb_of "$DRIVE_C/Program Files/SilverPalaceLauncherGlobal") / 1048576 )) GB)"
  else echo " (no Program Files/SilverPalaceLauncherGlobal folder)"; fi
}
report_tail() { # <제목> <파일> [줄 수]
  [ -n "$2" ] && [ -f "$2" ] || return 0
  printf '\n### %s (%s)\n```\n' "$1" "$(basename "$2")"
  tail -n "${3:-40}" "$2" | LC_ALL=C tr -d '\r' | LC_ALL=C cut -c1-400 || echo "(can't be read)"
  printf '```\n'
}
newest() { local f=""; IFS= read -r f < <(exec ls -t "$@" 2>/dev/null) || true; [ -z "$f" ] || echo "$f"; }
# 보고서 맨 앞에 넣는 짧은 요약. 앱이 GitHub 주소에 넣을 때 긴 보고서는 뒤가 잘려서 (주소 길이 제한), 원인을 찾는 데 가장
# 쓸모 있는 것만 몇 줄씩 먼저 적어요: 메모리 지킴이 기록(하루 안의 것), 그래픽 점검의 ZERO 줄, 진단 기록에서 가장 많이
# 되풀이된 줄, 게임 로그와 DXMT 로그의 끝. 전체는 아래 절들에 그대로 있어요.
report_short() { # <메모리 보고서 파일> <그 시각 epoch> <그래픽 점검 파일> <진단 기록 요약> <게임 로그> <DXMT 로그> <멈춤 기록>
  local mq="$1" t="${2:-0}" gfx="$3" dg="$4" gl="$5" dl="$6"
  echo; echo "### Short view (a long report is cut in the GitHub link; everything is repeated in full below)"
  echo '```'
  if [ -n "$7" ] && [ -n "$(find "$7" -mmin -1440 2>/dev/null)" ]; then freeze_short "$7"; fi
  local src=""
  if [ -n "$mq" ] && [ -f "$mq" ] && [ $(( $(date +%s) - t )) -lt 86400 ]; then
    src="$mq"
    sed -n '2p' "$mq"
    grep -m1 '^Game process:' "$mq" || true
    awk -v gp="$(awk '/^Game process: pid/ { print $4 + 0; exit }' "$mq")" '$1 == "PID" { print; next } gp && $1 == gp && /[0-9][BKMGT][+-]? / { print; exit }' "$mq" || true
  elif [ -s "$MEM_SERIES" ]; then
    src="$MEM_SERIES"; echo "Memory before the game window, last game start (memory guard: $(setting mem_guard))"
  fi
  if [ -n "$src" ]; then
    # 재어 둔 값은 여덟 개까지만 고르게 뽑아 한 줄로 (분:초 전체/게임 MB), 게임 CPU 시간과 스레드 수는 처음과 끝만
    awk '/^[0-9][0-9]:[0-9][0-9]:[0-9][0-9] [0-9]+ [0-9]+ / { a[++n] = substr($1, 4) " " $2 "/" $3; c[n] = $6; h[n] = $7 }
      END { if (!n) exit; printf "Samples (min:sec all/game MB): "; m = n < 8 ? n : 8
        for (i = 1; i <= m; i++) { j = m == 1 ? 1 : int(1 + (i - 1) * (n - 1) / (m - 1) + 0.5); printf "%s%s", a[j], (i < m ? ", " : "") }
        for (i = n; i >= 1; i--) if (c[i] ~ /^[0-9]/) { cl = c[i]; break }
        for (i = 1; i <= n; i++) if (c[i] ~ /^[0-9]/) { printf "; game CPU time %s -> %s", c[i], cl; break }
        for (i = n; i >= 1; i--) if (h[i] ~ /^[1-9]/) { hl = h[i]; break }
        for (i = 1; i <= n; i++) if (h[i] ~ /^[1-9]/) { printf "; game threads %s -> %s", h[i], hl; break }
        printf "\n" }' "$src" || true
  fi
  # 준비가 안 끝났으면 그 기록이 가장 쓸모 있어요 (이슈 #17: 앱이 넘기는 주소에는 보고서 앞부분만 들어가요)
  if [ -s "$SETUP_LOG" ] && ! prefix_ok; then echo "Setup history, last lines:"; tail -n 16 "$SETUP_LOG" | LC_ALL=C cut -c1-260; fi
  if [ -n "$gfx" ] && [ -f "$gfx" ]; then
    echo "Graphics check-up: $(grep -c '^ZERO' "$gfx" || true) ZERO lines, $(tail -n 1 "$gfx")"
    grep '^ZERO' "$gfx" | head -n 6 | LC_ALL=C cut -c1-160 || true
    grep -E 'gpu clock: (frequency|stamp 3)' "$gfx" | LC_ALL=C cut -c1-200 || true
  fi
  # 진단 기록 요약에서는 조각 크기와 줄 수, 그리고 절마다 몇 줄만: 프로세스 2, 오류 4, 예외 3, 게임이 마지막에 올린 모듈 2,
  # 줄의 종류 4, 마지막 2줄 (주소에 다 못 들어가도 앞쪽 절이 남게 중요한 순서예요)
  if [ -n "$dg" ]; then
    printf '%s\n' "$dg" | LC_ALL=C awk '
      function flush(   i) { for (i = ((bn > 2) ? bn - 1 : 1); i <= bn; i++) print buf[i]; bn = 0 }
      /^== / { flush(); k = 0; t = 0
        if ($2 == "Processes") { print "Processes:"; k = 2 }
        else if ($2 == "Errors") { print "Errors:"; k = 4 }
        else if ($2 == "Exceptions") { print "Exceptions:"; k = 3 }
        else if ($2 == "The") t = 1
        else if ($2 == "Memory" && $3 == "asked") { print "Memory asked for, by thread:"; k = 2 }
        else if ($2 == "Memory" && $3 == "calls" && $4 != "of") { print "Memory calls:"; k = 3 }
        else if ($2 == "Regions" && $6 == "dumped") { print "Regions of the game dumped most often:"; k = 2 }
        else if ($2 == "Regions") { print "Largest regions of the game:"; k = 2 }
        else if ($2 == "Kinds") { print "Kinds of lines:"; k = 4 }
        else if ($2 == "Last") { print "Last lines:"; t = 1 }
        next }
      NR <= 2 { print; next }
      k > 0 { print; k--; next }
      t { if ($0 ~ /^Game process /) print; else buf[++bn] = $0 }
      END { flush() }' | LC_ALL=C cut -c1-150 || true
  fi
  if [ -n "$gl" ] && [ -f "$gl" ]; then echo "Game log, last lines:"; tail -n 6 "$gl" | LC_ALL=C tr -d '\r' | LC_ALL=C cut -c1-170; fi
  if [ -n "$dl" ] && [ -f "$dl" ]; then echo "DXMT log, last lines:"; tail -n 4 "$dl" | LC_ALL=C tr -d '\r' | LC_ALL=C cut -c1-170; fi
  echo '```'
}
# 문제 보고는 공개 이슈로 가요: 환경 변수는 이름만, 프록시는 있는지만 적어요 (값에 토큰이나 비밀번호가 있을 수 있어요)
report_settings() {
  cmd_settings | awk -F= '
    $1=="env_vars" { v = substr($0, 10); n = split(v, a, " "); o = ""
      for (i = 1; i <= n; i++) { split(a[i], kv, "="); o = o (o == "" ? "" : ",") kv[1] }
      print "env_vars=" (o == "" ? "" : o); next }
    $1=="proxy" { print "proxy=" (length($0) > 6 ? "set" : ""); next }
    $1=="extra_args" { next }
    { print }'
}
cmd_report() { # [--app <런처 앱>] [--incident <종류>]  logs/report-*.txt를 만들고 report=<경로>를 찍어요
  local app="" f ver gv="" hung="" aq="" mq="" mqt="" mqe=0 sl="" gfx="" ll="" gl="" dl="" dg="" dlog="" gc="" gct="" cr="" crt="" inc="" mg="" fz="" fzj="" fp="" REPLY
  while [ $# -gt 0 ]; do
    case "$1" in
      --app) app="${2:-}"; shift 2 ;;
      --incident) inc="$(printf '%s' "${2:-}" | tr -cd 'a-z-')"; shift 2 ;;
      *) shift ;;
    esac
  done
  [ -n "$app" ] || app="$(app_bundle_path)"
  mkdir -p "$LOG_DIR"; f="$LOG_DIR/report-$(date +%Y%m%d-%H%M%S).txt"
  if [ -n "$inc" ]; then mkdir -p "$INCIDENT_DIR"; f="$INCIDENT_DIR/report-$(date +%Y%m%d-%H%M%S)-${inc:-x}.txt"; fi
  # 게임이 켜져 있으면 지금 어디에 서 있는지 떠요: 그림은 나오는데 입력만 안 먹는 멈춤은 감시꾼이 못 알아채요 (freeze.sh)
  if [ -z "$inc" ] && game_up; then
    first_line "$FREEZE_STILL"
    ( freeze_save "$(freeze_name report)" "a problem report was made while the game was running$([ -z "$REPLY" ] || echo ', and the picture stood still')" "$(game_pid)" "$REPLY" ) >/dev/null 2>&1 & fzj=$!
  fi
  # macOS 로그의 GPU 오류 (게임 것만이 아니라 커널의 AGX 줄도): 오래 두지 않아서 보고서를 만들 때 떠 둬요
  mg="${f%.txt}-macos-gpu.log"; macos_gpu_log 45 2>/dev/null > "$mg" || true
  [ -s "$mg" ] || rm -f "$mg"
  if [ -n "$fzj" ]; then wait "$fzj" || missed "record where the game stands for the report"; fi
  fz="$(freeze_files 1)"
  ver="?"; [ -n "$app" ] && ver="$(plist_get "$app" CFBundleShortVersionString)"
  gv="$(game_version)"
  [ -f "$HUNG_FLAG" ] && hung="$(cut -d' ' -f2- "$HUNG_FLAG" 2>/dev/null || true)"
  if [ -f "$MEMQUIT_FLAG" ]; then
    read -r mqe _ mq 2>/dev/null < "$MEMQUIT_FLAG" || true; mqt="$(date -r "$mqe" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"
    [[ "$mqe" =~ ^[0-9]+$ ]] || mqe=0
  fi
  # 그래픽 점검: 게임이 꺼져 있고 Wine이 준비돼 있으면 지금 한 번 돌려요 (몇 초, 길어야 40초). 아니면 가장 최근 것을 써요.
  # 같은 엔진과 런타임으로 하루 안에 돌린 결과가 있으면 그걸 써요.
  gfx="$(newest "$LOG_DIR"/gfx-probe-*.txt)"
  if [ -z "$inc" ] && ! game_up && [ -x "$WINE_DIR/bin/wine" ] && [ -d "$DRIVE_C" ] && gfx_probe_exe >/dev/null; then
    if [ -z "$gfx" ] || [ -n "$(find "$gfx" -mmin +1440 2>/dev/null)" ] ||
       ! head -n 1 "$gfx" | grep -F "engine=$(engine_current) runtime=$(runtime_active) " >/dev/null; then
      ( cmd_gfx_probe ) >/dev/null 2>&1 || missed "run the graphics check for the report"
    fi
  fi
  gfx="$(newest "$LOG_DIR"/gfx-probe-*.txt)"; ll="$(newest "$LOG_DIR"/launcher-*.log)"
  gl="$(game_log)"; dl="$(newest "$LOG_DIR"/SilverPalaceClient*_d3d11.log)"
  dlog="$(diag_log_pick)"; [ -n "$dlog" ] || dlog="$ll"
  dg="$(wine_log_digest "$dlog" 60 2>/dev/null || true)"
  if [ -f "$GPUCRASH_FLAG" ]; then read -r gct _ _ gc 2>/dev/null < "$GPUCRASH_FLAG" || true; gct="$(date -r "$gct" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"; fi
  if [ -f "$CRASH_FLAG" ]; then read -r crt cr 2>/dev/null < "$CRASH_FLAG" || true; crt="$(date -r "$crt" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"; fi
  [ -f "$AUTOQUIT_FLAG" ] && aq="$(date -r "$(cat "$AUTOQUIT_FLAG" 2>/dev/null)" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"
  {
    set +e   # 한 칸을 못 읽어도(권한, 고장 난 디스크) 나머지는 다 적어요: 여기서 멈추면 그 뒤가 통째로 빠지고 zip도 안 만들어졌어요
    # 무슨 일이 있었는지, 다시 생기게 하는 법, 언제는 앱의 문제 보고 창이 GitHub 이슈 양식(.github/ISSUE_TEMPLATE/bug_report.yml)
    # 칸으로 따로 물어요. 이 파일은 그 양식의 'Launcher report' 칸에 들어가요.
    if [ -n "$inc" ]; then echo "### Incident: $inc at $(date '+%Y-%m-%d %H:%M:%S %z') (saved by the launcher right when it happened)"; echo; fi
    echo "### Environment"
    echo "- Launcher: v${ver:-?}$([ "$CHANNEL" = beta ] && echo " (beta)")"
    echo "- macOS: $(sw_vers -productVersion 2>/dev/null || echo '?') ($(sw_vers -buildVersion 2>/dev/null || echo '?'))"
    echo "- Mac: $(sysctl -n hw.model 2>/dev/null || echo '?'), $(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo '?'), $(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 )) GB"
    echo "- Low Power Mode: $(low_power_on && echo on || echo off)"
    echo "- GPU: $(ioreg -rc AGXAccelerator -d 1 2>/dev/null | awk -F'= ' '/"gpu-core-count"/ { print $2 " cores"; f = 1; exit } END { if (!f) print "?" }')"
    echo "- Rosetta: $(/usr/bin/pgrep -q oahd 2>/dev/null && echo running || echo 'not running')"
    echo "- Wine runtime: $(runtime_active | grep . || echo none) ($([ -x "$WINE_DIR/bin/wine" ] && w --version 2>/dev/null || echo 'not installed'))"
    echo "- Runtime info: $(tr '\n' ' ' < "$WINE_DIR/.silver-wine" 2>/dev/null || echo none)"
    echo "- Graphics: $(engine_current), D3DMetal $(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo 'not imported')"
    echo "- ACE patches: $(ace_builtin && echo built-in || echo 'not in this runtime')"
    echo "- Game version: ${gv:-unknown}"
    echo "- Game exe: $([ -f "$(exe_of game)" ] && echo found || echo 'not found'), official launcher: $([ -f "$(exe_of launcher)" ] && echo found || echo 'not found')"
    echo "- Recorded paths: game=$(exe_of game | grep . || echo none), official launcher=$(exe_of launcher | grep . || echo none)"
    echo "- On disk now: $(exes_on_disk)"
    echo "- Data folder: $([ -L "$APP_HOME" ] && echo "moved ($(fs_type "$(home_real)"))" || echo default)"
    echo "- Settings: $(report_settings | tr '\n' ' ')"
    echo "- Main display: ${SILVER_DISPLAY:-unknown} (points@scale), Wine Retina mode: $(retina_yn)"
    echo "- Below the notch: notch_fit=$(setting notch_fit), $(b="$(notch_bin)" && timed 5 "$b" info 2>/dev/null || echo "can't tell"), switched now: $(notch_on && echo yes || echo no)"
    echo "- Default browser (game login opens there): ${SILVER_BROWSER:-unknown}"
    echo
    echo "### State"
    echo "- Game running: $(game_up && echo yes || echo no), official launcher running: $(launcher_up && echo yes || echo no)"
    echo "- Hang detected: $(if [ -n "$hung" ]; then echo "yes, see $(basename "$hung")"; else echo no; fi)"
    echo "- Freeze records: $(if [ -n "$fz" ]; then echo "$(freeze_files 99 | wc -l | tr -d ' '), newest $(basename "$fz")"; else echo none; fi), picture standing still now: $([ -f "$FREEZE_STILL" ] && game_up && echo yes || echo no)"
    echo "- GPU stall now (macOS ignores the game's GPU work, screen frozen): $([ -f "$GPUSTALL_FLAG" ] && game_up && echo "yes, since $(date -r "$(cat "$GPUSTALL_FLAG")" '+%H:%M:%S' 2>/dev/null || echo '?')" || echo no)"
    if [ -s "$GPU_LIVE" ]; then echo "- macOS GPU errors of the last game: $(LC_ALL=C grep -aoE 'kIOGPUCommandBufferCallbackError[A-Za-z]+' "$GPU_LIVE" | sort | uniq -c | awk '{printf "%s%s x%s", (NR > 1 ? ", " : ""), $2, $1}')"; fi
    if [ -s "$GPU_LIVE" ] && LC_ALL=C grep -aq '\[D3DMetal[]:]' "$GPU_LIVE"; then echo "- D3DMetal faults of the last game: $(LC_ALL=C grep -a '\[D3DMetal[]:]' "$GPU_LIVE" | head -n 3 | LC_ALL=C sed 's/.*\[D3DMetal[]:][^]]*\] *//' | LC_ALL=C cut -c1-160 | paste -sd '|' -)"; fi
    echo "- Windows environment: $(if prefix_making; then echo "being made right now"; elif prefix_ok; then echo ok; elif [ -d "$DRIVE_C" ]; then echo "HALF MADE, $(prefix_facts)"; else echo "not made"; fi)"
    echo "- Free disk space (data folder): $(free_bytes "$APP_HOME" | awk '{ printf "%.1f GB", $1 / 1e9; f = 1 } END { if (!f) printf "?" }')"
    echo "- Last auto quit: ${aq:-never}"
    echo "- GPU hang crash (Unreal GPUCrash/Hang): $(if [ -n "$gc" ]; then echo "last at ${gct:-?}, see $(basename "$gc")"; else echo never; fi)"
    echo "- Crash record (macOS crash report or Unreal crash folder at the end of a game): $(if [ -n "$cr" ]; then echo "last at ${crt:-?}, see $(basename "$cr")"; else echo never; fi)"
    echo "- Memory guard: $(if [ -n "$mq" ]; then echo "last quit a game with no window at ${mqt:-?}, see $(basename "$mq")"; else echo "never quit a game"; fi)"
    if [ -s "$MEMLOW_FLAG" ]; then echo "- Mac memory ran low while playing (last game): $(awk 'NR == 1 { print $1 }' "$MEMLOW_FLAG" | { read -r t; date -r "$t" '+%H:%M:%S' 2>/dev/null || echo "$t"; }), game $(awk 'NR == 1 { print $2 }' "$MEMLOW_FLAG") MB"; fi
    if [ -s "$MEMBIG_FLAG" ]; then echo "- The game got very big (last game): $(awk 'NR == 1 { print $1 }' "$MEMBIG_FLAG" | { read -r t; date -r "$t" '+%H:%M:%S' 2>/dev/null || echo "$t"; }), $(awk 'NR == 1 { print $2 }' "$MEMBIG_FLAG") MB"; fi
    echo "- Memory now: $(cmd_memory --short | grep -E '^(guard|mac_mb|pressure|wine_procs|wine_mb|game_mb)=' | tr '\n' ' ')"
    echo "- Download: $(cmd_download_status 2>/dev/null | awk -F= '$1=="state" || $1=="gb" || ($1=="from" || $1=="target") && $2 != "" || $1=="last_result" {printf "%s=%s ", $1, $2}')"
    perf_report
    report_short "$mq" "$mqe" "$gfx" "$dg" "$gl" "$dl" "$fz"
    if [ -s "$mg" ]; then report_tail "macOS GPU errors, last 45 min (kernel AGX lines and the game's Metal errors; counts first)" "$mg" 60; fi
    report_tail "Download history (old version -> new version, size)" "$DL_HISTORY" 20
    report_tail "Setup history (making the Windows environment)" "$SETUP_LOG" 60
    report_tail "Steps that failed while the launcher went on" "$SOFT_ERRORS" 25
    report_tail "Hang report" "$hung" 30
    while IFS= read -r fp; do   # 가장 새 것 둘 (긴 sample은 zip에만)
      [ -n "$fp" ] || continue
      printf '\n### Where the game stood when it froze (%s)\n```\n' "$(basename "$fp")"; freeze_brief "$fp" | LC_ALL=C cut -c1-900; printf '```\n'
    done <<< "$(freeze_files 2)"
    report_tail "GPU hang report" "$gc" 100
    report_tail "Crash record" "$cr" 80
    report_tail "Memory guard report" "$mq" 120
    if [ -s "$MEM_SERIES" ]; then report_tail "Memory before the game window, last game start (time, all Wine MB, game MB, processes, pressure, game CPU time, game threads)" "$MEM_SERIES" 30; fi
    report_tail "Performance per minute, last game (minutes since start, time, phase 0 no window yet / 1 first $PERF_EARLY min / 2 after, game in front, game MB, CPU %, FPS avg, lowest second, GPU ms, CPU W, GPU W, hottest CPU C, hottest GPU C)" "$PERF_SERIES" 70
    report_tail "Game and official launcher search history" "$EXES_HISTORY" 15
    report_tail "Game restarts (after an update)" "$PLAY_RESTARTS" 10
    report_tail "macOS Game Mode, set by the launcher" "$GM_LOG" 10
    report_tail "Launcher play log" "$(newest "$LOG_DIR"/play-*.log)" 30
    if [ -z "$dg" ] || [ "$dlog" != "$ll" ]; then report_tail "Official launcher log" "$ll" 20; fi   # 진단 기록이면 아래 요약이 대신해요
    # 실버 와인이 스스로 남기는 줄 (silver-dxmt-vram: 그래픽 메모리 값, silver-tzpoll: …). 게임은 공식 실행기의 자식이라
    # 이 줄들은 실행기 로그에 찍혀요. 로그 끝에 없을 수 있어서 따로 뽑아요 (같은 줄은 한 번만, 12줄까지).
    sl="$(grep -aE 'silver-[a-z-]+:' "$dlog" 2>/dev/null | LC_ALL=C tr -d '\r' | LC_ALL=C cut -c1-300 | awk '!seen[$0]++ && ++n <= 12' || true)"
    if [ -n "$sl" ]; then printf '\n### Silver Wine notes in the official launcher log\n```\n%s\n```\n' "$sl"; fi
    report_tail "Game log" "$gl" 60
    report_tail "FSR frame generation -> MetalFX bridge log (fsr_metalfx)" "$LOG_DIR/fsrmfx.log" 30
    if [ "$(setting fsr_metalfx)" = 1 ]; then   # 다리가 왜 안 쓰였는지 보려고: 쓸 수 있는 상태인지와 게임이 켤 때 읽는 Engine.ini 줄들
      printf '\n### FSR frame generation state\n```\nbridge usable: %s, applied mark: %s\n' \
        "$(fsr_metalfx_dir >/dev/null 2>&1 && echo yes || echo no)" "$([ -f "$FSR_FG_MARK" ] && tr '\n' ' ' < "$FSR_FG_MARK" || echo none)"
      awk '{ sub(/\r$/, "") } /^\[/ { sec = $0 } /FI\.Load|DLSSG\.Load|FrameGen|FrameInterp/ { print sec " " $0 }' \
        "$(saved_dir)/Config/WindowsClient/Engine.ini" 2>/dev/null | LC_ALL=C cut -c1-200 | head -n 20
      printf '```\n'
    fi
    if [ -n "$gfx" ] && [ -f "$gfx" ]; then report_tail "Graphics check-up (./silverctl.sh gfx-probe)" "$gfx" 120; fi
    if [ -n "$dg" ]; then
      printf '\n### Diagnostic log (%s)\n```\n%s\n```\n' "$(basename "$dlog")" "$dg"
      printf '\n### Diagnostic log, first lines\n```\n'; head -n 40 "$dlog" | LC_ALL=C tr -d '\r' | LC_ALL=C cut -c1-220; printf '```\n'
    fi
    report_tail "DXMT log" "$dl" 30
    report_tail "DXMT DXGI log" "$(newest "$LOG_DIR"/SilverPalaceClient*_dxgi.log)" 20
    true
  } 2>/dev/null | redact > "$f"
  echo "report=$f"
  local z; if z="$(REPORT_MG="$mg" report_zip "$f" "$hung" "$gc" "$mq" "$gfx" "$ll" "$dlog" "$gl" "$dl")"; then echo "report_zip=$z"; fi
  [ -z "$inc" ] || incidents_prune
}
# 멈추거나 튕긴 그 순간에 보고서와 로그를 zip으로 떠 둬요. 실행기 로그는 게임시작마다 새로 생기고 자동 삭제(log_keep_days)도
# 있어서, 나중에 문제 보고를 누르면 그때 로그가 없을 수 있어요 (12/20). incidents 폴더는 자동 삭제가 보지 않고, 최근 INCIDENT_KEEP개만 둬요.
# 아무 데도 보내지 않아요. 보내기는 사용자가 앱에서 누를 때만 해요.
INCIDENT_DIR="$LOG_DIR/incidents"
INCIDENT_KEEP=10
incident_capture() { # <종류>
  ( cmd_report --incident "$1" ) >/dev/null 2>&1 || missed "save a report of the $1"
}
incidents_prune() {
  local z
  ls -1t "$INCIDENT_DIR"/report-*.zip 2>/dev/null | tail -n +$((INCIDENT_KEEP + 1)) | while IFS= read -r z; do
    rm -f "$z" "${z%.zip}.txt" "${z%.zip}-macos-gpu.log"
  done
  return 0
}
incident_latest_read() { # "<때> <종류> <zip>" (없으면 빈칸)
  local f z="" b t k
  REPLY=""
  [ -d "$INCIDENT_DIR" ] || return 0
  for f in "$INCIDENT_DIR"/report-*.zip; do   # 가장 새 것 (같은 때면 이름이 앞선 것)
    [ -e "$f" ] || continue
    if [ -z "$z" ] || [ "$f" -nt "$z" ]; then z="$f"; fi
  done
  [ -n "$z" ] || return 0
  b="${z##*/}"; b="${b%.zip}"; k="${b#report-????????-??????-}"
  t="$(stat -f%m "$z" 2>/dev/null || echo 0)"
  REPLY="$t $k $z"
}
# macOS 로그의 GPU 오류 줄 (관리자 권한 없이). 커널의 AGX 채널 오류와 GPU 재시작, 게임의 GPU 작업 시간 초과/버림, Metal 4 큐 오류.
# 다른 앱이 쓴 같은 줄도 섞일 수 있어요. 한 번 멈추면 1초에 1000줄 넘게 찍혀서 종류별 수를 먼저 적고 마지막 줄만 남겨요.
macos_gpu_log() { # <분>
  local t
  [ -x /usr/bin/log ] || return 0
  t="$(mktemp "${TMPDIR:-/tmp}/silver-gpu.XXXXXX")" || return 0
  timed 90 /usr/bin/log show --last "${1:-30}m" --style compact --predicate \
    'eventMessage CONTAINS "kIOGPUCommandBufferCallbackError" OR eventMessage CONTAINS "AGX:" OR eventMessage CONTAINS "GPURestart" OR eventMessage CONTAINS "Deny submissions" OR eventMessage CONTAINS "MTL4CommandQueueErrorDomain"' \
    2>/dev/null | LC_ALL=C grep -av '^Timestamp\|^Filtering' > "$t" || true
  if [ -s "$t" ]; then
    echo "counts:"
    LC_ALL=C grep -aoE 'kIOGPUCommandBufferCallbackError[A-Za-z]+|AGX: [A-Za-z ]{4,40}|GPURestart[s]?|Deny submissions|MTL4CommandQueueErrorDomain' "$t" | sort | uniq -c | sort -rn | head -n 20
    echo "lines (first 20, last 300):"
    head -n 20 "$t" | LC_ALL=C cut -c1-400; echo "..."; tail -n 300 "$t" | LC_ALL=C cut -c1-400
  fi
  rm -f "$t"
}
# 보고서 zip을 베타 서버로 보내요 (베타 앱, 앱에서 사용자가 ‘디스코드에 올리기’를 누를 때만). 서버가 개발자용 디스코드 보고 채널에
# 올려요 (beta/worker.js POST /v1/report). 런처가 logs/ 아래에 만든 zip만 보내요. 그 안은 보고서처럼 개인 정보를 가렸고,
# 게임이나 공식 실행기의 명령줄(로그인 값이 들어 있어요)은 처음부터 넣지 않아요.
cmd_report_upload() { # <zip> [<한 줄 설명>]
  local z="${1:-}" note="${2:-}" auth out code real logs id
  [ "$CHANNEL" = beta ] && [ -n "$BETA_API" ] || die "디스코드로 바로 보내기는 베타 앱에서만 돼요."
  [ -f "$z" ] && [[ "$z" == *.zip ]] || die "보낼 보고서 파일이 없어요."
  real="$(cd "$(dirname "$z")" && pwd -P)/"; logs="$(cd "$LOG_DIR" && pwd -P)/"
  case "$real" in "$logs"*) ;; *) die "런처가 만든 보고서만 보낼 수 있어요." ;; esac
  [ "$(file_size "$z")" -le 25000000 ] || die "보고서가 너무 커요."
  auth="$(beta_auth_file)" || die "베타 코드가 없어요. 설정 > 일반에서 넣어 주세요."
  note="$(printf '%s' "$note" | LC_ALL=C tr -d '\000-\010\013-\037' | head -c 1500 || true)"
  out="$(mktemp "${TMPDIR:-/tmp}/silver-up.XXXXXX")"
  say "보고서 보내는 중"
  code="$(curl -sS --proto '=https' --connect-timeout 10 --max-time 300 -A "Mozilla/5.0" -H "@$auth" -o "$out" -w '%{http_code}' \
    -F "file=@$z;type=application/zip;filename=$(basename "$z")" --form-string "note=$note" \
    --form-string "app=$(plist_get "$(app_bundle_path)" CFBundleShortVersionString)" "$BETA_API/v1/report" 2>/dev/null)" || code=000
  rm -f "$auth"
  id="$(tr -cd 'A-Za-z0-9_-' < "$out" 2>/dev/null | head -c 40 || true)"; rm -f "$out"
  case "$code" in
    200) echo "report_upload=ok $id" ;;
    401|403) die "베타 서버가 베타 코드를 받지 않아요. 설정 > 일반에서 확인해 주세요." ;;
    404|501) die "베타 서버가 아직 보고서를 받지 않아요. GitHub로 보내 주세요." ;;
    000) die "베타 서버에 닿지 않아요." ;;
    *) die "보고서를 보내지 못했어요 (HTTP %s)." "$code" ;;
  esac
}
# 보고서 zip: GitHub 주소에는 보고서 앞부분만 들어가서 (이슈 #16: 성능 기록 중간에서 잘리고 FSR 다리 로그가 빠졌어요), 보고서 전체와
# 로그들을 가린 채로 하나의 zip에 담아요. 앱이 Finder에 띄워서 이슈 페이지에 끌어다 놓게 해요. GitHub 첨부는 25MB까지라 파일마다
# 끝 REPORT_ZIP_LINES줄만 넣고, 그래도 크면 줄 수를 줄여서 다시 만들어요.
REPORT_ZIP_LINES=20000
REPORT_ZIP_MAX=24000000
report_zip_add() { # <파일> [이름] [head]  끝(head면 앞) $n줄을 가려서 $d/report/logs/에 넣어요 (report_zip 안에서만, UTF-16 로그도 읽히게 NUL은 지워요)
  [ -n "$1" ] && [ -f "$1" ] || return 0
  local name="${2:-$(basename "$1")}"
  [ ! -e "$d/report/logs/$name" ] || return 0
  tail -c 40000000 "$1" 2>/dev/null | LC_ALL=C tr -d '\000\r' | "${3:-tail}" -n "$n" | redact | LC_ALL=C cut -c1-2000 2>/dev/null > "$d/report/logs/$name" || true
}
report_zip() { # <보고서> <멈춤> <GPU 멈춤> <메모리 지킴이> <그래픽 점검> <실행기 로그> <진단 로그> <게임 로그> <DXMT 로그>  zip 경로를 찍어요
  local f="$1" d z n="$REPORT_ZIP_LINES" p crash
  z="${f%.txt}.zip"
  d="$(mktemp -d "${TMPDIR:-/tmp}/silver-report.XXXXXX")" || return 1
  crash="$(ue_crash_globs | while IFS= read -r p; do echo "$(stat -f%m "$p" 2>/dev/null || echo 0) $p"; done | sort -rn | head -n 1 | cut -d' ' -f2-)"
  while :; do
    rm -rf "${d:?}/report"; mkdir -p "$d/report/logs"
    cp "$f" "$d/report/report.txt" || { rm -rf "$d"; return 1; }
    report_zip_add "$6"; report_zip_add "$7"
    while IFS= read -r p; do report_zip_add "$p"; done < <(ls -t "$LOG_DIR"/launcher-*.log 2>/dev/null | head -n 2; ls -t "$LOG_DIR"/play-*.log 2>/dev/null | head -n 3)
    [ -z "$8" ] || report_zip_add "$8" "game-$(basename "$8")"
    report_zip_add "$LOG_DIR/fsrmfx.log"; report_zip_add "$SOFT_ERRORS"
    while IFS= read -r p; do report_zip_add "$p" "" head; done <<< "$(freeze_files 4)"
    report_zip_add "$2"; report_zip_add "$3"; report_zip_add "$4"; report_zip_add "$5"
    report_zip_add "$9"; report_zip_add "$(newest "$LOG_DIR"/SilverPalaceClient*_dxgi.log)"
    report_zip_add "$PERF_SERIES" perf-series.txt; report_zip_add "$PERF_SERIES.prev" perf-series-before.txt
    report_zip_add "$MEM_SERIES" memory-series.txt; report_zip_add "$SENSOR_SERIES" sensors-series.txt
    report_zip_add "$FPS_HISTORY" fps-history.txt; report_zip_add "$EXES_HISTORY" exes-history.txt
    report_zip_add "${REPORT_MG:-}" macos-gpu.log; report_zip_add "$GPU_LIVE" gpu-live.log; report_zip_add "$GPU_HANGS" gpu-hangs.txt
    report_zip_add "$(gus_file)" GameUserSettings.ini; report_zip_add "$(saved_dir)/Config/WindowsClient/Engine.ini" Engine.ini
    if [ -n "$crash" ] && [ -d "$crash" ]; then   # 가장 최근 게임 크래시 폴더의 로그와 크래시 내용 (덤프 파일은 빼요)
      for p in "$crash"/*.log "$crash"/*.runtime-xml; do report_zip_add "$p" "crash-$(basename "$p")"; done
    fi
    rm -f "$z"
    ditto -c -k --keepParent "$d/report" "$z" 2>/dev/null || { rm -rf "$d"; return 1; }
    [ "$(file_size "$z")" -gt "$REPORT_ZIP_MAX" ] && [ "$n" -gt 500 ] || break
    n=$((n / 4))
  done
  rm -rf "$d"
  echo "$z"
}
