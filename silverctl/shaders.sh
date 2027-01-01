# shellcheck shell=bash
# shaders: shader caches and warming them up

# 게임을 처음 켜거나 게임·Wine·그래픽 변환기·macOS가 바뀐 뒤 첫 판은 셰이더를 다시 만드느라 몇 분 동안 끊겨요. 고장으로 보이지 않게
# 그 판 동안 셰이더 저장분(macOS 캐시 폴더의 d3dm/dxmt, arm64 Wine의 KosmicKrisp)이 얼마나 커지는지 10초마다 재서 앱에 알려요.
# 다 만들었는지는 알 수 없어서 퍼센트는 없어요: 지난 1분 동안 SHADER_QUIET_KB보다 덜 커지면 '잦아들었다'고 봐요 (창이 뜨고 2분 뒤부터).
SHADER_BUILT="$APP_HOME/shader-built"   # 셰이더를 만들어 둔 때의 shader_warm_key
SHADER_PREP="$PLAY_DIR/shader-prep"     # "<때> <building|settled> <저장분 KB> <이 판에서 늘어난 KB> <지난 1분에 늘어난 KB> <오래 걸리는 첫 준비 0/1>"
SHADER_QUIET_KB=1024
shader_kb() {
  local c r d=(); c="$(shader_cache_root)"
  if [ -n "$c" ]; then for r in $SHADER_RELS; do [ -d "$c/$r" ] && d+=("$c/$r"); done; fi
  [ ! -d "$KK_CACHE" ] || d+=("$KK_CACHE")
  if [ ${#d[@]} -gt 0 ]; then kb_of "${d[@]}"; else echo 0; fi
}
shader_prep_due() { # 이번 판에 셰이더를 새로 만들 것 같나요
  local k; k="$(shader_warm_key)"
  # 이 기능이 생기기 전부터 하던 사람: 이미 논 기록이 있고 데우기 쪽 기록이 지금 값이면 만들어 둔 걸로 봐요
  if [ ! -f "$SHADER_BUILT" ] && [ -s "$PLAY_LOG" ] && [ "$(cat "$SHADER_WARM_FILE" 2>/dev/null)" = "$k" ]; then echo "$k" > "$SHADER_BUILT"; fi
  [ "$(cat "$SHADER_BUILT" 2>/dev/null)" != "$k" ]
}
shader_built_mark() { shader_warm_key > "$SHADER_BUILT" 2>/dev/null || true; }
# arm64 Wine의 DX12는 첫 준비가 훨씬 길어요 (맥 12/21: 24분, 저장분 1.4GB). 저장분이 아직 작으면 앱이 그렇게 알려 주고,
# 잦아들기 전에 끈 판은 다 만든 걸로 치지 않아서 다음 판에도 알려요.
KK_FULL_KB=1000000
shader_long() { runtime_arm64 && [ "$(setting dx)" != 11 ] && [ "$(kb_of "$KK_CACHE")" -lt $KK_FULL_KB ]; }
# 그래픽 엔진이 게임 셰이더를 번역해 둔 캐시는 프리픽스 밖, macOS 사용자 캐시 폴더(getconf DARWIN_USER_CACHE_DIR)에 있어요
# (맥 2026-12-19): d3dm/<게임 exe>/shaders.cache/MTLGPUFamilyApple*/ (D3DMetal, 약 700MB), dxmt/<게임 exe>/ (DXMT),
# app.mach9/dxmt/<게임 exe>/ (arm64 Wine의 DXMT). 같은 폴더에 다른 앱 캐시도 있어서 게임 exe 폴더만 정확히 골라요.
# Apple Metal 드라이버 캐시(<번들 id>.<exe>/com.apple.metal)는 macOS 업데이트마다 새로 만들어져서 담지 않아요.
# 캐시는 GPU 세대와 D3DMetal/DXMT 판에 묶여 있어서, 다른 맥이나 다른 판의 캐시는 엔진이 알아서 버리고 새로 만들어요.
SHADER_EXE="SilverPalaceClient-Win64-Shipping.exe"
SHADER_RELS="d3dm/$SHADER_EXE dxmt/$SHADER_EXE app.mach9/dxmt/$SHADER_EXE"
SHADER_BK_DIR="$APP_HOME/shader-backups"
SHADER_BK_KEEP=2
shader_tag() { local g c; g="$(game_version)"; c="$(mac_chip | tr -cd 'A-Za-z0-9')"; echo "v${g:-unknown}_${c:-mac}" | tr -c 'A-Za-z0-9._\n-' '_'; }
shader_cache_root() { { getconf DARWIN_USER_CACHE_DIR 2>/dev/null || true; } | sed 's:/*$::'; }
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
      mv "$f.part" "$f" || { rm -f "$f.part"; die "셰이더 캐시를 묶지 못했어요."; }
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
        { mkdir -p "$(dirname "$c/$r")" && rm -rf "${c:?}/$r" && mv "$tmp/$r" "$c/$r"; } || { rm -rf "$tmp"; die "셰이더 캐시를 풀지 못했어요."; }
        n=$((n + 1))
      done
      rm -rf "$tmp"
      [ "$n" -gt 0 ] || die "묶음 안에 게임 셰이더 캐시가 없어요."
      echo "shader_restored=$n" ;;
    clear)   # 지금 캐시를 다 지워요 (런처 안 백업은 그대로). 다음 게임시작부터 다시 만들어져요
      game_up && die "게임을 끈 뒤에 해 주세요. 게임이 캐시 파일을 쓰는 중이에요."
      for r in $SHADER_RELS; do rm -rf "${c:?}/$r"; done
      rm -rf "$KK_CACHE" "$KK_CACHE.old"; rm -f "$SHADER_BUILT"
      echo "shader_cleared=1" ;;
    *) die "shader-cache 뒤에 info, backup, restore, import, clear 가운데 하나를 주세요." ;;
  esac
}
# 업데이트(게임 패치, Wine, D3DMetal, macOS) 뒤 첫 판은 그래픽 엔진이 셰이더를 다시 번역하느라 끊기고, 그 무렵 GPU 멈춤도 잦았어요
# (12/20 경고 화면 멈춤: 셰이더 변형 한도 줄 바로 뒤). 그래서 게임을 타이틀까지만 한 번 켰다가 스스로 닫게 해서 캐시를 채워 둬요.
# 보통 게임시작과 똑같이 숨긴 공식 실행기가 켜요 (설정, tpshell 값, 실행 확인 값 처리 모두 그대로예요). 로그인은 하지 않아요.
# 이 판은 플레이 시간과 FPS 기록에 넣지 않아요. 앱은 설정 shader_warm을 따라요: ask(기본) 물어봐요, auto 전원이 꽂혀 있으면 알아서, off.
SHADER_WARM_FILE="$APP_HOME/shader-warm"   # 마지막으로 데운(또는 게임 창까지 켠) 때의 "<게임>|<Wine>|<엔진>|<D3DMetal>|<macOS 빌드>"
WARM_RUN="$PLAY_DIR/warm-run"              # 데우는 중인 silverctl pid
SHADER_WARM_SECS=100                       # 게임 창이 뜬 뒤 타이틀에 두는 시간 (초)
shader_warm_key_read() {
  local gv rt en
  game_version_read; gv="$REPLY"; runtime_active_read; rt="$REPLY"; engine_current_read; en="$REPLY"
  first_line "$ENGINE_DIR/d3dmetal/VERSION" -
  macos_load; REPLY="$gv|$rt|$en|$REPLY|$MACOS_B"
}
shader_warm_key() { local REPLY; shader_warm_key_read; echo "$REPLY"; }
shader_warm_mark() { mkdir -p "$APP_HOME"; shader_warm_key > "$SHADER_WARM_FILE"; }
# 참: 지난번 뒤로 바뀐 게 있어요. 기록이 없으면 지금 값을 적고 거짓이에요 (이미 하던 사람에게 처음부터 묻지 않게)
shader_warm_due() {
  local REPLY k
  game_version_read; [ -n "$REPLY" ] || return 1
  exe_read game; [ -f "$REPLY" ] || return 1
  if [ ! -f "$SHADER_WARM_FILE" ]; then shader_warm_mark 2>/dev/null; return 1; fi
  shader_warm_key_read; k="$REPLY"; first_line "$SHADER_WARM_FILE"
  [ "$REPLY" != "$k" ]
}
warm_running() { pid_file_runs "$WARM_RUN" shader-warm; }
cmd_shader_warm() { # [--skip]  --skip: 이번 업데이트는 데우지 않고 넘겨요
  local i r=0
  if [ "${1:-}" = --skip ]; then shader_warm_mark; echo "shader_warm=skipped"; return 0; fi
  need_prefix
  game_up && die "게임이 켜져 있어요."
  launcher_downloading && die "공식 실행기가 받는 중이에요. 다 받은 뒤에 해 주세요."
  [ -f "$(exe_of game)" ] || die "게임이 아직 없어요."
  mkdir -p "$PLAY_DIR"; echo $$ > "$WARM_RUN"; trap '_rc=$?; rm -f "$WARM_RUN"; silver_report $_rc' EXIT
  say "셰이더 미리 데우기: 게임을 타이틀까지만 켜요"
  ( cmd_play ) || r=$?
  change_end   # 이제 게임이 떠 있어서 다른 명령이 Wine을 못 바꿔요. 계속 쥐면 핫픽스 뒤에 감시꾼이 게임을 다시 켜지 못해요
  [ $r = 0 ] || die "게임이 켜지지 않아서 셰이더를 데우지 못했어요."
  for i in $(seq 40); do { [ -f "$GAMEWIN_FLAG" ] || ! game_up; } && break; [ $((i % 5)) = 0 ] && gamewin_now && : > "$GAMEWIN_FLAG"; sleep 3; done
  game_up || die "게임이 타이틀 전에 꺼졌어요."
  for ((i = 1; i <= SHADER_WARM_SECS; i++)); do
    game_up || break
    [ $((i % 10)) = 1 ] && progress "$((i * 100 / SHADER_WARM_SECS))" "타이틀에서 셰이더를 만드는 중 (%s/%s초)" "$i" "$SHADER_WARM_SECS"
    sleep 1
  done
  if game_up; then
    say "게임 닫기"
    spwin /closegame >/dev/null 2>&1 || true
    for i in $(seq 40); do game_up || break; sleep 1; done
    if game_up; then ( cmd_stop ) >/dev/null 2>&1 || missed "stop the game after warming the shaders"; fi
  fi
  shader_warm_mark; if ! shader_long; then shader_built_mark; fi
  echo "shader_warm=done"
}
