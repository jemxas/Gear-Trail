-- Loot Trail: the guide code and the quest data.
--
-- A guide code is one line of text made from a class tab's quest rewards checklist:
--   GT1^<guide title>^<faction A, H or B>~<entry>~<entry>...
-- and each entry is
--   <quest id>^<guide level>^<item>^<zone>^<quest name>^<note>
-- The quest id is the one in the checklist's Wowhead link. Everything else in an
-- entry is only used when QuestieDB doesn't know the quest.
--
-- Quest data comes from QuestieDB's public globals (QuestDB, NpcDB, ObjectDB,
-- ItemDB), the library Questie itself reads. Every read is wrapped, so a QuestieDB
-- update that changes something makes Loot Trail fall back to the code's own text
-- instead of throwing errors.

local ADDON_NAME, ns = ...

-- The beta stays switched off while the official Loot Trail is on, so the two
-- never draw two tabs, two tooltip banners or two loot warnings.
do
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    -- The official add-on is "LootTrail" now ("GearTrail" before the rename; another
    -- author's add-on is also called GearTrail, so only count ours).
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local function Ours(name)
        local okA, who = pcall(function() return meta and meta(name, "Author") end)
        return okA and who == "Devlin"
    end
    local ok, on = pcall(function()
        return isLoaded and (isLoaded("LootTrail") or (isLoaded("GearTrail") and Ours("GearTrail")))
    end)
    if ok and on then
        ns.off = true
        local f = CreateFrame and CreateFrame("Frame")
        if f then
            f:RegisterEvent("PLAYER_LOGIN")
            f:SetScript("OnEvent", function()
                if DEFAULT_CHAT_FRAME then
                    DEFAULT_CHAT_FRAME:AddMessage("|cff7fd1ffLoot Trail (Beta):|r the official Loot Trail is on, so the beta is staying off. Turn one of them off in the AddOns menu and /reload.")
                end
            end)
        end
        return
    end
end

local GT = {}
ns.GT = GT

-- "Secret" values: WoW Forever's newer game client hides some values from add-ons
-- (chat text, unit names and more, mostly in dungeons and fights). They can't be
-- read, compared or used as keys, and trying is a Lua error. These tell them apart.
function GT.IsSecret(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, v)
        return not ok or sec == true
    end
    return false
end
-- A plain string Loot Trail may use, or nil for a hidden one.
function GT.Plain(v)
    if GT.IsSecret(v) or type(v) ~= "string" then return nil end
    local ok, copy = pcall(string.format, "%s", v)   -- fails on anything still protected
    if not ok or type(copy) ~= "string" then return nil end
    return copy
end
_G.LootTrailBeta = GT

-- Gear Trail is now Loot Trail. WoW keeps saved data per add-on folder, so the
-- old folder's codes and settings only reach us while the old add-on is still
-- installed. The first time Loot Trail loads next to it, it copies them over and
-- turns the old one off (it's gone after the next /reload).
GT.OLD_ADDON, GT.OLD_DB, GT.OLD_CHARDB = "GearTrailBeta", "GearTrailBetaDB", "GearTrailBetaCharDB"
local function OldIsOurs()
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, who = pcall(function() return meta and meta(GT.OLD_ADDON, "Author") end)
    return ok and who == "Devlin"   -- another author's add-on is also called GearTrail
end
local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end
local function Empty(t) return type(t) ~= "table" or next(t) == nil end
function GT.MoveOldSaves()
    local oldDB, oldChar = _G[GT.OLD_DB], _G[GT.OLD_CHARDB]
    if type(oldDB) ~= "table" and type(oldChar) ~= "table" then return false end
    if not OldIsOurs() then return false end
    local moved = false
    if type(oldDB) == "table" and Empty(LootTrailBetaDB) then LootTrailBetaDB = Copy(oldDB); moved = true end
    if type(oldChar) == "table" and Empty(LootTrailBetaCharDB) then LootTrailBetaCharDB = Copy(oldChar); moved = true end
    local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    if disable then pcall(disable, GT.OLD_ADDON) end
    if moved then
        GT.moveNote = "Gear Trail is now called Loot Trail. Your codes and settings came over, and the old Gear Trail is turned off. Type /reload, then you can delete its folder."
    else
        GT.moveNote = "The old Gear Trail is turned off now (Loot Trail replaces it). Type /reload, then you can delete its folder."
    end
    return moved
end
do
    local f = CreateFrame and CreateFrame("Frame")
    if f then
        f:RegisterEvent("ADDON_LOADED")
        f:RegisterEvent("PLAYER_LOGIN")
        f:SetScript("OnEvent", function(self, ev, name)
            if ev == "ADDON_LOADED" and name == ADDON_NAME then pcall(GT.MoveOldSaves)
            elseif ev == "PLAYER_LOGIN" then
                if GT.moveNote and DEFAULT_CHAT_FRAME then
                    DEFAULT_CHAT_FRAME:AddMessage("|cff7fd1ffLoot Trail:|r " .. GT.moveNote)
                end
                self:UnregisterAllEvents()
            end
        end)
    end
end

-- Settings (the window's Config tab). Stored in LootTrailBetaDB.opts; anything
-- not set yet uses its default, so "Reset to default" just empties the table.
GT.OPT_DEFAULTS = {
    -- Display
    tipBanner = true, tipGlow = true, journalTags = true, tagColor = "gold", alertSpot = "toast", padHints = true, runMap = true, runRoute = true, miniMapAsk = true, partyLoot = true,
    -- Behavior
    alert = true, sound = true, alertTime = 8, chatLines = true, arrow = "routes", ownedShow = true,
    gearUnlocked = true, crownAlert = true, victorySound = 1, zoneLine = true, talentGlow = true,
    -- Co-op
    shareGroup = true, shareFriends = true, clashWarn = true, whoNeeds = true, friendsFeed = true, padTabs = true,
}
GT.TAG_COLORS = { gold = { 1, 0.84, 0.1 }, blue = { 0.35, 0.7, 1 }, purple = { 0.75, 0.5, 1 } }
local function Opts()
    LootTrailBetaDB = type(LootTrailBetaDB) == "table" and LootTrailBetaDB or {}
    local db = LootTrailBetaDB
    db.opts = type(db.opts) == "table" and db.opts or {}
    -- The loot warning switch used to live at the top level (/ltbeta alerts).
    if db.rollAlert ~= nil and db.opts.alert == nil then db.opts.alert = db.rollAlert end
    return db.opts
end
function GT.Opt(key)
    local v = Opts()[key]
    if v == nil then v = GT.OPT_DEFAULTS[key] end
    return v
end
function GT.SetOpt(key, value)
    Opts()[key] = value
    if key == "alert" then LootTrailBetaDB.rollAlert = value end
    if GT.OnOptChanged then pcall(GT.OnOptChanged, key, value) end
end
function GT.ResetOpts()
    LootTrailBetaDB = type(LootTrailBetaDB) == "table" and LootTrailBetaDB or {}
    LootTrailBetaDB.opts = {}
    LootTrailBetaDB.rollAlert = nil
    LootTrailBetaDB.alertPoint = nil
    if GT.OnOptChanged then pcall(GT.OnOptChanged, "reset") end
end
-- The tag colour picked in Config, as r, g, b.
function GT.TagRGB()
    local c = GT.TAG_COLORS[GT.Opt("tagColor")] or GT.TAG_COLORS.gold
    return c[1], c[2], c[3]
end

GT.CONTRACT = 1
GT.CODE_TAG = "GT1"

-- Small helpers -----------------------------------------------------------------

-- Splits on a plain separator, keeping empty fields.
local function split(s, sep)
    local out, from = {}, 1
    while true do
        local at = string.find(s, sep, from, true)
        if not at then
            out[#out + 1] = string.sub(s, from)
            return out
        end
        out[#out + 1] = string.sub(s, from, at - 1)
        from = at + #sep
    end
end
GT.split = split

local function trim(s) return (string.gsub(s or "", "^%s+", ""):gsub("%s+$", "")) end

-- The code ---------------------------------------------------------------------

-- Returns the guide table, or nil and a message to show.
function GT.Parse(code)
    if type(code) ~= "string" then return nil, "Paste a Loot Trail code first." end
    -- WoW edit boxes double a pasted "|"; line breaks can come along from a doc.
    code = string.gsub(code, "||", "|")
    code = string.gsub(code, "[\r\n\t]", "")
    -- Links copied from a doc ("[Scholomance](https://...)") keep just their words:
    -- the game can't open them, and a dungeon's name has to match the dungeon.
    code = string.gsub(code, "%[([^%[%]]-)%]%(%a+://[^%)%s]*%)", "%1")
    code = trim(code)
    if code == "" then return nil, "Paste a Loot Trail code first." end
    local parts = split(code, "~")
    local head = split(parts[1], "^")
    if head[1] ~= "GT1" and head[1] ~= "GT2" then
        return nil, "That isn't a Loot Trail code. It should start with GT1^ or GT2^"
    end
    local guide = {
        title = trim(head[2]) ~= "" and trim(head[2]) or "Loot Trail guide",
        faction = (head[3] == "A" or head[3] == "H") and head[3] or "B",
        entries = {},
        drops = {},
        code = code,
        format = head[1] == "GT2" and 2 or 1,
        -- Full guide codes (GT2) also carry the guide itself.
        madeBy = head[1] == "GT2" and trim(head[4]) or "",
        updated = head[1] == "GT2" and trim(head[5]) or "",
        text = {},   -- section key -> text, line breaks written as " // "
        gear = {},   -- { bracket, slot, item, source, where, boss, questID, itemID, level }
    }
    local seen, seenDrop = {}, {}
    local BRACKET_LEVEL = { lvl = 10, ["20"] = 20, ["30"] = 30, ["40"] = 40, ["50"] = 50, bis = 55 }
    for i = 2, #parts do
        local f = split(parts[i], "^")
        local id = tonumber(f[1])
        local key = string.match(f[1] or "", "^#(%w+)$")
        if guide.format == 2 and key then
            -- A text section: #key^text
            guide.text[key] = trim(table.concat(f, "^", 2))
        elseif guide.format == 2 and f[1] == "G" then
            -- A gear row: G^bracket^slot^item^source^where^boss^questID^itemID^level
            local g = {
                bracket = trim(f[2]), slot = trim(f[3]), item = trim(f[4] or ""), source = trim(f[5] or ""),
                where = trim(f[6] or ""), boss = trim(f[7] or ""),
                questID = tonumber(f[8]) or 0, itemID = tonumber(f[9]) or 0,
            }
            g.level = tonumber(f[10]) or BRACKET_LEVEL[g.bracket] or 0
            if g.item ~= "" then
                guide.gear[#guide.gear + 1] = g
                -- Quests and dungeon drops work exactly as in a GT1 code.
                if g.source == "Quest" and g.questID > 0 and not seen[g.questID] then
                    seen[g.questID] = true
                    local zone = string.match(g.where, "%(([^)]*)%)%s*$") or ""
                    local qname = trim(string.gsub(g.where, "%s*%([^)]*%)%s*$", ""))
                    if string.find(qname, "wowhead", 1, true) or tonumber(qname) then qname = "" end
                    guide.entries[#guide.entries + 1] = { id = g.questID, level = g.level, item = g.item, zone = zone, name = qname, note = "" }
                elseif g.source == "Dungeon" and not seenDrop[string.lower(g.item)] then
                    seenDrop[string.lower(g.item)] = true
                    guide.drops[#guide.drops + 1] = { itemID = g.itemID, level = g.level, item = g.item, dungeon = g.where, boss = g.boss }
                end
            end
        end
        if guide.format == 2 then id = nil end
        -- A dungeon drop: D<item ID>^level^item^dungeon^boss (item ID 0 when unknown).
        local dropID = string.match(f[1] or "", "^D(%d+)$")
        local dropName = trim(f[3] or "")
        if dropID and dropName ~= "" and not seenDrop[string.lower(dropName)] then
            seenDrop[string.lower(dropName)] = true
            guide.drops[#guide.drops + 1] = {
                itemID = tonumber(dropID) or 0,
                level = tonumber(f[2]) or 0,
                item = dropName,
                dungeon = trim(f[4]),
                boss = trim(f[5]),
            }
        elseif id and id > 0 and not seen[id] then
            seen[id] = true
            guide.entries[#guide.entries + 1] = {
                id = id,
                level = tonumber(f[2]) or 0,
                item = trim(f[3]),
                zone = trim(f[4]),
                name = trim(f[5]),
                note = trim(f[6]),
            }
        end
    end
    if #guide.entries == 0 and #guide.drops == 0 and next(guide.text) == nil then return nil, "That code has no quests or dungeon drops in it." end
    return guide
end

-- The game (wrapped so tests can stand in for it) -------------------------------

function GT.Done(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, yes = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok then return yes == true end
    end
    if IsQuestFlaggedCompleted then
        local ok, yes = pcall(IsQuestFlaggedCompleted, id)
        if ok then return yes == true end
    end
    return false
end

function GT.InLog(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, index = pcall(C_QuestLog.GetLogIndexForQuestID, id)
        if ok then return type(index) == "number" and index > 0 end
    end
    if GetNumQuestLogEntries and GetQuestLogTitle then
        for i = 1, GetNumQuestLogEntries() do
            local qid = select(8, GetQuestLogTitle(i))
            if qid == id then return true end
        end
    end
    return false
end

function GT.PlayerLevel() return UnitLevel and UnitLevel("player") or 1 end

-- QuestieDB --------------------------------------------------------------------

local function lib() return _G.LibQuestieDB end

local readyFlag
function GT.QDBReady()
    if readyFlag then return true end
    local L = lib()
    local Q = _G.QuestDB
    if type(L) ~= "table" or type(Q) ~= "table" or type(Q.Get) ~= "function" then return false end
    if type(L.RequireContract) == "function" then
        local ok, yes = pcall(L.RequireContract, GT.CONTRACT)
        if not (ok and yes) then return false end
    end
    readyFlag = true
    return true
end

local cache = {}
local NONE = {}
local function get(dbName, id, key)
    if not GT.QDBReady() or type(id) ~= "number" then return nil end
    local ck = dbName .. ":" .. id .. ":" .. key
    local have = cache[ck]
    if have ~= nil then
        if have == NONE then return nil end
        return have
    end
    local db = _G[dbName]
    local v
    if type(db) == "table" and type(db.Get) == "function" then
        local ok, got = pcall(db.Get, id, key)
        if ok then v = got end
    end
    cache[ck] = v == nil and NONE or v
    return v
end
GT.Get = get

function GT.ClearCache() cache = {} end

local function list(v)
    if type(v) == "number" then return { v } end
    if type(v) == "table" then return v end
    return {}
end

-- AreaID -> UiMapID, from QuestieDB's ZoneDB (the same table Daylight UI reads).
local areaToMap
local function mapOf(area)
    if areaToMap == nil then
        areaToMap = false
        local L = lib()
        local S = type(L) == "table" and L.Support
        local ok, zones = false, nil
        if type(S) == "table" and type(S.Get) == "function" then ok, zones = pcall(S.Get, "ZoneDB") end
        local src = ok and type(zones) == "table" and type(zones.private) == "table" and zones.private.areaIdToUiMapId
        if type(src) == "table" then
            areaToMap = src
        elseif type(src) == "string" and loadstring then
            local fn = loadstring(src) or loadstring("return " .. src)
            local good, t = false, nil
            if fn then good, t = pcall(fn) end
            if good and type(t) == "table" then areaToMap = t end
        end
    end
    return areaToMap and areaToMap[area] or nil
end
GT.MapOf = mapOf

local function mapName(map)
    if C_Map and C_Map.GetMapInfo and map then
        local ok, info = pcall(C_Map.GetMapInfo, map)
        if ok and type(info) == "table" and info.name then return info.name end
    end
end

local function areaName(area)
    if C_Map and C_Map.GetAreaInfo and type(area) == "number" and area > 0 then
        local ok, name = pcall(C_Map.GetAreaInfo, area)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
end

local function playerMap()
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
        if ok then return m end
    end
end

-- One place for an npc or object: on the map you're on if it has a spawn there.
local function spotOf(spawns)
    if type(spawns) ~= "table" then return nil end
    local here = playerMap()
    local first, inside
    for area, points in pairs(spawns) do
        if type(points) == "table" then
            for _, p in ipairs(points) do
                if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" then
                    if p[1] >= 0 and p[2] >= 0 then
                        local map = mapOf(area)
                        if map then
                            local s = { map = map, x = p[1] / 100, y = p[2] / 100, area = area }
                            if map == here then return s end
                            first = first or s
                        end
                    else
                        inside = inside or { area = area, instance = true }
                    end
                end
            end
        end
    end
    return first or inside
end

-- Who or what starts a quest, and where: { name, kind, zone, map, x, y }.
function GT.Giver(id)
    local by = get("QuestDB", id, "startedBy")
    if type(by) ~= "table" then return nil end
    local npcs, objects, items = list(by[1]), list(by[2]), list(by[3])
    local function place(kind, eid, spawns)
        local name = get(kind == "npc" and "NpcDB" or "ObjectDB", eid, "name")
        local s = spotOf(spawns)
        local g = { kind = kind, id = eid, name = name or (kind == "npc" and "Quest giver" or "Object") }
        if s then
            g.map, g.x, g.y, g.instance = s.map, s.x, s.y, s.instance
            g.zone = (s.map and mapName(s.map)) or areaName(s.area)
        end
        return g
    end
    for _, n in ipairs(npcs) do
        local g = place("npc", n, get("NpcDB", n, "spawns"))
        if g.map or g.zone or g.name then return g end
    end
    for _, o in ipairs(objects) do
        return place("object", o, get("ObjectDB", o, "spawns"))
    end
    for _, it in ipairs(items) do
        local name = get("ItemDB", it, "name")
        return { kind = "item", id = it, name = name or "an item" }
    end
    return nil
end

-- Who can take a quest --------------------------------------------------------

local band = bit and bit.band or function(a, b)
    local r, m = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + m end
        a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
    end
    return r
end

local function factionMask()
    local L = lib()
    local masks = type(L) == "table" and type(L.Enum) == "table" and L.Enum.factionRaceMasks
    local side = UnitFactionGroup and UnitFactionGroup("player")
    return type(masks) == "table" and side and masks[side] or nil
end

local function classBit()
    local id = UnitClass and select(3, UnitClass("player"))
    if type(id) == "number" and id >= 1 and id <= 31 then return 2 ^ (id - 1) end
end

-- false, reason when this character can never take it.
function GT.ForMe(id)
    local races = get("QuestDB", id, "requiredRaces")
    local fm = factionMask()
    if type(races) == "number" and races > 0 and fm and band(races, fm) == 0 then
        return false, "Other faction"
    end
    local classes = get("QuestDB", id, "requiredClasses")
    local cb = classBit()
    if type(classes) == "number" and classes > 0 and cb and band(classes, cb) == 0 then
        return false, "Other class"
    end
    return true
end

function GT.Known(id) return get("QuestDB", id, "name") ~= nil end
function GT.Name(id) return get("QuestDB", id, "name") end
function GT.MinLevel(id)
    local v = get("QuestDB", id, "requiredLevel")
    return type(v) == "number" and v > 0 and v or nil
end

-- The chain ----------------------------------------------------------------------

-- The first quest of the chain that's still left: walks back through the quests
-- that must come first (all of preQuestGroup, any one of preQuestSingle) until it
-- reaches one with nothing left before it. nil when the quest is done.
function GT.NextStep(id, depth, seen)
    depth, seen = depth or 0, seen or {}
    if GT.Done(id) then return nil end
    if depth > 40 or seen[id] then return id end
    seen[id] = true
    if GT.InLog(id) then return id end
    for _, p in ipairs(list(get("QuestDB", id, "preQuestGroup"))) do
        if not GT.Done(p) and GT.Known(p) and GT.ForMe(p) then
            local s = GT.NextStep(p, depth + 1, seen)
            if s then return s end
        end
    end
    local single = list(get("QuestDB", id, "preQuestSingle"))
    if #single > 0 then
        local anyDone = false
        for _, p in ipairs(single) do if GT.Done(p) then anyDone = true break end end
        if not anyDone then
            -- one already in the log first, else the first this character can take
            for _, p in ipairs(single) do
                if GT.InLog(p) then return p end
            end
            for _, p in ipairs(single) do
                if GT.Known(p) and GT.ForMe(p) then
                    local s = GT.NextStep(p, depth + 1, seen)
                    if s then return s end
                end
            end
        end
    end
    return id
end

-- The chain as a list, first quest first, ending with the quest that gives the gear.
local function pickPre(id)
    for _, p in ipairs(list(get("QuestDB", id, "preQuestGroup"))) do
        if GT.Known(p) and GT.ForMe(p) then return p end
    end
    local single = list(get("QuestDB", id, "preQuestSingle"))
    for _, p in ipairs(single) do if GT.Done(p) or GT.InLog(p) then return p end end
    for _, p in ipairs(single) do if GT.Known(p) and GT.ForMe(p) then return p end end
end

function GT.ChainPath(final)
    local path, seen, id = { final }, { [final] = true }, final
    for _ = 1, 40 do
        local pre = pickPre(id)
        if not pre or seen[pre] then break end
        seen[pre] = true
        table.insert(path, 1, pre)
        id = pre
    end
    return path
end

-- Where a step sits in its chain: at, of (for "step 2 of 4").
function GT.ChainLength(final, step)
    local path = GT.ChainPath(final)
    for i, id in ipairs(path) do
        if id == step then return i, #path end
    end
    return nil, #path
end

-- One row: what to do next for one entry of the guide.
--   state: "available", "later", "done" or "other"
function GT.Look(entry)
    local r = { entry = entry, id = entry.id }
    local level = GT.PlayerLevel()
    if GT.Done(entry.id) then
        r.state = "done"
        r.stepName = GT.Name(entry.id) or entry.name
        return r
    end
    if not GT.QDBReady() or not GT.Known(entry.id) then
        r.unknown = true
        -- QuestieDB is there but doesn't know this quest: the guide's entry is
        -- probably out of date (a wrong ID, or a quest Blizzard changed or removed).
        r.outdated = GT.QDBReady() and true or false
        r.step = entry.id
        r.stepName = entry.name ~= "" and entry.name or ("Quest " .. entry.id)
        r.inLog = GT.InLog(entry.id)
        r.zone = entry.zone
        r.state = "available"
        return r
    end
    local ok, why = GT.ForMe(entry.id)
    if not ok then
        r.state, r.reason = "other", why
        r.stepName = GT.Name(entry.id) or entry.name
        return r
    end
    local step = GT.NextStep(entry.id) or entry.id
    r.step = step
    r.stepName = GT.Name(step) or entry.name
    r.inLog = GT.InLog(step)
    r.minLevel = GT.MinLevel(step)
    r.giver = GT.Giver(step)
    r.zone = r.giver and r.giver.zone or entry.zone
    r.at, r.of = GT.ChainLength(entry.id, step)
    if r.inLog or not r.minLevel or r.minLevel <= level then
        r.state = "available"
    else
        r.state = "later"
    end
    return r
end

-- Every entry of a guide, sorted into its sections.
function GT.Sort(guide)
    local out = { available = {}, later = {}, done = {}, other = {} }
    if not guide then return out end
    for _, e in ipairs(guide.entries) do
        local r = GT.Look(e)
        table.insert(out[r.state], r)
    end
    local function lvl(r) return r.minLevel or r.entry.level or 0 end
    table.sort(out.available, function(a, b)
        if a.inLog ~= b.inLog then return a.inLog == true end
        if lvl(a) ~= lvl(b) then return lvl(a) < lvl(b) end
        return a.entry.level < b.entry.level
    end)
    table.sort(out.later, function(a, b) return lvl(a) < lvl(b) end)
    table.sort(out.done, function(a, b) return a.entry.level < b.entry.level end)
    return out
end

-- A small box with a web address picked out, ready for Ctrl+C. WoW can't open
-- a browser, so this is the way to hand someone a link.
GT.WEBSITE = "https://jemxas.github.io/Loot-Trail/"
local linkBox
function GT.ShowLink(url, title)
    if not linkBox then
        local f = CreateFrame("Frame", "LootTrailBetaLinkBox", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(380, 112)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            f:SetBackdropColor(0.08, 0.07, 0.06, 0.96)
            f:SetBackdropBorderColor(0.78, 0.62, 0.32, 1)
        end
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
        f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
        f.hint:SetText("Press Ctrl+C to copy, then paste it into your web browser.")
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -50)
        eb:SetPoint("RIGHT", f, "RIGHT", -16, 0)
        eb:SetHeight(22)
        eb:SetAutoFocus(false)
        -- Keep the address as it is, and picked out, whatever is typed.
        eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(f.url or ""); self:HighlightText() end end)
        eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnEnterPressed", function() f:Hide() end)
        f.edit = eb
        local close = CreateFrame("Button", "LootTrailBetaLinkBoxClose", f, "UIPanelButtonTemplate")
        close:SetSize(80, 22)
        close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
        close:SetText("Close")
        close:SetScript("OnClick", function() f:Hide() end)
        f:SetScript("OnHide", function() eb:ClearFocus() end)
        if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "LootTrailBetaLinkBox") end   -- Escape closes it
        linkBox = f
    end
    linkBox.url = url
    linkBox.title:SetText(title or "Loot Trail website")
    linkBox:Show()
    linkBox.edit:SetText(url)
    linkBox.edit:SetFocus()
    linkBox.edit:HighlightText()
    return linkBox
end

-- Dual spec: a small eye button that peeks at the other spec's guide.
-- btn:SetPeeking(true) lights its edge gold while the other spec's guide shows.
function GT.EyeButton(parent, size)
    size = size or 24
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.55)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2); icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Eye_01")
    if icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    local edges = {}
    for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = b:CreateTexture(nil, "OVERLAY")
        e:SetPoint(pts[1], b, pts[1]); e:SetPoint(pts[2], b, pts[2])
        if i <= 2 then e:SetHeight(1) else e:SetWidth(1) end
        edges[i] = e
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15)
    function b.SetPeeking(self, on)
        for _, e in ipairs(edges) do
            if on then e:SetColorTexture(1, 0.82, 0.3, 1) else e:SetColorTexture(0.45, 0.42, 0.36, 1) end
        end
        if icon.SetDesaturated then icon:SetDesaturated(not on) end
        if icon.SetAlpha then icon:SetAlpha(on and 1 or 0.85) end
        self.peeking = on and true or false
    end
    b:SetPeeking(false)
    return b
end

-- A tooltip for a button Loot Trail adds (Add-on Build Standards, Tooltips): a
-- gold title, then white lines for what it does ("Left-click: ..."), then grey
-- details. It sits beside the button, on the side with more room, and goes
-- as soon as the mouse or the controller leaves. Never replaces a script the
-- button already has for hovering.
function GT.ButtonTip(btn, title, lines, details)
    if not (btn and btn.HookScript) then return end
    btn:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        local cx = self.GetCenter and select(1, self:GetCenter())
        local mid = UIParent and select(1, UIParent:GetCenter())
        local right = type(cx) == "number" and type(mid) == "number"
            and cx * self:GetEffectiveScale() > mid * UIParent:GetEffectiveScale()
        GameTooltip:SetOwner(self, right and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 0.82, 0)
        for _, l in ipairs(lines or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
        for _, l in ipairs(details or {}) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
        GameTooltip:Show()
    end)
    btn:HookScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
end
