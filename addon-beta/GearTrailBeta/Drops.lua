-- Gear Trail: dungeon drops.
--
-- The guide's dungeon drops (the D entries in its code) get marked in two places:
--   * Dungeon Journal's loot lists: a gold border and a "Gear Trail tracked item"
--     tag on the item's row. Dungeon Journal's files are never changed: Gear Trail
--     follows the call it makes for every item row (the one that draws its
--     favourite star) and draws its own mark on top.
--   * The loot roll, when one drops in a group: a gold border and a
--     "Gear Trail tracked item" tag on the roll (Daylight UI's roll cards or the
--     game's own popup), a line in chat, and a gold warning box where Battle.net
--     toasts pop up (above the chat window) with a sound, so you know to roll Need.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

local LABEL = "Gear Trail tracked item"
local GOLD = { 1, 0.82, 0.1 }

-- A gold frame drawn over another frame --------------------------------------

local function Edges(f, size)
    f.gtEdges = f.gtEdges or {}
    local e = f.gtEdges
    for i = 1, 4 do
        e[i] = e[i] or f:CreateTexture(nil, "OVERLAY", nil, 7)
        e[i]:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95)
        e[i]:ClearAllPoints()
    end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(size)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(size)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(size)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(size)
end

-- Recolours a mark in the tag colour picked in Config.
local function Paint(m)
    GOLD[1], GOLD[2], GOLD[3] = GT.TagRGB()
    if m.fill then m.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], m.gtFillA or 0.08) end
    for _, e in ipairs(m.gtEdges or {}) do e:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95) end
    if m.tag and m.tag.gtEdges then for _, e in ipairs(m.tag.gtEdges) do e:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95) end end
    if m.text then m.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
    if m.title then m.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
end
GT.PaintMark = Paint

local function Mark(host, kind)
    local m = host.gtMark
    if m then Paint(m); return m end
    m = CreateFrame("Frame", nil, host)
    m:SetAllPoints(host)
    m:SetFrameLevel((host:GetFrameLevel() or 1) + 8)
    m:EnableMouse(false)
    m.fill = m:CreateTexture(nil, "OVERLAY", nil, 6)
    m.fill:SetAllPoints()
    m.gtFillA = kind == "row" and 0.10 or 0.06
    m.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], m.gtFillA)
    Edges(m, 2)
    if kind == "roll" then
        -- A tag sitting on the roll's top edge.
        m.tag = CreateFrame("Frame", nil, m)
        m.tag:SetFrameLevel(m:GetFrameLevel() + 2)
        m.tag:SetPoint("CENTER", m, "TOP", 0, 0)
        m.tag.bg = m.tag:CreateTexture(nil, "BACKGROUND")
        m.tag.bg:SetAllPoints()
        m.tag.bg:SetColorTexture(0.12, 0.08, 0.02, 0.95)
        Edges(m.tag, 1)
        m.text = m.tag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        m.text:SetPoint("CENTER", m.tag, "CENTER", 0, 0)
        m.text:SetText(LABEL)
        m.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        local w = (m.text.GetStringWidth and m.text:GetStringWidth()) or 130
        m.tag:SetSize(math.max(120, w + 14), 16)
    else
        m.text = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        m.text:SetText(LABEL)
        m.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    end
    host.gtMark = m
    Paint(m)
    return m
end

-- Dungeon Journal --------------------------------------------------------------

local journalRows = setmetatable({}, { __mode = "k" })   -- row -> item ID

local function ItemName(id)
    if not id then return nil end
    if C_Item and C_Item.GetItemNameByID then
        local ok, name = pcall(C_Item.GetItemNameByID, id)
        if ok and type(name) == "string" then return name end
    end
    if GetItemInfo then
        local ok, name = pcall(GetItemInfo, id)
        if ok and type(name) == "string" then return name end
    end
    return nil
end

local function RowName(row, id)
    local item = row.item
    if type(item) == "table" and type(item[2]) == "string" then return item[2] end
    return ItemName(id)
end

