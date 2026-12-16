GEAR TRAIL (BETA) 1.4.0-beta1
=============================
This is the test version of Gear Trail. It's a separate add-on with its own
saved settings, so it never changes the official Gear Trail or its codes.

  * Turn the official Gear Trail OFF in the AddOns menu while you test this.
    If both are on, the beta stays off and says so in chat.
  * Its tab in the quest log is called "Gear Trail Beta". Its command is /gtbeta
    (/gtbeta guide opens the Guide view, /gtbeta list goes back to the gear list).
  * Paste codes into it the same way. It reads today's codes (GT1) and the new
    full guide codes (GT2) from jemxas.github.io/Gear-Trail.

New in this beta:
  * Full guide codes: the whole guide comes with the code, not just its quests
    and dungeon drops.
  * Guide view: press "Guide" next to Paste code to read the guide in game, one
    section at a time (Overview, Leveling tips, Gear, Combat, Professions, Misc),
    with < and > to move between sections. "Gear list" goes back.
  * The Gear section lists every guide item by level, and marks the ones you own.
  * The Gear Trail window. Open it with /gtbeta menu, the "Window" button on the
    Gear Trail tab, the add-on menu by the minimap, or a key or controller
    button you set in Config > Keybinds (also under Options > AddOns, and the
    game's Key Bindings > AddOns). Each page can have its own key and its own
    controller button or combo of up to three buttons (hold the first one
    or two, press the last, like LB + Y or LB + RB + Y); none are set to start with. Pages down the left:
      My Gear Trail Path  your gear by milestone (20, 30, 40, 50, BiS) laid out
                          like the character window, with what's next and what
                          you got lately. The milestone you're working towards
                          lights up two levels early.
        Friends           the last 20 guide items you and your friends picked up
                          (scrolls sideways), and each friend's gear at every
                          milestone. Right-click a friend (or Y on the
                          controller) to invite them.
      Guide               the guide, section by section.
      Current group
        Dungeons          your party (5 spots; people without the beta show as
                          Empty), the dungeons the group needs most, and the
                          current run's bosses in order with who needs each drop.
                          Two people wanting one item shows in orange. Click a
                          dungeon to preview it.
        Quests            everyone's guide quests, ones someone is tracking first,
                          with Track and Show on map.
    Config (top tab): Display, Behavior and Co-op settings, and Reset to default.
  * Friends and groupmates only see each other if both have the beta. Friends
    talk by whisper and only friends-list names are heard; the group uses the
    party channel. Both can be turned off in Config > Co-op.
  * Loot warnings can say who else in the group needs the item.
  * Controller: D-pad moves, A picks, B closes, LB / RB switch pages, Y invites.
    The hint bar only shows in gamepad mode.
  * With Daylight UI on, the window takes Daylight UI's colours. Without it, it's
    a standard WoW window.

To go back: turn the beta off and the official Gear Trail on, then /reload.

Gear Trail 1.3.1 (WoW Forever 1.60.1)

Install
  Put the GearTrail folder in
  D:\ProgramFiles-D-Drive\World of Warcraft\_forever_\Interface\AddOns
  so you end up with ...\AddOns\GearTrail\GearTrail.toc, then restart the game.

Use
  1. Open the quest log (Daylight UI's journal on the world map). It now has a
     Gear Trail tab. Without Daylight UI, type /geartrail to open Gear Trail's
     own window.
  2. Pick Gear Trail, click "Paste code", paste the Gear Trail code from your class
     tab in the WoW Forever Class Guides doc, and click Load.
  3. Each piece of gear shows the next quest to pick up, who gives it, where, and the
     level it needs:
       Quests available                  - you can take it now (or have it already)
       Not available for your level yet  - with the level it needs
       Done                              - folded; click to open
       Not for this character            - other faction or class, if any
       Dungeon drops                     - folded; the guide's dungeon gear, with
                                           the boss and dungeon ("Have it" once
                                           it's in your bags, bank or worn)
     A quest marked "Out of date" is one Questie does not know (a wrong ID, or a quest
     Blizzard changed or removed). It still shows the guide's notes; fix the guide and
     paste a new code.
  4. Click a quest (A on the controller) to track it: the game's map pin and arrow,
     Forever Routes' arrow (while its guide window is open) and TomTom if you have it.
     A quest already in your log goes on the game's quest tracking instead.
     Click a tracked quest again (or pick Untrack) to stop: Gear Trail takes back
     its pin and arrows, and Forever Routes goes back to its own guide.
     Right-click a quest (X on the controller) for a small menu: Track (or Untrack),
     or Show on
     map, which opens the map on the quest giver's zone with a pin on the spot.

Rewards
  When a quest from your guide lets you choose a reward, the guide's item gets a gold
  border and a "Gear Trail tracked item" tag in the quest window. For a pick-one
  quest that lists several, each one is tagged. Any item from your guide (quest
  reward or dungeon drop) also gets a "Gear Trail Tracked Item" banner under its
  name, with a thick gold border and a soft gold glow round the tooltip.
  Only your class's main armor type counts (mail, then plate at 40 for Warriors
  and Paladins; leather, then mail at 40 for Hunters and Shamans; leather for
  Rogues and Druids; cloth for the rest). Other armor and weapons your class
  can't wield are never tagged, highlighted
  or called out on a loot roll, and are left out of the Dungeon drops list.
  Once an item is yours (in your bags, bank or worn), it's no longer tracked:
  no tags, no banner and no loot warning for it anywhere.

Dungeon drops
  The code also lists the guide's dungeon drops. In Dungeon Journal, each of them
  (and each quest reward from your guide) gets a gold border and a
  "Gear Trail tracked item" tag on its row in the loot lists. When one drops in a
  group, the loot roll gets the same gold border and tag (Daylight UI's roll cards
  or the game's own popup), chat says "Roll Need!" (or that you can't roll Need on
  it), and a gold warning box with a sound pops up
  above the chat window, where Battle.net toasts show. /geartrail alerts turns that
  warning off or on.

  Once an item is yours (bags, bank or worn), its tags go away. Dungeon Journal
  and the Dungeon drops list show it as a green "Have it" instead, and if it
  drops again, chat just says "You already own it."

Controller
  LB / RB switch tabs, the D-pad moves, A tracks a quest or opens/closes a section,
  X opens a quest's menu (Track / Show on map).

Commands
  /geartrail        open the tab (or its own window without Daylight UI)
  /geartrail clear  stop tracking
  /geartrail reset  remove this character's code
  /geartrail alerts turn the loot roll warning above the chat window off/on

Each character keeps its own code. When a guide's checklist changes, paste the new
code from the doc. Gear Trail never needs updating for new quests.

Needs: QuestieDB (comes with Questie). Works with Daylight UI, Forever Routes,
TomTom and Dungeon Journal; none of their files are changed.
