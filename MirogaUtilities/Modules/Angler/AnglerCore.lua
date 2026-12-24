-- Angler: the fishing bar inside Miroga Utilities.
-- This file is the small core the fishing files need: events, saved data, prices, item names.
--   settings: MirogaUtilitiesDB.angler (per character, like every Miroga setting)
--   catches, lifetime numbers, sessions: MirogaAnglerDB (account)
local ADDON, root = ...
local ns = {}
root.Angler = ns

ns.MEDIA = "Interface\\AddOns\\MirogaUtilities\\Modules\\Angler\\media\\"

ns.DEFAULTS = {
    fishing = true,
    fishBarAuto = true, fishEasyCast = true, fishSound = true, fishAutoLoot = true, fishInteract = true,
    fishMarker = true, fishFolded = false,
    fishKey = "SPACE", fishJumpKey = "SHIFT-SPACE", fishLureKey = "", fishGearKey = "", fishCatchKey = "",
    fishGearAuto = false, fishGearBack = false, fishAutoLure = false, fishLure = 0,
    fishCombatGear = true, fishAfterFight = true, fishRecap = true, fishBarSkill = true, fishBarZone = true,
    fishHideUI = "never", fishRoute = "north", fishHideChat = "show", fishKeepMinimap = false,
    fishSoundBG = true, fishBoost = 0, fishFood = 0, fishVolMaster = 1, fishVolSFX = 1, fishVolMusic = 0, fishVolAmbience = 0,
    fishSndCatch = false, fishSndEscape = false, fishSndRemind = false, fishSndEvent = false,
    fishRemindAfter = 15, fishBarScale = 1, fishBarLock = false,
}

-- ---------------------------------------------------------------------------
-- text: English only

function ns.L(s) return s end
ns.ChatText = ns.L
function ns.Upper(s) return type(s) == "string" and s:upper() or s end
function ns.SetUpper(fs, text) fs:SetText(ns.Upper(text)) end
ns.Tooltip = GameTooltip

function ns.Print(msg)
    root.Chat("|cff" .. root.ACCENT_HEX .. "Angler:|r " .. tostring(msg))
end

function ns.AnySecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- events: ns.On for the game's, ns.Listen / ns.Fire for our own; one error never stops the others

local handlers, listeners = {}, {}
local frame = CreateFrame("Frame")

function ns.On(event, fn)
    if handlers[event] == false then return end
    if not handlers[event] then
        if not pcall(frame.RegisterEvent, frame, event) then handlers[event] = false; return end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
end

function ns.Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
    for _, fn in ipairs(listeners[message] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then geterrorhandler()(err) end
    end
end

-- ---------------------------------------------------------------------------
-- items and prices

local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
function ns.ItemName(id)
    if not id then return nil end
    local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    return n or (GetInfo and (GetInfo(id)))
end
function ns.ItemIcon(id)
    local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Auctionator's price (the only price source installed)
function ns.Price(id)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.GetAuctionPriceByItemID and id) then return nil end
    local ok, price = pcall(api.GetAuctionPriceByItemID, "MirogaUtilities", id)
    if ok and type(price) == "number" and price > 0 then return price end
end

-- ---------------------------------------------------------------------------
-- characters

function ns.Me() return ns.db and ns.db.chars and ns.db.chars[ns.charKey] end
function ns.CharName(c) return c and c.name or nil end

local function Remember()
    local guid = UnitGUID("player")
    if not guid or ns.AnySecret(guid) then return end
    ns.charKey = guid
    ns.db.chars = ns.db.chars or {}
    local c = ns.db.chars[guid] or {}
    c.name = UnitName("player")
    c.class = select(2, UnitClass("player"))
    ns.db.chars[guid] = c
end

-- ---------------------------------------------------------------------------
-- Stranglethorn Fishing Extravaganza from the calendar (secret values skipped)

local function Minute(t)
    if not t then return nil end
    local y, mo = t.year, t.month
    local days = (y - 2000) * 365 + math.floor((y - 1997) / 4)
    local cum = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 }
    days = days + cum[mo] + (t.monthDay or t.day or 1) - 1
    if mo > 2 and y % 4 == 0 then days = days + 1 end
    return (days * 24 + (t.hour or 0)) * 60 + (t.minute or 0)
