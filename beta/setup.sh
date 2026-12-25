#!/bin/bash
# one time: sign in to cloudflare, make the R2 bucket and the KV namespace, deploy the worker.
# prints the worker url; build the beta app with it: CHANNEL=beta BETA_URL=<url> ./build-app.sh
source "$(dirname "$0")/common.sh"
command -v npx >/dev/null || die "needs node (brew install node)"
if wr whoami 2>&1 | grep -qiE "not authenticated|not logged in"; then wr login; fi   # login itself not piped: it needs the terminal
# R2 has to be switched on once in the dashboard (R2 > Purchase / Enable, the free plan still asks for a card)
if ! out="$(wr r2 bucket create "$BUCKET" 2>&1)"; then
  printf '%s\n' "$out"
  printf '%s\n' "$out" | grep -q 10042 && die "R2 is off: dashboard > R2 Object Storage > enable it, then run this again"
  printf '%s\n' "$out" | grep -qi "already exists" || die "could not make the r2 bucket"
fi
if [ ! -s "$STATE/kv-id" ]; then
  # no config in /tmp, so wrangler asks nothing
  out="$(cd /tmp && npx --yes wrangler@4 kv namespace create CODES 2>&1)" || { echo "$out"; die "could not make the kv namespace"; }
  echo "$out"
  id="$(printf '%s\n' "$out" | grep -oE '[0-9a-f]{32}' | head -n 1)"
  [ -n "$id" ] || die "could not read the kv namespace id from wrangler's output"
  echo "$id" > "$STATE/kv-id"
fi
sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
out="$(cd "$HERE" && npx --yes wrangler@4 deploy -c wrangler.local.toml 2>&1)" || { echo "$out"; die "deploy failed"; }; echo "$out"
url="$(printf '%s\n' "$out" | grep -oE 'https://[A-Za-z0-9.-]+\.workers\.dev' | head -n 1)"
[ -n "$url" ] || die "deploy done but no workers.dev url in the output"
echo "$url" > "$STATE/url"
echo; echo "worker: $url"; echo "next: beta/codes.sh add <tester name>, then beta/upload.sh ..."
