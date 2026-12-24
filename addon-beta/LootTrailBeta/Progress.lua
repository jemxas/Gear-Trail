-- Loot Trail: progress touches (1.6).
--
-- - Each guide item's level (the level the game says you need to wear it) and
--   whether it's Bind on Equip (so it might be on the Auction House).
-- - New gear unlocked: when you reach the level for guide gear, the same warning
--   box and sound as Roll Need, and a gold NEW tag on it in the Loot Trail window.
--   Hovering it dims the tag; the next time the window opens, dimmed tags are gone.
-- - Milestone complete: every piece of a milestone collected gives a gold crown on
--   its tab and a popup with a victory sound of its own.
-- - Zone line: entering a zone with guide gear says "N items in this zone" in chat.
-- - Crafting: crafted guide gear, with materials read from your own profession
--   window and counted from your bags.
-- - Talent highlights: the talent your guide says to take next gets a gold box in
--   the game's talent window.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

local P = {}   -- this file's helpers, kept in one table

-- The bubbles' colors, from the window's palette: gold NEW, purple Lv, green AH.
GT.BADGE = {
    gold = { 0.949, 0.722, 0.322 }, goldBg = { 0.949, 0.722, 0.322, 0.25 },
    purple = { 0.663, 0.545, 0.878 }, purpleInk = { 0.89, 0.85, 0.98 }, purpleBg = { 0.663, 0.545, 0.878, 0.16 },
    green = { 0.55, 0.85, 0.55 }, greenBg = { 0.55, 0.85, 0.55, 0.16 },
    copper = { 0.851, 0.573, 0.353 }, copperInk = { 0.94, 0.725, 0.541 }, copperBg = { 0.851, 0.573, 0.353, 0.16 },
}

function P.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

function P.Lower(s) return type(s) == "string" and string.lower(s) or "" end

-- Saved per character: { guides = { [guide] = { unlocked, new, crowns, seedLevel, crownSeeded } }, recipes, scanned }.
function P.Char()
    LootTrailBetaCharDB = type(LootTrailBetaCharDB) == "table" and LootTrailBetaCharDB or {}
    local c = LootTrailBetaCharDB
    c.lt16 = type(c.lt16) == "table" and c.lt16 or {}
    local s = c.lt16
    s.guides = type(s.guides) == "table" and s.guides or {}
    s.recipes = type(s.recipes) == "table" and s.recipes or {}
    s.scanned = type(s.scanned) == "table" and s.scanned or {}
    -- The first 1.6 beta could save other players' linked professions: start over once.
    if s.recipesV ~= 2 then s.recipes, s.scanned, s.recipesV = {}, {}, 2 end
    return s
end
function P.Book(g)
    local s = P.Char()
    local k = (g.title or "") .. "|" .. (g.madeBy or "")
    s.guides[k] = type(s.guides[k]) == "table" and s.guides[k] or {}
    local b = s.guides[k]
    b.unlocked = type(b.unlocked) == "table" and b.unlocked or {}
    b.new = type(b.new) == "table" and b.new or {}
    b.crowns = type(b.crowns) == "table" and b.crowns or {}
    return b
end
function P.Guide()
    local g = GT.ActiveGuide and GT.ActiveGuide()
    if g and g.format == 2 then return g end
    return nil
end

-- Item facts --------------------------------------------------------------------------------

local facts = {}
-- { minLevel, boe } for an item, from the game once it knows the item (it asks for it if not).
function GT.ItemFacts(itemID, name)
    local id = tonumber(itemID) or 0
    local key = id > 0 and id or P.Lower(name)
    if key == "" then return {} end
    local f = facts[key]
    if f and (f.done or f.failed) then return f end
    f = f or {}
    facts[key] = f
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local q = id > 0 and id or name
    local n, _, _, _, minLevel, _, _, _, _, _, _, _, _, bind = P.Call(get, q)
    n = GT.Plain and GT.Plain(n) or n
    if n then
        f.minLevel = tonumber(GT.Plain and GT.Plain(minLevel) or minLevel) or 0
        f.boe = (GT.Plain and GT.Plain(bind) or bind) == 2
        f.done = true
    elseif id > 0 then
        f.asked = f.asked or ((GetTime and GetTime()) or 0)
        if C_Item and C_Item.RequestLoadItemDataByID then P.Call(C_Item.RequestLoadItemDataByID, id) end
    end
    return f
