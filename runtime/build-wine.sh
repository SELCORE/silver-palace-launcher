#!/bin/bash
# Builds Silver Wine: the launcher's own Wine runtime, tuned for Silver Palace.
#
# Base: the Azur Promilia launcher's runtime build (same author), pinned to one commit and checked
# by sha256: CodeWeavers' CrossOver source, the patches in its runtime/patches/apply.py (Korean
# keyboard and IME, Game Mode app bundle, wineserver and audio fixes, semaphore reuse, ...),
# DXMT built with its GPU hang fixes, and x86_64 FreeType/GnuTLS bundled in lib/.
#
# On top, for Silver Palace (UE5, DX11/DX12, Tencent ACE anti-cheat), patches from
# Endfield_FineWine (pinned commit) are compiled in, so the launcher needs no separate ACE module:
#   stage1-macos/0001          Rosetta 2 exception fixes (0F 1F NOP, privileged instructions)
#   stage1-macos/0004-0006     msync fixes (alert index on thread exit, wait-all rollback,
#                              one waiter node per thread): UE5 runs many worker threads on msync
#   stage1-macos/0012          pipe2 only where macOS has it (builds made with a newer SDK)
#   stage2-dwproton/em-backports, ace-core
#                              ntoskrnl kernel functions, callbacks and server objects that the
#                              ACE kernel component needs to load under Wine
#   stage2-dwproton/misc/0011  NtDelayExecution relative waits on QPC (frame pacing)
#   stage2-dwproton/misc/0009-0010, retargeted to Silver Palace (silver_tpshell_retarget)
#                              Endfield_FineWine's workaround for Tencent's protection shell
#                              (tpshell): GetProcAddress gives an int3 stub instead of
#                              KiUserApcDispatcher / KiUserCallbackDispatcher. OFF by default (the
#                              game reaches its title screen and runs for 20 minutes without it);
#                              WINE_SILVER_TPSHELL=1 turns it on, and only for
#                              SilverPalaceClient.exe and SilverPalaceClient-Win64-Shipping.exe.
#                              It hands the protection shell a stand-in for two ntdll functions, so
#                              the anti-cheat may treat it as tampering: use it only if needed.
# Silver Wine's own: winemac.drv hands a hidden, minimized, covered or off-Space window at most
#   WINE_SILVER_HIDDEN_FPS (default 60, 0 = off) Metal drawables a second (silver_hidden_pacing).
# Left out: misc/0008 (wintrust reports winex11.drv/winewayland.drv as signed): Linux drivers only.
#
# Usage: runtime/build-wine.sh prepare|deps|fetch|patch|configure|build|dxmt|bundle|package|all
#   prepare   download the pinned base scripts and patches into $WORK (every other step runs it)
#   fetch     CrossOver source + base patches + the Silver Palace patches above
#   patch     apply this script's own source edits again (tpshell retarget, hidden-window pacing);
#             the Endfield patches go in at fetch (to change them, fetch again). After an edit-only
#             change: patch, build, bundle, package (make rebuilds what changed)
#   the rest  as in the base script (see $WORK/base/runtime/build-runtime.sh)
# The package also carries wine/.silver-wine (rev, ace=builtin, tpshell=optin) for the launcher, and
# wine/share/wine/azur-engine.env with Silver Palace's defaults (write_engine_env below): every Wine
# process sets those variables at startup unless they are already set (the launcher still wins;
# AZUR_NO_ENGINE_DEFAULTS=1 skips the file).
# Env: WORK (default ./wine-work, no spaces), SILVER_REV (package revision, default sp2),
#      AZUR_REV / ENDFIELD_REV with their pinned checksums when moving to another commit.
# Output: $WORK/out/silver-wine-cx<ver>-dxmt<ver>-<rev>.tar.xz (+ .sha256), one folder "wine/"
# with the same layout as the runtime silverctl.sh installs today.
# Builds and releases run on the maintainer's Mac: bump SILVER_REV, push, then
# runtime/release-wine-mac.sh wine-<rev>. To try a build first: silverctl.sh install-runtime --from <tar.xz>.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-$PWD/wine-work}"
SILVER_REV="${SILVER_REV:-sp2}"   # bump when the patch set or base commit changes
export WORK

