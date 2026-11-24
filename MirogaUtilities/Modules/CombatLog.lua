-- Combat log: a cleaner Blizzard combat log, written into every filter
-- ("My actions", "What happened to me?" and your own) after each login.
-- Only Blizzard_CombatLog's own options (Formatting menu + colors) are used:
-- Blizzard_CombatLog_Filters.filters[i].settings / .colors, then
-- C_CombatLog.ApplyFilterSettings + RefilterEntries. The timestamp format sits
-- in the secure processor and cannot be changed.
local _, root = ...
local cl = {}
root.CombatLog = cl

cl.DEFAULTS = { timestamp = true, units = true, schools = true, braces = true, whiteSwings = true, events = true,
    misses = true, breaks = true, crafts = true, gathers = true, limit = 1000, retention = 900 }

-- events the log shows (both tabs read only filters[1].eventList, see
-- Blizzard_CombatLogProcessor ApplyFilterSettings)
local SHOW = {
    misses = { "SWING_MISSED", "RANGE_MISSED", "SPELL_MISSED", "SPELL_PERIODIC_MISSED" },
    breaks = { "SPELL_INTERRUPT", "SPELL_DISPEL", "SPELL_STOLEN", "SPELL_DISPEL_FAILED" },
}

local function WriteEvents(filter, db)
    local list = type(filter.filters) == "table" and type(filter.filters[1]) == "table" and filter.filters[1].eventList
    if type(list) ~= "table" then return end
    for key, names in pairs(SHOW) do
        local on = db and db[key] or false
        for _, name in ipairs(names) do list[name] = on end
    end
end

local function C(r, g, b) return { a = 1, r = r, g = g, b = b } end

local function BuildSettings(db)
    return {
        fullText = false,
        timestamp = db.timestamp,
        unitColoring = db.units, sourceColoring = true, destColoring = true, unitIcons = true,
        lineColoring = false, lineHighlighting = true, lineColorPriority = 1,
        abilityColoring = db.schools, abilitySchoolColoring = db.schools, abilityActorColoring = false, abilityHighlighting = true,
        actionColoring = false, actionSchoolColoring = false, actionActorColoring = false, actionHighlighting = false,
        missColoring = db.events,
        amountColoring = db.schools, amountSchoolColoring = db.schools, amountActorColoring = false, amountHighlighting = true,
        noMeleeSwingColoring = db.whiteSwings,
        schoolNameColoring = db.schools, schoolNameActorColoring = false, schoolNameHighlighting = true,
        braces = db.braces, unitBraces = true, sourceBraces = true, destBraces = true, spellBraces = false, itemBraces = true,
        showHistory = true,
    }
end

