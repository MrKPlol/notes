-- Weekly quest: Pix Xizzix's "In Demand" weekly in Booty Bay (one of four
-- rotates in each week, Undermine Satchel, 10-100 gold).
--
--  * on-screen line "weekly is up" until you pick it up, and "turn it in"
--    once all three items are in your bags. A click on a line hides it until
--    the next login or /reload, then it comes back while still true.
--  * the quest log names the boss behind every objective, "Felvine Seed: 0/1
--    - Alzzin the Wildshaper, DM East": Blizzard's details (map, popup) and
--    EllesmereUI's own details window (click a quest in its tracker).
--  * a blinking item icon after one of the quest bosses dies while you still
--    need its item, until it is in your bags, you click it or leave.
--  * a short line for the Winterspring saber daily (Winterfall Intrusion) on
--    characters that have done it before, while it is open today, with how
--    many turn-ins reach the next Wintersaber Trainers standing.
--  * after every Wintersaber turn-in a chat line: rep to the next standing and
--    how often each quest you can do right now is still needed; the same
--    count behind the first objective in Blizzard's quest details.
--
-- Light: no OnUpdate, no ticker. Quest log changes are folded into one check
-- per half second; everything else runs on a handful of events.
local _, root = ...
local wg = {}
root.WeeklyReminder = wg

wg.DEFAULTS = { pickup = true, turnin = true, questLog = true, loot = true, winter = true, chat = true,
    repTip = true, autoQuest = true, pin = true, pos = nil }

