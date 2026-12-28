#!/bin/bash
# ci-audiofollow.sh <wine> <its winecoreaudio.so> <old .so> <new .so>
# Changes the default output device while sp-audiofollow.exe plays and looks at which device runs then.
# The old driver must fail and the new one pass. Only for .github/workflows/wine-audio.yml (see ci-audiodev.c).
set -u
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "GitHub runners only" >&2; exit 2; }
wine=$1; so=$2; old=$3; new=$4; bad=0
a=BlackHole16ch_UID; b=BlackHole2ch_UID; pods="$b pods"  # pods is made of b, so both run
dev() { ./ci-audiodev "$@"; }

# expect <what> <uid>: only that device plays
expect() {
  local on; on="$(dev running | tr -d '\n')"
  if [ "$on" = " $2" ]; then echo "    ok   $1: plays on$on"; else echo "    BAD  $1: plays on${on:- nothing}, not on $2"; fails=$((fails + 1)); fi
}

run() { # <name> <.so> <follow 0|1> <fails expected: yes|no>
  local fails=0 p
  echo "== $1"
  cp "$2" "$so"
  dev remove pods 2>/dev/null; dev default $a; dev volume $a 0.5; dev volume $b 0.5
  WINE_SILVER_AUDIO_FOLLOW=$3 "$wine" sp-audiofollow.exe 14 0.8 > play.txt 2> play.err & p=$!
  sleep 4; expect "start" "$a"
  dev make pods $b; dev default pods; sleep 2; expect "headphones connected" "$pods"
  dev remove pods; sleep 2; expect "headphones gone" "$a"
  dev default $b; sleep 2; expect "other device chosen" "$b"
  wait $p || { echo "    BAD  the program ended with code $?"; fails=$((fails + 1)); }
  sed 's/^/      /' play.txt; grep -a silver-audio play.err | head -5
  echo "    volume of the devices after the program set its own to 0.8: $(dev volume $a) $(dev volume $b) (were 0.50)"
  dev make pods $b; dev default pods
  WINE_SILVER_AUDIO_FOLLOW=$3 "$wine" sp-audiofollow.exe 12 > play.txt 2> play.err & p=$!
  sleep 4; expect "start with headphones" "$pods"
  dev default $a; dev remove pods; sleep 2; expect "headphones gone" "$a"
  dev make pods $b; dev default pods; sleep 2; expect "headphones back" "$pods"
  wait $p || { echo "    BAD  the program ended with code $?"; fails=$((fails + 1)); }
  sed 's/^/      /' play.txt
  case "$4/$fails" in yes/0) echo "BAD: this one should fail"; bad=1 ;; no/0) ;; no/*) bad=1 ;; esac
}

run "old driver" "$old" 1 yes
run "new driver, switched off" "$new" 0 yes
run "new driver" "$new" 1 no
run "new driver again" "$new" 1 no
"${wine}server" -k
exit $bad
