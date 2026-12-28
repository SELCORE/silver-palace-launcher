#!/bin/bash
# Packs the redist folder of Apple's GPTK disk image, unmodified, with Apple's License.rtf, and publishes it as the
# d3dmetal-<version> release of this repo. Apple's GPTK license (2A(iii), 2C) allows non-commercial distribution of
# the whole D3DMetal.framework and the redist files; this script refuses a disk image whose license lacks that clause.
#   runtime/release-d3dmetal-mac.sh "<Evaluation environment for Windows games ....dmg>" [--dry-run]
# Prints the SHA-256 values to put into silverctl/config.sh (D3DMETAL_SHA256, D3DMETAL_LICENSE_SHA256, D3DMETAL_MB).
set -euo pipefail
fail() { echo "error: $*" >&2; exit 1; }
DMG="${1:-}"; DRY="${2:-}"
[ -f "$DMG" ] || fail "no disk image: $DMG"
MNT="$(mktemp -d)"; WORK="$(mktemp -d)"
trap 'hdiutil detach "$MNT" >/dev/null 2>&1 || true; rm -rf "$WORK"' EXIT
hdiutil attach -nobrowse -readonly -mountpoint "$MNT" "$DMG" >/dev/null
FW="$MNT/redist/lib/external/D3DMetal.framework"
[ -d "$FW" ] || fail "redist/lib/external/D3DMetal.framework not found"
codesign -v -R="anchor apple" "$FW" || fail "D3DMetal.framework is not signed by Apple"
VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$FW/Versions/A/Resources/Info.plist")"
LIC="$(find "$MNT" -maxdepth 2 -name 'License.rtf' | head -n 1 || true)"
[ -n "$LIC" ] || fail "License.rtf not found in the disk image"
[ -n "$(textutil -convert txt -stdout "$LIC" | tr '\n' ' ' | grep "distribute the Apple Software solely for non-commercial purposes")" ] ||
  fail "this license has no non-commercial distribution clause: do not publish"
[ -n "$(textutil -convert txt -stdout "$LIC" | tr '\n' ' ' | grep "the Framework in its entirety or any part of the Redistributables may be distributed separately")" ] ||
  fail "this license does not allow distributing the framework separately: do not publish"
TAG="d3dmetal-$VER"; NAME="gptk-$VER-redist.tar.xz"
mkdir -p "$WORK/pkg"
ditto "$MNT/redist" "$WORK/pkg/redist"          # keeps symlinks, signatures and every file as Apple ships them
cp "$LIC" "$WORK/pkg/License.rtf"
ACK="$(find "$MNT" -maxdepth 2 -name 'Acknowledgements.rtf' | head -n 1 || true)"; [ -n "$ACK" ] && cp "$ACK" "$WORK/pkg/"
codesign -v -R="anchor apple" "$WORK/pkg/redist/lib/external/D3DMetal.framework" || fail "copy changed the framework"
COPYFILE_DISABLE=1 tar --no-xattrs -C "$WORK/pkg" -cJf "$WORK/$NAME" .
cp "$LIC" "$WORK/License.rtf"
A="$(shasum -a 256 "$WORK/$NAME" | cut -d' ' -f1)"; L="$(shasum -a 256 "$WORK/License.rtf" | cut -d' ' -f1)"
MB=$(( ($(stat -f%z "$WORK/$NAME") + 1048575) / 1048576 ))
echo "version $VER  tag $TAG"
echo "D3DMETAL_TAG=\"$TAG\""
echo "D3DMETAL_ARCHIVE=\"$NAME\""
echo "D3DMETAL_SHA256=\"$A\""
echo "D3DMETAL_LICENSE_SHA256=\"$L\""
echo "D3DMETAL_MB=$MB"
[ "$DRY" = --dry-run ] && { echo "dry run: nothing published"; exit 0; }
if gh release view "$TAG" >/dev/null 2>&1; then fail "release $TAG already exists on GitHub"; fi
gh release create "$TAG" "$WORK/$NAME" "$WORK/License.rtf" --target "$(git rev-parse HEAD)" --prerelease \
  --title "D3DMetal $VER (Apple GPTK redist)" \
  --notes "apple's GPTK $VER redist folder, unmodified, + apple's License.rtf. shared free of charge as that license allows (2A(iii), 2C). the launcher downloads it only after you agree to the license. copyright apple inc."
echo "Published: $(gh release view "$TAG" --json url --jq .url)"
