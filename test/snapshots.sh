#!/bin/bash
# Snapshots: making one, putting one back, clearing old ones, the list. The Swift side (core/Snapshots.swift) and the shell side
# have to leave the very same files and give the same answers. Then both are killed at each file command, and get a disk that is
# full from any copy on: what was in use stays, and the next try finishes. Temp folders, no Wine.
#   test/snapshots.sh      CORE_FILE=<silvercore>   STEP=<n> only every n-th state   SHELL_ONLY=1 the shell side alone
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if [ -z "${PART:-}" ]; then   # in five parts at once
  out="$(mktemp -d)"; core="${CORE_FILE:-}"; only="${SHELL_ONLY:-0}"; rc=0
  if [ "$only" = 1 ] || [ -n "$core" ]; then :
  elif command -v swiftc >/dev/null 2>&1; then core="$out/silvercore"; STRICT=1 ./build-core.sh "$core" || { echo "FAIL core/ doesn't build"; exit 1; }
  elif [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1
  else echo "no swiftc here: the shell side alone, CI runs both"; only=1; fi
  for p in 0 1 2 3 4; do PART=$p CORE_FILE="$core" SHELL_ONLY="$only" "$0" > "$out/$p.txt" 2>&1 & eval "p$p=$!"; done
  for p in 0 1 2 3 4; do eval "wait \$p$p" || rc=1; cat "$out/$p.txt"; done
  rm -rf "$out"; [ $rc = 0 ] && echo "all parts passed" || echo "FAILED"; exit $rc
fi
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
[ "$SHELL_ONLY" = 1 ] || cp "$CORE_FILE" "$T/silvercore"
if [ "$SHELL_ONLY" = 1 ]; then SIDES="shell"; else SIDES="shell only swift"; fi
export HOME="$T/user" SILVER_HOME="$T/a home"; mkdir -p "$HOME" "$T/bin"; unset SILVER_CORE SILVER_UI SILVER_OVERRIDE
./test/one-file.sh --lib > "$T/lib.sh"
H="$SILVER_HOME"; C="$H/prefix/drive_c"; S="$H/snapshots"; G="$C/game/SilverPalace/Saved"; PASS=0 FAIL=0
ID=20261220-101010-patch
ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); [ $FAIL -gt 12 ] || printf '  FAIL %s\n' "$@"; }
is() { if [ "$2" = "$3" ]; then ok; else bad "$1: got '$2', want '$3'"; fi; }
# every folder and file with its rights, date (files only) and text. not in it: the note that the shell took over
tree() { perl -MFile::Find -e 'chdir $ARGV[0] or exit; my @o; find({no_chdir => 1, wanted => sub { my $f = $_; my @s = lstat $f; my $m = sprintf "%o", $s[2] & 07777;
  if (-d _) { push @o, "$f/ $m" } else { my $t = ""; if (open(my $h, "<", $f)) { local $/; $t = <$h> // "" } $t =~ s/\n/ | /g; $t = "a pid" if $f =~ m{/pid$}; push @o, "$f $m " . ($s[9] < 1700000000 ? $s[9] : "now") . ": $t" } }}, ".");
  print map { "$_\n" } sort grep { !m{^\./logs(/core-failed\.log.*|/ \d+)$}s } @o' "$H"; }
settled() { tree | grep -av '\.tmp\.'; }
old() { find "$H" -type f -exec touch -t 202001010000 {} +; }   # so that a copy that loses the date is seen
put() { mkdir -p "$1/deep/er" "$1/system32"; echo "$2" > "$1/name"; echo "$2" > "$1/deep/er/file"; echo "$2" > "$1/system32/kernel32.dll"; chmod 640 "$1/deep/er/file"; }   # <folder> <what it is>
snapshot() { # <id> <game> <wine> <arch> <ok>
  put "$S/$1/windows" "from $1"; mkdir -p "$S/$1/reg" "$S/$1/state" "$S/$1/game"; chmod 700 "$S/$1"
  printf 'kind=%s\nwhen=1798000000\ngame=%s\nwine=%s\nengine=dxmt\narch=%s\nok=%s\n' "${1##*-}" "$2" "$3" "$4" "$5" > "$S/$1/meta"
}
# a function of the script in a process of its own, with a clock that stands still
RUN='. "$1"; shift; SELF_DIR="$CORE_DIR"; wine_running() { return 1; }; saved_dir() { echo "$SAVED"; }; free_bytes() { echo 9000000000; }; game_version() { printf 1.2; }
  date() { case "$1" in +%s) echo 1798000500 ;; +%Y%m%d-%H%M%S) echo 20261230-101010 ;; *) command date "$@" ;; esac; }
  "$@"'
