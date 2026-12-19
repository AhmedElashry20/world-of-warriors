#!/usr/bin/env python3
"""Writes data/credits.json (the in-game credits screen) from CREDITS.md.

Keeps every table row and bullet of each section except "Made for this project", as
{"section": str, "items": [{"what", "who", "licence", "link"}]}; file paths in backticks
are dropped from the names (players do not need them). Run after editing CREDITS.md.
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "CREDITS.md"
OUT = ROOT / "data" / "credits.json"
SKIP = {"Made for this project"}


def plain(text: str) -> str:
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)  # markdown links -> their text
    text = re.sub(r"\s*\(`[^`]*`[^)]*\)", "", text)  # (`assets/...`, ...) asides
    text = text.replace("`", "")
    return re.sub(r"\s+", " ", text).strip()


def main() -> None:
    sections: list[dict] = []
    current = None
    for line in SRC.read_text(encoding="utf-8").splitlines():
        if line.startswith("## "):
            name = line[3:].strip()
            current = None if name in SKIP else {"section": name, "items": []}
            if current:
                sections.append(current)
            continue
        if current is None:
            continue
        if line.startswith("|") and not re.match(r"^\|[-\s|]+\|$", line):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if cells[0] in ("Asset", "Data") or len(cells) < 4:
                continue
            link = re.search(r"https?://\S+", cells[2])
            # (No address for the source itself, as "Sketchfab (downloaded by the owner ...)": the
            # author's page from the author's cell, which CC BY asks for too.)
            if link is None:
                link = re.search(r"https?://[^\s)]+", cells[1])
            current["items"].append({"what": plain(cells[0]), "who": plain(cells[1]),
                                     "licence": plain(cells[3]), "link": link.group(0) if link else ""})
        elif line.startswith("- "):
            urls = re.findall(r"https?://[^\s)]+", line)
            text = re.sub(r"\s*\(https?://[^)]*\)", "", line[2:])
            current["items"].append({"what": plain(text), "who": "", "licence": "",
                                     "link": urls[0] if urls else ""})
    sections = [s for s in sections if s["items"]]
    OUT.write_text(json.dumps(sections, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)}: {len(sections)} sections, {sum(len(s['items']) for s in sections)} items")


if __name__ == "__main__":
    main()
