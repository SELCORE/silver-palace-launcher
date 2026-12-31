# shellcheck shell=bash
# engine: D3DMetal / DXMT: get, import, put into Wine

# dxmt: 런타임 기본(D3D11만). d3dmetal: Apple GPTK의 D3DMetal(D3D11 + D3D12). UE5 게임은 대부분 DX12가 기본이라 d3dmetal이 필요해요.
gptk_find() {
  local c
  # 다운로드 폴더는 보지 않아요 (macOS가 런처를 새로 받을 때마다 폴더 접근 권한을 다시 물어요). 디스크 이미지는 사용자가 골라요.
  for c in /Volumes/Evaluation\ environment\ for\ Windows\ games*; do
    [ -e "$c" ] && { echo "$c"; return; }
  done
}
gptk_put() { # <GPTK의 wine 폴더> <가져올 곳>
  local d f n
  for d in x86_64-windows x86_64-unix; do
    for f in "$1/$d"/*; do [ -e "$f" ] || [ -L "$f" ] || continue; n="$(basename "$f")"; cp -P "$f" "$2/$d/${n/nvngx-on-metalfx/nvngx}" || return 1; done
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
  # 디스크가 가득 차면 반쪽을 남기지 않아요: 폴더만 있어도 받아 둔 걸로 알아요
  if ! { ditto "$fw" "$out/external/D3DMetal.framework" && cp "$lib/external/libd3dshared.dylib" "$out/external/" && gptk_put "$lib/wine" "$out" && echo "$ver" > "$out/VERSION"; }; then
    rm -rf "$out"; [ -z "$mnt" ] || hdiutil detach "$mnt" >/dev/null || true
    die "그래픽 파일을 바꾸지 못했어요. 저장 공간을 확인해 주세요."
  fi
  if crossarch_in "$lib"; then crossarch_take "$lib" || true; fi   # 4.0 베타 4부터: arm64 Wine에서 쓸 수 있는 번역기도 챙겨 둬요
  [ -n "$mnt" ] && hdiutil detach "$mnt" >/dev/null
  # 이미 D3DMetal로 쓰던 중이면 새 판을 바로 넣어요. 게임이나 공식 실행기가 떠 있으면 다음 게임시작 때 넣어요 (engine_apply).
  if [ "$(engine_current)" = d3dmetal ] && d3dmetal_stale; then
    if game_up; then touch "$LAUNCHER_STALE"
    else
      launcher_renew
      launcher_up || engine_apply d3dmetal
    fi
    note "D3DMetal %s 를 가져왔어요." "$ver"
    d3dmetal_hint "$ver"
    return 0
  fi
  # D3DMetal이 없어서 런처가 DXMT로 바꿔 뒀던 거면 D3DMetal로 되돌려요. 파일은 다음 게임시작 때 engine_apply가 넣어요.
  if [ -f "$ENGINE_AUTO" ] && [ "$(setting engine)" = dxmt ]; then cmd_set engine d3dmetal >/dev/null; note "D3DMetal %s 를 가져왔어요." "$ver"
  else note "D3DMetal %s 를 가져왔어요. 지금 엔진: %s → ./silverctl.sh engine d3dmetal" "$ver" "$(engine_current)"; fi
  d3dmetal_hint "$ver"
}
# D3DMetal 4(GPTK 4.0 베타)가 기본이에요. macOS 27부터 돌아서, 그 맥에서 3을 가져오면 알려요.
D3DMETAL_MIN_MACOS=27
# d3dmetal_pick <4|3>: 그 판의 D3DMETAL_* 값을 정해요. 이 맥에서 받을 수 없으면(체크섬 없음, macOS가 낮음) 거짓
d3dmetal_pick() {
  local v t a s l m o REPLY
  while read -r v t a s l m o; do
    [ "$v" = "$1" ] || continue
    D3DMETAL_ARCHIVE="$a"; D3DMETAL_SHA256="$s"; D3DMETAL_LICENSE_SHA256="$l"; D3DMETAL_MB="$m"
    D3DMETAL_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$t/$a"
    D3DMETAL_LICENSE_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$t/License.rtf"
    macos_major_read
    [[ "$s" =~ ^[0-9a-f]{64}$ ]] && [[ "$l" =~ ^[0-9a-f]{64}$ ]] && [ "$REPLY" -ge "$o" ]
    return
  done <<< "$D3DMETAL_RELEASES"
  return 1
}
# 이 맥에서 받을 수 있는 판 (쉼표로)
d3dmetal_dl_list_read() { local v; REPLY=""; for v in 4 3; do if d3dmetal_pick "$v"; then REPLY="${REPLY:+$REPLY,}$v"; fi; done; }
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
    mv "$f.part" "$f" || die "Apple 사용권을 받지 못했어요."
  fi
  echo "$f"
}
d3dmetal_ver_arg() { case "${1:-}" in 3|4) echo "$1" ;; "") d3dmetal_default_ver ;; *) die "D3DMetal 판은 4 또는 3" ;; esac; }
cmd_d3dmetal_license() { local f; f="$(d3dmetal_license_file "$(d3dmetal_ver_arg "${1:-}")")"; textutil -convert txt -stdout "$f"; }
# 올려 둔 GPTK 압축을 받아서(받아 둔 게 있으면 그걸 써요) 부른 쪽의 tmp 폴더에 풀어요: $tmp/x. 사용권 파일은 lic. tmp는 부른 쪽이 지워요
gptk_unpack() { # <판>
  local cached
  # || exit 1: d3dmetal_fetch가 || 앞에서 불러서 set -e가 꺼져 있어요. 사용권을 못 받았으면 D3DMetal도 받지 않아요
  lic="$(d3dmetal_license_file "$1")" || exit 1
  d3dmetal_pick "$1" || true
  cached="$CACHE_DIR/$D3DMETAL_ARCHIVE"
  mkdir -p "$APP_HOME" "$CACHE_DIR"; rm -rf "$APP_HOME"/.d3dmetal-new.*
  tmp="$(mktemp -d "$APP_HOME/.d3dmetal-new.XXXXXX")"
  if [ -f "$cached" ] && [ "$(sha_of "$cached")" = "$D3DMETAL_SHA256" ]; then
    note "받아 둔 D3DMetal을 써요."
  else
    say "D3DMetal 받기 (약 %sMB)" "$D3DMETAL_MB"
    download "$D3DMETAL_URL" "$tmp/d.tar.xz" "D3DMetal" || { rm -rf "$tmp"; die "D3DMetal을 받지 못했어요."; }
    [ "$(sha_of "$tmp/d.tar.xz")" = "$D3DMETAL_SHA256" ] || { rm -rf "$tmp"; die "D3DMetal 체크섬이 맞지 않아요."; }
    mv "$tmp/d.tar.xz" "$cached" || { rm -rf "$tmp"; die "D3DMetal을 받지 못했어요."; }
  fi
  mkdir -p "$tmp/x"
  tar -xJf "$cached" -C "$tmp/x" || { rm -rf "$tmp"; die "압축을 풀지 못했어요."; }
  xattr -dr com.apple.quarantine "$tmp/x" 2>/dev/null || true
}
cmd_get_d3dmetal() { # --accept [4|3]   그 판을 받아서 가져와요 (이미 받아 둔 압축이 있으면 그걸 써요)
  local tmp="" lic="" ver f
  [ "${1:-}" = --accept ] || die "Apple 사용권에 동의해야 D3DMetal을 받을 수 있어요."
  ver="$(d3dmetal_ver_arg "${2:-}")" || exit 1
  gptk_unpack "$ver"
  ( D3DMETAL_NO_HINT=1 cmd_gptk_import "$tmp/x" ) || { rm -rf "$tmp"; exit 1; }   # Apple 서명 확인은 가져오기가 해요
  touch "$ENGINE_DIR/d3dmetal/.chosen"   # 설정에서 고른 판: 3이어도 4로 올리라고 권하지 않아요
  cp "$lic" "$ENGINE_DIR/d3dmetal/License.rtf" || missed "keep the D3DMetal license next to it"
  for f in "$tmp/x"/*.rtf; do [ ! -f "$f" ] || cp "$f" "$ENGINE_DIR/d3dmetal/" || missed "keep $(basename "$f") from D3DMetal"; done
  echo "$D3DMETAL_LICENSE_SHA256" > "$ENGINE_DIR/d3dmetal/.license-accepted"
  rm -rf "$tmp"
}
# D3DMetal을 끝까지 가져왔나요: 가져오다 끊기면 폴더만 있고 VERSION(맨 끝에 써요)이 없어요
d3dmetal_have() { [ -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ] && [ -s "$ENGINE_DIR/d3dmetal/VERSION" ]; }
# 준비를 마칠 때: D3DMetal이 없으면 DXMT로 두고(직접 고른 DXMT는 표시 없이 그대로), 고른 엔진을 Wine에 넣어요
engine_settle() {
  runtime_arm64 || d3dmetal_have || [ "$(setting engine)" = dxmt ] || { warn "D3DMetal이 없어서 DXMT(DX11 전용)로 둬요. UE5 DX12 게임에는 GPTK가 필요해요."; engine_auto_dxmt; }
  engine_apply "$(setting engine)"
}
# 처음 준비할 때 D3DMetal까지 받아요 (앱에서 Apple 사용권에 동의했을 때만 불러요). 예전에는 설치가 끝난 뒤 설정 > 그래픽에서 따로
# 받아야 했고, 안 받으면 화면이 깨지는 DXMT로 켜졌어요. 못 받아도 설치는 이어 가요: 첫 화면의 DXMT 배너에서 다시 받을 수 있어요.
d3dmetal_fetch() {
  local l REPLY
  if runtime_arm64 || d3dmetal_have; then return 0; fi
  [ "$(setting engine)" != dxmt ] || [ -f "$ENGINE_AUTO" ] || return 0   # DXMT를 직접 골랐어요
  d3dmetal_dl_list_read; [ -n "$REPLY" ] || return 0                     # 이 macOS에서 받을 수 있는 판이 없어요
  # 오류 줄은 주의로 바꿔요: 설치는 이어지는데 앱이 실패로 보여 주지 않게
  ( cmd_get_d3dmetal --accept ) 2>&1 | while IFS= read -r l; do printf '%s\n' "${l/#오류: /주의: }"; done || warn "D3DMetal을 가져오지 못했어요."
  rm -f "$SILVER_DIED" 2>/dev/null || true   # 여기서 끝난 게 아니에요: 뒤의 실패를 가리지 않게
}
d3dmetal_hint() { # <버전>
  [ -z "${D3DMETAL_NO_HINT:-}" ] || return 0
  local M; M="$(macos_version)"; M="${M%%.*}"
  [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -ge $D3DMETAL_MIN_MACOS ] || return 0
  [[ "${1%%.*}" =~ ^[0-9]+$ ]] && [ "${1%%.*}" -lt 4 ] || return 0
  warn "D3DMetal 4.0 베타를 권해요. Apple에서 4.0 베타를 받아 다시 가져와 주세요."
}
# 고른 게 아니라 D3DMetal 파일이 없어서 런처가 DXMT로 바꾼 표시 (앱이 배너로 알려요). 엔진을 직접 고르면 지워요.
ENGINE_AUTO="$APP_HOME/.engine-auto"
engine_auto_dxmt() { cmd_set engine dxmt >/dev/null; date +%s > "$ENGINE_AUTO" 2>/dev/null || true; }
# 게임이 DXMT로 그려질 까닭: auto(D3DMetal이 없어서 런처가 바꿈) missing(설정은 D3DMetal인데 파일이 없음) chosen(직접 고름)
# arm64(이 Wine은 늘 DXMT). D3DMetal로 그려지거나 다음 게임시작 때 저절로 맞춰지면 빈칸
dxmt_why_read() {
  REPLY=""
  [ -x "$WINE_DIR/bin/wine" ] || return 0
  if runtime_arm64; then REPLY=arm64; return 0; fi
  setting_read engine
  if [ "$REPLY" = dxmt ]; then if [ -f "$ENGINE_AUTO" ]; then REPLY=auto; else REPLY=chosen; fi
  elif [ ! -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then REPLY=missing
  else REPLY=""; fi
}
engine_current_read() { first_line "$WINE_DIR/.silver-engine" none; }
engine_current() { local REPLY; engine_current_read; [ -z "$REPLY" ] || echo "$REPLY"; }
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
          if cp -P "$GFX_BK/$d/$f" "$lw/$d/$f"; then got=0; else missed "put $f back into Wine"; fi
        fi
      done
    done
  done
  return $got
}
gfx_put() { # <x86_64-windows와 x86_64-unix가 든 폴더>  그 안의 파일을 Wine에 넣어요. 하나라도 못 넣으면 멈춰요
  local d f
  for d in x86_64-windows x86_64-unix; do
    for f in "$1/$d"/*; do
      { [ -e "$f" ] || [ -L "$f" ]; } || continue
      cp -P "$f" "$WINE_DIR/lib/wine/$d/" || die "그래픽 파일을 바꾸지 못했어요. 저장 공간을 확인해 주세요."
    done
  done
}
engine_apply() { # <d3dmetal|dxmt> [force]  force: 같은 엔진이어도 파일을 다시 넣어요 (고치기)
  local want="$1" cur lw="$WINE_DIR/lib/wine" bk="$GFX_BK" f
  change_must engine
  # arm64 Wine은 자기 그래픽 파일만 써요. 고른 엔진은 설정에 그대로 남아서 기본 Wine으로 돌아가면 다시 들어가요.
  runtime_arm64 && return 0
  cur="$(engine_current)"
  # 새로 가져온 D3DMetal은 공식 실행기와 게임이 꺼져 있을 때만 넣어요 (떠 있는 Wine이 쓰는 파일을 바꾸지 않게)
  if [ "$cur" = "$want" ] && [ "${2:-}" != force ] && ! { [ "$want" = d3dmetal ] && d3dmetal_stale && ! launcher_up && ! game_up; }; then
    # 예전 판이 d3d9까지 지운 D3DMetal 설치를 여기서 고쳐요 (게임 시작·실행기 열기 때마다 지나가요)
    if [ "$cur" = d3dmetal ] && gfx_keep_wine; then prefix_fit; fi
    return 0
  fi
  # 바꾸는 동안에는 엔진 이름을 지워 둬요: 중간에 끊기면 반씩 섞인 파일이 남는데, 이름이 없으면 다음 게임시작이나 고치기가 다시 넣어요
  case "$want" in
    d3dmetal)
      [ -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ] || die "D3DMetal이 없어요. 먼저 ./silverctl.sh gptk-import"
      if [ ! -d "$bk" ]; then   # 런타임 기본(DXMT) 파일을 한 번 떠 둬요
        rm -rf "$bk.new"; mkdir -p "$bk.new/x86_64-windows" "$bk.new/x86_64-unix"
        while read -r f; do cp -P "$lw/$f" "$bk.new/$f" || die "그래픽 파일을 바꾸지 못했어요. 저장 공간을 확인해 주세요."; done < <(gfx_files "$lw")
        mv "$bk.new" "$bk" || die "그래픽 파일을 바꾸지 못했어요. 저장 공간을 확인해 주세요."   # 다 뜬 다음에 이름을 붙여요: 뜨다 끊긴 것을 원래 파일로 믿지 않게
      fi
      rm -f "$WINE_DIR/.silver-engine"
      while read -r f; do rm -f "$lw/$f"; done < <(gfx_files "$lw")
      gfx_put "$ENGINE_DIR/d3dmetal"
      rm -rf "$WINE_DIR/lib/external/D3DMetal.framework"
      { ditto "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" "$WINE_DIR/lib/external/D3DMetal.framework" \
        && cp "$ENGINE_DIR/d3dmetal/external/libd3dshared.dylib" "$WINE_DIR/lib/external/"; } || die "그래픽 파일을 바꾸지 못했어요. 저장 공간을 확인해 주세요."
      gfx_keep_wine || true ;;
    dxmt)
      [ -d "$bk" ] || die "원래 그래픽 파일 백업이 없어요. ./silverctl.sh install-runtime 으로 런타임을 다시 깔아 주세요."
      rm -f "$WINE_DIR/.silver-engine"
      while read -r f; do rm -f "$lw/$f"; done < <(gfx_files "$lw")
      gfx_put "$bk"
      rm -rf "$WINE_DIR/lib/external/D3DMetal.framework" "$WINE_DIR/lib/external/libd3dshared.dylib" ;;
    *) die "엔진은 d3dmetal 또는 dxmt" ;;
  esac
  echo "$want" > "$WINE_DIR/.silver-engine"
  # 시스템 폴더에 남은 예전 그래픽 DLL이 이기지 않도록 Wine 기본 DLL로 다시 깔아요
  prefix_fit
}
engine_refit() { # <d3dmetal|dxmt>  그래픽 파일을 다시 넣고 Windows 환경을 맞춰요 (고치기와 스냅샷 되돌리기)
  # D3DMetal은 가져온 파일로 늘 다시 덮어써요. DXMT는 런타임 원래 파일이라 바꿔 둔 적이 있을 때만 되돌려요.
  # (DXMT 원래 파일 백업이 있을 때만: 없으면 지금 파일을 원래 파일로 잘못 떠 둘 수 있어요)
  if [ "$1" = d3dmetal ] && [ -d "$GFX_BK" ]; then engine_apply d3dmetal force   # 시스템 폴더 DLL도 다시 깔아요 (wineboot -u)
  else engine_apply "$1"; prefix_fit; fi
}
cmd_engine() {
  need_wine
  if [ -z "${1:-}" ]; then echo "engine=$(engine_current) (설정: $(setting engine))"; return; fi
  engine_apply "$1"; cmd_set engine "$1" >/dev/null; note "엔진: %s" "$1"
}
