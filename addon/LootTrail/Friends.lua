-- Loot Trail: sharing with friends and your group.
--
-- People who also have Loot Trail share their guide through hidden add-on
-- messages (nothing shows in chat):
--   * their level, class and guide title, and which quest they're tracking;
--   * what their guide wants at each milestone (20, 30, 40, 50, pre-raid) and
--     which of those pieces they already own;
--   * their guide's dungeon drops and quests, so the Current group pages can
--     plan runs and show who needs what;
--   * the guide items they pick up, for the recent gear feed (last 20 kept).
-- Friends talk by whisper, and only names on your friends list are listened to.
-- Your group talks on the party channel. Config: Co-op turns each one off; you
-- still see people who share with you.
--
-- Window.lua draws all of this; this file only sends, receives and keeps it.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

local PREFIX = "GTrail"          -- add-on message channel (16 characters at most)
-- The game's send limit counts each channel name (prefix) on its own, so
-- messages are spread over a few of them to go out faster. All are listened to.
local PREFIXES = { "GTrail", "GTrailB", "GTrailC", "GTrailD" }
local IS_PREFIX = {}
for _, p in ipairs(PREFIXES) do IS_PREFIX[p] = true end
local VERSION = "5"                  -- 5 and up also listen on Battle.net
local FEED_MAX = 20                  -- recent pickups kept
local SEND_GAP = 0.05                -- seconds between messages
local RESEND_GAP = 30                -- at most one unasked state send per friend this often
local PARTY_GAP = 4                  -- ...and to the group

local SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
    "Finger 1", "Finger 2", "Trinket 1", "Trinket 2", "Main Hand", "Off Hand", "Ranged" }
local SLOT_INDEX = {}
for i, s in ipairs(SLOTS) do SLOT_INDEX[s] = i end
-- Older or hand-written codes may spell a few slots differently.
local SLOT_ALIAS = { Shoulders = "Shoulder", ["Main hand"] = "Main Hand", ["Off hand"] = "Off Hand", Trinket = "Trinket 1",
    Ring = "Finger 1", ["Ring 1"] = "Finger 1", ["Ring 2"] = "Finger 2", ["Two Hand"] = "Main Hand", ["Two-Hand"] = "Main Hand",
    Relic = "Ranged", Wand = "Ranged", Shield = "Off Hand", Bracers = "Wrist", Gloves = "Hands", Belt = "Waist", Boots = "Feet", Cloak = "Back" }
GT.SLOTS, GT.SLOT_ALIAS = SLOTS, SLOT_ALIAS
GT.MILESTONES = { { "20", "20" }, { "30", "30" }, { "40", "40" }, { "50", "50" }, { "bis", "BiS" } }

-- Saved data ----------------------------------------------------------------------------

local function DB()
    local s = GT.Settings()
    s.friends = type(s.friends) == "table" and s.friends or {}   -- name -> what they last sent
    s.feed = type(s.feed) == "table" and s.feed or {}            -- newest first
    return s
end
local function CharDB()
    LootTrailCharDB = type(LootTrailCharDB) == "table" and LootTrailCharDB or {}
    local c = LootTrailCharDB
    c.owned = type(c.owned) == "table" and c.owned or {}         -- guide item IDs already counted as yours
    return c
end
GT.FriendsDB = DB

local function Now() return (time and time()) or 0 end
-- Everyone is known by their character name alone. Messages arrive as
-- "Name-Realm" (WoW Forever adds the realm even for your own), while the group
-- and friends lists give the bare name, so the realm is dropped for matching.
-- The full name is kept to whisper them back.
local fullName = {}
local function Short(name)
    if not name or name == "" then return "" end
    local base = (string.gsub(name, "%-.*$", ""))
    if string.find(name, "-", 1, true) then fullName[base] = name end
    return base
end
GT.FullName = function(n) return fullName[n] or n end
GT.ShortName = Short
-- WoW Forever characters have a first name and a surname. The friends lists give both
-- ("Clem Kaelius"), while UnitName and the name inside our messages are the first
-- name alone ("Clem"). Friends are kept under the name in the friends list, and
-- FriendKey finds that name for whoever sent a message.
local function First(name) return string.match(name or "", "^(%S+)") or "" end
-- list: the friends list. label: the game's sender label. first: the first name.
local function FriendKey(list, label, first)
    local full = Short(label)
    if list[full] then return full end
    if string.find(full, " ", 1, true) then return nil end   -- a full name that isn't on the list: someone else
    if not first or first == "" then first = full end
    if list[first] then return first end
    -- Only a first name to go by: the friend with that first name, the one online if there are more.
    local found
    for name, f in pairs(list) do
        if First(name) == first and (not found or (f.online and not list[found].online)) then found = name end
    end
    return found
end
GT.FriendKey = FriendKey
-- WoW Forever's character names are unique across realms, and it whispers people by
-- that name alone ("Clem Kaelius"), without a realm.
local function UniqueNames()
    if not RegionalUniqueNamesEnabled then return false end
    local ok, on = pcall(RegionalUniqueNamesEnabled)
    return ok and on == true
end

-- Friends the game can't deliver a whisper to. Every try prints "No player named X is
-- currently playing" in chat, so after the first one we leave them alone until they
-- log in again or we hear from them.
local unreachable = {}   -- name -> true
local badAddress = {}    -- a "Name-Realm" the game didn't know -> true
-- Battle.net friends are messaged through Battle.net, which never puts that error in
-- chat. Versions before 1.5.6 only hear whispers, so a friend is whispered once their own
-- hello shows they run one of those.
local listed = {}        -- the friends list as last read
local byWhisper = {}     -- name -> true: runs a version that only hears whispers
local whispered = {}     -- name -> { to, at, retry }: our last whisper to them
local ERROR_WAIT = 5     -- seconds in which a "No player named" can be about our whisper
local WhisperFailed      -- set below, once the sending code is there
local function Address(name)
    local full = fullName[name]
    return full and not badAddress[full] and full or name
end
local function Clean(t) return (string.gsub(tostring(t or ""), "[%^~;,|]", " ")) end
-- A short fingerprint of a guide state, so the group can tell whether the copy
-- it holds is still current without sending the whole guide again.
local function Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + string.byte(s, i)) % 4294967296 end
    return string.format("%08x", h)
end
GT.StateHash = Hash

local function Me() return UnitName and UnitName("player") or "You" end
-- First name and surname ("Clem Kaelius"), as friends see you in their friends list.
local function MyFullName()
    local n, sur = Me(), nil
    if UnitName then sur = GT.Plain((select(2, UnitName("player")))) end
    if UniqueNames() and sur and sur ~= "" then return n .. " " .. sur end
    return n
end

local function Redraw()
    if GT.WindowRefresh then pcall(GT.WindowRefresh) end
end

-- The friends list and the group -----------------------------------------------------------

