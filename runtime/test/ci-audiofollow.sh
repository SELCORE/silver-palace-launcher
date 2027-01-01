#!/bin/bash
# ci-audiofollow.sh <wine> <its winecoreaudio.so> <old .so> <new .so>
# Changes the default output device while sp-audiofollow.exe plays and looks at which device runs then.
# The old driver must fail (it can't tell the latency once the first device is gone) and the new one pass.
# Only for .github/workflows/wine-mac.yml (see ci-audiodev.c).
set -u
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "GitHub runners only" >&2; exit 2; }
wine=$1; so=$2; old=$3; new=$4; bad=0
a=BlackHole16ch_UID; b=BlackHole2ch_UID; pods="$b pods"  # pods is made of b, so both run
dev() { ./ci-audiodev "$@"; }

# expect <what> <uid> <seconds>: only that device plays, after that time at the latest (a busy runner is slow)
expect() {
  local on left=$(($3 * 2)); on="$(dev running | tr -d '\n')"
  while [ "$on" != " $2" ] && [ $left -gt 0 ]; do sleep 0.5; left=$((left - 1)); on="$(dev running | tr -d '\n')"; done
  if [ "$on" = " $2" ]; then echo "    ok   $1: plays on$on"; else echo "    BAD  $1: plays on${on:- nothing}, not on $2"; fails=$((fails + 1)); fi
}

# the half seconds without all of their sound, and any error
summary() { grep -vE 'played +(4[5-9]|5[0-4])[0-9] ms' play.txt | sed 's/^/      /'; }

run() { # <name> <.so> <fails expected: yes|no>
  local fails=0 p
  echo "== $1"
  cp "$2" "$so"
  dev remove pods 2>/dev/null; dev default $a; dev volume $a 0.5; dev volume $b 0.5
  "$wine" sp-audiofollow.exe 36 0.8 > play.txt 2> play.err & p=$!
  expect "start" "$a" 12
  dev make pods $b; dev default pods; sleep 1; expect "headphones connected" "$pods" 6
  dev remove pods; sleep 1; expect "headphones gone" "$a" 6
  dev default $b; sleep 1; expect "other device chosen" "$b" 6
  wait $p || { echo "    BAD  the program ended with code $?"; fails=$((fails + 1)); }
  summary; grep -a silver-audio play.err | head -5
  echo "    volume of the devices after the program set its own to 0.8: $(dev volume $a) $(dev volume $b) (were 0.50)"
  dev make pods $b; dev default pods
  "$wine" sp-audiofollow.exe 30 > play.txt 2> play.err & p=$!
  expect "start with headphones" "$pods" 12
  dev default $a; dev remove pods; sleep 1; expect "headphones gone" "$a" 6
  dev make pods $b; dev default pods; sleep 1; expect "headphones back" "$pods" 6
  wait $p || { echo "    BAD  the program ended with code $?"; fails=$((fails + 1)); }
  summary
  case "$3/$fails" in yes/0) echo "BAD: this one should fail"; bad=1 ;; no/0) ;; no/*) bad=1 ;; esac
}

run "old driver" "$old" yes
run "new driver" "$new" no
for i in 2 3 4 5; do run "new driver, round $i" "$new" no; done  # the moment of a change is short, one round can miss it
"${wine}server" -k
exit $bad
