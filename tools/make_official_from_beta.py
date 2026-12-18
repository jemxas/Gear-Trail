#!/usr/bin/env python3
"""Turn the beta add-on (addon-beta/GearTrailBeta) into the official one (addon/GearTrail).

Run it when a beta is ready to become a full release:
    python3 tools/make_official_from_beta.py 1.4.0

It replaces addon/GearTrail with a copy of the beta and renames everything that
says "beta": the folder and .toc, saved variables (GearTrailDB / GearTrailCharDB,
the same ones 1.3.x used, so players keep their codes), slash commands
(/gtrail and /geartrail), keybinds, frame names, the add-on message channels
(GTrail...), media paths and the text players see. The CurseForge project ID line
in the old .toc is kept. Then it checks nothing beta-only is left over.
"""
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BETA = ROOT / "addon-beta" / "GearTrailBeta"
OUT = ROOT / "addon" / "GearTrail"

NOTES = ("Turns a class guide's gear list into a to-do list in your quest log, with the next "
         "quest to pick up for each piece of gear. The full guide in game, the Gear Trail window "
         "(your gear path, friends, your group's dungeon and quest plans) and co-op sharing with "
         "your group. Every guide from the website is built in.")

# Exact edits first (file, old, new), then the general renames.
EXACT = [

    ("Window.lua", '(short and "(no beta)" or "(no Gear Trail beta yet)")',
                   '(short and "(needs 1.4)" or "(needs Gear Trail 1.4)")'),
    ("Window.lua", "with the long note for groupmates without the beta",
                   "with the long note for groupmates without Gear Trail 1.4"),
]
RENAMES = [
    ("Gear Trail (Beta)", "Gear Trail"),
    ("GEAR TRAIL (BETA)", "GEAR TRAIL"),
    ("Gear Trail Beta", "Gear Trail"),
    ("Gear Trail beta", "Gear Trail"),
    ("GEARTRAILBETA", "GEARTRAIL"),
    ("GearTrailBeta", "GearTrail"),
    ("GTrailBeta", "GTrail"),
    ("/geartrailbeta", "/geartrail"),
    ("/gtbeta", "/gtrail"),
]
# The guard that keeps the beta off while the official add-on is on.
GUARD = re.compile(r"-- The beta stays switched off while the official Gear Trail is on.*?\nend\n\n", re.S)


def convert(text, name):
    for f, old, new in EXACT:
        if f == name:
            if old not in text:
                sys.exit(f"{name}: expected text not found: {old}")
            text = text.replace(old, new)
    if name == "Data.lua":
        text, n = GUARD.subn("", text)
        if n != 1:
            sys.exit("Data.lua: couldn't find the beta-off guard")
    for old, new in RENAMES:
        text = text.replace(old, new)
    return text


def main():
    if len(sys.argv) != 2 or not re.fullmatch(r"\d+\.\d+\.\d+", sys.argv[1]):
        sys.exit("usage: make_official_from_beta.py X.Y.Z")
    version = sys.argv[1]
    old_toc = OUT / "GearTrail.toc"
    keep = [l for l in old_toc.read_text(encoding="utf-8").splitlines()
            if l.startswith("## X-Curse-Project-ID:")] if old_toc.exists() else []

    # The official README.txt is written for players by hand; keep it.
    readme = OUT / "README.txt"
    readme_text = readme.read_text(encoding="utf-8") if readme.exists() else None

    if OUT.exists():
        shutil.rmtree(OUT)
    shutil.copytree(BETA, OUT)
    (OUT / "GearTrailBeta.toc").rename(old_toc)
    if readme_text is not None:
        readme.write_text(readme_text, encoding="utf-8")

    for p in OUT.rglob("*"):
        if p.suffix in (".lua", ".xml"):
            p.write_text(convert(p.read_text(encoding="utf-8"), p.name), encoding="utf-8")

    toc = []
    for line in old_toc.read_text(encoding="utf-8").splitlines():
        if line.startswith("## Title:"):
            line = "## Title: Gear Trail"
        elif line.startswith("## Notes:"):
            line = "## Notes: " + NOTES
        elif line.startswith("## Version:"):
            line = "## Version: " + version
            toc.append(line)
            toc.extend(keep)
            continue
        toc.append(convert(line, "toc"))
    old_toc.write_text("\n".join(toc) + "\n", encoding="utf-8")

    # Nothing beta-only left in code players run or see.
    left = []
    for p in sorted(OUT.rglob("*")):
        if p.suffix not in (".lua", ".xml", ".toc") or p.name == "Guides.lua":
            continue
        for i, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            if re.search(r"GearTrailBeta|GTrailBeta|gtbeta|GEARTRAILBETA|\(Beta\)", line):
                left.append(f"{p.name}:{i}: {line.strip()}")
    if left:
        print("Beta names still in the official add-on:\n" + "\n".join(left))
        sys.exit(1)
    print(f"addon/GearTrail is now Gear Trail {version}, made from {BETA.name}.")


if __name__ == "__main__":
    main()
