# shellcheck shell=bash
# base: messages and errors, small file helpers, downloads. everything else builds on this

# 메시지: say/warn/die/progress의 첫 인자는 고정된 틀이고, 틀의 %s 자리에 나머지 인자가 들어가요 (글자 %는 %%).
# 앱이 부를 때(SILVER_UI=1)는 틀과 인자를 따로 넘겨요: "@틀<US>인자<US>인자" (US = 0x1f). 앱은 틀을 키로
# app/Localization/<언어>.lproj에서 번역을 찾아 인자를 끼워 보여 줘요. 터미널에서는 한국어 그대로 찍어요.
fmt() {
  local t="${1-}" a; shift || true
  if [ "${SILVER_UI:-0}" = 1 ]; then
    printf '@%s' "$t"; for a in "$@"; do printf '\037%s' "$a"; done
  else
    # shellcheck disable=SC2059  # 틀은 이 파일에 적힌 글자예요
    printf "$t" "$@"
  fi
}
say()  { printf '\n==> %s\n' "$(fmt "$@")"; }
warn() { printf '주의: %s\n' "$(fmt "$@")" >&2; }
SILVER_ERR=""   # 마지막 오류 문장 (준비가 실패하면 기록에 남겨요: setup_end)
die()  { SILVER_ERR="$(SILVER_UI=0 fmt "$@")"; printf '%s\n' "$SILVER_ERR" 2>/dev/null > "$SILVER_DIED" || true; printf '오류: %s\n' "$(fmt "$@")" >&2; exit 1; }
# 예상하지 못한 실패: set -e로 멈추면 오류 줄 없이 끝나서 앱이 아무것도 알려 주지 못해요. 마지막으로 실패한 명령의 줄을
# 기억해 두었다가(ERR, 함수 안에서도) 끝날 때 오류 한 줄로 알려요. die로 끝났거나(이미 오류 줄이 있어요), 3(space_check)이거나,
# 신호로 꺼졌거나(128 이상, 앱의 멈추기), 하위 셸이면 말하지 않아요. 하위 셸의 die는 변수가 돌아오지 않아서 표시 파일로 알려요
# ($$는 하위 셸에서도 이 스크립트의 pid). 끝날 때 할 일이 있는 함수의 trap ... EXIT도 끝에 silver_report를 불러요.
SILVER_DIED="${TMPDIR:-/tmp}/silverctl-died.$$"
SILVER_FAIL=""
SILVER_AT_END=:   # 끝날 때 한 번 부를 것 (change.sh가 바꾸는 중 표를 놓아요)
silver_report() { # <끝 코드>
  local rc="${1:-0}"
  [ "${BASH_SUBSHELL:-0}" != 0 ] || $SILVER_AT_END
  if [ "$rc" = 0 ] || [ "$rc" = 3 ] || [ "$rc" -ge 128 ] || [ "${BASH_SUBSHELL:-0}" != 0 ] || [ -f "$SILVER_DIED" ]; then
    [ "${BASH_SUBSHELL:-0}" != 0 ] || [ ! -e "$SILVER_DIED" ] || rm -f "$SILVER_DIED" 2>/dev/null || true
    return 0
  fi
  [ -z "$SILVER_FAIL" ] || printf 'failed_at=%s\n' "$SILVER_FAIL" >&2
  local free; free="$(free_bytes "$APP_HOME" 2>/dev/null || true)"
  if [[ "$free" =~ ^[0-9]+$ ]] && [ "$free" -lt 104857600 ]; then   # 100MB 아래면 거의 늘 자리 탓이에요
    ( die "저장 공간이 가득 차서 멈췄어요. 공간을 비운 뒤 다시 해 주세요 (남은 공간 %s MB)." "$((free / 1048576))" ) || true
  else
    ( die "예상하지 못한 문제로 멈췄어요 (코드 %s). 다시 해 보거나 ‘자동으로 고치기’를 눌러 주세요." "$rc" ) || true
  fi
  rm -f "$SILVER_DIED" 2>/dev/null || true   # 위의 die는 글만 찍어요 (하위 셸이라 끝 코드는 그대로예요)
}
trap 'SILVER_FAIL="${BASH_SOURCE[0]##*/}:${LINENO}: ${BASH_COMMAND:0:160}"' ERR
trap 'silver_report $?' EXIT
set -E
# 안 돼도 부른 일은 이어 가는 것 뒤에 || true 대신 붙여요: 무엇이 왜 안 됐는지 한 줄 남아서 문제 보고에 들어가요 (그래서 영어로 적어요).
# 까닭은 하위 셸의 die가 표시 파일에 적어 둔 문장이에요. 그 표시는 지워요: 남겨 두면 나중에 진짜로 멈출 때 아무 말도 못 해요.
SOFT_ERRORS="$LOG_DIR/soft-errors.txt"
missed() { # <무엇을 (영어)>  늘 0이에요
  local rc=$? REPLY
  first_line "$SILVER_DIED"; rm -f "$SILVER_DIED" 2>/dev/null || true
  { mkdir -p "$LOG_DIR" && printf '%s could not %s (code %s)%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$rc" "${REPLY:+: $REPLY}" >> "$SOFT_ERRORS"; } 2>/dev/null || true
  if [ "$(file_size "$SOFT_ERRORS")" -gt 60000 ]; then trim_file "$SOFT_ERRORS" 200; fi
  return 0
}
# 작은 글 파일을 통째로 바꿀 때: 표준 입력을 옆 파일에 다 쓴 다음에만 바꿔 넣어요 (디스크가 가득 차도 반쪽 파일이 남지 않아요)
write_file() { # <파일>  실패하면 원래 파일을 그대로 두고 1
  write_from "$1" cat
}
# 같은 일이지만 글을 만드는 명령이 도중에 죽어도 안 바꿔요 (파이프로 받으면 반쪽 글이 들어와도 끝난 줄 알아요)
write_from() { # <파일> <명령...>
  local f="$1" t="$1.tmp.$$"; shift
  if { [ ! -d "$f" ] && "$@" > "$t" && mv -f "$t" "$f"; } 2>/dev/null; then return 0; fi   # 폴더면 mv가 그 안에 넣고 됐다고 해요
  rm -f "$t" 2>/dev/null; return 1
}
trim_file() { [ ! -f "$1" ] || write_from "$1" tail -n "$2" "$1" || true; }   # <파일> <줄 수>  끝의 몇 줄만 남겨요  # lint: ok swallowed the log stays long, the next trim does it

# 값을 찍지 않고 REPLY에 담아요: 프로그램도 하위 셸도 띄우지 않아요. REPLY는 다음 도우미가 바로 덮어쓰니 받자마자
# 다른 변수로 옮겨요. 이름이 _read로 끝나는 함수가 이 꼴이고, 같은 이름에서 _read를 뺀 함수는 그 값을 찍어요.
# 참/거짓만 답하는 함수가 안에서 이 도우미를 쓸 때는 local REPLY로 부른 쪽의 REPLY를 지켜요.
first_line() { # <파일> [못 읽을 때 값]  작은 글 파일의 첫 줄 ($(cat 파일) 대신). 빈 파일이면 빈칸
  REPLY="${2-}"
  [ -f "$1" ] && [ -r "$1" ] || return 0
  IFS= read -r REPLY 2>/dev/null < "$1" || true
}
kv_read() { # <파일> <이름>  "이름=값" 줄의 값 (그 이름의 첫 줄만. 끝에 줄바꿈이 없는 마지막 줄도 읽어요)
  local l
  REPLY=""
  [ -f "$1" ] || return 0
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in "$2="*) REPLY="${l#*=}"; return 0 ;; "$2") REPLY="$l"; return 0 ;; esac
  done 2>/dev/null < "$1" || true
}
has_line() { # <파일> <줄>  그 줄이 그대로 있나요 (grep -qx 대신)
  local l
  [ -f "$1" ] || return 1
  while IFS= read -r l || [ -n "$l" ]; do [ "$l" != "$2" ] || return 0; done 2>/dev/null < "$1" || true
  return 1
}
dir_of() { # <경로>  dirname과 같은 답
  local p="$1"
  while [ "$p" != / ] && [ "${p%/}" != "$p" ]; do p="${p%/}"; done
  case "$p" in
    */*) p="${p%/*}"; while [ "${p%/}" != "$p" ]; do p="${p%/}"; done; REPLY="${p:-/}" ;;
    *) REPLY=. ;;
  esac
}
flag01() { local k="$1"; shift; if "$@"; then echo "$k=1"; else echo "$k=0"; fi; }   # <이름> <명령…>  "<이름>=1" 또는 "<이름>=0"
sha_of() { shasum -a 256 "$1" | awk '{print $1}'; }
progress() { local n="$1"; shift; printf 'progress=%s %s\n' "$n" "$(fmt "$@")"; }   # 앱의 진행 막대용
note() { printf '%s\n' "$(fmt "$@")"; }   # 그냥 알리는 한 줄 (앱에서는 런처 언어로 보여요)
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000' 2>/dev/null || echo "$(date +%s)000"; }   # 시간 재기용 (밀리초)

# 받으면서 진행률을 찍어요: download <url> <저장할 곳> <설명>
# curl -D로 남긴 응답 머리에서 마지막 2xx 응답의 Content-Length (넘겨받은 302 응답의 값은 치지 않아요). 모르면 0.
hdr_length() { awk '/^HTTP\// {c = $2; v = 0} tolower($1) == "content-length:" {v = $2} END {gsub("\r", "", v); print (c ~ /^2/) ? v + 0 : 0}' "$1" 2>/dev/null || echo 0; }
# hdr_length와 같지만 마지막 응답이 206(Range)이면 Content-Range의 전체 크기를 써요.
hdr_total() { awk '/^HTTP\// {c = $2; v = 0; r = 0} tolower($1) == "content-length:" {v = $2} tolower($1) == "content-range:" {r = $NF; sub(/.*\//, "", r)}
  END {gsub("\r", "", v); gsub("\r", "", r); print (c + 0 == 206) ? r + 0 : (c ~ /^2/) ? v + 0 : 0}' "$1" 2>/dev/null || echo 0; }
# 크기는 받는 요청의 응답 머리(-D)에서 읽어요. GitHub 파일 서버는 크기만 묻는 요청(HEAD)에 401로 답해서,
# 따로 물으면 진행률이 0에서 안 움직였어요.
download() { # <주소> <파일> <이름> [보낼 머리줄 파일 (베타 코드)]
  local url="$1" out="$2" label="$3" auth="${4:-}" hdr total=0 pid sz last=-1 pct rc=0
  hdr="$(mktemp "${TMPDIR:-/tmp}/silver-dl.XXXXXX")"
  curl -fsL --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 20 --speed-limit 1024 --speed-time 120 -A "Mozilla/5.0" \
    ${auth:+-H "@$auth"} -D "$hdr" -o "$out" "$url" & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 1
    [ "$total" -gt 0 ] || total="$(hdr_length "$hdr")"
    if [ "$total" -gt 0 ] && [ -f "$out" ]; then
      sz="$(stat -f%z "$out" 2>/dev/null || echo 0)"; pct=$((sz * 100 / total))
      [ "$pct" != "$last" ] && { progress "$pct" "%s (%s/%sMB)" "$label" "$((sz / 1048576))" "$((total / 1048576))"; last=$pct; }
    fi
  done
  wait "$pid" || rc=$?
  rm -f "$hdr"
  return $rc
}
secs_since() { if [ -n "$1" ]; then awk -v a="$1" -v b="$2" 'BEGIN {printf "%.1f", (a - b) / 1000}'; else echo -; fi; }   # <ms> <기준 ms> → 초
file_size() { local n=""; { read -r n < <(exec wc -c < "$1"); } 2>/dev/null || true; echo "${n:-0}"; }
flag_since() { local t; t="$(awk '{print $1; exit}' "$1" 2>/dev/null || true)"; [[ "$t" =~ ^[0-9]{1,12}$ ]] && [ "$t" -ge "$2" ]; }   # <표시 파일> <때>
kb_of() { { du -sk "$@" 2>/dev/null || true; } | awk '{s += $1} END {print s + 0}'; }
# Finder에서 켠 앱에는 LANG이 없고, 그러면 맥의 df와 lsof가 한글 이름을 ?나 \x..로 바꿔 찍어서 경로가 안 맞아요 (맥 2026-12-22)
mount_of() { LC_ALL=en_US.UTF-8 df -P "$1" 2>/dev/null | awk 'NR == 2 {for (i = 6; i <= NF; i++) printf "%s%s", (i > 6 ? " " : ""), $i}'; }
fs_type() { fs_at "$(mount_of "$1")"; }   # apfs, hfs, exfat, msdos, ...
fs_at() { # <볼륨>  디스크를 건드리지 않아요 (df는 응답 없는 네트워크 디스크에서 멈춰요)
  /sbin/mount 2>/dev/null | M=" on $1 (" awk '{ i = index($0, ENVIRON["M"]); if (i) { s = substr($0, i + length(ENVIRON["M"])); sub(/[,)].*/, "", s); print s; exit } }' || true
}
tm_snapshots() { # <경로>  그 볼륨에 남은 타임머신 로컬 스냅샷 수. macOS는 자리가 필요하면 지우지만, 그때까지는 남은 공간에서 빠져 있어요
  timed 10 tmutil listlocalsnapshots "$(mount_of "$1")" 2>/dev/null | grep -c 'com\.apple\.TimeMachine' || true
}
# <경로>가 있는 볼륨의 남은 공간 (바이트). 아직 없는 경로는 있는 윗 폴더로 재요 (외장 디스크로 옮긴 데이터 폴더의
# 링크는 df가 따라가요). 지워도 되는 스냅숏 같은 공간은 치지 않아요: Wine 안의 공식 실행기가 보는 값(statfs)과 같아야 해요.
# df는 장치 이름에 빈칸이 있어도 되게, 사용률(%) 칸 바로 앞 칸을 읽어요.
free_bytes() { # <경로>
  local p="$1"
  while [ ! -d "$p" ] && [ "$p" != / ] && [ "$p" != . ]; do p="$(dirname "$p")"; done
  df -Pk "$p" 2>/dev/null | awk 'NR == 2 { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+%$/) { print $(i - 1) * 1024; exit } }'
}
