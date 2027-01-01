# shellcheck shell=bash
# wine: running a program in our Wine: its environment, registry values

wine_env() {
  local hud=0 extra=(); [ "$(setting metal_hud)" = 1 ] && hud=1
  if rec_on && [ "$(setting rec_hud)" = 1 ]; then hud=1; fi   # 녹화 모드: 영상에 FPS가 보이게 HUD를 띄워요
  # Metal HUD를 켜면 1초에 한 줄씩 프레임 기록(metal-HUD: …)도 남겨요. 게임은 공식 실행기의 자식이라 실행기 로그에
  # 찍히고, 감시꾼이 그걸 읽어 판마다 FPS를 적어요 (perf_sample). 기록은 HUD가 있어야 해서 (Apple), HUD를 끈 채
  # 기록 수준(record)이 full이면 HUD를 투명하게(MTL_HUD_OPACITY=0) 띄우고 메뉴 막대의 Metal HUD 메뉴도 빼요.
  # 메인 화면의 평균 FPS가 이 기록에서 나와요. (0.4.3부터 늘 full이에요: 최소 기록 설정은 성능 차이가 거의 없어서 뺐어요)
  # 안전 모드에서는 HUD를 아예 안 띄워요 (그 판은 FPS 기록이 없어요): 덜 끼워 넣을수록 원인을 가리기 쉬워요
  if [ "${SILVER_SAFE:-0}" = 1 ]; then hud=0
  elif [ $hud = 1 ]; then extra+=(MTL_HUD_LOG_ENABLED=1)
  else hud=1; extra+=(MTL_HUD_LOG_ENABLED=1 MTL_HUD_OPACITY=0 MTL_HUD_DISABLE_MENU_BAR=1); fi
  # 실버 와인의 tpshell 우회(텐센트 보호 모듈): 설정 값을 늘 그대로 넘겨요 (1 켬, 0 끔). 값이 없을 때 sp1은 켜고
  # sp2부터는 꺼서, 꼭 적어 보내야 어느 판에서나 똑같이 움직여요. 다른 런타임은 이 값을 무시해요.
  if [ "$(setting tpshell)" = 1 ]; then extra+=(WINE_SILVER_TPSHELL=1); else extra+=(WINE_SILVER_TPSHELL=0); fi
  # MetalFX: D3DMetal일 때만 넘기고, 끄면 아무것도 넘기지 않아요
  if metalfx_active; then extra+=(D3DM_ENABLE_METALFX=1); fi
  # Metal 4: D3DMetal 4는 macOS 27부터 DX12를 Metal 4로 그려요. 4.0b4로 하다가 GPU가 멈춰(AGX Channel error, MTL4 시간 초과)
  # macOS가 게임의 그래픽 작업을 막은 일이 네 번(12/15-12/19) 모두 Metal 4였고, 끈 뒤 100분 넘게 한 번도 없어서 기본은 꺼요
  # (D3DM_MTL4=0, Metal 3 방식). D3DMetal 3은 이 값을 몰라서 그대로예요.
  if [ "$(setting metal4)" = 0 ]; then extra+=(D3DM_MTL4=0); fi
  # 뒤로 간 게임의 프레임 상한 (설정 bg_fps, 기본 30): 실버 와인 sp3부터 안 보이는 게임 창(가려짐, 최소화, 다른 데스크톱, 화면 잠금)은
  # WINE_SILVER_HIDDEN_FPS만큼만 그려요. Wine 기본값은 60(저사양 판 30)이라, 런처가 30을 넘겨 일반 Wine에서도 덜 그리게 해요.
  # arm64 Wine은 a6-beta3부터 같은 이름을 읽어요 (그 전 판은 모르는 값이라 그냥 둬요). auto면 아무것도 넘기지 않아요.
  local bf; bf="$(setting bg_fps)"
  case "$bf" in 0|15|20|30|45|60) extra+=("WINE_SILVER_HIDDEN_FPS=$bf") ;; esac
  # 레이 트레이싱 (설정 raytracing, D3DMetal만): 게임은 레이 트레이싱 항목을 높은 NVIDIA 카드에서만 보여 줘요 (진짜 RTX 5060에서도
  # 안 뜬다는 글이 있어요). 그래서 DXR을 켜고(D3DM_SUPPORT_DXR, Read Me 기본값은 M1/M2 0, M3부터 1) DXGI 어댑터를 RTX 5090으로
  # 알려요. D3DMetal은 회사/장치 번호를 strtoull(0진법)로 읽어서 0x를 붙이고, 이름은 D3DM_DEVICE_DESCRIPTION이에요.
  # 끄면 D3DM_SUPPORT_DXR=0을 넘겨요: 안 넘기면 M3부터 DXR이 켜져 있어서, 게임 설정 파일에 레이 트레이싱이 켜진 채 남은 맥은
  # 1분 안에 튕겼어요 (맥 12/22 04:23-04:29 네 번: "Unknown geometry type 2", CreateStateObject E_INVALIDARG). rt_off_apply도 봐요.
  if [ "$(engine_current)" = d3dmetal ] && ! runtime_arm64; then   # arm64 Wine엔 D3DMetal이 없어요
    if [ "$(setting raytracing)" = 1 ]; then
      extra+=(D3DM_SUPPORT_DXR=1 D3DM_VENDOR_ID=0x10de D3DM_DEVICE_ID=0x2b85 "D3DM_DEVICE_DESCRIPTION=NVIDIA GeForce RTX 5090")
    else extra+=(D3DM_SUPPORT_DXR=0); fi
  fi
  # 그래픽 메모리 상한 (메모리 16GB 이하 맥, D3DMetal): D3DMetal은 맥이 권하는 GPU 작업 크기(16GB 맥에서 약 10.7GB)를 게임에
  # 그래픽 메모리로 알려 줘요. 게임이 그만큼 채우면 macOS와 Wine이 쓸 메모리가 모자라서, spvram.dylib이 그 값을 줄여요.
  local vc lib
  vc="$(vram_cap_mb)"
  if [ "$vc" -gt 0 ] && lib="$(res_exe spvram.dylib)"; then extra+=(SILVER_VRAM_CAP_MB="$vc" DYLD_INSERT_LIBRARIES="$lib"); fi
  # FSR 프레임 생성 -> MetalFX (fsr_metalfx, 기본 꺼짐): 게임의 amd_fidelityfx_framegeneration_dx12.dll 대신 앱에 든 다리(app/fsrmfx)를
  # Wine 내장 DLL로 올려요. 디스크의 게임 파일은 그대로지만 게임 프로세스 안에서는 AMD 서명 DLL이 바뀌어서 안티치트가 볼 수 있어요.
  local fg uv ov="${WINEDLLOVERRIDES-}"; if fg="$(fsr_metalfx_dir)"; then
    ov="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}amd_fidelityfx_framegeneration_dx12=b"
    extra+=("WINEDLLPATH=$fg${WINEDLLPATH:+:$WINEDLLPATH}" "WINEDLLOVERRIDES=$ov"
      "FSRMFX_LOG=Z:${LOG_DIR//\//\\}\\fsrmfx.log")   # 다리가 실제로 쓰였는지 여기 남겨요 (문제 보고에도 들어가요)
    # 프레임 생성 프레임 제한 (설정 fsr_fps): 프레임 생성을 켜면 게임이 자기 프레임 제한을 잠가서, 다리가 화면에 보이는 프레임을 묶어요
    # 제한이 화면 주사율을 나눠 떨어뜨리면 (120Hz에 60, 40, 30) 프레임마다 그만큼의 화면 갱신을 기다리게 해서 간격을 화면에 맞춰요
    local ff fr; ff="$(setting fsr_fps)"
    if rec_on; then case "$(setting rec_fps)" in 30|60|120) ff="$(setting rec_fps)" ;; esac; fi   # 녹화 모드의 프레임 고정이 먼저예요
    case "$ff" in 30|40|60|90|120)
      extra+=("FSRMFX_MAX_FPS=$ff")
      fr="$(setting refresh_hz)"; [ "$fr" != 0 ] || fr="${SILVER_REFRESH:-0}"
      if [[ "$fr" =~ ^[0-9]+$ ]] && [ "$fr" -gt 0 ] && [ $((fr % ff)) -eq 0 ] && [ $((fr / ff)) -ge 2 ] && [ $((fr / ff)) -le 4 ]; then
        extra+=("FSRMFX_SYNC_N=$((fr / ff))")
      fi ;;
    esac
  fi
  # DX11 프레임 제한 (설정 dxmt_fps, DXMT일 때만): DXMT가 화면에 내보내는 프레임 수를 묶어요. auto는 화면 주사율을
  # 60 근처로 나눠 떨어지게 (120Hz -> 60, 144Hz -> 72, 60Hz -> 60). 주사율은 앱이 SILVER_REFRESH로 넘겨요.
  local fc; fc="$(dxmt_fps_value)"
  # DXMT에 넘기는 값은 여기 한 군데(dc)에 모아 DXMT_CONFIG 하나로 보내요. 같은 이름을 두 번 넣으면 뒤의 것만 남아서예요.
  # ';'로 잇고, 같은 항목이 두 번 나오면 DXMT는 뒤의 값을 써요 (그래서 사용자가 직접 넣은 값은 아래에서 뒤에 붙여요).
  # HDR 막기 (dxgi.forceSDR): DXMT는 XDR 화면을 게임에 HDR10 화면이라고 알려서, 게임이 HDR로 그리면 화면이 하얗게 뜬 것처럼
  # 뿌옇게 나와요. 게임 설정의 HDR을 꺼 두는 것(hdr_off_apply)만으로는 게임 안에서 다시 켜는 걸 못 막아서, 화면을 늘 일반(SDR)
  # 화면으로 알려요. D3DMetal은 이 값을 안 봐요.
  local dc="dxgi.forceSDR=True;"
  if [ "$fc" -gt 0 ]; then dc+="d3d11.preferredMaxFrameRate=$fc;"; fi
  extra+=("DXMT_CONFIG=$dc")
  # 프록시 (설정 proxy, 고급 탭): curl을 쓰는 프로그램이 읽는 환경 값으로 넘겨요 (Windows 인터넷 설정 쪽은 apply_settings).
  # 게임 쪽 HeSDK와 언리얼이 이 값을 따르는지는 아직 확인하지 못했어요.
  local px; px="$(setting proxy)"
  if [ -n "$px" ]; then
    case "$px" in *://*) ;; *) px="http://$px" ;; esac
    extra+=("http_proxy=$px" "https_proxy=$px" "HTTP_PROXY=$px" "HTTPS_PROXY=$px" "ALL_PROXY=$px" "no_proxy=localhost,127.0.0.1" "NO_PROXY=localhost,127.0.0.1")
  fi
  # Windows 사용자 이름: 기본 Wine(CrossOver 소스)은 늘 crossover인데 arm64 Wine은 맥 계정 이름($USER)을 써요. 그러면 실행기와 게임이
  # 저장해 둔 것(C:\users\crossover)을 못 찾아 새 기기처럼 로그인부터 다시 해야 해서, 같은 이름을 쓰게 해요.
  if runtime_arm64; then extra+=(USER=crossover); fi
  # arm64 Wine의 DX12(vkd3d -> KosmicKrisp): 셰이더를 Metal용으로 바꾼 결과를 디스크에 둬요 (a4부터, 그 전 판은 이 값을 안 봐요).
  # 안 두면 켤 때마다 전부 다시 바꾸느라 1분쯤 코어를 다 써요. 폴더는 드라이버가 만들어요. 크기 제한은 사실상 없게 뒀고(1024G), 설정의 셰이더 캐시 > 지우기로 비워요
  if runtime_arm64; then extra+=("MESA_SHADER_CACHE_DIR=$KK_CACHE" MESA_SHADER_CACHE_MAX_SIZE=1024G); fi
  # arm64 Wine의 MetalFX: compatdb 규칙으로 게임에만 DXMT의 NVIDIA 확장(nvext)을 켜요. 사용자가 준 규칙은 뒤에 붙여서 그쪽이 이겨요
  local nv; nv="$(arm64_nvext_rule)"
  if [ -n "$nv" ]; then extra+=("WINE_COMPATDB=$nv${WINE_COMPATDB:+$'\n'$WINE_COMPATDB}"); fi
  # 사용자가 고급 탭에 넣은 환경 변수는 맨 끝에: 같은 이름이면 위 값보다 이겨요
  # DXMT_CONFIG를 직접 넣었으면 런처 값(dc) 뒤에 붙여 합쳐요: 런처 값은 남고, 같은 항목을 직접 적었으면 그 값이 이겨요
  while IFS= read -r uv; do
    [ -n "$uv" ] || continue
    if [[ "$uv" == DXMT_CONFIG=* ]]; then uv="DXMT_CONFIG=$dc${uv#DXMT_CONFIG=}"; fi
    # WINEDLLOVERRIDES는 합쳐요: 사용자 값 뒤에 런처 값(wineboot의 mscoree,mshtml=, FSR 다리)을 둬서 그게 이겨요
    if [[ "$uv" == WINEDLLOVERRIDES=* ]] && [ -n "$ov" ]; then uv="$uv;$ov"; fi
    if [ -n "$nv" ] && [[ "$uv" == WINE_COMPATDB=* ]]; then uv="WINE_COMPATDB=$nv"$'\n'"${uv#WINE_COMPATDB=}"; fi
    extra+=("$uv")
    # Metal HUD를 직접 켰으면 기록용 투명 HUD 값(MTL_HUD_OPACITY=0)을 덮어서 보이게 해요
    if [ "$uv" = MTL_HUD_ENABLED=1 ]; then extra+=(MTL_HUD_OPACITY=1); fi
  done < <(env_vars_list)   # 안전 모드에서는 env_vars가 빈 값으로 덮여서 아무것도 안 들어가요
  # ROSETTA_ADVERTISE_AVX=1: Rosetta can run AVX/AVX2 but hides them (and OSXSAVE/XCR0) from CPUID by default.
  # The game's network plugin uses libsodium AES-256-GCM, which needs AVX; without it the client refuses to
  # connect ("AES-256-GCM is unavailable") and Start on the title screen does nothing.
  # /usr/bin/env 대신 서브셸에서 export하고 exec해요: macOS(SIP)는 보호된 프로그램(/usr/bin/env)이 켜질 때 환경에 이미 있던
  # DYLD_ 값을 지워요 (env에 인자로 준 값은 살아요). 어느 쪽이든 DYLD_INSERT_LIBRARIES가 Wine까지 확실히 가게 해요.
  ( export WINEPREFIX="$PREFIX" WINEDEBUG="${WINEDEBUG:--all}" WINEMSYNC=1 WINEESYNC=1 \
      ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}" \
      MTL_HUD_ENABLED="$hud" DXMT_LOG_PATH="$LOG_DIR" \
      DYLD_FALLBACK_LIBRARY_PATH="$WINE_DIR/lib:$WINE_DIR/lib/external:/usr/lib" \
      DYLD_FALLBACK_FRAMEWORK_PATH="$WINE_DIR/lib/external" ${extra[@]+"${extra[@]}"}
    exec "$@" )
}
dxmt_fps_value() {
  local v r h; v="$(setting dxmt_fps)"; h="$(setting refresh_hz)"
  [ "$(engine_current)" = dxmt ] || { echo 0; return; }
  if rec_on; then case "$(setting rec_fps)" in 30|60|120) v="$(setting rec_fps)" ;; esac; fi   # 녹화 모드의 프레임 고정
  # 모니터 주사율 직접 입력 (refresh_hz, YAAGL과 같은 설정): 맥이 알려 주는 주사율이 틀려서 (외장 모니터 등) DXMT가
  # 144Hz 화면에서 48 FPS 같은 값에 묶일 때, 사용자가 넣은 주사율로 ‘화면에 맞춤’을 계산해요. 넣으면 제한이 꺼져 있어도 맞춤으로 걸어요
  [ "$h" = 0 ] || [ "$v" != off ] || v=auto
  case "$v" in
    auto) r="${SILVER_REFRESH:-60}"; [ "$h" = 0 ] || r="$h"; [[ "$r" =~ ^[0-9]+$ ]] && [ "$r" -gt 0 ] || r=60
          awk -v r="$r" 'BEGIN { d = int(r / 60); if (d < 1) d = 1; v = r / d; if (v != int(v)) v = int(v) + 1; print v }' ;;
    30|40|60|90|120)
      # 주사율을 직접 넣었으면 고정 제한도 그 화면이 고르게 보여 줄 수 있는 값(주사율 ÷ 정수)으로 맞춰요. 고른 값 이상 중 가장 낮은 값인데, 25%보다 많이 넘으면 한 단계 아래로 내려요.
      # 안 그러면 144Hz에서 60을 골라도 48로 떨어져요 (DXMT는 주사율의 약수여야 고르게 나와요)
      if [ "$h" = 0 ]; then echo "$v"
      else awk -v r="$h" -v c="$v" 'BEGIN { d = int(r / c); if (d < 1) d = 1; if (r / d > c * 1.25) d++; v = r / d; if (v != int(v)) v = int(v) + 1; print v }'; fi ;;
    *) echo 0 ;;
  esac
}
# 그래픽 메모리 상한 (MB, 0이면 걸지 않아요): D3DMetal을 쓰고 설정 vram_cap이 켜져 있고 맥 메모리가 16GB 이하일 때 맥 메모리의 절반.
# 16GB 맥은 8GB예요. 시험용으로 SILVER_VRAM_CAP_MB를 주면 맥 메모리와 상관없이 그 값을 써요 (0이면 끔).
VRAM_CAP_MAX_RAM_MB=16384
vram_cap_fits() { [ "$(mac_memory_mb)" -le "$VRAM_CAP_MAX_RAM_MB" ]; }   # 상한을 걸 만한 맥인가요
vram_cap_mb_read() {
  engine_current_read
  if [ "$REPLY" != d3dmetal ]; then REPLY=0; return 0; fi
  setting_read vram_cap
  if [ "$REPLY" != 1 ]; then REPLY=0; return 0; fi
  if [ -n "${SILVER_VRAM_CAP_MB:-}" ]; then
    if [[ "$SILVER_VRAM_CAP_MB" =~ ^[0-9]+$ ]]; then REPLY="$SILVER_VRAM_CAP_MB"; else REPLY=0; fi
    return 0
  fi
  if vram_cap_fits; then REPLY=$(( $(mac_memory_mb) / 2 )); else REPLY=0; fi
}
vram_cap_mb() { local REPLY; vram_cap_mb_read; echo "$REPLY"; }
w() { wine_env "$WINE_DIR/bin/wine" "$@"; }
wserver() { wine_env "$WINE_DIR/bin/wineserver" "$@"; }
# Wine을 기다릴 때는 늘 끝을 둬요: wineserver -w는 Wine 프로그램이 하나라도 멈춰 있으면 영영 안 끝나서, 설치와 고치기가 그 자리에서
# 멈춰 있었어요. 아래 세 함수만 wineserver -w와 wineboot을 직접 불러요 (test/lint.py의 endless-wait가 봐요).
WINE_WAIT_MAX="${SILVER_WINE_WAIT:-60}"       # Wine이 스스로 꺼지기를 기다리는 초 (보통 3초쯤이에요)
WINEBOOT_MAX="${SILVER_WINEBOOT_WAIT:-600}"   # wineboot 한 번에 주는 초 (보통 1~2분, PREFIX_MAKING_MAX와 같은 10분)
wine_settle() { # Wine이 다 꺼지기를 기다려요 (레지스트리를 다 써요). 안 꺼지면 꺼요
  [ -x "$WINE_DIR/bin/wineserver" ] || return 0
  if timed "$WINE_WAIT_MAX" wserver -w; then return 0; fi   # lint: ok endless-wait timed
  wine_end
}
wine_end() { # 이 런처의 Wine을 꺼요: 레지스트리를 쓰고 꺼지게 하고, 그래도 안 꺼지면 강제로
  [ -x "$WINE_DIR/bin/wineserver" ] || return 0
  timed 10 wserver -k || true
  timed "$WINE_WAIT_MAX" wserver -w || timed 10 wserver -k9 || true   # lint: ok endless-wait timed
}
# mscoree,mshtml=: Mono/Gecko 설치 창을 띄우지 않아요. 띄우면 창을 닫을 때까지 멈춰요
wineboot_run() { # <-i|-u>  Windows 환경을 만들거나(-i) 지금 Wine에 맞춰요(-u). 시간이 다 되면 Wine을 끄고 124
  local rc=0
  WINEDLLOVERRIDES="mscoree,mshtml=" timed "$WINEBOOT_MAX" w wineboot "$1" || rc=$?   # lint: ok endless-wait timed
  [ $rc != 124 ] || wine_end
  return $rc
}
prefix_fit() { [ ! -d "$DRIVE_C" ] || wineboot_run -u >/dev/null 2>&1 || missed "fit the Windows environment to this Wine (wineboot -u)"; }   # 환경을 지금 Wine에 맞춰요 (환경이 없으면 할 일이 없어요)
reg_add() { WINEDLLOVERRIDES="mscoree,mshtml=${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}" timed 120 w reg add "$@" /f >/dev/null 2>&1 || die "레지스트리 설정 실패: %s" "$*"; }
# 앱에서는 첫 화면의 큰 단추(설치 시작/준비 시작)가 setup을 돌려요. 그래서 명령 이름 대신 그 단추를 알려요.
need_wine()   { [ -x "$WINE_DIR/bin/wine" ] || die "게임 실행 도구가 아직 준비되지 않았어요. 첫 화면의 큰 단추를 눌러 준비해 주세요."; }
need_prefix() { need_wine; prefix_free; [ -d "$DRIVE_C" ] || die "게임 실행 도구가 아직 준비되지 않았어요. 첫 화면의 큰 단추를 눌러 준비해 주세요."; }
need_start()  { need_prefix; wine_orphans_clear; }   # 게임이나 공식 실행기를 켜는 명령은 이걸로 시작해요: wineserver 없이 남은 것을 켜져 있는 것으로 알지 않게

