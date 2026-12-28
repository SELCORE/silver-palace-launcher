#!/bin/bash
# break-it tests for `silverctl.sh move-home` and `silverctl.sh snapshot`. fake wine, fake game, throwaway folders only:
#   runtime/test/launcher-move-snapshot.sh [all|basic|kill|full|yank]
# mac: makes its own small apfs disk images. linux (root): tmpfs mounts + stubs, good enough for the logic.
# kill = kill -9 the script after every single step of the switch / restore, then check the next command repairs it.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WHAT="${1:-all}"; STEP="${STEP:-1}"; FROM="${FROM:-1}"   # STEP=4 FROM=2: steps 2, 6, 10 ... (to run in parallel)
W="$(mktemp -d "${TMPDIR:-/tmp}/sp-move-test.XXXXXX")"; W="$(cd "$W" && pwd -P)"
MAC=0; [ "$(uname)" = Darwin ] && MAC=1
D1="$W/외장 SSD (테스트) 🎮"; D2="$W/second & disk's"; IN="$W/in ternal/앱 (데이터)"
export SILVER_HOME="$IN/Silver Palace Launcher"
unset SILVER_UI LANG LC_ALL LC_CTYPE   # an app opened from finder has no LANG, and mac df then prints ? for korean names
export TMPDIR="$W/tmp"; mkdir -p "$TMPDIR" "$W/stubs" "$IN"
PASS=0; FAIL=0
ok() { PASS=$((PASS + 1)); [ -z "${V:-}" ] || echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; [ ! -f "$W/out" ] || tail -5 "$W/out" | sed 's/^/    | /'; }
check() { local n="$1"; shift; if "$@"; then ok "$n"; else bad "$n"; fi; }
if [ $MAC = 1 ]; then
  attach() { # <image> <size> <mount point> [fs]
    mkdir -p "$3"; hdiutil create -quiet -size "$2" -fs "${4:-APFS}" -volname "$(basename "$3")" -type SPARSE "$1" && hdiutil attach -quiet -nobrowse -mountpoint "$3" "$1.sparseimage"; }
  detach() { hdiutil detach -quiet -force "$1" 2>/dev/null; }
  reattach() { mkdir -p "$2"; hdiutil attach -quiet -nobrowse -mountpoint "$2" "$1.sparseimage"; }
