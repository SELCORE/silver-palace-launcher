#!/bin/bash
# One performance setting (quiet, balanced, performance, low-spec) for graphics, battery, heavy features and the kind of Wine.
# What it says always comes from the real values: nobody's settings change before they pick, and a mix that is none of the four is
# called custom, with what differs. Then the same with a full disk and a kill at every write. Temp folder, no Wine, no game.
#   test/perf-mode.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home0"; mkdir -p "$HOME"
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
cat > "$T/fakes.sh" <<'E2'
game_up() { [ -n "${GAME:-}" ]; }; launcher_up() { return 1; }; on_battery() { [ -n "${BATTERY:-}" ]; }; has_battery() { [ -z "${DESKTOP:-}" ]; }
core_on() { return 1; }; lite_ready() { [ -z "${NOLITE:-}" ]; }; arm64_ready() { :; }; launcher_renew() { :; }; sleep() { :; }
# the n-th small file can't be written any more (FULL), or the command is killed right there (KILL)
eval "real_$(declare -f write_from)"
write_from() {
  echo x >> "$HOME/writes"; local n; n="$(grep -c x "$HOME/writes")"
  if [ -n "${KILL:-}" ] && [ "$n" -ge "$KILL" ]; then kill -9 $$; exit 9; fi
  [ -z "${FULL:-}" ] || [ "$n" -lt "$FULL" ] || return 1
  real_write_from "$@"
}
E2
fn() { rm -f "$HOME/writes"; /bin/bash -c '. "$1/lib.sh"; . "$1/fakes.sh"; eval "$2"' _ "$T" "$1" 2>&1; }
fresh() { # [game] [wine]: a data folder of its own, with a game that ran once, with a Wine
  N=$((N + 1)); SILVER_HOME="$T/home$N"; S="$SILVER_HOME/settings.conf"; mkdir -p "$SILVER_HOME"; : > "$S"; U="$(fn gus_file)"
  case " $* " in *" wine "*) mkdir -p "$SILVER_HOME/wine/bin"; printf '#!/bin/sh\n' > "$SILVER_HOME/wine/bin/wine"; chmod +x "$SILVER_HOME/wine/bin/wine" ;; esac
  case " $* " in *" game "*) mkdir -p "${U%/*}"; levels 144 3 3 ;; esac
}
levels() { { printf '[/Script/Engine.GameUserSettings]\r\nFrameRateLimit=%s.000000\r\nResolutionSizeX=2560\r\nResolutionSizeY=1440\r\n[ScalabilityGroups]\r\n' "$1"
  for g in ViewDistance Shadow GlobalIllumination Reflection PostProcess Effects Foliage Shading Landscape; do printf 'sg.%sQuality=%s\r\n' $g "$2"; done; printf 'sg.TextureQuality=%s\r\nsg.AntiAliasingQuality=1\r\n' "$3"; } > "$U"; }
val() { tr -d '\r' < "$U" | sed -n "s/^$1=//p"; }
put() { local kv; for kv in "$@"; do grep -v "^${kv%%=*}=" "$S" > "$T/s"; echo "$kv" >> "$T/s"; cp "$T/s" "$S"; done; }
is() { fn cmd_perf_mode | sed -n 's/^perf_mode=//p; s/^perf_near=/ /p; s/^perf_diff=/ /p' | tr -d '\n' | sed 's/ *$//'; }   # "<mode> <near> <what differs>"
pick() { fn "cmd_perf_mode $1"; }
back() { fn cmd_perf_mode | sed -n 's/^perf_back=//p'; }
whole() { cat "$S" "$U" 2>/dev/null | cksum; }

echo "== someone who already plays: only looked at, never changed"
fresh game wine; put metalfx=1 metal4=0; before="$(whole)"
ok "own graphics: custom, and near nothing" "$(is)" "custom  graphics"; ok "looking changed nothing" "$(whole)" "$before"
for m in "quiet 60 1 2" "balanced 60 2 3" "performance 120 3 3"; do read -r name f q t <<< "$m"; levels $f $q $t
  put power_preset=1; ok "$name set with the old buttons is $name" "$(is)" "$name $name"
  put power_preset=0
  [ $name = quiet ] && want="quiet quiet" || want="custom $name battery"; ok "$name without the battery switch" "$(is)" "$want"
  ok "$name on a mac without a battery" "$(DESKTOP=1 is)" "$name $name"