-- name -> { online, level, class } for everyone on the friends list.
-- far: a Battle.net friend's character you can't whisper (other faction or region).
local function FriendsList()
    local out = {}
    if C_FriendList and C_FriendList.GetNumFriends then
        local n = C_FriendList.GetNumFriends() or 0
        for i = 1, n do
            local f = C_FriendList.GetFriendInfoByIndex(i)
            if f and f.name then out[Short(f.name)] = { online = f.connected and true or false, level = f.level, class = f.className } end
        end
    elseif GetNumFriends and GetFriendInfo then
        for i = 1, GetNumFriends() or 0 do
            local name, level, class, _, connected = GetFriendInfo(i)
            if name then out[Short(name)] = { online = connected and true or false, level = level, class = class } end
        end
    end
    -- Battle.net friends: whichever of their characters is in this same game
    -- (WoW Forever, not another WoW) counts as a friend while they're on it.
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo then
        local okN, total = pcall(BNGetNumFriends)
        for i = 1, (okN and tonumber(total) or 0) do
            local okA, na = pcall(C_BattleNet.GetFriendNumGameAccounts, i)
            for j = 1, (okA and tonumber(na) or 0) do
                local okG, g = pcall(C_BattleNet.GetFriendGameAccountInfo, i, j)
                if okG and type(g) == "table" and g.isOnline and g.clientProgram == (BNET_CLIENT_WOW or "WoW")
                    and (not WOW_PROJECT_ID or not g.wowProjectID or g.wowProjectID == WOW_PROJECT_ID)
                    and type(g.characterName) == "string" and g.characterName ~= "" then
                    local full = g.characterName
                    if not UniqueNames() and type(g.realmName) == "string" and g.realmName ~= "" then full = full .. "-" .. g.realmName:gsub("%s", "") end
                    local key = Short(full)
                    if not out[key] then
                        -- The same test the game's friends list uses for who you can play with.
                        local far = g.hasRealmInfo == false or g.isInCurrentRegion == false
                            or (faction and g.factionName and g.factionName ~= "" and g.factionName ~= faction) or false
                        out[key] = { online = true, level = g.characterLevel, class = g.className, bnet = true, far = far }
                    end
                    out[key].account = tonumber(g.gameAccountID)
                end
            end
        end
    end
    listed = out
    return out
end
GT.FriendsList = FriendsList

