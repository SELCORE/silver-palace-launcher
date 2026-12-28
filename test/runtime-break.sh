#!/bin/bash
# Breaks changing Wine on purpose: killed at every file command, a new Wine that doesn't run, two installs at once,
# a wineserver that never ends. After each one there has to be a Wine that runs. Fake Wine, temp folders, no game.
#   test/runtime-break.sh            CTL=<other silverctl.sh>   ONLY=<a section name>   STEP=<3: only every third kill>
#   CORE_FAILS=1                     Swift is on and always crashes: the shell has to do all of it (needs no swiftc)
#   CORE_FILE=<silvercore>           the parts that moved to Swift are done by it, and it may not leave one of them to the shell
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"
if [ -z "${ONLY:-}" ]; then   # each section in its own process and temp folder, a few at a time
  out="$(mktemp -d)"; bad=0
  sed -n 's/^if section "\([^"]*\)"; then.*/\1/p' test/runtime-break.sh > "$out/list"
  # that section breaks mv, which Swift doesn't call
  [ -z "${CORE_FILE:-}" ] || { grep -v "before the check" "$out/list" > "$out/swift"; mv "$out/swift" "$out/list"; }
  tr '\n' '\0' < "$out/list" | xargs -0 -P 6 -I {} /bin/bash -c 'ONLY="$2" "$0" > "$1/$2.txt" 2>&1; echo "exit $?" >> "$1/$2.txt"' "$PWD/test/runtime-break.sh" "$out" {}
  while IFS= read -r s; do cat "$out/$s.txt"; [ "$(tail -n 1 "$out/$s.txt")" = "exit 0" ] || bad=1; done < "$out/list"
  rm -rf "$out"; [ $bad = 0 ] && echo "all sections passed" || echo "FAILED"; exit $bad
fi
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'pkill -f "$T/" 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home with space" PATH="$T/bin:$PATH" SILVER_WINE_WAIT=2 SILVER_WINEBOOT_WAIT=4
unset SILVER_UI WINEPREFIX
mkdir -p "$HOME" "$T/bin"
if [ "$(uname)" != Darwin ]; then
  ./test/one-file.sh "$CTL" | sed 's|^rosetta_ok() .*|rosetta_ok() { true; }|' > "$T/ctl.sh"; CTL="$T/ctl.sh"
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\n[ "$1" = -r ] && { shift; exec tac "$@"; }; exec /usr/bin/tail "$@"\n' > "$T/bin/tail"
  printf '#!/bin/bash\nexec cp -R "$@"\n' > "$T/bin/ditto"
  printf '#!/bin/bash\nexit 0\n' > "$T/bin/xattr"; chmod +x "$T/bin/"*
fi
if [ -n "${CORE_FAILS:-}" ]; then
  [ "$(uname)" != Darwin ] || { ./test/one-file.sh "$CTL" > "$T/ctl.sh"; CTL="$T/ctl.sh"; }
  export SILVER_CORE=swift; printf '#!/bin/bash\necho "$1" >> "%s"; kill -KILL $$\n' "$T/core-asked" > "$T/silvercore"; chmod +x "$T/silvercore"
fi
if [ -n "${CORE_FILE:-}" ]; then
  [ "$(uname)" != Darwin ] || { ./test/one-file.sh "$CTL" > "$T/ctl.sh"; CTL="$T/ctl.sh"; }
  cp "$CORE_FILE" "$T/core"; export SILVER_CORE=swift
  printf '#!/bin/bash\n"%s" "$@"; rc=$?; echo "$1 $rc" >> "%s"; exit $rc\n' "$T/core" "$T/core-did" > "$T/silvercore"; chmod +x "$T/silvercore"
fi
# pgrep -f sees the whole machine: the fake Wine of another section, run at the same time, looks like a running game here
printf '#!/bin/bash\ncase " $* " in *" -P "*) exec %s "$@" ;; esac\nr=1; for p in $(%s "$@"); do case "$(ps -p "${p%%%% *}" -o command= 2>/dev/null)" in *"%s"*) echo "$p"; r=0 ;; esac; done; exit $r\n' "$(command -v pgrep)" "$(command -v pgrep)" "$T" > "$T/bin/pgrep"; chmod +x "$T/bin/pgrep"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
section() { [ "$1" = "$ONLY" ] && echo "== $1"; }
A="$SILVER_HOME"; W="$A/wine"; P="$A/prefix"; S32="$P/drive_c/windows/system32"