else
  # mounted twice, so the files are still there after pulling one of them out
  attach() { mkdir -p "$3" "$1.disk"; mount -t tmpfs -o size="$2" tmpfs "$1.disk"; mount --bind "$1.disk" "$3"; echo "$3 ${4:-apfs}" >> "$W/fs"; }
  detach() { umount -l "$1" 2>/dev/null; }
  reattach() { mount --bind "$1.disk" "$2"; }
  printf '#!/bin/bash\nrm -rf "$2.x"; if [ -d "$1" ]; then mkdir -p "$2" && cp -a "$1/." "$2/"; else cp -a "$1" "$2"; fi\n' > "$W/stubs/ditto"
  printf '#!/bin/bash\nif [ "$1" = -f%%z ]; then shift; exec /usr/bin/stat -c %%s "$@"; fi; exec /usr/bin/stat "$@"\n' > "$W/stubs/stat"
  # "dev on /mount (apfs, local)" like macos
  printf '#!/bin/bash\nawk %s /proc/mounts | grep -vx / | while read -r m; do m="$(printf "%%b" "$m")"; f="$(grep -F "$m " "%s/fs" | tail -1)"; echo "x on $m (${f##* }, local)"; done; echo "x on / (apfs, local)"\n' "'{print \$2}'" "$W" > "$W/stubs/macmount"
  printf '#!/bin/bash\nexit 1\n' > "$W/stubs/pgrep"   # several of these tests run side by side here and must not see each other's fake launcher.exe
  printf '#!/bin/bash\ncase "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in *UTF-8*) exec /usr/bin/df "$@" ;; esac\n/usr/bin/df "$@" | LC_ALL=C sed "s/[^ -~]/?/g"; exit "${PIPESTATUS[0]}"\n' > "$W/stubs/df"   # like the mac one
  chmod +x "$W/stubs"/*; export PATH="$W/stubs:$PATH"; : > "$W/fs"
fi
sed "s|/sbin/mount|$([ $MAC = 1 ] && echo /sbin/mount || echo "'$W/stubs/macmount'")|" "${SCRIPT:-$REPO/silverctl.sh}" > "$W/silverctl.sh"
# same script, but dies (-9) after the SP_KILL_AT'th command once the switch / the restore starts
KT='SP_N=0; set -T; trap '"'"'SP_N=$((SP_N + 1)); [ "$SP_N" != "${SP_KILL_AT:-0}" ] || { echo "$BASH_COMMAND" > "$SP_KILLED"; kill -9 $$; }'"'"' DEBUG'
perl -pe 'BEGIN { $k = shift } s/^    sleep 2$/    sleep 0.1/; print "$k\n" if /^\s+move_put switch / || /^\s+echo "\$\$ \$id" \| write_file "\$SNAP_JOURNAL"/' "$KT" "$W/silverctl.sh" > "$W/kill.sh"
export SP_KILLED="$W/killed"
S() { /bin/bash "$W/silverctl.sh" "$@" > "$W/out" 2>&1; }
K() { rm -f "$SP_KILLED"; { SP_KILL_AT="$1" /bin/bash "$W/kill.sh" "${@:2}" > "$W/out" 2>&1; } 2>/dev/null; }
pe() { perl -e 'my ($f, $m, $t) = @ARGV; my $d = "MZ" . ("\0" x 58) . pack("V", 64) . "PE\0\0" . pack("v", hex $m) . $t; open(my $o, ">", $f) or die; print $o $d' "$1" "$2" "$3"; }
wipe() { # everything in a folder this script made
  case "$1" in "$W"/*) ;; *) return 1 ;; esac
  find "${1:?}" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null; }
fixture() { # [MB of game data]
  local h="$SILVER_HOME" g
  wipe "$IN"; [ ! -d "$D1" ] || wipe "$D1"; [ ! -d "$D2" ] || wipe "$D2"
  mkdir -p "$h/wine/bin" "$h/logs" "$h/prefix/dosdevices" "$h/prefix/drive_c/windows/system32" "$h/prefix/drive_c/windows/syswow64" "$h/prefix/drive_c/users/crossover"
  g="$h/prefix/drive_c/Program Files/SilverPalaceLauncherGlobal/Silver Palace"
  mkdir -p "$g/SilverPalace/Saved/Config/WindowsClient" "$g/SilverPalace/Saved/Version" "$g/SilverPalace/Content/한글 폴더 (1) 🎧"
  printf '#!/bin/bash\n[ ! -f "$(dirname "$0")/broken" ] || exit 1\ncase "$1" in --version) echo wine-11 ;; wineboot) : > "$WINEPREFIX/.update-timestamp" ;; esac\nexit 0\n' > "$h/wine/bin/wine"
  printf '#!/bin/bash\nexit 0\n' > "$h/wine/bin/wineserver"; chmod +x "$h/wine/bin/"*
  echo wine-A > "$h/wine/.silver-runtime"; echo "ace=builtin" > "$h/wine/.silver-wine"; echo dxmt > "$h/wine/.silver-engine"; mkdir -p "$h/wine/.silver/dxmt-backup"
  printf 'engine=dxmt\nretina=1\nruntime_flavor=standard\n' > "$h/settings.conf"; echo "1 0" > "$h/.metal4-reset"
  pe "$h/prefix/drive_c/windows/system32/kernel32.dll" 8664 "old good"; echo 32bit > "$h/prefix/drive_c/windows/syswow64/a.dll"
  local f; for f in system user userdef; do printf 'WINE REGISTRY Version 2\n%s v1\n' "$f" > "$h/prefix/$f.reg"; done
  ln -s ../drive_c "$h/prefix/dosdevices/c:"; ln -s / "$h/prefix/dosdevices/z:"
  dd if=/dev/urandom of="$g/SilverPalace/Content/한글 폴더 (1) 🎧/pak '1'.pak" bs=1048576 count="${1:-2}" 2>/dev/null
  pe "$g/SilverPalaceClient.exe" 8664 game; pe "$h/prefix/drive_c/Program Files/SilverPalaceLauncherGlobal/SilverPalaceLauncherGlobal.exe" 8664 launcher
  printf 1.0 > "$g/SilverPalace/Saved/Version/Version.txt"; printf '[a]\nq=1\n' > "$g/SilverPalace/Saved/Config/WindowsClient/GameUserSettings.ini"
  printf 'game=%s\nlauncher=%s\n' "$g/SilverPalaceClient.exe" "$h/prefix/drive_c/Program Files/SilverPalaceLauncherGlobal/SilverPalaceLauncherGlobal.exe" > "$h/exes.conf"
  G="$g"
}
sums() { (cd "$1" 2>/dev/null && find . \( -name .snapshot-restoring -o -name .move-test.\* -o -path ./logs -o -path ./snapshots -o -name .exes-\* -o -name .update-timestamp -o -name .silver-applied -o -name shader-warm -o -path ./playtime -o -path ./cache \) -prune -o \( -type f -exec shasum {} + -o -type l -exec sh -c 'for l; do echo "$(readlink "$l") $l"; done' _ {} + \) | sort); }
settle() { local i; for i in $(seq 100); do [ -e "$SILVER_HOME.move" ] || [ -e "$SILVER_HOME.move.rm" ] || return 0; S status; sleep 0.1; done; return 1; }
leftovers() { find "$IN" "$D1" "$D2" -maxdepth 1 \( -name '*.moving' -o -name '*_bak' -o -name '*.move*' -o -name '*.link' \) 2>/dev/null; }
copies() { find "$IN" "$D1" "$D2" -maxdepth 1 -type d -name 'Silver Palace Launcher*' 2>/dev/null | wc -l | tr -d ' '; }
healthy() { # <name>: the data folder is whole and there is exactly one copy of it
  X="$(sums "$SILVER_HOME/")"
  if [ "$X" != "$REF" ]; then bad "$1: data differs"; diff <(echo "$REF") <(echo "$X") | head -6; return 1; fi
  if [ -n "$(leftovers)" ]; then bad "$1: leftovers: $(leftovers | tr '\n' ' ')"; return 1; fi
  if [ "$(copies)" != 1 ]; then bad "$1: $(copies) copies"; return 1; fi
  ok "$1"; }
ext() { [ -L "$SILVER_HOME" ] && [ "$(cd "$SILVER_HOME" && pwd -P)" = "$1/Silver Palace Launcher" ]; }

echo "test folder: $W"
trap 'for d in "$D1" "$D2" "$W/ex fat"; do detach "$d"; done' EXIT   # stopped halfway: leave no disk image behind
trap 'exit 130' INT TERM HUP
attach "$W/d1" 300m "$D1" || { echo "cannot make disk 1"; exit 1; }
attach "$W/d2" 300m "$D2" || { echo "cannot make disk 2"; exit 1; }

if [ "$WHAT" = all ] || [ "$WHAT" = basic ]; then
  echo "== move: round trip"
  fixture 20; REF="$(sums "$SILVER_HOME")"
  S move-check "$D1"; check "move-check ok" grep -qx 'move_state=ok' "$W/out"
  S move-home "$D1"; check "out: exit 0" [ $? = 0 ]; check "out: linked" ext "$D1"; healthy "out"
  S status; check "status sees prefix" grep -q '^prefix=있음' "$W/out"
  S move-check "$D1"; check "move-check: exists" grep -qx 'move_state=exists' "$W/out"
  S move-home "$D2"; check "ext to ext: exit 0" [ $? = 0 ]; check "ext to ext: linked" ext "$D2"; healthy "ext to ext"
  mkdir -p "$D2/sub 폴더"; S move-home "$D2/sub 폴더"; check "same disk: exit 0" [ $? = 0 ]; check "same disk: linked" ext "$D2/sub 폴더"
  check "same disk: data same" [ "$(sums "$SILVER_HOME/")" = "$REF" ]
  S move-home --internal; check "in: exit 0" [ $? = 0 ]; check "in: real folder" [ ! -L "$SILVER_HOME" ]; healthy "in"
  echo "== move: refusals leave everything alone"
  mkdir -p "$SILVER_HOME/logs/x"; S move-home "$SILVER_HOME/logs/x"; check "inside itself refused" [ $? != 0 ]; healthy "inside itself"
  S move-home "$W/nope"; check "missing folder refused" [ $? != 0 ]
  mkdir -p "$D1/Silver Palace Launcher"; S move-home "$D1"; check "existing folder refused" [ $? != 0 ]; rmdir "$D1/Silver Palace Launcher"; healthy "existing folder"
  if [ $MAC = 1 ]; then attach "$W/ex" 100m "$W/ex fat" ExFAT; else attach "$W/ex" 100m "$W/ex fat" exfat; fi
  S move-check "$W/ex fat"; check "exfat: move-check says fs" grep -qx 'move_state=fs' "$W/out"
  S move-home "$W/ex fat"; check "exfat refused" [ $? != 0 ]; healthy "exfat"; detach "$W/ex fat"
  dd if=/dev/zero of="$D1/fill" bs=1048576 count=285 2>/dev/null
  S move-check "$D1"; check "no room: move-check says space" grep -qx 'move_state=space' "$W/out"
  S move-home "$D1"; check "no room refused" [ $? != 0 ]; healthy "no room"; rm -f "${D1:?}/fill"
  mkdir "${SILVER_HOME}_bak"; S move-home "$D1"; check "old _bak refused" [ $? != 0 ]; rmdir "${SILVER_HOME}_bak"; healthy "old _bak"
  echo "== move: a copy that comes out wrong is caught"
  fixture 5; REF="$(sums "$SILVER_HOME")"
  # same size, one flipped byte, every time: size and count checks can't see it
  mkdir -p "$W/badcp"; R1="$(command -v ditto)"
  printf '#!/bin/bash\n"%s" "$@" || exit 1\nf="$(find "$2" -name "*.pak" 2>/dev/null | head -1)"; [ -z "$f" ] || printf X | dd of="$f" bs=1 seek=1000 conv=notrunc 2>/dev/null\n' "$R1" > "$W/badcp/ditto"
  printf '#!/bin/bash\n/bin/cp "$@" || exit 1\nfor l; do :; done; case "$l" in *.pak) printf X | dd of="$l" bs=1 seek=1000 conv=notrunc 2>/dev/null ;; esac\n' > "$W/badcp/cp"; chmod +x "$W/badcp/"*
  PATH="$W/badcp:$PATH" S move-home "$D1"; check "bad disk refused" [ $? != 0 ]; check "bad disk: says so" grep -q '원본과 달라서' "$W/out"; settle; healthy "bad disk"
  rm -f "${W:?}/badcp/cp"; PATH="$W/badcp:$PATH" S move-home "$D1"; check "one bad file: fixed by copying it again" [ $? = 0 ]; healthy "one bad file"; S move-home --internal
  echo "== move: something else fills the disk while it copies"
  printf '#!/bin/bash\ndd if=/dev/zero of="%s/fill" bs=1048576 2>/dev/null; exec "%s" "$@"\n' "$D1" "$R1" > "$W/badcp/ditto"
  PATH="$W/badcp:$PATH" S move-home "$D1"; check "filled up: refused" [ $? != 0 ]; check "filled up: has an error line" grep -q '^오류: ' "$W/out"; rm -f "${D1:?}/fill"; settle; healthy "filled up"
  echo "== move: wine does not start from the new place"
  fixture 5; printf '#!/bin/bash\ncase "$(cd "$(dirname "$0")" && pwd -P)" in "%s"/*) exit 1 ;; esac\necho wine-11\n' "$D1" > "$SILVER_HOME/wine/bin/wine"; REF="$(sums "$SILVER_HOME")"
  S move-home "$D1"; check "rolled back" [ $? != 0 ]; settle; check "still internal" [ ! -L "$SILVER_HOME" ]; healthy "rolled back"
  echo "== move: other commands wait while it runs"
  fixture 40; REF="$(sums "$SILVER_HOME")"
  printf '#!/bin/bash\nsleep 3\nexec "%s" "$@"\n' "$R1" > "$W/badcp/ditto"
  PATH="$W/badcp:$PATH" /bin/bash "$W/silverctl.sh" move-home "$D1" > "$W/mv" 2>&1 & P=$!; sleep 1.5
  S set retina 0; check "set refused" [ $? != 0 ]; S play; check "play refused" [ $? != 0 ]; S move-home "$D2"; check "second move refused" [ $? != 0 ]
  S status; check "status says moving" grep -qx 'moving=1' "$W/out"
  wait $P; check "move finished" [ $? = 0 ]; settle; healthy "after waiting"
  S move-home --internal
  echo "== move: stopped in the middle of the copy"
  for sig in TERM KILL HUP; do
    printf '#!/bin/bash\n"%s" "$@"; sleep 4\n' "$R1" > "$W/badcp/ditto"
    PATH="$W/badcp:$PATH" /bin/bash "$W/silverctl.sh" move-home "$D1" > "$W/mv" 2>&1 & P=$!; sleep 1.5; kill -$sig $P; wait $P 2>/dev/null
    pkill -f "$W/badcp/ditto" 2>/dev/null; settle; healthy "stopped by $sig"
  done

  echo "== move: the launcher app quits while it copies (nobody reads the output any more)"
  for how in DEFAULT IGNORE; do
    printf '#!/bin/bash\n"%s" "$@"; for i in 1 2 3 4 5 6; do dd if=/dev/zero of="$2/slow$i" bs=1048576 count=9 2>/dev/null; sleep 1; done\n' "$R1" > "$W/badcp/ditto"
    PATH="$W/badcp:$PATH" perl -e '$SIG{PIPE} = shift; pipe(my $r, my $w); if (!fork) { close $r; open(STDOUT, ">&", $w); open(STDERR, ">&", $w); exec @ARGV } close $w; sleep 1; close $r; wait' $how /bin/bash "$W/silverctl.sh" move-home "$D1"
    check "app quit ($how): copy stopped too" [ -z "$(ps ax -o command= | grep -F "$W/badcp/ditto" | grep -v grep)" ]; settle; check "app quit ($how): still here" [ ! -L "$SILVER_HOME" ]; healthy "app quit ($how)"
  done

  echo "== snapshot: make, break, restore"
  fixture; W32="$SILVER_HOME/prefix/drive_c/windows"
  S snapshot make; check "make" [ $? = 0 ]; ID="$(sed -n 's/^snapshot_made=//p' "$W/out")"; REF="$(sums "$SILVER_HOME")"
  check "no game files inside" [ -z "$(find "$SILVER_HOME/snapshots" -name '*.pak' -o -name '*Client.exe')" ]
  GAME="$(shasum "$G/SilverPalaceClient.exe")"
  : > "$W32/system32/kernel32.dll"; echo junk > "$W32/system32/new.dll"; rm -f "${W32:?}/syswow64/a.dll"; echo broken > "$SILVER_HOME/prefix/system.reg"
  printf 'engine=dxmt\nretina=0\nruntime_flavor=lite\n' > "$SILVER_HOME/settings.conf"; echo 'q=9' > "$G/SilverPalace/Saved/Config/WindowsClient/GameUserSettings.ini"
  echo patched >> "$G/SilverPalaceClient.exe"; printf 1.1 > "$G/SilverPalace/Saved/Version/Version.txt"; P2="$(shasum "$G/SilverPalaceClient.exe")"
  S status; check "status: broken prefix seen" grep -q '^prefix=없음' "$W/out"; check "status: offers it" grep -q "^snapshot_before=$ID " "$W/out"
  S snapshot make; check "make refused on a broken prefix" [ $? != 0 ]
  S snapshot restore "$ID"; check "restore" [ $? = 0 ]
  S status; check "prefix ok again" grep -q '^prefix=있음' "$W/out"
  check "windows back" [ -f "$W32/syswow64/a.dll" ]; check "junk gone" [ ! -e "$W32/system32/new.dll" ]; check "registry back" grep -q 'system v1' "$SILVER_HOME/prefix/system.reg"
  check "setting back" grep -qx 'retina=1' "$SILVER_HOME/settings.conf"; check "wine flavor kept" grep -qx 'runtime_flavor=lite' "$SILVER_HOME/settings.conf"
  check "game config back" grep -q 'q=1' "$G/SilverPalace/Saved/Config/WindowsClient/GameUserSettings.ini"
  check "patched game untouched" [ "$(shasum "$G/SilverPalaceClient.exe")" = "$P2" ]; check "game version file untouched" grep -q 1.1 "$G/SilverPalace/Saved/Version/Version.txt"
  U="$(ls "$SILVER_HOME/snapshots" | grep undo | tail -1)"; S snapshot restore "$U"; check "undo of a broken state refused" [ $? != 0 ]
  S snapshot restore ../../x; check "bad name refused" [ $? != 0 ]; S snapshot delete ''; check "empty name refused" [ $? != 0 ]
  pe "$W/arm.dll" aa64 x; mv "$SILVER_HOME/wine/.silver-wine" "$W/sw"; echo arch=arm64 > "$SILVER_HOME/wine/.silver-wine"
  S snapshot restore "$ID"; check "other cpu refused" [ $? != 0 ]; mv "$W/sw" "$SILVER_HOME/wine/.silver-wine"
  S snapshot delete "$ID"; check "delete" [ ! -e "$SILVER_HOME/snapshots/$ID" ]
  echo "== snapshot: automatic ones and how many stay"
  fixture; sed '/^main "\$@"$/d' "$W/silverctl.sh" > "$W/lib.sh"
  for i in 1 2 3 4 5 6; do
    [ $i != 3 ] || printf 2.0 > "$G/SilverPalace/Saved/Version/Version.txt"
    bash -c '. "$1"; snap_auto; snap_auto' _ "$W/lib.sh" >/dev/null 2>&1; [ $i -lt 3 ] || sleep 1
    for m in "$SILVER_HOME"/snapshots/*/meta; do perl -pi -e 's/^when=(\d+)/"when=" . ($1 - 90000)/e' "$m"; done
  done
  N="$(ls "$SILVER_HOME/snapshots" | wc -l | tr -d ' ')"; check "4 kept (3 new + the one before the patch), got $N" [ "$N" = 4 ]
  S status; O="$(sed -n 's/^snapshot_before=//p' "$W/out" | cut -d' ' -f1)"; check "before-patch one offered" grep -qx 'game=1.0' "$SILVER_HOME/snapshots/$O/meta"
  echo "== while the windows environment is being made"
  fixture; S snapshot make; ID="$(sed -n 's/^snapshot_made=//p' "$W/out")"; REF="$(sums "$SILVER_HOME/")"; sleep 60 & P=$!; echo $P > "$SILVER_HOME/.prefix-making"
  for c in "move-home $D1" "snapshot make" "snapshot restore $ID" stop repair; do
    case "$c" in move*) S move-home "$D1" ;; *) S $c ;; esac
    check "${c%% /*}: refused" [ $? != 0 ]; check "${c%% /*}: says why" grep -q '만드는 중이에요' "$W/out"
  done
  kill $P; wait $P 2>/dev/null; rm -f "${SILVER_HOME:?}/.prefix-making"; healthy "making: nothing touched"
  S move-home "$D1"; check "made: can move again" [ $? = 0 ]
  echo "== why the game draws with dxmt"
  why() { S status; sed -n 's/^dxmt_why=//p' "$W/out"; }
  fixture; check "picked by hand: chosen" [ "$(why)" = chosen ]
  S set engine d3dmetal; check "d3dmetal set but not there: missing" [ "$(why)" = missing ]
  bash -c '. "$1"; engine_auto_dxmt' _ "$W/lib.sh" >/dev/null 2>&1; check "launcher fell back: auto" [ "$(why)" = auto ]
  R="$W/redist"; mkdir -p "$R/lib/external/D3DMetal.framework/Versions/A/Resources" "$R/lib/wine/x86_64-windows" "$R/lib/wine/x86_64-unix" "$W/signed"; echo x > "$R/lib/external/libd3dshared.dylib"
  printf '#!/bin/bash\nexit 0\n' > "$W/signed/codesign"; chmod +x "$W/signed/codesign"
  PATH="$W/signed:$PATH" S gptk-import "$R"; check "d3dmetal brought in" [ $? = 0 ]; check "fell back before: d3dmetal again" [ -z "$(why)" ]; check "engine setting back" grep -qx engine=d3dmetal "$SILVER_HOME/settings.conf"
  S set engine dxmt; PATH="$W/signed:$PATH" S gptk-import "$R"; check "picked dxmt by hand: left alone" [ "$(why)" = chosen ]
  echo arch=arm64 > "$SILVER_HOME/wine/.silver-wine"; check "arm64 wine: arm64" [ "$(why)" = arm64 ]
  mkdir -p "$SILVER_HOME/snapshots/.part-dead"; bash -c '. "$1"; snap_prune' _ "$W/lib.sh"; check "half-made one swept" [ ! -e "$SILVER_HOME/snapshots/.part-dead" ]
