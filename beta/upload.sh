#!/bin/bash
# put beta files on the beta server and update the list the beta app reads (manifest.json).
#   beta/upload.sh app <BetaSilverPalaceLauncher.zip> <version> [notes.md]   the beta app's in-app update (zip from make-dmg.sh),
#                                                                    notes = what the update window shows, normally beta/notes/<version>/en.md
#   beta/upload.sh wine <standard|lite|arm64> <silver-wine-....tar.xz>
#   beta/upload.sh notes <folder>                                    en.md ko.md ja.md ... for the discord post (after app)
#   beta/upload.sh show                                              print the manifest
# the beta app takes the newest version listed; a beta wine listed here replaces the normal one in the beta app
# for that kind of wine. nothing goes to github.
source "$(dirname "$0")/common.sh"
M="$STATE/manifest.json"
[ -f "$M" ] || echo '{"app": {}, "wine": {}}' > "$M"
put_file() { # <local file> <name on the server>
  local sz; sz="$(stat -f%z "$1")"
  [ "$sz" -le $((300 * 1048576)) ] || die "$(basename "$1") is over 300 MiB, wrangler can't upload it in one go"
  wr r2 object put "$BUCKET/files/$2" --file "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")" --remote   # wrangler runs in beta/, a relative path is not there
}
put_manifest() { wr r2 object put "$BUCKET/manifest.json" --file "$M" --content-type application/json --remote; }
edit() { python3 -I - "$M" "$@" <<'PY'
import json, sys
path, part, key = sys.argv[1], sys.argv[2], sys.argv[3]
fields = dict(a.split('=', 1) for a in sys.argv[4:])
m = json.load(open(path))
if part == 'app':
    m['app'] = fields
else:
    m.setdefault('wine', {})[key] = fields
json.dump(m, open(path, 'w'), indent=2)
PY
}
case "${1:-}" in
  app)
    f="${2:-}"; v="${3:-}"; n="${4:-$(dirname "$0")/notes/$v/en.md}"; [ -f "$f" ] && [[ "$v" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] || die "usage: upload.sh app <zip> <version> [notes.md]"
    [ -s "$n" ] || die "no notes in $n, the update window would be empty"
    unzip -l "$f" | grep -q "Beta Silver Palace Launcher.app/Contents/Info.plist" || die "that zip has no Beta Silver Palace Launcher.app at the top"
    put_file "$f" "BetaSilverPalaceLauncher-$v.zip"
    edit app - version="$v" sha256="$(sha256 "$f")" notes="$(cat "$n")"; put_manifest ;;
  wine)
    k="${2:-}"; f="${3:-}"; case "$k" in standard|lite|arm64) ;; *) die "kind: standard, lite or arm64" ;; esac
    [ -f "$f" ] || die "usage: upload.sh wine <kind> <tar.xz>"
    n="$(basename "$f" .tar.xz)"; [[ "$n" =~ ^silver-wine-[A-Za-z0-9._-]+$ ]] || die "file name must be silver-wine-....tar.xz"
    put_file "$f" "$n.tar.xz"
    edit wine "$k" name="$n" sha256="$(sha256 "$f")" mb="$(( $(stat -f%z "$f") / 1000000 ))"; put_manifest ;;
  notes)   # per-language notes for the discord post: a folder with en.md ko.md ja.md ... (only the current app version)
    d="${2:-}"; [ -d "$d" ] || die "usage: upload.sh notes <folder with en.md, ko.md, ...>"
    python3 -I - "$M" "$d" <<'PY' || die "could not read the notes"
import json, os, sys
m = json.load(open(sys.argv[1])); d = sys.argv[2]
langs = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "de", "fr", "es", "pt-BR", "ru", "th", "id"]
l = {k: open(os.path.join(d, k + ".md")).read().strip() for k in langs if os.path.isfile(os.path.join(d, k + ".md"))}
if not l: sys.exit("no <lang>.md files")
m.setdefault("app", {})["l10n"] = l
json.dump(m, open(sys.argv[1], "w"), indent=2, ensure_ascii=False)
print("notes for:", " ".join(l))
PY
    put_manifest ;;
  show) cat "$M" ;;
  *) sed -n '2,9p' "$0"; exit 1 ;;
esac
