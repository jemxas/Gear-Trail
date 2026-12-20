# Loot Trail repo: notes for Claude

The add-on was called Gear Trail until 1.4.2 (renamed because another add-on on
CurseForge already had that name). The repo is jemxas/Loot-Trail (it was Gear-Trail;
GitHub forwards the old repo address, but not the old website address).

This repo holds the Loot Trail website (index.html, app.js, style.css, tools/),
the guides (guides/), and the Loot Trail add-on (addon/).

## Releases: only when Jemxas says an update is final

Jemxas decides when an update is finalized. Work in progress is never pushed
as a release. Don't push unfinished add-on or website changes to main, and
don't make a release on your own. When he says a version is final:

1. **Match the repo.** Commit the finished files and push them to main:
   - Add-on: the whole add-on folder goes in `addon/` (e.g. `addon/LootTrail/`
     with its .toc). Update the version in the .toc.
   - Website: index.html, app.js, style.css, tools/ and anything else it uses.
2. **Update the README.** In the "Versions" section, set the current add-on
   and/or website version and add a short, plain "What changed" list for it.
   Commit and push.
3. **Make the release post** by adding a notes file and pushing it to main.
   Claude sessions can't create releases through the API, so the
   "Publish release" workflow does it:
   - Add-on: `releases/addon-vX.Y.Z.md`, which becomes tag `addon-vX.Y.Z`,
     title `Loot Trail add-on X.Y.Z`.
   - Website: `releases/site-vX.Y.Z.md`, which becomes tag `site-vX.Y.Z`,
     title `Loot Trail website X.Y.Z`.
   - The file's text is the release description, word for word. Use the
     same text as the Discord release post when there is one (his
     "Loot Trail X.Y.Z release post" doc). Otherwise, plain notes for
     players.
   - One release per part. If both changed, add two files.
4. **Downloadable zip (add-on only).** The same workflow zips `addon/` and
   attaches `LootTrail-X.Y.Z.zip` (named after the add-on folder). Check the release has it.
5. Check the release with `gh api repos/jemxas/Loot-Trail/releases/tags/<tag>`
   and tell Jemxas it's up, with its link.
6. **CurseForge (full add-on releases only, never betas).** The same workflow
   uploads the zip to CurseForge with the notes as the changelog, once the
   `CF_API_KEY` secret is set and `addon/LootTrail/LootTrail.toc` has
   `## X-Curse-Project-ID: <id>`. If the run warns that no game version
   matched, set the repo variable `CF_GAME_VERSIONS` to WoW Forever's
   CurseForge game version ID. Check the workflow log says it uploaded.

   Uploads are on (Jemxas, Dec 2026): every full add-on release goes to GitHub and
   CurseForge, including the weekly guide releases, which still only happen when
   guides were added or changed. If `.github/curseforge-hold.txt` is ever added
   back, uploads pause (GitHub only) until it's removed.

## Beta

The test version lives in `addon-beta/LootTrailBeta/`. A notes file
`releases/beta-vX.md` (X = the beta .toc's Version, e.g. 1.4.0-beta1) makes a
pre-release titled `Loot Trail beta X` with `LootTrailBeta-X.zip` attached.
Betas go up when Jemxas asks for them; they aren't final releases.

Version numbers: bump the last number for fixes, the middle one for new
features, the first one for big changes. Ask him if unsure.

## Guides

Guide files go in `guides/<class>-<spec>-<faction>-<maker>.json`. A guide
uploaded to the top folder is moved into guides/ by the
"Move guides into guides folder" workflow. guides/index.json is rebuilt by
workflow, so don't edit it by hand. Guide changes don't get release posts.

The add-ons carry every guide built in (`Guides.lua`, in each add-on folder whose
.toc lists it; made by `tools/build_addon_guides.py`), so groupmates on the same
guide only send its name and their progress. The "Bundle guides into the add-ons"
workflow rebuilds it whenever a guide changes. Don't edit Guides.lua by hand.

## Weekly guide release (approved by Jemxas)

Jemxas asked for a full add-on release once a week so players get new and
updated guides built in. This is standing approval for that one kind of
release only: a patch version (last number) of the official add-on in `addon/`,
and only when all of these hold:
- the official add-on's .toc lists Guides.lua (it does once The Co-op Update is
  final; until then the weekly run does nothing),
- a guide was added or changed since the last `addon-v*` release,
- `addon/` has no other unreleased changes (anything else still waits for
  Jemxas to say it's final).
Then follow the Releases steps above: bump the patch version in the .toc,
add the README "What changed" entry, add `releases/addon-vX.Y.Z.md` with plain
notes listing the new and updated guides, push, check the release has its zip,
and tell Jemxas with the link.
