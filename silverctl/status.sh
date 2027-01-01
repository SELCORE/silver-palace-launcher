# shellcheck shell=bash
# status: status, check-up, logs

# 앱이 켜져 있는 내내 몇 초마다 돌려요 (app/Poll.swift의 PollPace). 그래서 프로그램과 하위 셸을 되도록 띄우지 않아요: 파일은 first_line과 read로 읽고, 없는 파일을 읽으려고
# awk를 띄우지 않고, 프로세스는 proc_snap으로 한 번만 찾아요. test/poll-cost.sh가 띄운 수를 세서 상한을 넘으면 실패해요.
# 찾아보는 일(프로세스, 남은 공간)은 여기서 하고, 파일을 읽어 줄을 만드는 일은 status_lines나 Swift 판(core/Status.swift)이 해요.
# status_lines에 줄을 더하면 Swift 판에도 더해요: 답이 다르면 test/core-parity.sh가 실패해요.
cmd_status() {
  local now v gup=0 lup=0 vram dls arm need free snap moving=0 inst="" wine=off due=0 warm=0
  echo "home=$APP_HOME"
  if home_missing; then   # 데이터 폴더를 옮겨 둔 디스크가 빠져 있어요
    echo "home_missing=1"; echo "home_real=$(readlink "$APP_HOME")"
    case "$(readlink "$APP_HOME")" in /Volumes/*) echo "home_disk=$(readlink "$APP_HOME" | cut -d/ -f3)" ;; esac   # 디스크 이름
    echo "runtime=없음"; echo "prefix=없음"; echo "game_running=0"; echo "launcher_running=0"; echo "running=0"
    return 0
  fi
  proc_snap; macos_load
  play_close_stale
  exes_refresh
  now="$(date +%s)"
  if game_up; then gup=1; fi
  if launcher_up; then lup=1; fi
  vram_cap_mb_read; vram="$REPLY"
  d3dmetal_dl_list_read; dls="$REPLY"
  if arm64_ready; then arm=1; elif [ -n "$ARM64_SHA256" ]; then arm=macos; else arm=0; fi   # macos: 나와 있지만 이 macOS에서는 안 돼요
  space_need_read; need="$REPLY"; free=""
  if [ "$need" -gt 0 ]; then game_dir_read; free="$(free_bytes "$REPLY")"; fi   # 더 받을 게 있을 때만 재요
  snap_before_read; snap="$REPLY"
  if [ -f "$MOVE_LOG" ] && move_live; then moving=1; fi
  if [ -d "$INSTALLER_DIR" ] && installer_any; then inst="$(installer_find)"; fi
  if wine_running; then
    local DL_PEEK=1   # 받는 중인지는 보기만 해요 (dl_sample)
    if launcher_releasable || leftover_wine; then wine=idle; else wine=busy; fi
  elif procs_named && [ -n "$(wine_orphans)" ]; then wine=leftover; fi
  if shader_warm_due; then due=1; fi
  if warm_running; then warm=1; fi
  CORE_FACTS=""
  core_fact now "$now"; core_fact game_running "$gup"; core_fact launcher_running "$lup"; core_fact wine "$wine"
  core_fact runtime_latest "$RUNTIME_NAME"; core_flag runtime_pinned runtime_sha_ready; core_flag runtime_lite lite_ready; core_fact runtime_arm64 "$arm"
  core_fact vram_cap_mb "$vram"; core_fact d3dmetal_dl "$dls"; core_fact disk_need "$need"; core_fact disk_free "$free"
  core_fact snapshot_before "$snap"; core_fact moving "$moving"; core_fact installer "$inst"
  core_fact shader_warm_due "$due"; core_fact shader_warm_running "$warm"
  core_answer status status_lines
}
status_lines() {   # cmd_status의 변수(now, gup, wine, …)를 봐요
  local v l
  runtime_active_read 없음; echo "runtime=$REPLY"
  engine_current_read; v="$REPLY"; setting_read engine; echo "engine=$v (설정 $REPLY)"
  first_line "$ENGINE_DIR/d3dmetal/VERSION" 없음; echo "d3dmetal=$REPLY"
  echo "vram_cap_mb=$vram"
  echo "d3dmetal_dl=$dls"
  flag01 d3dmetal_chosen test -f "$ENGINE_DIR/d3dmetal/.chosen"
  if ace_builtin; then echo "ace=내장"; else echo "ace=없음"; fi
  echo "runtime_latest=$RUNTIME_NAME"
  setting_read runtime_flavor; echo "runtime_flavor=$REPLY"
  flag01 low_spec test -f "$LOW_SPEC_SAVED"
  flag01 runtime_lite lite_ready
  echo "runtime_arm64=$arm"
  echo "disk_need=$need"; echo "disk_free=$free"
  flag01 runtime_update runtime_outdated
  flag01 runtime_custom runtime_custom
  prev_runtime_read || true
  echo "runtime_rollback=$REPLY"   # 되돌릴 수 있는 이전 Wine (설정 > 일반 > 업데이트 되돌리기)
  flag01 runtime_held runtime_held
  dxmt_why_read; echo "dxmt_why=$REPLY"
  echo "snapshot_before=$snap"   # "<id> <때>": 게임이나 Wine이 업데이트되기 전 스냅샷 (없으면 빈칸)
  echo "moving=$moving"
  first_line "$RUNTIME_UPDATED" 0; echo "runtime_updated_at=$REPLY"
  if prefix_ok && [ ! -f "$PREFIX_PENDING" ]; then echo "prefix=있음"; else echo "prefix=없음"; fi   # drive_c만 있고 시스템 파일이 없으면 없음: 준비 시작이 다시 만들어요 (이슈 #17)
  v=0
  if [ -f "$APP_HOME/exes.conf" ] && [ -s "$APP_HOME/exes.conf" ]; then
    while IFS= read -r l || [ -n "$l" ]; do case "$l" in game=*|launcher=*) echo "$l"; v=1 ;; esac; done 2>/dev/null < "$APP_HOME/exes.conf" || true
  fi
  if [ "$v" = 0 ]; then echo "game="; echo "launcher="; fi
  echo "installer=$inst"
  echo "game_running=$gup"
  echo "launcher_running=$lup"
  flag01 launcher_paused test -f "$PAUSED_FLAG"
  # running: Wine이 떠 있어요. wine_busy: Wine을 바꾸거나 정리하려면 기다려야 해요 (쉬고 있는 실행기만 떠 있으면 아니에요)
  case "$wine" in
    busy) echo "running=1"; echo "wine_busy=1" ;;
    idle) echo "running=1"; echo "wine_busy=0" ;;
    # wineserver 없이 남은 이 런처의 .exe (멈춘 게임 같은): 강제 종료 단추가 보이게 돌고 있다고 알려요
    leftover) echo "running=1"; echo "wine_busy=0"; echo "leftover=1" ;;
    *) echo "running=0"; echo "wine_busy=0" ;;
  esac
  flag01 home_moved test -L "$APP_HOME"
  v=""; if [ -f "$PLAY_OPEN" ]; then read -r v _ 2>/dev/null < "$PLAY_OPEN" || true; fi
  echo "play_open=$v"
  flag01 game_hung test -f "$HUNG_FLAG"
  flag01 gpu_stall test -f "$GPUSTALL_FLAG"
  # 멈춤이 판 시작 몇 초 뒤였는지: 앱이 타이틀·로그인 단계(진행이 사라질 게 없을 때)의 멈춤만 저절로 다시 켜요
  local gsa="" gst="" gso=""
  if [ -f "$GPUSTALL_FLAG" ] && [ -f "$PLAY_OPEN" ]; then read -r gst _ < "$GPUSTALL_FLAG" || true; read -r gso _ < "$PLAY_OPEN" || true; fi
  if [[ "$gst" =~ ^[0-9]{1,12}$ && "$gso" =~ ^[0-9]{1,12}$ ]]; then gsa=$((10#$gst - 10#$gso)); fi   # 글자가 섞인 파일로 셈하면 status가 여기서 멈춰요
  echo "gpu_stall_after=$gsa"
  first_line "$AUTOQUIT_FLAG" 0; echo "auto_quit_at=$REPLY"
  local mqt="" mqm=""
  if [ -f "$MEMQUIT_FLAG" ]; then read -r mqt mqm _ 2>/dev/null < "$MEMQUIT_FLAG" || true; fi
  echo "mem_quit=${mqt:+$mqt $mqm}"   # "<때> <MB>"
  v=""; if [ -f "$MEMLOW_FLAG" ]; then first_line "$MEMLOW_FLAG"; v="$REPLY"; fi
  echo "mem_low=$v"   # "<때> <게임 MB>": 마지막 판에서 노는 동안 맥 메모리가 거의 찼어요
  v=""; if [ -f "$MEMBIG_FLAG" ]; then first_line "$MEMBIG_FLAG"; v="$REPLY"; fi
  echo "mem_big=$v"   # "<때> <게임 MB>": 마지막 판에서 게임이 멈칫거리기 쉬운 크기까지 커졌어요
  local gct="" gcm="" gc4=""
  if [ -f "$GPUCRASH_FLAG" ]; then read -r gct gcm gc4 _ 2>/dev/null < "$GPUCRASH_FLAG" || true; fi
  echo "gpu_crash=${gct:+$gct $gcm $gc4}"   # "<때> <그때 MetalFX 0/1> <그때 Metal 4 0/1>"
  # 최근 2주 GPU 멈춤 "<때>:<MetalFX>:<Metal 4>,..." (앱이 두 번째 멈춤 뒤 게임시작 때 끄자고 물어봐요)
  v=""; if [ -f "$GPU_HANGS" ]; then v="$(LC_ALL=C awk -v t0="$(( now - 14 * 86400 ))" '$1 ~ /^[0-9]+$/ && length($1) <= 12 && $1 >= t0 {printf "%s%s:%s:%s", (n++ ? "," : ""), $1, $2, $3}' "$GPU_HANGS" 2>/dev/null || true)"; fi
  echo "gpu_hangs=$v"
  v=""; if [ -f "$METAL4_RESET" ]; then read -r v l _ 2>/dev/null < "$METAL4_RESET" || true; [ "$l" = 1 ] || v=""; fi
  echo "metal4_reset=$v"   # "<때>": 켜 두었던 Metal 4를 한 번 끈 때 (없으면 빈칸). 파일은 "<때> <1|0>" 한 줄이에요
  local crt=""
  if [ -f "$CRASH_FLAG" ]; then read -r crt _ 2>/dev/null < "$CRASH_FLAG" || true; fi
  echo "crash=${crt}"   # "<때>": 마지막으로 크래시 기록이 남은 판
  # "<때> <원인>": 지난 판이 꺼진 원인 (앱이 한 번 알리고 고치는 단추를 보여요). 2주 지난 건 내보내지 않아요
  v=""; if [ -f "$CAUSE_FLAG" ]; then v="$(LC_ALL=C awk -v t0="$(( now - 14 * 86400 ))" '$1 ~ /^[0-9]+$/ && length($1) <= 12 && $1 >= t0 { print $1, $2; exit }' "$CAUSE_FLAG" 2>/dev/null || true)"; fi
  echo "crash_cause=$v"
  # 최근 24시간에 잘못 끝난 판 "<때>:<원인>:<안전 0/1>,..." (보통 판에서 되풀이되면 앱이 안전 모드를 권해요)
  v=""; if [ -f "$BAD_ENDS" ]; then v="$(LC_ALL=C awk -v t0="$(( now - 86400 ))" '$1 ~ /^[0-9]+$/ && length($1) <= 12 && $1 >= t0 { printf "%s%s:%s:%s", (n++ ? "," : ""), $1, $2, $3 + 0 }' "$BAD_ENDS" 2>/dev/null || true)"; fi
  echo "bad_ends=$v"
  if [ -f "$SAFE_RUN" ] && [ "$gup" = 1 ]; then echo "safe_run=1"; else echo "safe_run=0"; fi   # 지금 켜진 게임이 안전 모드예요
  v=""; if [ -f "$SAFE_RESULT" ]; then v="$(LC_ALL=C awk 'NR == 1 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && ($3 == "ok" || $3 == "bad") { print $1, $2, $3 }' "$SAFE_RESULT" 2>/dev/null || true)"; fi
  echo "safe_result=$v"   # "<끝난 때> <논 초> <ok|bad>"
  local spl=""
  if [ "$gup" = 1 ] && [ -f "$SHADER_PREP" ]; then
    spl="$(LC_ALL=C awk 'NR == 1 && $1 ~ /^[0-9]+$/ && ($2 == "building" || $2 == "settled") && $3 ~ /^[0-9]+$/ && $4 ~ /^-?[0-9]+$/ && $5 ~ /^-?[0-9]+$/ { print $1, $2, $3, $4, $5, $6 + 0 }' "$SHADER_PREP" 2>/dev/null || true)"
    [ -n "$spl" ] && [ $(( now - ${spl%% *} )) -le 60 ] || spl=""
  fi
  echo "shader_prep=${spl#* }"   # "<building|settled> <저장분 KB> <이 판에서 늘어난 KB> <지난 1분 KB> <오래 걸리는 첫 준비 0/1>" (셰이더를 새로 만드는 판에서만)
  v=""; if [ -f "$REC_MARK" ]; then v="$(LC_ALL=C awk 'NR == 1 && $1 ~ /^[0-9]+(\.[0-9]+)?$/ { sub(/\..*/, "", $1); print $1 }' "$REC_MARK" 2>/dev/null || true)"; fi
  echo "rec_fps_applied=$v"   # 녹화 모드가 게임 설정에 넣어 둔 프레임 제한
  flag01 game_mode_forced test -f "$GM_FORCED"
  incident_latest_read
  echo "incident=$REPLY"   # "<때> <종류> <zip>": 멈춤이나 크래시 순간에 떠 둔 마지막 보고서
  local lv=""
  if [ "$gup" = 1 ] && [ -f "$LIVE_FILE" ]; then first_line "$LIVE_FILE"; lv="$REPLY"; [[ "${lv%% *}" =~ ^[0-9]+$ ]] && [ $(( now - ${lv%% *} )) -le 30 ] || lv=""; fi
  echo "live=${lv#* }"   # "<FPS|-> <게임 MB|-> <CPU °C|-> <GPU °C|->" (메뉴 막대, 게임 중일 때만)
  echo "shader_warm_due=$due"; echo "shader_warm_running=$warm"
  playtime_lines "$now" status
}
# 한 번에 점검: "check=<항목>|<ok|warn|fail>|<값>" 줄을 찍어요 (앱이 항목마다 설명과 고치기 단추를 붙여요).
# 아무것도 켜거나 바꾸지 않아요. 항목: disk runtime prefix rosetta graphics game launcher download space leftovers network
diag() { echo "check=$1|$2|${3:-}"; }
# 게임 폴더의 게임 버전 (Saved/Version/Version.txt, 없으면 빈칸)
game_version_read() {
  local f v=""
  game_dir_read
  f="$REPLY/SilverPalace/Saved/Version/Version.txt"   # 늘 여기 있어요. 없을 때만 찾아봐요
  [ -f "$f" ] || f="$(find "$REPLY" -maxdepth 4 -path '*Saved/Version/Version.txt' 2>/dev/null | head -1 || true)"
  REPLY=""
  [ -n "$f" ] && [ -f "$f" ] || return 0
  IFS= read -r -d '' -n 40 v 2>/dev/null < "$f" || true   # 앞 40글자, 줄바꿈은 빼요
  v="${v//$'\r'/}"; REPLY="${v//$'\n'/}"
}
game_version() { local REPLY; game_version_read; printf '%s' "$REPLY"; }
# 이 런처의 Wine에서 누가 켠 프로그램이 돌고 있나요? Wine이 스스로 켜는 것과 게임, 공식 실행기에 딸린 것이 아니면 다 그래요
# (메모장도요: 이름을 아는 도구만 세면 저절로 하는 업데이트가 쓰던 프로그램을 꺼요). 이름만 맞는 건 다른 Wine 것이어도 비켜 줘요
WINE_OWN='^"?([a-z]:\\windows\\(system32|syswow64)\\)?((services|winedevice|plugplay|svchost|rpcss|conhost|start|spoolsv|tabtip|winemenubuilder|dllhost|wmiprvse)\.exe"?( |$)|explorer\.exe"? /desktop)'
wine_program_open() {
  local pid args
  pgrep -if '(winecfg|regedit|cmd|wineboot|winetricks|explorer /desktop|control|taskmgr)(\.exe)?( |$)|(setup|install)[^/\\]*\.exe' >/dev/null 2>&1 && return 0
  while read -r pid args; do
    case "$args" in *SilverPalace*|*"Silver Palace"*|*AntiCheatExpert*) continue ;; esac
    if grep -qiE "$WINE_OWN" <<< "$args"; then continue; fi
    if pid_ours "$pid"; then return 0; fi
  done < <(proc_list '\.[Ee][Xx][Ee]')
  return 1
}
# 남은 Wine: 게임과 실행기, 게임시작 없이 wineserver만 떠 있고 누가 켠 프로그램도 없을 때.
# 다시 켜질 게임을 기다리는 중이거나 다른 명령이 Wine을 바꾸는 중이어도 아니에요. wine_idle이 이걸 보고 꺼요
leftover_wine() {
  wine_running && ! game_up && ! launcher_up && ! play_starting && ! watch_alive && ! change_live && ! prefix_making && ! wine_program_open
}
cmd_diagnose() {
  local g="" l="" v free need st net
  if home_missing; then diag disk fail "$(readlink "$APP_HOME")"; return 0; fi
  # 인터넷 확인은 다른 점검과 겹쳐 돌려요 (응답이 오면, 제한에 걸린 403이어도 닿는 거예요)
  curl -sS -o /dev/null --max-time 6 https://api.github.com 2>/dev/null & net=$!
  diag disk ok "$(home_real)"
  if [ ! -x "$WINE_DIR/bin/wine" ]; then diag runtime fail ""
  elif runtime_outdated; then diag runtime warn "$(runtime_active)"
  else diag runtime ok "$(runtime_active)"; fi
  if prefix_ok; then diag prefix ok ""; else diag prefix fail ""; fi
  if rosetta_ok; then diag rosetta ok ""; else diag rosetta fail ""; fi
  if macos_old || macos_below_recommended; then diag macos warn "$(macos_version)"; else diag macos ok "$(macos_version)"; fi
  if [ "$(mac_memory_mb)" -lt 16384 ]; then diag memory warn "$(mac_memory_mb)"; else diag memory ok "$(mac_memory_mb)"; fi   # 게임 권장 16GB
  v="$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || true)"
  if [ -n "$v" ]; then diag graphics ok "D3DMetal $v"; else diag graphics warn "DXMT"; fi
  if [ -d "$DRIVE_C" ]; then g="$(exe_of game)"; l="$(exe_of launcher)"; fi
  if [ -n "$g" ] && [ -f "$g" ]; then diag game ok "$(game_version)"; else diag game fail ""; fi
  if [ -z "$l" ] || [ ! -f "$l" ]; then diag launcher fail ""
  elif game_up; then diag launcher ok game
  elif launcher_up; then
    if [ -f "$SHOW_FLAG" ]; then diag launcher ok shown
    elif [ -f "$PAUSED_FLAG" ]; then diag launcher ok paused
    else diag launcher ok running; fi
  else diag launcher ok off; fi
  st="$(dl_state)"
  case "$st" in stalled|paused) diag download warn "$st" ;; *) diag download ok "${st:-none}" ;; esac
  need="$(space_need)"; free="$(free_bytes "$(game_dir)")"; free="${free:-0}"
  if [ "$need" -gt 0 ] && [ "$free" -lt "$need" ]; then diag space fail "$free|$need"
  elif [ "$free" -lt 10737418240 ]; then diag space warn "$free|$need"
  else diag space ok "$free|$need"; fi
  # 3초 넘게 남아 있을 때만 (게임이 막 꺼진 뒤 wineserver가 잠깐 남는 건 빼요)
  if leftover_wine && sleep 3 && leftover_wine; then diag leftovers warn ""; else diag leftovers ok ""; fi
  if wait "$net"; then diag network ok ""; else diag network warn ""; fi
  return 0
}
cmd_logs() { mkdir -p "$LOG_DIR"; open "$LOG_DIR"; }
# 지워도 되는 로그 폴더 파일을 오래된 것부터 한 줄에 하나씩 찍어요 (정리의 ‘로그와 문제 보고서’와 자동 삭제가 같이 써요).
# 게임시작 시간 기록(play-times.log), 앱이 알리고 있는 멈춤 보고서, 아직 쓰고 있을 수 있는 가장 새 게임·실행기 로그는 빼요.
# 로그 파일 이름은 이 스크립트가 만든 것이라 빈칸이 없어요
log_diag_keep() { # 보고서가 볼 진단 기록(게임이 켜졌던 가장 새 실행기 로그)과 그 조각들
  local d; d="$(diag_log_pick)"; [ -n "$d" ] || return 0
  wine_log_files "$d"
}
log_candidates() {
  local keep name NL=$'\n'
  [ -d "$LOG_DIR" ] || return 0
  name="$(newest "$LOG_DIR"/launcher-*.log)"   # 가장 새 실행기 로그는 조각과 조각 순서 표시(.tail-cur)까지 같이 남겨요
  keep="$NL$PLAY_TIMES$NL$SETUP_LOG$NL$(newest "$LOG_DIR"/play-*.log)$NL$(wine_log_files "$name")$NL$(log_diag_keep)$NL$(if [ -f "$HUNG_FLAG" ]; then cut -d' ' -f2- "$HUNG_FLAG"; fi)$NL$(if [ -f "$MEMQUIT_FLAG" ]; then cut -d' ' -f3- "$MEMQUIT_FLAG"; fi)$NL$(if [ -f "$GPUCRASH_FLAG" ]; then cut -d' ' -f4- "$GPUCRASH_FLAG"; fi)$NL$(if [ -f "$CRASH_FLAG" ]; then cut -d' ' -f2- "$CRASH_FLAG"; fi)$NL"
  ls -1tr "$LOG_DIR" 2>/dev/null | while IFS= read -r name; do
    [ -f "$LOG_DIR/$name" ] || continue
    case "$keep" in *"$NL$LOG_DIR/$name$NL"*) continue ;; esac
    echo "$LOG_DIR/$name"
  done
  return 0
}
# 로그와 문제 보고서 자동 삭제: log_keep_days일보다 오래된 것을 지우고, 그래도 log_max_gb GB를 넘으면 오래된 것부터 지워요
# (0이면 그 조건은 꺼요. 크기는 지워도 되는 파일만 재요). 앱이 켜질 때, 게임시작 때, 설정을 바꿀 때 돌아요
logs_prune() {
  local d g f cands kb=0 max=-1 old="" NL=$'\n'
  d="$(setting log_keep_days)"; g="$(setting log_max_gb)"
  case "$d" in ""|*[!0-9]*) d=0 ;; esac
  case "$g" in ""|*[!0-9]*) g=0 ;; esac
  [ "$d$g" != 00 ] && [ -d "$LOG_DIR" ] || return 0
  [ "$d" = 0 ] || old="$NL$(find "$LOG_DIR" -mindepth 1 -maxdepth 1 -type f -mmin "+$((d * 1440))" 2>/dev/null || true)$NL"
  cands="$(log_candidates)"; [ -n "$cands" ] || return 0   # 목록은 한 번만 만들어요 (진단 기록을 고르느라 로그를 훑어요)
  [ "$g" = 0 ] || { max=$((g * 1048576)); kb="$(printf '%s\n' "$cands" | paths_kb)"; }
  printf '%s\n' "$cands" | while IFS= read -r f; do   # 오래된 것부터라서, 기간도 크기도 걸리지 않는 파일이 나오면 그다음은 모두 남겨요
    case "$old" in *"$NL$f$NL"*) ;; *) [ "$max" -ge 0 ] && [ "$kb" -gt "$max" ] || break ;; esac
    [ "$max" -lt 0 ] || kb=$((kb - $(kb_of "$f")))
    rm -f "$f"
  done
  return 0
}
cmd_open_c() { need_prefix; open "$DRIVE_C"; }
cmd_open_game() {
  local e; e="$(exe_of game)"; [ -n "$e" ] || e="$(exe_of launcher)"
  if [ -n "$e" ] && [ -f "$e" ]; then open -R "$e"; else need_prefix; mkdir -p "$GAME_ROOT"; open "$GAME_ROOT"; fi
}
cmd_wine_terminal() {
  need_prefix
  local rc; rc="$(mktemp)"
  ! runtime_arm64 || echo 'export USER=crossover' > "$rc"   # wine_env와 같아요
  printf 'export ROSETTA_ADVERTISE_AVX=1 WINEPREFIX=%q PATH=%q:$PATH DYLD_FALLBACK_LIBRARY_PATH=%q\ncd %q\necho "Wine 환경이 잡혔어요: wine, winecfg, regedit"\n' \
    "$PREFIX" "$WINE_DIR/bin" "$WINE_DIR/lib:$WINE_DIR/lib/external:/usr/lib" "$DRIVE_C" >> "$rc"
  osascript -e "tell application \"Terminal\" to do script \"source '$rc'\"" >/dev/null
}
# 게임 파일 검사 (읽기만 해요): 공식 실행기의 파일 목록(manifest)은 암호화되어 있어서 우리가 파일마다 맞는지 따지지 않아요.
# 겉으로 보이는 문제만 찾아요: 게임 실행 파일, Paks 폴더, 크기가 0인 게임 데이터(.pak .utoc .ucas .sig), 받다 만 조각, 남은 자리.
# 고치는 건 공식 실행기 몫이에요: 앱이 공식 실행기 창을 열고, 거기 있는 복구(파일 검사)로 깨진 파일만 다시 받게 안내해요.
# 우리가 게임 파일을 지우거나 받지 않아요 (안티치트·약관). 찍는 줄: "gc=<항목>|<ok|warn|fail>|<값>", 마지막에 gc_result=ok|warn|fail
cmd_game_check() {
  local g dir paks n z zl dl parts free res=ok
  need_prefix
  gc_line() { echo "gc=$1|$2|$3"; case "$2" in fail) res=fail ;; warn) [ "$res" = fail ] || res=warn ;; esac; }
  say "게임 파일 검사"
  g="$(exe_of game)"
  if [ -z "$g" ] || [ ! -s "$g" ]; then gc_line exe fail "${g:-none}"; echo "gc_result=fail"; return 0; fi
  gc_line exe ok "$(basename "$g")"
  dir="$(game_dir)"
  progress 20 "게임 데이터 폴더를 찾는 중"
  paks="$(find "$dir" -maxdepth 4 -type d -name Paks 2>/dev/null | head -n 1 || true)"
  if [ -z "$paks" ]; then gc_line paks fail none; echo "gc_result=$res"; return 0; fi
  n="$(find "$paks" -type f \( -name '*.pak' -o -name '*.utoc' -o -name '*.ucas' \) 2>/dev/null | wc -l | tr -d ' ' || true)"
  if [ "${n:-0}" -gt 0 ]; then gc_line paks ok "$n"; else gc_line paks fail 0; fi
  progress 50 "크기가 0인 파일을 찾는 중"
  zl="$(find "$paks" -type f -size 0 \( -name '*.pak' -o -name '*.utoc' -o -name '*.ucas' -o -name '*.sig' \) 2>/dev/null | head -n 50 || true)"
  z="$(printf '%s' "$zl" | grep -c . || true)"
  if [ "${z:-0}" -gt 0 ]; then gc_line empty fail "$z $(printf '%s\n' "$zl" | head -n 3 | xargs -I{} basename "{}" | tr '\n' ' ')"; else gc_line empty ok 0; fi
  progress 75 "받다 만 파일을 찾는 중"
  dl="$dir/Downloading"; parts="$(find "$dl" -type f 2>/dev/null | wc -l | tr -d ' ' || true)"   # Downloading 폴더가 없으면 find가 1로 끝나요 (pipefail)
  if [ "${parts:-0}" -gt 0 ]; then
    if launcher_downloading; then gc_line partial ok "$parts"; else gc_line partial warn "$parts"; fi
  else gc_line partial ok 0; fi
  free="$(free_bytes "$dir" || true)"; free="$(( ${free:-0} / 1073741824 ))"
  if [ "$free" -lt 10 ]; then gc_line space warn "$free"; else gc_line space ok "$free"; fi
  gc_line version ok "$(game_version 2>/dev/null || echo ?)"
  progress 100 "다 봤어요"
  echo "gc_result=$res"
}
