#!/bin/bash
# Which processes count as the game and as the official launcher. A shell or an editor with the exe's name somewhere in
# its arguments is neither (2026-12-27: one such shell kept a finished play open for minutes). The real command lines
# below were collected on a mac. Fake processes, temp folder.
#   test/who-is-the-game.sh            CTL=<other silverctl.sh>
#   CORE_FILE=<silvercore>             the one search is done by the Swift side, the separate ones still by pgrep
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; P=""
trap '[ -z "$P" ] || kill $P 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home"; mkdir -p "$HOME" "$SILVER_HOME"
./test/one-file.sh "${CTL:-$PWD/silverctl.sh}" --lib > "$T/lib.sh"
if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"; export SILVER_CORE=only; fi
PASS=0 FAIL=0
app() { sed -n "s/^    static let $1 = \(at + \)\{0,1\}#\"\(.*\)\"#\$/\2/p" app/WineProcess.swift; }   # a pattern of the app
AT="$(app at)"; APP_GAME="$AT($(app gameWindow)|$(app gameStarter))"; APP_LAUNCHER="$AT$(app launcher)"; export APP_GAME APP_LAUNCHER
[ -n "$AT" ] && [ -n "$(app gameWindow)" ] && [ -n "$(app gameStarter)" ] && [ -n "$(app launcher)" ] || { echo "FAIL no patterns in app/WineProcess.swift"; exit 1; }
seen() { # [1 = a part of the official launcher the app doesn't look at]  what the script sees: by the one search status does, by the separate ones, and what the app sees
  /bin/bash -c '. "$1"; SELF_DIR="${1%/*}"; r=nobody; game_up && r=game; [ -z "$(launcher_pids)" ] || r=launcher; g="$(game_pid)"
    proc_snap; s=nobody; [ "$PROC_GAME" = 0 ] || s=game; [ -z "$PROC_LAUNCHERS" ] || s=launcher
    [ "$r" = "$s" ] || r="$r, but status says $s"; [ -z "$g" ] || [ "$r" = game ] || r="$r, but game_pid finds one"; a=nobody
    ! pgrep -f "$APP_GAME" >/dev/null || a=game; ! pgrep -f "$APP_LAUNCHER" >/dev/null || a=launcher
    [ "$r" = "$a" ] || { [ "$r" = launcher ] && [ "$a" = nobody ] && [ "$2" = 1 ]; } || r="$r, but the app says $a"; echo "$r"' _ "$T/lib.sh" "${1:-0}" 2>&1
}
is() { # <game|launcher|nobody> <command line>
  local got; ( exec -a "$2" sleep 60 ) & P=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do case "$(ps -o command= -p $P)" in "$2"*) break ;; esac; sleep 0.1; done
  case "$2" in *SilverPalaceLauncherGlobal.exe*) got="$(seen 0)" ;; *) got="$(seen 1)" ;; esac; { kill $P; wait $P; } 2>/dev/null; P=""
  if [ "$got" = "$1" ]; then PASS=$((PASS + 1)); echo "  ok   $1: $2"; else FAIL=$((FAIL + 1)); echo "  FAIL $2: got '$got', want '$1'"; fi
}
[ "$(seen)" = nobody ] || { echo "skipped: the game or the official launcher is open here"; exit 2; }
G='SilverPalaceLauncherGlobal\Silver Palace'; W='Library/Application Support/Silver Palace Launcher/wine'
echo "== the real ones"
is game "C:\\Program Files\\$G\\SilverPalaceClient.exe"
is game "C:\\Program Files\\$G\\SilverPalace\\Binaries\\Win64\\SilverPalaceClient-Win64-Shipping.exe SilverPalace -dx12"
is game "Z:\\Volumes\\My SSD\\Silver Palace\\SilverPalaceClient.exe"
is launcher 'C:\Program Files\SilverPalaceLauncherGlobal\1.2.8.2345\SilverPalaceLauncherGlobal.exe'
is launcher 'C:/Program Files/SilverPalaceLauncherGlobal/1.2.8.2345\SilverPalaceMonitorGlobal.exe'
is launcher 'C:\Program Files\SilverPalaceLauncherGlobal\Launcher.exe'
echo "== started with a mac path, and the first moment when it is still the Wine loader"
is game "/Users/you/Library/Application Support/Silver Palace Launcher/prefix/drive_c/Games/Silver Palace/SilverPalaceClient.exe -dx12"
is game "/Volumes/SSD - games/Silver Palace/SilverPalaceClient.exe"
is launcher "/Users/you/Library/Application Support/Silver Palace Launcher/prefix/drive_c/Program Files/SilverPalaceLauncherGlobal/Launcher.exe"
is game "/var/folders/ab/c_d/T//winetemp-1f/wine.app/Contents/MacOS/wine /Users/you/$W/../SilverPalaceClient.exe"
is game "/Users/you/$W/bin/wine C:\\Games\\SilverPalaceClient.exe"
is game "/Users/you/$W/bin/wine64-preloader /Users/you/Games/SilverPalaceClient.exe"
echo "== only the name in somebody's arguments"
is nobody "/bin/bash -c while pgrep -f SilverPalaceClient-Win64-Shipping.exe; do sleep 1; done"
is nobody "/bin/zsh -c ls '/Users/you/Games/Silver Palace/SilverPalaceClient.exe'"
is nobody "-zsh -c tail SilverPalaceClient.exe.log"
is nobody "grep -r SilverPalaceClient.exe /Users/you"
is nobody "vim C:\\notes\\SilverPalaceClient.exe.txt"
is nobody "/Applications/Some Editor.app/Contents/MacOS/Editor /Users/you/SilverPalaceClient.exe"
is nobody "/usr/bin/tail -f /Users/you/SilverPalaceLauncherGlobal.exe.log"
is nobody "/Users/you/$W/bin/wine reg add HKCU\\Software\\Wine\\AppDefaults\\SilverPalaceClient.exe\\Mac Driver"
is nobody "/Users/you/Library/Caches/io.github.selcore.silverpalace-launcher/discord/$(sed -n 's/.*fileName = "\(.*\)"$/\1/p' app/DiscordPresence.swift) 123"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