# the fake Wine: "dead" can't start at all, "nowin" starts but runs no Windows program, "nocmd" only fails the check, "hang" has a server that never ends
pkg() { # <name> <arm64|x86_64> [dead|nowin|nocmd|hang|slow]
  local d="$T/p/$1"; mkdir -p "$d/wine/bin" "$d/wine/lib/wine/x86_64-windows" "$d/wine/lib/wine/x86_64-unix" "$d/wine/lib/external"
  cat > "$d/wine/bin/wine" <<'W'
#!/bin/bash
r="$(dirname "$(dirname "$0")")"; how="$(cat "$r/how")"; s="$WINEPREFIX/drive_c/windows/system32"
[ "$how" != dead ] || exit 1
case "$1" in --version|cmd) ;; *) [ -e "$SILVER_HOME.changing" ] && echo "$1 locked" >> "$SILVER_HOME.calls" || echo "$1 open" >> "$SILVER_HOME.calls" ;; esac
case "$1" in
  --version) echo "wine-fake"; [ "$how" != slow ] || sleep 1 ;;
  wineboot) [ "$how" != bootloop ] || exec sleep 300; [ "$2" != -i ] || { mkdir -p "$s"; printf 'WINE REGISTRY Version 2\narch=x\n' > "$WINEPREFIX/system.reg"; }; [ -d "$s" ] && cp "$r/kernel32.dll" "$s/kernel32.dll" && sed "s/^arch=.*/$(grep '^arch=' "$r/.silver-wine")/" "$WINEPREFIX/system.reg" > "$WINEPREFIX/system.reg.t" && mv "$WINEPREFIX/system.reg.t" "$WINEPREFIX/system.reg" ;;
  winecfg) sleep 5 ;;
  cmd) [ -z "${LINGER:-}" ] || ( exec -a "$r/bin/wineserver" sleep 4 ) > /dev/null 2>&1 &   # a real wineserver stays for a few seconds
    [ "$how" != nowin ] && [ "$how" != nocmd ] ;;
  *) [ "$how" != nowin ] ;;
esac
W
  cat > "$d/wine/bin/wineserver" <<'W'
