# shellcheck shell=bash
# update: updating and rolling back the launcher app

# 이 저장소의 GitHub 릴리스(태그 vX.Y.Z, 첨부 SilverPalaceLauncher.zip)에서 새 런처를 받아 바꿔요.
#   check-update --app <런처 .app>               update=<새 버전|none|unknown>, 작은 패치면 update_quiet=1 (앱이 알리지 않고 바꿔요)
#   update-cancel                                바꾸기를 기다리는 중이면 그만둬요 (받아 둔 새 런처는 그대로 둬요)
#   self-update --app <런처 .app> [--wait-pid <pid>] [--prepare | --background | --on-quit]
# zip은 GitHub가 계산한 sha256(digest)으로 확인하고, 번들 ID·버전·코드 서명을 본 뒤에 바꿔요.
# --wait-pid가 있으면 런처가 꺼질 때까지 기다렸다가 바꾸고 다시 열어요. 결과는 update-result로 읽어요.
#   --prepare     받아서 검사만 해 두고(update/ready에 버전) update-prepared=<버전>을 찍어요. 게임 중에도 돼요.
#   --background  바꾼 뒤 창 없이 다시 열어요 (메뉴 막대에만 있던 런처). 받아 둔 게 있으면 다시 받지 않아요.
#   --on-quit     네트워크 없이 받아 둔 새 런처로만, 런처가 꺼진 뒤에 바꾸고 다시 열지 않아요 (앱을 끌 때).
UPDATE_REPO="SELCORE/silver-palace-launcher"
UPDATE_ASSET="SilverPalaceLauncher.zip"; [ "$CHANNEL" = beta ] && UPDATE_ASSET="BetaSilverPalaceLauncher.zip"
APP_BUNDLE="$APP_HOME_NAME.app"   # 런처 앱 꾸러미 이름 (zip 맨 위, 되돌리기용 보관)
LAUNCHER_ID="io.github.selcore.silverpalace-launcher"; [ "$CHANNEL" = beta ] && LAUNCHER_ID="$LAUNCHER_ID.beta"
UPDATE_DIR="$HOME/Library/Caches/$LAUNCHER_ID/update"
# .noindex 폴더 안의 앱은 macOS가 Spotlight와 앱 목록에 넣지 않아요. 아니면 런처를 검색할 때 둘씩 나와요
PREV_DIR="$HOME/Library/Caches/$LAUNCHER_ID/previous.noindex"   # 업데이트 전 런처 (되돌리기용, 하나만)
PREV_OLD="$HOME/Library/Caches/$LAUNCHER_ID/previous"           # 0.5.0까지 쓰던 자리 (prev_adopt가 옮겨요)