end

local function IsExtravaganza(e, E)
    if type(e) ~= "table" or ns.AnySecret(e.calendarType, e.eventID, e.title) then return false end
    if e.calendarType ~= "HOLIDAY" then return false end
    if E.holiday and e.eventID == E.holiday then return true end
    return (e.title or ""):lower():find("extravaganza", 1, true) ~= nil
end

local askedAt, cached, cachedAt = nil, nil, nil
local function CalendarScan(E)
    if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent and C_Calendar.GetMonthInfo
        and C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) then return nil end
    local t = GetTime and GetTime() or 0
    -- the game loads the calendar only when asked: once, and again at most every 5 min while the event is not
    -- found
    if C_Calendar.OpenCalendar and (not askedAt or t - askedAt > 300) then askedAt = t; C_Calendar.OpenCalendar() end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    if not now then return nil end
    -- offsets count from the month the calendar is set to. Never SetAbsMonth: it changes that shared state
    -- for every addon and fires CALENDAR_UPDATE_EVENT_LIST synchronously (other addons' handlers, and ours,
    -- ran inside it: C stack overflow with HappyCamper + Attune). Measure the shown month instead.
    local shown = C_Calendar.GetMonthInfo(0)
    if not shown then return nil end
    local base = (now.year - shown.year) * 12 + (now.month - shown.month)
    for m = 0, 1 do
        local info = C_Calendar.GetMonthInfo(base + m)
        local from = m == 0 and math.max(1, now.monthDay - 1) or 1
        for day = from, (info and info.numDays or 31) do
            for i = 1, (C_Calendar.GetNumDayEvents(base + m, day) or 0) do
                local e = C_Calendar.GetDayEvent(base + m, day, i)
                if IsExtravaganza(e, E) then
                    local s, f = Minute(e.startTime), Minute(e.endTime)
                    if s and f and f > Minute(now) then return { s, f, e.startTime } end
                end
            end
        end
    end
end

-- the bar asks every second: a found event is kept until it is over (or the calendar changes), a miss is
-- scanned again after a minute
local function CalendarNext(E)
    local t = GetTime and GetTime() or 0
    if cached and Minute(C_DateAndTime.GetCurrentCalendarTime()) < cached[2] then return cached[1], cached[2], cached[3] end
    if not cached and cachedAt and t - cachedAt < 60 then return nil end
    cached, cachedAt = CalendarScan(E), t
    if cached then return cached[1], cached[2], cached[3] end
end
function ns.CalendarChanged() cached, cachedAt = nil, nil end

function ns.ExtravaganzaState()
    local E = ns.FISH and ns.FISH.EXTRAVAGANZA
    if not E then return nil end
    local ok, s, f, startTime = pcall(CalendarNext, E)
    if not ok or not s then return nil end
    local now = Minute(C_DateAndTime.GetCurrentCalendarTime())
    if now >= s then return "on", f - now end
    return "next", s - now, startTime
end

-- one line for the bar: "Extravaganza: on, 1h 20m left" / "Extravaganza in 2d 3h" (within a week)
function ns.ExtravaganzaText(noWinners) -- (the event view shows the winners in its strip)
    local state, mins = ns.ExtravaganzaState()
    if not state or not mins then return nil end
    local function Left(m)
        m = math.max(1, math.floor(m))
        local d, h, mm = math.floor(m / 1440), math.floor(m % 1440 / 60), m % 60
        if d > 0 then return ("%dd %dh"):format(d, h) end
        if h > 0 then return ("%dh %dm"):format(h, mm) end
        return ("%dm"):format(mm)
    end
    local w = ns.ExtravaganzaWinners()
    local tail = not noWinners and (state == "on" or w > 0) and (" - winners: |cff40e0d0" .. w .. "|r") or ""
    local line
    if state == "on" then
        line = "|cff40e0d0Extravaganza is on|r - " .. Left(mins) .. " left, Stranglethorn" .. tail
    elseif mins <= 7 * 1440 then
        line = "Fishing Extravaganza in " .. Left(mins) .. tail
    else
        return nil
    end
    -- water walking matters at the water: from an hour before the start (an aura scan, every second)
    local route, water = ns.RouteText(), (state == "on" or mins <= 60) and ns.WaterText() or nil
    return line .. (route and ("\n" .. route) or "") .. (water and ("\n" .. water) or "")
