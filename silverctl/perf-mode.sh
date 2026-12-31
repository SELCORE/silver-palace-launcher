# shellcheck shell=bash
# perf-mode: one choice for game graphics, battery, heavy features and the kind of Wine

# 성능 설정 (설정 > 그래픽 맨 위): 조용히 quiet, 균형 balanced, 성능 performance, 저사양 low 가운데 하나.
#   quiet, balanced, performance  게임 그래픽 프리셋 (preset_values). balanced와 performance는 배터리가 있는 맥이면 배터리일 때 ‘조용히’도 켜요.
#                                 저사양 Wine을 쓰고 있었으면 기본 Wine으로 (내려받기가 있어서 앱이 해요: runtime_suggest=)
#   low                           저사양 모드과 같아요 (cmd_low_spec): ‘조용히’ 그래픽, 무거운 기능 끄기, 저사양 Wine
# 지금 무엇인지는 적어 두지 않고 진짜 값에서 읽어요: 게임 메뉴나 다른 설정에서 바꾼 것이 그대로 보이고, 쓰던 사람의 값은 고르기 전까지
# 아무것도 바뀌지 않아요. 넷 중 어느 것과도 다르면 custom이고, 무엇이 다른지를 perf_diff로 알려요.
PERF_PICK="$APP_HOME/.perf-mode"   # 마지막에 고른 것. 게임 안에서 그래픽을 바꾼 뒤 ‘어느 것과 비슷한지’를 말할 때만 봐요
PERF_LOW_KEYS="metal4 metalfx raytracing fsr_metalfx vram_cap"   # LOW_SPEC_SET 가운데 게임 성능에 닿는 것
perf_graphics() { # 게임 그래픽이 어느 프리셋인가요: quiet|balanced|performance|other, 게임 설정 파일이 아직 없고 고른 것도 없으면 none
  local f p now ours was fps
  p="$(setting start_preset)"; [ -z "$p" ] || { echo "$p"; return 0; }   # 다음 게임시작 때 들어가요
  f="$(gus_file)"; [ -f "$f" ] || { echo none; return 0; }
  if [ -f "$POWER_MARK" ]; then   # 배터리라서 잠깐 ‘조용히’예요: 돌아갈 그래픽을 봐요
    first_line "$POWER_MARK"; [ -z "$REPLY" ] || [ ! -f "$BACKUP_DIR/$REPLY/$GUS_REL" ] || f="$BACKUP_DIR/$REPLY/$GUS_REL"
  fi
  now="$(preset_lines_of "$f")"
  if [ -f "$REC_MARK" ]; then   # 녹화 모드가 잠깐 넣은 프레임 제한이면 넣기 전 값으로
    ours=""; was=""; read -r ours was < "$REC_MARK" || true
    fps="$(sed -n 's/^g.FrameRateLimit=//p' <<< "$now")"
    if [ -n "$ours" ] && [ "$fps" = "$ours" ]; then now="$(sed "s/^g.FrameRateLimit=.*/g.FrameRateLimit=$was/" <<< "$now")"; fi
  fi
  perf_preset_of "$now"
}
perf_preset_of() { # <preset_lines_of의 줄>  값이 다 같은 프리셋, 없으면 other
  local p fps q t now
  now="$(sed 's/\.0*$//' <<< "$1")"   # 게임은 60을 60.000000으로 적어요
  for p in quiet balanced performance; do
    read -r fps q t <<< "$(preset_values "$p")"
    if [ "$now" = "$(preset_lines "$fps" "$q" "$t" | sed 's/\.0*$//')" ]; then echo "$p"; return 0; fi
  done
  echo other
}
perf_wine_free() { lite_ready && ! runtime_custom && [ "$(setting runtime_flavor)" != arm64 ]; }   # 기본과 저사양 Wine 사이를 오갈 수 있나요
cmd_perf_mode() { # [quiet|balanced|performance|low|none]  없으면 지금 무엇인지만. none은 게임을 켜 보기 전에만: 게임이 고르는 그래픽 그대로
  local m="${1:-}" REPLY
  case "$m" in
    "") perf_mode_lines; return 0 ;;
    quiet|balanced|performance|low) ;;
    none) [ ! -f "$(gus_file)" ] || die "성능 설정은 quiet, balanced, performance, low 가운데 하나예요." ;;
    *) die "성능 설정은 quiet, balanced, performance, low 가운데 하나예요." ;;
  esac
  game_up && die "게임을 끈 뒤에 바꿔 주세요."
  if [ "$m" = low ]; then
    cmd_low_spec on >/dev/null
    if perf_wine_free; then perf_wine lite; fi
  else
    if [ -f "$LOW_SPEC_SAVED" ]; then low_spec_settings_back || die "설정을 되돌리지 못했어요 (저장 공간이 모자랄 수 있어요)."; fi
    if [ "$m" = none ]; then cmd_set start_preset "" >/dev/null
    elif [ -f "$(gus_file)" ]; then cmd_preset "$m" >/dev/null
    else cmd_set start_preset "$m" >/dev/null; fi   # 게임 설정 파일은 게임을 한 번 켜야 생겨요
    case "$m" in balanced|performance) if has_battery && [ "$(setting power_preset)" != 1 ]; then cmd_set power_preset 1 >/dev/null; fi ;; esac
    rm -f "$LOW_SPEC_SAVED" "$APP_HOME/low-spec.fsrmark"   # 맨 끝에: 여기까지 못 오면 다시 눌렀을 때 이어서 돌려요
    if perf_wine_free; then perf_wine standard; fi
  fi
  if [ "$m" = none ]; then rm -f "$PERF_PICK"
  else
    echo "$m" | write_file "$PERF_PICK" || missed "note the picked performance mode"
  fi
  perf_mode_lines "$m"
}
perf_wine() { # <standard|lite>  깔린 Wine은 앱이 바꿔 끼워요. 아직 없으면 고르기만 해요: 처음 준비할 때 그 판을 받아요
  [ "$(setting runtime_flavor)" != "$1" ] || return 0
  if [ -x "$WINE_DIR/bin/wine" ]; then echo "runtime_suggest=$1"; else cmd_set runtime_flavor "$1" >/dev/null; fi
}
# 찍는 줄: perf_mode=quiet|balanced|performance|low|custom|none, perf_near=<custom일 때 가장 비슷한 것, 모르면 빈칸>,
#   perf_diff=<그것과 다른 것: graphics battery wine와 PERF_LOW_KEYS의 이름>, perf_back=<저사양을 고르기 전 설정으로 돌아갈 수 있나 0/1>,
#   perf_pending=<고른 그래픽이 다음 게임시작 때 들어가나 0/1>, perf_on_battery=<배터리라서 지금은 ‘조용히’인가 0/1>
perf_mode_lines() { # [방금 고른 것]  그 그래픽이 정말 들어갔는지도 확인해요
  local g near="" diff="" k kv low=0 lite=0
  g="$(perf_graphics)"
  if [ -n "${1:-}" ] && [ "$g" != "${1/low/quiet}" ]; then die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"; fi
  [ "$(setting runtime_flavor)" != lite ] || lite=1
  if [ -f "$LOW_SPEC_SAVED" ] || { [ $lite = 1 ] && [ "$g" = quiet ]; }; then low=1; fi
  if [ $low = 1 ]; then
    near=low
    [ "$g" = quiet ] || diff=" graphics"
    for kv in $LOW_SPEC_SET; do k="${kv%%=*}"
      case " $PERF_LOW_KEYS " in *" $k "*) [ "$(setting "$k")" = "${kv#*=}" ] || diff="$diff $k" ;; esac
    done
    if [ $lite = 0 ] && perf_wine_free; then diff="$diff wine"; fi
  elif [ "$g" != none ]; then
    near="$g"
    if [ "$g" = other ]; then
      diff=" graphics"; first_line "$PERF_PICK"
      case "$REPLY" in quiet|balanced|performance) near="$REPLY" ;; *) near="" ;; esac
    fi
    case "$near" in balanced|performance) if [ "$(setting power_preset)" != 1 ] && has_battery; then diff="$diff battery"; fi ;; esac
    if [ $lite = 1 ] && ! runtime_custom; then diff="$diff wine"; fi
  fi
  if [ -n "$diff" ]; then echo "perf_mode=custom"; else echo "perf_mode=${near:-none}"; fi
  echo "perf_near=$near"; echo "perf_diff=${diff# }"
  flag01 perf_back test -f "$LOW_SPEC_SAVED"
  flag01 perf_pending test -n "$(setting start_preset)"
  flag01 perf_on_battery test -f "$POWER_MARK"
}
