# fsrmfx: FSR frame generation -> MetalFX

`amd_fidelityfx_framegeneration_dx12.dll` replacement that keeps AMD's frame interpolation swapchain but makes the
in-between frame with MetalFX frame interpolation (D3DMetal 4's NGX frame generation feature) instead of FSR's
compute shaders.

How it gets in: off by default. With `fsr_metalfx=1`, MetalFX on, engine D3DMetal and D3DMetal 4+, `silverctl.sh`
adds `Resources/fsrmfx` to `WINEDLLPATH` and sets `amd_fidelityfx_framegeneration_dx12=b`, so Wine loads this dll
(marked as a Wine builtin) when the game's FSR loader asks for the frame generation provider. Nothing in the game
folder is changed. The game's own signed AMD dll is just not used, which the anti-cheat might notice, hence the
warning in Settings.

What it does:
- `src/glue.cpp`: the 5 `ffx*` exports, with two providers: ours for frame generation, AMD's for the swapchain.
- `src/mfx_fg.cpp`: on prepare it copies depth and motion vectors; on dispatch it calls NGX evaluate with the
  hudless/backbuffer, depth, mvecs and camera values and writes the interpolated frame. If NGX isn't there it copies
  the real frame instead (no gain, no breakage).
- `src/ngx.cpp`: loads D3DMetal's `nvngx.dll` and calls the few NGX entry points it needs (own declarations).
- `amd/`: AMD FidelityFX SDK 2.3.0 subset, MIT. Edits are marked `[silver]`.

Build: `./build.sh <outdir>` (mingw-w64), `build-app.sh` runs it.

Runs in the game on an M5 Pro (D3DMetal 4.0b4): frames are generated, but at 3600x2338 the MetalFX step costs about as much as a real frame.

Test knobs (environment, read when the game creates frame generation):
- `FSRMFX_TIMING=1`: meant to log the GPU time of the MetalFX step, but D3DMetal returns the same timestamp at both ends, so nothing is logged; use the Metal HUD GPU times instead.
- `FSRMFX_NO_REALOUT=1`: don't ask NGX for its copy of the real frame.
- `FSRMFX_NO_HUDLESS=1`: don't pass the HUD-less color.
- `FSRMFX_ASYNC=0`: don't run the MetalFX step on the swapchain's async queue (on by default: about 5% more frames on an M5 Pro, 97 vs 92 shown at the same field spot).
- `FSRMFX_VSYNC=0`: don't force vsync. The game locks vsync off while frame generation is on, so the swapchain presented unsynced with ALLOW_TEARING and the screen tore; the bridge now syncs every present to the display (which also caps shown frames at the refresh rate).
- `FSRMFX_MAX_FPS=<n>`: cap shown frames at n (launcher setting `fsr_fps`). The game locks its own frame limit while frame generation is on. Real frames are held to n/2 while a frame is inserted between each pair.
- `FSRMFX_SYNC_N=<1-4>`: sync interval for every present. silverctl sets it to refresh / cap when the cap divides the refresh rate (120 Hz: 60 -> 2, 40 -> 3, 30 -> 4) so capped frames line up with the display. With it above 1 the cap clock is skipped (the display holds the cap); `FSRMFX_CAP_CLOCK=1` keeps the clock.
- `FSRMFX_SPIN=1`: AMD's busy-loop fence waits. The bridge waits on the fence event instead, the busy loops kept two threads at ~90% of a core each.
