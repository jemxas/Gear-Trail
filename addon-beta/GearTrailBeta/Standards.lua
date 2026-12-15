-- Gear Trail (Beta): the pieces every one of our add-ons has (Add-on Build
-- Standards): a minimap button, a settings page under Options > AddOns with
-- tabs (General, Co-op, Display, Keybinds, About), the add-on check, and the
-- standard slash commands. The Gear Trail window keeps its own look (an agreed
-- exception); everything here uses the game's own fonts, colours and frames.

local ADDON, ns = ...
if ns.off then return end
local GT = ns.GT

local NAME = "Gear Trail (Beta)"
local BRAND = "|cff7fd1ff"          -- the add-on's colour, as in its chat lines
local ICON = "Interface\\Icons\\INV_Misc_Map_01"   -- a trail map: what Gear Trail does
local GOLD, WHITE, GREY, DIM = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.8, 0.8, 0.8 }, { 0.7, 0.7, 0.7 }
local GOOD, BAD = { 0.2, 1, 0.2 }, { 1, 0.25, 0.25 }

local function Meta(addon, field)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not get then return nil end
    local ok, v = pcall(get, addon, field)
    return ok and v or nil
end
local function Loaded(addon)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    local ok, v = pcall(f, addon)
    return ok and v and true or false
end
local VERSION = Meta(ADDON, "Version") or "?"

-- Add-ons Gear Trail works with. None is required: without one, only what
-- needs it switches off (no message), and the About tab shows it as missing.
local OPTIONAL = {
    { "Questie", "Quest giver spots for Track and Show on map" },
    { "DaylightUI", "Daylight UI's look and its quest log tab" },
    { "ForeverRoutes", "The Forever Routes arrow for Track" },
    { "TomTom", "The TomTom arrow for Track" },
    { "ForeverDungeonJournal", "Tags on guide items in the dungeon journal" },
    { "SpokenController", "The Spoken tab beside Quests" },
}

local function DB()
    GearTrailBetaDB = type(GearTrailBetaDB) == "table" and GearTrailBetaDB or {}
    local d = GearTrailBetaDB
    d.minimap = type(d.minimap) == "table" and d.minimap or { angle = 200, hide = false }
    return d
end

local function Refresh()
    if GT.RefreshWindow then pcall(GT.RefreshWindow) end
    if GT.RefreshPage then pcall(GT.RefreshPage) end
end

-- Minimap button -------------------------------------------------------------------
-- Round, the game's dark background, gold tracking ring and hover light.
-- Left-click opens the window, right-click the settings, drag moves it round
-- the minimap's edge (and it stays there).
local mini
local function PlaceMini()
    if not mini then return end
    local a = math.rad(DB().minimap.angle or 200)
    local r = (Minimap:GetWidth() or 140) / 2 + 6
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end
local function OpenSettings() end   -- set below

local function BuildMini()
    if mini or not Minimap then return end
    mini = CreateFrame("Button", "GearTrailBetaMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    local bg = mini:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background"); bg:SetSize(20, 20); bg:SetPoint("TOPLEFT", 7, -5)
    local icon = mini:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON); icon:SetSize(17, 17); icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    local ring = mini:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); ring:SetSize(53, 53); ring:SetPoint("TOPLEFT")
    mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    mini:SetScript("OnClick", function(_, button)
        if button == "RightButton" then OpenSettings() elseif GT.ToggleWindow then GT.ToggleWindow() end
    end)
    mini:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            DB().minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            PlaceMini()
        end)
    end)
    mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(BRAND .. NAME .. "|r")
        GameTooltip:AddLine("Left-click: open the Gear Trail window", 1, 1, 1)
        GameTooltip:AddLine("Right-click: open settings", 1, 1, 1)
        GameTooltip:AddLine("Drag: move around the minimap", 1, 1, 1)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PlaceMini()
end
local function ShowMini()
    BuildMini()
    if mini then mini:SetShown(not DB().minimap.hide) end
end
function GT.SetMinimapShown(on)
    DB().minimap.hide = not on
    ShowMini()
end

-- Settings page (Options > AddOns) -------------------------------------------------
local panel, category, tabs, pages = nil, nil, {}, {}
local TAB_ORDER = { "general", "coop", "display", "keybinds", "about" }
local TAB_NAME = { general = "General", coop = "Co-op", display = "Display", keybinds = "Keybinds", about = "About" }
local TAB_CONFIG = { general = "behavior", coop = "coop", display = "display" }

