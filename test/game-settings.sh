#!/bin/bash
# The game's own settings files right before a start: the Swift side (core/GameSettings.swift) and the shell side
# (silverctl/game-config.sh) have to leave the very same files, and a cut in between must not lose what the player had.
# Temp folders, made up files, no game.
#   test/game-settings.sh      CORE_FILE=<silvercore>   ROUNDS=<n> random mixes (default 120)   SEED=<n>   SHELL_ONLY=1
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if [ -z "${CORE_FILE:-}" ] && [ -z "${SHELL_ONLY:-}" ] && ! command -v swiftc >/dev/null 2>&1; then
  if [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1; fi
  echo "no swiftc here: only the shell side"; SHELL_ONLY=1
fi
SEED="${SEED:-$(date +%s)}"; ROUNDS="${ROUNDS:-120}"
if [ -z "${PART:-}" ]; then
  out="$(mktemp -d)"; core="${CORE_FILE:-$out/silvercore}"; rc=0
  [ -n "${CORE_FILE:-}${SHELL_ONLY:-}" ] || STRICT=1 ./build-core.sh "$core" || { echo "FAIL core/ doesn't build"; exit 1; }
  for p in 0 1 2 3; do PART=$p SEED=$SEED ROUNDS=$ROUNDS SHELL_ONLY="${SHELL_ONLY:-}" CORE_FILE="$core" "$0" > "$out/$p.txt" 2>&1 & eval "p$p=$!"; done
  for p in 0 1 2 3; do eval "wait \$p$p" || rc=1; cat "$out/$p.txt"; done
  rm -rf "$out"; [ $rc = 0 ] && echo "all parts passed" || echo "FAILED (SEED=$SEED)"; exit $rc
fi
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/a home"; mkdir -p "$HOME"; unset SILVER_CORE SILVER_UI SILVER_OVERRIDE SILVER_SAFE
[ -n "${SHELL_ONLY:-}" ] || cp "$CORE_FILE" "$T/silvercore"
./test/one-file.sh --lib > "$T/lib.sh"
H="$SILVER_HOME"; G="$T/the game"; S="$G/SilverPalace/Saved"; W="$S/Config/WindowsClient"; GUS="$W/GameUserSettings.ini"; ENG="$W/Engine.ini"
PASS=0 FAIL=0
ALL="dx rt_off hdr_off game_lang pad_icons web_gpu fsr_fg rec"
apply() { # <shell|only|swift> <FSR bridge 0|1> <steps...>
  local core="$1" fsr="$2"; shift 2
  FSR="$fsr" G="$G" SILVER_CORE="$core" /bin/bash -c '. "$1"; shift; SELF_DIR="${SILVER_CORE_DIR:-$SELF_DIR}"; game_dir() { echo "$G"; }; fsr_metalfx_dir() { [ "$FSR" = 1 ]; }; launcher_up() { return 1; }; game_up() { return 1; }; game_settings_apply "$@"' _ "$T/lib.sh" "$@" 2>/dev/null; }
export SILVER_CORE_DIR="$T"
# every file and what is in it. the times in backup names are left out, their order stays
tree() { perl -MFile::Find -e 'for my $r (@ARGV) { my (@o, %n); find({no_chdir => 1, wanted => sub { return if -d $_; my $f = substr($_, length $r); my $t = ""; if (open(my $h, "<", $_)) { local $/; $t = <$h> // "" }
  if ($f =~ s{/backups/(\d{8}-\d{6})-}{/backups/TIME-}) { $n{$1} = 1; $f .= " " . keys(%n) } $t =~ s/([^ -~])/sprintf "\\%02x", ord $1/ge; push @o, "$f: $t" }, preprocess => sub { sort @_ }}, $r); print map { "$_\n" } @o }' "$H" "$S"; }
now() { LC_ALL=C sed -n "s/^$2=//p" "$1" | LC_ALL=C tr -d '\r' | tail -1; }   # <file> <key>
fresh() { rm -rf "$H" "$G"; mkdir -p "$H/wine" "$W" "$S/LocalCache"; : > "$H/.dx-chosen"; echo d3dmetal > "$H/wine/.silver-engine"; : > "$H/settings.conf"; }
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }

RANDOM=$((SEED % 30000 + PART))
one() { local n=$((RANDOM % $# + 1)); printf '%s' "${!n}"; }
lines() { # <file> <line end> <section>...  random sections with the keys that count and some that don't
  local f="$1" e="$2" s k n; shift 2; : > "$f"
  [ $((RANDOM % 6)) != 0 ] || printf '%s%b' "$(one ';made by the game' 'FrameRateLimit=9' 'r.FidelityFX.FI.Load=0' '')" "$e" >> "$f"
  for s in "$@"; do
    [ $((RANDOM % 4)) != 0 ] || continue
    printf '%s%b' "$(one "[$s]" "[$s]" "[$s]" "[$s]" "[$s]" "[$s" " [$s]")" "$e" >> "$f"
    for ((n = RANDOM % 5; n > 0; n--)); do
      k="$(one FrameRateLimit bUseHDRDisplayOutput r.RayTracing.EnableinGame PreferredRHI SP.KeyIcon.ForceDeviceSet r.CEFGPUAcceleration r.FidelityFX.FI.Load r.Streamline.DLSSG.Load Other framerateLimit)"
      printf '%b%s=%b%b' "$(one '' '' '' '' ' ' ';')" "$k" "$(one 0 1 2 True true False dx11 dx12 60.000000 30.000000 '' 'a=b' '\0355\0225 x' '\0377\0376' '60 fps')" "$(one "$e" "$e" "$e" "$e" '\n' '\r\n')" >> "$f"
    done
  done
  [ $((RANDOM % 5)) != 0 ] || printf 'last=1' >> "$f"
}
random_state() {
  local e k n; fresh; e="$(one '\n' '\r\n')"
  lines "$GUS" "$e" /Script/Engine.GameUserSettings D3DRHIPreference RayTracing ScalabilityGroups /Script/Engine.GameUserSettings
  lines "$ENG" "$e" Core.System SystemSettings /Script/Engine.RendererSettings SystemSettings
  [ $((RANDOM % 8)) != 0 ] || rm "$GUS"
  case $((RANDOM % 8)) in 0) rm "$ENG" ;; 1) rm -r "$W" ;; esac
  n="$(one 5 10 8 1)"; e="$(one '' '\n  ' ' ')"
  case $((RANDOM % 5)) in 0) ;; 1) printf '{"140000":{"value":%s},"140000":{"value":3}}' "$n" > "$S/LocalCache/Common.json" ;; 2) printf '{"140000":{"value":x}}\n' > "$S/LocalCache/Common.json" ;;
    *) printf "{\"1\":{\"value\":2},\"140000\":{$e\"value\":$e%s$e}}" "$n" > "$S/LocalCache/Common.json" ;; esac
  echo '{}' > "$S/LocalCache/GraphicsQuality.json"
  {
    for k in "dx $(one auto 11 12)" "engine $(one d3dmetal dxmt)" "raytracing $(one 0 0 1)" "game_lang $(one '' ko_KR ru_RU xx)" "pad_icons $(one game ps xbox)" "web_gpu $(one 0 1)" "rec_mode $(one 0 1)" "rec_fps $(one off 30 60)"; do
      [ $((RANDOM % 5)) = 0 ] || echo "${k%% *}=${k#* }"; done
  } > "$H/settings.conf"
  one d3dmetal d3dmetal dxmt > "$H/wine/.silver-engine"; [ $((RANDOM % 4)) != 0 ] || echo arch=arm64 > "$H/wine/.silver-wine"
  [ $((RANDOM % 3)) != 0 ] || printf '%s\n' "$(one 'dx11 dx12' dx12 'dx11 a b' '')" > "$H/.dx-applied"
  [ $((RANDOM % 3)) != 0 ] || printf '%s\n' "$(one '30.000000 60.000000' '60.000000 ' '60.000000 60.000000' '30.000000' '')" > "$H/.rec-fps"
  [ $((RANDOM % 3)) != 0 ] || : > "$H/.web-gpu-applied"
  [ $((RANDOM % 3)) != 0 ] || printf '%s\n' "$(one 'SystemSettings|r.FidelityFX.FI.Load|0' 'SystemSettings|r.Streamline.DLSSG.Load|' 'Core.System|x|1|2' '||' '')" "$(one '' 'Core.System|r.FidelityFX.FI.Load|')" > "$H/.fsr-fg-applied"
  if [ $((RANDOM % 4)) = 0 ]; then mkdir -p "$H/backups"; echo old > "$H/backups/Engine.ini.original"; for n in 10 11 12 13 14 15 16 17 18 19 20; do mkdir "$H/backups/202401$n-000000-auto"; echo "$n" > "$H/backups/202401$n-000000-auto/x"; done; fi
}
if [ -z "${SHELL_ONLY:-}" ]; then
  echo "== random files, both sides"
  same=0
  for ((i = 0; i < ROUNDS / 4; i++)); do
    fsr=$((RANDOM % 2)); random_state; rm -rf "$T/kept"; mkdir "$T/kept"; cp -Rp "$H" "$T/kept/home"; cp -Rp "$G" "$T/kept/game"; tree > "$T/start"
    for core in shell only; do rm -rf "$H" "$G"; cp -Rp "$T/kept/home" "$H"; cp -Rp "$T/kept/game" "$G"; apply $core $fsr $ALL; echo "exit $?" > "$T/$core"; tree >> "$T/$core"; done
    if cmp -s "$T/shell" "$T/only"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); [ $FAIL -gt 4 ] || { echo "  FAIL round $i of part $PART, fsr $fsr: $(tr '\n' ' ' < "$H/settings.conf")"; diff "$T/shell" "$T/only" | cut -c1-400 | head -8; diff "$T/start" "$T/shell" | cut -c1-400 | head -8; }; fi
    ! diff "$T/start" <(sed 1d "$T/shell") >/dev/null || same=$((same + 1))
  done
  echo "  $((ROUNDS / 4)) mixes, $same of them with nothing to do"
