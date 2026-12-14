# Gear Trail guides

A website for WoW Forever class guides that work with the **Gear Trail** add-on.

- **Find a guide:** pick your class, spec and faction, copy the guide's code, and paste it into the Gear Trail tab in your quest log (Paste code). Every guide has a share link.
- **Make a guide:** import a guide written by Claude, or fill one in by hand in the same order as the class guide template. The page builds the code, checks it (wrong armor type, quests without links, empty sections), and lets you submit it.

The site is plain HTML, CSS and JavaScript with no build step, so GitHub Pages serves it as it is.

## Turning the website on

1. Open this repository's **Settings**, then **Pages**.
2. Under **Build and deployment**, set **Source** to **Deploy from a branch**.
3. Pick the **main** branch and the **/(root)** folder, then press **Save**.
4. After a minute or two the site is live at `https://jemxas.github.io/Gear-Trail/`.

## Submitting a guide

1. Make the guide on the site, then on **Submit your guide**, press **Download guide file**.
2. Press **Open GitHub upload page**, sign in, drag the file in, and press **Propose changes**, then **Create pull request**. GitHub makes your own copy of the repository for this automatically.
3. The repository owner reviews it. Once it's merged, it shows up in the guide list with "Made by" and your name.

To update a guide you made, submit a file with the same name.

## Files

| Path | What it is |
| --- | --- |
| `index.html`, `style.css`, `app.js` | The site |
| `guides/*.json` | One file per guide: class, spec, faction, who made it, and its codes |
| `guides/index.json` | The guide list the site reads. Rebuilt by a GitHub Action whenever a guide file changes (`tools/build_index.py`) |
| `data/items.json` | Weapon and armor names to item IDs, from QuestieDB's WoW Forever data |
| `data/quests.json` | Quest names to quest IDs, levels and faction, from QuestieDB |

## Code formats

**GT1** is what Gear Trail 1.3 reads: quests and dungeon drops.

```
GT1^Title^Faction~questID^level^item^zone^quest name^note~D<itemID>^level^item^dungeon^boss~...
```

**GT2** holds the whole guide, for a later Gear Trail version with a Guide tab:

```
GT2^Title^Faction^Made by^Date
~#<section>^<text>          one per section: summary, tips, stats, consumables, specs, talents,
                            endgame, rotation, dungeons, prof, profLook, addons, notes, sources
~G^<bracket>^<slot>^<item>^<source>^<where>^<boss>^<questID>^<itemID>
```

Brackets are `lvl`, `20`, `30`, `40`, `50` and `bis`. In both formats `^` separates fields and `~` separates entries; line breaks in text are written as ` // `.
