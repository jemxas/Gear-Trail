-- Gear Trail: the tab in Daylight UI's quest log.
--
-- Daylight UI's quest log (the journal on the world map) gets a Gear Trail tab
-- in the same tab row Spoken Controller makes (Quests / Spoken / Gear Trail).
-- Without Spoken Controller, Gear Trail makes that row itself (Quests / Gear Trail),
-- the same way, so the two never stack two rows. Without Daylight UI, /geartrail
-- opens the same page in a window of its own.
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
local GT = ns.GT

local TAB_H = 28        -- the same tab row height as Spoken Controller's
local HEAD_H = 24
local ROW_H = 40
local SPOKEN_WAIT = 60  -- tries (seconds) to wait for Spoken Controller's tab row

local f = CreateFrame("Frame")
local J                  -- Daylight UI's journal frame
local page, scroll, child, bar, title, info, importBox, importPanel, msg
local tabBtn, questsTab, spokenTab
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
    GearTrailCharDB = type(GearTrailCharDB) == "table" and GearTrailCharDB or {}
    local c = GearTrailCharDB
    c.folded = type(c.folded) == "table" and c.folded or { done = true, other = true }
    return c
end

-- Dungeon drops start folded: older saved data has no entry for them.
local function Folded(key)
    local f = CharDB().folded[key]
    if f == nil and key == "drops" then return true end
    return f == true
end

local function LoadGuide()
    local c = CharDB()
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
            GameTooltip:AddLine("When it drops, Gear Trail marks the roll so you know to roll Need.", 0.7, 0.7, 0.7, true)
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
        m = CreateFrame("Frame", "GearTrailRowMenu", UIParent, "BackdropTemplate")
        m:SetFrameStrata("DIALOG")
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        local bg = m:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
        m.buttons = {}
        if UISpecialFrames then table.insert(UISpecialFrames, "GearTrailRowMenu") end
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

Fill = function()
    if not (page and page:IsShown()) then return end
    local width = scroll:GetWidth() or 0
    if width > 0 then child:SetWidth(width) end
    if not guide then
        title:SetText("Gear Trail")
        info:SetText("No guide yet: paste a class guide's code.")
        importPanel:Show()
        scroll:Hide()
        return
    end
    title:SetText(guide.title)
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
    for i = n + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(1, y))
    if bar and bar.Update then pcall(bar.Update) end
end

-- Pasting a code ----------------------------------------------------------------

local function ShowImport(show)
    if show then
        importPanel:Show()
        importBox:SetText("")
        msg:SetText("Copy the Gear Trail code from the guide tab, click the box and paste (Ctrl+V).")
        msg:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
        if guide then scroll:Hide() end
    else
        importPanel:Hide()
        importBox:ClearFocus()
        scroll:Show()
    end
end

local function TakeCode()
    -- A multi-line box: drop any line breaks a paste or Enter put in.
    local text = string.gsub(importBox:GetText() or "", "[\r\n]", "")
    local g, err = GT.Parse(text)
    if not g then
        msg:SetText(err)
        msg:SetTextColor(Ink("WARN", { 1, 0.6, 0.2 }))
        return
    end
    local c = CharDB()
    c.code = g.code
    guide = g
    GearTrailDB = type(GearTrailDB) == "table" and GearTrailDB or {}
    GearTrailDB.codes = type(GearTrailDB.codes) == "table" and GearTrailDB.codes or {}
    GearTrailDB.codes[g.title] = g.code
    GT.ClearCache()
    GT.Say("Loaded " .. g.title .. " (" .. #g.entries .. " quests, " .. #g.drops .. " dungeon drops).")
    if GT.DropsChanged then GT.DropsChanged() end
    ShowImport(false)
    Fill()
end

-- The page (inside the journal, or in its own window) ---------------------------

local function BuildPage(parent)
    page = CreateFrame("Frame", nil, parent)
    page:Hide()
    title = Text(page, "body")
    title:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -8)
    title:SetPoint("RIGHT", page, "RIGHT", -100, 0)
    title:SetWordWrap(false)
    info = Text(page, "small")
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    info:SetTextColor(Ink("LABEL", { 0.75, 0.68, 0.55 }))
    local imp = Button(page, "Paste code", 88)
    imp:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -6)
    imp:SetScript("OnClick", function() ShowImport(not importPanel:IsShown()) end)

    scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -44)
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
    importPanel:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -48)
    importPanel:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -48)
    importPanel:SetHeight(200)
    importPanel:SetFrameLevel(page:GetFrameLevel() + 5)
    importPanel:Hide()
    msg = Text(importPanel, "small")
    msg:SetPoint("TOPLEFT", importPanel, "TOPLEFT", 2, 0)
    msg:SetPoint("RIGHT", importPanel, "RIGHT", 0, 0)
    msg:SetWordWrap(true)
    local boxBg = CreateFrame("Frame", nil, importPanel)
    boxBg:SetPoint("TOPLEFT", importPanel, "TOPLEFT", 0, -30)
    boxBg:SetPoint("RIGHT", importPanel, "RIGHT", 0, 0)
    -- Five lines high with a scroll bar: a code is thousands of letters long,
    -- so the box shows a few lines of it and scrolls for the rest, instead of
    -- spilling the whole code down the page.
    local LINE_H, LINES = 14, 5
    boxBg:SetHeight(LINES * LINE_H + 10)
    if boxBg.SetClipsChildren then boxBg:SetClipsChildren(true) end
    local bg = boxBg:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)
    local A = API()
    local useDaylight = A and type(A.Scroll) == "function"
    local codeScroll = CreateFrame("ScrollFrame", "GearTrailCodeScroll", boxBg,
        (not useDaylight) and "UIPanelScrollFrameTemplate" or nil)
    codeScroll:SetPoint("TOPLEFT", boxBg, "TOPLEFT", 6, -5)
    codeScroll:SetPoint("BOTTOMRIGHT", boxBg, "BOTTOMRIGHT", -26, 5)
    importBox = CreateFrame("EditBox", nil, codeScroll)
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
    importBox:SetScript("OnEnterPressed", function() TakeCode() end)
    GT.codeScroll = codeScroll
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
    load:SetScript("OnClick", TakeCode)
    local cancel = Button(importPanel, "Cancel", 80)
    cancel:SetPoint("LEFT", load, "RIGHT", 8, 0)
    cancel:SetScript("OnClick", function() if guide then ShowImport(false) else importBox:SetText("") end end)
    return page
