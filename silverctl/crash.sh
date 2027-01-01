# shellcheck shell=bash
# crash: why the last game ended

# 게임(UE5)은 멈추거나 GPU가 응답하지 않으면 크래시 폴더(Saved/Crashes/<이름>)에 CrashContext.runtime-xml을 남기고 꺼져요.
# CrashType이 GPUCrash(GPU 오류)나 Hang(멈춤, UE의 5초 GPU 시간 초과도 여기로 와요)이면 판이 끝날 때 짧은 보고서를 남기고
# 앱이 한 번 알려요. MetalFX(DLSS)를 켠 채 4K 아주 높음 설정에서 대화 장면으로 넘어갈 때 GPU 시간 초과로 꺼졌다는 보고가
# 있어서 (레딧, M5 Max), 그때 MetalFX가 켜져 있었는지도 적어요. 끄는 건 사용자가 고르게 해요.
ue_crash_globs() { # UE 크래시 폴더들 (정리의 crashes 항목도 써요)
  ls -d "$(game_dir)"/SilverPalace/Saved/Crashes/* "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved/Crashes/* 2>/dev/null || true
}
# 게임이 꺼질 때마다 쌓이는 크래시 폴더와 덤프는 새것 10개씩만 남겨요 (GPU 오류 보고는 판이 끝날 때 이미 읽었어요)
crash_prune() {
  local list
  list="$(ue_crash_globs)"
  [ -z "$list" ] || printf '%s\n' "$list" | while IFS= read -r d; do [ -d "$d" ] && printf '%s\t%s\n' "$(stat -f %m "$d" 2>/dev/null || stat -c %Y "$d" 2>/dev/null || echo 0)" "$d"; done \
    | sort -rn | tail -n +11 | cut -f2- | while IFS= read -r d; do [ -n "$d" ] && rm -rf "$d"; done
  ls -t "$DRIVE_C"/users/*/AppData/Local/CrashDumps/*.dmp 2>/dev/null | tail -n +11 | while IFS= read -r d; do rm -f "$d"; done
  return 0
}
metalfx_active() { [ "$(setting metalfx)" = 1 ] && [ "$(engine_current)" = d3dmetal ]; }
# arm64 Wine에서 DLSS를 MetalFX로 돌리는 compatdb 규칙 (안 쓰면 빈 줄). DXMT의 nvngx.dll은 DX11만 돼서, DX11을 직접 골랐을 때만 켜요 (자동은 DX12).
# 이 확장이 켜진 프로그램은 그래픽 카드를 NVIDIA로 알아서, 게임 실행 파일에만 걸어요
arm64_nvext_rule() {
  runtime_arm64 && [ "$(setting metalfx)" = 1 ] && [ "$(setting dx)" = 11 ] || return 0
  echo 'exe=SilverPalaceClient-Win64-Shipping.exe;nvext=true'
}
# FSR 프레임 생성 다리를 쓸 수 있으면 그 폴더(안에 x86_64-windows/)를 찍어요: 설정이 켜져 있고, MetalFX가 켜진 D3DMetal이고,
# D3DMetal이 4 이상(MetalFX 프레임 보간은 GPTK 4부터)이고, 앱에 DLL이 들어 있을 때만
fsr_metalfx_dir() {
  [ "$(setting fsr_metalfx)" = 1 ] && metalfx_active && ! runtime_arm64 || return 1   # arm64 Wine엔 D3DMetal이 없어요
  local v; v="$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || true)"
  [ "${v%%.*}" -ge 4 ] 2>/dev/null || return 1
  local dll; dll="$(res_exe fsrmfx/x86_64-windows/amd_fidelityfx_framegeneration_dx12.dll)" || return 1
  dirname "$(dirname "$dll")"
}
metal4_active() { # D3DMetal 4 이상이 Metal 4로 그려요
  local v; v="$(cut -d. -f1 "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || true)"
  [ "$(setting metal4)" = 1 ] && [ "$(engine_current)" = d3dmetal ] && [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -ge 4 ]
}
# UE 파일을 글자로 읽어요 (UTF-16으로 쓰였어도 읽히게 NUL을 지워요)
ue_text() { LC_ALL=C tr -d '\000\r' < "$1" 2>/dev/null || true; }
# CrashContext.runtime-xml 글(ue_text로 한 번 읽은 것)의 칸 하나
ue_field() { # <글> <칸 이름>
  # 값이 여러 줄이면(오류 문구가 그래요) 줄을 이어 붙여서 봐요
  printf '%s\n' "$1" | LC_ALL=C awk -v k="$2" 'BEGIN { o = "<" k ">"; c = "</" k ">" }
    !on { i = index($0, o); if (!i) next; on = 1; $0 = substr($0, i + length(o)) }
    { j = index($0, c); if (j) { v = v (v == "" ? "" : " ") substr($0, 1, j - 1); print v; exit } v = v (v == "" ? "" : " ") $0 }' | LC_ALL=C cut -c1-300 || true
}
# GPU 쪽 멈춤인가요: GPUCrash, 또는 오류 문구나 크래시 로그가 GPU를 말하는 Hang. 게임이 계속 돈 짧은 멈춤 기록
# (IsStall=true)이나 GPU와 상관없는 게임 스레드 멈춤은 빼요.
# 오류 문구에서는 GPU 낱말이면 되고, 로그에서는 (어느 로그에나 있는 그래픽 카드 이름 줄 말고) 멈춤을 말하는 줄만 봐요
GPU_HANG_RE='gpu|d3d12|dxgi|device ?removed|device ?lost|breadcrumb|metal'
GPU_HANG_LOG_RE='gpu ?(crash|timeout|hang|fault)|device ?(removed|hung|lost|reset)|dxgi_error|breadcrumb|not completed after|submissionsignored|commandbuffercallbackerror'
# Metal이 GPU 작업을 버렸다는 줄: 게임은 Wine 출력(실행기 로그 launcher-*.log와 그 꼬리 조각, 바로 켤 때 play-*.log)에 찍혀요.
# 12/15-12/19 멈춤 네 번 모두 "MTL4CommandQueueErrorDomain error 1"(Timeout)이었고, UE는 "Hang detected on GameThread"만
# 남기거나 크래시 폴더를 아예 안 남겼어요.
GPU_QUEUE_RE='MTL4CommandQueueErrorDomain|kIOGPUCommandBufferCallbackError|MTLCommandBufferErrorDomain|\[D3DMetal[]:]'
# 숨긴 실행기가 여러 판 동안 떠 있으면 로그 하나에 앞 판의 줄도 있어서, 판이 시작될 때 로그마다 크기를 적어 두고
# (gpu_log_marks) 그 뒤에 붙은 부분만 봐요. 꼬리 조각이 돌아서 작아졌으면 처음부터 봐요.
GPU_LOG_MARKS="$PLAY_DIR/gpu-log-marks"
gpu_log_files() { local f; for f in "$LOG_DIR"/launcher-*.log "$LOG_DIR"/launcher-*.log.tail-[ab] "$LOG_DIR"/play-*.log "$GPU_LIVE"; do [ -f "$f" ] && echo "$f"; done; return 0; }
gpu_log_marks() { local f; mkdir -p "$PLAY_DIR"; gpu_log_files | while IFS= read -r f; do printf '%s\t%s\n' "$(stat -f%z "$f" 2>/dev/null || echo 0)" "$f"; done > "$GPU_LOG_MARKS"; }
gpu_queue_errors() { # <판 시작 시각>  그 뒤에 쓰인 Wine 로그에서 그런 줄 (마지막 20줄)
  local f off sz
  gpu_log_files | while IFS= read -r f; do
    [ "$(stat -f%m "$f" 2>/dev/null || echo 0)" -ge "$1" ] || continue
    off="$(awk -F'\t' -v f="$f" '$2 == f {print $1; exit}' "$GPU_LOG_MARKS" 2>/dev/null || true)"
    sz="$(stat -f%z "$f" 2>/dev/null || echo 0)"
    [[ "$off" =~ ^[0-9]+$ ]] && [ "$off" -le "$sz" ] || off=0
    tail -c "+$((off + 1))" "$f" 2>/dev/null | grep -aE "$GPU_QUEUE_RE" || true
  done | tail -n 20 | LC_ALL=C cut -c1-400
}
ue_gpu_crash() { # <크래시 폴더> [Wine 로그에 GPU 오류가 있었으면 1]
  local x l
  x="$(ue_text "$1/CrashContext.runtime-xml")"
  [ "$(ue_field "$x" IsStall)" = true ] && return 1
  case "$(ue_field "$x" CrashType)" in
    GPUCrash) return 0 ;;
    Hang)
      [ "${2:-0}" = 1 ] && return 0
      ue_field "$x" ErrorMessage | grep -iE "$GPU_HANG_RE" >/dev/null && return 0
      for l in "$1"/*.log; do
        [ -f "$l" ] && ue_text "$l" | grep -iE "$GPU_HANG_LOG_RE" >/dev/null && return 0
      done ;;
  esac
  return 1
}
# 게임 중 GPU 멈춤 (12/20 제보: 경고 화면에서 소리만 나고 화면이 그대로). GPU 작업 하나가 시간을 넘기면
# (kIOGPUCommandBufferCallbackErrorTimeout) macOS가 그 뒤 게임의 그래픽 작업을 버려요(...SubmissionsIgnored). 게임은 계속 돌아서
# 소리는 나고 CPU도 써서 멈춤 감지(hang_mark)에 안 걸리고, 이 줄은 Wine 로그에 안 남고 macOS 로그에만 남아요.
# 판 동안 macOS 로그에서 게임 프로세스의 그 줄만 받아 GPU_LIVE에 적어요 (log stream, 관리자 권한 필요 없음).
# GPU 멈춤 기록: 같은 판에서 화면 멈춤(stall)과 판 끝의 GPU 멈춤 기록(crash)이 둘 다 나와도 한 번으로 세요. 앱은 MetalFX나
# Metal 4를 켠 판에서 멈춤이 두 번 쌓이면 다음 게임시작 때 둘을 끄자고 한 번 물어봐요 (status gpu_hangs).
gpu_hang_note() { # <stall|crash> <MetalFX 0/1> <Metal 4 0/1> <판 시작 시각>
  local last=0
  [[ "${4:-}" =~ ^[0-9]+$ ]] || return 0
  mkdir -p "$PLAY_DIR"
  last="$(tail -n 1 "$GPU_HANGS" 2>/dev/null | awk '{print $1 + 0}' || true)"; [[ "$last" =~ ^[0-9]+$ ]] || last=0
  [ "$last" -ge "$4" ] && return 0
  echo "$(date +%s) ${2:-0} ${3:-0} $1" >> "$GPU_HANGS"
  trim_file "$GPU_HANGS" 20
}
gpu_live_stop() {
  local p; p="$(cat "$GPU_LIVE_PID" 2>/dev/null || true)"
  # 그 pid가 아직 우리가 띄운 log인지 보고 꺼요 (pid가 다른 프로세스에 다시 쓰였을 수 있어요)
  if [[ "$p" =~ ^[0-9]+$ ]] && [ "$(ps -o comm= -p "$p" 2>/dev/null | sed 's:.*/::')" = log ]; then kill "$p" 2>/dev/null || true; fi
  rm -f "$GPU_LIVE_PID"
}
gpu_live_start() { # <게임 pid>
  [[ "${1:-}" =~ ^[0-9]+$ ]] && [ -x /usr/bin/log ] || return 0
  gpu_live_stop
  # 조건을 둘로 나눠 써요: log가 맨 위에 찍는 조건 줄에 오류 이름 전체가 들어가지 않게 (GPU_QUEUE_RE에 걸리지 않게)
  # D3DMetal의 fault도 받아요: 12/20 16:35 멈춤은 레이 트레이싱을 켠 판에서 D3DMetal이 "Unknown geometry type 2"(FATAL)를
  # 남긴 0.3초 뒤부터 그림이 멈췄는데 GPU 시간 초과 줄은 없었어요 (줄 머리에 [D3DMetal:…]가 붙어요)
  /usr/bin/log stream --style compact \
    --predicate "processID == $1 AND ((eventMessage CONTAINS \"kIOGPUCommandBuffer\" AND eventMessage CONTAINS \"CallbackError\") OR (subsystem == \"D3DMetal\" AND messageType == fault))" \
    2>/dev/null >> "$GPU_LIVE" &
  { echo $! > "$GPU_LIVE_PID"; } 2>/dev/null || kill $! 2>/dev/null   # 못 적으면 나중에 끌 사람이 없어요
}
# 버리는 줄이 GPU_STALL_SECS초 넘게 이어지면 화면이 멈춘 걸로 봐요 (한 번 시간을 넘기고 곧 풀리는 판도 있어서 바로 알리지 않아요).
# 앱이 띠로 알리고, 판이 끝나면 gpu_crash_scan이 GPU 멈춤 기록을 남겨요.
# 멈추면 macOS가 버린 작업마다 한 줄씩 1초에 1000줄 넘게 찍어요 (맥 12/20: 10초에 11,747줄, 2.9MB). 멈춤 표시를 남기거나
# 파일이 GPU_LIVE_MAX바이트를 넘으면 받기를 그만둬요 (기록과 보고서에는 그때까지 받은 줄이면 충분해요).
GPU_STALL_SECS=10
GPU_LIVE_MAX=8000000
gpu_live_check() { # <지금> ; 상태는 전역 gls_first(이어지기 시작한 때), gls_seen(마지막으로 늘어난 때), gls_n(그때까지 줄 수), 본 것은 watch_look이 look_*에 둬요
  local n="$look_ignored"
  [ -f "$GPU_LIVE" ] || return 0
  [ -f "$GPU_LIVE_PID" ] || return 0   # 이번 판은 이미 그만 받았어요
  # D3DMetal이 fault를 남기면 그 판은 그림이 바로 멈췄어요 (12/20 16:35): 기다리지 않고 멈춤으로 봐요
  if [ "$look_fault" = 1 ]; then
    # MetalFX/Metal 4 멈춤 수에는 넣지 않아요 (레이 트레이싱 쪽 안내가 따로 떠요). 그 순간의 로그만 떠 둬요
    if [ ! -f "$GPUSTALL_FLAG" ]; then echo "$1" > "$GPUSTALL_FLAG"; incident_capture gpu-fault & inc_done=1; fi
    gpu_live_stop; return 0
  fi
  # 8MB가 차도록 버린 작업이면 잠깐 걸린 게 아니에요 (맥 12/20: 시작하고 6-7초 만에 찼어요): 10초를 기다리지 않고 남겨요
  if [ "$look_bytes" -gt $GPU_LIVE_MAX ]; then
    if [ "$n" -gt 0 ] && [ ! -f "$GPUSTALL_FLAG" ]; then echo "$1" > "$GPUSTALL_FLAG"; gpu_stalled "$1"; fi
    gpu_live_stop; return 0
  fi
  [ "$n" -gt "$gls_n" ] || return 0
  # 한동안 안 늘다가 다시 나온 줄은 새로 걸린 거예요: 한참 전에 걸렸다 풀린 것과 이어서 세면 멀쩡한 게임을 멈췄다고 알리고, 감시도 거기서 끝나요
  if [ -z "$gls_first" ] || [ $(( $1 - gls_seen )) -gt $GPU_STALL_SECS ]; then gls_first=$1; fi
  gls_seen=$1; gls_n=$n
  if [ ! -f "$GPUSTALL_FLAG" ] && [ $(( $1 - gls_first )) -ge $GPU_STALL_SECS ]; then
    echo "$1" > "$GPUSTALL_FLAG"; gpu_live_stop; gpu_stalled "$1"
  fi
  return 0
}
# 화면이 멈춘 걸 알아챈 순간 (play-watch의 start, mfx, mtl4를 읽어요): 멈춤을 세고, 그 순간의 로그와 macOS GPU 오류를 바로 떠 둬요.
# 앱이 곧 게임을 다시 켜거나 사용자가 강제로 끄면 실행기 로그가 새로 시작되고, macOS 로그도 오래 두지 않아서예요.
gpu_stalled() { # <때>
  gpu_hang_note stall "${mfx:-0}" "${mtl4:-0}" "${start:-0}"
  incident_capture gpu-stall &
  inc_done=1
}
gpu_crash_scan() { # <판 시작 시각> <그 판의 MetalFX 0/1> <그 판의 Metal 4 0/1> [wait]
  local d t best="" bt=0 f l i x="" k v q qe=0
  [[ "${1:-}" =~ ^[0-9]+$ ]] || return 0
  # 게임이 꺼진 뒤 UE의 크래시 보고 도구가 폴더를 마저 쓸 시간을 줘요 (도구가 떠 있으면 30초까지)
  if [ "${4:-}" = wait ]; then
    sleep 3
    for i in $(seq 10); do pgrep -f 'CrashReportClient' >/dev/null 2>&1 || break; sleep 3; done
  fi
  q="$(gpu_queue_errors "$1")"; [ -n "$q" ] && qe=1
  while IFS= read -r d; do
    t="$(stat -f%m "$d/CrashContext.runtime-xml" 2>/dev/null || echo 0)"
    [ "$t" -ge "$1" ] && [ "$t" -gt "$bt" ] && ue_gpu_crash "$d" "$qe" && { bt=$t; best="$d"; }
  done < <(ue_crash_globs)
  # 크래시 폴더가 없어도 Metal이 GPU 작업을 버렸으면 남겨요 (12/17, 12/18 멈춤은 폴더가 없었어요)
  [ -n "$best" ] || [ $qe = 1 ] || return 0
  mkdir -p "$LOG_DIR" "$PLAY_DIR"
  f="$LOG_DIR/gpu-crash-$(date +%Y%m%d-%H%M%S).txt"; [ -n "$best" ] && x="$(ue_text "$best/CrashContext.runtime-xml")"
  {
    echo "Silver Palace GPU hang report, $(date '+%Y-%m-%d %H:%M:%S %z')"
    if [ -n "$best" ]; then
      echo "Unreal crash folder: $(basename "$best"), written $(date -r "$bt" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '?')"
    else echo "Unreal crash folder: none"; fi
    echo "CrashType: $(ue_field "$x" CrashType)"
    echo "ErrorMessage: $(ue_field "$x" ErrorMessage)"
    echo "MetalFX on for this game: $([ "${2:-0}" = 1 ] && echo yes || echo no)"
    echo "Metal 4 on for this game: $([ "${3:-0}" = 1 ] && echo yes || echo no)"
    echo "Settings now: engine=$(engine_current) metalfx=$(setting metalfx) metal4=$(setting metal4) raytracing=$(setting raytracing) vram_cap_mb=$(vram_cap_mb) fsr_metalfx=$(setting fsr_metalfx) fsr_fps=$(setting fsr_fps) dx=$(setting dx) D3DMetal=$(cat "$ENGINE_DIR/d3dmetal/VERSION" 2>/dev/null || echo none) runtime=$(runtime_active)"
    echo
    echo "--- Crash context fields"
    for k in CrashGUID IsStall SecondsSinceStart EngineVersion BuildVersion GameName UserActivityHint GameStateName \
             Misc.PrimaryGPUBrand Misc.CPUBrand MemoryStats.TotalPhysical MemoryStats.UsedPhysical; do
      v="$(ue_field "$x" "$k")"; [ -n "$v" ] && echo "$k: $v"
    done
    if [ -n "$q" ]; then echo; echo "--- Metal GPU errors in the Wine log"; echo "$q"; fi
    for l in ${best:+"$best"/*.log}; do
      [ -f "$l" ] || continue
      echo; echo "--- $(basename "$l"), lines about the GPU, then the last lines"
      ue_text "$l" | grep -iE "$GPU_HANG_RE|$GPU_HANG_LOG_RE|timeout|hang" | tail -n 40 | LC_ALL=C cut -c1-400 || true
      echo "..."; tail -c 65536 "$l" | LC_ALL=C tr -d '\000\r' | tail -n 40 | LC_ALL=C cut -c1-400 || true
    done
  } 2>/dev/null | redact > "$f"
  echo "$(date +%s) ${2:-0} ${3:-0} $f" > "$GPUCRASH_FLAG"
  gpu_hang_note crash "${2:-0}" "${3:-0}" "$1"
}
# GPU 멈춤 말고도 게임이 죽으면 흔적은 두 군데 남아요: macOS 크래시 보고서(~/Library/Logs/DiagnosticReports/wine*.ips,
# Wine의 유닉스 쪽이 죽었을 때)와 UE 크래시 폴더(Saved/Crashes). 둘 다 나중에 지워지거나(정리, 게임, 다른 Wine으로 바꿀 때)
# 덮여서, 판이 끝날 때 짧게 떠서 logs/crash-<때>.txt로 남겨요 (문제 보고에 들어가요). 2026-12-20 맥: 강제 종료 14판 중 2판이
# DXMT의 Metal 중단(SIGTRAP, "Command encoder released without endEncoding")으로 끝났는데 런처 기록엔 아무것도 없었어요.
IPS_DIR="$HOME/Library/Logs/DiagnosticReports"
ips_get() { # <본문 JSON 파일> <키 경로>  plutil로 값 하나 (없으면 빈칸)
  plutil -extract "$2" raw -o - "$1" 2>/dev/null || true
}
ips_ours() { # <.ips>  이 런처의 Wine이 남긴 보고서인가요
  # macOS는 보고서의 경로를 가려요 ("\/Users\/USER\/Library\/Application Support\/Silver Palace Launcher\/*\/wine.app\/…"):
  # 앱에서 켠 게임은 coalitionName이 이 앱이고, 터미널에서 켰으면 procPath에 남는 데이터 폴더 이름으로 봐요 (맥 2026-12-20)
  local bn; bn="$(basename "$APP_HOME")"
  LC_ALL=C grep -aqE '"coalitionName" *: *"'"${LAUNCHER_ID//./\\.}"'"' "$1" 2>/dev/null && return 0
  LC_ALL=C grep -qF -e "/$bn/" -e "\\/$bn\\/" < <(LC_ALL=C grep -a -m 1 '"procPath"' "$1" 2>/dev/null)
}
ips_summary() { # <.ips>  이 런처의 Wine이 남긴 보고서의 요약
  local f="$1" b ft i img sym loc name
  b="$(mktemp "${TMPDIR:-/tmp}/silver-ips.XXXXXX")" || return 1
  tail -n +2 "$f" 2>/dev/null > "$b"
  echo "macOS crash report: $(basename "$f")"
  echo "Process: $(ips_get "$b" procName) (parent $(ips_get "$b" parentProc))"
  echo "Exception: $(ips_get "$b" exception.type) $(ips_get "$b" exception.signal); termination: $(ips_get "$b" termination.indicator)"
  plutil -extract asi json -o - "$b" 2>/dev/null | tr -d '\n' | LC_ALL=C cut -c1-400 && echo   # Metal/libc가 남긴 중단 이유
  ft="$(ips_get "$b" faultingThread)"
  if [[ "$ft" =~ ^[0-9]+$ ]]; then
    echo "Crashed thread $ft: $(ips_get "$b" "threads.$ft.name")"
    for ((i = 0; i < 30; i++)); do
      img="$(ips_get "$b" "threads.$ft.frames.$i.imageIndex")"; [ -n "$img" ] || break
      sym="$(ips_get "$b" "threads.$ft.frames.$i.symbol")"; loc="$(ips_get "$b" "threads.$ft.frames.$i.symbolLocation")"
      name="$(ips_get "$b" "usedImages.$img.name")"
      printf '%2d %s %s%s\n' "$i" "${name:-?}" "${sym:-?}" "${loc:+ +$loc}"
    done
  fi
  rm -f "$b"
}
crash_scan() { # <판 시작 시각> [wait]
  local f d t k v x n=0 out ips="" ue="" NL=$'\n'
  [[ "${1:-}" =~ ^[0-9]+$ ]] || return 0
  # macOS는 죽은 프로세스의 보고서를 몇 초 뒤에 써요
  [ "${2:-}" = wait ] && sleep 5
  for f in "$IPS_DIR"/wine*.ips; do
    [ -f "$f" ] || continue
    t="$(stat -f%m "$f" 2>/dev/null || echo 0)"; [ "$t" -ge "$1" ] || continue
    ips_ours "$f" || continue   # 다른 Wine(CrossOver 같은)의 것은 빼요
    ips="$ips$f$NL"; n=$((n + 1))
  done
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    t="$(stat -f%m "$d/CrashContext.runtime-xml" 2>/dev/null || echo 0)"; [ "$t" -ge "$1" ] || continue
    ue="$ue$d$NL"
    # 잠깐 멈췄다는 기록(IsStall)은 게임이 계속 돌면서도 남겨요: 튕긴 걸로 치지 않고, 다른 기록이 있을 때 같이 적기만 해요
    [ "$(ue_field "$(ue_text "$d/CrashContext.runtime-xml")" IsStall)" = true ] || n=$((n + 1))
  done < <(ue_crash_globs)
  [ $n -gt 0 ] || return 0
  mkdir -p "$LOG_DIR" "$PLAY_DIR"
  out="$LOG_DIR/crash-$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "Silver Palace crash record, $(date '+%Y-%m-%d %H:%M:%S %z')"
    echo "Game started: $(date -r "$1" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '?'); runtime=$(runtime_active) engine=$(engine_current) dx=$(setting dx) metalfx=$(setting metalfx) metal4=$(setting metal4)"
    if [ -f "$AUTOQUIT_FLAG" ] && [ "$(cat "$AUTOQUIT_FLAG" 2>/dev/null || echo 0)" -ge "$1" ]; then echo "The launcher's hang auto quit ended this game"; fi
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      echo; ips_summary "$f" || true
    done <<< "$ips"
    while IFS= read -r d; do
      [ -n "$d" ] || continue
      x="$(ue_text "$d/CrashContext.runtime-xml")"
      echo; echo "Unreal crash folder: $(basename "$d")"
      for k in CrashType IsStall ErrorMessage SecondsSinceStart GameStateName; do
        v="$(ue_field "$x" "$k")"; [ -n "$v" ] && echo "$k: $v"
      done
    done <<< "$ue"
  } 2>/dev/null | redact > "$out"
  flag_since "$STOP_FLAG" "$1" && return 0   # 강제 종료한 판: 끄다가 남은 기록이라 파일로만 두고 알리지 않아요
  echo "$(date +%s) $out" > "$CRASH_FLAG"
}
# 판이 끝나면 그 판의 기록에서 꺼진 원인을 한 낱말로 골라 CAUSE_FLAG에 "<때> <원인>"으로 남겨요 (status의 crash_cause).
# 앱이 그 낱말에 맞는 설명과 한 번에 고치는 단추(crash-fix)를 보여 줘요. 원인 낱말:
#   rt      D3DMetal이 "Unknown geometry type"을 남겼어요 = 레이 트레이싱 (맥 12/20 16:35 화면 멈춤, 12/22 04:23-04:29 네 번 튕김)
#   oom     UE 크래시 기록의 오류 문구가 메모리(그래픽 메모리) 부족이에요 (문구로만 봐요. 이 게임에서 본 적은 아직 없어요)
#   wine    macOS 크래시 보고서가 남았어요 (Wine 쪽이 죽음), 원인은 몰라요
#   game    UE 크래시 폴더만 남았어요 (게임 쪽이 죽음), 원인은 몰라요
# 남기지 않는 판: 사용자가 강제 종료한 판(그때 남는 크래시 기록은 끄는 중에 생긴 거예요. rt는 그래도 남겨요), GPU 멈춤으로 꺼진 판
# (gpu_crash 알림이 따로 있어요), 멈춤 자동 종료와 메모리 지킴이가 끈 판 (각자 알림이 있어요).
CAUSE_FLAG="$PLAY_DIR/crash-cause"
BAD_ENDS="$PLAY_DIR/bad-ends"   # 잘못 끝난 판마다 "<때> <원인> <안전 모드 0/1>" (최근 20줄): 되풀이되면 앱이 안전 모드를 권해요
RT_FAULT_RE='Unknown geometry type'
OOM_RE='out of (video )?memory|ran out of memory|outofmemory|E_OUTOFMEMORY|0x8007000E'
# 그 판 뒤에 쓰인 기록에 레이 트레이싱 흔적이 있나요: 런처가 뜬 GPU 기록(gpu-crash-*.txt)의 D3DMetal 줄, 또는 게임 크래시
# 폴더 원본의 CreateStateObject(레이 트레이싱에서만 부르는 D3D12 함수). 12/22 04:29 판은 D3DMetal 줄 없이 이것만 남았어요.
rt_crash_files() { # <판 시작 때>
  local f d t
  for f in "$LOG_DIR"/gpu-crash-*.txt; do
    [ -f "$f" ] || continue
    t="$(stat -f%m "$f" 2>/dev/null || echo 0)"; [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -ge "$1" ] || continue
    LC_ALL=C grep -aqE "$RT_FAULT_RE" "$f" 2>/dev/null && return 0
  done
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    t="$(stat -f%m "$d/CrashContext.runtime-xml" 2>/dev/null || echo 0)"; [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -ge "$1" ] || continue
    LC_ALL=C grep -aqE "$RT_FAULT_RE|CreateStateObject" < <(ue_text "$d/CrashContext.runtime-xml") && return 0
  done < <(ue_crash_globs 2>/dev/null || true)
  return 1
}
crash_cause() { # <판 시작 때>  원인 낱말을 찍어요 (없으면 아무것도)
  local CORE_FACTS="" since="${1:-}"
  [[ "$since" =~ ^[0-9]{1,12}$ ]] || return 0
  if core_on; then
    core_fact since "$since"; core_fact game_folder "$(game_dir)"
    core_fact ray_tracing_pattern "$RT_FAULT_RE"; core_fact gpu_error_pattern "$GPU_QUEUE_RE"; core_fact no_memory_pattern "$OOM_RE"
  fi
  core_answer crash-cause crash_cause_word
}
crash_cause_word() { crash_cause_look "$since"; }   # Swift 판: core/CrashCause.swift
crash_cause_look() {
  local rec=""
  if LC_ALL=C grep -aqE "$RT_FAULT_RE" "$GPU_LIVE" 2>/dev/null || LC_ALL=C grep -aqE "$RT_FAULT_RE" < <(gpu_queue_errors "$1") || rt_crash_files "$1"; then echo rt; return 0; fi
  flag_since "$STOP_FLAG" "$1" && return 0
  flag_since "$GPUCRASH_FLAG" "$1" && return 0
  flag_since "$AUTOQUIT_FLAG" "$1" && return 0
  flag_since "$MEMQUIT_FLAG" "$1" && return 0
  flag_since "$CRASH_FLAG" "$1" || return 0
  rec="$(awk '{ $1 = ""; sub(/^ /, ""); print; exit }' "$CRASH_FLAG" 2>/dev/null || true)"
  [ -f "$rec" ] || { echo game; return 0; }
  if LC_ALL=C grep -aiqE "$OOM_RE" < <(LC_ALL=C grep -aiE '^ErrorMessage:' "$rec"); then echo oom
  elif LC_ALL=C grep -aq '^macOS crash report:' "$rec"; then echo wine
  else echo game; fi
}
# 판이 끝날 때 한 번 (감시꾼, 그리고 감시꾼 없이 닫는 판): 원인을 남기고, 잘못 끝난 판을 세요
session_verdict() { # <판 시작 때> <그 판에서 화면 멈춤을 봤으면 1>
  local c="" now; now="$(date +%s)"
  [[ "${1:-}" =~ ^[0-9]+$ ]] || return 0
  mkdir -p "$PLAY_DIR"
  c="$(crash_cause "$1")" || c=""
  # 못 써도(디스크 가득, 폴더 문제) 판을 닫는 나머지 일은 계속해요
  if [ -n "$c" ]; then { echo "$now $c" > "$CAUSE_FLAG"; } 2>/dev/null || true; fi
  # 잘못 끝난 판: 원인이 잡혔거나, GPU 멈춤(화면 멈춤 포함)이나 멈춤 자동 종료로 끝났어요. 메모리 지킴이는 빼요 (macOS 쪽 일이에요)
  if [ -z "$c" ]; then
    if flag_since "$GPUCRASH_FLAG" "$1" || [ "${2:-0}" = 1 ]; then c=gpu
    elif flag_since "$AUTOQUIT_FLAG" "$1"; then c=hang; fi
  fi
  if [ -n "$c" ]; then
    { echo "$now $c ${SILVER_SAFE:-0}" >> "$BAD_ENDS"; } 2>/dev/null || true
    trim_file "$BAD_ENDS" 20
  fi
  # 안전 모드 판의 결과: 앱이 '안전 모드로는 괜찮았어요, 이 값으로 계속 쓸까요?'를 물어봐요
  if [ "${SILVER_SAFE:-0}" = 1 ]; then { echo "$now $(( now - $1 )) $([ -n "$c" ] && echo bad || echo ok)" > "$SAFE_RESULT"; } 2>/dev/null || true; fi
  return 0
}
# 원인을 한 번에 고쳐요 (앱의 알림 단추). 게임이 꺼져 있을 때만 게임 설정 파일을 건드려요.
cmd_crash_fix() { # <원인>
  case "${1:-}" in
    rt)
      [ "$(setting raytracing)" = 0 ] || cmd_set raytracing 0 >/dev/null
      if game_up; then echo "crash_fix=rt later"; else game_settings_apply rt_off; echo "crash_fix=rt"; fi ;;
    *) die "모르는 원인이에요: %s" "${1:-}" ;;
  esac
  rm -f "$CAUSE_FLAG"
}
