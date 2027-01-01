#!/usr/bin/env python3
"""Checks the launcher's translations (run from the repository root; CI runs it on every push).

- Every language has exactly the keys of en.lproj. ko.lproj may stay empty, because the keys are the Korean source
  strings and a missing key shows the key itself.
- Every translation uses the same format specifiers as its key (%1$@ and %@ count as the same).
- Every Korean string literal in app/*.swift has an entry, except Text(verbatim:) text, silverctl protocol values
  (PROTOCOL below) and lines marked "l10n: ignore".
- A number put straight into a text ("\\(count)") is looked up as %lld, a string as %@. When the entry says the other one the
  lookup finds nothing and the player sees Korean in every language, so both have to agree. Here only the clear cases are seen
  (Int(...), x ?? 60, a.count; String(...), Fmt...). The app build with STRICT=1 knows all types and writes the keys that the
  compiler really looks up: check-strings.py --compiled build/strings compares those one by one.
- Every Korean message template silverctl.sh prints through say/warn/die/note/progress has an entry.
- So does every Korean word silverctl.sh passes to them as an argument ("${x:-못 찾음}" or '실패'): the app translates
  arguments too, but only when they are a key.
- Every entry is still used: by a Swift literal, a silverctl.sh message template, or a value silverctl.sh prints or
  passes as a message argument (the key appears in silverctl.sh as written).
"""
import glob
import json
import os
import re
import sys

ROOT = os.getcwd()
LOC = os.path.join(ROOT, "app", "Localization")
# Values silverctl.sh prints in key=value status lines; the app compares them and never shows them as they are.
PROTOCOL = {"오류: ", "주의: ", "있음", "켜짐", "꺼짐", "내장"}
HANGUL = re.compile("[가-힣]")
SPEC = re.compile(r"%(?:(\d+)\$)?(@|lld|ld|d|lf|f|s|%)")
LINE = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$')


def unescape(s):
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), s)


def read_strings(path):
    entries, errors = {}, []
    in_comment = False
    with open(path, encoding="utf-8") as f:
        for no, raw in enumerate(f, 1):
            line = raw.strip()
            if in_comment:
                in_comment = "*/" not in line
                continue
            if not line or line.startswith("//"):
                continue
            if line.startswith("/*"):
                in_comment = "*/" not in line
                continue
            m = LINE.match(line)
            if not m:
                errors.append(f"{path}:{no}: not a \"key\" = \"value\"; line")
                continue
            k, v = unescape(m.group(1)), unescape(m.group(2))
            if k in entries:
                errors.append(f"{path}:{no}: duplicate key {k!r}")
            entries[k] = v
    return entries, errors


def specs(s):
    seq, pos = [], {}
    for m in SPEC.finditer(s):
        kind = m.group(2)
        if kind == "%":
            continue
        kind = "@" if kind == "s" else kind
        if m.group(1):
            pos[int(m.group(1))] = kind
        else:
            seq.append(kind)
    return seq if seq else [pos[k] for k in sorted(pos)]


def normalize(s):
    """Specifiers and interpolations become one placeholder, so code and keys can be compared."""
    return SPEC.sub(lambda m: "%" if m.group(2) == "%" else "\0", s)


def read_swift_string(src, i, values=None):
    """Reads a "..." literal starting after its opening quote. Interpolations \\(...) become \\0, their code goes to values."""
    buf = []
    while i < len(src):
        c = src[i]
        if c == "\\":
            nxt = src[i + 1]
            if nxt == "(":
                depth, i = 1, i + 2
                start = i
                while depth:
                    ch = src[i]
                    if ch == '"':
                        _, i = read_swift_string(src, i + 1)
                        continue
                    depth += {"(": 1, ")": -1}.get(ch, 0)
                    i += 1
                buf.append("\0")
                if values is not None:
                    values.append(src[start:i - 1])
                continue
            buf.append({"n": "\n", "t": "\t"}.get(nxt, nxt))
            i += 2
            continue
        if c == '"':
            return "".join(buf), i + 1
        buf.append(c)
        i += 1
    raise ValueError("unterminated string literal")


