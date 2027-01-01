#!/bin/bash
# Every small file the launcher keeps can come back damaged: cut by a power loss, empty after a full disk, edited by hand, from a
# newer version. One at a time, each is filled with rubbish, and everything the app asks for by itself has to answer: no error,
# no bash complaint, nothing in the file is run. Temp folder, no Wine, no game, no network. About a minute.
#   test/broken-files.sh           CTL=<other silverctl.sh>   CORE_FILE=<silvercore>   ONLY=<part of a file's name>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if [ "$(id -u)" = 0 ]; then   # root may read everything, so be somebody else
  command -v setpriv >/dev/null || { echo "FAIL run it as a normal user"; exit 1; }
  exec setpriv --reuid=65534 --regid=65534 --clear-groups env HOME=/tmp TMPDIR=/tmp CTL="${CTL:-}" CORE_FILE="${CORE_FILE:-}" ONLY="${ONLY:-}" /bin/bash "$PWD/test/broken-files.sh"
fi
CTL="${CTL:-$PWD/silverctl.sh}"; T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'chmod -R u+rwx "$T"; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/tmp"; export T PATH="$T/bin:$PATH" TMPDIR="$T/tmp"; unset SILVER_HOME SILVER_UI
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\n[ "$1" = -j ] && exec /usr/bin/date -d "today 00:00" +%%s; exec /usr/bin/date "$@"\n' > "$T/bin/date"
  printf '#!/bin/bash\nfor f; do :; done; echo zip > "$f"\n' > "$T/bin/ditto"
  printf '#!/bin/bash\necho 27.0.1\n' > "$T/bin/sw_vers"
fi
for f in curl open osascript nohup; do printf '#!/bin/bash\nexit 1\n' > "$T/bin/$f"; done; chmod +x "$T/bin/"*   # nohup: nothing stays behind
if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"; cp "$CTL" "$T/"; cp -R "$(dirname "$CTL")/silverctl" "$T/"; CTL="$T/silverctl.sh"; export SILVER_CORE=only; else export SILVER_CORE=shell; fi
export CTL
ASK="status download-status settings playtime compare snapshots config-backups home-info update-result diagnose logs-prune"
export ASK

# the files, from the script itself: a new one is in here without anybody thinking of it
LIST="$(grep -hoE '^[A-Z_0-9]+="\$(APP_HOME|PLAY_DIR|CACHE_DIR|LOG_DIR)/[^"$]+"' silverctl/*.sh | sed -E 's/^[A-Z_0-9]+="\$//; s/"$//; s#^APP_HOME/##; s#^PLAY_DIR#playtime#; s#^CACHE_DIR#cache#; s#^LOG_DIR#logs#' | sort -u |
  grep -vxE 'accounts|backups|cache|logs|playtime|prefix|runtimes|engines|snapshots|wine|wine-previous|shader-backups|prefix-before-arm64|\.runtime-old|\.game-old|\.game-import|cache/installer|cache/kosmickrisp|logs/incidents|\.snapshot-restoring|\.runtime-swap')
exes.conf
wine/.silver-runtime
wine/.silver-engine
wine/.silver-wine
wine-previous/.silver-runtime
engines/d3dmetal/VERSION
snapshots/20261220-101010-auto/meta
prefix/drive_c/Games/SilverPalaceLauncherGlobal/Silver Palace/SilverPalace/Saved/Version/Version.txt"

