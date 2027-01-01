#!/bin/bash
# Things that broke when the beta became 0.5.0: download limit and hours, display settings next to battery and recording mode,
# "the game crashed" after a force quit or a short stall, the wine kind after a snapshot, what uninstall leaves. Temp folder, no Wine, no game.
#   test/beta-merge.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/Silver Palace Launcher" PATH="$T/bin:$PATH" TMPDIR="$T"; mkdir -p "$HOME" "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"; chmod +x "$T/bin/stat"
fi
./test/one-file.sh --lib "$CTL" > "$T/lib.sh"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fn() { /bin/bash -c '. "$1"; eval "$2"' _ "$T/lib.sh" "$1" 2>&1; }
H="$SILVER_HOME" C="$SILVER_HOME/prefix/drive_c"; G="$C/Games/SilverPalace"; INI="$G/SilverPalace/Saved/Config/WindowsClient/GameUserSettings.ini"
fresh() { rm -rf "${H:?}"; mkdir -p "$(dirname "$INI")" "$H/wine/bin" "$H/playtime" "$C/windows/system32"; : > "$H/settings.conf"; }

echo "== download limit and hours"
fresh; mkdir -p "$G/Downloading"
gov() { # <setting line>  a fake official launcher downloads while the governor runs for a few rounds
  echo "$1" > "$H/settings.conf"; rm -f "$T/signals"; echo 0 > "$T/n"
  fn 'game_dir() { echo "'"$G"'"; }; launcher_up() { n=$(($(cat "'"$T"'/n") + 1)); echo $n > "'"$T"'/n"; [ $n -le 4 ]; }
    launcher_pids() { echo 4242; }; pid_ours() { true; }; game_up() { false; }; play_starting() { false; }
    kill() { echo "$1" >> "'"$T"'/signals"; }; sleep() { head -c 40000000 /dev/zero > "'"$G"'/Downloading/$(cat "'"$T"'/n").$1.$RANDOM"; }
    cmd_dl_govern; echo done' | tail -1
  rm -f "$G"/Downloading/*
}
ok "speed limit: runs to the end" "$(gov dl_limit=1)" "done"
ok "speed limit: the launcher is really paused" "$(grep -c -- -STOP "$T/signals" 2>/dev/null | awk '{print ($1 > 0)}')" 1
h=$((10#$(date +%H))); ok "outside the hours: runs to the end" "$(gov "dl_hours=$(( (h + 2) % 24 ))-$(( (h + 3) % 24 ))")" "done"
ok "outside the hours: paused" "$(grep -c -- -STOP "$T/signals" 2>/dev/null | awk '{print ($1 > 0)}')" 1

# the governor dies (killed, out of memory) while it holds the launcher still: real processes, the keeper has to notice
held() { # <setting line> <held file yes/no>  prints the launcher's state after a while
  local l k g i; echo "$1" > "$H/settings.conf"; mkdir -p "$G/Downloading"; echo x > "$G/Downloading/part"; rm -f "$H/.dl-govern.pid" "$H/.dl-held" "$H/.launcher-keeper.pid"
  sleep 60 & l=$!; kill -STOP $l
  [ "$2" = no ] || echo 3 > "$H/.dl-held"
  cat > "$T/ctl.sh" <<X
. "$T/lib.sh"; SELF="$T/ctl.sh"; launcher_up() { kill -0 $l 2>/dev/null; }; launcher_pids() { launcher_up && echo $l; }; pid_ours() { true; }; game_up() { false; }; game_dir() { echo "$G"; }
dl_state() { echo downloading; }; device_note() { :; }; keep_awake_on() { :; }; dl_history_see() { :; }; play_starting() { false; }
case "\$1" in dl-govern) cmd_dl_govern ;; launcher-keeper) cmd_launcher_keeper ;; esac
X
  /bin/bash "$T/ctl.sh" launcher-keeper > /dev/null 2>&1 & k=$!
  for ((i = 0; i < 80; i++)); do case "$(ps -o state= -p $l)" in T*) sleep 0.1 ;; *) break ;; esac; done
  ps -o state= -p $l | cut -c1
  g="$(cat "$H/.dl-govern.pid" 2>/dev/null)"; kill -KILL $l $k $g 2>/dev/null; wait $l $k 2>/dev/null
  rm -f "$G"/Downloading/*
}
ok "the governor died with the launcher held for the speed limit: it goes on" "$(held dl_limit=5 no 2>/dev/null)" S
ok "held for the hours, and the hours were taken away: it goes on" "$(held dl_limit=0 yes 2>/dev/null)" S
ok "held for the hours, and now they are open: it goes on" "$(held "dl_hours=$h-$(( (h + 2) % 24 ))" yes 2>/dev/null)" S
ok "held for the speed limit, and by now it's outside the hours: it goes on" "$(held "dl_limit=5
dl_hours=$(( (h + 2) % 24 ))-$(( (h + 3) % 24 ))" no 2>/dev/null)" S
echo dl_limit=5 > "$H/settings.conf"; mkdir -p "$G/Downloading"; rm -f "$H/.dl-govern.pid"; sleep 60 & l=$!
sed -i.bak "s/kill -0 [0-9]*/kill -0 $l/; s/echo [0-9]*; }; pid_ours/echo $l; }; pid_ours/" "$T/ctl.sh"
for i in 1 2 3 4; do /bin/bash "$T/ctl.sh" dl-govern > /dev/null 2>&1 & GOV[i]=$!; done; sleep 5
n=0; for i in 1 2 3 4; do kill -0 "${GOV[i]}" 2>/dev/null && n=$((n + 1)); done
ok "four governors start at once: one stays, and the file names it" "$n $(kill -0 "$(cat "$H/.dl-govern.pid")" 2>/dev/null && echo alive)" "1 alive"
kill -KILL $l "${GOV[@]}" 2>/dev/null; wait $l "${GOV[@]}" 2>/dev/null

