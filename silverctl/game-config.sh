# shellcheck shell=bash
# game-config: the game's own settings files: presets, language, button icons, HDR, ray tracing

# 게임이 자기 메뉴에서 바꾸는 사용자 설정 파일만 다뤄요 (Saved/Config, Saved/LocalCache). 게임 프로그램 파일은 건드리지
# 않고, 게임이 꺼져 있을 때만 써요 (켜져 있으면 게임이 끝날 때 자기 값으로 덮어써요).
# 프리셋은 GameUserSettings.ini의 프레임 제한과 품질 단계(sg.*)만 바꿔요. 해상도, 화면 모드, 안티에일리어싱,
# 초해상도, 프레임 생성, 레이 트레이싱은 그대로 둬요.
BACKUP_DIR="$APP_HOME/backups"
POWER_MARK="$APP_HOME/.preset-battery"        # 배터리라서 ‘조용히’로 바꿔 둔 상태예요 (전원을 꽂으면 되돌려요)
saved_dir() { # 게임 폴더 안 Saved (이 게임은 여기에 써요, 맥 2026-12-12). 없으면 언리얼 기본 자리(AppData/Local)도 봐요
  local g a
  g="$(game_dir)/SilverPalace/Saved"
  if [ ! -f "$g/Config/WindowsClient/GameUserSettings.ini" ]; then
    for a in "$DRIVE_C"/users/crossover/AppData/Local/SilverPalace/Saved "$DRIVE_C"/users/*/AppData/Local/SilverPalace/Saved; do
      [ -f "$a/Config/WindowsClient/GameUserSettings.ini" ] && { echo "$a"; return; }
    done
  fi
  echo "$g"
}
GUS_REL="Config/WindowsClient/GameUserSettings.ini"
gus_file() { echo "$(saved_dir)/$GUS_REL"; }
# 백업할 파일 (Saved 기준 상대 경로)
CONFIG_FILES="$GUS_REL Config/WindowsClient/Engine.ini LocalCache/GraphicsQuality.json"
ini_awk() { LC_ALL=C awk "$@"; }   # 맥의 awk는 UTF-8이 아닌 바이트를 만나면 멈춰요
ini_set() { # <파일> <섹션> <키> <값>  키가 있으면 값을 바꾸고, 없으면 섹션 끝에 (섹션이 없으면 파일 끝에) 넣어요. 줄 끝 CR은 지켜요
  local f="$1" sec="$2" key="$3" val="$4" cr="" src="$1"
  LC_ALL=C grep -q $'\r$' "$f" 2>/dev/null && cr=$'\r'
  [ -f "$f" ] || src=/dev/null
  write_from "$f" ini_awk -v sec="[$sec]" -v key="$key" -v val="$val" -v cr="$cr" '
    function flush() { if (insec && !done) { print key "=" val cr; done = 1 } }
    { line = $0; sub(/\r$/, "", line) }
    line ~ /^\[/ { flush(); insec = (line == sec) }
    insec && index(line, key "=") == 1 { if (!done) print key "=" val cr; done = 1; next }
    { print }
    END { flush(); if (!done) { print sec cr; print key "=" val cr } }' "$src"
}
keep_original() { # <설정 파일> <백업 이름>  처음 바꾸기 전 원본을 한 번만 떠 둬요. 못 뜨면(디스크가 가득 차면) 실패하고 반쪽은 남기지 않아요
  { [ ! -f "$BACKUP_DIR/$2" ] && [ -f "$1" ]; } || return 0
  mkdir -p "$BACKUP_DIR" && cp -p "$1" "$BACKUP_DIR/$2.tmp" 2>/dev/null && mv -f "$BACKUP_DIR/$2.tmp" "$BACKUP_DIR/$2" && return 0
  rm -f "$BACKUP_DIR/$2.tmp"; return 1
}
ini_all() { # <설정 파일> <함수> [인자…]  여러 값을 한꺼번에: 옆의 복사본에 다 쓴 다음에만 바꿔 넣어요. 함수는 복사본을 맨 끝 인자로 받고, 하나라도 못 쓰면 실패해야 해요
  local f="$1" t="$1.all.$$"; shift
  if cp -p "$f" "$t" 2>/dev/null && "$@" "$t" && mv -f "$t" "$f" 2>/dev/null; then return 0; fi
  rm -f "$t"; return 1
}
ini_get() { # <파일> <섹션> <키>  그 섹션의 값을 찍어요 (없으면 빈 줄). 줄 끝 CR은 떼요
  ini_awk -v sec="[$2]" -v key="$3" '{ sub(/\r$/, "") } /^\[/ { s = ($0 == sec) }
    s && index($0, key "=") == 1 { v = substr($0, length(key) + 2) } END { print v }' "$1" 2>/dev/null || true
}
preset_values() { # <quiet|balanced|performance>  "프레임제한 품질단계 텍스처단계"
  case "$1" in
    quiet) echo "60 1 2" ;; balanced) echo "60 2 3" ;; performance) echo "120 3 3" ;;
    *) die "프리셋은 quiet, balanced, performance 가운데 하나예요." ;;
  esac
}
PRESET_SG="ViewDistance Shadow GlobalIllumination Reflection PostProcess Effects Foliage Shading Landscape"   # 품질 단계를 함께 맞추는 sg 묶음
preset_write() { # <프리셋>
  local f vals fps q t
  f="$(gus_file)"; vals="$(preset_values "$1")"; read -r fps q t <<< "$vals"
  [ -f "$f" ] || die "게임 설정 파일이 아직 없어요. 게임을 한 번 켰다가 꺼 주세요."
  game_values_put "$f" "$(preset_lines "$fps" "$q" "$t")" || die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$f"   # lint: ok dies-in-or only with SILVER_CORE=only, for tests
}
preset_lines() { # <프레임 제한> <품질 단계> <텍스처 단계>
  local g
  echo "g.FrameRateLimit=$1.000000"
  for g in $PRESET_SG; do echo "g.sg.${g}Quality=$2"; done
  echo "g.sg.TextureQuality=$3"
}
game_values_put() { # <GameUserSettings.ini> <g.키=값 줄들>  여러 값을 한 번에 써요: 다 쓰거나, 하나도 안 바꿔요 (Swift 판: core/SharedSettings.swift)
  local CORE_FACTS=""
  if core_on; then core_fact file "$1"; core_fact values "$2"; if core_do put-game-values; then return 0; fi; fi
  ini_all "$1" game_values_set "$2"
}
game_values_set() { # <g.키=값 줄들> <설정 파일>
  local kv k
  while IFS= read -r kv; do k="${kv%%=*}"; k="${k#g.}"; ini_set "$2" "$(profile_gus_sec "$k")" "$k" "${kv#*=}" || return 1; done <<< "$1"
}
cmd_preset() { # <quiet|balanced|performance>
  local p="${1:?프리셋}"
  preset_values "$p" >/dev/null
  game_up && die "게임을 끈 뒤에 그래픽 설정을 바꿔 주세요."
  config_backup auto >/dev/null
  preset_write "$p"
  rm -f "$POWER_MARK"   # 직접 고른 프리셋이 이제 원래 설정이에요
  [ -z "$(setting start_preset)" ] || cmd_set start_preset "" >/dev/null   # 처음 설정에서 고른 프리셋은 이제 안 써요
  echo "preset=$p"
}
# 저사양 모드 (고급 탭 단추 하나): 게임이 멈추거나 그래픽이 깨질 때 먼저 해 볼 값을 한꺼번에 켜요. 켜기 전 값은 low-spec.saved에
# 적어 두고 off로 그대로 돌려요. 게임 그래픽은 ‘조용히’ 프리셋 (그 전 게임 설정은 수동 백업으로 떠 둬요). 저사양 Wine으로
# 바꾸는 건 내려받기가 있어서 앱이 따로 해요 (runtime_suggest=lite).
LOW_SPEC_SAVED="$APP_HOME/low-spec.saved"
LOW_SPEC_SET="metal4=0 metalfx=0 raytracing=0 fsr_metalfx=0 vram_cap=1 metal_hud=0 wine_log=0 mem_guard=1 launcher_close=1"
setting_back() { # <이름> <값>  적어 둔 값으로 돌려요. 지금 못 쓰면 1. 이제는 안 받는 값이면(그 Wine이 없어졌거나) 기록만 남기고 넘어가요
  if ( cmd_set "$1" "$2" ) >/dev/null 2>&1 </dev/null; then return 0; fi
  missed "set $1 back to '$2'"
  ( cmd_set "$1" "$(setting "$1")" ) >/dev/null 2>&1 </dev/null   # 쓸 수는 있나요
}
low_spec_settings_back() { # 저사양이 바꿔 둔 설정만 켜기 전 값으로 (게임 그래픽과 Wine 종류는 빼고). 하나라도 못 쓰면 1, 기록은 부른 쪽이 지워요
  local k v bad=0
  while IFS='=' read -r k v; do
    case " $LOW_SPEC_SET " in *" $k="*) setting_back "$k" "$v" || bad=1 ;; esac
  done < "$LOW_SPEC_SAVED"
  return $bad
}
cmd_low_spec() { # <on|off>
  local kv k v b="" bad=0 again=0
  game_up && die "게임을 끈 뒤에 바꿔 주세요."
  case "${1:-}" in
    on)
      if [ -f "$LOW_SPEC_SAVED" ]; then again=1; else
        mkdir -p "$APP_HOME"
        # 배터리 때문에 ‘조용히’로 바꿔 둔 상태면, 그 전 원래 설정 백업(POWER_MARK)을 되돌릴 자리로 써요.
        # 백업을 못 뜨면 켜지 않아요: 되돌릴 자리 없이 켜면, 나중에 껐을 때 그래픽이 ‘조용히’로 남고 아무도 몰라요
        if [ -f "$POWER_MARK" ] && [ -d "$BACKUP_DIR/$(cat "$POWER_MARK")" ]; then b="backup=$(cat "$POWER_MARK")"
        elif ! b="$( (config_backup manual) 2>/dev/null)" && [ -f "$(gus_file)" ]; then
          die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"
        fi
        {
          for kv in $LOW_SPEC_SET; do k="${kv%%=*}"; echo "$k=$(setting "$k")"; done
          echo "runtime_flavor=$(setting runtime_flavor)"
          echo "start_preset=$(setting start_preset)"
          [ -z "$b" ] || echo "config_$b"
        } | write_file "$LOW_SPEC_SAVED" || die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"
        # FSR 다리가 Engine.ini에 넣은 값의 기록도 떠 둬요: 끌 때 Engine.ini를 백업으로 되돌리면 그 값도 돌아와서 기록이 다시 맞아요
        rm -f "$APP_HOME/low-spec.fsrmark"; [ ! -f "$FSR_FG_MARK" ] || cp -p "$FSR_FG_MARK" "$APP_HOME/low-spec.fsrmark" || { rm -f "$LOW_SPEC_SAVED"; die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"; }
      fi
      # 처음 설정에서 고른 프리셋이 ‘조용히’를 덮지 않게. 게임 설정 파일이 아직 없으면 생긴 뒤에 ‘조용히’를 넣어요
      if [ ! -f "$(gus_file)" ]; then cmd_set start_preset quiet >/dev/null
      elif [ -n "$(setting start_preset)" ]; then cmd_set start_preset "" >/dev/null; fi
      for kv in $LOW_SPEC_SET; do cmd_set "${kv%%=*}" "${kv#*=}" >/dev/null; done
      # 이미 켜져 있었으면 그 뒤에 게임에서 바꾼 그래픽은 어디에도 없어요: 덮기 전에 떠 둬요
      if [ $again = 1 ] && [ -f "$(gus_file)" ] && [ "$(perf_preset_of "$(preset_lines_of "$(gus_file)")")" = quiet ]; then again=0; fi
      if ( [ $again = 0 ] || config_backup auto; preset_write quiet ) >/dev/null 2>&1; then rm -f "$POWER_MARK"; echo "preset=quiet"; else echo "preset=skipped"; fi
      if lite_ready && ! runtime_custom && [ "$(setting runtime_flavor)" = standard ]; then echo "runtime_suggest=lite"; fi   # 직접 깐 Wine은 안 바꿔요
      echo "low_spec=on" ;;
    off)
      [ -f "$LOW_SPEC_SAVED" ] || { echo "low_spec=off"; return 0; }
      while IFS='=' read -r k v; do
        case "$k" in
          config_backup)
            if ( cmd_config_restore "$v" ) >/dev/null 2>&1; then
              [ ! -f "$APP_HOME/low-spec.fsrmark" ] || mv "$APP_HOME/low-spec.fsrmark" "$FSR_FG_MARK" || bad=1
            else
              missed "put the game settings $v back after low spec"
              [ -z "$(find "$BACKUP_DIR/$v" -type f -print 2>/dev/null)" ] || bad=1   # 백업을 지웠으면 돌아갈 데가 없어요
            fi ;;
          start_preset) [ "$v" = "$(setting start_preset)" ] || setting_back start_preset "$v" || bad=1 ;;
          runtime_flavor) runtime_custom || [ "$v" = "$(setting runtime_flavor)" ] || echo "runtime_suggest=$v" ;;
        esac
      done < "$LOW_SPEC_SAVED"
      low_spec_settings_back || bad=1
      [ $bad = 0 ] || die "설정을 되돌리지 못했어요 (저장 공간이 모자랄 수 있어요)."   # 켜기 전 값의 기록은 둬요: 다시 누르면 이어서 돌려요
      rm -f "$LOW_SPEC_SAVED" "$APP_HOME/low-spec.fsrmark"
      echo "low_spec=off" ;;
    *) die "low-spec 뒤에 on 또는 off를 주세요." ;;
  esac
}
# 배터리라서 ‘조용히’로 바꿔 둔 값(프레임 제한과 품질 단계)만 백업 값으로 돌려요. 그 사이에 바꾼 다른 설정(해상도 등)은 그대로 둬요
preset_restore() { # <백업 id>
  local b="$BACKUP_DIR/$1/$GUS_REL" f
  f="$(gus_file)"
  [ -f "$b" ] && [ -f "$f" ] || return 1
  game_up && return 1
  ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before a change"
  b="$(preset_lines_of "$b")"
  [ -z "$b" ] || game_values_put "$f" "$b"
}
preset_lines_of() { # <백업한 설정 파일>  거기 있는 값만
  local g v
  v="$(ini_get "$1" /Script/Engine.GameUserSettings FrameRateLimit)"; [ -z "$v" ] || echo "g.FrameRateLimit=$v"
  for g in $PRESET_SG Texture; do
    v="$(ini_get "$1" ScalabilityGroups "sg.${g}Quality")"; [ -z "$v" ] || echo "g.sg.${g}Quality=$v"
  done
}
config_backup() { # [auto|battery|manual]  게임 설정 파일을 backups/<때>-<종류>/ 아래로 떠 둬요. auto는 최근 10개만 남겨요
  local kind="${1:-manual}" id src f n=0 old
  case "$kind" in auto|battery|manual) ;; *) kind=manual ;; esac
  src="$(saved_dir)"
  id="$(date +%Y%m%d-%H%M%S)-$kind"
  while [ -e "$BACKUP_DIR/$id" ]; do sleep 1; id="$(date +%Y%m%d-%H%M%S)-$kind"; done   # 같은 초에 두 번이면 1초 기다려요
  for f in $CONFIG_FILES; do
    [ -f "$src/$f" ] || continue
    # 반쪽 백업을 남기지 않아요: 나중에 그걸로 되돌리면 게임 설정이 깨져요
    { mkdir -p "$BACKUP_DIR/$id/$(dirname "$f")" && cp -p "$src/$f" "$BACKUP_DIR/$id/$f"; } || { rm -rf "${BACKUP_DIR:?}/$id"; die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$BACKUP_DIR"; }
    n=$((n + 1))
  done
  [ "$n" -gt 0 ] || die "백업할 게임 설정 파일이 없어요. 게임을 한 번 켰다가 꺼 주세요."
  if [ "$kind" = auto ]; then   # 데이터 폴더 경로에 빈칸이 있어서 줄 단위로 읽어요
    { ls -1d "$BACKUP_DIR"/*-auto 2>/dev/null || true; } | sort -r | tail -n +11 | while IFS= read -r old; do rm -rf "$old"; done
  fi
  echo "backup=$id"
}
cmd_config_backup() { config_backup "${1:-manual}"; }
cmd_config_backups() { # 백업 목록: 새것부터 "backup=<id>" (이름이 날짜로 시작하는 것만: prefix-broken-*은 게임 설정 백업이 아니에요)
  local d
  for d in "$BACKUP_DIR"/[0-9]*/; do [ -d "$d" ] || continue; echo "backup=$(basename "$d")"; done | sort -r
  return 0
}
cmd_config_restore() { # <백업 id>
  local id="${1:?백업}" src dst f tmp n=0
  case "$id" in */*|.*|"") die "백업 이름이 올바르지 않아요: %s" "$id" ;; esac
  src="$BACKUP_DIR/$id"; [ -d "$src" ] || die "그런 백업이 없어요: %s" "$id"
  game_up && die "게임을 끈 뒤에 되돌려 주세요."
  dst="$(saved_dir)"
  # 되돌릴 백업을 먼저 옮겨 두고, 지금 상태를 떠 둬요 (그 자동 백업이 오래된 자동 백업을 지워도 되돌릴 것은 남아요)
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/silver-restore.XXXXXX")" || die "설정을 되돌리지 못했어요 (저장 공간이 모자랄 수 있어요)."
  cp -Rp "$src/." "$tmp/" 2>/dev/null || { rm -rf "$tmp"; die "설정을 되돌리지 못했어요 (저장 공간이 모자랄 수 있어요)."; }
  ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before a change"
  # 파일마다 옆에 다 쓴 뒤 바꿔 넣어요: 중간에 실패해도 반쪽 설정 파일이 남지 않아요
  for f in $CONFIG_FILES; do
    [ -f "$tmp/$f" ] || continue
    if mkdir -p "$dst/$(dirname "$f")" && cp -p "$tmp/$f" "$dst/$f.restore.$$" 2>/dev/null && mv -f "$dst/$f.restore.$$" "$dst/$f"; then
      n=$((n + 1))
    else
      rm -f "$dst/$f.restore.$$"; rm -rf "$tmp"; die "설정을 되돌리지 못했어요 (저장 공간이 모자랄 수 있어요)."
    fi
  done
  rm -rf "$tmp"
  [ "$n" -gt 0 ] || die "그런 백업이 없어요: %s" "$id"
  rm -f "$POWER_MARK"
  echo "restored=$id"
}
# 게임 안 설정은 Saved/LocalCache/Common.json 의 GameSetting > LocalCommonSetting 에 숫자 번호로 저장돼요.
# "140000":{"value":N} (여러 줄) 이 글자 언어로 보여요. N은 게임 실행 파일에 든 EHeSDKLanguageCode 순서(0부터) + 1로 봐요.
# 한국어 맥의 5(ko)와 "러시아어로 10을 적었더니 스페인어가 나왔다"는 제보에 둘 다 맞아요. 공식 실행기 목록 순서와는 한국어 다음부터 달라요.
# 음성(140001)은 따로 받는 음성 팩이 있어야 해서 건드리지 않아요. 게임이 꺼져 있을 때 그 숫자 하나만 바꾸고 나머지 글자는 그대로 둬요.
GAME_LANGS="zh_CN zh_TW en_US ja_JP ko_KR fr_FR de_DE ru_RU th_TH es_LA id_ID pt_BR"
game_lang_index() { # <공식 코드>  게임 설정에 적는 번호 (1부터), 목록에 없으면 실패
  local c n=0
  for c in $GAME_LANGS; do n=$((n + 1)); [ "$c" = "$1" ] && { echo "$n"; return 0; }; done
  return 1
}
game_lang_apply() {
  local code f want cur
  code="$(setting game_lang)"; [ -n "$code" ] || return 0
  want="$(game_lang_index "$code")" || return 0
  f="$(saved_dir)/LocalCache/Common.json"
  [ -f "$f" ] || return 0   # 게임을 처음 켜기 전에는 파일이 없어요 (게임이 만든 뒤 다음 게임시작 때 맞춰요)
  # 이 파일은 줄을 나눠 써요 ("140000":{ / "value":5 / }) 그래서 파일 전체를 한 번에 봐요. 딱 한 군데일 때만 바꿔요
  cur="$(perl -0777 -ne '@m = /"140000":\{\s*"value":\s*(\d+)/g; print $m[0] if @m == 1' "$f")"
  [ -n "$cur" ] && [ "$cur" != "$want" ] || return 0
  mkdir -p "$BACKUP_DIR"   # 바꾸기 바로 전 것과, 처음 바꾸기 전 원본을 남겨요
  keep_original "$f" Common.json.original || return 1
  cp -p "$f" "$BACKUP_DIR/Common.json.before-lang" || missed "back up the game language file"
  # perl은 파일 끝 줄바꿈 유무까지 그대로 둬요 (이 파일은 줄바꿈 없이 끝나요)
  write_from "$f" perl -0777 -pe 's/("140000":\{\s*"value":\s*)\d+/${1}'"$want"'/' "$f" || return 1
  echo "game_lang_applied=$code"
}
# 게임은 컨트롤러를 XInput으로만 읽어서 듀얼센스에도 Xbox 버튼(Y A X)을 보여 줘요. 게임 안 메뉴에는 고르는 곳이 없지만
# 게임에 콘솔 변수 SP.KeyIcon.ForceDeviceSet(-1 자동, 0 키보드·마우스, 1 Xbox, 2 PS5)이 있어요. 사용자 설정 파일
# Engine.ini의 [SystemSettings]에 이 값을 적어 그림을 고정해요 (설정 pad_icons: ps=2, xbox=1). game은 그 줄을 지워서
# 게임 기본(자동)으로 둬요. 게임 프로그램 파일은 건드리지 않고, 게임이 꺼져 있을 때만 써요.
PAD_ICON_KEY="SP.KeyIcon.ForceDeviceSet"
ini_del() { # <파일> <섹션> <키>  그 섹션에서 그 키의 줄을 지워요
  write_from "$1" ini_awk -v sec="[$2]" -v key="$3" '{ line = $0; sub(/\r$/, "", line) } line ~ /^\[/ { s = (line == sec) }
    s && index(line, key "=") == 1 { next } { print }' "$1"
}
pad_icons_apply() {
  local f want cur
  case "$(setting pad_icons)" in ps) want=2 ;; xbox) want=1 ;; *) want="" ;; esac
  f="$(saved_dir)/Config/WindowsClient/Engine.ini"
  [ -d "$(dirname "$f")" ] || return 0   # 게임을 처음 켜기 전에는 폴더가 없어요 (다음 게임시작 때 맞춰요)
  cur="$(ini_get "$f" SystemSettings "$PAD_ICON_KEY")"
  [ "$cur" != "$want" ] || return 0
  mkdir -p "$BACKUP_DIR"   # 처음 바꾸기 전 원본을 남겨요
  keep_original "$f" Engine.ini.original || return 1
  if [ -z "$want" ]; then ini_del "$f" SystemSettings "$PAD_ICON_KEY" || return 1
  else [ -f "$f" ] || : > "$f"; ini_set "$f" SystemSettings "$PAD_ICON_KEY" "$want" || return 1; fi
  echo "pad_icons_applied=$(setting pad_icons)"
}
# 게임 안 웹 화면(User Center, 로그인 창)은 Chromium(CEF)이에요. Wine에서는 그 GPU 프로세스가 그래픽을 못 만들어 6번 죽으면
# Chromium이 "GPU process isn't usable. Goodbye."로 게임까지 꺼 버려요 (#12: D3DMetal 4.0b4 + DX12, DX11에서는 로그인 창이 까매요).
# 게임의 콘솔 변수 r.CEFGPUAcceleration=0이면 웹 화면을 GPU 없이 그려서 안 죽어요 (#12 제보자 확인). 그래서 게임시작 때마다
# Engine.ini의 [SystemSettings]에 적어요. web_gpu=1이면 우리가 적은 줄만 지워요. 게임 프로그램 파일은 건드리지 않아요.
WEB_GPU_KEY="r.CEFGPUAcceleration"
WEB_GPU_MARK="$APP_HOME/.web-gpu-applied"
web_gpu_apply() {
  local f; f="$(saved_dir)/Config/WindowsClient/Engine.ini"
  [ -d "$(dirname "$f")" ] || return 0   # 게임을 처음 켜기 전에는 폴더가 없어요 (다음 게임시작 때 맞춰요)
  if [ "$(setting web_gpu)" = 1 ]; then
    [ -f "$WEB_GPU_MARK" ] || return 0
    [ ! -f "$f" ] || ini_del "$f" SystemSettings "$WEB_GPU_KEY" || return 1   # 표시를 두면 다음에 다시 해요
    rm -f "$WEB_GPU_MARK"; echo "web_gpu_applied=1"; return 0
  fi
  [ "$(ini_get "$f" SystemSettings "$WEB_GPU_KEY")" != 0 ] || return 0
  mkdir -p "$BACKUP_DIR"   # 처음 바꾸기 전 원본을 남겨요
  keep_original "$f" Engine.ini.original || return 1
  [ -f "$f" ] || : > "$f"
  [ -e "$WEB_GPU_MARK" ] || : > "$WEB_GPU_MARK" || return 1   # 표시가 먼저예요: 쓰고 나서 끊기면 우리가 적은 줄인지 몰라서 못 지워요
  ini_set "$f" SystemSettings "$WEB_GPU_KEY" 0 || return 1
  echo "web_gpu_applied=0"
}
# FSR 프레임 생성 -> MetalFX (fsr_metalfx): 게임 메뉴에서 프레임 생성을 FSR로 골라도 게임이 켤 때 읽는 Engine.ini의
# r.FidelityFX.FI.Load가 0으로 남아 FSR 프레임 생성이 안 불려요 (맥 2026-12-19: 1과 r.Streamline.DLSSG.Load=0으로 고치자 돌았어요).
# 다리를 쓸 수 있을 때는 게임시작 때 이 두 줄을 맞추고, 원래 값을 표시 파일에 남겨 두었다가 끄면 되돌려요.
FSR_FG_KEYS="r.FidelityFX.FI.Load=1 r.Streamline.DLSSG.Load=0"
FSR_FG_MARK="$APP_HOME/.fsr-fg-applied"
ini_sections_of() { # <파일> <키>  그 키가 나오는 섹션 이름을 모두, 한 줄에 하나씩 (없으면 SystemSettings)
  ini_awk -v key="$2" '{ sub(/\r$/, "") } /^\[/ { sec = substr($0, 2, length($0) - 2) }
    index($0, key "=") == 1 && !seen[sec]++ { print sec; f = 1 } END { if (!f) print "SystemSettings" }' "$1" 2>/dev/null || echo SystemSettings
}
fsr_fg_apply() {
  local f kv k v sec old; f="$(saved_dir)/Config/WindowsClient/Engine.ini"
  [ -d "$(dirname "$f")" ] || return 0   # 게임을 처음 켜기 전에는 폴더가 없어요 (다음 게임시작 때 맞춰요)
  if ! fsr_metalfx_dir >/dev/null; then
    [ -f "$FSR_FG_MARK" ] || return 0
    while IFS='|' read -r sec k old; do   # 우리가 바꾼 값을 원래대로 (원래 없던 줄은 지워요)
      [ -n "$k" ] || continue
      if [ -z "$old" ]; then [ ! -f "$f" ] || ini_del "$f" "$sec" "$k" || return 1; else ini_set "$f" "$sec" "$k" "$old" || return 1; fi
    done < "$FSR_FG_MARK"
    rm -f "$FSR_FG_MARK"; echo "fsr_fg_applied=0"; return 0
  fi
  [ -f "$f" ] || : > "$f"
  for kv in $FSR_FG_KEYS; do
    k="${kv%%=*}"; v="${kv#*=}"
    # 같은 키가 여러 섹션에 있으면 모두 맞춰요 (한 곳만 고치면 게임이 다른 섹션의 값을 읽을 수 있어요)
    while IFS= read -r sec; do
      [ -n "$sec" ] || continue
      old="$(ini_get "$f" "$sec" "$k")"
      [ "$old" != "$v" ] || continue
      mkdir -p "$BACKUP_DIR"   # 처음 바꾸기 전 원본을 남겨요
      keep_original "$f" Engine.ini.original || return 1
      grep -qF "$sec|$k|" "$FSR_FG_MARK" 2>/dev/null || printf '%s|%s|%s\n' "$sec" "$k" "$old" >> "$FSR_FG_MARK" || return 1
      ini_set "$f" "$sec" "$k" "$v" || return 1
    done < <(ini_sections_of "$f" "$k")
  done
  echo "fsr_fg_applied=1"
}
# DirectX 선택: 공식 실행기를 거쳐 켜면 게임 인자(-dx11)를 넘길 수 없어서, 게임 설정 파일의 RHI 선호 값으로 맞춰요
# (Unreal의 [D3DRHIPreference] PreferredRHI). 자동이면 우리가 넣은 값만 지워요. 파일은 게임을 한 번 켜야 생겨요.
DX_MARK="$APP_HOME/.dx-applied"
DX_CHOSEN="$APP_HOME/.dx-chosen"
dx_settle() {
  [ -f "$(gus_file)" ] && [ ! -f "$DX_CHOSEN" ] || return 0
  # 0.3.26까지는 DirectX 선택이 평소 게임시작에 안 먹었어요. 그때 골라 둔 값이 갑자기 적용되지 않게 한 번 자동으로 돌려요
  # (DX11은 게임 안 로그인 창이 까맣게 나올 수 있어요). 0.3.27부터 고른 값은 cmd_set이 표시해 둬서 그대로 써요.
  [ "$(setting dx)" = auto ] || cmd_set dx auto >/dev/null
  touch "$DX_CHOSEN"
}
dx_apply() {
  local f want cur was; f="$(gus_file)"
  [ -f "$f" ] || return 0
  dx_settle
  # arm64 Wine도 자동이면 아무것도 안 써요 (게임 기본 = DX12). 타이틀 화면은 DX11(DXMT)이 가볍지만 DX11은 그래픽 문제가 있어서 고르는 건 사용자 몫이에요
  case "$(setting dx)" in 11) want=dx11 ;; 12) want=dx12 ;; *) want="" ;; esac
  runtime_arm64 || [ "$(setting engine)" != dxmt ] || [ "$want" != dx12 ] || want=dx11   # DXMT는 DX11만 돼요 (arm64 Wine은 vkd3d로 DX12도 돼요). 자동이면 전처럼 아무것도 안 써요
  if [ -n "$want" ]; then
    # 표시 파일: "<우리가 넣은 값> <넣기 전에 있던 값>". 자동으로 돌아가면 전에 있던 값을 돌려놔요 (없었으면 지워요)
    cur="$(ini_get "$f" D3DRHIPreference PreferredRHI)"
    if [ -f "$DX_MARK" ]; then was="$(awk 'NR==1 {print $2}' "$DX_MARK")"; else was="$cur"; fi
    echo "$want${was:+ $was}" | write_file "$DX_MARK" || return 1   # 원래 값부터 적어요: 바꾸고 나서 끊기면 원래 값을 잃어요
    [ "$cur" = "$want" ] || ini_set "$f" D3DRHIPreference PreferredRHI "$want" || return 1
  elif [ -f "$DX_MARK" ]; then
    was="$(awk 'NR==1 {print $2}' "$DX_MARK")"
    if [ -n "$was" ]; then ini_set "$f" D3DRHIPreference PreferredRHI "$was" || return 1; else ini_del "$f" D3DRHIPreference PreferredRHI || return 1; fi
    rm -f "$DX_MARK"
  fi
}
# 게임 HDR: 맥에서는 HDR로 켜면 화면이 하얗게 뜬 것처럼 뿌옇게 보일 수 있어요 (DXMT는 화면을 HDR10이라고 알려 줘요).
# 그래서 게임시작 때마다 게임 설정의 HDR 출력(bUseHDRDisplayOutput)이 켜져 있으면 끄고, 바꾸기 전 설정을 백업해 둬요.
hdr_off_apply() {
  local f; f="$(gus_file)"
  [ -f "$f" ] || return 0
  case "$(ini_get "$f" /Script/Engine.GameUserSettings bUseHDRDisplayOutput)" in [Tt]rue|1) ;; *) return 0 ;; esac
  ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before a change"
  ini_set "$f" /Script/Engine.GameUserSettings bUseHDRDisplayOutput False || return 1
  echo "hdr_off_applied=1"
}
# 레이 트레이싱을 런처에서 꺼도 게임 설정 파일의 r.RayTracing.EnableinGame=True는 남아요 (게임 메뉴에는 꺼짐으로 보여도요. 맥 12/22).
# D3DMetal로 켤 때 런처 설정이 꺼짐이면 게임시작 때 이 값도 꺼요. arm64 Wine은 D3DMetal을 안 써서 그대로 둬요.
rt_off_apply() {
  local f; f="$(gus_file)"
  [ -f "$f" ] && [ "$(setting raytracing)" != 1 ] && [ "$(engine_current)" = d3dmetal ] && ! runtime_arm64 || return 0
  case "$(ini_get "$f" RayTracing r.RayTracing.EnableinGame)" in [Tt]rue|1) ;; *) return 0 ;; esac
  ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before a change"
  ini_set "$f" RayTracing r.RayTracing.EnableinGame False || return 1
  echo "rt_off_applied=1"
}
# 녹화 모드 (설정 rec_mode): 영상을 찍을 때 쓰는 값을 한 번에. 안전 모드 판에서는 쉬어요.
#   - Metal HUD를 보이게 (rec_hud, wine_env)
#   - 프레임 고정 (rec_fps): 게임 설정 파일의 프레임 제한(FrameRateLimit)을 그 값으로 바꾸고, DXMT면 DXMT의 프레임 제한,
#     FSR 프레임 생성 다리를 쓰면 다리의 제한도 같은 값으로 맞춰요. 녹화 모드를 끄면 다음 게임시작 때 바꾸기 전 값으로 돌려요
#     (그 사이 게임 안에서 프레임 제한을 직접 바꿨으면 그 값을 그대로 둬요).
#   - 커서 숨기기와 알림은 앱이 해요 (silverctl은 창이나 다른 앱을 건드리지 않아요)
REC_MARK="$APP_HOME/.rec-fps"   # "<우리가 넣은 값> <넣기 전 값>"
rec_on() { [ "$(setting rec_mode)" = 1 ] && [ "${SILVER_SAFE:-0}" != 1 ]; }
rec_apply() {
  local f want="" cur ours="" was=""; f="$(gus_file)"
  [ -f "$f" ] || return 0
  if rec_on; then case "$(setting rec_fps)" in 30|60|120) want="$(setting rec_fps).000000" ;; esac; fi
  cur="$(ini_get "$f" /Script/Engine.GameUserSettings FrameRateLimit)"
  if [ -f "$REC_MARK" ]; then read -r ours was < "$REC_MARK" || true; fi
  if [ -n "$want" ]; then
    # 표시가 없거나, 표시를 남긴 뒤 사용자가 게임 안에서 값을 바꿨으면 지금 값이 돌아갈 값이에요
    if [ -z "$ours" ] || [ "$cur" != "$ours" ]; then was="$cur"; fi
    echo "$want $was" | write_file "$REC_MARK" || return 1   # 원래 값부터 적어요 (dx_apply와 같은 까닭)
    if [ "$cur" != "$want" ]; then
      ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before a change"
      ini_set "$f" /Script/Engine.GameUserSettings FrameRateLimit "$want" || return 1
    fi
    echo "rec_fps_applied=${want%%.*}"
  elif [ -n "$ours" ]; then
    if [ "$cur" = "$ours" ] && [ "$was" != "$ours" ]; then   # 넣기 전에 줄이 없었으면 우리가 넣은 줄을 지워요
      if [ -n "$was" ]; then ini_set "$f" /Script/Engine.GameUserSettings FrameRateLimit "$was" || return 1; else ini_del "$f" /Script/Engine.GameUserSettings FrameRateLimit || return 1; fi
      echo "rec_fps_restored=${was%%.*}"
    fi
    rm -f "$REC_MARK"
  else rm -f "$REC_MARK"; fi
}
# 게임이 꺼져 있을 때 게임 설정 파일에서 맞출 것들 (core/GameSettings.swift의 Step). 하나가 안 돼도 나머지는 하고, 게임시작은 늘 이어가요
game_settings_apply() { # <dx|rt_off|hdr_off|game_lang|pad_icons|web_gpu|fsr_fg|rec>...
  local s
  if core_on; then
    case " $* " in *" dx "*) ( dx_settle ) >/dev/null 2>&1 || true ;; esac
    CORE_FACTS=""; core_fact steps "$*"; core_fact saved "$(saved_dir)"; core_flag fsr_bridge fsr_bridge_on; core_flag recording rec_on
    if core_do game-settings; then return 0; fi
  fi
  for s in "$@"; do ( "${s}_apply" ) >/dev/null 2>&1 || missed "apply $s to the game settings"; done
}
fsr_bridge_on() { fsr_metalfx_dir >/dev/null; }
# 처음 설정에서 고른 그래픽 프리셋: 게임 설정 파일은 게임을 한 번 켜야 생겨서, 그다음 게임시작 때 한 번만 적용하고 지워요
start_preset_apply() {
  local p; p="$(setting start_preset)"
  [ -n "$p" ] && [ -f "$(gus_file)" ] || return 0
  ( config_backup auto ) >/dev/null 2>&1 || missed "back up the game settings before a change"
  preset_write "$p"   # 못 쓰면 고른 것을 두고 여기서 끝나요 (다음 게임시작 때 다시 해요)
  cmd_set start_preset "" >/dev/null
}
# 게임시작 직전: 배터리면 ‘조용히’로 바꾸고 원래 설정을 떠 둬요. 전원을 다시 꽂고 켜면 그 설정으로 되돌려요 (power_preset=1)
power_preset() {
  local on; on="$(setting power_preset)"
  { [ "$on" = 1 ] || [ -f "$POWER_MARK" ]; } && [ -f "$(gus_file)" ] || return 0
  if [ "$on" = 1 ] && on_battery; then
    [ -f "$POWER_MARK" ] && return 0
    local id; id="$( (config_backup battery) 2>/dev/null | sed -n 's/^backup=//p')" || id=""
    [ -n "$id" ] || return 0
    # 표시가 먼저예요: 바꾸고 나서 못 적으면 원래대로 돌아갈 길이 없어요
    echo "$id" | write_file "$POWER_MARK" || { missed "note the graphics to go back to"; return 0; }
    if ! ( preset_write quiet ) >/dev/null 2>&1; then missed "set the quiet graphics on battery"; rm -f "$POWER_MARK"; return 0; fi
    note "배터리라서 그래픽을 ‘조용히’로 켜요. 전원을 연결하고 켜면 원래대로 돌아가요."
  elif [ -f "$POWER_MARK" ]; then
    if power_undo; then note "전원이 연결되어 그래픽 설정을 원래대로 되돌렸어요."; fi
  fi
  return 0
}
power_undo() { # ‘조용히’로 바꾸기 전 그래픽으로. 못 되돌리면 표시를 둬서 다음 게임시작 때 다시 해요
  local id; id="$(cat "$POWER_MARK")"
  if ( preset_restore "$id" ) >/dev/null 2>&1; then rm -f "$POWER_MARK"; return 0; fi
  missed "put the graphics from before battery back ($id)"
  [ -f "$BACKUP_DIR/$id/$GUS_REL" ] || rm -f "$POWER_MARK"   # 백업을 지웠으면 돌아갈 데가 없어요
  return 1
}
# 전원이 바뀐 순간 (앱이 macOS 전원 알림을 받으면 불러요): 게임이 꺼져 있으면 게임시작을 기다리지 않고 바로 ‘조용히’로 바꾸거나
# 되돌려요. 게임 중이면 게임 설정 파일을 건드리지 않고 (게임이 끌 때 다시 써요) power_switch=game만 찍어요.
# 찍는 값: power_switch=battery (조용히로 바꿈) | ac (되돌림) | game | none (할 일 없음, 꺼 둔 설정, 게임 설정 파일 없음)
cmd_power_switch() {
  local out
  if [ "$(setting power_preset)" != 1 ] || [ ! -f "$(gus_file)" ]; then echo "power_switch=none"; return 0; fi
  if game_up; then echo "power_switch=game"; echo "on_battery=$(on_battery && echo 1 || echo 0)"; return 0; fi
  out="$(power_preset)"
  [ -z "$out" ] || echo "$out"
  if [ -n "$out" ]; then
    if on_battery; then echo "power_switch=battery"; else echo "power_switch=ac"; fi
  else
    echo "power_switch=none"
  fi
}
