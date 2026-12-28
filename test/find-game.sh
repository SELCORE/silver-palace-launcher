#!/bin/bash
# Finding a game another app already downloaded, bringing it in, and breaking that on purpose. Temp folders, tiny fake
# games, no Wine. On a mac the copies are real clones and dittos, on linux ditto is a cp.
#   test/find-game.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home0"; mkdir -p "$HOME" "$T/bin"
# ditto, and with DROP=<file> a ditto that says it's done while that file is missing. a program, not a function: on the mac runner
# a function that called the real ditto never got to the line after it
cat > "$T/bin/ditto" <<'X'
#!/bin/bash
[ -z "${SLOW:-}" ] || { mkdir -p "$2"; for i in $(seq 100); do echo "$i" >> "$2/part"; sleep 0.2; done; exit 0; }
if [ -x /usr/bin/ditto ]; then /usr/bin/ditto "$1" "$2"; else cp -a "$1" "$2"; fi || exit 1
[ -z "${DROP:-}" ] || { rm -f "$2/$DROP"; echo "dropped $DROP"; }
X
chmod +x "$T/bin/ditto"
export PATH="$T/bin:$PATH"
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
# no real Wine and no real game on this machine may count. $1 = what to break first
run() { /bin/bash -c '. "$1"; VOLUMES="$2"; need_wine() { :; }; game_up() { false; }; launcher_up() { false; }; wine_running() { false; }; eval "$3"; shift 3; "$@"' _ "$T/lib.sh" "$T/vol" "$@" 2>&1; }
link() { run "${2:-:}" cmd_link_game "$1"; }
game() { # <folder> <what is in it>
  mkdir -p "$1/SilverPalace/Content/Paks" "$1/SilverPalace/Binaries/Win64"
  echo "$2" > "$1/SilverPalaceClient.exe"; echo "$2" > "$1/SilverPalace/Content/Paks/a b.pak"; echo x > "$1/SilverPalace/Binaries/Win64/SilverPalaceClient-Win64-Shipping.exe"
}
fresh() { N=$((N + 1)); export SILVER_HOME="$T/home$N"; C="$SILVER_HOME/prefix/drive_c"; R="$C/Games/SilverPalace"; mkdir -p "$R"; }
what() { cat "$R/SilverPalaceClient.exe" 2>/dev/null || echo none; }
left() { ls -d "$SILVER_HOME"/.game-* 2>/dev/null | wc -l | tr -d ' '; }

echo "== finding"
fresh
CX="$HOME/Library/Application Support/CrossOver/Bottles/My Bottle/drive_c/Program Files/SilverPalaceLauncherGlobal/Silver Palace"
WH="$HOME/Library/Containers/com.isaacmarovitz.Whisky/Bottles/AB-12/drive_c/Games/Silver Palace"
EX="$T/vol/My SSD/게임 백업/Silver Palace"
ok "nothing anywhere" "$(run : cmd_find_games)" "found_count=0"
game "$CX" cx; game "$WH" wh; game "$EX" ex; game "$HOME/Downloads/Silver Palace" dl; game "$R" own
half="$HOME/.wine/drive_c/Silver Palace"; game "$half" half; mkdir "$half/Downloading"; echo x > "$half/Downloading/a.zip.001"
mkdir -p "$HOME/Games/empty"; echo x > "$HOME/Games/empty/SilverPalaceClient.exe"   # an exe without game data
ln -s "$(dirname "$CX")" "$HOME/Games/same one again"
places='fs_at() { case "$1" in *share) echo smbfs ;; *) echo exfat ;; esac; }'
game "$T/vol/share/Silver Palace" net; game "$T/vol/tm/Silver Palace" tm; mkdir "$T/vol/tm/Backups.backupdb"
paths() { sed -n 's/^found=[^|]*|[0-9]*|//p' | sort; }
ok "by itself: only crossover, nothing that makes macOS ask" "$(run "$places" cmd_find_games | paths)" "$CX"
ok "asked for: whisky and the external disk too, each once" "$(run "$places" cmd_find_games --all | paths)" "$(printf '%s\n' "$CX" "$WH" "$EX" | sort)"
ok "every size is a number over 0" "$(run "$places" cmd_find_games --all | grep '^found=' | awk -F'|' '$2 > 0' | wc -l | tr -d ' ')" 3
s=$SECONDS; run "$places; FIND_GAME_MAX=1; find() { sleep 30; }" cmd_find_games >/dev/null; ok "a disk that hangs is given up" "$([ $((SECONDS - s)) -lt 15 ] && echo yes)" yes

