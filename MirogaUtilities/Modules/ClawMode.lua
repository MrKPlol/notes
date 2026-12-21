-- Claw mode: Forever's Gamepad interface on (MSI Claw) -> EllesmereUI profile
-- "MSI Claw" at a handheld UI scale; Gamepad interface off -> the desktop
-- profiles, class assignments and UI scale come back exactly as they were.
--
-- First time on the gamepad the "MSI Claw" profile is made as a copy of the
-- desktop profile (EUI's own Save as Profile), then made handheld-ready:
--   * things anchored to a screen edge keep their place on screen at the
--     bigger scale (their offsets shrink by desktop scale / Claw scale)
--   * EUI's keyboard bars and cast bars hide while the gamepad is on
--     (Blizzard's gamepad crossbars and cast bar take over)
--   * every class keeps its own Cooldown Manager spells (the copy carries
--     only the source profile's, so the others come from their own profile)
-- BigWigs and Details get their own "MSI Claw" profile per character too.
-- The desktop profiles are never written. Nothing happens in combat.
local _, root = ...
local cm = {}
root.ClawMode = cm

cm.NAME = "MSI Claw"
cm.SCALE = 0.9 -- 7" at arm's length; 1.0 left too little room (tested on the Claw 20.12.)

-- retail spec ids (EUI's Cooldown Manager store keys) by class
local SPEC_CLASS = {
    [62] = "MAGE", [63] = "MAGE", [64] = "MAGE", [65] = "PALADIN", [66] = "PALADIN", [70] = "PALADIN",
    [71] = "WARRIOR", [72] = "WARRIOR", [73] = "WARRIOR", [102] = "DRUID", [103] = "DRUID", [104] = "DRUID",
    [105] = "DRUID", [253] = "HUNTER", [254] = "HUNTER", [255] = "HUNTER", [256] = "PRIEST", [257] = "PRIEST",
    [258] = "PRIEST", [259] = "ROGUE", [260] = "ROGUE", [261] = "ROGUE", [262] = "SHAMAN", [263] = "SHAMAN",
    [264] = "SHAMAN", [265] = "WARLOCK", [266] = "WARLOCK", [267] = "WARLOCK",
}

-- account-wide (EUI's profiles are account-wide too)
local function db()
    if type(MirogaClawDB) ~= "table" then MirogaClawDB = {} end
    return MirogaClawDB
end

local function Copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = Copy(v) end
    return o
end

local function Ready()
    local E, D = EllesmereUI, EllesmereUIDB
    return type(E) == "table" and type(D) == "table" and type(D.profiles) == "table"
        and type(E.SwitchProfile) == "function" and type(E.SaveCurrentAsProfile) == "function"
        and type(E.PadModeOn) == "function" and type(E.PP) == "table" and type(E.PP.SetUIScale) == "function"
end

local function IsScreen(s) return type(s) == "string" and s:match("^SCREEN_") ~= nil end

-- anchors on a screen edge: same place on screen after the scale grows by 1/k
function cm.ScaleEdges(t, k, seen)
    seen = seen or {}
    if seen[t] then return end
    seen[t] = true
    local onScreen, edge = IsScreen(t.target), IsScreen(t.key)
    for key, v in pairs(t) do
        if type(v) == "table" then
            cm.ScaleEdges(v, k, seen)
        elseif type(v) == "number" then
            if onScreen and (key == "offsetX" or key == "offsetY" or key == "edgeOffX" or key == "edgeOffY") then
                t[key] = v * k
            elseif edge and key == "offset" then
                t[key] = v * k
            end
        end
    end
end

-- each class's Cooldown Manager spells from the profile it uses on the desktop
function cm.MergeCDM(D, deskSpec, source)
    local sa = D.spellAssignments
    local ids = EllesmereUI.FOREVER_CLASS_SPEC
    if not (type(sa) == "table" and type(sa.profiles) == "table" and type(ids) == "table" and type(deskSpec) == "table") then return end
    local claw = sa.profiles[cm.NAME]
    if type(claw) ~= "table" then return end
    claw.specProfiles = claw.specProfiles or {}
    for spec, class in pairs(SPEC_CLASS) do
        local prof = deskSpec[ids[class]]
        local from = prof and prof ~= source and sa.profiles[prof]
        local bucket = type(from) == "table" and type(from.specProfiles) == "table" and from.specProfiles[spec]
        if bucket then claw.specProfiles[spec] = Copy(bucket) end
    end
end

-- the copy, made handheld-ready (k = desktop scale / Claw scale)
function cm.Prepare(p, k)
    cm.ScaleEdges(p, k)
    local a = p.addons or {}
    local uf, ab, rb = a.EllesmereUIUnitFrames, a.EllesmereUIActionBars, a.EllesmereUIResourceBars
    if type(uf) == "table" and type(uf.positions) == "table" then
        for _, pos in pairs(uf.positions) do
            if type(pos) == "table" then
                if type(pos.x) == "number" then pos.x = pos.x * k end
                if type(pos.y) == "number" then pos.y = pos.y * k end
            end
        end
    end
    if type(ab) == "table" and type(ab.bars) == "table" then
        for _, b in pairs(ab.bars) do if type(b) == "table" then b.gamepadHideBar = true end end
    end
    if type(uf) == "table" and type(uf.player) == "table" then uf.player.castbarGamepadHide = true end
    if type(rb) == "table" and type(rb.castBar) == "table" then rb.castBar.gamepadHide = true end
end

local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end

-- BigWigs and Details keep their profile per character: each one gets
-- "MSI Claw" (a copy of its own the first time) and its old one back later
local function BW()
    local l = _G.BigWigsLoader
    local x = type(l) == "table" and l.db
    return type(x) == "table" and type(x.SetProfile) == "function" and type(x.CopyProfile) == "function" and x or nil
end
local function DT()
    local x = _G.Details
    return type(x) == "table" and type(x.ApplyProfile) == "function" and type(x.SaveProfile) == "function"
        and type(x.GetCurrentProfileName) == "function" and type(x.GetProfile) == "function" and x or nil
end

function cm.SideOn()
    local d = db()
    d.side = d.side or {}
    local me = d.side[CharKey()] or {}
    d.side[CharKey()] = me
    local bw = BW()
    if bw then
        local cur = bw:GetCurrentProfile()
        if cur ~= cm.NAME then
            local exists = type(bw.sv) == "table" and type(bw.sv.profiles) == "table" and bw.sv.profiles[cm.NAME] ~= nil
            me.bigwigs = cur
            bw:SetProfile(cm.NAME)
            if not exists then bw:CopyProfile(cur, true) end
        end
    end
    local dt = DT()
    if dt then
        local cur = dt:GetCurrentProfileName()
        if cur ~= cm.NAME then
            me.details = cur
            if not dt:GetProfile(cm.NAME) then dt:SaveProfile(cm.NAME) end
            dt:ApplyProfile(cm.NAME)
        end
    end
end

function cm.SideOff()
    local d = db()
    local me = d.side and d.side[CharKey()]
    if not me then return false end
    local bw, dt = BW(), DT()
    if bw and me.bigwigs then bw:SetProfile(me.bigwigs) end
    if dt and me.details then dt:ApplyProfile(me.details) end
    d.side[CharKey()] = nil
    return true
end

-- the handheld layout on top of the copy (EUI units, ~1.4 px each on the Claw):
-- chat smaller, fading and up in the free left middle, player/target above the
-- gamepad crossbar beside the character to the middle so they clear the
-- chat, quest list half as tall. Absolute values: safe to apply again.
cm.LAYOUT_VER = 3
function cm.Layout(p)
    local a = p.addons or {}
    local chat = type(a.EllesmereUIChat) == "table" and a.EllesmereUIChat.chat
    if type(chat) == "table" then
        chat.chatSize = type(chat.chatSize) == "table" and chat.chatSize or {}
        chat.chatSize.w, chat.chatSize.h = 260, 140
        chat.idleFadeEnabled, chat.idleFadeDelay = true, 8
        local pos = type(chat.chatPosition) == "table" and chat.chatPosition
        if pos and pos.point == "BOTTOMLEFT" then pos.y = 470 end
    end
    local qt = type(a.EllesmereUIQuestTracker) == "table" and a.EllesmereUIQuestTracker.questTracker
    if type(qt) == "table" then qt.height, qt.customMaxHeight = 330, 330 end
    local spec = type(p.specUnlockOverrides) == "table" and p.specUnlockOverrides.baselineLayout
    for _, layout in ipairs({ p.unlockLayout, spec }) do
        local an = type(layout) == "table" and layout.anchors
        if type(an) == "table" then
            for unit, x in pairs({ player = -250, target = 250 }) do
                local q = an[unit]
                if type(q) == "table" and q.target == "CDM_cooldowns" then q.offsetX, q.offsetY = x, 230 end
            end
        end
    end
end

-- measuring instead of guessing: on the Claw profile, a few seconds after login,
-- every visible named frame's place in screen pixels goes to MirogaClawDB.probe
function cm.Probe()
    local d = db()
    local sw, sh = GetPhysicalScreenSize()
    local out = { screen = { sw, sh }, ui = UIParent:GetEffectiveScale(), scale = EllesmereUIDB and EllesmereUIDB.ppUIScale, frames = {} }
    local f0 = EnumerateFrames()
    while f0 do
        local ok, name, vis = pcall(function() return f0:GetName(), f0:IsVisible() end)
        if ok and name and vis and not name:match("^DropDown") then
            local ok2, l, b, w, h = pcall(f0.GetRect, f0)
            if ok2 and l and w and w >= 16 and h >= 8 then
                local s = f0:GetEffectiveScale()
                local px = sw / (GetScreenWidth() * UIParent:GetEffectiveScale()) -- UI units -> physical pixels
                out.frames[name] = string.format("%d,%d,%d,%d", l * s * px, sh - (b + h) * s * px, w * s * px, h * s * px)
            end
        end
        f0 = EnumerateFrames(f0)
    end
    d.probe = out
end

local waiting -- combat: the last wish runs when combat ends
local f = CreateFrame("Frame")

-- gamepad on: Claw profile everywhere; returns true when switched
function cm.On()
    if not Ready() then return false end
    if InCombatLockdown() then waiting = "on"; f:RegisterEvent("PLAYER_REGEN_ENABLED"); return false end
    local E, D, d = EllesmereUI, EllesmereUIDB, db()
    if not d.desktop then
        d.desktop = { active = D.activeProfile, spec = Copy(D.specProfiles) or {}, scale = D.ppUIScale, auto = D.ppUIScaleAuto }
    end
    local ids = E.FOREVER_CLASS_SPEC
    local created = D.profiles[cm.NAME] == nil
    local source = d.desktop.active
    if not (source and D.profiles[source] and source ~= cm.NAME) then source = nil end
    if created then
        source = D.activeProfile or "Default"
        E.SaveCurrentAsProfile(cm.NAME) -- copies and switches to it
        if not D.profiles[cm.NAME] then return false end
    end
    -- EUI keeps what is live: edit the Claw profile only while the desktop one is
    -- live, then switch to it so the edits are what gets drawn (and saved)
    if (created or d.layout ~= cm.LAYOUT_VER) and source then
        if D.activeProfile == cm.NAME then E.SwitchProfile(source) end
        local p = D.profiles[cm.NAME]
        if created then
            local desk = tonumber(d.desktop.scale) or (UIParent and UIParent:GetScale()) or cm.SCALE
            cm.Prepare(p, desk / cm.SCALE)
            cm.MergeCDM(D, d.desktop.spec, source)
        end
        cm.Layout(p)
        d.layout = cm.LAYOUT_VER
    end
    -- every class, so EUI's own login resolve keeps the Claw profile
    D.specProfiles = D.specProfiles or {}
    if type(ids) == "table" then for _, id in pairs(ids) do D.specProfiles[id] = cm.NAME end end
    if D.activeProfile ~= cm.NAME then E.SwitchProfile(cm.NAME) end
    D.ppUIScaleAuto = false -- auto would put the screen's pixel scale back at login
    E.PP.SetUIScale(tonumber(d.scale) or cm.SCALE)
    cm.SideOn()
    return true
end

-- gamepad off: the desktop exactly as it was; returns true when switched back
function cm.Off()
    local d = db()
    if not Ready() then return false end
    if InCombatLockdown() then
        if d.desktop or (d.side and d.side[CharKey()]) then waiting = "off"; f:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return false
    end
    local side = cm.SideOff() -- every character on its own, also after the account part is back
    if not d.desktop then return side end
    local E, D, desk = EllesmereUI, EllesmereUIDB, d.desktop
    if D.activeProfile == cm.NAME then d.scale = D.ppUIScale end -- the Claw keeps what you tuned there
    D.specProfiles = Copy(desk.spec) or {}
    local ids = E.FOREVER_CLASS_SPEC
    local mine = type(ids) == "table" and ids[select(2, UnitClass("player")) or ""]
    local target = mine and D.specProfiles[mine] or desk.active
    if not (target and D.profiles[target]) then target = desk.active end
    if target and D.profiles[target] and D.activeProfile ~= target then E.SwitchProfile(target) end
    if type(desk.scale) == "number" then E.PP.SetUIScale(desk.scale) end
    D.ppUIScaleAuto = desk.auto
    d.desktop = nil
    return true
end

function cm.Active() return db().desktop ~= nil end

local function Follow(padOn) if padOn then cm.On() else cm.Off() end end

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        if root.Off("ClawMode", self) then return end
        C_Timer.After(1, function()
            if not Ready() then return end
            f:RegisterEvent("PLAYER_LOGOUT") -- also on /reload: the probe of the final layout is saved
            EllesmereUI.WatchPad(cm, Follow)
            Follow(EllesmereUI.PadModeOn())
            C_Timer.After(8, function()
                if EllesmereUIDB.activeProfile == cm.NAME and not InCombatLockdown() then pcall(cm.Probe) end
            end)
        end)
    elseif event == "PLAYER_LOGOUT" then
        if EllesmereUIDB and EllesmereUIDB.activeProfile == cm.NAME then pcall(cm.Probe) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        local w = waiting
        waiting = nil
        if w == "on" then cm.On() elseif w == "off" then cm.Off() end
    end
end)
