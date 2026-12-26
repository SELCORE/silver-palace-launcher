#!/bin/bash
# silverctl.sh with its parts (silverctl/*.sh) pasted in, for tests that change a line or leave the last one out.
#   test/one-file.sh [<silverctl.sh>] [--lib]     --lib: without the last line, so it can be sourced for its functions
# an older silverctl.sh that is still one file comes out as it is, so CTL=<old version> keeps working in every test.
set -uo pipefail
ctl="$(cd "$(dirname "$0")/.." && pwd)/silverctl.sh"; lib=0
for a in "$@"; do case "$a" in --lib) lib=1 ;; *) ctl="$a" ;; esac; done
case "$ctl" in */*) dir="${ctl%/*}" ;; *) dir=. ;; esac
skip=0
while IFS= read -r l || [ -n "$l" ]; do
  case "$l" in
    'for part in $SILVER_PARTS; do') skip=1; eval "$parts"
      for p in $SILVER_PARTS; do cat "$dir/silverctl/$p.sh" || exit 1; done; continue ;;
    'SILVER_PARTS="'*) parts="$l"; more=1 ;;
    'main "$@"') [ $lib = 0 ] || continue ;;
    *) [ "${more:-0}" = 0 ] || parts="$parts $l" ;;
  esac
  case "$l" in *'"') more=0 ;; esac
  if [ $skip = 1 ]; then case "$l" in "done") skip=0 ;; esac; continue; fi
  printf '%s\n' "$l"
done < "$ctl"
