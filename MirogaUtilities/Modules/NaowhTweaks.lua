-- Naowh tweaks: small changes to Naowh Forever without touching its files.
--
-- Only in instances: Naowh's Buffs & Consumables row shows a stat scroll and
-- buff drinks (Kreeg's Stout, Rumsey Rum, Juju, Zanza: Naowh's "other"
-- group) everywhere its consumables show. Its "Show in the World" switch
-- covers food, flasks, elixirs and scrolls together, so this drops only
-- those icons outside dungeons and raids. Naowh's list builder
-- (NaowhForever.AuraBuffs.Buffs.Collect) is wrapped; its UI looks the
-- function up on every refresh, so the wrapper is used from then on.
local _, root = ...
local nt = {}
root.NaowhTweaks = nt

nt.DEFAULTS = { scrollsInstanceOnly = true, drinksInstanceOnly = true, rxpHide = true, noneInPvP = true,
    druidSelfOnly = true, dualUpgrades = true, bisFeral = true, xpMouseover = true,
    marketLedgerOnly = true, marketNoDock = true, askRandom = true,
    crispReminders = true, noBarTrinkets = true }

-- Druid buffs with another druid around: Naowh's group buff row (Mark of the
-- Wild) shows as soon as anyone in the group lacks it. With a second druid in
-- the group, druidSelfOnly keeps it only while it is missing on you. Naowh's
-- raid buff entries carry their family table as .key (class, spells).
local issecret = issecretvalue or function() return false end

function nt.OtherDruid()
    local n = GetNumGroupMembers() or 0
    if n <= 1 then return false end
    -- no unit comparison (UnitIsUnit can be secret): party1-4 never include
    -- you, and the raid roster's class token is plain, so druids are counted
    if not IsInRaid() then
        for i = 1, n - 1 do
            local _, class = UnitClass("party" .. i)
            if class and not issecret(class) and class == "DRUID" then return true end
        end
        return false
    end
    local _, mine = UnitClass("player")
    local druids = 0
    for i = 1, n do
        local _, _, _, _, _, class = GetRaidRosterInfo(i)
        if class and not issecret(class) and class == "DRUID" then druids = druids + 1 end
    end
    return druids > (mine == "DRUID" and 1 or 0)
end

function nt.PlayerHas(spells)
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not get then return false end
    for _, id in ipairs(spells) do
        local ok, aura = pcall(get, id)
        if ok and aura ~= nil and not issecret(aura) then return true end
    end
    return false
end

local function DruidFamily(entry)
    local family = type(entry) == "table" and entry.key
    return type(family) == "table" and family.class == "DRUID" and type(family.spells) == "table" and family or nil
end

-- Naowh has no PvP switch: in battlegrounds and arenas its reminders fall back
-- to the "World" settings. noneInPvP empties the whole row there (food,
-- flasks, scrolls, drinks, sleeping bag, buffs).
local function InPvP()
    local _, kind = IsInInstance()
    return kind == "pvp" or kind == "arena"
end

-- row key -> setting that keeps it to dungeons and raids
local INSTANCE_ONLY = { scroll = "scrollsInstanceOnly", other = "drinksInstanceOnly" }

local function InDungeonOrRaid()
    local inInstance, kind = IsInInstance()
    return inInstance and (kind == "party" or kind == "raid")
end

local function Buffs()
    local ns = _G.NaowhForever
    return ns and ns.AuraBuffs and ns.AuraBuffs.Buffs
end

function nt.HasNaowh()
    local buffs = Buffs()
    return buffs and type(buffs.Collect) == "function" or false
end

local wrapped = false
local function Wrap()
    if wrapped then return true end
    local buffs = Buffs()
    if not (buffs and type(buffs.Collect) == "function") then return false end
    local original = buffs.Collect
    buffs.Collect = function(...)
        return nt.Filter(original(...))
    end
    wrapped = true
    return true
end

-- Naowh's reminder list after our rules
function nt.Filter(list)
    local db = nt.db
    if type(list) == "table" and db and db.noneInPvP and InPvP() then
        for i = #list, 1, -1 do list[i] = nil end
        return list
    end
    if type(list) == "table" and db and not InDungeonOrRaid() then
        for i = #list, 1, -1 do
            local setting = type(list[i]) == "table" and INSTANCE_ONLY[list[i].key]
            if setting and db[setting] then table.remove(list, i) end
        end
    end
    if type(list) == "table" and db and db.druidSelfOnly then
        local other
        for i = #list, 1, -1 do
            local family = DruidFamily(list[i])
            if family then
                if other == nil then other = nt.OtherDruid() end
                if other and nt.PlayerHas(family.spells) then table.remove(list, i) end
            end
        end
    end
    return list
end

-- ---------------------------------------------------------------------------
-- RXP: Naowh's guide window (NaowhRXPWindow) replaces RXP's own list, and
-- /rxp hide only hides RXP's frames (arrow, list). This hides Naowh's window
-- along with them and brings it back with /rxp show.

local function RXPHidden()
    local rxp = _G.RXP
    local p = type(rxp) == "table" and type(rxp.settings) == "table" and rxp.settings.profile
    return type(p) == "table" and (p.showEnabled == false or p.hideGuideWindow == true) or false
end
nt.RXPHidden = RXPHidden

local windowHooked, toggleHooked = false, false
function nt.SyncRXP()
    local w = _G.NaowhRXPWindow
    if not (w and nt.db) then return end
    if not windowHooked then
        windowHooked = true
        w:HookScript("OnShow", function(self)
            if nt.db and nt.db.rxpHide and RXPHidden() then self:Hide() end
        end)
    end
    if not nt.db.rxpHide then return end
    if RXPHidden() then
        if w:IsShown() then w:Hide() end
    elseif not w:IsShown() and nt.rxpHidByUs then
        w:Show()
        local v2 = _G.RXP.v2
        if type(v2) == "table" and type(v2.UpdateGuideWindow) == "function" then pcall(v2.UpdateGuideWindow, v2) end
    end
    nt.rxpHidByUs = RXPHidden()