run() { local core="$1"; shift; CORE_DIR="$T" SAVED="$G" SILVER_CORE="$core" /bin/bash -c "$RUN" _ "$T/lib.sh" "$@" 2>/dev/null; }

# <Windows folder: w in use, o the one put aside by a try that was cut off, n a half new one> <what the snapshot lacks> <now: s settings, r registry, g game folder>
before_put() {
  rm -rf "$H"; mkdir -p "$C" "$H/cache"; snapshot $ID 1.0 one x86_64 1; local s="$S/$ID" f
  case "$1" in *w*) put "$C/windows" now ;; esac; case "$1" in *o*) put "$C/windows.snap-old" now ;; esac
  case "$1" in *n*) mkdir "$C/windows.snap-new"; echo half > "$C/windows.snap-new/half"; echo half > "$H/prefix/user.reg.snap-new"; echo half > "$H/settings.conf.snap-new" ;; esac
  for f in system.reg user.reg .silver-applied; do echo "old $f" > "$s/reg/$f"; done
  printf 'engine=dxmt\nruntime_flavor=lite\nenv_vars=\355\225\234 \377\nproxy=x' > "$s/state/settings.conf"; echo old > "$s/state/.dx-applied"; echo old > "$s/state/low-spec.saved"
  mkdir -p "$s/game/Config/WindowsClient" "$s/game/LocalCache"; echo old > "$s/game/Config/WindowsClient/GameUserSettings.ini"; echo old > "$s/game/LocalCache/GraphicsQuality.json"
  case "$2" in *S*) rm "$s/state/settings.conf" ;; esac; case "$2" in *R*) rm -rf "$s/reg" ;; esac; case "$2" in *G*) rm -rf "$s/game" ;; esac; case "$2" in *W*) rm -rf "$s/windows" ;; esac
  case "$2" in *E*) : > "$s/state/settings.conf" ;; esac
  case "$3" in *s*) printf 'engine=d3dmetal\nruntime_flavor=arm64\n' > "$H/settings.conf"; echo now > "$H/.rec-fps"; echo now > "$H/.dx-applied" ;; esac
  case "$3" in *r*) for f in system.reg user.reg userdef.reg; do echo now > "$H/prefix/$f"; done; echo x > "$H/prefix/.update-timestamp"; echo x > "$H/prefix/.silver-broken" ;; esac
  case "$3" in *g*) mkdir -p "$G/Config/WindowsClient"; echo now > "$G/Config/WindowsClient/GameUserSettings.ini"; echo now > "$G/Config/WindowsClient/Engine.ini" ;; esac
  old
}
same_everywhere() { # <name> <how to set it up> -- <function and arguments>   what every side says, whether it works, and the files
  local name="$1" setup="$2" core rc; shift 3
  for core in $SIDES; do
    $setup; run $core "$@" > "$T/said"; rc=$?; { echo "failed: $((rc != 0))"; cat "$T/said"; tree; } > "$T/r.$core"
  done
  for core in $SIDES; do
    [ $core != shell ] || continue
    # what can't be done, Swift alone leaves as it is and the shell clears up
    if [ $core = only ] && [ "$(head -n 1 "$T/r.only")" = "failed: 1" ] && [ "$(head -n 1 "$T/r.shell")" = "failed: 1" ]; then ok; continue; fi
    if cmp -s "$T/r.shell" "$T/r.$core"; then ok; else bad "$name: $core differs" "$(diff "$T/r.shell" "$T/r.$core" | head -6)"; fi
  done
}

