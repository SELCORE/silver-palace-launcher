#!/bin/bash
# hook the beta server up to a discord bot: /betacode hands a code to members with the beta tester role.
# run once after beta/setup.sh. asks for the ids and keys; the bot token is read without echo and only
# goes to cloudflare (worker secret) and discord (to register the command), never to a file.
source "$(dirname "$0")/common.sh"
url="$(cat "$STATE/url" 2>/dev/null)" || die "run beta/setup.sh first"
ask() { local v; read -r -p "$1: " v; [[ "$v" =~ $2 ]] || die "that doesn't look right"; printf '%s' "$v"; }
if [ "${1:-}" = update ]; then   # new worker version: redeploy (cron) and tell it its own address for the DM links
  sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
  printf '%s' "$url" | wr secret put PUBLIC_URL -c wrangler.local.toml >/dev/null 2>&1 || die "could not set PUBLIC_URL"
  wr deploy -c wrangler.local.toml >/dev/null 2>&1 || die "deploy failed"
  echo "worker updated. developer portal > Bot > Privileged Gateway Intents: turn on SERVER MEMBERS INTENT and save."
  exit 0
fi
if [ "${1:-}" = announce ]; then   # post new beta versions in a channel: beta/discord.sh announce
  echo "discord (developer mode on) > right click the channel > Copy Channel ID. empty = keep the current one, off = stop posting."
  read -r -p "  Channel ID: " ch; [ -z "$ch" ] && { echo "nothing changed."; exit 0; }
  [ "$ch" = off ] || [[ "$ch" =~ ^[0-9]{15,22}$ ]] || die "that doesn't look right"
  read -r -p "  mention the beta tester role in each post? [y/N]: " p; [[ "$p" =~ ^[yY] ]] && p=1 || p=0
  sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
  printf '%s' "${ch/#off/none}" | wr secret put DISCORD_ANNOUNCE_CHANNEL -c wrangler.local.toml >/dev/null 2>&1 || die "could not set the channel"
  printf '%s' "$p" | wr secret put DISCORD_ANNOUNCE_PING -c wrangler.local.toml >/dev/null 2>&1 || die "could not set the ping"
  wr deploy -c wrangler.local.toml >/dev/null 2>&1 || die "deploy failed"
  [ "$ch" = off ] && { echo "posting off."; exit 0; }
  echo "done. within 5 min the bot posts the current beta version there (once per version)."
  echo "the bot needs View Channel + Send Messages there$( [ $p = 1 ] && echo ', and Mention Everyone for the role ping')."
  exit 0
fi
if [ "${1:-}" = reports ]; then   # problem reports from the beta app go to a (private) channel: beta/discord.sh reports
  echo "discord (developer mode on) > right click a staff-only channel > Copy Channel ID. empty = keep the current one, off = stop."
  read -r -p "  Channel ID: " ch; [ -z "$ch" ] && { echo "nothing changed."; exit 0; }
  [ "$ch" = off ] || [[ "$ch" =~ ^[0-9]{15,22}$ ]] || die "that doesn't look right"
  sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
  printf '%s' "${ch/#off/none}" | wr secret put DISCORD_REPORT_CHANNEL -c wrangler.local.toml >/dev/null 2>&1 || die "could not set the channel"
  wr deploy -c wrangler.local.toml >/dev/null 2>&1 || die "deploy failed"
  [ "$ch" = off ] && { echo "reports off. the app tells testers to use github instead."; exit 0; }
  echo "done. reports from the beta app's post-to-discord button land there (zip attached up to ~9.5 MB, link above that)."
  echo "keep the channel private: reports are redacted but still logs. the bot needs View Channel, Send Messages, Attach Files."
  exit 0