end

-- Controller aim (Daylight UI's SmartNavigation, out of a fight only) --------------

local function Aim(button)
    local nav = _G.SmartNavigation
    if InCombatLockdown() or type(nav) ~= "table" then return end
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

-- Switching tabs ---------------------------------------------------------------------

local function Pick(b, on)
    if not b then return end
    if b.Pick then b.Pick(on) elseif b.text then b.text:SetAlpha(on and 1 or 0.6) end
end

local ownQuestsTab   -- only when Gear Trail made the row itself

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

-- X on a Gear Trail row opens its menu; anywhere else X stays Daylight UI's.
local padKey = { key = "X", follow = true, gearTrail = true, label = "Options",
    when = function(at)
        return type(at) == "table" and type(at.gtRow) == "table" and at.gtRow.state ~= "done" and at.gtRow.state ~= "other"
    end,
    run = function(at) GT.RowMenu(at, false) end }
function GT.AddPadKey()
    if not J then return end
    if type(J.padKeys) ~= "table" then J.padKeys = {} end
    for _, e in ipairs(J.padKeys) do if e.gearTrail then return end end
    table.insert(J.padKeys, 1, padKey)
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
    tabBtn = MakeTab(row, "Gear Trail")
    tabBtn:SetPoint("LEFT", s, "RIGHT", 14, 0)
    tabBtn:SetScript("OnClick", function() if not active then Enter() end end)
    Pick(tabBtn, false)
    q:HookScript("OnClick", function()
        if switching then return end
        if active then Leave(true) end
        Pick(q, true)
    end)
    s:HookScript("OnClick", function() if active then Leave(false) end end)
    -- LB / RB: Spoken's two tabs, then Gear Trail.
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
    J.padTabsLabel = "Quests / Spoken / Gear Trail"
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
    tabBtn = MakeTab(row, "Gear Trail")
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
    J.padTabsLabel = "Quests / Gear Trail"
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
    standalone = CreateFrame("Frame", "GearTrailFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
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
    tinsert(UISpecialFrames, "GearTrailFrame")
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

-- Slash commands ----------------------------------------------------------------------

SLASH_GEARTRAIL1 = "/geartrail"
SLASH_GEARTRAIL2 = "/gtrail"
SlashCmdList.GEARTRAIL = function(text)
    text = string.lower(text or "")
    if text == "alerts" then
        local s = GT.Settings and GT.Settings() or {}
        s.rollAlert = not s.rollAlert
        GT.Say("Loot roll warning above the chat window: " .. (s.rollAlert and "on" or "off") .. ". The gold mark and the chat line stay on.")
        return
    end
    if text == "clear" then
        GT.Untrack()
        if C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
        GT.Say("Stopped tracking.")
        if page and page:IsShown() then Fill() end
        return
    elseif text == "reset" then
        CharDB().code = nil
        guide = nil
        if GT.DropsChanged then GT.DropsChanged() end
        GT.Say("This character's guide was removed. Paste a code to add one.")
        if page and page:IsShown() then Fill(); ShowImport(true) end
        return
    end
    if J and J.gtrBuilt then
        -- the quest log is on the world map in Daylight UI
        if not (WorldMapFrame and WorldMapFrame:IsShown()) then
            if ToggleWorldMap then ToggleWorldMap() end
        end
        C_Timer.After(0.1, function()
            if J:IsVisible() then Enter() else GT.Say("Open the quest log, then pick the Gear Trail tab.") end
        end)
    else
        local w = Standalone()
        w:SetShown(not w:IsShown())
    end
end

-- Events ------------------------------------------------------------------------------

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
