#!/bin/bash
# The game below the notch (setting notch_fit): the screen is switched only when no Wine of ours runs, the game gets the smaller
# size, and the screen goes back whatever dies on the way. Fake spnotch, fake wine and game, temp folders. No screen is touched:
# the last part compiles the real app/spnotch.m on a mac and only asks it.
#   test/notch.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for f in "$T"/pids/*; do kill -9 "${f##*/}" 2>/dev/null; wait "${f##*/}" 2>/dev/null; done; pkill -9 -f "$T/spnotch hold" 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" PATH="$T/bin:$PATH" T; mkdir -p "$HOME" "$T/bin" "$T/pids" "$SILVER_HOME"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"; chmod +x "$T/bin/stat"
fi
P="$SILVER_HOME/playtime"; INI="$SILVER_HOME/gus.ini"
# like the real one: the screen is below the notch exactly as long as a "hold" lives
cat > "$T/spnotch" <<'X'
#!/bin/bash
how="$(cat "$T/how" 2>/dev/null)"
case "$1:$how" in
  info:none) echo notch=0 ;; info:hang) exec sleep 60 ;; info:crash) kill -SEGV $$ ;;
  info:*) echo "notch=1 now=1800x1169 below=1800x1125" ;;
  hold:no) echo no ;; hold:die) exit 1 ;; hold:mute) while :; do sleep 0.2; done ;; hold:junk) echo "ok lots"; while :; do sleep 0.2; done ;;
  hold:*) echo "$(cat "$T/wine" 2>/dev/null)" >> "$T/wine-at-switch"; echo "ok 1800x1125"; while :; do sleep 0.2; [ "$(cat "$2" 2>/dev/null)" = $$ ] || exit 0; done ;;
esac
X
chmod +x "$T/spnotch"
{ ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}"; cat <<'X'
notch_bin() { [ ! -e "$T/nobin" ] || return 1; echo "$T/spnotch"; }
up() { [ -s "$T/$1" ] && kill -0 "$(cat "$T/$1")" 2>/dev/null; }
wine_running() { up wine; }; launcher_up() { up wine; }; game_up() { up game; }; game_pid() { up game && cat "$T/game" || true; }
cmd_launcher_quit() { echo quit >> "$T/quits"; [ -e "$T/stuck" ] || { kill "$(cat "$T/wine")"; rm -f "$T/wine"; }; }
launcher_downloading() { [ -e "$T/downloading" ]; }
gus_file() { echo "$SILVER_HOME/gus.ini"; }; config_backup() { :; }
need_start() { :; }; runtime_settle() { :; }; disk_low_warn() { :; }; crash_prune() { :; }; start_preset_apply() { :; }; power_preset() { :; }; game_settings_apply() { :; }; logs_prune() { :; }
exe_of() { echo "$T/run.sh"; }; spwin_exe() { echo x; }; engine_apply() { :; }; apply_settings() { :; }; keeper_ensure() { :; }; launcher_resume() { :; }; retina_stale() { false; }
game_dir() { echo "$T"; }; winpath() { echo x; }; mem_quit_since() { false; }; w() { :; }
game_update_start() { echo "$SILVER_DISPLAY" > "$T/wine-saw"; }
start_follow() { res="$(cat "$T/res" 2>/dev/null || echo ok)"; case "$res" in ok|lost) sleep "${GAME:-3}" & echo $! > "$T/game"; : > "$T/pids/$!" ;; esac; [ "$res" != lost ] || res=""; }
nohup() { case "$*" in *"spnotch hold"*) exec "$@" ;; *) : ;; esac; }
spwin() { :; }; gamewin_now() { return 1; }; front_pid() { echo 1; }; mem_guard_check() { return 1; }; wine_mem_sample() { echo "1 1 1 1"; }; gpu_live_start() { :; }; dl_state() { echo done; }
launcher_bg() { :; }; sensors_start() { :; }; keep_awake_on() { :; }; gpu_crash_scan() { :; }; crash_scan() { :; }; game_respawned() { return 1; }
eval "$1"
X
} > "$T/run.sh"
fn() { SILVER_DISPLAY="${D-1800x1169@2}" SILVER_REFRESH=120 /bin/bash "$T/run.sh" "$1" 2>&1; }
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
screen() { local i; for i in 1 2 3 4 5 6; do if pgrep -f "$T/spnotch hold" >/dev/null; then [ "$1" = below ] && break; else [ "$1" = full ] && break; fi; sleep 0.3; done
  if pgrep -f "$T/spnotch hold" >/dev/null; then echo below; else echo full; fi; }
alive() { sleep 100 & echo $! > "$T/$1"; : > "$T/pids/$!"; }
res_of() { grep -a "^ResolutionSizeY" "$INI" | cut -d= -f2 | tr -d '\r'; }
fresh() { local f; pkill -9 -f "$T/spnotch hold" 2>/dev/null; for f in wine game; do [ ! -s "$T/$f" ] || kill -9 "$(cat "$T/$f")" 2>/dev/null; done
  rm -rf "$P" "$T"/{wine,game,how,res,nobin,stuck,downloading,quits,wine-at-switch,wine-saw} "$SILVER_HOME"/{display-res,.display-last,.display-notch,.play-starting}
  echo "notch_fit=${1:-1}" > "$SILVER_HOME/settings.conf"; echo 1800x1169@2-n > "$SILVER_HOME/.display-last"
  printf '[/Script/Engine.GameUserSettings]\nResolutionSizeX=1800\nResolutionSizeY=1169\nFrameRateLimit=60\n' > "$INI"; } 2>/dev/null
