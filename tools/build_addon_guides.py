"""Write every website guide into the add-ons as Guides.lua.

It goes into each add-on folder whose .toc lists Guides.lua: the beta now,
and the official add-on once its .toc lists it too.

With the guides inside the add-on, groupmates on the same guide only send its
name and their progress, not the whole guide. Each guide's full code (gt2,
the one players paste with /gtbeta) goes in as-is; the add-on reads and
fingerprints them itself, so nothing here has to match its reading rules.

Run by the "Bundle guides into the add-on" workflow when a guide changes.
"""
import json, pathlib, sys

repo = pathlib.Path(__file__).resolve().parent.parent
targets = []
for toc in sorted(list((repo / "addon").glob("*/*.toc")) + list((repo / "addon-beta").glob("*/*.toc"))):
    listed = [l.strip() for l in toc.read_text(encoding="utf-8").splitlines()]
    if "Guides.lua" in listed:
        targets.append(toc.parent / "Guides.lua")

lines = [
    "-- Gear Trail (Beta): the website's guides, built in. Made by tools/build_addon_guides.py;",
    "-- don't edit by hand. Used to share guides by name.",
    "local _, ns = ...",
    "if ns.off then return end",
    "local GT = ns.GT",
    "GT.BUNDLED = {",
]
count, bad = 0, []
for f in sorted((repo / "guides").glob("*.json")):
    if f.name == "index.json":
        continue
    try:
        g = json.loads(f.read_text(encoding="utf-8"))
        code = str(g.get("gt2") or "")
        assert code.startswith("GT2^"), "no GT2 code"
        # A Lua long string can't hold its own closing mark; pick one it doesn't contain.
        level = 1
        while ("]" + "=" * level + "]") in code:
            level += 1
        eq = "=" * level
        lines.append(f'    ["{f.stem}"] = [{eq}[{code}]{eq}],')
        count += 1
    except Exception as e:  # noqa: BLE001 - report and move on
        bad.append(f"{f.name}: {e}")
lines.append("}")
text = "\n".join(lines) + "\n"
for out_file in targets:
    old = out_file.read_text(encoding="utf-8") if out_file.exists() else ""
    where = out_file.relative_to(repo)
    if text != old:
        out_file.write_text(text, encoding="utf-8")
        print(f"{where} written: {count} guides")
    else:
        print(f"{where} unchanged: {count} guides")
if not targets:
    print("No add-on lists Guides.lua in its .toc; nothing written.")
for b in bad:
    print("skipped", b)
sys.exit(0)