local function BuildColors(old)
    -- mine, pet and friendly share one color: Blizzard picks the first matching
    -- mask in random order and your own name matches all three
    local friendly = C(0.40, 0.78, 1.00)
    local D = Enum.Damageclass
    local miss, heal, dead = C(0.62, 0.62, 0.62), C(0.35, 1.00, 0.45), C(1.00, 0.25, 0.25)
    return {
        unitColoring = {
            [COMBATLOG_FILTER_MINE] = friendly,
            [COMBATLOG_FILTER_MY_PET] = friendly,
            [COMBATLOG_FILTER_FRIENDLY_UNITS] = friendly,
            [COMBATLOG_FILTER_HOSTILE_UNITS] = C(1.00, 0.32, 0.32),
            [COMBATLOG_FILTER_HOSTILE_PLAYERS] = C(1.00, 0.50, 0.15),
            [COMBATLOG_FILTER_NEUTRAL_UNITS] = C(1.00, 0.85, 0.25),
            [COMBATLOG_FILTER_UNKNOWN_UNITS] = C(0.75, 0.75, 0.75),
        },
        schoolColoring = {
            [D.MaskNone] = C(1.00, 1.00, 1.00),
            [D.MaskPhysical] = C(1.00, 0.90, 0.35),
            [D.MaskHoly] = C(1.00, 0.90, 0.55),
            [D.MaskFire] = C(1.00, 0.50, 0.10),
            [D.MaskNature] = C(0.35, 1.00, 0.35),
            [D.MaskFrost] = C(0.50, 0.90, 1.00),
            [D.MaskShadow] = C(0.70, 0.55, 1.00),
            [D.MaskArcane] = C(1.00, 0.55, 1.00),
        },
        defaults = { spell = C(1, 1, 1), damage = C(1, 1, 0) },
        eventColoring = {
            SWING_MISSED = miss, RANGE_MISSED = miss, SPELL_MISSED = miss, SPELL_PERIODIC_MISSED = miss,
            DAMAGE_SHIELD_MISSED = miss, SPELL_DISPEL_FAILED = miss,
            SPELL_HEAL = heal, SPELL_PERIODIC_HEAL = heal,
            SPELL_INTERRUPT = C(1.00, 0.55, 0.10),
            SPELL_DISPEL = C(0.75, 0.55, 1.00), SPELL_STOLEN = C(0.75, 0.55, 1.00),
            UNIT_DIED = dead, UNIT_DESTROYED = dead, PARTY_KILL = dead, SPELL_INSTAKILL = dead,
        },
        highlightedEvents = (old and old.highlightedEvents) or { PARTY_KILL = true },
    }
end

local function Loaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded("Blizzard_CombatLog") end
    return IsAddOnLoaded and IsAddOnLoaded("Blizzard_CombatLog")
end

-- Forever locks C_CombatLog.ApplyFilterSettings for addons (ClearEventFilters
-- is protected), and values an addon writes into Blizzard's tables would taint
-- its secure combat log processor. So nothing is touched while you play: the
-- values go into Blizzard_CombatLog_Filters only at PLAYER_LOGOUT (logout,
-- quit, /reload). The game saves them into Blizzard_CombatLog's own saved
-- variables, and at the next login Blizzard loads them as its own clean data.
local function Write(fn)
    local all = _G.Blizzard_CombatLog_Filters
    if not (Loaded() and all and type(all.filters) == "table") then return false end
    for _, filter in ipairs(all.filters) do
        if type(filter) == "table" then
            filter.settings = type(filter.settings) == "table" and filter.settings or {}
            fn(filter)
        end
    end
    return true
end

local function WritePreset()
    local db = cl.db
    local settings = BuildSettings(db)
    return Write(function(filter)
        for k, v in pairs(settings) do filter.settings[k] = v end
        local colors = BuildColors(filter.colors)
        if not db.events then colors.eventColoring = {} end
        filter.colors = colors
        WriteEvents(filter, db)
    end)
end

local function WriteBlizzard()
    return Write(function(filter)
        for k, v in pairs(COMBATLOG_DEFAULT_SETTINGS) do filter.settings[k] = v end
        filter.settings.actionSchoolColoring = nil
        filter.colors = CopyTable(COMBATLOG_DEFAULT_COLORS)
        WriteEvents(filter, nil)
    end)
end

-- does the combat log already show what the options say? (read only)
function cl.IsCurrent()
    local all = _G.Blizzard_CombatLog_Filters
    if not (cl.db and Loaded() and all and type(all.filters) == "table") then return false end
    local want = BuildSettings(cl.db)
    for _, filter in ipairs(all.filters) do
        local s = type(filter) == "table" and filter.settings
        if type(s) ~= "table" then return false end
        for k, v in pairs(want) do
            if s[k] ~= v then return false end
        end
        local list = type(filter.filters) == "table" and type(filter.filters[1]) == "table" and filter.filters[1].eventList
        if type(list) == "table" then
            for key, names in pairs(SHOW) do
                for _, name in ipairs(names) do
                    if (list[name] == true) ~= (cl.db[key] == true) then return false end
                end
            end
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- lines kept: allowed for addons (no restrictions in the API documentation),
-- works right away. Blizzard's own values are kept to give them back.