end
function GT.ClearItemFacts() facts = {} end

-- True while the game is still loading an item, so its level isn't known yet.
-- After FACT_WAIT seconds the guide's own level is used instead.
P.FACT_WAIT = 30
function P.StillLoading(r)
    local f = GT.ItemFacts(r.itemID, r.name)
    if f.done or f.failed or not f.asked then return false end
    return ((GetTime and GetTime()) or 0) - f.asked < P.FACT_WAIT
end
-- The game finished loading an item: true if Loot Trail was waiting for it.
-- One the game doesn't have isn't asked for again; the guide's level is used.
function P.FactArrived(itemID, ok)
    local f = facts[tonumber(itemID) or 0]
    if not f or f.done or f.failed then return false end
    if ok == false then f.failed = true end
    return true
end

-- The level you need to wear it: the game's, or the guide's when the game doesn't know yet.
function GT.ReqLevel(r)
    if not r then return 0 end
    local f = GT.ItemFacts(r.itemID, r.name)
    if (f.minLevel or 0) > 0 then return f.minLevel end
    return tonumber(r.level) or 0
end
function GT.IsBoE(r)
    if not r then return false end
    return GT.ItemFacts(r.itemID, r.name).boe == true
end

-- The warning box (the same one as Roll Need) ------------------------------------------------

function P.Popup(title, text, sound)
    if not GT.Opt("alert") then return end
    if GT.ShowAlert then pcall(GT.ShowAlert, text, nil, title) end
    if not GT.Opt("sound") then return end
    if sound == "victory" then
        GT.PlayVictory()
    elseif PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING)
    end
end

-- Victory sounds to pick from (Config > Behavior, or /ltbeta sounds to hear them all).
GT.VICTORY_SOUNDS = {
    { label = "Level up", kit = "LEVELUP", id = 888 },
    { label = "Quest complete", kit = "IG_QUEST_LIST_COMPLETE", id = 878 },
    { label = "Legendary loot", kit = "UI_LEGENDARY_LOOT_TOAST", id = 63971 },
    { label = "Ready check", kit = "READY_CHECK", id = 8960 },
}
function GT.PlayVictory(n)
    local s = GT.VICTORY_SOUNDS[tonumber(n) or tonumber(GT.Opt("victorySound")) or 1] or GT.VICTORY_SOUNDS[1]
    if not PlaySound then return false end
    local kit = SOUNDKIT and SOUNDKIT[s.kit]
    if kit and P.Call(PlaySound, kit) then return true end
    return P.Call(PlaySound, s.id) and true or false
