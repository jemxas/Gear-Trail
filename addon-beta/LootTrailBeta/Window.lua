-- Loot Trail (Beta): the Loot Trail window.
--
--   Main                          Config
--   My Loot Trail Path            Display / Behavior / Co-op, Reset to default
--     Friends
--   Guide
--   Current group
--     Dungeons
--     Quests
--
-- It has a look of its own (the mockup's): dark panels, gold for what's picked,
-- Barlow fonts (in Media, under the SIL Open Font License). It looks the same
-- with or without Daylight UI.
-- Opens with /ltbeta menu, the Window button on the Loot Trail tab, the add-on
-- menu by the minimap, a data broker launcher, or a key you bind
-- (Key Bindings > AddOns, unset to start with; a controller combo works there too).
--
-- Controller (gamepad mode): the D-pad moves, A picks, B closes, LB / RB switch
-- pages, Y invites the friend you're on. The hint bar along the bottom only
-- shows in gamepad mode.

local ADDON, ns = ...
if ns.off then return end
local GT = ns.GT

local W, H = 1240, 780         -- the mockup's shape; scaled down to fit smaller screens
local HEAD_H, TABS_H = 56, 36  -- the title bar, and the Main / Config row under it
local SIDE = 170               -- sidebar width
local CX, CY = SIDE + 18, -(HEAD_H + TABS_H + 14)  -- where the pages start
local CW = W - CX - 18
local CH = H - (HEAD_H + TABS_H + 14) - 34 - 12

local win, side, sideBtns, topTabs, hint, focusBox
local panes, current, mainPane = {}, nil, "path"
local nav, navAt = {}, 0
local Refresh
local SetHints, SetSubtitle  -- the hint bar and the line under the title (made with the window)

-- Look -------------------------------------------------------------------------------------

-- The window's own palette: the quest log's browns. Three areas: a lighter
-- brown title and tab bar, a dark greyish-brown sidebar, and a lighter brown
-- page with a parchment texture. Cards on the page are a deep brown, a little
-- see-through so the parchment shows at the edges.
local C = {
    bg = { 0.165, 0.13, 0.094 }, panel = { 0.118, 0.09, 0.066, 0.9 }, side = { 0.125, 0.11, 0.094 },
    top = { 0.247, 0.184, 0.122 }, page = { 0.678, 0.557, 0.392 },
    line = { 0.369, 0.29, 0.196 }, gold = { 0.949, 0.722, 0.322 }, ink = { 0.957, 0.925, 0.871 },
    label = { 0.80, 0.72, 0.58 }, off = { 0.60, 0.53, 0.43 }, pickBg = { 0.235, 0.176, 0.114 },
    pickEdge = { 0.53, 0.42, 0.27 }, dark = { 0.086, 0.07, 0.055 }, none = { 0, 0, 0, 0 },
    good = { 0.55, 0.85, 0.55 }, bad = { 0.93, 0.5, 0.44 }, redBg = { 0.227, 0.102, 0.071 }, redEdge = { 0.627, 0.29, 0.188 },
    white = { 1, 1, 1 },
}
-- The parchment's tint over the texture (the page's lighter brown).
local PAGE_TINT = { 0.80, 0.68, 0.52 }
-- Text right on the parchment: the quest log's own inks (black titles, dark
-- brown text), from the game when it has them.
local PAPER_TITLE, PAPER_TEXT = { 0, 0, 0 }, { 0.18, 0.12, 0.06 }
if type(GetMaterialTextColors) == "function" then
    local ok, t, h = pcall(GetMaterialTextColors, "Parchment")
    if ok and type(t) == "table" and type(h) == "table" and t[1] then PAPER_TEXT, PAPER_TITLE = t, h end
end
local PALETTE = { GOOD = C.good, WARN = C.gold, OFF = C.off, LABEL = C.label, INK = C.ink, BAD = C.bad }
-- Always the window's own look (kept as a function so the look code reads the same everywhere).
local function API() return true end
local function Ink(name, fallback)
    local c = PALETTE[name] or fallback
    return c[1], c[2], c[3]
end
local GOOD, WARN, OFF, LABEL = C.good, C.gold, C.off, C.label
local function Hex(name, fb)
    local r, g, b = Ink(name, fb)
    return string.format("|cff%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- Fonts: Barlow Condensed for titles and tabs, Barlow Semi Condensed for the rest.
local MEDIA = "Interface\\AddOns\\" .. (ADDON or "LootTrailBeta") .. "\\Media\\"
local FONT_SPEC = {
    title = { "BarlowCondensed-Bold.ttf", 22 }, tab = { "BarlowCondensed-SemiBold.ttf", 16 },
    head = { "BarlowSemiCondensed-SemiBold.ttf", 14 }, body = { "BarlowSemiCondensed-Medium.ttf", 14 },
    small = { "BarlowSemiCondensed-Medium.ttf", 12 }, dim = { "BarlowSemiCondensed-Medium.ttf", 12 },
    big = { "BarlowCondensed-Bold.ttf", 18 }, huge = { "BarlowCondensed-Bold.ttf", 34 },
    tiny = { "BarlowSemiCondensed-Medium.ttf", 11 }, smallBold = { "BarlowSemiCondensed-SemiBold.ttf", 12 },
}
local FONT_COLOR = { title = C.white, tab = C.label, head = C.ink, body = C.ink, small = C.label, dim = C.off, big = C.white,
    huge = C.white, tiny = C.off, smallBold = C.ink }
local fonts = {}
local function Font(kind)
    kind = FONT_SPEC[kind] and kind or "body"
    if fonts[kind] ~= nil then return fonts[kind] end
    fonts[kind] = false
    if type(CreateFont) == "function" then
        local f = CreateFont("LootTrailBetaFont_" .. kind)
        local spec = FONT_SPEC[kind]
        local ok, res = pcall(f.SetFont, f, MEDIA .. spec[1], spec[2], "")
        if not ok or res == false then
            pcall(f.SetFont, f, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", spec[2] - 2, "")
        end
        fonts[kind] = f
    end
    return fonts[kind]
end

-- Barlow only has Latin letters. Text with other letters (a Cyrillic player name,
-- say) is drawn in one of the game's fonts that has them, same size, instead of
-- showing empty boxes.
local CYR_FONT = "Fonts\\FRIZQT___CYR.TTF"
local wide = {}
-- Game fonts to try for each alphabet (Script below), first one the game has wins.
wide.FONTS = {   -- in the wide table: Window.lua is at Lua's 200-local limit
    C = { CYR_FONT },                                                     -- Cyrillic
    K = { "Fonts\\2002.TTF", "Fonts\\2002B.TTF" },                        -- Korean
    H = { "Fonts\\ARKai_T.ttf", "Fonts\\ARHei.ttf", "Fonts\\bLEI00D.ttf", "Fonts\\bHEI01B.TTF" },  -- Chinese
    O = { "Fonts\\2002.TTF", "Fonts\\ARKai_T.ttf" },
}
local function WideFont(kind, script)
    kind = FONT_SPEC[kind] and kind or "body"
    script = wide.FONTS[script] and script or "O"
    local key = kind .. script
    if wide[key] ~= nil then return wide[key] end
    wide[key] = false
    if type(CreateFont) == "function" then
        local f = CreateFont("LootTrailBetaFontWide_" .. key)
        local size = FONT_SPEC[kind][2] - 1
        local ok, res = false, false
        local tries = wide.FONTS[script]
        for _, file in ipairs(tries) do
            ok, res = pcall(f.SetFont, f, file, size, "")
            if ok and res ~= false and (not f.GetFont or f:GetFont()) then break end
            ok = false
        end
        if not ok then pcall(f.SetFont, f, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "") end
        wide[key] = f
    end
    return wide[key]
end
-- "C" for Cyrillic (UTF-8 lead bytes D0-D4), "O" for other non-Latin scripts
-- (lead bytes D5 and up, except E2: dashes, quotes and symbols, which Barlow has),
-- nil when Barlow can draw it all.
local function Script(s)
    if type(s) ~= "string" or (issecretvalue and issecretvalue(s)) then return nil end
    if string.find(s, "[\208-\212][\128-\191]") then return "C" end
    -- Chinese characters (U+4E00-9FFF: lead bytes E4-E9), then Korean Hangul (EA-ED).
    if string.find(s, "[\228-\233][\128-\191][\128-\191]") then return "H" end
    if string.find(s, "[\234-\237][\128-\191][\128-\191]") then return "K" end
    if string.find(s, "[\213-\225\227-\244]") then return "O" end
    return nil
end
GT.TextScript = Script

-- kind: "title", "tab", "head", "body", "small", "dim", "big"
local function Txt(parent, kind, width)
    local t = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local f = Font(kind)
    if f and t.SetFontObject then t:SetFontObject(f) end
    -- Swap to a font with the letters the text needs, and back for Latin text.
    if f and t.SetFontObject and t.SetText then
        local setText, on = t.SetText, nil
        t.SetText = function(self, text, ...)
            local want = Script(text)
            if want == "C" then text = string.gsub(text, "\194\183", "-") end
            if want ~= on then
                local wf = want and WideFont(kind, want) or f
                local r, g, b, a = self:GetTextColor()
                if wf then pcall(self.SetFontObject, self, wf) end
                if r then self:SetTextColor(r, g, b, a) end
                on = want
            end
            return setText(self, text, ...)
        end
    end
    local c = FONT_COLOR[kind or "body"] or C.ink
    t:SetTextColor(c[1], c[2], c[3])
    t:SetJustifyH("LEFT")
    if width then
        t:SetWidth(width)
        if t.SetWordWrap then t:SetWordWrap(false) end   -- long names end in "..."
    end
    return t
end

-- /ltbeta fonttest: a small box showing names in the window's own text style,
-- to check that Cyrillic and other letters draw (not empty boxes).
function GT.FontTest()
    local f = _G.LootTrailBetaFontTest
    if not f then
        f = CreateFrame("Frame", "LootTrailBetaFontTest", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(420, 262)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            f:SetBackdropColor(0.08, 0.07, 0.06, 0.96); f:SetBackdropBorderColor(0.78, 0.62, 0.32, 1)
        end
        local rows = {
            { "head", "Loot Trail font test" },
            { "body", "Jemxas  (English, Barlow)" },
            { "body", "Кайсвуд  (Russian / Cyrillic)" },
            { "body", "Пашатвистер · Ёлка · Щит  (more Cyrillic)" },
            { "body", "Zoë · Ångström  (accents, Barlow)" },
            { "body", "김철수 · 이영희  (Korean)" },
            { "body", "小明 · 王伟  (Chinese)" },
            { "small", "Every line should show real letters. Empty boxes or ? mean that alphabet isn't drawing." },
        }
        local y = -14
        for _, r in ipairs(rows) do
            local t = Txt(f, r[1], 390)
            t:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
            t:SetText(r[2])
            y = y - ((r[1] == "small") and 34 or 26)
        end
        local close = CreateFrame("Button", "LootTrailBetaFontTestClose", f, "UIPanelButtonTemplate")
        close:SetSize(80, 22); close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
        close:SetText("Close"); close:SetScript("OnClick", function() f:Hide() end)
        if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "LootTrailBetaFontTest") end
    end
    f:Show()
    return f
end

-- A box with a background and a 1 px edge. f.Paint(bg, edge, noBottom) colours it.
local function Box(f, thick)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local e = {}
    for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
        { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetPoint(pts[1], f, pts[1]); t:SetPoint(pts[2], f, pts[2])
        if pts[3] == "h" then t:SetHeight(thick or 1) else t:SetWidth(thick or 1) end
        e[i] = t
    end
    function f.Paint(bgc, edge, noBottom)
        bg:SetColorTexture(bgc[1], bgc[2], bgc[3], bgc[4] or 1)
        for i, t in ipairs(e) do
            t:SetColorTexture(edge[1], edge[2], edge[3], edge[4] or 1)
            t:SetShown(not (noBottom and i == 2))
        end
    end
    return f
end

-- A plain button: dark, with a thin edge. kind "danger" is the red Reset look.
local function Btn(parent, label, w, h, kind)
    local b = Box(CreateFrame("Button", nil, parent))
    b:SetSize(w or 80, h or 24)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
    local fs = Txt(b, "head"); fs:SetPoint("CENTER", b, "CENTER", 0, 0); fs:SetJustifyH("CENTER")
    if b.SetFontString then b:SetFontString(fs) end
    b.label = fs
    if kind == "danger" then
        b.Paint(C.redBg, C.redEdge); fs:SetTextColor(1, 0.69, 0.6)
    else
        b.Paint(C.dark, C.line)
    end
    b:SetText(label)
    return b
end

-- A list row (dungeons, quests, friends): a card that turns gold-edged when picked.
local function Flat(parent, w, h)
    local b = Box(CreateFrame("Button", nil, parent))
    b:SetSize(w, h)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.05)
    function b.Pick(on)
        b.picked = on
        if on then b.Paint(C.pickBg, C.gold) else b.Paint(C.panel, C.line) end
    end
    b.Pick(false)
    return b
end

-- A tab you pick from a row (sections, milestones, setting choices): gold while picked.
local function Pill(parent, w, h)
    local b = Box(CreateFrame("Button", nil, parent))
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
    b.text = Txt(b, "head"); b.text:SetPoint("CENTER", b, "CENTER", 0, 0); b.text:SetJustifyH("CENTER")
    function b.SetLabel(t) b.text:SetText(t) end
    function b.Pick(on, dim)
        b.picked = on
        if on then
            b.Paint(C.gold, C.gold); b.text:SetTextColor(0.08, 0.08, 0.09)
        else
            b.Paint(C.panel, C.line); b.text:SetTextColor(unpack(dim and C.off or C.ink))
        end
    end
    b:SetSize(w, h)
    b.Pick(false)
    return b
end

-- Main / Config: the picked one joins the page below it.
local function TopTab(parent, label)
    local t = Box(CreateFrame("Button", nil, parent))
    t:SetSize(116, 30)
    t.text = Txt(t, "tab"); t.text:SetPoint("CENTER", t, "CENTER", 0, -1); t.text:SetText(label)
    function t.Pick(on)
        t.picked = on
        if on then t.Paint(C.page, C.line, true); t.text:SetTextColor(PAPER_TITLE[1], PAPER_TITLE[2], PAPER_TITLE[3])
        else t.Paint(C.none, C.none); t.text:SetTextColor(unpack(C.label)) end
    end
    t.Pick(false)
    return t
end

-- A page button in the sidebar.
local function NavBtn(parent, label, w, indent)
    local b = Box(CreateFrame("Button", nil, parent))
    b:SetSize(w, indent and 28 or 34)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
    b.text = Txt(b, indent and "small" or "head", w - (indent and 34 or 20))
    b.text:SetPoint("LEFT", b, "LEFT", indent and 28 or 12, 0)
    b.text:SetText(label)
    function b.Pick(on)
        b.picked = on
        if on then
            if indent then b.Paint(C.dark, C.none) else b.Paint(C.pickBg, C.pickEdge) end
            b.text:SetTextColor(unpack(C.gold))
        else
            b.Paint(C.none, C.none); b.text:SetTextColor(unpack(indent and C.label or C.ink))
        end
    end
    b.Pick(false)
    return b
end

-- An on/off switch: a sliding toggle.
local function Switch(parent, onClick)
    local w = Box(CreateFrame("Button", nil, parent))
    w:SetSize(48, 26)
    w.knob = w:CreateTexture(nil, "ARTWORK"); w.knob:SetSize(20, 20)
    function w.Set(on)
        w.on = on
        w.Paint(on and C.pickEdge or C.dark, on and C.gold or C.line)
        w.knob:SetColorTexture(unpack(on and C.gold or C.off))
        w.knob:ClearAllPoints(); w.knob:SetPoint("LEFT", w, "LEFT", on and 25 or 3, 0)
    end
    w:SetScript("OnClick", function() onClick(not w.on) end)
    return w
end

-- A card: a panel with an edge.
-- Fancy edges (subtle): a thin gold line just inside the edge, and a small gold
-- scroll at each corner, like the quest log's frame. One corner image, turned
-- for the other three.
local CORNER = MEDIA .. "Corner"
local CORNER_TC = { TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 }, BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 } }
local FANCY_LINE = { 0.84, 0.67, 0.38, 0.32 }
local function Fancy(f, size)
    if f.fancy then return f end
    size = size or 14
    local parts = {}
    for _, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", 3, -3, -3, -3, "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", 3, 3, -3, 3, "h" },
        { "TOPLEFT", "BOTTOMLEFT", 3, -3, 3, 3, "v" }, { "TOPRIGHT", "BOTTOMRIGHT", -3, -3, -3, 3, "v" } }) do
        local t = f:CreateTexture(nil, "BORDER", nil, 2)
        t:SetColorTexture(FANCY_LINE[1], FANCY_LINE[2], FANCY_LINE[3], FANCY_LINE[4])
        t:SetPoint(pts[1], f, pts[1], pts[3], pts[4]); t:SetPoint(pts[2], f, pts[2], pts[5], pts[6])
        if pts[7] == "h" then t:SetHeight(1) else t:SetWidth(1) end
        parts[#parts + 1] = t
    end
    for corner, tc in pairs(CORNER_TC) do
        local t = f:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetTexture(CORNER)
        t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        t:SetSize(size, size)
        local dx = corner:find("LEFT") and -1 or 1
        local dy = corner:find("TOP") and 1 or -1
        t:SetPoint(corner, f, corner, dx, dy)
        parts[#parts + 1] = t
    end
    f.fancy = parts
    return f
end

-- The character preview's backdrop: greys lit from the middle, like the
-- game's character window (a solid grey if the game can't do gradients).
local function GreyWell(f)
    local top = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); top:SetPoint("BOTTOMRIGHT", f, "RIGHT", -1, 0)
    local bot = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    bot:SetPoint("TOPLEFT", f, "LEFT", 1, 0); bot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    local dark, light = { 0.09, 0.09, 0.09 }, { 0.42, 0.42, 0.42 }
    for _, t in ipairs({ top, bot }) do t:SetColorTexture(1, 1, 1, 1) end
    local ok = CreateColor and pcall(function()
        -- VERTICAL runs bottom colour to top colour.
        top:SetGradient("VERTICAL", CreateColor(light[1], light[2], light[3], 1), CreateColor(0.22, 0.22, 0.22, 1))
        bot:SetGradient("VERTICAL", CreateColor(dark[1], dark[2], dark[3], 1), CreateColor(light[1], light[2], light[3], 1))
    end)
    if not ok then top:SetColorTexture(0.3, 0.3, 0.3, 1); bot:SetColorTexture(0.2, 0.2, 0.2, 1) end
    return f
end

local function Card(parent, w, h)
    local c = Fancy(Box(CreateFrame("Frame", nil, parent)))
    c:SetSize(w, h)
    c.Paint(C.panel, C.line)
    return c
end

local function Icon(id)
    id = tonumber(id)
    if not id or id <= 0 then return nil end
    if C_Item and C_Item.GetItemIconByID then local ok, i = pcall(C_Item.GetItemIconByID, id); if ok and i then return i end end
    if GetItemIcon then local ok, i = pcall(GetItemIcon, id); if ok and i then return i end end
    return nil
end
local function Tip(self)
    if not GameTooltip then return end
    -- Beside the item, on whichever side has more room, so it never covers the
    -- item you're looking at (cards on the right half get it on their left).
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    local cx = self.GetCenter and select(1, self:GetCenter())
    local mid = UIParent and UIParent.GetCenter and select(1, UIParent:GetCenter())
    local s1, s2 = self.GetEffectiveScale and self:GetEffectiveScale(), UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    if type(cx) == "number" and type(mid) == "number" and type(s1) == "number" and type(s2) == "number" and cx * s1 > mid * s2 then
        GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -8, 0)
    else
        GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 8, 0)
    end
    if (self.itemID or 0) > 0 and GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID)
    elseif self.tipText then GameTooltip:SetText(self.tipText)
    else GameTooltip:SetText(self.itemName or "") end
    GameTooltip:Show()
end
local function Untip() if GameTooltip then GameTooltip:Hide() end end

local function ClassName(c)
    c = c or ""
    if c == "" then return "" end
    return c:sub(1, 1):upper() .. c:sub(2):lower()
end
local function ClassHex(c)
    local t = RAID_CLASS_COLORS and RAID_CLASS_COLORS[string.upper(c or "")]
    if t and t.r then return string.format("|cff%02x%02x%02x", math.floor(t.r * 255), math.floor(t.g * 255), math.floor(t.b * 255)) end
    return "|cffffffff"
end
local function Me() return UnitName and UnitName("player") or "You" end
local function Join(t) return table.concat(t, ", ") end

-- A scrolling area with a child frame, for long lists and text, and a thin bar of its own.
local function Scroller(parent, w, h)
    local s = CreateFrame("ScrollFrame", nil, parent)
    s:SetSize(w - 12, h)
    local c = CreateFrame("Frame", nil, s)
    c:SetSize(w - 16, 1)
    s:SetScrollChild(c)
    s.child = c
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetPoint("TOPLEFT", s, "TOPRIGHT", 5, 0)
    bar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 5, 0)
    bar:SetWidth(5)
    if bar.SetOrientation then bar:SetOrientation("VERTICAL") end
    local track = bar:CreateTexture(nil, "BACKGROUND"); track:SetAllPoints(); track:SetColorTexture(unpack(C.dark))
    local thumb = bar:CreateTexture(nil, "ARTWORK"); thumb:SetSize(5, 40); thumb:SetColorTexture(unpack(C.pickEdge))
    if bar.SetThumbTexture then bar:SetThumbTexture(thumb) end
    if bar.SetMinMaxValues then bar:SetMinMaxValues(0, 0) end
    if bar.SetValueStep then bar:SetValueStep(1) end
    bar:SetScript("OnValueChanged", function(_, v) s:SetVerticalScroll(v or 0) end)
    bar:Hide()
    s.bar = bar
    s.range = 0
    local function To(v)
        v = math.max(0, math.min(s.range, v))
        s:SetVerticalScroll(v)
        if bar.SetValue then bar:SetValue(v) end
    end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) To((self:GetVerticalScroll() or 0) - d * 60) end)
    function s.Done(height)
        c:SetHeight(math.max(1, height or 1))
        s.range = math.max(0, (height or 0) - h)
        if bar.SetMinMaxValues then bar:SetMinMaxValues(0, s.range) end
        bar:SetShown(s.range > 0)
        To(s:GetVerticalScroll() or 0)
    end
    s.To = To
    return s
end

-- Controller ---------------------------------------------------------------------------------

-- Gamepad mode: on while you're using the controller, off as soon as you use the
-- mouse or keyboard (the game says which with GAME_PAD_ACTIVE_CHANGED). Having a
-- controller plugged in or the gamepad setting on isn't enough.
local padActive = false
-- At login nobody has said yet: the scale switcher (if you use it) knows which mode you're in.
local function GuessPad()
    local S = _G.WoWGamepadScaleSwitcher
    if type(S) == "table" and type(S.Mode) == "function" then
        local ok, m = pcall(S.Mode)
        if ok and m == "gamepad" then return true end
    end
    return false
end
local function PadOn() return padActive end
GT.PadOn = PadOn

-- What the D-pad moves between: the visible buttons a page registered, in order.
local function Nav(b) if b then nav[#nav + 1] = b end; return b end
-- The game's own controller navigation for windows (its yellow arrow, A to
-- click, B to close), when its gamepad UI is on. The window joins it like the
-- game's own windows; Loot Trail then only adds the shoulders, triggers, X and Y.
local function Manager()
    if type(InputUtil) ~= "table" or type(InputUtil.IsGamepadUIEnabled) ~= "function" then return nil end
    local ok, on = pcall(InputUtil.IsGamepadUIEnabled)
    if not (ok and on) then return nil end
    return type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
end
GT.WindowManager = Manager
-- Joining the game's navigation sent its cursor roaming outside the window and
-- clicked nothing, so the window keeps its own: a gold box you move with the
-- D-pad, A to click, B to close. (Kept off; Manager() stays for reference.)
local USE_GAME_NAV = false
local managed = false

-- The controller's box counts as hovering: the button it's on gets its OnEnter
-- (an item's tooltip, with Loot Trail's highlight) and the one it left its OnLeave.
local padHover
local function HoverTo(b)
    if b == padHover then return end
    local old = padHover
    padHover = b
    if old and old.GetScript then
        local leave = old:GetScript("OnLeave")
        if leave then pcall(leave, old) end
    end
    if b and b.GetScript then
        local enter = b:GetScript("OnEnter")
        if enter then pcall(enter, b) end
    end
end
GT.WindowHoverTo = HoverTo

local function ShowFocus()
    if not focusBox then return end
    if managed then focusBox:Hide(); HoverTo(nil); return end
    local b = nav[navAt]
    if not (PadOn() and b and b:IsVisible()) then focusBox:Hide(); HoverTo(nil); return end
    HoverTo(b)
    focusBox:ClearAllPoints()
    focusBox:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    focusBox:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    focusBox:Show()
