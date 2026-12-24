-- BG quiet: less noise inside battlegrounds and arenas.
--
-- Errors: other addons (ProcDoc, WIM, HappyCamper, ForeverCCG, Naowh Discovery)
-- break on the secret values Forever hands out in instances and throw hundreds
-- of errors per match. BugSack plays its sound for each one. Inside a
-- battleground BugSack is muted (BugSackDB.mute) and gets its old setting back
-- when you leave. BugGrabber still records everything, /bugsack shows it.
-- The worst of them (ProcDoc, Attune, EasyMarks) are paused while inside, so
-- their code doesn't run there at all (bq.PAUSE).
--
-- Chat: message filters (no hooks on the chat frames), only while inside:
--  * "X creates: Conjured Water" lines from other players
--  * "Changed Channel" / "Left Channel" notices
--  * one- or two-character messages in instance/raid chat ("+", "1", "++")
--  * "11 players have joined the battle." / "X has left the battle." (system,
--    repeated hundreds of times while the match fills up)
-- Secret texts are never looked at or filtered.
local _, root = ...
local bq = {}
root.BGQuiet = bq

bq.DEFAULTS = { pause = true, mute = true, crafts = true, notices = true, short = true, joins = true, arena = true, bigwigs = true }

local issecret = issecretvalue or function() return false end
local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter

local inside = false
bq.hiddenCount = 0

local function Hide()
    bq.hiddenCount = bq.hiddenCount + 1
    return true
end

local function Plain(text)
    return type(text) == "string" and not issecret(text)
end

-- others' crafting lines: the author is not you
local function CraftFilter(_, _, msg, author)
    if not inside or not bq.db.crafts then return false end
    if not Plain(msg) or not Plain(author) then return false end
    local me = UnitName("player")
    if author == me or Ambiguate(author, "short") == me then return false end
    return Hide()
end

local function NoticeFilter(_, _, msg)
    if not inside or not bq.db.notices then return false end
    if not Plain(msg) then return false end
    return Hide()
end

local function ShortFilter(_, _, msg)
    if not inside or not bq.db.short then return false end
    if not Plain(msg) then return false end
    local text = strtrim(msg)
    if text ~= "" and #text <= 2 then return Hide() end
    return false
end

-- Join/leave lines. Blizzard's BattlegroundChatFilters (secure frame) swallows
-- the single "X has joined the raid group" system messages for 60 s after
-- PLAYER_ENTERING_BATTLEGROUND and prints a summary every 5 s with
-- DEFAULT_CHAT_FRAME:AddMessage ("11 players have joined the battle."), which
-- no message filter can catch. Our filter is added at load, so it runs before
-- Blizzard's: the single messages are hidden here, the summary stays empty.
local JOIN_GLOBALS = { "ERR_RAID_MEMBER_ADDED_S", "ERR_BG_PLAYER_JOINED_SS",
    "ERR_RAID_MEMBER_REMOVED_S", "ERR_BG_PLAYER_LEFT_S" }
local JOIN_PATTERNS = { "joined the battle%.?$", "left the battle%.?$", "joined the raid group%.?$",
    "left the raid group%.?$" }
