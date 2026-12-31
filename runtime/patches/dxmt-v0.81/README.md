dxmt fixes taken from endfield finewine (github.com/stoicswe/Endfield_FineWine, patches/dxmt at 1731f43, gpl-3).
they're made on dxmt 0060b56 (two commits before v0.81) and apply on v0.81 in file name order, before our own dxmt edits.
0020 is rebased over azur's hidden-fps patch (watch the layer only when there's a view, unwatch right at the start of release).
build-wine.sh only uses this folder when DXMT_VER is v0.81 (DXMT_VER=v0.81 ./build-wine.sh ...; default is still v0.80).

dxmt-apply-v081.py: run by cmd_prepare on the base's pinned dxmt-apply.py (written for v0.80) after its sha check.
drops what v0.81 already has (marshal loop index++, empty draw skip, metal atomic api + iomanip build fixes,
colorsync/nsscreen releases) and ports the rest: marshal guards (no divide by zero, 64-bit compare),
auto hdr constant (now in dxmt_command_constants.hpp), display description cache. the v0.81 archive has no -builtin suffix.

- 0010 tessellation quad workloads: the hull stage could write one workload past its payload
- 0011 R32G32B32 typed buffer views read three floats, not one
- 0012 a multisample count the gpu lacks (8x) falls back instead of failing the texture
- 0013 a render target bigger than the depth buffer is drawn without depth instead of keeping the old targets
- 0020 metal view refcounted per window: recreating a swap chain on the same window no longer leaves a white screen

0101-0141 are d3d11 fixes made in public after v0.81. 0101 is from 3Shain/dxmt main, the rest from the macos-patched
branch of github.com/athei/dxmt (ad4dd3b). same license as dxmt itself (LGPL 2.1 or later). every file says which commit
it is from and who made it. they need 0010-0020 before them and go in before our own dxmt edits.
- 0102-0112, 0129-0131: hangs, races and leaks (device/context teardown, queries that never finish, shared textures)
- 0113-0120, 0132-0136: bindings and pipeline state (wrong or lost draws)
- 0121-0126, 0137-0139: what airconv makes of shaders (order of texel writes, writes past the end of a buffer view)
- 0127, 0128, 0140, 0141: copies and initial data
- 0142 is ours: counts the shader cache version up, so every dx11 shader gets built once more after the update

changed while porting: 0121/0122 without the stream output checks, 0135 also for our cube sampler, 0138 keeps llvm's
compare exchange, 0139 without the pass that takes locks out of loops, 0140 without the shared write flag.

left out: 62f81b9 and 032f6f1 (swap chain resize, changes behaviour), a384137 and c457efb (extra render passes, could cost
fps), 9937871 (lock release in loops, big), d4e3f6a (WaitForVBlank, changes pacing), stream output and msaa-only fixes,
validation strictness, anything only d3d12 uses.

runtime/test/dxmt-fixes.sh <wine folder> tests what a program can see of them. the dxmt workflow builds dxmt and runs it.
