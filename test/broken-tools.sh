#!/bin/bash
# The mac's own commands fail or stop early in normal use (find while files vanish, a pipe that is closed early), and two
# commands write the same file at once. silverctl has to carry on. Fake tools, temp folder, no Wine, no game.
#   test/broken-tools.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" PATH="$T/bin:$PATH"; mkdir -p "$HOME" "$T/bin" "$SILVER_HOME/cache"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
fi
# find works but reports an error, like when a folder can't be read or a file is gone meanwhile
printf '#!/bin/bash\n/usr/bin/find "$@"; exit 1\n' > "$T/bin/find"
# the line we want comes first and a lot follows: whoever stops reading early kills these with SIGPIPE
printf '#!/bin/bash\necho "Now drawing from '"'Battery Power'"'"; for ((i = 0; i < 20000; i++)); do echo " -InternalBattery-0 (id=1) 99%%; discharging"; done\n' > "$T/bin/pmset"
printf '#!/bin/bash\n[ "$2" = status ] || exit 0\necho "Game mode is forced always on"; for ((i = 0; i < 20000; i++)); do echo "one more line about the policy"; done\n' > "$T/bin/gpc"
chmod +x "$T/bin/"*
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fn() { /bin/bash -c '. "$1"; eval "$2"' _ "$T/lib.sh" "$1" 2>&1 | tail -n 1; }
many() { local n=0 i; for i in 1 2 3 4 5; do [ "$(fn "$1")" = "$2" ] && n=$((n + 1)); done; echo "$n of 5"; }
G="$SILVER_HOME/prefix/drive_c/Games/SilverPalace"; mkdir -p "$G/Downloading"
: > "$G/SilverPalaceClient.exe"; echo x > "$G/Downloading/a.zip.001"

echo "== find reports an error"
ok "looking for the game carries on" "$(fn 'find_exes >/dev/null; echo carried on')" "carried on"
ok "and still finds it" "$(fn 'exe_of game')" "$G/SilverPalaceClient.exe"
ok "download status carries on" "$(fn 'cmd_download_status >/dev/null; echo carried on')" "carried on"
ok "game check carries on" "$(fn "cmd_probe '$G' >/dev/null; echo carried on")" "carried on"

echo "== the answer is in the first line of a long output"
ok "on battery is seen" "$(many 'if on_battery; then echo yes; else echo no; fi' yes)" "5 of 5"
ok "game mode that is still forced is noticed" "$(many 'gamepolicyctl_bin() { echo gpc; }; mkdir -p "$PLAY_DIR"; : > "$GM_FORCED"; game_mode_force_end; [ -f "$GM_FORCED" ] && echo noticed || echo missed' noticed)" "5 of 5"

echo "== six writers at once"
I="$T/Engine.ini"; whole=0
for round in 1 2 3 4 5 6 7 8; do
  printf '[A]\nk=0\nkeep=1\n' > "$I"
  for j in 1 2 3 4 5 6; do fn "ini_set '$I' A k$j 1" >/dev/null & done; wait
  [ "$(grep -c '^\[A\]$' "$I") $(grep -c '^keep=1$' "$I") $(grep -vcE '^(\[A\]|keep=1|k[0-9]?=[01])$' "$I")" = "1 1 0" ] && whole=$((whole + 1))
done
ok "the game's ini is never damaged" "$whole of 8" "8 of 8"
ok "nothing left over" "$(/usr/bin/find "$T" -name '*.tmp*' | wc -l | tr -d ' ')" 0

echo "$PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
