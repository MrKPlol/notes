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

-- parts of BigWigs that load later don't get copied by it: filled in from your own profile
local function BossParts(bw, from)
    for _, ns in pairs(type(bw.sv) == "table" and type(bw.sv.namespaces) == "table" and bw.sv.namespaces or {}) do
        local pr = type(ns) == "table" and ns.profiles
        if type(pr) == "table" and type(pr[from]) == "table" and (pr[cm.NAME] == nil or next(pr[cm.NAME]) == nil) then
            pr[cm.NAME] = pr[cm.NAME] or {}
            for k, v in pairs(pr[from]) do pr[cm.NAME][k] = Copy(v) end
        end
    end
end

-- BigWigs' big bars hang under the target frame: moved right until they clear the crossbar. Once per layout, then they are yours
local function BossBars(bw)
    local d, E = db(), EllesmereUIDB
    local ns = type(bw.sv) == "table" and type(bw.sv.namespaces) == "table" and bw.sv.namespaces.BigWigs_Plugins_Bars
    local t = type(ns) == "table" and type(ns.profiles) == "table" and ns.profiles[cm.NAME]
    local at = type(t) == "table" and t.expPosition
    local p = E and E.profiles and E.profiles[cm.NAME]
    local target = p and type(p.unlockLayout) == "table" and type(p.unlockLayout.anchors) == "table" and p.unlockLayout.anchors.target
    if d.bossBars or type(at) ~= "table" or at[5] ~= "EllesmereUIUnitFrames_Target" or type(target) ~= "table" or target.target ~= "CDM_cooldowns" then return end
    d.bossBars = true
    local x = math.ceil(cm.CROSSBAR_WIDTH / 2 + cm.BossGap() - target.offsetX + (tonumber(t.expWidth) or 260) / 2)
    if (tonumber(at[3]) or 0) < x then
        at[3] = x
        if type(at[4]) == "number" then at[4] = math.floor(at[4] * cm.HUD + 0.5) end -- the gap to the bigger target frame
        if type(BigWigsLoader.SendMessage) == "function" then pcall(BigWigsLoader.SendMessage, BigWigsLoader, "BigWigs_ProfileUpdate") end
    end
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
        if me.bigwigs then BossParts(bw, me.bigwigs) end
        BossBars(bw)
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
--   * party frames 1.2x as high but not wider (guide and portrait stand beside them), nameplates 1.2x
--   * cast bars, full aura rows and BigWigs' big bars are part of the calculation
--   * from the bottom up: utility row, crossbar, two cooldown rows, power, player left and target right
cm.LAYOUT_VER = 8
cm.HUD = 1.2
cm.TIGHT = 1.2 -- text in boxes that have no room to grow: boss frames, your aura icons, raid frames, damage meter
cm.PLATE = 1.3 -- text on nameplates: 1.4 no longer fits their cast bar
cm.GAP = 10 -- screen pixels between the crossbar and its neighbours
local CROSSBAR_BOTTOM, CROSSBAR_HEIGHT = 110, 202 -- the game's own place (EditModePresetLayouts.lua, MainActionBarFrame.xml)
local FONTS = {
    { "EllesmereUIChat", "chat", { "chatFontSize", "editBoxFontSize" } },
    { "EllesmereUIQuestTracker", "questTracker", { "headerFontSize", "titleFontSize", "objectiveFontSize", "customZoneFontSize" } },
}
local HUD = { playerCastbar = true, targetCastbar = true, player = true, target = true, focus = true, pet = true, targettarget = true }
local function InHUD(key) return HUD[key] or key:find("^CDM_") ~= nil or key:find("^ERB_") ~= nil or key:find("^PAB_Custom") ~= nil end

-- one setting on the Claw: sizes and offsets HUD times, text READ times (not borders, percentages, counts)
local TEXT = { "[tT]extSize$", "FontSize$", "[nN]ameSize$", "TargetSize$", "DurationSize$", "PercentSize$", "CountSize$", "TimerSize$", "^timerSize$", "^keybindSize$",
    "SlotLeftSize$", "SlotRightSize$", "LetterSize$", "PctSize$" }
