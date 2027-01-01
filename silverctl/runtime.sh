# shellcheck shell=bash
# runtime: installing, swapping and rolling back Wine itself

cmd_install_runtime() { # [--stop-wine|--stop-game] [--from <tar.xz>]   Wine을 실버 와인 최신판으로 바꿔요 (--from: 직접 빌드한 꾸러미)
  local stop="" from="" tmp rc=0 cached="$CACHE_DIR/$RUNTIME_NAME.tar.xz" ok=0
  case "${1:-}" in --stop-wine|--stop-game) stop="${1#--stop-}"; shift ;; esac
  if [ "${1:-}" = --from ]; then from="${2:-}"; [ -f "$from" ] || die "런타임 파일이 없어요: %s" "$from"; fi
  runtime_change_ready "$stop"
  mkdir -p "$APP_HOME" "$CACHE_DIR"
  # 새 런타임은 데이터 폴더 안에서 풀어요. 데이터 폴더를 외장 디스크로 옮겼어도 마지막에 한 번에 바꿔 끼울 수 있어요.
  runtime_new_clear
  tmp="$(mktemp -d "$APP_HOME/.runtime-new.XXXXXX")"
  if [ -n "$from" ]; then
    cp "$from" "$tmp/rt.tar.xz" || { rm -rf "$tmp"; die "압축을 풀지 못했어요."; }
  elif [ -f "$cached" ] && [ "$(sha_of "$cached")" = "$RUNTIME_SHA256" ]; then
    note "받아 둔 런타임을 써요."; cp -c "$cached" "$tmp/rt.tar.xz" 2>/dev/null || cp "$cached" "$tmp/rt.tar.xz" || { rm -rf "$tmp"; die "압축을 풀지 못했어요."; }
  else
    runtime_sha_ready || { rm -rf "$tmp"; die "이 런처 판에는 Wine 런타임 체크섬이 아직 없어서 받을 수 없어요."; }
    say "Wine 런타임 받기 (약 %sMB)" "$RUNTIME_MB"
    local auth=""; [ "$RUNTIME_AUTH" = 1 ] && { auth="$(beta_auth_file)" || { rm -rf "$tmp"; die "베타 코드가 없어요. 설정 > 일반에서 넣어 주세요."; }; }
    download "$RUNTIME_URL" "$tmp/rt.tar.xz" "Wine 런타임" "$auth" || { rm -f "$auth"; rm -rf "$tmp"; die "런타임을 받지 못했어요."; }
    rm -f "$auth"
    [ "$(sha_of "$tmp/rt.tar.xz")" = "$RUNTIME_SHA256" ] || { rm -rf "$tmp"; die "런타임 체크섬이 맞지 않아요."; }
    cp "$tmp/rt.tar.xz" "$cached" || { missed "keep the Wine download"; rm -f "$cached"; }
  fi
  say "Wine 런타임 풀기"
  runtime_unpack "$tmp/rt.tar.xz" "$tmp/x" "$RUNTIME_NAME" "${from##*/}" || rc=$?   # lint: ok dies-in-or only with SILVER_CORE=only, for tests
  case $rc in 0) ;; 2) rm -rf "$tmp"; die "런타임 압축 안에 Wine이 없어요." ;; *) rm -rf "$tmp"; die "압축을 풀지 못했어요." ;; esac
  # 바꾸기 전에 켜 봐요: 이 맥에서 안 켜지는 Wine이면 쓰던 것을 건드리지 않고 여기서 멈춰요
  runtime_runs "$tmp/x/wine" || { rm -rf "$tmp"; die "새 Wine이 이 맥에서 켜지지 않아서 바꾸지 않았어요."; }
  if [ -x "$WINE_DIR/bin/wine" ] && runtime_works; then ok=1; fi
  ( snap_before_wine ) >/dev/null 2>&1 || missed "take a snapshot before the Wine change"   # 바꾼 뒤 안 켜지면 Windows 환경도 되돌릴 수 있게
  if grep -qx 'arch=arm64' "$tmp/x/wine/.silver-wine" 2>/dev/null; then
    prefix_save || { rm -rf "$tmp" "$ARM64_BK.new"; die "Windows 환경 설정을 백업하지 못해서 Wine을 바꾸지 않았어요."; }
  elif prefix_arm64; then
    runtime_mark prefix 0 arm64
    prefix_restore || { rm -rf "$tmp"; prefix_unrestore && rm -f "$RUNTIME_SWAP"; die "Wine을 바꾸지 못했어요."; }
  fi
  runtime_swap "$tmp/x/wine" $ok
  rm -rf "$tmp"
  runtime_finish
  runtime_arm64 || rm -rf "$ARM64_BK"   # 기본 Wine으로 다 돌아왔으면 떠 둔 건 필요 없어요
  rm -f "$RUNTIME_HOLD"   # 직접 다시 깔았으면 되돌려 둔 상태는 끝이에요
}
runtime_new_clear() { # 지난번에 끊기며 남은 것을 지워요 (표를 쥐고 있을 때만 불러요: 지금 쓰는 것은 없어요)
  # 끊긴 설치의 tar는 혼자 남아 몇 초 더 풀어서, 지우는 동안에도 파일이 생겨요 (맥 2026-12-28). 못 지운 건 다음 설치나 고치기가 지워요
  local i
  for i in 1 2 3; do rm -rf "$APP_HOME"/.runtime-new.* 2>/dev/null && break; sleep 0.5; done
  rm -f "$RUNTIME_SWAP".tmp.*
}
runtime_unpack() { # <꾸러미> <풀 폴더> <이름> [직접 고른 파일 이름]  Wine을 새 폴더에 풀고 이름표를 붙여요 (|| 앞에서 불러요: 1 못 풂, 2 Wine이 없음)
  if core_on; then
    CORE_FACTS=""; core_fact archive "$1"; core_fact folder "$2"; core_fact name "$3"; core_fact picked_file "${4-}"
    if core_do unpack-wine; then return 0; fi
  fi
  runtime_unpack_files "$@"
}
runtime_unpack_files() { # Swift 판: core/WineInstall.swift
  local REPLY name="$3" w="$2/wine"
  rm -rf "$2"; mkdir -p "$2" && tar -xJf "$1" -C "$2" 2>/dev/null || return 1
  [ -x "$w/bin/wine" ] || return 2
  xattr -dr com.apple.quarantine "$w" 2>/dev/null || true
  if [ -n "${4-}" ]; then   # 직접 빌드한 꾸러미: 꾸러미 자기 이름(.silver-wine의 name=)을 쓰고, 런처가 알아서 바꾸지 않아요
    kv_read "$w/.silver-wine" name || REPLY=""; name="${REPLY:-${4%.tar.*}}"
    echo "$4" > "$w/.silver-custom" || return 1
  fi
  echo "$name" > "$w/.silver-runtime" && echo dxmt > "$w/.silver-engine" || return 1
}