function GT.MarkJournalRow(row, itemID)
    if type(row) ~= "table" or not row.CreateTexture then return false end
    itemID = tonumber(itemID)
    journalRows[row] = itemID or false
    if not GT.Opt("journalTags") then
        if row.gtMark then row.gtMark:Hide() end
        if row.gtHave then row.gtHave:Hide() end
        return false
    end
    local want, owned = false, false
    if itemID then want, owned = GT.IsGuideItem(itemID, RowName(row, itemID)) end
    -- An owned guide item: no gold, no tag, just a small green "Have it".
    if owned then
        if not row.gtHave then
            local holder = CreateFrame("Frame", nil, row)
            holder:SetAllPoints(row)
            holder:SetFrameLevel((row:GetFrameLevel() or 1) + 8)
            holder:EnableMouse(false)
            holder.text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            holder.text:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -28, 5)
            holder.text:SetText("Have it")
            holder.text:SetTextColor(0.3, 0.85, 0.3)
            row.gtHave = holder
        end
        row.gtHave:Show()
    elseif row.gtHave then
        row.gtHave:Hide()
    end
    if not want then
        if row.gtMark then row.gtMark:Hide() end
        return false
    end
    local m = Mark(row, "row")
    -- The tag goes bottom right, left of Dungeon Journal's favourite star; a
    -- short (compact) row only gets the gold border.
    m.text:ClearAllPoints()
    m.text:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -28, 5)
    local h = row.GetHeight and row:GetHeight() or 0
    local w = row.GetWidth and row:GetWidth() or 0
    if h >= 40 and w >= 220 then m.text:Show() else m.text:Hide() end
    m:Show()
    return true
end

-- A new or cleared code: mark the rows already drawn again.
function GT.DropsChanged()
    for row, id in pairs(journalRows) do
        if id then GT.MarkJournalRow(row, id) elseif row.gtMark then row.gtMark:Hide() end
    end
end

local hooked
local function HookJournal()
    if hooked then return true end
    local FDJ = _G.ForeverDungeonJournal_NS
    if type(FDJ) ~= "table" or type(FDJ.UpdateFavouriteIndicator) ~= "function" then return false end
    hooksecurefunc(FDJ, "UpdateFavouriteIndicator", function(row, itemID)
        pcall(GT.MarkJournalRow, row, itemID)
    end)
    hooked = true
    return true
end
GT.HookDungeonJournal = HookJournal

-- Loot rolls -------------------------------------------------------------------

local rolls = {}      -- rollID -> { link, name, canNeed } for guide items rolling now
local marked = {}     -- frame -> true while it carries a mark
local ticker

local function Settings()
    GearTrailBetaDB = type(GearTrailBetaDB) == "table" and GearTrailBetaDB or {}
    if GearTrailBetaDB.rollAlert == nil then GearTrailBetaDB.rollAlert = true end
    return GearTrailBetaDB
end
GT.Settings = Settings