# Azur Promilia launcher runtime scripts at a fixed commit; each file is checked by sha256.
AZUR_REV="${AZUR_REV:-bb92191be6b8d8ce026029d20174b156efe5969b}"
AZUR_FILES="
runtime/build-runtime.sh|615a52b8b25c8a720fb06a49641971b5061d7554a8dc9f755a76c315c05e4eb4
runtime/patches/apply.py|bf24f2bb148024af895fe18f1a7e54c9523032f9d134603d3160a4fa939d5afa
runtime/patches/dxmt-apply.py|915a4df246dd593670e652b0d0a6bdc42c0d818bc4befcbaafacc82400313b54
runtime/scrub-home.py|e3f79f898d6bbbb12af2035de7bb608e377558d8a335ee23796a02437aeb6b8e
"
ENDFIELD_REV="${ENDFIELD_REV:-f8f7f23b274c2b253b7bb0c93221638b551f4d28}"
SILVER_PATCHES="
stage1-macos/0001-*.patch
stage1-macos/0004-*.patch
stage1-macos/0005-*.patch
stage1-macos/0006-*.patch
stage1-macos/0012-*.patch
stage2-dwproton/em-backports/*.patch
stage2-dwproton/ace-core/*.patch
stage2-dwproton/misc/0011-*.patch
stage2-dwproton/misc/0009-*.patch
stage2-dwproton/misc/0010-*.patch
"
BASE="$WORK/base"
BASE_SH="$BASE/runtime/build-runtime.sh"
PATCHES="$WORK/endfield"

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
case "$WORK" in *" "*) die "WORK must not contain spaces: $WORK";; esac

sha_of() { shasum -a 256 "$1" | cut -d' ' -f1; }

# Replace exactly one line of the base script; stop if the line is not there (the base changed).
edit_base() { # <grep -F pattern> <sed expression>
  [ "$(grep -cF -- "$1" "$BASE_SH")" = 1 ] || die "base script: expected one line with: $1"
  sed -i.bak -e "$2" "$BASE_SH" && rm -f "$BASE_SH.bak"
}

cmd_prepare() {
  # Done again whenever this script changes (its edits of the base script may have changed).
  local stamp; stamp="$BASE/.prepared-$(sha_of "$0" | cut -c1-16)"
  [ -f "$stamp" ] && [ -d "$PATCHES/x64" ] && return 0
  say "Base scripts (azur-promilia-launcher @ $AZUR_REV)"
  rm -rf "$BASE"; mkdir -p "$BASE"
  local line f want
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    f="${line%%|*}"; want="${line#*|}"
    mkdir -p "$BASE/$(dirname "$f")"
    curl -fsSL --retry 5 --retry-all-errors -o "$BASE/$f" \
      "https://raw.githubusercontent.com/SELCORE/azur-promilia-launcher/$AZUR_REV/$f"
    [ "$(sha_of "$BASE/$f")" = "$want" ] || die "$f is not the pinned file (sha256 $(sha_of "$BASE/$f"))"
    echo "$f sha256 ok"
  done <<< "$AZUR_FILES"
  chmod +x "$BASE_SH"

  # Name the package after this launcher and say in SOURCES.txt what was added.
  edit_base 'local name="azur-runtime-cx' 's|local name="azur-runtime-cx|local name="silver-wine-cx|'
  edit_base 'This runtime was built by runtime/build-runtime.sh in https://github.com/SELCORE/azur-promilia-launcher' \
    's|^This runtime was built by runtime/build-runtime.sh in https://github.com/SELCORE/azur-promilia-launcher$|Silver Wine ${PATCH_REV}: built by runtime/build-wine.sh in https://github.com/SELCORE/silver-palace-launcher\
from runtime/build-runtime.sh of https://github.com/SELCORE/azur-promilia-launcher (commit ${SILVER_AZUR_REV}),\
plus these patches of https://github.com/stoicswe/Endfield_FineWine (commit ${SILVER_ENDFIELD_REV}):\
${SILVER_PATCH_LIST}|'
  edit_base 'in runtime/patches/apply.py (revision ${PATCH_REV}' \
    's|in runtime/patches/apply.py (revision \${PATCH_REV}|in runtime/patches/apply.py (azur-promilia-launcher at the commit above|'
  # The standard engine ships no defaults file; this one ships Silver Palace's (write_engine_env).
  edit_base '  rm -f "$f"' \
    's|^  rm -f "\$f"$|  rm -f "$f"; if [ -n "${SILVER_ENGINE_ENV:-}" ]; then mkdir -p "${f%/*}"; cp "$SILVER_ENGINE_ENV" "$f"; fi|'

  say "Endfield_FineWine patches ($ENDFIELD_REV)"
  rm -rf "$PATCHES"; mkdir -p "$PATCHES"
  git -C "$PATCHES" init -q
  git -C "$PATCHES" fetch -q --depth 1 https://github.com/stoicswe/Endfield_FineWine.git "$ENDFIELD_REV"
  git -C "$PATCHES" checkout -q FETCH_HEAD
  [ "$(git -C "$PATCHES" rev-parse HEAD)" = "$ENDFIELD_REV" ] || die "Endfield_FineWine is not the pinned commit"
  mv "$PATCHES/patches/x64" "$PATCHES/x64.tmp"
  find "$PATCHES" -mindepth 1 -maxdepth 1 ! -name x64.tmp -exec rm -rf {} +
  mv "$PATCHES/x64.tmp" "$PATCHES/x64"
  touch "$stamp"
}

silver_patch_list() { # the patch files, in order
  local g p
  for g in $SILVER_PATCHES; do
    for p in "$PATCHES"/x64/$g; do [ -f "$p" ] || die "no patch matches $g"; echo "$p"; done
  done
}

# The Endfield patches go in once, when fetch makes a new tree, and $src/.silver-endfield then says
# which (ENDFIELD_REV and the list); the patch step only checks that record. To change them: fetch.
# A patch is applied only if a dry run shows that all of it fits (patch(1) keeps the hunks that fit).
# "patch -R --dry-run" cannot tell whether a patch is in: em-backports/0001 does not reverse on a
# fully patched tree, because ace-core/0013 rewrites the functions it adds.
cmd_silver_patches() {
  local src="$WORK/wine-src" record p n want
  [ -d "$src" ] || die "run fetch first"
  record="$src/.silver-endfield"
  want="$ENDFIELD_REV $(silver_patch_list | sed "s|^$PATCHES/x64/||" | tr '\n' ' ')"
  # A tree patched before this record existed, on the maintainer's word that it has every patch.
  if [ ! -f "$record" ] && [ "${SILVER_PATCHED_TREE:-}" = 1 ]; then echo "$want" > "$record"; fi
  say "Applying the Silver Palace patches"
  if [ -f "$record" ]; then
    [ "$(cat "$record")" = "$want" ] || die "this tree has other Endfield patches than the ones listed: run fetch"
    echo "already: the Endfield patches at $ENDFIELD_REV"
  else
    while IFS= read -r p; do
      n="${p#"$PATCHES"/x64/}"
      (cd "$src" && patch -p1 --dry-run -s -f < "$p" >/dev/null 2>&1) ||
        die "$n does not fit $src. Run fetch for a new tree, or, if this tree already has every listed patch (an earlier build-wine.sh applied them), run patch once with SILVER_PATCHED_TREE=1"
      (cd "$src" && patch -p1 -s -f < "$p") || die "patch failed: $n"
      echo "applied $n"
    done < <(silver_patch_list)
    echo "$want" > "$record"
  fi
  silver_tpshell_retarget "$src/dlls/kernel32/module.c"
  silver_hidden_pacing "$src/dlls/winemac.drv"
}

# A shown window gets Metal drawables at the display's refresh rate, and that is what holds a game's
# frame limit. A hidden, minimized, fully covered or off-Space window gets them at once, so Silver
# Palace drew ~105 FPS for nobody and used ~0.9 more CPU core (M5 Pro, 60 Hz display, game limit 60
# or 240, VSync on or off). For such a window, WineMetalLayer's nextDrawable (D3DMetal, DXMT and
# MoltenVK all draw into WineMetalView's WineMetalLayer) now waits until 1/WINE_SILVER_HIDDEN_FPS s
# (default 60; 0, or anything but 1 to 1000, turns it off) have passed since the previous call.
# Whether a window is shown comes from checkWineDisplayLink, which already works it out for the
# window's display link on every order in or out, occlusion, Space, screen and minimize change; a
# window counts as not shown until it has run once. The waits use a kevent timer marked critical:
# macOS delays the ordinary timed waits of an app none of whose windows can be seen by tens of ms
# (measured for the DXMT hidden-fps patch in the base's dxmt-apply.py, which stays off here).
# Frames that take no drawable are not paced: DXMT's blit-model swap chain presents nothing while
# minimized (the base's DXMT_HIDDEN_FPS covers that case). Silver Palace runs on D3DMetal.
silver_hidden_pacing() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import re
import sys
d = sys.argv[1]
mark = 'silver-hidden-pacing v1'
src = {}
for name in ('cocoa_window.h', 'cocoa_window.m', 'd3dmetal_objc.m'):
    with open(d + '/' + name, encoding='utf-8') as f:
        src[name] = f.read()
have = [mark in s for s in src.values()]
if all(have):
    print('already silver hidden pacing (v1)')
    sys.exit(0)
if any('silver-hidden-pacing' in s for s in src.values()):
    sys.exit('ERROR: dlls/winemac.drv has another or a partial silver hidden pacing: run fetch for a new tree')

def once(name, pattern, repl):  # repl(indent, line) -> text that replaces the line
    if len(re.findall(pattern, src[name], flags=re.M)) != 1:
        sys.exit('ERROR: dlls/winemac.drv/%s: no single line matches %s' % (name, pattern))
    src[name] = re.sub(pattern, lambda m: repl(m.group(1), m.group(0)), src[name], count=1, flags=re.M)

once('cocoa_window.h', r'^([ \t]*)NSTimeInterval _lastDisplayTime;\n', lambda i, line: line +
     i + 'int silverPresentShown;  /* ' + mark + ': has a display link (see checkWineDisplayLink) */\n')
