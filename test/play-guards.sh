#!/bin/bash
# Ray tracing off really off, and the "gpu work ignored by macos" watch (#18). Temp folder, no Wine, no game.
#   test/play-guards.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" PATH="$T/bin:$PATH"; mkdir -p "$HOME" "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"; chmod +x "$T/bin/stat"
fi
grep -v '^main "\$@"$' "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
# <code>  runs in a fresh bash with silverctl's functions, like the launcher does (set -e and all)
fn() { /bin/bash -c '. "$1"; eval "$2"' _ "$T/lib.sh" "$1" 2>&1; }
W="$SILVER_HOME/wine"; G="$SILVER_HOME/prefix/drive_c/Games/SilverPalace"; INI="$G/SilverPalace/Saved/Config/WindowsClient/GameUserSettings.ini"
mkdir -p "$W" "$(dirname "$INI")"
set_ini() { printf '[/Script/Engine.GameUserSettings]\r\nFrameRateLimit=60\r\n\r\n[RayTracing]\r\nr.RayTracing.EnableinGame=%s\r\nsg.RayTracingQuality=3\r\n\r\n[Other]\r\nx=1\r\n' "$1" > "$INI"; }
rt() { grep -a 'EnableinGame' "$INI" | tr -d '\r' | cut -d= -f2; }
envs() { fn 'wine_env env' | grep -c "^$1\$"; }

echo "== ray tracing"
echo d3dmetal > "$W/.silver-engine"; : > "$SILVER_HOME/settings.conf"
set_ini True; ok "off: game file is turned off" "$(fn rt_off_apply | tail -1) $(rt)" "rt_off_applied=1 False"
ok "other lines and CRs stay" "$(tr -d '\r' < "$INI" | md5sum 2>/dev/null || tr -d '\r' < "$INI" | md5)" "$(set_ini False; tr -d '\r' < "$INI" | md5sum 2>/dev/null || tr -d '\r' < "$INI" | md5)"
ok "every line still ends in CR" "$(grep -c $'\r$' "$INI")" "$(wc -l < "$INI" | tr -d ' ')"
set_ini False; before="$(cksum "$INI")"; fn rt_off_apply; ok "already off: file untouched" "$(cksum "$INI")" "$before"
ok "off: D3DMetal is told so" "$(envs D3DM_SUPPORT_DXR=0) $(envs D3DM_SUPPORT_DXR=1)" "1 0"
set_ini 1; fn rt_off_apply >/dev/null; ok "also when the game wrote 1" "$(rt)" False
echo raytracing=1 > "$SILVER_HOME/settings.conf"; set_ini True; fn rt_off_apply; ok "on: left alone" "$(rt)" True
ok "on: passed as on" "$(envs D3DM_SUPPORT_DXR=0) $(envs D3DM_SUPPORT_DXR=1)" "0 1"
: > "$SILVER_HOME/settings.conf"; echo dxmt > "$W/.silver-engine"; fn rt_off_apply; ok "dxmt: left alone" "$(rt) $(envs 'D3DM_SUPPORT_DXR=.')" "True 0"
echo d3dmetal > "$W/.silver-engine"; rm "$INI"; ok "no settings file: no error" "$(fn 'rt_off_apply; echo rc=$?')" "rc=0"; ok "and none is made" "$([ -e "$INI" ] && echo made || echo none)" none
: > "$INI"; ok "empty file: no error" "$(fn 'rt_off_apply; echo rc=$?')" "rc=0"
head -c 5000 /dev/urandom > "$INI"; before="$(cksum "$INI")"; ok "garbage file: no error, untouched" "$(fn 'rt_off_apply; echo rc=$?') $(cksum "$INI")" "rc=0 $before"
set_ini True; chmod 555 "$(dirname "$INI")"; chmod 444 "$INI"
fn '( rt_off_apply ) >/dev/null 2>&1 || true; echo go on' > "$T/o"; ok "read-only file: game start goes on" "$(tail -1 "$T/o")" "go on"; chmod -R u+w "$G"

echo "== stalled gpu watch"
P="$SILVER_HOME/playtime"; mkdir -p "$P"
line='2026-12-20 22:07:41.1 Df wine[1:2] (IOGPUFamily) Execution of the command buffer was aborted (kIOGPUCommandBufferCallbackErrorSubmissionsIgnored)'
tmo="${line/SubmissionsIgnored/Timeout}"
# <seconds between checks> <what each check adds> ; prints flag time or none
watch() { rm -f "$P/gpu-stall"; : > "$P/gpu-live.log"; echo 999999 > "$P/gpu-live.pid"
  fn 'gls_first=""; gls_n=0; now=1000; for a in '"$1"'; do case $a in I) echo "$L" >> "$GPU_LIVE" ;; T) echo "$O" >> "$GPU_LIVE" ;; F) awk -v l="$L" "BEGIN { for (i = 0; i < 60000; i++) print l }" >> "$GPU_LIVE" ;; esac; gpu_live_check $now; now=$((now + 5)); done; cat "$GPUSTALL_FLAG" 2>/dev/null || echo none'; }
export L="$line" O="$tmo"
ok "quiet log" "$(watch '- - - -')" none
ok "one timeout that recovers" "$(watch 'T - - - -')" none
ok "a short burst that ends" "$(watch 'I - - - -')" none
ok "keeps being ignored: flagged after 10 s" "$(watch 'T I I I I')" 1015
ok "flood: flagged at once" "$(watch 'F - -')" 1000
ok "no log file: no error" "$(rm -f "$P/gpu-live.log" "$P/gpu-stall"; fn 'gls_first=""; gls_n=0; gpu_live_check 5; echo rc=$?')" "rc=0"
ok "stop leaves other programs alone" "$(sleep 30 & p=$!; echo $p > "$P/gpu-live.pid"; fn gpu_live_stop; kill -0 $p && echo alive; kill $p)" alive
ok "odd pid is refused" "$(echo 'x; rm' > "$P/gpu-live.pid"; fn 'gpu_live_stop; gpu_live_start abc; echo rc=$?')" "rc=0"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
