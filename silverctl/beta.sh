# shellcheck shell=bash
# beta: the private beta server

# 주소는 앱에 든 beta-url 파일(build-app.sh CHANNEL=beta BETA_URL=…), 베타 코드는 데이터 폴더의 .beta-code(600, 앱의 설정 > 일반에서 넣어요).
# 코드는 명령줄에 싣지 않고(ps에 보여서) 머리줄 파일(600)로 curl에 넘겨요. 목록(v1/manifest)은 cache/beta-manifest.json에 받아 두고,
# Wine을 고를 때는 그 받아 둔 목록만 봐요 (명령마다 네트워크를 타지 않게). 목록 꼴은 beta/README.md.
first_line "$SELF_DIR/beta-url"; BETA_API="$REPLY"
BETA_API="${BETA_API//[[:space:]]/}"; BETA_API="${BETA_API%/}"
BETA_CODE_FILE="$APP_HOME/.beta-code"
BETA_MANIFEST="$CACHE_DIR/beta-manifest.json"
beta_auth_file() { # 베타 코드가 든 curl 머리줄 파일을 만들어 찍어요 (쓴 쪽이 지워요)
  local c f
  [ "$CHANNEL" = beta ] && [ -n "$BETA_API" ] || return 1
  c="$(tr -cd 'A-Za-z0-9_-' 2>/dev/null < "$BETA_CODE_FILE" || true)"; [ -n "$c" ] || return 1
  f="$(mktemp "${TMPDIR:-/tmp}/silver-beta.XXXXXX")" && chmod 600 "$f" && printf 'Authorization: Bearer %s\n' "$c" > "$f" && echo "$f"
}
beta_fetch_manifest() { # 목록을 새로 받아요. 0 받음, 2 코드 없음/틀림, 1 네트워크
  local a rc=0 code
  a="$(beta_auth_file)" || return 2
  mkdir -p "$CACHE_DIR"
  code="$(curl -sS --proto '=https' --retry 2 --connect-timeout 10 --max-time 30 -A "Mozilla/5.0" -H "@$a" \
    -o "$BETA_MANIFEST.new" -w '%{http_code}' "$BETA_API/v1/manifest" 2>/dev/null)" || rc=1
  rm -f "$a"
  if [ $rc = 0 ] && [ "$code" = 200 ] && plutil -convert json -o /dev/null "$BETA_MANIFEST.new" >/dev/null 2>&1; then
    mv "$BETA_MANIFEST.new" "$BETA_MANIFEST" || return 1
    return 0
  fi
  rm -f "$BETA_MANIFEST.new"
  case "$code" in 401|403) rm -f "$BETA_MANIFEST"; return 2 ;; esac
  return 1
}
beta_get() { plutil -extract "$1" raw -o - "$BETA_MANIFEST" 2>/dev/null || true; }
beta_app_release() { # latest_release의 베타판: "<버전> <sha256> <주소>"
  local v h
  beta_fetch_manifest || return 1
  v="$(beta_get app.version)"; h="$(beta_get app.sha256)"
  [[ "$v" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] && [[ "$h" =~ ^[0-9a-f]{64}$ ]] || return 1
  echo "$v $h $BETA_API/v1/file/BetaSilverPalaceLauncher-$v.zip"
}
beta_runtime_select() { # 받아 둔 목록에 이 종류(standard, lite, arm64)의 베타 Wine이 있으면 그걸로 해요
  [ "$CHANNEL" = beta ] && [ -f "$BETA_MANIFEST" ] || return 0
  local k n h m
  k="$(setting runtime_flavor)"; case "$k" in standard|lite|arm64) ;; *) return 0 ;; esac
  [ "$k" != arm64 ] || arm64_ready || return 0
  n="$(beta_get "wine.$k.name")"; h="$(beta_get "wine.$k.sha256")"; m="$(beta_get "wine.$k.mb")"
  [[ "$n" =~ ^silver-wine-[A-Za-z0-9._-]+$ ]] && [[ "$h" =~ ^[0-9a-f]{64}$ ]] || return 0
  RUNTIME_TAG="beta"; RUNTIME_NAME="$n"; RUNTIME_SHA256="$h"; [[ "$m" =~ ^[0-9]+$ ]] && RUNTIME_MB="$m"
  RUNTIME_URL="$BETA_API/v1/file/$n.tar.xz"; RUNTIME_AUTH=1
}
cmd_beta_code() { # [check]  베타 코드가 맞는지 서버에 물어봐요: beta_code=ok|missing|bad|offline|none(베타 앱 아님)
  [ "$CHANNEL" = beta ] && [ -n "$BETA_API" ] || { echo "beta_code=none"; return 0; }
  local rc=0; beta_fetch_manifest || rc=$?
  case $rc in
    0) echo "beta_code=ok"; echo "beta_app=$(beta_get app.version)"; echo "beta_wine=$(beta_get wine.standard.name) $(beta_get wine.lite.name) $(beta_get wine.arm64.name)" ;;
    2) if [ -s "$BETA_CODE_FILE" ]; then echo "beta_code=bad"; else echo "beta_code=missing"; fi ;;
    *) echo "beta_code=offline" ;;
  esac
}

