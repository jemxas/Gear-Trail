-- Loot Trail: dungeon drops.
--
-- The guide's dungeon drops (the D entries in its code) get marked in three places:
--   * Dungeon Journal's loot lists: a gold border and a "Loot Trail tracked item"
--     tag on the item's row. Dungeon Journal's files are never changed: Loot Trail
--     follows the call it makes for every item row (the one that draws its
--     favourite star) and draws its own mark on top.
--   * The loot roll, when one drops in a group: a gold border and a
--     "Loot Trail tracked item" tag on the roll (Daylight UI's roll cards or the
--     game's own popup), a line in chat, and a gold warning box where Battle.net
--     toasts pop up (above the chat window) with a sound, so you know to roll Need.
--   * The loot window of a mob or chest: a gold border and glow on the item's row.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

local LABEL = "Loot Trail tracked item"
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

-- A soft glow just outside the frame, fading out.
local GLOW = 7
local function PaintGlow(m)
    if not m.glow then return end
    local function fade(t, dir, a1, a2)
        t:SetColorTexture(1, 1, 1, 1)
        local ok = CreateColor and pcall(t.SetGradient, t, dir,
            CreateColor(GOLD[1], GOLD[2], GOLD[3], a1), CreateColor(GOLD[1], GOLD[2], GOLD[3], a2))
        if not ok then t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], (a1 + a2) / 2) end
    end
    local g = m.glow
    fade(g[1], "VERTICAL", 0.5, 0); fade(g[2], "VERTICAL", 0, 0.5)
    fade(g[3], "HORIZONTAL", 0, 0.5); fade(g[4], "HORIZONTAL", 0.5, 0)
end
local function Glow(m)
    local g = {}
    for i = 1, 4 do g[i] = m:CreateTexture(nil, "BACKGROUND") end
    g[1]:SetPoint("BOTTOMLEFT", m, "TOPLEFT"); g[1]:SetPoint("BOTTOMRIGHT", m, "TOPRIGHT"); g[1]:SetHeight(GLOW)
    g[2]:SetPoint("TOPLEFT", m, "BOTTOMLEFT"); g[2]:SetPoint("TOPRIGHT", m, "BOTTOMRIGHT"); g[2]:SetHeight(GLOW)
    g[3]:SetPoint("TOPRIGHT", m, "TOPLEFT"); g[3]:SetPoint("BOTTOMRIGHT", m, "BOTTOMLEFT"); g[3]:SetWidth(GLOW)
    g[4]:SetPoint("TOPLEFT", m, "TOPRIGHT"); g[4]:SetPoint("BOTTOMLEFT", m, "BOTTOMRIGHT"); g[4]:SetWidth(GLOW)
    m.glow = g
end

-- Recolours a mark in the tag colour picked in Config.
local function Paint(m)
    GOLD[1], GOLD[2], GOLD[3] = GT.TagRGB()
    if m.fill then m.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], m.gtFillA or 0.08) end
    for _, e in ipairs(m.gtEdges or {}) do e:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95) end
    if m.tag and m.tag.gtEdges then for _, e in ipairs(m.tag.gtEdges) do e:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95) end end
    if m.text then m.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
    if m.title then m.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end
    PaintGlow(m)
end
GT.PaintMark = Paint