before_make() { # <w a Windows folder, a arm64 one, b broken registry> <what there is: s settings, r registry, g game> <x: another one of this second>
  rm -rf "$H"; mkdir -p "$C" "$H/wine"; echo sp17 > "$H/wine/.silver-runtime"; echo d3dmetal > "$H/wine/.silver-engine"
  case "$1" in *w*|*a*|*b*) put "$C/windows" now ;; esac
  case "$1" in *a*) { head -c 60 /dev/zero; printf '\100\0\0\0PE\0\0\144\252'; } > "$C/windows/system32/kernel32.dll" ;; esac
  case "$2" in *r*) for f in system.reg user.reg userdef.reg; do printf 'WINE REGISTRY Version 2\n%s\n' $f > "$H/prefix/$f"; done ;; esac
  case "$1" in *b*) : > "$H/prefix/user.reg" ;; esac
  case "$2" in *s*) printf 'engine=dxmt\n' > "$H/settings.conf"; echo x > "$H/.engine-auto"; chmod 600 "$H/.engine-auto"; echo x > "$H/.not-ours" ;; esac
  case "$2" in *g*) mkdir -p "$G/Config/WindowsClient" "$G/LocalCache"; echo x > "$G/Config/WindowsClient/Engine.ini"; echo x > "$G/LocalCache/GraphicsQuality.json"; echo x > "$G/LocalCache/other" ;; esac
  case "${3:-}" in x) mkdir -p "$S/20261230-101010-manual" ;; esac
  old
}
many() { # <round>  made up snapshots, the same ones every time
  rm -rf "$H"; mkdir -p "$S" "$H/wine"; [ $(($1 % 3)) != 0 ] || echo arch=arm64 > "$H/wine/.silver-wine"
  perl -e 'srand($ARGV[0]); for my $i (1 .. int(rand(14))) { printf "202612%02d-%06d-%s %s %s %s %s\n", 1 + rand(28), rand(240000), (qw(patch patch patch wine undo manual))[rand 6], (qw(1.0 1.1 1.2 1.3))[rand 4], (qw(sp16 sp17))[rand 2], (qw(x86_64 x86_64 arm64))[rand 3], (1, 1, 1, 0)[rand 4] }' "$1" |
    while read -r id g w a o; do snapshot $id $g $w $a $o; done
  mkdir -p "$S/.part-dead" "$S/.part-live" "$S/.part-odd" "$S/.part-none/x" "$S/.drop-x/y" "$S/20261201-000000-half" "$S/other"; echo x > "$S/.part-file"
  echo 99999999 > "$S/.part-dead/pid"; printf '%s' $$ > "$S/.part-live/pid"; printf '0x1\n1 1\n99999999999999999999\n' > "$S/.part-odd/pid"
  printf 'when=12x\nkind=a\nkind=b\ngame=\nok=1\narch=x86_64\nnonsense\n=\nwine=\377' > "$S/other/meta"; mkdir "$S/9-odd"; cp "$S/other/meta" "$S/9-odd/meta"
}

if [ "$PART" -le 1 ]; then
echo "== putting one back"
n=0
for win in w - wo o wn on won; do for lacks in - S R G W E SRG; do for now in srg - s rg sr; do
  n=$((n + 1)); [ $((n % (2 * ${STEP:-1}))) = "$PART" ] || continue
  same_everywhere "back: $win, lacks $lacks, now $now" "before_put $win $lacks $now" -- snap_put $ID
done; done; done
echo "  $n mixes"
for core in $SIDES; do
  [ "$PART" = 0 ] || break
  before_put w - srg; run $core snap_put $ID; is "$core: it works" $? 0
  is "$core: the Windows folder" "$(cat "$C/windows/deep/er/file")" "from $ID"
  is "$core: nothing left beside it" "$(ls -A "$C" | tr '\n' ' ')" "game windows "
  is "$core: the registry" "$(cat "$H/prefix/system.reg" "$H/prefix/user.reg"; ls "$H/prefix/userdef.reg" 2>/dev/null)" "old system.reg"$'\n'"old user.reg"
  is "$core: settings, with the kind of Wine from now" "$(LC_ALL=C tr '\n\377' ' ?' < "$H/settings.conf")" "engine=dxmt env_vars=한 ? proxy=x runtime_flavor=arm64 "
  is "$core: a note that wasn't there then is gone" "$(ls -A "$H" | grep -c rec-fps)" 0
  is "$core: the game's settings, and one it didn't have stays" "$(cat "$G/Config/WindowsClient/GameUserSettings.ini" "$G/Config/WindowsClient/Engine.ini" | tr '\n' ' ')" "old now "
done

