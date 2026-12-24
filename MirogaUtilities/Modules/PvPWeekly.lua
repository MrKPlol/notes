-- Field of Honor: the weekly PvP quests at Wizzik Dustfizz (Gadgetzan) and
-- the rank they buy.
--
--  * a panel next to the Honor tab (H): every week's quest (done, in the log
--    with its progress, open, or when it opens), your Rank Points, this
--    week's cap and the rank the open quests alone get you to, plus what is
--    left to the cap in battleground wins / losses and this week's bonus BG.
--  * one chat line after login while quests are open, and a map pin on
--    Wizzik once a Field of Honor quest in the log is complete.
--
-- Rank = the renown track of faction 2800 (PVP_RANK_POINTS_FACTION_ID, local
-- to Blizzard's Camelot PVPRankFrame.lua). progressionInfo.weekNumber is the
-- season week: week N's quest is open from week N on, and missed weeks stay
-- open (Forever Atlas, WoW Forever Classes). Quest IDs past week 1 are not
-- published: they are found by title in the client's quest data; the Rank
-- Points are measured at the turn-in. A week the client knows but the list
-- below does not gets its task from the quest's tooltip (db.tasks).
local _, root = ...
local pv = {}
root.PvPWeekly = pv

pv.FACTION = 2800
pv.FIRST_ID = 96912   -- "Field of Honor: Week 1" (Naowh Discovery data)
pv.SCAN = { 96900, 96990 }
pv.GIVER = { 1446, 51.8, 27.2, "Wizzik Dustfizz" }
pv.BG_WIN, pv.BG_LOSS = 100, 25
-- tasks and rewards of weeks 1-6 from Forever Atlas / WoW Forever Classes / Wowhead
-- (14 Dec 2026; 750 RP of week 5 from "750 from week 4 on"); later weeks only name the place so far
pv.WEEKS = {
    { task = "Win 10 duels", rp = 500 },
    { task = "Complete 3 Warsong Gulch battles", rp = 500 },
    { task = "Kill 25 players in Warsong Gulch", rp = 500 },
    { task = "Finish 3 Arathi Basin games", rp = 750 },
    { task = "Kill 25 players in Arathi Basin", rp = 750 },
    { task = "Complete 3 Darkspear Islands battles", rp = 750 },
    { task = "Darkspear Islands" },
    { task = "Gurubashi Arena" }, { task = "Alterac Valley" }, { task = "Gadgetzan" },
}
pv.DEFAULTS = { panel = true, chat = true, pin = true }

local WEEK = 7 * 24 * 3600
local GOLD, DIM, GREEN, RED, BLUE = "ffd100", "8a8f96", "5ee07a", "ff6060", "9ad0ff"
local function N(v) return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v) end

-- "Field of Honor: Week 3" -> 3
function pv.WeekOf(title)
    if type(title) ~= "string" or (issecretvalue and issecretvalue(title)) then return nil end
    local w = title:match("^Field of Honor: Week (%d+)$")
    return w and tonumber(w)
end

local function Done(id) return id and C_QuestLog.IsQuestFlaggedCompleted(id) and true or false end
local function InLog(id)
    local i = id and C_QuestLog.GetLogIndexForQuestID(id)
    return i ~= nil and i > 0
end

-- weeks to show: the list, or more once the client knows later quests
function pv.Count()
    local n = #pv.WEEKS
    for w in pairs(pv.db and pv.db.ids or {}) do if w > n then n = w end end
    return n
end

-- task of week w: published, else read from the quest tooltip, else the place
function pv.Task(w)
    local k = pv.WEEKS[w]
    if k and k.rp then return k.task end
    return pv.db and pv.db.tasks and pv.db.tasks[w] or (k and k.task) or "?"
end