-- The other people in your party, as { name, unit }. A raid isn't a party: it's left out.
local function PartyMembers()
    local out = {}
    if IsInRaid and IsInRaid() then return out end
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists and UnitExists(unit) then
            local n, sur = UnitName(unit)
            n, sur = GT.Plain(n), GT.Plain(sur)   -- nil if the game hides it
            if n and n ~= "" then
                n = Short(n)
                out[#out + 1] = { name = n, unit = unit, full = sur and sur ~= "" and (n .. " " .. sur) or n }
            end
        end
    end
    return out
end
GT.PartyMembers = PartyMembers
local function InParty(name)
    for _, m in ipairs(PartyMembers()) do if m.name == name then return true end end
    return false
end

-- Character IDs (GUIDs): unique per character, whatever its name looks like.
local function SafeGUID(unit)
    if not UnitGUID then return nil end
    local ok, g = pcall(UnitGUID, unit)
    if not ok then return nil end
    g = GT.Plain(g)
    if g and g ~= "" and not string.find(g, "[@#]") then return g end
    return nil
end
local function MyGUID() return SafeGUID("player") or "" end
-- The groupmate with this character ID, by name.
local function ByGUID(guid)
    if not guid then return nil end
    for _, m in ipairs(PartyMembers()) do
        if SafeGUID(m.unit) == guid then return m.name end
    end
    return nil
end
-- The groupmate whose name starts the game's sender label ("Clem Kaelius" is Clem).
local function ByLabel(label)
    if type(label) ~= "string" then return nil end
    for _, m in ipairs(PartyMembers()) do
        local n = m.name
        if label == n or string.sub(label, 1, #n + 1) == n .. " " or string.sub(label, 1, #n + 1) == n .. "-" then return n end
    end
    return nil
end

-- Your own guide, as others see it ---------------------------------------------------------

local function BracketNow(level)
    -- The milestone you're working towards: it lights up two levels early.
    level = tonumber(level) or 1
    for _, m in ipairs(GT.MILESTONES) do
        if m[1] ~= "bis" and level + 2 < tonumber(m[1]) then return m[1] end
    end
    return "bis"
end
GT.BracketNow = BracketNow

local function IDOf(id, name)
    id = tonumber(id) or 0
    if id == 0 and GT.ItemIDOf then id = GT.ItemIDOf(nil, name) or 0 end
    return id
end
local function Have(id) return id > 0 and GT.HaveItem and GT.HaveItem(id) and true or false end

-- Gear rows: { bracket, slot, itemID, have, name, source, where, boss }.
local function MyGear(g)
    g = g or (GT.ActiveGuide and GT.ActiveGuide())
    local rows = {}
    if not (g and g.format == 2) then return rows end
    for _, r in ipairs(g.gear or {}) do
        local slot = SLOT_ALIAS[r.slot] or r.slot
        if SLOT_INDEX[slot] then
            local id = IDOf(r.itemID ~= 0 and r.itemID or nil, r.item)
            rows[#rows + 1] = { bracket = r.bracket, slot = slot, itemID = id, have = Have(id), name = r.item,
                source = r.source, where = r.where, boss = r.boss, level = r.level }
        end
    end
    return rows
end
GT.MyGear = MyGear

local function MyDrops(g)
    g = g or (GT.ActiveGuide and GT.ActiveGuide())
    local out = {}
    for _, d in ipairs(g and g.drops or {}) do
        local id = IDOf(d.itemID, d.item)
        out[#out + 1] = { itemID = id, have = Have(id), level = d.level or 0, dungeon = d.dungeon or "", boss = d.boss or "", name = d.item }
    end
    return out
end
GT.MyDrops = MyDrops

-- Quest state: 0 to do, 1 in the quest log, 2 done.
-- With noState, just the guide's quests (for someone else's progress).
local function MyQuests(g, noState)
    g = g or (GT.ActiveGuide and GT.ActiveGuide())
    local out = {}
    for _, e in ipairs(g and g.entries or {}) do
        local st = 0
        if noState then st = 2   -- skips the chain lookup below; set from their progress
        elseif GT.Done(e.id) then st = 2 elseif GT.InLog(e.id) then st = 1 end
        -- Where you are in its chain (step 4 of 6), when it has one.
        local at, of = 0, 0
        if st < 2 and GT.Look then
            local ok, r = pcall(GT.Look, e)
            if ok and type(r) == "table" then at, of = tonumber(r.at) or 0, tonumber(r.of) or 0 end
        end
        out[#out + 1] = { id = e.id, state = st, level = e.level or 0, item = e.item or "", name = e.name ~= "" and e.name or (GT.Name and GT.Name(e.id)) or ("Quest " .. e.id),
            zone = e.zone or "", at = at, of = of }
    end
    return out
end
GT.MyQuests = MyQuests

-- Built-in guides (Guides.lua): the website's guides, known by a fingerprint of
-- their code. When your guide is one of them, only its name and your progress
-- are sent; the other side already has the rest.
local bundle
local function Bundle()
    if bundle then return bundle end
    bundle = {}
    for slug, code in pairs(GT.BUNDLED or {}) do
        local ok, g = pcall(GT.Parse, code)
        if ok and type(g) == "table" and type(g.code) == "string" then
            bundle[Hash(g.code)] = { slug = slug, guide = g }
        end
    end
    return bundle
end
-- "slug:fingerprint" when your guide is a built-in one, else nil.
local function MyRef()
    local g = GT.ActiveGuide and GT.ActiveGuide()
    if not (g and type(g.code) == "string") then return nil end
    g.fp = g.fp or Hash(g.code)
    local b = Bundle()[g.fp]
    return b and (b.slug .. ":" .. g.fp) or nil
end
GT.MyGuideRef = MyRef

-- true/false flags as a short hex string, four to a letter.
local function Bits(list)
    local out, v, n = {}, 0, 0
    for i, on in ipairs(list) do
        if on then v = v + 2 ^ n end
        n = n + 1
        if n == 4 or i == #list then out[#out + 1] = string.format("%x", v); v, n = 0, 0 end
    end
    return table.concat(out)
end
local function Unbits(hex, count)
    local out = {}
    for i = 1, count do
        local c = tonumber(string.sub(hex or "", math.floor((i - 1) / 4) + 1, math.floor((i - 1) / 4) + 1), 16) or 0
        local k = (i - 1) % 4
        out[i] = math.floor(c / 2 ^ k) % 2 == 1
    end
    return out
end

-- One string with everything, sent in pieces. Two layouts:
--   full:      head ~ gear rows ~ dungeon drops ~ quests ~ word list
--   by name:   head ~ R ~ gear owned ~ drops owned ~ quest progress
-- "by name" is used when your guide is built in (head field 6 names it); a
-- full copy of a built-in guide carries the by-name fingerprint in field 7,
-- so everyone agrees whether a copy is current.
local MyState
MyState = function(full)
    local g = GT.ActiveGuide and GT.ActiveGuide()
    local class = UnitClass and select(2, UnitClass("player"))
    local level = UnitLevel and UnitLevel("player") or 1
    local ref = MyRef()
    local headT = { Clean(class or ""), level, Clean(g and g.title or ""), (g and g.format == 2) and 2 or (g and 1 or 0), GT.trackedEntry or GT.tracked or 0, ref or "" }
    if ref and not full then
        local gh, dh, qs = {}, {}, {}
        for _, r in ipairs(MyGear()) do gh[#gh + 1] = r.have end
        for _, d in ipairs(MyDrops()) do dh[#dh + 1] = d.have end
        for _, q in ipairs(MyQuests()) do
            qs[#qs + 1] = ((q.at or 0) > 0 or (q.of or 0) > 0) and (q.state .. ":" .. (q.at or 0) .. ":" .. (q.of or 0)) or tostring(q.state)
        end
        return table.concat({ table.concat(headT, ","), "R", Bits(gh), Bits(dh), table.concat(qs, ";") }, "~")
    end
    if ref then headT[7] = Hash(MyState(false)) end
    local gear, drops, quests = {}, {}, {}
    -- Names repeat a lot (the same item at several milestones, one dungeon and
    -- boss for many drops), so each one is sent once in a word list at the end
    -- and the rows point to it as "$n". It roughly halves what a guide costs.
    local words, wordAt = {}, {}
    local function W(t)
        t = Clean(t)
        if #t < 3 then return t end
        local n = wordAt[t]
        if not n then n = #words + 1; words[n] = t; wordAt[t] = n end
        return "$" .. n
    end
    -- Empty fields at the end of a row aren't sent.
    local function Row(t)
        local r = table.concat(t, ",")
        while true do
            local cut = string.gsub(r, ",0?$", "")
            if cut == r then break end
            r = cut
        end
        return r
    end
    for _, r in ipairs(MyGear()) do
        gear[#gear + 1] = Row({ r.bracket, SLOT_INDEX[r.slot], r.itemID, r.have and 1 or 0, W(r.name) })
    end
    for _, d in ipairs(MyDrops()) do
        drops[#drops + 1] = Row({ d.itemID, d.have and 1 or 0, d.level, W(d.dungeon), W(d.boss), W(d.name) })
    end
    for _, q in ipairs(MyQuests()) do
        quests[#quests + 1] = Row({ q.id, q.state, q.level, W(q.item), W(q.name), q.at or 0, q.of or 0, W(q.zone) })
    end
    local head = table.concat(headT, ",")
    return table.concat({ head, table.concat(gear, ";"), table.concat(drops, ";"), table.concat(quests, ";"), table.concat(words, ";") }, "~")
end
GT.MyFriendState = MyState

local function Fields(s)
    local t = {}
    for v in string.gmatch(s .. ",", "([^,]*),") do t[#t + 1] = v end
    return t
end

local function ReadState(text)
    if type(text) ~= "string" then return nil end
    local parts = {}
    for p in string.gmatch(text .. "~", "([^~]*)~") do parts[#parts + 1] = p end
    if #parts < 2 then return nil end
    -- The word list ("$n" in a row is its nth name), when the sender has one.
    local words = {}
    for w in string.gmatch(parts[5] or "", "[^;]+") do words[#words + 1] = w end
    local function W(v)
        local n = v and string.match(v, "^%$(%d+)$")
        return n and words[tonumber(n)] or v
    end
    local h = Fields(parts[1])
    local st = { class = h[1], level = tonumber(h[2]) or 0, title = h[3] or "", format = tonumber(h[4]) or 0,
        tracked = tonumber(h[5]) or 0, rows = {}, drops = {}, quests = {},
        ref = (h[6] ~= "" and h[6]) or nil, canon = (h[7] ~= "" and h[7]) or nil }
    if parts[2] == "R" then
        -- Sent by name: rebuild it from our own built-in copy of that guide.
        local fp = st.ref and string.match(st.ref, ":(%x+)$")
        local b = fp and Bundle()[fp]
        if not b then return nil, "missing" end
        local gear, drops, quests = MyGear(b.guide), MyDrops(b.guide), MyQuests(b.guide, true)
        local gh, dh = Unbits(parts[3], #gear), Unbits(parts[4], #drops)
        for i, r in ipairs(gear) do
            st.rows[i] = { bracket = r.bracket, slot = r.slot, itemID = r.itemID, have = gh[i], name = r.name }
        end
        for i, d in ipairs(drops) do
            st.drops[i] = { itemID = d.itemID, have = dh[i], level = d.level, dungeon = d.dungeon, boss = d.boss, name = d.name }
        end
        local prog = {}
        for q in string.gmatch((parts[5] or "") .. ";", "([^;]*);") do prog[#prog + 1] = q end
        for i, q in ipairs(quests) do
            local sv, at, of = string.match(prog[i] or "0", "^(%d)%:?(%d*)%:?(%d*)$")
            q.state, q.at, q.of = tonumber(sv) or 0, tonumber(at) or 0, tonumber(of) or 0
            st.quests[i] = q
        end
        return st
    end
    for row in string.gmatch(parts[2] or "", "[^;]+") do
        local f = Fields(row)
        local b, sl = f[1], tonumber(f[2])
        if b and b ~= "" and sl and SLOTS[sl] then
            -- An item name can hold a comma-free remainder only, so the rest is the name.
            local name = f[5] and table.concat(f, ",", 5) or ""
            st.rows[#st.rows + 1] = { bracket = b, slot = SLOTS[sl], itemID = tonumber(f[3]) or 0, have = f[4] == "1", name = W(name) }
        end
    end
    for row in string.gmatch(parts[3] or "", "[^;]+") do
        local f = Fields(row)
        if tonumber(f[1]) then
            st.drops[#st.drops + 1] = { itemID = tonumber(f[1]), have = f[2] == "1", level = tonumber(f[3]) or 0, dungeon = W(f[4]) or "", boss = W(f[5]) or "", name = W(f[6]) or "" }
        end
    end
    for row in string.gmatch(parts[4] or "", "[^;]+") do
        local f = Fields(row)
        if tonumber(f[1]) then
            st.quests[#st.quests + 1] = { id = tonumber(f[1]), state = tonumber(f[2]) or 0, level = tonumber(f[3]) or 0, item = W(f[4]) or "", name = W(f[5]) or "",
                at = tonumber(f[6]) or 0, of = tonumber(f[7]) or 0, zone = W(f[8]) or "" }
        end
    end
    return st
end
GT.ReadFriendState = ReadState

-- Your own state in the same shape as everyone else's, for the windows.
function GT.MyStateTable()
    local class = UnitClass and select(2, UnitClass("player"))
    local st = ReadState(MyState(true)) or { rows = {}, drops = {}, quests = {} }
    st.class = class or st.class
    return st
end

-- Sending ------------------------------------------------------------------------------

-- The group's add-on channel: a group made by the dungeon finder talks on
-- INSTANCE_CHAT, not PARTY (PARTY messages there never arrive).
function GT.GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and LE_PARTY_CATEGORY_HOME then
        local okI, inst = pcall(IsInGroup, LE_PARTY_CATEGORY_INSTANCE)
        local okH, home = pcall(IsInGroup, LE_PARTY_CATEGORY_HOME)
        if okI and inst and not (okH and home) then return "INSTANCE_CHAT" end
    end
    return "PARTY"
end

-- The game lets an add-on send only a few messages in a burst, then a steady
-- trickle; anything over that is turned away. Each channel name gets its own
-- allowance ("bucket"). Sends start fast and only slow down on a channel the
-- game actually pushes back on, then speed up again; a turned-away piece is
-- tried again on another channel instead of lost.
local BURST = 10                     -- messages per channel in a burst
local FAST, SLOW = 0.3, 1.2          -- seconds per message after the burst: the quickest and the most careful pace
local buckets = {}
local function Clock() return (GetTime and GetTime()) or Now() end
for _, p in ipairs(PREFIXES) do buckets[p] = { tokens = BURST, at = nil, refill = 0.5 } end
local function Fill(b, now)
    b.at = b.at or now
    b.tokens = math.min(BURST, b.tokens + (now - b.at) / b.refill)
    b.at = now
end
-- The channel with the most room right now, or nil and how long until one has room.
local function PickPrefix(now)
    local best, wait
    for _, p in ipairs(PREFIXES) do
        local b = buckets[p]
        Fill(b, now)
        if b.tokens >= 1 and (not best or b.tokens > buckets[best].tokens) then best = p end
        local w = (1 - b.tokens) * b.refill
        if not wait or w < wait then wait = w end
    end
    return best, math.max(0.05, wait or 1)
end
local function Throttled(ok, res)
    if not ok then return false end              -- an error, not the limit: don't retry
    if res == false then return true end         -- older clients: false when not sent
    if type(res) == "number" and res ~= 0 then
        local E = Enum and Enum.SendAddonMessageResult
        if E and E.AddonMessageThrottle then return res == E.AddonMessageThrottle end
        return true
    end
    return false
end
GT.sendStats = { sent = 0, retried = 0 }

local queue, sending = {}, false
local function Later(sec, fn) if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end end
local function Pump()
    -- Nothing goes out to a friend who can't be reached or has left the game.
    while queue[1] and queue[1][1] ~= "PARTY" and (unreachable[queue[1][1]] or not (listed[queue[1][1]] and listed[queue[1][1]].online)) do
        table.remove(queue, 1)
    end
    local m = queue[1]
    if not m then sending = false; return end
    local now = Clock()
    local prefix, wait = PickPrefix(now)
    if not prefix then Later(wait, Pump); return end
    local b = buckets[prefix]
    local channel, target = "WHISPER", Address(m[1])
    local account = m[1] ~= "PARTY" and not byWhisper[m[1]] and C_BattleNet and C_BattleNet.SendGameData and listed[m[1]].account
    if m[1] == "PARTY" then
        channel, target = GT.GroupChannel(), nil
    elseif account then
        channel = "BATTLENET"
    else
        local w = whispered[m[1]] or {}
        w.to, w.at = target, Clock()
        whispered[m[1]] = w
    end
    local ok, res
    if account then
        ok, res = pcall(C_BattleNet.SendGameData, account, prefix, m[2])
    elseif C_ChatInfo and C_ChatInfo.SendAddonMessage then
        ok, res = pcall(C_ChatInfo.SendAddonMessage, prefix, m[2], channel, target)
    elseif SendAddonMessage then
        ok, res = pcall(SendAddonMessage, prefix, m[2], channel, target)
    end
    GT.lastSend = GT.lastSend or {}
    GT.lastSend[channel] = { at = Now(), ok = ok, res = res }
    if Throttled(ok, res) and (m.tries or 0) < 5 then
        -- Turned away: keep it at the front and wait for the limit to clear.
        m.tries = (m.tries or 0) + 1
        GT.sendStats.retried = GT.sendStats.retried + 1
        b.tokens = 0
        b.refill = math.min(SLOW, b.refill * 1.5)   -- that channel is full: go easier on it
        Later(0.1, Pump)                              -- try again, likely on another channel
        return
    end
    table.remove(queue, 1)
    local E = Enum and Enum.SendAddonMessageResult
    if channel == "WHISPER" and ok and E and E.TargetOffline and res == E.TargetOffline then WhisperFailed(m[1]) end
    b.tokens = b.tokens - 1
    b.refill = math.max(FAST, b.refill * 0.97)        -- going well: ease back up to speed
    GT.sendStats.sent = GT.sendStats.sent + 1
    Later(SEND_GAP, Pump)
end
-- `to` is a friend's name, or "PARTY" for your group.
local function Send(to, msg, text)
    if unreachable[to] then return end
    -- A newer state to the same place replaces one still waiting.
    if string.sub(msg, 1, 2) == "S^" then
        for i = #queue, 1, -1 do
            if queue[i][1] == to and queue[i].kind == "S^" and queue[i].old then table.remove(queue, i) end
        end
    end
    -- Every message starts with your character name ("@Name@"): WoW Forever
    -- doesn't always label add-on messages with the plain character name, so
    -- the group couldn't match them to you.
    -- Guide pieces carry just the name (they're most of the traffic); the short
    -- messages also carry the character ID.
    local kind = string.sub(msg, 1, 2)
    local short = kind == "S^" and not string.find(msg, "^S%^%d+%^1/")   -- the first piece carries the ID too
    -- Friends get the full name: versions before 1.5.2 look for exactly that name in
    -- their friends list, and ignored whispers that had the first name alone.
    local me = to == "PARTY" and Me() or MyFullName()
    local tag = short and ("@" .. me .. "@") or ("@" .. me .. "#" .. MyGUID() .. "@")
    local m = { to, tag .. msg, text = text, kind = kind }
    if to == "PARTY" then
        -- Your group comes first: group messages go ahead of whispers to friends,
        -- so a long line of friend updates (at login, say) doesn't hold up the group.
        local at = #queue + 1
        for i = 1, #queue do
            if queue[i][1] ~= "PARTY" and not (i == 1 and sending) then at = i; break end
        end
        table.insert(queue, at, m)
    else
        queue[#queue + 1] = m
    end
    if not sending then sending = true; Pump() end
end
GT.FriendsSend = Send

local lastSent, seq = {}, 0
local function SendState(to, force, full)
    if to == "PARTY" then
        if not GT.Opt("shareGroup") or #PartyMembers() == 0 then return end
    elseif not GT.Opt("shareFriends") or unreachable[to] then
        return
    end
    local gap = to == "PARTY" and PARTY_GAP or RESEND_GAP
    if not force and lastSent[to] and Now() - lastSent[to] < gap then return end
    local text = MyState(full)
    -- The same guide is already on its way there: let it finish instead of
    -- starting over (restarts were why a long guide could never arrive).
    for _, m in ipairs(queue) do
        if m[1] == to and m.text == text and not m.old then return end
    end
    lastSent[to] = Now()
    for _, m in ipairs(queue) do if m[1] == to then m.old = true end end
    seq = (seq % 999) + 1
    -- Cut on whole letters: a piece that ends halfway through a letter like
    -- "—" or "é" isn't valid text, and the game drops such a message, so the
    -- guide never finished arriving.
    -- As much as fits in one message: 255 bytes, less the name tag and the
    -- "S^seq^i/n^" header.
    local size = math.max(100, 254 - (#(to == "PARTY" and Me() or MyFullName()) + 2) - 14)
    local chunks, at = {}, 1
    while at <= #text do
        local room = #chunks == 0 and (size - #MyGUID() - 1) or size
        local stop = math.min(#text, at + room - 1)
        while stop < #text and stop > at do
            local b = string.byte(text, stop + 1)
            if b < 128 or b >= 192 then break end   -- the next byte starts a letter
            stop = stop - 1
        end
        chunks[#chunks + 1] = string.sub(text, at, stop)
        at = stop + 1
    end
    if #chunks == 0 then chunks[1] = "" end
    local total = #chunks
    for i = 1, total do
        Send(to, "S^" .. seq .. "^" .. i .. "/" .. total .. "^" .. chunks[i], text)
    end
end
GT.SendState = SendState

-- Friends we know have the beta and are online.
local known = {}
-- A hello lists the guides you already hold ("Name:fingerprint"), so anyone
-- whose guide you have up to date doesn't send it again.
local HeldHash
local function SayHello(to)
    local held = {}
    if to == "PARTY" then
        for _, m in ipairs(PartyMembers()) do
            local h = HeldHash(m.name)
            if h then held[#held + 1] = (SafeGUID(m.unit) or m.name) .. ":" .. h end
        end
    else
        local h = HeldHash(to)
        if h then held[1] = First(to) .. ":" .. h end   -- they know themselves by first name
    end
    Send(to, "H^" .. VERSION .. "^" .. table.concat(held, ";"))
end
local function HelloAll()
    if GT.Opt("shareFriends") then
        for name, f in pairs(FriendsList()) do
            if f.online and not f.far then SayHello(name) end
        end
    end
    if GT.Opt("shareGroup") and #PartyMembers() > 0 then SayHello("PARTY") end
end
GT.FriendsHello = HelloAll

-- The game couldn't deliver a whisper to this friend.
WhisperFailed = function(name)
    local w = whispered[name]
    if not w or w.retry or unreachable[name] then return end
    if w.to ~= name and UniqueNames() then
        -- It went to "Name-Realm": try once more with the name alone. The short wait
        -- lets errors about messages already sent pass by.
        badAddress[w.to] = true
        w.retry = true
        Later(2, function()
            w.retry = nil
            if GT.Opt("shareFriends") then SayHello(name) end
        end)
        return
    end
    unreachable[name] = true
    known[name] = nil
    byWhisper[name] = nil
    if DB().friends[name] then DB().friends[name].byWhisper = nil end
end
-- The friend a "No player named X is currently playing" is about, if we just whispered
-- them. nil for anything else, such as a whisper you typed to someone else.
local notFoundA, notFoundB
local function Plainer(n) return (string.gsub(string.lower(n), "%-", " ")) end
local function FailedWhisper(text)
    if not next(whispered) then return nil end
    text = GT.Plain(text)
    if not text or type(ERR_CHAT_PLAYER_NOT_FOUND_S) ~= "string" then return nil end
    if not notFoundA then
        notFoundA, notFoundB = string.match(ERR_CHAT_PLAYER_NOT_FOUND_S, "^(.-)%%%d*%$?s(.*)$")
        if not notFoundA then return nil end
    end
    if #text <= #notFoundA + #notFoundB or string.sub(text, 1, #notFoundA) ~= notFoundA
        or (notFoundB ~= "" and string.sub(text, -#notFoundB) ~= notFoundB) then return nil end
    local who = Plainer(string.sub(text, #notFoundA + 1, #text - #notFoundB))
    local now = Clock()
    for name, w in pairs(whispered) do
        if now - w.at <= ERROR_WAIT and (who == Plainer(w.to) or who == Plainer(name) or who == Plainer(First(name))) then return name end
    end
    return nil
end
-- Keep that error out of chat when our own hidden message caused it.
do
    local add = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
    if add then pcall(add, "CHAT_MSG_SYSTEM", function(_, _, text) return FailedWhisper(text) ~= nil end) end
end
-- Ask the group for plans we don't have yet (e.g. right after loading into a dungeon,
-- where the group may now talk on the instance channel).
function GT.GroupHello()
    if not GT.Opt("shareGroup") then return end
    for _, m in ipairs(PartyMembers()) do
        if not (GT.PartyState and GT.PartyState(m.name)) then SayHello("PARTY"); return end
    end
end


-- Recurring group check, kept quiet: nothing shows in chat and nothing pops up.
--   * Every 20 sec: groupmates we haven't heard from yet are asked again (a
--     hello that went missing: joined before logging in, a /reload, a zone change).
--   * Every 60 sec: you tell the group a fingerprint of your guide ("V^"). Anyone
--     whose copy doesn't match asks just you for it ("R^"), so only what's
--     missing or out of date is sent.
-- It pauses in combat and when group sharing is off.
local ASK_EVERY, CHECK_EVERY = 20, 60
local lastAsked = {}   -- name -> when we last asked them directly
local function AskFor(name)
    if lastAsked[name] and Now() - lastAsked[name] < ASK_EVERY then return end
    lastAsked[name] = Now()
    Send("PARTY", "R^" .. name)
end
local function GroupCheck(full)
    if not GT.Opt("shareGroup") then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local ms = PartyMembers()
    if #ms == 0 then return end
    for _, m in ipairs(ms) do
        if not (GT.PartyState and GT.PartyState(m.name)) then SayHello("PARTY"); break end
    end
    if full then Send("PARTY", "V^" .. Hash(MyState())) end
end
GT.GroupCheck = GroupCheck
-- You joined a group, someone joined yours, or you came out of a loading screen:
-- check the group right away, then a few more times over the next half minute,
-- since names and the party channel can take a moment to be ready.
local soonID = 0
local function CheckSoon()
    soonID = soonID + 1
    local id = soonID
    for k in pairs(lastAsked) do lastAsked[k] = nil end
    for _, sec in ipairs({ 1, 4, 10, 25 }) do
        local function go()
            if id ~= soonID then return end   -- a newer change started its own checks
            if not GT.Opt("shareGroup") or #PartyMembers() == 0 then return end
            SayHello("PARTY")
            GroupCheck(true)
        end
        if C_Timer and C_Timer.After then C_Timer.After(sec, go) elseif sec == 1 then go() end
    end
end
GT.GroupCheckSoon = CheckSoon
-- The Sync button and /ltrail sync: ask everyone for their guide now, then keep
-- checking for the next half minute. Returns false when there's no group.
--
-- Debounced: while a sync is running (and for a few seconds after it ends),
-- more presses do nothing, so mashing the button can't flood the group.
local SYNC_MIN, SYNC_MAX, SYNC_COOLDOWN = 3, 30, 5
local syncStart, syncEnd = nil, nil
-- Whether everyone in the group has sent a current guide and nothing is waiting to go out.
local function SyncDone()
    if #queue > 0 then return false end
    for _, m in ipairs(PartyMembers()) do
        if not (GT.PartyState and GT.PartyState(m.name)) then return false end
    end
    return true
end
-- "syncing" while a sync runs, "cooldown" just after, nil when you can press it.
function GT.SyncStatus()
    local now = Clock()
    if syncStart then
        local t = now - syncStart
        if t >= SYNC_MAX or (t >= SYNC_MIN and SyncDone()) then
            syncStart, syncEnd = nil, now
            Redraw()
        else
            return "syncing"
        end
    end
    if syncEnd and now - syncEnd < SYNC_COOLDOWN then return "cooldown" end
    return nil
end
function GT.CheckGroupNow()
    local ms = PartyMembers()
    if #ms == 0 then return false end
    if GT.SyncStatus() then return true end   -- already syncing: this press is ignored
    syncStart, syncEnd = Clock(), nil
    for k in pairs(lastAsked) do lastAsked[k] = nil end
    SayHello("PARTY")
    for _, m in ipairs(ms) do
        if not (GT.PartyState and GT.PartyState(m.name)) then AskFor(m.name) end
    end
    Send("PARTY", "V^" .. Hash(MyState()))
    CheckSoon()
    return true
end
do
    local t, acc, since = CreateFrame("Frame"), 0, 0
    t:SetScript("OnUpdate", function(_, dt)
        acc = acc + (dt or 0)
        if acc < ASK_EVERY then return end
        since = since + acc
        acc = 0
        local full = since >= CHECK_EVERY
        if full then since = 0 end
        GroupCheck(full)
    end)
end

local function AddFeed(who, itemID, name, where, level)
    local feed = DB().feed
    table.insert(feed, 1, { who = who, id = tonumber(itemID) or 0, item = name, where = where or "", at = Now(), level = tonumber(level) })
    while #feed > FEED_MAX do table.remove(feed) end
    Redraw()
end
GT.FriendsAddFeed = AddFeed

-- Your state changed (a quest, your level, what you track): the group hears about it soon.
local dirty = false
local function Dirty()
    if dirty then return end
    dirty = true
    local function go()
        dirty = false
        SendState("PARTY")
        Redraw()
    end
    -- A short wait gathers a burst of changes (turning in, then picking up
    -- the next quest) into one send.
    if C_Timer and C_Timer.After then C_Timer.After(PARTY_GAP * 2, go) else go() end
end
GT.CoopDirty = Dirty

-- Receiving ------------------------------------------------------------------------------

local party = {}    -- groupmate name -> what they sent (not saved)
local pieces = {}   -- sender .. channel -> { seq, got = { [i] = text }, total }

local labelOf = {}   -- the game's sender label -> the groupmate it belongs to (learned from character IDs)
local heard = {}     -- name -> { at, channel, kind } of the last Loot Trail message (for /ltrail partycheck)
local function OnMessage(prefix, text, channel, sender, battleNet)
    if not IS_PREFIX[prefix] or type(text) ~= "string" then return end
    -- The name the sender put in the message is their real character name;
    -- the game's sender label can be something else entirely.
    -- Matched in this order, so a message gets through whatever the game calls
    -- its sender: the sender's character ID (GUID) against the group's, then
    -- the name they put in, then the game's label (which can carry a surname,
    -- like "Clem Kaelius" for Clem).
    local tag, rest = string.match(text, "^@([^@]+)@(.*)$")
    if tag then text = rest end
    local tagged, guid = nil, nil
    if tag then
        tagged, guid = string.match(tag, "^([^#]*)#(.*)$")
        if not tagged then tagged = tag end
        if guid == "" then guid = nil end
    end
    local who = ByGUID(guid)
    if who then labelOf[sender] = who end   -- remember: this game label is this character
    if not who and labelOf[sender] and InParty(labelOf[sender]) then who = labelOf[sender] end
    if not who and tagged and tagged ~= "" and InParty(Short(tagged)) then who = Short(tagged) end
    if not who then who = ByLabel(sender) end
    if not who and tagged and tagged ~= "" then who = Short(tagged) end
    if not who then who = Short(sender) end
    local fromParty = channel == "PARTY" or channel == "INSTANCE_CHAT"
    local friends = FriendsList()
    local friend = FriendKey(friends, sender, tagged and Short(tagged) or who)   -- their name in the friends list
    if not fromParty and friend then who = friend end
    -- Where to whisper back, unless it would lose a friend's surname.
    if not fullName[who] and (string.find(sender, " ", 1, true) or not string.find(who, " ", 1, true)) then fullName[who] = sender end
    heard[who] = { at = Now(), channel = channel, kind = string.sub(text, 1, 1), sender = sender }
    if fromParty then
        if who == Me() or not InParty(who) then return end
    elseif not friend then
        return                              -- whispers only from friends
    else
        unreachable[who] = nil              -- they're there after all
    end
    local kind = string.sub(text, 1, 2)
    if kind == "H^" then
        -- Skip the send when the asker already holds our current guide.
        local held = string.match(text, "^H%^%d+%^(.*)$")
        local myHash = Hash(MyState())
        local mine, mineByID = Me() .. ":" .. myHash, MyGUID() .. ":" .. myHash
        local upToDate = false
        if held then
            for e in string.gmatch(held, "[^;]+") do if e == mine or e == mineByID then upToDate = true end end
        end
        if fromParty then
            if not upToDate then SendState("PARTY", true) end
        else
            known[who] = true
            byWhisper[who] = not battleNet and (tonumber(string.match(text, "^H%^(%d+)")) or 0) < 5 or nil
            if upToDate then Send(who, "U^" .. myHash) else SendState(who, true) end
            if not (DB().friends[who] and DB().friends[who].fresh) then SayHello(who) end
        end
    elseif kind == "U^" then
        -- A friend's "you already have my guide": their saved copy counts as current.
        local f = DB().friends[who]
        if f and f.hash == string.sub(text, 3) then f.fresh = true; f.seen = Now(); known[who] = true; Redraw() end
    elseif kind == "S^" then
        if not fromParty then known[who] = true end
        local s, i, total, body = string.match(text, "^S%^(%d+)%^(%d+)/(%d+)%^(.*)$")
        if not s then return end
        local key = who .. (fromParty and "@party" or "")
        -- Pieces travel on several channels and can arrive out of order, so each
        -- send (seq) is collected on its own; the first one complete wins.
        pieces[key] = pieces[key] or {}
        local p = pieces[key][s]
        if not p then p = { seq = s, got = {}, total = tonumber(total), at = Now() }; pieces[key][s] = p end
        p.got[tonumber(i)] = body
        for n = 1, p.total do if not p.got[n] then return end end
        pieces[key] = nil
        local whole = table.concat(p.got)
        local st, why = ReadState(whole)
        if not st and why == "missing" then
            -- Sent by name, but we don't have that guide (or that version): ask for the full copy.
            if fromParty then Send("PARTY", "F^" .. who) else Send(who, "F^") end
            return
        end
        if st then
            st.seen = Now(); st.fresh = true; st.hash = st.canon or Hash(whole)
            if fromParty then party[who] = st end
            local fl = friend and friends[friend]
            if fl then st.bnet = fl.bnet; st.byWhisper = byWhisper[friend]; DB().friends[friend] = st end
            Redraw()
        end
    elseif kind == "V^" and fromParty then
        -- A groupmate's fingerprint: ask them for their guide only if ours is missing or old.
        local h = string.sub(text, 3)
        local st = party[who]
        if not (st and st.hash == h) then AskFor(who) end
    elseif kind == "F^" then
        -- Someone couldn't rebuild our guide by name: send it in full.
        if fromParty then
            if string.sub(text, 3) == Me() then SendState("PARTY", true, true) end
        else
            SendState(who, true, true)
        end
    elseif kind == "R^" and fromParty then
        -- Someone asked for one person's guide: answer only if it's ours.
        if string.sub(text, 3) == Me() then SendState("PARTY", true) end
    elseif kind == "G^" then
        local id, name, rest = string.match(text, "^G%^(%d+)%^([^%^]*)%^?(.*)$")
        local where, lvl = string.match(rest or "", "^([^%^]*)%^?(%d*)$")
        if id then
            id = tonumber(id)
            if friend and GT.Opt("friendsFeed") then
                -- One pickup can arrive twice (by whisper and in the group).
                local top = DB().feed[1]
                if not (top and top.who == friend and top.id == id and Now() - (top.at or 0) < 10) then AddFeed(friend, id, name, where, lvl) end
            end
            for _, st in pairs({ friend and DB().friends[friend] or nil, party[who] }) do
                for _, r in ipairs(st.rows or {}) do if r.itemID == id then r.have = true end end
                for _, d in ipairs(st.drops or {}) do if d.itemID == id then d.have = true end end
            end
            Redraw()
        end
    end
end
GT.FriendsOnMessage = OnMessage

-- What a groupmate sent, by name (nil if they haven't, or don't have Loot Trail).
-- A groupmate's guide: what they sent the group, or, for a friend, what they
-- last sent you directly (the group's copy can lag or be off in settings).
local function PartyFriend(name)
    for _, m in ipairs(PartyMembers()) do
        if m.name == name then return DB().friends[m.full] or DB().friends[name] end
    end
    return nil
end
function GT.PartyState(name)
    if party[name] then return party[name] end
    local f = PartyFriend(name)
    if f and f.fresh then return f end
    return nil
end
-- Whether we've heard from this groupmate's Loot Trail at all (their guide may still be on its way).
function GT.HasLootTrail(name) return heard[name] ~= nil or party[name] ~= nil end
function GT.ClearParty() party = {} end
HeldHash = function(name)
    local st = party[name] or DB().friends[name] or PartyFriend(name)
    return st and st.hash or nil
end

-- /ltrail partycheck: who's in the group, and what Loot Trail heard from each.
function GT.PartyReport()
    local ms = PartyMembers()
    if #ms == 0 then GT.Say("Party check: you're not in a party" .. ((IsInRaid and IsInRaid()) and " (raids aren't used)." or ".")) return end
    for _, m in ipairs(ms) do
        local h = heard[m.name]
        GT.Say(string.format("Party check: %s - %s, %s.", m.name,
            h and string.format("heard %ds ago on %s (%s from %s)", math.floor(Now() - h.at), tostring(h.channel), tostring(h.kind), tostring(h.sender)) or "nothing heard yet",
            party[m.name] and "group guide received" or (PartyFriend(m.name) and "friend guide only" or "no guide")))
        local pcs = pieces[m.name .. "@party"]
        local pc
        for _, x in pairs(pcs or {}) do if not pc or (x.at or 0) > (pc.at or 0) then pc = x end end
        if pc then
            local got = 0
            for _ in pairs(pc.got) do got = got + 1 end
            GT.Say(string.format("Party check: %s - guide arriving, %d of %d pieces so far.", m.name, got, pc.total or 0))
        end
    end
    local names = {}
    for n, h in pairs(heard) do if not InParty(n) then names[#names + 1] = n .. " (" .. tostring(h.sender) .. ")" end end
    if #names > 0 then GT.Say("Party check: also heard from " .. table.concat(names, ", ") .. ".") end
    local ch = GT.GroupChannel()
    local ls = GT.lastSend and GT.lastSend[ch]
    GT.Say(string.format("Party check: group channel %s; last send %s.", ch,
        ls and string.format("%ds ago, %s (result %s)", math.floor(Now() - ls.at), ls.ok and "sent" or "FAILED", tostring(ls.res)) or "none yet"))
    local ss = GT.sendStats or {}
    GT.Say(string.format("Party check: %d messages sent, %d held back and resent because the game's send limit was hit; %d waiting.",
        ss.sent or 0, ss.retried or 0, #queue))
    GT.Say("Party check: sharing with the group is " .. (GT.Opt("shareGroup") and "on" or "OFF") .. ". Asking the group again now (it also checks by itself every 20 to 60 sec).")
    if GT.Opt("shareGroup") then SayHello("PARTY") end
end

-- Groupmates whose guides want this item and don't have it yet.
function GT.GroupNeeders(itemID, name)
    local out = {}
    itemID = tonumber(itemID) or 0
    local lname = name and string.lower(name) or nil
    for _, m in ipairs(PartyMembers()) do
        local st = party[m.name]
        if st then
            for _, d in ipairs(st.drops or {}) do
                if not d.have and ((itemID > 0 and d.itemID == itemID) or (lname and string.lower(d.name or "") == lname)) then
                    out[#out + 1] = m.name
                    break
                end
            end
        end
    end
    table.sort(out)
    return out
end

-- Your new pickups ------------------------------------------------------------------------

-- Compares the guide items you own with last time: new ones go in the feed, to friends and to the group.
local function CheckPickups(quiet)
    local c = CharDB()
    local changed = false
    local seen = {}
    local function one(id, name, where)
        if id <= 0 or seen[id] then return end
        seen[id] = true
        if c.owned[id] or not Have(id) then return end
        c.owned[id] = true
        changed = true
        if quiet then return end
        local level = UnitLevel and UnitLevel("player") or nil
        AddFeed(Me(), id, name, where or "", level)
        local msg = "G^" .. id .. "^" .. Clean(name) .. "^" .. Clean(where or "") .. "^" .. (level or "")
        if GT.Opt("shareFriends") then
            for fname in pairs(known) do
                local f = FriendsList()[fname]
                if f and f.online then Send(fname, msg) end
            end
        end
        if GT.Opt("shareGroup") and #PartyMembers() > 0 then Send("PARTY", msg) end
    end
    -- Where it came from: "Boss · Dungeon", or "Quest: name".
    local function from(boss, place) return (boss ~= "" and place ~= "") and (boss .. " · " .. place) or (boss ~= "" and boss or place) end
    for _, d in ipairs(MyDrops()) do one(d.itemID, d.name, from(d.boss or "", d.dungeon or "")) end
    for _, r in ipairs(MyGear()) do one(r.itemID, r.name, from(r.boss or "", (r.where ~= "" and r.where) or r.source or "")) end
    if changed and not quiet then
        for fname in pairs(known) do SendState(fname) end
        Dirty()
    end
    return changed
end
GT.FriendsCheckPickups = CheckPickups

function GT.FriendsAgo(t)
    local d = Now() - (t or 0)
    if d < 90 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. " min ago" end
    if d < 86400 then local h = math.floor(d / 3600); return h .. (h == 1 and " hour ago" or " hours ago") end
    local n = math.floor(d / 86400); return n == 1 and "yesterday" or (n .. " days ago")
end

-- Friends who have sent their gear and are still on your friends list, online first.
function GT.FriendNames()
    local list, out = FriendsList(), {}
    for name, st in pairs(DB().friends) do
        if list[name] then
            out[#out + 1] = name
        elseif st.bnet then
            -- A Battle.net friend who isn't on WoW Forever right now: still listed, offline.
            list[name] = { online = false, level = st.level, class = st.class, bnet = true }
            out[#out + 1] = name
        end
    end
    -- Online friends first, then by name.
    table.sort(out, function(a, b)
        local oa, ob = list[a].online and 1 or 0, list[b].online and 1 or 0
        if oa ~= ob then return oa > ob end
        return a < b
    end)
    return out, list
end

-- Invite a friend to your group.
function GT.InviteFriend(name)
    if not name or name == "" then return false end
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not fn then return false end
    local ok = pcall(fn, name)
    if ok then GT.Say("Invited " .. name .. " to your group.") end
    return ok
end

-- Tracking a quest changes what the group sees.
local origTrack, origUntrack = GT.Track, GT.Untrack
if origTrack then
    GT.Track = function(r, ...)
        local a, b = origTrack(r, ...)
        -- The guide's quest, not just the step of its chain you're on.
        GT.trackedEntry = GT.tracked and type(r) == "table" and (r.entry and r.entry.id or r.id) or nil
        Dirty()
        return a, b
    end
end
if origUntrack then GT.Untrack = function(...) local a, b = origUntrack(...); GT.trackedEntry = nil; Dirty(); return a, b end end

-- Events ---------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
pcall(ev.RegisterEvent, ev, "BN_CHAT_MSG_ADDON")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("FRIENDLIST_UPDATE")
-- Battle.net friends coming online, logging into a character, or leaving.
for _, e in ipairs({ "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:RegisterEvent("QUEST_ACCEPTED")
ev:RegisterEvent("QUEST_REMOVED")
ev:RegisterEvent("PLAYER_LEVEL_UP")
local wasOnline, wasParty = {}, {}
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        for _, p in ipairs(PREFIXES) do
            if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, p)
            elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, p) end
        end
        for name, st in pairs(DB().friends) do st.fresh = nil; byWhisper[name] = st.byWhisper end
        CheckPickups(true)   -- what you already own isn't news
        if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends) end
        if C_Timer and C_Timer.After then C_Timer.After(5, HelloAll) else HelloAll() end
        for name, f in pairs(FriendsList()) do wasOnline[name] = f.online and not f.far end
        for _, m in ipairs(PartyMembers()) do wasParty[m.name] = true end
    elseif event == "CHAT_MSG_ADDON" then
        -- prefix, text, channel, sender: skipped if the game hides any of them.
        local prefix, text, channel, sender = ...
        prefix, text, channel, sender = GT.Plain(prefix), GT.Plain(text), GT.Plain(channel), GT.Plain(sender)
        if prefix and text and channel and sender then OnMessage(prefix, text, channel, sender) end
    elseif event == "BN_CHAT_MSG_ADDON" then
        -- The same messages through Battle.net: the sender is a game account, not a name.
        local prefix, text, _, account = ...
        prefix, text = GT.Plain(prefix), GT.Plain(text)
        if prefix and text and IS_PREFIX[prefix] and not GT.IsSecret(account) then
            for name, f in pairs(FriendsList()) do
                if f.account and f.account == account then OnMessage(prefix, text, "WHISPER", name, true) break end
            end
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        local name = FailedWhisper((...))
        if name then WhisperFailed(name) end
    elseif event == "FRIENDLIST_UPDATE" or event == "BN_FRIEND_INFO_CHANGED" or event == "BN_FRIEND_ACCOUNT_ONLINE" or event == "BN_FRIEND_ACCOUNT_OFFLINE" then
        -- Say hello to friends who just came online.
        local list = FriendsList()
        for name, f in pairs(list) do
            local here = f.online and not f.far
            if here and not wasOnline[name] then
                unreachable[name] = nil
                if GT.Opt("shareFriends") then SayHello(name) end
            end
            if not f.online then known[name] = nil end
            wasOnline[name] = here
        end
        -- A Battle.net friend who left the game drops off the list: they're offline now.
        for name in pairs(wasOnline) do
            if not list[name] then wasOnline[name] = false; known[name] = nil end
        end
        Redraw()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- After a loading screen or /reload: check the group again.
        if #PartyMembers() > 0 then CheckSoon() end
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- Someone new in the group: say hello so they send their guide (and get yours).
        local now, new = {}, false
        for _, m in ipairs(PartyMembers()) do
            now[m.name] = true
            if not wasParty[m.name] then new = true end
        end
        for name in pairs(party) do if not now[name] then party[name] = nil end end
        wasParty = now
        if new then CheckSoon() end
        Redraw()
    elseif event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "PLAYER_LEVEL_UP" then
        Dirty()
    else
        CheckPickups(false)
    end
end)