function cl.ApplyLimits()
    local db = cl.db
    if not (db and C_CombatLog) then return end
    if C_CombatLog.GetMessageLimit and db.origLimit == nil then db.origLimit = C_CombatLog.GetMessageLimit() end
    if C_CombatLog.GetEntryRetentionTime and db.origRetention == nil then db.origRetention = C_CombatLog.GetEntryRetentionTime() end
    if C_CombatLog.SetMessageLimit and db.limit then C_CombatLog.SetMessageLimit(db.limit) end
    if C_CombatLog.SetEntryRetentionTime and db.retention then C_CombatLog.SetEntryRetentionTime(db.retention) end
end

local function RestoreLimits()
    local db = cl.db
    if not (db and C_CombatLog) then return end
    if db.origLimit and C_CombatLog.SetMessageLimit then C_CombatLog.SetMessageLimit(db.origLimit) end
    if db.origRetention and C_CombatLog.SetEntryRetentionTime then C_CombatLog.SetEntryRetentionTime(db.origRetention) end
    db.origLimit, db.origRetention = nil, nil
end

-- ---------------------------------------------------------------------------
-- the Combat Log tab also shows the chat groups Tradeskills and Opening
-- ("X creates ...", "X performs Herb Gathering"). Message filter, only for
-- that tab, only other players' lines; secret texts pass untouched.

local issecret = issecretvalue or function() return false end
local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter

local function OthersLine(frame, msg, author, key)
    local db = cl.db
    if not (db and db[key]) or frame ~= _G.ChatFrame2 then return false end
    if type(msg) ~= "string" or issecret(msg) or issecret(author) then return false end
    if msg:find("^You") or msg:find("^Your") then return false end
    local me = UnitName("player")
    if type(author) == "string" and author ~= "" and (author == me or Ambiguate(author, "short") == me) then return false end
    return true
end

local function CraftFilter(frame, _, msg, author) return OthersLine(frame, msg, author, "crafts") end
local function GatherFilter(frame, _, msg, author) return OthersLine(frame, msg, author, "gathers") end

function cl.Set(key, value)
    if not cl.db then return end
    cl.db[key] = value
    if key == "limit" or key == "retention" then cl.ApplyLimits() end
end

-- Blizzard's defaults at the next logout/reload; the module switches itself off
function cl.Restore()
    if not cl.db then return end
    cl.db.restoreNow = true
    RestoreLimits()
    root.SetModule("CombatLog", false)
end

function cl.ReloadNow()
    if InCombatLockdown() then
        root.Say("Combat log: not in combat, try again afterwards.")
        return
    end
    ReloadUI()
end

local restoreOnly = false

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        MirogaUtilitiesDB.combatLog = MirogaUtilitiesDB.combatLog or {}
        local db = MirogaUtilitiesDB.combatLog
        for key, value in pairs(cl.DEFAULTS) do
            if db[key] == nil then db[key] = value end
        end
        cl.db = db
        if root.IsOff("CombatLog") then
            root.Off("CombatLog")
            -- switched off: hand Blizzard its defaults back once at logout
            if db.origLimit then RestoreLimits() end
            if not db.applied then self:UnregisterAllEvents() return end
            restoreOnly = true
            self:RegisterEvent("PLAYER_LOGOUT")
            return
        end
        if AddFilter then
            AddFilter("CHAT_MSG_TRADESKILLS", CraftFilter)
            AddFilter("CHAT_MSG_OPENING", GatherFilter)
        end
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_LOGOUT")
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        cl.ApplyLimits()
    elseif event == "PLAYER_LOGOUT" then
        local db = cl.db
        if restoreOnly or db.restoreNow or root.IsOff("CombatLog") then
            if WriteBlizzard() then db.applied, db.restoreNow = nil, nil end
        elseif WritePreset() then
            db.applied = true
        end
    end
end)
