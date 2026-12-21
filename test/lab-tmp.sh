#!/bin/bash
# Issue #17: what leaves a Windows environment without kernel32.dll? Throwaway folders only.
#   explore.sh <silverctl.sh> <label> <runtime tar.xz> [trial ...]
set -u
SRC="$1"; LABEL="$2"; TAR="$3"; shift 3
R="${LAB:-$HOME/sp17-lab}/$LABEL"
case "$R" in */sp17-lab/*) ;; *) echo "refusing: $R"; exit 1 ;; esac
mkdir -p "$R"; R="$(cd "$R" && pwd -P)"
OUT="$R/results.txt"; : > "$OUT"
CTL="$R/ctl.sh"
# only change to the script under test: write down wineboot's exit code
if grep -q "^setup_note()" "$SRC"; then cp "$SRC" "$CTL"; chmod +x "$CTL"; else
awk '/w wineboot -i >/ { print "    _r=0; WINEDLLOVERRIDES=\"mscoree,mshtml=\" w wineboot -i >\"$LOG_DIR/wineboot.log\" 2>&1 || _r=$?; echo \"wineboot_rc=$_r\" > \"$LOG_DIR/wineboot.rc\""; next } { print }' "$SRC" > "$CTL"; chmod +x "$CTL"
grep -q 'wineboot_rc=' "$CTL" || { echo "could not instrument wineboot"; exit 1; }
fi
bash -n "$CTL" || exit 1
unset WINEPREFIX SILVER_UI WINEDEBUG; [ -z "${LABDEBUG:-}" ] || export WINEDEBUG="$LABDEBUG"
export HOME="$R/fakehome"; mkdir -p "$HOME"
say() { echo "$*" | tee -a "$OUT"; }
TPL="$R/tpl"
if [ ! -x "$TPL/wine/bin/wine" ]; then
  SILVER_HOME="$TPL" "$CTL" install-runtime --from "$TAR" >"$R/tpl.log" 2>&1 || { tail -5 "$R/tpl.log"; exit 1; }
fi
[ -e "$TPL/prefix" ] && { echo "template already has a prefix"; exit 1; }
pids() { lsof -t "$H/wine/lib/wine/x86_64-unix/ntdll.so" "$H/wine/bin/wineserver" 2>/dev/null | sort -u; }
fresh() { H="$R/home"; quiet; rm -rf "$H"; cp -cR "$TPL" "$H"; export SILVER_HOME="$H"; }
quiet() { [ -x "$R/home/wine/bin/wineserver" ] || return 0; WINEPREFIX="$R/home/prefix" "$R/home/wine/bin/wineserver" -k 2>/dev/null; sleep 1; local p; H="$R/home"; for p in $(pids); do kill -9 "$p" 2>/dev/null; done; }
state() {
  local s="$H/prefix/drive_c/windows/system32" k v
  k="$(stat -f%z "$s/kernel32.dll" 2>/dev/null || echo none)"
  say "  state: kernel32=$k files=$(ls "$s" 2>/dev/null | wc -l | tr -d ' ') system.reg=$(stat -f%z "$H/prefix/system.reg" 2>/dev/null || echo none) userdef.reg=$([ -f "$H/prefix/userdef.reg" ] && echo yes || echo no) timestamp=$([ -f "$H/prefix/.update-timestamp" ] && echo yes || echo no) $(cat "$H/logs/wineboot.rc" 2>/dev/null) status_prefix=$("$CTL" status 2>/dev/null | sed -n 's/^prefix=//p') engine=$("$CTL" settings 2>/dev/null | sed -n 's/^engine=//p')"
  tail -8 "$H/logs/setup-history.txt" 2>/dev/null | sed 's/^/  history: /' | tee -a "$OUT"
  sed 's/^/  wineboot.log: /' "$H/logs/wineboot.log" 2>/dev/null | tail -12 | cut -c1-200 | tee -a "$OUT"
  tr -d '\r' < "$H/setup.out" 2>/dev/null | tail -3 | sed 's/^/  setup: /' | tee -a "$OUT"
  v="$(WINEPREFIX="$H/prefix" WINEDEBUG=-all WINEMSYNC=1 WINEDLLOVERRIDES="mscoree,mshtml=" perl -e 'alarm 90; exec @ARGV' "$H/wine/bin/wine" cmd /c ver 2>&1 | tr -d '\r' | grep . | grep -vE 'msync|FreeType|TrueType|equal to' | tail -3 | tr '\n' '|')"
  say "  next start: $v"
}
again() { "$CTL" setup >"$H/setup.out" 2>&1; say "  -- setup again: rc=$?"; state; }
begin() { "$CTL" setup >"$H/setup.out" 2>&1 & S=$!; T0=$(date +%s); until [ -d "$H/prefix/drive_c" ]; do sleep 0.1; [ $(($(date +%s) - T0)) -gt 60 ] && break; done; }
finish() { local i; for i in $(seq 240); do kill -0 "$S" 2>/dev/null || break; sleep 0.5; done; kill -0 "$S" 2>/dev/null && { say "  setup still running after 120 s, killed"; kill -9 "$S"; }; wait "$S" 2>/dev/null; say "  setup rc=$?"; }
trial() {
  local n="${1#*@}" i p
  say "== $LABEL $1"
  case "$1" in
    normal*) fresh; T0=$(date +%s); "$CTL" setup >"$H/setup.out" 2>&1; say "  setup rc=$? in $(($(date +%s) - T0)) s"; state ;;
    timeline) fresh; begin; for i in $(seq 60); do say "  t=$(($(date +%s) - T0)) kernel32=$(stat -f%z "$H/prefix/drive_c/windows/system32/kernel32.dll" 2>/dev/null || echo none) files=$(ls "$H/prefix/drive_c/windows/system32" 2>/dev/null | wc -l | tr -d ' ') sysreg=$([ -f "$H/prefix/system.reg" ] && echo yes || echo no) status=$("$CTL" status 2>/dev/null | sed -n 's/^prefix=//p')"; kill -0 $S 2>/dev/null || break; sleep 0.5; done; finish; state ;;
    stop@*) fresh; begin; sleep "$n"; "$CTL" stop 2>&1 | tail -1 | tee -a "$OUT"; finish; state; [ -z "${AGAIN:-}" ] || again ;;
    kill9@*) fresh; begin; sleep "$n"; kill -9 $S; for p in $(pids); do kill -9 "$p" 2>/dev/null; done; wait $S 2>/dev/null; sleep 1; state; [ -z "${AGAIN:-}" ] || again ;;
    term@*) fresh; begin; sleep "$n"; kill -TERM $S; for p in $(pids); do kill -TERM "$p" 2>/dev/null; done; wait $S 2>/dev/null; sleep 3; state; [ -z "${AGAIN:-}" ] || again ;;   # logging out
    quit@*) fresh; begin; sleep "$n"; kill -TERM $S; wait $S 2>/dev/null; for i in $(seq 90); do [ -z "$(pids)" ] && break; sleep 1; done; say "  wine went on for $i s"; state ;;
    kserver@*) fresh; begin; sleep "$n"; WINEPREFIX="$H/prefix" "$H/wine/bin/wineserver" -k; finish; state; again ;;
    install@*) fresh; printf 'MZ' > "$H/x.exe"; begin; sleep "$n"; "$CTL" install "$H/x.exe" >"$H/inst.out" 2>&1; tail -2 "$H/inst.out" | sed 's/^/  install: /' | tee -a "$OUT"; finish; state ;;
    disk@*) # free MB left after the runtime is in place
      quiet; IMG="$R/d.dmg"; rm -f "$IMG"; local mb=$(( ${EXTRA:-0} + $(du -sm "$TPL" | cut -f1) + n + 40 )) M="$R/mnt"; mkdir -p "$M"
      hdiutil create -size ${mb}m -fs APFS -volname sp17 -quiet "$IMG" && hdiutil attach -quiet -nobrowse -mountpoint "$M" "$IMG" || { say "  no image"; return; }
      H="$M/home"; export SILVER_HOME="$H"; cp -R "$TPL" "$H" || say "  runtime copy failed"
      say "  free before: $(df -m "$M" | awk 'NR==2{print $4}') MB"
      "$CTL" setup >"$R/setup.disk" 2>&1; say "  setup rc=$?"; tail -3 "$R/setup.disk" | sed 's/^/  setup: /' | tee -a "$OUT"
      say "  free after: $(df -m "$M" | awk 'NR==2{print $4}') MB"; state
      WINEPREFIX="$H/prefix" "$H/wine/bin/wineserver" -k 2>/dev/null; sleep 2; for p in $(pids); do kill -9 "$p"; done; hdiutil detach -force -quiet "$M"; rm -f "$IMG" ;;
  esac
}
for t in "$@"; do trial "$t"; done
quiet
say "done"
