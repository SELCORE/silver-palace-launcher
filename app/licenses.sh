#!/bin/bash
# The license texts that go into the app (Settings > General > open source licenses):  app/licenses.sh <output dir>
# build-app.sh runs it. A license file in the repo that is not in the list below stops the build, so code from someone
# else can't ship without its text. "1-Name.txt" shows up as "Name", in this order.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?output dir}"
LIST="LICENSE|1-Silver Palace Launcher
app/fsrmfx/amd/LICENSE.md|3-AMD FidelityFX SDK
licenses/mingw-w64-runtime.txt|4-MinGW-w64 runtime
licenses/winpthreads.txt|5-winpthreads"
# markdown to plain text: a table row becomes a name with its cells under it, [text](https://...) becomes text (https://...)
plain() {
  sed -E -e 's/\[([^]]*)\]\((https?:[^)]*)\)/\1 (\2)/g' -e 's/\[([^]]*)\]\([^)]*\)/\1/g' -e 's/\*\*|`//g' -e 's/^#+ //' "$1" |
    awk '!/^\|/ { n = 0; print; next }
      n++ < 2 { next }
      { sub(/^\| */, ""); sub(/ *\|$/, ""); c = split($0, a, / *\| */); print a[1]; for (i = 2; i <= c; i++) print "    " a[i]; print "" }'
}
mkdir -p "$OUT"
while IFS= read -r f; do
  case "$LIST" in *"$f|"*) ;; *) echo "licenses: $f is not in app/licenses.sh, so its text would be missing in the app" >&2; exit 1 ;; esac
done < <(find app licenses -type f \( -iname '*license*' -o -iname '*licence*' -o -iname 'copying*' -o -path 'licenses/*' \) ! -name '*.swift' ! -name '*.sh')
while IFS='|' read -r f name; do
  [ -s "$f" ] || { echo "licenses: $f is missing or empty" >&2; exit 1; }
  cp "$f" "$OUT/$name.txt"
done <<< "$LIST"
plain THIRD_PARTY_NOTICES.md > "$OUT/2-Third-party notices.txt"