end

-- Water walking (Elixir of Water Walking 8827 / its buff 11319, or any "Water Walking" buff such as Surfer Shoes or a
-- shaman's): time left and the elixirs in your bags. Aura data secret in combat -> the line keeps quiet then.
local WW_ITEM, WW_SPELL, WW_NAME = 8827, 11319, "Water Walking"
local function WaterAura()
    local U = C_UnitAuras
    if not U then return nil end
    local a = U.GetPlayerAuraBySpellID and U.GetPlayerAuraBySpellID(WW_SPELL)
    if a then return a end
    if not U.GetAuraDataByIndex then return nil end
    for i = 1, 40 do
        a = U.GetAuraDataByIndex("player", i, "HELPFUL")
        if not a then return nil end
        if not ns.AnySecret(a.name) and a.name == WW_NAME then return a end
    end
end

-- elixirs in your bags, and the buff: seconds left, true (on, time unknown) or nil (off)
function ns.WaterState()
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = count and count(WW_ITEM) or 0
    if ns.AnySecret(n) then n = 0 end
    local ok, a = pcall(WaterAura)
    a = ok and a or nil
    if not a then return n, nil end
    local exp = a.expirationTime
    if ns.AnySecret(exp) or not exp or exp == 0 then return n, true end
    return n, math.max(0, exp - (GetTime and GetTime() or 0))
end
ns.WW_ITEM = WW_ITEM

function ns.WaterText()
    local n, left = ns.WaterState()
    local bags = n > 0 and (" (%d elixir%s)"):format(n, n == 1 and "" or "s") or ""
    if left == true then return "|cff40e0d0Water walking on|r" .. bags end
    if left then
        local col = left < 60 and "ffa040" or "40e0d0"
        return ("|cff%sWater walking %d:%02d|r%s"):format(col, math.floor(left / 60), math.floor(left % 60), bags)
    end
    if n > 0 then return "|cffff6060Water walking off|r" .. bags end
    return "Water walking off - no elixir"
end

-- winner calls: Riggle Bassbait's chat lines with "winner" / "Master Angler", counted per day (MirogaAnglerDB.extraWin).
-- Every event line (Riggle, or any line naming Tastyfish / Extravaganza / Master Angler) is kept word for word in
-- .calls, so next week's patterns can be checked against what Forever really says.
local function WinStore()
    local day = date("%Y-%m-%d")
    local s = ns.db and ns.db.extraWin
    if not s or s.day ~= day then
        s = { day = day, n = 0, calls = {} }
        if ns.db then ns.db.extraWin = s end
    end
    return s
end

function ns.ExtravaganzaWinners()
    local s = ns.db and ns.db.extraWin
    return (s and s.day == date("%Y-%m-%d") and s.n) or 0
end

function ns.ExtravaganzaCall(event, text, sender)
    if type(text) ~= "string" or ns.AnySecret(text, sender) then return end
    local low = text:lower()
    local riggle = type(sender) == "string" and sender:find("Riggle", 1, true) ~= nil
    if not (riggle or low:find("tastyfish", 1, true) or low:find("extravaganza", 1, true)
        or low:find("master angler", 1, true)) then return end
    local s = WinStore()
    local t = GetTime and GetTime() or 0
    if #s.calls < 50 then s.calls[#s.calls + 1] = date("%H:%M:%S") .. " " .. event .. " " .. tostring(sender) .. ": " .. text end
    if not riggle or not (low:find("winner", 1, true) or low:find("master angler", 1, true)) then return end
    -- "We have a winner! Fishy is one of our Master Anglers this week!" (29.11.): each name once, however often it
    -- is heard (yell + emote); a call without a name falls back to "same text within 3 s"
    local who = text:match("[Ww]inner!%s*([^%s!,.]+)")
    s.names = s.names or {}
    if who then
        if s.names[who] then return end
        s.names[who] = #s.names + 1
        s.names[#s.names + 1] = who
    elseif s.lastText == text and t - (s.lastAt or 0) < 3 then
        return
    end
    s.lastText, s.lastAt, s.n = text, t, s.n + 1
end


-- Tastyfish route: only while the Extravaganza is on and you are in Stranglethorn, Blizzard's waypoint arrow leads
-- along FishData's route (north to south, then back); it moves to the next school once you are within 25 yd.
-- It starts at the school nearest to you and clears its waypoint when the event ends or you leave the zone.
local rt = {}

local function Here(E)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    if ns.AnySecret(map) or map ~= E.map then return nil end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos.x, pos.y
    if ns.AnySecret(x, y) or not x or not y then return nil end
    return x * 100, y * 100
end

local function Yards(E, x, y, p)
    return math.sqrt(((x - p[1]) * E.size[1] / 100) ^ 2 + ((y - p[2]) * E.size[2] / 100) ^ 2)
end

-- the event as it matters at the water: on, and you in Stranglethorn Vale (the map the route uses)
function ns.ExtravaganzaHere()
    local E = ns.FISH and ns.FISH.EXTRAVAGANZA
    if not E then return false end
    local state, mins = ns.ExtravaganzaState()
    if state ~= "on" then return false end
    return Here(E) ~= nil, mins
end

local function Point(E, p)
    if not (UiMapPoint and C_Map.SetUserWaypoint) then return end
    rt.pin = { E.map, p[1] / 100, p[2] / 100 }
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(rt.pin[1], rt.pin[2], rt.pin[3]))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
end

-- the route runs by itself while the event is on and you are in Stranglethorn; a click on the Extravaganza line
-- (ns.RouteToggle) starts it early at the first school, from anywhere, or stops it until the event is over
local function Clear()
    if rt.idx and rt.pin then root.ClearPin(rt.pin[1], rt.pin[2], rt.pin[3]) end
    rt.idx, rt.dist, rt.pin = nil, nil, nil
end

ns.ROUTE_NAMES = { north = "North coast (quiet)", west = "West coast (most schools)" }
-- /mu > Fishing: which Tastyfish route the arrow follows ("north" or "west"); a running route starts over
function ns.SetRoute(key)
    local E = ns.FISH and ns.FISH.EXTRAVAGANZA
    if not (E and E.routes) then return end
    local R = E.routes[key] or E.routes.north
    if E.route == R then return end
    E.route = R
    Clear()
    if ns.RouteTick then ns.RouteTick() end
end

function ns.RouteToggle()
    local E = ns.FISH and ns.FISH.EXTRAVAGANZA
    if not (E and E.route) then return end
    if rt.idx then
        rt.manual, rt.off = false, true
        Clear()
    else
        rt.manual, rt.off = true, false
        rt.idx, rt.dir = 1, 1
        Point(E, E.route[1])
    end
    ns.RouteTick()
    if ns.EventSchedule then ns.EventSchedule() end
end

function ns.RouteTick()
    local E = ns.FISH and ns.FISH.EXTRAVAGANZA
    local R = E and E.route
    if not R then return end
    local state = ns.ExtravaganzaState()
    if rt.wasOn and state ~= "on" then rt.manual, rt.off = false, false end -- event over: next week starts fresh
    rt.wasOn = state == "on"
    -- no map lookup outside the event: most of the week this is all the tick does
    if rt.off or not (rt.manual or state == "on") then
        Clear()
        return
    end
    local x, y = Here(E)
    if not (rt.manual or x) then
        Clear()
        return
    end
    if not rt.idx then
        local best, bd = 1, math.huge
        for i, p in ipairs(R) do
            local d = Yards(E, x, y, p)
            if d < bd then best, bd = i, d end
        end
        rt.idx, rt.dir = best, 1
        Point(E, R[best])
    end
    if not x then rt.dist = nil; return end
    rt.dist = Yards(E, x, y, R[rt.idx])
    if rt.dist < 25 then
        if not R[rt.idx + rt.dir] then rt.dir = -rt.dir end
        rt.idx = rt.idx + rt.dir
        Point(E, R[rt.idx])
        rt.dist = Yards(E, x, y, R[rt.idx])
    end
end

function ns.RouteText()
    local R = ns.FISH and ns.FISH.EXTRAVAGANZA and ns.FISH.EXTRAVAGANZA.route
    if not R then return nil end
    if not rt.idx then return "|cff40e0d0[ Click: route arrow on ]|r" end
    local p = R[rt.idx]
    if not rt.dist then return ("Route: school %d/%d at %.1f, %.1f Stranglethorn - click: off"):format(rt.idx, #R, p[1], p[2]) end
    return ("Route: school %d/%d, %d yd - click: off"):format(rt.idx, #R, math.floor(rt.dist))
end

-- Timers only around the event: the route ticks every second while it is on (or you started it by hand);
-- otherwise one timer wakes up at the next moment that matters (10 min before, start, end; at most an hour
-- away) and also gives Fishing.lua's event alert its turn (ns.OnEventWake).
local routeTicker, wakeTimer
local function RouteRunning(on)
    if on and not routeTicker and C_Timer.NewTicker then
        routeTicker = C_Timer.NewTicker(1, function() pcall(ns.RouteTick) end)
    elseif not on and routeTicker then
        routeTicker:Cancel()
        routeTicker = nil
        pcall(ns.RouteTick) -- (clears the waypoint)
    end
end

function ns.EventSchedule()
    if wakeTimer then wakeTimer:Cancel(); wakeTimer = nil end
    local ok, state, mins = pcall(ns.ExtravaganzaState)
    if not ok then state, mins = nil, nil end
    RouteRunning(rt.manual or state == "on")
    if ns.ListenCalls then ns.ListenCalls(state == "on" or (state == "next" and mins ~= nil and mins <= 10)) end
    if ns.OnEventWake then pcall(ns.OnEventWake) end
    local wait = 3600
    if state == "on" and mins then wait = mins * 60 + 5
    elseif state == "next" and mins then wait = (mins > 10 and (mins - 10) or mins) * 60 + 5 end
    if not (C_Timer and C_Timer.NewTimer) then return end
    wakeTimer = C_Timer.NewTimer(math.max(5, math.min(3600, wait)), ns.EventSchedule)
end

ns.Listen("CHAR_READY", function() ns.EventSchedule() end)
-- another addon or the calendar window changed the list: rescan once, a moment later, never inside the event
-- (it is synchronous and can fire from inside someone else's calendar call)
local recheck = false
ns.On("CALENDAR_UPDATE_EVENT_LIST", function()
    if cached or recheck then return end -- a found event stays valid until it ends
    recheck = true
    C_Timer.After(2, function()
        recheck = false
        ns.CalendarChanged()
        ns.EventSchedule()
    end)
end)

-- the announcers' lines matter only around the event: listened to from 10 min before until it ends
-- (ns.EventSchedule switches them), not every chat line of the week
local CALLS = { "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_EMOTE",
    "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_SYSTEM" }
local callFrame = CreateFrame("Frame")
callFrame:SetScript("OnEvent", function(_, e, text, sender)
    local ok, err = pcall(ns.ExtravaganzaCall, e, text, sender)
    if not ok then geterrorhandler()(err) end
end)
function ns.ListenCalls(on)
    for _, e in ipairs(CALLS) do
        if on then pcall(callFrame.RegisterEvent, callFrame, e) else callFrame:UnregisterEvent(e) end
    end
    ns.callsOn = on and true or false
end

-- ---------------------------------------------------------------------------
-- load: settings, saved data

local function Init()
    ns.settings = root.DB("MirogaUtilitiesDB", "angler")
    ns.settings.theme, ns.settings.fishBarHidden, ns.settings.fishWindowScale = nil, nil, nil -- (gone since 1.70.1)
    root.DB("MirogaUtilitiesDB", "angler", ns.DEFAULTS)
    ns.db = root.DB("MirogaAnglerDB")
    ns.db.chars = ns.db.chars or {}
    Remember()
    ns.SetRoute(ns.settings.fishRoute)
    ns.Fire("DB_READY")
end

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" and ... == ADDON and not ns.ready then
        if root.Off("Angler", self) then return end
        ns.ready = true
        Init()
    elseif event == "PLAYER_LOGIN" then
        if not ns.ready then return end
        Remember()
        ns.Fire("CHAR_READY")
    end
    if not ns.ready then return end
    for _, fn in ipairs(handlers[event] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then geterrorhandler()(err) end
    end
end)
ns.On("ADDON_LOADED", function() end)
ns.On("PLAYER_LOGIN", function() end)

