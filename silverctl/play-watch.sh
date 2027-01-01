# shellcheck shell=bash
# play-watch: the watcher next to a running game: play time, hangs, restarts after a hotfix

watch_alive() { pid_file_runs "$WATCH_PID" play-watch; }
watch_lost() { pid_file_lost "$WATCH_PID" play-watch; }
watch_start() {
  watch_alive && return 0
  mkdir -p "$PLAY_DIR"
  SILVER_UI=0 nohup /bin/bash "$SELF" play-watch >/dev/null 2>&1 &
  return 0
}
play_session_close() { # 열린 판을 기록으로 옮겨요. 못 적으면(디스크 가득) 열린 채로 두고 1: 다음에 play_close_stale이 다시 해요
  local mine="$PLAY_OPEN.$$"
  [ -f "$PLAY_OPEN" ] || return 0
  mv "$PLAY_OPEN" "$mine" 2>/dev/null || return 1   # 상태 확인 둘이 같은 때에 닫으면 먼저 옮긴 쪽만 적어요: 한 판이 두 번 세어졌어요
  play_record "$mine" || { mv "$mine" "$PLAY_OPEN" 2>/dev/null; return 1; }
}
play_record() { # <판 파일>  기록에 한 줄 적고 그 파일을 지워요
  local s="" e="" w="" f="$1"
  read -r s e w _ 2>/dev/null < "$f" || true
  if [[ "$w" =~ ^[0-9]{1,12}$ ]]; then   # 잠들기 전까지는 이미 적었어요. 깨자마자 꺼졌어도 한 판이라 1초로 적어요 (slept 줄은 판으로 안 세요)
    s="$w"; if [[ "$e" =~ ^[0-9]{1,12}$ ]] && [ "$e" -le "$s" ]; then e=$((10#$s + 1)); fi
  fi
  if [[ "$s" =~ ^[0-9]{1,12}$ ]] && [[ "$e" =~ ^[0-9]{1,12}$ ]] && [ "$e" -gt "$s" ]; then
    { printf '%s %s\n' "$s" "$e" >> "$PLAY_LOG"; } 2>/dev/null || return 1
  fi
  rm -f "$f" 2>/dev/null
}
play_record_left() { # 닫다가 죽은 명령이 옮겨만 놓은 판 (open.<pid>)
  local f l
  for f in "$PLAY_OPEN".[0-9]*; do
    [ -f "$f" ] && ! pid_runs "${f##*.}" "${SELF##*/}" && mv "$f" "$PLAY_OPEN.$$" 2>/dev/null || continue
    f="$PLAY_OPEN.$$"; l="$(awk '{ print $1, $2; exit }' "$f" 2>/dev/null)"
    if [ -n "$l" ] && grep -qxF -e "$l" "$PLAY_LOG" 2>/dev/null; then rm -f "$f"; continue; fi   # 적고 나서 지우기 전에 죽었어요
    play_record "$f" || return 0   # 아직 못 적어요: 다음에 다시 해요
  done
}
play_close_stale() { # 감시꾼 없이 열려 있는 판: 게임이 돌면 감시꾼을 다시 붙이고, 아니면 닫아요
  local st gs=0
  game_mode_stale; notch_stale; play_record_left   # 판이 이미 닫혔어도 봐요
  [ -f "$PLAY_OPEN" ] || return 0
  watch_alive && return 0
  if game_up; then watch_start; else
    st="$(awk '{print $1; exit}' "$PLAY_OPEN" 2>/dev/null || true)"   # 판을 닫기 전에 읽어 둬요: 뒤에서 읽으면 그새 파일이 없어져요
    [ ! -f "$GPUSTALL_FLAG" ] || gs=1
    if ! play_session_close; then return 0; fi   # 지금은 아무것도 못 적어요. 앱의 상태 확인까지 멈추지 않게 다음에 해요
    ( gpu_crash_scan "$st" "$(metalfx_active && echo 1 || echo 0)" "$(metal4_active && echo 1 || echo 0)"; crash_scan "$st"; session_verdict "$st" "$gs"
      rm -f "$GPUSTALL_FLAG" ) >/dev/null 2>&1 &
    rm -f "$HUNG_FLAG" "$SHADER_PREP" "$GAME_PID_FILE" "$LIVE_FILE" "$GAMEWIN_FLAG"; gpu_live_stop; game_mode_force_end
  fi
  return 0
}
game_log_read() { # 게임(언리얼)이 쓰는 로그 가운데 가장 최근 것을 REPLY에. 감시꾼이 3초마다 봐서 프로그램을 띄우지 않아요
  local d f best=""
  game_dir_read
  for d in "$REPLY/SilverPalace/Saved/Logs" "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved/Logs; do
    [ -d "$d" ] || continue
    for f in "$d"/*.log; do
      [ -f "$f" ] || continue
      if [ -z "$best" ] || [ "$f" -nt "$best" ]; then best="$f"; fi
    done
  done
  REPLY="$best"
}
game_log() { local REPLY; game_log_read; echo "$REPLY"; }
# 감시꾼이 3초마다 보는 것을 한 번에: 게임 프로세스, 게임 로그가 조용해진 지 몇 초, macOS가 남긴 GPU 오류 줄 (Swift 판: core/Watching.swift)
look_pid=""; look_log=""; look_quiet=""; look_fault=0; look_ignored=0; look_bytes=0
watch_look() { # <지금>
  local CORE_FACTS="" REPLY l now="$1" gpu=0
  if [ -f "$GPU_LIVE" ] && [ -f "$GPU_LIVE_PID" ]; then gpu=1; fi
  if core_on; then
    core_fact window_pattern "$GAME_WINDOW_PAT"; core_fact starter_pattern "$GAME_STARTER_PAT"
    core_fact now "$now"; core_fact gpu_live "$gpu"; game_dir_read; core_fact game_folder "$REPLY"
  fi
  look_pid=""; look_log=""; look_quiet=""; look_gpu_none
  while IFS= read -r l; do
    case "$l" in
      pid=*) look_pid="${l#*=}" ;; log=*) look_log="${l#*=}" ;; log_quiet=*) look_quiet="${l#*=}" ;;
      gpu_fault=*) look_fault="${l#*=}" ;; gpu_ignored=*) look_ignored="${l#*=}" ;; gpu_bytes=*) look_bytes="${l#*=}" ;;
    esac
  done < <(core_answer watch-look watch_look_lines)
}
look_gpu_none() { look_fault=0; look_ignored=0; look_bytes=0; }
watch_look_lines() {
  local REPLY lg t="" n=0 fault=0 size=0
  echo "pid=$(game_pid)"
  game_log_read; lg="$REPLY"; if [ -n "$lg" ]; then t=$(( now - $(stat -f%m "$lg" 2>/dev/null || echo 0) )); fi
  echo "log=$lg"; echo "log_quiet=$t"
  if [ "$gpu" = 1 ]; then
    if LC_ALL=C grep -aqE '\[D3DMetal[]:]|SubmissionsIgnored' "$GPU_LIVE" 2>/dev/null; then   # 거의 늘 없어요: 있을 때만 따로 세요
      if LC_ALL=C grep -aq '\[D3DMetal[]:]' "$GPU_LIVE" 2>/dev/null; then fault=1; fi
      n="$(LC_ALL=C grep -ac 'SubmissionsIgnored' "$GPU_LIVE" 2>/dev/null || true)"; [[ "$n" =~ ^[0-9]+$ ]] || n=0
    fi
    size="$(file_size "$GPU_LIVE")"
  fi
  echo "gpu_fault=$fault"; echo "gpu_ignored=$n"; echo "gpu_bytes=$size"
}
hang_mark() { # <pid> <cpu> <게임 로그>
  local f; mkdir -p "$LOG_DIR" "$PLAY_DIR"
  f="$LOG_DIR/hang-$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "Silver Palace hang report, $(date '+%Y-%m-%d %H:%M:%S %z')"
    echo "Game process: pid $1, CPU $2% (threshold ${HANG_CPU}%), game log quiet for ${HANG_QUIET}s or more, ${HANG_CHECKS} checks in a row"
    ps -o pid=,ppid=,%cpu=,%mem=,rss=,etime=,state= -p "$1" 2>/dev/null || true
    if [ -n "$3" ] && [ -f "$3" ]; then echo; echo "--- Game log tail ($(basename "$3"))"; tail -n 80 "$3"; fi
  } 2>/dev/null | redact > "$f"
  echo "$(date +%s) $f" > "$HUNG_FLAG"
}
play_open_mark() { write_from "$PLAY_OPEN" echo "$start $now${woke:+ $woke}" || missed "write down that the game is open"; }   # cmd_play_watch의 start, now, woke. 못 적으면 앞의 것이 남아요
play_slept() { # <깨어난 때>  게임을 켠 채 맥이 잠든 시간은 논 시간이 아니에요: 잠들기 전까지를 적고 깨어난 때부터 다시 세요
  if { printf '%s %s slept\n' "${woke:-$start}" "$now" >> "$PLAY_LOG"; } 2>/dev/null; then woke=$1
  else missed "leave the time the mac slept out of the play time"; return 0; fi
  now=$1; play_open_mark; hb=$1
}
cmd_play_watch() {
  local woke=""
  local sp="" pw lt=0 lhl="" loff=0 lfr=-1
  local i now start="" seen="" hb=0 pid="" cpu lg t quiet low=0 hung=0 hung_at=0 bg=0 want armed mc=0 mw=$MEM_GUARD_EVERY wc=0 wp="" w0 mfx mtl4
  local inc_done=0 warm=0 k
  local shp=0 slong=0 sk0=0 skb=0 sgrow=0 sq=() gstall=0
  local pt=0 pcs="" wt="" hl="" hoff=0 hfr=-1 ph cs mb hud sz fa fl gm rec glp="" upd=0
  local memw=""   # 노는 동안 볼 메모리 표시: low, big, 빈칸이면 안 봐요. 한 판에 하나만이라 알림이 겹치지 않아요
  local fz_seen fz_still fz_last fz_n fz_file fz_job frozen=0 REPLY
  gls_first=""; gls_seen=0; gls_n=0   # gpu_live_check
  live_mb="-"; live_fps="-"; mem_low_n=0; mem_big_n=0   # live_sample, mem_low_check, mem_big_check
  # 무엇이 안 돼도 게임이 꺼질 때까지 남아요: 한 줄 못 적었다고(디스크 가득) 멈추면 게임이 멈춘 걸 아무도 못 보고 플레이 시간도 사라져요
  set +e
  mkdir -p "$PLAY_DIR"
  while :; do
    if watch_alive && [ "$(cat "$WATCH_PID")" != "$$" ]; then return 0; fi
    if write_from "$WATCH_PID" echo $$; then
      sleep 1; if watch_lost; then return 0; fi   # 둘이 같은 때에 적었으면 나중에 적은 쪽만 남아요
      break
    fi
    # 이름을 못 적으면 감시꾼이 여럿 붙을 수 있어서 적힐 때까지 기다려요. 열린 판이 있으면 앱의 상태 확인이 곧 다시 불러요
    if [ -f "$PLAY_OPEN" ] || ! game_up; then return 0; fi
    sleep 3
  done
  # 공식 실행기를 거치면 게임 창이 뜨기까지 몇 분 걸려요
  for i in $(seq 120); do game_up && break; sleep 3; done
  if ! game_up; then play_session_close; notch_watch_end; rm -f "$WATCH_PID"; return 0; fi
  now="$(date +%s)"
  [ -f "$PLAY_OPEN" ] && read -r start seen woke _ 2>/dev/null < "$PLAY_OPEN" || true
  [[ "$woke" =~ ^[0-9]{1,12}$ ]] || woke=""
  [[ "$start" =~ ^[0-9]+$ ]] || start=$now
  play_open_mark; hb=$now
  rm -f "$HUNG_FLAG"; freeze_begin; mem_guard_wake
  if warm_running; then warm=1; fi   # 셰이더 미리 데우기 판: 플레이 시간과 FPS 기록에 넣지 않아요
  mtl4="$(metal4_active && echo 1 || echo 0)"
  rm -f "$GPUSTALL_FLAG" "$MEMLOW_FLAG" "$MEMBIG_FLAG"; : > "$GPU_LIVE"
  if [ $warm = 0 ]; then if mem_low_watched; then memw=low; else memw=big; fi; fi
  gpu_log_marks || true
  mfx="$(metalfx_active && echo 1 || echo 0)"   # 게임은 켤 때의 환경 값을 써요: 판 중간에 설정을 바꿔도 이 값이에요
  # armed: 1 지켜봐요, 0 물러났어요 (0.4.3부터 메모리 감시는 늘 켜져 있어요. 끌 이유가 없어서 스위치를 뺐어요)
  armed=1
  : > "$MEM_SERIES"; w0="$(date +%s)"
  rec=full   # 기록 수준 설정은 0.4.3에서 뺐어요 (늘 전체)
  perf_begin
  rm -f "$SHADER_PREP"
  if [ $warm = 0 ] && shader_prep_due; then shp=1; sk0="$(shader_kb)"; if shader_long; then slong=1; fi; fi
  sensors_start
  keep_awake_on -d   # 컨트롤러로만 놀 때 화면 보호기나 화면 꺼짐이 끼어들지 않게 (게임이 꺼지면 이 감시꾼과 함께 끝나요)
  if [ "$(setting game_mode_force)" = 1 ]; then game_mode_force_begin; fi
  while [ -n "$pid" ] || game_up || game_respawned; do   # 방금 본 게임은 3초 뒤에 다시 봐요. 안 보이면 여기서 한 번 더 확인해요
    sleep 3
    if watch_lost; then   # 판은 그쪽이 닫아요
      if [ -n "$sp" ]; then kill "$sp" 2>/dev/null || true; fi
      keep_awake_off; return 0
    fi
    t="$(date +%s)"; watch_look "$t"; pid="$look_pid"; [ -n "$pid" ] || continue
    if [ $warm = 0 ] && [ $((t - now)) -gt $SLEEP_GAP ]; then play_slept "$t"; fi
    now=$t   # 판의 끝은 게임을 마지막으로 본 때예요
    if [ $((now - hb)) -ge 30 ]; then
      play_open_mark; hb=$now
      # 숨긴 공식 실행기는 게임 창이 뜨고 곧 꺼요 (launcher-close-soon). 여기서는 30초마다 다시 봐서, 게임 창이 늦게
      # 떴거나 그 뒤에 새로 뜬 실행기도 끄거나, 끄지 않는 설정이면 백그라운드 우선순위로 낮춰요. 게임은 창이 뜬 뒤에는
      # 실행기 없이도 계속 돌아요.
      want="$(launcher_after_game)"
      if [ $want = 1 ] || [ $bg = 1 ]; then launcher_bg $want; bg=$want; fi
    fi
    # 게임 프로세스가 바뀌면(공식 실행기가 다시 띄운 경우) 그 pid로 다시 받아요
    if [ "$pid" != "$glp" ]; then
      # 앞 프로세스가 없어졌으면 게임이 스스로 다시 켜진 거예요 (맨 위 exe에서 Shipping exe로 바뀐 거면 둘 다 살아 있어요).
      # 앞 게임의 멈춤 표시와 기준값을 새 게임에 쓰지 않아요
      if [ -n "$glp" ] && ! kill -0 "$glp" 2>/dev/null; then
        [ ! -f "$GPUSTALL_FLAG" ] || gstall=1
        if [ $fz_still != 0 ] || [ -n "$fz_file" ]; then freeze_over "the game restarted itself"; fi
        fz_seen=0; hud_rebase; lfr=-1; hfr=-1
        pcs=""; low=0; hung=0; rm -f "$HUNG_FLAG" "$GPUSTALL_FLAG"; : > "$GPU_LIVE"; look_gpu_none
        play_restart_note "game restarted itself (pid $glp -> $pid)"
      fi
      gpu_live_start "$pid"; glp="$pid"; gls_first=""; gls_seen=0; gls_n=0
      write_from "$GAME_PID_FILE" echo "$pid" || rm -f "$GAME_PID_FILE"   # 없으면 앱이 예전처럼 자주 봐요
    fi
    gpu_live_check "$now"
    if [ $((now - lt)) -ge $LIVE_EVERY ]; then
      lt=$now
      if [ -z "$lhl" ]; then lhl="$(hud_log_now)"; [ -z "$lhl" ] || loff="$(file_size "$lhl")"; fi   # 처음에는 기준만 잡아요
      live_sample "$pid"
      if [ $warm = 0 ]; then freeze_step "$now" "$pid" "$live_fps"; fi
      if [ -n "$memw" ] && [ -f "$GAMEWIN_FLAG" ] && "mem_${memw}_check" "$now" "$live_mb"; then memw=""; fi
      # 셰이더 준비 판: 저장분 크기를 재요. 지난 1분(여섯 번)의 크기를 sq에 두고, 창이 뜨고 2분 뒤부터 1분 동안 거의 안 커졌으면 잦아든 거예요
      if [ $shp = 1 ]; then
        skb="$(shader_kb)"; sq+=("$skb"); [ ${#sq[@]} -le 7 ] || sq=("${sq[@]:1}")
        sgrow=$(( skb - sq[0] ))
        if [ ${#sq[@]} -ge 7 ] && [ -n "$wt" ] && [ $((now - wt)) -ge 120 ] && [ "$sgrow" -lt $SHADER_QUIET_KB ]; then
          shp=2; shader_built_mark
          { echo "$now settled $skb $(( skb - sk0 )) $sgrow $slong" > "$SHADER_PREP"; } 2>/dev/null || true
        else { echo "$now building $skb $(( skb - sk0 )) $sgrow $slong" > "$SHADER_PREP"; } 2>/dev/null || true; fi
      fi
    fi
    # 메모리 지킴이: 이번 판에서 게임 창을 볼 때까지만 재요 (mem_guard_check). 게임시작이 기다리다 놓친 창(5분 넘게
    # 걸린 첫 실행, 공식 실행기 창에서 직접 켠 게임)은 30초마다 뒤에서 찾아봐요. 찾으면 표시를 남기고 지킴이는 물러나요.
    if [ "$armed" != 0 ] && [ -f "$GAMEWIN_FLAG" ]; then armed=0; fi
    if [ "$armed" != 0 ]; then
      if [ $((now - w0)) -ge $MEM_GUARD_LONG ]; then mw=$MEM_GUARD_SLOW; fi
      if [ $((now - mc)) -ge $mw ]; then
        mc=$now
        if mem_guard_check "$pid"; then break; fi
      fi
      if [ $((now - wc)) -ge 30 ] && ! play_starting && { [ -z "$wp" ] || ! kill -0 "$wp" 2>/dev/null; }; then
        wc=$now; ( if gamewin_now; then : > "$GAMEWIN_FLAG"; fi ) & wp=$!
      fi
    fi
    # 멈췄는지는 싼 것부터 봐요: 게임 로그가 조용할 때만 CPU를 재고, CPU도 안 쓸 때만 맨 앞 앱을 물어봐요 (test/watch-cost.sh가 세요)
    quiet=1; lg="$look_log"; if [ -n "$look_quiet" ] && [ "$look_quiet" -lt $HANG_QUIET ]; then quiet=0; fi
    cpu=100
    if [ $quiet = 1 ]; then
      cpu=""; read -r cpu < <(exec ps -o %cpu= -p "$pid" 2>/dev/null) || true
      cpu="${cpu%%.*}"; [[ "$cpu" =~ ^[0-9]+$ ]] || cpu=100
    fi
    # 게임 창이 뒤에 있으면 일부러 쉬는 걸 수 있어서, 처음 멈춤은 게임이 맨 앞일 때만 세요
    if [ "$cpu" -lt $HANG_CPU ] && { [ $hung = 1 ] || [ "$(front_pid)" = "$pid" ]; }; then
      low=$((low + 1))
    else
      low=0; if [ $hung = 1 ]; then hung=0; rm -f "$HUNG_FLAG"; [ $fz_still != 0 ] || ! kill -0 "$pid" 2>/dev/null || freeze_over "the game went on"; fi   # 방금 꺼졌으면 CPU를 못 읽어서 여기로 와요
    fi
    if [ $hung = 0 ] && [ $low -ge $HANG_CHECKS ]; then
      hung=1; hung_at=$now; hang_mark "$pid" "$cpu" "$lg"
      if [ -z "$fz_file" ]; then freeze_start hang "the game used almost no CPU and its log stood still" "$pid"; fi   # HUD 기록이 없는 판(안전 모드)
      if [ $inc_done = 0 ]; then ( for ((i = 0; i < FREEZE_LIMIT; i++)); do freeze_busy || break; sleep 1; done; incident_capture hang ) & inc_done=1; fi
    fi
    # 1분마다 성능 한 줄 (perf-series). 처음에는 기준값만 잡아요: CPU 시간, 실행기 로그의 지금 끝
    if [ "$rec" != full ]; then
      :   # 최소 기록: 1분마다 재는 CPU·메모리·FPS 기록을 하지 않아요 (플레이 시간과 멈춤 감시만)
    elif [ -z "$pcs" ]; then
      pcs="$(cpu_secs "$pid")"; pt=$now; hl="$(hud_log_now)"; [ -z "$hl" ] || hoff="$(file_size "$hl")"
    elif [ $((now - pt)) -ge $PERF_EVERY ]; then
      # 지킴이가 물러난 뒤에도 창을 못 봤으면 여기서 한 번씩 찾아봐요 (단계를 나누려고)
      if [ "$armed" = 0 ] && [ ! -f "$GAMEWIN_FLAG" ] && gamewin_now; then : > "$GAMEWIN_FLAG"; fi
      if [ -z "$wt" ] && [ -f "$GAMEWIN_FLAG" ]; then wt=$now; fi
      if [ -z "$wt" ]; then ph=0; elif [ $((now - wt)) -lt $((PERF_EARLY * 60)) ]; then ph=1; else ph=2; fi
      cs="$(cpu_secs "$pid")"; [[ "$cs" =~ ^[0-9]+$ ]] || cs="$pcs"
      read -r mb _ _ _ <<< "$(wine_mem_sample "$pid")"
      hud="- - - $hfr"
      if [ "$rec" = full ]; then   # full이면 HUD가 보이든 투명하든 기록이 있어요
        t="$(hud_log_now)"; if [ "$t" != "$hl" ]; then hl="$t"; hoff=0; fi
        if [ -n "$hl" ]; then
          sz="$(file_size "$hl")"; [ "$sz" -ge "$hoff" ] || hoff=0
          hud_from_read "$hl" "$hoff" "$sz"; hud="$(hud_fps "$hl" "$REPLY" "$hfr")"; hoff=$sz
        fi
      fi
      read -r fa fl gm t <<< "$hud"; if [[ "$t" =~ ^-?[0-9]+$ ]]; then hfr=$t; fi
      pw="$(sensors_since "$pt")"
      echo "$(( (now - w0) / 60 )) $(date +%H:%M) $ph $([ "$(front_pid)" = "$pid" ] && echo y || echo n) ${mb:-0} $(( (cs - pcs) * 100 / (now - pt) )) $fa $fl $gm $pw" >> "$PERF_SERIES"
      pcs="$cs"; pt=$now
    fi
    if [ $hung = 1 ] && [ "$(setting auto_quit)" = 1 ] && [ $((now - hung_at)) -ge $HANG_QUIT_AFTER ]; then
      echo "$now" > "$AUTOQUIT_FLAG"
      wserver -k 2>/dev/null || true
      break
    fi
  done
  game_mode_force_end   # 판을 닫기 전에 먼저 돌려놔요 (판을 닫은 뒤에 끊기면 아무도 안 돌려놨어요)
  notch_watch_end
  if [ -n "$sp" ]; then kill "$sp" 2>/dev/null || true; fi
  if game_patching $(( $(date +%s) - now + UPDATE_LAST )); then upd=1; fi   # 받은 직후에 꺼졌나요 (아래 검사들이 시간을 써서 지금 봐요)
  rm -f "$LIVE_FILE" "$SHADER_PREP" "$GAME_PID_FILE"
  [ ! -f "$GPUSTALL_FLAG" ] || gstall=1
  if [ $warm = 1 ]; then rm -f "$PLAY_OPEN"; else
    play_open_mark; play_session_close || missed "write down the play time"   # 다시 뜨는지 기다린 시간은 플레이 시간에 넣지 않아요
    fps_history_add
    session_stats_add || true
    # 창까지 켜고 3분 넘게 논 판은 셰이더를 만들어 둔 걸로 봐요 (다음 판은 안내하지 않아요)
    if [ $shp = 1 ] && [ $slong = 0 ] && [ -f "$GAMEWIN_FLAG" ] && [ $(( $(date +%s) - start )) -ge 180 ]; then shader_built_mark; fi
    # 게임 창까지 켜고 몇 분 논 판은 그 자체로 셰이더를 채웠어요: 데우기를 다시 묻지 않게 지금 값을 적어 둬요
    if [ -f "$GAMEWIN_FLAG" ] && [ $(( $(date +%s) - start )) -ge 180 ]; then shader_warm_mark 2>/dev/null || true; fi
  fi
  gpu_live_stop
  [ -z "$fz_file" ] || frozen=1
  rm -f "$HUNG_FLAG" "$GAMEWIN_FLAG" "$GPUSTALL_FLAG" "$FREEZE_STILL"
  if [ $bg = 1 ]; then launcher_bg 0; fi
  rm -f "$WATCH_PID"
  freeze_end   # 여기부터는 다음 판의 감시꾼이 이미 붙었을 수 있어요: 뜨는 중인 기록을 1분까지 기다리는 동안 새 판이 감시 없이 돌지 않게
  gpu_crash_scan "$start" "$mfx" "$mtl4" wait || true
  crash_scan "$start" wait || true
  if [ $warm = 0 ]; then session_verdict "$start" "$gstall" || true; fi
  # 판이 멈춤이나 크래시로 끝났으면 그 순간의 보고서와 로그를 logs/incidents/에 떠 둬요 (자동 삭제가 지우지 않아요).
  # 판 중간에 이미 떴으면(화면 멈춤, 멈춤 감지) 또 뜨지 않아요.
  if [ $inc_done = 0 ]; then
    k=""
    if flag_since "$GPUCRASH_FLAG" "$start"; then k="gpu-crash"
    elif flag_since "$CRASH_FLAG" "$start"; then k=crash
    elif flag_since "$AUTOQUIT_FLAG" "$start"; then k=hang-quit
    elif flag_since "$MEMQUIT_FLAG" "$start"; then k=memory
    elif [ $frozen = 1 ]; then k=freeze; fi
    if [ -n "$k" ]; then incident_capture "$k"; fi
  fi
  if [ $warm = 0 ] && [ $upd = 1 ]; then update_restart_maybe "$start" || true; fi
  return 0
}
# 게임이 핫픽스를 받으면 스스로 꺼졌다가 9~11초 뒤에 새 프로세스로 다시 떠요 (맥 기록 12/15, 12/17, 12/18: 마지막 핫픽스
# 파일을 쓰고 2~3초 뒤에 꺼짐). 그 틈에 판을 닫으면 새 게임은 멈춤·GPU 감시 없이 돌고 판이 둘로 나뉘어요.
# Wine이 아직 돌면 GAME_RESPAWN_WAIT초까지 기다려 봐요. Wine이 없어졌으면(강제 종료, 다 꺼짐) 바로 끝내요.
game_respawned() {
  local i
  for ((i = 0; i < GAME_RESPAWN_WAIT; i++)); do
    wine_running || return 1
    sleep 1
    game_up && return 0
  done
  return 1
}
# 게임은 켤 때마다 버전을 확인하고, 업데이트(핫픽스)가 있으면 받은 뒤 스스로 꺼져요. 다시 켜 주는 건 공식 실행기예요.
# 그 전에 실행기를 끄면 게임이 돌아오지 않아요 (맥 복제본에서 12/21: 144초와 34초에 실행기를 끈 판은 두 번 다 안 돌아왔고,
# 켜 둔 판은 3초 만에 다시 떴어요). 받은 파일은 Saved/PersistentDownloadDir에, 끝나기 직전 몇 개만 Saved/Paks에 놓여요.
UPDATE_QUIET=600   # 켜고(또는 마지막 파일을 받고) 이만큼(초) 지나면 다시 켜질 일이 없다고 봐요
game_saved_dirs() {
  local d
  for d in "$(game_dir)/SilverPalace/Saved" "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved; do [ -d "$d" ] && echo "$d"; done
  return 0
}
update_answer() { # <명령> <셸 판 함수>  yes=1이면 0. core/Watching.swift
  [ "$(core_answer "$1" "$2")" = yes=1 ]
}
update_facts() { CORE_FACTS=""; if core_on; then core_fact now "$(date +%s)"; core_fact game_folder "$(game_dir)"; fi; }
game_patching() { # <초>  그 안에 게임이 받은 업데이트 파일이 있어요
  local CORE_FACTS within="$1"
  update_facts; core_fact within "$within"; update_answer game-patching game_patching_lines
}
game_patching_lines() { if game_patching_look "$within"; then echo yes=1; else echo yes=0; fi; }
game_patching_look() {
  local s d
  while IFS= read -r s; do
    for d in PersistentDownloadDir StartupDownloadDir Paks; do
      [ -z "$(find "$s/$d" -type f -mtime "-${1}s" -print -quit 2>/dev/null)" ] || return 0
    done
  done < <(game_saved_dirs)
  return 1
}
# 지금 켜져 있는 게임의 버전 확인이 끝났고 받은 업데이트도 없나요? 그래야 공식 실행기를 꺼도 돼요.
# 확인이 끝나면 게임이 Version.txt를 새로 써요 (켜고 40~70초 뒤, 받을 게 있으면 받기 시작할 때도 써서 20초 더 지켜봐요).
update_settled() {
  local CORE_FACTS age; age="$(game_age)"
  [ "$age" -gt 0 ] || return 1
  update_facts; core_fact age "$age"; core_fact quiet "$UPDATE_QUIET"; update_answer update-settled update_settled_lines
}
update_settled_lines() { if update_settled_look; then echo yes=1; else echo yes=0; fi; }
update_settled_look() {
  local s v f=0
  if game_patching_look "$(( age < UPDATE_QUIET ? age : UPDATE_QUIET ))"; then return 1; fi
  [ "$age" -lt "$UPDATE_QUIET" ] || return 0
  while IFS= read -r s; do
    v="$s/Version/Version.txt"; [ -f "$v" ] || continue
    f=1; v=$(( $(date +%s) - $(stat -f%m "$v" 2>/dev/null || echo 0) ))
    if [ "$v" -lt "$age" ] && [ "$v" -ge 20 ]; then return 0; fi
  done < <(game_saved_dirs)
  [ $f = 0 ]   # 버전 파일이 없는 게임이면 예전처럼 시간만 봐요
}
# 게임은 마지막 파일을 쓰고 2~3초 뒤에 꺼져요. 그보다 한참 뒤에 꺼진 건 사용자가 끈 거라 다시 켜지 않아요
UPDATE_LAST=20
UPDATE_RESTART="$PLAY_DIR/update-restart"   # 업데이트로 꺼진 게임을 런처가 다시 켠 때 (10분에 한 번까지)
play_restart_note() { { mkdir -p "$LOG_DIR" && echo "$(date '+%F %T') $*" >> "$PLAY_RESTARTS"; } 2>/dev/null || true; }
# 판이 게임이 업데이트를 받은 직후에 끝났는데(cmd_play_watch의 upd), 실행기가 없어서 아무도 다시 켜지 않으면 게임시작을 다시 해요
update_restart_maybe() { # <판 시작 때>
  local f d
  if game_up || launcher_up || play_starting; then return 1; fi
  # 강제 종료, 크래시, 멈춤·메모리 자동 종료로 끝난 판은 그대로 둬요
  for f in "$STOP_FLAG" "$CRASH_FLAG" "$GPUCRASH_FLAG" "$AUTOQUIT_FLAG" "$MEMQUIT_FLAG"; do if flag_since "$f" "$1"; then return 1; fi; done
  while IFS= read -r d; do
    if [ "$(stat -f%m "$d" 2>/dev/null || echo 0)" -ge "$1" ]; then return 1; fi
  done < <(ue_crash_globs)
  if flag_since "$UPDATE_RESTART" "$(( $(date +%s) - 600 ))"; then return 1; fi
  { date +%s > "$UPDATE_RESTART"; } 2>/dev/null || return 1   # 적지 못하면(디스크 가득) 되풀이될 수 있어서 켜지 않아요
  play_restart_note "game quit right after downloading an update and no official launcher was left to start it again: starting the game again"
  SILVER_UI=0 nohup /bin/bash "$SELF" play >/dev/null 2>&1 &
  return 0
}