end
function GT.SoundTest()
    for i, s in ipairs(GT.VICTORY_SOUNDS) do
        local play = function()
            GT.Say("Victory sound " .. i .. ": " .. s.label .. (GT.PlayVictory(i) and "" or " (this game doesn't have it)"))
        end
        if C_Timer and C_Timer.After then C_Timer.After((i - 1) * 3, play) else play() end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(#GT.VICTORY_SOUNDS * 3, function() GT.Say("Pick one in Config > Behavior > Milestone complete sound.") end)
    end
end

-- New gear unlocked ------------------------------------------------------------------------

-- Marks guide gear you've reached the level for. The first look at a guide only
-- remembers what's already open (no tags); after that, newly opened gear gets NEW.
-- Items the game is still loading wait for a later look, and only gear that needs
-- more than your level at the first look counts as newly opened.
function GT.CheckUnlocks(quiet)
    local g = P.Guide()
    if not g then return 0 end
    local b = P.Book(g)
    local level = GT.PlayerLevel()
    -- (A guide first looked at by an older beta has no first level saved: it starts from now.)
    b.seedLevel = tonumber(b.seedLevel) or level
    local fresh = 0
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        local k = P.Lower(r.name)
        if k ~= "" and not b.unlocked[k] and not P.StillLoading(r) then
            local req = GT.ReqLevel(r)
            if req <= level then
                b.unlocked[k] = true
                if req > b.seedLevel and not r.have then
                    if not b.new[k] then fresh = fresh + 1 end
                    b.new[k] = 1
                end
            end
        end
    end
    if fresh > 0 and not quiet and GT.Opt("gearUnlocked") then
        P.Popup("Loot Trail - New gear unlocked", fresh == 1 and "1 new piece: look for the gold NEW tag in Loot Trail."
            or (fresh .. " new pieces: look for the gold NEW tags in Loot Trail."))
    end
    if fresh > 0 and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return fresh
end

-- 1 bright NEW, 2 dimmed (hovered since the window opened), nil none.
function GT.NewTag(name)
    local g = P.Guide()
    if not g then return nil end
    return P.Book(g).new[P.Lower(name)]
end
function GT.SeeNew(name)
    local g = P.Guide()
    if not g then return false end
    local b = P.Book(g)
    local k = P.Lower(name)
    if b.new[k] == 1 then b.new[k] = 2; return true end
    return false
end
-- The window opened: tags hovered last time are gone.
function GT.ClearSeenNew()
    local g = P.Guide()
    if not g then return end
    local b = P.Book(g)
    for k, v in pairs(b.new) do if v ~= 1 then b.new[k] = nil end end
end

-- Milestone complete -----------------------------------------------------------------------

-- Have and total for a milestone, one piece per slot (as My Loot Trail Path counts them).
function GT.MilestoneCount(g, bracket)
    local bySlot, have, total = {}, 0, 0
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        if r.bracket == bracket and not bySlot[r.slot] then
            bySlot[r.slot] = true
            total = total + 1
            if r.have then have = have + 1 end
        end
    end
    return have, total
end
function GT.HasCrown(bracket)
    local g = P.Guide()
    return g and P.Book(g).crowns[bracket] == true or false
end
function P.MilestoneName(bracket) return bracket == "bis" and "Best in slot" or ("Level " .. bracket) end
function GT.CheckCrowns(quiet)
    local g = P.Guide()
    if not g then return 0 end
    local b = P.Book(g)
    local first = not b.crownSeeded
    local won = 0
    for _, m in ipairs(GT.MILESTONES or {}) do
        local have, total = GT.MilestoneCount(g, m[1])
        if total > 0 and have >= total and not b.crowns[m[1]] then
            b.crowns[m[1]] = true
            if not first then
                won = won + 1
                if not quiet and GT.Opt("crownAlert") then
                    P.Popup("Loot Trail - " .. P.MilestoneName(m[1]) .. " gear complete",
                        "Every piece collected. Your " .. P.MilestoneName(m[1]) .. " tab gets a gold crown.", "victory")
                end
            end
        end
    end
    b.crownSeeded = true
    if won > 0 and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return won
end

-- Zone line -------------------------------------------------------------------------------

-- One spelling per zone: lower case, no "The", and the names guides use for the same place.
P.ZONE_ALIAS = { ["sunken temple"] = "temple of atal'hakkar", ["stormwind stockade"] = "stockade", ["stormwind stockades"] = "stockade",
    ["upper blackrock spire"] = "blackrock spire", ["lower blackrock spire"] = "blackrock spire" }
function P.ZoneKey(name)
    local z = string.gsub(P.Lower(name), "^%s+", "")
    z = string.gsub(z, "%s+$", "")
    z = string.gsub(z, "^the%s+", "")
    return P.ZONE_ALIAS[z] or z
end
-- The zones a gear piece can be in, as a set of zone keys. Guides write them as
-- "Wailing Caverns", "Scarlet Monastery: Library", "WANTED: Hogger (Elwynn Forest)",
-- "Agmond's Fate [Uldaman]", "The Green Drake (Hunter class quest, Sunken Temple)",
-- "Illiyana Moonblaze (Warsong Gulch, Honored)" or "Pix Xizzix, Stranglethorn Vale (75 ...)".
function GT.GearZones(r)
    local out = {}
    local where = r and r.where or ""
    local function add(text)
        for part in string.gmatch(text, "[^,]+") do
            local k = P.ZoneKey(part)
            if k ~= "" then out[k] = true end
            local wing = string.match(part, "^(.-):")   -- a dungeon's wing: the dungeon counts
            if wing and P.ZoneKey(wing) ~= "" then out[P.ZoneKey(wing)] = true end
        end
    end
    local before, inside = string.match(where, "^(.-)%s*[%(%[]([^%)%]]*)[%)%]]%s*$")
    if inside then add(inside) end
    -- A quest's own name isn't a zone, unless it's all there is.
    if not inside then add(where) elseif r.source ~= "Quest" then add(before) end
    return out
end
-- Guide gear in this zone that you can wear now or soon, and don't have.
function GT.ZoneItems(zone)
    local g = P.Guide()
    local out, seen = {}, {}
    if not (g and type(zone) == "string" and zone ~= "") then return out end
    local level = GT.PlayerLevel()
    local want = { [GT.BracketNow and GT.BracketNow(level) or ""] = true }
    if GT.CurrentMilestone then want[GT.CurrentMilestone(level)] = true end
    local z = P.ZoneKey(zone)
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        local k = P.Lower(r.name)
        if not r.have and want[r.bracket] and not seen[k] and GT.GearZones(r)[z] and GT.ReqLevel(r) <= level + 2 then
            seen[k] = true
            out[#out + 1] = r
        end
    end
    return out
end
P.lastZone, P.lastAt = nil, 0
function GT.ZoneLine()
    if not GT.Opt("zoneLine") then return nil end
    local zone = GT.Plain and GT.Plain(P.Call(GetRealZoneText)) or P.Call(GetRealZoneText)
    if type(zone) ~= "string" or zone == "" then return nil end
    local now = (GetTime and GetTime()) or 0
    if zone == P.lastZone and now - P.lastAt < 10 then return nil end
    P.lastZone, P.lastAt = zone, now
    local n = #GT.ZoneItems(zone)
    if n == 0 then return nil end
    local line = n == 1 and "1 item in this zone" or (n .. " items in this zone")
    GT.Say(line)
    return line
end

-- Crafting --------------------------------------------------------------------------------

P.CRAFTER = { blacksmithing = "Blacksmith", leatherworking = "Leatherworker", tailoring = "Tailor", engineering = "Engineer",
    jewelcrafting = "Jewelcrafter", alchemy = "Alchemist", enchanting = "Enchanter", inscription = "Scribe", cooking = "Cook" }
function GT.Crafter(prof) return P.CRAFTER[P.Lower(prof)] or ((prof or "crafter") .. " crafter") end

-- Your professions (lower case names) and your skill in each: a number, or true when it isn't known.
function GT.MyProfessions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local a, b, c, d, e, f = P.Call(GetProfessions)
        for _, i in pairs({ a, b, c, d, e, f }) do
            if i then
                local name, _, rank = P.Call(GetProfessionInfo, i)
                if type(name) == "string" then out[string.lower(name)] = tonumber(rank) or true end
            end
        end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, (P.Call(GetNumSkillLines) or 0) do
            local name, header, _, rank = P.Call(GetSkillLineInfo, i)
            if type(name) == "string" and not header then out[string.lower(name)] = tonumber(rank) or true end
        end
    end
    for prof in pairs(P.Char().scanned) do out[prof] = out[prof] or true end
    return out
end

-- True when the open profession window isn't yours: linked in chat, a guild member's, or an NPC's.
function P.NotMyTradeSkill()
    local T = C_TradeSkillUI
    return (T and (P.Call(T.IsTradeSkillLinked) or P.Call(T.IsTradeSkillGuild) or P.Call(T.IsTradeSkillGuildMember) or P.Call(T.IsNPCCrafting))
        or P.Call(IsTradeSkillLinked)) and true or false
end
-- Reads your open profession window: every recipe you know, with its materials.
function GT.ScanTradeSkill()
    if P.NotMyTradeSkill() then return 0 end
    local s = P.Char()
    local found = 0
    local prof
    local function keep(product, mats)
        if type(product) == "string" and product ~= "" then
            s.recipes[string.lower(product)] = { prof = prof, mats = mats }
            found = found + 1
        end
    end
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        local base = P.Call(C_TradeSkillUI.GetBaseProfessionInfo)
        prof = type(base) == "table" and base.professionName or nil
        for _, id in ipairs(P.Call(C_TradeSkillUI.GetAllRecipeIDs) or {}) do
            local info = P.Call(C_TradeSkillUI.GetRecipeInfo, id)
            if type(info) == "table" and info.learned then
                local sch = P.Call(C_TradeSkillUI.GetRecipeSchematic, id, false)
                local mats = {}
                for _, slot in ipairs(type(sch) == "table" and sch.reagentSlotSchematics or {}) do
                    local rg = slot.reagents and slot.reagents[1]
                    if rg and rg.itemID then
                        local rn = P.Call((C_Item and C_Item.GetItemNameByID) or GetItemInfo, rg.itemID)
                        mats[#mats + 1] = { id = rg.itemID, name = rn or ("Item " .. rg.itemID), need = slot.quantityRequired or 1 }
                    end
                end
                local product = sch and sch.outputItemID and P.Call((C_Item and C_Item.GetItemNameByID) or GetItemInfo, sch.outputItemID)
                keep(product or info.name, mats)
            end
        end
    elseif GetNumTradeSkills and GetTradeSkillInfo then
        prof = P.Call(GetTradeSkillLine)
        for i = 1, (P.Call(GetNumTradeSkills) or 0) do
            local name, kind = P.Call(GetTradeSkillInfo, i)
            if name and kind ~= "header" and kind ~= "subheader" then
                local mats = {}
                for r = 1, (P.Call(GetTradeSkillNumReagents, i) or 0) do
                    local rn, _, need = P.Call(GetTradeSkillReagentInfo, i, r)
                    local link = P.Call(GetTradeSkillReagentItemLink, i, r)
                    local id = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or nil
                    if rn then mats[#mats + 1] = { id = id, name = rn, need = tonumber(need) or 1 } end
                end
                local link = P.Call(GetTradeSkillItemLink, i)
                local product = type(link) == "string" and string.match(link, "%[(.-)%]") or name
                keep(product, mats)
            end
        end
    end
    if type(prof) == "string" and prof ~= "" and found > 0 then s.scanned[string.lower(prof)] = true end
    if found > 0 and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return found
end

-- How many you have in your bags (not the bank).
function GT.BagCount(id, name)
    local q = (tonumber(id) or 0) > 0 and tonumber(id) or name
    if not q then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    return tonumber(P.Call(fn, q, false)) or 0
end

-- The crafted gear on your guide: { name, slot, prof, level, have, known, scanned, mats = { name, need, have } }.
function GT.CraftedGear()
    local g = P.Guide()
    local out, seen = {}, {}
    if not g then return out end
    local s = P.Char()
    local profs = GT.MyProfessions()
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        local k = P.Lower(r.name)
        if r.source == "Crafted" and k ~= "" and not seen[k] then
            seen[k] = true
            local prof = r.where ~= "" and r.where or "Crafting"
            local rec = s.recipes[k]
            local e = { name = r.name, itemID = r.itemID, slot = r.slot, prof = prof, level = GT.ReqLevel(r), have = r.have,
                known = rec ~= nil, mine = profs[P.Lower(prof)] ~= nil, skill = tonumber(profs[P.Lower(prof)]), scanned = s.scanned[P.Lower(prof)] == true, mats = {} }
            for _, m in ipairs(rec and rec.mats or {}) do
                e.mats[#e.mats + 1] = { name = m.name, need = m.need or 1, have = GT.BagCount(m.id, m.name) }
            end
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.name < b.name end)
    return out
end

-- Talent highlights -----------------------------------------------------------------------

-- The guide's talent order: { lo, hi, name, target } rows ("10–14 · Redoubt · Protection · 5/5").
function GT.TalentOrder(g)
    local out = {}
    local t = g and g.text and g.text.talents
    if type(t) ~= "string" then return out end
    for line in string.gmatch(t .. " // ", "(.-) // ") do
        local cells = {}
        for c in string.gmatch(line .. " · ", "(.-) · ") do cells[#cells + 1] = (string.gsub(c, "^%s+", ""):gsub("%s+$", "")) end
        local lv = string.gsub(cells[1] or "", "\226\128[\147\148]", "-")   -- an en or em dash
        local lo, hi = string.match(lv, "^(%d+)%s*%-%s*(%d+)$")
        lo = tonumber(lo or string.match(lv, "^(%d+)$"))
        local target = tonumber(string.match(cells[4] or "", "^(%d+)%s*/"))
        if lo and cells[2] and target then
            out[#out + 1] = { lo = lo, hi = tonumber(hi) or lo, name = cells[2], target = target }
        end
    end
    return out
end
-- Your talents now: name (lower) -> { tab, index, rank, icon }.
function GT.MyTalents()
    local out = {}
    if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return out end
    for tab = 1, (P.Call(GetNumTalentTabs) or 0) do
        for i = 1, (P.Call(GetNumTalents, tab) or 0) do
            local name, icon, _, _, rank = P.Call(GetTalentInfo, tab, i)
            if type(name) == "string" then out[string.lower(name)] = { tab = tab, index = i, rank = tonumber(rank) or 0, icon = icon } end
        end
    end
    return out
end
-- The talent your guide says to put your next point in.
function GT.NextTalent()
    local g = P.Guide()
    if not g then return nil end
    local mine = GT.MyTalents()
    for _, row in ipairs(GT.TalentOrder(g)) do
        local t = mine[string.lower(row.name)]
        if t and t.rank < row.target then
            return { name = row.name, tab = t.tab, index = t.index, icon = t.icon, rank = t.rank, target = row.target, lo = row.lo }
        end
    end
    return nil
end

-- The talent window's buttons (classic style talent frames).
function P.TalentButtons()
    local out = {}
    for _, prefix in ipairs({ "PlayerTalentFrameTalent", "TalentFrameTalent" }) do
        for i = 1, 60 do
            local b = _G[prefix .. i]
            if type(b) == "table" and b.GetID then out[#out + 1] = b end
        end
    end
    return out
end
function P.SelectedTab()
    for _, name in ipairs({ "PlayerTalentFrame", "TalentFrame" }) do
        local f = _G[name]
        if type(f) == "table" then
            local t = (PanelTemplates_GetSelectedTab and P.Call(PanelTemplates_GetSelectedTab, f)) or f.selectedTab or f.currentSelectedTab or f.talentTree
            if tonumber(t) then return tonumber(t) end
        end
    end
    return nil
end
function P.Glow(b, on)
    if not b.ltGlow then
        if not on then return end
        local o = CreateFrame("Frame", nil, b)
        o:SetAllPoints(b)
        if o.SetFrameLevel and b.GetFrameLevel then o:SetFrameLevel((b:GetFrameLevel() or 1) + 2) end
        local gold = GT.BADGE.gold
        o.fill = o:CreateTexture(nil, "OVERLAY")
        o.fill:SetAllPoints(); o.fill:SetColorTexture(gold[1], gold[2], gold[3], 0.28)
        if o.fill.SetBlendMode then o.fill:SetBlendMode("ADD") end
        o.edges = {}
        for i = 1, 4 do
            local e = o:CreateTexture(nil, "OVERLAY", nil, 7)
            e:SetColorTexture(gold[1], gold[2], gold[3], 1)
            o.edges[i] = e
        end
        o.edges[1]:SetPoint("TOPLEFT", -2, 2); o.edges[1]:SetPoint("TOPRIGHT", 2, 2); o.edges[1]:SetHeight(2)
        o.edges[2]:SetPoint("BOTTOMLEFT", -2, -2); o.edges[2]:SetPoint("BOTTOMRIGHT", 2, -2); o.edges[2]:SetHeight(2)
        o.edges[3]:SetPoint("TOPLEFT", -2, 2); o.edges[3]:SetPoint("BOTTOMLEFT", -2, -2); o.edges[3]:SetWidth(2)
        o.edges[4]:SetPoint("TOPRIGHT", 2, 2); o.edges[4]:SetPoint("BOTTOMRIGHT", 2, -2); o.edges[4]:SetWidth(2)
        b.ltGlow = o
    end
    b.ltGlow:SetShown(on and true or false)
end
-- Lights the next talent in the open talent window. Returns the button lit, if any.
function GT.TalentGlow()
    local nxt = (GT.Opt("talentGlow") and GT.NextTalent()) or nil
    local tab = P.SelectedTab()
    local lit
    for _, b in ipairs(P.TalentButtons()) do
        local on = false
        if nxt and b.IsShown and b:IsShown() and b:GetID() == nxt.index then
            if tab then
                on = tab == nxt.tab
            else
                local tex = b.GetName and _G[(b:GetName() or "") .. "IconTexture"]
                on = tex and tex.GetTexture and tex:GetTexture() == nxt.icon or false
            end
        end
        P.Glow(b, on)
        if on then lit = b end
    end
    return lit
end
function GT.TalentCheck()
    local nxt = GT.NextTalent()
    local n = #P.TalentButtons()
    GT.Say("Talent check: " .. (nxt and ("next talent is " .. nxt.name .. " (" .. nxt.rank .. "/" .. nxt.target .. ")") or "no next talent from your guide")
        .. "; talent window buttons found: " .. n .. ".")
    local lit = GT.TalentGlow()
    if n > 0 then GT.Say(lit and "It's lit in the talent window." or "Open the talent window on that talent's tree to see it lit.") end
end
function P.HookTalents()
    if P.talentHooked then return end
    local hooked = false
    for _, fn in ipairs({ "PlayerTalentFrame_Update", "TalentFrame_Update" }) do
        if hooksecurefunc and type(_G[fn]) == "function" then
            hooksecurefunc(fn, function() pcall(GT.TalentGlow) end)
            hooked = true
        end
    end
    for _, name in ipairs({ "PlayerTalentFrame", "TalentFrame" }) do
        local f = _G[name]
        if type(f) == "table" and f.HookScript then
            f:HookScript("OnShow", function() pcall(GT.TalentGlow) end)
            hooked = true
        end
    end
    P.talentHooked = hooked
end

-- Events ----------------------------------------------------------------------------------

if CreateFrame then
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
        "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "GET_ITEM_INFO_RECEIVED", "ADDON_LOADED", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    local function later(t, fn) if C_Timer and C_Timer.After then C_Timer.After(t, fn) else fn() end end
    local bagWait, factWait = false, false
    ev:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "PLAYER_ENTERING_WORLD" then
            later(3, function() pcall(GT.CheckUnlocks); pcall(GT.CheckCrowns); pcall(GT.ZoneLine) end)
            -- Again once items that never loaded fall back to the guide's level.
            later(P.FACT_WAIT + 5, function() pcall(GT.CheckUnlocks) end)
            P.HookTalents()
        elseif event == "PLAYER_LEVEL_UP" then
            -- The new level shows up a moment later.
            later(1, function() pcall(GT.CheckUnlocks) end)
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            later(1, function() pcall(GT.ZoneLine) end)
        elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
            if not bagWait then
                bagWait = true
                later(2, function() bagWait = false; pcall(GT.CheckCrowns) end)
            end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            -- Items arrive in bursts: look once they've settled.
            if not factWait and P.FactArrived(arg1, arg2) then
                factWait = true
                later(1, function()
                    factWait = false
                    pcall(GT.CheckUnlocks)
                    local pane = GT.WindowPane and GT.WindowPane()
                    if (pane == "path" or pane == "crafting") and GT.WindowRefresh then pcall(GT.WindowRefresh) end
                end)
            end
        elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE" then
            pcall(GT.ScanTradeSkill)
        elseif event == "ADDON_LOADED" then
            if arg1 == "Blizzard_TalentUI" or arg1 == "Blizzard_PlayerSpells" then P.HookTalents() end
        elseif event == "CHARACTER_POINTS_CHANGED" or event == "PLAYER_TALENT_UPDATE" then
            pcall(GT.TalentGlow)
        end
    end)
end
