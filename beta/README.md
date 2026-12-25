# beta server

private place for beta builds. a tiny cloudflare worker sits in front of an r2 bucket and only hands files to
people with a beta code. the beta app (`CHANNEL=beta ./build-app.sh`) reads its updates and beta wine from here,
nothing goes to github.

## once

1. make a cloudflare account, open R2 in the dashboard and turn it on (free plan, it still wants a card)
2. `brew install node` if you don't have it
3. `beta/setup.sh` - signs in (browser), makes the bucket + kv, deploys the worker, saves the url in `~/.silver-beta/url`

## codes

- `beta/codes.sh add <name>` prints a code once. send it to that tester privately
- `beta/codes.sh off <name>` / `on <name>` / `list`

only the sha256 of each code is kept (kv + `~/.silver-beta/codes.tsv`), so a lost code can't be shown again, just make a new one.

## discord bot (optional)

`/betacode` in the server gives a member with the beta tester role their own code plus a download link for the beta app,
only they see it. running it again swaps the code. every 5 minutes the worker also DMs a code to anyone who got the role
(needs SERVER MEMBERS INTENT on, Bot tab) and switches off codes of people who left or lost it.

1. discord developer portal > New Application. Bot tab: no special intents needed. OAuth2 > URL Generator: scopes
   `bot` + `applications.commands`, no permissions, open the url and add it to the server
2. `beta/discord.sh` asks for application id, public key, server id, role id and the bot token (hidden)
3. paste the url it prints into General Information > Interactions Endpoint URL and save

once a day (21:00 KST) the bot also asks people in the general channels to read the rules and take questions to the
questions channel. a channel where nobody wrote since the last reminder gets nothing. channels and texts: `REMIND` in
`worker.js`, then `beta/discord.sh update`.

## files

- `CHANNEL=beta VERSION=0.4.4.1 ./build-app.sh && CHANNEL=beta ./make-dmg.sh` then
  `beta/upload.sh app build/BetaSilverPalaceLauncher.zip 0.4.4.1`
- `beta/upload.sh wine standard <silver-wine-....tar.xz>` (also `lite`, `arm64`)
- `beta/upload.sh show`

the beta app picks the newest app version in the manifest and the listed wine for its kind. files over 300 MiB won't go up.

## free plan limits

r2: 10 GB stored, no egress fees. workers: 100k requests a day. plenty for a handful of testers.
