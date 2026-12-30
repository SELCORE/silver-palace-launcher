#!/usr/bin/env python3
"""Lints for mistakes that already happened more than once here. Runs anywhere with python3, no mac needed.

  test/lint.py                 every tracked script and source file (CI runs this)
  test/lint.py <file> ...      only these
  test/lint.py --known         take fixed lines out of test/lint-known.txt (it never adds one)
  test/lint.py --selftest      every rule has to catch its own bad line and leave the good one alone

A finding means: fix the line. When a line really is fine, put  # lint: ok <rule> <why>  at its end.
Old lines that are not fixed yet are in test/lint-known.txt. That file may only get shorter: an entry that no longer
matches anything is an error too.
"""
import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KNOWN = os.path.join(ROOT, "test", "lint-known.txt")
HANGUL = re.compile("[가-힣]")

WHY = {
    "silent-exit": "with set -e + pipefail this assignment stops the whole script, without a message, when a command in it "
                   "fails (find on a file that just vanished) or is cut off by head. add || true inside the $( )",
    "half-file": "use write_file / write_from. a direct > leaves half a file on a full disk, a command that reads the file at "
                 "that moment gets an empty one, and a fixed .tmp name lets two runs at once mix their files",
    "pipe-to-write_file": "if the command before the pipe dies, write_file still gets half a text and keeps it. use "
                          "write_from <file> <command>",
    "bash-3.2": "does not work in the mac's /bin/bash 3.2 (or its seq): use a while read loop, tr, for ((i = 0; ...)), or (a) in a case "
                "inside $( )",
    "not-on-mac": "a stock mac doesn't have this command, so the line fails there with 127 while linux ci is green. for a time limit "
                  "use timed in silverctl, perl -e 'alarm 60; exec @ARGV' <command> in a test. shasum -a 256, sysctl -n hw.ncpu",
    "kill-by-name": "hits other people's processes too (another wine, the beta next to the stable app). use the pids this "
                    "launcher checked itself (pid_ours, wine_pids_lsof)",
    "untranslated": "the app shows this line as it is, in korean, to everyone. use note/say/warn/die and add the text to "
                    "app/Localization",
    "app-reads-text": "the app gets this line translated, or not at all, so it never matches. print a key=value line with echo in "
                      "silverctl.sh and read that",
    "no-such-function": "silverctl.sh calls a helper that isn't defined anywhere in it (renamed or removed in a merge?). it only "
                        "fails when that line runs",
    "visible-app": "macOS lists every app it finds in a normal folder, so each clone puts one more launcher into Spotlight. built "
                   "apps belong in build/app.noindex/",
    "home-path": "this repo is public: use $HOME, or /Users/you in an example",
    "endless-wait": "waits forever when one Wine program hangs, and the install or repair stops right there. use wine_settle, wine_end "
                    "or wineboot_run",
    "kill-by-number": "after a restart the number in a pid file can belong to any other program. use pid_file_kill <file> <command>",
    "name-in-arguments": "pgrep -f also finds a shell or an editor that only has this name in its arguments. use game_up, game_pid, "
                         "launcher_pids, or put $EXE_AT in front",
    "half-merge": "a merge conflict was committed as it was. pick a side and take the markers out",
    "same-name-twice": "the later function replaces the earlier one without a word, and every caller of the earlier one gets "
                       "the other one's answer. pick another name",
    "long-file": "app/Launcher.swift once grew to 4291 lines with every screen in it. give the new screen or subject its own file "
                 "in app/ (the build takes app/*.swift, nothing to register)",
}

# files that must never be half written: settings and records the launcher or the game reads back
STATE = r'(?:\$\{?(?:SETTINGS|APPLIED|EXES_HISTORY|FPS_HISTORY|SETUP_LOG|DL_SAMPLE|DL_APPLY|LIVE_FILE)\}?|[^"\s]*(?:exes\.conf|\.ini|\.reg|Common\.json))'
BASH32 = [
    r"\b(?:mapfile|readarray)\b",
    r"\b(?:declare|local|typeset)\s+-[a-zA-Z]*[An]\b",
    r"\$\{[A-Za-z_]\w*(?:\[[^]]*\])?(?:,,?|\^\^?|@[QEPAa])",
    r"&>>|\|&(?=\s)",
    r"(?:\bsource|(?:^|[;&]\s*)\.)\s+<\(",
    r"\{\d*,(?:25[6-9]|2[6-9]\d|[3-9]\d\d|\d{4,})\}",      # regex repeats stop at 255 there
    r"\bseq\s+(?:\"?\$|0\s)",                              # seq 0 prints 1 0
    r"\bwait\s+-n\b",
    r"\b(?:EPOCHSECONDS|EPOCHREALTIME)\b",
    r"bash\s+-c\s+[^\n]*BASH_SOURCE",
    r"\$\((?:[^()]|\$\([^()]*\))*?\bcase\s[^\n]*?\sin\s+(?=[^\s(])",   # $(case x in a) ...) ends at that ), $(case x in (a) ...) is fine
]
NOT_ON_MAC = r"(?:^[ \t]*|[;&|({]\s*|\b(?:then|else|do|env)\s+)(?:g?timeout|nproc|sha256sum|setsid|tac|shuf|numfmt)(?=[ \t]+[^)\s=|])|\$\(nproc\)"
EARLY = re.compile(r"\|\s*(?:LC_ALL=C\s+)?(?:head\b|grep\s+-\w*[qm]|sed\s+-n\s+\S*\d+q|awk\b(?!.*\bEND\b).*\bexit\b)", re.S)


def code_only(text):
    """The text with comments blanked out. Quotes, $( ) and heredocs are followed just far enough for that."""
    out, i, stack, n = [], 0, [], len(text)
    heredocs = []
    while i < n:
        c = text[i]
        top = stack[-1] if stack else ""
        if top == "'":
            if c == "'":
                stack.pop()
        elif c == "\\":
            out.append(text[i:i + 2])
            i += 2
            continue
        elif top == '"':
            if c == '"':
                stack.pop()
            elif text.startswith("$(", i):
                stack.append(")")
                out.append("$(")
                i += 2
                continue
        else:
            m = re.match(r"<<-?\s*(['\"]?)(\w+)\1", text[i:]) if c == "<" and text[i - 1] != "<" else None
            if m and not text.startswith("<<<", i):
                heredocs.append(m.group(2))
                out.append(m.group(0))
                i += m.end()
                continue
            if c == "#" and (i == 0 or text[i - 1] in " \t\n;("):
                j = text.find("\n", i)
                j = n if j < 0 else j
                out.append(" " * (j - i))
                i = j
                continue
            if c == "\n" and heredocs:
                out.append(c)
                i += 1
                while heredocs:
                    end = re.compile(r"^\t*" + heredocs.pop(0) + r"$", re.M).search(text, i)
                    stop = end.end() if end else n
                    out.append(re.sub(r"[^\n]", " ", text[i:stop]))
                    i = stop
                continue
            if c in "'\"":
                stack.append(c)
            elif c == "(":
                stack.append(")")
            elif c == ")" and top == ")":
                stack.pop()
        out.append(c)
        i += 1
    return "".join(out)


def close_paren(code, i):
    """Index of the ) that closes the $( whose inside starts at i."""
    stack = [")"]
    while i < len(code):
        c, top = code[i], stack[-1]
        if top == "'":
            if c == "'":
                stack.pop()
        elif c == "\\":
            i += 1
        elif top == '"':
            if c == '"':
                stack.pop()
            elif code.startswith("$(", i):
                stack.append(")")
                i += 1
        elif c in "'\"":
            stack.append(c)
        elif c == "(":
            stack.append(")")
        elif c == ")":
            stack.pop()
            if not stack:
                return i
        i += 1
    return len(code)


