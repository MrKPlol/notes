-- Claw mode: Forever's Gamepad interface on (MSI Claw) -> EllesmereUI profile
-- "MSI Claw"; Gamepad interface off -> the desktop profiles, class assignments
-- and UI scale come back exactly as they were.
--
-- The Claw (7", 1920x1080) and the desktop monitor (27", 1920x1080) have the
-- same pixel grid, so the desktop's UI scale draws the desktop layout 1:1.
-- First time on the gamepad the "MSI Claw" profile is made as a copy of the
-- desktop profile (EUI's own Save as Profile), then made handheld-ready:
--   * reading text 1.4x (chat, quest list, tooltips, quest/gossip windows):
--     at 315 PPI and ~36 cm, 12-unit text is ~8 arcmin, legible starts at 16
--   * the Cooldown Manager rows under the cooldowns move below Blizzard's
--     gamepad crossbar (656x202 units, it sits where they were)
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
cm.SCALE = 0.63 -- only without a saved desktop scale: the desktop's own scale is used
cm.READ = 1.4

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
        and type(E.RenameProfile) == "function"
        and type(E.PadModeOn) == "function" and type(E.WatchPad) == "function" and type(E.PP) == "table" and type(E.PP.SetUIScale) == "function"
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

-- Blizzard's gamepad crossbars and cast bar take over from EUI's keyboard ones
function cm.Prepare(p)
    local a = p.addons or {}
    local uf, ab, rb = a.EllesmereUIUnitFrames, a.EllesmereUIActionBars, a.EllesmereUIResourceBars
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
    if bw and me.bigwigs then bw:SetProfile(me.bigwigs); me.bigwigs = nil end
    if dt and me.details then dt:ApplyProfile(me.details); me.details = nil end
    if not next(me) then d.side[CharKey()] = nil end -- an addon not loaded now: its way back stays noted
    return true
end

-- the handheld layout on top of the copy: reading text 1.4x, and what hangs
-- under the cooldowns goes below the gamepad crossbar (utility on the screen
-- bottom, the rest stacked on it). Positions stay the desktop's otherwise.
cm.LAYOUT_VER = 4
local FONTS = {
    { "EllesmereUIChat", "chat", { "chatFontSize", "editBoxFontSize" } },
    { "EllesmereUIQuestTracker", "questTracker", { "headerFontSize", "titleFontSize", "objectiveFontSize", "customZoneFontSize" } },
}

local function BelowCrossbar(an)
    local u = an.CDM_utility
    if type(u) ~= "table" or u.target ~= "CDM_cooldowns" then return end
    an.CDM_utility = { target = "SCREEN_BOTTOM", side = "TOP", offsetX = 0, offsetY = 4 }
    local below = "CDM_utility"
    local rows = {}
    for key, q in pairs(an) do
        if key ~= "CDM_utility" and type(q) == "table" and q.target == "CDM_cooldowns" and q.side == "BOTTOM" then rows[#rows + 1] = key end
    end
    table.sort(rows) -- the same order in every spec's layout
    for _, key in ipairs(rows) do
        an[key] = { target = below, side = "TOP", offsetX = 0, offsetY = 2 }
        below = key
    end
end

function cm.Layout(p)
    local a = p.addons or {}
    for _, f in ipairs(FONTS) do
        local t = type(a[f[1]]) == "table" and a[f[1]][f[2]]
        if type(t) == "table" then
            for _, k in ipairs(f[3]) do
                if type(t[k]) == "number" then t[k] = math.floor(t[k] * cm.READ + 0.5) end
            end
        end
    end
    local layouts = { p.unlockLayout }
    local so = type(p.specUnlockOverrides) == "table" and p.specUnlockOverrides
    if so then
        layouts[#layouts + 1] = so.baselineLayout
        if type(so.layouts) == "table" then for _, l in pairs(so.layouts) do layouts[#layouts + 1] = l end end
    end
    for _, l in pairs(layouts) do
        if type(l) == "table" and type(l.anchors) == "table" then BelowCrossbar(l.anchors) end
    end
end

-- tooltips and quest texts: bigger only while the Claw profile is live.
-- shortcut: frames of addons loaded later (load on demand) are not scaled; hook ADDON_LOADED if one matters
local READ_FRAMES = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "QuestFrame", "GossipFrame", "ItemTextFrame" }
local readScaled, ownScale = false, {}
function cm.ReadScale(on)
    if on == readScaled then return end
    for _, n in ipairs(READ_FRAMES) do
        local fr = _G[n]
        if type(fr) == "table" and fr.SetScale and not (fr.IsProtected and fr:IsProtected()) then
            if on then ownScale[n] = fr.GetScale and fr:GetScale() or 1 end
            if on or ownScale[n] then fr:SetScale(on and cm.READ or ownScale[n]) end
            if not on then ownScale[n] = nil end
        end
    end
    readScaled = on
end

-- measuring instead of guessing: on the Claw profile, a few seconds after login,
-- every visible named frame's place in screen pixels goes to MirogaClawDB.probe
function cm.Probe()
    local d = db()
    local sw, sh = GetPhysicalScreenSize()
    local out = { screen = { sw, sh }, ui = UIParent:GetEffectiveScale(), scale = EllesmereUIDB and EllesmereUIDB.ppUIScale, frames = {} }
    local px = sw / (GetScreenWidth() * UIParent:GetEffectiveScale()) -- UI units -> physical pixels
    local function One(fr)
        if not fr:IsVisible() then return end
        local name = fr:GetName()
        if not name or name:match("^DropDown") then return end
        local l, b, w, h = fr:GetRect()
        if not (l and w and w >= 16 and h >= 8) then return end
        local s = fr:GetEffectiveScale() * px
        out.frames[name] = string.format("%d,%d,%d,%d", l * s, sh - (b + h) * s, w * s, h * s)
    end
    local f0 = EnumerateFrames()
    while f0 do
        pcall(One, f0) -- secret values and forbidden frames: skipped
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
    local fresh = not d.desktop
    if fresh then
        d.desktop = { active = D.activeProfile, spec = Copy(D.specProfiles) or {}, scale = D.ppUIScale, auto = D.ppUIScaleAuto }
    end
    local ids = E.FOREVER_CLASS_SPEC
    local created = D.profiles[cm.NAME] == nil
    local source = d.desktop.active
    if not (source and D.profiles[source] and source ~= cm.NAME) then source = nil end
    local old
    -- EllesmereUI didn't do it: back to before; a half copy is never used, the next try makes a new one
    local function Fail()
        if old and D.profiles[old] and not D.profiles[cm.NAME] then pcall(E.RenameProfile, old, cm.NAME) end
        d.layout = nil
        if D.activeProfile == cm.NAME and source and D.profiles[source] and fresh then pcall(E.SwitchProfile, source) end
        if fresh then d.desktop = nil
        elseif D.profiles[cm.NAME] and D.activeProfile ~= cm.NAME and not (old and D.profiles[old]) then pcall(E.SwitchProfile, cm.NAME) end
        root.Say("Claw mode: EllesmereUI did not copy the profile."
            .. (old and D.profiles[old] and (" Your Claw profile is safe as \"" .. old .. "\".") or ""))
        return false
    end
    -- a new layout version: the Claw profile once more as a fresh desktop copy
    if not created and source and d.layout ~= cm.LAYOUT_VER then
        if D.activeProfile == cm.NAME then E.SwitchProfile(source) end
        -- the old one stays in EllesmereUI's list under another name: it may hold your own changes
        local n = 1
        repeat old = cm.NAME .. " old" .. (n > 1 and " " .. n or ""); n = n + 1 until not D.profiles[old]
        pcall(E.RenameProfile, cm.NAME, old)
        if D.profiles[cm.NAME] or not D.profiles[old] then return Fail() end -- the old one must be safe first
        created = true
    end
    if created then
        source = D.activeProfile or "Default"
        local ok = pcall(E.SaveCurrentAsProfile, cm.NAME) -- copies and switches to it
        if not (ok and D.profiles[cm.NAME]) then return Fail() end
        if old then d.scale = nil end
    end
    -- EUI keeps what is live: edit the Claw profile only while the desktop one is
    -- live, then switch to it so the edits are what gets drawn (and saved)
    if (created or d.layout ~= cm.LAYOUT_VER) and source then
        if D.activeProfile == cm.NAME then E.SwitchProfile(source) end
        local p = D.profiles[cm.NAME]
        if created then
            cm.Prepare(p)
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
    E.PP.SetUIScale(tonumber(d.scale) or tonumber(d.desktop.scale) or cm.SCALE)
    cm.ReadScale(true)
    cm.SideOn()
    return true
end

-- gamepad off: the desktop exactly as it was; returns true when switched back
function cm.Off()
    local d = db()
    if not Ready() then return false end
    if InCombatLockdown() then
        waiting = nil -- an "on" from earlier in this fight is off the table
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
    cm.ReadScale(false)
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
