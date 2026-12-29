#!/bin/bash
# beta codes. only the sha256 of a code is stored (cloudflare kv + ~/.silver-beta/codes.tsv).
#   beta/codes.sh add <name>     make a code for one tester and print it once (send it to them privately)
#   beta/codes.sh off <name>     switch that tester's code off (works within a minute)
#   beta/codes.sh on <name>      switch it back on
#   beta/codes.sh list           names and on/off
source "$(dirname "$0")/common.sh"
T="$STATE/codes.tsv"; touch "$T"; chmod 600 "$T"
put() { # <hash> <name> <off true|false>
  wr kv key put --namespace-id="$(kv_id)" --remote "$1" "{\"name\":\"$2\",\"off\":$3}" >/dev/null
}
case "${1:-}" in
  add)
    n="${2:-}"; [[ "$n" =~ ^[A-Za-z0-9._@-]{1,40}$ ]] || die "name: letters, digits . _ @ - (max 40)"
    awk -F'\t' -v n="$n" '$1 == n {f = 1} END {exit !f}' "$T" && die "$n already has a code (off/on it, or pick another name)"
    code="$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 24)"
    h="$(printf '%s' "$code" | shasum -a 256 | cut -d' ' -f1)"
    put "$h" "$n" false
    printf '%s\t%s\ton\n' "$n" "$h" >> "$T"
    echo "code for $n: $code"; echo "(shown once; the tester pastes it in Beta Silver Palace Launcher > Settings > General)" ;;
  off|on)
    n="${2:-}"; h="$(awk -F'\t' -v n="$n" '$1 == n {print $2; exit}' "$T")"; [ -n "$h" ] || die "no code named $n"
    put "$h" "$n" "$([ "$1" = off ] && echo true || echo false)"
    awk -F'\t' -v OFS='\t' -v n="$n" -v s="$1" '$1 == n {$3 = s} {print}' "$T" > "$T.new" && mv "$T.new" "$T"
    echo "$n: $1" ;;
  list) column -t -s $'\t' < "$T" | awk '{print $1, $3}' ;;
  *) sed -n '2,7p' "$0"; exit 1 ;;
esac
