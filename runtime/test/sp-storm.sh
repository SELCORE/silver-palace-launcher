#!/bin/bash
# sp-storm.sh <wine folder> [seconds per storm] [x86_64|i686]...: programs that freeze, lose results or don't end when Wine's locks
# are wrong (sp-exitwait, sp-closewalk, sp-classrace, sp-svcwait, sp-late, sp-soundfirst, sp-memnumbers, sp-memback, sp-memcopy, sp-regsave, sp-badresult, sp-dying, sp-poolhang, sp-poolshort, sp-exitrace, sp-exitmix, sp-killending, sp-killquery, sp-noconnect, sp-concvector, sp-cxxerror, sp-winstorm, sp-kernstorm, sp-memstorm, sp-appstorm,
# sp-netstorm, sp-drvstorm, sp-soundstorm, sp-procstorm, sp-libstorm, sp-sysstorm), in a throwaway prefix with the null graphics driver, so nothing shows up on the screen, and with
# silence as the only sound. Needs mingw-w64, and clang with lld for sp-cxxerror. Exit code 0 = all fine. Works on linux too (wine-linux.yml).
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WINE="$1/bin/wine"; SERVER="$1/bin/wineserver"; SECONDS_EACH="${2:-30}"; shift; [ $# -gt 0 ] && shift
[ $# -gt 0 ] || set -- x86_64
[ -x "$WINE" ] || { echo "no Wine in ${WINE%/bin/wine}"; exit 2; }
TMP="$(mktemp -d)"; export WINEPREFIX="$TMP/prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
[ "$(uname)" != Darwin ] || export DYLD_FALLBACK_LIBRARY_PATH="${WINE%/bin/wine}/lib"
trap '"$SERVER" -k 2>/dev/null; "$SERVER" -w 2>/dev/null; rm -rf "$TMP"' EXIT
failed=0
# every wine on macos: a program that watches a folder never hears of a change, wineserver can only do that with linux's inotify
kern=(); [ "$(uname)" != Darwin ] || { kern=(-dirwatch); echo "note: watching a folder doesn't work on macos, not tested"; }
ddk=()   # the driver headers include each other without their folder
while read -r dir; do [ -d "$dir/ddk" ] && ddk+=("-I$dir/ddk"); done < <(x86_64-w64-mingw32-gcc -E -Wp,-v -xc /dev/null 2>&1 >/dev/null)

# no window for a slow first start either
WINEDLLOVERRIDES="$WINEDLLOVERRIDES;winemac.drv,winex11.drv=" "$WINE" wineboot -i
managers="$("$WINE" tasklist | tr -d '\r' | grep -c '^services.exe')"   # two of them wait for each other
[ "$managers" = 1 ] || { echo "BAD   wineboot -i left $managers service managers running, not one"; failed=1; }
"$SERVER" -w
"$WINE" reg add 'HKCU\Software\Wine\Drivers' /v Graphics /d null /f >/dev/null || { echo "the prefix does not work"; exit 2; }
# a program that crashes would wait for a click on a window that nobody sees, and say nothing about where
"$WINE" reg add 'HKCU\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0 /f >/dev/null
"$SERVER" -k; "$SERVER" -w  # explorer would keep the old driver

where_stuck() { # on a mac: what the wineserver and the last program of this prefix are waiting for
  [ "$(uname)" = Darwin ] && command -v sample > /dev/null || return 0
  local p; for p in $(pgrep -x wineserver | tail -1) $pid; do
    sample "$p" 1 -mayDie -file "$TMP/sample" > /dev/null 2>&1 || sudo -n sample "$p" 1 -mayDie -file "$TMP/sample" > /dev/null 2>&1 || continue
    echo "      --- process $p"; sed -n '/^Call graph/,/^Total number/p' "$TMP/sample" | cut -c1-170 | head -130 | sed 's/^/      /'
  done
}
run() { # <program> <args>...
  local out="$TMP/out" rc pid left=$((SECONDS_EACH + ${STORM_PATIENCE:-120}))
  "$WINE" "$@" > "$out" 2> "$TMP/err" & pid=$!
  while kill -0 $pid 2>/dev/null && [ $left -gt 0 ]; do sleep 1; left=$((left - 1)); done
  if [ $left = 0 ]; then echo "      no end in sight, killed"; where_stuck; "$SERVER" -k9; sleep 1; kill -9 $pid 2>/dev/null; fi   # the server itself can be the one that hangs
  wait $pid 2>/dev/null; rc=$?
  if [ $rc = 0 ]; then echo "ok    ${1##*/} (${1%/*}) ${*:2}" | sed "s|$TMP/||"
  else failed=$((failed + 1)); echo "BAD   ${1##*/} ${*:2}: exit code $rc"; grep -a 'Unhandled' "$TMP/err" | head -5 | sed 's/^/      /'; [ -s "$out" ] || grep -av 'fixme' "$TMP/err" | tail -5 | sed 's/^/      /'; tr -d '\r' < "$out" | sed 's/^/      /' | head -60; fi
}
for arch in "$@"; do
  mkdir "$TMP/$arch"; cd "$TMP/$arch" || exit 2
  cc() { "$arch-w64-mingw32-gcc" -O2 -Wall -static "$@" || { echo "can't build $2"; exit 2; }; }
  cc -o sp-exitwait.exe "$HERE/sp-exitwait.c"
  cc -shared -DSP_DLL -o sp-exitwait.dll "$HERE/sp-exitwait.c" -lsynchronization
  cc -o sp-closewalk.exe "$HERE/sp-closewalk.c"
  cc -o sp-classrace.exe "$HERE/sp-classrace.c" -lgdi32 -lusp10
  cc -o sp-winstorm.exe "$HERE/sp-winstorm.c" -lgdi32
  cc -o sp-kernstorm.exe "$HERE/sp-kernstorm.c" -lws2_32 -lsynchronization
  cc -o sp-memstorm.exe "$HERE/sp-memstorm.c" -lversion
  cc -o sp-appstorm.exe "$HERE/sp-appstorm.c" -lws2_32 -liphlpapi -lwinhttp -lwininet -lcrypt32 -lbcrypt -lole32 -loleaut32 -luuid \
    -lwbemuuid -lwindowscodecs -lshell32 -lshlwapi -lsetupapi -lversion -ladvapi32 -luser32 -lgdi32 -lpdh -lwinmm -lrpcrt4 -lsecur32
  cc -o sp-netstorm.exe "$HERE/sp-netstorm.c" -lws2_32 -lmswsock
  cc -o sp-svcwait.exe "$HERE/sp-svcwait.c" -ladvapi32
  cc -o sp-late.exe "$HERE/sp-late.c" -lwinmm -lsynchronization
  cc -o sp-soundfirst.exe "$HERE/sp-soundfirst.c"
  cc -o sp-memnumbers.exe "$HERE/sp-memnumbers.c"
  cc -o sp-memback.exe "$HERE/sp-memback.c" -lws2_32
  cc -o sp-memcopy.exe "$HERE/sp-memcopy.c"
  cc -o sp-regsave.exe "$HERE/sp-regsave.c" -ladvapi32
  cc -Wno-incompatible-pointer-types -std=gnu11 -o sp-badresult.exe "$HERE/sp-badresult.c" -lntdll
  cc -o sp-dying.exe "$HERE/sp-dying.c"
  cc -o sp-poolhang.exe "$HERE/sp-poolhang.c"
  cc -o sp-poolshort.exe "$HERE/sp-poolshort.c"
  cc -o sp-exitrace.exe "$HERE/sp-exitrace.c"
  cc -o sp-killending.exe "$HERE/sp-killending.c"
  cc -o sp-killquery.exe "$HERE/sp-killquery.c"
  cc -o sp-noconnect.exe "$HERE/sp-noconnect.c" -lwinhttp -lws2_32
  cc -o sp-exitmix.exe "$HERE/sp-exitmix.c" -lws2_32 -lgdi32 -luser32
  [ "$arch" = i686 ] || cc -o sp-concvector.exe "$HERE/sp-concvector.c"
  cxx=()   # the tables of a microsoft compiler, mingw makes others
  if command -v clang >/dev/null && command -v lld-link >/dev/null; then
    libs="$("$arch-w64-mingw32-gcc" -print-file-name=libkernel32.a)"; libs="${libs%/*}"
    clang --target="$arch-pc-windows-msvc" -Wall -fms-compatibility-version=19.20 -O1 -fexceptions -fcxx-exceptions -c -o sp-cxxerror.obj "$HERE/sp-cxxerror.cpp" &&
      lld-link /nologo /subsystem:console /entry:mainCRTStartup /safeseh:no /out:sp-cxxerror.exe sp-cxxerror.obj "$libs/libkernel32.a" "$libs/libmsvcrt.a" ||
      { echo "can't build sp-cxxerror.exe"; exit 2; }
    cxx=(sp-cxxerror.exe)
  else echo "note: no clang and lld-link, sp-cxxerror not tested"; fi
  cc -o sp-drvstorm.exe "$HERE/sp-drvstorm.c" -ladvapi32
  cc -o sp-soundstorm.exe "$HERE/sp-soundstorm.c" -lole32 -loleaut32 -luuid -ldsound -lwinmm -ldxguid
  cc -o sp-procstorm.exe "$HERE/sp-procstorm.c" -ldbghelp -luser32
  cc -o sp-libstorm.exe "$HERE/sp-libstorm.c" -lws2_32 -lwinhttp -lmfplat -lmfuuid -lgdiplus -limm32 -lcrypt32 -lole32 -luuid -luser32 -lgdi32 -ladvapi32
  cc -o sp-sysstorm.exe "$HERE/sp-sysstorm.c" -lbcrypt -lcrypt32 -lwintrust -liphlpapi -lsetupapi -lole32 -loleaut32 -luuid -lwbemuuid -lshell32 -lversion -lpowrprof -lavrt -lws2_32 -ladvapi32 -lshlwapi -lwininet -lsecur32
  x86_64-w64-mingw32-gcc -O2 -Wall -DSP_SYS "${ddk[@]}" -nostdlib -Wl,--dynamicbase -Wl,--subsystem,native -Wl,-e,DriverEntry \
    -o sp-drvstorm.sys "$HERE/sp-drvstorm.c" -lntoskrnl || { echo "can't build the driver"; exit 2; }
  if [ -n "${STORM_ONLY:-}" ]; then   # "<program> <threads> <ops> <first seed> <rounds>": the same storm again and again
    read -r name threads which first rounds <<< "$STORM_ONLY"
    for ((seed = first; seed < first + rounds; seed++)); do run "$TMP/$arch/$name.exe" "$SECONDS_EACH" "$threads" "$seed" "$which"; done
    continue
  fi
  run "$TMP/$arch/sp-exitwait.exe" 1
  run "$TMP/$arch/sp-closewalk.exe"
  run "$TMP/$arch/sp-classrace.exe" 300
  run "$TMP/$arch/sp-svcwait.exe" 6
  run "$TMP/$arch/sp-late.exe" 40; grep late "$TMP/out" | tr -d '\r' | sed 's/^/      /'   # numbers to look at, a busy machine is late too
  run "$TMP/$arch/sp-soundfirst.exe" 40
  run "$TMP/$arch/sp-memnumbers.exe"
  run "$TMP/$arch/sp-memback.exe" 2
  run "$TMP/$arch/sp-memcopy.exe" quick
  run "$TMP/$arch/sp-regsave.exe" write; "$SERVER" -k; "$SERVER" -w; run "$TMP/$arch/sp-regsave.exe" check   # saved and read again
  run "$TMP/$arch/sp-badresult.exe"
  run "$TMP/$arch/sp-dying.exe" 60
  run "$TMP/$arch/sp-poolhang.exe" 300
  run "$TMP/$arch/sp-poolshort.exe" 21
  run "$TMP/$arch/sp-exitrace.exe" 200
  run "$TMP/$arch/sp-exitmix.exe" 200
  run "$TMP/$arch/sp-killending.exe" 5000
  run "$TMP/$arch/sp-killquery.exe" 20
  run "$TMP/$arch/sp-noconnect.exe"
  [ "$arch" = i686 ] || run "$TMP/$arch/sp-concvector.exe"
  for exe in ${cxx[@]+"${cxx[@]}"}; do run "$TMP/$arch/$exe"; done
  for seed in 1 2; do
    run "$TMP/$arch/sp-winstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-kernstorm.exe" "$SECONDS_EACH" 6 $seed ${kern[@]+"${kern[@]}"}
    run "$TMP/$arch/sp-memstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-appstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-netstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-drvstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-soundstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-procstorm.exe" "$SECONDS_EACH" 4 $seed
    run "$TMP/$arch/sp-libstorm.exe" "$SECONDS_EACH" 6 $seed
    run "$TMP/$arch/sp-sysstorm.exe" "$SECONDS_EACH" 6 $seed
  done
done
[ $failed = 0 ] && echo "all fine" || { echo "$failed failed"; exit 1; }