fi

if [ "$WHAT" = all ] || [ "$WHAT" = kill ]; then
  for mode in ${MODES-out in ext rename rename-in}; do
    echo "== move, kill -9 after every step: $mode"; n=$((FROM - STEP)); F0=$FAIL
    while :; do
      n=$((n + STEP)); fixture 1; mkdir -p "$D2/a" "$IN/sub"
      case $mode in out) T="$D1" ;; in) S move-home "$D1"; T=--internal ;; ext) S move-home "$D1"; T="$D2" ;; rename) T="$IN/sub" ;; rename-in) S move-home "$IN/sub"; T=--internal ;; esac
      REF="$(sums "$SILVER_HOME/")"
      K $n move-home "$T" 2>/dev/null; [ -f "$SP_KILLED" ] || { check "$mode: ran to the end at $n" grep -q "^moved=" "$W/out"; break; }
      S status & S settings & S home-info & wait   # the app asks for all of these at once
      if ! settle; then bad "$mode $n ($(cat "$SP_KILLED")): never settles"; continue; fi
      if [ $mode = rename ] || [ $mode = rename-in ]; then
        if [ "$(sums "$SILVER_HOME/")" = "$REF" ] && [ -z "$(leftovers)" ]; then ok "$mode $n"; else bad "$mode $n ($(cat "$SP_KILLED")): broken; $(leftovers)"; fi
      else healthy "$mode $n ($(cat "$SP_KILLED"))"; fi
      [ $((FAIL - F0)) -lt 5 ] || break
    done; echo "  $n steps"
  done
