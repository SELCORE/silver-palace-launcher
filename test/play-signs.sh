#!/bin/bash
# During a game the app doesn't run `silverctl status` every few seconds, it looks at the files the watcher leaves (app/PlaySigns.swift)
# and asks only when one is different. So every file the status is made of has to be in the app's list, or the app hears of it
# half a minute late. Then the Swift side itself with a small test program. The first part runs anywhere, the second needs swiftc.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
bad=0
list="$(sed -n '/static let files = \[/,/\]/p' app/PlaySigns.swift | grep -oE '"[^"]+"' | tr -d '"')"
[ "$(wc -w <<< "$list")" -gt 10 ] || { echo "FAIL can't read the list in app/PlaySigns.swift"; exit 1; }
paths="$(grep -hoE '^[A-Z_0-9]+="\$PLAY_DIR/[^"]+"' silverctl/*.sh)"
# these change all the time, or only when a game is over. live is read by the app itself
skip=" open live sessions.log fps-history "
n=0
for v in $(sed -n '/^status_lines()/,/^}/p' silverctl/status.sh | grep -oE '\$[A-Z_0-9]+' | tr -d '$' | sort -u) WATCH_PID GAME_PID_FILE WARM_RUN GM_FORCED; do
  f="$(sed -n "s#^$v=\"\$PLAY_DIR/\(.*\)\"#\1#p" <<< "$paths")"; [ -n "$f" ] || continue
  n=$((n + 1)); case "$skip" in *" $f "*) continue ;; esac
  grep -qxF "$f" <<< "$list" || { echo "FAIL status reads playtime/$f, the app doesn't look at it (app/PlaySigns.swift)"; bad=1; }
done
for f in $list; do grep -qF "\$PLAY_DIR/$f\"" <<< "$paths" || { echo "FAIL app/PlaySigns.swift looks at playtime/$f, silverctl has no such file"; bad=1; }; done
[ $n -gt 12 ] || { echo "FAIL only $n files found in status_lines"; bad=1; }
[ $bad = 1 ] || echo "ok   the app looks at every file the status is made of ($n)"
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here for the rest, the mac job runs it"; exit $bad
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/play-signs" app/PlaySigns.swift test/play-signs.swift && "$T/play-signs" "$T/play" || bad=1
exit $bad