done
levels 60 1 2; put runtime_flavor=lite; ok "quiet with the low-spec Wine: near low-spec, says what is missing" "$(is)" "custom low metalfx vram_cap"
levels 60 2 3; ok "balanced with the low-spec Wine" "$(is)" "custom balanced battery wine"
fresh game wine; put metalfx=1; fn 'cmd_low_spec on' > /dev/null; ok "the old low-spec switch, the low-spec Wine not in yet" "$(is)" "custom low wine"
put runtime_flavor=lite; ok "and with it" "$(is)" "low low"

echo "== picking one"
for m in quiet balanced performance; do
  fresh game wine; put metalfx=1 raytracing=1; out="$(pick $m)"
  ok "$m: that is what it is afterwards" "$(sed -n 's/^perf_mode=//p' <<< "$out") $(is)" "$m $m $m"
  ok "$m: resolution, anti-aliasing and the heavy features stay" "$(val ResolutionSizeX) $(val sg.AntiAliasingQuality) $(fn 'echo $(setting metalfx)$(setting raytracing)')" "2560 1 11"
  ok "$m: what was there is backed up, no Wine change" "$(grep -rl 'FrameRateLimit=144' "$SILVER_HOME/backups" | wc -l | tr -d ' ') $(grep -c runtime_suggest <<< "$out")" "1 0"
  before="$(whole)"; pick $m > /dev/null; ok "$m: a second press changes nothing" "$(whole)" "$before"
done
ok "a mac without a battery: the battery switch isn't touched" "$(fresh game wine; DESKTOP=1 pick balanced > /dev/null; grep -c power_preset "$S")" 0
fresh game wine; put metalfx=1 metal_hud=1 launcher_close=0; out="$(pick low)"
ok "low-spec: asks for its Wine, custom until it is in" "$(grep -c '^runtime_suggest=lite' <<< "$out") $(is)" "1 custom low wine"
put runtime_flavor=lite; ok "low-spec with its Wine" "$(is) $(back)" "low low 1"
sed -i.b 's/^ResolutionSizeX=.*/ResolutionSizeX=1280/' "$U"   # changed in the game in the meantime
out="$(pick balanced)"; put runtime_flavor=standard
ok "from low-spec to balanced: asks for the normal Wine" "$(grep -c '^runtime_suggest=standard' <<< "$out") $(is) $(back)" "1 balanced balanced 0"
ok "from low-spec to balanced: the switches are back, the new resolution stays" "$(fn 'echo $(setting metalfx)$(setting metal_hud)$(setting launcher_close)') $(tr -d '\r' < "$U" | grep -c 'ResolutionSizeX=1280')" "110 1"
fresh game wine; put metalfx=1; pick low > /dev/null; pick low > /dev/null; fn 'cmd_low_spec off' > /dev/null
ok "low-spec twice, then back to before: all of it" "$(fn 'setting metalfx') $(val FrameRateLimit) $(val sg.ShadowQuality)" "1 144.000000 3"
fresh game wine; pick low > /dev/null; levels 90 2 2; pick low > /dev/null
ok "low-spec again after a change in the game: that one is backed up" "$(is) $(grep -rl 'FrameRateLimit=90' "$SILVER_HOME/backups" | wc -l | tr -d ' ')" "custom low wine 1"
n="$(ls "$SILVER_HOME/backups" | wc -l)"; pick low > /dev/null; ok "and a press without a change backs nothing up" "$(ls "$SILVER_HOME/backups" | wc -l)" "$n"
fresh game wine; rm -rf "$SILVER_HOME/backups"; : > "$SILVER_HOME/backups"; fn 'cmd_low_spec on' > /dev/null 2>&1; r=$?
ok "low-spec when the graphics can't be backed up: said, and nothing changed" "$((r != 0)) $([ -e "$SILVER_HOME/low-spec.saved" ] && echo on || echo off) $(val FrameRateLimit)" "1 off 144.000000"
rm "$SILVER_HOME/backups"; fn 'cmd_low_spec on' > /dev/null; fn 'cmd_low_spec off' > /dev/null; ok "and once there is room: there and back" "$(val FrameRateLimit) $(val sg.ShadowQuality)" "144.000000 3"
fresh game wine; pick quiet > /dev/null; levels 60 0 1; ok "changed in the game's menu: near the one that was picked" "$(is)" "custom quiet graphics"
fresh game wine; put runtime_flavor=arm64; pick quiet > /dev/null; ok "arm64 Wine: quiet is not low-spec" "$(is)" "quiet quiet"
out="$(pick low)"; ok "arm64 Wine: low-spec leaves the Wine alone" "$(grep -c runtime_suggest <<< "$out") $(is)" "0 low low"
fresh game wine; touch "$SILVER_HOME/wine/.silver-custom"; out="$(pick low)"; ok "own Wine: left alone too" "$(grep -c runtime_suggest <<< "$out") $(is)" "0 low low"
fresh game wine; ok "no low-spec Wine in this version" "$(NOLITE=1 pick low | sed -n 's/^perf_mode=//p')" low