once('cocoa_window.h', r'^([ \t]*)- \(void\) setRetinaMode:\(BOOL\)mode;\n', lambda i, line: line +
     '\n' + i + '- (int) silverPresentShown;\n')
once('cocoa_window.m', r'^([ \t]*)- \(void\) checkWineDisplayLink\n', lambda i, line:
     i + '/* ' + mark + ': read by WineMetalLayer on the thread that presents. */\n' +
     i + '- (int) silverPresentShown\n' +
     i + '{\n' +
     i + '    return __atomic_load_n(&silverPresentShown, __ATOMIC_ACQUIRE);\n' +
     i + '}\n\n' + line)
once('cocoa_window.m', r'^([ \t]*)if \(displayID == _lastDisplayID\)\n', lambda i, line:
     i + '__atomic_store_n(&silverPresentShown, displayID != 0, __ATOMIC_RELEASE);\n' + line)
once('d3dmetal_objc.m', r'^()#import "d3dmetal_objc.h"\n', lambda i, line: line +
     '#include <errno.h>\n#include <pthread.h>\n#include <stdint.h>\n#include <stdlib.h>\n'
     '#include <sys/event.h>\n#include <time.h>\n#include <unistd.h>\n')
once('d3dmetal_objc.m', r'^()@implementation WineMetalLayer\n', lambda i, line: '''\
/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), %s:
 * a shown window gets drawables at the display's refresh rate, a hidden, minimized, covered or
 * off-Space one at once, and a game then draws as fast as it can for nobody. For such a window
 * nextDrawable waits until 1/WINE_SILVER_HIDDEN_FPS s (default 60; 0, or anything but 1 to 1000,
 * turns it off) have passed since its previous call. */
static uint64_t silver_hidden_interval(void)
{
    static uint64_t cached = UINT64_MAX;
    uint64_t interval = __atomic_load_n(&cached, __ATOMIC_RELAXED);

    if (interval == UINT64_MAX)
    {
        const char *s = getenv("WINE_SILVER_HIDDEN_FPS");
        long fps = s && *s ? strtol(s, NULL, 10) : 60;

        interval = fps > 0 && fps <= 1000 ? 1000000000ull / fps : 0;
        __atomic_store_n(&cached, interval, __ATOMIC_RELAXED);
    }
    return interval;
}

/* macOS delays the ordinary timed waits (nanosleep, mach_wait_until, condition variables) of an app
 * none of whose windows can be seen by tens of milliseconds; a kevent timer marked critical is not
 * delayed. Each thread that waits has its own kqueue (+ 1 in a thread-specific value; -1: none),
 * closed when the thread ends. A signal, or a timer left from a wait that a signal cut short, only
 * ends this wait early: the caller reads the clock again. */
static pthread_key_t silver_kq_key;
static pthread_once_t silver_kq_once = PTHREAD_ONCE_INIT;
static int silver_kq_key_ok;

static void silver_kq_close(void *kq1)
{
    if ((intptr_t)kq1 > 0) close((int)((intptr_t)kq1 - 1));
}

static void silver_kq_key_create(void)
{
    silver_kq_key_ok = !pthread_key_create(&silver_kq_key, silver_kq_close);
}

static void silver_wait(uint64_t ns)
{
    struct kevent64_s ev;
    struct timespec ts;
    intptr_t kq1 = -1;
    int kq, n;

    pthread_once(&silver_kq_once, silver_kq_key_create);
    if (silver_kq_key_ok && !(kq1 = (intptr_t)pthread_getspecific(silver_kq_key)))
    {
        kq1 = (kq = kqueue()) >= 0 ? kq + 1 : -1;
        if (pthread_setspecific(silver_kq_key, (void *)kq1))
        {
            silver_kq_close((void *)kq1);
            kq1 = -1;
        }
    }
    if (kq1 > 0)
    {
        EV_SET64(&ev, 1, EVFILT_TIMER, EV_ADD | EV_ONESHOT, NOTE_CRITICAL | NOTE_NSECONDS, (int64_t)ns, 0, 0, 0);
        n = kevent64((int)(kq1 - 1), &ev, 1, &ev, 1, 0, NULL);
        if ((n == 1 && !(ev.flags & EV_ERROR)) || (n < 0 && errno == EINTR)) return;
    }
    ts.tv_sec = ns / 1000000000;
    ts.tv_nsec = ns %% 1000000000;
    nanosleep(&ts, NULL);
}

static void silver_pace_hidden(CAMetalLayer *layer, uint64_t *last)
{
    uint64_t interval = silver_hidden_interval(), prev, now, due;
    id delegate;
    NSWindow *window;

    if (!interval) return;
    prev = __atomic_load_n(last, __ATOMIC_RELAXED);
    now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    due = prev + interval;
    if (prev && now < due)
    {
        delegate = layer.delegate;
        window = [delegate isKindOfClass:[NSView class]] ? [(NSView *)delegate window] : nil;
        if ([window isKindOfClass:[WineWindow class]] && ![(WineWindow *)window silverPresentShown])
        {
            while (now < due)
            {
                silver_wait(due - now);
                now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            }
            /* a frame that waited counts from when it was due, so overshoot does not lower the rate */
            if (now - due < interval) now = due;
        }
    }
    __atomic_store_n(last, now, __ATOMIC_RELAXED);
}

@implementation WineMetalLayer
{
    uint64_t silverLastNext;  /* when the previous frame went on, for silver_pace_hidden */
}
''' % mark)
once('d3dmetal_objc.m', r'^([ \t]*)- \(id<CAMetalDrawable>\) nextDrawable\n\1\{\n', lambda i, line:
     line + i + '    silver_pace_hidden(self, &silverLastNext);\n\n')