fi

played() { fresh; printf '[/Script/Engine.GameUserSettings]\r\nFrameRateLimit=144.000000\r\nbUseHDRDisplayOutput=True\r\nname=\377\r\n[D3DRHIPreference]\r\nPreferredRHI=dx12\r\n[RayTracing]\r\nr.RayTracing.EnableinGame=True\r\n' > "$GUS"
  printf '[SystemSettings]\nr.FidelityFX.FI.Load=0\n[Core.System]\nPaths=x\n' > "$ENG"; printf '{"140000":{\n "value":5}}' > "$S/LocalCache/Common.json"
  printf 'dx=11\ngame_lang=ru_RU\npad_icons=ps\nrec_mode=1\nrec_fps=30\n' > "$H/settings.conf"; }
off() { printf 'dx=auto\nweb_gpu=1\nraytracing=1\n' > "$H/settings.conf"; }
values() { echo "$(now "$GUS" FrameRateLimit) $(now "$GUS" PreferredRHI) $(now "$ENG" r.FidelityFX.FI.Load) $(now "$ENG" SP.KeyIcon.ForceDeviceSet) $(now "$ENG" r.CEFGPUAcceleration)"; }
if [ "$PART" = 0 ]; then for core in ${SHELL_ONLY:+shell} $([ -n "${SHELL_ONLY:-}" ] || echo shell only); do
  echo "== on and off again ($core)"
  played; apply $core 1 $ALL; ok "all of it is set" "$(values)" "30.000000 dx11 1 2 0"
  ok "  hdr and ray tracing off, language" "$(now "$GUS" bUseHDRDisplayOutput) $(now "$GUS" r.RayTracing.EnableinGame) $(tr -dc '0-9' < "$S/LocalCache/Common.json")" "False False 1400008"
  ok "  bytes that are no text and the line ends stay" "$(LC_ALL=C grep -c $'^name=\377\r$' "$GUS") $(LC_ALL=C grep -vc $'\r$' "$GUS")" "1 0"
  before="$(tree)"; apply $core 1 $ALL; ok "again: nothing to do" "$([ "$(tree)" = "$before" ] && echo same)" same
  off; apply $core 0 $ALL; ok "all off: what the player had is back" "$(values)" "144.000000 dx12 0  "
  ok "  no marks left" "$(ls -A "$H" | grep -c 'applied\|rec-fps')" 0
  played; apply $core 1 rec; LC_ALL=C sed 's/FrameRateLimit=.*/FrameRateLimit=90.000000/' "$GUS" > "$T/x"; cp "$T/x" "$GUS"; off; apply $core 0 rec; ok "changed in the game meanwhile: that one stays" "$(now "$GUS" FrameRateLimit)" 90.000000
  fresh; echo 'SystemSettings|r.FidelityFX.FI.Load|' > "$H/.fsr-fg-applied"; apply $core 0 fsr_fg; ok "the game's file is gone: nothing to take out, no error" "$(ls "$H/.fsr-fg-applied" "$H/logs/soft-errors.txt" "$ENG" 2>/dev/null)" ""
