# shellcheck shell=bash
# find-game: a game that was already downloaded somewhere else, finding it and bringing it in

GAME_IMPORT="$APP_HOME/.game-import"   # 가져오는 중인 복사본. C 드라이브 밖에 둬요: 안에 두면 find_exes가 반쪽 게임을 깔린 게임으로 알아요
GAME_OLD="$APP_HOME/.game-old"         # 바꿔 끼우는 동안 비켜 둔, 그 자리에 있던 게임
VOLUMES=/Volumes
FIND_GAME_MAX=40   # 한 곳을 이만큼(초)까지만 찾아요 (느린 외장 디스크)

# 폴더 아래의 게임 폴더 (SilverPalaceClient.exe가 있는 곳), 한 줄에 하나. 게임 데이터 속과 Windows 폴더에는 들어가지 않아요.
game_in() { # <폴더> <깊이>
  { timed "$FIND_GAME_MAX" find "$1/" -mindepth 1 -maxdepth "$2" \( -name '.*' -o -iname windows -o -name Content -o -name '*.backupdb' -o -name node_modules \) -prune \
    -o -type f -iname 'SilverPalaceClient[.]exe' -print 2>/dev/null || true; } | sed -e 's|/[^/]*$||' -e 's|//|/|g'
}
# 다 받은 게임인가요: 게임 데이터가 있고, 공식 실행기가 받던 조각이 없어요
game_whole() { # <게임 폴더>
  local paks
  paks="$(find "$1" -maxdepth 4 -type d -name Paks 2>/dev/null | head -n 1 || true)"
  [ -n "$paks" ] && [ -n "$(find "$paks" -type f -size +0 \( -name '*.pak' -o -name '*.ucas' \) 2>/dev/null | head -n 1 || true)" ] \
    && [ -z "$(find "$1/Downloading" -type f 2>/dev/null | head -n 1 || true)" ]
}
# 찾아볼 곳: "<이름> <깊이> <폴더>". 그냥 부르면 macOS가 허락을 묻지 않는 곳만, all이면 다른 앱의 보관함(Whisky)과 외장 디스크까지요.
# 다운로드, 문서, 데스크탑은 보지 않아요 (권한 창이 떠요).
game_places() { # [all]
  local d lib="$HOME/Library/Application Support"
  for d in "$lib/CrossOver/Bottles"/*/drive_c; do echo "crossover 7 $d"; done
  for d in "$STABLE_HOME_NAME" "Beta $STABLE_HOME_NAME"; do
    if [ "${1:-}" = all ] || [ ! -L "$lib/$d" ]; then echo "launcher 7 $lib/$d/prefix/drive_c"; fi
  done
  echo "wine 7 $HOME/.wine/drive_c"
  [ "${1:-}" = all ] || return 0
  d="$(defaults read com.codeweavers.CrossOver BottleDir 2>/dev/null || true)"   # 보관함 자리를 옮긴 CrossOver
  case "$d" in \~/*) d="$HOME/${d#??}" ;; esac
  if [ -n "$d" ]; then echo "crossover 8 $d"; fi
  for d in "$HOME/Library/Containers/com.isaacmarovitz.Whisky/Bottles"/*/drive_c; do echo "whisky 7 $d"; done
  for d in "$HOME/Applications"/*/*.app/Contents/SharedSupport/prefix/drive_c; do echo "wrapper 7 $d"; done
  echo "folder 9 $HOME/Games"
  for d in "$VOLUMES"/*; do
    [ ! -L "$d" ] || continue                              # 맥 자신의 디스크
    case "$(fs_at "$d")" in ""|smbfs|nfs|afpfs|webdav|cifs|autofs) continue ;; esac   # 네트워크 디스크는 멈출 수 있어요
    [ ! -e "$d/Backups.backupdb" ] && [ ! -e "$d/backup_manifest.plist" ] || continue   # 타임머신 백업
    echo "disk 9 $d"
  done
}
# 찾은 것마다 "found=<이름>|<바이트>|<폴더>". 읽기만 해요. 이 런처 안에 있는 게임은 빼요.
cmd_find_games() { # [--all]
  local kind depth place dir real home seen=$'\n' n=0
  home="$(home_real)"
  while read -r kind depth place; do
    [ -d "$place" ] || continue
    [ "${1:-}" != --all ] || note "찾는 곳: %s" "$place"
    while IFS= read -r dir; do
      real="$(cd "$dir" 2>/dev/null && pwd -P)" || continue
      case "$real/" in "$home"/*) continue ;; esac
      case "$seen" in *$'\n'"$real"$'\n'*) continue ;; esac   # 같은 곳을 두 길로 찾았어요 (링크)
      seen="$seen$real"$'\n'
      game_whole "$real" || continue
      echo "found=$kind|$(( $(kb_of "$real") * 1024 ))|$real"; n=$((n + 1))
    done < <(game_in "$place" "$depth")
  done < <(game_places "$([ "${1:-}" != --all ] || echo all)")
  echo "found_count=$n"
}

# 가져오기: 옆(GAME_IMPORT)에 다 복사하고 맞춰 본 다음에만 자리를 바꿔요. 도중에 꺼지거나 공간이 모자라도 있던 게임은 그대로예요.
game_import_settle() { # 끊긴 가져오기를 치워요: 비켜 둔 게임은 새 게임이 제자리에 있을 때만 지우고, 아니면 되돌려요
  if [ -d "$GAME_IMPORT" ]; then copy_stop "$GAME_IMPORT" || true; rm -rf "${GAME_IMPORT:?}"; fi
  [ -d "$GAME_OLD" ] || return 0
  if [ -n "$(game_exe_at "$GAME_ROOT")" ]; then rm -rf "${GAME_OLD:?}"
  else rmdir "$GAME_ROOT" 2>/dev/null || true; mkdir -p "$(dirname "$GAME_ROOT")"; ren "$GAME_OLD" "$GAME_ROOT"; fi   # 빈 폴더만 치워요
}
game_import_heal() { # 강제로 꺼진 가져오기가 남긴 것을 치워요 (반쪽 복사본은 수십 GB일 수 있어요). 가져오는 중이면 건드리지 않아요
  { [ -d "$GAME_IMPORT" ] || [ -d "$GAME_OLD" ]; } && [ "$CHANGE_MINE" = 0 ] && ! change_live && change_begin import-heal || return 0
  game_import_settle || true
  change_end
}
game_exe_at() { find "$1" -maxdepth 4 -type f \( -iname 'SilverPalaceClient[.]exe' -o -iname '*-Win64-Shipping.exe' \) 2>/dev/null | head -n 1 || true; }
# 파일마다 "<크기> <경로>". ._와 .DS_Store는 맥이 외장 디스크에 만드는 것이라 복사하면 사라져요
game_list() { (cd "$1" && find . -type f ! -name '._*' ! -name .DS_Store -exec wc -c {} + | awk '!(NF == 2 && $2 == "total") {sub(/^ +/, ""); print}' | LC_ALL=C sort); }
game_same() { local a; a="$(game_list "$1")" && [ -n "$a" ] && [ "$a" = "$(game_list "$2")" ]; }   # 목록을 못 만들면(빈 글) 같다고 하지 않아요
game_import_end() { # <끝 코드>
  trap '' HUP INT TERM PIPE
  if [ -n "$COPY_PID" ]; then kill "$COPY_PID" 2>/dev/null || true; wait "$COPY_PID" 2>/dev/null || true; fi
  keep_awake_off
  game_import_settle || true
  silver_report "$1"
}
cmd_link_game() { # <게임 폴더>  게임이 든 윗폴더를 줘도 돼요
  need_prefix
  local src="${1:?게임 폴더를 주세요}" game real home kb free cloned=0
  [ -d "$src" ] || die "폴더가 없어요: %s" "$src"
  # 외장 디스크, 다운로드, 문서 폴더는 macOS가 앱마다 허락을 받아요: 못 읽으면 먼저 멈추고 어디서 허락하는지 알려요
  ls "$src" >/dev/null 2>&1 || die "맥이 이 폴더를 읽지 못하게 막았어요. 시스템 설정 > 개인정보 보호 및 보안 > 파일 및 폴더에서 Silver Palace Launcher를 허용해 주세요: %s" "$src"
  game="$(game_in "$src" 1 | head -n 1 || true)"
  [ -n "$game" ] || game="$(game_in "$src" 6 | head -n 1 || true)"
  if [ -z "$game" ] && [ -n "$(game_exe_at "$src")" ]; then game="$src"; fi
  [ -n "$game" ] || die "이 폴더에서 실버 팰리스를 찾지 못했어요. SilverPalaceClient.exe가 들어 있는 폴더를 골라 주세요: %s" "$src"
  real="$(cd "$game" && pwd -P)"; home="$(home_real)"
  case "$real/" in "$home"/*) die "이 폴더는 이미 런처의 게임 자리예요. 다른 곳에 있는 게임 폴더를 골라 주세요: %s" "$src" ;; esac
  case "$home/" in "$real"/*) die "이 폴더는 이미 런처의 게임 자리예요. 다른 곳에 있는 게임 폴더를 골라 주세요: %s" "$src" ;; esac
  wine_idle || die "게임과 공식 실행기를 끈 뒤에 가져와 주세요."
  game_import_settle
  trap 'game_import_end $?' EXIT
  keep_awake_on -i
  say "게임 파일 가져오기"
  # 같은 APFS 디스크면 복제(공간 거의 안 씀), 아니면 복사. cp -c는 복제가 안 되면 공간을 보지 않고 그냥 복사하니, 되는 자리인지 먼저 봐요
  if [ "$(mount_of "$real")" = "$(mount_of "$home")" ] && [ "$(fs_type "$home")" = apfs ] && cp -cR "$real" "$GAME_IMPORT" 2>/dev/null; then cloned=1; fi
  if [ $cloned = 0 ]; then
    rm -rf "${GAME_IMPORT:?}"
    kb="$(kb_of "$real")"; free="$(free_bytes "$home")"; free="${free:-0}"
    [ "$((free / 1024))" -gt $((kb + 1048576)) ] || die "공간이 모자라요: %s GB가 필요한데 %s GB 남았어요." "$((kb / 1048576 + 2))" "$((free / 1073741824))"
    copy_progress "$real" "$GAME_IMPORT" "$kb" || die "게임 폴더를 가져오지 못했어요. 남은 공간과 원본 폴더를 확인해 주세요: %s" "$src"
  fi
  game_same "$real" "$GAME_IMPORT" || die "게임 폴더를 가져오지 못했어요. 남은 공간과 원본 폴더를 확인해 주세요: %s" "$src"
  # 앞의 wine_idle처럼 이 런처의 Wine만 봐요: 정식 앱이나 CrossOver의 실행기는 떠 있어도 돼요 (다 복사한 다음에 버리지 않게)
  if wine_running; then die "게임과 공식 실행기를 끈 뒤에 가져와 주세요."; fi
  mkdir -p "$GAME_ROOT"
  { ren "$GAME_ROOT" "$GAME_OLD" && ren "$GAME_IMPORT" "$GAME_ROOT"; } || die "게임 폴더를 가져오지 못했어요. 남은 공간과 원본 폴더를 확인해 주세요: %s" "$src"
  note "가져왔어요: %s" 'C:\Games\SilverPalace'
  EXES_WHY=link-game find_exes
  echo "imported=1"
}