for _, name in ipairs(JOIN_GLOBALS) do
    local s = _G[name]
    if type(s) == "string" then
        s = s:gsub("([%[%]%(%)%.%-%+%*%?%^%$])", "%%%1"):gsub("%%%d?%$?s", ".-")
        JOIN_PATTERNS[#JOIN_PATTERNS + 1] = "^" .. s .. "$"
    end
end


local function JoinFilter(_, _, msg)
    if not inside or not bq.db.joins then return false end
    if not Plain(msg) then return false end
    for _, p in ipairs(JOIN_PATTERNS) do
        if msg:find(p) then return Hide() end
    end
    return false
end

-- BugSack sound off while inside, old value back afterwards
local function Mute(on)
    local sack = type(BugSackDB) == "table" and BugSackDB
    if not sack then return end
    local db = bq.db
    if on then
        if db.savedMute == nil then db.savedMute = sack.mute and true or false end
        sack.mute = true
    elseif db.savedMute ~= nil then
        sack.mute = db.savedMute
        db.savedMute = nil
    end
end

-- Addons that throw thousands of "locked table" errors in a battleground are paused while inside:
-- their code does not run there at all (no errors, no CPU), and everything comes back outside.
-- on() pauses and returns what off() needs to undo it (nil: nothing to pause).
local PROCDOC_FRAMES = { "ProcDocAlertFrame", "ProcDocActionFrame", "ProcDocKillFrame",
    "ProcDocCooldownManagerFrame", "ProcDocReminderFrame", "ProcDocAuraFrame" }
local function Noop() end
local ATTUNE_HANDLERS = { "CHAT_MSG_ADDON", "OnCommReceived", "PLAYER_LEVEL_UP", "QUEST_ACCEPTED",
    "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_DETAIL", "GOSSIP_SHOW", "PLAYER_REGEN_ENABLED",
    "UPDATE_FACTION", "BAG_UPDATE", "SKILL_LINES_CHANGED", "CHAT_MSG_MONEY", "PLAYER_MONEY",
    "PLAYER_GUILD_UPDATE", "CRITERIA_UPDATE", "PLAYER_PVP_KILLS_CHANGED" }
local EMF_WHEELS = { "EasyMarksForeverCursorWheel", "EasyMarksForeverCombatWheel", "EasyMarksForeverWorldWheel" }
bq.PAUSE = {
    -- reads the mouse focus on every click (its own switch, quietly: no "/emf off" chat line) and
    -- every frame while a wheel is open: that read throws, the wheel never closes, an error per frame.
    -- The wheels are secure frames: their scripts are left alone in combat.
    EasyMarksForever = {
        on = function()
            local d = EasyMarksForeverDB
            if type(d) ~= "table" or InCombatLockdown() then return end
            local saved = { enabled = d.enabled, wheels = {} }
            d.enabled = false
            for _, name in ipairs(EMF_WHEELS) do
                local w = _G[name]
                if w then
                    saved.wheels[w] = w:GetScript("OnUpdate")
                    w:SetScript("OnUpdate", nil)
                    w:Hide()
                end
            end
            return saved
        end,
        off = function(saved)
            EasyMarksForeverDB.enabled = saved.enabled
            for w, fn in pairs(saved.wheels) do
                if not w:GetScript("OnUpdate") then w:SetScript("OnUpdate", fn) end
            end
        end,
    },
    -- an Ace addon whose OnEnable can't run twice (Disable/Enable breaks it): AceEvent looks
    -- its handlers up by name on every event, so those are swapped for a no-op while inside.
    -- Entering/leaving world and logout keep running (it tracks the battleground itself, and saves).
    Attune = {
        on = function()
            local a = _G.Attune
            if type(a) ~= "table" then return end
            local saved = {}
            for _, name in ipairs(ATTUNE_HANDLERS) do
                if type(a[name]) == "function" then saved[name] = a[name]; a[name] = Noop end
            end
            return next(saved) and saved
        end,
        off = function(saved)
            -- a handler replaced meanwhile is newer than ours
            for name, fn in pairs(saved) do
                if _G.Attune[name] == Noop then _G.Attune[name] = fn end
            end
        end,
    },
    -- no switch: its named frames lose their scripts (events still arrive, nothing runs)
    ProcDoc = {
        on = function()
            local saved = {}
            for _, name in ipairs(PROCDOC_FRAMES) do
                local f = _G[name]
                if f then
                    saved[f] = { f:GetScript("OnEvent"), f:GetScript("OnUpdate"), f:IsShown() }
                    f:SetScript("OnEvent", nil)
                    f:SetScript("OnUpdate", nil)
                    f:Hide()
                end
            end
            return next(saved) and saved
        end,
        off = function(saved)
            for f, s in pairs(saved) do
                if not f:GetScript("OnEvent") then f:SetScript("OnEvent", s[1]) end
                if not f:GetScript("OnUpdate") then f:SetScript("OnUpdate", s[2]) end
                f:SetShown(s[3])
            end
        end,
    },
}
local paused = {}
local function Pause(on)
    for name, p in pairs(bq.PAUSE) do
        if on and not paused[name] then
            paused[name] = p.on()
        elseif not on and paused[name] then
            p.off(paused[name])
            paused[name] = nil
        end
    end
end
function bq.Paused(name) return paused[name] ~= nil end

function bq.Evaluate()
    local db = bq.db
    if not db then return end
    local _, kind = IsInInstance()
    local now = kind == "pvp" or (db.arena and kind == "arena")
    if now ~= inside then
        inside = now
        if now then bq.hiddenCount = 0 end
    end
    Mute(inside and db.mute)
    Pause(inside and db.pause)
    if bq.OnChange then bq.OnChange() end
end

function bq.IsInside() return inside end

-- BigWigs asks for Capping in every battleground through its "Show zone
-- messages" option (BigWigs/Loader.lua, additionalPrintZones). That option is
-- the only switch for it, so it is turned off while this is on.
function bq.SyncBigWigs()
    local loader = _G.BigWigsLoader
    local profile = loader and loader.db and loader.db.profile
    if bq.db and bq.db.bigwigs and type(profile) == "table" and profile.showZoneMessages ~= false then
        profile.showZoneMessages = false
    end
end

function bq.Set(key, value)
    if not bq.db then return end
    bq.db[key] = value
    if key == "bigwigs" then
        local profile = _G.BigWigsLoader and BigWigsLoader.db and BigWigsLoader.db.profile
        if not value and type(profile) == "table" then profile.showZoneMessages = true end -- BigWigs' default
        bq.SyncBigWigs()
    end
    bq.Evaluate()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("BGQuiet", self) then return end
        local db = root.DB("MirogaUtilitiesDB", "bgQuiet", bq.DEFAULTS)
        db.diag = nil -- 1.63: the join diagnosis is gone
        bq.db = db
        if AddFilter then
            AddFilter("CHAT_MSG_TRADESKILLS", CraftFilter)
            AddFilter("CHAT_MSG_CHANNEL_NOTICE", NoticeFilter)
            AddFilter("CHAT_MSG_SYSTEM", JoinFilter)
            AddFilter("CHAT_MSG_BG_SYSTEM_NEUTRAL", JoinFilter)
            for _, e in ipairs({ "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
                "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do
                AddFilter(e, ShortFilter)
            end
        end
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("PLAYER_LOGOUT")
        self:RegisterEvent("PLAYER_ENTERING_BATTLEGROUND")
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then bq.SyncBigWigs() end
    if event == "PLAYER_ENTERING_BATTLEGROUND" then
        bq.Evaluate()
        return
    end
    if event == "PLAYER_LOGOUT" then
        -- never leave BugSack muted or EasyMarks switched off in the saved files
        Mute(false)
        Pause(false)
        return
    end
    bq.Evaluate()
end)
