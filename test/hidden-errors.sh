#!/bin/bash
# A step that fails must not be taken for done: a full disk or a stuck Wine at every place where silverctl goes on after a failure.
# Afterwards the way back has to be there still, and the player or logs/soft-errors.txt has to know. Temp folder, no Wine, no game.
#   test/hidden-errors.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home0"; mkdir -p "$HOME"
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
cat > "$T/fakes.sh" <<'E2'
game_up() { [ -n "${GAME:-}" ]; }; launcher_up() { return 1; }; on_battery() { [ -n "${BATTERY:-}" ]; }; core_on() { return 1; }
tail() { if [ "$1" = -r ]; then shift; perl -e 'print reverse <>' "$@"; else command tail "$@"; fi; }
sleep() { :; }
E2
# the disk is full from the n-th small file on (counted in a file, many writes happen in a shell of their own)
cat > "$T/full.sh" <<'E2'
eval "real_$(declare -f write_from)"
write_from() { echo x >> "$HOME/writes"; [ "$(grep -c x "$HOME/writes")" -lt "$FULL" ] && real_write_from "$@"; }
E2
fn() { rm -f "$HOME/writes"; /bin/bash -c '. "$1/lib.sh"; . "$1/fakes.sh"; [ -z "${FULL:-}" ] || . "$1/full.sh"; eval "$2"' _ "$T" "$1" 2>&1; }
GS=/Script/Engine.GameUserSettings
fresh() { # every case gets its own data folder, with a game that ran once
  N=$((N + 1)); SILVER_HOME="$T/home$N"; S="$SILVER_HOME/settings.conf"; SOFT="$SILVER_HOME/logs/soft-errors.txt"
  C="$SILVER_HOME/prefix/drive_c"; G="$C/Program Files/Silver Palace"
  mkdir -p "$SILVER_HOME"; G="$(fn game_dir)/SilverPalace/Saved"; mkdir -p "$G/Config/WindowsClient" "$G/LocalCache"
  U="$G/Config/WindowsClient/GameUserSettings.ini"; E="$G/Config/WindowsClient/Engine.ini"
  printf '[%s]\nFrameRateLimit=144.000000\nResolutionSizeX=2560\nResolutionSizeY=1440\n[ScalabilityGroups]\nsg.ShadowQuality=3\nsg.TextureQuality=3\n[D3DRHIPreference]\nPreferredRHI=dx12\n' "$GS" > "$U"
  printf '[SystemSettings]\nr.FidelityFX.FI.Load=0\nr.Mine=1\n' > "$E"
}
val() { sed -n "s/^$2=//p" "$1"; }
there() { [ -e "$1" ] && echo yes || echo no; }

echo "== graphics lowered on battery come back"
for how in "full disk" "half full disk"; do
  n=1; [ "$how" = "full disk" ] || n=3
  fresh; echo power_preset=1 > "$S"
  BATTERY=1 fn power_preset > /dev/null; ok "sanity, $how: lowered on battery" "$(val "$U" FrameRateLimit)" 60.000000
  cp "$U" "$T/low"; FULL=$n fn power_preset > /dev/null
  ok "$how when the power is back: all or nothing" "$(cmp "$U" "$T/low" && echo same)" same
  fn power_preset > /dev/null; ok "$how: the next start brings them back" "$(val "$U" FrameRateLimit) $(val "$U" sg.ShadowQuality)" "144.000000 3"
done
fresh; echo power_preset=1 > "$S"; BATTERY=1 fn power_preset > /dev/null
fn 'eval "real_$(declare -f preset_restore)"; preset_restore() { return 1; }; cmd_set power_preset 0' > /dev/null; fn power_preset > /dev/null
ok "switched off while it couldn't be put back: the next start does it" "$(val "$U" FrameRateLimit)" 144.000000
fresh; echo power_preset=1 > "$S"; BATTERY=1 fn power_preset > /dev/null; GAME=1 fn 'cmd_set power_preset 0' > /dev/null; fn power_preset > /dev/null
ok "switched off during a game: the next start does it" "$(val "$U" FrameRateLimit)" 144.000000
fresh; echo power_preset=1 > "$S"; for n in 1 2 5; do BATTERY=1 FULL=$n fn power_preset > /dev/null; done
ok "full disk while lowering them: not lowered without a way back" "$(val "$U" FrameRateLimit)$(there "$SILVER_HOME/.preset-battery")" 144.000000no
fresh; echo power_preset=1 > "$S"; BATTERY=1 fn power_preset > /dev/null; rm -rf "$SILVER_HOME/backups"; fn power_preset > /dev/null
ok "backup deleted by hand: given up, with a line about it" "$(there "$SILVER_HOME/.preset-battery") $(grep -c battery "$SOFT" 2>/dev/null)" "no 1"

