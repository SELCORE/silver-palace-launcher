#!/bin/bash
# The real app's background reads, watched from outside. poll-gate.sh proves the gate and the pace as code; this one
# starts the built app on a throwaway data folder and writes down when it runs "status" and "download-status":
#   window open, nothing going on      download-status every 6 s, status every 12 s
#   a download that keeps growing      every 3 s and 6 s
#   both commands made 8 s slow        never two of the same command at once
#   no window, menu bar only           every 15 s and 30 s
# By hand on a Mac, before a release that touches the polling. It opens the launcher window on this screen and takes
# about five minutes. Nothing of the user's is read or changed: HOME and SILVER_HOME point into a temp folder, the app
# is a copy with its own bundle id (macOS keeps preferences by that id in the real home whatever HOME says, so the
# copy's own file is removed again at the end), Wine and the game are fakes, and a command that would download,
# install or start something is refused before it runs. It does not run while a game, the official launcher or Wine
# is open: the app would see them and read at the busy pace.
# Hands off the copy while this runs: a click on its Dock or menu bar icon opens the window, and then the part
# without a window measures the pace with one (2026-12-25: 6 s and 12 s there, and the settings panel's commands
# in the list at the end).
#   test/app-poll.sh ["path/to/Silver Palace Launcher.app"]     default: build/app.noindex/Silver Palace Launcher.app
#   ONLY=closed                                                  just the part without a window, about two minutes
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
[ "$(uname)" = Darwin ] || { echo "skipped: needs a mac, it starts the real app"; exit 0; }
SRC="${1:-build/app.noindex/Silver Palace Launcher.app}"
[ -d "$SRC" ] || { echo "no app at $SRC: build it first (./build-app.sh)"; exit 1; }
REAL_HOME="$HOME"; ID="io.github.selcore.silverpalace-launcher.polltest"
T="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/app-poll.XXXXXX")" && pwd -P)"; APP_PID=""; GROW_PID=""
quit_app() { [ -z "$APP_PID" ] || { kill "$APP_PID" 2>/dev/null; wait "$APP_PID" 2>/dev/null; }; APP_PID=""; }
stop_grow() { [ -z "$GROW_PID" ] || { kill "$GROW_PID" 2>/dev/null; wait "$GROW_PID" 2>/dev/null; }; GROW_PID=""; }   # wait: no "Terminated" line
cleanup() {
  quit_app; stop_grow
  # the copy's preferences are in the real home under the test's own id: take them out. defaults delete leaves an empty file
  if [ -f "$REAL_HOME/Library/Preferences/$ID.plist" ]; then
    HOME="$REAL_HOME" CFFIXED_USER_HOME="" defaults delete "$ID" >/dev/null 2>&1; rm -f "$REAL_HOME/Library/Preferences/$ID.plist"
  fi
  rm -rf "$T"
}
trap cleanup EXIT
mkdir -p "$T/app"; cp -R "$SRC" "$T/app/" || exit 1
APP="$T/app/$(basename "$SRC")"; CTL="$APP/Contents/Resources/silverctl.sh"
plutil -replace CFBundleIdentifier -string "$ID" "$APP/Contents/Info.plist" && codesign --force --deep -s - "$APP" 2>/dev/null \
  || { echo "could not give the copy its own bundle id"; exit 1; }
EXE="$APP/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$APP/Contents/Info.plist")"
export HOME="$T/user" CFFIXED_USER_HOME="$T/user" SILVER_HOME="$T/home"
export APP_POLL_LOG="$T/calls.log" APP_POLL_SLOW="$T/slow" APP_POLL_KEY="${T##*/}"

# a home like after a normal install. the Wine has the name the script wants, so the app does not go and fetch one, and
# the official launcher is not started ahead (launcher_warm=0): only the two reads are left
H="$SILVER_HOME"; W="$H/wine"; L="$H/prefix/drive_c/Games/SilverPalaceLauncherGlobal"; G="$L/Silver Palace"
mkdir -p "$W/bin" "$H/cache" "$H/logs" "$H/playtime" "$H/engines/d3dmetal/external/D3DMetal.framework" "$G/SilverPalace/Saved/Version" \
  "$H/prefix/drive_c/windows/system32" "$HOME"
