# shellcheck shell=bash
# runtime: installing, swapping and rolling back Wine itself

cmd_install_runtime() { # [--from <tar.xz>]   Wine을 실버 와인 최신판으로 바꿔요 (--from: 직접 빌드한 꾸러미)
  local from="" tmp name="$RUNTIME_NAME" cached="$CACHE_DIR/$RUNTIME_NAME.tar.xz" was=none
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
    local auth=""; [ "$RUNTIME_AUTH" = 1 ] && { auth="$(beta_auth_file)" || { rm -rf "$tmp"; die "베타 코드가 없어요. 설정 > 일반에서 넣어 주세요."; }; }
    download "$RUNTIME_URL" "$tmp/rt.tar.xz" "Wine 런타임" "$auth" || { rm -f "$auth"; rm -rf "$tmp"; die "런타임을 받지 못했어요."; }
    rm -f "$auth"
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
  ( snap_before_wine ) >/dev/null 2>&1 || true   # 바꾼 뒤 안 켜지면 Windows 환경도 되돌릴 수 있게
  if grep -qx 'arch=arm64' "$tmp/x/wine/.silver-wine" 2>/dev/null; then
    prefix_save || { rm -rf "$tmp" "$ARM64_BK.new"; die "Windows 환경 설정을 백업하지 못해서 Wine을 바꾸지 않았어요."; }
  else
    prefix_restore || { rm -rf "$tmp"; die "Wine을 바꾸지 못했어요."; }
  fi
  if runtime_arm64; then was=arm64; elif [ -x "$WINE_DIR/bin/wine" ]; then was=x86_64; fi
  runtime_swap "$tmp/x/wine"
  arm64_settings "$was" || true   # 엔진을 다시 넣는 runtime_activated보다 먼저
  rm -rf "$tmp"
  runtime_activated
  runtime_arm64 || rm -rf "$ARM64_BK"   # 기본 Wine으로 다 돌아왔으면 떠 둔 건 필요 없어요
  rm -f "$RUNTIME_HOLD"   # 직접 다시 깔았으면 되돌려 둔 상태는 끝이에요
}

