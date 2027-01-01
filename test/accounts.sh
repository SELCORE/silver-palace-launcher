#!/bin/bash
# Switching accounts: each login comes back as it was saved, nothing of the other one stays next to it, and a switch that is
# killed anywhere loses no login and leaves none lying around. Made up logins, fake Wine, temp folder. About 20 seconds.
#   test/accounts.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" SILVER_CORE=shell T; mkdir -p "$HOME" "$SILVER_HOME/accounts" "$T/reg"
{ ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}"; cat <<'X'
need_prefix() { :; }; game_up() { return 1; }; wine_idle() { :; }; wine_settle() { :; }; saved_dir() { echo "$T/saved"; }; winpath() { echo "$1"; }
w() { # the two keys are files
  local k; k="$T/reg/$(printf '%s' "${3:-}" | tr '\\' '_')"
  case "$1 ${2:-}" in
    "cmd /c") echo crossover ;; "reg export") [ -f "$k" ] && cp "$k" "$4" ;; "reg query") [ -f "$k" ] || [ "$3" = 'HKCU\Software' ] ;;
    "reg delete") [ -f "$k" ] && rm "$k" ;; "reg import") k="$T/reg/$(head -1 "$3")"; cp "$3" "$k" ;;
  esac
}
# dies (like kill -9) at the n-th command that changes something
n=0; if [ -n "${DIE:-}" ]; then for c in rm mv cp mkdir; do eval "$c() { n=\$(cat \"\$T/n\"); echo \$((n + 1)) > \"\$T/n\"; [ \$n != \$DIE ] || kill -9 \$\$; command $c \"\$@\"; }"; done; fi
eval "$1"
X
} > "$T/run.sh"
echo accounts=1 > "$SILVER_HOME/settings.conf"
fn() { echo 0 > "$T/n"; { /bin/bash "$T/run.sh" "$1" 2>&1; } 2>/dev/null; }
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
S="$T/saved/HeSDKGlobal"
login() { rm -rf "$S" "$T/reg"; mkdir -p "$S/Data/HeSDK" "$S/i18n" "$T/reg"; echo words > "$S/i18n/x"; echo "$1" > "$S/Data/HeSDK/id"; echo "$1" > "$S/.kv_mk.bin"; [ "$1" != ann ] || echo 1 > "$S/only-ann"
  printf 'HKCU_Software_HESDK\n%s\n' "$1" > "$T/reg/HKCU_Software_HESDK"; }
who() { echo "$(cat "$S/Data/HeSDK/id" "$S/.kv_mk.bin" 2>/dev/null | sort -u | tr '\n' ' ')$(tail -1 "$T/reg/HKCU_Software_HESDK" 2>/dev/null) $(ls "$S" | tr '\n' ' ')"; }
list() { fn 'cmd_account list' | cut -d'|' -f2 | sort | tr '\n' ' '; }
ANN="ann ann Data i18n only-ann " BOB="bob bob Data i18n "

login ann; fn 'cmd_account save ann' > /dev/null; ann="$(ls "$SILVER_HOME/accounts")"; sleep 1
login bob; fn 'cmd_account save bob' > /dev/null; ok "two logins saved" "$(list)" "ann bob "
fn "cmd_account use $ann" > /dev/null; ok "the first one is back, nothing of the other one with it" "$(who)" "$ANN"
fn 'cmd_account use previous' > /dev/null; ok "and the one from before the switch" "$(who)" "$BOB"
fn 'cmd_account use previous' > /dev/null; ok "and back again" "$(who)" "$ANN"
ok "no login lies around in the game folder" "$(ls -A "$T/saved")" HeSDKGlobal

cp -R "$SILVER_HOME/accounts" "$T/keep"; bad="" kills=0
for what in "$ann" previous; do
  for ((d = 0; d <= 60; d++)); do
    rm -rf "$SILVER_HOME/accounts"; cp -R "$T/keep" "$SILVER_HOME/accounts"; login bob2
    DIE=$d fn "cmd_account use $what" > "$T/o"; [ "$(cat "$T/n")" -gt "$d" ] || break
    kills=$((kills + 1))
    l="$(list)"; case "$l" in "ann bob "|"ann bob previous ") ;; *) bad="$bad [$what $d: list $l]" ;; esac
    [ "$(who)" = "bob2 bob2 Data i18n " ] || grep -rqs bob2 "$SILVER_HOME/accounts/previous" "$SILVER_HOME/accounts/.previous-new" || bad="$bad [$what $d: the login from before is lost]"
    fn 'cmd_account save again' > "$T/o2"; fn "cmd_account use $ann" > "$T/o"; [ "$(who)" = "$ANN" ] || bad="$bad [$what $d: can't switch after it: $(who)]"
    [ "$(ls -A "$T/saved")$(ls -A "$SILVER_HOME/accounts" | grep part)" = HeSDKGlobal ] || bad="$bad [$what $d: left $(ls -A "$T/saved" "$SILVER_HOME/accounts" | tr '\n' ' ')]"
  done
done
ok "killed at each of $kills steps: no login lost, none left lying around, the next switch works" "${bad:0:600}" ""
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ] && [ "$kills" -gt 20 ]