for name, s in src.items():
    with open(d + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied silver hidden pacing (v1)')
PY
}

# misc/0010 turns the tpshell workaround on for Endfield.exe only. Here it is for Silver Palace's
# client executables instead, and only when the environment has WINE_SILVER_TPSHELL=1.
# A tree retargeted by sp1 (on unless WINE_SILVER_TPSHELL=0) is upgraded in place.
silver_tpshell_retarget() { # <dlls/kernel32/module.c>
  python3 -I - "$1" <<'PY'
import re
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
if 'silver-tpshell v2' in s:
    print('already silver tpshell retarget (v2)')
    sys.exit(0)
helper = (
    '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher) silver-tpshell v2: the tpshell\n'
    ' * workaround below is for its client executables, which ship Tencent ACE. It is off unless the\n'
    ' * environment has WINE_SILVER_TPSHELL=1. */\n'
    'static BOOL silver_tpshell_wanted( const WCHAR *name )\n'
    '{\n'
    '    WCHAR value[2];\n'
    '\n'
    '    if (wcsicmp( name, L"SilverPalaceClient-Win64-Shipping.exe" ) && wcsicmp( name, L"SilverPalaceClient.exe" ))\n'
    '        return FALSE;\n'
    "    return GetEnvironmentVariableW( L\"WINE_SILVER_TPSHELL\", value, 2 ) == 1 && value[0] == '1';\n"
    '}\n')
if 'silver_tpshell_wanted' in s:   # the sp1 helper: replace it
    new, n = re.subn(r'/\* Silver Palace \(runtime/build-wine\.sh in silver-palace-launcher\): the tpshell.*?\n}\n',
                     lambda m: helper, s, count=1, flags=re.S)
    if n != 1:
        sys.exit('ERROR: dlls/kernel32/module.c: the sp1 tpshell helper is not where expected')
    open(path, 'w', encoding='utf-8').write(new)
    print('updated silver tpshell retarget (sp1 -> v2)')
    sys.exit(0)
gate = '        ret = (!wcsicmp(name, L"Endfield.exe"));\n'
anchor = 'static BOOL needs_int3_hack(void)\n'
if s.count(gate) != 1 or s.count(anchor) != 1:
    sys.exit('ERROR: dlls/kernel32/module.c: the tpshell gate of misc/0010 is not where expected')
s = s.replace(gate, '        ret = silver_tpshell_wanted( name );\n').replace(anchor, helper + '\n' + anchor)
open(path, 'w', encoding='utf-8').write(s)
print('applied silver tpshell retarget (v2)')
PY
}