local function Font(parent, kind, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", kind)
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    fs:SetJustifyH("LEFT")
    return fs
end

local function ChoiceLabel(key, value)
    for _, c in ipairs((GT.CONFIG_CHOICES or {})[key] or {}) do
        if c[1] == value then return c[2] end
    end
    return tostring(value)
end
local function NextChoice(key)
    local list = (GT.CONFIG_CHOICES or {})[key] or {}
    local now = GT.Opt(key)
    for i, c in ipairs(list) do
        if c[1] == now then return (list[i % #list + 1] or c)[1] end
    end
    return list[1] and list[1][1]
end

-- One option: white label, grey one-line description, and a box or a button.
local function OptionRow(page, y, key, label, desc, kind, refresh)
    local ctl
    if kind == "choice" then
        ctl = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        ctl:SetSize(150, 22)
        ctl:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y)
        ctl:SetScript("OnClick", function() GT.SetOpt(key, NextChoice(key)); refresh(); Refresh() end)
        GT.ButtonTip(ctl, label, { "Left-click: switch to the next choice." })
        ctl.Sync = function() ctl:SetText(ChoiceLabel(key, GT.Opt(key))) end
    else
        ctl = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        ctl:SetSize(26, 26)
        ctl:SetPoint("TOPLEFT", page, "TOPLEFT", 12, y + 2)
        ctl:SetScript("OnClick", function(self) GT.SetOpt(key, self:GetChecked() and true or false); Refresh() end)
        ctl.Sync = function() ctl:SetChecked(GT.Opt(key) and true or false) end
    end
    local l = Font(page, "GameFontHighlight", WHITE)
    l:SetPoint("TOPLEFT", page, "TOPLEFT", kind == "choice" and 176 or 44, y - 1)
    l:SetText(label)
    local d = Font(page, "GameFontDisableSmall", GREY)
    d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
    d:SetPoint("RIGHT", page, "RIGHT", -16, 0)
    d:SetText(desc)
    return ctl
end

local function ResetButton(page, keys, after)
    local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    b:SetSize(140, 22)
    b:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -16, 12)
    b:SetText("Reset to defaults")
    b:SetScript("OnClick", function()
        for _, k in ipairs(keys) do GT.SetOpt(k, GT.OPT_DEFAULTS[k]) end
        if after then after() end
        page.Sync()
        Refresh()
    end)
    GT.ButtonTip(b, "Reset to defaults", { "Left-click: put this tab's settings back to their defaults." }, { "Other tabs and your guide code stay as they are." })
    return b
end

local function OptionsPage(page, sec, extra)
    local def = (GT.CONFIG or {})[sec]
    local ctls, keys = {}, {}
    local y = -8
    local function sync() for _, c in ipairs(ctls) do c.Sync() end end
    for _, row in ipairs(def and def.rows or {}) do
        ctls[#ctls + 1] = OptionRow(page, y, row[1], row[2], row[3], row[4], sync)
        keys[#keys + 1] = row[1]
        y = y - 44
    end
    if extra then y = extra(page, y, ctls) end
    page.Sync = sync
    ResetButton(page, keys, sec == "display" and function() GT.SetMinimapShown(true) end or nil)
end

-- Keybinds: a Set key / Clear row per action (the same ones as the game's Key
-- Bindings > AddOns). Keys the game or Windows keeps can't be picked.
local BIND = {
    { "GEARTRAILBETA_TOGGLE", "Open the Gear Trail window" },
    { "GEARTRAILBETA_FRIENDS", "Open the Friends page" },
    { "GEARTRAILBETA_GROUP", "Open the group's dungeon plan" },
}
local RESERVED = { ESCAPE = true, PRINTSCREEN = true, LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, LMETA = true, RMETA = true, UNKNOWN = true }
local catcher
local function KeyName(action)
    local k = GetBindingKey and GetBindingKey(action)
    return k and (GetBindingText and GetBindingText(k, "KEY_") or k) or "Not set"
end
local function SaveBinds()
    if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
end
local function KeybindsPage(page)
    local rows = {}
    local y = -8
    for _, b in ipairs(BIND) do
        local l = Font(page, "GameFontHighlight", WHITE); l:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y); l:SetText(b[2])
        local k = Font(page, "GameFontDisableSmall", GREY); k:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
        local set = CreateFrame("Button", nil, page, "UIPanelButtonTemplate"); set:SetSize(90, 22); set:SetText("Set key")
        set:SetPoint("TOPRIGHT", page, "TOPRIGHT", -112, y + 2)
        local clr = CreateFrame("Button", nil, page, "UIPanelButtonTemplate"); clr:SetSize(80, 22); clr:SetText("Clear")
        clr:SetPoint("LEFT", set, "RIGHT", 6, 0)
        GT.ButtonTip(set, "Set key", { "Left-click: then press the key you want." }, { "Escape cancels. Print Screen, movement keys and Shift, Ctrl or Alt on their own can't be used." })
        GT.ButtonTip(clr, "Clear", { "Left-click: remove this action's key." })
        set:SetScript("OnClick", function()
            if InCombatLockdown() then GT.Say("Keys can't be changed in a fight. Try again once it's over.") return end
            catcher = catcher or CreateFrame("Frame", nil, UIParent)
            catcher:EnableKeyboard(true)
            catcher:SetPropagateKeyboardInput(false)
            k:SetText("Press a key...")
            catcher:SetScript("OnKeyDown", function(self, key)
                self:EnableKeyboard(false); self:SetScript("OnKeyDown", nil)
                if key == "ESCAPE" then page.Sync() return end
                local action = GetBindingAction and GetBindingAction(key) or ""
                if RESERVED[key] or (type(action) == "string" and action:find("^MOVE") or action:find("^TURN") or action:find("^STRAFE")) then
                    GT.Say("That key can't be used for Gear Trail. Pick another.")
                    page.Sync()
                    return
                end
                local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
                local full = mods .. key
                local was = GetBindingAction and GetBindingAction(full) or ""
                if was ~= "" and was ~= b[1] then
                    local nameOf = _G["BINDING_NAME_" .. was] or was
                    GT.Say(full .. " used to " .. string.lower(nameOf) .. ". It now opens Gear Trail.")
                end
                local old = GetBindingKey and GetBindingKey(b[1])
                if old then SetBinding(old) end
                SetBinding(full, b[1])
                SaveBinds()
                page.Sync()
            end)
        end)
        clr:SetScript("OnClick", function()
            if InCombatLockdown() then GT.Say("Keys can't be changed in a fight. Try again once it's over.") return end
            local old = GetBindingKey and GetBindingKey(b[1])
            if old then SetBinding(old); SaveBinds() end
            page.Sync()
        end)
        rows[#rows + 1] = { k, b[1] }
        y = y - 48
    end
    local note = Font(page, "GameFontDisableSmall", DIM)
    note:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y - 4)
    note:SetText("The same actions are in the game's Key Bindings under AddOns.")
    page.Sync = function() for _, r in ipairs(rows) do r[1]:SetText(KeyName(r[2])) end end
end

local function AboutPage(page)
    local y = -8
    local function line(text, kind, color, x)
        local fs = Font(page, kind, color)
        fs:SetPoint("TOPLEFT", page, "TOPLEFT", x or 16, y)
        fs:SetPoint("RIGHT", page, "RIGHT", -16, 0)
        fs:SetText(text)
        y = y - (fs:GetStringHeight() or 14) - 6
        return fs
    end
    line("Version " .. VERSION .. " · by " .. (Meta(ADDON, "Author") or "Devlin"), "GameFontHighlight", WHITE)
    y = y - 6
    line("Works with (none needed)", "GameFontNormal", GOLD)
    local status = {}
    for _, a in ipairs(OPTIONAL) do
        -- Filled in later (so empty now): a fixed, roomier step between them.
        local fs = Font(page, "GameFontHighlightSmall", WHITE)
        fs:SetPoint("TOPLEFT", page, "TOPLEFT", 24, y)
        fs:SetPoint("RIGHT", page, "RIGHT", -16, 0)
        status[#status + 1] = { fs, a }
        y = y - 24
    end
    y = y - 6
    line("Slash commands", "GameFontNormal", GOLD)
    for _, c in ipairs({
        { "/gtbeta", "Paste a guide code (or open the Gear Trail tab)" },
        { "/gtbeta menu", "Open the Gear Trail window" },
        { "/gtbeta config", "Open settings" },
        { "/gtbeta minimap", "Show or hide the minimap button" },
        { "/gtbeta status", "Version and add-on check" },
        { "/gtbeta help", "List every command" },
    }) do
        line("|cffffd100" .. c[1] .. "|r  " .. c[2], "GameFontHighlightSmall", WHITE, 24)
    end
    page.Sync = function()
        for _, s in ipairs(status) do
            local a = s[2]
            if Loaded(a[1]) then
                s[1]:SetText(string.format("|cff33ff33found|r  %s %s  |cffcccccc%s|r", a[1], Meta(a[1], "Version") or "", a[2]))
            else
                s[1]:SetText(string.format("|cffff4040missing|r  %s  |cffcccccc%s (off without it)|r", a[1], a[2]))
            end
        end
    end
end

local function ShowTab(key)
    for k, p in pairs(pages) do p:SetShown(k == key) end
    for k, t in pairs(tabs) do
        if k == key then t:LockHighlight() else t:UnlockHighlight() end
    end
    if pages[key] and pages[key].Sync then pages[key].Sync() end
end

local function BuildPanel()
    if panel then return panel end
    panel = CreateFrame("Frame", "GearTrailBetaOptions", UIParent)
    panel.name = NAME
    panel:Hide()
    local title = Font(panel, "GameFontNormalLarge", GOLD)
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(NAME)
    local sub = Font(panel, "GameFontHighlightSmall", WHITE)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    sub:SetText("Follows your class guide's gear, tags it wherever it shows up, and plans it with your group.")
    local x = 16
    for _, key in ipairs(TAB_ORDER) do
        local t = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        t:SetSize(96, 24); t:SetText(TAB_NAME[key])
        t:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -64)
        t:SetScript("OnClick", function() ShowTab(key) end)
        x = x + 100
        tabs[key] = t
        local p = CreateFrame("Frame", nil, panel)
        p:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -96)
        p:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
        p:Hide()
        pages[key] = p
    end
    OptionsPage(pages.general, "behavior", function(page, y)
        local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        open:SetSize(200, 24); open:SetText("Open the Gear Trail window")
        open:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y - 4)
        open:SetScript("OnClick", function()
            if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
            if GT.ToggleWindow then GT.ToggleWindow(nil, true) end
        end)
        GT.ButtonTip(open, "Gear Trail window", { "Left-click: open the Gear Trail window." })
        return y - 34
    end)
    OptionsPage(pages.coop, "coop")
    OptionsPage(pages.display, "display", function(page, y, ctls)
        local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        cb:SetSize(26, 26); cb:SetPoint("TOPLEFT", page, "TOPLEFT", 12, y + 2)
        cb:SetScript("OnClick", function(self) GT.SetMinimapShown(self:GetChecked() and true or false) end)
        cb.Sync = function() cb:SetChecked(not DB().minimap.hide) end
        local l = Font(page, "GameFontHighlight", WHITE); l:SetPoint("TOPLEFT", page, "TOPLEFT", 44, y - 1); l:SetText("Minimap button")
        local d = Font(page, "GameFontDisableSmall", GREY); d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
        d:SetText("The round Gear Trail button on the edge of the minimap. Also /gtbeta minimap.")
        ctls[#ctls + 1] = cb
        return y - 44
    end)
    KeybindsPage(pages.keybinds)
    AboutPage(pages.about)
    panel:SetScript("OnShow", function() ShowTab(panel.tab or "general") end)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, NAME)
        if ok and cat then category = cat; pcall(Settings.RegisterAddOnCategory, cat) end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panel)
    end
    return panel
