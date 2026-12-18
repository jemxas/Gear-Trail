# Gear Trail repo: notes for Claude

This repo holds the Gear Trail website (index.html, app.js, style.css, tools/),
the guides (guides/), and the Gear Trail add-on (addon/).

## Releases: only when Jemxas says an update is final

Jemxas decides when an update is finalized. Work in progress is never pushed
as a release. Don't push unfinished add-on or website changes to main, and
don't make a release on your own. When he says a version is final:

1. **Match the repo.** Commit the finished files and push them to main:
   - Add-on: the whole add-on folder goes in `addon/` (e.g. `addon/GearTrail/`
     with its .toc). Update the version in the .toc.
   - Website: index.html, app.js, style.css, tools/ and anything else it uses.
2. **Update the README.** In the "Versions" section, set the current add-on
   and/or website version and add a short, plain "What changed" list for it.
   Commit and push.
3. **Make the release post** by adding a notes file and pushing it to main.
   Claude sessions can't create releases through the API, so the
   "Publish release" workflow does it:
   - Add-on: `releases/addon-vX.Y.Z.md`, which becomes tag `addon-vX.Y.Z`,
     title `Gear Trail add-on X.Y.Z`.
   - Website: `releases/site-vX.Y.Z.md`, which becomes tag `site-vX.Y.Z`,
     title `Gear Trail website X.Y.Z`.
   - The file's text is the release description, word for word. Use the
     same text as the Discord release post when there is one (his
     "Gear Trail X.Y.Z release post" doc). Otherwise, plain notes for
     players.
   - One release per part. If both changed, add two files.
4. **Downloadable zip (add-on only).** The same workflow zips `addon/` and
   attaches `GearTrail-X.Y.Z.zip`. Check the release has it.
5. Check the release with `gh api repos/jemxas/Gear-Trail/releases/tags/<tag>`
   and tell Jemxas it's up, with its link.

## Beta

The test version lives in `addon-beta/GearTrailBeta/`. A notes file
`releases/beta-vX.md` (X = the beta .toc's Version, e.g. 1.4.0-beta1) makes a
pre-release titled `Gear Trail beta X` with `GearTrailBeta-X.zip` attached.
Betas go up when Jemxas asks for them; they aren't final releases.

Version numbers: bump the last number for fixes, the middle one for new
features, the first one for big changes. Ask him if unsure.

## Guides

Guide files go in `guides/<class>-<spec>-<faction>-<maker>.json`. A guide
uploaded to the top folder is moved into guides/ by the
"Move guides into guides folder" workflow. guides/index.json is rebuilt by
workflow, so don't edit it by hand. Guide changes don't get release posts.

The beta add-on carries every guide built in (`addon-beta/GearTrailBeta/Guides.lua`,
made by `tools/build_addon_guides.py`), so groupmates on the same guide only send
its name and their progress. The "Bundle guides into the add-on" workflow rebuilds
it whenever a guide changes; players get new guides with the next beta. Don't edit
Guides.lua by hand.
