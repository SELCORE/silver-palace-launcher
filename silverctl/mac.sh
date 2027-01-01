# shellcheck shell=bash
# mac: what this Mac is: macOS version, Rosetta, memory, power, the recommended settings

# 이슈 #6: 같은 맥이 macOS 26.2에서는 창 없이 메모리만 늘고, 27로 올리니 켜졌어요. 이슈 #7의 맥(26.6.2)은 게임 창까지 떴어요.
# 확인된 맥이 한 대라 막지는 않고 알리기만 해요. 런처 자체는 macOS 14부터 돌아요.
MACOS_GAME_MIN="26 3"   # 이 버전(26.3)보다 낮으면 '안 켜졌다는 보고'를 알려요. Features.swift의 MacNotice.needed와 같은 값
MACOS_RECOMMENDED=27    # 이 버전보다 낮으면 점검에서 업데이트를 권해요. MacNotice.recommended와 같은 값
# macOS 판과 빌드 번호는 한 번만 물어요 (sw_vers 한 번이 맥에서 5ms쯤). 하위 셸에서 물은 값은 남지 않으니, 여러 번 볼
# 명령은 먼저 macos_load를 불러 둬요 (sw_vers 한 번으로 둘 다 읽어요. 그 꼴이 아니면 따로 물어요).
MACOS_V=""; MACOS_B=""
macos_load() {
  local k v
  if [ -n "$MACOS_V" ] && [ -n "$MACOS_B" ]; then return 0; fi
  while read -r k v; do
    case "$k" in ProductVersion:) MACOS_V="$v" ;; BuildVersion:) MACOS_B="$v" ;; esac
  done < <(sw_vers 2>/dev/null || true)
  [ -n "$MACOS_V" ] || MACOS_V="$(sw_vers -productVersion 2>/dev/null || echo 0)"
  [ -n "$MACOS_B" ] || MACOS_B="$(sw_vers -buildVersion 2>/dev/null || echo -)"
}
macos_version() { if [ -n "$MACOS_V" ]; then echo "$MACOS_V"; else sw_vers -productVersion 2>/dev/null || echo 0; fi; }
macos_below_recommended() { local M; M="$(macos_version)"; M="${M%%.*}"; [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -gt 0 ] && [ "$M" -lt $MACOS_RECOMMENDED ]; }
macos_old() { # 모르는 버전이면 거짓
  local v M m rest
  v="$(macos_version)"; M="${v%%.*}"; rest="${v#*.}"
  if [ "$rest" = "$v" ]; then m=0; else m="${rest%%.*}"; fi
  [[ "$M" =~ ^[0-9]+$ ]] && [ "$M" -gt 0 ] || return 1
  [[ "$m" =~ ^[0-9]+$ ]] || m=0
  set -- $MACOS_GAME_MIN
  [ "$M" -lt "$1" ] || { [ "$M" -eq "$1" ] && [ "$m" -lt "$2" ]; }
}
rosetta_ok() { /usr/bin/pgrep -q oahd || /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; }
check_mac() {
  [ "$(uname -m)" = arm64 ] || die "Apple Silicon 맥(M1 이상)에서만 돼요."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "macOS 14 Sonoma 이상이 필요해요."
}
# Rosetta 2: 인텔용 프로그램(Wine)을 돌리는 macOS 구성 요소. 준비(setup)가 없으면 스스로 불러요.
# 암호 없이 되는지 먼저 해 보고, 안 되면 터미널 대신 macOS 암호 창 하나로 설치해요.
cmd_install_rosetta() {
  rosetta_ok && { echo "rosetta=ok"; return 0; }
  say "Rosetta 설치하기"
  timed 600 softwareupdate --install-rosetta --agree-to-license >/dev/null 2>&1 </dev/null || true
  if rosetta_ok; then echo "rosetta=ok"; return 0; fi
  progress - "macOS가 암호를 물으면 맥 로그인 암호를 넣어 주세요."
  osascript -e 'do shell script "/usr/sbin/softwareupdate --install-rosetta --agree-to-license" with administrator privileges' >/dev/null 2>&1 \
    || die "Rosetta를 설치하지 못했어요. 인터넷 연결을 확인하고 다시 해 주세요."
  rosetta_ok || die "Rosetta를 설치하지 못했어요. 인터넷 연결을 확인하고 다시 해 주세요."
  echo "rosetta=ok"
}
macos_major_read() { macos_load; local M="${MACOS_V%%.*}"; if [[ "$M" =~ ^[0-9]+$ ]]; then REPLY="$M"; else REPLY=0; fi; }
on_battery() { grep -q "'Battery Power'" < <(pmset -g batt 2>/dev/null); }   # 파이프로 받으면 grep -q가 먼저 끝나서 pmset이 SIGPIPE로 실패할 수 있어요
# 맥 사양 진단 (처음 켜는 사람용, 설정 > 그래픽에서도): 칩, 메모리, GPU 코어, 팬 없는 에어인지, 배터리, 화면을 읽고 어울리는 설정을
# 골라 줘요. 읽기만 하다가 --apply면 그 값을 한 번에 넣어요. 계정 정지 위험이 있는 실험 설정(tpshell, 레이 트레이싱, 프레임 생성,
# MetalFX)은 고르지 않아요. 찍는 줄: spec_*=, tier=low|mid|high, rec_<설정>=<값> (preset은 게임 그래픽 프리셋, perf는 이 값들이 뜻하는 성능 설정)
AIR_MODELS=" MacBookAir10,1 Mac14,2 Mac14,15 Mac15,12 Mac15,13 Mac16,12 Mac16,13 "   # M1-M4 에어 (모두 팬이 없어요)
mac_air() { # 이 맥이 Apple Silicon 맥북 에어인가요. 모르는 모델 번호는 system_profiler의 모델 이름으로 한 번 보고 적어 둬요
  local m c="$APP_HOME/.mac-air" v=""
  m="$(sysctl -n hw.model 2>/dev/null || true)"
  [ "$(uname -m)" = arm64 ] && [ -n "$m" ] || return 1
  case "$m" in MacBookAir*) return 0 ;; MacBookPro*|Macmini*|iMac*|MacPro*) return 1 ;; esac
  case "$AIR_MODELS" in *" $m "*) return 0 ;; esac
  [ -f "$c" ] && v="$(awk -v m="$m" '$1 == m { print $2; exit }' "$c" 2>/dev/null)"
  if [ -z "$v" ]; then
    case "$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/ { print $2; exit }')" in
      *"MacBook Air"*) v=1 ;; ?*) v=0 ;; *) return 1 ;;   # 못 읽으면 적지 않고 다음에 다시 봐요
    esac
    mkdir -p "$APP_HOME"; echo "$m $v" 2>/dev/null > "$c" || true
  fi
  [ "$v" = 1 ]
}
has_battery() { grep -q InternalBattery < <(pmset -g batt 2>/dev/null); }
# 추천 설정은 초기화이기도 해요: 계정 정지 위험이 있거나 게임이 튕기기 쉬운 것과 직접 넣은 환경 변수를 꺼요. 지금 켜져 있는 것의
# 이름을 rec_off로 알려서 앱이 넣기 전에 보여 줘요.
RECOMMENDED_OFF="raytracing=0 fsr_metalfx=0 env_vars="
recommended_off_now() { # <추천하는 Wine 종류>  지금 켜져 있어서 꺼질 것의 이름
  local kv out=""
  for kv in $RECOMMENDED_OFF; do [ "$(setting "${kv%%=*}")" = "${kv#*=}" ] || out="$out ${kv%%=*}"; done
  [ "$1" = lite ] || [ ! -f "$LOW_SPEC_SAVED" ] || out="$out low_spec"
  echo "${out# }"
}
# 예전 값을 적어 둔 곳에서도 꺼요: 안 그러면 저사양 모드을 끄거나 arm64 Wine에서 돌아올 때 방금 끈 것이 다시 켜져요
recommended_forget() { # <추천하는 Wine 종류>
  local kv k v f
  for f in "$ARM64_SETTINGS" "$LOW_SPEC_SAVED"; do
    [ -f "$f" ] || continue
    for kv in $RECOMMENDED_OFF; do
      ! LC_ALL=C grep -q "^${kv%%=*}=" "$f" || write_from "$f" env LC_ALL=C sed "s/^${kv%%=*}=.*/$kv/" "$f" ||
        die "데이터 폴더에 쓰지 못했어요 (저장 공간이 가득 찼을 수 있어요): %s" "$APP_HOME"
    done
  done
  [ "$1" != lite ] || return 0   # 저사양을 추천하는 맥: 켜기 전으로 돌아갈 기록은 그대로 둬요
  # 저사양 모드이 바꿔 둔 값 중에 추천 설정이 정하지 않는 것(MetalFX 등)은 켜기 전으로 돌려요: 기록만 지우면 꺼진 채로 남아요
  if [ -f "$LOW_SPEC_SAVED" ]; then
    while IFS='=' read -r k v; do
      case "$k=$v" in metalfx=[01]|metal_hud=[01]|launcher_close=[01]|wine_log=[012]) [ "$(setting "$k")" = "$v" ] || cmd_set "$k" "$v" >/dev/null </dev/null ;; esac
    done < "$LOW_SPEC_SAVED"
  fi
  rm -f "$LOW_SPEC_SAVED" "$APP_HOME/low-spec.fsrmark"
}
cmd_mac_check() { # [--apply]
  local apply=0 chip mem gc pc air=0 bat=0 tier preset retina vcap flavor bgf k v kv free
  [ "${1:-}" = --apply ] && apply=1
  chip="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "?")"
  mem=$(( $(mac_memory_mb) / 1024 ))
  gc="$(ioreg -rc AGXAccelerator -d 1 2>/dev/null | awk -F'= ' '/"gpu-core-count"/ {gsub(/[^0-9]/, "", $2); print $2; exit}' || true)"   # awk가 먼저 끝나면 ioreg가 SIGPIPE로 끝나요 (pipefail)
  [[ "$gc" =~ ^[0-9]+$ ]] || gc=0
  pc="$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || echo 0)"
  if mac_air; then air=1; fi
  if has_battery; then bat=1; fi
  free="$(free_bytes "$APP_HOME" || true)"
  # 등급: GPU 코어가 10개 이하(M1-M5 기본 칩)이거나 메모리가 8GB면 low, 30개 이상(Max)이고 메모리 32GB 이상이면 high
  if [ "$mem" -le 8 ] || { [ "$gc" -gt 0 ] && [ "$gc" -le 10 ]; }; then tier=low
  elif [ "$gc" -ge 30 ] && [ "$mem" -ge 32 ]; then tier=high
  else tier=mid; fi
  case "$tier" in low) preset=quiet ;; mid) preset=balanced ;; high) preset=performance ;; esac
  [ $air = 0 ] || preset=quiet   # 팬이 없어서 오래 하면 열 때문에 느려져요
  retina=0; [ "$tier" = high ] && [ $air = 0 ] && retina=1
  vcap=0; [ "$mem" -le 16 ] && vcap=1
  flavor=standard; [ "$mem" -le 8 ] && lite_ready && flavor=lite
  bgf=30; { [ "$tier" = low ] || [ $air = 1 ]; } && bgf=20
  echo "spec_chip=$chip"; echo "spec_mem_gb=$mem"; echo "spec_gpu_cores=$gc"; echo "spec_pcores=$pc"
  echo "spec_macos=$(macos_version)"; echo "spec_air=$air"; echo "spec_battery=$bat"
  echo "spec_display=${SILVER_DISPLAY:-}"; echo "spec_refresh=${SILVER_REFRESH:-}"; echo "spec_free_gb=$(( ${free:-0} / 1073741824 ))"
  echo "tier=$tier"
  echo "rec_preset=$preset"; if [ "$flavor" = lite ]; then echo "rec_perf=low"; else echo "rec_perf=$preset"; fi; echo "rec_retina=$retina"; echo "rec_vram_cap=$vcap"; echo "rec_runtime_flavor=$flavor"
  echo "rec_power_preset=$bat"; echo "rec_bg_fps=$bgf"; echo "rec_metal4=0"; echo "rec_display_auto=1"; echo "rec_mem_guard=1"
  echo "rec_off=$(recommended_off_now "$flavor")"
  [ $apply = 1 ] || return 0
  recommended_forget "$flavor"
  for kv in $RECOMMENDED_OFF "retina=$retina" "vram_cap=$vcap" "power_preset=$bat" "bg_fps=$bgf" "metal4=0" "display_auto=1" "mem_guard=1"; do
    k="${kv%%=*}"; v="${kv#*=}"
    [ "$(setting "$k")" = "$v" ] || cmd_set "$k" "$v" >/dev/null   # 못 쓰면 다 넣었다고 하지 않고 그 오류로 끝나요
  done
  # Wine 종류: 이미 깔린 Wine은 앱이 바꿔 끼워요 (내려받기가 있어서). 아직이면 설정만 바꿔서 처음 준비할 때 그 판을 받아요
  if [ "$flavor" != "$(setting runtime_flavor)" ] && ! runtime_custom; then
    if [ -x "$WINE_DIR/bin/wine" ]; then echo "runtime_suggest=$flavor"; else ( cmd_set runtime_flavor "$flavor" ) >/dev/null 2>&1 || missed "choose the $flavor Wine"; fi
  fi
  # 게임 그래픽: 게임 설정 파일이 있고 게임이 꺼져 있으면 바로, 아직 없으면 처음 게임시작 때 (start_preset)
  # 저사양을 추천하면 성능 설정의 저사양과 똑같이 넣어요 (MetalFX 끄기까지. 안 그러면 넣자마자 ‘직접 맞춘 설정’으로 보여요)
  if game_up; then echo "preset=skipped"
  elif [ "$flavor" = lite ]; then
    cmd_low_spec on > /dev/null
    if [ -f "$(gus_file)" ]; then echo "preset=quiet"; else echo "preset=start"; fi
  elif [ -f "$(gus_file)" ]; then
    if ( config_backup auto >/dev/null 2>&1; preset_write "$preset" ) >/dev/null 2>&1; then rm -f "$POWER_MARK"; echo "preset=$preset"; else echo "preset=skipped"; fi
  else cmd_set start_preset "$preset" >/dev/null; echo "preset=start"; fi
  mkdir -p "$APP_HOME"; date +%s > "$APP_HOME/.mac-checked"
  echo "mac_check=applied"
}
# 저전력 모드(배터리 설정)면 GPU와 CPU가 느려져요: 게임을 켤 때 알리고 보고서에 적어요
# 예전 macOS는 lowpowermode 1, 요즘 macOS는 powermode 1 (0 자동, 1 저전력, 2 고성능)로 보여요
low_power_on() { pmset -g 2>/dev/null | awk '($1 == "lowpowermode" || $1 == "powermode") && $2 == 1 { f = 1 } END { exit !f }'; }
# 잠자기 막기 (caffeinate): 이 스크립트가 끝나면 함께 끝나요. -i 쉬는 동안 잠자기, -d 화면 꺼짐까지. 덮개를 닫으면 맥은 그래도 자요
AWAKE_PID=""
keep_awake_on() { # <caffeinate 옵션>
  [ -n "$AWAKE_PID" ] && kill -0 "$AWAKE_PID" 2>/dev/null && return 0
  command -v caffeinate >/dev/null 2>&1 || return 0
  caffeinate "$1" -w $$ >/dev/null 2>&1 & AWAKE_PID=$!
}
keep_awake_off() { [ -z "$AWAKE_PID" ] || kill "$AWAKE_PID" 2>/dev/null || true; AWAKE_PID=""; }
mac_memory_mb() { echo $(( $(sysctl -n hw.memsize 2>/dev/null || echo 17179869184) / 1048576 )); }
# 묶음 안에 적어 두는 정보 (맨 위 silver-shaders.txt): 칩, macOS, 게임, Wine 판. 다른 칩의 캐시를 넣으면 알려요.
mac_chip() { sysctl -n machdep.cpu.brand_string 2>/dev/null | sed 's/^Apple //' || echo unknown; }