ini() { printf '[/Script/Engine.GameUserSettings]\nResolutionSizeX=1800\nResolutionSizeY=%s\nFrameRateLimit=60\n' "$1" > "$INI"; }
late() { touch -t 202001010000 "$P/notch.pid"; }
sweep() { fn play_close_stale >/dev/null; }   # what the open launcher does every few seconds

echo "== play"
fresh; fn cmd_play > "$T/o"; ok "on: below the notch while playing, wine opens after it at the new size" "$(screen below) $(cat "$T/wine-saw")" "below 1800x1125@2"
ok "the game's own resolution follows" "$(res_of)" 1125
fn cmd_play_watch >/dev/null; ok "back when the game ends" "$(screen full)" full
fresh; echo lost > "$T/res"; ok "spwin died before it said how it went, but the game is open: not a failed start" "$(fn 'cmd_play; echo went on' | grep -aE '^(play_result|went)' | tr '\n' ' ')" "play_result=nogamewin went on "; rm -f "$T/res"; fresh; fn cmd_play >/dev/null; fn cmd_play_watch >/dev/null
echo notch_fit=0 > "$SILVER_HOME/settings.conf"; fn cmd_play >/dev/null; ok "switched off: next game full screen, old resolution again" "$(screen full) $(res_of) $(cat "$T/wine-saw")" "full 1169 1800x1169@2"
fresh 0; fn cmd_play >/dev/null; ok "off: nothing happens" "$(screen full) $(res_of) $([ -e "$P/notch.pid" ] && echo pid)" "full 1169 "
fresh; echo '' > "$SILVER_HOME/settings.conf"; ok "never chosen: off" "$(fn 'setting notch_fit')" 0
fresh; alive wine; fn cmd_play >/dev/null; ok "launcher opened ahead of time: closed first, then switched" "$(screen below) $(cat "$T/quits") at='$(cat "$T/wine-at-switch")'" "below quit at=''"
fresh; fn notch_begin; alive wine; fn notch_end; echo notch_fit=0 > "$SILVER_HOME/settings.conf"; fn notch_begin; ok "wine left from below the notch, now off: opened again" "$(cat "$T/quits") $(screen full)" "quit full"
fresh; alive wine; echo notch_fit=0 > "$SILVER_HOME/settings.conf"; fn notch_begin; ok "off and never used: wine is left alone" "$(cat "$T/quits" 2>/dev/null)" ""
fresh; GAME=20 fn cmd_play >/dev/null; fn 'cmd_set notch_fit 0' >/dev/null; sweep; ok "switched off while playing: only the next game" "$(screen below)" below
fresh; fn notch_begin; a="$(cat "$P/notch.pid")"; fn 'notch_begin; echo "$SILVER_DISPLAY"' > "$T/o"; ok "game started again: same switch, same size" "$(cat "$P/notch.pid" | grep -cx "$a") $(cat "$T/o")" "1 1800x1125@2"
fresh; D='' fn cmd_play >/dev/null; ok "from a terminal, screen unknown" "$(screen below) $(res_of)" "below 1169"

echo "== resolution"
fresh; rm -f "$INI" "$SILVER_HOME/.display-last"; echo notch_fit=0 > "$SILVER_HOME/settings.conf"; fn cmd_play >/dev/null; ini 1169; echo notch_fit=1 > "$SILVER_HOME/settings.conf"
kill "$(cat "$T/game")"; rm "$T/game"; fn cmd_play >/dev/null; ok "first game had no settings file yet: still fitted below the notch" "$(res_of)" 1125
kill "$(cat "$T/game")"; rm "$T/game"; fn notch_end; echo notch_fit=0 > "$SILVER_HOME/settings.conf"; fn cmd_play >/dev/null; ok "and off again: the old height" "$(res_of)" 1169
for auto in 0 1; do fresh; echo "display_auto=$auto" >> "$SILVER_HOME/settings.conf"; fn cmd_play >/dev/null; a="$(res_of)"; kill "$(cat "$T/game")"; rm "$T/game"; fn notch_end
  printf 'notch_fit=0\ndisplay_auto=%s\n' $auto > "$SILVER_HOME/settings.conf"; fn cmd_play >/dev/null; ok "fit to the display = $auto: shorter below the notch, back without it" "$a $(res_of)" "1125 1169"; done
