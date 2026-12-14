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
3. **Make the release post** with the REST API (GraphQL isn't available):
   `gh api repos/jemxas/Gear-Trail/releases -f tag_name=<tag> -f target_commitish=main -f name='<title>' -f body='<notes>'`
   - Add-on: tag `addon-vX.Y.Z`, title `Gear Trail add-on X.Y.Z`.
   - Website: tag `site-vX.Y.Z`, title `Gear Trail website X.Y.Z`.
   - One release per part. If both changed, make two releases.
   - Notes: what changed, in plain words, for players (no commit hashes).
4. **Downloadable zip (add-on only).** The `Add-on release zip` workflow
   zips `addon/` and attaches it to the release on its own. Check the release
   has `GearTrail-X.Y.Z.zip` attached; if not, rerun that workflow.
5. Tell Jemxas the release is up, with its link.

Version numbers: bump the last number for fixes, the middle one for new
features, the first one for big changes. Ask him if unsure.

## Guides

Guide files go in `guides/<class>-<spec>-<faction>-<maker>.json`. A guide
uploaded to the top folder is moved into guides/ by the
"Move guides into guides folder" workflow. guides/index.json is rebuilt by
workflow, so don't edit it by hand. Guide changes don't get release posts.
