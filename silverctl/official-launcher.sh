# shellcheck shell=bash
# official-launcher: the hidden official launcher: start, hide, pause, wake, quit

# 게임 파일 목록(getMainPackageManifestV7)은 암호화·서명돼 있어서 직접 받지 않아요. 공식 실행기를 창 없이 띄워
# 받기와 패치만 맡기고, 진행은 받는 폴더 크기로 읽어요. 창은 spwin.exe(app/spwin.c)가 Wine 안에서 숨겨요.
KEEPER_PID="$APP_HOME/.launcher-keeper.pid"
SHOW_FLAG="$APP_HOME/.launcher-shown"        # 있으면 사용자가 실행기 창을 보려는 중이라 숨기지 않아요
LAUNCHER_STALE="$APP_HOME/.launcher-stale"   # 있으면 떠 있는 실행기가 바꾸기 전 환경 값(MetalFX 같은)으로 켜져 있어요
PLAY_STARTING="$APP_HOME/.play-starting"     # 게임시작이 실행기로 게임을 켜는 중이에요 (안에 그 pid)
WARM_FLAG="$APP_HOME/.launcher-warm"         # 런처 앱이 열려 있는 동안 미리 켜 둔 실행기예요 (안에 앱 pid)
PAUSED_FLAG="$APP_HOME/.launcher-paused"     # 미리 켜 둔 실행기를 멈춰 뒀어요 (SIGSTOP, CPU를 쓰지 않아요)
WARM_SETTLE=15          # 미리 켠 실행기가 뜨고 이만큼(초) 지나 업데이트 확인이 끝났을 즈음 멈춰요
LAUNCHER_CLOSE_DELAY=5  # 게임 창이 뜨고 이만큼(초) 뒤에 숨긴 공식 실행기를 꺼요 (launcher_close=1)
# 그리고 게임이 이만큼(초) 넘게 돈 뒤에만 꺼요. 게임 창이 다른 데스크톱(Space)에 열려 화면에 안 보이면 게임 창이 뜬 뒤에
# 실행기를 꺼도 게임이 30초쯤 뒤에 스스로 꺼졌어요 (맥 2026-12-12, 2번).
LAUNCHER_CLOSE_MIN_UP=120
cmd_launcher_window() { # show|hide|list
  need_prefix
  case "${1:-list}" in
    show) touch "$SHOW_FLAG"; launcher_resume; spwin /show >/dev/null || true; echo "window=shown" ;;
    hide) rm -f "$SHOW_FLAG"; spwin /hide >/dev/null || true; echo "window=hidden" ;;
    list) spwin /list || true ;;
    *) die "show, hide, list 가운데 하나" ;;
  esac
}
cmd_launcher_quit() { # [--warm]  --warm: 미리 켜 둔 실행기만 꺼요 (런처 앱을 닫을 때). 게임 중, 받는 중, 창을 연 실행기는 둬요
  if [ "${1:-}" = --warm ]; then
    [ -f "$WARM_FLAG" ] || { echo "warm=none"; return 0; }
    if launcher_in_use; then rm -f "$WARM_FLAG"; launcher_resume; echo "warm=kept"; return 0; fi
    launcher_stop; echo "warm=quit"; return 0
  fi
  rm -f "$SHOW_FLAG"
  launcher_stop
  note "공식 실행기를 껐어요."
}
# 실행기가 물려받는 값이 바뀌었어요: 쓰는 중이면 다음 게임시작 때, 아니면 지금 꺼요. 꺼지지 않았어도 다음에 새로 켜요
launcher_renew() {
  launcher_up || return 0
  if ! launcher_in_use; then
    cmd_launcher_quit >/dev/null 2>&1 || missed "quit the official launcher after a setting changed"
    PROC_AT=-9   # 끄기 전에 본 목록 말고 지금을 봐요
    launcher_ours || return 0
  fi
  touch "$LAUNCHER_STALE"
}
# 공식 실행기(와 숨김 지기)만 꺼요. 게임 프로세스는 명령줄이 실행기 이름과 겹쳐도 건드리지 않아요 (launcher_pids).
launcher_stop() {
  pid_file_kill "$KEEPER_PID" launcher-keeper
  rm -f "$KEEPER_PID" "$WARM_FLAG"
  launcher_kill
}
# 이 런처의 Wine(작업 폴더가 이 런처의 prefix 안)에서 도는 실행기에만 신호를 보내요. CrossOver 같은 다른 Wine의 실행기는 건드리지 않아요
launcher_signal() { local p s; for p in $(launcher_pids); do pid_ours "$p" || continue; for s in "$@"; do kill -"$s" "$p" 2>/dev/null || true; done; done; }
# 멈춰 둔 실행기는 끄라는 신호를 받은 다음 깨워야 꺼져요. 5초 안에 안 꺼지면 KILL로 꺼요: wineserver가 먼저 없어진
# 실행기는 TERM을 받고도 끝내지 못하고 남았어요 (맥에서 2026-12-12에 본 일, 부모 없는 실행기와 explorer.exe)
# 기다리기도 이 런처의 실행기만 봐요: 정식 앱과 베타 앱의 실행기가 함께 떠 있으면 남의 실행기를 기다리느라 5초씩 걸렸어요
launcher_kill() {
  local i p ours="" alive
  for p in $(launcher_pids); do pid_ours "$p" && ours="$ours $p"; done
  rm -f "$PAUSED_FLAG"
  [ -n "$ours" ] || return 0
  for p in $ours; do kill -TERM "$p" 2>/dev/null || true; kill -CONT "$p" 2>/dev/null || true; done
  for i in 1 2 3 4 5 6 7 8 9 10; do
    alive=0; for p in $ours; do kill -0 "$p" 2>/dev/null && alive=1; done
    [ $alive = 1 ] || return 0
    sleep 0.5
  done
  for p in $ours; do kill -KILL "$p" 2>/dev/null || true; done
  wine_running || wine_orphans_kill
}
# 적어 둔 pid만 멈춰요. 멈춘 다음에 다시 봐요: 그사이 게임시작이나 ‘실행기 보기’가 실행기를 깨웠으면 멈춘 걸 풀어요
# (깨운 뒤에 멈춰 두지 않게)
launcher_pause() {
  local p
  local q; for q in $(launcher_pids); do pid_ours "$q" && echo "$q"; done 2>/dev/null > "$PAUSED_FLAG" || { rm -f "$PAUSED_FLAG"; missed "note the launcher to pause"; return 0; }   # 다른 Wine의 실행기는 멈추지 않아요. 못 적으면 깨울 사람이 몰라서 안 멈춰요
  while read -r p; do kill -STOP "$p" 2>/dev/null || true; done < "$PAUSED_FLAG"
  if launcher_wanted; then launcher_resume; fi
}
launcher_resume() { rm -f "$PAUSED_FLAG"; launcher_signal CONT; }
paused_alive() { pid_file_alive "$PAUSED_FLAG"; }        # 멈춰 둔 실행기 프로세스가 아직 있어요 (프로세스 목록을 찾지 않고 봐요)
warm_active() { pid_file_alive "$WARM_FLAG"; }            # 미리 켜 둔 실행기의 런처 앱이 아직 열려 있어요
play_starting() { pid_file_runs "$PLAY_STARTING" "${SELF##*/}"; }      # 게임시작이 이 실행기로 게임을 켜는 중이에요
# 사용자나 게임이 실행기를 쓰고 있어요: 창을 열어 뒀거나, 게임 중이거나, 게임시작이 게임을 켜는 중이에요. 이때는 멈추지 않아요.
launcher_wanted() { [ -f "$SHOW_FLAG" ] || game_up || watch_alive || play_starting; }
# 거기에 받거나 푸는 중이어도 쓰는 중이에요. 이때는 미리 켜 둔 실행기여도 끄지 않아요.
launcher_in_use() { launcher_wanted || launcher_downloading; }
# 게임시작을 빨리 하려고 공식 실행기를 숨긴 채 미리 켜 둬요. 숨김 지기가 업데이트 확인이 끝날 즈음 멈춰 두고,
# 그 앱(pid)이 꺼지면 실행기도 꺼요. 게임이 깔려 있을 때만 해요.
cmd_launcher_warm() { # [<앱 pid>]
  local app="${1:-}" g
  [ "$(setting launcher_warm)" = 1 ] || { echo "warm=off"; return 0; }
  need_start
  g="$(exe_of game)"
  { [ -f "$(exe_of launcher)" ] && [ -n "$g" ] && [ -f "$g" ]; } || { echo "warm=no_game"; return 0; }
  spwin_exe >/dev/null || { echo "warm=no_spwin"; return 0; }
  game_up && { echo "warm=game"; return 0; }
  [[ "$app" =~ ^[0-9]+$ ]] && echo "$app" > "$WARM_FLAG"
  if launcher_up; then keeper_ensure; echo "warm=up"; return 0; fi
  game_update_start 0 >/dev/null
  echo "warm=started"
}
# 게임이 떠 있는 동안 숨긴 공식 실행기를 어떻게 할지 정해요. 끄는 설정이면 게임 창이 뜬 뒤에 꺼요 (창을 열어 뒀거나 받거나
# 푸는 중이면 둬요). 게임 창이 뜨기 전에 끄면 게임이 스스로 꺼지거나 창이 뜨지 않아요 (맥에서 재 봤어요).
# 끄지 않는 설정이면 백그라운드 우선순위로 내릴지(1) 알려줘요.
launcher_after_game() { # [win]  win: 게임 창이 뜬 걸 이미 봤어요
  { [ ! -f "$SHOW_FLAG" ] && launcher_up; } || { echo 0; return 0; }
  if [ "$(setting launcher_close)" = 1 ]; then
    case "$(dl_state)" in
      downloading|installing) ;;
      *) if [ "$(game_age)" -ge "$LAUNCHER_CLOSE_MIN_UP" ] && update_settled && { [ "${1:-}" = win ] || spwin /gamewin >/dev/null; }; then launcher_stop; fi ;;
    esac
    echo 0
  else
    setting launcher_bg
  fi
}
cmd_launcher_close_soon() {
  sleep "$LAUNCHER_CLOSE_DELAY"
  while game_up && [ "$(game_age)" -lt "$LAUNCHER_CLOSE_MIN_UP" ]; do sleep 5; done
  if game_up; then launcher_after_game win >/dev/null; fi
  return 0
}
# 공식 실행기가 숨어서 기다리기만 해서 잠깐 꺼도 되나요? 미리 켜 둔 실행기, 패치 확인이 끝난 실행기, 게임 뒤에 남은
# 실행기가 그래요. 창을 열어 뒀거나, 게임 중이거나, 게임시작 중이거나, 받거나 푸는 중이면 안 돼요.
launcher_releasable() { launcher_up && ! launcher_in_use; }
# Wine을 바꾸거나 데이터를 옮기거나 지우기 전에: 쉬고 있는 실행기만 떠 있으면 잠깐 꺼서 비우고, Wine이 비었는지 알려줘요.
# 꺼 둔 실행기는 앱이 다음 확인 때 다시 미리 켜요 (launcher_warm)
wine_idle() {
  local i
  if launcher_releasable; then
    launcher_stop
    for i in $(seq 30); do wine_running || break; sleep 0.5; done
  elif ! game_up && ! launcher_up; then   # 방금 끝난 일의 wineserver는 3초쯤 더 떠 있어요: 게임도 실행기도 없는데 끄라고 하지 않게 기다려요
    for i in 1 2 3 4 5 6 7 8 9 10; do wine_running || break; sleep 0.5; done
    if leftover_wine; then wine_end; wine_running || wine_orphans_kill; fi   # 그래도 남아 있으면 아무도 안 쓰는 Wine이에요: 사용자에게 끄라고 하지 않고 꺼요
  fi
  ! wine_running
}
# 업데이트와 되돌리기가 바꾸기 직전에 봐요: wine_idle이 못 비운 Wine을 꺼도 되나요?
#   "": 저절로 하는 업데이트. 쓰는 중인 건 끄지 않아요
#   wine: 사용자가 단추를 눌렀어요. 열어 둔 공식 실행기 창과 winecfg 같은 도구도 꺼요
#   game: 게임을 꺼도 된다고 앱에서 확인받았어요
wine_may_stop() { # <""|wine|game>
  [ -n "$1" ] || return 1
  PROC_AT=-9   # 조금 전에 본 목록 말고 지금을 봐요
  if game_up || play_starting; then [ "$1" = game ]; fi
}
# 그 Wine을 꺼요. 받거나 푸는 중인 게임 파일은 도중에 끊으면 처음부터 다시 받을 수 있어서 누가 눌러도 끊지 않아요
wine_stop_used() {
  if launcher_downloading; then die "공식 실행기가 받는 중이에요. 다 받은 뒤에 해 주세요."; fi
  cmd_stop
}
# 실행기가 떠 있는 동안 창을 숨겨 두고, 받기가 끝나면(또는 받을 게 없으면) 실행기를 꺼요.
cmd_launcher_keeper() {
  local start seen=0 done_n=0 i st dlh_on=0 dlh_name="" dlh_max=0
  if keeper_lost; then return 0; fi
  start="$(date +%s)"; echo $$ > "$KEEPER_PID"; sleep 1
  if keeper_lost; then return 0; fi   # 둘이 같은 때에 켜졌으면 나중에 적은 쪽만 남아요
  for i in $(seq 20); do launcher_up && break; sleep 1; done   # 막 켠 실행기가 프로세스 목록에 뜰 때까지
  # 실행기가 스스로 다시 켜지는 짧은 틈(자체 업데이트 같은)은 5초 더 기다려 봐요
  while launcher_up || { sleep 5; launcher_up; }; do
    if keeper_lost; then return 0; fi   # 실행기를 껐다 켜는 사이에 새 지킴이가 떴어요: 표시들은 그쪽 것이라 두고 물러나요
    # 멈춰 둔 실행기는 깨우거나 끄는 쪽이 표시를 지워요. 그동안은 프로세스 목록을 찾지 않고 런처 앱과 멈춘 pid만 봐요.
    # 앱이 꺼지면 깨워서 꺼요. 실행기가 다른 이유로 꺼졌으면 바깥 고리가 알아채고 끝나요.
    if [ -f "$PAUSED_FLAG" ]; then
      while [ -f "$PAUSED_FLAG" ] && paused_alive; do
        if keeper_lost; then return 0; fi
        warm_active || play_starting || { launcher_kill; break 2; }
        sleep 3
      done
      rm -f "$PAUSED_FLAG"; continue
    fi
    # 게임시작이 실행기를 쓰는 동안에는 spwin /start가 창을 숨기고, 끄거나 멈추지도 않아요
    if play_starting; then sleep 3; continue; fi
    # 예약 시간 밖이라 멈춰 둔 실행기에는 창 도우미를 부르지 않아요 (멈춘 프로세스의 창을 만지면 기다리기만 해요)
    dl_govern_ensure   # 받는 도중에 죽었으면 멈춰 둔 실행기를 깨울 사람이 없어서 받기가 그대로 서 있어요
    if [ -f "$DL_HELD" ]; then
      if dl_govern_wanted; then sleep 5; else rm -f "$DL_HELD"; launcher_resume; sleep 1; fi
      continue
    fi
    # 숨긴 실행기에 뜬 기기 사양 알림을 닫고 창을 숨겨요 (Wine 프로세스 하나로 둘 다). 사용자가 실행기를 보는 중이면 아무것도
    # 누르지 않아요: 같은 크기의 다른 안내 창일 수도 있고, 보는 사람이 직접 닫으면 돼요
    [ -f "$SHOW_FLAG" ] || device_note hide >/dev/null 2>&1 || true
    # 게임 중에는 실행기를 그대로 두니 15초에 한 번만 봐요. spwin은 부를 때마다 Wine 프로세스를 하나 띄워요
    # (맥 2026-12-12: 3초마다 부르면 게임을 켜는 2분 동안 35번)
    if game_up; then sleep 15; continue; fi
    st="$(dl_state)"; dl_history_see "$st"
    # 받거나 푸는 동안은 쉬어도 맥이 잠들지 않게 해요 (잠들면 받기가 끊겨요). 끝나면 풀어요
    case "$st" in downloading|installing) keep_awake_on -i ;; *) keep_awake_off ;; esac
    case "$st" in
      downloading|installing|stalled|scheduled) seen=1; done_n=0 ;;
      done)
        done_n=$((done_n + 1))
        # 창을 보고 있거나 게임 중이면 그대로 둬요
        if launcher_wanted; then :
        elif warm_active; then
          # 런처 앱이 열려 있는 동안 미리 켜 둔 실행기: 업데이트 확인(받은 게 있으면 받기)이 끝날 즈음 멈춰서 CPU를 쓰지 않게 해요
          if keeper_settled "$WARM_SETTLE"; then launcher_pause; fi
        # 받은 게 있으면 끝나고 30초 뒤에, 받을 게 없었으면 5분 동안 아무 일이 없을 때 꺼요 (앱이 꺼진 뒤 남은, 미리 켜 둔
        # 실행기는 받은 게 없으면 바로 꺼요)
        elif { [ -f "$WARM_FLAG" ] && [ $seen = 0 ]; } || keeper_settled 300; then
          if [ $seen = 1 ]; then echo "ok $(date +%Y-%m-%d\ %H:%M) 받기 끝" > "$DL_RESULT" || missed "note that the download ended"
          elif [ ! -f "$WARM_FLAG" ]; then echo "ok $(date +%Y-%m-%d\ %H:%M) 받을 업데이트 없음" > "$DL_RESULT" || missed "note that there was no update"; fi
          launcher_kill
          break
        fi ;;
    esac
    sleep 3
  done
  if [ "$dlh_on" = 1 ]; then dl_history_add stopped "$dlh_name" "$dlh_max"; fi   # 다 받기 전에 실행기가 꺼졌어요
  if keeper_lost; then return 0; fi
  # 실행기가 꺼지면(창의 X로 닫아도) ‘실행기 보기’와 미리 켜 둔 상태도 지워요. 다음에 켤 때는 다시 숨긴 채로 시작해요.
  rm -f "$KEEPER_PID" "$SHOW_FLAG" "$WARM_FLAG" "$PAUSED_FLAG"
}
# 숨김 지기가 보는 실행기가 할 일을 마쳤나요: 받은 게 있으면 끝나고 30초(10번) 지났을 때, 없었으면 켜고 <초>가 지났을 때
# (cmd_launcher_keeper의 seen, done_n, start를 읽어요)
keeper_settled() { if [ "$seen" = 1 ]; then [ "$done_n" -ge 10 ]; else [ $(( $(date +%s) - start )) -ge "$1" ]; fi; }
keeper_lost() { pid_file_lost "$KEEPER_PID" launcher-keeper; }   # 다른 지킴이가 맡았나요
keeper_ensure() { # 숨김 지기가 없으면 띄워요
  dl_govern_ensure
  pid_file_runs "$KEEPER_PID" launcher-keeper && return 0
  nohup /bin/bash "$SELF" launcher-keeper >/dev/null 2>&1 &
}
cmd_game_update() { # [--show] [--force] [--check]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요 (--force: 공간 검사 없이, --check: 업데이트 단추가 불러요)
  local a show=0 force=0 check=0
  for a in "$@"; do case "$a" in --show) show=1 ;; --force) force=1 ;; --check) check=1 ;; esac; done
  need_start; need_launcher
  if [ $check = 1 ]; then [ ! -f "$SHOW_FLAG" ] || show=1; game_update_afresh; fi   # 보고 있던 창은 새로 켠 것도 보여요
  [ $force = 1 ] || space_check
  game_update_start $show
  # 공식 실행기는 깔렸는데 게임이 없으면 앱의 다운로드 단추가 이 명령을 불러요. 그때도 ‘게임 받기’를 대신 눌러요
  [ $show = 1 ] || first_download_press
}
# 패치는 공식 실행기가 켜질 때만 확인해요: 떠 있던 실행기로는 새 패치를 모를 수 있어서, 창을 열어 둔 것이어도 끄고 새로 켜요 (단추를
# 누른 거예요). 게임 중이거나 받는 중이면 둬요.
# 인터넷이 없으면 공식 실행기는 아무 말이 없어요. 그걸 받을 게 없다고 하지 않게 먼저 봐요 (응답이 오면, 제한에 걸린 403이어도 닿는 거예요)
game_update_afresh() {
  curl -sS -o /dev/null --max-time 8 "$OFFICIAL_SITE" 2>/dev/null || curl -sS -o /dev/null --max-time 8 https://api.github.com 2>/dev/null ||
    die "인터넷에 닿지 않아서 게임 업데이트를 확인하지 못했어요. 인터넷 연결을 확인해 주세요."
  PROC_AT=-9   # 조금 전에 본 목록 말고 지금을 봐요
  if launcher_up && ! game_up && ! watch_alive && ! play_starting && ! launcher_downloading; then
    rm -f "$SHOW_FLAG"
    wine_idle || true   # lint: ok swallowed still up: game_update_start goes on with that one
    PROC_AT=-9
  fi
}
need_launcher() { [ -f "$(exe_of launcher)" ] || die "공식 실행기가 없어요. 먼저 설치 파일로 설치해 주세요."; }
game_update_start() { # <1이면 실행기 창을 보여요>  공간 검사 없이 공식 실행기를 띄워요 (게임시작과 다운로드 단추도 써요)
  local l log
  need_launcher; l="$(exe_of launcher)"
  mkdir -p "$LOG_DIR"   # 없으면 아래에서 실행기가 켜지지 않는데 아무 말도 없어요
  log="$LOG_DIR/launcher-$(date +%Y%m%d-%H%M%S).log"
  if [ "$1" = 1 ]; then touch "$SHOW_FLAG"; else rm -f "$SHOW_FLAG"; fi
  spwin_exe >/dev/null || warn "spwin.exe가 없어서 실행기 창을 숨기지 못해요 (build-app.sh에 mingw-w64가 필요해요)."
  rm -f "$DL_RESULT"
  if launcher_up; then
    launcher_resume
    say "공식 실행기가 이미 떠 있어요"
  else
    runtime_settle   # 확인이 남은 Wine 위에 실행기를 켜 두면 게임시작도 확인을 못 해요
    rm -f "$PAUSED_FLAG"
    say "공식 실행기를 뒤에서 켜요"
    ( snap_auto ) >/dev/null 2>&1 || missed "take the automatic snapshot"   # 실행기가 게임을 패치하기 전에 Windows 폴더와 설정을 떠 둬요
    apply_settings
    # 뒤에 남는 셸이 이 스크립트의 출력을 물려받으면 안 돼요: 진단 기록을 켜면 그 셸이 실행기가 꺼질 때까지 남아서(기록을
    # 받아 적느라), 출력이 닫히기를 기다리는 앱에서 '패치 확인'과 '다운로드'가 "공식 실행기를 뒤에서 켜요"에서 멈춰 있었어요
    if [ "$(setting wine_log)" = 0 ]; then (cd "$(dirname "$l")" && w "$l" >"$log" 2>&1 &) >/dev/null 2>&1
    else (cd "$(dirname "$l")" && WINEDEBUG="$WINE_LOG_CHANNELS" DXMT_LOG_LEVEL=debug w "$l" 2>&1 | wine_log_writer "$log" &) >/dev/null 2>&1; fi
    # 창 없이 켤 때는 본 창이 뜨는 순간 숨겨요 (숨김 지기는 3초마다 봐서 그 사이에 창이 잠깐 보여요). 게임시작은
    # spwin /start가 직접 숨겨요.
    [ "$1" = 1 ] || play_starting || (spwin /wait 60 >/dev/null 2>&1 &)
  fi
  keeper_ensure
  note "받기와 패치는 공식 실행기가 뒤에서 해요. 진행은 런처 화면에 보여요."
  note "실행기 화면을 확인하려면 ‘실행기 보기’를 눌러요."
}
# 숨긴 공식 실행기는 게임이 켜진 뒤에도 Qt 스레드 하나가 쉬지 않고 시간을 물어봐서 코어 하나의 절반 넘게 계속 써요
# (게임하는 동안 전체 CPU의 4분의 1쯤). 게임하는 동안은 macOS 백그라운드 우선순위(taskpolicy -b)로 내려 두고,
# 게임이 꺼지거나 사용자가 실행기 창을 열면 되돌려요. 멈추지는 않아서 실행기는 계속 돌아요. 게임 프로세스는 건드리지 않아요.
# Program Files의 Launcher.exe는 잠깐 뜨는 껍데기이고, 실제 실행기는 버전 폴더(예: 1.2.8.2345) 안의 SilverPalaceLauncherGlobal.exe예요.
LAUNCHER_EXE_PAT='SilverPalaceLauncherGlobal\.exe|SilverPalaceLauncherGlobal.Launcher\.exe'
launcher_bg() { # <1|0>
  local p flag=-B
  [ "$1" = 1 ] && flag=-b
  for p in $(launcher_pids "$LAUNCHER_EXE_PAT"); do taskpolicy "$flag" -p "$p" >/dev/null 2>&1 || true; done
  return 0
}