fi

if [ "$PART" = 2 ]; then
echo "== making one"
for win in w - a b; do for has in srg - s g; do for kind in manual undo patch; do
  same_everywhere "make: $win $has $kind" "before_make $win $has" -- snap_make $kind
done; done; done
for core in $SIDES; do
  before_make w srg; is "$core: says which" "$(run $core snap_make wine)" 20261230-101010-wine; s="$S/20261230-101010-wine"
  is "$core: only we can read it" "$(perl -e 'printf "%o", (stat $ARGV[0])[2] & 07777' "$s")" 700
  is "$core: what it says about itself" "$(tr '\n' ' ' < "$s/meta")" "kind=wine when=1798000500 game=1.2 wine=sp17 engine=d3dmetal arch=x86_64 ok=1 "
  is "$core: what is in it" "$(cd "$s" && find reg state game -type f | LC_ALL=C sort | tr '\n' ' ')" "game/Config/WindowsClient/Engine.ini game/LocalCache/GraphicsQuality.json reg/system.reg reg/user.reg reg/userdef.reg state/.engine-auto state/settings.conf "
done

echo "== the list and clearing old ones"
KEEP=$ID; TOP=
for round in $(seq 1 ${ROUNDS:-40}); do
  same_everywhere "list $round" "many $round" -- cmd_snapshots
  KEEP="$(many $round; ls "$S" | head -n $((round % 5 + 1)) | tail -n 1)"; if [ $((round % 4)) = 0 ]; then TOP=1; else TOP=; fi
  same_everywhere "clear $round" "many $round" -- snap_prune "$KEEP" $TOP
done
for core in $SIDES; do
  rm -rf "$H"; mkdir -p "$S"
  for id in 01-1.0 02-1.0 03-1.1 04-1.1 05-1.2 06-1.3 07-1.3 08-1.3 09-1.3; do snapshot 202612${id%-*}-000000-patch ${id#*-} sp17 x86_64 1; done
  for d in 1 2 3 4; do for k in wine undo manual; do snapshot 2026111$d-000000-$k 1.0 sp17 x86_64 1; done; done
  run $core snap_prune
  is "$core: what stays" "$(ls "$S" | sed 's/^2026//; s/-000000//' | tr '\n' ' ')" "1111-manual 1112-manual 1113-manual 1113-undo 1113-wine 1114-manual 1114-undo 1114-wine 1202-patch 1204-patch 1205-patch 1207-patch 1208-patch 1209-patch "
done

echo "== a disk that is full from the n-th copy on"
printf '#!/bin/bash\nn=$(($(cat "%s") + 1)); echo $n > "%s"; if [ $n -ge "$(cat "%s")" ]; then for a in "$@"; do from="$to"; to="$a"; done; if [ -d "$from" ]; then mkdir "$to" && echo half > "$to/half"; else echo half > "$to"; fi 2>/dev/null; exit 1; fi\nexec %s "$@"\n' "$T/n" "$T/n" "$T/at" "$(command -v cp)" > "$T/bin/cp"; chmod +x "$T/bin/cp"
for core in $SIDES; do for win in w o won; do
  before_put $win - srg; run $core snap_put $ID; settled > "$T/a"; fails=0
  for ((k = 1; k < 60; k++)); do
    before_put $win - srg; echo 0 > "$T/n"; echo $k > "$T/at"
    if PATH="$T/bin:$PATH" run $core snap_put $ID; then break; fi
    fails=$((fails + 1)); w="$(cat "$C/windows/name" 2>/dev/null)"
    case "$w" in now|"from $ID") ok ;; *) bad "$core, $win: no Windows folder after a full disk at copy $k" ;; esac
    [ "$w" != now ] || is "$core, $win: full at copy $k, the registry goes with the old folder" "$(cat "$H/prefix/system.reg")" now
    run $core snap_put $ID; settled > "$T/b"
    if cmp -s "$T/a" "$T/b"; then ok; else bad "$core, $win: full at copy $k, then again" "$(diff "$T/a" "$T/b" | head -6)"; fi
  done
  [ $fails -ge 8 ] && ok || bad "$core: only $fails full disks happened"