-- The four quests. Encounter IDs from Naowh Forever's Undermine Real table
-- (Blizzard's dungeon encounter IDs); bosses without a known ID match by the
-- name ENCOUNTER_END reports.
wg.QUESTS = {
    [96076] = { short = "Dire Maul", items = {
        { id = 272020, name = "Felvine Seed", boss = "Alzzin the Wildshaper", short = "Alzzin", where = "DM East", enc = 346 },
        { id = 272021, name = "Ancient Memento", boss = "Prince Tortheldrin", short = "Tortheldrin", where = "DM West", enc = 361 },
        { id = 272022, name = "Earthstone Diamond Pinky Ring", boss = "King Gordok", short = "Gordok", where = "DM North", enc = 368 },
    } },
    [96075] = { short = "Blackrock", items = {
        { id = 272017, name = "Nefarion's Remit", boss = "General Drakkisath", short = "Drakkisath", where = "UBRS", enc = 3069 },
        { id = 272018, name = "Overseer's License", boss = "Overlord Wyrmthalak", short = "Wyrmthalak", where = "LBRS", enc = 275 },
        { id = 272019, name = "Bronzebeard Wedding Contract", boss = "Emperor Thaurissan", short = "Thaurissan", where = "BRD", enc = 2790 },
    } },
    [96087] = { short = "Scholo + Strat", items = {
        { id = 272023, name = "Headmaster's Records", boss = "Darkmaster Gandling", short = "Gandling", where = "Scholomance", enc = 2801 },
        { id = 272024, name = "Grain Shipment Records", boss = "Baron Rivendare", short = "Rivendare", where = "Strat Undead", enc = 484 },
        { id = 272025, name = "Dathrohan's Correspondence", boss = "Balnazzar", short = "Balnazzar", where = "Strat Live", names = { "balnazzar", "dathrohan" } },
    } },
    [96088] = { short = "Titan relics", items = {
        { id = 272026, name = "Ysera's Tear", boss = "Shade of Eranikus", short = "Eranikus", where = "Sunken Temple", names = { "eranikus" } },
        { id = 272027, name = "Mark of Xavius", boss = "Varrox Bleakhoof", short = "Varrox", where = "Blackmaw Hold", names = { "varrox" } },
        { id = 272028, name = "Freya's Sigil", boss = "Nanaya", short = "Nanaya", where = "Shaper's Terrace", names = { "nanaya" } },
    } },
}
wg.WINTER_QUEST = 5201          -- Winterfall Intrusion (Wintersaber Trainers daily)
wg.MIN_LEVEL = 60

-- Repeatable reputation quests. IDs, sides and givers from Naowh Discovery
-- data (Wowhead Forever). Item counts and gains are the classic values or a
-- guess: the real count (quest progress window) and gain (rep change right
-- after a turn-in, racial bonus included) are measured and kept per quest.
-- min / max: total standing the quest needs / stops at (Neutral 0,
-- Friendly 3000, Honored 9000, Revered 21000, Exalted 42000).
-- giver = { uiMapID, x, y, name } for the map pin; quests with the same short
-- name are one row (the same turn-in at another giver or for the other side).
wg.REP = {
    { faction = 589, name = "Wintersaber", side = "Alliance", quests = {
        { id = 4970, name = "Frostsaber Provisions", short = "Provisions", gain = 50 },
        { id = 5201, name = "Winterfall Intrusion", short = "Intrusion", gain = 50, min = 1500 },
        { id = 5981, name = "Rampaging Giants", short = "Giants", gain = 50, min = 9000 },
    }, giver = { 1452, 49.9, 9.8, "Rivern Frostwind" } },
    { faction = 576, name = "Timbermaw", quests = {
        { id = 8466, name = "Feathers for Grazle", short = "Feathers", item = 21377, count = 5, gain = 50, giver = { 1448, 50.9, 85.0, "Grazle" } },
        { id = 8467, name = "Feathers for Nafien", short = "Feathers", item = 21377, count = 5, gain = 50, giver = { 1448, 64.8, 8.1, "Nafien" } },
        { id = 8469, name = "Beads for Salfa", short = "Beads", item = 21383, count = 5, gain = 50, giver = { 1452, 27.7, 34.5, "Salfa" } },
    } },
    { faction = 529, name = "Argent Dawn", quests = {
        { id = 5402, side = "Alliance", name = "Minion's Scourgestones", short = "Minion's", item = 12840, count = 20, gain = 25, max = 9000, giver = { 1422, 43.0, 83.5, "Argent Officer Pureheart" } },
        { id = 5408, side = "Horde", name = "Minion's Scourgestones", short = "Minion's", item = 12840, count = 20, gain = 25, max = 9000, giver = { 1420, 83.2, 68.4, "Argent Officer Garush" } },
        { id = 5510, name = "Minion's Scourgestones", short = "Minion's", item = 12840, count = 20, gain = 25, max = 9000, giver = { 1423, 71.6, 50.1, "Duke Nicholas Zverenhoff" } },
        { id = 5403, side = "Alliance", name = "Invader's Scourgestones", short = "Invader's", item = 12841, count = 10, gain = 25, max = 21000, giver = { 1422, 43.0, 83.5, "Argent Officer Pureheart" } },
        { id = 5407, side = "Horde", name = "Invader's Scourgestones", short = "Invader's", item = 12841, count = 10, gain = 25, max = 21000, giver = { 1420, 83.2, 68.4, "Argent Officer Garush" } },
        { id = 5509, name = "Invader's Scourgestones", short = "Invader's", item = 12841, count = 10, gain = 25, max = 21000, giver = { 1423, 71.6, 50.1, "Duke Nicholas Zverenhoff" } },
        { id = 5404, side = "Alliance", name = "Corruptor's Scourgestones", short = "Corruptor's", item = 12843, count = 1, gain = 25, giver = { 1422, 43.0, 83.5, "Argent Officer Pureheart" } },
        { id = 5406, side = "Horde", name = "Corruptor's Scourgestones", short = "Corruptor's", item = 12843, count = 1, gain = 25, giver = { 1420, 83.2, 68.4, "Argent Officer Garush" } },
        { id = 5508, name = "Corruptor's Scourgestones", short = "Corruptor's", item = 12843, count = 1, gain = 25, giver = { 1423, 71.6, 50.1, "Duke Nicholas Zverenhoff" } },
    } },
    { faction = 609, name = "Cenarion Circle", quests = {
        { id = 8319, name = "Encrypted Twilight Texts", short = "Twilight Texts", item = 20404, count = 10, gain = 50, giver = { 1451, 48.6, 37.8, "Bor Wildmane" } },
    } },
    { faction = 59, name = "Thorium Brotherhood", quests = {
        { id = 7736, name = "Restoring Fiery Flux Supplies via Kingsblood", short = "Kingsblood", item = 3356, count = 10, gain = 50, max = 3000, giver = { 1427, 38.8, 28.5, "Master Smith Burninate" } },
        { id = 8241, name = "Restoring Fiery Flux Supplies via Iron", short = "Iron Bars", item = 3575, count = 4, gain = 50, max = 3000, giver = { 1427, 38.8, 28.5, "Master Smith Burninate" } },
        { id = 8242, name = "Restoring Fiery Flux Supplies via Heavy Leather", short = "Heavy Leather", item = 4234, count = 10, gain = 50, max = 3000, giver = { 1427, 38.8, 28.5, "Master Smith Burninate" } },
        { id = 6642, name = "Favor Amongst the Brotherhood, Dark Iron Ore", short = "Dark Iron Ore", item = 11370, count = 10, gain = 50, min = 3000 },
        { id = 6643, name = "Favor Amongst the Brotherhood, Fiery Core", short = "Fiery Core", item = 17010, count = 1, gain = 75, min = 3000 },
        { id = 6644, name = "Favor Amongst the Brotherhood, Lava Core", short = "Lava Core", item = 17011, count = 1, gain = 75, min = 3000 },
        { id = 6645, name = "Favor Amongst the Brotherhood, Core Leather", short = "Core Leather", item = 17012, count = 2, gain = 75, min = 3000 },
        { id = 6646, name = "Favor Amongst the Brotherhood, Blood of the Mountain", short = "Blood", item = 11382, count = 1, gain = 75, min = 3000 },
    } },
}
wg.SABER_FACTION = 589
local REP_BY_ID, REP_BY_NAME, FAC_BY_ID = {}, {}, {}
for _, fac in ipairs(wg.REP) do
    FAC_BY_ID[fac.faction] = fac
    for _, q in ipairs(fac.quests) do
        q.fac = fac
        REP_BY_ID[q.id], REP_BY_NAME[q.name] = q, q
    end
end
wg.REP_BY_ID = REP_BY_ID

local ACCENT_HEX = root.ACCENT_HEX or "40e0d0"
local GOLD_HEX, DIM_HEX = "ffd100", "8a8f96"
local FONT_PATHS = { "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf",
    "Interface\\AddOns\\NaowhForever\\Core\\Media\\Fonts\\Naowh.ttf" }
local SIZE, ICON = 18, 40
local WINTER_SECONDS = 12

local function Done(id) return C_QuestLog.IsQuestFlaggedCompleted(id) and true or false end
local function InLog(id)
    local i = C_QuestLog.GetLogIndexForQuestID(id)
    return i ~= nil and i > 0
end
local function Count(id) return (C_Item and C_Item.GetItemCount or GetItemCount)(id) or 0 end

-- the In Demand quest in the log, or nil
function wg.Active()
    for id in pairs(wg.QUESTS) do
        if InLog(id) then return id end
    end
end

-- true when this week's quest is done (any of the four: only one is offered)
function wg.DoneThisWeek()
    for id in pairs(wg.QUESTS) do
        if Done(id) then return true end
    end
    return false
end

-- which of the four is offered this week, if seen on any character since the reset
function wg.ThisWeek()
    local w = wg.db and wg.db.week
    if w and w.id and (w.untilTime or 0) > time() then return w.id end
end

local function Remember(id)
    if not (wg.QUESTS[id] and wg.db) then return end
    local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()
    if left then wg.db.week = { id = id, untilTime = time() + left } end
end

local function Standing(faction)
    local d = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(faction or wg.SABER_FACTION)
    if type(d) ~= "table" or type(d.currentStanding) ~= "number" then return nil end
    return d
end

local function Gain(q)
    local g = wg.db and wg.db.saberGain and wg.db.saberGain[q.id]   -- measured gains, all factions (old name kept)
    return type(g) == "number" and g > 0 and g or q.gain
end

local function PerTurnIn(q)
    local c = wg.db and wg.db.repCount and wg.db.repCount[q.id]
    return type(c) == "number" and c > 0 and c or q.count or 1
end

local function SideOK(q)
    local side = q.side or q.fac.side
    return not side or side == (UnitFactionGroup and UnitFactionGroup("player"))
end

local STANDINGS = { [3000] = "Friendly", [9000] = "Honored", [21000] = "Revered", [42000] = "Exalted" }
local function StandingAt(total) return STANDINGS[total] or ("Neutral " .. total) end

-- pure (tested): { fac, need, nextName, quests = { { q, times, open, why, items, ready } } }
-- or nil at Exalted / unknown. One row per short name, this side's quest first.
function wg.RepPlan(fac, d, done, daily)
    if not d or (d.reaction or 0) >= 8 then return nil end
    local cur, nextAt = d.currentStanding, d.nextReactionThreshold
    if type(nextAt) ~= "number" or nextAt <= cur then return nil end
    local plan = { fac = fac, need = nextAt - cur, nextName = _G["FACTION_STANDING_LABEL" .. ((d.reaction or 4) + 1)] or "next standing", quests = {} }
    local seen = {}
    for _, q in ipairs(fac.quests) do
        if not seen[q.short] and SideOK(q) then
            seen[q.short] = true
            local e = { q = q, times = math.ceil(plan.need / Gain(q)), open = true }
            if q.min and cur < q.min then e.open, e.why = false, "from " .. StandingAt(q.min)
            elseif q.max and cur >= q.max then e.open, e.why = false, "only to " .. StandingAt(q.max)
            elseif daily[q.id] and done[q.id] then e.open, e.why = false, "done today" end
            if e.open and q.item then
                local per = PerTurnIn(q)
                e.items, e.ready = e.times * per, math.floor(Count(q.item) / per)
            end
            plan.quests[#plan.quests + 1] = e
        end
    end
    return plan
end

-- the old one-faction name, still used by the tests and the daily line
function wg.SaberPlan(d, done, daily) return wg.RepPlan(FAC_BY_ID[wg.SABER_FACTION], d, done, daily) end

local function CurrentPlan(fac)
    if not wg.db then return nil end
    fac = fac or FAC_BY_ID[wg.SABER_FACTION]
    local done = {}
    for _, q in ipairs(fac.quests) do done[q.id] = Done(q.id) end
    return wg.RepPlan(fac, Standing(fac.faction), done, wg.db.saberDaily)
end
wg.CurrentPlan = CurrentPlan

-- "23x to Friendly" for one quest, or nil
function wg.RepCount(id, plan)
    local q = REP_BY_ID[id]
    if not q then return nil end
    plan = plan or CurrentPlan(q.fac)
    if not plan then return nil end
    for _, e in ipairs(plan.quests) do
        if e.q.short == q.short and e.open then return ("%dx to %s"):format(e.times, plan.nextName) end
    end
end
wg.SaberCount = wg.RepCount

local issecret = issecretvalue or function() return false end
local function N(v) return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v) end

-- the block under a tooltip: rep left, then every quest row; `this` marks one
local function AddPlan(tip, plan, this)
    tip:AddLine(" ")
    tip:AddLine(("%s: %s in %s rep"):format(plan.fac.name, plan.nextName, N(plan.need)), 0.6, 0.82, 1)
    for _, e in ipairs(plan.quests) do
        local mark = (this and e.q.short == this.short) and "> " or "  "
        if e.open then
            local right = ("%dx"):format(e.times)
            if wg.db.saberDaily[e.q.id] then right = right .. " (daily)" end
            if e.items then right = ("%s = %s, %d ready"):format(right, N(e.items), e.ready) end
            tip:AddDoubleLine(mark .. e.q.short, right, 1, 1, 1, 1, 0.82, 0)
        else
            tip:AddDoubleLine(mark .. e.q.short, e.why or "", 0.55, 0.56, 0.59, 0.55, 0.56, 0.59)
        end
    end
end

-- any tooltip titled with one of the quests (quest log, tracker, a link)
function wg.RepTooltip(tip, plan)
    if not (wg.db and wg.db.questLog) or tip.mirogaSaber then return false end
    local first = tip.GetName and _G[(tip:GetName() or "") .. "TextLeft1"]
    local title = first and first:GetText()
    if type(title) ~= "string" or issecret(title) or not REP_BY_NAME[title] then return false end
    local q = REP_BY_NAME[title]
    plan = plan or CurrentPlan(q.fac)
    if not plan then return false end
    tip.mirogaSaber = true
    AddPlan(tip, plan, q)
    tip:Show()
    return true
end
wg.SaberTooltip = wg.RepTooltip

-- the reputation bar's tooltip (EllesmereUI's bar, or any bar named "...Rep...")
-- for the faction you watch. EllesmereUI sets its OnEnter with SetScript when
-- it builds the bar, which drops earlier HookScripts: so this hangs on the
-- tooltip itself and checks who owns it.
function wg.RepBarTooltip(tip, owner, watched)
    if not (wg.db and wg.db.repTip) or tip.mirogaSaber then return false end
    owner = owner or (tip.GetOwner and tip:GetOwner())
    local name = owner and owner.GetName and owner:GetName()
    if not (name and not issecret(name) and name:lower():find("rep", 1, true)) then return false end
    watched = watched or (C_Reputation and C_Reputation.GetWatchedFactionData and C_Reputation.GetWatchedFactionData())
    local fac = type(watched) == "table" and FAC_BY_ID[watched.factionID]
    local plan = fac and CurrentPlan(fac)
    if not plan then return false end
    tip.mirogaSaber = true
    AddPlan(tip, plan, nil)
    tip:Show()
    return true
