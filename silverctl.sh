#!/bin/bash
# silverctl: Wine + D3DMetal(또는 DXMT)로 실버 팰리스(PC판)를 Apple Silicon 맥에서 돌리는 런처의 핵심 스크립트.
# 비공식 실험 프로젝트예요. Elementa Games, Epic Games, Apple, CodeWeavers와 관련이 없어요.
#
#   ./silverctl.sh setup                 Wine 런타임 + Windows 환경을 준비해요 (처음 한 번)
#   ./silverctl.sh gptk-import [dmg]     Apple GPTK(Evaluation environment for Windows games)에서 D3DMetal을 가져와요
#   ./silverctl.sh engine [d3dmetal|dxmt]  그래픽 엔진 보기 / 바꾸기 (UE5 DX12 게임은 d3dmetal)
#   ./silverctl.sh install-runtime [--from <tar.xz>]   Wine을 실버 와인 최신판으로 그 자리에서 바꿔요 (Wine은 하나만 둬요,
#                                        --from: 직접 빌드한 꾸러미. 그런 Wine은 런처가 알아서 바꾸지 않아요)
#   ./silverctl.sh get-game [--force]    다운로드 단추: 공식 실행기가 없으면 공식 설치 파일을 받아 설치하고, 이어서 게임을 받아요
#                                        (게임을 처음 받기 전에 남은 공간을 봐요. --force: 모자라도 받아요)
#   ./silverctl.sh get-installer         공식 사이트의 PC 설치 파일만 받아요 (https, elementagames.com, 크기, .exe 머리 확인)
#   ./silverctl.sh install [설치파일.exe]  설치 프로그램을 Wine에서 돌려요 (없으면 다운로드 폴더에서 찾아요)
#   ./silverctl.sh set-exe <game|launcher> <파일>   실행할 .exe를 직접 정해요
#   ./silverctl.sh link-game <폴더>      다른 곳(윈도우 PC, 외장 SSD)에 받아 둔 게임 폴더를 가져와요 (APFS면 복제)
#   ./silverctl.sh probe [폴더]          게임 폴더를 검사해요: 엔진, DX11/DX12, 안티치트, 실행 파일
#   ./silverctl.sh play [--official|--launcher|--direct]   게임을 켜요 (기본: 숨긴 공식 실행기가 켜요. 게임 창이 뜰 때까지
#                                        단계를 보여 주고, 걸린 시간은 logs/play-times.log에 남겨요)
#   ./silverctl.sh launcher-warm [<앱 pid>]   게임시작을 빠르게: 공식 실행기를 숨긴 채 미리 켜 두고, 업데이트 확인이 끝나면
#                                        멈춰 둬요 (CPU를 쓰지 않아요). 그 앱이 꺼지면 실행기도 꺼요
#   ./silverctl.sh check-update --app <앱> | self-update --app <앱> [--wait-pid <pid>]   런처 업데이트 (GitHub 릴리스)
#   ./silverctl.sh self-rollback --check | --app <앱> [--wait-pid <pid>]   업데이트 전 런처로 되돌려요
#   ./silverctl.sh playtime              플레이 시간 (모두, 오늘, 최근 7일)
#   ./silverctl.sh report [--app <앱>]   문제 보고서(영어, 개인 정보 가림)를 logs/report-*.txt로 만들어요
#   ./silverctl.sh cleanup [--apply logs,runtime,temp,crashes,update]   지워도 되는 파일 보기 / 지우기
#   ./silverctl.sh logs-prune            로그와 보고서 자동 삭제 (log_keep_days일, log_max_gb GB 넘으면 오래된 것부터)
#   ./silverctl.sh uninstall --keep-game|--all   런처 데이터 지우기 (게임은 두거나 함께)
#   ./silverctl.sh home-info | move-home <폴더>|--internal   데이터 폴더(게임 포함)를 다른 디스크로 옮기거나 되돌려요
#   ./silverctl.sh game-update [--show] [--force]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요 (끝나면 실행기를 꺼요)
#   ./silverctl.sh download-status | launcher-window <show|hide|list> | launcher-quit [--warm]
#   ./silverctl.sh preset <quiet|balanced|performance>   게임 그래픽 프리셋 (프레임 제한과 품질 단계만, 게임이 꺼져 있을 때)
#   ./silverctl.sh config-backup [이름] | config-backups | config-restore <id>   게임 설정 파일 백업과 되돌리기
#   ./silverctl.sh repair                고치기: 남은 Wine 프로세스를 끄고, Wine·Windows 환경 설정·그래픽 파일을 다시 맞춰요
#                                        (게임 파일은 건드리지 않아요)
#   ./silverctl.sh stop | status | logs | settings | set <이름> <값> | wine-terminal | winecfg | open-c | open-game
#
# 앱이 읽는 출력: 'key=value' 상태 줄, '==> 단계' 줄, 'progress=<0~100> <설명>' 진행률 줄
#
# 설정: engine(d3dmetal/dxmt) metalfx(0/1, D3DMetal의 MetalFX로 DLSS) dx(auto/11/12) metal_hud(0/1) retina(0/1) left_cmd_ctrl(0/1) extra_args(게임에 넘길 인자)
#       game_hangul(0/1, 게임 안 한글 입력) game_mode_force(0/1, Xcode 필요) auto_quit(0/1, 멈춘 게임 자동 종료) tpshell(0/1, 실버 와인)
#       launcher_close(0/1, 게임 창이 뜨면 숨긴 공식 실행기를 꺼요) launcher_bg(0/1, 끄지 않을 때 백그라운드 우선순위로)
#       launcher_warm(0/1, 런처 앱을 열면 공식 실행기를 숨긴 채 미리 켜 둬요)
#       power_preset(0/1, 배터리로 게임을 켜면 그래픽을 ‘조용히’로, 전원을 꽂고 켜면 원래대로)
#       runtime_flavor(standard/lite, 기본 실버 와인 또는 저사양 판. 바꾸면 install-runtime으로 그 자리에서 바꿔요)
set -euo pipefail

APP_HOME="${SILVER_HOME:-$HOME/Library/Application Support/Silver Palace Launcher}"
WINE_DIR="$APP_HOME/wine"
PREFIX="$APP_HOME/prefix"
DRIVE_C="$PREFIX/drive_c"
LOG_DIR="$APP_HOME/logs"
CACHE_DIR="$APP_HOME/cache"
SETTINGS="$APP_HOME/settings.conf"
GAME_ROOT="$DRIVE_C/Games/SilverPalace"      # link-game으로 가져온 게임이 놓이는 자리
ENGINE_DIR="$APP_HOME/engines"               # d3dmetal / ace 파일 묶음
RUNTIMES_DIR="$APP_HOME/runtimes"            # 예전 판이 여러 Wine을 쉬게 두던 곳. 이제는 정리(cleanup runtime)로만 지워요
# D3DMetal을 넣을 때 떠 두는 원래 그래픽 파일은 런타임 폴더 안에 둬요. 런타임을 바꾸면 백업도 함께 바뀌어요.
GFX_BK="$WINE_DIR/.silver/dxmt-backup"

# 기본 런타임: 실버 팰리스용으로 빌드한 실버 와인 (맥에서 runtime/build-wine.sh로 빌드하고 runtime/release-wine-mac.sh가
# 이 저장소 릴리스에 올려요).
# ACE 패치가 처음부터 들어 있어요 (wine/.silver-wine에 ace=builtin).
RUNTIME_TAG="wine-sp7"
RUNTIME_NAME="silver-wine-cx26.3.0-dxmt0.80-sp7"
RUNTIME_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
RUNTIME_SHA256="15a37a0086fe82843e8ec50919fbd53bfe8f2d7ad735880b88443358e87aa6eb"
RUNTIME_MB=295   # 받는 크기 (안내 글용)
# 저사양 런타임: 같은 실버 와인에서 덜 쓰는 부분을 덜어 낸 가벼운 판 (설정 runtime_flavor=lite). 체크섬이 비어 있으면
# 아직 없는 거예요. 고르면 Wine 하나를 그 자리에서 바꿔 끼우고, 받은 압축 파일은 cache/에 남아 다시 바꿀 때 써요.
LITE_TAG="wine-sp7-lite"
LITE_NAME="silver-wine-cx26.3.0-dxmt0.80-sp7-lite"
LITE_SHA256="aa78d30df19731eb3af7afa6a26ea39b0f671a9c6dae4c9b45bb5aaea0535448"
LITE_MB=56
# MetalFX: D3DMetal이 게임에 DLSS를 내놓고 Apple의 MetalFX 업스케일러로 돌려요 (D3DM_ENABLE_METALFX=1). 기본값은 여기 하나예요.
METALFX_DEFAULT=1
# 공식 PC 설치 파일: 공식 사이트(silverpalace.elementagames.com)의 PC 다운로드 단추와 같은 공개 주소예요. 늘 최신 설치
# 파일로 넘겨줘요. 체크섬을 따로 내지 않아서, 받을 때 https, elementagames.com 주소, 크기, Windows 실행 파일 머리를 확인해요.
INSTALLER_URL="https://hestore.elementagames.com/api/he/download?appId=sdk_launchen_prod&source=KHNpZ21vYnx8KQ&platform=global_prod"
INSTALLER_DIR="$CACHE_DIR/installer"
# 공식 PC 요구 사양의 저장 공간: 115GB (Windows식 표기라 115GiB로 봐요). 받은 조각 압축과 푼 게임 파일이 잠시 함께
# 놓여서 게임 크기보다 커요. 게임을 처음 받기 전에만 남은 공간을 이것과 견줘요 (앱의 알림 글에도 115GiB가 적혀 있어요).
GAME_SPACE_GIB=115

# D3DMetal로 바꿀 때 갈아 끼우는 Wine 쪽 파일 (GPTK redist의 배치와 같아요)
GFX_DLLS="d3d9 d3d10 d3d10_1 d3d10core d3d11 d3d12 d3d12core dxgi atidxx64 nvapi64 nvngx winemetal"

# 메시지: say/warn/die/progress의 첫 인자는 고정된 틀이고, 틀의 %s 자리에 나머지 인자가 들어가요 (글자 %는 %%).
# 앱이 부를 때(SILVER_UI=1)는 틀과 인자를 따로 넘겨요: "@틀<US>인자<US>인자" (US = 0x1f). 앱은 틀을 키로
# app/Localization/<언어>.lproj에서 번역을 찾아 인자를 끼워 보여 줘요. 터미널에서는 한국어 그대로 찍어요.
fmt() {
  local t="${1-}" a; shift || true
  if [ "${SILVER_UI:-0}" = 1 ]; then
    printf '@%s' "$t"; for a in "$@"; do printf '\037%s' "$a"; done
  else
    # shellcheck disable=SC2059  # 틀은 이 파일에 적힌 글자예요
    printf "$t" "$@"
  fi
}
say()  { printf '\n==> %s\n' "$(fmt "$@")"; }
warn() { printf '주의: %s\n' "$(fmt "$@")" >&2; }
die()  { printf '오류: %s\n' "$(fmt "$@")" >&2; exit 1; }
sha_of() { shasum -a 256 "$1" | awk '{print $1}'; }
progress() { local n="$1"; shift; printf 'progress=%s %s\n' "$n" "$(fmt "$@")"; }   # 앱의 진행 막대용
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000' 2>/dev/null || echo "$(date +%s)000"; }   # 시간 재기용 (밀리초)

# 받으면서 진행률을 찍어요: download <url> <저장할 곳> <설명>
# curl -D로 남긴 응답 머리에서 마지막 2xx 응답의 Content-Length (넘겨받은 302 응답의 값은 치지 않아요). 모르면 0.
hdr_length() { awk '/^HTTP\// {c = $2; v = 0} tolower($1) == "content-length:" {v = $2} END {gsub("\r", "", v); print (c ~ /^2/) ? v + 0 : 0}' "$1" 2>/dev/null || echo 0; }
# 크기는 받는 요청의 응답 머리(-D)에서 읽어요. GitHub 파일 서버는 크기만 묻는 요청(HEAD)에 401로 답해서,
# 따로 물으면 진행률이 0에서 안 움직였어요.
download() {
  local url="$1" out="$2" label="$3" hdr total=0 pid sz last=-1 pct rc=0
  hdr="$(mktemp "${TMPDIR:-/tmp}/silver-dl.XXXXXX")"
  curl -fsL --proto '=https' --proto-redir '=https' --retry 3 -A "Mozilla/5.0" -D "$hdr" -o "$out" "$url" & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 1
    [ "$total" -gt 0 ] || total="$(hdr_length "$hdr")"
    if [ "$total" -gt 0 ] && [ -f "$out" ]; then
      sz="$(stat -f%z "$out" 2>/dev/null || echo 0)"; pct=$((sz * 100 / total))
      [ "$pct" != "$last" ] && { progress "$pct" "%s (%s/%sMB)" "$label" "$((sz / 1048576))" "$((total / 1048576))"; last=$pct; }
    fi
  done
  wait "$pid" || rc=$?
  rm -f "$hdr"
  return $rc
}

# ---------- 설정 ----------
setting_default() {
  case "$1" in
    engine) echo d3dmetal ;; dx) echo auto ;; runtime_flavor) echo standard ;; metal_hud|retina|game_mode_force|auto_quit|power_preset) echo 0 ;;
    left_cmd_ctrl|game_hangul|tpshell|launcher_bg|launcher_close|launcher_warm) echo 1 ;; metalfx) echo "$METALFX_DEFAULT" ;; log_keep_days|log_max_gb) echo 0 ;; extra_args) echo "" ;; *) echo "" ;;
  esac
}
setting() { # <이름>
  local v=""
  [ -f "$SETTINGS" ] && v="$(awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/, ""); print; exit}' "$SETTINGS")"
  if [ -n "$v" ]; then echo "$v"; else setting_default "$1"; fi
}
cmd_set() { # <이름> <값>
  local k="${1:?설정 이름}" v="${2-}"
  case "$k" in
    engine) case "$v" in d3dmetal|dxmt) ;; *) die "engine은 d3dmetal 또는 dxmt" ;; esac ;;
    dx) case "$v" in auto|11|12) ;; *) die "dx는 auto, 11, 12" ;; esac ;;
    metal_hud|retina|left_cmd_ctrl|metalfx|game_hangul|game_mode_force|auto_quit|tpshell|launcher_bg|launcher_close|launcher_warm|power_preset)
      case "$v" in 0|1) ;; *) die "%s는 0 또는 1" "$k" ;; esac ;;
    extra_args) ;;
    log_keep_days) case "$v" in 0|1|3|5|14) ;; *) die "log_keep_days는 0, 1, 3, 5, 14" ;; esac ;;
    log_max_gb) case "$v" in 0|1|2|5|10) ;; *) die "log_max_gb는 0, 1, 2, 5, 10" ;; esac ;;
    runtime_flavor) case "$v" in standard) ;; lite) lite_ready || die "저사양 Wine은 아직 준비 중이에요." ;; *) die "runtime_flavor는 standard 또는 lite" ;; esac ;;
    game_lang) [ -z "$v" ] || game_lang_index "$v" >/dev/null || die "모르는 언어 코드예요: %s" "$v" ;;
    *) die "모르는 설정이에요: %s" "$k" ;;
  esac
  mkdir -p "$APP_HOME"; touch "$SETTINGS"
  grep -v "^$k=" "$SETTINGS" > "$SETTINGS.tmp" || true
  printf '%s=%s\n' "$k" "$v" >> "$SETTINGS.tmp"; mv "$SETTINGS.tmp" "$SETTINGS"
  # 게임 모드 강제는 게임이 켜져 있으면 바로 바꿔요
  if [ "$k" = game_mode_force ]; then
    if [ "$v" = 0 ]; then game_mode_force_end; elif game_up; then game_mode_force_begin; fi
  fi
  # MetalFX, tpshell, Metal HUD와 엔진(MetalFX 값이 엔진에 따라요)은 게임이 공식 실행기에게서 물려받는 환경 값이라,
  # 실행기가 새로 켜져야 바뀌어요. 숨어서 쉬거나 미리 켜 둔 실행기는 바로 꺼요 (앱이 다시 미리 켜요). 게임 중, 게임을 켜는 중,
  # 받는 중이거나 창을 열어 둔 실행기는 표시만 해 두고 다음 게임시작 때 새로 켜요.
  case "$k" in
    launcher_warm) [ "$v" = 1 ] || cmd_launcher_quit --warm >/dev/null 2>&1 || true ;;
    game_lang) game_up || ( game_lang_apply ) 2>/dev/null || true ;;   # 게임 중이면 다음 게임시작 때 맞춰요
    log_keep_days|log_max_gb) ( logs_prune ) >/dev/null 2>&1 || true ;;
    power_preset)   # 끄면 배터리 때문에 바꿔 둔 그래픽을 원래대로 돌려요 (게임 중이면 표시만 지워요)
      if [ "$v" = 0 ] && [ -f "$POWER_MARK" ]; then
        ( preset_restore "$(cat "$POWER_MARK")" ) >/dev/null 2>&1 || true
        rm -f "$POWER_MARK"
      fi ;;
    metalfx|tpshell|metal_hud|engine)
      rm -f "$LAUNCHER_STALE"
      if launcher_up; then
        if launcher_in_use; then touch "$LAUNCHER_STALE"; else cmd_launcher_quit >/dev/null 2>&1 || true; fi
      fi ;;
  esac
  echo "$k=$v"
}
cmd_settings() {
  local k
  for k in engine metalfx dx metal_hud retina left_cmd_ctrl extra_args game_hangul game_mode_force auto_quit tpshell launcher_bg launcher_close launcher_warm power_preset runtime_flavor game_lang log_keep_days log_max_gb; do
    echo "$k=$(setting "$k")"
  done
  # 설정이 아니라 알림: 게임 모드를 강제로 켜는 도구(Xcode의 gamepolicyctl)가 있는지
  echo "game_mode_tool=$([ -n "$(gamepolicyctl_bin)" ] && echo 1 || echo 0)"
}

