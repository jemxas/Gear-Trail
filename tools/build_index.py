"""Rebuild guides/index.json from every guide file in guides/.

Each guide file is named <slug>.json and holds at least: class, spec,
faction (A, H or B), madeBy, updated and gt1 (a code starting with GT1^).
Files that don't fit are skipped and listed, so one bad file can't break the site.
"""
import json, pathlib, sys

root = pathlib.Path(__file__).resolve().parent.parent / "guides"
out, bad = [], []
for f in sorted(root.glob("*.json")):
    if f.name == "index.json":
        continue
    try:
        g = json.loads(f.read_text(encoding="utf-8"))
        assert g["class"] and g["spec"] and g["faction"] in ("A", "H", "B")
        assert str(g.get("gt1", "")).startswith("GT1^")
        out.append({"slug": f.stem, "class": g["class"], "spec": g["spec"], "faction": g["faction"],
                    "madeBy": g.get("madeBy") or "Unknown", "updated": g.get("updated") or ""})
    except Exception as e:  # noqa: BLE001 - report and move on
        bad.append(f"{f.name}: {e}")
out.sort(key=lambda g: (g["class"], g["spec"], g["faction"], g["madeBy"].lower()))
(root / "index.json").write_text(json.dumps(out, indent=1) + "\n", encoding="utf-8")
print(f"{len(out)} guides listed")
for b in bad:
    print("skipped", b)
sys.exit(0)