-- Frames under UIParent (two levels down) that carry a roll ID, looked for at
-- most once a second and only while a guide item is rolling.
local extra, extraAt = {}, -10
local function ExtraRollFrames()
    local t = GetTime and GetTime() or 0
    if t - extraAt < 1 then return extra end
    extraAt = t
    extra = {}
    if not (UIParent and UIParent.GetChildren) then return extra end
    local function look(f, depth)
        if type(f) ~= "table" or (f.IsForbidden and f:IsForbidden()) then return end
        if not (f.IsShown and f:IsShown()) then return end
        if type(rawget(f, "rollID")) == "number" then extra[#extra + 1] = f end
        if depth < 2 and f.GetChildren then
            for _, c in ipairs({ f:GetChildren() }) do look(c, depth + 1) end
        end
    end
    for _, f in ipairs({ UIParent:GetChildren() }) do look(f, 1) end
    return extra
end

local function RollFrames()
    local out = {}
    local seen = {}
    local function add(f, id)
        if type(f) == "table" and f.GetObjectType and not seen[f] then
            if not (f.IsForbidden and f:IsForbidden()) then
                seen[f] = true
                out[#out + 1] = { f, id }
            end
        end
    end
    -- Daylight UI's roll cards (they carry the roll as card.drop).
    local stack = _G.DaylightUIRollStack
    if type(stack) == "table" and stack.GetChildren then
        for _, card in ipairs({ stack:GetChildren() }) do
            local d = rawget(card, "drop")
            if type(d) == "table" then add(card, d.rollID) end
        end
    end
    -- The game's popups.
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
        local f = _G["GroupLootFrame" .. i]
        if type(f) == "table" then add(f, rawget(f, "rollID")) end
    end
    local c = _G.GroupLootContainer
    if type(c) == "table" and type(rawget(c, "rollFrames")) == "table" then
        for _, f in pairs(c.rollFrames) do add(f, rawget(f, "rollID")) end
    end
    -- With the game's own controller mode on, it rolls in a window of its own.
    -- Any shown frame near the top of the screen that carries a roll ID counts.
    for _, f in ipairs(ExtraRollFrames()) do add(f, rawget(f, "rollID")) end
    return out
end

local function Seen(f)
    if not (f.IsVisible and f:IsVisible()) then return false end
    return (f.GetEffectiveAlpha and f:GetEffectiveAlpha() or 1) > 0.05
end

-- Marks the rolls in sight; returns how many it marked.
function GT.MarkRolls()
    local count = 0
    local now = {}
    -- Rolls last a minute or two; never hold one longer than five.
    local t = GetTime and GetTime() or 0
    for id, r in pairs(rolls) do
        if t - (r.at or t) > 300 then rolls[id] = nil end
    end
    for _, pair in ipairs(RollFrames()) do
        local f, id = pair[1], pair[2]
        if type(id) == "number" and rolls[id] and Seen(f) then
            Mark(f, "roll"):Show()
            now[f] = true
            count = count + 1
        end
    end
    for f in pairs(marked) do
        if not now[f] and f.gtMark then f.gtMark:Hide() end
    end
    marked = now
    return count
end

local function StopTicker()
    if ticker then ticker:Cancel(); ticker = nil end
end

local function StartTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(0.2, function()
        local ok = pcall(GT.MarkRolls)
        if not ok or (not next(rolls) and not next(marked)) then StopTicker() end
    end)
end

-- The loot warning: a gold box where the game's Battle.net toasts pop up (just
-- above the chat window, following it wherever it's moved), gone after a few
-- seconds. The newest drop replaces the one before.
local ALERT_TIME = 8

function GT.PlaceLikeToast(a)
    local toast = _G.BNToastFrame
    if type(toast) == "table" and toast.GetNumPoints and toast:GetNumPoints() > 0 then
        local placed = false
        for i = 1, toast:GetNumPoints() do
            local p, rel, rp, x, y = toast:GetPoint(i)
            if p and rel ~= a then
                a:SetPoint(p, rel or UIParent, rp or p, x or 0, y or 0)
                placed = true
            end
        end
        if placed then return "toast" end
    end
    local alert = _G.ChatAlertFrame
    if type(alert) == "table" and alert.GetNumPoints and alert:GetNumPoints() > 0 then
        a:SetPoint("BOTTOMLEFT", alert, "TOPLEFT", 0, 4)
        return "chatalert"
    end
    local chat = _G.ChatFrame1
    if type(chat) == "table" and chat.GetNumPoints and chat:GetNumPoints() > 0 then
        a:SetPoint("BOTTOMLEFT", chat, "TOPLEFT", 0, 34)
        return "chat"
    end
    return nil
end
local alertFrame, alertToken
function GT.ShowAlert(item, what)
    local a = alertFrame
    if not a then
        a = CreateFrame("Frame", "GearTrailBetaAlert", UIParent)
        a:SetFrameStrata("HIGH")
        a:SetClampedToScreen(true)
        a:SetSize(340, 56)
        if a.EnableMouse then a:EnableMouse(false) end
        local bg = a:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.08, 0.06, 0.02, 0.92)
        Edges(a, 2)
        a.icon = a:CreateTexture(nil, "ARTWORK")
        a.icon:SetSize(36, 36)
        a.icon:SetPoint("LEFT", a, "LEFT", 10, 0)
        a.icon:SetTexture("Interface\\AddOns\\GearTrailBeta\\Media\\Icon")
        a.title = a:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        a.title:SetPoint("TOPLEFT", a.icon, "TOPRIGHT", 10, -1)
        a.title:SetPoint("RIGHT", a, "RIGHT", -10, 0)
        a.title:SetJustifyH("LEFT")
        a.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        a.text = a:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        a.text:SetPoint("BOTTOMLEFT", a.icon, "BOTTOMRIGHT", 10, 1)
        a.text:SetPoint("RIGHT", a, "RIGHT", -10, 0)
        a.text:SetJustifyH("LEFT")
        if a.text.SetWordWrap then a.text:SetWordWrap(false) end
        alertFrame = a
    end
    -- Exactly where the Battle.net toasts pop up. First the toast frame's own
    -- spot (so wherever an add-on has moved it, the warning goes there too),
    -- then the game's ChatAlertFrame on top of chat, then the chat window
    -- itself, and if none of those exist, the bottom left of the screen.
    a:ClearAllPoints()
    -- Where it goes is picked in Config: the toast spot, above chat, or a spot you dragged it to.
    local spot, pt = GT.Opt("alertSpot"), GearTrailBetaDB and GearTrailBetaDB.alertPoint
    local placed = false
    if spot == "custom" and type(pt) == "table" and pt[1] then
        placed = pcall(a.SetPoint, a, pt[1], UIParent, pt[2] or pt[1], pt[3] or 0, pt[4] or 0)
    elseif spot == "chat" and ChatFrame1 then
        placed = pcall(a.SetPoint, a, "BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 34)
    end
    if not placed and not GT.PlaceLikeToast(a) then
        a:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 20, 260)
    end
    Paint(a)
    a.title:SetText(LABEL .. " - " .. (what or "Roll Need!"))
    a.text:SetText(item or "")
    if a.SetAlpha then a:SetAlpha(1) end
    a:Show()
    local token = {}
    alertToken = token
    if C_Timer and C_Timer.After then
        C_Timer.After(tonumber(GT.Opt("alertTime")) or ALERT_TIME, function()
            if alertToken ~= token then return end
            if UIFrameFadeOut then
                UIFrameFadeOut(a, 1, 1, 0)
                C_Timer.After(1.05, function() if alertToken == token then a:Hide() end end)
            else
                a:Hide()
            end
        end)
    end
    return a
end

local function Alert(rollID, r)
    local s = Settings()
    local item = r.link or ("[" .. (r.name or "?") .. "]")
    local text
    if r.canNeed == false then
        text = LABEL .. " dropped: " .. item .. ". You can't roll Need on it."
    else
        text = LABEL .. " dropped: " .. item .. ". Roll Need!"
    end
    -- Groupmates whose guides want it too (Config: Co-op).
    local others = GT.GroupNeeders and GT.GroupNeeders(r.itemID, r.name) or {}
    if #others > 0 and GT.Opt("whoNeeds") then
        text = text .. " Also needed by " .. table.concat(others, ", ") .. "."
    end
    if GT.Opt("chatLines") then GT.Say(text) end
    if GT.Opt("alert") then
        local what = r.canNeed == false and "You can't roll Need on it." or "Roll Need!"
        if #others > 0 and GT.Opt("clashWarn") then what = what .. " " .. table.concat(others, ", ") .. " want" .. (#others == 1 and "s" or "") .. " it too." end
        pcall(GT.ShowAlert, item, what)
        if GT.Opt("sound") and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
    end
end

-- Party chat: when a drop is on someone's guide, one line in party (or instance)
-- chat says who it's for, so the whole group knows who should roll Need, even people
-- without Gear Trail (Config: Co-op). Only one Gear Trail user in the group posts it:
-- the first by name posts at once; anyone else waits a moment and posts only if
-- nobody has. Lines already seen in chat aren't posted again.
local CHAT_TAG = "Gear Trail:"
local posted = {}   -- item name -> when a Gear Trail line about it was last seen or sent
local function Short(n) return (tostring(n or ""):gsub("%-.*$", "")) end
local function GroupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    return GT.GroupChannel and GT.GroupChannel() or "PARTY"
end
-- Am I the one who posts? The first name, alphabetically, of the group's Gear Trail users.
function GT.LootPoster()
    local me = Short(UnitName and UnitName("player"))
    local first = me
    for _, m in ipairs(GT.PartyMembers and GT.PartyMembers() or {}) do
        local n = Short(m.name)
        if GT.PartyState and GT.PartyState(m.name) and n < first then first = n end
    end
    return first == me
end
function GT.LootChatLine(link, name, needers)
    if #needers == 0 then return nil end
    local who = needers[1]
    if #needers == 2 then who = needers[1] .. " and " .. needers[2]
    elseif #needers > 2 then who = table.concat(needers, ", ", 1, #needers - 1) .. " and " .. needers[#needers] end
    return CHAT_TAG .. " " .. (link or ("[" .. (name or "?") .. "]")) .. " is on " .. who .. "'s gear guide."
end
local function Recent(name)
    local t = posted[string.lower(name or "")]
    return t and (GetTime() - t) < 20
end
local function PostLoot(link, name, needers)
    if not (GT.Opt("partyLoot") and IsInGroup and IsInGroup()) then return end
    local line = GT.LootChatLine(link, name, needers)
    if not line then return end
    local function Send()
        if Recent(name) then return end
        posted[string.lower(name or "")] = GetTime()
        if SendChatMessage then pcall(SendChatMessage, line, GroupChannel()) end
    end
    if GT.LootPoster() then
        Send()
    elseif C_Timer and C_Timer.After then
        C_Timer.After(2 + math.random() * 1.5, Send)   -- the poster may not have Gear Trail running
    end
end
GT.PostLoot = PostLoot
-- Seeing another Gear Trail user's line: don't post the same item again.
local chatWatch = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER" }) do
    pcall(chatWatch.RegisterEvent, chatWatch, e)
end
chatWatch:SetScript("OnEvent", function(_, _, msg)
    if type(msg) ~= "string" or msg:sub(1, #CHAT_TAG) ~= CHAT_TAG then return end
    local name = msg:match("%[(.-)%]")
    if name then posted[string.lower(name)] = GetTime() end
end)
GT.LootChatSeen = function(msg) chatWatch:GetScript("OnEvent")(chatWatch, "CHAT_MSG_PARTY", msg) end

function GT.OnLootRoll(rollID)
    rollID = tonumber(rollID)
    if not rollID then return false end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    local name, canNeed
    if GetLootRollItemInfo then
        local info = { GetLootRollItemInfo(rollID) }
        name, canNeed = info[2], info[6]
    end
    local itemID = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or nil
    if type(name) ~= "string" and type(link) == "string" then name = string.match(link, "%[(.-)%]") end
    local want, owned = GT.IsGuideItem(itemID, name)
    -- Who it's for, for party chat: you (when it's on your guide and you don't have it),
    -- then groupmates whose guides want it.
    local needers = {}
    if want and not owned then needers[1] = Short(UnitName and UnitName("player")) end
    for _, n in ipairs(GT.GroupNeeders and GT.GroupNeeders(itemID, name) or {}) do needers[#needers + 1] = Short(n) end
    pcall(PostLoot, link, name, needers)
    if owned then
        -- No tag, box or sound for owned items: just one chat line.
        if GT.Opt("chatLines") then GT.Say((link or ("[" .. (name or "?") .. "]")) .. " dropped. You already own it.") end
        return false
    end
    if not want then return false end
    local r = { link = link, name = name, itemID = itemID, canNeed = canNeed, at = GetTime and GetTime() or 0 }
    rolls[rollID] = r
    Alert(rollID, r)
    if C_Timer and C_Timer.After then C_Timer.After(0, function() pcall(GT.MarkRolls) end) end
    StartTicker()
    return true
end

local function RollOver(rollID)
    rollID = tonumber(rollID)
    if rollID and rolls[rollID] then
        rolls[rollID] = nil
        pcall(GT.MarkRolls)
    end
end

-- Events -------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("START_LOOT_ROLL")
f:RegisterEvent("CANCEL_LOOT_ROLL")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
f:RegisterEvent("LOOT_ROLLS_COMPLETE")
f:SetScript("OnEvent", function(_, event, a)
    if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
        if HookJournal() then f:UnregisterEvent("ADDON_LOADED") end
    elseif event == "START_LOOT_ROLL" then
        pcall(GT.OnLootRoll, a)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        -- An item you just got stops being tagged in Dungeon Journal.
        pcall(GT.DropsChanged)
    elseif event == "CANCEL_LOOT_ROLL" then
        RollOver(a)
    elseif event == "LOOT_ROLLS_COMPLETE" then
        -- The game finished every roll of a loot window: drop what's over.
        for id in pairs(rolls) do
            local link = GetLootRollItemLink and GetLootRollItemLink(id)
            if not link then rolls[id] = nil end
        end
        pcall(GT.MarkRolls)
    end
end)
