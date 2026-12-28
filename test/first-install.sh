#!/bin/bash
# The Install button on a mac that never had the launcher: one command goes through rosetta, wine, d3dmetal and the game, and
# still ends well when a part of it breaks. Temp folders, no Wine, no network, a made up d3dmetal.
#   test/first-install.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME TMPDIR="$T"; mkdir -p "$HOME" "$T/pack/lib/external/D3DMetal.framework/Versions/A/Resources" "$T/pack/lib/wine/x86_64-windows" "$T/pack/lib/wine/x86_64-unix"
SILVER_HOME="$T/none"; ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
echo plist > "$T/pack/lib/external/D3DMetal.framework/Versions/A/Resources/Info.plist"; echo lib > "$T/pack/lib/external/libd3dshared.dylib"
echo apple > "$T/pack/lib/wine/x86_64-windows/d3d12.dll"; echo apple > "$T/pack/lib/wine/x86_64-unix/d3d12.so"
tar -cJf "$T/d3dm.tar.xz" -C "$T/pack" lib; echo license > "$T/License.rtf"
sum() { shasum -a 256 "$1" | awk '{print $1}'; }
cat > "$T/fakes.sh" <<X2
D3DMETAL_RELEASES="
4 t4 four.tar.xz $(sum "$T/d3dm.tar.xz") $(sum "$T/License.rtf") 1 27
3 t3 three.tar.xz $(sum "$T/d3dm.tar.xz") $(sum "$T/License.rtf") 1 15
"
T="$T"
X2
cat >> "$T/fakes.sh" <<'X2'
did() { echo "$1" >> "$T/did"; }
MACOS=27; MACOS_V=27.0; MACOS_B=x; macos_load() { MACOS_V="$MACOS.0"; MACOS_B=x; }
uname() { if [ "${1:-}" = -m ]; then echo arm64; else command uname "$@"; fi; }
sw_vers() { echo "$MACOS.0"; }
rosetta_ok() { [ ! -f "$T/no-rosetta" ]; }
softwareupdate() { did softwareupdate; [ -f "$T/needs-password" ] || rm -f "$T/no-rosetta"; }
osascript() { did password; [ ! -f "$T/cancel" ] || return 1; rm -f "$T/no-rosetta"; }
space_check() { :; }; launcher_up() { false; }; game_up() { false; }; prefix_fit() { :; }; free_bytes() { echo 900000000000; }
cmd_install_runtime() { did wine; mkdir -p "$WINE_DIR/bin" "$WINE_DIR/lib/wine/x86_64-windows" "$WINE_DIR/lib/wine/x86_64-unix" "$WINE_DIR/lib/external"; echo dxmt > "$WINE_DIR/lib/wine/x86_64-windows/d3d11.dll"
  echo dxmt > "$WINE_DIR/.silver-engine"; printf '#!/bin/sh\n' > "$WINE_DIR/bin/wine"; chmod +x "$WINE_DIR/bin/wine"; }
