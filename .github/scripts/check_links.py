"""Fail if any relative link in a Markdown file points to a file that does not exist."""
import pathlib
import re
import sys
import urllib.parse

bad = 0
for md in sorted(pathlib.Path(".").rglob("*.md")):
    if ".git" in md.parts:
        continue
    text = re.sub(r"<!--.*?-->", "", md.read_text(encoding="utf-8", errors="ignore"), flags=re.S)
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    for target in re.findall(r"\]\(([^)\s]+)\)", text):
        if re.match(r"^(https?:|mailto:|#)", target):
            continue
        path = urllib.parse.unquote(target.split("#")[0].split("?")[0])
        if path and not (md.parent / path).exists():
            print(f"BROKEN  {md}: {target}")
            bad += 1
print(f"{bad} broken relative links")
sys.exit(1 if bad else 0)
