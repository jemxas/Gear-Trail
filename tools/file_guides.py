"""Move guide files that were uploaded to the top folder into guides/.

GitHub's upload page sometimes drops the folder (sign-in redirects, the mobile
app), so a guide can land in the repo root. A file counts as a guide if it is
JSON with a gt1 code starting with GT1^. Anything else is left alone.
Prints the files it moved, one per line.
"""
import json, pathlib, shutil

repo = pathlib.Path(__file__).resolve().parent.parent
guides = repo / "guides"
for f in sorted(repo.glob("*.json")):
    try:
        g = json.loads(f.read_text(encoding="utf-8"))
        if not str(g.get("gt1", "")).startswith("GT1^"):
            continue
    except Exception:  # noqa: BLE001 - not a guide, skip it
        continue
    shutil.move(str(f), str(guides / f.name))  # a newer upload replaces the old copy
    print(f.name)
