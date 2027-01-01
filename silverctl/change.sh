# shellcheck shell=bash
# change: only one command at a time may change Wine or the Windows environment

# Wine이나 Windows 환경을 바꾸는 명령은 한 번에 하나만 돌아요. 두 번 누르거나 앱과 터미널에서 같이 부르면 서로의 파일을 지웠어요
# (install-runtime 둘이 겹치면 나중 것이 먼저 것의 푸는 폴더를 지워요). 표는 데이터 폴더 옆에 둬요: 옮기거나 지우는 명령도 쥐니까요.
# 안에는 "<pid> <스크립트 이름> <명령>". 쥔 채로 죽어도(강제 종료, 전원) 다음 명령이 알아보고 치워요.
CHANGE_LOCK="$APP_HOME.changing"
RUNTIME_SWAP="$APP_HOME/.runtime-swap"   # Wine 바꾸기를 어디까지 했는지 (runtime.sh가 써요)
CHANGE_MINE=0
SILVER_AT_END=change_end
pid_runs() { # <pid> <명령줄에 있어야 할 글자>  번호만 보면 맥을 다시 켠 뒤 같은 번호를 받은 다른 프로그램을 우리 것으로 알아요
  local line
  [[ "$1" =~ ^[0-9]+$ ]] && kill -0 "$1" 2>/dev/null || return 1
  IFS= read -r line < <(exec ps -p "$1" -o command= 2>/dev/null) || return 1
  case "$line" in *"$2"*) return 0 ;; esac
  return 1
}
pid_file_runs() { local REPLY; first_line "$1"; pid_runs "$REPLY" "$2"; }   # <pid 파일> <명령>  그 안의 번호가 지금도 우리의 그 명령인가요
pid_file_lost() { # <pid 파일> <명령>  같은 명령이 또 켜져서 그쪽이 맡았나요. 내 번호가 그대로면 프로그램을 띄우지 않아요
  local REPLY; first_line "$1"
  [ -n "$REPLY" ] && [ "$REPLY" != "$$" ] && pid_runs "$REPLY" "$2"
}
pid_file_kill() { # <pid 파일> <명령>  우리가 띄운 그 명령일 때만 꺼요
  local REPLY; first_line "$1"
  if pid_runs "$REPLY" " $2"; then kill "$REPLY" 2>/dev/null || true; fi
}
change_live() { # 다른 명령이 지금 바꾸는 중인가요
  local p s c
  ! change_marked || return 0
  [ -f "$CHANGE_LOCK" ] || return 1
  read -r p s c 2>/dev/null < "$CHANGE_LOCK" || return 1
  [ "$p" != "$$" ] && pid_runs "$p" "$s"
}
change_marked() { # 표를 못 쓴 채 Wine을 바꾸는 중인 다른 명령이 있나요 (Wine 바꾸기 기록의 넷째 칸부터 <pid> <스크립트 이름>, runtime.sh)
  local p="" s=""
  [ -f "$RUNTIME_SWAP" ] || return 1
  read -r _ _ _ p s _ 2>/dev/null < "$RUNTIME_SWAP" || true
  [ -n "$s" ] && [ "$p" != "$$" ] && pid_runs "$p" "$s"
}
change_short() { # 표를 쥔 명령이 게임 설정만 고치는 짧은 것인가요: 그러면 거절하지 않고 기다려요
  local c=""; read -r _ _ c 2>/dev/null < "$CHANGE_LOCK" || true
  case "$c" in perf-mode|low-spec|preset|config-restore|power-switch|mac-check) return 0 ;; esac
  return 1
}
change_begin() { # <명령>  1: 다른 명령이 바꾸는 중이에요
  local me="$CHANGE_LOCK.$$" fix="$CHANGE_LOCK.fix" i
  [ "$CHANGE_MINE" = 0 ] || return 0
  ! change_marked || return 1
  # 표를 못 쓰면(디스크가 가득 참) 그냥 해요: 지우기와 고치기까지 막으면 빠져나올 길이 없어요
  { mkdir -p "${CHANGE_LOCK%/*}" && echo "$$ ${SELF##*/} $1" > "$me"; } 2>/dev/null || { rm -f "$me"; return 0; }
  for ((i = 0; i < 100; i++)); do
    if [ "$me" -ef "$CHANGE_LOCK" ] || ln "$me" "$CHANGE_LOCK" 2>/dev/null; then
      # 치우는 중인 명령이 있으면 방금 건 표가 지워질 수 있어요. 다 치운 뒤에도 내 표가 남아 있어야 쥔 거예요 (순서가 중요해요)
      if [ ! -d "$fix" ] && [ "$me" -ef "$CHANGE_LOCK" ]; then rm -f "$me"; CHANGE_MINE=1; return 0; fi
      sleep 0.1; continue
    fi
    if change_live; then
      if change_short; then sleep 0.1; continue; fi
      rm -f "$me"; return 1
    fi
    # 죽은 명령의 표는 하나만 치워요: 둘이 같이 치우면 그사이 새로 쥔 표까지 지울 수 있어요
    if mkdir "$fix" 2>/dev/null; then
      change_live || rm -f "$CHANGE_LOCK"
      rmdir "$fix" 2>/dev/null || true
    else sleep 0.1; fi
  done
  rmdir "$fix" 2>/dev/null || true   # 치우다 죽은 것: 다음 명령이 다시 해요
  if [ "$me" -ef "$CHANGE_LOCK" ]; then CHANGE_MINE=1; fi
  rm -f "$me"; [ "$CHANGE_MINE" = 1 ]
}
change_must() { change_begin "$1" || die "다른 설치나 고치기, 게임시작이 진행 중이에요. 끝난 뒤에 다시 해 주세요."; }   # <명령>  Wine이나 환경을 바꾸는 함수가 스스로 불러요: 이미 쥐고 있으면 그냥 지나가요
change_end() { [ "$CHANGE_MINE" = 0 ] || { rm -f "$CHANGE_LOCK"; CHANGE_MINE=0; }; }
change_guard() { # <명령> [인자…]  main이 불러요: 바꾸는 명령은 표를 쥐고, Wine을 켜는 명령은 바꾸는 중이면 멈춰요. 표는 silver_report가 놓아요
  case "$1 ${2:-}" in
    "runtime-rollback --check"|"snapshot delete"|"engine "|"shader-warm --skip") return 0 ;;
    "account save"|"account use"|"snapshot "*|"engine "*|"play "*|"setup "*|"install-all "*|"install-runtime "*|"runtime-rollback "*|"init-prefix "*|"repair "*|"link-game "*|"gptk-import "*|"get-d3dmetal "*|"move-home "*|"uninstall "*|"cleanup --apply"|"shader-warm "*|"profile import")
      change_must "$1" ;;
    # 게임 설정과 여러 스위치를 함께 바꾸는 명령: 둘이 겹치면(전원을 뽑는 순간 누른 단추) 되돌아갈 값을 잃고, Wine을 바꾸거나 게임을 켜는 중이면 서로 덮어써요
    "perf-mode "?*|"low-spec "*|"preset "*|"config-restore "*|"mac-check --apply") change_must "$1" ;;
    "power-switch "*) change_begin "$1" || { echo "power_switch=none"; exit 0; } ;;   # 저절로 부르는 거라 말없이: 다음 게임시작이 다시 맞춰요
    "launcher-warm "*|"game-update "*|"get-game "*|"install "*|"install-launcher "*|"winecfg "*|"wine-terminal "*)
      ! change_live || die "다른 설치나 고치기, 게임시작이 진행 중이에요. 끝난 뒤에 다시 해 주세요." ;;
  esac
}
