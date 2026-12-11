#!/bin/bash
# silverctl: Wine + D3DMetal(또는 DXMT)로 실버 팰리스(PC판)를 Apple Silicon 맥에서 돌리는 런처의 핵심 스크립트.
# 비공식 실험 프로젝트예요. Elementa Games, Epic Games, Apple, CodeWeavers와 관련이 없어요.
#
#   ./silverctl.sh setup                 Wine 런타임 + Windows 환경을 준비해요 (처음 한 번)
#   ./silverctl.sh gptk-import [dmg]     Apple GPTK(Evaluation environment for Windows games)에서 D3DMetal을 가져와요
#   ./silverctl.sh engine [d3dmetal|dxmt]  그래픽 엔진 보기 / 바꾸기 (UE5 DX12 게임은 d3dmetal)
#   ./silverctl.sh wine-list | wine-use <이름> | wine-import <폴더|tar.xz> [이름] | wine-remove <이름>
#                                        Wine 버전 관리 (여러 런타임을 깔아 두고 골라 써요)
#   ./silverctl.sh install [설치파일.exe]  설치 프로그램을 Wine에서 돌려요 (없으면 다운로드 폴더에서 찾아요)
#   ./silverctl.sh set-exe <game|launcher> <파일>   실행할 .exe를 직접 정해요
#   ./silverctl.sh link-game <폴더>      다른 곳(윈도우 PC, 외장 SSD)에 받아 둔 게임 폴더를 가져와요 (APFS면 복제)
#   ./silverctl.sh probe [폴더]          게임 폴더를 검사해요: 엔진, DX11/DX12, 안티치트, 실행 파일
#   ./silverctl.sh ace-import <꾸러미>   ACE 호환 모듈(runtime/build-ace.sh pack)을 가져와요
#   ./silverctl.sh ace [on|off]          ACE 호환 모듈 보기 / 켜기 / 끄기 (실험, 기본 꺼짐)
#   ./silverctl.sh play [--official|--launcher|--direct|--safe]   게임을 켜요 (기본: 숨긴 공식 실행기가 켜요, --safe: 이번만 ACE 모듈 없이)
#   ./silverctl.sh check-update --app <앱> | self-update --app <앱> [--wait-pid <pid>]   런처 업데이트 (GitHub 릴리스)
#   ./silverctl.sh game-update [--show]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요 (끝나면 실행기를 꺼요)
#   ./silverctl.sh download-status | launcher-window <show|hide|list> | launcher-quit
#   ./silverctl.sh stop | status | logs | settings | set <이름> <값> | wine-terminal | winecfg | open-c | open-game
#
# 앱이 읽는 출력: 'key=value' 상태 줄, '==> 단계' 줄, 'progress=<0~100> <설명>' 진행률 줄
#
# 설정: engine(d3dmetal/dxmt) ace(0/1, 실험) dx(auto/11/12) metal_hud(0/1) retina(0/1) left_cmd_ctrl(0/1) extra_args(게임에 넘길 인자)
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
RUNTIMES_DIR="$APP_HOME/runtimes"            # 지금 안 쓰는 Wine 런타임이 쉬는 곳 (<이름>/bin/wine)
ACE_FLAG="$WINE_DIR/.silver-ace-on"          # ACE 호환 모듈이 지금 깔려 있으면 있어요
# 원래 그래픽 파일과 ACE 백업은 런타임 폴더 안에 둬요. 그래야 Wine 버전을 바꿔도 각자 자기 백업을 들고 다녀요.
GFX_BK="$WINE_DIR/.silver/dxmt-backup"
ACE_BK="$WINE_DIR/.silver/ace-backup"

# Wine 런타임: 아주르 프로밀리아 런처가 CrossOver 공개 소스로 빌드해 릴리스한 Wine + DXMT를 그대로 써요.
# (같은 사람이 만든 런타임이라 검증된 체크섬으로 받아요. 실버 팰리스 전용 패치가 필요해지면 따로 빌드해요.)
RUNTIME_TAG="runtime-cx26.3.0-dxmt0.80-p13"
RUNTIME_NAME="azur-runtime-cx26.3.0-dxmt0.80-p13"
RUNTIME_URL="https://github.com/SELCORE/azur-promilia-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
RUNTIME_SHA256="66d4f63e0d78528e619150dcf155ad3d6eb0807cfdbb0b1b22b2ab0c7cfc56f1"

# D3DMetal로 바꿀 때 갈아 끼우는 Wine 쪽 파일 (GPTK redist의 배치와 같아요)
GFX_DLLS="d3d9 d3d10 d3d10_1 d3d10core d3d11 d3d12 d3d12core dxgi atidxx64 nvapi64 nvngx winemetal"

say()  { printf '\n==> %s\n' "$*"; }
warn() { printf '주의: %s\n' "$*" >&2; }
die()  { printf '오류: %s\n' "$*" >&2; exit 1; }
sha_of() { shasum -a 256 "$1" | awk '{print $1}'; }
progress() { printf 'progress=%s %s\n' "$1" "${2:-}"; }   # 앱의 진행 막대용

# 받으면서 진행률을 찍어요: download <url> <저장할 곳> <설명>
download() {
  local url="$1" out="$2" label="$3" total pid sz last=-1 pct
  total="$(curl -fsIL --retry 2 -A "Mozilla/5.0" "$url" 2>/dev/null | awk 'tolower($1)=="content-length:" {v=$2} END {gsub("\r","",v); print v+0}')" || total=0
  curl -fsL --retry 3 -A "Mozilla/5.0" -o "$out" "$url" & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 1
    if [ "${total:-0}" -gt 0 ] && [ -f "$out" ]; then
      sz="$(stat -f%z "$out" 2>/dev/null || echo 0)"; pct=$((sz * 100 / total))
      [ "$pct" != "$last" ] && { progress "$pct" "$label ($((sz / 1048576))/$((total / 1048576))MB)"; last=$pct; }
    fi
  done
  wait "$pid"
}