done; done
for core in $SIDES; do
  before_make w srg; echo 0 > "$T/n"; echo 4 > "$T/at"; tree > "$T/a"
  if PATH="$T/bin:$PATH" run $core snap_make patch >/dev/null; then bad "$core: made one on a full disk"; else ok; fi
  if [ $core = only ]; then run $core snap_prune; fi   # the shell clears its half one at once
  is "$core: a full disk while making one leaves nothing" "$(ls -A "$S" | grep -v part- | tr '\n' ' ')" ""
done

fi

echo "== killed at each file command, then again"
rm -f "$T/bin/cp"; kills=0
for c in mv rm cp; do printf '#!/bin/bash\nn=$(($(cat "%s") + 1)); echo $n > "%s"; [ $n != "$(cat "%s")" ] || { kill -9 $PPID; exit 1; }\nexec %s "$@"\n' "$T/n" "$T/n" "$T/at" "$(command -v $c)" > "$T/bin/$c"; chmod +x "$T/bin/$c"; done
ABOUT=$'kind=patch\nwhen=1\ngame=1.0\nwine=x\nengine=x\narch=x86_64\nok=1'
before_finish() { before_make w srg; mkdir -p "$S/.part-$ID"; echo $$ > "$S/.part-$ID/pid"; }
before_clear() { many 7; echo 99999999 > "$S/.part-live/pid"; }
jobs=("before_put w - srg|snap_put $ID" "before_put w S -|snap_put $ID" "before_put on - srg|snap_put $ID" "before_finish|snap_finish $ID about" "before_clear|snap_prune")
again() { # <shell|only|swift> <function> [arguments]
  local core="$1"; shift; if [ "${3:-}" = about ]; then run "$core" "$1" "$2" "$ABOUT"; else run "$core" "$@"; fi; }
if [ "$PART" = 3 ]; then
for j in "${jobs[@]}"; do
  ${j%%|*}; again shell ${j#*|}; settled > "$T/a"
  for ((k = 1; k < 200; k++)); do
    ${j%%|*}; echo 0 > "$T/n"; echo $k > "$T/at"
    ( PATH="$T/bin:$PATH" again shell ${j#*|} ) >/dev/null 2>&1; [ "$(cat "$T/n")" -ge $k ] || break
    kills=$((kills + 1)); again shell ${j#*|}; settled > "$T/b"
    if cmp -s "$T/a" "$T/b"; then ok; else bad "shell, '$j' killed at $k" "$(diff "$T/a" "$T/b" | head -6)"; fi
  done
done
echo "  the shell side: $kills kills"; [ $kills -ge 60 ] && ok || bad "only $kills kills happened"
fi
if [ "$PART" = 4 ] && [ "$SHELL_ONLY" != 1 ] && command -v strace >/dev/null 2>&1; then
  mv "$T/silvercore" "$T/core"; kills=0; calls=rename,renameat,renameat2,unlink,unlinkat,rmdir,mkdir,chmod,fchmodat
  printf '#!/bin/bash\nif [ -f "%s" ]; then exec "%s" "$@"; fi\nstrace -qq -o /dev/null -e trace=%s -e inject=%s:signal=KILL:when=$(cat "%s") "%s" "$@"; rc=$?; echo $rc > "%s"; exit $rc\n' "$T/calm" "$T/core" $calls $calls "$T/at" "$T/core" "$T/rc" > "$T/silvercore"; chmod +x "$T/silvercore"
  for j in "${jobs[@]}"; do
    ${j%%|*}; again shell ${j#*|}; settled > "$T/a"
    for how in "only only" "swift"; do   # Swift again the next time, and the shell in the same go
      for ((k = 1; k < 400; k += 1 + k / 25)); do
        ${j%%|*}; echo $k > "$T/at"; echo none > "$T/rc"; rm -f "$T/calm"; again ${how%% *} ${j#*|} >/dev/null
        [ "$(cat "$T/rc")" != 0 ] || break
        kills=$((kills + 1)); touch "$T/calm"; [ "$how" = swift ] || again only ${j#*|}
        settled > "$T/b"
        if cmp -s "$T/a" "$T/b"; then ok; else bad "Swift ($how), '$j' killed at $k" "$(diff "$T/a" "$T/b" | head -6)"; fi
      done
    done
  done
  echo "  the Swift side: $kills kills"; [ $kills -ge 60 ] && ok || bad "only $kills kills happened"
fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