# wine/.silver-wine: what the launcher reads to know what this runtime has.
write_marker() {
  local dist="$WORK/dist/wine" cx="${CX_VER:-26.3.0}" dx="${DXMT_VER:-v0.80}"
  [ -x "$dist/bin/wine" ] || die "run build and bundle first"
  printf '%s\n' "name=silver-wine-cx$cx-dxmt${dx#v}-$SILVER_REV" "rev=$SILVER_REV" "ace=builtin" \
    "tpshell=optin" "azur=$AZUR_REV" "endfield=$ENDFIELD_REV" > "$dist/.silver-wine"
}

# Silver Palace's engine defaults (base apply.py 12). Only what is justified stays in. The sp1
# title-screen benchmark (M5 Pro, 60 s runs, game window in front) showed no gain from the two
# experimental switches that the base's own notes mark "no measured gain": WINE_AZUR_QPC_USER
# (CPU 213-220% with, 215-216% without) and WINE_AZUR_VPROT_FAST. They stay off (unset) for stability.
# The controller cap stays: it does nothing without a controller.
write_engine_env() {
  cat > "$WORK/silver-engine.env" <<'ENV'
# Silver Wine: defaults for Silver Palace (runtime/build-wine.sh in silver-palace-launcher).
# Every Wine process sets these at startup unless the variable is already set, so the launcher and
# the user still win. AZUR_NO_ENGINE_DEFAULTS=1 skips this file.
# Controllers: pass on at most 120 input reports a second per device. A DualSense sends 250 even
# when nobody touches it, and every report is a round trip through winedevice and wineserver.
WINE_AZUR_HID_MAX_HZ=120
ENV
}

