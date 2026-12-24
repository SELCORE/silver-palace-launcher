"""Turns the pinned dxmt-apply.py (azur-promilia-launcher, written for DXMT v0.80) into one for v0.81.

usage: python3 -I dxmt-apply-v081.py <dxmt-apply.py>     (edits the file in place; running it again is fine)

v0.81 already has: the marshal loop's index++ (aadf0fb), empty Draw* calls (46911d7), the Metal atomic API and
<iomanip> build fixes (found as already applied), and the ColorSync and NSScreen releases (a741a3f).
Ported: the marshal guards (v0.81 skips an empty draw, but a draw with fewer vertices than one patch still
underflows, and x * instances is still 32 bits), the auto HDR constant (now in a header the Metal code shares)
and the display description cache.
"""
import sys

path = sys.argv[1]
s = open(path, encoding="utf-8").read()
mark = "# silver: for DXMT v0.81\n"
if mark in s:
    print("already for v0.81")
    sys.exit(0)


def cut(start, end, new):
    global s
    if s.count(start) != 1 or s.count(end) != 1 or s.index(start) > s.index(end):
        sys.exit("ERROR: dxmt-apply.py is not as expected at: " + start.splitlines()[0])
    a, b = s.index(start), s.index(end)
    s = s[:a] + new + s[b:]


cut("# 1. advance to the next task", "# 4.", mark + r'''patch(metal, "ts-marshal-guard (v0.81)",
      "    uint patch_count_per_instance = task.draw_arguments.x / (uint)task.control_point_count;\n"
      "    uint x = (patch_count_per_instance - 1) / task.patch_per_group + 1;\n"
      "    if ((task.draw_arguments.x * task.draw_arguments.y) == 0 ||\n"
      "        x * task.draw_arguments.y > task.max_object_threadgroups) {\n",
      "    /* azur: 3Shain/dxmt#200, for v0.81 */\n"
      "    uint patch_count_per_instance = task.control_point_count\n"
      "        ? task.draw_arguments.x / (uint)task.control_point_count : 0;\n"
      "    uint x = (patch_count_per_instance && task.patch_per_group)\n"
      "        ? (patch_count_per_instance - 1) / task.patch_per_group + 1 : 0;\n"
      "    if (!x || !task.draw_arguments.y ||\n"
      "        (ulong)x * (ulong)task.draw_arguments.y > task.max_object_threadgroups) {\n")
patch(metal, "gs-marshal-guard (v0.81)",
      "    uint x = (task.draw_arguments.x - 1) / task.vertex_count_per_warp + 1;\n"
      "    if ((task.draw_arguments.x * task.draw_arguments.y) == 0 ||\n"
      "        x * task.draw_arguments.y > task.max_object_threadgroups) {\n",
      "    /* azur: 3Shain/dxmt#200, for v0.81 */\n"
      "    uint x = (task.draw_arguments.x && task.vertex_count_per_warp)\n"
      "        ? (task.draw_arguments.x - 1) / task.vertex_count_per_warp + 1 : 0;\n"
      "    if (!x || !task.draw_arguments.y ||\n"
      "        (ulong)x * (ulong)task.draw_arguments.y > task.max_object_threadgroups) {\n")

''')
cut('patch(pres, "auto-hdr fc index",', 'patch(pres, "auto-hdr build signature",',
    r'''patch("src/dxmt/dxmt_command_constants.hpp", "auto-hdr fc index (v0.81)",
      "constexpr CONSTANT auto kPresentFCIndex_GammaEnabled = 0x105;\n",
      "constexpr CONSTANT auto kPresentFCIndex_GammaEnabled = 0x105;\n"
      "constexpr CONSTANT auto kPresentFCIndex_AutoHDR = 0x106;  /* azur auto-hdr */\n")
''')
line = '      "constexpr constant uint kPresentFCIndex_AutoHDR = 0x106;  /* azur auto-hdr */\\n"\n'
if s.count(line) != 1:
    sys.exit("ERROR: dxmt-apply.py: no Metal side of the auto HDR constant")
s = s.replace(line, "")
cut('patch(unix, "display-desc-cache release tag",', 'patch(unix, "display-desc-cache helper",',
    r'''patch(unix, "display-desc-cache release tag (v0.81)",
      "  if (data->sig != 0x205a5958)\n    return false;\n",
      "  if (data->sig != 0x205a5958) {\n    CFRelease(tag_data); /* azur display-desc-cache */\n    return false;\n  }\n")
patch(unix, "display-desc-cache (v0.81)",
      "  ColorSyncProfileRef profile = ColorSyncProfileCreateWithDisplayID(display_id);\n"
      "  ColorSyncProfileRef fallback = NULL;\n"
      "  if (!profile || !GetDisplayColorGamut(profile, desc_out)) {\n"
      "    fallback = ColorSyncProfileCreateWithName(kColorSyncGenericRGBProfile);\n"
      "    if (fallback)\n"
      "      GetDisplayColorGamut(fallback, desc_out);\n"
      "  }\n"
      "  @autoreleasepool {\n",
      "  azur_get_display_gamut(display_id, desc_out); /* azur display-desc-cache */\n"
      "  @autoreleasepool {\n")
patch(unix, "display-desc-cache no second release (v0.81)",
      "  if (profile)\n    CFRelease(profile);\n  if (fallback)\n    CFRelease(fallback);\n  return STATUS_SUCCESS;\n",
      "  return STATUS_SUCCESS; /* azur display-desc-cache: released in the helper */\n")
''')
open(path, "w", encoding="utf-8").write(s)
print("dxmt-apply.py edited for DXMT v0.81")
