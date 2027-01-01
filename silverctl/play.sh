# shellcheck shell=bash
# play: starting the game

# 안전 모드 (play --safe): 계속 튕길 때 한 판만, 튕김과 엮였던 것들을 다 빼고 켜 봐요. 설정 파일은 그대로 두고 이 판에만 덮어요.
#   Metal 4 끔(Metal 3 방식), 레이 트레이싱 끔(D3DM_SUPPORT_DXR=0, 게임 설정 파일의 값도 꺼요), MetalFX 끔, FSR 프레임 생성 다리 끔,
#   고급 탭에 직접 넣은 환경 변수 빼기, 진단 기록 끔, Metal HUD(FPS 기록) 안 띄움. 엔진, DirectX, Wine, 해상도는 그대로예요.
# 게임은 숨긴 공식 실행기의 환경 값을 물려받아서, 떠 있는 실행기는 끄고 이 값으로 새로 켜요. 다음 보통 게임시작 때도 새로 켜요.
SAFE_OVERRIDE="metal4=0 raytracing=0 metalfx=0 fsr_metalfx=0 metal_hud=0 rec_mode=0 wine_log=0 env_vars="
SAFE_KEEP_KEYS="metal4 raytracing metalfx fsr_metalfx"   # 안전 모드가 괜찮았을 때 설정으로 굳히는 값 (safe-keep)
SAFE_RUN="$APP_HOME/.safe-run"          # "<때>": 마지막 게임시작이 안전 모드였어요 (다음 보통 게임시작이 실행기를 새로 켜요)
SAFE_RESULT="$APP_HOME/.safe-result"    # "<끝난 때> <논 초> <ok|bad>": 안전 모드 판이 어떻게 끝났나요
cmd_safe_keep() {
  local k
  for k in $SAFE_KEEP_KEYS; do [ "$(setting "$k")" = 0 ] || cmd_set "$k" 0 >/dev/null; done
  rm -f "$SAFE_RESULT"; echo "safe_keep=done"
}
# 디스크가 가득 차면 Wine은 계속 돌지만 레지스트리 저장이 오류 없이 사라져요 (맥 2026-12-22: reg add는 성공이라고 하고 3번 중 3번 사라짐)
disk_low_warn() {
  local f; f="$(free_bytes "$APP_HOME" 2>/dev/null || true)"
  if [[ "$f" =~ ^[0-9]+$ ]] && [ "$f" -lt 1073741824 ]; then
    warn "데이터 폴더가 있는 디스크에 공간이 %s MB밖에 없어요. 가득 차면 게임과 Wine 설정이 저장되지 않을 수 있어요. 공간을 비워 주세요." "$((f / 1048576))"
  fi
}
cmd_play() { # [--safe] [--official|--launcher|--direct]
  local a safe=0 rest=()
  runtime_settle
  for a in "$@"; do if [ "$a" = --safe ]; then safe=1; else rest+=("$a"); fi; done
  [ "${SILVER_SAFE:-0}" != 1 ] || safe=1   # 안전 모드 판이 업데이트로 꺼져서 감시꾼이 다시 켜는 게임도 안전 모드예요
  set -- ${rest[@]+"${rest[@]}"}
  need_start
  if [ $safe = 1 ]; then
    game_up && die "게임이 켜져 있어요."
    launcher_downloading && die "공식 실행기가 받는 중이에요. 다 받은 뒤에 해 주세요."
    export SILVER_OVERRIDE="$SAFE_OVERRIDE" SILVER_SAFE=1
    { date +%s > "$SAFE_RUN"; } 2>/dev/null || true; rm -f "$SAFE_RESULT"
    if launcher_up; then touch "$LAUNCHER_STALE"; fi
    note "안전 모드로 켜요: 이번 한 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성 없이 켜요. 설정은 그대로예요."
  elif [ -f "$SAFE_RUN" ] && ! game_up; then
    rm -f "$SAFE_RUN"
    if launcher_up; then touch "$LAUNCHER_STALE"; fi   # 안전 모드 값으로 켜진 실행기가 남아 있으면 새로 켜요
  fi
  disk_low_warn
  ( crash_prune ) >/dev/null 2>&1 || true
  if ! game_up; then notch_begin || true; fi   # 해상도 맞추기보다 먼저
  if ! game_up; then   # 그래픽이나 언어를 못 바꿔도 게임은 켜요
    ( start_preset_apply ) 2>/dev/null || missed "apply the preset picked at setup"
    power_preset
    ( display_auto_apply ) || missed "fit the game resolution to this display"
    game_settings_apply dx rt_off hdr_off game_lang pad_icons web_gpu fsr_fg rec
  fi
  local mode="${1:---auto}" exe args=() log
  ( logs_prune ) >/dev/null 2>&1 || true   # 오래된 로그와 보고서 자동 삭제 (설정에 따라)
  # 게임은 공식 실행기가 켤 때 넘기는 일회용 실행 확인 값(-Key, 공유 메모리, 파이프)이 없으면 로그인 화면 전에
  # 스스로 꺼져요 (계정 로그인은 그다음 게임 안에서 해요). 그래서 실행기가 있으면 숨긴 실행기의
  # ‘게임 시작’ 단추를 실행기 스스로 누르게 해요 (그 값은 우리가 읽거나 넘기지 않아요).
  if { [ "$mode" = --auto ] || [ "$mode" = --official ]; } && [ -f "$(exe_of launcher)" ] && spwin_exe >/dev/null; then
    cmd_play_official; return
  fi
  log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  mkdir -p "$PLAY_DIR"; rm -f "$GAMEWIN_FLAG"
  engine_apply "$(setting engine)"
  apply_settings
  case "$mode" in
    --direct) exe="$(exe_of game)" ;;
    --launcher) exe="$(exe_of launcher)" ;;
    *) exe="$(exe_of game)"; [ -n "$exe" ] && [ -f "$exe" ] || exe="$(exe_of launcher)" ;;
  esac
  [ -n "$exe" ] && [ -f "$exe" ] || { find_exes >/dev/null; die "실행할 파일이 없어요. install-launcher 또는 link-game을 먼저 해 주세요."; }
  # 게임에만 DirectX와 추가 인자를 넘겨요 (맨 위 SilverPalaceClient.exe는 인자를 Shipping exe로 그대로 넘겨요)
  if [ "$exe" = "$(exe_of game)" ] || [[ "$exe" == *-Win64-Shipping.exe ]]; then
    case "$(setting dx)" in 11) args+=(-dx11) ;; 12) args+=(-dx12) ;; esac
  fi
  say "실행: %s %s (엔진: %s, Wine: %s)" "$(basename "$exe")" "${args[*]:-}" "$(engine_current)" "$(runtime_active)"
  note "기록: %s" "$log"
  cd "$(dirname "$exe")" || return 1
  w "$exe" ${args[@]+"${args[@]}"} >"$log" 2>&1 &
  echo "pid=$!"
  watch_start
}

