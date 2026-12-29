-- Graphics: the hidden graphics values the Options menu cannot reach (or resets),
-- written again after every login. Idea and the facts below from Panorama
-- (Dldvlpr, GPL-3.0, github.com/dldvlpr-addons-wow/Panorama, 1.7.3):
--  * the client may still change CVars after entering the world, so the values
--    are written 4.35 s after login (Panorama, after KelaGraphics);
--  * ResampleSharpness runs backwards: 0 = sharpest, 2 = softest;
--  * the Ground Clutter slider writes groundEffectDensity 48 at most; the
--    engine takes up to 256.
-- A preset or slider change in the Graphics menu can overwrite these values;
-- they come back at the next login or with "Apply now".
-- The values from before are kept in MirogaGraphicsDB.saved for "Restore".
local _, root = ...
local gx = {}
root.Graphics = gx

-- the look: chosen for Ryzen 7 5800X3D + RX 9060 XT, 1080p 144 Hz (cap 141),
-- render scale 100 %, CMAA2. Raid/battleground values (RAID*) stay untouched.
-- Picture from screenshots 17.11.: half the world pixels sat below 30/255;
-- gamma 1.15 lifted them but laid a grey veil over the picture (user, 17.11.).
-- 1.05/60/48 was far too dark at night (mean 8/255 in Hyjal). Now gamma 1.2 lifts
-- shadows and mid tones, contrast 62 keeps black black (no veil), brightness 50.
gx.SETTINGS = {
    { cvar = "groundEffectDensity", label = "Grass density", min = 16, max = 256, step = 8, value = 80,
        desc = "Menu max is 48. 80 = clearly fuller meadows; 256 costs a lot of FPS." },
    { cvar = "groundEffectDist", label = "Grass distance", min = 40, max = 320, step = 10, value = 320,
        desc = "How far out grass is drawn." },
    { cvar = "ResampleAlwaysSharpen", label = "Always sharpen", bool = true, value = 1,
        desc = "Sharpening also at 100 % render scale (CMAA2 softens the picture)." },
    { cvar = "ResampleSharpness", label = "Sharpness", min = 0, max = 2, step = 0.1, value = 0.3,
        desc = "Backwards: 0 = sharpest, 2 = softest. The game default is 0.5." },
    { cvar = "skyCloudLod", label = "Cloud detail", min = 0, max = 3, step = 1, value = 3,
        desc = "Sky clouds, 3 = full." },
    { cvar = "ffxGlow", label = "Full-screen glow", bool = true, value = 1,
        desc = "Soft glow on bright light." },
    { cvar = "reflectionMode", label = "Water reflections", min = 0, max = 3, step = 1, value = 2,
        desc = "What water mirrors: 3 = the full scenery (draws the world twice near water), 2 = big objects. Not in the menu." },
    { cvar = "rippleDetail", label = "Water ripples", min = 0, max = 2, step = 1, value = 2,
        desc = "Ripple detail on water, 2 = full. Not in the menu." },
    { cvar = "entityLodDist", label = "Character detail distance", min = 1, max = 50, step = 1, value = 7,
        desc = "How far players and creatures keep full detail. Game default 5." },
    { cvar = "screenshotQuality", label = "Screenshot quality", min = 1, max = 10, step = 1, value = 10,
        desc = "Free: only affects saved screenshots." },
    { cvar = "Gamma", label = "Gamma", min = 0.3, max = 2.8, step = 0.05, value = 1.2, picture = true,
        desc = "Mid tones and shadows. Game default 1.0." },
    { cvar = "Contrast", label = "Contrast", min = 0, max = 100, step = 1, value = 62, picture = true,
        desc = "Game default 50." },
    { cvar = "Brightness", label = "Brightness", min = 0, max = 100, step = 1, value = 50, picture = true,
        desc = "Game default 50." },
}

gx.DEFAULTS = { on = true, values = {}, saved = {}, city = { on = true, values = {} }, raid = true, citySaved = {} }