end

-- chat line after a turn-in (tested)
function wg.RepChat(plan)
    if not plan then return nil end
    local parts = {}
    for _, e in ipairs(plan.quests) do
        if e.open then
            parts[#parts + 1] = ("%s |cff%s%dx|r%s"):format(e.q.short, GOLD_HEX, e.times, wg.db.saberDaily[e.q.id] and " (daily)" or "")
        elseif e.why == "done today" then
            parts[#parts + 1] = ("|cff%s%s done today|r"):format(DIM_HEX, e.q.short)
        end
    end
    return ("|cff9ad0ff%s:|r %s in %s rep - %s"):format(plan.fac.name, plan.nextName, N(plan.need), table.concat(parts, ", "))
end
wg.SaberChat = wg.RepChat

-- the lines that should be on screen now: { key, text }
function wg.Lines()
    local db, out = wg.db, {}
    if not db then return out end
    local level = UnitLevel("player") or 0
    local active = wg.Active()
    if level >= wg.MIN_LEVEL then
        if active then
            if db.turnin and C_QuestLog.IsComplete(active) then
                out[#out + 1] = { "turnin", ("|cff%sWeekly quest:|r turn in at |cff%sPix Xizzix|r, Booty Bay"):format(GOLD_HEX, ACCENT_HEX) }
            end
        elseif db.pickup and not wg.DoneThisWeek() then
            local q = wg.QUESTS[wg.ThisWeek() or 0]
            out[#out + 1] = { "pickup", ("|cff%sWeekly quest is up%s|r - |cff%sPix Xizzix|r, Booty Bay"):format(
                GOLD_HEX, q and (": " .. q.short) or "", ACCENT_HEX) }
        end
    end
    local me = wg.charKey
    if me and InLog(wg.WINTER_QUEST) then db.winterChars[me] = true end   -- this character does the dailies
    if db.winter and level >= wg.MIN_LEVEL and me and db.winterChars[me] and not wg.winterShown
        and not Done(wg.WINTER_QUEST) and not InLog(wg.WINTER_QUEST) then
        local count = wg.SaberCount(wg.WINTER_QUEST)
        out[#out + 1] = { "winter", ("|cff%sWinterspring daily|r is open: Winterfall Intrusion%s"):format("9ad0ff",
            count and (" |cff%s(%s)|r"):format(DIM_HEX, count) or "") }
    end
    return out
end

-- "3 days 5 h" until the weekly reset
function wg.TimeLeft(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local d, h = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)
    if d > 0 then return ("%d day%s %d h"):format(d, d == 1 and "" or "s", h) end
    if h > 0 then return ("%d h %d min"):format(h, math.floor(seconds % 3600 / 60)) end
    return ("%d min"):format(math.floor(seconds / 60))
end

-- one chat line after login while this week's quest is still open (level 60)
function wg.ChatLine()
    local db = wg.db
    if not (db and db.chat) or (UnitLevel("player") or 0) < wg.MIN_LEVEL or wg.DoneThisWeek() then return nil end
    local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()
    local active = wg.Active()
    local q = wg.QUESTS[active or wg.ThisWeek() or 0]
    local state
    if active and C_QuestLog.IsComplete(active) then
        state = "ready to turn in at Pix Xizzix"
    elseif active then
        local have = 0
        for _, item in ipairs(q.items) do if Count(item.id) > 0 then have = have + 1 end end
        state = ("%d/3 items"):format(have)
    else
        state = "not picked up yet (Pix Xizzix, Booty Bay)"
    end
    return ("|cff%sWeekly quest%s:|r %s - |cff%s%s left|r"):format(GOLD_HEX, q and (" " .. q.short) or "",
        state, ACCENT_HEX, left and wg.TimeLeft(left) or "?")
end

-- ---------------------------------------------------------------------------
-- on-screen lines

local holder, rows, hidden = nil, {}, {}

local fontPath
local function SetFont(fs, size)
    if not fontPath then
        -- a missing font file throws in Forever (EUI dropped Expressway 27.11.), and a failed
        -- SetFont leaves that FontString blank even after a later good one: probe on a spare
        fontPath = STANDARD_TEXT_FONT
        local probe = UIParent:CreateFontString()
        for _, path in ipairs(FONT_PATHS) do
            local ok, valid = pcall(probe.SetFont, probe, path, size, "OUTLINE")
            if ok and valid ~= false then fontPath = path; break end
        end
    end
    fs:SetFont(fontPath, size, "OUTLINE")
end

local function SavePos()
    local point, _, relPoint, x, y = holder:GetPoint(1)
    wg.db.pos = { point = point, relPoint = relPoint, x = x, y = y }
end

function wg.Place()
    if not holder then return end
    local p = wg.db and wg.db.pos
    holder:ClearAllPoints()
    if p then holder:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
    else holder:SetPoint("TOP", UIParent, "TOP", 0, -150) end
end

local function Row(i)
    local b = rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, holder)
    b:SetHeight(SIZE + 8)
    b.text = b:CreateFontString(nil, "OVERLAY")
    SetFont(b.text, SIZE)
    b.text:SetPoint("CENTER")
    b:RegisterForClicks("LeftButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(self)
        hidden[self.key] = true
        if self.key == "winter" then wg.winterShown = true end
        wg.Refresh()
    end)
    -- Shift-drag moves all lines
    b:SetScript("OnDragStart", function() if IsShiftKeyDown() then holder:StartMoving() end end)
    b:SetScript("OnDragStop", function() holder:StopMovingOrSizing(); SavePos() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Click: hide until the next login or /reload.", 1, 1, 1)
        GameTooltip:AddLine("Shift-drag: move.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = b
    return b
end

function wg.Refresh()
    if not wg.db then return end
    wg.RepPin()
    if not holder then
        holder = CreateFrame("Frame", "MirogaWeeklyReminderLines", UIParent)
        holder:SetSize(10, 10)
        holder:SetMovable(true)
        holder:SetClampedToScreen(true)
        wg.Place()
    end
    local lines = wg.Lines()
    if wg.preview then lines = { { "preview", ("|cff%sWeekly quest is up: Dire Maul|r - |cff%sPix Xizzix|r, Booty Bay"):format(GOLD_HEX, ACCENT_HEX) } } end
    local pvp = select(2, IsInInstance())
    local n = 0
    for _, line in ipairs(lines) do
        if not hidden[line[1]] and pvp ~= "pvp" and pvp ~= "arena" then
            n = n + 1
            local b = Row(n)
            b.key = line[1]
            b.text:SetText(line[2])
            b:SetWidth(b.text:GetStringWidth() + 20)
            b:ClearAllPoints()
            b:SetPoint("TOP", holder, "TOP", 0, -(n - 1) * (SIZE + 10))
            b:Show()
            if line[1] == "winter" and not wg.winterTimer then
                wg.winterTimer = true
                C_Timer.After(WINTER_SECONDS, function() wg.winterShown = true; wg.Refresh() end)
            end
        end
    end
    for i = n + 1, #rows do rows[i]:Hide() end
end

-- ---------------------------------------------------------------------------
-- loot reminder: blinking item icon

local loot, pending = nil, nil   -- pending = item entry

local function ItemFor(encounterID, name)
    local q = wg.QUESTS[wg.Active() or 0]
    if not q then return nil end
    name = type(name) == "string" and not (issecretvalue and issecretvalue(name)) and strlower(name) or ""
    for _, item in ipairs(q.items) do
        local hit = item.enc and item.enc == encounterID
        if not hit and name ~= "" then
            if name == strlower(item.boss) then hit = true end
            for _, part in ipairs(item.names or {}) do
                if name:find(part, 1, true) then hit = true end
            end
        end
        if hit and Count(item.id) == 0 then return item end
    end
end
wg.ItemFor = ItemFor

local function ShowLoot()
    if not loot then
        -- built in a local: a failed build must not leave a half frame behind
        local f = CreateFrame("Button", "MirogaWeeklyReminderLoot", UIParent)
        f:SetSize(ICON, ICON)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetAllPoints()
        f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.border = f:CreateTexture(nil, "BACKGROUND")
        f.border:SetPoint("TOPLEFT", -1, 1)
        f.border:SetPoint("BOTTOMRIGHT", 1, -1)
        f.border:SetColorTexture(0, 0, 0, 1)
        f.label = f:CreateFontString(nil, "OVERLAY")
        SetFont(f.label, 15)
        f.label:SetPoint("TOP", f, "BOTTOM", 0, -4)
        f:SetScript("OnClick", function() wg.ClearLoot() end)
        -- blinking is optional: the icon must show even if the animation fails
        pcall(function()
            local blink = f:CreateAnimationGroup()
            blink:SetLooping("BOUNCE")
            local fade = blink:CreateAnimation("Alpha")
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0.25)
            fade:SetDuration(0.5)
            f.blink = blink
        end)
        loot = f
    end
    local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(pending.id)
    loot.icon:SetTexture(icon or 134400)
    loot.label:SetText(("|cff%sLoot %s|r"):format(GOLD_HEX, pending.name))
    loot:Show()
    if loot.blink then loot.blink:Play() end
end

function wg.ClearLoot()
    pending = nil
    if loot then if loot.blink then loot.blink:Stop() end; loot:Hide() end
    wg.events:UnregisterEvent("BAG_UPDATE_DELAYED")
end

function wg.BossDied(encounterID, name)
    if not (wg.db and wg.db.loot) then return end
    local item = ItemFor(encounterID, name)
    if not item then return end
    pending = item
    wg.events:RegisterEvent("BAG_UPDATE_DELAYED")
    ShowLoot()
end

-- ---------------------------------------------------------------------------
-- quest log: boss and place behind each objective

-- one objective line: append the boss, as long as the line stays one line
-- (EllesmereUI places its lines by measured height, a wrap would overlap)
local function Tag(fs, q, keepHeight)
    local text = fs:IsShown() and fs:GetText()
    if not text or text:find("|cff" .. DIM_HEX, 1, true) then return end
    for _, item in ipairs(q.items) do
        if text:find(item.name, 1, true) then
            local h = fs:GetStringHeight()
            for _, tail in ipairs({ item.boss .. ", " .. item.where, item.short .. ", " .. item.where, item.short }) do
                fs:SetText(("%s  |cff%s- %s|r"):format(text, DIM_HEX, tail))
                if not keepHeight or fs:GetStringHeight() <= h + 1 then return end
            end
            fs:SetText(text)
            return
        end
    end
end

-- Blizzard's quest details (map and popup): lines are chained, wrapping is fine
local function Annotate()
    if not (wg.db and wg.db.questLog) then return end
    -- Blizzard's QuestInfo_GetQuestID is local to QuestInfo.lua: same logic here
    local id
    if QuestInfoFrame and QuestInfoFrame.questLog then id = C_QuestLog.GetSelectedQuest()
    elseif GetQuestID then id = GetQuestID() end
    local list = QuestInfoObjectivesFrame and QuestInfoObjectivesFrame.Objectives
    if not (id and list) then return end
    if REP_BY_ID[id] then
        local fs, count = list[1], wg.RepCount(id)
        local text = fs and fs:IsShown() and fs:GetText()
        if count and text and not text:find("|cff" .. DIM_HEX, 1, true) then
            fs:SetText(("%s  |cff%s- %s|r"):format(text, DIM_HEX, count))
        end
        return
    end
    local q = wg.QUESTS[id]
    if not q then return end
    for _, fs in ipairs(list) do Tag(fs, q, false) end
end

-- EllesmereUI's own quest details window (click a quest in its tracker).
-- Its Refresh is private; it calls GetQuestLogQuestText on every redraw, so a
-- hook there plus one frame of delay lands right after the window is drawn.
local euiQueued = false
local function AnnotateEUI()
    euiQueued = false
    local win = _G.EUI_QuestDetails
    local q = wg.QUESTS[wg.Active() or 0]
    if not (q and win and win:IsShown() and wg.db and wg.db.questLog) then return end
    for _, kid in ipairs({ win:GetChildren() }) do
        local child = kid.GetScrollChild and kid:GetScrollChild()
        if child then
            for _, r in ipairs({ child:GetRegions() }) do
                if r.GetText and r:GetObjectType() == "FontString" then Tag(r, q, true) end
            end
        end
    end
end
wg.AnnotateEUI = AnnotateEUI
local function QueueEUI()
    if euiQueued or not _G.EUI_QuestDetails then return end
    euiQueued = true
    C_Timer.After(0, AnnotateEUI)
end
wg.QueueEUI = QueueEUI
wg.Annotate = Annotate

-- ---------------------------------------------------------------------------

function wg.Set(key, value)
    if wg.db then wg.db[key] = value and true or false end
    wg.Refresh()
    if key == "loot" and not value then wg.ClearLoot() end
end

function wg.ResetPosition()
    if wg.db then wg.db.pos = nil end
    wg.Place()
end

function wg.Preview(on)
    wg.preview = on or nil
    wg.Refresh()
end

local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.5, function() queued = false; wg.Refresh() end)
end