end
-- On screen, where a button's middle is (nil if it isn't laid out).
local function Mid(b)
    local l, r, t, bo = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
    if not (type(l) == "number" and type(r) == "number" and type(t) == "number" and type(bo) == "number") then return nil end
    return (l + r) / 2, (t + bo) / 2
end

-- Keeps a button in view in the scrolling area it's in.
local function Reveal(b)
    local f = current and panes[current] and panes[current].frame
    local s = f and f.scroll
    if not (s and b and s.child) then return end
    local p = b
    while p and p ~= s.child do p = p.GetParent and p:GetParent() or nil end
    if not p then return end
    local st, sb, bt, bb = s:GetTop(), s:GetBottom(), b:GetTop(), b:GetBottom()
    if not (st and sb and bt and bb) then return end
    local v = s:GetVerticalScroll() or 0
    if bt > st then v = v - (bt - st) - 6 elseif bb < sb then v = v + (sb - bb) + 6 else return end
    v = math.max(0, math.min(s.range or v, v))
    s:SetVerticalScroll(v)
    if s.bar and s.bar.SetValue then s.bar:SetValue(v) end
end

-- d: -1 / 1 runs through the list in order; dx, dy (screen directions) goes
-- to the nearest button that way, so the D-pad moves like it looks.
local function Move(d, dx, dy)
    local live = {}
    for i, b in ipairs(nav) do if b:IsVisible() then live[#live + 1] = i end end
    if #live == 0 then navAt = 0; ShowFocus(); return end
    local from = nav[navAt]
    local fx, fy = nil, nil
    if from and from:IsVisible() then fx, fy = Mid(from) end
    if dx and fx then
        local best, score = nil, nil
        for _, i in ipairs(live) do
            local b = nav[i]
            if b ~= from then
                local x, y = Mid(b)
                if x then
                    local ax, ay = (x - fx) * dx, (y - fy) * dy
                    -- Ahead in that direction; the straighter the better.
                    local ahead = dx ~= 0 and ax or ay
                    local side = dx ~= 0 and math.abs(y - fy) or math.abs(x - fx)
                    if ahead > 2 then
                        local sc = ahead + side * 2
                        if not score or sc < score then best, score = i, sc end
                    end
                end
            end
        end
        if best then navAt = best; Reveal(nav[navAt]); ShowFocus() end
        return
    end
    local pos = 1
    for k, i in ipairs(live) do if i == navAt then pos = k end end
    if navAt == 0 or not from then pos = (d or 1) > 0 and 0 or 1 end
    pos = ((pos - 1 + (d or 1)) % #live) + 1
    navAt = live[pos]
    Reveal(nav[navAt])
    ShowFocus()
end
GT.WindowMove = Move
function GT.WindowFocused() return nav[navAt] end

-- Pages -----------------------------------------------------------------------------------

-- The sidebar: Main's pages, or Config's sections.
local SIDEBAR = {
    main = {
        { key = "path", label = "My Loot Trail Path" },
        { key = "guide", label = "Guide" },
        { key = "crafting", label = "Crafting" },
        { key = "friends", label = "Friends" },
        { key = "group", label = "Current group" },
        { key = "dungeons", label = "Dungeons", indent = true },
        { key = "quests", label = "Quests", indent = true },
    },
    config = {
        { key = "display", label = "Display" },
        { key = "behavior", label = "Behavior" },
        { key = "coop", label = "Co-op" },
        { key = "keybinds", label = "Keybinds" },
    },
}
local cfgSec = "display"
local sideHeads = {}

local function Pane(key)
    local p = panes[key]
    if p.frame then return p.frame end
    local f = CreateFrame("Frame", nil, win)
    f:SetPoint("TOPLEFT", win, "TOPLEFT", CX, CY)
    f:SetSize(CW, CH)
    f:Hide()
    p.frame = f
    p.build(f)
    return f
end

local function Show(key)
    key = panes[key] and key or "path"
    for k, p in pairs(panes) do if p.frame and k ~= key then p.frame:Hide() end end
    current = key
    if key ~= "config" then mainPane = key end
    local f = Pane(key)
    f:Show()
    local mode = key == "config" and "config" or "main"
    topTabs[1].Pick(mode == "main"); topTabs[2].Pick(mode == "config")
    for _, b in ipairs(sideBtns) do
        b:SetShown(b.mode == mode)
        b.Pick(b.key == (mode == "config" and cfgSec or key) or (b.key == "group" and (key == "dungeons" or key == "quests")))
    end
    for _, h in ipairs(sideHeads) do h:SetShown(h.mode == mode) end
    navAt = 0
    Refresh()
    -- The controller stays on the page button you picked.
    for i, b in ipairs(nav) do if b.picked and b.mode == mode then navAt = i end end
    ShowFocus()
end

-- Config's sections.
local function ShowSection(sec)
    cfgSec = sec
    Show("config")
end
GT.WindowSection = function(sec) if sec then ShowSection(sec) end return cfgSec end
GT.WindowShow = Show
function GT.WindowPane() return current end

-- LT / RT: the sidebar's next or previous page (or Config section).
local function Step(d)
    local mode = current == "config" and "config" or "main"
    local list = {}
    for _, it in ipairs(SIDEBAR[mode]) do if it.key and it.key ~= "group" then list[#list + 1] = it.key end end
    local at = 1
    for i, k in ipairs(list) do if k == (mode == "config" and cfgSec or current) then at = i end end
    local nxt = list[((at - 1 + d) % #list) + 1]
    if mode == "config" then ShowSection(nxt) else Show(nxt) end
end

Refresh = function()
    if not (win and win:IsShown() and current) then return end
    nav = {}
    -- The peek eye in the title bar (dual spec): lit while you look at your other spec.
    if win.eye then
        local _, c = GT.SpecSlots()
        win.eye:SetPeeking(c.slot ~= GT.ActiveSpec()); Nav(win.eye)
    end
    -- The sidebar comes first for the D-pad. Main / Config are LB / RB only,
    -- like the quest log's tabs: the D-pad never lands on them.
    for _, b in ipairs(sideBtns) do if b:IsShown() then Nav(b) end end
    local ok, err = pcall(panes[current].refresh, panes[current].frame)
    if not ok and geterrorhandler then geterrorhandler()(err) end
    hint:SetShown(PadOn() and GT.Opt("padHints") and true or false)
    if hint:IsShown() then SetHints(current) end
    SetSubtitle()
    if managed and not InCombatLockdown() then
        local navg = _G.SmartNavigation
        if type(navg) == "table" then
            if navg.RefreshButtonGroups then pcall(navg.RefreshButtonGroups, navg, win) end
            local f = panes[current] and panes[current].frame
            local sc = f and (f.scroll or f.feedScroll)
            if sc and navg.SetScrollFrameForFrame then pcall(navg.SetScrollFrameForFrame, navg, win, sc) end
        end
    end
    if navAt > #nav then navAt = 0 end
    ShowFocus()
end
GT.WindowRefresh = Refresh

-- Your guide and everyone's states --------------------------------------------------------

local function Guide() return GT.ActiveGuide and GT.ActiveGuide() end

-- You plus groupmates who sent their guide, as state tables (see Friends.lua).
local function People()
    local me = GT.MyStateTable()
    me.name, me.isMe, me.level = Me(), true, UnitLevel and UnitLevel("player") or me.level
    local out = { me }
    for _, m in ipairs(GT.PartyMembers()) do
        local st = GT.PartyState(m.name)
        if st then st.name = m.name; out[#out + 1] = st end
    end
    return out
end
GT.People = People
local function Who(p) return p.name end

local function Norm(s)
    s = string.lower(s or "")
    s = string.gsub(s, "^the ", "")
    return (string.gsub(s, "[^%a]", ""))
end

-- Dungeons from everyone's guides: who still needs what, boss by boss, and who's the right level.
function GT.PlanDungeons(people)
    local byKey, list = {}, {}
    for _, p in ipairs(people) do
        for _, d in ipairs(p.drops or {}) do
            if (d.dungeon or "") ~= "" then
                local k = Norm(d.dungeon)
                local D = byKey[k]
                if not D then
                    D = { key = k, name = d.dungeon, bosses = {}, bossOrder = {}, need = {}, drops = 0 }
                    byKey[k] = D; list[#list + 1] = D
                end
                if (d.level or 0) > 0 and (not D.level or d.level < D.level) then D.level = d.level end
                if (d.level or 0) > 0 and (not D.maxLevel or d.level > D.maxLevel) then D.maxLevel = d.level end
                if not d.have then
                    local bn = d.boss ~= "" and d.boss or "Other drops"
                    local B = D.bosses[bn]
                    if not B then B = { name = bn, items = {}, order = {} }; D.bosses[bn] = B; D.bossOrder[#D.bossOrder + 1] = bn end
                    local ik = (d.itemID or 0) > 0 and d.itemID or string.lower(d.name or "")
                    local I = B.items[ik]
                    if not I then I = { name = d.name, itemID = d.itemID, who = {} }; B.items[ik] = I; B.order[#B.order + 1] = ik end
                    I.who[#I.who + 1] = Who(p)
                    D.need[p.name] = (D.need[p.name] or 0) + 1
                    D.drops = D.drops + 1
                end
            end
        end
    end
    local out = {}
    for _, D in ipairs(list) do
        D.ready, D.under = {}, {}
        for _, p in ipairs(people) do
            if D.need[p.name] then
                if not D.level or (p.level or 0) >= D.level - 2 then D.ready[#D.ready + 1] = p else D.under[#D.under + 1] = p end
            end
        end
        if D.drops > 0 then out[#out + 1] = D end
    end
    -- Most people who need gear and are the right level first, then fewest under level, then most drops.
    table.sort(out, function(a, b)
        if #a.ready ~= #b.ready then return #a.ready > #b.ready end
        if #a.under ~= #b.under then return #a.under < #b.under end
        if a.drops ~= b.drops then return a.drops > b.drops end
        return (a.level or 0) < (b.level or 0)
    end)
    return out
end

-- Quests from everyone's guides: tracked by anyone first, then the most people who still need them.
function GT.PlanQuests(people)
    local byId, list = {}, {}
    for _, p in ipairs(people) do
        for _, q in ipairs(p.quests or {}) do
            local Q = byId[q.id]
            if not Q then
                Q = { id = q.id, name = q.name, level = q.level, who = {}, trackers = {}, open = 0 }
                byId[q.id] = Q; list[#list + 1] = Q
            end
            if (Q.name or "") == "" then Q.name = q.name end
            Q.who[#Q.who + 1] = { p = p, state = q.state, item = q.item, at = q.at, of = q.of, zone = q.zone }
            if q.state < 2 then Q.open = Q.open + 1 end
        end
    end
    for _, p in ipairs(people) do
        local Q = (p.tracked or 0) > 0 and byId[p.tracked]
        if Q then Q.trackers[#Q.trackers + 1] = Who(p) end
    end
    local out = {}
    for _, Q in ipairs(list) do if Q.open > 0 then out[#out + 1] = Q end end
    table.sort(out, function(a, b)
        if (#a.trackers > 0) ~= (#b.trackers > 0) then return #a.trackers > 0 end
        if a.open ~= b.open then return a.open > b.open end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.id < b.id
    end)
    return out
end

-- The dungeon you're in, if any.
-- Dungeons can report as "party", "raid" (a raid group in a dungeon) or "scenario"
-- (some follower / special runs), so any of those counts.
local RUN_KINDS = { party = true, raid = true, scenario = true }
local function InstanceName()
    local name, kind
    if GetInstanceInfo then
        local ok, n, k = pcall(GetInstanceInfo)
        if ok then name, kind = n, k end
    end
    if not RUN_KINDS[kind or ""] and IsInInstance then
        local ok, inInst, k = pcall(IsInInstance)
        if ok and inInst and RUN_KINDS[k or ""] then kind = k end
    end
    if not RUN_KINDS[kind or ""] then return nil end
    if (name or "") == "" and GetRealZoneText then name = GetRealZoneText() end
    if (name or "") == "" then return nil end
    return name
end
GT.InstanceName = InstanceName

-- /ltbeta runcheck: what the game says about where you are, and which plan dungeon matches.
function GT.RunReport(people)
    local n, k, d = "?", "?", "?"
    if GetInstanceInfo then
        local ok, a, b, c = pcall(GetInstanceInfo)
        if ok then n, k, d = tostring(a), tostring(b), tostring(c) end
    end
    local inInst, ik = "?", "?"
    if IsInInstance then
        local ok, a, b = pcall(IsInInstance)
        if ok then inInst, ik = tostring(a), tostring(b) end
    end
    local zone = GetRealZoneText and GetRealZoneText() or "?"
    GT.Say("Run check: instance \"" .. n .. "\" type " .. k .. " (difficulty " .. d .. "), in instance " .. inInst .. " (" .. ik .. "), zone \"" .. zone .. "\".")
    local inside = InstanceName()
    if not inside then GT.Say("Run check: Loot Trail doesn't count this as a dungeon.") return end
    if GT.MapReport then pcall(GT.MapReport, inside) end
    local names = {}
    for _, D in ipairs(GT.PlanDungeons(people or {})) do
        names[#names + 1] = D.name
        if GT.SameDungeon(D.name, inside) then GT.Say("Run check: matches \"" .. D.name .. "\" in the plan.") return end
    end
    GT.Say("Run check: no guide dungeon matches \"" .. inside .. "\". Plan has: " .. (#names > 0 and table.concat(names, ", ") or "nothing"))
end
local function Matches(a, b)
    a, b = Norm(a), Norm(b)
    if a == "" or b == "" then return false end
    return a == b or string.find(a, b, 1, true) ~= nil or string.find(b, a, 1, true) ~= nil
end
GT.SameDungeon = Matches

-- Shared bits ------------------------------------------------------------------------------

-- More colours from the mockup.
local K = {
    haveBg = { 0.10, 0.125, 0.082, 0.92 }, haveEdge = { 0.30, 0.45, 0.26 }, emptyEdge = { 0.29, 0.259, 0.227 },
    haveChip = { 0.13, 0.20, 0.12 }, needChip = { 0.26, 0.20, 0.11 }, well = { 0.07, 0.055, 0.04 },
    row = { 0.15, 0.115, 0.085 }, rowEdge = { 0.26, 0.20, 0.14 }, clashBg = { 0.24, 0.12, 0.09 },
    clash = { 0.929, 0.502, 0.439 }, model = { 0.06, 0.047, 0.035 }, tracked = { 0.17, 0.13, 0.09 },
    -- Empty and not-yet-unlocked: grey, not brown.
    -- The open drop-down under a dungeon or quest: the Friends feed bar's grey-brown.
    drop = { 0.18, 0.161, 0.133 }, dropEdge = { 0.341, 0.306, 0.267 },
    empty = { 0.122, 0.106, 0.09 }, emptyIcon = { 0.09, 0.075, 0.059 }, emptyInk = { 0.61, 0.573, 0.522 },
}
local ABBR = { Head = "HD", Neck = "NK", Shoulder = "SH", Back = "BK", Chest = "CH", Wrist = "WR", Hands = "HN", Waist = "WA",
    Legs = "LG", Feet = "FT", ["Finger 1"] = "R1", ["Finger 2"] = "R2", ["Trinket 1"] = "T1", ["Trinket 2"] = "T2",
    ["Main Hand"] = "MH", ["Off Hand"] = "OH", Ranged = "RG" }
local SLOT_LABEL = { Shoulder = "Shoulders", ["Main Hand"] = "Main hand", ["Off Hand"] = "Off hand" }
local function SlotLabel(s) return SLOT_LABEL[s] or s end

-- A set of frames made once and reused: Get() hands out the next one.
local function Pool(make)
    local p = { list = {}, n = 0 }
    function p.Reset() for _, f in ipairs(p.list) do f:Hide() end; p.n = 0 end
    function p.Get()
        p.n = p.n + 1
        local f = p.list[p.n]
        if not f then f = make(p.n); p.list[p.n] = f end
        f:ClearAllPoints()
        f:Show()
        return f
    end
    return p
end

-- Drawing straight onto a frame (cards, rows, text), reused on every redraw.
local function Canvas(host)
    local cv = { tex = {}, nt = 0, fs = {}, nf = {}, host = host }
    function cv.Reset()
        for _, t in ipairs(cv.tex) do t:Hide() end
        cv.nt = 0
        for _, t in ipairs(cv.ctex or {}) do t:Hide() end
        cv.nc = 0
        for _, list in pairs(cv.fs) do for _, f in ipairs(list) do f:Hide() end end
        cv.nf = {}
    end
    -- A filled rectangle; layer orders cards under rows under text.
    function cv.Rect(x, y, w, h, c, layer, sub)
        cv.nt = cv.nt + 1
        local t = cv.tex[cv.nt]
        if not t then t = host:CreateTexture(nil, "BACKGROUND"); cv.tex[cv.nt] = t end
        t:SetDrawLayer(layer or "BACKGROUND", sub or 0)
        t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
        t:SetSize(math.max(1, w), math.max(1, h))
        t:Show()
        return t
    end
    -- A card: background and a 1 px edge, with the fancy inner line and corners
    -- (fancy = false for small boxes inside cards).
    cv.ctex, cv.nc = {}, 0
    local function corner(x, y, size, tc)
        cv.nc = cv.nc + 1
        local t = cv.ctex[cv.nc]
        if not t then t = host:CreateTexture(nil, "ARTWORK", nil, 6); t:SetTexture(CORNER); cv.ctex[cv.nc] = t end
        t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", host, "TOPLEFT", x, y); t:SetSize(size, size)
        t:Show()
    end
    function cv.Box(x, y, w, h, bg, edge, layer, fancy)
        layer = layer or "BACKGROUND"
        cv.Rect(x, y, w, h, bg, layer, 0)
        cv.Rect(x, y, w, 1, edge, layer, 1); cv.Rect(x, y - h + 1, w, 1, edge, layer, 1)
        cv.Rect(x, y, 1, h, edge, layer, 1); cv.Rect(x + w - 1, y, 1, h, edge, layer, 1)
        if fancy == false or w < 40 or h < 24 then return end
        local L = FANCY_LINE
        cv.Rect(x + 3, y - 3, w - 6, 1, L, layer, 2); cv.Rect(x + 3, y - h + 4, w - 6, 1, L, layer, 2)
        cv.Rect(x + 3, y - 3, 1, h - 6, L, layer, 2); cv.Rect(x + w - 4, y - 3, 1, h - 6, L, layer, 2)
        local z = 14
        corner(x - 1, y + 1, z, CORNER_TC.TOPLEFT); corner(x + w - z + 1, y + 1, z, CORNER_TC.TOPRIGHT)
        corner(x - 1, y - h + z - 1, z, CORNER_TC.BOTTOMLEFT); corner(x + w - z + 1, y - h + z - 1, z, CORNER_TC.BOTTOMRIGHT)
    end
    -- Text; returns the font string and its height. wrap = true lets it run onto more lines.
    function cv.Text(kind, x, y, w, text, color, wrap, justify)
        cv.fs[kind] = cv.fs[kind] or {}
        local i = (cv.nf[kind] or 0) + 1
        cv.nf[kind] = i
        local f = cv.fs[kind][i]
        if not f then f = Txt(host, kind); cv.fs[kind][i] = f end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
        if w then f:SetWidth(w) end
        if f.SetWordWrap then f:SetWordWrap(wrap and true or false) end
        f:SetJustifyH(justify or "LEFT")
        local c = color or FONT_COLOR[kind] or C.ink
        f:SetTextColor(c[1], c[2], c[3])
        f:SetText(text or "")
        f:Show()
        local h = f:GetStringHeight() or 0
        if type(h) ~= "number" or h <= 0 then h = 14 end
        return f, h
    end
    return cv
end

-- A small rounded label (who needs it, "Tracked by", "Need").
local function ChipFrame(parent)
    local c = Box(CreateFrame("Frame", nil, parent))
    c:SetSize(40, 20)
    c.text = Txt(c, "small"); c.text:SetPoint("CENTER", c, "CENTER", 0, 0); c.text:SetJustifyH("CENTER")
    function c.Set(text, fg, bg, edge)
        c.text:SetText(text)
        c.text:SetTextColor(fg[1], fg[2], fg[3])
        c.Paint(bg, edge or bg)
        local w = c.text:GetStringWidth()
        if type(w) ~= "number" or w <= 0 then w = #text * 6 end
        c:SetWidth(w + 16)
    end
    return c
end

-- A thin progress bar.
local function Bar(parent, h)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(h or 10)
    b.track = b:CreateTexture(nil, "BACKGROUND"); b.track:SetAllPoints(); b.track:SetColorTexture(unpack(K.rowEdge))
    b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetPoint("TOPLEFT"); b.fill:SetPoint("BOTTOMLEFT")
    function b.Set(frac, c)
        local w = b:GetWidth()
        if type(w) ~= "number" or w <= 0 then w = 100 end
        frac = math.max(0, math.min(1, frac or 0))
        b.fill:SetWidth(math.max(1, w * frac))
        b.fill:SetColorTexture(c[1], c[2], c[3], 1)
        b.fill:SetShown(frac > 0)
    end
    return b
end

-- A small up / down arrow.
local function Arrow(parent)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetSize(14, 14)
    function t.Set(open)
        t:SetTexture(open and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
        t:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
    end
    t.Set(false)
    return t
end

-- Your groupmates along the top: name and class, or an empty spot. They share the
-- room they're given (maxW): long notes get shorter first, then every chip gets an
-- even share and long names end in "...", so none run under the buttons beside them.
-- "Sync": asks everyone in the group for their guide right now. It stays gold
-- while the sync runs (until everyone's guide is in, 30 sec at most), and
-- presses during a sync or the few seconds after it are ignored.
local CHECK_W = 100
local function CheckButton(parent)
    local b = Pill(parent, CHECK_W, 28)
    local noGroupUntil = 0
    local shown
    local function Show()
        local now = GetTime and GetTime() or 0
        local st = GT.SyncStatus and GT.SyncStatus()
        local want = (now < noGroupUntil and "nogroup") or st or "idle"
        if want == shown then return end
        shown = want
        if want == "syncing" then b.SetLabel("Syncing..."); b.Pick(true)
        elseif want == "nogroup" then b.SetLabel("No group"); b.Pick(false, true)
        elseif want == "cooldown" then b.SetLabel("Synced"); b.Pick(false, true)
        else b.SetLabel("Sync"); b.Pick(false) end
    end
    b:SetScript("OnClick", function()
        if GT.SyncStatus and GT.SyncStatus() then return end   -- debounce
        if not (GT.CheckGroupNow and GT.CheckGroupNow()) then
            noGroupUntil = (GetTime and GetTime() or 0) + 3
        end
        Show()
    end)
    -- Checked a few times a second while the window is open.
    local acc = 0
    b:SetScript("OnUpdate", function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.25 then return end
        acc = 0
        Show()
    end)
    Show()
    return b
end

local function PartyChips(f, y, maxW)
    local chips = {}
    local GAP = 8
    for i = 1, 5 do
        local c = Box(CreateFrame("Frame", nil, f))
        c:SetHeight(30)
        c.name = Txt(c, "head"); c.name:SetPoint("LEFT", c, "LEFT", 12, 0)
        if c.name.SetWordWrap then c.name:SetWordWrap(false) end
        c.cls = Txt(c, "small"); c.cls:SetPoint("LEFT", c.name, "RIGHT", 6, 0)
        if c.cls.SetWordWrap then c.cls:SetWordWrap(false) end
        chips[i] = c
    end
    local function Measure(t)
        local w = t:GetStringWidth()
        return type(w) == "number" and w or 40
    end
    function chips.Set(people)
        local byName = {}
        for _, p in ipairs(people) do byName[p.name] = p end
        local names = { Me() }
        local members = GT.PartyMembers()
        for _, m in ipairs(members) do names[#names + 1] = m.name end
        local room = maxW or CW
        -- Fill in, with the long note for groupmates without the beta.
        local function Fill(short)
            for i = 1, 5 do
                local c, p = chips[i], byName[names[i] or ""]
                c.name:SetWidth(0); c.cls:SetWidth(0)
                if p then
                    c.Paint(C.panel, C.line)
                    c.name:SetText(p.name); c.name:SetTextColor(unpack(C.ink))
                    c.cls:SetText(short and tostring(p.level or "?") or (ClassName(p.class) .. " " .. (p.level or "?")))
                    c.cls:SetTextColor(unpack(C.label))
                else
                    -- Open spots, and groupmates without Loot Trail (Beta): the same
                    -- grey-brown as the empty gear slots, a shade lighter.
                    c.Paint({ 0.165, 0.145, 0.122 }, { 0.337, 0.302, 0.263 })
                    c.name:SetText(names[i] or "Empty"); c.name:SetTextColor(unpack(K.emptyInk))
                    c.cls:SetText(names[i] and (short and "(no beta)" or "(no Loot Trail beta yet)") or "")
                    c.cls:SetTextColor(unpack(K.emptyInk))
                end
                c.wName, c.wCls = Measure(c.name), (c.cls:GetText() ~= "" and Measure(c.cls) or 0)
                c.want = 24 + c.wName + (c.wCls > 0 and (6 + c.wCls) or 0)
            end
        end
        local function Total()
            local t = GAP * 4
            for i = 1, 5 do t = t + chips[i].want end
            return t
        end
        Fill(false)
        if Total() > room then Fill(true) end
        -- Still too wide: chips that fit keep their size, the rest share what's left.
        local widths = {}
        for i = 1, 5 do widths[i] = chips[i].want end
        if Total() > room then
            local left, big = room - GAP * 4, {}
            for i = 1, 5 do big[i] = true end
            local changed = true
            while changed do
                changed = false
                local n = 0
                for i = 1, 5 do if big[i] then n = n + 1 end end
                local share = n > 0 and left / n or 0
                for i = 1, 5 do
                    if big[i] and widths[i] <= share then big[i] = false; left = left - widths[i]; changed = true end
                end
            end
            local n = 0
            for i = 1, 5 do if big[i] then n = n + 1 end end
            for i = 1, 5 do if big[i] then widths[i] = math.floor(left / math.max(1, n)) end end
        end
        local x = 0
        for i = 1, 5 do
            local c, w = chips[i], math.max(40, widths[i])
            if w < c.want then
                -- Squeezed: the note keeps its size, the name ends in "...".
                local nameRoom = w - 24 - (c.wCls > 0 and (6 + c.wCls) or 0)
                if nameRoom < 30 then c.cls:SetText(""); nameRoom = w - 24 end
                c.name:SetWidth(math.max(10, nameRoom))
            end
            c:SetWidth(w)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOPLEFT", x, y or 0)
            x = x + w + GAP
        end
    end
    return chips
end

local function BracketLabel(b) return b == "bis" and "pre-raid best in slot" or ("level " .. b) end
local function MilestoneLevel(b) return b == "bis" and 60 or tonumber(b) end

-- The milestone you're on now: the highest one you've reached (20 until then).
local function CurrentMilestone(level)
    local cur = "20"
    for _, m in ipairs(GT.MILESTONES) do
        if (level or 1) >= MilestoneLevel(m[1]) then cur = m[1] end
    end
    return cur
end
GT.CurrentMilestone = CurrentMilestone

-- 20 / 30 / 40 / 50 / BiS chips for a friend's gear. `onPick(bracket)`.
local function Chips(parent, onPick)
    local chips = {}
    for i, m in ipairs(GT.MILESTONES) do
        local c = Pill(parent, 50, 24)
        c.bracket, c.label = m[1], m[2]
        c.SetLabel(m[2])
        c:SetScript("OnClick", function(self) onPick(self.bracket) end)
        if i == 1 then c:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0) else c:SetPoint("LEFT", chips[i - 1], "RIGHT", 6, 0) end
        chips[i] = c
    end
    function chips.Set(picked, now)
        local reached = true
        for _, c in ipairs(chips) do
            c.Pick(c.bracket == picked, not reached)
            if c.bracket == now then reached = false end
        end
    end
    return chips
end

-- My Loot Trail Path -----------------------------------------------------------------------

local LEFT_SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Main Hand", "Off Hand", "Ranged" }
local RIGHT_SLOTS = { "Hands", "Waist", "Legs", "Feet", "Finger 1", "Finger 2", "Trinket 1", "Trinket 2" }
local pathBracket
local SLOT_H, SLOT_GAP = 50, 6
local CENTER_W = 190
local dungeonOpen       -- a dungeon picked to preview (its key)

-- Where a gear piece comes from, as one line.
local function FromLine(r)
    local where = (r.where and r.where ~= "") and r.where or (r.source or "")
    if (r.questID or 0) > 0 then
        local q = r.where ~= "" and r.where or r.source
        return "Quest: " .. (q or "")
    end
    if r.boss and r.boss ~= "" then return r.boss .. " · " .. where end
    return where
end

-- One slot card.
local function SlotCard(parent, w)
    local b = Fancy(Box(CreateFrame("Button", nil, parent)))
    b:SetSize(w, SLOT_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.04)
    b.iconBox = Box(CreateFrame("Frame", nil, b)); b.iconBox:SetSize(38, 38); b.iconBox:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.icon = b.iconBox:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    if b.icon.SetTexCoord then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    b.abbr = Txt(b.iconBox, "small"); b.abbr:SetPoint("CENTER", b.iconBox, "CENTER", 0, 0); b.abbr:SetJustifyH("CENTER")
    local tw = w - 38 - 8 - 12 - 118
    b.slot = Txt(b, "tiny", tw); b.slot:SetPoint("TOPLEFT", b.iconBox, "TOPRIGHT", 10, 1)
    b.name = Txt(b, "head", tw); b.name:SetPoint("TOPLEFT", b.slot, "BOTTOMLEFT", 0, -1)
    b.src = Txt(b, "small", tw); b.src:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
    b.chip = ChipFrame(b); b.chip:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -7)
    b.check = b.chip:CreateTexture(nil, "OVERLAY"); b.check:SetSize(12, 12)
    b.check:SetTexture("Interface\\RAIDFRAME\\ReadyCheck-Ready"); b.check:SetPoint("RIGHT", b.chip.text, "LEFT", -2, 0)
    b.next = Txt(b, "tiny", 118); b.next:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 7); b.next:SetJustifyH("RIGHT")
    b.next:SetTextColor(unpack(C.off)); b.next:SetAlpha(0.75)
    -- 1.6: the level you need (purple), Bind on Equip (AH, green), and a gold NEW over the icon.
    b.lv = ChipFrame(b); b.lv:SetPoint("RIGHT", b.chip, "LEFT", -4, 0)
    b.ah = ChipFrame(b); b.ah:SetPoint("RIGHT", b.lv, "LEFT", -4, 0)
    b.new = ChipFrame(b); b.new:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -2)
    if b.new.SetFrameLevel then b.new:SetFrameLevel((b.iconBox:GetFrameLevel() or 1) + 3) end
    b:SetScript("OnEnter", function(self)
        Tip(self)
        -- Hovering a NEW piece dims its tag; it's gone the next time the window opens.
        if self.r and GT.SeeNew and GT.SeeNew(self.r.name) then self.new:SetAlpha(0.4) end
    end)
    b:SetScript("OnLeave", Untip)
    function b.Bubbles(r)
        local B, row = GT.BADGE, 0
        local req = r and GT.ReqLevel and GT.ReqLevel(r) or 0
        local chipW = (r and b.chip:GetWidth()) or 0
        if r and req > 0 then
            b.lv.Set("Lv " .. req, B.purpleInk, B.purpleBg, B.purple); b.lv:Show(); row = row + (b.lv:GetWidth() or 40) + 4
        else b.lv:Hide() end
        b.ah:ClearAllPoints()
        if b.lv:IsShown() then b.ah:SetPoint("RIGHT", b.lv, "LEFT", -4, 0) else b.ah:SetPoint("RIGHT", b.chip, "LEFT", -4, 0) end
        if r and not r.have and GT.IsBoE and GT.IsBoE(r) then
            b.ah.Set("AH", B.green, B.greenBg, B.green); b.ah:Show(); row = row + (b.ah:GetWidth() or 30) + 4
        else b.ah:Hide() end
        local tag = r and not r.have and GT.NewTag and GT.NewTag(r.name)
        if tag then b.new.Set("NEW", B.gold, B.goldBg, B.gold); b.new:SetAlpha(tag == 1 and 1 or 0.4); b.new:Show() else b.new:Hide() end
        -- The name and slot make room for the bubbles.
        local tw = math.max(90, w - 38 - 8 - 12 - math.max(118, chipW + row + 12))
        b.slot:SetWidth(tw); b.name:SetWidth(tw)
        -- Gear you can't wear yet stays faded, with its level on it.
        if r and not r.have and req > (UnitLevel and UnitLevel("player") or 1) then b:SetAlpha(0.6) end
    end
    function b.Fill(slot, r, nxt)
        b.slot:SetText(string.upper(SlotLabel(slot)))
        b.abbr:SetText(ABBR[slot] or "")
        b.r = r
        if r then
            local icon = Icon(r.itemID)
            b.icon:SetTexture(icon); b.icon:SetShown(icon ~= nil); b.abbr:SetShown(icon == nil)
            local c = r.have and C.good or C.gold
            local edge = r.have and K.haveEdge or C.pickEdge
            b.Paint(r.have and K.haveBg or C.panel, edge)
            b.iconBox.Paint(C.dark, edge)
            b.abbr:SetTextColor(c[1], c[2], c[3])
            b.name:SetText(r.name or ""); b.name:SetTextColor(c[1], c[2], c[3])
            b.src:SetText(FromLine(r))
            if r.have then
                b.chip.Set("  Have it", C.good, K.haveChip); b.check:Show()
            else
                b.chip.Set("Need", C.gold, K.needChip); b.check:Hide()
            end
            b.chip:Show()
            b:SetAlpha(1)
            b.itemID, b.itemName = r.itemID, r.name
        else
            b.icon:Hide(); b.abbr:Show()
            -- Empty slots: a solid, darker card (not see-through) so they don't look washed out on the parchment.
            b.Paint(K.empty, K.emptyEdge); b.iconBox.Paint(K.emptyIcon, K.emptyEdge)
            b.abbr:SetTextColor(unpack(K.emptyInk))
            b.name:SetText("No guide item"); b.name:SetTextColor(unpack(K.emptyInk))
            b.src:SetText("Any gear works here")
            b.chip:Hide(); b.check:Hide()
            b:SetAlpha(0.8)
            b.itemID, b.itemName = nil, SlotLabel(slot)
        end
        b.next:SetText(nxt and ("Next: " .. nxt.name) or "")
        b.Bubbles(r)
    end
    return b
end

-- A: track the quest a piece comes from, or open the dungeon it drops in.
local function TrackSlot(r)
    if not r then return end
    if (r.questID or 0) > 0 then
        local g = Guide()
        local e
        for _, x in ipairs(g and g.entries or {}) do if x.id == r.questID then e = x end end
        e = e or { id = r.questID, level = r.level or 0, item = r.name, zone = "", name = r.where or "", note = "" }
        local ok, rr = pcall(GT.Look, e)
        if ok and rr and rr.step then GT.Track(rr) end
    elseif r.boss and r.boss ~= "" then
        dungeonOpen = GT.DungeonKey((r.where ~= "" and r.where) or r.source)
        GT.WindowShow("dungeons")
    end
end

panes.path = {
    build = function(f)
        -- Milestones across the top.
        f.ms = {}
        local mw = math.floor((CW - 4 * 8) / 5)
        for i, m in ipairs(GT.MILESTONES) do
            local b = Fancy(Box(CreateFrame("Button", nil, f)))
            b:SetSize(mw, 44)
            b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (mw + 8), 0)
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.04)
            b.label = Txt(b, "tab"); b.label:SetPoint("TOP", b, "TOP", 0, -6); b.label:SetJustifyH("CENTER")
            b.note = Txt(b, "tiny"); b.note:SetPoint("TOP", b.label, "BOTTOM", 0, -2); b.note:SetJustifyH("CENTER")
            b.bracket = m[1]
            b.label:SetText(m[1] == "bis" and "Best in slot" or ("Level " .. m[1]))
            -- A gold crown once every piece of this milestone is collected.
            b.crown = b:CreateTexture(nil, "OVERLAY")
            b.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon"); b.crown:SetSize(16, 16)
            b.crown:SetPoint("TOPRIGHT", b, "TOPRIGHT", -5, -5); b.crown:Hide()
            b:SetScript("OnClick", function(self) pathBracket = self.bracket; Refresh() end)
            f.ms[i] = b
        end
        local colW = math.floor((CW - CENTER_W - 20) / 2)
        f.slots = {}
        for i, s in ipairs(LEFT_SLOTS) do
            local b = SlotCard(f, colW); b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -54 - (i - 1) * (SLOT_H + SLOT_GAP))
            b:SetScript("OnClick", function(self) TrackSlot(self.r) end)
            f.slots[s] = b
        end
        for i, s in ipairs(RIGHT_SLOTS) do
            local b = SlotCard(f, colW); b:SetPoint("TOPLEFT", f, "TOPLEFT", colW + CENTER_W + 20, -54 - (i - 1) * (SLOT_H + SLOT_GAP))
            b:SetScript("OnClick", function(self) TrackSlot(self.r) end)
            f.slots[s] = b
        end
        -- The middle: your character, and how much of this milestone you have.
        local mid = Card(f, CENTER_W, 9 * (SLOT_H + SLOT_GAP) - SLOT_GAP)
        mid:SetPoint("TOPLEFT", f, "TOPLEFT", colW + 10, -54)
        f.mid = mid
        local well = Box(CreateFrame("Frame", nil, mid)); well:SetSize(CENTER_W - 20, 250); well:SetPoint("TOP", mid, "TOP", 0, -10)
        well.Paint(K.model, C.line); GreyWell(well); Fancy(well)
        f.who = Txt(well, "big"); f.who:SetPoint("TOP", well, "TOP", 0, -8); f.who:SetJustifyH("CENTER")
        f.whoLine = Txt(well, "small"); f.whoLine:SetPoint("TOP", f.who, "BOTTOM", 0, -1); f.whoLine:SetJustifyH("CENTER")
        local ok, model = pcall(CreateFrame, "PlayerModel", nil, well)
        if ok and model then
            model:SetPoint("TOPLEFT", well, "TOPLEFT", 4, -46); model:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -4, 36)
            f.model = model
            -- Drag the character with the mouse to turn it, too.
            model:EnableMouse(true)
            local lastX
            model:SetScript("OnMouseDown", function() lastX = GetCursorPosition and GetCursorPosition() end)
            model:SetScript("OnMouseUp", function() lastX = nil end)
            model:SetScript("OnHide", function() lastX = nil end)
            model:SetScript("OnUpdate", function(self)
                if not lastX or not GetCursorPosition then return end
                local x = GetCursorPosition()
                if self.GetFacing then self:SetFacing((self:GetFacing() or 0) + (x - lastX) * 0.01) end
                lastX = x
            end)
        end
        -- The turn buttons sit above the model so they always take the click,
        -- and the controller can land on them (A turns it).
        f.turn = {}
        for i, d in ipairs({ { "‹", 0.4 }, { "›", -0.4 } }) do
            local t = Btn(well, d[1], 30, 24)
            t:SetPoint("BOTTOM", well, "BOTTOM", (i == 1) and -18 or 18, 8)
            if f.model and t.SetFrameLevel then t:SetFrameLevel((f.model:GetFrameLevel() or 1) + 5) end
            t:SetScript("OnClick", function()
                if f.model and f.model.GetFacing then f.model:SetFacing((f.model:GetFacing() or 0) + d[2]) end
            end)
            f.turn[i] = t
        end
        f.count = Txt(mid, "huge"); f.count:SetPoint("TOP", well, "BOTTOM", 0, -10); f.count:SetJustifyH("CENTER")
        f.countLine = Txt(mid, "small", CENTER_W - 20); f.countLine:SetPoint("TOP", f.count, "BOTTOM", 0, -2); f.countLine:SetJustifyH("CENTER")
        if f.countLine.SetWordWrap then f.countLine:SetWordWrap(true) end
        f.bar = Bar(mid, 8); f.bar:SetWidth(CENTER_W - 20); f.bar:SetPoint("TOP", f.countLine, "BOTTOM", 0, -8)
        f.hint = Txt(mid, "small", CENTER_W - 20); f.hint:SetPoint("TOP", f.bar, "BOTTOM", 0, -8); f.hint:SetJustifyH("CENTER")
        if f.hint.SetWordWrap then f.hint:SetWordWrap(true) end
        f.hint:SetTextColor(unpack(C.ink))
        f.legend = {}
        for i, l in ipairs({ { C.good, "Have it" }, { C.gold, "Still to get" }, { C.off, "Faded: next gear" } }) do
            local dot = mid:CreateTexture(nil, "ARTWORK")
            dot:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); dot:SetSize(8, 8)
            dot:SetVertexColor(l[1][1], l[1][2], l[1][3], 1)
            dot:SetPoint("BOTTOMLEFT", mid, "BOTTOMLEFT", 12, 12 + (3 - i) * 17)
            local t = Txt(mid, "small", CENTER_W - 40); t:SetPoint("LEFT", dot, "RIGHT", 6, 0); t:SetText(l[2])
            t:SetJustifyH("LEFT")
            f.legend[i] = t
        end
        -- History: guide pieces you picked up lately.
        f.hist = Card(f, CW, 46)
        f.hist:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -54 - 9 * (SLOT_H + SLOT_GAP) - 4)
        local hh = Txt(f.hist, "tab"); hh:SetPoint("LEFT", f.hist, "LEFT", 14, 0); hh:SetText("History"); hh:SetTextColor(1, 1, 1)
        f.histCells = {}
        local cw = math.floor((CW - 100) / 4)
        for i = 1, 4 do
            local x = 90 + (i - 1) * cw
            local line = f.hist:CreateTexture(nil, "BORDER"); line:SetColorTexture(unpack(C.line)); line:SetSize(1, 30)
            line:SetPoint("LEFT", f.hist, "LEFT", x, 0)
            local a = Txt(f.hist, "small", cw - 20); a:SetPoint("TOPLEFT", f.hist, "TOPLEFT", x + 10, -8); a:SetTextColor(unpack(C.good))
            local b = Txt(f.hist, "tiny", cw - 20); b:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -2); b:SetTextColor(unpack(C.label))
            f.histCells[i] = { line = line, item = a, when = b }
        end
        f.empty = Txt(f, "body", CW - 40); f.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -60); f.empty:SetTextColor(unpack(PAPER_TEXT))
        if f.empty.SetWordWrap then f.empty:SetWordWrap(true) end
        f.paste = Btn(f, "Paste code", 110, 28); f.paste:SetPoint("TOPLEFT", f.empty, "BOTTOMLEFT", 0, -12)
        f.paste:SetScript("OnClick", function() win:Hide(); SlashCmdList.LOOTTRAILBETA("") end)
        f:SetScript("OnShow", function() if f.model and f.model.SetUnit then pcall(f.model.SetUnit, f.model, "player") end end)
    end,
    refresh = function(f)
        local g = Guide()
        local level = UnitLevel and UnitLevel("player") or 1
        local cur = CurrentMilestone(level)
        pathBracket = pathBracket or cur
        local hasGear = g and g.format == 2 and #(g.gear or {}) > 0
        for _, b in pairs(f.slots) do b:SetShown(hasGear and true or false) end
        for _, b in ipairs(f.ms) do b:SetShown(hasGear and true or false) end
        f.mid:SetShown(hasGear and true or false); f.hist:SetShown(hasGear and true or false)
        f.empty:SetShown(not hasGear); f.paste:SetShown(not g)
        if not g then
            f.empty:SetText("Guide not available. Paste a guide code to start your path.")
            Nav(f.paste)
            return
        elseif not hasGear then
            f.empty:SetText("Guide not available here: this code has the guide's quests and dungeon drops, but no gear slots.\n\n"
                .. "Copy the full guide code from jemxas.github.io/Loot-Trail and paste it on the Loot Trail tab.")
            return
        end
        -- Milestone tabs: Now, lit two levels early, or greyed out.
        local nextLit
        for i, b in ipairs(f.ms) do
            local m = MilestoneLevel(b.bracket)
            local lit = m <= level + 2
            local picked = b.bracket == pathBracket
            local note
            if b.bracket == cur then note = "Now"
            elseif lit and m > level then note = "Lit at " .. (m - 2); nextLit = nextLit or b.bracket
            else note = "Level " .. m end
            b.note:SetText(note)
            if picked then
                b.Paint(C.pickBg, C.gold); b.label:SetTextColor(unpack(C.gold)); b.note:SetTextColor(unpack(C.gold))
            else
                -- Not unlocked yet: grey.
                if lit then b.Paint(C.panel, C.line) else b.Paint(K.empty, K.emptyEdge) end
                b.label:SetTextColor(unpack(lit and C.ink or K.emptyInk)); b.note:SetTextColor(unpack(lit and C.label or K.emptyInk))
            end
            b:SetAlpha((lit or picked) and 1 or 0.55)
            b.crown:SetShown(GT.HasCrown and GT.HasCrown(b.bracket) or false)
            Nav(b)
        end
        -- Slots for the picked milestone, and the next one's names faded.
        local bySlot, nxtSlot, have, total = {}, {}, 0, 0
        local nextB
        for i, m in ipairs(GT.MILESTONES) do if m[1] == pathBracket and GT.MILESTONES[i + 1] then nextB = GT.MILESTONES[i + 1][1] end end
        local hasRanged = false
        for _, r in ipairs(GT.MyGear()) do
            if r.bracket == pathBracket and not bySlot[r.slot] then
                bySlot[r.slot] = r
                total = total + 1
                if r.have then have = have + 1 end
            elseif r.bracket == nextB and not nxtSlot[r.slot] then
                nxtSlot[r.slot] = r
            end
            if r.slot == "Ranged" then hasRanged = true end
        end
        for slot, b in pairs(f.slots) do
            b.Fill(slot, bySlot[slot], nxtSlot[slot])
            if slot == "Ranged" then b:SetShown(hasRanged) end
            if b:IsShown() then Nav(b) end
        end
        for _, t in ipairs(f.turn or {}) do Nav(t) end
        -- The middle card.
        local _, class = UnitClass and UnitClass("player")
        f.who:SetText(Me())
        f.whoLine:SetText("Level " .. level .. " " .. ClassName(class))
        f.count:SetText(have .. " / " .. total)
        f.countLine:SetText("guide pieces collected for " .. BracketLabel(pathBracket))
        f.bar.Set(total > 0 and have / total or 0, C.good)
        local pm = MilestoneLevel(pathBracket)
        local hint
        if pathBracket == cur then
            hint = nextLit and ("Level " .. MilestoneLevel(nextLit) .. " lit up at " .. (MilestoneLevel(nextLit) - 2) .. ". Faded \"Next\" names show what replaces each piece.")
                or "Faded \"Next\" names show what replaces each piece."
        elseif pm > level and pm <= level + 2 then
            hint = "Preview: these replace your " .. BracketLabel(cur) .. " gear once you hit " .. pm .. "."
        elseif pm > level then
            hint = "Greyed out for now. It lights up two levels before you reach it."
        else
            hint = "Gear from an earlier milestone. " .. BracketLabel(cur):gsub("^%l", string.upper) .. " is what you're on now."
        end
        f.hint:SetText(hint)
        -- Short enough to fit the middle card's width.
        f.legend[3]:SetText(nextB and ("Faded: next gear (level " .. (MilestoneLevel(nextB) - 2) .. ")") or "Faded: next gear")
        -- History.
        local hist = {}
        for _, e in ipairs(GT.FriendsDB().feed) do
            if e.who == Me() and #hist < 4 then hist[#hist + 1] = e end
        end
        for i, cell in ipairs(f.histCells) do
            local e = hist[i]
            cell.item:SetText(e and e.item or (i == 1 and "Guide items you pick up show here." or ""))
            if not e and i == 1 then cell.item:SetTextColor(unpack(C.off)) else cell.item:SetTextColor(unpack(C.good)) end
            local when = e and ((e.level and ("Level " .. e.level) or GT.FriendsAgo(e.at)) .. ((e.where or "") ~= "" and (" · " .. e.where) or "")) or ""
            cell.when:SetText(when)
            cell.line:SetShown(e ~= nil or i == 1)
        end
    end,
}

-- Guide --------------------------------------------------------------------------------

local guideSec = 1
local TABLE_COLS = { [2] = { 150 }, [3] = { 90, 220 }, [4] = { 70, 200, 110 }, [5] = { 70, 190, 100, 50 } }

-- Draws a guide section's blocks as cards, on a canvas over `child`, W2 wide.
-- Narrow (the quest log tab): table rows stack, the first cells on one line and
-- the last one under them, so nothing gets squeezed.
local function DrawGuide(cv, links, child, W2, blocks, onLink)
    cv.Reset(); links.Reset()
    local narrow = W2 < 600
    local pad = narrow and 10 or 16
    local y = 0
    for _, b in ipairs(blocks) do
        local top = y
        local iy = y - (narrow and 10 or 12)
        local _, th = cv.Text("big", pad, iy, W2 - 2 * pad, b.title, C.white, true)
        iy = iy - th - 8
        if b.text then
            local _, h = cv.Text("body", pad, iy, W2 - 2 * pad, b.text, C.ink, true)
            iy = iy - h - 8
        end
        if b.rows and #b.rows > 0 then
            local n = math.max(#(b.head or {}), 2)
            for _, r in ipairs(b.rows) do n = math.max(n, #r) end
            n = math.min(n, 5)
            if narrow then
                -- Header as one line: "Level · Task · What to do".
                if b.head then
                    cv.Text("tiny", pad + 8, iy, W2 - 2 * pad - 16, table.concat(b.head, " · "), C.label, true)
                    iy = iy - 16
                end
                for _, r in ipairs(b.rows) do
                    local last = #r >= n and table.concat(r, " · ", n) or ""
                    local firsts = {}
                    for c = 2, math.min(n - 1, #r) do firsts[#firsts + 1] = r[c] end
                    local ry = iy - 6
                    local lead, lw = cv.Text("small", pad + 8, ry, 70, r[1] or "", C.gold)
                    local w1 = lead:GetStringWidth()
                    if type(w1) ~= "number" or w1 <= 0 then w1 = #(r[1] or "") * 6 end
                    local _, h1 = cv.Text("smallBold", pad + 8 + w1 + 8, ry, W2 - 2 * pad - 24 - w1, table.concat(firsts, " · "), C.ink, true)
                    local h = math.max(lw, h1)
                    if last ~= "" and n > 1 then
                        local _, h2 = cv.Text("body", pad + 8, ry - h - 2, W2 - 2 * pad - 16, last, C.ink, true)
                        h = h + 2 + h2
                    end
                    local rh = h + 12
                    cv.Rect(pad, iy, W2 - 2 * pad, rh, K.row, "BORDER", 2)
                    iy = iy - rh - 4
                end
            else
                local cols = (b.cols and #b.cols == n - 1) and b.cols or TABLE_COLS[n] or TABLE_COLS[3]
                local xs, x = {}, pad + 8
                for c = 1, n do xs[c] = x; x = x + (cols[c] or 0) + 10 end
                local lastW = W2 - pad - xs[n] - 8
                if b.head then
                    for c = 1, n do cv.Text("tiny", xs[c], iy, (c == n and lastW or cols[c]), b.head[c] or "", c == n and C.ink or C.label) end
                    iy = iy - 16
                end
                for _, r in ipairs(b.rows) do
                    local rh = 0
                    for c = 1, n do
                        local cell = r[c] or ""
                        if c == n and #r > n then cell = table.concat(r, " · ", n) end
                        local kind = c == 1 and "small" or (c == 2 and "smallBold" or "body")
                        local color = c == 1 and C.gold or C.ink
                        local _, h = cv.Text(kind, xs[c], iy - 6, c == n and lastW or cols[c], cell, color, c == n)
                        rh = math.max(rh, h)
                    end
                    rh = rh + 12
                    cv.Rect(pad, iy, W2 - 2 * pad, rh, K.row, "BORDER", 2)
                    iy = iy - rh - 4
                end
            end
        end
        if b.after then
            local _, h = cv.Text("small", pad, iy - 2, W2 - 2 * pad, b.after, C.label, true)
            iy = iy - h - 10
        end
        if b.items and #b.items > 0 then
            for i, it in ipairs(b.items) do
                cv.Text("head", pad + 8, iy, 24, b.numbered and (i .. ".") or "•", C.gold)
                local _, h = cv.Text("body", pad + 32, iy, W2 - 2 * pad - 40, it, C.ink, true)
                iy = iy - h - 6
            end
            iy = iy - 2
        end
        if b.link then
            local l = links.Get()
            l:SetPoint("TOPLEFT", child, "TOPLEFT", pad, iy)
            l.SetLabel(b.linkLabel); l.Pick(true); l.link = b.link; l.onLink = onLink
            l:SetWidth(#b.linkLabel * 7 + 30)
            Nav(l)
            iy = iy - 38
        end
        local h = top - iy + 4
        cv.Box(0, top, W2, h, C.panel, C.line)
        y = top - h - 10
    end
    return -y
end

local function LinkPool(child)
    return Pool(function()
        local b = Pill(child, 200, 30)
        b:SetScript("OnClick", function(self) if self.link and self.onLink then self.onLink(self.link) end end)
        return b
    end)
end

local function GuideBlocksOf(g, sec)
    return g and GT.GuideBlocks(g, sec) or { { title = "Guide not available", text = "Paste a guide code on the Loot Trail tab first." } }
end

panes.guide = {
    build = function(f)
        f.head = Card(f, CW, 62); f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        f.title = Txt(f.head, "title", CW - 200); f.title:SetPoint("TOPLEFT", f.head, "TOPLEFT", 16, -10)
        f.by = Txt(f.head, "small", CW - 200); f.by:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -2)
        f.paste = Btn(f.head, "Paste a new code", 140, 30); f.paste:SetPoint("RIGHT", f.head, "RIGHT", -14, 0)
        f.paste:SetScript("OnClick", function() win:Hide(); SlashCmdList.LOOTTRAILBETA("") end)
        f.tabs = {}
        local x = 0
        for i, sec in ipairs(GT.GUIDE_SECTIONS) do
            local w = #sec[1] * 7 + 30
            local b = Pill(f, w, 28)
            b.SetLabel(sec[1])
            b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -72)
            x = x + w + 6
            b:SetScript("OnClick", function() guideSec = i; Refresh() end)
            f.tabs[i] = b
        end
        f.scroll = Scroller(f, CW, CH - 112)
        f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -110)
        f.cv = Canvas(f.scroll.child)
        f.links = LinkPool(f.scroll.child)
    end,
    refresh = function(f)
        local g = Guide()
        f.title:SetText(g and g.title or "Guide")
        local by = {}
        if g and (g.madeBy or "") ~= "" then by[#by + 1] = "Made by " .. g.madeBy end
        if g and (g.updated or "") ~= "" then by[#by + 1] = "updated " .. g.updated end
        if g then by[#by + 1] = g.format == 2 and "loaded from a full guide code" or "loaded from a quest code" end
        f.by:SetText(table.concat(by, " · "))
        for i, b in ipairs(f.tabs) do b.Pick(i == guideSec); b:SetShown(g ~= nil); if g then Nav(b) end end
        Nav(f.paste)
        local h = DrawGuide(f.cv, f.links, f.scroll.child, CW - 16, GuideBlocksOf(g, guideSec), function(key) GT.WindowShow(key) end)
        f.scroll:SetVerticalScroll(0)
        f.scroll.Done(h)
    end,
}

-- The same guide view for the Loot Trail tab in the quest log: section pills that
-- wrap onto two rows when it's narrow, and the same cards. Sized from its parent.
function GT.GuideView(parent, onSection)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints(parent)
    v.pills = {}
    for i, sec in ipairs(GT.GUIDE_SECTIONS) do
        local b = Pill(v, #sec[1] * 7 + 26, 26)
        b.SetLabel(sec[1])
        -- Wide enough for the label as the font draws it ("Combat" was clipped).
        local sw = b.text.GetStringWidth and b.text:GetStringWidth()
        if type(sw) == "number" and sw > 0 then b:SetWidth(math.max(b:GetWidth() or 0, math.ceil(sw) + 28)) end
        b:SetScript("OnClick", function() if onSection then onSection(i) end end)
        v.pills[i] = b
    end
    local s = CreateFrame("ScrollFrame", nil, v)
    local child = CreateFrame("Frame", nil, s)
    child:SetSize(200, 1)
    s:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, v)
    bar:SetPoint("TOPLEFT", s, "TOPRIGHT", 4, 0); bar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 4, 0); bar:SetWidth(5)
    if bar.SetOrientation then bar:SetOrientation("VERTICAL") end
    local track = bar:CreateTexture(nil, "BACKGROUND"); track:SetAllPoints(); track:SetColorTexture(unpack(C.dark))
    local thumb = bar:CreateTexture(nil, "ARTWORK"); thumb:SetSize(5, 40); thumb:SetColorTexture(unpack(C.pickEdge))
    if bar.SetThumbTexture then bar:SetThumbTexture(thumb) end
    if bar.SetMinMaxValues then bar:SetMinMaxValues(0, 0) end
    bar:SetScript("OnValueChanged", function(_, val) s:SetVerticalScroll(val or 0) end)
    local range = 0
    local function To(val)
        val = math.max(0, math.min(range, val))
        s:SetVerticalScroll(val)
        if bar.SetValue then bar:SetValue(val) end
    end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) To((self:GetVerticalScroll() or 0) - d * 60) end)
    local cv = Canvas(child)
    local links = LinkPool(child)
    v.scroll = s
    function v.Draw(g, sec)
        local w = parent:GetWidth()
        if type(w) ~= "number" or w <= 0 then w = 400 end
        -- Pills, wrapping onto a new row when they run out of room. Laid out
        -- again only when the width changes: moving them under the controller's
        -- highlight made it jump off the tab you'd just picked.
        if v.laidW ~= w then
            v.laidW = w
            local x, y = 0, 0
            for _, b in ipairs(v.pills) do
                local bw = b:GetWidth() or 80
                if x > 0 and x + bw > w then x = 0; y = y - 32 end
                b:ClearAllPoints(); b:SetPoint("TOPLEFT", v, "TOPLEFT", x, y)
                x = x + bw + 6
            end
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", v, "TOPLEFT", 0, y - 36)
            s:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -12, 0)
        end
        for i, b in ipairs(v.pills) do b.Pick(i == sec) end
        local W2 = w - 12
        child:SetWidth(W2)
        local h = DrawGuide(cv, links, child, W2, GuideBlocksOf(g, sec), function(key)
            -- From the quest log's guide, the map closes first, as the Window button does.
            local inWin, f, hops = false, parent, 0
            while f and hops < 12 do
                if f == win then inWin = true; break end
                f = f.GetParent and f:GetParent() or nil
                hops = hops + 1
            end
            if not inWin and GT.OpenWindowFromLog then GT.OpenWindowFromLog(key) else GT.ToggleWindow(key, true) end
        end)
        child:SetHeight(math.max(1, h))
        local sh = s:GetHeight()
        if type(sh) ~= "number" or sh <= 0 then sh = 300 end
        range = math.max(0, h - sh)
        if bar.SetMinMaxValues then bar:SetMinMaxValues(0, range) end
        bar:SetShown(range > 0)
        To(0)
    end
    return v
end

-- Friends ------------------------------------------------------------------------------

local friendSel, friendBracket
local FRIEND_LEFT = LEFT_SLOTS
local FRIEND_RIGHT = RIGHT_SLOTS
local FEED_W, FEED_H = 230, 92
-- The feed sits in a grey-brown bar (the same as empty slots), its cards inset by FEED_PAD.
local FEED_PAD = 10
local FEED_VIEW = CW - 2 * FEED_PAD

local function InviteMenu(f, name)
    local m = f.menu
    m.name = name
    m.title:SetText(name)
    m:ClearAllPoints()
    local x, y = GetCursorPosition and GetCursorPosition()
    local scale = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if x and y and scale and scale > 0 then
        m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    else
        m:SetPoint("CENTER", f, "CENTER")
    end
    m:Show()
end

-- A compact slot: small box with the abbreviation, and the item's name.
local function MiniSlot(parent, w)
    local b = Fancy(Box(CreateFrame("Button", nil, parent)), 10)
    b:SetSize(w, 28)
    b.ab = Box(CreateFrame("Frame", nil, b)); b.ab:SetSize(22, 22); b.ab:SetPoint("LEFT", b, "LEFT", 4, 0)
    b.abText = Txt(b.ab, "tiny"); b.abText:SetPoint("CENTER", b.ab, "CENTER", 0, 0); b.abText:SetJustifyH("CENTER")
    b.name = Txt(b, "smallBold", w - 36); b.name:SetPoint("LEFT", b.ab, "RIGHT", 6, 0)
    b:SetScript("OnEnter", Tip); b:SetScript("OnLeave", Untip)
    function b.Fill(slot, r)
        b.abText:SetText(ABBR[slot] or "")
        local c = not r and C.off or (r.have and C.good or C.gold)
        local edge = not r and K.emptyEdge or (r.have and K.haveEdge or C.pickEdge)
        b.Paint(r and r.have and K.haveBg or C.panel, edge)
        b.ab.Paint(C.dark, edge)
        b.abText:SetTextColor(c[1], c[2], c[3])
        b.name:SetText(r and r.name or SlotLabel(slot)); b.name:SetTextColor(c[1], c[2], c[3])
        b:SetAlpha(r and 1 or 0.45)
        b.itemID = r and r.itemID or nil
        b.itemName = r and r.name or nil
        b.tipText = r and nil or (SlotLabel(slot) .. ": no guide item")
    end
    return b
end

panes.friends = {
    build = function(f)
        local t = Txt(f, "tab"); t:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); t:SetText("Recent gear"); t:SetTextColor(unpack(PAPER_TITLE))
        local n = Txt(f, "small"); n:SetPoint("BOTTOMLEFT", t, "BOTTOMRIGHT", 10, 1); n:SetText("Keeps the last 20 pickups. Older ones drop off."); n:SetTextColor(unpack(PAPER_TEXT))
        -- The feed: cards side by side, scrolling sideways, with a thin bar under them.
        local bar = Fancy(Box(CreateFrame("Frame", nil, f)))
        bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -24); bar:SetSize(CW, FEED_H + 2 * FEED_PAD + 11)
        bar.Paint(K.drop, K.dropEdge)   -- a little lighter than the empty slots
        f.feedBar = bar
        local fs = CreateFrame("ScrollFrame", nil, f)
        fs:SetPoint("TOPLEFT", bar, "TOPLEFT", FEED_PAD, -FEED_PAD); fs:SetSize(FEED_VIEW, FEED_H)
        f.feedRow = CreateFrame("Frame", nil, fs); f.feedRow:SetSize(FEED_VIEW, FEED_H); fs:SetScrollChild(f.feedRow)
        f.feedScroll = fs
        local sl = CreateFrame("Slider", nil, f)
        sl:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -6); sl:SetSize(FEED_VIEW, 5)
        if sl.SetOrientation then sl:SetOrientation("HORIZONTAL") end
        local track = sl:CreateTexture(nil, "BACKGROUND"); track:SetAllPoints(); track:SetColorTexture(unpack(C.panel))
        local thumb = sl:CreateTexture(nil, "ARTWORK"); thumb:SetSize(80, 5); thumb:SetColorTexture(unpack(C.pickEdge))
        if sl.SetThumbTexture then sl:SetThumbTexture(thumb) end
        if sl.SetMinMaxValues then sl:SetMinMaxValues(0, 0) end
        sl:SetScript("OnValueChanged", function(_, v) fs:SetHorizontalScroll(v or 0) end)
        f.slider = sl
        fs:EnableMouseWheel(true)
        fs:SetScript("OnMouseWheel", function(_, d)
            local max = math.max(0, (f.feedRow:GetWidth() or 0) - FEED_VIEW)
            local v = math.max(0, math.min(max, (fs:GetHorizontalScroll() or 0) - d * 120))
            fs:SetHorizontalScroll(v)
            if sl.SetValue then sl:SetValue(v) end
        end)
        f.feedEmpty = Txt(f, "small"); f.feedEmpty:SetPoint("TOPLEFT", fs, "TOPLEFT", 4, -36)
        f.cards = Pool(function()
            local c = Card(f.feedRow, FEED_W, FEED_H)
            c.who = Txt(c, "small", FEED_W - 28); c.who:SetPoint("TOPLEFT", c, "TOPLEFT", 14, -12)
            c.item = Txt(c, "head", FEED_W - 28); c.item:SetPoint("TOPLEFT", c.who, "BOTTOMLEFT", 0, -3); c.item:SetTextColor(unpack(C.good))
            c.where = Txt(c, "tiny", FEED_W - 28); c.where:SetPoint("TOPLEFT", c.item, "BOTTOMLEFT", 0, -3); c.where:SetTextColor(unpack(C.label))
            c.when = Txt(c, "tiny", FEED_W - 28); c.when:SetPoint("TOPLEFT", c.where, "BOTTOMLEFT", 0, -3)
            c:EnableMouse(true)
            c:SetScript("OnEnter", Tip); c:SetScript("OnLeave", Untip)
            return c
        end)
        -- Friends list.
        local LY = -24 - (FEED_H + 2 * FEED_PAD + 11) - 18
        local lh = Txt(f, "tab"); lh:SetPoint("TOPLEFT", f, "TOPLEFT", 0, LY); lh:SetText("Friends with Loot Trail"); lh:SetTextColor(unpack(PAPER_TITLE))
        f.listEmpty = Txt(f, "small", 300); f.listEmpty:SetPoint("TOPLEFT", lh, "BOTTOMLEFT", 0, -10); f.listEmpty:SetTextColor(unpack(PAPER_TEXT))
        if f.listEmpty.SetWordWrap then f.listEmpty:SetWordWrap(true) end
        f.listEmpty:SetText("No friends with Loot Trail yet. Friends show up here once they have Loot Trail (Beta) too and are online.")
        f.list = Pool(function()
            local b = Fancy(Box(CreateFrame("Button", nil, f)))
            b:SetSize(300, 62)
            if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.05)
            b.nameText = Txt(b, "head", 270); b.nameText:SetPoint("TOPLEFT", b, "TOPLEFT", 14, -9)
            b.line = Txt(b, "small", 270); b.line:SetPoint("TOPLEFT", b.nameText, "BOTTOMLEFT", 0, -2)
            b.status = Txt(b, "small", 270); b.status:SetPoint("TOPLEFT", b.line, "BOTTOMLEFT", 0, -2)
            b:SetScript("OnClick", function(self, button)
                friendSel = self.friend; friendBracket = nil
                if button == "RightButton" then InviteMenu(f, self.friend) end
                Refresh()
            end)
            return b
        end)
        f.listY = LY - 22
        -- The picked friend's gear, compact.
        local SX = 312
        local SW = CW - SX
        local sheet = Card(f, SW, CH + LY - 2)
        sheet:SetPoint("TOPLEFT", f, "TOPLEFT", SX, LY + 4)
        f.sheet = sheet
        f.name = Txt(sheet, "big"); f.name:SetPoint("TOPLEFT", sheet, "TOPLEFT", 16, -14); f.name:SetTextColor(1, 1, 1)
        f.line = Txt(sheet, "small", SW - 200); f.line:SetPoint("BOTTOMLEFT", f.name, "BOTTOMRIGHT", 10, 1)
        f.chipHost = CreateFrame("Frame", nil, sheet); f.chipHost:SetSize(280, 24); f.chipHost:SetPoint("TOPLEFT", sheet, "TOPLEFT", 16, -44)
        f.chips = Chips(f.chipHost, function(b) friendBracket = b; Refresh() end)
        f.count = Txt(sheet, "small"); f.count:SetPoint("TOPRIGHT", sheet, "TOPRIGHT", -16, -49); f.count:SetJustifyH("RIGHT")
        f.count:SetTextColor(unpack(C.ink))
        local colW = math.floor((SW - 32 - 210 - 16) / 2)
        f.minis = {}
        for i, s in ipairs(FRIEND_LEFT) do
            local b = MiniSlot(sheet, colW); b:SetPoint("TOPLEFT", sheet, "TOPLEFT", 16, -78 - (i - 1) * 32); f.minis[s] = b
        end
        for i, s in ipairs(FRIEND_RIGHT) do
            local b = MiniSlot(sheet, colW); b:SetPoint("TOPLEFT", sheet, "TOPLEFT", 16 + colW + 8 + 210 + 8, -78 - (i - 1) * 32); f.minis[s] = b
        end
        local mw = Box(CreateFrame("Frame", nil, sheet)); mw:SetSize(210, 9 * 32 - 4); mw:SetPoint("TOPLEFT", sheet, "TOPLEFT", 16 + colW + 8, -78)
        mw.Paint(K.model, C.line); GreyWell(mw); Fancy(mw)
        f.classIcon = mw:CreateTexture(nil, "ARTWORK"); f.classIcon:SetSize(96, 96); f.classIcon:SetPoint("CENTER", mw, "CENTER", 0, 14)
        f.short = Txt(mw, "small", 190); f.short:SetPoint("TOP", f.classIcon, "BOTTOM", 0, -10); f.short:SetJustifyH("CENTER")
        f.sheetEmpty = Txt(sheet, "small", SW - 32); f.sheetEmpty:SetPoint("TOPLEFT", sheet, "TOPLEFT", 16, -80)
        if f.sheetEmpty.SetWordWrap then f.sheetEmpty:SetWordWrap(true) end
        -- Right-click menu on a friend.
        local m = Box(CreateFrame("Frame", nil, UIParent))
        m:SetSize(160, 66); m:SetFrameStrata("DIALOG"); m:Hide()
        m.Paint(C.panel, C.gold)
        m.title = Txt(m, "head", 140); m.title:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -8)
        local inv = Btn(m, "Invite to group", 140, 26); inv:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -30)
        inv:SetScript("OnClick", function() GT.InviteFriend(m.name); m:Hide() end)
        m:SetScript("OnShow", function() if C_Timer then C_Timer.After(6, function() m:Hide() end) end end)
        f.menu = m
        f:SetScript("OnHide", function() m:Hide() end)
    end,
    refresh = function(f)
        local db = GT.FriendsDB()
        -- Feed.
        f.cards.Reset()
        for i, e in ipairs(db.feed) do
            local c = f.cards.Get()
            c:SetPoint("TOPLEFT", f.feedRow, "TOPLEFT", (i - 1) * (FEED_W + 10), 0)
            c.who:SetText((e.who or "") .. " got")
            c.item:SetText(e.item or "")
            c.where:SetText(e.where or "")
            c.when:SetText(GT.FriendsAgo(e.at))
            c.itemID, c.itemName = e.id, e.item
        end
        local width = math.max(FEED_VIEW, #db.feed * (FEED_W + 10) - 10)
        f.feedRow:SetWidth(width)
        if f.slider.SetMinMaxValues then f.slider:SetMinMaxValues(0, math.max(0, width - FEED_VIEW)) end
        f.slider:SetShown(width > FEED_VIEW)
        f.feedEmpty:SetText(#db.feed == 0 and "Nothing yet. Guide items you and your friends pick up show here." or "")
        -- Friends list.
        local names, online = GT.FriendNames()
        if friendSel and not db.friends[friendSel] then friendSel = nil end
        friendSel = friendSel or names[1]
        f.list.Reset()
        for i, name in ipairs(names) do
            if i > 6 then break end
            local b = f.list.Get()
            local st, fr = db.friends[name], online[name]
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, f.listY - (i - 1) * 68)
            b.nameText:SetText(name)
            b.line:SetText(((st.title or "") ~= "" and st.title or ClassName(st.class)) .. " · Level " .. (st.level or "?"))
            if fr.online then
                b.status:SetText("Online"); b.status:SetTextColor(unpack(C.good))
            else
                b.status:SetText("Offline · seen " .. GT.FriendsAgo(st.seen)); b.status:SetTextColor(unpack(C.label))
            end
            b.friend = name
            b.picked = name == friendSel
            if b.picked then b.Paint(C.pickBg, C.gold) else b.Paint(C.panel, C.line) end
            Nav(b)
        end
        f.listEmpty:SetShown(#names == 0)
        -- Gear sheet.
        local st = friendSel and db.friends[friendSel]
        f.sheet:SetShown(st ~= nil)
        if not st then return end
        local now = GT.BracketNow(st.level)
        friendBracket = friendBracket or now
        f.chips.Set(friendBracket, now)
        for _, c in ipairs(f.chips) do Nav(c) end
        f.name:SetText(friendSel)
        f.line:SetText(((st.title or "") ~= "" and st.title or ClassName(st.class)) .. " · Level " .. (st.level or "?") .. " · working towards " .. BracketLabel(now) .. " gear")
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[string.upper(st.class or "")]
        if coords then
            f.classIcon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
            f.classIcon:SetTexCoord(unpack(coords)); f.classIcon:Show()
        else
            f.classIcon:Hide()
        end
        f.short:SetText(ClassName(st.class) .. " · Level " .. (st.level or "?"))
        local gear = st.format == 2
        for _, b in pairs(f.minis) do b:SetShown(gear) end
        f.sheetEmpty:SetShown(not gear)
        if not gear then
            f.count:SetText("")
            f.sheetEmpty:SetText("Guide not available: " .. friendSel .. "'s guide code has no gear slots. They need a full guide code from jemxas.github.io/Loot-Trail.")
            return
        end
        local bySlot, have, total = {}, 0, 0
        for _, r in ipairs(st.rows) do
            if r.bracket == friendBracket and not bySlot[r.slot] then
                bySlot[r.slot] = r
                total = total + 1
                if r.have then have = have + 1 end
            end
        end
        for slot, b in pairs(f.minis) do b.Fill(slot, bySlot[slot]) end
        f.count:SetText(Hex("GOOD", GOOD) .. have .. "|r of " .. total .. " collected for " .. BracketLabel(friendBracket))
    end,
}

-- Current group: dungeons --------------------------------------------------------------

local preview          -- kept for older callers: a dungeon picked in the overview
local runView          -- true: Current run, false: Dungeons overview, nil: picked by whether you're in one

function GT.DungeonKey(name) return Norm(name) end

-- A boss's items, drawn on a canvas: name on the left, items with who needs them on the right.
local function DrawBosses(cv, chips, x, y, w, D, withCount, groupSize)
    for _, bn in ipairs(D.bossOrder) do
        local B = D.bosses[bn]
        local people = {}
        for _, ik in ipairs(B.order) do for _, n in ipairs(B.items[ik].who) do people[n] = true end end
        local np = 0
        for _ in pairs(people) do np = np + 1 end
        local label = bn .. (withCount and ("  ·  " .. np .. " of " .. groupSize) or "")
        cv.Text("smallBold", x, y - 6, 180, label, C.ink, true)
        local iy = y
        for _, ik in ipairs(B.order) do
            local I = B.items[ik]
            local clash = #I.who > 1
            local rh = clash and 44 or 30
            cv.Box(x + 190, iy, w - 190, rh, clash and K.clashBg or K.row, clash and K.clash or K.rowEdge, "BORDER", false)
            cv.Text("head", x + 200, iy - 7, w - 190 - 30 - #I.who * 60, I.name or "", C.gold)
            if clash then
                cv.Text("small", x + 200, iy - 25, w - 190 - 30 - #I.who * 60, Join(I.who):gsub(", ([^,]*)$", " and %1") .. " both want this. Sort it out before the pull.", K.clash)
            end
            local cx = x + w - 10
            for k = #I.who, 1, -1 do
                local c = chips.Get()
                c.Set(I.who[k], C.ink, K.row, C.line)
                cx = cx - c:GetWidth()
                c:SetPoint("TOPLEFT", cv.host, "TOPLEFT", cx, iy - (rh - 20) / 2)
                cx = cx - 4
            end
            iy = iy - rh - 4
        end
        y = math.min(iy, y - 30) - 4
    end
    return y
end

local function LevelsLine(D, groupSize)
    local lo, hi = D.level, D.maxLevel
    local range = lo and ((hi and hi > lo) and ("Levels " .. lo .. " to " .. hi) or ("Level " .. lo .. "+")) or "Any level"
    local fit
    if #D.under == 0 then fit = "Right level for everyone"
    elseif #D.ready == 0 then fit = "Too high for your group"
    else
        local t = {}
        for _, p in ipairs(D.under) do t[#t + 1] = p.name .. " is " .. ((D.level or 0) - (p.level or 0)) .. " under" end
        fit = table.concat(t, ", ")
    end
    return range .. " · " .. fit, #D.under > 0
end

-- A row you click to open (dungeons and quests).
local function OpenRow(parent, w, onClick)
    local b = Fancy(Box(CreateFrame("Button", nil, parent)))
    b:SetSize(w, 50)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.04)
    b.rank = Txt(b, "big"); b.rank:SetPoint("LEFT", b, "LEFT", 16, 0); b.rank:SetTextColor(1, 1, 1)
    b.title = Txt(b, "head", 240); b.title:SetPoint("TOPLEFT", b, "TOPLEFT", 46, -9)
    b.sub = Txt(b, "tiny", 240); b.sub:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -2)
    b.bar = Bar(b, 10); b.bar:SetPoint("LEFT", b, "LEFT", 300, 0); b.bar:SetWidth(w - 300 - 250 - 40)
    b.split = Txt(b, "small", 236); b.split:SetPoint("LEFT", b, "RIGHT", -280, 6); b.split:SetTextColor(unpack(C.ink))
    if b.split.SetWordWrap then b.split:SetWordWrap(true) end
    b.tag = ChipFrame(b); b.tag:SetPoint("TOPLEFT", b.split, "BOTTOMLEFT", 0, -3)
    b.arrow = Arrow(b); b.arrow:SetPoint("RIGHT", b, "RIGHT", -16, 0)
    b:SetScript("OnClick", onClick)
    return b
end

-- The dungeon map on Current run: the floor's map art with each boss's head shot
-- where it stands. Bosses with drops on someone's guide get a gold ring; hover (or
-- the controller) shows who needs what, and clicking one finds it in the list.
local MAP_W = 452
local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local mapFloor = {}      -- dungeon name -> the floor picked
local selBoss            -- the boss picked on the map
local function Round(tex, parent)
    if not (parent.CreateMaskTexture and tex.AddMaskTexture) then return end
    local m = parent:CreateMaskTexture()
    if not m then return end
    m:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    tex:AddMaskTexture(m)
end
-- Which floor to show: the one picked, else the one you're on, else the one with the
-- most bosses someone needs.
local function PickFloor(data, D, dname)
    local pick = mapFloor[dname]
    if pick and data.floors[pick] then return pick end
    pick = GT.DungeonMapFloor and GT.DungeonMapFloor(data)
    if pick then return pick end
    local best, bestN = 1, -1
    for i, fl in ipairs(data.floors) do
        local c = 0
        for _, bo in ipairs(fl.bosses) do
            for _, bn in ipairs(D and D.bossOrder or {}) do if GT.MapSame(bn, bo.name) then c = c + 1 end end
        end
        if c > bestN then best, bestN = i, c end
    end
    return best
end

-- Bosses killed this run. Saved, so a /reload or a corpse run keeps them; leaving
-- the instance (alive) or going into another dungeon starts clean.
local function RunKills()
    LootTrailBetaDB = LootTrailBetaDB or {}
    LootTrailBetaDB.runKills = LootTrailBetaDB.runKills or { bosses = {} }
    return LootTrailBetaDB.runKills
end
function GT.BossDone(dname, boss)
    local k = RunKills()
    if not (dname and boss) or not k.dungeon or not GT.MapSame(k.dungeon, dname) then return false end
    for n in pairs(k.bosses or {}) do if GT.MapSame(n, boss) then return true end end
    return false
end
function GT.ResetRun()
    local k = RunKills()
    k.dungeon, k.bosses, k.out = nil, {}, nil
end
-- Called on every loading screen. Leaving the instance ends the run: the checks
-- clear. The one exception is a corpse run: dying inside and releasing puts you
-- outside as a ghost, and that's still the same run, so the checks stay for the
-- way back in. Going into another dungeon always starts over.
local function Ghost()
    local ok, g = pcall(UnitIsDeadOrGhost, "player")
    return ok and g == true
end
local function RunZoned(inside)
    local k = RunKills()
    if inside then
        if k.dungeon and not GT.MapSame(k.dungeon, inside) then k.bosses = {} end
        if not k.dungeon or not GT.MapSame(k.dungeon, inside) then k.dungeon = inside end
        k.out = nil
    elseif k.dungeon and not k.out then
        k.out = true
        if not Ghost() then
            k.bosses = {}   -- left alive: this run is over
        end
    end
end
GT.RunZoned = RunZoned
local UpdateMini   -- below
-- Something died: if it's one of this dungeon's bosses, it's done.
function GT.MarkKill(name)
    local inside = InstanceName()
    if not (inside and name) then return false end
    RunZoned(inside)
    local hit
    local data = GT.DungeonMap and GT.DungeonMap(inside)
    for _, fl in ipairs(data and data.floors or {}) do
        for _, b in ipairs(fl.bosses) do if GT.MapSame(b.name, name) then hit = b.name end end
    end
    if not hit then
        for _, D in ipairs(GT.PlanDungeons(People())) do
            if Matches(D.name, inside) then
                for _, bn in ipairs(D.bossOrder) do if GT.MapSame(bn, name) then hit = bn end end
            end
        end
    end
    if not hit then return false end
    local k = RunKills()
    k.bosses = k.bosses or {}
    k.bosses[hit] = true
    if win and win:IsShown() then Refresh() end
    if UpdateMini then UpdateMini() end
    return true
end

local ZOOM_MAX = 4
local function MapPanel(parent, w, h)
    local p = Fancy(Box(CreateFrame("Frame", nil, parent)))
    p:SetSize(w, h)
    p.Paint(C.panel, C.line)
    p.title = Txt(p, "head", w - 200); p.title:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -10)
    p.note = Txt(p, "tiny", w - 24); p.note:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 9); p.note:SetTextColor(unpack(C.label))
    p.floors = Pool(function()
        local b = Pill(p, 90, 24)
        b:SetScript("OnClick", function(self) mapFloor[p.dname] = self.index; Refresh() end)
        return b
    end)
    -- The view: a window onto the map, which can be zoomed and dragged around in it.
    local aw, ah = w - 24, h - 40 - 26
    p.view = CreateFrame("Frame", nil, p)
    p.view:SetSize(aw, ah)
    p.view:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -38)
    if p.view.SetClipsChildren then p.view:SetClipsChildren(true) end
    local back = p.view:CreateTexture(nil, "BACKGROUND"); back:SetAllPoints(); back:SetColorTexture(0.06, 0.05, 0.04, 1)
    local edge = p:CreateTexture(nil, "BORDER"); edge:SetColorTexture(unpack(C.line))
    edge:SetPoint("TOPLEFT", p.view, "TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", p.view, "BOTTOMRIGHT", 1, -1)
    p.art = CreateFrame("Frame", nil, p.view)
    p.tiles, p.dots = {}, {}
    p.z, p.ox, p.oy = 1, 0, 0
    -- Where the map sits in the view: zoomed out it's centred; zoomed in it can't be
    -- dragged past its edges.
    local function Place()
        local W, H = (p.dw or aw) * p.z, (p.dh or ah) * p.z
        if W <= aw then p.ox = (aw - W) / 2 else p.ox = math.min(0, math.max(aw - W, p.ox)) end
        if H <= ah then p.oy = (ah - H) / 2 else p.oy = math.min(0, math.max(ah - H, p.oy)) end
        p.art:ClearAllPoints()
        p.art:SetSize(W, H)
        p.art:SetPoint("TOPLEFT", p.view, "TOPLEFT", p.ox, -p.oy)
    end
    p.Place = Place
    -- Zoom by a step, keeping the spot at (cx, cy) in the view where it is.
    local function Zoom(factor, cx, cy)
        if not p.data then return end
        local W, H = p.dw * p.z, p.dh * p.z
        cx, cy = cx or aw / 2, cy or ah / 2
        local rx, ry = (cx - p.ox) / W, (cy - p.oy) / H
        p.z = math.max(1, math.min(ZOOM_MAX, p.z * factor))
        p.ox, p.oy = cx - rx * p.dw * p.z, cy - ry * p.dh * p.z
        p.Draw(p.data, p.D, p.dname)
    end
    p.Zoom = Zoom
    local function CursorInView()
        if not (GetCursorPosition and p.view.GetLeft) then return nil end
        local x, y = GetCursorPosition()
        local sc = p.view:GetEffectiveScale() or 1
        local l, t = p.view:GetLeft(), p.view:GetTop()
        if not (x and l and t) then return nil end
        return x / sc - l, t - y / sc
    end
    -- Mouse: the wheel zooms where you point, dragging moves the map.
    p.view:EnableMouse(true)
    if p.view.EnableMouseWheel then p.view:EnableMouseWheel(true) end
    p.view:SetScript("OnMouseWheel", function(_, delta)
        local cx, cy = CursorInView()
        Zoom(delta > 0 and 1.25 or 0.8, cx, cy)
    end)
    p.view:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or p.z <= 1 then return end
        local cx, cy = CursorInView()
        if not cx then return end
        p.drag = { cx, cy, p.ox, p.oy }
    end)
    p.view:SetScript("OnMouseUp", function() p.drag = nil end)
    p.view:SetScript("OnUpdate", function()
        if not p.drag then return end
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then p.drag = nil; return end
        local cx, cy = CursorInView()
        if not cx then return end
        p.ox, p.oy = p.drag[3] + (cx - p.drag[1]), p.drag[4] + (cy - p.drag[2])
        Place()
    end)
    -- Buttons (for the controller too): zoom in, out, fit; the route on or off.
    local function Small(label, tipTitle, tipText, fn)
        local b = Pill(p, 30, 24); b.SetLabel(label); b:SetSize(label:len() > 1 and 46 or 28, 24)
        b:SetScript("OnClick", fn)
        if GT.ButtonTip then GT.ButtonTip(b, tipTitle, { tipText }) end
        return b
    end
    p.zin = Small("+", "Zoom in", "Click (or A): closer. The mouse wheel zooms too.", function() Zoom(1.5) end)
    p.zout = Small("-", "Zoom out", "Click (or A): further out.", function() Zoom(1 / 1.5) end)
    p.zfit = Small("Fit", "Fit", "Click (or A): the whole floor again.", function() p.z = 1; if p.data then p.Draw(p.data, p.D, p.dname) end end)
    p.route = Small("Route", "Route", "Click (or A): show or hide the bosses in the order you meet them.", function()
        GT.SetOpt("runRoute", not GT.Opt("runRoute")); if p.data then p.Draw(p.data, p.D, p.dname) end
    end)
    p.pins = Pool(function()
        local b = CreateFrame("Button", nil, p.art)
        b:SetSize(36, 36)
        b:SetFrameLevel(p.art:GetFrameLevel() + 5)
        b.ring = b:CreateTexture(nil, "ARTWORK", nil, 1); b.ring:SetAllPoints(); Round(b.ring, b)
        b.face = b:CreateTexture(nil, "ARTWORK", nil, 2)
        b.face:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3); b.face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
        if b.face.SetTexCoord then b.face:SetTexCoord(0.25, 0.75, 0, 1) end   -- the head, from the journal's wide portrait
        Round(b.face, b)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.18); Round(b.hl, b)
        -- Its number in the route: a small badge at the lower right.
        b.badge = CreateFrame("Frame", nil, b)
        b.badge:SetSize(16, 16); b.badge:SetPoint("CENTER", b, "BOTTOMRIGHT", -3, 3)
        b.badge:SetFrameLevel(b:GetFrameLevel() + 2)
        b.badge.bg = b.badge:CreateTexture(nil, "ARTWORK"); b.badge.bg:SetAllPoints(); b.badge.bg:SetColorTexture(0.12, 0.09, 0.06, 1); Round(b.badge.bg, b.badge)
        b.badge.num = Txt(b.badge, "tiny"); b.badge.num:SetPoint("CENTER", b.badge, "CENTER", 0, 0); b.badge.num:SetJustifyH("CENTER")
        -- Killed this run: a check over the head shot.
        b.check = b:CreateTexture(nil, "OVERLAY", nil, 3)
        b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        b.check:SetPoint("CENTER", b, "CENTER", 0, 0); b.check:SetSize(22, 22)
        b:SetScript("OnEnter", function(self)
            -- Zoomed in and this boss is out of sight (the controller moved here): bring it in.
            if p.z > 1 and self.mx then
                local W, H = p.dw * p.z, p.dh * p.z
                local px, py = p.ox + self.mx * W, p.oy + self.my * H
                if px < 20 or px > aw - 20 or py < 20 or py > ah - 20 then
                    p.ox, p.oy = aw / 2 - self.mx * W, ah / 2 - self.my * H
                    Place()
                end
            end
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText((self.order and (self.order .. ". ") or "") .. (self.boss or ""), 1, 1, 1)
            if self.done then GameTooltip:AddLine("Done this run.", C.good[1], C.good[2], C.good[3]) end
            if self.needs and #self.needs.order > 0 then
                for _, ik in ipairs(self.needs.order) do
                    local I = self.needs.items[ik]
                    GameTooltip:AddDoubleLine(I.name or "", Join(I.who), C.gold[1], C.gold[2], C.gold[3], 1, 1, 1)
                end
                GameTooltip:AddLine("Click to find it in the list.", C.label[1], C.label[2], C.label[3])
            else
                GameTooltip:AddLine("Nothing here on anyone's guide.", C.label[1], C.label[2], C.label[3])
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", Untip)
        b:SetScript("OnClick", function(self)
            selBoss = (selBoss ~= self.planName) and self.planName or nil
            Refresh()
            if selBoss and p.onPick then p.onPick(selBoss) end
        end)
        return b
    end)
    -- Draw a dungeon's map: data from GT.DungeonMap, D = the loot plan for it (or nil).
    function p.Draw(data, D, dname)
        -- A new dungeon or floor starts zoomed out.
        local n = #data.floors
        local pick = PickFloor(data, D, dname)
        local key = tostring(dname) .. "#" .. pick
        if key ~= p.key then p.key, p.z, p.ox, p.oy = key, 1, 0, 0 end
        p.data, p.D, p.dname = data, D, dname
        p.floors.Reset(); p.pins.Reset()
        for _, t in ipairs(p.tiles) do t:Hide() end
        for _, t in ipairs(p.dots) do t:Hide() end
        local fl = data.floors[pick]
        p.title:SetText(n > 1 and (fl.name or ("Floor " .. pick)) or "Map")
        -- Along the top, right to left: floor buttons, then Fit, -, +, Route.
        local fx = w - 12
        if n > 1 then
            for i = n, 1, -1 do
                local b = p.floors.Get()
                b.index = i
                b.SetLabel(tostring(i))
                b:SetSize(30, 24)
                fx = fx - 30
                b:SetPoint("TOPLEFT", p, "TOPLEFT", fx, -8)
                fx = fx - 4
                b.Pick(i == pick)
                Nav(b)
            end
            fx = fx - 8
        end
        for _, b in ipairs({ p.zfit, p.zout, p.zin, p.route }) do
            local bw = b:GetWidth() or 30
            fx = fx - bw
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", p, "TOPLEFT", fx, -8)
            fx = fx - 4
            Nav(b)
        end
        p.zfit.Pick(false); p.zin.Pick(false); p.zout.Pick(false)
        p.title:SetWidth(math.max(60, fx - 12))
        p.route.Pick(GT.Opt("runRoute") and true or false)
        -- Fit the floor in the view, then zoom.
        local sc = math.min(aw / fl.w, ah / fl.h)
        p.dw, p.dh = fl.w * sc, fl.h * sc
        Place()
        local W, H = p.dw * p.z, p.dh * p.z
        local ts = sc * p.z
        local function Tile(i)
            local t = p.tiles[i]
            if not t then t = p.art:CreateTexture(nil, "ARTWORK"); p.tiles[i] = t end
            t:ClearAllPoints()
            if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end
            if t.SetDrawLayer then t:SetDrawLayer("ARTWORK", 0) end
            t:SetAlpha(1)
            t:Show()
            return t
        end
        local used = 0
        if fl.image then
            -- One picture (Dungeon Journal's drawn maps): just its visible part.
            local t = Tile(1); used = 1
            t:SetTexture(fl.image)
            t:SetAllPoints(p.art)
            if t.SetTexCoord then t:SetTexCoord(0, fl.texRight or 1, 0, fl.texBottom or 1) end
        else
            for i, fid in ipairs(fl.tex) do
                local t = Tile(i); used = i
                local col, row = (i - 1) % fl.cols, math.floor((i - 1) / fl.cols)
                t:SetTexture(fid)
                t:SetSize(fl.tileW * ts, fl.tileH * ts)
                t:SetPoint("TOPLEFT", p.art, "TOPLEFT", col * fl.tileW * ts, -row * fl.tileH * ts)
            end
        end
        -- Small fixes Dungeon Journal lays over the game's pictures.
        for _, pt in ipairs(fl.patches or {}) do
            used = used + 1
            local t = Tile(used)
            t:SetTexture(pt.tex)
            if t.SetDrawLayer then t:SetDrawLayer("ARTWORK", 1) end
            t:SetPoint("TOPLEFT", p.art, "TOPLEFT", pt.x0 * W, -pt.y0 * H)
            t:SetPoint("BOTTOMRIGHT", p.art, "TOPLEFT", pt.x1 * W, -pt.y1 * H)
            t:SetAlpha(pt.alpha or 1)
        end
        -- Route numbers run on across floors, in the order Dungeon Journal (or the game) lists them.
        local first = 1
        for i = 1, pick - 1 do first = first + #data.floors[i].bosses end
        local showRoute = GT.Opt("runRoute")
        -- The route: dots from each boss to the next one on this floor.
        if showRoute then
            local nd = 0
            for i = 1, #fl.bosses - 1 do
                local a, b = fl.bosses[i], fl.bosses[i + 1]
                local x1, y1, x2, y2 = a.x * W, a.y * H, b.x * W, b.y * H
                local dist = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
                local steps = math.floor(dist / 9)
                for k = 1, steps - 1 do
                    local f = k / steps
                    local px, py = x1 + (x2 - x1) * f, y1 + (y2 - y1) * f
                    -- Not under the head shots themselves.
                    if math.sqrt((px - x1) ^ 2 + (py - y1) ^ 2) > 20 and math.sqrt((px - x2) ^ 2 + (py - y2) ^ 2) > 20 then
                        nd = nd + 1
                        local d = p.dots[nd]
                        if not d then d = p.art:CreateTexture(nil, "OVERLAY"); p.dots[nd] = d; Round(d, p.art) end
                        d:SetSize(5, 5)
                        d:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.9)
                        d:ClearAllPoints(); d:SetPoint("CENTER", p.art, "TOPLEFT", px, -py)
                        d:Show()
                    end
                end
            end
        end
        -- The bosses.
        local needed = 0
        for idx, bo in ipairs(fl.bosses) do
            local b = p.pins.Get()
            local planName
            for _, bn in ipairs(D and D.bossOrder or {}) do if GT.MapSame(bn, bo.name) then planName = bn end end
            b.boss, b.planName = bo.name, planName
            b.mx, b.my = bo.x, bo.y
            b.order = first + idx - 1
            b.needs = planName and D.bosses[planName] or nil
            local on = b.needs ~= nil
            if on then needed = needed + 1 end
            local size = (planName and planName == selBoss) and 44 or (on and 38 or 30)
            b:SetSize(size, size)
            local ring = (planName and planName == selBoss) and { 1, 0.93, 0.6 } or (on and C.gold or { 0.35, 0.30, 0.24 })
            b.ring:SetColorTexture(ring[1], ring[2], ring[3], 1)
            b.face:SetTexture(bo.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            if b.face.SetTexCoord then
                if data.source == "journal" or not bo.icon then b.face:SetTexCoord(0.06, 0.94, 0.06, 0.94)
                else b.face:SetTexCoord(0.25, 0.75, 0, 1) end   -- the game's journal portraits are wide
            end
            b.done = GT.BossDone(dname, bo.name)
            if b.face.SetDesaturated then b.face:SetDesaturated(b.done or not on) end
            b.face:SetAlpha(b.done and 0.45 or (on and 1 or 0.8))
            if b.done then b.ring:SetColorTexture(0.30, 0.42, 0.30, 1) end
            b.check:SetShown(b.done)
            b.badge:SetShown(showRoute and true or false)
            b.badge.num:SetText(tostring(b.order))
            b.badge.num:SetTextColor(on and C.gold[1] or 0.85, on and C.gold[2] or 0.8, on and C.gold[3] or 0.7)
            b:ClearAllPoints()
            b:SetPoint("CENTER", p.art, "TOPLEFT", bo.x * W, -bo.y * H)
            Nav(b)
        end
        local zoomNote = p.z > 1 and "  Drag to look around." or "  Scroll or + to zoom."
        if data.source == "journal" then
            p.note:SetText("Map and boss spots from Dungeon Journal. Gold ring: drops someone needs (" .. needed .. " here)." .. zoomNote)
        elseif #fl.bosses == 0 then
            p.note:SetText("No bosses on this floor.")
        else
            p.note:SetText("Gold ring: drops someone needs (" .. needed .. " here)." .. zoomNote)
        end
    end
    return p
end

panes.dungeons = {
    build = function(f)
        f.party = PartyChips(f, 0, CW - 110 - 6 - 150 - 6 - CHECK_W - 12)   -- clear of the three buttons on the right
        GT.DungeonsPartyChips = function() return f.party, CW - 110 - 6 - 150 - 6 - CHECK_W - 12 end
        f.segRun = Pill(f, 110, 28); f.segRun.SetLabel("Current run"); f.segRun:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        f.segOver = Pill(f, 150, 28); f.segOver.SetLabel("Dungeons overview"); f.segOver:SetPoint("RIGHT", f.segRun, "LEFT", -6, 0)
        f.check = CheckButton(f); f.check:SetPoint("RIGHT", f.segOver, "LEFT", -6, 0)
        f.segRun:SetScript("OnClick", function() runView = true; Refresh() end)
        f.segOver:SetScript("OnClick", function() runView = false; Refresh() end)
        f.title = Txt(f, "title", CW); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -42); f.title:SetTextColor(unpack(PAPER_TITLE))
        f.desc = Txt(f, "small", CW); f.desc:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4); f.desc:SetTextColor(unpack(PAPER_TEXT))
        if f.desc.SetWordWrap then f.desc:SetWordWrap(true) end
        f.scroll = Scroller(f, CW, CH - 104)
        f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -102)
        f.cv = Canvas(f.scroll.child); f.cv.host = f.scroll.child
        f.rows = Pool(function()
            return OpenRow(f.scroll.child, CW - 16, function(self)
                dungeonOpen = (dungeonOpen ~= self.key) and self.key or nil
                Refresh()
            end)
        end)
        f.chips = Pool(function() return ChipFrame(f.scroll.child) end)
        -- Current run with a map: the boss list on the left (its own scroll), the map on the right.
        local LW = CW - MAP_W - 14
        f.runScroll = Scroller(f, LW, CH - 104)
        f.runScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -102)
        f.runCv = Canvas(f.runScroll.child); f.runCv.host = f.runScroll.child
        f.runChips = Pool(function() return ChipFrame(f.runScroll.child) end)
        f.map = MapPanel(f, MAP_W, CH - 104)
        f.map:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -102)
        f.map.onPick = function(bn)
            local y = f.bossY and f.bossY[bn]
            if y and f.runScroll.To then f.runScroll.To(y) end
        end
        f.runScroll:Hide(); f.runScroll.bar:Hide(); f.map:Hide()
        GT.RunMapPanel = function() return f.map end
    end,
    refresh = function(f)
        local people = People()
        local size = #people
        local plan = GT.PlanDungeons(people)
        f.party.Set(people)
        local inside = InstanceName()
        local runD
        if inside then for _, D in ipairs(plan) do if Matches(D.name, inside) then runD = D end end end
        local showRun = runView
        if showRun == nil then showRun = inside ~= nil end
        f.segRun.Pick(showRun); f.segOver.Pick(not showRun)
        Nav(f.check); Nav(f.segOver); Nav(f.segRun)
        -- A map for the dungeon you're in, when the game has one.
        local mapData = showRun and inside and GT.Opt("runMap") and GT.DungeonMap and GT.DungeonMap(runD and runD.name or inside, runD and runD.bossOrder) or nil
        local withMap = mapData ~= nil
        f.scroll:SetShown(not withMap); if withMap then f.scroll.bar:Hide() end
        f.runScroll:SetShown(withMap); if not withMap then f.runScroll.bar:Hide() end
        f.map:SetShown(withMap)
        f.runCv.Reset(); f.runChips.Reset(); f.cv.Reset()
        local cv, chips = f.cv, f.chips
        if withMap then cv, chips = f.runCv, f.runChips end
        f.rows.Reset(); f.chips.Reset()
        local W2 = withMap and (CW - MAP_W - 14 - 16) or (CW - 16)
        local y = 0
        f.bossY = {}
        if showRun then
            if runD then
                local clashes = 0
                for _, bn in ipairs(runD.bossOrder) do
                    for _, ik in ipairs(runD.bosses[bn].order) do if #runD.bosses[bn].items[ik].who > 1 then clashes = clashes + 1 end end
                end
                f.title:SetText(runD.name)
                f.desc:SetText("Loot plan · bosses in the order you meet them" .. (clashes > 0 and (" · " .. clashes .. " need clash" .. (clashes == 1 and "" or "es")) or ""))
                for _, bn in ipairs(runD.bossOrder) do
                    local one = { bossOrder = { bn }, bosses = { [bn] = runD.bosses[bn] } }
                    local top = y
                    f.bossY[bn] = -top
                    local ny = DrawBosses(cv, chips, 12, y - 8, W2 - 24, one, true, size)
                    local h = top - ny + 4
                    local picked = withMap and bn == selBoss
                    cv.Box(0, top, W2, h, picked and C.pickBg or C.panel, picked and C.gold or C.line)
                    if GT.BossDone(runD.name, bn) or GT.BossDone(inside, bn) then
                        cv.Text("small", W2 - 76, top - 9, 64, "Done", C.good, false, "RIGHT")
                    end
                    y = top - h - 6
                end
            else
                f.title:SetText(inside or "Current run")
                f.desc:SetText(inside and "Nobody's guide has drops here." or "You're not in a dungeon. When your group goes into one, its loot plan shows here, boss by boss.")
            end
            if withMap then f.map.Draw(mapData, runD, runD and runD.name or inside) end
        else
            f.title:SetText("Suggested dungeons for your group")
            f.desc:SetText("Top of the list: the dungeons where the most of your group need gear and everyone is the right level. Then by how many drops. Click one for a boss-by-boss preview.")
            if #plan == 0 then
                cv.Text("small", 0, 0, W2, "No dungeon drops left in anyone's guide.", C.label)
            end
            for i, D in ipairs(plan) do
                local r = f.rows.Get()
                local open = dungeonOpen == D.key
                r:SetPoint("TOPLEFT", f.scroll.child, "TOPLEFT", 0, y)
                r.key = D.key
                r.rank:SetText(i)
                r.title:SetText(D.name)
                local line, low = LevelsLine(D, size)
                r.sub:SetText(line); r.sub:SetTextColor(unpack(low and K.clash or C.label))
                local needers, split = 0, {}
                for _, p in ipairs(people) do
                    if D.need[p.name] then needers = needers + 1; split[#split + 1] = p.name .. " " .. D.need[p.name] end
                end
                r.bar.Set(needers / size, needers == size and C.good or C.gold)
                r.split:SetText(needers .. " of " .. size .. " need gear here · " .. D.drops .. " drop" .. (D.drops == 1 and "" or "s") .. " (" .. table.concat(split, " · ") .. ")")
                r.tag:Hide()
                r.arrow.Set(open)
                if open then r.Paint(C.pickBg, C.pickEdge) else r.Paint(C.panel, C.line) end
                Nav(r)
                y = y - 50 - 4
                if open then
                    local top = y + 4
                    cv.Text("small", 56, top - 10, W2 - 70, "Preview of " .. D.name .. ": who needs what, boss by boss. This isn't your current run.", C.label)
                    local ny = DrawBosses(cv, f.chips, 56, top - 30, W2 - 68, D, false, size)
                    local h = top - ny + 6
                    cv.Box(44, top, W2 - 44, h, K.drop, K.dropEdge)
                    y = top - h - 8
                end
            end
        end
        if withMap then f.runScroll.Done(-y) else f.scroll.Done(-y) end
    end,
}

-- Current group: quests -------------------------------------------------------------------

local questSel   -- the quest that's open

local function MyEntry(id)
    local g = Guide()
    for _, e in ipairs(g and g.entries or {}) do if e.id == id then return e end end
    return nil
end

local function QuestStatus(w)
    if w.state == 2 then return "Done · has the reward", C.good end
    if (w.of or 0) > 1 and (w.at or 0) > 0 then return "Step " .. w.at .. " of " .. w.of, C.gold end
    if w.state == 1 then return "In quest log", C.gold end
    return "Not picked up yet", C.label
end

panes.quests = {
    build = function(f)
        f.party = PartyChips(f, 0, CW - CHECK_W - 12)
        f.check = CheckButton(f); f.check:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        f.title = Txt(f, "title", CW); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -42); f.title:SetTextColor(unpack(PAPER_TITLE))
        f.title:SetText("Gear quests for your group")
        f.desc = Txt(f, "small", CW); f.desc:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4); f.desc:SetTextColor(unpack(PAPER_TEXT))
        if f.desc.SetWordWrap then f.desc:SetWordWrap(true) end
        f.desc:SetText("Quests anyone in the group is tracking come first. Then the quests the most of you need and are the right level for. Click one to see where everyone is.")
        f.scroll = Scroller(f, CW, CH - 104)
        f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -102)
        f.cv = Canvas(f.scroll.child); f.cv.host = f.scroll.child
        f.rows = Pool(function()
            return OpenRow(f.scroll.child, CW - 16, function(self)
                questSel = (questSel ~= self.id) and self.id or nil
                Refresh()
            end)
        end)
        f.track = Pill(f.scroll.child, 80, 28); f.track.SetLabel("Track")
        f.track:SetScript("OnClick", function() if f.r then if GT.tracked == f.r.step then GT.Untrack() else GT.Track(f.r) end; Refresh() end end)
        f.map = Pill(f.scroll.child, 110, 28); f.map.SetLabel("Show on map")
        f.map:SetScript("OnClick", function() if f.r then GT.ShowOnMap(f.r) end end)
    end,
    refresh = function(f)
        local people = People()
        local size = #people
        local plan = GT.PlanQuests(people)
        f.party.Set(people)
        Nav(f.check)
        local cv = f.cv
        cv.Reset(); f.rows.Reset()
        f.track:Hide(); f.map:Hide(); f.r = nil
        local W2 = CW - 16
        local y = 0
        if #plan == 0 then cv.Text("small", 0, 0, W2, "No quests left in anyone's guide.", C.label) end
        for i, Q in ipairs(plan) do
            local r = f.rows.Get()
            local open = questSel == Q.id
            r:SetPoint("TOPLEFT", f.scroll.child, "TOPLEFT", 0, y)
            r.id = Q.id
            r.rank:SetText(i)
            r.title:SetText(Q.name or "")
            local need, low = 0, {}
            for _, w in ipairs(Q.who) do
                if w.state < 2 then
                    need = need + 1
                    if (w.p.level or 0) < (Q.level or 0) then low[#low + 1] = w.p.name .. " is " .. ((Q.level or 0) - (w.p.level or 0)) .. " under" end
                end
            end
            local fit = #low == 0 and "Right level for everyone" or (#low == need and "Too high for your group" or table.concat(low, ", "))
            r.sub:SetText("Level " .. (Q.level or "?") .. "+ · " .. fit); r.sub:SetTextColor(unpack(#low > 0 and K.clash or C.label))
            r.bar.Set(need / size, need == size and C.good or C.gold)
            r.split:SetText(need .. " of " .. size .. " need this")
            if #Q.trackers > 0 then
                r.tag.Set("Tracked by " .. Join(Q.trackers), { 0.106, 0.106, 0.122 }, C.gold); r.tag:Show()
            else
                r.tag:Hide()
            end
            r.arrow.Set(open)
            if open then r.Paint(C.pickBg, C.pickEdge)
            elseif #Q.trackers > 0 then r.Paint(K.tracked, C.pickEdge)
            else r.Paint(C.panel, C.line) end
            Nav(r)
            y = y - 54
            if open then
                local top = y + 4
                local zone = ""
                local chain = 0
                for _, w in ipairs(Q.who) do
                    if (w.zone or "") ~= "" then zone = w.zone end
                    chain = math.max(chain, w.of or 0)
                end
                local start = (zone ~= "" and ("Starts in " .. zone .. ".") or "") .. (chain > 1 and (" A chain of " .. chain .. " steps.") or "")
                if start == "" then start = "Where everyone is on it:" end
                cv.Text("small", 56, top - 10, W2 - 70, start, C.label)
                local iy = top - 30
                for _, w in ipairs(Q.who) do
                    cv.Box(56, iy, W2 - 68, 30, K.row, K.rowEdge, "BORDER", false)
                    cv.Text("smallBold", 68, iy - 8, 110, w.p.name, C.ink)
                    local st, col = QuestStatus(w)
                    cv.Text("body", 190, iy - 7, W2 - 68 - 360, st, col)
                    cv.Text("small", W2 - 240, iy - 9, 220, w.item or "", C.gold)
                    iy = iy - 34
                end
                -- Track and Show on map work for you.
                local e = MyEntry(Q.id) or { id = Q.id, level = Q.level or 0, item = "", zone = "", name = Q.name or "", note = "" }
                local ok, rr = pcall(GT.Look, e)
                local can = ok and rr and rr.step and rr.state ~= "done" and rr.state ~= "other"
                if can then
                    f.r = rr
                    f.track:SetPoint("TOPLEFT", f.scroll.child, "TOPLEFT", 56, iy - 2)
                    f.track.SetLabel(GT.tracked == rr.step and "Untrack" or "Track"); f.track.Pick(true); f.track:Show()
                    f.map:SetPoint("LEFT", f.track, "RIGHT", 8, 0); f.map.Pick(false); f.map:Show()
                    Nav(f.track); Nav(f.map)
                    iy = iy - 36
                end
                local h = top - iy + 4
                cv.Box(44, top, W2 - 44, h, K.drop, K.dropEdge)
                y = top - h - 8
            end
        end
        f.scroll.Done(-y)
    end,
}

-- Crafting ---------------------------------------------------------------------------------
-- The crafted gear on your guide. Materials come from your own profession window
-- (Loot Trail reads it when you open it) and are counted from your bags.

panes.crafting = {
    build = function(f)
        f.title = Txt(f, "title", CW); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); f.title:SetTextColor(unpack(PAPER_TITLE))
        f.desc = Txt(f, "small", CW); f.desc:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4); f.desc:SetTextColor(unpack(PAPER_TEXT))
        if f.desc.SetWordWrap then f.desc:SetWordWrap(true) end
        f.desc:SetText("Guide gear made with a profession. Open your own profession window once and Loot Trail reads the materials for every recipe you know. Counts are from your bags.")
        f.scroll = Scroller(f, CW, CH - 60)
        f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -58)
        local W2 = CW - 16
        f.cards = Pool(function()
            local b = Fancy(Box(CreateFrame("Button", nil, f.scroll.child)))
            b:SetWidth(W2)
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.04)
            b.iconBox = Box(CreateFrame("Frame", nil, b)); b.iconBox:SetSize(40, 40); b.iconBox:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -12)
            b.icon = b.iconBox:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            if b.icon.SetTexCoord then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            b.name = Txt(b, "head", 300); b.name:SetPoint("TOPLEFT", b.iconBox, "TOPRIGHT", 12, -2)
            b.sub = Txt(b, "small", 300); b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3); b.sub:SetTextColor(unpack(C.label))
            b.state = Txt(b, "small", 300); b.state:SetPoint("TOPLEFT", b.sub, "BOTTOMLEFT", 0, -8)
            b.split = b:CreateTexture(nil, "BORDER"); b.split:SetColorTexture(unpack(C.line)); b.split:SetWidth(1)
            b.split:SetPoint("TOPLEFT", b, "TOPLEFT", 400, -12); b.split:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 400, 12)
            b.matsHead = Txt(b, "smallBold", 300); b.matsHead:SetPoint("TOPLEFT", b, "TOPLEFT", 416, -12); b.matsHead:SetText("Materials")
            b.mats = {}
            b:SetScript("OnEnter", Tip); b:SetScript("OnLeave", Untip)
            return b
        end)
        f.empty = Txt(f.scroll.child, "body", W2); f.empty:SetPoint("TOPLEFT", f.scroll.child, "TOPLEFT", 0, 0); f.empty:SetTextColor(unpack(PAPER_TEXT))
        if f.empty.SetWordWrap then f.empty:SetWordWrap(true) end
    end,
    refresh = function(f)
        local W2 = CW - 16
        local list = GT.CraftedGear and GT.CraftedGear() or {}
        f.title:SetText(#list == 1 and "Crafting - 1 guide item to make" or ("Crafting - " .. #list .. " guide items to make"))
        f.cards.Reset()
        f.empty:SetShown(#list == 0)
        f.empty:SetText(Guide() and "Your guide has no crafted gear." or "Paste a guide code on the Loot Trail tab first.")
        local B = GT.BADGE
        local y = 0
        for _, e in ipairs(list) do
            local b = f.cards.Get()
            b:SetPoint("TOPLEFT", f.scroll.child, "TOPLEFT", 0, y)
            b.itemID, b.itemName = e.itemID, e.name
            local icon = Icon(e.itemID)
            b.icon:SetTexture(icon); b.icon:SetShown(icon ~= nil)
            b.Paint(e.have and K.haveBg or C.panel, e.have and K.haveEdge or C.line); b.iconBox.Paint(C.dark, C.line)
            b.name:SetText(e.name); b.name:SetTextColor(unpack(e.have and C.good or C.ink))
            b.sub:SetText(SlotLabel(e.slot) .. " · " .. e.prof .. (e.level > 0 and (" · Lv " .. e.level) or ""))
            local st, col
            if e.have then st, col = "Have it", C.good
            elseif e.known then st, col = "You know this recipe", C.good
            elseif e.mine and e.scanned then st, col = "You don't know this recipe yet", C.label
            elseif e.mine then st, col = "Open your " .. e.prof .. " window to load its materials", C.gold
            else st, col = "Ask a " .. GT.Crafter(e.prof), C.label end
            b.state:SetText(st); b.state:SetTextColor(col[1], col[2], col[3])
            for _, m in ipairs(b.mats) do m:Hide() end
            local lines = {}
            if #e.mats > 0 then
                for _, m in ipairs(e.mats) do
                    lines[#lines + 1] = { math.min(m.have, m.need) .. " of " .. m.need .. " " .. (m.name or "?"), m.have >= m.need and B.green or C.bad }
                end
            elseif not e.mine then
                lines[1] = { "Not known yet: you don't have " .. e.prof, C.label }
            else
                lines[1] = { "Not known yet", C.label }
            end
            for i, l in ipairs(lines) do
                local m = b.mats[i]
                if not m then m = Txt(b, "small", W2 - 440); b.mats[i] = m end
                m:ClearAllPoints(); m:SetPoint("TOPLEFT", b.matsHead, "BOTTOMLEFT", 0, -6 - (i - 1) * 18)
                m:SetText(l[1]); m:SetTextColor(l[2][1], l[2][2], l[2][3]); m:Show()
            end
            local h = math.max(92, 40 + #lines * 18)
            b:SetHeight(h)
            Nav(b)
            y = y - h - 8
        end
        f.scroll.Done(-y)
    end,
}

-- Config ---------------------------------------------------------------------------------

local CHOICES = {
    tagColor = { { "gold", "Gold" }, { "blue", "Blue" }, { "purple", "Purple" } },
    alertSpot = { { "toast", "Toast spot" }, { "chat", "Above chat" }, { "custom", "Custom" } },
    alertTime = { { 5, "5 sec" }, { 8, "8 sec" }, { 12, "12 sec" }, { 20, "20 sec" } },
    arrow = { { "routes", "Forever Routes" }, { "tomtom", "TomTom" }, { "game", "Game map" } },
    ownedShow = { { true, "Show as Have it" }, { false, "Hide" } },
    victorySound = { { 1, "Level up" }, { 2, "Quest complete" }, { 3, "Legendary loot" }, { 4, "Ready check" } },
}
local CONFIG = {
    display = { blurb = "How Loot Trail looks in the game.", rows = {
        { "tipBanner", "Tooltip banner", 'The "Loot Trail Tracked Item" banner, icon and divider on item tooltips.' },
        { "tipGlow", "Tooltip border and glow", "The thick border and glow around tracked item tooltips." },
        { "journalTags", "Dungeon Journal tags", 'The border and tag on guide items in the Dungeon Journal, and green "Have it" on owned ones.' },
        { "tagColor", "Tag colour", "The colour used for every Loot Trail highlight.", "choice" },
        { "alertSpot", "Loot alert position", "Where the loot warning box shows up. Custom lets you drag it where you want it.", "choice" },
        { "padHints", "Controller button hints", "The button prompts along the bottom of this window in gamepad mode." },
        { "runMap", "Dungeon map in Current run", "The dungeon's map with boss head shots beside the boss list. Needs the Dungeon Journal add-on on WoW Forever." },
        { "miniMapAsk", "Ask to open a dungeon mini map", "Going into a dungeon, Loot Trail asks whether to open a small square map of it that you can move anywhere." },
    } },
    behavior = { blurb = "What Loot Trail does on its own.", rows = {
        { "alert", "Loot roll warning", "The warning box when a tracked item drops." },
        { "sound", "Warning sound", "Play a sound with the warning box." },
        { "alertTime", "Warning stays up for", "How long the box stays before it fades.", "choice" },
        { "chatLines", "Chat messages", '"Roll Need!", "You can\'t Need it" and "You already own it" lines in chat.' },
        { "gearUnlocked", "New gear unlocked", "When you reach the level for guide gear: the warning box and sound, and a gold NEW tag in this window." },
        { "crownAlert", "Milestone complete", "Every piece of a milestone collected: a popup with a victory sound, and a gold crown on its tab." },
        { "victorySound", "Milestone complete sound", "The victory sound. /ltbeta sounds plays each one.", "choice" },
        { "zoneLine", "Zone message", '"2 items in this zone" in chat when you enter a zone with guide gear.' },
        { "talentGlow", "Talent highlight", "A gold box on the talent your guide says to take next, in the talent window." },
        { "arrow", "Track arrow", "Which arrow Track uses to point at a quest giver.", "choice" },
        { "ownedShow", "Owned items in lists", 'Keep owned items as "Have it", or hide them.', "choice" },
        { "padTabs", "Bumpers switch quest log tabs", "LB and RB move between Quests and Loot Trail Beta under the game's quest log (without Daylight UI)." },
    } },
    coop = { blurb = "What you share and see with other Loot Trail players. Only players who also have Loot Trail (Beta) show up.", rows = {
        { "shareGroup", "Share with my group", "Send your needed drops and tracked quests to your party." },
        { "shareFriends", "Share with friends", "Let friends with Loot Trail see your gear and recent drops." },
        { "clashWarn", "Need clash warnings", "Warn when two people in your group want the same item." },
        { "whoNeeds", "Who needs this on rolls", "Say which groupmates need an item when it drops." },
        { "partyLoot", "Say in party chat when you need a drop", "When a drop is on your guide, a line in party chat says you need it (\"Loot Trail: Jemxas needs [item].\"), so everyone knows who should roll Need. Each person's Loot Trail only speaks for them." },
        { "friendsFeed", "Friends feed", "Show friends' recent gear on the Friends page." },
    } },
}

GT.CONFIG, GT.CONFIG_CHOICES = CONFIG, CHOICES   -- the settings page under Options > AddOns uses the same list

local function PlaceAlert()
    local a = GT.ShowAlert("[Drag me where you want loot warnings]", "Drag to move")
    if not a then return end
    a:EnableMouse(true)
    a:SetMovable(true)
    a:RegisterForDrag("LeftButton")
    a:SetScript("OnDragStart", a.StartMoving)
    a:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint(1)
        LootTrailBetaDB.alertPoint = { p, rp, x, y }
        GT.SetOpt("alertSpot", "custom")
        self:EnableMouse(false)
        GT.Say("Loot warnings will show here.")
    end)
end

panes.config = {
    build = function(f)
        f.blurb = Txt(f, "small", CW); f.blurb:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); f.blurb:SetTextColor(unpack(PAPER_TEXT))
        if f.blurb.SetWordWrap then f.blurb:SetWordWrap(true) end
        f.sections = {}
        for sec, def in pairs(CONFIG) do
            local holder = CreateFrame("Frame", nil, f)
            holder:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -26)
            holder:SetSize(CW, 6 * 58)
            holder.items = {}
            for r, row in ipairs(def.rows) do
                local key, label, desc, kind = row[1], row[2], row[3], row[4]
                local card = Card(holder, CW, 52)
                card:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(r - 1) * 58)
                local l = Txt(card, "head", CW - 330); l:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -9); l:SetText(label)
                local d = Txt(card, "dim", CW - 330); d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3); d:SetText(desc)
                if kind == "choice" then
                    local pills, x = {}, -10
                    local list = CHOICES[key]
                    for k = #list, 1, -1 do
                        local v = list[k]
                        local p = Pill(card, math.max(60, #v[2] * 7 + 22), 24)
                        p.SetLabel(v[2])
                        p:SetPoint("RIGHT", card, "RIGHT", x, 0)
                        x = x - (p:GetWidth() or 60) - 4
                        p.value = v[1]
                        p:SetScript("OnClick", function(self)
                            GT.SetOpt(key, self.value)
                            if key == "alertSpot" and self.value == "custom" then PlaceAlert() end
                        end)
                        table.insert(pills, 1, p)
                    end
                    holder.items[#holder.items + 1] = { key = key, kind = "choice", pills = pills }
                else
                    local w = Switch(card, function(on) GT.SetOpt(key, on) end)
                    w:SetPoint("RIGHT", card, "RIGHT", -12, 0)
                    holder.items[#holder.items + 1] = { key = key, kind = "switch", w = w }
                end
            end
            holder:Hide()
            f.sections[sec] = holder
        end
        -- Keybinds: a keyboard key and a controller button for each action.
        do
            local holder = CreateFrame("Frame", nil, f)
            holder:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -26)
            holder:SetSize(CW, 7 * 52)
            holder.binds = {}
            for r, b in ipairs(GT.BINDS or {}) do
                local card = Card(holder, CW, 46)
                card:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(r - 1) * 52)
                local l = Txt(card, "head", CW - 330); l:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -7); l:SetText(b[2])
                local d = Txt(card, "dim", CW - 330); d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
                local clr = Btn(card, "Clear", 64, 26); clr:SetPoint("RIGHT", card, "RIGHT", -10, 0)
                local pad = Btn(card, "Set button", 96, 26); pad:SetPoint("RIGHT", clr, "LEFT", -6, 0)
                local key = Btn(card, "Set key", 80, 26); key:SetPoint("RIGHT", pad, "LEFT", -6, 0)
                local function done() Refresh() end
                key:SetScript("OnClick", function()
                    if GT.CatchBind and GT.CatchBind(b[1], "key", done) then d:SetText("Press a key... (Escape cancels)") end
                end)
                pad:SetScript("OnClick", function()
                    if GT.CatchBind and GT.CatchBind(b[1], "pad", done) then d:SetText("Press a button, or hold one or two and press another for a combo...") end
                end)
                clr:SetScript("OnClick", function() if GT.ClearBind then GT.ClearBind(b[1]) end; Refresh() end)
                if GT.ButtonTip then
                    GT.ButtonTip(key, "Set key", { "Click: then press the keyboard key you want." }, { "Hold Shift, Ctrl or Alt with it for a combo. Escape cancels." })
                    GT.ButtonTip(pad, "Set button", { "Click or A: then press the controller button you want." }, { "For a combo, hold one button and press another (like LB + Y, or LB + RB + Y). Waiting 8 seconds cancels." })
                    GT.ButtonTip(clr, "Clear", { "Click: remove this action's key and button." })
                end
                holder.binds[#holder.binds + 1] = { action = b[1], d = d, key = key, pad = pad, clr = clr }
            end
            holder:Hide()
            f.sections.keybinds = holder
        end
        -- Reset to default, under every section.
        f.resetNote = Txt(f, "dim", CW - 170); f.resetNote:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 12); f.resetNote:SetTextColor(unpack(PAPER_TEXT))
        f.resetNote:SetText("Puts every Display, Behavior and Co-op setting back to its default. Your guide code stays.")
        f.reset = Btn(f, "Reset to default", 150, 30, "danger"); f.reset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 4)
        f.reset:SetScript("OnClick", function() GT.ResetOpts(); GT.Say("Settings are back to default.") end)
    end,
    refresh = function(f)
        if not f.sections[cfgSec] then cfgSec = "display" end
        for sec, holder in pairs(f.sections) do holder:SetShown(sec == cfgSec) end
        if cfgSec == "keybinds" then
            f.blurb:SetText("Keys and controller buttons that open Loot Trail's pages. Each action can have one key and one controller button or combo of up to three buttons.")
            local busy = GT.BindBusy and GT.BindBusy()
            for _, it in ipairs(f.sections.keybinds.binds) do
                if not busy then it.d:SetText(GT.BindText and GT.BindText(it.action) or "") end
                Nav(it.key); Nav(it.pad); Nav(it.clr)
            end
            f.reset:Hide(); f.resetNote:Hide()
            return
        end
        f.reset:Show(); f.resetNote:Show()
        local def = CONFIG[cfgSec] or CONFIG.display
        f.blurb:SetText(def.blurb)
        for _, it in ipairs(f.sections[cfgSec].items) do
            if it.kind == "switch" then
                it.w.Set(GT.Opt(it.key) and true or false)
                Nav(it.w)
            else
                local cur = GT.Opt(it.key)
                for _, p in ipairs(it.pills) do p.Pick(p.value == cur); Nav(p) end
            end
        end
        Nav(f.reset)
    end,
}

