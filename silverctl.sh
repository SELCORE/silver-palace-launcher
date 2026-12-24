#!/bin/bash
# silverctl: Wine + D3DMetal(또는 DXMT)로 실버 팰리스(PC판)를 Apple Silicon 맥에서 돌리는 런처의 핵심 스크립트.
# 비공식 실험 프로젝트예요. Elementa Games, Epic Games, Apple, CodeWeavers와 관련이 없어요.
#
#   ./silverctl.sh setup                 Wine 런타임 + Windows 환경을 준비해요 (처음 한 번)
#   ./silverctl.sh gptk-import [dmg]     Apple GPTK(Evaluation environment for Windows games)에서 D3DMetal을 가져와요
#   ./silverctl.sh d3dmetal-license [4|3]   이 저장소 릴리스에 올린 D3DMetal의 Apple 사용권을 글로 보여 줘요
#   ./silverctl.sh get-d3dmetal --accept [4|3]   사용권에 동의하고 그 판의 D3DMetal(GPTK redist)을 받아서 가져와요
#                                        (4는 macOS 27부터. 판을 안 주면 이 맥에서 받을 수 있는 가장 새 판)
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
#   ./silverctl.sh check-update --app <앱> | self-update --app <앱> [--wait-pid <pid>] [--prepare|--background|--on-quit]
#                                        런처 업데이트 (GitHub 릴리스, 미리 받아 두기, 창 없이 다시 열기, 앱을 끌 때 바꾸기)
#   ./silverctl.sh self-rollback --check | --app <앱> [--wait-pid <pid>]   업데이트 전 런처로 되돌려요
#   ./silverctl.sh playtime              플레이 시간 (모두, 오늘, 최근 7일)
#   ./silverctl.sh report [--app <앱>]   문제 보고서(영어, 개인 정보 가림)를 logs/report-*.txt로 만들어요
#   ./silverctl.sh cleanup [--apply logs,runtime,temp,crashes,update]   지워도 되는 파일 보기 / 지우기
#   ./silverctl.sh diagnose              한 번에 점검: Wine, 게임 파일, 남은 공간, 공식 실행기 상태 (check=항목|ok/warn/fail|값)
#   ./silverctl.sh logs-prune            로그와 보고서 자동 삭제 (log_keep_days일, log_max_gb GB 넘으면 오래된 것부터)
#   ./silverctl.sh uninstall --keep-game|--all   런처 데이터 지우기 (게임은 두거나 함께)
#   ./silverctl.sh home-info | move-home <폴더>|--internal   데이터 폴더(게임 포함)를 다른 디스크로 옮기거나 되돌려요
#   ./silverctl.sh game-update [--show] [--force]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요 (끝나면 실행기를 꺼요)
#   ./silverctl.sh download-status | download-resume | launcher-window <show|hide|list> | launcher-quit [--warm]
#   ./silverctl.sh preset <quiet|balanced|performance>   게임 그래픽 프리셋 (프레임 제한과 품질 단계만, 게임이 꺼져 있을 때)
#   ./silverctl.sh config-backup [이름] | config-backups | config-restore <id>   게임 설정 파일 백업과 되돌리기
#   ./silverctl.sh repair                고치기: 남은 Wine 프로세스를 끄고, Wine·Windows 환경 설정·그래픽 파일을 다시 맞춰요
#                                        (게임 파일은 건드리지 않아요)
#   ./silverctl.sh memory | gfx-probe    메모리 지킴이가 보는 값 | 게임 없이 그래픽 엔진이 게임에 알려 주는 값 점검 (읽기만 해요)
#   ./silverctl.sh stop | status | logs | settings | set <이름> <값> | wine-terminal | winecfg | open-c | open-game
#
# 앱이 읽는 출력: 'key=value' 상태 줄, '==> 단계' 줄, 'progress=<0~100> <설명>' 진행률 줄
#
# 설정: engine(d3dmetal/dxmt) metalfx(0/1, D3DMetal의 MetalFX로 DLSS) dx(auto/11/12) metal_hud(0/1) retina(0/1) left_cmd_ctrl(0/1) extra_args(예전 게임 인자, 더 이상 쓰지 않아요)
#       game_hangul(0/1, 게임 안 한글 입력) game_mode_force(0/1, Xcode 필요) auto_quit(0/1, 멈춘 게임 자동 종료) tpshell(0/1, 실버 와인)
#       launcher_close(0/1, 게임 창이 뜨면 숨긴 공식 실행기를 꺼요) launcher_bg(0/1, 끄지 않을 때 백그라운드 우선순위로)
#       launcher_warm(0/1, 런처 앱을 열면 공식 실행기를 숨긴 채 미리 켜 둬요)
#       power_preset(0/1, 배터리로 게임을 켜면 그래픽을 ‘조용히’로, 전원을 꽂고 켜면 원래대로)
#       runtime_flavor(standard/lite/arm64, 기본 실버 와인, 저사양 판 또는 로제타 없는 arm64 시험판. 바꾸면 install-runtime으로 그 자리에서 바꿔요)
#       mem_guard(0/1, 게임 창이 뜨기 전에 Wine 메모리가 맥 메모리의 70%를 넘으면 게임을 꺼요. 지금 값은 ./silverctl.sh memory)
#       pad_icons(game/ps/xbox, 게임 안 컨트롤러 버튼 그림. game은 게임 기본으로 두고, ps와 xbox는 그 그림으로 고정해요)
#       web_gpu(0/1, 게임 안 웹 화면(User Center, 로그인 창)을 GPU로 그려요. 0이면 Engine.ini에 r.CEFGPUAcceleration=0을 적어요)
#       metal4(0/1, 기본 0. D3DMetal 4부터 있는 Metal 4 방식. 0이면 D3DM_MTL4=0을 넘겨 Metal 3 방식으로 그려요)
#       raytracing(0/1, 기본 0. 켜면 D3DMetal이 DX12 레이 트레이싱(DXR)을 켜고 게임에 이 맥을 NVIDIA RTX 5090으로 알려요.
#                  게임이 레이 트레이싱 항목을 높은 NVIDIA 카드에서만 보여 줘서예요. ACE가 어떻게 보는지 몰라요)
#       vram_cap(0/1, 기본 0. 켜면 메모리 16GB 이하 맥에서 D3DMetal이 게임에 알려 주는 그래픽 메모리를 맥 메모리의 절반으로 줄여요)
#       wine_log(0/1/2, 진단 기록: 게임을 켤 때 Wine과 DXMT가 하는 일을 실행기 로그에 적어요. 2는 1과 같아요. 느려져요)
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
RUNTIME_TAG="wine-sp15"
RUNTIME_NAME="silver-wine-cx26.3.0-dxmt0.80-sp15"
RUNTIME_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
RUNTIME_SHA256="d0e434c18689c6ea2e5e0b268dfa9e1bb1031130b8f9843ce205812375335a72"
RUNTIME_MB=295   # 받는 크기 (안내 글용)
# 저사양 런타임: 같은 실버 와인에서 덜 쓰는 부분을 덜어 낸 가벼운 판 (설정 runtime_flavor=lite). 체크섬이 비어 있으면
# 아직 없는 거예요. 고르면 Wine 하나를 그 자리에서 바꿔 끼우고, 받은 압축 파일은 cache/에 남아 다시 바꿀 때 써요.
LITE_TAG="wine-sp15-lite"
LITE_NAME="silver-wine-cx26.3.0-dxmt0.80-sp15-lite"
LITE_SHA256="da8e96d7b4df18e88d2ccfc22a92b422a09a22a8b2ad189d3d4b8b452e1ad858"
LITE_MB=56
# arm64 런타임 (시험판, 설정 runtime_flavor=arm64): Wine과 그래픽이 로제타 없이 돌고 게임 코드만 FEX가 옮겨요 (silver-wine 저장소의
# runtime/build-wine-arm64.sh). D3DMetal은 x86_64뿐이라 못 쓰고, 안에 든 DXMT(DX11)와 vkd3d-proton(DX12)으로 그려요.
# 안의 파일이 모두 macOS 27용이라 그보다 낮은 macOS에서는 고를 수 없어요.
ARM64_TAG="wine-arm64-a5"
ARM64_NAME="silver-wine-arm64-mach9-0.8.0-a5"
ARM64_SHA256="77372309327eac6c9ac0e1f0e91aa26db8ec9fadaafeb63c96380ac240ecb4da"   # 비어 있으면 아직 준비 중이에요
ARM64_MB=100
ARM64_MACOS_MIN=27
# D3DMetal (Apple GPTK의 redist 폴더를 고치지 않고 묶은 것 + Apple 사용권). Apple 사용권 2A(iii)/2C가 돈을 받지 않는 배포를
# 허락해서 이 저장소 릴리스에 올려 두고, 사용자가 사용권에 동의하면 받아요. 판마다 한 줄: 버전 태그 압축파일 체크섬 사용권체크섬 MB 최소macOS.
# 체크섬이 비어 있으면 아직 올리지 않은 판이에요. 4(4.0 베타)가 기본이고, 3(3.0)은 고를 수 있어요.
D3DMETAL_RELEASES="
4 d3dmetal-4.0b4 gptk-4.0b4-redist.tar.xz d1584a694ef4b4d77b254f5154af0a71d123597a56562fd02e9598b8c272d713 5abb2d059be217663b00e8fd37e14411d374e11d17e3b744eebd49b8d17118c8 29 27
3 d3dmetal-3.0 gptk-3.0-redist.tar.xz 5a734e119e9f4190ecff42e9af5e7ae9ca3f5e0f151df869d2ced3f940abf130 5abb2d059be217663b00e8fd37e14411d374e11d17e3b744eebd49b8d17118c8 15 15
"
# MetalFX: D3DMetal이 게임에 DLSS를 내놓고 Apple의 MetalFX 업스케일러로 돌려요 (D3DM_ENABLE_METALFX=1). 기본값은 여기 하나예요.
METALFX_DEFAULT=1
# 공식 PC 설치 파일: 공식 사이트(silverpalace.elementagames.com)의 PC 다운로드 단추와 같은 공개 주소예요. 늘 최신 설치
# 파일로 넘겨줘요. 체크섬을 따로 내지 않아서, 받을 때 https, elementagames.com 주소, 크기, Windows 실행 파일 머리를 확인해요.
INSTALLER_URL="https://hestore.elementagames.com/api/he/download?appId=sdk_launchen_prod&source=KHNpZ21vYnx8KQ&platform=global_prod"
# 위 주소(hestore, 아시아에 있는 서버 하나)가 답하지 않을 때 쓰는 공식 CDN(EdgeOne)의 설치 파일 주소. 12/16에 위 주소가 넘겨준 곳이에요.
# 공식 실행기는 깔린 뒤 스스로 업데이트해서, 이 파일이 조금 오래돼도 괜찮아요.
INSTALLER_FALLBACK_URL="https://p7m2vn8h.elementagames.com/lch/9fd4/43bb7281f969496b/cJSm2O2c/SilverPalace_1.2.8_2345.exe"
INSTALLER_DIR="$CACHE_DIR/installer"
# 공식 PC 요구 사양의 저장 공간: 115GB (Windows식 표기라 115GiB로 봐요). 받은 조각 압축과 푼 게임 파일이 잠시 함께
# 놓여서 게임 크기보다 커요. 게임을 처음 받기 전에만 남은 공간을 이것과 견줘요 (앱의 알림 글에도 115GiB가 적혀 있어요).
GAME_SPACE_GIB=115

# D3DMetal로 바꿀 때 갈아 끼우는 Wine 쪽 파일 (GPTK redist의 배치와 같아요)
GFX_DLLS="d3d9 d3d10 d3d10_1 d3d10core d3d11 d3d12 d3d12core dxgi atidxx64 nvapi64 nvngx winemetal"
# 그중 GPTK에 없으면 Wine 원래 파일을 되살려 두는 것: 공식 실행기의 Qt 화면 플러그인(platforms/qwindows.dll)이
# d3d9.dll을 꼭 불러서, 없으면 실행기가 "no Qt platform plugin could be initialized"로 안 켜져요 (D3DMetal 3.0에는 d3d9가 없어요)
GFX_KEEP_WINE="d3d9"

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
die()  { SILVER_ERR="$(SILVER_UI=0 fmt "$@")"; printf '오류: %s\n' "$(fmt "$@")" >&2; exit 1; }
SILVER_ERR=""   # 마지막 오류 문장 (준비가 실패하면 기록에 남겨요: setup_end)
# 작은 글 파일을 통째로 바꿀 때: 표준 입력을 옆 파일에 다 쓴 다음에만 바꿔 넣어요 (디스크가 가득 차도 반쪽 파일이 남지 않아요)
write_file() { # <파일>  실패하면 원래 파일을 그대로 두고 1
  local t="$1.tmp.$$"
  if cat > "$t" 2>/dev/null && mv -f "$t" "$1" 2>/dev/null; then return 0; fi
  rm -f "$t" 2>/dev/null; return 1
}
# 같은 일이지만 글을 만드는 명령이 도중에 죽어도 안 바꿔요 (파이프로 받으면 반쪽 글이 들어와도 끝난 줄 알아요)
write_from() { # <파일> <명령...>
  local f="$1" t="$1.tmp.$$"; shift
  if "$@" > "$t" 2>/dev/null && mv -f "$t" "$f" 2>/dev/null; then return 0; fi
  rm -f "$t" 2>/dev/null; return 1
}
sha_of() { shasum -a 256 "$1" | awk '{print $1}'; }
progress() { local n="$1"; shift; printf 'progress=%s %s\n' "$n" "$(fmt "$@")"; }   # 앱의 진행 막대용
note() { printf '%s\n' "$(fmt "$@")"; }   # 그냥 알리는 한 줄 (앱에서는 런처 언어로 보여요)
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000' 2>/dev/null || echo "$(date +%s)000"; }   # 시간 재기용 (밀리초)

# 받으면서 진행률을 찍어요: download <url> <저장할 곳> <설명>
# curl -D로 남긴 응답 머리에서 마지막 2xx 응답의 Content-Length (넘겨받은 302 응답의 값은 치지 않아요). 모르면 0.
hdr_length() { awk '/^HTTP\// {c = $2; v = 0} tolower($1) == "content-length:" {v = $2} END {gsub("\r", "", v); print (c ~ /^2/) ? v + 0 : 0}' "$1" 2>/dev/null || echo 0; }
# hdr_length와 같지만 마지막 응답이 206(Range)이면 Content-Range의 전체 크기를 써요.
hdr_total() { awk '/^HTTP\// {c = $2; v = 0; r = 0} tolower($1) == "content-length:" {v = $2} tolower($1) == "content-range:" {r = $NF; sub(/.*\//, "", r)}
  END {gsub("\r", "", v); gsub("\r", "", r); print (c + 0 == 206) ? r + 0 : (c ~ /^2/) ? v + 0 : 0}' "$1" 2>/dev/null || echo 0; }
# 크기는 받는 요청의 응답 머리(-D)에서 읽어요. GitHub 파일 서버는 크기만 묻는 요청(HEAD)에 401로 답해서,
# 따로 물으면 진행률이 0에서 안 움직였어요.
download() {
  local url="$1" out="$2" label="$3" hdr total=0 pid sz last=-1 pct rc=0
  hdr="$(mktemp "${TMPDIR:-/tmp}/silver-dl.XXXXXX")"
  curl -fsL --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 20 --speed-limit 1024 --speed-time 120 -A "Mozilla/5.0" -D "$hdr" -o "$out" "$url" & pid=$!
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
    engine) echo d3dmetal ;; dx) echo auto ;; dxmt_fps|fsr_fps) echo off ;; refresh_hz) echo 0 ;; runtime_flavor) echo standard ;; pad_icons) echo game ;; metal_hud|retina|game_mode_force|auto_quit|power_preset|wine_log|web_gpu|vram_cap|raytracing|fsr_metalfx|accounts|pad_sdl) echo 0 ;;
    left_cmd_ctrl|game_hangul|tpshell|launcher_bg|launcher_close|launcher_warm|mem_guard) echo 1 ;; record) echo full ;; metalfx) echo "$METALFX_DEFAULT" ;; metal4) echo 0 ;; log_keep_days|log_max_gb) echo 0 ;; *) echo "" ;;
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
    metal_hud|retina|left_cmd_ctrl|metalfx|game_hangul|game_mode_force|auto_quit|tpshell|launcher_bg|launcher_close|launcher_warm|power_preset|mem_guard|web_gpu|metal4|vram_cap|raytracing|fsr_metalfx|accounts|pad_sdl)
      case "$v" in 0|1) ;; *) die "%s는 0 또는 1" "$k" ;; esac ;;
    extra_args) ;;
    env_vars) env_vars_check "$v" ;;
    dxmt_fps) case "$v" in off|auto|30|40|60|90|120) ;; *) die "dxmt_fps는 off, auto, 30, 40, 60, 90, 120" ;; esac ;;
    fsr_fps) case "$v" in off|30|40|60|90|120) ;; *) die "fsr_fps는 off, 30, 40, 60, 90, 120" ;; esac ;;
    refresh_hz) { [[ "$v" =~ ^[0-9]+$ ]] && { [ "$v" -eq 0 ] || { [ "$v" -ge 24 ] && [ "$v" -le 500 ]; }; }; } || die "refresh_hz는 0(자동) 또는 24~500" ;;
    proxy) [ -z "$v" ] || [[ "$v" =~ ^((https?|socks5h?)://)?[A-Za-z0-9.-]+:[0-9]{1,5}$ ]] || die "프록시는 주소:포트 꼴로 넣어 주세요 (예: 127.0.0.1:7890, socks5://127.0.0.1:1080)." ;;
    record) case "$v" in full|light) ;; *) die "record는 full 또는 light" ;; esac ;;
    wine_log) case "$v" in 0|1|2) ;; *) die "wine_log는 0, 1, 2" ;; esac ;;
    log_keep_days) case "$v" in 0|1|3|5|14) ;; *) die "log_keep_days는 0, 1, 3, 5, 14" ;; esac ;;
    log_max_gb) case "$v" in 0|1|2|5|10) ;; *) die "log_max_gb는 0, 1, 2, 5, 10" ;; esac ;;
    runtime_flavor) case "$v" in standard) ;; lite) lite_ready || die "저사양 Wine은 아직 준비 중이에요." ;;
      arm64) arm64_ready || die "arm64 Wine은 아직 준비 중이거나 이 macOS에서는 쓸 수 없어요." ;; *) die "runtime_flavor는 standard, lite, arm64" ;; esac ;;
    pad_icons) case "$v" in game|ps|xbox) ;; *) die "pad_icons는 game, ps, xbox" ;; esac ;;
    start_preset) case "$v" in ""|quiet|balanced|performance) ;; *) die "start_preset은 비우거나 quiet, balanced, performance" ;; esac ;;
    game_lang) [ -z "$v" ] || game_lang_index "$v" >/dev/null || die "모르는 언어 코드예요: %s" "$v" ;;
    *) die "모르는 설정이에요: %s" "$k" ;;
  esac
  { mkdir -p "$APP_HOME" && touch "$SETTINGS"; } 2>/dev/null || die "설정 파일을 쓸 수 없어요: %s" "$SETTINGS"
  # 앱이 스위치마다 따로 부르니 여러 개가 겹칠 수 있어요: 잠금 폴더로 한 번에 하나씩 써요 (5초 넘게 잡혀 있으면 남은 잠금으로 보고 지워요)
  local i=0 round=0
  while ! mkdir "$SETTINGS.lock" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -ge 50 ]; then
      round=$((round + 1)); [ "$round" -lt 2 ] || die "설정 파일을 쓸 수 없어요: %s" "$SETTINGS"   # 폴더에 쓸 수 없거나 디스크가 가득 찼어요
      rmdir "$SETTINGS.lock" 2>/dev/null || true; i=0
    fi
    sleep 0.1
  done
  # 새 파일을 다 쓴 다음에만 바꿔 넣어요: 디스크가 가득 차서 반만 써진 파일이 설정을 통째로 지우지 않게 (grep 1은 남은 줄 없음)
  if ! { { grep -v "^$k=" "$SETTINGS" || [ $? = 1 ]; } && printf '%s=%s\n' "$k" "$v"; } > "$SETTINGS.tmp.$$" 2>/dev/null \
     || ! mv -f "$SETTINGS.tmp.$$" "$SETTINGS" 2>/dev/null; then
    rm -f "$SETTINGS.tmp.$$"; rmdir "$SETTINGS.lock" 2>/dev/null || true
    die "설정 파일을 쓸 수 없어요: %s" "$SETTINGS"
  fi
  rmdir "$SETTINGS.lock" 2>/dev/null || true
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
    game_lang) game_up || ( game_lang_apply ) 2>/dev/null || true ;;   # 게임 중이면 다음 게임시작 때 맞춰요
    pad_icons) game_up || ( pad_icons_apply ) >/dev/null 2>&1 || true ;;   # 게임 중이면 다음 게임시작 때 맞춰요
    web_gpu) game_up || ( web_gpu_apply ) >/dev/null 2>&1 || true ;;
    log_keep_days|log_max_gb) ( logs_prune ) >/dev/null 2>&1 || true ;;
    power_preset)   # 끄면 배터리 때문에 바꿔 둔 그래픽을 원래대로 돌려요 (게임 중이면 표시만 지워요)
      if [ "$v" = 0 ] && [ -f "$POWER_MARK" ]; then
        ( preset_restore "$(cat "$POWER_MARK")" ) >/dev/null 2>&1 || true
        rm -f "$POWER_MARK"
      fi ;;
    dx|metalfx|metal4|raytracing|vram_cap|fsr_metalfx|tpshell|metal_hud|record|engine|wine_log|retina|env_vars|proxy|dxmt_fps|fsr_fps|refresh_hz|pad_sdl)
      # dx는 arm64 Wine에서만: 그때 MetalFX(nvext) 값이 dx를 따라가고, 게임은 그걸 공식 실행기한테서 물려받아요
      if [ "$k" = dx ] && ! runtime_arm64; then :; else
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
env_vars_check() { # <값>  틀리면 die
  local t n a=()
  read -ra a <<< "$1"   # 글자 그대로 나눠요 (*나 ?를 파일 이름으로 펼치지 않아요)
  for t in ${a[@]+"${a[@]}"}; do
    [[ "$t" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || die "환경 변수는 이름=값 꼴로 띄어 써 주세요: %s" "$t"
    n="${BASH_REMATCH[1]}"
    [[ "$n" =~ $ENV_BLOCKED ]] && die "이 이름은 런처가 직접 맞춰서 바꿀 수 없어요: %s" "$n"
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
  local k
  for k in engine metalfx metal4 raytracing vram_cap fsr_metalfx dx metal_hud record retina left_cmd_ctrl extra_args env_vars game_hangul game_mode_force auto_quit tpshell launcher_bg launcher_close launcher_warm power_preset runtime_flavor game_lang log_keep_days log_max_gb mem_guard wine_log pad_icons web_gpu start_preset accounts proxy dxmt_fps fsr_fps refresh_hz pad_sdl; do
    echo "$k=$(setting "$k")"
  done
  # 설정이 아니라 알림: 게임 모드를 강제로 켜는 도구(Xcode의 gamepolicyctl)가 있는지
  echo "game_mode_tool=$([ -n "$(gamepolicyctl_bin)" ] && echo 1 || echo 0)"
}

# ---------- Wine ----------
wine_env() {
  local hud=0 extra=(); [ "$(setting metal_hud)" = 1 ] && hud=1
  # Metal HUD를 켜면 1초에 한 줄씩 프레임 기록(metal-HUD: …)도 남겨요. 게임은 공식 실행기의 자식이라 실행기 로그에
  # 찍히고, 감시꾼이 그걸 읽어 판마다 FPS를 적어요 (perf_sample). 기록은 HUD가 있어야 해서 (Apple), HUD를 끈 채
  # 기록 수준(record)이 full이면 HUD를 투명하게(MTL_HUD_OPACITY=0) 띄우고 메뉴 막대의 Metal HUD 메뉴도 빼요.
  # 메인 화면의 평균 FPS가 이 기록에서 나와요. (0.4.3부터 늘 full이에요: 최소 기록 설정은 성능 차이가 거의 없어서 뺐어요)
  if [ $hud = 1 ]; then extra+=(MTL_HUD_LOG_ENABLED=1)
  else hud=1; extra+=(MTL_HUD_LOG_ENABLED=1 MTL_HUD_OPACITY=0 MTL_HUD_DISABLE_MENU_BAR=1); fi
  # 실버 와인의 tpshell 우회(텐센트 보호 모듈): 설정 값을 늘 그대로 넘겨요 (1 켬, 0 끔). 값이 없을 때 sp1은 켜고
  # sp2부터는 꺼서, 꼭 적어 보내야 어느 판에서나 똑같이 움직여요. 다른 런타임은 이 값을 무시해요.
  if [ "$(setting tpshell)" = 1 ]; then extra+=(WINE_SILVER_TPSHELL=1); else extra+=(WINE_SILVER_TPSHELL=0); fi
  # MetalFX: D3DMetal일 때만 넘기고, 끄면 아무것도 넘기지 않아요
  if metalfx_active; then extra+=(D3DM_ENABLE_METALFX=1); fi
  # Metal 4: D3DMetal 4는 macOS 27부터 DX12를 Metal 4로 그려요. 4.0b4로 하다가 GPU가 멈춰(AGX Channel error, MTL4 시간 초과)
  # macOS가 게임의 그래픽 작업을 막은 일이 네 번(12/15-12/19) 모두 Metal 4였고, 끈 뒤 100분 넘게 한 번도 없어서 기본은 꺼요
  # (D3DM_MTL4=0, Metal 3 방식). D3DMetal 3은 이 값을 몰라서 그대로예요.
  if [ "$(setting metal4)" = 0 ]; then extra+=(D3DM_MTL4=0); fi
  # 레이 트레이싱 (설정 raytracing, D3DMetal만): 게임은 레이 트레이싱 항목을 높은 NVIDIA 카드에서만 보여 줘요 (진짜 RTX 5060에서도
  # 안 뜬다는 글이 있어요). 그래서 DXR을 켜고(D3DM_SUPPORT_DXR, Read Me 기본값은 M1/M2 0, M3부터 1) DXGI 어댑터를 RTX 5090으로
  # 알려요. D3DMetal은 회사/장치 번호를 strtoull(0진법)로 읽어서 0x를 붙이고, 이름은 D3DM_DEVICE_DESCRIPTION이에요.
  # 끄면 D3DM_SUPPORT_DXR=0을 넘겨요: 안 넘기면 M3부터 DXR이 켜져 있어서, 게임 설정 파일에 레이 트레이싱이 켜진 채 남은 맥은
  # 1분 안에 튕겼어요 (맥 12/22 04:23-04:29 네 번: "Unknown geometry type 2", CreateStateObject E_INVALIDARG). rt_off_apply도 봐요.
  if [ "$(engine_current)" = d3dmetal ] && ! runtime_arm64; then   # arm64 Wine엔 D3DMetal이 없어요
    if [ "$(setting raytracing)" = 1 ]; then
      extra+=(D3DM_SUPPORT_DXR=1 D3DM_VENDOR_ID=0x10de D3DM_DEVICE_ID=0x2b85 "D3DM_DEVICE_DESCRIPTION=NVIDIA GeForce RTX 5090")
    else extra+=(D3DM_SUPPORT_DXR=0); fi
  fi
  # 그래픽 메모리 상한 (메모리 16GB 이하 맥, D3DMetal): D3DMetal은 맥이 권하는 GPU 작업 크기(16GB 맥에서 약 10.7GB)를 게임에
  # 그래픽 메모리로 알려 줘요. 게임이 그만큼 채우면 macOS와 Wine이 쓸 메모리가 모자라서, spvram.dylib이 그 값을 줄여요.
  local vc lib
  vc="$(vram_cap_mb)"
  if [ "$vc" -gt 0 ] && lib="$(res_exe spvram.dylib)"; then extra+=(SILVER_VRAM_CAP_MB="$vc" DYLD_INSERT_LIBRARIES="$lib"); fi
  # FSR 프레임 생성 -> MetalFX (fsr_metalfx, 기본 꺼짐): 게임의 amd_fidelityfx_framegeneration_dx12.dll 대신 앱에 든 다리(app/fsrmfx)를
  # Wine 내장 DLL로 올려요. 디스크의 게임 파일은 그대로지만 게임 프로세스 안에서는 AMD 서명 DLL이 바뀌어서 안티치트가 볼 수 있어요.
  local fg uv ov="${WINEDLLOVERRIDES-}"; if fg="$(fsr_metalfx_dir)"; then
    ov="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}amd_fidelityfx_framegeneration_dx12=b"
    extra+=("WINEDLLPATH=$fg${WINEDLLPATH:+:$WINEDLLPATH}" "WINEDLLOVERRIDES=$ov"
      "FSRMFX_LOG=Z:${LOG_DIR//\//\\}\\fsrmfx.log")   # 다리가 실제로 쓰였는지 여기 남겨요 (문제 보고에도 들어가요)
    # 프레임 생성 프레임 제한 (설정 fsr_fps): 프레임 생성을 켜면 게임이 자기 프레임 제한을 잠가서, 다리가 화면에 보이는 프레임을 묶어요
    # 제한이 화면 주사율을 나눠 떨어뜨리면 (120Hz에 60, 40, 30) 프레임마다 그만큼의 화면 갱신을 기다리게 해서 간격을 화면에 맞춰요
    local ff fr; ff="$(setting fsr_fps)"
    case "$ff" in 30|40|60|90|120)
      extra+=("FSRMFX_MAX_FPS=$ff")
      fr="$(setting refresh_hz)"; [ "$fr" != 0 ] || fr="${SILVER_REFRESH:-0}"
      if [[ "$fr" =~ ^[0-9]+$ ]] && [ "$fr" -gt 0 ] && [ $((fr % ff)) -eq 0 ] && [ $((fr / ff)) -ge 2 ] && [ $((fr / ff)) -le 4 ]; then
        extra+=("FSRMFX_SYNC_N=$((fr / ff))")
      fi ;;
    esac
  fi
  # DX11 프레임 제한 (설정 dxmt_fps, DXMT일 때만): DXMT가 화면에 내보내는 프레임 수를 묶어요. auto는 화면 주사율을
  # 60 근처로 나눠 떨어지게 (120Hz -> 60, 144Hz -> 72, 60Hz -> 60). 주사율은 앱이 SILVER_REFRESH로 넘겨요.
  local fc; fc="$(dxmt_fps_value)"
  # DXMT에 넘기는 값은 여기 한 군데(dc)에 모아 DXMT_CONFIG 하나로 보내요. 같은 이름을 두 번 넣으면 뒤의 것만 남아서예요.
  # ';'로 잇고, 같은 항목이 두 번 나오면 DXMT는 뒤의 값을 써요 (그래서 사용자가 직접 넣은 값은 아래에서 뒤에 붙여요).
  # HDR 막기 (dxgi.forceSDR): DXMT는 XDR 화면을 게임에 HDR10 화면이라고 알려서, 게임이 HDR로 그리면 화면이 하얗게 뜬 것처럼
  # 뿌옇게 나와요. 게임 설정의 HDR을 꺼 두는 것(hdr_off_apply)만으로는 게임 안에서 다시 켜는 걸 못 막아서, 화면을 늘 일반(SDR)
  # 화면으로 알려요. D3DMetal은 이 값을 안 봐요.
  local dc="dxgi.forceSDR=True;"
  if [ "$fc" -gt 0 ]; then dc+="d3d11.preferredMaxFrameRate=$fc;"; fi
  extra+=("DXMT_CONFIG=$dc")
  # 프록시 (설정 proxy, 고급 탭): curl을 쓰는 프로그램이 읽는 환경 값으로 넘겨요 (Windows 인터넷 설정 쪽은 apply_settings).
  # 게임 쪽 HeSDK와 언리얼이 이 값을 따르는지는 아직 확인하지 못했어요.
  local px; px="$(setting proxy)"
  if [ -n "$px" ]; then
    case "$px" in *://*) ;; *) px="http://$px" ;; esac
    extra+=("http_proxy=$px" "https_proxy=$px" "HTTP_PROXY=$px" "HTTPS_PROXY=$px" "ALL_PROXY=$px" "no_proxy=localhost,127.0.0.1" "NO_PROXY=localhost,127.0.0.1")
  fi
  # Windows 사용자 이름: 기본 Wine(CrossOver 소스)은 늘 crossover인데 arm64 Wine은 맥 계정 이름($USER)을 써요. 그러면 실행기와 게임이
  # 저장해 둔 것(C:\users\crossover)을 못 찾아 새 기기처럼 로그인부터 다시 해야 해서, 같은 이름을 쓰게 해요.
  if runtime_arm64; then extra+=(USER=crossover); fi
  # arm64 Wine의 DX12(vkd3d -> KosmicKrisp): 셰이더를 Metal용으로 바꾼 결과를 디스크에 둬요 (a4부터, 그 전 판은 이 값을 안 봐요).
  # 안 두면 켤 때마다 전부 다시 바꾸느라 1분쯤 코어를 다 써요. 폴더는 드라이버가 만들어요. 크기 제한은 사실상 없게 뒀고(1024G), 설정의 셰이더 캐시 > 지우기로 비워요
  if runtime_arm64; then extra+=("MESA_SHADER_CACHE_DIR=$KK_CACHE" MESA_SHADER_CACHE_MAX_SIZE=1024G); fi
  # arm64 Wine의 MetalFX: compatdb 규칙으로 게임에만 DXMT의 NVIDIA 확장(nvext)을 켜요. 사용자가 준 규칙은 뒤에 붙여서 그쪽이 이겨요
  local nv; nv="$(arm64_nvext_rule)"
  if [ -n "$nv" ]; then extra+=("WINE_COMPATDB=$nv${WINE_COMPATDB:+$'\n'$WINE_COMPATDB}"); fi
  # 사용자가 고급 탭에 넣은 환경 변수는 맨 끝에: 같은 이름이면 위 값보다 이겨요
  # DXMT_CONFIG를 직접 넣었으면 런처 값(dc) 뒤에 붙여 합쳐요: 런처 값은 남고, 같은 항목을 직접 적었으면 그 값이 이겨요
  while IFS= read -r uv; do
    [ -n "$uv" ] || continue
    if [[ "$uv" == DXMT_CONFIG=* ]]; then uv="DXMT_CONFIG=$dc${uv#DXMT_CONFIG=}"; fi
    # WINEDLLOVERRIDES는 합쳐요: 사용자 값 뒤에 런처 값(wineboot의 mscoree,mshtml=, FSR 다리)을 둬서 그게 이겨요
    if [[ "$uv" == WINEDLLOVERRIDES=* ]] && [ -n "$ov" ]; then uv="$uv;$ov"; fi
    if [ -n "$nv" ] && [[ "$uv" == WINE_COMPATDB=* ]]; then uv="WINE_COMPATDB=$nv"$'\n'"${uv#WINE_COMPATDB=}"; fi
    extra+=("$uv")
    # Metal HUD를 직접 켰으면 기록용 투명 HUD 값(MTL_HUD_OPACITY=0)을 덮어서 보이게 해요
    if [ "$uv" = MTL_HUD_ENABLED=1 ]; then extra+=(MTL_HUD_OPACITY=1); fi
  done < <(env_vars_list)
  # ROSETTA_ADVERTISE_AVX=1: Rosetta can run AVX/AVX2 but hides them (and OSXSAVE/XCR0) from CPUID by default.
  # The game's network plugin uses libsodium AES-256-GCM, which needs AVX; without it the client refuses to
  # connect ("AES-256-GCM is unavailable") and Start on the title screen does nothing.
  # /usr/bin/env 대신 서브셸에서 export하고 exec해요: macOS(SIP)는 보호된 프로그램(/usr/bin/env)이 켜질 때 환경에 이미 있던
  # DYLD_ 값을 지워요 (env에 인자로 준 값은 살아요). 어느 쪽이든 DYLD_INSERT_LIBRARIES가 Wine까지 확실히 가게 해요.
  ( export WINEPREFIX="$PREFIX" WINEDEBUG="${WINEDEBUG:--all}" WINEMSYNC=1 WINEESYNC=1 \
      ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}" \
      MTL_HUD_ENABLED="$hud" DXMT_LOG_PATH="$LOG_DIR" \
      DYLD_FALLBACK_LIBRARY_PATH="$WINE_DIR/lib:$WINE_DIR/lib/external:/usr/lib" \
      DYLD_FALLBACK_FRAMEWORK_PATH="$WINE_DIR/lib/external" ${extra[@]+"${extra[@]}"}
    exec "$@" )
}
dxmt_fps_value() {
  local v r h; v="$(setting dxmt_fps)"; h="$(setting refresh_hz)"
  [ "$(engine_current)" = dxmt ] || { echo 0; return; }
  # 모니터 주사율 직접 입력 (refresh_hz, YAAGL과 같은 설정): 맥이 알려 주는 주사율이 틀려서 (외장 모니터 등) DXMT가
  # 144Hz 화면에서 48 FPS 같은 값에 묶일 때, 사용자가 넣은 주사율로 ‘화면에 맞춤’을 계산해요. 넣으면 제한이 꺼져 있어도 맞춤으로 걸어요
  [ "$h" = 0 ] || [ "$v" != off ] || v=auto
  case "$v" in
    auto) r="${SILVER_REFRESH:-60}"; [ "$h" = 0 ] || r="$h"; [[ "$r" =~ ^[0-9]+$ ]] && [ "$r" -gt 0 ] || r=60
          awk -v r="$r" 'BEGIN { d = int(r / 60); if (d < 1) d = 1; v = r / d; if (v != int(v)) v = int(v) + 1; print v }' ;;
    30|40|60|90|120)
      # 주사율을 직접 넣었으면 고정 제한도 그 화면이 고르게 보여 줄 수 있는 값(주사율 ÷ 정수)으로 맞춰요. 고른 값 이상 중 가장 낮은 값인데, 25%보다 많이 넘으면 한 단계 아래로 내려요.
      # 안 그러면 144Hz에서 60을 골라도 48로 떨어져요 (DXMT는 주사율의 약수여야 고르게 나와요)
      if [ "$h" = 0 ]; then echo "$v"
      else awk -v r="$h" -v c="$v" 'BEGIN { d = int(r / c); if (d < 1) d = 1; if (r / d > c * 1.25) d++; v = r / d; if (v != int(v)) v = int(v) + 1; print v }'; fi ;;
    *) echo 0 ;;
  esac
}
# 그래픽 메모리 상한 (MB, 0이면 걸지 않아요): D3DMetal을 쓰고 설정 vram_cap이 켜져 있고 맥 메모리가 16GB 이하일 때 맥 메모리의 절반.
# 16GB 맥은 8GB예요. 시험용으로 SILVER_VRAM_CAP_MB를 주면 맥 메모리와 상관없이 그 값을 써요 (0이면 끔).
VRAM_CAP_MAX_RAM_MB=16384
vram_cap_mb() {
  local ram
  if [ "$(engine_current)" != d3dmetal ] || [ "$(setting vram_cap)" != 1 ]; then echo 0; return; fi
  if [ -n "${SILVER_VRAM_CAP_MB:-}" ]; then
    [[ "$SILVER_VRAM_CAP_MB" =~ ^[0-9]+$ ]] && echo "$SILVER_VRAM_CAP_MB" || echo 0; return
  fi
  ram="$(mac_memory_mb)"
  if [ "$ram" -le "$VRAM_CAP_MAX_RAM_MB" ]; then echo $(( ram / 2 )); else echo 0; fi
}
w() { wine_env "$WINE_DIR/bin/wine" "$@"; }
wserver() { wine_env "$WINE_DIR/bin/wineserver" "$@"; }
reg_add() { WINEDLLOVERRIDES="mscoree,mshtml=${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}" w reg add "$@" /f >/dev/null 2>&1 || die "레지스트리 설정 실패: %s" "$*"; }
need_wine()   { [ -x "$WINE_DIR/bin/wine" ] || die "Wine이 없어요. 먼저 ./silverctl.sh setup"; }
need_prefix() { need_wine; prefix_free; [ -d "$DRIVE_C" ] || die "Windows 환경이 없어요. 먼저 ./silverctl.sh setup"; }

