# shellcheck shell=bash
# memory: memory guard: quits a game that eats memory before it ever showed a window

# top이 적는 메모리 글자("541M", "1392K+", "11G")를 MB로 바꾸는 awk 함수
MEM_AWK='function mb(v,   u, n) { gsub(/[+-]/, "", v); u = substr(v, length(v)); n = v + 0
  if (u == "K") n /= 1024; else if (u == "G") n *= 1024; else if (u == "T") n *= 1048576; else if (u == "B") n /= 1048576
  return n }'
# "<Wine 전체 MB> <게임 MB> <프로세스 수> <게임 스레드 수>"를 찍어요 (스레드 수는 게임 프로세스 가운데 가장 큰 값, 모르면 0). top 한 번으로 재고, top이 답하지 않으면 RSS 합으로 대신해요 (적게 잡혀요).
wine_mem_sample() { # [pid …]
  local pids="$*" args=() p gp out="" CORE_FACTS=""
  for p in $pids; do args+=(-pid "$p"); done
  [ ${#args[@]} -gt 0 ] || { echo "0 0 0 0"; return 0; }
  # Swift 판(core/MemoryUse.swift)은 top 없이 같은 값을 바로 읽어요. top은 "11G"처럼 반올림해서 둘이 조금 달라요: 견주지 않아요
  if core_on; then core_fact game_pattern "$GAME_PAT"; core_fact pids "${pids//$'\n'/ }"; if core_do memory-use; then return 0; fi; fi
  gp=" $(pgrep -f "$GAME_PAT" 2>/dev/null | tr '\n' ' ' || true)"
  out="$(timed 10 top -l 1 "${args[@]}" -stats pid,mem,threads 2>/dev/null | awk -v gp="$gp" "$MEM_AWK"'
    f && NF >= 2 { m = mb($2); t += m; c++; if (index(gp, " " $1 " ")) { g += m; if ($3 + 0 > th) th = $3 + 0 } }
    $1 == "PID" { f = 1 }
    END { if (c) printf "%d %d %d %d\n", t, g, c, th }' || true)"
  if [ -z "$out" ]; then
    # shellcheck disable=SC2086
    out="$(ps -o pid=,rss= -p "$(echo $pids | tr ' ' ',')" 2>/dev/null | awk -v gp="$gp" '
      { m = $2 / 1024; t += m; c++; if (index(gp, " " $1 " ")) g += m } END { if (c) printf "%d %d %d 0\n", t, g, c }' || true)"
  fi
  echo "${out:-0 0 0 0}"
}
# 프로세스마다 한 줄 (보고서와 ./silverctl.sh memory용): pid, 메모리(MEM), 그 가운데 압축된 몫(CMPRS)과 비울 수 있는 몫(PURG),
# 쓴 CPU 시간, 스레드 수, 페이지 폴트, 이름. MEM이 ps의 RSS + CMPRS보다 훨씬 크면 그 차이는 그래픽(Metal) 메모리예요.
# 이 열들을 모르는 top이면 예전 열로 다시 찍어요.
wine_mem_table() { # <pid들>
  local args=() p s out
  for p in $1; do args+=(-pid "$p"); done
  [ ${#args[@]} -gt 0 ] || return 0
  for s in pid,mem,cmprs,purg,time,threads,faults,command pid,mem,threads,command; do
    out="$(timed 10 top -l 1 "${args[@]}" -stats "$s" 2>/dev/null | awk '$1 == "PID" { f = 1 } f' || true)"
    if [ -n "$out" ]; then printf '%s\n' "$out"; return 0; fi
  done
}
# 게임 프로세스가 지금까지 쓴 CPU 시간 (ps의 [시:]분:초.백분초, 없으면 -). 메모리가 늘 때 계산하며 도는지 기다리는지 알려 줘요.
game_cpu_time() { # <게임 pid>
  local t=""
  if [ -n "${1:-}" ]; then t="$(ps -o time= -p "$1" 2>/dev/null | tr -d ' ' || true)"; fi
  echo "${t:--}"
}
mem_pressure() { # macOS 메모리 압박 단계: 1 보통, 2 주의, 4 위험
  local l; l="$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo 1)"
  [[ "$l" =~ ^[0-9]+$ ]] || l=1
  echo "$l"
}
# 한도를 넘었나요: Wine 전체가 맥 메모리의 MEM_GUARD_PCT% 이상이거나, 메모리 압박이 '위험'이면서 MEM_GUARD_CRIT% 이상
mem_guard_over() { # <Wine 전체 MB> <압박 단계>
  local mac; mac="$(mac_memory_mb)"
  [ "$1" -ge $((mac * MEM_GUARD_PCT / 100)) ] || { [ "$2" -ge 4 ] && [ "$1" -ge $((mac * MEM_GUARD_CRIT / 100)) ]; }
}
# 노는 동안 맥 메모리가 거의 찼나요 (이슈 #22: 16GB 맥에서 Wine이 16GB를 쓰고 압박 '주의'일 때 화면이 멈췄어요. 메모리가 원인인지는 몰라요).
# 게임은 그대로 두고 MEMLOW_FLAG만 남겨요: 앱이 ‘그래픽 메모리 줄이기’를 켤지 물어봐요. 창이 뜨기 전에는 메모리 지킴이가 따로 봐요.
# 압박 '주의'는 잠깐씩 흔해서 이어질 때만, 그리고 게임이 상한을 걸었을 때의 값(맥 메모리의 절반)보다 많이 쓸 때만 세요.
MEM_LOW_CHECKS=3   # 이만큼 (LIVE_EVERY초마다) 이어지면
mem_low_watched() { # 이 판을 볼까요: 상한이 도움이 될 수 있는데 꺼져 있는 판만
  [ "$(engine_current)" = d3dmetal ] && ! runtime_arm64 && [ "$(setting vram_cap)" != 1 ] && vram_cap_fits
}
MAC_MB=""
mac_mb_once() { [ -n "$MAC_MB" ] || MAC_MB="$(mac_memory_mb)"; }   # 감시꾼은 10초마다 봐요: 맥의 메모리는 안 바뀌니 한 번만 물어요
mem_low_check() { # <지금> <게임 MB|->  0 = 표시를 남겼어요 (이 판은 그만 봐요). 이어진 횟수는 전역 mem_low_n
  mac_mb_once
  if [[ "$2" =~ ^[0-9]+$ ]] && [ "$2" -ge $(( MAC_MB / 2 )) ] && [ "$(mem_pressure)" -ge 2 ]; then
    mem_low_n=$((mem_low_n + 1))
  else mem_low_n=0; fi
  [ "$mem_low_n" -ge $MEM_LOW_CHECKS ] || return 1
  write_from "$MEMLOW_FLAG" echo "$1 $2" 2>/dev/null || missed "note that the memory ran low"
}
# 노는 동안 게임 하나가 너무 커졌나요. 24GB 맥의 기록(12/30, 네 판 6.5시간, D3DMetal)에서 불러오기가 아닌 0.4~0.9초 멈춤은 거의
# 게임이 17.3GB를 넘은 뒤에만 나왔고, 게임을 껐다 켜면 메모리가 줄어요. 앱이 한 번 알려요. 맥 메모리의 71%면 24GB에서 17GB예요.
# 메모리가 다른 맥과 DXMT, arm64는 재 본 적이 없어서, 거기서는 메모리 압박도 '주의' 이상일 때만 세요.
MEM_BIG_PCT=71
MEM_BIG_CHECKS=6   # 이만큼 (LIVE_EVERY초마다) 이어지면. 불러올 때 잠깐 커졌다가 4~5GB씩 줄기도 해요
mem_big_measured() { # 이 숫자를 잰 것과 같은 맥인가요
  local mac; mac="$(mac_memory_mb)"
  [ "$mac" -ge 20480 ] && [ "$mac" -le 28672 ] && [ "$(engine_current)" = d3dmetal ] && ! runtime_arm64
}
mem_big_check() { # <지금> <게임 MB|->  0 = 표시를 남겼어요 (이 판은 그만 봐요). 이어진 횟수는 전역 mem_big_n
  mac_mb_once
  if [[ "$2" =~ ^[0-9]+$ ]] && [ "$2" -ge $(( MAC_MB * MEM_BIG_PCT / 100 )) ] && { mem_big_measured || [ "$(mem_pressure)" -ge 2 ]; }; then
    mem_big_n=$((mem_big_n + 1))
  else mem_big_n=0; fi
  [ "$mem_big_n" -ge $MEM_BIG_CHECKS ] || return 1
  write_from "$MEMBIG_FLAG" echo "$1 $2" 2>/dev/null || missed "note that the game got very big"
}
# 그 뒤에 메모리 지킴이가 게임을 껐나요
mem_quit_since() { # <epoch 초>
  local t=""
  if [ -f "$MEMQUIT_FLAG" ]; then read -r t _ < "$MEMQUIT_FLAG" || true; fi
  [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -ge "$1" ]
}
# 게임 창이 지금 있나요 (Wine 안에서 봐요: 창 목록은 wineserver가 답해서 게임을 멈춰 둔 채로도 알 수 있어요). 0 = 있어요.
# 메모리가 모자라면 Wine 프로세스를 새로 띄우는 것부터 오래 걸릴 수 있어서, 15초 안에 답이 없으면 없는 걸로 봐요.
gamewin_now() { timed 15 spwin /gamewin >/dev/null 2>&1; }
# 끄기 전에 원인을 찾을 단서를 남겨요: 잰 값과 그 흐름, 메모리 압박과 스왑, 설정, 프로세스마다 메모리, 게임이 올린 그래픽
# 라이브러리. 앞부분은 바로 적고 mem-quit 표시도 바로 남겨요 (게임시작이 그걸 보고 결과를 알려요). 느린 부분(top, lsof)은
# 15초까지만 기다려요. 게임은 멈춰 둔 상태라 그동안 더 늘지 않아요.
mem_mark_detail() { # <Wine pid들> <게임 pid> <보고서 파일>  느린 부분
  {
    echo; echo "--- Wine processes (MEM as in Activity Monitor)"
    wine_mem_table "$1"
    # 이름(comm)만 적어요. 명령줄(command)에는 공식 실행기가 게임에 넘긴 일회용 실행 확인 값이 있어서 읽지 않아요.
    echo; echo "--- The same processes in ps (pid, %cpu, rss KB, elapsed, state, name)"
    # shellcheck disable=SC2086
    ps -o pid=,%cpu=,rss=,etime=,state=,comm= -p "$(echo $1 | tr ' ' ',')" 2>/dev/null | LC_ALL=C cut -c1-200 || true
    if [ -n "$2" ]; then
      echo; echo "--- Graphics libraries loaded by the game"
      lsof -p "$2" 2>/dev/null | awk '{ print $NF }' | grep -iE 'd3d|dxgi|dxmt|winemetal|vulkan|moltenvk|nvngx|nvapi' | sed 's|.*/||' | sort -u || true
    fi
  } 2>/dev/null | redact >> "$3"
}
mem_mark() { # <Wine 전체 MB> <게임 MB> <압박 단계> <Wine pid들>
  local f gp; mkdir -p "$LOG_DIR" "$PLAY_DIR"
  f="$LOG_DIR/memory-$(date +%Y%m%d-%H%M%S).txt"
  gp="$(game_pid)"
  {
    echo "Silver Palace memory guard, $(date '+%Y-%m-%d %H:%M:%S %z')"
    echo "All Wine processes of this launcher: $1 MB (the game: $2 MB), no game window yet"
    echo "Mac memory: $(mac_memory_mb) MB; limit ${MEM_GUARD_PCT}%, or ${MEM_GUARD_CRIT}% under critical memory pressure"
    echo "Memory pressure level: $3 (1 normal, 2 warning, 4 critical)"
    sysctl vm.swapusage 2>/dev/null || true
    echo "Settings: engine=$(setting engine) tpshell=$(setting tpshell) metalfx=$(setting metalfx) metal4=$(setting metal4) raytracing=$(setting raytracing) vram_cap_mb=$(vram_cap_mb) dx=$(setting dx) runtime=$(runtime_active) game=$(game_version)"
    if [ -n "$gp" ]; then   # 이름이 아니라 숫자만 적어요 (명령줄은 읽지 않아요)
      echo "Game process: pid $gp, $(ps -o %cpu=,time=,rss=,etime= -p "$gp" 2>/dev/null | awk '{ printf "%s%% CPU now, %s CPU time, RSS %d MB, up %s", $1, $2, $3 / 1024, $4 }' || true)"
    fi
    if [ -s "$MEM_SERIES" ]; then
      echo; echo "--- Samples before the quit: time, all Wine MB, game MB, processes, pressure, game CPU time, game threads"
      tail -n 40 "$MEM_SERIES"
    fi
  } 2>/dev/null | redact > "$f"
  echo "$(date +%s) $1 $f" > "$MEMQUIT_FLAG"
  timed 15 mem_mark_detail "$4" "$gp" "$f" || true
  return 0
}
# 창 없이 메모리가 한도를 넘은 게임을 꺼요 (게임 프로세스는 이미 멈춰 둔 상태예요). 단서를 남기고, 게임을 바로 끄고(SIGKILL),
# 남은 Wine도 wineserver -k로 정리해요 (공식 실행기까지: 다음 게임시작은 깨끗한 상태에서 해요). 그래도 남았으면 확실히
# 이 런처의 Wine인 프로세스(두 방법 모두에 잡힌 것)와 확인된 게임만 하나씩 꺼요. 확인 안 된 프로세스에는 신호를 보내지 않아요.
mem_guard_quit() { # <Wine 전체 MB> <게임 MB> <압박 단계> <Wine pid들> <신호를 보내도 되는 게임 pid들>
  local p i lw
  mem_mark "$1" "$2" "$3" "$4"
  for p in $5; do kill -KILL "$p" 2>/dev/null || true; done
  for i in $(seq 10); do game_up || break; sleep 0.5; done
  if [ -x "$WINE_DIR/bin/wineserver" ]; then wserver -k 2>/dev/null || true; fi
  for i in $(seq 20); do { wine_running || game_up; } || break; sleep 0.5; done
  if wine_running || game_up; then
    lw="$(wine_pids_lsof both)"
    for p in $lw $(game_pids_wine "$lw"); do kill -KILL "$p" 2>/dev/null || true; done
  fi
  return 0
}
# 한 번 재서 적어 두고, 한도를 넘었으면 게임을 끄거나 놓아줘요. 0 = 게임을 껐어요.
#   1. 잘못 잰 한 번으로 끄지 않게 바로 다시 재요. 두 번 다 넘어야 해요.
#   2. 게임 프로세스를 멈춰요 (SIGSTOP): 확인하는 동안 더 늘지 않아요. 이 런처의 Wine 프로세스로 확인된 것만 멈춰요.
#   3. 게임 창이 있으면 (이번 판에 본 적이 있거나 지금 있으면) 다시 돌게 놓아주고, 이 판에서는 더 재지 않아요.
#      창이 있는 게임은 메모리를 많이 써도 끄지 않아요.
#   4. 창이 없으면 꺼요 (mem_guard_quit).
mem_guard_hold() { # <게임 pid들>  멈추기 전에 적어요. 못 적어도(스왑으로 디스크가 가득) 멈춰요: 끝없이 느는 게임을 두면 맥이 먼저 서요
  local p
  write_from "$MEM_HELD" echo $1 || missed "note that the game is held still"
  for p in $1; do kill -STOP "$p" 2>/dev/null || true; done
}
mem_guard_wake() { # 멈춰 둔 게임이 있으면 다시 돌게 해요
  local p held=""
  [ -f "$MEM_HELD" ] || return 0
  first_line "$MEM_HELD"; held=" $REPLY "
  # 적을 때 이 런처의 게임인 걸 확인했어요. lsof로 또 묻지 않아요: 메모리가 모자라면 답이 없어서 못 깨워요
  for p in $(pgrep -f "$GAME_PAT" 2>/dev/null || true); do case "$held" in *" $p "*) kill -CONT "$p" 2>/dev/null || true ;; esac; done
  rm -f "$MEM_HELD"
}
mem_guard_check() { # <게임 pid (CPU 시간을 적을 프로세스)>
  local lw pids mb gmb np th lvl gp p tag
  lw="$(wine_pids_lsof)"; gp="$(game_pids_wine "$lw")"; pids="$(wine_pids_all "$lw" "$gp")"
  for tag in "" " (checked again)"; do
    # shellcheck disable=SC2086
    read -r mb gmb np th <<< "$(wine_mem_sample $pids)"; lvl="$(mem_pressure)"
    echo "$(date +%H:%M:%S) $mb $gmb $np $lvl $(game_cpu_time "${1:-}") ${th:-0}$tag" >> "$MEM_SERIES"
    mem_guard_over "$mb" "$lvl" || return 1
  done
  mem_guard_hold "$gp"
  if [ -f "$GAMEWIN_FLAG" ] || gamewin_now; then
    : > "$GAMEWIN_FLAG"
    for p in $gp; do kill -CONT "$p" 2>/dev/null || true; done; rm -f "$MEM_HELD"
    echo "$(date +%H:%M:%S) over the limit, but the game has a window: left running" >> "$MEM_SERIES"
    return 1
  fi
  mem_guard_quit "$mb" "$gmb" "$lvl" "$pids" "$gp"; rm -f "$MEM_HELD"
  return 0
}
# 메모리 지킴이가 보는 값을 그대로 찍어요 (아무것도 바꾸거나 끄지 않아요). --short면 프로세스 표는 빼요.
cmd_memory() { # [--short]
  local pids srv mac lvl mb gmb np th
  mac="$(mac_memory_mb)"; lvl="$(mem_pressure)"; srv="$(wine_server_dir || true)"
  pids="$(wine_pids_all)"
  # shellcheck disable=SC2086
  read -r mb gmb np th <<< "$(wine_mem_sample $pids)"
  echo "guard=$(setting mem_guard)"
  echo "mac_mb=$mac"
  echo "limit_mb=$((mac * MEM_GUARD_PCT / 100))"
  echo "critical_limit_mb=$((mac * MEM_GUARD_CRIT / 100))"
  echo "pressure=$lvl"
  echo "server_dir=$([ -n "$srv" ] && [ -d "$srv" ] && echo 1 || echo 0)"
  echo "wine_procs=$np"
  echo "wine_mb=$mb"
  echo "game_mb=$gmb"
  echo "game_window_seen=$([ -f "$GAMEWIN_FLAG" ] && echo 1 || echo 0)"
  echo "over=$(mem_guard_over "$mb" "$lvl" && echo 1 || echo 0)"
  if [ "${1:-}" != --short ]; then wine_mem_table "$pids"; fi
}
