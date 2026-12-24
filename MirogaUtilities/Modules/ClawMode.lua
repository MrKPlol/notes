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
--   * player, target, cooldowns and power 1.2x, moved up as one block until
--     they clear Blizzard's gamepad crossbar; the utility row goes below it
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

-- the handheld layout on top of the copy, all of it calculated. The Claw shows the desktop's 1920x1080
-- on 7" (315 PPI, 0.081 mm a pixel): from ~36 cm a pixel is 0.77 arcmin, on the 27" from ~60 cm 1.78.
--   * numbers and names 1.4x: 15 units go from ~10 to ~14 arcmin (comfortable reading starts at ~16)
--   * frames, icons and the gaps between them 1.2x. 1.25x already puts the player's portrait
--     within 5 pixels of the party frames, 1.2x leaves 9
--   * from the bottom up: utility row, crossbar, two cooldown rows, power, player left and target right
cm.LAYOUT_VER = 5
cm.HUD = 1.2
cm.GAP = 10 -- screen pixels between the crossbar and its neighbours
local CROSSBAR_BOTTOM, CROSSBAR_HEIGHT = 110, 202 -- the game's own place (EditModePresetLayouts.lua, MainActionBarFrame.xml)
local FONTS = {
    { "EllesmereUIChat", "chat", { "chatFontSize", "editBoxFontSize" } },
    { "EllesmereUIQuestTracker", "questTracker", { "headerFontSize", "titleFontSize", "objectiveFontSize", "customZoneFontSize" } },
}
local HUD = { player = true, target = true, focus = true, pet = true, targettarget = true }
local function InHUD(key) return HUD[key] or key:find("^CDM_") ~= nil or key:find("^ERB_") ~= nil or key:find("^PAB_Custom") ~= nil end

-- every size, offset and text size of one settings table (not borders, percentages, counts)
local TEXT = { "[tT]extSize$", "FontSize$", "NameSize$", "TargetSize$", "DurationSize$", "PercentSize$", "CountSize$", "^timerSize$", "^keybindSize$" }
local function Grow(t)
    if type(t) ~= "table" then return end
    for k, v in pairs(t) do
        if type(k) == "string" and type(v) == "number" then
            local text = false
            for _, pat in ipairs(TEXT) do text = text or k:find(pat) ~= nil end
            if text then t[k] = math.floor(v * cm.READ + 0.5)
            elseif k == "portraitSize" then t[k] = v * cm.HUD + (cm.HUD - 1) * 10 -- EllesmereUI adds 10 to a detached one
            elseif not k:find("[bB]orderSize$") and (k:find("[XY]$") or k:find("[wW]idth$") or k:find("[hH]eight$") or k:find("Size$") or k == "bottomRowSizeOffset") then
                t[k] = v * cm.HUD
            end
        end
    end
end

-- height of a Cooldown Manager bar: one row, all rows
local function RowHeights(bar, default)
    local w = tonumber(bar and bar.iconSize) or default
    local crop = bar and bar.iconShape == "cropped" and 1 - 2 * (tonumber(bar.iconCropPercent) or 10) / 100 or 1
    local rows = bar and tonumber(bar.numRows) or 1
    local low = w + (bar and bar.customBottomRowSizeEnabled and tonumber(bar.bottomRowSizeOffset) or 0)
    return w * crop, w * crop + (rows - 1) * ((bar and tonumber(bar.spacing) or 2) + low * crop)
end