#!/bin/bash
me="$(cd "$(dirname "$(dirname "$0")")" && pwd)"
case "$1" in -k*) pkill -f "^$me/bin/wineserver" ;; -w) while pgrep -f "^$me/bin/wineserver" >/dev/null; do sleep 0.1; done ;; esac
[ "$1" != -w ] || [ "$(cat "$(dirname "$(dirname "$0")")/how")" != hang ] || sleep 300
exit 0
W
  chmod +x "$d/wine/bin/"*; echo "${3:-fine}" > "$d/wine/how"
  printf 'name=%s\narch=%s\n' "$1" "$2" > "$d/wine/.silver-wine"
  for f in d3d11 d3d12 dxgi; do echo "dxmt $f" > "$d/wine/lib/wine/x86_64-windows/$f.dll"; done; echo "dxmt so" > "$d/wine/lib/wine/x86_64-unix/d3d11.so"
  dll "$2" > "$d/wine/kernel32.dll"
  tar -cJf "$T/$1.tar.xz" -C "$d" wine
}
dll() { head -c 60 /dev/zero; printf '\100\0\0\0PE\0\0'; if [ "$1" = arm64 ]; then printf '\144\252'; else printf '\144\206'; fi; }   # the machine value prefix_arm64 reads
pkg a1 x86_64; pkg a2 x86_64; pkg dead x86_64 dead; pkg nowin x86_64 nowin; pkg nowin2 x86_64 nowin; pkg hang x86_64 hang; pkg slow x86_64 slow; pkg loop x86_64 bootloop
pkg nocmd x86_64 nocmd; pkg arm arm64; pkg armbad arm64 nowin
ctl() { /bin/bash "$CTL" "$@" > "$T/out" 2>&1; }
inst() { ctl install-runtime --from "$T/$1.tar.xz"; }
from() { # <package>  a working home with that Wine and a Windows environment
  pkill -f "$T/ctl.sh" 2>/dev/null; rm -rf "${A:?}" "$A.changing" "$A.changing.fix" "$A.calls"; mkdir -p "$S32" "$P/drive_c/users/me"
  dll "$(sed -n 's/^arch=//p' "$T/p/$1/wine/.silver-wine")" > "$S32/kernel32.dll"
  printf 'WINE REGISTRY Version 2\narch=%s\n' "$(sed -n 's/^arch=//p' "$T/p/$1/wine/.silver-wine")" > "$P/system.reg"; printf 'WINE REGISTRY Version 2\nlogin=mine\n' > "$P/user.reg"
  cp -R "$T/p/$1/wine" "$W"; echo "$1" > "$W/.silver-runtime"; echo dxmt > "$W/.silver-engine"; echo x > "$W/.silver-custom"
  if [ "$1" = arm ]; then   # what was put aside when arm64 went in
    mkdir -p "$A/prefix-before-arm64/windows/system32"; dll x86_64 > "$A/prefix-before-arm64/windows/system32/kernel32.dll"
    printf 'WINE REGISTRY Version 2\narch=x86_64\n' > "$A/prefix-before-arm64/system.reg"
  fi
}
name() { cat "$1/.silver-runtime" 2>/dev/null || echo none; }
runs() { [ -x "$W/bin/wine" ] && "$W/bin/wine" --version >/dev/null 2>&1 && WINEPREFIX="$P" "$W/bin/wine" cmd && echo runs || echo broken; }
left() { ls -A "$A" | grep -E '^\.runtime-(new|old|swap)' | tr '\n' ' '; }   # what a finished change must not leave behind
arch() { if [ "$(od -An -tx1 -j68 -N1 "$S32/kernel32.dll" 2>/dev/null | tr -d ' ')" != 64 ]; then echo none; elif [ "$(od -An -tx1 -j69 -N1 "$S32/kernel32.dll" | tr -d ' ')" = aa ]; then echo arm64; else echo x86_64; fi; }
cutter() { # <command> <n>  the n-th time <command> touches Wine or the environment, the script calling it is killed first
  echo 0 > "$T/n"
  printf '#!/bin/bash\ncase "$*" in *kosmickrisp*|*/wine*|*.runtime-*|*/windows*|*system.reg*) n=$(($(cat "%s") + 1)); echo $n > "%s"; [ $n != %s ] || { kill -9 $PPID; exit 1; } ;; esac\nexec %s "$@"\n' "$T/n" "$T/n" "$2" "$(PATH="${PATH#*:}" command -v "$1")" > "$T/bin/$1"; chmod +x "$T/bin/$1"; hash -r
}
uncut() { [ "$(cat "$T/n")" -ge "$2" ]; local r=$?; /bin/rm -f "$T/bin/$1"; hash -r; return $r; }   # was it really killed?

gptk() { mkdir -p "$A/engines/d3dmetal/x86_64-windows" "$A/engines/d3dmetal/x86_64-unix" "$A/engines/d3dmetal/external/D3DMetal.framework/Versions/A/Resources"
    for f in d3d11 d3d12 dxgi; do echo "gptk $f" > "$A/engines/d3dmetal/x86_64-windows/$f.dll"; done; echo "gptk so" > "$A/engines/d3dmetal/x86_64-unix/d3d11.so"
    echo 4 > "$A/engines/d3dmetal/VERSION"; echo p > "$A/engines/d3dmetal/external/D3DMetal.framework/Versions/A/Resources/Info.plist"; echo l > "$A/engines/d3dmetal/external/libd3dshared.dylib"; }

if section "a new Wine that doesn't run"; then
  from a1; inst a2; ok "a good one goes in" "$(name "$W") $(runs) previous=$(name "$A/wine-previous") $(left)" "a2 runs previous=a1 "
  from a1; inst dead; ok "one that can't start: refused, the old one is untouched" "$? $(name "$W") $(runs) $(left)" "1 a1 runs "
  from a1; inst nowin; ok "one that starts but runs no Windows program: back to the old one" "$? $(name "$W") $(runs) $(left)" "1 a1 runs "
  ok "  the launcher won't put the bad one back by itself" "$(cat "$A/.runtime-hold" 2>/dev/null)" "nowin"
  ok "  the login file is untouched" "$(grep login "$P/user.reg")" "login=mine"
  inst a2; ok "  the next good one goes in" "$? $(name "$W") $(runs) hold=$(cat "$A/.runtime-hold" 2>/dev/null)" "0 a2 runs hold="
  from a1; inst a2; ctl runtime-rollback; ok "going back by hand: the launcher keeps it that way" "$(name "$W") $(cat "$A/.runtime-hold")" "a1 a2"
  from a1; inst a2; echo a2 > "$A/.runtime-hold"; echo "fit 1 x86_64" > "$A/.runtime-swap"; ctl repair; ok "put in again, cut off at the end, finished by a repair: no longer held back" "$? $(name "$W") $(left)hold=$(cat "$A/.runtime-hold" 2>/dev/null)" "0 a2 hold="
  from a1; inst loop; ok "one whose setup of the environment never ends: back to the old one or running" "$(name "$W") $(runs) $(left)" "loop runs "
  from nowin; inst nowin2; ok "the old one didn't run either: not the new one's fault, it stays" "$? $(name "$W") $(left)" "0 nowin2 "
  from a1; inst armbad; ok "a bad arm64 one: back, with the x86_64 environment" "$? $(name "$W") $(arch) $(grep arch "$P/system.reg") $(runs) $(left)" "1 a1 x86_64 arch=x86_64 runs "
  from a1; inst a2; echo dead > "$A/wine-previous/how"; ctl runtime-rollback; ok "going back to a previous one that can't start: refused" "$? $(name "$W") $(runs)" "1 a2 runs"
fi

cuts() { # <what> <from> <to: package, or - for runtime-rollback> <allowed names>
  local cmd n kills=0 bad=0 first STEP="${STEP:-1}"
  for cmd in mv rm cp; do for ((n = 1; n <= 24; n += STEP)); do
    from "$2"; [ "$3" != - ] || inst a2
    cutter $cmd $n; if [ "$3" = - ]; then ctl runtime-rollback; else inst "$3"; fi
    if ! uncut $cmd $n; then break; fi 2>/dev/null
    kills=$((kills + 1))
    ctl status; first="$(name "$W")"
    case " $4 " in *" $first "*) ;; *) bad=$((bad + 1)); echo "    $cmd $n: status sees '$first'"; continue ;; esac
    ctl repair
    [ "$(runs) $(left)" = "runs " ] || { bad=$((bad + 1)); echo "    $cmd $n, repaired: $(name "$W") $(runs) left='$(left)' $(grep -a '오류' "$T/out" | head -1)"; continue; }
    [ "$(arch)" = "$(sed -n 's/^arch=//p' "$W/.silver-wine")" ] && grep -q "arch=$(arch)" "$P/system.reg" || { bad=$((bad + 1)); echo "    $cmd $n: Wine $(name "$W"), environment $(arch), $(grep arch "$P/system.reg")"; }
    grep -q login=mine "$P/user.reg" || { bad=$((bad + 1)); echo "    $cmd $n: login file lost"; }
    if [ "$3" = - ] && [ "$(name "$A/wine-previous")" = none ]; then bad=$((bad + 1)); echo "    $cmd $n: only $(name "$W") is left"; fi
  done; done 2>/dev/null
  ok "$1: killed at each of $kills file commands, always a Wine that runs" "$bad" 0
  [ -n "${CORE_FILE:-}" ] || ok "  the kills really happened" "$([ $((kills * STEP)) -ge 10 ] && echo yes || echo "$kills")" yes
}
if section "killed while changing to a new Wine"; then cuts "a new Wine" a1 a2 "a1 a2"; fi
if section "killed while going back to the previous one"; then cuts "back to the previous one" a1 - "a1 a2"; fi
if section "killed with a bad new Wine"; then cuts "a bad one, going back" a1 nowin "a1 nowin"; fi
if section "killed from arm64 to x86_64"; then cuts "arm64 to x86_64" arm a1 "arm a1"; fi
if section "killed from arm64 to a bad x86_64"; then cuts "arm64 to a bad x86_64 and back" arm nowin "arm nowin"; fi
if section "killed from x86_64 to a bad arm64"; then cuts "x86_64 to a bad arm64 and back" a1 armbad "a1 armbad"; fi
if section "cut off in an older version"; then
  from a1; mv "$W" "$A/.runtime-old"; ctl status; ok "cut off in an older launcher version (no record): the old one is back" "$(name "$W") $(runs) $(left)" "a1 runs "
