-- Ready-made lists in Naowh's BiS List window, next to your own: "Discord <spec>" (the picks in
-- nt.BIS), "Wowhead <spec>" (its Forever guides) and, for an Alliance paladin, "Prot Leveling
-- 10-20 (Dungeons)" and up, only drops and quest rewards of the dungeons on his RXP route (librams from anywhere). A mage gets
-- "WoWSims <spec>" instead of a Discord list and "<spec> Leveling 10-20" and up (Alliance). They go into Naowh's own store (AccountSettings().bisLists) as
-- lists for one spec, like its Load Pre-raid BiS does; the list you use stays selected. Each is
-- added once per VERSION: one you deleted stays gone until "Add again" in /mu.
local _, root = ...
local nt = root.NaowhTweaks

nt.BIS_LISTS_VERSION = "2026-12-23"
nt.BIS_LEVELING_VERSION = "2026-12-27"     -- own version: a new route leaves the other lists alone
local PROT = "protection-paladin"
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local FIRST_OF_PAIR = { [12] = 11, [14] = 13 }
-- nt.BIS also ranks both ferals, from wowsims and Wowhead instead of a Discord
local NOT_DISCORD = { [nt.TANK] = true, [nt.CAT] = true }

local function Naowh()
    local ns = _G.NaowhForever
    local B = type(ns) == "table" and ns.BiS
    if B and B.Lists and B.Rankings and ns.AccountSettings and ns.StatWeights and ns.Shared then return ns, B end
end

-- ranked ids per slot -> Naowh's best (slots) and backups (extra)
function nt.BisPicks(ns, ranked)
    local R, Items = ns.BiS.Rankings, ns.Shared.Items
    local slots, extra = {}, {}
    for _, slot in ipairs(SLOTS) do
        local first = FIRST_OF_PAIR[slot]
        local rest = {}
        for _, id in ipairs(ranked[first or slot] or {}) do
            if id ~= slots[first] and C_Item.GetItemInfoInstant(id) and not R.OtherSide(id) and not R.OtherClass(id) then
                if slots[slot] then rest[#rest + 1] = id else slots[slot] = id end
            end
        end
        extra[slot] = rest[1] and rest or nil
    end
    -- the second ring or trinket is no backup of the first
    for second, first in pairs(FIRST_OF_PAIR) do
        local rest = extra[first]
        if rest and rest[1] == slots[second] then
            table.remove(rest, 1)
            if not rest[1] then extra[first] = nil end
        end
    end
    if slots[16] and Items.IsTwoHand(slots[16]) then slots[17], extra[17] = nil, nil end
    return slots, extra
end

local function Wanted(ns, B)
    local out = {}
    for _, spec in ipairs(B.Rankings.ClassSpecs()) do
        local short = B.Lists.SpecShort(spec)
        if spec.key == PROT and ns.StatWeights.Faction() == "Alliance" then
            for _, b in ipairs(root.BisListsData.protLeveling) do
                out[#out + 1] = { key = "leveling-" .. b.top, version = nt.BIS_LEVELING_VERSION, spec = spec.key, ranked = b.slots,
                    name = ("Prot Leveling %d-%d (Dungeons)"):format(b.low, b.top) }
            end
        end
        if ns.StatWeights.Faction() == "Alliance" then
            for _, b in ipairs(root.BisListsData.mageLeveling[spec.key] or {}) do
                out[#out + 1] = { key = ("leveling-%s-%d"):format(spec.key, b.top), version = nt.BIS_LEVELING_VERSION, spec = spec.key, ranked = b.slots,
                    name = ("%s Leveling %d-%d"):format(short, b.low, b.top) }
            end
        end
        local sim = root.BisListsData.wowsims[spec.key]
        if sim then out[#out + 1] = { key = "wowsims-" .. spec.key, spec = spec.key, ranked = sim, name = "WoWSims " .. short } end
        if nt.BIS[spec.key] and not NOT_DISCORD[spec.key] then
            out[#out + 1] = { key = "discord-" .. spec.key, spec = spec.key, ranked = nt.BIS[spec.key], name = "Discord " .. short }
        end
        local guide = root.BisListsData.wowhead[spec.key]
        if guide then out[#out + 1] = { key = "wowhead-" .. spec.key, spec = spec.key, ranked = guide, name = "Wowhead " .. short } end
    end
    return out
end

local function FreeName(lists, name)
    local taken, try, n = {}, name, 1
    for _, l in ipairs(lists) do taken[l.name:lower()] = true end
    while taken[try:lower()] do n = n + 1; try = name .. " " .. n end
    return try
end

-- adds or refreshes this class's lists; returns how many changed, or nil without Naowh
function nt.AddBisLists(force)
    local ns, B = Naowh()
    if not (ns and nt.db) then return nil end
    local lists = B.Lists.All()      -- makes the class's store when it has none yet
    local store = ns.AccountSettings().bisLists[ns.StatWeights.Class()]
    nt.db.bisLists = nt.db.bisLists or {}
    local done, n = nt.db.bisLists, 0
    for _, want in ipairs(Wanted(ns, B)) do
        local version = want.version or nt.BIS_LISTS_VERSION
        if force or done[want.key] ~= version then
            local list
            for _, l in ipairs(lists) do if l.miroga == want.key then list = l end end
            if not list and (force or not done[want.key]) then
                list = { id = store.nextID, name = FreeName(lists, want.name), spec = want.spec, specOnly = true, miroga = want.key }
                store.nextID = store.nextID + 1
                lists[#lists + 1] = list
            end
            if list then
                list.slots, list.extra = nt.BisPicks(ns, want.ranked)
                n = n + 1
            end
            done[want.key] = version
        end
    end
    if n > 0 then B.Lists.Changed() end
    return n
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    if root.Off("NaowhTweaks", self) then return end
    C_Timer.After(2, function()      -- Naowh is set up by then
        local n = nt.AddBisLists(false)
        if n and n > 0 then root.Say(("%d ready-made BiS lists are in Naowh's BiS List window."):format(n)) end
    end)
end)