home() { # <folder>  like after a normal install and a few games
  local H="$1" L G now; now="$(date +%s)"; L="$H/prefix/drive_c/Games/SilverPalaceLauncherGlobal"; G="$L/Silver Palace"
  mkdir -p "$H/wine/bin" "$H/wine-previous/bin" "$H/cache/installer" "$H/logs/incidents" "$H/playtime" "$H/engines/d3dmetal" "$G/SilverPalace/Saved/Version" "$H/prefix/drive_c/windows/system32" "$H/snapshots/20261220-101010-auto"
  echo silver-wine-test-sp2 > "$H/wine/.silver-runtime"; echo d3dmetal > "$H/wine/.silver-engine"; echo ace=builtin > "$H/wine/.silver-wine"; echo 4.0 > "$H/engines/d3dmetal/VERSION"
  printf '#!/bin/bash\nexit 0\n' > "$H/wine/bin/wine"; chmod +x "$H/wine/bin/wine"; cp "$H/wine/bin/wine" "$H/wine/bin/wineserver"; cp "$H/wine/bin/wine" "$H/wine-previous/bin/wine"; echo silver-wine-test-sp1 > "$H/wine-previous/.silver-runtime"
  printf 'WINE REGISTRY Version 2\n' > "$H/prefix/system.reg"; cp "$H/prefix/system.reg" "$H/prefix/user.reg"; echo x > "$H/prefix/drive_c/windows/system32/kernel32.dll"
  echo x > "$G/SilverPalaceClient.exe"; echo x > "$L/Launcher.exe"; echo 1.0.1.13 > "$G/SilverPalace/Saved/Version/Version.txt"
  printf 'game=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$L/Launcher.exe" > "$H/exes.conf"; echo engine=d3dmetal > "$H/settings.conf"
  echo "$((now - 9000)) $((now - 7200))" > "$H/playtime/sessions.log"
  printf 'kind=auto\nwhen=%s\ngame=1.0.1.0\nwine=silver-wine-test-sp1\narch=x86_64\nok=1\n' "$((now - 9999))" > "$H/snapshots/20261220-101010-auto/meta"
}
rubbish() { # <kind> <file>
  case "$1" in
    empty) : > "$2" ;;
    words) printf 'x y z = | : -\n\n?\n' > "$2" ;;
    huge) printf '99999999999999999999 99999999999999999999 99999999999999999999 99999999999999999999 99999999999999999999\n' > "$2" ;;
    octal) printf '08 09 08 09 08 09 08 09\n' > "$2" ;;
    minus) printf -- '-5 -1 -1 -1 -1 -1 -1\n' > "$2" ;;
    run) printf 'a[$(touch %s/ran)] a[$(touch %s/ran)] a[$(touch %s/ran)] a[$(touch %s/ran)]\n' "$T" "$T" "$T" "$T" > "$2" ;;
    bytes) printf '\377\376\000\001\200 \377\n\000\000' > "$2" ;;
    windows) printf '%s 1 2 3\r\n' "$(date +%s)" > "$2" ;;
    future) printf '%s 1 1 1 1 1 1\n' "$(( $(date +%s) + 9999999 ))" > "$2" ;;
    folder) mkdir "$2" ;;
    nowhere) ln -s "$T/not there" "$2" ;;
    locked) echo "1 2 3" > "$2"; chmod 000 "$2" ;;
  esac
}
one() { # <number> <file>  prints a line for every command that goes wrong
  local d="$T/$1" f="$2" k c rc H bad; H="$d/home"; mkdir -p "$d/user"
  for k in empty words huge octal minus run bytes windows future folder nowhere locked; do
    chmod -R u+rwx "$H" 2>/dev/null; rm -rf "$H"; home "$H"; mkdir -p "$(dirname "$H/$f")"; rm -rf "${H:?}/$f"; rubbish $k "$H/$f"
    for c in $ASK $(case $k in (bytes|locked) echo report ;; esac); do   # the report takes longest, so only the two that ever broke it
      HOME="$d/user" SILVER_HOME="$H" timeout 25 /bin/bash "$CTL" "$c" > "$d/out" 2> "$d/err"; rc=$?
      bad="$(LC_ALL=C grep -av 'ignored null byte' "$d/err" | LC_ALL=C grep -m1 -aE 'line [0-9]+: |^오류|failed_at=|^awk|^sed|^grep|^cat|^date|^find|^mv|^rm|^tr|^sort|^head|^cut' | LC_ALL=C cut -c1-230)"
      if [ -e "$T/ran" ]; then bad="RAN WHAT WAS IN THE FILE"; rm -f "$T/ran"; fi
      if [ "$c" = report ] && ! grep -q '^report_zip=' "$d/out"; then bad="no whole report${bad:+, $bad}"; fi
      [ $rc = 0 ] && [ -z "$bad" ] || echo "$f | $k | $c | rc=$rc | $bad"
    done
  done
}
# Nothing can be written (full disk), and something is missing at that moment: the app still has to get its answers
full() { # <number> <what is missing>
  local d="$T/$1" c rc H L bad; H="$d/home"; L="$H/prefix/drive_c/Games/SilverPalaceLauncherGlobal"; mkdir -p "$d/user"; home "$H"; rm -f "$H/.exes-rescan"
  case "$2" in
    game) rm "$L/Silver Palace/SilverPalaceClient.exe" ;;
    "game, never there") rm -r "$L/Silver Palace"; printf 'game=\nlauncher=%s\n' "$L/Launcher.exe" > "$H/exes.conf" ;;
    "official launcher") rm "$L/Launcher.exe" ;;
    "list of programs") rm "$H/exes.conf" ;;
    "windows folder") rm -rf "$H/prefix" ;;
    wine) rm -rf "$H/wine" ;;
    everything) rm -rf "$H"; mkdir "$H" ;;
    "end of a game") echo "$(($(date +%s) - 3000)) $(($(date +%s) - 2000))" > "$H/playtime/open"; echo 999999 > "$H/playtime/watch.pid"; : > "$H/playtime/gamewin" ;;
  esac
  find "$H" \( -type f -exec chmod a-w {} + \) -o -type d -exec chmod a-w {} +
  for c in $ASK; do
    HOME="$d/user" SILVER_HOME="$H" timeout 25 /bin/bash "$CTL" "$c" > "$d/out" 2> "$d/err"; rc=$?
    bad="$(grep -m1 -aE 'line [0-9]+: |^오류|failed_at=' "$d/err" "$d/out" | cut -d: -f2- | LC_ALL=C cut -c1-230)"
    [ $rc = 0 ] && [ -z "$bad" ] || echo "no room, missing: $2 | $c | rc=$rc | $bad"
  done
  chmod -R u+rwx "$H"
}
mkdir -p "$T/r"; n=0
if [ -z "${ONLY:-}" ] || [ "$ONLY" = room ]; then
  for f in nothing game "game, never there" "official launcher" "list of programs" "windows folder" wine everything "end of a game"; do n=$((n + 1)); ( mkdir -p "$T/$n"; full $n "$f" > "$T/r/$n"; rm -rf "${T:?}/$n" ) & done; wait
fi
while IFS= read -r f; do
  case "$f" in *"${ONLY:-}"*) ;; *) continue ;; esac
  n=$((n + 1)); ( mkdir -p "$T/$n"; one $n "$f" > "$T/r/$n"; rm -rf "${T:?}/$n" ) &
  [ $((n % 12)) != 0 ] || wait
done <<< "$LIST"
wait
cat "$T/r/"* | sort > "$T/all"; bad="$(wc -l < "$T/all" | tr -d ' ')"
cat "$T/all"
echo "$n files or things missing, 12 kinds of rubbish, $(wc -w <<< "$ASK report" | tr -d ' ') commands: $bad went wrong"; [ "$bad" = 0 ]
