# shared bits for beta/*.sh (sourced). state lives in ~/.silver-beta (not in the repo): kv id, worker url,
# names of the codes (hashes only, never the codes), and the manifest that was last uploaded.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE="${SILVER_BETA_STATE:-$HOME/.silver-beta}"
BUCKET="silver-palace-beta"
mkdir -p "$STATE"; chmod 700 "$STATE"
wr() { (cd "$HERE" && npx --yes wrangler@4 "$@"); }
die() { echo "beta: $*" >&2; exit 1; }
kv_id() { cat "$STATE/kv-id" 2>/dev/null || die "run beta/setup.sh first"; }
sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }
