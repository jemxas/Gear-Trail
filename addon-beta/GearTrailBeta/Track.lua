-- Gear Trail: Track quest.
--
-- Points the way to a row's quest giver (or the quest, once it's in your log)
-- with whatever you have, all at once:
-- - the game's own map pin, super-tracked so the game shows its arrow and distance
-- - Forever Routes' arrow, through its public ForceWaypoint call (it goes back to
--   its own route when its guide moves to the next step)
-- - TomTom, if installed
-- A quest already in your log is also put on the game's quest tracking, which
-- Questie and Daylight UI's arrow follow.
-- None of these are protected calls, so Track works in a fight too.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

GT.tracked = nil   -- quest id being pointed at
local tomtomUID
local mine = {}    -- what Track set, so Untrack takes back only that

local function say(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff7fd1ffGear Trail (Beta):|r " .. msg) end
end
GT.Say = say

local function nativePin(map, x, y)
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if C_Map.CanSetUserWaypointOnMap then
        local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, map)
        if ok and not can then return false end
    end
    local ok = pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
        mine.pin = { map = map, x = x, y = y }
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    end)
    return ok
end

local function foreverRoutes(map, x, y, text)
    local FR = _G.ForeverRoutes
    if type(FR) ~= "table" or type(FR.ForceWaypoint) ~= "function" then return false end
    -- Forever Routes only points while its guide window is open.
    if type(FR.cdb) == "table" and FR.cdb.shown == false then return false end
    local goal = { map = map, x = x * 100, y = y * 100, text = text }
    local ok = pcall(FR.ForceWaypoint, FR, goal)
    if ok then mine.frGoal = goal end
    return ok
end

local function tomtom(map, x, y, text)
    local T = _G.TomTom
    if type(T) ~= "table" or type(T.AddWaypoint) ~= "function" then return false end
    if tomtomUID and T.RemoveWaypoint then pcall(T.RemoveWaypoint, T, tomtomUID) end
    local ok, uid = pcall(T.AddWaypoint, T, map, x, y, {
        title = text, persistent = false, minimap = true, world = true, from = "Gear Trail",
    })
    if ok then tomtomUID = uid end
    return ok
end

local function questTracking(id)
    if not GT.InLog(id) then return false end
    local ok = false
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        ok = pcall(C_SuperTrack.SetSuperTrackedQuestID, id)
    end
    if C_QuestLog and C_QuestLog.AddQuestWatch then
        local watched = C_QuestLog.GetQuestWatchType and C_QuestLog.GetQuestWatchType(id)
        if not watched then
            pcall(C_QuestLog.AddQuestWatch, id)
            mine.watch = id   -- only taken back if Gear Trail added it
        end
    end
    mine.super = id
    return ok
end