fi
if [ -z "${NOSNAP:-}" ] && { [ "$WHAT" = all ] || [ "$WHAT" = kill ]; }; then
  echo "== snapshot restore, kill -9 after every step"; n=$((FROM - STEP)); F0=$FAIL
  while :; do
    n=$((n + STEP)); fixture 1; S snapshot make; ID="$(sed -n 's/^snapshot_made=//p' "$W/out")"; REF="$(sums "$SILVER_HOME")"
    echo bad > "$SILVER_HOME/prefix/drive_c/windows/syswow64/a.dll"; echo bad > "$SILVER_HOME/prefix/system.reg"; sed -i.b 's/retina=1/retina=0/' "$SILVER_HOME/settings.conf"; rm -f "${SILVER_HOME:?}/settings.conf.b"
    BADREF="$(sums "$SILVER_HOME")"
    K $n snapshot restore "$ID" 2>/dev/null; [ -f "$SP_KILLED" ] || { check "restore: ran to the end at $n" grep -q "^snapshot_restored=" "$W/out"; break; }
    S status & S settings & wait; S status
    X="$(sums "$SILVER_HOME")"
    if [ -e "$SILVER_HOME/.snapshot-restoring" ] || [ -n "$(find "$SILVER_HOME" -name '*.snap-*' -not -path '*/snapshots/*')" ]; then bad "restore $n ($(cat "$SP_KILLED")): unfinished"
    elif [ "$X" = "$REF" ] || [ "$X" = "$BADREF" ]; then ok "restore $n"; else bad "restore $n ($(cat "$SP_KILLED")): half and half"; diff <(echo "$REF") <(echo "$X") | head -6; fi
    [ $((FAIL - F0)) -lt 5 ] || break
  done; echo "  $n steps"
