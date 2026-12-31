#!/usr/bin/env python3
"""Nothing gets lost when the Settings window is moved around. Runs anywhere with python3, from the repository root.

  test/settings-rows.py              CI runs this
  test/settings-rows.py --selftest   takes a row out, moves one to another tab: both have to be caught

- Every setting silverctl accepts (setting_keep in silverctl/settings.sh) has a row in Settings, or is in NO_ROW with why.
- Every setting of the app itself (@AppStorage in app/Settings.swift) is still used by a row.
- Every place the FAQ or the app sends people to ("Graphics > Graphics Engine > DirectX") is really there, in every language.
"""
import glob
import re
import sys

NO_ROW = {
    "extra_args": "only for starting the game without the official launcher, by hand",
    "game_lang": "follows the launcher's language",
    "launcher_bg": "always on, no reason to turn it off",
    "mem_guard": "protects the mac, no switch on purpose",
    "record": "numbers for the main screen, no switch on purpose",
    "start_preset": "the first setup sets it once",
    "web_gpu": "only by hand, for the in-game web page",
}
TABS = {"generalTab": "일반", "graphicsTab": "그래픽", "gameTab": "게임", "storageTab": "저장 공간", "fixTab": "문제 해결",
        "advancedTab": "고급", "experimentalTab": "실험"}
TEXT = re.compile(r'"((?:[^"\\\n]|\\.)*[가-힣A-Za-z](?:[^"\\\n]|\\.)*)"')


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def load():
    return {p: read(p) for p in glob.glob("app/*.swift") + ["silverctl/settings.sh"]}


def block(src, start):
    """From start to the } that closes its first {."""
    i = src.index("{", start)
    depth = 0
    for j in range(i, len(src)):
        depth += {"{": 1, "}": -1}.get(src[j], 0)
        if depth == 0:
            return src[start:j + 1]
    return src[start:]


def tabs(files):
    """What each tab shows: its own code and the views and helpers of ours that it uses."""
    everything = "\n".join(files[p] for p in sorted(files) if p.endswith(".swift"))
    out = {}
    for var, name in TABS.items():
        code = block(files["app/Settings.swift"], files["app/Settings.swift"].index(f"var {var}: some View"))
        for view, part in re.findall(r"\b([A-Z]\w+(?:Section|Sections|Rows|Row))\(r: r(?:, part: \.(\w+))?\)", code) + \
                [("LanguageSettingRow", "")] * ("LanguageSettingRow()" in code):
            whole = block(everything, everything.index(f"struct {view}: View"))
            code += block(whole, re.search(rf"var {part}: some View", whole).start()) if part else whole
        code = re.sub(r"FoldNote\(lines: \[.*?\]\)|notes: \[.*?\](?=\) \{)", "", code, flags=re.S)   # long explanations are no place to go to
        out[name] = code
    return out


def strings(lang):
    if lang == "ko":
        return {}
    return {k: v for k, v in re.findall(r'^"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";$', read(f"app/Localization/{lang}.lproj/Localizable.strings"), re.M)}


def plain(s):
    return re.sub(r"\s*[(（].*", "", s).strip(" …").lower()


def places(text, lang, names):
    """(tab, [rows]) of every path in the text whose first part is a tab"""
    for path in re.findall(r"\*\*([^*\n]+)\*\*", text) if lang != "app" else re.findall(r"설정 > ([^.,\"‘’\n]+?)(?:에서|로|의|를|을)[ .,]", text):
        parts = [p.strip() for p in path.split(" > ")]
        if len(parts) > 1 and parts[0] in names:
            yield names[parts[0]], parts[1:]


def check(files):
    bad = []
    settings = files["silverctl/settings.sh"]
    keep = block(settings, settings.index("setting_keep()"))
    rows = "\n".join(tabs(files).values())
    keys = {k for line in re.findall(r"^    ([a-z0-9_|]+)\)", keep, re.M) for k in line.split("|")}
    if len(keys) < 30:
        bad.append(f"only {len(keys)} settings found in setting_keep, did it change its shape?")
    for k in sorted(keys):
        if k not in NO_ROW and f'"{k}"' not in rows:
            bad.append(f"the setting {k} has no row in Settings any more")
        if k in NO_ROW and f'("{k}"' in rows:
            bad.append(f"{k} has a row now, take it out of NO_ROW")
    panel = files["app/Settings.swift"]
    for v in re.findall(r"@AppStorage\([^)]*\) var (\w+)", panel):
        if not re.search(rf"\${v}\b|(?<!var )\b{v} = ", panel):
            bad.append(f"the switch for {v} is gone from Settings")
    shown = {name: set(TEXT.findall(code)) for name, code in tabs(files).items()}
    docs = [(p, re.search(r"FAQ\.(.+)\.md", p).group(1), read(p)) for p in sorted(glob.glob("docs/FAQ.*.md"))]
    docs += [(p, "app", files[p]) for p in sorted(files) if p.endswith(".swift")]
    seen = 0
    for path, lang, text in docs:
        tr = strings("ko" if lang == "app" else lang)
        names = {tr.get(n, n): n for n in TABS.values()}
        for tab, parts in places(text, lang, names):
            seen += 1
            here = {plain(tr.get(k, k)) for k in shown[tab]}
            for p in parts:
                if plain(p) not in here:
                    bad.append(f"{path}: '{' > '.join([tr.get(tab, tab)] + parts)}': no '{p}' in that tab")
    if seen < 100:
        bad.append(f"only {seen} places found in the FAQ, did the way it writes them change?")
    return bad, seen, len(keys)


def main():
    files = load()
    bad, seen, keys = check(files)
    if "--selftest" in sys.argv:
        for what, old, new in [("a row is gone", 'r.toggle("retina")', 'r.toggle("metal_hud")'),
                               ("a switch of the app is gone", "$autoPlay)", "$hotkeys)"),
                               ("a group moved to another tab", '"그래픽 엔진"', '"엔진 고르기"')]:
            assert old in files["app/Settings.swift"], what
            broken = dict(files)
            broken["app/Settings.swift"] = files["app/Settings.swift"].replace(old, new)
            if len(check(broken)[0]) <= len(bad):
                print(f"FAIL not caught: {what}")
                return 1
            print(f"  ok   caught: {what}")
        return 0
    for b in bad:
        print(b)
    print(f"{len(bad)} problem(s)" if bad else f"ok: {keys} settings, {seen} places in the FAQ and the app")
    return 1 if bad else 0


sys.exit(main())
