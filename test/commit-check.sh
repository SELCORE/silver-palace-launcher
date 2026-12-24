#!/bin/bash
# What went wrong in pushed commits before: a cloud machine's own git identity as the author, tool trailers in the
# message, a mac's local host name as the email, messages that are not in english.
#   test/commit-check.sh [range]      default: everything that is not on origin/main yet
# .githooks/pre-push runs it before a push:  git config core.hooksPath .githooks
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
range="${1:-origin/main..HEAD}"
list="$(git log --format='%h%x09%an <%ae>%x09%cn <%ce>' "$range")" || exit 1
bad=0
say_bad() { echo "$1: $2"; bad=$((bad + 1)); }
while IFS=$'\t' read -r h author committer; do
  [ -n "$h" ] || continue
  case "$h" in a0c77ba*) continue ;; esac   # an old beta commit, already pushed. it never reaches main, releases are squashed
  case "$author $committer" in
    *[Cc]laude*|*anthropic*|*[Cc]hat[Gg][Pp][Tt]*|*openai*) say_bad "$h" "author is a tool ($author, $committer). git config user.name / user.email, then commit again" ;;
    *.local\>*|*"<root@"*) say_bad "$h" "email is a machine's own name ($author, $committer)" ;;
  esac
  msg="$(git log -1 --format=%B "$h")"
  if grep -iE '^(co-authored-by:.*(claude|anthropic)|claude-session:)|generated (with|by) \[?claude' >/dev/null <<< "$msg"; then say_bad "$h" "tool trailer in the message"; fi
  if perl -CS -ne '$f = 1 if /[\x{AC00}-\x{D7A3}\x{3040}-\x{30FF}\x{4E00}-\x{9FFF}]/; END { exit !$f }' <<< "$msg"; then say_bad "$h" "commit messages are in english here"; fi
done <<< "$list"
[ "$bad" = 0 ] || { echo "$bad problem(s) in $range"; exit 1; }
echo "ok: $(grep -c . <<< "$list" || true) commits in $range"
