-- Gear Trail Beta: dungeon maps for the Current run page.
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

local cache = {}

-- The map for a dungeon, by name: { name, floors = { {mapID, name, w, h, tileW, tileH,
-- cols, tex, bosses} } }, or nil when the game has none for it.
function GT.DungeonMap(name)
    if not name or name == "" then return nil end
    local key = N(name)
    if cache[key] ~= nil then return cache[key] or nil end
    local first
    -- Inside it: start from the map you're on.
    local inside = GT.InstanceName and GT.InstanceName()
    if inside and Same(inside, name) and C_Map and C_Map.GetBestMapForUnit then
        first = Call(C_Map.GetBestMapForUnit, "player")
    end
    -- Otherwise (or the game didn't say): the Dungeon Journal's map for it.
    if not first then
        local jid = FindJournal(name)
        if jid then first = select(7, Call(EJ_GetInstanceInfo, jid)) end
    end
    if type(first) ~= "number" or first <= 0 then
        cache[key] = false   -- nothing for this dungeon; a /reload checks again
        return nil
    end
    local floors = {}
    for _, fl in ipairs(Floors(first)) do
        if FillFloor(fl) then floors[#floors + 1] = fl end
    end
    local data = #floors > 0 and { name = name, floors = floors } or false
    cache[key] = data
    return data or nil
end

-- Which floor you're on right now (its number in the list), when inside.
function GT.DungeonMapFloor(data)
    if not (data and C_Map and C_Map.GetBestMapForUnit) then return nil end
    local here = Call(C_Map.GetBestMapForUnit, "player")
    for i, fl in ipairs(data.floors) do if fl.mapID == here then return i end end
    return nil
end

function GT.ClearMapCache() cache = {} end
