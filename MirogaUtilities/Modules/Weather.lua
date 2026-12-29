-- Weather switch: one click (or key) drops the weather to a low level, the
-- next click puts your old values back. Forever still has the old weather
-- CVars (weatherDensity 0-3, plus RAIDweatherDensity for the raid graphics
-- preset). Forever's new storms (Weather.db2 566-635) are "particulates" with a
-- screen veil (OverrideOpacity 0.65-0.9) that weatherDensity does not reach:
-- "Clear view" also turns off particulatesEnabled and the volumetric fog
-- (volumeFog, volumeFogLevel), each with its RAID twin (names from Wow.exe).
--
-- Automatic: low in listed zones, in battlegrounds and while the real weather
-- (C_Weather.GetCurrentWeather on WEATHER_CHANGED, not secret) is at least as
-- strong as the threshold for its type; back after 5 calm minutes in a row
-- (clearly weaker than the threshold), so gusts, houses and mines don't flip it.
-- Every storm seen is logged per zone, so the heavy zones can be added.
-- Switching it off by hand inside such a place holds until you leave it.
--
-- The game writes CVars to Config.wtf itself, so "low" survives a relog.
-- The values from before are kept in MirogaWeatherDB to restore them later.
local _, root = ...
local wx = {}
root.Weather = wx

local CVARS = { "weatherDensity", "RAIDweatherDensity" }
-- Clear view: value while low (absent on a client = skipped)
local CLEAR = {
    particulatesEnabled = 0, RAIDparticulatesEnabled = 0,
    volumeFog = 0, RAIDvolumeFog = 0, volumeFogLevel = 0, RAIDvolumeFogLevel = 0,
}
wx.CLEAR = CLEAR
-- Enum.WeatherType: 0 clear, 1 rain, 2 snow, 3 sandstorm, 4 miscellaneous
wx.TYPES = { [1] = "Rain", [2] = "Snow", [3] = "Sandstorm", [4] = "Other weather" }
wx.DEFAULTS = {
    low = false, byAuto = false, level = 0, saved = {},
    autoZones = true, autoBG = true, autoWeather = true, clearView = true,
    thresholds = { [1] = 0.75, [2] = 0.5, [3] = 0.5, [4] = 0.5 },
    log = {}, -- zone -> { [type] = strongest intensity seen }
    zones = "Dun Morogh, Winterspring, Tanaris, Silithus, Elwynn Forest",
}

BINDING_NAME_MIROGA_WEATHER = "Weather: low / back"

local function Get(name)
    local ok, value = pcall(C_CVar.GetCVar, name)
    return ok and value or nil
end

local function Set(name, value)
    local ok, result = pcall(C_CVar.SetCVar, name, tostring(value))
    return ok and result ~= false
end

local function Changed()
    if wx.OnChange then wx.OnChange() end
end

function wx.IsLow()
    return wx.db and wx.db.low or false
end

-- current value of the main CVar, for the hub
function wx.Current()
    return tonumber(Get(CVARS[1]))
end

-- the switch itself; reason is shown in chat ("Tanaris", "battleground")
local function Apply(low, reason)
    local db = wx.db
    if not db or low == db.low then return true end
    local failed
    local function Switch(name, lowValue)
        if low then
            local value = Get(name)
            if value then
                -- kept from a switch that failed halfway: that is your real value
                if db.saved[name] == nil then db.saved[name] = value end
                if not Set(name, lowValue) then failed = name end
            end
        else
            local value = db.saved[name]
            if value then
                if Set(name, value) then db.saved[name] = nil else failed = name end
            end
        end
    end
    for _, name in ipairs(CVARS) do Switch(name, db.level) end
    -- back: every CVar that was saved (also Clear view ones, if it was switched off meanwhile)
    for name, value in pairs(CLEAR) do
        if (low and db.clearView) or (not low and db.saved[name]) then Switch(name, value) end
    end
    if failed then
        root.Say("The game refused to change " .. failed .. ". Try again out of combat.")
        Changed()
        return false
    end
    db.low = low
    local back = (low and db.saved[CVARS[1]]) or Get(CVARS[1]) or "?"
    local why = reason and (" (" .. reason .. ")") or ""
    if low then
        root.Say(("Weather |cff%slow|r%s. Back to %s with your weather key or /mu."):format(root.ACCENT_HEX, why, back))
    else
        root.Say("Weather back to " .. back .. why .. ".")
    end
    Changed()
    return true
end

-- ---------------------------------------------------------------------------
-- automatic: listed zones and battlegrounds

local HOLD = 300 -- seconds without a reason before the weather comes back
local suppressed -- place where low was switched off by hand
local release -- running timer for the way back