version_newer() { # <a> <b>: a가 b보다 새 버전이면 참
  local IFS=. i x y; local -a a b
  read -ra a <<< "$1"; read -ra b <<< "$2"
  for i in 0 1 2 3; do
    x="${a[i]:-0}"; y="${b[i]:-0}"; x="${x%%[!0-9]*}"; y="${y%%[!0-9]*}"
    [ "$((10#${x:-0}))" -gt "$((10#${y:-0}))" ] && return 0
    [ "$((10#${x:-0}))" -lt "$((10#${y:-0}))" ] && return 1
  done
  return 1
}
# 작은 패치인가요? 버전 규칙: 끝자리만 오르면(0.4.5 -> 0.4.6) 조용히, 가운데나 앞자리가 오르면(0.5.0) 알려요.
# 네 자리 베타 버전(0.4.5.10)은 여기에 안 들어가요 (테스터에게는 늘 알려요).
version_quiet() { # <지금 버전> <새 버전>
  local re='^([0-9]+\.[0-9]+)\.[0-9]+$' base
  [[ "$1" =~ $re ]] || return 1; base="${BASH_REMATCH[1]}"
  [[ "$2" =~ $re ]] && [ "${BASH_REMATCH[1]}" = "$base" ] && version_newer "$2" "$1"
}
plist_get() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true; }
app_bundle_path() { local d; d="$(cd "$(dirname "$SELF")/../.." 2>/dev/null && pwd)"; [ -f "$d/Contents/Info.plist" ] && echo "$d" || true; }   # 이 스크립트가 든 앱 (앱 밖이면 빈칸)
latest_release() { # → "<버전> <sha256> <주소>"
  local j tag i=0 n d="" u=""
  if [ "$CHANNEL" = beta ]; then beta_app_release; return; fi   # 베타 앱은 베타 서버의 목록만 봐요
  j="$(mktemp)"
  curl -fsSL --retry 2 --connect-timeout 10 --max-time 30 -A "Mozilla/5.0" -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/$UPDATE_REPO/releases/latest" -o "$j" || { rm -f "$j"; return 1; }
  tag="$(plutil -extract tag_name raw -o - "$j" 2>/dev/null)" || { rm -f "$j"; return 1; }
  while n="$(plutil -extract "assets.$i.name" raw -o - "$j" 2>/dev/null)"; do
    if [ "$n" = "$UPDATE_ASSET" ]; then
      d="$(plutil -extract "assets.$i.digest" raw -o - "$j" 2>/dev/null || true)"
      u="$(plutil -extract "assets.$i.browser_download_url" raw -o - "$j" 2>/dev/null || true)"; break
    fi
    i=$((i + 1))
  done
  rm -f "$j"
  [ -n "$u" ] && [[ "$d" == sha256:* ]] || return 1
  echo "${tag#v} ${d#sha256:} $u"
}
cmd_check_update() { # [--app <앱>]
  local app="" cur info ver sha url
  [ "${1:-}" = --app ] && app="${2:-}"
  cur=""; [ -n "$app" ] && cur="$(plist_get "$app" CFBundleShortVersionString)"
  echo "current=${cur:-?}"
  info="$(latest_release)" || { echo "update=unknown"; return 0; }
  read -r ver sha url <<< "$info"
  if version_newer "$ver" "${cur:-0}"; then echo "update=$ver"; else echo "update=none"; fi
  if version_quiet "$cur" "$ver"; then echo "update_quiet=1"; fi
}
write_update_finisher() { # <작업 폴더>
  cat > "$1/finish.sh" <<'FINISH'
#!/bin/bash
# 런처가 꺼지길 기다렸다가 같은 폴더 안에서 이름만 바꿔 갈아 끼워요. 실패하면 원래 앱으로 되돌려요.
#   kind=update: 받은 새 런처로 바꾸고, 지금 런처는 <prev>에 남겨 둬요 (되돌리기용)
#   kind=back:   <prev>에 남겨 둔 이전 런처로 되돌려요 (지금 런처는 지워요)
# relaunch: 0 다시 열지 않아요, 1 다시 열어요, 2 창 없이 뒤에서 다시 열어요
dir="$1" app="$2" ver="$3" pid="$4" relaunch="$5" kind="${6:-update}" prev="${7:-}" from="${8:-}" bundle="${9:-Silver Palace Launcher.app}"
parent="$(dirname "$app")"
if [ "$kind" = back ]; then new="$prev/$bundle"; else new="$dir/new.noindex/$bundle"; fi
stage_new="$parent/.${bundle%.app}.update-new.app" stage_old="$parent/.${bundle%.app}.update-old.app"
result() { printf '%s\n' "$*" > "$dir/result"; echo "$*"; }
move_app() { for _ in $(seq 10); do mv "$app" "$stage_old" 2>/dev/null && return 0; sleep 0.3; done; return 1; }   # 막 켰던 앱은 잠깐 못 옮길 수 있어요
undo_new() { if [ "$kind" = back ]; then mv "$stage_new" "$new" 2>/dev/null || rm -rf "$stage_new"; else rm -rf "$stage_new"; fi; }
trap '' HUP INT TERM   # 앱을 끄고 바로 로그아웃해도 이름을 바꾸는 사이에 끊겨서 앱이 없어지지 않게
if [ -n "$pid" ]; then
  for _ in $(seq 1 600); do kill -0 "$pid" 2>/dev/null || break; [ -f "$dir/cancel" ] && exit 0; sleep 0.1; done
  # 그만두라고 했거나, 기다리는 사이에 사람이 런처를 다시 열었으면 켜진 앱 밑에서 바꾸지 않아요. 받아 둔 건 다음에 써요.
  [ -f "$dir/cancel" ] && exit 0
  if ! kill -0 "$pid" 2>/dev/null && ps -axo comm= | grep -F "$app/Contents/MacOS/" >/dev/null; then exit 0; fi
fi
# 바꾸는 쪽이 둘이면(업데이트를 누르고 바로 끈 때) 하나만 해요. 서로의 임시 앱을 지우면 앱이 없어질 수 있어요.
lock="$dir/swap.lock"
[ -n "$(find "$lock" -maxdepth 0 -mmin +2 2>/dev/null)" ] && rmdir "$lock" 2>/dev/null   # 지난번에 끊겨서 남은 것
for _ in $(seq 1 50); do mkdir "$lock" 2>/dev/null && { trap 'rmdir "$lock" 2>/dev/null' EXIT; break; }; sleep 0.1; done
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null)" = "$ver" ] && exit 0   # 다른 쪽이 이미 바꿨어요
rm -rf "$stage_new" "$stage_old" 2>/dev/null
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  result "fail 런처가 꺼지지 않아서 업데이트를 그만뒀어요."; relaunch=0
elif ! mv "$new" "$stage_new" 2>/dev/null; then
  rm -rf "$stage_new"; result "fail 새 런처를 런처 폴더에 넣지 못했어요."