fi

if section "Wine that never ends"; then
  from a1; t0=$SECONDS; perl -e 'alarm 60; exec @ARGV' /bin/bash "$CTL" install-runtime --from "$T/hang.tar.xz" > "$T/out" 2>&1; rc=$?
  ok "a server that never ends doesn't stop the install" "$rc $(name "$W") $([ $((SECONDS - t0)) -lt 50 ] && echo in time)" "0 hang in time"
  ok "  nothing keeps waiting in the background" "$(ps -Ao command= | grep -c "$T/.*[w]ineserver")" 0
fi

if section "two at once"; then
  from a1; ( inst slow; echo $? > "$T/rc1" ) & sleep 0.5; /bin/bash "$CTL" install-runtime --from "$T/a2.tar.xz" > "$T/out2" 2>&1; rc=$?; wait $!
  ok "the second install is refused, the first one finishes" "$rc $(cat "$T/rc1") $(name "$W") $(runs) $(left)" "1 0 slow runs "
  from a1; ( inst slow; echo $? > "$T/rc1" ) & sleep 0.5
  for c in "play" "repair" "runtime-rollback" "uninstall --keep-game" "game-update" "cleanup --apply temp"; do /bin/bash "$CTL" $c > "$T/out2" 2>&1; ok "  $c meanwhile: refused" "$? $(grep -c '진행 중이에요' "$T/out2")" "1 1"; done
  /bin/bash "$CTL" status > "$T/out2" 2>&1; ok "  status still answers" "$?" 0; wait; ok "  and the install finishes" "$(cat "$T/rc1") $(name "$W") $(runs)" "0 slow runs"
  from a1; /bin/bash "$CTL" install-runtime --from "$T/slow.tar.xz" > "$T/out2" 2>&1 & s=$!; sleep 0.6; kill -TERM $s; wait $s 2>/dev/null; inst a2; ok "stopped with the app's stop button: the next one goes on" "$? $(name "$W")" "0 a2"
  ok "nothing left of the lock" "$(ls -d "$A".changing* 2>/dev/null | wc -l | tr -d ' ')" 0
  from a1; sleep 300 & s=$!; echo "$s ctl.sh install-runtime" > "$A.changing"
  inst a2; ok "a lock from before a restart, its number now belongs to another program: ignored" "$? $(name "$W")" "0 a2"; kill $s 2>/dev/null
  from a1; mkdir "$A.changing.fix"; echo "999999 ctl.sh play" > "$A.changing"; inst a2; ctl repair; ok "died while clearing a lock: the next command or the one after goes on" "$? $(runs)" "0 runs"
  from a1; for i in 1 2 3 4 5 6 7 8; do ( /bin/bash "$CTL" install-runtime --from "$T/slow.tar.xz" >/dev/null 2>&1; echo $? > "$T/many.$i" ) & done; wait
  ok "eight at once: at least one gets through, and it runs" "$(name "$W") $(runs) $(left) $(cat "$T"/many.* | grep -c '^0$' | sed 's/^[1-9]$/some/')" "slow runs  some"
