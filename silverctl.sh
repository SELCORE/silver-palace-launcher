#!/bin/bash
# silverctl: Wine + D3DMetal(또는 DXMT)로 실버 팰리스(PC판)를 Apple Silicon 맥에서 돌리는 런처의 핵심 스크립트.
# 비공식 실험 프로젝트예요. Elementa Games, Epic Games, Apple, CodeWeavers와 관련이 없어요.
#
#   ./silverctl.sh setup                 Wine 런타임 + Windows 환경을 준비해요 (처음 한 번)
#   ./silverctl.sh gptk-import [dmg]     Apple GPTK(Evaluation environment for Windows games)에서 D3DMetal을 가져와요
#   ./silverctl.sh engine [d3dmetal|dxmt]  그래픽 엔진 보기 / 바꾸기 (UE5 DX12 게임은 d3dmetal)
#   ./silverctl.sh install-launcher <설치파일.exe>   공식 실행기(런처) 설치 프로그램을 Wine에서 돌려요
#   ./silverctl.sh link-game <폴더>      다른 곳(윈도우 PC, 외장 SSD)에 받아 둔 게임 폴더를 가져와요 (APFS면 복제)
#   ./silverctl.sh probe [폴더]          게임 폴더를 검사해요: 엔진, DX11/DX12, 안티치트, 실행 파일
#   ./silverctl.sh ace-import <꾸러미>   ACE 호환 모듈(runtime/build-ace.sh pack)을 가져와요
#   ./silverctl.sh ace [on|off]          ACE 호환 모듈 보기 / 켜기 / 끄기 (실험, 기본 꺼짐)
#   ./silverctl.sh play [--launcher|--direct|--safe]   실행기 또는 게임을 켜요 (--safe: 이번만 ACE 모듈 없이)
#   ./silverctl.sh stop | status | logs | settings | set <이름> <값> | wine-terminal | winecfg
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
ENGINE_DIR="$APP_HOME/engines"               # dxmt-backup / d3dmetal / ace / ace-backup 파일 묶음
ACE_FLAG="$WINE_DIR/.silver-ace-on"          # ACE 호환 모듈이 지금 깔려 있으면 있어요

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
  env WINEPREFIX="$PREFIX" WINEDEBUG="${WINEDEBUG:--all}" WINEMSYNC=1 WINEESYNC=1 \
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
    curl -fL --retry 3 -A "Mozilla/5.0" -o "$tmp/rt.tar.xz" "$RUNTIME_URL" || { rm -rf "$tmp"; die "런타임을 받지 못했어요."; }
    [ "$(sha_of "$tmp/rt.tar.xz")" = "$RUNTIME_SHA256" ] || { rm -rf "$tmp"; die "런타임 체크섬이 맞지 않아요."; }
    cp "$tmp/rt.tar.xz" "$cached"
  fi
  mkdir -p "$tmp/x" && tar -xJf "$tmp/rt.tar.xz" -C "$tmp/x"
  [ -x "$tmp/x/wine/bin/wine" ] || { rm -rf "$tmp"; die "런타임 압축 안에 Wine이 없어요."; }
  xattr -dr com.apple.quarantine "$tmp/x/wine" 2>/dev/null || true
  rm -rf "$WINE_DIR" "$ENGINE_DIR/dxmt-backup" "$ENGINE_DIR/ace-backup"; mv "$tmp/x/wine" "$WINE_DIR"; rm -rf "$tmp"
  echo "$RUNTIME_NAME" > "$WINE_DIR/.silver-runtime"
  echo dxmt > "$WINE_DIR/.silver-engine"
  echo "Wine: $(w --version 2>/dev/null)"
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
  local want="$1" cur lw="$WINE_DIR/lib/wine" bk="$ENGINE_DIR/dxmt-backup" f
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
      [ -d "$bk" ] || die "DXMT 백업이 없어요. ./silverctl.sh install-runtime 으로 런타임을 다시 깔아 주세요."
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
  local want="$1" bk="$ENGINE_DIR/ace-backup" f
  need_wine
  if [ "$want" = 1 ]; then
    ace_on && return 0
    ace_ready || die "ACE 모듈이 없어요. 먼저 ./silverctl.sh ace-import <꾸러미>"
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
cmd_install_launcher() { # <설치 프로그램 .exe>
  need_prefix
  local exe="${1:?공식 실행기 설치 프로그램(.exe)을 주세요}"
  [ -f "$exe" ] || die "파일이 없어요: $exe"
  say "공식 실행기 설치 프로그램 실행"
  echo "설치 위치를 물으면 C:\\Games\\SilverPalace 를 권해요."
  w "$exe" >"$LOG_DIR/install-launcher.log" 2>&1 || warn "설치 프로그램이 오류로 끝났어요. 로그: $LOG_DIR/install-launcher.log"
  find_exes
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
# 실행기와 게임 exe를 찾아 기록해요. UE 게임 본체는 <프로젝트>/Binaries/Win64/<이름>-Win64-Shipping.exe
find_exes() {
  local game launcher
  game="$(find "$DRIVE_C" -type f -iname '*-Win64-Shipping.exe' -not -path '*/windows/*' 2>/dev/null | head -1)"
  launcher="$(find "$DRIVE_C" -maxdepth 5 -type f \( -iname '*launcher*.exe' -o -iname 'silver*palace*.exe' -o -iname 'elementa*.exe' \) \
     -not -path '*/windows/*' -not -iname '*uninst*' -not -iname '*crash*' -not -iname '*-Win64-Shipping.exe' 2>/dev/null | head -1)"
  { echo "game=$game"; echo "launcher=$launcher"; } > "$APP_HOME/exes.conf"
  echo "게임: ${game:-못 찾음}"; echo "실행기: ${launcher:-못 찾음}"
}
exe_of() { [ -f "$APP_HOME/exes.conf" ] || find_exes >/dev/null; awk -F= -v k="$1" '$1==k {sub(/^[^=]*=/, ""); print}' "$APP_HOME/exes.conf"; }

# 게임 폴더 검사: 사전 다운로드가 열리면 가장 먼저 돌려 볼 명령이에요.
cmd_probe() { # [폴더]
  local dir="${1:-$GAME_ROOT}"; [ -d "$dir" ] || die "폴더가 없어요: $dir"
  local exe s dx11=0 dx12=0 sm6=0 verdict=ok ac=""
  say "게임 폴더 검사: $dir"
  exe="$(find "$dir" -type f -iname '*-Win64-Shipping.exe' 2>/dev/null | head -1)"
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

cmd_play() { # [--launcher|--direct]
  need_prefix
  local mode="${1:---auto}" exe args=() log
  log="$LOG_DIR/play-$(date +%Y%m%d-%H%M%S).log"
  engine_apply "$(setting engine)"
  if [ "$mode" = --safe ]; then ace_apply 0; mode=--auto; echo "안전 모드: 이번에는 ACE 모듈 없이 켜요 (설정은 그대로)."
  elif ace_ready || ace_on; then ace_apply "$(setting ace)"; fi
  apply_settings
  case "$mode" in
    --direct) exe="$(exe_of game)" ;;
    --launcher) exe="$(exe_of launcher)" ;;
    *) exe="$(exe_of launcher)"; [ -n "$exe" ] || exe="$(exe_of game)" ;;
  esac
  [ -n "$exe" ] && [ -f "$exe" ] || { find_exes >/dev/null; die "실행할 파일이 없어요. install-launcher 또는 link-game을 먼저 해 주세요."; }
  if [[ "$exe" == *-Win64-Shipping.exe ]]; then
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