end

local function HookRXP()
    local settings = type(_G.RXP) == "table" and _G.RXP.settings
    if toggleHooked or type(settings) ~= "table" or type(settings.ToggleActive) ~= "function" then return end
    toggleHooked = true
    hooksecurefunc(settings, "ToggleActive", function() C_Timer.After(0, nt.SyncRXP) end)
end
nt.HookRXP = HookRXP

-- ---------------------------------------------------------------------------
-- Feral upgrades for bear AND cat: Naowh's Stat Weights (NaowhForever_BiS)
-- puts one "+N% upgrade" line on gear, for one spec. With dualUpgrades the
-- tooltip shows Feral Tank first and Feral DPS under it, each when it is an
-- upgrade (Naowh's own rule, 0.5 % and up), with Naowh's own math
-- (SW.BestGain) and look (Parts.UpgradeLine). Naowh's line, when it added one,
-- is rewritten in place, so nothing shows twice.
--
-- The Discord "Druid Classic" sim weights (Pawn strings) are imported once
-- into both specs through Naowh's own SW.Import, as its Import button does.
-- Naowh sums Dps and MeleeDps (both its "dps"), so MeleeDps is left out of
-- the strings here; Armor2 has no Naowh stat and is dropped by Naowh itself.
nt.TANK, nt.CAT = "feral-tank-druid", "feral-dps-druid"
nt.WEIGHTS_VERSION = "discord-2026-11-20"
nt.WEIGHTS = {
    [nt.TANK] = '( Pawn: v1: "Feral Bear": Class=Druid, Dps=3.09, CritRating=5.09, DefenseRating=0.88, Armor2=0.174, Agility=0.43, HasteRating=3.58, DodgeRating=1.29, Armor=0.17, ExpertiseRating=17.76, Strength=0.49, HitRating=6.88, Stamina=1, Ap=0.22 )',
    [nt.CAT] = '( Pawn: v1: "Feral Cat": Class=Druid, CritRating=7.08, Agility=0.65, HasteRating=3.93, Dps=2.14, Strength=0.59, ExpertiseRating=4.9, HitRating=5.21, Ap=0.24 )',
}

local function SW()
    local ns = _G.NaowhForever
    local sw = type(ns) == "table" and ns.StatWeights
    if type(sw) == "table" and type(sw.For) == "function" and type(sw.BestGain) == "function"
        and type(sw.Power) == "function" and type(sw.Spec) == "function" then return sw, ns end
    return nil
end
nt.StatWeights = SW

-- the Discord weights into Naowh's two feral specs; true when both took
function nt.ImportWeights(force)
    local sw = SW()
    if not (sw and type(sw.Import) == "function" and nt.db) then return false, "Naowh Stat Weights not loaded" end
    local _, class = UnitClass("player")
    if class ~= "DRUID" then return false, "not a druid" end
    if not force and nt.db.weightsImported == nt.WEIGHTS_VERSION then return true end
    for _, key in ipairs({ nt.TANK, nt.CAT }) do
        local ok, msg = sw.Import(nt.WEIGHTS[key], key)
        if not ok then return false, msg end
    end
    nt.db.weightsImported = nt.WEIGHTS_VERSION
    return true, "imported"
end

local function GainLine(sw, ns, key, id, link)
    local weights = sw.For(key)
    local spec = sw.Spec(key)
    if not (weights and spec) then return nil end
    local gain, partner = sw.BestGain(id, link, weights, sw.Power(weights))
    if not gain then return nil end
    local parts = ns.Shared and ns.Shared.Parts
    if parts and type(parts.UpgradeLine) == "function" then return parts.UpgradeLine(gain, spec.name, nil, partner) end
    return ("|cff40ff40+%d%% upgrade|r - %s"):format(math.floor(gain + 0.5), spec.name)
end

-- the tooltip's line index Naowh's own upgrade line sits on, if it added one
local function NaowhLine(tooltip, specName)
    local name = tooltip:GetName()
    if not (name and specName) then return nil end
    local n = tooltip:NumLines()
    for i = n, math.max(1, n - 4), -1 do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not issecret(text) and text:find(specName, 1, true) and text:find("%+%d+") then return i, fs end
    end
    return nil
end

function nt.OnItemTooltip(tooltip, data)
    if not (nt.db and nt.db.dualUpgrades) or tooltip:IsForbidden() then return end
    local sw, ns = SW()
    if not sw then return end
    local _, class = UnitClass("player")
    if class ~= "DRUID" then return end
    local id = data and data.id
    if not id or issecret(id) then return end
    local link
    if tooltip.GetItem then
        link = select(2, tooltip:GetItem())
        if link and issecret(link) then link = nil end
    end
    local tank = GainLine(sw, ns, nt.TANK, id, link)
    local cat = GainLine(sw, ns, nt.CAT, id, link)
    if not (tank or cat) then return end
    -- Naowh adds its active spec's line only while Stat Weights is on
    local active = sw.On and sw.On() and sw.ActiveSpec and sw.ActiveSpec()
    local activeSpec = (active == nt.TANK or active == nt.CAT) and sw.Spec(active)
    local _, fs = NaowhLine(tooltip, activeSpec and activeSpec.name)
    local lines = {}
    if tank then lines[#lines + 1] = tank end
    if cat then lines[#lines + 1] = cat end
    local first = 1
    if fs then fs:SetText(lines[1]); first = 2 end
    for i = first, #lines do tooltip:AddLine(lines[i]) end
    tooltip:Show()
end

local tooltipHooked = false
local function HookTooltips()
    if tooltipHooked or not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) then return end
    tooltipHooked = true
    -- after Naowh's own post-call (it installs at login), so its line is there to rewrite
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, nt.OnItemTooltip)
end
nt.HookTooltips = HookTooltips

-- ---------------------------------------------------------------------------
-- Feral BiS rankings: Naowh's BiS List ranks each slot from MythicSim,
-- wowsrc.com and ForeverChanges (ns.BiSData, 3 Nov 2026), which mixes
-- leveling gear into the top. With bisFeral its Feral Tank and Feral DPS
-- rankings start with better picks, Naowh's own list after them (no item
-- twice), so nothing it knew is lost:
--   cat:  wowsims/forever's Pre-Raid preset (JVMES, 18 Nov), then Wowhead's
--         Feral DPS pre-BiS (Lexolas, 18 Nov)
--   bear: Wowhead's Feral Tank BiS (L0uki, 18 Nov, ranked with the wowsims
--         bear), then the wowsims bear's level 60 set
-- Alliance only (Horde quest rewards left out). Naowh reads ns.BiSData on
-- every call, so the slots are changed in place; its files stay as they are.
-- Generate BiS List again afterwards so the Auto list picks from the new top.
nt.BIS_SOURCE = "21 Nov 2026 (wowsims + Wowhead)"
nt.BIS = {
    [nt.TANK] = {
        [16] = { 18531, 280059, 19323, 272848 },
        [1] = { 226801, 252485, 13404 },
        [3] = { 226798, 10783, 12927, 271955 },
        [15] = { 272415, 18413, 18511 },
        [5] = { 226804, 252484, 13378, 252483 },
        [9] = { 226796, 12966, 272754 },
        [10] = { 13258, 252549, 226802, 19049 },
        [6] = { 287040, 252475, 13252, 226797, 272396 },
        [7] = { 226799, 22750, 15065, 22749 },
        [8] = { 226803, 252470, 22472, 16459 },
        [11] = { 15855, 260216, 13373, 11669, 19325, 272408, 21202, 18879 },
        [2] = { 275736, 19491, 22150 },
        [18] = { 23198, 272428 },
        [13] = { 272437, 20071, 13965, 13966, 19120, 17904 },
    },
    [nt.CAT] = {
        [1] = { 8345, 226792, 279253, 12587, 11925, 11735, 13404 },
        [2] = { 19491, 18404 },
        [3] = { 271955, 15058, 20059, 22241, 14503, 226790, 272105 },
        [15] = { 18511, 13340, 11626, 272414, 20073, 22269 },
        [5] = { 252484, 252483 },
        [9] = { 19587, 270124 },
        [10] = { 19049, 21278 },
        [6] = { 272396 },
        [7] = { 15065, 15057 },
        [8] = { 12553 },
        [11] = { 19325, 275981, 272408 },
        [13] = { 19120, 270275, 13965, 280065 },
        [16] = { 19323, 21188 },
        [18] = { 272427, 220606 },
    },
}
-- Paladin Forever and Classic Discord: "Forever Prot Phase 1 BiS Lists (Raid)",
-- the pinned first post (WoWSims link, 15 Dec 2026), one item per slot
nt.BIS["protection-paladin"] = {
    [1] = { 250599 }, [2] = { 19426 }, [3] = { 226969 }, [15] = { 272411 }, [5] = { 226992 }, [9] = { 226985 },
    [10] = { 226990 }, [6] = { 226986 }, [7] = { 226988 }, [8] = { 287033 }, [11] = { 272409, 22339 },
    [13] = { 14557, 272437 }, [16] = { 22383 }, [17] = { 19321 }, [18] = { 23203 },
}
-- Fight Club Discord pins (WoWSims links, 16 Dec 2026): Fury "Current P1 BiS"
-- (dual wield), Arms the same armor with a two-hander
local WARRIOR_ARMOR = {
    [1] = { 278488 }, [2] = { 279498 }, [3] = { 280903 }, [15] = { 278412 }, [5] = { 278452 }, [9] = { 278977 },
    [10] = { 278537 }, [6] = { 278308 }, [7] = { 278486 }, [8] = { 280900 }, [11] = { 278311, 280212 },
    [13] = { 22321, 11815 }, [18] = { 278666 },
}
local function WithWeapons(weapons)
    local out = {}
    for slot, list in pairs(WARRIOR_ARMOR) do out[slot] = list end
    for slot, list in pairs(weapons) do out[slot] = list end
    return out