-- City mode: in a capital the main thread is the limit (hundreds of players), not the
-- graphics card (Ironforge 19.12.: main thread 96 %; its GPU figure is void, the card's
-- clock was stuck low until 29.12.). These go
-- down there and come back outside. Never raised above your own value; settings that
-- freeze the game when changed (textures, shadow map size, filtering) are left out.
-- City test as Forever Smart Graphics does it: C_Map.IsCityMap on the map or its parent, held 3 s.
gx.CITY = {
    { cvar = "graphicsViewDistance", label = "View distance", min = 0, max = 9, value = 5,
        desc = "The biggest saver in towns: less of the city behind walls is drawn." },
    { cvar = "graphicsEnvironmentDetail", label = "Environment detail", min = 0, max = 9, value = 6,
        desc = "Props and scenery." },
    { cvar = "graphicsShadowQuality", label = "Shadows", min = 0, max = 5, value = 2,
        desc = "Every player casts one; 2 = Good." },
    { cvar = "entityLodDist", label = "Character detail distance", min = 1, max = 50, value = 3,
        desc = "Players further away get the simple model." },
    { cvar = "graphicsSpellDensity", label = "Spell effects", min = 0, max = 2, value = 0,
        desc = "Other players' spells: 0 = essential only." },
    { cvar = "graphicsParticleDensity", label = "Particles", min = 1, max = 5, value = 3,
        desc = "Smoke, sparks, magic." },
}

-- Raids and battlegrounds, same switch: only the two values that measurably relieve the main
-- thread (29.12., 5800X3D: view distance 9 > 6 -0.44 ms, environment detail 9 > 6 -0.24 ms per
-- frame). Shadows and spells stay, so boss mechanics keep their look.
gx.RAID = {
    { cvar = "graphicsViewDistance", value = 6 },
    { cvar = "graphicsEnvironmentDetail", value = 6 },
}
local CITY_HOLD = 3

local SETTLE = 4.35

local function Get(name)
    local ok, value = pcall(C_CVar.GetCVar, name)
    return ok and value or nil
end

local function Set(name, value)
    local ok, result = pcall(C_CVar.SetCVar, name, tostring(value))
    return ok and result ~= false
end

local function Round(v, step)
    return math.floor(v / step + 0.5) * step
end

function gx.Exists(s)
    return Get(s.cvar) ~= nil
end

-- the value this module writes (nil = left alone)
function gx.Wanted(s)
    local db = gx.db
    local v = db and db.values[s.cvar]
    if v == nil then v = s.value end
    return v
end

function gx.Current(s)
    return tonumber(Get(s.cvar))
end

-- a handheld (MSI Claw: only an integrated, low-power GPU) keeps its own light
-- settings; these values are tuned for the desktop's graphics card
function gx.Handheld()
    local ok, list = pcall(function() return C_VideoOptions and C_VideoOptions.GetGxAdapterInfo() end)
    if not ok or type(list) ~= "table" or #list == 0 then return false end
    for _, a in ipairs(list) do
        if not (a.isLowPower or a.name == "Intel(R) Arc(TM) Graphics") then return false end
    end
    return true
end

-- writes every wanted value; keeps the first value seen for Restore
function gx.ApplyAll(quiet)
    local db = gx.db
    if not db or not db.on then return end
    -- town values off first, so your own values are what gets kept for Restore
    local inTown = gx.CityActive and gx.CityActive()
    if inTown then gx.CityOff() end
    local failed
    for _, s in ipairs(gx.SETTINGS) do
        local want = gx.Wanted(s)
        local now = Get(s.cvar)
        if want ~= nil and now ~= nil then
            if db.saved[s.cvar] == nil then db.saved[s.cvar] = now end
            if tonumber(now) ~= tonumber(want) and not Set(s.cvar, want) then failed = s.cvar end
        end
    end
    if inTown then gx.CityCheck(true) end
    if failed then
        root.Say("The game refused " .. failed .. ".")
    elseif not quiet then
        root.Say("Graphics values written.")
    end
    if gx.OnChange then gx.OnChange() end
end

function gx.SetValue(s, v)
    local db = gx.db
    if not db then return end
    if s.step then v = Round(v, s.step) end
    local inTown = gx.CityActive()
    if inTown then gx.CityOff() end -- else leaving town would bring the old value back
    db.values[s.cvar] = v
    if db.on then
        if db.saved[s.cvar] == nil then db.saved[s.cvar] = Get(s.cvar) end
        Set(s.cvar, v)
    end
    if inTown then gx.CityCheck(true) end
end

-- writes saved values back; only the ones the game took are forgotten. Returns a refused name.
local function PutBack(saved)
    local refused
    for name, value in pairs(saved) do
        if Set(name, value) then saved[name] = nil else refused = name end
    end
    return refused
end

-- back to the values from before this module, and stop writing
function gx.Restore()
    local db = gx.db
    if not db then return end
    local town = gx.CityOff()
    local refused = PutBack(db.saved) or town
    db.on = false
    root.Say(refused and ("The game refused to put " .. refused .. " back. Try Restore again out of combat.")
        or "Graphics back to your values from before. Writing stopped.")
    if gx.OnChange then gx.OnChange() end
