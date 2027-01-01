#!/bin/bash
# swaps the launcher app after it quits, and puts the old one back when the new one can't start
# 런처가 꺼지길 기다렸다가 같은 폴더 안에서 이름만 바꿔 갈아 끼워요. 실패하면 원래 앱으로 되돌려요.
#   kind=update: 받은 새 런처로 바꾸고, 지금 런처는 <prev>에 남겨 둬요 (되돌리기용)
#   kind=back:   <prev>에 남겨 둔 이전 런처로 되돌려요 (지금 런처는 지워요)
# relaunch: 0 다시 열지 않아요, 1 다시 열어요, 2 창 없이 뒤에서 다시 열어요
dir="$1" app="$2" ver="$3" pid="$4" relaunch="$5" kind="${6:-update}" prev="${7:-}" from="${8:-}" bundle="${9:-Silver Palace Launcher.app}"
parent="$(dirname "$app")"
if [ "$kind" = back ]; then new="$prev/$bundle"; else new="$dir/new.noindex/$bundle"; fi
stage_new="$parent/.${bundle%.app}.update-new.app" stage_old="$parent/.${bundle%.app}.update-old.app"
result() { printf '%s\n' "$*" > "$dir/result"; echo "$*"; }
running() { ps -axo comm= | grep -F "$app/Contents/MacOS/" >/dev/null; }
move_app() { for _ in $(seq 10); do mv "$app" "$stage_old" 2>/dev/null && return 0; sleep 0.3; done; return 1; }   # 막 켰던 앱은 잠깐 못 옮길 수 있어요
# 새 앱(stage_new)을 앱 자리에 놓고 있던 앱은 stage_old로 빼요. 1: 지금 앱을 못 옮겼어요, 2: 새 앱을 못 넣어서 도로 뒀어요
# 둘을 한 번에 맞바꿔요: 이름을 두 번 바꾸면 그 사이에 전원이 나갔을 때 앱이 없어요 (맥에서 24번 끊어서 1번 나왔어요)
put_in() {
  if [ -x "$dir/swap" ]; then
    for _ in $(seq 10); do
      "$dir/swap" exchange "$stage_new" "$app" >/dev/null 2>&1
      case $? in 0) mv "$stage_new" "$stage_old"; return 0 ;; 1) sleep 0.3 ;; *) break ;; esac   # 1: 막 켰던 앱이라 잠깐 막혔을 수 있어요. 나머지는 이 디스크나 맥에서 안 되는 거예요
    done
  fi
  move_app || return 1
  mv "$stage_new" "$app" 2>/dev/null && return 0
  mv "$stage_old" "$app"; return 2
}
undo_new() { if [ "$kind" = back ]; then mv "$stage_new" "$new" 2>/dev/null || rm -rf "$stage_new"; else rm -rf "$stage_new"; fi; }
trap '' HUP INT TERM   # 앱을 끄고 바로 로그아웃해도 이름을 바꾸는 사이에 끊겨서 앱이 없어지지 않게
if [ -n "$pid" ]; then
  for _ in $(seq 1 600); do kill -0 "$pid" 2>/dev/null || break; [ -f "$dir/cancel" ] && exit 0; sleep 0.1; done
  # 그만두라고 했거나, 기다리는 사이에 사람이 런처를 다시 열었으면 켜진 앱 밑에서 바꾸지 않아요. 받아 둔 건 다음에 써요.
  [ -f "$dir/cancel" ] && exit 0
  if ! kill -0 "$pid" 2>/dev/null && running; then exit 0; fi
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
elif put_in; then
  if [ "$kind" = update ] && [ -n "$prev" ] && rm -rf "$prev" && mkdir -p "$prev" && mv "$stage_old" "$prev/$bundle" 2>/dev/null; then :
  else rm -rf "$stage_old" 2>/dev/null || mv "$stage_old" "$HOME/.Trash/${bundle%.app} (old).app" 2>/dev/null; fi
  rm -rf "$dir/new.noindex"
  if [ "$kind" = back ]; then result "back $ver $from"; else result "ok $ver"; fi
elif [ $? = 1 ]; then
  undo_new; result "fail 지금 런처를 옮기지 못했어요."
else
  undo_new; result "fail 새 런처로 바꾸지 못해서 원래 런처로 되돌렸어요."
fi
rmdir "$lock" 2>/dev/null; trap - EXIT   # 이 뒤는 지켜보기만 해요: 새 런처가 다시 업데이트하려 해도 막지 않게
[ "$relaunch" != 0 ] || exit 0
swapped=0; [ "$kind" = update ] && [ "$(cat "$dir/result" 2>/dev/null)" = "ok $ver" ] && swapped=1

if [ "$relaunch" = 2 ]; then how=(-g -j "$app" --args --silver-background); else how=("$app"); fi
# 새 런처는 켜지면 맨 먼저 결과(result)를 읽어 가요. 읽어 갔으면 제대로 켜진 거예요. 읽기 전에 꺼졌으면 못 켜진 거고요.
# open -W는 앱이 꺼질 때까지 기다려요. 켜지자마자 꺼지는 앱은 프로세스 목록에서 못 볼 때가 많아서, open이 끝난 걸로 알아요.
starts() { # 켜 보고 지켜봐요. 0: 켜졌어요 (또는 느리지만 살아 있어요), 1: 결과를 읽기 전에 꺼졌거나 30초 안에 안 떴어요
  local i seen=0 o r=0
  open -W "${how[@]}" >/dev/null 2>&1 & o=$!
  for ((i = 0; i < ${SILVER_WATCH:-600}; i++)); do
    [ -f "$dir/result" ] || break
    if running; then seen=1; elif [ $seen = 1 ] || ! kill -0 "$o" 2>/dev/null || [ $i -ge $((${SILVER_WATCH:-600} / 2)) ]; then
      sleep 0.3; [ -f "$dir/result" ] && ! running && { r=1; break; }   # 읽자마자 끈 것일 수 있어서 한 번 더 봐요
    fi
    sleep 0.1
  done
  { kill -KILL "$o" && wait "$o"; } 2>/dev/null   # 기다리던 open만 꺼요. 런처는 그대로 있어요
  return $r
}
[ $swapped = 1 ] && [ -d "$prev/$bundle" ] || { open "${how[@]}"; exit 0; }
# 한 번 못 켜진 것으로는 되돌리지 않아요 (맥이 바쁘거나 사람이 바로 껐을 수 있어요). 두 번째도 그러면 이전 런처를 도로 둬요.
starts && exit 0
starts && exit 0
old="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$prev/$bundle/Contents/Info.plist" 2>/dev/null)"
[ -n "$old" ] && codesign --verify --deep --strict "$prev/$bundle" 2>/dev/null || exit 0
mkdir "$lock" 2>/dev/null || exit 0; trap 'rmdir "$lock" 2>/dev/null' EXIT
rm -rf "$stage_new" "$stage_old"
mv "$prev/$bundle" "$stage_new" 2>/dev/null || exit 0
if running; then mv "$stage_new" "$prev/$bundle"; exit 0; fi   # 그사이에 떴어요 (느린 맥이거나 사람이 열었어요): 켜진 앱 밑에서 바꾸지 않아요
if put_in; then
  rm -rf "$stage_old"; result "back $old $ver"   # 이전 런처가 이걸 읽고 그 새 버전을 다시 깔지 않아요
  open "${how[@]}"
else mv "$stage_new" "$prev/$bundle" 2>/dev/null; fi
exit 0