local function Mark(host, kind)
    local m = host.gtMark
    if m then Paint(m); return m end
    m = CreateFrame("Frame", nil, host)
    m:SetAllPoints(host)
    m:SetFrameLevel((GT.Ask(host, "GetFrameLevel") or 1) + 8)
    m:EnableMouse(false)
    m.fill = m:CreateTexture(nil, "OVERLAY", nil, 6)
    m.fill:SetAllPoints()
    m.gtFillA = kind == "row" and 0.10 or 0.06
    m.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], m.gtFillA)
    Edges(m, 2)
    if kind ~= "row" then Glow(m) end
    if kind == "roll" or kind == "pad" then
        -- A tag sitting on the roll's top edge (a little lower in the controller's
        -- roll list, which cuts off anything above its first roll).
        m.tag = CreateFrame("Frame", nil, m)
        m.tag:SetFrameLevel(m:GetFrameLevel() + 2)
        m.tag:SetPoint("CENTER", m, "TOP", 0, kind == "pad" and -3 or 0)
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
    elseif kind == "row" then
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
            holder:SetFrameLevel((GT.Ask(row, "GetFrameLevel") or 1) + 8)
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
    local h, w = GT.Ask(row, "GetHeight") or 0, GT.Ask(row, "GetWidth") or 0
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
    LootTrailDB = type(LootTrailDB) == "table" and LootTrailDB or {}
    if LootTrailDB.rollAlert == nil then LootTrailDB.rollAlert = true end
    return LootTrailDB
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
    -- Some frames here (the game's own, and other add-ons') keep whether they're shown
    -- secret; those are passed over, and one that won't be read never stops the rest.
    local function look(f, depth)
        if type(f) ~= "table" or GT.Ask(f, "IsForbidden") or not GT.Ask(f, "IsShown") then return end
        local id = rawget(f, "rollID")
        if not GT.IsSecret(id) and type(id) == "number" then extra[#extra + 1] = f end
        if depth < 2 then
            for _, c in ipairs(GT.Kids(f)) do pcall(look, c, depth + 1) end
        end
    end
    for _, f in ipairs(GT.Kids(UIParent)) do pcall(look, f, 1) end
    return extra
end

-- The rows a scrolling list is showing right now.
local function Rows(list)
    local out = {}
    local box = type(list) == "table" and list.ScrollBox
    if type(box) == "table" and box.ForEachFrame then
        pcall(box.ForEachFrame, box, function(row) out[#out + 1] = row end)
    end
    return out
end

local test   -- the glow test's windows while they're up (see the end of this file)

local function RollFrames()
    local out = {}
    local seen = {}
    local function add(f, id, kind)
        if type(f) == "table" and f.GetObjectType and not seen[f] and not GT.IsSecret(id) then
            if not GT.Ask(f, "IsForbidden") then
                seen[f] = true
                out[#out + 1] = { f, id, kind or "roll" }
            end
        end
    end
    -- Daylight UI's roll cards (they carry the roll as card.drop).
    local stack = _G.DaylightUIRollStack
    if type(stack) == "table" then
        for _, card in ipairs(GT.Kids(stack)) do
            local d = rawget(card, "drop")
            if type(d) == "table" then add(card, d.rollID) end
        end
    end
    -- The glow test's own: Daylight UI's card and the controller's roll.
    if test and test.card then add(test.card, test.card.drop and test.card.drop.rollID) end
    for _, f in ipairs(Rows(test and test.pad)) do add(f, rawget(f, "rollID"), "pad") end
    -- The game's popups.
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
        local f = _G["GroupLootFrame" .. i]
        if type(f) == "table" then add(f, rawget(f, "rollID")) end
    end
    local c = _G.GroupLootContainer
    if type(c) == "table" and type(rawget(c, "rollFrames")) == "table" then
        for _, f in pairs(c.rollFrames) do add(f, rawget(f, "rollID")) end
    end
    -- With the game's own controller mode on, it rolls in a list of its own.
    for _, f in ipairs(Rows(_G.GamepadGroupLootRollFrame)) do add(f, rawget(f, "rollID"), "pad") end
    -- Any other shown frame near the top of the screen that carries a roll ID counts.
    for _, f in ipairs(ExtraRollFrames()) do add(f, rawget(f, "rollID")) end
    return out
end

local function Seen(f)
    -- When the game won't say, it counts as in sight: the mark hides along with it.
    if GT.Ask(f, "IsVisible") == false then return false end
    return (GT.Ask(f, "GetEffectiveAlpha") or 1) > 0.05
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
        if type(id) == "number" and rolls[id] and Seen(f)
            and pcall(function() Mark(f, pair[3]):Show() end) then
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

-- The loot window ----------------------------------------------------------------

-- Marks the guide items in the game's loot window; returns how many it marked. Its
-- rows are reused as it scrolls, so it's looked at again while the window is open.
local lootMarked = {}
function GT.MarkLoot()
    local now, count = {}, 0
    local function look(row, link)
        local id = link and tonumber(string.match(link, "item:(%d+)"))
        if id and GT.Ask(row, "IsShown") ~= false and GT.IsGuideItem(id, string.match(link, "%[(.-)%]")) then
            Mark(row, "loot"):Show()
            now[row] = true
            count = count + 1
        end
    end
    if LootFrame and GT.Ask(LootFrame, "IsShown") ~= false then
        for _, row in ipairs(Rows(LootFrame)) do
            local ok, slot = pcall(row.GetSlotIndex, row)
            local okL, link = pcall(GetLootSlotLink, ok and slot or 0)
            look(row, okL and GT.Plain(link) or nil)
        end
    end
    -- The glow test's rows carry their link themselves.
    for _, row in ipairs(Rows(test and test.loot)) do look(row, row.gtLink) end
    for row in pairs(lootMarked) do
        if not now[row] and row.gtMark then row.gtMark:Hide() end
    end
    lootMarked = now
    return count
end
local lootTicker
local function StopLoot()
    if lootTicker then lootTicker:Cancel(); lootTicker = nil end
    pcall(GT.MarkLoot)
end
local function StartLoot()
    pcall(GT.MarkLoot)
    if lootTicker or not (C_Timer and C_Timer.NewTicker) then return end
    lootTicker = C_Timer.NewTicker(0.1, function() pcall(GT.MarkLoot) end)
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
        a = CreateFrame("Frame", "LootTrailAlert", UIParent)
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
        a.icon:SetTexture("Interface\\AddOns\\LootTrail\\Media\\Icon")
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
    local spot, pt = GT.Opt("alertSpot"), LootTrailDB and LootTrailDB.alertPoint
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

-- Party chat: when a drop is on your gear guide (and you don't have it yet), one
-- line in party (or instance / raid) chat says you need it, like
-- "Loot Trail: Jemxas needs [Sporid Cape]." so the whole group knows who should roll
-- Need, even people without Loot Trail (Config: Co-op). Everyone's Loot Trail only
-- ever speaks for its own player, so there's nothing to coordinate and no doubles:
-- if it's on two guides, two people each post their own line.
local CHAT_TAG = "Loot Trail:"
local posted = {}   -- roll id -> posted
local function Short(n) return (tostring(n or ""):gsub("%-.*$", "")) end
local function GroupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    return GT.GroupChannel and GT.GroupChannel() or "PARTY"
end
function GT.LootChatLine(link, name, who)
    if not who or who == "" then return nil end
    return CHAT_TAG .. " " .. who .. " needs " .. (link or ("[" .. (name or "?") .. "]")) .. "."
end
local function PostLoot(rollID, link, name)
    if not (GT.Opt("partyLoot") and IsInGroup and IsInGroup()) then return false end
    local key = rollID or (link or name)
    if posted[key] then return false end
    local line = GT.LootChatLine(link, name, Short(UnitName and UnitName("player")))
    if not line then return false end
    posted[key] = true
    if SendChatMessage then pcall(SendChatMessage, line, GroupChannel()) end
    return true
end
GT.PostLoot = PostLoot

function GT.OnLootRoll(rollID)
    rollID = tonumber(rollID)
    if not rollID then return false end
    if GT.GlowTestStop then pcall(GT.GlowTestStop) end   -- a real roll ends the glow test first
    local link = GT.Plain(GetLootRollItemLink and GetLootRollItemLink(rollID))
    local name, canNeed
    if GetLootRollItemInfo then
        local info = { GetLootRollItemInfo(rollID) }
        name, canNeed = GT.Plain(info[2]), info[6]
    end
    local itemID = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or nil
    if type(name) ~= "string" and type(link) == "string" then name = string.match(link, "%[(.-)%]") end
    local want, owned = GT.IsGuideItem(itemID, name)
    -- On your guide and not yours yet: say so in party chat.
    if want and not owned then pcall(PostLoot, rollID, link, name) end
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
f:RegisterEvent("LOOT_OPENED")
f:RegisterEvent("LOOT_CLOSED")
f:SetScript("OnEvent", function(_, event, a)
    if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
        if HookJournal() then f:UnregisterEvent("ADDON_LOADED") end
    elseif event == "LOOT_OPENED" then
        StartLoot()
    elseif event == "LOOT_CLOSED" then
        StopLoot()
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

-- /ltrail glowtest ----------------------------------------------------------------
-- A loot window, the roll windows and an item tooltip at once, holding a real item
-- from your guide, so the glow can be looked at without waiting for a drop. The game
-- only opens its own loot and roll windows for real loot, and an add-on filling them
-- could break them, so those are copies drawn with the game's art. With Daylight UI
-- the copies get Daylight UI's look, and the roll card is made by Daylight UI itself.
-- The glow goes on through the same code as for a real drop. Nothing is rolled on,
-- nothing is said to the group, and it all closes by itself.
do
    local ROLL_ID, STAY, OTHER = -90210, 90, 2589   -- 2589: Linen Cloth, the row that must not glow
    local ART = "Interface\\LootFrame\\LootToast"

    local function Info(id, name)
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local n, link, q, icon, _
        if get then n, link, q, _, _, _, _, _, _, icon = get(id) end
        if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
        n = GT.Plain(n)
        return { id = id, name = n or name, cached = n ~= nil, quality = q or 2, icon = icon or 134400,
            link = GT.Plain(link) or ("|cff1eff00|Hitem:" .. id .. "::::::::|h[" .. (n or name) .. "]|h|r") }
    end

    -- A guide drop you don't own yet; with every one owned, the first of them.
    local function Pick()
        local guide = GT.ActiveGuide and GT.ActiveGuide()
        local first
        for _, d in ipairs(guide and guide.drops or {}) do
            if (d.itemID or 0) > 0 then
                first = first or d
                if GT.IsGuideItem(d.itemID, d.item) then return d, true end
            end
        end
        return first, false
    end

    local function QualityRGB(q)
        local get = (C_Item and C_Item.GetItemQualityColor) or GetItemQualityColor
        if get then
            local r, g, b = get(q)
            if type(r) == "number" then return r, g, b end
        end
        return 1, 1, 1
    end

    -- Daylight UI's window skins, when they're on.
    local function Daylight()
        local D = _G.DaylightUI
        local ok, m = pcall(function() return D and D:GetModule("Skins") end)
        local s = ok and type(m) == "table" and m.ns or nil
        return type(s) == "table" and type(s.Kit) == "table" and s or nil
    end

    local function Panel(name, w, h, title)
        local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "DefaultPanelFlatTemplate")
        if not ok then
            f = CreateFrame("Frame", nil, UIParent)
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0.08, 0.07, 0.06, 0.95)
        end
        f:SetSize(w, h)
        f:SetFrameStrata("DIALOG")
        local t = f.TitleContainer and f.TitleContainer.TitleText
        if t then t:SetText(title) end
        return f
    end

    -- A list that cuts off what sticks out of it, as the game's do.
    local function List(f, top)
        local clip = CreateFrame("Frame", nil, f)
        clip:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -top)
        clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
        if clip.SetClipsChildren then clip:SetClipsChildren(true) end
        local rows = {}
        f.ScrollBox = { ForEachFrame = function(_, fn) for _, row in ipairs(rows) do fn(row) end end }
        return clip, rows
    end

    local function LootRow(parent, it, y)
        local row = CreateFrame("Frame", nil, parent)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
        row:SetPoint("RIGHT", parent, "RIGHT", -6, 0)
        row:SetHeight(46)
        row.gtLink = it.link
        row.NameFrame = row:CreateTexture(nil, "BACKGROUND")
        row.NameFrame:SetAllPoints()
        row.NameFrame:SetAtlas("looting_itemcard_bg")
        row.BorderFrame = row:CreateTexture(nil, "BORDER")
        row.BorderFrame:SetAllPoints()
        row.BorderFrame:SetAtlas("looting_itemcard_stroke_normal")
        row.QualityStripe = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.QualityStripe:SetAtlas("looting_raritytag_frame")
        row.QualityStripe:SetSize(100, 13)
        row.QualityStripe:SetPoint("TOPRIGHT")
        row.Item = CreateFrame("Button", nil, row)
        row.Item:SetSize(37, 37)
        row.Item:SetPoint("TOPLEFT", 5, -4)
        row.Item.icon = row.Item:CreateTexture(nil, "ARTWORK")
        row.Item.icon:SetAllPoints()
        row.Item.icon:SetTexture(it.icon)
        row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        row.Text:SetSize(140, 30)
        row.Text:SetPoint("TOPLEFT", row.Item, "TOPRIGHT", 8, -8)
        row.Text:SetJustifyH("LEFT")
        row.Text:SetText(it.name)
        row.QualityText = row:CreateFontString(nil, "ARTWORK", "GameFontWhiteTiny2")
        row.QualityText:SetPoint("TOPRIGHT", -4, -2)
        row.QualityText:SetText(_G["ITEM_QUALITY" .. it.quality .. "_DESC"] or "")
        local r, g, b = QualityRGB(it.quality)
        row.Text:SetTextColor(r, g, b)
        row.NameFrame:SetVertexColor(r, g, b)
        return row
    end

    local function Loot(it, other, D)
        local f = Panel("LootTrailTestLoot", 220, 142, "Test: loot")
        local clip, rows = List(f, 26)
        rows[1], rows[2] = LootRow(clip, it, -6), LootRow(clip, other, -54)
        if D then
            pcall(D.Kit.Window, f)
            for _, row in ipairs(rows) do
                pcall(function()
                    D.Kit.Row(row, { [row] = true }, nil, nil, row.Item)
                    D.Kit.Item(row.Item)
                    D.Kit.Font(row.Text, _G.DaylightUI.Style.SIZE.body)
                    D.Kit.Font(row.QualityText, _G.DaylightUI.Style.SIZE.tiny)
                    local L = D.LootLayout
                    row:SetHeight(L.ROW_SLOT - L.ROW_GAP)
                    row.Item:SetSize(L.ICON, L.ICON)
                    row.Item:ClearAllPoints()
                    row.Item:SetPoint("LEFT", row, "LEFT", L.ITEM_X, 0)
                    row.Text:ClearAllPoints()
                    row.Text:SetPoint("LEFT", row.Item, "RIGHT", L.TEXT_GAP, -L.TEXT_DROP)
                end)
            end
        end
        return f
    end

    -- The game's roll popup; its buttons do nothing here.
    local function Popup(parent, it)
        local f = CreateFrame("Frame", nil, parent)
        f:SetSize(277, 67)
        f.Background = f:CreateTexture(nil, "BACKGROUND")
        f.Background:SetTexture(ART)
        f.Background:SetTexCoord(0.28222656, 0.55273438, 0.30859375, 0.57031250)
        f.Background:SetAllPoints()
        f.Border = f:CreateTexture(nil, "BORDER")
        f.Border:SetTexture(ART)
        f.Border:SetTexCoord(0.00097656, 0.28027344, 0.43750000, 0.73437500)
        f.Border:SetSize(286, 76)
        f.Border:SetPoint("CENTER")
        f.Name = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        f.Name:SetSize(125, 30)
        f.Name:SetPoint("TOPLEFT", 60, -15)
        f.Name:SetJustifyH("LEFT")
        f.Name:SetText(it.name)
        local r, g, b = QualityRGB(it.quality)
        f.Name:SetVertexColor(r, g, b)
        f.Border:SetVertexColor(r, g, b)
        f.IconFrame = CreateFrame("Frame", nil, f)
        f.IconFrame:SetSize(34, 34)
        f.IconFrame:SetPoint("TOPLEFT", 10, -11)
        f.IconFrame.Icon = f.IconFrame:CreateTexture(nil, "ARTWORK")
        f.IconFrame.Icon:SetAllPoints()
        f.IconFrame.Icon:SetTexture(it.icon)
        f.Timer = CreateFrame("StatusBar", nil, f)
        f.Timer:SetSize(190, 8)
        f.Timer:SetPoint("BOTTOMLEFT", 3, 2)
        f.Timer:SetStatusBarTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
        f.Timer:SetStatusBarColor(1, 1, 0)
        f.Timer:SetMinMaxValues(0, 100)
        f.Timer:SetValue(70)
        f.LootButtonContainer = CreateFrame("Frame", nil, f)
        f.LootButtonContainer:SetPoint("TOPLEFT", 188, 0)
        f.LootButtonContainer:SetPoint("BOTTOMRIGHT")
        for _, b in ipairs({ { "NeedButton", "need", 14, -7 }, { "PassButton", "pass", 52, -5 }, { "GreedButton", "greed", 14, -34 } }) do
            local btn = CreateFrame("Button", nil, f.LootButtonContainer)
            btn:SetSize(32, 32)
            btn:SetPoint("TOPLEFT", b[3], b[4])
            if btn.SetNormalAtlas then btn:SetNormalAtlas("lootroll-toast-icon-" .. b[2] .. "-up") end
            f.LootButtonContainer[b[1]] = btn
        end
        return f
    end

    -- The controller's roll list, with one roll in it.
    local function PadRoll(it, D)
        local f = Panel("LootTrailTestPad", 300, 120, "Test: controller roll")
        local clip, rows = List(f, 25)
        local row = Popup(clip, it)
        row:SetPoint("TOPLEFT", clip, "TOPLEFT", 7, -7)
        row.rollID = ROLL_ID
        rows[1] = row
        if D and D.PadRolls and D.PadRolls.On and D.PadRolls.On() then
            pcall(D.Kit.Hide, f.NineSlice)
            pcall(D.Kit.Hide, f.Bg)
            pcall(D.PadRolls.Card, row, f, true)
        end
        return f
    end

    -- Daylight UI's own roll card, filled the way its options page fills a sample.
    local function DaylightCard(it, D)
        if not (D and D.RollCard and D.RollStack) then return nil end
        local set = D.RollStack.Settings()
        if set.enabled == false then return nil end
        local card = D.RollCard.New(UIParent)
        card.sample = true
        card:SetFrameStrata("DIALOG")
        D.RollCard.Fill(card, {
            rollID = ROLL_ID, link = it.link, itemID = it.id, name = it.name, icon = it.icon, quality = it.quality,
            bop = true, count = 1, sample = true, can = { need = true, greed = true }, reasons = {},
            start = GetTime(), duration = STAY, players = {}, order = {}, lootListKey = 0,
        }, { settings = set })
        return card
    end

    local function FillTip(t)
        local tip = t.tip
        tip:SetOwner(t.anchor, "ANCHOR_NONE")
        tip:ClearAllPoints()
        tip:SetPoint("TOPLEFT", t.anchor, "TOPLEFT")
        tip:SetHyperlink(t.item.link)
        tip:Show()
    end

    function GT.GlowTestStop()
        local t = test
        if not t then return end
        test, GT.glowItem = nil, nil
        if t.ticker then t.ticker:Cancel() end
        rolls[ROLL_ID] = nil
        if t.tip and (t.tip == GT.testTip or GT.Ask(t.tip, "GetOwner") == t.anchor) then t.tip:Hide() end
        for _, f in ipairs(t.frames) do f:Hide() end
        pcall(GT.MarkRolls)
        pcall(GT.MarkLoot)
    end

    local function Lit(f)
        local m = f and f.gtMark
        return m ~= nil and m:IsShown() and true or false
    end

    local function Report(t)
        if test ~= t then return end
        local tipMark = GT.TooltipMark and GT.TooltipMark(t.tip)
        local lit = {
            { "loot window", Lit(t.lootRow) and not Lit(t.plainRow) },
            { t.card and "Daylight UI roll" or "roll window", Lit(t.card or t.popup) },
            { "controller roll", Lit(t.padRow) },
            { "tooltip", tipMark ~= nil and tipMark:IsShown() and true or false },
        }
        local words = {}
        for i, w in ipairs(lit) do words[i] = w[1] .. (w[2] and " on" or " |cffff5555OFF|r") end
        GT.Say("Glow test: " .. table.concat(words, ", ") .. ".")
        if not GT.Opt("tipGlow") then GT.Say("The tooltip glow is switched off in Config.") end
    end

    local function Open(d, fresh, plain)
        local it, other = Info(d.itemID, d.item), Info(OTHER, "Linen Cloth")
        local D = not plain and Daylight() or nil
        local t = { frames = {}, item = it }
        test = t
        -- Every drop is yours already: this one counts as wanted while the test is up.
        if not fresh then GT.glowItem = it.id end
        local function keep(f, point, x, y)
            f:ClearAllPoints()
            f:SetPoint(point, UIParent, "CENTER", x, y)
            f:Show()
            t.frames[#t.frames + 1] = f
            return f
        end
        t.loot = keep(Loot(it, other, D), "TOPRIGHT", -170, 180)
        local rows = Rows(t.loot)
        t.lootRow, t.plainRow = rows[1], rows[2]
        local ok, card = pcall(DaylightCard, it, D)
        if ok and card then
            t.card = keep(card, "TOP", 0, 180)
        else
            t.popup = Popup(UIParent, it)
            t.popup:SetFrameStrata("DIALOG")
            t.popup.rollID = ROLL_ID
            keep(t.popup, "TOP", 0, 180)
        end
        t.pad = keep(PadRoll(it, D), "TOP", 0, 20)
        t.padRow = Rows(t.pad)[1]
        t.anchor = CreateFrame("Frame", nil, UIParent)
        t.anchor:SetSize(1, 1)
        keep(t.anchor, "TOPLEFT", 180, 180)
        -- The game's own tooltip; for the default look one no other add-on restyles.
        if plain then
            GT.testTip = GT.testTip or CreateFrame("GameTooltip", "LootTrailTestTip", UIParent, "GameTooltipTemplate")
            t.tip = GT.testTip
        else
            t.tip = GameTooltip
        end
        rolls[ROLL_ID] = { link = it.link, name = it.name, itemID = it.id, canNeed = true, at = GetTime() }
        FillTip(t)
        extraAt = -10
        GT.MarkLoot()
        GT.MarkRolls()
        local till = GetTime() + STAY
        t.ticker = C_Timer.NewTicker(0.25, function()
            if test ~= t then return end
            if GetTime() > till then GT.GlowTestStop(); return end
            pcall(GT.MarkLoot)
            pcall(GT.MarkRolls)
            if t.card then pcall(D.RollCard.Tick, t.card, GetTime()) end
            -- Something else used the tooltip and is done with it: put it back.
            if GT.Ask(t.tip, "IsShown") == false then pcall(FillTip, t) end
        end)
        GT.Say("Glow test with " .. it.link .. (fresh and "" or " (you own every drop in your guide, so it counts as wanted for this test)")
            .. ". Look: " .. (D and "Daylight UI" or "the game's own") .. ". Linen Cloth should not glow. Type /ltrail glowtest again to close it.")
        C_Timer.After(1, function() pcall(Report, t) end)
    end

    function GT.GlowTest(mode)
        if test then
            local same = (mode == "default") == (test.plain == true)
            GT.GlowTestStop()
            if same or mode == "" then return end
        end
        if InCombatLockdown and InCombatLockdown() then GT.Say("The glow test doesn't open in combat."); return end
        local d, fresh = Pick()
        if not d then GT.Say("The glow test needs a guide with dungeon drops. Pick your guide first."); return end
        -- The item's name and icon may still be on their way from the server.
        local load = C_Item and C_Item.RequestLoadItemDataByID
        local tries = 0
        local function go()
            if test then return end
            tries = tries + 1
            if tries < 8 and not (Info(d.itemID, d.item).cached and Info(OTHER, "").cached) then
                if tries == 1 and load then pcall(load, d.itemID); pcall(load, OTHER) end
                C_Timer.After(0.25, go)
                return
            end
            if InCombatLockdown and InCombatLockdown() then return end
            local ok, err = pcall(Open, d, fresh, mode == "default")
            if test then test.plain = mode == "default" end
            if not ok then
                GT.GlowTestStop()
                GT.Say("Glow test failed: " .. tostring(err))
            end
        end
        go()
    end

    -- A fight or real loot closes it.
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_REGEN_DISABLED")
    w:RegisterEvent("START_LOOT_ROLL")
    w:RegisterEvent("LOOT_OPENED")
    w:SetScript("OnEvent", function() if test then GT.GlowTestStop() end end)
end
