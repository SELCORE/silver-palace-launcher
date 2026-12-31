# shellcheck shell=bash
# freeze: when the picture stands still, write down where every thread of the game is, for the problem report

# 게임이 멈추면 감시꾼(play-watch)이 macOS의 sample로 게임과 Wine 도우미(winedevice, plugplay, wineserver)의 스레드가 어디에 서 있는지
# 떠서 logs/freeze-<때>.txt에 남겨요. 문제 보고에 들어가서, 제보자에게 터미널 명령을 보내지 않아도 돼요 (12/31 패드 멈춤).
# 멈춤은 Metal HUD 기록으로 알아요: 그림이 나오면 1초에 한 줄씩 찍히고, 멈추면 소리가 나고 CPU를 써도 안 찍혀요 (12/20 경고 화면 멈춤).
#   10초마다 봐서 (live_sample) 게임이 맨 앞인데 새 프레임이 없으면 세기 시작해요. 두 번 이어지면 뜨고, 세 번이면 보고서도 떠 둬요.
#   긴 로딩도 잡힐 수 있어요. 그래서 알리거나 끄지 않고, 그림이 돌아왔는지를 파일에 같이 적어요.
# 그림은 나오는데 입력만 안 먹는 멈춤은 못 알아채요: 게임이 켜져 있을 때 문제 보고를 만들면 그 자리에서 한 번 떠요.
# 게임의 명령줄에는 로그인 값(-Key)이 있어요. ps에서 명령줄을 묻지 않고, sample이 찍은 것도 freeze_clean과 redact를 거쳐요.
FREEZE_STILL="$PLAY_DIR/picture-still"   # "<그림이 마지막으로 나온 때>": 지금 그림이 멈춰 있어요
FREEZE_BUSY="$PLAY_DIR/freeze-busy"      # 지금 뜨는 중이에요
FREEZE_SECS=3       # 이만큼(초) 지켜봐요
FREEZE_LIMIT=60     # sample이 이름을 찾느라 이보다(초) 오래 걸리면 그만둬요. 지켜보는 건 처음 몇 초뿐이라 끊어도 게임은 그대로예요
FREEZE_PER_GAME=3   # 한 판에 이만큼까지만 (로딩이 긴 맥)
FREEZE_KEEP=10      # 파일은 최근 것만

