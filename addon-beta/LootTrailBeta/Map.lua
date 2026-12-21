-- Loot Trail Beta: dungeon maps for the Current run page.
-- Reads the same data the game's own map and Dungeon Journal use: each floor's map
-- art, and where each boss stands on it with its Dungeon Journal head shot.
-- Dungeons the game has no map or boss spots for (some made for WoW Forever) get
-- nothing back, and the page shows just the boss list for them.

local ADDON, ns = ...
if ns.off then return end
local GT = ns.GT

-- Call a game function safely: nothing back if it's missing or errors.
local function Call(f, ...)
    if type(f) ~= "function" then return nil end
    return (function(ok, ...) if ok then return ... end return nil end)(pcall(f, ...))
end
local function N(s)
    s = string.lower(s or "")
    s = s:gsub("^the ", "")
    return (s:gsub("[^%a%d]", ""))
end
local function Same(a, b)
    a, b = N(a), N(b)
    if a == "" or b == "" then return false end
    return a == b or a:find(b, 1, true) ~= nil or b:find(a, 1, true) ~= nil
end
GT.MapSame = Same

-- The Dungeon Journal's id for a dungeon, found by name (every expansion, dungeons then raids).
local function FindJournal(name)
    if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex) then return nil end
    local cur = Call(EJ_GetCurrentTier)
    local found
    for t = 1, Call(EJ_GetNumTiers) or 0 do
        Call(EJ_SelectTier, t)
        for _, raid in ipairs({ false, true }) do
            local i = 1
            while i < 200 do
                local id, nm = Call(EJ_GetInstanceByIndex, i, raid)
                if not id then break end
                if Same(nm, name) then found = id; break end
                i = i + 1
            end
            if found then break end
        end
        if found then break end
    end
    if cur then Call(EJ_SelectTier, cur) end   -- leave the Dungeon Journal as it was
    return found
end

-- Find a dungeon's map by its name in the game's list of maps. Dungeon maps (type 4)
-- first, then any map with that name and map art. A last resort scans map ids, once.
local DUNGEON = (Enum and Enum.UIMapType and Enum.UIMapType.Dungeon) or 4
local scanned
local function HasArt(id)
    local layers = Call(C_Map.GetMapArtLayers, id)
    return type(layers) == "table" and layers[1] ~= nil