echo "== before the first game start"
fresh; ok "nothing picked" "$(is)" "none"
for m in quiet balanced performance; do pick $m > /dev/null; ok "$m waits for the game's file" "$(is) $(fn 'setting start_preset')" "$m $m $m"; done
pick low > /dev/null; ok "low-spec: its Wine is chosen for the first install" "$(is) $(fn 'setting runtime_flavor')" "low low lite"
mkdir -p "${U%/*}"; levels 240 3 3; fn start_preset_apply > /dev/null; ok "and quiet goes in at the second start" "$(is) $(val FrameRateLimit)" "low low 60.000000"
fresh; pick low > /dev/null; pick none > /dev/null; ok "back to the game's own" "$(is) $(fn 'echo $(setting start_preset)$(setting runtime_flavor)')" "none standard"
fresh; pick low > /dev/null; fn 'cmd_low_spec off' > /dev/null; ok "low-spec off before the first start: quiet isn't put in later" "[$(fn 'setting start_preset')]" "[]"

echo "== next to battery, recording and displays"
fresh game wine; pick performance > /dev/null; BATTERY=1 fn power_preset > /dev/null
ok "on battery: still performance, only quiet for now" "$(val FrameRateLimit) $(is) $(fn cmd_perf_mode | grep perf_on_battery)" "60.000000 performance performance perf_on_battery=1"
fresh game wine; pick balanced > /dev/null; put rec_mode=1 rec_fps=30; fn rec_apply > /dev/null; ok "recording at 30: still balanced" "$(val FrameRateLimit) $(is)" "30.000000 balanced balanced"
fresh game wine; pick quiet > /dev/null; for d in "1920x1080@1 60" "1512x982@2 120"; do read -r a b <<< "$d"; SILVER_DISPLAY=$a SILVER_REFRESH=$b fn display_auto_apply > /dev/null; done
ok "quiet stays 60 on a 120 Hz screen, the resolution follows" "$(is) $(val FrameRateLimit) $(val ResolutionSizeX)" "quiet quiet 60.000000 1512"

echo "== recommended settings land on one of the four"
for mac in "8 8 low" "16 10 quiet" "24 16 balanced" "48 40 performance"; do read -r mem gpu want <<< "$mac"; fresh; put metalfx=1
  out="$(fn "mac_memory_mb() { echo $((mem * 1024)); }; ioreg() { echo '\"gpu-core-count\" = $gpu'; }; mac_air() { return 1; }; cmd_mac_check --apply")"
  ok "$mem GB, $gpu GPU cores" "$(sed -n 's/^rec_perf=//p' <<< "$out") $(is)" "$want $want $want"; done
eight() { fn 'mac_memory_mb() { echo 8192; }; mac_air() { return 1; }; cmd_mac_check '"$1"; }
fresh game wine; put metalfx=1 raytracing=1; out="$(eight --apply)"; put runtime_flavor=lite
ok "8 GB with a game: low-spec, asks for its Wine" "$(grep -c '^runtime_suggest=lite' <<< "$out") $(sed -n 's/^preset=//p' <<< "$out") $(is)" "1 quiet low low"
ok "nothing more to turn off" "$(eight '' | sed -n 's/^rec_off=//p')" ""
eight --apply > /dev/null; fn 'cmd_low_spec off' > /dev/null; ok "twice, then back: graphics and MetalFX as before, ray tracing stays off" "$(val FrameRateLimit) $(fn 'echo $(setting metalfx)$(setting raytracing)')" "144.000000 10"