fi

if section "what a killed install leaves running"; then
  writer() { rm -f "$T/stop"; ( while [ ! -e "$T/stop" ]; do mkdir -p "$A/.runtime-new.dead/x/wine/lib"; for i in 1 2 3 4 5 6 7 8 9; do : > "$A/.runtime-new.dead/x/wine/lib/$RANDOM"; done; done ) 2>/dev/null & s=$!; sleep 0.3; }   # like the tar of a killed install, still unpacking
  printf '#!/bin/bash\n%s "$@"; r=$?; case "$*" in *.runtime-new.dead*) exit 1 ;; esac; exit $r\n' "$(command -v rm)" > "$T/bin/rm"; chmod +x "$T/bin/rm"; hash -r   # the folder is never empty when its turn comes
  from a1; writer; ctl repair; ok "a repair goes on to its end" "$? $(grep -c '^repair=done' "$T/out") $(name "$W") $(runs)" "0 1 a1 runs"
  inst a2; ok "  and so does the next install" "$? $(name "$W") $(runs)" "0 a2 runs"
  : > "$T/stop"; wait $s; /bin/rm -f "$T/bin/rm"; hash -r; ctl repair; ok "  nothing is left once it ended" "$? $(left)" "0 "
  from a1; ( exec -a "$W/bin/wineserver" sleep 3 ) & sleep 0.3; inst a2; ok "Wine still closing after the last command: the next one waits for it" "$? $(name "$W")" "0 a2"; wait
fi

if section "Swift gets killed while its tar unpacks"; then
  if [ -z "${CORE_FILE:-}" ]; then echo "  only with CORE_FILE"; else
    from a1; tar="$(command -v tar)"
    printf '#!/bin/bash\necho x >> "%s"; sleep 1.5; "%s" "$@"; r=$?; echo x >> "%s"; exit $r\n' "$T/tar.on" "$tar" "$T/tar.done" > "$T/bin/tar"
    mv "$T/silvercore" "$T/silvercore.all"; printf '#!/bin/bash\n[ "$1" = unpack-wine ] || exec "%s" "$@"\n"%s" "$@" & p=$!; until [ -e "%s" ]; do sleep 0.1; done; sleep 0.3; kill -9 $p; wait $p\n' "$T/silvercore.all" "$T/core" "$T/tar.on" > "$T/silvercore"
    chmod +x "$T/bin/tar" "$T/silvercore"; hash -r
    inst a2; ok "the shell unpacks it instead" "$? $(name "$W") $(runs) $(left)" "0 a2 runs "
    sleep 2.5; ok "  and the first tar was stopped, only the shell's went on to its end" "$(wc -l < "$T/tar.on" | tr -d ' ') $(wc -l < "$T/tar.done" | tr -d ' ') $(ls "$A"/.core-child.* 2>/dev/null)" "2 1 "
    rm -f "$T/bin/tar"; mv "$T/silvercore.all" "$T/silvercore"; hash -r
  fi
fi

if section "someone else's program under an old number"; then
  for how in uninstall quit; do
    from a1; mkdir -p "$A/play"; sleep 300 & s=$!; echo $s > "$A/.launcher-keeper.pid"; mkdir -p "$A/play"; w="$(sed -n 's|^WATCH_PID="$PLAY_DIR/\(.*\)"|\1|p' "$T/ctl.sh" silverctl/play-state.sh 2>/dev/null | head -1)"
    pd="$(sed -n 's|^PLAY_DIR="$APP_HOME/\(.*\)"|\1|p' "$T/ctl.sh" silverctl/*.sh 2>/dev/null | head -1)"; mkdir -p "$A/$pd"; echo $s > "$A/$pd/$w"
    if [ $how = uninstall ]; then ctl uninstall --keep-game; else ctl launcher-quit; fi
    ok "$how leaves it alone" "$(kill -0 $s 2>/dev/null && echo alive || echo killed)" alive; kill $s 2>/dev/null
  done