base() { # run a step of the base script with this build's names
  SILVER_ENGINE_ENV="$WORK/silver-engine.env" \
  SILVER_AZUR_REV="$AZUR_REV" SILVER_ENDFIELD_REV="$ENDFIELD_REV" \
  SILVER_PATCH_LIST="$(silver_patch_list | sed "s|^$PATCHES/x64/|       |"
    echo "       misc/0010 retargeted to SilverPalaceClient(-Win64-Shipping).exe, on only with WINE_SILVER_TPSHELL=1"
    echo "       winemac.drv: hidden windows get at most WINE_SILVER_HIDDEN_FPS (default 60) drawables a second")" \
  PATCH_REV="$SILVER_REV" VARIANT="" "$BASE_SH" "$@"
}

step() {
  case "$1" in
    prepare) cmd_prepare ;;
    fetch) cmd_prepare; base fetch; cmd_silver_patches ;;
    patch) cmd_prepare; cmd_silver_patches ;;
    package) cmd_prepare; write_marker; write_engine_env; base package ;;
    deps|configure|build|dxmt|bundle) cmd_prepare; base "$1" ;;
    *) sed -n '2,/^set -euo/p' "$0" | sed '$d'; exit 1 ;;
  esac
}

case "${1:-}" in
  all) for s in prepare deps fetch configure build dxmt bundle package; do step "$s"; done ;;
  *) step "${1:-}" ;;
esac