# 베타 앱의 데이터 폴더가 아직 없으면 정식 앱의 데이터 폴더를 APFS로 복제해요 (같은 디스크에서는 자리를 거의 안 써요, 정식 앱 폴더는
# 읽기만 해요). 정식 폴더가 외장 디스크로 옮겨져 있거나(링크) 다른 디스크면 복제가 통째 복사가 돼서 하지 않고 빈 폴더로 시작해요.
# 정식 앱의 Wine이 돌고 있으면(레지스트리를 쓰는 중) 기다리게 하고 복제하지 않아요. 복제한 뒤 정식 앱의 감시 기록은 비워요.
beta_home_seed() {
  [ "$CHANNEL" = beta ] && [ -z "${SILVER_HOME:-}" ] || return 0
  local mark="$APP_HOME/.beta-seeded-from"
  [ -f "$mark" ] && return 0
  [ ! -L "$APP_HOME" ] || return 0   # 외장 디스크로 옮겨 둔 베타 폴더인데 디스크가 빠져 있어요: 새로 복제하지 않아요
  # 마커 없이 prefix가 있으면 이미 쓰는 베타 폴더예요 (복제를 안 하고 새로 깐 경우): 건드리지 않아요
  if [ -d "$APP_HOME/prefix" ]; then echo "$(date +%s) none" > "$mark"; return 0; fi
  local src="$HOME/Library/Application Support/$STABLE_HOME_NAME" tmp="$APP_HOME.seeding" lock="$APP_HOME.seed-lock"
  [ -d "$src" ] && [ ! -L "$src" ] || return 0
  [ -d "$src/prefix" ] || return 0
  # 앱이 status, 그림, 소식을 한꺼번에 불러요: 한 명만 복제하고 나머지는 끝날 때까지 기다려요 (자물쇠 = 폴더 + 주인 pid)
  local waited=0 owner
  until mkdir "$lock" 2>/dev/null; do
    owner="$(cat "$lock/pid" 2>/dev/null || true)"
    if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; then rm -rf "$lock"; continue; fi        # 죽은 주인
    if [ -z "$owner" ] && [ $waited -ge 10 ]; then rm -rf "$lock"; continue; fi                     # pid를 못 쓰고 죽은 경우
    [ -f "$mark" ] && return 0
    [ $waited -ge 1800 ] && die "베타 데이터 폴더를 준비하는 중이에요. 잠시 뒤에 다시 해 보세요."
    sleep 1; waited=$((waited + 1))
  done
  echo $$ > "$lock/pid"
  trap '_rc=$?; rm -rf "$lock" "$tmp"; silver_report $_rc' EXIT
  if [ -f "$mark" ] || [ -d "$APP_HOME/prefix" ]; then rm -rf "$lock"; trap 'silver_report $?' EXIT; return 0; fi
  local a; a="$(re_escape "$src/wine")"   # wine_running과 같은 꼴 (lib/wine/../../bin, arm64 wine.app 아래)
  if pgrep -f "$a/(wine\.app/Contents/SharedSupport/wine/)?(lib/wine/\.\./\.\./)?bin/wineserver" >/dev/null 2>&1; then die "정식 앱(Silver Palace Launcher)의 게임이나 공식 실행기를 먼저 꺼 주세요. 그 폴더를 베타용으로 복제해요."; fi
  rm -rf "$tmp"
  cp -cRp "$src" "$tmp" 2>/dev/null || die "정식 앱 데이터 폴더를 복제하지 못했어요 (APFS 디스크가 아니거나 자리가 모자라요)."
  rm -f "$tmp"/playtime/open "$tmp"/playtime/watch.pid "$tmp"/.launcher-keeper.pid 2>/dev/null || true
  # 복제본 안의 정식 폴더 경로를 베타 폴더로 바꿔요: 그대로 두면 exes.conf가 정식 폴더의 게임과 공식 실행기를 가리켜서
  # 베타 앱이 그쪽 게임을 켜고 패치·설정도 그쪽에 써요. 런처의 작은 글 파일(prefix, wine, cache, logs 밖)과 레지스트리의 글꼴 경로.
  local f
  while IFS= read -r f; do
    [ -n "$f" ] || continue   # 하나라도 못 바꾸면 그만둬요: 남은 경로가 정식 앱의 게임을 가리켜요
    write_from "$f" env SRC="$src/" DST="$APP_HOME/" perl -pe 's/\Q$ENV{SRC}\E/$ENV{DST}/g' "$f" || die "정식 앱 데이터 폴더를 복제하지 못했어요 (APFS 디스크가 아니거나 자리가 모자라요)."
  done < <(find "$tmp" \( -path "$tmp/prefix" -o -path "$tmp/wine" -o -path "$tmp/cache" -o -path "$tmp/logs" -o -path "$tmp/accounts" -o -path "$tmp/backups" \) -prune \
             -o -type f -size -1024k -print 2>/dev/null | while IFS= read -r f; do LC_ALL=C grep -IlF "$src/" "$f" 2>/dev/null || true; done)
  for f in "$tmp"/prefix/*.reg; do
    [ -f "$f" ] || continue
    write_from "$f" env SRC="\\\\$STABLE_HOME_NAME\\\\" DST="\\\\$APP_HOME_NAME\\\\" perl -pe 's/Application Support\Q$ENV{SRC}\E/Application Support$ENV{DST}/g' "$f" || die "정식 앱 데이터 폴더를 복제하지 못했어요 (APFS 디스크가 아니거나 자리가 모자라요)."
  done
  rm -f "$tmp/.beta-seeded-from"
  echo "$(date +%s) $src" > "$tmp/.beta-seeded-from"
  # 그사이 앱이 만든 베타 폴더(cache, 베타 코드뿐)는 옆으로 치우고 복제본을 그 자리에 놓아요. rename은 빈 폴더가 아니면 실패해서
  # 복제본이 폴더 안으로 들어가는 일이 없어요. 베타 코드는 복제본으로 옮겨요.
  local aside="$APP_HOME.before-seed" i
  for i in 1 2 3 4 5; do
    if [ -e "$APP_HOME" ]; then
      rm -rf "$aside"; mv "$APP_HOME" "$aside" 2>/dev/null || missed "move the new beta folder aside"
      [ ! -f "$aside/.beta-code" ] || cp -p "$aside/.beta-code" "$tmp/.beta-code" || { mv "$aside" "$APP_HOME" || missed "put the beta folder back"; die "정식 앱 데이터 폴더를 복제하지 못했어요 (APFS 디스크가 아니거나 자리가 모자라요)."; }
    fi
    if perl -e 'rename($ARGV[0], $ARGV[1]) or exit 1' "$tmp" "$APP_HOME" 2>/dev/null; then break; fi
    [ $i = 5 ] && die "정식 앱 데이터 폴더를 복제하지 못했어요 (APFS 디스크가 아니거나 자리가 모자라요)."
  done
  rm -rf "$aside" "$lock"; trap 'silver_report $?' EXIT
}
