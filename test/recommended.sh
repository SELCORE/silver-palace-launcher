#!/bin/bash
# "Apply recommended settings" is a real reset: ray tracing, fsr frame gen and your own env vars end up off, and nothing that
# remembers the old values turns them back on later. Temp folder, no Wine, no game.
#   test/recommended.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home0"; mkdir -p "$HOME"
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
# 24 GB always: on an 8 GB mac low-spec is what gets recommended (test/perf-mode.sh has that one). a real game or launcher on the machine that runs this must not count
fn() { /bin/bash -c '. "$1"; game_up() { [ -n "${GAME:-}" ]; }; launcher_up() { return 1; }; mac_memory_mb() { echo 24576; }; eval "$2"' _ "$T/lib.sh" "$1" 2>&1; }
fresh() { N=$((N + 1)); SILVER_HOME="$T/home$N"; S="$SILVER_HOME/settings.conf"; }   # every case gets its own data folder
risky() { fresh; mkdir "$SILVER_HOME"; printf 'raytracing=1\nfsr_metalfx=1\nenv_vars=D3DM_MTL4=1 A=b*\nproxy=127.0.0.1:7890\ntpshell=1\nengine=dxmt\n' > "$S"; }
now() { fn 'for k in raytracing fsr_metalfx env_vars; do printf "%s;" "$(setting $k)"; done'; }
off() { fn cmd_mac_check | sed -n 's/^rec_off=//p'; }

echo "== says what it will turn off, then does it"
risky; before="$(cksum "$S")"
ok "only looking: named" "$(off)" "raytracing fsr_metalfx env_vars"
ok "only looking: nothing changed" "$(cksum "$S")" "$before"
ok "apply says done" "$(fn 'cmd_mac_check --apply' | tail -1)" "mac_check=applied"
ok "all three are off" "$(now)" "0;0;;"
ok "proxy, tpshell and engine stay" "$(fn 'echo "$(setting proxy) $(setting tpshell) $(setting engine)"')" "127.0.0.1:7890 1 dxmt"
ok "nothing left to turn off" "$(off)" ""
before="$(sort "$S")"; fn 'cmd_mac_check --apply' >/dev/null; ok "second time: same settings" "$(sort "$S")" "$before"
fresh; ok "first run, no folder yet" "$(fn 'cmd_mac_check --apply' | tail -1) $(now)" "mac_check=applied 0;0;;"
risky; GAME=1 fn 'cmd_mac_check --apply' >/dev/null; ok "game running: off for the next start" "$(now)" "0;0;;"

echo "== nothing brings them back"
risky; fn 'cmd_low_spec on' >/dev/null; ok "low-spec on is named too" "$(off)" "env_vars low_spec"
fn 'cmd_mac_check --apply' >/dev/null; fn 'cmd_low_spec off' >/dev/null; ok "low-spec off afterwards" "$(now)" "0;0;;"
low() { fn 'for k in metalfx metal_hud wine_log launcher_close; do printf "%s;" "$(setting $k)"; done'; }
risky; printf 'metalfx=1\nmetal_hud=1\nwine_log=2\nlauncher_close=0\n' >> "$S"; fn 'cmd_low_spec on' >/dev/null
ok "sanity: low-spec turns metalfx and the others off" "$(low)" "0;0;0;1;"
fn 'cmd_mac_check --apply' >/dev/null; ok "what low-spec had changed is back" "$(low) $(now)" "1;1;2;0; 0;0;;"
risky; fn 'cmd_low_spec on' >/dev/null; printf 'metalfx=%%\nwine_log=9\nmetal_hud\n\001\002' > "$SILVER_HOME/low-spec.saved"
ok "garbage in the low-spec note: still done" "$(fn 'cmd_mac_check --apply' | grep -c '^mac_check=applied') $(now)" "1 0;0;;"
arm() { risky; printf 'low_spec=0\nengine=d3dmetal\ndx=12\nraytracing=1\nfsr_metalfx=1\n' > "$SILVER_HOME/settings-before-arm64"; }
arm; fn 'cmd_mac_check --apply' >/dev/null; fn 'arm64_settings arm64' >/dev/null
ok "back from arm64 wine afterwards" "$(now)" "0;0;;"
ok "the other values from before arm64 still come back" "$(fn 'setting dx')" 12
arm; fn 'cmd_set raytracing 0' >/dev/null; fn 'arm64_settings arm64' >/dev/null
ok "sanity: without the reset arm64 does bring ray tracing back" "$(now | cut -d';' -f1)" 1

echo "== broken on purpose"
run_with() { fn "$1; cmd_mac_check --apply"; }
full='write_from() { return 1; }'
risky; before="$(cksum "$S")"; out="$(run_with "$full")"
ok "full disk: doesn't say done" "$(grep -c '^mac_check=applied' <<< "$out")" 0
ok "full disk: says why" "$(grep -c '^오류: ' <<< "$out")" 1
ok "full disk: settings whole" "$(cksum "$S")" "$before"
arm; ok "full disk with an arm64 note: doesn't say done" "$(run_with "$full" | grep -c '^mac_check=applied')" 0
risky; out="$(run_with 'eval "real_$(declare -f write_from)"; write_from() { echo x >> "$HOME/writes"; [ "$(grep -c x "$HOME/writes")" -lt 3 ] && real_write_from "$@"; }')"   # counted in a file: settings are written in a subshell
ok "disk full half way: doesn't say done" "$(grep -c '^mac_check=applied' <<< "$out")" 0
ok "disk full half way: what is left is still named" "$(off)" "env_vars"
fn 'cmd_mac_check --apply' >/dev/null; ok "and pressing it again finishes" "$(now)" "0;0;;"
risky; head -c 3000 /dev/urandom > "$SILVER_HOME/settings-before-arm64"
ok "garbage in the arm64 note: still done" "$(run_with : | grep -c '^mac_check=applied') $(now)" "1 0;0;;"
echo "passed $PASS, failed $FAIL"; [ "$FAIL" = 0 ]