def silent_exits(code):
    for m in re.finditer(r'(?:(?<=[;&|({\n])|(?<=[;&|({\n]\s)|(?<=\s))([A-Za-z_]\w*)=("?)\$\((?!\()', code):
        start = code.rfind("\n", 0, m.start()) + 1
        before = code[start:m.start()]
        if before.count('"') % 2 or re.search(r"\b(?:local|export|readonly)\s[^;]*$", before):
            continue    # inside a string, or a declaration that hides the exit code anyway
        end = close_paren(code, m.end())
        body, after = code[m.end():end], code[end + 1:end + 8]
        if "||" in body or re.match(r'"?\s*(?:\|\||&&|\\\n)', after) or re.search(r"\b(?:if|elif|while|until)\s+!?\s*$", before):
            continue
        if EARLY.search(body) or re.search(r"\bfind\s", body) or ("2>/dev/null" in body and "|" in body):
            yield m.start()


def is_ctl(path):
    """silverctl.sh or one of its parts in silverctl/."""
    return os.path.basename(path) == "silverctl.sh" or os.path.basename(os.path.dirname(os.path.abspath(path))) == "silverctl"


def functions(code):
    return set(re.findall(r"(?:^|[;{\s])([A-Za-z_]\w*)\(\)", code))


def scan(path, text, elsewhere=frozenset()):
    """(line number, rule) for every finding. elsewhere: functions the other parts of silverctl define."""
    code, found = code_only(text) if path.endswith(".sh") else "", set()

    def add(pos, rule):
        found.add((code.count("\n", 0, pos) + 1, rule))

    ctl = is_ctl(path)
    names = set(elsewhere)
    for m in re.finditer(r"^([A-Za-z_]\w*)\(\)[ \t]*\{", code, re.M):
        if m.group(1) in names:
            add(m.start(), "same-name-twice")
        names.add(m.group(1))
    if ctl or re.search(r"^set -\w*e\w*o pipefail", code, re.M):
        for pos in silent_exits(code):
            add(pos, "silent-exit")
    for pat in BASH32:
        for m in re.finditer(pat, code, re.M):
            add(m.start(), "bash-3.2")
    for m in re.finditer(NOT_ON_MAC, code, re.M):
        add(m.end(), "not-on-mac")
    if ctl:
        for m in re.finditer(r'(?<![0-9&>])>\s*"' + STATE + r'"', code):
            if re.search(r"\[ -f [^]]*\] \|\| :\s*$", code[max(0, m.start() - 60):m.start()]):
                continue    # [ -f "$f" ] || : > "$f" only makes a missing file
            add(m.start(), "half-file")
        for m in re.finditer(r'(?<![0-9&>])>\s*"[^"\n]*\.(?:tmp|new)"', code):
            add(m.start(), "half-file")
        for m in re.finditer(r"([^\n|]*)\|\s*write_file\b", code):
            producer = re.sub(r"\"(?:[^\"\\]|\\.|\"(?=[^;|&]*\)))*\"|'[^']*'", "", m.group(1)).split("&& ")[-1].strip()
            if not re.match(r"(?:.*[;(]\s*|)(?:echo|printf)\b[^;]*$|.*\}$", producer):
                add(m.end() - 1, "pipe-to-write_file")
        defined = functions(code) | set(elsewhere)
        for m in re.finditer(r"(?:^[ \t]*|\$\(\s*|&& |\|\| |\| |; |\{ |! |\b(?:then|else|do) )([a-z]\w*_\w+)(?=[ \t]+[^)\s=|]|[;\n]|(\)))", code, re.M):
            if m.group(2) and not re.search(r"\$\(\s*$", code[max(0, m.start(1) - 9):m.start(1)]):
                continue    # name) is a case pattern
            if m.group(1) not in defined and m.group(1) not in ("sw_vers", "system_profiler"):
                add(m.start(1), "no-such-function")
        for m in re.finditer(r"\bwserver\s+-w\b|\bw\s+wineboot\b", code):
            add(m.start(), "endless-wait")
        for m in re.finditer(r"\bpgrep\s+-\w*f\s+['\"]\(?SilverPalace", code):
            add(m.start(), "name-in-arguments")
        for m in re.finditer(r"\bkill\s+(?:-\w+\s+)?\"?\$\((?:cat\b|<)", code):
            add(m.start(), "kill-by-number")
        for m in re.finditer(r"(?:^|[;&|({\s])(?:pkill|killall)\s", code):
            add(m.end() - 1, "kill-by-name")
        for no, line in enumerate(code.split("\n"), 1):
            if re.match(r"\s*(?:say|warn|die|note|progress)\(\)", line):
                continue
            for m in re.finditer(r"""(?:^\s*|[;&|{)]\s*|\b(?:then|else|do)\s+)(?:echo|printf)\s+(?:"((?:[^"\\]|\\.)*)"|'([^']*)')(\s*>\s*")?""", line):
                shown = m.group(1) or m.group(2) or ""
                # key=value lines are read by the app, not shown. > "file" is not output
                if HANGUL.search(shown) and not re.match(r"[a-z0-9_]+=", shown) and not m.group(3):
                    found.add((no, "untranslated"))
    for m in re.finditer(r"/Users/(?!runner\b|USER\b|you\b|Shared\b)[A-Za-z]\w*", text):
        found.add((text.count("\n", 0, m.start()) + 1, "home-path"))
    for m in re.finditer(r"^(?:<{7}|>{7}) ", text, re.M):
        found.add((text.count("\n", 0, m.start()) + 1, "half-merge"))
    for m in re.finditer(r"\bbuild/(?!app\.noindex/)[^/\n]*\.app\b", text):
        found.add((text.count("\n", 0, m.start()) + 1, "visible-app"))
    return sorted(found)


