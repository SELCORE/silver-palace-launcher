# shellcheck shell=bash
# core: handing a command over to silvercore, the Swift side of silverctl (core/*.swift)

# 명령을 하나씩 Swift로 옮겨요. 옮긴 명령은 셸 판과 Swift 판이 함께 있고, 둘의 답이 같다고 확인될 때까지 셸 판이 답해요.
# 어느 쪽이 답할지는 데이터 폴더의 .core 파일 첫 줄이나 SILVER_CORE로 정해요:
#   shell    셸 판 (정식판의 기본)
#   swift    Swift 판 (베타의 기본). 파일이 없거나 0이 아닌 코드로 끝나면 셸 판이 대신 답해요 (Swift 판은 다 만든 다음에만 찍어서 반쪽 답이 없어요).
#            못 한 것은 logs/core-failed.log에 하루에 한 줄씩 적어요
#   compare  셸 판이 답하고, Swift 판도 돌려서 다르면 logs/core-diff.log에 적어요. 파일을 고치는 명령이 있어서 Swift 판이 먼저,
#            보기만 해요 (only_look). 받는 중에는 둘이 재는 사이에도 폴더가 커져서 bytes, gb, rate_mb가 조금 다를 수 있어요
#   only     Swift 판만 (시험용: 대신 답하지 않고 실패해요)
# Swift 판이 아직 스스로 못 알아내는 것은 셸이 SILVER_FACTS로 넘겨요 (이름=값을 \037로 이어요). 명령줄로 넘기지 않아요: 경로에 든
# .exe 이름을 보고 pgrep이 게임으로 알 수 있어요.
CORE_CONTRACT=2   # 넘기는 값의 뜻이 바뀌면 core/Facts.swift의 contract와 같이 올려요
CORE_LOG="$LOG_DIR/core-diff.log"
CORE_FAILED="$LOG_DIR/core-failed.log"
if [ "$CHANNEL" = beta ]; then CORE_DEFAULT=swift; else CORE_DEFAULT=shell; fi
CORE_FACTS=""
core_fact() { CORE_FACTS="$CORE_FACTS"$'\037'"$1=$2"; }   # <이름> <값>
core_flag() { local k="$1"; shift; if "$@"; then core_fact "$k" 1; else core_fact "$k" 0; fi; }   # <이름> <명령…>
core_mode_read() {
  REPLY="${SILVER_CORE:-}"
  [ -n "$REPLY" ] || first_line "$APP_HOME/.core" "$CORE_DEFAULT"
  case "$REPLY" in swift|compare|only) ;; *) REPLY=shell ;; esac
}
core_on() { local REPLY; core_mode_read; [ "$REPLY" != shell ]; }   # Swift 판을 부를 건가요 (아니면 넘길 값을 모을 필요가 없어요)
core_run() { # <명령> [only_look]
  local f="$SELF_DIR/silvercore"
  [ -x "$f" ] || f="$SELF_DIR/build/silvercore"   # 저장소에서는 build/ 아래
  [ -x "$f" ] || return 1
  SILVER_FACTS="contract=$CORE_CONTRACT"$'\037'"only_look=${2:-0}"$'\037'"home=$APP_HOME$CORE_FACTS" "$f" "$1"
}
core_try() { # <명령>  Swift 판을 돌리고, 못 했으면 적어 두고 실패해요
  local rc=0 l child="$APP_HOME/.core-child.$$"
  SILVER_CORE_CHILD="$child" core_run "$1" 2>/dev/null || rc=$?
  [ $rc != 0 ] || return 0
  core_child_stop "$child"
  l="$(date '+%Y-%m-%d') $1 rc=$rc"
  if [ -d "$APP_HOME" ]; then mkdir -p "$LOG_DIR" 2>/dev/null || true; fi   # 데이터 폴더는 만들지 않아요: 없는 걸 보고 정식 앱의 것을 복제해요
  if [ -d "$LOG_DIR" ] && ! grep -qxF -e "$l" "$CORE_FAILED" 2>/dev/null; then { echo "$l" >> "$CORE_FAILED"; } 2>/dev/null || true; trim_file "$CORE_FAILED" 200; fi
  return 1
}
core_child_stop() { # <파일>  죽은 Swift 판이 켜 둔 tar나 cp를 꺼요: 셸 판이 같은 폴더에 다시 하는 동안 옆에서 쓰지 않게
  local p="" name="" i
  [ -f "$1" ] || return 0
  read -r p name < "$1" 2>/dev/null || true; rm -f "$1"
  [[ "$p" =~ ^[0-9]+$ ]] && [ -n "$name" ] || return 0
  case "$(ps -o command= -p "$p" 2>/dev/null)" in *"$name "*) kill -KILL "$p" 2>/dev/null || true ;; *) return 0 ;; esac
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do case "$(ps -o stat= -p "$p" 2>/dev/null)" in ''|Z*) break ;; esac; sleep 0.1; done
}
core_answer() { # <명령> <셸 판 함수>  CORE_FACTS를 채운 뒤에 불러요
  local REPLY a b
  core_mode_read
  case "$REPLY" in
    only) core_run "$1"; return ;;
    swift) if core_try "$1"; then return 0; fi ;;
    compare)
      b="$(core_run "$1" 1 2>&1)" || b="$b"$'\n'"(silvercore failed)"
      a="$("$2")"; printf '%s\n' "$a"
      [ "$a" = "$b" ] || core_differs "$1" "$a" "$b"
      return 0 ;;
  esac
  "$2"
}
core_do() { # <명령>  답 없이 일만 하는 명령. 0: Swift 판이 다 했어요, 1: 셸 판이 (처음부터, 또는 하다 만 데서부터) 해요
  local REPLY; core_mode_read
  case "$REPLY" in swift) core_try "$1" ;; only) core_run "$1" || exit 1 ;; *) return 1 ;; esac
}
core_differs() { # <명령> <셸 판의 답> <Swift 판의 답>  다른 줄만 적어요
  [ -d "$LOG_DIR" ] || mkdir -p "$LOG_DIR" 2>/dev/null || return 0
  { echo "== $(date '+%Y-%m-%d %H:%M:%S') $1 (< shell, > swift)"; diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | grep '^[<>]' || true; } >> "$CORE_LOG" 2>/dev/null || true
  trim_file "$CORE_LOG" 400
}
