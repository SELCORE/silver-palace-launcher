# shellcheck shell=bash
# profile: settings as a code

# 맥 칩마다 잘 되는 설정을 디스코드 같은 데 코드 한 줄로 나누게 해요. 코드는 "SPP1-" + base64url(줄마다 키=값) + "-" + 확인 값 8자리.
# 들어가는 것: 그래픽 엔진과 DirectX, MetalFX, Metal 4, 그래픽 메모리 상한, Retina, DX11 프레임 제한, 화면 Hz, 그리고 게임 그래픽
# (프레임 제한, 수직 동기, 품질 단계). 칩, 메모리, macOS는 참고로만 넣어요. 계정, 경로, 환경 변수, 프록시는 넣지 않고, 계정 정지
# 위험이 있는 실험 설정(tpshell, 레이 트레이싱, FSR→MetalFX)과 Wine 종류(내려받기가 있어요)도 넣지 않아요.
# 불러올 때는 아는 키만, 값마다 설정과 같은 검사를 거쳐서 써요. 게임 그래픽은 게임이 꺼져 있을 때만 쓰고, 그 전에 백업해요.
PROFILE_KEYS="engine dx metalfx metal4 vram_cap retina dxmt_fps refresh_hz"
PROFILE_GUS="FrameRateLimit bUseVSync sg.ResolutionQuality sg.ViewDistanceQuality sg.AntiAliasingQuality sg.ShadowQuality sg.GlobalIlluminationQuality sg.ReflectionQuality sg.PostProcessQuality sg.TextureQuality sg.EffectsQuality sg.FoliageQuality sg.ShadingQuality sg.LandscapeQuality"
profile_gus_sec() { case "$1" in sg.*) echo ScalabilityGroups ;; *) echo /Script/Engine.GameUserSettings ;; esac; }
b64url() { base64 | tr -d '\n=' | tr '+/' '-_'; }
b64url_d() { local t; t="$(tr -- '-_' '+/')"; while [ $(( ${#t} % 4 )) -ne 0 ]; do t="$t="; done; printf '%s' "$t" | base64 -D 2>/dev/null || printf '%s' "$t" | base64 -d 2>/dev/null; }
profile_sum() { printf '%s' "$1" | shasum -a 256 | cut -c1-8; }
profile_payload() {
  local k v f
  echo "v=1"
  echo "chip=$(mac_chip | tr -cd 'A-Za-z0-9 ' | head -c 24)"
  echo "mem=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 ))"
  echo "macos=$(macos_version)"
  for k in $PROFILE_KEYS; do echo "$k=$(setting "$k")"; done
  f="$(gus_file)"
  if [ -f "$f" ]; then
    for k in $PROFILE_GUS; do v="$(ini_get "$f" "$(profile_gus_sec "$k")" "$k")"; [ -z "$v" ] || echo "g.$k=$v"; done
  fi
}
profile_decode() { # <코드>  확인한 키=값 줄을 찍어요 (틀리면 die)
  local c="${1:-}" body sum txt
  c="$(printf '%s' "$c" | tr -d ' \t\r\n')"
  # 맥 기본 bash 3.2는 정규식 반복 횟수가 255까지라 길이는 따로 재요
  [ "${#c}" -le 3020 ] && [[ "$c" =~ ^SPP1-([A-Za-z0-9_-]{8}[A-Za-z0-9_-]*)-([0-9a-f]{8})$ ]] || die "설정 코드가 아니에요. SPP1-로 시작하는 코드를 통째로 붙여 넣어 주세요."
  body="${BASH_REMATCH[1]}"; sum="${BASH_REMATCH[2]}"
  [ "$(profile_sum "$body")" = "$sum" ] || die "코드가 잘렸거나 바뀌었어요. 다시 복사해 주세요."
  txt="$(printf '%s' "$body" | b64url_d)" || die "코드를 읽지 못했어요."
  printf '%s\n' "$txt" | LC_ALL=C awk -F= -v keys=" $PROFILE_KEYS " -v gus=" $PROFILE_GUS " '
    NF < 2 { next }
    { k = $1; v = substr($0, length(k) + 2) }
    k == "chip" { gsub(/[^A-Za-z0-9 ]/, "", v); print "chip=" substr(v, 1, 24); next }
    length(v) > 16 { next }
    (k == "mem" || k == "v") && v ~ /^[0-9]+$/ { print; next }
    k == "macos" && v ~ /^[0-9.]+$/ { print; next }
    index(keys, " " k " ") && v ~ /^[A-Za-z0-9.]+$/ { print; next }
    k ~ /^g\./ && index(gus, " " substr(k, 3) " ") && (v ~ /^-?[0-9]+$/ || v ~ /^-?[0-9]+\.[0-9]+$/ || v == "True" || v == "False") { print; next }'
}
cmd_profile() { # export | show <코드> | import <코드>
  local c b k v kv lines f n=0 skip=0
  case "${1:-}" in
    export)
      b="$(profile_payload | b64url)"
      echo "profile=SPP1-$b-$(profile_sum "$b")" ;;
    show)
      profile_decode "${2:-}" | sed 's/^/profile_item=/' ;;
    import)
      lines="$(profile_decode "${2:-}")"
      game_up && die "게임을 끈 뒤에 불러와 주세요."
      grep -q '^g\.' <<< "$lines" && { f="$(gus_file)"; [ -f "$f" ] && config_backup manual >/dev/null; }
      while IFS= read -r kv; do
        k="${kv%%=*}"; v="${kv#*=}"
        case "$k" in
          chip|mem|macos|v) ;;
          g.*) if [ -n "${f:-}" ] && [ -f "$f" ]; then ini_set "$f" "$(profile_gus_sec "${k#g.}")" "${k#g.}" "$v"; n=$((n + 1)); else skip=$((skip + 1)); fi ;;
          engine) if [ "$v" != "$(setting engine)" ] && ( cmd_engine "$v" ) >/dev/null 2>&1; then n=$((n + 1)); elif [ "$v" = "$(setting engine)" ]; then n=$((n + 1)); else skip=$((skip + 1)); fi ;;
          *) if ( cmd_set "$k" "$v" ) >/dev/null 2>&1; then n=$((n + 1)); else skip=$((skip + 1)); fi ;;
        esac
      done <<< "$lines"
      echo "profile_applied=$n"; echo "profile_skipped=$skip" ;;
    *) die "profile 뒤에 export, show, import 가운데 하나를 주세요." ;;
  esac
}