elif ! move_app; then
  undo_new; result "fail 지금 런처를 옮기지 못했어요."
elif mv "$stage_new" "$app" 2>/dev/null; then
  if [ "$kind" = update ] && [ -n "$prev" ] && rm -rf "$prev" && mkdir -p "$prev" && mv "$stage_old" "$prev/$bundle" 2>/dev/null; then :
  else rm -rf "$stage_old" 2>/dev/null || mv "$stage_old" "$HOME/.Trash/${bundle%.app} (old).app" 2>/dev/null; fi
  rm -rf "$dir/new.noindex"
  if [ "$kind" = back ]; then result "back $ver $from"; else result "ok $ver"; fi
else
  mv "$stage_old" "$app"; undo_new; result "fail 새 런처로 바꾸지 못해서 원래 런처로 되돌렸어요."
fi
[ "$relaunch" = 1 ] && open "$app"
[ "$relaunch" = 2 ] && open -g -j "$app" --args --silver-background
exit 0
FINISH
}
update_args() { # self-update/self-rollback의 --app, --wait-pid를 읽고 확인해서 UA_APP, UA_PID에 둬요
  UA_APP="" UA_PID="" UA_MODE=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --app) UA_APP="${2:-}"; shift 2 ;;
      --wait-pid) UA_PID="${2:-}"; shift 2 ;;
      --prepare|--background|--on-quit) UA_MODE="${1#--}"; shift ;;
      *) die "모르는 옵션이에요: %s" "$1" ;;
    esac
  done
  [ -n "$UA_APP" ] && [ -f "$UA_APP/Contents/Info.plist" ] || die "런처 앱 위치를 --app 으로 알려 주세요."
  UA_APP="$(cd "$UA_APP" && pwd -P)"
  [ -z "$UA_PID" ] || [[ "$UA_PID" =~ ^[0-9]+$ ]] || die "--wait-pid 는 숫자예요."
  case "$UA_APP" in */AppTranslocation/*) die "런처를 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요." ;; esac
  case "$(dirname "$UA_APP")" in
    /Applications|"$HOME/Applications") ;;
    *) die "런처가 응용 프로그램 폴더 밖에 있어서 업데이트할 수 없어요. 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요." ;;
  esac
  [ "$(plist_get "$UA_APP" CFBundleIdentifier)" = "$LAUNCHER_ID" ] || die "%s 은 이 런처가 아니에요." "$UA_APP"
  # 새로 깐 앱을 처음 켜면 macOS가 잠깐(맥에서 0.25초) 그 앱에 못 쓰게 해서, 바로 포기하지 않고 3초까지 기다려 봐요
  local i; for i in $(seq 15); do [ -w "$UA_APP" ] && break; sleep 0.2; done
  [ -w "$(dirname "$UA_APP")" ] && [ -w "$UA_APP" ] || die "런처가 있는 폴더에 쓸 수 없어요. 릴리스 페이지에서 직접 받아 주세요."
  [ "$UA_MODE" = prepare ] && return 0   # 받아 두기만 할 때는 게임이 켜져 있어도 돼요
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 업데이트해 주세요."
  return 0
}
update_prepared() { # <버전>: 받아서 검사해 둔 새 런처(update/new.noindex)가 그 버전이고 서명이 멀쩡하면 참
  local new="$UPDATE_DIR/new.noindex/$APP_BUNDLE"
  [ -n "$1" ] && [ "$(cat "$UPDATE_DIR/ready" 2>/dev/null)" = "$1" ] && [ -f "$new/Contents/Info.plist" ] &&
    [ "$(plist_get "$new" CFBundleIdentifier)" = "$LAUNCHER_ID" ] && [ "$(plist_get "$new" CFBundleShortVersionString)" = "$1" ] &&
    codesign --verify --deep --strict "$new" 2>/dev/null
}
update_fetch() { # <버전> <sha256> <주소> <지금 버전>: 새 런처를 받아 검사해서 update/new.noindex에 두고 update/ready에 버전을 적어요
  local ver="$1" sha="$2" url="$3" cur="$4" got new zip
  say "v%s 받기 (지금 v%s)" "$ver" "$cur"
  rm -rf "$UPDATE_DIR"; mkdir -p "$UPDATE_DIR"; zip="$UPDATE_DIR/$UPDATE_ASSET"
  local auth=""; [ "$CHANNEL" = beta ] && { auth="$(beta_auth_file)" || die "베타 코드가 없어요. 설정 > 일반에서 넣어 주세요."; }
  download "$url" "$zip" "새 런처" "$auth" || { rm -f "$auth"; die "새 런처를 받지 못했어요."; }
  rm -f "$auth"
  got="$(sha_of "$zip")"
  [ "$got" = "$sha" ] || die "받은 파일이 GitHub에 올라간 파일과 달라요 (sha256)."

  say "새 런처 검사"
  ditto -x -k "$zip" "$UPDATE_DIR/new.noindex" || die "zip을 풀지 못했어요."
  rm -f "$zip"
  new="$UPDATE_DIR/new.noindex/$APP_BUNDLE"
  [ -f "$new/Contents/Info.plist" ] || die "zip 안에 런처 앱이 없어요."
  [ "$(plist_get "$new" CFBundleIdentifier)" = "$LAUNCHER_ID" ] && [ "$(plist_get "$new" CFBundleShortVersionString)" = "$ver" ] ||
    die "zip 안의 앱이 v%s 런처가 아니에요." "$ver"
  codesign --verify --deep --strict "$new" 2>/dev/null || die "새 런처의 코드 서명이 깨져 있어요."
  xattr -dr com.apple.quarantine "$new" 2>/dev/null || true
  echo "$ver" > "$UPDATE_DIR/ready"
}
cmd_self_update() { # --app <앱> [--wait-pid <pid>] [--prepare | --background | --on-quit]
  local cur info ver sha url relaunch=1
  update_args "$@"
  cur="$(plist_get "$UA_APP" CFBundleShortVersionString)"

  if [ "$UA_MODE" = on-quit ]; then
    # 앱이 꺼지는 중이라 네트워크를 타지 않아요. 받아 둔 새 런처가 없으면 조용히 그만둬요.
    ver="$(cat "$UPDATE_DIR/ready" 2>/dev/null || true)"
    version_newer "$ver" "${cur:-0}" && update_prepared "$ver" || return 0
  else
    say "새 런처 찾기"
    info="$(latest_release)" || die "GitHub에서 새 런처를 찾지 못했어요. 잠시 뒤에 다시 해 보세요."
    read -r ver sha url <<< "$info"
    [[ "$ver" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] && [[ "$sha" =~ ^[0-9a-f]{64}$ ]] &&
      { [ "$url" = "https://github.com/$UPDATE_REPO/releases/download/v$ver/$UPDATE_ASSET" ] ||
        { [ "$CHANNEL" = beta ] && [ "$url" = "$BETA_API/v1/file/BetaSilverPalaceLauncher-$ver.zip" ]; }; } || die "GitHub 릴리스 정보가 예상과 달라요."
    version_newer "$ver" "${cur:-0}" || { note "이미 최신이에요 (v%s)." "$cur"; return 0; }
    # 이미 받아 둔 같은 버전이면 다시 받지 않아요 (--prepare로 미리 받아 둔 것)
    update_prepared "$ver" || update_fetch "$ver" "$sha" "$url" "$cur"
    if [ "$UA_MODE" = prepare ]; then echo "update-prepared=$ver"; return 0; fi
  fi
  rm -f "$UPDATE_DIR/cancel"
  prev_adopt   # 예전 자리에 남은 게 나중에 새것을 덮지 않게
  write_update_finisher "$UPDATE_DIR"
  case "$UA_MODE" in background) relaunch=2 ;; on-quit) relaunch=0 ;; esac
  if [ -n "$UA_PID" ]; then
    nohup /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$ver" "$UA_PID" "$relaunch" update "$PREV_DIR" "" "$APP_BUNDLE" >/dev/null 2>&1 &
    [ "$relaunch" = 1 ] && note "런처를 껐다가 v%s 으로 다시 열어요." "$ver"
    echo "update-ready=$ver"
  else
    /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$ver" "" 0 update "$PREV_DIR" "" "$APP_BUNDLE"
  fi
}
# 업데이트하기 전 런처는 $PREV_DIR에 하나만 남겨 둬요. 새 버전에 문제가 있으면 그걸로 되돌려요.
# 예전 런처는 $PREV_OLD에 남겨요. 거기 있으면 예전 런처가 더 나중에 남긴 거라 그걸 써요 (새 런처는 볼 때마다 옮겨 두니까요).
# 먼저 제 이름으로 옮긴 쪽만 이어서 해요 (둘이 같이 와도 하나만). 못 옮기면 그 자리 그대로 써요.
prev_adopt() {
  local tmp="$PREV_OLD.$$.noindex"
  [ -d "$PREV_OLD/$APP_BUNDLE" ] || return 0
  if mv "$PREV_OLD" "$tmp" 2>/dev/null; then
    if rm -rf "$PREV_DIR" 2>/dev/null && mv "$tmp" "$PREV_DIR" 2>/dev/null; then return 0; fi
    mv "$tmp" "$PREV_OLD" 2>/dev/null || true
  fi
  [ ! -d "$PREV_OLD/$APP_BUNDLE" ] || PREV_DIR="$PREV_OLD"
}
prev_version() {
  local pa="$PREV_DIR/$APP_BUNDLE"
  [ -f "$pa/Contents/Info.plist" ] && [ "$(plist_get "$pa" CFBundleIdentifier)" = "$LAUNCHER_ID" ] || return 1
  plist_get "$pa" CFBundleShortVersionString
}
cmd_self_rollback() { # --check | --app <앱> [--wait-pid <pid>]
  local pv cur pa
  prev_adopt; pa="$PREV_DIR/$APP_BUNDLE"
  if [ "${1:-}" = --check ]; then echo "rollback=$(prev_version || echo none)"; return 0; fi
  update_args "$@"
  [ "$UA_MODE" != prepare ] || wine_idle || die "게임과 공식 실행기를 끈 뒤에 업데이트해 주세요."   # --prepare는 Wine 확인을 건너뛰어서
  pv="$(prev_version)" || die "되돌릴 이전 런처가 없어요."
  codesign --verify --deep --strict "$pa" 2>/dev/null || die "이전 런처의 코드 서명이 깨져 있어요."
  cur="$(plist_get "$UA_APP" CFBundleShortVersionString)"
  say "v%s로 되돌려요 (지금 v%s)" "$pv" "$cur"
  rm -rf "$UPDATE_DIR"; mkdir -p "$UPDATE_DIR"
  write_update_finisher "$UPDATE_DIR"
  if [ -n "$UA_PID" ]; then
    nohup /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$pv" "$UA_PID" 1 back "$PREV_DIR" "$cur" "$APP_BUNDLE" >/dev/null 2>&1 &
    echo "update-ready=$pv"
  else
    /bin/bash "$UPDATE_DIR/finish.sh" "$UPDATE_DIR" "$UA_APP" "$pv" "" 0 back "$PREV_DIR" "$cur" "$APP_BUNDLE"
  fi
}
cmd_update_cancel() { [ -d "$UPDATE_DIR" ] || return 0; : > "$UPDATE_DIR/cancel"; }
cmd_update_result() { local f="$UPDATE_DIR/result"; [ -f "$f" ] || return 0; echo "update_result=$(cat "$f")"; rm -f "$f"; }
