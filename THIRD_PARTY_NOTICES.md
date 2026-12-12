# Third-party notices

Silver Palace Launcher's own code (the app in `app/`, `silverctl.sh`, the build and release scripts, the app icon and
the translations) is released under the MIT License in [LICENSE](LICENSE).

The launcher app itself bundles no third-party code. It downloads one more part when you set it up, the Silver Wine
runtime, which is built from the open-source projects below and keeps their licenses.

## Silver Wine runtime (`wine-spN` and `wine-spN-lite` releases)

Silver Wine is a Wine build made only for this game by `runtime/build-wine.sh`. Each archive lists its exact sources,
pinned commits, patches and checksums in `wine/SOURCES.txt`.

| Component | What it is | License | Source |
| --- | --- | --- | --- |
| Wine (CodeWeavers CrossOver 26.3.0 source) | Runs the Windows game and the official launcher | GNU LGPL 2.1 or later | [crossover-sources-26.3.0.tar.gz](https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz) |
| DXMT 0.80 (with its LLVM-based shader converter) | Direct3D 10/11 on Metal (the DXMT engine); 32-bit DLLs, nvapi64 and nvngx from its release | GNU LGPL 2.1 or later (LLVM: Apache 2.0 with LLVM exception) | [3Shain/dxmt v0.80](https://github.com/3Shain/dxmt/tree/v0.80) |
| GMP 6.3.0 | Bundled library (`libgmp`) | GNU LGPL 3.0 or later, or GPL 2.0 or later | [gmp-6.3.0.tar.xz](https://ftp.gnu.org/gnu/gmp/gmp-6.3.0.tar.xz) |
| Nettle 3.10.1 | Bundled library (`libnettle`, `libhogweed`) | GNU LGPL 3.0 or later, or GPL 2.0 or later | [nettle-3.10.1.tar.gz](https://ftp.gnu.org/gnu/nettle/nettle-3.10.1.tar.gz) |
| GnuTLS 3.8.9 | Bundled library (`libgnutls`) | GNU LGPL 2.1 or later | [gnutls-3.8.9.tar.xz](https://www.gnupg.org/ftp/gcrypt/gnutls/v3.8/gnutls-3.8.9.tar.xz) |
| FreeType 2.13.3 | Bundled library (`libfreetype`) | FreeType License (or GPL 2.0) | [freetype-2.13.3.tar.xz](https://download.savannah.gnu.org/releases/freetype/freetype-2.13.3.tar.xz) |
| Endfield_FineWine patches | ACE anti-cheat support, Rosetta 2 and msync fixes, ported from dw-proton | GNU GPL 3.0 | [stoicswe/Endfield_FineWine](https://github.com/stoicswe/Endfield_FineWine) |
| Azur runtime build scripts and patches | The base build of the runtime | MIT | [SELCORE/azur-promilia-launcher](https://github.com/SELCORE/azur-promilia-launcher) |
| Silver Wine's own edits | Hidden-window frame cap, Retina refresh fix, launcher clock throttle, DXMT timestamp fix, Dock icon fix, tpshell option | MIT (this repository) | [runtime/build-wine.sh](runtime/build-wine.sh) |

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
[Apache 2.0 with LLVM exception](https://llvm.org/LICENSE.txt).

## Not included

- **D3DMetal** (Apple's Game Porting Toolkit) is not shipped by this project. You import it yourself from Apple's
  download, under Apple's license terms.
- **Silver Palace** and its official launcher belong to Happy Elements. This project does not ship, change or
  redistribute any of their files; the launcher drives the official launcher you install yourself. The banner art the
  app shows is read from the official launcher's files on your Mac and is not part of this repository.

This project is not affiliated with or endorsed by Happy Elements, Apple, CodeWeavers or the authors listed above.
All trademarks belong to their owners.
