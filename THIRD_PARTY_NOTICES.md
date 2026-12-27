# Third-party notices

Silver Palace Launcher's own code (the app in `app/`, `silverctl.sh`, the build and release scripts, the app icon and
the translations) is released under the MIT License in [LICENSE](LICENSE).

The launcher app bundles the third-party code in the first two tables. Their license texts are in the app too
(Settings > General, `Resources/licenses`). It downloads one more part when you set it up, the Silver Wine runtime, which is built from the open-source projects below and keeps their licenses.

## FSR frame generation bridge (`app/fsrmfx`, in the app as `Resources/fsrmfx`)

| Component | What it is | License | Source |
| --- | --- | --- | --- |
| AMD FidelityFX SDK 2.3.0 (API headers and the DX12 frame interpolation swapchain) | Presents the generated frames, unchanged except for a few build fixes marked `[silver]` | MIT, [app/fsrmfx/amd/LICENSE.md](app/fsrmfx/amd/LICENSE.md) | [GPUOpen-LibrariesAndSDKs/FidelityFX-SDK v2.3.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK) |
| The bridge's own code (`app/fsrmfx/src`) | Hands FSR's frame generation inputs to D3DMetal's MetalFX frame interpolation | MIT (this repository) | [app/fsrmfx](app/fsrmfx) |

No NVIDIA SDK headers are used; the few NGX calls are declared in `app/fsrmfx/src/ngx.h`.

## Windows helpers (`spwin.exe`, `spgfx.exe` and the bridge above)

| Component | What it is | License | Source |
| --- | --- | --- | --- |
| MinGW-w64 runtime | Startup code and Windows import libraries, linked into the helpers | Public domain, ZPL 2.1 and BSD-style parts, [licenses/mingw-w64-runtime.txt](licenses/mingw-w64-runtime.txt) | [mingw-w64](https://github.com/mingw-w64/mingw-w64) |
| winpthreads | Threads for the C++ runtime, linked into the bridge | MIT and BSD-style, [licenses/winpthreads.txt](licenses/winpthreads.txt) | [mingw-w64](https://github.com/mingw-w64/mingw-w64/tree/master/mingw-w64-libraries/winpthreads) |
| libgcc and libstdc++ | Compiler and C++ runtime, linked into the bridge | GNU GPL 3.0 with the GCC Runtime Library Exception | [gcc](https://gcc.gnu.org/) |

## Silver Wine runtime (`wine-spN` and `wine-spN-lite` releases)

Silver Wine is a Wine build made only for this game by `runtime/build-wine.sh`. Each archive lists its exact sources,
pinned commits, patches and checksums in `wine/SOURCES.txt`.

| Component | What it is | License | Source |
| --- | --- | --- | --- |
| Wine (CodeWeavers CrossOver 26.3.0 source) | Runs the Windows game and the official launcher | GNU LGPL 2.1 or later | [crossover-sources-26.3.0.tar.gz](https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz) |
| DXMT 0.81 (with its LLVM-based shader converter) | Direct3D 10/11 on Metal (the DXMT engine); 32-bit DLLs, nvapi64 and nvngx from its release | MIT (LLVM: Apache 2.0 with LLVM exception) | [3Shain/dxmt v0.81](https://github.com/3Shain/dxmt/tree/v0.81) |
| GMP 6.3.0 | Bundled library (`libgmp`) | GNU LGPL 3.0 or later, or GPL 2.0 or later | [gmp-6.3.0.tar.xz](https://ftp.gnu.org/gnu/gmp/gmp-6.3.0.tar.xz) |
| Nettle 3.10.1 | Bundled library (`libnettle`, `libhogweed`) | GNU LGPL 3.0 or later, or GPL 2.0 or later | [nettle-3.10.1.tar.gz](https://ftp.gnu.org/gnu/nettle/nettle-3.10.1.tar.gz) |
| GnuTLS 3.8.9 | Bundled library (`libgnutls`) | GNU LGPL 2.1 or later | [gnutls-3.8.9.tar.xz](https://www.gnupg.org/ftp/gcrypt/gnutls/v3.8/gnutls-3.8.9.tar.xz) |
| FreeType 2.13.3 | Bundled library (`libfreetype`) | FreeType License (or GPL 2.0) | [freetype-2.13.3.tar.xz](https://download.savannah.gnu.org/releases/freetype/freetype-2.13.3.tar.xz) |
| SDL 2.32.10 (since sp10) | Bundled library (`libSDL2`): lets the game use DualSense, DualShock 4, Switch Pro and other controllers through XInput | zlib License | [SDL2-2.32.10.tar.gz](https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz) |
| Endfield_FineWine patches | ACE anti-cheat support, Rosetta 2 and msync fixes, ported from dw-proton | GNU GPL 3.0 | [stoicswe/Endfield_FineWine](https://github.com/stoicswe/Endfield_FineWine) |
| Azur runtime build scripts and patches | The base build of the runtime | MIT | [SELCORE/azur-promilia-launcher](https://github.com/SELCORE/azur-promilia-launcher) |
| Silver Wine's own edits | Hidden-window frame cap, Retina refresh fix, launcher clock throttle, DXMT timestamp fix, DXMT graphics memory report for Macs with unified memory, Dock icon fix, tpshell option | MIT (this repository) | [runtime/build-wine.sh](runtime/build-wine.sh) |

Because the runtime includes patches under the GPL 3.0, a Silver Wine archive as a whole is distributed under the
**GNU GPL 3.0** (the other components' licenses allow that combination). You may copy, change and share it under that
license; the bundled libraries stay under their own licenses too.

**Source code.** The complete corresponding source of every Silver Wine release is public: the CrossOver source
archive, DXMT, and the patches at the commits named in that release's `wine/SOURCES.txt`, plus `runtime/build-wine.sh`
at the release tag, which downloads them, checks their SHA-256, applies every change and builds the same archive. If any
of those sources stops being available, open an issue in this repository and the source will be provided.

Components that the CrossOver source tree builds into Wine keep their own licenses as stated in that tree.
License texts: [GPL 3.0](https://www.gnu.org/licenses/gpl-3.0.txt), [LGPL 2.1](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.txt),
[LGPL 3.0](https://www.gnu.org/licenses/lgpl-3.0.txt), [FreeType License](https://gitlab.freedesktop.org/freetype/freetype/-/blob/master/docs/FTL.TXT),
[Apache 2.0 with LLVM exception](https://llvm.org/LICENSE.txt), [DXMT 0.81 (MIT)](https://github.com/3Shain/dxmt/blob/v0.81/LICENSE),
[SDL 2 (zlib)](https://github.com/libsdl-org/SDL/blob/release-2.32.10/LICENSE.txt).
Since sp9 every Silver Wine archive also carries these license texts in `wine/share/licenses/`.

## D3DMetal

- **D3DMetal** (Apple's Game Porting Toolkit 4.0 beta 4) is not in the app or this repository's source. The
  `d3dmetal-4.0b4` release holds the GPTK `redist` folder, unmodified, with Apple's License.rtf, shared free of charge
  as Apple's license allows (sections 2A(iii) and 2C). The launcher downloads it only after you agree to that license.
  Copyright © Apple Inc. You can also import it yourself from Apple's download.

## Not included

- **Silver Palace** and its official launcher belong to Happy Elements. This project does not ship, change or
  redistribute any of their files; the launcher drives the official launcher you install yourself. The banner art the
  app shows is read from the official launcher's files on your Mac and is not part of this repository.

This project is not affiliated with or endorsed by Happy Elements, Apple, CodeWeavers or the authors listed above.
All trademarks belong to their owners.