# Wine은 언제나 $WINE_DIR 하나예요. 새 판이 나오면 그 자리에서 바꾸고, 예전 것은 남기지 않아요.
runtime_active_read() { first_line "$WINE_DIR/.silver-runtime" "${1-}"; }   # [없을 때 값]
runtime_active() { local REPLY; runtime_active_read; [ -z "$REPLY" ] || echo "$REPLY"; }
runtime_migrate() { # 예전 판은 그래픽 백업을 engines/ 아래에 뒀어요
  [ -x "$WINE_DIR/bin/wine" ] || return 0
  if [ -d "$ENGINE_DIR/dxmt-backup" ] && [ ! -d "$GFX_BK" ]; then mkdir -p "$WINE_DIR/.silver"; mv "$ENGINE_DIR/dxmt-backup" "$GFX_BK" || missed "move the old graphics backup"; fi
  return 0
}
# Metal 4는 0.4.2부터 기본 꺼짐인데, 그 전에 켜 둔 사람(예전 기본값이 켜짐)은 settings.conf에 metal4=1이 남아 계속 켜져 있어요.
# 이 맥의 GPU 멈춤 네 번(12/15-12/19)이 전부 Metal 4의 명령 시간 초과였고, #16(프레임 생성이 멈춤)도 Metal 4를 끄니 나았어요.
# 그래서 한 번만 꺼요: 표시 파일에 그때 시각과 원래 값을 남기고, 그 뒤에 사용자가 다시 켜면 그대로 둬요.
METAL4_RESET="$APP_HOME/.metal4-reset"   # "<때> <원래 값 1|0>"
settings_migrate() {
  [ -e "$METAL4_RESET" ] || [ ! -d "$APP_HOME" ] && return 0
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
  [ -e "$KK_CACHE" ] || return 0   # 끊긴 바꾸기가 이미 치워 뒀으면 그대로 둬요
  rm -rf "$KK_CACHE.old"
  if [ -s "$WINE_DIR/$KK_DRIVER" ] && cmp -s "$WINE_DIR/$KK_DRIVER" "$1/$KK_DRIVER"; then return 0; fi
  mv "$KK_CACHE" "$KK_CACHE.old" 2>/dev/null || rm -rf "$KK_CACHE"
}
kk_restore() { # 새 Wine을 못 끼워서 쓰던 Wine이 남았으면 치워 둔 저장분도 도로 둬요
  [ -e "$KK_CACHE" ] || [ ! -e "$KK_CACHE.old" ] || mv "$KK_CACHE.old" "$KK_CACHE" 2>/dev/null || missed "put the arm64 shader cache back"
}
# Wine에 따라 맞는 값이 다른 그래픽 설정: arm64로 바꿀 때 적어 두고, 돌아오면 그 값으로 되돌려요 (arm64에서 고른 dx=12 같은 값이
# 기본 Wine에 남지 않게). Wine을 바꿔 끼운 다음에만 불러서, 받기에 실패하면 아무것도 안 바뀌어요.
ARM64_SETTINGS="$APP_HOME/settings-before-arm64"
ARM64_SETTING_KEYS="engine dx metalfx raytracing fsr_metalfx dxmt_fps"
arm64_settings_now() { local k; echo "low_spec=$1"; for k in $ARM64_SETTING_KEYS; do echo "$k=$(setting "$k")"; done; }
arm64_settings() { # <바꾸기 전 Wine: none|arm64|x86_64>
  local k v low=0 bad=0
  [ ! -f "$LOW_SPEC_SAVED" ] || low=1
  if runtime_arm64; then
    [ "$1" = x86_64 ] || return 0
    write_from "$ARM64_SETTINGS" arm64_settings_now "$low"
    return
  fi
  [ -f "$ARM64_SETTINGS" ] || return 0
  if [ "$1" = arm64 ]; then
    # 저사양 모드을 쓰는(쓰던) 중이면 그쪽이 맞춘 값은 건드리지 않아요
    ! grep -qx low_spec=1 "$ARM64_SETTINGS" || low=1
    while IFS='=' read -r k v; do
      case " $ARM64_SETTING_KEYS " in *" $k "*) ;; *) continue ;; esac
      if [ $low = 1 ]; then case " $LOW_SPEC_SET " in *" $k="*) continue ;; esac; fi
      [ "$v" != "$(setting "$k")" ] || continue
      if ( cmd_set "$k" "$v" ) >/dev/null 2>&1 </dev/null; then echo "wine_setting_restored=$k=$v"; else missed "set $k back to '$v' after arm64"; bad=1; fi
    done < "$ARM64_SETTINGS"
    [ $bad = 0 ] || warn "설정을 되돌리지 못했어요 (저장 공간이 모자랄 수 있어요)."
  fi
  rm -f "$ARM64_SETTINGS"
}
# Wine 바꾸기는 어디서 끊겨도(강제 종료, 전원, 디스크) 다음 명령이 이어서 정리해요. 어디까지 했는지를 RUNTIME_SWAP에 적어요:
#   prefix  Windows 환경을 새 Wine 종류에 맞게 되돌리는 중 → 하던 것을 물려요
#   swap    이름을 바꾸는 중: 쓰던 Wine은 RUNTIME_OLD, 그다음 WINE_PREV에 있어요 → Wine이 없으면 쓰던 것을 제자리로
#   fit     새 Wine이 들어갔고 확인이 남았어요 → 다음 게임시작이나 고치기가 확인하고, 안 돌면 이전 Wine으로 돌아가요
#   return  새 Wine이 안 돌아서 이전 Wine으로 돌아가는 중 → 마저 돌아가요
# 여섯째가 1이면 사람이 되돌리는 중이에요: 공간이 모자라도 바꾸기 전 Wine을 남겨요 (한 번 더 누르면 새 판으로 돌아갈 수 있어야 해요).
# 넷째와 다섯째는 바꾸고 있는 명령의 <pid> <스크립트 이름>: 표를 못 쓴 채(디스크가 가득 참) 바꾸는 중이어도 그 명령이 살아 있으면 건드리지 않아요.
# 셋째 값은 바꾸기 전 Wine의 종류(none, arm64, x86_64), 둘째 값은 바꾸기 전 Wine이 이 맥에서 돌았으면 1이에요: 전에도 안 돌았으면 새 Wine 탓이 아니라서 되돌리지 않아요.
RUNTIME_OLD="$APP_HOME/.runtime-old"
RUNTIME_KEEP=0 RUNTIME_OWNER=""
runtime_mark() { runtime_note "$@" || die "Wine을 바꾸지 못했어요."; }
runtime_note() { # <단계> <1|0> <바꾸기 전 종류>
  echo "$1 $2 $3 ${RUNTIME_OWNER:-$$ ${SELF##*/}} $RUNTIME_KEEP" | write_file "$RUNTIME_SWAP"
}
runtime_arch_was() { if runtime_arm64; then echo arm64; elif [ -x "$WINE_DIR/bin/wine" ]; then echo x86_64; else echo none; fi; }
runtime_runs() { # <wine 폴더>  이 Wine이 켜지나요 (Windows 환경은 안 봐요). 처음 켜는 Wine은 Rosetta가 번역하느라 느려요
  local WINE_DIR="$1"
  [ -x "$WINE_DIR/bin/wine" ] && timed 120 w --version >/dev/null 2>&1
}
runtime_works() { # 지금 Wine이 지금 Windows 환경에서 Windows 프로그램을 켤 수 있나요
  runtime_runs "$WINE_DIR" || return 1
  [ -d "$DRIVE_C" ] || return 0
  prefix_ok && WINEDLLOVERRIDES="mscoree,mshtml=" timed 120 w cmd /c exit >/dev/null 2>&1
}
runtime_checked() { # 켜 보고 Wine을 끈 채로 끝내요 (남은 wineserver는 몇 초 떠 있어서 바로 뒤의 명령이 막혀요). 한 번 실패로 안 돈다고 하지 않아요: 느린 첫 실행이나 바쁜 맥일 수 있어서 Wine을 끄고 한 번 더 봐요
  local rc=0
  runtime_works || { prefix_stop; runtime_works; } || rc=1
  prefix_stop
  return $rc
}
runtime_swap() { # <새 wine 폴더> <바꾸기 전 Wine이 돌았으면 1>  쓰던 Wine을 새 것으로 바꿔 끼우고, 쓰던 것은 WINE_PREV에 둬요
  local new="$1" ok="$2" was
  change_must install-runtime
  was="$(runtime_arch_was)"
  [ ! -d "$WINE_DIR" ] || prefix_stop
  if core_on; then
    runtime_core_facts; core_fact new "$new"; core_fact old_ran "$ok"; core_fact old_kind "$was"
    if core_do swap-wine; then return 0; fi
  fi
  runtime_swap_files "$new" "$ok" "$was"
}
# 아래 *_files는 core/WineSwap.swift와 짝이에요. 이름만 바꾸고 지워요. 어디서 끊겨도, Swift 판이 하다 만 데서도, 처음부터 다시 부르면 끝나요
runtime_core_facts() { CORE_FACTS=""; core_fact owner "${RUNTIME_OWNER:-$$ ${SELF##*/}}"; core_fact keep "$RUNTIME_KEEP"; }
runtime_swap_files() { # <새 wine 폴더> <바꾸기 전 Wine이 돌았으면 1> <바꾸기 전 종류>
  local first=1
  if [ -d "$1" ]; then
    # Wine이 없고 쓰던 것만 옆에 있으면 이름을 바꾸다 끊긴 거예요: 하나뿐인 Wine일 수 있어서 지우지 않아요
    if [ ! -d "$WINE_DIR" ] && [ -d "$RUNTIME_OLD" ]; then first=0; else rm -rf "$RUNTIME_OLD"; fi
    runtime_mark swap "$2" "$3"
    [ $first = 0 ] || kk_retire "$1"
    if [ -d "$WINE_DIR" ]; then
      mv "$WINE_DIR" "$RUNTIME_OLD" || { prefix_unrestore || true; kk_restore; rm -f "$RUNTIME_SWAP"; die "Wine을 바꾸지 못했어요."; }
    fi
    mv "$1" "$WINE_DIR" || missed "put the new Wine in place"
  fi
  if [ ! -d "$WINE_DIR" ]; then
    [ ! -d "$RUNTIME_OLD" ] || mv "$RUNTIME_OLD" "$WINE_DIR" || missed "put the old Wine back"
    prefix_unrestore || true; kk_restore; [ ! -d "$WINE_DIR" ] || rm -f "$RUNTIME_SWAP"
    die "Wine을 바꾸지 못했어요."
  fi
  runtime_mark fit "$2" "$3"
}
runtime_keep_old() { # <바꾸기 전 Wine이 돌았으면 1>  새 Wine이 들어간 다음 치워 둔 것을 정리해요
  if core_on; then runtime_core_facts; core_fact old_ran "$1"; if core_do keep-old-wine; then return 0; fi; fi
  runtime_keep_old_files "$1"
}
runtime_keep_old_files() {
  [ ! -e "$KK_CACHE.old" ] || { rm -f "$SHADER_BUILT"; rm -rf "$KK_CACHE.old"; }   # 저장분을 버렸으면 다시 만들어야 하니 다음 판에 알려요
  [ -d "$RUNTIME_OLD" ] || return 0
  # 돌지 않던 Wine으로 멀쩡한 이전 Wine을 덮지 않아요
  if [ "$1" = 1 ] || [ ! -x "$WINE_PREV/bin/wine" ]; then
    rm -rf "$WINE_PREV"
    date +%s 2>/dev/null > "$RUNTIME_UPDATED" || true   # 옮기기 전에 적어요: 옮긴 다음 끊기면 다시 불러도 여기까지 안 와요
    mv "$RUNTIME_OLD" "$WINE_PREV" 2>/dev/null || rm -rf "$RUNTIME_OLD"
  else rm -rf "$RUNTIME_OLD"; fi
}
runtime_end() { # 새 Wine이 도는 걸 봤어요: 이전 Wine은 하나만 남기고(업데이트 되돌리기) 바꾸기를 끝내요. 판이 같거나 남은 공간이 5GB보다 적으면 그것도 지워요
  local fb low=0
  fb="$(free_bytes "$APP_HOME" 2>/dev/null || echo 0)"; [[ "$fb" =~ ^[0-9]+$ ]] || fb=0
  [ "$fb" -gt 5000000000 ] || low=1
  if core_on; then runtime_core_facts; core_fact low_space $low; if core_do end-wine-swap; then return 0; fi; fi
  runtime_end_files $low
}
runtime_end_files() { # <공간이 모자라면 1>
  local REPLY name drop="$APP_HOME/.runtime-new.drop"   # 지우다 끊긴 반쪽을 이전 Wine으로 알지 않게 이름부터 바꿔요 (남으면 다음 설치도 치워요)
  runtime_active_read; name="$REPLY"
  rm -rf "$drop"
  first_line "$WINE_PREV/.silver-runtime"
  if [ "$REPLY" = "$name" ] || { [ "$RUNTIME_KEEP" != 1 ] && [ "$1" = 1 ]; }; then
    [ ! -d "$WINE_PREV" ] || mv "$WINE_PREV" "$drop" || missed "remove the Wine from before"
    rm -rf "$drop"
  fi
  # 이 판이 제대로 돌았으니 전에 미뤄 둔 표시가 있으면 지워요 (다시 깔다 끊긴 걸 고치기가 마저 끝냈을 때)
  first_line "$RUNTIME_HOLD"
  if [ "$REPLY" = "$name" ]; then rm -f "$RUNTIME_HOLD"; fi
  prefix_restored
  rm -f "$RUNTIME_SWAP"
}
runtime_finish() { # RUNTIME_SWAP이 fit일 때: 새 Wine에 Windows 환경을 맞추고 확인해요. 안 돌면 이전 Wine으로 돌아가고 멈춰요
  local bad st ok was keep
  read -r st ok was _ _ keep < "$RUNTIME_SWAP" || return 0
  [ "$st" = fit ] || return 0
  [ "$keep" != 1 ] || RUNTIME_KEEP=1
  runtime_note fit "$ok" "$was" || true   # 끊긴 걸 이어받았으면 이제 내가 하는 중이에요
  runtime_keep_old "$ok"
  arm64_settings "$was" || true   # 엔진을 다시 넣는 runtime_activated보다 먼저
  runtime_activated
  # 돌아갈 Wine이 없으면(정리하기로 지웠으면) 되돌릴 수 없으니 확인을 끝내요: 남겨 두면 게임시작이 매번 여기서 멈춰요. 고치기는 스스로 다시 봐요
  if [ "$ok" = 1 ] && [ -x "$WINE_PREV/bin/wine" ] && ! runtime_checked; then
    bad="$(runtime_active)"
    runtime_return
    die "새 Wine(%s)이 제대로 돌지 않아서 쓰던 Wine(%s)으로 되돌렸어요." "$bad" "$(runtime_active)"
  fi
  runtime_end
}
runtime_settle() { # [go]  끊긴 Wine 바꾸기가 있으면 마저 끝내요 (새 Wine이 안 돌면 이전 Wine으로). 그래도 못 끝냈으면 멈춰요. go: 멈추지 않아요 (다시 깔기와 고치기)
  local REPLY held=$CHANGE_MINE
  [ -f "$RUNTIME_SWAP" ] || return 0
  change_must runtime
  first_line "$RUNTIME_SWAP"; APART_RC=0
  # 미리 켜 둔 실행기는 꺼서 비워요. 게임 중이거나 받는 중이면 확인은 다음에 해요
  if wine_idle; then
    apart runtime_recover
    first_line "$RUNTIME_SWAP"
    case "$REPLY" in fit*) [ ! -x "$WINE_DIR/bin/wine" ] || apart runtime_finish ;; esac
  else case "$REPLY" in fit*) [ "$held" = 1 ] || change_end; return 0 ;; esac; fi
  if [ -f "$RUNTIME_SWAP" ] && [ "${1:-}" != go ]; then
    [ $APART_RC = 0 ] || exit 1   # 까닭은 안에서 이미 말했어요
    die "Wine을 바꾸지 못했어요."
  fi
  rm -f "$SILVER_DIED"
  [ "$held" = 1 ] || change_end
}
runtime_change_ready() { # [wine|game: 무엇까지 꺼도 되나요, wine_may_stop]  Wine을 바꾸기 전에: 비었는지 보고, 끊긴 바꾸기를 먼저 끝내요 (안 그러면 그 기록과 남겨 둔 멀쩡한 Wine을 덮어써요)
  if ! wine_idle; then
    wine_may_stop "${1:-}" || die "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요."
    wine_stop_used
  fi
  runtime_settle go
  if ! prefix_arm64; then prefix_restored; fi   # 끝내지 못한 바꾸기가 비켜 둔 arm64 환경: 남겨 두면 끊겼을 때 다른 Wine 밑에 들어가요
}
runtime_return() { # 안 도는 Wine을 빼고 WINE_PREV를 도로 끼워요
  local was
  [ -x "$WINE_PREV/bin/wine" ] || die "되돌릴 이전 Wine이 없어요."
  warn "새 Wine이 제대로 돌지 않아서 이전 Wine으로 되돌려요."
  prefix_stop
  write_from "$RUNTIME_HOLD" runtime_active || missed "note the Wine not to install again"   # 앱이 같은 판을 알아서 다시 깔지 않게
  was="$(runtime_arch_was)"
  runtime_mark return 0 "$was"
  # 끊긴 걸 마저 되돌리는 것과 같은 일이에요 (Swift 판은 기록을 fit으로 바꾸고 끝나요. 아래에서 지워요)
  if core_on && { runtime_core_facts; core_fact wine_running 0; core_do recover-wine; }; then :; else runtime_return_files; fi
  arm64_settings "$was" || true
  runtime_activated
  rm -f "$RUNTIME_SWAP"
  echo "runtime_returned=$(runtime_active)"
}
runtime_return_files() { # 이름만 바꿔요. 어디서 끊겨도 다시 부르면 끝나요
  if [ -d "$WINE_DIR" ] && [ -d "$WINE_PREV" ]; then
    # 다른 종류로 돌아가면 Windows 환경도 그 종류로: 비켜 둔 arm64 환경을 도로 두거나, 떠 둔 기본 환경을 되돌려요
    prefix_unrestore || die "Wine을 바꾸지 못했어요."
    if ! has_line "$WINE_PREV/.silver-wine" 'arch=arm64'; then prefix_restore || die "Wine을 바꾸지 못했어요."; fi
    kk_retire "$WINE_PREV"
    rm -rf "$RUNTIME_OLD"
    mv "$WINE_DIR" "$RUNTIME_OLD" || die "Wine을 바꾸지 못했어요."
  fi
  [ -d "$WINE_DIR" ] || mv "$WINE_PREV" "$WINE_DIR" || die "Wine을 바꾸지 못했어요."
  prefix_restored
  rm -rf "$RUNTIME_OLD" "$KK_CACHE.old"
}
runtime_guard() { # main이 불러요: Wine을 바꾸다 끊겼으면 정리해요. 프로그램을 띄우지 않고 봐요 (status가 몇 초마다 지나가요)
  local REPLY=swap
  if [ -f "$RUNTIME_SWAP" ]; then first_line "$RUNTIME_SWAP"
  # 기록을 안 남기던 예전 판에서 끊긴 것: Wine이 없고 쓰던 것만 옆에 있어요
  elif [ -d "$WINE_DIR" ] || [ ! -d "$RUNTIME_OLD" ]; then return 0; fi
  case "$REPLY" in fit*) return 0 ;; esac
  ! change_live && change_begin guard || return 0
  # "- -": 정리만 하고 가요. 내 번호를 적으면 내가 끝날 때까지 다른 명령이 막혀요 (winecfg는 몇 분씩 떠 있어요)
  ( RUNTIME_OWNER="- -"; runtime_recover ) >/dev/null 2>&1 || true
  rm -f "$SILVER_DIED"
  change_end
}
runtime_recover() {
  local CORE_FACTS=""
  ! change_marked || return 0
  if core_on; then
    runtime_core_facts; core_flag wine_running wine_running
    if core_do recover-wine; then return 0; fi
  fi
  runtime_recover_files
}
runtime_recover_files() {   # Swift 판: core/WineSwap.swift
  local st ok was keep
  first_line "$RUNTIME_SWAP" "swap 1 none"; read -r st ok was _ _ keep <<< "$REPLY"; [ "$keep" != 1 ] || RUNTIME_KEEP=1   # 기다리는 사이 다른 명령이 정리했을 수 있어서 다시 읽어요
  case "$st" in
    prefix) wine_running || { prefix_unrestore && rm -f "$RUNTIME_SWAP"; } ;;
    return) wine_running || { runtime_return_files; runtime_mark fit 0 "$was"; } ;;
    swap)   # 새 Wine이 안 들어갔으면 Windows 환경도 하기 전으로
      if [ -d "$WINE_DIR" ] && [ -d "$RUNTIME_OLD" ]; then runtime_mark fit "$ok" "$was"; return 0; fi   # 새 Wine까지 들어갔어요
      [ -d "$WINE_DIR" ] || [ ! -d "$RUNTIME_OLD" ] || mv "$RUNTIME_OLD" "$WINE_DIR" || return 1   # 기록을 둬야 다음 명령이 다시 해요
      wine_running || { kk_restore; prefix_unrestore && rm -f "$RUNTIME_SWAP"; } ;;
    fit) ;;
    *) rm -f "$RUNTIME_SWAP" ;;
  esac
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
cmd_runtime_rollback() { # [--check | --stop-wine | --stop-game]
  local pv cur was ok=0 stop=""
  if [ "${1:-}" = --check ]; then echo "runtime_rollback=$(prev_runtime || true)"; return 0; fi
  case "${1:-}" in --stop-wine|--stop-game) stop="${1#--stop-}" ;; esac
  RUNTIME_KEEP=1; was="$(runtime_active)"
  runtime_change_ready "$stop"
  cur="$(runtime_active)"
  if [ "$cur" != "$was" ]; then echo "runtime_rolled=$cur"; return 0; fi   # 끊긴 바꾸기를 끝내면서 이미 돌아갔어요
  pv="$(prev_runtime)" || die "되돌릴 이전 Wine이 없어요."
  say "Wine을 %s(으)로 되돌려요 (지금 %s)" "$pv" "$cur"
  runtime_runs "$WINE_PREV" || die "이전 Wine이 켜지지 않아서 바꾸지 않았어요."
  if runtime_works; then ok=1; fi
  ( snap_before_wine ) >/dev/null 2>&1 || missed "take a snapshot before the Wine change"
  # 이 런처 판의 기본 Wine에서 벗어나면 그 판을 다시 깔지 않게 적어 두고, 돌아오면 지워요. 바꾸기 전에 해요: 끊겨도 앱이 다시 깔지 않게
  if [ "$pv" = "$RUNTIME_NAME" ]; then rm -f "$RUNTIME_HOLD"; else echo "$cur" > "$RUNTIME_HOLD"; fi
  runtime_swap "$WINE_PREV" $ok
  runtime_finish
  echo "runtime_rolled=$pv"
}
runtime_activated() {
  prefix_wow || true
  echo "runtime_name=$(runtime_active)"   # 앱이 읽는 줄 (아래 줄은 사람이 보는 글이라 언어마다 달라요)
  note "Wine: %s (%s)" "$(runtime_active)" "$(timed 120 w --version 2>/dev/null || echo '버전 확인 실패')"
  # 새 런타임은 DXMT 그대로예요. D3DMetal을 쓰는 설정이면 바로 다시 넣어요 (그때 Windows 환경도 맞춰요).
  # (arm64 Wine에는 D3DMetal을 넣을 수 없어서 Windows 환경만 맞춰요)
  if ! runtime_arm64 && [ "$(setting engine)" = d3dmetal ] && [ -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then
    say "Windows 환경을 새 Wine에 맞추기"; engine_apply d3dmetal
  elif [ -d "$DRIVE_C" ]; then
    say "Windows 환경을 새 Wine에 맞추기"; prefix_fit
  fi
  if [ -d "$DRIVE_C" ]; then wine_settle 2>/dev/null; fi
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