def app_reads(swift, ctl):
    """(line number, rule) where the app looks for a line that silverctl.sh doesn't print that way."""
    texts = re.findall(r'\bnote\s+"([^"%$]*)', ctl)
    found = set()
    for m in re.finditer(r'\.(?:hasPrefix|contains)\("([^"\\]+)"\)', swift):
        lit = m.group(1)
        key = re.fullmatch(r"([a-z][a-z0-9_-]*=).*", lit)
        if any(t.startswith(lit) for t in texts if len(lit) > 1) or (key and key.group(1) not in ctl):
            found.add((swift.count("\n", 0, m.start()) + 1, "app-reads-text"))
    return sorted(found)


LONG = 1000
LONG_OLD = {"app/Features.swift": 1363}   # may only shrink: lower the number after taking something out


def long_file(rel, text):
    """(line number, rule) for a swift file of the app that is longer than it may be."""
    most = LONG_OLD.get(rel, LONG)
    return [(most + 1, "long-file")] if re.fullmatch(r"app/[^/]+\.swift", rel) and text.count("\n") > most else []


def tracked():
    out = subprocess.run(["git", "ls-files", "*.sh", "*.swift", "*.c", "*.m", "*.py", "*.js", "*.mjs", "*.yml", "*.md", "*.json"], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    return [os.path.join(ROOT, p) for p in out.split()]


HEAD = "set -euo pipefail\n"
SELFTEST = {   # rule: (lines that must be caught, lines that must not)
    "silent-exit": (['x="$(find "$d" -name a | head -1)"', 'n="$(find "$d" | wc -l)"', 'if a; then x="$(ls -t 2>/dev/null | head -1)"; fi',
                     'x="$(ps ax | awk \'{print $1; exit}\')"', 'x="$(find "$d" \\\n  -name a | sort)"'],
                    ['x="$(find "$d" | head -1 || true)"', 'x="$(find "$d")" || x=""', 'local x="$(find "$d" | head -1)"',
                     'echo "a=$(find "$d" | head -1)"', '# x="$(find "$d" | head -1)"', "echo 'x=$(find . | head -1)'"]),
    "half-file": (['echo a > "$SETTINGS"', 'echo "$now $b" > "$DL_SAMPLE"', '{ echo a; } > "$APP_HOME/exes.conf"', 'sed s/a/b/ "$f" > "$f.tmp" && mv "$f.tmp" "$f"'],
                  ['[ -f "$d/Engine.ini" ] || : > "$d/Engine.ini"', 'echo a >> "$SETUP_LOG"', 'echo a > "$f.tmp.$$"', 'echo a 2> "$f.tmp"']),
    "pipe-to-write_file": (['tail -n 9 "$f" | write_file "$f"', 'if a; then sed x "$f" | write_file "$f"; fi'],
                           ['echo a | write_file "$f"', '{ echo a; echo b; } | write_file "$f"', 'x && echo "$(b; c)" | write_file "$f"']),
    "bash-3.2": (['mapfile -t a < f', 'declare -A m', 'echo "${x,,}"', '. <(echo a)', '[[ $x =~ ^a{8,3000}$ ]]', 'for i in $(seq "$n"); do :; done', 'a &>> f',
                  'x="$(case "$(b c)" in *a*) echo y ;; esac)"'],
                 ['done < <(list)', 'for i in $(seq 20); do :; done', '[[ $x =~ ^a{1,255}$ ]]', 'echo "${x:-a}"', '# mapfile',
                  'x="$(case "$y" in (*a*) echo y ;; esac)"', 'case "$(b)" in a) c ;; esac']),
    "not-on-mac": (['t0=1; timeout 60 /bin/bash x', 'n="$(nproc)"', 'if a; then sha256sum f; fi'],
                   ['timed 60 a', 'timeout=5', 'a --timeout 5', "R='(crash|timeout|hang)|(a|timeout)'", "perl -e 'alarm 60; exec @ARGV' a", 'shasum -a 256 f']),
    "kill-by-name": (['pkill -f SilverPalace', 'a || killall wineserver'], ['pgrep -f a', 'kill "$pid"']),
    "endless-wait": (['wserver -w 2>/dev/null || true', 'WINEDEBUG=-all w wineboot -u'], ['wine_settle', 'wineboot_run -u', 'wserver -k']),
    "name-in-arguments": (["p=$(pgrep -f 'SilverPalaceClient\\.exe')"], ['pgrep -f "$GAME_PAT"', "pgrep -f \"$EXE_AT\"'SilverPalaceClient\\.exe'"]),
    "kill-by-number": (['kill "$(cat "$KEEPER_PID")" 2>/dev/null', 'kill -9 $(cat "$f")'], ['pid_file_kill "$KEEPER_PID" launcher-keeper', 'kill "$pid"']),
    "untranslated": (['  echo "안녕"', 'a && { echo "끝 $x"; }', 'x) printf \'안녕\\n\' ;;'],
                     ['note "안녕"', 'echo "runtime=없음"', 'echo "받기 끝" > "$f"', 'echo hi  # 안녕']),
    "no-such-function": (['b="$(old_kb "$d")"', 'if a; then old_stop; fi', 'old_note "x" || true'],
                         ['new_kb() { du "$1"; }\nb="$(new_kb "$d")"', 'x="$(sw_vers -productVersion)"', 'case "$k" in dx_a|dx_b) c ;; esac', 'my_x=1 b']),
    "visible-app": (['APP="bui' + 'ld/$NAME.app"', "open 'bui" + "ld/Silver Palace Launcher.app'"],
                    ['APP="build/app.noindex/$NAME.app"', 'ZIP="build/${NAME// /}.zip"', "./build-app.sh"]),
    "home-path": (["cd /Users/" + "somebody/x"], ["cd /Users/you/x", 'cd "$HOME"', "/Users/runner/work"]),
    "half-merge": (['<<<<<<< HEAD', '>>>>>>> origin/main'], ['cat <<< "$x"', 'a >> b']),
    "same-name-twice": (['yes_no() { echo y; }\nother() { :; }\nyes_no() { echo 1; }'], ['yes_no() { echo y; }\nyes_no_2() { echo 1; }', 'yes_no() { echo y; }\nx="$(yes_no)"']),
}


READS = (['l.hasPrefix("Wine: ")', 'out.contains("gone=")'], ['l.hasPrefix("name=")', 'l.hasPrefix("==> ")'])   # app-reads-text


LENGTHS = [("app/New.swift", LONG + 1, True), ("app/New.swift", LONG, False), ("app/Features.swift", LONG_OLD["app/Features.swift"] + 1, True),
           ("app/Features.swift", LONG_OLD["app/Features.swift"], False), ("test/new.swift", LONG + 1, False)]   # long-file


def selftest():
    bad = 0
    for want, samples in zip((True, False), READS):
        for sample in samples:
            if bool(app_reads(sample, 'note "Wine: %s" "$n"\necho "name=$n"')) != want:
                bad += 1
                print(f"[app-reads-text] should {'be caught' if want else 'be fine'}: {sample}")
    for rel, n, want in LENGTHS:
        if bool(long_file(rel, "x\n" * n)) != want:
            bad += 1
            print(f"[long-file] should {'be caught' if want else 'be fine'}: {rel} with {n} lines")
    for rule, (catch, leave) in SELFTEST.items():
        for want, samples in ((True, catch), (False, leave)):
            for sample in samples:
                if (rule in {r for _, r in scan("silverctl.sh", HEAD + sample + "\n")}) != want:
                    bad += 1
                    print(f"[{rule}] should {'be caught' if want else 'be fine'}: {sample}")
    print(f"selftest: {sum(len(a) + len(b) for a, b in [*SELFTEST.values(), READS]) + len(LENGTHS)} samples, {bad} wrong")
    return 1 if bad or {*SELFTEST, "app-reads-text", "long-file"} != set(WHY) else 0


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    write = argv == ["--known"]
    files = tracked() if write or not argv else argv
    known = {}
    if (write or not argv) and os.path.exists(KNOWN):
        for line in open(KNOWN, encoding="utf-8"):
            if line.strip() and not line.startswith("#"):
                known[line.rstrip("\n")] = known.get(line.rstrip("\n"), 0) + 1
    old, errors = [], []
    parts = {p: open(p, encoding="utf-8").read() for p in [os.path.join(ROOT, "silverctl.sh"), *sorted(glob.glob(os.path.join(ROOT, "silverctl", "*.sh")))]}
    ctl = "\n".join(parts.values())
    defined = {p: functions(code_only(t)) for p, t in parts.items()}
    for path in files:
        text = open(path, encoding="utf-8").read()
        lines, rel = text.split("\n"), os.path.relpath(path, ROOT)
        others = set().union(*(d for p, d in defined.items() if p != os.path.abspath(path))) if is_ctl(path) else set()
        for no, rule in scan(path, text, others) + (app_reads(text, ctl) if path.endswith(".swift") else []) + long_file(rel, text):
            line = lines[no - 1].strip()
            if re.search(r"# lint: ok " + re.escape(rule) + r" \S", line):
                continue
            key = f"{rule}\t{rel}\t{line}"
            if known.get(key):
                known[key] -= 1
                old.append(key)
            else:
                errors.append(f"{rel}:{no}: [{rule}] {line[:150]}\n    {WHY[rule]}")
    if write:
        gone = sum(known.values())
        with open(KNOWN, "w", encoding="utf-8") as f:
            f.write("# old findings of test/lint.py that are not fixed yet: rule, file, line. this list only gets shorter\n")
            f.writelines(k + "\n" for k in sorted(old))
        print(f"{gone} fixed lines taken out, {len(old)} left")
        return 0
    errors += [f"test/lint-known.txt: fixed or changed, take it out: {k}" for k, n in known.items() for _ in range(n)]
    print("\n".join(errors) if errors else f"ok: {len(files)} files, {len(old)} old findings left")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
