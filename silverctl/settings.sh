# shellcheck shell=bash
# settings: settings.conf: defaults, reading, checking a new value

# 값은 REPLY에 담아요: 프로그램도 하위 셸도 띄우지 않아요 (앱이 몇 초마다 부르는 status와 settings가 설정을 수십 번 읽어요)
setting_default() {
  case "$1" in
    engine) REPLY=d3dmetal ;; dx) REPLY=auto ;; dxmt_fps|fsr_fps) REPLY=off ;; refresh_hz) REPLY=0 ;; runtime_flavor) REPLY=standard ;; pad_icons) REPLY=game ;; metal_hud|retina|game_mode_force|auto_quit|power_preset|wine_log|web_gpu|vram_cap|raytracing|fsr_metalfx|arm64_apple|accounts|pad_sdl|rec_mode) REPLY=0 ;;
    left_cmd_ctrl|game_hangul|tpshell|launcher_bg|launcher_close|launcher_warm|mem_guard|rec_hud) REPLY=1 ;; rec_fps) REPLY=60 ;; record) REPLY=full ;; metalfx) REPLY="$METALFX_DEFAULT" ;; metal4) REPLY=0 ;; log_keep_days|log_max_gb|dl_limit) REPLY=0 ;; shader_warm) REPLY=ask ;; bg_fps) REPLY=30 ;; display_auto) REPLY=1 ;; *) REPLY="" ;;
  esac
}
# 한 판만 다른 값으로 켜기 (안전 모드): SILVER_OVERRIDE="이름=값 이름=값"에 있는 설정은 설정 파일 대신 그 값을 써요.
# 게임을 켜는 silverctl과 거기서 뜨는 감시꾼만 이 값을 물려받고, 설정 파일은 그대로예요.
setting_read() { # <이름>  값을 REPLY에 담아요. 찍으려면 setting
  local v
  REPLY=""
  if [ -n "${SILVER_OVERRIDE:-}" ]; then
    case " $SILVER_OVERRIDE " in *" $1="*) v=" $SILVER_OVERRIDE "; v="${v#* "$1"=}"; REPLY="${v%% *}"; return 0 ;; esac
  fi
  kv_read "$SETTINGS" "$1"   # 못 읽는 파일이면 기본값으로 가요
  [ -n "$REPLY" ] || setting_default "$1"
}
setting() { local REPLY; setting_read "$1"; echo "$REPLY"; }   # <이름>
settings_with() { { LC_ALL=C grep -av "^$1=" "$SETTINGS" || [ $? = 1 ]; } && printf '%s=%s\n' "$1" "$2"; }   # <이름> <값>  그 값으로 바꾼 설정 파일 내용
refuse() { printf '%s' "$1"; shift; if [ $# -gt 0 ]; then printf '\037%s' "$@"; fi; exit 0; }   # setting_keep 안에서만: 적지 않은 까닭을 찍고 하위 셸을 끝내요
setting_keep() {   # cmd_set의 k와 v를 확인하고 설정 파일에 적어요 (하위 셸에서만 불러요). Swift 판: core/SettingRules.swift
  case "$k" in
    engine) case "$v" in d3dmetal|dxmt) ;; *) refuse "engine은 d3dmetal 또는 dxmt" ;; esac ;;
    dx) case "$v" in auto|11|12) ;; *) refuse "dx는 auto, 11, 12" ;; esac ;;
    metal_hud|retina|left_cmd_ctrl|metalfx|game_hangul|game_mode_force|auto_quit|tpshell|launcher_bg|launcher_close|launcher_warm|power_preset|mem_guard|web_gpu|metal4|vram_cap|raytracing|fsr_metalfx|arm64_apple|accounts|pad_sdl|display_auto|rec_mode|rec_hud)
      case "$v" in 0|1) ;; *) refuse "%s는 0 또는 1" "$k" ;; esac ;;
    bg_fps) case "$v" in auto|0|15|20|30|45|60) ;; *) refuse "bg_fps는 auto, 0, 15, 20, 30, 45, 60" ;; esac ;;
    rec_fps) case "$v" in off|30|60|120) ;; *) refuse "rec_fps는 off, 30, 60, 120" ;; esac ;;
    extra_args) ;;
    env_vars) env_vars_check "$v" ;;
    dxmt_fps) case "$v" in off|auto|30|40|60|90|120) ;; *) refuse "dxmt_fps는 off, auto, 30, 40, 60, 90, 120" ;; esac ;;
    fsr_fps) case "$v" in off|30|40|60|90|120) ;; *) refuse "fsr_fps는 off, 30, 40, 60, 90, 120" ;; esac ;;
    refresh_hz) { [[ "$v" =~ ^[0-9]{1,9}$ ]] && { [ "$v" -eq 0 ] || { [ "$v" -ge 24 ] && [ "$v" -le 500 ]; }; }; } || refuse "refresh_hz는 0(자동) 또는 24~500" ;;
    proxy) [ -z "$v" ] || [[ "$v" =~ ^((https?|socks5h?)://)?[A-Za-z0-9.-]+:[0-9]{1,5}$ ]] || refuse "프록시는 주소:포트 꼴로 넣어 주세요 (예: 127.0.0.1:7890, socks5://127.0.0.1:1080)." ;;
    record) case "$v" in full|light) ;; *) refuse "record는 full 또는 light" ;; esac ;;
    wine_log) case "$v" in 0|1|2) ;; *) refuse "wine_log는 0, 1, 2" ;; esac ;;
    log_keep_days) case "$v" in 0|1|3|5|14) ;; *) refuse "log_keep_days는 0, 1, 3, 5, 14" ;; esac ;;
    log_max_gb) case "$v" in 0|1|2|5|10) ;; *) refuse "log_max_gb는 0, 1, 2, 5, 10" ;; esac ;;
    runtime_flavor) case "$v" in standard) ;; lite) lite_ready || refuse "저사양 Wine은 아직 준비 중이에요." ;;
      arm64) arm64_ready || refuse "arm64 Wine은 아직 준비 중이거나 이 macOS에서는 쓸 수 없어요." ;; *) refuse "runtime_flavor는 standard, lite, arm64" ;; esac ;;
    pad_icons) case "$v" in game|ps|xbox) ;; *) refuse "pad_icons는 game, ps, xbox" ;; esac ;;
    start_preset) case "$v" in ""|quiet|balanced|performance) ;; *) refuse "start_preset은 비우거나 quiet, balanced, performance" ;; esac ;;
    game_lang) [ -z "$v" ] || game_lang_index "$v" >/dev/null || refuse "모르는 언어 코드예요: %s" "$v" ;;
    shader_warm) case "$v" in off|ask|auto) ;; *) refuse "shader_warm은 off, ask, auto" ;; esac ;;
    dl_limit) case "$v" in 0|1|2|5|10|20|50) ;; *) refuse "dl_limit은 0, 1, 2, 5, 10, 20, 50 (MB/s)" ;; esac ;;
    dl_hours) [ -z "$v" ] || { [[ "$v" =~ ^([0-9]{1,2})-([0-9]{1,2})$ ]] && [ "$((10#${BASH_REMATCH[1]}))" -le 23 ] && [ "$((10#${BASH_REMATCH[2]}))" -le 23 ] \
      && [ "$((10#${BASH_REMATCH[1]}))" -ne "$((10#${BASH_REMATCH[2]}))" ]; } || refuse "dl_hours는 비우거나 시작-끝 시각(0~23, 예: 1-7)" ;;
    *) refuse "모르는 설정이에요: %s" "$k" ;;
  esac
  { mkdir -p "$APP_HOME" && touch "$SETTINGS"; } 2>/dev/null || refuse "설정 파일을 쓸 수 없어요: %s" "$SETTINGS"
  # 앱이 스위치마다 따로 부르니 여러 개가 겹칠 수 있어요: 잠금 폴더로 한 번에 하나씩 써요 (5초 넘게 잡혀 있으면 남은 잠금으로 보고 지워요)
  local i=0 round=0
  while ! mkdir "$SETTINGS.lock" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -ge 50 ]; then
      round=$((round + 1)); [ "$round" -lt 2 ] || refuse "설정 파일을 쓸 수 없어요: %s" "$SETTINGS"   # 폴더에 쓸 수 없거나 디스크가 가득 찼어요
      rmdir "$SETTINGS.lock" 2>/dev/null || true; i=0
    fi
    sleep 0.1
  done
  # 새 파일을 다 쓴 다음에만 바꿔 넣어요: 디스크가 가득 차서 반만 써진 파일이 설정을 통째로 지우지 않게 (grep 1은 남은 줄 없음)
  write_from "$SETTINGS" settings_with "$k" "$v" || { rmdir "$SETTINGS.lock" 2>/dev/null || true; refuse "설정 파일을 쓸 수 없어요: %s" "$SETTINGS"; }
  rmdir "$SETTINGS.lock" 2>/dev/null || true
}
cmd_set() { # <이름> <값>
  local k="${1:?설정 이름}" v="${2-}" r a=()
  v="${v//[$'\n\r\037']/ }"   # 설정 하나가 한 줄이에요: 붙여 넣은 값에 줄바꿈이 있으면 둘째 줄이 다른 설정을 바꿔요
  CORE_FACTS=""
  if core_on; then core_fact setting "$k"; core_fact value "$v"; core_flag lite_ready lite_ready; core_flag arm64_ready arm64_ready; fi
  r="$(core_answer set setting_keep)"   # 적었으면 빈칸, 아니면 까닭 (틀과 인자를 \037로 이은 것)
  if [ -n "$r" ]; then IFS=$'\037' read -ra a <<< "$r" || true; die "${a[@]}"; fi
  [ "$k" != engine ] || rm -f "${ENGINE_AUTO:?}"
  [ "$k" != dx ] || touch "$DX_CHOSEN"   # 0.3.27부터 고른 DirectX는 진짜로 게임에 적용돼요 (dx_apply)
  # 게임 모드 강제는 게임이 켜져 있으면 바로 바꿔요
  if [ "$k" = game_mode_force ]; then
    if [ "$v" = 0 ]; then game_mode_force_end; elif game_up; then game_mode_force_begin; fi
  fi
  # MetalFX, Metal 4, 그래픽 메모리 상한, tpshell, Metal HUD, 진단 기록과 엔진(MetalFX 값이 엔진에 따라요)은 게임이 공식 실행기에게서 물려받는 환경 값이고
  # Retina는 Wine 프로세스가 켜질 때만 읽는 값이라,
  # 실행기가 새로 켜져야 바뀌어요. 숨어서 쉬거나 미리 켜 둔 실행기는 바로 꺼요 (앱이 다시 미리 켜요). 게임 중, 게임을 켜는 중,
  # 받는 중이거나 창을 열어 둔 실행기는 표시만 해 두고 다음 게임시작 때 새로 켜요.
  case "$k" in
    launcher_warm) [ "$v" = 1 ] || cmd_launcher_quit --warm >/dev/null 2>&1 || true ;;
    game_lang) game_up || game_settings_apply game_lang ;;   # 게임 중이면 다음 게임시작 때 맞춰요
    pad_icons) game_up || game_settings_apply pad_icons ;;   # 게임 중이면 다음 게임시작 때 맞춰요
    web_gpu) game_up || game_settings_apply web_gpu ;;
    log_keep_days|log_max_gb) ( logs_prune ) >/dev/null 2>&1 || true ;;
    dl_limit|dl_hours) if launcher_up; then dl_govern_ensure; fi ;;   # 받는 중이면 바로 따르게 해요
    power_preset)   # 끄면 배터리 때문에 바꿔 둔 그래픽을 원래대로 돌려요 (게임 중이면 표시만 지워요)
      if [ "$v" = 0 ] && [ -f "$POWER_MARK" ]; then
        ( preset_restore "$(cat "$POWER_MARK")" ) >/dev/null 2>&1 || true
        rm -f "$POWER_MARK"
      fi ;;
    dx|metalfx|metal4|raytracing|vram_cap|fsr_metalfx|arm64_apple|tpshell|metal_hud|record|engine|wine_log|retina|env_vars|proxy|dxmt_fps|fsr_fps|refresh_hz|pad_sdl|bg_fps|rec_mode|rec_hud|rec_fps)
      # dx와 arm64_apple은 arm64 Wine에서만: 그때 MetalFX(nvext) 값이 dx를 따라가고, 게임은 그걸 공식 실행기한테서 물려받아요
      if [[ "$k" = dx || "$k" = arm64_apple ]] && ! runtime_arm64; then :; else
      rm -f "$LAUNCHER_STALE"
      if launcher_up; then
        if launcher_in_use; then touch "$LAUNCHER_STALE"; else cmd_launcher_quit >/dev/null 2>&1 || true; fi
      fi; fi ;;
  esac
  echo "$k=$v"
}
# 직접 넣는 환경 변수 (설정 env_vars, 고급 탭): "이름=값 이름=값" (값에 띄어쓰기는 못 써요). Wine과 그 안의 모든 프로그램
# (공식 실행기, 게임)이 받고, 런처가 넣는 값보다 나중에 들어가서 같은 이름이면 이 값이 이겨요. Wine이 제 파일을 찾는 데 쓰는
# 이름과 다른 라이브러리를 끼워 넣는 이름(DYLD_*, LD_*)은 막아요: 잘못 넣으면 Wine이 아예 안 켜지거나 엉뚱한 코드가 게임에 들어가요.
ENV_BLOCKED='^(DYLD_.*|LD_.*|WINEPREFIX|WINESERVER|WINELOADER|WINEDLLPATH|WINEARCH|PATH|HOME|TMPDIR|USER|SHELL|SILVER_HOME)$'
env_vars_check() { # <값>  틀리면 refuse
  local t n a=()
  read -ra a <<< "$1"   # 글자 그대로 나눠요 (*나 ?를 파일 이름으로 펼치지 않아요)
  for t in ${a[@]+"${a[@]}"}; do
    [[ "$t" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || refuse "환경 변수는 이름=값 꼴로 띄어 써 주세요: %s" "$t"
    n="${BASH_REMATCH[1]}"
    [[ "$n" =~ $ENV_BLOCKED ]] && refuse "이 이름은 런처가 직접 맞춰서 바꿀 수 없어요: %s" "$n"
  done
  return 0
}
env_vars_list() { # 설정 env_vars를 한 줄에 하나씩 (확인을 거친 것만)
  local t a=()
  read -ra a <<< "$(setting env_vars)"
  for t in ${a[@]+"${a[@]}"}; do
    [[ "$t" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    [[ "${BASH_REMATCH[1]}" =~ $ENV_BLOCKED ]] || printf '%s\n' "$t"
  done
  return 0
}
cmd_settings() {
  CORE_FACTS=""
  core_fact game_mode_tool "$([ -n "$(gamepolicyctl_bin)" ] && echo 1 || echo 0)"   # 설정이 아니라 알림: 게임 모드를 강제로 켜는 도구(Xcode의 gamepolicyctl)가 있는지
  core_answer settings settings_lines
}
settings_lines() {   # Swift 판: core/Settings.swift
  local k
  for k in engine metalfx metal4 raytracing vram_cap fsr_metalfx dx metal_hud record retina left_cmd_ctrl extra_args env_vars game_hangul game_mode_force auto_quit tpshell launcher_bg launcher_close launcher_warm power_preset runtime_flavor game_lang log_keep_days log_max_gb mem_guard wine_log pad_icons web_gpu start_preset accounts proxy dxmt_fps fsr_fps refresh_hz pad_sdl shader_warm dl_limit dl_hours bg_fps display_auto rec_mode rec_hud rec_fps arm64_apple; do
    setting_read "$k"; echo "$k=$REPLY"
  done
  echo "game_mode_tool=${CORE_FACTS##*=}"
}
