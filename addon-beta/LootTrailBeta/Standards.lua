-- Loot Trail (Beta): the pieces every one of our add-ons has (Add-on Build
-- Standards): a minimap button, a settings page under Options > AddOns with
-- tabs (General, Co-op, Display, Keybinds, About), the add-on check, and the
-- standard slash commands. The Loot Trail window keeps its own look (an agreed
-- exception); everything here uses the game's own fonts, colours and frames.

local ADDON, ns = ...
if ns.off then return end
local GT = ns.GT

local NAME = "Loot Trail (Beta)"
local BRAND = "|cff7fd1ff"          -- the add-on's colour, as in its chat lines
local ICON = "Interface\\AddOns\\LootTrailBeta\\Media\\IconSmall"   -- the Loot Trail badge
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

-- Add-ons Loot Trail works with. None is required: without one, only what
-- needs it switches off (no message), and the About tab shows it as missing.
local OPTIONAL = {
    { "Questie", "Quest giver spots for Track and Show on map" },
    { "DaylightUI", "Daylight UI's look and its quest log tab" },
    { "ForeverDungeonJournal", "Dungeon Journal's maps, boss spots and portraits for the Current run map" },
    { "ForeverRoutes", "The Forever Routes arrow for Track" },
    { "TomTom", "The TomTom arrow for Track" },
    { "ForeverDungeonJournal", "Tags on guide items in the dungeon journal" },
    { "SpokenController", "The Spoken tab beside Quests" },
}

local function DB()
    LootTrailBetaDB = type(LootTrailBetaDB) == "table" and LootTrailBetaDB or {}
    local d = LootTrailBetaDB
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
    mini = CreateFrame("Button", "LootTrailBetaMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    local bg = mini:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background"); bg:SetSize(20, 20); bg:SetPoint("TOPLEFT", 7, -5)
    local icon = mini:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON); icon:SetSize(20, 20); icon:SetPoint("TOPLEFT", 6, -5)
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
        GameTooltip:AddLine("Left-click: open the Loot Trail window", 1, 1, 1)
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

-- Keybinds: each action (the same ones as the game's Key Bindings > AddOns) can have
-- one keyboard key and one controller button. Both the Options page and the window's
-- Config > Keybinds use these helpers. Keys the game or Windows keeps can't be picked.
local BIND = {
    { "LOOTTRAILBETA_TOGGLE", "Open or close the Loot Trail window" },
    { "LOOTTRAILBETA_PATH", "Open My Loot Trail Path" },
    { "LOOTTRAILBETA_GUIDE", "Open the Guide" },
    { "LOOTTRAILBETA_FRIENDS", "Open Friends" },
    { "LOOTTRAILBETA_GROUP", "Open Dungeons (Current group)" },
    { "LOOTTRAILBETA_QUESTS", "Open Quests (Current group)" },
    { "LOOTTRAILBETA_CONFIG", "Open Config" },
}
GT.BINDS = BIND
local RESERVED = { ESCAPE = true, PRINTSCREEN = true, UNKNOWN = true }
local MODKEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true }
local CATCH_TIME = 8

local function IsPad(key) return string.find(key or "", "PAD", 1, true) ~= nil end
-- The controller buttons the game uses as Shift / Ctrl / Alt (its controller settings):
-- pressing one alone waits for the button that goes with it.
local function PadModifier(button)
    if not GetCVar then return false end
    for _, cv in ipairs({ "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt" }) do
        local ok, v = pcall(GetCVar, cv)
        if ok and v == button then return true end
    end
    return false
end
local function SaveBinds()
    if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
end
-- This action's keyboard key and controller button (either can be nil).
local function Keys(action)
    local kb, pad
    if GetBindingKey then
        for _, k in ipairs({ GetBindingKey(action) }) do
            if IsPad(k) then pad = pad or k else kb = kb or k end
        end
    end
    return kb, pad
end
local function Pretty(k) return k and (GetBindingText and GetBindingText(k, "KEY_") or k) or nil end

-- Controller combos of 2 or 3 buttons (hold the first ones, press the last). The game's bindings
-- can't do these, so Loot Trail watches the controller itself. Saved as "HOLD+PRESS" or "HOLD+HOLD+PRESS".
local function Combos()
    LootTrailBetaDB = LootTrailBetaDB or {}
    LootTrailBetaDB.combos = LootTrailBetaDB.combos or {}
    return LootTrailBetaDB.combos
