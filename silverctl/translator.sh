# shellcheck shell=bash
# translator: what translates the game's x64 code inside the arm64 Wine: the FEX that comes with it, or Apple's (experimental)

# arm64 Wine의 ntdll은 HKLM\Software\Microsoft\Wow64\amd64의 기본값에 적힌 DLL로 x64 프로그램을 번역해요. 처음 값은 xtajit64.dll(FEX)이고,
# Apple 번역기(CrossArchitecture)는 GPTK 4.0 베타 4부터 들어 있어요. 설정 arm64_apple을 켜면 그 파일을 Wine과 Windows 폴더에 넣고 이 값을
# 바꿔요. 32비트 프로그램은 늘 FEX예요. 게임 없이 한 시험에서 프로그램이 멈추는 문제가 남아 있어서 기본은 꺼져 있어요.
# 파일은 저장소에도 Wine 꾸러미에도 없어요: 사용자가 Apple 사용권에 동의하고 받거나 자기 GPTK에서 가져와요.
CROSSARCH="$ENGINE_DIR/crossarch"
CROSSARCH_DLL=libcrossarchitecture.dll
CROSSARCH_SO=libcrossarchitecture.so
FEX_DLL=xtajit64.dll
TRANSLATOR_TRIED="$WINE_DIR/.silver-translator"   # 이 Wine에서 켜 본 Apple 번역기의 판. 새 Wine에는 없어서 다시 켜 봐요