fi

if [ "$WHAT" = all ] || [ "$WHAT" = full ]; then
  echo "== full disk: data folder on a disk with 0 bytes left"
  fixture 5; S move-home "$D1"; REF="$(sums "$SILVER_HOME/")"
  C="$SILVER_HOME/prefix/drive_c/Program Files/SilverPalaceLauncherGlobal/Silver Palace/SilverPalace/Saved/Config/WindowsClient"
  { printf '[SystemSettings]\n'; seq -f 'my.setting%g=1' 20000; } | tee "$C/Engine.ini" > "$W/engine.ini"
  dd if=/dev/zero of="$D1/fill" bs=65536 2>/dev/null; dd if=/dev/zero of="$D1/fill2" bs=512 2>/dev/null
  S snapshot make; check "snapshot refused" [ $? != 0 ]; check "says no space" grep -q '공간이' "$W/out"
  check "nothing half-made" [ -z "$(ls -A "$SILVER_HOME/snapshots" 2>/dev/null)" ]
  S status; check "status works" [ $? = 0 ]
  S play --none; check "play warns about the space" grep -q '밖에 없어요' "$W/out"
  check "game config not cut short" cmp -s "$W/engine.ini" "$C/Engine.ini"
  check "no cut short backup" [ ! -e "$SILVER_HOME/backups/Engine.ini.original" ]; check "no half written files" [ -z "$(find "$C" -name '*.tmp*')" ]
  REF="$(sums "$SILVER_HOME/")"
  cp "$SILVER_HOME/settings.conf" "$W/conf"; S set retina 0; check "settings survive a failed write" [ -s "$SILVER_HOME/settings.conf" ]; cp "$W/conf" "$SILVER_HOME/settings.conf" 2>/dev/null
  S move-home --internal; check "can still move back" [ $? = 0 ]; healthy "full disk, moved back"
  rm -f "${D1:?}/fill" "${D1:?}/fill2"
  echo "== game config edited with only a little room left"
  sed '/^main "\$@"$/d' "$W/silverctl.sh" > "$W/lib.sh"
  fixture; S move-home "$D1"; cp "$W/engine.ini" "$C/Engine.ini"; B="$SILVER_HOME/backups"; mkdir -p "$D1/bits"
  for i in $(seq 24); do dd if=/dev/zero of="$D1/bits/$i" bs=65536 count=1 2>/dev/null; done
  dd if=/dev/zero of="$D1/fill" bs=65536 2>/dev/null; dd if=/dev/zero of="$D1/fill2" bs=512 2>/dev/null
  for ((i = 0; i <= 24; i++)); do
    [ $i = 0 ] || rm -f "${D1:?}/bits/$i"; [ $((i % 2)) = 0 ] || continue
    bash -c '. "$1"; web_gpu_apply' _ "$W/lib.sh" > "$W/out" 2>&1
    if [ -e "$B/Engine.ini.original" ] && ! cmp -s "$W/engine.ini" "$B/Engine.ini.original"; then bad "$i x 64k free: backup cut short"; break; fi
    if [ -n "$(find "$C" "$B" -name '*.tmp*' 2>/dev/null)" ]; then bad "$i x 64k free: half written file left"; break; fi
    if cmp -s "$W/engine.ini" "$C/Engine.ini"; then ok "$i x 64k free: untouched"
    elif [ "$(grep -v '^r.CEFGPU' "$C/Engine.ini")" = "$(cat "$W/engine.ini")" ] && [ -e "$B/Engine.ini.original" ]; then ok "$i x 64k free: edited, with a backup"; DONE=1; break
    else bad "$i x 64k free: config broken"; break; fi
  done; check "edited in the end" [ "${DONE:-0}" = 1 ]
  rm -rf "${D1:?}/bits" "${D1:?}/fill" "${D1:?}/fill2"
  echo "== settings written while the disk is nearly full are written again later"
  sed '/^main "\$@"$/d' "$W/silverctl.sh" > "$W/lib.sh"; M="$SILVER_HOME/prefix/.silver-applied"
  F="$W/free"; low() { echo "$1" > "$F"; bash -c '. "$1"; free_bytes() { cat "'"$F"'"; }; reg_add() { echo "$*" >> "'"$W"'/regs"; }; '"$2" _ "$W/lib.sh" > "$W/out" 2>&1; }
  fixture; : > "$W/regs"; low 50000000000 apply_settings; A=$(wc -l < "$W/regs"); check "written once" [ "$A" -gt 0 ]
  low 50000000000 apply_settings; check "not again with room" [ "$(wc -l < "$W/regs")" = "$A" ]
  low 1000000 apply_settings; check "nearly full: not trusted" [ ! -e "$M" ]; : > "$W/regs"
  low 50000000000 apply_settings; check "room again: all written again" [ "$(wc -l < "$W/regs")" = "$A" ]; check "and remembered" [ -s "$M" ]
  for f in 1073741823 0; do low $f disk_low_warn; check "$f bytes: warns" grep -q '밖에 없어요' "$W/out"; done
  for f in 1073741824 "" junk; do low "$f" disk_low_warn; check "'$f' bytes: quiet" [ ! -s "$W/out" ]; done