end
-- The buttons of a combo in order: the held ones first, the pressed one last.
local function ComboParts(c)
    if not c then return nil end
    local out = {}
    for b in string.gmatch(c, "[^+]+") do out[#out + 1] = b end
    if #out < 2 then return nil end
    return out
end
local function PrettyCombo(c)
    local parts = ComboParts(c)
    if not parts then return nil end
    local names = {}
    for i, b in ipairs(parts) do names[i] = Pretty(b) end
    return table.concat(names, " + ")
end
GT.Combos = Combos

function GT.BindText(action)
    local kb, pad = Keys(action)
    local ctl = PrettyCombo(Combos()[action]) or Pretty(pad)
    return "Key: " .. (Pretty(kb) or "not set") .. "   ·   Controller: " .. (ctl or "not set")
end
function GT.ClearBind(action)
    if InCombatLockdown and InCombatLockdown() then GT.Say("Keys can't be changed in a fight. Try again once it's over.") return end
    local kb, pad = Keys(action)
    if kb then SetBinding(kb) end
    if pad then SetBinding(pad) end
    Combos()[action] = nil
    SaveBinds()
end

-- Is this controller button held right now? (The game's controller state, when it has it.)
local padIndex, padBase
local function PadState()
    local G = C_GamePad
    if not (G and G.GetDeviceMappedState and G.GetActiveDeviceID) then return nil end
    local okId, id = pcall(G.GetActiveDeviceID)
    if not okId or not id then return nil end
    local ok, st = pcall(G.GetDeviceMappedState, id)
    if not ok or type(st) ~= "table" or type(st.buttons) ~= "table" then return nil end
    if not padIndex and G.ButtonIndexToBinding then
        padIndex = {}
        local ok0, b0 = pcall(G.ButtonIndexToBinding, 0)
        padBase = (ok0 and b0) and 0 or 1
        for i = 1, #st.buttons do
            local okb, name = pcall(G.ButtonIndexToBinding, i - 1 + padBase)
            if okb and name then padIndex[i] = name end
        end
    end
    if not padIndex then return nil end
    local down = {}
    for i, on in ipairs(st.buttons) do if on and padIndex[i] then down[padIndex[i]] = true end end
    return down
end
GT.PadState = PadState
GT.CanCombo = function() return PadState() ~= nil end

-- Catching the next key (kind "key") or controller button (kind "pad").
local catcher, catching, caughtAt = nil, nil, 0
local function Mods()
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
end
local function StopCatch()
    catching = nil
    if catcher then
        catcher:EnableKeyboard(false)
        if catcher.EnableGamePadButton then pcall(catcher.EnableGamePadButton, catcher, false) end
        catcher:SetScript("OnUpdate", nil)
    end
end
local function Finish(full)
    local c = catching
    StopCatch()
    caughtAt = GetTime and GetTime() or 0
    local action = c.action
    local was = GetBindingAction and GetBindingAction(full) or ""
    if was ~= "" and was ~= action then
        local nameOf = _G["BINDING_NAME_" .. was] or was
        GT.Say(Pretty(full) .. " used to " .. string.lower(nameOf) .. ". It now does this Loot Trail action.")
    end
    local kb, pad = Keys(action)
    local old = (c.kind == "pad") and pad or kb
    if old and old ~= full then SetBinding(old) end
    SetBinding(full, action)
    if c.kind == "pad" then Combos()[action] = nil end
    SaveBinds()
    if c.done then pcall(c.done) end
end
-- A combo picked: it replaces the action's single controller button.
local function FinishCombo(chain)
    local c = catching
    StopCatch()
    caughtAt = GetTime and GetTime() or 0
    local action = c.action
    local combo = table.concat(chain, "+")
    local press = chain[#chain]
    for a, v in pairs(Combos()) do
        if v == combo and a ~= action then
            Combos()[a] = nil
            GT.Say(PrettyCombo(v) .. " used to " .. string.lower(_G["BINDING_NAME_" .. a] or a) .. ". It now does this action.")
        end
    end
    local _, pad = Keys(action)
    if pad then SetBinding(pad) end
    Combos()[action] = combo
    SaveBinds()
    local own = GetBindingAction and GetBindingAction(press) or ""
    if own ~= "" then
        GT.Say("Note: in a fight, " .. Pretty(press) .. " still does its own thing too (" .. string.lower(_G["BINDING_NAME_" .. own] or own) .. ") when you use this combo. Out of a fight, the combo takes it over.")
    end
    if not PadState() and not GT.TestPad then
        GT.Say("This game client doesn't let add-ons read the controller, so the combo may not work. A single button, or a button with your Shift / Ctrl trigger, always works.")
    end
    if c.done then pcall(c.done) end
end
local function Cancel(say)
    local c = catching
    StopCatch()
    caughtAt = GetTime and GetTime() or 0
    if say then GT.Say(say) end
    if c and c.done then pcall(c.done) end
end
-- A key press while catching.
local function OnKey(key)
    if not catching then return end
    if key == "ESCAPE" then Cancel() return end
    if MODKEYS[key] then return end                -- wait for the key that goes with it
    if catching.kind ~= "key" then return end
    local action = GetBindingAction and GetBindingAction(key) or ""
    if RESERVED[key] or (type(action) == "string" and (action:find("^MOVE") or action:find("^TURN") or action:find("^STRAFE"))) then
        Cancel("That key can't be used for Loot Trail. Pick another.")
        return
    end
    Finish(Mods() .. key)
end
-- A controller press while catching.
-- Buttons pressed while the earlier ones are still held build a combo (up to three:
-- hold the first, or first two, and press the last). It's set when you let go of them
-- all, or right away on the third. One button alone is a single button. The game's
-- Shift / Ctrl / Alt button makes a normal game binding with the next button instead.
local MAX_COMBO = 3
local function Held(button)
    local st = PadState()
    if st then return st[button] and true or false end
    return catching and catching.held[button] or false
end
function GT.CatchPad(button)
    if not catching or catching.kind ~= "pad" then return false end
    if (GetTime and GetTime() or 0) - catching.at < 0.2 then return true end   -- the press that started it
    if PadModifier(button) then return true end   -- the game's Shift / Ctrl / Alt button: wait for the next
    catching.held[button] = true
    local chain = catching.chain
    for _, b in ipairs(chain) do if b == button then return true end end
    chain[#chain + 1] = button
    if #chain >= MAX_COMBO then FinishCombo(chain) end
    return true
end
function GT.CatchPadUp(button)
    if not catching or catching.kind ~= "pad" then return false end
    catching.held[button] = nil
    return true
end
-- True while waiting for a key or button, and for a moment after (so that press does nothing else).
function GT.CatchingBind()
    if catching then return true end
    return (GetTime and GetTime() or 0) - caughtAt < 0.25
end
function GT.CatchBind(action, kind, done)
    if InCombatLockdown and InCombatLockdown() then GT.Say("Keys can't be changed in a fight. Try again once it's over.") return false end
    if catching then Cancel() end
    catcher = catcher or CreateFrame("Frame", nil, UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catching = { action = action, kind = kind, done = done, at = GetTime and GetTime() or 0, held = {}, chain = {} }
    catcher:EnableKeyboard(true)
    if catcher.SetPropagateKeyboardInput then catcher:SetPropagateKeyboardInput(false) end
    catcher:SetScript("OnKeyDown", function(_, key) OnKey(key) end)
    if kind == "pad" and catcher.EnableGamePadButton then
        pcall(catcher.EnableGamePadButton, catcher, true)
        catcher:SetScript("OnGamePadButtonDown", function(_, button) GT.CatchPad(button) end)
        catcher:SetScript("OnGamePadButtonUp", function(_, button) GT.CatchPadUp(button) end)
    end
    catcher:SetScript("OnUpdate", function()
        if not catching then return end
        -- Let go of everything: one button is a single button, more is a combo.
        local chain = catching.chain
        if #chain > 0 then
            local any = false
            for _, b in ipairs(chain) do if Held(b) then any = true end end
            if not any then
                if #chain == 1 then Finish(Mods() .. chain[1]) else FinishCombo(chain) end
            end
            return
        end
        -- Nothing pressed for a while: give up.
        if (GetTime and GetTime() or 0) - catching.at > CATCH_TIME then Cancel("No key picked. Nothing changed.") end
    end)
    return true
end
function GT.BindBusy() return catching ~= nil end

-- Watching for combos: hold the first button, then press the second.
local ACTION_PAGE = { LOOTTRAILBETA_TOGGLE = false, LOOTTRAILBETA_PATH = "path", LOOTTRAILBETA_GUIDE = "guide",
    LOOTTRAILBETA_FRIENDS = "friends", LOOTTRAILBETA_GROUP = "dungeons", LOOTTRAILBETA_QUESTS = "quests",
    LOOTTRAILBETA_CONFIG = "config" }
local wasDown = {}
-- While the first button(s) of a combo are held, its last button is taken over so it
-- does nothing else: a hidden do-nothing button gets it (an override binding). Let go
-- and the button is back to normal. Bindings can't change in a fight, so in combat the
-- last button still does its own job too (overrides are dropped as the fight starts).
local sink = CreateFrame("Button", "LootTrailBetaComboSink", UIParent)
sink:Hide()
local owner = CreateFrame("Frame")
local applied = {}      -- button -> true while taken over
local function SameSet(a, b)
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end
local function ApplyOverrides(want)
    if SameSet(applied, want) then return end
    if not (SetOverrideBindingClick and ClearOverrideBindings) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    for b in pairs(want) do SetOverrideBindingClick(owner, true, b, "LootTrailBetaComboSink") end
    applied = want
end
GT.ComboOverrides = function() return applied end
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:SetScript("OnEvent", function()
    -- A fight is starting: give every button back (still allowed during this event).
    if ClearOverrideBindings then ClearOverrideBindings(owner) end
    applied = {}
end)

function GT.ComboTick(down)
    down = down or PadState()
    if not down then return end
    if catching then ApplyOverrides({}); wasDown = down return end
    local want = {}
    for action, c in pairs(Combos()) do
        local parts = ComboParts(c)
        if parts then
            local p = parts[#parts]
            local holding = true
            for i = 1, #parts - 1 do if not down[parts[i]] then holding = false end end
            if holding then want[p] = true end
            if holding and down[p] and not wasDown[p] then
                local page = ACTION_PAGE[action]
                if page ~= nil and LootTrailBeta_Toggle then LootTrailBeta_Toggle(page or nil) end
            end
        end
    end
    -- Keep the last button taken over until it's let go, even if the held ones go first.
    for b in pairs(applied) do if down[b] then want[b] = true end end
    ApplyOverrides(want)
    wasDown = down
end
do
    local w = CreateFrame("Frame")
    w:SetScript("OnUpdate", function()
        if next(Combos()) or next(applied) then pcall(GT.ComboTick) end
    end)
end
GT.CancelBind = function() if catching then Cancel() end end

local function KeybindsPage(page)
    local rows = {}
    local y = -8
    local sync
    for _, b in ipairs(BIND) do
        local l = Font(page, "GameFontHighlight", WHITE); l:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y); l:SetText(b[2])
        local k = Font(page, "GameFontDisableSmall", GREY); k:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
        local set = CreateFrame("Button", nil, page, "UIPanelButtonTemplate"); set:SetSize(80, 22); set:SetText("Set key")
        set:SetPoint("TOPRIGHT", page, "TOPRIGHT", -188, y + 2)
        local pad = CreateFrame("Button", nil, page, "UIPanelButtonTemplate"); pad:SetSize(96, 22); pad:SetText("Set button")
        pad:SetPoint("LEFT", set, "RIGHT", 6, 0)
        local clr = CreateFrame("Button", nil, page, "UIPanelButtonTemplate"); clr:SetSize(70, 22); clr:SetText("Clear")
        clr:SetPoint("LEFT", pad, "RIGHT", 6, 0)
        GT.ButtonTip(set, "Set key", { "Left-click: then press the keyboard key you want." }, { "Hold Shift, Ctrl or Alt with it for a combo. Escape cancels." })
        GT.ButtonTip(pad, "Set button", { "Left-click: then press the controller button you want." }, { "For a combo, hold one button and press another (like LB + Y, or LB + RB + Y). Escape, or waiting 8 seconds, cancels." })
        GT.ButtonTip(clr, "Clear", { "Left-click: remove this action's key and button." })
        set:SetScript("OnClick", function()
            if GT.CatchBind(b[1], "key", function() sync() end) then k:SetText("Press a key...") end
        end)
        pad:SetScript("OnClick", function()
            if GT.CatchBind(b[1], "pad", function() sync() end) then k:SetText("Press a button, or hold one or two and press another for a combo...") end
        end)
        clr:SetScript("OnClick", function() GT.ClearBind(b[1]); sync() end)
        rows[#rows + 1] = { k, b[1] }
        y = y - 48
    end
    local note = Font(page, "GameFontDisableSmall", DIM)
    note:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y - 4)
    note:SetText("The same actions are in the game's Key Bindings under AddOns, and in the Loot Trail window under Config > Keybinds.")
    sync = function()
        for _, r in ipairs(rows) do r[1]:SetText(GT.BindText(r[2])) end
        if GT.RefreshWindow then pcall(GT.RefreshWindow) end
    end
    page.Sync = sync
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
        { "/ltbeta", "Paste a guide code (or open the Loot Trail tab)" },
        { "/ltbeta menu", "Open the Loot Trail window" },
        { "/ltbeta config", "Open settings" },
        { "/ltbeta minimap", "Show or hide the minimap button" },
        { "/ltbeta status", "Version and add-on check" },
        { "/ltbeta help", "List every command" },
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
    panel = CreateFrame("Frame", "LootTrailBetaOptions", UIParent)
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
        open:SetSize(200, 24); open:SetText("Open the Loot Trail window")
        open:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y - 4)
        open:SetScript("OnClick", function()
            if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
            if GT.ToggleWindow then GT.ToggleWindow(nil, true) end
        end)
        GT.ButtonTip(open, "Loot Trail window", { "Left-click: open the Loot Trail window." })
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
        d:SetText("The round Loot Trail button on the edge of the minimap. Also /ltbeta minimap.")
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
local KNOWN = { [""] = true, fonttest = true, alerts = true, partycheck = true, checkgroup = true, sync = true, runcheck = true, mapcheck = true, dungeonmap = true, resetrun = true, blocked = true, rewardcheck = true, tipcheck = true, pad = true, menu = true, window = true,
    friends = true, group = true, dungeons = true, quests = true, config = true, path = true, clear = true, reset = true,
    guide = true, list = true, sounds = true, talentcheck = true, crafting = true }
local HELP = {
    { "", "paste a guide code, or open the Loot Trail tab" },
    { " menu", "open the Loot Trail window" },
    { " friends / group / quests / path / crafting", "open that page of the window" },
    { " sounds", "play the milestone complete sounds, to pick one in Config" },
    { " talentcheck", "say which talent your guide wants next" },
    { " config", "open the window's settings" },
    { " guide / list", "show the guide, or the gear list" },
    { " minimap", "show or hide the minimap button" },
    { " dungeonmap", "open the dungeon mini map (inside a dungeon)" },
    { " sync", "ask your group for their guides right now (same as the Sync button)" },
    { " resetrun", "clear the bosses marked done this run" },
    { " blocked", "show what the game blocked Loot Trail from, if anything" },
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
        GT.Say(on and "Minimap button shown." or "Minimap button hidden. /ltbeta minimap brings it back.")
        return true
    end
    if text == "settings" or text == "options" then OpenSettings() return true end
    if text == "help" or not (KNOWN[text] or text:match("^mapcheck ")) then
        GT.Say("Commands:")
        for _, h in ipairs(HELP) do GT.Say("/ltbeta" .. h[1] .. " - " .. h[2]) end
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

-- When the game blocks Loot Trail ------------------------------------------------------
-- "LootTrailBeta has been blocked from an action only available to the Blizzard UI":
-- the game doesn't say which action in that box, but it tells add-ons. Loot Trail
-- says it in chat and keeps the last ten (with what you were doing) for /ltbeta blocked.
local blockWatch = CreateFrame("Frame")
blockWatch:RegisterEvent("ADDON_ACTION_BLOCKED")
blockWatch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blockWatch:SetScript("OnEvent", function(_, event, who, func)
    if who ~= ADDON then return end
    LootTrailBetaDB = LootTrailBetaDB or {}
    LootTrailBetaDB.blocked = LootTrailBetaDB.blocked or {}
    local list = LootTrailBetaDB.blocked
    local inside = GT.InstanceName and GT.InstanceName() or nil
    local logOpen = (QuestMapFrame and QuestMapFrame.IsVisible and QuestMapFrame:IsVisible()) and true or false
    local winOpen = GT.WindowFrame and GT.WindowFrame() and GT.WindowFrame():IsShown() or false
    local mini = GT.MiniMapFrame and GT.MiniMapFrame() and GT.MiniMapFrame():IsShown() or false
    local ask = GT.MiniAskFrame and GT.MiniAskFrame() and GT.MiniAskFrame():IsShown() or false
    table.insert(list, 1, {
        when = date and date("%Y-%m-%d %H:%M:%S") or "",
        kind = event == "ADDON_ACTION_FORBIDDEN" and "forbidden" or "blocked in combat",
        func = tostring(func),
        combat = InCombatLockdown and InCombatLockdown() or false,
        inside = inside, questLog = logOpen, window = winOpen, miniMap = mini, miniAsk = ask,
    })
    while #list > 10 do table.remove(list) end
    GT.Say("The game blocked Loot Trail from: " .. tostring(func) .. " (" .. list[1].kind .. "). Type /ltbeta blocked to see it again.")
end)
function GT.BlockedReport()
    local list = LootTrailBetaDB and LootTrailBetaDB.blocked or {}
    if #list == 0 then GT.Say("Nothing blocked yet.") return end
    for i, b in ipairs(list) do
        if i > 5 then break end
        GT.Say(string.format("%s: %s (%s)%s%s%s%s%s", b.when or "?", b.func or "?", b.kind or "?",
            b.combat and ", in combat" or "", b.inside and (", in " .. b.inside) or "",
            b.questLog and ", quest log open" or "", b.window and ", window open" or "",
            (b.miniMap or b.miniAsk) and ", mini map up" or ""))
    end
end