echo "== bringing it in"
fresh; out="$(link "$CX")"
ok "comes in" "$(tail -1 <<< "$out") $(what) $(left)" "imported=1 cx 0"
ok "the launcher knows it" "$(sed -n 's/^game=//p' "$SILVER_HOME/exes.conf")" "$R/SilverPalaceClient.exe"
ok "the one it came from is still there" "$(cat "$CX/SilverPalaceClient.exe")" cx
link "$EX" >/dev/null; ok "a second one takes its place" "$(what) $(left)" "ex 0"
fresh; link "$T/vol/My SSD" >/dev/null; ok "picking the folder above works" "$(what)" ex
fresh; echo x > "$EX/._SilverPalaceClient.exe"; touch "$EX/.DS_Store"; out="$(DROP=.DS_Store link "$EX" 'cp() { return 1; }')"
ok "mac litter that doesn't survive the copy is no reason to stop" "$(grep -c "^dropped" <<< "$out") $(what)" "1 ex"

echo "== broken on purpose, the game that was there has to stay"
old() { fresh; game "$R" old; }
no() { grep -c '^imported=1' <<< "$1"; }
old; mkdir -p "$T/wrong"; out="$(link "$T/wrong")"; ok "a folder without the game: refused" "$(no "$out") $(grep -c '^오류: ' <<< "$out") $(what)" "0 1 old"
old; out="$(link "$R")"; ok "the game's own place: refused" "$(no "$out") $(what)" "0 old"
old; out="$(link "$C")"; ok "the drive it is on: refused" "$(no "$out") $(what)" "0 old"
nocp='cp() { return 1; }'   # like another disk: no clone
old; out="$(link "$EX" "$nocp; free_bytes() { echo 1000000; }")"; ok "no room: says so, copies nothing" "$(no "$out") $(grep -c '공간이 모자라요' <<< "$out") $(what) $(left)" "0 1 old 0"
old; out="$(link "$EX" "$nocp; ditto() { mkdir -p \"\$2\"; echo half > \"\$2/SilverPalaceClient.exe\"; return 1; }")"; ok "copy fails half way" "$(no "$out") $(what) $(left)" "0 old 0"
old; out="$(DROP="SilverPalace/Content/Paks/a b.pak" link "$EX" "$nocp")"; ok "copy says done but a file is missing" "$(grep -c "^dropped" <<< "$out") $(no "$out") $(what) $(left)" "1 0 old 0"
if [ "$(no "$out")" != 0 ]; then echo "$out"; echo "-- from"; run : game_list "$EX"; echo "-- came in as"; run : game_list "$R"; fi
ok "the list names every file with its size" "$(run : game_list "$EX")" "$(printf '2 ./SilverPalace/Binaries/Win64/SilverPalaceClient-Win64-Shipping.exe\n3 ./SilverPalace/Content/Paks/a b.pak\n3 ./SilverPalaceClient.exe')"
old; out="$(link "$EX" 'game_list() { :; }')"; ok "no list to compare: doesn't count as the same" "$(no "$out") $(what) $(left)" "0 old 0"
old; out="$(link "$EX" 'eval "real_$(declare -f ren)"; ren() { case "$2" in */SilverPalace) [ -d "$GAME_IMPORT" ] && return 1 ;; esac; real_ren "$@"; }')"; ok "the new one can't take its place" "$(no "$out") $(what) $(left)" "0 old 0"
old; out="$(link "$EX" 'wine_idle() { false; }')"; ok "game running: refused" "$(no "$out") $(what)" "0 old"
old; out="$(link "$EX" 'launcher_up() { true; }; game_up() { true; }')"; ok "the launcher of another Wine is open: fine" "$(no "$out") $(what) $(left)" "1 ex 0"
old; out="$(link "$EX" 'wine_running() { [ -d "$GAME_IMPORT" ]; }')"; ok "game started while it copied: refused" "$(no "$out") $(what) $(left)" "0 old 0"
# power cut: nothing gets to clean up
cut='trap() { :; }; game_import_settle() { :; }'
old; link "$EX" "$cut; eval \"real_\$(declare -f ren)\"; ren() { real_ren \"\$@\"; exec true; }" >/dev/null; ok "power cut between the two moves: the place is empty" "$(what) $(left)" "none 2"
run : find_exes >/dev/null; ok "the next look puts the old one back" "$(what) $(left)" "old 0"
old; link "$EX" "$cut; find_exes() { exec true; }" >/dev/null; ok "power cut right after: new one in, old one still around" "$(what) $(left)" "ex 1"
run : find_exes >/dev/null; ok "the next look throws the old one away" "$(what) $(left)" "ex 0"
old; mkdir -p "$SILVER_HOME/.game-import"; game "$SILVER_HOME/.game-import" half; run : find_exes >/dev/null
ok "a half copy never counts as the game" "$(sed -n 's/^game=//p' "$SILVER_HOME/exes.conf")" "$R/SilverPalaceClient.exe"
ok "and it is cleared away" "$(left)" 0
# killed for real (kill -9), the copy still writing: half a real game is tens of GB
killed() { # starts an import with a slow ditto, $K is the one to kill
  old; export SLOW=1
  /bin/bash -c '. "$1"; need_wine() { :; }; game_up() { false; }; launcher_up() { false; }; wine_running() { false; }; cp() { return 1; }; change_must link-game; cmd_link_game "$2"' link-game "$T/lib.sh" "$EX" >/dev/null 2>&1 &
  K=$!; for _ in $(seq 100); do [ -f "$SILVER_HOME/.game-import/part" ] && break; sleep 0.1; done
  unset SLOW
}
copying() { ps -wwxo command= | grep -c "[d]itto .*$SILVER_HOME/.game-import\$" || true; }
killed; ok "sanity: the copy is running" "$([ "$(copying)" -gt 0 ] && echo yes)" yes
run : exes_refresh >/dev/null; ok "a look while it copies leaves it alone" "$([ -d "$SILVER_HOME/.game-import" ] && [ "$(copying)" -gt 0 ] && echo yes)" yes
kill -9 $K; wait $K 2>/dev/null; out="$(link "$EX")"; ok "killed, then again at once" "$(no "$out") $(what) $(left) $(copying)" "1 ex 0 0"
killed; kill -9 $K; wait $K 2>/dev/null; for _ in $(seq 50); do [ "$(copying)" = 0 ] && break; sleep 0.1; done
ok "killed: its copy stops too" "$(copying) $(what)" "0 old"
printf 'game=%s\nlauncher=%s\n' "$R/SilverPalaceClient.exe" "$R/SilverPalaceClient.exe" > "$SILVER_HOME/exes.conf"
run : cmd_status >/dev/null; ok "the next status throws the half copy away" "$(left) $(what)" "0 old"

echo "== why there is no room"
sp() { run "$1; space_need() { echo 100; }; free_bytes() { echo 5; }" space_check | grep '^space_'; }
ok "counts time machine's snapshots" "$(sp 'tmutil() { echo "Snapshots for disk /:"; echo com.apple.TimeMachine.2026-12-27-101010.local; echo com.apple.TimeMachine.2026-12-27-111010.local; }')" "space_short=5|100|115
space_snapshots=2"
ok "none" "$(sp 'tmutil() { echo "Snapshots for disk /:"; }' | tail -1)" "space_snapshots=0"
ok "tmutil fails: still says there is no room" "$(sp 'tmutil() { return 1; }')" "space_short=5|100|115
space_snapshots=0"
echo "passed $PASS, failed $FAIL"; [ "$FAIL" = 0 ]
