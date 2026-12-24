#!/bin/bash
# A new arm64 Wine must keep the DX12 shader store when its vulkan driver is the same file, and never when it isn't.
# Real install-runtime with tiny fake Wine packages, temp folders, no Wine, no game.
#   test/arm64-shader-store.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/데이터 폴더" PATH="$T/bin:$PATH"; mkdir -p "$HOME" "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\nexit 0\n' > "$T/bin/xattr"; chmod +x "$T/bin/"*
fi
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
W="$SILVER_HOME/wine"; K="$SILVER_HOME/cache/kosmickrisp"; D=lib/external/libvulkan_kosmickrisp.dylib
pkg() { # <name> <arm64|x86_64> <driver text, - for none>
  local d="$T/p/$1"; mkdir -p "$d/wine/bin" "$d/wine/lib/external"
  printf '#!/bin/bash\nexit 0\n' > "$d/wine/bin/wine"; cp "$d/wine/bin/wine" "$d/wine/bin/wineserver"; chmod +x "$d/wine/bin/"*
  printf 'name=%s\narch=%s\n' "$1" "$2" > "$d/wine/.silver-wine"
  [ "$3" = - ] || printf '%s' "$3" > "$d/wine/$D"
  tar -cJf "$T/$1.tar.xz" -C "$d" wine
}
pkg a1 arm64 "driver one"; pkg a2 arm64 "driver one"; pkg a3 arm64 "driver two"; pkg a4 arm64 "driver onE"; pkg none arm64 -; pkg empty arm64 ""; pkg empty2 arm64 ""; pkg std x86_64 -
inst() { /bin/bash "$CTL" install-runtime --from "$T/$1.tar.xz" > "$T/out" 2>&1; }
fill() { mkdir -p "$K/mesa_shader_cache"; echo shaders > "$K/mesa_shader_cache/x"; }
st() { echo "$(cat "$W/.silver-runtime" 2>/dev/null) $([ -f "$K/mesa_shader_cache/x" ] && echo kept || echo gone)$([ -e "$K.old" ] && echo ' leftover')"; }
from() { rm -rf "${SILVER_HOME:?}"; mkdir -p "$SILVER_HOME"; inst "$1"; fill; }

echo "== install"
from a1; ok "start" "$(st)" "a1 kept"
inst a2; ok "same driver: kept" "$(st)" "a2 kept"
inst a2; ok "same Wine again: kept" "$(st)" "a2 kept"
inst a3; ok "other driver: gone" "$(st)" "a3 gone"
from a1; inst a4; ok "one byte differs, same size: gone" "$(st)" "a4 gone"
from a1; inst none; ok "new Wine has no driver: gone" "$(st)" "none gone"
from none; inst a1; ok "old Wine had no driver: gone" "$(st)" "a1 gone"
from empty; inst empty2; ok "both drivers empty: gone" "$(st)" "empty2 gone"
from a1; inst std; ok "to the normal Wine: gone" "$(st)" "std gone"
fill; inst a1; ok "from the normal Wine: gone" "$(st)" "a1 gone"
from a1; rm -rf "$K"; inst a2; ok "no store yet: fine" "$(st)" "a2 gone"
from a1; mkdir -p "$K.old/junk"; inst a3; ok "leftover from a stopped install is cleaned" "$(st)" "a3 gone"
from a1; mkdir "$T/other"; rm -rf "$K"; ln -s "$T/other" "$K"; fill; inst a2; ok "store is a link, same driver: kept" "$(st)" "a2 kept"
inst a3; ok "store is a link, other driver: gone" "$(st)" "a3 gone"

echo "== broken on purpose"
from a1; head -c 200 "$T/a3.tar.xz" > "$T/cut.tar.xz"; inst cut; ok "package cut short: nothing changes" "$(st)" "a1 kept"
if [ "$(id -u)" != 0 ]; then from a1; chmod 000 "$W/$D"; inst a2; ok "old driver can't be read: gone" "$(st)" "a2 gone"; fi
# the swap itself fails: the old Wine stays, so its store has to stay too
real="$(command -v mv)"
for part in "*/wine\\ */.runtime-old:old Wine can't be moved away" "*/x/wine\\ *:new Wine can't be moved in"; do
  from a1; printf '#!/bin/bash\ncase "$*" in %s) exit 1 ;; esac\nexec %s "$@"\n' "${part%%:*}" "$real" > "$T/bin/mv"; chmod +x "$T/bin/mv"; hash -r
  inst a3; rm -f "$T/bin/mv"; hash -r; ok "${part#*:}: old Wine and its store both stay" "$(st)" "a1 kept"
done
# killed at each file command of the swap: the new driver must never sit next to the old store
bad=0 kills=0 lost=0
for want in a2 a3; do for cmd in mv rm; do for n in 1 2 3 4 5 6 7 8; do
  from a1; echo 0 > "$T/n"; real="$(command -v $cmd)"
  printf '#!/bin/bash\ncase "$*" in *kosmickrisp*|*/wine\\ *|*/wine|*.runtime-*) n=$(($(cat "%s") + 1)); echo $n > "%s"; [ $n != %s ] || { kill -9 $PPID; exit 1; } ;; esac\nexec %s "$@"\n' "$T/n" "$T/n" "$n" "$real" > "$T/bin/$cmd"; chmod +x "$T/bin/$cmd"
  inst "$want" 2>/dev/null; [ "$(cat "$T/n")" -lt "$n" ] || kills=$((kills + 1)); "$real" -f "$T/bin/$cmd" 2>/dev/null || rm -f "$T/bin/$cmd"; hash -r
  [ ! -e "$T/bin/$cmd" ] || /bin/rm -f "$T/bin/$cmd"
  now="$(st)"; case "$want $now" in "a3 a3 kept"*) bad=$((bad + 1)); echo "    $cmd $n: $now" ;; a2*gone*) lost=$((lost + 1)); echo "    $cmd $n: $now" ;; esac
  inst "$want"; now="$(st)"; case "$want $now" in "a3 a3 gone"|"a2 a2 kept") ;; *) bad=$((bad + 1)); echo "    $cmd $n, again: $now" ;; esac
done; done; done 2>/dev/null
ok "killed halfway ($kills kills): old store never next to a new driver, next install is clean" "$bad" 0
ok "killed halfway, same driver: store never lost" "$lost" 0
ok "the kills really happened" "$([ $kills -ge 12 ] && echo yes || echo "$kills")" yes
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
