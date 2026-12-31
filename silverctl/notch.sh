# shellcheck shell=bash
# notch: the game below a MacBook's notch

# 노치 아래에 게임 표시 (설정 notch_fit, 기본 0): 노치가 있는 맥북에서 게임은 노치 양옆 줄까지 써서 위쪽 가운데가 가려져요. 켜 두면
# 게임하는 동안만 화면을 가로, 선명도, 주사율은 같고 높이만 노치 아래까지인 모드로 바꿔요 (1800x1169 -> 1800x1125). 앱에 든 spnotch가
# 바꾸고, 떠 있는 동안만 그 모드예요: 꺼지거나 튕겨도 macOS가 원래대로 돌려놔요.
# Wine은 켜질 때의 화면 크기를 기억해요: 이미 뜬 Wine 밑에서 바꾸면 게임이 반쪽 해상도로 그려졌어요 (맥 2026-12-14). 그래서 이 런처의
# Wine이 다 꺼진 때에만 바꾸고, 미리 켜 둔 공식 실행기는 껐다가 새로 켜요. 게임 중에 스위치를 바꿔도 다음 게임시작부터예요.
NOTCH_PID="$PLAY_DIR/notch.pid"
NOTCH_SAID="$PLAY_DIR/notch-said"     # spnotch hold가 한 말: "ok 1800x1125" 또는 "no"
NOTCH_WINE="$PLAY_DIR/notch-wine"     # 지금 떠 있는 Wine이 노치 아래 모드에서 켜졌어요 (화면이 돌아온 뒤에도 남아 있으면 새로 켜야 해요)
NOTCH_FULL_SIZE="$PLAY_DIR/notch-full" # 바꾸기 전의 화면 (SILVER_DISPLAY 그대로)
NOTCH_START="$PLAY_DIR/notch-start"   # 지금 이 모드로 게임을 켜는 중인 게임시작의 pid
NOTCH_GRACE=60                        # 게임시작이 화면을 바꾸고 감시꾼이 붙을 때까지 이만큼(초)은 아무도 안 보고 있어도 둬요
notch_bin() { local b="$SELF_DIR/spnotch"; [ -x "$b" ] && echo "$b"; }
notch_on() { pid_file_runs "$NOTCH_PID" "hold $NOTCH_PID"; }
notch_starting() { pid_file_runs "$NOTCH_START" "${SELF##*/}"; }
notch_wine_end() { # 다른 화면 모드에서 켜진 Wine을 꺼요 (게임이 없을 때만 불러요)
  local i
  PROC_AT=-9   # 조금 전에 본 목록 말고 지금을 봐요
  if wine_running; then
    if launcher_downloading; then return 1; fi
    cmd_launcher_quit >/dev/null 2>&1 || missed "quit the official launcher for the notch switch"
    for i in $(seq 20); do wine_running || break; sleep 0.5; done
    if wine_running; then return 1; fi
  fi
  rm -f "$NOTCH_WINE"
}
notch_begin() { # 게임시작이 해상도를 맞추고 Wine을 켜기 전에 불러요. 못 바꿔도 게임은 그대로 켜요
  local b want=0 i
  mkdir -p "$PLAY_DIR"
  notch_unsize   # 감시꾼이 다시 켜는 게임은 지난 판의 줄인 크기를 물려받아요
  echo $$ > "$NOTCH_START"   # 앞 판의 감시꾼이 이제 끝나도 이 게임시작의 화면은 두게
  if notch_on; then
    if [ "$(setting notch_fit)" = 1 ]; then
      notch_size || true
      # 이미 바뀐 화면이라 앱이 넘긴 크기도 줄어든 크기예요: 원래 크기는 바꿀 때 적어 둔 것으로
      if [ -n "${NOTCH_FULL:-}" ] && [ -s "$NOTCH_FULL_SIZE" ]; then NOTCH_FULL="$(cat "$NOTCH_FULL_SIZE")"; export NOTCH_FULL; fi
      return 0
    fi
    notch_end
  elif [ "$(setting notch_fit)" = 1 ] && b="$(notch_bin)" && [[ "$(timed 5 "$b" info 2>/dev/null || true)" == notch=1* ]]; then want=1; fi
  if [ $want = 1 ] || [ -f "$NOTCH_WINE" ]; then
    if ! notch_wine_end; then
      if [ $want = 1 ]; then note "공식 실행기가 아직 켜져 있어서 이번에는 노치 아래로 맞추지 않았어요."; fi
      return 0
    fi
  fi
  [ $want = 1 ] || return 0
  rm -f "$NOTCH_SAID"
  nohup "$b" hold "$NOTCH_PID" </dev/null > "$NOTCH_SAID" 2>/dev/null &
  echo $! > "$NOTCH_PID"
  disown 2>/dev/null || true   # 같은 실행에서 도로 끄면 bash가 "Terminated: 15" 줄을 찍어요 (맥)
  for i in $(seq 50); do [ ! -s "$NOTCH_SAID" ] || break; sleep 0.1; done
  if ! notch_size; then notch_end; note "화면을 노치 아래로 맞추지 못해서 원래 화면으로 켜요."; return 0; fi
  echo "${NOTCH_FULL:-}" > "$NOTCH_FULL_SIZE"
  : > "$NOTCH_WINE"
  sleep 1   # 화면이 새 모드로 자리 잡을 시간
}
notch_size() { # 앱이 넘긴 화면 크기를 노치 아래 크기로 바꿔요: 게임 해상도 맞추기(display_auto_apply)가 이 값을 봐요
  local ok size
  read -r ok size 2>/dev/null < "$NOTCH_SAID" || true
  [ "${ok:-}" = ok ] && [[ "${size:-}" =~ ^[0-9]+x[0-9]+$ ]] || return 1
  if [[ "${SILVER_DISPLAY:-}" == *@* ]]; then export NOTCH_FULL="$SILVER_DISPLAY" SILVER_DISPLAY="$size@${SILVER_DISPLAY##*@}"; fi
}
notch_unsize() { if [ -n "${NOTCH_FULL:-}" ]; then export SILVER_DISPLAY="$NOTCH_FULL"; unset NOTCH_FULL; fi; }
notch_end() { # 화면을 원래대로
  notch_unsize
  [ -f "$NOTCH_PID" ] || return 0
  pid_file_kill "$NOTCH_PID" "hold $NOTCH_PID"
  rm -f "$NOTCH_PID"
}
notch_watch_end() { if ! notch_starting; then notch_end; fi; }   # 감시꾼이 물러날 때: 그새 다른 게임시작이 쓰고 있으면 둬요
notch_leave() { if ! game_up; then notch_end; fi; }   # 게임이 안 켜졌거나 꺼졌으면
notch_stale() { # 게임도 감시꾼도 없는데 남은 모드 (게임시작이나 감시꾼이 도중에 죽었어요)
  local t
  [ -f "$NOTCH_PID" ] || return 0
  if game_up || play_starting || notch_starting || watch_alive; then return 0; fi
  t="$(stat -f%m "$NOTCH_PID" 2>/dev/null || echo 0)"
  if [ $(( $(date +%s) - t )) -ge "$NOTCH_GRACE" ]; then notch_end; fi
}
