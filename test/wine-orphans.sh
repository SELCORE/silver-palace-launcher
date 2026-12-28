#!/bin/bash
# Programs of a Wine whose wineserver died stay for good. The next start clears them away: only the ones of this launcher's
# Wine folders, only when none of its wineservers runs, and never a Wine that is just starting. Fake programs, temp folder.
#   test/wine-orphans.sh       CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
command -v lsof >/dev/null 2>&1 && command -v cc >/dev/null 2>&1 || { echo "FAIL needs lsof and cc"; exit 1; }
T="$(cd "$(mktemp -d)" && pwd -P)"; ALL=""
trap 'kill -9 $ALL 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/a (home)"; W="$SILVER_HOME/wine"; mkdir -p "$HOME" "$W/bin" "$SILVER_HOME/prefix/drive_c" "$T/CrossOver/wine/bin"
unset SILVER_CORE SILVER_UI
./test/one-file.sh "${CTL:-$PWD/silverctl.sh}" --lib > "$T/lib.sh"
# like a Wine program: its own Wine's ntdll.so and locale.nls are mapped. MAP=one maps only the first, MAP=read only opens them
cat > "$T/p.c" <<'C'
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
int main(void) {
  const char *how = getenv("MAP"); char *f[2] = { getenv("SO"), getenv("NLS") }; int i, fd;
  for (i = 0; i < 2; i++) {
    if ((fd = open(f[i], O_RDONLY)) < 0) return 1;
    if (!strcmp(how, "read") || (i && !strcmp(how, "one"))) continue;
    if (mmap(0, 16, PROT_READ, MAP_PRIVATE, fd, 0) == MAP_FAILED) return 1;
    close(fd);
  }
  if ((fd = open(getenv("READY"), O_WRONLY | O_CREAT, 0600)) < 0) return 1;
  close(fd); sleep(120); return 0;
}
C
cc -o "$T/prog" "$T/p.c" || exit 1
wine_in() { mkdir -p "$1/bin" "$1/lib/wine/x86_64-unix" "$1/share/wine/nls"; cp "$T/prog" "$1/bin/prog"; echo "a library, or so it says" | tee "$1/lib/wine/x86_64-unix/ntdll.so" > "$1/share/wine/nls/locale.nls"; }
wine_in "$W"; wine_in "$T/CrossOver/wine"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
run() { rm -f "$T/ready"; ( export READY="$T/ready" MAP="${3:-both}" SO="$1/lib/wine/x86_64-unix/ntdll.so" NLS="$1/share/wine/nls/locale.nls"; exec -a "$2" "$1/bin/prog" ) & R=$!; disown $R; ALL="$ALL $R"; for _ in 1 2 3 4 5 6 7 8 9 10; do [ ! -e "$T/ready" ] || return 0; sleep 0.3; done; echo "FAIL the fake program did not start: $2"; exit 1; }   # <wine folder> <command line> [one|read]
gone() { kill -9 $ALL 2>/dev/null; ALL=""; }
clear_old() { /bin/bash -c '. "$1"; WINE_ORPHAN_AGE="$2"; eval "$3"; wine_orphans_clear' _ "$T/lib.sh" "${1:-0}" "${2:-:}" 2>/dev/null; sleep 0.2; }
alive() { local p r=""; for p in "$@"; do case "$(ps -o stat= -p "$p" 2>/dev/null)" in ""|Z*) r="$r gone" ;; *) r="$r alive" ;; esac; done; echo "${r# }"; }
DEV='C:\windows\system32\winedevice.exe'

run "$W" "$DEV"; a=$R; run "$W" 'C:\windows\explorer.exe /desktop'; b=$R; run "$T/CrossOver/wine" "$DEV"; c=$R
clear_old; ok "left behind: gone, another Wine's stays" "$(alive $a $b $c)" "gone gone alive"; gone
run "$W" 'ping -n 600 127.0.0.1'; a=$R; clear_old; ok "left behind with no .exe in its command line: gone too" "$(alive $a)" gone; gone
run "$W" "$DEV" read; a=$R; run "$W" "$DEV" one; b=$R; clear_old; ok "somebody who only reads our Wine's files: stays" "$(alive $a $b)" "alive alive"; gone
run "$W" "$DEV"; a=$R; run "$W" "$W/bin/wineserver"; b=$R; clear_old; ok "with a wineserver: nothing is touched" "$(alive $a $b)" "alive alive"; gone
run "$W" "$DEV"; a=$R; clear_old 60; ok "only just started: its wineserver may be on the way, it stays" "$(alive $a)" alive
clear_old 0 'eval "o$(declare -f wine_orphans)"; wine_orphans() { owine_orphans "$@"; : > "$HOME/up"; }; wine_running() { [ -e "$HOME/up" ]; }'; ok "a wineserver turns up while it looks: they stay" "$(alive $a)" alive; gone
run "$W" 'C:\Games\SilverPalaceClient.exe'; a=$R; run "$W" "$DEV"; b=$R; clear_old; ok "the game is there: nothing is touched" "$(alive $a $b)" "alive alive"; gone
run "$W" "$DEV"; a=$R; mv "$W" "$SILVER_HOME/wine-previous"; wine_in "$W"; clear_old; ok "from before a Wine update: gone too" "$(alive $a)" gone; gone
mv "$SILVER_HOME" "$T/moved"; ln -s "$T/moved" "$SILVER_HOME"; run "$W" "$DEV"; a=$R; clear_old; ok "data folder moved to another disk: gone" "$(alive $a)" gone; gone
mkdir "$T/a (home)x"; cp -R "$T/moved/wine" "$T/a (home)x/wine"; run "$T/a (home)x/wine" "$DEV"; a=$R; ( cd "$W/bin" && exec -a "vim notes.exe" sleep 60 ) & b=$!; disown $b; ALL="$ALL $b"; sleep 0.3
clear_old; ok "a folder with a longer name, an editor in the Wine folder: both stay" "$(alive $a $b)" "alive alive"; gone
echo "== who asks for it"
for f in "cmd_play --direct" cmd_launcher_warm cmd_game_update cmd_download_resume cmd_get_game "cmd_install_launcher x.exe"; do
  got="$(/bin/bash -c '. "$1"; need_prefix() { :; }; runtime_settle() { :; }; setting() { echo 1; }; wine_orphans_clear() { echo cleared; exit; }
    for n in exe_of spwin_exe game_up launcher_up need_launcher space_check game_dir prefix_ok low_power_on; do eval "$n() { echo looked >&2; exit; }"; done; '"$f" _ "$T/lib.sh" 2>&1 | head -1)"
  ok "${f%% *} does before it looks at anything" "$got" cleared
done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