-- the objective line of a quest's tooltip ("Kill 25 players ..."), or nil
function pv.TooltipTask(id, title)
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink("quest:" .. id)
    for i, line in ipairs(data and data.lines or {}) do
        local t = line.leftText
        if i > 1 and type(t) == "string" and not (issecretvalue and issecretvalue(t)) and t ~= title
            and #t > 8 and not t:find("^Requires") and not t:find("^Level") then
            return (t:gsub("^%s*%-%s*", ""))
        end
    end
end

-- Rank Points of week w: measured, else the published value, else nil
function pv.RP(w)
    local m = pv.db and pv.db.rp and pv.db.rp[w]
    return type(m) == "number" and m > 0 and m or (pv.WEEKS[w] and pv.WEEKS[w].rp)
end

-- pure (tested): state of week w. ctx = { week, untilReset, done(id), inLog(id), complete(id), progress(id) }
function pv.WeekState(w, id, ctx)
    local s = { week = w, id = id, rp = pv.RP(w) }
    if ctx.done(id) or (pv.db and pv.db.done and pv.db.done[w]) then s.state = "done"
    elseif ctx.inLog(id) then s.state = ctx.complete(id) and "complete" or "log"; s.progress = ctx.progress(id)
    elseif w <= ctx.week then s.state = "open"
    else s.state = "locked"; s.opensIn = (ctx.untilReset or 0) + (w - ctx.week - 1) * WEEK end
    return s
end

-- pure (tested): rank math. info = GetMajorFactionProgressionInfo, total(level) = points for a level
function pv.Plan(info, total, states)
    local p = { rank = info.renownLevel, maxRank = info.maxLevel, capRank = info.currentWeekProgressiveMaxLevel }
    p.points = total(info.renownLevel) + info.renownReputationEarned
    p.cap = (p.capRank and p.capRank > 0) and total(p.capRank) or 0
    p.questRP, p.unknown = 0, 0
    for _, s in ipairs(states) do
        if s.state == "open" or s.state == "log" or s.state == "complete" then
            if s.rp then p.questRP = p.questRP + s.rp else p.unknown = p.unknown + 1 end
        end
    end
    p.reach = p.points + p.questRP
    if p.cap > 0 then p.reach = math.min(p.reach, p.cap) end
    local function RankAt(x)
        local r = 0
        for l = 1, p.maxRank or 14 do if total(l) <= x then r = l end end
        return r
    end
    p.reachRank = RankAt(p.reach)
    if p.cap > 0 then
        p.rest = math.max(0, p.cap - p.reach)
        p.wins, p.losses = math.ceil(p.rest / pv.BG_WIN), math.ceil(p.rest / pv.BG_LOSS)
    end
    return p
end

-- ---------------------------------------------------------------------------
-- live data

local function Progress(id)
    local objs = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(id)
    local o = objs and objs[1]
    if o and o.numRequired and o.numRequired > 0 then return ("%d/%d"):format(o.numFulfilled or 0, o.numRequired) end
end

function pv.Info() return C_MajorFactions and C_MajorFactions.GetMajorFactionProgressionInfo and C_MajorFactions.GetMajorFactionProgressionInfo(pv.FACTION) end
local function Total(level) return level and level > 0 and C_MajorFactions.GetTotalReputationForRenownLevel(pv.FACTION, level) or 0 end
pv.Total = Total

function pv.States(info)
    local ctx = { week = info and info.weekNumber or 0, done = Done, inLog = InLog, progress = Progress,
        complete = function(id) return C_QuestLog.IsComplete(id) end,
        untilReset = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset() }
    local out = {}
    for w = 1, pv.Count() do out[w] = pv.WeekState(w, pv.db.ids[w], ctx) end
    return out
end

function pv.Current()
    local info = pv.Info()
    if not (info and pv.db) then return nil end
    local states = pv.States(info)
    return pv.Plan(info, Total, states), states, info
end