fi

if section "a change that was cut off before the check"; then
  half() { from a1; mv "$W" "$A/$2"; cp -R "$T/p/$1/wine" "$W"; echo "$1" > "$W/.silver-runtime"; echo dxmt > "$W/.silver-engine"; echo x > "$W/.silver-custom"; echo "fit 1 x86_64" > "$A/.runtime-swap"; }   # <the new Wine> <where the old one is>
  export LINGER=1
  half nocmd wine-previous; ctl repair; ok "repair with a new Wine that doesn't run: back to the old one, and the repair goes on to its end" "$? $(name "$W") $(runs) $(left)$(grep -c '^repair=done' "$T/out")" "0 a1 runs 1"
  half nocmd wine-previous; rm -rf "$A/wine-previous" "$P/drive_c/windows/system32/kernel32.dll"; echo fine > "$W/how"; ctl repair; ok "the old one was cleaned up and the environment is broken: repair makes it again" "$? $(arch) $(left)$(grep -c '^repair=done' "$T/out")" "0 x86_64 1"
  half nocmd wine-previous; rm -rf "$A/wine-previous"; ctl repair; ok "one the player put in from a file isn't replaced, but repair doesn't say it's done" "$? $(name "$W") $(grep -c '^repair=done' "$T/out")" "1 nocmd 0"
  half nocmd wine-previous; rm -rf "$A/wine-previous" "$W/.silver-custom"; printf '#!/bin/bash\nexit 6\n' > "$T/bin/curl"; chmod +x "$T/bin/curl"; hash -r
  ctl repair; ok "the old one was cleaned up and there is no internet to get Wine again: repair doesn't say it's done" "$? $(grep -c '^repair=done' "$T/out")" "1 0"; rm "$T/bin/curl"; hash -r
  half nocmd wine-previous; rm "$A/.runtime-swap" "$W/.silver-custom" "$A/wine-previous/.silver-custom"; printf '#!/bin/bash\nexit 6\n' > "$T/bin/curl"; chmod +x "$T/bin/curl"; hash -r
  ctl repair; ok "no internet, but the one from before is still there: back to it" "$? $(name "$W") $(runs) $(grep -c '^repair=done' "$T/out")" "0 a1 runs 1"; rm "$T/bin/curl"; hash -r
  for bad in nocmd nowin; do half $bad wine-previous; rm -rf "$A/wine-previous" "$W/.silver-custom"; mkdir -p "$A/cache"; n="$(sed -n 's/^RUNTIME_NAME="\(.*\)"/\1/p' silverctl/config.sh | head -1)"; cp "$T/a2.tar.xz" "$A/cache/$n.tar.xz"; h="$(perl -MDigest::SHA=sha256_hex -0777 -ne 'print sha256_hex($_)' "$T/a2.tar.xz")"
  ./test/one-file.sh "$CTL" | sed "s/^RUNTIME_SHA256=.*/RUNTIME_SHA256=$h/" > "$T/ctl2.sh"; /bin/bash "$T/ctl2.sh" repair > "$T/out" 2>&1; ok "  with it ($bad): Wine is put in again" "$? $(name "$W") $(runs) $(left)$(grep -c '^repair=done' "$T/out")" "0 $n runs 1"; done
  half slow .runtime-old; echo "swap 1 x86_64" > "$A/.runtime-swap"; : > "$T/own"; ctl play --direct & for _ in $(seq 60); do cat "$A/.runtime-swap" >> "$T/own" 2>/dev/null; sleep 0.05; done; wait
  ok "a cut off change taken over by play says whose it is now" "$(grep -c "^fit 1 x86_64 [0-9][0-9]* " "$T/own" | sed 's/^[1-9].*/yes/')" yes
  half a2 wine-previous; ctl repair; inst a1; ok "right after a repair another Wine can go in: nothing of Wine is left running" "$? $(name "$W")" "0 a1"
  half a2 .runtime-old; echo "swap 1 x86_64" > "$A/.runtime-swap"; ctl winecfg & sleep 1.5; inst a1; ok "winecfg open since a cut off change doesn't block the next one" "$? $(name "$W")" "0 a1"; wait
  half nocmd wine-previous; rm -rf "$A/wine-previous"; ctl play --direct; ok "  and play isn't stopped by it either" "$(grep -c '되돌릴 이전' "$T/out") $(left)" "0 "
  half nocmd .runtime-old; mkdir -p "$A/wine-previous/half"; inst a2; ok "installing again keeps the only good one" "$? $(name "$W") previous=$(name "$A/wine-previous") $(left)" "0 a2 previous=a1 "
  half nocmd .runtime-old; ctl runtime-rollback; ok "going back by hand then: the old one is in" "$(name "$W") $(runs) $(left)" "a1 runs "
  from a1; mkdir -p "$P/drive_c/windows.arm64/system32"; dll arm64 > "$P/drive_c/windows.arm64/system32/kernel32.dll"
  cutter mv 2; inst a2; uncut mv 2; ok "an arm64 environment left aside, then killed in the next change" "$? " "0 "; ctl status; ok "  never comes back under an x86_64 Wine" "$(arch) $(runs)" "x86_64 runs"
  from a1; inst a2; printf '#!/bin/bash\necho "Filesystem 1024-blocks Used Available Capacity Mounted on"; echo "/dev/x 100000000 96000000 4000000 96%% /"\n' > "$T/bin/df"; chmod +x "$T/bin/df"; hash -r
  ctl runtime-rollback; ok "going back by hand with 4 GB free: the newer one is kept" "$(name "$W") previous=$(name "$A/wine-previous")" "a1 previous=a2"
  ctl runtime-rollback; ok "  so it can go forward again" "$? $(name "$W")" "0 a2"
  half a2 wine-previous; ctl runtime-rollback; ok "  a cut off update, then going back by hand: the old one is still there to go back to" "$? $(name "$W") previous=$(name "$A/wine-previous")" "0 a1 previous=a2"
  for n in 3 4 5 6 7 8; do half a2 wine-previous; rm "$A/.runtime-swap"; cutter mv $n; ctl runtime-rollback; uncut mv $n; case "$(cat "$A/.runtime-swap" 2>/dev/null)" in fit*) break ;; esac; done 2>/dev/null
  ctl repair; ok "  going back by hand, killed before the check: the newer one is kept" "$(name "$W") previous=$(name "$A/wine-previous") $(left)" "a1 previous=a2 "
  rm -f "$T/bin/df"; hash -r
  half nocmd wine-previous; printf '#!/bin/bash\ncase "$*" in *wine-previous*) exit 1 ;; esac\nexec /bin/mv "$@"\n' > "$T/bin/mv"; chmod +x "$T/bin/mv"; hash -r
  ctl play --direct; ok "the old one can't be put back (disk): play stops and says so" "$? $(grep -c '^오류' "$T/out") $(grep -c '==> 실행' "$T/out")" "1 1 0"; rm "$T/bin/mv"; hash -r
  ctl status; ctl play --direct; ok "  and it goes back once there is room" "$(name "$W") $(runs) $(left)" "a1 runs "
