-- Loot Trail: the reward to pick.
--
-- When a quest from your guide asks you to choose a reward, the item the guide
-- names gets a gold border and a "Loot Trail tracked item" tag on its button.
-- For a pick-one quest that lists several (Trolls of a Feather), each of them does.
-- Any item from your guide (quest reward or dungeon drop) also gets a
-- "Loot Trail Tracked Item" banner under its name and a gold border and glow on
-- its tooltip, so it shows however the window is styled.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

local LABEL = "Loot Trail tracked item"
local tags = {}

-- "Robes of Servitude, Abyss Shard or Soul Harvester" -> the three names.
function GT.ItemNames(text)
    local out = {}
    if type(text) ~= "string" or text == "" then return out end
    text = string.gsub(text, "%s+or%s+", ",")
    for name in string.gmatch(text, "[^,]+") do
        name = string.gsub(name, "^%s+", ""):gsub("%s+$", "")
        name = string.gsub(name, "%s*%(.-%)$", "")   -- "(pick one)" and the like
        if name ~= "" then out[string.lower(name)] = true end
    end
    return out
end

-- The guide's item names for one quest, or for every quest in the guide.
function GT.GuideItems(questID)
    local guide = GT.ActiveGuide and GT.ActiveGuide()
    local out = {}
    if not guide then return out end
    for _, e in ipairs(guide.entries) do
        if not questID or e.id == questID then
            for n in pairs(GT.ItemNames(e.item)) do out[n] = true end
        end
    end
    if not questID then
        for _, d in ipairs(guide.drops or {}) do out[string.lower(d.item)] = true end
    end
    return out
end

-- The guide's dungeon drop for an item (by ID, or by name when the guide has no ID).
function GT.GuideDrop(itemID, name)
    local guide = GT.ActiveGuide and GT.ActiveGuide()
    if not guide then return nil end
    itemID = tonumber(itemID)
    local lname = type(name) == "string" and string.lower(name) or nil
    for _, d in ipairs(guide.drops or {}) do
        if (itemID and d.itemID > 0 and d.itemID == itemID) or (lname and string.lower(d.item) == lname) then
            return d
        end
    end
    return nil
end

-- Any item in the guide: a quest reward or a dungeon drop.
-- What each class can wear and wield (Classic: every armor and weapon type the
-- class can use or learn). Item class 4 is armor, 2 is weapons; the numbers are
-- the game's subclasses.
local ARMOR = { CLOTH = 1, LEATHER = 2, MAIL = 3, PLATE = 4, SHIELD = 6, LIBRAM = 7, IDOL = 8, TOTEM = 9 }
local W = { AXE1 = 0, AXE2 = 1, BOW = 2, GUN = 3, MACE1 = 4, MACE2 = 5, POLEARM = 6, SWORD1 = 7, SWORD2 = 8,
    STAFF = 10, FIST = 13, DAGGER = 15, THROWN = 16, CROSSBOW = 18, WAND = 19 }
local function set(...) local t = {}; for _, v in ipairs({ ... }) do t[v] = true end; return t end
local CAN = {
    WARRIOR = { armor = set(1, 2, 3, 4, 6), weapon = set(W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.SWORD1, W.SWORD2, W.POLEARM, W.STAFF, W.FIST, W.DAGGER, W.BOW, W.GUN, W.CROSSBOW, W.THROWN) },
    PALADIN = { armor = set(1, 2, 3, 4, 6, ARMOR.LIBRAM), weapon = set(W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.SWORD1, W.SWORD2, W.POLEARM) },
    HUNTER  = { armor = set(1, 2, 3), weapon = set(W.AXE1, W.AXE2, W.SWORD1, W.SWORD2, W.POLEARM, W.STAFF, W.FIST, W.DAGGER, W.BOW, W.GUN, W.CROSSBOW, W.THROWN) },
    ROGUE   = { armor = set(1, 2), weapon = set(W.DAGGER, W.FIST, W.MACE1, W.SWORD1, W.BOW, W.GUN, W.CROSSBOW, W.THROWN) },
    PRIEST  = { armor = set(1), weapon = set(W.MACE1, W.STAFF, W.DAGGER, W.WAND) },
    SHAMAN  = { armor = set(1, 2, 3, 6, ARMOR.TOTEM), weapon = set(W.AXE1, W.AXE2, W.MACE1, W.MACE2, W.STAFF, W.FIST, W.DAGGER) },
    MAGE    = { armor = set(1), weapon = set(W.SWORD1, W.STAFF, W.DAGGER, W.WAND) },
    WARLOCK = { armor = set(1), weapon = set(W.SWORD1, W.STAFF, W.DAGGER, W.WAND) },
    DRUID   = { armor = set(1, 2, ARMOR.IDOL), weapon = set(W.MACE1, W.MACE2, W.STAFF, W.FIST, W.DAGGER) },
}
GT.CAN = CAN

