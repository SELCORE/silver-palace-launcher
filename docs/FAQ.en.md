# Silver Palace Launcher for Mac: FAQ

**English** · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Common problems, what to do, and which setting does it. Settings has five tabs: **General**, **Graphics** and **Game** for everyday stuff, **Advanced** and **Experimental** for troubleshooting. If nothing here helps, send a report from the launcher or ask on [Discord](https://discord.gg/y9mxJv2ctT).

## Installing and downloading

### 1. macOS won't open the app the first time

Open it from Applications. The app isn't notarized, so macOS blocks the first launch: go to **System Settings > Privacy & Security** and click **Open Anyway** once.

### 2. The download hangs at “Checking the official installer”

From some networks the official server doesn't answer. The launcher waits up to 45 seconds per try and then grabs the installer straight from the official CDN, so update the launcher first. Still stuck? Download the PC installer from the official site yourself and pick it with **Game > Install from Installer…**.

### 3. First install: what happens after the official launcher opens?

On a fresh install the launcher presses the official launcher's download button for you. If that doesn't happen (for example a dialog pops up first), the official launcher window stays open so you can press it yourself. Progress shows on the main screen either way.

### 4. It says “Download stalled” while the official launcher shows “Installing” (e.g. stuck at 44.1 GB)

The download is done and the official launcher is unpacking. The folder stops growing during that step, so old versions called it stalled. Now it shows “Unpacking game files”. Don't press **Resume**, just wait, and keep enough free disk space for the unpack.

### 5. Installing on an external disk, the installer says `Storage available: -1B`

Fixed in Silver Wine sp12. Check the version in **Advanced** > Wine. Keep the default install folder `C:\Program Files\SilverPalaceLauncherGlobal`: it lives on the disk that holds the launcher's data, so it ends up on the external disk anyway.

### 6. I want the game on another disk

Use **Game > Move to Another Disk…**. It moves the launcher's data (Wine, the Windows environment and the game) and checks free space first. If that disk gets unplugged, the launcher tells you which disk to plug back in.

### 7. The game is installed, but the launcher wants to download it again (about 123 GB)

The launcher lost track of the game. It searches again every 30 seconds while open; to search right now press **Advanced > Find and Check the Game > Search Again**. If it still can't find it, use **Advanced > Find and Check the Game > Choose Executables Manually**, or **Game > Import Game Folder…** if the game folder is somewhere else. Send a report before downloading 123 GB again. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

### 8. How do I check or repair the game files?

The launcher never touches game files. Downloading, patching and repairing are the official launcher's job; to see it press **Show Launcher** on the main screen.

### 9. Can the launcher pre-download the next update?

Not yet. The official launcher hasn't offered a pre-download for Silver Palace so far. When it does, the launcher will hook into it. Patches themselves are downloaded automatically, see **Advanced > Game Start and Official Launcher > Check for game patches automatically**.

## Starting and quitting

### 10. Pressing Play does nothing, and Show Launcher says “no Qt platform plugin could be initialized”

The official launcher lost a file (d3d9.dll) after an engine switch. It's put back by itself when you press Play now. If it still happens press **Advanced > Troubleshooting > Repair Launcher**. It quits leftover Wine processes and resets Wine, the Windows environment and the graphics files, game files stay untouched.

### 11. The game window never shows up and memory keeps growing

This happens on macOS 26.2 and older (15 too). Updating macOS to 27 fixed it for everyone who tried. The launcher's memory guard (always on) stops the game before it eats all your memory.

### 12. The game froze, or Wine keeps running after I quit

Press the red **Force Quit** button on the main screen, or ⌃⌥⌘G anywhere (**Force Quit Game**). It stops the game, the hidden official launcher and every leftover Wine process of this launcher, even when Wine itself is stuck. Other apps (CrossOver, Whisky, …) aren't touched. To do this automatically, turn on **Advanced > Troubleshooting > Quit a frozen game automatically**: if the game is in front and doesn't respond for 30 s, it waits one more minute and quits it.

### 13. Can the game start right when I open the launcher?

Yes, turn on **General > Start the game when the launcher opens**. For a faster start keep **Advanced > Game Start and Official Launcher > Pre-start the official launcher when this launcher opens** on: the official launcher starts hidden, checks for updates and then rests without using CPU. There's no way to skip the official launcher: the game only accepts a start from it.

### 14. Play fails now and then

**Advanced > Game Start and Official Launcher > Retry when Play fails** presses Play again up to three times (after 5, 10 and 20 s).

### 15. The game screen is black or looks frozen

Click the game window to bring it to the front. When other windows cover it, the game stops drawing.

### 16. Opening User Center shows a “fatal error” and the game closes

In-game web pages use a built-in browser that can't use the GPU under Wine. The launcher sets `r.CEFGPUAcceleration=0` in Engine.ini before each start, so just update. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

### 17. macOS Game Mode

**Advanced > Game Start and Official Launcher > Turn on macOS Game Mode while playing** forces Game Mode on while you play and turns it back after. It needs Xcode installed (it uses gamepolicyctl from Xcode).

## Logging in and accounts

### 18. Logging in ends in “Authentication failed”

The login opens in your default browser. With Safari as default it failed for some people; setting Chrome or another browser as default fixed it.

### 19. The in-game login window is black

That's DX11. Set **Graphics > Graphics Engine** > DirectX to **Auto** or DX12.

### 20. Login fails with error -21001, or the login page keeps loading

The game couldn't reach its config or login servers. Windows players get this too, so it's the network, not Wine. Check that `login.elementagames.com` opens in your browser, then try another network (a phone hotspot worked for one player) or a VPN to Singapore or Japan. If you use a proxy, put it in **Advanced > Environment variables > Proxy** as `host:port` or `socks5://host:port`. It's handed to the official launcher, the game and its login page, but we haven't confirmed yet which of them actually use it. Leave it empty to turn it off.

### 21. I play on more than one account. Can I switch quickly?

There's an experimental switch: turn on **Experimental > Accounts > Account switching**. Log in in the game, quit it, then press **Save current login**. Later pick an account and press **Use this**. The state before a switch is kept as “previous”. **Read the warning:** it copies the game's login files and registry values, and if the game company counts that as account sharing your account could be banned. Saved accounts stay on this Mac only (never in reports or exports). You can only switch between accounts saved with the same type of Wine. If the game asks you to log in again after a switch, log in and save that account again.

## Picture and graphics

### 22. Which engine should I use?

**Graphics > Graphics Engine > Engine**: D3DMetal (default) runs DX11 and DX12 and has MetalFX. DXMT only runs DX11 and has some known glitches. If D3DMetal 4.0 beta freezes or won't start, switch to 3.0 in the same section.

### 23. The game looks washed out, too bright and grey

That's the game's HDR output. The launcher turns HDR off before every start, so quit and start again from the launcher. Still washed out? Use D3DMetal.

### 24. Black spots or holes on trees, hair, pillars

Known DXMT issue. Set the engine to D3DMetal. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 25. On a 4K monitor the game renders at 8K

Turn off **Graphics > Display > Retina resolution (sharper but heavier)**. It turns itself off when macOS display scaling is 1x.

### 26. The game freezes for good (GPU hang), sometimes with a “Turn off Metal 4” notice

Every GPU freeze we've seen so far happened with Metal 4. It's off by default now; if you turned it on, turn off **Experimental > Graphics > Render with Metal 4** or press **Turn off Metal 4** on the notice. If it still freezes in heavy scenes, turn off **Graphics > Graphics Engine > MetalFX upscaler (DLSS)** and lower volumetric fog and lighting in the game.

### 27. Freezes in cutscenes, broken graphics, or a weaker Mac

Try **Advanced > Troubleshooting > Low-spec mode** first. One switch turns off Metal 4, MetalFX, ray tracing and FSR frame generation, lowers graphics memory, sets game graphics to **Quiet** and picks the low-spec Wine if it's ready. Turning it off brings back exactly what you had.

### 28. Can I cap the frame rate on DX11?

Yes, **Graphics > Display > DX11 frame limit** (30/40/60/90/120 or Auto). It only works with DXMT (and on arm64 Wine). Auto splits your refresh rate evenly: 120 Hz → 60, 144 Hz → 72. It's separate from the in-game limit.

### 29. How do I see FPS?

Turn on **Graphics > Display > Metal HUD (shows FPS and GPU time)**.

### 30. The first sessions stutter a lot

The graphics engine is building its shader cache. It goes away after a few sessions and survives launcher and Wine reinstalls. In **Advanced > Shader cache** you can **Back up** it (two kept) and **Restore backup** if a macOS or D3DMetal update threw it away. **Export…** / **Import…** move it to another Mac; it's only used if the GPU generation and D3DMetal version match, the file name shows game version and chip.

### 31. Ray tracing in the game?

Experimental: **Experimental > Graphics > Ray tracing**. The game only shows the option on high-end NVIDIA cards, so the launcher tells the game this Mac is an NVIDIA RTX 5090. It's very heavy and the anti-cheat (ACE) might not like it, so there's a ban risk. D3DMetal only.

### 32. FSR frame generation with MetalFX?

Experimental: **Experimental > Graphics > FSR frame generation via MetalFX (experimental)**. Apple's MetalFX makes the extra frames. Needs the MetalFX upscaler on. The game uses the launcher's file instead of AMD's signed one, so ACE could flag it: ban risk.

## Controllers, input and sound

### 33. The controller isn't detected, or buttons go weird

Check in **Advanced** > Wine that Silver Wine is sp11 or newer and reconnect the pad. Still bad? Turn on **Game > Controller > Controller compatibility (read via SDL)**, it reads the pad only through SDL. Applies from the next start.

### 34. I use a DualSense but see Xbox buttons (Y A X)

Pick PlayStation in **Game > Controller > Button icons**. It applies while the game is closed.

### 35. Korean / Japanese / Chinese letters come out broken in chat

Keep **Game > Input > Fix text input in the game (Korean, Japanese, Chinese)** on. If the last Korean letter only shows after Space, press Space once before Enter.

### 36. I want Command to work like Ctrl

Turn on **Game > Input > Use the left Command key as Ctrl**.

### 37. Hot corners fire in fullscreen / sound pops or hitches

Both fixed in Silver Wine sp14 (launcher 0.4.2): hot corners don't fire in fullscreen anymore ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14)) and the popping when the game starts its web helper is gone. Update, the new Wine is swapped in by itself.

## Performance, Wine and advanced stuff

### 38. Less than 16 GB of memory, and the game stutters or quits

The game wants 16 GB or more. Close other apps, then try **Advanced** > Wine > **Type** > **Low-spec**, keep **Advanced > Graphics > Lower graphics memory on 16 GB Macs** on, or just flip **Advanced > Troubleshooting > Low-spec mode**.

### 39. The fans get loud

Pick **Graphics > Game graphics > Quiet** (60 FPS, lower quality) and turn on **Use ‘Quiet’ on battery**. Also keep **Advanced > Game Start and Official Launcher > Quit the official launcher once the game window is up** on, otherwise the official launcher keeps one CPU core busy.

### 40. What's arm64 Wine?

**Experimental > Wine > arm64 Wine (without Rosetta)** runs Wine and graphics without Rosetta. Needs macOS 27 or newer. It's experimental: only checked up to the game window, it draws with a different translator instead of D3DMetal (MetalFX only with DirectX 11 chosen), and nobody knows yet how the anti-cheat sees it. Turning it off goes back to the normal Wine.

### 41. Custom environment variables

**Advanced > Environment variables**: type `NAME=value` separated by spaces and press Return. Wine, the official launcher and the game all get them, from the next start. **Add a suggested value** has ready ones (Metal HUD, DX11 60/30 fps cap). Names Wine needs to start (DYLD_*, WINEPREFIX, PATH, …) are blocked. If the game stops starting, clear the field.

### 42. Reinstalling Wine or switching it off

**Advanced** > Wine > **Reinstall Silver Wine** downloads it again. **Tools** > **Quit All Wine** stops every Wine process of this launcher, **Log Folder** opens the logs.

### 43. Wine leaves processes behind after I quit

Press **Force Quit** (or **Quit All Wine**). If you see this often, send a report.

## About this launcher

### 44. I don't get any of this, just fix it for me

Honestly, then just play on a Windows PC. This is an unofficial Mac launcher with no official support, running a Windows game through Wine, so stuff will break sometimes. To fix anything we need you to tell us what happened and send **Advanced > Troubleshooting > Report a Problem…**. If that's too much hassle, Windows is way easier and that's the right call.

## Still not fixed?

- Turn on **Advanced > Troubleshooting > Diagnostic log (slows the game down)**, reproduce it once, then send **Advanced > Troubleshooting > Report a Problem…** (any language is fine) and turn the log off again.
- Ask in the [Discord community](https://discord.gg/y9mxJv2ctT).
- Known problems and other reports: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