fi
if [ "${1:-}" = rules ]; then   # keep the community rules (beta/rules.json) posted in a channel: beta/discord.sh rules
  echo "discord (developer mode on) > right click the rules channel > Copy Channel ID. empty = keep the current one, off = stop."
  read -r -p "  Channel ID: " ch; [ -z "$ch" ] && { echo "nothing changed."; exit 0; }
  [ "$ch" = off ] || [[ "$ch" =~ ^[0-9]{15,22}$ ]] || die "that doesn't look right"
  sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
  printf '%s' "${ch/#off/none}" | wr secret put DISCORD_RULES_CHANNEL -c wrangler.local.toml >/dev/null 2>&1 || die "could not set the channel"
  wr deploy -c wrangler.local.toml >/dev/null 2>&1 || die "deploy failed"
  [ "$ch" = off ] && { echo "rules post off (the post itself stays, delete it by hand)."; exit 0; }
  echo "done. within 5 min the bot posts the rules there. edit beta/rules/*.md, run beta/rules/build.py and"
  echo "beta/discord.sh update to change them (the same post gets edited)."
  echo "the bot needs View Channel, Send Messages and Embed Links there."
  exit 0
fi
if [ "${1:-}" = command ]; then   # only register /betacode again (secrets already set)
  app="$(ask "Application ID" '^[0-9]{15,22}$')"
  read -r -s -p "bot token (hidden, a new one from Reset Token is fine): " tok; echo; [ -n "$tok" ] || die "no token"
  sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
  printf '%s' "$tok" | wr secret put DISCORD_TOKEN -c wrangler.local.toml >/dev/null 2>&1 || die "could not save the token on the server"
else
  echo "developer portal > your app > General Information:"
  app="$(ask "  Application ID" '^[0-9]{15,22}$')"
  pk="$(ask "  Public Key" '^[0-9a-f]{64}$')"
  echo "discord (developer mode on) > right click the server / the role > Copy ID:"
  guild="$(ask "  Server ID" '^[0-9]{15,22}$')"
  role="$(ask "  Beta tester role ID" '^[0-9]{15,22}$')"
  read -r -s -p "developer portal > Bot > Reset Token, paste it (hidden): " tok; echo
  [ -n "$tok" ] || die "no token"
  sed "s/REPLACE_WITH_KV_ID/$(kv_id)/" "$HERE/wrangler.toml" > "$HERE/wrangler.local.toml"
  for kv in "PUBLIC_URL=$url" "DISCORD_PUBLIC_KEY=$pk" "DISCORD_GUILD_ID=$guild" "DISCORD_ROLE_ID=$role" "DISCORD_TOKEN=$tok"; do
    printf '%s' "${kv#*=}" | wr secret put "${kv%%=*}" -c wrangler.local.toml >/dev/null || die "could not set ${kv%%=*}"
  done
  echo "$guild $role" > "$STATE/discord"
  # deploy again so the hourly role check (cron in wrangler.toml) is on
  wr deploy -c wrangler.local.toml >/dev/null || die "deploy failed"
fi
body='{"name":"betacode","name_localizations":{"ko":"베타코드"},"description":"Get your Beta Silver Palace Launcher code","description_localizations":{"ko":"Beta 실버 팰리스 런처 코드 받기"},"contexts":[0]}'
hdr="$(mktemp)"; chmod 600 "$hdr"; printf 'Authorization: Bot %s\n' "$tok" > "$hdr"   # not on the command line (ps)
# global command: works in every server the bot is in (the worker only answers in the beta server anyway)
code="$(curl -sS -o /tmp/silver-beta-cmd.$$ -w '%{http_code}' -X POST "https://discord.com/api/v10/applications/$app/commands" \
  -H "@$hdr" -H "Content-Type: application/json" --data "$body")"
rm -f "$hdr"; unset tok
[ "$code" = 200 ] || [ "$code" = 201 ] || { cat /tmp/silver-beta-cmd.$$; rm -f /tmp/silver-beta-cmd.$$; die "discord refused the command ($code). is the bot invited (oauth2 url with bot + applications.commands)? then: beta/discord.sh command"; }
rm -f /tmp/silver-beta-cmd.$$
echo
echo "last step, in the developer portal > General Information > Interactions Endpoint URL, paste:"
echo "  $url/discord"
echo "and save (discord checks it right away). then /betacode works in the server."
echo "for codes by DM without /betacode: Bot tab > SERVER MEMBERS INTENT on, then beta/discord.sh update"