-- this week's bonus battleground (Call to Arms), or nil
function pv.Holiday()
    if not (GetNumBattlegroundTypes and C_PvP and C_PvP.GetBattlegroundInfo) then return nil end
    for i = 1, GetNumBattlegroundTypes() do
        local bg = C_PvP.GetBattlegroundInfo(i)
        if bg and bg.isHoliday then return bg.name end
    end
end

-- quest IDs by title: the log, then the client's quest data around week 1
local function Learn(id, title)
    local w = pv.WeekOf(title)
    if w and pv.db and pv.db.ids[w] ~= id then pv.db.ids[w] = id end
    if w and pv.db and not pv.db.tasks[w] and not (pv.WEEKS[w] and pv.WEEKS[w].rp) then
        pv.db.tasks[w] = pv.TooltipTask(id, title)
    end
    return w
end

function pv.Scan()
    pv.db.ids[1] = pv.db.ids[1] or pv.FIRST_ID
    for i = 1, (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0) do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader then Learn(info.questID, info.title) end
    end
    for id = pv.SCAN[1], pv.SCAN[2] do
        local title = C_QuestLog.GetTitleForQuestID(id)
        if title then Learn(id, title)
        elseif C_QuestLog.RequestLoadQuestByID then C_QuestLog.RequestLoadQuestByID(id) end
    end
end

-- ---------------------------------------------------------------------------
-- chat line and pin

function pv.ReminderLine(p, states)
    if not p then return nil end
    local open = {}
    for _, s in ipairs(states) do
        if s.state ~= "done" and s.state ~= "locked" then open[#open + 1] = tostring(s.week) end
    end
    if #open == 0 then return nil end
    local gain = p.questRP > 0 and (" |cff%s+%s RP|r"):format(GOLD, N(p.questRP)) or ""
    return ("|cff%sField of Honor:|r week %s open%s - Wizzik Dustfizz, Gadgetzan. Rank %d with them%s"):format(
        BLUE, table.concat(open, ", "), gain, p.reachRank, p.capRank and p.capRank > 0 and (" (cap this week: Rank %d)"):format(p.capRank) or "")
end

function pv.Pin(states)
    if not (pv.db.pin and C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
    for _, s in ipairs(states) do
        if s.state == "complete" then
            if pv.pinFor ~= s.id then
                pv.pinFor = s.id
                local g = pv.GIVER
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(g[1], g[2] / 100, g[3] / 100))
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
                root.Chat(("|cff%sField of Honor:|r week %d complete - pin on |cff%sWizzik Dustfizz|r"):format(BLUE, s.week, root.ACCENT_HEX))
            end
            return
        end
    end
end

-- ---------------------------------------------------------------------------
-- the panel beside the Honor tab

local panel, rows

local function TimeLeft(sec)
    local d, h = math.floor(sec / 86400), math.floor(sec % 86400 / 3600)
    return d > 0 and ("%dd %dh"):format(d, h) or ("%dh"):format(h)
end

local STATE_TEXT = {
    done = function() return "|cff" .. GREEN .. "done|r" end,
    complete = function() return "|cff" .. GOLD .. "turn in!|r" end,
    log = function(s) return "|cff" .. BLUE .. (s.progress or "in log") .. "|r" end,
    open = function(s) return "|cff" .. GOLD .. "open" .. (s.rp and (" +" .. s.rp) or "") .. "|r" end,
    locked = function(s) return "|cff" .. DIM .. "in " .. TimeLeft(s.opensIn or 0) .. "|r" end,
}

-- right of everything the character frame shows: its tab bar (skins can put the tabs on the right
-- edge) and the Honor tab's detail frame, which sticks out to the right and covered the panel
local function Place()
    local right = 0   -- in screen pixels: these frames do not share one scale
    local function Take(f)
        if f and f ~= panel and f:IsShown() then
            local r = f:GetRight()
            if r then right = math.max(right, r * f:GetEffectiveScale()) end
        end
    end
    Take(CharacterFrame)
    for i = 1, 10 do Take(_G["CharacterFrameTab" .. i]) end
    -- EllesmereUI's icon tabs on the right edge: the tabs themselves, their holder is wider
    local modeTabs = CharacterFrame.ModeTabs
    for _, tab in ipairs(modeTabs and modeTabs.Tabs or {}) do Take(tab) end
    for _, parent in ipairs({ CharacterFrame, PVPRankFrame }) do
        for _, child in ipairs({ parent:GetChildren() }) do
            if child ~= modeTabs then Take(child) end
        end
    end
    local es = panel:GetEffectiveScale()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right / es + 4,
        (CharacterFrame:GetTop() or 0) * CharacterFrame:GetEffectiveScale() / es)
