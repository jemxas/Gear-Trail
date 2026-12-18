# 🤝 Gear Trail: The Co-op Update (Beta 1.4.1-beta1)
**A test version of the next Gear Trail. Things may change before it's final.**

Gear Trail (Beta) installs next to the official add-on as its own folder, **GearTrailBeta**, with its own settings. Turn the official Gear Trail off while you test: the beta stays off while both are on. Use `/gtbeta` for its commands.

## 🆕 New in 1.4.1-beta1
- **Fix for controller players:** pasting a code, or moving around the Gear Trail tab with a controller, could make the game keep saying it blocked Gear Trail from `SetPreferredGamepadInteractTarget`. Gear Trail no longer moves the game's controller cursor in the quest log, so the message stops.
- In the Gear Trail tab, the D-pad and right stick now work the game's own way. LB / RB, LT / RT, X and Y work as before.
- The same fix is in the full release, Gear Trail 1.4.1.

## 🆕 New in beta 22
- **Near-instant group sync:** the guides from the website are now built into Gear Trail. When you use one of them, your group only gets the guide's name and your progress (what you own, where you are with each quest), about 4 small messages instead of around 30. In testing, two players synced in a fraction of a second.
- **Quest updates are tiny too:** picking up or turning in a quest sends a message or two, not your whole guide.
- **Works with any guide:** a guide that isn't built in (one you edited, or a newer or older version than the one in your Gear Trail) still syncs the full way, as before. If a groupmate's Gear Trail doesn't have your guide yet, it asks for the full copy by itself.
- **New guides arrive with updates:** a guide added to the website is built into the next Gear Trail update. Until then it still syncs, just the slower way.
- **Everyone in the group needs beta 22.**

## 🆕 New in beta 21
- **Groups sync much faster:** Gear Trail was holding itself to about one message a second, well under what the game allows. It now sends at full speed, spreads its messages over four channels, and only slows down on a channel if the game pushes back. A big guide that took about 30 seconds to reach your group now takes a few.
- **Pieces can arrive in any order:** a guide is put back together correctly however its pieces arrive.
- **Everyone in the group needs beta 21:** older betas only listen on one of the four channels, so they'd miss most of a guide.

## 🆕 New in beta 20
- **"Check group" is now "Sync":** the button stays gold and says "Syncing..." until everyone's guide is in (30 seconds at most), then shows "Synced" for a few seconds.
- **No double syncs:** presses while it's syncing, or in the 5 seconds after, are ignored, so tapping it again can't flood the group. `/gtbeta sync` works the same way (`/gtbeta checkgroup` still works too).

## 🆕 New in beta 19
- **Fewer, smaller messages:** Gear Trail no longer sends your whole guide to someone who already has the current copy. When it asks the group or a friend, it says which guides it already holds, and only out-of-date ones get sent. Logging in, pressing Check group and the regular checks now cost a few tiny messages instead of the full guide each time.
- **Fuller pieces:** each piece of a guide carries more of it, and repeated names (the same item at several milestones, one dungeon for many drops) are sent once. A guide takes fewer pieces.
- **Batched updates:** picking up and turning in quests close together sends one update instead of several.
- **Everyone in the group needs beta 19:** guides now use a new layout, so older betas show the names in them wrong.

## 🆕 New in beta 18
- **"Check group" button (now "Sync"):** on the Current group pages (Dungeons and Quests), next to the party row. It asks everyone in your group for their guide right now. Also `/gtbeta checkgroup`.
- **Your group syncs faster:** group messages now go ahead of updates to friends. Before, logging in sent your guide to every online friend first, and the group had to wait behind all of that.

## 🆕 New in beta 17
- **Checks the group as soon as you join:** joining a group, someone joining yours, or coming out of a loading screen (or a `/reload`) makes Gear Trail ask the group for their guides straight away, then again after 4, 10 and 25 seconds. You no longer wait for the regular check. It's still silent: nothing in chat, no pop-ups.

## 🆕 New in beta 16
- **Groupmates are matched by character ID:** every Gear Trail message now carries the sender's unique character ID, and Gear Trail checks it against your group first. If that's ever missing, it falls back to the character name, then to the game's label (so "Clem Kaelius" still counts as Clem). Messages get through whatever name the game shows.
- **Everyone in the group needs beta 16.**

## 🆕 New in beta 15
- **Fixed: groupmates always showing "no Gear Trail beta yet".** WoW Forever doesn't always label Gear Trail's hidden messages with the sender's plain character name (it can show something like "Jemxas Pally" instead of "Jemxas"), so Gear Trail threw away every message from the group as coming from a stranger. Each message now carries the sender's own character name, and that's what Gear Trail matches.
- **Everyone in the group needs beta 15:** older betas don't send the name.