local function Text(k, v, read)
    for _, pat in ipairs(TEXT) do if k:find(pat) then return math.floor(v * read + 0.5) end end
end
local function Size(k, v, read)
    local text = Text(k, v, read or cm.READ)
    if text then return text end
    if k == "portraitSize" then return v * cm.HUD + (cm.HUD - 1) * 10 end -- EllesmereUI adds 10 to a detached one
    if not k:find("[bB]orderSize$") and not k:find("Scale[XY]$")
        and (k:find("[XY]$") or k:find("[XY]Offset$") or k:find("[wW]idth$") or k:find("[hH]eight$") or k:find("Size$") or k == "bottomRowSizeOffset") then
        return v * cm.HUD
    end
    return v
end

-- which settings grow, by module and the first step of their path
local UNITS = { player = true, target = true, focus = true, pet = true, totPet = true, targettarget = true }
local POWER = { primary = true, secondary = true, health = true, castBar = true, swingTimer = true }
local PARTY = { partyFrameHeight = true, partyCellSpacing = true, party_nameOffsetX = true, party_nameOffsetY = true, party_statusTextOffsetX = true, party_statusTextOffsetY = true }
local RULE = {
    EllesmereUICooldownManager = function(top, k, v) return top == "cdmBars" and Size(k, v) or v end,
    EllesmereUIResourceBars = function(top, k, v) return POWER[top] and Size(k, v) or v end,
    EllesmereUIUnitFrames = function(top, k, v)
        return UNITS[top] and Size(k, v) or (top == "boss" or top == "playerAuraBars") and Text(k, v, cm.TIGHT) or v
    end,
    EllesmereUIRaidFrames = function(top, k, v)
        if top ~= k then return v end
        return PARTY[k] and v * cm.HUD or Text(k, v, k:find("^party") and cm.READ or cm.TIGHT) or v
    end,
    EllesmereUINameplates = function(top, k, v)
        if top ~= k then return v end
        return k == "healthBarWidth" and v * cm.HUD + (cm.HUD - 1) * 150 or Size(k, v, cm.PLATE) -- EllesmereUI adds 150
    end,
    EllesmereUIDamageMeters = function(top, k, v) return top == "dm" and Text(k, v, cm.TIGHT) or v end,
}
local function Grow(module, top, t)
    if type(t) ~= "table" then return end
    for k, v in pairs(t) do
        if type(k) == "string" and type(v) == "number" then t[k] = RULE[module](top or k, k, v) end
    end
end