echo "== two at once, through the real command line"
mkdir -p "$T/bin"; printf '#!/bin/bash\nexit 1\n' > "$T/bin/pgrep"; chmod +x "$T/bin/pgrep"   # no game of another test on this machine
ctl() { PATH="$T/bin:$PATH" /bin/bash "${CTL:-$PWD/silverctl.sh}" "$@" 2>&1; }
lost=0; seen=""; for i in 1 2 3 4 5 6 7 8; do fresh game wine; put metalfx=1 metal_hud=1; ctl perf-mode low > "$T/a" & ctl perf-mode balanced > "$T/b"; wait
  m="$(is | cut -d' ' -f2)"; seen="$seen $m"; case "$m $(back) $(fn 'echo $(setting metalfx)$(setting metal_hud)')" in "low 1 00"|"balanced 0 11") ;; *) lost=$((lost + 1)); echo "    $(is), back $(back)" ;; esac; grep -h '^오류' "$T/a" "$T/b"; done
ok "low-spec and balanced at once, 8 times: one after the other, no switch is lost" "$lost" 0
fresh game wine; before="$(whole)"; ( exec -a "bash silverctl.sh install-runtime" sleep 30 ) & h=$!; sleep 0.3; echo "$h silverctl.sh install-runtime" > "$SILVER_HOME.changing"
ok "while Wine is being changed: refused, nothing changed" "$(for m in "perf-mode quiet" "low-spec on" "preset quiet" "mac-check --apply"; do ctl $m; done | grep -c '진행 중이에요') $([ "$(whole)" = "$before" ] && echo same)" "4 same"
ok "only asking still works, a pulled plug says nothing" "$(ctl perf-mode | grep -c '^perf_mode=') $(ctl power-switch)" "1 power_switch=none"; kill $h

echo "== broken on purpose"
fresh game wine; put metalfx=1; before="$(whole)"; for m in quiet balanced performance low none x '"a b"'; do out="$(GAME=1 pick "$m")"; grep -q '^오류: ' <<< "$out" || echo "    no error for $m"; done
ok "game running: refused, nothing changed" "$(whole)" "$before"
ok "nonsense: refused" "$(for m in none x '"a b"' QUIET; do pick "$m"; done | grep -c '^오류: ')" 4
# from every state to every state, cut off at every write: afterwards nothing false is said, and one more press gets there
start() { fresh game wine; put metalfx=1 metal_hud=1; [ "$1" = own ] || pick "$1" > /dev/null; case "$1" in low) put runtime_flavor=lite ;; esac; }
for how in FULL KILL; do lies=0 stuck=0 lost=0 tried=0
  for from in own low; do for to in quiet performance low; do [ $from != $to ] || continue
    for n in 1 2 4 8 12; do
      start $from; out="$(env $how=$n /bin/bash -c '. "$1/lib.sh"; . "$1/fakes.sh"; cmd_perf_mode "$2"' _ "$T" $to 2>&1 < <(rm -f "$HOME/writes"))"; tried=$((tried + 1))
      said="$(sed -n 's/^perf_near=//p' <<< "$out")"; [ -z "$said" ] || [ "$said" = "$(is | cut -d' ' -f2)" ] || { lies=$((lies + 1)); echo "    $how=$n $from -> $to said $said, is $(is)"; }
      rmdir "$S.lock" 2>/dev/null; out="$(pick $to)"; w="$(sed -n 's/^runtime_suggest=//p' <<< "$out")"; [ -z "$w" ] || put "runtime_flavor=$w"
      [ "$(is)" = "$to $to" ] || { stuck=$((stuck + 1)); echo "    $how=$n $from -> $to: $(is)"; }
      if [ $to != low ]; then [ "$(fn 'echo $(setting metalfx)$(setting metal_hud)')" = 11 ] || { lost=$((lost + 1)); echo "    $how=$n $from -> $to lost a switch"; }; fi
    done
  done; done
  ok "$how at 5 places, $tried changes: says what is, one more press finishes, no switch is lost" "$lies $stuck $lost" "0 0 0"
done
fresh game wine; pick balanced > /dev/null; head -c 400 /dev/urandom > "$SILVER_HOME/.perf-mode"; head -c 400 /dev/urandom > "$SILVER_HOME/.preset-battery"; ok "garbage in the notes: still read from the values" "$(is)" "balanced balanced"
fresh game wine; : > "$U"; ok "an empty settings file of the game" "$(is)" "custom  graphics"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