# 이슈 #6: 같은 맥이 macOS 26.2에서는 창 없이 메모리만 늘고, 27로 올리니 켜졌어요. 이슈 #7의 맥(26.6.2)은 게임 창까지 떴어요.
# 확인된 맥이 한 대라 막지는 않고 알리기만 해요. 런처 자체는 macOS 14부터 돌아요.
MACOS_GAME_MIN="26 3"   # 이 버전(26.3)보다 낮으면 '안 켜졌다는 보고'를 알려요. Features.swift의 MacNotice.needed와 같은 값
MACOS_RECOMMENDED=27    # 이 버전보다 낮으면 점검에서 업데이트를 권해요. MacNotice.recommended와 같은 값
macos_version() { sw_vers -productVersion 2>/dev/null || echo 0; }
macos_below_recommended() { local M; M="$(macos_version)"; M="${M%%.*}"; [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -gt 0 ] && [ "$M" -lt $MACOS_RECOMMENDED ]; }
macos_old() { # 모르는 버전이면 거짓
  local v M m rest
  v="$(macos_version)"; M="${v%%.*}"; rest="${v#*.}"
  if [ "$rest" = "$v" ]; then m=0; else m="${rest%%.*}"; fi
  [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -gt 0 ] || return 1
  [[ "$m" =~ ^[0-9]+$ ]] || m=0
  set -- $MACOS_GAME_MIN
  [ "$M" -lt "$1" ] || { [ "$M" -eq "$1" ] && [ "$m" -lt "$2" ]; }
}
rosetta_ok() { /usr/bin/pgrep -q oahd || /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; }
check_mac() {
  [ "$(uname -m)" = arm64 ] || die "Apple Silicon 맥(M1 이상)에서만 돼요."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "macOS 14 Sonoma 이상이 필요해요."
  if ! rosetta_ok; then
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
    note "받아 둔 런타임을 써요."; cp -c "$cached" "$tmp/rt.tar.xz" 2>/dev/null || cp "$cached" "$tmp/rt.tar.xz"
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
  if grep -qx 'arch=arm64' "$tmp/x/wine/.silver-wine" 2>/dev/null; then
    prefix_save || { rm -rf "$tmp" "$ARM64_BK.new"; die "Windows 환경 설정을 백업하지 못해서 Wine을 바꾸지 않았어요."; }
  else
    prefix_restore || { rm -rf "$tmp"; die "Wine을 바꾸지 못했어요."; }
  fi
  runtime_swap "$tmp/x/wine"
  rm -rf "$tmp" "$KK_CACHE.old"
  runtime_activated
  runtime_arm64 || rm -rf "$ARM64_BK"   # 기본 Wine으로 다 돌아왔으면 떠 둔 건 필요 없어요
}