local function AtReset()
    -- re-check right after the daily / weekly reset while logged in
    local d = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()
    if d and d > 0 then C_Timer.After(d + 10, function() wg.winterShown, wg.winterTimer = nil, nil; wg.Refresh(); AtReset() end) end
end

-- QuestInfo_Display may arrive after us: try again on later loads
function wg.HookTooltip()
    if wg.tipHooked or not (GameTooltip and GameTooltip.HookScript) then return end
    wg.tipHooked = true
    GameTooltip:HookScript("OnShow", function(self)
        if not wg.RepTooltip(self) then wg.RepBarTooltip(self) end
    end)
    GameTooltip:HookScript("OnTooltipCleared", function(self) self.mirogaSaber = nil end)
end

function wg.HookBlizzard()
    if wg.blizzHooked or not QuestInfo_Display then return end
    hooksecurefunc("QuestInfo_Display", Annotate)
    wg.blizzHooked = true
end

-- measuring a turn-in's gain, then one chat line
local repLast, repPending = {}, nil
local function RepSnapshot()
    for _, fac in ipairs(wg.REP) do
        local d = Standing(fac.faction)
        if d then repLast[fac.faction] = d.currentStanding end
    end
end

function wg.RepTurnIn(id)
    local q = REP_BY_ID[id]
    if not q then return end
    if Done(id) then wg.db.saberDaily[id] = true end
    repPending = { id = id, faction = q.fac.faction, at = GetTime() }
    wg.RepFaction()   -- the change may already be in
    wg.RepPinDone(id)
    C_Timer.After(1, function()
        local line = wg.db.chat and wg.RepChat(CurrentPlan(q.fac))
        if line then DEFAULT_CHAT_FRAME:AddMessage(line) end
    end)
