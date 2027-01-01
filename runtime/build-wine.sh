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
#   The first frame after that waits for a gap of WINE_SILVER_RETURN_GAP ms (default 150, 0 = off), so
#   AMD's frame generation does not go on at the hidden speed for 10-18 s (silver_return_gap).
#   winemac.drv's Retina mode takes the display mode Wine started in and the same mode at another
#   refresh rate (60 Hz <-> 120 Hz) for one, so the desktop keeps its size (silver_retina_refresh).
#   The hidden official launcher has no Dock icon unless one of its windows is on screen
#   (silver_launcher_dock; WINE_SILVER_LAUNCHER_DOCK=1 turns it off).
#   While a full-screen game window is in front, the Dock and the menu bar are hidden, so the
#   pointer at the bottom edge no longer brings the Dock up and the Mac cursor back over the game
#   (silver_fullscreen_dock; WINE_SILVER_FULLSCREEN_DOCK=1 turns it off).
#   In a full-screen game the pointer stays a couple of points inside the screen's edges, so hot
#   corners and the Dock no longer react at the corners and edges (silver_fullscreen_corners;
#   WINE_SILVER_EDGE_INSET sets the points, 0 turns it off).
#   The game's window can go into a full-screen Space of its own: green button, Window > Enter Full
#   Screen or Ctrl+Cmd+F, windowed or full screen (silver_native_fullscreen, beta;
#   WINE_SILVER_NATIVE_FULLSCREEN=0 turns it off).
#   In a full-screen game the Mac cursor the game hid stays hidden over another app's overlay and
#   is hidden again if macOS shows it (silver_cursor_hold; WINE_SILVER_CURSOR_HOLD=0 turns it off).
#   ntdll makes the official launcher's thread that spins in a busy loop around the clock sleep
#   between its reads once the launcher has started the game, so it no longer keeps a CPU core busy
#   while the game loads (silver_tzpoll; WINE_SILVER_TZPOLL=0 turns it off).
#   ntdll: a thread that spins on SwitchToThread/Sleep(0) for half a millisecond (Unreal's render thread
#   waiting for its RHI thread) sleeps 50 us per yield from then on instead of burning a core
#   (silver_yield; WINE_SILVER_YIELD_SLEEP_US=0 turns it off).
#   DXMT's Direct3D 11 has a timestamp query's value ready as soon as an event issued after it is
#   finished; without that the game stops at start on DXMT (silver_dxmt_timestamp, in the dxmt step).
#   DXMT's DXGI reports one graphics memory value on a Mac with unified memory (a share of the RAM)
#   as the adapter's video memory and the local budget, and no non-local budget (silver_dxmt_vram).
#   DXMT's Direct3D 11: a game thread that polls one not-ready query in a tight loop (Unreal's way to wait
#   for the GPU) waits on DXMT's Metal shared event instead of burning a core (silver_dxmt_getdata;
#   WINE_SILVER_DXMT_POLL_WAIT_MS=0 turns it off).
#   DXMT's winemetal holds every Metal command encoder until endEncoding: a force quit ends DXMT's encode
#   thread from outside, macOS then frees the thread's autoreleased objects, and an encoder still open
#   made Metal stop the process with a crash report (silver_dxmt_encoder_hold, since sp16).
# Controllers: Wine is built with SDL2 (the base builds it without), and libSDL2 is bundled in lib/ next to
#   FreeType and GnuTLS (silver_sdl in prepare). Silver Palace reads controllers only through XInput, and
#   without SDL winebus hands XInput only the pads it knows as Xbox pads by their USB ids: a DualSense
#   showed up as a plain HID device and the game saw no controller. SDL's game controller mapping makes
#   a DualSense, DualShock 4, Switch Pro or other known pad an XInput pad; winebus no longer insists on
#   raw HID for the two Sony pads while SDL runs (silver_pad_sdl).
#   The sticks get a small dead zone, so small stick moves do not make the game switch its prompts
#   between controller and keyboard (silver_pad_deadzone, since sp11).
#   A controller connected after the game started is found too: xinput tells the game's windows again once
#   it has opened the pad (silver_pad_notify, issue #21; WINE_SILVER_PAD_NOTIFY=0 turns it off).
#   A controller's rumble is sent from a thread of its own. The game used to wait for it on its main thread, so
#   a controller that never answered stopped the whole game (silver_pad_rumble; WINE_SILVER_PAD_RUMBLE=0 turns it off).
#   After two or more controllers left at the same time, the next one to connect works again; winebus had
#   damaged its device list (silver_bus_unlink).
#   A controller that goes away gives up its own slot; with four connected Wine reached past its list, and
#   the program saw no change to any controller after that (silver_pad_slot). The same happened when a
#   program called XInputEnable just as a controller went away (silver_pad_wait, silver_pad_nowait).
#   A controller that comes back at once gets new device names (silver_bus_name, silver_xinput_name,
#   silver_hid_name). One that goes away while it is still being set up no longer leaves an entry behind that
#   can stop the device thread (silver_pnp_stale), and a read that is cancelled just as it ends no longer stops the
#   driver host (silver_irp_cancel). Nor does a program that uses a controller at the moment it goes away
#   (silver_hid_remove).
# - kernelbase: GetVolumeInformationW takes the folder where a Mac disk is mounted (Z:\Volumes\<disk>\),
#   which GetVolumePathNameW gives as the volume root of every path on that disk. Wine refused it
#   (ERROR_DIR_NOT_ROOT), so Qt's QStorageInfo saw no volume and the official installer showed
#   "Storage available: -1B" for a folder on an external disk (silver_volume_root, since sp12).
# - winecoreaudio: shared-mode playback keeps at least 60 ms in its buffer (Wine gave 30 ms), and when the game's
#   audio thread is late anyway, float sound fades out and back in instead of a click; gaps go to the log
#   (silver_audio_cushion; WINE_SILVER_AUDIO_MIN_MS, 0 = Wine's size; WINE_SILVER_AUDIO_LOG=0).
# - winecoreaudio: a program can still ask for its sound's latency after the headphones it started on are gone
#   (silver_audio_device).
# - ntdll: a new process starts with posix_spawn, not a double fork() that froze the game for 30-230 ms each time
#   it started a helper (its sound skipped a cycle; silver_spawn, WINE_SILVER_SPAWN=0 turns it off).
# - ntdll: a program that quits while a thread that is already gone held a lock ends instead of staying behind
#   without a window (silver_exit_waits).
# - win32u: a program no longer freezes when one thread removes a window class while another one opens a window
#   (silver_class_lock), or when one opens its first window while another one is loading a DLL that registers a
#   window class (silver_first_class).
# - wineserver: reading the window list at the moment the first window in it closes no longer sends the wineserver round in
#   circles, which froze every program (silver_window_walk).
# - gdi32: two threads that write text in the same new font at the same moment no longer freeze or crash
#   (silver_text_cache).
# - win32u, user32: memory that was never given back: a full picture of an embedded browser window for every new size it
#   got, two or four bitmaps for every window shown (silver_window_leaks), and the text for every look at the clipboard
#   (silver_clipboard_leak).
# - msctf: Korean, Japanese and Chinese letters show up in the game's chat while they are typed, not only after Space
#   (silver_active_keyboard). imm32: a letter that was half typed when the chat closed, or that walking around in Korean
#   mode left behind, no longer starts the next chat (silver_ime_leftover).
# - winhttp: an answer that comes in pieces, the first one a single byte, no longer arrives empty (silver_http_chunk).
# - ntdll: throwing away a timer queue while two or more of its timers are at work no longer loops for ever
#   (silver_timer_queue).
# - ntdll: cancelling thread pool work before it starts no longer costs a thread for good. After many cancels every small
#   job started a new thread, up to 500 of them (silver_pool_busy).
# - wineboot: the full name of the Mac is asked for once and for half a second at most, not at every start for
#   up to 5 s (silver_boot_name).
# - rpcrt4: two threads that talk to the service manager (or another Windows service) for the first time at the same
#   moment no longer get "invalid handle" for handles that are fine (silver_rpc_group).
# - rpcrt4: every look at the service manager kept its connection description for good, and the count of who uses a
#   connection went wrong when two threads copied one at the same moment (silver_rpc_binding).
# - sechost: that leak also kept the connection itself, which was good for the speed. One is kept on purpose now
#   (silver_service_link).
# - wbemprox: every question for Win32_ComputerSystem kept two strings (silver_wmi_leak).
# - ws2_32, wineserver: a send, receive or accept that waits while its socket is closed ends with the errors Windows gives
#   (silver_socket_close).
# - ntdll: a Wine folder that was moved or renamed starts again. Links to its old place stayed in the temporary folder of
#   macOS (silver_moved_wine).
# - ntdll: every TransmitFile kept its 64 KB buffer (silver_transmit_leak).
# - wineserver: a registry file that is empty or cut short, because the Mac went down right after it was written, no longer
#   ends the prefix or every later change of the settings. The one before it is kept as *.reg.bak (silver_reg_backup).
# - wineserver: waitable timers, WM_TIMER and sleeps that an APC may end wake on time on macOS, not up to 2 ms late
#   (silver_server_timers). So do condition variables, WaitOnAddress, thread pool timers and timeSetEvent (silver_alert_waits).
# - wineserver: a TCP socket whose connection was refused can try again. macOS says "already connected" to every later try
#   (silver_connect_again), and a program that already waits for the answer in select or WSAPoll gets the refusal
#   (silver_late_refusal).
# - ntdll, win32u: when the system clock is changed, thread pool timers and waits (silver_pool_clock) and waits for messages
#   (silver_message_wait) take as long as they should.
# - ntdll: a folder that could not be read any more, a deleted one for example, crashed the call that lists it and hung all later
#   ones of the program (silver_dir_lock).
# - ntdll, kernelbase: a program reads the memory it really uses and how far the swap of macOS can grow, not its address space and the swap
#   files of the moment (silver_memory_numbers).
# - ntdll, kernelbase: a program file with broken headers no longer freezes the program that asks for its version, stays in
#   use until it ends or costs it 2 GB of memory (silver_broken_file).
# - secur32: credentials with an own certificate were never freed whole, the key stayed (silver_tls_key_leak).
# - ntdll, kernelbase: a program's own handler for a full stack gets the room Windows promises, not what is left of one
#   page. A thread without any room left ends the program instead of vanishing with its locks (silver_stack_guard).
# - ntdll, kernelbase: LockFileEx on a file opened for overlapped use said "pending" when somebody else had the lock and
#   then forgot it: the program went on as if it had the lock (silver_file_lock).
# - dsound: opening DirectSound while another thread closes it no longer hands out the device that is just being thrown
#   away (silver_dsound_release).
# - xaudio2: a program that opens its sound at a moment without an output device (headphones going away, none at all)
#   gets an error, as on Windows, and no crash (silver_sound_missing).
# - msvcp140, concrt140, msvcr100 to 120: a C++ error that one thread keeps and another throws again (std::exception_ptr,
#   std::future, parallel tasks) was destroyed twice, which breaks the memory of the program (silver_error_twice).
# - winmm: the first sound call from two threads at once found half a device list or crashed, and a program that let go of
#   winmm crashed when the output device changed later (silver_sound_start).
# - dinput: a controller keeps its identity when it is unplugged and comes back, or at the next start. Programs that remember
#   their button settings by it lost them, or saw a second controller (silver_joystick_id).
# - services: a service that is slow to start (the first start of anything under Rosetta) no longer makes every other
#   service fail to start in that time, RpcSs for COM among them (silver_service_wait).
# - wineboot, services: "wineboot -i" (how a new prefix is made) started a second service manager beside the running one.
#   It started every service again and waited for explorer, which waited for it (silver_one_services).
# - ntoskrnl, wineserver: stopping a driver while it is still used no longer ends every driver of the program
#   (silver_driver_unload), nor does a timer that a driver sets again while it fires stop them for good
#   (silver_driver_timer), and two drivers that watch opened processes no longer keep each other busy without end
#   (silver_driver_echo).
# Left out: misc/0008 (wintrust reports winex11.drv/winewayland.drv as signed): Linux drivers only.
#
# Usage: runtime/build-wine.sh prepare|deps|fetch|patch|configure|build|dxmt|bundle|package|all|package-lite
#   prepare   download the pinned base scripts and patches into $WORK (every other step runs it)
#   fetch     CrossOver source + base patches + the Silver Palace patches above; a new tree needs
#             configure again before build (make would remake config.h without the base's Vulkan lines)
#   patch     apply this script's own source edits again (SILVER_EDITS below); the Endfield
#             patches go in at fetch (to change them, fetch again). After an edit-only
#             change: patch, build, bundle, package (make rebuilds what changed)
#   package-lite  after package: Silver Wine lite from the packed archive, 57 MB instead of 295 MB
#             (no debug information, headers or build tools; see cmd_package_lite). Not part of all,
#             and the only step that needs neither the base scripts nor the network.
#   dxmt      as in the base script, plus this script's DXMT edits (SILVER_DXMT_EDITS). After a
#             change of those: dxmt, bundle, package
#   the rest  as in the base script (see $WORK/base/runtime/build-runtime.sh)
# The package also carries wine/.silver-wine (rev, ace=builtin, tpshell=optin) for the launcher, and
# wine/share/wine/azur-engine.env with Silver Palace's defaults (write_engine_env below): every Wine
# process sets those variables at startup unless they are already set (the launcher still wins;
# AZUR_NO_ENGINE_DEFAULTS=1 skips the file).
# Env: WORK (default ./wine-work, no spaces), SILVER_REV (package revision, default sp7),
#      AZUR_REV / ENDFIELD_REV with their pinned checksums when moving to another commit.
# Output: $WORK/out/silver-wine-cx<ver>-dxmt<ver>-<rev>.tar.xz (+ .sha256), one folder "wine/"
# with the same layout as the runtime silverctl.sh installs today.
# Builds and releases run on the maintainer's Mac: bump SILVER_REV, push, then
# runtime/release-wine-mac.sh wine-<rev>. To try a build first: silverctl.sh install-runtime --from <tar.xz>.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-$PWD/wine-work}"
SILVER_REV="${SILVER_REV:-sp17}"   # bump when the patch set or base commit changes
export WORK
# DXMT: the base script builds v0.80 unless DXMT_VER says otherwise and has no checksum for a later one.
# v0.81 also has another archive name and needs dxmt-v0.81/dxmt-apply-v081.py on the base's patches (cmd_prepare).
case "${DXMT_VER:-v0.80}" in
  v0.81)
    export DXMT_VER
    export DXMT_SHA256="${DXMT_SHA256:-476e59eccd974c3dc74510ea8a9d8d923684414ff1a67c3c76d919cc05eccbe3}"
    export DXMT_COMMIT="${DXMT_COMMIT:-ca4f7fb1865e8b5bf4e09026ed1763898b2e6709}" ;;
esac

# Azur Promilia launcher runtime scripts at a fixed commit; each file is checked by sha256.
AZUR_REV="${AZUR_REV:-bb92191be6b8d8ce026029d20174b156efe5969b}"
AZUR_FILES="
runtime/build-runtime.sh|615a52b8b25c8a720fb06a49641971b5061d7554a8dc9f755a76c315c05e4eb4
runtime/patches/apply.py|bf24f2bb148024af895fe18f1a7e54c9523032f9d134603d3160a4fa939d5afa
runtime/patches/dxmt-apply.py|915a4df246dd593670e652b0d0a6bdc42c0d818bc4befcbaafacc82400313b54
runtime/scrub-home.py|e3f79f898d6bbbb12af2035de7bb608e377558d8a335ee23796a02437aeb6b8e
LICENSE|027aa341815a0568e48853644ac3c2c4fcd15da22f77519f19aafc650fe36180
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
# Timed waits wake on time. macOS lets a timed wait of a normal thread end late by a quarter of its
# length, up to 2 ms (timer coalescing; thread priority and latency QoS tiers do not change it), so
# Sleep(1) took 1.26-1.5 ms and WaitForSingleObject(h, 8 or 16) 1-2 ms more than asked (p5.exe sleep
# and prio, t5.exe table, round 5). A wait of up to 40 ms now asks the kernel for that much less (a
# fifth less, or 2 ms less from 10 ms on), looks at the clock when it wakes and waits again for what
# is left; Sleep asks for two thirds and sleeps the rest. Late by 10-50 us now; 64 threads looping on
# 8/16 ms waits use 3% of a core more. A relative timeout now counts on the monotonic clock, as on
# Windows, so a wait never ends before its deadline (0 early in 192000 waits).
silver_timed_waits() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-timed-waits v4'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(name, pairs):
    p = d + '/' + name
    s = open(p, encoding='utf-8').read()
    if mark in s:
        print('already ' + mark + ' in ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: dlls/ntdll/unix/%s: %r is not where silver_timed_waits expects it' % (name, old.strip().splitlines()[0]))
        s = s.replace(old, new)
    open(p, 'w', encoding='utf-8').write(s)
    print('applied ' + mark + ' in ' + name)

slice_fn = '''
/* macOS ends a ulock wait late by a quarter of its length, 2 ms at most (timer coalescing). For a wait
 * of up to 40 ms ask for that much less, so it ends about on time; the caller waits again for what is
 * left, if anything, and asks for the last 0.3 ms as it is.  ''' + tag + ''' */
static inline ULONGLONG silver_wait_slice( ULONGLONG ns )
{
    if (ns <= 300000 || ns > 40000000) return ns;
    return ns >= 10000000 ? ns - 2000000 : ns / 5 * 4;
}
'''
edit('msync.c', [
    ('''static LONGLONG update_timeout( ULONGLONG end )
{
    LARGE_INTEGER now;
    LONGLONG timeleft;

    NtQuerySystemTime( &now );
    timeleft = end - now.QuadPart;''', slice_fn + '''
/* a relative timeout counts on the monotonic clock, as on Windows (the system clock can be slewed),
 * marked by the top bit of the deadline  ''' + tag + ''' */
#define SILVER_MONO_DEADLINE 0x8000000000000000ull

static LONGLONG update_timeout( ULONGLONG end )
{
    LARGE_INTEGER now;
    LONGLONG timeleft;

    if (end & SILVER_MONO_DEADLINE)
    {
        NtQueryPerformanceCounter( &now, NULL );
        timeleft = (LONGLONG)(end & ~SILVER_MONO_DEADLINE) - now.QuadPart;
        if (timeleft < 0) timeleft = 0;
        return timeleft;
    }
    NtQuerySystemTime( &now );
    timeleft = end - now.QuadPart;'''),
    ('''    if (timeout->QuadPart >= 0) *end = timeout->QuadPart;
    else
    {
        NtQuerySystemTime( &now );
        *end = (ULONGLONG)now.QuadPart - timeout->QuadPart;
    }''', '''    if (timeout->QuadPart >= 0) *end = timeout->QuadPart;
    else
    {
        NtQueryPerformanceCounter( &now, NULL );
        *end = ((ULONGLONG)now.QuadPart - timeout->QuadPart) | SILVER_MONO_DEADLINE;
    }'''),
    ('''        MSYNC_COUNT( MSYNC_DIRECT_WAIT );
        ret = ulock_wait( UL_COMPARE_AND_WAIT_SHARED | ULF_NO_ERRNO, obj_shm, val, ns_timeleft );
        if (ret == -EINTR || ret == -EFAULT) continue;
''', '''        MSYNC_COUNT( MSYNC_DIRECT_WAIT );
        ret = ulock_wait( UL_COMPARE_AND_WAIT_SHARED | ULF_NO_ERRNO, obj_shm, val, silver_wait_slice( ns_timeleft ) );
        if (ret == -EINTR || ret == -EFAULT) continue;
        if (ret == -ETIMEDOUT && end && update_timeout( *end )) continue;  /* woke before the deadline: look again */
'''),
    ('''        MSYNC_COUNT( MSYNC_MULTI_WAIT );
        ret = ulock_wait( UL_COMPARE_AND_WAIT_SHARED | ULF_NO_ERRNO, addr, 1, ns_timeleft );
        if (ret == -EINTR || ret == -EFAULT) continue;
''', '''        MSYNC_COUNT( MSYNC_MULTI_WAIT );
        ret = ulock_wait( UL_COMPARE_AND_WAIT_SHARED | ULF_NO_ERRNO, addr, 1, silver_wait_slice( ns_timeleft ) );
        if (ret == -EINTR || ret == -EFAULT) continue;
        if (ret == -ETIMEDOUT && end && update_timeout( *end )) continue;  /* woke before the deadline: look again */
'''),
])
edit('sync.c', [
    ('''            struct timeval tv;
            NtQueryPerformanceCounter( &now, NULL );
            diff = (when - now.QuadPart + 9) / 10;
            if (diff <= 0) break;
            tv.tv_sec = diff / 1000000;
            tv.tv_usec = diff % 1000000;
            if (select( 0, NULL, NULL, NULL, &tv ) != -1) break;
''', '''            struct timeval tv;
            BOOL half;
            NtQueryPerformanceCounter( &now, NULL );
            diff = (when - now.QuadPart + 9) / 10;
            if (diff <= 0) break;
            /* macOS ends the sleep late by up to half of it: ask for two thirds, then sleep the rest  ''' + tag + ''' */
            if ((half = diff > 300 && diff <= 40000)) diff = diff / 3 * 2;
            tv.tv_sec = diff / 1000000;
            tv.tv_usec = diff % 1000000;
            if (select( 0, NULL, NULL, NULL, &tv ) != -1 && !half) break;
'''),
])
PY
}
# The low fragmentation heap (LFH) takes blocks up to 4 KiB once a size class is busy (about 17 live
# blocks or 4096 allocations, as Windows turns a class on). Wine turned on classes above 1 KiB only
# when more than 4 MiB of them were live at once, so 1-4 KiB blocks went through the heap lock: with
# 4 threads calling HeapAlloc/HeapFree on them the process made 1/12 of the calls one thread made
# alone. Now 3x faster on 1 thread and 110-150x on 4-8 (p5.exe heap, round 5). Windows goes up to
# 16 KiB, but here that kept 100 MB more memory in an 8-thread churn test, 4 KiB 22 MB more.
silver_heap_lfh() { # <dlls/ntdll>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-heap-lfh v1'
p = d + '/heap.c'
s = open(p, encoding='utf-8').read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */'
old = '''    else if (bin - heap->bins < 0x30 && alloc - freed > 0x10) enable = TRUE;
    else if (alloc - freed > 0x400000 / block_size) enable = TRUE;
'''
new = '''    else if (bin - heap->bins < 0x30 && alloc - freed > 0x10) enable = TRUE;
    /* up to 4 KiB: 17 live blocks or 4096 allocations */
    else if (block_size <= 0x1000 && (alloc > 0x1000 || alloc - freed > 0x10)) enable = TRUE;  ''' + tag + '''
    else if (alloc - freed > 0x400000 / block_size) enable = TRUE;
'''
if s.count(old) != 1:
    sys.exit('ERROR: dlls/ntdll/heap.c: bin_try_enable is not as silver_heap_lfh expects it')
s = s.replace(old, new)
open(p, 'w', encoding='utf-8').write(s)
print('applied ' + mark)
PY
}
# TerminateThread on a thread waiting in WaitOnAddress, an SRW lock or a condition variable (all go
# through RtlWaitOnAddress) left its wait entry, which lived on that thread's stack, linked in the
# shared wait queue. Since silver_dead_stacks gives a killed thread's stack back, the next wait or
# wake on that queue read freed memory (k5.exe, round 5: crash in 3 of 3 runs on both archs; the
# same on arm64). Wait entries now come from pages that are never given back and are reused through
# each queue's own free list, so an entry a killed thread leaves behind stays readable.
# A thread killed in the few instructions while it held a queue's spin lock also took the lock with
# it, and every later wait or wake on that queue spun for ever (k5.exe wake: 3 of 3 runs hung at 200%
# CPU on sp16-beta3 and upstream code alike). A thread now marks a byte in its TEB while it may hold
# one (ReservedForCodeCoverage, unused by Wine); the kill signal finding it set only marks a second
# byte and returns, and the thread ends itself (NtTerminateThread) as soon as it has let go.
# A kill that finds the thread suspended (SuspendThread, then TerminateThread) ends it in
# wait_select_reply instead, where the same check is made now (k6.exe s: 3 of 3 runs hung on both
# archs with only the signal handler checked).
silver_futex_kill() { # <dlls/ntdll>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-futex-kill v2'
names = ('sync.c', 'unix/signal_x86_64.c', 'unix/server.c')
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in names}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntdll has only part of ' + mark + ': run fetch for a new tree')
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/ntdll/%s: %r is not where silver_futex_kill expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('sync.c', '''struct futex_entry
{
    struct list entry;
    const void *addr;
    DWORD tid;
};
''', '''struct futex_entry
{
    struct list entry;
    const void *addr;
    DWORD tid;
    struct futex_entry *next_free;  /* ''' + tag + ''' */
};
''')
edit('sync.c', '''struct DECLSPEC_CACHEALIGN futex_queue
{
    struct list queue;
    LONG state;
};
''', '''struct DECLSPEC_CACHEALIGN futex_queue
{
    struct list queue;
    LONG state;
    struct futex_entry *free;  /* entries to reuse, under the queue lock */
};

/* ''' + tag + ''':
 * A wait entry must outlive a thread killed while it waits: TerminateThread leaves the entry
 * linked and the thread's stack is given back. Entries come from pages that are never freed.
 * While a thread may hold a queue lock, byte 0 of TEB->ReservedForCodeCoverage is set; the
 * kill signal (unix quit_handler) then only sets byte 1, and the thread ends after unlocking. */
static inline volatile BYTE *silver_futex_flags(void)
{
    return (volatile BYTE *)&NtCurrentTeb()->ReservedForCodeCoverage;
}

static inline BOOL silver_futex_doomed(void)
{
    return silver_futex_flags()[1] != 0;
}

static void silver_futex_doom_check(void)
{
    if (silver_futex_doomed()) NtTerminateThread( NtCurrentThread(), 0 );
}

#define SILVER_FUTEX_CHUNK 0x10000

struct silver_futex_chunk
{
    LONG used;
    struct futex_entry entries[1];
};

static struct silver_futex_chunk *silver_futex_chunk;

static struct futex_entry *silver_futex_new_entry(void)
{
    const LONG count = (SILVER_FUTEX_CHUNK - offsetof(struct silver_futex_chunk, entries)) / sizeof(struct futex_entry);

    for (;;)
    {
        struct silver_futex_chunk *chunk = ReadPointerAcquire( (void **)&silver_futex_chunk ), *new = NULL;
        SIZE_T size = SILVER_FUTEX_CHUNK;
        LONG i;

        if (chunk && (i = InterlockedIncrement( &chunk->used ) - 1) < count) return &chunk->entries[i];
        if (NtAllocateVirtualMemory( NtCurrentProcess(), (void **)&new, 0, &size, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE ))
            return NULL;
        if (InterlockedCompareExchangePointer( (void **)&silver_futex_chunk, new, chunk ) != chunk)
        {
            size = 0;
            NtFreeVirtualMemory( NtCurrentProcess(), (void **)&new, &size, MEM_RELEASE );
        }
    }
}
''')
edit('sync.c', '''    /* Pair with the barrier before the waiter's locked comparison: the wake
     * must read the queue state after the caller's store to the address. */
    if (wake) MemoryBarrier();

    for (;;)
    {
        state = ReadNoFence( &queue->state );
        /* A locked queue may be empty but have a waiter about to publish. */
        if (wake && !state) return FALSE;
        if (!(state & FUTEX_QUEUE_LOCKED) &&
            InterlockedCompareExchange( &queue->state, state | FUTEX_QUEUE_LOCKED, state ) == state)
            return TRUE;
        YieldProcessor();
    }
}

static void unlock_futex_queue( struct futex_queue *queue )
{
    WriteRelease( &queue->state, queue->queue.next && !list_empty( &queue->queue ) ? FUTEX_QUEUE_NONEMPTY : 0 );
}
''', '''    /* Pair with the barrier before the waiter's locked comparison: the wake
     * must read the queue state after the caller's store to the address. */
    if (wake) MemoryBarrier();

    silver_futex_flags()[0] = 1;  /* may hold the lock from here: a kill waits for the unlock */
    __asm__ __volatile__( "" ::: "memory" );
    for (;;)
    {
        state = ReadNoFence( &queue->state );
        /* A locked queue may be empty but have a waiter about to publish. */
        if (wake && !state) break;
        if (!(state & FUTEX_QUEUE_LOCKED) &&
            InterlockedCompareExchange( &queue->state, state | FUTEX_QUEUE_LOCKED, state ) == state)
            return TRUE;
        YieldProcessor();
    }
    __asm__ __volatile__( "" ::: "memory" );
    silver_futex_flags()[0] = 0;
    silver_futex_doom_check();
    return FALSE;
}

static void unlock_futex_queue( struct futex_queue *queue )
{
    WriteRelease( &queue->state, queue->queue.next && !list_empty( &queue->queue ) ? FUTEX_QUEUE_NONEMPTY : 0 );
    __asm__ __volatile__( "" ::: "memory" );
    silver_futex_flags()[0] = 0;
}
''')
edit('sync.c', '''    struct futex_queue *queue;
    struct futex_entry entry;
    NTSTATUS ret;

    TRACE("addr %p cmp %p size %#Ix timeout %s\\n", addr, cmp, size, debugstr_timeout( timeout ));

    if (size != 1 && size != 2 && size != 4 && size != 8)
        return STATUS_INVALID_PARAMETER;
    if (!compare_addr( addr, cmp, size )) return STATUS_SUCCESS;

    queue = get_futex_queue( addr );
    entry.addr = addr;
    entry.tid = GetCurrentThreadId();

    lock_futex_queue( queue, FALSE );

    /* Publish the locked bit before rechecking the address. If a wake read
     * zero, its preceding value store cannot also be missed by this recheck. */
    MemoryBarrier();
    if (!compare_addr( addr, cmp, size ))
    {
        unlock_futex_queue( queue );
        return STATUS_SUCCESS;
    }

    if (!queue->queue.next)
        list_init( &queue->queue );
    list_add_tail( &queue->queue, &entry.entry );

    unlock_futex_queue( queue );

    ret = NtWaitForAlertByThreadId( NULL, timeout );

    /* We may have already been removed by a call to RtlWakeAddressSingle() or RtlWakeAddressAll(). */
    if (entry.addr)
    {
        lock_futex_queue( queue, FALSE );
        if (entry.addr)
            list_remove( &entry.entry );
        unlock_futex_queue( queue );
    }

    TRACE("returning %#lx\\n", ret);
''', '''    struct futex_queue *queue;
    struct futex_entry stack_entry, *entry;
    NTSTATUS ret;

    TRACE("addr %p cmp %p size %#Ix timeout %s\\n", addr, cmp, size, debugstr_timeout( timeout ));

    if (size != 1 && size != 2 && size != 4 && size != 8)
        return STATUS_INVALID_PARAMETER;
    if (!compare_addr( addr, cmp, size )) return STATUS_SUCCESS;

    queue = get_futex_queue( addr );

    lock_futex_queue( queue, FALSE );
    /* the entry must outlive this thread if it is killed while it waits (''' + tag + ''') */
    if ((entry = queue->free)) queue->free = entry->next_free;
    else
    {
        unlock_futex_queue( queue );
        silver_futex_doom_check();
        if (!(entry = silver_futex_new_entry())) entry = &stack_entry;  /* out of memory: as before */
        lock_futex_queue( queue, FALSE );
    }
    entry->addr = addr;
    entry->tid = GetCurrentThreadId();

    /* Publish the locked bit before rechecking the address. If a wake read
     * zero, its preceding value store cannot also be missed by this recheck. */
    MemoryBarrier();
    if (!compare_addr( addr, cmp, size ))
    {
        if (entry != &stack_entry)
        {
            entry->next_free = queue->free;
            queue->free = entry;
        }
        unlock_futex_queue( queue );
        silver_futex_doom_check();
        return STATUS_SUCCESS;
    }

    if (!queue->queue.next)
        list_init( &queue->queue );
    list_add_tail( &queue->queue, &entry->entry );

    unlock_futex_queue( queue );

    /* killed while it held the lock: take the entry out again, then end */
    ret = silver_futex_doomed() ? STATUS_TIMEOUT : NtWaitForAlertByThreadId( NULL, timeout );

    /* We may have already been removed by a call to RtlWakeAddressSingle() or RtlWakeAddressAll(). */
    lock_futex_queue( queue, FALSE );
    if (entry->addr)
        list_remove( &entry->entry );
    if (entry != &stack_entry)
    {
        entry->next_free = queue->free;
        queue->free = entry;
    }
    unlock_futex_queue( queue );
    silver_futex_doom_check();

    TRACE("returning %#lx\\n", ret);
''')
edit('sync.c', '''    /* Try not to make a system call while holding a spinlock (even if that can be responsible for spurious wake
     * up scenario). */
    unlock_futex_queue( queue );
    if (count)
        NtAlertMultipleThreadByThreadId( tids, count, NULL, NULL );
}
''', '''    /* Try not to make a system call while holding a spinlock (even if that can be responsible for spurious wake
     * up scenario). */
    unlock_futex_queue( queue );
    if (count)
        NtAlertMultipleThreadByThreadId( tids, count, NULL, NULL );
    silver_futex_doom_check();  /* ''' + tag + ''' */
}
''')
edit('sync.c', '''    unlock_futex_queue( queue );

    if (tid) NtAlertThreadByThreadId( (HANDLE)(DWORD_PTR)tid );
}
''', '''    unlock_futex_queue( queue );

    if (tid) NtAlertThreadByThreadId( (HANDLE)(DWORD_PTR)tid );
    silver_futex_doom_check();  /* ''' + tag + ''' */
}
''')
edit('unix/server.c', '''/***********************************************************************
 *              wait_select_reply
''', '''/* ''' + tag + ''': the thread may hold a wait queue spin lock of the PE ntdll
 * (64-bit or, in a 32-bit program, 32-bit): mark it to end itself once it has let go.
 * The lock is only held in user mode, never across a system call. */
BOOL silver_futex_doom( TEB *teb )
{
    volatile BYTE *flags = (volatile BYTE *)&teb->ReservedForCodeCoverage;
    WOW_TEB *wow_teb = get_wow_teb( teb );

    if (!flags[0] && wow_teb) flags = (volatile BYTE *)&wow_teb->ReservedForCodeCoverage;
    if (!flags[0]) return FALSE;
    flags[1] = 1;
    return TRUE;
}

/***********************************************************************
 *              wait_select_reply
''')
edit('unix/server.c', '''            if (!reply.cookie) abort_thread( reply.signaled );  /* thread got killed */
''', '''            if (!reply.cookie)  /* thread got killed */
            {
                /* killed while suspended in user mode, in a wait queue lock: let it run on to the
                 * unlock, where it ends (''' + mark + ''') */
                if (silver_futex_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;
                abort_thread( reply.signaled );
            }
''')
edit('unix/signal_x86_64.c', '''/**********************************************************************
 *		quit_handler
 *
 * Handler for SIGQUIT.
 */
static void quit_handler( int signal, siginfo_t *siginfo, void *sigcontext )
{
    ucontext_t *ucontext = init_handler( sigcontext );
''', '''extern BOOL silver_futex_doom( TEB *teb );  /* ''' + tag + ''', in server.c */

/**********************************************************************
 *		quit_handler
 *
 * Handler for SIGQUIT.
 */
static void quit_handler( int signal, siginfo_t *siginfo, void *sigcontext )
{
    ucontext_t *ucontext = init_handler( sigcontext );

    if (!is_inside_syscall( RSP_sig(ucontext) ) && silver_futex_doom( NtCurrentTeb() )) return;  /* ''' + mark + ''' */
''')
for n in names:
    open(d + '/' + n, 'w', encoding='utf-8').write(files[n])
print('applied ' + mark)
PY
}
# A program that ends (ExitProcess) loses all its other threads first, then every DLL gets
# DLL_PROCESS_DETACH. A DLL that then wants an SRW lock (std::mutex) or a one-time init one of those
# threads had, or waits for a condition variable or a thread pool callback, waited for ever: the
# window was gone, the process stayed. Windows ends the program when it would have to wait for such a
# lock (since Windows 7), and waits for thread pool callbacks end. Newer Wine has the thread pool part
# (bug 59178, Genshin Impact hangs when it is closed), the locks still hang in 11.21.
# runtime/test/sp-exitwait.c shows it.
silver_moved_wine() { # <dlls/ntdll/unix/loader.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-moved-wine v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)

def swap(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: ntdll/unix/loader.c: create_tempdir is not as silver_moved_wine expects it: ' + old.strip().split('\n')[0])
    s = s.replace(old, new)

swap("""    char *str, *ntdll, *p, *tempdir = malloc(MAX_PATH);
    struct stat st;
    size_t n;
""", """    char *str, *ntdll, *p, *tempdir = malloc(MAX_PATH);
    struct stat st;
    size_t n;
    unsigned int place = 0;
""")
swap("""    if (!asprintf(&str, "/winetemp-%llu-%llu-%lu-%lu/", st.st_ino, st.st_size, st.st_mtimespec.tv_sec, st.st_mtimespec.tv_nsec))
        goto fail;
""", """    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: the links in there hold the
     * whole path, so a Wine that was moved needs a folder of its own. With the old one it did not start any more. */
    for (n = 0; wineloader_path[n]; n++) place = place * 31 + (unsigned char)wineloader_path[n];
    if (asprintf(&str, "/winetemp-%llu-%llu-%lu-%lu-%x/", st.st_ino, st.st_size, st.st_mtimespec.tv_sec, st.st_mtimespec.tv_nsec, place) < 0)
        goto fail;
""")
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}
silver_stack_guard() { # <dlls>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-stack-guard v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: ' + name + ' is not as silver_stack_guard expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

edit('ntdll/unix/virtual.c', [("""    if (guard_page)
    {
        set_page_vprot( view->base, host_page_size, 0 );
        set_page_vprot( (char *)view->base + host_page_size, host_page_size,
                        VPROT_READ | VPROT_WRITE | VPROT_COMMITTED | VPROT_GUARD );
        mprotect_range( view->base, 2 * host_page_size , 0, 0 );
    }
""", """    if (guard_page)
    {
        /* """ + where + """: all of the space that
         * is_inside_thread_stack() promises to the handler of a stack overflow, not only one page of it */
        guard_size = max( page_size * (is_win64 ? 2 : 1), host_page_size );
        set_page_vprot( view->base, host_page_size, 0 );
        set_page_vprot( (char *)view->base + host_page_size, guard_size,
                        VPROT_READ | VPROT_WRITE | VPROT_COMMITTED | VPROT_GUARD );
        mprotect_range( view->base, host_page_size + guard_size, 0, 0 );
    }
"""), ("""                                     SIZE_T reserve_size, SIZE_T commit_size, BOOL guard_page )
{
    struct file_view *view;
    NTSTATUS status;
    sigset_t sigset;
    SIZE_T size;
""", """                                     SIZE_T reserve_size, SIZE_T commit_size, BOOL guard_page )
{
    struct file_view *view;
    NTSTATUS status;
    sigset_t sigset;
    SIZE_T size, guard_size = 0;
"""), ("""    stack->StackLimit = (char *)view->base + (guard_page ? 2 * host_page_size : 0);
""", """    stack->StackLimit = (char *)view->base + (guard_page ? host_page_size + guard_size : 0);
"""), ("""             diff, rec->ExceptionAddress, stack, stack_info.start, stack_info.limit, stack_info.end );
        abort_thread(1);
""", """             diff, rec->ExceptionAddress, stack, stack_info.start, stack_info.limit, stack_info.end );
        NtTerminateProcess( GetCurrentProcess(), STATUS_STACK_OVERFLOW );  /* """ + mark + """: as Windows; the locks of a lost thread hang the others */
        abort_thread(1);
""")])
edit('kernelbase/thread.c', [("""    if (new_size > prev_size) NtCurrentTeb()->GuaranteedStackBytes = (new_size + 4095) & ~4095;
    return TRUE;
""", """    if (new_size > prev_size)
    {
        /* """ + where + """: Wine commits the whole
         * stack when the thread starts, so the guard pages at its end have to grow now */
        char *base = NtCurrentTeb()->DeallocationStack, *limit = NtCurrentTeb()->Tib.StackLimit;
        MEMORY_BASIC_INFORMATION info;
        DWORD old_prot;

        NtCurrentTeb()->GuaranteedStackBytes = new_size;
        if (VirtualQuery( base, &info, sizeof(info) ) && info.State == MEM_RESERVE && info.RegionSize < 0x10000)
        {
            char *end = base + info.RegionSize + new_size;

            if (limit < end && end + 0x1000 < (char *)&info &&
                VirtualProtect( limit, end - limit, PAGE_READWRITE | PAGE_GUARD, &old_prot ))
                NtCurrentTeb()->Tib.StackLimit = end;
        }
    }
    return TRUE;
""")])
PY
}
silver_file_lock() { # <dlls>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-file-lock v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: ' + name + ' is not as silver_file_lock expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

edit('ntdll/unix/file.c', [("""        if (async)
        {
            FIXME( "Async I/O lock wait not implemented, might deadlock\\n" );
            if (handle) NtClose( handle );
            return STATUS_PENDING;
        }
        if (handle)
""", """        /* """ + where + """: nothing would ever
         * finish a pending lock, and the program took it for its own. Wait here, a lock may also come at once. */
        if (async) WARN( "waiting for a lock on an overlapped file\\n" );
        if (handle)
""")])
edit('kernelbase/file.c', [("""    LARGE_INTEGER count, offset;
    LPVOID cvalue = NULL;

    if (reserved)
    {
        SetLastError( ERROR_INVALID_PARAMETER );
        return FALSE;
    }

    TRACE( "%p %lx%08lx %lx%08lx flags %lx\\n",
""", """    LARGE_INTEGER count, offset;
    LPVOID cvalue = NULL;
    NTSTATUS status;

    if (reserved)
    {
        SetLastError( ERROR_INVALID_PARAMETER );
        return FALSE;
    }

    TRACE( "%p %lx%08lx %lx%08lx flags %lx\\n",
"""), ("""    return set_ntstatus( NtLockFile( file, overlapped->hEvent, NULL, cvalue,
                                     NULL, &offset, &count, NULL,
                                     flags & LOCKFILE_FAIL_IMMEDIATELY,
                                     flags & LOCKFILE_EXCLUSIVE_LOCK ));
""", """    status = NtLockFile( file, overlapped->hEvent, NULL, cvalue,
                         NULL, &offset, &count, NULL,
                         flags & LOCKFILE_FAIL_IMMEDIATELY,
                         flags & LOCKFILE_EXCLUSIVE_LOCK );
    if (!status)  /* """ + mark + """: for GetOverlappedResult() */
    {
        overlapped->Internal = status;
        overlapped->InternalHigh = 0;
    }
    return set_ntstatus( status );
""")])
PY
}
silver_reg_backup() { # <server/registry.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-reg-backup v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)

def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: server/registry.c is not as silver_reg_backup expects it: ' + old.strip().split('\n')[0])
    s = s.replace(old, new)

edit("""/* load one of the initial registry files */
static int load_init_registry_from_file( const char *filename, struct key *key )
{
    FILE *f;

""", """/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: a new registry file is renamed over
 * the old one at once, but its contents may reach the disk later. When the machine goes down in between, the file is
 * empty or cut short: without system.reg no program starts, and a user.reg like that was never written again. So the
 * file before is kept as *.reg.bak, and each file says that it has a last line and has one. */
static const char registry_head[] = "WINE REGISTRY Version 2\\n";
static const char registry_note[] = ";; Complete with its last line\\n";
static const char registry_end[] = ";; End\\n";

/* 1: whole, 0: broken, -1: not there */
static int check_registry_file( const char *filename )
{
    char head[sizeof(registry_head) + sizeof(registry_note)] = "", end[sizeof(registry_end)] = "";
    int fd, ret = 0;
    off_t size;

    if ((fd = open( filename, O_RDONLY )) == -1) return -1;
    size = lseek( fd, 0, SEEK_END );
    if (size >= (off_t)sizeof(registry_end) && pread( fd, head, sizeof(head) - 1, 0 ) > 0 &&
        pread( fd, end, sizeof(end) - 1, size - sizeof(end) + 1 ) == sizeof(end) - 1 &&
        !strncmp( head, registry_head, sizeof(registry_head) - 1 ))
    {
        if (strstr( head, registry_note )) ret = !strcmp( end, registry_end );
        else ret = end[sizeof(end) - 2] == '\\n';  /* from another Wine */
    }
    close( fd );
    return ret;
}

/* put the file before in the place of a broken one */
static void repair_registry_file( const char *filename )
{
    char bak[32], broken[32];

    if (check_registry_file( filename )) return;
    snprintf( bak, sizeof(bak), "%s.bak", filename );
    snprintf( broken, sizeof(broken), "%s.broken", filename );
    if (check_registry_file( bak ) == 1)
    {
        fprintf( stderr, "wineserver: %s is damaged, going on with %s\\n", filename, bak );
        if (!rename( filename, broken )) rename( bak, filename );
    }
    else if (strcmp( filename, "system.reg" ))
    {
        fprintf( stderr, "wineserver: %s is damaged, starting a new one\\n", filename );
        rename( filename, broken );
    }
}

/* Keep the file that is about to be replaced, if it was written one periodic save ago or earlier. Then fsync has little
 * left to do, and a new prefix is complete. */
static void backup_registry_file( const char *filename )
{
    struct stat st;
    char bak[32];
    int fd, ret;

    if (lstat( filename, &st ) || (time( NULL ) - st.st_mtime < 25 && time( NULL ) >= st.st_mtime)) return;
    if ((fd = open( filename, O_RDONLY )) == -1) return;
    ret = fsync( fd );
    close( fd );
    if (ret) return;
    snprintf( bak, sizeof(bak), "%s.bak", filename );
    unlink( bak );
    link( filename, bak );
}

/* load one of the initial registry files */
static int load_init_registry_from_file( const char *filename, struct key *key )
{
    FILE *f;

    repair_registry_file( filename );
""")
edit("""    fprintf( f, "WINE REGISTRY Version 2\\n" );
    fprintf( f, ";; All keys relative to " );
""", """    fputs( registry_head, f );
    if (whole) fputs( registry_note, f );
    fprintf( f, ";; All keys relative to " );
""")
edit("""static void save_all_subkeys( struct key *key, FILE *f )
""", """static void save_all_subkeys( struct key *key, FILE *f, int whole )
""")
edit("""    save_subkeys( key, key, f );
}

/* save a registry branch to a file handle */
""", """    save_subkeys( key, key, f );
    if (whole) fputs( registry_end, f );
}

/* save a registry branch to a file handle */
""")
edit("""            save_all_subkeys( key, f );
""", """            save_all_subkeys( key, f, 0 );
""")
edit("""    int fd, count = 0, ret = 0;
    FILE *f;
""", """    char bak[32];
    struct stat bak_st;
    int fd, count = 0, ret = 0;
    FILE *f;
""")
edit("""    /* test the file type */

""", """    /* """ + mark + """: a backup that is still the file itself (stopped halfway) */
    snprintf( bak, sizeof(bak), "%s.bak", filename );
    if (!lstat( bak, &bak_st ) && !lstat( filename, &st ) && bak_st.st_ino == st.st_ino && bak_st.st_dev == st.st_dev)
        unlink( bak );

    /* test the file type */

""")
edit("""    save_all_subkeys( key, f );
    ret = !fclose(f);
""", """    save_all_subkeys( key, f, 1 );
    ret = !ferror(f);
    if (fclose(f)) ret = 0;
""")
edit("""        if (ret) ret = !rename( tmp, filename );
""", """        if (ret) backup_registry_file( filename );
        if (ret) ret = !rename( tmp, filename );
""")
if '#include <time.h>' not in s:
    edit("""#include <sys/types.h>
""", """#include <sys/types.h>
#include <time.h>
""")
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}
silver_tls_key_leak() { # <dlls/secur32>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-tls-key-leak v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, old, new):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    if s.count(old) != 1:
        sys.exit('ERROR: secur32/' + name + ' is not as silver_tls_key_leak expects it: ' + old.strip().split('\n')[0])
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s.replace(old, new))
    print('applied ' + mark + ': ' + name)

old = """        pgnutls_perror(ret);
        pgnutls_privkey_deinit(key);
        return NULL;
    }

    return x509key;
"""
edit('schannel_gnutls.c', old, old.replace("""    return x509key;
""", """    pgnutls_privkey_deinit(key);  /* """ + where + """: x509key is a copy */
    return x509key;
"""))
edit('schannel.c', """    if (creds->credential_use == SECPKG_CRED_OUTBOUND)
    {
        struct free_certificate_credentials_params params = { creds };
""", """    /* """ + where + """: those of a server too, they
     * hold its certificate and key */
    {
        struct free_certificate_credentials_params params = { creds };
""")
PY
}
silver_transmit_leak() { # <dlls/ntdll/unix/socket.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-transmit-leak v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)

def swap(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: ntdll/unix/socket.c is not as silver_transmit_leak expects it: ' + old.strip().split('\n')[0])
    s = s.replace(old, new)

swap("""    *info = async->head_cursor + async->file_cursor + async->tail_cursor;
    release_fileio( &async->io );
""", """    *info = async->head_cursor + async->file_cursor + async->tail_cursor;
    free( async->buffer );  /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
    release_fileio( &async->io );
""")
swap("""        if (file_needs_close) close( file_fd );

        if (file_type != FD_TYPE_FILE)
        {
            FIXME( "unsupported file type %#x\\n", file_type );
            return STATUS_NOT_IMPLEMENTED;
        }
""", """        if (file_type != FD_TYPE_FILE)
        {
            FIXME( "unsupported file type %#x\\n", file_type );
            if (file_needs_close) close( file_fd );
            return STATUS_NOT_IMPLEMENTED;
        }
""")
swap("""    if (!(async = (struct async_transmit_ioctl *)alloc_fileio( sizeof(*async), async_transmit_proc, handle )))
        return STATUS_NO_MEMORY;
""", """    if (!(async = (struct async_transmit_ioctl *)alloc_fileio( sizeof(*async), async_transmit_proc, handle )))
    {
        if (file_needs_close) close( file_fd );
        return STATUS_NO_MEMORY;
    }
""")
swap("""    if (!(async->buffer = malloc( async->buffer_size )))
    {
        release_fileio( &async->io );
""", """    if (!(async->buffer = malloc( async->buffer_size )))
    {
        if (file_needs_close) close( file_fd );
        release_fileio( &async->io );
""")
swap("""        information = async->head_cursor + async->file_cursor + async->tail_cursor;
        set_async_direct_result( &wait_handle, options, io, status, information, TRUE );
    }

    if (status != STATUS_PENDING)
        release_fileio( &async->io );
""", """        information = async->head_cursor + async->file_cursor + async->tail_cursor;
        set_async_direct_result( &wait_handle, options, io, status, information, TRUE );
    }
    if (file_needs_close) close( file_fd );  /* not before try_transmit, which reads from it */

    if (status != STATUS_PENDING)
    {
        free( async->buffer );
        release_fileio( &async->io );
    }
""")
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}
silver_pool_busy() { # <dlls/ntdll/threadpool.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pool-busy v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """        object->num_pending_callbacks = 0;
        list_remove( &object->pool_entry );
"""
new = """        object->num_pending_callbacks = 0;
        list_remove( &object->pool_entry );
        /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: the other half of
           tp_object_prio_queue. Without it the pool thinks one more thread is at work after every cancel. */
        pool->num_busy_workers--;
"""
if s.count(old) != 1:
    sys.exit('ERROR: threadpool.c: tp_object_cancel is not where silver_pool_busy expects it')
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s.replace(old, new))
print('applied ' + mark)
PY
}
silver_timer_queue() { # <dlls/ntdll/threadpool.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-timer-queue v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """        LIST_FOR_EACH_ENTRY_SAFE(t, temp, &q->timers, struct queue_timer, entry)
            queue_destroy_timer(t);
"""
new = """        /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: a timer at work goes to the
           end of the list, where this comes by again. Two of them took turns there for ever. */
        LIST_FOR_EACH_ENTRY_SAFE(t, temp, &q->timers, struct queue_timer, entry)
        {
            if (!t->destroy) queue_destroy_timer(t);
        }
"""
if s.count(old) != 1:
    sys.exit('ERROR: threadpool.c: the end of a timer queue is not where silver_timer_queue expects it')
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s.replace(old, new))
print('applied ' + mark)
PY
}

silver_exit_waits() { # <dlls/ntdll>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-exit-waits v1'
names = ('loader.c', 'sync.c', 'threadpool.c', 'ntdll_misc.h')
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in names}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntdll has only part of ' + mark + ': run fetch for a new tree')
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/ntdll/%s: %r is not where silver_exit_waits expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('ntdll_misc.h', '''extern void loader_init( CONTEXT *context, void **entry );
''', '''extern void loader_init( CONTEXT *context, void **entry );
extern const LARGE_INTEGER *exit_wait_timeout(void);  /* ''' + tag + ''' */
extern void DECLSPEC_NORETURN exit_wait_failed(void);
extern NTSTATUS exit_wait_alert( const LARGE_INTEGER *timeout );
''')
edit('loader.c', '''/******************************************************************
 *		RtlExitUserProcess (NTDLL.@)
 */
void WINAPI RtlExitUserProcess( DWORD status )
{
    RtlEnterCriticalSection( &loader_section );
    RtlAcquirePebLock();
''', '''/* ''' + tag + ''':
 * once the process is ending all its other threads are gone, so a wait without a timeout for
 * something only they could do never ends. Such a wait gets exit_wait_timeout() (a thread on its
 * way out may still let go of a lock in that time), then exit_wait_failed() ends the process. */
static DWORD exit_code;

const LARGE_INTEGER *exit_wait_timeout(void)
{
    static const LARGE_INTEGER timeout = { .QuadPart = -250 * 10000 };
    return process_detaching ? &timeout : NULL;
}

void DECLSPEC_NORETURN exit_wait_failed(void)
{
    WARN( "a DLL waits for a thread that is gone, ending the process\\n" );
    for (;;) NtTerminateProcess( GetCurrentProcess(), exit_code );
}

/* a wait of RtlWaitOnAddress, which the SRW locks and condition variables use as well */
NTSTATUS exit_wait_alert( const LARGE_INTEGER *timeout )
{
    NTSTATUS ret;

    if (timeout) return NtWaitForAlertByThreadId( NULL, timeout );
    if ((ret = NtWaitForAlertByThreadId( NULL, exit_wait_timeout() )) == STATUS_TIMEOUT) exit_wait_failed();
    return ret;
}

/******************************************************************
 *		RtlExitUserProcess (NTDLL.@)
 */
void WINAPI RtlExitUserProcess( DWORD status )
{
    RtlEnterCriticalSection( &loader_section );
    RtlAcquirePebLock();
    exit_code = status;
''')
edit('sync.c', '''            if (InterlockedCompareExchangePointer( &once->Ptr, (void *)((ULONG_PTR)&next | 1),
                                                   (void *)val ) == (void *)val)
                NtWaitForKeyedEvent( 0, &next, FALSE, NULL );
''', '''            if (InterlockedCompareExchangePointer( &once->Ptr, (void *)((ULONG_PTR)&next | 1),
                                                   (void *)val ) == (void *)val &&
                NtWaitForKeyedEvent( 0, &next, FALSE, exit_wait_timeout() ) == STATUS_TIMEOUT)
                exit_wait_failed();  /* ''' + tag + ''' */
''')
# with or without silver_futex_kill, which has changed the line around it
edit('sync.c', 'NtWaitForAlertByThreadId( NULL, timeout )', 'exit_wait_alert( timeout )')
edit('threadpool.c', '''    while (!object_is_finished( object, group_wait ))
''', '''    /* a callback is gone with its thread when the process ends (''' + tag + ''') */
    while (!RtlDllShutdownInProgress() && !object_is_finished( object, group_wait ))
''')
edit('threadpool.c', '''        if (status == STATUS_PENDING)
        {
            NtWaitForSingleObject(event, FALSE, NULL);
''', '''        if (status == STATUS_PENDING)
        {
            /* the callback is gone with its thread when the process ends (''' + tag + ''') */
            if (!RtlDllShutdownInProgress()) NtWaitForSingleObject(event, FALSE, NULL);
''')
for name, text in files.items():
    open(d + '/' + name, 'w', encoding='utf-8').write(text)
print('added ' + mark)
PY
}
# Two threads of one program using window classes at the same time. UnregisterClass removed the class
# from the server before it took win32u's own lock. Every CreateWindow and GetClassInfo looks through
# all classes of the program with that lock held, and waits for ever on one that the server has just
# freed: the lock stays taken and all windows of the program freeze. RegisterClass told the server about
# the class before it filled it in, so another thread that registered the same class was told "already
# there" and then got no window from it. Both now do it all under the lock, as newer Wine does.
silver_class_lock() { # <dlls/win32u>
  python3 -I - "$1/class.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-class-lock v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/win32u/class.c: %r is not where silver_class_lock expects it' % old.strip().splitlines()[0])
    s = s.replace(old, new)

edit('''    if (!(object = class->shared)) return STATUS_INVALID_HANDLE;

    if (!lock->id || !shared_object_release_seqlock( object, lock->seq ))
    {
        shared_object_acquire_seqlock( object, &lock->seq );
        *class_shm = &object->shm.class;
        lock->id = object->id;
        return STATUS_PENDING;
''', '''    if (!(object = class->shared)) return STATUS_INVALID_HANDLE;

    if (!lock->id || !shared_object_release_seqlock( object, lock->seq ))
    {
        shared_object_acquire_seqlock( object, &lock->seq );
        *class_shm = &object->shm.class;
        /* ''' + tag + ''':
         * no id means that the server has freed the class, the caller would ask again for ever */
        if (!(lock->id = object->id)) return STATUS_INVALID_HANDLE;
        return STATUS_PENDING;
''')
edit('''    class->local      = !is_builtin && !(wc->style & CS_GLOBALCLASS);

    SERVER_START_REQ( create_class )
''', '''    class->local      = !is_builtin && !(wc->style & CS_GLOBALCLASS);

    /* Other non-null values must be set by caller */
    if (wc->hIcon && !wc->hIconSm)
        sm_icon = CopyImage( wc->hIcon, IMAGE_ICON,
                             get_system_metrics( SM_CXSMICON ),
                             get_system_metrics( SM_CYSMICON ),
                             LR_COPYFROMRESOURCE );

    /* other threads can use the class once the server knows it, they have to wait until it
     * is filled in (''' + mark + ''') */
    user_lock();
    SERVER_START_REQ( create_class )
''')
edit('''    if (!ret)
    {
        free( class );
        return 0;
    }
''', '''    if (!ret) goto failed;
''')
edit('''            wine_server_call( req );
        }
        SERVER_END_REQ;
        free( class );
        return 0;
    }

    /* Other non-null values must be set by caller */
    if (wc->hIcon && !wc->hIconSm)
        sm_icon = CopyImage( wc->hIcon, IMAGE_ICON,
                             get_system_metrics( SM_CXSMICON ),
                             get_system_metrics( SM_CYSMICON ),
                             LR_COPYFROMRESOURCE );

    user_lock();
    if (class->local)''', '''            wine_server_call( req );
        }
        SERVER_END_REQ;
        goto failed;
    }

    if (class->local)''')
edit('''    class->shared        = shared;
    release_class_ptr( class );
    return atom;
}
''', '''    class->shared        = shared;
    release_class_ptr( class );
    return atom;

failed:
    user_unlock();
    if (sm_icon) NtUserDestroyCursor( sm_icon, 0 );
    free( class );
    return 0;
}
''')
edit('''    get_desktop_window();

    SERVER_START_REQ( destroy_class )
''', '''    get_desktop_window();

    /* no other thread may find the class in our list when the server has freed it (''' + tag + ''') */
    user_lock();
    SERVER_START_REQ( destroy_class )
''')
edit('''    if (!class) return FALSE;

    TRACE( "%p\\n", class );

    user_lock();
''', '''    if (!class)
    {
        user_unlock();
        return FALSE;
    }

    TRACE( "%p\\n", class );

''')
edit('''        atom = class_shm->atom;
    }
    if (status) return 0;
''', '''        atom = class_shm->atom;
    }
    if (status)
    {
        release_class_ptr( class );  /* ''' + mark + ''' */
        return 0;
    }
''')
open(path, 'w', encoding='utf-8').write(s)
print('added ' + mark)
PY
}
# Waits for a condition variable, WaitOnAddress, a slim lock or critical section, thread pool timers and timeSetEvent end on
# time as well. They all sit in NtWaitForAlertByThreadId, which silver_timed_waits left out: up to 2 ms late on macOS.
# A relative timeout counts on the monotonic clock there too: when the system clock was set back while a thread waited and a
# signal broke into the wait (another thread suspended it, for example), it went on for as long as the clock had gone back.
silver_alert_waits() { # <dlls/ntdll/unix/sync.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-alert-waits v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
edits = (
("""#if defined(USE_FUTEX) || defined(HAVE_KQUEUE)
static LONGLONG get_absolute_timeout( const LARGE_INTEGER *timeout )
{
    LARGE_INTEGER now;

    if (timeout->QuadPart >= 0) return timeout->QuadPart;
    NtQuerySystemTime( &now );
    return now.QuadPart - timeout->QuadPart;
}
""", """#if defined(USE_FUTEX) || defined(HAVE_KQUEUE)
/* a relative timeout counts on the monotonic clock, as on Windows (the system clock can be set back), marked by the top bit of
 * the deadline  Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
#define SILVER_MONO_DEADLINE 0x8000000000000000ull

static ULONGLONG get_absolute_timeout( const LARGE_INTEGER *timeout )
{
    LARGE_INTEGER now;

    if (timeout->QuadPart >= 0) return timeout->QuadPart;
    NtQueryPerformanceCounter( &now, NULL );
    return (now.QuadPart - timeout->QuadPart) | SILVER_MONO_DEADLINE;
}
"""),
("""static LONGLONG update_timeout( ULONGLONG end )
{
    LARGE_INTEGER now;
    LONGLONG timeleft;

    NtQuerySystemTime( &now );
    timeleft = end - now.QuadPart;
""", """static LONGLONG update_timeout( ULONGLONG end )
{
    LARGE_INTEGER now;
    LONGLONG timeleft;

    if (end & SILVER_MONO_DEADLINE) NtQueryPerformanceCounter( &now, NULL );
    else NtQuerySystemTime( &now );
    timeleft = (end & ~SILVER_MONO_DEADLINE) - now.QuadPart;
"""),
("""            if (timeout)
            {
                LONGLONG timeleft = update_timeout( end );
                struct timespec timespec;

""", """            BOOL early = FALSE;

            if (timeout)
            {
                LONGLONG timeleft = update_timeout( end );
                struct timespec timespec;

#ifdef __APPLE__
                /* macOS ends this late by up to a quarter of its length, 2 ms at most (timer coalescing): ask for that much
                 * less, then wait for what is left */
                if ((early = timeleft > 3000 && timeleft <= 400000))
                    timeleft -= timeleft >= 100000 ? 20000 : timeleft / 5;
#endif
"""),
("""            if (ret == -1 && errno == ETIMEDOUT) return STATUS_TIMEOUT;
""", """            if (ret == -1 && errno == ETIMEDOUT && !early) return STATUS_TIMEOUT;
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: ntdll/unix/sync.c: %r is not where silver_alert_waits expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# Thread pool timers and waits (SetThreadpoolTimer, SetThreadpoolWait, RegisterWaitForSingleObject) keep going when the system
# clock is set back: they were kept as moments of the system clock, so an hour back meant an hour without a single callback.
# Now they are moments of the monotonic clock (Wine 11.21 has timers for this that 11.0 has not).
silver_pool_clock() { # <dlls/ntdll/threadpool.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pool-clock v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'REL_TIMER' in s:
    print('not needed, this Wine has timers for relative times')
    sys.exit(0)
edits = (
("""/***********************************************************************
 *           timerqueue_thread_proc    (internal)
 */
""", """/* The moment of the monotonic clock for a timeout, which is a time from now or a moment of the system clock. That one can be set
 * back.  Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
static ULONGLONG get_deadline( LONGLONG timeout )
{
    LARGE_INTEGER now, system;

    RtlQueryPerformanceCounter( &now );
    if (timeout < 0) return now.QuadPart - timeout;
    NtQuerySystemTime( &system );
    return timeout > system.QuadPart ? now.QuadPart + (timeout - system.QuadPart) : now.QuadPart;
}

/* and what is left until then */
static LARGE_INTEGER get_time_left( ULONGLONG deadline )
{
    LARGE_INTEGER now, left;

    left.QuadPart = MAXLONGLONG;  /* no timeout */
    if (deadline >= MAXLONGLONG) return left;
    RtlQueryPerformanceCounter( &now );
    left.QuadPart = deadline > now.QuadPart ? now.QuadPart - (LONGLONG)deadline : 0;
    return left;
}

/***********************************************************************
 *           timerqueue_thread_proc    (internal)
 */
"""),
("""        NtQuerySystemTime( &now );

        /* Check for expired timers. */
""", """        RtlQueryPerformanceCounter( &now );

        /* Check for expired timers. */
"""),
("""            timeout.QuadPart = timeout_lower;
            RtlSleepConditionVariableCS(""", """            timeout = get_time_left( timeout_lower );
            RtlSleepConditionVariableCS("""),
("""        NtQuerySystemTime( &now );
        timeout.QuadPart = MAXLONGLONG;
""", """        RtlQueryPerformanceCounter( &now );
        timeout.QuadPart = MAXLONGLONG;
"""),
("""            handles[num_handles] = bucket->update_event;
            RtlLeaveCriticalSection( &waitqueue.cs );
""", """            handles[num_handles] = bucket->update_event;
            RtlLeaveCriticalSection( &waitqueue.cs );
            timeout = get_time_left( timeout.QuadPart );
"""),
("""        timestamp = timeout->QuadPart;
        if ((LONGLONG)timestamp < 0)
        {
            LARGE_INTEGER now;
            NtQuerySystemTime( &now );
            timestamp = now.QuadPart - timestamp;
        }
        else if (!timestamp)
""", """        timestamp = timeout->QuadPart;
        if (timestamp) timestamp = get_deadline( timestamp );
        else
"""),
("""                LARGE_INTEGER now;
                NtQuerySystemTime( &now );
                timestamp = now.QuadPart + (ULONGLONG)period * 10000;
""", """                LARGE_INTEGER now;
                RtlQueryPerformanceCounter( &now );
                timestamp = now.QuadPart + (ULONGLONG)period * 10000;
"""),
("""            timestamp = timeout->QuadPart;
            if ((LONGLONG)timestamp < 0)
            {
                LARGE_INTEGER now;
                NtQuerySystemTime( &now );
                timestamp = now.QuadPart - timestamp;
            }
""", """            timestamp = get_deadline( timeout->QuadPart );
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: ntdll/threadpool.c: %r is not where silver_pool_clock expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# MsgWaitForMultipleObjects with a timeout also counted on the system clock: set back while a thread waited for messages, it went on
# for as long as the clock had gone back, set ahead it ended at once.
silver_message_wait() { # <dlls/win32u/message.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-message-wait v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
edits = (
("""    LARGE_INTEGER time, now, *abs;
    void *ret_ptr;
""", """    LARGE_INTEGER time, now, *left;
    LONGLONG deadline = 0;
    void *ret_ptr;
"""),
("""    if ((abs = get_nt_timeout( &time, timeout )))
    {
        NtQuerySystemTime( &now );
        abs->QuadPart = now.QuadPart - abs->QuadPart;
    }
""", """    /* on the monotonic clock, the system clock can be set back  Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
    if ((left = get_nt_timeout( &time, timeout )))
    {
        NtQueryPerformanceCounter( &now, NULL );
        deadline = now.QuadPart - left->QuadPart;
    }
"""),
("""    do ret = NtWaitForMultipleObjects( count, handles, type, !!(flags & MWMO_ALERTABLE), abs );
    while (""", """    do
    {
        if (left)
        {
            NtQueryPerformanceCounter( &now, NULL );
            left->QuadPart = min( now.QuadPart - deadline, 0 );
        }
        ret = NtWaitForMultipleObjects( count, handles, type, !!(flags & MWMO_ALERTABLE), left );
    }
    while ("""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: win32u/message.c: %r is not where silver_message_wait expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# A folder that can be opened but not read (it was deleted a moment ago, which macOS says on the first read, or the program has no
# file descriptor left) made NtQueryDirectoryFile crash with the lock for all folder listings in its hand: that call gave an access
# violation, and the next one of any thread of the program never came back. Now it gives an error, and the right one.
silver_dir_lock() { # <dlls/ntdll/unix/file.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-dir-lock v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'if (restart_scan && *data_ret)' in s:
    print('not needed, this Wine has the check')
    sys.exit(0)
edits = (
("""    if (!dir) return STATUS_NO_SUCH_FILE;
""", """    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
    if (!dir) return errno == ENOENT ? STATUS_NO_SUCH_FILE : errno_to_status( errno );
"""),
("""    if (restart_scan) (*data_ret)->pos = 0;
""", """    if (restart_scan && *data_ret) (*data_ret)->pos = 0;  /* there is none after an error */
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: ntdll/unix/file.c: %r is not where silver_dir_lock expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# What a program reads about memory was wrong on macOS in two places. The memory it uses itself (PagefileUsage) was the size of
# its whole address space, hundreds of GB with Rosetta and the graphics memory in it; it is what it wrote to, in memory or
# compressed or swapped, as Wine says on Linux. And the page file was as large as the swap files macOS had made so far, so a
# program saw almost no room behind the free memory. macOS makes more of them when it needs them, as Windows does with a page
# file it manages itself: say how far that can go, at most as much as the Mac has memory and half of the free disk.
# Also every Wine left out PrivateUsage, the program that asked for it read what was there before.
silver_memory_numbers() { # <dlls>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-memory-numbers v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
files = {
'ntdll/unix/process.c': (
("""        pvmi->VirtualSize = info.resident_size + info.virtual_size;
        pvmi->PagefileUsage = info.virtual_size;
        pvmi->WorkingSetSize = info.resident_size;
        pvmi->PeakWorkingSetSize = info.resident_size_max;
    }
""", """        pvmi->VirtualSize = info.resident_size + info.virtual_size;
        pvmi->PagefileUsage = info.virtual_size;
        pvmi->WorkingSetSize = info.resident_size;
        pvmi->PeakWorkingSetSize = info.resident_size_max;
    }
#ifdef TASK_VM_INFO  /* """ + where + """ */
    {
        static ULONG64 peak;  /* two threads at once: either value is right */
        task_vm_info_data_t vm;
        mach_msg_type_number_t count = TASK_VM_INFO_COUNT;

        if (task_info( mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count ) == KERN_SUCCESS)
        {
            pvmi->PagefileUsage = vm.internal + vm.compressed;
            if (peak < pvmi->PagefileUsage) peak = pvmi->PagefileUsage;
            pvmi->PeakPagefileUsage = peak;
        }
    }
#endif
"""),
),
'ntdll/unix/system.c': (
("""# include <mach/vm_map.h>
""", """# include <mach/vm_map.h>
# include <sys/mount.h>  /* """ + mark + """ */
"""),
("""                totalswap = swap.xsu_total;
                freeswap = swap.xsu_avail;
            }
""", """                totalswap = swap.xsu_total;
                freeswap = swap.xsu_avail;
#ifdef __APPLE__  /* """ + where + """ */
                {
                    struct statfs disk;
                    unsigned long long more;

                    if (!statfs( "/System/Volumes/VM", &disk ) || !statfs( "/private/var/vm", &disk ))
                    {
                        more = (unsigned long long)disk.f_bavail * disk.f_bsize / 2;
                        if (more > totalram) more = totalram;
                        totalswap += more;
                        freeswap += more;
                    }
                }
#endif
            }
"""),
),
'kernelbase/debug.c': (
("""    pmc->PeakPagefileUsage = vmc.PeakPagefileUsage;
    return TRUE;
""", """    pmc->PeakPagefileUsage = vmc.PeakPagefileUsage;
    if (count >= sizeof(*pmc) + sizeof(SIZE_T))  /* """ + where + """ */
    {
        /* PROCESS_MEMORY_COUNTERS_EX, which our psapi.h doesn't have: PrivateUsage comes next */
        pmc->cb = sizeof(*pmc) + sizeof(SIZE_T);
        *(SIZE_T *)(pmc + 1) = vmc.PagefileUsage;
    }
    return TRUE;
"""),
),
}
texts = {}
for name in files:
    with open(sys.argv[1] + '/' + name, encoding='utf-8') as f:
        texts[name] = f.read()
if all(mark in s for s in texts.values()):
    print('already ' + mark)
    sys.exit(0)
for name, edits in files.items():
    for old, new in edits:
        if texts[name].count(old) != 1:
            sys.exit('ERROR: %s: %r is not where silver_memory_numbers expects it' % (name, old.strip().splitlines()[0]))
        texts[name] = texts[name].replace(old, new)
for name, s in texts.items():
    with open(sys.argv[1] + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# A C++ program can keep an error (std::current_exception) and throw it again later, often in another thread: std::future,
# std::async and the parallel tasks of Visual C++ all work that way. What is thrown belongs to the catch block, which destroys
# it at its end. Wine threw the kept object itself, so it was destroyed there and again with the last std::exception_ptr: its
# text was freed twice, and the program broke at some later allocation. Every throw gets a copy now. Two leaks beside it: an
# assigned std::exception_ptr forgot what it had before, and std::future never let go of its error.
# Wine 11.21 throws a copy too, but only in msvcp140, and assigning a std::exception_ptr to itself frees it there.
silver_error_twice() { # <dlls>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-error-twice v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: ' + name + ' is not as silver_error_twice expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

assign = ("""    /* don't destroy object stored in ep */
    if (ep->ref)
        InterlockedDecrement(ep->ref);

    *ep = *assign;
    if (ep->ref)
        InterlockedIncrement(ep->ref);
""", """    /* """ + where + """: it may be the last one, or the same */
    old = *ep;
    if (assign->ref)
        InterlockedIncrement(assign->ref);
    *ep = *assign;
    __ExceptionPtrDestroy(&old);
""")
assign_old = ("""void __cdecl __ExceptionPtrAssign(exception_ptr *ep, const exception_ptr *assign)
{
""", """void __cdecl __ExceptionPtrAssign(exception_ptr *ep, const exception_ptr *assign)
{
    exception_ptr old;

""")
copy = """    if (ep->rec->ExceptionCode == CXX_EXCEPTION)
    {
        /* """ + where + """:
         * the catch block destroys what it gets, and ep still has it */
        const cxx_exception_type *et = (void*)ep->rec->ExceptionInformation[2];
        uintptr_t base = cxx_rva_base( et );
        const cxx_type_info_table *table = cxx_rva( et->type_info_table, base );
        const cxx_type_info *ti = cxx_rva( table->info[0], base );
        void **data = _alloca(ti->size);

        copy_exception((void*)ep->rec->ExceptionInformation[1], data, 0, ti, base);
%s        _CxxThrowException(data, et);
        return;
    }

"""

edit('msvcrt/exception_ptr.c', [assign, assign_old, ("""#include "winternl.h"
""", """#include <malloc.h>
#include "winternl.h"
"""), ("""    RaiseException(ep->rec->ExceptionCode, ep->rec->ExceptionFlags & ~EXCEPTION_UNWINDING,
""", copy % '' + """    RaiseException(ep->rec->ExceptionCode, ep->rec->ExceptionFlags & ~EXCEPTION_UNWINDING,
""")])

edit('msvcp90/exception.c', [assign, assign_old, ("""#include <errno.h>
""", """#include <errno.h>
#include <malloc.h>
"""), ("""static void exception_ptr_rethrow(const exception_ptr *ep)
{
    TRACE("(%p)\\n", ep);
""", """static inline void copy_exception( void *object, void **dest, UINT catch_flags,
                                   const cxx_type_info *type, uintptr_t base );
#if _MSVCP_VER >= 140
void __cdecl __ExceptionPtrDestroy(exception_ptr *ep);
#endif

static void exception_ptr_rethrow(exception_ptr *ep, BOOL last)
{
    EXCEPTION_RECORD rec;

    TRACE("(%p %d)\\n", ep, last);
"""), ("""    RaiseException(ep->rec->ExceptionCode, ep->rec->ExceptionFlags & ~EXCEPTION_UNWINDING,
            ep->rec->NumberParameters, ep->rec->ExceptionInformation);
}

/* ?_Rethrow_future_exception@std@@YAXVexception_ptr@1@@Z */
void __cdecl _Rethrow_future_exception(const exception_ptr ep)
{
    exception_ptr_rethrow(&ep);
}
""", copy % """#if _MSVCP_VER >= 140
        if (last) __ExceptionPtrDestroy(ep);
#endif
""" + """    rec = *ep->rec;
#if _MSVCP_VER >= 140
    if (last) __ExceptionPtrDestroy(ep);
#endif
    RaiseException(rec.ExceptionCode, rec.ExceptionFlags & ~EXCEPTION_UNWINDING,
            rec.NumberParameters, rec.ExceptionInformation);
}

/* ?_Rethrow_future_exception@std@@YAXVexception_ptr@1@@Z */
void __cdecl _Rethrow_future_exception(exception_ptr ep)
{
    /* ep is ours, the caller made a copy for us and doesn't destroy it */
    exception_ptr_rethrow(&ep, TRUE);
}
"""), ("""    exception_ptr_rethrow(ep);
""", """    exception_ptr_rethrow((exception_ptr*)ep, FALSE);
"""), ("""#endif

#if _MSVCP_VER >= 140
void** CDECL __current_exception(void);

/* compute the this pointer""", """/* compute the this pointer"""),
("""int __cdecl __uncaught_exceptions(void)
""", """#endif

#if _MSVCP_VER >= 140
void** CDECL __current_exception(void);

int __cdecl __uncaught_exceptions(void)
""")])
PY
}

# DirectInput names a controller by a GUID (guidInstance). Windows gives the same one every time, and games store their button
# settings under it. Wine made it from a handle that is new after every plug and every start. It comes from the device path
# now, which stays the same. Wine 11.21 keeps a list in the registry for that.
silver_joystick_id() { # <dlls/dinput/joystick_hid.c>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
mark = 'silver-joystick-id v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
for old, new in [
    ("""    DWORD type, size, button_count = 0;
    HIDP_BUTTON_CAPS buttons[10];
    HIDP_VALUE_CAPS value;
    HANDLE device_file;
    ULONG node_count;
    NTSTATUS status;
    UINT32 handle;
    USHORT count;
""", """    DWORD type, button_count = 0;
    HIDP_BUTTON_CAPS buttons[10];
    HIDP_VALUE_CAPS value;
    HANDLE device_file;
    ULONG node_count;
    NTSTATUS status;
    UINT32 i, hash = 0;
    USHORT count;
"""),
    ("""    if (!DeviceIoControl( device_file, IOCTL_HID_GET_WINE_RAWINPUT_HANDLE, NULL, 0, &handle, sizeof(handle), &size, NULL ))
    {
        ERR( "failed to get raw input handle, error %lu\\n", GetLastError() );
        goto failed;
    }

    instance->guidInstance = hid_joystick_guid;
    instance->guidInstance.Data1 ^= handle;
""", """    /* """ + where + """:
     * the path stays the same for the same controller, a handle doesn't */
    for (i = 0; path[i]; i++) hash = hash * 31 + towlower( path[i] );
    instance->guidInstance = hid_joystick_guid;
    instance->guidInstance.Data1 ^= hash;
""")]:
    if s.count(old) != 1:
        sys.exit('ERROR: joystick_hid.c is not as silver_joystick_id expects it: ' + old.strip().split('\n')[0])
    s = s.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# The list of sound devices in winmm (waveOut, waveIn, mixer), two things:
# - it is made at the first call, and nobody else waited for that. A second thread saw the number of devices before there was
#   a list: a device without a name, "no driver" or a crash. The first call is alone now, and the numbers are set last.
# - winmm asks mmdevapi to be told about a new output device and never took that back. mmdevapi stays when winmm goes, so
#   the next headphones crashed the program. Wine 11.21 takes it back the same way.
silver_sound_start() { # <dlls/winmm/waveform.c>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
mark = 'silver-sound-start v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
for old, new in [
    ("""static IMMDeviceEnumerator *g_devenum;

""", """static IMMDeviceEnumerator *g_devenum;

/* """ + where + """ */
static LONG g_mmdevices_done; /* the device lists are there */
static IMMDeviceEnumerator *g_notif_devenum; /* g_notif is registered with it */
static IMMNotificationClient g_notif;

static CRITICAL_SECTION g_mmdevices_lock;
static CRITICAL_SECTION_DEBUG g_mmdevices_lock_debug =
{
    0, 0, &g_mmdevices_lock,
    { &g_mmdevices_lock_debug.ProcessLocksList, &g_mmdevices_lock_debug.ProcessLocksList },
      0, 0, { (DWORD_PTR)(__FILE__ ": g_mmdevices_lock") }
};
static CRITICAL_SECTION g_mmdevices_lock = { &g_mmdevices_lock_debug, -1, 0, 0, 0, 0 };

"""),
    ("""    if(g_devices_thread)
        CloseHandle(g_devices_thread);

    for(i = 0; i < g_outmmdevices_count; ++i){
""", """    if(g_notif_devenum){
        IMMDeviceEnumerator_UnregisterEndpointNotificationCallback(g_notif_devenum, &g_notif);
        IMMDeviceEnumerator_Release(g_notif_devenum);
    }

    if(g_devices_thread)
        CloseHandle(g_devices_thread);

    for(i = 0; i < g_outmmdevices_count; ++i){
"""),
    ("""    DeleteCriticalSection(&g_devthread_lock);
}
""", """    DeleteCriticalSection(&g_devthread_lock);
    DeleteCriticalSection(&g_mmdevices_lock);
}
"""),
    ("""    IMMDeviceEnumerator *devenum = NULL;

    if(g_outmmdevices_count || g_inmmdevices_count)
        return S_FALSE;

    init_hr = CoInitialize(NULL);
""", """    IMMDeviceEnumerator *devenum = NULL;
    WINMM_MMDevice *devices, **map;
    UINT count;

    if(g_mmdevices_done)
        return S_FALSE;

    EnterCriticalSection(&g_mmdevices_lock);

    if(g_outmmdevices_count || g_inmmdevices_count){
        LeaveCriticalSection(&g_mmdevices_lock);
        return S_FALSE;
    }

    init_hr = CoInitialize(NULL);
"""),
    ("""    hr = IMMDeviceEnumerator_RegisterEndpointNotificationCallback(devenum, &g_notif);
    if(FAILED(hr))
        WARN("RegisterEndpointNotificationCallback failed: %08lx\\n", hr);

    hr = WINMM_EnumDevices(&g_out_mmdevices, &g_out_map, &g_outmmdevices_count,
            eRender, devenum);
    if(FAILED(hr)){
        g_outmmdevices_count = 0;
        g_inmmdevices_count = 0;
        goto exit;
    }

    hr = WINMM_EnumDevices(&g_in_mmdevices, &g_in_map, &g_inmmdevices_count,
            eCapture, devenum);
    if(FAILED(hr)){
        g_inmmdevices_count = 0;
        goto exit;
    }

exit:
""", """    if(!g_notif_devenum){
        hr = IMMDeviceEnumerator_RegisterEndpointNotificationCallback(devenum, &g_notif);
        if(FAILED(hr))
            WARN("RegisterEndpointNotificationCallback failed: %08lx\\n", hr);
        else{
            g_notif_devenum = devenum;
            IMMDeviceEnumerator_AddRef(devenum);
        }
    }

    /* a count is set after its list, notif_OnDefaultDeviceChanged may look any time */
    devices = NULL;
    map = NULL;
    hr = WINMM_EnumDevices(&devices, &map, &count, eRender, devenum);
    if(FAILED(hr))
        goto exit;
    g_out_mmdevices = devices;
    g_out_map = map;
    InterlockedExchange((LONG *)&g_outmmdevices_count, count);

    devices = NULL;
    map = NULL;
    hr = WINMM_EnumDevices(&devices, &map, &count, eCapture, devenum);
    if(FAILED(hr))
        goto exit;
    g_in_mmdevices = devices;
    g_in_map = map;
    InterlockedExchange((LONG *)&g_inmmdevices_count, count);

exit:
    if(g_outmmdevices_count || g_inmmdevices_count)
        InterlockedExchange(&g_mmdevices_done, TRUE);
"""),
    ("""        IMMDeviceEnumerator_Release(devenum);
    if(SUCCEEDED(init_hr))
        CoUninitialize();

    return hr;
""", """        IMMDeviceEnumerator_Release(devenum);
    if(SUCCEEDED(init_hr))
        CoUninitialize();

    LeaveCriticalSection(&g_mmdevices_lock);

    return hr;
""")]:
    if s.count(old) != 1:
        sys.exit('ERROR: waveform.c is not as silver_sound_start expects it: ' + old.strip().split('\n')[0])
    s = s.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# A program file with broken headers (a download that stopped, a disk error), three things that LoadLibrary and every
# GetFileVersionInfo ran into:
# - a crash while ntdll puts the file into memory left its lock for all memory locked, and every thread of the program stood
#   still at its next allocation. It is caught now and the file is refused.
# - LoadLibraryEx as an image resource handed out a module whose headers a section had overwritten. FreeLibrary refuses such a
#   module, so the file stayed in use until the program ended, nobody could delete or replace it. It is refused right away.
# - reading the version filled as much memory with zeros as the section table asks for, up to 2 GB.
silver_broken_file() { # <dlls>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-broken-file v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: ' + name + ' is not as silver_broken_file expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

edit('ntdll/unix/virtual.c', [("""    status = map_image_into_view( view, nt_name, unix_fd, image_info, machine, shared_fd, needs_close );
""", """    /* """ + where + """:
     * numbers in a broken file may lead anywhere, and virtual_mutex is locked */
    __TRY
    {
        status = map_image_into_view( view, nt_name, unix_fd, image_info, machine, shared_fd, needs_close );
    }
    __EXCEPT
    {
        WARN_(module)( "crash in the headers of %s\\n", debugstr_us(nt_name) );
        status = STATUS_INVALID_IMAGE_FORMAT;
    }
    __ENDTRY
""")])
edit('kernelbase/loader.c', [("""    if (!(flags & LOAD_LIBRARY_AS_IMAGE_RESOURCE))
    {
        /* make sure it's a valid PE file */
        if (!RtlImageNtHeader( module ))
        {
            SetLastError( ERROR_BAD_EXE_FORMAT );
            goto failed;
        }
""", """    /* make sure it's a valid PE file. """ + where + """:
     * an image too, a section may lie over its headers, and FreeLibrary wants them */
    if (!RtlImageNtHeader( module ))
    {
        SetLastError( ERROR_BAD_EXE_FORMAT );
        goto failed;
    }
    if (!(flags & LOAD_LIBRARY_AS_IMAGE_RESOURCE))
    {
""")])
edit('kernelbase/version.c', [("""    DWORD len, section_size, data_size, resDirSize;
""", """    DWORD len, section_size, data_size, resDirSize;
    LARGE_INTEGER file_size;
"""), ("""    resSection = HeapAlloc( GetProcessHeap(), 0, section_size );
""", """    /* """ + where + """:
     * the sizes may be nonsense, and new memory is zero without being touched */
    if (GetFileSizeEx( handle, &file_size ) && data_size <= file_size.QuadPart)
        resSection = HeapAlloc( GetProcessHeap(), HEAP_ZERO_MEMORY, section_size );
    else
        resSection = NULL;
"""), ("""    if (data_size < section_size) memset( (char *)resSection + data_size, 0, section_size - data_size );
""", "")])
PY
}

# A TCP socket whose connection was refused could not try again: macOS answers every later connect() on it with
# EISCONN (measured on macOS 27 without Wine: 458 of 458), so the program heard "already connected" and then found no
# connection. Windows and Linux let it try as often as it wants, and programs that wait for a server do just that. Such
# a socket now gets a new one of the Mac's under the same number, with the options and the address the program gave it.
# Programs keep their own copy of the number once they may (allow_fd_caching), so they may only after the connection
# stands and not while it is being made.
silver_connect_again() { # <server/sock.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-connect-again v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
edits = (
("""    int                 peer_addr_len; /* peer name length */
""", """    int                 peer_addr_len; /* peer name length */
    union unix_sockaddr own_addr;    /* what the program bound it to, for silver_new_unix_socket */
    socklen_t           own_addr_len;
"""),
("""    sock->bound = 0;
""", """    sock->bound = 0;
    sock->own_addr_len = 0;
"""),
("""        if (!getsockname( unix_fd, &bind_addr.addr, &unix_len ))
        {
            /* store the interface""", """        if (!getsockname( unix_fd, &bind_addr.addr, &unix_len ))
        {
            sock->own_addr = bind_addr;
            sock->own_addr_len = unix_len;
            /* store the interface"""),
("""static int accept_into_socket( struct sock *sock, struct sock *acceptsock )
{
""", """/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: macOS never connects a
 * socket again after a connection that failed (EISCONN). Put a new one in its place, under the same number. */
static int silver_new_unix_socket( struct sock *sock )
{
    static const struct { int level, name; } options[] =
    {
        { SOL_SOCKET, SO_KEEPALIVE }, { SOL_SOCKET, SO_OOBINLINE }, { SOL_SOCKET, SO_LINGER },
        { SOL_SOCKET, SO_RCVBUF }, { SOL_SOCKET, SO_SNDBUF }, { SOL_SOCKET, SO_REUSEADDR },
#ifdef SO_REUSEPORT
        { SOL_SOCKET, SO_REUSEPORT },
#endif
        { IPPROTO_TCP, TCP_NODELAY },
#ifdef TCP_KEEPALIVE  /* how macOS calls TCP_KEEPIDLE */
        { IPPROTO_TCP, TCP_KEEPALIVE },
#endif
#ifdef TCP_KEEPIDLE
        { IPPROTO_TCP, TCP_KEEPIDLE },
#endif
#ifdef TCP_KEEPINTVL
        { IPPROTO_TCP, TCP_KEEPINTVL },
#endif
#ifdef TCP_KEEPCNT
        { IPPROTO_TCP, TCP_KEEPCNT },
#endif
        { IPPROTO_IP, IP_TTL }, { IPPROTO_IP, IP_TOS },
#ifdef IP_DONTFRAG
        { IPPROTO_IP, IP_DONTFRAG },
#endif
#ifdef IP_BOUND_IF
        { IPPROTO_IP, IP_BOUND_IF },
#endif
#ifdef IPV6_V6ONLY
        { IPPROTO_IPV6, IPV6_V6ONLY },
#endif
        { IPPROTO_IPV6, IPV6_UNICAST_HOPS },
#ifdef IPV6_DONTFRAG
        { IPPROTO_IPV6, IPV6_DONTFRAG },
#endif
    };
    int unix_fd = get_unix_fd( sock->fd ), family = get_unix_family( sock->family ), new_fd, ret;
    char value[64];
    unsigned int i;
    socklen_t len;

    if ((new_fd = socket( family, SOCK_STREAM, get_unix_protocol( sock->family, sock->proto ) )) == -1) return 0;
    fcntl( new_fd, F_SETFL, O_NONBLOCK );
    for (i = 0; i < ARRAY_SIZE(options); i++)
    {
        if (options[i].level == (family == AF_INET6 ? IPPROTO_IP : IPPROTO_IPV6)) continue;
        len = sizeof(value);
        if (!getsockopt( unix_fd, options[i].level, options[i].name, value, &len ))
            setsockopt( new_fd, options[i].level, options[i].name, value, len );
    }
    set_fd_events( sock->fd, -1 );  /* the main loop has to meet the new one, sock_reselect does that */
    ret = dup2( new_fd, unix_fd );
    close( new_fd );
    if (ret == -1) return 0;
    if (sock->own_addr_len && bind( unix_fd, &sock->own_addr.addr, sock->own_addr_len )) return 0;
    return 1;
}

static int accept_into_socket( struct sock *sock, struct sock *acceptsock )
{
"""),
("""            ret = connect( unix_fd, &unix_addr.addr, unix_len );
        }

        if (ret < 0 && errno == EACCES""", """            ret = connect( unix_fd, &unix_addr.addr, unix_len );
        }
        if (ret < 0 && errno == EISCONN && sock->state == SOCK_UNCONNECTED && is_tcp_socket( sock ) &&
            silver_new_unix_socket( sock ))
            ret = connect( unix_fd, &unix_addr.addr, unix_len );

        if (ret < 0 && errno == EACCES"""),
("""        /* a connected or connecting socket can no longer be accepted into */
        allow_fd_caching( sock->fd );
""", """        /* a connected socket can no longer be accepted into, and it stays the one it is */
        if (!ret || !is_tcp_socket( sock )) allow_fd_caching( sock->fd );
"""),
("""            sock->state = SOCK_CONNECTED;
            sock->connect_time = current_time;
            sock->errors[AFD_POLL_BIT_CONNECT_ERR] = 0;
""", """            sock->state = SOCK_CONNECTED;
            sock->connect_time = current_time;
            sock->errors[AFD_POLL_BIT_CONNECT_ERR] = 0;
            allow_fd_caching( sock->fd );
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: server/sock.c: %r is there %d times, not once as silver_connect_again expects it'
                 % (old.strip().splitlines()[0], s.count(old)))
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}
# macOS says only POLLHUP for a connection that was refused (kqueue EV_EOF, poll 0x10; Linux adds POLLERR), and the server
# told that to WSAEventSelect and ConnectEx only. A select or WSAPoll that was already waiting never ended, which is every
# refusal from a server that isn't this machine. One that asked after the refusal found the stored error.
silver_late_refusal() { # <server/sock.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-late-refusal v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """            sock->state = SOCK_UNCONNECTED;
            event &= ~POLLOUT;
"""
new = old + """            /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """:
             * macOS says only POLLHUP here, the polls that wait want the error */
            if (error) event |= POLLERR;
"""
if s.count(old) != 1:
    sys.exit('ERROR: server/sock.c: the end of a failed connection is there %d times, not once as silver_late_refusal expects it'
             % s.count(old))
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s.replace(old, new))
print('applied ' + mark)
PY
}

# A request to the wineserver carries the program's own memory (a registry value, a write to a pipe, a class name). When the size
# reached into memory that isn't there, the first half was already on its way: the server waited for the rest, the thread for an
# answer, for ever, and so did every thread that needed a lock it held. What is too long to be sent in one piece is now looked at
# first, and the call gives an error, as on Windows.
silver_bad_size() { # <dlls/ntdll/unix/server.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-bad-size v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
data = 'ntdll_get_thread_data()' if 'ntdll_get_thread_data()->request_fd' in s else 'get_thread_data()'
send = 'send_request( req )' if 'send_request( req )' in s else 'send_request( data->request_fd, req )'  # Wine 11.21
edits = (
("""#include <fcntl.h>
""", """#include <fcntl.h>
#include <limits.h>
"""),
("""        for (i = 0; i < req->data_count; i++)
        {
            vec[i+1].iov_base = (void *)req->data[i].ptr;
""", """        for (i = 0; i < req->data_count; i++)
        {
            /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: a write to a pipe is all or
             * nothing only up to PIPE_BUF. jmp_buf: somebody is ready for the fault already. */
            if (to_write > PIPE_BUF && !""" + data + """->jmp_buf &&
                !virtual_check_buffer_for_read( req->data[i].ptr, req->data[i].size ))
                return STATUS_ACCESS_VIOLATION;
            vec[i+1].iov_base = (void *)req->data[i].ptr;
"""),
# nothing came back: the callers would take the request for the answer (they share the memory) and wait for a random handle
("    if ((ret = " + send + ")) return ret;\n", "    if ((ret = " + send + """))
    {
        memset( &req->u.reply, 0, sizeof(req->u.reply) );
        return ret;
    }
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: ntdll/unix/server.c: %r is not where silver_bad_size expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# Timers that the wineserver keeps wake on time, too: waitable timers, WM_TIMER, and Sleep and waits that an APC may end.
# silver_timed_waits only covers the waits a program does by itself; the server's own wait for the next timer is a kevent(),
# which macOS ends late in the same way. It now asks for a fifth less (2 ms less from 10 ms on), then waits for what is left.
silver_server_timers() { # <server/fd.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-server-timers v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
edits = (
("""static int get_next_timeout( struct timespec *ts )
{
    timeout_t ret = user_shared_data ? user_shared_data_timeout : -1;
""", """static int get_next_timeout( struct timespec *ts )
{
    timeout_t ret = user_shared_data ? user_shared_data_timeout : -1;
    timeout_t next = -1;  /* the next timer, without the regular update of the shared data */
"""),
("""            timeout_t diff = timeout->when - current_time;
            if (diff < 0) diff = 0;
            if (ret == -1 || diff < ret) ret = diff;
""", """            timeout_t diff = timeout->when - current_time;
            if (diff < 0) diff = 0;
            if (ret == -1 || diff < ret) ret = diff;
            next = diff;
"""),
("""            timeout_t diff = -timeout->when - monotonic_time;
            if (diff < 0) diff = 0;
            if (ret == -1 || diff < ret) ret = diff;
        }
    }
""", """            timeout_t diff = -timeout->when - monotonic_time;
            if (diff < 0) diff = 0;
            if (ret == -1 || diff < ret) ret = diff;
            if (next == -1 || diff < next) next = diff;
        }
    }

#ifdef __APPLE__
    /* macOS ends a kevent() late by up to a quarter of its length, 2 ms at most (timer coalescing): wake up early, the main
     * loop then waits for the rest.  Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
    if (next > 3000 && next <= 400000)
    {
        next -= next > 100000 ? 20000 : next / 5;
        if (next < ret || ret == -1) ret = next;
    }
#else
    (void)next;
#endif
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: server/fd.c: %r is not where silver_server_timers expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# The first window or window class of a program. win32u then registers the built-in classes (button, edit
# and so on) and lets the program load their cursors and uxtheme.dll, all behind a pthread_once. That needs
# the loader lock. When another thread was loading a DLL that registers a class as it starts (comctl32 does),
# it had the loader lock and waited for the pthread_once: both waited for ever, and with them every thread
# that loads a library, starts or ends. Now nobody has to wait for a thread that calls into the program: each
# thread that gets there early does these calls itself (twice does no harm), only the registering is done once.
# It also loads the two cursors once instead of the same one for each class. Newer Wine still has the bug.
silver_window_walk() { # <server/window.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-window-walk v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
edits = (
("""    struct list *ptr = list_next( &win->parent->children, &win->entry );
    return ptr ? LIST_ENTRY( ptr, struct window, entry ) : NULL;
""", """    struct list *ptr;

    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: a window that is being created
     * or destroyed is in the parent's other list, where this would never find the end */
    if (!win->is_linked) return NULL;
    ptr = list_next( &win->parent->children, &win->entry );
    return ptr ? LIST_ENTRY( ptr, struct window, entry ) : NULL;
"""),
("""    struct list *ptr = list_prev( &win->parent->children, &win->entry );
    return ptr ? LIST_ENTRY( ptr, struct window, entry ) : NULL;
""", """    struct list *ptr;

    if (!win->is_linked) return NULL;
    ptr = list_prev( &win->parent->children, &win->entry );
    return ptr ? LIST_ENTRY( ptr, struct window, entry ) : NULL;
"""),
("""    old_prev = win->is_linked ? win->entry.prev : NULL;
    list_remove( &win->entry );  /* unlink it from the previous location */
""", """    /* neither can another window go behind one that isn't in the list */
    if (previous != WINPTR_TOP && previous != WINPTR_BOTTOM && previous != WINPTR_TOPMOST && !previous->is_linked)
    {
        if (win->is_linked) return 0;
        previous = WINPTR_TOP;
    }

    old_prev = win->is_linked ? win->entry.prev : NULL;
    list_remove( &win->entry );  /* unlink it from the previous location */
    win->is_linked = 1;
"""),
("""    win->is_linked = 1;
    return old_prev != win->entry.prev;
""", """    return old_prev != win->entry.prev;
"""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: server/window.c: %r is not where silver_window_walk expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

silver_first_class() { # <dlls/win32u>
  python3 -I - "$1/class.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-first-class v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/win32u/class.c: %r is not where silver_first_class expects it' % old.strip().splitlines()[0])
    s = s.replace(old, new)

edit("""static void register_builtin( const struct builtin_class_descr *descr )
{
""", """static HCURSOR arrow_cursor, ibeam_cursor;  /* shared ones */

static void register_builtin( const struct builtin_class_descr *descr )
{
""")
edit("""    if (descr->cursor)
        class.hCursor = LoadImageW( 0, (const WCHAR *)descr->cursor, IMAGE_CURSOR,
                                    0, 0, LR_SHARED | LR_DEFAULTSIZE );
""", """    if (descr->cursor) class.hCursor = descr->cursor == IDC_IBEAM ? ibeam_cursor : arrow_cursor;
""")
edit("""    if (!NtUserRegisterClassExWOW( &class, &name, &version, &menu_name, 1, 0, NULL ) && class.hCursor)
        NtUserDestroyCursor( class.hCursor, 0 );
""", """    NtUserRegisterClassExWOW( &class, &name, &version, &menu_name, 1, 0, NULL );
""")
edit("""    ULONG ret_len, i;
    void *ret_ptr;

    /* 64-bit Windows""", """    ULONG i;

    /* 64-bit Windows""")
edit("""    register_builtin( &edit_class );
    KeUserModeCallback( NtUserInitBuiltinClasses, NULL, 0, &ret_ptr, &ret_len );
}
""", """    register_builtin( &edit_class );
}
""")
edit("""    static pthread_once_t init_once = PTHREAD_ONCE_INIT;
    pthread_once( &init_once, register_builtins );
""", """    static pthread_once_t init_once = PTHREAD_ONCE_INIT;
    static LONG done;
    ULONG ret_len;
    void *ret_ptr;

    if (ReadAcquire( &done )) return;

    /* """ + tag + """:
     * the calls into the program need the loader lock, and a thread that has it may be on its way here,
     * so no thread may wait for another one that makes them */
    if (!arrow_cursor)
        arrow_cursor = LoadImageW( 0, (const WCHAR *)IDC_ARROW, IMAGE_CURSOR, 0, 0, LR_SHARED | LR_DEFAULTSIZE );
    if (!ibeam_cursor)
        ibeam_cursor = LoadImageW( 0, (const WCHAR *)IDC_IBEAM, IMAGE_CURSOR, 0, 0, LR_SHARED | LR_DEFAULTSIZE );
    pthread_once( &init_once, register_builtins );
    KeUserModeCallback( NtUserInitBuiltinClasses, NULL, 0, &ret_ptr, &ret_len );
    WriteRelease( &done, 1 );
""")
open(path, 'w', encoding='utf-8').write(s)
print('added ' + mark)
PY
}
# Two threads that use the same font for the first time at the same moment (an edit box is enough). Both make
# a cache for it, and the one that comes second should drop its own and share the other's. Wine took the
# other's out of the list instead and freed its own, which stayed in the list: the next look through the list
# read freed memory, and the thread that crashed there kept the lock, so every later text waited for ever.
# Newer Wine still has the bug.
silver_window_leaks() { # <dlls/win32u>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-window-leaks v1'
note = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': '
edits = {
'driver.c': (
("""static void nulldrv_SetWindowIcons( HWND hwnd, HICON icon, const ICONINFO *ii, HICON icon_small, const ICONINFO *ii_small )
{
}
""", """static void nulldrv_SetWindowIcons( HWND hwnd, HICON icon, const ICONINFO *ii, HICON icon_small, const ICONINFO *ii_small )
{
    """ + note + """these bitmaps belong to the driver now,
     * and winemac doesn't have this function */
    if (icon)
    {
        NtGdiDeleteObjectApp( ii->hbmColor );
        NtGdiDeleteObjectApp( ii->hbmMask );
    }
    if (icon_small)
    {
        NtGdiDeleteObjectApp( ii_small->hbmColor );
        NtGdiDeleteObjectApp( ii_small->hbmMask );
    }
}
"""),
),
'window.c': (
("""    struct window_surface *old_surface;
    HICON icon, icon_small;
    ICONINFO ii, ii_small;
""", """    struct window_surface *old_surface, *shm_surface = NULL;
    HICON icon, icon_small;
    ICONINFO ii, ii_small;
"""),
("""        new_surface = create_shm_surface( hwnd, parent, &new_rects->visible, old_surface );
""", """        new_surface = create_shm_surface( hwnd, parent, &new_rects->visible, old_surface );
        shm_surface = new_surface;
"""),
("""                                        get_driver_window_surface( new_surface, raw_dpi ) );
        update_client_surfaces( toplevel );
    }

    return ret;
""", """                                        get_driver_window_surface( new_surface, raw_dpi ) );
        update_client_surfaces( toplevel );
    }

    """ + note + """the window has its own reference */
    if (shm_surface) window_surface_release( shm_surface );
    return ret;
"""),
),
'dce.c': (
("""    if (!bits)
    {
        ERR( "NtMapViewOfSection failed: %x\\n", status );
        return;
    }
    height = abs( params->info.bmiHeader.biHeight );
""", """    if (!bits)
    {
        ERR( "NtMapViewOfSection failed: %x\\n", status );
        return;
    }
    if (view_size < params->info.bmiHeader.biSizeImage)
    {
        """ + note + """a late message about a surface
         * that is gone, and something else has its handle now */
        NtUnmapViewOfSection( GetCurrentProcess(), bits );
        return;
    }
    height = abs( params->info.bmiHeader.biHeight );
"""),
),
}
out = {}
for name in edits:
    with open(sys.argv[1] + '/' + name, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ' ' + name)
        continue
    for old, new in edits[name]:
        if s.count(old) != 1:
            sys.exit('ERROR: win32u/%s: %r is not where silver_window_leaks expects it' % (name, old.strip().splitlines()[0]))
        s = s.replace(old, new)
    out[name] = s
for name in out:
    with open(sys.argv[1] + '/' + name, 'w', encoding='utf-8') as f:
        f.write(out[name])
    print('applied ' + mark + ' ' + name)
PY
}

silver_clipboard_leak() { # <dlls/user32/clipboard.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-clipboard-leak v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """        ret = NtUserGetClipboardData( format, &params );
        if (ret) break;
"""
new = """        ret = NtUserGetClipboardData( format, &params );
        if (ret)
        {
            /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: it was there already */
            GlobalFree( params.data );
            break;
        }
"""
if s.count(old) != 1:
    sys.exit('ERROR: user32/clipboard.c: GetClipboardData is not where silver_clipboard_leak expects it')
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s.replace(old, new))
print('applied ' + mark)
PY
}

silver_text_cache() { # <dlls/gdi32/uniscribe>
  python3 -I - "$1/usp10.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-text-cache v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """            /* Another thread won the race. Use their cache instead of ours */
            list_remove(&sc->entry);
            sc->refcount++;
            LeaveCriticalSection(&cs_script_cache);
            free(*psc);
"""
if s.count(old) != 1:
    sys.exit('ERROR: dlls/gdi32/uniscribe/usp10.c: the end of init_script_cache is not what silver_text_cache expects')
s = s.replace(old, """            ScriptCache *ours = *psc;

            /* Another thread won the race. Use their cache instead of ours (Silver Palace
             * (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: Wine removed theirs) */
            list_remove(&ours->entry);
            sc->refcount++;
            LeaveCriticalSection(&cs_script_cache);
            free(ours->otm);
            free(ours);
""")
open(path, 'w', encoding='utf-8').write(s)
print('added ' + mark)
PY
}
# WinHTTP and an answer that comes in pieces (Transfer-Encoding: chunked), when the first piece is a single
# byte: "no length yet" is ~0 in 64 bits but was compared with ~0 in 32 bits, so the length of the answer came
# out one too small, 0 for that byte. The program got an empty answer, and the connection went back to the pool
# with the rest still in it, so the next request on it failed too (ERROR_WINHTTP_INVALID_SERVER_RESPONSE).
# Newer Wine reads answers with new code that doesn't have the bug.
silver_http_chunk() { # <dlls/winhttp>
  python3 -I - "$1/request.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-http-chunk v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
for old, new in (
        ('                if (request->content_length == ~0u) request->content_length = chunk_size;\n',
         '                /* ' + tag + ': it has 64 bits */\n'
         '                if (request->content_length == ~0ull) request->content_length = chunk_size;\n'),
        ('    else if (request->content_length != ~0u)\n', '    else if (request->content_length != ~0ull)\n')):
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/winhttp/request.c: %r is not where silver_http_chunk expects it' % old.strip())
    s = s.replace(old, new)
open(path, 'w', encoding='utf-8').write(s)
print('added ' + mark)
PY
}
# Every start of Wine (wineboot, before any other program goes on) asked the network for the full name
# of this Mac. On a Mac whose name is not in /etc/hosts that question can take 5 seconds (the same as
# Java's getLocalHost), so the launcher and the game started that much later. Now it
# is asked once and then only after the Mac was renamed, and the question gets half a second. Newer Wine asks
# differently for the same reason (bug 60322).
silver_boot_name() { # <programs/wineboot>
  python3 -I - "$1/wineboot.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-boot-name v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: programs/wineboot/wineboot.c: %r is not where silver_boot_name expects it' % old.strip().splitlines()[0])
    s = s.replace(old, new)

# CrossOver looks for a missing name here, plain Wine does not
s = s.replace('else if (res->ai_canonname && strcasecmp( res->ai_canonname, "localhost" ) != 0)',
              'else if (strcasecmp( res->ai_canonname, "localhost" ) != 0)')
edit('''static void create_computer_name_keys(void)
{
    struct addrinfo hints = {0}, *res;
    char *dot, buffer[256], *name = buffer;
    HKEY key, subkey;

    if (gethostname( buffer, sizeof(buffer) )) return;
    hints.ai_flags = AI_CANONNAME;
    if (getaddrinfo( buffer, NULL, &hints, &res ) != 0)
        res = NULL;
    else if (strcasecmp( res->ai_canonname, "localhost" ) != 0)
        name = res->ai_canonname;
    dot = strchr( name, '.' );
    if (dot) *dot++ = 0;
    else dot = name + strlen(name);
    SetComputerNameExA( ComputerNamePhysicalDnsDomain, dot );
    SetComputerNameExA( ComputerNamePhysicalDnsHostname, name );
    if (res) freeaddrinfo( res );
''', '''/* ''' + tag + ''':
 * the full name of this Mac can take the system 5 s to find. It is asked for on a thread that may
 * be left behind, so the names are static, and only when this Mac has another name than the last
 * time (SilverHostName); the names stored then stay as they are. */
static char host_name[256], canonical_name[256];

static DWORD WINAPI canonical_name_thread( void *arg )
{
    struct addrinfo hints = { .ai_flags = AI_CANONNAME }, *res;

    if (getaddrinfo( host_name, NULL, &hints, &res )) return FALSE;
    if (res->ai_canonname) lstrcpynA( canonical_name, res->ai_canonname, sizeof(canonical_name) );
    freeaddrinfo( res );
    return *canonical_name && strcasecmp( canonical_name, "localhost" );
}

static BOOL find_canonical_name(void)
{
    DWORD found = FALSE;
    HANDLE thread = CreateThread( NULL, 0, canonical_name_thread, NULL, 0, NULL );

    if (!thread) return FALSE;
    if (WaitForSingleObject( thread, 500 ) || !GetExitCodeThread( thread, &found )) found = FALSE;
    CloseHandle( thread );
    return found;
}

static void create_computer_name_keys(void)
{
    static const char tcpip_key[] = "System\\\\CurrentControlSet\\\\Services\\\\Tcpip\\\\Parameters";
    char *dot, buffer[256] = "";
    DWORD len = sizeof(buffer);
    HKEY key, subkey;

    if (gethostname( host_name, sizeof(host_name) )) return;
    if (RegGetValueA( HKEY_LOCAL_MACHINE, tcpip_key, "SilverHostName", RRF_RT_REG_SZ, NULL, buffer, &len ) ||
        strcmp( buffer, host_name ))
    {
        strcpy( buffer, find_canonical_name() ? canonical_name : host_name );
        dot = strchr( buffer, '.' );
        if (dot) *dot++ = 0;
        else dot = buffer + strlen(buffer);
        SetComputerNameExA( ComputerNamePhysicalDnsDomain, dot );
        SetComputerNameExA( ComputerNamePhysicalDnsHostname, buffer );
        RegSetKeyValueA( HKEY_LOCAL_MACHINE, tcpip_key, "SilverHostName", REG_SZ, host_name, strlen(host_name) + 1 );
    }
''')
open(path, 'w', encoding='utf-8').write(s)
print('added ' + mark)
PY
}
# TerminateThread on a thread inside ntdll's Unix side could leave a lock taken for ever, after which
# the process hung or, once macOS gave the dead thread's port name to a new thread, os_unfair_lock
# trapped (illegal instruction) and CreateThread, ReadFile and other calls failed with 0xC000001D.
# p7.exe (threads in RegNotifyChangeKeyValue or overlapped pipe I/O killed in a loop) hung or failed in
# nearly every run, sp16-beta3 included; r7.exe w in 1 of 3. Three holes, all closed now:
# - malloc, calloc, realloc, free and strdup called by ntdll count as holding a lock
#   (silver-kill-in-section), so a kill there takes effect as soon as the call returns;
# - mutex_lock counts the lock before it takes it, not after (a kill in between left it taken);
# - msync's shared memory page lock is an ntdll mutex in an uninterrupted section, not an
#   os_unfair_lock, and a kill that finds a thread suspended inside an ntdll lock waits for the unlock.
silver_kill_in_libc() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-kill-in-libc v1'
names = ('msync.c', 'server.c', 'unix_private.h')
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in names}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: the Wine source has only part of ' + mark + ': run fetch for a new tree')
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */'
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: %s: %r is not where silver_kill_in_libc expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('msync.c', '''static os_unfair_lock shm_addrs_lock = OS_UNFAIR_LOCK_INIT;
''', '''/* an ntdll mutex, not an os_unfair_lock: a thread killed while it holds it ends when it lets go */
static pthread_mutex_t shm_addrs_mutex = PTHREAD_MUTEX_INITIALIZER;  ''' + tag + '''
''')
edit('msync.c', '''    void *addr;

    os_unfair_lock_lock( &shm_addrs_lock );
''', '''    void *addr;
    sigset_t sigset;

    server_enter_uninterrupted_section( &shm_addrs_mutex, &sigset );
''')
edit('msync.c', '''    os_unfair_lock_unlock( &shm_addrs_lock );
    return addr;
''', '''    server_leave_uninterrupted_section( &shm_addrs_mutex, &sigset );
    return addr;
''')
edit('server.c', '''                if (silver_futex_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;
                abort_thread( reply.signaled );
''', '''                if (silver_futex_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;
                /* killed while suspended holding an ntdll lock: it ends when it lets go */
                if (silver_section_doom()) return STATUS_THREAD_IS_TERMINATING;  ''' + tag + '''
                abort_thread( reply.signaled );
''')
edit('unix_private.h', '''    if (process_exiting) return;
    pthread_mutex_lock( mutex );
    if ((data = silver_lock_data())) data->silver_locks++;
}''', '''    if (process_exiting) return;
    /* counted before it is taken: a kill between taking it and counting it left it taken for ever */
    if ((data = silver_lock_data())) data->silver_locks++;  ''' + tag + '''
    pthread_mutex_lock( mutex );
}''')
edit('unix_private.h', '''        abort_thread( 0 );  /* killed while it held a lock: it holds none any more */
}
''', '''        abort_thread( 0 );  /* killed while it held a lock: it holds none any more */
}

''' + tag + '''
/* the allocator's lock counts as an ntdll lock: a thread killed in malloc or free ends right after */
extern void *silver_malloc( size_t size );
extern void *silver_calloc( size_t count, size_t size );
extern void *silver_realloc( void *ptr, size_t size );
extern void silver_free( void *ptr );
extern char *silver_strdup( const char *str );
#define malloc(size) silver_malloc(size)
#define calloc(count, size) silver_calloc(count, size)
#define realloc(ptr, size) silver_realloc(ptr, size)
#define free(ptr) silver_free(ptr)
#define strdup(str) silver_strdup(str)
''')
edit('server.c', '''/***********************************************************************
 *           server_protocol_error
 */''', ''' ''' + tag + '''
static inline struct ntdll_thread_data *silver_alloc_enter(void)
{
    struct ntdll_thread_data *data = silver_lock_data();
    if (data) data->silver_locks++;
    return data;
}

static inline void silver_alloc_leave( struct ntdll_thread_data *data )
{
    if (data && data->silver_locks > 0 && !--data->silver_locks && data->silver_doomed == 1)
    {
        data->silver_doomed = 2;  /* once: frees on the way out must not end it again */
        abort_thread( 0 );
    }
}

void *silver_malloc( size_t size )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    void *ret = (malloc)( size );
    silver_alloc_leave( data );
    return ret;
}

void *silver_calloc( size_t count, size_t size )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    void *ret = (calloc)( count, size );
    silver_alloc_leave( data );
    return ret;
}

void *silver_realloc( void *ptr, size_t size )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    void *ret = (realloc)( ptr, size );
    silver_alloc_leave( data );
    return ret;
}

void silver_free( void *ptr )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    (free)( ptr );
    silver_alloc_leave( data );
}

char *silver_strdup( const char *str )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    char *ret = (strdup)( str );
    silver_alloc_leave( data );
    return ret;
}

/***********************************************************************
 *           server_protocol_error
 */''')
for n in names:
    open(d + '/' + n, 'w', encoding='utf-8').write(files[n])
print('applied ' + mark)
PY
}

# A thread killed (TerminateThread) while win32u.so held one of its pthread locks (the GDI lock,
# the user lock, the font lock ...) or was inside malloc left that lock taken for ever: every other
# thread that drew, made a DC or touched a window hung. g7.exe (memory-DC drawing threads killed
# every 1-3 ms) hung within 1-3 rounds, 12 runs of 12. win32u.so now counts those locks and
# allocations with ntdll's lock counter (silver-kill-in-section), so the kill takes effect at the
# unlock; ntdll.so exports the counted allocator and silver_unix_lock_enter/leave for it.
# gdi32's DeleteObject also took a lock on every call (obj_map_cs, for metafile DCs that want delete
# notices); it now skips it until the first metafile DC asks. gs7.exe: same metafile records and
# pixels as before, 8 + 2 threads of object and metafile churn clean on both archs.
silver_kill_in_win32u() { # <.>
  python3 -I - "$1" <<'PY'
import sys
src = sys.argv[1]
mark = 'silver-kill-in-win32u v1'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
def edit(path, old, new):
    p = src + '/' + path
    s = open(p).read()
    if mark in s and (old not in s or new in s): return
    if s.count(old) != 1: sys.exit('ERROR silver_kill_in_win32u: anchor not found once in ' + path)
    open(p, 'w').write(s.replace(old, new))
# ntdll.so: let win32u.so use the counted allocator and lock counter
for fn in ('void *silver_malloc( size_t size )', 'void *silver_calloc( size_t count, size_t size )',
           'void *silver_realloc( void *ptr, size_t size )', 'void silver_free( void *ptr )', 'char *silver_strdup( const char *str )'):
    edit('dlls/ntdll/unix/server.c', '\n' + fn + '\n', '\nDECLSPEC_EXPORT ' + fn + '\n')
edit('dlls/ntdll/unix/server.c', '''char *silver_strdup( const char *str )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    char *ret = (strdup)( str );
    silver_alloc_leave( data );
    return ret;
}
''', '''char *silver_strdup( const char *str )
{
    struct ntdll_thread_data *data = silver_alloc_enter();
    char *ret = (strdup)( str );
    silver_alloc_leave( data );
    return ret;
}

/* ''' + tag + ''': win32u.so counts its own locks here, so a thread killed while it holds one ends when it lets go */
DECLSPEC_EXPORT void silver_unix_lock_enter(void)
{
    silver_alloc_enter();
}

DECLSPEC_EXPORT void silver_unix_lock_leave(void)
{
    silver_alloc_leave( silver_lock_data() );
}
''')
# win32u.so: route its allocations and pthread locks through the counter (defined before any struct, so member names stay consistent)
edit('dlls/win32u/win32u_private.h', '''#include <stdarg.h>
#include <stdlib.h>
#include "windef.h"
''', '''#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>

/* ''' + tag + ''': a thread killed while win32u held the GDI or user lock, or was inside malloc,
 * left that lock taken for ever and every other thread that drew or touched a window hung */
extern void *silver_malloc( size_t size );
extern void *silver_calloc( size_t count, size_t size );
extern void *silver_realloc( void *ptr, size_t size );
extern void silver_free( void *ptr );
extern char *silver_strdup( const char *str );
extern void silver_unix_lock_enter(void);
extern void silver_unix_lock_leave(void);
static inline int silver_pthread_mutex_lock( pthread_mutex_t *m ) { silver_unix_lock_enter(); return pthread_mutex_lock( m ); }
static inline int silver_pthread_mutex_unlock( pthread_mutex_t *m ) { int r = pthread_mutex_unlock( m ); silver_unix_lock_leave(); return r; }
static inline int silver_pthread_rwlock_rdlock( pthread_rwlock_t *l ) { silver_unix_lock_enter(); return pthread_rwlock_rdlock( l ); }
static inline int silver_pthread_rwlock_wrlock( pthread_rwlock_t *l ) { silver_unix_lock_enter(); return pthread_rwlock_wrlock( l ); }
static inline int silver_pthread_rwlock_unlock( pthread_rwlock_t *l ) { int r = pthread_rwlock_unlock( l ); silver_unix_lock_leave(); return r; }
#define malloc silver_malloc
#define calloc silver_calloc
#define realloc silver_realloc
#define free silver_free
#define strdup silver_strdup
#define pthread_mutex_lock silver_pthread_mutex_lock
#define pthread_mutex_unlock silver_pthread_mutex_unlock
#define pthread_rwlock_rdlock silver_pthread_rwlock_rdlock
#define pthread_rwlock_wrlock silver_pthread_rwlock_wrlock
#define pthread_rwlock_unlock silver_pthread_rwlock_unlock

#include "windef.h"
''')
# gdi32 (PE): DeleteObject took obj_map_cs every time, so a thread killed inside it blocked every later DeleteObject;
# the map only has entries once a metafile DC asked for delete notices, so skip the lock until then
edit('dlls/gdi32/objects.c', '''static CRITICAL_SECTION obj_map_cs = { &obj_map_debug, -1, 0, 0, 0, 0 };
''', '''static CRITICAL_SECTION obj_map_cs = { &obj_map_debug, -1, 0, 0, 0, 0 };
static LONG obj_map_used;  /* ''' + tag + ''': set once the first DC asks for delete notices */
''')
edit('dlls/gdi32/objects.c', '''    EnterCriticalSection( &obj_map_cs );

    if ((entry = wine_rb_get( &obj_map, obj )))
    {
        struct obj_map_entry *obj_entry = WINE_RB_ENTRY_VALUE( entry, struct obj_map_entry, entry );
        wine_rb_remove( &obj_map, entry );
        hdc_list = obj_entry->list;
        HeapFree( GetProcessHeap(), 0, obj_entry );
    }

    LeaveCriticalSection( &obj_map_cs );
''', '''    if (ReadNoFence( &obj_map_used ))  /* ''' + tag + ''' */
    {
    EnterCriticalSection( &obj_map_cs );

    if ((entry = wine_rb_get( &obj_map, obj )))
    {
        struct obj_map_entry *obj_entry = WINE_RB_ENTRY_VALUE( entry, struct obj_map_entry, entry );
        wine_rb_remove( &obj_map, entry );
        hdc_list = obj_entry->list;
        HeapFree( GetProcessHeap(), 0, obj_entry );
    }

    LeaveCriticalSection( &obj_map_cs );
    }
''')
edit('dlls/gdi32/objects.c', '''    TRACE( "obj %p hdc %p\\n", obj, hdc );

    EnterCriticalSection( &obj_map_cs );
    if (!is_stock_object( obj ) && (entry = handle_entry( obj )))
''', '''    TRACE( "obj %p hdc %p\\n", obj, hdc );

    InterlockedExchange( &obj_map_used, 1 );  /* ''' + tag + ''' */
    EnterCriticalSection( &obj_map_cs );
    if (!is_stock_object( obj ) && (entry = handle_entry( obj )))
''')
print('silver_kill_in_win32u: done')
PY
}

# CrossOver's 32-bit-bottle check in wow64 looked up WINEWOW6432BPREFIXMODE on every 32-bit file
# call, which takes the 64-bit PEB lock; a 32-bit thread killed in there left the lock taken and
# every later 32-bit file call hung (mkill.exe n, i686: 7 of 7). The variable is read once now.
silver_wow64_redirect_env() { # <.>
  python3 -I - "$1" <<'PY'
import sys
src = sys.argv[1]
mark = 'silver-wow64-redirect-env v1'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
p = src + '/dlls/wow64/file.c'
s = open(p).read()
old = '''    /* CW HACK 20810: disable FS redirection when 32-bit-only bottle is being used */
    {
        UNICODE_STRING val_str, name_str = RTL_CONSTANT_STRING( L"WINEWOW6432BPREFIXMODE" );

        val_str.MaximumLength = 0;
        if (RtlQueryEnvironmentVariable_U( NULL, &name_str, &val_str ) != STATUS_VARIABLE_NOT_FOUND)
            return FALSE;
    }
'''
new = '''    /* CW HACK 20810: disable FS redirection when 32-bit-only bottle is being used */
    {
        /* ''' + tag + ''': look the variable up once; every 32-bit file call took the PEB lock
         * here, so a 32-bit thread killed inside one left it taken and all later file calls hung */
        static LONG bprefix_mode = -1;
        LONG mode = ReadNoFence( &bprefix_mode );
        if (mode < 0)
        {
            UNICODE_STRING val_str, name_str = RTL_CONSTANT_STRING( L"WINEWOW6432BPREFIXMODE" );

            val_str.MaximumLength = 0;
            mode = RtlQueryEnvironmentVariable_U( NULL, &name_str, &val_str ) != STATUS_VARIABLE_NOT_FOUND;
            WriteNoFence( &bprefix_mode, mode );
        }
        if (mode) return FALSE;
    }
'''
if mark in s: print('silver_wow64_redirect_env: already'); sys.exit(0)
if s.count(old) != 1: sys.exit('ERROR silver_wow64_redirect_env: anchor not found once in dlls/wow64/file.c')
open(p, 'w').write(s.replace(old, new))
print('silver_wow64_redirect_env: done')
PY
}

# A thread killed while it was starting up (LdrInitializeThunk sending DLL_THREAD_ATTACH, often
# inside the process heap) left the loader lock taken: no thread could start or end after it
# (mkill.exe n: 0 of 14 with probes stuck in loader_section). While a new thread holds the loader
# lock, byte 2 of TEB->ReservedForCodeCoverage is set; a kill then only marks it, its server calls
# fail at once, and it ends itself right after the unlock (and the futex kill waits for that too).
silver_kill_in_thread_init() { # <.>
  python3 -I - "$1" <<'PY'
import sys
src = sys.argv[1]
mark = 'silver-kill-in-thread-init v1'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
done = {}
def edit(path, old, new):
    p = src + '/' + path
    s = open(p).read()
    if done.setdefault(path, mark in s): return   # the late patches change these lines again, so only the mark counts
    if s.count(old) != 1: sys.exit('ERROR silver_kill_in_thread_init: anchor not found once in ' + path)
    open(p, 'w').write(s.replace(old, new))
# PE ntdll: a new thread holds the loader lock while it sends DLL_THREAD_ATTACH; byte 2 of
# TEB->ReservedForCodeCoverage says so (bytes 0 and 1 belong to silver-futex-kill v2)
edit('dlls/ntdll/loader.c', '''static RTL_CRITICAL_SECTION loader_section = { &critsect_debug, -1, 0, 0, 0, 0 };
''', '''static RTL_CRITICAL_SECTION loader_section = { &critsect_debug, -1, 0, 0, 0, 0 };

/* ''' + tag + ''': a thread killed while it started up held the loader lock (and often
 * the process heap lock) for ever, and no thread could start or end after it. While a new thread
 * holds the loader lock, byte 2 of TEB->ReservedForCodeCoverage is set (bytes 0 and 1 belong to
 * silver-futex-kill v2); a kill then only sets byte 1 and the thread ends itself after the unlock. */
static inline volatile BYTE *silver_init_flags(void)
{
    return (volatile BYTE *)&NtCurrentTeb()->ReservedForCodeCoverage;
}

static void silver_init_unlock(void)
{
    BYTE held = silver_init_flags()[2];

    RtlLeaveCriticalSection( &loader_section );
    __asm__ __volatile__( "" ::: "memory" );
    silver_init_flags()[2] = 0;
    __asm__ __volatile__( "" ::: "memory" );
    if (held && silver_init_flags()[1]) NtTerminateThread( NtCurrentThread(), 0 );
}
''')
edit('dlls/ntdll/loader.c', '''    RtlEnterCriticalSection( &loader_section );

    if (!imports_fixup_done)
''', '''    /* a new thread, marked before it takes the lock (a kill while it waits for it waits too): ''' + tag + ''' */
    if (imports_fixup_done) silver_init_flags()[2] = 1;
    __asm__ __volatile__( "" ::: "memory" );
    RtlEnterCriticalSection( &loader_section );

    if (!imports_fixup_done)
''')
edit('dlls/ntdll/loader.c', '''    RtlLeaveCriticalSection( &loader_section );
    pWow64LdrpInitialize( context );
''', '''    silver_init_unlock();  /* a 32-bit thread never comes back here: ''' + tag + ''' */
    pWow64LdrpInitialize( context );
''')
edit('dlls/ntdll/loader.c', '''        if (NtCurrentTeb()->SkipThreadAttach)
        {
            RtlLeaveCriticalSection( &loader_section );
            return;
        }
''', '''        if (NtCurrentTeb()->SkipThreadAttach)
        {
            silver_init_unlock();  /* ''' + tag + ''' */
            return;
        }
''')
edit('dlls/ntdll/loader.c', '''        if ((status = alloc_thread_tls()) != STATUS_SUCCESS)
            NtTerminateThread( GetCurrentThread(), status );
        thread_attach();
        if (wm->ldr.TlsIndex == -1) call_tls_callbacks( wm->ldr.DllBase, DLL_THREAD_ATTACH );
    }

    RtlLeaveCriticalSection( &loader_section );
}
''', '''        if ((status = alloc_thread_tls()) != STATUS_SUCCESS)
        {
            silver_init_flags()[2] = 0;  /* ''' + tag + ''' */
            NtTerminateThread( GetCurrentThread(), status );
        }
        thread_attach();
        if (wm->ldr.TlsIndex == -1) call_tls_callbacks( wm->ldr.DllBase, DLL_THREAD_ATTACH );
        silver_init_unlock();  /* ''' + tag + ''' */
        return;
    }

    RtlLeaveCriticalSection( &loader_section );
}
''')
# unix: defer the kill while byte 2 is set (in user mode or in a system call), fail its server calls meanwhile
edit('dlls/ntdll/unix/server.c', '''/***********************************************************************
 *              wait_select_reply
''', '''/* ''' + tag + ''': the thread is starting up and holds the PE loader lock (byte 2, set by
 * LdrInitializeThunk in its 64-bit or 32-bit TEB): mark it to end itself once it lets go */
static volatile BYTE *silver_init_flags( TEB *teb )
{
    volatile BYTE *flags = (volatile BYTE *)&teb->ReservedForCodeCoverage;
    WOW_TEB *wow_teb = get_wow_teb( teb );

    if (flags[2]) return flags;
    if (wow_teb && ((volatile BYTE *)&wow_teb->ReservedForCodeCoverage)[2]) return (volatile BYTE *)&wow_teb->ReservedForCodeCoverage;
    return NULL;
}

BOOL silver_init_doom( TEB *teb )
{
    volatile BYTE *flags = silver_init_flags( teb );

    if (!flags) return FALSE;
    flags[1] = 1;
    return TRUE;
}

static BOOL silver_init_doomed( TEB *teb )
{
    volatile BYTE *flags = silver_init_flags( teb );
    return flags && flags[1];
}

/***********************************************************************
 *              wait_select_reply
''')
edit('dlls/ntdll/unix/server.c', '''                if (silver_futex_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;
''', '''                if (silver_init_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;  /* ''' + tag + ''' */
                if (silver_futex_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;
''')
edit('dlls/ntdll/unix/server.c', '''    if (data && data->silver_doomed) return STATUS_THREAD_IS_TERMINATING;  /* its pipe is gone */
''', '''    if (data && data->silver_doomed) return STATUS_THREAD_IS_TERMINATING;  /* its pipe is gone */
    if (silver_init_doomed( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;  /* ''' + tag + ''' */
''')
edit('dlls/ntdll/unix/server.c', '''    if (errno == EPIPE)
    {
        if (silver_section_doom()) return STATUS_THREAD_IS_TERMINATING;
''', '''    if (errno == EPIPE)
    {
        if (silver_init_doom( NtCurrentTeb() )) return STATUS_THREAD_IS_TERMINATING;  /* ''' + tag + ''' */
        if (silver_section_doom()) return STATUS_THREAD_IS_TERMINATING;
''')
edit('dlls/ntdll/unix/server.c', '''    if (silver_section_doom()) return FALSE;
    /* the server closed the connection; time to die... */
''', '''    if (silver_init_doom( NtCurrentTeb() )) return FALSE;  /* ''' + tag + ''' */
    if (silver_section_doom()) return FALSE;
    /* the server closed the connection; time to die... */
''')
edit('dlls/ntdll/unix/signal_x86_64.c', '''    if (silver_section_doom()) return;  /* holds an ntdll lock: ends when it lets go (silver-kill-in-section v3) */
''', '''    if (silver_init_doom( NtCurrentTeb() )) return;  /* starting up, holds the loader lock (''' + tag + ''') */
    if (silver_section_doom()) return;  /* holds an ntdll lock: ends when it lets go (silver-kill-in-section v3) */
''')
edit('dlls/ntdll/unix/signal_x86_64.c', '''extern BOOL silver_futex_doom( TEB *teb );''', '''extern BOOL silver_init_doom( TEB *teb );  /* ''' + tag + ''', in server.c */
extern BOOL silver_futex_doom( TEB *teb );''')
edit('dlls/ntdll/unix/server.c', '''/***********************************************************************
 *           server_protocol_error
''', '''BOOL silver_init_doom( TEB *teb );  /* ''' + tag + ''' */
static BOOL silver_init_doomed( TEB *teb );

/***********************************************************************
 *           server_protocol_error
''')
edit('dlls/ntdll/sync.c', '''static void silver_futex_doom_check(void)
{
    if (silver_futex_doomed()) NtTerminateThread( NtCurrentThread(), 0 );
}
''', '''static void silver_futex_doom_check(void)
{
    /* ''' + tag + ''': a thread that is starting up still holds the loader lock; it ends when it lets go of that */
    if (silver_futex_doomed() && !silver_futex_flags()[2]) NtTerminateThread( NtCurrentThread(), 0 );
}
''')
print('silver_kill_in_thread_init: done')
PY
}

# On macOS setjmp/longjmp save and restore the signal mask with sigprocmask, and sigprocmask there sets the mask
# of every thread of the process, not just the caller (longjmp-mask-macos.c: thread A's SIGUSR1 goes blocked when
# thread B jumps back, also under Rosetta). The unix-side __TRY saves its place with setjmp and the segv handler
# returns there through longjmp, so every fault caught by a __TRY (win32u's font and dib code, virtual.c's buffer
# checks, a bad pointer from the program) reset the mask of all threads, also of threads inside a server call or a
# kill-deferred section with signals blocked. try-fault-suspend (a faulting AddFontMemResourceEx in one thread,
# server calls in a second, suspends of the second in a third): 32-bit hung 3 of 6, 64-bit server calls starved.
# _setjmp/_longjmp leave the mask alone; the handler already returns through sigreturn, which puts back the mask
# the thread had at the fault.
silver_try_nomask() { # <.>
  python3 -I - "$1" <<'PY'
import sys
src = sys.argv[1]
mark = 'silver-try-nomask v1'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
edits = [
  ('include/wine/unixlib.h',
   '''NTSYSAPI void ntdll_set_exception_jmp_buf( jmp_buf jmp );
''',
   '''/* ''' + tag + ''': __TRY uses _setjmp and the signal handler returns with _longjmp.
 * On macOS setjmp/longjmp save and restore the signal mask with sigprocmask, which sets
 * the mask of every thread of the process, so each caught fault let signals into other
 * threads' server calls and blocked sections. */
NTSYSAPI void ntdll_set_exception_jmp_buf( jmp_buf jmp );
'''),
  ('include/wine/unixlib.h',
   '''             if (setjmp( __jmp )) { \\
''',
   '''             if (_setjmp( __jmp )) { \\
'''),
  ('dlls/ntdll/unix/signal_x86_64.c',
   '''        RIP_sig(sigcontext) = (ULONG_PTR)longjmp;
''',
   '''        RIP_sig(sigcontext) = (ULONG_PTR)_longjmp;  /* see __TRY in wine/unixlib.h: ''' + tag + ''' */
'''),
  ('dlls/ntdll/unix/signal_i386.c',
   '''        EIP_sig(sigcontext) = (DWORD)longjmp;
''',
   '''        EIP_sig(sigcontext) = (DWORD)_longjmp;  /* see __TRY in wine/unixlib.h: ''' + tag + ''' */
'''),
]
done = 0
for path, old, new in edits:
    p = src + '/' + path
    s = open(p).read()
    if new in s: continue
    if s.count(old) != 1: sys.exit('ERROR silver_try_nomask: anchor not found once in ' + path)
    open(p, 'w').write(s.replace(old, new)); done += 1
print('silver_try_nomask: ' + ('done' if done else 'already'))
PY
}

# A thread killed while winemac.so held one of its pthread locks (device_data_mutex is taken for every new memory DC,
# also win_data_mutex, the cursor cache and keyboard layout locks) or was inside malloc left that lock taken for ever:
# every later CreateCompatibleDC hung. gdi-kill-probe (GDI threads on memory DCs killed every 1-3 ms until 18000 kills)
# hung with silver-kill-in-win32u alone. winemac.so now counts those locks and allocations with ntdll's lock counter
# like win32u.so does, so the kill takes effect at the unlock. Only the C side; the Cocoa side is not touched.
silver_kill_in_winemac() { # <.>
  python3 -I - "$1" <<'PY'
import sys
src = sys.argv[1]
mark = 'silver-kill-in-winemac v1'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
path = 'dlls/winemac.drv/macdrv.h'
old = '''#include "macdrv_cocoa.h"

#include "ntstatus.h"
'''
new = '''#include "macdrv_cocoa.h"

#include <stdlib.h>
#include <string.h>
#include <pthread.h>

/* ''' + tag + ''': a thread killed while winemac held one of its locks (device_data_mutex for
 * every new memory DC) or was inside malloc left it taken for ever and every later
 * CreateCompatibleDC hung; count them with ntdll's lock counter like win32u does */
extern void *silver_malloc( size_t size );
extern void *silver_calloc( size_t count, size_t size );
extern void *silver_realloc( void *ptr, size_t size );
extern void silver_free( void *ptr );
extern char *silver_strdup( const char *str );
extern void silver_unix_lock_enter(void);
extern void silver_unix_lock_leave(void);
static inline int silver_pthread_mutex_lock( pthread_mutex_t *m ) { silver_unix_lock_enter(); return pthread_mutex_lock( m ); }
static inline int silver_pthread_mutex_unlock( pthread_mutex_t *m ) { int r = pthread_mutex_unlock( m ); silver_unix_lock_leave(); return r; }
#define malloc silver_malloc
#define calloc silver_calloc
#define realloc silver_realloc
#define free silver_free
#define strdup silver_strdup
#define pthread_mutex_lock silver_pthread_mutex_lock
#define pthread_mutex_unlock silver_pthread_mutex_unlock

#include "ntstatus.h"
'''
p = src + '/' + path
s = open(p).read()
if new in s: print('silver_kill_in_winemac: already'); sys.exit(0)
if s.count(old) != 1: sys.exit('ERROR silver_kill_in_winemac: anchor not found once in ' + path)
open(p, 'w').write(s.replace(old, new))
print('silver_kill_in_winemac: done')
PY
}

# A path longer than the Mac allows (1024 bytes in UTF-8, so about 340 Korean characters) made
# CreateDirectoryW and CreateFileW fail with ERROR_GEN_FAILURE (31) and wineserver logged "can't
# map error: File name too long". ENAMETOOLONG now maps to STATUS_NAME_TOO_LONG, which programs see
# as ERROR_FILENAME_EXCED_RANGE (206), as Windows reports a path that is too long.
# One name in a path longer than the Mac's 255 bytes (86 Korean characters and up) was cut to 255
# bytes without a word, so two such names that differ only after the 85th character were one file:
# the second CreateDirectoryW gave 183, CreateFileW CREATE_NEW 80, MoveFileW 183 (n6.exe, both
# archs). The strict name conversion now fails when the name does not fit, and a new name that does
# not fit gives STATUS_NAME_TOO_LONG (206); names of up to 255 bytes work as before.
silver_name_too_long() { # <.>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-name-too-long v2'
names = ('server/file.c', 'dlls/ntdll/unix/file.c', 'dlls/ntdll/unix/env.c')
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in names}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: the Wine source has only part of ' + mark + ': run fetch for a new tree')
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */'
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: %s: %r is not where silver_name_too_long expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('server/file.c', '''    case ELOOP:     set_error( STATUS_REPARSE_POINT_NOT_RESOLVED ); break;
#ifdef EOVERFLOW
    case EOVERFLOW: set_error( STATUS_INVALID_PARAMETER ); break;
#endif
    default:
        perror("wineserver: file_set_error() can't map error");''', '''    case ELOOP:     set_error( STATUS_REPARSE_POINT_NOT_RESOLVED ); break;
#ifdef EOVERFLOW
    case EOVERFLOW: set_error( STATUS_INVALID_PARAMETER ); break;
#endif
    case ENAMETOOLONG: set_error( STATUS_NAME_TOO_LONG ); break;  ''' + tag + '''
    default:
        perror("wineserver: file_set_error() can't map error");''')
edit('dlls/ntdll/unix/file.c', '''    case ELOOP:     return STATUS_REPARSE_POINT_NOT_RESOLVED;
#ifdef ETIME /* Missing on FreeBSD */''', '''    case ELOOP:     return STATUS_REPARSE_POINT_NOT_RESOLVED;
    case ENAMETOOLONG: return STATUS_NAME_TOO_LONG;  ''' + tag + '''
#ifdef ETIME /* Missing on FreeBSD */''')
edit('dlls/ntdll/unix/env.c', '''        NTSTATUS status = utf8_wcstombs( dst, dstlen, &reslen, src, srclen );
        if (strict && status == STATUS_SOME_NOT_MAPPED) return -1;
''', '''        NTSTATUS status = utf8_wcstombs( dst, dstlen, &reslen, src, srclen );
        if (strict && status == STATUS_SOME_NOT_MAPPED) return -1;
        if (strict && status == STATUS_BUFFER_TOO_SMALL) return -1;  /* a cut name is another name */  ''' + tag + '''
''')
edit('dlls/ntdll/unix/file.c', '''                    ret = ntdll_wcstoumbs( name, end - name, unix_name + pos + 1, MAX_DIR_ENTRY_LEN + 1, TRUE );
                    if (ret > 0 && ret <= MAX_DIR_ENTRY_LEN)
                    {
                        unix_name[pos] = '/';
                        pos += ret + 1;
                        if (end < next) unix_name[pos++] = '/';
                        unix_name[pos] = 0;
                        status = STATUS_NO_SUCH_FILE;
                        break;
                    }
''', '''                    ret = ntdll_wcstoumbs( name, end - name, unix_name + pos + 1, MAX_DIR_ENTRY_LEN + 1, TRUE );
                    if (ret > 0 && ret <= MAX_DIR_ENTRY_LEN)
                    {
                        unix_name[pos] = '/';
                        pos += ret + 1;
                        if (end < next) unix_name[pos++] = '/';
                        unix_name[pos] = 0;
                        status = STATUS_NO_SUCH_FILE;
                        break;
                    }
                    if (ret < 0)  ''' + tag + '''
                    {
                        /* a new name longer than the Mac's 255 bytes can't be made */
                        char longer[MAX_DIR_ENTRY_LEN + 4];
                        if (ntdll_wcstoumbs( name, end - name, longer, sizeof(longer), FALSE ) > MAX_DIR_ENTRY_LEN)
                        {
                            status = STATUS_NAME_TOO_LONG;
                            break;
                        }
                    }
''')
for n in names:
    open(d + '/' + n, 'w', encoding='utf-8').write(files[n])
print('applied ' + mark)
PY
}
# This script's own source edits, "function path|line for SOURCES.txt": the patch step runs each
# function on its path in the Wine source, and the package's SOURCES.txt lists the second column.
# A view mapped without write access is a MAP_SHARED mapping of the file on macOS (map_file_into_view: a read-only
# MAP_PRIVATE mapping need not show later changes of the file there). Setting such a view to PAGE_WRITECOPY or
# PAGE_EXECUTE_WRITECOPY, as WriteProcessMemory does for an executable view, changed only the page protection, so the
# write went into the file and every other view of the section (sp16, s4-r9 writecopy test: 12 of 52 checks failed
# on both archs, 11 of them leaks), and on a file opened read-only VirtualProtect failed. From athei/wine df1277f66d3c (lgpl-2.1-or-later):
# the pages get a private copy-on-write mapping first (mach_vm_protect with VM_PROT_COPY), only the pages asked for,
# so the rest of the view still follows the file. WINE_SILVER_WRITECOPY_PRIVATE=0 turns it off.
silver_writecopy_private() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/virtual.c'
mark = 'silver-writecopy-private v1'
tag = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark
s = open(path).read()
if mark in s:
    print('silver_writecopy_private: already'); sys.exit(0)
edits = [
  ('''/***********************************************************************
 *           set_protection
 *
 * Set page protections on a range of pages
 */
''',
   '''/***********************************************************************
 *           make_pages_private
 *
 * ''' + tag + ''', from athei/wine df1277f66d3c (lgpl-2.1-or-later).
 * Replace the shared pages in a range of a view without write access with a private copy-on-write
 * mapping of the same pages. virtual_mutex must be held by caller.
 * WINE_SILVER_WRITECOPY_PRIVATE=0 turns it off (the write then reaches the file, as before).
 */
static BOOL make_pages_private( void *base, size_t size )
{
#ifdef __APPLE__
    static int enabled = -1;
    char *start, *addr = ROUND_ADDR( base, host_page_mask );
    char *end = addr + ROUND_SIZE( base, size, host_page_mask );
    kern_return_t kr;

    if (enabled < 0)
    {
        const char *env = getenv( "WINE_SILVER_WRITECOPY_PRIVATE" );
        enabled = !(env && env[0] == '0' && !env[1]);
    }
    if (!enabled) return TRUE;

    while (addr < end)
    {
        /* VM_PROT_COPY loses writes that other threads make to the page during the call. A page that is
         * copy-on-write already is private and may be written, any other page of such a view is not
         * writable. */
        for (start = addr; addr < end; addr += host_page_size)
            if (get_host_page_vprot( addr ) & VPROT_WRITECOPY) break;

        if (start == addr)
        {
            addr += host_page_size;
            continue;
        }
        if ((kr = mach_vm_protect( mach_task_self(), (mach_vm_address_t)start, addr - start, FALSE,
                                   VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY )))
        {
            ERR( "failed to make %p-%p private, error %d\\n", start, addr, kr );
            mprotect_range( base, size, 0, 0 );
            return FALSE;
        }
    }
#endif
    return TRUE;
}


/***********************************************************************
 *           set_protection
 *
 * Set page protections on a range of pages
 */
'''),
  ('''    if (!set_vprot( view, base, size, vprot | VPROT_COMMITTED )) return STATUS_ACCESS_DENIED;
    return STATUS_SUCCESS;
}
''',
   '''    /* ''' + mark + ''': map_file_into_view() may have mapped a view without write access shared, and a
     * write to its copy-on-write pages would then reach the file and the other views */
    if ((vprot & VPROT_WRITECOPY) && !(view->protect & (VPROT_WRITE | VPROT_WRITECOPY)) &&
        !make_pages_private( base, size ))
        return STATUS_ACCESS_DENIED;
    if (!set_vprot( view, base, size, vprot | VPROT_COMMITTED )) return STATUS_ACCESS_DENIED;
    return STATUS_SUCCESS;
}
'''),
]
for old, new in edits:
    if s.count(old) != 1: sys.exit('ERROR silver_writecopy_private: anchor not found once in dlls/ntdll/unix/virtual.c')
    s = s.replace(old, new)
open(path, 'w').write(s)
print('silver_writecopy_private: done')
PY
}

# Programs ask the text services (msctf) which keyboard is active, and Wine said "not implemented". Unreal Engine games take
# that as "no input method I know": they leave the letters that are still being put together to the system, which shows them
# nowhere over a full-screen game, and only the finished text arrives (Korean in the chat stayed invisible until Space).
# Windows answers with the keyboard layout when no text service is active. That is every input method here: the Mac's reach
# programs through IMM, which already passes on every step (ci-imecomp, wine-ime.yml).
silver_active_keyboard() { # <wine source>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-active-keyboard v1'
idl, c = d + '/include/msctf.idl', d + '/dlls/msctf/inputprocessor.c'
src = {p: open(p, encoding='utf-8').read() for p in (idl, c)}
if mark in src[c]:
    print('already ' + mark)
    sys.exit(0)
if 'silver-active-keyboard' in src[c] or 'TF_IPP_FLAG_ACTIVE' in src[idl]:
    sys.exit('ERROR: msctf has another or a partial silver-active-keyboard: run fetch for a new tree')

def edit(path, old, new):
    if src[path].count(old) != 1:
        sys.exit('ERROR: %s is not as silver_active_keyboard expects: %s' % (path, old.strip().splitlines()[0]))
    src[path] = src[path].replace(old, new)

layout = 'cpp_quote("#define TF_PROFILETYPE_KEYBOARDLAYOUT  0x0002")\n'
edit(idl, layout, layout + """cpp_quote("#define TF_IPP_FLAG_ACTIVE                     0x00000001")
cpp_quote("#define TF_IPP_FLAG_ENABLED                    0x00000002")
""")
edit(c, """        TF_INPUTPROCESSORPROFILE *pProfile)
{
    static int once;

    if (!once++)
    {
        InputProcessorProfiles *This = impl_from_ITfInputProcessorProfileMgr(iface);
        FIXME("(%p)->(%s %p)\\n", This, debugstr_guid(catid), pProfile);
    }

    return E_NOTIMPL;
}
""", """        TF_INPUTPROCESSORPROFILE *pProfile)
{
    InputProcessorProfiles *This = impl_from_ITfInputProcessorProfileMgr(iface);

    TRACE("(%p)->(%s %p)\\n", This, debugstr_guid(catid), pProfile);

    if (!catid || !pProfile) return E_INVALIDARG;
    if (!IsEqualGUID(catid, &GUID_TFCAT_TIP_KEYBOARD)) return E_NOTIMPL;

    /* The host's input methods reach programs through IMM, so for them it is always a keyboard layout that is active.
     * Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
    memset(pProfile, 0, sizeof(*pProfile));
    pProfile->dwProfileType = TF_PROFILETYPE_KEYBOARDLAYOUT;
    pProfile->hkl = GetKeyboardLayout(0);
    pProfile->langid = LOWORD(pProfile->hkl);
    pProfile->catid = *catid;
    pProfile->dwFlags = TF_IPP_FLAG_ACTIVE | TF_IPP_FLAG_ENABLED;
    return S_OK;
}
""")
for path, text in src.items():
    open(path, 'w', encoding='utf-8').write(text)
print('applied ' + mark)
PY
}

# A letter that is still being put together lives in two places: in the program's input context and in the Mac's input method.
# When the program dropped or finished it (chat closed half way) only the first one forgot it, so the next chat began with
# the old letter: Korean "ha" dropped, then "n" typed gave "han". The same with what the input method keeps from walking
# around with WASD in Korean mode. Now the input method forgets it too, when the program says so and when an input context
# without an open letter becomes the active one (one with an open letter goes on with it, for example after Command-Tab).
silver_ime_leftover() { # <dlls/imm32/ime.c>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
mark = 'silver-ime-leftover v1'
s = open(path, encoding='utf-8').read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver-ime-leftover' in s:
    sys.exit('ERROR: dlls/imm32/ime.c has another silver-ime-leftover: run fetch for a new tree')

def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/imm32/ime.c is not as silver_ime_leftover expects: ' + old.strip().splitlines()[0])
    s = s.replace(old, new)

edit("""BOOL WINAPI ImeSetActiveContext( HIMC himc, BOOL flag )
{
    TRACE( "himc %p, flag %#x stub!\\n", himc, flag );
    return TRUE;
}
""", """/* The host's input method forgets the letter it is putting together.
 * Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
static void ime_host_forget( INPUTCONTEXT *ctx )
{
    NtUserNotifyIMEStatus( ctx->hWnd, FALSE );
}

BOOL WINAPI ImeSetActiveContext( HIMC himc, BOOL flag )
{
    struct ime_private *priv;
    INPUTCONTEXT *ctx;

    TRACE( "himc %p, flag %#x\\n", himc, flag );

    if (!flag || !(ctx = ImmLockIMC( himc ))) return TRUE;
    if ((priv = ImmLockIMCC( ctx->hPrivate )))
    {
        if (!priv->in_composition) ime_host_forget( ctx ); /* what it still has is from before */
        ImmUnlockIMCC( ctx->hPrivate );
    }
    ImmUnlockIMC( himc );
    return TRUE;
}
""")
edit("""            input_context_set_comp_str( ctx, NULL, 0 );
            if ((msg = ime_set_composition_status( himc, FALSE )))
                ime_send_message( himc, msg, 0, 0 );
            break;
""", """            input_context_set_comp_str( ctx, NULL, 0 );
            if ((msg = ime_set_composition_status( himc, FALSE )))
            {
                ime_host_forget( ctx );
                ime_send_message( himc, msg, 0, 0 );
            }
            break;
""")
open(path, 'w', encoding='utf-8').write(s)
print('applied ' + mark)
PY
}

IFS= read -r -d '' SILVER_EDITS <<'EOF' || true
silver_tpshell_retarget dlls/kernel32/module.c|misc/0010 retargeted to SilverPalaceClient(-Win64-Shipping).exe, on only with WINE_SILVER_TPSHELL=1
silver_hidden_pacing dlls/winemac.drv|winemac.drv: hidden windows get at most WINE_SILVER_HIDDEN_FPS (default 60) drawables a second
silver_return_gap dlls/winemac.drv|winemac.drv: frame generation is at full speed at once when a hidden game window can be seen again
silver_retina_refresh dlls/winemac.drv|winemac.drv: Retina mode ignores the refresh rate when it looks for the display mode Wine started in
silver_launcher_dock dlls/winemac.drv|winemac.drv: the official launcher has a Dock icon only while one of its windows is on screen (WINE_SILVER_LAUNCHER_DOCK=1 turns it off)
silver_fullscreen_dock dlls/winemac.drv|winemac.drv: while a full-screen window is on screen the app hides the Dock and the menu bar, so the screen edges do not bring them up (WINE_SILVER_FULLSCREEN_DOCK=1 turns it off)
silver_fullscreen_corners dlls/winemac.drv|winemac.drv: while the front window is full screen, a cursor clip that covers the whole desktop keeps the pointer WINE_SILVER_EDGE_INSET points (default 2, 0 = off) inside the screen edges, so hot corners do not fire
silver_tzpoll dlls/ntdll/unix|ntdll: once the official launcher has started the game, its thread that reads the clock in a busy loop sleeps between reads (WINE_SILVER_TZPOLL=0 turns it off)
silver_yield dlls/ntdll/unix|ntdll: a thread that yields in a tight loop for WINE_SILVER_YIELD_SPIN_US (default 500) sleeps WINE_SILVER_YIELD_SLEEP_US (default 50, 0 = off) per yield until it does other work
silver_pad_sdl dlls/winebus.sys|winebus: while SDL runs, DualSense and DualShock 4 go through SDL (XInput pads), not raw HID only (WineBus\Devices\054C Hidraw=1 undoes it)
silver_pad_deadzone dlls/winebus.sys|winebus: SDL game controllers get a small stick and trigger dead zone and send no report when nothing changed (WINE_SILVER_PAD_DEADZONE, 0 = off)
silver_pad_rumble dlls/winebus.sys|winebus: a controller's rumble is sent from a thread of its own, so a controller that answers slowly or not at all doesn't stop the game (WINE_SILVER_PAD_RUMBLE=0 turns it off)
silver_bus_unlink dlls/winebus.sys|winebus: a device that went away is taken off the device list only once, so a controller connected after two or more left at the same time is started again
silver_bus_name dlls/winebus.sys|winebus: every controller device gets a new name, so a controller that comes back very quickly does not fail on the name of the old one
silver_xinput_name dlls/winexinput.sys|winexinput: the same for the two devices made for a controller
silver_hid_name dlls/hidclass.sys/pnp.c|hidclass: the same for the HID device made for a controller
silver_hid_remove dlls/hidclass.sys|hidclass: a controller is only taken apart once no request is using it, and a cancel no longer looks at a freed queue; a program that closed a controller or asked it something while it was unplugged could end the program that runs the controller drivers, or make every controller request hang
silver_pnp_stale dlls/ntoskrnl.exe/pnp.c|ntoskrnl: a device that was removed is also taken off the list of devices to look at again, so the thread that notices new devices does not work on freed memory
silver_irp_cancel dlls/ntoskrnl.exe/ntoskrnl.c|ntoskrnl: a cancel that arrives after its request has ended is ignored, it used to work on freed memory and could end the program that runs the controller drivers
silver_driver_unload dlls/ntoskrnl.exe|ntoskrnl: a driver is only unloaded once no request and no notification uses it any more, and taking back one kind of notification leaves the others on; before, the program that runs all drivers could crash when one was stopped
silver_driver_echo .|wineserver, ntoskrnl: with two or more drivers that want to know about opened processes, their hosts no longer report their own opening to each other without end (busy processors, and new requests stuck behind it), and each of them is told the name of a loaded DLL, not only the first
silver_driver_timer dlls/ntoskrnl.exe|ntoskrnl: a driver can set a timer again or cancel it while it fires, or from its own routine, without stopping every driver for good; KeFlushQueuedDpcs waits for running timer routines
silver_pad_notify dlls/xinput1_3/main.c|xinput: once a controller connected during the game can be read, the game's windows get one more device message, so a game that looks once per message finds it (WINE_SILVER_PAD_NOTIFY=0 turns it off)
silver_pad_slot dlls/xinput1_3/main.c|xinput: a controller that is disconnected gives up its own slot (as newer Wine does); with all four slots in use Wine wrote past its list and no longer noticed any controller change
silver_pad_wait dlls/xinput1_3/main.c|xinput: a controller whose read failed is marked as off (as newer Wine does), so an XInputEnable call at that moment no longer ends the thread that watches the controllers
silver_pad_nowait dlls/xinput1_3/main.c|xinput: the thread that watches the controllers no longer waits for a read that another thread has started again, so it does not stop for good when XInputEnable is called just as a controller goes away
silver_volume_root dlls/kernelbase/volume.c|kernelbase: GetVolumeInformationW accepts a Mac disk's mount folder (Z:\Volumes\<disk>\) that GetVolumePathNameW gives as a volume root, and GetVolumePathNameW ends that root with a backslash
silver_audio_cushion dlls/winecoreaudio.drv|winecoreaudio: shared-mode playback gets a buffer of at least WINE_SILVER_AUDIO_MIN_MS (default 60, 0 = off), float sound fades out and in around a gap instead of clicking, gaps are logged (silver-audio:, WINE_SILVER_AUDIO_LOG=0 off)
silver_audio_device dlls/winecoreaudio.drv|winecoreaudio: latency questions go to the output device in use, so they no longer fail once the headphones that the sound started on are gone
silver_audio_moment dlls/winecoreaudio.drv|winecoreaudio: while headphones are connected or taken off, a playing stream still gets its latency (no error that stops a game's sound), and a program that starts at that moment waits for the device, half a second at most
silver_audio_first .|xaudio2, avrt: the thread that mixes a game's sound goes before all others, as on Windows (it ran like any other and came too late when all cores were busy), and so does one that a game itself calls an audio thread
silver_spawn dlls/ntdll/unix|ntdll: a new process's loader starts with posix_spawn instead of a double fork(), which held up the whole parent (a game's picture and sound) for tens of ms per GB of its memory (WINE_SILVER_SPAWN=0 turns it off)
silver_native_fullscreen dlls/winemac.drv|winemac.drv: the game's window can go into a full-screen Space of its own (green button, Window > Enter Full Screen, Ctrl+Cmd+F), windowed or full screen (WINE_SILVER_NATIVE_FULLSCREEN=0 turns it off)
silver_cursor_hold dlls/winemac.drv|winemac.drv: in a full-screen game a mouse move over another app's overlay no longer brings the hidden Mac cursor back, and a cursor the game wants hidden is hidden again within 0.5 s if it shows (silver-cursor: lines in the log; WINE_SILVER_CURSOR_HOLD=0 turns it off)
silver_wine_patches .|Wine: speed-ups from Endfield_FineWine at 1731f43 (runtime/patches/wine-cx26.3, see its README.md): displays re-read on activation only when changed, InternetGetConnectedState cache, msync skips wakes without waiters, shorter sync waits, ntdll timer overflow and flush hang, a full-screen game comes back after Command-Tab
silver_guard_above_stack dlls/ntdll/unix|ntdll: a fault on the page right above a thread's stack is no longer taken for stack growth, so a PAGE_GUARD page there raises its exception
silver_dead_stacks dlls/ntdll/unix|ntdll: a thread ended by TerminateThread gives back its stacks and 32-bit LDT entry when the next thread starts (the TEB stays), so programs that kill many threads no longer run out of address space
silver_kill_in_section dlls/ntdll/unix|ntdll: a thread killed while it holds one of ntdll's own locks ends when it lets go of it, not with it (the whole process hung)
silver_tlv_early dlls/ntdll/unix|ntdll: each thread gets its copy of ntdll.so's thread-local variables as it starts, so a thread killed in its first system call no longer leaves malloc locked (rare crash with TerminateThread)
silver_join_gone dlls/ntdll/unix|ntdll: a thread's stacks are freed only once the Mac thread is really gone, not when pthread_join returns (32-bit programs that start and end many threads crashed now and then with 'Exception frame is not in stack limits')
silver_alias_first dlls/ntdll/unix|ntdll: WaitForMultipleObjects with two handles to the same object reports the lower index, as on Windows
silver_timed_waits dlls/ntdll/unix|ntdll: timed waits and Sleep of up to 40 ms end within about 50 us of their time instead of up to 2 ms (Sleep 4 ms) late, and a relative timeout counts on the monotonic clock, so a wait never ends early
silver_heap_lfh dlls/ntdll|ntdll: the low fragmentation heap also takes 1-4 KiB blocks, so threads allocating them no longer queue on the heap lock (4-8 threads: 110-150x the calls a second)
silver_futex_kill dlls/ntdll|ntdll: a thread killed while it waits in WaitOnAddress, an SRW lock or a condition variable no longer leaves a wait entry on its freed stack (crash), nor a wait queue locked for ever (hang), also when it was suspended first
silver_exit_waits dlls/ntdll|ntdll: a program that ends no longer hangs when one of its DLLs waits for a lock or a thread pool callback of a thread that is already gone; the wait ends or the program does, as on Windows (the window closed, the process stayed)
silver_pool_busy dlls/ntdll/threadpool.c|ntdll: cancelling work that a thread pool has not started yet no longer makes the pool start a new thread for every later job (up to 500 idle threads)
silver_timer_queue dlls/ntdll/threadpool.c|ntdll: DeleteTimerQueueEx no longer loops for ever (one core busy, the caller never comes back) when the callbacks of two or more of its timers are running at that moment
silver_moved_wine dlls/ntdll/unix/loader.c|ntdll: Wine still starts after its folder was moved or renamed (it kept links to the old place in the temporary folder until the next restart of the Mac)
silver_transmit_leak dlls/ntdll/unix/socket.c|ntdll: every TransmitFile no longer keeps its 64 KB buffer
silver_reg_backup server/registry.c|wineserver: a registry file that the Mac could not finish writing (it went down right then) is replaced by the one before it, which is kept as *.reg.bak
silver_tls_key_leak dlls/secur32|secur32: the credentials of a secure connection with an own certificate are freed whole, key and all
silver_file_lock dlls|ntdll, kernelbase: LockFileEx on a file opened for overlapped use waits for the lock of somebody else, it no longer lets the program go on without it
silver_stack_guard dlls|ntdll, kernelbase: a program's handler for a full stack gets the room Windows promises (SetThreadStackGuarantee too), and a thread that has no room left ends the program instead of vanishing with its locks
silver_boot_name programs/wineboot|wineboot: every start no longer asks the network for the full name of this Mac, which can take 5 s; it is asked once, for half a second at most, and again after the Mac was renamed
silver_one_services programs|wineboot, services: "wineboot -i" no longer starts a second service manager beside the running one, a new prefix is ready sooner and COM works in its first explorer
silver_service_wait programs/services/rpc.c|services: starting a service waits up to 30 s for another one that is slow to start (3 s before, then it failed), and one that runs already says so at once
silver_rpc_group dlls/rpcrt4/rpc_assoc.c|rpcrt4: when two threads ask a Windows service something at the same moment, a handle that one of them just opened is no longer called invalid now and then (error 6)
silver_rpc_binding dlls/rpcrt4|rpcrt4: opening the service manager no longer keeps memory every time, and copying a connection description in two threads no longer miscounts its users (a crash much later)
silver_service_link dlls/sechost/service.c|sechost: a program keeps one connection to the service manager instead of making a new one for every OpenSCManager
silver_wmi_leak dlls/wbemprox/builtin.c|wbemprox: asking WMI for Win32_ComputerSystem no longer keeps the maker and the model every time
silver_socket_close .|ws2_32, wineserver: closing a socket while a send, receive or accept waits on it ends that one with the error Windows gives (aborted, interrupted), not with one that no program knows (676 or "invalid argument")
silver_class_lock dlls/win32u|win32u: a window class is registered and removed in one piece, so a program no longer freezes when one thread removes a class while another makes a window, and two threads that register the same class both get their window
silver_first_class dlls/win32u|win32u: a program no longer freezes at its first window when another thread is loading a DLL that registers a window class at that moment
silver_alert_waits dlls/ntdll/unix/sync.c|ntdll: waits for condition variables, addresses, slim locks and thread pool timers end on time (up to 2 ms late on macOS), also when the clock is set back
silver_pool_clock dlls/ntdll/threadpool.c|ntdll: thread pool timers and waits go on when the system clock is set back (an hour back was an hour without a callback)
silver_pool_waits dlls/ntdll/threadpool.c|ntdll: a thread pool wait (RegisterWaitForSingleObject) no longer misses its signal when another wait is changed or taken back at that moment
silver_event_keep server/queue.c|events of a window that is already gone still arrive (SetWinEventHook)
silver_handle_reuse dlls/win32u/window.c|win32u: a window that closes no longer wipes the window, menu, cursor or input context that another thread made at that moment
silver_big_free dlls/ntdll/unix/virtual.c|ntdll: while one thread gives a big piece of memory back, the other threads can still allocate, free and ask about memory (they waited until all of it was gone)
silver_flush_unlocked dlls/ntdll/unix/virtual.c|ntdll: while a mapped file is written back, the other threads can still allocate, free and ask about memory (56 to 99 ms for 512 MB)
silver_reg_lines server/registry.c|wineserver: saving the registry, which every program waits for, writes binary values a line at a time instead of one call per byte
silver_bad_reply dlls/ntdll/unix/server.c|ntdll: a call whose answer can't be written to the program's buffer fails, it ended the thread without a word
silver_fast_copy dlls/ntdll/string.c|ntdll: copying and comparing memory 10 to 20 times faster (it went byte by byte), for growing big heap blocks, RtlMoveMemory and RtlCompareMemory
silver_message_wait dlls/win32u/message.c|win32u: waiting for messages with a timeout goes on for as long as asked when the system clock is changed
silver_dir_lock dlls/ntdll/unix/file.c|ntdll: listing a folder that was deleted a moment ago gives an error, it crashed inside Wine and every later listing of the program hung
silver_memory_numbers dlls|ntdll, kernelbase: a program reads how much memory it really uses, not the size of its address space (hundreds of GB on macOS), and a page file that counts the swap files macOS can still make
silver_error_twice dlls|msvcp140, concrt140, msvcr100-120: a c++ error that is thrown again in another thread (std::exception_ptr, tasks) is destroyed once, not twice, and std::future and assigning it no longer leak it
silver_joystick_id dlls/dinput/joystick_hid.c|dinput: a controller that comes back is the same one as before for DirectInput programs, not a new one without its settings
silver_sound_start dlls/winmm/waveform.c|winmm: two threads that use sound for the first time together both get the whole device list, and a new output device (headphones) no longer crashes a program that unloaded winmm
silver_broken_file dlls|ntdll, kernelbase: a program file with broken headers (a download that stopped) gives an error, looking at its version could freeze the whole program, keep the file in use until the program ended or fill 2 GB of memory
silver_bad_size dlls/ntdll/unix/server.c|ntdll: a size that reaches into memory that isn't there gives an error (registry, pipes, window classes), the thread and everything that waited for it hung for ever
silver_connect_again server/sock.c|wineserver: a TCP socket whose connection was refused can try again (macOS said "already connected" from then on)
silver_late_refusal server/sock.c|wineserver: a program that already waits in select or WSAPoll hears that its connection was refused, on macOS it waited for ever
silver_server_timers server/fd.c|wineserver: waitable timers, window timers and alertable sleeps end on time (macOS ended its wait for the next timer up to 2 ms late)
silver_window_walk server/window.c|wineserver: asking for the neighbours of a window that is just being made or closed no longer loops for ever (every program froze); such a window has none
silver_window_leaks dlls/win32u|win32u: a window inside another program's window (the browser of a launcher) gives its old picture back when it gets a new size or closes, and the icon bitmaps made for every window that is shown are deleted
silver_clipboard_leak dlls/user32/clipboard.c|user32: every GetClipboardData no longer keeps the memory it used to fetch the data
silver_text_cache dlls/gdi32/uniscribe|gdi32: two threads that use a font for the first time at the same moment no longer break the list of text caches (crash, or every later text waited for ever)
silver_ime_leftover dlls/imm32/ime.c|imm32: a letter that was still being put together when the chat closed no longer comes back at the start of the next one
silver_active_keyboard .|msctf: a program that asks for the active keyboard gets the keyboard layout, so Unreal Engine games draw Korean, Japanese and Chinese letters while they are typed
silver_dwrite_fonts dlls/dwrite|dwrite: threads that lay out text at the same time no longer crash on the shared list of installed fonts
silver_work_queues dlls/rtworkq/queue.c|rtworkq: a video player that closes its work queue from its last callback no longer freezes the program, and a serial queue no longer keeps all that went through it
silver_http_chunk dlls/winhttp|winhttp: an answer whose first piece is a single byte no longer arrives empty
silver_dsound_release dlls/dsound|dsound: DirectSound opened by one thread while another one closes the last use of the same device no longer gets that dying device (crash later on)
silver_sound_missing .|xaudio2: opening the sound without an output device (or while it goes away) fails with an error instead of crashing the program
silver_name_too_long .|Wine: a path longer than the Mac allows, or a name in it over 255 bytes (86 or more Korean characters), fails with ERROR_FILENAME_EXCED_RANGE, as on Windows, not ERROR_GEN_FAILURE or a name cut short to another file's
silver_kill_in_libc dlls/ntdll/unix|ntdll: a thread killed while ntdll was in malloc or free, about to take one of its locks or mapping msync memory no longer leaves that lock taken for ever (the process hung, or other threads failed with 0xC000001D)
silver_kill_in_win32u .|win32u, gdi32: a thread killed while win32u held its GDI, user or font lock or was in malloc no longer leaves that lock taken (every drawing thread hung); DeleteObject no longer takes a lock until a metafile DC asks for delete notices
silver_wow64_redirect_env .|wow64: the 32-bit bottle check reads its variable once instead of taking the PEB lock on every 32-bit file call (a 32-bit thread killed there hung all later file calls)
silver_kill_in_thread_init .|ntdll: a thread killed while it was starting up no longer leaves the loader lock taken (no thread could start or end after it); it ends right after the unlock
silver_try_nomask .|include, ntdll: a fault caught by a unix-side __TRY no longer resets the signal mask of every thread (macOS longjmp uses sigprocmask); signals got into other threads' server calls (32-bit hangs, wrong server replies)
silver_kill_in_winemac .|winemac: a thread killed while winemac held one of its locks (device_data_mutex for every new memory DC) or was in malloc no longer leaves it taken (every later CreateCompatibleDC hung)
silver_writecopy_private dlls/ntdll/unix|ntdll: a write through PAGE_WRITECOPY (or WriteProcessMemory) on a view mapped without write access stays in that view, as on Windows, instead of reaching the file and the section's other views, and VirtualProtect to PAGE_WRITECOPY works on a file opened read-only (from athei/wine df1277f66d3c; WINE_SILVER_WRITECOPY_PRIVATE=0 turns it off)
silver_late_patches .|ntdll, wineserver: a memory call with a bad result pointer no longer stops every other thread, a program that ends itself through its job no longer crashes the server (and everything with it), a call into a program that is crashing comes back, the thread pool no longer stands still or ends the program when groups, dlls, waits and cancelled callbacks meet, a program that ends itself no longer crashes, hangs or is cut off on the way out, a thread that is ended from outside no longer hangs or breaks the others (mostly from athei/wine, runtime/patches/wine-cx26.3/late); keep this line last
EOF
# This script's edits of the DXMT source, run by the base's dxmt step after its own patches:
# "function|line for SOURCES.txt".
IFS= read -r -d '' SILVER_DXMT_EDITS <<'EOF' || true
silver_dxmt_patches|DXMT: fixes from Endfield_FineWine and athei/dxmt for this DXMT version (runtime/patches/dxmt-<version>, see its README.md; none for v0.80)
silver_dxmt_timestamp|DXMT d3d11: a TIMESTAMP query's value is ready once an event issued after it is signalled (the game reads it once, right then)
silver_dxmt_getdata|DXMT d3d11: a thread spinning on one not-ready query waits for the GPU's next signal on DXMT's shared event (at most 1 ms a time) instead of polling on (WINE_SILVER_DXMT_POLL_WAIT_MS=0 turns it off)
silver_dxmt_vram|DXMT dxgi: on unified memory one value from the RAM size is the adapter's video memory and the local budget; the non-local budget is 0
silver_dxmt_encoder_hold|DXMT winemetal: every Metal command encoder is held until endEncoding, so a thread Wine ends from outside (force quit) no longer takes the whole process down (Metal: command encoder released without endEncoding)
silver_dxmt_exit|DXMT: when the whole process ends, its DLLs skip their C++ clean-up, which could wait for ever on a thread that is already gone (game stays behind after it quits)
EOF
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
  local stamp port="$HERE/patches/dxmt-${DXMT_VER:-v0.80}/dxmt-apply-v081.py"
  stamp="$BASE/.prepared-$(sha_of "$0" | cut -c1-16)-dxmt${DXMT_VER:-v0.80}"
  [ ! -f "$port" ] || stamp="$stamp-$(sha_of "$port" | cut -c1-16)"
  [ -f "$stamp" ] && [ -d "$PATCHES/x64" ] && [ -f "$PATCHES/LICENSE" ] && return 0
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
  # SOURCES.txt says under which license the package is distributed (write_licenses), and names
  # DXMT's license by the file DXMT ships at this version instead of the base's wording.
  edit_base '  (GMP, Nettle, GnuTLS: LGPL; FreeType: FreeType License)' \
    's|^  (GMP, Nettle, GnuTLS: LGPL; FreeType: FreeType License)$|  (GMP, Nettle, GnuTLS: LGPL; FreeType: FreeType License; SDL2: zlib License)\
\
License: the Endfield_FineWine patches are under the GNU General Public License version 3, so this\
package as a whole is distributed under the GNU GPL version 3. Its parts keep their own licenses;\
the license texts, as each project ships them, are in share/licenses/. The complete corresponding\
source is what this file lists: the sources above at the given versions and checksums, and the\
scripts and patches in the repositories at the given commits.|'
  edit_base 'DXMT:  ${DXMT_VER} by Feifan He for CodeWeavers (LGPL-2.1-or-later)' \
    's|^DXMT:  \${DXMT_VER} by Feifan He for CodeWeavers (LGPL-2.1-or-later)$|DXMT:  ${DXMT_VER} by Feifan He (license: share/licenses/dxmt/LICENSE)|'
  # The standard engine ships no defaults file; this one ships Silver Palace's (write_engine_env).
  edit_base '  rm -f "$f"' \
    's|^  rm -f "\$f"$|  rm -f "$f"; if [ -n "${SILVER_ENGINE_ENV:-}" ]; then mkdir -p "${f%/*}"; cp "$SILVER_ENGINE_ENV" "$f"; fi|'
  # This script's DXMT edits go in right after the base's DXMT patches (step dxmt-edits below).
  edit_base '  python3 -I "$HERE/patches/dxmt-apply.py" "$src"' \
    's|^  python3 -I "\$HERE/patches/dxmt-apply.py" "\$src"$|  python3 -I "$HERE/patches/dxmt-apply.py" "$src"; "$SILVER_SELF" dxmt-edits "$src"|'

  if [ "${DXMT_VER:-v0.80}" = v0.81 ]; then
    edit_base 'DXMT_URL="https://github.com/3Shain/dxmt/releases/download/' 's|\(^DXMT_URL=.*\)-builtin\.tar\.gz"$|\1.tar.gz"|'
    python3 -I "$port" "$BASE/runtime/patches/dxmt-apply.py"
  fi

  silver_sdl

  say "Endfield_FineWine patches ($ENDFIELD_REV)"
  rm -rf "$PATCHES"; mkdir -p "$PATCHES"
  git -C "$PATCHES" init -q
  git -C "$PATCHES" fetch -q --depth 1 https://github.com/stoicswe/Endfield_FineWine.git "$ENDFIELD_REV"
  git -C "$PATCHES" checkout -q FETCH_HEAD
  [ "$(git -C "$PATCHES" rev-parse HEAD)" = "$ENDFIELD_REV" ] || die "Endfield_FineWine is not the pinned commit"
  mv "$PATCHES/patches/x64" "$PATCHES/x64.tmp"
  find "$PATCHES" -mindepth 1 -maxdepth 1 ! -name x64.tmp ! -name LICENSE -exec rm -rf {} +   # LICENSE: for write_licenses
  mv "$PATCHES/x64.tmp" "$PATCHES/x64"
  touch "$stamp"
}

# SDL2 for winebus's SDL bus (see the header): built as x86_64 from its official source release with the
# base's other libraries (deps), Wine configured --with-sdl, libSDL2 bundled in lib/ (Wine dlopens it by
# name; the launcher sets DYLD_FALLBACK_LIBRARY_PATH to lib/). Only the joystick, game controller and
# haptic parts are used, so SDL's audio, video and render parts are left out.
SDL2_LIB='sdl2|5f5993c530f084535c65a6879e9b26ad441169b3e25d789d83287040a9ca5165|https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz'
silver_sdl() {
  edit_base 'freetype|0550350666d427c74daeb85d5ac7bb353acba5f76956395995311a9c6f063289|' \
    "/^freetype|0550350666d4/a\\
$SDL2_LIB
"
  edit_base '  build_lib freetype --without-harfbuzz --without-png --without-bzip2 --without-brotli --with-zlib' \
    's|^  build_lib freetype --without-harfbuzz .*--with-zlib$|&\
  build_lib sdl2 --disable-audio --disable-video --disable-render|'
  edit_base '      --with-freetype --with-gnutls --with-coreaudio --without-sdl \' \
    's|--with-coreaudio --without-sdl |--with-coreaudio --with-sdl |'
  edit_base '  for l in libfreetype.6.dylib libgnutls.30.dylib; do' \
    's|^  for l in libfreetype.6.dylib libgnutls.30.dylib; do$|  for l in libfreetype.6.dylib libgnutls.30.dylib libSDL2-2.0.0.dylib; do|'
  # configure must also have found the name to dlopen: stop rather than ship a winebus that says
  # "SDL support not compiled in!" again.
  edit_base '  grep -E '"'"'SONAME_LIB(VULKAN|MOLTENVK)'"'"' "$BLD/include/config.h"' \
    's%^  grep -E .SONAME_LIB(VULKAN|MOLTENVK). "$BLD/include/config.h"$%&\
  grep -q "^.define SONAME_LIBSDL2 " "$BLD/include/config.h" || die "configure did not find SDL2 (see $WORK/configure.log)"%'
}

# Wine gives a DualSense or DualShock 4 to games as a raw HID device only, and drops SDL's copy of it,
# so with SDL built in (silver_sdl) such a pad still never became an XInput pad: on the Mac it showed
# "ignoring non-hidraw device 054c:0ce6". Silver Palace reads pads only through XInput. This edit
# keeps the raw HID preference for those two pads only when the SDL bus did not start (no libSDL2),
# so they are not lost then. The per-device registry option still wins:
# HKLM\System\CurrentControlSet\Services\WineBus\Devices\054C, Hidraw (DWORD) 1 = raw HID as before.
silver_pad_sdl() { # <dlls/winebus.sys>
  python3 -I - "$1/main.c" <<'PY'
import sys
mark = 'silver-pad-sdl v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
if 'silver_sdl_up' in src:
    sys.exit('ERROR: dlls/winebus.sys/main.c has a partial silver-pad-sdl: run fetch for a new tree')
edits = [
    ('static BOOL is_hidraw_enabled(WORD vid, WORD pid, const USAGE_AND_PAGE *usages, UINT buttons)\n',
     '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ':\n'
     ' * set by the SDL bus thread once SDL has started, before any other bus starts */\n'
     'static BOOL silver_sdl_up;\n\n'
     'static BOOL is_hidraw_enabled(WORD vid, WORD pid, const USAGE_AND_PAGE *usages, UINT buttons)\n'),
    ('    if (is_dualshock4_gamepad(vid, pid)) prefer_hidraw = TRUE;\n'
     '    if (is_dualsense_gamepad(vid, pid)) prefer_hidraw = TRUE;\n',
     '    /* ' + mark + ': with SDL running these pads go through SDL, as XInput pads */\n'
     '    if (is_dualshock4_gamepad(vid, pid) && !silver_sdl_up) prefer_hidraw = TRUE;\n'
     '    if (is_dualsense_gamepad(vid, pid) && !silver_sdl_up) prefer_hidraw = TRUE;\n'),
    ('    status = winebus_call(bus.init_code, bus.init_args);\n'
     '    *bus.init_status = status;\n',
     '    status = winebus_call(bus.init_code, bus.init_args);\n'
     '    if (!status && bus.init_code == sdl_init) silver_sdl_up = TRUE;  /* ' + mark + ' */\n'
     '    *bus.init_status = status;\n'),
]
for old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/winebus.sys/main.c is not as expected (silver-pad-sdl): ' + old.splitlines()[0].strip())
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# winebus takes a device that went away off its list twice: when the bus reports it gone, and again when the
# PnP manager removes it. list_remove() leaves the entry's own links alone, so the second time wrote them
# back into the list. When two or more pads leave at once the PnP manager removes them in another order than
# the bus reported them, the end of the list then points at a freed entry, and a pad that connects later is
# added behind that one: it is never started, and no program sees it until Wine itself has restarted.
silver_bus_unlink() { # <dlls/winebus.sys>
  python3 -I - "$1/main.c" <<'PY'
import sys
mark = 'silver-bus-unlink v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
old = ('    RtlEnterCriticalSection(&device_list_cs);\n'
       '    list_remove(&ext->entry);\n'
       '    RtlLeaveCriticalSection(&device_list_cs);\n')
new = ('    RtlEnterCriticalSection(&device_list_cs);\n'
       '    list_remove(&ext->entry);\n'
       '    list_init(&ext->entry);  /* Silver Palace, ' + mark + ': unlinked twice, see IRP_MN_REMOVE_DEVICE */\n'
       '    RtlLeaveCriticalSection(&device_list_cs);\n')
if src.count(old) != 1 or src.count('static void bus_unlink_hid_device(DEVICE_OBJECT *device)\n') != 1:
    sys.exit('ERROR: dlls/winebus.sys/main.c is not as expected (silver-bus-unlink)')
src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# SDL passes every tiny stick move on to XInput. With sp10 the game switched its button prompts between
# controller and keyboard while a DualSense was on, so typing in chat was hard; small stick moves (a pad in the
# hand, a bumped desk) are the suspected cause. This edit gives the SDL game controller's sticks a small dead zone at the centre (values
# within it are 0) and the triggers a small one at rest, and sends no input report when an axis event leaves the
# report as it was. WINE_SILVER_PAD_DEADZONE=<0-16000> sets the stick dead zone (default 3000 of 32767, about
# 9%; 0 turns both off). Joysticks that SDL does not map as game controllers are not touched.
silver_pad_deadzone() { # <dlls/winebus.sys>
  python3 -I - "$1/bus_sdl.c" <<'PY'
import sys
mark = 'silver-pad-deadzone v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
if 'silver_pad_deadzone' in src:
    sys.exit('ERROR: dlls/winebus.sys/bus_sdl.c has a partial silver-pad-deadzone: run fetch for a new tree')
helper = ('/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ':\n'
          ' * a small dead zone for the sticks and triggers of SDL game controllers */\n'
          'static int silver_pad_deadzone(int axis, int value)\n'
          '{\n'
          '    static int stick = -1;\n'
          '    int zone;\n\n'
          '    if (stick < 0)\n'
          '    {\n'
          '        const char *env = getenv("WINE_SILVER_PAD_DEADZONE");\n'
          '        stick = env && *env ? atoi(env) : 3000;\n'
          '        if (stick < 0 || stick > 16000) stick = 3000;\n'
          '    }\n'
          '    if (!stick) return value;\n'
          '    if (axis == SDL_CONTROLLER_AXIS_TRIGGERLEFT || axis == SDL_CONTROLLER_AXIS_TRIGGERRIGHT) zone = stick / 3;\n'
          '    else zone = stick;\n'
          '    return (value > -zone && value < zone) ? 0 : value;\n'
          '}\n\n')
edits = [
    ('static BOOL set_report_from_controller_event(struct sdl_device *impl, SDL_Event *event)\n',
     helper + 'static BOOL set_report_from_controller_event(struct sdl_device *impl, SDL_Event *event)\n'),
    ('            SDL_ControllerAxisEvent *ie = &event->caxis;\n\n'
     '            if (ie->axis == SDL_CONTROLLER_AXIS_LEFTY || ie->axis == SDL_CONTROLLER_AXIS_RIGHTY)\n'
     '                ie->value = -ie->value - 1; /* match XUSB / GIP protocol */\n\n'
     '            hid_device_set_abs_axis(iface, ie->axis, ie->value);\n'
     '            bus_event_queue_input_report(&event_queue, iface, state->report_buf, state->report_len);\n',
     '            SDL_ControllerAxisEvent *ie = &event->caxis;\n'
     '            BYTE silver_prev[1024];  /* ' + mark + ' */\n'
     '            BOOL silver_cmp = state->report_len <= sizeof(silver_prev);\n'
     '            int silver_value = silver_pad_deadzone(ie->axis, ie->value);\n\n'
     '            if (ie->axis == SDL_CONTROLLER_AXIS_LEFTY || ie->axis == SDL_CONTROLLER_AXIS_RIGHTY)\n'
     '                silver_value = silver_value ? -silver_value - 1 : 0; /* match XUSB / GIP protocol */\n\n'
     '            if (silver_cmp) memcpy(silver_prev, state->report_buf, state->report_len);\n'
     '            hid_device_set_abs_axis(iface, ie->axis, silver_value);\n'
     '            if (silver_cmp && !memcmp(silver_prev, state->report_buf, state->report_len)) break;  /* nothing changed */\n'
     '            bus_event_queue_input_report(&event_queue, iface, state->report_buf, state->report_len);\n'),
]
if '#include <string.h>' not in src:   # memcpy, memcmp
    edits.append(('#include <stdlib.h>\n', '#include <stdlib.h>\n#include <string.h>  /* ' + mark + ' */\n'))
for old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/winebus.sys/bus_sdl.c is not as expected (silver-pad-deadzone): ' + old.splitlines()[0].strip())
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# XInputSetState waits until the pad has taken the rumble: the request goes to winebus, and SDL_JoystickRumble()
# only comes back when the system has passed it on, a Bluetooth pad can take its time there. A game calls it on
# its main thread. With sp-padfreeze.c and a fake pad whose rumble takes 20 ms the frames took 12 ms instead
# of 8, and with a rumble that never comes back the main thread stood still for good, holding xinput's lock
# of the pad (sp16 and sp17 alike). Now one thread sends the rumbles and the request ends at once. Only the
# newest rumble of a pad counts, so a slow pad can't pile them up. The pad is looked up by its id under SDL's own
# lock, it may be gone by then. WINE_SILVER_PAD_RUMBLE=0 is the old way.
silver_pad_rumble() { # <dlls/winebus.sys>
  python3 -I - "$1/bus_sdl.c" <<'PY'
import sys
mark = 'silver-pad-rumble v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
helper = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + r""":
 * a thread of its own sends the rumbles, the program doesn't wait for the controller */
struct silver_rumble
{
    SDL_JoystickID id;
    BOOL wanted;
    USHORT rumble, buzz, left, right;
    UINT duration_ms;
};
static struct silver_rumble silver_rumbles[16];  /* the newest one of each controller */
static pthread_mutex_t silver_rumble_cs = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t silver_rumble_cond = PTHREAD_COND_INITIALIZER;
static SDL_Joystick *(*pSDL_JoystickFromInstanceID)(SDL_JoystickID id);
static void (*pSDL_LockJoysticks)(void);
static void (*pSDL_UnlockJoysticks)(void);

static void silver_rumble_now(SDL_Joystick *joystick, const struct silver_rumble *r)
{
    pSDL_JoystickRumble(joystick, r->rumble, r->buzz, r->duration_ms);
    if (pSDL_JoystickRumbleTriggers) pSDL_JoystickRumbleTriggers(joystick, r->left, r->right, r->duration_ms);
}

static void *silver_rumble_thread(void *arg)
{
    unsigned int i, next = 0;

    pthread_mutex_lock(&silver_rumble_cs);
    for (;;)
    {
        struct silver_rumble todo;
        SDL_Joystick *joystick;

        for (i = 0; i < ARRAY_SIZE(silver_rumbles); i++)  /* in turn, so that no controller waits for good */
            if (silver_rumbles[(next + i) % ARRAY_SIZE(silver_rumbles)].wanted) break;
        if (i == ARRAY_SIZE(silver_rumbles))
        {
            pthread_cond_wait(&silver_rumble_cond, &silver_rumble_cs);
            continue;
        }
        i = (next + i) % ARRAY_SIZE(silver_rumbles);
        next = i + 1;
        todo = silver_rumbles[i];
        silver_rumbles[i].wanted = FALSE;
        pthread_mutex_unlock(&silver_rumble_cs);

        pSDL_LockJoysticks();  /* it can't be closed meanwhile */
        if ((joystick = pSDL_JoystickFromInstanceID(todo.id))) silver_rumble_now(joystick, &todo);
        pSDL_UnlockJoysticks();

        pthread_mutex_lock(&silver_rumble_cs);
    }
    return NULL;
}

static void silver_rumble_start(void)
{
    const char *env = getenv("WINE_SILVER_PAD_RUMBLE");
    sigset_t all, old;
    pthread_t thread;

    if (env && !strcmp(env, "0")) return;
    pSDL_JoystickFromInstanceID = dlsym(sdl_handle, "SDL_JoystickFromInstanceID");
    pSDL_LockJoysticks = dlsym(sdl_handle, "SDL_LockJoysticks");
    pSDL_UnlockJoysticks = dlsym(sdl_handle, "SDL_UnlockJoysticks");
    if (!pSDL_JoystickRumble || !pSDL_JoystickFromInstanceID || !pSDL_LockJoysticks || !pSDL_UnlockJoysticks) return;

    sigfillset(&all);  /* Wine's signals are not for this thread */
    pthread_sigmask(SIG_SETMASK, &all, &old);
    if (!pthread_create(&thread, NULL, silver_rumble_thread, NULL))
    {
        pthread_detach(thread);
        silver_rumble_on = TRUE;
    }
    pthread_sigmask(SIG_SETMASK, &old, NULL);
}

static void silver_rumble_send(struct sdl_device *impl, UINT duration_ms, USHORT rumble, USHORT buzz, USHORT left, USHORT right)
{
    struct silver_rumble new = {impl->id, TRUE, rumble, buzz, left, right, duration_ms};
    unsigned int i, slot = ARRAY_SIZE(silver_rumbles);

    if (silver_rumble_on)
    {
        pthread_mutex_lock(&silver_rumble_cs);
        for (i = 0; i < ARRAY_SIZE(silver_rumbles); i++)
        {
            if (silver_rumbles[i].wanted && silver_rumbles[i].id == impl->id) break;
            if (!silver_rumbles[i].wanted && slot == ARRAY_SIZE(silver_rumbles)) slot = i;
        }
        if (i == ARRAY_SIZE(silver_rumbles)) i = slot;
        if (i < ARRAY_SIZE(silver_rumbles)) silver_rumbles[i] = new;
        pthread_cond_signal(&silver_rumble_cond);
        pthread_mutex_unlock(&silver_rumble_cs);
    }
    else silver_rumble_now(impl->sdl_joystick, &new);
}

"""
edits = [
    ('#include <pthread.h>\n', '#include <pthread.h>\n#include <signal.h>  /* ' + mark + ' */\n'),
    ('static void *sdl_handle = NULL;\n', 'static void *sdl_handle = NULL;\nstatic BOOL silver_rumble_on;  /* ' + mark + ' */\n'),
    ('static NTSTATUS sdl_device_haptics_start(struct unix_device *iface, UINT duration_ms,\n',
     helper + 'static NTSTATUS sdl_device_haptics_start(struct unix_device *iface, UINT duration_ms,\n'),
    ("""    {
        pSDL_JoystickRumble(impl->sdl_joystick, rumble_intensity, buzz_intensity, duration_ms);
        if (pSDL_JoystickRumbleTriggers)
            pSDL_JoystickRumbleTriggers(impl->sdl_joystick, left_intensity, right_intensity, duration_ms);
    }
""", """        silver_rumble_send(impl, duration_ms, rumble_intensity, buzz_intensity, left_intensity, right_intensity);
"""),
    ("""    {
        pSDL_JoystickRumble(impl->sdl_joystick, 0, 0, 0);
        if (pSDL_JoystickRumbleTriggers)
            pSDL_JoystickRumbleTriggers(impl->sdl_joystick, 0, 0, 0);
    }
""", """        silver_rumble_send(impl, 0, 0, 0, 0, 0);
"""),
    ("""    pSDL_JoystickEventState(SDL_ENABLE);
    pSDL_GameControllerEventState(SDL_ENABLE);
""", """    pSDL_JoystickEventState(SDL_ENABLE);
    pSDL_GameControllerEventState(SDL_ENABLE);
    silver_rumble_start();
"""),
]
for old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/winebus.sys/bus_sdl.c is not as expected (silver-pad-rumble): ' + old.strip().splitlines()[0])
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# A controller connected after the game has started was never found (issue #21). Wine tells every window about
# a new device before xinput has opened it: plugplay broadcasts WM_DEVICECHANGE first and hands the event to
# xinput's own listener after that. A game that looks for pads once per message (Unreal Engine) then finds
# none and does not look again. This edit has xinput tell the windows of its own process once more
# (DBT_DEVNODES_CHANGED) when a pad is ready to be read, however long opening it took. Pads that are there
# when the game first asks for one send nothing. WINE_SILVER_PAD_NOTIFY=0 turns it off.
silver_pad_notify() { # <dlls/xinput1_3/main.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pad-notify v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
if 'silver_pad_notify' in src:
    sys.exit('ERROR: dlls/xinput1_3/main.c has a partial silver-pad-notify: run fetch for a new tree')
helper = ('/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ':\n'
          ' * plugplay tells the windows about a new pad before this DLL has opened it, so a program that looks\n'
          ' * once per WM_DEVICECHANGE misses it. Tell this process\'s windows again when the pad can be read. */\n'
          'static BOOL silver_pad_notify;  /* set once the pads there at the start are open */\n\n'
          'static BOOL CALLBACK silver_pad_notify_window(HWND hwnd, LPARAM lparam)\n'
          '{\n'
          '    DWORD pid = 0;\n\n'
          '    GetWindowThreadProcessId(hwnd, &pid);\n'
          '    if (pid == GetCurrentProcessId()) PostMessageW(hwnd, WM_DEVICECHANGE, DBT_DEVNODES_CHANGED, 0);\n'
          '    return TRUE;\n'
          '}\n\n'
          'static BOOL silver_pad_notify_wanted(void)\n'
          '{\n'
          '    WCHAR value[4];\n'
          '    DWORD len = GetEnvironmentVariableW(L"WINE_SILVER_PAD_NOTIFY", value, ARRAY_SIZE(value));\n\n'
          '    return !(len == 1 && value[0] == \'0\');\n'
          '}\n\n')
edits = [
    ('static BOOL try_add_device(const WCHAR *device_path)\n',
     helper + 'static BOOL try_add_device(const WCHAR *device_path)\n'),
    ('        WARN("ignoring HID device, failed to initialize\\n");\n'
     '    else\n'
     '        return TRUE;\n',
     '        WARN("ignoring HID device, failed to initialize\\n");\n'
     '    else\n'
     '    {\n'
     '        if (silver_pad_notify) EnumWindows(silver_pad_notify_window, 0);\n'
     '        return TRUE;\n'
     '    }\n'),
    ('    update_controller_list();\n'
     '    SetEvent(start_event);\n',
     '    update_controller_list();\n'
     '    silver_pad_notify = silver_pad_notify_wanted();\n'
     '    SetEvent(start_event);\n'),
]
for old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/xinput1_3/main.c is not as expected (silver-pad-notify): ' + old.splitlines()[0].strip())
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# xinput's find_opened_device() said that it had found a pad but not in which slot, so a removed pad's own
# slot was never closed there (its next failed read did that later). With every slot above it in use the
# answer was slot 4, one past the list: try_remove_device() then locked and cleared other data (the debug
# channel), and the thread that watches the pads ended, so later changes were not seen. Newer Wine stores the
# slot; it also cancels the read that is still pending before it frees the buffers, and waits only if there
# was something to cancel.
silver_pad_slot() { # <dlls/xinput1_3/main.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pad-slot v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
edits = [
    ('        else if (!wcsicmp(device_path, controllers[i - 1].device_path)) return TRUE;\n',
     '        else if (!wcsicmp(device_path, controllers[i - 1].device_path))\n'
     '        {\n'
     '            *free_slot = i - 1;  /* Silver Palace, ' + mark + ': try_remove_device() closes this slot */\n'
     '            return TRUE;\n'
     '        }\n'),
    ('    if (find_opened_device(device_path, &i))\n'
     '        controller_destroy(&controllers[i], TRUE);\n',
     '    if (find_opened_device(device_path, &i))\n'
     '        controller_destroy(&controllers[i], FALSE);\n'),
    ('    CancelIoEx(controller->device, &controller->hid.read_ovl);\n'
     '    WaitForSingleObject(controller->hid.read_ovl.hEvent, INFINITE);\n',
     '    if (CancelIoEx(controller->device, &controller->hid.read_ovl))\n'
     '        WaitForSingleObject(controller->hid.read_ovl.hEvent, INFINITE);\n'),
]
for old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/xinput1_3/main.c is not as expected (silver-pad-slot): ' + old.splitlines()[0].strip())
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# A pad whose read fails is closed without controller_disable(), and its "enabled" stayed set. When the read
# failed inside XInputEnable(TRUE), so on a thread of the program, the thread that watches the pads could take
# the closed pad for a live one and wait on its cleared event: the wait failed ("wait failed in the update
# thread, ret 4294967295, error 6"), the thread ended, and the program saw no controller change after that.
# Newer Wine clears "enabled" there too.
silver_pad_wait() { # <dlls/xinput1_3/main.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pad-wait v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
old = ('        if (!already_removed) controller_disable(controller);\n'
       '        CloseHandle(controller->device);\n')
new = ('        if (!already_removed) controller_disable(controller);\n'
       '        controller->enabled = FALSE;  /* Silver Palace, ' + mark + ': the update thread must not wait for it */\n'
       '        CloseHandle(controller->device);\n')
if src.count(old) != 1:
    sys.exit('ERROR: dlls/xinput1_3/main.c is not as expected (silver-pad-wait)')
src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# The update thread wakes when a pad's read_event is set and then reads the result with
# GetOverlappedResult(wait = TRUE), without the pad's lock. XInputEnable on another thread can meanwhile
# cancel that read and start a new one, which resets the event. If the pad has just gone away the new read
# fails at once: the event stays reset, the result stays "pending", and controller_enable() destroys the
# pad. The update thread then waited for that event for good, so no controller change was seen again until
# the program was started again. It only gets here after the event was set, so a result that is still
# pending belongs to a newer read, whose own event wakes the thread again: no need to wait.
silver_pad_nowait() { # <dlls/xinput1_3/main.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pad-nowait v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
old = ('    if (!GetOverlappedResult(controller->device, &controller->hid.read_ovl, &read_len, TRUE))\n'
       '    {\n'
       '        if (GetLastError() == ERROR_OPERATION_ABORTED) return;\n')
new = ('    if (!GetOverlappedResult(controller->device, &controller->hid.read_ovl, &read_len, FALSE))  /* Silver Palace, ' + mark + ' */\n'
       '    {\n'
       '        if (GetLastError() == ERROR_IO_INCOMPLETE) return;  /* ' + mark + ': a newer read, its event wakes us */\n'
       '        if (GetLastError() == ERROR_OPERATION_ABORTED) return;\n')
if src.count(old) != 1:
    sys.exit('ERROR: dlls/xinput1_3/main.c is not as expected (silver-pad-nowait)')
src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# winexinput names the two devices it makes for a pad after the address of the pad's winebus device. When a pad
# goes and another comes quickly, the new winebus device can get the address of the old one while the old
# pair is still there: IoCreateDevice fails ("failed to create gamepad device, status 0xc0000035") and the
# new pad is lost until it is connected again. A number that is new for every pair keeps the names apart;
# nothing else in Wine reads them.
silver_xinput_name() { # <dlls/winexinput.sys>
  python3 -I - "$1/main.c" <<'PY'
import sys
mark = 'silver-xinput-name v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
edits = [
    (r'''    NTSTATUS status;

    swprintf(name, ARRAY_SIZE(name), L"\\Device\\WINEXINPUT#%p&%p&0",
             device->DriverObject, fdo->bus_device);
''',
     r'''    NTSTATUS status;
    static LONG name_index;  /* Silver Palace, ''' + mark + r''': a name is never used twice */
    ULONG index = (ULONG)InterlockedIncrement(&name_index);

    swprintf(name, ARRAY_SIZE(name), L"\\Device\\WINEXINPUT#%p&%p&%lu&0",
             device->DriverObject, fdo->bus_device, index);
'''),
    (r'''    swprintf(name, ARRAY_SIZE(name), L"\\Device\\WINEXINPUT#%p&%p&1",
             device->DriverObject, fdo->bus_device);
''',
     r'''    swprintf(name, ARRAY_SIZE(name), L"\\Device\\WINEXINPUT#%p&%p&%lu&1",
             device->DriverObject, fdo->bus_device, index);
'''),
]
if src.count('static NTSTATUS create_child_pdos(DEVICE_OBJECT *device)\n') != 1:
    sys.exit('ERROR: dlls/winexinput.sys/main.c is not as expected (silver-xinput-name): create_child_pdos')
for old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/winexinput.sys/main.c is not as expected (silver-xinput-name): ' + old.strip().splitlines()[-2].strip())
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# hidclass names a controller's HID device the same way, after the address of its winebus device, and fails
# the same way (STATUS_OBJECT_NAME_COLLISION, 177 and 2100 times in two runs that unplugged and replugged
# a pad all the time): the new pad gets no HID device. The same number in the name helps here too. Nothing
# reads the name back: the ids come from device_id and instance_id, the interface paths from the instance id.
silver_hid_name() { # <dlls/hidclass.sys/pnp.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-hid-name v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
old = r"""    NTSTATUS status;
    INT i;

    for (i = 0; i < fdo->device_desc.CollectionDescLength; ++i)
    {
        if (fdo->device_desc.CollectionDescLength > 1)
            swprintf( pdo_name, ARRAY_SIZE(pdo_name), L"\\Device\\HID#%p&%p&%d", device->DriverObject,
                      fdo->base.hid.PhysicalDeviceObject, i );
        else
            swprintf( pdo_name, ARRAY_SIZE(pdo_name), L"\\Device\\HID#%p&%p", device->DriverObject,
                      fdo->base.hid.PhysicalDeviceObject );
"""
new = r"""    NTSTATUS status;
    INT i;
    static LONG name_index;  /* Silver Palace, """ + mark + r""": a name is never used twice */
    ULONG index = (ULONG)InterlockedIncrement( &name_index );

    for (i = 0; i < fdo->device_desc.CollectionDescLength; ++i)
    {
        if (fdo->device_desc.CollectionDescLength > 1)
            swprintf( pdo_name, ARRAY_SIZE(pdo_name), L"\\Device\\HID#%p&%p&%lu&%d", device->DriverObject,
                      fdo->base.hid.PhysicalDeviceObject, index, i );
        else
            swprintf( pdo_name, ARRAY_SIZE(pdo_name), L"\\Device\\HID#%p&%p&%lu", device->DriverObject,
                      fdo->base.hid.PhysicalDeviceObject, index );
"""
if src.count('static NTSTATUS create_child_pdos( minidriver *minidriver, DEVICE_OBJECT *device )\n') != 1 or src.count(old) != 1:
    sys.exit('ERROR: dlls/hidclass.sys/pnp.c is not as expected (silver-hid-name): create_child_pdos')
src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# winebus names a controller's device after the address of its Unix side too. IRP_MN_REMOVE_DEVICE frees that
# memory before it deletes the old device, so the next controller can get the same address while the old name
# is still taken: IoCreateDevice fails ("failed to create device error", only a FIXME, so easy to miss) and
# winebus drops the new controller. Same number as in the other two names. It comes first because unix_device
# is 64 bits wide, which %p does not read in full in a 32-bit driver.
silver_bus_name() { # <dlls/winebus.sys>
  python3 -I - "$1/main.c" <<'PY'
import sys
mark = 'silver-bus-name v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
old = r"""    swprintf(dev_name, ARRAY_SIZE(dev_name), L"\\Device\\WINEBUS#%p", unix_device);
"""
new = r"""    /* Silver Palace, """ + mark + r""": a name is never used twice */
    swprintf(dev_name, ARRAY_SIZE(dev_name), L"\\Device\\WINEBUS#%lu&%p",
             (ULONG)InterlockedIncrement(&name_index), unix_device);
"""
var = '    WCHAR dev_name[256];\n'
if src.count(old) != 1 or src.count(var) != 1:
    sys.exit('ERROR: dlls/winebus.sys/main.c is not as expected (silver-bus-name)')
src = src.replace(var, var + '    static LONG name_index;\n').replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# hidclass.sys looked at a controller's "removed" flag once at the start of a request and then went on with the
# request queue, the report descriptor and the parent device, while the removal freed them on another thread. With a
# pause put in there (Linux, Wine 11.0, sp-hidstorm.c, freed memory filled) a close at that moment crashed
# winedevice.exe in 4 of 4 runs and an ioctl in 3 of 12; a cancel spun on the lock of a freed queue, so every
# request to every device hung (3 of 12, once more with the ioctl). After: 0 of 32. Without the pause none of it
# was seen. Wine 11.21 has the same code. A request now holds remove_lock shared, the removal waits for it.
silver_hid_remove() { # <dlls/hidclass.sys>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-hid-remove v1'
d = sys.argv[1]
src = {}
for name in ('hid.h', 'device.c', 'pnp.c'):
    with open(d + '/' + name, encoding='utf-8') as f:
        src[name] = f.read()
if all(mark in s for s in src.values()):
    print('already ' + mark)
    sys.exit(0)

def edit(name, what, old, new, count=1):
    if src[name].count(old) != count:
        sys.exit('ERROR: dlls/hidclass.sys/%s is not as expected (silver-hid-remove): %s' % (name, what))
    src[name] = src[name].replace(old, new)

edit('hid.h', 'struct phys_device', r"""    struct list queues;
    BOOL removed;
""", r"""    struct list queues;
    BOOL removed;
    SRWLOCK remove_lock;  /* Silver Palace, """ + mark + r""": shared while a request runs, a removal
                           * sets removed with it exclusive. Never complete an IRP with it exclusive:
                           * a cancel that waits for a request would never end */
""")
edit('hid.h', 'the queue functions', r"""void hid_queue_remove_pending_irps( struct hid_queue *queue );
void hid_queue_destroy( struct hid_queue *queue );
""", r"""void hid_queue_take_pending_irps( struct hid_queue *queue, LIST_ENTRY *irps );
void hid_queue_free( struct hid_queue *queue );
void hid_complete_removed_irps( LIST_ENTRY *irps );
BOOL hid_request_begin( struct phys_device *pdo );
void hid_request_end( struct phys_device *pdo );
void hid_set_removed( struct phys_device *pdo );
""")

edit('device.c', 'read_cancel_routine', r"""    struct hid_queue *queue = irp->Tail.Overlay.OriginalFileObject->FsContext;
    KIRQL irql;

    TRACE("cancel %p IRP on device %p\n", irp, device);

    IoReleaseCancelSpinLock(irp->CancelIrql);

    KeAcquireSpinLock( &queue->lock, &irql );

    RemoveEntryList(&irp->Tail.Overlay.ListEntry);

    KeReleaseSpinLock( &queue->lock, irql );
""", r"""    struct hid_queue *queue = irp->Tail.Overlay.OriginalFileObject->FsContext;
    struct phys_device *pdo = pdo_from_DEVICE_OBJECT( device );
    KIRQL irql, queue_irql;

    TRACE("cancel %p IRP on device %p\n", irp, device);

    IoReleaseCancelSpinLock(irp->CancelIrql);

    /* """ + mark + r""": a removal frees the queues with pdo->lock held, after it took every IRP off
     * them. An IRP that is still on its queue means that the queue is still there. */
    KeAcquireSpinLock( &pdo->lock, &irql );
    if (!IsListEmpty( &irp->Tail.Overlay.ListEntry ))
    {
        KeAcquireSpinLock( &queue->lock, &queue_irql );
        RemoveEntryList(&irp->Tail.Overlay.ListEntry);
        KeReleaseSpinLock( &queue->lock, queue_irql );
    }
    KeReleaseSpinLock( &pdo->lock, irql );
""")
edit('device.c', 'hid_queue_remove_pending_irps', r"""void hid_queue_remove_pending_irps( struct hid_queue *queue )
{
    IRP *irp;

    while ((irp = hid_queue_pop_irp( queue )))
    {
        irp->IoStatus.Status = STATUS_DEVICE_NOT_CONNECTED;
        IoCompleteRequest( irp, IO_NO_INCREMENT );
    }
}

void hid_queue_destroy( struct hid_queue *queue )
{
    hid_queue_remove_pending_irps( queue );
    while (queue->length--) hid_report_decref( queue->reports[queue->length] );
    list_remove( &queue->entry );
    free( queue );
}
""", r"""void hid_queue_take_pending_irps( struct hid_queue *queue, LIST_ENTRY *irps )
{
    IRP *irp;

    while ((irp = hid_queue_pop_irp( queue ))) InsertTailList( irps, &irp->Tail.Overlay.ListEntry );
}

/* the caller has taken it off the device's list, and its IRPs off it */
void hid_queue_free( struct hid_queue *queue )
{
    while (queue->length--) hid_report_decref( queue->reports[queue->length] );
    free( queue );
}

/* call it without pdo->lock: a cancel waits for that lock and keeps the completion of IRPs waiting */
void hid_complete_removed_irps( LIST_ENTRY *irps )
{
    LIST_ENTRY *entry;
    IRP *irp;

    while ((entry = RemoveHeadList( irps )) != irps)
    {
        irp = CONTAINING_RECORD( entry, IRP, Tail.Overlay.ListEntry );
        irp->IoStatus.Status = STATUS_DEVICE_NOT_CONNECTED;
        IoCompleteRequest( irp, IO_NO_INCREMENT );
    }
}

/* """ + mark + r""": a request used to look at removed once and then go on with the queue, the
 * collection and the parent device, which the removal frees on another thread. Now the removal waits. */
BOOL hid_request_begin( struct phys_device *pdo )
{
    AcquireSRWLockShared( &pdo->remove_lock );
    if (!pdo->removed) return TRUE;
    ReleaseSRWLockShared( &pdo->remove_lock );
    return FALSE;
}

void hid_request_end( struct phys_device *pdo )
{
    ReleaseSRWLockShared( &pdo->remove_lock );
}

void hid_set_removed( struct phys_device *pdo )
{
    KIRQL irql;

    AcquireSRWLockExclusive( &pdo->remove_lock );
    KeAcquireSpinLock( &pdo->lock, &irql );  /* for hid_device_queue_input */
    pdo->removed = TRUE;
    KeReleaseSpinLock( &pdo->lock, irql );
    ReleaseSRWLockExclusive( &pdo->remove_lock );
}
""")

check = r"""    KeAcquireSpinLock( &pdo->lock, &irql );
    removed = pdo->removed;
    KeReleaseSpinLock( &pdo->lock, irql );

    if (removed)
    {
"""
edit('device.c', 'the checks for a removed device', check, r"""    if (!hid_request_begin( pdo ))
    {
""", 4)

# pdo_ioctl
edit('device.c', 'the variables of pdo_ioctl', r"""    const WCHAR *str;
    BOOL removed;
    KIRQL irql;
""", r"""    const WCHAR *str;
""")
edit('device.c', 'the end of pdo_ioctl', r"""            status = STATUS_NOT_SUPPORTED;
            break;
        }
    }

    if (status != STATUS_PENDING)
""", r"""            status = STATUS_NOT_SUPPORTED;
            break;
        }
    }
    hid_request_end( pdo );

    if (status != STATUS_PENDING)
""")

# pdo_read
edit('device.c', 'the variables of pdo_read', r"""    HIDP_COLLECTION_DESC *desc = pdo->collection_desc;
    IO_STACK_LOCATION *irpsp = IoGetCurrentIrpStackLocation(irp);
    struct hid_report *report;
    BOOL removed;
    KIRQL irql;
""", r"""    IO_STACK_LOCATION *irpsp = IoGetCurrentIrpStackLocation(irp);
    struct hid_report *report;
    NTSTATUS status;
""")
edit('device.c', 'pdo_read', r"""    if (irpsp->Parameters.Read.Length < desc->InputLength)
    {
        irp->IoStatus.Status""", r"""    if (irpsp->Parameters.Read.Length < pdo->collection_desc->InputLength)
    {
        hid_request_end( pdo );
        irp->IoStatus.Status""")
edit('device.c', 'pdo_read', r"""    if ((report = hid_queue_pop_report( queue )))
    {
        memcpy( irp->AssociatedIrp.SystemBuffer""", r"""    if ((report = hid_queue_pop_report( queue )))
    {
        hid_request_end( pdo );
        memcpy( irp->AssociatedIrp.SystemBuffer""")
edit('device.c', 'pdo_read', r"""    return hid_queue_push_irp( queue, irp );
""", r"""    status = hid_queue_push_irp( queue, irp );
    hid_request_end( pdo );
    return status;
""")

# pdo_write
edit('device.c', 'pdo_write', r"""    NTSTATUS status = hid_device_xfer_report( pdo, IOCTL_HID_WRITE_REPORT, irp );
""", r"""    NTSTATUS status = STATUS_DELETE_PENDING;

    if (hid_request_begin( pdo ))
    {
        status = hid_device_xfer_report( pdo, IOCTL_HID_WRITE_REPORT, irp );
        hid_request_end( pdo );
    }
""")

# pdo_create
edit('device.c', 'the variables of pdo_create', r"""    struct hid_queue *queue;
    BOOL removed;
    KIRQL irql;
""", r"""    struct hid_queue *queue;
    KIRQL irql;
""")
edit('device.c', 'pdo_create', r"""        irp->Tail.Overlay.OriginalFileObject->FsContext = queue;
        irp->IoStatus.Status = STATUS_SUCCESS;
    }
""", r"""        irp->Tail.Overlay.OriginalFileObject->FsContext = queue;
        irp->IoStatus.Status = STATUS_SUCCESS;
    }
    hid_request_end( pdo );
""")

# pdo_close
edit('device.c', 'the variables of pdo_close', r"""    struct phys_device *pdo = pdo_from_DEVICE_OBJECT( device );
    BOOL removed;
    KIRQL irql;
""", r"""    struct phys_device *pdo = pdo_from_DEVICE_OBJECT( device );
    LIST_ENTRY irps;
    KIRQL irql;
""")
edit('device.c', 'pdo_close', r"""        list_remove( &queue->entry );
        KeReleaseSpinLock( &pdo->lock, irql );
        hid_queue_destroy( queue );
    }
""", r"""        list_remove( &queue->entry );
        KeReleaseSpinLock( &pdo->lock, irql );
        InitializeListHead( &irps );
        hid_queue_take_pending_irps( queue, &irps );
        hid_queue_free( queue );
        hid_complete_removed_irps( &irps );
    }
    hid_request_end( pdo );
""")

edit('pnp.c', 'the variables of pdo_pnp', r"""    struct hid_queue *queue, *next;
    KIRQL irql;

    TRACE("irp %p, minor""", r"""    struct hid_queue *queue, *next;
    LIST_ENTRY irps;
    KIRQL irql;

    TRACE("irp %p, minor""")
edit('pnp.c', 'the removal in pdo_pnp', r"""        case IRP_MN_REMOVE_DEVICE:
            send_wm_input_device_change( pdo, GIDC_REMOVAL );
""", r"""        case IRP_MN_REMOVE_DEVICE:
            hid_set_removed( pdo );  /* """ + mark + r""" */
            send_wm_input_device_change( pdo, GIDC_REMOVAL );
""")
edit('pnp.c', 'the queues in pdo_pnp', r"""            KeAcquireSpinLock( &pdo->lock, &irql );
            LIST_FOR_EACH_ENTRY_SAFE( queue, next, &pdo->queues, struct hid_queue, entry )
                hid_queue_destroy( queue );
            KeReleaseSpinLock( &pdo->lock, irql );
""", r"""            InitializeListHead( &irps );
            KeAcquireSpinLock( &pdo->lock, &irql );
            LIST_FOR_EACH_ENTRY_SAFE( queue, next, &pdo->queues, struct hid_queue, entry )
            {
                hid_queue_take_pending_irps( queue, &irps );
                list_remove( &queue->entry );
                hid_queue_free( queue );
            }
            KeReleaseSpinLock( &pdo->lock, irql );
            hid_complete_removed_irps( &irps );
""")
edit('pnp.c', 'the surprise removal in pdo_pnp', r"""            KeAcquireSpinLock( &pdo->lock, &irql );
            pdo->removed = TRUE;
            LIST_FOR_EACH_ENTRY_SAFE( queue, next, &pdo->queues, struct hid_queue, entry )
                hid_queue_remove_pending_irps( queue );
            KeReleaseSpinLock( &pdo->lock, irql );
""", r"""            hid_set_removed( pdo );
            InitializeListHead( &irps );
            KeAcquireSpinLock( &pdo->lock, &irql );
            LIST_FOR_EACH_ENTRY_SAFE( queue, next, &pdo->queues, struct hid_queue, entry )
                hid_queue_take_pending_irps( queue, &irps );
            KeReleaseSpinLock( &pdo->lock, irql );
            hid_complete_removed_irps( &irps );
""")

for name, s in src.items():
    with open(d + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# ntoskrnl keeps the devices whose children changed in a list of plain pointers, and its one device thread
# takes the newest first. hidclass and winexinput put a controller's winebus device there when it starts. If
# that controller goes away right then, winebus puts its bus on top, the thread removes and frees the
# controller's device, and then takes the old entry and works on freed memory. When that thread hangs no
# controller is noticed any more, although winebus still sees them. Keep a reference for every entry and drop
# the entries of a device that was removed. send_pnp_irp also waited for an event that it never handed to the
# request; it would wait for good if a driver answered "pending".
silver_pnp_stale() { # <dlls/ntoskrnl.exe/pnp.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-pnp-stale v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
edits = [
    ('the event of send_pnp_irp',
     """IoBuildSynchronousFsdRequest( IRP_MJ_PNP, device, NULL, 0, NULL, NULL, &irp_status )))
        return STATUS_NO_MEMORY;

    irpsp = IoGetNextIrpStackLocation( irp );
    irpsp->MinorFunction = minor;
""",
     """IoBuildSynchronousFsdRequest( IRP_MJ_PNP, device, NULL, 0, NULL, &event, &irp_status )))
        return STATUS_NO_MEMORY;

    irpsp = IoGetNextIrpStackLocation( irp );
    irpsp->MinorFunction = minor;
"""),
    ('send_remove_device_irp',
     """static void send_remove_device_irp( DEVICE_OBJECT *device, UCHAR code )
{
""",
     """/* Silver Palace, """ + mark + """: forget the invalidated relations of a device that was removed */
static void drop_invalidated_device( DEVICE_OBJECT *device )
{
    size_t i, count = 0, dropped;

    EnterCriticalSection( &invalidated_devices_cs );
    for (i = 0; i < invalidated_devices_count; ++i)
        if (invalidated_devices[i] != device) invalidated_devices[count++] = invalidated_devices[i];
    dropped = invalidated_devices_count - count;
    invalidated_devices_count = count;
    LeaveCriticalSection( &invalidated_devices_cs );

    if (dropped) TRACE( "dropped %Iu entries of removed device %p.\\n", dropped, device );
    while (dropped--) ObDereferenceObject( device );
}

static void send_remove_device_irp( DEVICE_OBJECT *device, UCHAR code )
{
"""),
    ('the end of send_remove_device_irp',
     """    send_pnp_irp( device, code );
}
""",
     """    send_pnp_irp( device, code );
    if (code == IRP_MN_REMOVE_DEVICE) drop_invalidated_device( device );
}
"""),
    ('IoInvalidateDeviceRelations',
     """            invalidated_devices[invalidated_devices_count++] = device_object;
""",
     """            ObReferenceObject( device_object );  /* """ + mark + """: until its relations were handled */
            invalidated_devices[invalidated_devices_count++] = device_object;
"""),
    ('device_enum_thread_proc',
     """        handle_bus_relations( device );
    }
""",
     """        handle_bus_relations( device );
        ObDereferenceObject( device );  /* """ + mark + """ */
    }
"""),
]
for name, old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/ntoskrnl.exe/pnp.c is not as expected (silver-pnp-stale): ' + name)
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# When a program cancels a read (CancelIoEx), wineserver queues the cancel for the driver host with the address
# of the request. If the request ends first, the host frees it, and the cancel that is still on its way then
# works on freed memory, or cancels a newer request that got the same address. A controller that leaves while
# its reads are being cancelled ended winedevice.exe that way, and no controller was seen any more until Wine
# was started again. Every request now has a number of its own, and a cancel only counts while the request with
# that number is still there. wineserver only hands the value back, so nothing changes there.
silver_irp_cancel() { # <dlls/ntoskrnl.exe/ntoskrnl.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-irp-cancel v1'
path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()
if mark in src:
    print('already ' + mark)
    sys.exit(0)
edits = [
    ('struct irp_data',
     """    IRP *irp;
    BOOL async;
    BOOL complete;
};
""",
     """    IRP *irp;
    BOOL async;
    BOOL complete;
    client_ptr_t id;     /* Silver Palace, """ + mark + """: what wineserver knows it by */
    struct list entry;   /* in dispatched_irps */
};
"""),
    ('irp_completion_cs',
     """DECLARE_CRITICAL_SECTION(irp_completion_cs);
""",
     """DECLARE_CRITICAL_SECTION(irp_completion_cs);

/* """ + mark + """: requests that are not completed yet, needs irp_completion_cs */
static struct list dispatched_irps = LIST_INIT( dispatched_irps );
static client_ptr_t last_irp_id;
"""),
    ('free_dispatch_irp',
     """        irp->UserBuffer = NULL;
    }

    free( irp_data );
""",
     """        irp->UserBuffer = NULL;
    }

    list_remove( &irp_data->entry );
    free( irp_data );
"""),
    ('dispatch_irp',
     """    irp_data->complete = FALSE;

""",
     """    irp_data->complete = FALSE;

    EnterCriticalSection( &irp_completion_cs );
    irp_data->id = ++last_irp_id;
    list_add_tail( &dispatched_irps, &irp_data->entry );
    LeaveCriticalSection( &irp_completion_cs );

"""),
    ('dispatch_cancel',
     """    IRP *irp = wine_server_get_ptr( context->params.cancel.irp );

    TRACE( "%p\\n", irp );

    EnterCriticalSection( &irp_completion_cs );
    IoCancelIrp( irp );
    LeaveCriticalSection( &irp_completion_cs );
""",
     """    struct irp_data *irp_data;

    /* """ + mark + """: the request may have been completed and freed in the meantime */
    EnterCriticalSection( &irp_completion_cs );
    LIST_FOR_EACH_ENTRY( irp_data, &dispatched_irps, struct irp_data, entry )
    {
        if (irp_data->id != context->params.cancel.irp) continue;
        TRACE( "%p\\n", irp_data->irp );
        IoCancelIrp( irp_data->irp );  /* may free irp_data */
        break;
    }
    LeaveCriticalSection( &irp_completion_cs );
"""),
    ('wine_ntoskrnl_main_loop',
     """                req->user_ptr = wine_server_client_ptr( irp );
""",
     """                req->user_ptr = context.irp_data->id;  /* """ + mark + """ */
"""),
]
for name, old, new in edits:
    if src.count(old) != 1:
        sys.exit('ERROR: dlls/ntoskrnl.exe/ntoskrnl.c is not as expected (silver-irp-cancel): ' + name)
    src = src.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(src)
print('applied ' + mark)
PY
}

# Three ways to lose the process that all drivers of a program run in (winedevice), seen with a test driver that is started,
# used, stopped and removed from several threads (runtime/test/sp-drvstorm.c); its loss ends every driver in it:
# - A driver was unloaded while the thread that hands out requests was about to call it, or did (4 crashes in 12 s).
#   Windows only unloads a driver that nobody uses. Now no request reaches a driver that is being stopped, and its code
#   and data go away once the request that was on its way is through.
# - A routine for notifications (processes, threads, DLLs, handles) could still run while the driver took it back and was
#   unloaded, and the lists changed under the thread that went through them. Taking one back now waits for it, as on Windows.
# - When the last driver took back its routine for handles, wineserver also stopped telling about new DLLs.
# The waits give up after 5 s, a driver that can't be freed then stays in memory. Newer Wine (11.21) has the first one too.
silver_driver_unload() { # <dlls/ntoskrnl.exe>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-driver-unload v1'
files = {n: open(sys.argv[1] + '/' + n, encoding='utf-8').read() for n in ('ntoskrnl.c', 'ntoskrnl_private.h')}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntoskrnl.exe has only part of ' + mark + ': run fetch for a new tree')

def edit(name, old, new, count=1):
    if files[name].count(old) != count:
        sys.exit('ERROR: dlls/ntoskrnl.exe/%s: %r is not where silver_driver_unload expects it' % (name, old.strip().splitlines()[0]))
    files[name] = files[name].replace(old, new)

def cut(name, start, end, new):
    s = files[name]
    if s.count(start) != 1 or end not in s[s.index(start):]:
        sys.exit('ERROR: dlls/ntoskrnl.exe/%s: %r is not where silver_driver_unload expects it' % (name, start.strip().splitlines()[0]))
    a = s.index(start)
    files[name] = s[:a] + new + s[s.index(end, a):]

edit('ntoskrnl_private.h', """    struct list root_pnp_devices;
};
""", """    struct list root_pnp_devices;
    BOOL unloading;  /* """ + mark + """: gets no more requests */
};

/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: something that is running now and
 * uses a driver's code: 'what' is the driver, one of its routines, or a name for a kind of work */
struct running
{
    struct list entry;
    const void *what;
    ULONG64 id;
    DWORD thread;
};
void begin_running( struct running *run, const void *what );
void end_running( struct running *run );
BOOL wait_not_running( const void *what );
""")

n = 'ntoskrnl.c'
edit(n, """static PLOAD_IMAGE_NOTIFY_ROUTINE load_image_notify_routines[8];
static unsigned int load_image_notify_routine_count;
""", """/* """ + mark + """: what runs now, needs running_cs. The routines for notifications below need it too; an empty
 * slot is NULL. */
static struct list running_list = LIST_INIT( running_list );
static CONDITION_VARIABLE running_cv = CONDITION_VARIABLE_INIT;
static ULONG64 last_running_id;
DECLARE_CRITICAL_SECTION(running_cs);

void begin_running( struct running *run, const void *what )
{
    run->what = what;
    run->thread = GetCurrentThreadId();
    EnterCriticalSection( &running_cs );
    run->id = ++last_running_id;
    list_add_tail( &running_list, &run->entry );
    LeaveCriticalSection( &running_cs );
}

void end_running( struct running *run )
{
    EnterCriticalSection( &running_cs );
    list_remove( &run->entry );
    LeaveCriticalSection( &running_cs );
    WakeAllConditionVariable( &running_cv );
}

/* Wait until other threads are done with what they do now. It only gives up when a thread is stuck. */
BOOL wait_not_running( const void *what )
{
    ULONGLONG now, end = GetTickCount64() + 5000;
    struct running *run;
    ULONG64 last;
    BOOL busy;

    EnterCriticalSection( &running_cs );
    last = last_running_id;
    for (;;)
    {
        busy = FALSE;
        LIST_FOR_EACH_ENTRY( run, &running_list, struct running, entry )
            if (run->what == what && run->id <= last && run->thread != GetCurrentThreadId()) busy = TRUE;
        if (!busy || (now = GetTickCount64()) >= end) break;
        SleepConditionVariableCS( &running_cv, &running_cs, end - now );
    }
    LeaveCriticalSection( &running_cs );
    if (busy) ERR( "%p is still in use after 5 s\\n", what );
    return !busy;
}

/* the routine in a slot, which stays there until end_running() */
static void *begin_routine( struct running *run, void **slot )
{
    void *routine;

    EnterCriticalSection( &running_cs );
    if ((routine = *slot)) begin_running( run, routine );
    LeaveCriticalSection( &running_cs );
    return routine;
}

static NTSTATUS add_routine( void **slots, unsigned int count, void *routine )
{
    NTSTATUS status = STATUS_INSUFFICIENT_RESOURCES;
    unsigned int i;

    EnterCriticalSection( &running_cs );
    for (i = 0; i < count && slots[i]; i++) /* nothing */;
    if (i < count)
    {
        slots[i] = routine;
        status = STATUS_SUCCESS;
    }
    LeaveCriticalSection( &running_cs );
    return status;
}

static NTSTATUS remove_routine( void **slots, unsigned int count, void *routine )
{
    unsigned int i;

    EnterCriticalSection( &running_cs );
    for (i = 0; i < count && slots[i] != routine; i++) /* nothing */;
    if (i < count) slots[i] = NULL;
    LeaveCriticalSection( &running_cs );
    if (i == count) return STATUS_PROCEDURE_NOT_FOUND;
    wait_not_running( routine );
    return STATUS_SUCCESS;
}

static PLOAD_IMAGE_NOTIFY_ROUTINE load_image_notify_routines[8];
""")
edit(n, """static unsigned int ob_op_registration_count;
static ULONG_PTR ob_last_group;
DECLARE_CRITICAL_SECTION(ob_callback_cs);
""", """static ULONG_PTR ob_last_group;
""")
for old in ('process_notify_routine_count', 'process_notify_routine_ex_count', 'thread_notify_routine_count'):
    edit(n, 'static unsigned int ' + old + ';\n', '')

# the calls
for kind, args in (('pre', 'pre'), ('post', 'post')):
    edit(n, """    for (i = 0; i < ob_op_registration_count; i++)
    {
        if (!ob_op_registrations[i].object_type || *ob_op_registrations[i].object_type != type) continue;
        if (!(ob_op_registrations[i].operations & operation)) continue;
        if (!ob_op_registrations[i].%s) continue;
        ob_op_registrations[i].%s( ob_op_registrations[i].context, &information );
    }
""" % (kind, kind), """    for (i = 0; i < ARRAY_SIZE(ob_op_registrations); i++)
    {
        struct ob_op_registration reg;
        struct running run;

        EnterCriticalSection( &running_cs );
        reg = ob_op_registrations[i];
        if (!reg.group || !reg.object_type || *reg.object_type != type || !(reg.operations & operation)) reg.%s = NULL;
        if (reg.%s) begin_running( &run, (void *)reg.group );
        LeaveCriticalSection( &running_cs );
        if (!reg.%s) continue;
        reg.%s( reg.context, &information );
        end_running( &run );
    }
""" % (kind, kind, kind, kind))
edit(n, """    TRACE( "process %p (%s): %u Ex + %u legacy routines\\n", process, process->imageName,
           process_notify_routine_ex_count, process_notify_routine_count );
""", """    TRACE( "process %p (%s)\\n", process, process->imageName );
""")
edit(n, """    TRACE( "thread %p: %u routines\\n", thread, thread_notify_routine_count );
""", """    TRACE( "thread %p\\n", thread );
""")

def call(old, decl, array, args):
    edit(n, old, """    for (i = 0; i < ARRAY_SIZE(%s); i++)
    {
        %s;
        struct running run;

        if (!(routine = begin_routine( &run, (void **)&%s[i] ))) continue;
        routine( %s );
        end_running( &run );
    }
""" % (array, decl, array, args))

call("""    for (i = 0; i < process_notify_routine_ex_count; i++)
        process_notify_routines_ex[i]( process, pid, &info );
""", 'PCREATE_PROCESS_NOTIFY_ROUTINE_EX routine', 'process_notify_routines_ex', 'process, pid, &info')
call("""    for (i = 0; i < process_notify_routine_count; i++)
        process_notify_routines[i]( parent, pid, TRUE );
""", 'PCREATE_PROCESS_NOTIFY_ROUTINE routine', 'process_notify_routines', 'parent, pid, TRUE')
call("""    for (i = 0; i < thread_notify_routine_count; i++)
        thread_notify_routines[i]( id.UniqueProcess, id.UniqueThread, TRUE );
""", 'PCREATE_THREAD_NOTIFY_ROUTINE routine', 'thread_notify_routines', 'id.UniqueProcess, id.UniqueThread, TRUE')
call("""    for (i = 0; i < load_image_notify_routine_count; i++)
        load_image_notify_routines[i]( &name, pid, &info );
""", 'PLOAD_IMAGE_NOTIFY_ROUTINE routine', 'load_image_notify_routines', '&name, pid, &info')
edit(n, """    if (module && load_image_notify_routine_count)
""", """    if (module)
""")
edit(n, """        for (i = 0; i < load_image_notify_routine_count; ++i)
        {
            TRACE("Calling image load notify %p.\\n", load_image_notify_routines[i]);
            load_image_notify_routines[i](&module_name, NULL, &info);
            TRACE("Called image load notify %p.\\n", load_image_notify_routines[i]);
        }
""", """        for (i = 0; i < ARRAY_SIZE(load_image_notify_routines); ++i)
        {
            PLOAD_IMAGE_NOTIFY_ROUTINE routine;
            struct running run;

            if (!(routine = begin_routine( &run, (void **)&load_image_notify_routines[i] ))) continue;
            TRACE("Calling image load notify %p.\\n", routine);
            routine(&module_name, NULL, &info);
            TRACE("Called image load notify %p.\\n", routine);
            end_running( &run );
        }
""")

# registering
edit(n, """    ULONG_PTR group;
    unsigned int i;

    TRACE( "callback %p, handle %p.\\n", callback, handle );
""", """    ULONG_PTR group;
    unsigned int i, slot, unused = 0;

    TRACE( "callback %p, handle %p.\\n", callback, handle );
""")
edit(n, """    EnterCriticalSection( &ob_callback_cs );

    if (ob_op_registration_count + callback->OperationRegistrationCount > ARRAY_SIZE(ob_op_registrations))
    {
        LeaveCriticalSection( &ob_callback_cs );
""", """    EnterCriticalSection( &running_cs );

    for (slot = 0; slot < ARRAY_SIZE(ob_op_registrations); slot++) if (!ob_op_registrations[slot].group) unused++;
    if (callback->OperationRegistrationCount > unused)
    {
        LeaveCriticalSection( &running_cs );
""")
edit(n, """    group = ++ob_last_group;
    for (i = 0; i < callback->OperationRegistrationCount; i++)
    {
""", """    group = ++ob_last_group;
    for (i = slot = 0; i < callback->OperationRegistrationCount; i++)
    {
        while (ob_op_registrations[slot].group) slot++;
""")
edit(n, 'ob_op_registrations[ob_op_registration_count]', 'ob_op_registrations[slot]', 6)
edit(n, """        ob_op_registration_count++;
    }

    LeaveCriticalSection( &ob_callback_cs );

    /* ask the server to forward handle operations from other processes */
    SERVER_START_REQ( ob_register_callbacks )
    {
        req->manager = wine_server_obj_handle( get_device_manager() );
        wine_server_call( req );
    }
    SERVER_END_REQ;
""", """    }

    start_server_notifications();
    LeaveCriticalSection( &running_cs );
""")
cut(n, """    unsigned int i = 0, w = 0;

    TRACE( "(%p)\\n", handle );
""", """/***""", """    unsigned int i;

    TRACE( "(%p)\\n", handle );

    if (!group) return;
    EnterCriticalSection( &running_cs );
    for (i = 0; i < ARRAY_SIZE(ob_op_registrations); i++)
        if (ob_op_registrations[i].group == group) memset( &ob_op_registrations[i], 0, sizeof(ob_op_registrations[i]) );
    stop_server_notifications();
    LeaveCriticalSection( &running_cs );
    wait_not_running( (void *)group );
}

""")
edit(n, """/***********************************************************************
 *           ObRegisterCallbacks (NTOSKRNL.EXE.@)
""", """/* ask the server to forward handle operations and image loads from other processes, needs running_cs */
static void start_server_notifications(void)
{
    SERVER_START_REQ( ob_register_callbacks )
    {
        req->manager = wine_server_obj_handle( get_device_manager() );
        wine_server_call( req );
    }
    SERVER_END_REQ;
}

/* no more of them once no driver wants any, needs running_cs */
static void stop_server_notifications(void)
{
    unsigned int i;

    for (i = 0; i < ARRAY_SIZE(ob_op_registrations); i++) if (ob_op_registrations[i].group) return;
    for (i = 0; i < ARRAY_SIZE(load_image_notify_routines); i++) if (load_image_notify_routines[i]) return;
    SERVER_START_REQ( ob_unregister_callbacks )
    {
        req->manager = wine_server_obj_handle( get_device_manager() );
        wine_server_call( req );
    }
    SERVER_END_REQ;
}

/***********************************************************************
 *           ObRegisterCallbacks (NTOSKRNL.EXE.@)
""")
for array in ('process_notify_routines', 'process_notify_routines_ex'):
    counter = array.replace('routines', 'routine') + '_count'
    edit(n, """    unsigned int i;

    TRACE( "(%%p, %%d)\\n", callback, remove );

    if (remove)
    {
        for (i = 0; i < %s; i++)
            if (%s[i] == callback)
            {
                %s[i] = %s[--%s];
                return STATUS_SUCCESS;
            }
        return STATUS_PROCEDURE_NOT_FOUND;
    }

    if (%s == MAX_PROCESS_NOTIFY_ROUTINES)
        return STATUS_INSUFFICIENT_RESOURCES;

    %s[%s++] = callback;
    return STATUS_SUCCESS;
""" % (counter, array, array, array, counter, counter, array, counter), """    TRACE( "(%%p, %%d)\\n", callback, remove );

    if (remove) return remove_routine( (void **)%s, ARRAY_SIZE(%s), callback );
    return add_routine( (void **)%s, ARRAY_SIZE(%s), callback );
""" % (array, array, array, array))
edit(n, """    if (thread_notify_routine_count == MAX_THREAD_NOTIFY_ROUTINES)
        return STATUS_INSUFFICIENT_RESOURCES;

    thread_notify_routines[thread_notify_routine_count++] = NotifyRoutine;
    return STATUS_SUCCESS;
""", """    return add_routine( (void **)thread_notify_routines, ARRAY_SIZE(thread_notify_routines), NotifyRoutine );
""")
edit(n, """    unsigned int i;

    TRACE( "(%p)\\n", NotifyRoutine );

    for (i = 0; i < thread_notify_routine_count; i++)
        if (thread_notify_routines[i] == NotifyRoutine)
        {
            thread_notify_routines[i] = thread_notify_routines[--thread_notify_routine_count];
            return STATUS_SUCCESS;
        }
    return STATUS_PROCEDURE_NOT_FOUND;
""", """    TRACE( "(%p)\\n", NotifyRoutine );

    return remove_routine( (void **)thread_notify_routines, ARRAY_SIZE(thread_notify_routines), NotifyRoutine );
""")
edit(n, """    unsigned int i;

    TRACE("routine %p.\\n", routine);

    for (i = 0; i < load_image_notify_routine_count; ++i)
        if (load_image_notify_routines[i] == routine)
        {
            --load_image_notify_routine_count;
            memmove(&load_image_notify_routines[i], &load_image_notify_routines[i + 1],
                    sizeof(*load_image_notify_routines) * (load_image_notify_routine_count - i));
            return STATUS_SUCCESS;
        }
    return STATUS_PROCEDURE_NOT_FOUND;
""", """    NTSTATUS status;

    TRACE("routine %p.\\n", routine);

    if ((status = remove_routine( (void **)load_image_notify_routines, ARRAY_SIZE(load_image_notify_routines), routine ))) return status;
    EnterCriticalSection( &running_cs );
    stop_server_notifications();
    LeaveCriticalSection( &running_cs );
    return STATUS_SUCCESS;
""")
edit(n, """    FIXME("routine %p, flags %Ix semi-stub.\\n", routine, flags);

    if (load_image_notify_routine_count == ARRAY_SIZE(load_image_notify_routines))
        return STATUS_INSUFFICIENT_RESOURCES;

    load_image_notify_routines[load_image_notify_routine_count++] = routine;

    /* ask the server to forward image loads from other processes */
    SERVER_START_REQ( ob_register_callbacks )
    {
        req->manager = wine_server_obj_handle( get_device_manager() );
        wine_server_call( req );
    }
    SERVER_END_REQ;

    return STATUS_SUCCESS;
""", """    NTSTATUS status;

    FIXME("routine %p, flags %Ix semi-stub.\\n", routine, flags);

    EnterCriticalSection( &running_cs );
    if (!(status = add_routine( (void **)load_image_notify_routines, ARRAY_SIZE(load_image_notify_routines), routine )))
        start_server_notifications();
    LeaveCriticalSection( &running_cs );
    return status;
""")

# requests and the end of a driver
edit(n, """static NTSTATUS dispatch_irp( DEVICE_OBJECT *device, IRP *irp, struct dispatch_context *context )
{
""", """static const char requests[] = "requests";  /* the main loop has or gets one, for wait_not_running() */
static NTSTATUS WINAPI unhandled_irp( DEVICE_OBJECT *device, IRP *irp );

static NTSTATUS dispatch_irp( DEVICE_OBJECT *device, IRP *irp, struct dispatch_context *context )
{
    struct wine_driver *driver = CONTAINING_RECORD( device->DriverObject, struct wine_driver, driver_obj );
    struct running run;
    BOOL unloading;
""")
edit(n, """    KeEnterCriticalRegion();
    status = IoCallDriver( device, irp );
    KeLeaveCriticalRegion();
""", """    EnterCriticalSection( &running_cs );
    if (!(unloading = driver->unloading)) begin_running( &run, driver );
    LeaveCriticalSection( &running_cs );
    if (unloading)
    {
        --irp->CurrentLocation;  /* as IoCallDriver does */
        --irp->Tail.Overlay.CurrentStackLocation;
        status = unhandled_irp( device, irp );
    }
    else
    {
        KeEnterCriticalRegion();
        status = IoCallDriver( device, irp );
        KeLeaveCriticalRegion();
        end_running( &run );
    }
""")
edit(n, """    driver->driver_obj.DriverUnload( &driver->driver_obj );

""", """    EnterCriticalSection( &running_cs );
    driver->unloading = TRUE;
    LeaveCriticalSection( &running_cs );
    wait_not_running( driver );

    driver->driver_obj.DriverUnload( &driver->driver_obj );

""")
edit(n, """    FreeLibrary( ldr->DllBase );
    IoDeleteDriver( &driver->driver_obj );
""", """    /* its devices are gone, but a request for one may already be on its way */
    if (wait_not_running( requests )) FreeLibrary( ldr->DllBase );
    else ObReferenceObject( &driver->driver_obj );  /* keep both */
    IoDeleteDriver( &driver->driver_obj );
""")
edit(n, """    struct wine_driver *driver;
    HANDLE handles[2];
""", """    struct wine_driver *driver;
    struct running run;
    HANDLE handles[2];
""")
edit(n, """        EnterCriticalSection( &irp_completion_cs );

        SERVER_START_REQ( get_next_device_request )
""", """        begin_running( &run, requests );
        EnterCriticalSection( &irp_completion_cs );

        SERVER_START_REQ( get_next_device_request )
""")
edit(n, """            status = dispatch_funcs[context.params.type]( &context );
            if (!context.in_buff) context.in_size = 4096;
            break;
""", """            status = dispatch_funcs[context.params.type]( &context );
            end_running( &run );
            if (!context.in_buff) context.in_size = 4096;
            break;
""")
edit(n, """            context.in_buff = NULL;
            /* restart with larger buffer */
            break;
        case STATUS_PENDING:
""", """            context.in_buff = NULL;
            end_running( &run );
            /* restart with larger buffer */
            break;
        default:
            end_running( &run );
            break;
        case STATUS_PENDING:
            end_running( &run );
""")
for name, s in files.items():
    with open(sys.argv[1] + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# wineserver tells every driver that asked about each process or thread that is opened, and Wine then opens that process
# or thread itself to hand it to the driver. wineserver left out what the same driver host opened, but with two hosts
# (each driver without a load order group has its own) every report made the other one open it again, for ever: both and
# wineserver were busy all the time, new requests waited behind the queue, and a third host made it grow. What any of
# these hosts opens is no longer reported, and a driver that only asked for loaded DLLs doesn't open anything.
# With two hosts only the first one was told the names of loaded DLLs, the others got an empty one. And wineserver took a
# host that wanted no more reports off its list twice, which wrote to the entries (maybe freed) that were next to it before:
# other hosts got no more reports either, and one that asked again got none.
silver_driver_echo() { # <Wine source directory>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-driver-echo v1'
edits = {
    'server/device.c': [
        ("""    if (list_empty( &ob_managers )) return;

    memset( &params, 0, sizeof(params) );
    params.ob.type        = IRP_CALL_OB;
""", """    if (list_empty( &ob_managers )) return;

    /* Not a handle that a driver host opened: ntoskrnl opens the process or thread a notification is about to hand it
     * to the driver's callbacks, and reporting that would queue the next notification, endlessly.
     * Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: nor to the other hosts, whose
     * opens would come back here. */
    LIST_FOR_EACH_ENTRY( manager, &ob_managers, struct device_manager, ob_entry )
        if (current && get_process_id( current->process ) == manager->ob_host) return;

    memset( &params, 0, sizeof(params) );
    params.ob.type        = IRP_CALL_OB;
"""),
        ("""        /* Not a handle the driver host opened itself: ntoskrnl opens the process or thread a
         * notification is about to hand it to the driver's callbacks, and reporting that open
         * would queue the next notification, endlessly. */
        if (current && get_process_id( current->process ) == manager->ob_host) continue;
""", ''),
        ("""    else if (!list_empty( &manager->ob_entry )) list_remove( &manager->ob_entry );
""", """    else if (!list_empty( &manager->ob_entry ))
    {
        list_remove( &manager->ob_entry );
        list_init( &manager->ob_entry );  /* """ + mark + """: it is looked at and removed again later */
    }
"""),
        ("""    if (list_empty( &ob_managers )) return;
    if (!(iosb = create_iosb_buffer( name, name_len ))) return;
""", """    if (list_empty( &ob_managers )) return;
"""),
        ("""        if ((irp = create_irp( NULL, &params, NULL )))
        {
            irp->iosb = (struct iosb *)grab_object( iosb );
            add_irp_to_queue( manager, irp, NULL );
            release_object( irp );
        }
    }
    release_object( iosb );
}
""", """        /* """ + mark + """: a name for each host, the first one to get its request takes it away */
        if (!(iosb = create_iosb_buffer( name, name_len ))) return;
        if ((irp = create_irp( NULL, &params, NULL )))
        {
            irp->iosb = (struct iosb *)grab_object( iosb );
            add_irp_to_queue( manager, irp, NULL );
            release_object( irp );
        }
        release_object( iosb );
    }
}
"""),
    ],
    'dlls/ntoskrnl.exe/ntoskrnl.c': [
        ("""    void *object = NULL;
    HANDLE handle;

    if (context->params.ob.object_type == OBJ_NOTIFY_PROCESS)
    {
""", """    void *object = NULL;
    HANDLE handle;
    unsigned int i;

    /* """ + mark + """: wineserver sends these to a driver that only asked for loaded images too */
    EnterCriticalSection( &running_cs );
    for (i = 0; i < ARRAY_SIZE(ob_op_registrations) && !ob_op_registrations[i].group; i++) /* nothing */;
    LeaveCriticalSection( &running_cs );
    if (i == ARRAY_SIZE(ob_op_registrations)) return STATUS_SUCCESS;

    if (context->params.ob.object_type == OBJ_NOTIFY_PROCESS)
    {
"""),
    ],
}
files = {n: open(sys.argv[1] + '/' + n, encoding='utf-8').read() for n in edits}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: the tree has only part of ' + mark + ': run fetch for a new tree')
for name, changes in edits.items():
    for old, new in changes:
        if files[name].count(old) != 1:
            sys.exit('ERROR: %s: %r is not where silver_driver_echo expects it' % (name, old.strip().splitlines()[0]))
        files[name] = files[name].replace(old, new)
for name, s in files.items():
    with open(sys.argv[1] + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# A kernel timer that a driver sets again just as it fires stopped the process that all drivers run in: KeSetTimerEx held
# the lock that the timer's callback was waiting for, and waited for that callback. A driver that cancelled a timer from the
# timer's own routine waited for itself. Now a timer that is set again or cancelled is just taken off a list, and a callback
# that comes too late does nothing, as on Windows: KeCancelTimer doesn't wait, KeFlushQueuedDpcs does (it was a stub), and
# a driver is unloaded after such a wait. After its routine has started a timer that fires once is not touched any more, so
# the routine may free it, and it no longer counts as set. Still like this in Wine 11.21.
silver_driver_timer() { # <dlls/ntoskrnl.exe>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-driver-timer v1'
files = {n: open(sys.argv[1] + '/' + n, encoding='utf-8').read() for n in ('sync.c', 'ntoskrnl.c', 'ntoskrnl_private.h')}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntoskrnl.exe has only part of ' + mark + ': run fetch for a new tree')

def edit(name, old, new):
    if files[name].count(old) != 1:
        sys.exit('ERROR: dlls/ntoskrnl.exe/%s: %r is not where silver_driver_timer expects it' % (name, old.strip().splitlines()[0]))
    files[name] = files[name].replace(old, new)

def cut(start, end, new):
    s = files['sync.c']
    if s.count(start) != 1 or end not in s[s.index(start):]:
        sys.exit('ERROR: dlls/ntoskrnl.exe/sync.c: %r is not where silver_driver_timer expects it' % start.strip().splitlines()[0])
    a = s.index(start)
    files['sync.c'] = s[:a] + new + s[s.index(end, a):]

cut("""static void CALLBACK ke_timer_complete_proc(""", """/***********************************************************************
 *           KeInitializeTimerEx """, """/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: the timers that are set, needs
 * sync_cs. A callback only trusts this list, its timer may be cancelled, set again or freed by then. */
struct active_timer
{
    struct list entry;
    KTIMER *timer;
    KDPC *dpc;
    LONG period;
    TP_TIMER *tp;
};
static struct list active_timers = LIST_INIT( active_timers );
static const char dpcs[] = "dpcs";  /* for wait_not_running() */

/* take a timer off the list; the caller closes what it returns, without the lock */
static TP_TIMER *remove_active_timer( const KTIMER *timer )
{
    struct active_timer *active;

    LIST_FOR_EACH_ENTRY( active, &active_timers, struct active_timer, entry )
    {
        TP_TIMER *tp = active->tp;

        if (active->timer != timer) continue;
        list_remove( &active->entry );
        free( active );
        return tp;
    }
    return NULL;
}

static void close_timer( TP_TIMER *tp )
{
    if (!tp) return;
    SetThreadpoolTimer( tp, NULL, 0, 0 );
    CloseThreadpoolTimer( tp );
}

static void CALLBACK ke_timer_complete_proc(PTP_CALLBACK_INSTANCE instance, void *context, PTP_TIMER tp_timer)
{
    PKDEFERRED_ROUTINE routine = NULL;
    struct active_timer *active;
    void *args[3] = { NULL };
    TP_TIMER *done = NULL;
    HANDLE event = NULL;
    struct running run;
    KDPC *dpc = NULL;
    KTIMER *timer;

    TRACE("instance %p, tp_timer %p.\\n", instance, tp_timer);

    EnterCriticalSection( &sync_cs );
    LIST_FOR_EACH_ENTRY( active, &active_timers, struct active_timer, entry ) if (active->tp == tp_timer) break;
    if (&active->entry == &active_timers)
    {
        LeaveCriticalSection( &sync_cs );  /* cancelled or set again just now */
        return;
    }
    timer = active->timer;
    if ((dpc = active->dpc) && (routine = dpc->DeferredRoutine))
    {
        args[0] = dpc->DeferredContext;
        args[1] = dpc->SystemArgument1;
        args[2] = dpc->SystemArgument2;
    }
    timer->Header.SignalState = TRUE;
    /* threads that wait already go on after the routine */
    if (timer->Header.WaitListHead.Blink)
        DuplicateHandle( GetCurrentProcess(), timer->Header.WaitListHead.Blink, GetCurrentProcess(), &event, 0, FALSE, DUPLICATE_SAME_ACCESS );
    if (!active->period)
    {
        timer->Header.Inserted = FALSE;
        done = remove_active_timer( timer );
    }
    begin_running( &run, dpcs );
    LeaveCriticalSection( &sync_cs );

    if (routine)
    {
        TRACE("Calling dpc->DeferredRoutine %p, dpc->DeferredContext %p.\\n", routine, args[0]);
        routine( dpc, args[0], args[1], args[2] );
    }
    end_running( &run );
    if (event)
    {
        SetEvent( event );
        CloseHandle( event );
    }
    if (done) CloseThreadpoolTimer( done );
}

/***********************************************************************
 *           KeFlushQueuedDpcs   (NTOSKRNL.EXE.@)
 */
void WINAPI KeFlushQueuedDpcs(void)
{
    TRACE("\\n");
    wait_not_running( dpcs );
}

""")
cut("""    BOOL ret;

    TRACE("timer %p, duetime %s, period %ld, dpc %p.\\n",
""", """/***********************************************************************
 *           KeDelayExecutionThread """, """    struct active_timer *active;
    TP_TIMER *old;
    BOOL ret;

    TRACE("timer %p, duetime %s, period %ld, dpc %p.\\n",
        timer, wine_dbgstr_longlong(duetime.QuadPart), period, dpc);

    EnterCriticalSection( &sync_cs );
    old = remove_active_timer( timer );
    ret = timer->Header.Inserted;
    timer->DueTime.QuadPart = duetime.QuadPart;
    timer->Period = period;
    timer->Dpc = dpc;
    timer->Header.SignalState = FALSE;
    if (timer->Header.WaitListHead.Blink) ResetEvent( timer->Header.WaitListHead.Blink );

    if ((active = malloc( sizeof(*active) )) && (active->tp = CreateThreadpoolTimer( ke_timer_complete_proc, NULL, NULL )))
    {
        active->timer = timer;
        active->dpc = dpc;
        active->period = period;
        list_add_tail( &active_timers, &active->entry );
        timer->Header.Inserted = TRUE;
        SetThreadpoolTimer( active->tp, (FILETIME *)&duetime, period, 0 );
    }
    else
    {
        ERR("Could not create thread pool timer.\\n");
        free( active );
        timer->Header.Inserted = FALSE;
    }
    LeaveCriticalSection( &sync_cs );
    close_timer( old );
    return ret;
}

BOOLEAN WINAPI KeCancelTimer( KTIMER *timer )
{
    TP_TIMER *old;
    BOOL ret;

    TRACE("timer %p.\\n", timer);

    EnterCriticalSection( &sync_cs );
    old = remove_active_timer( timer );
    ret = timer->Header.Inserted;
    timer->Header.Inserted = FALSE;
    LeaveCriticalSection( &sync_cs );
    close_timer( old );
    return ret;
}

""")
edit('ntoskrnl.c', """/*********************************************************************
 *           KeFlushQueuedDpcs    (NTOSKRNL.@)
 */
void WINAPI KeFlushQueuedDpcs(void)
{
    FIXME("stub!\\n");
}

""", "")
edit('ntoskrnl.c', """    /* its devices are gone, but a request for one may already be on its way */
""", """    KeFlushQueuedDpcs();  /* """ + mark + """ */
    /* its devices are gone, but a request for one may already be on its way */
""")
edit('ntoskrnl_private.h', """BOOL wait_not_running( const void *what );
""", """BOOL wait_not_running( const void *what );
void WINAPI KeFlushQueuedDpcs(void);  /* """ + mark + """ */
""")
for name, s in files.items():
    with open(sys.argv[1] + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# A program's StartService waited 3 s at most for another service that was being started, then failed (ERROR_SERVICE_DATABASE_LOCKED).
# A service that starts for the first time under Rosetta can take 20 s (CrossOver gives it 40 s for that reason), and in that
# time nothing else could be started, not even RpcSs, which COM starts when it needs it. Windows has no such limit. It waits
# 30 s now: less than the 40 s, so a service that starts another one before it answers itself still gets there. And a
# service that runs already says so at once. Still like this in Wine 11.21. Test: runtime/test/sp-svcwait.c.
silver_dsound_release() { # <dlls/dsound>
  python3 -I - "$1/dsound.c" <<'PY'
import sys
mark = 'silver-dsound-release v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
edits = (
("""    ref = InterlockedDecrement(&(device->ref));
    TRACE("(%p) ref %ld\\n", device, ref);
    if (!ref) {
        int i;
""", """    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: the last use goes away
     * together with the entry in the list, or DirectSoundDevice_Initialize takes this device while it is destroyed */
    EnterCriticalSection(&DSOUND_renderers_lock);
    ref = InterlockedDecrement(&(device->ref));
    if (!ref) list_remove(&device->entry);
    LeaveCriticalSection(&DSOUND_renderers_lock);
    TRACE("(%p) ref %ld\\n", device, ref);
    if (!ref) {
        int i;
"""),
("""        EnterCriticalSection(&DSOUND_renderers_lock);
        list_remove(&device->entry);
        LeaveCriticalSection(&DSOUND_renderers_lock);

""", ""),
)
for old, new in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: dsound.c: %r is not where silver_dsound_release expects it' % old.strip().splitlines()[0])
for old, new in edits:
    s = s.replace(old, new)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

silver_sound_missing() { # <source folder>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-sound-missing v1'
note = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': '
faudio = 'libs/faudio/src/FAudio_platform_win32.c'
xaudio = 'dlls/xaudio2_7/xaudio_dll.c'
edits = {
faudio: (
# the device's thread: nothing to play on
("""	IAudioRenderClient *render_client;
	HRESULT hr = S_OK;
	UINT frames, padding = 0;
""", """	IAudioRenderClient *render_client = NULL;
	HRESULT hr = S_OK;
	UINT frames = 0, padding = 0;
"""),
("""	FAudio_assert(!FAILED(hr) && "Failed to get IAudioRenderClient service!");
""", """	""" + note + """the device can be gone by now */
	if (FAILED(hr))
	{
		FAudio_free(args);
		return 0;
	}
"""),
# opening the device
("""	hr = FAudio_OpenDevice(deviceIndex, &device);
	FAudio_assert(!FAILED(hr) && "Failed to get audio device!");
""", """	""" + note + """no device, no crash.
	 * FAudio_CreateMasteringVoice turns the missing platformDevice into an error. */
	hr = FAudio_OpenDevice(deviceIndex, &device);
	if (FAILED(hr)) goto failed;
"""),
("""		(void **)&data->client
	);
	FAudio_assert(!FAILED(hr) && "Failed to create audio client!");
	IMMDevice_Release(device);
""", """		(void **)&data->client
	);
	IMMDevice_Release(device);
	if (FAILED(hr)) goto failed;
"""),
("""	FAudio_assert(!FAILED(hr) && "Failed to initialize audio client!");
""", """	if (FAILED(hr)) goto failed;
"""),
("""	FAudio_assert(!FAILED(hr) && "Failed to set audio client event!");
""", """	if (FAILED(hr)) goto failed;
"""),
("""	*updateSize = args->updateSize;
	*platformDevice = data;
	return;
}
""", """	*updateSize = args->updateSize;
	*platformDevice = data;
	return;

failed:
	if (data->client) IAudioClient_Release(data->client);
	CloseHandle(data->stopEvent);
	CloseHandle(audioEvent);
	FAudio_free(data);
	FAudio_free(args);
	FAudio_PlatformRelease();
}
"""),
# asking for its format
("""	hr = FAudio_OpenDevice(index, &device);
	FAudio_assert(!FAILED(hr) && "Failed to get audio endpoint!");
""", """	""" + note + """the device can go away between any two of these calls */
	hr = FAudio_OpenDevice(index, &device);
	if (FAILED(hr))
	{
		FAudio_PlatformRelease();
		return FAUDIO_E_DEVICE_INVALIDATED;
	}
"""),
("""	FAudio_assert(!FAILED(hr) && "Failed to open device property store!");
	hr = IPropertyStore_GetValue(properties, (PROPERTYKEY*)&DEVPKEY_Device_FriendlyName, &deviceName);
	FAudio_assert(!FAILED(hr) && "Failed to get audio device friendly name!");
	lstrcpynW((LPWSTR)details->DisplayName, deviceName.pwszVal, ARRAYSIZE(details->DisplayName) - 1);
	PropVariantClear(&deviceName);
	IPropertyStore_Release(properties);
""", """	if (SUCCEEDED(hr))
	{
		hr = IPropertyStore_GetValue(properties, (PROPERTYKEY*)&DEVPKEY_Device_FriendlyName, &deviceName);
		if (SUCCEEDED(hr) && deviceName.vt == VT_LPWSTR)
			lstrcpynW((LPWSTR)details->DisplayName, deviceName.pwszVal, ARRAYSIZE(details->DisplayName) - 1);
		if (SUCCEEDED(hr)) PropVariantClear(&deviceName);
		IPropertyStore_Release(properties);
	}
"""),
("""	FAudio_assert(!FAILED(hr) && "Failed to activate audio client!");

	hr = IAudioClient_GetMixFormat(client, &format);
	FAudio_assert(!FAILED(hr) && "Failed to get audio client mix format!");
""", """	if (FAILED(hr))
	{
		IMMDevice_Release(device);
		FAudio_PlatformRelease();
		return FAUDIO_E_DEVICE_INVALIDATED;
	}

	hr = IAudioClient_GetMixFormat(client, &format);
	if (FAILED(hr))
	{
		IAudioClient_Release(client);
		IMMDevice_Release(device);
		FAudio_PlatformRelease();
		return FAUDIO_E_DEVICE_INVALIDATED;
	}
"""),
),
xaudio: (
("""    IXAudio2Impl *This = impl_from_IXAudio2(iface);
    FAudioEffectChain *chain;

    TRACE("(%p)->(%p, %u, %u, 0x%x, %p)\\n", This,
""", """    IXAudio2Impl *This = impl_from_IXAudio2(iface);
    FAudioEffectChain *chain;
    HRESULT hr;

    TRACE("(%p)->(%p, %u, %u, 0x%x, %p)\\n", This,
"""),
("""    FAudio_CreateMasteringVoice8(This->faudio, &This->mst.faudio_voice, inputChannels,
""", """    hr = FAudio_CreateMasteringVoice8(This->faudio, &This->mst.faudio_voice, inputChannels,
"""),
("""    FAudio_CreateMasteringVoice(This->faudio, &This->mst.faudio_voice, inputChannels,
""", """    hr = FAudio_CreateMasteringVoice(This->faudio, &This->mst.faudio_voice, inputChannels,
"""),
("""    This->mst.in_use = TRUE;
""", """    """ + note + """without an output there is no voice */
    if (FAILED(hr))
    {
        WARN("no mastering voice, hr %#lx\\n", hr);
        free_effect_chain(This->mst.effect_chain);
        This->mst.effect_chain = NULL;
        LeaveCriticalSection(&This->mst.lock);
        *ppMasteringVoice = NULL;
        return hr;
    }

    This->mst.in_use = TRUE;
"""),
),
}
out = {}
for name in edits:
    with open(sys.argv[1] + '/' + name, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ' ' + name)
        continue
    for old, new in edits[name]:
        if s.count(old) != 1:
            sys.exit('ERROR: %s: %r is not where silver_sound_missing expects it' % (name, old.strip().splitlines()[0]))
        s = s.replace(old, new)
    out[name] = s
for name in out:
    with open(sys.argv[1] + '/' + name, 'w', encoding='utf-8') as f:
        f.write(out[name])
    print('applied ' + mark + ' ' + name)
PY
}

silver_rpc_group() { # <dlls/rpcrt4/rpc_assoc.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-rpc-group v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)

def swap(s, old, new, what):
    if s.count(old) != 1:
        sys.exit('ERROR: rpc_assoc.c: ' + what + ' is not where silver_rpc_group expects it')
    return s.replace(old, new)

s = swap(s, """    RpcConnection *NewConnection;
    RPC_STATUS status;

    *Connection = RpcAssoc_GetIdleConnection(""", """    RpcConnection *NewConnection;
    RPC_STATUS status;
    BOOL first;

    *Connection = RpcAssoc_GetIdleConnection(""", 'the start of RpcAssoc_GetClientConnection')
s = swap(s, """    NewConnection->assoc = assoc;
    status = RPCRT4_OpenClientConnection(NewConnection);
""", """    /* counted from here on, because RPCRT4_ReleaseConnection counts down for one that failed as well */
    NewConnection->assoc = assoc;
    InterlockedIncrement(&assoc->connection_cnt);
    status = RPCRT4_OpenClientConnection(NewConnection);
""", 'the open of a new connection')
s = swap(s, """    status = RpcAssoc_BindConnection(assoc, NewConnection, InterfaceId, TransferSyntax);
    if (status != RPC_S_OK)
    {
        RPCRT4_ReleaseConnection(NewConnection);
        return status;
    }

    InterlockedIncrement(&assoc->connection_cnt);

""", """    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: the server gives the
       first connection a number and the others have to name it. Two first ones at a time got two numbers, and a handle
       opened through one of them was invalid through the other. */
    EnterCriticalSection(&assoc->cs);
    first = !assoc->assoc_group_id;
    if (!first) LeaveCriticalSection(&assoc->cs);
    status = RpcAssoc_BindConnection(assoc, NewConnection, InterfaceId, TransferSyntax);
    if (first)
    {
        if (status == RPC_S_OK) assoc->assoc_group_id = NewConnection->assoc_group_id;
        LeaveCriticalSection(&assoc->cs);
    }
    if (status != RPC_S_OK)
    {
        RPCRT4_ReleaseConnection(NewConnection);
        return status;
    }

""", 'the bind of a new connection')
s = swap(s, """    if (InterlockedDecrement(&assoc->connection_cnt))
        return;

    TRACE("Last %p connection released\\n", assoc);
    assoc->assoc_group_id = 0;
""", """    EnterCriticalSection(&assoc->cs);
    if (!InterlockedDecrement(&assoc->connection_cnt))
    {
        TRACE("Last %p connection released\\n", assoc);
        assoc->assoc_group_id = 0;
    }
    LeaveCriticalSection(&assoc->cs);
""", 'RpcAssoc_ConnectionReleased')
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}
silver_rpc_binding() { # <dlls/rpcrt4>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-rpc-binding v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: rpcrt4/' + name + ' is not as silver_rpc_binding expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

edit('ndr_stubless.c', [("""            hbinding = client_get_handle(stub_msg, proc_header, handle_format);
""", """        {
            /* """ + where + """: the cleanup below gives back
               what it finds here. It had a copy from before there was a handle. */
            hbinding = client_get_handle(stub_msg, proc_header, handle_format);
            finally_ctx.hbinding = hbinding;
        }
""")])
edit('rpc_assoc.h', [("""ULONG RpcAssoc_Release(RpcAssoc *assoc);
""", """void RpcAssoc_AddRef(RpcAssoc *assoc); /* """ + where + """ */
ULONG RpcAssoc_Release(RpcAssoc *assoc);
""")])
edit('rpc_assoc.c', [("""ULONG RpcAssoc_Release(RpcAssoc *assoc)
{
""", """/* """ + where + """ */
void RpcAssoc_AddRef(RpcAssoc *assoc)
{
    EnterCriticalSection(&assoc_list_cs);
    assoc->refs++;
    LeaveCriticalSection(&assoc_list_cs);
}

ULONG RpcAssoc_Release(RpcAssoc *assoc)
{
""")])
edit('rpc_binding.c', [("""  if (SrcBinding->Assoc) SrcBinding->Assoc->refs++;
""", """  /* """ + where + """: this counted without the lock */
  if (SrcBinding->Assoc) RpcAssoc_AddRef(SrcBinding->Assoc);
""")])
PY
}
silver_service_link() { # <dlls/sechost/service.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-service-link v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)

def swap(old, new, what):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: sechost/service.c: ' + what + ' is not where silver_service_link expects it')
    s = s.replace(old, new)

swap("""static handle_t rpc_wstr_bind( RPC_WSTR str )
""", """/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: hold on to the connection to this
   machine's service manager, so that looking at the services every now and then does not make a new one each time */
static handle_t keep_link( const void *machine, handle_t rpc_handle )
{
    static void *kept;
    handle_t copy;

    if (!machine && !kept && !RpcBindingCopy( rpc_handle, &copy ) && InterlockedCompareExchangePointer( &kept, copy, NULL ))
        RpcBindingFree( &copy );
    return rpc_handle;
}

static handle_t rpc_wstr_bind( RPC_WSTR str )
""", 'rpc_wstr_bind')
for call in ('W', 'A'):
    head, tail = s.split('RpcBindingFromStringBinding' + call + '( binding_str, &rpc_handle );', 1)
    if tail.count('    return rpc_handle;\n') < 1:
        sys.exit('ERROR: sechost/service.c: the end of the ' + call + ' bind is not where silver_service_link expects it')
    s = head + 'RpcBindingFromStringBinding' + call + '( binding_str, &rpc_handle );' + tail.replace(
        '    return rpc_handle;\n', '    return keep_link( str, rpc_handle );\n', 1)
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}
silver_wmi_leak() { # <dlls/wbemprox/builtin.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-wmi-leak v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """    { L"Manufacturer",              CIM_STRING },
    { L"Model",                     CIM_STRING },
    { L"Name",                      CIM_STRING|COL_FLAG_DYNAMIC },
    { L"NumberOfLogicalProcessors", CIM_UINT32 },
"""
new = """    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: these two are copies that
       have to be freed with the row */
    { L"Manufacturer",              CIM_STRING|COL_FLAG_DYNAMIC },
    { L"Model",                     CIM_STRING|COL_FLAG_DYNAMIC },
    { L"Name",                      CIM_STRING|COL_FLAG_DYNAMIC },
    { L"NumberOfLogicalProcessors", CIM_UINT32 },
"""
if s.count(old) != 1:
    sys.exit('ERROR: wbemprox/builtin.c: Win32_ComputerSystem is not where silver_wmi_leak expects it')
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s.replace(old, new))
print('applied ' + mark)
PY
}
silver_socket_close() { # <.>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-socket-close v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: ' + name + ' is not as silver_socket_close expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

edit('server/sock.c', [("""        struct accept_req *accept_req, *accept_next;
        struct poll_req *poll_req, *poll_next;

        if (sock->accept_recv_req)
""", """        struct accept_req *accept_req, *accept_next;
        struct poll_req *poll_req, *poll_next;
        unsigned int status = STATUS_CANCELLED;

        /* """ + where + """: what Windows says about
         * sends and receives that wait while the socket closes. free_async_queue() says STATUS_HANDLES_CLOSED. */
        if (sock->type == WS_SOCK_STREAM && sock->state == SOCK_CONNECTED) status = STATUS_CONNECTION_ABORTED;
        async_wake_up( &sock->read_q, status );
        async_wake_up( &sock->write_q, status );

        if (sock->accept_recv_req)
""")])
edit('dlls/ws2_32/socket.c', [("""static DWORD wait_event_alertable( HANDLE event )
{
""", """/* """ + where + """: a call that blocks and is
 * cancelled, because another thread closed the socket, was interrupted */
static DWORD blocking_error( NTSTATUS status )
{
    return status == STATUS_CANCELLED ? WSAEINTR : NtStatusToWSAError( status );
}

static DWORD wait_event_alertable( HANDLE event )
{
"""), ("""        TRACE( "failed, status %#lx\\n", status );
        WSASetLastError( NtStatusToWSAError( status ) );
        return INVALID_SOCKET;
    }

    ret = accept_handle;
""", """        TRACE( "failed, status %#lx\\n", status );
        WSASetLastError( blocking_error( status ) );
        return INVALID_SOCKET;
    }

    ret = accept_handle;
"""), ("""        SetLastError( status == STATUS_ADDRESS_ALREADY_ASSOCIATED ? WSAEALREADY : NtStatusToWSAError( status ) );
""", """        SetLastError( status == STATUS_ADDRESS_ALREADY_ASSOCIATED ? WSAEALREADY : blocking_error( status ) );
"""), ("""                                    IOCTL_AFD_WINE_RECVMSG, &params, sizeof(params), NULL, 0 );
    if (status == STATUS_PENDING && !overlapped)
    {
        if (wait_event_alertable( event ) == WAIT_FAILED)
            return -1;
        status = piosb->Status;
    }
    if (!status && ret_size) *ret_size = piosb->Information;
    SetLastError( NtStatusToWSAError( status ) );
""", """                                    IOCTL_AFD_WINE_RECVMSG, &params, sizeof(params), NULL, 0 );
    if (status == STATUS_PENDING && !overlapped)
    {
        if (wait_event_alertable( event ) == WAIT_FAILED)
            return -1;
        status = piosb->Status;
    }
    if (!status && ret_size) *ret_size = piosb->Information;
    SetLastError( overlapped ? NtStatusToWSAError( status ) : blocking_error( status ) );
"""), ("""                                    IOCTL_AFD_WINE_SENDMSG, &params, sizeof(params), NULL, 0 );
    if (status == STATUS_PENDING && !overlapped)
    {
        if (WaitForSingleObject( event, INFINITE ) == WAIT_FAILED)
            return -1;
        status = piosb->Status;
    }
    if (!status && ret_size) *ret_size = piosb->Information;
    SetLastError( NtStatusToWSAError( status ) );
""", """                                    IOCTL_AFD_WINE_SENDMSG, &params, sizeof(params), NULL, 0 );
    if (status == STATUS_PENDING && !overlapped)
    {
        if (WaitForSingleObject( event, INFINITE ) == WAIT_FAILED)
            return -1;
        status = piosb->Status;
    }
    if (!status && ret_size) *ret_size = piosb->Information;
    SetLastError( overlapped ? NtStatusToWSAError( status ) : blocking_error( status ) );
""")])
PY
}
silver_service_wait() { # <programs/services/rpc.c>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-service-wait v1'
with open(sys.argv[1], encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = """    if (!scmdatabase_lock_startup(service->service_entry->db, 3000))
        return ERROR_SERVICE_DATABASE_LOCKED;
"""
new = """    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: another service may take long
     * to start, which doesn't matter for one that runs already */
    service_lock(service->service_entry);
    running = service->service_entry->process &&
              WaitForSingleObject(service->service_entry->process->process, 0) == WAIT_TIMEOUT;
    service_unlock(service->service_entry);
    if (running) return ERROR_SERVICE_ALREADY_RUNNING;

    if (!scmdatabase_lock_startup(service->service_entry->db, 30000))
        return ERROR_SERVICE_DATABASE_LOCKED;
"""
head = """    struct sc_service_handle *service;
    DWORD err;

    WINE_TRACE("(%p, %ld, %p)\\n", hService, dwNumServiceArgs, lpServiceArgVectors);
"""
for text in (old, head):
    if s.count(text) != 1:
        sys.exit('ERROR: programs/services/rpc.c: %r is not where silver_service_wait expects it' % text.strip().splitlines()[0])
s = s.replace(old, new).replace(head, head.replace('    DWORD err;\n', '    BOOL running;\n    DWORD err;\n'))
with open(sys.argv[1], 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

silver_one_services() { # <programs>
  python3 -I - "$1" <<'PY'
import os, sys
mark = 'silver-one-services v1'
where = 'Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark

def edit(name, pairs):
    path = os.path.join(sys.argv[1], name)
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if mark in s:
        print('already ' + mark + ': ' + name)
        return
    for old, new, needed in pairs:
        if s.count(old) != 1:
            if not s.count(old) and not needed: continue
            sys.exit('ERROR: ' + name + ' is not as silver_one_services expects it: ' + old.strip().split('\n')[0])
        s = s.replace(old, new)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('applied ' + mark + ': ' + name)

edit('wineboot/wineboot.c', [("""static BOOL start_services_process(void)
{
""", """/* """ + where + """: the first program of a prefix
 * starts "wineboot --init" by itself, so for "wine wineboot -i" services.exe runs already. A second one starts every
 * service again and hangs until its timeouts. The event is there as long as services.exe is. */
static BOOL services_running(void)
{
    static const WCHAR svcctl_started_event[] = SVCCTL_STARTED_EVENT;
    HANDLE event = OpenEventW( SYNCHRONIZE, FALSE, svcctl_started_event );
    DWORD ret;

    if (!event) return FALSE;
    ret = WaitForSingleObject( event, 30000 );
    CloseHandle( event );
    return !ret;
}

static BOOL start_services_process(void)
{
""", True), ("""    BOOL end_session, force, init, kill, restart, shutdown, update;
""", """    BOOL end_session, force, init, kill, restart, shutdown, update, services;
""", True), ("""        start_services_process();
""", """        if (!(services = services_running())) start_services_process();
""", True), ("""        start_lsass_process();
""", """        if (!services) start_lsass_process();
""", False)])
edit('services/services.c', [("""        WaitForSingleObject(exit_event, INFINITE);
""", """        WaitForSingleObject(exit_event, INFINITE);
        CloseHandle(started_event);  /* """ + where + """: a wineboot that comes now needs a new services.exe */
""", True)])
PY
}

silver_patch_list() { # the patch files, in order
  local g p
  for g in $SILVER_PATCHES; do
    for p in "$PATCHES"/x64/$g; do [ -f "$p" ] || die "no patch matches $g"; echo "$p"; done
  done
}

# A thread stack ends at StackBase, and is_inside_thread_stack() lets the end itself in (right for a
# stack pointer). For a fault on the page that starts there, the page after the stack, a guard page
# was then taken for stack growth and dropped without the program's exception: VirtualAlloc'ed memory
# right above a thread's stack lost its PAGE_GUARD. Seen with a test that allocates 64 KB blocks with
# PAGE_GUARD from 4 threads (7 of 12 runs on sp15 and sp16-beta3). Same fix as silver-wine 3ac20b2
# (arm64_guard_above_stack).
silver_guard_above_stack() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/virtual.c'
mark = 'silver-guard-above-stack v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = '''        struct thread_stack_info stack_info;
        if (!is_inside_thread_stack( page, &stack_info ))
'''
new = '''        struct thread_stack_info stack_info;
        /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
         * The end counts as inside for a stack pointer, but the page there is not part of the stack. */
        if (!is_inside_thread_stack( page, &stack_info ) || page >= (char *)stack_info.end)
'''
if s.count(old) != 1:
    sys.exit('ERROR: dlls/ntdll/unix/virtual.c: the guard page check is not where silver_guard_above_stack expects it')
s = s.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# TerminateThread never gave back the killed thread's stack: abort_thread() just ends the pthread, and
# only a thread that ends itself frees its TEB and stacks (exit_thread). A 32-bit program ran out of
# address space after 1902 killed threads with 1 MB stacks, and 8000 kills left 16.6 GB of address
# space in use in a 64-bit one (sp15 and sp16-beta3 alike). Windows frees the stack of a terminated
# thread. Here a killed thread puts its TEB on a list on its way out (lock-free: it may have been
# stopped anywhere, even inside malloc), and the next NtCreateThreadEx waits for those pthreads to end
# and frees the program's stacks, 64-bit and WoW64, that were made for them, and the 1 MB kernel stack
# the pthread ran on, and the LDT entry a 32-bit thread's %fs used. The TEB and its signal stack
# stay: the loader may still have the TEB in a list. A thread that uses fibers, or whose stack is not
# the one it was made with, keeps its stack. Like silver-wine f356b55 (arm64 own 0002),
# fitted to CrossOver's thread code.
silver_dead_stacks() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-dead-stacks v4'
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in ('unix_private.h', 'thread.c', 'virtual.c')}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntdll/unix has only part of ' + mark + ': run fetch for a new tree')
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */\n'
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/ntdll/unix/%s: %r is not where silver_dead_stacks expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('unix_private.h', '''    void                     *jmp_buf;       /* setjmp buffer for exception handling */
};
''', '''    void                     *jmp_buf;       /* setjmp buffer for exception handling */
    ''' + tag + '''    void                     *silver_stack;  /* program stack made with the thread (64-bit) */
    ULONG                     silver_wow_stack; /* the same for WoW64 */
    TEB                      *silver_next_dead; /* next killed thread whose stacks are still there */
    int                       silver_ldt_freed; /* its 32-bit %fs LDT entry was given back */
};
''')
edit('unix_private.h', 'extern void virtual_free_teb( TEB *teb );\n',
     'extern void virtual_free_teb( TEB *teb );\nextern void silver_free_dead_stacks( TEB *teb );\n')

edit('thread.c', '''/***********************************************************************
 *              NtCreateThreadEx   (NTDLL.@)
 */
''', '''static TEB *silver_dead_threads;  ''' + tag + '''
/* free what killed threads left behind; their pthreads are joined first, so none still runs on it */
static void silver_free_dead_threads(void)
{
    TEB *next, *teb = InterlockedExchangePointer( (void **)&silver_dead_threads, NULL );

    for ( ; teb; teb = next)
    {
        struct ntdll_thread_data *thread_data = (struct ntdll_thread_data *)&teb->GdiTebBatch;
        next = thread_data->silver_next_dead;
        if (thread_data->pthread_id && !pthread_join( thread_data->pthread_id, NULL ))
        {
            SIZE_T size = 0;
            /* the pthread ran on its kernel stack and has ended: nothing uses it any more */
            if (thread_data->kernel_stack && !process_exiting)
                NtFreeVirtualMemory( GetCurrentProcess(), &thread_data->kernel_stack, &size, MEM_RELEASE );
            thread_data->kernel_stack = NULL;
        }
        thread_data->pthread_id = 0;
        silver_free_dead_stacks( teb );
    }
}

/***********************************************************************
 *              NtCreateThreadEx   (NTDLL.@)
 */
''')
edit('thread.c', '''    if (InterlockedDecrement( &nb_threads ) <= 0) abort_process( status );
    pthread_exit_wrapper( status );
}
''', '''    if (InterlockedDecrement( &nb_threads ) <= 0) abort_process( status );
    {
        struct ntdll_thread_data *thread_data = ntdll_get_thread_data();  ''' + tag + '''        TEB *next;

        if (thread_data->silver_stack || thread_data->silver_wow_stack)
        {
            do
            {
                next = silver_dead_threads;
                thread_data->silver_next_dead = next;
            } while (InterlockedCompareExchangePointer( (void **)&silver_dead_threads, NtCurrentTeb(), next ) != next);
        }
    }
    pthread_exit_wrapper( status );
}
''')
edit('thread.c', '''    if (!access) access = THREAD_ALL_ACCESS;

    SERVER_START_REQ( new_thread )
''', '''    if (!access) access = THREAD_ALL_ACCESS;
    if (silver_dead_threads) silver_free_dead_threads();

    SERVER_START_REQ( new_thread )
''')
edit('thread.c', '''    if ((status = init_thread_stack( teb, get_zero_bits_limit( zero_bits ), stack_reserve, stack_commit )))
    {
        virtual_free_teb( teb );
        goto done;
    }
''', '''    if ((status = init_thread_stack( teb, get_zero_bits_limit( zero_bits ), stack_reserve, stack_commit )))
    {
        virtual_free_teb( teb );
        goto done;
    }
    {
        struct ntdll_thread_data *thread_data = (struct ntdll_thread_data *)&teb->GdiTebBatch;  ''' + tag + '''        WOW_TEB *wow = get_wow_teb( teb );
        thread_data->silver_stack = teb->DeallocationStack;
        thread_data->silver_wow_stack = wow ? wow->DeallocationStack : 0;
        thread_data->silver_next_dead = NULL;
    }
''')
edit('virtual.c', '''void virtual_free_teb( TEB *teb )
{''', '''void silver_free_dead_stacks( TEB *teb )  ''' + tag.strip() + '''
{
    struct ntdll_thread_data *thread_data = (struct ntdll_thread_data *)&teb->GdiTebBatch;
    WOW_TEB *wow_teb = get_wow_teb( teb );
    void *ptr;
    SIZE_T size;

    if (!process_exiting && !teb->HasFiberData && thread_data->silver_stack &&
        teb->DeallocationStack == thread_data->silver_stack)
    {
        ptr = teb->DeallocationStack;
        size = 0;
        teb->DeallocationStack = NULL;
        NtFreeVirtualMemory( GetCurrentProcess(), &ptr, &size, MEM_RELEASE );
    }
    if (!process_exiting && wow_teb && !wow_teb->HasFiberData && thread_data->silver_wow_stack &&
        wow_teb->DeallocationStack == thread_data->silver_wow_stack)
    {
        ptr = ULongToPtr( wow_teb->DeallocationStack );
        size = 0;
        wow_teb->DeallocationStack = 0;
        NtFreeVirtualMemory( GetCurrentProcess(), &ptr, &size, MEM_RELEASE );
    }
    thread_data->silver_stack = NULL;
    thread_data->silver_wow_stack = 0;
    if (!process_exiting && !thread_data->silver_ldt_freed)
    {
        sigset_t sigset;
        /* the LDT has 8192 entries: without this a 32-bit program could kill only about 8150 threads */
        server_enter_uninterrupted_section( &virtual_mutex, &sigset );
        signal_free_thread( teb );
        thread_data->silver_ldt_freed = 1;
        server_leave_uninterrupted_section( &virtual_mutex, &sigset );
    }
}

void virtual_free_teb( TEB *teb )
{''')
for n, s in files.items():
    with open(d + '/' + n, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# A thread killed by TerminateThread while it held one of ntdll's own locks took the lock with it,
# and the whole process hung: the next thread to close a handle or wait waited for fd_cache_mutex
# forever (sampled on sp16-beta3: 15 of 600 runs of a test that kills 1200 threads each, sp15 too).
# The kill signal (SIGQUIT) is not among the signals blocked inside those locks, and the server also
# closes the thread's request pipe, so the thread ended (abort_thread) wherever it was, lock and all.
# Now each thread counts the ntdll locks it holds (mutex_lock/mutex_unlock). A thread killed while it
# holds one only takes note: the kill signal returns, a server call that finds the pipe closed
# returns STATUS_THREAD_IS_TERMINATING and later ones fail the same way without trying, the code
# unwinds as for any failed call, and the thread ends when it lets go of its last lock. Without a
# lock nothing changes. Upstream Wine has the same gap.
silver_kill_in_section() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-kill-in-section v3'
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in ('unix_private.h', 'server.c', 'signal_x86_64.c')}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntdll/unix has only part of ' + mark + ': run fetch for a new tree')
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */\n'
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/ntdll/unix/%s: %r is not where silver_kill_in_section expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('unix_private.h', '''    void                     *jmp_buf;       /* setjmp buffer for exception handling */
''', '''    ''' + tag + '''    int                       silver_locks;  /* ntdll locks the thread holds (mutex_lock) */
    int                       silver_doomed; /* it was killed while it held one */
    void                     *jmp_buf;       /* setjmp buffer for exception handling */
''')
edit('unix_private.h', '''static inline void mutex_lock( pthread_mutex_t *mutex )
{
    if (!process_exiting) pthread_mutex_lock( mutex );
}

static inline void mutex_unlock( pthread_mutex_t *mutex )
{
    if (!process_exiting) pthread_mutex_unlock( mutex );
}
''', '''static inline struct ntdll_thread_data *silver_lock_data(void)  ''' + tag + '''{
#ifdef __APPLE__  /* linux: the first key is 0, and a key that nobody made gives NULL */
    TEB *teb = teb_key ? pthread_getspecific( teb_key ) : NULL;  /* NULL in threads Wine did not make */
#else
    TEB *teb = pthread_getspecific( teb_key );
#endif
    return teb ? (struct ntdll_thread_data *)&teb->GdiTebBatch : NULL;
}

extern BOOL silver_section_doom(void);

static inline void mutex_lock( pthread_mutex_t *mutex )
{
    struct ntdll_thread_data *data;

    if (process_exiting) return;
    pthread_mutex_lock( mutex );
    if ((data = silver_lock_data())) data->silver_locks++;
}

static inline void mutex_unlock( pthread_mutex_t *mutex )
{
    struct ntdll_thread_data *data;

    if (process_exiting) return;
    pthread_mutex_unlock( mutex );
    if ((data = silver_lock_data()) && data->silver_locks > 0 && !--data->silver_locks && data->silver_doomed)
        abort_thread( 0 );  /* killed while it held a lock: it holds none any more */
}
''')
edit('server.c', '''/***********************************************************************
 *           server_protocol_error
''', '''/* the thread was killed while it held an ntdll lock: fail its server calls, end it when it lets go */
BOOL silver_section_doom(void)  ''' + tag + '''{
    struct ntdll_thread_data *data = silver_lock_data();
    if (!data || data->silver_locks <= 0) return FALSE;
    data->silver_doomed = 1;
    return TRUE;
}

/***********************************************************************
 *           server_protocol_error
''')
edit('server.c', '''    if (errno == EPIPE) abort_thread(0);
    if (errno == EFAULT) return STATUS_ACCESS_VIOLATION;
    server_protocol_perror( "write" );''', '''    if (errno == EPIPE)
    {
        if (silver_section_doom()) return STATUS_THREAD_IS_TERMINATING;
        abort_thread(0);
    }
    if (errno == EFAULT) return STATUS_ACCESS_VIOLATION;
    server_protocol_perror( "write" );''')
edit('server.c', '''static void read_reply_data( void *buffer, size_t size )
{''', '''static BOOL read_reply_data( void *buffer, size_t size )
{''')
edit('server.c', '''            if (!(size -= ret)) return;
            buffer = (char *)buffer + ret;
            continue;
        }
        if (!ret) break;
        if (errno == EINTR) continue;
        if (errno == EPIPE) break;
        server_protocol_perror("read");
    }
    /* the server closed the connection; time to die... */
    abort_thread(0);
}''', '''            if (!(size -= ret)) return TRUE;
            buffer = (char *)buffer + ret;
            continue;
        }
        if (!ret) break;
        if (errno == EINTR) continue;
        if (errno == EPIPE) break;
        server_protocol_perror("read");
    }
    if (silver_section_doom()) return FALSE;
    /* the server closed the connection; time to die... */
    abort_thread(0);
}''')
edit('server.c', '''    read_reply_data( &req->u.reply, sizeof(req->u.reply) );
    if (req->u.reply.reply_header.reply_size)
        read_reply_data( req->reply_data, req->u.reply.reply_header.reply_size );
    return req->u.reply.reply_header.error;''', '''    if (!read_reply_data( &req->u.reply, sizeof(req->u.reply) )) return STATUS_THREAD_IS_TERMINATING;
    if (req->u.reply.reply_header.reply_size &&
        !read_reply_data( req->reply_data, req->u.reply.reply_header.reply_size ))
        return STATUS_THREAD_IS_TERMINATING;
    return req->u.reply.reply_header.error;''')
edit('server.c', '''    unsigned int ret;

    if ((ret = send_request( req ))) return ret;
    return wait_reply( req );''', '''    struct ntdll_thread_data *data = silver_lock_data();
    unsigned int ret;

    if (data && data->silver_doomed) return STATUS_THREAD_IS_TERMINATING;  /* its pipe is gone */
    if ((ret = send_request( req ))) return ret;
    return wait_reply( req );''')
edit('signal_x86_64.c', '''static void quit_handler( int signal, siginfo_t *siginfo, void *sigcontext )
{
    ucontext_t *ucontext = init_handler( sigcontext );

''', '''static void quit_handler( int signal, siginfo_t *siginfo, void *sigcontext )
{
    ucontext_t *ucontext = init_handler( sigcontext );

    if (silver_section_doom()) return;  /* holds an ntdll lock: ends when it lets go (''' + mark + ''') */
''')
for n, s in files.items():
    with open(d + '/' + n, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# The first use of a __thread variable in a thread makes dyld allocate that thread's copy of all of
# ntdll.so's thread-local variables, with malloc. ntdll.so has several (msync's Mach messages,
# silver_yield, silver_tzpoll), first touched in the middle of a system call. A thread killed by
# TerminateThread right then (here: a thread spinning on SwitchToThread, first NtYieldExecution)
# died holding malloc's lock, and every thread that then allocated from the same magazine crashed
# (os_unfair_lock_corruption_abort, "write: Bad file descriptor"; about 1 in 300 runs of a test that
# kills 1200 threads, on sp15 and sp16-beta3 too). Now each thread touches one of ntdll.so's
# thread-local variables as it starts, before the server knows its Unix thread and so before it can
# be killed: dyld allocates the whole block then.
silver_tlv_early() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/thread.c'
mark = 'silver-tlv-early v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
old = '''static void start_thread( TEB *teb )
{
    struct ntdll_thread_data *thread_data = (struct ntdll_thread_data *)&teb->GdiTebBatch;
    BOOL suspend;

'''
new = '''/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + ''':
 * touched as a thread starts, so dyld allocates ntdll.so's thread-local block before it can be killed */
static __thread volatile int silver_tlv_touch;

static void start_thread( TEB *teb )
{
    struct ntdll_thread_data *thread_data = (struct ntdll_thread_data *)&teb->GdiTebBatch;
    BOOL suspend;

    silver_tlv_touch = 1;
'''
if s.count(old) != 1:
    sys.exit('ERROR: dlls/ntdll/unix/thread.c: start_thread is not where silver_tlv_early expects it')
s = s.replace(old, new)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# pthread_join() on macOS can return while the ended thread is still on its stack: libpthread wakes
# the joiner before the thread's last call (__bsdthread_terminate), and under Rosetta that call
# still touches the stack. exit_thread() frees the previous thread's TEB and stacks right after
# pthread_join, so the dying thread could fault on its own freed stack, and the fault went to the
# 64-bit exception dispatcher on the wrong stack ("Exception frame is not in stack limits", the
# process ends). Seen in about 1 of 300 runs of a test whose 32-bit threads start and end 16 at a
# time, on sp15 and sp16-beta3 too. Now each thread keeps a send right to its Mach thread, and the
# joiner waits until that thread is really gone (its port is a dead name) before the stacks are
# freed; if it is not gone within 200 ms they are left alone.
silver_join_gone() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-join-gone v1'
files = {n: open(d + '/' + n, encoding='utf-8').read() for n in ('unix_private.h', 'thread.c')}
if any(mark in s for s in files.values()):
    if all(mark in s for s in files.values()):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: dlls/ntdll/unix has only part of ' + mark + ': run fetch for a new tree')
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */\n'
def edit(name, old, new):
    s = files[name]
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/ntdll/unix/%s: %r is not where silver_join_gone expects it' % (name, old.strip().splitlines()[0]))
    files[name] = s.replace(old, new)

edit('unix_private.h', '''    void                     *jmp_buf;       /* setjmp buffer for exception handling */
''', '''    ''' + tag + '''    unsigned int              silver_mach_thread; /* send right to the thread's Mach thread, 0: none */
    void                     *jmp_buf;       /* setjmp buffer for exception handling */
''')
edit('thread.c', '''    thread_data->pthread_id = pthread_self();
''', '''    thread_data->pthread_id = pthread_self();
#ifdef __APPLE__
    thread_data->silver_mach_thread = mach_thread_self();  ''' + tag.strip() + '''
#endif
''')
edit('thread.c', '''/***********************************************************************
 *           start_thread
''', '''/* after pthread_join: wait until the thread is off its stack for good; FALSE if it is not */
static BOOL silver_thread_gone( struct ntdll_thread_data *thread_data )  ''' + tag + '''{
#ifdef __APPLE__
    mach_port_t port = thread_data->silver_mach_thread;
    thread_basic_info_data_t info;
    mach_msg_type_number_t count;
    unsigned int i;

    if (!port) return TRUE;
    for (i = 0; i < 4000; i++)
    {
        count = THREAD_BASIC_INFO_COUNT;
        if (thread_info( port, THREAD_BASIC_INFO, (thread_info_t)&info, &count ) != KERN_SUCCESS) break;
        usleep( 50 );
    }
    if (i == 4000) return FALSE;
    mach_port_deallocate( mach_task_self(), port );
    thread_data->silver_mach_thread = 0;
#endif
    return TRUE;
}

/***********************************************************************
 *           start_thread
''')
edit('thread.c', '''            pthread_join( thread_data->pthread_id, NULL );
            virtual_free_teb( teb );
''', '''            pthread_join( thread_data->pthread_id, NULL );
            if (silver_thread_gone( thread_data )) virtual_free_teb( teb );
''')
if 'silver-dead-stacks' in files['thread.c']:
    edit('thread.c', '''        if (thread_data->pthread_id && !pthread_join( thread_data->pthread_id, NULL ))
        {''', '''        if (thread_data->pthread_id && !pthread_join( thread_data->pthread_id, NULL ) &&
            silver_thread_gone( thread_data ))
        {''')
for n, s in files.items():
    with open(d + '/' + n, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# WaitForMultipleObjects(WaitAny) on two handles to the same object must return the lower index,
# as on Windows. MSync tries the handles one by one, so an object signalled between the checks of
# its two handles was taken through the higher one (msync.exe "WaitAny picks first alias after
# rearm", about 1 run in 100 when the Mac is busy). The index taken is now moved to the first
# handle in the list for the same object.
silver_alias_first() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-alias-first v1'
p = d + '/msync.c'
s = open(p, encoding='utf-8').read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
tag = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ' */'
head = 'NTSTATUS msync_wait_objs( const DWORD count, const int *objs, BOOLEAN wait_any,'
if s.count(head) != 1:
    sys.exit('ERROR: dlls/ntdll/unix/msync.c: msync_wait_objs is not where silver_alias_first expects it')
s = s.replace(head, '''/* the first handle in a wait set for the same object as handle i: WaitAny reports the lowest index */
static inline int silver_first_alias( void * const *shm, int i )  ''' + tag + '''
{
    int j;
    for (j = 0; j < i; j++) if (shm[j] == shm[i]) return j;
    return i;
}

''' + head)
a, b = '/* Try to grab anything. */', '/* Looks like everything is contended, so wait. */'
k = s.index(head)
if s.count(a) != 1 or s.count(b) != 1 or not k < s.index(a) < s.index(b):
    sys.exit('ERROR: dlls/ntdll/unix/msync.c: the WaitAny loop is not where silver_alias_first expects it')
i0, i1 = s.index(a), s.index(b)
r = s[i0:i1]
n = 0
for old, new in (('return i;', 'return silver_first_alias( objs_shm, i );'),
                 ('STATUS_ABANDONED_WAIT_0 + i;', 'STATUS_ABANDONED_WAIT_0 + silver_first_alias( objs_shm, i );'),
                 ('return ret + i;', 'return ret + silver_first_alias( objs_shm, i );')):
    n += r.count(old)
    r = r.replace(old, new)
if not n:
    sys.exit('ERROR: dlls/ntdll/unix/msync.c: no WaitAny return for silver_alias_first to change')
s = s[:i0] + r + s[i1:]
open(p, 'w', encoding='utf-8').write(s)
print('applied %s (%d returns)' % (mark, n))
PY
}

# The Endfield patches go in once, when fetch makes a new tree, and $src/.silver-endfield then says
# which (ENDFIELD_REV and the list); the patch step only checks that record. To change them: fetch.
# A patch is applied only if a dry run shows that all of it fits (patch(1) keeps the hunks that fit).
# "patch -R --dry-run" cannot tell whether a patch is in: em-backports/0001 does not reverse on a
# fully patched tree, because ace-core/0013 rewrites the functions it adds.
cmd_silver_patches() {
  local src="$WORK/wine-src" record p n want line
  [ -d "$src" ] || die "run fetch first"
  record="$src/.silver-endfield"
  want="$ENDFIELD_REV $(silver_patch_list | sed "s|^$PATCHES/x64/||" | tr '\n' ' ')"
  say "Applying the Silver Palace patches"
  if [ -f "$record" ]; then
    [ "$(cat "$record")" = "$want" ] || die "this tree has other Endfield patches than the ones listed: run fetch"
    echo "already: the Endfield patches at $ENDFIELD_REV"
  else
    while IFS= read -r p; do
      n="${p#"$PATCHES"/x64/}"
      (cd "$src" && patch -p1 --dry-run -s -f < "$p" >/dev/null 2>&1) ||
        die "$n does not fit $src (nothing of it applied): run fetch for a new tree"
      (cd "$src" && patch -p1 -s -f < "$p") || die "patch failed: $n"
      echo "applied $n"
    done < <(silver_patch_list)
    echo "$want" > "$record"
  fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    line="${line%%|*}"
    "${line% *}" "$src/${line#* }"
  done <<< "$SILVER_EDITS"
}

# Silver Palace drew ~105 FPS for nobody and used ~0.9 more CPU core while its window was covered
# (M5 Pro, 60 Hz display, game limit 60 or 240, VSync on or off): a shown window gets Metal drawables
# at the display's refresh rate, which is what holds a game's frame limit, but a hidden, minimized,
# covered or off-Space window gets them at once. This edit makes WineMetalLayer's nextDrawable wait
# for such a window (how and why: the comments it adds). D3DMetal, DXMT and MoltenVK all draw into
# WineMetalView's WineMetalLayer. Frames that take no drawable are not paced: DXMT's blit-model swap
# chain presents nothing while minimized (the base's DXMT_HIDDEN_FPS, off here, covers that).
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
if all(mark in s for s in src.values()):
    print('already ' + mark)
    sys.exit(0)
if any('silver-hidden-pacing' in s for s in src.values()):
    sys.exit('ERROR: dlls/winemac.drv has another or a partial silver-hidden-pacing: run fetch for a new tree')
if src['cocoa_window.m'].count('[WineMetalLayer layer]') != 1:
    sys.exit('ERROR: dlls/winemac.drv: WineMetalView no longer makes a WineMetalLayer, so nothing would be paced')

def once(name, pattern, repl):  # repl(indent, line) -> text that replaces the line
    if len(re.findall(pattern, src[name], flags=re.M)) != 1:
        sys.exit('ERROR: dlls/winemac.drv/%s: no single line matches %s' % (name, pattern))
    src[name] = re.sub(pattern, lambda m: repl(m.group(1), m.group(0)), src[name], count=1, flags=re.M)

once('cocoa_window.h', r'^([ \t]*)- \(void\) setRetinaMode:\(BOOL\)mode;\n', lambda i, line: line +
     '\n' + i + '- (BOOL) silverPresentShown;  /* ' + mark + ' */\n')
# _lastDisplayID is only set at the end of checkWineDisplayLink, which runs on every order in or out,
# occlusion, Space, screen and minimize change: non-zero while the window can be seen.
once('cocoa_window.m', r'^([ \t]*)- \(void\) checkWineDisplayLink\n', lambda i, line:
     i + '/* ' + mark + ': YES while the window can be seen (it has a display link);\n' +
     i + ' * read by WineMetalLayer on the thread that presents. NO until checkWineDisplayLink finds it on a display. */\n' +
     i + '- (BOOL) silverPresentShown\n' +
     i + '{\n' +
     i + '    return __atomic_load_n(&_lastDisplayID, __ATOMIC_RELAXED) != 0;\n' +
     i + '}\n\n' + line)
once('cocoa_window.m', r'^([ \t]*)_lastDisplayID = displayID;\n', lambda i, line:
     i + '__atomic_store_n(&_lastDisplayID, displayID, __ATOMIC_RELAXED);\n')
once('d3dmetal_objc.m', r'^()#import "d3dmetal_objc.h"\n', lambda i, line: line +
     '#include <errno.h>\n#include <stdint.h>\n#include <stdlib.h>\n#include <sys/event.h>\n'
     '#include <time.h>\n#include <unistd.h>\n')
once('d3dmetal_objc.m', r'^()@implementation WineMetalLayer\n', lambda i, line: '''\
/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), %s:
 * a shown window gets drawables at the display's refresh rate, a hidden, minimized, covered or
 * off-Space one at once, and a game then draws as fast as it can for nobody. For such a window
 * nextDrawable waits until 1/WINE_SILVER_HIDDEN_FPS s (default 60; 0, or anything but 1 to 1000,
 * turns it off) have passed since its previous frame. */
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
 * none of whose windows can be seen by tens of milliseconds (measured for the DXMT hidden-fps patch
 * of azur-promilia-launcher); a kevent timer marked critical is not delayed. A signal can end the
 * wait early: the caller reads the clock again. */
static void silver_wait(uint64_t ns)
{
    struct kevent64_s ev;
    struct timespec ts;
    int kq = kqueue(), n, err;

    if (kq >= 0)
    {
        EV_SET64(&ev, 1, EVFILT_TIMER, EV_ADD | EV_ONESHOT, NOTE_CRITICAL | NOTE_NSECONDS, (int64_t)ns, 0, 0, 0);
        n = kevent64(kq, &ev, 1, &ev, 1, 0, NULL);
        err = errno;
        close(kq);
        if ((n == 1 && !(ev.flags & EV_ERROR)) || (n < 0 && err == EINTR)) return;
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
print('applied ' + mark)
PY
}

# Coming back to the game after a few seconds in another app it ran at ~35 FPS and needed 10-18 s to
# get back to 60 and more, with the GPU half idle. AMD's frame generation spaces its frames by the
# average of the last 10 real frames and the game waits for those frames, so an average filled while
# the hidden-window cap held the game (silver_hidden_pacing) keeps the game slow and only shrinks a
# little with each frame. It throws the average away after a gap of more than 0.1 s, so the first
# frame after the window can be seen again is held until such a gap is there.
# WINE_SILVER_RETURN_GAP=<ms> (default 150, at most 1000, 0 = off). Test: runtime/test/return-gap.sh.
silver_return_gap() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/d3dmetal_objc.m'
mark = 'silver-return-gap v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver-return-gap' in s:
    sys.exit('ERROR: dlls/winemac.drv/d3dmetal_objc.m has another silver-return-gap: run fetch for a new tree')

def once(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/winemac.drv/d3dmetal_objc.m: silver-hidden-pacing v1 is not the way silver-return-gap expects')
    s = s.replace(old, new)

once('static void silver_pace_hidden(CAMetalLayer *layer, uint64_t *last)\n{\n', """\
/* %s: frame generation that spaces its frames by the average of the last ones stays slow for
 * 10-18 s after the window was hidden, because the game waits for the frames it spaces. AMD's forgets
 * the average after a gap of more than 0.1 s: the least time between the last hidden frame and the
 * first one that can be seen. WINE_SILVER_RETURN_GAP in ms, 0 turns it off. */
static uint64_t silver_return_gap(void)
{
    static uint64_t cached = UINT64_MAX;
    uint64_t gap = __atomic_load_n(&cached, __ATOMIC_RELAXED);

    if (gap == UINT64_MAX)
    {
        const char *s = getenv("WINE_SILVER_RETURN_GAP");
        long ms = s && *s ? strtol(s, NULL, 10) : 150;

        gap = ms > 0 && ms <= 1000 ? ms * 1000000ull : 0;
        __atomic_store_n(&cached, gap, __ATOMIC_RELAXED);
    }
    return gap;
}

static BOOL silver_layer_hidden(CAMetalLayer *layer)
{
    id delegate = layer.delegate;
    NSWindow *window = [delegate isKindOfClass:[NSView class]] ? [(NSView *)delegate window] : nil;

    return [window isKindOfClass:[WineWindow class]] && ![(WineWindow *)window silverPresentShown];
}

/* held: frames in a row that waited for the cap. 3 are enough to slow the average down. */
static void silver_pace_hidden(CAMetalLayer *layer, uint64_t *last, unsigned int *held)
{
""" % mark)
once('    uint64_t interval = silver_hidden_interval(), prev, now, due;\n    id delegate;\n    NSWindow *window;\n',
     '    uint64_t interval = silver_hidden_interval(), prev, now, due;\n'
     '    unsigned int waited = __atomic_load_n(held, __ATOMIC_RELAXED);\n')
once("""\
    if (prev && now < due)
    {
        delegate = layer.delegate;
        window = [delegate isKindOfClass:[NSView class]] ? [(NSView *)delegate window] : nil;
        if ([window isKindOfClass:[WineWindow class]] && ![(WineWindow *)window silverPresentShown])
        {
""", """\
    if (prev && (now < due || waited))
    {
        if (!silver_layer_hidden(layer))
        {
            if (waited >= 3)
            {
                due = prev + silver_return_gap();
                while (now < due)
                {
                    silver_wait(due - now);
                    now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
                }
            }
            if (waited) __atomic_store_n(held, 0, __ATOMIC_RELAXED);
        }
        else if (now < due)
        {
            if (waited < 3) __atomic_store_n(held, waited + 1, __ATOMIC_RELAXED);
""")
once('for silver_pace_hidden */\n', 'for silver_pace_hidden */\n    unsigned int silverHeld;  /* ' + mark + ' */\n')
once('silver_pace_hidden(self, &silverLastNext);', 'silver_pace_hidden(self, &silverLastNext, &silverHeld);')
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# DirectWrite keeps one list of the installed fonts for the whole program and lets it go with its last user. A
# thread that asked for it at that moment got the dying one and worked on freed memory (sp-libstorm dwrite: a crash in
# seconds with 4 threads). Both sides take the factory's lock now, and a list on its way out is not handed out
# again. The font fallback is made once, and a font's table is only shown to others once it is read whole.
silver_dwrite_fonts() { # <dlls/dwrite>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-dwrite-fonts v1'
src = {n: open(d + '/' + n, encoding='utf-8').read() for n in ('main.c', 'font.c')}
if all(mark in s for s in src.values()):
    print('already ' + mark)
    sys.exit(0)
if any('silver-dwrite-fonts' in s for s in src.values()):
    sys.exit('ERROR: dlls/dwrite has another or a partial silver-dwrite-fonts: run fetch for a new tree')

def edit(name, old, new):
    if src[name].count(old) != 1:
        sys.exit('ERROR: dlls/dwrite/%s is not as silver-dwrite-fonts expects: %s' % (name, old.strip().splitlines()[0]))
    src[name] = src[name].replace(old, new)

edit('font.c', """\
        *obj = iface;
        IDWriteFontCollection3_AddRef(iface);
        return S_OK;
""", """\
        struct dwrite_fontcollection *collection = impl_from_IDWriteFontCollection3(iface);

        /* %s: its last user is letting go of it right now */
        if (InterlockedIncrement(&collection->refcount) == 1)
        {
            InterlockedDecrement(&collection->refcount);
            *obj = NULL;
            return E_FAIL;
        }
        *obj = iface;
        return S_OK;
""" % mark)
edit('font.c', """\
    HRESULT hr;

    if (table->data || !table->exists)
        return table->data;

    table->exists = FALSE;
    hr = IDWriteFontFace5_TryGetFontTable(fontface, tag, (const void **)&table->data, &table->size, &table->context,
        &table->exists);
    if (FAILED(hr) || !table->exists) {
        TRACE("Font does not have %s table\\n", debugstr_fourcc(tag));
        return NULL;
    }

    return table->data;
""", """\
    struct dwrite_fonttable read = {0};
    HRESULT hr;

    if (table->data || !table->exists)
        return table->data;

    /* %s: other threads look at *table meanwhile */
    hr = IDWriteFontFace5_TryGetFontTable(fontface, tag, (const void **)&read.data, &read.size, &read.context,
        &read.exists);
    if (FAILED(hr) || !read.exists) {
        TRACE("Font does not have %%s table\\n", debugstr_fourcc(tag));
        table->exists = FALSE;
        return NULL;
    }
    table->size = read.size;
    if (InterlockedCompareExchangePointer((void **)&table->data, (void *)read.data, NULL))
        IDWriteFontFace5_ReleaseFontTable(fontface, read.context);
    else
        table->context = read.context;

    return table->data;
""" % mark)
edit('main.c', """\
    if (factory->system_collections[family_model])
        return IDWriteFontCollection_QueryInterface(factory->system_collections[family_model], riid, out);

    if (FAILED(hr = get_system_fontcollection(&factory->IDWriteFactory7_iface, family_model, &collection)))
    {
        WARN("Failed to create system font collection, hr %#lx.\\n", hr);
        return hr;
    }

    if (InterlockedCompareExchangePointer((void **)&factory->system_collections[family_model], collection, NULL))
        IDWriteFontCollection_Release(collection);

    hr = IDWriteFontCollection_QueryInterface(factory->system_collections[family_model], riid, out);
    IDWriteFontCollection_Release(factory->system_collections[family_model]);
    return hr;
""", """\
    /* %s: the factory holds no reference, so the last user of a collection can be letting go of it. It takes
     * itself off under this lock, and until then it can't be had any more. */
    EnterCriticalSection(&factory->cs);
    if (factory->system_collections[family_model]
            && SUCCEEDED(IDWriteFontCollection_QueryInterface(factory->system_collections[family_model], riid, out)))
    {
        LeaveCriticalSection(&factory->cs);
        return S_OK;
    }

    if (FAILED(hr = get_system_fontcollection(&factory->IDWriteFactory7_iface, family_model, &collection)))
    {
        LeaveCriticalSection(&factory->cs);
        WARN("Failed to create system font collection, hr %%#lx.\\n", hr);
        return hr;
    }
    factory->system_collections[family_model] = collection;
    LeaveCriticalSection(&factory->cs);

    hr = IDWriteFontCollection_QueryInterface(collection, riid, out);
    IDWriteFontCollection_Release(collection);
    return hr;
""" % mark)
edit('main.c', """\
    if (factory->eudc_collection)
        IDWriteFontCollection1_AddRef(factory->eudc_collection);
    else {
        IDWriteFontCollection3 *eudc_collection;

        if (FAILED(hr = get_eudc_fontcollection(iface, &eudc_collection)))
        {
            *collection = NULL;
            WARN("Failed to get EUDC collection, hr %#lx.\\n", hr);
            return hr;
        }

        if (InterlockedCompareExchangePointer((void **)&factory->eudc_collection, eudc_collection, NULL))
            IDWriteFontCollection3_Release(eudc_collection);
    }

    *collection = (IDWriteFontCollection *)factory->eudc_collection;
""", """\
    EnterCriticalSection(&factory->cs);
    if (!factory->eudc_collection || FAILED(IDWriteFontCollection1_QueryInterface(factory->eudc_collection,
            &IID_IDWriteFontCollection, (void **)collection)))
    {
        IDWriteFontCollection3 *eudc_collection;

        if (FAILED(hr = get_eudc_fontcollection(iface, &eudc_collection)))
        {
            LeaveCriticalSection(&factory->cs);
            *collection = NULL;
            WARN("Failed to get EUDC collection, hr %#lx.\\n", hr);
            return hr;
        }
        factory->eudc_collection = (IDWriteFontCollection1 *)eudc_collection;
        *collection = (IDWriteFontCollection *)eudc_collection;
    }
    LeaveCriticalSection(&factory->cs);
""")
edit('main.c', """\
    if (!factory->fallback)
    {
        HRESULT hr = create_system_fontfallback(iface, &factory->fallback);
        if (FAILED(hr))
            return hr;
    }
""", """\
    EnterCriticalSection(&factory->cs);
    if (!factory->fallback)
    {
        HRESULT hr = create_system_fontfallback(iface, &factory->fallback);
        if (FAILED(hr))
        {
            LeaveCriticalSection(&factory->cs);
            return hr;
        }
    }
    LeaveCriticalSection(&factory->cs);
""")
edit('main.c', """\
    for (i = 0; i < ARRAY_SIZE(factory->system_collections); ++i)
        InterlockedCompareExchangePointer((void **)&factory->system_collections[i], NULL, collection);
    InterlockedCompareExchangePointer((void **)&factory->eudc_collection, NULL, collection);
""", """\
    EnterCriticalSection(&factory->cs);
    for (i = 0; i < ARRAY_SIZE(factory->system_collections); ++i)
        InterlockedCompareExchangePointer((void **)&factory->system_collections[i], NULL, collection);
    InterlockedCompareExchangePointer((void **)&factory->eudc_collection, NULL, collection);
    LeaveCriticalSection(&factory->cs);
""")
for name, s in src.items():
    with open(d + '/' + name, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
PY
}

# Work queues of Media Foundation (videos). Found with sp-libstorm, none of it is fixed in Wine 11.21:
# - a callback that ends its own queue with its last reference, as Microsoft's own samples do, waited for itself, and
#   every other thread that used a queue after it: the program froze;
# - a serial queue kept each of its items, and with it the callback and all that it holds, for good;
# - a serial queue that was closed right after its last callback was still looked at, in freed memory;
# - two threads that used one of the system's queues for the first time together made it twice, items got lost;
# - cancelling a timer said that it was cancelled although it had just fired.
silver_work_queues() { # <dlls/rtworkq/queue.c>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
mark = 'silver-work-queues v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver-work-queues' in s:
    sys.exit('ERROR: dlls/rtworkq/queue.c has another silver-work-queues: run fetch for a new tree')

def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/rtworkq/queue.c is not as silver-work-queues expects: ' + old.strip().splitlines()[0])
    s = s.replace(old, new)

edit("""\
    DWORD target_queue;
};

static void shutdown_queue(struct queue *queue);
""", """\
    DWORD target_queue;
    LONG refcount;  /* %s: of a user queue, its handle and the items of a serial queue */
};

static void shutdown_queue(struct queue *queue);
static void end_user_queue(struct queue *queue);
static void release_user_queue(struct queue *queue);

/* %s: set on the threads of our pools. They can't wait for the end of their own queue. */
static DWORD worker_tls = TLS_OUT_OF_INDEXES;

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, void *reserved)
{
    if (reason == DLL_PROCESS_ATTACH)
    {
        DisableThreadLibraryCalls(instance);
        worker_tls = TlsAlloc();
    }
    else if (reason == DLL_PROCESS_DETACH && !reserved) TlsFree(worker_tls);
    return TRUE;
}

static void mark_worker(void)
{
    TlsSetValue(worker_tls, ULongToPtr(1));
}
""" % (mark, mark))
edit("""\
    HRESULT hr = RTWQ_E_INVALID_WORKQUEUE;
    struct queue_handle *entry;

    if (!(queue & RTWQ_CALLBACK_QUEUE_PRIVATE_MASK))
        return S_OK;

    EnterCriticalSection(&queues_section);
    entry = get_queue_obj(queue);
    if (entry && entry->refcount)
    {
        if (--entry->refcount == 0)
        {
            if (shared_mt_queue == queue) shared_mt_queue = 0;
            shutdown_queue((struct queue *)entry->obj);
            free(entry->obj);
""", """\
    HRESULT hr = RTWQ_E_INVALID_WORKQUEUE;
    struct queue_handle *entry;
    struct queue *ended = NULL;

    if (!(queue & RTWQ_CALLBACK_QUEUE_PRIVATE_MASK))
        return S_OK;

    EnterCriticalSection(&queues_section);
    entry = get_queue_obj(queue);
    if (entry && entry->refcount)
    {
        if (--entry->refcount == 0)
        {
            if (shared_mt_queue == queue) shared_mt_queue = 0;
            ended = entry->obj;
""")
edit("""\
            next_free_user_queue = entry;
        }
        hr = S_OK;
    }
    LeaveCriticalSection(&queues_section);
    return hr;
""", """\
            next_free_user_queue = entry;
        }
        hr = S_OK;
    }
    LeaveCriticalSection(&queues_section);
    if (ended) end_user_queue(ended);  /* waits for callbacks, and those may use queues */
    return hr;
""")
# the pool is what other threads look at to see whether a queue is ready
edit("""\
    unsigned int max_thread, i;

    queue->pool = CreateThreadpool(NULL);
""", """\
    unsigned int max_thread, i;
    TP_POOL *pool = CreateThreadpool(NULL);
""")
edit("    env.Pool = queue->pool;\n", "    env.Pool = pool;\n")
edit("""\
    list_init(&queue->pending_items);
    InitializeCriticalSection(&queue->cs);

    max_thread =""", """\

    max_thread =""")
edit("""\
    SetThreadpoolThreadMinimum(queue->pool, 1);
    SetThreadpoolThreadMaximum(queue->pool, max_thread);
""", """\
    SetThreadpoolThreadMinimum(pool, 1);
    SetThreadpoolThreadMaximum(pool, max_thread);
    InterlockedExchangePointer((void **)&queue->pool, pool);
""")
edit("""\
    queue->ops = desc->ops;
    if (SUCCEEDED(queue->ops->init(desc, queue)))
    {
        list_init(&queue->pending_items);
        InitializeCriticalSection(&queue->cs);
    }
""", """\
    queue->ops = desc->ops;
    queue->refcount = 1;
    list_init(&queue->pending_items);
    InitializeCriticalSection(&queue->cs);
    queue->ops->init(desc, queue);
""")
edit("""\
        EnterCriticalSection(&queues_section);
        switch (queue_id)
""", """\
        EnterCriticalSection(&queues_section);
        if (queue->pool)  /* another thread was first */
        {
            LeaveCriticalSection(&queues_section);
            *ret = queue;
            return S_OK;
        }
        switch (queue_id)
""")
edit("""\
    struct work_item *item = context;
    RTWQASYNCRESULT *result = (RTWQASYNCRESULT *)item->result;
""", """\
    struct work_item *item = context;
    RTWQASYNCRESULT *result = (RTWQASYNCRESULT *)item->result;

    mark_worker();
""")
for head in ('waiting_item_callback(TP_CALLBACK_INSTANCE *instance, void *context, TP_WAIT *wait,\n        TP_WAIT_RESULT wait_result)',
             'waiting_item_cancelable_callback(TP_CALLBACK_INSTANCE *instance, void *context, TP_WAIT *wait,\n        TP_WAIT_RESULT wait_result)',
             'scheduled_item_callback(TP_CALLBACK_INSTANCE *instance, void *context, TP_TIMER *timer)',
             'scheduled_item_cancelable_callback(TP_CALLBACK_INSTANCE *instance, void *context, TP_TIMER *timer)',
             'periodic_item_callback(TP_CALLBACK_INSTANCE *instance, void *context, TP_TIMER *timer)'):
    edit(head + '\n{\n    struct work_item *item = context;\n', head + '\n{\n    struct work_item *item = context;\n\n    mark_worker();\n')
# the references of an item in a serial queue: the one it is made with (the callback's), the list's, the finalization's
edit("""\
            WARN("Failed to grab queue for id %#lx, hr %#lx.\\n", queue->target_queue, hr);
    }

    LeaveCriticalSection(&queue->cs);

    IUnknown_Release(&item->IUnknown_iface);
}
""", """\
            WARN("Failed to grab queue for id %#lx, hr %#lx.\\n", queue->target_queue, hr);
    }

    LeaveCriticalSection(&queue->cs);

    IUnknown_Release(&item->IUnknown_iface);  /* the list's */
    IUnknown_Release(&item->IUnknown_iface);
    release_user_queue(queue);
}
""")
edit("""\
static BOOL serial_queue_shutdown(struct queue *queue)
{
    unlock_user_queue(queue->target_queue);

    return TRUE;
}
""", """\
static BOOL serial_queue_shutdown(struct queue *queue)
{
    return TRUE;  /* what is in the list still runs, release_user_queue() lets go of the target */
}
""")
edit("""\
    struct work_item *head, *next_item = NULL;
    struct queue *target_queue;
    HRESULT hr;

    /* In reply mode""", """\
    struct work_item *head, *next_item = NULL, *token = NULL;
    struct queue *target_queue, *previous = NULL;
    HRESULT hr;

    /* In reply mode""")
edit("""\
    EnterCriticalSection(&item->queue->cs);
    list_remove(&item->entry);
    LeaveCriticalSection(&item->queue->cs);

    EnterCriticalSection(&queue->cs);
""", """\
    EnterCriticalSection(&item->queue->cs);
    if (!list_empty(&item->entry)) previous = item->queue;
    list_remove(&item->entry);
    LeaveCriticalSection(&item->queue->cs);
    if (previous) IUnknown_Release(&item->IUnknown_iface);

    EnterCriticalSection(&queue->cs);
""")
edit("""\
        next_item = serial_queue_get_next(queue, head);
        IUnknown_Release(&head->IUnknown_iface);
    }
    else
    {
        if (list_empty(&queue->pending_items))
            next_item = item;
""", """\
        next_item = serial_queue_get_next(queue, head);
        token = head;
    }
    else
    {
        InterlockedIncrement(&queue->refcount);
        if (list_empty(&queue->pending_items))
            next_item = item;
""")
edit("""\
            WARN("Failed to grab queue for id %#lx, hr %#lx.\\n", queue->target_queue, hr);
    }

    LeaveCriticalSection(&queue->cs);
}
""", """\
            WARN("Failed to grab queue for id %#lx, hr %#lx.\\n", queue->target_queue, hr);
    }

    LeaveCriticalSection(&queue->cs);

    if (previous) release_user_queue(previous);
    if (token)
    {
        IUnknown_Release(&token->IUnknown_iface);
        IUnknown_Release(&item->IUnknown_iface);
        release_user_queue(queue);
    }
}
""")
edit("""\
static void shutdown_queue(struct queue *queue)
{
""", """\
static void release_user_queue(struct queue *queue)
{
    if (InterlockedDecrement(&queue->refcount)) return;
    if (queue->ops == &serial_queue_ops) unlock_user_queue(queue->target_queue);
    DeleteCriticalSection(&queue->cs);
    free(queue);
}

static void close_user_queue(struct queue *queue)
{
    struct work_item *item, *item2;

    queue->ops->shutdown(queue);
    if (queue->ops != &serial_queue_ops)
    {
        EnterCriticalSection(&queue->cs);
        LIST_FOR_EACH_ENTRY_SAFE(item, item2, &queue->pending_items, struct work_item, entry)
        {
            list_remove(&item->entry);
            IUnknown_Release(&item->IUnknown_iface);
        }
        LeaveCriticalSection(&queue->cs);
    }
    release_user_queue(queue);
}

static void CALLBACK close_user_queue_callback(TP_CALLBACK_INSTANCE *instance, void *context)
{
    HMODULE module;

    if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            (const WCHAR *)close_user_queue_callback, &module))
        FreeLibraryWhenCallbackReturns(instance, module);
    close_user_queue(context);
}

/* %s: closing a pool waits for its callbacks, one of them can be the caller */
static void end_user_queue(struct queue *queue)
{
    HMODULE module;

    if (queue->ops != &serial_queue_ops && worker_tls != TLS_OUT_OF_INDEXES && TlsGetValue(worker_tls)
            && GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (const WCHAR *)close_user_queue_callback, &module))
    {
        if (TrySubmitThreadpoolCallback(close_user_queue_callback, queue, NULL)) return;
        FreeLibrary(module);
    }
    close_user_queue(queue);
}

static void shutdown_queue(struct queue *queue)
{
""" % mark)
edit("""\
    TP_WAIT *wait_object;
    TP_TIMER *timer_object;
    struct work_item *item;
""", """\
    TP_WAIT *wait_object;
    TP_TIMER *timer_object;
    struct work_item *item;
    HRESULT hr = RTWQ_E_NOT_FOUND;  /* it ran while we waited */
""")
edit("""\
                IUnknown_Release(&item->IUnknown_iface);
            }
            IUnknown_Release(&item->IUnknown_iface);
            return S_OK;
""", """\
                IUnknown_Release(&item->IUnknown_iface);
                hr = S_OK;
            }
            IUnknown_Release(&item->IUnknown_iface);
            return hr;
""")
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# The thread that waits for a thread pool's wait objects (SetThreadpoolWait, RegisterWaitForSingleObject) is still in its
# old wait for a moment after one was changed or taken back. A signal that came right then was dropped, so
# another wait on the same auto-reset event never fired. The old handle was closed meanwhile too, and with its
# number given to a new event the thread took the signal of a stranger. Now the handle stays open until the old wait
# is over, and a signal it took by mistake is given back. Wine 11.21 has the same gap. Test: sp-libstorm poolwait.
silver_pool_waits() { # <dlls/ntdll/threadpool.c>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
mark = 'silver-pool-waits v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver-pool-waits' in s:
    sys.exit('ERROR: dlls/ntdll/threadpool.c has another silver-pool-waits: run fetch for a new tree')

def edit(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/ntdll/threadpool.c is not as silver-pool-waits expects: ' + old.strip().splitlines()[0])
    s = s.replace(old, new)

edit("""\
    HANDLE                  update_event;
    BOOL                    alertable;
};
""", """\
    HANDLE                  update_event;
    BOOL                    alertable;
    HANDLE                 *old_handles;  /* %s: the thread can still wait for them, it closes them */
    unsigned int            old_count, old_capacity;
};
""" % mark)
edit("""\
static void CALLBACK waitqueue_thread_proc( void *param )
{
""", """\
/* %s: undo a wait that took a signal not meant for it */
static void tp_give_signal_back( HANDLE handle )
{
    EVENT_BASIC_INFORMATION info;

    if (!NtQueryEvent( handle, EventBasicInformation, &info, sizeof(info), NULL ))
    {
        if (info.EventType == SynchronizationEvent) NtSetEvent( handle, NULL );
    }
    else if (NtReleaseMutant( handle, NULL )) NtReleaseSemaphore( handle, 1, NULL );
}

static void tp_close_old_handles( struct waitqueue_bucket *bucket )
{
    while (bucket->old_count) NtClose( bucket->old_handles[--bucket->old_count] );
}

static void CALLBACK waitqueue_thread_proc( void *param )
{
""" % mark)
edit("""\
        timeout.QuadPart = MAXLONGLONG;
        num_handles = 0;

        LIST_FOR_EACH_ENTRY_SAFE( wait, next, &bucket->waiting, struct threadpool_object,
""", """\
        timeout.QuadPart = MAXLONGLONG;
        num_handles = 0;
        tp_close_old_handles( bucket );

        LIST_FOR_EACH_ENTRY_SAFE( wait, next, &bucket->waiting, struct threadpool_object,
""")
edit("""\
                            wait, wait->u.wait.bucket ? "updated" : "destroyed");
""", """\
                            wait, wait->u.wait.bucket ? "updated" : "destroyed");
                    tp_give_signal_back( handles[status - STATUS_WAIT_0] );
""")
edit("""\
    NtClose( bucket->update_event );

    RtlFreeHeap( GetProcessHeap(), 0, bucket );
    RtlExitUserThread( 0 );
""", """\
    NtClose( bucket->update_event );
    tp_close_old_handles( bucket );
    RtlFreeHeap( GetProcessHeap(), 0, bucket->old_handles );

    RtlFreeHeap( GetProcessHeap(), 0, bucket );
    RtlExitUserThread( 0 );
""")
edit("""\
    bucket->objcount = 0;
    bucket->alertable = alertable;
""", """\
    bucket->objcount = 0;
    bucket->alertable = alertable;
    bucket->old_handles = NULL;
    bucket->old_count = bucket->old_capacity = 0;
""")
edit("""\
    if (wait->u.wait.duped_handle)
    {
        NtClose( wait->u.wait.duped_handle );
        wait->u.wait.duped_handle = NULL;
    }
""", """\
    if (wait->u.wait.duped_handle)
    {
        struct waitqueue_bucket *bucket = wait->u.wait.bucket;

        if (bucket && array_reserve( (void **)&bucket->old_handles, &bucket->old_capacity,
                                     bucket->old_count + 1, sizeof(*bucket->old_handles) ))
        {
            bucket->old_handles[bucket->old_count++] = wait->u.wait.duped_handle;
            NtSetEvent( bucket->update_event, NULL );
        }
        else NtClose( wait->u.wait.duped_handle );
        wait->u.wait.duped_handle = NULL;
    }
""")
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# A window event (SetWinEventHook) waits in the queue of the thread that asked for it. When its window was one of
# that same thread and went away before the thread looked, the server dropped the event together with the window's
# messages, so "window destroyed" never arrived at all. A dropped "scrolling starts" event even counted as WM_QUIT,
# both have number 0x12. Windows delivers them, so they stay.
silver_event_keep() {
  python3 - "$1" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
mark = 'silver-event-keep v1'
if mark in s:
    print('already ' + mark)
    sys.exit()
old = """            struct message *msg = LIST_ENTRY( ptr, struct message, entry );
            if (msg->win == win)
            {
                if (msg->msg == WM_QUIT && !queue->quit_message)
"""
if s.count(old) != 1:
    sys.exit('silver_event_keep: anchor not found')
s = s.replace(old, old.replace('if (msg->win == win)', 'if (msg->win == win && msg->type != MSG_WINEVENT) /* ' + mark + ' */'))
open(p, 'w').write(s)
print('applied ' + mark)
PYEOF
}

# Windows, menus, cursors, icons and input contexts share one table of handles. A destroyed window gave its number back to
# wineserver first and emptied its place in the program's table after that, without a look at what is in there. Another
# thread can have got the same number in between: its brand-new window, menu, cursor or input context was wiped and stayed
# invalid for good. All other kinds already check that the place is still their own (free_user_handle), windows do now too.
silver_handle_reuse() {
  python3 - "$1" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
mark = 'silver-handle-reuse v1'
if mark in s:
    print('already ' + mark)
    sys.exit()
old = """            req->handle = wine_server_user_handle( hwnd );
            wine_server_call( req );
            set_user_handle_ptr( hwnd, NULL );
"""
if s.count(old) != 1:
    sys.exit('silver_handle_reuse: anchor not found')
s = s.replace(old, """            req->handle = wine_server_user_handle( hwnd );
            wine_server_call( req );
            /* """ + mark + """: another thread may already have the same index */
            InterlockedCompareExchangePointer( &client_objects[USER_HANDLE_TO_INDEX( hwnd )], NULL, win );
""")
open(p, 'w').write(s)
print('applied ' + mark)
PYEOF
}

# --- sound: the moment when the output device changes --------------------------------------------------
#
# While headphones go or come, macOS can't answer questions about the device for a moment. winecoreaudio passed that on as
# a failure: a playing stream got an error for its latency (4 of 8 runs of wine-mac.yml), and a program that stops at errors
# stopped its sound for good; one that started right then got no sound format or "device gone". The last known latency is
# the answer now, and a device that macOS has just named gets up to half a second to be ready.
# Test: runtime/test/sp-audiofollow.c with ci-audiofollow.sh, on virtual devices.
silver_audio_moment() { # <dlls/winecoreaudio.drv>
  python3 -I - "$1/coreaudio.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-audio-moment v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
def swap(name, old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/winecoreaudio.drv/coreaudio.c is not as expected (silver-audio-moment): ' + name)
    s = s.replace(old, new)

swap('stream', '    BOOL silver_float, silver_dry, silver_log;\n',
     '    BOOL silver_float, silver_dry, silver_log;\n'
     '    UInt32 silver_latency;  /* ' + mark + ': the last one macOS gave, in frames */\n')
swap('latency function', 'static NTSTATUS unix_get_latency(void *args)\n{\n',
     'static NTSTATUS unix_get_latency(void *args)\n{\n'
     '    /* ' + mark + ': macOS has no answer while the device changes, the stream plays on */\n')
a = s.index('static NTSTATUS unix_get_latency(void *args)')
b = s.index('\n}\n', a)
body = s[a:b]
for old, new in ((
"""        WARN("Couldn't get _Latency property: %x\\n", (int)sc);
        params->result = osstatus_to_hresult(sc);
        return STATUS_SUCCESS;
    }

    params->result = ca_get_max_stream_latency(stream, &stream_latency);
    if(FAILED(params->result)){
        return STATUS_SUCCESS;
    }

    latency += stream_latency;
""",
"""        WARN("Couldn't get _Latency property: %x\\n", (int)sc);
        latency = stream->silver_latency;
    }else if(FAILED(ca_get_max_stream_latency(stream, &stream_latency)))
        latency = stream->silver_latency;
    else
        stream->silver_latency = latency += stream_latency;

"""),):
    if body.count(old) != 1:
        sys.exit('ERROR: dlls/winecoreaudio.drv/coreaudio.c is not as expected (silver-audio-moment): latency')
    body = body.replace(old, new)
s = s[:a] + body + s[b:]
i = s.index('static AudioDeviceID dev_id_from_device(const char *device)')
j = s.index('\n}\n', i) + 3
s = s[:j] + """
/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: a device that has just been
 * connected can have a name before it has a sample rate and streams; wait for that, half a second at most */
static AudioDeviceID silver_ready_device(const char *device, EDataFlow flow)
{
    AudioObjectPropertyAddress addr = { .mElement = 0 };
    AudioDeviceID id;
    Float64 rate;
    UInt32 size;
    int i;

    for(i = 0; ; ++i){
        id = dev_id_from_device(device);
        addr.mScope = get_scope(flow);
        addr.mSelector = kAudioDevicePropertyNominalSampleRate;
        size = sizeof(rate);
        if(id != kAudioObjectUnknown && AudioObjectGetPropertyData(id, &addr, 0, NULL, &size, &rate) == noErr && rate > 0){
            addr.mSelector = kAudioDevicePropertyStreams;
            size = 0;
            if(AudioObjectGetPropertyDataSize(id, &addr, 0, NULL, &size) == noErr && size) return id;
        }
        if(i == 10) return id;
        usleep(50000);
    }
}
""" + s[j:]
for f, old in (('static NTSTATUS unix_get_mix_format(void *args)', 'dev_id_from_device(params->device)'),
               ('static NTSTATUS unix_create_stream(void *args)', 'dev_id_from_device(params->device)')):
    a = s.index(f + '\n{'); b = s.index('\n}\n', a)
    if s[a:b].count(old) != 1:
        sys.exit('ERROR: dlls/winecoreaudio.drv/coreaudio.c is not as expected (silver-audio-moment): ' + f)
    s = s[:a] + s[a:b].replace(old, 'silver_ready_device(params->device, params->flow)') + s[b:]
if '#include <unistd.h>' not in s:
    swap('include', '#include <mach/mach_time.h>', '#include <unistd.h>\n#include <mach/mach_time.h>')
open(path, 'w', encoding='utf-8').write(s)
print('applied ' + mark)
PY
}

# A program's memory calls all share one lock in Wine, and giving memory back takes the kernel a while per GB. So one
# VirtualFree of a few GB held up every other thread that allocated, freed or asked about memory until it was done.
# A piece of more than 4 MB goes back in steps of 4 MB now and the others get in every millisecond: a release gets shorter from its
# end (the same as releasing the parts one by one), a decommit goes from start to end.
# Test: runtime/test/sp-bigfree.c (how long the others wait), sp-memstorm.c.
silver_big_free() {
  python3 - "$1" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
mark = 'silver-big-free v1'
if mark in s:
    print('already ' + mark)
    sys.exit()
def swap(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('silver_big_free: anchor not found: ' + old)
    s = s.replace(old, new)

swap("""/***********************************************************************
 *             NtFreeVirtualMemory   (NTDLL.@)
""", """/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: free or decommit all but the last
 * step of a big range, and let the other threads at virtual_mutex every millisecond. Returns FALSE when the view is not
 * what it was any more, then another thread has freed it meanwhile. virtual_mutex must be held by caller. */
static BOOL silver_free_steps( struct file_view *view, char **base, size_t *size, ULONG type, sigset_t *sigset )
{
    static const size_t step = 0x400000;
    char *view_base = view->base;
    size_t view_size = view->size;
    struct timespec start, now;

    /* only plain memory: the others have rules for a partial free */
    if (view->protect & (VPROT_WRITEWATCH | VPROT_PLACEHOLDER | VPROT_ARM64EC)) return TRUE;
    if (type == MEM_RELEASE && *size != view_size) return TRUE;

    clock_gettime( CLOCK_MONOTONIC, &start );
    while (*size > step)
    {
        if (type == MEM_RELEASE)
        {
            char *from = ROUND_ADDR( *base + *size - 1, step - 1 );

            if (from <= *base) break;
            if (free_pages( view, from, *base + *size - from )) break;
            *size = view_size = from - *base;
        }
        else
        {
            char *to = ROUND_ADDR( *base + step, step - 1 );

            if (decommit_pages( view, *base, to - *base )) break;
            *size -= to - *base;
            *base = to;
        }
        clock_gettime( CLOCK_MONOTONIC, &now );
        if ((now.tv_sec - start.tv_sec) * 1000000000ll + now.tv_nsec - start.tv_nsec < 1000000) continue;
        server_leave_uninterrupted_section( &virtual_mutex, sigset );
        usleep( 50 );  /* without it this thread has the lock again before a waiting one is awake */
        server_enter_uninterrupted_section( &virtual_mutex, sigset );
        clock_gettime( CLOCK_MONOTONIC, &start );
        if (!(view = find_view( view_base, 0 )) || view->base != view_base || view->size != view_size ||
            !is_view_valloc( view ))
            return FALSE;
    }
    return TRUE;
}


/***********************************************************************
 *             NtFreeVirtualMemory   (NTDLL.@)
""")
swap("""    case MEM_DECOMMIT:
        status = decommit_pages( view, base, size );
        break;
    case MEM_RELEASE:
        if (!size) size = view->size;
        status = free_pages( view, base, size );
        break;
""", """    case MEM_DECOMMIT:
    case MEM_RELEASE:
    {
        char *rest = base;
        size_t rest_size;

        if (!size && type == MEM_RELEASE) size = view->size;
        rest_size = size ? size : view->size;
        if (!silver_free_steps( view, &rest, &rest_size, type, &sigset ))
        {
            /* of two threads that release the same memory only one may hear that it did */
            if (type == MEM_RELEASE) status = STATUS_MEMORY_NOT_ALLOCATED;
            break;
        }
        view = find_view( rest, 0 );
        if (type == MEM_RELEASE) status = free_pages( view, rest, rest_size );
        else status = decommit_pages( view, rest, rest_size );
        break;
    }
""")
open(p, 'w').write(s)
print('applied ' + mark)
PYEOF
}

# ntdll copied and compared memory byte by byte, 10 to 20 times slower than the C runtime next to it. Everything that has
# no C runtime uses these: growing a big heap block (a copy), RtlMoveMemory, RtlCompareMemory, and ntdll and kernelbase
# themselves. Now 32 bytes at a time for a copy and 8 for a comparison; buffers may overlap as before and no byte outside
# of them is read.
# Test: runtime/test/sp-memcopy.c (every small size, alignment and overlap, the ends next to pages that can't be read).
silver_fast_copy() {
  python3 - "$1" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
mark = 'silver-fast-copy v1'
if mark in s:
    print('already ' + mark)
    sys.exit()
def swap(old, new, count=1):
    global s
    if s.count(old) != count:
        sys.exit('silver_fast_copy: anchor not found: ' + old)
    s = s.replace(old, new)

swap("""/*********************************************************************
 *                  memcmp   (NTDLL.@)
 */
""", """/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """ */
#if defined(__i386__) || (defined(__x86_64__) && !defined(__arm64ec__))
#define SILVER_FAST_COPY

typedef uint64_t DECLSPEC_ALIGN(1) silver_ui64;
typedef uint32_t DECLSPEC_ALIGN(1) silver_ui32;
typedef uint16_t DECLSPEC_ALIGN(1) silver_ui16;
typedef long long silver_xmm __attribute__((vector_size(16), aligned(1), may_alias));

/* copies n bytes, the buffers may overlap. The ends are read before anything is written, and written last. */
static inline __attribute__((target("sse2"))) void silver_copy( unsigned char *d, const unsigned char *s, size_t n )
{
    if (n > 32)
    {
        silver_xmm first, last1, last2, a, b;
        size_t pos;

        if ((size_t)d - (size_t)s >= n)
        {
            first = *(const silver_xmm *)s;
            last1 = *(const silver_xmm *)(s + n - 32);
            last2 = *(const silver_xmm *)(s + n - 16);
            for (pos = 16 - ((size_t)d & 15); pos + 32 < n; pos += 32)
            {
                a = *(const silver_xmm *)(s + pos);
                b = *(const silver_xmm *)(s + pos + 16);
                *(silver_xmm *)(d + pos) = a;
                *(silver_xmm *)(d + pos + 16) = b;
                __asm__ __volatile__( "" );  /* or the compiler makes a call to memcpy of this loop */
            }
            *(silver_xmm *)(d + n - 32) = last1;
            *(silver_xmm *)(d + n - 16) = last2;
            *(silver_xmm *)d = first;
        }
        else
        {
            last1 = *(const silver_xmm *)s;
            last2 = *(const silver_xmm *)(s + 16);
            first = *(const silver_xmm *)(s + n - 16);
            for (pos = n - ((size_t)(d + n) & 15); pos > 32; pos -= 32)
            {
                a = *(const silver_xmm *)(s + pos - 16);
                b = *(const silver_xmm *)(s + pos - 32);
                *(silver_xmm *)(d + pos - 16) = a;
                *(silver_xmm *)(d + pos - 32) = b;
                __asm__ __volatile__( "" );
            }
            *(silver_xmm *)d = last1;
            *(silver_xmm *)(d + 16) = last2;
            *(silver_xmm *)(d + n - 16) = first;
        }
    }
    else if (n >= 16)
    {
        silver_xmm a = *(const silver_xmm *)s, b = *(const silver_xmm *)(s + n - 16);
        *(silver_xmm *)d = a;
        *(silver_xmm *)(d + n - 16) = b;
    }
    else if (n >= 8)
    {
        uint64_t a = *(const silver_ui64 *)s, b = *(const silver_ui64 *)(s + n - 8);
        *(silver_ui64 *)d = a;
        *(silver_ui64 *)(d + n - 8) = b;
    }
    else if (n >= 4)
    {
        uint32_t a = *(const silver_ui32 *)s, b = *(const silver_ui32 *)(s + n - 4);
        *(silver_ui32 *)d = a;
        *(silver_ui32 *)(d + n - 4) = b;
    }
    else if (n >= 2)
    {
        uint16_t a = *(const silver_ui16 *)s, b = *(const silver_ui16 *)(s + n - 2);
        *(silver_ui16 *)d = a;
        *(silver_ui16 *)(d + n - 2) = b;
    }
    else if (n) *d = *s;
}
#endif

/* how many bytes at the start are the same, in steps of 8: the rest is for the caller's own loop */
static inline size_t silver_same( const void *ptr1, const void *ptr2, size_t n )
{
    size_t i = 0;
#ifdef SILVER_FAST_COPY
    while (n - i >= 8 && *(const silver_ui64 *)((const char *)ptr1 + i) == *(const silver_ui64 *)((const char *)ptr2 + i)) i += 8;
#endif
    return i;
}


/*********************************************************************
 *                  memcmp   (NTDLL.@)
 */
""")
swap("""    const unsigned char *p1, *p2;

    for (p1 = ptr1, p2 = ptr2; n; n--, p1++, p2++)
""", """    const unsigned char *p1, *p2;
    size_t same = silver_same( ptr1, ptr2, n );

    for (p1 = (const unsigned char *)ptr1 + same, p2 = (const unsigned char *)ptr2 + same, n -= same; n; n--, p1++, p2++)
""")
swap("""    unsigned char *d = dst;
    const unsigned char *s = src;

    if ((size_t)dst - (size_t)src >= n)
    {
        while (n--) *d++ = *s++;
    }
    else
    {
        d += n - 1;
        s += n - 1;
        while (n--) *d-- = *s--;
    }
    return dst;
""", """    unsigned char *d = dst;
    const unsigned char *s = src;

#ifdef SILVER_FAST_COPY
    silver_copy( d, s, n );
#else
    if ((size_t)dst - (size_t)src >= n)
    {
        while (n--) *d++ = *s++;
    }
    else
    {
        d += n - 1;
        s += n - 1;
        while (n--) *d-- = *s--;
    }
#endif
    return dst;
""", 2)
swap("""    SIZE_T i = 0;
    while (i < len && ((const BYTE *)src1)[i]""", """    SIZE_T i = silver_same( src1, src2, len );
    while (i < len && ((const BYTE *)src1)[i]""")
open(p, 'w').write(s)
print('applied ' + mark)
PYEOF
}

# --- sound: audio threads go first ---------------------------------------------------------------------
#
# On Windows the threads that feed the sound card run above all ordinary ones ("Pro Audio"): XAudio2's own mixing thread
# always, a program's own after AvSetMmThreadCharacteristics. In Wine XAudio2's ran like any other, and avrt said yes and
# did nothing. When all cores are busy such a thread comes too late for its 10 ms and the sound crackles. Both get the
# priority now that Wine's other sound threads (mmdevapi, dsound, winmm) have. Only the audio tasks: "Games" and the
# rest stay as they are, a game's own threads don't get in each other's way.
# WINE_SILVER_AUDIO_PRIO=0 turns it off.
# Test: runtime/test/sp-audiolate.c.
silver_audio_first() { # <source tree>
  python3 -I - "$1/dlls/avrt/main.c" "$1/libs/faudio/src/FAudio_platform_win32.c" <<'PY'
import sys
mark = 'silver-audio-first v1'
def edit(path, swaps):
    s = open(path, encoding='utf-8').read()
    if mark in s:
        print('already ' + mark + ' ' + path)
        return
    for old, new in swaps:
        if s.count(old) != 1:
            sys.exit('ERROR: %s is not as expected (silver-audio-first): %s' % (path, old))
        s = s.replace(old, new)
    open(path, 'w', encoding='utf-8').write(s)
    print('applied ' + mark + ' ' + path)
note = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': '

edit(sys.argv[1], [
("""static inline WCHAR *strdupAW(const char *src)
""", note + """a thread that asks for an audio task runs at
 * the priority of wine's own sound threads until it gives the task back */
struct silver_task
{
    struct silver_task *next;
    DWORD tid;
    int before;     /* the thread's priority before, or THREAD_PRIORITY_ERROR_RETURN for a task that raises nothing */
};
static struct silver_task *silver_tasks;
static CRITICAL_SECTION silver_cs;
static CRITICAL_SECTION_DEBUG silver_cs_debug =
{
    0, 0, &silver_cs,
    { &silver_cs_debug.ProcessLocksList, &silver_cs_debug.ProcessLocksList },
      0, 0, { (DWORD_PTR)(__FILE__ ": silver_cs") }
};
static CRITICAL_SECTION silver_cs = { &silver_cs_debug, -1, 0, 0, 0, 0 };
static LONG silver_last_index;

static BOOL silver_audio_task(const WCHAR *name)
{
    static const WCHAR *const names[] = { L"Audio", L"Pro Audio", L"Capture", L"Playback", L"Low Latency" };
    WCHAR off[2];
    unsigned int i;

    if (GetEnvironmentVariableW(L"WINE_SILVER_AUDIO_PRIO", off, 2) == 1 && off[0] == '0') return FALSE;
    for (i = 0; i < ARRAY_SIZE(names); i++) if (!lstrcmpiW(name, names[i])) return TRUE;
    return FALSE;
}

static HANDLE silver_start_task(BOOL audio, DWORD *index)
{
    struct silver_task *task;

    if (!(task = malloc(sizeof(*task))))
    {
        SetLastError(ERROR_OUTOFMEMORY);
        return NULL;
    }
    task->tid = GetCurrentThreadId();
    task->before = audio ? GetThreadPriority(GetCurrentThread()) : THREAD_PRIORITY_ERROR_RETURN;
    if (task->before != THREAD_PRIORITY_ERROR_RETURN)
        SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);
    EnterCriticalSection(&silver_cs);
    task->next = silver_tasks;
    silver_tasks = task;
    LeaveCriticalSection(&silver_cs);
    if (!*index) *index = InterlockedIncrement(&silver_last_index);
    return task;
}

static inline WCHAR *strdupAW(const char *src)
"""),
("""    FIXME("(%s,%p): stub\\n", debugstr_w(name), index);
""", """    TRACE("(%s,%p)\\n", debugstr_w(name), index);
"""),
("""        SetLastError(ERROR_INVALID_HANDLE);
        return NULL;
    }

    return (HANDLE)0x12345678;
}

BOOL WINAPI AvQuerySystemResponsiveness""", """        SetLastError(ERROR_INVALID_HANDLE);
        return NULL;
    }

    return silver_start_task(silver_audio_task(name), index);
}

BOOL WINAPI AvQuerySystemResponsiveness"""),
("""    FIXME("(%p): stub\\n", AvrtHandle);
    return TRUE;
""", """    struct silver_task **ptr, *task = NULL;

    TRACE("(%p)\\n", AvrtHandle);

    EnterCriticalSection(&silver_cs);
    for (ptr = &silver_tasks; *ptr; ptr = &(*ptr)->next)
    {
        /* only the thread itself can give it back, as on windows */
        if (*ptr != AvrtHandle || (*ptr)->tid != GetCurrentThreadId()) continue;
        task = *ptr;
        *ptr = task->next;
        break;
    }
    LeaveCriticalSection(&silver_cs);
    if (!task)
    {
        SetLastError(ERROR_INVALID_HANDLE);
        return FALSE;
    }
    /* leave it alone when the program has set another one meanwhile */
    if (task->before != THREAD_PRIORITY_ERROR_RETURN && GetThreadPriority(GetCurrentThread()) == THREAD_PRIORITY_TIME_CRITICAL)
        SetThreadPriority(GetCurrentThread(), task->before);
    free(task);
    return TRUE;
"""),
("""    FIXME("(%s,%s,%p): stub\\n", debugstr_w(task1), debugstr_w(task2), index);

    if (!task1 || task2)
""", """    TRACE("(%s,%s,%p)\\n", debugstr_w(task1), debugstr_w(task2), index);

    if (!task1)
"""),
("""    return (HANDLE)0x12345678;
}
""", """    return silver_start_task(silver_audio_task(task1) || (task2 && silver_audio_task(task2)), index);
}
"""),
])

edit(sys.argv[2], [
("""	FAudio_set_thread_name(__func__);

	hr = IAudioClient_GetService(
""", """	FAudio_set_thread_name(__func__);
	FAudio_PlatformThreadPriority(FAUDIO_THREAD_PRIORITY_HIGH);

	hr = IAudioClient_GetService(
"""),
("""	/* FIXME */
""", """	""" + note + """the mixing thread has to
	 * be in time whatever else runs */
	WCHAR off[2];
	if (GetEnvironmentVariableW(L"WINE_SILVER_AUDIO_PRIO", off, 2) == 1 && off[0] == '0') return;
	SetThreadPriority(GetCurrentThread(), priority == FAUDIO_THREAD_PRIORITY_HIGH ? THREAD_PRIORITY_TIME_CRITICAL :
			priority == FAUDIO_THREAD_PRIORITY_LOW ? THREAD_PRIORITY_LOWEST : THREAD_PRIORITY_NORMAL);
"""),
])
PY
}

# FlushViewOfFile held the program's memory lock until the system had taken all of it: 56 to 99 ms for 512 MB on a mac,
# and no other thread could allocate, free or ask about memory meanwhile. Only the look-up needs the lock. The same for
# MEM_RESET on macOS, where it takes nothing away (on linux it does, so there it stays as it is).
# Test: runtime/test/sp-standstill.c.
silver_flush_unlocked() {
  python3 - "$1" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
mark = 'silver-flush-unlocked v1'
if mark in s:
    print('already ' + mark)
    sys.exit()
def swap(old, new):
    global s
    if s.count(old) != 1:
        sys.exit('silver_flush_unlocked: anchor not found: ' + old)
    s = s.replace(old, new)

swap("""        if (!*size_ptr) *size_ptr = view->size;
        *addr_ptr = addr;
#ifdef MS_ASYNC
        if (msync( ROUND_ADDR( addr, host_page_mask ), ROUND_SIZE( addr, *size_ptr, host_page_mask ), MS_ASYNC ))
            status = STATUS_NOT_MAPPED_DATA;
#endif
    }
    server_leave_uninterrupted_section( &virtual_mutex, &sigset );
""", """        if (!*size_ptr) *size_ptr = view->size;
        *addr_ptr = addr;
    }
    server_leave_uninterrupted_section( &virtual_mutex, &sigset );
#ifdef MS_ASYNC
    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), """ + mark + """: without the lock, this can take long */
    if (!status && msync( ROUND_ADDR( addr, host_page_mask ), ROUND_SIZE( addr, *size_ptr, host_page_mask ), MS_ASYNC ))
        status = STATUS_NOT_MAPPED_DATA;
#endif
""")
swap("""        else madvise( base, size, MADV_DONTNEED );
""", """#ifdef __APPLE__
        else silver_reset = TRUE;  /* """ + mark + """: below, without the lock */
#else
        else madvise( base, size, MADV_DONTNEED );
#endif
""")
# the function that MEM_RESET is in: its variables, and after it lets the lock go
at = s.index('silver_reset = TRUE')
top = s.rindex('    struct file_view *view;\n', 0, at)
s = s[:top] + '    BOOL silver_reset = FALSE;\n' + s[top:]
at = s.index('silver_reset = TRUE')
leave = '    server_leave_uninterrupted_section( &virtual_mutex, &sigset );\n'
end = s.index(leave, at) + len(leave)
if '\n}\n' in s[at:end]:
    sys.exit('silver_flush_unlocked: the end of the function is not as expected')
s = s[:end] + '    if (silver_reset) madvise( base, size, MADV_DONTNEED );\n' + s[end:]
open(p, 'w').write(s)
print('applied ' + mark)
PYEOF
}

# The server writes the registry as text every 30 s when something changed, and every Wine program waits for it meanwhile.
# Binary values (the certificates are hundreds of KB) took one fprintf per byte. Whole lines now, the file stays the same.
silver_reg_lines() {
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
text = open(path, encoding='utf-8').read()
if 'silver-reg-lines v1' in text:
    print('already')
    sys.exit(0)
old = """    for (i = 0; i < value->len; i++)
    {
        count += fprintf( f, "%02x", *((unsigned char *)value->data + i) );
        if (i < value->len-1)
        {
            fputc( ',', f );
            if (++count > 76)
            {
                fprintf( f, "\\\\\\n  " );
                count = 2;
            }
        }
    }
    fputc( '\\n', f );
"""
new = """    /* silver-reg-lines v1: a line at a time, one call per byte kept the whole server busy */
    for (i = 0; i < value->len; i++)
    {
        static const char digits[] = "0123456789abcdef";
        unsigned char byte = *((unsigned char *)value->data + i);

        if (pos > sizeof(line) - 8)
        {
            fwrite( line, 1, pos, f );
            pos = 0;
        }
        line[pos++] = digits[byte >> 4];
        line[pos++] = digits[byte & 15];
        count += 2;
        if (i < value->len-1)
        {
            line[pos++] = ',';
            if (++count > 76)
            {
                memcpy( line + pos, "\\\\\\n  ", 4 );
                pos += 4;
                count = 2;
            }
        }
    }
    line[pos++] = '\\n';
    fwrite( line, 1, pos, f );
"""
head = """static void dump_value( const struct key_value *value, FILE *f )
{
    unsigned int i, dw;
"""
if text.count(old) != 1 or text.count(head) != 1:
    sys.exit('the place for silver_reg_lines is not in ' + path)
text = text.replace(old, new).replace(head, head + "    char line[1024];\n    size_t pos = 0;\n")
open(path, 'w', encoding='utf-8').write(text)
PY
}

# A call whose answer comes from the server into memory that can't be written ended its thread without a word. Windows says
# STATUS_ACCESS_VIOLATION. Only what used to end the thread is different, the way of every other call stays as it is.
silver_bad_reply() {
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
text = open(path, encoding='utf-8').read()
if 'silver-bad-reply v1' in text:
    print('already')
    sys.exit(0)
def swap(old, new):
    global text
    if text.count(old) != 1:
        sys.exit('the place for silver_bad_reply is not in ' + path + ': ' + old)
    text = text.replace(old, new)
swap(""" *           read_reply_data
 *
 * Read data from the reply buffer; helper for wait_reply.
 */
static BOOL read_reply_data( void *buffer, size_t size )
{
""", """ *           drop_reply_data
 *
 * Silver Palace (runtime/build-wine.sh in silver-palace-launcher), silver-bad-reply v1: the program's buffer can't be
 * written. Take what is left of the answer out of the pipe, the next one starts after it. macOS may have taken a part out
 * before it failed, so this also ends when nothing comes any more.
 */
static void drop_reply_data( size_t size )
{
    int fd = ntdll_get_thread_data()->reply_fd;
    char scratch[4096];

    while (size)
    {
        struct pollfd pfd = { .fd = fd, .events = POLLIN };
        ssize_t ret = poll( &pfd, 1, 200 );

        if (ret > 0) ret = read( fd, scratch, min( size, sizeof(scratch) ));
        else if (!ret) return;
        if (ret > 0) size -= ret;
        else if (!ret || errno != EINTR) return;  /* the next call notices that the server is gone */
    }
}


/***********************************************************************
 *           read_reply_data
 *
 * Read data from the reply buffer; helper for wait_reply.
 */
static BOOL read_reply_data( void *buffer, size_t size, BOOL *fault )
{
""")
swap("""        if (errno == EPIPE) break;
        server_protocol_perror("read");
""", """        if (errno == EPIPE) break;
        if (errno == EFAULT && fault)
        {
            drop_reply_data( size );
            *fault = TRUE;
            return TRUE;
        }
        server_protocol_perror("read");
""")
swap("""    if (!read_reply_data( &req->u.reply, sizeof(req->u.reply) )) return STATUS_THREAD_IS_TERMINATING;
    if (req->u.reply.reply_header.reply_size &&
        !read_reply_data( req->reply_data, req->u.reply.reply_header.reply_size ))
        return STATUS_THREAD_IS_TERMINATING;
""", """    BOOL fault = FALSE;

    if (!read_reply_data( &req->u.reply, sizeof(req->u.reply), NULL )) return STATUS_THREAD_IS_TERMINATING;
    if (req->u.reply.reply_header.reply_size &&
        !read_reply_data( req->reply_data, req->u.reply.reply_header.reply_size, &fault ))
        return STATUS_THREAD_IS_TERMINATING;
    if (fault) return STATUS_ACCESS_VIOLATION;
""")
if '#include <poll.h>' not in text:
    swap('#include <unistd.h>\n', '#include <unistd.h>\n#include <poll.h>\n')
open(path, 'w', encoding='utf-8').write(text)
PY
}

# Patch files that go on top of the edits above (runtime/patches/wine-cx26.3/late), so their lines are the ones of the
# finished files. They have to fit exactly.
silver_late_patches() {
  local src="$1" dir p i done_up_to=0
  local -a all
  dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/patches/wine-cx26.3/late"
  all=("$dir"/*.patch)
  # a later patch may change the lines of an earlier one: the last one that can be taken out again tells how far the tree is
  for ((i = ${#all[@]}; i > 0; i--)); do
    (cd "$src" && patch -p1 -R --dry-run -s -f -F0 < "${all[i - 1]}" > /dev/null 2>&1) && { done_up_to=$i; break; }
  done
  for ((i = 0; i < ${#all[@]}; i++)); do
    p="${all[i]}"
    if ((i < done_up_to)); then echo "already ${p##*/}"; continue; fi
    (cd "$src" && patch -p1 --dry-run -s -f -F0 < "$p") || { echo "doesn't fit: ${p##*/}" >&2; return 1; }
    (cd "$src" && patch -p1 -s -f -F0 --no-backup-if-mismatch < "$p") || return 1
  done
}

# Retina mode (the launcher's Retina setting) and the display's refresh rate. winemac.drv remembers
# the display mode Wine started in (a volatile registry key that lives as long as the wineserver,
# which the launcher keeps running between games) and reports the desktop in Retina pixels only while
# the display is in that mode; a running process looks again only after it changed the mode itself.
# The refresh rate was part of the comparison, so after a change of it (60 Hz <-> 120 Hz ProMotion)
# everyone was told a desktop in points, half the size, while a game that had started in Retina mode
# went on converting coordinates as Retina: at the next click in its full-screen window Wine clipped
# the cursor to the monitor as it now knew it, the game's process halved that once more, and the
# mouse could not leave the top left quarter of the screen. (A game started after the change got no
# Retina mode at all.) This edit takes the rate out of the comparison. Seen on the Mac (started at
# 120 Hz, display switched to 60 Hz): sp3 reports 1800x1169, sp4 stays at 3600x2338.
# Not changed: a mode of another size, with other flags or another pixel encoding is still not the
# start mode, nor is any mode of a display attached after the wineserver started (nothing stored for
# it), and running processes are still not told when Retina mode goes off. Cocoa's own comparison
# (mode:matchesMode: in cocoa_app.m) still tells rates apart, so a program can ask for another rate.
# Test tools: runtime/test (sp-cliptest.exe while sp-display toggle switches the rate).
silver_retina_refresh() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/display.c'
mark = 'silver-retina-refresh v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver-retina-refresh' in s:
    sys.exit('ERROR: dlls/winemac.drv/display.c has another silver-retina-refresh: run fetch for a new tree')
decl = '    double mode_refresh;\n'
test = ('    mode_refresh = CGDisplayModeGetRefreshRate(mode);\n'
        '    if (!mode_refresh)\n'
        '        mode_refresh = 60;\n'
        '    if (fabs(desc->refresh - mode_refresh) > 0.1)\n'
        '        return FALSE;\n')
note = ('    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), %s: the refresh\n'
        '     * rate is not compared. The mode Wine started in and the same mode at another rate (60 Hz,\n'
        '     * 120 Hz ProMotion) count as one mode, so a change of the rate while programs run does not\n'
        '     * turn Retina mode off: that left the desktop at half its size and a game that had started\n'
        '     * in Retina mode with its mouse held in the top left quarter of the screen. Size, flags and\n'
        '     * pixel encoding are compared as before. */\n' % mark)
if s.count(decl) != 1 or s.count(test) != 1:
    sys.exit('ERROR: dlls/winemac.drv/display.c: display_mode_matches_descriptor does not compare the '
             'refresh rate the way this edit expects')
s = s.replace(decl, '').replace(test, note)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# The hidden official launcher showed in the Dock next to the game, with the same icon, for the two
# minutes the launcher app lets it live after the game's start (user report 2026-12-12: "two
# windows"). winemac.drv gives a process its Dock icon (activation policy "regular") when it first
# shows a window, and never takes it back; the official launcher shows its window for a moment at
# start before spwin hides it. With this edit that one program has a Dock icon only while one of
# its windows is on screen: both the step to "regular" and the step back to "accessory" are decided
# a second after a window is shown or hidden, so the short flash at start gives no icon at all, and
# "Show Launcher" gets the icon back. WINE_SILVER_LAUNCHER_DOCK=1 keeps the old behaviour.
silver_launcher_dock() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-launcher-dock v2'
paths = [sys.argv[1] + '/cocoa_app.m', sys.argv[1] + '/cocoa_window.m']
texts = []
for path in paths:
    with open(path, encoding='utf-8') as f:
        texts.append(f.read())
if all(mark in t for t in texts):
    print('already ' + mark)
    sys.exit(0)
# An earlier version of this edit (a tree that was built with it) is taken out first.
was = ''
if any('silver-launcher-dock' in t or 'silverDock' in t for t in texts):
    import re
    found = re.search(r'silver-launcher-dock v\d+', texts[0])
    was = found.group(0) if found else 'silver-launcher-dock'
    texts[0], n1 = re.subn(r'    /\* Silver Palace \(runtime/build-wine\.sh in silver-palace-launcher\), silver-launcher-dock v\d+\.\n.*?'
                           r'(?=    - \(void\) transformProcessToForeground:)', '', texts[0], flags=re.S)
    texts[0], n2 = re.subn(r'        /\* silver-launcher-dock v\d+: decided a second later.*?            return;\n        \}\n', '',
                           texts[0], flags=re.S)
    texts[1], n3 = re.subn(r'        \[controller performSelector:@selector\(silverDockLater\)\];[^\n]*\n', '', texts[1])
    if (n1, n2, n3) != (1, 1, 1) or any('silver-launcher-dock' in t or 'silverDock' in t or 'silver_dock' in t for t in texts):
        sys.exit('ERROR: dlls/winemac.drv has a silver-launcher-dock this edit cannot replace: run fetch for a new tree')
method = '''    - (void) transformProcessToForeground:(BOOL)activateIfTransformed
    {
'''
first = '''        if ([NSApp activationPolicy] != NSApplicationActivationPolicyRegular)
        {
            NSMenu* mainMenu;
'''
hide = '''        [self endWindowDragging];
        [controller windowWillOrderOut:self];
'''
helpers = '''    /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
     * The official launcher (SilverPalaceLauncherGlobal.exe) runs with its windows hidden while it
     * starts the game, and would sit in the Dock next to the game with the same icon. For that
     * program the Dock icon follows its windows: a second after one is shown or hidden, the
     * process is "regular" if a window is on screen (or minimized) and "accessory" if none is.
     * A window that is shown and hidden again within that second changes nothing.
     * WINE_SILVER_LAUNCHER_DOCK=1 turns this off. */
    static BOOL silver_dock_pass, silver_dock_pending, silver_dock_activate;

    static BOOL silver_dock_process(void)
    {
        static int wanted = -1;

        if (wanted < 0)
        {
            const char* env = getenv("WINE_SILVER_LAUNCHER_DOCK");
            NSString* bundle = [[[NSBundle mainBundle] bundlePath] lastPathComponent];
            NSString* name = [[NSProcessInfo processInfo] processName];
            NSString* exe = @"SilverPalaceLauncherGlobal";

            wanted = !(env && !strcmp(env, "1")) &&
                     ((bundle && [bundle rangeOfString:exe options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                      (name && [name rangeOfString:exe options:NSCaseInsensitiveSearch].location != NSNotFound));
        }
        return wanted;
    }

    - (void) silverDockCheck
    {
        BOOL shown = NO;
        NSWindow* window;

        silver_dock_pending = NO;
        for (window in [NSApp windows])
        {
            if ([window isKindOfClass:[WineWindow class]] && ([window isVisible] || [window isMiniaturized]))
            {
                shown = YES;
                break;
            }
        }
        if (shown && [NSApp activationPolicy] != NSApplicationActivationPolicyRegular)
        {
            silver_dock_pass = YES;
            [self transformProcessToForeground:silver_dock_activate];
            silver_dock_pass = NO;
        }
        else if (!shown && [NSApp activationPolicy] == NSApplicationActivationPolicyRegular)
            [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        silver_dock_activate = NO;
    }

    /* A window of this process was shown or hidden: look at the Dock icon a second from now. */
    - (void) silverDockLater
    {
        if (!silver_dock_process() || silver_dock_pending) return;
        silver_dock_pending = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [self silverDockCheck];
        });
    }

'''
gate = '''        /* ''' + mark + ''': decided a second later for the official launcher */
        if (silver_dock_process() && !silver_dock_pass &&
            [NSApp activationPolicy] != NSApplicationActivationPolicyRegular)
        {
            if (activateIfTransformed) silver_dock_activate = YES;  /* as the callers of this second asked */
            [self silverDockLater];
            return;
        }
'''
hook = '''        [controller performSelector:@selector(silverDockLater)];  /* ''' + mark + ''' */
'''
if texts[0].count(method + first) != 1 or texts[1].count(hide) != 1:
    sys.exit('ERROR: dlls/winemac.drv: transformProcessToForeground or doOrderOut is not as this edit expects it')
texts[0] = texts[0].replace(method + first, helpers + method + gate + first)
texts[1] = texts[1].replace(hide, hide + hook)
for path, text in zip(paths, texts):
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
print(('replaced %s with ' % was if was else 'applied ') + mark)
PY
}

# Issue #14: the game's full-screen window is a borderless window over the whole screen, not a macOS
# full-screen Space, and winemac.drv never sets the app's presentation options. Wine holds the
# pointer inside the screen while the camera turns, but the real pointer still reaches the bottom
# edge, where macOS brings up the Dock (the Dock's reveal zone), and the Mac cursor shows over the
# game until the pointer leaves that zone. Clipping settings (UseConfinementCursorClipping, the
# event tap) only decide how the pointer is held inside the screen, so they cannot stop it. The
# Mac driver's CaptureDisplaysForFullscreen would, but it captures every display, which also hides
# the input method's candidate window and notifications.
# With this edit, while one of the app's visible windows on the current Space is full screen, the app
# asks for NSApplicationPresentationHideDock | HideMenuBar (macOS keeps them only while the app is
# in front, and puts the Dock back on Cmd-Tab). When no such window is left the edit takes back only
# what it set. WINE_SILVER_FULLSCREEN_DOCK=1 turns it off.
silver_fullscreen_dock() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-fullscreen-dock v1'
path = sys.argv[1] + '/cocoa_app.m'
with open(path, encoding='utf-8') as f:
    text = f.read()
if mark in text:
    print('already ' + mark)
    sys.exit(0)
if 'silver-fullscreen-dock' in text or 'silverFullscreenDock' in text:
    sys.exit('ERROR: dlls/winemac.drv has another silver-fullscreen-dock: run fetch for a new tree')
method = '''    - (void) updateFullscreenWindows
    {
'''
helper = '''    /* Silver Palace (runtime/build-wine.sh in silver-wine), ''' + mark + '''.
     * A full-screen Wine window is a borderless window over the whole screen, not a full-screen
     * Space, so the pointer at the bottom edge brought up the Dock (and the Mac cursor) over the
     * game. While a visible window of this app on the current Space is full screen, the app hides
     * the Dock and the menu bar; macOS applies that only while the app is in front. When none is
     * left, only what this set is taken back. WINE_SILVER_FULLSCREEN_DOCK=1 turns it off. */
    - (void) silverFullscreenDock
    {
        static int off = -1;
        static BOOL hidden = NO;
        const NSApplicationPresentationOptions hide = NSApplicationPresentationHideDock |
                                                      NSApplicationPresentationHideMenuBar;
        const NSApplicationPresentationOptions others = NSApplicationPresentationAutoHideDock |
                                                        NSApplicationPresentationAutoHideMenuBar |
                                                        NSApplicationPresentationFullScreen;
        NSApplicationPresentationOptions now, want;
        BOOL anyFullscreen = NO;
        NSNumber* windowNumber;

        if (off < 0)
        {
            const char* env = getenv("WINE_SILVER_FULLSCREEN_DOCK");
            off = env && !strcmp(env, "1");
        }
        if (off) return;

        for (windowNumber in [NSWindow windowNumbersWithOptions:0])
        {
            WineWindow* window = (WineWindow*)[NSApp windowWithWindowNumber:[windowNumber integerValue]];
            if ([window isKindOfClass:[WineWindow class]] && window.fullscreen && [window isVisible])
            {
                anyFullscreen = YES;
                break;
            }
        }

        now = [NSApp presentationOptions];
        want = now;
        if (anyFullscreen && !hidden && !(now & (hide | others)))
            want = now | hide;  /* never over other Dock or menu bar options or a full-screen Space */
        else if (!anyFullscreen && hidden)
            want = now & ~hide;
        if (want == now) return;

        @try
        {
            [NSApp setPresentationOptions:want];
            hidden = (want & hide) == hide;
        }
        @catch (NSException* e)
        {
            NSLog(@"''' + mark + ''': presentation options 0x%lx not taken: %@", (unsigned long)want, e);
        }
    }

'''
call = '''        [self silverFullscreenDock];  /* ''' + mark + ''' */
'''
if text.count(method) != 1:
    sys.exit('ERROR: dlls/winemac.drv: updateFullscreenWindows is not as this edit expects it')
text = text.replace(method, helper + method + call)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
print('applied ' + mark)
PY
}

# Issue #14, second part: macOS hot corners still fired during play with sp13. On a Mac with one
# display the game's full-screen cursor clip (win32u clip_fullscreen_window, the monitor's rect) is
# the whole desktop, and macdrv_clip_cursor turns a clip that covers every screen into no clip at
# all, so the pointer reaches the screen's corners and edges, where hot corners (and the Dock)
# react. With this edit, while the front Wine window is full screen, such a clip becomes the desktop
# rect pulled in by WINE_SILVER_EDGE_INSET points on each side (default 2, 0 turns it off), so the
# pointer stays just inside the edges. Windows programs still get the clip they asked for; the
# game's camera keeps getting mouse movement at the edge as before.
silver_fullscreen_corners() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-fullscreen-corners v1'
path = sys.argv[1] + '/cocoa_app.m'
with open(path, encoding='utf-8') as f:
    text = f.read()
if mark in text:
    print('already ' + mark)
    sys.exit(0)
if 'silver-fullscreen-corners' in text or 'silver_edge_inset' in text:
    sys.exit('ERROR: dlls/winemac.drv has another silver-fullscreen-corners: run fetch for a new tree')
func = '''int macdrv_clip_cursor(CGRect r)
{
'''
loop_end = '''                if (!NSContainsRect(nsrect, [screen frame]))
                {
                    clipping = TRUE;
                    break;
                }
            }
'''
helper = '''/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
 * A clip that covers every screen means no clip on the Mac, so in a full-screen game the pointer
 * reached the screen's corners and edges, where hot corners and the Dock react. While the front Wine
 * window is full screen, such a clip is pulled in by WINE_SILVER_EDGE_INSET points (default 2,
 * 0 = off) on each side instead. Returns TRUE with the new rect when it applies. */
static BOOL silver_edge_inset(WineApplicationController* controller, CGRect* rect)
{
    static double inset = -1;
    WineWindow* front;
    CGRect inner;

    if (inset < 0)
    {
        const char* env = getenv("WINE_SILVER_EDGE_INSET");
        inset = env ? strtod(env, NULL) : 2;
        if (!(inset >= 0 && inset <= 64)) inset = 2;
    }
    if (inset == 0) return FALSE;

    front = [controller frontWineWindow];
    if (!front || !front.fullscreen) return FALSE;

    inner = CGRectInset(*rect, inset, inset);
    if (CGRectIsEmpty(inner)) return FALSE;
    *rect = inner;
    return TRUE;
}

'''
hook = '''            if (!clipping && silver_edge_inset(controller, &rect))  /* ''' + mark + ''' */
                clipping = TRUE;
'''
if text.count(func) != 1 or text.count(loop_end) != 1 or text.index(loop_end) < text.index(func):
    sys.exit('ERROR: dlls/winemac.drv: macdrv_clip_cursor is not as this edit expects it')
text = text.replace(loop_end, loop_end + hook)
text = text.replace(func, helper + func)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
print('applied ' + mark)
PY
}

# Mac cursor stays on screen during pad play (12/22 report, promo recording: the arrow shows on a
# mouse or trackpad touch, then sits there through minutes of controller play and only goes away
# on the next mouse touch). winemac.drv hides the Mac cursor with [NSCursor hide] and keeps its
# own flag for it, and two things leave the arrow up while the game wants it hidden:
#  1. handleMouseMove asks which window is under the pointer. If that is not a Wine window (an
#     overlay or banner of another app above the full-screen game), updateCursor unhides, and the
#     hide only comes back with the next mouse move over the game. With a pad that move never comes.
#  2. macOS shows a hidden cursor again by itself (Dock zone, app switch) and Wine's flag still
#     says hidden, so nothing hides it again.
# With this edit: while the app is active and the front Wine window is full screen, a mouse move
# over a non-Wine window no longer unhides a cursor the game wants hidden; and while the game
# wants it hidden a 0.5 s timer puts the hide back (late hide, or hide again when macOS shows it).
# Each case writes a "silver-cursor:" line (at most 40 a run) with the owner of the window under
# the pointer, so the launcher's log says which one it was. WINE_SILVER_CURSOR_HOLD=0 turns it off.
silver_cursor_hold() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-cursor-hold v1'
path = sys.argv[1] + '/cocoa_app.m'
with open(path, encoding='utf-8') as f:
    text = f.read()
if mark in text:
    print('already ' + mark)
    sys.exit(0)
if 'silver-cursor-hold' in text or 'silverCursor' in text:
    sys.exit('ERROR: dlls/winemac.drv has another silver-cursor-hold: run fetch for a new tree')
tag = '  /* ' + mark + ' */'
head = '''    - (void) updateCursor:(BOOL)force
    {
        if (force || lastTargetWindow)
        {
'''
other = '''        else
        {
            if (cursorIsCurrent)
            {
                [[NSCursor arrowCursor] set];
                cursorIsCurrent = FALSE;
            }
            if (cursorHidden)
'''
unhide = '''                [NSCursor unhide];
                cursorHidden = FALSE;
'''
want = '''        if (!clientWantsCursorHidden)
        {
            clientWantsCursorHidden = TRUE;
'''
statics = '''/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
 * The Mac cursor stayed on screen while the game wanted it hidden: a mouse move over a window of
 * another app (an overlay above the full-screen game) unhid it until the next mouse move, and
 * macOS can show a hidden cursor again by itself. See the methods before -updateCursor:.
 * WINE_SILVER_CURSOR_HOLD=0 turns it off. */
static NSTimer* silver_cursor_timer;
static int silver_cursor_extra_hides;
static int silver_cursor_notes;

static BOOL silver_cursor_enabled(void)
{
    static int on = -1;
    if (on < 0)
    {
        const char* env = getenv("WINE_SILVER_CURSOR_HOLD");
        on = !(env && !strcmp(env, "0"));
    }
    return on;
}

static void silver_cursor_note(const char* what)
{
    NSPoint point = [NSEvent mouseLocation];
    NSInteger number;
    NSString* owner = nil;
    long layer = 0;

    if (silver_cursor_notes >= 40) return;
    silver_cursor_notes++;

    number = [NSWindow windowNumberAtPoint:point belowWindowWithWindowNumber:0];
    if (number > 0)
    {
        NSArray* list = [(NSArray*)CGWindowListCopyWindowInfo(kCGWindowListOptionIncludingWindow,
                                                                (CGWindowID)number) autorelease];
        NSDictionary* info = [list count] ? [list objectAtIndex:0] : nil;
        owner = [info objectForKey:(NSString*)kCGWindowOwnerName];
        layer = [[info objectForKey:(NSString*)kCGWindowLayer] longValue];
    }
    fprintf(stderr, "silver-cursor: %s (pointer %.0f,%.0f, window under it: %s, layer %ld)\\n", what,
            point.x, point.y, owner ? [owner UTF8String] : "none", layer);
}

'''
methods = '''    /* ''' + mark + ''': is the pointer where the game's hidden cursor counts? Yes while the
     * app is active and the front Wine window is full screen (borderless over the screen or in a
     * Space of its own), or the pointer is on the front Wine window itself. */
    - (BOOL) silverCursorOverGame
    {
        WineWindow* front;
        NSPoint point;

        if (!silver_cursor_enabled() || ![NSApp isActive]) return NO;
        front = [self frontWineWindow];
        if (!front) return NO;
        if (front.fullscreen || ([front styleMask] & NSWindowStyleMaskFullScreen)) return YES;

        point = [NSEvent mouseLocation];
        return NSMouseInRect(point, [front contentRectForFrameRect:[front frame]], NO) &&
               [NSWindow windowNumberAtPoint:point belowWindowWithWindowNumber:0] == [front windowNumber];
    }

    - (void) silverCursorUnhide
    {
        [NSCursor unhide];
        for (; silver_cursor_extra_hides > 0; silver_cursor_extra_hides--)
            [NSCursor unhide];
    }

    - (void) silverCursorCheck:(NSTimer*)timer
    {
        if (!clientWantsCursorHidden || !silver_cursor_enabled())
        {
            [silver_cursor_timer invalidate];
            [silver_cursor_timer release];
            silver_cursor_timer = nil;
            return;
        }
        if (![self silverCursorOverGame]) return;

        if (!cursorHidden)
        {
            [NSCursor hide];
            cursorHidden = TRUE;
            silver_cursor_note("hidden late, the game wanted it hidden and it was left showing");
        }
        else
        {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            BOOL visible = CGCursorIsVisible();
#pragma clang diagnostic pop
            if (visible && silver_cursor_extra_hides < 8)
            {
                [NSCursor hide];
                silver_cursor_extra_hides++;
                silver_cursor_note("hidden again, macOS was showing it");
            }
        }
    }

    - (void) silverCursorWatch
    {
        if (silver_cursor_timer || !silver_cursor_enabled()) return;
        silver_cursor_timer = [[NSTimer timerWithTimeInterval:0.5
                                                       target:self
                                                     selector:@selector(silverCursorCheck:)
                                                     userInfo:nil
                                                      repeats:YES] retain];
        [[NSRunLoop mainRunLoop] addTimer:silver_cursor_timer forMode:NSRunLoopCommonModes];
    }

'''
hold = '''        else if (clientWantsCursorHidden && cursorHidden && [self silverCursorOverGame])''' + tag + '''
        {
            /* the pointer is over a window that is not Wine's, above the full-screen game:
               keep the game's cursor hidden */
            static NSTimeInterval last;
            NSTimeInterval now = [[NSProcessInfo processInfo] systemUptime];
            if (now - last > 5)
            {
                last = now;
                silver_cursor_note("kept hidden over a window that is not the game's");
            }
        }
'''
impl = '@implementation WineApplicationController\n'
ok = (text.count(head) == 1 and text.count(other) == 1 and text.count(unhide) == 2 and
      text.count(want) == 1 and text.count(impl) == 1 and 'frontWineWindow' in text and
      text.index(impl) < text.index(head) < text.index(other) < text.index(want))
if not ok:
    sys.exit('ERROR: dlls/winemac.drv: the cursor code in cocoa_app.m is not as this edit expects it')
text = text.replace(unhide, '''                [self silverCursorUnhide];''' + tag + '''
                cursorHidden = FALSE;
''')
text = text.replace(other, hold + other)
text = text.replace(want, want + '''            [self silverCursorWatch];''' + tag + '\n')
text = text.replace(head, methods + head)
text = text.replace(impl, statics + impl)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
print('applied ' + mark)
PY
}

# Native macOS full screen for the game (beta, 12/20 ask "macOS 네이티브 전체화면 지원 (초록 버튼, 스페이스)").
# winemac.drv gives a window the green full-screen button and Window > Enter Full Screen only when
# it is resizable (WS_THICKFRAME or a maximize box). The game's window is neither: windowed it has a
# title bar with a greyed green button, full screen it is a borderless window over the screen, so
# it could never go into a Space of its own. With this edit, in the game's process
# (SilverPalaceClient*, WINE_SILVER_NATIVE_FULLSCREEN=1 for every process, 0 off), a top-level
# window with a title bar, or a borderless one that covers a screen, can go full screen: green
# button, Window > Enter Full Screen and Ctrl+Cmd+F (Wine's own shortcut is Ctrl+Opt+Cmd+F, kept in
# other processes). While it is in the Space the Cocoa window is titled and resizable, which is
# what AppKit needs to take it in and bring it back (SDL does the same); Windows still gets its own
# style, and the sizes sent to Windows are worked out with that style. Leaving the Space puts the
# window's own style back. The hot corners edge inset (silver_fullscreen_corners) also counts a
# window in a Space as full screen. What the game makes of the new size is its business: windowed,
# it gets the Space's size like a resized window; on a Mac with a notch the Space is the part below it.
silver_native_fullscreen() { # <dlls/winemac.drv>
  python3 -I - "$1" <<'PY'
import sys
mark = 'silver-native-fullscreen v1'
win_path = sys.argv[1] + '/cocoa_window.m'
app_path = sys.argv[1] + '/cocoa_app.m'
with open(win_path, encoding='utf-8') as f:
    win = f.read()
with open(app_path, encoding='utf-8') as f:
    app = f.read()
if mark in win and mark in app:
    print('already ' + mark)
    sys.exit(0)
if 'silver-native-fullscreen' in win or 'silver-native-fullscreen' in app or 'silverSpace' in win:
    sys.exit('ERROR: dlls/winemac.drv has another silver-native-fullscreen: run fetch for a new tree')

def once(text, old, new, what):
    if text.count(old) != 1:
        sys.exit('ERROR: dlls/winemac.drv: ' + what + ' is not as this edit expects it')
    return text.replace(old, new)

tag = '  /* ' + mark + ' */'

# --- cocoa_window.m ---
impl = '@implementation WineWindow\n'
head = '''/* Silver Palace (runtime/build-wine.sh), ''' + mark + '''.
 * Lets the game's window go into a full-screen Space even though Windows calls it fixed-size:
 * a titled window or a borderless one over a screen gets NSWindowCollectionBehaviorFullScreenPrimary,
 * and while it is in the Space the Cocoa window is titled and resizable (silverSpace), with the
 * style Wine wants kept in silverWineStyle until it comes back out.
 * WINE_SILVER_NATIVE_FULLSCREEN=0 off, =1 every process; else the game's process only. */
BOOL silver_native_fullscreen_process(void)
{
    static int wanted = -1;

    if (wanted < 0)
    {
        const char* env = getenv("WINE_SILVER_NATIVE_FULLSCREEN");

        if (env && !strcmp(env, "0"))
            wanted = 0;
        else if (env && !strcmp(env, "1"))
            wanted = 1;
        else
        {
            NSString* bundle = [[[NSBundle mainBundle] bundlePath] lastPathComponent];
            NSString* name = [[NSProcessInfo processInfo] processName];
            NSString* exe = @"SilverPalaceClient";

            wanted = (bundle && [bundle rangeOfString:exe options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                     (name && [name rangeOfString:exe options:NSCaseInsensitiveSearch].location != NSNotFound);
        }
    }
    return wanted;
}

@interface WineWindow ()
{
    BOOL silverSpace;               /* ''' + mark + ''': in a Space with the style below put aside */
    NSUInteger silverWineStyle;
}
@end


'''
win = once(win, impl, head + impl, '@implementation WineWindow')

old = '''    - (BOOL) preventResizing
    {
'''
new = '''    /* ''' + mark + ''': may this window go full screen though Windows does not let it resize? */
    - (BOOL) silverFullscreenWanted:(NSUInteger)style
    {
        if (silverSpace) return YES;
        if (!silver_native_fullscreen_process() || (style & NSWindowStyleMaskUtilityWindow)) return NO;
        return (style & NSWindowStyleMaskTitled) || fullscreen;
    }

    /* ''' + mark + ''': AppKit takes a window into a Space and back only if it is titled and
     * resizable. Called as the window starts to go in; silverSpaceEnd puts Wine's style back. */
    - (void) silverSpaceBegin
    {
        const NSUInteger need = NSWindowStyleMaskTitled | NSWindowStyleMaskResizable;
        NSUInteger style = [self styleMask];

        if (silverSpace || (style & need) == need || !silver_native_fullscreen_process()) return;
        silverWineStyle = style & ~NSWindowStyleMaskFullScreen;
        silverSpace = YES;
        [self setStyleMask:style | need];
        if ([[self contentView] acceptsFirstResponder])
            [self makeFirstResponder:[self contentView]];
        [self adjustFeaturesForState];
    }

    - (void) silverSpaceEnd
    {
        NSString* title;

        if (!silverSpace) return;
        silverSpace = NO;
        title = [[[self title] copy] autorelease];
        [self setStyleMask:silverWineStyle & ~NSWindowStyleMaskFullScreen];
        if ([[self contentView] acceptsFirstResponder])
            [self makeFirstResponder:[self contentView]];
        if ([[self title] length] == 0 && [title length] > 0)
            [self setTitle:title];
        [self adjustFullScreenBehavior:[self collectionBehavior]];
        [self adjustFeaturesForState];
    }

    - (BOOL) preventResizing
    {
'''
win = once(win, old, new, 'preventResizing')

old = '''        return ([self styleMask] & NSWindowStyleMaskResizable) && (disabled || !resizable || preventForClipping);
'''
new = '''        if (silverSpace) return NO;''' + tag + '''
''' + old
win = once(win, old, new, 'preventResizing')

old = '''        if (style & NSWindowStyleMaskResizable)
            [[self standardWindowButton:NSWindowZoomButton] setEnabled:!self.disabled];
'''
new = old + '''        else if (([self collectionBehavior] & NSWindowCollectionBehaviorFullScreenPrimary) &&
                 silver_native_fullscreen_process())''' + tag + '''
            [[self standardWindowButton:NSWindowZoomButton] setEnabled:!self.disabled];
'''
win = once(win, old, new, 'adjustFeaturesForState')

old = '''            style & NSWindowStyleMaskResizable && !(style & NSWindowStyleMaskUtilityWindow) && !maximized &&'''
new = '''            (style & NSWindowStyleMaskResizable || [self silverFullscreenWanted:style]) &&''' + tag + '''
            !(style & NSWindowStyleMaskUtilityWindow) && !maximized &&'''
win = once(win, old, new, 'adjustFullScreenBehavior')

old = '''        NSUInteger newStyle = style_mask_for_features(wf) | (currentStyle & ~usedStyles);
'''
new = old + '''
        if (silverSpace)''' + tag + '''
        {
            silverWineStyle = newStyle & ~NSWindowStyleMaskFullScreen;
            newStyle |= NSWindowStyleMaskTitled | NSWindowStyleMaskResizable;
        }
'''
win = once(win, old, new, 'setWindowFeatures')

old = '''            fullscreen = nowFullscreen;
'''
new = old + '''            if (silver_native_fullscreen_process())''' + tag + '''
                [self adjustFullScreenBehavior:[self collectionBehavior]];
'''
win = once(win, old, new, 'updateFullscreen')

old = '''        macdrv_event* event;
        NSUInteger style = self.styleMask;
'''
new = '''        macdrv_event* event;
        NSUInteger style = silverSpace ? silverWineStyle : self.styleMask;''' + tag + '''
'''
win = once(win, old, new, 'postWindowFrameChanged')

old = '''        enteringFullScreen = TRUE;
        nonFullscreenFrame = self.wine_fractionalFrame;
'''
win = once(win, old, old + '        [self silverSpaceBegin];' + tag + '\n', 'windowWillEnterFullScreen')

old = '''    - (void) windowDidExitFullScreen:(NSNotification*)notification
    {
        exitingFullScreen = FALSE;
'''
win = once(win, old, old + '        [self silverSpaceEnd];' + tag + '\n', 'windowDidExitFullScreen')

old = '''        enteringFullScreen = FALSE;
        enteredFullScreenTime = 0;
'''
win = once(win, old, old + '        [self silverSpaceEnd];' + tag + '\n', 'windowDidFailToEnterFullScreen')

# --- cocoa_app.m ---
impl = '@implementation WineApplicationController\n'
app = once(app, impl, 'BOOL silver_native_fullscreen_process(void);' + tag + '\n\n' + impl,
           '@implementation WineApplicationController')

old = '''            [item setKeyEquivalentModifierMask:NSEventModifierFlagCommand |
                                               NSEventModifierFlagOption |
                                               NSEventModifierFlagControl];
'''
new = '''            [item setKeyEquivalentModifierMask:silver_native_fullscreen_process() ?''' + tag + '''
                                               NSEventModifierFlagCommand | NSEventModifierFlagControl :
                                               NSEventModifierFlagCommand |
                                               NSEventModifierFlagOption |
                                               NSEventModifierFlagControl];
'''
app = once(app, old, new, 'the Window menu')

# silver_fullscreen_corners (if this tree has it): a window in a Space is full screen too.
old = '''    if (!front || !front.fullscreen) return FALSE;
'''
new = '''    if (!front || !(front.fullscreen || ([front styleMask] & NSWindowStyleMaskFullScreen))) return FALSE;''' + tag + '''
'''
if app.count(old) == 1:
    app = app.replace(old, new)
else:
    print('note: no silver-fullscreen-corners in this tree, edge inset part skipped')

with open(win_path, 'w', encoding='utf-8') as f:
    f.write(win)
with open(app_path, 'w', encoding='utf-8') as f:
    f.write(app)
print('applied ' + mark)
PY
}

# The official launcher (SilverPalaceLauncherGlobal.exe, a Qt program) keeps a CPU core busy from the
# moment it starts until it is quit, which is while the game loads. Profiled on the Mac with the
# base's WINE_AZUR_STATS (5 s windows): one of its threads makes 1.6 to 1.8 million
# NtQuerySystemInformation(SystemDynamicTimeZoneInformation) calls, 2.2 million NtQuerySystemTime and
# 0.37 million NtQueryPerformanceCounter per window and nothing else, no wait, sleep or message call.
# That is 87,000 turns a second of a loop that makes two local times (Qt asks for the time zone again
# for each one, through the C runtime's _tzset), and the 11 microseconds a turn has are what those
# calls take: a wait written as a loop around the clock. The thread spins like that for 15 to 25
# seconds at a time with single waits of 5 to 15 seconds in between, 65 to 70 seconds of CPU in the
# 125 seconds until the launcher was quit.
# This edit makes ntdll slow such a loop down, in that program only: once a thread has made these
# calls for a second without a break, each one that comes straight after the previous one sleeps
# half a millisecond first (how a loop is told from work, and the limits: the comment the edit
# adds). Only for two minutes from the moment the launcher starts the game's process, though: before
# that the loop is part of what the launcher does to get the game started. Measured on the Mac
# (2026-12-12, 130 s from Play, two runs each): slowing the loop from the launcher's start on cut the
# launcher's CPU time from 74-77 s to 12 s, but the game's process came 6 s later (21 s instead of
# 15 s) and its window 9 s later; an earlier version that found the loop sooner delayed the game
# by 45 s. With the loop left alone until the game's start (the launcher starts SilverPalaceClient.exe,
# which starts the engine's program) the game's process and window come as soon as before, and the
# launcher uses 15 to 18 s of CPU in those 130 s instead of 74 to 77. The game's process is never touched. WINE_SILVER_TZPOLL=0 turns it off. A tree that has an
# earlier version of the edit gets it replaced. Test tool: runtime/test/sp-tzspin.c.
silver_tzpoll() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import re
import sys
path = sys.argv[1] + '/system.c'
path2 = sys.argv[1] + '/process.c'
mark = 'silver-tzpoll v3'
with open(path, encoding='utf-8') as f:
    s = f.read()
with open(path2, encoding='utf-8') as f:
    p = f.read()
# process.c: NtCreateUserProcess tells the block in system.c which program this process started.
decl_at = 'WINE_DEFAULT_DEBUG_CHANNEL(process);\n'
decl = 'extern void silver_tzpoll_child( const UNICODE_STRING *image );\n'
child_at = '    TRACE( "%s pid %04x tid %04x handles %p/%p\\n", debugstr_us(&path),\n'
child = '    silver_tzpoll_child( &path );\n'
if mark in s and p.count(decl) == 1 and p.count(child) == 1:
    print('already ' + mark)
    sys.exit(0)
if 'silver_tzpoll' in p:
    if p.count(decl) != 1 or p.count(child) != 1:
        sys.exit('ERROR: dlls/ntdll/unix/process.c has a silver-tzpoll this edit cannot replace: run fetch for a new tree')
    p = p.replace(decl, '').replace(child, '')
if 'silver_tzpoll' in p or p.count(decl_at) != 1 or p.count(child_at) != 1:
    sys.exit('ERROR: dlls/ntdll/unix/process.c: NtCreateUserProcess is not as this edit expects it')
anchor = 'static void get_timezone_info( RTL_DYNAMIC_TIME_ZONE_INFORMATION *tzi )\n{\n'
hook = '        silver_tzpoll();\n'
call = re.compile(r'(    case SystemDynamicTimeZoneInformation:[^\n]*\n    \{\n'
                  r'        RTL_DYNAMIC_TIME_ZONE_INFORMATION tz;\n\n)(        get_timezone_info\( &tz \);\n)')
# An earlier version of this edit (a tree that was built with it) is taken out first.
old = re.compile(r'/\* Silver Palace \(runtime/build-wine\.sh in silver-palace-launcher\), silver-tzpoll v\d+\.\n.*?(?='
                 + re.escape(anchor) + ')', re.S)
was = ''
if 'silver-tzpoll' in s or 'silver_tzpoll' in s:
    found = old.search(s)
    if not found or s.count(hook) != 1:
        sys.exit('ERROR: dlls/ntdll/unix/system.c has a silver-tzpoll this edit cannot replace: run fetch for a new tree')
    was = re.search(r'silver-tzpoll v\d+', found.group(0)).group(0)
    s = (s[:found.start()] + s[found.end():]).replace(hook, '')
    if 'silver-tzpoll' in s or 'silver_tzpoll' in s:
        sys.exit('ERROR: dlls/ntdll/unix/system.c: parts of %s are left: run fetch for a new tree' % was)
if s.count(anchor) != 1 or len(call.findall(s)) != 1:
    sys.exit('ERROR: dlls/ntdll/unix/system.c: get_timezone_info or its call for '
             'SystemDynamicTimeZoneInformation is not where this edit expects it')
block = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + r'''.
 * The official launcher (SilverPalaceLauncherGlobal.exe, a Qt program) has a thread that waits by
 * reading the clock in a loop and nothing else: Qt asks for the time zone again for every local
 * time it makes, so the loop makes about 350,000 of these calls a second, 2 to 4 microseconds
 * apart. It does that for 15 to 25 seconds at a time, again and again from the moment the
 * launcher starts, and keeps a CPU core busy while the game loads next to it.
 * A thread of that program is taken to be in such a loop once it has made SILVER_TZPOLL_CALLS of
 * these calls in each of SILVER_TZPOLL_WINDOWS windows of SILVER_TZPOLL_WINDOW_NS in a row, that
 * is for a second without a break. From then on, of calls that each come within
 * SILVER_TZPOLL_BACK_NS of the one before, the SILVER_TZPOLL_RUNth in a row and every one after it sleeps
 * SILVER_TZPOLL_SLEEP_US first. The loop then makes fewer than 2,000 of these calls a second and
 * notices what it waits for a few milliseconds late at most.
 * All of that only within SILVER_TZPOLL_GAME_NS of the moment this process started the game's
 * process (NtCreateUserProcess tells silver_tzpoll_child): slowing the loop before that made the
 * launcher start the game seconds later, so until then the loop is left alone.
 * Never delayed: other programs; a thread in its first second of such calls, so a job that is
 * done sooner; a call that comes SILVER_TZPOLL_BACK_NS or more after the one before, so calls
 * with other work in between.
 * The thread is out of the loop when it makes no call for SILVER_TZPOLL_AWAY_NS or no call had to
 * sleep for SILVER_TZPOLL_IDLE_NS, and has to be found again. In case such calls are a long job
 * after all and not waiting: one stretch of calls gets SILVER_TZPOLL_BUDGET_NS of sleep at most,
 * then it runs untouched until the thread has paused for SILVER_TZPOLL_REST_NS.
 * WINE_SILVER_TZPOLL=0 turns all of this off. */
#ifdef __APPLE__
#include <sys/event.h>
#endif

#define SILVER_TZPOLL_WINDOW_NS 100000000ull    /* counting window */
#define SILVER_TZPOLL_CALLS     5000            /* calls that make a window a busy one */
#define SILVER_TZPOLL_WINDOWS   10              /* busy windows in a row that put the thread in the loop */
#define SILVER_TZPOLL_AWAY_NS   50000000ull     /* no call for this long ends the loop and the count */
#define SILVER_TZPOLL_IDLE_NS   200000000ull    /* no call that had to sleep for this long ends the loop */
#define SILVER_TZPOLL_BACK_NS   20000ull        /* a call this soon after the last one came straight back */
#define SILVER_TZPOLL_RUN       16              /* calls straight back in a row before any is delayed */
#define SILVER_TZPOLL_SLEEP_US  500
#define SILVER_TZPOLL_BUDGET_NS 60000000000ull  /* most sleep for one stretch of calls */
#define SILVER_TZPOLL_REST_NS   1000000000ull   /* a pause this long starts a new stretch */
#define SILVER_TZPOLL_GAME_NS   120000000000ull /* how long after the game's start loops are slowed */

struct silver_tzpoll
{
    ULONGLONG    last;    /* when the thread's last call left silver_tzpoll(), 0: none yet */
    ULONGLONG    window;  /* start of the counting window */
    ULONGLONG    active;  /* when the loop was found or a call last slept */
    ULONGLONG    slept;   /* sleep handed out in this stretch */
    unsigned int calls;   /* calls in the counting window */
    unsigned int windows; /* busy windows in a row */
    unsigned int run;     /* calls in a row that came straight back, up to SILVER_TZPOLL_RUN */
    BOOL         busy;    /* in the loop */
};

static __thread struct silver_tzpoll silver_tzpoll_state;
static ULONGLONG silver_tzpoll_game;  /* when this process last started the game's process, 0: never */

static ULONGLONG silver_tzpoll_now(void)
{
    struct timespec ts;

    clock_gettime( CLOCK_MONOTONIC, &ts );
    return ts.tv_sec * 1000000000ull + ts.tv_nsec;
}

static void silver_tzpoll_sleep(void)
{
#ifdef __APPLE__
    /* macOS delays the ordinary timed waits (usleep, nanosleep) of an app none of whose windows can
     * be seen by tens of milliseconds, and the launcher is hidden while it starts the game; a
     * kevent timer marked critical is not delayed. A signal can end the wait early. */
    struct kevent64_s ev;
    int kq = kqueue(), n, err;

    if (kq >= 0)
    {
        EV_SET64( &ev, 1, EVFILT_TIMER, EV_ADD | EV_ONESHOT, NOTE_CRITICAL | NOTE_NSECONDS,
                  SILVER_TZPOLL_SLEEP_US * 1000, 0, 0, 0 );
        n = kevent64( kq, &ev, 1, &ev, 1, 0, NULL );
        err = errno;
        close( kq );
        if ((n == 1 && !(ev.flags & EV_ERROR)) || (n < 0 && err == EINTR)) return;
    }
#endif
    usleep( SILVER_TZPOLL_SLEEP_US );
}

static BOOL silver_tzpoll_wanted(void)
{
    static const char exe[] = "silverpalacelauncherglobal.exe";
    static int wanted = -1;

    if (wanted < 0)
    {
        RTL_USER_PROCESS_PARAMETERS *params = NtCurrentTeb()->Peb->ProcessParameters;
        const char *env = getenv( "WINE_SILVER_TZPOLL" );
        const WCHAR *name;
        unsigned int i, len;
        BOOL match;

        if (!params || !params->ImagePathName.Buffer) return FALSE;
        name = params->ImagePathName.Buffer;
        i = len = params->ImagePathName.Length / sizeof(WCHAR);
        while (i && name[i - 1] != '\\' && name[i - 1] != '/') i--;
        name += i;
        len -= i;
        match = (len == sizeof(exe) - 1) && !(env && !strcmp( env, "0" ));
        for (i = 0; match && i < len; i++)
            match = ((name[i] >= 'A' && name[i] <= 'Z') ? name[i] + 'a' - 'A' : name[i]) == exe[i];
        wanted = match;
    }
    return wanted;
}

/* NtCreateUserProcess: this process has started the program <image> (an NT path). */
extern void silver_tzpoll_child( const UNICODE_STRING *image );
void silver_tzpoll_child( const UNICODE_STRING *image )
{
    static const char game[] = "silverpalaceclient";  /* SilverPalaceClient.exe, SilverPalaceClient-Win64-Shipping.exe */
    const WCHAR *name = image->Buffer;
    unsigned int i, len;

    if (!name || !silver_tzpoll_wanted()) return;
    i = len = image->Length / sizeof(WCHAR);
    while (i && name[i - 1] != '\\' && name[i - 1] != '/') i--;
    name += i;
    len -= i;
    if (len < sizeof(game) - 1) return;
    for (i = 0; i < sizeof(game) - 1; i++)
        if (((name[i] >= 'A' && name[i] <= 'Z') ? name[i] + 'a' - 'A' : name[i]) != game[i]) return;
    silver_tzpoll_game = silver_tzpoll_now();
}

static void silver_tzpoll(void)
{
    static BOOL said;
    struct silver_tzpoll *state;
    ULONGLONG now, gap, game = silver_tzpoll_game;

    if (!game || !silver_tzpoll_wanted()) return;
    now = silver_tzpoll_now();
    if (now - game > SILVER_TZPOLL_GAME_NS) return;
    state = &silver_tzpoll_state;

    gap = now - state->last;
    if (gap > SILVER_TZPOLL_REST_NS) state->slept = 0;
    if (gap >= SILVER_TZPOLL_BACK_NS) state->run = 0;
    else if (state->run < SILVER_TZPOLL_RUN) state->run++;
    if (gap > SILVER_TZPOLL_AWAY_NS || (state->busy && now - state->active > SILVER_TZPOLL_IDLE_NS))
    {
        state->busy = FALSE;
        state->window = now;
        state->calls = state->windows = 0;
    }

    if (!state->busy)
    {
        if (now - state->window >= SILVER_TZPOLL_WINDOW_NS)
        {
            state->windows = state->calls >= SILVER_TZPOLL_CALLS ? state->windows + 1 : 0;
            state->window = now;
            state->calls = 0;
            if (state->windows >= SILVER_TZPOLL_WINDOWS)
            {
                state->busy = TRUE;
                state->active = now;
                if (!said)  /* one line in the launcher's log, whatever WINEDEBUG says */
                {
                    said = TRUE;
                    MESSAGE( "silver-tzpoll: the game is started and thread %04x of the official launcher reads the clock in a busy loop; "
                             "such a loop now sleeps %u us between reads (WINE_SILVER_TZPOLL=0 turns this off)\n",
                             (unsigned int)GetCurrentThreadId(), SILVER_TZPOLL_SLEEP_US );
                }
            }
        }
        state->calls++;
    }

    if (state->busy && state->run >= SILVER_TZPOLL_RUN && state->slept < SILVER_TZPOLL_BUDGET_NS)
    {
        silver_tzpoll_sleep();
        state->last = state->active = silver_tzpoll_now();
        state->slept += state->last - now;
        return;
    }
    state->last = now;
}

'''
s = call.sub(lambda m: m.group(1) + hook + m.group(2), s, count=1)
s = s.replace(anchor, block + anchor)
p = p.replace(decl_at, decl_at + decl).replace(child_at, child + child_at)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
with open(path2, 'w', encoding='utf-8') as f:
    f.write(p)
print(('replaced %s with ' % was if was else 'applied ') + mark)
PY
}

# Unreal's render thread waits for the RHI thread in a loop around SwitchToThread/Sleep(0). On DXMT at the
# title screen that was 2.1 million NtYieldExecution calls a second, about 17,700 per frame, and 89% of a
# core (Mac, 2026-12-19, sp15t run P). sched_yield comes straight back when nothing else wants the core,
# so the loop just burns it. Now a thread that has yielded without a break for WINE_SILVER_YIELD_SPIN_US
# (default 500) sleeps WINE_SILVER_YIELD_SLEEP_US (default 50, 0 = off) per call from then on, until it
# does anything else for a moment. Waits shorter than the spin time are never touched.
# Mac, 2026-12-19/20 (DXMT, with silver_dxmt_getdata): title 240% -> 165% CPU, render thread 90% -> 19% of a
# core, 120 FPS either way; one blind fight round each felt the same to the owner. No change on D3DMetal.
silver_yield() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/sync.c'
mark = 'silver-yield v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver-yield' in s or 'silver_yield' in s:
    sys.exit('ERROR: dlls/ntdll/unix/sync.c has another version of silver-yield: run fetch for a new tree')
head = '''/******************************************************************
 *		NtYieldExecution (NTDLL.@)
 */
NTSTATUS WINAPI NtYieldExecution(void)
{
'''
if s.count(head) != 1:
    sys.exit('ERROR: dlls/ntdll/unix/sync.c: NtYieldExecution is not where this edit expects it')
block = '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + r'''.
 * A thread that calls NtYieldExecution (SwitchToThread, Sleep(0)) in a tight loop is waiting for
 * another thread, and sched_yield() comes straight back when no other thread wants the core, so
 * the loop keeps a core busy. The clock is read on every SILVER_YIELD_BATCH-th call: when a batch
 * took less than SILVER_YIELD_BATCH_NS the thread did nothing but yield. Once that has gone on for
 * the spin time, every call sleeps the sleep time instead of yielding, until one comes more than
 * SILVER_YIELD_GAP_NS after the last sleep ended (the thread did other work), which starts the
 * count again. WINE_SILVER_YIELD_SPIN_US (default 500, at most 100000) and
 * WINE_SILVER_YIELD_SLEEP_US (default 50, at most 1000, 0 = off). */
#define SILVER_YIELD_BATCH    64
#define SILVER_YIELD_BATCH_NS 200000ull
#define SILVER_YIELD_GAP_NS   30000ull

struct silver_yield
{
    ULONGLONG    last;   /* when the last batch ended or the last sleep ended */
    ULONGLONG    start;  /* when the run of tight batches began */
    unsigned int calls;
    BOOL         slow;   /* sleeping instead of yielding */
};

static __thread struct silver_yield silver_yield_state;

static ULONGLONG silver_yield_now(void)
{
    struct timespec ts;

    clock_gettime( CLOCK_MONOTONIC, &ts );
    return ts.tv_sec * 1000000000ull + ts.tv_nsec;
}

static unsigned int silver_yield_setting( const char *name, unsigned int value, unsigned int max )
{
    const char *env = getenv( name );

    if (env && *env >= '0' && *env <= '9') value = atoi( env );
    return value > max ? max : value;
}

/* TRUE: slept, the caller does not yield */
static BOOL silver_yield(void)
{
    static int sleep_us = -1;
    static ULONGLONG spin_ns;
    struct silver_yield *st = &silver_yield_state;
    ULONGLONG now;

    if (sleep_us < 0)
    {
        spin_ns = silver_yield_setting( "WINE_SILVER_YIELD_SPIN_US", 500, 100000 ) * 1000ull;
        sleep_us = silver_yield_setting( "WINE_SILVER_YIELD_SLEEP_US", 50, 1000 );
    }
    if (!sleep_us) return FALSE;
    if (!st->slow)
    {
        if (++st->calls % SILVER_YIELD_BATCH) return FALSE;
        now = silver_yield_now();
        if (now - st->last > SILVER_YIELD_BATCH_NS) st->start = now;
        else if (now - st->start >= spin_ns) st->slow = TRUE;
        st->last = now;
        if (!st->slow) return FALSE;
    }
    else
    {
        now = silver_yield_now();
        if (now - st->last > SILVER_YIELD_GAP_NS)
        {
            st->slow = FALSE;
            st->calls = 0;
            st->start = st->last = now;
            return FALSE;
        }
    }
    usleep( sleep_us );
    st->last = silver_yield_now();
    return TRUE;
}

'''
hook = '    if (silver_yield()) return STATUS_SUCCESS;  /* ' + mark + ' */\n'
s = s.replace(head, block + head + hook)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# Silver Palace on DXMT's Direct3D 11 stopped at start, every time, with an integer division of 0 by
# 0 in the game's own code. Found on the Mac (2026-12-12) with a DXMT build that logs its calls: right
# after its device exists the game measures the GPU's clock, several rounds of End(TIMESTAMP),
# End(EVENT), Flush, then GetData(EVENT) until that says the GPU is done, then GetData(TIMESTAMP)
# once. In Direct3D 11 the timestamp has to be there by then, it was issued before the event. In DXMT
# the event comes from the GPU itself, but a timestamp's value is handed over later, by the thread
# that cleans up after a finished command buffer, so the one read came back S_FALSE in every round
# and the game divided by its count of good rounds. This edit gives End(TIMESTAMP) an event of its
# own behind the sample; when that has been signalled and the value is not there yet, GetData waits
# for the clean-up of the command buffer the sample went into, which is then a matter of
# microseconds, instead of answering S_FALSE. Runs on the DXMT source after the base's own patches.
silver_dxmt_timestamp() { # <DXMT source directory>
  python3 -I - "$1" <<'PY'
import sys
root = sys.argv[1]
mark = 'silver-dxmt-timestamp v1'
paths = [root + '/src/d3d11/d3d11_query.hpp', root + '/src/d3d11/d3d11_context_imm.cpp']
texts = []
for path in paths:
    with open(path, encoding='utf-8') as f:
        texts.append(f.read())
if all(mark in t for t in texts):
    print('already ' + mark)
    sys.exit(0)
if any('silver' in t for t in texts):
    sys.exit('ERROR: the DXMT source has parts of another silver edit: build DXMT from a new clone')
edits = [
    # the query remembers where its sample went
    (0, '''class MTLD3D11TimestampQuery : public ID3D11Query1 {
public:
''', '', '''  /* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
   * End() on the immediate context notes the event it puts behind the sample and the command
   * chunk both went into; GetData() uses them (d3d11_context_imm.cpp). 0: none. */
  uint64_t silver_event_id = 0;
  uint64_t silver_chunk_id = 0;
'''),
    # End(TIMESTAMP): an event of its own right behind the sample
    (1, '''          enc.sampleTimestamp(std::move(query));
        });
''', '''        promote_flush = true;
''', '''        {
          /* ''' + mark + ''': see GetData() */
          auto silver_query = static_cast<MTLD3D11TimestampQuery *>(pAsync);
          auto silver_event_id = cmd_queue.GetNextEventSeqId();
          silver_query->silver_event_id = silver_event_id;
          silver_query->silver_chunk_id = cmd_queue.CurrentSeqId();
          EmitOP([silver_event_id](ArgumentEncodingContext &enc) mutable {
            enc.signalEvent(silver_event_id);
          });
          ctx_state.has_dirty_op_since_last_event = false;
        }
'''),
    # GetData(TIMESTAMP): the GPU is past the sample, only the hand-over of its value is missing
    (1, '''      hr = static_cast<MTLD3D11TimestampQuery *>(pAsync)->GetData(data_ptr);
''', '', '''      /* ''' + mark + ''': the value is handed over by the thread that cleans up after a finished
       * command buffer, later than the GPU signals the events in it. A program that has seen a
       * later event finished may take the timestamp for finished too (Direct3D 11 answers in
       * order), so once the event behind the sample is signalled, wait for that clean-up instead
       * of answering S_FALSE. The chunk is on its way then, so the wait is short and ends. */
      if (hr == S_FALSE) {
        auto silver_query = static_cast<MTLD3D11TimestampQuery *>(pAsync);
        if (silver_query->silver_event_id && cmd_queue.SignaledEventSeqId() >= silver_query->silver_event_id) {
          cmd_queue.WaitCPUFence(silver_query->silver_chunk_id);
          hr = silver_query->GetData(data_ptr);
        }
      }
'''),
]
# each edit: (file, the lines before the new text, the lines after it, the new text)
for index, before, after, text in edits:
    if texts[index].count(before + after) != 1:
        sys.exit('ERROR: %s is not as this edit expects it (%s)' % (paths[index], before.splitlines()[0].strip()))
for index, before, after, text in edits:
    texts[index] = texts[index].replace(before + after, before + text + after)
for path, text in zip(paths, texts):
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
print('applied ' + mark)
PY
}

# Silver Palace on DXMT used about 1.6 cores more than on D3DMetal at the title screen (Mac,
# 2026-12-14): one game thread asked DXMT about 5.6 million times a second whether an EVENT query
# was done, the way Unreal waits for a query (GetData in a loop with a clock check, no sleep),
# and DXMT answers "not yet" at once. In game the same loop runs on EVENT (2.6 M/s) and OCCLUSION
# (0.87 M/s) queries. A test build that slept 200 us on every repeated poll cut the title from 251%
# to 111% CPU but played rougher in game (fixed sleeps add up). So v3 does not sleep: a thread that
# has polled the same not-ready query WINE_SILVER_DXMT_POLL_SPIN times in a row (default 1024, well
# under a millisecond) waits on DXMT's own Metal shared event instead, and wakes the moment the GPU
# signals: for an EVENT query the event it was issued with, for the others the next event (every
# command chunk signals one). Each wait ends after WINE_SILVER_DXMT_POLL_WAIT_MS at the latest
# (default 1, 0 = off, at most 4).
# Mac, 2026-12-19: title 325% -> 240% CPU (RHI thread 94% -> 12% of a core), 120 FPS and no frame over
# 20 ms either way; with silver_yield 165%.
silver_dxmt_getdata() { # <DXMT source directory>
  python3 -I - "$1" <<'PY'
import sys
root = sys.argv[1]
mark = 'silver-dxmt-getdata v3'
paths = [root + '/src/d3d11/d3d11_query.hpp', root + '/src/d3d11/d3d11_context_imm.cpp']
texts = []
for path in paths:
    with open(path, encoding='utf-8') as f:
        texts.append(f.read())
if all(mark in t for t in texts):
    print('already ' + mark)
    sys.exit(0)
if any('silver-dxmt-getdata' in t or 'silver-getdata' in t for t in texts):
    sys.exit('ERROR: the DXMT source has another version of this edit or the test build of it: build DXMT from a new clone')
edits = [
    # an EVENT query tells which event value it waits for
    (0, '''  virtual EventState CheckEventState(uint64_t coherent_seq_id) = 0;
''', '''  virtual uint64_t SilverSignalAt() = 0; /* ''' + mark + ''' */
''', 'after'),
    (0, '''  EventState CheckEventState(uint64_t coherent_seq_id) override {
''', '''  uint64_t SilverSignalAt() override { return should_be_signaled_at; } /* ''' + mark + ''' */

''', 'before'),
    # the wait, at the top of namespace dxmt
    (1, '''namespace dxmt {
''', '''
/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
 * A thread that has asked about the same query SilverPollSetting(spin) times in a row and got
 * "not yet" every time is spinning on it. From then on each such answer first waits on the command
 * queue's Metal shared event: for the value an EVENT query was issued with, or for the next value
 * (every command chunk signals one when the GPU is done with it). The wait ends when the GPU
 * signals, or after SilverPollSetting(wait) ms. After a signal the count starts again, so the
 * thread polls freely while the result is handed over. */
static uint64_t SilverPollSetting(bool spin) {
  static const struct Settings {
    uint64_t spin = 1024, wait_ms = 1;
    static bool read(const char *name, uint64_t &value) {
      char text[16];
      DWORD n = GetEnvironmentVariableA(name, text, sizeof(text));
      if (!n || n >= sizeof(text))
        return false;
      value = 0;
      for (DWORD i = 0; i < n && text[i] >= '0' && text[i] <= '9'; i++)
        value = value * 10 + (text[i] - '0');
      return true;
    }
    Settings() {
      read("WINE_SILVER_DXMT_POLL_SPIN", spin);
      read("WINE_SILVER_DXMT_POLL_WAIT_MS", wait_ms);
      if (spin < 1)
        spin = 1;
      if (wait_ms > 4)
        wait_ms = 4;
      WARN("silver-dxmt-getdata: after ", spin, " polls in a row of a query that is not ready, each waits for the GPU's next signal, at most ",
           wait_ms, " ms (WINE_SILVER_DXMT_POLL_SPIN, WINE_SILVER_DXMT_POLL_WAIT_MS, 0 = off)");
    }
  } settings;
  return spin ? settings.spin : settings.wait_ms;
}

static void SilverPollDone(CommandQueue &queue, ID3D11Asynchronous *query, bool not_ready, uint64_t signal_at) {
  static thread_local ID3D11Asynchronous *previous;
  static thread_local uint64_t run;
  if (!not_ready || previous != query) {
    previous = not_ready ? query : nullptr;
    run = 0;
    return;
  }
  if (++run < SilverPollSetting(true) || !SilverPollSetting(false))
    return;
  uint64_t signaled = queue.SignaledEventSeqId();
  uint64_t target = signal_at > signaled ? signal_at : signaled + 1;
  queue.event.waitUntilSignaledValue(target, SilverPollSetting(false));
  if (queue.SignaledEventSeqId() >= target)
    run = 0;
}
''', 'after'),
    # every answer of a known query type goes through it
    (1, '''      cmd_queue.CurrentFrameStatistics().event_stall++;
      Flush();
    }
    return hr;
  }
''', '''      cmd_queue.CurrentFrameStatistics().event_stall++;
      Flush();
    }
    SilverPollDone(cmd_queue, pAsync, hr == S_FALSE, /* ''' + mark + ''' */
                   hr == S_FALSE && desc.Query == D3D11_QUERY_EVENT
                       ? static_cast<MTLD3D11EventQuery *>(pAsync)->SilverSignalAt() : 0);
    return hr;
  }
''', 'replace'),
]
for index, old, new, how in edits:
    if texts[index].count(old) != 1:
        sys.exit('ERROR: %s is not as this edit expects it (%s)' % (paths[index], old.splitlines()[0].strip()))
for index, old, new, how in edits:
    texts[index] = texts[index].replace(old, old + new if how == 'after' else new + old if how == 'before' else new)
for path, text in zip(paths, texts):
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
print('applied ' + mark)
PY
}

# DXMT tells a program how much graphics memory there is from Metal's recommendedMaxWorkingSetSize:
# half of it as the adapter's video memory, all of it as the budget of the local and of the
# non-local segment (so a program that adds them up sees more memory than the Mac has). On a Mac
# with unified memory one value, worked out once from the RAM size, is now reported as both the
# adapter's video memory and the local budget, and the non-local segment is empty.
silver_dxmt_vram() { # <DXMT source directory>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/src/dxgi/dxgi_adapter.cpp'
mark = 'silver-dxmt-vram v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver' in s:
    sys.exit('ERROR: the DXMT source has parts of another silver edit: build DXMT from a new clone')
edits = [
    # the value, worked out at the first question
    ('''class MTLDXGIAdapter : public MTLDXGIObject<IMTLDXGIAdapter> {
''', '''/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
 * The graphics memory reported on a Mac with unified memory, as the adapter's video memory and
 * as the budget of the local segment alike: a share of the RAM (45% up to 16 GB, 50% up to 24 GB,
 * 60% above), at most what Metal recommends. Worked out once; the log has one line with it. */
static uint64_t SilverUnifiedMemoryCap(WMT::Device device) {
  static const uint64_t cap = [&]() -> uint64_t {
    const uint64_t gib = 1ull << 30;
    uint64_t recommended = device.recommendedMaxWorkingSetSize();
    MEMORYSTATUSEX status = {};
    status.dwLength = sizeof(status);
    uint64_t ram = GlobalMemoryStatusEx(&status) ? status.ullTotalPhys : 0;
    uint64_t value = ram / 100 * (ram <= 16 * gib ? 45 : ram <= 24 * gib ? 50 : 60);
    if (!value || value > recommended)
      value = recommended;
    WARN("silver-dxmt-vram: unified memory, RAM ", ram >> 20, " MB, Metal recommends ",
         recommended >> 20, " MB: video memory and local budget ", value >> 20,
         " MB, non-local budget 0");
    return value;
  }();
  return cap;
}

''', ''),
    # the adapter's video memory
    ('''      pDesc->DedicatedVideoMemory = device_.recommendedMaxWorkingSetSize() / 2; // FIXME: use a more appropriate value
''', '''      pDesc->DedicatedVideoMemory = SilverUnifiedMemoryCap(device_); /* ''' + mark + ''' */
''', None),
    # the budgets: the same value for the local segment, nothing in the non-local one
    ('''    // we don't actually care about MemorySegmentGroup
    pVideoMemoryInfo->Budget = device_.recommendedMaxWorkingSetSize();
    pVideoMemoryInfo->CurrentUsage = device_.currentAllocatedSize();
''', '''    if (device_.hasUnifiedMemory()) {
      /* ''' + mark + ''': unified memory has no second pool, and a program that adds the two
       * budgets up must not get more than the Mac has */
      bool local = MemorySegmentGroup == DXGI_MEMORY_SEGMENT_GROUP_LOCAL;
      pVideoMemoryInfo->Budget = local ? SilverUnifiedMemoryCap(device_) : 0;
      pVideoMemoryInfo->CurrentUsage = local ? device_.currentAllocatedSize() : 0;
    } else {
      pVideoMemoryInfo->Budget = device_.recommendedMaxWorkingSetSize();
      pVideoMemoryInfo->CurrentUsage = device_.currentAllocatedSize();
    }
''', None),
]
# each edit: (the lines in the source, the new text, None to replace the lines or '' to go before them)
for old, new, keep in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: %s is not as this edit expects it (%s)' % (path, old.splitlines()[0].strip()))
for old, new, keep in edits:
    s = s.replace(old, new if keep is None else new + old)
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

# When Wine ends a thread from outside (the launcher's force quit runs wineserver -k, and
# TerminateThread/TerminateProcess do the same), the thread leaves through pthread_exit, and macOS
# then empties the thread's autorelease pools. DXMT's encode thread does its work inside such a
# pool, and Metal's command encoders come out of the command buffer autoreleased: one that was still
# open (between its creation and endEncoding) is freed right there, and Metal stops the whole
# process with "Command encoder released without endEncoding" (SIGTRAP, a macOS crash report, seen
# 3 times on the owner's Mac, x86_64 and arm64 alike, always at a force quit). This edit has
# winemetal keep its own reference to every encoder it hands out and drop it right after
# endEncoding, so in normal use nothing changes (the pool still frees the encoder), and an encoder
# that was still open when its thread is ended is left alone instead of freed (the process is going
# away anyway).
# Fixes other people made for DXMT, as patch files in runtime/patches/dxmt-$DXMT_VER (one folder per DXMT
# version they apply to, in name order, before this script's own DXMT edits). No folder: nothing to do.
# Patch files kept in runtime/patches/wine-cx26.3 (Endfield_FineWine ones that fit this tree as they
# are). They go in after the edits above; $src/.silver-wine-patches says which are in.
silver_wine_patches() { # <Wine source directory>
  local dir f n=0
  dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/patches/wine-cx26.3"
  [ -d "$dir" ] || { echo "no Wine patch files"; return 0; }
  for f in "$dir"/*.patch; do
    [ -f "$f" ] || continue
    if grep -qxF "$(basename "$f")" "$1/.silver-wine-patches" 2>/dev/null; then
      echo "already $(basename "$f")"
    else
      patch -d "$1" -p1 -s -f -N --dry-run < "$f" >/dev/null 2>&1 ||
        die "Wine patch $(basename "$f") does not fit $1 (nothing of it applied)"
      patch -d "$1" -p1 -s -f -N --no-backup-if-mismatch < "$f" || die "Wine patch $(basename "$f") failed in $1"
      basename "$f" >> "$1/.silver-wine-patches"
      n=$((n + 1))
    fi
  done
  echo "applied $n Wine patches from $(basename "$dir")"
}

silver_dxmt_patches() { # <DXMT source directory>
  local dir f n=0
  dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/patches/dxmt-${DXMT_VER:-v0.80}"
  [ -d "$dir" ] || { echo "no DXMT patches for ${DXMT_VER:-v0.80}"; return 0; }
  for f in "$dir"/*.patch; do
    [ -f "$f" ] || continue
    if grep -qxF "$(basename "$f")" "$1/.silver-dxmt-patches" 2>/dev/null; then   # a later patch can touch the same lines,
      echo "already $(basename "$f")"                                            # so a reverse dry run can't tell
    else
      patch -d "$1" -p1 -s -f -N --no-backup-if-mismatch < "$f" || die "DXMT patch $(basename "$f") does not apply to $1"
      basename "$f" >> "$1/.silver-dxmt-patches"
      n=$((n + 1))
    fi
  done
  echo "applied $n DXMT patches from $(basename "$dir")"
}

silver_dxmt_encoder_hold() { # <DXMT source directory>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1] + '/src/winemetal/unix/winemetal_unix.c'
mark = 'silver-dxmt-encoder-hold v1'
with open(path, encoding='utf-8') as f:
    s = f.read()
if mark in s:
    print('already ' + mark)
    sys.exit(0)
if 'silver' in s.lower():
    sys.exit('ERROR: winemetal_unix.c has parts of another silver edit: build DXMT from a new clone')
hold = '  SilverHoldEncoder(params->ret); /* ' + mark + ' */\n'
edits = [
    # the helper, in front of the first function that makes an encoder
    ('''static NTSTATUS
_MTLCommandBuffer_blitCommandEncoder(void *obj) {
''', '''/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ''' + mark + '''.
 * Every encoder handed out gets one more reference, dropped right after endEncoding. An encoder
 * that is still open when Wine ends its thread from outside (pthread_exit empties the thread's
 * autorelease pools) is then not freed, which Metal answers with "Command encoder released
 * without endEncoding" and a stop of the whole process. */
static inline void
SilverHoldEncoder(obj_handle_t encoder) {
  if (encoder)
    [(id)encoder retain];
}

''', 'before'),
    ('''  params->ret = (obj_handle_t)[(id<MTLCommandBuffer>)params->handle blitCommandEncoder];
''', hold, 'after'),
    ('''      computeCommandEncoderWithDispatchType:params->arg ? MTLDispatchTypeConcurrent : MTLDispatchTypeSerial];
''', hold, 'after'),
    ('''  params->ret = (obj_handle_t)[(id<MTLCommandBuffer>)params->handle renderCommandEncoderWithDescriptor:descriptor];
''', hold, 'after'),
    ('''  params->ret = (obj_handle_t)[cmdbuf blitCommandEncoderWithDescriptor:blit_desc];
''', hold, 'after'),
    ('''  [(id<MTLCommandEncoder>)params->handle endEncoding];
''', '''  [(id<MTLCommandEncoder>)params->handle release]; /* ''' + mark + ''' */
''', 'after'),
]
for old, new, how in edits:
    if s.count(old) != 1:
        sys.exit('ERROR: %s is not as this edit expects it (%s)' % (path, old.splitlines()[-1].strip()))
for old, new, how in edits:
    s = s.replace(old, old + new if how == 'after' else new + old)
# every place that makes an encoder must hold it, or endEncoding would drop a reference it never had
makers = s.count('CommandEncoder]') + s.count('EncoderWithDescriptor:') + s.count('EncoderWithDispatchType:')
holds = s.count(hold)
if makers != holds:
    sys.exit('ERROR: %s makes %d encoders but this edit holds %d' % (path, makers, holds))
with open(path, 'w', encoding='utf-8') as f:
    f.write(s)
print('applied ' + mark)
PY
}

silver_dxmt_exit() { # <DXMT source directory>
  python3 -I - "$1" <<'PY'
import os
import sys
src = sys.argv[1] + '/src/'
mark = 'silver-dxmt-exit v1'


def read(p):
    with open(src + p, encoding='utf-8') as f:
        return f.read()


if os.path.exists(src + 'util/silver_dll_entry.c'):
    if mark in read('util/silver_dll_entry.c'):
        print('already ' + mark)
        sys.exit(0)
    sys.exit('ERROR: another silver_dll_entry.c is there: build DXMT from a new clone')
out = {'util/silver_dll_entry.c': '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + """.
 * When the whole process ends, Windows has already ended every other thread, wherever it was, and
 * the DLLs are told with a non-null third argument. The C++ clean-up then has nothing to give back
 * and can wait for ever: libstdc++ keeps std::atomic's waiters in static condition variables, and
 * winpthreads' pthread_cond_destroy waits for a thread that was ended inside such a wait. The
 * process stayed behind without a window. So DllMain still runs, the C++ clean-up does not. */
#include <windows.h>

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved);
BOOL WINAPI DllMainCRTStartup(HINSTANCE instance, DWORD reason, LPVOID reserved);

BOOL WINAPI silver_dll_entry(HINSTANCE instance, DWORD reason, LPVOID reserved) {
  if (reason == DLL_PROCESS_DETACH && reserved)
    return DllMain(instance, reason, reserved);
  return DllMainCRTStartup(instance, reason, reserved);
}
"""}


def edit(p, pairs):
    s = out.get(p) or read(p)
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit('ERROR: %s is not as this edit expects it (%s)' % (p, old.strip().splitlines()[-1].strip()))
        s = s.replace(old, new)
    out[p] = s


# built with MinGW (GCC, x86 and x86_64) only: LLVM's C++ library waits another way, and ARM64EC
# has other names for entry points
edit('util/meson.build', [("util_lib = static_library(", """if dxmt_crossbuild
  util_src += files(['silver_dll_entry.c']) # """ + mark + """
endif

util_lib = static_library(""")])
for name, d in (('d3d11', 'd3d11'), ('dxgi', 'dxgi'), ('d3d10', 'd3d10'), ('nvngx', 'nvngx'), ('d3d12', 'd3d12')):
    p = d + '/meson.build'
    if not os.path.exists(src + p):
        continue
    line = name + '_link_depends = []\n'
    edit(p, [(line, line + """if dxmt_crossbuild and cpp.get_id() == 'gcc' # """ + mark + """
  """ + name + """_ld_args += ['-Wl,-e,' + (cpu_family == 'x86' ? '_silver_dll_entry@12' : 'silver_dll_entry')]
endif
""")])
# what the DLL logged is still written out, as the clean-up did (never waiting for the log's lock)
for p, old in (('d3d11/d3d11.cpp', "LPVOID reserved) {  \n  if (reason != DLL_PROCESS_ATTACH)\n    return TRUE;\n"),
               ('dxgi/dxgi.cpp', "LPVOID reserved) {\n  if (reason != DLL_PROCESS_ATTACH)\n    return TRUE;\n")):
    edit(p, [(old, old.split('\n')[0] + '\n  if (reason == DLL_PROCESS_DETACH && reserved)\n    dxmt::Logger::flushAtExit(); /* ' + mark + ' */\n'
              + old.split('\n', 1)[1])])
edit('util/log/log.hpp', [("  static void log(LogLevel level, const std::string &message);\n",
     "  static void log(LogLevel level, const std::string &message);\n\n  static void flushAtExit(); /* " + mark + " */\n")])
edit('util/log/log.cpp', [("void Logger::emitMsg(", """/* """ + mark + """: the process ends and a thread may have been ended inside emitMsg */
void Logger::flushAtExit() {
  if (!s_instance.m_mutex.try_lock())
    return;
  if (s_instance.m_fileStream)
    s_instance.m_fileStream.flush();
  s_instance.m_mutex.unlock();
}

void Logger::emitMsg(""")])
for p, s in out.items():
    with open(src + p, 'w', encoding='utf-8') as f:
        f.write(s)
print('applied ' + mark)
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

# An external Mac disk is mounted under /Volumes, which Wine shows as Z:\Volumes\<disk>. For a path on
# it, GetVolumePathNameW stops at the mount folder (Wine reports Unix mount points as
# IO_REPARSE_TAG_MOUNT_POINT), but GetVolumeInformationW takes only drive roots and fails with
# ERROR_DIR_NOT_ROOT. Qt's QStorageInfo calls the two in that order and leaves the free space at -1 when
# the second fails: the official installer then shows "Storage available: -1B" for any install folder
# on an external disk that has no drive letter (Mac 2026-12-15, a 300 GB APFS disk image with
# runtime/test/sp-volprobe.c; GetDiskFreeSpaceExW on the same folder works). Windows accepts a
# mounted folder there, so this edit lets GetVolumeInformationW open a folder that GetVolumePathNameW
# names as its own volume root. GetVolumePathNameW also returned the mount folder itself without the
# trailing backslash Windows always adds; it adds it now.
silver_volume_root() { # <dlls/kernelbase/volume.c>
  python3 -I - "$1" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-volume-root v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
fn = 'BOOL WINAPI DECLSPEC_HOTPATCH GetVolumeInformationW( LPCWSTR root, LPWSTR label, DWORD label_len,\n'
check = ('    if (i != nt_name.Length / sizeof(WCHAR) - 1)\n'
         '    {\n'
         '        /* check if root contains an explicit subdir */\n')
opn = '    InitializeObjectAttributes( &attr, &nt_name, OBJ_CASE_INSENSITIVE, 0, NULL );\n    nt_name.Length -= sizeof(WCHAR);  /* without trailing slash */\n'
tail = ('    else if (length >= (nt_name.Length / sizeof(WCHAR)) - 4)\n'
        '    {\n'
        '        lstrcpynW( volume_path, nt_name.Buffer + 4, length );\n'
        '        volume_path[0] = towupper(volume_path[0]);\n')
for name, t in (('GetVolumeInformationW', fn), ('its root check', check), ('its open', opn), ('GetVolumePathNameW copy', tail)):
    if s.count(t) != 1:
        sys.exit('ERROR: dlls/kernelbase/volume.c is not as expected (silver-volume-root): ' + name)
helper = ('/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': a folder where\n'
          ' * a Unix disk is mounted (Z:\\Volumes\\<disk>\\) is the volume root GetVolumePathNameW gives for the\n'
          ' * paths on that disk, so GetVolumeInformationW takes it as Windows takes a mounted folder. On success\n'
          ' * nt_name is the NT name of the folder with one trailing backslash. */\n'
          'static BOOL silver_mount_root( const WCHAR *root, UNICODE_STRING *nt_name )\n'
          '{\n'
          '    WCHAR vol[MAX_PATH], *dos;\n'
          '    size_t n = wcslen( root ), m;\n'
          '\n'
          '    if (!GetVolumePathNameW( root, vol, ARRAY_SIZE(vol) )) return FALSE;\n'
          '    m = wcslen( vol );\n'
          "    while (n && root[n - 1] == '\\\\') n--;\n"
          "    while (m && vol[m - 1] == '\\\\') m--;\n"
          '    if (n <= 3 || n != m || wcsnicmp( root, vol, n )) return FALSE;\n'
          '    if (!(dos = HeapAlloc( GetProcessHeap(), 0, (n + 2) * sizeof(WCHAR) ))) return FALSE;\n'
          '    memcpy( dos, vol, n * sizeof(WCHAR) );\n'
          "    dos[n] = '\\\\';\n"
          '    dos[n + 1] = 0;\n'
          '    RtlFreeUnicodeString( nt_name );\n'
          '    if (!RtlDosPathNameToNtPathName_U( dos, nt_name, NULL, NULL ))\n'
          '    {\n'
          '        nt_name->Buffer = NULL;\n'
          '        HeapFree( GetProcessHeap(), 0, dos );\n'
          '        return FALSE;\n'
          '    }\n'
          '    HeapFree( GetProcessHeap(), 0, dos );\n'
          '    return TRUE;\n'
          '}\n\n')
s = s.replace('/***********************************************************************\n *           GetVolumeInformationW', helper + '/***********************************************************************\n *           GetVolumeInformationW', 1) if s.count(' *           GetVolumeInformationW') == 1 else sys.exit('ERROR: volume.c: no GetVolumeInformationW header comment')
s = s.replace(check, '    if (i != nt_name.Length / sizeof(WCHAR) - 1 && silver_mount_root( root, &nt_name ))\n'
                     '        goto silver_mount_root_ok;  /* ' + mark + ' */\n' + check)
s = s.replace(opn, 'silver_mount_root_ok:\n' + opn)
s = s.replace(tail, tail +
              '        {   /* ' + mark + ": a volume root ends with a backslash, as on Windows */\n"
              '            size_t len = wcslen( volume_path );\n'
              "            if (len && volume_path[len - 1] != '\\\\' && len + 1 < length)\n"
              "            { volume_path[len] = '\\\\'; volume_path[len + 1] = 0; }\n"
              '        }\n')
open(path, 'w', encoding='utf-8').write(s)
print('applied ' + mark)
PY
}

# Silver Palace's sound (Wwise over one shared-mode WASAPI stream, float32 stereo 48 kHz) crackles
# while the frame rate drops (owner 2026-12-19, M5 Pro). winecoreaudio plays from a ring buffer that
# the game fills; when the game's audio thread is late, CoreAudio's render callback finds too little
# and pads with zeros: the jump from the last sample to 0 and back is the pop. In shared mode Wine
# gives a stream 3 periods (30 ms) unless the game asks for more; if the game waits for room for
# its own 1024-sample frame (21 ms), it has only a few ms of slack. This edit
#  - raises a shared-mode render stream's buffer to WINE_SILVER_AUDIO_MIN_MS (default 60, 0 = off),
#    so a late audio thread has more time before the buffer runs dry (up to ~30 ms more latency);
#  - fades float32 sound out over 2.7 ms when the buffer runs dry and back in when data comes again,
#    so a gap that still happens is a short dip instead of a click;
#  - allocates the stream's wrap-around buffer up front and asks the HAL for the latency without the
#    stream lock: before, GetBuffer could allocate memory (Wine's virtual memory lock, which other
#    threads hold for tens of ms while the game streams) while holding the lock the output callback
#    needs. macOS logged "skipping cycle due to overload" for the game 3-4 times a session, the
#    callback taking 32-118 ms of a 11 ms budget with ~0.4 ms of CPU, so it was waiting (v2);
#  - writes one line per stream (format, buffer, period) and, every 10 s with an event in it, lines
#    with the gaps, the silence filled, the lowest fill, the longest wait between the game's writes,
#    how often and how long the output callback waited for the stream lock and the output cycles
#    macOS skipped, and holes (64+ frames of zeros inside sound) and jumps in what the game wrote
#    (v3) ("silver-audio: ..." on stderr, so in the launcher's game log; WINE_SILVER_AUDIO_LOG=0 off).
silver_audio_cushion() { # <dlls/winecoreaudio.drv>
  python3 -I - "$1/coreaudio.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-audio-cushion v3'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
def once(name, old, new):
    global s
    if s.count(old) != 1:
        sys.exit('ERROR: dlls/winecoreaudio.drv/coreaudio.c is not as expected (silver-audio-cushion): ' + name)
    s = s.replace(old, new)

once('include',
     '#include <os/lock.h>\n',
     '#include <os/lock.h>\n'
     '#include <mach/mach_time.h>  /* ' + mark + ' */\n')

once('struct end',
     '    BYTE *local_buffer, *cap_buffer, *wrap_buffer, *resamp_buffer, *tmp_buffer;\n};\n',
     '    BYTE *local_buffer, *cap_buffer, *wrap_buffer, *resamp_buffer, *tmp_buffer;\n'
     '    /* ' + mark + ' */\n'
     '    BOOL silver_float, silver_dry, silver_log;\n'
     '    float silver_last[8];\n'
     '    UINT32 silver_gaps, silver_gap_frames, silver_min_held;\n'
     '    LONGLONG silver_last_write, silver_max_wait, silver_report_at;\n'
     '    UINT64 silver_lock_slow, silver_max_lock;  /* mach ticks */\n'
     '    UINT32 silver_slow_locks, silver_skips, silver_skip_frames;\n'
     '    Float64 silver_next_sample;\n'
     '    float silver_prev[8], silver_zlast;\n'
     '    UINT32 silver_zrun, silver_drops, silver_drop_max, silver_jumps;\n'
     '};\n')

once('zero_bits',
     'static ULONG_PTR zero_bits = 0;\n',
     'static ULONG_PTR zero_bits = 0;\n\n'
     '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': a bigger buffer\n'
     ' * for shared-mode playback, a short fade instead of a click when the buffer runs dry, and a line\n'
     ' * in the log about such gaps. */\n'
     '#define SILVER_RAMP 128  /* frames, 2.7 ms at 48 kHz */\n'
     '\n'
     'static int silver_env_int(const char *name, int def)\n'
     '{\n'
     '    const char *v = getenv(name);\n'
     "    return v && *v >= '0' && *v <= '9' ? atoi(v) : def;\n"
     '}\n'
     '\n'
     'static BOOL silver_is_float(const WAVEFORMATEX *fmt)\n'
     '{\n'
     '    const WAVEFORMATEXTENSIBLE *ext = (const WAVEFORMATEXTENSIBLE *)fmt;\n'
     '    if (fmt->wBitsPerSample != 32 || !fmt->nChannels || fmt->nChannels > 8) return FALSE;\n'
     '    return fmt->wFormatTag == WAVE_FORMAT_IEEE_FLOAT ||\n'
     '           (fmt->wFormatTag == WAVE_FORMAT_EXTENSIBLE && fmt->cbSize >= 22 &&\n'
     '            IsEqualGUID(&ext->SubFormat, &KSDATAFORMAT_SUBTYPE_IEEE_FLOAT));\n'
     '}\n'
     '\n'
     '/* In the render callback, after "got" of "n" frames came from the buffer and the rest is zeros:\n'
     ' * fade in what follows a gap, ramp from the last sample down to 0 where a gap starts. */\n'
     'static void silver_declick(struct coreaudio_stream *stream, float *buf, UINT32 got, UINT32 n)\n'
     '{\n'
     '    UINT32 ch = stream->fmt->nChannels, i, c, ramp;\n'
     '\n'
     '    if (got && stream->silver_dry)\n'
     '    {\n'
     '        ramp = min(got, SILVER_RAMP);\n'
     '        for (i = 0; i < ramp; i++)\n'
     '            for (c = 0; c < ch; c++) buf[i * ch + c] *= (float)(i + 1) / (ramp + 1);\n'
     '    }\n'
     '    if (got) memcpy(stream->silver_last, buf + (got - 1) * ch, ch * sizeof(float));\n'
     '    if (got == n)\n'
     '    {\n'
     '        stream->silver_dry = FALSE;\n'
     '        return;\n'
     '    }\n'
     '    if (!stream->silver_dry || got)\n'
     '    {\n'
     '        ramp = min(n - got, SILVER_RAMP);\n'
     '        for (i = 0; i < ramp; i++)\n'
     '            for (c = 0; c < ch; c++)\n'
     '                buf[(got + i) * ch + c] = stream->silver_last[c] * (float)(ramp - i - 1) / ramp;\n'
     '        if (stream->written_frames) stream->silver_gaps++;\n'
     '    }\n'
     '    if (stream->written_frames) stream->silver_gap_frames += n - got;\n'
     '    memset(stream->silver_last, 0, sizeof(stream->silver_last));\n'
     '    stream->silver_dry = TRUE;\n'
     '}\n'
     '\n'
     '/* On the game\'s audio thread, as it hands over "n" frames: count holes inside sound (64+ frames of\n'
     ' * exact zeros between samples louder than 0.01) and jumps of more than 0.5 between two samples. These\n'
     ' * are in what the game wrote, so Wine\'s output cannot be their cause. */\n'
     'static void silver_scan(struct coreaudio_stream *stream, const float *buf, UINT32 n)\n'
     '{\n'
     '    UINT32 ch = stream->fmt->nChannels, i, c;\n'
     '\n'
     '    for (i = 0; i < n; i++)\n'
     '    {\n'
     '        float peak = 0;\n'
     '        for (c = 0; c < ch; c++)\n'
     '        {\n'
     '            float v = buf[i * ch + c], d = v - stream->silver_prev[c];\n'
     '            if (d > 0.5f || d < -0.5f) stream->silver_jumps++;\n'
     '            stream->silver_prev[c] = v;\n'
     '            if (v < 0) v = -v;\n'
     '            if (v > peak) peak = v;\n'
     '        }\n'
     '        if (peak == 0) { stream->silver_zrun++; continue; }\n'
     '        if (stream->silver_zrun >= 64 && stream->silver_zlast > 0.01f && peak > 0.01f)\n'
     '        {\n'
     '            stream->silver_drops++;\n'
     '            if (stream->silver_zrun > stream->silver_drop_max) stream->silver_drop_max = stream->silver_zrun;\n'
     '        }\n'
     '        stream->silver_zrun = 0;\n'
     '        stream->silver_zlast = peak;\n'
     '    }\n'
     '}\n'
     '\n'
     '/* From the stream\'s timer thread (every period, not the real-time thread): every 10 s with a gap. */\n'
     'static void silver_report(struct coreaudio_stream *stream)\n'
     '{\n'
     '    LARGE_INTEGER now;\n'
     '    UINT32 gaps, gap_frames, min_held, rate, slow_locks, skips, skip_frames, drops, drop_max, jumps;\n'
     '    LONGLONG max_wait;\n'
     '    UINT64 max_lock;\n'
     '    mach_timebase_info_data_t tb;\n'
     '\n'
     '    if (!stream->silver_log || stream->flow != eRender) return;\n'
     '    NtQueryPerformanceCounter(&now, NULL);\n'
     '    if (now.QuadPart < stream->silver_report_at) return;\n'
     '    os_unfair_lock_lock(&stream->lock);\n'
     '    gaps = stream->silver_gaps; gap_frames = stream->silver_gap_frames;\n'
     '    min_held = stream->silver_min_held; max_wait = stream->silver_max_wait;\n'
     '    slow_locks = stream->silver_slow_locks; max_lock = stream->silver_max_lock;\n'
     '    skips = stream->silver_skips; skip_frames = stream->silver_skip_frames;\n'
     '    stream->silver_slow_locks = stream->silver_skips = stream->silver_skip_frames = 0;\n'
     '    stream->silver_max_lock = 0;\n'
     '    drops = stream->silver_drops; drop_max = stream->silver_drop_max; jumps = stream->silver_jumps;\n'
     '    stream->silver_drops = stream->silver_drop_max = stream->silver_jumps = 0;\n'
     '    stream->silver_gaps = stream->silver_gap_frames = 0;\n'
     '    stream->silver_min_held = ~0u; stream->silver_max_wait = 0;\n'
     '    stream->silver_report_at = now.QuadPart + 100000000;  /* 10 s in 100 ns units */\n'
     '    os_unfair_lock_unlock(&stream->lock);\n'
     '    if (!gaps && !slow_locks && !skips && !drops && !jumps) return;\n'
     '    rate = stream->fmt->nSamplesPerSec;\n'
     '    mach_timebase_info(&tb);\n'
     '    if (gaps) fprintf(stderr, "silver-audio: last 10 s: %u gaps, %.1f ms of silence filled in, lowest fill %.1f ms"\n'
     '            " of %.1f ms, longest wait between the game\'s writes %.1f ms\\n", gaps,\n'
     '            gap_frames * 1000.0 / rate, (min_held == ~0u ? 0 : min_held) * 1000.0 / rate,\n'
     '            stream->bufsize_frames * 1000.0 / rate, max_wait / 10000.0);\n'
     '    else fprintf(stderr, "silver-audio: last 10 s: no gaps\\n");\n'
     '    fprintf(stderr, "silver-audio: last 10 s: the output callback waited over 2 ms for the stream lock %u times"\n'
     '            " (longest %.1f ms); macOS skipped %u output cycles (%.1f ms)\\n", slow_locks,\n'
     '            max_lock * (double)tb.numer / tb.denom / 1e6, skips, skip_frames * 1000.0 / rate);\n'
     '    fprintf(stderr, "silver-audio: last 10 s: in the sound the game wrote, %u holes (longest %.1f ms), %u jumps\\n",\n'
     '            drops, drop_max * 1000.0 / rate, jumps);\n'
     '}\n')

once('render callback lock',
     '    struct coreaudio_stream *stream = user;\n'
     '    UINT32 to_copy_bytes, to_copy_frames, chunk_bytes, lcl_offs_bytes;\n\n'
     '    os_unfair_lock_lock(&stream->lock);\n',
     '    struct coreaudio_stream *stream = user;\n'
     '    UINT32 to_copy_bytes, to_copy_frames, chunk_bytes, lcl_offs_bytes;\n'
     '    UINT64 silver_t0 = mach_absolute_time();  /* ' + mark + ': how long the lock takes */\n\n'
     '    os_unfair_lock_lock(&stream->lock);\n'
     '    silver_t0 = mach_absolute_time() - silver_t0;\n'
     '    if(silver_t0 > stream->silver_max_lock) stream->silver_max_lock = silver_t0;\n'
     '    if(stream->silver_lock_slow && silver_t0 > stream->silver_lock_slow) stream->silver_slow_locks++;\n'
     '    if(ts && (ts->mFlags & kAudioTimeStampSampleTimeValid)){  /* output cycles macOS skipped */\n'
     '        if(stream->silver_next_sample > 0 && ts->mSampleTime > stream->silver_next_sample + 0.5){\n'
     '            stream->silver_skips++;\n'
     '            stream->silver_skip_frames += (UINT32)(ts->mSampleTime - stream->silver_next_sample);\n'
     '        }\n'
     '        stream->silver_next_sample = ts->mSampleTime + nframes;\n'
     '    }\n')

once('render callback end',
     '        silence_buffer(stream, ((BYTE *)data->mBuffers[0].mData) + to_copy_bytes, nframes - to_copy_frames);\n\n'
     '    os_unfair_lock_unlock(&stream->lock);\n',
     '        silence_buffer(stream, ((BYTE *)data->mBuffers[0].mData) + to_copy_bytes, nframes - to_copy_frames);\n\n'
     '    if(stream->playing && stream->silver_float)  /* ' + mark + ' */\n'
     '        silver_declick(stream, data->mBuffers[0].mData, to_copy_frames, nframes);\n\n'
     '    os_unfair_lock_unlock(&stream->lock);\n')

once('render callback fill',
     '        lcl_offs_bytes = stream->lcl_offs_frames * stream->fmt->nBlockAlign;\n'
     '        to_copy_frames = min(nframes, stream->held_frames);\n',
     '        if(stream->held_frames < stream->silver_min_held)  /* ' + mark + ' */\n'
     '            stream->silver_min_held = stream->held_frames;\n'
     '        lcl_offs_bytes = stream->lcl_offs_frames * stream->fmt->nBlockAlign;\n'
     '        to_copy_frames = min(nframes, stream->held_frames);\n')

once('buffer size',
     '    if(params->share == AUDCLNT_SHAREMODE_EXCLUSIVE)\n'
     '        stream->bufsize_frames -= stream->bufsize_frames % stream->period_frames;\n',
     '    if(params->share == AUDCLNT_SHAREMODE_EXCLUSIVE)\n'
     '        stream->bufsize_frames -= stream->bufsize_frames % stream->period_frames;\n'
     '    else if(stream->flow == eRender)  /* ' + mark + ' */\n'
     '    {\n'
     '        int ms = silver_env_int("WINE_SILVER_AUDIO_MIN_MS", 60);\n'
     '        UINT32 floor_frames = ms > 0 && ms <= 1000 ? muldiv(ms, stream->fmt->nSamplesPerSec, 1000) : 0;\n'
     '        UINT32 asked = stream->bufsize_frames;\n'
     '\n'
     '        if(stream->bufsize_frames < floor_frames) stream->bufsize_frames = floor_frames;\n'
     '        stream->silver_float = silver_is_float(stream->fmt);\n'
     '        stream->silver_log = silver_env_int("WINE_SILVER_AUDIO_LOG", 1) != 0;\n'
     '        stream->silver_min_held = ~0u;\n'
     '        {\n'
     '            mach_timebase_info_data_t tb;\n'
     '            mach_timebase_info(&tb);\n'
     '            stream->silver_lock_slow = (UINT64)2000000 * tb.denom / tb.numer;  /* 2 ms */\n'
     '        }\n'
     '        if(stream->silver_log)\n'
     '            fprintf(stderr, "silver-audio: playback stream %u Hz, %u ch, %u-bit%s, flags 0x%x, buffer %.1f ms"\n'
     '                    " (Wine gave %.1f ms), period %.1f ms\\n", (unsigned)stream->fmt->nSamplesPerSec,\n'
     '                    stream->fmt->nChannels, stream->fmt->wBitsPerSample, stream->silver_float ? " float" : "",\n'
     '                    (unsigned)stream->flags, stream->bufsize_frames * 1000.0 / stream->fmt->nSamplesPerSec,\n'
     '                    asked * 1000.0 / stream->fmt->nSamplesPerSec, stream->period / 10000.0);\n'
     '    }\n')

once('tmp buffer up front',
     '    silence_buffer(stream, stream->local_buffer, stream->bufsize_frames);\n',
     '    silence_buffer(stream, stream->local_buffer, stream->bufsize_frames);\n'
     '    if(stream->flow == eRender)  /* ' + mark + ': no allocation later, while the output callback waits */\n'
     '    {\n'
     '        size = stream->bufsize_frames * stream->fmt->nBlockAlign;\n'
     '        if(!NtAllocateVirtualMemory(GetCurrentProcess(), (void **)&stream->tmp_buffer, zero_bits,\n'
     '                                    &size, MEM_COMMIT, PAGE_READWRITE))\n'
     '            stream->tmp_buffer_frames = stream->bufsize_frames;\n'
     '    }\n')

once('latency without the lock',
     '    OSStatus sc;\n\n'
     '    os_unfair_lock_lock(&stream->lock);\n\n'
     '    addr.mScope = get_scope(stream->flow);\n'
     '    addr.mSelector = kAudioDevicePropertyLatency;\n',
     '    OSStatus sc;\n\n'
     '    /* ' + mark + ': no stream lock around the HAL queries (they only read fields that do not change),\n'
     '     * so the output callback never waits for coreaudiod */\n\n'
     '    addr.mScope = get_scope(stream->flow);\n'
     '    addr.mSelector = kAudioDevicePropertyLatency;\n')
once('latency unlock 1',
     '        WARN("Couldn\'t get _Latency property: %x\\n", (int)sc);\n'
     '        os_unfair_lock_unlock(&stream->lock);\n',
     '        WARN("Couldn\'t get _Latency property: %x\\n", (int)sc);\n')
once('latency unlock 2',
     '    if(FAILED(params->result)){\n'
     '        os_unfair_lock_unlock(&stream->lock);\n'
     '        return STATUS_SUCCESS;\n',
     '    if(FAILED(params->result)){\n'
     '        return STATUS_SUCCESS;\n')
once('latency unlock 3',
     '    *params->latency = muldiv(latency, 10000000, stream->fmt->nSamplesPerSec) + stream->period;\n\n'
     '    os_unfair_lock_unlock(&stream->lock);\n',
     '    *params->latency = muldiv(latency, 10000000, stream->fmt->nSamplesPerSec) + stream->period;\n\n')

once('scan what the game wrote',
     '        if(stream->getbuf_last < 0)\n'
     '            ca_wrap_buffer(stream->local_buffer,\n',
     '        if(stream->silver_float)  /* ' + mark + ' */\n'
     '            silver_scan(stream, (const float *)buffer, params->written_frames);\n\n'
     '        if(stream->getbuf_last < 0)\n'
     '            ca_wrap_buffer(stream->local_buffer,\n')

once('release render buffer',
     '        stream->held_frames += params->written_frames;\n'
     '        stream->written_frames += params->written_frames;\n'
     '        stream->getbuf_last = 0;\n',
     '        stream->held_frames += params->written_frames;\n'
     '        stream->written_frames += params->written_frames;\n'
     '        stream->getbuf_last = 0;\n'
     '        {   /* ' + mark + ': the longest wait between two writes */\n'
     '            LARGE_INTEGER now;\n'
     '            NtQueryPerformanceCounter(&now, NULL);\n'
     '            if(stream->silver_last_write && now.QuadPart - stream->silver_last_write > stream->silver_max_wait)\n'
     '                stream->silver_max_wait = now.QuadPart - stream->silver_last_write;\n'
     '            stream->silver_last_write = now.QuadPart;\n'
     '        }\n')

once('start',
     '        stream->playing = TRUE;\n'
     '        params->result = S_OK;\n',
     '        stream->playing = TRUE;\n'
     '        stream->silver_last_write = 0;  /* ' + mark + ': no wait across a stop */\n'
     '        params->result = S_OK;\n')

once('timer loop',
     '    while(!stream->please_quit){\n'
     '        NtSetEvent(stream->event, NULL);\n',
     '    while(!stream->please_quit){\n'
     '        silver_report(stream);  /* ' + mark + ' */\n'
     '        NtSetEvent(stream->event, NULL);\n')

open(path, 'w', encoding='utf-8').write(s)
print('applied ' + mark)
PY
}

# --- sound: ask the device in use -------------------------------------------------------------------
#
# The base's audio-follow-default patch lets the sound move along when the Mac's output device changes, but
# winecoreaudio still asked the device that the stream started on for its latency and set volumes there. Once
# that device is gone (headphones unplugged, AirPods back in the case) IAudioClient::GetStreamLatency failed on
# a stream that plays fine. Now the sound unit is asked which device it uses.
# Test: runtime/test/sp-audiofollow.c with ci-audiofollow.sh, on virtual devices.
silver_audio_device() { # <dlls/winecoreaudio.drv>
  python3 -I - "$1/coreaudio.c" <<'PY'
import sys
path = sys.argv[1]
s = open(path, encoding='utf-8').read()
mark = 'silver-audio-device v1'
if mark in s:
    print('already ' + mark)
    sys.exit(0)
def swap(name, old, new, times=1):
    global s
    if s.count(old) != times:
        sys.exit('ERROR: dlls/winecoreaudio.drv/coreaudio.c is not as expected (silver-audio-device): ' + name)
    s = s.replace(old, new)

swap('before the latency functions',
     'static HRESULT ca_get_max_stream_latency(',
     '/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': the device that the\n'
     ' * stream uses now; the one it was opened on may be gone */\n'
     'static AudioDeviceID silver_stream_device(const struct coreaudio_stream *stream)\n'
     '{\n'
     '    AudioDeviceID id = kAudioObjectUnknown;\n'
     '    UInt32 size = sizeof(id);\n'
     '\n'
     '    if(AudioUnitGetProperty(stream->unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,\n'
     '                            &id, &size) != noErr || id == kAudioObjectUnknown)\n'
     '        return stream->dev_id;\n'
     '    return id;\n'
     '}\n'
     '\n'
     'static HRESULT ca_get_max_stream_latency(')
swap('latency and volume', 'PropertyData(stream->dev_id, ', 'PropertyData(silver_stream_device(stream), ', 4)
swap('latency size', 'PropertyDataSize(stream->dev_id, ', 'PropertyDataSize(silver_stream_device(stream), ')
open(path, 'w', encoding='utf-8').write(s)
print('applied ' + mark)
PY
}

# A game that starts a helper process froze for 30-120 ms each time, and with it its sound: macOS
# logged "skipping cycle due to overload" for the game's audio output 3 times at start (EpicWebHelper's
# processes) and once ~178 s later, each 0.1-0.3 s before the new process showed up (Mac 2026-12-19,
# M5 Pro). ntdll starts a process with a double fork(), and fork() copies the address space map of the
# whole game (several GB under Rosetta), which holds up the game's other threads: a standalone x86_64
# test took ~10 ms per GB touched (17-21 ms at 2 GB) against ~0.1 ms for posix_spawn. This edit starts
# the new loader with posix_spawn instead, doing in the parent what the forked child did: the
# __CX_UNIX_ variables, WINEDEBUG, WINESERVERSOCKET, WINEPRELOADRESERVE, WINELOADERNOEXEC and
# WINEPRELOADERAPPNAME go into the child's environment (the parent's is not changed); setsid, the
# stdio descriptors, the working folder and SIGPIPE's default are spawn attributes and file actions;
# the Mac app bundle link is made as before. The double fork left the process to launchd; now a thread
# with every signal blocked waits for it. If posix_spawn fails, the old fork path runs.
# WINE_SILVER_SPAWN=0 turns it off.
silver_spawn() { # <dlls/ntdll/unix>
  python3 -I - "$1" <<'PY'
import sys
d = sys.argv[1]
mark = 'silver-spawn v1'
lpath, ppath = d + '/loader.c', d + '/process.c'
ls = open(lpath, encoding='utf-8').read()
ps = open(ppath, encoding='utf-8').read()
if mark in ls and mark in ps:
    print('already ' + mark)
    sys.exit(0)
if mark in ls or mark in ps:
    sys.exit('ERROR: ' + mark + ' is in only one of loader.c and process.c')

def need(s, name, text, n=1):  # n=0: at least once
    if (s.count(text) != n) if n else not s.count(text):
        sys.exit('ERROR: dlls/ntdll/unix is not as expected (silver-spawn): ' + name)

for name, text in (('posix_spawn include', '#include <spawn.h>\n'),
                   ('create_preloader_link', 'static char *create_preloader_link(const char *wineloader_path, const char *exe_name)\n'),
                   ('extract_exe_name', 'static char *extract_exe_name(const char *exe_path)\n'),
                   ('get_alternate_wineloader', 'char *get_alternate_wineloader( WORD machine )\n'),
                   ('app bundle condition', 'if (getenv("WINEDLLPATH") || !getenv("AZUR_NO_APP_BUNDLE"))'),
                   ('exec_wineloader reserve', 'if (pe_info->image_flags & IMAGE_FLAGS_ComPlusNativeReady) machine = native_machine;\n')):
    need(ls, name, text)

ls = ls.rstrip('\n') + '\n\n' + (
'/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': start the loader for a\n'
' * new process with posix_spawn, with the environment exec_wineloader and preloader_exec would set in a\n'
' * forked child. "changes" holds NAME=value entries to set and NAME entries to remove. argv[0] and\n'
' * argv[1] are free, as for exec_wineloader. Returns 0 or an errno value. */\n'
'static void silver_env_change( char **env, size_t *count, char *change )\n'
'{\n'
'    size_t i = 0, len = strcspn( change, "=" );\n'
'    BOOL set = change[len] == \'=\';\n'
'\n'
'    while (i < *count)\n'
'    {\n'
'        if (strncmp( env[i], change, len ) || env[i][len] != \'=\') { i++; continue; }\n'
'        if (set) { env[i] = change; return; }\n'
'        env[i] = env[--*count];\n'
'    }\n'
'    if (set) env[(*count)++] = change;\n'
'}\n'
'\n'
'int silver_spawn_wineloader( pid_t *pid, char **argv, char **changes, int socketfd,\n'
'                             const struct pe_image_info *pe_info, const char *image_path,\n'
'                             const posix_spawn_file_actions_t *fa, const posix_spawnattr_t *attr )\n'
'{\n'
'    static char noexec[] = "WINELOADERNOEXEC=1";\n'
'    WORD machine = pe_info->machine;\n'
'    ULONGLONG res_start = pe_info->base;\n'
'    ULONGLONG res_end = pe_info->base + pe_info->map_size;\n'
'    char preloader_reserve[64], socket_env[64], *app_name = NULL, *app_env = NULL, *loader, **env;\n'
'    size_t count = 0, extra = 4, i;\n'
'    int ret = ENOENT, pass;\n'
'\n'
'    if (pe_info->wine_fakedll) res_start = res_end = 0;\n'
'    if (pe_info->image_flags & IMAGE_FLAGS_ComPlusNativeReady) machine = native_machine;\n'
'    snprintf( socket_env, sizeof(socket_env), "WINESERVERSOCKET=%u", socketfd );\n'
'    snprintf( preloader_reserve, sizeof(preloader_reserve), "WINEPRELOADRESERVE=%x%08x-%x%08x",\n'
'              (UINT)(res_start >> 32), (UINT)res_start, (UINT)(res_end >> 32), (UINT)res_end );\n'
'#ifdef __APPLE__\n'
'    if (getenv("WINEDLLPATH") || !getenv("AZUR_NO_APP_BUNDLE"))  /* as preloader_exec */\n'
'        app_name = extract_exe_name( image_path );\n'
'    if (app_name && asprintf( &app_env, "WINEPRELOADERAPPNAME=%s", app_name ) < 0) app_env = NULL;\n'
'#endif\n'
'\n'
'    for (i = 0; changes && changes[i]; i++) extra++;\n'
'    while (environ[count]) count++;\n'
'    if (!(env = malloc( (count + extra + 1) * sizeof(*env) )))\n'
'    {\n'
'        free( app_name );\n'
'        free( app_env );\n'
'        return ENOMEM;\n'
'    }\n'
'    memcpy( env, environ, count * sizeof(*env) );\n'
'    for (i = 0; changes && changes[i]; i++) silver_env_change( env, &count, changes[i] );\n'
'    silver_env_change( env, &count, preloader_reserve );\n'
'    silver_env_change( env, &count, socket_env );\n'
'    silver_env_change( env, &count, noexec );\n'
'    if (app_env) silver_env_change( env, &count, app_env );\n'
'    env[count] = NULL;\n'
'\n'
'    for (pass = 0; pass < 2; pass++)  /* as loader_exec: the other architecture\'s loader first */\n'
'    {\n'
'        if (!(loader = pass ? strdup( wineloader ) : get_alternate_wineloader( machine ))) continue;\n'
'#ifdef __APPLE__\n'
'        if (app_name)\n'
'        {\n'
'            char *link = create_preloader_link( loader, app_name );\n'
'            if (link)\n'
'            {\n'
'                free( loader );\n'
'                loader = link;\n'
'            }\n'
'        }\n'
'#endif\n'
'        argv[1] = loader;\n'
'        ret = posix_spawn( pid, loader, fa, attr, argv + 1, env );\n'
'        argv[1] = NULL;\n'
'        free( loader );\n'
'        if (!ret) break;\n'
'    }\n'
'    free( env );\n'
'    free( app_env );\n'
'    free( app_name );\n'
'    return ret;\n'
'}\n')

inc = '#include <sys/wait.h>\n'
fn = 'static NTSTATUS spawn_process( const RTL_USER_PROCESS_PARAMETERS *params, int socketfd,\n'
fork = '        goto done;\n\n    if (!(pid = fork()))  /* child */\n'
for name, text in (('sys/wait.h include', inc), ('spawn_process', fn), ('the fork in spawn_process', fork),
                   ('build_argv', 'static char **build_argv( const UNICODE_STRING *cmdline, int reserved )\n'),
                   ('CW Hack 24717', 'static const WCHAR cx_unixW[] = {\'_\',\'_\',\'C\',\'X\',\'_\',\'U\',\'N\',\'I\',\'X\',\'_\',0};\n'),
                   ('setsid rule', '            if ((peb->ProcessParameters && params->ProcessGroupId != peb->ProcessParameters->ProcessGroupId) ||\n')):
    need(ps, name, text, 0 if name in ('CW Hack 24717', 'setsid rule') else 1)

ps = ps.replace(inc, inc + '#include <spawn.h>    /* ' + mark + ' */\n#include <pthread.h>\n', 1)
helper = (
'/* Silver Palace (runtime/build-wine.sh in silver-palace-launcher), ' + mark + ': the double fork() below\n'
' * copies the memory map of the whole process, which holds up the parent\'s other threads for tens of ms\n'
' * in a game (its sound skipped). posix_spawn does not; this does in the parent what the forked child\n'
' * does before exec_wineloader. Returns 0 when the process was started, else the fork path runs. */\n'
'extern int silver_spawn_wineloader( pid_t *pid, char **argv, char **changes, int socketfd,\n'
'                                    const struct pe_image_info *pe_info, const char *image_path,\n'
'                                    const posix_spawn_file_actions_t *fa, const posix_spawnattr_t *attr );\n'
'\n'
'static void *silver_reap( void *arg )\n'
'{\n'
'    pid_t pid = (pid_t)(intptr_t)arg, ret;\n'
'\n'
'    do ret = waitpid( pid, NULL, 0 ); while (ret < 0 && errno == EINTR);\n'
'    return NULL;\n'
'}\n'
'\n'
'static int silver_spawn( const RTL_USER_PROCESS_PARAMETERS *params, int socketfd, int unixdir,\n'
'                         char *winedebug, const struct pe_image_info *pe_info, int stdin_fd, int stdout_fd )\n'
'{\n'
'    static const WCHAR cx_unixW[] = {\'_\',\'_\',\'C\',\'X\',\'_\',\'U\',\'N\',\'I\',\'X\',\'_\',0};\n'
'    const char *off = getenv( "WINE_SILVER_SPAWN" );\n'
'    posix_spawn_file_actions_t fa;\n'
'    posix_spawnattr_t attr;\n'
'    pthread_attr_t tattr;\n'
'    pthread_t thread;\n'
'    sigset_t sigs, old;\n'
'    char **argv, **changes, *image;\n'
'    const WCHAR *ptr;\n'
'    size_t n = 0, first;\n'
'    int ret, len, in = stdin_fd, out = stdout_fd;\n'
'    short flags = POSIX_SPAWN_SETSIGDEF;\n'
'    pid_t pid;\n'
'\n'
'    if (off && *off == \'0\') return -1;\n'
'    for (ptr = params->Environment; *ptr; ptr += wcslen( ptr ) + 1) n++;\n'
'    if (!(changes = calloc( n + 2, sizeof(*changes) ))) return -1;\n'
'    if (!(argv = build_argv( &params->CommandLine, 2 )))  /* (build_argv keeps its UTF-8 copy) */\n'
'    {\n'
'        free( changes );\n'
'        return -1;\n'
'    }\n'
'    len = params->ImagePathName.Length / sizeof(WCHAR);  /* CW HACK 22144: the real image name */\n'
'    if ((image = malloc( len * 3 + 1 )))\n'
'    {\n'
'        len = ntdll_wcstoumbs( params->ImagePathName.Buffer, len, image, len * 3, FALSE );\n'
'        image[len] = 0;\n'
'    }\n'
'\n'
'    n = 0;\n'
'    if (winedebug) changes[n++] = winedebug;\n'
'    first = n;\n'
'    for (ptr = params->Environment; *ptr; ptr += wcslen( ptr ) + 1)  /* CW Hack 24717 */\n'
'    {\n'
'        const WCHAR *name = ptr + ARRAY_SIZE( cx_unixW ) - 1;\n'
'        DWORD wlen, mb_len;\n'
'        char *mb, *eq;\n'
'\n'
'        if (wcsncmp( ptr, cx_unixW, ARRAY_SIZE( cx_unixW ) - 1 ) || ptr[ARRAY_SIZE( cx_unixW )] == \'\\0\' ||\n'
'            ptr[ARRAY_SIZE( cx_unixW )] == \'=\') continue;\n'
'        wlen = wcslen( name );\n'
'        mb_len = wlen * 3 + 1;\n'
'        if (!(mb = malloc( mb_len ))) continue;\n'
'        ntdll_wcstoumbs( name, wlen + 1, mb, mb_len, FALSE );\n'
'        if ((eq = strchr( mb, \'=\' )) && !eq[1]) *eq = 0;  /* empty value: remove it */\n'
'        changes[n++] = mb;\n'
'    }\n'
'\n'
'    posix_spawn_file_actions_init( &fa );\n'
'    posix_spawnattr_init( &attr );\n'
'    if ((peb->ProcessParameters && params->ProcessGroupId != peb->ProcessParameters->ProcessGroupId) ||\n'
'        params->ConsoleHandle == CONSOLE_HANDLE_ALLOC ||\n'
'        params->ConsoleHandle == CONSOLE_HANDLE_ALLOC_NO_WINDOW ||\n'
'        params->ConsoleHandle == NULL)\n'
'    {\n'
'        flags |= POSIX_SPAWN_SETSID;\n'
'        in = out = -1;\n'
'    }\n'
'    /* as set_stdio_fd, then the child closes its extra copies */\n'
'    if (in == -1) posix_spawn_file_actions_addopen( &fa, 0, "/dev/null", O_RDWR, 0 );\n'
'    else if (in != 0) posix_spawn_file_actions_adddup2( &fa, in, 0 );\n'
'    if (out == -1) posix_spawn_file_actions_addopen( &fa, 1, "/dev/null", O_RDWR, 0 );\n'
'    else if (out != 1) posix_spawn_file_actions_adddup2( &fa, out, 1 );\n'
'    if (stdin_fd > 1) posix_spawn_file_actions_addclose( &fa, stdin_fd );\n'
'    if (stdout_fd > 1 && stdout_fd != stdin_fd) posix_spawn_file_actions_addclose( &fa, stdout_fd );\n'
'    if (unixdir != -1)\n'
'    {\n'
'#pragma clang diagnostic push\n'
'#pragma clang diagnostic ignored "-Wdeprecated-declarations"\n'
'        posix_spawn_file_actions_addfchdir_np( &fa, unixdir );  /* macOS 10.15+ */\n'
'#pragma clang diagnostic pop\n'
'        posix_spawn_file_actions_addclose( &fa, unixdir );\n'
'    }\n'
'    sigemptyset( &sigs );\n'
'    sigaddset( &sigs, SIGPIPE );\n'
'    posix_spawnattr_setsigdefault( &attr, &sigs );\n'
'    posix_spawnattr_setflags( &attr, flags );\n'
'\n'
'    ret = silver_spawn_wineloader( &pid, argv, changes, socketfd, pe_info, image ? image : argv[2], &fa, &attr );\n'
'    if (!ret)\n'
'    {\n'
'        /* the double fork left the process to launchd: a thread that gets no signals waits for it */\n'
'        sigfillset( &sigs );\n'
'        pthread_sigmask( SIG_BLOCK, &sigs, &old );\n'
'        pthread_attr_init( &tattr );\n'
'        pthread_attr_setdetachstate( &tattr, PTHREAD_CREATE_DETACHED );\n'
'        if (pthread_create( &thread, &tattr, silver_reap, (void *)(intptr_t)pid ))\n'
'            ERR( "no thread to wait for process %d\\n", (int)pid );\n'
'        pthread_attr_destroy( &tattr );\n'
'        pthread_sigmask( SIG_SETMASK, &old, NULL );\n'
'    }\n'
'    else ERR( "posix_spawn failed (%d), using fork\\n", ret );\n'
'\n'
'    posix_spawn_file_actions_destroy( &fa );\n'
'    posix_spawnattr_destroy( &attr );\n'
'    while (n > first) free( changes[--n] );\n'
'    free( changes );\n'
'    free( image );\n'
'    free( argv );\n'
'    return ret;\n'
'}\n\n')
ps = ps.replace(fn, helper + fn, 1)
ps = ps.replace(fork, '        goto done;\n\n'
                '    if (!silver_spawn( params, socketfd, unixdir, winedebug, pe_info, stdin_fd, stdout_fd ))\n'
                '        goto done;  /* ' + mark + ' */\n\n'
                '    if (!(pid = fork()))  /* child */\n', 1)
open(lpath, 'w', encoding='utf-8').write(ls)
open(ppath, 'w', encoding='utf-8').write(ps)
print('applied ' + mark)
PY
}

# The name the base's package step gives the archive (and the folder the launcher installs it in).
package_name() {
  local cx="${CX_VER:-26.3.0}" dx="${DXMT_VER:-v0.80}"
  echo "silver-wine-cx$cx-dxmt${dx#v}-$SILVER_REV"
}

# wine/.silver-wine: what the launcher reads to know what this runtime has.
write_marker() {
  local dist="$WORK/dist/wine"
  [ -x "$dist/bin/wine" ] || die "run build and bundle first"
  printf '%s\n' "name=$(package_name)" "rev=$SILVER_REV" "ace=builtin" \
    "tpshell=optin" "azur=$AZUR_REV" "endfield=$ENDFIELD_REV" > "$dist/.silver-wine"
}

# wine/share/licenses/: the license texts of what the package is built from, as each project ships
# them. The Endfield_FineWine patches are under the GPL 3.0, so the package as a whole is
# distributed under it (SOURCES.txt says so); its parts keep their own licenses.
write_licenses() {
  local to="$WORK/dist/wine/share/licenses" llvm="$WORK/llvm-project/llvm" part dir f n
  rm -rf "$to"
  if [ ! -f "$llvm/LICENSE.TXT" ]; then   # the checkout is only there if this work folder built LLVM itself
    llvm="$WORK/llvm-license"; mkdir -p "$llvm"
    curl -fsSL --retry 5 --retry-all-errors -o "$llvm/LICENSE.TXT" \
      https://raw.githubusercontent.com/llvm/llvm-project/llvmorg-15.0.7/llvm/LICENSE.TXT
    [ "$(sha_of "$llvm/LICENSE.TXT")" = 8d85c1057d742e597985c7d4e6320b015a9139385cff4cbae06ffc0ebe89afee ] ||
      die "LLVM's LICENSE.TXT is not the pinned file"
  fi
  while IFS='|' read -r part dir; do
    [ -n "$part" ] || continue
    mkdir -p "$to/$part"
    n=0
    for f in "$dir"/COPYING* "$dir"/LICENSE* "$dir"/docs/FTL.TXT "$dir"/docs/GPLv2.TXT; do
      [ -f "$f" ] || continue
      cp "$f" "$to/$part/"
      n=$((n + 1))
    done
    [ "$n" -gt 0 ] || die "no license text of $part in $dir"
  done <<EOF
wine|$WORK/wine-src
endfield-finewine|$PATCHES
dxmt|$WORK/dxmt-src
llvm|$llvm
gmp|$WORK/libsrc/gmp
nettle|$WORK/libsrc/nettle
gnutls|$WORK/libsrc/gnutls
freetype|$WORK/libsrc/freetype
sdl2|$WORK/libsrc/sdl2
azur-promilia-launcher|$BASE
silver-palace-launcher|$HERE/..
EOF
  chmod -R u+rwX,go+rX "$to"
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
# SDL reads controllers in winedevice, a process that never has the focus: let it take their input
# even though it is in the background (otherwise macOS's GameController framework may hold it back).
SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1
ENV
}

# Silver Wine lite (step package-lite): the standard package without what only a developer needs.
#   - The Windows modules lose their debug information and symbol tables: 1.1 GB of the 1.6 GB.
#     Only a debugger reads them. sp3: 295 MB to download and 1.6 GB installed, lite 57 MB and 0.4 GB.
#     A crash can still be traced: the code and its addresses are the standard package's, so
#     runtime/symbolize-wine.sh names the function and source line of an address from that package.
#   - No headers, import libraries, build tools or man pages.
#   - One more default: a hidden game window draws 30 frames a second, not 60.
# Every module a program can load stays, the 32-bit ones too: the game and the official launcher are
# 64-bit, but the VC_redist setup programs the official launcher ships are 32-bit.
# Lite is made from the standard archive in $WORK/out (the one that is released), not from $WORK/dist
# and not with the base script: wine/.silver-wine, the defaults and SOURCES.txt stay that archive's,
# with lite's lines added (name=...-lite, flavor=lite, standard_sha256=<that archive's checksum>).
# A package without a flavor line is the standard one.
# Run after package of the same revision.
cmd_package_lite() {
  local lite="$WORK/lite" out="$WORK/out" pkg std name sha d f
  pkg="$(package_name)"
  std="$pkg.tar.xz"
  name="$pkg-lite.tar.xz"
  rm -f "$out/$name" "$out/$name.sha256"   # an archive of an earlier run must not stay if this one stops
  [ -f "$out/$std" ] && [ -f "$out/$std.sha256" ] || die "$std and its .sha256 are not in $out: run package first"
  sha="$(sha_of "$out/$std")"
  [ "$sha" = "$(cut -d' ' -f1 "$out/$std.sha256")" ] || die "$std does not match its .sha256"
  say "Silver Wine lite: unpacking $std"
  rm -rf "$lite"; mkdir -p "$lite"
  tar -xJf "$out/$std" -C "$lite"
  d="$lite/wine"
  grep -qx "name=$pkg" "$d/.silver-wine" || die "wine/.silver-wine in $std does not say name=$pkg"
  rm -rf "$d/include" "$d/share/man"
  find "$d/lib/wine" -name '*.a' -delete
  find "$d/bin" -mindepth 1 ! -name wine ! -name wineserver -delete
  say "Stripping the Windows modules"
  for f in "$d"/lib/wine/*-windows; do silver_strip_pe "$f"; done
  { sed -e 's/^name=.*/&-lite/' "$d/.silver-wine"
    printf '%s\n' "flavor=lite" "standard_sha256=$sha"; } > "$lite/marker"
  mv -f "$lite/marker" "$d/.silver-wine"
  cat >> "$d/share/wine/azur-engine.env" <<'ENV'
# Silver Wine lite, for slower Macs: a game window that cannot be seen (covered, minimized, on another
# Space, screen locked) draws at most 30 frames a second instead of 60. Covered at the title screen
# on an M5 Pro the game then used 1.1-1.2 CPU cores instead of 1.5-1.8.
WINE_SILVER_HIDDEN_FPS=30
ENV
  cat >> "$d/SOURCES.txt" <<EOF

Silver Wine $SILVER_REV lite: the package described above ($std,
sha256 $sha) cut down by runtime/build-wine.sh package-lite.
The Windows modules are without debug information and symbols (that package has them: same code, same
addresses), there are no headers, import libraries or build tools, and a hidden game window draws 30 frames
a second by default (share/wine/azur-engine.env).
EOF
  say "Packing $name"
  # As the base packs (no owner names, no macOS metadata), but at xz level 9 instead of 6: 16% smaller.
  # TAR_WRITER_OPTIONS is for macOS tar, XZ_OPT for GNU tar.
  (cd "$lite" && COPYFILE_DISABLE=1 TAR_WRITER_OPTIONS=xz:compression-level=9 XZ_OPT=-9 \
    tar --numeric-owner --no-xattrs -cJf "$out/$name" wine)
  (cd "$out" && shasum -a 256 "$name" > "$name.sha256")
  rm -rf "$lite"
  ls -l "$out/$name"; cat "$out/$name.sha256"
}

# Takes the debug information and the symbol table out of every Windows module in a folder. Wine's
# modules have them at the end of the file, after everything a program loads: the file is cut there
# and the header says so (section count, symbol table, image size, checksum). A section name longer
# than 8 characters (.eh_frame) is kept in a string table of its own, as strip does. Nothing else
# changes, and that is checked again from the written file: the sections that are left have the
# same name, address, size, flags and bytes, the data directories (exports, imports, resources,
# relocations) are the same, and the "Wine builtin DLL" mark is still there. The link time stays as
# well, so a module still names the build it came from.
# mingw's strip makes the same cut, but what else it changes depends on its version: binutils 2.42
# also makes .idata writable, without -p the link time becomes now, and the modules with nothing to
# cut are written again in another layout. This needs python3 only and gives the same file anywhere.
silver_strip_pe() { # <folder>
  python3 -I - "$1" <<'PY'
import hashlib
import os
import struct
import sys
from collections import namedtuple
folder = sys.argv[1]
Sec = namedtuple('Sec', 'name vsize va rsize rptr flags long_name')

class NotPE(Exception):
    pass

def parse(d):  # header offsets and the section table of a PE image
    if d[:2] != b'MZ' or len(d) < 0x40:
        raise NotPE
    pe = struct.unpack_from('<I', d, 0x3c)[0]
    if d[pe:pe + 4] != b'PE\0\0':
        raise NotPE
    nsec, symptr, nsym, optsz, chars = struct.unpack_from('<H4xIIHH', d, pe + 6)
    opt = pe + 24
    magic = struct.unpack_from('<H', d, opt)[0]
    if magic not in (0x10b, 0x20b):
        raise NotPE
    dirs = opt + (112 if magic == 0x20b else 96)
    ndir = struct.unpack_from('<I', d, dirs - 4)[0]
    strtab = d[symptr + 18 * nsym:] if symptr else b''
    table = opt + optsz
    secs = []
    for i in range(nsec):
        name, vsize, va, rsize, rptr, flags = struct.unpack_from('<8sIIII12xI', d, table + 40 * i)
        name = name.rstrip(b'\0')
        long_name = name[:1] == b'/' and name[1:].isdigit()
        if long_name:  # the name is in the string table that follows the symbols
            off = int(name[1:])
            name = strtab[off:strtab.index(b'\0', off)]
        secs.append(Sec(name, vsize, va, rsize, rptr, flags, long_name))
    return pe, opt, table, symptr, nsym, chars, d[dirs:dirs + 8 * ndir], secs

def loaded(d):  # what must not change
    *_, dirs, secs = parse(d)
    return (d[0x40:0x50] == b'Wine builtin DLL', dirs,
            [(s.name, s.vsize, s.va, s.rsize, s.flags, hashlib.sha256(d[s.rptr:s.rptr + s.rsize]).digest())
             for s in secs if not s.name.startswith(b'.debug')])

def checksum(d, at):  # the PE checksum: 16-bit words added up with the carries, plus the length
    words = memoryview(d[:at] + bytes(4) + d[at + 4:] + bytes(len(d) % 2)).cast('H')
    total = sum(words)
    while total >> 16:
        total = (total & 0xffff) + (total >> 16)
    return total + len(d)

def strip(path, data):
    pe, opt, table, symptr, nsym, chars, dirs, secs = parse(data)
    keep = [s for s in secs if not s.name.startswith(b'.debug')]
    if secs[:len(keep)] != keep:
        sys.exit('ERROR: %s: a section that is loaded comes after the debug information' % path)
    if not symptr:
        if len(keep) != len(secs):
            sys.exit('ERROR: %s: debug information without a symbol table' % path)
        return
    d = bytearray(data)
    end = max([struct.unpack_from('<I', d, opt + 60)[0]] + [s.rptr + s.rsize for s in keep])  # headers, then raw data
    if symptr < end or any(s.rsize and s.rptr < end for s in secs[len(keep):]):
        sys.exit('ERROR: %s: debug information or symbols lie before the end of what is loaded' % path)
    strings = symptr + 18 * nsym  # after the symbols: the string table, with its own length in front
    if strings + struct.unpack_from('<I', d, strings)[0] != len(d):
        sys.exit('ERROR: %s: the file goes on after the debug information and symbols' % path)
    align = struct.unpack_from('<I', d, opt + 32)[0]
    image = (keep[-1].va + keep[-1].vsize + align - 1) // align * align
    for i, (rva, size) in enumerate(struct.iter_unpack('<II', dirs)):
        if (rva or size) and (i in (4, 6) or rva + size > image):  # certificates and debug data: file offsets
            sys.exit('ERROR: %s: data directory %d points past what is loaded' % (path, i))
    del d[end:]
    d[table + 40 * len(keep):table + 40 * len(secs)] = bytes(40 * (len(secs) - len(keep)))
    names = b''
    for i, sec in enumerate(keep):
        if sec.long_name:  # the long name moves to the new string table
            struct.pack_into('<8s', d, table + 40 * i, b'/%d' % (4 + len(names)))
            names += sec.name + b'\0'
    symptr = len(d) if names else 0
    if names:
        d += struct.pack('<I', 4 + len(names)) + names
    struct.pack_into('<H', d, pe + 6, len(keep))
    struct.pack_into('<II', d, pe + 12, symptr, 0)       # no symbols, only the string table if there is one
    struct.pack_into('<H', d, pe + 22, chars | 0x0208)   # local symbols and debug information stripped
    struct.pack_into('<I', d, opt + 56, image)           # SizeOfImage
    struct.pack_into('<I', d, opt + 64, checksum(d, opt + 64))
    with open(path, 'wb') as f:
        f.write(d)

n = before = after = 0
for name in sorted(os.listdir(folder)):
    path = os.path.join(folder, name)
    if os.path.islink(path) or not os.path.isfile(path):
        continue
    with open(path, 'rb') as f:
        data = f.read()
    try:
        was = loaded(data)
        times = os.stat(path)
        strip(path, data)
    except NotPE:
        continue
    except (struct.error, ValueError) as e:
        sys.exit('ERROR: %s: a damaged PE image (%s)' % (path, e))
    with open(path, 'rb') as f:
        now = f.read()
    if loaded(now) != was:
        sys.exit('ERROR: %s: stripping changed more than the debug information' % path)
    os.utime(path, ns=(times.st_atime_ns, times.st_mtime_ns))
    n += 1
    before += len(data)
    after += len(now)
print('%s: %d modules, %.0f MB -> %.0f MB, everything that is loaded unchanged' % (folder, n, before / 1e6, after / 1e6))
PY
}

# Every library a packaged file loads is macOS's own or in the package. The base's bundle step copies only
# what sits in this work folder's x86/lib, so in a copied work folder, whose libraries still name the old
# folder, it left out what GnuTLS needs and the package looked fine (sp17-beta4, found by its file count).
check_libs() { # [package folder]
  # no case and no single quote in a comment inside this $( ): /bin/bash 3.2 can't read either
  local dist="${1:-$WORK/dist/wine}" bad
  bad="$(find "$dist/bin" "$dist/lib" -type f \( -name '*.dylib' -o -name '*.so' -o -name wine -o -name wineserver \) \
      -exec otool -L {} + |
    awk '/^[^\t]/ { file = $0; sub(/( \(architecture [^)]*\))?:$/, "", file); dir = file; sub(/\/[^\/]*$/, "", dir); next }
         { lib = $0; sub(/^\t/, "", lib); sub(/ \(compatibility version .*$/, "", lib) }
         lib ~ "^(/System/|/usr/lib/)" { next }
         { own = file; name = lib; sub(/.*\//, "", own); sub(/.*\//, "", name) }
         own == name { next }   # its own name
         { at = lib; sub(/^@loader_path/, dir, at); print at "\t" file "\t" lib }' |
    while IFS=$'\t' read -r at file lib; do
      if [ "${lib#@loader_path/}" != "$lib" ]; then
        [ -e "$at" ] || echo "$file: $lib is missing"
      elif [ "${lib#@rpath/}" != "$lib" ]; then
        [ -e "${file%/*}/${lib#@rpath/}" ] || [ -e "$dist/lib/${lib#@rpath/}" ] || echo "$file: $lib is missing"
      else
        echo "$file: $lib is outside the package"
      fi
    done)"
  [ -z "$bad" ] || die "libraries that a player's Mac does not have:
$bad"
}

base() { # run a step of the base script with this build's names
  SILVER_ENGINE_ENV="$WORK/silver-engine.env" \
  SILVER_AZUR_REV="$AZUR_REV" SILVER_ENDFIELD_REV="$ENDFIELD_REV" \
  SILVER_PATCH_LIST="$(silver_patch_list | sed "s|^$PATCHES/x64/|       |"
    sed -e '/^$/d' -e 's/^[^|]*|/       /' <<< "$SILVER_EDITS$SILVER_DXMT_EDITS")" \
  SILVER_SELF="$HERE/$(basename "$0")" WORK="$WORK" \
  PATCH_REV="$SILVER_REV" VARIANT="" "$BASE_SH" "$@"
}

step() {
  case "$1" in
    prepare) cmd_prepare ;;
    fetch) cmd_prepare; base fetch; cmd_silver_patches ;;
    patch) cmd_prepare; cmd_silver_patches ;;
    package) cmd_prepare; check_libs; write_marker; write_engine_env; write_licenses; base package ;;
    package-lite) cmd_package_lite ;;
    dxmt-edits) # <DXMT source directory>: this script's DXMT edits (the base's dxmt step calls it)
      [ -d "${2:-}" ] || die "usage: dxmt-edits <DXMT source directory>"
      while IFS= read -r line; do
        [ -n "$line" ] || continue
        "${line%%|*}" "$2"
      done <<< "$SILVER_DXMT_EDITS" ;;
    deps|configure|build|dxmt|bundle) cmd_prepare; base "$1" ;;
    *) sed -n '2,/^set -euo/p' "$0" | sed '$d'; exit 1 ;;
  esac
}

case "${1:-}" in
  all) for s in prepare deps fetch configure build dxmt bundle package; do step "$s"; done ;;
  *) step "${1:-}" "${2:-}" ;;
esac