def swift_literals(path):
    src = open(path, encoding="utf-8").read()
    lines = src.split("\n")
    i, out = 0, []
    while i < len(src):
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = len(src) if j < 0 else j
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            i = len(src) if j < 0 else j + 2
        elif src.startswith('"""', i):
            j = src.find('"""', i + 3)
            i = len(src) if j < 0 else j + 3
        elif src[i] == '"':
            start = i
            values = []
            text, i = read_swift_string(src, i + 1, values)
            no = src.count("\n", 0, start) + 1
            verbatim = src[max(0, start - 12):start].rstrip().endswith("verbatim:")
            if HANGUL.search(text) and not verbatim and "l10n: ignore" not in lines[no - 1]:
                out.append((no, text, values))
        else:
            i += 1
    return out


def value_kind(code):
    """What an interpolated value is, where the code alone shows it: "lld" (a whole number), "@" (text) or None."""
    if re.match(r"(String\(|Fmt\.)", code):
        return "@"
    if re.match(r"U?Int(64|32)?\(", code) or re.search(r"(\?\?\s*-?\d+|\.count)$", code):
        return "lld"
    return None


def compiled_keys(folder):
    """The keys the compiler wrote down (swiftc -emit-localized-strings): one json file for each source file."""
    out = []
    for path in sorted(glob.glob(os.path.join(folder, "**", "*.stringsdata"), recursive=True)):
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        name = os.path.basename(data.get("source", path))
        out += [(name, e["key"]) for table in data.get("tables", {}).values() for e in table]
    return out


def shell_templates(path):
    """First message argument of say/warn/die/note/progress calls, as written (variables must not be in it)."""
    out = []
    # progress takes the percentage first (a number, $var or "$var"); say/warn/die/note take the message first.
    call = re.compile(r'\b(?:say|warn|die|refuse|note|progress\s+(?:"[^"]*"|[^\s"]+))\s+"((?:[^"\\]|\\.)*)"')
    for no, line in enumerate(open(path, encoding="utf-8"), 1):
        code = line.split(" # ")[0]
        for m in call.finditer(code):
            text = m.group(1)
            if HANGUL.search(text) and "l10n: ignore" not in line:
                out.append((no, text, "$" in text))
    return out


def args_end(code, i):
    """Index where the command whose arguments start at i ends: an unquoted ; | & or a ) that closes something earlier."""
    stack = []
    while i < len(code):
        c, top = code[i], stack[-1] if stack else ""
        if top == "'":
            if c == "'":
                stack.pop()
        elif c == "\\":
            i += 1
        elif c == '"':
            stack.pop() if top == '"' else stack.append('"')
        elif c == "'" and top != '"':
            stack.append("'")
        elif code[i:i + 2] in ("$(", "${"):
            stack.append(")" if code[i + 1] == "(" else "}")
            i += 1
        elif c in ")}" and c == top:
            stack.pop()
        elif not stack and c in ";|&)":
            return i
        i += 1
    return i


def shell_arguments(path):
    """Korean words given as arguments after the template of the same calls."""
    out = []
    call = re.compile(r'\b(?:say|warn|die|refuse|note|progress\s+(?:"[^"]*"|[^\s"]+))\s+"(?:[^"\\]|\\.)*"')
    word = re.compile(r""":-([^}"$]*)\}|'([^']*)'|"([^"$]*)\"""")
    for no, line in enumerate(open(path, encoding="utf-8"), 1):
        code = line.split(" # ")[0].rstrip("\n")
        for m in call.finditer(code):
            rest = code[m.end():args_end(code, m.end())]
            for w in word.finditer(rest):
                text = w.group(1) or w.group(2) or w.group(3) or ""
                if HANGUL.search(text) and "l10n: ignore" not in line:
                    out.append((no, text))
            if HANGUL.search(word.sub("", rest)):
                out.append((no, rest.strip()))   # korean mixed with a variable can never be a key
    return out


TABS = ["일반", "그래픽", "게임", "저장 공간", "문제 해결", "고급", "실험"]


