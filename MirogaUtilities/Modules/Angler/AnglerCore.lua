-- Angler: Mastercraft's fishing bar (by Shadowblade, used with permission) inside Miroga Utilities.
-- This file is the small core the fishing files need from Mastercraft: events, saved data, prices,
-- item names. Everything else of Mastercraft (guides, recipes, network, minimap, languages) is left out.
--   settings: MirogaUtilitiesDB.angler (per character, like every Miroga setting)
--   catches, lifetime numbers, sessions: MirogaAnglerDB (account)
local ADDON, root = ...
local ns = {}
root.Angler = ns

ns.MEDIA = "Interface\\AddOns\\MirogaUtilities\\Modules\\Angler\\media\\"
ns.UI = {}

ns.DEFAULTS = {
    theme = "classic",   -- flat, our colors (Widgets.lua)
    fishing = true,
    fishBarAuto = true, fishEasyCast = true, fishSound = true, fishAutoLoot = true, fishInteract = true,
    fishMarker = true, fishFolded = false,
    fishKey = "SPACE", fishJumpKey = "SHIFT-SPACE", fishLureKey = "", fishGearKey = "", fishCatchKey = "",
    fishGearAuto = false, fishGearBack = false, fishAutoLure = false, fishLure = 0,
    fishCombatGear = true, fishAfterFight = true, fishRecap = true, fishBarSkill = true, fishBarZone = true,
    fishBarHidden = false, fishHideUI = "never", fishHideChat = "show", fishKeepMinimap = false,
    fishSoundBG = true, fishVolMaster = 1, fishVolSFX = 1, fishVolMusic = 0, fishVolAmbience = 0,
    fishSndCatch = false, fishSndEscape = false, fishSndRemind = false, fishSndEvent = false,
    fishRemindAfter = 15, fishBarScale = 1, fishWindowScale = 1, fishBarLock = false,
}

-- ---------------------------------------------------------------------------
-- text: English only

function ns.Lang() return "en" end
function ns.L(s) return s end
ns.ChatText = ns.L
function ns.Upper(s) return type(s) == "string" and s:upper() or s end
function ns.SetUpper(fs, text) fs.mcUpper = text; fs:SetText(ns.Upper(text)) end
function ns.LocalizeFontString(fs) return fs end
ns.Tooltip = GameTooltip

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. root.ACCENT_HEX .. "Angler:|r " .. tostring(msg))
end

function ns.AnySecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

function ns.Timed(_, fn) return fn end
function ns.ProfEN(name) return name end
function ns.NearestVendor() return nil, 0 end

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
    -- the game loads the calendar only when asked; ask again now and then until the event shows up
    if C_Calendar.OpenCalendar and (not askedAt or t - askedAt > 60) then askedAt = t; C_Calendar.OpenCalendar() end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    if not now then return nil end
    -- point the calendar at this month (offsets count from the month it is set to, which is
    -- undefined until the calendar window was opened once); left alone while that window is open
    local base = 0
    if C_Calendar.SetAbsMonth and not (CalendarFrame and CalendarFrame:IsShown()) then
        C_Calendar.SetAbsMonth(now.month, now.year)
    else
        local shown = C_Calendar.GetMonthInfo(0)
        if not shown then return nil end
        base = (now.year - shown.year) * 12 + (now.month - shown.month)
    end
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

-- the bar asks every second: scan at most once a minute (every 10 s while nothing is found)
local function CalendarNext(E)
    local t = GetTime and GetTime() or 0
    if cachedAt and t - cachedAt < (cached and 60 or 10) then
        if cached then return cached[1], cached[2], cached[3] end
        return nil
    end
    cached, cachedAt = CalendarScan(E), t
    if cached then return cached[1], cached[2], cached[3] end
end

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
function ns.ExtravaganzaText()
    local state, mins = ns.ExtravaganzaState()
    if not state or not mins then return nil end
    local function Left(m)
        m = math.max(1, math.floor(m))
        local d, h, mm = math.floor(m / 1440), math.floor(m % 1440 / 60), m % 60
        if d > 0 then return ("%dd %dh"):format(d, h) end
        if h > 0 then return ("%dh %dm"):format(h, mm) end
        return ("%dm"):format(mm)
    end
    if state == "on" then return "|cff40e0d0Extravaganza is on|r - " .. Left(mins) .. " left, Stranglethorn" end
    if mins <= 7 * 1440 then return "Fishing Extravaganza in " .. Left(mins) end
end

-- ---------------------------------------------------------------------------
-- load: settings, saved data, a one-time import of Mastercraft's fishing numbers

local function Import()
    local mc = _G.MastercraftDB
    if ns.db.imported or type(mc) ~= "table" then return end
    ns.db.imported = true
    if type(mc.fishing) == "table" and not ns.db.fishing then ns.db.fishing = root.DeepCopy(mc.fishing) end
    if type(mc.chars) == "table" then
        for guid, c in pairs(mc.chars) do
            if type(c) == "table" and not ns.db.chars[guid] then ns.db.chars[guid] = { name = c.name, class = c.class } end
        end
    end
    local ms = mc.settings
    if type(ms) == "table" and not ns.settings.importedFromMastercraft then
        for k in pairs(ns.DEFAULTS) do
            if k:find("^fish") and ms[k] ~= nil then ns.settings[k] = root.DeepCopy(ms[k]) end
        end
        ns.settings.theme, ns.settings.fishBarHidden = "classic", false
        if type(ms.fishBarPos) == "table" then ns.settings.fishBarPos = root.DeepCopy(ms.fishBarPos) end
        ns.settings.importedFromMastercraft = true
    end
    ns.Print("fishing numbers and settings taken over from Mastercraft. Turn Mastercraft off, or both bars show.")
end

local function Init()
    if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
    MirogaUtilitiesDB.angler = MirogaUtilitiesDB.angler or {}
    ns.settings = MirogaUtilitiesDB.angler
    ns.settings.theme = "classic"
    ns.settings.fishBarHidden = false
    for k, v in pairs(ns.DEFAULTS) do
        if ns.settings[k] == nil then ns.settings[k] = v end
    end
    if type(MirogaAnglerDB) ~= "table" then MirogaAnglerDB = {} end
    ns.db = MirogaAnglerDB
    ns.db.chars = ns.db.chars or {}
    Remember()
    Import()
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

function ns.IsOn() return ns.ready == true end
