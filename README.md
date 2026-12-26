<div align="center">

<img src="media/cover.jpg" alt="Loot Trail for WoW Forever" width="100%">

# <img src="media/badge.png" alt="" width="44" align="center"> Loot Trail guides

**Class guides for WoW Forever, ready to paste into the Loot Trail add-on.**

### [👉 Open the website: jemxas.github.io/Loot-Trail](https://jemxas.github.io/Loot-Trail/)

[Find a guide](https://jemxas.github.io/Loot-Trail/#/find) · [Make a guide](https://jemxas.github.io/Loot-Trail/#/make) · [Submit a guide](#-share-your-guide)

</div>

---

## What is this?

**Loot Trail** (called Gear Trail until 1.5) is a WoW Forever add-on that turns a class guide's gear list into a to-do list in your quest log. It shows the next quest to pick up for each piece of gear, and flags the guide's dungeon drops when they come up for a roll.

Each guide is one **code**. This website is where you find those codes, and where anyone can make and share their own.

**How it was made:** I built Loot Trail with Claude AI, but I've had a heavy hand in it myself: playtesting it, making sure everything runs properly, and coming up with ideas for fixing problems along the way.

![Finding the Paladin guide on the website](docs/find-a-guide-3.png)

---

## 🔎 Use a guide

1. Open the **[website](https://jemxas.github.io/Loot-Trail/)** and pick your **class**, **spec** and **faction**.
2. Press **Copy code**.
3. In game, open your quest log, choose the **Loot Trail** tab, press **Paste code**, paste, and press **Load**.

That's it. Each guide also has a **share link** you can send to a friend, and it opens straight to that guide.

If there's no guide for your pick yet, the site says **Guide not available yet**. You can make it yourself (below).

---

## ✍️ Make a guide

On the website, choose **[Make a guide](https://jemxas.github.io/Loot-Trail/#/make)**. There are two ways to start:

| | How it works |
| --- | --- |
| **Import a Claude guide** | Pick your class, spec and faction. The site writes a prompt for you. Paste it into Claude, then paste Claude's guide back into the site. It fills in everything. |
| **Fill it in by hand** | Go through the steps in the same order as the class guide template: Overview, Leveling tips, Gear, Combat, Professions and Misc. |

As you go, the site builds the code and checks it for you:

- ✅ finds the **quest and item IDs** on its own, from the quest names and item names
- ⚠️ warns about **armor or weapons the class shouldn't use** (a Paladin never gets leather)
- ⚠️ flags **quests it can't find**, so you can add the Wowhead link
- ℹ️ lists **empty sections**, in case you meant to fill them in

![Making a guide: the gear step and the code panel](docs/make-a-guide-3.png)

---

## 📤 Share your guide

When your guide is ready, open the **Submit your guide** step on the site:

1. Press **Publish guide**. It copies your guide and opens a "Publish a guide" page on GitHub (sign in if it asks; it's free).
2. Click in the box, paste, and press **Create**.
3. Loot Trail checks it automatically. If it passes, it's on the site in a minute or two with **"Made by"** and your name, and it comes built into the add-on with the next weekly update. If something needs fixing, a reply on that page says what.

To update a guide you made, publish it again with the same name, from the same GitHub account.

---

## 📚 Guides so far

| Guide | Made by |
| --- | --- |
| Paladin — Protection (Alliance) | Jemxas |
| Warlock — Affliction (Horde) | Jemxas |
| Mage — Frost (Alliance) | Jemxas |
| Hunter — Marksmanship (Alliance) | Routuro |
| Rogue — Combat (Alliance) | Routuro |
| Rogue — Assassination (Horde) | Jemxas |

The website always has the newest list.

---

## 🏷️ Versions

| Part | Current version | Download |
| --- | --- | --- |
| Loot Trail add-on | 1.5.6 | [CurseForge](https://www.curseforge.com/wow/addons/loot-trail) · [Release post](https://github.com/jemxas/Loot-Trail/releases/tag/addon-v1.5.6) |
| Website | 1.3.1 | [jemxas.github.io/Loot-Trail](https://jemxas.github.io/Loot-Trail/) · [Release post](https://github.com/jemxas/Loot-Trail/releases/tag/site-v1.3.1) |

Each finished update gets a post on the [Releases](https://github.com/jemxas/Loot-Trail/releases) page. Add-on releases include a zip you can unpack straight into your `Interface/AddOns` folder.

### What changed

#### Add-on 1.5.6
- **Fix:** Share with friends no longer fills chat with "No player named X is currently playing". Battle.net friends now get Loot Trail's hidden messages through Battle.net instead of whispers. Nothing shows in anyone's chat.

#### Add-on 1.5.5
- **Fix:** Share with friends works again with friends whose Loot Trail is older than 1.5.2. Those versions ignored messages that carried only your first name, so neither of you showed up on the other's Friends page. Your messages now carry your full name.

#### Add-on 1.5.4
- **Fix:** no more "No player named X is currently playing" spam in chat. With Share with friends on, Loot Trail kept messaging Battle.net friends' characters the game can't deliver to. It now skips friends on the other faction or in another region, and stops after one try when a friend can't be reached.

#### Add-on 1.5.3
- **Fix:** guide items on loot rolls get their gold border and glow again. The game hides parts of the screen from add-ons, and running into one stopped Loot Trail from marking the roll.
- **New:** `/ltrail glowtest` shows the guide item glow on a sample loot window, roll windows and item tooltip, so you can see it without waiting for a drop. `/ltrail glowtest default` shows it in the game's own look when you use Daylight UI.

#### Add-on 1.5.2
- **Fix:** the Friends page shows your friends again. Messages from friends were ignored because the game gives surnames in the friends list but not in the message. Your friends need 1.5.2 too.
- **Fix:** a groupmate whose guide is still on its way now shows "(syncing)" instead of "(needs 1.4)". Someone without Loot Trail shows the version to get.
- **Fix:** guide items are now marked in the game's controller roll window, and their tooltips glow in loot windows and rolls.
- **New:** guide items get a gold border and glow in the loot window of a mob or chest.
- **Fix:** Current run lists bosses in the order you meet them, matching the numbers on the map when there is one.

#### Add-on 1.5.1
- **Fix:** your class is now sent to friends and groupmates, so it shows on the Friends page and next to your name on the Dungeons and Quests pages. You see a friend's class once they update too.
- Your own class now shows next to your level on My Loot Trail Path.
- **New guide built in:** Paladin - Retribution (Alliance) by Jemxas.

#### Add-on 1.5.0
- **Dual spec guides:** a paste box for Spec 1 and one for Spec 2 in the quest log's Loot Trail tab. Loot Trail switches guides by itself when you change spec. You can paste your Spec 2 guide before you learn dual spec.
- **Peek at your other spec:** one eye at the top left of the Loot Trail window shows your other spec in every tab; the quest log has its own eye (LS on a controller).
- **Cyrillic, Korean and Chinese names** now show properly. `/ltrail fonttest` shows a sample.
- **Website button** in the paste panel shows the website's address to copy.

#### Add-on 1.4.3
- The website moved to **jemxas.github.io/Loot-Trail**, and the add-on now points there.

#### Add-on 1.4.2: Gear Trail is now Loot Trail
- **New name:** another add-on on CurseForge was already called GearTrail, so this one is now **Loot Trail**, with a new badge. Same add-on, same features.
- **Your codes and settings come with you:** install Loot Trail next to Gear Trail and log in once. Loot Trail copies everything over, turns Gear Trail off, and tells you in chat. Then /reload and delete the GearTrail folder.
- The slash command is now **/ltrail** (/gtrail still works). Groupmates still on Gear Trail 1.4 can share plans with you.

#### Add-on 1.4.1
- **Fix for controller players:** pasting a code (or moving around the Gear Trail tab) with a controller could make the game keep saying it blocked Gear Trail from `SetPreferredGamepadInteractTarget`. Gear Trail no longer moves the game's controller cursor in the quest log, so the message stops.
- In the Gear Trail tab, the D-pad and right stick now work the game's own way. LB / RB, LT / RT, X and Y work as before.

#### Add-on 1.4.0: The Co-op Update
- **The Gear Trail window:** your gear path by milestone (20, 30, 40, 50, best in slot), the Guide, Friends, your group's Dungeons and Quests plans, and Config. Opens from `/gtrail menu`, the Window button, the minimap button or a key you set.
- **Full guides in game:** GT2 codes bring the whole guide (overview, leveling tips, gear, combat, professions, misc), shown section by section in the quest log and the window.
- **Co-op:** friends and groupmates with Gear Trail share their guides and progress. The window suggests dungeons and quests most of your group needs, warns about need clashes, and loot warnings say who else needs a drop.
- **Every guide built in:** groups on the website's guides sync almost instantly. The Sync button asks your group right away.
- **Dungeon runs:** the current run's bosses in order with who needs each drop, a dungeon map (with the Dungeon Journal add-on) and an optional mini map.
- **More:** a minimap button, keybinds and controller combos for every page, settings under Options > AddOns, the version shown in the window, and new commands (`/gtrail help` lists them).
- Your codes and settings from 1.3 carry over.

#### Website 1.3.1
- **New address:** jemxas.github.io/Loot-Trail (the project is now Loot-Trail on GitHub too).

#### Website 1.3.0
- **New name:** the site is now Loot Trail guides (the add-on was Gear Trail), with the new badge and cover art. The address and old links stay the same.

#### Website 1.2.1
- **Search guides** by creator, class, spec or faction. Type more than one word to narrow it down, like "frost jemxas".

#### Website 1.2.0
- **Publish guide:** submit a finished guide straight from the website. It's checked automatically and goes live without waiting for review.
- **Search by creator** in the All guides list.
- **Finds every item:** the prompt for Claude asks for Wowhead links, and the site matches items and quests by link, ID, exact name, tidied name or a close match for small typos.
- **Item not found?** Paste the item's Wowhead link or ID in the box under it.

#### Website 1.1.0
- **New look:** the site now matches the Gear Trail window in the game: a gold-framed window, a brown title bar with page tabs, a parchment page, and dark cards with gold corner scroll-work.
- **Gear Trail badge:** the new round badge is the site's logo and browser tab icon.
- **Cover art:** the Find a guide page opens with the Gear Trail cover art in a gold frame, and it shows as the picture when the site link is shared.

#### Add-on 1.3.1
- **Tooltips:** guide items get a **Gear Trail Tracked Item** banner under the name, with a gold border and glow.
- **Right gear only:** only your class's main armor type and weapons it can use get tagged, so a Paladin is never told to Need leather.
- **Owned = done:** once an item is yours, all its Gear Trail tags go away.
- **Track / Untrack:** click a tracked quest again to stop tracking.
- **Fixes:** a scrolling paste box, and **Show on map** no longer causes a blocked UI error.

#### Add-on 1.3
- **Dungeon drops:** the guide code now holds every dungeon drop from the gear tables, not just quest rewards.
- **Gold tags on loot rolls:** when a guide item drops in a group, the roll gets a gold border and a "Gear Trail tracked item" tag. Chat tells you **Roll Need!**, that you can't Need it, or that you already own it. A gold warning box with a sound pops up above your chat, where Battle.net toasts show.
- **Dungeon Journal support:** guide items get the same gold tag in Dungeon Journal's loot lists, so you can see which bosses to farm.
- **Dungeon drops section** in the Gear Trail tab, with each item's boss and dungeon. Once an item is in your bags, bank or gear, it says **Have it**.

---

## ❓ Questions

**Do I need Claude to use a guide?**
No. Anyone can copy a code from the site. Claude is only one way to *make* a guide.

**A guide changed. Do I need to update the add-on?**
No. Copy the new code and paste it again. The add-on only needs an update when the code format itself changes.

**The site says a quest wasn't found.**
Paste the quest's Wowhead link into the quest box for that item, and the site reads the quest number from it.

**Copying a guide from a doc lost its tables.**
Use the doc's **Export → Markdown** and paste that instead.

---

<details>
<summary><b>For developers: files and code formats</b></summary>

<br>

The site is plain HTML, CSS and JavaScript with no build step, served by GitHub Pages from the `main` branch.

| Path | What it is |
| --- | --- |
| `index.html`, `style.css`, `app.js` | The website |
| `guides/*.json` | One file per guide: class, spec, faction, who made it, and its codes |
| `guides/index.json` | The guide list the site reads. A GitHub Action rebuilds it whenever a guide file changes (`tools/build_index.py`) |
| `data/items.json` | Weapon and armor names to item IDs, from QuestieDB's WoW Forever data |
| `data/quests.json` | Quest names to quest IDs, levels and faction, from QuestieDB |
| `docs/` | Screenshots for this page |

**GT1**, what Gear Trail 1.3 reads (quests and dungeon drops):

```
GT1^Title^Faction~questID^level^item^zone^quest name^note~D<itemID>^level^item^dungeon^boss~...
```

**GT2**, the whole guide, for a later Gear Trail version with a Guide tab:

```
GT2^Title^Faction^Made by^Date
~#<section>^<text>     sections: summary, tips, stats, consumables, specs, talents,
                       endgame, rotation, dungeons, prof, profLook, addons, notes, sources
~G^<bracket>^<slot>^<item>^<source>^<where>^<boss>^<questID>^<itemID>^<level>
```

`<level>` is the quest's level, or the dungeon's starting level for a drop.

Brackets are `lvl`, `20`, `30`, `40`, `50` and `bis`. `^` separates fields, `~` separates entries, and line breaks inside text are written as ` // `.

**Turning on the website** (already done): Settings → Pages → Source: Deploy from a branch → `main`, `/(root)`.

</details>
