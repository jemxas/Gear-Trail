"""Publish a guide sent from the website as a GitHub issue ("Publish a guide").

Reads the issue from the GitHub event, checks the guide, and writes
guides/<slug>.json. The issue text is only ever data: nothing in it is run.
Writes the reply for the issue to publish_reply.md and prints "ok" or "fail".

Checks:
- the pasted text holds one guide (JSON with gearTrailGuide: 1),
- class, spec and faction are real, the maker's name is short and plain,
- both codes are there (GT1^ and GT2^), not too long, and the GT2 code names
  the same class, spec and faction,
- a guide already in the list can only be updated by the GitHub account that
  first published it (or Jemxas).
"""
import json, os, pathlib, re, sys, datetime

OWNER = "jemxas"
CLASSES = {
    "Warrior": ["Arms", "Fury", "Protection"], "Paladin": ["Holy", "Protection", "Retribution"],
    "Hunter": ["Beast Mastery", "Marksmanship", "Survival"], "Rogue": ["Assassination", "Combat", "Subtlety"],
    "Priest": ["Discipline", "Holy", "Shadow"], "Shaman": ["Elemental", "Enhancement", "Restoration"],
    "Mage": ["Arcane", "Fire", "Frost"], "Warlock": ["Affliction", "Demonology", "Destruction"],
    "Druid": ["Balance", "Feral", "Restoration"],
}
FAC = {"A": "Alliance", "H": "Horde", "B": "Both"}
MAX_CODE = 60000

repo = pathlib.Path(__file__).resolve().parent.parent
reply = repo / "publish_reply.md"


def done(ok, lines):
    reply.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("ok" if ok else "fail")
    sys.exit(0)


def slug_part(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def main():
    event = json.loads(pathlib.Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    issue = event.get("issue") or {}
    body = issue.get("body") or ""
    login = ((issue.get("user") or {}).get("login") or "").lower()
    problems = []

    start, end = body.find("{"), body.rfind("}")
    if start < 0 or end <= start:
        done(False, ["**Couldn't find a guide in this post.** Go back to the website's Submit step, press **Publish guide** again, and paste into the box without changing anything."])
    try:
        g = json.loads(body[start:end + 1])
    except ValueError:
        done(False, ["**The pasted guide is cut off or changed, so it can't be read.** Press **Publish guide** on the website again and paste it here as it is."])
    if not isinstance(g, dict) or g.get("gearTrailGuide") != 1:
        done(False, ["**This doesn't look like a guide from the Loot Trail website.** Use the website's **Publish guide** button."])

    cls, spec, fac = str(g.get("class", "")), str(g.get("spec", "")), str(g.get("faction", ""))
    maker = str(g.get("madeBy", "")).strip()
    gt1, gt2 = str(g.get("gt1", "")), str(g.get("gt2", ""))
    kind = "update" if g.get("kind") == "update" else "new"
    note = re.sub(r"[\r\n]+", " ", str(g.get("note", "")))[:500]

    if cls not in CLASSES:
        problems.append("The class isn't one Loot Trail knows.")
    elif spec not in CLASSES[cls]:
        problems.append(f"{spec or 'The spec'} isn't a {cls} spec.")
    if fac not in FAC:
        problems.append("The faction must be Alliance, Horde or both.")
    if not maker or maker.lower() == "unknown":
        problems.append('Add your name under "Made by" in the Overview step.')
    elif len(maker) > 32 or not re.fullmatch(r"[\w .'\-]+", maker):
        problems.append('Your name under "Made by" should be short, with only letters, numbers and spaces.')
    if not gt1.startswith("GT1^"):
        problems.append("The gear code (GT1) is missing.")
    if not gt2.startswith("GT2^"):
        problems.append("The full guide code (GT2) is missing.")
    if len(gt1) > MAX_CODE or len(gt2) > MAX_CODE:
        problems.append("The guide is too long to publish.")
    if gt2.startswith("GT2^") and cls in CLASSES:
        head = gt2.split("^")[1] if len(gt2.split("^")) > 1 else ""
        if cls.lower() not in head.lower() or spec.lower() not in head.lower():
            problems.append("The full guide code is for a different class or spec than the guide says.")
    if re.search(r"<\s*/?\s*(script|iframe|object|embed|img|a)\b", gt1 + gt2, re.I):
        problems.append("The guide has web page code in it, which isn't allowed.")
    if problems:
        done(False, ["**This guide couldn't be published yet:**", ""] + [f"- {p}" for p in problems] + ["",
             "Fix it on the website and press **Publish guide** again. Jemxas can also take a look."])

    slug = "-".join([slug_part(cls), slug_part(spec), slug_part(FAC[fac]), slug_part(maker)])
    path = repo / "guides" / f"{slug}.json"
    old = None
    if path.exists():
        try:
            old = json.loads(path.read_text(encoding="utf-8"))
        except ValueError:
            old = None
    if old is not None:
        # Guides added before the Publish button have no account on them: only Jemxas updates those.
        first = str(old.get("submittedBy", "")).lower() or OWNER
        if login not in (first, OWNER):
            done(False, [f"**There's already a guide named {cls} - {spec} ({FAC[fac]}) by {maker}, published by another GitHub account (or added by Jemxas).**",
                         "", "Only that account (or Jemxas) can update it. If it's yours, sign in with that account. Otherwise, publish it under your own name."])
    out = {
        "slug": slug, "class": cls, "spec": spec, "faction": fac, "madeBy": maker,
        "updated": datetime.date.today().isoformat(), "gt1": gt1, "gt2": gt2,
        "submittedBy": (old or {}).get("submittedBy") or login,
    }
    if note:
        out["note"] = note
    path.write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    what = "updated" if old is not None else "published"
    site = "https://jemxas.github.io/Gear-Trail/#/guide/" + slug
    done(True, [f"**Your guide is {what}!** Thank you.", "",
                f"{cls} - {spec} ({FAC[fac]}), made by {maker}: {site}", "",
                "It shows in the guide list in a minute or two, and comes built into Loot Trail with the next weekly update."])


if __name__ == "__main__":
    main()