# ---------- Wine 런타임 ----------
# Wine은 언제나 $WINE_DIR 하나예요. 새 판이 나오면 그 자리에서 바꾸고, 예전 것은 남기지 않아요.
runtime_active() { cat "$WINE_DIR/.silver-runtime" 2>/dev/null || true; }
runtime_migrate() { # 예전 판은 그래픽 백업을 engines/ 아래에 뒀어요
  [ -x "$WINE_DIR/bin/wine" ] || return 0
  if [ -d "$ENGINE_DIR/dxmt-backup" ] && [ ! -d "$GFX_BK" ]; then mkdir -p "$WINE_DIR/.silver"; mv "$ENGINE_DIR/dxmt-backup" "$GFX_BK"; fi
  return 0
}
# arm64 Wine은 Windows 환경(prefix)의 시스템 DLL을 arm64로 바꿔요. 그대로 두면 기본 Wine은 kernel32.dll을 못 읽어서 wineboot조차
# 못 켜요. 그래서 arm64로 바꾸기 전에 windows 폴더와 레지스트리를 떠 두고, 돌아올 때 되돌려요. APFS에서는 복제라 자리를 거의 안 써요.
ARM64_BK="$APP_HOME/prefix-before-arm64"
KK_CACHE="$APP_HOME/cache/kosmickrisp"   # arm64 Wine DX12 셰이더 저장분 (지워도 돼요, 다시 만들어요)
# Wine을 바꿔도 드라이버 파일이 한 바이트도 안 다르면 저장분을 그대로 써요 (다시 만드는 데 20분 넘게 걸린다는 제보). 다르거나, 없거나, 못 읽으면
# 버려요. 드라이버도 자기 빌드 번호(LC_UUID)로 저장분을 가려 읽어서, 남겨 봐야 자리만 차지해요. 새 Wine을 끼우기 전에 치워 둬서
# 도중에 끊겨도 예전 저장분이 새 드라이버 옆에 남지 않아요.
KK_DRIVER="lib/external/libvulkan_kosmickrisp.dylib"
kk_retire() { # <새 wine 폴더>
  local cur="$WINE_DIR"
  rm -rf "$KK_CACHE.old"
  [ -e "$KK_CACHE" ] || return 0
  [ -d "$cur" ] || cur="$APP_HOME/.runtime-old"   # 지난번에 바꿔 끼우다 끊겼으면 쓰던 Wine은 여기 있어요 (runtime_swap)
  if [ -s "$cur/$KK_DRIVER" ] && cmp -s "$cur/$KK_DRIVER" "$1/$KK_DRIVER"; then return 0; fi
  mv "$KK_CACHE" "$KK_CACHE.old" 2>/dev/null || rm -rf "$KK_CACHE"
}
kk_restore() { # 새 Wine을 못 끼워서 쓰던 Wine이 남았으면 치워 둔 저장분도 도로 둬요
  [ -e "$KK_CACHE" ] || [ ! -e "$KK_CACHE.old" ] || mv "$KK_CACHE.old" "$KK_CACHE" 2>/dev/null || true
}
prefix_arm64() { # Windows 환경의 시스템 DLL이 arm64인가요 (PE 머리의 machine 값, aa64)
  local f="$DRIVE_C/windows/system32/kernel32.dll" off
  [ -f "$f" ] || return 1
  off="$(od -An -tu4 -j60 -N4 "$f" | tr -d ' ')"
  [ "$(od -An -tx2 -j$((off + 4)) -N2 "$f" | tr -d ' ')" = aa64 ]
}
clone_dir() { cp -cRp "$1" "$2" 2>/dev/null || { rm -rf "$2"; cp -Rp "$1" "$2"; }; }
prefix_stop() { { [ -x "$WINE_DIR/bin/wineserver" ] && wserver -k && wserver -w; } 2>/dev/null || true; }   # 레지스트리를 다 쓰고 꺼지게 해요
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
prefix_restore() {
  local w="$DRIVE_C/windows"
  prefix_arm64 || return 0
  prefix_stop
  rm -rf "$w.arm64" "$w.new"
  if [ -d "$ARM64_BK/windows" ]; then clone_dir "$ARM64_BK/windows" "$w.new" || { rm -rf "$w.new"; return 1; }; fi
  mv "$w" "$w.arm64" || return 1
  if [ -d "$w.new" ]; then
    { mv "$w.new" "$w" && cp -p "$ARM64_BK/system.reg" "$PREFIX/system.reg"; } || { rm -rf "$w"; mv "$w.arm64" "$w"; return 1; }
  fi
  rm -f "$PREFIX/.update-timestamp" "$APPLIED"   # wineboot이 환경을 이 Wine에 다시 맞추고, 설정(레지스트리 값)도 다시 써요
  rm -rf "$w.arm64"
}
# 32비트 프로그램을 돌리는 DLL 이름(Wow64\x86)은 wineboot이 이미 있는 값을 안 바꿔요. 안 맞으면 32비트가 하나도 안 켜지고 wineboot의
# 32비트 쪽도 빠져서, Wine을 켜기 전에 파일에서 바꿔요 (Wine이 꺼져 있을 때만 불러요).
prefix_wow() {
  local from=xtajit.dll to=wow64cpu.dll f="$PREFIX/system.reg"
  if runtime_arm64; then from=wow64cpu.dll; to=xtajit.dll; fi
  LC_ALL=C grep -qxF "@=\"$from\"" "$f" 2>/dev/null || return 0
  write_from "$f" env LC_ALL=C sed "s/^@=\"$from\"\$/@=\"$to\"/" "$f"
}
runtime_swap() { # <새 wine 폴더>  쓰던 Wine을 새 것으로 바꿔 끼워요
  local new="$1" old="$APP_HOME/.runtime-old"
  [ ! -d "$WINE_DIR" ] || prefix_stop
  kk_retire "$new"   # $old를 지우기 전에: 지난번에 끊겼으면 견줄 드라이버가 거기 있어요
  rm -rf "$old"
  if [ -d "$WINE_DIR" ]; then
    mv "$WINE_DIR" "$old" || { kk_restore; die "Wine을 바꾸지 못했어요."; }
  fi
  if ! mv "$new" "$WINE_DIR"; then
    [ ! -d "$old" ] || mv "$old" "$WINE_DIR" || true
    kk_restore
    die "Wine을 바꾸지 못했어요."
  fi
  rm -rf "$old"
}
runtime_activated() {
  prefix_wow || true
  echo "runtime_name=$(runtime_active)"   # 앱이 읽는 줄 (아래 줄은 사람이 보는 글이라 언어마다 달라요)
  note "Wine: %s (%s)" "$(runtime_active)" "$(w --version 2>/dev/null || echo '버전 확인 실패')"
  # 새 런타임은 DXMT 그대로예요. D3DMetal을 쓰는 설정이면 바로 다시 넣어요 (그때 Windows 환경도 맞춰요).
  # (arm64 Wine에는 D3DMetal을 넣을 수 없어서 Windows 환경만 맞춰요)
  if ! runtime_arm64 && [ "$(setting engine)" = d3dmetal ] && [ -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then
    say "Windows 환경을 새 Wine에 맞추기"; engine_apply d3dmetal
  elif [ -d "$DRIVE_C" ]; then
    say "Windows 환경을 새 Wine에 맞추기"; WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -u >/dev/null 2>&1 || true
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
runtime_arm64() { [ "$(runtime_kv arch)" = arm64 ]; }   # 깔린 Wine이 arm64 시험판인가요
ace_builtin() { [ "$(runtime_kv ace)" = builtin ]; }

# Windows 환경을 쓸 수 있나요: drive_c는 Wine이 wineboot보다 먼저 만들어서, wineboot이 중간에 실패해도 남아요. 그러면 예전에는
# 준비가 끝난 걸로 보고 2단계(공식 실행기 설치)로 넘어갔는데, 설치 프로그램이 "could not load kernel32.dll"로 켜지지도 않았어요 (이슈 #17).
# 파일은 있는데 Wine이 못 읽었던 환경은 .silver-broken으로 표시해 둬요 (설치할 때 알게 돼요). 다시 만들면 표시도 같이 치워져요.
prefix_ok() { [ -s "$DRIVE_C/windows/system32/kernel32.dll" ] && [ ! -e "$PREFIX/.silver-broken" ]; }
# 덜 만들어진 환경은 통째로 비켜 두고 새로 만들어요. windows 폴더만 치우면 Wine이 아직 환경이 있다고 보고 다시 만들지 않아서
# 계속 kernel32.dll을 못 읽어요 (맥 2026-12-20 시험). 새 환경이 생기면 예전 drive_c에서 새 환경에 없는 것(Program Files 안의
# 설치된 프로그램, users 안의 저장 파일 같은)만 되돌려 둬요 (prefix_bring_back). 레지스트리는 안 옮겨서 로그인은 다시 해야 할 수 있어요.
# 비켜 둔 자리는 파일에 적어 둬요: 만드는 중에 또 끊겨도 다음 준비가 이어서 되돌려요 (한 줄에 하나, 새것이 아래).
PREFIX_PENDING="$APP_HOME/.prefix-bring-back"
prefix_set_aside() {
  local bk; bk="$BACKUP_DIR/prefix-broken-$(date +%Y%m%d-%H%M%S)-$$"
  prefix_stop
  mkdir -p "$BACKUP_DIR"
  echo "$bk" >> "$PREFIX_PENDING" || return 1
  mv "$PREFIX" "$bk" || return 1
  echo "prefix_broken_moved=$bk"
}
prefix_bring_back() {
  local l
  [ -f "$PREFIX_PENDING" ] || return 0
  while IFS= read -r l; do prefix_bring_back_from "$l"; done < <(tail -r "$PREFIX_PENDING")
  rm -f "$PREFIX_PENDING"
}
prefix_bring_back_from() { # <비켜 둔 환경>  비켜 둔 환경의 drive_c에서 새 환경에 없는 것만 옮겨요 (Program Files와 users는 한 칸 안까지 봐요)
  local old="$1/drive_c" e d sub
  [ -d "$old" ] || return 0
  for e in "$old"/* "$old"/*/*; do
    [ -e "$e" ] || continue
    sub="${e#"$old"/}"
    case "$sub" in windows|windows/*) continue ;; esac
    d="$DRIVE_C/$sub"
    case "$sub" in "Program Files"|"Program Files (x86)"|users|ProgramData) [ -d "$d" ] && continue ;; esac
    case "$sub" in */*) case "${sub%%/*}" in "Program Files"|"Program Files (x86)"|users|ProgramData) ;; *) continue ;; esac ;; esac
    [ -e "$d" ] && continue
    mkdir -p "$(dirname "$d")" && mv "$e" "$d" || true
  done
  # 사용자 폴더는 새 환경에도 늘 있어서 위에서 안 옮겨져요. 저장 파일(AppData)은 새 환경에 없는 것만 채워 넣어요
  for e in "$old"/users/*/AppData; do
    [ -d "$e" ] || continue
    d="$DRIVE_C/${e#"$old"/}"; mkdir -p "$d"
    cp -cRpn "$e/." "$d/" 2>/dev/null || cp -Rpn "$e/." "$d/" 2>/dev/null || true
  done
}
# 환경을 만드는 동안 Wine을 끄면(강제 종료 단추, 고치기, 다른 명령이 부른 wineserver -k) system32가 빈 채로 레지스트리만 저장돼서,
# 다음부터 Wine이 환경이 다 있는 줄 알고 kernel32.dll을 못 읽어요 (이슈 #17과 같은 증상). 그래서 만드는 동안에는 다른 명령이
# Wine을 못 건드리게 하고, 만들기 전에 .silver-broken을 붙여 뒀다가 끝까지 된 다음에 떼요: 어디서 끊겨도 다음에 다시 만들어요.
PREFIX_MAKING="$APP_HOME/.prefix-making"   # 환경을 만드는 스크립트의 pid
PREFIX_MAKING_MAX=10                       # 이만큼(분) 지나면 걸린 걸로 보고 끌 수 있게 해요
prefix_making() { pid_file_alive "$PREFIX_MAKING" && [ -n "$(find "$PREFIX_MAKING" -mmin -$PREFIX_MAKING_MAX 2>/dev/null)" ]; }
prefix_free() { ! prefix_making || die "Windows 환경을 만드는 중이에요. 중간에 끊으면 망가질 수 있어서, 끝날 때까지 1~2분 기다려 주세요."; }
# 준비 기록: 문제 보고에 저절로 들어가서 영어로 적어요. 실패한 준비의 증거(종료 코드, 남은 공간, 만들어진 파일 수, Wine 오류 줄)예요
SETUP_LOG="$LOG_DIR/setup-history.txt"
setup_note() {
  mkdir -p "$LOG_DIR" 2>/dev/null || true
  { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$SETUP_LOG"; } 2>/dev/null || true
  # 200줄까지만
  if [ "$(cat "$SETUP_LOG" 2>/dev/null | wc -l)" -gt 200 ]; then write_from "$SETUP_LOG" tail -n 120 "$SETUP_LOG" || true; fi
  return 0
}
prefix_facts() {
  local w="$DRIVE_C/windows" f; f="$(free_bytes "$APP_HOME")"
  echo "kernel32=$(stat -f%z "$w/system32/kernel32.dll" 2>/dev/null || echo none) system32=$(ls "$w/system32" 2>/dev/null | wc -l | tr -d ' ') files, syswow64=$(ls "$w/syswow64" 2>/dev/null | wc -l | tr -d ' ') files, system.reg=$(stat -f%z "$PREFIX/system.reg" 2>/dev/null || echo none), free=$(( ${f:-0} / 1048576 )) MB, memory pressure=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo '?')"
}
wineboot_log() { grep -av 'trace:wineboot' "$LOG_DIR/wineboot.log" 2>/dev/null | tr -d '\r' | LC_ALL=C cut -c1-240 || true; }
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
  WINEDEBUG="err+all,fixme-all,trace+wineboot" WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -i >"$LOG_DIR/wineboot.log" 2>&1 || rc=$?
  wserver -w || true
  rm -f "$PREFIX_MAKING"
  if [ -s "$DRIVE_C/windows/system32/kernel32.dll" ] && wineboot_done; then
    rm -f "$PREFIX/.silver-broken"
    setup_note "made: wineboot exit $rc after $(( $(date +%s) - t0 )) s, $(prefix_facts)"
  else
    setup_note "FAILED: wineboot exit $rc ($(wineboot_done && echo finished || echo 'never finished')) after $(( $(date +%s) - t0 )) s, $(prefix_facts)"; setup_note_log
  fi
}
cmd_init_prefix() {
  need_wine; mkdir -p "$LOG_DIR"
  prefix_free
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
  note "Windows 환경: %s" "$PREFIX"
}

# 레지스트리 값 하나를 써요. 바뀐 때만 써요 (reg는 Wine을 띄우느라 한 번에 1~2초 걸려요).
# 마지막으로 쓴 값은 Windows 환경 안에 적어 둬서, 환경을 새로 만들면 다시 써요.
APPLIED="$PREFIX/.silver-applied"
applied_put() { # <키\이름> <값>  레지스트리에 넣은 값을 적어 둬요 (다음에는 Wine을 켜지 않고 건너뛰게)
  { grep -vF "$1=" "$APPLIED" 2>/dev/null || true; printf '%s=%s\n' "$1" "$2"; } | write_file "$APPLIED" || true
}
reg_set() { # <키> <이름> <y|n 같은 문자열 값>
  local id="$1\\$2"
  grep -qxF "$id=$3" "$APPLIED" 2>/dev/null && return 0
  reg_add "$1" /v "$2" /t REG_SZ /d "$3"
  applied_put "$id" "$3"
}
yn() { [ "$(setting "$1")" = 1 ] && echo y || echo n; }
# Wine의 Retina 모드는 Wine이 켜질 때의 화면 크기를 화면 배율과 상관없이 두 배로 알려요 (winemac.drv display.c).
# macOS 화면 배율이 1배면(4K 모니터를 3840x2160으로 쓸 때처럼) 게임이 8K로 그려져서, 그때는 설정을 켜 둬도 꺼요 (이슈 #8).
# 주 화면(메뉴 막대가 있는 화면)은 앱이 SILVER_DISPLAY="가로x세로@배율"로 넘겨요. 모르면(터미널) 앱이 마지막에 쓴 값을
# 그대로 써요 (그것도 없으면 설정대로).
display_scale() { local d="${SILVER_DISPLAY:-}"; if [[ "$d" == *@* ]]; then echo "${d##*@}"; fi; }
retina_applied() { local cur; cur="$(grep -F 'Mac Driver\RetinaMode=' "$APPLIED" 2>/dev/null | tail -1 || true)"; echo "${cur##*=}"; }
retina_yn() {
  local cur
  [ "$(setting retina)" = 1 ] || { echo n; return 0; }
  case "$(display_scale)" in
    1) echo n ;;
    "") cur="$(retina_applied)"; echo "${cur:-y}" ;;
    *) echo y ;;
  esac
}
# 떠 있는 Wine이 지금과 다른 Retina 모드로 켜졌나요? Wine은 이 값을 프로세스가 켜질 때만 읽어요
retina_stale() { local cur; cur="$(retina_applied)"; [ -n "$cur" ] && [ "$cur" != "$(retina_yn)" ]; }
apply_settings() {
  local exe
  reg_set 'HKCU\Software\Wine\Mac Driver' RetinaMode "$(retina_yn)"
  reg_set 'HKCU\Software\Wine\Mac Driver' LeftCommandIsCtrl "$(yn left_cmd_ctrl)"
  # 게임 안 한글 입력: 게임이 자기 창의 IME를 꺼 두면 맥 한글 입력기가 조합을 못 해서 자모가 풀려 나와요.
  # 런타임의 ImeFallback(아주르 런처 패치, 실버 와인에도 있어요)이 그 창의 키를 먼저 입력기에 보내 완성된 글자로 넘겨요.
  for exe in SilverPalaceClient-Win64-Shipping.exe SilverPalaceClient.exe; do
    reg_set "HKCU\\Software\\Wine\\AppDefaults\\$exe\\Mac Driver" ImeFallback "$(yn game_hangul)"
  done
  # 컨트롤러 호환 (설정 pad_sdl, YAAGL과 같은 값): 패드를 원시 HID 대신 SDL로 읽어요. 실버 와인 sp10부터는 SDL이 있으면
  # 듀얼센스는 이미 SDL로 읽어서, 다른 패드가 안 잡히거나 버튼이 이상할 때 켜 봐요. winebus는 Wine이 켜질 때 읽어요.
  local pad0; pad0="$(grep -F 'winebus' "$APPLIED" 2>/dev/null || true)"
  reg_dword 'HKLM\System\CurrentControlSet\Services\winebus' DisableHidraw "$([ "$(setting pad_sdl)" = 1 ] && echo 1 || echo 0)"
  [ "$(setting pad_sdl)" != 1 ] || reg_dword 'HKLM\System\CurrentControlSet\Services\winebus' "Enable SDL" 1
  # 값을 쓰려고 켠 Wine에서 winebus가 이미 옛 값으로 떠 있어요: 아무것도 안 돌 때는 Wine을 꺼서 다음에 새 값으로 뜨게 해요
  if [ "$pad0" != "$(grep -F 'winebus' "$APPLIED" 2>/dev/null || true)" ] && ! game_up && ! launcher_up; then wserver -k 2>/dev/null || true; fi
  # 프록시: Windows 인터넷 설정(WinINet, WinHTTP가 IE 설정을 읽을 때)에도 적어요. socks는 "socks=주소:포트" 꼴이에요.
  # 로컬 주소는 늘 바로 가요 (게임 로그인이 localhost로 돌아오는 창을 써요).
  local px; px="$(setting proxy)"
  if [ -n "$px" ]; then
    case "$px" in socks5*://*) px="socks=${px#*://}" ;; *://*) px="${px#*://}" ;; esac
    reg_dword 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyEnable 1
    reg_set 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyServer "$px"
    reg_set 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyOverride "<local>;localhost;127.0.0.1"
  else   # 비었으면 늘 끈 값으로 (런처 고치기가 적어 둔 값 목록을 지운 뒤에도 남지 않게)
    reg_dword 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyEnable 0
  fi
}
reg_dword() { # <키> <이름> <숫자>
  local id="$1\\$2"
  grep -qxF "$id=dword:$3" "$APPLIED" 2>/dev/null && return 0
  reg_add "$1" /v "$2" /t REG_DWORD /d "$3"
  applied_put "$id" "dword:$3"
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
  # 이미 D3DMetal로 쓰던 중이면 새 판을 바로 넣어요. 게임이나 공식 실행기가 떠 있으면 다음 게임시작 때 넣어요 (engine_apply).
  if [ "$(engine_current)" = d3dmetal ] && d3dmetal_stale; then
    if game_up; then touch "$LAUNCHER_STALE"
    else
      if launcher_up; then
        if launcher_in_use; then touch "$LAUNCHER_STALE"; else cmd_launcher_quit >/dev/null 2>&1 || true; fi
      fi
      launcher_up || engine_apply d3dmetal
    fi
    note "D3DMetal %s 를 가져왔어요." "$ver"
    d3dmetal_hint "$ver"
    return 0
  fi
  note "D3DMetal %s 를 가져왔어요. 지금 엔진: %s → ./silverctl.sh engine d3dmetal" "$ver" "$(engine_current)"
  d3dmetal_hint "$ver"
}
# D3DMetal 4(GPTK 4.0 베타)가 기본이에요. macOS 27부터 돌아서, 그 맥에서 3을 가져오면 알려요.
D3DMETAL_MIN_MACOS=27
macos_major() { local M; M="$(macos_version)"; M="${M%%.*}"; [[ "$M" =~ ^[0-9]+$ ]] && echo "$M" || echo 0; }
# d3dmetal_pick <4|3>: 그 판의 D3DMETAL_* 값을 정해요. 이 맥에서 받을 수 없으면(체크섬 없음, macOS가 낮음) 거짓
d3dmetal_pick() {
  local v t a s l m o
  while read -r v t a s l m o; do
    [ "$v" = "$1" ] || continue
    D3DMETAL_ARCHIVE="$a"; D3DMETAL_SHA256="$s"; D3DMETAL_LICENSE_SHA256="$l"; D3DMETAL_MB="$m"
    D3DMETAL_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$t/$a"
    D3DMETAL_LICENSE_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$t/License.rtf"
    [[ "$s" =~ ^[0-9a-f]{64}$ ]] && [[ "$l" =~ ^[0-9a-f]{64}$ ]] && [ "$(macos_major)" -ge "$o" ]
    return
  done <<< "$D3DMETAL_RELEASES"
  return 1
}
# 이 맥에서 받을 수 있는 판 (쉼표로)
d3dmetal_dl_list() { local v out=""; for v in 4 3; do d3dmetal_pick "$v" && out="${out:+$out,}$v"; done; echo "$out"; }
d3dmetal_dl_ready() { [ -n "$(d3dmetal_dl_list)" ]; }
d3dmetal_default_ver() { if d3dmetal_pick 4; then echo 4; else echo 3; fi; }
d3dmetal_license_file() { # <판>  받은 사용권 파일 경로를 찍어요 (체크섬 확인)
  local f
  d3dmetal_pick "$1" || die "이 맥에서는 D3DMetal을 받을 수 없어요. Apple에서 직접 받아 가져와 주세요."
  f="$CACHE_DIR/d3dmetal-$D3DMETAL_LICENSE_SHA256.rtf"
  mkdir -p "$CACHE_DIR"
  if ! { [ -f "$f" ] && [ "$(sha_of "$f")" = "$D3DMETAL_LICENSE_SHA256" ]; }; then
    curl -fsL --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 20 -o "$f.part" "$D3DMETAL_LICENSE_URL" ||
      { rm -f "$f.part"; die "Apple 사용권을 받지 못했어요."; }
    [ "$(sha_of "$f.part")" = "$D3DMETAL_LICENSE_SHA256" ] || { rm -f "$f.part"; die "Apple 사용권 파일이 올린 것과 달라요."; }
    mv "$f.part" "$f"
  fi
  echo "$f"
}
d3dmetal_ver_arg() { case "${1:-}" in 3|4) echo "$1" ;; "") d3dmetal_default_ver ;; *) die "D3DMetal 판은 4 또는 3" ;; esac; }
cmd_d3dmetal_license() { local f; f="$(d3dmetal_license_file "$(d3dmetal_ver_arg "${1:-}")")"; textutil -convert txt -stdout "$f"; }
cmd_get_d3dmetal() { # --accept [4|3]   그 판을 받아서 가져와요 (이미 받아 둔 압축이 있으면 그걸 써요)
  local tmp cached lic ver
  [ "${1:-}" = --accept ] || die "Apple 사용권에 동의해야 D3DMetal을 받을 수 있어요."
  ver="$(d3dmetal_ver_arg "${2:-}")"
  lic="$(d3dmetal_license_file "$ver")"
  d3dmetal_pick "$ver" || true
  cached="$CACHE_DIR/$D3DMETAL_ARCHIVE"
  mkdir -p "$APP_HOME" "$CACHE_DIR"; rm -rf "$APP_HOME"/.d3dmetal-new.*
  tmp="$(mktemp -d "$APP_HOME/.d3dmetal-new.XXXXXX")"
  if [ -f "$cached" ] && [ "$(sha_of "$cached")" = "$D3DMETAL_SHA256" ]; then
    note "받아 둔 D3DMetal을 써요."
  else
    say "D3DMetal 받기 (약 %sMB)" "$D3DMETAL_MB"
    download "$D3DMETAL_URL" "$tmp/d.tar.xz" "D3DMetal" || { rm -rf "$tmp"; die "D3DMetal을 받지 못했어요."; }
    [ "$(sha_of "$tmp/d.tar.xz")" = "$D3DMETAL_SHA256" ] || { rm -rf "$tmp"; die "D3DMetal 체크섬이 맞지 않아요."; }
    mv "$tmp/d.tar.xz" "$cached"
  fi
  mkdir -p "$tmp/x"
  tar -xJf "$cached" -C "$tmp/x" || { rm -rf "$tmp"; die "압축을 풀지 못했어요."; }
  xattr -dr com.apple.quarantine "$tmp/x" 2>/dev/null || true
  ( D3DMETAL_NO_HINT=1 cmd_gptk_import "$tmp/x" ) || { rm -rf "$tmp"; exit 1; }   # Apple 서명 확인은 가져오기가 해요
  touch "$ENGINE_DIR/d3dmetal/.chosen"   # 설정에서 고른 판: 3이어도 4로 올리라고 권하지 않아요
  cp "$lic" "$ENGINE_DIR/d3dmetal/License.rtf"
  for f in "$tmp/x"/*.rtf; do [ -f "$f" ] && cp "$f" "$ENGINE_DIR/d3dmetal/"; done
  echo "$D3DMETAL_LICENSE_SHA256" > "$ENGINE_DIR/d3dmetal/.license-accepted"
  rm -rf "$tmp"
}
d3dmetal_hint() { # <버전>
  [ -z "${D3DMETAL_NO_HINT:-}" ] || return 0
  local M; M="$(macos_version)"; M="${M%%.*}"
  [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -ge $D3DMETAL_MIN_MACOS ] || return 0
  [[ "${1%%.*}" =~ ^[0-9]+$ ]] && [ "${1%%.*}" -lt 4 ] || return 0
  warn "D3DMetal 4.0 베타를 권해요. Apple에서 4.0 베타를 받아 다시 가져와 주세요."
}
engine_current() { cat "$WINE_DIR/.silver-engine" 2>/dev/null || echo none; }
# 가져와 둔 D3DMetal(engines/)과 Wine에 넣은 것이 다른가요: 새 판을 다시 가져오면 엔진 이름은 같아도 파일을 다시 넣어야 해요
d3dmetal_stale() {
  local a="$ENGINE_DIR/d3dmetal/external" b="$WINE_DIR/lib/external" f
  [ -d "$a/D3DMetal.framework" ] && [ -s "$ENGINE_DIR/d3dmetal/VERSION" ] || return 1   # 가져오다 만 것(VERSION을 맨 끝에 써요)은 넣지 않아요
  for f in D3DMetal.framework/Versions/A/Resources/Info.plist libd3dshared.dylib; do cmp -s "$a/$f" "$b/$f" || return 0; done
  return 1
}
gfx_files() { # <wine lib/wine 폴더> 안의 바꿀 파일 목록 (상대 경로)
  local base="$1" n d
  for d in x86_64-windows x86_64-unix; do
    for n in $GFX_DLLS; do
      for f in "$base/$d/$n.dll" "$base/$d/$n.so"; do [ -e "$f" ] || [ -L "$f" ] && echo "$d/$(basename "$f")"; done
    done
  done
}
# D3DMetal일 때 GPTK가 채우지 않은 Wine 원래 DLL(GFX_KEEP_WINE)을 백업에서 되살려요. 되살린 게 있으면 0을 돌려줘요.
gfx_keep_wine() {
  local lw="$WINE_DIR/lib/wine" n d f got=1
  for n in $GFX_KEEP_WINE; do
    for d in x86_64-windows x86_64-unix; do
      for f in "$n.dll" "$n.so"; do
        if [ -e "$GFX_BK/$d/$f" ] && [ ! -e "$lw/$d/$f" ] && [ ! -L "$lw/$d/$f" ]; then
          cp -P "$GFX_BK/$d/$f" "$lw/$d/$f" && got=0
        fi
      done
    done
  done
  return $got
}
engine_apply() { # <d3dmetal|dxmt> [force]  force: 같은 엔진이어도 파일을 다시 넣어요 (고치기)
  local want="$1" cur lw="$WINE_DIR/lib/wine" bk="$GFX_BK" f
  # arm64 Wine은 자기 그래픽 파일만 써요. 고른 엔진은 설정에 그대로 남아서 기본 Wine으로 돌아가면 다시 들어가요.
  runtime_arm64 && return 0
  cur="$(engine_current)"
  # 새로 가져온 D3DMetal은 공식 실행기와 게임이 꺼져 있을 때만 넣어요 (떠 있는 Wine이 쓰는 파일을 바꾸지 않게)
  if [ "$cur" = "$want" ] && [ "${2:-}" != force ] && ! { [ "$want" = d3dmetal ] && d3dmetal_stale && ! launcher_up && ! game_up; }; then
    # 예전 판이 d3d9까지 지운 D3DMetal 설치를 여기서 고쳐요 (게임 시작·실행기 열기 때마다 지나가요)
    # mscoree,mshtml=: Mono/Gecko 설치 창을 띄우지 않아요 (cmd_init_prefix와 같아요). 띄우면 창을 닫을 때까지 멈춰요.
    if [ "$cur" = d3dmetal ] && gfx_keep_wine && [ -d "$DRIVE_C" ]; then WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -u >/dev/null 2>&1 || true; fi
    return 0
  fi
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
      cp "$ENGINE_DIR/d3dmetal/external/libd3dshared.dylib" "$WINE_DIR/lib/external/"
      gfx_keep_wine || true ;;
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
  [ -d "$DRIVE_C" ] && WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -u >/dev/null 2>&1 || true
}
cmd_engine() {
  need_wine
  if [ -z "${1:-}" ]; then echo "engine=$(engine_current) (설정: $(setting engine))"; return; fi
  engine_apply "$1"; cmd_set engine "$1" >/dev/null; note "엔진: %s" "$1"
}

# ---------- 게임 ----------
# 런처가 받아 둔 공식 설치 파일(데이터 폴더의 cache/installer)을 찾아요. 가장 최근 것 하나.
# 다운로드 폴더와 바탕화면은 보지 않아요: 상태를 볼 때마다 읽으면 macOS가 런처를 켤 때마다(새 버전마다) 접근 권한을 물어요.
# 사용자가 직접 받은 설치 파일은 ‘설치 파일로 설치…’에서 고르면 돼요.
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
  echo "설치 창이 뜨면 안내대로 진행해요. 설치 위치는 C:\\Program Files\\SilverPalaceLauncherGlobal 그대로 두세요 (Z:\\Volumes\\… 경로를 고르면 남은 공간이 -1B로 나와요)."
  echo "설치가 끝나고 창을 닫으면 런처가 실행 파일을 찾아요."
  apply_settings
  # 설치 프로그램은 마지막에 공식 실행기를 켜요. 예전에는 모든 Wine 프로세스가 끝나기를(wineserver -w) 기다려서, 공식 실행기를
  # 닫아도(트레이로 숨어요) ‘설치 프로그램 실행’에서 계속 멈춰 있었어요 (12/16 폴란드 보고). 이제 설치 프로그램이 끝나거나,
  # 실행기가 설치되어 떠 있으면 다음으로 넘어가요. 떠 있는 실행기는 다운로드가 그대로 이어 써요 (game_update_start).
  local pid rc=0 t=0
  (cd "$(dirname "$exe")" && w "$exe") >"$log" 2>&1 & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 2
    if launcher_ours; then t=$((t + 2)); [ "$t" -ge 10 ] && break; fi   # 실행기가 뜬 뒤 10초 (설치 프로그램이 마무리할 시간)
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
    r="$(SPWIN_DIALOG_SIZE=544x354 SPWIN_SKIP_IF_DIALOG=1 SPWIN_EVERY_MS=20000 SPWIN_MAX_CLICKS=2 SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" \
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
  say "게임 파일 가져오기"
  rm -rf "$GAME_ROOT"; mkdir -p "$(dirname "$GAME_ROOT")"
  # 같은 APFS 디스크면 복제(공간 거의 안 씀), 아니면 복사
  cp -cR "$src" "$GAME_ROOT" 2>/dev/null || ditto "$src" "$GAME_ROOT"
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
  write_from "$EXES_HISTORY" tail -n 50 "$EXES_HISTORY" || true
  return 0
}
# 적어 둔 실행 파일이 비었거나 없으면 (직접 고른 게 아닐 때) 다시 찾아요. 공식 실행기가 패치나 자체 업데이트로 파일을
# 잠깐 바꾸는 사이에 찾은 빈 결과가 남으면 앱이 '설치' 화면(게임 다시 받기)에 갇혀요 (이슈 #11). 상태(6초마다)가
# 부르니 30초에 한 번까지만 찾아요.
EXES_RESCAN="$APP_HOME/.exes-rescan"
exes_refresh() {
  local g l now last=0
  [ -d "$DRIVE_C" ] && [ -f "$APP_HOME/exes.conf" ] || return 0   # 없으면 exe_of가 처음 찾아요
  grep -qx 'manual=1' "$APP_HOME/exes.conf" 2>/dev/null && return 0
  g="$(exe_of game)"; l="$(exe_of launcher)"
  if [ -n "$g" ] && [ -f "$g" ] && [ -n "$l" ] && [ -f "$l" ]; then return 0; fi
  now="$(date +%s)"; if [ -f "$EXES_RESCAN" ]; then read -r last < "$EXES_RESCAN" || true; fi
  [[ "$last" =~ ^[0-9]+$ ]] || last=0
  [ $((now - last)) -ge 30 ] || return 0
  echo "$now" > "$EXES_RESCAN"
  EXES_WHY=rescan find_exes >/dev/null 2>&1 || true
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

cmd_play() { # [--official|--launcher|--direct]
  need_prefix
  if macos_old; then warn "macOS 26.2에서는 게임 창이 뜨지 않고 메모리만 늘어난다는 보고가 있어요. 26.6과 27에서는 게임이 켜졌어요. 게임이 안 켜지면 macOS를 업데이트해 주세요."; fi
  if ! game_up; then   # 그래픽이나 언어를 못 바꿔도 게임은 켜요
    ( start_preset_apply ) || true
    power_preset || true
    ( dx_apply ) || true
    ( rt_off_apply ) >/dev/null 2>&1 || true
    ( hdr_off_apply ) >/dev/null 2>&1 || true
    game_lang_apply || true
    pad_icons_apply || true
    ( web_gpu_apply ) >/dev/null 2>&1 || true
    ( fsr_fg_apply ) >/dev/null 2>&1 || true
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
  game_up && { note "게임이 이미 켜져 있어요."; return 0; }
  t0="$(now_ms)"
  mkdir -p "$LOG_DIR"; log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  # 켜는 동안에는 숨김 지기가 미리 켜 둔 실행기를 멈추거나 끄지 않아요
  echo $$ > "$PLAY_STARTING"; trap 'rm -f "$PLAY_STARTING"' EXIT
  mkdir -p "$PLAY_DIR"; rm -f "$GAMEWIN_FLAG"   # 이번 판에서 게임 창을 봤다는 표시 (메모리 지킴이가 봐요)
  say "게임을 켜는 중"
  # 바꾼 설정을 아직 모르는 실행기(MetalFX 같은 환경 값)는 껐다가 새로 켜요 (게임을 받는 중이면 그대로 두고 다음에 해요).
  # 화면 배율이 바뀌어 Retina 모드가 달라졌을 때도요. 그때는 Wine 데스크톱도 새 값으로 켜지게 Wine이 다 꺼질 때까지 기다려요.
  local rs=0; if retina_stale; then rs=1; fi
  if { [ -f "$LAUNCHER_STALE" ] || [ "$rs" = 1 ]; } && launcher_up && ! launcher_downloading; then
    cmd_launcher_quit >/dev/null 2>&1 || true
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
  while IFS= read -r line; do
    line="${line%$'\r'}"; echo "$line" >> "$log"
    ms=""; [[ "$line" =~ ms=([0-9]+) ]] && ms="${BASH_REMATCH[1]}"
    case "$line" in
      event=window*) tw="$ms"; progress 40 "게임 시작을 누르는 중" ;;
      event=click*) [ -n "$tc" ] || tc="$ms"; clicks=$((clicks + 1)) ;;
      event=dialog*\ n=1) dialogs=$((dialogs + 1)) ;;   # 알림 창 수 (같은 창을 다시 누른 건 빼요)
      event=game\ *) tg="$ms"; progress 70 "게임을 여는 중" ;;
      event=gamewin*) tgw="$ms"; : > "$GAMEWIN_FLAG"; progress 100 "게임 창까지 %s초 걸렸어요" "$(secs_since "$tgw" "$t0")" ;;
      result=*) res="${line#result=}" ;;
    esac
  # 게임시작 중에 ‘실행기 보기’를 누르면 spwin이 그동안 숨기지 않게 표시 파일 경로를 넘겨요 (게임 시작은 느린 간격으로 계속 눌러요)
  done < <(SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" /start "${START_AT[@]}" "${DIALOG_OK_AT[@]}" 300 "$(winpath "$(game_dir)/Downloading")" 2>/dev/null)
  # 실행기가 받다 만 업데이트를 이어 받느라 게임을 켜지 않았으면 받는 중이라고 알려요
  case "$res" in nogame|nowindow) if launcher_downloading; then res=download; fi ;; esac
  # 기다리는 동안 메모리 지킴이가 게임을 껐으면 (창 없이 메모리가 한도를 넘었어요) 그렇게 알려요. 앱은 다시 시도하지 않고
  # 알림을 띄워요 (status의 mem_quit).
  if [ "$res" != ok ] && mem_quit_since "$((t0 / 1000))"; then res=memory; fi
  echo "play_result=${res:-none}"
  echo "$(date '+%Y-%m-%d %H:%M:%S') from=$from window=$(secs_since "$tw" "$t0") click=$(secs_since "$tc" "$t0") game=$(secs_since "$tg" "$t0") gamewin=$(secs_since "$tgw" "$t0") clicks=$clicks dialogs=$dialogs result=${res:-none}" >> "$PLAY_TIMES"
  case "$res" in
    ok)
      # 게임 창이 뜨고 조금 뒤에 숨긴 공식 실행기를 꺼요 (실행기는 쉬지 않고 CPU 코어 하나를 써요)
      nohup /bin/bash "${BASH_SOURCE[0]}" launcher-close-soon >/dev/null 2>&1 &
      return 0 ;;
    nogamewin) note "게임은 켜졌는데 창이 아직 안 보여요. 처음 켤 때는 더 걸릴 수 있어요."; return 0 ;;
    download) note "업데이트를 받는 중이에요. 다 받으면 게임시작을 다시 눌러 주세요."; return 0 ;;
    memory) note "게임 창이 뜨기 전에 메모리를 너무 많이 써서 게임을 껐어요."; return 0 ;;
    gameexit) die "게임이 켜졌다가 창이 뜨기 전에 꺼졌어요. ‘기록’에서 자세한 내용을 볼 수 있어요." ;;
    nowindow) die "공식 실행기 창이 뜨지 않았어요. ‘실행기 보기’로 실행기를 확인해 주세요." ;;
    *) die "게임이 켜지지 않았어요. ‘실행기 보기’로 실행기 화면을 확인해 주세요." ;;
  esac
}
secs_since() { if [ -n "$1" ]; then awk -v a="$1" -v b="$2" 'BEGIN {printf "%.1f", (a - b) / 1000}'; else echo -; fi; }   # <ms> <기준 ms> → 초
# 맥 경로를 Wine 안 경로로 (C: 드라이브 안이면 C:\…, 아니면 맥 전체가 보이는 Z:\…)
winpath() { local p="$1"; case "$p" in "$DRIVE_C"/*) p="C:${p#"$DRIVE_C"}" ;; *) p="Z:$p" ;; esac; printf '%s' "${p//\//\\}"; }

# 강제 종료 단추: 게임, 공식 실행기, 이 런처의 Wine을 모두 꺼요. wineserver -k로 먼저 정리하고, 5초 안에 안 꺼진 것
# (멈춘 게임, wineserver가 먼저 없어진 뒤 남은 .exe)은 이 런처의 Wine으로 확인된 것만 KILL로 꺼요. 다른 Wine은 건드리지 않아요.
cmd_stop() {
  local i p lw
  prefix_free
  if pid_file_alive "$PREFIX_MAKING"; then setup_note "force quit while the Windows environment was still being made"; fi
  { mkdir -p "$PLAY_DIR" && date +%s > "$STOP_FLAG"; } 2>/dev/null || true
  launcher_resume; rm -f "$WARM_FLAG"
  [ -x "$WINE_DIR/bin/wineserver" ] && { wserver -k 2>/dev/null || true; }
  for i in 1 2 3 4 5 6 7 8 9 10; do { wine_running || game_up || launcher_up; } || break; sleep 0.5; done
  if wine_running || game_up; then
    lw="$(wine_pids_lsof both)"
    for p in $lw $(game_pids_wine "$lw"); do kill -KILL "$p" 2>/dev/null || true; done
    for i in 1 2 3 4 5 6; do wine_running || break; sleep 0.5; done
  fi
  launcher_up && launcher_signal KILL
  wine_orphans_kill
  rm -f "$PAUSED_FLAG"
  note "Wine 프로세스를 모두 껐어요."
}
# 고치기 단추: 런처 쪽 상태만 처음처럼 맞춰요. 게임 파일은 건드리지 않아요 (게임 파일 검사는 공식 실행기 몫이에요).
#   남은 Wine 프로세스와 표시 파일 정리 → Wine이 안 돌면 다시 깔기 → 레지스트리 설정 다시 쓰기 → 그래픽 파일 다시 넣기
cmd_repair() {
  local i eng
  home_missing && die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")"
  prefix_free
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
  if prefix_ok && [ ! -f "$PREFIX_PENDING" ]; then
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
    rm -f "$APP_HOME/exes.conf"; EXES_WHY=repair find_exes >/dev/null || true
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
DL_APPLY="$CACHE_DIR/download-applying"   # "<받는 폴더가 없어진 때> <마지막으로 푸는 걸 본 때>" (0 0: 아직 받는 폴더가 있어요)
DL_APPLY_MAX=7200    # 받는 폴더가 없어지고 이만큼(초) 지나면 무엇이 바뀌든 다 끝난 걸로 봐요 (실행기가 끝없이 떠 있지 않게)
DL_APPLY_OPEN=600    # 새로 쓰는 파일 없이 열어 두기만 한 건 이만큼(초)까지만 기다려요
LAUNCHER_PAT='SilverPalace(Launcher|Monitor)Global\.exe|SilverPalaceLauncherGlobal.Launcher\.exe'
res_exe() { # <이름>  앱에 함께 든 Windows 도우미 (앱 안에서는 이 스크립트 옆, 저장소에서는 build/ 아래)
  local d f; d="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  for f in "$d/$1" "$d/build/Silver Palace Launcher.app/Contents/Resources/$1"; do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  return 1
}
spwin_exe() { res_exe spwin.exe; }
# 그래픽 점검 (spgfx.exe): 게임 없이 Wine 안에서, 지금 그래픽 엔진(DXMT나 D3DMetal)이 게임에게 알려 주는 값과 GPU 시계가
# 언리얼 엔진이 묻는 방식에 답하는지를 찍어요. "ZERO"로 시작하는 줄이 문제예요. 창을 띄우지 않고 아무것도 바꾸지 않아요.
# 스스로 25초 안에 끝나고, 여기서도 40초까지만 기다려요. 결과는 logs/gfx-probe-*.txt에 남고 문제 보고에 들어가요.
gfx_probe_exe() { res_exe spgfx.exe; }
gfx_probe_run() { w "$1" 2>&1 | tr -d '\r'; return "${PIPESTATUS[0]}"; }
cmd_gfx_probe() {
  local e f rc=0 p lw
  e="$(gfx_probe_exe)" || die "그래픽 점검 파일(spgfx.exe)이 없어요."
  need_prefix
  mkdir -p "$LOG_DIR"; f="$LOG_DIR/gfx-probe-$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "Graphics check-up, $(date '+%Y-%m-%d %H:%M:%S %z'): engine=$(engine_current) runtime=$(runtime_active) macOS $(sw_vers -productVersion 2>/dev/null || echo '?') $(sysctl -n hw.model 2>/dev/null || echo '?')"
    timed 40 gfx_probe_run "$e" || rc=$?
    echo "exit=$rc"
  } > "$f" 2>/dev/null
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
# 이 런처의 Wine에서 도는 프로세스인가요? 작업 폴더가 이 prefix 안이거나 (보통), 이 런처의 Wine 파일을 올려 쓰고 있으면요
# (설치 프로그램이 다운로드 폴더에서 띄운 실행기는 작업 폴더가 거기일 수 있어요). CrossOver 같은 다른 Wine은 둘 다 아니에요
pid_ours() { # <pid>
  local real; wine_pid_in_prefix "$1" && return 0
  real="$(home_real)/wine/"
  [ "$(timed 3 lsof -a -p "$1" -d txt -Fn 2>/dev/null | grep -cE "^n($(re_escape "$WINE_DIR/")|$(re_escape "$real"))" || true)" -gt 0 ]
}
launcher_ours() { local p; for p in $(launcher_pids); do pid_ours "$p" && return 0; done; return 1; }   # 이 런처의 Wine에서 도는 실행기만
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
    bytes=$(( $(kb_of "$dl" || true) * 1024 ))
    parts="$(find "$dl" -type f -name '*.zip.[0-9]*' 2>/dev/null | wc -l | tr -d ' ' || true)"   # 실행기가 그사이 지운 파일이 있으면 find가 실패해요
    if [ "$last" -gt 0 ] && [ "$bytes" -gt "$lastb" ]; then
      state=downloading; changed=$now
      [ "$now" -gt "$last" ] && rate=$(( (bytes - lastb) / (now - last) / 1048576 ))
    elif [ "$last" -gt 0 ] && [ "$bytes" -lt "$lastb" ]; then state=installing; changed=$now
    elif [ "$last" -eq 0 ]; then state=downloading   # 첫 표본: 아직 비교할 게 없어요
    # 그대로인 채로 실행기가 꺼져 있으면 30초, 떠 있으면 90초(푸는 중이나 잠깐 쉬는 틈일 수 있어요) 넘으면 멈춘 거예요
    elif ! launcher_up && [ $(( now - ${changed:-0} )) -gt 30 ]; then state=paused
    elif [ $(( now - ${changed:-0} )) -gt 90 ]; then
      if ! launcher_up; then state=paused
      # 다 받고 나면 공식 실행기는 ‘설치 중’에 받은 조각을 먼저 읽어 확인하고 풀어요. 그동안 받는 폴더 크기는 그대로라
      # 멈춘 것처럼 보여요(2026-12-16 보고: 44.1 GB에서 ‘멈춤’, 공식 실행기는 Installing). 그때는 푸는 중이에요.
      elif dl_busy "$dir" "$dl"; then state=installing
      else state=stalled; fi
    else state=downloading; fi
    [ "${changed:-0}" -gt 0 ] || changed=$now
    if launcher_up; then dl_apply_note 0 0; fi   # 이 폴더가 없어진 뒤에도 푸는 중인지 dl_applying이 봐요
  else
    if dl_applying "$dir" "$now"; then state=installing
    elif [ -f "$dir/SilverPalaceClient.exe" ]; then state='done'; else state=none; fi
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
  # 새 버전 패치(사전 다운로드 포함)는 Downloading/<지금 버전>_<새 버전>/ 에 큰 임시 파일로 받아요
  local t; t="$(ls -1d "$dl"/*_*/ 2>/dev/null | head -1 || true)"; t="${t%/}"; t="${t##*/}"
  echo "target=${t:+${t#*_}}"
  [ -f "$DL_RESULT" ] && echo "last_result=$(cat "$DL_RESULT")"
  return 0
}
# 이어 받기: 받다 멈춘(일시정지했거나 중간에 끈) 받기를 공식 실행기의 ‘계속 다운로드’ 단추로 다시 시작해요. 게임시작처럼
# 숨긴 실행기가 자기 단추를 누르게 해요(같은 자리). 그 단추는 누를 때마다 받기와 일시정지가 바뀌어서, 누르기 전에
# 4초 동안 받는 폴더가 그대로인지 보고(커지거나 줄면 이미 받거나 푸는 중이라 누르지 않아요), 딱 한 번만 누른 뒤
# 폴더가 다시 커지는지 10초 동안 확인해요.
dl_kb() { du -sk "$1" 2>/dev/null | awk '{print $1 + 0}'; }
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
  local t="$DL_APPLY.$$"
  { mkdir -p "$CACHE_DIR" && echo "$1 $2" > "$t" && mv -f "$t" "$DL_APPLY"; } 2>/dev/null || rm -f "$t" 2>/dev/null || true
}
dl_applying() { # <게임 폴더> <지금>
  local gone="" seen="" now="$2"
  [ -f "$DL_APPLY" ] || return 1
  if game_up; then rm -f "$DL_APPLY"; return 1; fi   # 게임이 켜졌으면 다 푼 거예요
  launcher_up || return 1
  read -r gone seen < "$DL_APPLY" 2>/dev/null || true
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
  need_prefix
  game_up && die "게임을 켜 둔 동안에는 이어 받을 수 없어요."
  dl="$(game_dir)/Downloading"
  [ -d "$dl" ] || die "이어 받을 게 없어요."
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
  b0="$(dl_kb "$dl")"; sleep 4; b1="$(dl_kb "$dl")"
  if [ "$b1" != "$b0" ]; then echo "download_resume=already"; return 0; fi
  # 다 받고 푸는(설치 중인) 실행기에는 누를 단추가 없어요. 누르지 않고 기다리게 해요
  if dl_busy "$(game_dir)" "$dl"; then say "공식 실행기가 받은 파일을 풀고 있어요. 끝날 때까지 기다려 주세요."; echo "download_resume=installing"; return 0; fi
  # 한 번만 눌러요: 창이 있으면 곧바로 누르고, 다음 누름(10초 뒤) 전에 끝나게 8초만 줘요
  SPWIN_SHOW_FLAG="$(winpath "$SHOW_FLAG")" w "$e" /start "${START_AT[@]}" "${DIALOG_OK_AT[@]}" 8 "$(winpath "$dl")" >/dev/null 2>&1 || true
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    [ "$(dl_kb "$dl")" -gt "$b1" ] && { echo "download_resume=ok"; return 0; }
  done
  die "이어 받지 못했어요. ‘실행기 보기’로 공식 실행기에서 계속 다운로드를 눌러 주세요."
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
  note "공식 실행기를 껐어요."
}
# 공식 실행기(와 숨김 지기)만 꺼요. 게임 프로세스는 명령줄이 실행기 이름과 겹쳐도 건드리지 않아요 (launcher_pids).
launcher_stop() {
  [ -f "$KEEPER_PID" ] && kill "$(cat "$KEEPER_PID")" 2>/dev/null || true
  rm -f "$KEEPER_PID" "$WARM_FLAG"
  launcher_kill
}
# 이 런처의 Wine(작업 폴더가 이 런처의 prefix 안)에서 도는 실행기에만 신호를 보내요. CrossOver 같은 다른 Wine의 실행기는 건드리지 않아요
launcher_signal() { local p s; for p in $(launcher_pids); do pid_ours "$p" || continue; for s in "$@"; do kill -"$s" "$p" 2>/dev/null || true; done; done; }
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
wine_orphans() { # 찍기만 해요 (한 줄에 pid 하나)
  local p real
  real="$(home_real)/wine/"
  for p in $(pgrep -f '\.exe' 2>/dev/null || true); do
    # grep -q는 첫 줄에서 멈춰서 lsof가 SIGPIPE로 끝나면 pipefail 때문에 거짓이 돼요. 그래서 끝까지 읽고 세요
    [ "$(timed 3 lsof -a -p "$p" -d txt -Fn 2>/dev/null | grep -cE "^n($(re_escape "$WINE_DIR/")|$(re_escape "$real"))" || true)" -gt 0 ] \
      && echo "$p"
  done
  return 0
}
wine_orphans_kill() { local p; for p in $(wine_orphans); do kill -KILL "$p" 2>/dev/null || true; done; }
# 적어 둔 pid만 멈춰요. 멈춘 다음에 다시 봐요: 그사이 게임시작이나 ‘실행기 보기’가 실행기를 깨웠으면 멈춘 걸 풀어요
# (깨운 뒤에 멈춰 두지 않게)
launcher_pause() {
  local p
  local q; for q in $(launcher_pids); do pid_ours "$q" && echo "$q"; done > "$PAUSED_FLAG"   # 다른 Wine의 실행기는 멈추지 않아요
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
  # 공식 실행기는 깔렸는데 게임이 없으면 앱의 다운로드 단추가 이 명령을 불러요. 그때도 ‘게임 받기’를 대신 눌러요
  [ $show = 1 ] || first_download_press
}
# 진단 기록 (설정 wine_log): 게임이 창 없이 멈추거나 메모리만 느는 맥에서, Wine이 무엇을 하고 있었는지 적어 보내게 해요.
# 게임은 공식 실행기의 자식이라 실행기를 켤 때 준 값을 물려받고, 적는 곳도 실행기 로그예요.
#   오류와 빠진 기능 알림(err, fixme), 올린 DLL(loaddll), 예외(seh), 메모리 할당(virtual: 금방 커져서 아래처럼 크기를 묶어요).
#   0.3.16에서는 메모리 할당이 2단계에만 있었어요. 조용히 도는 스레드는 그것 없이는 안 보여서 이제 늘 같이 적어요 (2는 1과 같아요).
#   heap, relay, process 채널은 쓰지 않아요 (너무 크고, 타이밍을 바꾸고, 명령줄을 찍어요).
WINE_LOG_CHANNELS="err+all,fixme+all,+loaddll,+seh,+virtual,+pid,+tid,+timestamp"
WINE_LOG_HEAD=8388608    # 로그 앞부분 8MB는 <로그>에
WINE_LOG_PART=12582912   # 그 뒤는 <로그>.tail-a와 .tail-b에 12MB씩 번갈아 (늘 마지막 12MB 넘게 남아요)
WINE_LOG_VHEAD=4194304   # 메모리 할당 줄은 따로 <로그>.virt에: 앞부분 4MB,
WINE_LOG_VPART=8388608   # 그 뒤는 <로그>.virt.tail-a와 .tail-b에 8MB씩 번갈아
# 표준 입력을 받아 위 크기대로 나눠 적어요. 디스크를 채우지 않으면서 처음과 마지막(되풀이되는 부분)을 남겨요.
# 메모리 할당 줄(:trace:virtual:)은 다른 줄보다 훨씬 많아서 따로 담아요: 같이 두면 게임이 올린 DLL, 오류, 예외 줄이 앞부분에서
# 밀려나요. 할당 뒤마다 찍히는 영역 덤프는 머리 줄(View:)만 남기고 쪽 범위 줄은 버려요.
wine_log_writer() { # <로그>
  rm -f "$1.tail-a" "$1.tail-b" "$1.tail-cur" "$1.virt" "$1.virt.tail-a" "$1.virt.tail-b" "$1.virt.tail-cur"
  # 오류, 빠진 기능, 예외, DLL 줄은 줄마다 바로 디스크에 적어요 (멈추기 직전 줄이 중요해요). 메모리 할당 줄은 256줄씩 모아
  # 적어요. 꼬리로 넘어갈 때마다 지금 쓰는 꼬리가 어느 쪽인지 .tail-cur에 적어 둬요 (파일 시각은 초 단위라 못 믿어요).
  LC_ALL=C awk -v f="$1" -v head="$WINE_LOG_HEAD" -v part="$WINE_LOG_PART" -v vhead="$WINE_LOG_VHEAD" -v vpart="$WINE_LOG_VPART" '
    function put(i, line,   cur) {
      if (n[i] >= lim[i]) {
        close(out[i]); cur = ((++k[i] % 2) ? "a" : "b"); out[i] = base[i] ".tail-" cur; n[i] = 0; lim[i] = rot[i]
        print cur > (base[i] ".tail-cur"); close(base[i] ".tail-cur") }
      print line > out[i]; n[i] += length(line) + 1
    }
    BEGIN { base[1] = f; out[1] = f; lim[1] = head; rot[1] = part; base[2] = f ".virt"; out[2] = f ".virt"; lim[2] = vhead; rot[2] = vpart
      printf "" > out[1] }
    index($0, ":trace:virtual:") {
      if (index($0, ":dump_view ") && !index($0, ":dump_view View: ")) next
      put(2, $0); if (++c >= 256) { fflush(out[2]); c = 0 }
      next }
    { put(1, $0); fflush(out[1]) }' 2>/dev/null || true
}
# 진단 기록의 조각들을 적힌 순서대로: 앞부분, 더 오래된 꼬리, 새 꼬리
wine_log_parts() { # <로그>
  local a="$1.tail-a" b="$1.tail-b"
  echo "$1"
  if [ -f "$a" ] && [ -f "$b" ]; then
    if [ "$(cat "$1.tail-cur" 2>/dev/null || true)" = a ]; then echo "$b"; echo "$a"; else echo "$a"; echo "$b"; fi
  elif [ -f "$a" ]; then echo "$a"; fi
}
wine_log_files() { wine_log_parts "$1"; echo "$1.tail-cur"; wine_log_parts "$1.virt"; echo "$1.virt.tail-cur"; }   # <로그>  조각과 조각 순서 표시, 메모리 호출 쪽까지
# 진단 기록 전체(앞부분 + 꼬리 두 조각)를 한 번 훑어 보고서에 넣을 요약을 뽑는 awk. 줄마다 "<꼬리표>\t<줄 세울 값>\t<내용>"으로
# 찍고, 줄 세우기와 자르기는 digest_part가 해요. macOS awk(BSD)로 돌아가요: printf 인자 안의 비교는 꼭 괄호로 싸요.
#   S 전체 줄 수 · P 프로세스(pid: 프로그램) · K 줄의 종류(등급:채널:함수) · N 전체의 30%를 넘는 종류(꼬리에서 빼요)
#   E 오류 줄 전체 · F 빠진 기능 줄 · X 예외(코드, 주소, 모듈) · L 예외 줄과 그 뒤 세 줄 · G 게임 프로세스가 마지막에 올린 모듈
#   V 메모리 호출(스레드, 크기, 종류별 횟수) · W 스레드마다 달라고 한 메모리 합 · M 게임의 마지막 메모리 호출
#   D 게임에서 자주 찍힌 메모리 영역 · B 게임에서 큰 메모리 영역
WINE_DIGEST_AWK='
function hx(s) { s = toupper(s); sub(/^0X/, "", s); while (length(s) < 16) s = "0" s; return s }
function hnum(s,   i, n) { n = 0; for (i = 1; i <= length(s); i++) n = n * 16 + index("0123456789ABCDEF", substr(s, i, 1)) - 1; return n }
function tohex(n,   s, d) { if (n <= 0) return "0"; s = ""; while (n > 0) { d = n % 16; s = substr("0123456789abcdef", d + 1, 1) s; n = (n - d) / 16 } return s }
function clip(s, n) { return substr(s, 1, n) }
function modof(pid, addr,   i, best, bi, a, d) {
  a = hx(addr); best = ""; bi = 0
  for (i = 1; i <= mn[pid]; i++) if ((mb[pid, i] "") <= (a "") && (bi == 0 || (mb[pid, i] "") > (best ""))) { best = mb[pid, i]; bi = i }
  if (!bi) return "below every module"
  if (addr == "?") return "no address"
  if (substr(a, 1, 4) != "0000") return "high address, not in a module"
  d = hnum(substr(a, 5)) - hnum(substr(best, 5))
  if (d > 1073741824) return "not in a module"
  return mname[pid, bi] "+0x" tohex(d)
}
{ if (index($0, "\r")) sub(/\r$/, ""); if (index($0, "\t")) gsub(/\t/, " ") }   # 거의 모든 줄에 없어서, 있을 때만 바꿔요
!/^[0-9]+\.[0-9]+:[0-9a-f]+:[0-9a-f]+:[a-z]+:/ { other++; next }
{
  total++; r = $0
  c = index(r, ":"); t = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); pid = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); tid = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); cls = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, ":"); ch = substr(r, 1, c - 1); r = substr(r, c + 1)
  c = index(r, " "); if (c) { fn = substr(r, 1, c - 1); txt = substr(r, c + 1) } else { fn = r; txt = "" }
  pt = pid ":" tid; kind = cls ":" ch ":" fn
  if (t0 == "" || t + 0 < t0 + 0) t0 = t
  if (t + 0 > t1 + 0) t1 = t
  if (!(pid in pl)) { pf[pid] = t; pe[pid] = t; po[++np] = pid }
  pl[pid]++; if (t + 0 > pe[pid] + 0) pe[pid] = t
  if (!(kind in kn)) { kf[kind] = t; kl[kind] = t }
  kn[kind]++; if (t + 0 > kl[kind] + 0) kl[kind] = t
  kc[kind SUBSEP pt]++
  isx = (fn == "dispatch_exception" && index(txt, "code=") == 1)
  if (pt in follow) { if (isx) delete follow[pt]; else { xl[++nl] = "    " clip($0, 200); if (--follow[pt] <= 0) delete follow[pt] } }
  if (ch == "loaddll") {
    q = index(txt, "\" at ")
    if (index(txt, "Loaded ") == 1 && q) {
      name = substr(txt, 1, q - 1); sub(/.*\\/, "", name); sub(/^Loaded L"/, "", name)
      base = substr(txt, q + 5); sub(/^0[xX]/, "", base); sub(/[^0-9A-Fa-f].*/, "", base)
      mn[pid]++; mb[pid, mn[pid]] = hx(base); mname[pid, mn[pid]] = name
      if (!(pid in exe) && name ~ /\.[Ee][Xx][Ee]$/) { exe[pid] = name; if (index(name, game)) gpid = pid }
      kd = substr(txt, q + 5); sub(/^[^:]*: */, "", kd)
      ring[pid, rn[pid] % 30] = t " " tid " " name " at " base " (" kd ")"
    } else ring[pid, rn[pid] % 30] = t " " tid " " fn " " clip(txt, 150)
    rn[pid]++
  } else if (cls == "err") {
    key = ch ":" fn " " txt
    if (key in en) en[key]++; else if (ne < 400) { en[key] = 1; ef[key] = t " " pt; es[key] = ++ne } else eo++
  } else if (cls == "fixme") {
    key = ch ":" fn " " txt
    if (key in fx) fx[key]++; else if (nf < 400) { fx[key] = 1; ff[key] = pt; nf++ } else fo++
  }
  if (ch == "virtual" && fn ~ /^Nt(Allocate|Free|Protect)VirtualMemory/) {
    split(txt, v, " ")
    key = pt " " fn " size " v[3] " " v[4] " " v[5]
    if (key in vn) vn[key]++; else if (nvk < 2000) { vn[key] = 1; nvk++ } else vo++
    if (fn ~ /^NtAllocate/) { vc[pt]++; if (v[3] ~ /^[0-9A-Fa-f]+$/ && length(v[3]) <= 12) vs[pt] += hnum(toupper(v[3])) }
    if (pid == gpid) { vr[vrn % 12] = clip($0, 200); vrn++ }
  } else if (ch == "virtual" && fn == "dump_view" && pid == gpid && index(txt, "View: ") == 1) {
    # +virtual은 할당 뒤마다 그 영역(view) 전체를 찍어요: 게임에서 가장 자주 찍힌 영역과 가장 큰 영역이 곧 자라는 곳이에요
    split(txt, v, " "); key = v[2]
    if (key in dvn) dvn[key]++; else if (ndv < 5000) { dvn[key] = 1; ndv++ }
    if (key in dvn) { dve[key] = v[4]; dvt[key] = t; dvk[key] = v[5] }
  }
  if (isx) {
    code = txt; sub(/^code=/, "", code); sub(/ .*/, "", code)
    addr = "?"; if (match(txt, /addr=[0-9A-Fa-fxX]+/)) { addr = substr(txt, RSTART + 5, RLENGTH - 5); sub(/^0[xX]/, "", addr) }
    key = code " " addr " " pid
    if (key in xn) xn[key]++; else if (nx < 400) { xn[key] = 1; xf[key] = t; nx++ } else xo++
    # 같은 예외(코드, 주소, 프로세스)는 처음 두 번만 줄째로 남겨요: 게임 것 24번, 다른 프로세스 것 8번까지
    if ((key in xn) && xn[key] <= 2 && ((pid == gpid && ngl < 24) || (pid != gpid && nol < 8))) {
      if (pid == gpid) ngl++; else nol++
      xl[++nl] = clip($0, 200); follow[pt] = 3
    }
  }
}
END {
  printf "S\t0\tLines: %d with a Wine prefix (pid:tid:class:channel), %d without; Wine clock %s - %s\n", total, other, t0, t1
  for (i = 1; i <= np; i++) { pid = po[i]
    printf "P\t%d\t%s: %s, %d lines, %s - %s%s\n", pl[pid], pid, ((pid in exe) ? exe[pid] : "?"), pl[pid], pf[pid], pe[pid], ((pid == gpid) ? "  <- the game" : "") }
  for (k in kc) { split(k, a, SUBSEP); if (kc[k] > kb[a[1]]) { kb[a[1]] = kc[k]; kw[a[1]] = a[2] } }
  for (k in kn) {
    printf "K\t%d\t%8d %s, mostly %s (%d), %s - %s\n", kn[k], kn[k], k, kw[k], kb[k], kf[k], kl[k]
    if (kn[k] * 10 > total * 3) printf "N\t0\t:%s \n", k }
  for (k in en) printf "E\t%d\t%s, %d x: %s\n", es[k], ef[k], en[k], clip(k, 300)
  if (eo) printf "E\t999999\t(%d more err lines with other texts)\n", eo
  for (k in fx) printf "F\t%d\t%8d %s (first by %s)\n", fx[k], fx[k], clip(k, 200), ff[k]
  if (fo) printf "F\t0\t(%d more fixme lines with other texts)\n", fo
  for (k in xn) { split(k, a, " ")
    printf "X\t%d\t%8d code=%s addr=%s pid %s (%s): %s, first at %s\n", xn[k], xn[k], a[1], a[2], a[3], ((a[3] in exe) ? exe[a[3]] : "?"), modof(a[3], a[2]), xf[k] }
  if (xo) printf "X\t0\t(%d more exceptions at other addresses)\n", xo
  for (i = 1; i <= nl; i++) printf "L\t%d\t%s\n", i, xl[i]
  for (k in vn) printf "V\t%d\t%8d %s\n", vn[k], vn[k], k
  if (vo) printf "V\t0\t(%d more calls with other sizes)\n", vo
  for (k in vc) { split(k, a, ":"); mbs = int(vs[k] / 1048576)
    printf "W\t%d\t%8d MB asked in %d calls by %s (%s)\n", mbs, mbs, vc[k], k, ((a[1] in exe) ? exe[a[1]] : "?") }
  for (i = ((vrn > 12) ? vrn - 12 : 0); i < vrn; i++) printf "M\t%d\t%s\n", i + 1, vr[i % 12]
  for (k in dvn) { a1 = toupper(k); sub(/^0X/, "", a1); a2 = toupper(dve[k]); sub(/^0X/, "", a2); mbs = 0
    if (length(a1) <= 12 && length(a2) <= 12) mbs = int((hnum(a2) - hnum(a1) + 1) / 1048576)
    line = sprintf("%s - %s %s, %d MB at its last dump (%s), dumped %d times", k, dve[k], dvk[k], mbs, dvt[k], dvn[k])
    printf "D\t%d\t%s\n", dvn[k], line; printf "B\t%d\t%s\n", mbs, line }
  if (gpid != "") {
    printf "G\t0\tGame process %s (%s): first line at %s, last line at %s, %d module lines; the last ones:\n", gpid, exe[gpid], pf[gpid], pe[gpid], rn[gpid]
    n = rn[gpid]; for (i = ((n > 30) ? n - 30 : 0); i < n; i++) printf "G\t%d\t  %s\n", i + 1, ring[gpid, i % 30]
  }
}'
wine_log_cat() { # <로그>  앞부분과 꼬리 조각을 적힌 순서대로 이어서 찍어요
  local p
  wine_log_parts "$1" | while IFS= read -r p; do cat "$p" 2>/dev/null || true; done
}
digest_part() { # <awk가 찍은 것> <꼬리표> <줄 수> [sort 방식: n 작은 것부터, nr 큰 것부터]
  printf '%s\n' "$1" | LC_ALL=C awk -F'\t' -v t="$2" '$1 == t' | LC_ALL=C sort -s -t "$(printf '\t')" -k2,2"${4:-n}" | head -n "$3" | cut -f3- || true
}
# 보고서가 볼 진단 기록 고르기: 게임이 켜졌던 가장 새 실행기 로그. 앱을 다시 열거나 패치 확인을 하면 실행기만 뜬 새 로그가
# 생겨서, 가장 새 로그에는 게임이 없을 수 있어요. 여덟 개까지만 거슬러 보고, 없으면 아무것도 찍지 않아요.
diag_log_has_game() { # <로그>  앞부분이나 꼬리 조각에 게임이 켜진 줄이 있으면 참
  local p
  while IFS= read -r p; do
    if grep -aF -m1 -- '-Win64-Shipping.exe" at ' "$p" >/dev/null 2>&1; then return 0; fi
  done <<< "$(wine_log_parts "$1")"
  return 1
}
diag_log_pick() { # 게임이 켜진 가장 새 로그. 그 줄이 꼬리에서 밀려났으면 꼬리 조각이 있는 가장 새 로그
  local f n=0 big=""
  ls -t "$LOG_DIR"/launcher-*.log 2>/dev/null | { while IFS= read -r f; do
    n=$((n + 1)); [ $n -le 8 ] || break
    if diag_log_has_game "$f"; then echo "$f"; exit 0; fi
    if [ -z "$big" ] && [ -f "$f.tail-a" ]; then big="$f"; fi
  done; if [ -n "$big" ]; then echo "$big"; fi; } || true
}
# 보고서용 요약: 어느 프로세스가 무엇인지, 줄의 종류, 오류 줄 전체, 예외(주소와 모듈), 게임이 마지막에 올린 모듈, 끝부분.
# 로그의 대부분을 차지하는 종류(전체의 30% 넘게 되풀이된 줄)는 세기만 하고 끝부분에서는 빼요. 진단 기록이 아니면 아무것도 찍지 않아요.
wine_log_digest() { # <로그> [꼬리 줄 수]
  local raw p noisy
  [ -f "$1" ] && grep -aE -m1 ':(trace|fixme|err|warn):' "$1" >/dev/null 2>&1 || return 0
  echo "Parts: $({ wine_log_parts "$1"; if [ -f "$1.virt" ]; then wine_log_parts "$1.virt"; fi; } | while IFS= read -r p; do printf '%s %s KB; ' "$(basename "$p")" "$(kb_of "$p")"; done)"
  raw="$({ wine_log_cat "$1"; if [ -f "$1.virt" ]; then wine_log_cat "$1.virt"; fi; } | LC_ALL=C awk -v game="-Win64-Shipping.exe" "$WINE_DIGEST_AWK" 2>/dev/null || true)"
  digest_part "$raw" S 1
  echo "== Processes (pid: program, lines, first - last time on Wine's clock)"
  digest_part "$raw" P 14 nr
  echo "== Errors in full, in order (first time, pid:tid, count, text)"
  digest_part "$raw" E 40
  echo "== Exceptions (count, code, address, process, nearest module below + offset)"
  digest_part "$raw" X 20 nr
  echo "== The game's modules"
  digest_part "$raw" G 31
  if [ -n "$(digest_part "$raw" V 1)" ]; then
    echo "== Memory asked for, by thread, in the kept part of the memory log (NtAllocateVirtualMemory: MB, calls, pid:tid)"
    digest_part "$raw" W 8 nr
    echo "== Memory calls (count, pid:tid, call, size in hex, type, protection)"
    digest_part "$raw" V 16 nr
    echo "== Memory calls of the game, the last ones"
    digest_part "$raw" M 12
    echo "== Regions of the game dumped most often (start - end, kind, size, times)"
    digest_part "$raw" D 5 nr
    echo "== Regions of the game, largest"
    digest_part "$raw" B 5 nr
  fi
  echo "== Kinds of lines (count, class:channel:function, the pid:tid with most of them, first - last time)"
  digest_part "$raw" K 22 nr
  echo "== Missing features (count, text, first pid:tid)"
  digest_part "$raw" F 25 nr
  echo "== Exception lines with the three after each (the first two of each kind)"
  digest_part "$raw" L 128
  # 메모리 할당 줄은 위에 따로 정리했으니 끝부분에서는 늘 빼요 (0.3.16의 2단계 로그에는 섞여 있어요). awk -v 값에는 줄바꿈을
  # 못 넣어서 |로 이어요
  noisy="$(digest_part "$raw" N 8 | tr '\n' '|'):trace:virtual:"
  echo "== Last lines, without memory calls and without the kinds that fill over 30% of the log"
  wine_log_cat "$1" | tr -d '\r' | LC_ALL=C awk -v pats="$noisy" 'BEGIN { n = split(pats, p, "|") }
    { for (i = 1; i <= n; i++) if (p[i] != "" && index($0, p[i])) next; print }' | tail -n "${2:-30}" | LC_ALL=C cut -c1-220 || true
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
  exes_refresh
  echo "runtime=$(cat "$WINE_DIR/.silver-runtime" 2>/dev/null || echo 없음)"
  echo "engine=$(engine_current) (설정 $(setting engine))"
  echo "d3dmetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo 없음)"
  echo "vram_cap_mb=$(vram_cap_mb)"
  echo "d3dmetal_dl=$(d3dmetal_dl_list)"
  echo "d3dmetal_chosen=$([ -f "$ENGINE_DIR/d3dmetal/.chosen" ] && echo 1 || echo 0)"
  echo "ace=$(ace_builtin && echo 내장 || echo 없음)"
  echo "runtime_latest=$RUNTIME_NAME"
  echo "runtime_flavor=$(setting runtime_flavor)"
  echo "low_spec=$([ -f "$LOW_SPEC_SAVED" ] && echo 1 || echo 0)"
  echo "runtime_lite=$(lite_ready && echo 1 || echo 0)"
  echo "runtime_arm64=$(arm64_ready && echo 1 || { [ -n "$ARM64_SHA256" ] && echo macos || echo 0; })"   # macos: 나와 있지만 이 macOS에서는 안 돼요
  need="$(space_need)"; echo "disk_need=$need"
  echo "disk_free=$([ "$need" -gt 0 ] && free_bytes "$(game_dir)")"   # 더 받을 게 있을 때만 재요
  echo "runtime_update=$(runtime_outdated && echo 1 || echo 0)"
  echo "runtime_custom=$(runtime_custom && echo 1 || echo 0)"
  echo "prefix=$(prefix_ok && [ ! -f "$PREFIX_PENDING" ] && echo 있음 || echo 없음)"   # drive_c만 있고 시스템 파일이 없으면 없음: 준비 시작이 다시 만들어요 (이슈 #17)
  if [ -f "$APP_HOME/exes.conf" ]; then grep -E '^(game|launcher)=' "$APP_HOME/exes.conf"; else echo "game="; echo "launcher="; fi
  echo "installer=$(installer_find)"
  echo "game_running=$(game_up && echo 1 || echo 0)"
  echo "launcher_running=$(launcher_up && echo 1 || echo 0)"
  echo "launcher_paused=$([ -f "$PAUSED_FLAG" ] && echo 1 || echo 0)"
  # running: Wine이 떠 있어요. wine_busy: Wine을 바꾸거나 정리하려면 기다려야 해요 (쉬고 있는 실행기만 떠 있으면 아니에요)
  if wine_running; then
    echo "running=1"; echo "wine_busy=$(launcher_releasable && echo 0 || echo 1)"
  elif pgrep -f "$GAME_PAT|$LAUNCHER_PAT" >/dev/null 2>&1 && [ -n "$(wine_orphans)" ]; then
    # wineserver 없이 남은 이 런처의 .exe (멈춘 게임 같은): 강제 종료 단추가 보이게 돌고 있다고 알려요
    echo "running=1"; echo "wine_busy=0"; echo "leftover=1"
  else
    echo "running=0"; echo "wine_busy=0"
  fi
  echo "home_moved=$([ -L "$APP_HOME" ] && echo 1 || echo 0)"
  echo "play_open=$(awk '{print $1; exit}' "$PLAY_OPEN" 2>/dev/null || true)"
  echo "game_hung=$([ -f "$HUNG_FLAG" ] && echo 1 || echo 0)"
  echo "gpu_stall=$([ -f "$GPUSTALL_FLAG" ] && echo 1 || echo 0)"
  # 멈춤이 판 시작 몇 초 뒤였는지: 앱이 타이틀·로그인 단계(진행이 사라질 게 없을 때)의 멈춤만 저절로 다시 켜요
  local gsa=""; if [ -f "$GPUSTALL_FLAG" ] && [ -f "$PLAY_OPEN" ]; then gsa=$(( $(cat "$GPUSTALL_FLAG" 2>/dev/null || echo 0) - $(awk '{print $1+0; exit}' "$PLAY_OPEN" 2>/dev/null || echo 0) )); fi
  echo "gpu_stall_after=$gsa"
  echo "auto_quit_at=$(cat "$AUTOQUIT_FLAG" 2>/dev/null || echo 0)"
  local mqt="" mqm=""
  if [ -f "$MEMQUIT_FLAG" ]; then read -r mqt mqm _ < "$MEMQUIT_FLAG" || true; fi
  echo "mem_quit=${mqt:+$mqt $mqm}"   # "<때> <MB>"
  local gct="" gcm="" gc4=""
  if [ -f "$GPUCRASH_FLAG" ]; then read -r gct gcm gc4 _ < "$GPUCRASH_FLAG" || true; fi
  echo "gpu_crash=${gct:+$gct $gcm $gc4}"   # "<때> <그때 MetalFX 0/1> <그때 Metal 4 0/1>"
  echo "game_mode_forced=$([ -f "$GM_FORCED" ] && echo 1 || echo 0)"
  cmd_playtime | grep -E '^(playtime_(total|today|week|sessions)|fps_(avg|low|games))='
}
# 한 번에 점검: "check=<항목>|<ok|warn|fail>|<값>" 줄을 찍어요 (앱이 항목마다 설명과 고치기 단추를 붙여요).
# 아무것도 켜거나 바꾸지 않아요. 항목: disk runtime prefix rosetta graphics game launcher download space leftovers network
diag() { echo "check=$1|$2|${3:-}"; }
# 게임 폴더의 게임 버전 (Saved/Version/Version.txt, 없으면 빈칸)
game_version() {
  local v; v="$(find "$(game_dir)" -maxdepth 4 -path '*Saved/Version/Version.txt' 2>/dev/null | head -1 || true)"
  if [ -n "$v" ]; then head -c 40 "$v" | tr -d '\r\n'; fi
}
# 남은 Wine: 게임과 실행기, 게임시작 없이 wineserver만 떠 있고 winecfg나 터미널 같은 Wine 도구도 쓰지 않을 때
leftover_wine() {
  wine_running && ! game_up && ! launcher_up && ! play_starting \
    && ! pgrep -if '(winecfg|regedit|cmd|wineboot|winetricks|explorer /desktop|control|taskmgr)(\.exe)?( |$)' >/dev/null 2>&1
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
  keep="$NL$PLAY_TIMES$NL$SETUP_LOG$NL$(newest "$LOG_DIR"/play-*.log)$NL$(wine_log_files "$name")$NL$(log_diag_keep)$NL$(if [ -f "$HUNG_FLAG" ]; then cut -d' ' -f2- "$HUNG_FLAG"; fi)$NL$(if [ -f "$MEMQUIT_FLAG" ]; then cut -d' ' -f3- "$MEMQUIT_FLAG"; fi)$NL$(if [ -f "$GPUCRASH_FLAG" ]; then cut -d' ' -f4- "$GPUCRASH_FLAG"; fi)$NL"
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
SETUP_STEP=""
setup_end() { # <끝 코드>  준비가 어디서 왜 끝났는지 남겨요
  local f; f="$(free_bytes "$APP_HOME" || true)"
  if [ "$1" != 0 ]; then setup_note "setup stopped at '$SETUP_STEP' (exit $1), free=$(( ${f:-0} / 1048576 )) MB: ${SILVER_ERR:-no error text}"; fi
  return 0
}
cmd_setup() {
  trap 'setup_end $?' EXIT
  SETUP_STEP="mac check"; check_mac
  SETUP_STEP="wine download"; [ -x "$WINE_DIR/bin/wine" ] || cmd_install_runtime
  SETUP_STEP="windows environment"; cmd_init_prefix
  SETUP_STEP="graphics"
  if [ ! -d "$ENGINE_DIR/d3dmetal" ] && [ -n "$(gptk_find)" ]; then cmd_gptk_import || warn "D3DMetal을 가져오지 못했어요."; fi
  [ -d "$ENGINE_DIR/d3dmetal" ] || { warn "D3DMetal이 없어서 DXMT(DX11 전용)로 둬요. UE5 DX12 게임에는 GPTK가 필요해요."; cmd_set engine dxmt >/dev/null; }
  engine_apply "$(setting engine)"
  note "엔진: %s" "$(engine_current)"
  [ "${SILVER_UI:-0}" = 1 ] || echo "준비 끝. 다음: install <설치파일.exe> 또는 link-game <폴더> → probe → play"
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
    for a in "$DRIVE_C"/users/crossover/AppData/Local/SilverPalace/Saved "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved; do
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
  local f="$1" sec="$2" key="$3" val="$4" cr="" src="$1"
  grep -q $'\r$' "$f" 2>/dev/null && cr=$'\r'
  [ -f "$f" ] || src=/dev/null
  write_from "$f" awk -v sec="[$sec]" -v key="$key" -v val="$val" -v cr="$cr" '
    function flush() { if (insec && !done) { print key "=" val cr; done = 1 } }
    { line = $0; sub(/\r$/, "", line) }
    line ~ /^\[/ { flush(); insec = (line == sec) }
    insec && index(line, key "=") == 1 { if (!done) print key "=" val cr; done = 1; next }
    { print }
    END { flush(); if (!done) { print sec cr; print key "=" val cr } }' "$src"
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
  [ -z "$(setting start_preset)" ] || cmd_set start_preset "" >/dev/null   # 처음 설정에서 고른 프리셋은 이제 안 써요
  echo "preset=$p"
}
# 저사양 호환 (고급 탭 단추 하나): 게임이 멈추거나 그래픽이 깨질 때 먼저 해 볼 값을 한꺼번에 켜요. 켜기 전 값은 low-spec.saved에
# 적어 두고 off로 그대로 돌려요. 게임 그래픽은 ‘조용히’ 프리셋 (그 전 게임 설정은 수동 백업으로 떠 둬요). 저사양 Wine으로
# 바꾸는 건 내려받기가 있어서 앱이 따로 해요 (runtime_suggest=lite).
LOW_SPEC_SAVED="$APP_HOME/low-spec.saved"
LOW_SPEC_SET="metal4=0 metalfx=0 raytracing=0 fsr_metalfx=0 vram_cap=1 metal_hud=0 wine_log=0 mem_guard=1 launcher_close=1"
cmd_low_spec() { # <on|off>
  local kv k v b=""
  game_up && die "게임을 끈 뒤에 바꿔 주세요."
  case "${1:-}" in
    on)
      if [ ! -f "$LOW_SPEC_SAVED" ]; then
        mkdir -p "$APP_HOME"
        {
          for kv in $LOW_SPEC_SET; do k="${kv%%=*}"; echo "$k=$(setting "$k")"; done
          echo "runtime_flavor=$(setting runtime_flavor)"
          echo "start_preset=$(setting start_preset)"
          # 배터리 때문에 ‘조용히’로 바꿔 둔 상태면, 그 전 원래 설정 백업(POWER_MARK)을 되돌릴 자리로 써요
          if [ -f "$POWER_MARK" ] && [ -d "$BACKUP_DIR/$(cat "$POWER_MARK")" ]; then echo "config_backup=$(cat "$POWER_MARK")"
          elif b="$( (config_backup manual) 2>/dev/null)"; then echo "config_${b}"; fi
        } | write_file "$LOW_SPEC_SAVED" || die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"
        # FSR 다리가 Engine.ini에 넣은 값의 기록도 떠 둬요: 끌 때 Engine.ini를 백업으로 되돌리면 그 값도 돌아와서 기록이 다시 맞아요
        rm -f "$APP_HOME/low-spec.fsrmark"; [ ! -f "$FSR_FG_MARK" ] || cp -p "$FSR_FG_MARK" "$APP_HOME/low-spec.fsrmark"
      fi
      [ -z "$(setting start_preset)" ] || cmd_set start_preset "" >/dev/null   # 처음 설정에서 고른 프리셋이 ‘조용히’를 덮지 않게
      for kv in $LOW_SPEC_SET; do cmd_set "${kv%%=*}" "${kv#*=}" >/dev/null; done
      if ( preset_write quiet ) >/dev/null 2>&1; then rm -f "$POWER_MARK"; echo "preset=quiet"; else echo "preset=skipped"; fi
      if lite_ready && ! runtime_custom && [ "$(setting runtime_flavor)" = standard ]; then echo "runtime_suggest=lite"; fi   # 직접 깐 Wine은 안 바꿔요
      echo "low_spec=on" ;;
    off)
      [ -f "$LOW_SPEC_SAVED" ] || { echo "low_spec=off"; return 0; }
      while IFS='=' read -r k v; do
        case "$k" in
          config_backup) if ( cmd_config_restore "$v" ) >/dev/null 2>&1 && [ -f "$APP_HOME/low-spec.fsrmark" ]; then mv "$APP_HOME/low-spec.fsrmark" "$FSR_FG_MARK"; fi ;;
          start_preset) [ -z "$v" ] || cmd_set start_preset "$v" >/dev/null 2>&1 || true ;;
          runtime_flavor) runtime_custom || [ "$v" = "$(setting runtime_flavor)" ] || echo "runtime_suggest=$v" ;;
          *) case " $LOW_SPEC_SET " in *" $k="*) cmd_set "$k" "$v" >/dev/null 2>&1 || true ;; esac ;;
        esac
      done < "$LOW_SPEC_SAVED"
      rm -f "$LOW_SPEC_SAVED" "$APP_HOME/low-spec.fsrmark"
      echo "low_spec=off" ;;
    *) die "low-spec 뒤에 on 또는 off를 주세요." ;;
  esac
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
cmd_config_backups() { # 백업 목록: 새것부터 "backup=<id>" (이름이 날짜로 시작하는 것만: prefix-broken-*은 게임 설정 백업이 아니에요)
  local d
  for d in "$BACKUP_DIR"/[0-9]*/; do [ -d "$d" ] && echo "backup=$(basename "$d")"; done | sort -r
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
# "140000":{"value":N} (여러 줄) 이 글자 언어로 보여요. N은 게임 실행 파일에 든 EHeSDKLanguageCode 순서(0부터) + 1로 봐요.
# 한국어 맥의 5(ko)와 "러시아어로 10을 적었더니 스페인어가 나왔다"는 제보에 둘 다 맞아요. 공식 실행기 목록 순서와는 한국어 다음부터 달라요.
# 음성(140001)은 따로 받는 음성 팩이 있어야 해서 건드리지 않아요. 게임이 꺼져 있을 때 그 숫자 하나만 바꾸고 나머지 글자는 그대로 둬요.
GAME_LANGS="zh_CN zh_TW en_US ja_JP ko_KR fr_FR de_DE ru_RU th_TH es_LA id_ID pt_BR"
game_lang_index() { # <공식 코드>  게임 설정에 적는 번호 (1부터), 목록에 없으면 실패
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
  write_from "$f" perl -0777 -pe 's/("140000":\{\s*"value":\s*)\d+/${1}'"$want"'/' "$f" || return 1
  echo "game_lang_applied=$code"
}
# ---------- 컨트롤러 버튼 그림 ----------
# 게임은 컨트롤러를 XInput으로만 읽어서 듀얼센스에도 Xbox 버튼(Y A X)을 보여 줘요. 게임 안 메뉴에는 고르는 곳이 없지만
# 게임에 콘솔 변수 SP.KeyIcon.ForceDeviceSet(-1 자동, 0 키보드·마우스, 1 Xbox, 2 PS5)이 있어요. 사용자 설정 파일
# Engine.ini의 [SystemSettings]에 이 값을 적어 그림을 고정해요 (설정 pad_icons: ps=2, xbox=1). game은 그 줄을 지워서
# 게임 기본(자동)으로 둬요. 게임 프로그램 파일은 건드리지 않고, 게임이 꺼져 있을 때만 써요.
PAD_ICON_KEY="SP.KeyIcon.ForceDeviceSet"
ini_del() { # <파일> <섹션> <키>  그 섹션에서 그 키의 줄을 지워요
  write_from "$1" awk -v sec="[$2]" -v key="$3" '{ line = $0; sub(/\r$/, "", line) } line ~ /^\[/ { s = (line == sec) }
    s && index(line, key "=") == 1 { next } { print }' "$1"
}
pad_icons_apply() {
  local f want cur
  case "$(setting pad_icons)" in ps) want=2 ;; xbox) want=1 ;; *) want="" ;; esac
  f="$(saved_dir)/Config/WindowsClient/Engine.ini"
  [ -d "$(dirname "$f")" ] || return 0   # 게임을 처음 켜기 전에는 폴더가 없어요 (다음 게임시작 때 맞춰요)
  cur="$(ini_get "$f" SystemSettings "$PAD_ICON_KEY")"
  [ "$cur" != "$want" ] || return 0
  mkdir -p "$BACKUP_DIR"   # 처음 바꾸기 전 원본을 남겨요
  [ -f "$BACKUP_DIR/Engine.ini.original" ] || [ ! -f "$f" ] || cp -p "$f" "$BACKUP_DIR/Engine.ini.original"
  if [ -z "$want" ]; then ini_del "$f" SystemSettings "$PAD_ICON_KEY"
  else [ -f "$f" ] || : > "$f"; ini_set "$f" SystemSettings "$PAD_ICON_KEY" "$want"; fi
  echo "pad_icons_applied=$(setting pad_icons)"
}
# 게임 안 웹 화면(User Center, 로그인 창)은 Chromium(CEF)이에요. Wine에서는 그 GPU 프로세스가 그래픽을 못 만들어 6번 죽으면
# Chromium이 "GPU process isn't usable. Goodbye."로 게임까지 꺼 버려요 (#12: D3DMetal 4.0b4 + DX12, DX11에서는 로그인 창이 까매요).
# 게임의 콘솔 변수 r.CEFGPUAcceleration=0이면 웹 화면을 GPU 없이 그려서 안 죽어요 (#12 제보자 확인). 그래서 게임시작 때마다
# Engine.ini의 [SystemSettings]에 적어요. web_gpu=1이면 우리가 적은 줄만 지워요. 게임 프로그램 파일은 건드리지 않아요.
WEB_GPU_KEY="r.CEFGPUAcceleration"
WEB_GPU_MARK="$APP_HOME/.web-gpu-applied"
web_gpu_apply() {
  local f; f="$(saved_dir)/Config/WindowsClient/Engine.ini"
  [ -d "$(dirname "$f")" ] || return 0   # 게임을 처음 켜기 전에는 폴더가 없어요 (다음 게임시작 때 맞춰요)
  if [ "$(setting web_gpu)" = 1 ]; then
    [ -f "$WEB_GPU_MARK" ] || return 0
    [ ! -f "$f" ] || ini_del "$f" SystemSettings "$WEB_GPU_KEY"
    rm -f "$WEB_GPU_MARK"; echo "web_gpu_applied=1"; return 0
  fi
  [ "$(ini_get "$f" SystemSettings "$WEB_GPU_KEY")" != 0 ] || return 0
  mkdir -p "$BACKUP_DIR"   # 처음 바꾸기 전 원본을 남겨요
  [ -f "$BACKUP_DIR/Engine.ini.original" ] || [ ! -f "$f" ] || cp -p "$f" "$BACKUP_DIR/Engine.ini.original"
  [ -f "$f" ] || : > "$f"
  ini_set "$f" SystemSettings "$WEB_GPU_KEY" 0
  touch "$WEB_GPU_MARK"; echo "web_gpu_applied=0"
}
# FSR 프레임 생성 -> MetalFX (fsr_metalfx): 게임 메뉴에서 프레임 생성을 FSR로 골라도 게임이 켤 때 읽는 Engine.ini의
# r.FidelityFX.FI.Load가 0으로 남아 FSR 프레임 생성이 안 불려요 (맥 2026-12-19: 1과 r.Streamline.DLSSG.Load=0으로 고치자 돌았어요).
# 다리를 쓸 수 있을 때는 게임시작 때 이 두 줄을 맞추고, 원래 값을 표시 파일에 남겨 두었다가 끄면 되돌려요.
FSR_FG_KEYS="r.FidelityFX.FI.Load=1 r.Streamline.DLSSG.Load=0"
FSR_FG_MARK="$APP_HOME/.fsr-fg-applied"
ini_sections_of() { # <파일> <키>  그 키가 나오는 섹션 이름을 모두, 한 줄에 하나씩 (없으면 SystemSettings)
  awk -v key="$2" '{ sub(/\r$/, "") } /^\[/ { sec = substr($0, 2, length($0) - 2) }
    index($0, key "=") == 1 && !seen[sec]++ { print sec; f = 1 } END { if (!f) print "SystemSettings" }' "$1" 2>/dev/null || echo SystemSettings
}
fsr_fg_apply() {
  local f kv k v sec old; f="$(saved_dir)/Config/WindowsClient/Engine.ini"
  [ -d "$(dirname "$f")" ] || return 0   # 게임을 처음 켜기 전에는 폴더가 없어요 (다음 게임시작 때 맞춰요)
  if ! fsr_metalfx_dir >/dev/null; then
    [ -f "$FSR_FG_MARK" ] || return 0
    while IFS='|' read -r sec k old; do   # 우리가 바꾼 값을 원래대로 (원래 없던 줄은 지워요)
      [ -n "$k" ] || continue
      if [ -z "$old" ]; then ini_del "$f" "$sec" "$k"; else ini_set "$f" "$sec" "$k" "$old"; fi
    done < "$FSR_FG_MARK"
    rm -f "$FSR_FG_MARK"; echo "fsr_fg_applied=0"; return 0
  fi
  [ -f "$f" ] || : > "$f"
  for kv in $FSR_FG_KEYS; do
    k="${kv%%=*}"; v="${kv#*=}"
    # 같은 키가 여러 섹션에 있으면 모두 맞춰요 (한 곳만 고치면 게임이 다른 섹션의 값을 읽을 수 있어요)
    while IFS= read -r sec; do
      [ -n "$sec" ] || continue
      old="$(ini_get "$f" "$sec" "$k")"
      [ "$old" != "$v" ] || continue
      mkdir -p "$BACKUP_DIR"   # 처음 바꾸기 전 원본을 남겨요
      [ -f "$BACKUP_DIR/Engine.ini.original" ] || cp -p "$f" "$BACKUP_DIR/Engine.ini.original"
      grep -qF "$sec|$k|" "$FSR_FG_MARK" 2>/dev/null || printf '%s|%s|%s\n' "$sec" "$k" "$old" >> "$FSR_FG_MARK"
      ini_set "$f" "$sec" "$k" "$v"
    done < <(ini_sections_of "$f" "$k")
  done
  echo "fsr_fg_applied=1"
}
# DirectX 선택: 공식 실행기를 거쳐 켜면 게임 인자(-dx11)를 넘길 수 없어서, 게임 설정 파일의 RHI 선호 값으로 맞춰요
# (Unreal의 [D3DRHIPreference] PreferredRHI). 자동이면 우리가 넣은 값만 지워요. 파일은 게임을 한 번 켜야 생겨요.
DX_MARK="$APP_HOME/.dx-applied"
DX_CHOSEN="$APP_HOME/.dx-chosen"
dx_apply() {
  local f want cur was; f="$(gus_file)"
  [ -f "$f" ] || return 0
  # 0.3.26까지는 DirectX 선택이 평소 게임시작에 안 먹었어요. 그때 골라 둔 값이 갑자기 적용되지 않게 한 번 자동으로 돌려요
  # (DX11은 게임 안 로그인 창이 까맣게 나올 수 있어요). 0.3.27부터 고른 값은 cmd_set이 표시해 둬서 그대로 써요.
  if [ ! -f "$DX_CHOSEN" ]; then
    [ "$(setting dx)" = auto ] || cmd_set dx auto >/dev/null
    touch "$DX_CHOSEN"
  fi
  # arm64 Wine도 자동이면 아무것도 안 써요 (게임 기본 = DX12). 타이틀 화면은 DX11(DXMT)이 가볍지만 DX11은 그래픽 문제가 있어서 고르는 건 사용자 몫이에요
  case "$(setting dx)" in 11) want=dx11 ;; 12) want=dx12 ;; *) want="" ;; esac
  runtime_arm64 || [ "$(setting engine)" != dxmt ] || [ "$want" != dx12 ] || want=dx11   # DXMT는 DX11만 돼요 (arm64 Wine은 vkd3d로 DX12도 돼요). 자동이면 전처럼 아무것도 안 써요
  if [ -n "$want" ]; then
    # 표시 파일: "<우리가 넣은 값> <넣기 전에 있던 값>". 자동으로 돌아가면 전에 있던 값을 돌려놔요 (없었으면 지워요)
    cur="$(ini_get "$f" D3DRHIPreference PreferredRHI)"
    if [ -f "$DX_MARK" ]; then was="$(awk 'NR==1 {print $2}' "$DX_MARK")"; else was="$cur"; fi
    [ "$cur" = "$want" ] || ini_set "$f" D3DRHIPreference PreferredRHI "$want"
    echo "$want${was:+ $was}" > "$DX_MARK"
  elif [ -f "$DX_MARK" ]; then
    was="$(awk 'NR==1 {print $2}' "$DX_MARK")"
    if [ -n "$was" ]; then ini_set "$f" D3DRHIPreference PreferredRHI "$was"; else ini_del "$f" D3DRHIPreference PreferredRHI; fi
    rm -f "$DX_MARK"
  fi
}
# 게임 HDR: 맥에서는 HDR로 켜면 화면이 하얗게 뜬 것처럼 뿌옇게 보일 수 있어요 (DXMT는 화면을 HDR10이라고 알려 줘요).
# 그래서 게임시작 때마다 게임 설정의 HDR 출력(bUseHDRDisplayOutput)이 켜져 있으면 끄고, 바꾸기 전 설정을 백업해 둬요.
hdr_off_apply() {
  local f; f="$(gus_file)"
  [ -f "$f" ] || return 0
  case "$(ini_get "$f" /Script/Engine.GameUserSettings bUseHDRDisplayOutput)" in [Tt]rue|1) ;; *) return 0 ;; esac
  ( config_backup auto ) >/dev/null 2>&1 || true
  ini_set "$f" /Script/Engine.GameUserSettings bUseHDRDisplayOutput False
  echo "hdr_off_applied=1"
}
# 레이 트레이싱을 런처에서 꺼도 게임 설정 파일의 r.RayTracing.EnableinGame=True는 남아요 (게임 메뉴에는 꺼짐으로 보여도요. 맥 12/22).
# D3DMetal로 켤 때 런처 설정이 꺼짐이면 게임시작 때 이 값도 꺼요. arm64 Wine은 D3DMetal을 안 써서 그대로 둬요.
rt_off_apply() {
  local f; f="$(gus_file)"
  [ -f "$f" ] && [ "$(setting raytracing)" != 1 ] && [ "$(engine_current)" = d3dmetal ] && ! runtime_arm64 || return 0
  case "$(ini_get "$f" RayTracing r.RayTracing.EnableinGame)" in [Tt]rue|1) ;; *) return 0 ;; esac
  ( config_backup auto ) >/dev/null 2>&1 || true
  ini_set "$f" RayTracing r.RayTracing.EnableinGame False
  echo "rt_off_applied=1"
}
# 처음 설정에서 고른 그래픽 프리셋: 게임 설정 파일은 게임을 한 번 켜야 생겨서, 그다음 게임시작 때 한 번만 적용하고 지워요
start_preset_apply() {
  local p; p="$(setting start_preset)"
  [ -n "$p" ] && [ -f "$(gus_file)" ] || return 0
  ( config_backup auto ) >/dev/null 2>&1 || true
  preset_write "$p" || return 0
  cmd_set start_preset "" >/dev/null
}
on_battery() { [ -n "$(pmset -g batt 2>/dev/null | grep "'Battery Power'")" ]; }   # grep -q는 먼저 끝나서 pmset이 SIGPIPE로 실패할 수 있어요
# 게임시작 직전: 배터리면 ‘조용히’로 바꾸고 원래 설정을 떠 둬요. 전원을 다시 꽂고 켜면 그 설정으로 되돌려요 (power_preset=1)
power_preset() {
  [ "$(setting power_preset)" = 1 ] && [ -f "$(gus_file)" ] || return 0
  if on_battery; then
    [ -f "$POWER_MARK" ] && return 0
    local id; id="$( (config_backup battery) 2>/dev/null | sed -n 's/^backup=//p')" || id=""
    [ -n "$id" ] || return 0
    preset_write quiet && echo "$id" > "$POWER_MARK" && note "배터리라서 그래픽을 ‘조용히’로 켜요. 전원을 연결하고 켜면 원래대로 돌아가요."
  elif [ -f "$POWER_MARK" ]; then
    local id; id="$(cat "$POWER_MARK")"
    if ( preset_restore "$id" ) >/dev/null 2>&1; then note "전원이 연결되어 그래픽 설정을 원래대로 되돌렸어요."; fi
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
#   playtime/mem-quit      창 없이 메모리가 너무 커진 게임을 끈 마지막 때 "<때> <MB> <보고서 파일>"
#   playtime/gamewin       이번 판에서 게임 창을 봤어요 (게임시작이나 감시꾼이 남기고, 판이 끝나면 지워요)
#   playtime/memory-series 창이 뜨기 전에 잰 메모리 "<시각> <Wine 전체 MB> <게임 MB> <프로세스 수> <압박 단계>"
#   playtime/perf-series   이번 판의 1분마다 성능 기록 (perf_sample). 앞 판 것은 perf-series.prev로 남겨요
#   playtime/fps-history   끝난 판마다 FPS 요약 한 줄 (fps_history_add)
PLAY_DIR="$APP_HOME/playtime"
PLAY_LOG="$PLAY_DIR/sessions.log"
PLAY_OPEN="$PLAY_DIR/open"
HUNG_FLAG="$PLAY_DIR/hung"
AUTOQUIT_FLAG="$PLAY_DIR/auto-quit"
MEMQUIT_FLAG="$PLAY_DIR/mem-quit"
STOP_FLAG="$PLAY_DIR/stopped"   # "<때>": 사용자가 강제 종료를 눌렀어요
PLAY_RESTARTS="$LOG_DIR/play-restarts.log"   # 게임이 스스로 다시 켜졌거나 런처가 다시 켠 기록 (문제 보고에 실려요)
GPUCRASH_FLAG="$PLAY_DIR/gpu-crash"   # "<때> <그때 MetalFX 0/1> <그때 Metal 4 0/1> <보고서>": 게임이 GPU 멈춤으로 꺼졌어요
GAMEWIN_FLAG="$PLAY_DIR/gamewin"
GPUSTALL_FLAG="$PLAY_DIR/gpu-stall"   # "<때>": 게임 중에 macOS가 게임의 그래픽 작업을 계속 버려서 화면이 멈췄어요 (gpu_live_check)
GPU_LIVE="$PLAY_DIR/gpu-live.log"    # 이번 판에서 macOS 로그에 찍힌 게임의 GPU 오류 줄 (gpu_live_start)
GPU_LIVE_PID="$PLAY_DIR/gpu-live.pid"
MEM_SERIES="$PLAY_DIR/memory-series"
PERF_SERIES="$PLAY_DIR/perf-series"
FPS_HISTORY="$PLAY_DIR/fps-history"
WATCH_PID="$PLAY_DIR/watch.pid"
GM_FORCED="$PLAY_DIR/game-mode-forced"
GM_LOG="$LOG_DIR/game-mode.log"   # 게임 모드를 켜고 되돌린 기록 (문제 보고에 실려요)
HANG_CPU=2          # 게임 프로세스 CPU가 이보다 낮고 (코어 하나 기준 %)
HANG_QUIET=30       # 게임 로그가 이만큼(초) 조용한 채로
HANG_CHECKS=10      # 3초마다 재서 이만큼 이어지면 멈춘 걸로 봐요 (게임 창이 맨 앞일 때만 세요)
HANG_QUIT_AFTER=60  # 자동 종료를 켜 두면 멈춘 뒤 이만큼(초) 더 기다렸다가 꺼요
MEM_GUARD_PCT=70    # 게임 창이 한 번도 안 뜬 채 Wine 프로세스 모두의 메모리가 맥 메모리의 이만큼(%)을 넘으면 꺼요
MEM_GUARD_CRIT=40   # macOS 메모리 압박이 '위험'(4)이면 이만큼(%)에서 꺼요
MEM_GUARD_EVERY=5   # 창이 뜨기 전에는 이만큼(초)마다 재요
MEM_RECORD_SECS=600 # 설정 mem_guard=0이면 아무것도 멈추지 않고 이만큼(초) 동안 적기만 해요 (문제 보고에 실려요)
GAME_RESPAWN_WAIT=25   # 게임 프로세스가 없어진 뒤 이만큼(초) 다시 뜨는지 봐요 (핫픽스를 받은 게임은 스스로 다시 켜져요: 맥에서 9~11초)
PERF_EVERY=60       # 게임하는 동안 이만큼(초)마다 성능(게임 메모리, CPU, FPS)을 한 줄 적어요
PERF_EARLY=5        # 게임 창이 뜬 뒤 이만큼(분)은 '타이틀과 로그인'으로, 그 뒤는 '플레이 중'으로 묶어요 (어디에 있는지는 몰라요)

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
game_mode_note() {
  { mkdir -p "$LOG_DIR" && echo "$(date '+%F %T') $*" >> "$GM_LOG"; } 2>/dev/null || return 0
  if [ "$(wc -l < "$GM_LOG" 2>/dev/null || echo 0)" -gt 200 ]; then write_from "$GM_LOG" tail -n 100 "$GM_LOG" || true; fi
}
game_mode_force_begin() {
  local g; g="$(gamepolicyctl_bin)"; [ -n "$g" ] || return 0
  # 표시를 먼저 남겨요. 명령이 오류 코드를 내도 게임 모드가 고정됐을 수 있어서, 게임이 끝나면 언제나 자동으로 돌려놔요
  # (고정된 채로 남으면 Spotlight 색인도 멈춰요).
  mkdir -p "$PLAY_DIR"; : > "$GM_FORCED"
  if "$g" game-mode set on >/dev/null 2>&1; then game_mode_note "forced on"; else game_mode_note "forcing it on failed (code $?)"; fi
  return 0
}
# 정말 돌아온 걸 본 다음에만 표시를 지워요. 켜진 채로 남으면 맨 앞이 아닌 앱이 모두 코어 몇 개만 쓰게 돼요 (맥 12/23에 그렇게 남아
# 있는 걸 봤어요). 못 돌렸으면 표시에 그때를 적어 두고 game_mode_stale이 1분마다 다시 해요.
game_mode_force_end() {
  [ -f "$GM_FORCED" ] || return 0
  local g; g="$(gamepolicyctl_bin)"
  if [ -n "$g" ] && "$g" game-mode set auto >/dev/null 2>&1 && [ -z "$("$g" game-mode status 2>/dev/null | grep -i 'forced always on')" ]; then
    rm -f "$GM_FORCED"; game_mode_note "back to automatic"
  else
    game_mode_note "could not set it back to automatic$([ -n "$g" ] || echo ' (no gamepolicyctl)'), trying again in a minute"
    { date +%s > "$GM_FORCED"; } 2>/dev/null || true
  fi
  return 0
}
game_mode_stale() { # 게임도 감시꾼도 없는데 켜진 채로 남은 게임 모드 (감시꾼이 도중에 죽었거나, 지난번에 못 돌렸거나)
  local t
  [ -f "$GM_FORCED" ] || return 0
  if watch_alive || game_up; then return 0; fi
  t="$(cat "$GM_FORCED" 2>/dev/null || true)"
  if [[ "$t" =~ ^[0-9]{1,12}$ ]] && [ $(( $(date +%s) - t )) -ge 0 ] && [ $(( $(date +%s) - t )) -lt 60 ]; then return 0; fi
  game_mode_force_end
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
  game_mode_stale   # 판이 이미 닫혔어도 봐요
  [ -f "$PLAY_OPEN" ] || return 0
  watch_alive && return 0
  if game_up; then watch_start; else
    ( gpu_crash_scan "$(awk '{print $1; exit}' "$PLAY_OPEN" 2>/dev/null)" "$(metalfx_active && echo 1 || echo 0)" "$(metal4_active && echo 1 || echo 0)" ) >/dev/null 2>&1 &
    play_session_close; rm -f "$HUNG_FLAG" "$GPUSTALL_FLAG"; gpu_live_stop; game_mode_force_end
  fi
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
# ---------- 그래픽 멈춤으로 꺼진 게임 ----------
# 게임(UE5)은 멈추거나 GPU가 응답하지 않으면 크래시 폴더(Saved/Crashes/<이름>)에 CrashContext.runtime-xml을 남기고 꺼져요.
# CrashType이 GPUCrash(GPU 오류)나 Hang(멈춤, UE의 5초 GPU 시간 초과도 여기로 와요)이면 판이 끝날 때 짧은 보고서를 남기고
# 앱이 한 번 알려요. MetalFX(DLSS)를 켠 채 4K 아주 높음 설정에서 대화 장면으로 넘어갈 때 GPU 시간 초과로 꺼졌다는 보고가
# 있어서 (레딧, M5 Max), 그때 MetalFX가 켜져 있었는지도 적어요. 끄는 건 사용자가 고르게 해요.
ue_crash_globs() { # UE 크래시 폴더들 (정리의 crashes 항목도 써요)
  ls -d "$(game_dir)"/SilverPalace/Saved/Crashes/* "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved/Crashes/* 2>/dev/null || true
}
metalfx_active() { [ "$(setting metalfx)" = 1 ] && [ "$(engine_current)" = d3dmetal ]; }
# arm64 Wine에서 DLSS를 MetalFX로 돌리는 compatdb 규칙 (안 쓰면 빈 줄). DXMT의 nvngx.dll은 DX11만 돼서, DX11을 직접 골랐을 때만 켜요 (자동은 DX12).
# 이 확장이 켜진 프로그램은 그래픽 카드를 NVIDIA로 알아서, 게임 실행 파일에만 걸어요
arm64_nvext_rule() {
  runtime_arm64 && [ "$(setting metalfx)" = 1 ] && [ "$(setting dx)" = 11 ] || return 0
  echo 'exe=SilverPalaceClient-Win64-Shipping.exe;nvext=true'
}
# FSR 프레임 생성 다리를 쓸 수 있으면 그 폴더(안에 x86_64-windows/)를 찍어요: 설정이 켜져 있고, MetalFX가 켜진 D3DMetal이고,
# D3DMetal이 4 이상(MetalFX 프레임 보간은 GPTK 4부터)이고, 앱에 DLL이 들어 있을 때만
fsr_metalfx_dir() {
  [ "$(setting fsr_metalfx)" = 1 ] && metalfx_active && ! runtime_arm64 || return 1   # arm64 Wine엔 D3DMetal이 없어요
  local v; v="$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || true)"
  [ "${v%%.*}" -ge 4 ] 2>/dev/null || return 1
  local dll; dll="$(res_exe fsrmfx/x86_64-windows/amd_fidelityfx_framegeneration_dx12.dll)" || return 1
  dirname "$(dirname "$dll")"
}
metal4_active() { # D3DMetal 4 이상이 Metal 4로 그려요
  local v; v="$(cut -d. -f1 "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || true)"
  [ "$(setting metal4)" = 1 ] && [ "$(engine_current)" = d3dmetal ] && [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -ge 4 ]
}
# UE 파일을 글자로 읽어요 (UTF-16으로 쓰였어도 읽히게 NUL을 지워요)
ue_text() { LC_ALL=C tr -d '\000\r' < "$1" 2>/dev/null || true; }
# CrashContext.runtime-xml 글(ue_text로 한 번 읽은 것)의 칸 하나
ue_field() { # <글> <칸 이름>
  printf '%s\n' "$1" | LC_ALL=C sed -n "s:.*<$2>\([^<]*\)</$2>.*:\1:p" | head -n 1 | LC_ALL=C cut -c1-300 || true
}
# GPU 쪽 멈춤인가요: GPUCrash, 또는 오류 문구나 크래시 로그가 GPU를 말하는 Hang. 게임이 계속 돈 짧은 멈춤 기록
# (IsStall=true)이나 GPU와 상관없는 게임 스레드 멈춤은 빼요.
# 오류 문구에서는 GPU 낱말이면 되고, 로그에서는 (어느 로그에나 있는 그래픽 카드 이름 줄 말고) 멈춤을 말하는 줄만 봐요
GPU_HANG_RE='gpu|d3d12|dxgi|device ?removed|device ?lost|breadcrumb|metal'
GPU_HANG_LOG_RE='gpu ?(crash|timeout|hang|fault)|device ?(removed|hung|lost|reset)|dxgi_error|breadcrumb|not completed after|submissionsignored|commandbuffercallbackerror'
# Metal이 GPU 작업을 버렸다는 줄: 게임은 Wine 출력(실행기 로그 launcher-*.log와 그 꼬리 조각, 바로 켤 때 play-*.log)에 찍혀요.
# 12/15-12/19 멈춤 네 번 모두 "MTL4CommandQueueErrorDomain error 1"(Timeout)이었고, UE는 "Hang detected on GameThread"만
# 남기거나 크래시 폴더를 아예 안 남겼어요.
GPU_QUEUE_RE='MTL4CommandQueueErrorDomain|kIOGPUCommandBufferCallbackError|MTLCommandBufferErrorDomain'
# 숨긴 실행기가 여러 판 동안 떠 있으면 로그 하나에 앞 판의 줄도 있어서, 판이 시작될 때 로그마다 크기를 적어 두고
# (gpu_log_marks) 그 뒤에 붙은 부분만 봐요. 꼬리 조각이 돌아서 작아졌으면 처음부터 봐요.
GPU_LOG_MARKS="$PLAY_DIR/gpu-log-marks"
gpu_log_files() { local f; for f in "$LOG_DIR"/launcher-*.log "$LOG_DIR"/launcher-*.log.tail-[ab] "$LOG_DIR"/play-*.log "$GPU_LIVE"; do [ -f "$f" ] && echo "$f"; done; return 0; }
gpu_log_marks() { local f; mkdir -p "$PLAY_DIR"; gpu_log_files | while IFS= read -r f; do printf '%s\t%s\n' "$(stat -f%z "$f" 2>/dev/null || echo 0)" "$f"; done > "$GPU_LOG_MARKS"; }
gpu_queue_errors() { # <판 시작 시각>  그 뒤에 쓰인 Wine 로그에서 그런 줄 (마지막 20줄)
  local f off sz
  gpu_log_files | while IFS= read -r f; do
    [ "$(stat -f%m "$f" 2>/dev/null || echo 0)" -ge "$1" ] || continue
    off="$(awk -F'\t' -v f="$f" '$2 == f {print $1; exit}' "$GPU_LOG_MARKS" 2>/dev/null || true)"
    sz="$(stat -f%z "$f" 2>/dev/null || echo 0)"
    [[ "$off" =~ ^[0-9]+$ ]] && [ "$off" -le "$sz" ] || off=0
    tail -c "+$((off + 1))" "$f" 2>/dev/null | grep -aE "$GPU_QUEUE_RE" || true
  done | tail -n 20 | LC_ALL=C cut -c1-400
}
ue_gpu_crash() { # <크래시 폴더> [Wine 로그에 GPU 오류가 있었으면 1]
  local x l
  x="$(ue_text "$1/CrashContext.runtime-xml")"
  [ "$(ue_field "$x" IsStall)" = true ] && return 1
  case "$(ue_field "$x" CrashType)" in
    GPUCrash) return 0 ;;
    Hang)
      [ "${2:-0}" = 1 ] && return 0
      ue_field "$x" ErrorMessage | grep -iE "$GPU_HANG_RE" >/dev/null && return 0
      for l in "$1"/*.log; do
        [ -f "$l" ] && ue_text "$l" | grep -iE "$GPU_HANG_LOG_RE" >/dev/null && return 0
      done ;;
  esac
  return 1
}
# 게임 중 GPU 멈춤 (12/20 제보: 경고 화면에서 소리만 나고 화면이 그대로). GPU 작업 하나가 시간을 넘기면
# (kIOGPUCommandBufferCallbackErrorTimeout) macOS가 그 뒤 게임의 그래픽 작업을 버려요(...SubmissionsIgnored). 게임은 계속 돌아서
# 소리는 나고 CPU도 써서 멈춤 감지(hang_mark)에 안 걸리고, 이 줄은 Wine 로그에 안 남고 macOS 로그에만 남아요.
# 판 동안 macOS 로그에서 게임 프로세스의 그 줄만 받아 GPU_LIVE에 적어요 (log stream, 관리자 권한 필요 없음).
gpu_live_stop() {
  local p; p="$(cat "$GPU_LIVE_PID" 2>/dev/null || true)"
  # 그 pid가 아직 우리가 띄운 log인지 보고 꺼요 (pid가 다른 프로세스에 다시 쓰였을 수 있어요)
  if [[ "$p" =~ ^[0-9]+$ ]] && [ "$(ps -o comm= -p "$p" 2>/dev/null | sed 's:.*/::')" = log ]; then kill "$p" 2>/dev/null || true; fi
  rm -f "$GPU_LIVE_PID"
}
gpu_live_start() { # <게임 pid>
  [[ "${1:-}" =~ ^[0-9]+$ ]] && [ -x /usr/bin/log ] || return 0
  gpu_live_stop
  # 조건을 둘로 나눠 써요: log가 맨 위에 찍는 조건 줄에 오류 이름 전체가 들어가지 않게 (GPU_QUEUE_RE에 걸리지 않게)
  /usr/bin/log stream --style compact \
    --predicate "processID == $1 AND eventMessage CONTAINS \"kIOGPUCommandBuffer\" AND eventMessage CONTAINS \"CallbackError\"" \
    >> "$GPU_LIVE" 2>/dev/null &
  echo $! > "$GPU_LIVE_PID"
}
# 버리는 줄이 GPU_STALL_SECS초 넘게 이어지면 화면이 멈춘 걸로 봐요 (한 번 시간을 넘기고 곧 풀리는 판도 있어서 바로 알리지 않아요).
# 앱이 띠로 알리고, 판이 끝나면 gpu_crash_scan이 GPU 멈춤 기록을 남겨요.
# 멈추면 macOS가 버린 작업마다 한 줄씩 1초에 1000줄 넘게 찍어요 (맥 12/20: 10초에 11,747줄, 2.9MB). 멈춤 표시를 남기거나
# 파일이 GPU_LIVE_MAX바이트를 넘으면 받기를 그만둬요 (기록과 보고서에는 그때까지 받은 줄이면 충분해요).
GPU_STALL_SECS=10
GPU_LIVE_MAX=8000000
gpu_live_check() { # <지금> ; 상태는 전역 gls_first, gls_n
  local n
  [ -f "$GPU_LIVE" ] || return 0
  [ -f "$GPU_LIVE_PID" ] || return 0   # 이번 판은 이미 그만 받았어요
  n="$(LC_ALL=C grep -ac 'SubmissionsIgnored' "$GPU_LIVE" 2>/dev/null || true)"; [[ "$n" =~ ^[0-9]+$ ]] || n=0
  # 8MB가 차도록 버린 작업이면 잠깐 걸린 게 아니에요 (맥 12/20: 시작하고 6-7초 만에 찼어요): 10초를 기다리지 않고 남겨요
  if [ "$(stat -f%z "$GPU_LIVE" 2>/dev/null || echo 0)" -gt $GPU_LIVE_MAX ]; then
    if [ "$n" -gt 0 ] && [ ! -f "$GPUSTALL_FLAG" ]; then echo "$1" > "$GPUSTALL_FLAG"; fi
    gpu_live_stop; return 0
  fi
  [ "$n" -gt 0 ] || return 0
  if [ -z "$gls_first" ]; then gls_first=$1; gls_n=$n; return 0; fi
  if [ ! -f "$GPUSTALL_FLAG" ] && [ $(( $1 - gls_first )) -ge $GPU_STALL_SECS ] && [ "$n" -gt "$gls_n" ]; then
    echo "$1" > "$GPUSTALL_FLAG"; gpu_live_stop
  fi
  return 0
}
gpu_crash_scan() { # <판 시작 시각> <그 판의 MetalFX 0/1> <그 판의 Metal 4 0/1> [wait]
  local d t best="" bt=0 f l i x="" k v q qe=0
  [[ "${1:-}" =~ ^[0-9]+$ ]] || return 0
  # 게임이 꺼진 뒤 UE의 크래시 보고 도구가 폴더를 마저 쓸 시간을 줘요 (도구가 떠 있으면 30초까지)
  if [ "${4:-}" = wait ]; then
    sleep 3
    for i in $(seq 10); do pgrep -f 'CrashReportClient' >/dev/null 2>&1 || break; sleep 3; done
  fi
  q="$(gpu_queue_errors "$1")"; [ -n "$q" ] && qe=1
  while IFS= read -r d; do
    t="$(stat -f%m "$d/CrashContext.runtime-xml" 2>/dev/null || echo 0)"
    [ "$t" -ge "$1" ] && [ "$t" -gt "$bt" ] && ue_gpu_crash "$d" "$qe" && { bt=$t; best="$d"; }
  done < <(ue_crash_globs)
  # 크래시 폴더가 없어도 Metal이 GPU 작업을 버렸으면 남겨요 (12/17, 12/18 멈춤은 폴더가 없었어요)
  [ -n "$best" ] || [ $qe = 1 ] || return 0
  mkdir -p "$LOG_DIR" "$PLAY_DIR"
  f="$LOG_DIR/gpu-crash-$(date +%Y%m%d-%H%M%S).txt"; [ -n "$best" ] && x="$(ue_text "$best/CrashContext.runtime-xml")"
  {
    echo "Silver Palace GPU hang report, $(date '+%Y-%m-%d %H:%M:%S %z')"
    if [ -n "$best" ]; then
      echo "Unreal crash folder: $(basename "$best"), written $(date -r "$bt" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '?')"
    else echo "Unreal crash folder: none"; fi
    echo "CrashType: $(ue_field "$x" CrashType)"
    echo "ErrorMessage: $(ue_field "$x" ErrorMessage)"
    echo "MetalFX on for this game: $([ "${2:-0}" = 1 ] && echo yes || echo no)"
    echo "Metal 4 on for this game: $([ "${3:-0}" = 1 ] && echo yes || echo no)"
    echo "Settings now: engine=$(engine_current) metalfx=$(setting metalfx) metal4=$(setting metal4) raytracing=$(setting raytracing) vram_cap_mb=$(vram_cap_mb) fsr_metalfx=$(setting fsr_metalfx) fsr_fps=$(setting fsr_fps) dx=$(setting dx) D3DMetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo none) runtime=$(runtime_active)"
    echo
    echo "--- Crash context fields"
    for k in CrashGUID IsStall SecondsSinceStart EngineVersion BuildVersion GameName UserActivityHint GameStateName \
             Misc.PrimaryGPUBrand Misc.CPUBrand MemoryStats.TotalPhysical MemoryStats.UsedPhysical; do
      v="$(ue_field "$x" "$k")"; [ -n "$v" ] && echo "$k: $v"
    done
    if [ -n "$q" ]; then echo; echo "--- Metal GPU errors in the Wine log"; echo "$q"; fi
    for l in ${best:+"$best"/*.log}; do
      [ -f "$l" ] || continue
      echo; echo "--- $(basename "$l"), lines about the GPU, then the last lines"
      ue_text "$l" | grep -iE "$GPU_HANG_RE|$GPU_HANG_LOG_RE|timeout|hang" | tail -n 40 | LC_ALL=C cut -c1-400 || true
      echo "..."; tail -c 65536 "$l" | LC_ALL=C tr -d '\000\r' | tail -n 40 | LC_ALL=C cut -c1-400 || true
    done
  } 2>/dev/null | redact > "$f"
  echo "$(date +%s) ${2:-0} ${3:-0} $f" > "$GPUCRASH_FLAG"
}
# ---------- 메모리 지킴이 (이슈 #5) ----------
# 게임 창이 뜨기 전에 메모리가 끝없이 늘면 macOS가 앱을 멈추고 강제로 끄기 전에 게임을 꺼요. 감시꾼(play-watch)이 게임 창을
# 볼 때까지 MEM_GUARD_EVERY초마다 재요. 재는 것은 이 런처의 Wine으로 도는 프로세스 모두(게임, 공식 실행기, wineserver,
# Wine 서비스)의 메모리 합이에요. 값은 Activity Monitor의 '메모리'와 같은 것(압축되거나 스왑으로 나간 몫, 그래픽 메모리까지)
# 이라 top으로 재요. RSS는 그 절반도 안 될 때가 있어요 (맥에서 잰 값: 541MB 대 224MB).

# 명령이 <초> 안에 끝나지 않으면 끄고 실패(124)로 쳐요. macOS에는 timeout 명령이 없어요. lsof는 응답 없는 네트워크 디스크가
# 붙어 있으면 멈출 수 있고, 메모리가 모자라면 무엇이든 느려져서, 지킴이가 그 때문에 서 있지 않게 해요.
timed() { # <초> <명령…>
  local t="$1" p i; shift
  "$@" & p=$!
  for ((i = 0; i < t * 5; i++)); do kill -0 "$p" 2>/dev/null || break; sleep 0.2; done
  if kill -0 "$p" 2>/dev/null; then kill -KILL "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; return 124; fi
  wait "$p"
}
# Wine이 이 Windows 환경(prefix)에 만든 서버 폴더: /tmp/.wine-<uid>/server-<장치 번호 16진>-<inode 16진>
wine_server_dir() {
  local di
  di="$(stat -L -f '%d %i' "$PREFIX" 2>/dev/null)" || return 1
  # shellcheck disable=SC2086  # 숫자 두 개로 나눠 넘겨요
  printf '/tmp/.wine-%s/server-%x-%x\n' "$(id -u)" $di
}
# 이 런처의 Wine 프로세스 (한 줄에 pid 하나). Windows 프로그램은 ps에 C:\… 이름으로 보이고 실행 파일도 임시 폴더의 복사본이라
# 경로로는 못 찾아요. 그래서 두 가지로 찾아 합쳐요: 서버 폴더를 열고 있는 프로세스와, 런타임의 locale.nls를 올린 프로세스
# (Wine 프로세스는 모두 올려요). 둘 다 이 런처의 것만 잡아서 다른 Wine(CrossOver 같은)의 프로세스는 섞이지 않아요.
# both를 주면 두 방법 모두에 잡힌 것만 찍어요 (이름을 보지 않고 꺼야 할 때: 그 파일을 잠깐 읽던 다른 프로그램은 빠져요).
wine_pids_lsof() { # [both]
  local srv nls="$WINE_DIR/share/wine/nls/locale.nls"
  srv="$(wine_server_dir || true)"
  {
    if [ -n "$srv" ] && [ -d "$srv" ]; then timed 5 lsof -t +d "$srv" 2>/dev/null || true; fi
    if [ -f "$nls" ]; then timed 5 lsof -t -- "$nls" 2>/dev/null || true; fi
  } | awk -v need="${1:+2}" '/^[0-9]+$/ && ++n[$1] == (need ? need : 1)' || true
}
# 프로세스 하나의 작업 폴더가 이 런처의 프리픽스 안인가요 (Wine의 Windows 프로그램은 drive_c 아래에서 돌아요).
# lsof 전체 검색이 답하지 않았을 때 게임 프로세스를 하나씩 확인하는 데 써요.
wine_pid_in_prefix() { # <pid>
  local pr; pr="$(home_real)/prefix"
  timed 3 lsof -a -p "$1" -d cwd -Fn 2>/dev/null | grep -F "n$pr/" >/dev/null
}
# 메모리를 잴 프로세스: 위 목록에 확인된 게임 프로세스를 더한 것. 확인된 게임이 하나도 없으면 (lsof가 답하지 않았어요)
# 명령줄로 찾은 것을 더해서 게임은 꼭 재요.
wine_pids_all() { # [wine_pids_lsof가 찍은 pid들 [game_pids_wine이 찍은 pid들]]
  local lw="${1-}" gm="${2-}"
  [ $# -gt 0 ] || lw="$(wine_pids_lsof)"
  [ $# -gt 1 ] || gm="$(game_pids_wine "$lw")"
  [ -n "$gm" ] || gm="$(pgrep -f "$GAME_PAT" 2>/dev/null || true)"
  printf '%s\n%s\n' "$lw" "$gm" | awk '/^[0-9]+$/ && !seen[$1]++'
}
# 신호를 보내도 되는 게임 프로세스: 명령줄이 게임이면서 이 런처의 Wine 프로세스로 확인된 것만 (위 목록에 있거나, 작업
# 폴더가 이 런처의 프리픽스 안). 명령줄에 게임 이름이 들어간 다른 프로세스(터미널에서 친 명령, 다른 Wine의 게임)는
# 멈추거나 끄지 않아요.
game_pids_wine() { # <wine_pids_lsof가 찍은 pid들>
  local w p; w=" $(echo $1 | tr '\n' ' ') "
  for p in $(pgrep -f "$GAME_PAT" 2>/dev/null || true); do
    case "$w" in
      *" $p "*) echo "$p" ;;
      *) if wine_pid_in_prefix "$p"; then echo "$p"; fi ;;
    esac
  done
  return 0
}
# top이 적는 메모리 글자("541M", "1392K+", "11G")를 MB로 바꾸는 awk 함수
MEM_AWK='function mb(v,   u, n) { gsub(/[+-]/, "", v); u = substr(v, length(v)); n = v + 0
  if (u == "K") n /= 1024; else if (u == "G") n *= 1024; else if (u == "T") n *= 1048576; else if (u == "B") n /= 1048576
  return n }'
# "<Wine 전체 MB> <게임 MB> <프로세스 수> <게임 스레드 수>"를 찍어요 (스레드 수는 게임 프로세스 가운데 가장 큰 값, 모르면 0). top 한 번으로 재고, top이 답하지 않으면 RSS 합으로 대신해요 (적게 잡혀요).
wine_mem_sample() { # [pid …]
  local pids="$*" args=() p gp out=""
  for p in $pids; do args+=(-pid "$p"); done
  [ ${#args[@]} -gt 0 ] || { echo "0 0 0 0"; return 0; }
  gp=" $(pgrep -f "$GAME_PAT" 2>/dev/null | tr '\n' ' ' || true)"
  out="$(timed 10 top -l 1 "${args[@]}" -stats pid,mem,threads 2>/dev/null | awk -v gp="$gp" "$MEM_AWK"'
    f && NF >= 2 { m = mb($2); t += m; c++; if (index(gp, " " $1 " ")) { g += m; if ($3 + 0 > th) th = $3 + 0 } }
    $1 == "PID" { f = 1 }
    END { if (c) printf "%d %d %d %d\n", t, g, c, th }' || true)"
  if [ -z "$out" ]; then
    # shellcheck disable=SC2086
    out="$(ps -o pid=,rss= -p "$(echo $pids | tr ' ' ',')" 2>/dev/null | awk -v gp="$gp" '
      { m = $2 / 1024; t += m; c++; if (index(gp, " " $1 " ")) g += m } END { if (c) printf "%d %d %d 0\n", t, g, c }' || true)"
  fi
  echo "${out:-0 0 0 0}"
}
# 프로세스마다 한 줄 (보고서와 ./silverctl.sh memory용): pid, 메모리(MEM), 그 가운데 압축된 몫(CMPRS)과 비울 수 있는 몫(PURG),
# 쓴 CPU 시간, 스레드 수, 페이지 폴트, 이름. MEM이 ps의 RSS + CMPRS보다 훨씬 크면 그 차이는 그래픽(Metal) 메모리예요.
# 이 열들을 모르는 top이면 예전 열로 다시 찍어요.
wine_mem_table() { # <pid들>
  local args=() p s out
  for p in $1; do args+=(-pid "$p"); done
  [ ${#args[@]} -gt 0 ] || return 0
  for s in pid,mem,cmprs,purg,time,threads,faults,command pid,mem,threads,command; do
    out="$(timed 10 top -l 1 "${args[@]}" -stats "$s" 2>/dev/null | awk '$1 == "PID" { f = 1 } f' || true)"
    if [ -n "$out" ]; then printf '%s\n' "$out"; return 0; fi
  done
}
# 게임 프로세스가 지금까지 쓴 CPU 시간 (ps의 [시:]분:초.백분초, 없으면 -). 메모리가 늘 때 계산하며 도는지 기다리는지 알려 줘요.
game_cpu_time() { # <게임 pid>
  local t=""
  if [ -n "${1:-}" ]; then t="$(ps -o time= -p "$1" 2>/dev/null | tr -d ' ' || true)"; fi
  echo "${t:--}"
}
mac_memory_mb() { echo $(( $(sysctl -n hw.memsize 2>/dev/null || echo 17179869184) / 1048576 )); }
mem_pressure() { # macOS 메모리 압박 단계: 1 보통, 2 주의, 4 위험
  local l; l="$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo 1)"
  [[ "$l" =~ ^[0-9]+$ ]] || l=1
  echo "$l"
}
# 한도를 넘었나요: Wine 전체가 맥 메모리의 MEM_GUARD_PCT% 이상이거나, 메모리 압박이 '위험'이면서 MEM_GUARD_CRIT% 이상
mem_guard_over() { # <Wine 전체 MB> <압박 단계>
  local mac; mac="$(mac_memory_mb)"
  [ "$1" -ge $((mac * MEM_GUARD_PCT / 100)) ] || { [ "$2" -ge 4 ] && [ "$1" -ge $((mac * MEM_GUARD_CRIT / 100)) ]; }
}
# 그 뒤에 메모리 지킴이가 게임을 껐나요
mem_quit_since() { # <epoch 초>
  local t=""
  if [ -f "$MEMQUIT_FLAG" ]; then read -r t _ < "$MEMQUIT_FLAG" || true; fi
  [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -ge "$1" ]
}
# 게임 창이 지금 있나요 (Wine 안에서 봐요: 창 목록은 wineserver가 답해서 게임을 멈춰 둔 채로도 알 수 있어요). 0 = 있어요.
# 메모리가 모자라면 Wine 프로세스를 새로 띄우는 것부터 오래 걸릴 수 있어서, 15초 안에 답이 없으면 없는 걸로 봐요.
gamewin_now() { timed 15 spwin /gamewin >/dev/null 2>&1; }
# 끄기 전에 원인을 찾을 단서를 남겨요: 잰 값과 그 흐름, 메모리 압박과 스왑, 설정, 프로세스마다 메모리, 게임이 올린 그래픽
# 라이브러리. 앞부분은 바로 적고 mem-quit 표시도 바로 남겨요 (게임시작이 그걸 보고 결과를 알려요). 느린 부분(top, lsof)은
# 15초까지만 기다려요. 게임은 멈춰 둔 상태라 그동안 더 늘지 않아요.
mem_mark_detail() { # <Wine pid들> <게임 pid> <보고서 파일>  느린 부분
  {
    echo; echo "--- Wine processes (MEM as in Activity Monitor)"
    wine_mem_table "$1"
    # 이름(comm)만 적어요. 명령줄(command)에는 공식 실행기가 게임에 넘긴 일회용 실행 확인 값이 있어서 읽지 않아요.
    echo; echo "--- The same processes in ps (pid, %cpu, rss KB, elapsed, state, name)"
    # shellcheck disable=SC2086
    ps -o pid=,%cpu=,rss=,etime=,state=,comm= -p "$(echo $1 | tr ' ' ',')" 2>/dev/null | LC_ALL=C cut -c1-200 || true
    if [ -n "$2" ]; then
      echo; echo "--- Graphics libraries loaded by the game"
      lsof -p "$2" 2>/dev/null | awk '{ print $NF }' | grep -iE 'd3d|dxgi|dxmt|winemetal|vulkan|moltenvk|nvngx|nvapi' | sed 's|.*/||' | sort -u || true
    fi
  } 2>/dev/null | redact >> "$3"
}
mem_mark() { # <Wine 전체 MB> <게임 MB> <압박 단계> <Wine pid들>
  local f gp; mkdir -p "$LOG_DIR" "$PLAY_DIR"
  f="$LOG_DIR/memory-$(date +%Y%m%d-%H%M%S).txt"
  gp="$(game_pid)"
  {
    echo "Silver Palace memory guard, $(date '+%Y-%m-%d %H:%M:%S %z')"
    echo "All Wine processes of this launcher: $1 MB (the game: $2 MB), no game window yet"
    echo "Mac memory: $(mac_memory_mb) MB; limit ${MEM_GUARD_PCT}%, or ${MEM_GUARD_CRIT}% under critical memory pressure"
    echo "Memory pressure level: $3 (1 normal, 2 warning, 4 critical)"
    sysctl vm.swapusage 2>/dev/null || true
    echo "Settings: engine=$(setting engine) tpshell=$(setting tpshell) metalfx=$(setting metalfx) metal4=$(setting metal4) raytracing=$(setting raytracing) vram_cap_mb=$(vram_cap_mb) dx=$(setting dx) runtime=$(runtime_active) game=$(game_version)"
    if [ -n "$gp" ]; then   # 이름이 아니라 숫자만 적어요 (명령줄은 읽지 않아요)
      echo "Game process: pid $gp, $(ps -o %cpu=,time=,rss=,etime= -p "$gp" 2>/dev/null | awk '{ printf "%s%% CPU now, %s CPU time, RSS %d MB, up %s", $1, $2, $3 / 1024, $4 }' || true)"
    fi
    if [ -s "$MEM_SERIES" ]; then
      echo; echo "--- Samples before the quit: time, all Wine MB, game MB, processes, pressure, game CPU time, game threads"
      tail -n 40 "$MEM_SERIES"
    fi
  } 2>/dev/null | redact > "$f"
  echo "$(date +%s) $1 $f" > "$MEMQUIT_FLAG"
  timed 15 mem_mark_detail "$4" "$gp" "$f" || true
  return 0
}
# 창 없이 메모리가 한도를 넘은 게임을 꺼요 (게임 프로세스는 이미 멈춰 둔 상태예요). 단서를 남기고, 게임을 바로 끄고(SIGKILL),
# 남은 Wine도 wineserver -k로 정리해요 (공식 실행기까지: 다음 게임시작은 깨끗한 상태에서 해요). 그래도 남았으면 확실히
# 이 런처의 Wine인 프로세스(두 방법 모두에 잡힌 것)와 확인된 게임만 하나씩 꺼요. 확인 안 된 프로세스에는 신호를 보내지 않아요.
mem_guard_quit() { # <Wine 전체 MB> <게임 MB> <압박 단계> <Wine pid들> <신호를 보내도 되는 게임 pid들>
  local p i lw
  mem_mark "$1" "$2" "$3" "$4"
  for p in $5; do kill -KILL "$p" 2>/dev/null || true; done
  for i in $(seq 10); do game_up || break; sleep 0.5; done
  if [ -x "$WINE_DIR/bin/wineserver" ]; then wserver -k 2>/dev/null || true; fi
  for i in $(seq 20); do { wine_running || game_up; } || break; sleep 0.5; done
  if wine_running || game_up; then
    lw="$(wine_pids_lsof both)"
    for p in $lw $(game_pids_wine "$lw"); do kill -KILL "$p" 2>/dev/null || true; done
  fi
  return 0
}
# 한 번 재서 적어 두고, 한도를 넘었으면 게임을 끄거나 놓아줘요. 0 = 게임을 껐어요.
#   1. 잘못 잰 한 번으로 끄지 않게 바로 다시 재요. 두 번 다 넘어야 해요.
#   2. 게임 프로세스를 멈춰요 (SIGSTOP): 확인하는 동안 더 늘지 않아요. 이 런처의 Wine 프로세스로 확인된 것만 멈춰요.
#   3. 게임 창이 있으면 (이번 판에 본 적이 있거나 지금 있으면) 다시 돌게 놓아주고, 이 판에서는 더 재지 않아요.
#      창이 있는 게임은 메모리를 많이 써도 끄지 않아요.
#   4. 창이 없으면 꺼요 (mem_guard_quit).
mem_guard_check() { # <게임 pid (CPU 시간을 적을 프로세스)> [record: 적기만 하고 아무것도 멈추지 않아요]
  local lw pids mb gmb np th lvl gp p tag
  lw="$(wine_pids_lsof)"; gp="$(game_pids_wine "$lw")"; pids="$(wine_pids_all "$lw" "$gp")"
  for tag in "" " (checked again)"; do
    # shellcheck disable=SC2086
    read -r mb gmb np th <<< "$(wine_mem_sample $pids)"; lvl="$(mem_pressure)"
    echo "$(date +%H:%M:%S) $mb $gmb $np $lvl $(game_cpu_time "${1:-}") ${th:-0}$tag" >> "$MEM_SERIES"
    [ "${2:-}" != record ] || return 1
    mem_guard_over "$mb" "$lvl" || return 1
  done
  for p in $gp; do kill -STOP "$p" 2>/dev/null || true; done
  if [ -f "$GAMEWIN_FLAG" ] || gamewin_now; then
    : > "$GAMEWIN_FLAG"
    for p in $gp; do kill -CONT "$p" 2>/dev/null || true; done
    echo "$(date +%H:%M:%S) over the limit, but the game has a window: left running" >> "$MEM_SERIES"
    return 1
  fi
  mem_guard_quit "$mb" "$gmb" "$lvl" "$pids" "$gp"
  return 0
}
# 메모리 지킴이가 보는 값을 그대로 찍어요 (아무것도 바꾸거나 끄지 않아요). --short면 프로세스 표는 빼요.
cmd_memory() { # [--short]
  local pids srv mac lvl mb gmb np th
  mac="$(mac_memory_mb)"; lvl="$(mem_pressure)"; srv="$(wine_server_dir || true)"
  pids="$(wine_pids_all)"
  # shellcheck disable=SC2086
  read -r mb gmb np th <<< "$(wine_mem_sample $pids)"
  echo "guard=$(setting mem_guard)"
  echo "mac_mb=$mac"
  echo "limit_mb=$((mac * MEM_GUARD_PCT / 100))"
  echo "critical_limit_mb=$((mac * MEM_GUARD_CRIT / 100))"
  echo "pressure=$lvl"
  echo "server_dir=$([ -n "$srv" ] && [ -d "$srv" ] && echo 1 || echo 0)"
  echo "wine_procs=$np"
  echo "wine_mb=$mb"
  echo "game_mb=$gmb"
  echo "game_window_seen=$([ -f "$GAMEWIN_FLAG" ] && echo 1 || echo 0)"
  echo "over=$(mem_guard_over "$mb" "$lvl" && echo 1 || echo 0)"
  if [ "${1:-}" != --short ]; then wine_mem_table "$pids"; fi
}
# ---------- 판마다 성능 기록 (호환성 표용) ----------
# 게임하는 동안 1분마다 한 줄: 게임 메모리, CPU, Metal HUD를 켰으면 FPS와 GPU 시간. 문제 보고에 요약과 함께 실려서,
# 보고가 쌓이면 README의 맥 호환성 표를 실제 숫자로 채워요. 게임이 지금 어느 화면(필드, 전투)에 있는지는 알 수 없어서,
# 게임 창이 뜬 뒤 처음 PERF_EARLY분은 '타이틀과 로그인', 그 뒤는 '플레이 중'으로 묶어요.
# 줄: "<게임 켠 뒤 분> <시각> <단계 0 창 전 / 1 처음 몇 분 / 2 그 뒤> <게임이 맨 앞 y/n> <게임 MB> <CPU %> <FPS 평균> <가장 낮은 1초 FPS> <GPU ms>"
cpu_secs() { # <pid>  지금까지 쓴 CPU 시간(초, 정수). ps의 time은 [[일-]시:]분:초.백분초예요
  ps -o time= -p "$1" 2>/dev/null | awk -F'[-:]' '{ n = NF; s = $n + 60 * $(n-1); if (n > 2) s += 3600 * $(n-2); if (n > 3) s += 86400 * $(n-3); printf "%d\n", s; f = 1 }
    END { if (!f) print "" }' || true
}
game_gfx_summary() { # 게임 안 그래픽 설정 (GameUserSettings.ini): 해상도, 프레임 제한, 수직 동기, 품질 단계
  local f q="" g v
  f="$(gus_file)"; [ -f "$f" ] || { echo "game settings file not found"; return 0; }
  for g in $PRESET_SG Texture AntiAliasing Resolution; do
    v="$(ini_get "$f" ScalabilityGroups "sg.${g}Quality")"; q="$q${q:+ }$g=${v:-?}"
  done
  echo "resolution $(ini_get "$f" /Script/Engine.GameUserSettings ResolutionSizeX)x$(ini_get "$f" /Script/Engine.GameUserSettings ResolutionSizeY), frame limit $(ini_get "$f" /Script/Engine.GameUserSettings FrameRateLimit | cut -d. -f1), VSync $(ini_get "$f" /Script/Engine.GameUserSettings bUseVSync), quality levels: $q"
}
# 실행기 로그에서 Metal HUD 기록 줄을 읽어요: "metal-HUD: <첫 프레임 번호>,<값>,<값>,<간격 ms>,<GPU ms>,<간격>,<GPU>,…" (1초에 한 줄).
# <시작 바이트>부터 끝까지 보고, 이미 센 프레임(번호가 <마지막 프레임> 이하)은 건너뛰어요.
# 찍는 값: "<FPS 평균> <가장 낮은 1초 FPS> <GPU ms 평균> <마지막 프레임>" (줄이 없으면 FPS 자리에 -)
hud_fps() { # <로그> <시작 바이트> <마지막 프레임>
  { tail -c +"$(( $2 + 1 ))" "$1" 2>/dev/null || true; } | tr -d '\r' | LC_ALL=C awk -v last="$3" '
    { i = index($0, "metal-HUD: "); if (!i) next
      n = split(substr($0, i + 11), a, ","); if (n < 5) next
      fr = a[1] + 0; if (fr <= last) next
      k = 0; ms = 0; g = 0
      for (j = 4; j + 1 <= n; j += 2) { v = a[j] + 0; if (v <= 0) continue; ms += v; g += a[j + 1] + 0; k++ }
      if (k == 0) next
      if (ms / k < 1) { ms *= 1000; g *= 1000 }   # 초로 적힌 판이면 ms로
      f1 = k * 1000 / ms; if (low == "" || f1 < low) low = f1
      frames += k; tms += ms; tg += g; mx = fr + k - 1 }
    END { if (frames) printf "%.0f %.0f %.1f %d\n", frames * 1000 / tms, low, tg / frames, mx; else printf "- - - %d\n", last }' || true
}
hud_log_now() { local l; l="$(newest "$LOG_DIR"/launcher-*.log)"; if [ -n "$l" ]; then wine_log_parts "$l" | tail -n 1; fi; }   # 실행기 로그에서 지금 쓰이는 조각
perf_lines() { local n; n="$(grep -vc '^#' "$1" 2>/dev/null || true)"; echo "${n:-0}"; }   # 기록 파일의 성능 줄 수
file_size() { local n; n="$(wc -c < "$1" 2>/dev/null | tr -d ' ' || true)"; echo "${n:-0}"; }
perf_begin() { # 새 판: 앞 판 기록(3분 넘게 적힌 것)은 .prev로 남기고, 맨 위에 이번 판의 설정을 적어요
  if [ "$(perf_lines "$PERF_SERIES")" -ge 3 ]; then mv -f "$PERF_SERIES" "$PERF_SERIES.prev"; fi
  {
    echo "# $(date '+%Y-%m-%d %H:%M %z') engine=$(engine_current) dx=$(setting dx) metalfx=$(setting metalfx) metal_hud=$(setting metal_hud) retina=$(setting retina) runtime=$(runtime_active) game=$(game_version) display=${SILVER_DISPLAY:-unknown}"
    echo "# in game: $(game_gfx_summary)"
  } 2>/dev/null > "$PERF_SERIES" || true
}
# 판 하나의 요약 (보고서용): 단계마다 몇 분, 게임 메모리 평균과 최고, CPU 평균, 그리고 게임이 맨 앞이고 Metal HUD가 켜져
# 있던 분의 FPS 평균, 가장 낮은 1초 FPS, GPU 시간
perf_summary() { # <기록 파일> <EARLY 분>
  LC_ALL=C awk -v early="$2" '
    /^#/ { next }
    NF >= 9 { p = $3; seen[p] = 1; n[p]++; m[p] += $5; if ($5 + 0 > mx[p]) mx[p] = $5 + 0; c[p] += $6
      if ($4 == "y" && $7 != "-") { fn[p]++; fs[p] += $7; gs[p] += $9; if (!(p in lo) || ($8 + 0 < lo[p])) lo[p] = $8 + 0 } }
    END {
      name[0] = "Before the game window"; name[1] = "First " early " min with the window (title and login, usually)"; name[2] = "After that (playing: field, combat)"
      for (p = 0; p <= 2; p++) {
        if (!seen[p]) continue
        printf "%s: %d min, game memory avg %.1f GB, peak %.1f GB, CPU avg %d%% (100%% = one core)", name[p], n[p], m[p] / n[p] / 1024, mx[p] / 1024, c[p] / n[p]
        if (fn[p]) printf ", FPS avg %d, lowest second %d, GPU %.1f ms a frame (%d min in front with Metal HUD)\n", fs[p] / fn[p], lo[p], gs[p] / fn[p], fn[p]
        else if (p) printf ", FPS not recorded (turn on Metal HUD in Settings > Graphics and keep the game in front)\n"
        else printf "\n"
      }
    }' "$1" 2>/dev/null || true
}
perf_report() { # 보고서의 State 아래에 넣는 줄들: 마지막 판, 그게 3분이 안 되면 그 앞 판도
  local f
  for f in "$PERF_SERIES" "$PERF_SERIES.prev"; do
    [ "$(perf_lines "$f")" -gt 0 ] || continue
    echo "- Performance, $( [ "$f" = "$PERF_SERIES" ] && echo 'last game' || echo 'the game before' ) ($(head -n 1 "$f" | cut -c3- | cut -d' ' -f1-3)):"
    sed -n 's/^# in game: /  - In-game settings: /p' "$f"
    perf_summary "$f" "$PERF_EARLY" | sed 's/^/  - /'
    [ "$(perf_lines "$f")" -lt 3 ] || break
  done
}
# 판마다 FPS 한 줄 (메인 화면의 평균 FPS): "<끝난 때> <FPS 평균> <가장 낮은 1초> <잰 분>". 창이 뜨고 PERF_EARLY분이
# 지난 뒤(타이틀·로그인 말고 실제로 노는 때), 게임이 맨 앞이던 분만 세요. 잰 분이 없으면 적지 않아요. 최근 50판만 남겨요.
fps_history_add() {
  local line
  line="$(LC_ALL=C awk '!/^#/ && NF >= 9 && $3 == 2 && $4 == "y" && $7 ~ /^[0-9]+$/ { n++; s += $7; if (lo == "" || $8 + 0 < lo) lo = $8 + 0 }
    END { if (n) printf "%.0f %d %d\n", s / n, lo, n }' "$PERF_SERIES" 2>/dev/null || true)"
  [ -n "$line" ] || return 0
  echo "$(date +%s) $line" >> "$FPS_HISTORY"
  write_from "$FPS_HISTORY" tail -n 50 "$FPS_HISTORY" || true
}
cmd_play_watch() {
  local i now start="" seen="" hb=0 pid cpu lg t quiet low=0 hung=0 hung_at=0 fp bg=0 want armed mc=0 wc=0 wp="" w0 mfx mtl4
  local pt=0 pcs="" wt="" hl="" hoff=0 hfr=-1 ph cs mb hud sz fa fl gm rec glp="" upd=0
  gls_first=""; gls_n=0   # gpu_live_check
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
  mtl4="$(metal4_active && echo 1 || echo 0)"
  rm -f "$GPUSTALL_FLAG"; : > "$GPU_LIVE"
  gpu_log_marks || true
  mfx="$(metalfx_active && echo 1 || echo 0)"   # 게임은 켤 때의 환경 값을 써요: 판 중간에 설정을 바꿔도 이 값이에요
  # armed: 1 지켜봐요, 0 물러났어요 (0.4.3부터 메모리 감시는 늘 켜져 있어요. 끌 이유가 없어서 스위치를 뺐어요)
  armed=1
  : > "$MEM_SERIES"; w0="$(date +%s)"
  rec=full   # 기록 수준 설정은 0.4.3에서 뺐어요 (늘 전체)
  perf_begin
  if [ "$(setting game_mode_force)" = 1 ]; then game_mode_force_begin; fi
  while game_up || game_respawned; do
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
    # 게임 프로세스가 바뀌면(공식 실행기가 다시 띄운 경우) 그 pid로 다시 받아요
    if [ "$pid" != "$glp" ]; then
      # 앞 프로세스가 없어졌으면 게임이 스스로 다시 켜진 거예요 (맨 위 exe에서 Shipping exe로 바뀐 거면 둘 다 살아 있어요).
      # 앞 게임의 멈춤 표시와 기준값을 새 게임에 쓰지 않아요
      if [ -n "$glp" ] && ! kill -0 "$glp" 2>/dev/null; then
        pcs=""; low=0; hung=0; rm -f "$HUNG_FLAG" "$GPUSTALL_FLAG"; : > "$GPU_LIVE"
        play_restart_note "game restarted itself (pid $glp -> $pid)"
      fi
      gpu_live_start "$pid"; glp="$pid"; gls_first=""; gls_n=0
    fi
    gpu_live_check "$now"
    # 메모리 지킴이: 이번 판에서 게임 창을 볼 때까지만 재요 (mem_guard_check). 게임시작이 기다리다 놓친 창(5분 넘게
    # 걸린 첫 실행, 공식 실행기 창에서 직접 켠 게임)은 30초마다 뒤에서 찾아봐요. 찾으면 표시를 남기고 지킴이는 물러나요.
    if [ "$armed" != 0 ] && [ -f "$GAMEWIN_FLAG" ]; then armed=0; fi
    if [ "$armed" = 2 ] && [ $((now - w0)) -ge $MEM_RECORD_SECS ]; then armed=0; fi
    if [ "$armed" != 0 ]; then
      if [ $((now - mc)) -ge $MEM_GUARD_EVERY ]; then
        mc=$now
        if [ "$armed" = 2 ]; then mem_guard_check "$pid" record || true
        elif mem_guard_check "$pid"; then break; fi
      fi
      if [ $((now - wc)) -ge 30 ] && ! play_starting && { [ -z "$wp" ] || ! kill -0 "$wp" 2>/dev/null; }; then
        wc=$now; ( if gamewin_now; then : > "$GAMEWIN_FLAG"; fi ) & wp=$!
      fi
    fi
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
          hud="$(hud_fps "$hl" $(( hoff > 8192 ? hoff - 8192 : 0 )) "$hfr")"; hoff=$sz
        fi
      fi
      read -r fa fl gm t <<< "$hud"; if [[ "$t" =~ ^-?[0-9]+$ ]]; then hfr=$t; fi
      echo "$(( (now - w0) / 60 )) $(date +%H:%M) $ph $([ "$fp" = "$pid" ] && echo y || echo n) ${mb:-0} $(( (cs - pcs) * 100 / (now - pt) )) $fa $fl $gm" >> "$PERF_SERIES"
      pcs="$cs"; pt=$now
    fi
    if [ $hung = 1 ] && [ "$(setting auto_quit)" = 1 ] && [ $((now - hung_at)) -ge $HANG_QUIT_AFTER ]; then
      echo "$now" > "$AUTOQUIT_FLAG"
      wserver -k 2>/dev/null || true
      break
    fi
  done
  game_mode_force_end   # 판을 닫기 전에 먼저 돌려놔요 (판을 닫은 뒤에 끊기면 아무도 안 돌려놨어요)
  echo "$start $now" > "$PLAY_OPEN"; play_session_close   # 다시 뜨는지 기다린 시간은 플레이 시간에 넣지 않아요
  upd=0; if game_patching $(( $(date +%s) - now + UPDATE_LAST )); then upd=1; fi   # 받은 직후에 꺼졌나요 (아래 검사들이 시간을 써서 지금 봐요)
  fps_history_add
  gpu_live_stop
  rm -f "$HUNG_FLAG" "$GAMEWIN_FLAG" "$GPUSTALL_FLAG"
  if [ $bg = 1 ]; then launcher_bg 0; fi
  rm -f "$WATCH_PID"
  gpu_crash_scan "$start" "$mfx" "$mtl4" wait || true
  if [ $upd = 1 ]; then update_restart_maybe "$start" || true; fi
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
game_patching() { # <초>  그 안에 게임이 받은 업데이트 파일이 있어요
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
  local age s v f=0; age="$(game_age)"
  [ "$age" -gt 0 ] || return 1
  if game_patching "$(( age < UPDATE_QUIET ? age : UPDATE_QUIET ))"; then return 1; fi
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
  for f in "$STOP_FLAG" "$GPUCRASH_FLAG" "$AUTOQUIT_FLAG" "$MEMQUIT_FLAG"; do if flag_since "$f" "$1"; then return 1; fi; done
  while IFS= read -r d; do
    if [ "$(stat -f%m "$d" 2>/dev/null || echo 0)" -ge "$1" ]; then return 1; fi
  done < <(ue_crash_globs)
  if flag_since "$UPDATE_RESTART" "$(( $(date +%s) - 600 ))"; then return 1; fi
  { date +%s > "$UPDATE_RESTART"; } 2>/dev/null || return 1   # 적지 못하면(디스크 가득) 되풀이될 수 있어서 켜지 않아요
  play_restart_note "game quit right after downloading an update and no official launcher was left to start it again: starting the game again"
  SILVER_UI=0 nohup /bin/bash "${BASH_SOURCE[0]}" play >/dev/null 2>&1 &
  return 0
}
flag_since() { local t; t="$(awk '{print $1; exit}' "$1" 2>/dev/null || true)"; [[ "$t" =~ ^[0-9]{1,12}$ ]] && [ "$t" -ge "$2" ]; }   # <표시 파일> <때>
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
  # 최근 5판의 FPS: 잰 분만큼 무게를 둔 평균, 판마다 가장 낮은 1초의 평균, 판 수
  tail -n 5 "$FPS_HISTORY" 2>/dev/null | LC_ALL=C awk '$2 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ && $4 > 0 { g++; m += $4; s += $2 * $4; l += $3 }
    END { if (g) printf "fps_avg=%.0f\nfps_low=%.0f\nfps_games=%d\n", s / m, l / g, g; else print "fps_games=0" }' || true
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
# 지금 Windows 환경(C:)에 있는 게임과 공식 실행기 파일: 기록된 경로와 달라도 보이게 (이슈 #11)
exes_on_disk() {
  local out
  [ -d "$DRIVE_C" ] || { echo "no Windows environment (drive_c missing)"; return 0; }
  out="$(find "$DRIVE_C" -maxdepth 8 -type f \( -iname 'SilverPalaceClient*.exe' -o -iname 'Launcher.exe' -o -iname 'SilverPalaceLauncher*.exe' \) \
          -not -path '*/windows/*' 2>/dev/null | sed "s|^$DRIVE_C/|C:/|" | head -6 | tr '\n' ';' || true)"
  printf '%s' "${out:-none found under C:}"
  if [ -d "$DRIVE_C/Program Files/SilverPalaceLauncherGlobal" ]; then
    echo " (Program Files/SilverPalaceLauncherGlobal: $(( $(kb_of "$DRIVE_C/Program Files/SilverPalaceLauncherGlobal") / 1048576 )) GB)"
  else echo " (no Program Files/SilverPalaceLauncherGlobal folder)"; fi
}
report_tail() { # <제목> <파일> [줄 수]
  [ -n "$2" ] && [ -f "$2" ] || return 0
  printf '\n### %s (%s)\n```\n' "$1" "$(basename "$2")"
  tail -n "${3:-40}" "$2" | tr -d '\r' | LC_ALL=C cut -c1-400
  printf '```\n'
}
newest() { ls -t "$@" 2>/dev/null | head -1 || true; }
# 보고서 맨 앞에 넣는 짧은 요약. 앱이 GitHub 주소에 넣을 때 긴 보고서는 뒤가 잘려서 (주소 길이 제한), 원인을 찾는 데 가장
# 쓸모 있는 것만 몇 줄씩 먼저 적어요: 메모리 지킴이 기록(하루 안의 것), 그래픽 점검의 ZERO 줄, 진단 기록에서 가장 많이
# 되풀이된 줄, 게임 로그와 DXMT 로그의 끝. 전체는 아래 절들에 그대로 있어요.
report_short() { # <메모리 보고서 파일> <그 시각 epoch> <그래픽 점검 파일> <진단 기록 요약> <게임 로그> <DXMT 로그>
  local mq="$1" t="${2:-0}" gfx="$3" dg="$4" gl="$5" dl="$6"
  echo; echo "### Short view (a long report is cut in the GitHub link; everything is repeated in full below)"
  echo '```'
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
  if [ -n "$gl" ] && [ -f "$gl" ]; then echo "Game log, last lines:"; tail -n 6 "$gl" | tr -d '\r' | LC_ALL=C cut -c1-170; fi
  if [ -n "$dl" ] && [ -f "$dl" ]; then echo "DXMT log, last lines:"; tail -n 4 "$dl" | tr -d '\r' | LC_ALL=C cut -c1-170; fi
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
cmd_report() { # [--app <런처 앱>]  logs/report-*.txt를 만들고 report=<경로>를 찍어요
  local app="" f ver gv="" hung="" aq="" mq="" mqt="" mqe=0 sl="" gfx="" ll="" gl="" dl="" dg="" dlog="" gc="" gct=""
  [ "${1:-}" = --app ] && app="${2:-}"
  mkdir -p "$LOG_DIR"; f="$LOG_DIR/report-$(date +%Y%m%d-%H%M%S).txt"
  ver="?"; [ -n "$app" ] && ver="$(plist_get "$app" CFBundleShortVersionString)"
  gv="$(game_version)"
  [ -f "$HUNG_FLAG" ] && hung="$(cut -d' ' -f2- "$HUNG_FLAG")"
  if [ -f "$MEMQUIT_FLAG" ]; then
    read -r mqe _ mq < "$MEMQUIT_FLAG" || true; mqt="$(date -r "$mqe" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"
    [[ "$mqe" =~ ^[0-9]+$ ]] || mqe=0
  fi
  # 그래픽 점검: 게임이 꺼져 있고 Wine이 준비돼 있으면 지금 한 번 돌려요 (몇 초, 길어야 40초). 아니면 가장 최근 것을 써요.
  # 같은 엔진과 런타임으로 하루 안에 돌린 결과가 있으면 그걸 써요.
  gfx="$(newest "$LOG_DIR"/gfx-probe-*.txt)"
  if ! game_up && [ -x "$WINE_DIR/bin/wine" ] && [ -d "$DRIVE_C" ] && gfx_probe_exe >/dev/null; then
    if [ -z "$gfx" ] || [ -n "$(find "$gfx" -mmin +1440 2>/dev/null)" ] ||
       ! head -n 1 "$gfx" | grep -F "engine=$(engine_current) runtime=$(runtime_active) " >/dev/null; then
      ( cmd_gfx_probe ) >/dev/null 2>&1 || true
    fi
  fi
  gfx="$(newest "$LOG_DIR"/gfx-probe-*.txt)"; ll="$(newest "$LOG_DIR"/launcher-*.log)"
  gl="$(game_log)"; dl="$(newest "$LOG_DIR"/SilverPalaceClient*_d3d11.log)"
  dlog="$(diag_log_pick)"; [ -n "$dlog" ] || dlog="$ll"
  dg="$(wine_log_digest "$dlog" 60 2>/dev/null || true)"
  if [ -f "$GPUCRASH_FLAG" ]; then read -r gct _ _ gc < "$GPUCRASH_FLAG" || true; gct="$(date -r "$gct" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"; fi
  [ -f "$AUTOQUIT_FLAG" ] && aq="$(date -r "$(cat "$AUTOQUIT_FLAG")" '+%Y-%m-%d %H:%M' 2>/dev/null || true)"
  {
    # 무슨 일이 있었는지, 다시 생기게 하는 법, 언제는 앱의 문제 보고 창이 GitHub 이슈 양식(.github/ISSUE_TEMPLATE/bug_report.yml)
    # 칸으로 따로 물어요. 이 파일은 그 양식의 'Launcher report' 칸에 들어가요.
    echo "### Environment"
    echo "- Launcher: v${ver:-?}"
    echo "- macOS: $(sw_vers -productVersion 2>/dev/null || echo '?') ($(sw_vers -buildVersion 2>/dev/null || echo '?'))"
    echo "- Mac: $(sysctl -n hw.model 2>/dev/null || echo '?'), $(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo '?'), $(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 )) GB"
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
    echo "- Default browser (game login opens there): ${SILVER_BROWSER:-unknown}"
    echo
    echo "### State"
    echo "- Game running: $(game_up && echo yes || echo no), official launcher running: $(launcher_up && echo yes || echo no)"
    echo "- Hang detected: $(if [ -n "$hung" ]; then echo "yes, see $(basename "$hung")"; else echo no; fi)"
    echo "- GPU stall now (macOS ignores the game's GPU work, screen frozen): $([ -f "$GPUSTALL_FLAG" ] && game_up && echo "yes, since $(date -r "$(cat "$GPUSTALL_FLAG")" '+%H:%M:%S' 2>/dev/null || echo '?')" || echo no)"
    if [ -s "$GPU_LIVE" ]; then echo "- macOS GPU errors of the last game: $(LC_ALL=C grep -aoE 'kIOGPUCommandBufferCallbackError[A-Za-z]+' "$GPU_LIVE" | sort | uniq -c | awk '{printf "%s%s x%s", (NR > 1 ? ", " : ""), $2, $1}')"; fi
    echo "- Windows environment: $(if prefix_making; then echo "being made right now"; elif prefix_ok; then echo ok; elif [ -d "$DRIVE_C" ]; then echo "HALF MADE, $(prefix_facts)"; else echo "not made"; fi)"
    echo "- Free disk space (data folder): $(free_bytes "$APP_HOME" | awk '{ printf "%.1f GB", $1 / 1e9; f = 1 } END { if (!f) printf "?" }')"
    echo "- Last auto quit: ${aq:-never}"
    echo "- GPU hang crash (Unreal GPUCrash/Hang): $(if [ -n "$gc" ]; then echo "last at ${gct:-?}, see $(basename "$gc")"; else echo never; fi)"
    echo "- Memory guard: $(if [ -n "$mq" ]; then echo "last quit a game with no window at ${mqt:-?}, see $(basename "$mq")"; else echo "never quit a game"; fi)"
    echo "- Memory now: $(cmd_memory --short | grep -E '^(guard|mac_mb|pressure|wine_procs|wine_mb|game_mb)=' | tr '\n' ' ')"
    echo "- Download: $(cmd_download_status 2>/dev/null | awk -F= '$1=="state" || $1=="gb" || $1=="last_result" {printf "%s=%s ", $1, $2}')"
    perf_report
    report_short "$mq" "$mqe" "$gfx" "$dg" "$gl" "$dl"
    report_tail "Setup history (making the Windows environment)" "$SETUP_LOG" 60
    report_tail "Hang report" "$hung" 30
    report_tail "GPU hang report" "$gc" 100
    report_tail "Memory guard report" "$mq" 120
    if [ -s "$MEM_SERIES" ]; then report_tail "Memory before the game window, last game start (time, all Wine MB, game MB, processes, pressure, game CPU time, game threads)" "$MEM_SERIES" 30; fi
    report_tail "Performance per minute, last game (minutes since start, time, phase 0 no window yet / 1 first $PERF_EARLY min / 2 after, game in front, game MB, CPU %, FPS avg, lowest second, GPU ms)" "$PERF_SERIES" 70
    report_tail "Game and official launcher search history" "$EXES_HISTORY" 15
    report_tail "Game restarts (after an update)" "$PLAY_RESTARTS" 10
    report_tail "macOS Game Mode, set by the launcher" "$GM_LOG" 10
    report_tail "Launcher play log" "$(newest "$LOG_DIR"/play-*.log)" 30
    if [ -z "$dg" ] || [ "$dlog" != "$ll" ]; then report_tail "Official launcher log" "$ll" 20; fi   # 진단 기록이면 아래 요약이 대신해요
    # 실버 와인이 스스로 남기는 줄 (silver-dxmt-vram: 그래픽 메모리 값, silver-tzpoll: …). 게임은 공식 실행기의 자식이라
    # 이 줄들은 실행기 로그에 찍혀요. 로그 끝에 없을 수 있어서 따로 뽑아요 (같은 줄은 한 번만, 12줄까지).
    sl="$(grep -aE 'silver-[a-z-]+:' "$dlog" 2>/dev/null | tr -d '\r' | LC_ALL=C cut -c1-300 | awk '!seen[$0]++ && ++n <= 12' || true)"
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
      printf '\n### Diagnostic log, first lines\n```\n'; head -n 40 "$dlog" | tr -d '\r' | LC_ALL=C cut -c1-220; printf '```\n'
    fi
    report_tail "DXMT log" "$dl" 30
    report_tail "DXMT DXGI log" "$(newest "$LOG_DIR"/SilverPalaceClient*_dxgi.log)" 20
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
    crashes) ue_crash_globs; ls -d "$DRIVE_C"/users/*/AppData/Local/CrashDumps/* 2>/dev/null ;;
    update) [ -d "$UPDATE_DIR" ] && echo "$UPDATE_DIR" ;;
  esac
  return 0
}
# ---------- 계정 전환 (실험, 설정 accounts, 기본 꺼짐) ----------
# 게임 안 로그인(HeSDK)이 기억해 둔 상태는 게임 폴더의 SilverPalace/Saved/HeSDKGlobal/(Data/HeSDK, HeSDK.crc, .kv_mk.bin 등)과
# 레지스트리 HKCU·HKLM\Software\HESDK(GameUserID_SG, GameRoleId_SG)에 있어요 (맥 2026-12-19). 이걸 통째로 떠 두고 바꿔 끼워요.
# .kv_mk.bin은 Wine의 CryptProtectData로 잠겨 있고 그 열쇠에 Windows 사용자 이름이 섞여요 (Wine crypt32 load_encryption_key):
# 사용자 이름이 다른 Wine(x86 crossover / arm64 맥 사용자 이름)에서 뜬 스냅샷은 열리지 않아서 바꾸지 않아요.
# 스냅샷은 로그인 정보라 이 맥에만 두고(700/600), 문제 보고·로그·내보내기 어디에도 넣지 않아요. 번역 파일(i18n)은 빼요.
ACCOUNTS_DIR="$APP_HOME/accounts"
HESDK_KEYS='HKCU\Software\HESDK HKLM\Software\HESDK'
hesdk_dir() { echo "$(saved_dir)/HeSDKGlobal"; }
win_user() { w cmd /c 'echo %USERNAME%' 2>/dev/null | tr -d '\r' | awk 'NF {l = $0} END {print l}'; }
account_meta() { awk -F= -v k="$2" '$1==k {sub(/^[^=]*=/, ""); print; exit}' "$1/meta" 2>/dev/null; }
account_guard() {
  [ "$(setting accounts)" = 1 ] || die "계정 전환은 설정 > 실험에서 켜야 써요."
  need_prefix
  game_up && die "게임을 끈 뒤에 해 주세요."
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 해 주세요."
}
account_snapshot() { # <폴더> <이름>  지금 로그인 상태를 떠요
  local dst="$1" d k i=0
  d="$(hesdk_dir)"; [ -d "$d/Data" ] || die "저장된 로그인 정보가 없어요. 게임에서 한 번 로그인한 뒤에 저장해 주세요."
  rm -rf "$dst.part"; mkdir -p "$dst.part/hesdk"; chmod 700 "$dst.part"
  ( cd "$d" && for k in * .[!.]*; do [ -e "$k" ] || continue; [ "$k" = i18n ] && continue; cp -Rp "$k" "$dst.part/hesdk/" || exit 1; done ) \
    || { rm -rf "$dst.part"; die "로그인 정보를 복사하지 못했어요."; }
  # 키가 있는데 못 떴으면 멈춰요. 키가 아예 없으면 meta에 적어 둬요 (바꿀 때 그 키를 지우기만 해요)
  : > "$dst.part/meta"
  for k in $HESDK_KEYS; do
    i=$((i + 1))
    if ! w reg export "$k" "$(winpath "$dst.part/reg$i.reg")" /y >/dev/null 2>&1 || [ ! -s "$dst.part/reg$i.reg" ]; then
      rm -f "$dst.part/reg$i.reg"
      if w reg query "$k" >/dev/null 2>&1; then rm -rf "$dst.part"; die "로그인 정보를 복사하지 못했어요."; fi
      echo "reg$i=absent" >> "$dst.part/meta"
    fi
  done
  printf 'name=%s\nsaved=%s\nwinuser=%s\nflavor=%s\nwine=%s\n' "$2" "$(date '+%Y-%m-%d %H:%M')" "$(win_user)" "$(setting runtime_flavor)" "$(runtime_active)" >> "$dst.part/meta"
  chmod -R go-rwx "$dst.part"
  rm -rf "$dst"; mv "$dst.part" "$dst"
}
cmd_account() { # list | save <이름> | use <id> | delete <id>
  local id dir d f k i name u
  case "${1:-list}" in
    list)
      for dir in "$ACCOUNTS_DIR"/*/; do
        [ -f "$dir/meta" ] || continue; dir="${dir%/}"
        echo "account=$(basename "$dir")|$(account_meta "$dir" name)|$(account_meta "$dir" saved)"
      done
      return 0 ;;
    save)
      name="$(printf '%s' "${2:-}" | tr -d '\n\r|' | cut -c1-40)"; [ -n "$name" ] || die "계정 이름을 넣어 주세요."
      account_guard
      mkdir -p "$ACCOUNTS_DIR"; chmod 700 "$ACCOUNTS_DIR"
      id="$(date +%Y%m%d-%H%M%S)"
      account_snapshot "$ACCOUNTS_DIR/$id" "$name"
      wserver -w 2>/dev/null || true
      echo "account_saved=$id" ;;
    use)
      id="${2:-}"; case "$id" in ""|*/*|.*) die "계정 이름이 올바르지 않아요: %s" "$id" ;; esac
      dir="$ACCOUNTS_DIR/$id"; [ -f "$dir/meta" ] || die "그런 계정 스냅샷이 없어요: %s" "$id"
      account_guard
      u="$(win_user)"
      { [ "$(account_meta "$dir" winuser)" = "$u" ] && [ "$(account_meta "$dir" flavor)" = "$(setting runtime_flavor)" ]; } || die "이 계정은 다른 Wine(Windows 사용자 %s)에서 저장해서 여기서는 쓸 수 없어요. 게임에서 다시 로그인한 뒤 새로 저장해 주세요." "$(account_meta "$dir" winuser), $(account_meta "$dir" flavor)"
      # Wine 판이 바뀌었으면 알리기만 해요 (로그인 열쇠는 Windows 사용자 이름에 묶여서, 판만 달라도 보통은 열려요)
      f="$(account_meta "$dir" wine)"
      [ -z "$f" ] || [ "$f" = "$(runtime_active)" ] || warn "이 계정은 다른 Wine 판(%s)에서 저장했어요. 바꾼 뒤 로그인을 다시 하라고 하면 다시 로그인하고 새로 저장해 주세요." "$f"
      # 스냅샷이 온전한지 먼저 봐요 (레지스트리 파일이 있거나, 저장할 때 키가 없었다고 적혀 있어야 해요)
      i=0; for k in $HESDK_KEYS; do
        i=$((i + 1))
        [ -s "$dir/reg$i.reg" ] || [ "$(account_meta "$dir" "reg$i")" = absent ] || die "그런 계정 스냅샷이 없어요: %s" "$id"
      done
      # 바꾸기 전 상태를 ‘직전 상태’로 떠 둬요 (잘못 바꿨으면 그걸로 되돌려요)
      # ‘직전 상태’로 되돌릴 때도 지금 로그인을 잃지 않게 옆에 떠 뒀다가, 바꾸기가 끝나면 그게 새 ‘직전 상태’가 돼요
      local prev_new=""
      if [ -d "$(hesdk_dir)/Data" ]; then
        if [ "$id" = previous ]; then prev_new="$ACCOUNTS_DIR/.previous-new"; rm -rf "$prev_new"; account_snapshot "$prev_new" "previous"
        else account_snapshot "$ACCOUNTS_DIR/previous" "previous"; fi
      fi
      # 스냅샷 파일을 옆 폴더에 먼저 다 복사한 뒤에, 지금 로그인 파일(번역 파일 i18n 빼고)을 비우고 옮겨 넣어요.
      # 복사가 중간에 실패해도 지금 로그인은 그대로고, 스냅샷에 없는 파일이 남아 두 계정이 섞이지도 않아요.
      d="$(hesdk_dir)"; mkdir -p "$d"
      f="$(mktemp -d "$(dirname "$d")/.hesdk-swap.XXXXXX")"
      cp -Rp "$dir/hesdk/." "$f/" || { rm -rf "$f"; die "로그인 정보를 넣지 못했어요."; }
      ( cd "$d" && for k in * .[!.]*; do [ -e "$k" ] || continue; [ "$k" = i18n ] && continue; rm -rf "${d:?}/$k"; done ) || { rm -rf "$f"; die "로그인 정보를 넣지 못했어요."; }
      ( cd "$f" && for k in * .[!.]*; do [ -e "$k" ] || continue; mv "$k" "$d/" || exit 1; done ) || die "로그인 정보를 넣지 못했어요."
      rm -rf "$f"
      # 레지스트리도 키를 지운 뒤 넣어요 (스냅샷에 없는 값, 예: 캐릭터가 없던 계정의 GameRoleId_SG가 남지 않게)
      i=0
      for k in $HESDK_KEYS; do
        i=$((i + 1)); f="$dir/reg$i.reg"
        w reg delete "$k" /f >/dev/null 2>&1 || true
        if [ -f "$f" ]; then w reg import "$(winpath "$f")" >/dev/null 2>&1 || warn "레지스트리 값을 넣지 못했어요: %s" "$(basename "$f")"; fi
      done
      wserver -w 2>/dev/null || true
      if [ -n "$prev_new" ] && [ -f "$prev_new/meta" ]; then rm -rf "$ACCOUNTS_DIR/previous"; mv "$prev_new" "$ACCOUNTS_DIR/previous"; fi
      echo "account_used=$id" ;;
    delete)
      id="${2:-}"; case "$id" in ""|*/*|.*) die "계정 이름이 올바르지 않아요: %s" "$id" ;; esac
      [ -d "$ACCOUNTS_DIR/$id" ] && rm -rf "${ACCOUNTS_DIR:?}/$id"
      echo "account_deleted=$id" ;;
    *) die "account 뒤에 list, save, use, delete 가운데 하나를 주세요." ;;
  esac
}
# ---------- 셰이더 캐시 ----------
# 그래픽 엔진이 게임 셰이더를 번역해 둔 캐시는 프리픽스 밖, macOS 사용자 캐시 폴더(getconf DARWIN_USER_CACHE_DIR)에 있어요
# (맥 2026-12-19): d3dm/<게임 exe>/shaders.cache/MTLGPUFamilyApple*/ (D3DMetal, 약 700MB), dxmt/<게임 exe>/ (DXMT),
# app.mach9/dxmt/<게임 exe>/ (arm64 Wine의 DXMT). 같은 폴더에 다른 앱 캐시도 있어서 게임 exe 폴더만 정확히 골라요.
# Apple Metal 드라이버 캐시(<번들 id>.<exe>/com.apple.metal)는 macOS 업데이트마다 새로 만들어져서 담지 않아요.
# 캐시는 GPU 세대와 D3DMetal/DXMT 판에 묶여 있어서, 다른 맥이나 다른 판의 캐시는 엔진이 알아서 버리고 새로 만들어요.
SHADER_EXE="SilverPalaceClient-Win64-Shipping.exe"
SHADER_RELS="d3dm/$SHADER_EXE dxmt/$SHADER_EXE app.mach9/dxmt/$SHADER_EXE"
SHADER_BK_DIR="$APP_HOME/shader-backups"
SHADER_BK_KEEP=2
# 묶음 안에 적어 두는 정보 (맨 위 silver-shaders.txt): 칩, macOS, 게임, Wine 판. 다른 칩의 캐시를 넣으면 알려요.
mac_chip() { sysctl -n machdep.cpu.brand_string 2>/dev/null | sed 's/^Apple //' || echo unknown; }
shader_tag() { local g c; g="$(game_version)"; c="$(mac_chip | tr -cd 'A-Za-z0-9')"; echo "v${g:-unknown}_${c:-mac}" | tr -c 'A-Za-z0-9._\n-' '_'; }
shader_cache_root() { getconf DARWIN_USER_CACHE_DIR 2>/dev/null | sed 's:/*$::'; }
shader_rels_present() { local c r; c="$(shader_cache_root)"; for r in $SHADER_RELS; do [ -d "$c/$r" ] && echo "$r"; done; return 0; }
# 가져올 묶음 검사: 위 세 폴더 아래의 보통 파일과 폴더만 (절대 경로, .., 링크, 장치 파일이 있으면 거절해요)
shader_archive_ok() { # <tar.gz>
  local e r ok
  tar -tzf "$1" >/dev/null 2>&1 || return 1
  tar -tvzf "$1" 2>/dev/null | awk '{ t = substr($1, 1, 1); if (t != "-" && t != "d") bad = 1 } END { exit bad }' || return 1
  while IFS= read -r e; do
    e="${e#./}"; [ -n "$e" ] || continue
    case "$e" in /*|*..*) return 1 ;; esac
    ok=0; for r in $SHADER_RELS; do case "$e" in "$r"|"$r"/*) ok=1 ;; esac; done
    case "$e" in d3dm|d3dm/|dxmt|dxmt/|app.mach9|app.mach9/|app.mach9/dxmt|app.mach9/dxmt/|silver-shaders.txt) ok=1 ;; esac
    [ "$ok" = 1 ] || return 1
  done < <(tar -tzf "$1" 2>/dev/null)
  return 0
}
cmd_shader_cache() { # info | backup [--to <파일>] | restore [<파일>] | import <파일> | clear
  local c f rels r tmp n
  c="$(shader_cache_root)"; [ -n "$c" ] && [ -d "$c" ] || die "macOS 캐시 폴더를 찾지 못했어요."
  case "${1:-info}" in
    info)
      for r in $SHADER_RELS; do [ -d "$c/$r" ] && echo "shader_cache=${r%%/*}|$(( $(kb_of "$c/$r") * 1024 ))"; done
      [ ! -d "$KK_CACHE" ] || echo "shader_cache=kosmickrisp|$(( $(kb_of "$KK_CACHE") * 1024 ))"
      f="$(ls -1t "$SHADER_BK_DIR"/*.tar.gz 2>/dev/null | head -1 || true)"
      [ -z "$f" ] || echo "shader_backup=$(basename "$f")|$(wc -c < "$f" | tr -d ' ')"
      echo "shader_tag=$(shader_tag)"
      return 0 ;;
    backup)
      game_up && die "게임을 끈 뒤에 해 주세요. 게임이 캐시 파일을 쓰는 중이에요."
      rels="$(shader_rels_present)"; [ -n "$rels" ] || die "아직 셰이더 캐시가 없어요. 게임을 한 번 해 본 뒤에 백업해 주세요."
      if [ "${2:-}" = --to ]; then f="${3:?저장할 파일}"; else mkdir -p "$SHADER_BK_DIR"; f="$SHADER_BK_DIR/shaders-$(date +%Y%m%d-%H%M%S).tar.gz"; fi
      say "셰이더 캐시 묶는 중"
      tmp="$(mktemp -d)"
      printf 'chip=%s\nmacos=%s\ngame=%s\nwine=%s\nengine=%s\n' "$(mac_chip)" "$(sw_vers -productVersion 2>/dev/null || echo ?)" \
        "$(game_version)" "$(runtime_active)" "$(engine_current 2>/dev/null || echo ?)" > "$tmp/silver-shaders.txt"
      # shellcheck disable=SC2086
      ( cd "$c" && COPYFILE_DISABLE=1 tar -czf "$f.part" -C "$tmp" silver-shaders.txt -C "$c" $rels ) || { rm -rf "$f.part" "$tmp"; die "셰이더 캐시를 묶지 못했어요."; }
      rm -rf "$tmp"
      mv "$f.part" "$f"
      if [ "${2:-}" != --to ]; then
        ls -1t "$SHADER_BK_DIR"/*.tar.gz 2>/dev/null | tail -n +$((SHADER_BK_KEEP + 1)) | while IFS= read -r r; do rm -f "$r"; done
      fi
      echo "shader_saved=$f" ;;
    restore|import)
      game_up && die "게임을 끈 뒤에 해 주세요. 게임이 캐시 파일을 쓰는 중이에요."
      f="${2:-}"
      [ -n "$f" ] || f="$(ls -1t "$SHADER_BK_DIR"/*.tar.gz 2>/dev/null | head -1 || true)"
      [ -n "$f" ] && [ -f "$f" ] || die "되돌릴 셰이더 캐시 백업이 없어요."
      shader_archive_ok "$f" || die "셰이더 캐시 묶음이 아니에요 (이 런처가 만든 파일만 가져올 수 있어요)."
      say "셰이더 캐시 넣는 중"
      tmp="$(mktemp -d "$c/.silver-shaders.XXXXXX")"
      tar -xzf "$f" -C "$tmp" || { rm -rf "$tmp"; die "셰이더 캐시를 풀지 못했어요."; }
      if [ -f "$tmp/silver-shaders.txt" ]; then
        n="$(awk -F= '$1=="chip" {sub(/^[^=]*=/, ""); print; exit}' "$tmp/silver-shaders.txt")"
        [ -z "$n" ] || [ "$n" = "$(mac_chip)" ] || warn "다른 칩(%s)에서 만든 캐시예요. 그래픽 엔진이 쓰지 못하면 버리고 새로 만들어요." "$n"
      fi
      n=0
      for r in $SHADER_RELS; do
        [ -d "$tmp/$r" ] || continue
        mkdir -p "$(dirname "$c/$r")"; rm -rf "${c:?}/$r"; mv "$tmp/$r" "$c/$r"; n=$((n + 1))
      done
      rm -rf "$tmp"
      [ "$n" -gt 0 ] || die "묶음 안에 게임 셰이더 캐시가 없어요."
      echo "shader_restored=$n" ;;
    clear)   # 지금 캐시를 다 지워요 (런처 안 백업은 그대로). 다음 게임시작부터 다시 만들어져요
      game_up && die "게임을 끈 뒤에 해 주세요. 게임이 캐시 파일을 쓰는 중이에요."
      for r in $SHADER_RELS; do rm -rf "${c:?}/$r"; done
      rm -rf "$KK_CACHE" "$KK_CACHE.old"
      echo "shader_cleared=1" ;;
    *) die "shader-cache 뒤에 info, backup, restore, import, clear 가운데 하나를 주세요." ;;
  esac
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
      "$KEEPER_PID" "$SHOW_FLAG" "$LAUNCHER_STALE" "$WARM_FLAG" "$PAUSED_FLAG" "$APP_HOME"/.runtime-new.* "$APP_HOME/.runtime-old" \
      "$APP_HOME/accounts" "$APP_HOME/low-spec.saved" "$APP_HOME/low-spec.fsrmark" "$APP_HOME/shader-backups"   # 저장한 로그인은 게임과 같이 남기지 않아요
    note "게임과 공식 실행기는 여기에 남겨 뒀어요: %s" "$PREFIX"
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
  # arm64 시험판 Wine은 wine.app/Contents/SharedSupport/wine/ 아래에 있어요 (맥 2026-12-19)
  pgrep -f "($a|$b)/(wine\.app/Contents/SharedSupport/wine/)?(lib/wine/\.\./\.\./)?bin/wineserver" >/dev/null 2>&1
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
    [ -L "$APP_HOME" ] || { note "이미 이 맥 안에 있어요."; echo "moved=$APP_HOME"; return 0; }
    target="$APP_HOME"; parent="$(dirname "$APP_HOME")"; tmp="$APP_HOME.moving"
  else
    [ -d "$dest" ] || die "폴더가 없어요: %s" "$dest"
    dest="$(cd "$dest" && pwd -P)"
    target="$dest/Silver Palace Launcher"; parent="$dest"; tmp="$target.moving"
    [ "$target" != "$real" ] || { note "이미 그곳에 있어요."; echo "moved=$target"; return 0; }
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
#   check-update --app <런처 .app>               update=<새 버전|none|unknown>, 작은 패치면 update_quiet=1 (앱이 알리지 않고 바꿔요)
#   update-cancel                                바꾸기를 기다리는 중이면 그만둬요 (받아 둔 새 런처는 그대로 둬요)
#   self-update --app <런처 .app> [--wait-pid <pid>] [--prepare | --background | --on-quit]
# zip은 GitHub가 계산한 sha256(digest)으로 확인하고, 번들 ID·버전·코드 서명을 본 뒤에 바꿔요.
# --wait-pid가 있으면 런처가 꺼질 때까지 기다렸다가 바꾸고 다시 열어요. 결과는 update-result로 읽어요.
#   --prepare     받아서 검사만 해 두고(update/ready에 버전) update-prepared=<버전>을 찍어요. 게임 중에도 돼요.
#   --background  바꾼 뒤 창 없이 다시 열어요 (메뉴 막대에만 있던 런처). 받아 둔 게 있으면 다시 받지 않아요.
#   --on-quit     네트워크 없이 받아 둔 새 런처로만, 런처가 꺼진 뒤에 바꾸고 다시 열지 않아요 (앱을 끌 때).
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
# 작은 패치인가요? 버전 규칙: 끝자리만 오르면(0.4.5 -> 0.4.6) 조용히, 가운데나 앞자리가 오르면(0.5.0) 알려요.
# 네 자리 베타 버전(0.4.5.10)은 여기에 안 들어가요 (테스터에게는 늘 알려요).
version_quiet() { # <지금 버전> <새 버전>
  local re='^([0-9]+\.[0-9]+)\.[0-9]+$' base
  [[ "$1" =~ $re ]] || return 1; base="${BASH_REMATCH[1]}"
  [[ "$2" =~ $re ]] && [ "${BASH_REMATCH[1]}" = "$base" ] && version_newer "$2" "$1"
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
  if version_quiet "$cur" "$ver"; then echo "update_quiet=1"; fi
}
write_update_finisher() { # <작업 폴더>
  cat > "$1/finish.sh" <<'FINISH'
#!/bin/bash
# 런처가 꺼지길 기다렸다가 같은 폴더 안에서 이름만 바꿔 갈아 끼워요. 실패하면 원래 앱으로 되돌려요.
#   kind=update: 받은 새 런처로 바꾸고, 지금 런처는 <prev>에 남겨 둬요 (되돌리기용)
#   kind=back:   <prev>에 남겨 둔 이전 런처로 되돌려요 (지금 런처는 지워요)
# relaunch: 0 다시 열지 않아요, 1 다시 열어요, 2 창 없이 뒤에서 다시 열어요
dir="$1" app="$2" ver="$3" pid="$4" relaunch="$5" kind="${6:-update}" prev="${7:-}" from="${8:-}"
parent="$(dirname "$app")"
if [ "$kind" = back ]; then new="$prev/Silver Palace Launcher.app"; else new="$dir/new/Silver Palace Launcher.app"; fi
stage_new="$parent/.Silver Palace Launcher.update-new.app" stage_old="$parent/.Silver Palace Launcher.update-old.app"
result() { printf '%s\n' "$*" > "$dir/result"; echo "$*"; }
move_app() { for _ in $(seq 10); do mv "$app" "$stage_old" 2>/dev/null && return 0; sleep 0.3; done; return 1; }   # 막 켰던 앱은 잠깐 못 옮길 수 있어요
undo_new() { if [ "$kind" = back ]; then mv "$stage_new" "$new" 2>/dev/null || rm -rf "$stage_new"; else rm -rf "$stage_new"; fi; }
trap '' HUP INT TERM   # 앱을 끄고 바로 로그아웃해도 이름을 바꾸는 사이에 끊겨서 앱이 없어지지 않게
if [ -n "$pid" ]; then
  for _ in $(seq 1 600); do kill -0 "$pid" 2>/dev/null || break; [ -f "$dir/cancel" ] && exit 0; sleep 0.1; done
  # 그만두라고 했거나, 기다리는 사이에 사람이 런처를 다시 열었으면 켜진 앱 밑에서 바꾸지 않아요. 받아 둔 건 다음에 써요.
  [ -f "$dir/cancel" ] && exit 0
  if ! kill -0 "$pid" 2>/dev/null && ps -axo comm= | grep -F "$app/Contents/MacOS/" >/dev/null; then exit 0; fi
fi
# 바꾸는 쪽이 둘이면(업데이트를 누르고 바로 끈 때) 하나만 해요. 서로의 임시 앱을 지우면 앱이 없어질 수 있어요.
lock="$dir/swap.lock"
[ -n "$(find "$lock" -maxdepth 0 -mmin +2 2>/dev/null)" ] && rmdir "$lock" 2>/dev/null   # 지난번에 끊겨서 남은 것
for _ in $(seq 1 50); do mkdir "$lock" 2>/dev/null && { trap 'rmdir "$lock" 2>/dev/null' EXIT; break; }; sleep 0.1; done
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null)" = "$ver" ] && exit 0   # 다른 쪽이 이미 바꿨어요
rm -rf "$stage_new" "$stage_old" 2>/dev/null
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  result "fail 런처가 꺼지지 않아서 업데이트를 그만뒀어요."; relaunch=0
elif ! mv "$new" "$stage_new" 2>/dev/null; then
  rm -rf "$stage_new"; result "fail 새 런처를 런처 폴더에 넣지 못했어요."
elif ! move_app; then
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
[ "$relaunch" = 2 ] && open -g -j "$app" --args --silver-background
exit 0
FINISH
}
update_args() { # self-update/self-rollback의 --app, --wait-pid를 읽고 확인해서 UA_APP, UA_PID에 둬요
  UA_APP="" UA_PID="" UA_MODE=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --app) UA_APP="${2:-}"; shift 2 ;;
      --wait-pid) UA_PID="${2:-}"; shift 2 ;;
      --prepare|--background|--on-quit) UA_MODE="${1#--}"; shift ;;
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
  # 새로 깐 앱을 처음 켜면 macOS가 잠깐(맥에서 0.25초) 그 앱에 못 쓰게 해서, 바로 포기하지 않고 3초까지 기다려 봐요
  local i; for i in $(seq 15); do [ -w "$UA_APP" ] && break; sleep 0.2; done
  [ -w "$(dirname "$UA_APP")" ] && [ -w "$UA_APP" ] || die "런처가 있는 폴더에 쓸 수 없어요. 릴리스 페이지에서 직접 받아 주세요."
  [ "$UA_MODE" = prepare ] && return 0   # 받아 두기만 할 때는 게임이 켜져 있어도 돼요
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 업데이트해 주세요."
  return 0
}
update_prepared() { # <버전>: 받아서 검사해 둔 새 런처(update/new)가 그 버전이고 서명이 멀쩡하면 참
  local new="$UPDATE_DIR/new/Silver Palace Launcher.app"
  [ -n "$1" ] && [ "$(cat "$UPDATE_DIR/ready" 2>/dev/null)" = "$1" ] && [ -f "$new/Contents/Info.plist" ] &&
    [ "$(plist_get "$new" CFBundleIdentifier)" = "$LAUNCHER_ID" ] && [ "$(plist_get "$new" CFBundleShortVersionString)" = "$1" ] &&
    codesign --verify --deep --strict "$new" 2>/dev/null
}
update_fetch() { # <버전> <sha256> <주소> <지금 버전>: 새 런처를 받아 검사해서 update/new에 두고 update/ready에 버전을 적어요
  local ver="$1" sha="$2" url="$3" cur="$4" got new zip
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
  echo "$ver" > "$UPDATE_DIR/ready"
}
cmd_self_update() { # --app <앱> [--wait-pid <pid>] [--prepare | --background | --on-quit]
  local cur info ver sha url relaunch=1
  update_args "$@"
  cur="$(plist_get "$UA_APP" CFBundleShortVersionString)"

  if [ "$UA_MODE" = on-quit ]; then
    # 앱이 꺼지는 중이라 네트워크를 타지 않아요. 받아 둔 새 런처가 없으면 조용히 그만둬요.
    ver="$(cat "$UPDATE_DIR/ready" 2>/dev/null || true)"
    version_newer "$ver" "${cur:-0}" && update_prepared "$ver" || return 0
  else
    say "새 런처 찾기"
    info="$(latest_release)" || die "GitHub에서 새 런처를 찾지 못했어요. 잠시 뒤에 다시 해 보세요."
    read -r ver sha url <<< "$info"
    [[ "$ver" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] && [[ "$sha" =~ ^[0-9a-f]{64}$ ]] &&
      [ "$url" = "https://github.com/$UPDATE_REPO/releases/download/v$ver/$UPDATE_ASSET" ] || die "GitHub 릴리스 정보가 예상과 달라요."
    version_newer "$ver" "${cur:-0}" || { note "이미 최신이에요 (v%s)." "$cur"; return 0; }
    # 이미 받아 둔 같은 버전이면 다시 받지 않아요 (--prepare로 미리 받아 둔 것)
    update_prepared "$ver" || update_fetch "$ver" "$sha" "$url" "$cur"
    if [ "$UA_MODE" = prepare ]; then echo "update-prepared=$ver"; return 0; fi
  fi

  rm -f "$UPDATE_DIR/cancel"
  write_update_finisher "$UPDATE_DIR"
  case "$UA_MODE" in background) relaunch=2 ;; on-quit) relaunch=0 ;; esac
  if [ -n "$UA_PID" ]; then
    nohup /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$ver" "$UA_PID" "$relaunch" update "$PREV_DIR" >/dev/null 2>&1 &
    [ "$relaunch" = 1 ] && note "런처를 껐다가 v%s 으로 다시 열어요." "$ver"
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
  [ "$UA_MODE" != prepare ] || wine_idle || die "게임과 공식 실행기를 끈 뒤에 업데이트해 주세요."   # --prepare는 Wine 확인을 건너뛰어서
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
cmd_update_cancel() { [ -d "$UPDATE_DIR" ] || return 0; : > "$UPDATE_DIR/cancel"; }
cmd_update_result() { local f="$UPDATE_DIR/result"; [ -f "$f" ] || return 0; echo "update_result=$(cat "$f")"; rm -f "$f"; }

# 고른 런타임 종류(runtime_flavor)에 맞춰 RUNTIME_* 를 정해요. 저사양이 아직 없거나 arm64를 못 쓰는 맥이면 기본을 써요.
lite_ready() { [ -n "$LITE_TAG" ] && [ -n "$LITE_NAME" ] && [[ "$LITE_SHA256" =~ ^[0-9a-f]{64}$ ]]; }
arm64_ready() {
  local M; M="$(macos_version)"; M="${M%%.*}"
  [[ "$ARM64_SHA256" =~ ^[0-9a-f]{64}$ ]] && [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -ge "$ARM64_MACOS_MIN" ]
}
runtime_select() {
  if [ "$(setting runtime_flavor)" = lite ] && lite_ready; then
    RUNTIME_TAG="$LITE_TAG"; RUNTIME_NAME="$LITE_NAME"; RUNTIME_SHA256="$LITE_SHA256"; RUNTIME_MB="$LITE_MB"
  elif [ "$(setting runtime_flavor)" = arm64 ] && arm64_ready; then
    RUNTIME_TAG="$ARM64_TAG"; RUNTIME_NAME="$ARM64_NAME"; RUNTIME_SHA256="$ARM64_SHA256"; RUNTIME_MB="$ARM64_MB"
  fi
  RUNTIME_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
  return 0
}

main() {
  local c="${1:-status}"; shift || true
  runtime_select
  # 데이터 폴더를 외장 디스크로 옮겨 두고 그 디스크를 뺐으면, 고칠 수 있는 명령 말고는 멈춰요
  if home_missing; then
    case "$c" in
      status|diagnose|home-info|uninstall|check-update|update-result|update-cancel|self-rollback|-h|--help|help) ;;
      *) die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")" ;;
    esac
  fi
  runtime_migrate
  case "$c" in
    setup) cmd_setup ;; install-runtime) cmd_install_runtime "$@" ;; init-prefix) cmd_init_prefix ;;
    gptk-import) cmd_gptk_import "$@" ;; d3dmetal-license) cmd_d3dmetal_license "$@" ;; get-d3dmetal) cmd_get_d3dmetal "$@" ;; engine) cmd_engine "$@" ;;
    install|install-launcher) cmd_install_launcher "$@" ;; get-game) cmd_get_game "$@" ;; get-installer) cmd_get_installer ;; set-exe) cmd_set_exe "$@" ;;
    open-c) cmd_open_c ;; open-game) cmd_open_game ;;
    check-update) cmd_check_update "$@" ;; self-update) cmd_self_update "$@" ;; update-result) cmd_update_result ;; update-cancel) cmd_update_cancel ;;
    self-rollback) cmd_self_rollback "$@" ;; link-game) cmd_link_game "$@" ;; find-exes) need_prefix; EXES_WHY=find-exes find_exes ;;
    preset) cmd_preset "$@" ;; low-spec) cmd_low_spec "$@" ;; config-backup) cmd_config_backup "$@" ;; config-backups) cmd_config_backups ;; config-restore) cmd_config_restore "$@" ;;
    shader-cache) cmd_shader_cache "$@" ;; account) cmd_account "$@" ;;
    probe) cmd_probe "$@" ;; play) cmd_play "$@" ;; stop) cmd_stop ;; repair) cmd_repair ;; status) cmd_status ;; logs) cmd_logs ;;
    download-status) cmd_download_status ;; download-resume) cmd_download_resume ;; game-update) cmd_game_update "$@" ;; launcher-keeper) cmd_launcher_keeper ;;
    launcher-window) cmd_launcher_window "$@" ;; launcher-quit) cmd_launcher_quit "$@" ;;
    launcher-warm) cmd_launcher_warm "$@" ;; launcher-close-soon) cmd_launcher_close_soon ;;
    settings) cmd_settings ;; set) cmd_set "$@" ;; get) setting "${1:?}" ;;
    play-watch) cmd_play_watch ;; playtime) cmd_playtime ;; report) cmd_report "$@" ;; memory) cmd_memory ;; gfx-probe) cmd_gfx_probe ;;
    cleanup) cmd_cleanup "$@" ;; logs-prune) logs_prune ;; diagnose) cmd_diagnose ;; uninstall) cmd_uninstall "$@" ;; home-info) cmd_home_info ;; move-home) cmd_move_home "$@" ;;
    wine-terminal) cmd_wine_terminal ;; winecfg) need_prefix; w winecfg ;;
    -h|--help|help) awk 'NR > 1 && /^#/ {sub(/^# ?/, ""); print; next} NR > 1 {exit}' "$0" ;;
    *) die "모르는 명령이에요: %s (./silverctl.sh help)" "$c" ;;
  esac
}
main "$@"