end
nt.BIS["fury-warrior"] = WithWeapons({ [16] = { 17068 }, [17] = { 278218 } })
nt.BIS["arms-warrior"] = WithWeapons({ [16] = { 272851 } })
-- Classic Hunter Lodge #forever-pve pin (Neteyes, 11 Dec): raid BiS per playstyle,
-- toxickevinferm.github.io/hunter-guide/raid (WoWSims, 15 Dec 2026); first the
-- sim's pick, then its next best within 15 DPS. SV = Normal weave, MM = Turret + pet.
nt.BIS["survival-hunter"] = { [1] = { 280898 }, [2] = { 278271, 18404, 278298, 15411 }, [3] = { 280897, 273902 }, [5] = { 280896 }, [6] = { 278308 }, [7] = { 278436, 22673, 278294, 280895 }, [8] = { 280894 }, [9] = { 278499, 278502, 278435, 19587 }, [10] = { 280893, 273901 }, [11] = { 278433, 19325, 272408, 260217, 278426, 278311 }, [13] = { 22321, 19120, 13965, 16022, 280065, 278304 }, [15] = { 278259, 278962, 13340, 278215 }, [16] = { 278614 }, [18] = { 278219, 272599, 272595, 2099 } }
nt.BIS["marksmanship-hunter"] = { [1] = { 252605, 280898, 278488, 279253 }, [2] = { 278271, 15411, 18404, 278298 }, [3] = { 280897, 273902, 272106, 272105 }, [5] = { 252483, 278935, 278275, 278509 }, [6] = { 278308 }, [7] = { 278436, 22673, 280895 }, [8] = { 280894, 278444, 273903 }, [9] = { 278499, 278502, 18296, 278435 }, [10] = { 278205, 280209, 280893, 273901 }, [11] = { 278433, 19325, 260217, 18403, 13098, 278426, 272408, 18500 }, [13] = { 13965, 22321, 16022, 19120, 280065 }, [15] = { 278962, 18204, 278259, 272414 }, [16] = { 278669, 278224, 272684, 272597 }, [18] = { 278219, 272594, 278666, 272599 } }
nt.BIS["beast-mastery-hunter"] = { [1] = { 280898, 252605 }, [2] = { 18404, 278298, 278271, 22340 }, [3] = { 280897, 273902 }, [5] = { 280896, 278275 }, [6] = { 278308, 22232 }, [7] = { 278436, 22673, 278294, 280895 }, [8] = { 280894, 273903 }, [9] = { 278499, 278502, 18296, 278435 }, [10] = { 280893, 273901, 278205 }, [11] = { 278433, 19325, 260217, 18403, 13098, 278426, 272408, 278311 }, [13] = { 16022, 13965, 19120, 22321, 280065 }, [15] = { 278962, 18204, 278259, 272414 }, [16] = { 278669, 278224 }, [18] = { 272594, 278219, 278666, 15296 } }
nt.BIS_UPDATED = { ["protection-paladin"] = "15 Dec 2026 (Discord P1 raid)",
    ["fury-warrior"] = "16 Dec 2026 (Fight Club P1)", ["arms-warrior"] = "16 Dec 2026 (Fight Club P1)",
    ["survival-hunter"] = "15 Dec 2026 (Hunter Lodge raid)", ["marksmanship-hunter"] = "15 Dec 2026 (Hunter Lodge raid)",
    ["beast-mastery-hunter"] = "15 Dec 2026 (Hunter Lodge raid)" }
