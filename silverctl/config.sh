# shellcheck shell=bash
# config: where everything lives, and the pinned Wine / D3DMetal / installer versions

# 베타 앱(Beta Silver Palace Launcher.app, build-app.sh CHANNEL=beta)은 이 스크립트 옆에 channel 파일(beta)이 있어요.
# 정식 앱과 섞이지 않게 데이터 폴더도 따로 쓰고(처음 켤 때 정식 앱 폴더를 APFS로 복제해요, beta_home_seed), 베타 파일(앱 업데이트와
# 베타 Wine)은 GitHub이 아니라 비공개 베타 서버(beta/worker.js, Cloudflare R2)에서 베타 코드를 보여 주고 받아요 (beta_*).
CHANNEL=""; if [ -f "$SELF_DIR/channel" ]; then IFS= read -r CHANNEL < "$SELF_DIR/channel" 2>/dev/null || true; fi
[ "${CHANNEL//[^a-z]/}" = beta ] && CHANNEL=beta || CHANNEL=stable
STABLE_HOME_NAME="Silver Palace Launcher"
if [ "$CHANNEL" = beta ]; then APP_HOME_NAME="Beta Silver Palace Launcher"; else APP_HOME_NAME="$STABLE_HOME_NAME"; fi
APP_HOME="${SILVER_HOME:-$HOME/Library/Application Support/$APP_HOME_NAME}"
WINE_DIR="$APP_HOME/wine"
PREFIX="$APP_HOME/prefix"
DRIVE_C="$PREFIX/drive_c"
LOG_DIR="$APP_HOME/logs"
CACHE_DIR="$APP_HOME/cache"
SETTINGS="$APP_HOME/settings.conf"
GAME_ROOT="$DRIVE_C/Games/SilverPalace"      # link-game으로 가져온 게임이 놓이는 자리
ENGINE_DIR="$APP_HOME/engines"               # d3dmetal / ace 파일 묶음
RUNTIMES_DIR="$APP_HOME/runtimes"            # 예전 판이 여러 Wine을 쉬게 두던 곳. 이제는 정리(cleanup runtime)로만 지워요
# D3DMetal을 넣을 때 떠 두는 원래 그래픽 파일은 런타임 폴더 안에 둬요. 런타임을 바꾸면 백업도 함께 바뀌어요.
GFX_BK="$WINE_DIR/.silver/dxmt-backup"