def main():
    errors = []
    tables = {}
    for path in sorted(glob.glob(os.path.join(LOC, "*.lproj", "Localizable.strings"))):
        lang = os.path.basename(os.path.dirname(path))[:-len(".lproj")]
        tables[lang], errs = read_strings(path)
        errors += errs
    en = tables.get("en")
    if not en:
        sys.exit("app/Localization/en.lproj/Localizable.strings is missing or empty")
    for lang, table in tables.items():
        if lang == "ko":
            continue
        for k in sorted(set(en) - set(table)):
            errors.append(f"{lang}: missing {k!r}")
        for k in sorted(set(table) - set(en)):
            errors.append(f"{lang}: {k!r} is not in en.lproj")
        for k, v in table.items():
            if specs(k) != specs(v):
                errors.append(f"{lang}: {k!r} -> {v!r}: format specifiers differ")
            if not v.strip():
                errors.append(f"{lang}: {k!r} is empty")
            for t in TABS:   # "Settings > Graphics" in a sentence has to be what the settings window really says
                if re.search(rf"(?<!시스템 )설정 > {t}", k) and "설정" in table and f"{table['설정']} > {table[t]}" not in v:
                    errors.append(f"{lang}: {k!r}: the settings path should read {table['설정']} > {table[t]}")
            if "%s" in k:   # L10n.message looks silverctl templates up with %s turned into %@
                errors.append(f"{lang}: {k!r}: write %@ instead of %s in keys")
    known = {}
    for k in en:
        known.setdefault(normalize(k), []).append(specs(k))
    used = set()
    for path in sorted(glob.glob(os.path.join(ROOT, "app", "*.swift"))):
        for no, text, values in swift_literals(path):
            used.add(text)
            if text in PROTOCOL:
                continue
            if text not in known:
                errors.append(f"{os.path.relpath(path)}:{no}: no translation for {text!r}")
            elif not any(all(value_kind(v) in (None, want) for v, want in zip(values, kinds)) for kinds in known[text]):
                errors.append(f"{os.path.relpath(path)}:{no}: number or text? {text!r} has {known[text][0]} in the tables, the code gives "
                              f"{[value_kind(v) or '?' for v in values]}. Write String(...) around a number, or %lld in every table")
    source = ""
    for ctl in [os.path.join(ROOT, "silverctl.sh"), os.path.join(ROOT, "update-finish.sh"), *sorted(glob.glob(os.path.join(ROOT, "silverctl", "*.sh")))]:
        name = os.path.relpath(ctl, ROOT)
        source += open(ctl, encoding="utf-8").read()
        for no, text, has_var in shell_templates(ctl):
            used.add(normalize(text))
            if has_var:
                errors.append(f"{name}:{no}: put variables in arguments, not in the message: {text!r}")
            elif normalize(text) not in known:
                errors.append(f"{name}:{no}: no translation for {text!r}")
        for no, text in shell_arguments(ctl):
            if text not in en:
                errors.append(f"{name}:{no}: no translation for the argument {text!r}")
    for k in sorted(en):
        if normalize(k) not in used and k not in source:
            errors.append(f"en: {k!r} is not used anymore (remove it from every language)")
    if "--compiled" in sys.argv:
        keys = compiled_keys(sys.argv[sys.argv.index("--compiled") + 1])
        korean = [(name, k) for name, k in keys if HANGUL.search(k)]
        if len(korean) < 300:   # the app has far more: the compiler wrote nothing, or somewhere else
            errors.append(f"only {len(korean)} texts from the compiler, was the app built with STRICT=1?")
        for name, k in sorted(set(korean)):
            if k not in en:
                errors.append(f"{name}: the app looks up {k!r}, no table has exactly that")
        print(f"{len(korean)} lookups from the compiler")
    if errors:
        print("\n".join(errors))
        print(f"\n{len(errors)} problem(s)")
        sys.exit(1)
    print(f"ok: {len(en)} strings, {len(tables)} languages")


if __name__ == "__main__":
    main()
