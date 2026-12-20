#!/usr/bin/env python3
"""Turn the beta add-on (addon-beta/LootTrailBeta) into the official one (addon/LootTrail).

Run it when a beta is ready to become a full release:
    python3 tools/make_official_from_beta.py 1.4.0

It replaces the official add-on (addon/LootTrail, or addon/GearTrail from before the
rename) with a copy of the beta and renames everything that says "beta": the folder
and .toc, saved variables (LootTrailDB / LootTrailCharDB), slash commands (/ltrail
and /loottrail), keybinds, frame names, media paths and the text players see.
The add-on message channels stay GTrail..., so Loot Trail still talks to Gear Trail
1.4 groupmates, and the move-over code points at the old official saves
(GearTrailDB / GearTrailCharDB in the GearTrail folder). The CurseForge project ID
line in the old .toc is kept. Then it checks nothing beta-only is left over.
"""
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BETA = ROOT / "addon-beta" / "LootTrailBeta"
OUT = ROOT / "addon" / "LootTrail"
OLD = ROOT / "addon" / "GearTrail"   # the official add-on before the rename

NOTES = ("Turns a class guide's gear list into a to-do list in your quest log, with the next "
         "quest to pick up for each piece of gear. The full guide in game, the Loot Trail window "
         "(your gear path, friends, your group's dungeon and quest plans) and co-op sharing with "
         "your group. Every guide from the website is built in.")

# Exact edits first (file, old, new), then the general renames.
EXACT = [

    ("Window.lua", '(short and "(no beta)" or "(no Loot Trail beta yet)")',
                   '(short and "(needs 1.4)" or "(needs Loot Trail 1.4)")'),
    ("Window.lua", "with the long note for groupmates without the beta",
                   "with the long note for groupmates without Gear Trail 1.4"),
]
RENAMES = [
    # The old add-on's saves that Loot Trail copies over: the official ones.
    ("GearTrailBetaCharDB", "GearTrailCharDB"),
    ("GearTrailBetaDB", "GearTrailDB"),
    ('"GearTrailBeta"', '"GearTrail"'),
    ("Loot Trail (Beta)", "Loot Trail"),
    ("LOOT TRAIL (BETA)", "LOOT TRAIL"),
    ("Loot Trail Beta", "Loot Trail"),
    ("Loot Trail beta", "Loot Trail"),
    ("LOOTTRAILBETA", "LOOTTRAIL"),
    ("LootTrailBeta", "LootTrail"),
    ("GTrailBeta", "GTrail"),
    ("/loottrailbeta", "/loottrail"),
    ("/ltbeta", "/ltrail"),
]
# The guard that keeps the beta off while the official add-on is on.
GUARD = re.compile(r"-- The beta stays switched off while the official Loot Trail is on.*?\nend\n\n", re.S)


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
    old_toc = OUT / "LootTrail.toc"
    src_toc = old_toc if old_toc.exists() else OLD / "GearTrail.toc"
    keep = [l for l in src_toc.read_text(encoding="utf-8").splitlines()
            if l.startswith("## X-Curse-Project-ID:")] if src_toc.exists() else []

    # The official README.txt is written for players by hand; keep it.
    readme = OUT / "README.txt"
    old_readme = readme if readme.exists() else OLD / "README.txt"
    readme_text = old_readme.read_text(encoding="utf-8").replace("Gear Trail", "Loot Trail") if old_readme.exists() else None

    for d in (OUT, OLD):
        if d.exists():
            shutil.rmtree(d)
    shutil.copytree(BETA, OUT)
    (OUT / "LootTrailBeta.toc").rename(old_toc)
    if readme_text is not None:
        readme.write_text(readme_text, encoding="utf-8")

    for p in OUT.rglob("*"):
        if p.suffix in (".lua", ".xml"):
            p.write_text(convert(p.read_text(encoding="utf-8"), p.name), encoding="utf-8")

    toc = []
    for line in old_toc.read_text(encoding="utf-8").splitlines():
        if line.startswith("## Title:"):
            line = "## Title: Loot Trail"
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
            if re.search(r"LootTrailBeta|GearTrailBeta|GTrailBeta|ltbeta|LOOTTRAILBETA|\(Beta\)", line):
                left.append(f"{p.name}:{i}: {line.strip()}")
    if left:
        print("Beta names still in the official add-on:\n" + "\n".join(left))
        sys.exit(1)
    print(f"addon/LootTrail is now Loot Trail {version}, made from {BETA.name}.")


if __name__ == "__main__":
    main()