-- rings and trinkets: the second slot ranks the same items
for _, picks in pairs(nt.BIS) do picks[12], picks[14] = picks[11], picks[13] end
-- where they come from, for items Naowh has no source for
nt.BIS_SOURCES = {
    [18531] = "Gordok Tribute · Dire Maul North", [280059] = "Bonesnout the Unbroken", [19323] = "Stormpike Guard",
    [226801] = "Tier 0.5 quest chain", [226798] = "Tier 0.5 quest chain", [226804] = "Tier 0.5 quest chain",
    [226796] = "Tier 0.5 · Wildheart Bracers + An Earnest Proposition", [226802] = "Tier 0.5 quest chain",
    [226797] = "Tier 0.5 quest chain", [226799] = "Tier 0.5 quest chain", [226803] = "Tier 0.5 quest chain",
    [226792] = "Tier 0.5 quest chain", [226790] = "Tier 0.5 quest chain",
    [252485] = "BoE · Auction House", [272415] = "75 Tarnished Undermine Real", [272414] = "75 Tarnished Undermine Real",
    [272408] = "75 Tarnished Undermine Real", [272437] = "120 Tarnished Undermine Real", [272428] = "50 Tarnished Undermine Real",
    [272396] = "Pix Xizzix · 100 Tarnished Undermine Real", [252484] = "Leatherworking", [252549] = "Leatherworking",
    [252475] = "Leatherworking", [252470] = "Leatherworking", [279253] = "Leatherworking", [15058] = "Leatherworking",
    [21278] = "Leatherworking", [15057] = "Leatherworking", [15065] = "Leatherworking",
    [287040] = "The Shaper's Terrace · zone drop", [15855] = "Quest · Hidden Treasures", [260216] = "Quest · Blackmaw Reclamation",
    [275736] = "Quest · Work Well Done", [19491] = "Darkmoon Faire · 1200 tickets", [22150] = "Quest · Falrin's Vendetta",
    [13965] = "Quest · General Drakkisath's Demise", [13966] = "Quest · General Drakkisath's Demise",
    [19120] = "Quest · Saving Sharpbeak", [20071] = "League of Arathor", [20059] = "League of Arathor", [20073] = "League of Arathor",
    [22750] = "Silverwing Sentinels · Exalted", [19325] = "Stormpike Guard · Exalted", [271955] = "Theramore Expeditionary Force · Exalted",
    [270124] = "Quest · Dire Maul", [280065] = "Blackmaw Behemoth", [220606] = "Enchanting", [12553] = "Zone drop · Blackrock Depths",
}

local bisSaved     -- [key] = { slots = original lists, trinkets = ..., updated = ... }

function nt.BiSData()
    local ns = _G.NaowhForever
    local data = type(ns) == "table" and ns.BiSData
    if type(data) == "table" and type(data.specs) == "table" then return data end
    return nil
end

