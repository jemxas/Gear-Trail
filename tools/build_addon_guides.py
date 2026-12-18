"""Write every website guide into the beta add-on as Guides.lua.

With the guides inside the add-on, groupmates on the same guide only send its
name and their progress, not the whole guide. Each guide's full code (gt2,
the one players paste with /gtbeta) goes in as-is; the add-on reads and
fingerprints them itself, so nothing here has to match its reading rules.

Run by the "Bundle guides into the add-on" workflow when a guide changes.
"""
import json, pathlib, sys

repo = pathlib.Path(__file__).resolve().parent.parent
out_file = repo / "addon-beta" / "GearTrailBeta" / "Guides.lua"

lines = [
    "-- Gear Trail (Beta): the website's guides, built in. Made by tools/build_addon_guides.py;",
    "-- don't edit by hand. Friends.lua uses them to share guides by name.",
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
old = out_file.read_text(encoding="utf-8") if out_file.exists() else ""
if text != old:
    out_file.write_text(text, encoding="utf-8")
    print(f"Guides.lua written: {count} guides")
else:
    print(f"Guides.lua unchanged: {count} guides")
for b in bad:
    print("skipped", b)
sys.exit(0)