done; fi

# a cut anywhere, then the next start, then everything off: the player's own values have to be back
cut_test() { # <what> <core> <n-th>  answers 1 when nothing was cut
  played; echo 0 > "$T/n"; echo "$3" > "$T/at"
  ( PATH="$T/bin:$PATH" apply "$2" 1 $ALL ) >/dev/null 2>&1
  [ "$(cat "$T/n")" -ge "$3" ] || return 1
  apply "$2" 1 $ALL; a="$(values)"; off; apply "$2" 0 $ALL
  if [ "$a / $(values)" = "30.000000 dx11 1 2 0 / 144.000000 dx12 0  " ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "  FAIL $1 $3: $a / $(values)"; fi
}
mkdir "$T/bin"
if [ "$PART" = 1 ]; then
  echo "== the shell side killed at each file it swaps in"; kills=0
  # every step runs in its own process: the whole start is killed, not only the step
  printf '#!/bin/bash\nn=$(($(cat "%s") + 1)); echo $n > "%s"; [ $n -lt "$(cat "%s")" ] || { [ $n != "$(cat "%s")" ] || kill -9 $PPID; exit 1; }\nexec %s "$@"\n' "$T/n" "$T/n" "$T/at" "$T/at" "$(command -v mv)" > "$T/bin/mv"; chmod +x "$T/bin/mv"
  for ((k = 1; k < 60; k++)); do cut_test "killed at" shell $k || break; kills=$((kills + 1)); done
  ok "killed $kills times" "$([ $kills -ge 10 ] && echo enough)" enough
fi
if [ "$PART" = 2 ] && [ -z "${SHELL_ONLY:-}" ] && command -v strace >/dev/null 2>&1; then
  echo "== Swift killed at each file it swaps in"; kills=0; calls=rename,renameat,renameat2
  mv "$T/silvercore" "$T/core"
  printf '#!/bin/bash\n[ "$(cat "%s")" != 0 ] || exec "%s" "$@"\nstrace -qq -o /dev/null -e trace=%s -e inject=%s:signal=KILL:when=$(cat "%s") "%s" "$@"; rc=$?; [ $rc = 0 ] || echo 999 > "%s"; exit $rc\n' "$T/at" "$T/core" $calls $calls "$T/at" "$T/core" "$T/n" > "$T/silvercore"; chmod +x "$T/silvercore"
  for ((k = 1; k < 60; k++)); do
    played; echo 0 > "$T/n"; echo $k > "$T/at"; apply only 1 $ALL; [ "$(cat "$T/n")" = 999 ] || break
    kills=$((kills + 1)); echo 0 > "$T/at"; apply only 1 $ALL; a="$(values)"; off; apply only 0 $ALL
    if [ "$a / $(values)" = "30.000000 dx11 1 2 0 / 144.000000 dx12 0  " ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "  FAIL killed at $k: $a / $(values)"; fi
  done
  ok "killed $kills times" "$([ $kills -ge 10 ] && echo enough)" enough
fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