echo "== values the launcher put into the game's files go away again"
gone() { # <name> <settings that turn it on> <settings that turn it off> <step> <file> <key> <value before>
  fresh; printf '%s\n' "$2" > "$S"; touch "$SILVER_HOME/.dx-chosen"
  fn "fsr_metalfx_dir() { [ \"\$(setting fsr_metalfx)\" = 1 ]; }; game_settings_apply $4" > /dev/null
  ok "sanity, $1: set" "$([ "$(val "${!5}" "$6")" != "$7" ] && echo changed)" changed
  printf '%s\n' "$3" > "$S"
  for n in 1 2; do FULL=$n fn "fsr_metalfx_dir() { return 1; }; game_settings_apply $4" > /dev/null; done
  ok "$1: a line about the failure" "$([ -s "$SOFT" ] && echo yes)" yes
  fn "fsr_metalfx_dir() { return 1; }; game_settings_apply $4" > /dev/null
  ok "$1: off after a full disk" "$(val "${!5}" "$6")" "$7"
}
gone DirectX dx=11 dx=auto dx U PreferredRHI dx12
gone "web screen" web_gpu=0 web_gpu=1 web_gpu E r.CEFGPUAcceleration ""
gone "FSR frames" fsr_metalfx=1 fsr_metalfx=0 fsr_fg E r.FidelityFX.FI.Load 0
gone "recording frames" $'rec_mode=1\nrec_fps=30' rec_mode=0 rec U FrameRateLimit 144.000000
for s in "pad_icons pad_icons=ps" "hdr_off x=1" "rt_off raytracing=0"; do
  fresh; echo "${s#* }" > "$S"; printf '[%s]\nbUseHDRDisplayOutput=True\n[RayTracing]\nr.RayTracing.EnableinGame=True\n' "$GS" > "$U"
  ok "${s% *}: doesn't say applied on a full disk" "$(FULL=1 fn "engine_current() { echo d3dmetal; }; ( ${s% *}_apply ) || true" | grep -c _applied=)" 0
done

echo "== low spec off, and what it remembers"
low() { fresh; printf 'metalfx=1\nmetal_hud=1\nlauncher_close=0\nstart_preset=performance\n' > "$S"; fn 'cmd_low_spec on' > /dev/null; }
low; ok "sanity: on" "$(fn 'echo "$(setting metalfx)$(setting metal_hud)$(setting launcher_close)"') $(val "$U" FrameRateLimit)" "001 60.000000"
out="$(FULL=1 fn 'cmd_low_spec off')"
ok "full disk: says it didn't work" "$(grep -c '^오류: ' <<< "$out") $(grep -c '^low_spec=off' <<< "$out")" "1 0"
ok "full disk: the old values are still noted" "$(there "$SILVER_HOME/low-spec.saved")" yes
fn 'cmd_low_spec off' > /dev/null
ok "pressed again: all back" "$(fn 'echo "$(setting metalfx)$(setting metal_hud)$(setting launcher_close)$(setting start_preset)"') $(val "$U" FrameRateLimit)" "110performance 144.000000"
low; out="$(fn 'eval "real_$(declare -f cmd_config_restore)"; cmd_config_restore() { die "no"; }; cmd_low_spec off')"
ok "only the game's settings fail: said and noted" "$(grep -c '^오류: ' <<< "$out") $(there "$SILVER_HOME/low-spec.saved")" "1 yes"
low; rm -rf "$SILVER_HOME/backups"; ok "backup deleted by hand: not stuck" "$(fn 'cmd_low_spec off' | tail -1) $(there "$SILVER_HOME/low-spec.saved")" "low_spec=off no"
low; echo 'metal_hud=7' >> "$SILVER_HOME/low-spec.saved"; ok "a value that is not taken any more: not stuck" "$(fn 'cmd_low_spec off' | tail -1)" low_spec=off