end
wg.SaberTurnIn = wg.RepTurnIn

function wg.RepFaction()
    for _, fac in ipairs(wg.REP) do
        local d = Standing(fac.faction)
        local last = repLast[fac.faction]
        if d then
            if repPending and repPending.faction == fac.faction and last and d.currentStanding > last
                and GetTime() - repPending.at <= 5 then
                local delta = d.currentStanding - last
                if delta < 1000 then wg.db.saberGain[repPending.id] = delta end
                repPending = nil
            end
            repLast[fac.faction] = d.currentStanding
        end
    end
end
wg.SaberFaction = wg.RepFaction

-- ---------------------------------------------------------------------------
-- map pin to the quest giver once a logged rep quest is complete; taken away
-- again after the turn-in (only the pin this module set)

local function Giver(q) return q.giver or q.fac.giver end

function wg.RepPin()
    if not (wg.db and wg.db.pin and C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
    for id, q in pairs(REP_BY_ID) do
        local g = Giver(q)
        if g and InLog(id) and C_QuestLog.IsComplete(id) then
            if wg.pinFor ~= id then
                wg.pinFor = id
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(g[1], g[2] / 100, g[3] / 100))
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
                if wg.db.chat then
                    DEFAULT_CHAT_FRAME:AddMessage(("|cff9ad0ff%s:|r %s complete - pin on |cff%s%s|r"):format(q.fac.name, q.short, ACCENT_HEX, g[4]))
                end
            end
            return
        end
    end