echo "== display change next to battery quiet and recording mode"
ini() { printf '[/Script/Engine.GameUserSettings]\r\nResolutionSizeX=%s\r\nResolutionSizeY=%s\r\nFrameRateLimit=%s.000000\r\n' "$1" "$2" "$3" > "$INI"; }
fps() { tr -d '\r' < "$INI" | awk -F'[=.]' '/^FrameRateLimit/ {print $2}'; }
res() { tr -d '\r' < "$INI" | awk -F= '/^ResolutionSizeX/ {print $2}'; }
disp() { SILVER_DISPLAY="$1" SILVER_REFRESH="$2" fn 'gus_file() { echo "'"$INI"'"; }; config_backup() { :; }; display_auto_apply'; }
for mark in .preset-battery .rec-fps; do
  fresh; ini 2560 1440 120; disp 2560x1440@1 120 > /dev/null
  touch "$H/$mark"; ini 2560 1440 60; out="$(disp 1512x982@2 120)"
  ok "$mark: other display while 60 is only borrowed: resolution follows, 60 stays" "$(res) $(fps)" "1512 60"
  disp 1512x982@2 120 > /dev/null   # a second start on that display
  rm "$H/$mark"; ini 1512 982 120; disp 2560x1440@1 120 > /dev/null
  ok "$mark: back on the monitor, 120 again" "$(res) $(fps)" "2560 120"
  disp 1512x982@2 120 > /dev/null; ok "$mark: and 120 on the mac's own display too" "$(res) $(fps)" "1512 120"
done
fresh; ini 2560 1440 120; disp 2560x1440@1 120 > /dev/null; ini 2560 1440 90; disp 1512x982@2 60 > /dev/null; ini 1512 982 60; disp 2560x1440@1 120 > /dev/null
ok "no override: each display keeps its own limit as before" "$(fps)" 90

echo "== crash notice"
D="$G/SilverPalace/Saved/Crashes"
crash() { mkdir -p "$D/$1"; printf '<a><CrashType>%s</CrashType><IsStall>%s</IsStall><ErrorMessage>x</ErrorMessage></a>\n' "$2" "$3" > "$D/$1/CrashContext.runtime-xml"; }
scan() { rm -f "$H/playtime/crash"*; fn 'game_dir() { echo "'"$G"'"; }; ue_text() { cat "$1"; }; IPS_DIR="'"$T"'/none"; crash_scan '"$1"'; [ -f "$CRASH_FLAG" ] && echo told || echo quiet' | tail -1; }
now=$(date +%s); fresh; crash a Hang true; ok "a short stall, game went on: nothing" "$(scan $((now - 60)))" quiet
crash b Crash false; ok "a real crash: told" "$(scan $((now - 60)))" told
ok "the stall is still in that record" "$(grep -l 'IsStall: true' "$H"/logs/crash-*.txt 2>/dev/null | wc -l | tr -d ' ')" 1
date +%s > "$H/playtime/stopped"; ok "crash left by a force quit: nothing" "$(scan $((now - 60)))" quiet
echo 5 > "$H/playtime/stopped"; ok "an old force quit doesn't hide a new crash" "$(scan $((now - 60)))" told

echo "== snapshot without a settings file"
fresh; S="$H/snapshots/a"; mkdir -p "$S/windows" "$S/state"; echo runtime_flavor=lite > "$H/settings.conf"
fn 'snap_put a' > "$T/o"; ok "the wine kind stays" "$(cat "$H/settings.conf" 2>/dev/null)" runtime_flavor=lite
rm -rf "$S"; mkdir -p "$S/windows" "$S/state"; printf 'dx=11\nruntime_flavor=standard\n' > "$S/state/settings.conf"; fn 'snap_put a' > "$T/o"
ok "with one: its settings, wine kind stays" "$(tr '\n' ' ' < "$H/settings.conf")" "dx=11 runtime_flavor=lite "

echo "== uninstall, keep the game"
fresh; mkdir -p "$H/wine-previous/bin" "$H/snapshots/x"; touch "$H/.runtime-hold" "$H/.runtime-updated" "$H/settings-before-arm64"
fn 'wine_running() { false; }; launcher_up() { false; }; game_up() { false; }; cmd_uninstall --keep-game' > "$T/o"
ok "no old wine left, the game is" "$(cd "$H" && for f in wine wine-previous snapshots .runtime-hold .runtime-updated settings-before-arm64; do [ ! -e "$f" ] || echo "$f"; done; [ -d "$G" ] && echo game)" game
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