local function Merge(first, rest)
    local out, seen = {}, {}
    for _, list in ipairs({ first or {}, rest or {} }) do
        for _, id in ipairs(list) do
            if not seen[id] then seen[id] = true; out[#out + 1] = id end
        end
    end
    return out
end

-- puts the better rankings in front (on) or Naowh's own back (off); true when done
function nt.ApplyBiS(on)
    local data = nt.BiSData()
    if not data then return false end
    for _, spec in ipairs(data.specs) do
        local picks = nt.BIS[spec.key]
        if picks and type(spec.slots) == "table" then
            if on and not bisSaved then bisSaved = {} end
            if on and not bisSaved[spec.key] then
                local old = { slots = {}, trinkets = spec.trinkets, updated = spec.updated }
                for slot, list in pairs(spec.slots) do old.slots[slot] = list end
                bisSaved[spec.key] = old
                for slot, first in pairs(picks) do spec.slots[slot] = Merge(first, old.slots[slot]) end
                if spec.trinkets then spec.trinkets = Merge(picks[13], spec.trinkets) end
                spec.updated = nt.BIS_UPDATED[spec.key] or nt.BIS_SOURCE
            elseif not on and bisSaved and bisSaved[spec.key] then
                local old = bisSaved[spec.key]
                for slot in pairs(picks) do spec.slots[slot] = old.slots[slot] end
                spec.trinkets, spec.updated = old.trinkets, old.updated
                bisSaved[spec.key] = nil
            end
        end
    end
    if on and type(data.sources) == "table" then
        for id, where in pairs(nt.BIS_SOURCES) do
            if data.sources[id] == nil then data.sources[id] = where end
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Naowh's XP bar (NaowhForever_QoL, frame NaowhForeverXPBar) only fades its
-- texts on mouseover (xpBarTextsHover); the bar itself always shows. With
-- xpMouseover the whole bar sits at alpha 0 and fades in while the mouse is
-- over it (its hit rect, which Naowh widens for the texts around it). A
-- frame at alpha 0 still takes the mouse, so Naowh's own hover breakdown and
-- buttons work as before.
--
-- The reputation bars fade together with it, over any of them all show:
-- Naowh's own (NaowhForeverRepBar, newer NaowhForever_QoL) and EllesmereUI's
-- (EllesmereEAB_RepBar). EUI sets its alpha on every update, so a SetAlpha
-- hook puts ours back. No polling while hidden: OnEnter of any bar wakes the
-- fade (the rep bars get mouse motion only, clicks still go through them); while shown or fading the mouse is checked every frame, and
-- the watch stops once both are hidden again.
nt.XP_FADE = 0.15

local xpHooked, xpWatch, xpAlpha = false, nil, 1
local alphaHooked, enterHooked = {}, {}
local settingAlpha = false

local function XPBar() return _G.NaowhForeverXPBar end

local REP_BARS = { "NaowhForeverRepBar", "EllesmereEAB_RepBar" }

local function RepBars()
    local list = {}
    for _, name in ipairs(REP_BARS) do
        local f = _G[name]
        if type(f) == "table" and f.SetAlpha then list[#list + 1] = f end
    end
    return list
end

local function MouseOverBar(bar)
    local l, r, t, b = bar:GetHitRectInsets()
    -- IsMouseOver takes offsets: top, bottom, left, right (outward positive)
    return bar:IsMouseOver(-(t or 0), b or 0, l or 0, -(r or 0))
end

local function On() return nt.db and nt.db.xpMouseover end

local function MouseOverAny()
    local bar = XPBar()
    if bar and bar:IsShown() and MouseOverBar(bar) then return true end
    for _, rep in ipairs(RepBars()) do
        if rep:IsShown() and rep:IsMouseOver() then return true end
    end
    return false
end

local function Apply(a)
    xpAlpha = a
    settingAlpha = true
    local bar = XPBar()
    if bar then bar:SetAlpha(a) end
    for _, rep in ipairs(RepBars()) do rep:SetAlpha(a) end
    settingAlpha = false
end

-- EUI sets the alpha back: ours again
local function KeepAlpha(self)
    if settingAlpha or not On() or self:GetAlpha() == xpAlpha then return end
    settingAlpha = true
    self:SetAlpha(xpAlpha)
    settingAlpha = false
end

local function Step(_, elapsed)
    local want = (not On() or MouseOverAny()) and 1 or 0
    local a = xpAlpha
    if a < want then a = math.min(want, a + elapsed / nt.XP_FADE)
    elseif a > want then a = math.max(want, a - elapsed / nt.XP_FADE) end
    if a ~= xpAlpha then Apply(a) end
    if a == 0 and want == 0 then xpWatch:SetScript("OnUpdate", nil) end
end

local function Wake()
    if On() and xpWatch then xpWatch:SetScript("OnUpdate", Step) end
end
nt.WakeXPBar = Wake

local function HookEnter(f)
    if enterHooked[f] or not f.HookScript then return end
    enterHooked[f] = true
    f:HookScript("OnEnter", Wake)
end

function nt.SyncXPBar()
    local bar, reps = XPBar(), RepBars()
    if not bar and #reps == 0 then return false end
    if not xpWatch then xpWatch = CreateFrame("Frame") end
    if bar and not xpHooked then
        xpHooked = true
        bar:HookScript("OnShow", function(self) if On() then self:SetAlpha(xpAlpha) end end)
    end
    if bar then HookEnter(bar) end
    for _, rep in ipairs(reps) do
        if not alphaHooked[rep] and hooksecurefunc then
            alphaHooked[rep] = true
            hooksecurefunc(rep, "SetAlpha", KeepAlpha)
        end
        -- the rep bars may not take the mouse: motion only, so OnEnter fires
        if rep.SetMouseMotionEnabled then pcall(rep.SetMouseMotionEnabled, rep, true) end
        HookEnter(rep)
    end
    if On() then
        if MouseOverAny() then Wake() else Apply(0); xpWatch:SetScript("OnUpdate", nil) end
    else
        xpWatch:SetScript("OnUpdate", nil)
        Apply(1)
    end
    return true
end

-- Money log (ElvUI-style): a LibDataBroker launcher, so Naowh's Top Bar can
-- take it (its card's + lists every broker with an icon). Hover: what this
-- session earned, spent and the net. Session = since login or /reload.
-- Left-click opens Naowh's Ledger, right-click resets the session.
local money = { earned = 0, spent = 0 }
nt.money = money

function nt.MoneyChange(now)
    -- a secret read is skipped, not stored: the next readable one carries the diff
    if type(now) ~= "number" or issecret(now) then return end
    local last = money.last
    money.last = now
    if not last then return end
    if now > last then money.earned = money.earned + (now - last)
    elseif now < last then money.spent = money.spent + (last - now) end
end

-- coins as colored letters: inline coin icons measure too narrow in Naowh's scaled tooltip and overflow its edge
local function Coins(c)
    c = math.floor(c + 0.5)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. "|cffffd700g|r" end
    if s > 0 or g > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    out[#out + 1] = k .. "|cffeda55fc|r"
    return table.concat(out, " ")
end
nt.Coins = Coins

function nt.MoneyTooltip(tt)
    tt:AddLine("Money log")
    tt:AddDoubleLine("Earned", Coins(money.earned), 0.8, 0.8, 0.8, 0, 1, 0)
    tt:AddDoubleLine("Spent", Coins(money.spent), 0.8, 0.8, 0.8, 1, 0.3, 0.3)
    local net = money.earned - money.spent
    if net >= 0 then
        tt:AddDoubleLine("Profit", Coins(net), 1, 1, 1, 0, 1, 0)
    else
        tt:AddDoubleLine("Deficit", "-" .. Coins(-net), 1, 1, 1, 1, 0.3, 0.3)
    end
    if money.last then tt:AddDoubleLine("Gold", Coins(money.last), 0.8, 0.8, 0.8, 1, 1, 1) end
    tt:AddLine(" ")
    tt:AddDoubleLine("Left-click", "Naowh Ledger", 0.5, 0.5, 0.5, 0.5, 0.5, 0.5)
    tt:AddDoubleLine("Right-click", "Reset session", 0.5, 0.5, 0.5, 0.5, 0.5, 0.5)
end

function nt.MoneyClick(_, button)
    if button == "RightButton" then
        money.earned, money.spent = 0, 0
        return
    end
    local w = NaowhForever and NaowhForever.Market and NaowhForever.Market.Window
    if w and w.Open then pcall(w.Open, "ledger") end
end

local function MoneyLauncher()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if not ldb or ldb:GetDataObjectByName("MirogaMoneyLog") then return end
    ldb:NewDataObject("MirogaMoneyLog", {
        type = "launcher",
        label = "Money log",
        icon = "Interface\\Icons\\INV_Misc_Coin_01",
        OnClick = nt.MoneyClick,
        OnTooltipShow = nt.MoneyTooltip,
    })
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_MONEY")
    f:SetScript("OnEvent", function() nt.MoneyChange(GetMoney()) end)
    nt.MoneyChange(GetMoney())
end

-- ---------------------------------------------------------------------------
-- The Market at the auction house: Naowh adds six tabs under Blizzard's (Farm, Price
-- Graph, Reagents, Ledger, Writs, Groups) and a panel beside the AH (Sell, My Auctions,
-- Buy). marketLedgerOnly keeps only the Ledger tab: Naowh's tab row builder
-- (Market.HouseTabs.New) gets only that page. marketNoDock closes the panel with its own
-- close button whenever it shows (Naowh builds it with Parts.Panel("The Market")).
-- Naowh's own "enabled" switch is left alone: it would stop the Ledger's gold record too.
-- The tab row is built once per session: a change of marketLedgerOnly shows after a reload.

local marketWrapped = false
function nt.WrapMarket()
    local ns = _G.NaowhForever
    local market = type(ns) == "table" and ns.Market
    local tabs = type(market) == "table" and market.HouseTabs
    local parts = type(ns) == "table" and ns.Shared and ns.Shared.Parts
    if marketWrapped or type(tabs) ~= "table" or type(tabs.New) ~= "function"
        or type(parts) ~= "table" or type(parts.Panel) ~= "function" then return false end
    marketWrapped = true
    local newRow = tabs.New
    tabs.New = function(parent, pages, onClick)
        if nt.db and nt.db.marketLedgerOnly and type(pages) == "table" then
            local keep = {}
            for _, page in pairs(pages) do
                if type(page) == "table" and page.key == "ledger" then keep[1] = page end
            end
            pages = keep
        end
        return newRow(parent, pages, onClick)
    end
    local panel = parts.Panel
    parts.Panel = function(title, ...)
        local frame = panel(title, ...)
        if title == "The Market" and type(frame) == "table" and frame.HookScript then
            local function Close(self)
                if nt.db and nt.db.marketNoDock and self.close then
                    C_Timer.After(0, function() if self:IsShown() then self.close:Click() end end)
                end
            end
            frame:HookScript("OnShow", Close)
            -- a new frame is shown already: its first Show() fires no OnShow
            Close(frame)
        end
        return frame
    end
    return true
end

-- Buff reminder frames: at a UI scale like 0.63 Naowh's glow line is thinner than a pixel, or
-- the icon an odd number of pixels high, and the line at the bottom is lost. So: a line of
-- exactly one pixel and an even icon size. Written into Naowh's own settings, only when they differ.
function nt.CrispReminders()
    local ns = _G.NaowhForever
    local S = type(ns) == "table" and ns.AuraBuffSettings
    if not (nt.db and nt.db.crispReminders and S and S.Get and S.Set and ns.OnePixel) then return end
    local one, line, size = ns.OnePixel(UIParent), S.Get("buffGlowThickness"), S.Get("iconSize")
    if type(one) ~= "number" or one <= 0 or type(size) ~= "number" then return end
    if type(line) ~= "number" or math.abs(line - one) > 0.001 then S.Set("buffGlowThickness", one) end
    local even = size
    while math.floor(even / one + 0.5) % 2 == 1 do even = even + 1 end
    if even ~= size then S.Set("iconSize", even) end
end

-- EllesmereUI's cooldown bars without the two trinket slots (-13, -14), in every profile and
-- spec. Runs while loading, before EllesmereUI builds its bars, so an update can't bring them back.
function nt.DropBarTrinkets()
    local all = type(EllesmereUIDB) == "table" and EllesmereUIDB.spellAssignments
    for _, profile in pairs(all and all.profiles or {}) do
        for _, spec in pairs(profile.specProfiles or {}) do
            for _, bar in pairs(spec.barSpells or {}) do
                local list = type(bar) == "table" and bar.assignedSpells or {}
                for i = #list, 1, -1 do
                    if list[i] == -13 or list[i] == -14 then table.remove(list, i) end
                end
            end
        end
    end
end

function nt.Set(key, value)
    if not nt.db then return end
    nt.db[key] = value
    if key == "rxpHide" then nt.rxpHidByUs = RXPHidden(); nt.SyncRXP() end
    if key == "bisFeral" then nt.ApplyBiS(value and true or false) end
    if key == "xpMouseover" then nt.SyncXPBar() end
    if key == "crispReminders" then nt.CrispReminders() end
end

-- ---------------------------------------------------------------------------
-- Stat weights from the class Discords: a Pawn string (or WoWSims EP export, or
-- Naowh's own NFSW1 line) per spec, written into Naowh's Stat Weights through
-- its own SW.Import whenever the text changed. Discord defaults below; a string
-- pasted in /mu replaces them. Feral bear/cat stay on nt.WEIGHTS above.
nt.DISCORD_WEIGHTS = {
    -- WoWSims Forever EP presets (18 Dec 2026; the sim the class Discords pin): Hunter SV = Weave,
    -- BM/MM = Turret; Warrior Pre-BiS Fury / Arms / Balanced (hit still counts while gearing); Ret = Unsealed Wrath
    ["beast-mastery-hunter"] = '( WoWSims: v1: "WoWSims Turret EP": Class=Hunter, Agility=1, Intellect=0.81, Rap=0.34, HitRating=13.2, CritRating=12.18, HasteRating=7.1, ArmorPenetration=0.12, Mp5=0.66, RangedDps=3.29 )',
    ["marksmanship-hunter"] = '( WoWSims: v1: "WoWSims Turret EP": Class=Hunter, Agility=1, Intellect=0.81, Rap=0.34, HitRating=13.2, CritRating=12.18, HasteRating=7.1, ArmorPenetration=0.12, Mp5=0.66, RangedDps=3.29 )',
    ["survival-hunter"] = '( WoWSims: v1: "WoWSims Weave EP": Class=Hunter, Strength=0.22, Agility=1, Intellect=0.44, Ap=0.2, Rap=0.19, HitRating=14.3, CritRating=11.62, HasteRating=5.2, ArmorPenetration=0.14, ExpertiseRating=6.4, Mp5=0.1, MainHandDps=2.93, RangedDps=1.63 )',
    ["arms-warrior"] = '( WoWSims: v1: "WoWSims Pre-BiS Arms EP": Class=Warrior, Strength=2.2, Agility=1.76, Ap=1, HitRating=50.3, CritRating=32.48, HasteRating=12.9, ArmorPenetration=0.46, ExpertiseRating=15.7, MainHandDps=16.71 )',
    ["fury-warrior"] = '( WoWSims: v1: "WoWSims Pre-BiS Fury EP": Class=Warrior, Strength=2.2, Agility=1.7, Ap=1, HitRating=16.9, CritRating=31.64, HasteRating=17.6, ArmorPenetration=0.39, ExpertiseRating=23.5, MainHandDps=12.59 )',
    ["protection-warrior"] = '( WoWSims: v1: "WoWSims Pre-BiS Balanced EP": Class=Warrior, Strength=0.63, Agility=0.58, Stamina=1.15, Ap=0.27, HitRating=0.4, CritRating=6.02, HasteRating=2.6, ArmorPenetration=0.11, ExpertiseRating=20.6, DefenseRating=0.41, BlockValue=0.8, DodgeRating=1.32, Armor=0.07, MainHandDps=1.38 )',
    ["retribution-paladin"] = '( WoWSims: v1: "WoWSims Unsealed Wrath EP": Class=Paladin, Strength=2.4, Agility=1.91, Intellect=1.48, SpellDamage=1.95, HolySpellDamage=1.59, Ap=1, HitRating=77.6, CritRating=38.36, HasteRating=35.3, ArmorPenetration=0.23, ExpertiseRating=54.5, Mp5=0.01, MainHandDps=14.14 )',
    -- MythicSim (mythicsim.com/wow-forever/stat-priority, 27 Dec 2026, after the mage buffs), hit/crit/haste per percent.
    -- Fire's haste is below zero there; Frost's hit is Naowh's, as the page's build is all but capped and Naowh stops at the cap itself
    ["arcane-mage"] = '( Pawn: v1: "MythicSim Arcane": Class=Mage, SpellDamage=1, ArcaneSpellDamage=0.57, FireSpellDamage=0.43, Intellect=0.87, Spirit=0.65, Mp5=0.61, SpellHitRating=19, SpellCritRating=12, HasteRating=5.6, Stamina=0.05, Armor=0.005 )',
    ["fire-mage"] = '( Pawn: v1: "MythicSim Fire": Class=Mage, SpellDamage=1, FireSpellDamage=0.87, ArcaneSpellDamage=0.13, Intellect=0.44, Spirit=0.26, Mp5=0.31, SpellHitRating=17, SpellCritRating=12, Stamina=0.05, Armor=0.005 )',
    ["frost-mage"] = '( Pawn: v1: "MythicSim Frost": Class=Mage, SpellDamage=1, FrostSpellDamage=0.84, ArcaneSpellDamage=0.15, Intellect=0.43, Spirit=0.18, Mp5=0.48, SpellHitRating=16.8, SpellCritRating=9.4, HasteRating=9.5, Stamina=0.05, Armor=0.005 )',
    -- Paladin Forever and Classic Discord, thread "Pawn string (Prot, Forever)", level 40+ (9 Dec 2026)
    ["protection-paladin"] = '( Pawn: v1: "Bluedawn Prot Forever": Class=Paladin, Intellect=0.3, Dps=0.1, Agility=0.05, ExpertiseRating=0.5, MasteryRating=1, ArmorPenetration=0.3375, Strength=0.1, ParryRating=0.5, AllResist=1, Mp5=0.1, Ap=0.05, CritRating=0.1, IsMail=X, Armor=0.02, MetaSocketEffect=36, BlockRating=2, HitRating=0.5, HolySpellDamage=1, IsCloth=X, DefenseRating=0.3, IsLeather=X, DodgeRating=0.5, Stamina=1, BlockValue=0.15, Speed=-1, SpellDamage=1 )',
}

function nt.ClassSpecs()
    local sw = SW()
    return sw and type(sw.ClassSpecs) == "function" and sw.ClassSpecs() or {}
end

function nt.WeightText(key)
    local own = nt.db and nt.db.weights and nt.db.weights[key]
    if own and own ~= "" then return own end
    return nt.DISCORD_WEIGHTS[key]
end

-- writes every changed text into Naowh; returns how many took
function nt.ApplyWeights(force, only)
    local sw = SW()
    if not (sw and type(sw.Import) == "function" and nt.db) then return 0, "Naowh Stat Weights not loaded" end
    nt.db.weightsApplied = nt.db.weightsApplied or {}
    local n, err = 0, nil
    for _, spec in ipairs(nt.ClassSpecs()) do
        local key, text = spec.key, nt.WeightText(spec.key)
        if text and (not only or only == key) and (force or nt.db.weightsApplied[key] ~= text) then
            local ok, msg = sw.Import(text, key)
            if ok then nt.db.weightsApplied[key] = text; n = n + 1 else err = msg end
        end
    end
    return n, err
end

function nt.SetWeights(key, text)
    if not nt.db then return false, "off" end
    text = strtrim(text or "")
    nt.db.weights = nt.db.weights or {}
    nt.db.weights[key] = text ~= "" and text or nil
    local n, err = nt.ApplyWeights(true, key)
    return n > 0, err
end

-- Which of your class's specs get a line on gear tooltips (Naowh's "All Specs
-- on Tooltips"): Naowh asks SW.ClassSpecs() for them while it builds the
-- tooltip, so for that moment only (a pre-call on, our post-call off) the list
-- leaves out the specs you switched off. Your active spec always shows.
local inTooltip, classSpecsHooked = false, false
function nt.TipSpecOn(key) return not (nt.db and nt.db.tipHidden and nt.db.tipHidden[key]) end
function nt.SetTipSpec(key, on)
    if not nt.db then return end
    nt.db.tipHidden = nt.db.tipHidden or {}
    nt.db.tipHidden[key] = (not on) or nil
end
local function HookClassSpecs()
    local sw = SW()
    if classSpecsHooked or not (sw and type(sw.ClassSpecs) == "function") then return end
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPreCall) then return end
    classSpecsHooked = true
    local original = sw.ClassSpecs
    local filtered = {}
    sw.ClassSpecs = function(...)
        local list = original(...)
        if not inTooltip or not (nt.db and nt.db.tipHidden) or not next(nt.db.tipHidden) then return list end
        wipe(filtered)
        for _, spec in ipairs(list) do
            if not nt.db.tipHidden[spec.key] then filtered[#filtered + 1] = spec end
        end
        return filtered
    end
    TooltipDataProcessor.AddTooltipPreCall(Enum.TooltipDataType.Item, function() inTooltip = true end)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function() inTooltip = false end)
end

-- ---------------------------------------------------------------------------
-- Group Finder "Ask to Join": Naowh whispers one fixed line. With askRandom a
-- friendlier one is picked at random each time; Naowh fills %spec%, %class%,
-- %level% and %role% as before. Its own text comes back right after.
nt.ASK_LINES = {
    "Hey! %spec% %class% here, level %level%. Got room for one more? :)",
    "Hi there! Level %level% %spec% %class%, happy to join if you still have a spot.",
    "Hey, still looking for a %role%? %spec% %class%, %level%, ready to go.",
    "Hi! Would love to tag along: %spec% %class%, level %level%.",
    "Heya, %level% %spec% %class% here. Mind if I join? Ready when you are!",
    "Hey! If there's a spot left, I'm in: %spec% %class%, level %level%.",
}
local askHooked, lastAsk = false, nil
function nt.HookAsk()
    local ns = _G.NaowhForever
    local gf = type(ns) == "table" and ns.GroupFinder
    local w, set = gf and gf.Whispers, gf and gf.Settings
    if askHooked or not (w and type(w.Ask) == "function" and set and type(set.Get) == "function") then return end
    askHooked = true
    local original = w.Ask
    w.Ask = function(entry, ...)
        if not (nt.db and nt.db.askRandom) or type(set.Set) ~= "function" then return original(entry, ...) end
        local own = set.Get("askMessage")
        local pick
        repeat pick = math.random(#nt.ASK_LINES) until pick ~= lastAsk or #nt.ASK_LINES < 2
        lastAsk = pick
        set.Set("askMessage", nt.ASK_LINES[pick])
        local ok, a, b = pcall(original, entry, ...)
        set.Set("askMessage", own)
        if not ok then error(a, 0) end
        return a, b
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon == "MirogaUtilities" then
            if root.Off("NaowhTweaks", self) then return end
            nt.db = root.DB("MirogaUtilitiesDB", "naowh", nt.DEFAULTS)
            if nt.db.noBarTrinkets then nt.DropBarTrinkets() end
        elseif addon == "NaowhForever_Combat" then
            Wrap()
        elseif addon == "NaowhForever_Utilities" then
            if nt.db then nt.HookAsk() end
        elseif addon == "NaowhForever_BiS" then
            if nt.db and nt.db.bisFeral then nt.ApplyBiS(true) end
        end
        return
    end
    -- PLAYER_LOGIN: Naowh's modules are loaded by now
    Wrap()
    if not nt.db then return end
    nt.WrapMarket()
    MoneyLauncher()
    if nt.db.bisFeral then nt.ApplyBiS(true) end
    HookRXP()
    C_Timer.After(2, function()
        HookTooltips()
        HookClassSpecs()
        nt.HookAsk()
        nt.CrispReminders()
        -- Naowh applies again after a profile change
        if NaowhForever and NaowhForever.OnApply then NaowhForever.OnApply(nt.CrispReminders) end
        local n = nt.ApplyWeights(false)
        if n > 0 then root.Say(("Stat weights put into Naowh's Stat Weights (%d spec%s)."):format(n, n == 1 and "" or "s")) end
        local ok, msg = nt.ImportWeights(false)
        if ok and msg == "imported" then root.Say("Discord feral weights (bear + cat) imported into Naowh's Stat Weights.") end
    end)
    -- Naowh builds its window (and its XP bar) a moment after login
    for _, delay in ipairs({ 2, 6, 15 }) do
        C_Timer.After(delay, nt.SyncRXP)
        C_Timer.After(delay, nt.SyncXPBar)
    end
end)