echo "== backups, presets, display"
half='cp() { for a in "$@"; do :; done; case "$a" in */backups/*) head -c 9 "$U" > "$a"; return 1 ;; esac; command cp "$@"; }'
fresh; out="$(U="$U" fn "$half"'; ( cmd_config_backup manual ) || echo failed')"
ok "disk full in a backup: not called a backup, no half file left" "$(grep -c '^backup=' <<< "$out") $(find "$SILVER_HOME/backups" -type f 2>/dev/null | grep -c .)" "0 0"
fresh; before="$(cksum "$U")"; out="$(FULL=4 fn 'cmd_preset quiet')"
ok "disk full in a preset: whole file as before, and said" "$([ "$(cksum "$U")" = "$before" ] && echo same) $(grep -c '^오류: ' <<< "$out")" "same 1"
fresh; echo 1920x1080@1 > "$SILVER_HOME/.x"; before="$(cksum "$U")"
disp='display_key() { echo B; }; DISPLAY_LAST="$APP_HOME/last"; echo A > "$DISPLAY_LAST"; export SILVER_DISPLAY=1920x1080@1; display_res_put() { :; }; display_res_get() { :; }'
FULL=3 fn "$disp; ( display_auto_apply ) || true" > /dev/null
ok "disk full while fitting the display: never half a resolution" "$([ "$(cksum "$U")" = "$before" ] && echo same)" same
fn "$disp; display_auto_apply" > /dev/null; ok "sanity: fitted when it can write" "$(val "$U" ResolutionSizeX)x$(val "$U" ResolutionSizeY)" 1920x1080

echo "== D3DMetal"
gptk() { mkdir -p "$1/external/D3DMetal.framework" "$1/wine/x86_64-windows" "$1/wine/x86_64-unix"; for f in external/libd3dshared.dylib wine/x86_64-windows/d3d11.dll wine/x86_64-windows/d3d12.dll wine/x86_64-unix/d3d12.so; do echo x > "$1/$f"; done; }
mac='codesign() { :; }; ditto() { command cp -R "$1" "$2"; }; hdiutil() { :; }'
bad='cp() { case "$*" in *d3d12.dll*) return 1 ;; esac; command cp "$@"; }'
fresh; gptk "$T/gptk"; fn "$mac; cmd_gptk_import '$T/gptk'" > /dev/null; ok "sanity: imported" "$(fn 'd3dmetal_have && echo yes')" yes
fresh; out="$(fn "$mac; $bad; ( cmd_gptk_import '$T/gptk' ) || echo failed")"
ok "one file missing: not taken for complete" "$(fn 'if d3dmetal_have; then echo yes; fi') $(tail -1 <<< "$out")" " failed"
setup='check_mac() { :; }; rosetta_ok() { :; }; cmd_install_runtime() { :; }; cmd_init_prefix() { :; }; engine_settle() { :; }; gptk_find() { echo x; }; d3dmetal_have() { return 1; }'
fresh; out="$(SILVER_UI=1 fn "$setup; cmd_gptk_import() { die broken; }; cmd_setup; echo end")"
ok "a broken disk image doesn't end the setup" "$(tail -1 <<< "$out") $(grep -c '^오류' <<< "$out")" "end 0"

echo "== files from a half made Windows environment"
old() { fresh; O="$SILVER_HOME/backups/prefix-broken-1"; mkdir -p "$O/drive_c/users/me/AppData/Local/Save" "$O/drive_c/users/me/AppData/Roaming" "$O/drive_c/Program Files/Tool" "$C/users/me/AppData/Local" "$C/Program Files" "$C/windows"
  echo save > "$O/drive_c/users/me/AppData/Local/Save/1.sav"; echo old > "$O/drive_c/users/me/AppData/Local/both"; echo new > "$C/users/me/AppData/Local/both"; echo t > "$O/drive_c/Program Files/Tool/t"
  echo "$O" > "$SILVER_HOME/.prefix-bring-back"; }
save() { cat "$C/users/me/AppData/Local/Save/1.sav" 2>/dev/null; }
old; fn prefix_bring_back > /dev/null; ok "sanity: all there, the new one wins" "$(save) $(cat "$C/users/me/AppData/Local/both") $(cat "$C/Program Files/Tool/t")" "save new t"
# neither moving nor copying works for saves and programs, like on a disk that is full or read only for a moment
stuck='mv() { case "$*" in *Save*|*Tool*) return 1 ;; esac; command mv "$@"; }; cp() { return 1; }'
old; out="$(fn "$stuck; prefix_bring_back")"
ok "some don't come over: said" "$(grep -c '^주의: ' <<< "$out")" 1
ok "some don't come over: the game can still start" "$(there "$SILVER_HOME/.prefix-bring-back")" no
fn prefix_bring_back > /dev/null; ok "the next repair brings them" "$(save) $(there "$C/Program Files/Tool/t")" "save yes"
ok "and then it is done with" "$(there "$SILVER_HOME/.prefix-left")" no