-- Settings changed: redraw what they touch.
function GT.OnOptChanged(key)
    if key == "victorySound" and GT.PlayVictory then pcall(GT.PlayVictory) end
    if key == "talentGlow" and GT.TalentGlow then pcall(GT.TalentGlow) end
    if GT.DropsChanged then pcall(GT.DropsChanged) end
    if GT.RefreshPage then pcall(GT.RefreshPage) end
    if key == "shareGroup" or key == "shareFriends" or key == "reset" then
        if GT.FriendsHello then pcall(GT.FriendsHello) end
    end
    Refresh()
end

-- The window ----------------------------------------------------------------------------------

-- The controller hint bar: the buttons that do something on this page (gamepad mode only).
local PAD_FACE = { A = { 0.247, 0.561, 0.31 }, B = { 0.69, 0.282, 0.243 }, X = { 0.235, 0.435, 0.706 }, Y = { 0.769, 0.604, 0.173 } }
local HINTS = {
    path = { { "D-pad", "Move between slots" }, { "A", "Track where it drops" }, { "Y", "Next milestone" } },
    guide = { { "D-pad", "Move" }, { "A", "Open a section" }, { "Y", "Next section" } },
    friends = { { "D-pad", "Move" }, { "A", "Open friend" }, { "Y", "Invite to group" } },
    dungeons = { { "D-pad", "Move" }, { "A", "Open preview" }, { "Y", "Overview / Current run" } },
    quests = { { "D-pad", "Move" }, { "A", "Open quest" }, { "X", "Track / Show on map" } },
    config = { { "D-pad", "Move" }, { "A", "Switch on or off" }, { "Y", "Reset to default" } },
}
-- Same look as Daylight UI's key (and the quest log's): round button faces
-- with a light ring and a white letter, other buttons as small rounded keys.
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local hintItems = {}
local function HintItem(i)
    local it = hintItems[i]
    if it then return it end
    it = CreateFrame("Frame", nil, hint)
    it:SetSize(10, 24)
    it.ring = it:CreateTexture(nil, "ARTWORK")
    it.ring:SetTexture(CIRCLE); it.ring:SetVertexColor(0.78, 0.78, 0.78, 1); it.ring:SetSize(24, 24)
    it.ring:SetPoint("LEFT", it, "LEFT", 0, 0)
    it.face = it:CreateTexture(nil, "OVERLAY", nil, 1)
    it.face:SetTexture(CIRCLE); it.face:SetVertexColor(0.12, 0.12, 0.13, 1); it.face:SetSize(20, 20)
    it.face:SetPoint("CENTER", it.ring, "CENTER", 0, 0)
    it.pad = CreateFrame("Frame", nil, it, BackdropTemplateMixin and "BackdropTemplate" or nil)
    it.pad:SetHeight(22); it.pad:SetPoint("LEFT", it, "LEFT", 0, 0)
    if it.pad.SetBackdrop then
        it.pad:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        it.pad:SetBackdropColor(0.12, 0.12, 0.13, 1)
        it.pad:SetBackdropBorderColor(0.78, 0.78, 0.78, 1)
    end
    -- The letter on a round face, and the name on a rounded key (that one
    -- lives on the key so it draws above it).
    it.faceKey = Txt(it, "smallBold"); it.faceKey:SetJustifyH("CENTER"); it.faceKey:SetTextColor(0.95, 0.95, 0.95)
    if it.faceKey.SetDrawLayer then it.faceKey:SetDrawLayer("OVERLAY", 7) end
    it.faceKey:SetPoint("CENTER", it.ring, "CENTER", 0, 0)
    it.padKey = Txt(it.pad, "smallBold"); it.padKey:SetJustifyH("CENTER"); it.padKey:SetTextColor(0.95, 0.95, 0.95)
    it.padKey:SetPoint("CENTER", it.pad, "CENTER", 0, 0)
    it.label = Txt(it, "body"); it.label:SetTextColor(0.86, 0.86, 0.86)
    hintItems[i] = it
    return it