RT="$(cat "$CTL" "${CTL%/*}"/silverctl/*.sh 2>/dev/null | sed -n 's/^RUNTIME_NAME="\([^"]*\)".*/\1/p')"; [ -n "$RT" ] || { echo "no RUNTIME_NAME in $CTL"; exit 1; }
echo "$RT" > "$W/.silver-runtime"; echo d3dmetal > "$W/.silver-engine"; echo ace=builtin > "$W/.silver-wine"; echo 4.0 > "$H/engines/d3dmetal/VERSION"
printf '#!/bin/bash\nexit 0\n' > "$W/bin/wine"; cp "$W/bin/wine" "$W/bin/wineserver"; chmod +x "$W/bin/wine" "$W/bin/wineserver"
printf 'WINE REGISTRY Version 2\n' > "$H/prefix/system.reg"; cp "$H/prefix/system.reg" "$H/prefix/user.reg"; echo x > "$H/prefix/drive_c/windows/system32/kernel32.dll"
echo x > "$G/SilverPalaceClient.exe"; echo x > "$L/Launcher.exe"; printf '1.0.1.13\r\n' > "$G/SilverPalace/Saved/Version/Version.txt"
printf 'game=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$L/Launcher.exe" > "$H/exes.conf"
printf 'engine=d3dmetal\nlauncher_warm=0\n' > "$H/settings.conf"
echo "1.0.1.13|$RT|d3dmetal|4.0|$(sw_vers -buildVersion 2>/dev/null || echo -)" > "$H/shader-warm"
# the app's own switches: no update check, no patch check from the menu bar, no banners (the first one makes macOS ask
# for permission), language already picked. given as arguments: a file under the temp HOME is not read, and arguments
# win over any file. <false/> and not NO: the app reads them "as? Bool", NO arrives as text and the default (on) wins
PREFS=(-autoUpdateCheck '<false/>' -autoPatchCheck '<false/>' -gameAlerts '<false/>' -launcherLanguage en)

# the user's game, official launcher or Wine would be seen by the app (it finds them by name): then this is not the time
if ! st="$(bash "$CTL" status 2>&1)"; then echo "status stopped with an error on the fake home:"; echo "$st" | tail -3; exit 1; fi
busy="$(echo "$st" | grep -E '^(game_running|launcher_running|wine_busy)=1' | tr '\n' ' ')"
[ -z "$busy" ] || { echo "skipped: something is open on this mac ($busy). close the game, the official launcher and Wine, or run this later"; exit 2; }

# every bash the app starts reads this first (BASH_ENV). $0 and the arguments are not set yet, so it asks ps.
# one line per command: <second> <pid> <command> <how many of the same command were already running>
cat > "$T/hook.sh" <<'HOOK'
_ap_a="$(ps -ww -o args= -p $$ 2>/dev/null)"; unset BASH_ENV
case "$_ap_a" in *"/silverctl.sh "*)
  _ap_c="${_ap_a##*/silverctl.sh }"; _ap_c="${_ap_c%% *}"; _ap_n=-
  case "$_ap_c" in status|download-status)
    # no $( ) here: its subshell has this command line too and would be counted
    pgrep -f "$APP_POLL_KEY.*/silverctl\\.sh $_ap_c\$" > "$APP_POLL_LOG.$$" 2>/dev/null
    _ap_n=0; while read -r _ap_p; do [ "$_ap_p" = "$$" ] || _ap_n=$((_ap_n + 1)); done < "$APP_POLL_LOG.$$" ;;
  esac
  case "$_ap_c" in
    install*|setup|self-update|game-update|launcher-warm|play|shader-warm|repair|uninstall|move-home|runtime-rollback|self-rollback)
      case "$_ap_a" in *" --check"*) ;; *) echo "$(date +%s) $$ $_ap_c refused" >> "$APP_POLL_LOG"; exit 97 ;; esac ;;
  esac
  echo "$(date +%s) $$ $_ap_c $_ap_n" >> "$APP_POLL_LOG"
  if [ -f "$APP_POLL_SLOW" ]; then case "$_ap_c" in status|download-status) sleep 8 ;; esac; fi ;;
esac
unset _ap_a _ap_c _ap_n _ap_p
HOOK

PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL $1"; }
# <command> <from> <to>: the seconds between its starts in that stretch, and the middle one
gaps() { awk -v c="$1" -v a="$2" -v b="$3" '$3 == c && $4 != "refused" && $1 >= a && $1 <= b { if (p) print $1 - p; p = $1 }' "$APP_POLL_LOG" 2>/dev/null; }
middle() { sort -n | awk '{ v[NR] = $1 } END { if (NR) print v[int((NR + 1) / 2)]; else print "-" }'; }
# <what> <command> <from> <to> <seconds expected> <give>
pace() {
  local all m
  all="$(gaps "$2" "$3" "$4" | tr '\n' ' ')"; m="$(gaps "$2" "$3" "$4" | middle)"
  if [ "$m" != - ] && [ "$m" -ge $(( $5 - $6 )) ] && [ "$m" -le $(( $5 + $6 )) ]; then ok "$1: $2 every $m s (wanted $5). gaps: $all"
  else bad "$1: $2 every $m s, wanted $5. gaps: $all"; fi
}
# <what> <from> <to>: no read started while another of the same command was running
alone() {
  local n
  n="$(awk -v a="$2" -v b="$3" '($3 == "status" || $3 == "download-status") && $1 >= a && $1 <= b && $4 + 0 > 0' "$APP_POLL_LOG" | wc -l | tr -d ' ')"
  if [ "$n" = 0 ]; then ok "$1: never two of the same read at once"; else bad "$1: $n reads started while the same one was still running"; grep -E ' [1-9][0-9]*$' "$APP_POLL_LOG" | tail -5; fi
}
start_app() { # [argument]
  BASH_ENV="$T/hook.sh" "$EXE" ${1+"$@"} "${PREFS[@]}" > "$T/app.out" 2>&1 & APP_PID=$!
  sleep 12
  kill -0 "$APP_PID" 2>/dev/null || { bad "the app did not stay open"; tail -5 "$T/app.out"; exit 1; }
  grep -q ' status ' "$APP_POLL_LOG" 2>/dev/null || { bad "the app is open but ran no status in 12 s"; tail -5 "$T/app.out"; exit 1; }
}