echo "== switching accounts"
acc() { fresh; A="$SILVER_HOME/accounts/a"; mkdir -p "$A/hesdk" "$C/windows" "$SILVER_HOME/wine/bin"; printf '#!/bin/bash\n' > "$SILVER_HOME/wine/bin/wine"; chmod +x "$SILVER_HOME/wine/bin/wine"
  echo x > "$A/meta"; echo reg > "$A/reg1.reg"; echo reg > "$A/reg2.reg"
  fn "account_guard() { :; }; account_meta() { case \"\$2\" in winuser) echo u ;; flavor) setting runtime_flavor ;; esac; }; win_user() { echo u; }; wine_settle() { :; }; winpath() { echo \"\$1\"; }; hesdk_dir() { echo '$C/hesdk'; }; w() { $1; }; cmd_account use a"; }
ok "sanity: used" "$(acc ':' | grep -c '^account_used=')" 1
ok "nothing to delete is fine" "$(acc 'case "$*" in ("reg delete"*) return 1 ;; ("reg query HKCU\Software") ;; ("reg query"*) return 1 ;; esac' | grep -c '^account_used=')" 1
ok "the old login can't be deleted: not called used" "$(acc 'case "$*" in ("reg delete"*) return 1 ;; esac' | grep -c '^account_used=')" 0
ok "the new one can't be put in: not called used" "$(acc 'case "$*" in ("reg import"*) return 1 ;; esac' | grep -c '^account_used=')" 0

echo "== the beta's copy of the stable data"
seed() { # <what breaks>
  rm -rf "$T/user2"; H2="$T/user2/Library/Application Support"; mkdir -p "$H2/Silver Palace Launcher/prefix"
  echo "game=$H2/Silver Palace Launcher/prefix/drive_c/g.exe" > "$H2/Silver Palace Launcher/exes.conf"
  ( export HOME="$T/user2"; unset SILVER_HOME; /bin/bash -c '. "$1/lib.sh"; . "$1/fakes.sh"; CHANNEL=beta; APP_HOME="$HOME/Library/Application Support/Beta Silver Palace Launcher"; cp() { local o="$1"; shift; command cp "${o/c/}" "$@"; }; eval "$2"; beta_home_seed' _ "$T" "$1" ) > "$T/seed.out" 2>&1
  B="$H2/Beta Silver Palace Launcher"; [ -f "$B/exes.conf" ] || { echo none; return; }
  if grep -q "/Silver Palace Launcher/" "$B/exes.conf"; then echo stable; else echo beta; fi; }
ok "sanity: the copy points at itself" "$(seed :)" beta
ok "paths can't be changed: no copy that starts the stable game" "$(seed 'perl() { case "$*" in (*SRC*) return 1 ;; esac; command perl "$@"; }; env() { case "$*" in (*SRC*) return 1 ;; esac; command env "$@"; }')" none

echo "== quitting, and what is said"
fresh; out="$(fn 'prefix_free() { :; }; wine_running() { return 0; }; wserver() { :; }; cmd_stop')"
ok "Wine won't quit: not called quit" "$(grep -c '모두 껐어요' <<< "$out")" 0
ok "arm64 settings that don't come back are said" "$(fresh; printf 'low_spec=0\ndx=12\n' > "$SILVER_HOME/settings-before-arm64"; FULL=1 fn 'arm64_settings arm64' | grep -c '^주의: ')" 1
fresh; out="$(fn '( die "a reason" ) >/dev/null 2>&1 || missed "do it"; false')"
ok "a failure after one that was passed over is still said" "$(grep -c '^오류: ' <<< "$out")" 1
ok "the line has what and why" "$(grep -c 'could not do it (code 1): a reason$' "$SOFT" 2>/dev/null)" 1
fresh; fn 'for ((i = 0; i < 1500; i++)); do echo "0123456789012345678901234567890123456789012345678901234567890 $i"; done > "$HOME/l"; mkdir -p "$LOG_DIR"; mv "$HOME/l" "$SOFT_ERRORS"; missed x' > /dev/null
ok "the file stays short" "$(wc -l < "$SOFT" 2>/dev/null | tr -d ' ')" 200
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
