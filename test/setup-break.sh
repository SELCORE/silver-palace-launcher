#!/bin/bash
# Breaks the first setup (making the Windows environment) on purpose, with a fake Wine. #17
#   test/setup-break.sh            CTL=<other silverctl.sh> to run it against another version
# Everything lives in a temp folder. The fake Wine acts like the real one did on a Mac: it writes system.reg when the
# server is stopped, and once that file is there it never makes the windows folder again.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"
T="$(cd "$(mktemp -d)" && pwd -P)"
case "$T" in /private/var/folders/*|/private/tmp/*|/tmp/*) ;; *) echo "temp folder in an unexpected place: $T"; exit 1 ;; esac
export HOME="$T/user" SILVER_HOME="$T/home with space" PATH="$T/bin:$PATH"
unset WINEPREFIX WINEDEBUG SILVER_UI
trap 'pkill -f "$T/" 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$HOME"
if [ "$(uname)" != Darwin ]; then   # just enough macOS to try it on Linux
  ./test/one-file.sh "$CTL" | sed 's|^rosetta_ok() .*|rosetta_ok() { true; }|' > "$T/ctl.sh"; CTL="$T/ctl.sh"
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\n[ "$1" = -r ] && { shift; exec tac "$@"; }; exec /usr/bin/tail "$@"\n' > "$T/bin/tail"
  printf '#!/bin/bash\n[ "${1:-}" = -m ] && echo arm64 || echo Darwin\n' > "$T/bin/uname"
  printf '#!/bin/bash\necho 27.0\n' > "$T/bin/sw_vers"
  printf '#!/bin/bash\necho 1\n' > "$T/bin/sysctl"
  chmod +x "$T/bin/"*
fi
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
has() { if grep -q -- "$2" "$3" 2>/dev/null; then ok "$1" yes yes; else ok "$1" no yes; fi; }

W="$SILVER_HOME/wine"; P="$SILVER_HOME/prefix"; S32="$P/drive_c/windows/system32"; H="$SILVER_HOME/logs/setup-history.txt"
fresh() {
  pkill -f "$W/bin/wineserver" 2>/dev/null; rm -rf "$SILVER_HOME"; mkdir -p "$W/bin"
  echo dxmt > "$W/.silver-engine"; echo fake > "$W/.silver-runtime"; echo test > "$W/.silver-custom"
  rm -f "$T/fail" "$T/slow"
  cat > "$W/bin/wineserver" <<'X'
#!/bin/bash
f="$WINEPREFIX/.server"
case "${1:-}" in
  -k) p="$(cat "$f" 2>/dev/null)"; rm -f "$f"; [ -z "$p" ] || kill -9 "$p" 2>/dev/null; [ -d "$WINEPREFIX" ] && echo 'WINE REGISTRY Version 2' > "$WINEPREFIX/system.reg"; exit 0 ;;
  -w) while [ -f "$f" ] && kill -0 "$(cat "$f")" 2>/dev/null; do sleep 0.1; done ;;
  run) sleep 60 ;;
esac
X
  cat > "$W/bin/wine" <<X
#!/bin/bash
T="$T"
X
  cat >> "$W/bin/wine" <<'X'
s="$WINEPREFIX/drive_c/windows/system32"
[ "$1" = --version ] && { echo wine-fake; exit; }
if [ "$1" = wineboot ] && [ ! -f "$WINEPREFIX/system.reg" ]; then
  mkdir -p "$s"; "$(dirname "$0")/wineserver" run & p=$!; echo $p > "$WINEPREFIX/.server"
  echo "0024:trace:wineboot:wmain starting" >&2
  n=2; [ -f "$T/slow" ] && n=30
  # kernel32.dll lands early, the rest much later
  for i in $(seq $((n * 10))); do kill -0 $p 2>/dev/null || { echo "wine client error: server gone" >&2; exit 0; }; [ $i = 10 ] && echo dll > "$s/kernel32.dll"; sleep 0.1; done
  [ -f "$T/fail" ] && { rm -f "$s/kernel32.dll"; echo "err:setupapi:do_file_copyW out of space" >&2; }
  for i in $(seq 50); do echo x > "$s/f$i.dll"; done
  echo 'WINE REGISTRY Version 2' > "$WINEPREFIX/system.reg"; kill $p; rm -f "$WINEPREFIX/.server"
  echo "0024:trace:wineboot:wmain Operation done" >&2
  [ ! -f "$T/fail" ]; exit
fi
[ -s "$s/kernel32.dll" ] || { echo "wine: could not load kernel32.dll, status c0000135" >&2; exit 53; }
exit 0
X
  chmod +x "$W/bin/"*
}
ctl() { /bin/bash "$CTL" "$@" 2>&1; }
prefix() { ctl status | sed -n 's/^prefix=//p'; }
files() { ls "$S32" 2>/dev/null | grep -c '^f'; }
begin() { ctl setup > "$T/out" & J=$!; for _ in $(seq 100); do [ -d "$S32" ] && break; sleep 0.1; done; }

echo "== normal"
fresh; ctl setup > "$T/out"; ok "setup works" $? 0; ok "environment is ready" "$(prefix)" 있음; ok "all files" "$(files)" 50
has "history says it was made" "made: wineboot exit 0" "$H"

for at in 0.3 1.5; do
  echo "== other commands while it is being made ($at s in)"
  for c in stop repair "install $T/x.exe" setup; do
    fresh; echo MZ > "$T/x.exe"; begin; sleep "$at"
    ok "not called ready yet" "$(prefix)" 없음
    # shellcheck disable=SC2086
    ctl $c > "$T/out2"; wait $J; ok "setup survives '${c%% *}'" "$(prefix) $(files)" "있음 50"
  done
done

for at in 0.3 1.5; do
  echo "== killed in the middle ($at s in), then set up again"
  fresh; begin; sleep "$at"; pkill -9 -f "$CTL setup"; wait $J 2>/dev/null; WINEPREFIX="$P" "$W/bin/wineserver" -k; sleep 0.3
  ok "not called ready" "$(prefix)" 없음
  ctl setup > "$T/out"; ok "second setup works" "$? $(prefix) $(files)" "0 있음 50"
  has "history has the cut" "cut off in the middle" "$H"
done

echo "== something else kills wine after kernel32.dll is there"
fresh; begin; sleep 1.5; WINEPREFIX="$P" "$W/bin/wineserver" -k; wait $J; ok "setup says no" $? 1; ok "not called ready" "$(prefix)" 없음
has "history says it never finished" "never finished" "$H"; ctl setup > "$T/out"; ok "second setup works" "$(prefix) $(files)" "있음 50"
echo "== a wine without trace lines"
fresh; sed -i.bak '/trace:wineboot/d' "$W/bin/wine"; ctl setup > "$T/out"; ok "setup works" "$? $(prefix)" "0 있음"

echo "== wineboot fails"
fresh; touch "$T/fail"; ctl setup > "$T/out"; ok "setup says no" $? 1
ctl report > "$T/out"; R="$(sed -n 's/^report=//p' "$T/out")"
has "report: exit code and counts" "FAILED: wineboot exit 1" "$R"; has "report: wine's own words" "out of space" "$R"
has "report: which step" "setup stopped at 'windows environment'" "$R"; has "report: free space" "Free disk space (data folder): [0-9]" "$R"; has "report: state line" "Windows environment: HALF MADE" "$R"
head -c 6000 "$R" > "$T/top"; has "evidence comes in the first 6000 characters" "FAILED: wineboot" "$T/top"
ok "no home folder path in the report" "$(grep -c "$HOME" "$R")" 0
rm -f "$T/fail"; ctl repair > "$T/out"; ok "repair fixes it" "$(prefix) $(files)" "있음 50"
ctl report > "$T/out"; R="$(sed -n 's/^report=//p' "$T/out")"; has "old failure is still in the report" "FAILED: wineboot" "$R"

echo "== disk"
df_shim() { printf '#!/bin/bash\necho h; echo "/dev/x 9 9 $(cat "%s/kb") 9%% /"\n' "$T" > "$T/bin/df"; chmod +x "$T/bin/df"; }
df_shim; echo 1000000 > "$T/kb"; fresh; ctl setup > "$T/out"; ok "too little space: says so before starting" "$? $([ -d "$S32" ] && echo started)" "1 "
has "with the numbers" "3 GB가 필요한데 1 GB" "$T/out"; ctl report > "$T/out"; has "and it is in the report" "공간이 모자라요" "$(sed -n 's/^report=//p' "$T/out")"
echo 9000000 > "$T/kb"; fresh; touch "$T/fail"; begin; echo 50000 > "$T/kb"; wait $J; has "ran out halfway: says so too" "공간이 모자라요" "$T/out"
rm -f "$T/fail"; echo 9000000 > "$T/kb"; ctl setup > "$T/out"; ok "works once there is space" "$(prefix) $(files)" "있음 50"; rm -f "$T/bin/df"

echo "== hung wineboot can still be stopped"
fresh; touch "$T/slow"; begin; sleep 0.5; ctl stop > "$T/out2"; ok "stop refused at first" $? 1
touch -t 202001010000 "$SILVER_HOME/.prefix-making"; ctl stop > "$T/out2"; ok "stop works after a while" $? 0; wait $J
rm -f "$T/slow"; ctl setup > "$T/out"; ok "and setup works again" "$(prefix) $(files)" "있음 50"

echo "== odd states"
fresh; mkdir -p "$SILVER_HOME"; echo 999999 > "$SILVER_HOME/.prefix-making"; ctl setup > "$T/out"; ok "stale mark" "$(prefix)" 있음
fresh; echo junk > "$SILVER_HOME/.prefix-making"; ctl setup > "$T/out"; ok "junk mark" "$(prefix)" 있음
fresh; mkdir -p "$SILVER_HOME/logs"; mkdir "$H"; ctl setup > "$T/out"; ok "history can't be written" "$(prefix)" 있음
fresh; mkdir -p "$SILVER_HOME/logs"; seq 5000 > "$H"; ctl setup > "$T/out"; ok "history stays short" "$([ "$(wc -l < "$H")" -le 201 ] && echo yes)" yes
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