end

-- ---------------------------------------------------------------------------
-- city mode

function gx.CityWanted(c)
    local v = gx.db and gx.db.city.values[c.cvar]
    if v == nil then v = c.value end
    return v
end

-- the game's own raid settings do this job when they are switched on; a handheld is left alone
function gx.InRaid()
    local _, kind = IsInInstance()
    return (kind == "raid" or kind == "pvp") and Get("RAIDsettingsEnabled") ~= "1" and not gx.Handheld()
end

function gx.InCity()
    if IsInInstance() then return false end
    local id = C_Map.GetBestMapForUnit("player")
    if not id or not C_Map.IsCityMap then return IsResting() end
    if C_Map.IsCityMap(id) then return true end
    local info = C_Map.GetMapInfo(id)
    return info and info.parentMapID and info.parentMapID > 0 and C_Map.IsCityMap(info.parentMapID) or false
end

function gx.CityActive() return gx.db and next(gx.db.citySaved) ~= nil or false end

local place -- which values are in: "city", "raid" or nil
local function Place()
    local db = gx.db
    return db.city.on and gx.InCity() and "city" or db.raid and gx.InRaid() and "raid" or nil
end

local function CityOn(where)
    local db = gx.db
    place = where
    for _, c in ipairs(where == "raid" and gx.RAID or gx.CITY) do
        local now = tonumber(Get(c.cvar))
        local want = where == "raid" and c.value or tonumber(gx.CityWanted(c))
        if now and want and want < now then
            if db.citySaved[c.cvar] == nil then db.citySaved[c.cvar] = Get(c.cvar) end
            Set(c.cvar, want)
        end
    end
end

-- your own values back (also at logout, so the game saves those, not the town ones)
function gx.CityOff()
    local db = gx.db
    if not db then return end
    place = nil
    return PutBack(db.citySaved)
end

local cityToken, cityWaiting
function gx.CityCheck(now)
    local db = gx.db
    if not db then return end
    local want = Place()
    if want == place and (want or not gx.CityActive()) and not now then return end
    local token = {}
    cityToken = token
    C_Timer.After(now and 0 or CITY_HOLD, function()
        if cityToken ~= token then return end
        if InCombatLockdown() then cityWaiting = true; return end
        local where = Place()
        if where ~= place then gx.CityOff() end
        if where then CityOn(where) else gx.CityOff() end
        if gx.OnChange then gx.OnChange() end
    end)
end

function gx.SetCityValue(c, v)
    if not gx.db then return end
    gx.db.city.values[c.cvar] = v
    if gx.CityActive() then gx.CityOff(); gx.CityCheck(true) end
end

-- ---------------------------------------------------------------------------
-- measure: FPS and what the addons cost, over a few seconds (the game's own AddOn profiler)

function gx.Measure(seconds, done)
    local fps, n, t = 0, 0, 0
    local ticker
    ticker = C_Timer.NewTicker(0.5, function()
        fps, n, t = fps + GetFramerate(), n + 1, t + 0.5
        if t < seconds then return end
        ticker:Cancel()
        local r = { fps = fps / n, top = {} }
        local P, M = C_AddOnProfiler, Enum.AddOnProfilerMetric
        if P and P.IsEnabled and P.IsEnabled() and M then
            local app = P.GetApplicationMetric(M.RecentAverageTime)
            local all = P.GetOverallMetric(M.RecentAverageTime)
            r.frameMs, r.addonMs = app, all
            for _, e in ipairs(P.GetTopKAddOnsForMetric(M.RecentAverageTime, 5) or {}) do
                r.top[#r.top + 1] = { name = e.addOnName, ms = e.metricValue }
            end
        end
        done(r)
    end)
end

function gx.SetOn(on)
    local db = gx.db
    if not db then return end
    db.on = on
    if on then gx.ApplyAll() else gx.Restore() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
local CITY_EVENTS = { "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT" }
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("Graphics", self) then return end
        local db = root.DB("MirogaGraphicsDB", nil, gx.DEFAULTS)
        gx.db = db
        gx.CityOff()   -- left over from a crash: your values first
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        for _, e in ipairs(CITY_EVENTS) do self:RegisterEvent(e) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(SETTLE, function()
            if not gx.applied then gx.applied = true; if not gx.Handheld() then gx.ApplyAll(true) end end
            gx.CityCheck()
        end)
    elseif event == "PLAYER_LOGOUT" then
        gx.CityOff()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if cityWaiting then cityWaiting = nil; gx.CityCheck(true) end
    else
        gx.CityCheck()
    end
end)
