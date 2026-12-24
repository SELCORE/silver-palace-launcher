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
