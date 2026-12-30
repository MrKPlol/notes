-- One button for Layer Anarchy: click once and it keeps asking until the game
-- has really moved you. Combat alone does not stop a move (12-30 14:00:32: moved in
-- a fight), but at times the game refuses for a while and pulls the host over to you
-- instead; asking again does not make that longer (12-30 11:00:52-11:01:42). Layer
-- Anarchy gives up on the first refusal, this module goes on.
-- Layer Anarchy keeps its code to itself. What this uses from outside: its key
-- binding function LayerAnarchy_Swap() (starts a swap, or stops the running one)
-- and its saved log, which it writes line by line while playing.
local root = select(2, ...)
local lr = {}
root.LayerRetry = lr

lr.DEFAULTS = { size = 42, lock = 60 }
local TICK, GIVE_UP = 0.5, 600
local AGAIN, REFUSED_STEP, KEY_WAIT = 8, 2, 4 -- seconds: to the next try, the same per refusal in a row, for a key press
local SAME_FOR, UNKNOWN_FOR, APART_FOR = 3, 15, 15 -- how long to stay in a host's group without a move, after Layer Anarchy's own wait
local PULLED_AFTER, PULLED_FOR = 2, 1 -- a move comes 0.6-1.2 s after joining; a host on your layer by then won't move you
local LEAVE_AFTER, SETTLE, LATE = 3, 12, 10
local LOCK_MIN, LOCK_MAX = 10, 180
local ZONE_CAP, HOUR, LOG_KEEP = 10, 3600, 150
local COLORS = { green = { 0.1, 0.9, 0.2 }, yellow = { 1, 0.8, 0 }, red = { 1, 0.1, 0.1 } }
local ZOOM, HEIGHT = 0.04, 0.84 -- as the weapon swap button

local function db() return root.DB("MirogaUtilitiesDB", "layerRetry", lr.DEFAULTS) end
lr.db = db

local run -- the running search: started, nextTry, asked, held, heldAt, sameAt, movedAt, refusedAt
local fight, fightAt, pvpSeen, pvpEnd, leftAt
local leaveParty -- the game's own function, once ours stands in front of it

local function True(v) return not issecretvalue(v) and v == true end