# 기본 런타임: 실버 팰리스용으로 빌드한 실버 와인 (맥에서 runtime/build-wine.sh로 빌드하고 runtime/release-wine-mac.sh가
# 이 저장소 릴리스에 올려요).
# ACE 패치가 처음부터 들어 있어요 (wine/.silver-wine에 ace=builtin).
RUNTIME_TAG="wine-sp17"
RUNTIME_NAME="silver-wine-cx26.3.0-dxmt0.81-sp17"
RUNTIME_URL="https://github.com/SELCORE/silver-palace-launcher/releases/download/$RUNTIME_TAG/$RUNTIME_NAME.tar.xz"
RUNTIME_SHA256="b480caa4dc8a7ac86f10e7a70d59956b7e0581a8744fdc2351e1a6a4a714630e"
RUNTIME_MB=296   # 받는 크기 (안내 글용)
# 저사양 런타임: 같은 실버 와인에서 덜 쓰는 부분을 덜어 낸 가벼운 판 (설정 runtime_flavor=lite). 체크섬이 비어 있으면
# 아직 없는 거예요. 고르면 Wine 하나를 그 자리에서 바꿔 끼우고, 받은 압축 파일은 cache/에 남아 다시 바꿀 때 써요.
LITE_TAG="wine-sp17-lite"
LITE_NAME="silver-wine-cx26.3.0-dxmt0.81-sp17-lite"
LITE_SHA256="239660053bfd3f97c1c133718498c66a73d6fdf7e01e2b08993123af2e472cdc"
LITE_MB=56
# arm64 런타임 (시험판, 설정 runtime_flavor=arm64): Wine과 그래픽이 로제타 없이 돌고 게임 코드만 FEX가 옮겨요 (silver-wine 저장소의
# runtime/build-wine-arm64.sh). D3DMetal은 x86_64뿐이라 못 쓰고, 안에 든 DXMT(DX11)와 vkd3d-proton(DX12)으로 그려요.
# 안의 파일이 모두 macOS 27용이라 그보다 낮은 macOS에서는 고를 수 없어요.
ARM64_TAG="wine-arm64-a5"
ARM64_NAME="silver-wine-arm64-mach9-0.8.0-a5"
ARM64_SHA256="77372309327eac6c9ac0e1f0e91aa26db8ec9fadaafeb63c96380ac240ecb4da"   # 비어 있으면 아직 준비 중이에요
ARM64_MB=100
ARM64_MACOS_MIN=27
# D3DMetal (Apple GPTK의 redist 폴더를 고치지 않고 묶은 것 + Apple 사용권). Apple 사용권 2A(iii)/2C가 돈을 받지 않는 배포를
# 허락해서 이 저장소 릴리스에 올려 두고, 사용자가 사용권에 동의하면 받아요. 판마다 한 줄: 버전 태그 압축파일 체크섬 사용권체크섬 MB 최소macOS.
# 체크섬이 비어 있으면 아직 올리지 않은 판이에요. 4(4.0 베타)가 기본이고, 3(3.0)은 고를 수 있어요.
D3DMETAL_RELEASES="
4 d3dmetal-4.0b4 gptk-4.0b4-redist.tar.xz d1584a694ef4b4d77b254f5154af0a71d123597a56562fd02e9598b8c272d713 5abb2d059be217663b00e8fd37e14411d374e11d17e3b744eebd49b8d17118c8 29 27
3 d3dmetal-3.0 gptk-3.0-redist.tar.xz 5a734e119e9f4190ecff42e9af5e7ae9ca3f5e0f151df869d2ced3f940abf130 5abb2d059be217663b00e8fd37e14411d374e11d17e3b744eebd49b8d17118c8 15 15
"
# MetalFX: D3DMetal이 게임에 DLSS를 내놓고 Apple의 MetalFX 업스케일러로 돌려요 (D3DM_ENABLE_METALFX=1). 기본값은 여기 하나예요.
METALFX_DEFAULT=1
# 공식 PC 설치 파일: 공식 사이트(silverpalace.elementagames.com)의 PC 다운로드 단추와 같은 공개 주소예요. 늘 최신 설치
# 파일로 넘겨줘요. 체크섬을 따로 내지 않아서, 받을 때 https, elementagames.com 주소, 크기, Windows 실행 파일 머리를 확인해요.
OFFICIAL_SITE="https://silverpalace.elementagames.com/"
INSTALLER_URL="https://hestore.elementagames.com/api/he/download?appId=sdk_launchen_prod&source=KHNpZ21vYnx8KQ&platform=global_prod"
# 위 주소(hestore, 아시아에 있는 서버 하나)가 답하지 않을 때 쓰는 공식 CDN(EdgeOne)의 설치 파일 주소. 12/16에 위 주소가 넘겨준 곳이에요.
# 공식 실행기는 깔린 뒤 스스로 업데이트해서, 이 파일이 조금 오래돼도 괜찮아요.
INSTALLER_FALLBACK_URL="https://p7m2vn8h.elementagames.com/lch/9fd4/43bb7281f969496b/cJSm2O2c/SilverPalace_1.2.8_2345.exe"
INSTALLER_DIR="$CACHE_DIR/installer"
# 공식 PC 요구 사양의 저장 공간: 115GB (Windows식 표기라 115GiB로 봐요). 받은 조각 압축과 푼 게임 파일이 잠시 함께
# 놓여서 게임 크기보다 커요. 게임을 처음 받기 전에만 남은 공간을 이것과 견줘요 (앱의 알림 글에도 115GiB가 적혀 있어요).
GAME_SPACE_GIB=115

# D3DMetal로 바꿀 때 갈아 끼우는 Wine 쪽 파일 (GPTK redist의 배치와 같아요)
GFX_DLLS="d3d9 d3d10 d3d10_1 d3d10core d3d11 d3d12 d3d12core dxgi atidxx64 nvapi64 nvngx winemetal"
# 그중 GPTK에 없으면 Wine 원래 파일을 되살려 두는 것: 공식 실행기의 Qt 화면 플러그인(platforms/qwindows.dll)이
# d3d9.dll을 꼭 불러서, 없으면 실행기가 "no Qt platform plugin could be initialized"로 안 켜져요 (D3DMetal 3.0에는 d3d9가 없어요)
GFX_KEEP_WINE="d3d9"