# ---------- 설정 ----------
setting_default() {
  case "$1" in
    engine) echo d3dmetal ;; dx) echo auto ;; metal_hud|retina|ace) echo 0 ;; left_cmd_ctrl) echo 1 ;;
    extra_args) echo "" ;; *) echo "" ;;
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
    metal_hud|retina|left_cmd_ctrl|ace) case "$v" in 0|1) ;; *) die "$k는 0 또는 1" ;; esac ;;
    extra_args) ;;
    *) die "모르는 설정이에요: $k" ;;
  esac
  mkdir -p "$APP_HOME"; touch "$SETTINGS"
  grep -v "^$k=" "$SETTINGS" > "$SETTINGS.tmp" || true
  printf '%s=%s\n' "$k" "$v" >> "$SETTINGS.tmp"; mv "$SETTINGS.tmp" "$SETTINGS"
  echo "$k=$v"
}
cmd_settings() { local k; for k in engine ace dx metal_hud retina left_cmd_ctrl extra_args; do echo "$k=$(setting "$k")"; done; }

# ---------- Wine ----------
wine_env() {
  local hud=0; [ "$(setting metal_hud)" = 1 ] && hud=1
  # ROSETTA_ADVERTISE_AVX=1: Rosetta can run AVX/AVX2 but hides them (and OSXSAVE/XCR0) from CPUID by default.
  # The game's network plugin uses libsodium AES-256-GCM, which needs AVX; without it the client refuses to
  # connect ("AES-256-GCM is unavailable") and Start on the title screen does nothing.
  env WINEPREFIX="$PREFIX" WINEDEBUG="${WINEDEBUG:--all}" WINEMSYNC=1 WINEESYNC=1 \
    ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}" \
    MTL_HUD_ENABLED="$hud" DXMT_LOG_PATH="$LOG_DIR" \
    DYLD_FALLBACK_LIBRARY_PATH="$WINE_DIR/lib:$WINE_DIR/lib/external:/usr/lib" \
    DYLD_FALLBACK_FRAMEWORK_PATH="$WINE_DIR/lib/external" "$@"
}
w() { wine_env "$WINE_DIR/bin/wine" "$@"; }
wserver() { wine_env "$WINE_DIR/bin/wineserver" "$@"; }
reg_add() { w reg add "$@" /f >/dev/null 2>&1 || die "레지스트리 설정 실패: $*"; }
need_wine()   { [ -x "$WINE_DIR/bin/wine" ] || die "Wine이 없어요. 먼저 ./silverctl.sh setup"; }
need_prefix() { need_wine; [ -d "$DRIVE_C" ] || die "Windows 환경이 없어요. 먼저 ./silverctl.sh setup"; }

check_mac() {
  [ "$(uname -m)" = arm64 ] || die "Apple Silicon 맥(M1 이상)에서만 돼요."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "macOS 14 Sonoma 이상이 필요해요."
  if ! /usr/bin/pgrep -q oahd && ! arch -x86_64 /usr/bin/true 2>/dev/null; then
    die "Rosetta 2가 없어요. 터미널에서: softwareupdate --install-rosetta --agree-to-license"
  fi
}

cmd_install_runtime() { # [--from <tar.xz>]
  mkdir -p "$APP_HOME" "$CACHE_DIR"
  local tmp; tmp="$(mktemp -d)"
  local cached="$CACHE_DIR/$RUNTIME_NAME.tar.xz"
  if [ "${1:-}" = "--from" ]; then
    [ -f "${2:-}" ] || die "런타임 파일이 없어요: ${2:-}"
    cp "$2" "$tmp/rt.tar.xz"
  elif [ -f "$cached" ] && [ "$(sha_of "$cached")" = "$RUNTIME_SHA256" ]; then
    echo "받아 둔 런타임을 써요."; cp -c "$cached" "$tmp/rt.tar.xz" 2>/dev/null || cp "$cached" "$tmp/rt.tar.xz"
  else
    say "Wine 런타임 받기 (약 296MB)"
    download "$RUNTIME_URL" "$tmp/rt.tar.xz" "Wine 런타임" || { rm -rf "$tmp"; die "런타임을 받지 못했어요."; }
    [ "$(sha_of "$tmp/rt.tar.xz")" = "$RUNTIME_SHA256" ] || { rm -rf "$tmp"; die "런타임 체크섬이 맞지 않아요."; }
    cp "$tmp/rt.tar.xz" "$cached"
  fi
  say "Wine 런타임 풀기"
  mkdir -p "$tmp/x" && tar -xJf "$tmp/rt.tar.xz" -C "$tmp/x"
  [ -x "$tmp/x/wine/bin/wine" ] || { rm -rf "$tmp"; die "런타임 압축 안에 Wine이 없어요."; }
  xattr -dr com.apple.quarantine "$tmp/x/wine" 2>/dev/null || true
  echo "$RUNTIME_NAME" > "$tmp/x/wine/.silver-runtime"
  echo dxmt > "$tmp/x/wine/.silver-engine"; echo "기본 런타임 (CrossOver 26.3 + DXMT 0.80)" > "$tmp/x/wine/.silver-note"
  runtime_park
  rm -rf "${RUNTIMES_DIR:?}/$RUNTIME_NAME"; mv "$tmp/x/wine" "$WINE_DIR"; rm -rf "$tmp"
  runtime_activated
}

