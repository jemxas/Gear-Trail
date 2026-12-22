-- Loot Trail: the tab in the quest log.
--
-- Daylight UI's quest log (the journal on the world map) gets a Loot Trail tab
-- in the same tab row Spoken Controller makes (Quests / Spoken / Loot Trail).
-- Without Spoken Controller, Loot Trail makes that row itself (Quests / Loot Trail),
-- the same way, so the two never stack two rows. Without Daylight UI, the game's
-- own quest log (beside the world map) gets the game's own tabs under it:
-- Quests / Loot Trail Beta.
--
-- The page:
--   Quests available           quests you can pick up now (or already have)
--   Not available for your level yet
--   Done                       (folded by default)
--   Not for this character     (other faction or class; only shows if any)
-- Every quest row says the item, the quest to pick up next, who gives it and
-- where, and the level it needs. Click it (A on the controller) to track it.
--
-- Controller: LB / RB switch tabs (Daylight UI's own tab buttons), the D-pad
-- moves, A tracks a quest or folds a section. Nothing here is protected, so
-- there's no "blocked" error in a fight; the D-pad is only re-aimed out of one,
-- as Daylight UI asks.

local ADDON, ns = ...
if ns.off then return end
local GT = ns.GT

local TAB_H = 28        -- the same tab row height as Spoken Controller's
local HEAD_H = 24
local ROW_H = 40
local SPOKEN_WAIT = 60  -- tries (seconds) to wait for Spoken Controller's tab row

local f = CreateFrame("Frame")
local J                  -- Daylight UI's journal frame
local page, scroll, child, bar, title, info, importBox, importPanel, msg
local pasteBoxes = {}   -- [1], [2]: the paste box for each spec
local tabBtn, questsTab, spokenTab
local guideBtn, listBtn, gPanel, gScroll, gChild, gText, gBar, gLabel   -- the Guide view
local gPrev, gNext, gView
local header = {}   -- the Window and Paste code buttons, for the controller   -- gView: the Loot Trail window's guide cards (Window.lua), when it's there
local guideMode, guideSec = false, 1
local rows = {}
local active = false
local switching = false
local standalone

local function Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
    return ok
end

local function DUI()
    local D = _G.DaylightUI
    return type(D) == "table" and D or nil
end

local function API()
    local D = DUI()
    local A = D and D.API
    return type(A) == "table" and A.major == 1 and A or nil
end

local function Journal()
    local D = DUI()
    if not (D and type(D.GetModule) == "function") then return nil end
    local ok, mod = pcall(D.GetModule, D, "Quests")
    local ns2 = ok and type(mod) == "table" and mod.ns
    local Jn = type(ns2) == "table" and ns2.Journal
    return type(Jn) == "table" and Jn or nil
end

local function Loaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if type(fn) ~= "function" then return false end
    local ok, yes = pcall(fn, name)
    return ok and yes == true
end

local function Ink(name, fallback)
    local A = API()
    local c = A and type(A.Colors) == "function" and A.Colors()[name]
    if type(c) == "table" then return c[1], c[2], c[3] end
    return fallback[1], fallback[2], fallback[3]
end

local function Text(parent, size)
    local A = API()
    if A and type(A.Text) == "function" then return A.Text(parent, size or "body", "LEFT") end
    local t = parent:CreateFontString(nil, "OVERLAY", size == "small" and "GameFontHighlightSmall" or "GameFontHighlight")
    t:SetJustifyH("LEFT")
    return t
end

local function Button(parent, label, w)
    local A = API()
    local b
    if A and type(A.Button) == "function" then
        b = A.Button(parent, label, 22)
    else
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetText(label)
    end
    b:SetSize(w or 80, 22)
    return b
end

-- Saved data ------------------------------------------------------------------

local guide         -- the parsed code for this character
local function CharDB()
    LootTrailBetaCharDB = type(LootTrailBetaCharDB) == "table" and LootTrailBetaCharDB or {}
    local c = LootTrailBetaCharDB
    c.folded = type(c.folded) == "table" and c.folded or { done = true, other = true }
    return c
end

-- Dungeon drops start folded: older saved data has no entry for them.
local function Folded(key)
    local f = CharDB().folded[key]
    if f == nil and key == "drops" then return true end
    return f == true
end

-- Dual spec: each spec (talent group) has its own guide code in c.specCodes.
-- c.code is always the code in use, so everything else reads it as before.
-- c.slot is the spec whose guide is in use: it follows the game's active spec,
-- and the Spec button in the quest log can switch it by hand.
local function Call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a = pcall(f, ...)
    if ok and type(a) == "number" then return a end
    return nil
end
local function ActiveSpec()
    local n = Call(GetActiveTalentGroup) or Call(GetActiveSpecGroup)
        or Call(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)
    return (n == 2) and 2 or 1
end
local function SpecCount()
    local n = Call(GetNumTalentGroups) or Call(GetNumSpecGroups)
        or Call(C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups)
    return (n and n >= 2) and 2 or 1
end
GT.ActiveSpec, GT.SpecCount = ActiveSpec, SpecCount
local function Slots()
    local c = CharDB()
    if type(c.specCodes) ~= "table" then
        -- First run with dual spec support: the old guide belongs to the spec you're in.
        c.specCodes = {}
        c.slot = ActiveSpec()
        if type(c.code) == "string" and c.code ~= "" then c.specCodes[c.slot] = c.code end
    end
    if c.slot ~= 1 and c.slot ~= 2 then c.slot = ActiveSpec() end
    return c.specCodes, c
end
GT.SpecSlots = Slots

local function LoadGuide()
    local c = CharDB()
    Slots()
    guide = nil
    if type(c.code) == "string" and c.code ~= "" then
        guide = GT.Parse(c.code)
    end
end

-- This character's guide, for Reward.lua.
function GT.ActiveGuide()
    if not guide then LoadGuide() end
    return guide
end

-- Rows ------------------------------------------------------------------------

local function ShowRow(r)
    if not (scroll and r.gtY) then return end
    local tall, at = scroll:GetHeight() or 0, scroll:GetVerticalScroll() or 0
    local range = scroll:GetVerticalScrollRange() or 0
    local want = at
    local h = r:GetHeight() or ROW_H
    if r.gtY < at then want = r.gtY
    elseif r.gtY + h > at + tall then want = r.gtY + h - tall end
    want = math.max(0, math.min(range, want))
    if want ~= at then
        scroll:SetVerticalScroll(want)
        if bar and bar.Update then pcall(bar.Update) end
    end
end

local Fill   -- below
local UpdateSpecButton   -- below (dual spec)
local PasteHeads         -- below (dual spec)

local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, child)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r.state = Text(r, "small")
    r.state:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -5)
    r.state:SetJustifyH("RIGHT")
    r.title = Text(r, "body")
    r.title:SetPoint("TOPLEFT", r, "TOPLEFT", 14, -4)
    r.title:SetPoint("RIGHT", r.state, "LEFT", -8, 0)
    r.title:SetWordWrap(false)
    r.sub = Text(r, "small")
    r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    r.sub:SetWordWrap(false)
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if self.gtRow then GT.RowMenu(self, true) end
            return
        end
        if self.gtHead then
            local c = CharDB()
            c.folded[self.gtHead] = not Folded(self.gtHead)
            Fill()
        elseif self.gtRow then
            GT.Track(self.gtRow)
            Fill()
        end
    end)
    r:SetScript("OnEnter", function(self)
        ShowRow(self)
        local d = self.gtDrop
        if d and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if d.itemID > 0 and GameTooltip.SetItemByID then
                GameTooltip:SetItemByID(d.itemID)
            else
                GameTooltip:AddLine(d.item, 1, 0.82, 0)
            end
            GameTooltip:AddLine("Drops from " .. (d.boss ~= "" and d.boss or "?") .. " in " .. (d.dungeon ~= "" and d.dungeon or "?") .. ".", 0.8, 0.8, 0.8, true)
            GameTooltip:AddLine("When it drops, Loot Trail marks the roll so you know to roll Need.", 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
            return
        end
        local row = self.gtRow
        if not (row and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(row.entry.item ~= "" and row.entry.item or (row.stepName or ""), 1, 0.82, 0)
        GameTooltip:AddLine("Gear quest: " .. (GT.Name(row.id) or row.entry.name), 1, 1, 1, true)
        if row.step and row.step ~= row.id then
            GameTooltip:AddLine("Next to pick up: " .. (row.stepName or ""), 0.8, 0.8, 0.8, true)
        end
        if row.giver and row.giver.name then
            GameTooltip:AddLine("From: " .. row.giver.name .. (row.giver.zone and (", " .. row.giver.zone) or ""), 0.8, 0.8, 0.8, true)
        end
        if row.entry.note ~= "" then GameTooltip:AddLine(row.entry.note, 0.7, 0.7, 0.7, true) end
        if row.outdated then
            GameTooltip:AddLine("Out of date: Questie doesn't know this quest ID. The guide's entry may be wrong, or the quest was changed or removed. Showing the guide's own notes; check the guide and paste a new code once it's fixed.", 1, 0.6, 0.2, true)
        elseif row.unknown then
            GameTooltip:AddLine("QuestieDB isn't loaded: this is from the guide.", 1, 0.6, 0.2, true)
        end
        if row.state ~= "done" and row.state ~= "other" then
            GameTooltip:AddLine((GT.tracked == row.step) and "Click to untrack. Right-click (X on a controller): Untrack or Show on map" or "Right-click (X on a controller): Track or Show on map", 0.6, 0.8, 1, true)
        end
        GameTooltip:AddLine("Quest ID " .. row.id .. (row.step and row.step ~= row.id and (" (next step " .. row.step .. ")") or ""), 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rows[i] = r
    return r
end

-- The row's mini menu: right-click, or X on a controller. Daylight UI's own menu
-- when it's there (the controller can work it), otherwise a small one of ours.
local fallbackMenu
local function SmallMenu(owner, keys, values, onPick, atCursor)
    local m = fallbackMenu
    if not m then
        m = CreateFrame("Frame", "LootTrailBetaRowMenu", UIParent, "BackdropTemplate")
        m:SetFrameStrata("DIALOG")
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        local bg = m:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
        m.buttons = {}
        if UISpecialFrames then table.insert(UISpecialFrames, "LootTrailBetaRowMenu") end
        m:SetScript("OnUpdate", function(self)
            if not self:IsMouseOver(20, -20, -20, 20) and not (self.owner and self.owner.IsMouseOver and self.owner:IsMouseOver()) then
                self.away = (self.away or 0) + 1
                if self.away > 90 then self:Hide() end
            else
                self.away = 0
            end
        end)
        fallbackMenu = m
    end
    m.owner = owner
    m.away = 0
    for i, key in ipairs(keys) do
        local b = m.buttons[i] or Button(m, "", 140)
        m.buttons[i] = b
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", m, "TOPLEFT", 6, -6 - (i - 1) * 26)
        if b.SetText then b:SetText(values[key]) end
        if b.label and b.label.SetText then b.label:SetText(values[key]) end
        b:SetScript("OnClick", function() m:Hide(); onPick(key) end)
        b:Show()
    end
    for i = #keys + 1, #m.buttons do m.buttons[i]:Hide() end
    m:SetSize(152, 12 + #keys * 26)
    m:ClearAllPoints()
    if atCursor and GetCursorPosition then
        local x, y = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale() or 1
        m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc, y / sc)
    else
        m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 20, 2)
    end
    m:Show()
    return m
end

function GT.RowMenu(rowFrame, atCursor)
    local r = rowFrame and rowFrame.gtRow
    if not r or r.state == "done" or r.state == "other" then return false end
    local keys = { "track", "map" }
    local values = { track = (GT.tracked and GT.tracked == r.step) and "Untrack" or "Track", map = "Show on map" }
    local function pick(key)
        if key == "track" then GT.Track(r) else GT.ShowOnMap(r) end
        Fill()
    end
    local A = API()
    if A and type(A.Menu) == "function" then
        local ok = pcall(A.Menu, rowFrame, keys, values, nil, pick, 160, { atCursor = atCursor and true or nil })
        if ok then return true end
    end
    SmallMenu(rowFrame, keys, values, pick, atCursor)
    return true
end

local SECTIONS = {
    { key = "available", label = "Quests available" },
    { key = "later", label = "Not available for your level yet" },
    { key = "done", label = "Done" },
    { key = "other", label = "Not for this character" },
}

local function LevelText(r)
    if r.minLevel then return "Level " .. r.minLevel end
    if r.entry.level and r.entry.level > 0 then return "Gear for " .. r.entry.level end
    return "Level ?"
end

local function PaintQuest(row, r)
    local e = r.entry
    local item = e.item ~= "" and e.item or "Reward"
    row.title:SetText(item .. "  |cff9d9d9d(" .. LevelText(r) .. ")|r")
    local parts = {}
    if r.state == "done" then
        parts[1] = "Done: " .. (r.stepName or "")
    elseif r.state == "other" then
        parts[1] = (r.stepName or "") .. " - " .. (r.reason or "not for you")
    else
        local step = r.stepName or ("Quest " .. (r.step or r.id))
        if r.step and r.step ~= r.id then
            step = "Next: " .. step .. (r.at and r.of and r.of > 1 and (" (" .. r.at .. " of " .. r.of .. ")") or "")
        end
        parts[1] = step
        if r.giver and r.giver.name and not r.inLog then
            parts[2] = r.giver.name .. (r.giver.zone and (", " .. r.giver.zone) or "")
        elseif r.zone and r.zone ~= "" then
            parts[2] = r.zone
        end
    end
    row.sub:SetText(table.concat(parts, "  -  "))
    row.sub:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
    local label, cr, cg, cb
    if r.state == "done" then
        label, cr, cg, cb = "Done", Ink("OFF", { 0.5, 0.5, 0.5 })
    elseif r.state == "other" then
        label, cr, cg, cb = "", Ink("OFF", { 0.5, 0.5, 0.5 })
    elseif r.outdated then
        label, cr, cg, cb = "Out of date", Ink("WARN", { 1, 0.6, 0.2 })
    elseif GT.tracked and GT.tracked == r.step then
        label, cr, cg, cb = "Tracking - Untrack", Ink("GOOD", { 0.4, 0.9, 0.5 })
    elseif r.inLog then
        label, cr, cg, cb = "In log - Track", Ink("GOOD", { 0.4, 0.9, 0.5 })
    elseif r.state == "later" then
        label, cr, cg, cb = "Track", Ink("WARN", { 1, 0.6, 0.2 })
    else
        label, cr, cg, cb = "Track", Ink("GOOD", { 0.4, 0.9, 0.5 })
    end
    row.state:SetText(label)
    row.state:SetTextColor(cr, cg, cb)
    row.title:SetAlpha((r.state == "done" or r.state == "other") and 0.5 or 1)
end

-- The Guide view --------------------------------------------------------------------
-- A full guide code (GT2) carries the whole guide; this shows it a section at a time,
-- in the class guide template's order.

local GUIDE_SECTIONS = {
    { "Overview",      { "summary", "stats", "specs" } },
    { "Leveling tips", { "tips" } },
    { "Gear",          { "stats", "GEAR", "consumables" } },
    { "Combat",        { "talents", "endgame", "rotation", "dungeons" } },
    { "Professions",   { "prof", "profLook" } },
    { "Misc",          { "addons", "notes", "sources" } },
}
GT.GUIDE_SECTIONS = GUIDE_SECTIONS
local GUIDE_LABELS = {
    summary = "Role and playstyle", stats = "Stat priority", specs = "Specializations", tips = "Leveling tips",
    consumables = "Consumables and enchants", talents = "Leveling talents", endgame = "Endgame build",
    rotation = "Rotation: solo", dungeons = "Rotation: dungeons", prof = "Professions",
    profLook = "What to look out for", addons = "Add-ons", notes = "Notes", sources = "Sources",
    GEAR = "Gear by level",
}
local BRACKETS = { { "lvl", "Leveling" }, { "20", "Level 20" }, { "30", "Level 30" }, { "40", "Level 40" }, { "50", "Level 50" }, { "bis", "Pre-raid best in slot" } }

-- The text for one section, with color codes; exported for tests.
function GT.GuideText(g, n)
    local sec = GUIDE_SECTIONS[n]
    if not (g and sec) then return "" end
    if g.format ~= 2 or next(g.text or {}) == nil then
        return "This code only has the guide's quests and dungeon drops.\n\n"
            .. "For the whole guide in game, copy its full guide code from jemxas.github.io/Loot-Trail and paste it here (Paste code)."
    end
    local out = {}
    for _, key in ipairs(sec[2]) do
        local body
        if key == "GEAR" then
            local lines = {}
            for _, b in ipairs(BRACKETS) do
                local head = false
                for _, r in ipairs(g.gear or {}) do
                    if r.bracket == b[1] then
                        if not head then lines[#lines + 1] = "|cffc2b59e" .. b[2] .. "|r"; head = true end
                        local id = r.itemID or 0
                        if id == 0 and GT.ItemIDOf then id = GT.ItemIDOf(nil, r.item) or 0 end
                        local have = id > 0 and GT.HaveItem and GT.HaveItem(id)
                        local where = r.where ~= "" and r.where or r.source
                        if r.boss ~= "" then where = where .. ", " .. r.boss end
                        lines[#lines + 1] = "  " .. r.slot .. ": |cffffd100" .. r.item .. "|r  |cff9d9d9d" .. where .. "|r"
                            .. (have and "  |cff8cd98cHave it|r" or "")
                    end
                end
            end
            body = #lines > 0 and table.concat(lines, "\n") or nil
        else
            local t = g.text[key]
            if t and t ~= "" then body = (string.gsub(t, " // ", "\n")) end
        end
        if body then out[#out + 1] = "|cffffffff" .. GUIDE_LABELS[key] .. "|r\n" .. body end
    end
    if #out == 0 then return "|cff9d9d9dThis guide has nothing in this section.|r" end
    return table.concat(out, "\n\n")
end

-- The same sections as blocks for the Loot Trail window: { title, text, head, rows, items, numbered, link }.
-- Lines split by " · " become table rows; other lines are a short text, or a list.
local GUIDE_HEADS = {
    tips = { "Level", "Task", "What to do" }, specs = { "Spec", "Role", "Best for", "Key talents" },
    consumables = { "Type", "Item", "Effect" }, talents = { "Levels", "Talent", "Tree", "Ranks", "Effect" },
    endgame = { "Talent", "Tree", "Ranks", "Why" },
    prof = { "Profession", "Why it suits the class", "Tip" }, addons = { "Add-on", "What it does" },
}
-- Column widths for the Loot Trail window (the last column takes the rest).
local GUIDE_COLS = { tips = { 56, 220 }, specs = { 100, 90, 240 }, consumables = { 90, 240 }, talents = { 70, 190, 100, 50 },
    endgame = { 170, 100, 50 }, prof = { 120, 380 }, addons = { 150 } }
local NUMBERED = { rotation = true, dungeons = true }
function GT.GuideBlocks(g, n)
    local sec = GUIDE_SECTIONS[n]
    local out = {}
    if not (g and sec) then return out end
    if g.format ~= 2 or next(g.text or {}) == nil then
        out[1] = { title = "Guide not available", text = "This code only has the guide's quests and dungeon drops. For the whole guide in game, copy its full guide code from jemxas.github.io/Loot-Trail and paste it in (Paste code)." }
        return out
    end
    for _, key in ipairs(sec[2]) do
        if key == "GEAR" then
            if #(g.gear or {}) > 0 then
                out[#out + 1] = { title = GUIDE_LABELS.GEAR, text = "The gear for levels 20, 30, 40, 50 and pre-raid best in slot lives in My Loot Trail Path, slot by slot.", link = "path", linkLabel = "Open My Loot Trail Path" }
            end
        else
            local t = g.text[key]
            if t and t ~= "" then
                local b = { title = GUIDE_LABELS[key], rows = {}, items = {}, numbered = NUMBERED[key] }
                local text, after = {}, {}
                for line in string.gmatch(t .. " // ", "(.-) // ") do
                    line = string.gsub(line, "^%s+", ""); line = string.gsub(line, "%s+$", "")
                    if line ~= "" then
                        if string.find(line, " · ", 1, true) and GUIDE_HEADS[key] then
                            local cells = {}
                            for c in string.gmatch(line .. " · ", "(.-) · ") do cells[#cells + 1] = c end
                            b.rows[#b.rows + 1] = cells
                        elseif #b.rows > 0 then
                            after[#after + 1] = line          -- a note under the table
                        else
                            text[#text + 1] = line
                        end
                    end
                end
                if #b.rows > 0 then
                    b.head = GUIDE_HEADS[key]
                    b.cols = GUIDE_COLS[key]
                    b.text = #text > 0 and table.concat(text, "\n") or nil
                    b.after = #after > 0 and table.concat(after, "\n") or nil
                elseif #text > 1 then
                    -- A first line ending in ":" ("Solo leveling:") leads the list.
                    if string.find(text[1], ":$") then b.text = table.remove(text, 1) end
                    for _, l in ipairs(text) do
                        -- Steps already numbered ("1. Keep...") keep their numbers once.
                        local bare, numbered = string.gsub(l, "^%d+[%.%)]%s+", "")
                        if numbered > 0 then b.numbered = true end
                        b.items[#b.items + 1] = (string.gsub(bare, "^[%-%*•]%s*", ""))
                    end
                else
                    b.text = text[1]
                end
                out[#out + 1] = b
            end
        end
    end
    if #out == 0 then out[1] = { title = sec[1], text = "This guide has nothing in this section." } end
    return out
end

local function RenderGuide()
    if not (gPanel and guide) then return end
    guideSec = math.max(1, math.min(#GUIDE_SECTIONS, guideSec))
    -- The same look as the Loot Trail window's Guide page: section pills and cards.
    if GT.GuideView then
        if not gView then
            gView = GT.GuideView(gPanel, function(i)
                guideSec = i
                RenderGuide()
                -- The controller's highlight stays on the tab you picked.
                if GT.AimAt then GT.AimAt(gView.pills[i]) end
            end)
            gPanel:SetScript("OnSizeChanged", function() if gPanel:IsShown() then RenderGuide() end end)
        end
        for _, x in ipairs({ gPrev, gNext, gLabel, gScroll }) do if x then x:Hide() end end
        if gBar and gBar.Hide then gBar:Hide() end
        local ok, err = pcall(gView.Draw, guide, guideSec)
        if not ok and geterrorhandler then geterrorhandler()(err) end
        return
    end
    gLabel:SetText(GUIDE_SECTIONS[guideSec][1] .. "  |cff9d9d9d(" .. guideSec .. " of " .. #GUIDE_SECTIONS .. ")|r")
    local w = gScroll:GetWidth() or 0
    if w > 0 then gChild:SetWidth(w); gText:SetWidth(w - 10) end
    gText:SetText(GT.GuideText(guide, guideSec))
    gChild:SetHeight(math.max(1, (gText:GetStringHeight() or 0) + 16))
    gScroll:SetVerticalScroll(0)
    if gBar and gBar.Update then pcall(gBar.Update) end
end

function GT.GuideStep(d)
    guideSec = ((guideSec - 1 + d) % #GUIDE_SECTIONS) + 1
    RenderGuide()
end

Fill = function()
    if not (page and page:IsShown()) then return end
    UpdateSpecButton()
    local width = scroll:GetWidth() or 0
    if width > 0 then child:SetWidth(width) end
    if guideBtn then
        guideBtn:SetShown(guide ~= nil and not guideMode)
        listBtn:SetShown(guide ~= nil and guideMode)
    end
    if not guide then
        title:SetText("Loot Trail")
        info:SetText("No guide yet: paste a class guide's code.")
        importPanel:Show()
        PasteHeads()
        scroll:Hide()
        if gPanel then gPanel:Hide() end
        return
    end
    if guideMode then
        title:SetText(GT.PeekTag() .. guide.title)
        info:SetText(guide.madeBy ~= "" and ("Made by " .. guide.madeBy .. (guide.updated ~= "" and (" - updated " .. guide.updated) or "")) or "Guide")
        scroll:Hide()
        if not importPanel:IsShown() then gPanel:Show() end
        RenderGuide()
        return
    end
    if gPanel then gPanel:Hide() end
    title:SetText(GT.PeekTag() .. guide.title)
    if not importPanel:IsShown() then scroll:Show() end
    local sorted = GT.Sort(guide)
    local c = CharDB()
    local y, n = 0, 0
    if not GT.QDBReady() then
        info:SetText("QuestieDB isn't loaded: showing the guide's own notes.")
    else
        local old = 0
        for _, r in ipairs(sorted.available) do if r.outdated then old = old + 1 end end
        info:SetText(#sorted.available .. " to pick up  -  " .. #sorted.later .. " later  -  " .. #sorted.done .. " done"
            .. (old > 0 and ("  -  |cffff9933" .. old .. " out of date|r") or ""))
    end
    for _, sec in ipairs(SECTIONS) do
        local list = sorted[sec.key]
        if #list > 0 or sec.key == "available" or sec.key == "later" then
            n = n + 1
            local h = Row(n)
            h.gtHead, h.gtRow, h.gtDrop, h.gtY = sec.key, nil, nil, y
            h:SetHeight(HEAD_H)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
            h:SetPoint("RIGHT", child, "RIGHT", 0, 0)
            local folded = Folded(sec.key)
            h.title:SetText((folded and "+ " or "- ") .. sec.label .. " (" .. #list .. ")")
            h.title:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
            h.title:SetAlpha(1)
            h.sub:SetText("")
            h.state:SetText(folded and "Show" or "Hide")
            h.state:SetTextColor(Ink("OFF", { 0.5, 0.5, 0.5 }))
            h:Show()
            y = y + HEAD_H
            if not folded then
                for _, r in ipairs(list) do
                    n = n + 1
                    local row = Row(n)
                    row.gtHead, row.gtRow, row.gtDrop, row.gtY = nil, r, nil, y
                    row:SetHeight(ROW_H)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                    row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
                    row.title:SetTextColor(1, 1, 1)
                    PaintQuest(row, r)
                    row:Show()
                    y = y + ROW_H
                end
                if #list == 0 then
                    n = n + 1
                    local row = Row(n)
                    row.gtHead, row.gtRow, row.gtDrop, row.gtY = nil, nil, nil, y
                    row:SetHeight(HEAD_H)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                    row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
                    row.title:SetText("|cff9d9d9dNothing here right now.|r")
                    row.title:SetAlpha(1)
                    row.sub:SetText("")
                    row.state:SetText("")
                    row:Show()
                    y = y + HEAD_H
                end
            end
        end
    end
    -- Dungeon drops: marked in Dungeon Journal and on the loot roll when they drop.
    local drops = guide.drops or {}
    local list = {}
    if #drops > 0 then
        for _, d in ipairs(drops) do
            -- Drops this class can't wear or wield are left out.
            if not GT.CanUse or GT.CanUse(d.itemID > 0 and d.itemID or d.item) then
                list[#list + 1] = { d = d, have = GT.HaveItem and GT.HaveItem(d.itemID) or false }
            end
        end
        table.sort(list, function(a, b)
            if a.have ~= b.have then return not a.have end
            if a.d.level ~= b.d.level then return a.d.level < b.d.level end
            return a.d.item < b.d.item
        end)
    end
    if #list > 0 then
        n = n + 1
        local h = Row(n)
        h.gtHead, h.gtRow, h.gtDrop, h.gtY = "drops", nil, nil, y
        h:SetHeight(HEAD_H)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
        h:SetPoint("RIGHT", child, "RIGHT", 0, 0)
        local folded = Folded("drops")
        h.title:SetText((folded and "+ " or "- ") .. "Dungeon drops (" .. #list .. ")")
        h.title:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
        h.title:SetAlpha(1)
        h.sub:SetText("")
        h.state:SetText(folded and "Show" or "Hide")
        h.state:SetTextColor(Ink("OFF", { 0.5, 0.5, 0.5 }))
        h:Show()
        y = y + HEAD_H
        if not folded then
            for _, x in ipairs(list) do
              if GT.Opt("ownedShow") or not x.have then
                local d = x.d
                n = n + 1
                local row = Row(n)
                row.gtHead, row.gtRow, row.gtDrop, row.gtY = nil, nil, d, y
                row:SetHeight(ROW_H)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
                row.title:SetTextColor(1, 1, 1)
                row.title:SetText(d.item .. "  |cff9d9d9d(Dungeon level " .. (d.level > 0 and d.level or "?") .. ")|r")
                row.title:SetAlpha(x.have and 0.5 or 1)
                row.sub:SetText((d.boss ~= "" and (d.boss .. ", ") or "") .. d.dungeon)
                row.sub:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
                if x.have then
                    row.state:SetText("Have it")
                    row.state:SetTextColor(Ink("OFF", { 0.5, 0.5, 0.5 }))
                else
                    row.state:SetText("Roll Need")
                    row.state:SetTextColor(1, 0.82, 0.1)
                end
                row:Show()
                y = y + ROW_H
              end
            end
        end
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(1, y))
    if bar and bar.Update then pcall(bar.Update) end
end

-- Pasting a code ----------------------------------------------------------------

-- "Spec 1: Loaded Paladin - Protection (Alliance)" over each paste box.
PasteHeads = function()
    local codes = GT.SpecSlots()
    local two = GT.SpecCount() > 1 or codes[2] ~= nil
    for n = 1, 2 do
        local pb = pasteBoxes[n]
        if pb then
            local g = codes[n] and GT.Parse(codes[n])
            -- Both boxes always show. Spec 2's is ready for when the character has dual spec.
            local label = "Spec " .. n .. ": "
            -- Spec 2 can be filled before dual spec is unlocked, with a warning.
            local warn = (n == 2 and not two) and "\n|cffffa040! Dual spec isn't unlocked yet: this guide is used once you learn dual spec at your class trainer.|r" or ""
            if g then
                pb.head:SetText(label .. "|cff6fcf7fLoaded|r " .. (g.title or "a guide") .. warn)
            else
                pb.head:SetText(label .. "|cff9d9d9dNothing pasted yet|r" .. warn)
            end
            pb.head:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
            local show = true
            for _, w in ipairs({ pb.head, pb.bg, pb.load, pb.count }) do w:SetShown(show) end
            pb.cancel:SetShown(n == 1)
        end
    end
end

local function ShowImport(show)
    if show then
        importPanel:Show()
        for n = 1, 2 do if pasteBoxes[n] then pasteBoxes[n].box:SetText("") end end
        local two = GT.SpecCount() > 1 or GT.SpecSlots()[2] ~= nil
        msg:SetText("Paste a guide code for each spec (Ctrl+V). " .. (two and "Loot Trail switches guides when you change spec."
            or "Spec 2 is used once you have dual spec."))
        PasteHeads()
        msg:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
        if guide then scroll:Hide() end
        if gPanel then gPanel:Hide() end
    else
        importPanel:Hide()
        for n = 1, 2 do if pasteBoxes[n] then pasteBoxes[n].box:ClearFocus() end end
        if guideMode and gPanel then gPanel:Show() else scroll:Show() end
    end
end

local function TakeCode(slot)
    slot = (slot == 2) and 2 or 1
    local box = (pasteBoxes[slot] and pasteBoxes[slot].box) or importBox
    -- A multi-line box: drop any line breaks a paste or Enter put in.
    local text = string.gsub(box:GetText() or "", "[\r\n]", "")
    local g, err = GT.Parse(text)
    if not g then
        msg:SetText(err)
        msg:SetTextColor(Ink("WARN", { 1, 0.6, 0.2 }))
        return
    end
    local codes, c = Slots()
    codes[slot] = g.code
    -- The guide in use changes only if this is the spec being shown.
    if slot == c.slot then c.code = g.code; guide = g end
    LootTrailBetaDB = type(LootTrailBetaDB) == "table" and LootTrailBetaDB or {}
    LootTrailBetaDB.codes = type(LootTrailBetaDB.codes) == "table" and LootTrailBetaDB.codes or {}
    LootTrailBetaDB.codes[g.title] = g.code
    GT.ClearCache()
    GT.Say("Loaded " .. g.title .. (SpecCount() > 1 and (" for spec " .. slot) or "") .. " (" .. #g.entries .. " quests, " .. #g.drops .. " dungeon drops).")
    if GT.DropsChanged then GT.DropsChanged() end
    box:SetText("")
    PasteHeads()
    -- With dual spec the panel stays open so the other spec can be pasted too.
    local two = SpecCount() > 1 or codes[2] ~= nil
    if not two or (codes[1] and codes[2]) then ShowImport(false) end
    Fill()
    if importPanel:IsShown() and guide then scroll:Hide(); if gPanel then gPanel:Hide() end end
end

-- Switch to the guide for spec n (1 or 2). Called when the game's spec changes,
-- and by the Spec button.
local specBtn
local function UseSlot(n, why)
    local codes, c = Slots()
    n = (n == 2) and 2 or 1
    local before = c.code
    c.slot = n
    c.code = codes[n]
    if c.code ~= before then
        guide = nil
        if c.code then LoadGuide() end
        GT.ClearCache()
        if GT.DropsChanged then GT.DropsChanged() end
        if why == "spec" then
            if guide then GT.Say("Switched to your spec " .. n .. " guide: " .. guide.title .. ".")
            else GT.Say("Spec " .. n .. " has no guide yet. Open the Loot Trail tab and paste a code for it.") end
        end
    end
    if page and page:IsShown() then
        if not guide then ShowImport(true) end
        Fill()
    end
end
GT.UseSpecGuide = UseSlot
-- The eye: peek at the other spec's guide, or back. Without dual spec, or with
-- nothing pasted for the other spec, it only says so.
local function PeekOther()
    local codes, c = Slots()
    local now = ActiveSpec()
    if c.slot ~= now then UseSlot(now); return true end   -- back from a peek
    local other = (now == 1) and 2 or 1
    if SpecCount() < 2 and not codes[other] then
        GT.Say("No dual spec enabled: this character has one specialization.")
        return false
    end
    if not codes[other] then
        GT.Say("No guide for spec " .. other .. " yet. Paste one in its box (Paste code).")
        return false
    end
    UseSlot(other)
    return true
end
GT.PeekOtherSpec = PeekOther
-- "Peeking spec 2: " in front of a guide's name while the other spec's guide shows.
function GT.PeekTag()
    local codes, c = Slots()
    if c.slot ~= ActiveSpec() and codes[c.slot] then return "|cffffd200Peeking spec " .. c.slot .. ":|r " end
    return ""
end

local specWatch = CreateFrame("Frame")
specWatch:RegisterEvent("PLAYER_LOGIN")
for _, ev in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED" }) do
    pcall(specWatch.RegisterEvent, specWatch, ev)
end
specWatch:SetScript("OnEvent", function(_, ev, unit)
    if ev == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then return end
    local _, c = Slots()
    local now = ActiveSpec()
    if ev == "PLAYER_LOGIN" then
        -- Logged in on the other spec: use its guide (only if it has one).
        if now ~= c.slot and Slots()[now] then UseSlot(now) end
        return
    end
    if now ~= c.slot then UseSlot(now, "spec") end
end)

-- The Spec button's label: which spec's guide is shown, and what it is.
local function SpecName(n)
    local code = Slots()[n]
    if not code then return nil end
    local g = GT.Parse(code)
    local t = g and g.title or ""
    -- "Paladin - Protection (Alliance)" -> "Protection"
    return string.match(t, "%-%s*(.-)%s*%(") or (t ~= "" and t or nil)
end
UpdateSpecButton = function()
    if not specBtn then return end
    specBtn:Show()
    local _, c = Slots()
    -- Lit gold while peeking at the other spec's guide.
    specBtn:SetPeeking(c.slot ~= ActiveSpec())
end

-- The page (inside the journal, or in its own window) ---------------------------

local function BuildPage(parent)
    page = CreateFrame("Frame", nil, parent)
    page:Hide()
    title = Text(page, "body")
    -- The buttons get the top row; the guide's name and counts sit under them at full width.
    title:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -46)
    title:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    title:SetWordWrap(false)
    info = Text(page, "small")
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    info:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
    local imp = Button(page, "Paste code", 88)
    imp:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -10)
    imp:SetScript("OnClick", function() ShowImport(not importPanel:IsShown()) end)
    -- Guide / Gear list: switches between the guide text and the gear list.
    guideBtn = Button(page, "Guide", 76)
    guideBtn:SetPoint("RIGHT", imp, "LEFT", -6, 0)
    guideBtn:SetScript("OnClick", function() guideMode = true; ShowImport(false); Fill() end)
    listBtn = Button(page, "Gear list", 76)
    listBtn:SetPoint("RIGHT", imp, "LEFT", -6, 0)
    listBtn:SetScript("OnClick", function() guideMode = false; ShowImport(false); Fill() end)
    guideBtn:Hide(); listBtn:Hide()
    -- Opens the full Loot Trail window (your path, friends, group plans, Config).
    local win = Button(page, "Window", 80)
    win:SetPoint("RIGHT", imp, "LEFT", -88, 0)
    win:SetScript("OnClick", function() GT.OpenWindowFromLog() end)
    header.win, header.imp = win, imp
    -- Dual spec: the eye peeks at the other spec's guide (and back).
    specBtn = GT.EyeButton(page)
    specBtn:SetPoint("RIGHT", win, "LEFT", -8, 0)
    specBtn:SetScript("OnClick", function() PeekOther() end)
    specBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local _, c0 = Slots()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText(c0.slot == ActiveSpec() and "Peek other specialization" or "Back to your specialization")
        local _, c = Slots()
        if SpecCount() < 2 and not Slots()[2] then
            GameTooltip:AddLine("No dual spec enabled.", 0.75, 0.68, 0.55)
            GameTooltip:Show()
            return
        end
        for n = 1, 2 do
            local nm = SpecName(n) or "no information yet"
            local tag = (n == ActiveSpec()) and " (active spec)" or ""
            local r, g, b = 0.75, 0.68, 0.55
            if n == c.slot then r, g, b = 1, 0.82, 0.3 end
            GameTooltip:AddLine("Spec " .. n .. tag .. ": " .. nm, r, g, b)
        end
        if c.slot == ActiveSpec() then
            GameTooltip:AddLine("Left-click: peek at your other spec's guide.", 1, 1, 1)
        else
            GameTooltip:AddLine("Left-click: back to your active spec's guide.", 1, 1, 1)
        end
        GameTooltip:AddLine("Loot Trail switches guides by itself when you change spec. A peek ends when you close the quest log.", 0.75, 0.68, 0.55, true)
        GameTooltip:Show()
    end)
    specBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    specBtn:Hide()
    -- A peek ends when the page closes: back to the active spec's guide.
    page:HookScript("OnHide", function()
        local codes, c = Slots()
        local now = ActiveSpec()
        if c.slot ~= now and codes[now] then UseSlot(now) end
    end)
    GT.ButtonTip(win, "Loot Trail window", { "Left-click: open the Loot Trail window." }, { "Your path, friends, group plans and settings. Closes the map." })
    GT.ButtonTip(imp, "Paste code", { "Left-click: paste a guide code for this character." }, { "Replaces this character's guide (with dual spec, the guide for the spec shown). Your settings stay." })
    GT.ButtonTip(guideBtn, "Guide", { "Left-click: show the guide's text." }, { "Overview, leveling tips, gear and more, in sections." })
    GT.ButtonTip(listBtn, "Gear list", { "Left-click: show the list of guide gear." }, { "Every guide item by level, with what you already have." })

    gPanel = CreateFrame("Frame", nil, page)
    gPanel:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -92)
    gPanel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 8)
    gPanel:Hide()
    local prev = Button(gPanel, "<", 28)
    gPrev = prev
    prev:SetPoint("TOPLEFT", gPanel, "TOPLEFT", 8, -2)
    prev:SetScript("OnClick", function() GT.GuideStep(-1) end)
    local nxt = Button(gPanel, ">", 28)
    gNext = nxt
    nxt:SetPoint("TOPRIGHT", gPanel, "TOPRIGHT", -4, -2)
    nxt:SetScript("OnClick", function() GT.GuideStep(1) end)
    gLabel = Text(gPanel, "body")
    gLabel:SetPoint("LEFT", prev, "RIGHT", 10, 0)
    gLabel:SetPoint("RIGHT", nxt, "LEFT", -10, 0)
    gLabel:SetJustifyH("CENTER")
    gScroll = CreateFrame("ScrollFrame", nil, gPanel)
    gScroll:SetPoint("TOPLEFT", gPanel, "TOPLEFT", 8, -32)
    gScroll:SetPoint("BOTTOMRIGHT", gPanel, "BOTTOMRIGHT", 0, 0)
    gChild = CreateFrame("Frame", nil, gScroll)
    gChild:SetSize(200, 1)
    gScroll:SetScrollChild(gChild)
    gText = Text(gChild, "body")
    gText:SetPoint("TOPLEFT", gChild, "TOPLEFT", 2, -4)
    gText:SetWordWrap(true)
    if gText.SetSpacing then gText:SetSpacing(2) end
    local GA = API()
    if GA and type(GA.Scroll) == "function" then
        gBar = GA.Scroll(gScroll, { x = 2, step = ROW_H * 2 })
    else
        gScroll:EnableMouseWheel(true)
        gScroll:SetScript("OnMouseWheel", function(self, d)
            local range = self:GetVerticalScrollRange() or 0
            self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - d * ROW_H * 2)))
        end)
    end
    gScroll:SetScript("OnSizeChanged", function() if gPanel:IsShown() then RenderGuide() end end)

    scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -92)
    scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 8)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(200, 1)
    scroll:SetScrollChild(child)
    local A = API()
    if A and type(A.Scroll) == "function" then
        bar = A.Scroll(scroll, { x = 2, step = ROW_H * 2 })
    else
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, d)
            local range = self:GetVerticalScrollRange() or 0
            self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - d * ROW_H * 2)))
        end)
    end

    importPanel = CreateFrame("Frame", nil, page)
    importPanel:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -96)
    importPanel:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -96)
    importPanel:SetHeight(310)
    importPanel:SetFrameLevel(page:GetFrameLevel() + 5)
    importPanel:Hide()
    msg = Text(importPanel, "small")
    msg:SetPoint("TOPLEFT", importPanel, "TOPLEFT", 2, 0)
    msg:SetPoint("RIGHT", importPanel, "RIGHT", 0, 0)
    msg:SetWordWrap(true)
    -- One paste box per spec. Spec 2's box only shows once the character has dual spec.
    local function MakeBox(slot, anchor, gap)
        local head = Text(importPanel, "small")
        head:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, gap)
        head:SetPoint("RIGHT", importPanel, "RIGHT", 0, 0)
        head:SetWordWrap(true)
        head:SetJustifyH("LEFT")
        local boxBg = CreateFrame("Frame", nil, importPanel)
        boxBg:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
        boxBg:SetPoint("RIGHT", importPanel, "RIGHT", 0, 0)
        -- Three lines high with a scroll bar: a code is thousands of letters long,
        -- so the box shows a few lines of it and scrolls for the rest, instead of
        -- spilling the whole code down the page.
        local LINE_H, LINES = 14, 3
        boxBg:SetHeight(LINES * LINE_H + 10)
        if boxBg.SetClipsChildren then boxBg:SetClipsChildren(true) end
        local bg = boxBg:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.5)
        local A = API()
        local useDaylight = A and type(A.Scroll) == "function"
        local codeScroll = CreateFrame("ScrollFrame", "LootTrailBetaCodeScroll" .. (slot == 1 and "" or slot), boxBg,
            (not useDaylight) and "UIPanelScrollFrameTemplate" or nil)
        codeScroll:SetPoint("TOPLEFT", boxBg, "TOPLEFT", 6, -5)
        codeScroll:SetPoint("BOTTOMRIGHT", boxBg, "BOTTOMRIGHT", -26, 5)
        local importBox = CreateFrame("EditBox", nil, codeScroll)
        importBox:SetMultiLine(true)
        importBox:SetMaxLetters(0)
        importBox:SetAutoFocus(false)
        importBox:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
        importBox:SetWidth(300)
        importBox:SetHeight(LINES * LINE_H)
        codeScroll:SetScrollChild(importBox)
        local codeBar
        if useDaylight then
            codeBar = A.Scroll(codeScroll, { x = 2, step = LINE_H * 2 })
        elseif not codeScroll.ScrollBar then
            codeScroll:EnableMouseWheel(true)
            codeScroll:SetScript("OnMouseWheel", function(self, d)
                local range = self:GetVerticalScrollRange() or 0
                self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - d * LINE_H * 2)))
            end)
        end
        -- The box is as wide as the scroll area; it grows down as the code wraps.
        codeScroll:SetScript("OnSizeChanged", function(self, w)
            if w and w > 0 then importBox:SetWidth(w) end
        end)
        -- Keep the cursor in view while typing or moving with the arrow keys.
        importBox:SetScript("OnCursorChanged", function(self, _, y, _, h)
            y = -(y or 0)
            local top = codeScroll:GetVerticalScroll() or 0
            local view = codeScroll:GetHeight() or (LINES * LINE_H)
            if y < top then codeScroll:SetVerticalScroll(y)
            elseif y + (h or LINE_H) > top + view then codeScroll:SetVerticalScroll(y + (h or LINE_H) - view) end
        end)
        importBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        -- Enter loads the code (any line break it typed is ignored by TakeCode).
        importBox:SetScript("OnEnterPressed", function() TakeCode(slot) end)
        if slot == 1 then GT.codeScroll = codeScroll end
        local count = Text(importPanel, "small")
        count:SetPoint("TOPRIGHT", boxBg, "BOTTOMRIGHT", 0, -12)
        count:SetJustifyH("RIGHT")
        count:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
        importBox:SetScript("OnTextChanged", function(self)
            local n = string.len(self:GetText() or "")
            count:SetText(n > 0 and (n .. " characters pasted") or "")
            -- After a paste, show the start of the code (GT1^ and the guide's name)
            -- rather than its last letters. Typing a letter or two doesn't move it.
            if n - (self.gtLen or 0) > 20 then
                if self.SetCursorPosition then self:SetCursorPosition(0) end
                if codeScroll.SetVerticalScroll then codeScroll:SetVerticalScroll(0) end
            end
            self.gtLen = n
            if codeBar and codeBar.Update then pcall(codeBar.Update) end
        end)
        boxBg:EnableMouse(true)
        boxBg:SetScript("OnMouseDown", function() importBox:SetFocus() end)
        local load = Button(importPanel, "Load", 80)
        load:SetPoint("TOPLEFT", boxBg, "BOTTOMLEFT", 0, -8)
        load:SetScript("OnClick", function() TakeCode(slot) end)
        local cancel = Button(importPanel, "Cancel", 80)
        cancel:SetPoint("LEFT", load, "RIGHT", 8, 0)
        cancel:SetScript("OnClick", function() if guide then ShowImport(false) else importBox:SetText("") end end)
        return { box = importBox, head = head, bg = boxBg, load = load, cancel = cancel, count = count }
    end
    -- WoW can't open a browser: this shows the website's address ready to copy.
    local site = Button(importPanel, "Website", 80)
    site:SetPoint("TOPRIGHT", importPanel, "TOPRIGHT", 0, 2)
    site:SetScript("OnClick", function() GT.ShowLink(GT.WEBSITE, "Loot Trail website: guide codes") end)
    GT.ButtonTip(site, "Website", { "Left-click: show the Loot Trail website's address to copy." }, { "Find a guide there, copy its code, and paste it here." })
    msg:SetPoint("RIGHT", site, "LEFT", -8, 0)
    pasteBoxes[1] = MakeBox(1, msg, -8)
    pasteBoxes[2] = MakeBox(2, pasteBoxes[1].load, -14)
    importBox = pasteBoxes[1].box
    return page
end

-- Controller aim -----------------------------------------------------------------
-- The controller cursor in the quest log belongs to the game (SmartNavigation).
-- When Loot Trail moved it, the game later blocked its own interact aim
-- (SetPreferredGamepadInteractTarget) and blamed Loot Trail, over and over.
-- So Loot Trail only reads where the cursor is and never moves it.
local NAV_WRITE = false

local function Aim(button)
    local nav = _G.SmartNavigation
    if not NAV_WRITE or InCombatLockdown() or type(nav) ~= "table" then return end
    C_Timer.After(0, function()
        if InCombatLockdown() then return end
        local frame = nav.GetActiveFrame and nav:GetActiveFrame()
        if not frame then return end
        if nav.RefreshButtonGroups then pcall(nav.RefreshButtonGroups, nav, frame) end
        if button and button:IsVisible() and nav.SetTargetButtonForFrame then
            pcall(nav.SetTargetButtonForFrame, nav, frame, button)
        else
            local cur = nav.GetCurrentButton and nav:GetCurrentButton()
            if cur and not cur:IsVisible() and nav.SelectTopLeftButton then pcall(nav.SelectTopLeftButton, nav) end
        end
    end)
end

GT.AimAt = function(b) Aim(b) end
GT.AimTab = function() Aim(rows[2] and rows[2]:IsShown() and rows[2] or rows[1]) end

-- Switching tabs ---------------------------------------------------------------------

local function Pick(b, on)
    if not b then return end
    if b.Pick then b.Pick(on) elseif b.text then b.text:SetAlpha(on and 1 or 0.6) end
end

local ownQuestsTab   -- only when Loot Trail made the row itself

-- Daylight UI's own page comes back (the list, or the quest it had open).
local function RestoreJournal()
    if not J then return end
    local Jn = Journal()
    local onQuest = Jn and Jn.S and Jn.S.page == "quest"
    if onQuest and J.quest then J.quest:Show() elseif J.list then J.list:Show() end
    if Jn and type(Jn.Refresh) == "function" then pcall(Jn.Refresh, false) end
end

local function Leave(restore)
    if not active then return end
    active = false
    page:Hide()
    Pick(tabBtn, false)
    if restore then RestoreJournal() end
end

local function Enter()
    if not J then return end
    GT.AddPadKey()
    if not active then
        -- Spoken's page goes away first: its Quests tab puts it back to the log.
        if questsTab and questsTab.Click then
            switching = true
            Safe(questsTab.Click, questsTab)
            switching = false
        end
    end
    active = true
    if J.list then J.list:Hide() end
    if J.quest then J.quest:Hide() end
    Pick(questsTab, false)
    Pick(spokenTab, false)
    Pick(ownQuestsTab, false)
    Pick(tabBtn, true)
    page:Show()
    scroll:SetVerticalScroll(0)
    LoadGuide()
    Fill()
    if not guide then ShowImport(true) else ShowImport(false) end
    Aim(rows[2] and rows[2]:IsShown() and rows[2] or rows[1])
end

local function MakeTab(parent, label)
    local A = API()
    local b
    if A and type(A.Tab) == "function" then
        b = A.Tab(parent, label, {})
        if b.FitWidth then b.FitWidth(14, 64) end
        b:SetHeight(TAB_H - 4)
    else
        b = CreateFrame("Button", nil, parent)
        b:SetSize(90, TAB_H - 4)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.text:SetPoint("CENTER")
        b.text:SetText(label)
    end
    return b
end

local function LabelOf(b)
    if type(b) ~= "table" then return nil end
    if b.GetText then
        local ok, t = pcall(b.GetText, b)
        if ok and type(t) == "string" and t ~= "" then return t end
    end
    if b.text and b.text.GetText then return b.text:GetText() end
    for _, reg in ipairs({ b:GetRegions() }) do
        if reg.GetObjectType and reg:GetObjectType() == "FontString" then
            local t = reg:GetText()
            if t and t ~= "" then return t end
        end
    end
end

-- Spoken Controller's tab row: the frame on the journal holding its Quests and
-- Spoken tabs.
local function FindSpokenRow()
    for _, kid in ipairs({ J:GetChildren() }) do
        local q, s
        for _, b in ipairs({ kid:GetChildren() }) do
            if b.GetObjectType and b:GetObjectType() == "Button" then
                local t = LabelOf(b)
                if t == "Quests" then q = b elseif t == "Spoken" then s = b end
            end
        end
        if q and s then return kid, q, s end
    end
end

-- Opening the Loot Trail window from the quest log closes the map first, so the
-- window gets the controller (the quest log would otherwise keep it).
function GT.OpenWindowFromLog(key)
    if not GT.ToggleWindow then return end
    local map = _G.WorldMapFrame
    if map and map:IsShown() and not InCombatLockdown() then
        if HideUIPanel then pcall(HideUIPanel, map) else map:Hide() end
        C_Timer.After(0.05, function() GT.ToggleWindow(key, true) end)
    else
        GT.ToggleWindow(key, true)
    end
end

-- Y on the Loot Trail page opens the Loot Trail window (listed in Daylight UI's
-- button bar under the quest log).
local windowKey = { key = "Y", follow = true, gearTrail = "window", label = "Loot Trail window",
    when = function() return active and true or false end,
    run = function() GT.OpenWindowFromLog() end }

-- X on a Loot Trail row opens its menu; anywhere else X stays Daylight UI's.
local padKey = { key = "X", follow = true, gearTrail = true, label = "Options",
    when = function(at)
        return type(at) == "table" and type(at.gtRow) == "table" and at.gtRow.state ~= "done" and at.gtRow.state ~= "other"
    end,
    run = function(at) GT.RowMenu(at, false) end }
function GT.AddPadKey()
    if not J then return end
    if type(J.padKeys) ~= "table" then J.padKeys = {} end
    local has, hasWin = false, false
    for _, e in ipairs(J.padKeys) do
        if e == padKey then has = true end
        if e == windowKey then hasWin = true end
    end
    if not has then table.insert(J.padKeys, 1, padKey) end
    if not hasWin then table.insert(J.padKeys, 1, windowKey) end
end

local function HookJournal()
    J:HookScript("OnShow", function() Leave(false) end)
    local Jn = Journal()
    if Jn then
        if type(Jn.ShowQuest) == "function" then
            hooksecurefunc(Jn, "ShowQuest", function() if active then Leave(true) end end)
        end
        if type(Jn.ShowList) == "function" then
            hooksecurefunc(Jn, "ShowList", function()
                if active and J.list then J.list:Hide() end
            end)
        end
    end
    GT.AddPadKey()
    local before = J.padSelect
    J.padSelect = function(stop)
        if type(stop) == "table" and (stop.gtRow or stop.gtHead or stop.gtDrop) then
            if stop.gtHead then return Folded(stop.gtHead) and "Show" or "Hide" end
            if stop.gtDrop then return false end
            local r = stop.gtRow
            if r.state == "done" or r.state == "other" then return false end
            return (GT.tracked and GT.tracked == r.step) and "Untrack" or "Track"
        end
        if type(before) == "function" then return before(stop) end
    end
end

-- Next to Spoken's tabs.
local function JoinSpoken(row, q, s)
    questsTab, spokenTab = q, s
    tabBtn = MakeTab(row, "Loot Trail Beta")
    tabBtn:SetPoint("LEFT", s, "RIGHT", 14, 0)
    tabBtn:SetScript("OnClick", function() if not active then Enter() end end)
    Pick(tabBtn, false)
    q:HookScript("OnClick", function()
        if switching then return end
        if active then Leave(true) end
        Pick(q, true)
    end)
    s:HookScript("OnClick", function() if active then Leave(false) end end)
    -- LB / RB: Spoken's two tabs, then Loot Trail.
    local spokenPad = J.padTabs
    J.padTabs = function()
        local list, at = {}, 1
        if type(spokenPad) == "function" then
            local ok, l, i = pcall(spokenPad)
            if ok and type(l) == "table" then list, at = l, i or 1 end
        end
        local out = {}
        for i, entry in ipairs(list) do
            local click = entry.Click
            out[i] = { Click = function()
                if active then Leave(i == 1) end
                if click then click() end
                if i == 1 then Pick(q, true) end
            end }
        end
        out[#out + 1] = { Click = function() Enter() end }
        return out, active and #out or at
    end
    J.padTabsLabel = "Quests / Spoken / Loot Trail"
end

-- Without Spoken Controller: the same row, made here.
local function OwnRow()
    local row = CreateFrame("Frame", nil, J)
    row:SetPoint("TOPLEFT", J, "TOPLEFT", 0, 0)
    row:SetPoint("TOPRIGHT", J, "TOPRIGHT", 0, 0)
    row:SetHeight(TAB_H)
    row:SetFrameLevel(J:GetFrameLevel() + 30)
    ownQuestsTab = MakeTab(row, "Quests")
    ownQuestsTab:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 2)
    ownQuestsTab:SetScript("OnClick", function() if active then Leave(true) end Pick(ownQuestsTab, true) end)
    tabBtn = MakeTab(row, "Loot Trail Beta")
    tabBtn:SetPoint("LEFT", ownQuestsTab, "RIGHT", 14, 0)
    tabBtn:SetScript("OnClick", function() if not active then Enter() end end)
    Pick(ownQuestsTab, true)
    Pick(tabBtn, false)
    local rule = row:CreateTexture(nil, "BORDER")
    rule:SetColorTexture(1, 1, 1, 0.08)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    for _, p in ipairs({ J.list, J.quest }) do
        if type(p) == "table" and p.ClearAllPoints then
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", J, "TOPLEFT", 0, -TAB_H)
            p:SetPoint("BOTTOMRIGHT", J, "BOTTOMRIGHT", 0, 0)
        end
    end
    J.padTabs = function()
        return { { Click = function() Leave(true); Pick(ownQuestsTab, true) end }, { Click = Enter } },
            active and 2 or 1
    end
    J.padTabsLabel = "Quests / Loot Trail"
end

local tries = 0
local journalSeen   -- when the journal was first there (Spoken Controller builds its row soon after)
local function Build()
    if J and J.gtrBuilt then return true end
    J = _G.DaylightUIQuestJournal
    if type(J) ~= "table" then return false end
    journalSeen = journalSeen or GetTime()
    -- With Spoken Controller on, its row is joined, never doubled: wait for it,
    -- and only make a row here if it never comes (Spoken itself off or too old).
    if Loaded("SpokenController") and not J.spcBuilt and GetTime() - journalSeen < SPOKEN_WAIT then
        return false
    end
    J.gtrBuilt = true
    BuildPage(J)
    page:SetPoint("TOPLEFT", J, "TOPLEFT", 0, -TAB_H)
    page:SetPoint("BOTTOMRIGHT", J, "BOTTOMRIGHT", 0, 0)
    page:SetFrameLevel(J:GetFrameLevel() + 25)
    local row, q, s
    if J.spcBuilt then row, q, s = FindSpokenRow() end
    if row then JoinSpoken(row, q, s) else OwnRow() end
    HookJournal()
    J:HookScript("OnHide", function() if active then Leave(false) end end)
    return true
end

-- Without Daylight UI: the page in a window of its own --------------------------

local function Standalone()
    if standalone then return standalone end
    standalone = CreateFrame("Frame", "LootTrailBetaFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    standalone:SetSize(420, 520)
    standalone:SetPoint("CENTER")
    standalone:SetFrameStrata("HIGH")
    standalone:SetMovable(true)
    standalone:EnableMouse(true)
    standalone:RegisterForDrag("LeftButton")
    standalone:SetScript("OnDragStart", standalone.StartMoving)
    standalone:SetScript("OnDragStop", standalone.StopMovingOrSizing)
    local bg = standalone:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.07, 0.92)
    local close = CreateFrame("Button", nil, standalone, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", standalone, "TOPRIGHT", 2, 2)
    tinsert(UISpecialFrames, "LootTrailBetaFrame")
    BuildPage(standalone)
    page:SetPoint("TOPLEFT", standalone, "TOPLEFT", 0, -20)
    page:SetPoint("BOTTOMRIGHT", standalone, "BOTTOMRIGHT", 0, 0)
    standalone:SetScript("OnShow", function()
        page:Show()
        LoadGuide()
        Fill()
        if not guide then ShowImport(true) end
    end)
    standalone:Hide()
    return standalone
end

-- Without Daylight UI: tabs under the game's own quest log ---------------------------
-- The page covers the quest list while its tab is picked. Only frames of Gear
-- Trail's own are made; nothing of the game's is changed or called but SetPoint.

local blizz, blizzTabs, blizzActive = nil, {}, false

local function BlizzPick(on)
    blizzActive = on
    for i, t in ipairs(blizzTabs) do
        local picked = (i == 2) == on
        if PanelTemplates_SelectTab and PanelTemplates_DeselectTab and t.gtTemplate then
            pcall(picked and PanelTemplates_SelectTab or PanelTemplates_DeselectTab, t)
        elseif t.LockHighlight then
            if picked then t:LockHighlight() else t:UnlockHighlight() end
        end
    end
end

-- The quest list under the page, hidden while the Loot Trail tab is picked so
-- the picked tab is the only one the mouse and controller can reach.
local blizzList
-- Just the quests and the list's scroll bar: the list's own border and
-- background stay, so the Loot Trail page sits in the same frame.
local function ListOf(Q)
    local sf = _G.QuestScrollFrame
    if type(sf) == "table" then
        local parts = {}
        local contents = sf.Contents or (sf.GetScrollChild and sf:GetScrollChild())
        if type(contents) == "table" and contents.Hide then parts[#parts + 1] = contents end
        local bar = sf.ScrollBar or sf.scrollBar
        if type(bar) == "table" and bar.Hide then parts[#parts + 1] = bar end
        if #parts > 0 then return parts end
    end
    local f = Q.QuestsFrame or sf
    return (type(f) == "table" and f.Hide) and { f } or nil
end

local function BlizzLeave()
    if not blizz then return end
    page:Hide()
    BlizzPick(false)
    if blizzList and not InCombatLockdown() then for _, f in ipairs(blizzList) do f:Show() end end
    blizzList = nil
end

-- A quest's own details page (opened from the list) sits where the list was: close
-- it first, or it shows through under the Loot Trail page.
local function CloseQuestDetails()
    local d = blizz and blizz.DetailsFrame
    if not (type(d) == "table" and d.IsShown and d:IsShown()) then return end
    if type(_G.QuestMapFrame_ReturnFromQuestDetails) == "function" then
        pcall(_G.QuestMapFrame_ReturnFromQuestDetails)
    end
    if d:IsShown() and not InCombatLockdown() then d:Hide() end
end

local function BlizzEnter()
    if not blizz then return end
    CloseQuestDetails()
    BlizzPick(true)
    if GT.PlacePage and _G.QuestScrollFrame then GT.PlacePage() end
    local list = ListOf(blizz)
    if list and not InCombatLockdown() then
        blizzList = {}
        for _, f in ipairs(list) do if f:IsShown() then f:Hide(); blizzList[#blizzList + 1] = f end end
    end
    page:Show()
    scroll:SetVerticalScroll(0)
    LoadGuide()
    Fill()
    if not guide then ShowImport(true) else ShowImport(false) end
    -- The controller's highlight moves onto the Loot Trail page.
    if GT.AimTab then GT.AimTab() end
end

local function BlizzTab(parent, label, i)
    -- Tabs on top of the quest log, facing up (the game's top tab style).
    local ok, t = pcall(CreateFrame, "Button", "LootTrailBetaQuestLogTab" .. i, parent, "PanelTopTabButtonTemplate")
    if not (ok and t) then ok, t = pcall(CreateFrame, "Button", "LootTrailBetaQuestLogTab" .. i, parent, "PanelTabButtonTemplate") end
    if ok and t then
        t.gtTemplate = true
        t:SetText(label)
        if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, t, 24) end
    else
        t = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        t:SetSize(110, 24)
        t:SetText(label)
    end
    return t
end

-- The game's quest log look, for the page under it: its background, its zone
-- header bars and gold quest names. Copied from the quest log's own textures
-- when they can be found, so it matches whatever the game (or a UI add-on)
-- shows there.
local function CopyTex(dst, src)
    if type(src) ~= "table" or not src.GetTexture then return false end
    local atlas = src.GetAtlas and src:GetAtlas()
    if atlas and dst.SetAtlas then dst:SetAtlas(atlas); return true end
    local tex = src:GetTexture()
    if not tex then return false end
    dst:SetTexture(tex)
    if src.GetTexCoord and dst.SetTexCoord then pcall(dst.SetTexCoord, dst, src:GetTexCoord()) end
    if src.GetVertexColor then pcall(dst.SetVertexColor, dst, src:GetVertexColor()) end
    return true
end

-- The biggest background texture of a frame (the quest log's backdrop).
local function BigTexture(frame)
    if type(frame) ~= "table" or not frame.GetRegions then return nil end
    local best, area = nil, 0
    for _, r in ipairs({ frame:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and r:IsShown() and (r:GetTexture() or (r.GetAtlas and r:GetAtlas())) then
            local w, h = r:GetSize()
            local a = (type(w) == "number" and type(h) == "number") and w * h or 0
            if a > area then best, area = r, a end
        end
    end
    return best
end

-- One of the quest log's zone headers, to copy (any header button it shows).
local function GameHeader()
    local sf = _G.QuestScrollFrame
    local contents = type(sf) == "table" and (sf.Contents or (sf.GetScrollChild and sf:GetScrollChild()))
    if type(contents) ~= "table" or not contents.GetChildren then return nil end
    for _, kid in ipairs({ contents:GetChildren() }) do
        if kid:IsShown() and (kid.ButtonText or kid.CollapseButton) then return kid end
    end
end

-- One of the quest log's quest names, to copy its font (same size as the game's).
local function GameTitle()
    local sf = _G.QuestScrollFrame
    local contents = type(sf) == "table" and (sf.Contents or (sf.GetScrollChild and sf:GetScrollChild()))
    if type(contents) ~= "table" or not contents.GetChildren then return nil end
    for _, kid in ipairs({ contents:GetChildren() }) do
        if kid.questID and type(kid.Text) == "table" and kid.Text.GetFontObject then return kid.Text end
    end
end

local blizzLook = false
local titleFont
local headLook   -- what was copied from a game header: { tex = texture region, font, color }

local function StyleRows()
    if not blizzLook then return end
    if not headLook then
        local h = GameHeader()
        if h then
            local tex = h.Background or h.GetNormalTexture and h:GetNormalTexture() or BigTexture(h)
            local fs = h.ButtonText or (h.GetFontString and h:GetFontString())
            headLook = { tex = tex, font = fs and fs.GetFontObject and fs:GetFontObject(), color = fs and { fs:GetTextColor() } }
        end
    end
    for _, r in ipairs(rows) do
        if r:IsShown() then
            if r.gtHead then
                if not r.headBg then
                    r.headBg = r:CreateTexture(nil, "BACKGROUND")
                    r.headBg:SetPoint("TOPLEFT", r, "TOPLEFT", 2, -2)
                    r.headBg:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 2)
                end
                if not (headLook and CopyTex(r.headBg, headLook.tex)) then
                    -- A plain bar like the game's when there's nothing to copy.
                    r.headBg:SetColorTexture(0.16, 0.12, 0.07, 0.9)
                end
                r.headBg:Show()
                if headLook and headLook.font then pcall(r.title.SetFontObject, r.title, headLook.font) end
                local c = headLook and headLook.color
                if c and c[1] then r.title:SetTextColor(c[1], c[2], c[3]) else r.title:SetTextColor(0.9, 0.85, 0.75) end
                -- The game's gold + / - on the right instead of Show / Hide.
                local t = r.title:GetText() or ""
                local folded = string.sub(t, 1, 2) == "+ "
                r.title:SetText((string.gsub(t, "^[%+%-] ", "")))
                r.state:SetText(folded and "+" or "-")
                r.state:SetTextColor(1, 0.82, 0)
                r.state:SetFontObject("GameFontNormalLarge")
            else
                if r.headBg then r.headBg:Hide() end
                if not titleFont then
                    local t = GameTitle()
                    titleFont = t and t:GetFontObject() or nil
                end
                r.title:SetFontObject(titleFont or "GameFontNormal")
                r.state:SetFontObject("GameFontHighlightSmall")
                -- Quest and item names in the quest log's gold.
                local cr, cg, cb = r.title:GetTextColor()
                if cr and cr > 0.95 and cg > 0.95 and cb > 0.95 then r.title:SetTextColor(1, 0.82, 0) end
            end
        end
    end
end

-- The page in the quest list's own spot, under the game's search box when the
-- box sits inside the list (so the search box stays in view and in use).
function GT.PlacePage()
    local sf = _G.QuestScrollFrame
    if not (page and type(sf) == "table") or InCombatLockdown() then return end
    page:ClearAllPoints()
    local sb = sf.SearchBox
    local sbBottom, sfTop = sb and sb.IsShown and sb:IsShown() and sb:GetBottom(), sf:GetTop()
    if sbBottom and sfTop and sbBottom < sfTop then
        page:SetPoint("LEFT", sf, "LEFT", 0, 0)
        page:SetPoint("TOP", sb, "BOTTOM", 0, -4)
        page:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 0, 0)
    else
        page:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, 0)
        page:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 0, 0)
    end
end

-- The game's scroll bar for the Loot Trail list, in the spot of the quest
-- list's own (which hides while the Loot Trail tab is picked).
local function GameScrollBar()
    if bar or not scroll then return end
    local sf = _G.QuestScrollFrame
    local theirs = type(sf) == "table" and (sf.ScrollBar or sf.scrollBar)
    local ok, b = pcall(CreateFrame, "EventFrame", nil, page, "MinimalScrollBar")
    if ok and b and type(ScrollUtil) == "table" and ScrollUtil.InitScrollFrameWithScrollBar then
        if pcall(ScrollUtil.InitScrollFrameWithScrollBar, scroll, b) then
            b:ClearAllPoints()
            if type(theirs) == "table" and theirs.GetNumPoints and theirs:GetNumPoints() > 0 then
                for i = 1, theirs:GetNumPoints() do pcall(b.SetPoint, b, theirs:GetPoint(i)) end
            else
                b:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 2, 0)
                b:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 2, 0)
            end
            bar = b
            return
        end
    end
    if ok and b then b:Hide() end
end

-- The game's search box filters the Loot Trail list too: rows whose quest,
-- item or place don't have the words hide.
local function SearchText()
    local sf = _G.QuestScrollFrame
    local sb = type(sf) == "table" and sf.SearchBox
    if type(sb) ~= "table" or not sb.GetText or not sb:IsShown() then return "" end
    local t = sb:GetText() or ""
    if sb.Instructions and sb.Instructions.IsShown and sb.Instructions:IsShown() then t = "" end
    return string.lower((string.gsub(t, "^%s+", "")))
end
local function FilterRows()
    local want = SearchText()
    if want == "" then return end
    local y = 0
    for _, r in ipairs(rows) do
        if r:IsShown() then
            local keep = r.gtHead ~= nil
            if not keep then
                local hay = string.lower((r.title:GetText() or "") .. " " .. (r.sub:GetText() or ""))
                keep = string.find(hay, want, 1, true) ~= nil
            end
            if keep then
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                r:SetPoint("RIGHT", child, "RIGHT", 0, 0)
                r.gtY = y
                y = y + (r:GetHeight() or ROW_H)
            else
                r:Hide()
            end
        end
    end
    child:SetHeight(math.max(1, y))
end

local function BuildBlizzard()
    if blizz then return true end
    local Q = _G.QuestMapFrame
    if type(Q) ~= "table" or not Q.HookScript then return false end
    blizz = Q
    BuildPage(Q)
    -- Opening a quest (from the map, the tracker or a link) while the Loot Trail page
    -- is up: back to the Quests tab so the quest's page shows on its own.
    if type(_G.QuestMapFrame_ShowQuestDetails) == "function" and hooksecurefunc then
        hooksecurefunc("QuestMapFrame_ShowQuestDetails", function()
            if page and page:IsShown() then BlizzLeave() end
        end)
    end
    -- In the quest list's own spot, inside its border; else inside the quest
    -- log's border, clear of its scroll bar.
    local sf = _G.QuestScrollFrame
    local inList = type(sf) == "table" and sf.GetNumPoints and sf:GetNumPoints() > 0
    if inList then
        GT.PlacePage()
    else
        page:SetPoint("TOPLEFT", Q, "TOPLEFT", 6, -30)
        page:SetPoint("BOTTOMRIGHT", Q, "BOTTOMRIGHT", -30, 6)
    end
    page:SetFrameLevel((Q:GetFrameLevel() or 1) + 30)
    -- A solid background so the quest list doesn't show through.
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    -- The quest log's own background, if it can be found; else a dark one.
    -- (In the list's spot its own background shows through, border and all.)
    if inList then
        bg:Hide()
    else
        local src = BigTexture(_G.QuestScrollFrame) or (Q.Background and Q.Background) or BigTexture(Q)
        if not CopyTex(bg, src) then bg:SetColorTexture(0.07, 0.06, 0.05, 0.97) end
    end
    blizzLook = true
    local orig = Fill
    Fill = function(...)
        orig(...)
        local ok, err = pcall(StyleRows)
        if ok then ok, err = pcall(FilterRows) end
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
    pcall(GameScrollBar)
    local sb = _G.QuestScrollFrame and _G.QuestScrollFrame.SearchBox
    if type(sb) == "table" and sb.HookScript then
        sb:HookScript("OnTextChanged", function() if blizzActive and page:IsShown() then Fill() end end)
    end
    page:EnableMouse(true)
    page:Hide()
    -- The tabs hang under the quest log, like the character window's.
    for i, label in ipairs({ "Quests", "Loot Trail Beta" }) do
        local t = BlizzTab(Q, label, i)
        -- Side by side with a small gap, along the top of the quest log.
        if i ~= 1 then t:SetPoint("TOPLEFT", blizzTabs[1], "TOPRIGHT", 6, 0) end
        t:SetScript("OnClick", function() if i == 2 then BlizzEnter() else BlizzLeave() end end)
        blizzTabs[i] = t
    end
    BlizzPick(false)
    GT.PlaceQuestLogTabs()
    Q:HookScript("OnHide", function() if blizzActive then BlizzLeave() end end)
    Q:HookScript("OnShow", function()
        GT.PlaceQuestLogTabs()
        GT.QuestLogTabsMouse()
        -- The bumpers work the moment the quest log opens.
        if GT.BindQuestLogKeys then GT.BindQuestLogKeys() end
    end)
    Q:HookScript("OnHide", function() if GT.BindQuestLogKeys then C_Timer.After(0, GT.BindQuestLogKeys) end end)
    return true
end
GT.BlizzQuestTabs = function() return blizz ~= nil, blizzTabs end

-- On the controller the tabs are LB / RB only: the highlight skips them (they
-- don't take clicks then). With the mouse they click as usual.
local function PadNow()
    if GT.PadOn and GT.PadOn() then return true end
    local S = _G.WoWGamepadScaleSwitcher
    if type(S) == "table" and type(S.Mode) == "function" then
        local ok, m = pcall(S.Mode)
        return ok and m == "gamepad"
    end
    return false
end
function GT.QuestLogTabsMouse(pad)
    if InCombatLockdown() then return end
    if pad == nil then pad = PadNow() end
    for _, t in ipairs(blizzTabs) do t:EnableMouse(not pad) end
end
do
    local w = CreateFrame("Frame")
    pcall(w.RegisterEvent, w, "GAME_PAD_ACTIVE_CHANGED")
    w:SetScript("OnEvent", function(_, _, on) GT.QuestLogTabsMouse(on and true or false) end)
end

-- In gamepad mode the game shows its button prompts (Select, Map, Back) under
-- the quest log, over these tabs. They go to the left instead, where the game
-- puts them while you're on the map itself (its world map footer's spot).
local function MoveFooters()
    local map = _G.WorldMapFrame
    if type(map) ~= "table" or InCombatLockdown() then return end
    local spot = map.worldMapFooter
    for _, name in ipairs({ "questLogFooter", "questDetailsFooter" }) do
        local f = map[name]
        if type(f) == "table" and f.ClearAllPoints and f ~= spot then
            if type(spot) == "table" and spot.GetNumPoints and spot:GetNumPoints() > 0 then
                f:ClearAllPoints()
                for i = 1, spot:GetNumPoints() do
                    local p, rel, rp, x, y = spot:GetPoint(i)
                    pcall(f.SetPoint, f, p, rel, rp, x, y)
                end
                local w, h = spot:GetSize()
                if type(w) == "number" and w > 0 then f:SetSize(w, h) end
            else
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, 0)
            end
        end
    end
end
GT.MoveMapFooters = MoveFooters

function GT.PlaceQuestLogTabs()
    local t = blizzTabs[1]
    if not (blizz and t) or InCombatLockdown() then return end
    t:ClearAllPoints()
    -- Above the whole map window (clear of its title bar and the cursor /
    -- player coordinates), lined up with the quest log, facing up.
    local map = _G.WorldMapFrame
    local lift = 26
    if type(map) == "table" and map.GetTop and map:GetTop() and blizz:GetTop() then
        local ms, qs = map:GetEffectiveScale() or 1, blizz:GetEffectiveScale() or 1
        lift = (map:GetTop() * ms - blizz:GetTop() * qs) / qs
    end
    t:SetPoint("BOTTOMLEFT", blizz, "TOPLEFT", 10, lift + 4)
    -- Drawn over the map window's gold top edge, so it can't cut them off.
    if type(map) == "table" and map.GetFrameLevel then
        for _, tab in ipairs(blizzTabs) do tab:SetFrameLevel((map:GetFrameLevel() or 1) + 40) end
    end
end
do
    -- The game puts its footers back where it wants when they show: move them again.
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_LOGIN")
    w:SetScript("OnEvent", function()
        local map = _G.WorldMapFrame
        if type(map) ~= "table" then return end
        for _, name in ipairs({ "questLogFooter", "questDetailsFooter" }) do
            local f = map[name]
            if type(f) == "table" and f.HookScript then
                -- (Not needed with the tabs on top; the game's prompts stay where it puts them.)
            end
        end
    end)
end

-- Controller on the Loot Trail page ------------------------------------------------
-- The game sends D-pad left on the quest log to the map, so the buttons along
-- the top (Window, Guide, Paste code) couldn't be reached going left. While the
-- controller is on Guide or Paste code, left goes to the button beside it
-- instead, and left on the first one stays put. Anywhere on the page, left never goes to the map. Out of
-- a fight only.
-- Without Daylight UI, the bumpers also switch between the quest log's tabs
-- (Config: Behavior), X switches Guide / Gear list and Y opens the window.

local function NavHere()
    local nav = _G.SmartNavigation
    if type(nav) ~= "table" then return nil, nil end
    local cur = nav.GetCurrentButton and nav:GetCurrentButton() or nil
    return nav, cur
end
local function HeaderList()
    local mid = (guideBtn and guideBtn:IsVisible() and guideBtn) or (listBtn and listBtn:IsVisible() and listBtn) or nil
    local out = {}
    for _, b in ipairs({ header.win, mid, header.imp }) do if b and b:IsVisible() then out[#out + 1] = b end end
    return out
end
-- Which header button the controller is on (the game may report a part of it).
local function HeaderAt(cur, list)
    local f, hops = cur, 0
    while f and hops < 4 do
        for i, b in ipairs(list) do if b == f then return i end end
        f = f.GetParent and f:GetParent() or nil
        hops = hops + 1
    end
    return nil
end
-- Rows of buttons the D-pad steps along: the top buttons, and the Guide's
-- section tabs (in reading order, across both rows when they wrap).
local function Strips()
    local out = { HeaderList() }
    if gView and gView.pills and gPanel and gPanel:IsVisible() then
        local pills = {}
        for _, b in ipairs(gView.pills) do if b:IsVisible() then pills[#pills + 1] = b end end
        out[#out + 1] = pills
    end
    return out
end
-- The strip the controller is on, and where in it.
local function StripAt(cur)
    for _, list in ipairs(Strips()) do
        local at = HeaderAt(cur, list)
        if at then return list, at end
    end
end

-- Where a step just sent the highlight: the game can take a moment to report
-- it, so quick repeated presses go on from here instead of the old spot.
local stepTo, stepAt = nil, 0
local function Current()
    local nav, cur = NavHere()
    if stepTo and GetTime() - stepAt < 0.35 and cur ~= stepTo then cur = stepTo end
    return nav, cur
end

local function StepHeader(d)
    local nav, cur = Current()
    if not nav or InCombatLockdown() then return end
    local list, at = StripAt(cur)
    list = list or {}
    local to = at and list[at + d]
    if to then
        local frame = nav.GetActiveFrame and nav:GetActiveFrame()
        if frame and nav.SetTargetButtonForFrame and NAV_WRITE then pcall(nav.SetTargetButtonForFrame, nav, frame, to) end
        stepTo, stepAt = to, GetTime()
    end
end
local function PadButton(name, fn)
    local b = CreateFrame("Button", name, UIParent)
    b:SetScript("OnClick", fn)
    return b
end
-- From a button inside the guide's text (like "Open My Loot Trail Path" on
-- Gear), left / right go up to the section tabs: the one beside the section
-- you're reading, so you can always get back to switching sections.
local function InGuideText(cur)
    local s = gView and gView.scroll
    local f, hops = cur, 0
    while s and f and hops < 8 do
        if f == s then return true end
        f = f.GetParent and f:GetParent() or nil
        hops = hops + 1
    end
    return false
end
local function StepFromText(d)
    local nav = NavHere()
    if not nav or InCombatLockdown() or not (gView and gView.pills) then return end
    local pills, sel = {}, 1
    for _, b in ipairs(gView.pills) do
        if b:IsVisible() then pills[#pills + 1] = b; if b.picked then sel = #pills end end
    end
    local to = pills[math.max(1, math.min(#pills, sel + d))]
    if not to then return end
    local frame = nav.GetActiveFrame and nav:GetActiveFrame()
    if frame and nav.SetTargetButtonForFrame and NAV_WRITE then pcall(nav.SetTargetButtonForFrame, nav, frame, to) end
    stepTo, stepAt = to, GetTime()
end
-- When the guide text scrolls (right stick) and the button you're on goes out
-- of the guide's window, the highlight moves up to the section you're on
-- instead of hanging outside the window.
local function KeepInGuide()
    local nav, cur = NavHere()
    if not (nav and cur and gView and gView.scroll and InGuideText(cur)) then return end
    local s = gView.scroll
    local st, sb = s:GetTop(), s:GetBottom()
    local ct, cb = cur.GetTop and cur:GetTop(), cur.GetBottom and cur:GetBottom()
    if type(st) ~= "number" or type(sb) ~= "number" or type(ct) ~= "number" or type(cb) ~= "number" then return end
    -- Inside if at least most of it shows.
    local mid = (ct + cb) / 2
    if mid <= st and mid >= sb then return end
    local to
    for _, b in ipairs(gView.pills or {}) do if b.picked and b:IsVisible() then to = b end end
    if not to then return end
    local frame = nav.GetActiveFrame and nav:GetActiveFrame()
    if frame and nav.SetTargetButtonForFrame and NAV_WRITE then pcall(nav.SetTargetButtonForFrame, nav, frame, to) end
    stepTo, stepAt = to, GetTime()
end
-- LT / RT: the Guide's section tabs (Overview, Talents, ...), one to the left or right,
-- the way LB / RB move between the quest log's own tabs.
local function StepSection(d)
    if not (gView and gView.pills and gPanel and gPanel:IsVisible()) then return end
    local pills, sel = {}, 1
    for _, b in ipairs(gView.pills) do
        if b:IsVisible() then pills[#pills + 1] = b; if b.picked then sel = #pills end end
    end
    local to = pills[sel + d]
    if not to then return end
    local fn = to.GetScript and to:GetScript("OnClick")
    if fn then fn(to) end
end
PadButton("LootTrailBetaPadSecPrev", function() StepSection(-1) end)
PadButton("LootTrailBetaPadSecNext", function() StepSection(1) end)
PadButton("LootTrailBetaPadTextLeft", function() StepFromText(-1) end)
PadButton("LootTrailBetaPadTextRight", function() StepFromText(1) end)
PadButton("LootTrailBetaPadLeft", function() StepHeader(-1) end)
PadButton("LootTrailBetaPadNone", function() end)
PadButton("LootTrailBetaPadRight", function() StepHeader(1) end)
PadButton("LootTrailBetaPadPrevTab", function() if blizzActive then BlizzLeave() end end)
PadButton("LootTrailBetaPadNextTab", function() if not blizzActive then BlizzEnter() end end)
PadButton("LootTrailBetaPadWindow", function() GT.OpenWindowFromLog() end)
-- Dual spec: the left stick click peeks at the other spec's guide (and back).
PadButton("LootTrailBetaPadPeek", function() PeekOther() end)
PadButton("LootTrailBetaPadGuide", function()
    if not guide then return end
    guideMode = not guideMode
    ShowImport(false)
    Fill()
end)

local leftOwner, keyOwner = CreateFrame("Frame"), CreateFrame("Frame")
local leftBound, keysSig = "", ""
local function BindKeys()
    if InCombatLockdown() then return end
    local want = {}
    local logOpen = blizz and blizz:IsVisible()
    if logOpen and GT.Opt("padTabs") then
        want[#want + 1] = { "PADLSHOULDER", "LootTrailBetaPadPrevTab" }
        want[#want + 1] = { "PADRSHOULDER", "LootTrailBetaPadNextTab" }
    end
    if logOpen and blizzActive then
        want[#want + 1] = { "PAD4", "LootTrailBetaPadWindow" }
        if guide then want[#want + 1] = { "PAD3", "LootTrailBetaPadGuide" } end
        if specBtn and specBtn:IsShown() then want[#want + 1] = { "PADLSTICK", "LootTrailBetaPadPeek" } end
        -- The triggers step through the Guide's section tabs while the Guide shows,
        -- unless the game uses that trigger as Shift / Ctrl / Alt.
        if guide and guideMode and gPanel and gPanel:IsVisible() then
            local mods = {}
            for _, cv in ipairs({ "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt" }) do
                local ok, v = pcall(GetCVar, cv)
                if ok and v then mods[v] = true end
            end
            if not mods.PADLTRIGGER then want[#want + 1] = { "PADLTRIGGER", "LootTrailBetaPadSecPrev" } end
            if not mods.PADRTRIGGER then want[#want + 1] = { "PADRTRIGGER", "LootTrailBetaPadSecNext" } end
        end
    end
    local sig = ""
    for _, k in ipairs(want) do sig = sig .. k[1] .. "=" .. k[2] .. ";" end
    if sig == keysSig then return end
    keysSig = sig
    ClearOverrideBindings(keyOwner)
    for _, k in ipairs(want) do SetOverrideBindingClick(keyOwner, true, k[1], k[2]) end
end
GT.BindQuestLogKeys = BindKeys

-- The quest log's tabs are LB / RB only: if the highlight lands on one anyway
-- (up from the top of a list), it goes straight back where it came from.
local lastStop
local function KeepOffTabs()
    local nav, cur = NavHere()
    if not (nav and cur) then return end
    local onTab = false
    for _, t in ipairs(blizzTabs) do if cur == t then onTab = true end end
    if not onTab then lastStop = cur; return end
    if lastStop and lastStop:IsVisible() then
        local frame = nav.GetActiveFrame and nav:GetActiveFrame()
        if frame and nav.SetTargetButtonForFrame and NAV_WRITE then pcall(nav.SetTargetButtonForFrame, nav, frame, lastStop) end
    end
end

-- The top buttons (Window, Guide / Gear list, Paste code): the cursor only leaves
-- them downward, into the page. Guide and Gear list swap places when pressed, and
-- Paste code changes the page, so for a moment the game can lose which button it's
-- on and let Up through to the quest log's buttons above; this puts it back.
local lastTop, lastTopAt = nil, 0
local function InPage(f)
    local hops = 0
    while f and hops < 14 do
        if f == page then return true end
        f = f.GetParent and f:GetParent() or nil
        hops = hops + 1
    end
    return false
end
local function OnTop(f)
    return f and (f == header.win or f == header.imp or f == guideBtn or f == listBtn)
end
local function KeepOnTopRow()
    local nav, cur = NavHere()
    if not (nav and cur) then return end
    local frame = nav.GetActiveFrame and nav:GetActiveFrame()
    local function Put(to)
        if NAV_WRITE and to and to:IsVisible() and frame and nav.SetTargetButtonForFrame then
            pcall(nav.SetTargetButtonForFrame, nav, frame, to)
            stepTo, stepAt = to, GetTime()
        end
    end
    -- On the button that just swapped out (Guide <-> Gear list): onto the one showing.
    if (cur == guideBtn or cur == listBtn) and not cur:IsVisible() then
        Put((guideBtn and guideBtn:IsVisible() and guideBtn) or (listBtn and listBtn:IsVisible() and listBtn))
        return
    end
    if OnTop(cur) then lastTop, lastTopAt = cur, GetTime(); return end
    if InPage(cur) then lastTop = nil; return end
    -- Left the top row for something outside the page (not by LB / RB): back again.
    local onTab = false
    for _, t in ipairs(blizzTabs) do if cur == t then onTab = true end end
    if lastTop and not onTab and GetTime() - lastTopAt < 1.5 then
        local to = lastTop
        if not to:IsVisible() then to = (guideBtn and guideBtn:IsVisible() and guideBtn) or (listBtn and listBtn:IsVisible() and listBtn) or header.win end
        Put(to)
    end
end

-- Checked every frame while the page is up, so the D-pad is ready the moment
-- the highlight lands on a button (a slower check missed quick presses).
local watch = CreateFrame("Frame")
local acc = 0
watch:SetScript("OnUpdate", function(_, dt)
    if InCombatLockdown() then return end
    local shown = page and page:IsVisible()
    if blizz and blizz:IsVisible() and #blizzTabs > 0 then KeepOffTabs() end
    acc = acc + (dt or 0)
    if acc > 0.1 and (shown or (blizz and blizz:IsVisible()) or keysSig ~= "") then acc = 0; BindKeys() end
    if not shown and leftBound == "" then return end
    local want = ""
    if shown and gPanel and gPanel:IsVisible() then KeepInGuide() end
    if shown then KeepOnTopRow() end
    if shown then
        local _, cur = Current()
        local list, at = StripAt(cur)
        if at then
            -- While you're on these buttons, left and right only ever move
            -- along them: left on the first one (Window, Overview) stays put.
            want = "L" .. (at < #list and "R" or "")
            -- Up from the top buttons stays put too (the tabs are LB / RB).
            local top = false
            for _, x in ipairs(list) do if OnTop(x) then top = true end end
            if top then want = want .. "U" end
        elseif OnTop(cur) or (lastTop and GetTime() - lastTopAt < 0.5) then
            -- On a top button the game hasn't caught up on yet: still no Up.
            want = "LU"
        elseif InGuideText(cur) then
            want = "T"
        else
            -- Anywhere else on the Loot Trail page, left doesn't go to the map
            -- either (the Quests tab or LB gets you back to the map's side).
            want = "L"
        end
    end
    -- Put back every frame while it's wanted: the game sets its own D-pad
    -- bindings again as the highlight moves, which could push these out.
    if want ~= leftBound or want ~= "" then
        leftBound = want
        ClearOverrideBindings(leftOwner)
        if NAV_WRITE and string.find(want, "L", 1, true) then SetOverrideBindingClick(leftOwner, true, "PADDLEFT", "LootTrailBetaPadLeft") end
        if NAV_WRITE and string.find(want, "R", 1, true) then SetOverrideBindingClick(leftOwner, true, "PADDRIGHT", "LootTrailBetaPadRight") end
        if string.find(want, "U", 1, true) then SetOverrideBindingClick(leftOwner, true, "PADDUP", "LootTrailBetaPadNone") end
        if NAV_WRITE and want == "T" then
            SetOverrideBindingClick(leftOwner, true, "PADDLEFT", "LootTrailBetaPadTextLeft")
            SetOverrideBindingClick(leftOwner, true, "PADDRIGHT", "LootTrailBetaPadTextRight")
        end
    end
end)

-- The right stick scrolls the Loot Trail list (or the guide) while the page is
-- up, as the game does for its own windows; the quest list gets it back after.
local stickOn, stickFrame
local function StickTo(target)
    local nav = _G.SmartNavigation
    if not NAV_WRITE or type(nav) ~= "table" or not nav.SetScrollFrameForFrame or InCombatLockdown() then return end
    local frame = nav.GetActiveFrame and nav:GetActiveFrame()
    if not frame then return end
    if target == stickOn and frame == stickFrame then return end
    if pcall(nav.SetScrollFrameForFrame, nav, frame, target) then stickOn, stickFrame = target, frame end
end
local stickWatch = CreateFrame("Frame")
stickWatch:SetScript("OnUpdate", function()
    if InCombatLockdown() then return end
    if page and page:IsVisible() then
        local target = (gPanel and gPanel:IsVisible() and gView and gView.scroll) or (scroll and scroll:IsVisible() and scroll) or nil
        if target then StickTo(target) end
    elseif stickOn then
        -- Back to the game's own list.
        local sf = _G.QuestScrollFrame
        if type(sf) == "table" then StickTo(sf) end
        stickOn = nil
    end
end)

-- The controller key under the map, for the Loot Trail Beta tab: the game's
-- own key lists the quest log's buttons, so while the Loot Trail page is up a
-- key of Loot Trail's own takes its place (same spot, same look), listing what
-- the buttons do here. The game's comes back on the Quests tab.
local legend, hiddenFooters
local FACE = { A = true, B = true, X = true, Y = true }
-- Same look as Daylight UI's key: a dark box with a rounded edge, round
-- button faces with a light ring, and LB / RB as small rounded keys.
local EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local function RoundKey(parent)
    local k = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    k:SetSize(32, 22)
    if k.SetBackdrop then
        k:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = EDGE, edgeSize = 10,
            insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        k:SetBackdropColor(0.12, 0.12, 0.13, 1)
        k:SetBackdropBorderColor(0.78, 0.78, 0.78, 1)
    end
    k.text = k:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    k.text:SetPoint("CENTER", k, "CENTER", 0, 0)
    k.text:SetTextColor(0.95, 0.95, 0.95)
    return k
end
local function LegendItem(i)
    legend.items = legend.items or {}
    local it = legend.items[i]
    if it then return it end
    it = CreateFrame("Frame", nil, legend)
    it:SetSize(10, 28)
    -- Round face: light ring, dark middle, white letter.
    it.ring = it:CreateTexture(nil, "ARTWORK")
    it.ring:SetTexture(CIRCLE); it.ring:SetVertexColor(0.78, 0.78, 0.78, 1); it.ring:SetSize(26, 26)
    it.ring:SetPoint("LEFT", it, "LEFT", 0, 0)
    it.face = it:CreateTexture(nil, "OVERLAY", nil, 1)
    it.face:SetTexture(CIRCLE); it.face:SetVertexColor(0.12, 0.12, 0.13, 1); it.face:SetSize(22, 22)
    it.face:SetPoint("CENTER", it.ring, "CENTER", 0, 0)
    it.key = it:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    it.key:SetPoint("CENTER", it.ring, "CENTER", 0, 0)
    it.key:SetTextColor(0.95, 0.95, 0.95)
    if it.key.SetDrawLayer then it.key:SetDrawLayer("OVERLAY", 2) end
    it.k1, it.k2 = RoundKey(it), RoundKey(it)
    it.label = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    it.label:SetTextColor(0.86, 0.86, 0.86)
    legend.items[i] = it
    return it
end
local function BuildLegend()
    if legend or not blizz then return legend end
    local map = _G.WorldMapFrame
    legend = CreateFrame("Frame", nil, map or UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    legend:SetFrameStrata("HIGH")
    legend:SetHeight(44)
    if legend.SetBackdrop then
        legend:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = EDGE, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        legend:SetBackdropColor(0.06, 0.06, 0.07, 0.9)
        legend:SetBackdropBorderColor(0.45, 0.42, 0.36, 1)
    else
        local bg = legend:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.06, 0.07, 0.9)
    end
    legend:Hide()
    return legend
end
local function LegendList()
    local list = { { "A", nil, "Select" } }
    if guide then list[#list + 1] = { "X", nil, guideMode and "Gear list" or "Guide" } end
    list[#list + 1] = { "Y", nil, "Loot Trail window" }
    if specBtn and specBtn:IsShown() then
        local _, c = Slots()
        list[#list + 1] = { "LS", nil, c.slot == ActiveSpec() and "Peek other spec" or "Back to your spec" }
    end
    list[#list + 1] = { "R", nil, "Scroll" }
    list[#list + 1] = { "B", nil, "Back" }
    -- The tabs' names, as Daylight lists them.
    local names = {}
    for _, t in ipairs(blizzTabs or {}) do
        local n = t.GetText and t:GetText()
        if type(n) == "string" and n ~= "" then names[#names + 1] = (n:gsub(" Beta$", "")) end
    end
    if GT.Opt("padTabs") then
        list[#list + 1] = { "LB", "RB", #names > 1 and table.concat(names, " / ") or "Tabs" }
    end
    if guide and guideMode and keysSig:find("LootTrailBetaPadSec", 1, true) then
        list[#list + 1] = { "LT", "RT", "Sections" }
    end
    return list
end
-- Draws the key(s) for one entry; returns how wide they are.
local function KeyGlyph(it, k, k2)
    if k2 then
        it.ring:Hide(); it.face:Hide(); it.key:Hide()
        it.k1:ClearAllPoints(); it.k1:SetPoint("LEFT", it, "LEFT", 0, 0); it.k1.text:SetText(k); it.k1:Show()
        it.k2:ClearAllPoints(); it.k2:SetPoint("LEFT", it.k1, "RIGHT", 3, 0); it.k2.text:SetText(k2); it.k2:Show()
        it.label:ClearAllPoints(); it.label:SetPoint("LEFT", it.k2, "RIGHT", 7, 0)
        return 32 + 3 + 32
    end
    it.k1:Hide(); it.k2:Hide()
    it.ring:Show(); it.face:Show(); it.key:Show()
    it.key:SetText(k)
    it.label:ClearAllPoints(); it.label:SetPoint("LEFT", it.ring, "RIGHT", 7, 0)
    return 26
end
-- The game's controller keys around the map: the footers it names, plus any
-- other key frame it hangs on the map or the quest log (the one under the
-- quest log has no name we know, so look for what a key frame carries).
local function GameKeys()
    local out, seen = {}, {}
    local function Add(f)
        if type(f) == "table" and f ~= legend and not seen[f] and f.IsShown then seen[f] = true; out[#out + 1] = f end
    end
    local map = _G.WorldMapFrame
    if map then for _, n in ipairs({ "questLogFooter", "questDetailsFooter", "worldMapFooter" }) do Add(map[n]) end end
    local function Scan(f, depth)
        if type(f) ~= "table" or not f.GetChildren or depth > 3 then return end
        for _, c in ipairs({ f:GetChildren() }) do
            if c ~= legend then
                local name = c.GetName and c:GetName() or ""
                if rawget(c, "inputLegend") or rawget(c, "InputLegend")
                    or (type(name) == "string" and (name:find("Footer") or name:find("InputLegend"))) then
                    Add(c)
                else
                    Scan(c, depth + 1)
                end
            end
        end
    end
    Scan(map, 1)
    Scan(_G.QuestMapFrame, 1)
    for _, f in ipairs(GT.foundKeys or {}) do Add(f) end
    return out
end

-- Finding the game's key by what it says: the frame that holds "Select",
-- "Map" and "Back" (ours has no "Map"). Looked for once, then remembered.
local function TextsUnder(f, depth, into)
    into = into or {}
    if type(f) ~= "table" or depth > 4 then return into end
    if f.GetRegions then
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetText and r.GetObjectType and r:GetObjectType() == "FontString" then
                local t = r:GetText()
                if type(t) == "string" then into[t] = true end
            end
        end
    end
    if f.GetChildren then for _, c in ipairs({ f:GetChildren() }) do TextsUnder(c, depth + 1, into) end end
    return into
end
local function IsOurs(f)
    local hops = 0
    while f and hops < 8 do
        if f == legend then return true end
        f = f.GetParent and f:GetParent() or nil
        hops = hops + 1
    end
    return false
end
local lastHunt = 0
function GT.HuntGameKeys(force)
    if not force and (GT.foundKeys and #GT.foundKeys > 0 or GetTime() - lastHunt < 5) then return end
    lastHunt = GetTime()
    if type(_G.EnumerateFrames) ~= "function" then return end
    local found, seen = {}, {}
    local f = EnumerateFrames()
    local n = 0
    while f and n < 20000 do
        n = n + 1
        if f.IsVisible and f:IsVisible() and f.GetRegions and not IsOurs(f) then
            local own = false
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "FontString" and r.GetText and r:GetText() == "Map" then own = true end
            end
            if own then
                -- Up to the frame that also holds "Select" and "Back".
                local p, hops = f, 0
                while p and hops < 5 do
                    local t = TextsUnder(p, 1)
                    if t["Select"] and t["Back"] then
                        if not seen[p] and p ~= UIParent and p ~= _G.WorldMapFrame then seen[p] = true; found[#found + 1] = p end
                        break
                    end
                    p = p.GetParent and p:GetParent() or nil
                    hops = hops + 1
                end
            end
        end
        f = EnumerateFrames(f)
    end
    if #found > 0 then GT.foundKeys = found end
end
GT.GameKeys = GameKeys
local function StepAside(list)
    GT.HuntGameKeys()
    for _, f in ipairs(GameKeys()) do
        if f:IsShown() or (f.GetAlpha and f:GetAlpha() > 0) then
            if f:IsShown() and not list[f] then list[f] = true; list[#list + 1] = f end
            if f.SetAlpha then f:SetAlpha(0) end
            f:Hide()
        end
    end
end

function GT.ShowQuestLogLegend(show)
    if InCombatLockdown() or not blizz then return end
    local map = _G.WorldMapFrame
    if not show then
        if legend then legend:Hide() end
        for _, f in ipairs(hiddenFooters or {}) do
            if f.SetAlpha then f:SetAlpha(1) end
            f:Show()
        end
        hiddenFooters = nil
        return
    end
    BuildLegend()
    -- In the game's key's spot.
    local spot = map and (map.questLogFooter or map.worldMapFooter)
    legend:ClearAllPoints()
    if spot and spot.GetNumPoints and spot:GetNumPoints() > 0 then
        for i = 1, spot:GetNumPoints() do pcall(legend.SetPoint, legend, spot:GetPoint(i)) end
    elseif map then
        legend:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -4)
    end
    local x = 16
    for _, it in ipairs(legend.items or {}) do it:Hide() end
    for i, e in ipairs(LegendList()) do
        local it = LegendItem(i)
        local w = KeyGlyph(it, e[1], e[2])
        it.label:SetText(e[3])
        local lw = it.label:GetStringWidth()
        if type(lw) ~= "number" then lw = #e[3] * 8 end
        it:SetWidth(w + 7 + lw)
        it:ClearAllPoints(); it:SetPoint("LEFT", legend, "LEFT", x, 0)
        it:Show()
        x = x + w + 7 + lw + 26
    end
    legend:SetWidth(x)
    legend:Show()
    -- The game's key steps aside while this one shows.
    hiddenFooters = hiddenFooters or {}
    StepAside(hiddenFooters)
end

-- Keeps the key in step: shown with the page on the controller, else the game's.
local legendWatch = CreateFrame("Frame")
local legendAcc, legendSig = 0, nil
legendWatch:SetScript("OnUpdate", function(_, dt)
    legendAcc = legendAcc + (dt or 0)
    if legendAcc < 0.2 then return end
    legendAcc = 0
    if InCombatLockdown() or not blizz then return end
    local want = page and page:IsVisible() and blizzActive and PadNow() or false
    local sig = want and ((guide and "g" or "") .. (guideMode and "m" or "")
        .. ((specBtn and specBtn:IsShown()) and ("s" .. tostring(LootTrailBetaCharDB and LootTrailBetaCharDB.slot)) or "")) or "off"
    if sig == legendSig then
        -- The game may bring its key back by itself: step it aside again.
        if want and hiddenFooters then StepAside(hiddenFooters) end
        return
    end
    legendSig = sig
    GT.ShowQuestLogLegend(want and true or false)
end)

-- /ltbeta pad: what the controller is on, to sort out D-pad trouble.
function GT.PadReport()
    local nav, cur = NavHere()
    local list = HeaderList()
    local at = HeaderAt(cur, list)
    local name = cur and (cur.GetName and cur:GetName() or (cur.GetText and cur:GetText())) or "nothing"
    GT.Say("Controller: game navigation " .. (nav and "found" or "NOT found") .. "; on " .. tostring(name)
        .. (at and (" (top button " .. at .. " of " .. #list .. ")") or "") .. "; D-pad taken: " .. (leftBound ~= "" and leftBound or "no") .. ".")
    GT.HuntGameKeys(true)
    local keys = {}
    for _, f in ipairs(GameKeys()) do
        local par = f.GetParent and f:GetParent()
        keys[#keys + 1] = tostring(f.GetName and f:GetName() or "unnamed") .. " in " .. tostring(par and par.GetName and par:GetName() or "unnamed")
            .. ((f:IsShown() and (not f.GetAlpha or f:GetAlpha() > 0)) and " (showing)" or " (hidden)")
    end
    GT.Say("Game controller keys found: " .. (#keys > 0 and table.concat(keys, ", ") or "none") .. ".")
end

-- Slash commands ----------------------------------------------------------------------

SLASH_LOOTTRAILBETA1 = "/ltbeta"
SLASH_LOOTTRAILBETA2 = "/loottrailbeta"
SlashCmdList.LOOTTRAILBETA = function(text)
    text = string.lower(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    -- Standard commands (Standards.lua), and the list of commands for anything unknown.
    if GT.SlashStandard and GT.SlashStandard(text) then return end
    if text == "alerts" then
        GT.SetOpt("alert", not GT.Opt("alert"))
        GT.Say("Loot roll warning: " .. (GT.Opt("alert") and "on" or "off") .. ". The gold mark and the chat line stay on.")
        return
    end
    if text == "dungeonmap" then
        if GT.OpenMiniMap and GT.InstanceName and GT.InstanceName() then GT.OpenMiniMap() else GT.Say("The dungeon mini map opens inside a dungeon.") end
        return
    end
    if text == "blocked" then
        if GT.BlockedReport then GT.BlockedReport() end
        return
    end
    if text == "resetrun" then
        if GT.ResetRun then GT.ResetRun() end
        if GT.UpdateMiniMap then GT.UpdateMiniMap() end
        if GT.RefreshWindow then GT.RefreshWindow() end
        GT.Say("Run reset: no bosses marked done.")
        return
    end
    if text == "mapcheck" or text:match("^mapcheck ") then
        local ok, err = pcall(GT.MapDebug, text:match("^mapcheck (.+)$"))
        if not ok then GT.Say("Map check failed: " .. tostring(err)) end
        return
    end
    if text == "fonttest" then
        GT.FontTest()
        return
    end
    if text == "sounds" then
        if GT.SoundTest then GT.SoundTest() end
        return
    end
    if text == "talentcheck" then
        if GT.TalentCheck then GT.TalentCheck() end
        return
    end
    if text == "runcheck" then
        local ok, err = pcall(GT.RunReport, GT.People and GT.People() or {})
        if not ok then GT.Say("Run check failed: " .. tostring(err)) end
        return
    end
    if text == "checkgroup" or text == "sync" then
        local ok, r = pcall(GT.CheckGroupNow)
        GT.Say(ok and (r and "Asking your group for their guides now." or "You're not in a party.") or ("Group check failed: " .. tostring(r)))
        return
    end
    if text == "partycheck" then
        local ok, err = pcall(GT.PartyReport)
        if not ok then GT.Say("Party check failed: " .. tostring(err)) end
        return
    end
    if text == "rewardcheck" then
        local ok, n = pcall(GT.MarkRewards, true)
        GT.Say(ok and ("Reward check: " .. tostring(n) .. " tagged.") or ("Reward check failed: " .. tostring(n)))
        local ok2, n2 = pcall(GT.MarkJournalRewards)
        GT.Say("Reward check: Daylight quest page " .. (ok2 and (tostring(n2) .. " tagged.") or ("failed: " .. tostring(n2))))
        return
    end
    if text == "tipcheck" then
        GT.tipCheck = true
        GT.Say("Hover an item now: the next item tooltip reports why it is or isn't tagged.")
        return
    end
    if text == "pad" then
        -- Always answers, even if something in the report goes wrong.
        local ok, err = pcall(GT.PadReport)
        if not ok then print("|cfff2b852Loot Trail Beta|r pad report failed: " .. tostring(err)) end
        return
    end
    -- The Loot Trail window: /ltbeta menu (or friends, group, config to open on that page).
    local pane = ({ menu = "", window = "", friends = "friends", group = "dungeons", dungeons = "dungeons", quests = "quests", config = "config", path = "path", crafting = "crafting" })[text]
    if pane and GT.ToggleWindow then
        GT.ToggleWindow(pane ~= "" and pane or nil)
        return
    end
    if text == "clear" then
        GT.Untrack()
        if C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
        GT.Say("Stopped tracking.")
        if page and page:IsShown() then Fill() end
        return
    elseif text == "reset" then
        local codes, c = Slots()
        codes[c.slot] = nil
        c.code = nil
        guide = nil
        if GT.DropsChanged then GT.DropsChanged() end
        GT.Say("This character's guide was removed. Paste a code to add one.")
        if page and page:IsShown() then Fill(); ShowImport(true) end
        return
    elseif text == "guide" then
        guideMode = true
    elseif text == "list" then
        guideMode = false
    end
    if page and page:IsShown() then Fill() end
    if blizz then
        -- the game's quest log is beside the world map
        if not (WorldMapFrame and WorldMapFrame:IsShown()) then
            if ToggleQuestLog then pcall(ToggleQuestLog) elseif ToggleWorldMap then ToggleWorldMap() end
        end
        C_Timer.After(0.1, function()
            if blizz:IsVisible() then BlizzEnter() else GT.Say("Open the quest log, then pick the Loot Trail Beta tab under it.") end
        end)
    elseif J and J.gtrBuilt then
        -- the quest log is on the world map in Daylight UI
        if not (WorldMapFrame and WorldMapFrame:IsShown()) then
            if ToggleWorldMap then ToggleWorldMap() end
        end
        C_Timer.After(0.1, function()
            if J:IsVisible() then Enter() else GT.Say("Open the quest log, then pick the Loot Trail tab.") end
        end)
    else
        local w = Standalone()
        w:SetShown(not w:IsShown())
    end
end

-- Events ------------------------------------------------------------------------------

-- Config changes (owned items shown or not) redraw the page.
function GT.RefreshPage()
    if page and page:IsShown() then Safe(Fill) end
end

local pending
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if page and page:IsShown() then Safe(Fill) end
    end)
end

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        LoadGuide()
        f:RegisterEvent("QUEST_LOG_UPDATE")
        f:RegisterEvent("QUEST_ACCEPTED")
        f:RegisterEvent("QUEST_TURNED_IN")
        f:RegisterEvent("QUEST_REMOVED")
        f:RegisterEvent("PLAYER_LEVEL_UP")
        -- Daylight UI builds its journal as it starts up, and Spoken Controller
        -- its tab row a moment after: looked for again for a while.
        local function look()
            tries = tries + 1
            -- Daylight UI's quest log off: the game's own one gets the tabs.
            if not Loaded("DaylightUI_Quests") or (tries > 12 and type(_G.DaylightUIQuestJournal) ~= "table") then
                local ok, built = pcall(BuildBlizzard)
                if not ok then geterrorhandler()(built) end
                if ok and built then return end
            end
            local ok, built = pcall(Build)
            if not ok then geterrorhandler()(built) end
            if not (ok and built) and tries < 240 then C_Timer.After(tries < 12 and 1 or 5, look) end
        end
        C_Timer.After(2, look)
    elseif event == "QUEST_TURNED_IN" or event == "PLAYER_LEVEL_UP" then
        GT.ClearCache()
        Soon()
    else
        Soon()
    end
end)
