-- Pet tips (hunters only): hovering a tameable beast lists the pet abilities
-- it teaches when you tame it, and where you stand with each rank:
--   gold    new for you, and this beast can teach it now
--   orange  new, but blocked: beast level too low for the rank, beast above
--           your level (cannot tame), or your level too low to learn it
--   grey    already learned, or a higher rank learned
--   dim     the teaching record is not verified
-- Data: PetTipsData.lua, generated from Pet Abilities Forever (MIT), only its
-- beast-to-rank records. Learned = the hunter knows the rank's learn spell.
local _, root = ...
local pt = {}
root.PetTips = pt

local issecret = issecretvalue or function() return false end
local function Clean(v) if not issecret(v) then return v end end

local GOLD, ORANGE, GREY, DIM = { 1, 0.84, 0.1 }, { 1, 0.5, 0.25 }, { 0.6, 0.6, 0.6 }, { 0.75, 0.7, 0.55 }

local IsKnown = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsSpellKnown
local function Known(spellID)
    if not spellID or spellID == 0 or not IsKnown then return false end
    local ok, known = pcall(IsKnown, spellID)
    return ok and Clean(known) == true
end

-- highest learned rank per ability name, fresh per tooltip
local function HighestKnown(ranks, name)
    local best = 0
    for _, r in ipairs(ranks) do
        if r[1] == name and r[2] > best and Known(r[4]) then best = r[2] end
    end
    return best
end

local function Line(tip, rank, need, beastLevel, hunterLevel, ranks, cache)
    local name, n, petLevel = rank[1], rank[2], rank[3]
    if cache[name] == nil then cache[name] = HighestKnown(ranks, name) end
    local have = cache[name]
    local label = name .. " " .. n
    local status, c
    if have >= n then
        status, c = have == n and "Learned" or "Rank " .. have .. " learned", GREY
    elseif need == 0 then
        status, c = "Not verified", DIM
    elseif beastLevel and beastLevel < petLevel then
        status, c = "Needs beast level " .. petLevel, ORANGE
    elseif beastLevel and hunterLevel and beastLevel > hunterLevel then
        status, c = "Tame at level " .. beastLevel, ORANGE
    elseif hunterLevel and hunterLevel < need then
        status, c = "Learn at level " .. need, ORANGE
    else
        status, c = "New", GOLD
    end
    tip:AddDoubleLine("  " .. label, status, c[1], c[2], c[3], c[1], c[2], c[3])
end

local function OnUnitTooltip(tip)
    if tip ~= GameTooltip or tip:IsForbidden() or InCombatLockdown() then return end
    local data = root.PetTipsData
    local ok, _, unit = pcall(tip.GetUnit, tip)
    unit = ok and Clean(unit)
    if type(unit) ~= "string" then return end
    local guid = Clean(UnitGUID(unit))
    local npc = type(guid) == "string" and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    local teaches = npc and data.npcs[npc]
    if not teaches or Clean(UnitIsDead(unit)) ~= false or Clean(UnitPlayerControlled(unit)) ~= false then return end
    local beastLevel, hunterLevel = Clean(UnitLevel(unit)), Clean(UnitLevel("player"))
    if type(beastLevel) ~= "number" or beastLevel < 1 then beastLevel = nil end
    if type(hunterLevel) ~= "number" then hunterLevel = nil end

    local list = {}
    for index, need in pairs(teaches) do list[#list + 1] = index end
    table.sort(list)
    tip:AddLine("Teaches your pet", root.ACCENT[1], root.ACCENT[2], root.ACCENT[3])
    local cache = {}
    for _, index in ipairs(list) do
        Line(tip, data.ranks[index], teaches[index], beastLevel, hunterLevel, data.ranks, cache)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if root.Off("PetTips", self) then return end
    local _, class = UnitClass("player")
    if class ~= "HUNTER" or not root.PetTipsData then return end
    if TooltipDataProcessor and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
        pt.hooked = true
    end
end)