# ---------- Wine ----------
wine_env() {
  local hud=0 extra=(); [ "$(setting metal_hud)" = 1 ] && hud=1
  # 실버 와인의 tpshell 우회(텐센트 보호 모듈): 설정 값을 늘 그대로 넘겨요 (1 켬, 0 끔). 값이 없을 때 sp1은 켜고
  # sp2부터는 꺼서, 꼭 적어 보내야 어느 판에서나 똑같이 움직여요. 다른 런타임은 이 값을 무시해요.
  if [ "$(setting tpshell)" = 1 ]; then extra+=(WINE_SILVER_TPSHELL=1); else extra+=(WINE_SILVER_TPSHELL=0); fi
  # MetalFX: D3DMetal일 때만 넘기고, 끄면 아무것도 넘기지 않아요
  if [ "$(setting metalfx)" = 1 ] && [ "$(engine_current)" = d3dmetal ]; then extra+=(D3DM_ENABLE_METALFX=1); fi
  # ROSETTA_ADVERTISE_AVX=1: Rosetta can run AVX/AVX2 but hides them (and OSXSAVE/XCR0) from CPUID by default.
  # The game's network plugin uses libsodium AES-256-GCM, which needs AVX; without it the client refuses to
  # connect ("AES-256-GCM is unavailable") and Start on the title screen does nothing.
  env WINEPREFIX="$PREFIX" WINEDEBUG="${WINEDEBUG:--all}" WINEMSYNC=1 WINEESYNC=1 \
    ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}" \
    MTL_HUD_ENABLED="$hud" DXMT_LOG_PATH="$LOG_DIR" \
    DYLD_FALLBACK_LIBRARY_PATH="$WINE_DIR/lib:$WINE_DIR/lib/external:/usr/lib" \
    DYLD_FALLBACK_FRAMEWORK_PATH="$WINE_DIR/lib/external" ${extra[@]+"${extra[@]}"} "$@"
}
w() { wine_env "$WINE_DIR/bin/wine" "$@"; }
wserver() { wine_env "$WINE_DIR/bin/wineserver" "$@"; }
reg_add() { w reg add "$@" /f >/dev/null 2>&1 || die "레지스트리 설정 실패: %s" "$*"; }
need_wine()   { [ -x "$WINE_DIR/bin/wine" ] || die "Wine이 없어요. 먼저 ./silverctl.sh setup"; }
need_prefix() { need_wine; [ -d "$DRIVE_C" ] || die "Windows 환경이 없어요. 먼저 ./silverctl.sh setup"; }

check_mac() {
  [ "$(uname -m)" = arm64 ] || die "Apple Silicon 맥(M1 이상)에서만 돼요."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "macOS 14 Sonoma 이상이 필요해요."
  if ! /usr/bin/pgrep -q oahd && ! arch -x86_64 /usr/bin/true 2>/dev/null; then
    die "Rosetta 2가 없어요. 터미널에서: softwareupdate --install-rosetta --agree-to-license"
  fi
}

cmd_install_runtime() { # [--from <tar.xz>]   Wine을 실버 와인 최신판으로 바꿔요 (--from: 직접 빌드한 꾸러미)
  local from="" tmp name="$RUNTIME_NAME" cached="$CACHE_DIR/$RUNTIME_NAME.tar.xz"
  if [ "${1:-}" = --from ]; then from="${2:-}"; [ -f "$from" ] || die "런타임 파일이 없어요: %s" "$from"; fi
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요."
  mkdir -p "$APP_HOME" "$CACHE_DIR"
  # 새 런타임은 데이터 폴더 안에서 풀어요. 데이터 폴더를 외장 디스크로 옮겼어도 마지막에 한 번에 바꿔 끼울 수 있어요.
  rm -rf "$APP_HOME"/.runtime-new.*
  tmp="$(mktemp -d "$APP_HOME/.runtime-new.XXXXXX")"
  if [ -n "$from" ]; then
    cp "$from" "$tmp/rt.tar.xz"
  elif [ -f "$cached" ] && [ "$(sha_of "$cached")" = "$RUNTIME_SHA256" ]; then
    echo "받아 둔 런타임을 써요."; cp -c "$cached" "$tmp/rt.tar.xz" 2>/dev/null || cp "$cached" "$tmp/rt.tar.xz"
  else
    runtime_sha_ready || { rm -rf "$tmp"; die "이 런처 판에는 Wine 런타임 체크섬이 아직 없어서 받을 수 없어요."; }
    say "Wine 런타임 받기 (약 %sMB)" "$RUNTIME_MB"
    download "$RUNTIME_URL" "$tmp/rt.tar.xz" "Wine 런타임" || { rm -rf "$tmp"; die "런타임을 받지 못했어요."; }
    [ "$(sha_of "$tmp/rt.tar.xz")" = "$RUNTIME_SHA256" ] || { rm -rf "$tmp"; die "런타임 체크섬이 맞지 않아요."; }
    cp "$tmp/rt.tar.xz" "$cached"
  fi
  say "Wine 런타임 풀기"
  mkdir -p "$tmp/x"
  tar -xJf "$tmp/rt.tar.xz" -C "$tmp/x" || { rm -rf "$tmp"; die "압축을 풀지 못했어요."; }
  [ -x "$tmp/x/wine/bin/wine" ] || { rm -rf "$tmp"; die "런타임 압축 안에 Wine이 없어요."; }
  xattr -dr com.apple.quarantine "$tmp/x/wine" 2>/dev/null || true
  if [ -n "$from" ]; then   # 직접 빌드한 꾸러미: 꾸러미 자기 이름(.silver-wine의 name=)을 쓰고, 런처가 알아서 바꾸지 않아요
    name="$(awk -F= '$1=="name" {print $2; exit}' "$tmp/x/wine/.silver-wine" 2>/dev/null || true)"
    [ -n "$name" ] || name="$(basename "${from%.tar.*}")"
    basename "$from" > "$tmp/x/wine/.silver-custom"
  fi
  echo "$name" > "$tmp/x/wine/.silver-runtime"
  echo dxmt > "$tmp/x/wine/.silver-engine"
  runtime_swap "$tmp/x/wine"
  rm -rf "$tmp"
  runtime_activated
}

# ---------- Wine 런타임 ----------
# Wine은 언제나 $WINE_DIR 하나예요. 새 판이 나오면 그 자리에서 바꾸고, 예전 것은 남기지 않아요.
runtime_active() { cat "$WINE_DIR/.silver-runtime" 2>/dev/null || true; }
runtime_migrate() { # 예전 판은 그래픽 백업을 engines/ 아래에 뒀어요
  [ -x "$WINE_DIR/bin/wine" ] || return 0
  if [ -d "$ENGINE_DIR/dxmt-backup" ] && [ ! -d "$GFX_BK" ]; then mkdir -p "$WINE_DIR/.silver"; mv "$ENGINE_DIR/dxmt-backup" "$GFX_BK"; fi
  return 0
}
runtime_swap() { # <새 wine 폴더>  쓰던 Wine을 새 것으로 바꿔 끼워요
  local new="$1" old="$APP_HOME/.runtime-old"
  rm -rf "$old"
  if [ -d "$WINE_DIR" ]; then
    { [ -x "$WINE_DIR/bin/wineserver" ] && wserver -k 2>/dev/null; } || true
    mv "$WINE_DIR" "$old" || die "Wine을 바꾸지 못했어요."
  fi
  if ! mv "$new" "$WINE_DIR"; then
    [ -d "$old" ] && mv "$old" "$WINE_DIR"
    die "Wine을 바꾸지 못했어요."
  fi
  rm -rf "$old"
}
runtime_activated() {
  echo "Wine: $(runtime_active) ($(w --version 2>/dev/null || echo '버전 확인 실패'))"
  # 새 런타임은 DXMT 그대로예요. D3DMetal을 쓰는 설정이면 바로 다시 넣어요 (그때 Windows 환경도 맞춰요).
  if [ "$(setting engine)" = d3dmetal ] && [ -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then
    say "Windows 환경을 새 Wine에 맞추기"; engine_apply d3dmetal
  elif [ -d "$DRIVE_C" ]; then
    say "Windows 환경을 새 Wine에 맞추기"; w wineboot -u >/dev/null 2>&1 || true
  fi
  if [ -d "$DRIVE_C" ]; then wserver -w 2>/dev/null || true; fi
  return 0
}
runtime_sha_ready() { [[ "$RUNTIME_SHA256" =~ ^[0-9a-f]{64}$ ]]; }
runtime_custom() { [ -f "$WINE_DIR/.silver-custom" ]; }   # install-runtime --from 으로 깐 Wine
# 새 실버 와인으로 바꿀 차례인지: 깔린 Wine이 이 판의 기본 런타임이 아니고, 직접 깐 Wine도 아닐 때
runtime_outdated() { [ -x "$WINE_DIR/bin/wine" ] && runtime_sha_ready && ! runtime_custom && [ "$(runtime_active)" != "$RUNTIME_NAME" ]; }
# 실버 와인은 ACE 패치가 처음부터 들어 있어요: 폴더 맨 위 .silver-wine에 ace=builtin (한 줄에 key=value 하나,
# 모르는 key는 무시해요)
runtime_kv() { awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/, ""); print; exit}' "$WINE_DIR/.silver-wine" 2>/dev/null || true; }
ace_builtin() { [ "$(runtime_kv ace)" = builtin ]; }

cmd_init_prefix() {
  need_wine; mkdir -p "$LOG_DIR"
  if [ ! -d "$DRIVE_C" ]; then
    say "Windows 환경 만들기 (1~2분)"
    WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -i >"$LOG_DIR/wineboot.log" 2>&1 || true
    wserver -w || true
  fi
  [ -d "$DRIVE_C" ] || die "Windows 환경을 만들지 못했어요. 로그: %s/wineboot.log" "$LOG_DIR"
  reg_add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win10
  apply_settings
  mkdir -p "$GAME_ROOT"
  echo "Windows 환경: $PREFIX"
}

# 레지스트리 값 하나를 써요. 바뀐 때만 써요 (reg는 Wine을 띄우느라 한 번에 1~2초 걸려요).
# 마지막으로 쓴 값은 Windows 환경 안에 적어 둬서, 환경을 새로 만들면 다시 써요.
APPLIED="$PREFIX/.silver-applied"
reg_set() { # <키> <이름> <y|n 같은 문자열 값>
  local id="$1\\$2"
  grep -qxF "$id=$3" "$APPLIED" 2>/dev/null && return 0
  reg_add "$1" /v "$2" /t REG_SZ /d "$3"
  { grep -vF "$id=" "$APPLIED" 2>/dev/null || true; printf '%s=%s\n' "$id" "$3"; } > "$APPLIED.tmp" && mv "$APPLIED.tmp" "$APPLIED"
}
yn() { [ "$(setting "$1")" = 1 ] && echo y || echo n; }
apply_settings() {
  local exe
  reg_set 'HKCU\Software\Wine\Mac Driver' RetinaMode "$(yn retina)"
  reg_set 'HKCU\Software\Wine\Mac Driver' LeftCommandIsCtrl "$(yn left_cmd_ctrl)"
  # 게임 안 한글 입력: 게임이 자기 창의 IME를 꺼 두면 맥 한글 입력기가 조합을 못 해서 자모가 풀려 나와요.
  # 런타임의 ImeFallback(아주르 런처 패치, 실버 와인에도 있어요)이 그 창의 키를 먼저 입력기에 보내 완성된 글자로 넘겨요.
  for exe in SilverPalaceClient-Win64-Shipping.exe SilverPalaceClient.exe; do
    reg_set "HKCU\\Software\\Wine\\AppDefaults\\$exe\\Mac Driver" ImeFallback "$(yn game_hangul)"
  done
}