## 🆕 New in beta 14
- **Fixed: guides with special letters never arriving.** Your guide is sent in pieces, and a piece could end halfway through a letter like "—" or "é". The game throws away a message like that, so groupmates kept showing "no Gear Trail beta yet". Pieces now always end on a whole letter.
- **`/gtbeta partycheck`** now shows how many pieces of a groupmate's guide have arrived when one is still on its way.

## 🆕 New in beta 13
- **Fixed: a Lua error in Friends.lua (line 370, "attempt to perform indexed assignment") when sending your guide.** Beta 12 broke while marking a send in progress, so guides didn't go out. They do again.

## 🆕 New in beta 12
- **Fixed: groupmates stuck on "no Gear Trail beta yet".** The game only lets an add-on send a few hidden messages in a row, then about one a second, and quietly drops the rest. A full guide is many pieces, so a piece often went missing and the guide never arrived, and asking again started the whole send over. Gear Trail now paces its messages to that limit, resends any piece the game turns away, and finishes a send instead of restarting it.
- **Your group is checked every so often:** groupmates you haven't heard from are asked again every 20 seconds, and once a minute everyone's Gear Trail quietly compares guides with the group. Anyone whose copy is missing or out of date gets just that person's guide. Nothing shows in chat, nothing pops up, and it pauses in combat.
- **`/gtbeta partycheck`** also shows how many messages went out and how many were held back by the game's limit.

## 🆕 New in beta 11
- **Fixed: "GearTrailBeta has been blocked from an action only available to the Blizzard UI."** Beta 10 read the combat log to spot boss kills, which WoW Forever's game client doesn't allow. Bosses are now marked done from the game's own boss-kill signals and from bosses you can see die (your target, focus, mouse-over or a nameplate).
- **Fixed: Lua errors in dungeons about "secret" values.** WoW Forever hides some things from add-ons inside dungeons (chat text, some names). Gear Trail now skips anything hidden instead of erroring.
- **Party chat, one line per person:** your Gear Trail only speaks for you, like "Gear Trail: Jemxas needs [Sporid Cape]." If a drop is on two guides, each player posts their own line. Turn it off in Config > Co-op ("Say in party chat when you need a drop").
- **Done checks clear when the run ends:** leaving the instance clears them, so the next run starts fresh. A corpse run keeps them.
- **Mini map question:** now Gear Trail's own box. Press A to open the map or B for not now (or click). It doesn't pop up in combat.
- **Resizable mini map:** drag the grip in its lower right corner. It stays square and remembers its size.
- **`/gtbeta blocked`:** shows anything the game blocked Gear Trail from, if it ever happens.

## 🆕 New in beta 10
- **Who needs a drop, in party chat:** a line in party chat when a drop is on a gear guide (changed in beta 11: now each player posts their own).
- **Dungeon mini map:** once Current run knows the dungeon you're in, Gear Trail asks whether to open a small square map of it. Drag it anywhere; click it to open Current run; the X closes it until your next dungeon. Ask turned off in Config > Display, or open it with `/gtbeta dungeonmap`.
- **Bosses marked done:** when a boss dies, its head shot greys out with a check on the map and the mini map, and its row says "Done". A corpse run or `/reload` keeps them; `/gtbeta resetrun` clears them.
- **Route on the map:** each boss shows its number in the order you meet them, with a dotted line to the next. The Route button hides it.
- **Zoom and look around:** scroll to zoom, drag to move, or use the +, − and Fit buttons. With a controller, moving to a boss slides the map to it.
- **Group names fit:** with a full group, the names along the top shorten so none run under the buttons.
- **Controller:** LT and RT move between the Guide's section tabs in the quest log, and the cursor no longer jumps off the Window / Guide / Paste code buttons.

## 🆕 New in beta 9
- **No more overlapping quest text:** switching from a quest's page to the Gear Trail Beta tab now closes the quest page first, so its text no longer shows through under the Gear Trail page.
- **Opening a quest from the Gear Trail tab:** clicking a quest on the map, in the tracker or in a link takes the log back to the Quests tab, so the quest shows on its own.