crossarch_in() { # <GPTK의 lib 폴더>  Apple 번역기가 들어 있나요
  [ -d "$1/external/CrossArchitecture.framework" ] && [ -s "$1/wine/aarch64-windows/$CROSSARCH_DLL" ] && [ -s "$1/wine/aarch64-unix/$CROSSARCH_SO" ]
}
crossarch_take() { # <GPTK의 lib 폴더>  Apple이 서명한 것만 engines/에 둬요
  local n="$CROSSARCH.new" ver
  codesign -v -R="anchor apple" "$1/external/CrossArchitecture.framework" >/dev/null 2>&1 || return 1
  ver="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$1/external/CrossArchitecture.framework/Versions/A/Resources/Info.plist" 2>/dev/null)" || ver='?'   # 파일이 없으면 PlistBuddy가 오류를 stdout에 써요
  rm -rf "$n"
  { mkdir -p "$n" && clone_dir "$1/external/CrossArchitecture.framework" "$n/CrossArchitecture.framework" &&
    cp "$1/wine/aarch64-windows/$CROSSARCH_DLL" "$1/wine/aarch64-unix/$CROSSARCH_SO" "$n/" && echo "$ver" > "$n/VERSION"; } 2>/dev/null || { rm -rf "$n"; return 1; }
  rm -rf "$CROSSARCH"; mv "$n" "$CROSSARCH"
}
cmd_get_translator() { # --accept   올려 둔 GPTK 4.0 압축에서 Apple 번역기만 가져와요 (D3DMetal은 고른 판 그대로 둬요)
  local tmp="" lic="" l
  [ "${1:-}" = --accept ] || die "Apple 사용권에 동의해야 Apple 번역기를 받을 수 있어요."
  gptk_unpack 4
  l="$tmp/x/redist/lib"
  if ! { crossarch_in "$l" && crossarch_take "$l"; }; then rm -rf "$tmp"; die "Apple 번역기를 가져오지 못했어요."; fi
  cp "$lic" "$CROSSARCH/License.rtf" 2>/dev/null || missed "keep Apple's license next to its translator"
  rm -rf "$tmp"
  first_line "$CROSSARCH/VERSION"; echo "crossarch=$REPLY"
}
translator_apple() { [ "$(setting arm64_apple)" = 1 ] && [ -s "$CROSSARCH/VERSION" ]; }   # Apple 번역기로 켜야 하나요
translator_reg_read() { # 레지스트리 파일에 적힌 번역기 DLL (없으면 빈칸: ntdll이 FEX를 써요)
  REPLY="$(LC_ALL=C awk 'BEGIN { h = "[software\\\\microsoft\\\\wow64\\\\amd64]" }
    /^\[/ { on = index(tolower($0), h) == 1 } on && /^@="/ { sub(/^@="/, ""); sub(/"$/, ""); print; exit }' "$PREFIX/system.reg" 2>/dev/null || true)"
}
translator_now() { # fex | apple | 모르는 DLL 이름
  local REPLY; translator_reg_read
  case "$REPLY" in ""|"$FEX_DLL") echo fex ;; "$CROSSARCH_DLL") echo apple ;; *) echo "$REPLY" ;; esac
}
translator_reg_lines() { # <DLL 이름>  그 번역기로 바꾼 system.reg. 값 줄은 늘 묶음 머리 바로 아래에 하나만 둬요
  LC_ALL=C awk -v v="@=\"$1\"" 'BEGIN { k = "Software\\\\Microsoft\\\\Wow64\\\\amd64"; h = tolower("[" k "]") }
    /^\[/ { on = index(tolower($0), h) == 1; if (on) { print; if (!done) print v; done = 1; next } }
    on && /^@=/ { next }
    /^;; End$/ && !done { add() }   # Silver Wine은 이 줄이 맨 끝에 없으면 망가진 파일로 보고 예전 것으로 바꿔요
    { print }
    END { if (!done) add() }
    function add() { printf "\n[%s] 0\n%s\n", k, v; done = 1 }' "$PREFIX/system.reg"
}
translator_files() { # copy: 다른 것만 다시 넣어요. check: 다 같은지만 봐요
  local lw="$WINE_DIR/lib" s d
  if ! diff -rq "$CROSSARCH/CrossArchitecture.framework" "$lw/external/CrossArchitecture.framework" >/dev/null 2>&1; then
    [ "$1" = copy ] || return 1
    rm -rf "$lw/external/CrossArchitecture.framework"
    clone_dir "$CROSSARCH/CrossArchitecture.framework" "$lw/external/CrossArchitecture.framework" 2>/dev/null || return 1
  fi
  while read -r s d; do
    cmp -s "$CROSSARCH/$s" "$d/$s" && continue
    { [ "$1" = copy ] && cp "$CROSSARCH/$s" "$d/$s.new" && mv -f "$d/$s.new" "$d/$s"; } 2>/dev/null || return 1
  done <<< "$CROSSARCH_DLL $lw/wine/aarch64-windows
$CROSSARCH_SO $lw/wine/aarch64-unix
$CROSSARCH_DLL $DRIVE_C/windows/system32"
}
# 설정에 맞는 번역기로 파일과 레지스트리를 맞춰요. Wine이 꺼져 있을 때만 불러요 (켜져 있으면 wineserver가 옛 값으로 덮어써요).
# 레지스트리를 맨 끝에 바꿔서, 파일을 넣다 끊기거나 다 못 넣었으면 FEX로 남아요. 끈 뒤에 남는 Apple 파일은 아무도 안 불러요.
translator_put() {
  local to="$FEX_DLL" REPLY rc=0
  [ -f "$PREFIX/system.reg" ] || return 0
  if translator_apple; then if translator_files copy; then to="$CROSSARCH_DLL"; else rc=1; fi; fi
  translator_reg_read
  if [ "${REPLY:-$FEX_DLL}" != "$to" ]; then write_from "$PREFIX/system.reg" translator_reg_lines "$to" || rc=1; fi
  return $rc
}
translator_right() { # 이미 설정대로인가요
  if ! translator_apple; then [ "$(translator_now)" = fex ]; return; fi
  cmp -s "$CROSSARCH/VERSION" "$TRANSLATOR_TRIED" && [ "$(translator_now)" = apple ] && translator_files check
}
translator_runs() { # 지금 번역기로 x64 프로그램이 켜지나요 (앱에 든 spwin.exe가 x64예요). 볼 수 없으면 켜진 걸로 쳐요
  local e out; e="$(spwin_exe)" || return 0
  out="$(timed 90 w "$e" /gamewin 2>/dev/null || true)"
  [[ "$out" == *gamewin=* ]]
}
# 공식 실행기나 게임을 켜기 직전에 (apply_settings): 설정이 바뀌었으면 번역기를 바꿔요. 이미 떠 있는 Wine은 건드리지 않고 다음에 해요.
translator_apply() {
  local i held=$CHANGE_MINE
  runtime_arm64 && [ -f "$PREFIX/system.reg" ] || return 0
  if [ "$(setting arm64_apple)" = 1 ] && [ ! -s "$CROSSARCH/VERSION" ]; then warn "Apple 번역기 파일이 없어서 기본 번역기로 켜요."; fi
  ! translator_right || return 0
  ! game_up && ! launcher_up && change_begin translator || return 0
  for i in 1 2 3 4 5 6 7 8 9 10; do wine_running || break; sleep 0.5; done   # 방금 끝난 일의 wineserver는 3초쯤 더 떠 있어요
  if ! wine_running; then
    if ! translator_put; then warn "번역기를 바꾸지 못했어요. 저장 공간을 확인해 주세요."
    elif translator_apple; then
      if translator_runs; then cp "$CROSSARCH/VERSION" "$TRANSLATOR_TRIED" 2>/dev/null || missed "remember that Apple's translator works"
      else
        prefix_stop
        ( cmd_set arm64_apple 0 ) >/dev/null 2>&1 || missed "turn Apple's translator off in the settings"
        SILVER_OVERRIDE="arm64_apple=0 ${SILVER_OVERRIDE:-}" translator_put || true   # 설정 파일에 못 썼어도 지금은 FEX로
        warn "Apple 번역기로 프로그램이 켜지지 않아서 기본 번역기로 되돌렸어요."
      fi
    fi
  fi
  [ "$held" = 1 ] || change_end
}
