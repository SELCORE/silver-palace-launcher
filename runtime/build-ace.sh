#!/bin/bash
# ACE 호환 모듈 꾸러미를 만들어요: 아주르 런타임(p13)과 같은 CrossOver 26.3 소스에
#   1) 아주르 런처의 runtime/patches/apply.py (p13)
#   2) Endfield_FineWine의 x64 패치 (고정된 커밋에서 받아요. 이 저장소에는 패치 파일을 넣지 않아요)
#        stage1-macos/0001  Rosetta 2 예외 수정 (0F 1F NOP, mov cr3 → EXCEPTION_PRIV_INSTRUCTION)
#        stage2-dwproton/em-backports/*  ntoskrnl 커널 함수 17개 (dw-proton)
#        stage2-dwproton/ace-core/*      ACE-CORE가 쓰는 ntoskrnl 함수, 콜백, 서버 객체 (dw-proton)
#        stage2-dwproton/misc/*          wintrust·GetProcAddress 위장(EM-Win64-Shipping.exe, Endfield.exe일 때만 켜짐),
#                                        NtDelayExecution 상대 대기를 QPC로
# 를 넣어 빌드하고, 바뀐 모듈만 묶어요. 런처는 silverctl.sh ace-import <꾸러미>로 받아 ace=1일 때만 끼워요.
#
# 쓰는 법: runtime/build-ace.sh fetch|patch|build|pack|all      (WORK 기본 ~/silver-runtime-build, 공백 없는 경로)
# 필요: Apple Silicon 맥, Homebrew의 bison flex mingw-w64, 아주르 런처 저장소 사본(AZUR_REPO) 또는 인터넷
set -euo pipefail

WORK="${WORK:-$HOME/silver-runtime-build}"
CX_VER=26.3.0
CX_SHA256=ac99c8ca4b3848f3e81784135f023df266b61c2345726ea55a50b3e030dd6872
AZUR_REV="${AZUR_REV:-main}"                                   # apply.py를 받을 아주르 런처 커밋
ENDFIELD_REV="${ENDFIELD_REV:-f8f7f23b274c2b253b7bb0c93221638b551f4d28}"
ACE_REV="ace1"                                                 # 꾸러미 이름에 들어가요. 패치 구성이 바뀌면 올려요
JOBS="${JOBS:-$(sysctl -n hw.ncpu)}"
SRC="$WORK/wine-src"; BLD="$WORK/wine-build"; PATCHES="$WORK/endfield-patches"
# 바뀌는 모듈 (wine 폴더 기준). ntdll.so와 wineserver는 서버 프로토콜(1812)이 같아야 해서 항상 함께 바꿔요.
MODULES="bin/wineserver:server/wineserver
lib/wine/x86_64-unix/ntdll.so:dlls/ntdll/ntdll.so
lib/wine/x86_64-windows/ntoskrnl.exe:dlls/ntoskrnl.exe/x86_64-windows/ntoskrnl.exe
lib/wine/x86_64-windows/kernel32.dll:dlls/kernel32/x86_64-windows/kernel32.dll
lib/wine/i386-windows/kernel32.dll:dlls/kernel32/i386-windows/kernel32.dll
lib/wine/x86_64-windows/wintrust.dll:dlls/wintrust/x86_64-windows/wintrust.dll
lib/wine/i386-windows/wintrust.dll:dlls/wintrust/i386-windows/wintrust.dll
lib/wine/x86_64-windows/wineboot.exe:programs/wineboot/x86_64-windows/wineboot.exe
lib/wine/x86_64-windows/lsass.exe:programs/lsass/x86_64-windows/lsass.exe"

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
case "$WORK" in *" "*) die "WORK에 공백이 없어야 해요: $WORK" ;; esac

cmd_fetch() {
  mkdir -p "$WORK"
  local tgz="$WORK/crossover-sources-$CX_VER.tar.gz"
  [ -f "$tgz" ] || curl -fL --retry 5 -o "$tgz" "https://media.codeweavers.com/pub/crossover/source/crossover-sources-$CX_VER.tar.gz"
  [ "$(shasum -a 256 "$tgz" | cut -d' ' -f1)" = "$CX_SHA256" ] || die "CrossOver 소스 체크섬이 달라요"
  rm -rf "$SRC" "$WORK/sources"; tar -xzf "$tgz" -C "$WORK" sources/wine; mv "$WORK/sources/wine" "$SRC"; rmdir "$WORK/sources"
  say "Endfield_FineWine 패치 받기 ($ENDFIELD_REV)"
  rm -rf "$PATCHES"; mkdir -p "$PATCHES"
  curl -fL "https://github.com/stoicswe/Endfield_FineWine/archive/$ENDFIELD_REV.tar.gz" | tar -xz -C "$PATCHES" --strip-components 1 '*/patches/x64'
  say "아주르 런처 apply.py 받기 ($AZUR_REV)"
  mkdir -p "$WORK/azur"
  if [ -n "${AZUR_REPO:-}" ]; then cp "$AZUR_REPO/runtime/patches/apply.py" "$WORK/azur/apply.py"
  else curl -fL -o "$WORK/azur/apply.py" "https://raw.githubusercontent.com/SELCORE/azur-promilia-launcher/$AZUR_REV/runtime/patches/apply.py"; fi
}