## 🆕 New in beta 8
- **The dungeon map now works on WoW Forever:** WoW Forever doesn't give add-ons dungeon maps, so the Current run map now comes from the **Dungeon Journal** add-on when you have it. You get the dungeon's map, where each boss stands and their portraits.
- **Optional:** get Dungeon Journal (the WoW Forever download, ForeverDungeonJournal) from [CurseForge](https://www.curseforge.com/wow/addons/dungeonjournal). Without it, Current run shows just the boss list, as before.
- **Turn it off:** Config > Display > "Dungeon map in Current run".
- **Finds the map after loading:** the map shows a moment after a loading screen, instead of not at all.
- **`/gtbeta mapcheck`:** shows what the game and Dungeon Journal have for the dungeon you're in.

## 🆕 New in beta 7
- **Dungeon map in Current run:** inside a dungeon, the boss list sits on the left and the dungeon's map on the right, with each boss's head shot where it stands.
- **Gold rings:** bosses with drops someone in your group needs get a gold ring. Hover one (or land on it with the controller) to see who needs which item. Click it to jump to that boss in the list.
- **Floors:** dungeons with more than one level get floor buttons, and the map opens on the floor you're on.
- Dungeons the game has no map for still show the full boss list.

## 🆕 New in beta 6
- **New Gear Trail icon:** the round Gear Trail badge now shows in the add-on list, on the minimap button, in the window's title bar, on the new-gear pop-up and on the tooltip banner.

## 🆕 New in beta 5
- **Current run finds your dungeon:** it now spots the dungeon you're in for raid groups and follower runs too, and checks again after every loading screen (and after a `/reload` inside).
- **Your group in Current run:** each boss lists the groupmates who need its drops, and Gear Trail asks the group for their plans as soon as you load in.
- **No pop-ups:** the window never opens on its own when you enter a dungeon. The "Loot plan on zone-in" option is gone.
- **Keybinds for every page:** open or close the window, My Gear Trail Path, Guide, Friends, Dungeons, Quests and Config. Each one can have a keyboard key and a controller button, set in Config > Keybinds or under Options > AddOns.
- **Controller combos:** set two- or three-button combos, like LB + Y or LB + RB + Y. Hold the first button(s) and press the last. Out of combat, the last button only opens the page while you hold the others.
- **`/gtbeta runcheck`:** shows what the game says about where you are, and which dungeon in the plan it matches.

## 🆕 New in beta 4
- **Groups and friends now connect:** WoW Forever adds your realm to every add-on message, so Gear Trail couldn't match groupmates and friends to their messages. It now matches by character name, so you see each other's guides.
- **Dungeon finder groups:** Gear Trail talks on the right channel in groups made by the dungeon finder.
- **`/gtbeta partycheck`** also shows which channel the group uses and whether the last message went out.

## 🆕 New in beta 3
- **Groups:** groupmates with the beta show up in your party row more reliably. Gear Trail asks again every 20 seconds until it hears from them, and uses a friend's guide if the group's copy hasn't come through.
- **Party row:** groupmates without the beta show by name, marked "no Gear Trail beta yet", instead of "Empty".
- **Friends list:** online friends come first, and Battle.net friends stay listed (as offline) when they log off.
- **`/gtbeta partycheck`:** shows who's in your group and what Gear Trail has heard from each of them.

## 🆕 New in beta 2
- **Battle.net friends:** friends on your Battle.net list who are playing WoW Forever now count as friends, not just your in-game friends list.
- **Full guide codes for every guide** on the website: Hunter, Mage, Warlock and both Rogues now have one.

## ✨ What's new
- **The Gear Trail window:** your gear path by milestone (levels 20, 30, 40, 50 and best in slot) with your character, a Guide page, Friends, your group's dungeon and quest plans, and Config. It has its own quest-log look: brown and parchment, with gold borders.
- **Co-op:** friends and groupmates who also run the beta share their gear and recent pickups. The window suggests dungeons and quests where most of your group needs gear, and warns about need clashes.
- **Full guide codes:** the Guide view shows the whole class guide (overview, leveling tips, gear, combat, professions and more) in the quest log and in the window.
- **Highlights everywhere:** guide items you don't own yet get the gold tag in tooltips, on quest rewards (quest givers, the quest log, and Daylight UI's windows) and in the Dungeon Journal.
- **Tracking:** picking up a tracked quest clears its arrow and map pin.
- **Controller:** LB / RB switch tabs, the D-pad stays inside the window and the quest log tab, and the button key matches Daylight UI's.
- **Standard parts:** a minimap button, settings under Options > AddOns (General, Co-op, Display, Keybinds, About), and `/gtbeta status`, `/gtbeta minimap` and `/gtbeta help`.

## 📥 How to install
1. Download **GearTrailBeta-1.4.0-beta22.zip** below and unzip it.
2. Put the **GearTrailBeta** folder in `World of Warcraft\_forever_\Interface\AddOns`.
3. Turn off the official **Gear Trail**, then restart the game (needed for the new keybinds and icon).
4. Paste a full guide code from [the website](https://jemxas.github.io/Gear-Trail/) with `/gtbeta`.

Questie, Daylight UI, Forever Routes, TomTom and Dungeon Journal are optional: each one adds extras.

Found a problem? Say what you were doing and, if you can, send a screenshot.