-- EllesmereUI keeps some settings once more, per spec group and for everybody else, and writes them back on
-- every change of spec or profile: fn(value, module, path steps) gives each number its new value
local function SpecValues(p, fn)
    for _, store in ipairs({ "specOverrides", "condOverrides" }) do
        for _, o in pairs(type(p[store]) == "table" and p[store] or {}) do
            for who, map in pairs(type(o) == "table" and type(o.values) == "table" and o.values or {}) do
                for key, v in pairs(type(map) == "table" and map or {}) do
                    local module, path = tostring(key):match("^(.-)\31(.+)$")
                    if module and type(v) == "number" then
                        local steps = {}
                        for step in path:gmatch("[^\30]+") do steps[#steps + 1] = step end
                        map[key] = fn(v, module, steps, who) or v
                    end
                end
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

local function Near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1 end

-- the game's own cast bar (it is the one you see with the gamepad): 11 high, its text 13 more below, 20 over the crossbar.
-- One you moved in Edit Mode stays where it is.
local CAST_HEIGHT, CAST_ABOVE = 24, 31
local function CastBar()
    local bar = _G.PlayerCastingBarFrame
    local info = bar and bar.systemInfo
    return bar, type(info) == "table" and info.isInDefaultPosition == false
end
-- is there room for it under the crossbar, over a utility row of this height?
local function CastBelow(bottom, height, gap) return bottom >= height + CAST_HEIGHT + (height > 0 and 3 or 2) * gap end

-- how high the utility row is with everything that stands on it. Bars that are never shown take no room
local function UtilityHeight(an, bars)
    local _, high = RowHeights(bars[2], 36)
    local on = { CDM_utility = true }
    local more = true
    while more do
        more = false
        for key, a in pairs(an) do
            if type(a) == "table" and not on[key] and on[a.target] and a.side == "TOP" then
                on[key], more = true, true
                for _, bar in pairs(bars) do
                    if type(bar) == "table" and bar.key and "CDM_" .. bar.key == key and bar.barVisibility ~= "never" and bar.enabled ~= false then
                        local _, h = RowHeights(bar, 36)
                        high = high + 2 + h
                    end
                end
            end
        end
    end
    return high
end

-- what hangs under the cooldowns goes under the crossbar, or right above it when there is no room (you moved
-- the crossbar down). memo = what was put there before: a row you moved yourself stays.
-- Returns how much of the space above the crossbar that takes, and whether something changed.
local function UtilityRow(an, bottom, top, bars, gap, memo)
    local u = an.CDM_utility
    local ours = type(u) == "table" and u.target == "SCREEN_BOTTOM" and Near(u.offsetY, memo.utility)
    local _, own = CastBar()
    if type(u) ~= "table" or not (ours or u.target == "CDM_cooldowns") then return (own or CastBelow(bottom, 0, gap)) and 0 or CAST_ABOVE, false end
    local rows, below = {}, "CDM_utility"
    for key, q in pairs(an) do
        if key ~= "CDM_utility" and type(q) == "table" and q.target == "CDM_cooldowns" and q.side == "BOTTOM" then rows[#rows + 1] = key end
    end
    table.sort(rows) -- the same order in every spec's layout
    for _, key in ipairs(rows) do
        an[key] = { target = below, side = "TOP", offsetX = 0, offsetY = 2 }
        below = key
    end
    local height = UtilityHeight(an, bars)
    local fits = bottom >= height + 2 * gap
    local cast = (own or CastBelow(bottom, fits and height or 0, gap)) and 0 or CAST_ABOVE
    local y = fits and gap or top + cast + gap
    local moved = not (ours and Near(u.offsetY, y))
    if moved then an.CDM_utility, memo.utility = { target = "SCREEN_BOTTOM", side = "TOP", offsetX = 0, offsetY = y }, y end
    return cast + (fits and 0 or height + gap), moved
end

-- offsets inside the HUD grow with it
local function Spread(an, elems)
    for key, a in pairs(an) do
        if type(a) == "table" and InHUD(key) and type(a.target) == "string" and InHUD(a.target) then
            for _, k in ipairs({ "offsetX", "offsetY", "edgeOffX", "edgeOffY" }) do
                if type(a[k]) == "number" then a[k] = a[k] * cm.HUD end
            end
        end
    end
    for key, e in pairs(elems or {}) do
        if type(key) == "string" and type(e) == "table" and InHUD(key) and not key:find("^PAB_") then
            if type(e.w) == "number" then e.w = e.w * cm.HUD end
            if type(e.h) == "number" then e.h = e.h * cm.HUD end
        end
    end
end

-- Naowh's layout of 24 Dec 2026 hangs the cooldowns under the power bar, before it was the other way round. Here the
-- cooldowns carry the block: they are what has to clear the crossbar
local function CooldownsFirst(an)
    local a = an.CDM_cooldowns
    if type(a) ~= "table" or a.target ~= "ERB_Power" or a.side ~= "BOTTOM" or an.ERB_Power then return end
    an.CDM_cooldowns = nil
    an.ERB_Power = { target = "CDM_cooldowns", side = "TOP", offsetX = -(tonumber(a.offsetX) or 0), offsetY = -(tonumber(a.offsetY) or 0) }
end

-- the focus stands beside the player's round portrait, which reaches 66 units out of the frame (measured on the desktop)
local function FocusRow(an, unit, gap)
    local a = an.focus
    if type(a) == "table" and a.target == "player" and a.side == "LEFT" and type(a.offsetX) == "number" and type(unit) == "table" and unit.portraitSize then
        a.offsetX = math.min(a.offsetX, -(66 * cm.HUD + gap))
    end
end

-- your own aura rows over the player keep their size: full, they must not reach the party frames
local function AuraRows(an, elems, gap)
    local party = elems and elems.RF_PartyFrames
    if not (type(party) == "table" and type(party.x) == "number" and type(party.w) == "number" and an.player) then return end
    for key, a in pairs(an) do
        local e = type(key) == "string" and key:find("^PAB_Custom") and elems[key]
        if e and type(e.w) == "number" and type(a) == "table" and a.target == "player" and type(a.offsetX) == "number" then
            a.offsetX = math.max(a.offsetX, party.x + party.w / 2 + gap - an.player.offsetX + e.w / 2)
        end
    end
end

cm.CROSSBAR_WIDTH = 656
-- the target's target stands where the third boss casts: it goes over the target's own full aura rows instead
local function TargetOfTarget(an, unit, gap)
    local a = an.targettarget
    if type(a) ~= "table" or a.target ~= "target" or type(unit) ~= "table" or not an.boss then return end
    local high = 0
    for _, k in ipairs({ "buff", "debuff" }) do
        local size, count, row = tonumber(unit[k .. "Size"]), tonumber(unit["max" .. (k == "buff" and "Buffs" or "Debuffs")]), tonumber(unit[k .. "MaxPerRow"])
        if tostring(unit[k .. "Anchor"]):find("^top") and size and count and row and row > 0 then
            high = math.max(high, math.ceil(count / row) * (size + 1))
        end
    end
    an.targettarget = { target = "target", side = "TOP", offsetX = 0, offsetY = high + gap }
end

-- the distance to the target floats free, where the bigger target frame now is: it goes over the portrait
local function TargetRange(an, unit, qol)
    if type(qol) ~= "table" or not qol.targetDistanceEnabled or type(unit) ~= "table" or not an.target or an.EUI_TargetDistance then return end
    an.EUI_TargetDistance = { target = "target", side = "TOP", offsetX = (tonumber(unit.frameWidth) or 200) / 2 + 44, offsetY = 24 }
end

local function ScreenGap(scale)
    local _, screen = GetPhysicalScreenSize()
    return cm.GAP * 768 / (screen * scale)
end

-- the crossbar's lower and upper edge: measured, else the game's own place
local function Crossbar()
    local bar = _G.GamepadMainActionBarFrame
    local bottom, top = bar and bar.GetBottom and bar:GetBottom(), bar and bar.GetTop and bar:GetTop()
    if type(bottom) ~= "number" or type(top) ~= "number" then return CROSSBAR_BOTTOM, CROSSBAR_BOTTOM + CROSSBAR_HEIGHT end
    return bottom, top
end

-- quests and bosses hand out an extra button: it must not lie on the crossbar. Moves sideways, to its own side
local function ExtraButton(p, scale)
    local half, gap = 50, ScreenGap(scale) -- the button's place is 100 x 100
    local bottom, top = Crossbar()
    local so = type(p.specUnlockOverrides) == "table" and p.specUnlockOverrides or {}
    local ab = type(p.addons) == "table" and p.addons.EllesmereUIActionBars
    local all = { type(ab) == "table" and ab.barPositions or false, type(so.baselineLayout) == "table" and so.baselineLayout.abPos or false }
    for _, l in pairs(type(so.layouts) == "table" and so.layouts or {}) do all[#all + 1] = type(l) == "table" and l.abPos or false end
    for _, places in ipairs(all) do
        local at = type(places) == "table" and places.ExtraActionButton
        if type(at) == "table" and at.point == "CENTER" and (at.relPoint or "CENTER") == "CENTER" and type(at.x) == "number" and type(at.y) == "number" then
            local y, want = 768 / scale / 2 + at.y, cm.CROSSBAR_WIDTH / 2 + gap + half
            if y + half > bottom - gap and y - half < top + gap and math.abs(at.x) < want then at.x = at.x > 0 and want or -want end
        end
    end
end

-- the cooldowns, which carry player, target and power, go up until their last row clears the crossbar.
-- Works again after a change of scale, screen or crossbar: only what is still where this put it moves.
local function Fit(an, pos, bars, scale, memo)
    local gap = ScreenGap(scale)
    local bottom, top = Crossbar()
    local taken, moved = UtilityRow(an, bottom, top, bars, gap, memo)
    local cd = type(pos) == "table" and pos.cooldowns
    if type(cd) == "table" and type(cd.y) == "number" and (cd.point == "CENTER" or cd.point == "TOP") and not an.CDM_cooldowns then
        local row, all = RowHeights(bars[1], 42)
        -- kept as the top edge: EllesmereUI lets this bar grow down from it, a second row never moves the block
        local edge = cd.y + (cd.point == "CENTER" and row / 2 or 0)
        memo.from = memo.from or edge -- the desktop's
        if memo.edge == nil or Near(edge, memo.edge) then
            local want = math.max(memo.from, top + taken + gap + all - 768 / scale / 2)
            if not Near(edge, want) or cd.point ~= "TOP" then
                cd.point, cd.y, moved = "TOP", want, true
            end
            memo.edge = cd.y
        end
    end
    return moved
end

local function Bars(p)
    local cdm = type(p.addons) == "table" and p.addons.EllesmereUICooldownManager
    return type(cdm) == "table" and type(cdm.cdmBars) == "table" and (cdm.cdmBars.bars or cdm.cdmBars) or {}, type(cdm) == "table" and cdm.cdmBarPositions
end

-- every position layer of a profile: its own, the baseline, one per spec. fn(anchors, positions, elems, key)
local function Layers(p, fn)
    local _, pos = Bars(p)
    local main = type(p.unlockLayout) == "table" and p.unlockLayout.anchors
    local so = type(p.specUnlockOverrides) == "table" and p.specUnlockOverrides or {}
    local base = type(so.baselineLayout) == "table" and so.baselineLayout or {}
    if type(main) == "table" then fn(main, pos, nil, "main", base.elems) end
    if type(base.anchors) == "table" and base.anchors ~= main then fn(base.anchors, base.cdmPos, base.elems, "base", base.elems) end
    for id, l in pairs(type(so.layouts) == "table" and so.layouts or {}) do
        if type(l) == "table" and type(l.anchors) == "table" then fn(l.anchors, l.cdmPos, l.elems, "spec" .. tostring(id), l.elems or base.elems) end
    end
end

-- the layer that is live right now (EllesmereUI swaps them with the spec): its key in Layers
local function LiveLayer(p)
    local so = type(p.specUnlockOverrides) == "table" and p.specUnlockOverrides or {}
    return so.active and "spec" .. tostring(so.active) or "base"
end

local function FitAll(p, memos, scale)
    local bars, moved, live, copy = Bars(p), false, LiveLayer(p), nil
    local went
    Layers(p, function(an, pos, _, key)
        local memo = memos[key] or {}
        if key == "main" then -- the live copy of a layer: starts from what is known about that layer
            memo = Copy(memos[live]) or {}
            copy = memo
        else memos[key] = memo end
        local did = Fit(an, pos, bars, scale, memo)
        moved = moved or did
        if key == "main" then went = did end
    end)
    if copy and (went or memos[live] == nil or memos[live].edge == nil) then memos[live] = copy end
    return moved
end

local function Scale() return EllesmereUIDB and tonumber(EllesmereUIDB.ppUIScale) or cm.SCALE end
function cm.BossGap() return ScreenGap(Scale()) end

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
    local uf = a.EllesmereUIUnitFrames
    for _, b in pairs(Bars(p)) do if type(b) == "table" and not b.isGhostBar then Grow("EllesmereUICooldownManager", "cdmBars", b) end end
    for _, module in ipairs({ "EllesmereUIResourceBars", "EllesmereUIUnitFrames", "EllesmereUIDamageMeters" }) do
        for part, t in pairs(type(a[module]) == "table" and a[module] or {}) do Grow(module, part, t) end
    end
    local auras = type(uf) == "table" and uf.playerAuraBars
    for _, t in pairs(type(auras) == "table" and auras or {}) do
        Grow("EllesmereUIUnitFrames", "playerAuraBars", t)
        for _, bar in ipairs(type(t) == "table" and t or {}) do Grow("EllesmereUIUnitFrames", "playerAuraBars", bar) end
    end
    Grow("EllesmereUIRaidFrames", nil, a.EllesmereUIRaidFrames)
    Grow("EllesmereUINameplates", nil, a.EllesmereUINameplates)
    SpecValues(p, function(v, module, steps) return RULE[module] and RULE[module](steps[1], steps[#steps], v) end)
    local qol = a.EllesmereUIQoL
    if type(qol) == "table" and type(qol.targetDistanceTextSize) == "number" then qol.targetDistanceTextSize = math.floor(qol.targetDistanceTextSize * cm.TIGHT + 0.5) end
    local scale, memos = Scale(), {}
    ExtraButton(p, scale)
    Layers(p, function(an, _, elems, _, sizes)
        CooldownsFirst(an)
        Spread(an, elems)
        FocusRow(an, type(uf) == "table" and uf.player, ScreenGap(scale))
        AuraRows(an, sizes, ScreenGap(scale))
        TargetOfTarget(an, type(uf) == "table" and uf.target, ScreenGap(scale))
        TargetRange(an, type(uf) == "table" and uf.target, qol)
    end)
    FitAll(p, memos, scale)
    db().auto = memos
end

-- the cast bar under the crossbar while the Claw profile is live, else back to the game's place. The Base functions are the
-- frame's plain ones: Edit Mode's own versions would note the move in its layout
local castPlace, castHooked
function cm.PlaceCast()
    local bar, own = CastBar()
    local cross = _G.GamepadMainActionBarFrame
    if not (bar and cross and bar.SetPointBase and bar.ClearAllPointsBase) then return end
    if not castHooked and type(bar.ApplySystemAnchor) == "function" then
        castHooked = true
        hooksecurefunc(bar, "ApplySystemAnchor", function() castPlace = nil; cm.PlaceCast() end) -- Edit Mode set it anew
    end
    local D = EllesmereUIDB
    local p = db().desktop and D and D.activeProfile == cm.NAME and D.profiles[cm.NAME]
    local an = p and type(p.unlockLayout) == "table" and p.unlockLayout.anchors
    local below = false
    if type(an) == "table" and not own then
        local gap, u = ScreenGap(Scale()), an.CDM_utility
        local under = type(u) == "table" and u.target == "SCREEN_BOTTOM" and Near(u.offsetY, gap)
        below = CastBelow(Crossbar(), under and UtilityHeight(an, (Bars(p))) or 0, gap)
    end
    if below then
        castPlace = castPlace or { bar:GetPoint(1) }
        bar:ClearAllPointsBase()
        bar:SetPointBase("TOP", cross, "BOTTOM", 0, -ScreenGap(Scale()))
    elseif castPlace then
        bar:ClearAllPointsBase()
        bar:SetPointBase(unpack(castPlace))
        castPlace = nil
    end
end

-- your own changes on the Claw profile: what differs from the profile as it was made. Positions and
-- anchors count as one piece, everything else value by value.
local function Same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) == "number" then return math.abs(a - b) < 0.02 end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function Piece(t) return type(t) == "table" and (type(t.target) == "string" or type(t.point) == "string") end
local function Carry(made, old, new)
    local n = 0
    for k, o in pairs(old) do
        local m = made[k]
        if Piece(o) then
            if not Same(m, o) then new[k] = Copy(o); n = n + 1 end
        elseif type(o) == "table" then
            if type(m) == "table" and type(new[k]) == "table" then n = n + Carry(m, o, new[k]) end
        elseif m ~= nil and not Same(m, o) then new[k] = o; n = n + 1 end
    end
    return n
end
-- the parts of a profile the layout touches or you would tune. Positions come from one layer; those of
-- anchored bars follow their anchor. Sizes only from the live layer: EllesmereUI changes them with the spec
local function Tuned(p, layer)
    local a, bars, an, pos = p.addons or {}, Bars(p), nil, nil
    local live = LiveLayer(p) == layer
    Layers(p, function(anchors, positions, _, key)
        if key == (live and "main" or layer) then an, pos = anchors, positions end
    end)
    local free = {}
    for k, v in pairs(pos or {}) do if (an or {})["CDM_" .. tostring(k)] == nil then free[k] = v end end
    return { anchors = an or {}, pos = free, bars = live and bars or nil, units = live and a.EllesmereUIUnitFrames or nil,
        power = live and a.EllesmereUIResourceBars or nil, raid = live and a.EllesmereUIRaidFrames or nil,
        plates = a.EllesmereUINameplates, meter = (a.EllesmereUIDamageMeters or {}).dm,
        chat = (a.EllesmereUIChat or {}).chat, quests = (a.EllesmereUIQuestTracker or {}).questTracker }
end
-- a few seconds after it was made, when EllesmereUI has settled it
function cm.Remember()
    local d, D = db(), EllesmereUIDB
    if not d.unsettled or D.activeProfile ~= cm.NAME then return end
    local p = D.profiles[cm.NAME]
    d.made, d.unsettled = Copy(Tuned(p, LiveLayer(p))), nil
    d.made.layer = LiveLayer(p)
end
-- from the old Claw profile onto the new one; returns how many
function cm.CarryOver(old, new)
    local made = db().made
    if type(made) ~= "table" then return nil end
    local from, to = Tuned(old, made.layer), Tuned(new, made.layer)
    local n = Carry(made, from, to)
    -- the second copy of a setting (see SpecValues) follows, or it would undo your change
    if from.units then
        local group = made.layer ~= "base"
        SpecValues(new, function(_, module, steps, who)
            local t = new.addons and new.addons[module]
            for _, step in ipairs(steps) do t = type(t) == "table" and (t[step] == nil and t[tonumber(step)] or t[step]) or nil end
            return not group and who == "default" and type(t) == "number" and t or nil
        end)
    end
    -- the same layer is stored twice while it is live
    Layers(new, function(an, pos, _, key)
        if key == made.layer or key == "main" and LiveLayer(new) == made.layer then
            for k, v in pairs(to.anchors) do if not Same(made.anchors[k], from.anchors[k]) then an[k] = Copy(v) end end
            for k, v in pairs(to.pos) do if pos and not Same(made.pos[k], from.pos[k]) then pos[k] = Copy(v) end end
        end
    end)
    return n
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
    { "Target of target", "EllesmereUIUnitFrames_TargetTarget" }, { "Extra button", "ExtraActionButton1" },
    { "Chat", "ChatFrame1" }, { "Minimap", "Minimap" }, { "Cast bar", "PlayerCastingBarFrame" } }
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
        if old and D.profiles[old] then d.made = nil end -- the next try's "old" is only the half copy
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
        if created then
            local kept = old and cm.CarryOver(D.profiles[old], p)
            d.made, d.unsettled, d.bossBars = nil, true, nil
            C_Timer.After(8, cm.Remember)
            if old then
                root.Say("Claw mode: new layout. " .. (kept and kept .. " changes of your own carried over, the" or "The") .. " old profile stays as \"" .. old .. "\".")
            end
        end
    end
    -- every class, so EUI's own login resolve keeps the Claw profile
    D.specProfiles = D.specProfiles or {}
    if type(ids) == "table" then for _, id in pairs(ids) do D.specProfiles[id] = cm.NAME end end
    if D.activeProfile ~= cm.NAME then E.SwitchProfile(cm.NAME) end
    D.ppUIScaleAuto = false -- auto would put the screen's pixel scale back at login
    E.PP.SetUIScale(tonumber(d.scale) or tonumber(d.desktop.scale) or cm.SCALE)
    cm.ReadScale(true)
    cm.PlaceCast()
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
    cm.PlaceCast()
    return true
end

-- scale, screen, crossbar or spec changed: calculated again. EllesmereUI keeps what is live, so the
-- profile is only edited while the desktop one is on for a moment, and only if something has to move.
function cm.Refit()
    local d, E, D = db(), EllesmereUI, EllesmereUIDB
    if not (Ready() and d.desktop and d.auto and D.activeProfile == cm.NAME) then return false end
    if InCombatLockdown() then
        waiting = waiting or "fit"
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    local p, source, scale = D.profiles[cm.NAME], d.desktop.active, Scale()
    local cdm = type(p.addons) == "table" and p.addons.EllesmereUICooldownManager
    local try = { unlockLayout = Copy(p.unlockLayout), specUnlockOverrides = Copy(p.specUnlockOverrides), addons = { EllesmereUICooldownManager = Copy(cdm) } }
    if not (source and source ~= cm.NAME and D.profiles[source]) or not FitAll(try, Copy(d.auto), scale) then return false end
    local spec = Copy(D.specProfiles)
    E.SwitchProfile(source)
    p = D.profiles[cm.NAME]
    local layer = type(d.made) == "table" and d.made.layer
    local before = layer and Copy(Tuned(p, layer))
    FitAll(p, d.auto, scale)
    if layer then -- moved by this, not by you
        local now = Tuned(p, layer)
        for _, part in ipairs({ "anchors", "pos" }) do
            for k, v in pairs(now[part]) do
                if not Same(before[part][k], v) and type(d.made[part]) == "table" then d.made[part][k] = Copy(v) end
            end
        end
    end
    E.SwitchProfile(cm.NAME)
    D.specProfiles = spec
    return true
end

local checking
local function Recheck()
    if checking then return end
    checking = true
    C_Timer.After(1, function()
        checking = false
        if cm.Active() then cm.Refit(); cm.PlaceCast(); cm.Conflicts() end
    end)
end

function cm.Active() return db().desktop ~= nil end

local function Follow(padOn) if padOn then cm.On() else cm.Off() end end

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        if root.Off("ClawMode", self) then return end
        C_Timer.After(1, function()
            if not Ready() then
                if root.Gamepad and root.Gamepad.PadOn() then
                    root.Say(type(EllesmereUI) ~= "table" and "Claw mode needs EllesmereUI, and it is not loaded. Nothing was changed."
                        or "Claw mode: this EllesmereUI version lacks functions it needs. Update EllesmereUI. Nothing was changed.")
                end
                return
            end
            pcall(f.RegisterEvent, f, "PLAYER_SPECIALIZATION_CHANGED")
            f:RegisterEvent("UI_SCALE_CHANGED")
            f:RegisterEvent("DISPLAY_SIZE_CHANGED")
            f:RegisterEvent("PLAYER_LOGOUT") -- also on /reload: the probe of the final layout is saved
            EllesmereUI.WatchPad(cm, Follow)
            Follow(EllesmereUI.PadModeOn())
            C_Timer.After(8, function()
                if EllesmereUIDB.activeProfile == cm.NAME and not InCombatLockdown() then
                    cm.Remember()
                    cm.Refit()
                    cm.PlaceCast()
                    pcall(cm.Probe)
                end
            end)
        end)
    elseif event == "PLAYER_LOGOUT" then
        if EllesmereUIDB and EllesmereUIDB.activeProfile == cm.NAME then pcall(cm.Probe) end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        Recheck()
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        local w = waiting
        waiting = nil
        if w == "on" then cm.On() elseif w == "off" then cm.Off() elseif w == "fit" then Recheck() end
    end
end)