-- The armor each class should roll Need on: its main type, not everything it can
-- wear (a Paladin can wear leather, but a Rogue or Druid wants it more). Mail and
-- plate wearers move up a type at level 40; from then on the type below still
-- counts too, since leveling gear in the 40s is often the old type.
local MAIN = {
    WARRIOR = { 3, 4 }, PALADIN = { 3, 4 },   -- mail, then plate at 40
    HUNTER  = { 2, 3 }, SHAMAN  = { 2, 3 },   -- leather, then mail at 40
    ROGUE   = { 2 },    DRUID   = { 2 },      -- leather
    PRIEST  = { 1 },    MAGE    = { 1 },  WARLOCK = { 1 },   -- cloth
}
GT.MAIN_ARMOR = MAIN

local function mainArmor(class, level)
    local m = MAIN[class or ""]
    if not m then return nil end
    if #m == 1 then return { [m[1]] = true } end
    if (level or 1) >= 40 then return { [m[1]] = true, [m[2]] = true } end
    return { [m[1]] = true }
end

-- Whether this item is for this character: weapons it can wield, and armor of
-- its main type (see MAIN); shields, librams, idols and totems for the classes
-- that use them. Rings, necks, trinkets, cloaks, off-hand frills and anything
-- that isn't armor or a weapon: yes. An item the game can't describe yet: yes.
-- listed: the item is in your guide. The guide was made for your class, so any
-- armor type up to your main one counts (a Paladin's guide can pick a leather
-- piece at 20; only "not the main type" is for items the guide doesn't name).
function GT.CanUse(item, listed)
    if item == nil then return true end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return true end
    local ok, id, _, _, equipLoc, _, classID, subID = pcall(info, item)
    if not ok or not id then return true end
    if equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_HOLDABLE" or equipLoc == "INVTYPE_NECK"
        or equipLoc == "INVTYPE_FINGER" or equipLoc == "INVTYPE_TRINKET" or equipLoc == "INVTYPE_TABARD"
        or equipLoc == "INVTYPE_BODY" then return true end
    local _, class = UnitClass("player")
    local can = CAN[class or ""]
    if not can then return true end
    if classID == 4 then
        if subID == 0 then return true end          -- miscellaneous
        if subID >= 1 and subID <= 4 then
            local main = mainArmor(class, UnitLevel and UnitLevel("player"))
            if listed and main then
                local top = 0
                for t in pairs(main) do if t > top then top = t end end
                return subID <= top
            end
            return main ~= nil and main[subID] == true
        end
        return can.armor[subID] == true
    elseif classID == 2 then
        if subID == 14 or subID == 20 then return true end   -- miscellaneous, fishing pole
        return can.weapon[subID] == true
    end
    return true
end

-- The item's ID, from the ID or (when only the name is known) the name.
local function idOf(itemID, name)
    itemID = tonumber(itemID)
    if itemID and itemID > 0 then return itemID end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if info and type(name) == "string" then
        local ok, id = pcall(info, name)
        if ok and tonumber(id) then return tonumber(id) end
    end
    return nil
end
GT.ItemIDOf = idOf

-- A tracked item: in the guide, for this class, and not yours yet. Once it's in
-- your bags, bank or worn, Loot Trail stops tagging it anywhere.
function GT.IsGuideItem(itemID, name)
    if GT.glowItem and tonumber(itemID) == GT.glowItem then return true end   -- /ltrail glowtest
    local listed = GT.GuideDrop(itemID, name) ~= nil
        or (type(name) == "string" and GT.GuideItems()[string.lower(name)] == true)
    if not listed then return false end
    if not GT.CanUse(itemID or name, true) then return false end
    local id = idOf(itemID, name)
    -- Second result: true when it's a guide item you already own.
    if id and GT.HaveItem(id) then return false, true end
    return true
end

-- In your bags, bank or worn.
function GT.HaveItem(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return false end
    local count = 0
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, itemID, true)
        if ok then count = n or 0 end
    elseif GetItemCount then
        local ok, n = pcall(GetItemCount, itemID, true)
        if ok then count = n or 0 end
    end
    if count > 0 then return true end
    if IsEquippedItem then
        local ok, yes = pcall(IsEquippedItem, itemID)
        if ok and yes then return true end
    end
    return false
end

local function rewardButtons()
    local out = {}
    -- The quest giver's window, and the world map's quest details.
    for _, R in ipairs({ _G.QuestInfoRewardsFrame, _G.MapQuestInfoRewardsFrame }) do
        if type(R) == "table" and type(R.RewardButtons) == "table" then
            for _, b in ipairs(R.RewardButtons) do out[#out + 1] = b end
        end
    end
    for i = 1, 10 do
        for _, name in ipairs({ "QuestInfoRewardsFrameQuestInfoItem" .. i, "QuestInfoItem" .. i }) do
            local b = _G[name]
            if type(b) == "table" then
                local have = false
                for _, x in ipairs(out) do if x == b then have = true break end end
                if not have then out[#out + 1] = b end
            end
        end
    end
    return out
end

local function tagOf(b)
    local t = tags[b]
    if t then return t end
    t = CreateFrame("Frame", nil, b)
    t:SetAllPoints(b)
    t:SetFrameLevel((b:GetFrameLevel() or 1) + 30)   -- over any skin drawn on the button
    local edge = t:CreateTexture(nil, "OVERLAY")
    edge:SetAllPoints()
    edge:SetColorTexture(1, 0.82, 0.1, 0.18)
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.text:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -4, 3)
    t.text:SetText(LABEL)
    t.text:SetTextColor(1, 0.82, 0.1)
    -- A gold border round the reward, like the tooltip's (in the tag colour set in Config).
    t.border = {}
    for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
        { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
        local e = t:CreateTexture(nil, "OVERLAY", nil, 7)
        e:SetPoint(pts[1], t, pts[1]); e:SetPoint(pts[2], t, pts[2])
        if pts[3] == "h" then e:SetHeight(2) else e:SetWidth(2) end
        t.border[i] = e
    end
    -- Coloured now (a new frame is already shown, so OnShow wouldn't run) and on every show.
    local function paint(self)
        local r, g, bl = 1, 0.84, 0.1
        if GT.TagRGB then local ok, a1, a2, a3 = pcall(GT.TagRGB); if ok and a1 then r, g, bl = a1, a2, a3 end end
        for _, e in ipairs(self.border) do e:SetColorTexture(r, g, bl, 1) end
    end
    paint(t)
    t:SetScript("OnShow", paint)
    tags[b] = t
    return t
end

local function clear()
    for _, t in pairs(tags) do t:Hide() end
end

-- The quest on show and its rewards: the quest giver's window (accepting or
-- handing in), or the quest log's details. Both the rewards you pick from and
-- the ones every hand-in gives are looked at.
local function shownQuest()
    local Q = _G.QuestInfoFrame
    local fromLog = type(Q) == "table" and Q.questLog and true or false
    local qid
    if fromLog then
        if C_QuestLog and C_QuestLog.GetSelectedQuest then
            local ok, id = pcall(C_QuestLog.GetSelectedQuest); if ok then qid = id end
        end
    elseif GetQuestID then
        local ok, id = pcall(GetQuestID); if ok then qid = id end
    end
    return qid, fromLog
end

local function count(kind, qid, fromLog)
    local fn
    if fromLog then fn = kind == "choice" and GetNumQuestLogChoices or GetNumQuestLogRewards
    else fn = kind == "choice" and GetNumQuestChoices or GetNumQuestRewards end
    if type(fn) ~= "function" then return 0 end
    local ok, n = pcall(fn, qid)
    return ok and tonumber(n) or 0
end

local function itemAt(kind, id, qid, fromLog)
    local name, link
    if fromLog then
        if GetQuestLogItemLink then local ok, l = pcall(GetQuestLogItemLink, kind, id, qid); if ok then link = l end end
        local fn = kind == "choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
        if type(fn) == "function" then local ok, n = pcall(fn, id, qid); if ok then name = n end end
    else
        if GetQuestItemLink then local ok, l = pcall(GetQuestItemLink, kind, id); if ok then link = l end end
        if GetQuestItemInfo then local ok, n = pcall(GetQuestItemInfo, kind, id); if ok then name = n end end
    end
    if type(name) ~= "string" and type(link) == "string" then name = string.match(link, "%[(.-)%]") end
    return name, link
end

function GT.MarkRewards(report)
    clear()
    local marked = 0
    local say = report and GT.Say or function() end
    -- Each reward frame on its own: the world map's quest details are always the
    -- quest log's (its selected quest), the quest giver's window is whichever
    -- QuestInfo last drew.
    local Q = _G.QuestInfoFrame
    local frames = {
        { _G.MapQuestInfoRewardsFrame, true },
        { _G.QuestInfoRewardsFrame, type(Q) == "table" and Q.questLog and true or false },
    }
    for _, fr in ipairs(frames) do
        local R, fromLog = fr[1], fr[2]
        say(string.format("Reward check: %s %s.", fr[1] == _G.MapQuestInfoRewardsFrame and "map rewards" or "quest window rewards",
            type(R) ~= "table" and "not found" or (R.IsVisible and not R:IsVisible()) and "hidden" or "showing"))
        if type(R) == "table" and (not R.IsVisible or R:IsVisible()) then
            local qid
            if fromLog then
                if C_QuestLog and C_QuestLog.GetSelectedQuest then
                    local ok, id = pcall(C_QuestLog.GetSelectedQuest); if ok then qid = id end
                end
                local D = _G.QuestMapFrame and _G.QuestMapFrame.DetailsFrame
                if (not qid or qid == 0) and type(D) == "table" then qid = D.questID end
            elseif GetQuestID then
                local ok, id = pcall(GetQuestID); if ok then qid = id end
            end
            local want = qid and qid ~= 0 and GT.GuideItems(qid) or {}
            local nw = 0; for _ in pairs(want) do nw = nw + 1 end
            say(string.format("Reward check: quest %s, %d guide item(s) for it.", tostring(qid), nw))
            if next(want) then
                local have = { choice = count("choice", qid, fromLog), reward = count("reward", qid, fromLog) }
                local list = type(R.RewardButtons) == "table" and R.RewardButtons or {}
                if R == _G.QuestInfoRewardsFrame then list = rewardButtons() end
                say(string.format("Reward check: %d button(s), %d choice(s), %d fixed.", #list, have.choice or 0, have.reward or 0))
                for _, btn in ipairs(list) do
                    local id = btn.GetID and btn:GetID()
                    local kind = btn.type
                    if btn.IsShown and btn:IsShown() and (kind == "choice" or kind == "reward") and type(id) == "number" and id >= 1 then
                        local name, link
                        if id <= (have[kind] or 0) then name, link = itemAt(kind, id, qid, fromLog) end
                        -- The name the button shows, when the game's lookup has none.
                        if type(name) ~= "string" then
                            local fs = btn.Name or (btn.GetName and btn:GetName() and _G[btn:GetName() .. "Name"])
                            if fs and fs.GetText then name = fs:GetText() end
                        end
                        local rid = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or idOf(nil, name)
                        say(string.format("Reward check: %s %d = %s (in guide %s).", kind, id, tostring(name),
                            type(name) == "string" and want[string.lower(name)] and "yes" or "no"))
                        if type(name) == "string" and want[string.lower(name)] and GT.CanUse(link or name, true)
                            and not (rid and GT.HaveItem(rid)) then
                            tagOf(btn):Show()
                            marked = marked + 1
                        end
                    end
                end
            end
        end
    end
    return marked
end

-- Daylight UI's talk window --------------------------------------------------------
-- With Daylight UI, quests are offered and handed in through its own talk window,
-- not the game's: its reward tiles get the same tag, on the accept page and the
-- hand-in page alike. Nothing of Daylight UI's is changed: after it fills a page,
-- the tiles it laid out are read and tagged.
local function dlTiles(page)
    local out = {}
    local list = type(page) == "table" and (page.pieces or (page.stack and page.stack.pieces)) or nil
    for _, b in ipairs(type(list) == "table" and list or {}) do
        if type(b) == "table" and type(b.spec) == "table" and b.IsShown then out[#out + 1] = b end
    end
    return out
end

function GT.MarkDaylightRewards(page)
    local tiles = dlTiles(page)
    for _, b in ipairs(tiles) do if tags[b] then tags[b]:Hide() end end
    local qid = GetQuestID and GetQuestID()
    if not qid or qid == 0 then return 0 end
    local want = GT.GuideItems(qid)
    if not next(want) then return 0 end
    local marked = 0
    for _, b in ipairs(tiles) do
        local spec = b.spec
        local link
        if type(spec.link) == "function" then local ok, l = pcall(spec.link); if ok then link = l end end
        local name = type(link) == "string" and string.match(link, "%[(.-)%]") or spec.name
        local rid = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or idOf(nil, name)
        if b:IsShown() and type(name) == "string" and want[string.lower(name)] and GT.CanUse(link or name, true)
            and not (rid and GT.HaveItem(rid)) then
            tagOf(b):Show()
            marked = marked + 1
        end
    end
    return marked
end

-- Daylight UI's quest log: its quest page draws the rewards as its own tiles
-- (the game's reward buttons stay hidden). While that page is open its tiles are
-- read a few times a second and any guide item you don't have yet gets the tag.
local function markJournalTiles()
    local J = _G.DaylightUIQuestJournal
    local page = type(J) == "table" and J.quest
    if not (type(page) == "table" and page.IsVisible and page:IsVisible()) then return 0 end
    local tiles = dlTiles(page)
    local marked = 0
    for _, b in ipairs(tiles) do
        local spec = b.spec
        local show = false
        if b:IsShown() and type(spec.link) == "function" then
            local ok, link = pcall(spec.link)
            local name = type(link) == "string" and string.match(link, "%[(.-)%]") or spec.name
            local rid = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or nil
            if type(name) == "string" and GT.IsGuideItem(rid, name) then show = true end
        end
        if show then tagOf(b):Show(); marked = marked + 1
        elseif tags[b] then tags[b]:Hide() end
    end
    return marked
end
GT.MarkJournalRewards = markJournalTiles
do
    local w, acc = CreateFrame("Frame"), 0
    w:SetScript("OnUpdate", function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.25 then return end
        acc = 0
        if _G.DaylightUIQuestJournal then pcall(markJournalTiles) end
    end)
end

local dlHooked = {}
local function hookDaylight()
    local D = _G.DaylightUI
    local W = type(D) == "table" and type(D.Npc) == "table" and D.Npc.Window
    if type(W) ~= "table" then return false end
    local function after(page) pcall(GT.MarkDaylightRewards, page) end
    for _, t in ipairs({ W, W.TALK, W.SCENE_TALK }) do
        if type(t) == "table" and type(t.Fill) == "function" and not dlHooked[t] then
            dlHooked[t] = true
            hooksecurefunc(t, "Fill", after)
        end
    end
    return true
end
GT.HookDaylightRewards = hookDaylight

-- Tooltips: any item from the guide gets a "Loot Trail Tracked Item" banner just
-- under the item's name (a gear icon, bigger bright gold text and a thin gold
-- line under it), a thick gold border and a soft gold glow round the tooltip.
-- It's all frames of ours laid over the tooltip, so whatever skin the tooltip
-- has stays. The name gets one empty line under it to make room for the banner.
local TIP_LABEL = "Loot Trail Tracked Item"
local TIP_ICON = "Interface\\AddOns\\LootTrail\\Media\\IconSmall"   -- the Loot Trail badge
local GOLD = { 1, 0.84, 0.1 }
local BORDER, GLOW = 3, 10
local tipMarks = setmetatable({}, { __mode = "k" })

local function nameLine(tip)
    local n = tip.GetName and tip:GetName()
    return n and _G[n .. "TextLeft1"] or nil
end

local function hideMark(tip)
    local m = tipMarks[tip]
    if m and m:IsShown() then
        m:Hide()
        if tip.SetMinimumWidth then pcall(tip.SetMinimumWidth, tip, 0) end
    end
end

local function gradient(t, dir, a1, a2)
    t:SetColorTexture(1, 1, 1, 1)
    local ok = CreateColor and pcall(t.SetGradient, t, dir,
        CreateColor(GOLD[1], GOLD[2], GOLD[3], a1), CreateColor(GOLD[1], GOLD[2], GOLD[3], a2))
    if not ok then t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], (a1 + a2) / 2) end
end

local function markOf(tip)
    local m = tipMarks[tip]
    if m then return m end
    -- Not a child of the tooltip: Daylight UI's rich tooltips fade out every
    -- other add-on's frame on the tooltip (and redraw their lines in its card),
    -- which hid this. It sits over the tooltip instead and follows it.
    m = CreateFrame("Frame", nil, UIParent)
    m:SetAllPoints(tip)
    m:SetFrameStrata("TOOLTIP")
    m:SetFrameLevel((GT.Ask(tip, "GetFrameLevel") or 1) + 100)
    m.tip = tip
    if m.EnableMouse then m:EnableMouse(false) end
    local fill = m:CreateTexture(nil, "OVERLAY", nil, 5)
    fill:SetAllPoints()
    fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.07)
    -- Thick border.
    local e = {}
    for i = 1, 4 do
        e[i] = m:CreateTexture(nil, "OVERLAY", nil, 7)
        e[i]:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(BORDER)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(BORDER)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(BORDER)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(BORDER)
    -- Soft glow just outside it, fading out.
    local g = {}
    for i = 1, 4 do g[i] = m:CreateTexture(nil, "BACKGROUND") end
    g[1]:SetPoint("BOTTOMLEFT", m, "TOPLEFT", -GLOW, 0); g[1]:SetPoint("BOTTOMRIGHT", m, "TOPRIGHT", GLOW, 0); g[1]:SetHeight(GLOW)
    gradient(g[1], "VERTICAL", 0.45, 0)
    g[2]:SetPoint("TOPLEFT", m, "BOTTOMLEFT", -GLOW, 0); g[2]:SetPoint("TOPRIGHT", m, "BOTTOMRIGHT", GLOW, 0); g[2]:SetHeight(GLOW)
    gradient(g[2], "VERTICAL", 0, 0.45)
    g[3]:SetPoint("TOPRIGHT", m, "TOPLEFT", 0, 0); g[3]:SetPoint("BOTTOMRIGHT", m, "BOTTOMLEFT", 0, 0); g[3]:SetWidth(GLOW)
    gradient(g[3], "HORIZONTAL", 0, 0.45)
    g[4]:SetPoint("TOPLEFT", m, "TOPRIGHT", 0, 0); g[4]:SetPoint("BOTTOMLEFT", m, "BOTTOMRIGHT", 0, 0); g[4]:SetWidth(GLOW)
    gradient(g[4], "HORIZONTAL", 0.45, 0)
    -- The banner under the name.
    local b = CreateFrame("Frame", nil, m)
    b:SetHeight(16)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(15, 15)
    b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.icon:SetTexture(TIP_ICON)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
    b.text:SetText(TIP_LABEL)
    b.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    if b.text.SetShadowColor then b.text:SetShadowColor(0, 0, 0, 1); b.text:SetShadowOffset(1, -1) end
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
    b.line:SetHeight(1)
    b.line:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    b.line:SetPoint("RIGHT", m, "RIGHT", -10, 0)
    m.banner = b
    m.fill, m.edges, m.glow, m.gtColor = fill, e, g, "gold"
    m:Hide()
    tipMarks[tip] = m
    -- Gone with the tooltip, or when it's reused for something else.
    if tip.HookScript then
        tip:HookScript("OnHide", hideMark)
        pcall(tip.HookScript, tip, "OnTooltipCleared", hideMark)
    end
    return m
end
GT.TooltipMark = markOf

-- /ltrail tipcheck: the next item tooltip says, in chat, each step of the
-- check, so a tag that doesn't show can be traced.
local function tipCheck(tip, name, id)
    if not GT.tipCheck then return end
    GT.tipCheck = nil
    local guide = GT.ActiveGuide and GT.ActiveGuide()
    local lname = type(name) == "string" and string.lower(name) or "?"
    local listed = GT.GuideDrop(id, name) ~= nil or GT.GuideItems()[lname] == true
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local okI, _, _, _, equip, _, cls, sub = pcall(info or function() end, id or name)
    local card = GT.TooltipCard(tip, tipMarks[tip])
    GT.Say(string.format("Tooltip check: %s (id %s) on %s. Guide loaded: %s. In the guide: %s. Wearable: %s (class %s, type %s, %s). Owned: %s.",
        tostring(name), tostring(id), tostring(tip.GetName and tip:GetName() or "?"), guide and "yes" or "NO",
        listed and "yes" or "NO", GT.CanUse(id or name, true) and "yes" or "NO", tostring(cls), tostring(sub), tostring(equip),
        (id and GT.HaveItem(id)) and "YES" or "no"))
    GT.Say(string.format("Tooltip check: banner %s, glow %s, Daylight card %s.",
        GT.Opt("tipBanner") and "on" or "OFF", GT.Opt("tipGlow") and "on" or "OFF", card and "found" or "not found"))
end

-- The item a tooltip shows: its name and ID. For an item that isn't yours yet (in a
-- loot window or a loot roll) the game's own GetItem can come back empty, because it
-- looks the item up by its unique ID among the items you hold. The tooltip's data
-- still has the item's ID and link.
local function tipItem(tip, data)
    local name, link, id
    if tip.GetItem then
        local ok, n, l = pcall(tip.GetItem, tip)
        if ok then name, link = GT.Plain(n), GT.Plain(l) end
    end
    if type(data) ~= "table" and tip.GetPrimaryTooltipData then
        local ok, d = pcall(tip.GetPrimaryTooltipData, tip)
        data = ok and d or nil
    end
    id = link and tonumber(string.match(link, "item:(%d+)")) or nil
    if not id and type(data) == "table" then
        link = GT.Plain(data.hyperlink)
        id = link and tonumber(string.match(link, "item:(%d+)")) or nil
        if not id and not GT.IsSecret(data.id) then id = tonumber(data.id) end
    end
    if id and not name and C_Item and C_Item.GetItemNameByID then
        local ok, n = pcall(C_Item.GetItemNameByID, id)
        name = ok and GT.Plain(n) or nil
    end
    return name, id
end

local function onItem(tip, data)
    if not tip then return end
    local name, id = tipItem(tip, data)
    if not name and not id then hideMark(tip); return end
    if GT.tipCheck then pcall(tipCheck, tip, name, id) end
    if not GT.IsGuideItem(id, name) then hideMark(tip); return end
    local banner, glow = GT.Opt("tipBanner"), GT.Opt("tipGlow")
    if not banner and not glow then hideMark(tip); return end
    local m = markOf(tip)
    -- Tag colour, and which parts show (Config: Display).
    GOLD[1], GOLD[2], GOLD[3] = GT.TagRGB()
    if m.gtColor ~= GT.Opt("tagColor") then
        m.gtColor = GT.Opt("tagColor")
        m.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.07)
        for _, e in ipairs(m.edges) do e:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end
        gradient(m.glow[1], "VERTICAL", 0.45, 0); gradient(m.glow[2], "VERTICAL", 0, 0.45)
        gradient(m.glow[3], "HORIZONTAL", 0, 0.45); gradient(m.glow[4], "HORIZONTAL", 0.45, 0)
        m.banner.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        m.banner.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
    end
    m.fill:SetShown(glow)
    for _, e in ipairs(m.edges) do e:SetShown(glow) end
    for _, e in ipairs(m.glow) do e:SetShown(glow) end
    local b = m.banner
    local l1 = nameLine(tip)
    b:ClearAllPoints()
    -- Above anything another add-on draws over the tooltip (Daylight UI's card).
    m:SetFrameLevel((GT.Ask(tip, "GetFrameLevel") or 1) + 100)
    if m.SetScale and tip.GetEffectiveScale and UIParent.GetEffectiveScale then
        -- Same size of lines and banner as the tooltip's own scale.
        local ok, sc = pcall(function() return GT.Ask(tip, "GetEffectiveScale") / GT.Ask(UIParent, "GetEffectiveScale") end)
        if ok and type(sc) == "number" and sc > 0 then m:SetScale(sc) end
    end
    local card = GT.TooltipCard(tip, m)
    if b.bg then b.bg:SetShown(card ~= nil) end
    if card then
        -- Daylight UI draws its own card over the game's lines, so the banner
        -- hangs just under the tooltip as a small tab instead.
        if not b.bg then
            b.bg = b:CreateTexture(nil, "BACKGROUND")
            b.bg:SetPoint("TOPLEFT", b, "TOPLEFT", -6, 3); b.bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -5)
            b.bg:SetColorTexture(0.07, 0.06, 0.05, 0.95)
        end
        b.bg:Show()
        b:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 8, -6)
        b:SetWidth((b.text.GetStringWidth and b.text:GetStringWidth() or 170) + 22)
        b:SetShown(banner and true or false)
        m:Show()
        return
    end
    if l1 and l1.GetText then
        -- Room under the name: one empty line in the name's own text.
        local t = GT.Ask(l1, "GetText")
        if banner and type(t) == "string" and not string.find(t, "\n", 1, true) then l1:SetText(t .. "\n ") end
        b:SetPoint("BOTTOMLEFT", l1, "BOTTOMLEFT", 0, 0)
    else
        -- A tooltip without named lines: the banner can't sit under the name,
        -- so the note goes at the bottom as a plain line instead.
        if banner then tip:AddLine(TIP_LABEL, GOLD[1], GOLD[2], GOLD[3]) end
        b:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -26)
    end
    if l1 and banner then b:Show() else b:Hide() end
    -- Wide enough for the banner.
    local w = (b.text.GetStringWidth and b.text:GetStringWidth() or 170) + 15 + 5 + 26
    if tip.SetMinimumWidth then pcall(tip.SetMinimumWidth, tip, w) end
    m:Show()
    if tip.Show then tip:Show() end   -- resize for the room made