# ---------- Wine 버전 관리 ----------
# 쓰는 런타임은 언제나 $WINE_DIR 하나예요. 나머지는 $RUNTIMES_DIR/<이름>에 쉬고, 바꿀 때 서로 자리를 옮겨요.
runtime_active() { cat "$WINE_DIR/.silver-runtime" 2>/dev/null || true; }
runtime_migrate() { # 예전 판은 백업을 engines/ 아래에 뒀어요
  [ -x "$WINE_DIR/bin/wine" ] || return 0
  if [ -d "$ENGINE_DIR/dxmt-backup" ] && [ ! -d "$GFX_BK" ]; then mkdir -p "$WINE_DIR/.silver"; mv "$ENGINE_DIR/dxmt-backup" "$GFX_BK"; fi
  if [ -d "$ENGINE_DIR/ace-backup" ] && [ ! -d "$ACE_BK" ]; then mkdir -p "$WINE_DIR/.silver"; mv "$ENGINE_DIR/ace-backup" "$ACE_BK"; fi
  return 0
}
runtime_park() { # 지금 런타임을 쉬는 곳으로 옮겨요
  [ -d "$WINE_DIR" ] || return 0
  if [ ! -x "$WINE_DIR/bin/wine" ]; then rm -rf "$WINE_DIR"; return 0; fi
  local cur; cur="$(runtime_active)"; [ -n "$cur" ] || cur="wine-$(date +%Y%m%d%H%M%S)"
  wserver -k 2>/dev/null || true
  mkdir -p "$RUNTIMES_DIR"; rm -rf "${RUNTIMES_DIR:?}/$cur"; mv "$WINE_DIR" "$RUNTIMES_DIR/$cur"
}
runtime_activated() {
  echo "Wine: $(runtime_active) ($(w --version 2>/dev/null || echo '버전 확인 실패'))"
  if [ -d "$DRIVE_C" ]; then say "Windows 환경을 새 Wine에 맞추기"; w wineboot -u >/dev/null 2>&1 || true; wserver -w 2>/dev/null || true; fi
  return 0
}
runtime_valid() { [ -x "$1/bin/wine" ] && [ -x "$1/bin/wineserver" ] && [ -d "$1/lib/wine" ]; }
cmd_wine_list() { # wine=<이름>|<active|installed|available>|<설명>
  local cur d n; cur="$(runtime_active)"
  [ -x "$WINE_DIR/bin/wine" ] && echo "wine=${cur:-알 수 없음}|active|$(w --version 2>/dev/null || true)"
  if [ -d "$RUNTIMES_DIR" ]; then
    for d in "$RUNTIMES_DIR"/*/; do
      [ -x "$d/bin/wine" ] || continue; n="$(basename "$d")"
      echo "wine=$n|installed|$(cat "$d/.silver-note" 2>/dev/null || true)"
    done
  fi
  if [ "$cur" != "$RUNTIME_NAME" ] && [ ! -x "$RUNTIMES_DIR/$RUNTIME_NAME/bin/wine" ]; then
    echo "wine=$RUNTIME_NAME|available|기본 런타임 (CrossOver 26.3 + DXMT 0.80, 약 296MB)"
  fi
}
cmd_wine_use() { # <이름>
  local n="${1:?Wine 이름을 주세요 (wine-list)}"
  [ "$n" = "$(runtime_active)" ] && [ -x "$WINE_DIR/bin/wine" ] && { echo "이미 $n 을 쓰고 있어요."; return 0; }
  if [ -x "$RUNTIMES_DIR/$n/bin/wine" ]; then
    say "Wine 바꾸기: $n"
    runtime_park
    mv "$RUNTIMES_DIR/$n" "$WINE_DIR"
    runtime_activated
  elif [ "$n" = "$RUNTIME_NAME" ]; then
    cmd_install_runtime
  else
    die "그런 Wine이 없어요: $n (wine-list로 확인)"
  fi
}
cmd_wine_import() { # <폴더|tar.xz|tar.gz> [이름]   직접 빌드했거나 다른 곳에서 받은 Wine을 들여와요
  local src="${1:?Wine 폴더나 압축 파일을 주세요}" name="${2:-}" tmp root="" c
  [ -e "$src" ] || die "없어요: $src"
  tmp="$(mktemp -d)"
  if [ -f "$src" ]; then say "압축 풀기"; tar -xf "$src" -C "$tmp" || { rm -rf "$tmp"; die "압축을 풀지 못했어요."; }; src="$tmp"; fi
  for c in "$src" "$src/wine" "$src/Contents/Resources/wine" "$src"/*; do runtime_valid "$c" && { root="$c"; break; }; done
  [ -n "$root" ] || { rm -rf "$tmp"; die "bin/wine, bin/wineserver, lib/wine이 있는 폴더가 아니에요."; }
  [ -n "$name" ] || name="$(basename "${1%%.tar*}")"
  name="$(printf '%s' "$name" | tr -c 'A-Za-z0-9._-' '-')"
  [ "$name" != "$(runtime_active)" ] || { rm -rf "$tmp"; die "지금 쓰는 Wine과 이름이 같아요. 다른 이름을 주세요."; }
  say "Wine 들여오기: $name"
  mkdir -p "$RUNTIMES_DIR"; rm -rf "${RUNTIMES_DIR:?}/$name"
  ditto "$root" "$RUNTIMES_DIR/$name"; rm -rf "$tmp"
  rm -rf "$RUNTIMES_DIR/$name/.silver" "$RUNTIMES_DIR/$name/.silver-ace-on"
  xattr -dr com.apple.quarantine "$RUNTIMES_DIR/$name" 2>/dev/null || true
  echo "$name" > "$RUNTIMES_DIR/$name/.silver-runtime"; echo dxmt > "$RUNTIMES_DIR/$name/.silver-engine"
  echo "들여온 Wine" > "$RUNTIMES_DIR/$name/.silver-note"
  echo "들여왔어요. 쓰려면: ./silverctl.sh wine-use $name"
}
cmd_wine_remove() { # <이름>
  local n="${1:?Wine 이름을 주세요}"
  [ "$n" != "$(runtime_active)" ] || die "지금 쓰는 Wine은 지울 수 없어요. 먼저 다른 Wine으로 바꿔 주세요."
  [ -d "$RUNTIMES_DIR/$n" ] || die "그런 Wine이 없어요: $n"
  rm -rf "${RUNTIMES_DIR:?}/$n"; echo "지웠어요: $n"
}

cmd_init_prefix() {
  need_wine; mkdir -p "$LOG_DIR"
  if [ ! -d "$DRIVE_C" ]; then
    say "Windows 환경 만들기 (1~2분)"
    WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -i >"$LOG_DIR/wineboot.log" 2>&1 || true
    wserver -w || true
  fi
  [ -d "$DRIVE_C" ] || die "Windows 환경을 만들지 못했어요. 로그: $LOG_DIR/wineboot.log"
  reg_add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win10
  apply_settings
  mkdir -p "$GAME_ROOT"
  echo "Windows 환경: $PREFIX"
}

apply_settings() {
  local y; y=$([ "$(setting retina)" = 1 ] && echo y || echo n)
  reg_add 'HKCU\Software\Wine\Mac Driver' /v RetinaMode /t REG_SZ /d "$y"
  y=$([ "$(setting left_cmd_ctrl)" = 1 ] && echo y || echo n)
  reg_add 'HKCU\Software\Wine\Mac Driver' /v LeftCommandIsCtrl /t REG_SZ /d "$y"
}

# ---------- 그래픽 엔진 ----------
# dxmt: 런타임 기본(D3D11만). d3dmetal: Apple GPTK의 D3DMetal(D3D11 + D3D12). UE5 게임은 대부분 DX12가 기본이라 d3dmetal이 필요해요.
gptk_find() {
  local c
  for c in /Volumes/Evaluation\ environment\ for\ Windows\ games* "$HOME"/Downloads/Evaluation_environment_for_Windows_games*.dmg; do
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
engine_apply() { # <d3dmetal|dxmt>
  local want="$1" cur lw="$WINE_DIR/lib/wine" bk="$GFX_BK" f
  cur="$(engine_current)"; [ "$cur" = "$want" ] && return 0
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

# ---------- ACE 호환 모듈 (실험) ----------
# Endfield_FineWine이 dw-proton에서 맥으로 옮긴 ACE 패치(ntoskrnl 커널 함수, 서버 객체·콜백, Rosetta 예외 수정)를
# 넣어 빌드한 모듈이에요 (runtime/build-ace.sh). ntdll.so와 wineserver는 서버 프로토콜이 같아야 해서 항상 함께 바꿔요.
# 안티치트를 끄거나 속이는 패치는 아니에요. 엔드필드 전용 위장 두 개(wintrust, GetProcAddress)는
# 실행 파일 이름이 엔드필드일 때만 켜지고, 이 런처는 그 이름을 쓰지 않아요.
ace_files() { (cd "$ENGINE_DIR/ace/wine" && find . -type f ! -name '.silver-ace' | sed 's|^\./||'); }
ace_ready() { [ -f "$ENGINE_DIR/ace/wine/.silver-ace" ]; }
ace_on() { [ -f "$ACE_FLAG" ]; }
cmd_ace_import() { # <silver-ace-*.tar.xz>
  local tgz="${1:?ACE 꾸러미(.tar.xz)를 주세요}" tmp f
  [ -f "$tgz" ] || die "파일이 없어요: $tgz"
  tmp="$(mktemp -d)"; tar -xJf "$tgz" -C "$tmp"
  [ -f "$tmp/wine/.silver-ace" ] && [ -f "$tmp/wine/bin/wineserver" ] && [ -f "$tmp/wine/lib/wine/x86_64-unix/ntdll.so" ] \
    || { rm -rf "$tmp"; die "ACE 꾸러미가 아니에요 (wineserver와 ntdll.so가 함께 있어야 해요)."; }
  for f in $(cd "$tmp/wine" && find . -type f | sed 's|^\./||'); do
    case "$f" in bin/wineserver|lib/wine/x86_64-unix/*.so|lib/wine/x86_64-windows/*|lib/wine/i386-windows/*|.silver-ace) ;;
      *) rm -rf "$tmp"; die "꾸러미에 예상 밖의 파일이 있어요: $f" ;; esac
  done
  xattr -cr "$tmp" 2>/dev/null || true
  if ace_on; then ace_apply 0; fi
  rm -rf "$ENGINE_DIR/ace"; mkdir -p "$ENGINE_DIR"; mv "$tmp" "$ENGINE_DIR/ace"
  echo "ACE 모듈을 가져왔어요: $(tr '\n' ' ' < "$ENGINE_DIR/ace/wine/.silver-ace")"
  echo "켜려면: ./silverctl.sh ace on"
}
ace_apply() { # <1|0>  ACE 모듈을 깔거나 원래대로 되돌려요
  local want="$1" bk="$ACE_BK" f
  need_wine
  if [ "$want" = 1 ]; then
    ace_on && return 0
    ace_ready || die "ACE 모듈이 없어요. 먼저 ./silverctl.sh ace-import <꾸러미>"
    # ntdll.so와 wineserver를 바꾸는 모듈이라 같은 소스로 빌드한 기본 런타임에만 끼울 수 있어요
    [ "$(runtime_active)" = "$RUNTIME_NAME" ] || die "ACE 모듈은 기본 런타임($RUNTIME_NAME)에서만 켤 수 있어요. 설정 > Wine에서 바꿔 주세요."
    wserver -k 2>/dev/null || true; wserver -w 2>/dev/null || true
    rm -rf "$bk"; mkdir -p "$bk"
    while read -r f; do
      if [ -e "$WINE_DIR/$f" ]; then mkdir -p "$bk/$(dirname "$f")"; cp -p "$WINE_DIR/$f" "$bk/$f"; else echo "$f" >> "$bk/.new-files"; fi
    done < <(ace_files)
    while read -r f; do mkdir -p "$WINE_DIR/$(dirname "$f")"; cp -p "$ENGINE_DIR/ace/wine/$f" "$WINE_DIR/$f"; done < <(ace_files)
    cp "$ENGINE_DIR/ace/wine/.silver-ace" "$ACE_FLAG"
  else
    ace_on || return 0
    [ -d "$bk" ] || die "ACE 백업이 없어요. ./silverctl.sh install-runtime 으로 런타임을 다시 깔아 주세요."
    wserver -k 2>/dev/null || true; wserver -w 2>/dev/null || true
    (cd "$bk" && find . -type f ! -name '.new-files' | sed 's|^\./||') | while read -r f; do cp -p "$bk/$f" "$WINE_DIR/$f"; done
    if [ -f "$bk/.new-files" ]; then while read -r f; do rm -f "$WINE_DIR/$f"; done < "$bk/.new-files"; fi
    rm -f "$ACE_FLAG"; rm -rf "$bk"
  fi
  # 새 모듈(lsass.exe 등)을 Windows 환경의 system32에도 맞춰요
  [ -d "$DRIVE_C" ] && w wineboot -u >/dev/null 2>&1 || true
}
cmd_ace() { # [on|off]
  need_wine
  case "${1:-}" in
    "") echo "ace=$(ace_on && echo on || echo off) (설정 $(setting ace), 꾸러미 $(ace_ready && tr '\n' ' ' < "$ENGINE_DIR/ace/wine/.silver-ace" || echo 없음))" ;;
    on) ace_apply 1; cmd_set ace 1 >/dev/null; echo "ACE 모듈: 켜짐" ;;
    off) ace_apply 0; cmd_set ace 0 >/dev/null; echo "ACE 모듈: 꺼짐" ;;
    *) die "ace on 또는 ace off" ;;
  esac
}

# ---------- 게임 ----------
# 다운로드 폴더(와 바탕화면)에서 실버 팰리스 설치 파일처럼 보이는 .exe를 찾아요. 가장 최근 것 하나.
installer_find() {
  local d f n t best="" bt=0
  for d in "$HOME/Downloads" "$HOME/Desktop"; do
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
  [ -f "$exe" ] || die "파일이 없어요: $exe"
  xattr -d com.apple.quarantine "$exe" 2>/dev/null || true
  say "설치 프로그램 실행: $(basename "$exe")"
  echo "설치 창이 뜨면 안내대로 진행해요. 설치 위치를 물으면 C:\\Games\\SilverPalace 를 권해요."
  echo "설치가 끝나고 창을 닫으면 런처가 실행 파일을 찾아요."
  apply_settings
  (cd "$(dirname "$exe")" && w "$exe") >"$log" 2>&1 || warn "설치 프로그램이 오류로 끝났어요. 로그: $log"
  wserver -w 2>/dev/null || true
  say "설치된 실행 파일 찾기"
  find_exes
  if [ -z "$(exe_of game)" ] && [ -z "$(exe_of launcher)" ]; then
    warn "설치된 실행 파일을 찾지 못했어요. 이 .exe가 설치 프로그램이 아니라 게임 자체라면 '실행 파일 직접 고르기'로 정해 주세요."
  fi
}
cmd_set_exe() { # <game|launcher> <파일>
  local k="${1:?game 또는 launcher}" f="${2:?.exe 파일을 주세요}" g l
  case "$k" in game|launcher) ;; *) die "game 또는 launcher" ;; esac
  [ -f "$f" ] || die "파일이 없어요: $f"
  case "$f" in *.exe|*.EXE|*.Exe) ;; *) die ".exe 파일이 아니에요: $f" ;; esac
  g="$(exe_of game)"; l="$(exe_of launcher)"
  if [ "$k" = game ]; then g="$f"; else l="$f"; fi
  mkdir -p "$APP_HOME"; { echo "game=$g"; echo "launcher=$l"; echo "manual=1"; } > "$APP_HOME/exes.conf"
  echo "$k=$f"
}
cmd_link_game() { # <게임 폴더>
  need_prefix
  local src="${1:?게임 폴더를 주세요}"; [ -d "$src" ] || die "폴더가 없어요: $src"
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
  [ -d "$dir" ] || die "폴더가 없어요: $dir"
  local exe s dx11=0 dx12=0 sm6=0 verdict=ok ac=""
  say "게임 폴더 검사: $dir"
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
  case "$verdict" in
    blocked) echo "판정: 커널 안티치트가 있어서 Wine으로는 돌 가능성이 낮아요. GeForce NOW/클라우드나 iOS판(맥에서 실행 허용 시)을 먼저 보세요." ;;
    ace)     echo "판정: ACE가 있어요. 기본 Wine으로는 막히지만, 같은 ACE를 쓰는 명일방주: 엔드필드는"
             echo "      ACE가 쓰는 커널 함수를 Wine에 채워 넣고 Rosetta 예외 처리를 고친 Wine(Endfield_FineWine)으로 맥에서 돌아요."
             echo "      그 패치를 넣은 모듈이 이 런처에 있어요: ./silverctl.sh ace on (실험). 게임마다 ACE 설정이 달라서 켜 봐야 알아요." ;;
    maybe)   echo "판정: EAC/BattlEye는 개발사가 Wine/Proton을 허용해야 돌아요. 켜서 확인해야 해요." ;;
    *)       echo "판정: 막는 요소는 안 보여요. 켜 볼 만해요." ;;
  esac
  if [ $dx12 = 1 ] && [ $dx11 = 0 ]; then echo "그래픽: DX12 전용 → engine d3dmetal 필요"
  elif [ $dx11 = 1 ] && [ $dx12 = 1 ]; then echo "그래픽: 둘 다 있음 → 먼저 d3dmetal(DX12), 안 되면 dxmt + dx=11(-dx11) 시도"
  elif [ $dx11 = 1 ]; then echo "그래픽: DX11 전용 → dxmt로도 돼요"; fi
  echo "probe verdict=$verdict dx11=$dx11 dx12=$dx12"
}

cmd_play() { # [--official|--launcher|--direct|--safe]
  need_prefix
  local mode="${1:---auto}" exe args=() log
  # 게임은 공식 실행기가 넘기는 로그인 값(-Key)이 있어야 서버에 들어가요. 실행기가 있으면 숨긴 실행기의
  # ‘게임 시작’ 단추를 실행기 스스로 누르게 해요 (그 값은 우리가 읽거나 넘기지 않아요).
  if { [ "$mode" = --auto ] || [ "$mode" = --official ]; } && [ -f "$(exe_of launcher)" ] && spwin_exe >/dev/null; then
    cmd_play_official; return
  fi
  log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  engine_apply "$(setting engine)"
  if [ "$mode" = --safe ]; then ace_apply 0; mode=--auto; echo "안전 모드: 이번에는 ACE 모듈 없이 켜요 (설정은 그대로)."
  elif ace_ready || ace_on; then ace_apply "$(setting ace)"; fi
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
  say "실행: $(basename "$exe") ${args[*]:-} (엔진: $(engine_current), ACE 모듈: $(ace_on && echo 켜짐 || echo 꺼짐))"
  echo "기록: $log"
  cd "$(dirname "$exe")"
  w "$exe" ${args[@]+"${args[@]}"} >"$log" 2>&1 &
  echo "pid=$!"
}

# 공식 실행기 화면에서 ‘게임 시작’ 단추와 기기 사양 알림의 ‘확인’ 단추 자리 (창 크기에 대한 비율)
START_AT=(0.866 0.80)
DIALOG_OK_AT=(0.5 0.83)
cmd_play_official() {
  local i clicked=0 log
  log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  game_up && { echo "게임이 이미 켜져 있어요."; return 0; }
  engine_apply "$(setting engine)"
  if ace_ready || ace_on; then ace_apply "$(setting ace)"; fi
  if ! launcher_up; then cmd_game_update >/dev/null; fi
  say "공식 실행기로 게임을 켜요 (창은 숨긴 채로)"
  echo "기록: $log"
  {
    # 실행기 본 창이 뜨고 준비될 때까지 기다렸다가 ‘게임 시작’을 눌러요
    for i in $(seq 60); do
      if spwin /list 2>/dev/null | grep -q 'SilverPlaceLauncher'; then
        sleep 4
        spwin /click "${START_AT[@]}" && { clicked=1; break; }
      fi
      sleep 2
    done
    [ $clicked = 1 ] || { echo "실행기 창을 찾지 못했어요"; exit 1; }
    # 게임이 뜰 때까지, 중간에 뜨는 알림(기기 사양 알림 등)은 ‘확인’을 눌러 넘겨요
    for i in $(seq 60); do
      game_up && { echo "게임이 켜졌어요"; exit 0; }
      spwin /dialog "${DIALOG_OK_AT[@]}" >/dev/null 2>&1 || true
      [ $((i % 10)) = 0 ] && spwin /click "${START_AT[@]}"
      sleep 3
    done
    echo "게임이 켜지지 않았어요. ‘실행기 보기’로 실행기 화면을 확인해 주세요."
  } >"$log" 2>&1 &
  echo "pid=$!"
}

cmd_stop() { [ -x "$WINE_DIR/bin/wineserver" ] && wserver -k 2>/dev/null || true; echo "Wine 프로세스를 모두 껐어요."; }
# ---------- 공식 실행기는 뒤에서만: 게임 받기·패치 ----------
# 게임 파일 목록(getMainPackageManifestV7)은 암호화·서명돼 있어서 직접 받지 않아요. 공식 실행기를 창 없이 띄워
# 받기와 패치만 맡기고, 진행은 받는 폴더 크기로 읽어요. 창은 spwin.exe(app/spwin.c)가 Wine 안에서 숨겨요.
KEEPER_PID="$APP_HOME/.launcher-keeper.pid"
SHOW_FLAG="$APP_HOME/.launcher-shown"        # 있으면 사용자가 실행기 창을 보려는 중이라 숨기지 않아요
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
spwin() { local e; e="$(spwin_exe)" || return 2; w "$e" "$@" 2>/dev/null | tr -d '\r'; return "${PIPESTATUS[0]}"; }
launcher_up() { pgrep -f "$LAUNCHER_PAT" >/dev/null 2>&1; }
game_up() { pgrep -f 'SilverPalaceClient(-Win64-Shipping)?\.exe' >/dev/null 2>&1; }
game_dir() { # 게임이 놓이는(놓일) 폴더
  local g l; g="$(exe_of game)"; l="$(exe_of launcher)"
  if [ -n "$g" ] && [ -f "$g" ]; then
    case "$g" in *-Win64-Shipping.exe) (cd "$(dirname "$g")/../../.." && pwd) ;; *) dirname "$g" ;; esac
  elif [ -n "$l" ]; then echo "$(dirname "$l")/Silver Palace"
  else echo "$GAME_ROOT"; fi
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
    show) touch "$SHOW_FLAG"; spwin /show >/dev/null || true; echo "window=shown" ;;
    hide) rm -f "$SHOW_FLAG"; spwin /hide >/dev/null || true; echo "window=hidden" ;;
    list) spwin /list || true ;;
    *) die "show, hide, list 가운데 하나" ;;
  esac
}
cmd_launcher_quit() {
  [ -f "$KEEPER_PID" ] && kill "$(cat "$KEEPER_PID")" 2>/dev/null || true
  rm -f "$KEEPER_PID" "$SHOW_FLAG"
  pkill -f "$LAUNCHER_PAT" 2>/dev/null || true
  echo "공식 실행기를 껐어요."
}
# 실행기가 떠 있는 동안 창을 숨겨 두고, 받기가 끝나면(또는 받을 게 없으면) 실행기를 꺼요.
cmd_launcher_keeper() {
  local start seen=0 done_n=0 st t0
  start="$(date +%s)"; echo $$ > "$KEEPER_PID"
  while launcher_up; do
    [ -f "$SHOW_FLAG" ] || spwin /hide >/dev/null 2>&1 || true
    st="$(cmd_download_status | awk -F= '$1=="state" {print $2}')"
    case "$st" in
      downloading|installing|stalled) seen=1; done_n=0 ;;
      done)
        done_n=$((done_n + 1))
        t0=$(( $(date +%s) - start ))
        # 받은 게 있으면 끝나고 30초 뒤에, 받을 게 없었으면 5분 동안 아무 일이 없을 때 꺼요 (창을 보고 있으면 그대로)
        if [ ! -f "$SHOW_FLAG" ] && ! game_up && { { [ $seen = 1 ] && [ $done_n -ge 10 ]; } || { [ $seen = 0 ] && [ $t0 -ge 300 ]; }; }; then
          if [ $seen = 1 ]; then echo "ok $(date +%Y-%m-%d\ %H:%M) 받기 끝" > "$DL_RESULT"
          else echo "ok $(date +%Y-%m-%d\ %H:%M) 받을 업데이트 없음" > "$DL_RESULT"; fi
          pkill -f "$LAUNCHER_PAT" 2>/dev/null || true
          break
        fi ;;
    esac
    sleep 3
  done
  rm -f "$KEEPER_PID"
}
cmd_game_update() { # [--show]  공식 실행기를 창 없이 띄워 게임을 받거나 패치해요
  need_prefix
  local l log; l="$(exe_of launcher)"
  [ -n "$l" ] && [ -f "$l" ] || die "공식 실행기가 없어요. 먼저 설치 파일로 설치해 주세요."
  log="$LOG_DIR/launcher-$(date +%Y%m%d-%H%M%S).log"
  if [ "${1:-}" = --show ]; then touch "$SHOW_FLAG"; else rm -f "$SHOW_FLAG"; fi
  spwin_exe >/dev/null || warn "spwin.exe가 없어서 실행기 창을 숨기지 못해요 (build-app.sh에 mingw-w64가 필요해요)."
  rm -f "$DL_RESULT"
  if launcher_up; then
    say "공식 실행기가 이미 떠 있어요"
  else
    say "공식 실행기를 뒤에서 켜요"
    apply_settings
    (cd "$(dirname "$l")" && w "$l" >"$log" 2>&1 &)
  fi
  if ! { [ -f "$KEEPER_PID" ] && kill -0 "$(cat "$KEEPER_PID")" 2>/dev/null; }; then
    nohup /bin/bash "${BASH_SOURCE[0]}" launcher-keeper >/dev/null 2>&1 &
  fi
  echo "받기와 패치는 공식 실행기가 뒤에서 해요. 진행은 런처 화면에 보여요."
  echo "로그인이나 확인이 필요하면 ‘실행기 보기’를 눌러요."
}

cmd_status() {
  echo "home=$APP_HOME"
  echo "runtime=$(cat "$WINE_DIR/.silver-runtime" 2>/dev/null || echo 없음)"
  echo "engine=$(engine_current) (설정 $(setting engine))"
  echo "d3dmetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo 없음)"
  echo "ace=$(ace_on && echo 켜짐 || { ace_ready && echo 꺼짐; } || echo 없음) (설정 $(setting ace))"
  echo "prefix=$([ -d "$DRIVE_C" ] && echo 있음 || echo 없음)"
  if [ -f "$APP_HOME/exes.conf" ]; then grep -E '^(game|launcher)=' "$APP_HOME/exes.conf"; else echo "game="; echo "launcher="; fi
  echo "installer=$(installer_find)"
  echo "wine_versions=$(cmd_wine_list | grep -c '|installed\||active' || true)"
  echo "game_running=$(game_up && echo 1 || echo 0)"
  echo "launcher_running=$(launcher_up && echo 1 || echo 0)"
  echo "running=$(pgrep -f "$WINE_DIR/(lib/wine/../../)?bin/wineserver" >/dev/null 2>&1 && echo 1 || echo 0)"
}
cmd_logs() { mkdir -p "$LOG_DIR"; open "$LOG_DIR"; }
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
dir="$1" app="$2" ver="$3" pid="$4" relaunch="$5"
parent="$(dirname "$app")"
new="$dir/new/Silver Palace Launcher.app"
stage_new="$parent/.Silver Palace Launcher.update-new.app" stage_old="$parent/.Silver Palace Launcher.update-old.app"
result() { printf '%s\n' "$*" > "$dir/result"; echo "$*"; }
if [ -n "$pid" ]; then for _ in $(seq 1 600); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done; fi
rm -rf "$stage_new" "$stage_old" 2>/dev/null
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  result "fail 런처가 꺼지지 않아서 업데이트를 그만뒀어요."; relaunch=0
elif ! mv "$new" "$stage_new" 2>/dev/null; then
  rm -rf "$stage_new"; result "fail 새 런처를 런처 폴더에 넣지 못했어요."
elif ! mv "$app" "$stage_old" 2>/dev/null; then
  rm -rf "$stage_new"; result "fail 지금 런처를 옮기지 못했어요."
elif mv "$stage_new" "$app" 2>/dev/null; then
  rm -rf "$stage_old" 2>/dev/null || mv "$stage_old" "$HOME/.Trash/Silver Palace Launcher (이전).app" 2>/dev/null
  rm -rf "$dir/new"; result "ok $ver"
else
  mv "$stage_old" "$app"; rm -rf "$stage_new"; result "fail 새 런처로 바꾸지 못해서 원래 런처로 되돌렸어요."
fi
[ "$relaunch" = 1 ] && open "$app"
exit 0
FINISH
}
cmd_self_update() {
  local app="" wait_pid="" cur info ver sha url got new zip
  while [ $# -gt 0 ]; do
    case "$1" in
      --app) app="${2:-}"; shift 2 ;;
      --wait-pid) wait_pid="${2:-}"; shift 2 ;;
      *) die "모르는 옵션이에요: $1" ;;
    esac
  done
  [ -n "$app" ] && [ -f "$app/Contents/Info.plist" ] || die "런처 앱 위치를 --app 으로 알려 주세요."
  app="$(cd "$app" && pwd -P)"
  [ -z "$wait_pid" ] || [[ "$wait_pid" =~ ^[0-9]+$ ]] || die "--wait-pid 는 숫자예요."
  case "$app" in */AppTranslocation/*) die "런처를 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요." ;; esac
  case "$(dirname "$app")" in
    /Applications|"$HOME/Applications") ;;
    *) die "런처가 응용 프로그램 폴더 밖에 있어서 업데이트할 수 없어요. 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요." ;;
  esac
  [ "$(plist_get "$app" CFBundleIdentifier)" = "$LAUNCHER_ID" ] || die "$app 은 이 런처가 아니에요."
  [ -w "$(dirname "$app")" ] && [ -w "$app" ] || die "런처가 있는 폴더에 쓸 수 없어요. 릴리스 페이지에서 직접 받아 주세요."
  pgrep -f "$WINE_DIR/(lib/wine/../../)?bin/wineserver" >/dev/null 2>&1 && die "게임과 공식 실행기를 끈 뒤에 업데이트해 주세요."
  cur="$(plist_get "$app" CFBundleShortVersionString)"

  say "새 런처 찾기"
  info="$(latest_release)" || die "GitHub에서 새 런처를 찾지 못했어요. 잠시 뒤에 다시 해 보세요."
  read -r ver sha url <<< "$info"
  [[ "$ver" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] && [[ "$sha" =~ ^[0-9a-f]{64}$ ]] &&
    [ "$url" = "https://github.com/$UPDATE_REPO/releases/download/v$ver/$UPDATE_ASSET" ] || die "GitHub 릴리스 정보가 예상과 달라요."
  version_newer "$ver" "${cur:-0}" || { echo "이미 최신이에요 (v$cur)."; return 0; }

  say "v$ver 받기 (지금 v$cur)"
  rm -rf "$UPDATE_DIR"; mkdir -p "$UPDATE_DIR"; zip="$UPDATE_DIR/$UPDATE_ASSET"
  download "$url" "$zip" "새 런처 v$ver" || die "새 런처를 받지 못했어요."
  got="$(sha_of "$zip")"
  [ "$got" = "$sha" ] || die "받은 파일이 GitHub에 올라간 파일과 달라요 (sha256)."

  say "새 런처 검사"
  ditto -x -k "$zip" "$UPDATE_DIR/new" || die "zip을 풀지 못했어요."
  rm -f "$zip"
  new="$UPDATE_DIR/new/Silver Palace Launcher.app"
  [ -f "$new/Contents/Info.plist" ] || die "zip 안에 런처 앱이 없어요."
  [ "$(plist_get "$new" CFBundleIdentifier)" = "$LAUNCHER_ID" ] && [ "$(plist_get "$new" CFBundleShortVersionString)" = "$ver" ] ||
    die "zip 안의 앱이 v$ver 런처가 아니에요."
  codesign --verify --deep --strict "$new" 2>/dev/null || die "새 런처의 코드 서명이 깨져 있어요."
  xattr -dr com.apple.quarantine "$new" 2>/dev/null || true

  write_update_finisher "$UPDATE_DIR"
  if [ -n "$wait_pid" ]; then
    nohup /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$app" "$ver" "$wait_pid" 1 >/dev/null 2>&1 &
    echo "런처를 껐다가 v$ver 으로 다시 열어요."
    echo "update-ready=$ver"
  else
    /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$app" "$ver" "" 0
  fi
}
cmd_update_result() { local f="$UPDATE_DIR/result"; [ -f "$f" ] || return 0; echo "update_result=$(cat "$f")"; rm -f "$f"; }

main() {
  local c="${1:-status}"; shift || true
  runtime_migrate
  case "$c" in
    setup) cmd_setup ;; install-runtime) cmd_install_runtime "$@" ;; init-prefix) cmd_init_prefix ;;
    gptk-import) cmd_gptk_import "$@" ;; engine) cmd_engine "$@" ;;
    install|install-launcher) cmd_install_launcher "$@" ;; set-exe) cmd_set_exe "$@" ;; installer-find) installer_find ;;
    wine-list) cmd_wine_list ;; wine-use) cmd_wine_use "$@" ;; wine-import) cmd_wine_import "$@" ;; wine-remove) cmd_wine_remove "$@" ;;
    open-c) cmd_open_c ;; open-game) cmd_open_game ;;
    check-update) cmd_check_update "$@" ;; self-update) cmd_self_update "$@" ;; update-result) cmd_update_result ;; link-game) cmd_link_game "$@" ;; find-exes) need_prefix; find_exes ;;
    ace-import) cmd_ace_import "$@" ;; ace) cmd_ace "$@" ;;
    probe) cmd_probe "$@" ;; play) cmd_play "$@" ;; stop) cmd_stop ;; status) cmd_status ;; logs) cmd_logs ;;
    download-status) cmd_download_status ;; game-update) cmd_game_update "$@" ;; launcher-keeper) cmd_launcher_keeper ;;
    launcher-window) cmd_launcher_window "$@" ;; launcher-quit) cmd_launcher_quit ;;
    settings) cmd_settings ;; set) cmd_set "$@" ;; get) setting "${1:?}" ;;
    wine-terminal) cmd_wine_terminal ;; winecfg) need_prefix; w winecfg ;;
    -h|--help|help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//' ;;
    *) die "모르는 명령이에요: $c (./silverctl.sh help)" ;;
  esac
}
main "$@"
