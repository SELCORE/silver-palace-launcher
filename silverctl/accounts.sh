# shellcheck shell=bash
# accounts: switching accounts (experimental)

# 게임 안 로그인(HeSDK)이 기억해 둔 상태는 게임 폴더의 SilverPalace/Saved/HeSDKGlobal/(Data/HeSDK, HeSDK.crc, .kv_mk.bin 등)과
# 레지스트리 HKCU·HKLM\Software\HESDK(GameUserID_SG, GameRoleId_SG)에 있어요 (맥 2026-12-19). 이걸 통째로 떠 두고 바꿔 끼워요.
# .kv_mk.bin은 Wine의 CryptProtectData로 잠겨 있고 그 열쇠에 Windows 사용자 이름이 섞여요 (Wine crypt32 load_encryption_key):
# 사용자 이름이 다른 Wine(x86 crossover / arm64 맥 사용자 이름)에서 뜬 스냅샷은 열리지 않아서 바꾸지 않아요.
# 스냅샷은 로그인 정보라 이 맥에만 두고(700/600), 문제 보고·로그·내보내기 어디에도 넣지 않아요. 번역 파일(i18n)은 빼요.
ACCOUNTS_DIR="$APP_HOME/accounts"
HESDK_KEYS='HKCU\Software\HESDK HKLM\Software\HESDK'
hesdk_dir() { echo "$(saved_dir)/HeSDKGlobal"; }
win_user() { w cmd /c 'echo %USERNAME%' 2>/dev/null | LC_ALL=C tr -d '\r' | awk 'NF {l = $0} END {print l}'; }
account_meta() { awk -F= -v k="$2" '$1==k {sub(/^[^=]*=/, ""); print; exit}' "$1/meta" 2>/dev/null; }
account_guard() {
  [ "$(setting accounts)" = 1 ] || die "계정 전환은 설정 > 실험에서 켜야 써요."
  need_prefix
  game_up && die "게임을 끈 뒤에 해 주세요."
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 해 주세요."
  # 도중에 끊긴 저장과 바꾸기가 남긴 것: 로그인 정보라 여기저기 남겨 두지 않아요
  if [ ! -e "$ACCOUNTS_DIR/previous" ] && [ -f "$ACCOUNTS_DIR/.previous-new/meta" ]; then mv "$ACCOUNTS_DIR/.previous-new" "$ACCOUNTS_DIR/previous" || return 1; fi
  rm -rf "$ACCOUNTS_DIR"/*.part "$ACCOUNTS_DIR"/.*.part "$(saved_dir)"/.hesdk-swap.*
}
account_snapshot() { # <폴더> <이름>  지금 로그인 상태를 떠요
  local dst="$1" d k i=0
  d="$(hesdk_dir)"; [ -d "$d/Data" ] || die "저장된 로그인 정보가 없어요. 게임에서 한 번 로그인한 뒤에 저장해 주세요."
  rm -rf "$dst.part"; mkdir -p "$dst.part/hesdk"; chmod 700 "$dst.part"
  ( cd "$d" && for k in * .[!.]*; do [ -e "$k" ] || continue; [ "$k" = i18n ] && continue; cp -Rp "$k" "$dst.part/hesdk/" || exit 1; done ) \
    || { rm -rf "$dst.part"; die "로그인 정보를 복사하지 못했어요."; }
  # 키가 있는데 못 떴으면 멈춰요. 키가 아예 없으면 meta에 적어 둬요 (바꿀 때 그 키를 지우기만 해요)
  : > "$dst.part/meta"
  for k in $HESDK_KEYS; do
    i=$((i + 1))
    if ! w reg export "$k" "$(winpath "$dst.part/reg$i.reg")" /y >/dev/null 2>&1 || [ ! -s "$dst.part/reg$i.reg" ]; then
      rm -f "$dst.part/reg$i.reg"
      if w reg query "$k" >/dev/null 2>&1; then rm -rf "$dst.part"; die "로그인 정보를 복사하지 못했어요."; fi
      echo "reg$i=absent" >> "$dst.part/meta"
    fi
  done
  printf 'name=%s\nsaved=%s\nwinuser=%s\nflavor=%s\nwine=%s\n' "$2" "$(date '+%Y-%m-%d %H:%M')" "$(win_user)" "$(setting runtime_flavor)" "$(runtime_active)" >> "$dst.part/meta"
  chmod -R go-rwx "$dst.part"
  rm -rf "$dst"; mv "$dst.part" "$dst"
}
cmd_account() { # list | save <이름> | use <id> | delete <id>
  local id dir d f k i name u
  case "${1:-list}" in
    list)
      for dir in "$ACCOUNTS_DIR"/*/; do
        dir="${dir%/}"; case "$dir" in *.part) continue ;; esac   # 저장하다 끊긴 것
        [ -f "$dir/meta" ] || continue
        echo "account=$(basename "$dir")|$(account_meta "$dir" name)|$(account_meta "$dir" saved)"
      done
      return 0 ;;
    save)
      name="$(printf '%s' "${2:-}" | LC_ALL=C tr -d '\n\r|' | cut -c1-40)"; [ -n "$name" ] || die "계정 이름을 넣어 주세요."
      account_guard
      mkdir -p "$ACCOUNTS_DIR"; chmod 700 "$ACCOUNTS_DIR"
      id="$(date +%Y%m%d-%H%M%S)"
      account_snapshot "$ACCOUNTS_DIR/$id" "$name"
      wine_settle 2>/dev/null
      echo "account_saved=$id" ;;
    use)
      id="${2:-}"; case "$id" in ""|*/*|.*) die "계정 이름이 올바르지 않아요: %s" "$id" ;; esac
      dir="$ACCOUNTS_DIR/$id"; [ -f "$dir/meta" ] || die "그런 계정 스냅샷이 없어요: %s" "$id"
      account_guard
      u="$(win_user)"
      { [ "$(account_meta "$dir" winuser)" = "$u" ] && [ "$(account_meta "$dir" flavor)" = "$(setting runtime_flavor)" ]; } || die "이 계정은 다른 Wine(Windows 사용자 %s)에서 저장해서 여기서는 쓸 수 없어요. 게임에서 다시 로그인한 뒤 새로 저장해 주세요." "$(account_meta "$dir" winuser), $(account_meta "$dir" flavor)"
      # Wine 판이 바뀌었으면 알리기만 해요 (로그인 열쇠는 Windows 사용자 이름에 묶여서, 판만 달라도 보통은 열려요)
      f="$(account_meta "$dir" wine)"
      [ -z "$f" ] || [ "$f" = "$(runtime_active)" ] || warn "이 계정은 다른 Wine 판(%s)에서 저장했어요. 바꾼 뒤 로그인을 다시 하라고 하면 다시 로그인하고 새로 저장해 주세요." "$f"
      # 스냅샷이 온전한지 먼저 봐요 (레지스트리 파일이 있거나, 저장할 때 키가 없었다고 적혀 있어야 해요)
      i=0; for k in $HESDK_KEYS; do
        i=$((i + 1))
        [ -s "$dir/reg$i.reg" ] || [ "$(account_meta "$dir" "reg$i")" = absent ] || die "그런 계정 스냅샷이 없어요: %s" "$id"
      done
      # 바꾸기 전 상태를 ‘직전 상태’로 떠 둬요 (잘못 바꿨으면 그걸로 되돌려요)
      # ‘직전 상태’로 되돌릴 때도 지금 로그인을 잃지 않게 옆에 떠 뒀다가, 바꾸기가 끝나면 그게 새 ‘직전 상태’가 돼요
      local prev_new=""
      if [ -d "$(hesdk_dir)/Data" ]; then
        if [ "$id" = previous ]; then prev_new="$ACCOUNTS_DIR/.previous-new"; rm -rf "$prev_new"; account_snapshot "$prev_new" "previous"
        else account_snapshot "$ACCOUNTS_DIR/previous" "previous"; fi
      fi
      # 스냅샷 파일을 옆 폴더에 먼저 다 복사한 뒤에, 지금 로그인 파일(번역 파일 i18n 빼고)을 비우고 옮겨 넣어요.
      # 복사가 중간에 실패해도 지금 로그인은 그대로고, 스냅샷에 없는 파일이 남아 두 계정이 섞이지도 않아요.
      d="$(hesdk_dir)"; mkdir -p "$d"
      f="$(mktemp -d "$(dirname "$d")/.hesdk-swap.XXXXXX")"
      cp -Rp "$dir/hesdk/." "$f/" || { rm -rf "$f"; die "로그인 정보를 넣지 못했어요."; }
      ( cd "$d" && for k in * .[!.]*; do [ -e "$k" ] || continue; [ "$k" = i18n ] && continue; rm -rf "${d:?}/$k"; done ) || { rm -rf "$f"; die "로그인 정보를 넣지 못했어요."; }
      ( cd "$f" && for k in * .[!.]*; do [ -e "$k" ] || continue; mv "$k" "$d/" || exit 1; done ) || { rm -rf "$f"; die "로그인 정보를 넣지 못했어요."; }
      rm -rf "$f"
      # 레지스트리도 키를 지운 뒤 넣어요 (스냅샷에 없는 값, 예: 캐릭터가 없던 계정의 GameRoleId_SG가 남지 않게)
      i=0; bad=0
      for k in $HESDK_KEYS; do
        i=$((i + 1)); f="$dir/reg$i.reg"
        # 없던 키를 지우라고 해도 실패로 나와요. 남아 있는데 못 지웠으면 두 계정이 섞이니 바꿨다고 하지 않아요
        if ! w reg delete "$k" /f >/dev/null 2>&1; then
          if w reg query "$k" >/dev/null 2>&1 || ! w reg query 'HKCU\Software' >/dev/null 2>&1; then bad=1; fi
        fi
        if [ -f "$f" ]; then w reg import "$(winpath "$f")" >/dev/null 2>&1 || { bad=1; warn "레지스트리 값을 넣지 못했어요: %s" "$(basename "$f")"; }; fi
      done
      wine_settle 2>/dev/null
      if [ -n "$prev_new" ] && [ -f "$prev_new/meta" ]; then rm -rf "$ACCOUNTS_DIR/previous"; mv "$prev_new" "$ACCOUNTS_DIR/previous" || missed "keep the login from before the switch"; fi
      [ $bad = 0 ] || die "로그인 정보를 넣지 못했어요."   # ‘직전 상태’로 돌아갈 수 있어요
      echo "account_used=$id" ;;
    delete)
      id="${2:-}"; case "$id" in ""|*/*|.*) die "계정 이름이 올바르지 않아요: %s" "$id" ;; esac
      [ -d "$ACCOUNTS_DIR/$id" ] && rm -rf "${ACCOUNTS_DIR:?}/$id"
      echo "account_deleted=$id" ;;
    *) die "account 뒤에 list, save, use, delete 가운데 하나를 주세요." ;;
  esac
}