# ---------- 그래픽 엔진 ----------
# dxmt: 런타임 기본(D3D11만). d3dmetal: Apple GPTK의 D3DMetal(D3D11 + D3D12). UE5 게임은 대부분 DX12가 기본이라 d3dmetal이 필요해요.
gptk_find() {
  local c
  # 다운로드 폴더는 보지 않아요 (macOS가 런처를 새로 받을 때마다 폴더 접근 권한을 다시 물어요). 디스크 이미지는 사용자가 골라요.
  for c in /Volumes/Evaluation\ environment\ for\ Windows\ games*; do
    [ -e "$c" ] && { echo "$c"; return; }
  done
}
cmd_gptk_import() { # [dmg | 볼륨 | 폴더]
  local src="${1:-$(gptk_find)}" mnt="" lib="" d fw ver out
  [ -n "$src" ] && [ -e "$src" ] || die "GPTK를 찾지 못했어요. developer.apple.com에서 'Evaluation environment for Windows games'를 받아 주세요 (Apple 계정 필요, 재배포 불가라 직접 받아야 해요)."
  if [ -f "$src" ]; then
    mnt="$(mktemp -d)"
    hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$src" >/dev/null || die "디스크 이미지를 열지 못했어요."
    src="$mnt"
  fi
  for d in "$src/redist/lib" "$src/lib" "$src"; do [ -d "$d/external/D3DMetal.framework" ] && { lib="$d"; break; }; done
  if [ -z "$lib" ]; then [ -n "$mnt" ] && hdiutil detach "$mnt" >/dev/null; die "D3DMetal.framework가 없어요."; fi
  fw="$lib/external/D3DMetal.framework"
  if ! codesign -v -R="anchor apple" "$fw" >/dev/null 2>&1; then
    [ -n "$mnt" ] && hdiutil detach "$mnt" >/dev/null; die "Apple이 서명한 D3DMetal이 아니에요."
  fi
  ver="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$fw/Versions/A/Resources/Info.plist" 2>/dev/null || echo '?')"
  out="$ENGINE_DIR/d3dmetal"; rm -rf "$out"; mkdir -p "$out/external" "$out/x86_64-windows" "$out/x86_64-unix"
  ditto "$fw" "$out/external/D3DMetal.framework"
  cp "$lib/external/libd3dshared.dylib" "$out/external/"
  for d in x86_64-windows x86_64-unix; do
    for f in "$lib/wine/$d"/*; do [ -e "$f" ] || [ -L "$f" ] || continue; n="$(basename "$f")"; cp -P "$f" "$out/$d/${n/nvngx-on-metalfx/nvngx}"; done
  done
  echo "$ver" > "$out/VERSION"
  [ -n "$mnt" ] && hdiutil detach "$mnt" >/dev/null
  echo "D3DMetal $ver 를 가져왔어요. 지금 엔진: $(engine_current) → ./silverctl.sh engine d3dmetal"
}
engine_current() { cat "$WINE_DIR/.silver-engine" 2>/dev/null || echo none; }
gfx_files() { # <wine lib/wine 폴더> 안의 바꿀 파일 목록 (상대 경로)
  local base="$1" n d
  for d in x86_64-windows x86_64-unix; do
    for n in $GFX_DLLS; do
      for f in "$base/$d/$n.dll" "$base/$d/$n.so"; do [ -e "$f" ] || [ -L "$f" ] && echo "$d/$(basename "$f")"; done
    done
  done
}
engine_apply() { # <d3dmetal|dxmt> [force]  force: 같은 엔진이어도 파일을 다시 넣어요 (고치기)
  local want="$1" cur lw="$WINE_DIR/lib/wine" bk="$GFX_BK" f
  cur="$(engine_current)"; [ "$cur" = "$want" ] && [ "${2:-}" != force ] && return 0
  case "$want" in
    d3dmetal)
      [ -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ] || die "D3DMetal이 없어요. 먼저 ./silverctl.sh gptk-import"
      if [ ! -d "$bk" ]; then   # 런타임 기본(DXMT) 파일을 한 번 떠 둬요
        mkdir -p "$bk/x86_64-windows" "$bk/x86_64-unix"
        while read -r f; do cp -P "$lw/$f" "$bk/$f"; done < <(gfx_files "$lw")
      fi
      while read -r f; do rm -f "$lw/$f"; done < <(gfx_files "$lw")
      cp -P "$ENGINE_DIR/d3dmetal/x86_64-windows/"* "$lw/x86_64-windows/"
      cp -P "$ENGINE_DIR/d3dmetal/x86_64-unix/"* "$lw/x86_64-unix/"
      rm -rf "$WINE_DIR/lib/external/D3DMetal.framework"
      ditto "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" "$WINE_DIR/lib/external/D3DMetal.framework"
      cp "$ENGINE_DIR/d3dmetal/external/libd3dshared.dylib" "$WINE_DIR/lib/external/" ;;
    dxmt)
      [ -d "$bk" ] || die "원래 그래픽 파일 백업이 없어요. ./silverctl.sh install-runtime 으로 런타임을 다시 깔아 주세요."
      while read -r f; do rm -f "$lw/$f"; done < <(gfx_files "$lw")
      cp -P "$bk/x86_64-windows/"* "$lw/x86_64-windows/" 2>/dev/null || true
      cp -P "$bk/x86_64-unix/"* "$lw/x86_64-unix/" 2>/dev/null || true
      rm -rf "$WINE_DIR/lib/external/D3DMetal.framework" "$WINE_DIR/lib/external/libd3dshared.dylib" ;;
    *) die "엔진은 d3dmetal 또는 dxmt" ;;
  esac
  echo "$want" > "$WINE_DIR/.silver-engine"
  # 시스템 폴더에 남은 예전 그래픽 DLL이 이기지 않도록 Wine 기본 DLL로 다시 깔아요
  [ -d "$DRIVE_C" ] && w wineboot -u >/dev/null 2>&1 || true
}
cmd_engine() {
  need_wine
  if [ -z "${1:-}" ]; then echo "engine=$(engine_current) (설정: $(setting engine))"; return; fi
  engine_apply "$1"; cmd_set engine "$1" >/dev/null; echo "엔진: $1"
}

# ---------- 게임 ----------
# 런처가 받아 둔 공식 설치 파일(데이터 폴더의 cache/installer)을 찾아요. 가장 최근 것 하나.
# 다운로드 폴더와 바탕화면은 보지 않아요: 상태를 볼 때마다 읽으면 macOS가 런처를 켤 때마다(새 버전마다) 접근 권한을 물어요.
# 사용자가 직접 받은 설치 파일은 ‘설치 파일로 설치…’에서 고르면 돼요.
installer_find() {
  local d f n t best="" bt=0
  for d in "$INSTALLER_DIR"; do
    [ -d "$d" ] || continue
    while IFS= read -r -d '' f; do
      # 맥 파일 이름의 한글은 자모가 풀린(NFD) 꼴이라 맞추기 전에 모아 써요
      n="$(basename "$f" | iconv -f UTF-8-MAC -t UTF-8 2>/dev/null || basename "$f")"
      n="$(printf '%s' "$n" | tr '[:upper:]' '[:lower:]')"
      case "$n" in
        *silver*palace*|*실버*팰리스*|elementa*)
          t="$(stat -f%m "$f" 2>/dev/null || echo 0)"
          if [ "$t" -gt "$bt" ]; then bt="$t"; best="$f"; fi ;;
      esac
    done < <(find "$d" -maxdepth 2 -type f -iname '*.exe' -print0 2>/dev/null)
  done
  echo "$best"
}
cmd_install_launcher() { # [설치 프로그램 .exe]
  need_prefix
  local exe log; log="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"
  exe="${1:-$(installer_find)}"
  [ -n "$exe" ] || die "설치 파일을 찾지 못했어요. 받은 .exe를 직접 골라 주세요."
  [ -f "$exe" ] || die "파일이 없어요: %s" "$exe"
  xattr -d com.apple.quarantine "$exe" 2>/dev/null || true
  say "설치 프로그램 실행: %s" "$(basename "$exe")"
  echo "설치 창이 뜨면 안내대로 진행해요. 설치 위치를 물으면 C:\\Games\\SilverPalace 를 권해요."
  echo "설치가 끝나고 창을 닫으면 런처가 실행 파일을 찾아요."
  apply_settings
  (cd "$(dirname "$exe")" && w "$exe") >"$log" 2>&1 || warn "설치 프로그램이 오류로 끝났어요. 로그: %s" "$log"
  wserver -w 2>/dev/null || true
  say "설치된 실행 파일 찾기"
  find_exes
  if [ -z "$(exe_of game)" ] && [ -z "$(exe_of launcher)" ]; then
    warn "설치된 실행 파일을 찾지 못했어요. 이 .exe가 설치 프로그램이 아니라 게임 자체라면 '실행 파일 직접 고르기'로 정해 주세요."
  fi
}
# 공식 설치 파일을 받아요 (데이터 폴더의 cache/installer). 거기에 같은 이름, 같은 크기의 파일이 있으면 그걸 써요.
# 받은 경로는 installer= 줄과 INSTALLER_GOT에 남겨요.
INSTALLER_GOT=""
cmd_get_installer() {
  local hdr final host name total f part
  mkdir -p "$INSTALLER_DIR"
  say "공식 설치 파일 확인"
  hdr="$(mktemp "$INSTALLER_DIR/.head.XXXXXX")"
  final="$(curl -fsSIL --proto '=https' --proto-redir '=https' --max-redirs 5 --retry 2 -A "Mozilla/5.0" \
    -D "$hdr" -o /dev/null -w '%{url_effective}' "$INSTALLER_URL" 2>/dev/null)" || final=""
  total="$(hdr_length "$hdr")"
  rm -f "$hdr"
  [ -n "$final" ] || die "공식 설치 파일 주소에 연결하지 못했어요. 인터넷 연결을 확인해 주세요."
  host="${final#https://}"; host="${host%%/*}"
  [[ "$final" == https://* && "$host" =~ ^([a-z0-9-]+\.)*elementagames\.com$ ]] \
    || die "공식 설치 파일 주소가 예상과 달라서 받지 않았어요: %s" "$host"
  [ "${total:-0}" -gt 10485760 ] || die "공식 설치 파일의 크기를 알 수 없어서 받지 않았어요."
  name="$(basename "${final%%\?*}")"
  [[ "$name" =~ ^[A-Za-z0-9._-]+\.exe$ ]] || name="SilverPalace-installer.exe"
  for f in "$INSTALLER_DIR/$name"; do
    if [ -f "$f" ] && [ "$(stat -f%z "$f" 2>/dev/null || echo 0)" = "$total" ] && [ "$(head -c2 "$f")" = MZ ]; then
      echo "받아 둔 설치 파일을 써요."; INSTALLER_GOT="$f"; echo "installer=$f"; return 0
    fi
  done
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
}
cmd_set_exe() { # <game|launcher> <파일>
  local k="${1:?game 또는 launcher}" f="${2:?.exe 파일을 주세요}" g l
  case "$k" in game|launcher) ;; *) die "game 또는 launcher" ;; esac
  [ -f "$f" ] || die "파일이 없어요: %s" "$f"
  case "$f" in *.exe|*.EXE|*.Exe) ;; *) die ".exe 파일이 아니에요: %s" "$f" ;; esac
  g="$(exe_of game)"; l="$(exe_of launcher)"
  if [ "$k" = game ]; then g="$f"; else l="$f"; fi
  mkdir -p "$APP_HOME"; { echo "game=$g"; echo "launcher=$l"; echo "manual=1"; } > "$APP_HOME/exes.conf"
  echo "$k=$f"
}
cmd_link_game() { # <게임 폴더>
  need_prefix
  local src="${1:?게임 폴더를 주세요}"; [ -d "$src" ] || die "폴더가 없어요: %s" "$src"
  say "게임 파일 가져오기"
  rm -rf "$GAME_ROOT"; mkdir -p "$(dirname "$GAME_ROOT")"
  # 같은 APFS 디스크면 복제(공간 거의 안 씀), 아니면 복사
  cp -cR "$src" "$GAME_ROOT" 2>/dev/null || ditto "$src" "$GAME_ROOT"
  echo "가져왔어요: C:\\Games\\SilverPalace"
  find_exes
}
# 실행기와 게임 exe를 찾아 기록해요. 게임은 공식 실행기가 켜는 맨 위 SilverPalaceClient.exe를 먼저 써요.
# 이 파일이 <프로젝트>/Binaries/Win64/SilverPalaceClient-Win64-Shipping.exe를 띄우고, 안티치트(ACE)도 이 순서로 올라와요.
# Shipping exe를 바로 켜면 그 과정을 건너뛰어서, 맨 위 파일이 없을 때만 써요.
find_exes() {
  local game launcher
  game="$(find "$DRIVE_C" -type f -iname 'SilverPalaceClient.exe' -not -path '*/windows/*' 2>/dev/null | head -1)"
  [ -n "$game" ] || game="$(find "$DRIVE_C" -type f -iname '*-Win64-Shipping.exe' -not -path '*/windows/*' 2>/dev/null | head -1)"
  # 공식 실행기: 이름이 딱 Launcher.exe인 것을 먼저, 없으면 비슷한 이름. 감시/업데이트/크래시 도우미는 빼요.
  launcher="$(find "$DRIVE_C" -maxdepth 6 -type f \( -iname '*launcher*.exe' -o -iname 'silver*palace*.exe' -o -iname 'elementa*.exe' \) \
     -not -path '*/windows/*' -not -iname '*uninst*' -not -iname '*crash*' -not -iname '*monitor*' -not -iname '*update*' \
     -not -iname '*helper*' -not -iname '*client*' -not -iname '*-Win64-Shipping.exe' 2>/dev/null \
     | awk '{ n=tolower($0); sub(/.*\//, "", n); print (n=="launcher.exe" ? 0 : 1) "\t" $0 }' | sort -s -n -k1,1 | head -1 | cut -f2-)"
  if [ -z "$game$launcher" ] && grep -q '^manual=1' "$APP_HOME/exes.conf" 2>/dev/null; then
    echo "직접 정한 실행 파일을 그대로 둬요."; return 0
  fi
  { echo "game=$game"; echo "launcher=$launcher"; } > "$APP_HOME/exes.conf"
  echo "게임: ${game:-못 찾음}"; echo "실행기: ${launcher:-못 찾음}"
}
exe_of() { [ -f "$APP_HOME/exes.conf" ] || find_exes >/dev/null; awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/, ""); print}' "$APP_HOME/exes.conf"; }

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
  exe="$(find "$dir" -type f -iname '*-Win64-Shipping.exe' 2>/dev/null | head -1)"
  [ -n "$exe" ] || exe="$(find "$dir" -type f -iname 'SilverPalaceClient.exe' 2>/dev/null | head -1)"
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
    find "$dir" -iname "${pat%%:*}" -print -quit 2>/dev/null | grep -q . && ac="$ac${pat#*:}, "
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

cmd_play() { # [--official|--launcher|--direct]
  need_prefix
  if ! game_up; then   # 그래픽이나 언어를 못 바꿔도 게임은 켜요
    power_preset || true
    game_lang_apply || true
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
    local extra=(); read -ra extra <<< "$(setting extra_args)"
    args+=(${extra[@]+"${extra[@]}"})
  fi
  say "실행: %s %s (엔진: %s, Wine: %s)" "$(basename "$exe")" "${args[*]:-}" "$(engine_current)" "$(runtime_active)"
  echo "기록: $log"
  cd "$(dirname "$exe")"
  w "$exe" ${args[@]+"${args[@]}"} >"$log" 2>&1 &
  echo "pid=$!"
  watch_start
}

# 공식 실행기 화면에서 ‘게임 시작’ 단추와 기기 사양 알림의 ‘확인’ 단추 자리 (창 크기에 대한 비율)
START_AT=(0.866 0.80)
DIALOG_OK_AT=(0.5 0.83)
PLAY_TIMES="$LOG_DIR/play-times.log"   # 게임시작마다 단계별 걸린 시간 (초)
# 게임시작: 실행기 창 찾기, 게임 시작 누르기, 알림 창 닫기, 게임 창 기다리기를 spwin.exe 하나가 0.1초마다 살피며 해요.
# 단계는 앱의 진행 막대에 보이고, 게임 창이 뜨면 끝나요. 미리 켜 둔 실행기가 있으면 깨워서 바로 눌러요.
cmd_play_official() {
  local i t0 from=cold line ms tw="" tc="" tg="" tgw="" res="" clicks=0 dialogs=0 e log
  game_up && { echo "게임이 이미 켜져 있어요."; return 0; }
  t0="$(now_ms)"
  mkdir -p "$LOG_DIR"; log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  # 켜는 동안에는 숨김 지기가 미리 켜 둔 실행기를 멈추거나 끄지 않아요
  echo $$ > "$PLAY_STARTING"; trap 'rm -f "$PLAY_STARTING"' EXIT
  say "게임을 켜는 중"
  engine_apply "$(setting engine)"
  # 바꾼 설정을 아직 모르는 실행기(MetalFX 같은 환경 값)는 껐다가 새로 켜요 (게임을 받는 중이면 그대로 두고 다음에 해요)
  if [ -f "$LAUNCHER_STALE" ] && launcher_up && ! launcher_downloading; then
    cmd_launcher_quit >/dev/null 2>&1 || true
    for i in $(seq 20); do launcher_up || break; sleep 0.5; done
  fi
  launcher_up || rm -f "$LAUNCHER_STALE"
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
  e="$(spwin_exe)"
  while IFS= read -r line; do
    line="${line%$'\r'}"; echo "$line" >> "$log"
    ms=""; [[ "$line" =~ ms=([0-9]+) ]] && ms="${BASH_REMATCH[1]}"
    case "$line" in
      event=window*) tw="$ms"; progress 40 "게임 시작을 누르는 중" ;;
      event=click*) [ -n "$tc" ] || tc="$ms"; clicks=$((clicks + 1)) ;;
      event=dialog*\ n=1) dialogs=$((dialogs + 1)) ;;   # 알림 창 수 (같은 창을 다시 누른 건 빼요)
      event=game\ *) tg="$ms"; progress 70 "게임을 여는 중" ;;
      event=gamewin*) tgw="$ms"; progress 100 "게임 창까지 %s초 걸렸어요" "$(secs_since "$tgw" "$t0")" ;;
      result=*) res="${line#result=}" ;;
    esac
  # 게임시작 중에 ‘실행기 보기’를 누르면 spwin이 그동안 숨기지도 누르지도 않게 표시 파일 경로를 넘겨요
  done < <(SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" /start "${START_AT[@]}" "${DIALOG_OK_AT[@]}" 180 "$(winpath "$(game_dir)/Downloading")" 2>/dev/null)
  # 실행기가 받다 만 업데이트를 이어 받느라 게임을 켜지 않았으면 받는 중이라고 알려요
  case "$res" in nogame|nowindow) if launcher_downloading; then res=download; fi ;; esac
  echo "play_result=${res:-none}"
  echo "$(date '+%Y-%m-%d %H:%M:%S') from=$from window=$(secs_since "$tw" "$t0") click=$(secs_since "$tc" "$t0") game=$(secs_since "$tg" "$t0") gamewin=$(secs_since "$tgw" "$t0") clicks=$clicks dialogs=$dialogs result=${res:-none}" >> "$PLAY_TIMES"
  case "$res" in
    ok)
      # 게임 창이 뜨고 조금 뒤에 숨긴 공식 실행기를 꺼요 (실행기는 쉬지 않고 CPU 코어 하나를 써요)
      nohup /bin/bash "${BASH_SOURCE[0]}" launcher-close-soon >/dev/null 2>&1 &
      return 0 ;;
    nogamewin) echo "$(fmt "게임은 켜졌는데 창이 아직 안 보여요. 처음 켤 때는 더 걸릴 수 있어요.")"; return 0 ;;
    download) echo "$(fmt "업데이트를 받는 중이에요. 다 받으면 게임시작을 다시 눌러 주세요.")"; return 0 ;;
    gameexit) die "게임이 켜졌다가 창이 뜨기 전에 꺼졌어요. ‘기록’에서 자세한 내용을 볼 수 있어요." ;;
    nowindow) die "공식 실행기 창이 뜨지 않았어요. ‘실행기 보기’로 실행기를 확인해 주세요." ;;
    *) die "게임이 켜지지 않았어요. ‘실행기 보기’로 실행기 화면을 확인해 주세요." ;;
  esac
}
secs_since() { if [ -n "$1" ]; then awk -v a="$1" -v b="$2" 'BEGIN {printf "%.1f", (a - b) / 1000}'; else echo -; fi; }   # <ms> <기준 ms> → 초
# 맥 경로를 Wine 안 경로로 (C: 드라이브 안이면 C:\…, 아니면 맥 전체가 보이는 Z:\…)
winpath() { local p="$1"; case "$p" in "$DRIVE_C"/*) p="C:${p#"$DRIVE_C"}" ;; *) p="Z:$p" ;; esac; printf '%s' "${p//\//\\}"; }

cmd_stop() { launcher_resume; rm -f "$WARM_FLAG"; [ -x "$WINE_DIR/bin/wineserver" ] && wserver -k 2>/dev/null || true; echo "Wine 프로세스를 모두 껐어요."; }
# 고치기 단추: 런처 쪽 상태만 처음처럼 맞춰요. 게임 파일은 건드리지 않아요 (게임 파일 검사는 공식 실행기 몫이에요).
#   남은 Wine 프로세스와 표시 파일 정리 → Wine이 안 돌면 다시 깔기 → 레지스트리 설정 다시 쓰기 → 그래픽 파일 다시 넣기
cmd_repair() {
  local i eng
  home_missing && die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")"
  game_up && die "게임을 끈 뒤에 고쳐 주세요."
  launcher_downloading && die "게임을 받는 중이에요. 다 받은 뒤에 고쳐 주세요."
  say "남은 Wine 프로세스 끄기"
  launcher_kill
  [ -x "$WINE_DIR/bin/wineserver" ] && { wserver -k 2>/dev/null || true; }
  for i in 1 2 3 4 5 6 7 8 9 10; do wine_running || break; sleep 0.5; done
  wine_orphans_kill
  rm -f "$SHOW_FLAG" "$WARM_FLAG" "$PAUSED_FLAG" "$PLAY_STARTING" "$LAUNCHER_STALE"
  rm -rf "$APP_HOME"/.runtime-new.* "$APP_HOME/.runtime-old"
  if ! { [ -x "$WINE_DIR/bin/wine" ] && w --version >/dev/null 2>&1; }; then
    warn "Wine이 제대로 돌지 않아서 다시 깔아요."
    cmd_install_runtime
  fi
  say "Windows 환경 다시 맞추기"
  if [ -d "$DRIVE_C" ]; then
    rm -f "$APPLIED"   # 적어 둔 값과 상관없이 설정을 모두 다시 써요
    reg_add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win10
    apply_settings
  else
    cmd_init_prefix
  fi
  eng="$(setting engine)"
  if [ "$eng" = d3dmetal ] && [ ! -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then
    warn "D3DMetal이 없어서 DXMT(DX11 전용)로 둬요. UE5 DX12 게임에는 GPTK가 필요해요."
    eng=dxmt; cmd_set engine dxmt >/dev/null
  fi
  say "그래픽 파일 다시 넣기"
  # D3DMetal은 가져온 파일로 늘 다시 덮어써요. DXMT는 런타임 원래 파일이라 바꿔 둔 적이 있을 때만 되돌려요.
  # (DXMT 원래 파일 백업이 있을 때만: 없으면 지금 파일을 원래 파일로 잘못 떠 둘 수 있어요)
  if [ "$eng" = d3dmetal ] && [ -d "$GFX_BK" ]; then
    engine_apply d3dmetal force   # 시스템 폴더 DLL도 다시 깔아요 (wineboot -u)
  else
    engine_apply "$eng"; w wineboot -u >/dev/null 2>&1 || true
  fi
  wserver -w 2>/dev/null || true
  # 실행 파일 위치: 직접 고른 게 아니면 다시 찾아요
  if [ -d "$DRIVE_C" ] && ! grep -qx 'manual=1' "$APP_HOME/exes.conf" 2>/dev/null; then
    rm -f "$APP_HOME/exes.conf"; find_exes >/dev/null || true
  fi
  echo "repair=done engine=$(engine_current) runtime=$(runtime_active)"
}
# ---------- 공식 실행기는 뒤에서만: 게임 받기·패치 ----------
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
DL_SAMPLE="$CACHE_DIR/download-sample"
DL_RESULT="$CACHE_DIR/game-update.result"
LAUNCHER_PAT='SilverPalace(Launcher|Monitor)Global\.exe|SilverPalaceLauncherGlobal.Launcher\.exe'
spwin_exe() {
  local d f; d="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  for f in "$d/spwin.exe" "$d/build/Silver Palace Launcher.app/Contents/Resources/spwin.exe"; do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  return 1
}
# ‘실행기 보기’ 표시 파일 경로도 넘겨요: 사용자가 실행기를 보는 중이면 spwin이 숨기지 않아요 (확인과 숨기기 사이에 누른 경우도)
spwin() { local e; e="$(spwin_exe)" || return 2; SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" "$@" 2>/dev/null | tr -d '\r'; return "${PIPESTATUS[0]}"; }
GAME_PAT='SilverPalaceClient(-Win64-Shipping)?\.exe'
# <패턴>(기본 LAUNCHER_PAT)에 맞는 공식 실행기 프로세스. 명령줄이 게임 패턴에도 맞는 프로세스(게임)는 빼요.
launcher_pids() {
  local p g
  g=" $(pgrep -f "$GAME_PAT" 2>/dev/null | tr '\n' ' ' || true)"
  for p in $(pgrep -f "${1:-$LAUNCHER_PAT}" 2>/dev/null || true); do
    case "$g" in *" $p "*) ;; *) echo "$p" ;; esac
  done
}
launcher_up() { [ -n "$(launcher_pids)" ]; }
game_up() { pgrep -f "$GAME_PAT" >/dev/null 2>&1; }
game_dir() { # 게임이 놓이는(놓일) 폴더
  local g l; g="$(exe_of game)"; l="$(exe_of launcher)"
  if [ -n "$g" ] && [ -f "$g" ]; then
    case "$g" in *-Win64-Shipping.exe) (cd "$(dirname "$g")/../../.." && pwd) ;; *) dirname "$g" ;; esac
  elif [ -n "$l" ]; then echo "$(dirname "$l")/Silver Palace"
  else echo "$GAME_ROOT"; fi
}
# 게임을 처음 받는 데 더 필요한 공간 (바이트): 공식 요구 사양에서 게임 폴더에 이미 받아 둔 만큼을 빼요.
# 게임이 깔려 있거나 공식 실행기가 떠 있으면(받거나 패치하는 중) 0이에요. 그때는 재지도, 막지도 않아요.
space_need() {
  local g have need
  g="$(exe_of game)"; if { [ -n "$g" ] && [ -f "$g" ]; } || launcher_up; then echo 0; return 0; fi
  have=$(( $(kb_of "$(game_dir)") * 1024 ))
  need=$(( GAME_SPACE_GIB * 1073741824 - have )); [ "$need" -gt 0 ] || need=0
  echo "$need"
}
# 받기를 시작하는 명령(get-game, game-update)이 먼저 공간을 봐요. 모자라면 space_short=<남은>|<필요>|<요구 사양 GiB>
# 줄(바이트)과 주의를 찍고 3으로 끝나요. 앱이 알리고, ‘그래도 받기’를 누르면 --force로 다시 해요.
space_check() {
  local free need
  need="$(space_need)"; [ "$need" -gt 0 ] || return 0
  free="$(free_bytes "$(game_dir)")"; [[ "$free" =~ ^[0-9]+$ ]] || return 0
  [ "$free" -ge "$need" ] && return 0
  echo "space_short=$free|$need|$GAME_SPACE_GIB"
  warn "공간이 모자라요: %s GB가 필요한데 %s GB 남았어요." "$(( (need + 999999999) / 1000000000 ))" "$((free / 1000000000))"
  exit 3
}
cmd_download_status() {
  local dir dl now bytes=0 parts=0 last=0 lastb=0 changed=0 state rate=0
  dir="$(game_dir)"; dl="$dir/Downloading"; now="$(date +%s)"
  [ -f "$DL_SAMPLE" ] && read -r last lastb changed < "$DL_SAMPLE" || true
  if [ -d "$dl" ]; then
    bytes=$(( $(du -sk "$dl" 2>/dev/null | awk '{print $1}') * 1024 ))
    parts="$(find "$dl" -type f -name '*.zip.[0-9]*' 2>/dev/null | wc -l | tr -d ' ')"
    if [ "$last" -gt 0 ] && [ "$bytes" -gt "$lastb" ]; then
      state=downloading; changed=$now
      [ "$now" -gt "$last" ] && rate=$(( (bytes - lastb) / (now - last) / 1048576 ))
    elif [ "$last" -gt 0 ] && [ "$bytes" -lt "$lastb" ]; then state=installing; changed=$now
    elif [ $(( now - ${changed:-0} )) -gt 120 ]; then
      if launcher_up; then state=stalled; else state=paused; fi
    else state=downloading; fi
    [ "${changed:-0}" -gt 0 ] || changed=$now
  else
    if [ -f "$dir/SilverPalaceClient.exe" ]; then state='done'; else state=none; fi
    changed=$now
  fi
  mkdir -p "$CACHE_DIR"; echo "$now $bytes $changed" > "$DL_SAMPLE"
  echo "state=$state"
  echo "bytes=$bytes"
  echo "gb=$(awk -v b="$bytes" 'BEGIN {printf "%.1f", b / 1073741824}')"
  echo "parts=$parts"
  echo "rate_mb=$rate"
  echo "launcher=$(launcher_up && echo running || echo off)"
  echo "window=$([ -f "$SHOW_FLAG" ] && echo shown || echo hidden)"
  echo "game_dir=$dir"
  [ -f "$DL_RESULT" ] && echo "last_result=$(cat "$DL_RESULT")"
  return 0
}
cmd_launcher_window() { # show|hide|list
  need_prefix
  case "${1:-list}" in
    show) touch "$SHOW_FLAG"; launcher_resume; spwin /show >/dev/null || true; echo "window=shown" ;;
    hide) rm -f "$SHOW_FLAG"; spwin /hide >/dev/null || true; echo "window=hidden" ;;
    list) spwin /list || true ;;
    *) die "show, hide, list 가운데 하나" ;;
  esac
}
# 공식 실행기가 게임을 받거나 풀고 있나요?
dl_state() { cmd_download_status 2>/dev/null | awk -F= '$1=="state" {print $2}'; }   # downloading installing stalled paused done none
launcher_downloading() { case "$(dl_state)" in downloading|installing|stalled) return 0 ;; esac; return 1; }
cmd_launcher_quit() { # [--warm]  --warm: 미리 켜 둔 실행기만 꺼요 (런처 앱을 닫을 때). 게임 중, 받는 중, 창을 연 실행기는 둬요
  if [ "${1:-}" = --warm ]; then
    [ -f "$WARM_FLAG" ] || { echo "warm=none"; return 0; }
    if launcher_in_use; then rm -f "$WARM_FLAG"; launcher_resume; echo "warm=kept"; return 0; fi
    launcher_stop; echo "warm=quit"; return 0
  fi
  rm -f "$SHOW_FLAG"
  launcher_stop
  echo "공식 실행기를 껐어요."
}
# 공식 실행기(와 숨김 지기)만 꺼요. 게임 프로세스는 명령줄이 실행기 이름과 겹쳐도 건드리지 않아요 (launcher_pids).
launcher_stop() {
  [ -f "$KEEPER_PID" ] && kill "$(cat "$KEEPER_PID")" 2>/dev/null || true
  rm -f "$KEEPER_PID" "$WARM_FLAG"
  launcher_kill
}
launcher_signal() { local p s; for p in $(launcher_pids); do for s in "$@"; do kill -"$s" "$p" 2>/dev/null || true; done; done; }
# 멈춰 둔 실행기는 끄라는 신호를 받은 다음 깨워야 꺼져요. 5초 안에 안 꺼지면 KILL로 꺼요: wineserver가 먼저 없어진
# 실행기는 TERM을 받고도 끝내지 못하고 남았어요 (맥에서 2026-12-12에 본 일, 부모 없는 실행기와 explorer.exe)
launcher_kill() {
  local i
  launcher_signal TERM CONT; rm -f "$PAUSED_FLAG"
  for i in 1 2 3 4 5 6 7 8 9 10; do launcher_up || return 0; sleep 0.5; done
  launcher_signal KILL
  wine_running || wine_orphans_kill
}
# wineserver가 없는데 남은 이 런처의 Wine 프로세스(explorer.exe 같은)를 꺼요. 다른 Wine(CrossOver 등)은 건드리지 않게
# 환경 변수 WINEPREFIX가 이 런처의 것인 프로세스만 골라요.
# wineserver 없이 남은 .exe 가운데 이 런처의 Wine으로 돈 것만 꺼요. macOS의 ps는 다른 프로세스의 환경 변수(WINEPREFIX)를
# 보여 주지 않아서 (맥 2026-12-12), 그 프로세스가 연 실행 파일·라이브러리(lsof txt)가 이 런처의 Wine 폴더에 있는지 봐요.
wine_orphans_kill() {
  local p real
  real="$(home_real)/wine/"
  for p in $(pgrep -f '\.exe' 2>/dev/null || true); do
    # grep -q는 첫 줄에서 멈춰서 lsof가 SIGPIPE로 끝나면 pipefail 때문에 거짓이 돼요. 그래서 끝까지 읽고 세요
    [ "$(lsof -a -p "$p" -d txt -Fn 2>/dev/null | grep -cE "^n($(re_escape "$WINE_DIR/")|$(re_escape "$real"))" || true)" -gt 0 ] \
      && kill -KILL "$p" 2>/dev/null || true
  done
}
# 적어 둔 pid만 멈춰요. 멈춘 다음에 다시 봐요: 그사이 게임시작이나 ‘실행기 보기’가 실행기를 깨웠으면 멈춘 걸 풀어요
# (깨운 뒤에 멈춰 두지 않게)
launcher_pause() {
  local p
  launcher_pids > "$PAUSED_FLAG"
  while read -r p; do kill -STOP "$p" 2>/dev/null || true; done < "$PAUSED_FLAG"
  if launcher_wanted; then launcher_resume; fi
}
launcher_resume() { rm -f "$PAUSED_FLAG"; launcher_signal CONT; }
# <파일>에 한 줄에 하나씩 적힌 pid 가운데 살아 있는 게 있나요
pid_file_alive() {
  local p
  [ -f "$1" ] || return 1
  while read -r p || [ -n "$p" ]; do [[ "$p" =~ ^[0-9]+$ ]] && kill -0 "$p" 2>/dev/null && return 0; done < "$1" 2>/dev/null
  return 1
}
paused_alive() { pid_file_alive "$PAUSED_FLAG"; }        # 멈춰 둔 실행기 프로세스가 아직 있어요 (프로세스 목록을 찾지 않고 봐요)
warm_active() { pid_file_alive "$WARM_FLAG"; }            # 미리 켜 둔 실행기의 런처 앱이 아직 열려 있어요
play_starting() { pid_file_alive "$PLAY_STARTING"; }      # 게임시작이 이 실행기로 게임을 켜는 중이에요
# 사용자나 게임이 실행기를 쓰고 있어요: 창을 열어 뒀거나, 게임 중이거나, 게임시작이 게임을 켜는 중이에요. 이때는 멈추지 않아요.
launcher_wanted() { [ -f "$SHOW_FLAG" ] || game_up || watch_alive || play_starting; }
# 거기에 받거나 푸는 중이어도 쓰는 중이에요. 이때는 미리 켜 둔 실행기여도 끄지 않아요.
launcher_in_use() { launcher_wanted || launcher_downloading; }
# 게임시작을 빨리 하려고 공식 실행기를 숨긴 채 미리 켜 둬요. 숨김 지기가 업데이트 확인이 끝날 즈음 멈춰 두고,
# 그 앱(pid)이 꺼지면 실행기도 꺼요. 게임이 깔려 있을 때만 해요.
cmd_launcher_warm() { # [<앱 pid>]
  local app="${1:-}" g
  [ "$(setting launcher_warm)" = 1 ] || { echo "warm=off"; return 0; }
  need_prefix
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
      *) if [ "$(game_age)" -ge "$LAUNCHER_CLOSE_MIN_UP" ] && { [ "${1:-}" = win ] || spwin /gamewin >/dev/null; }; then launcher_stop; fi ;;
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
  fi
  ! wine_running
}
# 실행기가 떠 있는 동안 창을 숨겨 두고, 받기가 끝나면(또는 받을 게 없으면) 실행기를 꺼요.
cmd_launcher_keeper() {
  local start seen=0 done_n=0 i
  start="$(date +%s)"; echo $$ > "$KEEPER_PID"
  for i in $(seq 20); do launcher_up && break; sleep 1; done   # 막 켠 실행기가 프로세스 목록에 뜰 때까지
  # 실행기가 스스로 다시 켜지는 짧은 틈(자체 업데이트 같은)은 5초 더 기다려 봐요
  while launcher_up || { sleep 5; launcher_up; }; do
    # 멈춰 둔 실행기는 깨우거나 끄는 쪽이 표시를 지워요. 그동안은 프로세스 목록을 찾지 않고 런처 앱과 멈춘 pid만 봐요.
    # 앱이 꺼지면 깨워서 꺼요. 실행기가 다른 이유로 꺼졌으면 바깥 고리가 알아채고 끝나요.
    if [ -f "$PAUSED_FLAG" ]; then
      while [ -f "$PAUSED_FLAG" ] && paused_alive; do
        warm_active || play_starting || { launcher_kill; break 2; }
        sleep 3
      done
      rm -f "$PAUSED_FLAG"; continue
    fi
    # 게임시작이 실행기를 쓰는 동안에는 spwin /start가 창을 숨기고, 끄거나 멈추지도 않아요
    if play_starting; then sleep 3; continue; fi
    [ -f "$SHOW_FLAG" ] || spwin /hide >/dev/null 2>&1 || true
    # 게임 중에는 실행기를 그대로 두니 15초에 한 번만 봐요. spwin은 부를 때마다 Wine 프로세스를 하나 띄워요
    # (맥 2026-12-12: 3초마다 부르면 게임을 켜는 2분 동안 35번)
    if game_up; then sleep 15; continue; fi
    case "$(dl_state)" in
      downloading|installing|stalled) seen=1; done_n=0 ;;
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
          if [ $seen = 1 ]; then echo "ok $(date +%Y-%m-%d\ %H:%M) 받기 끝" > "$DL_RESULT"
          elif [ ! -f "$WARM_FLAG" ]; then echo "ok $(date +%Y-%m-%d\ %H:%M) 받을 업데이트 없음" > "$DL_RESULT"; fi
          launcher_kill
          break
        fi ;;
    esac
    sleep 3
  done
  # 실행기가 꺼지면(창의 X로 닫아도) ‘실행기 보기’와 미리 켜 둔 상태도 지워요. 다음에 켤 때는 다시 숨긴 채로 시작해요.
  rm -f "$KEEPER_PID" "$SHOW_FLAG" "$WARM_FLAG" "$PAUSED_FLAG"
}
# 숨김 지기가 보는 실행기가 할 일을 마쳤나요: 받은 게 있으면 끝나고 30초(10번) 지났을 때, 없었으면 켜고 <초>가 지났을 때
# (cmd_launcher_keeper의 seen, done_n, start를 읽어요)
keeper_settled() { if [ "$seen" = 1 ]; then [ "$done_n" -ge 10 ]; else [ $(( $(date +%s) - start )) -ge "$1" ]; fi; }
keeper_ensure() { # 숨김 지기가 없으면 띄워요
  pid_file_alive "$KEEPER_PID" && return 0
  nohup /bin/bash "${BASH_SOURCE[0]}" launcher-keeper >/dev/null 2>&1 &
}
cmd_game_update() { # [--show] [--force]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요 (--force: 공간 검사 없이)
  local a show=0 force=0
  for a in "$@"; do case "$a" in --show) show=1 ;; --force) force=1 ;; esac; done
  need_prefix; need_launcher
  [ $force = 1 ] || space_check
  game_update_start $show
}
need_launcher() { [ -f "$(exe_of launcher)" ] || die "공식 실행기가 없어요. 먼저 설치 파일로 설치해 주세요."; }
game_update_start() { # <1이면 실행기 창을 보여요>  공간 검사 없이 공식 실행기를 띄워요 (게임시작과 다운로드 단추도 써요)
  local l log
  need_launcher; l="$(exe_of launcher)"
  log="$LOG_DIR/launcher-$(date +%Y%m%d-%H%M%S).log"
  if [ "$1" = 1 ]; then touch "$SHOW_FLAG"; else rm -f "$SHOW_FLAG"; fi
  spwin_exe >/dev/null || warn "spwin.exe가 없어서 실행기 창을 숨기지 못해요 (build-app.sh에 mingw-w64가 필요해요)."
  rm -f "$DL_RESULT"
  if launcher_up; then
    launcher_resume
    say "공식 실행기가 이미 떠 있어요"
  else
    rm -f "$PAUSED_FLAG"
    say "공식 실행기를 뒤에서 켜요"
    apply_settings
    (cd "$(dirname "$l")" && w "$l" >"$log" 2>&1 &)
    # 창 없이 켤 때는 본 창이 뜨는 순간 숨겨요 (숨김 지기는 3초마다 봐서 그 사이에 창이 잠깐 보여요). 게임시작은
    # spwin /start가 직접 숨겨요.
    [ "$1" = 1 ] || play_starting || (spwin /wait 60 >/dev/null 2>&1 &)
  fi
  keeper_ensure
  echo "받기와 패치는 공식 실행기가 뒤에서 해요. 진행은 런처 화면에 보여요."
  echo "실행기 화면을 확인하려면 ‘실행기 보기’를 눌러요."
}

cmd_status() {
  local need
  echo "home=$APP_HOME"
  if home_missing; then   # 데이터 폴더를 옮겨 둔 디스크가 빠져 있어요
    echo "home_missing=1"; echo "home_real=$(readlink "$APP_HOME")"
    case "$(readlink "$APP_HOME")" in /Volumes/*) echo "home_disk=$(readlink "$APP_HOME" | cut -d/ -f3)" ;; esac   # 디스크 이름
    echo "runtime=없음"; echo "prefix=없음"; echo "game_running=0"; echo "launcher_running=0"; echo "running=0"
    return 0
  fi
  play_close_stale
  echo "runtime=$(cat "$WINE_DIR/.silver-runtime" 2>/dev/null || echo 없음)"
  echo "engine=$(engine_current) (설정 $(setting engine))"
  echo "d3dmetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo 없음)"
  echo "ace=$(ace_builtin && echo 내장 || echo 없음)"
  echo "runtime_latest=$RUNTIME_NAME"
  echo "runtime_flavor=$(setting runtime_flavor)"
  echo "runtime_lite=$(lite_ready && echo 1 || echo 0)"
  need="$(space_need)"; echo "disk_need=$need"
  echo "disk_free=$([ "$need" -gt 0 ] && free_bytes "$(game_dir)")"   # 더 받을 게 있을 때만 재요
  echo "runtime_update=$(runtime_outdated && echo 1 || echo 0)"
  echo "runtime_custom=$(runtime_custom && echo 1 || echo 0)"
  echo "prefix=$([ -d "$DRIVE_C" ] && echo 있음 || echo 없음)"
  if [ -f "$APP_HOME/exes.conf" ]; then grep -E '^(game|launcher)=' "$APP_HOME/exes.conf"; else echo "game="; echo "launcher="; fi
  echo "installer=$(installer_find)"
  echo "game_running=$(game_up && echo 1 || echo 0)"
  echo "launcher_running=$(launcher_up && echo 1 || echo 0)"
  echo "launcher_paused=$([ -f "$PAUSED_FLAG" ] && echo 1 || echo 0)"
  # running: Wine이 떠 있어요. wine_busy: Wine을 바꾸거나 정리하려면 기다려야 해요 (쉬고 있는 실행기만 떠 있으면 아니에요)
  if wine_running; then
    echo "running=1"; echo "wine_busy=$(launcher_releasable && echo 0 || echo 1)"
  else
    echo "running=0"; echo "wine_busy=0"
  fi
  echo "home_moved=$([ -L "$APP_HOME" ] && echo 1 || echo 0)"
  echo "play_open=$(awk '{print $1; exit}' "$PLAY_OPEN" 2>/dev/null || true)"
  echo "game_hung=$([ -f "$HUNG_FLAG" ] && echo 1 || echo 0)"
  echo "auto_quit_at=$(cat "$AUTOQUIT_FLAG" 2>/dev/null || echo 0)"
  echo "game_mode_forced=$([ -f "$GM_FORCED" ] && echo 1 || echo 0)"
  cmd_playtime | grep -E '^playtime_(total|today)='
}
cmd_logs() { mkdir -p "$LOG_DIR"; open "$LOG_DIR"; }
# 지워도 되는 로그 폴더 파일을 오래된 것부터 한 줄에 하나씩 찍어요 (정리의 ‘로그와 문제 보고서’와 자동 삭제가 같이 써요).
# 게임시작 시간 기록(play-times.log), 앱이 알리고 있는 멈춤 보고서, 아직 쓰고 있을 수 있는 가장 새 게임·실행기 로그는 빼요.
# 로그 파일 이름은 이 스크립트가 만든 것이라 빈칸이 없어요
log_candidates() {
  local keep name NL=$'\n'
  [ -d "$LOG_DIR" ] || return 0
  keep="$NL$PLAY_TIMES$NL$(newest "$LOG_DIR"/play-*.log)$NL$(newest "$LOG_DIR"/launcher-*.log)$NL$(if [ -f "$HUNG_FLAG" ]; then cut -d' ' -f2- "$HUNG_FLAG"; fi)$NL"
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
  local d g f kb=0 max=-1 old="" NL=$'\n'
  d="$(setting log_keep_days)"; g="$(setting log_max_gb)"
  case "$d" in ""|*[!0-9]*) d=0 ;; esac
  case "$g" in ""|*[!0-9]*) g=0 ;; esac
  [ "$d$g" != 00 ] && [ -d "$LOG_DIR" ] || return 0
  [ "$d" = 0 ] || old="$NL$(find "$LOG_DIR" -mindepth 1 -maxdepth 1 -type f -mmin "+$((d * 1440))" 2>/dev/null || true)$NL"
  [ "$g" = 0 ] || { max=$((g * 1048576)); kb="$(log_candidates | paths_kb)"; }
  log_candidates | while IFS= read -r f; do   # 오래된 것부터라서, 기간도 크기도 걸리지 않는 파일이 나오면 그다음은 모두 남겨요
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
  printf 'export ROSETTA_ADVERTISE_AVX=1 WINEPREFIX=%q PATH=%q:$PATH DYLD_FALLBACK_LIBRARY_PATH=%q\ncd %q\necho "Wine 환경이 잡혔어요: wine, winecfg, regedit"\n' \
    "$PREFIX" "$WINE_DIR/bin" "$WINE_DIR/lib:$WINE_DIR/lib/external:/usr/lib" "$DRIVE_C" > "$rc"
  osascript -e "tell application \"Terminal\" to do script \"source '$rc'\"" >/dev/null
}
cmd_setup() {
  check_mac
  [ -x "$WINE_DIR/bin/wine" ] || cmd_install_runtime
  cmd_init_prefix
  if [ ! -d "$ENGINE_DIR/d3dmetal" ] && [ -n "$(gptk_find)" ]; then cmd_gptk_import || warn "D3DMetal을 가져오지 못했어요."; fi
  [ -d "$ENGINE_DIR/d3dmetal" ] || { warn "D3DMetal이 없어서 DXMT(DX11 전용)로 둬요. UE5 DX12 게임에는 GPTK가 필요해요."; cmd_set engine dxmt >/dev/null; }
  engine_apply "$(setting engine)"
  echo "엔진: $(engine_current)"
  echo "준비 끝. 다음: install <설치파일.exe> 또는 link-game <폴더> → probe → play"
}

# ---------- 게임 그래픽 설정: 프리셋, 전원에 따른 자동 전환, 백업과 되돌리기 ----------
# 게임이 자기 메뉴에서 바꾸는 사용자 설정 파일만 다뤄요 (Saved/Config, Saved/LocalCache). 게임 프로그램 파일은 건드리지
# 않고, 게임이 꺼져 있을 때만 써요 (켜져 있으면 게임이 끝날 때 자기 값으로 덮어써요).
# 프리셋은 GameUserSettings.ini의 프레임 제한과 품질 단계(sg.*)만 바꿔요. 해상도, 화면 모드, 안티에일리어싱,
# 초해상도, 프레임 생성, 레이 트레이싱은 그대로 둬요.
BACKUP_DIR="$APP_HOME/backups"
POWER_MARK="$APP_HOME/.preset-battery"        # 배터리라서 ‘조용히’로 바꿔 둔 상태예요 (전원을 꽂으면 되돌려요)
saved_dir() { # 게임 폴더 안 Saved (이 게임은 여기에 써요, 맥 2026-12-12). 없으면 언리얼 기본 자리(AppData/Local)도 봐요
  local g a
  g="$(game_dir)/SilverPalace/Saved"
  if [ ! -f "$g/Config/WindowsClient/GameUserSettings.ini" ]; then
    for a in "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved; do
      [ -f "$a/Config/WindowsClient/GameUserSettings.ini" ] && { echo "$a"; return; }
    done
  fi
  echo "$g"
}
GUS_REL="Config/WindowsClient/GameUserSettings.ini"
gus_file() { echo "$(saved_dir)/$GUS_REL"; }
# 백업할 파일 (Saved 기준 상대 경로)
CONFIG_FILES="$GUS_REL Config/WindowsClient/Engine.ini LocalCache/GraphicsQuality.json"
ini_set() { # <파일> <섹션> <키> <값>  키가 있으면 값을 바꾸고, 없으면 섹션 끝에 (섹션이 없으면 파일 끝에) 넣어요. 줄 끝 CR은 지켜요
  local f="$1" sec="$2" key="$3" val="$4" cr=""
  grep -q $'\r$' "$f" 2>/dev/null && cr=$'\r'
  awk -v sec="[$sec]" -v key="$key" -v val="$val" -v cr="$cr" '
    function flush() { if (insec && !done) { print key "=" val cr; done = 1 } }
    { line = $0; sub(/\r$/, "", line) }
    line ~ /^\[/ { flush(); insec = (line == sec) }
    insec && index(line, key "=") == 1 { if (!done) print key "=" val cr; done = 1; next }
    { print }
    END { flush(); if (!done) { print sec cr; print key "=" val cr } }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
ini_get() { # <파일> <섹션> <키>  그 섹션의 값을 찍어요 (없으면 빈 줄). 줄 끝 CR은 떼요
  awk -v sec="[$2]" -v key="$3" '{ sub(/\r$/, "") } /^\[/ { s = ($0 == sec) }
    s && index($0, key "=") == 1 { v = substr($0, length(key) + 2) } END { print v }' "$1" 2>/dev/null || true
}
preset_values() { # <quiet|balanced|performance>  "프레임제한 품질단계 텍스처단계"
  case "$1" in
    quiet) echo "60 1 2" ;; balanced) echo "60 2 3" ;; performance) echo "120 3 3" ;;
    *) die "프리셋은 quiet, balanced, performance 가운데 하나예요." ;;
  esac
}
PRESET_SG="ViewDistance Shadow GlobalIllumination Reflection PostProcess Effects Foliage Shading Landscape"   # 품질 단계를 함께 맞추는 sg 묶음
preset_write() { # <프리셋>
  local f vals fps q t g
  f="$(gus_file)"; vals="$(preset_values "$1")"; read -r fps q t <<< "$vals"
  [ -f "$f" ] || die "게임 설정 파일이 아직 없어요. 게임을 한 번 켰다가 꺼 주세요."
  ini_set "$f" /Script/Engine.GameUserSettings FrameRateLimit "$fps.000000"
  for g in $PRESET_SG; do
    ini_set "$f" ScalabilityGroups "sg.${g}Quality" "$q"
  done
  ini_set "$f" ScalabilityGroups sg.TextureQuality "$t"
}
cmd_preset() { # <quiet|balanced|performance>
  local p="${1:?프리셋}"
  preset_values "$p" >/dev/null
  game_up && die "게임을 끈 뒤에 그래픽 설정을 바꿔 주세요."
  config_backup auto >/dev/null
  preset_write "$p"
  rm -f "$POWER_MARK"   # 직접 고른 프리셋이 이제 원래 설정이에요
  echo "preset=$p"
}
# 배터리라서 ‘조용히’로 바꿔 둔 값(프레임 제한과 품질 단계)만 백업 값으로 돌려요. 그 사이에 바꾼 다른 설정(해상도 등)은 그대로 둬요
preset_restore() { # <백업 id>
  local b="$BACKUP_DIR/$1/$GUS_REL" f g v
  f="$(gus_file)"
  [ -f "$b" ] && [ -f "$f" ] || return 1
  game_up && return 1
  ( config_backup auto ) >/dev/null 2>&1 || true
  v="$(ini_get "$b" /Script/Engine.GameUserSettings FrameRateLimit)"
  [ -z "$v" ] || ini_set "$f" /Script/Engine.GameUserSettings FrameRateLimit "$v"
  for g in $PRESET_SG Texture; do
    v="$(ini_get "$b" ScalabilityGroups "sg.${g}Quality")"
    [ -z "$v" ] || ini_set "$f" ScalabilityGroups "sg.${g}Quality" "$v"
  done
}
config_backup() { # [auto|battery|manual]  게임 설정 파일을 backups/<때>-<종류>/ 아래로 떠 둬요. auto는 최근 10개만 남겨요
  local kind="${1:-manual}" id src f n=0 old
  case "$kind" in auto|battery|manual) ;; *) kind=manual ;; esac
  src="$(saved_dir)"
  id="$(date +%Y%m%d-%H%M%S)-$kind"
  while [ -e "$BACKUP_DIR/$id" ]; do sleep 1; id="$(date +%Y%m%d-%H%M%S)-$kind"; done   # 같은 초에 두 번이면 1초 기다려요
  for f in $CONFIG_FILES; do
    [ -f "$src/$f" ] || continue
    mkdir -p "$BACKUP_DIR/$id/$(dirname "$f")"; cp -p "$src/$f" "$BACKUP_DIR/$id/$f"; n=$((n + 1))
  done
  [ "$n" -gt 0 ] || die "백업할 게임 설정 파일이 없어요. 게임을 한 번 켰다가 꺼 주세요."
  if [ "$kind" = auto ]; then   # 데이터 폴더 경로에 빈칸이 있어서 줄 단위로 읽어요
    { ls -1d "$BACKUP_DIR"/*-auto 2>/dev/null || true; } | sort -r | tail -n +11 | while IFS= read -r old; do rm -rf "$old"; done
  fi
  echo "backup=$id"
}
cmd_config_backup() { config_backup "${1:-manual}"; }
cmd_config_backups() { # 백업 목록: 새것부터 "backup=<id>"
  local d
  for d in "$BACKUP_DIR"/*/; do [ -d "$d" ] && echo "backup=$(basename "$d")"; done | sort -r
  return 0
}
cmd_config_restore() { # <백업 id>
  local id="${1:?백업}" src dst f tmp n=0
  case "$id" in */*|.*|"") die "백업 이름이 올바르지 않아요: %s" "$id" ;; esac
  src="$BACKUP_DIR/$id"; [ -d "$src" ] || die "그런 백업이 없어요: %s" "$id"
  game_up && die "게임을 끈 뒤에 되돌려 주세요."
  dst="$(saved_dir)"
  # 되돌릴 백업을 먼저 옮겨 두고, 지금 상태를 떠 둬요 (그 자동 백업이 오래된 자동 백업을 지워도 되돌릴 것은 남아요)
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/silver-restore.XXXXXX")"
  cp -Rp "$src/." "$tmp/"
  ( config_backup auto ) >/dev/null 2>&1 || true
  for f in $CONFIG_FILES; do
    [ -f "$tmp/$f" ] || continue
    mkdir -p "$dst/$(dirname "$f")"; cp -p "$tmp/$f" "$dst/$f"; n=$((n + 1))
  done
  rm -rf "$tmp"
  [ "$n" -gt 0 ] || die "그런 백업이 없어요: %s" "$id"
  rm -f "$POWER_MARK"
  echo "restored=$id"
}
# ---------- 게임 언어 ----------
# 게임 안 설정은 Saved/LocalCache/Common.json 의 GameSetting > LocalCommonSetting 에 숫자 번호로 저장돼요.
# "140000":{"value":N} (여러 줄) 이 글자 언어로 보여요: N은 공식 실행기 목록 순서(1부터)이고, 한국어 설정인 맥에서 5(ko_KR)였어요.
# 음성(140001)은 따로 받는 음성 팩이 있어야 해서 건드리지 않아요. 게임이 꺼져 있을 때 그 숫자 하나만 바꾸고 나머지 글자는 그대로 둬요.
GAME_LANGS="zh_CN zh_TW en_US ja_JP ko_KR th_TH fr_FR de_DE es_LA ru_RU pt_BR id_ID"
game_lang_index() { # <공식 코드>  1부터 센 번호, 목록에 없으면 실패
  local c n=0
  for c in $GAME_LANGS; do n=$((n + 1)); [ "$c" = "$1" ] && { echo "$n"; return 0; }; done
  return 1
}
game_lang_apply() {
  local code f want cur
  code="$(setting game_lang)"; [ -n "$code" ] || return 0
  want="$(game_lang_index "$code")" || return 0
  f="$(saved_dir)/LocalCache/Common.json"
  [ -f "$f" ] || return 0   # 게임을 처음 켜기 전에는 파일이 없어요 (게임이 만든 뒤 다음 게임시작 때 맞춰요)
  # 이 파일은 줄을 나눠 써요 ("140000":{ / "value":5 / }) 그래서 파일 전체를 한 번에 봐요. 딱 한 군데일 때만 바꿔요
  cur="$(perl -0777 -ne '@m = /"140000":\{\s*"value":\s*(\d+)/g; print $m[0] if @m == 1' "$f")"
  [ -n "$cur" ] && [ "$cur" != "$want" ] || return 0
  mkdir -p "$BACKUP_DIR"   # 바꾸기 바로 전 것과, 처음 바꾸기 전 원본을 남겨요
  [ -f "$BACKUP_DIR/Common.json.original" ] || cp -p "$f" "$BACKUP_DIR/Common.json.original"
  cp -p "$f" "$BACKUP_DIR/Common.json.before-lang"
  # perl은 파일 끝 줄바꿈 유무까지 그대로 둬요 (이 파일은 줄바꿈 없이 끝나요)
  perl -0777 -pe 's/("140000":\{\s*"value":\s*)\d+/${1}'"$want"'/' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
  echo "game_lang_applied=$code"
}
on_battery() { pmset -g batt 2>/dev/null | head -1 | grep -q "'Battery Power'"; }
# 게임시작 직전: 배터리면 ‘조용히’로 바꾸고 원래 설정을 떠 둬요. 전원을 다시 꽂고 켜면 그 설정으로 되돌려요 (power_preset=1)
power_preset() {
  [ "$(setting power_preset)" = 1 ] && [ -f "$(gus_file)" ] || return 0
  if on_battery; then
    [ -f "$POWER_MARK" ] && return 0
    local id; id="$( (config_backup battery) 2>/dev/null | sed -n 's/^backup=//p')" || id=""
    [ -n "$id" ] || return 0
    preset_write quiet && echo "$id" > "$POWER_MARK" && echo "$(fmt "배터리라서 그래픽을 ‘조용히’로 켜요. 전원을 연결하고 켜면 원래대로 돌아가요.")"
  elif [ -f "$POWER_MARK" ]; then
    local id; id="$(cat "$POWER_MARK")"
    if ( preset_restore "$id" ) >/dev/null 2>&1; then echo "$(fmt "전원이 연결되어 그래픽 설정을 원래대로 되돌렸어요.")"; fi
    rm -f "$POWER_MARK"
  fi
  return 0
}

# ---------- 플레이 기록 · 멈춤 감지 · 게임 모드 ----------
# play가 게임을 켜면 감시꾼(play-watch)이 뒤에서 따로 돌아요. 런처를 꺼도 계속 돌고, 게임이 꺼지면 같이 끝나요.
#   playtime/sessions.log  끝난 판마다 "<시작> <끝>" (epoch 초)
#   playtime/open          지금 판 "<시작> <마지막으로 본 때>" (감시꾼이 죽으면 이 값으로 닫아요)
#   playtime/hung          게임이 멈춘 것 같을 때 "<때> <보고서 파일>"
#   playtime/auto-quit     멈춘 게임을 자동으로 끈 마지막 때
PLAY_DIR="$APP_HOME/playtime"
PLAY_LOG="$PLAY_DIR/sessions.log"
PLAY_OPEN="$PLAY_DIR/open"
HUNG_FLAG="$PLAY_DIR/hung"
AUTOQUIT_FLAG="$PLAY_DIR/auto-quit"
WATCH_PID="$PLAY_DIR/watch.pid"
GM_FORCED="$PLAY_DIR/game-mode-forced"
HANG_CPU=2          # 게임 프로세스 CPU가 이보다 낮고 (코어 하나 기준 %)
HANG_QUIET=30       # 게임 로그가 이만큼(초) 조용한 채로
HANG_CHECKS=10      # 3초마다 재서 이만큼 이어지면 멈춘 걸로 봐요 (게임 창이 맨 앞일 때만 세요)
HANG_QUIT_AFTER=60  # 자동 종료를 켜 두면 멈춘 뒤 이만큼(초) 더 기다렸다가 꺼요

# macOS 게임 모드: 전체 화면 게임이면 macOS가 알아서 켜지만, Wine 게임은 못 알아볼 때가 많아요.
# Xcode에 든 gamepolicyctl로 게임하는 동안만 강제로 켜고, 끝나면 자동으로 돌려놔요.
gamepolicyctl_bin() {
  local c d
  d="$(xcode-select -p 2>/dev/null || true)"
  for c in "$d/usr/bin/gamepolicyctl" /Applications/Xcode.app/Contents/Developer/usr/bin/gamepolicyctl \
           /Applications/Xcode*.app/Contents/Developer/usr/bin/gamepolicyctl "$HOME"/Applications/Xcode*.app/Contents/Developer/usr/bin/gamepolicyctl; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 0
}
game_mode_force_begin() {
  local g; g="$(gamepolicyctl_bin)"; [ -n "$g" ] || return 0
  # 표시를 먼저 남겨요. 명령이 오류 코드를 내도 게임 모드가 고정됐을 수 있어서, 게임이 끝나면 언제나 자동으로 돌려놔요
  # (고정된 채로 남으면 Spotlight 색인도 멈춰요).
  mkdir -p "$PLAY_DIR"; touch "$GM_FORCED"
  "$g" game-mode set on >/dev/null 2>&1 || true
  return 0
}
game_mode_force_end() {
  [ -f "$GM_FORCED" ] || return 0
  local g; g="$(gamepolicyctl_bin)"
  if [ -n "$g" ]; then "$g" game-mode set auto >/dev/null 2>&1 || true; fi
  rm -f "$GM_FORCED"
}

watch_alive() { pid_file_alive "$WATCH_PID"; }
watch_start() {
  watch_alive && return 0
  mkdir -p "$PLAY_DIR"
  SILVER_UI=0 nohup /bin/bash "${BASH_SOURCE[0]}" play-watch >/dev/null 2>&1 &
  return 0
}
play_session_close() { # 열린 판을 기록으로 옮겨요
  local s="" e=""
  [ -f "$PLAY_OPEN" ] || return 0
  read -r s e < "$PLAY_OPEN" || true
  if [[ "$s" =~ ^[0-9]+$ ]] && [[ "$e" =~ ^[0-9]+$ ]] && [ "$e" -gt "$s" ]; then printf '%s %s\n' "$s" "$e" >> "$PLAY_LOG"; fi
  rm -f "$PLAY_OPEN"
}
play_close_stale() { # 감시꾼 없이 열려 있는 판: 게임이 돌면 감시꾼을 다시 붙이고, 아니면 닫아요
  [ -f "$PLAY_OPEN" ] || return 0
  watch_alive && return 0
  if game_up; then watch_start; else play_session_close; rm -f "$HUNG_FLAG"; game_mode_force_end; fi
  return 0
}
game_pid() { # 게임 창을 가진 프로세스 (Shipping exe, 없으면 맨 위 exe)
  local p
  p="$(pgrep -f 'SilverPalaceClient-Win64-Shipping\.exe' 2>/dev/null | head -1 || true)"
  [ -n "$p" ] || p="$(pgrep -f 'SilverPalaceClient\.exe' 2>/dev/null | head -1 || true)"
  echo "$p"
}
# 게임 프로세스가 뜬 지 몇 초 됐나요 (없으면 0). ps의 etime은 [[일-]시:]분:초예요.
game_age() {
  local p; p="$(game_pid)"
  [ -n "$p" ] || { echo 0; return 0; }
  ps -o etime= -p "$p" 2>/dev/null | awk -F'[-:]' '{ n = NF; s = $n + 60 * $(n-1); if (n > 2) s += 3600 * $(n-2); if (n > 3) s += 86400 * $(n-3); print s + 0; f = 1 } END { if (!f) print 0 }'
}
front_pid() { lsappinfo info -only pid "$(lsappinfo front 2>/dev/null)" 2>/dev/null | awk -F= '{gsub(/[^0-9]/, "", $2); print $2; exit}' || true; }
game_log() { # 게임(언리얼)이 쓰는 로그 가운데 가장 최근 것
  local d f t bt=0 best=""
  for d in "$(game_dir)/SilverPalace/Saved/Logs" "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved/Logs; do
    [ -d "$d" ] || continue
    for f in "$d"/*.log; do
      [ -f "$f" ] || continue
      t="$(stat -f%m "$f" 2>/dev/null || echo 0)"
      if [ "$t" -gt "$bt" ]; then bt=$t; best="$f"; fi
    done
  done
  echo "$best"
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
cmd_play_watch() {
  local i now start="" seen="" hb=0 pid cpu lg t quiet low=0 hung=0 hung_at=0 fp bg=0 want
  mkdir -p "$PLAY_DIR"
  if watch_alive && [ "$(cat "$WATCH_PID")" != "$$" ]; then return 0; fi
  echo $$ > "$WATCH_PID"
  # 공식 실행기를 거치면 게임 창이 뜨기까지 몇 분 걸려요
  for i in $(seq 120); do game_up && break; sleep 3; done
  if ! game_up; then play_session_close; rm -f "$WATCH_PID"; return 0; fi
  now="$(date +%s)"
  [ -f "$PLAY_OPEN" ] && read -r start seen < "$PLAY_OPEN" || true
  [[ "$start" =~ ^[0-9]+$ ]] || start=$now
  echo "$start $now" > "$PLAY_OPEN"; hb=$now
  rm -f "$HUNG_FLAG"
  if [ "$(setting game_mode_force)" = 1 ]; then game_mode_force_begin; fi
  while game_up; do
    sleep 3
    now="$(date +%s)"
    if [ $((now - hb)) -ge 30 ]; then
      echo "$start $now" > "$PLAY_OPEN"; hb=$now
      # 숨긴 공식 실행기는 게임 창이 뜨고 곧 꺼요 (launcher-close-soon). 여기서는 30초마다 다시 봐서, 게임 창이 늦게
      # 떴거나 그 뒤에 새로 뜬 실행기도 끄거나, 끄지 않는 설정이면 백그라운드 우선순위로 낮춰요. 게임은 창이 뜬 뒤에는
      # 실행기 없이도 계속 돌아요.
      want="$(launcher_after_game)"
      if [ $want = 1 ] || [ $bg = 1 ]; then launcher_bg $want; bg=$want; fi
    fi
    pid="$(game_pid)"; [ -n "$pid" ] || continue
    cpu="$(ps -o %cpu= -p "$pid" 2>/dev/null | tr -d ' ' || true)"; cpu="${cpu%%.*}"; [[ "$cpu" =~ ^[0-9]+$ ]] || cpu=100
    quiet=1; lg="$(game_log)"
    if [ -n "$lg" ]; then t="$(stat -f%m "$lg" 2>/dev/null || echo 0)"; [ $((now - t)) -ge $HANG_QUIET ] || quiet=0; fi
    fp="$(front_pid)"
    # 게임 창이 뒤에 있으면 일부러 쉬는 걸 수 있어서, 처음 멈춤은 게임이 맨 앞일 때만 세요
    if [ "$cpu" -lt $HANG_CPU ] && [ $quiet = 1 ] && { [ $hung = 1 ] || [ "$fp" = "$pid" ]; }; then
      low=$((low + 1))
    else
      low=0; if [ $hung = 1 ]; then hung=0; rm -f "$HUNG_FLAG"; fi
    fi
    if [ $hung = 0 ] && [ $low -ge $HANG_CHECKS ]; then hung=1; hung_at=$now; hang_mark "$pid" "$cpu" "$lg"; fi
    if [ $hung = 1 ] && [ "$(setting auto_quit)" = 1 ] && [ $((now - hung_at)) -ge $HANG_QUIT_AFTER ]; then
      echo "$now" > "$AUTOQUIT_FLAG"
      wserver -k 2>/dev/null || true
      break
    fi
  done
  echo "$start $(date +%s)" > "$PLAY_OPEN"; play_session_close
  rm -f "$HUNG_FLAG"
  if [ $bg = 1 ]; then launcher_bg 0; fi
  game_mode_force_end
  rm -f "$WATCH_PID"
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
midnight() { date -j -f '%Y%m%d%H%M%S' "$(date +%Y%m%d)000000" +%s 2>/dev/null || date -d "$(date +%Y-%m-%d)" +%s; }
cmd_playtime() { # 모두, 오늘, 최근 7일, 판 수, 마지막 판 (초)
  local now t0
  play_close_stale
  now="$(date +%s)"; t0="$(midnight)"
  { cat "$PLAY_LOG" 2>/dev/null || true; awk -v n="$now" '{print $1, n; exit}' "$PLAY_OPEN" 2>/dev/null || true; } |
    awk -v t0="$t0" -v w0="$((now - 7 * 86400))" '
      $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && $2 > $1 {
        tot += $2 - $1; n++
        s = ($1 > t0 ? $1 : t0); if ($2 > s) today += $2 - s
        s = ($1 > w0 ? $1 : w0); if ($2 > s) week += $2 - s
        if ($2 > le) { le = $2; ld = $2 - $1 }
      }
      END { printf "playtime_total=%d\nplaytime_today=%d\nplaytime_week=%d\nplaytime_sessions=%d\nplaytime_last=%d %d\n", tot, today, week, n, le, ld }'
}

# ---------- 문제 보고서 ----------
# GitHub 이슈에 붙일 보고서를 영어로 만들어요. 개인 정보(이메일, 사용자 이름, 홈 폴더, -Key 같은 실행 토큰, 긴 토큰)는 가려요.
REDACT_SED='s/(-[Kk][Ee][Yy][=:])[^[:space:]"&;,]+/\1<hidden>/g
s/([Bb][Ee][Aa][Rr][Ee][Rr][[:space:]]+)[^[:space:]"]+/\1<hidden>/g
s/(([Tt][Oo][Kk][Ee][Nn]|[Tt][Ii][Cc][Kk][Ee][Tt]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Ss][Ii][Gg][Nn][Aa][Tt][Uu][Rr][Ee]|[Ss][Ee][Ss][Ss][Ii][Oo][Nn][A-Za-z_]*)"?[[:space:]]*[=:][[:space:]]*"?)[^[:space:]"&;,]+/\1<hidden>/g
s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z][A-Za-z]+/<email>/g
s/[A-Za-z0-9+=_-]{40,}/<blob>/g'
redact() {
  R_HOME="$HOME" R_USER="$(id -un 2>/dev/null || true)" R_FULL="$(id -F 2>/dev/null || true)" awk '
    function rep(s, a, b,   i, out, ls, la) {   # 대소문자 없이 a를 b로 (정규식 아님)
      if (length(a) < 2) return s
      out = ""; la = tolower(a)
      while ((i = index(tolower(s), la)) > 0) { out = out substr(s, 1, i - 1) b; s = substr(s, i + length(a)) }
      return out s
    }
    {
      $0 = rep($0, ENVIRON["R_HOME"], "~")
      if (length(ENVIRON["R_FULL"]) >= 2) $0 = rep($0, ENVIRON["R_FULL"], "<name>")
      u = ENVIRON["R_USER"]
      if (u != "") { $0 = rep($0, "/Users/" u, "/Users/<user>"); $0 = rep($0, "users/" u, "users/<user>"); $0 = rep($0, "users\\" u, "users\\<user>") }
      print
    }' | sed -E "$REDACT_SED"
}
report_tail() { # <제목> <파일> [줄 수]
  [ -n "$2" ] && [ -f "$2" ] || return 0
  printf '\n### %s (%s)\n```\n' "$1" "$(basename "$2")"
  tail -n "${3:-40}" "$2" | tr -d '\r' | LC_ALL=C cut -c1-400
  printf '```\n'
}
newest() { ls -t "$@" 2>/dev/null | head -1 || true; }
cmd_report() { # [--app <런처 앱>]  logs/report-*.txt를 만들고 report=<경로>를 찍어요
  local app="" f ver gv="" hung="" aq=""
  [ "${1:-}" = --app ] && app="${2:-}"
  mkdir -p "$LOG_DIR"; f="$LOG_DIR/report-$(date +%Y%m%d-%H%M%S).txt"
  ver="?"; [ -n "$app" ] && ver="$(plist_get "$app" CFBundleShortVersionString)"
  gv="$(find "$(game_dir)" -maxdepth 4 -path '*Saved/Version/Version.txt' 2>/dev/null | head -1 || true)"
  [ -n "$gv" ] && gv="$(head -c 40 "$gv" | tr -d '\r\n')"
  [ -f "$HUNG_FLAG" ] && hung="$(cut -d' ' -f2- "$HUNG_FLAG")"
  [ -f "$AUTOQUIT_FLAG" ] && aq="$(date -r "$(cat "$AUTOQUIT_FLAG")" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"
  {
    # 무슨 일이 있었는지, 다시 생기게 하는 법, 언제는 앱의 문제 보고 창이 GitHub 이슈 양식(.github/ISSUE_TEMPLATE/bug_report.yml)
    # 칸으로 따로 물어요. 이 파일은 그 양식의 'Launcher report' 칸에 들어가요.
    echo "### Environment"
    echo "- Launcher: v${ver:-?}"
    echo "- macOS: $(sw_vers -productVersion 2>/dev/null || echo '?') ($(sw_vers -buildVersion 2>/dev/null || echo '?'))"
    echo "- Mac: $(sysctl -n hw.model 2>/dev/null || echo '?'), $(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo '?'), $(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 )) GB"
    echo "- Rosetta: $(/usr/bin/pgrep -q oahd 2>/dev/null && echo running || echo 'not running')"
    echo "- Wine runtime: $(runtime_active | grep . || echo none) ($([ -x "$WINE_DIR/bin/wine" ] && w --version 2>/dev/null || echo 'not installed'))"
    echo "- Runtime info: $(tr '\n' ' ' < "$WINE_DIR/.silver-wine" 2>/dev/null || echo none)"
    echo "- Graphics: $(engine_current), D3DMetal $(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo 'not imported')"
    echo "- ACE patches: $(ace_builtin && echo built-in || echo 'not in this runtime')"
    echo "- Game version: ${gv:-unknown}"
    echo "- Game exe: $([ -f "$(exe_of game)" ] && echo found || echo 'not found'), official launcher: $([ -f "$(exe_of launcher)" ] && echo found || echo 'not found')"
    echo "- Data folder: $([ -L "$APP_HOME" ] && echo "moved ($(fs_type "$(home_real)"))" || echo default)"
    echo "- Settings: $(cmd_settings | tr '\n' ' ')"
    echo
    echo "### State"
    echo "- Game running: $(game_up && echo yes || echo no), official launcher running: $(launcher_up && echo yes || echo no)"
    echo "- Hang detected: ${hung:+yes, see $(basename "$hung")}${hung:-no}"
    echo "- Last auto quit: ${aq:-never}"
    echo "- Download: $(cmd_download_status 2>/dev/null | awk -F= '$1=="state" || $1=="gb" || $1=="last_result" {printf "%s=%s ", $1, $2}')"
    report_tail "Hang report" "$hung" 30
    report_tail "Launcher play log" "$(newest "$LOG_DIR"/play-*.log)" 30
    report_tail "Official launcher log" "$(newest "$LOG_DIR"/launcher-*.log)" 20
    report_tail "Game log" "$(game_log)" 60
  } 2>/dev/null | redact > "$f"
  echo "report=$f"
}

# ---------- 정리 · 지우기 ----------
CLEAN_ITEMS="logs runtime temp crashes update"
clean_paths() { # <항목> → 지울 경로 (한 줄에 하나)
  case "$1" in
    logs) log_candidates ;;   # 아직 쓰는 로그와 알리고 있는 멈춤 보고서는 빼요
    runtime) # 받아 둔 압축 파일, 예전 판이 쉬게 둔 다른 Wine, 따로 받던 ACE 모듈, 끊긴 설치가 남긴 임시 폴더
      find "$CACHE_DIR" -maxdepth 1 -type f \( -name '*.tar.xz' -o -name '*.tar.gz' \) 2>/dev/null || true
      ls -d "$RUNTIMES_DIR" "$ENGINE_DIR/ace" "$APP_HOME"/.runtime-new.* "$APP_HOME/.runtime-old" 2>/dev/null || true ;;
    temp) ls -d "$DRIVE_C"/users/*/AppData/Local/Temp/* "$DRIVE_C"/users/*/Temp/* "$DRIVE_C"/windows/temp/* \
            "$INSTALLER_DIR" 2>/dev/null ;;
    crashes) ls -d "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved/Crashes/* "$(game_dir)"/SilverPalace/Saved/Crashes/* \
               "$DRIVE_C"/users/*/AppData/Local/CrashDumps/* 2>/dev/null ;;
    update) [ -d "$UPDATE_DIR" ] && echo "$UPDATE_DIR" ;;
  esac
  return 0
}
kb_of() { du -sk "$@" 2>/dev/null | awk '{s += $1} END {print s + 0}'; }
paths_kb() { local p k=0; while IFS= read -r p; do [ -e "$p" ] && k=$((k + $(kb_of "$p"))); done; echo "$k"; }
cmd_cleanup() { # [--apply <항목,항목>]   항목: logs runtime temp crashes update
  local apply="" n kb total=0 p real
  if [ "${1:-}" = --apply ]; then
    apply=",${2:?지울 항목을 주세요},"
    wine_idle || die "게임과 공식 실행기를 끈 뒤에 정리해 주세요."
  fi
  real="$(home_real)"
  for n in $CLEAN_ITEMS; do
    kb="$(clean_paths "$n" | paths_kb)"
    if [ -z "$apply" ]; then echo "cleanup=$n|$((kb * 1024))"; continue; fi
    case "$apply" in *",$n,"*) ;; *) continue ;; esac
    while IFS= read -r p; do
      case "$p" in "$APP_HOME"/?*|"$real"/?*|"$UPDATE_DIR") rm -rf "$p" ;; esac
    done < <(clean_paths "$n")
    echo "cleaned=$n|$((kb * 1024))"; total=$((total + kb))
  done
  if [ -n "$apply" ]; then echo "freed=$((total * 1024))"; fi
  return 0
}
cmd_uninstall() { # --keep-game | --all
  local mode="${1:-}" real
  case "$mode" in --keep-game|--all) ;; *) die "uninstall 뒤에 --keep-game 또는 --all을 주세요." ;; esac
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 지워 주세요."
  real="$(home_real)"
  # 엉뚱한 폴더를 지우지 않도록 이름을 한 번 더 봐요
  [ "$(basename "$real")" = "Silver Palace Launcher" ] || die "데이터 폴더 이름이 예상과 달라서 지우지 않았어요: %s" "$real"
  if [ -f "$WATCH_PID" ]; then kill "$(cat "$WATCH_PID")" 2>/dev/null || true; fi
  if [ -f "$KEEPER_PID" ]; then kill "$(cat "$KEEPER_PID")" 2>/dev/null || true; fi
  game_mode_force_end
  rm -rf "$HOME/Library/Caches/$LAUNCHER_ID"
  if [ "$mode" = --all ]; then
    say "게임과 런처 데이터를 모두 지워요"
    if [ -d "$real" ]; then rm -rf "$real"; fi
    if [ -L "$APP_HOME" ]; then rm -f "$APP_HOME"; fi
    echo "uninstalled=all"
  else
    say "게임은 두고 런처 데이터만 지워요"
    home_missing && die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")"
    rm -rf "$WINE_DIR" "$RUNTIMES_DIR" "$ENGINE_DIR" "$CACHE_DIR" "$LOG_DIR" "$SETTINGS" "$APP_HOME/exes.conf" \
      "$KEEPER_PID" "$SHOW_FLAG" "$LAUNCHER_STALE" "$WARM_FLAG" "$PAUSED_FLAG" "$APP_HOME"/.runtime-new.* "$APP_HOME/.runtime-old"
    echo "게임과 공식 실행기는 여기에 남겨 뒀어요: $PREFIX"
    echo "uninstalled=keep-game"
  fi
}

# ---------- 데이터 폴더 옮기기 ----------
# 게임(약 42GB)이 든 데이터 폴더를 외장 SSD 같은 다른 디스크로 옮기고, 원래 자리에는 그곳을 가리키는 링크를 둬요.
home_real() { (cd "$APP_HOME" 2>/dev/null && pwd -P) || echo "$APP_HOME"; }
re_escape() { printf '%s' "$1" | sed 's/[][\.*^$+?(){}|]/\\&/g'; }
wine_running() { # 이 런처의 Wine(wineserver)이 떠 있나요? 데이터 폴더를 옮겼으면 진짜 경로로도 찾아요
  local a b
  a="$(re_escape "$WINE_DIR")"; b="$(re_escape "$(home_real)/wine")"
  pgrep -f "($a|$b)/(lib/wine/\.\./\.\./)?bin/wineserver" >/dev/null 2>&1
}
home_missing() { [ -L "$APP_HOME" ] && [ ! -d "$APP_HOME" ]; }
mount_of() { df -P "$1" 2>/dev/null | awk 'NR == 2 {for (i = 6; i <= NF; i++) printf "%s%s", (i > 6 ? " " : ""), $i}'; }
fs_type() { # apfs, hfs, exfat, msdos, ...
  local m; m="$(mount_of "$1")"
  /sbin/mount 2>/dev/null | M=" on $m (" awk '{ i = index($0, ENVIRON["M"]); if (i) { s = substr($0, i + length(ENVIRON["M"])); sub(/[,)].*/, "", s); print s; exit } }' || true
}
vol_name() {
  local m; m="$(mount_of "$1")"
  case "$m" in
    /Volumes/*) basename "$m" ;;
    *) diskutil info "$m" 2>/dev/null | awk -F': +' '/Volume Name:/ {print $2; exit}' || true ;;
  esac
}
# <경로>가 있는 볼륨의 남은 공간 (바이트). 아직 없는 경로는 있는 윗 폴더로 재요 (외장 디스크로 옮긴 데이터 폴더의
# 링크는 df가 따라가요). 지워도 되는 스냅숏 같은 공간은 치지 않아요: Wine 안의 공식 실행기가 보는 값(statfs)과 같아야 해요.
# df는 장치 이름에 빈칸이 있어도 되게, 사용률(%) 칸 바로 앞 칸을 읽어요.
free_bytes() { # <경로>
  local p="$1"
  while [ ! -d "$p" ] && [ "$p" != / ] && [ "$p" != . ]; do p="$(dirname "$p")"; done
  df -Pk "$p" 2>/dev/null | awk 'NR == 2 { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+%$/) { print $(i - 1) * 1024; exit } }'
}
used_kb() { df -Pk "$1" 2>/dev/null | awk 'NR == 2 {print $3 + 0}'; }
cmd_home_info() {
  local real; real="$(home_real)"
  echo "home=$APP_HOME"
  echo "home_real=$real"
  echo "home_moved=$([ -L "$APP_HOME" ] && echo 1 || echo 0)"
  if home_missing; then echo "home_missing=1"; return 0; fi
  echo "home_missing=0"
  echo "home_bytes=$(( $(kb_of "$real") * 1024 ))"
  echo "home_free=$(free_bytes "$real")"
  echo "home_volume=$(vol_name "$real")"
  echo "home_fs=$(fs_type "$real")"
}
tree_sig() { # <폴더> → "<파일 수> <링크 수> <파일 크기 합>"
  local files links bytes
  files="$(find "$1" -type f 2>/dev/null | wc -l | tr -d ' ')"
  links="$(find "$1" -type l 2>/dev/null | wc -l | tr -d ' ')"
  bytes="$(find "$1" -type f -print0 2>/dev/null | xargs -0 stat -f%z 2>/dev/null | awk '{s += $1} END {printf "%.0f", s}')"
  echo "$files $links $bytes"
}
copy_progress() { # <원본> <대상> <원본 KB>
  local pid u0 u pct last=-1 total="$3" vol
  vol="$(dirname "$2")"; u0="$(used_kb "$vol")"
  ditto "$1" "$2" & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 2
    u="$(used_kb "$vol")"; pct=$(( (u - u0) * 100 / (total > 0 ? total : 1) ))
    [ $pct -gt 99 ] && pct=99; [ $pct -lt 0 ] && pct=0
    if [ "$pct" != "$last" ]; then
      progress "$pct" "데이터 옮기기 (%s/%s GB)" "$(( (u - u0) / 1048576 ))" "$(( total / 1048576 + 1 ))"; last=$pct
    fi
  done
  wait "$pid"
}
cmd_move_home() { # <옮길 곳(폴더)> | --internal
  local dest="${1:?옮길 곳(폴더)을 주세요}" real target tmp parent fs need free old
  home_missing && die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")"
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 옮겨 주세요."
  [ -d "$APP_HOME" ] || die "옮길 데이터 폴더가 아직 없어요."
  real="$(home_real)"
  if [ "$dest" = --internal ]; then
    [ -L "$APP_HOME" ] || { echo "이미 이 맥 안에 있어요."; echo "moved=$APP_HOME"; return 0; }
    target="$APP_HOME"; parent="$(dirname "$APP_HOME")"; tmp="$APP_HOME.moving"
  else
    [ -d "$dest" ] || die "폴더가 없어요: %s" "$dest"
    dest="$(cd "$dest" && pwd -P)"
    target="$dest/Silver Palace Launcher"; parent="$dest"; tmp="$target.moving"
    [ "$target" != "$real" ] || { echo "이미 그곳에 있어요."; echo "moved=$target"; return 0; }
    case "$dest/" in "$real"/*) die "데이터 폴더 안으로는 옮길 수 없어요." ;; esac
    [ ! -e "$target" ] || die "그곳에 이미 '%s' 폴더가 있어요. 치우거나 다른 곳을 골라 주세요." "Silver Palace Launcher"
  fi
  fs="$(fs_type "$parent")"
  case "$fs" in apfs|hfs) ;; *) die "이 디스크(%s)로는 옮길 수 없어요. APFS나 Mac OS 확장으로 포맷한 디스크를 골라 주세요." "${fs:-?}" ;; esac
  [ -w "$parent" ] || die "그곳에 쓸 수 없어요: %s" "$parent"
  if [ "$(mount_of "$real")" = "$(mount_of "$parent")" ]; then
    # 같은 디스크면 이름만 바꿔요
    say "데이터 폴더 옮기기"
    if [ "$dest" = --internal ]; then rm -f "$APP_HOME"; mv "$real" "$APP_HOME"
    else mv "$real" "$target"; [ -L "$APP_HOME" ] && rm -f "$APP_HOME"; ln -s "$target" "$APP_HOME"; fi
  else
    need="$(kb_of "$real")"; free="$(free_bytes "$parent")"; free=$(( ${free:-0} / 1024 ))
    [ "$free" -gt $((need + 1048576)) ] || die "공간이 모자라요: %s GB가 필요한데 %s GB 남았어요." "$(( (need + 1048576) / 1048576 + 1 ))" "$((free / 1048576))"
    say "데이터 폴더 옮기기"
    rm -rf "$tmp"
    copy_progress "$real" "$tmp" "$need" || { rm -rf "$tmp"; die "복사하지 못했어요. 원래 자리는 그대로예요."; }
    say "옮긴 내용 확인"
    [ "$(tree_sig "$real")" = "$(tree_sig "$tmp")" ] || { rm -rf "$tmp"; die "복사한 내용이 원본과 달라서 그만뒀어요. 원래 자리는 그대로예요."; }
    if [ "$dest" = --internal ]; then
      rm -f "$APP_HOME"; mv "$tmp" "$APP_HOME"; old="$real"
    else
      mv "$tmp" "$target"
      if [ -L "$APP_HOME" ]; then rm -f "$APP_HOME"; old="$real"; else mv "$APP_HOME" "$APP_HOME.old"; old="$APP_HOME.old"; fi
      ln -s "$target" "$APP_HOME"
    fi
    say "예전 자리 비우기"
    rm -rf "$old"
  fi
  progress 100 "데이터 옮기기"
  echo "moved=$(home_real)"
}

# ---------- 런처 업데이트 ----------
# 이 저장소의 GitHub 릴리스(태그 vX.Y.Z, 첨부 SilverPalaceLauncher.zip)에서 새 런처를 받아 바꿔요.
#   check-update --app <런처 .app>               update=<새 버전|none|unknown>
#   self-update --app <런처 .app> [--wait-pid <pid>]
# zip은 GitHub가 계산한 sha256(digest)으로 확인하고, 번들 ID·버전·코드 서명을 본 뒤에 바꿔요.
# --wait-pid가 있으면 런처가 꺼질 때까지 기다렸다가 바꾸고 다시 열어요. 결과는 update-result로 읽어요.
UPDATE_REPO="SELCORE/silver-palace-launcher"
UPDATE_ASSET="SilverPalaceLauncher.zip"
LAUNCHER_ID="io.github.selcore.silverpalace-launcher"
UPDATE_DIR="$HOME/Library/Caches/$LAUNCHER_ID/update"
PREV_DIR="$HOME/Library/Caches/$LAUNCHER_ID/previous"   # 업데이트 전 런처 (되돌리기용, 하나만)

version_newer() { # <a> <b>: a가 b보다 새 버전이면 참
  local IFS=. i x y; local -a a b
  read -ra a <<< "$1"; read -ra b <<< "$2"
  for i in 0 1 2 3; do
    x="${a[i]:-0}"; y="${b[i]:-0}"; x="${x%%[!0-9]*}"; y="${y%%[!0-9]*}"
    [ "$((10#${x:-0}))" -gt "$((10#${y:-0}))" ] && return 0
    [ "$((10#${x:-0}))" -lt "$((10#${y:-0}))" ] && return 1
  done
  return 1
}
plist_get() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true; }
latest_release() { # → "<버전> <sha256> <주소>"
  local j tag i=0 n d="" u=""
  j="$(mktemp)"
  curl -fsSL --retry 2 --connect-timeout 10 --max-time 30 -A "Mozilla/5.0" -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/$UPDATE_REPO/releases/latest" -o "$j" || { rm -f "$j"; return 1; }
  tag="$(plutil -extract tag_name raw -o - "$j" 2>/dev/null)" || { rm -f "$j"; return 1; }
  while n="$(plutil -extract "assets.$i.name" raw -o - "$j" 2>/dev/null)"; do
    if [ "$n" = "$UPDATE_ASSET" ]; then
      d="$(plutil -extract "assets.$i.digest" raw -o - "$j" 2>/dev/null || true)"
      u="$(plutil -extract "assets.$i.browser_download_url" raw -o - "$j" 2>/dev/null || true)"; break
    fi
    i=$((i + 1))
  done
  rm -f "$j"
  [ -n "$u" ] && [[ "$d" == sha256:* ]] || return 1
  echo "${tag#v} ${d#sha256:} $u"
}
cmd_check_update() { # [--app <앱>]
  local app="" cur info ver sha url
  [ "${1:-}" = --app ] && app="${2:-}"
  cur=""; [ -n "$app" ] && cur="$(plist_get "$app" CFBundleShortVersionString)"
  echo "current=${cur:-?}"
  info="$(latest_release)" || { echo "update=unknown"; return 0; }
  read -r ver sha url <<< "$info"
  if version_newer "$ver" "${cur:-0}"; then echo "update=$ver"; else echo "update=none"; fi
}
write_update_finisher() { # <작업 폴더>
  cat > "$1/finish.sh" <<'FINISH'
#!/bin/bash
# 런처가 꺼지길 기다렸다가 같은 폴더 안에서 이름만 바꿔 갈아 끼워요. 실패하면 원래 앱으로 되돌려요.
#   kind=update: 받은 새 런처로 바꾸고, 지금 런처는 <prev>에 남겨 둬요 (되돌리기용)
#   kind=back:   <prev>에 남겨 둔 이전 런처로 되돌려요 (지금 런처는 지워요)
dir="$1" app="$2" ver="$3" pid="$4" relaunch="$5" kind="${6:-update}" prev="${7:-}" from="${8:-}"
parent="$(dirname "$app")"
if [ "$kind" = back ]; then new="$prev/Silver Palace Launcher.app"; else new="$dir/new/Silver Palace Launcher.app"; fi
stage_new="$parent/.Silver Palace Launcher.update-new.app" stage_old="$parent/.Silver Palace Launcher.update-old.app"
result() { printf '%s\n' "$*" > "$dir/result"; echo "$*"; }
undo_new() { if [ "$kind" = back ]; then mv "$stage_new" "$new" 2>/dev/null || rm -rf "$stage_new"; else rm -rf "$stage_new"; fi; }
if [ -n "$pid" ]; then for _ in $(seq 1 600); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done; fi
rm -rf "$stage_new" "$stage_old" 2>/dev/null
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  result "fail 런처가 꺼지지 않아서 업데이트를 그만뒀어요."; relaunch=0
elif ! mv "$new" "$stage_new" 2>/dev/null; then
  rm -rf "$stage_new"; result "fail 새 런처를 런처 폴더에 넣지 못했어요."
elif ! mv "$app" "$stage_old" 2>/dev/null; then
  undo_new; result "fail 지금 런처를 옮기지 못했어요."
elif mv "$stage_new" "$app" 2>/dev/null; then
  if [ "$kind" = update ] && [ -n "$prev" ] && rm -rf "$prev" && mkdir -p "$prev" && mv "$stage_old" "$prev/Silver Palace Launcher.app" 2>/dev/null; then :
  else rm -rf "$stage_old" 2>/dev/null || mv "$stage_old" "$HOME/.Trash/Silver Palace Launcher (old).app" 2>/dev/null; fi
  rm -rf "$dir/new"
  if [ "$kind" = back ]; then result "back $ver $from"; else result "ok $ver"; fi
else
  mv "$stage_old" "$app"; undo_new; result "fail 새 런처로 바꾸지 못해서 원래 런처로 되돌렸어요."
fi
[ "$relaunch" = 1 ] && open "$app"
exit 0
FINISH
}
update_args() { # self-update/self-rollback의 --app, --wait-pid를 읽고 확인해서 UA_APP, UA_PID에 둬요
  UA_APP="" UA_PID=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --app) UA_APP="${2:-}"; shift 2 ;;
      --wait-pid) UA_PID="${2:-}"; shift 2 ;;
      *) die "모르는 옵션이에요: %s" "$1" ;;
    esac
  done
  [ -n "$UA_APP" ] && [ -f "$UA_APP/Contents/Info.plist" ] || die "런처 앱 위치를 --app 으로 알려 주세요."
  UA_APP="$(cd "$UA_APP" && pwd -P)"
  [ -z "$UA_PID" ] || [[ "$UA_PID" =~ ^[0-9]+$ ]] || die "--wait-pid 는 숫자예요."
  case "$UA_APP" in */AppTranslocation/*) die "런처를 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요." ;; esac
  case "$(dirname "$UA_APP")" in
    /Applications|"$HOME/Applications") ;;
    *) die "런처가 응용 프로그램 폴더 밖에 있어서 업데이트할 수 없어요. 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요." ;;
  esac
  [ "$(plist_get "$UA_APP" CFBundleIdentifier)" = "$LAUNCHER_ID" ] || die "%s 은 이 런처가 아니에요." "$UA_APP"
  [ -w "$(dirname "$UA_APP")" ] && [ -w "$UA_APP" ] || die "런처가 있는 폴더에 쓸 수 없어요. 릴리스 페이지에서 직접 받아 주세요."
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 업데이트해 주세요."
  return 0
}
cmd_self_update() { # --app <앱> [--wait-pid <pid>]
  local cur info ver sha url got new zip
  update_args "$@"
  cur="$(plist_get "$UA_APP" CFBundleShortVersionString)"

  say "새 런처 찾기"
  info="$(latest_release)" || die "GitHub에서 새 런처를 찾지 못했어요. 잠시 뒤에 다시 해 보세요."
  read -r ver sha url <<< "$info"
  [[ "$ver" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] && [[ "$sha" =~ ^[0-9a-f]{64}$ ]] &&
    [ "$url" = "https://github.com/$UPDATE_REPO/releases/download/v$ver/$UPDATE_ASSET" ] || die "GitHub 릴리스 정보가 예상과 달라요."
  version_newer "$ver" "${cur:-0}" || { echo "이미 최신이에요 (v$cur)."; return 0; }

  say "v%s 받기 (지금 v%s)" "$ver" "$cur"
  rm -rf "$UPDATE_DIR"; mkdir -p "$UPDATE_DIR"; zip="$UPDATE_DIR/$UPDATE_ASSET"
  download "$url" "$zip" "새 런처" || die "새 런처를 받지 못했어요."
  got="$(sha_of "$zip")"
  [ "$got" = "$sha" ] || die "받은 파일이 GitHub에 올라간 파일과 달라요 (sha256)."

  say "새 런처 검사"
  ditto -x -k "$zip" "$UPDATE_DIR/new" || die "zip을 풀지 못했어요."
  rm -f "$zip"
  new="$UPDATE_DIR/new/Silver Palace Launcher.app"
  [ -f "$new/Contents/Info.plist" ] || die "zip 안에 런처 앱이 없어요."
  [ "$(plist_get "$new" CFBundleIdentifier)" = "$LAUNCHER_ID" ] && [ "$(plist_get "$new" CFBundleShortVersionString)" = "$ver" ] ||
    die "zip 안의 앱이 v%s 런처가 아니에요." "$ver"
  codesign --verify --deep --strict "$new" 2>/dev/null || die "새 런처의 코드 서명이 깨져 있어요."
  xattr -dr com.apple.quarantine "$new" 2>/dev/null || true

  write_update_finisher "$UPDATE_DIR"
  if [ -n "$UA_PID" ]; then
    nohup /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$ver" "$UA_PID" 1 update "$PREV_DIR" >/dev/null 2>&1 &
    echo "런처를 껐다가 v$ver 으로 다시 열어요."
    echo "update-ready=$ver"
  else
    /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$ver" "" 0 update "$PREV_DIR"
  fi
}
# 업데이트하기 전 런처는 $PREV_DIR에 하나만 남겨 둬요. 새 버전에 문제가 있으면 그걸로 되돌려요.
prev_version() {
  local pa="$PREV_DIR/Silver Palace Launcher.app"
  [ -f "$pa/Contents/Info.plist" ] && [ "$(plist_get "$pa" CFBundleIdentifier)" = "$LAUNCHER_ID" ] || return 1
  plist_get "$pa" CFBundleShortVersionString
}
cmd_self_rollback() { # --check | --app <앱> [--wait-pid <pid>]
  local pv cur pa="$PREV_DIR/Silver Palace Launcher.app"
  if [ "${1:-}" = --check ]; then echo "rollback=$(prev_version || echo none)"; return 0; fi
  update_args "$@"
  pv="$(prev_version)" || die "되돌릴 이전 런처가 없어요."
  codesign --verify --deep --strict "$pa" 2>/dev/null || die "이전 런처의 코드 서명이 깨져 있어요."
  cur="$(plist_get "$UA_APP" CFBundleShortVersionString)"
  say "v%s로 되돌려요 (지금 v%s)" "$pv" "$cur"
  rm -rf "$UPDATE_DIR"; mkdir -p "$UPDATE_DIR"
  write_update_finisher "$UPDATE_DIR"
  if [ -n "$UA_PID" ]; then
    nohup /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$pv" "$UA_PID" 1 back "$PREV_DIR" "$cur" >/dev/null 2>&1 &
    echo "update-ready=$pv"
  else
    /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$pv" "" 0 back "$PREV_DIR" "$cur"
  fi
}
cmd_update_result() { local f="$UPDATE_DIR/result"; [ -f "$f" ] || return 0; echo "update_result=$(cat "$f")"; rm -f "$f"; }

# 고른 런타임 종류(runtime_flavor)에 맞춰 RUNTIME_* 를 정해요. 저사양이 아직 없으면 기본을 써요.
lite_ready() { [ -n "$LITE_TAG" ] && [ -n "$LITE_NAME" ] && [[ "$LITE_SHA256" =~ ^[0-9a-f]{64}$ ]]; }
runtime_select() {
  if [ "$(setting runtime_flavor)" = lite ] && lite_ready; then
    RUNTIME_TAG="$LITE_TAG"; RUNTIME_NAME="$LITE_NAME"; RUNTIME_SHA256="$LITE_SHA256"; RUNTIME_MB="$LITE_MB"
    RUNTIME_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
  fi
  return 0
}

main() {
  local c="${1:-status}"; shift || true
  runtime_select
  # 데이터 폴더를 외장 디스크로 옮겨 두고 그 디스크를 뺐으면, 고칠 수 있는 명령 말고는 멈춰요
  if home_missing; then
    case "$c" in
      status|home-info|uninstall|check-update|update-result|self-rollback|-h|--help|help) ;;
      *) die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")" ;;
    esac
  fi
  runtime_migrate
  case "$c" in
    setup) cmd_setup ;; install-runtime) cmd_install_runtime "$@" ;; init-prefix) cmd_init_prefix ;;
    gptk-import) cmd_gptk_import "$@" ;; engine) cmd_engine "$@" ;;
    install|install-launcher) cmd_install_launcher "$@" ;; get-game) cmd_get_game "$@" ;; get-installer) cmd_get_installer ;; set-exe) cmd_set_exe "$@" ;; installer-find) installer_find ;;
    open-c) cmd_open_c ;; open-game) cmd_open_game ;;
    check-update) cmd_check_update "$@" ;; self-update) cmd_self_update "$@" ;; update-result) cmd_update_result ;;
    self-rollback) cmd_self_rollback "$@" ;; link-game) cmd_link_game "$@" ;; find-exes) need_prefix; find_exes ;;
    preset) cmd_preset "$@" ;; config-backup) cmd_config_backup "$@" ;; config-backups) cmd_config_backups ;; config-restore) cmd_config_restore "$@" ;;
    probe) cmd_probe "$@" ;; play) cmd_play "$@" ;; stop) cmd_stop ;; repair) cmd_repair ;; status) cmd_status ;; logs) cmd_logs ;;
    download-status) cmd_download_status ;; game-update) cmd_game_update "$@" ;; launcher-keeper) cmd_launcher_keeper ;;
    launcher-window) cmd_launcher_window "$@" ;; launcher-quit) cmd_launcher_quit "$@" ;;
    launcher-warm) cmd_launcher_warm "$@" ;; launcher-close-soon) cmd_launcher_close_soon ;;
    settings) cmd_settings ;; set) cmd_set "$@" ;; get) setting "${1:?}" ;;
    play-watch) cmd_play_watch ;; playtime) cmd_playtime ;; report) cmd_report "$@" ;;
    cleanup) cmd_cleanup "$@" ;; logs-prune) logs_prune ;; uninstall) cmd_uninstall "$@" ;; home-info) cmd_home_info ;; move-home) cmd_move_home "$@" ;;
    wine-terminal) cmd_wine_terminal ;; winecfg) need_prefix; w winecfg ;;
    -h|--help|help) awk 'NR > 1 && /^#/ {sub(/^# ?/, ""); print; next} NR > 1 {exit}' "$0" ;;
    *) die "모르는 명령이에요: %s (./silverctl.sh help)" "$c" ;;
  esac
}
main "$@"