end

function wg.RepPinDone(id)
    if wg.pinFor and wg.pinFor == id then
        wg.pinFor = nil
        if C_Map and C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
    end
end

-- ---------------------------------------------------------------------------
-- rep quests accept and turn in by themselves (hold Shift to do it by hand).
-- Only the quests in wg.REP; item turn-ins only with enough items in the bags,
-- and every quest is tried once per open NPC window, so nothing loops.

local tried = {}

local function Auto() return wg.db and wg.db.autoQuest and not (IsShiftKeyDown and IsShiftKeyDown()) end

local function Enough(q)
    return not q.item or Count(q.item) >= PerTurnIn(q)
end

function wg.AutoGossip()
    if not Auto() or not C_GossipInfo then return end
    for _, info in ipairs(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) do
        local q = REP_BY_ID[info.questID]
        if q and info.isComplete and not tried[q.id] then
            tried[q.id] = true
            return C_GossipInfo.SelectActiveQuest(q.id)
        end
    end
    for _, info in ipairs(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) do
        local q = REP_BY_ID[info.questID]
        if q and SideOK(q) and Enough(q) and not tried[q.id] then
            tried[q.id] = true
            return C_GossipInfo.SelectAvailableQuest(q.id)
        end
    end
end

-- older NPCs without gossip: the quest greeting lists titles only
function wg.AutoGreeting()
    if not Auto() then return end
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
        local title, complete = GetActiveTitle(i)
        local q = REP_BY_NAME[title or ""]
        if q and complete and not tried[q.id] then
            tried[q.id] = true
            return SelectActiveQuest(i)
        end
    end
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        local q = REP_BY_NAME[GetAvailableTitle(i) or ""]
        if q and SideOK(q) and Enough(q) and not tried[q.id] then
            tried[q.id] = true
            return SelectAvailableQuest(i)
        end
    end