function wx.ZoneList()
    local list = {}
    for name in ((wx.db and wx.db.zones) or ""):gmatch("[^,]+") do
        name = strtrim(name)
        if name ~= "" then list[#list + 1] = name end
    end
    return list
end

function wx.CurrentZone()
    return GetRealZoneText() or ""
end

-- the real weather: type (0-4), intensity (0-1); 0, 0 when the game won't say
function wx.CurrentWeather()
    local ok, info = pcall(C_Weather and C_Weather.GetCurrentWeather)
    if not ok or type(info) ~= "table" then return 0, 0 end
    local t, i = info.type, info.intensity
    if issecretvalue and (issecretvalue(t) or issecretvalue(i)) then return 0, 0 end
    return tonumber(t) or 0, tonumber(i) or 0
end

-- "Sandstorm 0.80" when the weather now is at least its type's threshold (times factor)
local function HeavyWeather(factor)
    local t, i = wx.CurrentWeather()
    local name = wx.TYPES[t]
    local limit = wx.db.thresholds[t]
    if name and limit and i > 0 and i >= limit * (factor or 1) - 0.001 then return ("%s %.2f"):format(name, i) end
end

-- strongest weather per zone, for the hub's list of storm zones
local function Log()
    local t, i = wx.CurrentWeather()
    local zone = wx.CurrentZone()
    if not wx.TYPES[t] or i <= 0 or zone == "" then return end
    local entry = wx.db.log[zone] or {}
    wx.db.log[zone] = entry
    if i > (entry[t] or 0) then entry[t] = i end
end
wx.Log = Log

-- zones from the log whose storms reached the threshold and are not on the list yet
function wx.HeavyZones()
    local listed, out = {}, {}
    for _, name in ipairs(wx.ZoneList()) do listed[strlower(name)] = true end
    for zone, types in pairs(wx.db and wx.db.log or {}) do
        for t, i in pairs(types) do
            local limit = wx.db.thresholds[t]
            if limit and i >= limit - 0.001 and not listed[strlower(zone)] then
                out[#out + 1] = zone
                break
            end
        end
    end
    table.sort(out)
    return out
end

function wx.AddHeavyZones()
    local add = wx.HeavyZones()
    if #add == 0 then return 0 end
    local list = wx.ZoneList()
    for _, zone in ipairs(add) do list[#list + 1] = zone end
    wx.SetZones(table.concat(list, ", "))
    root.Say("Added: " .. table.concat(add, ", ") .. ".")
    Changed()
    return #add
end

-- the place that wants low weather right now, or nil
local function AutoPlace(factor)
    local db = wx.db
    if db.autoBG then
        local _, instanceType = IsInInstance()
        if instanceType == "pvp" then return "battleground" end
    end
    if db.autoZones then
        local zone = strlower(wx.CurrentZone())
        if zone ~= "" then
            for _, name in ipairs(wx.ZoneList()) do
                if strlower(name) == zone then return wx.CurrentZone() end
            end
        end
    end
    if db.autoWeather then return HeavyWeather(factor) end
end

-- where a switch-off by hand holds: a storm's strength label changes, so per zone
local function Where(place)
    return place and (place:match("^%a+ %d") and wx.CurrentZone() or place)
end

-- now: a setting was changed, the way back does not wait
function wx.Evaluate(now)
    local db = wx.db
    if not db then return end
    Log()
    local auto = db.low and db.byAuto
    -- once low, half the threshold is enough to stay low
    local place = AutoPlace(auto and not now and 0.5 or 1)
    local where = Where(place)
    -- a lull in the same zone does not end the switch-off by hand
    if where ~= suppressed and (where or suppressed ~= wx.CurrentZone()) then suppressed = nil end
    if release and (place or now or not auto) then release:Cancel(); release = nil end
    if place then
        if not db.low and not suppressed then
            if Apply(true, place) then db.byAuto = true end
        end
    elseif auto then
        if now then
            if Apply(false, "auto") then db.byAuto = false end
        elseif not release then
            release = C_Timer.NewTimer(HOLD, function()
                release = nil
                if db.low and db.byAuto and not AutoPlace(0.5) and Apply(false, "auto") then db.byAuto = false end
            end)
        end
    end
end

-- ---------------------------------------------------------------------------
-- manual

function wx.SetLow(low)
    local db = wx.db
    if not db or low == db.low then return end
    local wasAuto = db.byAuto
    if Apply(low) then
        db.byAuto = false
        -- off by hand inside an auto place: leave it off until you go
        if not low then
            suppressed = Where(AutoPlace()) or (wasAuto and wx.CurrentZone()) or nil
        end
    end
end

function wx.Toggle()
    wx.SetLow(not wx.IsLow())
end
MirogaUtilities_ToggleWeather = wx.Toggle

-- the low level can be changed while low is on: it applies at once
function wx.SetLevel(level)
    local db = wx.db
    if not db then return end
    db.level = level
    if db.low then
        for _, name in ipairs(CVARS) do Set(name, level) end
    end
end

-- Clear view on/off; while low it applies at once (back values kept for the way back)
function wx.SetClearView(on)
    local db = wx.db
    if not db then return end
    db.clearView = on
    if not db.low then return end
    for name, value in pairs(CLEAR) do
        if on and db.saved[name] == nil then
            local old = Get(name)
            if old then db.saved[name] = old; Set(name, value) end
        elseif not on and db.saved[name] then
            if Set(name, db.saved[name]) then db.saved[name] = nil end
        end
    end
end

function wx.SetThreshold(t, v)
    if not wx.db then return end
    wx.db.thresholds[t] = v
    wx.Evaluate(true)
end

function wx.SetAuto(key, value)
    if not wx.db then return end
    wx.db[key] = value
    suppressed = nil
    wx.Evaluate(true)
end

function wx.SetZones(text)
    if not wx.db then return end
    wx.db.zones = text
    wx.Evaluate(true)
end

-- adds the zone you stand in to the list
function wx.AddCurrentZone()
    local zone = wx.CurrentZone()
    if zone == "" then return end
    for _, name in ipairs(wx.ZoneList()) do
        if strlower(name) == strlower(zone) then
            root.Say(zone .. " is already on the list.")
            return
        end
    end
    local list = wx.ZoneList()
    list[#list + 1] = zone
    wx.SetZones(table.concat(list, ", "))
    root.Say(zone .. " added.")
    Changed()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("Weather", self) then return end
        local db = root.DB("MirogaWeatherDB", nil, wx.DEFAULTS)
        for t, v in pairs(wx.DEFAULTS.thresholds) do
            if type(db.thresholds[t]) ~= "number" then db.thresholds[t] = v end
        end
        wx.db = db
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        pcall(self.RegisterEvent, self, "WEATHER_CHANGED")
        return
    end
    wx.Evaluate()
end)