end
SetHints = function(view)
    if not hint then return end
    local list = { { "LB", "Main" }, { "RB", "Config" }, { "LT", "Section up" }, { "RT", "Section down" } }
    for _, h in ipairs(HINTS[view] or {}) do list[#list + 1] = h end
    list[#list + 1] = { "B", "Close" }
    for _, it in ipairs(hintItems) do it:Hide() end
    local x = 16
    for i, h in ipairs(list) do
        local it = HintItem(i)
        local gw
        if PAD_FACE[h[1]] then
            it.pad:Hide(); it.ring:Show(); it.face:Show(); it.faceKey:Show()
            it.faceKey:SetText(h[1])
            gw = 24
        else
            it.ring:Hide(); it.face:Hide(); it.faceKey:Hide(); it.pad:Show()
            gw = math.max(32, #h[1] * 8 + 16)
            it.pad:SetWidth(gw)
            it.padKey:SetText(h[1])
        end
        it.label:ClearAllPoints(); it.label:SetPoint("LEFT", it, "LEFT", gw + 7, 0)
        it.label:SetText(h[2])
        local w = gw + 7 + (it.label:GetStringWidth() or (#h[2] * 7))
        it:SetWidth(w)
        it:ClearAllPoints()
        it:SetPoint("LEFT", hint, "LEFT", x, 0)
        it:Show()
        x = x + w + 24
    end
end

-- Your name, class and level under the title.
SetSubtitle = function()
    if not (win and win.sub) then return end
    local _, class = UnitClass and UnitClass("player")
    local g = GT.ActiveGuide and GT.ActiveGuide()
    local parts = { Me() }
    parts[#parts + 1] = g and g.title or ClassName(class)
    parts[#parts + 1] = "Level " .. (UnitLevel and UnitLevel("player") or "?")
    win.sub:SetText(GT.PeekTag() .. table.concat(parts, "  ·  "))
end

local function Build()
    if win then return win end
    -- A gold border all the way round.
    win = Box(CreateFrame("Frame", "LootTrailBetaWindow", UIParent), 2)
    -- The gold scroll-work on the window's corners and a second gold line inside
    -- its border, on a layer above everything in it.
    local deco = CreateFrame("Frame", nil, win)
    deco:SetAllPoints(win)
    deco:SetFrameLevel(win:GetFrameLevel() + 60)
    if deco.EnableMouse then deco:EnableMouse(false) end
    Fancy(deco, 30)
    win.Paint(C.page, C.gold)  -- under the parchment, and in its place if the game lacks it
    win:SetSize(W, H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:SetMovable(true); win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving); win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "LootTrailBetaWindow") end

    -- Title bar: icon, "Loot Trail", you, and the close button.
    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", win, "TOPLEFT", 2, -2); head:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, -2)
    head:SetHeight(HEAD_H)
    local hbg = head:CreateTexture(nil, "BACKGROUND"); hbg:SetAllPoints(); hbg:SetColorTexture(unpack(C.top))
    local icon = head:CreateTexture(nil, "ARTWORK"); icon:SetSize(32, 32); icon:SetPoint("LEFT", head, "LEFT", 16, 0)
    icon:SetTexture("Interface\\AddOns\\LootTrailBeta\\Media\\Icon")   -- the Loot Trail badge
    local title = Txt(head, "title"); title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 2); title:SetText("Loot Trail")
    -- The version, from the .toc (e.g. 1.4.0, or 1.4.0-beta23 in the beta), in a small box after the title.
    local tag = Box(CreateFrame("Frame", nil, head)); tag.Paint(C.none, C.line)
    tag:SetPoint("LEFT", title, "RIGHT", 8, 0)
    local tagText = Txt(tag, "small"); tagText:SetPoint("CENTER", tag, "CENTER", 0, 0)
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local okV, ver = pcall(function() return meta and meta(ADDON, "Version") end)
    tagText:SetText("v" .. ((okV and ver) or "?"))
    tag:SetSize(math.max(44, (tagText:GetStringWidth() or 0) + 16), 18)
    win.sub = Txt(head, "small"); win.sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    -- Dual spec: one eye for the whole window. It peeks at your other spec's guide
    -- in every tab (and back). The quest log keeps its own eye.
    win.eye = GT.EyeButton(head, 26)
    win.eye:SetPoint("LEFT", tag, "RIGHT", 8, 0)
    win.eye:SetScript("OnClick", function() if GT.PeekOtherSpec() then Refresh() end end)
    GT.ButtonTip(win.eye, "Peek other specialization", { "Left-click: show your other spec's guide and gear in every tab, or go back." },
        { "Loot Trail switches guides by itself when you change spec." })
    local close = Btn(head, "X", 30, 30); close:SetPoint("RIGHT", head, "RIGHT", -12, 0)
    close:SetScript("OnClick", function() win:Hide() end)

    -- The Main / Config row.
    local tabs = CreateFrame("Frame", nil, win)
    tabs:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0); tabs:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    tabs:SetHeight(TABS_H)
    local tbg = tabs:CreateTexture(nil, "BACKGROUND"); tbg:SetAllPoints(); tbg:SetColorTexture(unpack(C.top))
    local hline = head:CreateTexture(nil, "BORDER"); hline:SetColorTexture(unpack(C.line)); hline:SetHeight(1)
    hline:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT"); hline:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT")
    local tline = tabs:CreateTexture(nil, "BORDER"); tline:SetColorTexture(unpack(C.line)); tline:SetHeight(1)
    tline:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT"); tline:SetPoint("BOTTOMRIGHT", tabs, "BOTTOMRIGHT")
    topTabs = {}
    for i, label in ipairs({ "Main", "Config" }) do
        local t = TopTab(tabs, label)
        t:SetFrameLevel(tabs:GetFrameLevel() + 2)
        if i == 1 then t:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT", 18, 0)
        else t:SetPoint("LEFT", topTabs[1], "RIGHT", 4, 0) end
        t:SetScript("OnClick", function() Show(i == 1 and mainPane or "config") end)
        topTabs[i] = t
    end

    -- Sidebar, down the left from under the tabs.
    side = CreateFrame("Frame", nil, win)
    side:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, 0)
    side:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 2, 2)
    side:SetWidth(SIDE)
    local sbg = side:CreateTexture(nil, "BACKGROUND"); sbg:SetAllPoints(); sbg:SetColorTexture(unpack(C.side))
    -- The page: lighter brown parchment, right of the sidebar and under the tabs.
    local paper = win:CreateTexture(nil, "BACKGROUND", nil, 2)
    paper:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    paper:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2)
    local okAtlas = false
    if paper.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestBG-Parchment") then
        okAtlas = pcall(paper.SetAtlas, paper, "QuestBG-Parchment")
    end
    if not okAtlas then paper:SetTexture("Interface\\QuestFrame\\QuestBG") end
    paper:SetVertexColor(PAGE_TINT[1], PAGE_TINT[2], PAGE_TINT[3], 1)
    win.paper = paper
    local sline = side:CreateTexture(nil, "BORDER"); sline:SetColorTexture(unpack(C.line)); sline:SetWidth(1)
    sline:SetPoint("TOPRIGHT", side, "TOPRIGHT"); sline:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT")
    sideBtns, sideHeads = {}, {}
    for _, mode in ipairs({ "main", "config" }) do
        local y = -14
        for _, it in ipairs(SIDEBAR[mode]) do
            if it.header then
                local h = Txt(side, "dim"); h:SetPoint("TOPLEFT", side, "TOPLEFT", 16, y - 10); h:SetText(string.upper(it.header))
                h.mode = mode
                sideHeads[#sideHeads + 1] = h
                y = y - 32
            else
                local b = NavBtn(side, it.label, SIDE - 20, it.indent)
                b:SetPoint("TOPLEFT", side, "TOPLEFT", 10, y)
                b.key, b.mode = it.key, mode
                b:SetScript("OnClick", function(self)
                    if self.mode == "config" then ShowSection(self.key)
                    elseif self.key == "group" then Show((current == "quests") and "quests" or "dungeons")
                    else Show(self.key) end
                end)
                sideBtns[#sideBtns + 1] = b
                y = y - (it.indent and 30 or 38)
            end
        end
    end

    -- The controller hint bar along the bottom (gamepad mode only).
    hint = CreateFrame("Frame", nil, win)
    hint:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 2, 2)
    hint:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2)
    hint:SetHeight(34)
    hint:SetFrameLevel(side:GetFrameLevel() + 5)
    local hb = hint:CreateTexture(nil, "BACKGROUND"); hb:SetAllPoints(); hb:SetColorTexture(0.06, 0.06, 0.07, 0.95)
    local hl = hint:CreateTexture(nil, "BORDER"); hl:SetColorTexture(unpack(C.line)); hl:SetHeight(1)
    hl:SetPoint("TOPLEFT", hint, "TOPLEFT"); hl:SetPoint("TOPRIGHT", hint, "TOPRIGHT")
    hint:Hide()

    -- The controller's focus box.
    focusBox = CreateFrame("Frame", nil, win)
    focusBox:SetFrameStrata("DIALOG")
    local r, g, b = GT.TagRGB()
    for _, side4 in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2 }, { "TOPRIGHT", "BOTTOMRIGHT", 2 } }) do
        local e = focusBox:CreateTexture(nil, "OVERLAY")
        e:SetColorTexture(r, g, b, 1)
        e:SetPoint(side4[1], focusBox, side4[1]); e:SetPoint(side4[2], focusBox, side4[2])
        if side4[3] then e:SetWidth(side4[3]) else e:SetHeight(side4[4]) end
    end
    focusBox:Hide()

    -- Gamepad buttons while the window is open.
    if win.EnableGamePadButton then
        win:SetScript("OnGamePadButtonDown", function(_, button) GT.WindowPad(button) end)
        win:SetScript("OnGamePadButtonUp", function(_, button) if GT.CatchPadUp then GT.CatchPadUp(button) end end)
    end
    -- The right stick scrolls the page (the recent gear strip sideways on Friends).
    if win.EnableGamePadStick then
        win:SetScript("OnGamePadStick", function(_, stick, x, y)
            if stick ~= "Right" then return end
            local f = current and panes[current] and panes[current].frame
            if not f then return end
            if f.scroll and math.abs(y or 0) > 0.2 then
                local s = f.scroll
                local range = s.range or (s.GetVerticalScrollRange and s:GetVerticalScrollRange()) or 0
                local v = math.max(0, math.min(range, (s:GetVerticalScroll() or 0) - (y or 0) * 18))
                s:SetVerticalScroll(v)
                if s.bar and s.bar.SetValue then s.bar:SetValue(v) end
            elseif f.feedScroll and math.abs(x or 0) > 0.2 then
                local fs = f.feedScroll
                local max = math.max(0, (f.feedRow:GetWidth() or 0) - FEED_VIEW)
                local v = math.max(0, math.min(max, (fs:GetHorizontalScroll() or 0) + (x or 0) * 24))
                fs:SetHorizontalScroll(v)
                if f.slider and f.slider.SetValue then f.slider:SetValue(v) end
            end
        end)
    end
    win:SetScript("OnShow", function(self)
        if not padActive and GuessPad() then padActive = true end
        -- Smaller screens (or a big UI scale): the whole window shrinks to fit.
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        if type(sw) == "number" and type(sh) == "number" and sw > 0 and sh > 0 then
            self:SetScale(math.min(1, (sh - 40) / H, (sw - 40) / W))
        end
        local m = USE_GAME_NAV and Manager() or nil
        managed = m ~= nil and not InCombatLockdown()
        if managed then
            -- The game drives the D-pad, A and B; Loot Trail binds the rest.
            if self.EnableGamePadButton then pcall(self.EnableGamePadButton, self, false) end
            if self.EnableGamePadStick then pcall(self.EnableGamePadStick, self, false) end
            C_Timer.After(0, function()
                if self:IsShown() and not InCombatLockdown() then pcall(m.FrameShown, m, self) end
            end)
            GT.WindowBindKeys(true)
        else
            -- The window takes the controller's buttons and right stick while
            -- it's open (nothing happens to them with the mouse and keyboard).
            if self.EnableGamePadButton then pcall(self.EnableGamePadButton, self, true) end
            if self.EnableGamePadStick then pcall(self.EnableGamePadStick, self, true) end
            GT.WindowBindKeys(false)
        end
        if GT.FriendsHello then pcall(GT.FriendsHello) end
        if GT.ClearSeenNew then pcall(GT.ClearSeenNew) end
        Show(current or "path")
    end)
    win:SetScript("OnHide", function(self)
        -- A peek at the other spec's guide ends when the window closes.
        if GT.SpecSlots and GT.UseSpecGuide then
            local codes, c = GT.SpecSlots()
            local now = GT.ActiveSpec()
            if c.slot ~= now and codes[now] then GT.UseSpecGuide(now) end
        end
        HoverTo(nil)   -- the tooltip goes with the window
        if self.EnableGamePadButton then pcall(self.EnableGamePadButton, self, false) end
        if self.EnableGamePadStick then pcall(self.EnableGamePadStick, self, false) end
        if managed then
            local m = Manager()
            if m and not InCombatLockdown() then pcall(m.FrameHidden, m, self) end
            GT.WindowBindKeys(false)
            managed = false
        end
    end)
    -- B (the game's close) shuts it.
    win.SmartNavigationCloseHandler = function() win:Hide(); return true end
    return win
end

-- With the game driving the D-pad: the shoulders, triggers, X and Y on keys of
-- Loot Trail's own while the window is open (out of a fight).
local winKeys = CreateFrame("Frame")
local WIN_KEYS = { PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT", PAD3 = "X", PAD4 = "Y" }
for key, short in pairs(WIN_KEYS) do
    local b = CreateFrame("Button", "LootTrailBetaWin" .. short, UIParent)
    b:SetScript("OnClick", function() GT.WindowPad(key) end)
end
local winBound = false
function GT.WindowBindKeys(on)
    if InCombatLockdown() or (not on and not winBound) then return end
    ClearOverrideBindings(winKeys)
    winBound = on and true or false
    if not on then return end
    for key, short in pairs(WIN_KEYS) do SetOverrideBindingClick(winKeys, true, key, "LootTrailBetaWin" .. short) end
end

-- What each controller button does in the window. Exported for tests.
function GT.WindowPad(button)
    if not (win and win:IsShown()) then return end
    -- Setting a controller button (Config > Keybinds): the press is the new button, not a move.
    if GT.CatchingBind and GT.CatchingBind() then
        if GT.CatchPad then GT.CatchPad(button) end
        return
    end
    -- Any controller press means you're on the controller: hints and the gold box show.
    if not padActive then padActive = true; Refresh() end
    local at = nav[navAt]
    if not (at and at:IsVisible()) and (button == "PADDUP" or button == "PADDDOWN" or button == "PADDLEFT" or button == "PADDRIGHT") then
        Move(1)   -- first press: onto the first button
        return
    end
    if button == "PADDUP" then Move(-1, 0, 1)
    elseif button == "PADDDOWN" then Move(1, 0, -1)
    elseif button == "PADDLEFT" then Move(-1, -1, 0)
    elseif button == "PADDRIGHT" then Move(1, 1, 0)
    elseif button == "PAD1" then
        local b = nav[navAt]
        if b and b:IsVisible() then
            if b.Click then b:Click("LeftButton") end
        else
            Move(1)
        end
    elseif button == "PAD2" then win:Hide()
    elseif button == "PADLSHOULDER" then Show(mainPane)
    elseif button == "PADRSHOULDER" then Show("config")
    elseif button == "PADLTRIGGER" then Step(-1)
    elseif button == "PADRTRIGGER" then Step(1)
    elseif button == "PAD3" then
        -- X on Quests: track the open quest.
        if current == "quests" then
            local f = panes.quests.frame
            if f and f.r then GT.Track(f.r); Refresh() end
        end
    elseif button == "PAD4" then
        if current == "config" then GT.ResetOpts(); GT.Say("Settings are back to default."); return end
        if current == "path" then
            -- Next milestone.
            local at = 1
            for i, m in ipairs(GT.MILESTONES) do if m[1] == pathBracket then at = i end end
            pathBracket = GT.MILESTONES[(at % #GT.MILESTONES) + 1][1]
            Refresh(); return
        end
        if current == "guide" then guideSec = (guideSec % #GT.GUIDE_SECTIONS) + 1; Refresh(); return end
        if current == "dungeons" then
            local inside = InstanceName() ~= nil
            local showing = runView; if showing == nil then showing = inside end
            runView = not showing; Refresh(); return
        end
        local b = nav[navAt]
        if managed and _G.SmartNavigation and _G.SmartNavigation.GetCurrentButton then b = _G.SmartNavigation:GetCurrentButton() end
        local name = b and b.friend or (current == "friends" and friendSel)
        if name then GT.InviteFriend(name) end
    end
end

-- Opens or closes the window; `key` opens it on that page.
function GT.ToggleWindow(key, show)
    Build()
    if key and win:IsShown() and current ~= key then Show(key); return end
    if show == nil then show = not win:IsShown() end
    if key then current = key end
    win:SetShown(show)
end
function GT.ToggleFriends(show) GT.ToggleWindow("friends", show) end
function GT.WindowFrame() return win end
-- Opens a row on a page (a dungeon's preview, a quest), as clicking it would. For tests.
function GT.WindowOpen(kind, key, run)
    if kind == "dungeon" then dungeonOpen = key; runView = run end
    if kind == "quest" then questSel = key end
    Refresh()
end
function GT.RefreshWindow() if win and win:IsShown() and Refresh then Refresh() end end
function GT.WindowHintShown() return hint ~= nil and hint:IsShown() and true or false end

-- Key Bindings > AddOns (unset to start with) and the add-on menu by the minimap.
BINDING_HEADER_LOOTTRAILBETA = "Loot Trail (Beta)"
BINDING_NAME_LOOTTRAILBETA_TOGGLE = "Open or close the Loot Trail window"
BINDING_NAME_LOOTTRAILBETA_PATH = "Open My Loot Trail Path"
BINDING_NAME_LOOTTRAILBETA_GUIDE = "Open the Guide"
BINDING_NAME_LOOTTRAILBETA_FRIENDS = "Open Friends"
BINDING_NAME_LOOTTRAILBETA_GROUP = "Open Dungeons"
BINDING_NAME_LOOTTRAILBETA_QUESTS = "Open Quests"
BINDING_NAME_LOOTTRAILBETA_CONFIG = "Open Config"
function LootTrailBeta_Toggle(key) GT.ToggleWindow(key) end
function LootTrailBeta_OnAddonCompartmentClick() GT.ToggleWindow() end
function LootTrailBeta_OnAddonCompartmentEnter(_, button)
    if not GameTooltip then return end
    GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
    GameTooltip:SetText("Loot Trail (Beta)")
    GameTooltip:AddLine("Click to open your path, friends and group plans.", 1, 1, 1)
    GameTooltip:Show()
end
function LootTrailBeta_OnAddonCompartmentLeave() if GameTooltip then GameTooltip:Hide() end end

-- Events ------------------------------------------------------------------------------------

-- The dungeon mini map: a small square map of the dungeon you're in, with the
-- bosses, who needs what, the route and what's done. Loot Trail asks whether you
-- want it when you go into a dungeon it has a map for. Drag it anywhere; the X
-- closes it until the next dungeon. Click the map to open Current run.
local MINI_MIN, MINI_MAX, MINI_DEFAULT = 140, 520, 220
-- Its size (the square map's side), saved; drag the corner to change it.
local function MiniSize()
    local n = LootTrailBetaDB and tonumber(LootTrailBetaDB.miniSize) or MINI_DEFAULT
    return math.max(MINI_MIN, math.min(MINI_MAX, n))
end
local miniFrame, miniFor, miniAsked
local function MiniPlan(inside)
    for _, D in ipairs(GT.PlanDungeons(People())) do if Matches(D.name, inside) then return D end end
    return nil
end
local function BuildMini()
    if miniFrame then return miniFrame end
    local f = Fancy(Box(CreateFrame("Frame", "LootTrailBetaMiniMap", UIParent)))
    local MINI = MiniSize()
    f:SetSize(MINI, MINI + 24)
    f:SetFrameStrata("MEDIUM")
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f.Paint(C.panel, C.line)
    f:SetMovable(true)
    f:EnableMouse(true)
    local pos = LootTrailBetaDB and LootTrailBetaDB.miniPos
    if type(pos) == "table" and pos[1] then
        f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -240, -230)
    end
    local function SavePos()
        local a, _, b, x, y = f:GetPoint(1)
        LootTrailBetaDB = LootTrailBetaDB or {}
        LootTrailBetaDB.miniPos = { a, b, x, y }
    end
    -- Moving it: drag the title bar or the map.
    local function DragOn(frame)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", function() f.moved = true; f:StartMoving() end)
        frame:SetScript("OnDragStop", function() f:StopMovingOrSizing(); SavePos() end)
    end
    DragOn(f)
    f.icon = f:CreateTexture(nil, "OVERLAY"); f.icon:SetSize(16, 16); f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 7, -5)
    f.icon:SetTexture("Interface\\AddOns\\LootTrailBeta\\Media\\IconSmall")
    f.title = Txt(f, "small", MINI - 80); f.title:SetPoint("LEFT", f.icon, "RIGHT", 5, 0); f.title:SetTextColor(unpack(C.ink))
    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(18, 18); f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -4)
    f.close.t = Txt(f.close, "small"); f.close.t:SetPoint("CENTER"); f.close.t:SetText("X"); f.close.t:SetTextColor(unpack(C.label))
    f.close:SetScript("OnClick", function() f.closedFor = miniFor; f:Hide() end)
    if GT.ButtonTip then GT.ButtonTip(f.close, "Close", { "Click: hide the mini map until your next dungeon." }) end
    f.floor = CreateFrame("Button", nil, f)
    f.floor:SetSize(34, 18); f.floor:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.floor.t = Txt(f.floor, "small"); f.floor.t:SetPoint("CENTER"); f.floor.t:SetTextColor(unpack(C.gold))
    f.floor:SetScript("OnClick", function()
        if not f.data then return end
        local n = #f.data.floors
        mapFloor[f.dname] = (PickFloor(f.data, f.D, f.dname) % n) + 1
        UpdateMini()
        if win and win:IsShown() then Refresh() end
    end)
    if GT.ButtonTip then GT.ButtonTip(f.floor, "Floor", { "Click: the next floor." }) end
    -- The map, square.
    f.view = CreateFrame("Button", nil, f)
    f.view:SetSize(MINI - 12, MINI - 12)
    -- Resizing: drag the grip in the lower right corner; it stays square.
    if f.SetResizable then f:SetResizable(true) end
    if f.SetResizeBounds then f:SetResizeBounds(MINI_MIN, MINI_MIN + 24, MINI_MAX, MINI_MAX + 24)
    elseif f.SetMinResize then f:SetMinResize(MINI_MIN, MINI_MIN + 24); f:SetMaxResize(MINI_MAX, MINI_MAX + 24) end
    f.grip = CreateFrame("Button", nil, f)
    f.grip:SetSize(16, 16); f.grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    f.grip:SetFrameLevel(f.view:GetFrameLevel() + 20)
    f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    if GT.ButtonTip then GT.ButtonTip(f.grip, "Resize", { "Drag: make the mini map bigger or smaller." }) end
    -- Make it square at side s, and redraw the map at that size.
    function f.SetSide(side, redraw)
        side = math.floor(math.max(MINI_MIN, math.min(MINI_MAX, side)) + 0.5)
        f.side = side
        f:SetSize(side, side + 24)
        f.view:SetSize(side - 12, side - 12)
        f.title:SetWidth(math.max(40, side - 80))
        if redraw and UpdateMini then UpdateMini() end
    end
    f.side = MINI
    f.grip:SetScript("OnMouseDown", function()
        f.sizing = true
        f:StartSizing("BOTTOMRIGHT")
    end)
    f.grip:SetScript("OnMouseUp", function()
        if not f.sizing then return end
        f.sizing = false
        f:StopMovingOrSizing()
        local w, h = f:GetWidth() or f.side, (f:GetHeight() or (f.side + 24)) - 24
        f.SetSide(math.max(w, h), true)
        LootTrailBetaDB = LootTrailBetaDB or {}
        LootTrailBetaDB.miniSize = f.side
        SavePos()
    end)
    -- While dragging: keep it square and the map filling it.
    f:HookScript("OnUpdate", function(self)
        if not self.sizing then return end
        local w, h = self:GetWidth() or self.side, (self:GetHeight() or (self.side + 24)) - 24
        local want = math.floor(math.max(w, h) + 0.5)
        if want ~= self.side then self.SetSide(want, true) end
    end)
    f.view:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -24)
    if f.view.SetClipsChildren then f.view:SetClipsChildren(true) end
    local back = f.view:CreateTexture(nil, "BACKGROUND"); back:SetAllPoints(); back:SetColorTexture(0.06, 0.05, 0.04, 1)
    DragOn(f.view)
    f.view:SetScript("OnMouseDown", function() f.moved = false end)
    f.view:SetScript("OnClick", function()
        if f.moved then return end
        GT.WindowOpen("dungeon", nil, true)
    end)
    if GT.ButtonTip then GT.ButtonTip(f.view, "Dungeon mini map", { "Click: open Current run in the Loot Trail window.", "Drag: move the mini map." }) end
    f.art = CreateFrame("Frame", nil, f.view)
    f.tiles, f.dots = {}, {}
    f.pins = Pool(function()
        local b = CreateFrame("Frame", nil, f.art)
        b:SetSize(20, 20)
        b:SetFrameLevel(f.art:GetFrameLevel() + 5)
        b.ring = b:CreateTexture(nil, "ARTWORK", nil, 1); b.ring:SetAllPoints(); Round(b.ring, b)
        b.face = b:CreateTexture(nil, "ARTWORK", nil, 2)
        b.face:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2); b.face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        Round(b.face, b)
        b.check = b:CreateTexture(nil, "OVERLAY", nil, 3)
        b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        b.check:SetPoint("CENTER"); b.check:SetSize(16, 16)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText((self.order and (self.order .. ". ") or "") .. (self.boss or ""), 1, 1, 1)
            if self.done then GameTooltip:AddLine("Done this run.", C.good[1], C.good[2], C.good[3]) end
            if self.needs and #self.needs.order > 0 then
                for _, ik in ipairs(self.needs.order) do
                    local I = self.needs.items[ik]
                    GameTooltip:AddDoubleLine(I.name or "", Join(I.who), C.gold[1], C.gold[2], C.gold[3], 1, 1, 1)
                end
            else
                GameTooltip:AddLine("Nothing here on anyone's guide.", C.label[1], C.label[2], C.label[3])
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", Untip)
        return b
    end)
    f:Hide()
    miniFrame = f
    return f
end

-- Draw (or hide) the mini map for the dungeon you're in.
UpdateMini = function()
    local inside = InstanceName()
    if not (inside and miniFor and GT.MapSame(miniFor, inside)) then
        if miniFrame then miniFrame:Hide() end
        return
    end
    local f = BuildMini()
    if f.closedFor and GT.MapSame(f.closedFor, inside) then f:Hide(); return end
    local D = MiniPlan(inside)
    local data = GT.DungeonMap and GT.DungeonMap(D and D.name or inside, D and D.bossOrder)
    if not data then f:Hide(); return end
    local dname = D and D.name or inside
    f.data, f.D, f.dname = data, D, dname
    local pick = PickFloor(data, D, dname)
    local fl = data.floors[pick]
    f.title:SetText(inside)
    f.floor:SetShown(#data.floors > 1)
    f.floor.t:SetText(pick .. "/" .. #data.floors)
    -- Fit the floor in the square.
    local side = f.side or MiniSize()
    local vw, vh = side - 12, side - 12
    local sc = math.min(vw / fl.w, vh / fl.h)
    local W, H = fl.w * sc, fl.h * sc
    f.art:ClearAllPoints(); f.art:SetSize(W, H)
    f.art:SetPoint("TOPLEFT", f.view, "TOPLEFT", (vw - W) / 2, -(vh - H) / 2)
    for _, t in ipairs(f.tiles) do t:Hide() end
    for _, t in ipairs(f.dots) do t:Hide() end
    local used = 0
    local function Tile()
        used = used + 1
        local t = f.tiles[used]
        if not t then t = f.art:CreateTexture(nil, "ARTWORK"); f.tiles[used] = t end
        t:ClearAllPoints(); if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end
        if t.SetDrawLayer then t:SetDrawLayer("ARTWORK", 0) end
        t:SetAlpha(1); t:Show()
        return t
    end
    if fl.image then
        local t = Tile(); t:SetTexture(fl.image); t:SetAllPoints(f.art)
        if t.SetTexCoord then t:SetTexCoord(0, fl.texRight or 1, 0, fl.texBottom or 1) end
    else
        for i, fid in ipairs(fl.tex) do
            local t = Tile()
            local col, row = (i - 1) % fl.cols, math.floor((i - 1) / fl.cols)
            t:SetTexture(fid); t:SetSize(fl.tileW * sc, fl.tileH * sc)
            t:SetPoint("TOPLEFT", f.art, "TOPLEFT", col * fl.tileW * sc, -row * fl.tileH * sc)
        end
    end
    for _, pt in ipairs(fl.patches or {}) do
        local t = Tile(); t:SetTexture(pt.tex)
        if t.SetDrawLayer then t:SetDrawLayer("ARTWORK", 1) end
        t:SetPoint("TOPLEFT", f.art, "TOPLEFT", pt.x0 * W, -pt.y0 * H)
        t:SetPoint("BOTTOMRIGHT", f.art, "TOPLEFT", pt.x1 * W, -pt.y1 * H)
        t:SetAlpha(pt.alpha or 1)
    end
    -- The route, small.
    if GT.Opt("runRoute") then
        local nd = 0
        for i = 1, #fl.bosses - 1 do
            local a, b = fl.bosses[i], fl.bosses[i + 1]
            local x1, y1, x2, y2 = a.x * W, a.y * H, b.x * W, b.y * H
            local steps = math.floor(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 6)
            for k = 1, steps - 1 do
                local q = k / steps
                local px, py = x1 + (x2 - x1) * q, y1 + (y2 - y1) * q
                if math.sqrt((px - x1) ^ 2 + (py - y1) ^ 2) > 11 and math.sqrt((px - x2) ^ 2 + (py - y2) ^ 2) > 11 then
                    nd = nd + 1
                    local d = f.dots[nd]
                    if not d then d = f.art:CreateTexture(nil, "OVERLAY"); f.dots[nd] = d end
                    d:SetSize(3, 3); d:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.85)
                    d:ClearAllPoints(); d:SetPoint("CENTER", f.art, "TOPLEFT", px, -py); d:Show()
                end
            end
        end
    end
    -- The bosses.
    f.pins.Reset()
    local first = 1
    for i = 1, pick - 1 do first = first + #data.floors[i].bosses end
    for idx, bo in ipairs(fl.bosses) do
        local b = f.pins.Get()
        local planName
        for _, bn in ipairs(D and D.bossOrder or {}) do if GT.MapSame(bn, bo.name) then planName = bn end end
        b.boss, b.order = bo.name, first + idx - 1
        b.needs = planName and D.bosses[planName] or nil
        b.done = GT.BossDone(dname, bo.name) or GT.BossDone(inside, bo.name)
        local on = b.needs ~= nil
        local ring = b.done and { 0.30, 0.42, 0.30 } or (on and C.gold or { 0.35, 0.30, 0.24 })
        b.ring:SetColorTexture(ring[1], ring[2], ring[3], 1)
        b:SetSize(on and 22 or 18, on and 22 or 18)
        b.face:SetTexture(bo.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        if b.face.SetTexCoord then
            if data.source == "journal" or not bo.icon then b.face:SetTexCoord(0.06, 0.94, 0.06, 0.94)
            else b.face:SetTexCoord(0.25, 0.75, 0, 1) end
        end
        if b.face.SetDesaturated then b.face:SetDesaturated(b.done or not on) end
        b.face:SetAlpha(b.done and 0.45 or (on and 1 or 0.8))
        b.check:SetShown(b.done)
        b:ClearAllPoints(); b:SetPoint("CENTER", f.art, "TOPLEFT", bo.x * W, -bo.y * H)
    end
    f:Show()
end
GT.UpdateMiniMap = function() if UpdateMini then UpdateMini() end end
GT.MiniMapFrame = function() return miniFrame end

-- The question itself: Loot Trail's own small box (not the game's pop-up, which the
-- game blocks add-ons from answering with the controller). A opens the map, B says
-- not now; those two buttons are only taken over while the box shows, and given back
-- the moment it closes (or a fight starts). It closes by itself after 30 seconds.
local askFrame, OpenMini
local askOwner = CreateFrame("Frame")
local function AskDone()
    if askFrame then askFrame:Hide() end
    if ClearOverrideBindings and not (InCombatLockdown and InCombatLockdown()) then ClearOverrideBindings(askOwner) end
end
local function BuildAsk()
    if askFrame then return askFrame end
    local f = Fancy(Box(CreateFrame("Frame", "LootTrailBetaMiniAsk", UIParent)))
    f:SetSize(380, 92)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("TOP", UIParent, "TOP", 0, -170)
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f.Paint(C.panel, C.line)
    f:EnableMouse(true)
    f.icon = f:CreateTexture(nil, "OVERLAY"); f.icon:SetSize(34, 34); f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
    f.icon:SetTexture("Interface\\AddOns\\LootTrailBeta\\Media\\IconSmall")
    f.text = Txt(f, "head", 310); f.text:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -2)
    if f.text.SetWordWrap then f.text:SetWordWrap(true) end
    f.yes = Btn(f, "Open map", 130, 28)
    f.yes.Paint(C.pickBg, C.gold); f.yes.label:SetTextColor(unpack(C.gold))
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 12)
    f.no = Btn(f, "Not now", 130, 28)
    f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 12)
    -- Named buttons the controller's A and B are pointed at while the box shows.
    f.padYes = CreateFrame("Button", "LootTrailBetaMiniAskYes", f)
    f.padNo = CreateFrame("Button", "LootTrailBetaMiniAskNo", f)
    local function Yes() local d = f.dungeon; AskDone(); if d then OpenMini(d) end end
    local function No() AskDone() end
    f.yes:SetScript("OnClick", Yes); f.padYes:SetScript("OnClick", Yes)
    f.no:SetScript("OnClick", No); f.padNo:SetScript("OnClick", No)
    f:SetScript("OnUpdate", function(self)
        if self.closeAt and GetTime() > self.closeAt then No() end
    end)
    f:Hide()
    askFrame = f
    return f