# Wine은 언제나 $WINE_DIR 하나예요. 새 판이 나오면 그 자리에서 바꾸고, 예전 것은 남기지 않아요.
runtime_active_read() { first_line "$WINE_DIR/.silver-runtime" "${1-}"; }   # [없을 때 값]
runtime_active() { local REPLY; runtime_active_read; [ -z "$REPLY" ] || echo "$REPLY"; }
runtime_migrate() { # 예전 판은 그래픽 백업을 engines/ 아래에 뒀어요
  [ -x "$WINE_DIR/bin/wine" ] || return 0
  if [ -d "$ENGINE_DIR/dxmt-backup" ] && [ ! -d "$GFX_BK" ]; then mkdir -p "$WINE_DIR/.silver"; mv "$ENGINE_DIR/dxmt-backup" "$GFX_BK"; fi
  return 0
}
# Metal 4는 0.4.2부터 기본 꺼짐인데, 그 전에 켜 둔 사람(예전 기본값이 켜짐)은 settings.conf에 metal4=1이 남아 계속 켜져 있어요.
# 이 맥의 GPU 멈춤 네 번(12/15-12/19)이 전부 Metal 4의 명령 시간 초과였고, #16(프레임 생성이 멈춤)도 Metal 4를 끄니 나았어요.
# 그래서 한 번만 꺼요: 표시 파일에 그때 시각과 원래 값을 남기고, 그 뒤에 사용자가 다시 켜면 그대로 둬요.
METAL4_RESET="$APP_HOME/.metal4-reset"   # "<때> <원래 값 1|0>"
settings_migrate() {
  [ -f "$METAL4_RESET" ] || [ ! -d "$APP_HOME" ] && return 0
  if [ -f "$SETTINGS" ] && grep -qx 'metal4=1' "$SETTINGS" 2>/dev/null; then
    ( cmd_set metal4 0 ) >/dev/null 2>&1 || return 0
    echo "$(date +%s) 1" > "$METAL4_RESET" 2>/dev/null || true
  else
    echo "$(date +%s) 0" > "$METAL4_RESET" 2>/dev/null || true
  fi
  return 0
}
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
# Wine에 따라 맞는 값이 다른 그래픽 설정: arm64로 바꿀 때 적어 두고, 돌아오면 그 값으로 되돌려요 (arm64에서 고른 dx=12 같은 값이
# 기본 Wine에 남지 않게). Wine을 바꿔 끼운 다음에만 불러서, 받기에 실패하면 아무것도 안 바뀌어요.
ARM64_SETTINGS="$APP_HOME/settings-before-arm64"
ARM64_SETTING_KEYS="engine dx metalfx raytracing fsr_metalfx dxmt_fps"
arm64_settings_now() { local k; echo "low_spec=$1"; for k in $ARM64_SETTING_KEYS; do echo "$k=$(setting "$k")"; done; }
arm64_settings() { # <바꾸기 전 Wine: none|arm64|x86_64>
  local k v low=0
  [ ! -f "$LOW_SPEC_SAVED" ] || low=1
  if runtime_arm64; then
    [ "$1" = x86_64 ] || return 0
    write_from "$ARM64_SETTINGS" arm64_settings_now "$low"
    return
  fi
  [ -f "$ARM64_SETTINGS" ] || return 0
  if [ "$1" = arm64 ]; then
    # 저사양 호환을 쓰는(쓰던) 중이면 그쪽이 맞춘 값은 건드리지 않아요
    ! grep -qx low_spec=1 "$ARM64_SETTINGS" || low=1
    while IFS='=' read -r k v; do
      case " $ARM64_SETTING_KEYS " in *" $k "*) ;; *) continue ;; esac
      if [ $low = 1 ]; then case " $LOW_SPEC_SET " in *" $k="*) continue ;; esac; fi
      [ "$v" != "$(setting "$k")" ] || continue
      ( cmd_set "$k" "$v" ) >/dev/null 2>&1 </dev/null && echo "wine_setting_restored=$k=$v" || true
    done < "$ARM64_SETTINGS"
  fi
  rm -f "$ARM64_SETTINGS"
}
runtime_swap() { # <새 wine 폴더>  쓰던 Wine을 새 것으로 바꿔 끼워요
  local new="$1" old="$APP_HOME/.runtime-old" fb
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
  [ ! -e "$KK_CACHE.old" ] || { rm -f "$SHADER_BUILT"; rm -rf "$KK_CACHE.old"; }   # 저장분을 버렸으면 다시 만들어야 하니 다음 판에 알려요
  # 바꾸기 전 Wine은 하나만 남겨 둬요 (업데이트 되돌리기). 판이 같거나 남은 공간이 5GB보다 적으면 지워요.
  fb="$(free_bytes "$APP_HOME" 2>/dev/null || echo 0)"; [[ "$fb" =~ ^[0-9]+$ ]] || fb=0
  if [ -x "$old/bin/wine" ] && [ "$(cat "$old/.silver-runtime" 2>/dev/null)" != "$(runtime_active)" ] && [ "$fb" -gt 5000000000 ]; then
    rm -rf "$WINE_PREV"; mv "$old" "$WINE_PREV" 2>/dev/null || rm -rf "$old"
    date +%s > "$RUNTIME_UPDATED"
  else
    rm -rf "$old"
  fi
}
# 새 Wine으로 바꾼 뒤 문제가 생기면 남겨 둔 이전 Wine(WINE_PREV)과 그 자리에서 맞바꿔요. 같은 종류(기본, 저사양, arm64)끼리만 해요:
# arm64와 기본 Wine은 Windows 환경을 따로 맞춰야 해서요. 되돌린 판은 RUNTIME_HOLD에 적어 두고 런처가 알아서 다시 깔지 않아요.
# 그보다 새 판이 나오면(런처 업데이트) 다시 평소처럼 바꿔요. 한 번 더 누르면 새 판으로 돌아가요.
WINE_PREV="$APP_HOME/wine-previous"
RUNTIME_HOLD="$APP_HOME/.runtime-hold"
RUNTIME_UPDATED="$APP_HOME/.runtime-updated"   # 마지막으로 Wine을 바꾼 때 (epoch)
runtime_flavor_read() { # <wine 폴더>  standard|lite|arm64|custom
  if [ -f "$1/.silver-custom" ]; then REPLY=custom; return 0; fi
  if has_line "$1/.silver-wine" 'arch=arm64'; then REPLY=arm64; return 0; fi
  first_line "$1/.silver-runtime"
  case "$REPLY" in *-lite) REPLY=lite ;; *) REPLY=standard ;; esac
}
runtime_flavor_of() { local REPLY; runtime_flavor_read "$1"; echo "$REPLY"; }
prev_runtime_read() { # 되돌릴 수 있는 이전 Wine 이름 (없으면 빈칸에 실패)
  local n f
  REPLY=""
  [ -x "$WINE_PREV/bin/wine" ] && [ -x "$WINE_DIR/bin/wine" ] || return 1
  first_line "$WINE_PREV/.silver-runtime"; n="$REPLY"; runtime_active_read
  [ -n "$n" ] && [ "$n" != "$REPLY" ] || { REPLY=""; return 1; }
  runtime_flavor_read "$WINE_PREV"; f="$REPLY"; runtime_flavor_read "$WINE_DIR"
  [ "$f" = "$REPLY" ] || { REPLY=""; return 1; }
  REPLY="$n"
}
prev_runtime() { local REPLY; prev_runtime_read || return 1; echo "$REPLY"; }
runtime_held() { local REPLY; [ -f "$RUNTIME_HOLD" ] || return 1; first_line "$RUNTIME_HOLD"; [ "$REPLY" = "$RUNTIME_NAME" ]; }
cmd_runtime_rollback() { # [--check]
  local pv cur tmp="$APP_HOME/.runtime-old"
  if [ "${1:-}" = --check ]; then echo "runtime_rollback=$(prev_runtime || true)"; return 0; fi
  pv="$(prev_runtime)" || die "되돌릴 이전 Wine이 없어요."
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요."
  cur="$(runtime_active)"
  say "Wine을 %s(으)로 되돌려요 (지금 %s)" "$pv" "$cur"
  prefix_stop
  ( snap_before_wine ) >/dev/null 2>&1 || true
  rm -rf "$tmp"
  mv "$WINE_DIR" "$tmp" || die "Wine을 바꾸지 못했어요."
  if ! mv "$WINE_PREV" "$WINE_DIR"; then mv "$tmp" "$WINE_DIR"; die "Wine을 바꾸지 못했어요."; fi
  mv "$tmp" "$WINE_PREV" || rm -rf "$tmp"
  date +%s > "$RUNTIME_UPDATED"
  # 이 런처 판의 기본 Wine에서 벗어났으면 그 판을 다시 깔지 않게 적어 두고, 돌아왔으면 지워요
  if [ "$pv" = "$RUNTIME_NAME" ]; then rm -f "$RUNTIME_HOLD"; else echo "$cur" > "$RUNTIME_HOLD"; fi
  runtime_activated
  [ ! -d "$DRIVE_C" ] || { WINEDLLOVERRIDES="mscoree,mshtml=" w wineboot -u >/dev/null 2>&1 || true; wserver -w 2>/dev/null || true; }
  echo "runtime_rolled=$pv"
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
runtime_outdated() {
  local REPLY
  [ -x "$WINE_DIR/bin/wine" ] && runtime_sha_ready && ! runtime_custom || return 1
  runtime_active_read
  [ "$REPLY" != "$RUNTIME_NAME" ] && ! runtime_held
}
# 실버 와인은 ACE 패치가 처음부터 들어 있어요: 폴더 맨 위 .silver-wine에 ace=builtin (한 줄에 key=value 하나,
# 모르는 key는 무시해요)
runtime_arm64() { local REPLY; kv_read "$WINE_DIR/.silver-wine" arch; [ "$REPLY" = arm64 ]; }   # 깔린 Wine이 arm64 시험판인가요
ace_builtin() { local REPLY; kv_read "$WINE_DIR/.silver-wine" ace; [ "$REPLY" = builtin ]; }

# 고른 런타임 종류(runtime_flavor)에 맞춰 RUNTIME_* 를 정해요. 저사양이 아직 없거나 arm64를 못 쓰는 맥이면 기본을 써요.
lite_ready() { [ -n "$LITE_TAG" ] && [ -n "$LITE_NAME" ] && [[ "$LITE_SHA256" =~ ^[0-9a-f]{64}$ ]]; }
arm64_ready() {
  local REPLY; macos_major_read
  [[ "$ARM64_SHA256" =~ ^[0-9a-f]{64}$ ]] && [ "$REPLY" -ge "$ARM64_MACOS_MIN" ]
}
runtime_select() {
  setting_read runtime_flavor
  if [ "$REPLY" = lite ] && lite_ready; then
    RUNTIME_TAG="$LITE_TAG"; RUNTIME_NAME="$LITE_NAME"; RUNTIME_SHA256="$LITE_SHA256"; RUNTIME_MB="$LITE_MB"
  elif [ "$REPLY" = arm64 ] && arm64_ready; then
    RUNTIME_TAG="$ARM64_TAG"; RUNTIME_NAME="$ARM64_NAME"; RUNTIME_SHA256="$ARM64_SHA256"; RUNTIME_MB="$ARM64_MB"
  fi
  RUNTIME_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
  RUNTIME_AUTH=0
  beta_runtime_select
  return 0
}