end

local function Build()
    local K = root.UI
    panel = CreateFrame("Frame", "MirogaPvPWeeklyPanel", PVPRankFrame, "BackdropTemplate")
    K.Skin(panel, 0.94)
    panel:SetWidth(290)
    panel:SetClampedToScreen(true)
    panel.title = K.Text(panel, 14, K.ACCENT)
    panel.title:SetPoint("TOPLEFT", 12, -10)
    panel.title:SetText("Field of Honor")
    panel.sub = K.Text(panel, 11, K.T.muted)
    panel.sub:SetPoint("TOPRIGHT", -12, -12)
    panel.sub:SetJustifyH("RIGHT")
    rows = {}
    panel.info = K.Text(panel, 11)
    panel.info:SetSpacing(3)
    panel:SetScript("OnShow", function() pv.Refresh() end)
end

function pv.Refresh()
    if not (pv.db and pv.db.panel and PVPRankFrame and PVPRankFrame:IsShown()) then
        if panel then panel:Hide() end
        return
    end
    local p, states, info = pv.Current()
    if not p then return end
    if not panel then Build() end
    panel:Show()
    Place()
    local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset() or 0
    panel.sub:SetText(("week %d - reset in %s"):format(info.weekNumber or 0, TimeLeft(left)))
    for w, s in ipairs(states) do
        if not rows[w] then
            local K, y = root.UI, -34 - (w - 1) * 16
            local l, r = K.Text(panel, 11), K.Text(panel, 11)
            l:SetPoint("TOPLEFT", 12, y)
            l:SetWidth(190)
            l:SetWordWrap(false)
            r:SetPoint("TOPRIGHT", -12, y)
            r:SetJustifyH("RIGHT")
            rows[w] = { l = l, r = r }
        end
        rows[w].l:SetText(("|cff%sWeek %d|r  %s"):format(s.state == "locked" and DIM or "ffffff", w, pv.Task(w)))
        rows[w].r:SetText(STATE_TEXT[s.state](s))
    end
    panel.info:ClearAllPoints()
    panel.info:SetPoint("TOPLEFT", 12, -34 - #states * 16 - 8)
    panel.info:SetPoint("RIGHT", -12, 0)
    local out = {}
    out[#out + 1] = ("Rank Points: |cffffffff%s|r (Rank %d)"):format(N(p.points), p.rank or 0)
    if p.cap > 0 then out[#out + 1] = ("Cap this week: |cffffffff%s|r (Rank %d)"):format(N(p.cap), p.capRank) end
    out[#out + 1] = ("Open quests: |cff%s+%s RP|r%s -> |cff%sRank %d|r"):format(GOLD, N(p.questRP),
        p.unknown > 0 and (" (+%d not known yet)"):format(p.unknown) or "", GREEN, p.reachRank)
    if p.rest and p.rest > 0 then
        out[#out + 1] = ("Rest to the cap: %s RP = |cffffffff%d|r BG wins or |cffffffff%d|r losses"):format(N(p.rest), p.wins, p.losses)
    elseif p.cap > 0 then
        out[#out + 1] = "|cff" .. GREEN .. "The open quests reach this week's cap.|r"
    end
    local bonus = pv.Holiday()
    out[#out + 1] = " "
    out[#out + 1] = ("|cff%sMore points|r"):format(GOLD)
    if bonus then out[#out + 1] = ("Bonus BG this week: |cffffffff%s|r (more Honor and RP)"):format(bonus) end
    out[#out + 1] = ("BG: win %d, loss %d RP. Alterac Valley: 0 RP (bug since 13 Nov)"):format(pv.BG_WIN, pv.BG_LOSS)
    out[#out + 1] = "World: Gurubashi Arena is the only open-world RP source (amount unknown)"
    panel.info:SetText(table.concat(out, "\n"))
    panel:SetHeight(34 + #states * 16 + 16 + panel.info:GetStringHeight())
end

local function HookPanel()
    if pv.hooked or not PVPRankFrame then return end
    pv.hooked = true
    PVPRankFrame:HookScript("OnShow", pv.Refresh)
    PVPRankFrame:HookScript("OnHide", function() if panel then panel:Hide() end end)
    local detail = PVPRankFrame.DetailFrame
    if detail then
        local function Again() if panel and panel:IsShown() then Place() end end
        detail:HookScript("OnShow", Again)
        detail:HookScript("OnHide", Again)
    end
end

-- ---------------------------------------------------------------------------

function pv.Set(key, value)
    if pv.db then pv.db[key] = value and true or false end
    pv.Refresh()
end

local queued, lastPoints, pending, pendingAt = false, nil, nil, 0
local REWARD_WAIT = 10 -- points this long after the turn-in come from something else
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.5, function()
        queued = false
        local p, states = pv.Current()
        if not p then return end
        if pending and GetTime() - pendingAt > REWARD_WAIT then pending = nil end
        if pending and p.points > (lastPoints or p.points) then
            local delta = p.points - lastPoints
            if delta < 5000 and (p.cap == 0 or p.points < p.cap) then pv.db.rp[pending] = delta end   -- capped gains are not the real reward
            pending = nil
        end
        lastPoints = p.points
        pv.Pin(states)
        pv.Refresh()
    end)
end

local ev = CreateFrame("Frame")
pv.events = ev
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, a, b)
    if event == "ADDON_LOADED" then
        if a ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("PvPWeekly", self) then return end
        pv.db = root.DB("MirogaUtilitiesDB", "pvp", pv.DEFAULTS)
        pv.db.ids, pv.db.rp, pv.db.done, pv.db.tasks = pv.db.ids or {}, pv.db.rp or {}, pv.db.done or {}, pv.db.tasks or {}
        HookPanel()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_DATA_LOAD_RESULT", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED",
            "QUEST_TURNED_IN", "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }) do
            self:RegisterEvent(e)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        HookPanel()
        if not pv.scanned then pv.scanned = true; pv.Scan() end
        if a and pv.db.chat then   -- isInitialLogin: one line, after the login spam
            C_Timer.After(8, function()
                local p, states = pv.Current()
                local line = (UnitLevel("player") or 0) >= 60 and pv.ReminderLine(p, states)
                if line then root.Chat(line) end
            end)
        end
        Soon()
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        if b then Learn(a, C_QuestLog.GetTitleForQuestID(a)) end
    elseif event == "QUEST_ACCEPTED" then
        local id = b or a
        Learn(id, C_QuestLog.GetTitleForQuestID(id))
        Soon()
    elseif event == "QUEST_TURNED_IN" then
        local w = Learn(a, C_QuestLog.GetTitleForQuestID(a))
        for week, id in pairs(pv.db.ids) do if id == a then w = week end end
        if w then
            pv.db.done[w] = true
            pending, pendingAt = w, GetTime()
            if pv.pinFor == a then
                pv.pinFor = nil
                local g = pv.GIVER
                root.ClearPin(g[1], g[2] / 100, g[3] / 100)
            end
        end
        Soon()
    else
        Soon()
    end
end)