cmd_stop() { [ -x "$WINE_DIR/bin/wineserver" ] && wserver -k 2>/dev/null || true; echo "Wine 프로세스를 모두 껐어요."; }
cmd_status() {
  echo "home=$APP_HOME"
  echo "runtime=$(cat "$WINE_DIR/.silver-runtime" 2>/dev/null || echo 없음)"
  echo "engine=$(engine_current) (설정 $(setting engine))"
  echo "d3dmetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo 없음)"
  echo "ace=$(ace_on && echo 켜짐 || { ace_ready && echo 꺼짐; } || echo 없음) (설정 $(setting ace))"
  echo "prefix=$([ -d "$DRIVE_C" ] && echo 있음 || echo 없음)"
  if [ -f "$APP_HOME/exes.conf" ]; then cat "$APP_HOME/exes.conf"; else echo "game="; echo "launcher="; fi
  echo "running=$(pgrep -f "$WINE_DIR/bin/wineserver" >/dev/null 2>&1 && echo 1 || echo 0)"
}
cmd_logs() { mkdir -p "$LOG_DIR"; open "$LOG_DIR"; }
cmd_wine_terminal() {
  need_prefix
  local rc; rc="$(mktemp)"
  printf 'export WINEPREFIX=%q PATH=%q:$PATH DYLD_FALLBACK_LIBRARY_PATH=%q\ncd %q\necho "Wine 환경이 잡혔어요: wine, winecfg, regedit"\n' \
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
  echo "준비 끝. 사전 다운로드가 열리면: install-launcher <설치파일> 또는 link-game <폴더> → probe → play"
}

main() {
  local c="${1:-status}"; shift || true
  case "$c" in
    setup) cmd_setup ;; install-runtime) cmd_install_runtime "$@" ;; init-prefix) cmd_init_prefix ;;
    gptk-import) cmd_gptk_import "$@" ;; engine) cmd_engine "$@" ;;
    install-launcher) cmd_install_launcher "$@" ;; link-game) cmd_link_game "$@" ;; find-exes) need_prefix; find_exes ;;
    ace-import) cmd_ace_import "$@" ;; ace) cmd_ace "$@" ;;
    probe) cmd_probe "$@" ;; play) cmd_play "$@" ;; stop) cmd_stop ;; status) cmd_status ;; logs) cmd_logs ;;
    settings) cmd_settings ;; set) cmd_set "$@" ;; get) setting "${1:?}" ;;
    wine-terminal) cmd_wine_terminal ;; winecfg) need_prefix; w winecfg ;;
    -h|--help|help) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//' ;;
    *) die "모르는 명령이에요: $c (./silverctl.sh help)" ;;
  esac
}
main "$@"