fresh; echo display_auto=0 >> "$SILVER_HOME/settings.conf"; fn cmd_play >/dev/null; sed -i.b 's/^ResolutionSizeY=.*/ResolutionSizeY=900/' "$INI"; kill "$(cat "$T/game")"; rm "$T/game"; fn cmd_play >/dev/null; ok "a height picked in the game stays" "$(res_of)" 900
fresh; fn 'notch_begin; notch_end; echo "$SILVER_DISPLAY"' > "$T/o"; ok "size of the whole screen again after the switch" "$(cat "$T/o")" 1800x1169@2
fresh; fn 'notch_begin; echo notch_fit=0 > "$SILVER_HOME/settings.conf"; notch_begin; echo "$SILVER_DISPLAY"' > "$T/o"; ok "started again by the watcher with the switch off" "$(cat "$T/o")" 1800x1169@2
fresh; fn notch_begin; D=1800x1125@2 fn 'notch_begin; echo "$SILVER_DISPLAY $NOTCH_FULL"; notch_end; echo "$SILVER_DISPLAY"' > "$T/o"; ok "app started again below the notch: the whole size is not forgotten" "$(tr '\n' ' ' < "$T/o")" "1800x1125@2 1800x1169@2 1800x1169@2 "

echo "== an old watcher ends while the next game starts"
fresh; /bin/bash "$T/run.sh" 'export SILVER_DISPLAY=1800x1169@2; notch_begin; while [ ! -e "$T/started" ]; do sleep 0.3; done' & sp=$!; sleep 3
fn "game_respawned() { return 1; }; seq() { echo 1; }; cmd_play_watch" >/dev/null; ok "the start's screen stays" "$(screen below)" below
: > "$T/started"; wait $sp; fn "game_respawned() { return 1; }; seq() { echo 1; }; cmd_play_watch" >/dev/null; ok "and goes back when no start is left" "$(screen full)" full

echo "== broken on purpose"
fresh; echo none > "$T/how"; alive wine; fn cmd_play >/dev/null; ok "no notch: nothing is closed" "$(screen full) $(cat "$T/quits" 2>/dev/null)" "full "
for how in no die mute junk; do fresh; echo $how > "$T/how"; fn 'cmd_play; echo went on' > "$T/o"; ok "can't switch ($how): the game starts, normal size" "$(tail -1 "$T/o") $(screen full) $(res_of)" "went on full 1169"; done
for how in hang crash; do fresh; echo $how > "$T/how"; fn 'cmd_play; echo went on' > "$T/o"; ok "asking fails ($how): the game starts" "$(tail -1 "$T/o") $(screen full)" "went on full"; done
fresh; : > "$T/nobin"; fn 'cmd_play; echo went on' > "$T/o"; ok "spnotch is gone" "$(tail -1 "$T/o") $(screen full)" "went on full"
fresh; alive wine; : > "$T/downloading"; fn 'cmd_play; echo went on' > "$T/o"; ok "downloading: not closed, not switched" "$(tail -1 "$T/o") $(cat "$T/quits" 2>/dev/null) $(screen full) $(res_of)" "went on  full 1169"
fresh; alive wine; : > "$T/stuck"; fn 'cmd_play; echo went on' > "$T/o"; ok "launcher won't close: not switched under it" "$(tail -1 "$T/o") $(screen full) $(res_of)" "went on full 1169"
for r in nogame download gameexit memory; do fresh; echo $r > "$T/res"; fn cmd_play >/dev/null; ok "start fails ($r): back at once" "$(screen full)" full; done
fresh; fn notch_begin; kill -9 "$(cat "$P/notch.pid")"; sleep 0.3; fn cmd_play >/dev/null; ok "spnotch killed: the next game switches again" "$(screen below) $(cat "$T/wine-saw")" "below 1800x1125@2"
fresh; fn notch_begin; sweep; ok "play killed right after the switch: left for a minute" "$(screen below)" below; late; sweep; ok "then put back" "$(screen full)" full
fresh; GAME=20 fn cmd_play >/dev/null; late; sweep; ok "watch gone, still playing: left alone" "$(screen below)" below
kill "$(cat "$T/game")"; rm "$T/game"; sweep; ok "and put back after the game" "$(screen full)" full
fresh; mkdir -p "$P"; alive other; cat "$T/other" > "$P/notch.pid"; late; sweep; fn notch_begin; ok "someone else has the old number: not killed" "$(kill -0 "$(cat "$T/other")" && echo lives) $(screen below)" "lives below"
fresh; mkdir -p "$P"; echo 'x y' > "$P/notch.pid"; late; sweep; ok "junk in the file" "$([ -e "$P/notch.pid" ] || echo gone)" gone
fresh; fn notch_begin; rm -rf "$P"; ok "data folder gone: the screen goes back" "$(screen full)" full

if [ "$(uname)" = Darwin ]; then
  echo "== the real spnotch, only asked"
  mkdir "$T/real"; eval "$(sed -n '/^clang.*\\$/{N;/spnotch\.m$/p;}' build-app.sh | sed "s|\$APP/Contents/Resources|$T/real|")"   # built as in the app
  "$T/real/spnotch" info > "$T/o"; rc=$?; echo "  this mac: $(cat "$T/o")"; ok "answers" "$rc $(grep -cE '^notch=(0|1 now=[0-9]+x[0-9]+ below=[0-9]+x[0-9]+)$' "$T/o")" "0 1"
  "$T/real/spnotch" >/dev/null 2>&1; ok "no command: usage" $? 2
fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
