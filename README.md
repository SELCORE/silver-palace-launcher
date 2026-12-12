# Silver Palace Launcher for Mac (unofficial, experimental)

**English** · [한국어](docs/README.ko.md) · [日本語](docs/README.ja.md) · [简体中文](docs/README.zh-Hans.md) · [繁體中文](docs/README.zh-Hant.md) · [ไทย](docs/README.th.md) · [Français](docs/README.fr.md) · [Deutsch](docs/README.de.md) · [Español](docs/README.es.md) · [Русский](docs/README.ru.md) · [Português (Brasil)](docs/README.pt-BR.md) · [Bahasa Indonesia](docs/README.id.md)

A launcher that runs the PC version of Silver Palace on Apple Silicon Macs with Wine and D3DMetal (Apple GPTK).
Not affiliated with Elementa Games, Epic Games, Apple or CodeWeavers. Any risk to your game account is your own.

## Requirements

| | |
|---|---|
| Chip | Apple Silicon (M1 or later). Intel Macs are not supported |
| macOS | 14 Sonoma or later |
| Rosetta 2 | Required (`softwareupdate --install-rosetta --agree-to-license`) |
| Disk | 115 GB free for the game (the official PC requirement; about 124 GB as macOS counts it), plus about 1 GB for Wine. The launcher checks this before it downloads the game |

## Install