end

OpenSettings = function(tab)
    BuildPanel()
    panel.tab = tab or panel.tab or "general"
    if InCombatLockdown() then GT.Say("Settings open once the fight is over.") return end
    if Settings and Settings.OpenToCategory and category then
        local id = category.GetID and category:GetID() or category.ID
        pcall(Settings.OpenToCategory, id)
    elseif InterfaceOptionsFrame_OpenToCategory then
        pcall(InterfaceOptionsFrame_OpenToCategory, panel)
    end
    if panel:IsShown() then ShowTab(panel.tab) end
end
GT.OpenSettings = OpenSettings

-- Slash commands -------------------------------------------------------------------
local KNOWN = { [""] = true, alerts = true, partycheck = true, rewardcheck = true, tipcheck = true, pad = true, menu = true, window = true,
    friends = true, group = true, dungeons = true, quests = true, config = true, path = true, clear = true, reset = true,
    guide = true, list = true }
local HELP = {
    { "", "paste a guide code, or open the Gear Trail tab" },
    { " menu", "open the Gear Trail window" },
    { " friends / group / quests / path", "open that page of the window" },
    { " config", "open the window's settings" },
    { " guide / list", "show the guide, or the gear list" },
    { " minimap", "show or hide the minimap button" },
    { " status", "version and add-on check" },
    { " alerts", "turn the loot roll warning on or off" },
    { " clear", "stop tracking" },
    { " reset", "remove this character's guide" },
}
local function Status()
    local missing = {}
    for _, a in ipairs(OPTIONAL) do if not Loaded(a[1]) then missing[#missing + 1] = a[1] end end
    GT.Say("Version " .. VERSION .. ". Needs no other add-ons" .. (#missing > 0 and ("; not loaded: " .. table.concat(missing, ", ") .. " (only their extras are off).") or "; everything it works with is loaded."))
end
function GT.SlashStandard(text)
    if text == "status" then Status() return true end
    if text == "minimap" then
        local on = DB().minimap.hide
        GT.SetMinimapShown(on)
        GT.Say(on and "Minimap button shown." or "Minimap button hidden. /gtbeta minimap brings it back.")
        return true
    end
    if text == "settings" or text == "options" then OpenSettings() return true end
    if text == "help" or not KNOWN[text] then
        GT.Say("Commands:")
        for _, h in ipairs(HELP) do GT.Say("/gtbeta" .. h[1] .. " - " .. h[2]) end
        return true
    end
    return false
end

-- Start ------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    pcall(ShowMini)
    pcall(BuildPanel)
end)