freeze_pids() { # <게임 pid>  "<pid> <이름>" 줄들, 게임이 먼저. 도우미는 이 런처의 Wine으로 확인된 것만
  local ours p name n=0
  echo "$1 game"
  ours=" $(wine_pids_lsof | tr '\n' ' ') "
  for name in winedevice.exe plugplay.exe bin/wineserver; do
    for p in $(pgrep -f "$name" 2>/dev/null || true); do
      case "$ours" in *" $p "*) ;; *) continue ;; esac
      [ "$p" != "$1" ] && [ $n -lt 6 ] || continue
      n=$((n + 1)); echo "$p ${name#bin/}"
    done
  done
}
freeze_clean() { LC_ALL=C tr -d '\000\r' | LC_ALL=C sed -E 's/.*-[Kk][Ee][Yy]([=:[:space:]].*|$)/<hidden>/' | LC_ALL=C cut -c1-1500; }   # 로그인 값이 있을 수 있는 줄은 통째로 가려요
# sample의 Call graph에서 스레드마다 가장 오래 있던 길의 끝 열두 칸을 한 줄로. 같은 자리에 선 스레드는 묶어요.
# "<스레드 수>x <이름> <그 자리에 있던 비율>: <맨 안쪽 함수> < <부른 함수> < …". macOS 앱 스레드, 이름이 게임·그리기인 것이 먼저예요.
freeze_digest() { # <sample 파일>
  LC_ALL=C awk '
    function done_(   i, p, n, u, from) {
      if (!open) return
      open = 0; p = ""; u = 0; n = 0
      for (i = d; i >= 1 && n < 12; i--) {
        if (fn[i] ~ /^\?\?\?/) { u++; if (i > 1 && fn[i - 1] ~ /^\?\?\?/) continue; p = p (n++ ? " < " : "") "?? x" u; u = 0 }
        else p = p (n++ ? " < " : "") fn[i]
      }
      if (p == "") p = "(no frames)"
      if (!(p in cnt)) { order[++np] = p; rank[p] = 9; pct[p] = total ? int(last * 100 / total + 0.5) : 0 }
      cnt[p]++
      if (r < rank[p]) rank[p] = r
      if (name != "" && names[p] !~ /, .*, /) names[p] = names[p] (names[p] == "" ? "" : ", ") name
    }
    /^Call graph:/ { on = 1; next }
    on && /^(Total number in stack|Binary Images:|Sort by top)/ { done_(); on = 0 }
    !on { next }
    { match($0, /^[ +!:|]*/); at = RLENGTH; s = substr($0, at + 1); if (s !~ /^[0-9]+ /) next
      c = s + 0; sub(/^[0-9]+ +/, "", s) }
    s ~ /^Thread_[0-9a-fA-F]+/ {
      done_(); open = 1; going = 1; d = 0; depth = at; total = last = c; name = s; r = 2
      sub(/^Thread_[0-9a-fA-F]+:? */, "", name); sub(/^DispatchQueue_[0-9]+: */, "", name); sub(/ +\((serial|concurrent)\) *$/, "", name)
      if (name ~ /main-thread/) r = 0; else if (tolower(name) ~ /game|render|rhi/) r = 1
      next }
    open && going {
      if (at <= depth) { going = 0; next }   # 여기부터는 덜 오래 있던 길이에요
      depth = at; last = c
      if (match(s, /  \(in [^)]*\)/)) s = substr(s, 1, RSTART + RLENGTH - 1); else sub(/ +\[0x.*/, "", s)
      fn[++d] = s }
    END { done_()
      for (k = 0; k <= 2; k++) for (i = 1; i <= np; i++) { p = order[i]; if (rank[p] != k || shown >= 40) continue
        shown++; printf "%dx %s%d%%: %s\n", cnt[p], (names[p] == "" ? "" : names[p] " "), pct[p], p }
      if (np > shown) printf "(%d more places)\n", np - shown }' "$1" 2>/dev/null
}
freeze_text() { # freeze_save의 변수를 봐요
  local p name
  echo "Silver Palace freeze record, $(date '+%Y-%m-%d %H:%M:%S %z')"
  echo "Why: $why"
  if [ -n "$since" ]; then echo "After: $([ -f "$FREEZE_STILL" ] && echo "the picture was still standing when this was written" || echo "the picture came back or the game ended while this was written")"; fi
  echo "Runtime $(runtime_active), $(engine_current), macOS $(sw_vers -productVersion 2>/dev/null || echo '?')"
  echo "Programs (pid, parent, CPU %, CPU time, memory KB, running for, state):"
  while read -r p name; do echo "$name: $(ps -o pid=,ppid=,%cpu=,time=,rss=,etime=,state= -p "$p" 2>/dev/null || echo "$p is gone")"; done < "$d/pids"
  while read -r p name; do
    echo; echo "--- Where the threads of $name ($p) stand, watched for $secs s (threads, name, share of the time, innermost function first)"
    if [ -s "$d/$p" ]; then freeze_digest "$d/$p"; else echo "no sample$(cat "$d/$p.rc" 2>/dev/null)"; fi
  done < "$d/pids"
  while read -r p name; do
    [ ! -s "$d/$p" ] || { echo; echo "=== Full sample of $name ($p)"; cat "$d/$p"; }
  done < "$d/pids"
}
freeze_sample() { # <pid> <저장할 곳> <초> <한도>
  local rc=0
  timed "$4" sample "$1" "$3" -file "$2.raw" >/dev/null 2>&1 || rc=$?
  if [ $rc = 0 ] && [ -s "$2.raw" ]; then freeze_clean < "$2.raw" > "$2"; else echo " (code $rc)" > "$2.rc"; fi
}
freeze_save() { # <저장할 파일> <까닭 (영어)> <게임 pid> [그림이 마지막으로 나온 때] [초] [한도]
  local f="$1" why="$2" pid="$3" since="${4:-}" secs="${5:-$FREEZE_SECS}" limit="${6:-$FREEZE_LIMIT}" d p name rc=0 old
  [[ "$pid" =~ ^[0-9]+$ ]] || return 0
  mkdir -p "$LOG_DIR" "$PLAY_DIR" || return 1
  d="$(mktemp -d "${TMPDIR:-/tmp}/silver-freeze.XXXXXX")" || return 1
  : > "$FREEZE_BUSY" || { rm -rf "$d"; return 1; }
  # 게임부터 바로 떠요: 도우미를 찾는 데 몇 초 걸려서 그 사이에 게임이 꺼질 수 있어요
  freeze_sample "$pid" "$d/$pid" "$secs" "$limit" & old=$!
  freeze_pids "$pid" > "$d/pids"
  while read -r p name; do [ "$p" = "$pid" ] || freeze_sample "$p" "$d/$p" "$secs" "$limit" & old="$old $!"; done < "$d/pids"
  for p in $old; do wait "$p" || true; done
  freeze_text > "$d/all" 2>/dev/null || rc=1
  LC_ALL=C redact < "$d/all" > "$d/out" || rc=1   # 가리지 못했으면 남기지 않아요
  [ $rc != 0 ] || write_from "$f" cat "$d/out" || rc=1
  rm -rf "$d"; rm -f "$FREEZE_BUSY"   # 가리기 전 것이 있는 폴더라, 못 남겼을 때도 꼭 지워요
  if [ $rc = 0 ]; then ls -1t "$LOG_DIR"/freeze-*.txt 2>/dev/null | tail -n +$((FREEZE_KEEP + 1)) | while IFS= read -r old; do rm -f "$old"; done; fi
  return $rc
}
freeze_name() { echo "$LOG_DIR/freeze-$(date +%Y%m%d-%H%M%S)-$1.txt"; }   # <낱말>
freeze_after() { # <파일> <그 뒤 어떻게 됐나 (영어)>
  [ -n "$1" ] && [ -f "$1" ] || return 0
  write_from "$1" env LC_ALL=C sed "s/^After: .*/After: $2/" "$1" || missed "note how a freeze ended"
}