end
GT.OnTooltipItem = onItem

-- A card another add-on lays over the whole tooltip (Daylight UI's rich
-- tooltips): a shown child frame the tooltip's size that isn't ours.
function GT.TooltipCard(tip, mine)
    if not (tip and tip.GetChildren) then return nil end
    local tw, th = GT.Ask(tip, "GetWidth"), GT.Ask(tip, "GetHeight")
    if type(tw) ~= "number" or type(th) ~= "number" then return nil end
    for _, c in ipairs(GT.Kids(tip)) do
        if c ~= mine and GT.Ask(c, "IsShown") then
            local w, h = GT.Ask(c, "GetWidth"), GT.Ask(c, "GetHeight")
            if type(w) == "number" and type(h) == "number" and w > 100 and math.abs(w - tw) < 3 and math.abs(h - th) < 3 then
                return c
            end
        end
    end
    return nil
end

-- Daylight UI shows its card a moment after the item is set: look again then.
local function onItemLate(tip, data)
    onItem(tip, data)
    if C_Timer and C_Timer.After then C_Timer.After(0, function() if GT.Ask(tip, "IsShown") then pcall(onItem, tip) end end) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("QUEST_COMPLETE")
f:RegisterEvent("QUEST_DETAIL")
f:RegisterEvent("QUEST_FINISHED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- Daylight UI sets up its talk window as it starts: looked for a few times.
        local tries = 0
        local function look()
            tries = tries + 1
            local ok, done = pcall(hookDaylight)
            if not (ok and done) and tries < 10 then C_Timer.After(2, look) end
        end
        C_Timer.After(0, look)   -- after the tooltip and reward hooks below, so they're never skipped
        if type(QuestInfo_Display) == "function" then
            hooksecurefunc("QuestInfo_Display", function()
                pcall(GT.MarkRewards)
                -- Again once item names have loaded and any skin has redrawn.
                C_Timer.After(0.2, function() pcall(GT.MarkRewards) end)
            end)
        end
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItemLate)
        elseif GameTooltip and GameTooltip.HookScript then
            GameTooltip:HookScript("OnTooltipSetItem", function(tip) onItem(tip) end)
            if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", function(tip) onItem(tip) end) end
        end
    elseif event == "QUEST_COMPLETE" or event == "QUEST_DETAIL" then
        C_Timer.After(0, function() pcall(GT.MarkRewards) end)
    else
        clear()
    end
end)