end
local function FindMapByName(name)
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    local best
    for _, root in ipairs({ 946, 947, 12, 13, 113, 101 }) do
        local kids = Call(C_Map.GetMapChildrenInfo, root, nil, true)
        for _, m in ipairs(type(kids) == "table" and kids or {}) do
            if Same(m.name, name) and HasArt(m.mapID) then
                if m.mapType == DUNGEON then return m.mapID end
                best = best or m.mapID
            end
        end
    end
    if best then return best end
    -- Not under any continent the game listed: look through the map ids themselves.
    if not scanned then
        scanned = {}
        for id = 1, 3000 do
            local info = Call(C_Map.GetMapInfo, id)
            if info and info.name and info.mapType == DUNGEON then scanned[#scanned + 1] = { id = id, name = info.name } end
        end
    end
    for _, m in ipairs(scanned) do
        if Same(m.name, name) and HasArt(m.id) then return m.id end
    end
    return nil
end
-- The world map, if it's showing this dungeon.
local function WorldMapID(name)
    local wm = WorldMapFrame
    local id = wm and wm.GetMapID and Call(wm.GetMapID, wm)
    if type(id) ~= "number" then return nil end
    local info = Call(C_Map.GetMapInfo, id)
    if info and Same(info.name, name) then return id end
    return nil
end

-- The floors that go with a map (one, or several for dungeons with levels).
local function Floors(mapID)
    local out = {}
    if C_Map and C_Map.GetMapGroupID then
        local group = Call(C_Map.GetMapGroupID, mapID)
        local members = group and Call(C_Map.GetMapGroupMembersInfo, group)
        if type(members) == "table" and #members > 0 then
            table.sort(members, function(a, b) return (a.relativeHeightIndex or 0) < (b.relativeHeightIndex or 0) end)
            for _, m in ipairs(members) do out[#out + 1] = { mapID = m.mapID, name = m.name } end
            return out
        end
    end
    local info = C_Map and Call(C_Map.GetMapInfo, mapID)
    out[1] = { mapID = mapID, name = info and info.name or nil }
    return out
end

-- A floor's art (tiles in rows) and its bosses (spots from 0 to 1 across and down).
local function FillFloor(fl)
    if not (C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return false end
    local layers = Call(C_Map.GetMapArtLayers, fl.mapID)
    local L = type(layers) == "table" and layers[1]
    if not (L and (L.layerWidth or 0) > 0 and (L.tileWidth or 0) > 0) then return false end
    local tex = Call(C_Map.GetMapArtLayerTextures, fl.mapID, 1)
    if type(tex) ~= "table" or #tex == 0 then return false end
    fl.w, fl.h = L.layerWidth, L.layerHeight
    fl.tileW, fl.tileH = L.tileWidth, L.tileHeight
    fl.cols = math.ceil(L.layerWidth / L.tileWidth)
    fl.tex = tex
    fl.bosses = {}
    local enc = C_EncounterJournal and Call(C_EncounterJournal.GetEncountersOnMap, fl.mapID)
    for _, e in ipairs(type(enc) == "table" and enc or {}) do
        local eid = e.encounterID
        local name = eid and Call(EJ_GetEncounterInfo, eid)
        local icon = eid and select(5, Call(EJ_GetCreatureInfo, 1, eid))
        if name and e.mapX and e.mapY then
            fl.bosses[#fl.bosses + 1] = { id = eid, name = name, x = e.mapX, y = e.mapY, icon = icon }
        end
    end
    if not fl.name or fl.name == "" then
        local info = Call(C_Map.GetMapInfo, fl.mapID)
        fl.name = info and info.name or nil
    end
    return true
end

-- ForeverDungeonJournal (Dungeon Journal by Exehn), when it's installed: its own
-- maps for WoW Forever's dungeons (the game's classic map pictures, or its drawn
-- ones), where each boss stands, and its ready-made boss portraits. WoW Forever
-- doesn't give add-ons dungeon maps itself, so this is where they come from there.
-- Read only; nothing in it is changed.
local function FDJ() local f = _G.ForeverDungeonJournal_NS; return type(f) == "table" and f or nil end
GT.HasDungeonJournal = function() return FDJ() ~= nil and type(FDJ().DUNGEON_MAPS) == "table" end

-- The journal's entry for a dungeon: its name, or one of its wings (Scarlet Monastery:
-- Library), choosing the one whose bosses match the plan best.
local function FDJKey(name, wantBosses)
    local f = FDJ()
    local maps = f and f.DUNGEON_MAPS
    if type(maps) ~= "table" then return nil end
    if maps[name] then return name end
    local best, bestN = nil, -1
    for key, m in pairs(maps) do
        local base = key:gsub("^.-:%s*", "")
        local head = key:gsub(":.*$", "")
        if Same(key, name) or Same(head, name) or Same(base, name) then
            local n = 0
            for _, b in ipairs(m.bosses or {}) do
                for _, w in ipairs(wantBosses or {}) do if Same(b.name, w) then n = n + 1 end end
            end
            if n > bestN then best, bestN = key, n end
        end
    end
    return best
end

-- A boss's portrait from the journal: its ready-made picture when it has one.
local function FDJPortrait(key, bossName)
    local f = FDJ()
    if not f then return nil end
    local npc
    local d = type(f.DB) == "table" and f.DB[key]
    for _, b in ipairs(d and d.bosses or {}) do
        if Same(b.name, bossName) then
            npc = b.npcID or b.portraitNpcID
            local disp = b.displayID
                or (npc and type(f.STATIC_DISPLAY_IDS) == "table" and f.STATIC_DISPLAY_IDS[npc])
                or (npc and type(ForeverDungeonJournalDB) == "table" and type(ForeverDungeonJournalDB.displayIDs) == "table" and tonumber(ForeverDungeonJournalDB.displayIDs[npc]))
            if disp and type(f.BAKED_PORTRAITS) == "table" and f.BAKED_PORTRAITS[disp] then
                return "Interface\\AddOns\\ForeverDungeonJournal\\Media\\Portraits\\" .. disp
            end
            return nil
        end
    end
    return nil
end

local CLASSIC_W, CLASSIC_H = 1002, 668   -- the visible part of a classic dungeon map
local function FDJMap(name, wantBosses)
    local key = FDJKey(name, wantBosses)
    local m = key and FDJ().DUNGEON_MAPS[key]
    if not (m and type(m.floors) == "table" and #m.floors > 0) then return nil end
    local floors = {}
    for i, f in ipairs(m.floors) do
        local fl = { name = f.label or (#m.floors > 1 and ("Floor " .. i)) or nil, w = CLASSIC_W, h = CLASSIC_H, bosses = {}, patches = {} }
        if f.texture then
            fl.image, fl.texRight, fl.texBottom = f.texture, f.texRight or 1, f.texBottom or 1
        elseif f.tiles then
            fl.tileW, fl.tileH, fl.cols = 256, 256, 4
            fl.tex = {}
            for t = 1, 12 do fl.tex[t] = f.tiles .. t end
        else
            fl = nil
        end
        if fl then
            for _, pt in ipairs(f.patches or {}) do
                if pt.tex and pt.x0 then fl.patches[#fl.patches + 1] = pt end
            end
            floors[i] = fl
        end
    end
    local seen = {}
    for _, b in ipairs(m.bosses or {}) do
        local fl = floors[b.floor or 1]
        if fl and not b.alt and b.name and not seen[b.name] and b.x and b.y then
            seen[b.name] = true
            fl.bosses[#fl.bosses + 1] = { name = b.name, x = b.x, y = b.y, icon = FDJPortrait(key, b.name) }
        end
    end
    local out = {}
    for i = 1, #m.floors do if floors[i] then out[#out + 1] = floors[i] end end
    if #out == 0 then return nil end
    return { name = name, floors = out, source = "journal", key = key }
end
GT.FDJMap = FDJMap

local cache = {}
local missUntil = {}   -- dungeon -> when to ask the game again after a miss

-- The map for a dungeon, by name: { name, floors = { {mapID, name, w, h, tileW, tileH,
-- cols, tex, bosses} } }, or nil when the game has none for it.
function GT.DungeonMap(name, wantBosses)
    if not name or name == "" then return nil end
    local key = N(name)
    local now = GetTime and GetTime() or 0
    local hit = cache[key]
    if hit then return hit end
    -- A miss is only trusted for a few seconds: right after a loading screen the game
    -- often doesn't know the map yet, so it's asked again.
    if hit == false and now < (missUntil[key] or 0) then return nil end
    local first
    -- Inside it: start from the map you're on.
    local inside = GT.InstanceName and GT.InstanceName()
    if inside and Same(inside, name) and C_Map and C_Map.GetBestMapForUnit then
        first = Call(C_Map.GetBestMapForUnit, "player")
    end
    -- The game didn't say: the world map, the game's list of maps by name, then the
    -- Dungeon Journal.
    if not first and C_Map then first = WorldMapID(name) end
    if not first and C_Map then first = FindMapByName(name) end
    if not first then
        local jid = FindJournal(name)
        if jid then first = select(7, Call(EJ_GetInstanceInfo, jid)) end
    end
    if type(first) ~= "number" or first <= 0 then
        -- The game has no map for it (as on WoW Forever): Dungeon Journal's, if it's here.
        local fj = FDJMap(name, wantBosses)
        if fj then cache[key] = fj; return fj end
        cache[key] = false; missUntil[key] = now + 2
        return nil
    end
    local floors = {}
    for _, fl in ipairs(Floors(first)) do
        if FillFloor(fl) then floors[#floors + 1] = fl end
    end
    local data = #floors > 0 and { name = name, floors = floors } or (FDJMap(name, wantBosses) or false)
    cache[key] = data
    if not data then missUntil[key] = now + 2 end
    return data or nil
end

-- Which floor you're on right now (its number in the list), when inside.
function GT.DungeonMapFloor(data)
    if not (data and C_Map and C_Map.GetBestMapForUnit) then return nil end
    local here = Call(C_Map.GetBestMapForUnit, "player")
    for i, fl in ipairs(data.floors) do if fl.mapID == here then return i end end
    return nil
end

function GT.ClearMapCache() cache = {}; missUntil = {} end

-- /ltbeta mapcheck: every map and Dungeon Journal entry with this dungeon's name,
-- and what the game has for each (type, art, boss spots).
function GT.MapDebug(name)
    local say = GT.Say
    name = name or (GT.InstanceName and GT.InstanceName())
    if not name then say("Map check: go into a dungeon first, or type /ltbeta mapcheck Dungeon Name.") return end
    say("Map check for \"" .. name .. "\":")
    local n = 0
    if C_Map and C_Map.GetMapInfo then
        for id = 1, 3000 do
            local info = Call(C_Map.GetMapInfo, id)
            if info and info.name and Same(info.name, name) then
                n = n + 1
                local layers = Call(C_Map.GetMapArtLayers, id)
                local L = type(layers) == "table" and layers[1]
                local tex = Call(C_Map.GetMapArtLayerTextures, id, 1)
                local enc = C_EncounterJournal and Call(C_EncounterJournal.GetEncountersOnMap, id)
                local grp = Call(C_Map.GetMapGroupID, id)
                say(string.format("  map %d \"%s\" type %s, parent %s, group %s, art %s, tiles %d, bosses %d",
                    id, info.name, tostring(info.mapType), tostring(info.parentMapID), tostring(grp),
                    L and (tostring(L.layerWidth) .. "x" .. tostring(L.layerHeight) .. " tile " .. tostring(L.tileWidth)) or "none",
                    type(tex) == "table" and #tex or 0, type(enc) == "table" and #enc or 0))
                if n >= 8 then break end
            end
        end
    end
    if n == 0 then say("  no map with that name in ids 1 to 3000.") end
    local _, _, _, _, _, _, _, instID = Call(GetInstanceInfo)
    say("  instance id " .. tostring(instID) .. ", journal for this map: " .. tostring(EJ_GetInstanceForMap and Call(EJ_GetInstanceForMap, Call(C_Map.GetBestMapForUnit, "player") or 0)))
    local jid = FindJournal(name)
    if jid then
        local r = { Call(EJ_GetInstanceInfo, jid) }
        say("  journal " .. tostring(jid) .. " \"" .. tostring(r[1]) .. "\": map " .. tostring(r[7]) .. ", instance " .. tostring(r[10]))
    else
        say("  not found in the Dungeon Journal by name (" .. tostring(Call(EJ_GetNumTiers)) .. " tiers).")
    end
    local wm = WorldMapFrame and WorldMapFrame.GetMapID and Call(WorldMapFrame.GetMapID, WorldMapFrame)
    say("  world map shows map " .. tostring(wm) .. ".")
    if FDJ() then
        local fj = FDJMap(name)
        local nb, np = 0, 0
        for _, fl in ipairs(fj and fj.floors or {}) do for _, b in ipairs(fl.bosses) do nb = nb + 1; if b.icon then np = np + 1 end end end
        say("  Dungeon Journal: " .. (fj and ("\"" .. fj.key .. "\", " .. #fj.floors .. " floor(s), " .. nb .. " boss spots, " .. np .. " portraits.") or "no map for it."))
    else
        say("  Dungeon Journal (ForeverDungeonJournal) isn't loaded.")
    end
end

-- /ltbeta runcheck: what the game gives Loot Trail for this dungeon's map.
function GT.MapReport(name)
    local say = GT.Say
    say("Map check: map API " .. (C_Map and "yes" or "no") .. ", journal " .. ((C_EncounterJournal and EJ_GetInstanceInfo) and "yes" or "no")
        .. ", boss spots " .. ((C_EncounterJournal and C_EncounterJournal.GetEncountersOnMap) and "yes" or "no") .. ".")
    local here = C_Map and Call(C_Map.GetBestMapForUnit, "player")
    if type(here) ~= "number" and name then
        here = (C_Map and WorldMapID(name)) or (C_Map and FindMapByName(name)) or here
        say("Map check: the game didn't say where you are; found map id " .. tostring(here) .. " by name.")
    else
        say("Map check: map id here " .. tostring(here) .. ".")
    end
    if type(here) == "number" then
        local layers = Call(C_Map.GetMapArtLayers, here)
        local L = type(layers) == "table" and layers[1]
        local tex = Call(C_Map.GetMapArtLayerTextures, here, 1)
        local enc = C_EncounterJournal and Call(C_EncounterJournal.GetEncountersOnMap, here)
        say("Map check: art " .. (L and (tostring(L.layerWidth) .. "x" .. tostring(L.layerHeight)) or "none")
            .. ", " .. (type(tex) == "table" and #tex or 0) .. " tiles, "
            .. (type(enc) == "table" and #enc or 0) .. " bosses on this floor.")
    end
    if name then
        GT.ClearMapCache()
        local d = GT.DungeonMap(name)
        if d then
            local nb = 0
            for _, fl in ipairs(d.floors) do nb = nb + #fl.bosses end
            say("Map check: Loot Trail has a map for " .. name .. ": " .. #d.floors .. " floor(s), " .. nb .. " boss(es).")
        else
            say("Map check: no map for " .. name .. ". The game gave nothing Loot Trail can draw.")
        end
    end
end