local function Note(...)
    local log = db().log or {}
    db().log = log
    log[#log + 1] = date("%m-%d %H:%M:%S ") .. table.concat({ ... }, " ")
    if #log > LOG_KEEP then table.remove(log, 1) end
end

-- for the log: what the game could hold against a move right now
local function State()
    local now = GetTime()
    return (fight and ("fight %ds%s"):format(now - (fightAt or now), pvpSeen and " pvp" or "") or "no fight")
        .. (pvpEnd and (", %ds after pvp"):format(now - pvpEnd) or "")
end

-- ---------------------------------------------------------------------------
-- Layer Anarchy from outside

local function Loaded() return type(LayerAnarchy_Swap) == "function" and type(LayerAnarchyDB) == "table" end

-- its log is a ring: logAt is the place of the next line; back 0 = the newest line
local function Line(back)
    local log = LayerAnarchyDB.log
    if type(log) ~= "table" or #log == 0 then return end
    local at = LayerAnarchyDB.logAt or #log + 1
    local i = at - 1 - back
    if i < 1 then i = i + #log end
    local line = i >= 1 and log[i]
    if line then return line:match("^%S+ (%S+) ?(.*)$") end
end

-- is a swap of its own running, and if not, how did the last one end
function lr.Asking()
    for back = 0, #(LayerAnarchyDB.log or {}) - 1 do
        local kind, rest = Line(back)
        if kind == "ask" then return true end
        if kind == "swap" then return false, rest:match("^%S+") end
        if kind == "login" then return false end
    end
    return false
end

local function Zone()
    local map = C_Map.GetBestMapForUnit("player")
    local info = map and not issecretvalue(map) and C_Map.GetMapInfo(map)
    while info and info.mapType > Enum.UIMapType.Zone and info.parentMapID > 0 do info = C_Map.GetMapInfo(info.parentMapID) end
    return info and info.mapID
end

-- the game moves you ten times a zone and hour; counted from Layer Anarchy's own list
-- returns the moves used here and the seconds until they are free again
function lr.Moves()
    local char = LayerAnarchyDB.chars and LayerAnarchyDB.chars[UnitGUID("player")]
    local zone, start, n = Zone(), nil, 0
    for _, m in ipairs(char and char.moves or {}) do
        if m.zone == zone then
            if not start or m.at >= start + HOUR then start, n = m.at, 0 end
            n = n + 1
        end
    end
    local left = start and start + HOUR - time() or 0
    if left <= 0 then return 0, 0 end
    return n, left
end
function lr.Capped() return lr.Moves() >= ZONE_CAP end

-- the host against you: "apart" on another layer, "same" on yours, "unknown" not readable yet
function lr.HostState()
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists(unit) and UnitIsGroupLeader(unit) then
            local reason = UnitPhaseReason(unit)
            if issecretvalue(reason) then return "unknown" end
            return reason == Enum.PhaseReason.Sharding and "apart" or reason == nil and "same" or "unknown"
        end
    end
    return "unknown"
end

-- Layer Anarchy leaves the host's group when no move came. Its log line right
-- before the call says so. Stay if the host is still on another layer: then the
-- game may yet move you. A host on your own layer can't take you anywhere.
local function KeepGroup()
    if not run or run.held or run.movedAt then return false end
    local kind, why = Line(0)
    if kind ~= "leave" or not why:find("^verdict") then return false end
    local _, verdict = Line(1)
    local state = lr.HostState()
    Note("verdict", tostring(verdict), "host", state)
    if state == "same" or (verdict or ""):find("^other zone") then return false end
    run.held, run.heldAt, run.sameAt = true, GetTime(), nil
    run.asked = nil
    return true
end

local function TakeOverLeaving()
    if leaveParty then return end
    leaveParty = C_PartyInfo.LeaveParty
    C_PartyInfo.LeaveParty = function(...)
        if KeepGroup() then return end
        return leaveParty(...)
    end
end

-- ---------------------------------------------------------------------------
-- the search

local Paint, catcher

local function Again(wait)
    run.nextTry = GetTime() + (wait or AGAIN)
    run.asked, run.held = nil, nil
end

-- quick at first; slower later, as every refusal costs a host its layer
local function Refused()
    run.refusals, run.refusedAt = (run.refusals or 0) + 1, GetTime()
    return math.min(AGAIN, REFUSED_STEP * run.refusals)
end

local function LeaveHost(why)
    Note("leave", why)
    run.held = nil
    leaveParty()
end

local function End(text)
    run = nil
    if catcher then catcher:Hide() end
    if text then root.Say("Layer: " .. text) end
    Paint()
end

local function Try()
    if catcher then catcher:Hide() end
    LayerAnarchy_Swap()
    -- after a refusal Layer Anarchy asks "again?" first; the second call is the yes
    if not lr.Asking() then LayerAnarchy_Swap() end
    if not lr.Asking() then return false end
    run.asked = true
    Note("ask", State())
    return true
end

function lr.Stop()
    local held, asking = run.held, lr.Asking()
    End("stopped.")
    if asking then LayerAnarchy_Swap() end
    if held then leaveParty() end
end

function lr.Click()
    if run and run.movedAt then
        -- moved already, only the host's group is still open: the next search starts once it is left
        if IsInGroup() then run.again = not run.again; return Paint() end
        run = nil
    end
    if run then return lr.Stop() end
    if not Loaded() then return root.Say("Layer: Layer Anarchy is not loaded.") end
    if IsInInstance() then return root.Say("Layer: not in an instance.") end
    if lr.Capped() then return root.Say("Layer: 10 swaps used in this zone, the game allows no more for now.") end
    TakeOverLeaving()
    run, leftAt = { started = GetTime(), nextTry = 0 }, nil
    if lr.Asking() then run.asked = true
    elseif not Try() then return End(IsInGroup() and "leave your group first." or "Layer Anarchy can't swap right now.") end
    Paint()
end

local function InHostGroup(now)
    local state = lr.HostState()
    -- Layer Anarchy may go on asking others; nobody can invite you from here
    if lr.Asking() then LayerAnarchy_Swap() end
    -- a move the game has announced can be taken at once, though not in combat
    if not fight and GetEvictionTimeRemaining() > 0 and now - (run.confirmed or 0) > 5 then
        run.confirmed = now
        Note("confirm")
        C_PlayerInteractionManager.ShardTransferConfirm()
    end
    run.sameAt = state == "same" and (run.sameAt or now) or nil
    local waited = now - run.heldAt
    if run.sameAt and now - run.sameAt >= SAME_FOR then LeaveHost("host on your layer"); Again(Refused())
    elseif waited >= (state == "unknown" and UNKNOWN_FOR or APART_FOR) then LeaveHost("no move, host " .. state); Again() end
end

local function Moved(now)
    if run.movedAt then -- a second move right after: the game put you back
        Note("moved back")
        run.movedAt, run.over = nil, nil
        return Again()
    end
    run.movedAt = now
    local took = pvpEnd and now - pvpEnd
    Note("moved", State())
    if not took or fight or took > LOCK_MAX then return end
    -- refused before and moved now: that is the length. Moved at once: it is shorter than thought.
    local d = db()
    if (run.refusedAt and run.refusedAt > pvpEnd) or took < d.lock then
        d.lock = math.min(LOCK_MAX, math.max(LOCK_MIN, math.ceil(took)))
    end
end

-- The host was pulled over to you: Layer Anarchy would look at it a second later and
-- end its search. Leave first, then it goes on with the next host by itself.
local function LeavePulled(now)
    if not (run.joinedAt and IsInGroup()) then return end
    local host = LayerAnarchyDB.chars and LayerAnarchyDB.chars[UnitGUID("player")]
    host = host and host.swapHost -- set as its host's group is joined: any other group is yours
    if not host or host.at < run.joinedTime - 1 then return end
    run.sameAt = lr.HostState() == "same" and (run.sameAt or now) or nil
    if run.sameAt and now - run.sameAt >= PULLED_FOR and now - run.joinedAt >= PULLED_AFTER then
        run.joinedAt, run.sameAt = nil, nil
        Refused()
        LeaveHost("host pulled to you, " .. State())
    end
end

function lr.Search(now)
    if run.movedAt then
        -- a swap started in Layer Anarchy's own window is not ours to judge
        if not lr.Asking() then run.over = true elseif run.over then return End() end
        if run.held and now - run.movedAt >= LEAVE_AFTER then LeaveHost("moved") end
        if run.again then
            if not IsInGroup() then run, leftAt = { started = now, nextTry = now }, nil
            elseif now - run.movedAt >= 2 * LEAVE_AFTER then LeaveHost("next swap") end
        elseif now - run.movedAt >= SETTLE then End("moved.") end
        return
    end
    if now - run.started > GIVE_UP then
        lr.Stop()
        return
    end
    if run.held then
        if IsInGroup() then return InHostGroup(now) end
        Note("group gone")
        return Again(2)
    end
    if run.asked then
        local asking, result = lr.Asking()
        if asking then return LeavePulled(now) end
        if result == "moved" then return Moved(now) end
        if result == "stopped" then return End("stopped.") end -- with Layer Anarchy's own button
        Note("result", tostring(result), State())
        run.dry = result == "timeout"
        return Again(result == "refused" and Refused() or nil)
    end
    if now < run.nextTry then return end
    if IsInInstance() then return End("stopped, you are in an instance.") end
    if lr.Capped() then return End("stopped, 10 swaps used in this zone.") end
    -- the game allows the player search only inside a key press: the next key you
    -- press anyway starts it. Without one, only hosts already known are asked.
    if catcher and now < run.nextTry + KEY_WAIT then return catcher:Show() end
    if not Try() then Again() end -- in a group of your own it waits until that is over
end

-- Layer Anarchy leaves invites to you unless told otherwise. A search started with
-- this button takes them: only a host's, so from another layer and not from people
-- you know. Runs after Layer Anarchy, which has closed the window of any it refused.
local function TakeInvite(crossShard, guid)
    if not (run and run.asked) or run.movedAt or IsInGroup() or not True(crossShard) or issecretvalue(guid) then return end
    if C_FriendList.IsFriend(guid) or IsGuildMember(guid) or C_BattleNet.GetGameAccountInfoByGUID(guid) then return end
    -- LayerSwap hosts bar you for a day if you join dead; with Gamepad UI an addon closing the window breaks the controller
    if UnitIsDeadOrGhost("player") or InputUtil.IsGamepadUIEnabled() then return end
    if not StaticPopup_FindVisible("PARTY_INVITE") then return end
    Note("invite taken", State())
    run.took = true
    AcceptGroup()
end

-- the window goes once you are in: had the game not let the addon accept, it is still there to click
local function Joined()
    run.joinedAt, run.joinedTime, run.sameAt = GetTime(), time(), nil
    Note("joined, host", lr.HostState())
    local dialog = run.took and StaticPopup_FindVisible("PARTY_INVITE")
    run.took = nil
    if not dialog then return end
    dialog.inviteAccepted = 1 -- else closing it declines
    StaticPopup_Hide("PARTY_INVITE")
end

-- ---------------------------------------------------------------------------
-- can you swap: red only where it is impossible. In a fight and after PvP it may take
-- several hosts; how long is a guess, the game tells addons nothing

function lr.Status(now)
    if not Loaded() then return "red", nil, "Layer Anarchy is not loaded." end
    if IsInInstance() then return "red", nil, "Not in an instance." end
    if lr.Capped() then return "red", nil, "10 swaps used in this zone." end
    -- as the leader you may just be hosting for Layer Anarchy, which lets go of its guests for a swap
    if IsInGroup() and not run and not UnitIsGroupLeader("player") then return "red", nil, "You are in a group." end
    if fight then return "yellow", nil, "In combat: possible, may take several hosts." end
    local left = pvpEnd and pvpEnd + db().lock - now or 0
    if left > 0 then return "yellow", math.ceil(left), "After PvP it may take several hosts (estimate)." end
    return "green", nil, "Ready."
end

local function EnemyPlayer(unit)
    return UnitExists(unit) and True(UnitIsPlayer(unit)) and True(UnitCanAttack("player", unit)) and True(UnitAffectingCombat(unit))
end

local function LookForPvP()
    if EnemyPlayer("target") then pvpSeen = true return end
    for i = 1, 40 do
        if EnemyPlayer("nameplate" .. i) then pvpSeen = true return end
    end
end

-- ---------------------------------------------------------------------------
-- the button

local button = CreateFrame("Button", "MirogaLayerRetry", UIParent, "BackdropTemplate")
button:SetFrameStrata("HIGH") -- in front of the cooldown bars
button:SetClampedToScreen(true)
button:SetMovable(true)
button:RegisterForClicks("LeftButtonUp")
button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
button:SetBackdropColor(0, 0, 0, 0.8)
button:SetBackdropBorderColor(0, 0, 0, 1)
if root.UI and root.UI.Crisp then root.UI.Crisp(button) end -- the thin black edge of the weapon swap button
button:Hide()

local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetPoint("TOPLEFT", 1, -1)
icon:SetPoint("BOTTOMRIGHT", -1, 1)
local SWIRL = "Interface\\Icons\\Spell_Frost_Stun"
icon:SetTexture(SWIRL)
icon:SetDesaturated(true) -- the state colors it
local half = (1 - 2 * ZOOM) * HEIGHT / 2
icon:SetTexCoord(ZOOM, 1 - ZOOM, 0.5 - half, 0.5 + half)
local glow = button:CreateTexture(nil, "OVERLAY")
glow:SetAllPoints(icon)
glow:SetTexture(SWIRL)
glow:SetDesaturated(true)
glow:SetTexCoord(icon:GetTexCoord())
glow:SetBlendMode("ADD")
local label = button:CreateFontString(nil, "OVERLAY")
label:SetPoint("BOTTOMRIGHT", 0, 2)
local count = button:CreateFontString(nil, "OVERLAY")
count:SetPoint("TOP", button, "BOTTOM", 0, -2)

local beat = false
Paint = function()
    local color, left = lr.Status(GetTime())
    local c = COLORS[color]
    icon:SetVertexColor(c[1], c[2], c[3])
    local searching = run ~= nil and (not run.movedAt or run.again)
    beat = searching and not beat
    -- searching: it pulses; out of hosts: it flashes
    glow:SetVertexColor(c[1], c[2], c[3], beat and (run.dry and 1 or 0.6) or 0)
    label:SetText(left or searching and "..." or "")
    count:SetText(Loaded() and lr.Moves() .. "/" .. ZONE_CAP or "")
end

function lr.Apply()
    local d, scale = db(), button:GetEffectiveScale()
    button:SetSize(PixelUtil.GetNearestPixelSize(d.size, scale), PixelUtil.GetNearestPixelSize(d.size * HEIGHT, scale))
    local font = type(EllesmereUI) == "table" and EllesmereUI.GetFontPath and EllesmereUI.GetFontPath("cdm")
    label:SetFont(font or root.UI and root.UI.FONT or STANDARD_TEXT_FONT, math.floor(d.size * 0.36), "OUTLINE")
    count:SetFont(label:GetFont())
    button:ClearAllPoints()
    if d.pos then button:SetPoint(d.pos[1], UIParent, d.pos[2], d.pos[3], d.pos[4])
    else button:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    button:Show()
    Paint()
end

function lr.SetSize(v) db().size = v; lr.Apply() end
function lr.ResetPosition() db().pos = nil; lr.Apply() end

button:SetScript("OnClick", function() lr.Click() end)
button:SetScript("OnEnter", function(self)
    local _, left, text = lr.Status(GetTime())
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Layer swap")
    GameTooltip:AddLine(text .. (left and " " .. left .. "s" or ""), 1, 1, 1)
    if Loaded() then
        local used, free = lr.Moves()
        GameTooltip:AddLine(used .. " of " .. ZONE_CAP .. " swaps used in this zone" .. (used > 0 and ", free again in " .. math.ceil(free / 60) .. " min" or ""), 1, 1, 1)
    end
    GameTooltip:AddLine(run and not run.movedAt and "Searching until you are moved. Click to stop." or "Click once: it tries until you are moved.", 1, 1, 1)
    if run and run.dry then GameTooltip:AddLine("No host answered. It keeps trying.", 1, 0.8, 0) end
    GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

local mover = CreateFrame("Frame", nil, button)
mover:SetAllPoints()
mover:EnableMouse(true)
mover:RegisterForDrag("LeftButton")
local tint = mover:CreateTexture(nil, "OVERLAY")
tint:SetAllPoints()
tint:SetColorTexture(root.ACCENT[1], root.ACCENT[2], root.ACCENT[3], 0.45)
mover:Hide()

local moving
local function StopMove()
    if not moving then return end
    moving = nil
    button:StopMovingOrSizing()
    local point, _, rel, x, y = button:GetPoint()
    db().pos = { point, rel, x, y }
end
mover:SetScript("OnDragStart", function() moving = true; button:StartMoving() end)
mover:SetScript("OnDragStop", StopMove)
mover:SetScript("OnHide", StopMove)

-- hears the next key without taking it away from the game; made out of combat,
-- where the game allows that, and shown only while a try is due
local function MakeCatcher()
    if catcher or InCombatLockdown() then return end
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    f:SetPropagateKeyboardInput(true)
    if not f:GetPropagateKeyboardInput() then return end -- it would swallow your keys
    f:EnableKeyboard(true)
    f:SetScript("OnKeyDown", function(self)
        self:Hide()
        if run and not run.asked and not run.held and not run.movedAt and not Try() then Again() end
    end)
    catcher = f
end

-- ---------------------------------------------------------------------------

function lr.Tick()
    if fight and not pvpSeen then LookForPvP() end
    if run then lr.Search(GetTime()) end
    Paint()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg, ...)
    if event == "ADDON_LOADED" then
        if arg ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("LayerRetry", self) then return end
        for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_LEFT", "GROUP_JOINED", "SHARD_TRANSFER", "SHARD_TRANSFER_IMMINENT", "SHARD_TRANSFER_CANCELLED", "PARTY_INVITE_REQUEST" }) do
            self:RegisterEvent(e)
        end
        EventRegistry:RegisterCallback("EditMode.Enter", function() mover:Show() end, lr)
        EventRegistry:RegisterCallback("EditMode.Exit", function() mover:Hide() end, lr)
    elseif event == "PLAYER_LOGIN" then
        if not Loaded() then return end -- no Layer Anarchy, no button
        fight = InCombatLockdown()
        MakeCatcher()
        local d = db()
        if not d.centered then d.centered, d.pos = true, nil end -- once: from behind the bars to the middle
        lr.Apply()
        C_Timer.NewTicker(TICK, lr.Tick)
    elseif event == "PLAYER_REGEN_DISABLED" then
        fight, fightAt, pvpSeen = true, GetTime(), false
        mover:Hide()
    elseif event == "PLAYER_REGEN_ENABLED" then
        fight = false
        if pvpSeen then pvpEnd = GetTime() end
        if Loaded() then MakeCatcher() end
    elseif event == "PARTY_INVITE_REQUEST" then
        if not run then return end
        local crossShard, _, guid = select(5, ...)
        C_Timer.After(0, function() TakeInvite(crossShard, guid) end)
    elseif event == "GROUP_JOINED" then
        if run and run.asked and not run.movedAt then Joined() end
    elseif event == "SHARD_TRANSFER_IMMINENT" or event == "SHARD_TRANSFER_CANCELLED" then
        Note(event, tostring(GetEvictionTimeRemaining()), State())
    elseif event == "GROUP_LEFT" then
        leftAt = GetTime()
    elseif event == "SHARD_TRANSFER" and run then
        local now = GetTime()
        -- alone and long out of the host's group: a zone border or a world refresh, not the swap
        if IsInGroup() or run.movedAt or (leftAt and now - leftAt <= LATE) then Moved(now) end
    end
end)
