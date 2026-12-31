# shellcheck shell=bash
# recovery: force quit and repair

# 강제 종료 단추: 게임, 공식 실행기, 이 런처의 Wine을 모두 꺼요. wineserver -k로 먼저 정리하고, 5초 안에 안 꺼진 것
# (멈춘 게임, wineserver가 먼저 없어진 뒤 남은 .exe)은 이 런처의 Wine으로 확인된 것만 KILL로 꺼요. 다른 Wine은 건드리지 않아요.
stop_left() { local lw; wine_running || launcher_ours || { lw="$(wine_pids_lsof both)"; [ -n "$(game_pids_wine "$lw")" ]; }; }   # 이 런처의 Wine이 아직 도나요 (다른 Wine의 게임은 안 쳐요)
cmd_stop() {
  local i p lw
  prefix_free
  if pid_file_alive "$PREFIX_MAKING"; then setup_note "force quit while the Windows environment was still being made"; fi
  { mkdir -p "$PLAY_DIR" && date +%s > "$STOP_FLAG"; } 2>/dev/null || true
  launcher_resume; rm -f "$WARM_FLAG"
  [ -x "$WINE_DIR/bin/wineserver" ] && { timed 10 wserver -k 2>/dev/null || true; }
  for i in 1 2 3 4 5 6 7 8 9 10; do { wine_running || game_up || launcher_up; } || break; sleep 0.5; done
  if wine_running || game_up; then
    lw="$(wine_pids_lsof both)"
    for p in $lw $(game_pids_wine "$lw"); do kill -KILL "$p" 2>/dev/null || true; done
    for i in 1 2 3 4 5 6; do { wine_running || game_up; } || break; sleep 0.5; done
  fi
  launcher_up && launcher_signal KILL
  wine_orphans_kill
  rm -f "$PAUSED_FLAG"
  for i in 1 2 3 4 5 6; do PROC_AT=-9; stop_left || break; sleep 0.5; done
  if stop_left; then die "Wine 프로세스 일부가 꺼지지 않았어요. 잠시 뒤에 다시 해 보고, 그래도 안 되면 맥을 다시 시동해 주세요."; fi
  note "Wine 프로세스를 모두 껐어요."
}
repair_wine() { # Wine을 다시 깔아요. 그것도 안 되면(인터넷이 없거나 받은 Wine이 안 켜지면) 남겨 둔 이전 Wine으로 돌아가요
  warn "Wine이 제대로 돌지 않아서 다시 깔아요."
  apart cmd_install_runtime
  [ $APART_RC != 0 ] || return 0
  { runtime_runs "$WINE_PREV" && [ "$(runtime_flavor_of "$WINE_PREV")" = "$(runtime_flavor_of "$WINE_DIR")" ]; } || exit 1
  rm -f "$SILVER_DIED"
  warn "Wine을 다시 깔지 못해서 이전 Wine으로 되돌려요."
  runtime_return
}
repair_fit() { # Windows 환경, 레지스트리 설정, 그래픽 파일을 지금 Wine에 다시 맞춰요
  local eng
  say "Windows 환경 다시 맞추기"
  if prefix_ok && [ ! -f "$PREFIX_PENDING" ]; then
    rm -f "$APPLIED" "$TRANSLATOR_TRIED"   # 적어 둔 값과 상관없이 설정을 모두 다시 쓰고, Apple 번역기도 다시 켜 봐요
    reg_add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win10
    apply_settings
    prefix_bring_back   # 지난번에 다 못 옮긴 파일이 있으면
  else
    cmd_init_prefix
  fi
  eng="$(setting engine)"
  if [ "$eng" = d3dmetal ] && [ ! -d "$ENGINE_DIR/d3dmetal/external/D3DMetal.framework" ]; then
    warn "D3DMetal이 없어서 DXMT(DX11 전용)로 둬요. UE5 DX12 게임에는 GPTK가 필요해요."
    eng=dxmt; engine_auto_dxmt
  fi
  say "그래픽 파일 다시 넣기"
  engine_refit "$eng"
}
# 고치기 단추: 런처 쪽 상태만 처음처럼 맞춰요. 게임 파일은 건드리지 않아요 (게임 파일 검사는 공식 실행기 몫이에요).
#   남은 Wine 프로세스와 표시 파일 정리 → Wine이 안 켜지면 다시 깔기 → 환경과 설정, 그래픽 파일 다시 맞추기 → Windows 프로그램이 켜지는지 확인
cmd_repair() {
  local i rc
  home_missing && die "데이터 폴더가 있는 디스크가 연결되어 있지 않아요: %s" "$(readlink "$APP_HOME")"
  prefix_free
  game_up && die "게임을 끈 뒤에 고쳐 주세요."
  launcher_downloading && die "게임을 받는 중이에요. 다 받은 뒤에 고쳐 주세요."
  say "남은 Wine 프로세스 끄기"
  launcher_kill
  [ -x "$WINE_DIR/bin/wineserver" ] && { timed 10 wserver -k 2>/dev/null || true; }
  for i in 1 2 3 4 5 6 7 8 9 10; do wine_running || break; sleep 0.5; done
  wine_orphans_kill
  rm -f "$SHOW_FLAG" "$WARM_FLAG" "$PAUSED_FLAG" "$PLAY_STARTING" "$LAUNCHER_STALE"
  runtime_new_clear
  runtime_settle go
  if ! runtime_runs "$WINE_DIR"; then repair_wine; fi
  apart repair_fit; rc=$APART_RC
  if runtime_checked; then
    [ $rc = 0 ] || exit 1   # Wine은 괜찮아요. 까닭은 안에서 이미 말했어요 (디스크가 가득 참 같은)
  elif runtime_custom; then   # 직접 깐 Wine은 켜지기만 하면 바꾸지 않아요
    die "Windows 환경을 만들지 못했어요. 로그: %s/wineboot.log" "$LOG_DIR"
  else
    rm -f "$SILVER_DIED"
    repair_wine; repair_fit
    runtime_checked || die "Windows 환경을 만들지 못했어요. 로그: %s/wineboot.log" "$LOG_DIR"
  fi
  # 실행 파일 위치: 직접 고른 게 아니면 다시 찾아요
  if [ -d "$DRIVE_C" ] && ! grep -qx 'manual=1' "$APP_HOME/exes.conf" 2>/dev/null; then
    rm -f "$APP_HOME/exes.conf"; EXES_WHY=repair find_exes >/dev/null || true
  fi
  echo "repair=done engine=$(engine_current) runtime=$(runtime_active)"
}
