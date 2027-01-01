# shellcheck shell=bash
# game-mode: macOS Game Mode

# macOS 게임 모드: 전체 화면 게임이면 macOS가 알아서 켜지만, Wine 게임은 못 알아볼 때가 많아요.
# Xcode에 든 gamepolicyctl로 게임하는 동안만 강제로 켜고, 끝나면 자동으로 돌려놔요.
gamepolicyctl_bin() {
  local c d
  d="$(xcode-select -p 2>/dev/null || true)"
  for c in "$d/usr/bin/gamepolicyctl" /Applications/Xcode.app/Contents/Developer/usr/bin/gamepolicyctl \
           /Applications/Xcode*.app/Contents/Developer/usr/bin/gamepolicyctl "$HOME"/Applications/Xcode*.app/Contents/Developer/usr/bin/gamepolicyctl; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 0
}
game_mode_note() {
  { mkdir -p "$LOG_DIR" && echo "$(date '+%F %T') $*" >> "$GM_LOG"; } 2>/dev/null || return 0
  if [ "$(wc -l < "$GM_LOG" 2>/dev/null || echo 0)" -gt 200 ]; then trim_file "$GM_LOG" 100; fi
}
game_mode_force_begin() {
  local g; g="$(gamepolicyctl_bin)"; [ -n "$g" ] || return 0
  # 표시를 먼저 남겨요. 명령이 오류 코드를 내도 게임 모드가 고정됐을 수 있어서, 게임이 끝나면 언제나 자동으로 돌려놔요
  # (고정된 채로 남으면 Spotlight 색인도 멈춰요).
  mkdir -p "$PLAY_DIR"; { : > "$GM_FORCED"; } 2>/dev/null || return 0   # 표시를 못 남기면 아무도 못 돌려놔요
  if "$g" game-mode set on >/dev/null 2>&1; then game_mode_note "forced on"; else game_mode_note "forcing it on failed (code $?)"; fi
  return 0
}
# 정말 돌아온 걸 본 다음에만 표시를 지워요. 켜진 채로 남으면 맨 앞이 아닌 앱이 모두 코어 몇 개만 쓰게 돼요 (맥 12/23에 그렇게 남아
# 있는 걸 봤어요). 못 돌렸으면 표시에 그때를 적어 두고 game_mode_stale이 1분마다 다시 해요.
game_mode_force_end() {
  [ -f "$GM_FORCED" ] || return 0
  local g; g="$(gamepolicyctl_bin)"
  if [ -n "$g" ] && "$g" game-mode set auto >/dev/null 2>&1 && ! grep -qi 'forced always on' < <("$g" game-mode status 2>/dev/null); then
    rm -f "$GM_FORCED"; game_mode_note "back to automatic"
  else
    game_mode_note "could not set it back to automatic$([ -n "$g" ] || echo ' (no gamepolicyctl)'), trying again in a minute"
    { date +%s > "$GM_FORCED"; } 2>/dev/null || true
  fi
  return 0
}
game_mode_stale() { # 게임도 감시꾼도 없는데 켜진 채로 남은 게임 모드 (감시꾼이 도중에 죽었거나, 지난번에 못 돌렸거나)
  local t
  [ -f "$GM_FORCED" ] || return 0
  if game_up || watch_alive; then return 0; fi
  t="$(cat "$GM_FORCED" 2>/dev/null || true)"
  if [[ "$t" =~ ^[0-9]{1,12}$ ]] && [ $(( $(date +%s) - t )) -ge 0 ] && [ $(( $(date +%s) - t )) -lt 60 ]; then return 0; fi
  game_mode_force_end
}
