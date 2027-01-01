#!/usr/bin/env python3
"""Relative links in the Markdown files that lead nowhere, here and in the sub-repositories."""
import pathlib
import re
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parent.parent
LINK = re.compile(r"\]\(([^)\s]+)\)|^\[[^\]]+\]:\s+(\S+)", re.M)


def anchors(path):
    found = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        if re.match(r"#{1,6} ", line):
            text = re.sub(r"[`*]|\[([^\]]*)\]\([^)]*\)", r"\1", line.lstrip("#").strip()).lower()
            found.add(re.sub(r"[^\w\- ]", "", text).replace(" ", "-"))
    return found


listed = subprocess.run(["git", "ls-files", "--recurse-submodules", "*.md"], cwd=root, check=True,
                        capture_output=True, text=True, encoding="utf-8").stdout.splitlines()
bad = 0
for name in listed:
    page = root / name
    for match in LINK.finditer(page.read_text(encoding="utf-8")):
        link = match[1] or match[2]
        if re.match(r"[a-z]+:", link):
            continue
        path, _, anchor = link.partition("#")
        target = (page.parent / path).resolve() if path else page
        # Anchors only in our own pages: the dated notes are not edited any more.
        if not target.exists() or (anchor and target.suffix == ".md" and not name.startswith("notes/docs/")
                                   and anchor not in anchors(target)):
            print(f"{name}: {link}")
            bad += 1
print(f"{len(listed)} pages, {bad} broken links")
sys.exit(bad > 0)
