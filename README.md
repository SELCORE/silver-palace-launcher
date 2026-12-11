# Silver Palace Launcher for Mac (unofficial, experimental)

A launcher that runs the PC version of Silver Palace on Apple Silicon Macs with Wine and D3DMetal (Apple GPTK).
Not affiliated with Elementa Games, Epic Games, Apple or CodeWeavers. Any risk to your game account is your own.

## Requirements

| | |
|---|---|
| Chip | Apple Silicon (M1 or later). Intel Macs are not supported |
| macOS | 14 Sonoma or later |
| Rosetta 2 | Required (`softwareupdate --install-rosetta --agree-to-license`) |
| Disk | About 50 GB free for the game, plus about 1 GB for Wine |

## Install

1. Download `SilverPalaceLauncher.dmg` from [Releases](https://github.com/SELCORE/silver-palace-launcher/releases).
2. Open it and drag **Silver Palace Launcher** into **Applications**.
3. Open it from Applications. The app is not notarized, so macOS blocks the first launch:
   open **System Settings > Privacy & Security** and click **Open Anyway** once.

## Using the app

The window follows the layout of the same author's Azur Promilia launcher. The top shows the hero video from the official
Silver Palace website, playing silently; the bar at the bottom holds a readiness card, the title, one big button and **Settings**.
The video is downloaded from the official site on first launch and stored only on your Mac (it is not in this repository or
in releases). It pauses while the game runs and can be turned off in Settings > Graphics.

The big button walks you through the steps:
1. **Get ready**: downloads the Wine runtime (about 296 MB) and creates the Windows environment. Progress shows on the left card.
2. **Install game**: finds the Silver Palace installer (.exe) in your Downloads folder and runs it. If it is not there,
   choose the file yourself. The official installer installs the official launcher, which then downloads the game
   (`SilverPalaceClient.exe`).
3. **Start game**: starts the game.

**Settings** (⌘,) slides in from the right: Game / Wine (version manager, winecfg, terminal) / Graphics (D3DMetal or DXMT,
GPTK import, Retina, Metal HUD, background video) / Advanced (input, ACE module, launcher updates).

### Launcher updates

On start the launcher checks the latest GitHub release. When a newer version exists it shows an **Update** banner. Updating
downloads `SilverPalaceLauncher.zip`, checks its SHA-256 (computed by GitHub), bundle ID, version and code signature, then
quits and reopens as the new version. It only replaces the app inside /Applications or ~/Applications. Game updates are done
by the official launcher.

### Publishing a release

```
git tag v0.2.0 && git push origin v0.2.0
```
The `release` workflow builds the app with that version and uploads `SilverPalaceLauncher.dmg` (install) and
`SilverPalaceLauncher.zip` (in-app updater). Locally: `./build-app.sh && ./make-dmg.sh`.

## Why D3DMetal

Silver Palace is an Unreal Engine 5 game with both D3D11 and D3D12 (SM6) renderers. DXMT only supports D3D11, so the default
engine is D3DMetal from Apple's GPTK, which handles D3D11 and D3D12. GPTK cannot be redistributed: download
"Evaluation environment for Windows games" from developer.apple.com yourself (the launcher finds it in Downloads).
Without it the launcher falls back to DXMT and starts the game with `-dx11`.

## Command line

```
./build-app.sh                         # build/Silver Palace Launcher.app
./silverctl.sh setup                   # Wine runtime + Windows environment + D3DMetal (if found)
./silverctl.sh install [installer.exe] # without a file, looks in Downloads
./silverctl.sh set-exe game <game.exe> # choose the executable yourself
./silverctl.sh link-game <folder>      # or import a game folder copied from a Windows PC
./silverctl.sh probe                   # engine, DX11/DX12, anti-cheat → verdict
./silverctl.sh play                    # official launcher (or the game) / play --direct: the game itself
```
Wine versions: `wine-list`, `wine-use <name>`, `wine-import <folder|tar.xz> [name]`, `wine-remove <name>`.
The active Wine lives in `wine/`, the others in `runtimes/<name>/`. Backups of the original files made when D3DMetal or the
ACE module is installed stay inside each runtime folder (`.silver/`), so switching versions never mixes them.

Settings: `./silverctl.sh set engine d3dmetal|dxmt`, `set dx auto|11|12`, `set metal_hud 1`, `set extra_args "-windowed"`

## ACE compatibility module (experimental, off by default)

The game folder contains Tencent's Anti-Cheat Expert (ACE), which stock Wine cannot run.
[Endfield_FineWine](https://github.com/stoicswe/Endfield_FineWine), which runs Arknights: Endfield (also ACE) on Mac,
ported the ACE patches of Linux dw-proton to CrossOver 26.3. This module builds its 42 x64 patches into this launcher's
runtime (same source as the Azur p13 runtime).

- Included: Rosetta 2 exception fixes (`0F 1F` NOP, `mov cr3`), ntoskrnl kernel functions and callbacks, server token and
  directory objects, an lsass stub, NtDelayExecution on QPC
- Replaced files: `wineserver`, `ntdll.so` (server protocol 1812, always together), `ntoskrnl.exe`, `kernel32.dll`,
  `wintrust.dll`, `wineboot.exe`, `lsass.exe`
- The two Endfield-only disguises (wintrust, `GetProcAddress`) only turn on for Endfield's executable names; this launcher never uses them.
- No patch files are stored here. `runtime/build-ace.sh all` downloads them from a pinned commit and builds the module.

```
runtime/build-ace.sh all                         # ~/silver-runtime-build/silver-ace-ace1.tar.xz
./silverctl.sh ace-import ~/silver-runtime-build/silver-ace-ace1.tar.xz
./silverctl.sh ace on                            # off: ace off, one run without it: play --safe
```

The Wine runtime is the Azur Promilia launcher's release `runtime-cx26.3.0-dxmt0.80-p13`, verified by checksum.
