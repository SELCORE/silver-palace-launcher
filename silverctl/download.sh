# shellcheck shell=bash
# download: how the official launcher's download is doing, speed limit and hours

DL_SAMPLE="$CACHE_DIR/download-sample"
DL_RESULT="$CACHE_DIR/game-update.result"
DL_APPLY="$CACHE_DIR/download-applying"   # "<받는 폴더가 없어진 때> <마지막으로 푸는 걸 본 때>" (0 0: 아직 받는 폴더가 있어요)
DL_APPLY_MAX=7200    # 받는 폴더가 없어지고 이만큼(초) 지나면 무엇이 바뀌든 다 끝난 걸로 봐요 (실행기가 끝없이 떠 있지 않게)
DL_APPLY_OPEN=600    # 새로 쓰는 파일 없이 열어 두기만 한 건 이만큼(초)까지만 기다려요
game_dir_read() { # 게임이 놓이는(놓일) 폴더를 REPLY에
  local g l
  exe_read game; g="$REPLY"; exe_read launcher; l="$REPLY"
  if [ -n "$g" ] && [ -f "$g" ]; then
    dir_of "$g"
    case "$g" in *-Win64-Shipping.exe) REPLY="$(cd "$REPLY/../../.." && pwd)" ;; esac
  elif [ -n "$l" ]; then dir_of "$l"; REPLY="$REPLY/Silver Palace"
  else REPLY="$GAME_ROOT"; fi
}
game_dir() { local REPLY; game_dir_read; echo "$REPLY"; }
# 게임을 처음 받는 데 더 필요한 공간 (바이트): 공식 요구 사양에서 게임 폴더에 이미 받아 둔 만큼을 빼요.
# 게임이 깔려 있거나 공식 실행기가 떠 있으면(받거나 패치하는 중) 0이에요. 그때는 재지도, 막지도 않아요.
space_need_read() {
  local have
  exe_read game
  if { [ -n "$REPLY" ] && [ -f "$REPLY" ]; } || launcher_up; then REPLY=0; return 0; fi
  game_dir_read; have=$(( $(kb_of "$REPLY") * 1024 ))
  REPLY=$(( GAME_SPACE_GIB * 1073741824 - have ))
  if [ "$REPLY" -le 0 ]; then REPLY=0; fi
}
space_need() { local REPLY; space_need_read; echo "$REPLY"; }
# 받기를 시작하는 명령(get-game, game-update)이 먼저 공간을 봐요. 모자라면 space_short=<남은>|<필요>|<요구 사양 GiB>
# 줄(바이트)과 주의를 찍고 3으로 끝나요. 앱이 알리고, ‘그래도 받기’를 누르면 --force로 다시 해요.
space_check() {
  local free need
  need="$(space_need)"; [ "$need" -gt 0 ] || return 0
  free="$(free_bytes "$(game_dir)")"; [[ "$free" =~ ^[0-9]+$ ]] || return 0
  [ "$free" -ge "$need" ] && return 0
  echo "space_short=$free|$need|$GAME_SPACE_GIB"
  echo "space_snapshots=$(tm_snapshots "$APP_HOME")"
  warn "공간이 모자라요: %s GB가 필요한데 %s GB 남았어요." "$(( (need + 999999999) / 1000000000 ))" "$((free / 1000000000))"
  exit 3
}
# 받는 폴더를 한 번 재서 DLS_* 변수에 담아요 (download-status와 dl_state가 같이 써요). 지난번 잰 값과 견줘서 받는 중인지,
# 푸는 중인지, 멈췄는지 정하고, 이번 값을 표본 파일에 적어요. DL_PEEK=1이면 견주기만 하고 적지 않아요. 속도는 여기서 재지
# 않아요: 공식 실행기가 몰아서 써서, 3초 사이만 보면 잘 받는 중에도 0이 나와요. 앱이 1분을 평균 내요 (app/Download.swift).
dl_sample() {
  local now last=0 lastb=0 changed=0
  proc_fresh || proc_snap
  DLS_bytes=0; DLS_parts=0; DLS_state=""
  game_dir_read; DLS_dir="$REPLY"; DLS_dl="$DLS_dir/Downloading"; now="${DL_AT:-$(date +%s)}"
  [ -f "$DL_SAMPLE" ] && read -r last lastb changed 2>/dev/null < "$DL_SAMPLE" || true
  [[ "$last" =~ ^[0-9]{1,12}$ && "$lastb" =~ ^[0-9]{1,18}$ ]] || { last=0; lastb=0; changed=0; }   # 없거나 깨진 표본은 첫 표본처럼 다뤄요
  [[ "$changed" =~ ^[0-9]{1,12}$ ]] || changed=0
  last=$((10#$last)); lastb=$((10#$lastb)); changed=$((10#$changed))   # 앞에 0이 붙은 깨진 수(089)는 계산식이 8진수로 읽다가 멈춰요
  if [ -d "$DLS_dl" ]; then
    DLS_bytes=$(( $(kb_of "$DLS_dl") * 1024 ))
    DLS_parts="$(find "$DLS_dl" -type f -name '*.zip.[0-9]*' 2>/dev/null | wc -l | tr -d ' ' || true)"   # 실행기가 그사이 지운 파일이 있으면 find가 실패해요
    if [ "$last" -gt 0 ] && [ "$DLS_bytes" -gt "$lastb" ]; then
      DLS_state=downloading; changed=$now
    elif [ "$last" -gt 0 ] && [ "$DLS_bytes" -lt "$lastb" ]; then DLS_state=installing; changed=$now
    elif [ "$last" -eq 0 ]; then DLS_state=downloading   # 첫 표본: 아직 비교할 게 없어요
    # 그대로인 채로 실행기가 꺼져 있으면 30초, 떠 있으면 90초(푸는 중이나 잠깐 쉬는 틈일 수 있어요) 넘으면 멈춘 거예요
    elif ! launcher_up && [ $(( now - changed )) -gt 30 ]; then DLS_state=paused
    elif [ $(( now - changed )) -gt 90 ]; then
      if ! launcher_up; then DLS_state=paused
      # 다 받고 나면 공식 실행기는 ‘설치 중’에 받은 조각을 먼저 읽어 확인하고 풀어요. 그동안 받는 폴더 크기는 그대로라
      # 멈춘 것처럼 보여요(2026-12-16 보고: 44.1 GB에서 ‘멈춤’, 공식 실행기는 Installing). 그때는 푸는 중이에요.
      elif dl_busy "$DLS_dir" "$DLS_dl"; then DLS_state=installing
      else DLS_state=stalled; fi
    else DLS_state=downloading; fi
    [ "$changed" -gt 0 ] || changed=$now
    # 이 폴더가 없어진 뒤에도 푸는 중인지 dl_applying이 봐요. 이미 그렇게 적혀 있으면 다시 적지 않아요 (받는 내내 3초마다 와요)
    if launcher_up; then first_line "$DL_APPLY"; [ "$REPLY" = "0 0" ] || dl_apply_note 0 0; fi
  else
    if dl_applying "$DLS_dir" "$now"; then DLS_state=installing
    elif [ -f "$DLS_dir/SilverPalaceClient.exe" ]; then DLS_state='done'; else DLS_state=none; fi
    changed=$now
  fi
  # 예약 시간 밖이라 런처가 멈춰 둔 받기
  if dl_held; then DLS_state=scheduled; changed=$now; fi
  [ "${DL_PEEK:-0}" != 1 ] || return 0
  [ -d "$CACHE_DIR" ] || mkdir -p "$CACHE_DIR" 2>/dev/null || return 0   # 적을 자리가 없어도 답은 해요
  # 바꿔치기로 적어요: 그냥 > 로 쓰면 비우고 쓰는 사이에 읽은 다른 명령이 빈 표본을 받아서 받기 상태를 잘못 알아요
  write_from "$DL_SAMPLE" echo "$now $DLS_bytes $changed" || true   # lint: ok swallowed a sample, the next one comes in seconds
}
# 새 버전 패치(사전 다운로드 포함)는 Downloading/<지금 버전>_<새 버전>/ 에 큰 임시 파일로 받아요. 그 폴더 이름을 REPLY에 (없으면 빈칸)
dl_versions_read() { # <받는 폴더>
  local d; REPLY=""
  for d in "$1"/*_*/; do [ -d "$d" ] || continue; d="${d%/}"; REPLY="${d##*/}"; return 0; done
}
# 받기 기록: 무엇을(이전 버전 -> 새 버전) 얼마나 받았는지 문제 보고서에 남겨요. 받는 폴더는 끝나면 없어져서, 처음 설치한 뒤 게임을
# 통째로 또 받은 보고(이슈 #25)에서 왜 그랬는지 알 수 없었어요. 숨김 지기 하나만 적어요: 시작할 때 한 줄, 끝나면 크기와 함께 한 줄.
DL_HISTORY="$CACHE_DIR/download-history"
dl_history_add() { # <started|finished|stopped> <폴더 이름> <받은 바이트>  이름은 공식 실행기가 지은 거라 버전에 쓰는 글자만 남겨요
  local n="${2//[^0-9A-Za-z._-]/?}"; n="${n:0:60}"
  case "$n" in '') n="no version folder" ;; *) n="${n%%_*} -> ${n#*_}" ;; esac
  mkdir -p "$CACHE_DIR" 2>/dev/null || true
  { echo "$(date '+%Y-%m-%d %H:%M:%S') $1, $n, $(( $3 / 1048576 )) MB" >> "$DL_HISTORY"; } 2>/dev/null || return 0
  trim_file "$DL_HISTORY" 40
}
# <dl_state의 답>  숨김 지기가 볼 때마다 불러요. dlh_on, dlh_name, dlh_max는 숨김 지기의 변수예요
dl_history_see() {
  local at bytes x name
  case "$1" in
    downloading|installing|stalled|scheduled|paused)
      game_dir_read; dl_versions_read "$REPLY/Downloading"; name="$REPLY"
      first_line "$DL_SAMPLE"; read -r at bytes x <<< "$REPLY"; [[ "$bytes" =~ ^[1-9][0-9]{0,17}$ ]] || return 0   # 0: 다 받고 마무리하는 중이에요
      if [ "$dlh_on" = 1 ] && [ -n "$name" ] && [ "$name" != "$dlh_name" ]; then dl_history_add stopped "$dlh_name" "$dlh_max"; dlh_on=0; fi
      if [ "$dlh_on" = 0 ]; then dlh_on=1; dlh_name="$name"; dlh_max=0; dl_history_add started "$name" "$bytes"; fi
      if [ "$bytes" -gt "$dlh_max" ]; then dlh_max="$bytes"; fi ;;
    'done') if [ "$dlh_on" = 1 ]; then dl_history_add finished "$dlh_name" "$dlh_max"; dlh_on=0; fi ;;
  esac
}
dl_held() { [ -f "$DL_HELD" ] && [ -d "$DLS_dl" ] && pid_file_runs "$DL_GOV_PID" dl-govern; }
cmd_download_status() {
  local DL_AT DLS_dl; DL_AT="$(date +%s)"   # 견줄 때 셸 판과 Swift 판이 같은 때를 봐요
  CORE_FACTS=""
  if core_on; then
    proc_snap; game_dir_read; DLS_dl="$REPLY/Downloading"
    core_fact now "$DL_AT"; core_fact game_dir "$REPLY"; core_flag game_running game_up; core_flag launcher_running launcher_up
    REPLY="${PROC_LAUNCHERS//$'\n'/,}"; core_fact launcher_pids "${REPLY%,}"; core_flag download_held dl_held
  fi
  core_answer download-status download_status_lines
}
download_status_lines() {
  local t tenths
  dl_sample
  echo "state=$DLS_state"
  setting_read dl_hours; echo "dl_hours=$REPLY"
  setting_read dl_limit; echo "dl_limit=$REPLY"
  echo "bytes=$DLS_bytes"
  tenths=$(( (DLS_bytes * 10 + 536870912) / 1073741824 )); echo "gb=$((tenths / 10)).$((tenths % 10))"   # GB, 소수 한 자리로 반올림
  echo "parts=$DLS_parts"
  if launcher_up; then echo "launcher=running"; else echo "launcher=off"; fi
  if [ -f "$SHOW_FLAG" ]; then echo "window=shown"; else echo "window=hidden"; fi
  echo "game_dir=$DLS_dir"
  dl_versions_read "$DLS_dl"; t="$REPLY"
  echo "from=${t%%_*}"
  echo "target=${t:+${t#*_}}"
  if [ -f "$DL_RESULT" ]; then first_line "$DL_RESULT"; echo "last_result=$REPLY"; fi
  return 0
}
# 이어 받기: 받다 멈춘(일시정지했거나 중간에 끈) 받기를 공식 실행기의 ‘계속 다운로드’ 단추로 다시 시작해요. 게임시작처럼
# 숨긴 실행기가 자기 단추를 누르게 해요(같은 자리). 그 단추는 누를 때마다 받기와 일시정지가 바뀌어서, 누르기 전에
# 4초 동안 받는 폴더가 그대로인지 보고(커지거나 줄면 이미 받거나 푸는 중이라 누르지 않아요), 딱 한 번만 누른 뒤
# 폴더가 다시 커지는지 10초 동안 확인해요.
# <게임 폴더> <받는 폴더>: 받는 폴더 크기가 그대로여도 공식 실행기가 받은 걸 다루고 있나요? 받은 조각을 읽기 전용으로 열어
# 두었거나(확인하거나 푸는 중), 받는 폴더 밖 게임 폴더에 2분 안에 바뀐 파일이 있으면(풀어 놓는 중) 그래요. ctime을 봐요:
# 푼 파일에 원래 날짜를 붙여도 ctime은 바뀌어요.
dl_busy() {
  [ -d "$2" ] || return 1
  [ -z "$(timed 5 lsof -Fa +D "$2" 2>/dev/null | grep -x 'ar')" ] || return 0
  [ -n "$(find "$1" -path "$2" -prune -o -type f -cmin -2 -print 2>/dev/null | head -1)" ]
}
# 받는 폴더가 없어진 뒤에도 공식 실행기가 아직 풀거나 확인하고 있나요? 폴더가 없어졌다고 바로 끝난 걸로 보면 숨김 지기가
# 30초 뒤에 실행기를 멈추거나 꺼서, 패치가 끝나지 못하고 게임시작마다 처음부터 다시 받을 수 있어요 (12/22 보고: 1.0.1.0).
# 1분 안에 바뀐 게임 파일이 있거나 실행기가 게임 파일을 열어 두었으면 푸는 중이에요. Saved(설정)와 로그는 보지 않아요.
# 받는 걸 본 뒤에만 살펴요. 평소에 게임 폴더를 매번 훑지 않게요.
dl_apply_note() { # <없어진 때> <마지막으로 본 때>  (앱과 숨김 지기가 같이 써서 바꿔치기로 적어요)
  mkdir -p "$CACHE_DIR" 2>/dev/null || true
  echo "$1 $2" | write_file "$DL_APPLY" || true   # lint: ok swallowed a sample, the next one comes in seconds
}
dl_applying() { # <게임 폴더> <지금>
  local gone="" seen="" now="$2"
  [ -f "$DL_APPLY" ] || return 1
  if game_up; then rm -f "$DL_APPLY"; return 1; fi   # 게임이 켜졌으면 다 푼 거예요
  launcher_up || return 1
  read -r gone seen 2>/dev/null < "$DL_APPLY" || true
  [[ "$gone" =~ ^[0-9]{1,12}$ && "$seen" =~ ^[0-9]{1,12}$ ]] || { gone=0; seen=0; }
  gone=$((10#$gone)); seen=$((10#$seen))
  if [ "$gone" -eq 0 ] || [ "$gone" -gt "$now" ] || [ "$seen" -gt "$now" ]; then gone=$now; seen=$now; dl_apply_note "$gone" "$seen"; fi
  if [ $((now - gone)) -lt "$DL_APPLY_MAX" ]; then
    if [ -n "$(find "$1" \( -name Saved -o -iname logs -o -path "$1/Downloading" \) -prune -o -type f ! -iname '*.log' -cmin -1 -print -quit 2>/dev/null)" ]; then
      dl_apply_note "$gone" "$now"; return 0
    fi
    if [ $((now - seen)) -lt "$DL_APPLY_OPEN" ] && launcher_has_open "$1"; then return 0; fi
    [ $((now - seen)) -gt 120 ] || return 1   # 잠깐 쉬는 틈일 수 있어서 2분은 더 지켜봐요
  fi
  rm -f "$DL_APPLY"; return 1
}
# 공식 실행기가 이 폴더 안의 파일을 열어 두었나요 (폴더 자체와 Saved는 빼요). lsof는 진짜 경로를 찍어서 폴더 이름으로 찾아요
launcher_has_open() { # <폴더>
  local pids; pids="$(launcher_pids | paste -sd, -)"; [ -n "$pids" ] || return 1
  [ -n "$(timed 5 lsof -a -p "$pids" -d '^cwd,^txt' -Ftn 2>/dev/null | DIR="/$(basename "$1")/" awk '
    /^t/ { reg = ($0 == "tREG") }
    /^n/ && reg && index($0, ENVIRON["DIR"]) && !index($0, "/Saved/") && tolower($0) !~ /\/logs\/|\.log$/ { print; exit }' || true)" ]
}
cmd_download_resume() {
  local e dl b0 b1 i
  need_start
  game_up && die "게임을 켜 둔 동안에는 이어 받을 수 없어요."
  dl="$(game_dir)/Downloading"
  [ -d "$dl" ] || die "이어 받을 게 없어요."
  [ ! -f "$DL_HELD" ] || cmd_dl_now >/dev/null   # 예약 시간 밖이어도 사용자가 눌렀으면 지금 받아요
  e="$(spwin_exe)" || die "실행기 도우미(spwin.exe)가 없어요."
  say "공식 실행기에서 이어 받는 중"
  rm -f "$SHOW_FLAG"
  if launcher_up; then
    launcher_resume; keeper_ensure
  else
    # 꺼져 있으면 창 없이 켜고 본 창이 뜰 때까지 기다려요
    game_update_start 0 >/dev/null
    spwin /wait 45 >/dev/null 2>&1 || die "공식 실행기 창이 뜨지 않았어요. ‘실행기 보기’로 실행기를 확인해 주세요."
  fi
  b0="$(kb_of "$dl")"; sleep 4; b1="$(kb_of "$dl")"
  if [ "$b1" != "$b0" ]; then echo "download_resume=already"; return 0; fi
  # 다 받고 푸는(설치 중인) 실행기에는 누를 단추가 없어요. 누르지 않고 기다리게 해요
  if dl_busy "$(game_dir)" "$dl"; then say "공식 실행기가 받은 파일을 풀고 있어요. 끝날 때까지 기다려 주세요."; echo "download_resume=installing"; return 0; fi
  # 한 번만 눌러요: 창이 있으면 곧바로 누르고, 다음 누름(10초 뒤) 전에 끝나게 8초만 줘요
  SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" /start "${START_AT[@]}" "${DIALOG_OK_AT[@]}" 8 "$(winpath "$dl")" >/dev/null 2>&1 || true
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    [ "$(kb_of "$dl")" -gt "$b1" ] && { echo "download_resume=ok"; return 0; }
  done
  die "이어 받지 못했어요. ‘실행기 보기’로 공식 실행기에서 계속 다운로드를 눌러 주세요."
}
# 공식 실행기가 게임을 받거나 풀고 있나요?
dl_state() { dl_sample >/dev/null 2>&1; echo "$DLS_state"; }   # downloading installing stalled paused done none scheduled. 늘 $(dl_state)로 불러요
launcher_downloading() { case "$(dl_state)" in downloading|installing|stalled|scheduled) return 0 ;; esac; return 1; }
# 게임은 공식 실행기가 받아서 런처가 속도를 직접 정할 수 없어요 (macOS에서 프로세스별 속도 제한은 관리자 권한이 필요해요).
# 그래서 받는 동안 실행기를 아주 짧게 멈췄다(SIGSTOP) 풀기(SIGCONT)를 되풀이해요: 멈춘 동안은 받은 데이터를 읽지 않아서 서버가
# 보내는 속도를 스스로 늦춰요 (TCP). 2초마다 받는 폴더가 커진 양을 재서 상한에 맞게 도는 몫을 고쳐요. 예약 시간 밖이면 받는
# 중인 실행기를 멈춰 두고(새로 받기 시작한 것도), 시간이 되면 풀어요. 앱의 ‘지금 받기’는 이번 실행기가 꺼질 때까지 예약을 무시해요.
# 받지 않는 실행기(게임시작용으로 미리 켜 둔 것)와 게임 중, 게임시작 중, 숨김 지기가 멈춰 둔 실행기는 건드리지 않아요.
DL_GOV_PID="$APP_HOME/.dl-govern.pid"
DL_HELD="$APP_HOME/.dl-held"   # 예약 시간 밖이라 받기를 멈춰 뒀어요 ("<시작 시각>")
DL_NOW="$APP_HOME/.dl-now"     # ‘지금 받기’: 이번 실행기는 예약을 무시해요
DL_GOV_PERIOD=2
dl_hours_open() { # 지금 받아도 되는 시간인가요
  local v s e h
  v="$(setting dl_hours)"; [ -n "$v" ] && [ ! -f "$DL_NOW" ] || return 0
  s="$((10#${v%-*}))"; e="$((10#${v#*-}))"; h="$((10#$(date +%H)))"
  if [ "$s" -lt "$e" ]; then [ "$h" -ge "$s" ] && [ "$h" -lt "$e" ]; else [ "$h" -ge "$s" ] || [ "$h" -lt "$e" ]; fi
}
dl_govern_wanted() { [ "$(setting dl_limit)" != 0 ] || [ -n "$(setting dl_hours)" ]; }
dl_govern_ensure() {
  dl_govern_wanted || return 0
  pid_file_runs "$DL_GOV_PID" dl-govern && return 0
  nohup /bin/bash "$SELF" dl-govern >/dev/null 2>&1 &
}
cmd_dl_now() { touch "$DL_NOW"; rm -f "$DL_HELD"; echo "dl_now=1"; }
cmd_dl_govern() {
  local pt=0 frac=1000 b0 b1 d lim run rest dl now
  pids="" stopped=0   # local이면 끝낼 때 도는 trap에서 안 보여서, 멈춰 둔 실행기를 못 깨워요
  if pid_file_lost "$DL_GOV_PID" dl-govern; then return 0; fi
  echo $$ > "$DL_GOV_PID"; sleep 1
  if pid_file_lost "$DL_GOV_PID" dl-govern; then return 0; fi   # 둘이 같은 때에 켜졌으면 나중에 적은 쪽만 남아요
  gov_cont() { local p; [ $stopped = 1 ] || return 0; for p in $pids; do kill -CONT "$p" 2>/dev/null || true; done; stopped=0; }
  gov_stop() { local p; for p in $pids; do kill -STOP "$p" 2>/dev/null || true; done; stopped=1; }
  trap '_rc=$?; gov_cont; pid_file_lost "$DL_GOV_PID" dl-govern || rm -f "$DL_GOV_PID" "$DL_HELD" "$DL_NOW"; silver_report $_rc' EXIT
  dl="$(game_dir)/Downloading"
  while launcher_up && dl_govern_wanted && ! pid_file_lost "$DL_GOV_PID" dl-govern; do
    now="$(date +%s)"
    # 실행기 pid는 30초마다 다시 찾아요 (이 런처의 Wine인지 보려면 lsof를 써서 느려요). 멈춘 채로는 바꾸지 않아요
    if [ $stopped = 0 ] && [ $((now - pt)) -ge 30 ]; then
      pids="$(for p in $(launcher_pids); do pid_ours "$p" && echo "$p"; done | tr '\n' ' ')"
      if [ $pt = 0 ] && [ ! -f "$PAUSED_FLAG" ]; then stopped=1; gov_cont; fi   # 앞의 것이 실행기를 멈춘 채로 죽었을 수 있어요: 처음 한 번은 깨워요
      pt=$now
    fi
    # 숨김 지기가 멈춰 둔 실행기, 사용자가 보고 있는 실행기 창(멈추면 창이 굳어요), 게임 중, 게임시작 중에는 손대지 않아요
    if [ -f "$PAUSED_FLAG" ] || [ -f "$SHOW_FLAG" ] || game_up || play_starting || [ ! -d "$dl" ]; then gov_cont; rm -f "$DL_HELD"; sleep 3; continue; fi
    if ! dl_hours_open; then
      if [ -f "$DL_HELD" ]; then gov_stop; sleep 5; continue; fi
      b0="$(kb_of "$dl")"; sleep 3; b1="$(kb_of "$dl")"
      if [ "$b1" -gt "$b0" ]; then gov_stop; setting dl_hours | cut -d- -f1 > "$DL_HELD"; fi
      continue
    fi
    if [ -f "$DL_HELD" ]; then rm -f "$DL_HELD"; gov_cont; frac=1000; fi
    lim="$(setting dl_limit)"
    if [ "$lim" = 0 ]; then gov_cont; sleep 3; continue; fi
    # 상한: DL_GOV_PERIOD초 가운데 frac/1000만큼만 돌려요
    b0="$(kb_of "$dl")"
    run=$((DL_GOV_PERIOD * frac)); rest=$((DL_GOV_PERIOD * 1000 - run))
    gov_cont; sleep "$(awk -v m="$run" 'BEGIN {printf "%.2f", m / 1000}')"
    if [ "$rest" -gt 0 ]; then gov_stop; sleep "$(awk -v m="$rest" 'BEGIN {printf "%.2f", m / 1000}')"; fi
    b1="$(kb_of "$dl")"; d=$((b1 - b0))
    if [ "$d" -le 0 ]; then gov_cont; frac=1000; sleep 1; continue; fi   # 받는 게 아니라 푸는 중이거나 쉬는 틈이에요
    frac=$(( frac * lim * 1024 * DL_GOV_PERIOD / d ))
    [ "$frac" -le 1000 ] || frac=1000; [ "$frac" -ge 40 ] || frac=40
  done
}