fi

if [ "$WHAT" = all ] || [ "$WHAT" = yank ]; then
  for at in copy verify; do
    echo "== disk pulled out during the $at"
    fixture 120; REF="$(sums "$SILVER_HOME")"
    /bin/bash "$W/silverctl.sh" move-home "$D1" > "$W/out" 2>&1 & P=$!
    for i in $(seq 200); do if [ $at = copy ]; then [ ! -d "$D1/Silver Palace Launcher.moving/prefix" ] || break; else grep -q '옮긴 내용 확인' "$W/out" && break; fi; sleep 0.02; done
    detach "$D1"; wait $P; check "$at: reports failure" [ $? != 0 ]; check "$at: has an error line" grep -q '^오류: ' "$W/out"
    settle; check "$at: internal copy whole" [ "$(sums "$SILVER_HOME")" = "$REF" ]; check "$at: still a real folder" [ ! -L "$SILVER_HOME" ]
    reattach "$W/d1" "$D1"; S move-home "$D1"; check "$at: works after plugging back in" [ $? = 0 ]; healthy "$at: plugged back in"; S move-home --internal
  done
  for at in make restore; do
    echo "== disk pulled out during snapshot $at"
    for d in 0 0.05 0.15 0.3 0.6 1; do
      fixture 5; for i in $(seq 400); do echo "$i" > "$SILVER_HOME/prefix/drive_c/windows/system32/f$i.dll"; done
      S move-home "$D1"; S snapshot make; ID="$(sed -n 's/^snapshot_made=//p' "$W/out")"; REF="$(sums "$SILVER_HOME/")"
      [ $at = make ] || echo changed > "$SILVER_HOME/prefix/drive_c/windows/system32/f1.dll"
      BADREF="$(sums "$SILVER_HOME/")"
      sid="$ID"; [ $at != make ] || sid=""
      /bin/bash "$W/silverctl.sh" snapshot $at ${sid:+"$sid"} > "$W/out" 2>&1 & P=$!
      sleep $d; detach "$D1"; wait $P; R=$?; reattach "$W/d1" "$D1"; S status; S status
      X="$(sums "$SILVER_HOME/")"
      if [ -e "$SILVER_HOME/.snapshot-restoring" ] || [ -n "$(find "$SILVER_HOME/" -name '*.snap-*' -not -path '*/snapshots/*')" ]; then bad "$at after ${d}s (exit $R): unfinished"
      elif [ "$X" = "$REF" ] || [ "$X" = "$BADREF" ]; then ok "$at after ${d}s"; else bad "$at after ${d}s (exit $R): half and half"; diff <(echo "$REF") <(echo "$X") | head -4; fi
      S snapshots; check "$at after ${d}s: every listed one can be used" [ -z "$(grep '^snapshot=' "$W/out" | grep -v '|1$')" ]
      S move-home --internal
    done
  done
  echo "== disk pulled out in the middle of deleting the original"
  mkdir -p "$W/slowrm"
  printf '#!/bin/bash\nfor l; do :; done\ncase "$l" in *_bak|"%s/Silver Palace Launcher"|"%s/Silver Palace Launcher.moving") if [ -d "$l" ]; then /bin/rm -rf "$l/wine"; : > "%s/deleting"; sleep 4; fi ;; esac\nexec /bin/rm "$@"\n' "$D1" "$D1" "$W" > "$W/slowrm/rm"; chmod +x "$W/slowrm/rm"
  # in: plugged back in / never plugged back in, moves on to another disk / another disk with the same name and folder comes back
  for way in out in in-other in-lookalike; do
    fixture 20; rm -f "${W:?}/deleting"; T="$D1"; [ $way = out ] || { S move-home "$D1"; T=--internal; }
    REF="$(sums "$SILVER_HOME/")"
    PATH="$W/slowrm:$PATH" /bin/bash "$W/silverctl.sh" move-home "$T" > "$W/out" 2>&1 & P=$!
    for i in $(seq 600); do [ ! -e "$W/deleting" ] || break; sleep 0.1; done
    check "$way: got to the deleting" [ -e "$W/deleting" ]; detach "$D1"; wait $P
    if [ $way = out ]; then S status; check "$way: says the disk is missing" grep -qx 'home_missing=1' "$W/out"; fi
    case $way in in*)
      check "$way: says the old place is not empty" grep -q '디스크가 빠져서' "$W/out"; S status; S status; sleep 1
      check "$way: remembers what is left to delete" [ -e "$SILVER_HOME.move" ]; check "$way: data whole meanwhile" [ "$(sums "$SILVER_HOME/")" = "$REF" ] ;; esac
    if [ $way = in-other ]; then
      S move-home "$D2"; check "$way: can move somewhere else" [ $? = 0 ]; check "$way: data whole there" [ "$(sums "$SILVER_HOME/")" = "$REF" ]; ext "$D2" || bad "$way: not on the other disk"
      S move-home --internal; reattach "$W/d1" "$D1"; S move-home "$D1"; check "$way: old half deleted folder is no trouble later" [ $? = 0 ]; healthy "$way: moved to the first disk again"; continue
    fi
    if [ $way = in-lookalike ]; then
      reattach "$W/d1" "$D1"; mv "$D1/Silver Palace Launcher.moving" "$D1/kept"; mkdir "$D1/Silver Palace Launcher"; echo mine > "$D1/Silver Palace Launcher/file"
      settle; check "$way: someone else's folder is left alone" grep -qx mine "$D1/Silver Palace Launcher/file"; continue
    fi
    reattach "$W/d1" "$D1"; settle; healthy "$way: whole after plugging back in"
  done
  echo "== disk pulled out after the move"
  fixture 5; S move-home "$D1"; REF="$(sums "$SILVER_HOME/")"; detach "$D1"
  S status; check "status says missing" grep -qx 'home_missing=1' "$W/out"; S play; check "play refused" [ $? != 0 ]; S snapshot make; check "snapshot refused" [ $? != 0 ]
  check "no new folder made" [ -L "$SILVER_HOME" ]; reattach "$W/d1" "$D1"; healthy "back again"
fi
detach "$D1"; detach "$D2"; [ $MAC = 1 ] || for m in "$W"/*.disk; do umount -l "$m" 2>/dev/null; done
case "$W" in */sp-move-test.*) [ $FAIL != 0 ] || rm -rf "${W:?}" ;; esac
echo "passed $PASS, failed $FAIL"
[ $FAIL = 0 ]