end
function GT.ShowMiniAsk(inside)
    local f = BuildAsk()
    f.dungeon = inside
    f.text:SetText("Open a Loot Trail mini map for " .. inside .. "?")
    local pad = padActive or (GuessPad and GuessPad())
    f.yes:SetText(pad and "(A)  Open map" or "Open map")
    f.no:SetText(pad and "(B)  Not now" or "Not now")
    f.closeAt = GetTime() + 30
    f:Show()
    if not (InCombatLockdown and InCombatLockdown()) and SetOverrideBindingClick then
        if ClearOverrideBindings then ClearOverrideBindings(askOwner) end
        SetOverrideBindingClick(askOwner, true, "PAD1", "LootTrailBetaMiniAskYes")
        SetOverrideBindingClick(askOwner, true, "PAD2", "LootTrailBetaMiniAskNo")
    end
end
GT.MiniAskFrame = function() return askFrame end
-- A fight starting while it shows: give A and B back straight away (allowed during this event).
askOwner:RegisterEvent("PLAYER_REGEN_DISABLED")
askOwner:SetScript("OnEvent", function()
    if ClearOverrideBindings then ClearOverrideBindings(askOwner) end
    if askFrame then askFrame:Hide() end
end)

-- Going into a dungeon Loot Trail has a map for: ask once per visit whether to open
-- the mini map (Config: Display). Yes opens it; No leaves it closed for this visit.
OpenMini = function(inside)
    miniFor = inside
    local f = BuildMini()
    f.closedFor = nil
    UpdateMini()