fi

if section "a change that could not write its lock (full disk)"; then
  from a1; mv "$W" "$A/.runtime-old"; printf '#!/bin/bash\nsleep 300; :\n' > "$T/$(basename "$CTL")-live"; /bin/bash "$T/$(basename "$CTL")-live" & s=$!
  echo "swap 1 x86_64 $s $(basename "$CTL") 0" > "$A/.runtime-swap"; ctl status; ok "status leaves it alone while that command lives" "$(name "$W") $(name "$A/.runtime-old")" "none a1"
  for c in "install-runtime --from $T/a2.tar.xz" repair play launcher-warm; do ctl $c; ok "  $c: refused" "$? $(grep -c '진행 중이에요' "$T/out") $(name "$A/.runtime-old")" "1 1 a1"; done
  pkill -P $s; kill $s 2>/dev/null; wait $s 2>/dev/null; ctl status; ok "  and puts the old Wine back when it is gone" "$(name "$W") $(left)" "a1 "
fi

if section "everything that changes Wine holds the lock"; then
  [ -f "$T/ctl.sh" ] || { ./test/one-file.sh "$CTL" > "$T/ctl.sh"; CTL="$T/ctl.sh"; }
  echo spwin > "$T/spwin.exe"; G="$P/drive_c/Games"
  game() { mkdir -p "$G"; echo g > "$G/SilverPalaceClient.exe"; echo l > "$G/SilverPalaceLauncherGlobal.exe"; printf 'manual=1\ngame=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$G/SilverPalaceLauncherGlobal.exe" > "$A/exes.conf"; : > "$A.calls"; }
  boots() { grep '^wineboot' "$A.calls" | sort -u | tr '\n' ' '; }
  from a1; gptk; ctl engine d3dmetal; ctl set engine d3dmetal; ctl profile export; c="$(sed -n 's/^profile=//p' "$T/out")"; ctl engine dxmt; game
  ctl profile import "$c"; ok "settings code that switches the graphics engine" "$(boots)" "wineboot locked "
  for c in "launcher-warm $$" game-update "shader-warm"; do
    from a1; inst a2; echo "fit 1 x86_64" > "$A/.runtime-swap"; game; ctl $c & s=$!
    for _ in $(seq 100); do [ -n "$(left)" ] || break; sleep 0.1; done; ok "$c finishes a cut off change first" "$(boots)$(left)" "wineboot locked "; pkill -f "$T/ctl.sh"; wait $s
  done 2>/dev/null
  from a1; rm "$S32/kernel32.dll"; game; echo x > "$T/setup.exe"; ctl install "$T/setup.exe" & s=$!; for _ in $(seq 100); do grep -q setup.exe "$A.calls" && break; sleep 0.1; done
  ok "making the environment again from the installer, and the lock is free while the installer is open" "$(boots)$(grep setup.exe "$A.calls" | sed 's/.* //')" "wineboot locked open"; pkill -f "$T/ctl.sh"; wait $s 2>/dev/null
  # clearing the lock of a dead command while the next command takes it: only one of them may have it
  { echo "set -uo pipefail; SELF=\$0; APP_HOME='$T/lk'; die() { exit 1; }; first_line() { REPLY=; }"; cat "$(dirname "${LOCKSRC:-silverctl/change.sh}")/change.sh"; } > "$T/take.sh"
  cp "$T/take.sh" "$T/taker.sh"; echo 'if change_begin b; then echo b >> "'"$T"'/got"; sleep 3; change_end; fi' >> "$T/taker.sh"
  cat >> "$T/take.sh" <<E2
once=0; rm() { if [ "\$once" = 0 ] && [ "\${2:-}" = "\$CHANGE_LOCK" ]; then once=1; command rm -f "\$CHANGE_LOCK"; /bin/bash "$T/taker.sh" & for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -e "\$CHANGE_LOCK" ] && break; sleep 0.05; done; sleep 0.2; fi; command rm "\$@"; }
if change_begin a; then echo a >> "$T/got"; sleep 3; fi
E2
  : > "$T/got"; echo "999999 take.sh play" > "$T/lk.changing"; /bin/bash "$T/take.sh"; wait; ok "a dead lock is cleared just as another command takes it: one of them gets it" "$(wc -l < "$T/got" | tr -d ' ')" 1
