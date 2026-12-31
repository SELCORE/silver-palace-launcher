# Silver Palace Launcher for Mac: FAQ

**English** · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Look for your symptom. Each answer says why it happens, how to fix it and which setting it is (written for launcher 0.5.0). Open Settings with the **Settings** button on the main screen or ⌘,. There are seven tabs: **General**, **Graphics**, **Game** and **Storage** for everyday use, **Troubleshooting**, **Advanced** and **Experimental** for troubleshooting. Settings you rarely need are folded into one line, click it to open. No idea where to start? Press **Troubleshooting > Fix Automatically**, then **Check Only**. Still stuck? Send a problem report or ask on [Discord](https://discord.gg/y9mxJv2ctT).

- [Before you start](#before-you-start) (9)
- [Installing and downloading](#installing-and-downloading) (18)
- [Updates](#updates) (8)
- [Starting and quitting](#starting-and-quitting) (14)
- [Login and accounts](#login-and-accounts) (7)
- [Picture and graphics](#picture-and-graphics) (21)
- [Controllers, input and sound](#controllers-input-and-sound) (13)
- [Language](#language) (4)
- [Performance, heat and memory](#performance-heat-and-memory) (8)
- [Wine and advanced settings](#wine-and-advanced-settings) (8)
- [Using the launcher](#using-the-launcher) (4)
- [Reports and help](#reports-and-help) (7)

## Before you start

### 1. What is this launcher? Is it official?

It's unofficial. It's a free launcher that runs the Windows version of Silver Palace on Apple silicon Macs, using Wine (a program that runs Windows programs on a Mac) and Apple's D3DMetal. It has nothing to do with Elementa Games, Apple or CodeWeavers.

Downloading, installing and patching the game is still done by the publisher's official launcher. This app runs that one hidden in the background and sets things up for your Mac. The game's support team doesn't support Macs, so bring launcher problems here.

### 2. Can I get banned for using this?

Nobody can promise it's safe. The publisher doesn't officially support Mac or Wine, and there's no way to know from outside how the anti-cheat (ACE) sees it. Whatever happens to your account is your own risk.

To keep the risk down, leave the **Experimental** tab alone. Ray tracing, FSR frame generation with MetalFX, tpshell compatibility, arm64 Wine and account switching each come with their own ban warning. If you can't afford to lose the account, playing on Windows is the safest choice.

### 3. Will it run on my Mac?

- **Chip**: Apple silicon only (M1 or newer). Intel Macs don't work.
- **macOS**: 27 is recommended. The game was also confirmed to start on 26.6 and newer. On 26.2 and 15.5 the game window never showed up. No reports yet for 26.3 to 26.5. The launcher app itself opens on macOS 14 and up.
- **Memory**: 16 GB is the minimum. 8 GB is too little to really play: someone with an 8 GB M2 got about 1 to 10 FPS, even with **Low-spec** on and the lowest graphics.
- **Free space**: about 124 GB for the first game download, plus a few GB for Wine and the Windows environment.
- **Rosetta 2**: required.

Macs people actually tried are in the [compatibility table](../README.md#mac-compatibility-reports-so-far).

### 4. What FPS will I get?

It depends a lot on the Mac, the resolution and the scene. Some of the reports so far:

- **M1 Pro 16 GB** (balanced, upscaling, 1728x1117, 60 cap): around 30 in the first area, 41 to 51 FPS average in the launcher's log
- **M5 Pro 24 GB** (60 cap): 50 to 58 FPS average over long sessions, dropping to 10 to 36 in heavy moments

Your first sessions run slower because shaders are still being built. To share your own result, open **Report a Problem…** and pick **It works: share my Mac's results**.

### 5. The game is 42 GB, so why do I need 124 GB?

The download is about 42 GB, but the compressed pieces and the unpacked game files sit on the disk together for a while. The official PC requirement is 115 GB in Windows units, which is about 124 GB the way a Mac counts.

The launcher checks free space before the first download. If it's short it tells you, and you can still pick **Download Anyway**, but if the disk fills up halfway the install fails. If you don't have the space, move to an external SSD before downloading.

### 6. How do I install Rosetta 2?

Open the Terminal app, paste this line and press Return.

`softwareupdate --install-rosetta --agree-to-license`

When it's done, go back to the launcher and press the big button again. You only do this once. **Troubleshooting > Check Only** shows whether it's installed.

### 7. Can I bring the game over from my Windows PC?

Yes. Copy the game folder to the Mac (external disk or similar) and pick it with **Game > Import Game Folder…**. It gets copied to `C:\Games\SilverPalace` inside the launcher's Windows environment.

- Finish the Wine setup with **Set Up** first.
- A game that's already in that spot gets replaced.
- Coming from another disk, you need free space for a full copy.
- If the official launcher doesn't recognize the imported folder, it may still ask to download the game again.
- You also need the official launcher to start the game. If it's missing, install it with **Download** or **Game > Install from Installer…**.

### 8. Can I keep CrossOver or Whisky installed?

Sure. This launcher has its own Wine and its own Windows environment, and **Force Quit** only stops this launcher's processes. If you already downloaded the game there, **Game > Find a Downloaded Game…** finds it and brings it over. It looks on external disks too.

### 9. Where are the files stored?

Wine, the Windows environment, the game, settings and logs are all in one folder.

`~/Library/Application Support/Silver Palace Launcher`

**Storage > Data Folder** shows its size, and **Show in Finder** opens it. Don't delete or move things in there by hand. Use **Move to an External SSD…** to move it and **Clean Up** to free up space.

## Installing and downloading

### 10. How do I install everything, start to finish?

- Get `SilverPalaceLauncher.dmg` from the [releases page](https://github.com/SELCORE/silver-palace-launcher/releases/latest), open it and drag the app into **Applications**.
- Open it from Applications. If macOS blocks it, see the next question.
- Press **Install** once. It uses the recommended settings for your Mac and downloads everything, the game too. Pressing it also accepts Apple's D3DMetal license, which you can read right below the button.
- Accept the game company's terms and log in yourself when asked. When the button says **Play**, you're ready to play.

There's a guide with pictures in [Start here](START.en.md).

### 11. macOS won't open the app the first time

The app isn't notarized, so macOS blocks it once. That's normal.

- Open the launcher from Applications and press **Done** on the warning. Don't press **Move to Trash**.
- Open **System Settings > Privacy & Security**, scroll to the bottom and press **Open Anyway**.
- Press **Open Anyway** once more and enter your Mac password or use Touch ID if it asks.

If it says the app is damaged, delete it and download a fresh dmg from the releases page.

### 12. Do I need the custom setup?

No. **Install** already uses the recommended settings for your Mac. **Custom setup**, right below it, is for choosing the graphics engine, DirectX, what happens while you play and input yourself. Either way you can change everything later in Settings.

### 13. Setup gets stuck on the Windows environment, or I get a kernel32.dll error

This happens when the disk fills up or something cuts it off while the Windows environment is being made. Both gave exactly `could not load kernel32.dll (c0000135)` in our tests. ([#17](https://github.com/SELCORE/silver-palace-launcher/issues/17))

- Update the launcher to 0.4.6 or newer. It notices a half-made environment and makes a new one.
- Free up at least 2.5 GB.
- Press the big button again, or **Troubleshooting > Fix Automatically**.
- Leave it alone for the 1 to 2 minutes it takes.

You might have to log in again afterwards.

### 14. The download hangs at “Checking the official installer”

On some networks the publisher's installer server doesn't answer. The launcher waits up to 45 seconds per try, then goes straight to the official CDN.

- Update the launcher and give it a minute or two.
- Try another network, like a phone hotspot.
- Still stuck? Download the PC installer from the [official site](https://silverpalace.elementagames.com) yourself and pick it with **Game > Install from Installer…**.

### 15. An installer window opened. What do I press?

That's the publisher's official installer. Read and accept the terms, then press install. Accepting terms is up to you, so the launcher doesn't press it for you.

Keep the default folder `C:\Program Files\SilverPalaceLauncherGlobal`. That C drive is a virtual one inside the launcher's data folder, so if you moved the data folder to an external disk, it ends up there.

### 16. First install: what happens after the official launcher opens?

The launcher presses the official launcher's download button for you. If a small window got in the way and it wasn't pressed, the official launcher stays open. Check the install location and finish it there yourself. Progress shows on this launcher's main screen either way.

### 17. The download fails with “Failed to fetch settings (- 4 )”

The official launcher sent your device info to the publisher's server and the server said no. It did reach the server, so your internet isn't down. We don't know yet why it refuses. Things worth trying (none of them confirmed):

- Check that **System Settings > General > Date & Time** sets the time automatically
- Turn your VPN off, or try another network if you don't use one
- Try again a bit later

If it keeps happening, send a report with your country and whether you use a VPN.

### 18. The official launcher says my PC is below the required specs

It compares your Mac's parts with Windows PC parts, so the notice can show up. Press confirm and carry on, it doesn't stop you from downloading or starting the game. The [compatibility table](../README.md#mac-compatibility-reports-so-far) is a better guide to how it really runs.

### 19. The download is really slow

The official launcher does the downloading, so speed depends on the publisher's servers and your connection.

- Use a cable or stay close to your Wi-Fi. If you use a VPN, compare with it on and off.
- Downloads stop while the Mac sleeps. Plug it in and turn off automatic sleep.
- If the number doesn't move for a while, see “Download stalled” below.

### 20. Can I quit the launcher or shut down the Mac while it downloads?

Yes, what you already have is kept and it continues next time. If you only close the launcher window, it stays in the menu bar and keeps downloading. After a shutdown or sleep, open the launcher again and press **Resume**.

Don't quit while it's unpacking files or moving the data folder.

### 21. It says the download has stalled

Press **Resume** and the official launcher continues. If that doesn't work, open its window with **Show Launcher** and press continue there. If the window shows an error, that's your reason. You can't resume while the game is running.

### 22. The official launcher shows “Installing” but this one says it's stalled (e.g. at 44.1 GB)

The download is done and the official launcher is unpacking. The folder doesn't grow during that, so old versions called it stalled. Now it says it's unpacking the game files. Don't press **Resume**, just wait. It can take a good while depending on your Mac and disk, and it still needs free space.

### 23. Can I install it on an external SSD?

Yes. The quickest way is to use **Storage > Move to an External SSD…** before you download the game.

- The disk has to be **APFS** or **Mac OS Extended**. exFAT and NTFS don't work. Formatting in Disk Utility wipes the disk, so back it up first.
- Keep it plugged in whenever you play. If it's missing, the launcher tells you which disk it wants.
- Hard drives and slow USB sticks mean long loading and stutter, so better not.

### 24. I want to move an installed game to another disk

Press **Storage > Move to an External SSD…** and pick the place. Wine, the Windows environment and the game all move together, and a link stays behind. It checks free space first, copies, compares the copy with the original and only then clears the old spot. If the copy fails, the original is untouched.

Quit the game and the official launcher first, and don't quit the launcher or unplug the disk until it's done. To go back, press **Move Back to This Mac** in the same place.

### 25. The installer says `Storage available: -1B`

It misread the free space on external disk paths. That's fixed in Silver Wine sp12. Check in **Advanced** > Wine that you have sp12 or newer, and keep the default install folder.

### 26. The game is installed but the launcher wants to download it again

It lost track of where the game is. Before downloading again, try these in order. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

- If you use an external disk, check that it's connected
- Press **Game > Finding the Game > Search Again** (it also looks by itself every 30 seconds while open)
- Pick the game's exe with **Choose Executables Manually** in the same place
- If the game folder is somewhere else, use **Game > Import Game Folder…**

### 27. How do I check or repair the game files?

The official launcher takes care of the game files. Open its window with **Show Launcher** on the main screen and do it there. This launcher's **Fix Automatically** and **Check Only** only look at Wine and the setup, they don't check whether the game's files are damaged.

## Updates

### 28. How does the launcher update?

By itself, as long as **General > Update the launcher automatically** is on (it is by default). It checks at start and every 30 minutes, downloads in the background and swaps in when you close the window or quit. It waits while you play. Small updates go in without a notice.

Want it now? Press **General > Check Now**. What changed is on the [releases page](https://github.com/SELCORE/silver-palace-launcher/releases).

### 29. The launcher won't update

- It has to be in the **Applications** folder. If you opened it from Downloads or from inside the dmg, move it and open it again.
- It doesn't swap while the game or the official launcher is running. Quit them and try again.
- On networks that block GitHub it can't find new versions.

If nothing helps, download the dmg and replace the app in Applications. Your game and settings are in another folder and stay as they are.

### 30. The new version acts up. Can I go back?

Yes, the version before the last update is kept. Press the button with the version under **Troubleshooting > Go Back to an Earlier Version**. If you never updated from inside the app, the button isn't there. Please send a report about what went wrong after going back, so it can be fixed.

### 31. How do I get game patches?

Press **Play**. The official launcher checks for a patch and downloads it if there is one. When it's done, press **Play** again. To check ahead of time press **Check for Game Updates** on the main screen.

With **Advanced > Game Start and Official Launcher > Check for game patches automatically** on (default), it also checks every 6 hours while the window is closed, the launcher is in the menu bar and the Mac is plugged in.

### 32. The update starts over every time I press Play

Older versions could pause or close the official launcher while it was still putting the patch in place. Since 0.4.6 it waits until the game files stop changing. Update the launcher and let the patch finish once.

If it still happens, keep the official launcher open with **Show Launcher** until the update is done, and send a report.

### 33. The game grabs a small update, quits and doesn't come back

The game downloads hotfixes itself, quits, and expects the official launcher to start it again. Older versions could have closed that one already. Since 0.4.7 it stays until the check is done, and if the game still doesn't come back the launcher starts it once more. If it happens after updating, just press **Play** again.

### 34. Can I pre-download the next version?

Not yet. We haven't seen the official launcher offer a pre-download for Silver Palace so far. When it does, the launcher will hook into it.

### 35. Do I need to update Wine?

No, the launcher does it. When a new Silver Wine is out, it swaps it in while the game and the official launcher are closed. To do it right away press **Replace Now** in **Advanced** > Wine. Your game and login stay. A Wine you installed by hand is left alone.

## Starting and quitting

### 36. The game won't start. What do I try first?

- Read the message near the big button. It usually says why.
- Press **Troubleshooting > Fix Automatically**. Your game files stay as they are.
- Press **Troubleshooting > Check Only**, and if a line gets a button next to it, press that
- On macOS 26.2 or older, update macOS
- Open the official launcher with **Show Launcher** and look for another window or an error
- Restart the Mac and try once more
- Still nothing? **Troubleshooting > Report a Problem…**

### 37. How long does it take until the game window shows up?

On the developer's Mac about 16 to 26 seconds cold, and 9 to 13 seconds with the official launcher already waiting in the background. It takes longer depending on your Mac, disk and patches. The very first start can take a few minutes while shaders are built. If memory or CPU is moving in the live log, give it time.

### 38. Play fails now and then

With **Advanced > Game Start and Official Launcher > Retry when Play fails** on (default), it presses Play again after 5, 10 and 20 seconds. If all three fail, look at the official launcher with **Show Launcher**. Often there's an update or a dialog waiting.

### 39. I get “no Qt platform plugin could be initialized”

A file the official launcher needs (d3d9.dll) went missing after switching the graphics engine. Current versions put it back when you press **Play**. If you still get it, press **Troubleshooting > Fix Automatically**.

### 40. The game window never shows up and memory keeps growing

This was reported on macOS 26.2 and 15.5. Changing the engine made no difference, but the same Mac worked after updating to macOS 27. Update in **System Settings > General > Software Update**. ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9))

To keep your Mac from locking up, the launcher quits the game if it uses more than 70% of the Mac's memory before a window shows up (40% when memory pressure is critical). Once the window has been there, it never quits the game over memory.

### 41. The game is running but I can't see the window

It may be on another desktop, in full screen or minimized to the Dock. Find it with Mission Control (F3 or ⌃↑) or the game's Dock icon, and check your other monitor if you have one. The live log on the main screen says where the window is.

### 42. The game screen is black or looks frozen

Click the game window to bring it to the front. When other windows cover it completely, the game stops drawing. If clicking doesn't help and you only hear sound, see the next question.

### 43. It's stuck on the seizure warning screen (sound still plays)

macOS has stopped taking the game's graphics commands, so waiting won't help. ([#18](https://github.com/SELCORE/silver-palace-launcher/issues/18))

- Since 0.4.6 the launcher tells you within 10 to 40 seconds, and restarts the game once by itself if it happens in the first 5 minutes.
- To do it yourself, press **Force Quit** and start again. Starting again got people past it.
- If it keeps happening, turn off **Graphics > Graphics Engine > MetalFX upscaler (DLSS)**, and if you turned them on, **Render with Metal 4** and **FSR frame generation via MetalFX (experimental)** in **Experimental > Graphics** too.

We're still looking for the exact cause.

### 44. The game quits shortly after starting

- Update the launcher to 0.4.6 or newer. Ray tracing could stay on in the game's own settings even with it off in the launcher, and crash within a minute. That's fixed.
- Pick **Low-spec** in **Graphics > Performance mode** and try again. If that works, it's a graphics setting.
- If you put anything in **Advanced > Environment variables**, clear it.
- Still quitting? Send a report right after it happens, it includes the log of the last session.

### 45. The game froze. How do I quit it?

Press the red **Force Quit** on the main screen or ⌃⌥⌘G. It stops the game, the hidden official launcher and all of this launcher's leftover Wine processes, even when Wine itself is stuck. Other apps aren't touched. You may lose progress that wasn't saved.

To have it done for you, turn on **Troubleshooting > Quit a frozen game automatically**. If the game is in front and doesn't respond for 30 seconds, it waits one more minute and quits it.

### 46. I quit the game but Wine processes are still there

It may just be the official launcher resting in the background for the next start. It uses almost no CPU then. To stop everything press **Force Quit**, or **Advanced** > Wine > **Tools** > **Quit All Wine**. Killing things one by one in Activity Monitor, or force quitting the launcher, is more likely to leave processes behind.

### 47. Can I skip the official launcher?

No. The game only runs when the official launcher starts it. So this launcher starts it hidden and presses the button for you. Keep **Advanced > Game Start and Official Launcher > Pre-start the official launcher when this launcher opens** on and it checks for updates ahead of time and waits, so the game starts faster.

### 48. Can the game start as soon as I open the launcher?

Turn on **General > Start the game when the launcher opens**. Right above it, **When the game ends** decides whether the launcher comes back, quits or stays as it is after you play.

### 49. Opening User Center shows “fatal error” and the game closes

In-game web pages couldn't use the GPU under Wine. Current versions turn off GPU use for those pages in the game's settings file (Engine.ini) at every start. Update the launcher and always start the game from it. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

## Login and accounts

### 50. Login says “Authentication failed”

The login opens in your default browser. It failed with Safari as default for one player and worked after switching to Chrome. We don't know yet what blocks it in Safari. ([#7](https://github.com/SELCORE/silver-palace-launcher/issues/7))

- Pick another browser, like Chrome, in **System Settings > Desktop & Dock > Default web browser**
- Start the login over from inside the game

### 51. The login window is black

That happens on DX11. Quit the game, set DirectX to **Auto** or DX12 in **Graphics > Graphics Engine** and start again. The DXMT engine only does DX11, so switch the engine to D3DMetal as well.

### 52. Login fails with -21001 or keeps loading

The game can't reach its settings server or login server. It happens on Windows too, so it's a network problem.

- See if `login.elementagames.com` opens in your browser
- Try another network. A phone hotspot worked for one player
- Try a VPN to Singapore or Japan
- If you're already on a VPN, turn it off

### 53. I want to use a proxy

Put `host:port` or `socks5://host:port` in **Advanced > Environment variables > Proxy** and press Return (for example `127.0.0.1:7890`). It's handed to the official launcher, the game and the login page, but we haven't confirmed which of them actually use it. If it doesn't work, a VPN that covers the whole Mac is the safer bet. Leave it empty to turn it off.

### 54. It asks me to log in every time

Once is normal right after an update or after the Windows environment was remade. Turning arm64 Wine on or off can cause it too. If it's every time, try quitting from the game's own menu instead of **Force Quit**, and send a report if it keeps going.

### 55. Can I switch between accounts quickly?

There's an experimental feature. Turn on **Experimental > Accounts > Account switching**, then:

- Log in in the game, quit it and press **Save current login**.
- Later pick an account and press **Use this**. The state before the switch is kept as **Before last switch**.

**Read this before turning it on.** It copies the game's login files and registry values, so if the publisher has a problem with that, your account could be banned. Saved accounts never leave this Mac and aren't in problem reports. You can only switch between accounts saved with the same type of Wine.

### 56. Can I use the account I play with on Windows or my phone?

You log in with the publisher's account. This launcher runs the regular Windows game, so use the same account and server you use on Windows. How progress is shared between devices is up to the publisher, check their notices. The launcher never asks for or sends your ID or password. If a launcher asks for your password, it's a fake.

## Picture and graphics

### 57. D3DMetal or DXMT?

Choose in **Graphics > Graphics Engine > Engine**.

- **D3DMetal (default, recommended)**: made by Apple. Does DX11 and DX12 and can use MetalFX.
- **DXMT**: DX11 only. Good for comparing when D3DMetal gives you trouble. It has black spots and the black login window.

A new engine is used from the next start.

### 58. How do I install D3DMetal?

Press **Graphics > Get D3DMetal…**, read and accept Apple's license, and the launcher downloads and installs it. On macOS 27 you get the 4.0 beta, below that 3.0. It checks the checksum and Apple's signature.

You can also download “Evaluation environment for Windows games” from Apple yourself and add the disk image with **Import…**. Without D3DMetal the game starts with DXMT.

### 59. D3DMetal 4.0 beta or 3.0?

On macOS 27 the 4.0 beta is the default. If the picture freezes or the game won't start, switch to 3.0 in **Graphics > D3DMetal version**. It downloads that version and swaps it in. Shaders are built again after a switch, so the first sessions may stutter. **Render with Metal 4** and the frame generation experiment only work on 4.0. If blue lines flicker, update macOS first, and try 3.0 if they're still there.

### 60. DirectX: auto, DX11 or DX12?

Leave it on **Auto**. DX11 can make the in-game login window black, so only pick it if you have a reason. With the DXMT engine you have to set DX11.

### 61. What's MetalFX (DLSS) and how do I turn it on?

The game draws at a lower resolution and Apple's tech scales it up, so you get more FPS.

- Turn on **Graphics > Graphics Engine > MetalFX upscaler (DLSS)** and restart the game. It's off on new installs.
- In the game's graphics settings, choose DLSS under anti-aliasing.

One player had the game freeze after about 15 minutes on heavy settings (4K very high). If that happens, turn MetalFX off and choose TSR or FSR in the game.

### 62. My FPS is low. How do I raise it?

Try these one at a time, biggest effect first.

- Play a few more sessions. It's slow at first while shaders are built.
- Turn off **Graphics > Display > Retina resolution (sharper but heavier)**
- Use an upscaler in the game (DLSS, TSR, FSR) and set it to balanced or performance
- Press **Balanced** or **Quiet** in **Graphics > Performance mode**
- Lower volumetric fog, lighting and shadows in the game
- Plug in, turn off Low Power Mode, close heavy apps like browsers

### 63. What do the quiet, balanced and performance buttons change?

The first three change only the frame limit and quality levels in the game's settings file. Resolution, anti-aliasing and frame generation stay the same. **Low-spec** also turns off heavy features like MetalFX and ray tracing.

- **Quiet**: 60 FPS, low quality. Good for fan noise and battery.
- **Balanced**: 60 FPS, medium quality. Switches to ‘Quiet’ when you start on battery.
- **Performance**: 120 FPS, high quality. Switches to ‘Quiet’ when you start on battery.
- **Low-spec**: 60 FPS, low quality. Heavy features off, with the low-spec Wine.

If the buttons are greyed out, the game is running. Quit it and press again. If the game has never been started, the graphics go in at its second start. Your old game settings are backed up, and **Roll Back** right below brings them back. If you changed things one by one and it's none of the four, no button is lit and the line below says what differs.

### 64. How do I see my FPS?

Turn on **Graphics > Display > Metal HUD (shows FPS and GPU time)** and restart the game. FPS and GPU time show in a corner. The average of your last session is on the launcher's main screen even with this off.

### 65. My FPS is stuck at 48 or 60

- Check the frame limit and VSync in the game. **Quiet** and **Balanced** cap it at 60.
- On a 60 Hz display, not going over 60 is normal.
- If DXMT sits at 48 FPS on a 144 Hz monitor, set the real value in **Graphics > Display > Monitor refresh rate**.

### 66. Can I cap the frame rate on DX11?

Pick 30, 40, 60, 90, 120 or **Match display** in **Graphics > Display > DX11 frame limit**. Match display divides your refresh rate evenly: 60 on 120 Hz, 72 on 144 Hz. It only shows up with DXMT (and arm64 Wine). On D3DMetal use the game's own frame limit.

### 67. The first sessions stutter a lot

The graphics engine is building its shader cache. It's worst when you see a new area or enemy for the first time and gets better after a few sessions. The cache survives reinstalling the launcher or Wine, but may be rebuilt when macOS or D3DMetal changes.

### 68. Can I back up or move the shader cache?

Yes, in **Storage > Shader cache**.

- **Back up**: keeps the last 2 inside the launcher. **Restore backup** restores one.
- **Export…** / **Import…**: move it to another Mac. It's only used if the GPU generation and D3DMetal version match.
- **Clear…**: worth a try when graphics are broken. The next sessions will stutter again.

It only works while the game is closed. Don't import cache files from strangers.

### 69. The picture looks washed out, too bright and grey

The game's HDR output is on. The launcher turns HDR off at every start, so quit the game and start it from the launcher again. Don't turn HDR on in the game. If it's still washed out, switch the engine to D3DMetal.

### 70. Black dots or holes on trees, hair or pillars

A known DXMT problem. Set **Graphics > Graphics Engine > Engine** to D3DMetal and DirectX to **Auto**. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 71. The game freezes for good (GPU hang)

Every GPU hang caught on the developer's Mac happened with Metal 4 on. It's off by default now.

- Turn off **Experimental > Graphics > Render with Metal 4**
- Turn off **MetalFX upscaler (DLSS)** and choose TSR or FSR in the game
- Set volumetric fog and lighting quality to medium
- If you're on the D3DMetal 4.0 beta, try 3.0

Once it's frozen, waiting won't fix it. Use **Force Quit**.

### 72. It freezes in cutscenes or the graphics are broken

Pick **Low-spec** in **Graphics > Performance mode** first. One press turns off Metal 4, MetalFX, ray tracing and FSR frame generation, lowers graphics memory, sets game graphics like **Quiet** and uses the low-spec Wine. **Go back to the settings before Low-spec** brings back exactly what you had.

If it helped, turn things back on one at a time to find the culprit.

Bright blue lines flickering in the scene? Update macOS first (**System Settings > General > Software Update**). If they're still there, switch **Graphics > D3DMetal version** to 3.0. An M6 Mac had this on the 4.0 beta: 3.0 got rid of them, and after a macOS update they were gone on 4.0 too.

### 73. Text is tiny or the picture is blurry

Turn on **Graphics > Display > Retina resolution (sharper but heavier)** and restart the game. That's a lot more pixels and much heavier, so use an in-game upscaler with it. Very low upscaler quality also looks blurry.

### 74. On a 4K monitor the game renders at 8K

Turn off **Retina resolution (sharper but heavier)**. When macOS display scaling is 1x (4K used as plain 3840x2160), it turns off by itself. ([#8](https://github.com/SELCORE/silver-palace-launcher/issues/8))

### 75. The MacBook notch covers the top of the game

Full screen uses the area next to the notch too. Turn on **Graphics > Display > Show the game below the notch** in the settings and restart the game. The strips beside the notch stay black while you play, and the screen goes back to normal when the game ends. The switch only shows up on Macs with a notch.

### 76. Can I use ray tracing?

There's an experiment, **Experimental > Graphics > Ray tracing**, but we don't recommend it. The game only shows the option on big NVIDIA cards, so the launcher tells it your Mac is an RTX 5090. FPS drops hard, and if the anti-cheat minds, your account could be banned. D3DMetal only.

### 77. Can I use frame generation?

There's an experiment, **Experimental > Graphics > FSR frame generation via MetalFX (experimental)**. It needs D3DMetal 4 and the MetalFX upscaler on. In the field on the developer's M5 Pro, the shown frames went from 79 to about 97, but the frames really drawn dropped to about 49. It looks smoother, but controls don't respond faster.

Inside the game the launcher's file is used instead of AMD's signed one, so there's a ban risk. The in-game frame limit locks while it's on, so cap it with **Frame generation frame limit**.

## Controllers, input and sound

### 78. Which controllers work?

DualSense is confirmed in the game. The game sees every pad as an Xbox controller. Connect it to the Mac by Bluetooth or USB first, then start the game. Other pads may work too, we just haven't checked them all. Tell us which ones did or didn't.

### 79. The controller isn't detected or buttons are mixed up

- Check the connection in **System Settings > Bluetooth**, disconnect and connect again
- Quit the game and start it with the pad already connected
- Check in **Advanced** > Wine that Silver Wine is sp17 or newer
- Turn on **Game > Controller > Controller compatibility (read via SDL)** and restart the game
- Quit pad mapping apps and Steam

### 80. I use a DualSense but see Xbox buttons (Y A X)

Choose PlayStation in **Game > Controller > Button icons**. You'll get ✕ ○ □ △. It changes while the game is closed, and what the buttons do stays the same.

### 81. Prompts keep flipping between keyboard and pad

Tiny stick movement caused this in older Silver Wine, fixed in sp11. Check your version in **Advanced** > Wine. If you're up to date, make sure you're not touching the mouse or trackpad and that your stick doesn't drift.

### 82. Korean, Japanese or Chinese is broken or invisible in chat

Keep **Game > Input > Fix text input in the game (Korean, Japanese, Chinese)** on. The letters you're composing may stay invisible until you press Space. That's a known problem. Press Space once before Enter so the last letter isn't lost.

On arm64 Wine, typing Korean in chat still doesn't work properly.

### 83. WASD doesn't work while my input source isn't English

Both the standard Silver Wine and arm64 Wine (0.4.4 and up) are made to send plain WASD whatever input source is active. If it doesn't work, check that the launcher and Wine are up to date, and switch the Mac to an English input source for now. If you're up to date, tell us which input source you use.

### 84. I want Command to work as Ctrl

**Game > Input > Use the left Command key as Ctrl** makes the left ⌘ act as Windows Ctrl in the game. It's on by default. Turn it off if you don't like it.

### 85. The Mac cursor stays on screen while I play

Sometimes the cursor from a menu doesn't go away. We're still working on it. It mostly stayed after touching the mouse or trackpad during pad play, and moving the mouse a little once more made it disappear. It can also show up because of the Dock when the pointer touches the bottom edge.

### 86. Hot corners fire in full screen

Fixed in Silver Wine sp14. Check your version in **Advanced** > Wine. If it still happens, turn them off for now in **System Settings > Desktop & Dock > Hot Corners**. ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14))

### 87. Sound pops or cuts out

Pops at start and about 3 minutes in were fixed in Silver Wine sp14. If it still happens:

- See if it's only when FPS drops hard. If so, lower the graphics
- With Bluetooth headphones, compare with the Mac's speakers or a cable
- Quit other audio software (virtual audio devices, recording apps)

### 88. There's no sound at all

- Check the Mac's volume and the device in **System Settings > Sound > Output**
- If you connected headphones after starting the game, restart the game
- Check the master and voice volume in the game

If every other app has sound and only the game doesn't, send a report.

### 89. How do I take a screenshot?

Press ⌘⇧9 while the game is in front. Only the game window is saved, in **Pictures > Silver Palace** in your home folder. The first time it asks for screen recording permission. If you refused, turn the launcher on in **System Settings > Privacy & Security > Screen & System Audio Recording** and reopen it. macOS's own ⌘⇧4 works too.

### 90. I want to turn off the shortcuts

Turning off **General > Use keyboard shortcuts** disables both ⌘⇧9 (screenshot) and ⌃⌥⌘G (force quit). Handy when they clash with another app. The menu bar icon still does both.

## Language

### 91. How do I change the launcher's language?

Pick one of 12 in **General > Launcher language**. The launcher reopens to apply it. If a translation reads weird, tell us on Discord or GitHub.

### 92. How do I change the game's text language?

With **General > Change the game language too** on, the game's text follows the launcher's language. To choose separately, turn that off and change it in the game's settings. While it's on, the game goes back to the launcher's language at the next start. Voices aren't touched.

### 93. The game is in the wrong language

Russian, French, German, Thai, Spanish, Portuguese and Indonesian used to get mixed up. That's fixed in 0.4.7, so update and press **Play** again. Still wrong? Tell us which one you picked and what you got. For now, turn off **Change the game language too** and choose it in the game.

### 94. How do I change the voice language?

In the game's settings. The launcher doesn't change voices. The game may download more voice files when you pick a new one.

## Performance, heat and memory

### 95. The fans are loud and the Mac gets hot

That's normal when a game uses the whole GPU, but you can cut it down a lot. On the developer's Mac the fans went quiet after capping FPS at 60, turning frame generation off and setting the energy mode to automatic.

- Press **Quiet** in **Graphics > Performance mode**, or set the in-game frame limit to 60
- In **System Settings > Battery**, change the energy mode from High Power to Automatic
- Keep **Advanced > Game Start and Official Launcher > Quit the official launcher once the game window is up** on, or the official launcher keeps one CPU core busy

### 96. I want to play longer on battery

Turn on **Graphics > Performance mode > Use ‘Quiet’ on battery**. Starting on battery switches to 60 FPS and low quality, and starting plugged in again brings your settings back. It doesn't change in the middle of a session when you unplug. Lowering the screen brightness helps too.

### 97. I have 16 GB of memory or less and it stutters or quits

- Close apps like browsers and Discord
- Turn on **Graphics > Lower graphics memory on 16 GB Macs**. It tells the game it has half of your Mac's memory as graphics memory. It only shows on Macs with 16 GB or less and only works with D3DMetal
- Lower texture quality in the game
- Turn off **Retina resolution (sharper but heavier)**

To do it all at once, pick **Low-spec** in **Graphics > Performance mode**.

### 98. It gets slower the longer I play

- The Mac may be slowing down from heat, especially a fanless MacBook Air. Switch to **Quiet** and compare.
- It may be short on memory and using the disk. If memory pressure in Activity Monitor is yellow or red, close other apps.
- See if restarting the game brings it back

Reports include memory, CPU and FPS for every minute of the last session, so sending one right after a slow session helps a lot.

### 99. What's different about the low-spec Wine?

It's a version without the parts the game rarely uses. Pick it in **Graphics > Performance mode > Choose separately > Wine type**. The download is about 56 MB (standard: about 295 MB) and it saves about 1 GB on disk. It doesn't raise FPS. If something breaks, switch back to **Standard** any time. Your game and login stay.

### 100. Should I turn on macOS Game Mode?

Game Mode gives the game priority on the CPU and GPU and cuts pad and AirPods delay. macOS often doesn't recognize Wine games, so **Advanced > Game Start and Official Launcher > Turn on macOS Game Mode while playing** turns it on just while you play. You need Xcode for the switch to show up. It's not a must.

### 101. The whole Mac is slow after I quit the game

If you use the Game Mode switch, Game Mode may have stayed on. While it's on, every app that isn't in front gets slowed down. Since 0.4.8 the launcher checks that it really went back, and if not, tries again every minute while it's open. Update and leave the launcher open for a bit. If you don't use that switch, press **Force Quit** to stop leftover processes.

### 102. I want to free up disk space

**Storage > Clean Up** lets you pick logs, temporary files and old Wine versions to delete. It never deletes the game or your settings. Quit the game and the official launcher first.

To stop logs from piling up, choose how long and how much to keep in **Storage > Auto-delete logs and problem reports**. It's off by default.

## Wine and advanced settings

### 103. What does Fix Automatically do? Will it delete my game?

Your game stays. **Troubleshooting > Fix Automatically** stops leftover Wine processes, reinstalls Wine if it's broken, and puts the Windows settings and graphics files back in place. You can't use it while the game is running or downloading. It's fine to press it first whenever something's wrong.

### 104. What's the one-click check-up?

**Troubleshooting > Check Only** looks at Wine, the Windows environment, Rosetta, macOS, memory, the graphics engine, where the game is, free space and your internet. It only looks and changes nothing. Things that can be fixed get a button next to them.

### 105. How do I reinstall Wine?

Quit the game and the official launcher, then press **Advanced** > Wine > **Reinstall Silver Wine**. Your game, login and shader cache stay. **Fix Automatically** is quicker, so try that first.

### 106. Can I use a different Wine or CrossOver with it?

There's no setting for it. It only uses Silver Wine, which is built for Silver Palace. The fixes for input, sound, external disks and anti-cheat compatibility live in there, so with another Wine the problems on this page can come back.

### 107. What's arm64 Wine? Is it faster?

**Experimental > Wine > arm64 Wine (without Rosetta)** is a test version that runs Wine and graphics without Rosetta. For now we recommend the standard Wine.

- It needs macOS 27 or newer.
- It draws with something other than D3DMetal. MetalFX only works with DX11 chosen.
- The first start can take very long to prepare shaders and stutter a lot meanwhile.
- Nobody knows how the anti-cheat sees it, so there's a ban risk.

Turning it off goes back to the standard Wine.

### 108. What's tpshell compatibility? Do I need it?

It hands the game's protection shell stand-ins for two Windows functions it looks for (**Experimental > Anti-cheat**). If the game starts fine, leave it alone. If the anti-cheat sees it as tampering, your account could be banned. It's off on new installs, but may be on if you've used the launcher for a while.

### 109. I want to set environment variables

Type `NAME=value` separated by spaces in **Advanced > Environment variables** and press Return (for example `MTL_HUD_ENABLED=1`). Wine, the official launcher and the game all get them from the next start. **Add a suggested value** has ready-made ones.

Names Wine needs to start, like DYLD_*, WINEPREFIX and PATH, are blocked. If the game won't start, clear the field first. Don't paste values from the internet without knowing what they do.

### 110. How do I uninstall the launcher?

Just trashing the app leaves the game and Wine on your disk. Use **Advanced > Uninstall Launcher…**.

- **Remove but Keep the Game**: install again later and carry on. Saved accounts, launcher settings and shader backups are deleted.
- **Remove Everything, Including the Game**: deletes the whole data folder. There's no undo.

Screenshots stay in your Pictures folder. Your progress is on the game's servers.

## Using the launcher

### 111. The launcher keeps running after I close the window

It's in the menu bar. From there you can see the status and playtime, start the game, take screenshots, force quit and send reports. To quit for real, click the icon and pick **Quit Launcher**. If you want closing the window to quit it, turn off **General > Show icon in the menu bar**.

### 112. The launcher window disappears when the game starts

It goes down to the Dock to make room for the game and comes back when you quit. You can change that to **Quit the Launcher** or **Do Nothing** in **General > When the game ends**. With the last one the window also stays when the game starts.

### 113. How are playtime and average FPS measured?

Playtime is how long you played through this launcher and it's only stored on this Mac. Time on Windows or another Mac isn't in there. Average FPS only counts while the game window is in front and skips the title and login screens. To see FPS live, turn on **Graphics > Display > Metal HUD (shows FPS and GPU time)**.

### 114. Can I use a video as the background?

Turn on **General > Use the official site's video as the background**. It downloads the video from the official site once, keeps it on this Mac and pauses it while you play. Turn it off to go back to the official launcher's picture.

## Reports and help

### 115. How do I send a problem report?

- Press **Troubleshooting > Report a Problem…** right after it happens.
- Choose the kind of problem and write what happened, in any language.
- Press **Open an Issue on GitHub** and a filled-in page opens. Look it over and submit.
- If the report is long, a file shows up in Finder. Drag it into the launcher report field at the bottom of the page.

Don't just write “doesn't work”. Something like “worked yesterday, stuck on the warning screen since the update” with what you did gets it found much faster.

### 116. I don't have a GitHub account

Ask on [Discord](https://discord.gg/y9mxJv2ctT). Include your Mac model, macOS version, launcher version, the exact text on screen and what you already tried. You can also copy the report with **Copy** in the report window. Read it once before you post it.

### 117. Is there personal info in the report?

Emails, your user name, home folder paths and launch tokens are masked, and saved accounts are never included. Your Mac model, macOS, settings, recent logs and performance records are in it. GitHub issues are public, so read it before you submit, and never write passwords or account details. Nothing is uploaded until you send it.

### 118. When should I use the diagnostic log?

Only when the game won't start and nobody knows why, or when we ask for it. Turn on **Troubleshooting > Diagnostic log (slows the game down)**, start the game once to make the problem happen and send a report. It slows the game down and makes big logs, so turn it off afterwards.

### 119. Where are the logs?

Open **Log** on the main screen for the recent log, and press **Log Folder** there for the files. Don't post raw log files in public. **Report a Problem…** masks personal info, so that's the safer way.

### 120. Does it cost anything? How can I help?

It's free. Anyone selling it is a scam. What helps most is sharing how it runs with **It works: share my Mac's results**, sending detailed reports, or fixing translations. [CONTRIBUTING](../CONTRIBUTING.md) explains how.

### 121. I don't get any of this, just fix it for me

Honestly, then just play on a Windows PC. This is an unofficial Mac launcher with no official support, running a Windows game through Wine, so stuff will break sometimes. To fix anything we need you to tell us what happened and send **Troubleshooting > Report a Problem…**. If that's too much hassle, Windows is way easier and that's the right call.

## Still not fixed?

- Send a report with **Troubleshooting > Report a Problem…** (any language is fine).
- Ask in the [Discord community](https://discord.gg/y9mxJv2ctT).
- Known problems and other reports: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