# 레지스트리 값 하나를 써요. 바뀐 때만 써요 (reg는 Wine을 띄우느라 한 번에 1~2초 걸려요).
# 마지막으로 쓴 값은 Windows 환경 안에 적어 둬서, 환경을 새로 만들면 다시 써요.
APPLIED="$PREFIX/.silver-applied"
applied_put() { # <키\이름> <값>  레지스트리에 넣은 값을 적어 둬요 (다음에는 Wine을 켜지 않고 건너뛰게)
  { grep -vF "$1=" "$APPLIED" 2>/dev/null || true; printf '%s=%s\n' "$1" "$2"; } | write_file "$APPLIED" || true   # lint: ok swallowed the value is written again next time
}
reg_set() { # <키> <이름> <y|n 같은 문자열 값>
  local id="$1\\$2"
  grep -qxF "$id=$3" "$APPLIED" 2>/dev/null && return 0
  reg_add "$1" /v "$2" /t REG_SZ /d "$3"
  [ "${REG_NOTE:-1}" = 1 ] || return 0
  applied_put "$id" "$3"
}
yn() { [ "$(setting "$1")" = 1 ] && echo y || echo n; }
# Wine의 Retina 모드는 Wine이 켜질 때의 화면 크기를 화면 배율과 상관없이 두 배로 알려요 (winemac.drv display.c).
# macOS 화면 배율이 1배면(4K 모니터를 3840x2160으로 쓸 때처럼) 게임이 8K로 그려져서, 그때는 설정을 켜 둬도 꺼요 (이슈 #8).
# 주 화면(메뉴 막대가 있는 화면)은 앱이 SILVER_DISPLAY="가로x세로@배율"로 넘겨요. 모르면(터미널) 앱이 마지막에 쓴 값을
# 그대로 써요 (그것도 없으면 설정대로).
display_scale() { local d="${SILVER_DISPLAY:-}"; if [[ "$d" == *@* ]]; then echo "${d##*@}"; fi; }
retina_applied() { local cur; cur="$(grep -F 'Mac Driver\RetinaMode=' "$APPLIED" 2>/dev/null | tail -1 || true)"; echo "${cur##*=}"; }
retina_yn() {
  local cur
  [ "$(setting retina)" = 1 ] || { echo n; return 0; }
  case "$(display_scale)" in
    1) echo n ;;
    "") cur="$(retina_applied)"; echo "${cur:-y}" ;;
    *) echo y ;;
  esac
}
# 떠 있는 Wine이 지금과 다른 Retina 모드로 켜졌나요? Wine은 이 값을 프로세스가 켜질 때만 읽어요
retina_stale() { local cur; cur="$(retina_applied)"; [ -n "$cur" ] && [ "$cur" != "$(retina_yn)" ]; }
apply_settings() {
  local exe f REG_NOTE=1 ry; ry="$(retina_yn)"   # 적어 둔 값을 지우기 전에 봐요
  # 가득 찬 디스크에서는 쓴 값이 사라질 수 있어서, 썼다고 적어 두지 않고 다음에 모두 다시 써요
  f="$(free_bytes "$APP_HOME" 2>/dev/null || true)"
  if [[ "$f" =~ ^[0-9]+$ ]] && [ "$f" -lt 104857600 ]; then REG_NOTE=0; rm -f "$APPLIED"; fi
  reg_set 'HKCU\Software\Wine\Mac Driver' RetinaMode "$ry"
  reg_set 'HKCU\Software\Wine\Mac Driver' LeftCommandIsCtrl "$(yn left_cmd_ctrl)"
  # 게임 안 한글 입력: 게임이 자기 창의 IME를 꺼 두면 맥 한글 입력기가 조합을 못 해서 자모가 풀려 나와요.
  # 런타임의 ImeFallback(아주르 런처 패치, 실버 와인에도 있어요)이 그 창의 키를 먼저 입력기에 보내 완성된 글자로 넘겨요.
  for exe in SilverPalaceClient-Win64-Shipping.exe SilverPalaceClient.exe; do
    reg_set "HKCU\\Software\\Wine\\AppDefaults\\$exe\\Mac Driver" ImeFallback "$(yn game_hangul)"
    # Wine은 맥의 Option 키를 아예 안 넘겨요. 게임은 Alt(커서 보이기)를 다른 키로 못 바꾸게 해 둬서 왼쪽 Option이 그 일을 해요.
    # 게임 창에만 써요: 공식 실행기에서는 Option으로 특수문자를 칠 수 있게. 오른쪽 Option은 게임에서도 그대로예요.
    reg_set "HKCU\\Software\\Wine\\AppDefaults\\$exe\\Mac Driver" LeftOptionIsAlt "$(yn left_opt_alt)"
  done
  # 컨트롤러 호환 (설정 pad_sdl, YAAGL과 같은 값): 패드를 원시 HID 대신 SDL로 읽어요. 실버 와인 sp10부터는 SDL이 있으면
  # 듀얼센스는 이미 SDL로 읽어서, 다른 패드가 안 잡히거나 버튼이 이상할 때 켜 봐요. winebus는 Wine이 켜질 때 읽어요.
  local pad0; pad0="$(grep -F 'winebus' "$APPLIED" 2>/dev/null || true)"
  reg_dword 'HKLM\System\CurrentControlSet\Services\winebus' DisableHidraw "$([ "$(setting pad_sdl)" = 1 ] && echo 1 || echo 0)"
  [ "$(setting pad_sdl)" != 1 ] || reg_dword 'HKLM\System\CurrentControlSet\Services\winebus' "Enable SDL" 1
  # 값을 쓰려고 켠 Wine에서 winebus가 이미 옛 값으로 떠 있어요: 아무것도 안 돌 때는 Wine을 꺼서 다음에 새 값으로 뜨게 해요
  if [ "$pad0" != "$(grep -F 'winebus' "$APPLIED" 2>/dev/null || true)" ] && ! game_up && ! launcher_up; then wserver -k 2>/dev/null || true; fi
  # 프록시: Windows 인터넷 설정(WinINet, WinHTTP가 IE 설정을 읽을 때)에도 적어요. socks는 "socks=주소:포트" 꼴이에요.
  # 로컬 주소는 늘 바로 가요 (게임 로그인이 localhost로 돌아오는 창을 써요).
  local px; px="$(setting proxy)"
  if [ -n "$px" ]; then
    case "$px" in socks5*://*) px="socks=${px#*://}" ;; *://*) px="${px#*://}" ;; esac
    reg_dword 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyEnable 1
    reg_set 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyServer "$px"
    reg_set 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyOverride "<local>;localhost;127.0.0.1"
  else   # 비었으면 늘 끈 값으로 (런처 고치기가 적어 둔 값 목록을 지운 뒤에도 남지 않게)
    reg_dword 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' ProxyEnable 0
  fi
}
reg_dword() { # <키> <이름> <숫자>
  local id="$1\\$2"
  grep -qxF "$id=dword:$3" "$APPLIED" 2>/dev/null && return 0
  reg_add "$1" /v "$2" /t REG_DWORD /d "$3"
  [ "${REG_NOTE:-1}" = 1 ] || return 0
  applied_put "$id" "dword:$3"
}
# 맥 경로를 Wine 안 경로로 (C: 드라이브 안이면 C:\…, 아니면 맥 전체가 보이는 Z:\…)
winpath() { local p="$1"; case "$p" in "$DRIVE_C"/*) p="C:${p#"$DRIVE_C"}" ;; *) p="Z:$p" ;; esac; printf '%s' "${p//\//\\}"; }