1. Download `SilverPalaceLauncher.dmg` from [Releases](https://github.com/SELCORE/silver-palace-launcher/releases).
2. Open it and drag **Silver Palace Launcher** into **Applications**.
3. Open it from Applications. The app is not notarized, so macOS blocks the first launch:
   open **System Settings > Privacy & Security** and click **Open Anyway** once.

## Using the app

The window follows the layout of the same author's Azur Promilia launcher. The top shows the official launcher's own
background art (or, if you turn it on in Settings > Launcher, the hero video from the official website, playing silently);
the bar at the bottom holds a readiness card, the title, one big button and **Settings**. Art and video come from the
official sources and are stored only on your Mac (they are not in this repository or in releases).

On first launch the launcher asks for its language. It offers the 12 languages the game ships (Korean, English, Japanese,
Simplified and Traditional Chinese, Thai, French, German, Spanish, Russian, Portuguese and Indonesian) and preselects your
Mac's language, or English. You can change it later in Settings > Launcher.

The big button walks you through the steps:
1. **Set Up**: downloads the Silver Wine runtime (about 295 MB) and creates the Windows environment.
2. **Download**: downloads the PC installer from the [official website](https://silverpalace.elementagames.com), runs it
   in Wine to install the official launcher, and goes straight on to step 3. The installer is kept in the launcher's own
   data folder, not in Downloads, so macOS never asks for access to your folders. Follow the installer's window and accept
   its terms yourself.
3. **Download Game**: the official launcher downloads the game (about 42 GB) in the background with its window hidden.
   Progress shows on the left card.
4. **Play**: the hidden official launcher starts the game. The game only runs when the official launcher starts it: it
   checks a one-time launch value (`-Key`, shared memory and a pipe) from the launcher and quits within seconds without it.
   The launcher presses the official launcher's own Start button, so that value never passes through this app.

**Settings** (⌘,) slides in from the right: Game / Wine (the Silver Wine in use, winecfg, terminal) / Graphics (D3DMetal or DXMT,
MetalFX, GPTK import, Retina, Metal HUD, macOS Game Mode) / Launcher (language, after the game, menu bar and shortcuts, playtime,
background, updates) / Advanced (input, troubleshooting, anti-cheat, data folder, cleanup, uninstall).

### Features carried over from the Azur launcher

- **Menu bar icon**: status and today's playtime, Play, game screenshot, force quit and Report a Problem. With the icon on,
  closing the window keeps the launcher running in the menu bar.
- **Shortcuts** that work while the game is in front: ⌘⇧9 saves a screenshot of the game window to Pictures > Silver Palace
  (macOS asks once for Screen Recording permission), ⌃⌥⌘G force-quits the game, the official launcher and Wine.
- **After the game**: the window goes to the Dock while you play; when the game ends the launcher comes back, quits, or
  does nothing, as you choose.
- **Playtime**: today, the last 7 days, the total and the number of sessions, recorded on your Mac only.
- **Freeze watch**: when the game window is in front and the game has not responded for more than 30 seconds, the launcher
  warns you. Optionally it quits the frozen game after one more minute.
- **Report a Problem**: builds an English report (environment, state and recent logs) with email addresses, your user name,
  home folder path and launch tokens hidden, lets you read and edit it, then opens a prefilled GitHub issue.
- **Game Mode**: optionally forces macOS Game Mode on while you play (uses `gamepolicyctl`, which comes with Xcode).
- **Text input fix**: hands finished characters from the Mac input method to the game, so Korean, Japanese and Chinese
  text does not break apart.
- **Storage**: move the data folder (Wine, the Windows environment and the game) to an external APFS or Mac OS Extended
  disk and back, clean up logs, downloaded archives and temporary files, or uninstall while keeping or removing the game.

While you play, a few more things happen on their own:

- The official launcher runs only to start the game and while it downloads or patches the game. While this launcher's
  window is open, it starts the official launcher hidden in advance and pauses it (`SIGSTOP`) once it has checked for
  updates, so Play only wakes it and presses its Start button, and the main screen shows each step (Settings > Launcher >
  **Pre-start the official launcher when this launcher opens**, on by default). Closing the window or quitting the app
  quits it.
- The official launcher keeps one CPU core busy even after the game is up. The game keeps running without it once it has
  started, but quitting it earlier made the game quit too, so the launcher quits it once the game window is up and the
  game has run for 2 minutes (Settings > Launcher > **Quit the official launcher once the game window is up**, on by default). A window you
  opened with **Show Launcher** and a launcher that is downloading are left alone. With the setting off, the launcher is
  moved to macOS background priority (`taskpolicy -b`) instead, and back when the game ends or when you open its window
  (`./silverctl.sh set launcher_bg 0` turns that off too).
- The official launcher's window stays hidden. Play hides it even if you opened it with **Show Launcher** before, and
  when you close it with its own close button, the next start is hidden again.
- Because the hidden launcher starts the game, macOS can open the game window behind other windows, where the game stops
  drawing and looks black. If the launcher is the active app when the game window appears, it hands the focus to the game
  and only then moves its own window to the Dock, so the focus cannot fall to another app such as a browser.

### Launcher updates

On start the launcher checks the latest GitHub release. When a newer version exists it shows a banner with **What's New**
(the release notes). Updating downloads `SilverPalaceLauncher.zip`, checks its SHA-256 (computed by GitHub), bundle ID,
version and code signature, then quits and reopens as the new version. The version it replaced is kept, so Settings >
Launcher can roll back to it. It only replaces the app inside /Applications or ~/Applications. Game updates are done by
the official launcher.

### Publishing a release

Releases are built on the maintainer's Mac, not in GitHub Actions:
```
./release-mac.sh v0.3.2
```
It checks that the tree is clean and pushed and that `docs/releases/<tag>.md` exists, builds the app with that version
(mingw-w64 is needed for `spwin.exe`: `brew install mingw-w64`), checks its signature and translations, packages
`SilverPalaceLauncher.dmg` (install) and `SilverPalaceLauncher.zip` (in-app updater), then creates the tag and the GitHub
release with `gh` (`brew install gh`, then `gh auth login` once). The release notes are `docs/releases/<tag>.md`, which
the launcher shows before updating, followed by `docs/releases/footer.md`. The `release` workflow does the same in
GitHub Actions, but only when started by hand. A local build without publishing: `./build-app.sh && ./make-dmg.sh`.

Translations live in `app/Localization/<language>.lproj/Localizable.strings`, keyed by the Korean source strings.
`python3 app/Localization/check-strings.py` (CI runs it) checks that every language has every string with the same
placeholders, that every string in the app and in `silverctl.sh` messages has a translation, and that none is left unused.

## Why D3DMetal

Silver Palace is an Unreal Engine 5 game with both D3D11 and D3D12 (SM6) renderers. DXMT only supports D3D11, so the default
engine is D3DMetal from Apple's GPTK, which handles D3D11 and D3D12. GPTK cannot be redistributed: download
"Evaluation environment for Windows games" from developer.apple.com yourself and import it in Settings > Graphics.
Without it the launcher falls back to DXMT and starts the game with `-dx11`.

## Command line

```
./build-app.sh                         # build/Silver Palace Launcher.app
./silverctl.sh setup                   # Wine runtime + Windows environment + D3DMetal (if found)
./silverctl.sh install-runtime         # replace Wine in place with this launcher's Silver Wine
./silverctl.sh get-game [--force]      # Download button: official installer (if needed), install, then game-update
./silverctl.sh game-update [--show] [--force]  # the official launcher downloads or patches the game (--show: with its window)
                                       # get-game and game-update stop first if free space is below the official 115 GB;
                                       # --force skips that check
./silverctl.sh install [installer.exe] # without a file, uses the installer the launcher downloaded
./silverctl.sh set-exe game <game.exe> # choose the executable yourself
./silverctl.sh link-game <folder>      # or import a game folder copied from a Windows PC
./silverctl.sh probe                   # engine, DX11/DX12, anti-cheat → verdict
./silverctl.sh play                    # the hidden official launcher starts the game (steps and times: logs/play-times.log)
./silverctl.sh launcher-warm [<pid>]   # pre-start the official launcher hidden; with the pid of the process it waits
                                       # for (the app), it is paused once ready and quit when that process ends
./silverctl.sh launcher-quit [--warm]  # quit the hidden official launcher (--warm: only a pre-started, idle one)
./silverctl.sh playtime                # total, today and the last 7 days
./silverctl.sh report                  # English problem report with personal details hidden (logs/report-*.txt)
./silverctl.sh cleanup [--apply logs,runtime,temp,crashes,update]   # runtime: old Wine versions and cached archives
./silverctl.sh move-home <folder>      # move the data folder to another disk (move-home --internal moves it back)
./silverctl.sh uninstall --keep-game   # or --all to remove the game too
```
Settings: `./silverctl.sh set engine d3dmetal|dxmt`, `set dx auto|11|12`, `set metal_hud 1`, `set extra_args "-windowed"`,
`set game_mode_force 1`, `set auto_quit 1`, `set game_hangul 0|1`, `set left_cmd_ctrl 0|1`, `set launcher_close 0|1`, `set launcher_warm 0|1`, `set launcher_bg 0|1`,
`set tpshell 0|1` (Silver Wine only, on by default. When on, Wine gives Tencent's protection shell stand-ins for two
ntdll functions; ACE may treat that as tampering, so the account could be banned. The value is always passed to Wine as
`WINE_SILVER_TPSHELL`, because Silver Wine builds disagree on what an unset value means.),
`set metalfx 0|1` (on by default, D3DMetal only: passes `D3DM_ENABLE_METALFX=1`, so the game's anti-aliasing list offers
DLSS, which D3DMetal runs on Apple's MetalFX upscaler. How ACE treats it is not known yet. The game inherits the value
from the official launcher, so a change quits that launcher right away when it is hidden and idle; otherwise the next
Play restarts it.)

## Wine runtime

The launcher uses one Wine: Silver Wine (`silver-wine-cx26.3.0-dxmt0.80-sp7`), built only for this game from CrossOver
26.3 sources with DXMT 0.80 and the ACE patches below. It is built on a Mac with `runtime/release-wine-mac.sh` and
published as the `wine-sp7` release (and `wine-sp7-lite` for slower Macs); the launcher checks its SHA-256 before installing it. Since sp3 a game window
that cannot be seen (behind other windows, or with the screen locked) draws at most 60 frames a second, as a visible
one does on a 60 Hz display: on the title screen behind another window that saved about 0.8 CPU core.

- `install-runtime` replaces the Wine in `wine/` in place. It refuses while the game, the official launcher or any other
  Wine program runs, and puts the old Wine back if the swap fails.
- When a launcher update brings a newer Silver Wine, the app replaces it by itself the next time nothing is running.
  Settings > Wine has the same action as a button.
- `install-runtime --from <tar.xz>` installs a Wine you built yourself (for example with `runtime/build-wine.sh`). It is
  named after its `.silver-wine` marker, and the launcher never replaces it by itself; `install-runtime` without
  `--from` goes back to Silver Wine.
- Wine versions and the ACE module from earlier launcher versions (`runtimes/`, `engines/ace/`) stay on disk until you
  remove them with Settings > Advanced > Cleanup or `cleanup --apply runtime`.

### ACE patches

The game folder contains Tencent's Anti-Cheat Expert (ACE), which stock Wine cannot run.
[Endfield_FineWine](https://github.com/stoicswe/Endfield_FineWine), which runs Arknights: Endfield (also ACE) on Mac,
ported the ACE patches of Linux dw-proton to CrossOver 26.3, and Silver Wine builds them in: Rosetta 2 exception fixes
(`0F 1F` NOP, privileged instructions), msync fixes for UE5's many worker threads, the ntoskrnl kernel functions,
callbacks and server objects that ACE's kernel component needs, and NtDelayExecution waits on QPC. Silver Wine's
`.silver-wine` marker says `ace=builtin`, so they are always on; Settings > Advanced only has the tpshell switch (see
`set tpshell` above). No patch files are stored here: `runtime/build-wine.sh` downloads them at pinned commits, and its
header lists each one.

## License

The launcher's own code is under the [MIT License](LICENSE). The Silver Wine runtime it downloads is built from Wine
(LGPL 2.1+), DXMT (LGPL 2.1+) and the Endfield_FineWine patches (GPL 3.0), so each runtime archive is distributed
under the GPL 3.0; sources and details are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Silver Palace and its
official launcher belong to Happy Elements; this project is not affiliated with them.
