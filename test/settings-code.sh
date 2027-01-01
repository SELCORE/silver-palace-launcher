#!/bin/bash
# Settings as one line of text: making a code, reading one and putting the game's graphics values in. The Swift side
# (core/SharedSettings.swift) and the shell side have to say the same and leave the same files, for good codes and for ones that
# are cut, changed or made up by somebody. Temp folders.
#   test/settings-code.sh      CORE_FILE=<silvercore>   SHELL_ONLY=1 the shell side alone
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
SIDES="shell only swift"
if [ "${SHELL_ONLY:-0}" = 1 ]; then SIDES=shell
elif [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"
elif command -v swiftc >/dev/null 2>&1; then STRICT=1 ./build-core.sh "$T/silvercore" || { echo "FAIL core/ doesn't build"; exit 1; }
elif [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1
else echo "no swiftc here: the shell side alone, CI runs both"; SIDES=shell; fi
export HOME="$T/user" SILVER_HOME="$T/a home"; mkdir -p "$HOME" "$SILVER_HOME"; unset SILVER_CORE SILVER_UI SILVER_OVERRIDE
./test/one-file.sh --lib > "$T/lib.sh"
H="$SILVER_HOME"; INI="$T/saved/Config/WindowsClient/GameUserSettings.ini"; mkdir -p "$(dirname "$INI")"; PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); }
is() { if [ "$2" = "$3" ]; then ok; else FAIL=$((FAIL + 1)); [ $FAIL -gt 10 ] || echo "  FAIL $1: got '$2', want '$3'"; fi; }
RUN='. "$1"; shift; SELF_DIR="$CORE_DIR"; saved_dir() { echo "$SAVED"; }; game_up() { return 1; }; mac_chip() { echo "M4 Pro (한글)!"; }; macos_version() { echo 27.0; }; "$@"'
run() { local core="$1"; shift; CORE_DIR="$T" SAVED="$T/saved" SILVER_CORE="$core" /bin/bash -c "$RUN" _ "$T/lib.sh" "$@"; }
code_of() { local b; b="$(base64 | tr -d '\n=' | tr '+/' '-_')"; echo "SPP1-$b-$(printf '%s' "$b" | shasum -a 256 | cut -c1-8)"; }   # any text as a code with the right checksum
same() { # <name> <function and arguments>   what they say, errors too, and whether it works
  local name="$1" core rc; shift
  for core in $SIDES; do run $core "$@" > "$T/r.$core" 2>&1; rc=$?; LC_ALL=C sed -i.bak '/ignored null byte in input$/d' "$T/r.$core"; echo "end $((rc != 0))" >> "$T/r.$core"; done
  for core in $SIDES; do is "$name, $core" "$(cat "$T/r.$core")" "$(cat "$T/r.shell")"; done
}
ini() { # <round>  one of the game's settings files, more or less whole
  perl -e 'srand($ARGV[0]); my @k = qw(FrameRateLimit bUseVSync sg.ShadowQuality sg.TextureQuality sg.ResolutionQuality Other); my $e = $ARGV[0] % 3 ? "\n" : "\r\n"; my $o = "";
    for (1 .. int(rand(12))) { $o .= rand() < .3 ? ("[ScalabilityGroups]", "[/Script/Engine.GameUserSettings]", "[x]")[rand 3] : $k[rand @k] . "=" . (qw(60.000000 True 3 100), "", "\xff\xed", "a=b c")[rand 7]; $o .= $e } chop $o if $ARGV[0] % 5 == 0; print $o' "$1"; }

echo "== making a code"
for i in $(seq 1 25); do ini $i > "$INI"; printf 'engine=%s\nvram_cap=%s\ndx=11\nenv_vars=secret\n' dxmt $i > "$H/settings.conf"; same "code $i" cmd_profile export; done
rm "$INI"; same "no game settings yet" cmd_profile export; is "a code looks like one" "$(grep -cE '^profile=SPP1-[A-Za-z0-9_-]+-[0-9a-f]{8}$' "$T/r.shell")" 1
rm "$H/settings.conf"; same "no settings yet" cmd_profile export
printf '[/Script/Engine.GameUserSettings]\nFrameRateLimit=60.000000\n[ScalabilityGroups]\nsg.ShadowQuality=2\n' > "$INI"
for core in $SIDES; do
  C="$(run $core cmd_profile export)"; C="${C#profile=}"
  is "$core: what a code says" "$(run $core cmd_profile show "$C" | sed 's/^profile_item=//' | tr '\n' ' ')" \
    "v=1 chip=M4 Pro  mem=$(($(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824)) macos=27.0 engine=d3dmetal dx=auto metalfx=1 metal4=0 vram_cap=0 retina=0 dxmt_fps=off refresh_hz=0 g.FrameRateLimit=60.000000 g.sg.ShadowQuality=2 "
done

echo "== reading one"
same "with line breaks in it" cmd_profile show " ${C:0:20}"$'\n\t'"${C:20:9}"$'\r\n'"${C:29} "
is "line breaks don't matter" "$(grep -c '^profile_item=engine=d3dmetal$' "$T/r.shell")" 1
for c in "" x SPP1- "${C%?}" "${C#S}" "${C:0:40}" "SPP2${C#SPP1}" "${C/-/}" "$C$C" "${C}0" "${C%????}ffff" "${C:0:12}x${C:13}" "SPP1-abc-12345678" "${C/A/한}" "$C"$'\037'"home=/x" "%s %n $C" '!x'; do same "broken: ${c:0:16}" cmd_profile show "$c"; done
is "a wrong one is refused" "$(tail -n 1 "$T/r.shell")" "end 1"
B=QUJDREVGR0hJ; for b in ${B}K $B ${B}KA ${B}KLM; do   # whole letters only: some base64 programs refuse left over bits, others drop them
  same "letters missing ${#b}" cmd_profile show "SPP1-$b-$(printf '%s' $b | shasum -a 256 | cut -c1-8)"; done
{ for n in $(seq 1 150); do echo "g.sg.ShadowQuality=$n"; done; } > "$T/long"; same "nearly too long" cmd_profile show "$(head -c 2239 "$T/long" | code_of)"; is "that is read" "$(tail -n 1 "$T/r.shell")" "end 0"
same "too long" cmd_profile show "$(head -c 2300 "$T/long" | code_of)"; is "that isn't" "$(tail -n 1 "$T/r.shell")" "end 1"
printf 'engine=d3dmetal\ntpshell=0\nproxy=http://x\nenv_vars=A=1\ndx metalfx=1\ng.sg.ShadowQuality sg.EffectsQuality=1\ng.Evil=1\ndx=$(id)\nmetalfx=1;id\nretina=1\r\nchip=<b>M9</b>/../etc and much more than fits\nmacos=27\nmem=8\nmem=-8\ng.bUseVSync=True\ng.bUseVSync=true\ng.FrameRateLimit=-1\ng.FrameRateLimit=1.2.3\ng.sg.ShadowQuality=.5\n=x\nv=\ndx=12345678901234567\nx' > "$T/evil"
same "one made to do harm" cmd_profile show "$(code_of < "$T/evil")"
is "only known names and plain values" "$(sed 's/^profile_item=//' "$T/r.shell" | tr '\n' ' ')" "engine=d3dmetal chip=bM9betc and much more th macos=27 mem=8 g.bUseVSync=True g.FrameRateLimit=-1 end 0 "
for i in $(seq 1 40); do
  perl -e 'srand($ARGV[0]); my @k = qw(engine dx metalfx vram_cap retina g.FrameRateLimit g.bUseVSync g.sg.ShadowQuality g.sg.Nope mem v macos chip x); my @v = ("1", "11", "auto", "True", "False", "-1", "60.000000", "1.", ".5", "", "=", "a b", "\xff", "\xed\x95\x9c", "12345678901234567", "1234567890123456", "\r", "\t", "\0");
    print join(rand() < .1 ? "\n\n" : "\n", map { $k[rand @k] . (rand() < .95 ? "=" : "") . $v[rand @v] . (rand() < .1 ? $v[rand @v] : "") } 1 .. 2 + rand(20))' $i | code_of > "$T/c"
  same "made up $i" cmd_profile show "$(cat "$T/c")"
done

echo "== putting the game's values in"
for i in $(seq 1 25); do
  V="$(perl -e 'srand($ARGV[0]); my @k = qw(FrameRateLimit bUseVSync sg.ShadowQuality sg.TextureQuality sg.FoliageQuality); print join("\n", map { "g.$k[rand @k]=" . (qw(60 True 3 -1))[rand 4] } 1 .. 1 + rand(6))' $i)"
  for core in $SIDES; do ini $i > "$INI"; run $core game_values_put "$INI" "$V"; echo "end $?" >> "$INI"; cp "$INI" "$T/i.$core"; done
  for core in $SIDES; do if cmp -s "$T/i.shell" "$T/i.$core"; then ok; else is "values $i, $core" "$(diff "$T/i.shell" "$T/i.$core" | head -5)" ""; fi; done
done

echo "== graphics presets"
for i in $(seq 1 12); do for p in quiet balanced performance; do
  for core in $SIDES; do ini $i > "$INI"; run $core cmd_preset $p > "$T/i.$core" 2>&1; echo "end $?" >> "$T/i.$core"; cat "$INI" >> "$T/i.$core"; done
  for core in $SIDES; do if cmp -s "$T/i.shell" "$T/i.$core"; then ok; else is "$p $i, $core" "$(diff "$T/i.shell" "$T/i.$core" | head -5)" ""; fi; done
done; done
for core in $SIDES; do
  printf '[/Script/Engine.GameUserSettings]\r\nFrameRateLimit=144.000000\r\nbUseVSync=True\r\n[ScalabilityGroups]\r\nsg.ShadowQuality=0\r\nsg.AntiAliasingQuality=1\r\n' > "$INI"; cp "$INI" "$T/before"
  run $core cmd_preset balanced > /dev/null; is "$core: balanced" "$(tr -d '\r' < "$INI" | tr '\n' ' ')" "[/Script/Engine.GameUserSettings] FrameRateLimit=60.000000 bUseVSync=True [ScalabilityGroups] sg.ShadowQuality=2 sg.AntiAliasingQuality=1 sg.ViewDistanceQuality=2 sg.GlobalIlluminationQuality=2 sg.ReflectionQuality=2 sg.PostProcessQuality=2 sg.EffectsQuality=2 sg.FoliageQuality=2 sg.ShadingQuality=2 sg.LandscapeQuality=2 sg.TextureQuality=3 "
  mkdir -p "$H/backups/b/Config/WindowsClient"; cp "$T/before" "$H/backups/b/Config/WindowsClient/GameUserSettings.ini"; run $core preset_restore b
  is "$core: what the player had is back, the rest stays" "$(tr -d '\r' < "$INI" | sed -n '2p;5p;7p' | tr '\n' ' ')" "FrameRateLimit=144.000000 sg.ShadowQuality=0 sg.ViewDistanceQuality=2 "
  : > "$H/backups/b/Config/WindowsClient/GameUserSettings.ini"; cp "$INI" "$T/x"; run $core preset_restore b; is "$core: an empty backup changes nothing" "$? $(cmp "$INI" "$T/x" && echo same)" "0 same"
  chmod 500 "$(dirname "$INI")"; [ "$(id -u)" = 0 ] || { run $core cmd_preset quiet > /dev/null 2>&1; is "$core: no write, no change" "$? $(cmp "$INI" "$T/x" && echo same)" "1 same"; }; chmod 700 "$(dirname "$INI")"
done

echo "== loading one"
for core in $SIDES; do
  printf 'engine=dxmt\n' > "$H/settings.conf"; printf '[ScalabilityGroups]\nsg.ShadowQuality=0\n' > "$INI"; rm -rf "$H/backups"
  is "$core: loading a code" "$(run $core cmd_profile import "$(printf 'v=1\ndx=12\nvram_cap=nonsense\nretina=1\ng.sg.ShadowQuality=3\ng.FrameRateLimit=60\n' | code_of)" 2>&1 | tr '\n' ' ')" "profile_applied=4 profile_skipped=1 "
  is "$core: the game's file" "$(tr '\n' ' ' < "$INI")" "[ScalabilityGroups] sg.ShadowQuality=3 [/Script/Engine.GameUserSettings] FrameRateLimit=60 "
  is "$core: what was there is backed up" "$(cat "$H"/backups/*-manual/Config/WindowsClient/GameUserSettings.ini | tr '\n' ' ')" "[ScalabilityGroups] sg.ShadowQuality=0 "
  is "$core: the settings" "$(LC_ALL=C sort "$H/settings.conf" | tr '\n' ' ')" "dx=12 engine=dxmt retina=1 "
  rm "$INI"; is "$core: without the game's file its values are left out" "$(run $core cmd_profile import "$(printf 'dx=11\ng.sg.ShadowQuality=3\n' | code_of)" 2>&1 | tr '\n' ' ')" "profile_applied=1 profile_skipped=1 "
done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
