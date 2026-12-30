# shellcheck shell=bash
# display: resolution per screen

# 화면 맞춤 (설정 display_auto, 기본 1): 게임은 주 화면(메뉴 막대가 있는 화면)에서 켜져요. 앱이 그 화면을 SILVER_DISPLAY(포인트@배율)와
# SILVER_REFRESH(Hz)로 넘겨요. 게임시작 때 주 화면이 지난번과 다르면 (외장 모니터를 꽂거나 뺐을 때):
#   - 떠나는 화면에서 쓰던 게임 해상도와 프레임 제한을 그 화면 몫으로 적어 두고
#   - 이 화면에서 쓴 적이 있으면 그 값을, 처음이면 이 화면의 꽉 찬 해상도(Retina 모드면 두 배)를 GameUserSettings.ini에 넣어요.
#     프레임 제한은 떠나는 화면의 Hz와 같았을 때만 (화면에 맞춰 두었던 것) 새 화면의 Hz로 바꿔요.
# 같은 화면이면 아무것도 바꾸지 않고 지금 값만 그 화면 몫으로 적어요 (게임 안에서 고른 해상도가 그대로 남아요). 처음 한 번은 적기만 해요.
DISPLAY_RES="$APP_HOME/display-res"     # 화면마다 한 줄: "<화면> <가로x세로> <프레임 제한> <Hz>"
DISPLAY_LAST="$APP_HOME/.display-last"  # 지난 게임시작의 화면
display_key() { local d="${SILVER_DISPLAY:-}"; [[ "$d" =~ ^[0-9]+x[0-9]+@[0-9]+$ ]] || return 1; echo "$d-$(retina_yn)"; }
display_res_with() { { grep -v "^$1 " "$DISPLAY_RES" 2>/dev/null || true; echo "$1 $2 $3 $4"; } | tail -n 20; }
display_res_get() { awk -v k="$1" '$1 == k {print; exit}' "$DISPLAY_RES" 2>/dev/null || true; }   # 그 화면의 줄
display_res_put() { # <화면> <가로x세로> <프레임 제한> <Hz>
  mkdir -p "$APP_HOME"
  write_from "$DISPLAY_RES" display_res_with "$@"
}
display_put() { # <가로> <세로> <프레임> <지금 프레임> <설정 파일>
  local key
  for key in ResolutionSizeX LastUserConfirmedResolutionSizeX DesiredScreenWidth LastUserConfirmedDesiredScreenWidth; do ini_set "$5" /Script/Engine.GameUserSettings "$key" "$1" || return 1; done
  for key in ResolutionSizeY LastUserConfirmedResolutionSizeY DesiredScreenHeight LastUserConfirmedDesiredScreenHeight; do ini_set "$5" /Script/Engine.GameUserSettings "$key" "$2" || return 1; done
  [ "$3" = "$4" ] || ini_set "$5" /Script/Engine.GameUserSettings FrameRateLimit "$3.000000"
}
display_auto_apply() {
  local f k last w h p cur fps keep hz rec rw rh rfps lrec lfps lhz tw th tmp=0
  [ "$(setting display_auto)" = 1 ] || return 0
  f="$(gus_file)"; [ -f "$f" ] || return 0
  k="$(display_key)" || return 0
  hz="${SILVER_REFRESH:-0}"; [[ "$hz" =~ ^[0-9]+$ ]] || hz=0
  w="$(ini_get "$f" /Script/Engine.GameUserSettings ResolutionSizeX)"; h="$(ini_get "$f" /Script/Engine.GameUserSettings ResolutionSizeY)"
  fps="$(ini_get "$f" /Script/Engine.GameUserSettings FrameRateLimit)"; fps="${fps%%.*}"; [[ "$fps" =~ ^[0-9]+$ ]] || fps=0
  [[ "$w" =~ ^[0-9]+$ ]] && [[ "$h" =~ ^[0-9]+$ ]] || return 0
  cur="${w}x$h"
  # 배터리 ‘조용히’나 녹화 모드가 잠깐 넣어 둔 프레임 제한은 그 화면 몫으로 적지 않고, 바꾸지도 않아요 (끝나면 그쪽이 되돌려요)
  if [ -f "$POWER_MARK" ] || [ -f "$REC_MARK" ]; then tmp=1; fi
  last="$(cat "$DISPLAY_LAST" 2>/dev/null || true)"
  if [ -z "$last" ] || [ "$last" = "$k" ]; then
    keep="$fps"; [ $tmp = 0 ] || read -r _ _ keep _ <<< "$(display_res_get "$k")"
    display_res_put "$k" "$cur" "${keep:--}" "$hz"; echo "$k" > "$DISPLAY_LAST"; return 0
  fi
  lrec="$(display_res_get "$last")"
  read -r _ _ lfps lhz <<< "${lrec:-x x - 0}"
  [ $tmp = 1 ] || lfps="$fps"
  display_res_put "$last" "$cur" "$lfps" "${lhz:-0}"
  rec="$(display_res_get "$k")"
  if [ -n "$rec" ]; then
    read -r _ p rfps _ <<< "$rec"; rw="${p%x*}"; rh="${p#*x}"
  else
    p="${SILVER_DISPLAY%@*}"; tw="${p%x*}"; th="${p#*x}"
    if [ "$(retina_yn)" = y ]; then tw=$((tw * 2)); th=$((th * 2)); fi
    rw=$tw; rh=$th; rfps=$fps
    if [[ "${lhz:-0}" =~ ^[0-9]+$ ]] && [ "${lhz:-0}" -gt 0 ] && [ "$fps" = "$lhz" ] && [ "$hz" -gt 0 ]; then rfps=$hz; fi
  fi
  if [ $tmp = 1 ]; then keep=-; [ -z "$rec" ] || keep="$rfps"; rfps="$fps"
  else [[ "$rfps" =~ ^[0-9]+$ ]] || rfps="$fps"; keep="$rfps"; fi
  [[ "$rw" =~ ^[0-9]+$ ]] && [[ "$rh" =~ ^[0-9]+$ ]] && [ "$rw" -ge 640 ] && [ "$rh" -ge 360 ] || { echo "$k" > "$DISPLAY_LAST"; return 0; }
  if [ "${rw}x$rh" != "$cur" ] || [ "$rfps" != "$fps" ]; then
    ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before fitting them to the display"
    ini_all "$f" display_put "$rw" "$rh" "$rfps" "$fps" || return 1   # 못 바꿨으면 화면을 적어 두지 않아서 다음에 다시 해요
    say "화면이 바뀌어서 게임 해상도를 %s로 맞췄어요." "${rw}x$rh"
    echo "display_auto=${rw}x$rh $rfps"
  fi
  display_res_put "$k" "${rw}x$rh" "$keep" "$hz"
  echo "$k" > "$DISPLAY_LAST"
}
