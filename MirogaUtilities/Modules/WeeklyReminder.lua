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

wg.DEFAULTS = { pickup = true, turnin = true, questLog = true, loot = true, winter = true, chat = true, pos = nil }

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

-- Wintersaber Trainers quests (Naowh Discovery data, Wowhead Forever): 50 rep
-- each, Intrusion from Neutral 1500, Giants from Honored. The real gain
-- (racial bonus, events) is measured at every turn-in and kept.
wg.SABER_FACTION = 589
wg.SABER = {
    { id = 4970, name = "Frostsaber Provisions", short = "Provisions", gain = 50 },
    { id = 5201, name = "Winterfall Intrusion", short = "Intrusion", gain = 50, min = 1500 },
    { id = 5981, name = "Rampaging Giants", short = "Giants", gain = 50, min = 9000 },
}
local SABER_BY_ID = {}
for _, q in ipairs(wg.SABER) do SABER_BY_ID[q.id] = q end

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

local function Standing()
    local d = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(wg.SABER_FACTION)
    if type(d) ~= "table" or type(d.currentStanding) ~= "number" then return nil end
    return d
end

local function SaberGain(q)
    local g = wg.db and wg.db.saberGain and wg.db.saberGain[q.id]
    return type(g) == "number" and g > 0 and g or q.gain
end