# 감시꾼 쪽. fz_*는 cmd_play_watch의 변수예요
freeze_begin() { fz_seen=0; fz_still=0; fz_last=0; fz_n=0; fz_file=""; fz_job=""; rm -f "$FREEZE_STILL" "$FREEZE_BUSY"; }
freeze_start() { # <낱말> <까닭> <게임 pid>  뒤에서 떠요
  fz_file="$(freeze_name "$1")"; fz_n=$((fz_n + 1))
  ( freeze_save "$fz_file" "$2" "$3" "$fz_last" ) >/dev/null 2>&1 || missed "record where the game froze" &
  fz_job=$!
}
freeze_busy() { [ -n "$fz_job" ] && kill -0 "$fz_job" 2>/dev/null; }
freeze_step() { # <지금> <게임 pid> <지난 10초의 FPS, 새 프레임이 없었으면 ->
  if [ "$3" != - ]; then
    [ $fz_still = 0 ] || freeze_over "the picture came back after about $(( $1 - fz_last )) s"
    fz_seen=1; fz_last=$1; return 0
  fi
  [ $fz_seen = 1 ] || return 0   # 이 게임의 그림을 아직 못 봤어요 (켜지는 중, HUD를 안 띄운 안전 모드)
  # 뒤에 있는 게임은 일부러 안 그릴 수 있어요. 한 번 세기 시작한 다음에는 런처를 보러 가도 이어서 세요
  if [ $fz_still = 0 ] && [ "$(front_pid)" != "$2" ]; then return 0; fi
  fz_still=$((fz_still + 1))
  if [ $fz_still = 1 ]; then echo "$fz_last" > "$FREEZE_STILL" || missed "mark that the picture stands still"
  elif [ -z "$fz_file" ]; then
    if [ $fz_n -lt $FREEZE_PER_GAME ]; then freeze_start auto "no new picture for about $(( $1 - fz_last )) s" "$2"; fi
  elif [ $inc_done = 0 ] && ! freeze_busy; then incident_capture freeze & inc_done=1; fi
  return 0
}
freeze_over() { # <그 뒤 어떻게 됐나>
  rm -f "$FREEZE_STILL"; fz_still=0
  freeze_after "$fz_file" "$1"; fz_file=""
}
freeze_end() { # 판이 끝났어요. 멈춘 채로 끝났으면 0
  local bad=1
  if [ -n "$fz_job" ]; then wait "$fz_job" 2>/dev/null || true; fi
  if [ -n "$fz_file" ]; then bad=0; freeze_over "the game ended while it stood still"; fi
  rm -f "$FREEZE_STILL" "$FREEZE_BUSY"
  return $bad
}
# 강제 종료를 누른 때: 멈춘 게임인데 아직 못 떴으면 끄기 전에 짧게 떠요. 끄는 걸 10초 넘게 붙잡지 않아요
freeze_before_stop() {
  local since="" pid i f
  [ -f "$FREEZE_STILL" ] || return 0
  watch_alive || return 0
  pid="$(game_pid)"; [ -n "$pid" ] || return 0
  first_line "$FREEZE_STILL"; since="$REPLY"; [[ "$since" =~ ^[0-9]{1,12}$ ]] || return 0
  if [ ! -f "$FREEZE_BUSY" ]; then
    f="$(newest "$LOG_DIR"/freeze-*.txt)"
    if [ -n "$f" ] && [ "$(stat -f%m "$f" 2>/dev/null || echo 0)" -ge "$since" ]; then return 0; fi
    say "게임이 멈춘 곳을 기록하는 중"
    ( freeze_save "$(freeze_name stop)" "force quit, no new picture for about $(( $(date +%s) - since )) s" "$pid" "$since" 1 8 ) >/dev/null 2>&1 || missed "record where the game froze"
    return 0
  fi
  say "게임이 멈춘 곳을 기록하는 중"
  for ((i = 0; i < 20; i++)); do [ -f "$FREEZE_BUSY" ] || break; sleep 0.5; done
}

# 문제 보고 쪽
freeze_files() { ls -1t "$LOG_DIR"/freeze-*.txt 2>/dev/null | head -n "$1" || true; }   # <몇 개>
freeze_brief() { LC_ALL=C sed '/^=== Full sample/,$d' "$1" 2>/dev/null | head -n 90 || true; }   # <파일>  긴 sample을 뺀 앞부분
freeze_short() { # <파일>  맨 앞 요약에 넣을 몇 줄: 까닭, 그 뒤, 게임의 처음 세 자리
  freeze_brief "$1" | LC_ALL=C awk 'NR == 1 || /^(Why|After): / { print; next } /^--- / { if (++s > 1) exit; next } s == 1 && ++n <= 3 { print }' | LC_ALL=C cut -c1-260 || true
}
