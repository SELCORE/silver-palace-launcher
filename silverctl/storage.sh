# shellcheck shell=bash
# storage: cleanup and uninstall

CLEAN_ITEMS="logs runtime temp crashes update"
clean_paths() { # <항목> → 지울 경로 (한 줄에 하나)
  case "$1" in
    logs) log_candidates ;;   # 아직 쓰는 로그와 알리고 있는 멈춤 보고서는 빼요
    runtime) # 받아 둔 압축 파일, 예전 판이 쉬게 둔 다른 Wine, 따로 받던 ACE 모듈, 끊긴 설치가 남긴 임시 폴더
      find "$CACHE_DIR" -maxdepth 1 -type f \( -name '*.tar.xz' -o -name '*.tar.gz' \) 2>/dev/null || true
      ls -d "$RUNTIMES_DIR" "$ENGINE_DIR/ace" "$APP_HOME"/.runtime-new.* "$APP_HOME/.runtime-old" "$WINE_PREV" 2>/dev/null || true ;;
    temp) ls -d "$DRIVE_C"/users/*/AppData/Local/Temp/* "$DRIVE_C"/users/*/Temp/* "$DRIVE_C"/windows/temp/* \
            "$INSTALLER_DIR" 2>/dev/null ;;
    crashes) ue_crash_globs; ls -d "$DRIVE_C"/users/*/AppData/Local/CrashDumps/* 2>/dev/null ;;
    update) [ -d "$UPDATE_DIR" ] && echo "$UPDATE_DIR" ;;
  esac
  return 0
}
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
  [ "$(basename "$real")" = "$APP_HOME_NAME" ] || die "데이터 폴더 이름이 예상과 달라서 지우지 않았어요: %s" "$real"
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
      "$APP_HOME/accounts" "$APP_HOME/low-spec.saved" "$APP_HOME/low-spec.fsrmark" "$APP_HOME/shader-backups" "${SNAP_DIR:?}" "${SNAP_JOURNAL:?}" "${ENGINE_AUTO:?}" \
      "${WINE_PREV:?}" "${RUNTIME_HOLD:?}" "${RUNTIME_UPDATED:?}" "${ARM64_SETTINGS:?}"   # 저장한 로그인은 게임과 같이 남기지 않아요
    note "게임과 공식 실행기는 여기에 남겨 뒀어요: %s" "$PREFIX"
    echo "uninstalled=keep-game"
  fi
}
