#!/bin/bash
# The game keeps "show the mouse cursor" on Alt and doesn't let anyone change it, and Wine on a mac sends nothing at all for the
# Option keys unless it is told to. So the left Option has to be Alt in the game, in the game alone (the official launcher's
# text boxes keep the special characters), and the switch in Settings has to work both ways. Fake wine, temp folder.
#   test/alt-key.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" SILVER_CORE=shell T; mkdir -p "$HOME" "$SILVER_HOME/prefix/drive_c"; unset SILVER_UI SILVER_OVERRIDE
./test/one-file.sh --lib > "$T/lib.sh"
bad=0; is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', want '$3'"; bad=1; fi; }
apply() { : > "$T/reg"; /bin/bash -c '. "$1"; w() { echo "$*" >> "$T/reg"; }; game_up() { return 1; }; launcher_up() { return 1; }; wserver() { :; }; free_bytes() { echo 99999999999; }
  timed() { shift; "$@"; }; apply_settings' _ "$T/lib.sh" || echo "FAIL apply_settings"; }
writes() { grep -F LeftOptionIsAlt "$T/reg" | sed -E 's/^reg add //; s#HKCU.Software.Wine.##; s# /v LeftOptionIsAlt /t REG_SZ /d # #; s# /f$##' | LC_ALL=C sort | tr '\n' ';'; }
both() { printf '%s' "AppDefaults\\SilverPalaceClient-Win64-Shipping.exe\\Mac Driver $1;AppDefaults\\SilverPalaceClient.exe\\Mac Driver $1;"; }
set_to() { /bin/bash silverctl.sh set left_opt_alt "$1" >/dev/null 2>&1; }

apply; is "without touching a setting: on, for the game's two programs and nothing else" "$(writes)" "$(both y)"
apply; is "the second start doesn't write it again" "$(writes)" ""
set_to 0; apply; is "off takes it back" "$(writes)" "$(both n)"
set_to 1; apply; is "on again" "$(writes)" "$(both y)"
set_to maybe; is "anything else is refused" "$(/bin/bash silverctl.sh settings 2>/dev/null | grep '^left_opt_alt=')" left_opt_alt=1
is "the left Command stays Ctrl" "$(rm -f "$SILVER_HOME/prefix/.silver-applied"; apply; grep -c 'LeftCommandIsCtrl /t REG_SZ /d y' "$T/reg")" 1
exit $bad
