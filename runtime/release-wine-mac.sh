#!/bin/bash
# Publishes a Silver Wine release from this Mac. Silver Wine is built on the maintainer's MacBook, not in
# GitHub Actions (.github/workflows/wine.yml is only a manual fallback).
#   runtime/release-wine-mac.sh wine-sp3              build with runtime/build-wine.sh all, then publish
#   runtime/release-wine-mac.sh wine-sp3 --no-build   publish the tarball already in $WORK/out
# The tag's revision (sp3 for wine-sp3) must be the default SILVER_REV in runtime/build-wine.sh. The script checks
# that the tree is clean and pushed, builds (niced) unless --no-build, checks the package (sha256, marker revision,
# required files, no home folder paths left), then creates the tag at HEAD and a prerelease with
# silver-wine-*-<rev>.tar.xz and its .sha256. The build's progress also goes to ~/silver-wine-build/build-<rev>.log
# (follow it from another Terminal window with tail -F); the long steps write their full output to $WORK/*.log,
# Wine's compiler output to $WORK/build.log.
# Env: WORK (default $HOME/silver-wine-build/work, no spaces).
# Needs: Xcode (when xcode-select points at the command line tools, the build uses /Applications/Xcode.app),
# Homebrew, gh (brew install gh; gh auth login).
set -euo pipefail
cd "$(dirname "$0")/.."
TAG="${1:-}"
MODE="${2:-}"
fail() { echo "release-wine-mac: $*" >&2; exit 1; }
[[ "$TAG" =~ ^wine-(sp[0-9]+)$ ]] || fail "usage: runtime/release-wine-mac.sh wine-spN [--no-build]"
REV="${BASH_REMATCH[1]}"
case "$MODE" in "" | --no-build) ;; *) fail "unknown option: $MODE" ;; esac
[ "$(uname -s)" = Darwin ] || fail "run this on the Mac"
command -v gh >/dev/null || fail "gh is missing: brew install gh, then gh auth login"
gh auth status >/dev/null 2>&1 || fail "gh is not signed in: gh auth login"
grep -q "^SILVER_REV=\"\${SILVER_REV:-$REV}\"" runtime/build-wine.sh ||
  fail "the default SILVER_REV in runtime/build-wine.sh is not $REV: bump it, commit and push first"
[ -z "$(git status --porcelain)" ] || fail "the working tree has uncommitted changes"
branch="$(git rev-parse --abbrev-ref HEAD)"
git fetch -q origin "$branch"
[ "$(git rev-parse HEAD)" = "$(git rev-parse FETCH_HEAD)" ] || fail "HEAD differs from origin/$branch: push or pull first"
[ -z "$(git ls-remote --tags origin "refs/tags/$TAG")" ] || fail "tag $TAG already exists on GitHub"
if gh release view "$TAG" >/dev/null 2>&1; then fail "release $TAG already exists on GitHub"; fi

export WORK="${WORK:-$HOME/silver-wine-build/work}"
unset SILVER_REV KEEP_BUILD_PATHS   # the release uses the script's revision and scrubs build paths
if [ "$MODE" != --no-build ]; then
  if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ] &&
     [[ "$(xcode-select -p 2>/dev/null)" == /Library/Developer/CommandLineTools* ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # the DXMT build needs Xcode's Metal toolchain
  fi
  log="$HOME/silver-wine-build/build-$REV.log"
  mkdir -p "${log%/*}"
  echo "==> Building Silver Wine $REV from $(git rev-parse --short HEAD) ($branch) in $WORK"
  echo "    progress: $log; full step output: $WORK/*.log"
  nice -n 10 runtime/build-wine.sh all 2>&1 | tee "$log"
fi

shopt -s nullglob
tarballs=("$WORK"/out/silver-wine-cx*-dxmt*-"$REV".tar.xz)
[ "${#tarballs[@]}" = 1 ] || fail "expected one silver-wine-*-$REV.tar.xz in $WORK/out, found ${#tarballs[@]}"
t="${tarballs[0]}"
name="$(basename "$t")"
[[ "$name" =~ ^silver-wine-cx([0-9.]+)-dxmt([0-9.]+)-$REV\.tar\.xz$ ]] || fail "unexpected file name: $name"
cx="${BASH_REMATCH[1]}"
dxmt="${BASH_REMATCH[2]}"
[ -f "$t.sha256" ] || fail "$name.sha256 is missing"
(cd "$(dirname "$t")" && shasum -a 256 -c "$name.sha256" >/dev/null) || fail "$name does not match its .sha256"

echo "==> Checking $name"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tar -xJOf "$t" wine/.silver-wine | grep -qx "rev=$REV" || fail "wine/.silver-wine in the package does not say rev=$REV"
tar -tJf "$t" > "$tmp/files.txt"
for f in bin/wine bin/wineserver lib/wine/x86_64-windows/ntoskrnl.exe lib/wine/x86_64-windows/lsass.exe \
         lib/wine/x86_64-windows/kernel32.dll lib/wine/x86_64-unix/winemetal.so \
         share/wine/azur-engine.env .silver-wine; do
  grep -qx "wine/$f" "$tmp/files.txt" || fail "missing in package: wine/$f"
done
# Counted, not grep -q: that stops at the first match, tar then fails on the closed pipe, and pipefail
# turns the match into "nothing found" (GNU grep does the same with -c when its output is /dev/null).
leaks="$(tar -xJOf "$t" | LC_ALL=C grep -c -a -F "$HOME/" || true)"
[ "$leaks" = 0 ] || fail "the package still contains paths under $HOME: rebuild without KEEP_BUILD_PATHS"

sha="$(cut -d' ' -f1 "$t.sha256")"
cat > "$tmp/notes.md" <<EOF
Wine runtime for Silver Palace Launcher (macOS, Apple Silicon), built on a Mac with runtime/build-wine.sh from commit $(git rev-parse --short HEAD).

Contents: CrossOver $cx source with the Azur runtime patches, DXMT $dxmt, the ACE kernel support patches built in (no separate ACE module), and Silver Palace engine defaults. A hidden, minimized or covered game window draws at most 60 frames a second (WINE_SILVER_HIDDEN_FPS sets the rate, 0 turns it off). The tpshell workaround is off unless WINE_SILVER_TPSHELL=1. Sources, patches and checksums are listed in wine/SOURCES.txt inside the tarball.

sha256 of $name: \`$sha\`
EOF
echo "==> Publishing $TAG"
gh release create "$TAG" "$t" "$t.sha256" --target "$(git rev-parse HEAD)" --prerelease \
  --title "Silver Wine $REV" --notes-file "$tmp/notes.md"
git fetch -q origin "refs/tags/$TAG:refs/tags/$TAG"
echo "sha256 $sha  $name"
echo "Published: $(gh release view "$TAG" --json url --jq .url)"