cmd_init_prefix() { did windows; touch "$APP_HOME/prefix-made"; }; prefix_ok() { [ -f "$APP_HOME/prefix-made" ]; }
cmd_get_game() { did game; echo "first_download=ok"; }
codesign() { :; }; xattr() { :; }; gptk_find() { :; }
if ! command -v ditto >/dev/null; then ditto() { cp -a "$1" "$2"; }; fi
curl() { [ ! -f "$T/no-license" ] || return 1; local o=""; while [ $# -gt 0 ]; do [ "$1" != -o ] || o="$2"; shift; done; cp "$T/License.rtf" "$o"; }
download() { did d3dmetal; [ ! -f "$T/offline" ] || return 1; cp "$T/d3dm.tar.xz" "$2"; }
X2
fresh() { N=$((N + 1)); export SILVER_HOME="$T/home$N"; mkdir -p "$SILVER_HOME"; rm -f "$T"/did "$T"/no-rosetta "$T"/needs-password "$T"/cancel "$T"/offline "$T"/no-license; }
# $1 = what to break first, the rest is the command
run() { /bin/bash -c '. "$1"; . "$2"; eval "$3"; shift 3; "$@"' _ "$T/lib.sh" "$T/fakes.sh" "$@" > "$T/out" 2>&1; RC=$?; }
press() { run "${1:-:}" cmd_install_all --accept-d3dmetal; }
did() { tr '\n' ' ' < "$T/did" 2>/dev/null | sed 's/ $//'; }
errors() { grep -c '^오류: ' "$T/out"; }
state() { echo "$(cat "$SILVER_HOME/wine/.silver-engine" 2>/dev/null) $([ -f "$SILVER_HOME/.engine-auto" ] && echo auto || echo -) $(cat "$SILVER_HOME/wine/lib/wine/x86_64-windows/d3d12.dll" 2>/dev/null || echo -)"; }

echo "== one press"
fresh; press; ok "wine, windows, d3dmetal and the game, in that order" "$RC $(did)" "0 wine windows d3dmetal game"
ok "the game draws with d3dmetal" "$(state)" "d3dmetal - apple"; ok "no error line" "$(errors)" 0
ok "the license is kept with it" "$(cat "$SILVER_HOME/engines/d3dmetal/License.rtf" 2>/dev/null)" license
rm "$T/did"; press; ok "a second press downloads nothing twice" "$RC $(did)" "0 game"
fresh; run : cmd_install_all; ok "license not accepted: d3dmetal stays away, the rest works" "$RC $(did) / $(state)" "0 wine windows game / dxmt auto -"
fresh; run : cmd_setup --accept-d3dmetal; ok "setup alone brings it too" "$RC $(did) / $(state)" "0 wine windows d3dmetal / d3dmetal - apple"

echo "== rosetta is missing"
fresh; touch "$T/no-rosetta"; press; ok "installed on the way, no password" "$RC $(did)" "0 softwareupdate wine windows d3dmetal game"
fresh; touch "$T/no-rosetta" "$T/needs-password"; press; ok "asks for the password when it has to" "$RC $(did)" "0 softwareupdate password wine windows d3dmetal game"
fresh; touch "$T/no-rosetta" "$T/needs-password" "$T/cancel"; press; ok "password window closed: stops there and says so once" "$RC $(did) $(errors)" "1 softwareupdate password 1"
rm -f "$T/cancel" "$T/did"; press; ok "and the next press goes on" "$RC $(did)" "0 softwareupdate password wine windows d3dmetal game"

echo "== d3dmetal breaks"
fresh; touch "$T/offline"; press; ok "no download: the install goes on" "$RC $(did) / $(state)" "0 wine windows d3dmetal game / dxmt auto -"
ok "a warning, not an error" "$(errors) $(grep -c '^주의: ' "$T/out")" "0 3"
rm -f "$T/offline" "$T/did"; press; ok "the next press brings it and switches over" "$RC $(did) / $(state)" "0 d3dmetal game / d3dmetal - apple"
fresh; press 'ditto() { mkdir -p "$2"; return 1; }'; ok "disk full while it is copied: nothing half made stays" "$RC $(state) $([ -d "$SILVER_HOME/engines/d3dmetal" ] && echo left)" "0 dxmt auto - "
press; ok "and it works once there is room" "$RC $(state)" "0 d3dmetal - apple"
fresh; press 'cmd_get_game() { false; }'; ok "a failure after the d3dmetal step is still an error" "$([ "$RC" != 0 ] && echo failed)" failed
fresh; touch "$T/offline"; press 'cmd_get_game() { die "x"; }'; ok "also when d3dmetal had failed before it" "$RC $(errors)" "1 1"
fresh; press 'download() { kill -9 $$; }'; press; ok "killed in the middle of the download, pressed again" "$RC $(state)" "0 d3dmetal - apple"
fresh; touch "$T/no-license"; press; ok "apple's license can't be fetched: no d3dmetal either" "$RC $(did) $([ -e "$SILVER_HOME/engines/d3dmetal" ] && echo there)" "0 wine windows game "
fresh; press 'ditto() { mkdir -p "$2"; kill -9 $$ $BASHPID; }'; touch "$SILVER_HOME/prefix-made"; ok "killed while it is copied: half of it is there" "$(ls "$SILVER_HOME/engines/d3dmetal/external")" D3DMetal.framework
rm -f "$T/did"; press; ok "and the next press repairs it" "$RC $(did) / $(state)" "0 game / d3dmetal - apple"
fresh; press 'd3dmetal_fetch() { kill -9 $$; }'; touch "$T/offline"; press; ok "cut off before d3dmetal, then offline: the game still comes" "$RC $(did) $(errors) / $(state)" "0 wine windows d3dmetal game 0 / dxmt auto -"

echo "== not for everyone"
fresh; run : cmd_set engine dxmt; press; ok "dxmt picked by hand stays" "$RC $(did) / $(state)" "0 wine windows game / dxmt - -"
fresh; press MACOS=26; ok "macOS 26 gets version 3" "$RC $(state) $(ls "$SILVER_HOME/cache" | grep tar)" "0 d3dmetal - apple three.tar.xz"
fresh; press MACOS=14; ok "macOS 14 can't use it: no download, no error" "$RC $(did) $(errors)" "0 wine windows game 0"
fresh; press 'cmd_init_prefix() { did windows; touch "$APP_HOME/prefix-made"; echo arch=arm64 > "$WINE_DIR/.silver-wine"; }'; ok "arm64 wine has its own graphics" "$RC $(did)" "0 wine windows game"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
