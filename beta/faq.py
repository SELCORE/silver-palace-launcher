#!/usr/bin/env python3
"""docs/FAQ.<lang>.md -> beta/faq.json, so the discord bot says the same as the github faq.
run from the repo root: python3 beta/faq.py [git ref, default origin/main]"""
import json, re, subprocess, sys
ref = sys.argv[1] if len(sys.argv) > 1 else "origin/main"
BLOB = "https://github.com/SELCORE/silver-palace-launcher/blob/main/"
bot = {}
for lang in "en ko ja zh-Hans zh-Hant th fr de es ru pt-BR id".split():
    md = subprocess.run(["git", "show", "%s:docs/FAQ.%s.md" % (ref, lang)], capture_output=True, check=True).stdout.decode()
    secs = []
    for part in re.split(r"(?m)^## ", md)[1:]:
        name, body = part.split("\n", 1)
        items = []
        for x in re.split(r"(?m)^### \d+\. ", body)[1:]:
            q, a = x.split("\n", 1)
            a = re.sub(r"\]\(\.\./", "](" + BLOB, a.strip())
            a = re.sub(r"\]\((?!https?:)([^)]+)\)", "](" + BLOB + r"docs/\1)", a)   # full links for discord
            items.append([q, re.sub(r"\n\n(?=- )", "\n", a)])
        if items: secs.append([name, items])   # the last section is only links
    bot[lang] = secs
    print(lang, sum(len(i) for _, i in secs), "questions,", len(secs), "sections")
if len({tuple(len(i) for _, i in s) for s in bot.values()}) != 1: sys.exit("languages don't have the same questions")
json.dump(bot, open("beta/faq.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
