-- Gear Trail: the reward to pick.
--
-- When a quest from your guide asks you to choose a reward, the item the guide
-- names gets a gold border and a "Gear Trail tracked item" tag on its button.
-- For a pick-one quest that lists several (Trolls of a Feather), each of them does.
-- Any item from your guide (quest reward or dungeon drop) also gets a
-- "Gear Trail Tracked Item" banner under its name and a gold border and glow on
-- its tooltip, so it shows however the window is styled.

local _, ns = ...
local GT = ns.GT

local LABEL = "Gear Trail tracked item"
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
function GT.CanUse(item)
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
-- your bags, bank or worn, Gear Trail stops tagging it anywhere.
function GT.IsGuideItem(itemID, name)
    local listed = GT.GuideDrop(itemID, name) ~= nil
        or (type(name) == "string" and GT.GuideItems()[string.lower(name)] == true)
    if not listed then return false end
    if not GT.CanUse(itemID or name) then return false end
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
    local R = _G.QuestInfoRewardsFrame
    if type(R) == "table" and type(R.RewardButtons) == "table" then
        for _, b in ipairs(R.RewardButtons) do out[#out + 1] = b end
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
    t:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    local edge = t:CreateTexture(nil, "OVERLAY")
    edge:SetAllPoints()
    edge:SetColorTexture(1, 0.82, 0.1, 0.18)
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.text:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -4, 3)
    t.text:SetText(LABEL)
    t.text:SetTextColor(1, 0.82, 0.1)
    tags[b] = t
    return t
end

local function clear()
    for _, t in pairs(tags) do t:Hide() end
end

function GT.MarkRewards()
    clear()
    local qid = GetQuestID and GetQuestID()
    if not qid or qid == 0 then return 0 end
    local want = GT.GuideItems(qid)
    if not next(want) then return 0 end
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    local marked = 0
    for _, b in ipairs(rewardButtons()) do
        local id = b.GetID and b:GetID()
        if b.IsShown and b:IsShown() and b.type == "choice" and type(id) == "number" and id >= 1 and id <= n then
            local name = GetQuestItemInfo("choice", id)
            local link = GetQuestItemLink and GetQuestItemLink("choice", id)
            local rid = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or idOf(nil, name)
            if type(name) == "string" and want[string.lower(name)] and GT.CanUse(link or name)
                and not (rid and GT.HaveItem(rid)) then
                tagOf(b):Show()
                marked = marked + 1
            end
        end
    end
    return marked
end

-- Tooltips: any item from the guide gets a "Gear Trail Tracked Item" banner just
-- under the item's name (a gear icon, bigger bright gold text and a thin gold
-- line under it), a thick gold border and a soft gold glow round the tooltip.
-- It's all frames of ours laid over the tooltip, so whatever skin the tooltip
-- has stays. The name gets one empty line under it to make room for the banner.
local TIP_LABEL = "Gear Trail Tracked Item"
local TIP_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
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
    m = CreateFrame("Frame", nil, tip)
    m:SetAllPoints(tip)
    m:SetFrameLevel((tip:GetFrameLevel() or 1) + 5)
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
    if b.icon.SetTexCoord then b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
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

local function onItem(tip)
    if not (tip and tip.GetItem) then return end
    local ok, name, link = pcall(tip.GetItem, tip)
    if not ok or type(name) ~= "string" then hideMark(tip); return end
    local id = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or nil
    if not GT.IsGuideItem(id, name) then hideMark(tip); return end
    local m = markOf(tip)
    local b = m.banner
    local l1 = nameLine(tip)
    b:ClearAllPoints()
    if l1 and l1.GetText then
        -- Room under the name: one empty line in the name's own text.
        local t = l1:GetText()
        if type(t) == "string" and not string.find(t, "\n", 1, true) then l1:SetText(t .. "\n ") end
        b:SetPoint("BOTTOMLEFT", l1, "BOTTOMLEFT", 0, 0)
    else
        -- A tooltip without named lines: the banner can't sit under the name,
        -- so the note goes at the bottom as a plain line instead.
        tip:AddLine(TIP_LABEL, GOLD[1], GOLD[2], GOLD[3])
        b:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -26)
    end
    if l1 then b:Show() else b:Hide() end
    -- Wide enough for the banner.
    local w = (b.text.GetStringWidth and b.text:GetStringWidth() or 170) + 15 + 5 + 26
    if tip.SetMinimumWidth then pcall(tip.SetMinimumWidth, tip, w) end
    m:Show()
    if tip.Show then tip:Show() end   -- resize for the room made
end
GT.OnTooltipItem = onItem

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("QUEST_COMPLETE")
f:RegisterEvent("QUEST_FINISHED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if type(QuestInfo_Display) == "function" then
            hooksecurefunc("QuestInfo_Display", function() pcall(GT.MarkRewards) end)
        end
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
        elseif GameTooltip and GameTooltip.HookScript then
            GameTooltip:HookScript("OnTooltipSetItem", onItem)
            if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", onItem) end
        end
    elseif event == "QUEST_COMPLETE" then
        C_Timer.After(0, function() pcall(GT.MarkRewards) end)
    else
        clear()
    end
end)