fi

if section "graphics files"; then
  gfx() { cat "$W"/lib/wine/x86_64-*/* 2>/dev/null | cut -d' ' -f1 | sort | uniq -c | tr -s ' ' | tr '\n' ' '; }
  from a1; gptk; ctl engine d3dmetal; ok "D3DMetal goes in" "$(gfx)" " 4 gptk "; ctl engine dxmt; ok "and DXMT comes back" "$(gfx)" " 4 dxmt "
  for way in d3dmetal dxmt; do
    kills=0 bad=0; if [ $way = d3dmetal ]; then want=" 4 gptk "; back=" 4 dxmt "; other=dxmt; else want=" 4 dxmt "; back=" 4 gptk "; other=d3dmetal; fi
    for cmd in rm cp ditto; do for ((n = 1; n <= 24; n++)); do
      from a1; gptk; [ $way = d3dmetal ] || ctl engine d3dmetal
      cutter $cmd $n; ctl engine $way; uncut $cmd $n || break; kills=$((kills + 1))
      ctl engine $way; [ "$(gfx)" = "$want" ] || { bad=$((bad + 1)); echo "    $cmd $n, again: $(gfx)"; }
      ctl engine $other; [ "$(gfx)" = "$back" ] || { bad=$((bad + 1)); echo "    $cmd $n, then $other: $(gfx)"; }
    done; done 2>/dev/null
    ok "to $way, killed at each of $kills file commands: the next try gives a whole set, and so does going back" "$bad" 0
  done
  from a1; gptk; printf '#!/bin/bash\ncase "$*" in *d3dmetal*dxgi*) exit 1 ;; esac\nexec /bin/cp "$@"\n' > "$T/bin/cp"; chmod +x "$T/bin/cp"
  ctl engine d3dmetal; rc=$?; rm -f "$T/bin/cp"; ok "one file can't be copied (full disk): it says so" "$rc $(grep -c '오류' "$T/out")" "1 1"
  ctl engine d3dmetal; ok "  and the next try works" "$(gfx)" " 4 gptk "
fi

if [ -n "${CORE_FILE:-}" ]; then
  # 137: the cutter above killed it, because the cp it cuts was started by Swift
  ok "Swift left nothing to the shell" "$(grep -v -e ' 0$' -e ' 137$' "$T/core-did" 2>/dev/null | sort | uniq -c | tr '\n' ' ')" ""
  echo "  Swift was asked: $(cut -d ' ' -f 1 "$T/core-did" 2>/dev/null | sort | uniq -c | tr -s ' \n' ' ')"
fi
[ -z "${CORE_FAILS:-}" ] || echo "  crashed and taken over: $(sort "$T/core-asked" 2>/dev/null | uniq -c | tr -s ' \n' ' ')"
echo "passed $PASS, failed $FAIL"
[ "$FAIL" = 0 ]