end
GT.OpenMiniMap = function() local i = InstanceName(); if i then OpenMini(i) end end
-- Has Current run picked up this dungeon yet: you're in it, and its map is there
-- (the same check the Current run page makes)?
local function RunRecognized()
    local inside = InstanceName()
    if not inside then return nil end
    local D = MiniPlan(inside)
    local data = GT.DungeonMap and GT.DungeonMap(D and D.name or inside, D and D.bossOrder)
    return data and inside or nil
end
GT.RunRecognized = RunRecognized
-- Returns true once it's done with this visit (asked, or nothing to ask about).
local function AskMini()
    local inside = InstanceName()
    if not inside then
        miniAsked, miniFor = nil, nil
        if miniFrame then miniFrame:Hide() end
        return true
    end
    if miniAsked and GT.MapSame(miniAsked, inside) then UpdateMini(); return true end
    if not (GT.Opt("miniMapAsk") and GT.Opt("runMap")) then return true end
    -- Not until Current run knows the dungeon: the game can take a moment after a
    -- loading screen, so this is asked again a few times (see EnteredWorld).
    if not RunRecognized() then return false end
    -- Not in a fight: the controller's A / B can only be taken over outside combat.
    if InCombatLockdown and InCombatLockdown() then return false end
    miniAsked = inside
    GT.ShowMiniAsk(inside)
    return true
