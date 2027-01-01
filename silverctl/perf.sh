# shellcheck shell=bash
# perf: FPS, CPU, temperature records and play time

# 기록에서 숫자를 내는 일은 Swift 판(core/Performance.swift)도 있어요: 이름이 _lines로 끝나는 함수가 셸 판이고, 부른 함수의 변수를 봐요.

# 판이 끝날 때마다 SESSION_STATS에 한 줄: "<끝난 때>|<Wine>|<엔진>|<dx>|<D3DMetal>|<해상도>|<잰 분>|<FPS 평균>|<가장 낮은 1초의 평균>|<메모리 평균 MB>|<메모리 최고 MB>|<CPU %>|<안전 0/1>"
# 평균 FPS와 같은 분만 세요: 창이 뜨고 PERF_EARLY분 뒤, 게임이 맨 앞이던 분. 그런 분이 없는 판은 적지 않아요. 최근 200판.
SESSION_STATS="$PLAY_DIR/session-stats"
session_stats_line() { # <perf-series 파일> <끝난 때>
  local file="$1" at="$2" safe="${SILVER_SAFE:-0}"
  CORE_FACTS=""; core_fact file "$file"; core_fact at "$at"; core_fact safe "$safe"
  core_answer session-stats session_stats_lines
}
session_stats_lines() {
  local h res
  h="$(head -n 1 "$file" 2>/dev/null || true)"; [[ "$h" == "# "* ]] || return 0
  res="$(sed -n '2s/^# in game: resolution \([0-9]*x[0-9]*\).*/\1/p' "$file" 2>/dev/null || true)"
  LC_ALL=C awk -v t="$at" -v h="$h" -v res="${res:--}" -v safe="$safe" '
    function field(k,   i, n, a) { n = split(h, a, " "); for (i = 1; i <= n; i++) if (index(a[i], k "=") == 1) return substr(a[i], length(k) + 2); return "-" }
    !/^#/ && NF >= 9 && $3 == "2" && $4 == "y" && $7 ~ /^[0-9]+$/ { n++; f += $7; lo += $8; m += $5; if ($5 + 0 > mx) mx = $5 + 0; c += $6 }
    END { if (n) printf "%s|%s|%s|%s|%s|%s|%d|%.0f|%.0f|%.0f|%d|%.0f|%s\n", t, field("runtime"), field("engine"), field("dx"), field("d3dmetal"), res, n, f / n, lo / n, m / n, mx, c / n, safe }' "$file" 2>/dev/null || true
}
session_stats_add() {
  local l; l="$(session_stats_line "$PERF_SERIES" "$(date +%s)")"
  [ -n "$l" ] || return 0
  { echo "$l" >> "$SESSION_STATS"; } 2>/dev/null || return 0
  trim_file "$SESSION_STATS" 200
}
# 견주기: 같은 Wine, 엔진, DirectX, 해상도인 판끼리 묶어서, 최근에 한 묶음부터 한 줄씩 찍어요.
#   cmp=<Wine>|<엔진>|<dx>|<D3DMetal>|<해상도>|<판 수>|<잰 분>|<FPS 평균>|<가장 낮은 1초 평균>|<메모리 평균 MB>|<메모리 최고 MB>|<CPU %>|<마지막 판 때>
# 평균은 잰 분만큼 무게를 둬요. 그리고 최근 30판을 game= 줄로 그대로 (새것부터).
cmd_compare() {
  # 이 기능 전에 한 판: 남아 있는 마지막 두 판의 1분 기록으로 한 번만 채워요 (끝난 때는 파일이 마지막으로 바뀐 때)
  if [ ! -f "$SESSION_STATS" ] && [ -d "$PLAY_DIR" ] && ! game_up; then
    local f l
    { : > "$SESSION_STATS"; } 2>/dev/null || { echo "compare_games=0"; return 0; }
    for f in "$PERF_SERIES.prev" "$PERF_SERIES"; do
      [ -f "$f" ] || continue
      l="$(session_stats_line "$f" "$(stat -f%m "$f" 2>/dev/null || stat -c%Y "$f" 2>/dev/null || date +%s)")"
      [ -z "$l" ] || echo "$l" >> "$SESSION_STATS"
    done
  fi
  [ -s "$SESSION_STATS" ] || { echo "compare_games=0"; return 0; }
  CORE_FACTS=""; core_answer compare compare_lines
}
compare_lines() {
  LC_ALL=C awk -F'|' 'NF >= 13 && $7 + 0 > 0 {
      k = $2 "|" $3 "|" $4 "|" $5 "|" $6
      if (!(k in n)) order[++cnt] = k
      n[k]++; mn[k] += $7; f[k] += $8 * $7; lo[k] += $9 * $7; m[k] += $10 * $7; if ($11 + 0 > mx[k]) mx[k] = $11 + 0; c[k] += $12 * $7; if ($1 + 0 > last[k]) last[k] = $1 + 0
      g[++games] = $0 }
    END {
      print "compare_games=" games + 0
      # 마지막 판이 최근인 묶음부터
      for (i = 1; i <= cnt; i++) idx[i] = order[i]
      for (i = 1; i <= cnt; i++) for (j = i + 1; j <= cnt; j++) if (last[idx[j]] > last[idx[i]]) { t = idx[i]; idx[i] = idx[j]; idx[j] = t }
      for (i = 1; i <= cnt; i++) { k = idx[i]
        printf "cmp=%s|%d|%d|%.0f|%.0f|%.0f|%d|%.0f|%d\n", k, n[k], mn[k], f[k] / mn[k], lo[k] / mn[k], m[k] / mn[k], mx[k], c[k] / mn[k], last[k] }
      for (i = games; i >= 1 && i > games - 30; i--) print "game=" g[i]
    }' "$SESSION_STATS" 2>/dev/null || echo "compare_games=0"
}
# 게임하는 동안 1분마다 한 줄: 게임 메모리, CPU, Metal HUD를 켰으면 FPS와 GPU 시간. 문제 보고에 요약과 함께 실려서,
# 보고가 쌓이면 README의 맥 호환성 표를 실제 숫자로 채워요. 게임이 지금 어느 화면(필드, 전투)에 있는지는 알 수 없어서,
# 게임 창이 뜬 뒤 처음 PERF_EARLY분은 '타이틀과 로그인', 그 뒤는 '플레이 중'으로 묶어요.
# 줄: "<게임 켠 뒤 분> <시각> <단계 0 창 전 / 1 처음 몇 분 / 2 그 뒤> <게임이 맨 앞 y/n> <게임 MB> <CPU %> <FPS 평균> <가장 낮은 1초 FPS> <GPU ms>"
cpu_secs() { # <pid>  지금까지 쓴 CPU 시간(초, 정수). ps의 time은 [[일-]시:]분:초.백분초예요
  ps -o time= -p "$1" 2>/dev/null | awk -F'[-:]' '{ n = NF; s = $n + 60 * $(n-1); if (n > 2) s += 3600 * $(n-2); if (n > 3) s += 86400 * $(n-3); printf "%d\n", s; f = 1 }
    END { if (!f) print "" }' || true
}
game_gfx_summary() { # 게임 안 그래픽 설정 (GameUserSettings.ini): 해상도, 프레임 제한, 수직 동기, 품질 단계
  local f q="" g v
  f="$(gus_file)"; [ -f "$f" ] || { echo "game settings file not found"; return 0; }
  for g in $PRESET_SG Texture AntiAliasing Resolution; do
    v="$(ini_get "$f" ScalabilityGroups "sg.${g}Quality")"; q="$q${q:+ }$g=${v:-?}"
  done
  echo "resolution $(ini_get "$f" /Script/Engine.GameUserSettings ResolutionSizeX)x$(ini_get "$f" /Script/Engine.GameUserSettings ResolutionSizeY), frame limit $(ini_get "$f" /Script/Engine.GameUserSettings FrameRateLimit | cut -d. -f1), VSync $(ini_get "$f" /Script/Engine.GameUserSettings bUseVSync), quality levels: $q"
}
# 실행기 로그에서 Metal HUD 기록 줄을 읽어요: "metal-HUD: <첫 프레임 번호>,<값>,<값>,<간격 ms>,<GPU ms>,<간격>,<GPU>,…" (1초에 한 줄).
# <시작 바이트>부터 끝까지 보고, 이미 센 프레임(번호가 <마지막 프레임> 이하)은 건너뛰어요.
# 찍는 값: "<FPS 평균> <가장 낮은 1초 FPS> <GPU ms 평균> <마지막 프레임>" (줄이 없으면 FPS 자리에 -)
hud_fps() { # <로그> <시작 바이트> <마지막 프레임>
  local file="$1" from="$2" last="$3"
  CORE_FACTS=""; core_fact file "$file"; core_fact from "$from"; core_fact last_frame "$last"
  core_answer hud-fps hud_fps_lines
}
hud_fps_lines() {
  { tail -c +"$(( from + 1 ))" "$file" 2>/dev/null || true; } | LC_ALL=C tr -d '\r' | LC_ALL=C awk -v last="$last" '
    { i = index($0, "metal-HUD: "); if (!i) next
      n = split(substr($0, i + 11), a, ","); if (n < 5) next
      fr = a[1] + 0; if (fr <= last) next
      k = 0; ms = 0; g = 0
      for (j = 4; j + 1 <= n; j += 2) { v = a[j] + 0; if (v <= 0) continue; ms += v; g += a[j + 1] + 0; k++ }
      if (k == 0) next
      if (ms / k < 1) { ms *= 1000; g *= 1000 }   # 초로 적힌 판이면 ms로
      f1 = k * 1000 / ms; if (low == "" || f1 < low) low = f1
      frames += k; tms += ms; tg += g; mx = fr + k - 1 }
    END { if (frames) printf "%.0f %.0f %.1f %d\n", frames * 1000 / tms, low, tg / frames, mx; else printf "- - - %d\n", last }' || true
}
# 게임이 스스로 다시 켜지면 프레임 번호가 처음부터 다시 가요. 앞 게임의 줄을 다시 읽으면 새 번호를 다 지난 것으로 알아서 (번호가 앞 게임을
# 넘을 때까지 FPS가 비고, 그림이 멈춘 것처럼 보여요) 그때의 로그 끝을 적어 두고 그 앞은 보지 않아요.
HUD_BASE_LOG=""; HUD_BASE=0
hud_rebase() { HUD_BASE_LOG="$(hud_log_now)"; HUD_BASE=0; [ -z "$HUD_BASE_LOG" ] || HUD_BASE="$(file_size "$HUD_BASE_LOG")"; }
hud_from_read() { # <로그> <지난번에 본 끝> <지금 크기>  어디서부터 읽을지: 줄이 잘리지 않게 조금 앞에서부터
  REPLY=$(( $2 > 8192 ? $2 - 8192 : 0 ))
  if [ "$1" = "$HUD_BASE_LOG" ] && [ "$HUD_BASE" -le "$3" ] && [ "$REPLY" -lt "$HUD_BASE" ]; then REPLY=$HUD_BASE; fi
}
hud_log_now() { local REPLY l; l="$(newest "$LOG_DIR"/launcher-*.log)"; if [ -n "$l" ]; then wine_log_tail_read "$l"; echo "$REPLY"; fi; }   # 실행기 로그에서 지금 쓰이는 조각
perf_lines() { local n; n="$(grep -vc '^#' "$1" 2>/dev/null || true)"; echo "${n:-0}"; }   # 기록 파일의 성능 줄 수
perf_begin() { # 새 판: 앞 판 기록(3분 넘게 적힌 것)은 .prev로 남기고, 맨 위에 이번 판의 설정을 적어요
  if [ "$(perf_lines "$PERF_SERIES")" -ge 3 ]; then mv -f "$PERF_SERIES" "$PERF_SERIES.prev" || missed "keep the record of the last game"; fi
  {
    echo "# $(date '+%Y-%m-%d %H:%M %z') engine=$(engine_current) dx=$(setting dx) metalfx=$(setting metalfx) metal_hud=$(setting metal_hud) retina=$(setting retina) runtime=$(runtime_active) game=$(game_version) display=${SILVER_DISPLAY:-unknown} d3dmetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo -) safe=${SILVER_SAFE:-0}"
    echo "# in game: $(game_gfx_summary)"
    echo "# performance mode: $(perf_mode_lines | tr '\n' ' ')"
  } 2>/dev/null > "$PERF_SERIES" || true
}
# 판 하나의 요약 (보고서용): 단계마다 몇 분, 게임 메모리 평균과 최고, CPU 평균, 그리고 게임이 맨 앞이고 Metal HUD가 켜져
# 있던 분의 FPS 평균, 가장 낮은 1초 FPS, GPU 시간
perf_summary() { # <기록 파일> <EARLY 분>
  local file="$1" early="$2"
  CORE_FACTS=""; core_fact file "$file"; core_fact early "$early"
  core_answer game-summary perf_summary_lines
}
perf_summary_lines() {
  LC_ALL=C awk -v early="$early" '
    /^#/ { next }
    NF >= 13 { p = $3; if ($10 != "-") { wcn[p]++; wc[p] += $10 } if ($11 != "-") { wgn[p]++; wg[p] += $11 }
      if ($12 != "-" && $12 + 0 > tc[p]) tc[p] = $12 + 0; if ($13 != "-" && $13 + 0 > tg[p]) tg[p] = $13 + 0 }
    NF >= 9 { p = $3; seen[p] = 1; n[p]++; m[p] += $5; if ($5 + 0 > mx[p]) mx[p] = $5 + 0; c[p] += $6
      if ($4 == "y" && $7 != "-") { fn[p]++; fs[p] += $7; gs[p] += $9; if (!(p in lo) || ($8 + 0 < lo[p])) lo[p] = $8 + 0 } }
    END {
      name[0] = "Before the game window"; name[1] = "First " early " min with the window (title and login, usually)"; name[2] = "After that (playing: field, combat)"
      for (p = 0; p <= 2; p++) {
        if (!seen[p]) continue
        printf "%s: %d min, game memory avg %.1f GB, peak %.1f GB, CPU avg %d%% (100%% = one core)", name[p], n[p], m[p] / n[p] / 1024, mx[p] / 1024, c[p] / n[p]
        if (wcn[p] || wgn[p]) printf ", power avg CPU %s W GPU %s W", (wcn[p] ? sprintf("%.1f", wc[p] / wcn[p]) : "?"), (wgn[p] ? sprintf("%.1f", wg[p] / wgn[p]) : "?")
        if (tc[p] || tg[p]) printf ", hottest CPU %s C GPU %s C", (tc[p] ? tc[p] : "?"), (tg[p] ? tg[p] : "?")
        if (fn[p]) printf ", FPS avg %d, lowest second %d, GPU %.1f ms a frame (%d min in front with Metal HUD)\n", fs[p] / fn[p], lo[p], gs[p] / fn[p], fn[p]
        else if (p) printf ", FPS not recorded (turn on Metal HUD in Settings > Graphics and keep the game in front)\n"
        else printf "\n"
      }
    }' "$file" 2>/dev/null || true
}
perf_report() { # 보고서의 State 아래에 넣는 줄들: 마지막 판, 그게 3분이 안 되면 그 앞 판도
  local f
  for f in "$PERF_SERIES" "$PERF_SERIES.prev"; do
    [ "$(perf_lines "$f")" -gt 0 ] || continue
    echo "- Performance, $( [ "$f" = "$PERF_SERIES" ] && echo 'last game' || echo 'the game before' ) ($(head -n 1 "$f" | cut -c3- | cut -d' ' -f1-3)):"
    sed -n 's/^# in game: /  - In-game settings: /p' "$f"
    perf_summary "$f" "$PERF_EARLY" | sed 's/^/  - /'
    [ "$(perf_lines "$f")" -lt 3 ] || break
  done
}
# 판마다 FPS 한 줄 (메인 화면의 평균 FPS): "<끝난 때> <FPS 평균> <가장 낮은 1초> <잰 분>". 창이 뜨고 PERF_EARLY분이
# 지난 뒤(타이틀·로그인 말고 실제로 노는 때), 게임이 맨 앞이던 분만 세요. 잰 분이 없으면 적지 않아요. 최근 50판만 남겨요.
fps_history_add() {
  local line
  CORE_FACTS=""; line="$(core_answer fps-history fps_history_lines)"
  [ -n "$line" ] || return 0
  { echo "$(date +%s) $line" >> "$FPS_HISTORY"; } 2>/dev/null || missed "keep the fps of this game"
  trim_file "$FPS_HISTORY" 50
}
fps_history_lines() {
  # 그 뒤 네 칸: 같은 분들의 CPU/GPU 평균 전력(W)과 가장 높았던 CPU/GPU 온도(°C) (spsensors, 못 읽었으면 -)
  LC_ALL=C awk '!/^#/ && NF >= 9 && $3 == "2" && $4 == "y" && $7 ~ /^[0-9]+$/ { n++; s += $7; if (lo == "" || $8 + 0 < lo) lo = $8 + 0
      if (NF >= 13) { if ($10 != "-") { c += $10; nc++ } if ($11 != "-") { g += $11; ng++ }
        if ($12 != "-" && $12 + 0 > ct) ct = $12 + 0; if ($13 != "-" && $13 + 0 > gt) gt = $13 + 0 } }
    END { if (n) printf "%.0f %d %d %s %s %s %s\n", s / n, lo, n, nc ? sprintf("%.1f", c / nc) : "-", ng ? sprintf("%.1f", g / ng) : "-", ct ? sprintf("%.0f", ct) : "-", gt ? sprintf("%.0f", gt) : "-" }' "$PERF_SERIES" 2>/dev/null || true
}
# 전력과 온도 (spsensors, 관리자 암호 없이 읽어요): 게임하는 동안 10초마다 한 줄을 SENSOR_SERIES에 적고, 1분마다 성능 줄에
# 그 1분의 평균 CPU/GPU 전력(W)과 가장 높았던 CPU/GPU 온도(°C)를 붙여요. 못 읽는 맥이면 "-"예요.
sensors_start() { # 도우미를 켜고 pid를 sp에 둬요 (감시꾼 셸에서 바로 불러요: 도우미는 부모가 없어지면 스스로 꺼져요)
  local b; b="$(res_exe spsensors)" && [ -x "$b" ] || return 0
  : > "$SENSOR_SERIES" 2>/dev/null || return 0
  "$b" 10 >> "$SENSOR_SERIES" 2>/dev/null &
  sp=$!
}
sensors_since() { # <epoch>  그 뒤 줄들의 "<CPU W 평균> <GPU W 평균> <CPU °C 최고> <GPU °C 최고>" (없으면 "- - - -")
  local since="$1"
  CORE_FACTS=""; core_fact since "$since"; core_answer sensors-since sensors_since_lines
}
sensors_since_lines() {
  [ -f "$SENSOR_SERIES" ] || { echo "- - - -"; return 0; }
  LC_ALL=C awk -v t="$since" '$1 + 0 > t + 0 && NF >= 5 {
      if ($2 != "-") { c += $2; nc++ } if ($3 != "-") { g += $3; ng++ }
      if ($4 != "-" && $4 + 0 > ct) ct = $4 + 0; if ($5 != "-" && $5 + 0 > gt) gt = $5 + 0 }
    END { printf "%s %s %s %s\n", nc ? sprintf("%.1f", c / nc) : "-", ng ? sprintf("%.1f", g / ng) : "-", ct ? sprintf("%.0f", ct) : "-", gt ? sprintf("%.0f", gt) : "-" }' \
    "$SENSOR_SERIES" 2>/dev/null || echo "- - - -"
}
# 메뉴 막대용 지금 값 (live_sample, 감시꾼이 10초마다): "<epoch> <FPS|-> <게임 메모리 MB|-> <CPU °C|-> <GPU °C|->"
# FPS는 그 10초 동안의 Metal HUD 기록 평균이에요. 판이 끝나면 지워요. status의 live= 줄로 앱에 가요 (30초 넘게 묵으면 안 내보내요).
LIVE_FILE="$PLAY_DIR/live"
LIVE_EVERY=10
live_sample() { # <게임 pid>  lhl loff lfr(감시꾼의 변수)를 이어 쓰고, 잰 게임 메모리를 live_mb에, FPS를 live_fps에 둬요
  local REPLY t sz hud fa mb ct="-" gt="-" last
  t="$(hud_log_now)"; if [ "$t" != "$lhl" ]; then lhl="$t"; loff=0; fi
  fa="-"
  if [ -n "$lhl" ]; then
    sz="$(file_size "$lhl")"; [ "$sz" -ge "$loff" ] || loff=0
    hud_from_read "$lhl" "$loff" "$sz"; hud="$(hud_fps "$lhl" "$REPLY" "$lfr")"; loff=$sz
    read -r fa _ _ t <<< "$hud"; if [[ "$t" =~ ^-?[0-9]+$ ]]; then lfr=$t; fi
  fi
  read -r mb _ _ _ <<< "$(wine_mem_sample "$1")"
  [[ "${mb:-}" =~ ^[0-9]+$ ]] && [ "$mb" -gt 0 ] || mb="-"
  live_mb="$mb"; live_fps="${fa:--}"
  last="$(tail -n 1 "$SENSOR_SERIES" 2>/dev/null || true)"
  if [ -n "$last" ]; then read -r t _ _ ct gt <<< "$last"; [[ "${t:-}" =~ ^[0-9]+$ ]] && [ $(( $(date +%s) - t )) -le 30 ] || { ct="-"; gt="-"; }; fi
  write_from "$LIVE_FILE" echo "$(date +%s) ${fa:--} $mb ${ct:--} ${gt:--}" || true   # lint: ok swallowed a sample, the next one comes in seconds
}
midnight() { date -j -v0H -v0M -v0S +%s 2>/dev/null || date -d "$(date +%Y-%m-%d)" +%s; }   # 오늘 0시 (앞은 맥, 뒤는 리눅스의 date)
# <지금> [status]  플레이 시간과 최근 5판의 FPS, 전력, 온도 줄. status면 playtime_last 줄은 빼요 (앱의 상태 확인에는 안 써요)
playtime_lines() {
  local now="$1" t0 os="" v="" log=/dev/null last=1
  [ "${2:-}" != status ] || last=0
  t0="$(midnight)"
  if [ -f "$PLAY_LOG" ] && [ -r "$PLAY_LOG" ]; then log="$PLAY_LOG"; fi
  if [ -f "$PLAY_OPEN" ]; then read -r os _ v _ 2>/dev/null < "$PLAY_OPEN" || true; [[ ! "$v" =~ ^[0-9]{1,12}$ ]] || os="$v"; fi   # 열려 있는 판은 지금까지로 쳐요
  LC_ALL=C awk -v t0="$t0" -v w0="$((now - 7 * 86400))" -v os="$os" -v now="$now" -v last="$last" '
      function add(a, b, part,   s) {
        if (a !~ /^[0-9]+$/ || b !~ /^[0-9]+$/ || length(a) > 12 || length(b) > 12 || !(b + 0 > a + 0)) return
        a += 0; b += 0; tot += b - a; if (part != "slept") n++
        s = (a > t0 + 0 ? a : t0 + 0); if (b > s) today += b - s
        s = (a > w0 + 0 ? a : w0 + 0); if (b > s) week += b - s
        if (b > le) { le = b; ld = b - a }
      }
      { add($1, $2, $3) }
      END { if (os != "") add(os, now)
            printf "playtime_total=%d\nplaytime_today=%d\nplaytime_week=%d\nplaytime_sessions=%d\n", tot, today, week, n
            if (last) printf "playtime_last=%d %d\n", le, ld }' < "$log"
  if [ ! -f "$FPS_HISTORY" ]; then echo "fps_games=0"; echo "sensor_games="; return 0; fi
  # 최근 5판(파일의 끝 5줄)의 FPS: 잰 분만큼 무게를 둔 평균, 판마다 가장 낮은 1초의 평균, 판 수.
  # 전력과 온도 (0.4.4부터 적어요): 잰 분만큼 무게를 둔 CPU/GPU 평균 전력, 판마다 가장 높았던 온도의 평균
  LC_ALL=C awk '{ r[NR % 5] = $0 }
    END {
      for (i = (NR > 5 ? NR - 4 : 1); i <= NR; i++) { $0 = r[i % 5]
        if ($2 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ && $4 > 0) { fg++; fm += $4; fs += $2 * $4; fl += $3 }
        if ($4 ~ /^[0-9]+$/ && $4 > 0 && NF >= 8) {
          if ($5 != "-") { cm += $4; c += $5 * $4; pc++ } if ($6 != "-") { gm += $4; g += $6 * $4; pgg++ }
          if ($7 != "-") { ct += $7; nct++ } if ($8 != "-") { gt += $8; ngt++ } }
      }
      if (fg) printf "fps_avg=%.0f\nfps_low=%.0f\nfps_games=%d\n", fs / fm, fl / fg, fg; else print "fps_games=0"
      if (pc) printf "power_cpu_w=%.1f\n", c / cm; if (pgg) printf "power_gpu_w=%.1f\n", g / gm   # 맥에 따라 CPU 전력은 못 읽어요 (M5 Pro)
      pg = pc > pgg ? pc : pgg; if (pg) printf "power_games=%d\n", pg
      if (nct) printf "temp_cpu_c=%.0f\n", ct / nct; if (ngt) printf "temp_gpu_c=%.0f\n", gt / ngt
      print "sensor_games=" (pg > nct ? (pg > ngt ? pg : ngt) : (nct > ngt ? nct : ngt)) }' "$FPS_HISTORY" 2>/dev/null || true
}
cmd_playtime() { # 모두, 오늘, 최근 7일, 판 수, 마지막 판 (초)
  play_close_stale
  local now; now="$(date +%s)"
  CORE_FACTS=""; core_fact now "$now"; core_answer playtime playtime_all
}
playtime_all() { playtime_lines "$now"; }