-- r is a row from GT.Look. Tracking the quest that's already tracked untracks it.
function GT.Track(r)
    if not r or not r.step then return end
    local g = r.giver
    local label = r.stepName or ("Quest " .. r.step)
    if GT.tracked == r.step then
        GT.Untrack()
        say("Stopped tracking " .. label .. ".")
        return
    end
    if GT.tracked then GT.Untrack() end
    GT.tracked = r.step
    if r.inLog then
        questTracking(r.step)
        say("Tracking " .. label .. " (in your quest log).")
        return
    end
    if g and g.map and g.x then
        local text = label .. ": " .. (g.name or "quest giver")
        local shown = {}
        if nativePin(g.map, g.x, g.y) then shown[#shown + 1] = "map pin" end
        -- The arrow picked in Config; the other one stands in if it isn't installed.
        local arrow = GT.Opt and GT.Opt("arrow") or "routes"
        if arrow == "routes" then
            if foreverRoutes(g.map, g.x, g.y, text) then shown[#shown + 1] = "Forever Routes arrow"
            elseif tomtom(g.map, g.x, g.y, text) then shown[#shown + 1] = "TomTom" end
        elseif arrow == "tomtom" then
            if tomtom(g.map, g.x, g.y, text) then shown[#shown + 1] = "TomTom"
            elseif foreverRoutes(g.map, g.x, g.y, text) then shown[#shown + 1] = "Forever Routes arrow" end
        end
        local where = string.format("%s, %s (%.1f, %.1f)", g.name or "Quest giver", g.zone or "?", g.x * 100, g.y * 100)
        if #shown > 0 then
            say(label .. ": " .. where .. " - " .. table.concat(shown, ", ") .. ".")
        else
            say(label .. ": " .. where .. ".")
        end
        return
    end
    if g and g.kind == "item" then
        say(label .. " starts from " .. (g.name or "an item") .. ". Loot it, then use it to start the quest.")
    elseif g and g.instance then
        say(label .. ": " .. (g.name or "the quest giver") .. " is inside " .. (g.zone or "a dungeon") .. ".")
    else
        local where = r.zone and r.zone ~= "" and (" Look in " .. r.zone .. ".") or ""
        say("No map spot for " .. label .. " in Questie's data." .. where)
    end
end

-- Takes back what Track set: the map pin and arrow (if it's still Gear Trail's),
-- Forever Routes' arrow (it goes back to its own guide), TomTom, and the quest
-- tracking it added. Anything you set yourself since is left alone.
function GT.Untrack()
    GT.tracked = nil
    local T = _G.TomTom
    if tomtomUID and type(T) == "table" and T.RemoveWaypoint then pcall(T.RemoveWaypoint, T, tomtomUID) end
    tomtomUID = nil
    local FR = _G.ForeverRoutes
    if mine.frGoal and type(FR) == "table" and FR.forcedGoal == mine.frGoal then
        FR.forcedGoal = nil
        if type(FR.ResetWaypoint) == "function" then pcall(FR.ResetWaypoint, FR) end
    end
    if mine.pin and C_Map and C_Map.HasUserWaypoint and C_Map.GetUserWaypoint and C_Map.ClearUserWaypoint then
        local okHas, has = pcall(C_Map.HasUserWaypoint)
        local okGet, p = pcall(C_Map.GetUserWaypoint)
        local pos = okGet and type(p) == "table" and p.position
        local px, py = pos and pos.x, pos and pos.y
        if okHas and has and p and p.uiMapID == mine.pin.map and px and math.abs(px - mine.pin.x) < 0.001 and math.abs(py - mine.pin.y) < 0.001 then
            pcall(C_Map.ClearUserWaypoint)
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, false) end
        end
    end
    if mine.super and C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.SetSuperTrackedQuestID then
        local ok, now = pcall(C_SuperTrack.GetSuperTrackedQuestID)
        if ok and now == mine.super then pcall(C_SuperTrack.SetSuperTrackedQuestID, 0) end
    end
    if mine.watch and C_QuestLog and C_QuestLog.RemoveQuestWatch then pcall(C_QuestLog.RemoveQuestWatch, mine.watch) end
    mine = {}
end

-- Show on map: opens the world map on the quest giver's zone with the game's
-- map pin on the spot, without taking over your arrow (that's Track). A quest
-- already in your log opens on its own zone.
-- Only C_Map.OpenWorldMap opens the map: the map's own Lua (OpenWorldMap,
-- QuestMapFrame_OpenToQuestDetails, WorldMapFrame:SetMapID) taints it when an
-- add-on calls it, and the game then blocks it ("ForceTaint_Strong"). Not in a
-- fight, like Daylight UI's own Show on map.
function GT.ShowOnMap(r)
    if not r or not r.step then return false end
    local label = r.stepName or ("Quest " .. r.step)
    if InCombatLockdown and InCombatLockdown() then
        say("Can't open the map in a fight. Try again once it's over.")
        return false
    end
    local map, g = nil, r.giver
    if r.inLog and type(GetQuestUiMapID) == "function" then
        local ok, m = pcall(GetQuestUiMapID, r.step, true)
        if ok and type(m) == "number" and m > 0 then map = m end
    end
    if not map then
        if not (g and g.map and g.x) then
            if g and g.kind == "item" then
                say(label .. " starts from " .. (g.name or "an item") .. ", so there's no spot to show. Loot it, then use it.")
            elseif g and g.instance then
                say(label .. ": " .. (g.name or "the quest giver") .. " is inside " .. (g.zone or "a dungeon") .. ".")
            else
                say("No map spot for " .. label .. " in Questie's data.")
            end
            return false
        end
        map = g.map
        if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
            pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(g.map, g.x, g.y))
        end
        say(string.format("%s: %s, %s (%.1f, %.1f) is marked on your map.", label, g.name or "Quest giver", g.zone or "?", g.x * 100, g.y * 100))
    end
    if not (C_Map and C_Map.OpenWorldMap) then return false end
    return (pcall(C_Map.OpenWorldMap, map))
end

-- Picking up the tracked quest takes its arrow and map pin away: they led to
-- the quest giver, and you're done there. Handing in a tracked quest does the
-- same. (The game's QUEST_ACCEPTED gives the quest's ID, and on older clients
-- its log index first, so both are looked at.)
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("QUEST_ACCEPTED")
    ev:RegisterEvent("QUEST_TURNED_IN")
    ev:SetScript("OnEvent", function(_, event, a, b)
        local id = GT.tracked
        if not id then return end
        if a ~= id and b ~= id then return end
        GT.Untrack()
        if event == "QUEST_ACCEPTED" then
            say("Picked up the tracked quest; its arrow is cleared.")
        end
        if GT.RefreshWindow then pcall(GT.RefreshWindow) end
    end)
end