end
GT.AskMiniMap = AskMini

-- Bosses dying. Not from the combat log: WoW Forever's game client forbids add-ons
-- from reading it (that's what "LootTrailBeta has been blocked from an action only
-- available to the Blizzard UI" was on the way into dungeons). Instead:
--   * the game's own boss kill and encounter end events, where a boss has them;
--   * a boss you can see (your target, focus, mouse-over or a nameplate) dying.
-- Listened to only while you're in a dungeon.
local killWatch = CreateFrame("Frame")
local checkedDead = {}
-- The newer game client hides some values from add-ons inside dungeons ("secret"
-- values): they can't be tested, compared or used as keys. Anything secret is skipped.
local Secret = GT.IsSecret
local function PlainName(v)
    local s = GT.Plain(v)
    return (s and s ~= "") and s or nil
end
local function SeenDeadUnsafe(unit)
    if type(unit) ~= "string" then return end
    if not (unit == "target" or unit == "focus" or unit == "mouseover" or unit:find("^nameplate") or unit:find("^boss")) then return end
    local ok, dead = pcall(UnitIsDead, unit)
    if not ok or Secret(dead) or dead ~= true then return end
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    if not okP or Secret(isPlayer) or isPlayer == true then return end
    local okN, raw = pcall(UnitName, unit)
    local name = okN and PlainName(raw) or nil
    if not name or checkedDead[name] then return end
    checkedDead[name] = true   -- each name looked at once per visit (trash dies a lot)
    GT.MarkKill(name)
end
local function SeenDead(unit) pcall(SeenDeadUnsafe, unit) end
local function KillFromEvent(name)
    name = PlainName(name)
    if name then pcall(GT.MarkKill, name) end
end
killWatch:SetScript("OnEvent", function(_, event, a, b, _, _, e)
    if event == "BOSS_KILL" then KillFromEvent(b); return end           -- encounterID, name
    if event == "ENCOUNTER_END" then
        if not Secret(e) and e == 1 then KillFromEvent(b) end            -- id, name, difficulty, size, success
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then SeenDead("target"); return end
    SeenDead(a)   -- UNIT_HEALTH / UNIT_FLAGS / NAME_PLATE_UNIT_REMOVED: the unit
end)
local function WatchKills(on)
    pcall(killWatch.UnregisterAllEvents, killWatch)
    checkedDead = {}
    if not on then return end
    for _, e in ipairs({ "BOSS_KILL", "ENCOUNTER_END", "UNIT_HEALTH", "UNIT_FLAGS", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_REMOVED" }) do
        pcall(killWatch.RegisterEvent, killWatch, e)
    end
end


-- Where are we? Only senses it: the open window updates to the dungeon you're in.
-- It never opens the window on its own; opening it later reads the dungeon then.
local function CheckRun()
    local inside = InstanceName()
    RunZoned(inside)
    WatchKills(inside ~= nil)
    if win and win:IsShown() then Refresh() end
    UpdateMini()
end
-- Ask about the mini map once Current run has the dungeon: tried when a loading
-- screen ends, then a few more times over the next half a minute while the game
-- catches up. A newer loading screen starts the tries over.
local askTry, askN = 0, 0
local ASK_WAITS = { 2, 3, 5, 8, 12 }
local function AskWhenReady(try)
    if try ~= askTry then return end
    if AskMini() then return end
    askN = askN + 1
    local wait = ASK_WAITS[askN]
    if wait and C_Timer and C_Timer.After then C_Timer.After(wait, function() AskWhenReady(try) end) end
end
function GT.StartMiniAsk()
    askTry, askN = askTry + 1, 0
    AskWhenReady(askTry)
end
local function EnteredWorld()
    CheckRun()
    GT.StartMiniAsk()
    -- In a dungeon: ask groupmates whose plans we're missing, so Current run shows them too.
    if InstanceName() and GT.GroupHello then pcall(GT.GroupHello) end
end
GT.CheckRun = CheckRun

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
pcall(ev.RegisterEvent, ev, "GAME_PAD_ACTIVE_CHANGED")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "GAME_PAD_ACTIVE_CHANGED" then
        -- Switched between the controller and the mouse / keyboard: the hint bar
        -- and the window's controller buttons follow.
        padActive = arg1 and true or false
        if win and win:IsShown() then
            if win.EnableGamePadButton then pcall(win.EnableGamePadButton, win, padActive) end
            if win.EnableGamePadStick then pcall(win.EnableGamePadStick, win, padActive) end
            Refresh()
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        -- A launcher for data broker displays (Titan, ChocolateBar, Daylight UI's data text...).
        local LS = _G.LibStub
        local ldb = type(LS) == "table" and LS.GetLibrary and select(2, pcall(LS.GetLibrary, LS, "LibDataBroker-1.1", true))
        if type(ldb) == "table" and ldb.NewDataObject then
            pcall(ldb.NewDataObject, ldb, "Loot Trail (Beta)", {
                type = "launcher", label = "Loot Trail (Beta)", icon = "Interface\\AddOns\\LootTrailBeta\\Media\\IconSmall",
                OnClick = function() GT.ToggleWindow() end,
                OnTooltipShow = function(tt) tt:AddLine("Loot Trail (Beta)"); tt:AddLine("Click to open the Loot Trail window.", 1, 1, 1) end,
            })
        end
        return
    end
    -- Zoning in or out: the open window follows you to Current run (or back to the overview).
    if win and win:IsShown() then runView = nil end
    -- Check now, then again shortly after: right as a loading screen ends the game
    -- doesn't always know the dungeon yet (also after a /reload inside one).
    CheckRun()
    if C_Timer and C_Timer.After then
        C_Timer.After(1, CheckRun)
        C_Timer.After(3, EnteredWorld)
        C_Timer.After(6, CheckRun)
    end
end)