echo "== the watcher itself: two status started by hand, one second apart, the second has to be seen as one too many"
: > "$APP_POLL_SLOW"
BASH_ENV="$T/hook.sh" bash "$CTL" status >/dev/null 2>&1 & a=$!; sleep 1; BASH_ENV="$T/hook.sh" bash "$CTL" status >/dev/null 2>&1; wait $a
rm -f "$APP_POLL_SLOW"
if [ "$(awk '$3 == "status" { print $4 }' "$APP_POLL_LOG" | tr '\n' ' ')" = "0 1 " ]; then ok "seen: $(awk '{ print $4 }' "$APP_POLL_LOG" | tr '\n' ' ')"
else bad "the watcher did not see it (lines: $(tr '\n' ';' < "$APP_POLL_LOG")). nothing below can be trusted"; exit 1; fi
: > "$APP_POLL_LOG"

if [ "${ONLY:-}" != closed ]; then
echo "== window open, nothing going on ($(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist"), macOS $(sw_vers -productVersion))"
start_app; t0="$(date +%s)"; sleep 50; t1="$(date +%s)"
pace "at rest, window open" download-status "$t0" "$t1" 6 1; pace "at rest, window open" status "$t0" "$t1" 12 1; alone "at rest, window open" "$t0" "$t1"

echo "== a download that keeps growing"
mkdir -p "$G/Downloading"; ( while :; do head -c 200000 /dev/zero >> "$G/Downloading/a.zip.001"; sleep 1; done ) & GROW_PID=$!
sleep 14; t0="$(date +%s)"; sleep 28; t1="$(date +%s)"
pace "downloading" download-status "$t0" "$t1" 3 1; pace "downloading" status "$t0" "$t1" 6 1; alone "downloading" "$t0" "$t1"

echo "== the same, with status and download-status taking 8 s each"
: > "$APP_POLL_SLOW"; sleep 10; t0="$(date +%s)"; sleep 40; t1="$(date +%s)"; rm -f "$APP_POLL_SLOW"
alone "slow reads" "$t0" "$t1"
n="$(awk -v a="$t0" -v b="$t1" '$3 == "download-status" && $1 >= a && $1 <= b' "$APP_POLL_LOG" | wc -l | tr -d ' ')"
if [ "$n" -ge 3 ]; then ok "slow reads: download-status still came $n times in 40 s"; else bad "slow reads: download-status came only $n times in 40 s"; fi
# the app goes first: a download that ends under its eyes is a "finished" banner
quit_app; stop_grow; sleep 9; rm -rf "$G/Downloading" "$H/cache/download-sample"
fi

echo "== no window, menu bar only"
start_app --silver-background; sleep 8; t0="$(date +%s)"; sleep 100; t1="$(date +%s)"
pace "at rest, no window" download-status "$t0" "$t1" 15 1; pace "at rest, no window" status "$t0" "$t1" 30 2; alone "at rest, no window" "$t0" "$t1"
quit_app
if grep -qE ' (home-info|cleanup|shader-cache) ' "$APP_POLL_LOG"; then echo "  note: the settings panel was opened while this ran (its commands are in the list below): someone used the copy, the paces above may be the ones with a window"; fi

echo "== everything the app ran by itself"
awk '{ print $3 ($4 == "refused" ? " (refused)" : "") }' "$APP_POLL_LOG" | sort | uniq -c | sort -rn | sed 's/^/  /'
if grep -q ' refused$' "$APP_POLL_LOG"; then echo "  note: the app wanted to start something on its own that this test does not let through (refused above)"; fi
if [ -n "${KEEP_LOG:-}" ]; then cp "$APP_POLL_LOG" "$KEEP_LOG" && echo "  calls kept in $KEEP_LOG"; fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