end

function wg.AutoQuestEvent(event)
    if event == "GOSSIP_CLOSED" or event == "QUEST_FINISHED" then wipe(tried); return end
    local id = GetQuestID and GetQuestID()
    local q = id and REP_BY_ID[id]
    if not q then return end
    if event == "QUEST_PROGRESS" and q.item and GetNumQuestItems and GetNumQuestItems() > 0 then
        local _, _, need = GetQuestItemInfo("required", 1)
        if type(need) == "number" and need > 0 then wg.db.repCount[id] = need end   -- the real count, learned
    end
    if not Auto() then return end
    if event == "QUEST_DETAIL" then AcceptQuest()
    elseif event == "QUEST_PROGRESS" then if IsQuestCompletable() then CompleteQuest() end
    elseif event == "QUEST_COMPLETE" then
        local choices = GetNumQuestChoices and GetNumQuestChoices() or 0
        if choices <= 1 then GetQuestReward(choices) end
    end
end

local events = CreateFrame("Frame")
wg.events = events
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, a, b, _, _, e)
    if event == "ADDON_LOADED" then
        if a ~= "MirogaUtilities" then
            if wg.db then wg.HookBlizzard(); if wg.blizzHooked then self:UnregisterEvent("ADDON_LOADED") end end
            return
        end
        if root.Off("WeeklyReminder", self) then return end
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        MirogaUtilitiesDB.weeklyReminder = MirogaUtilitiesDB.weeklyReminder or {}
        wg.db = MirogaUtilitiesDB.weeklyReminder
        for key, value in pairs(wg.DEFAULTS) do
            if wg.db[key] == nil then wg.db[key] = value end
        end
        wg.db.winterChars = wg.db.winterChars or {}
        wg.db.saberGain = wg.db.saberGain or {}
        wg.db.saberDaily = wg.db.saberDaily or {}
        wg.db.repCount = wg.db.repCount or {}
        MirogaUtilitiesDB.wintersaber = nil   -- the old Wintersaber rep module (1.56)
        if GetQuestLogQuestText then hooksecurefunc("GetQuestLogQuestText", QueueEUI) end
        wg.HookBlizzard()
        wg.HookTooltip()
        if wg.blizzHooked then self:UnregisterEvent("ADDON_LOADED") end
        for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN",
            "QUEST_DETAIL", "PLAYER_LEVEL_UP", "ENCOUNTER_END", "UPDATE_FACTION",
            "GOSSIP_SHOW", "GOSSIP_CLOSED", "QUEST_GREETING", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED" }) do
            self:RegisterEvent(ev)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        wg.HookBlizzard()
        if a then   -- isInitialLogin: one chat line, a few seconds in (after the login spam)
            C_Timer.After(6, function()
                local line = wg.ChatLine()
                if line then DEFAULT_CHAT_FRAME:AddMessage(line) end
            end)
        end
        if not wg.charKey then
            wg.charKey = UnitGUID("player")
            AtReset()
        end
        if pending and not IsInInstance() then wg.ClearLoot() end
        RepSnapshot()
        Soon()
    elseif event == "ENCOUNTER_END" then
        if e == 1 then wg.BossDied(a, b) end
    elseif event == "BAG_UPDATE_DELAYED" then
        if pending and Count(pending.id) > 0 then wg.ClearLoot() end
    elseif event == "UPDATE_FACTION" then
        wg.RepFaction()
    elseif event == "GOSSIP_SHOW" then
        wg.AutoGossip()
    elseif event == "QUEST_GREETING" then
        wg.AutoGreeting()
    elseif event == "QUEST_PROGRESS" or event == "QUEST_COMPLETE" or event == "GOSSIP_CLOSED" or event == "QUEST_FINISHED" then
        wg.AutoQuestEvent(event)
    elseif event == "QUEST_DETAIL" then
        Remember(GetQuestID and GetQuestID())
        wg.AutoQuestEvent(event)
    elseif event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        local id = event == "QUEST_ACCEPTED" and (b or a) or a
        if id == wg.WINTER_QUEST and wg.charKey then wg.db.winterChars[wg.charKey] = true end
        if event == "QUEST_TURNED_IN" then wg.RepTurnIn(id) end
        Remember(id)
        Soon()
    else
        Soon()
    end
end)