-- pure (tested): { need, next, quests = { { q, times, open, why } } } or nil at Exalted / unknown
function wg.SaberPlan(d, done, daily)
    if not d or (d.reaction or 0) >= 8 then return nil end
    local cur, nextAt = d.currentStanding, d.nextReactionThreshold
    if type(nextAt) ~= "number" or nextAt <= cur then return nil end
    local plan = { need = nextAt - cur, nextName = _G["FACTION_STANDING_LABEL" .. ((d.reaction or 4) + 1)] or "next standing", quests = {} }
    for _, q in ipairs(wg.SABER) do
        local e = { q = q, times = math.ceil(plan.need / SaberGain(q)), open = true }
        if q.min and cur < q.min then e.open, e.why = false, q.min >= 9000 and "from Honored" or ("from Neutral " .. q.min)
        elseif daily[q.id] and done[q.id] then e.open, e.why = false, "done today" end
        plan.quests[#plan.quests + 1] = e
    end
    return plan
end

local function CurrentPlan()
    if not wg.db then return nil end
    local done = {}
    for _, q in ipairs(wg.SABER) do done[q.id] = Done(q.id) end
    return wg.SaberPlan(Standing(), done, wg.db.saberDaily)
end

-- "23x to Friendly" for one quest, or nil
function wg.SaberCount(id, plan)
    plan = plan or CurrentPlan()
    if not plan then return nil end
    for _, e in ipairs(plan.quests) do
        if e.q.id == id and e.open then return ("%dx to %s"):format(e.times, plan.nextName) end
    end
end

-- any tooltip titled with a Wintersaber quest (quest log, tracker, a link):
-- how much rep to the next standing and how often each quest is still needed
local SABER_BY_NAME = {}
for _, q in ipairs(wg.SABER) do SABER_BY_NAME[q.name] = q end
local issecret = issecretvalue or function() return false end

function wg.SaberTooltip(tip, plan)
    if not (wg.db and wg.db.questLog) or tip.mirogaSaber then return false end
    local first = tip.GetName and _G[(tip:GetName() or "") .. "TextLeft1"]
    local title = first and first:GetText()
    if type(title) ~= "string" or issecret(title) or not SABER_BY_NAME[title] then return false end
    plan = plan or CurrentPlan()
    if not plan then return false end
    tip.mirogaSaber = true
    tip:AddLine(" ")
    tip:AddLine(("Wintersaber: %s in %s rep"):format(plan.nextName,
        BreakUpLargeNumbers and BreakUpLargeNumbers(plan.need) or plan.need), 0.6, 0.82, 1)
    for _, e in ipairs(plan.quests) do
        local this = e.q.name == title
        if e.open then
            tip:AddDoubleLine((this and "> " or "  ") .. e.q.short, ("%dx%s"):format(e.times,
                wg.db.saberDaily[e.q.id] and " (daily)" or ""), 1, 1, 1, 1, 0.82, 0)
        else
            tip:AddDoubleLine((this and "> " or "  ") .. e.q.short, e.why or "", 0.55, 0.56, 0.59, 0.55, 0.56, 0.59)
        end
    end
    tip:Show()
    return true
end

-- chat line after a turn-in (tested)
function wg.SaberChat(plan)
    if not plan then return nil end
    local parts = {}
    for _, e in ipairs(plan.quests) do
        if e.open then
            parts[#parts + 1] = ("%s |cff%s%dx|r%s"):format(e.q.short, GOLD_HEX, e.times, wg.db.saberDaily[e.q.id] and " (daily)" or "")
        elseif e.why == "done today" then
            parts[#parts + 1] = ("|cff%s%s done today|r"):format(DIM_HEX, e.q.short)
        end
    end
    return ("|cff9ad0ffWintersaber:|r %s in %s rep - %s"):format(plan.nextName,
        BreakUpLargeNumbers and BreakUpLargeNumbers(plan.need) or plan.need, table.concat(parts, ", "))
end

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

local function SetFont(fs, size)
    for _, path in ipairs(FONT_PATHS) do
        -- a missing font file throws in Forever (EUI dropped Expressway 27.11.)
        local ok, valid = pcall(fs.SetFont, fs, path, size, "OUTLINE")
        if ok and valid ~= false then return end
    end
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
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
    if SABER_BY_ID[id] then
        local fs, count = list[1], wg.SaberCount(id)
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
    GameTooltip:HookScript("OnShow", function(self) wg.SaberTooltip(self) end)
    GameTooltip:HookScript("OnTooltipCleared", function(self) self.mirogaSaber = nil end)
end

function wg.HookBlizzard()
    if wg.blizzHooked or not QuestInfo_Display then return end
    hooksecurefunc("QuestInfo_Display", Annotate)
    wg.blizzHooked = true
end

-- measuring a Wintersaber turn-in's gain, then one chat line
local saberLast, saberPending
local function SaberSnapshot()
    local d = Standing()
    if d then saberLast = d.currentStanding end
end

function wg.SaberTurnIn(id)
    if not SABER_BY_ID[id] then return end
    if Done(id) then wg.db.saberDaily[id] = true end
    saberPending = { id = id, at = GetTime() }
    wg.SaberFaction()   -- the change may already be in
    C_Timer.After(1, function()
        local line = wg.db.chat and wg.SaberChat(CurrentPlan())
        if line then DEFAULT_CHAT_FRAME:AddMessage(line) end
    end)
end

function wg.SaberFaction()
    local d = Standing()
    if not d then return end
    if saberPending and saberLast and d.currentStanding > saberLast and GetTime() - saberPending.at <= 5 then
        local delta = d.currentStanding - saberLast
        if delta < 1000 then wg.db.saberGain[saberPending.id] = delta end
        saberPending = nil
    end
    saberLast = d.currentStanding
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
        MirogaUtilitiesDB.wintersaber = nil   -- the old Wintersaber rep module (1.56)
        if GetQuestLogQuestText then hooksecurefunc("GetQuestLogQuestText", QueueEUI) end
        wg.HookBlizzard()
        wg.HookTooltip()
        if wg.blizzHooked then self:UnregisterEvent("ADDON_LOADED") end
        for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN",
            "QUEST_DETAIL", "PLAYER_LEVEL_UP", "ENCOUNTER_END", "UPDATE_FACTION" }) do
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
        SaberSnapshot()
        Soon()
    elseif event == "ENCOUNTER_END" then
        if e == 1 then wg.BossDied(a, b) end
    elseif event == "BAG_UPDATE_DELAYED" then
        if pending and Count(pending.id) > 0 then wg.ClearLoot() end
    elseif event == "UPDATE_FACTION" then
        wg.SaberFaction()
    elseif event == "QUEST_DETAIL" then
        Remember(GetQuestID and GetQuestID())
    elseif event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        local id = event == "QUEST_ACCEPTED" and (b or a) or a
        if id == wg.WINTER_QUEST and wg.charKey then wg.db.winterChars[wg.charKey] = true end
        if event == "QUEST_TURNED_IN" then wg.SaberTurnIn(id) end
        Remember(id)
        Soon()
    else
        Soon()
    end
end)