cmd_patch() {
  [ -d "$SRC" ] || die "fetch 먼저"
  python3 -I "$WORK/azur/apply.py" "$SRC"
  local x="$PATCHES/patches/x64" p n
  for p in "$x"/stage1-macos/0001-*.patch "$x"/stage2-dwproton/em-backports/*.patch \
           "$x"/stage2-dwproton/ace-core/*.patch "$x"/stage2-dwproton/misc/*.patch; do
    n="${p#"$x"/}"
    if (cd "$SRC" && patch -p1 -R --dry-run -s -f < "$p" >/dev/null 2>&1); then echo "already $n"; continue; fi
    (cd "$SRC" && patch -p1 -s -f < "$p") || die "적용 실패: $n"
    echo "applied $n"
  done
}

cmd_build() {
  [ -d "$SRC" ] || die "fetch, patch 먼저"
  export MACOSX_DEPLOYMENT_TARGET=13.0
  export PATH="/opt/homebrew/opt/bison/bin:/opt/homebrew/opt/flex/bin:/opt/homebrew/bin:$PATH"
  export CC="clang -arch x86_64" CXX="clang++ -arch x86_64" OBJC="clang -arch x86_64"
  if [ ! -f "$BLD/Makefile" ]; then
    mkdir -p "$BLD"
    say "configure"
    (cd "$BLD" && "$SRC/configure" --prefix=/ --build=x86_64-apple-darwin --host=x86_64-apple-darwin \
      --enable-archs=i386,x86_64 --disable-tests --without-freetype --without-gnutls --with-coreaudio --without-sdl \
      --without-x --without-vulkan --without-gstreamer --without-krb5 --without-cups --without-sane --without-gphoto \
      --without-pcap --without-usb --without-v4l2 --without-capi --without-netapi --without-opencl --without-oss \
      --without-pulse --without-udev --without-unwind --without-inotify --without-dbus --without-wayland) > "$WORK/configure.log" 2>&1 \
      || { tail -30 "$WORK/configure.log"; die "configure 실패"; }
    sed -i '' 's|/\* #undef SONAME_LIBVULKAN \*/|#define SONAME_LIBVULKAN "libvulkan.1.dylib"|' "$BLD/include/config.h"
    sed -i '' 's|/\* #undef SONAME_LIBMOLTENVK \*/|#define SONAME_LIBMOLTENVK "libMoltenVK.dylib"|' "$BLD/include/config.h"
  fi
  say "make -j$JOBS"
  (cd "$BLD" && make -j"$JOBS") > "$WORK/build.log" 2>&1 || { tail -40 "$WORK/build.log"; die "빌드 실패"; }
}

cmd_pack() {
  local st="$WORK/ace-stage" out="$WORK/silver-ace-$ACE_REV.tar.xz" line dst src
  rm -rf "$st"; mkdir -p "$st/wine"
  while IFS= read -r line; do
    dst="${line%%:*}"; src="$BLD/${line#*:}"
    [ -f "$src" ] || die "빌드 결과가 없어요: ${line#*:}"
    mkdir -p "$st/wine/$(dirname "$dst")"; cp "$src" "$st/wine/$dst"
  done <<< "$MODULES"
  strip -x "$st/wine/bin/wineserver" "$st/wine/lib/wine/x86_64-unix/ntdll.so" 2>/dev/null || true
  codesign -f -s - "$st/wine/bin/wineserver" "$st/wine/lib/wine/x86_64-unix/ntdll.so"
  grep -o 'SERVER_PROTOCOL_VERSION [0-9]*' "$SRC/include/wine/server_protocol.h" | awk '{print "protocol="$2}' > "$st/wine/.silver-ace"
  { echo "rev=$ACE_REV"; echo "endfield=$ENDFIELD_REV"; echo "azur=$AZUR_REV"; } >> "$st/wine/.silver-ace"
  COPYFILE_DISABLE=1 tar -cJf "$out" -C "$st" wine
  echo "꾸러미: $out ($(stat -f %z "$out") bytes, sha256 $(shasum -a 256 "$out" | cut -d' ' -f1))"
}

case "${1:-}" in
  fetch) cmd_fetch ;; patch) cmd_patch ;; build) cmd_build ;; pack) cmd_pack ;;
  all) cmd_fetch; cmd_patch; cmd_build; cmd_pack ;;
  *) sed -n '2,15p' "$0"; exit 1 ;;
esac