-- what hangs under the cooldowns goes under the crossbar, or right above it when there is no room (you moved
-- the crossbar down). Returns how much of the space above the crossbar that takes.
local function UtilityRow(an, bottom, top, height, gap)
    local u = an.CDM_utility
    if type(u) ~= "table" or u.target ~= "CDM_cooldowns" then return 0 end
    local fits = bottom >= height + 2 * gap
    an.CDM_utility = { target = "SCREEN_BOTTOM", side = "TOP", offsetX = 0, offsetY = fits and gap or top + gap }
    local rows, below = {}, "CDM_utility"
    for key, q in pairs(an) do
        if key ~= "CDM_utility" and type(q) == "table" and q.target == "CDM_cooldowns" and q.side == "BOTTOM" then rows[#rows + 1] = key end
    end
    table.sort(rows) -- the same order in every spec's layout
    for _, key in ipairs(rows) do
        an[key] = { target = below, side = "TOP", offsetX = 0, offsetY = 2 }
        below = key
    end
    return fits and 0 or height + gap
end

-- one position layer (the profile's own, or a spec's): offsets inside the HUD grow with it, and the
-- cooldowns, which carry player, target and power, go up until their last row clears the crossbar
local function Place(an, pos, elems, bars, scale)
    for key, a in pairs(an) do
        if type(a) == "table" and InHUD(key) and type(a.target) == "string" and InHUD(a.target) then
            for _, k in ipairs({ "offsetX", "offsetY", "edgeOffX", "edgeOffY" }) do
                if type(a[k]) == "number" then a[k] = a[k] * cm.HUD end
            end
        end
    end
    for key, e in pairs(elems or {}) do
        if type(key) == "string" and type(e) == "table" and InHUD(key) then
            if type(e.w) == "number" then e.w = e.w * cm.HUD end
            if type(e.h) == "number" then e.h = e.h * cm.HUD end
        end
    end
    local _, screen = GetPhysicalScreenSize()
    local gap = cm.GAP * 768 / (screen * scale)
    local bar = _G.GamepadMainActionBarFrame
    local bottom, top = bar and bar.GetBottom and bar:GetBottom(), bar and bar.GetTop and bar:GetTop()
    if type(bottom) ~= "number" or type(top) ~= "number" then bottom, top = CROSSBAR_BOTTOM, CROSSBAR_BOTTOM + CROSSBAR_HEIGHT end
    local _, utility = RowHeights(bars[2], 36)
    top = top + UtilityRow(an, bottom, top, utility, gap)
    local cd = type(pos) == "table" and pos.cooldowns
    if type(cd) == "table" and type(cd.y) == "number" and (cd.point == "CENTER" or cd.point == "TOP") and not an.CDM_cooldowns then
        local row, all = RowHeights(bars[1], 42)
        -- kept as the top edge: EllesmereUI lets this bar grow down from it, a second row never moves the block
        local edge = cd.y + (cd.point == "CENTER" and row / 2 or 0)
        cd.point, cd.y = "TOP", math.max(edge, top + gap + all - 768 / scale / 2)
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
    local main = type(p.unlockLayout) == "table" and p.unlockLayout.anchors
    -- only a layout built around the cooldowns can be calculated this way; any other stays the desktop's
    if type(main) ~= "table" or type(main.player) ~= "table" or main.player.target ~= "CDM_cooldowns" then return end
    local cdm, rb, uf = a.EllesmereUICooldownManager, a.EllesmereUIResourceBars, a.EllesmereUIUnitFrames
    local bars = type(cdm) == "table" and type(cdm.cdmBars) == "table" and (cdm.cdmBars.bars or cdm.cdmBars) or {}
    for _, b in pairs(bars) do if type(b) == "table" and not b.isGhostBar then Grow(b) end end
    for _, k in ipairs({ "primary", "secondary", "health", "castBar", "swingTimer" }) do Grow(type(rb) == "table" and rb[k]) end
    for _, k in ipairs({ "player", "target", "focus", "pet", "totPet", "targettarget" }) do Grow(type(uf) == "table" and uf[k]) end
    local E = EllesmereUIDB
    local scale = E and tonumber(E.ppUIScale) or cm.SCALE
    Place(main, type(cdm) == "table" and cdm.cdmBarPositions, nil, bars, scale)
    local so = type(p.specUnlockOverrides) == "table" and p.specUnlockOverrides or {}
    local layers = { so.baselineLayout }
    for _, l in pairs(type(so.layouts) == "table" and so.layouts or {}) do layers[#layers + 1] = l end
    for _, l in pairs(layers) do
        if type(l) == "table" and type(l.anchors) == "table" and l.anchors ~= main then Place(l.anchors, l.cdmPos, l.elems, bars, scale) end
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
    cm.Conflicts()
    local f0 = EnumerateFrames()
    while f0 do
        pcall(One, f0) -- secret values and forbidden frames: skipped
        f0 = EnumerateFrames(f0)
    end
    d.probe = out
end

-- the live frames against each other, in screen pixels: { "A / B: 12 x 5 px" }. Only measured, nothing is moved
local CHECK = { { "Crossbar", "GamepadMainActionBarFrame" }, { "Cooldowns", "ECME_CDMBar_cooldowns" }, { "Utility", "ECME_CDMBar_utility" },
    { "Buffs", "ECME_CDMBar_buffs" }, { "Power", "ERB_PrimaryBar" }, { "Player", "EllesmereUIUnitFrames_Player" }, { "Target", "EllesmereUIUnitFrames_Target" },
    { "Focus", "EllesmereUIUnitFrames_Focus" }, { "Pet", "EllesmereUIUnitFrames_Pet" }, { "Boss", "EllesmereUIUnitFrames_Boss1" },
    { "Chat", "ChatFrame1" }, { "Minimap", "Minimap" } }
function cm.Conflicts()
    local sw = GetPhysicalScreenSize()
    local px = sw / (GetScreenWidth() * UIParent:GetEffectiveScale())
    local seen, out = {}, {}
    for _, c in ipairs(CHECK) do
        local fr = _G[c[2]]
        pcall(function() -- a secret or forbidden rect: skipped
            if not (fr and fr:IsVisible()) then return end
            local l, b, w, h = fr:GetRect()
            local s = fr:GetEffectiveScale() * px
            if l and w * s >= 1 and h * s >= 1 then seen[#seen + 1] = { c[1], l * s, b * s, (l + w) * s, (b + h) * s } end
        end)
    end
    for i, a in ipairs(seen) do
        for k = i + 1, #seen do
            local b = seen[k]
            local w, h = math.min(a[4], b[4]) - math.max(a[2], b[2]), math.min(a[5], b[5]) - math.max(a[3], b[3])
            if w > 1 and h > 1 then out[#out + 1] = ("%s / %s: %d x %d px"):format(a[1], b[1], w + 0.5, h + 0.5) end
        end
    end
    db().conflicts = out
    return out, #seen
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
            f:RegisterEvent("UI_SCALE_CHANGED")
            f:RegisterEvent("DISPLAY_SIZE_CHANGED")
            f:RegisterEvent("PLAYER_LOGOUT") -- also on /reload: the probe of the final layout is saved
            EllesmereUI.WatchPad(cm, Follow)
            Follow(EllesmereUI.PadModeOn())
            C_Timer.After(8, function()
                if EllesmereUIDB.activeProfile == cm.NAME and not InCombatLockdown() then pcall(cm.Probe) end
            end)
        end)
    elseif event == "PLAYER_LOGOUT" then
        if EllesmereUIDB and EllesmereUIDB.activeProfile == cm.NAME then pcall(cm.Probe) end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        C_Timer.After(1, function() if cm.Active() then cm.Conflicts() end end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        local w = waiting
        waiting = nil
        if w == "on" then cm.On() elseif w == "off" then cm.Off() end
    end
end)
