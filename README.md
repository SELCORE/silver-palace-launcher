# silver palace launcher for mac (unofficial, experimental)

**English** · [한국어](docs/README.ko.md) · [日本語](docs/README.ja.md) · [简体中文](docs/README.zh-Hans.md) · [繁體中文](docs/README.zh-Hant.md) · [ไทย](docs/README.th.md) · [Français](docs/README.fr.md) · [Deutsch](docs/README.de.md) · [Español](docs/README.es.md) · [Русский](docs/README.ru.md) · [Português (Brasil)](docs/README.pt-BR.md) · [Bahasa Indonesia](docs/README.id.md)

👉 **[Start here](docs/START.en.md)** · [Install in 4 steps](docs/START.en.md) · [Game won't start?](docs/START.en.md#game-wont-start) · [FAQ](docs/FAQ.en.md)

questions / problems -> [discord](https://discord.gg/y9mxJv2ctT)

runs the pc version of silver palace on apple silicon macs, with wine + D3DMetal (apple's GPTK).
not affiliated with elementa games, epic games, apple or codeweavers. if something happens to your game account that's on you.

## requirements

- **chip:** apple silicon (M1 or newer). intel macs won't work
- **macOS:** 27 if you can. 26.6+ is known to open the game. on 26.2 the game never shows a window and its memory just keeps growing ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)), and the same mac works after updating to 27. 26.3-26.5 nobody has tried yet. the launcher itself opens on 14 sonoma+ and below 27 it suggests updating once before you hit play
- **rosetta 2:** needed (`softwareupdate --install-rosetta --agree-to-license`)
- **disk:** 115 GB free for the game (official pc requirement, ~124 GB the way macOS counts it) + about 1 GB for wine. the launcher checks this before it downloads the game

### expected mac specs (guesses)

these are guesses, not tested limits. they're based on the reports in the [mac compatibility](#mac-compatibility-reports-so-far) table below, and field/combat numbers only show up there when players send them. it's a windows game running through wine and rosetta 2, so you need more mac than the official windows specs (min GTX 1060 + 12 GB ram, recommended RTX 3060 + 16 GB) would make you think.

minimum (guess):
- M1 Pro, M2 Pro, M3 or M4
- 16 GB memory. 8 GB is too little to really play, one 8 GB M2 got about 1-10 fps
- macOS 26.6
- 115 GB for the game + ~1 GB for wine
- low-spec silver wine (~56 MB download, ~1 GB less on disk. not faster though)
- low quality, upscaler on, 30 fps cap

recommended (guess):
- M3 Max, M4 Pro, M5 Pro or newer
- 24 GB+
- macOS 27+
- same disk space, plus room for patches
- standard silver wine
- high quality, DLSS (MetalFX), 60 fps

what i actually tested: M5 Pro (16-core gpu), macOS 27, both silver wine types. title screen at 3600x2338 on high: 60 fps at 60 Hz (gpu ~12 ms a frame), 107-120 fps at 120 Hz with DLSS (MetalFX). the game used about 2.2-2.8 GB memory and 1.5-2.5 cpu cores at 60 fps

### mac compatibility (reports so far)

what people (and me) saw on their own macs. one report per row. if your mac isn't here it might still work

| Mac | Chip | Memory | macOS | Graphics | Result | Notes | Source |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ plays | played 12/14, measured with metal hud (didn't note scenes, frames capped at 60): 50-58 fps avg, worst second 10-36 fps in the longer sessions. metal hud's process memory peaked around 16 GB | me |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ plays | same mac as the 26.2 row, after updating macOS. in-game web pages (user center) closed the game on DX11 until v0.3.32 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ plays | 4k display at 1x: 3840x2160 with metalfx since v0.3.21 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ plays, with a problem | game window opens on both. sign-in only worked after switching the default browser from safari to chrome | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ plays, with a problem | 4k very high + DLSS quality: gpu hang in a dialogue scene after ~15 min. fine with metalfx off and volumetric fog + lighting on medium | reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ plays, with a problem | in-game login page stayed black on DX11. fine with directx on auto or DX12 | discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ plays | reporter played and said it ran smooth | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ plays | balanced settings, upscaling on, 1728x1117, 60 fps cap: about 30 fps roaming the first areas (reporter). launcher record: 51 fps avg in the first 5 min, 41 fps avg after (gpu ~23 ms a frame), game memory up to 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ no game window | memory grows ~125 MB a second and the window never opens, on both engines | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ no game window | memory grows ~100 MB a second up to 27 GB and the window never opens | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

no reports yet for: macOS 26.3-26.5, plain M1 and M2 with 16 GB, and fps + memory in the field and in combat. **add your mac:** turn on **Settings > Graphics > Metal HUD**, play a while with the game in front, then **Report a Problem > It works: share my Mac's results**. the report has your mac, macOS, settings, and the last game's memory/cpu/fps for every minute (the first 5 min after the window opens, usually title + login, are counted separately). without metal hud you only get memory and cpu.

## install

1. grab `SilverPalaceLauncher.dmg` from [releases](https://github.com/SELCORE/silver-palace-launcher/releases)
2. open it, drag **Silver Palace Launcher** into **Applications**
3. open it from applications. it's not notarized so macOS blocks the first launch. go to **System Settings > Privacy & Security** and click **Open Anyway** once

## using it

the window copies the layout of my azur promilia launcher. on top is the official launcher's own background art (or the hero video from the official site, muted, if you turn that on in settings > general). the bar at the bottom has a status card, the title, one big button and **Settings**. art and video come from the official sources and only get saved on your mac, they're not in this repo or in releases.

it opens in your mac's language. there are 12, the ones the game ships (korean, english, japanese, simplified + traditional chinese, thai, french, german, spanish, russian, portuguese, indonesian). switch at the top of the first screen or later in settings > general.

press **Install** once. it puts in the recommended settings for your mac, gets rosetta 2 if it's missing, wine and D3DMetal (pressing it accepts apple's license for that, the link is right below the button) and goes straight on to the game download. you only accept the game company's terms and log in yourself. want to pick things yourself first? **Custom setup** is under the button. already have the game somewhere? **Already have it…** is there too.

if it gets cut off, the big button at the bottom right shows the next step:
1. **Set Up** - downloads silver wine (~295 MB) and makes the windows environment
2. **Download** - gets the pc installer from the [official site](https://silverpalace.elementagames.com), runs it in wine to install the official launcher, then goes straight to step 3. the installer is kept in the launcher's own data folder, not Downloads, so macOS never asks for folder access. click through the installer window and accept its terms yourself
3. **Download Game** - the official launcher downloads the game (~42 GB) in the background with its window hidden. progress is on the left card
4. **Play** - the hidden official launcher starts the game. the game only runs if the official launcher starts it: it checks a one-time launch value (`-Key`, shared memory and a pipe) and quits within seconds without it. the launcher just presses the official launcher's own start button, so that value never goes through this app. if the official launcher or the game doesn't come up it presses start again after 5, 10 and 20 sec (settings > advanced > retry when play fails, a banner shows the countdown with **Try Now** and **Stop**)

**Settings** (⌘,) slides in from the right:
- general: language, what happens after the game, launcher window + menu bar, alerts, shortcuts, updates, sharing settings
- graphics: D3DMetal or DXMT, directx, metalfx, game graphics presets + backup, retina, metal hud, dx11 frame limit (dxmt only), 16 GB vram cap (16 GB macs only)
- game: installed game, input, controller, recording mode, download speed and hours
- storage: data folder (move to an external ssd and back), cleanup, automatic log cleanup, shader cache
- troubleshooting: check-up + fix automatically, safe mode, low-spec mode, report a problem, windows environment snapshots, going back to an earlier launcher or wine, game file check
- advanced: wine, finding the game, game start + official launcher, shader warm-up, env vars + proxy, uninstall
- experimental: stuff that's barely tested or might get you banned (tpshell, metal 4, ray tracing, fsr frame gen -> metalfx, arm64 wine and apple's x64 translator for it, account switching). all off by default except tpshell on older installs

**Check Everything** (in troubleshooting) checks the data folder disk, wine, the windows environment, rosetta 2, the graphics engine, game files, the official launcher, the download, free space, leftover wine processes and your internet in one go, and gives you a fix button where there is one. it doesn't change anything on its own.

### stuff carried over from the azur launcher

- **menu bar icon** - status, today's playtime, play, game screenshot, force quit, report a problem. with the icon on, closing the window keeps the launcher running up there
- **shortcuts** while the game is in front: ⌘⇧9 saves a screenshot of the game window to Pictures > Silver Palace (macOS asks for screen recording permission once), ⌃⌥⌘G force-quits the game, the official launcher and wine
- **after the game** - the window goes to the dock while you play. when the game ends the launcher comes back, quits, or does nothing, your pick
- **playtime** - today, last 7 days, total, number of sessions. only stored on your mac
- **freeze watch** - if the game window is in front and the game hasn't responded for 30+ sec you get a warning. optionally it quits the frozen game after one more minute
- **memory guard** - until the game window shows up, the launcher adds up the memory of every wine process it started (game, official launcher, wine's own services), counted the way activity monitor counts it. if that goes over 70% of your mac's memory (40% when macOS says memory pressure is critical) and there's still no game window, it pauses the game, saves a memory report for report a problem, and quits the game before macOS starts pausing apps. once the game has shown its window it's never quit for memory
- **diagnostic log + graphics check-up** - if the game never shows a window, turn on settings > troubleshooting > diagnostic log and press game start once. the launcher logs what wine and the graphics engine were doing (errors, missing features, loaded dlls, exceptions) into a size-capped log. every problem report also runs a quick graphics check-up without the game (does the gpu clock answer, what the engine reports) and starts with a short view of the most useful lines, so they survive when the report gets cut down for the github link. none of this touches game files
- **report a problem** - builds an english report (environment, state, recent logs) with email addresses, your user name, home folder path and launch tokens hidden. you can read and edit it, then it opens a prefilled github issue. write the description in whatever language you want
- **game mode** - can force macOS game mode on while you play (uses `gamepolicyctl`, which comes with xcode)
- **controller button icons** (settings > game > controller) - the game only reads controllers as xinput (xbox) pads, so a dualsense shows Y A X prompts. pick playstation and the launcher sets the game's own `SP.KeyIcon.ForceDeviceSet` in the user config `Engine.ini` before play, so you get the ps5 icons. xbox forces xbox icons, game default removes the line. game files aren't touched
- **in-game web pages** (user center, the login window) - the game draws these with a built-in chromium whose gpu process can't start under wine, and after six failed tries it closes the whole game. so before play the launcher sets the game's own `r.CEFGPUAcceleration=0` in `Engine.ini` and those pages draw without the gpu. to undo it from terminal: `./silverctl.sh set web_gpu 1` (only removes the line the launcher wrote)
- **text input fix** - hands finished characters from the mac input method to the game so korean, japanese and chinese text doesn't break apart
- **storage** - move the data folder (wine, windows environment, game) to an external APFS disk and back (checks the format and free space first, compares every byte, deletes the original only after wine starts from the new place), clean up logs, downloaded archives and temp files, or uninstall with or without the game

a few more things happen by themselves while you play:

- the official launcher only runs to start the game and while it downloads or patches. while this launcher's window is open it starts the official one hidden ahead of time and pauses it (`SIGSTOP`) once it has checked for updates, so play only has to wake it and press start. the main screen shows each step (settings > advanced > **Pre-start the official launcher when this launcher opens**, on by default). closing the window or quitting the app quits it
- the official launcher keeps one cpu core busy even after the game is up. the game keeps going without it once started, but quitting it too early took the game down too, so the launcher quits it once the game window is up and the game has run for 2 min (settings > advanced > **Quit the official launcher once the game window is up**, on by default). a window you opened with **Show Launcher** or a launcher that's downloading is left alone. with the setting off the launcher gets moved to macOS background priority (`taskpolicy -b`) instead, and back when the game ends or you open its window (`./silverctl.sh set launcher_bg 0` turns that off too)
- the official launcher's window stays hidden. play hides it even if you opened it with **Show Launcher** before, and if you close it with its own close button the next start is hidden again
- since the hidden launcher starts the game, macOS can open the game window behind other windows, where the game stops drawing and looks black. if the launcher is the active app when the game window shows up, it hands focus to the game first and only then sends its own window to the dock, so focus can't land on some other app like a browser

### launcher updates

on start and every 30 minutes the launcher checks the latest github release. with settings > general > update the launcher automatically (on by default) it downloads `SilverPalaceLauncher.zip` in the background, checks the SHA-256 (computed by github), bundle id, version and code signature, and swaps itself once the window has been closed for a minute (it stays in the menu bar) or when you quit. it never swaps while the game is running, game start or a download is going, or the official launcher window is showing. small patches (last number, 0.4.5 -> 0.4.6) go in without telling you, what changed is on the releases page. bigger ones (0.5.0) also show a banner with **Update** and **What's New**. you also get the banner for a small patch if auto update is stuck (3 failed tries). the old version is kept so you can roll back in settings > general. it only replaces the app in /Applications or ~/Applications. game updates are the official launcher's job.

### publishing a release

releases get built on my mac, not in github actions:
```
./release-mac.sh v0.3.2
```
it checks the tree is clean and pushed and that `docs/releases/<tag>.md` exists, builds the app with that version (needs mingw-w64 for `spwin.exe`: `brew install mingw-w64`), checks the signature and translations, packages `SilverPalaceLauncher.dmg` (install) and `SilverPalaceLauncher.zip` (in-app updater), then makes the tag and github release with `gh` (`brew install gh`, `gh auth login` once). release notes = `docs/releases/<tag>.md` (the launcher shows it before updating) + `docs/releases/footer.md`. the `release` workflow does the same in actions but only if you start it by hand. local build without publishing: `./build-app.sh && ./make-dmg.sh`.

translations are in `app/Localization/<language>.lproj/Localizable.strings`, keyed by the korean source strings. `python3 app/Localization/check-strings.py` (runs in CI) checks every language has every string with the same placeholders, every string in the app and in `silverctl.sh` messages has a translation, and nothing is left unused.

## why D3DMetal

silver palace is UE5 with both D3D11 and D3D12 (SM6) renderers. DXMT only does D3D11, so the default engine is D3DMetal from apple's GPTK, which does both. without it the launcher falls back to DXMT and starts the game with `-dx11`.

default is D3DMetal 4 from GPTK 4.0 beta 4 (needs macOS 27). apple's GPTK license allows non-commercial redistribution of the whole D3DMetal.framework and the redist files (sections 2A(iii) and 2C), so the `d3dmetal-4.0b4` release here has the GPTK 4.0 beta 4 `redist` folder, unmodified, with apple's License.rtf. on macOS 27 the launcher shows that license in settings > graphics > get D3DMetal 4 and only downloads after you agree (`./silverctl.sh d3dmetal-license`, `./silverctl.sh get-d3dmetal --accept`). it checks the SHA-256 and apple's signature before installing. `d3dmetal-3.0` holds GPTK 3.0 the same way, and settings > graphics > D3DMetal > change… switches between 4.0 beta (default) and 3.0 (`get-d3dmetal --accept 3`, 3.0 also runs below macOS 27). the launcher is free, which that license requires.

you can still grab "Evaluation environment for Windows games" from developer.apple.com and import it yourself (settings > graphics > D3DMetal > change… > import…). on older macOS use GPTK 3.0 that way. if a mac on 27 still has an imported D3DMetal 3, settings > graphics suggests getting 4.

on macs with 16 GB or less, D3DMetal would tell the game it can use about two thirds of memory as graphics memory (metal's recommended working set, ~10.7 GB on a 16 GB mac). the launcher can lower that to half (8 GB on 16 GB) so macOS and wine keep enough: `spvram.dylib` (`app/spvram.m`) gets loaded into the wine processes and caps `recommendedMaxWorkingSetSize`, which D3DMetal passes on to the game. the `vram_cap` setting (settings > advanced) is off by default until it's been tried in game (ACE hasn't been tested with it). macs with more than 16 GB aren't touched. `SILVER_VRAM_CAP_MB=<MB>` forces a value for testing.

## command line

```
./build-app.sh                         # build/app.noindex/Silver Palace Launcher.app
./silverctl.sh setup                   # wine runtime + windows environment + D3DMetal (if found)
./silverctl.sh install-runtime         # swap wine in place for this launcher's silver wine
./silverctl.sh get-game [--force]      # download button: official installer (if needed), install, then game-update
./silverctl.sh game-update [--show] [--force]  # official launcher downloads or patches the game (--show: with its window)
                                       # get-game and game-update stop if free space is under the official 115 GB,
                                       # --force skips that check
./silverctl.sh install [installer.exe] # no file = use the installer the launcher downloaded
./silverctl.sh set-exe game <game.exe> # pick the exe yourself
./silverctl.sh link-game <folder>      # or import a game folder copied from a windows pc
./silverctl.sh probe                   # engine, DX11/DX12, anti-cheat -> verdict
./silverctl.sh play                    # hidden official launcher starts the game (steps + times: logs/play-times.log)
./silverctl.sh launcher-warm [<pid>]   # pre-start the official launcher hidden. with the pid it waits on (the app)
                                       # it gets paused once ready and quit when that process ends
./silverctl.sh launcher-quit [--warm]  # quit the hidden official launcher (--warm: only a pre-started idle one)
./silverctl.sh playtime                # total, today, last 7 days
./silverctl.sh diagnose                # one line per check: check=<id>|ok|warn|fail|<value>
./silverctl.sh memory                  # what the memory guard sees right now: wine processes, their memory, limits
./silverctl.sh gfx-probe               # graphics check-up without the game: what the engine reports, gpu clock (read-only)
./silverctl.sh report                  # english problem report with personal stuff hidden (logs/report-*.txt)
./silverctl.sh cleanup [--apply logs,runtime,temp,crashes,update]   # runtime = old wine versions + cached archives
./silverctl.sh move-home <folder>      # move the data folder to another disk (move-home --internal moves it back)
./silverctl.sh uninstall --keep-game   # or --all to remove the game too
```

settings:
- `./silverctl.sh set engine d3dmetal|dxmt`, `set dx auto|11|12`, `set metal_hud 1`
- `set game_mode_force 1`, `set auto_quit 1`, memory guard is always on since 0.4.3, `set wine_log 0|1` (diagnostic log)
- `set game_hangul 0|1`, `set left_cmd_ctrl 0|1`, `set launcher_close 0|1`, `set launcher_warm 0|1`, `set launcher_bg 0|1`
- `set tpshell 0|1` - silver wine only. on by default in silverctl, but new app installs since 0.3.27 start with it off. when on, wine gives tencent's protection shell stand-ins for two ntdll functions. ACE might see that as tampering, so your account could get banned. the value is always passed to wine as `WINE_SILVER_TPSHELL` because silver wine builds disagree on what an unset value means
- `set metalfx 0|1` - D3DMetal only. on by default in silverctl, but new app installs start with it off in first-run setup, after a report of a gpu-timeout quit with metalfx at 4k very high. it passes `D3DM_ENABLE_METALFX=1` so the game's anti-aliasing list offers DLSS, which D3DMetal runs on apple's metalfx upscaler. no idea yet how ACE treats it. the game inherits the value from the official launcher, so changing it quits that launcher right away if it's hidden and idle, otherwise the next play restarts it

## wine runtime

the launcher uses one wine: silver wine (`silver-wine-cx26.3.0-dxmt0.81-sp17`), built just for this game from crossover 26.3 sources with DXMT 0.81 and the ACE patches below. it's built on a mac with `runtime/release-wine-mac.sh` and published as the `wine-sp17` release (and `wine-sp17-lite` for slower macs). the launcher checks its SHA-256 before installing.

what changed over time:
- sp3: a game window you can't see (behind other windows, or screen locked) draws at most 60 fps, same as a visible one on a 60 Hz display. on the title screen behind another window that saved ~0.8 cpu core
- sp10: built with SDL2, so a dualsense, dualshock 4, switch pro or other known controller reaches the game as an xinput controller (the only way the game reads controllers, before this only xbox pads worked)
- sp11: small stick moves near the center are ignored, so the game stops flipping its button prompts between controller and keyboard
- sp12: a folder on an external disk (`Z:\Volumes\<disk>\...`) reports its free space, so the official installer no longer says "Storage available: -1B" there
- sp13: dock and menu bar stay hidden while the game is full screen and in front, so touching the bottom edge doesn't bring up the dock and the mac cursor
- sp14: in a fullscreen game the pointer stays 2 pt inside the screen edges, so hot corners don't fire. new processes start with posix_spawn instead of fork (fork froze the game + its sound for up to 0.25 s when it started a web helper), and the game's audio buffer is at least 60 ms with a fade instead of a click if it runs dry
- sp15: dx11 (dxmt) burns way less cpu at the title: dxmt waits on an event instead of spinning on a not-ready query, and a thread that keeps yielding gets a tiny sleep. 325% -> 165% cpu on my mac, no change on d3dmetal
- sp16: a thread that gets killed at a bad moment doesn't leave a lock behind anymore (the game could hang, crash or stay behind after quitting), short timed waits wake up on time so frame timing is steadier, and dxmt is 0.81 now
- sp17: controllers connected after the game started are found, dx11 has more dxmt fixes, waits on events and timers come back on time (up to 2 ms late before), and ~60 rare hangs and crashes are gone

how swapping works:
- `install-runtime` replaces the wine in `wine/` in place. it refuses while the game, the official launcher or any other wine program is running, and puts the old wine back if the swap fails
- when a launcher update brings a newer silver wine, the app swaps it by itself the next time nothing is running. settings > advanced > wine has a button for the same thing
- `install-runtime --from <tar.xz>` installs a wine you built yourself (e.g. with `runtime/build-wine.sh`). it's named after its `.silver-wine` marker and the launcher never replaces it on its own. `install-runtime` without `--from` goes back to silver wine
- wine versions and the ACE module from older launcher versions (`runtimes/`, `engines/ace/`) stay on disk until you remove them with settings > advanced > cleanup or `cleanup --apply runtime`

### ACE patches

the game folder has tencent's anti-cheat expert (ACE), which stock wine can't run. [Endfield_FineWine](https://github.com/stoicswe/Endfield_FineWine) (runs arknights: endfield, also ACE, on mac) ported the ACE patches from linux dw-proton to crossover 26.3, and silver wine builds them in: rosetta 2 exception fixes (`0F 1F` NOP, privileged instructions), msync fixes for UE5's tons of worker threads, the ntoskrnl kernel functions, callbacks and server objects ACE's kernel part needs, and NtDelayExecution waits on QPC. silver wine's `.silver-wine` marker says `ace=builtin` so they're always on. settings > experimental only has the tpshell switch (see `set tpshell` above). no patch files live here: `runtime/build-wine.sh` downloads them at pinned commits and its header lists each one.

## contributing

bug reports, results from your mac, translation fixes and PRs are all welcome. [CONTRIBUTING.md](CONTRIBUTING.md) has how to report, how to build, and what kind of changes i will and won't take.

## license

the launcher's own code is [MIT](LICENSE). the silver wine runtime it downloads is built from wine (LGPL 2.1+), DXMT 0.81 (MIT) and the Endfield_FineWine patches (GPL 3.0), so each runtime archive is GPL 3.0. sources and details in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). silver palace and its official launcher belong to happy elements, this project has nothing to do with them.