# 공식 실행기 화면에서 ‘게임 시작’ 단추와 기기 사양 알림의 ‘확인’ 단추 자리 (창 크기에 대한 비율)
START_AT=(0.866 0.80)
DIALOG_OK_AT=(0.5 0.83)
# 기기 사양 알림 (DeviceCheckDialog): 공식 실행기가 기기 정보를 게임사 서버에 보내 GPU·CPU·램 합격 여부를 받고, 하나라도 떨어지면
# ‘요구 사양을 만족하지 않는다’는 창을 띄워요. 진행을 막지 않는 안내라서 설치 중이나 실행기가 떠 있을 때 런처가 확인을 대신 눌러요
# (게임시작 중에는 spwin /start가 DIALOG_OK_AT으로 같은 창을 눌러요). 이 크기의 창만 눌러요.
DEVICE_NOTE_SIZE=444x290
device_note() { SPWIN_NOTE_SIZE="$DEVICE_NOTE_SIZE" spwin /note "${DIALOG_OK_AT[@]}" "$@"; }
PLAY_TIMES="$LOG_DIR/play-times.log"   # 게임시작마다 단계별 걸린 시간 (초)
# 게임시작: 실행기 창 찾기, 게임 시작 누르기, 알림 창 닫기, 게임 창 기다리기를 spwin.exe 하나가 0.1초마다 살피며 해요.
# 단계는 앱의 진행 막대에 보이고, 게임 창이 뜨면 끝나요. 미리 켜 둔 실행기가 있으면 깨워서 바로 눌러요.
START_OUTCOME="$PLAY_DIR/start-outcome"   # Swift 판이 남기는 "<창> <누름> <게임> <게임 창> <누른 수> <알림 창 수> <결과>": 때는 밀리초, 없으면 -
start_follow() { # <기록 파일> <시작한 때 ms>  spwin이 하는 말(표준 입력)을 줄마다 바로 앱에 알리고, 부른 쪽의 tw tc tg tgw clicks dialogs res에 담아요
  rm -f "$START_OUTCOME"
  if core_on; then
    CORE_FACTS=""; core_fact log "$1"; core_fact started_at "$2"; core_fact for_app "$([ "${SILVER_UI:-0}" = 1 ] && echo 1 || echo 0)"
    if core_do follow-start && read -r tw tc tg tgw clicks dialogs res < "$START_OUTCOME"; then
      rm -f "$START_OUTCOME"; tw="${tw#-}"; tc="${tc#-}"; tg="${tg#-}"; tgw="${tgw#-}"; return 0
    fi
    # 하다 멈췄으면 들은 데까지는 기록에 있어요: 그것부터 다시 읽고 나머지를 이어 들어요
    if [ -s "$1" ] && mv "$1" "$1.part"; then start_follow_lines "$1" "$2" < <(cat "$1.part" -); rm -f "$1.part"; return 0; fi
  fi
  start_follow_lines "$1" "$2"
}
start_follow_lines() {   # Swift 판: core/GameStart.swift
  local line ms LC_ALL=C   # 창 제목에 깨진 글자가 있어도 때를 찾게 (UTF-8에서는 =~가 그런 줄을 통째로 놓쳐요)
  tw="" tc="" tg="" tgw="" res="" clicks=0 dialogs=0
  while IFS= read -r line; do
    line="${line%$'\r'}"; { echo "$line" >> "$1"; } 2>/dev/null || true   # 켜는 동안 디스크가 차도 게임은 켜지는 중이에요: 끝까지 들어요
    ms=""; [[ "$line" =~ ms=([0-9]+) ]] && ms="${BASH_REMATCH[1]}"
    case "$line" in
      event=window*) tw="$ms"; progress 40 "게임 시작을 누르는 중" ;;
      event=click*) [ -n "$tc" ] || tc="$ms"; clicks=$((clicks + 1)) ;;
      event=dialog*\ n=1) dialogs=$((dialogs + 1)) ;;   # 알림 창 수 (같은 창을 다시 누른 건 빼요)
      event=game\ *) tg="$ms"; progress 70 "게임을 여는 중" ;;
      event=gamewin*) tgw="$ms"; { : > "$GAMEWIN_FLAG"; } 2>/dev/null || missed "note that the game window is there"; progress 100 "게임 창까지 %s초 걸렸어요" "$(secs_since "$tgw" "$2")" ;;
      result=*) read -r res <<< "${line#result=}" ;;
    esac
  done
}
cmd_play_official() {
  local i t0 from=cold tw="" tc="" tg="" tgw="" res="" clicks=0 dialogs=0 e log
  game_up && { note "게임이 이미 켜져 있어요."; return 0; }
  t0="$(now_ms)"
  mkdir -p "$LOG_DIR"; log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  # 켜는 동안에는 숨김 지기가 미리 켜 둔 실행기를 멈추거나 끄지 않아요
  echo $$ > "$PLAY_STARTING"; trap '_rc=$?; notch_leave; rm -f "$PLAY_STARTING"; silver_report $_rc' EXIT
  mkdir -p "$PLAY_DIR"; rm -f "$GAMEWIN_FLAG"   # 이번 판에서 게임 창을 봤다는 표시 (메모리 지킴이가 봐요)
  say "게임을 켜는 중"
  # 바꾼 설정을 아직 모르는 실행기(MetalFX 같은 환경 값)는 껐다가 새로 켜요 (게임을 받는 중이면 그대로 두고 다음에 해요).
  # 화면 배율이 바뀌어 Retina 모드가 달라졌을 때도요. 그때는 Wine 데스크톱도 새 값으로 켜지게 Wine이 다 꺼질 때까지 기다려요.
  local rs=0; if retina_stale; then rs=1; fi
  if { [ -f "$LAUNCHER_STALE" ] || [ "$rs" = 1 ]; } && launcher_up && ! launcher_downloading; then
    cmd_launcher_quit >/dev/null 2>&1 || missed "quit the official launcher before a start"
    for i in $(seq 20); do launcher_up || break; sleep 0.5; done
    if [ "$rs" = 1 ]; then for i in $(seq 20); do wine_running || break; sleep 0.5; done; fi
  fi
  launcher_up || rm -f "$LAUNCHER_STALE"
  engine_apply "$(setting engine)"   # 낡은 실행기를 끈 뒤에 해요: 새로 가져온 D3DMetal은 실행기가 꺼져 있어야 들어가요
  # 게임시작은 늘 실행기 창을 숨긴 채로 해요. ‘실행기 보기’로 열어 둔 창도 숨겨요. 미리 켜 둔 실행기는 게임을 켜는 데 쓰고,
  # 게임이 끝난 뒤에도 떠 있으면(끄지 않는 설정) 숨김 지기가 다시 멈춰 둬요.
  rm -f "$SHOW_FLAG"
  if launcher_up; then
    if [ -f "$PAUSED_FLAG" ]; then from=paused; else from=warm; fi
    apply_settings   # 레지스트리 설정은 게임이 켜질 때 읽어요 (미리 켜 둔 실행기여도 지금 맞춰요)
    launcher_resume; keeper_ensure
    progress 30 "미리 켜 둔 공식 실행기로 바로 시작해요"
  else
    progress 5 "공식 실행기를 창 없이 켜는 중"
    game_update_start 0 >/dev/null
  fi
  watch_start
  # 공식 실행기가 게임 시작 전에 파일을 검증하면 앱이 그 진행을 어림해요 (실행기가 읽은 양 ÷ 게임 폴더 크기)
  echo "game_kb=$(du -sk "$(game_dir)" 2>/dev/null | awk '{print $1 + 0}')"
  e="$(spwin_exe)"
  # 게임시작 중에 ‘실행기 보기’를 누르면 spwin이 그동안 숨기지 않게 표시 파일 경로를 넘겨요 (게임 시작은 느린 간격으로 계속 눌러요)
  start_follow "$log" "$t0" < <(SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" /start "${START_AT[@]}" "${DIALOG_OK_AT[@]}" 300 "$(winpath "$(game_dir)/Downloading")" 2>/dev/null)
  # spwin이 답을 못 하고 끝났거나(튕김) 그 답을 적을 자리가 없었어도, 게임이 떠 있으면 켜진 거예요
  if [ -z "$res" ] && game_up; then if [ -f "$GAMEWIN_FLAG" ] || gamewin_now; then res=ok; else res=nogamewin; fi; fi
  # 실행기가 받다 만 업데이트를 이어 받느라 게임을 켜지 않았으면 받는 중이라고 알려요
  case "$res" in nogame|nowindow) if launcher_downloading; then res=download; fi ;; esac
  # 기다리는 동안 메모리 지킴이가 게임을 껐으면 (창 없이 메모리가 한도를 넘었어요) 그렇게 알려요. 앱은 다시 시도하지 않고
  # 알림을 띄워요 (status의 mem_quit).
  if [ "$res" != ok ] && mem_quit_since "$((t0 / 1000))"; then res=memory; fi
  echo "play_result=${res:-none}"
  { echo "$(date '+%Y-%m-%d %H:%M:%S') from=$from window=$(secs_since "$tw" "$t0") click=$(secs_since "$tc" "$t0") game=$(secs_since "$tg" "$t0") gamewin=$(secs_since "$tgw" "$t0") clicks=$clicks dialogs=$dialogs result=${res:-none}" >> "$PLAY_TIMES"; } 2>/dev/null || missed "note how long the start took"
  case "$res" in
    ok)
      # 게임 창이 뜨고 조금 뒤에 숨긴 공식 실행기를 꺼요 (실행기는 쉬지 않고 CPU 코어 하나를 써요)
      nohup /bin/bash "$SELF" launcher-close-soon >/dev/null 2>&1 &
      return 0 ;;
    nogamewin) note "게임은 켜졌는데 창이 아직 안 보여요. 처음 켤 때는 더 걸릴 수 있어요."; return 0 ;;
    download) note "업데이트를 받는 중이에요. 다 받으면 게임시작을 다시 눌러 주세요."; return 0 ;;
    memory) note "게임 창이 뜨기 전에 메모리를 너무 많이 써서 게임을 껐어요."; return 0 ;;
    gameexit) die "게임이 켜졌다가 창이 뜨기 전에 꺼졌어요. ‘기록’에서 자세한 내용을 볼 수 있어요." ;;
    nowindow) die "공식 실행기 창이 뜨지 않았어요. ‘실행기 보기’로 실행기를 확인해 주세요." ;;
    *) die "게임이 켜지지 않았어요. ‘실행기 보기’로 실행기 화면을 확인해 주세요." ;;
  esac
}
