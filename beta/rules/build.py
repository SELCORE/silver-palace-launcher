#!/usr/bin/env python3
# beta/rules/<lang>.md -> beta/rules.json (the worker imports it). a line "===" splits a language into two embeds.
# run after editing any rules file, then beta/discord.sh update (the post in the rules channel is edited in place).
import json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
langs = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "de", "fr", "es", "pt-BR", "ru", "th", "id"]
out = {}
for l in langs:
    parts = [p.strip() for p in open(os.path.join(here, l + ".md"), encoding="utf-8").read().split("\n===\n")]
    if any(len(p) > 4000 for p in parts) or sum(map(len, parts)) > 5700:
        sys.exit(f"{l}: too long for discord embeds")
    out[l] = parts
json.dump(out, open(os.path.join(here, "..", "rules.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("rules.json:", " ".join(f"{l}={sum(map(len, p))}" for l, p in out.items()))
