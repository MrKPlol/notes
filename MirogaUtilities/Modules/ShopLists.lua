-- Shopping lists for the auction house: a button in /mu lets Auctionator search what you need.
-- Potions: the best ones your level can use, as many as your dungeon nights take, minus your bags.
-- Gear: the best tradeable pieces per slot for a leveling paladin (ShopListsData.lua), as a tank
-- or alone with a two-hander.
local _, root = ...
local sl = {}
root.ShopLists = sl

sl.PER_SLOT = 3
sl.DEFAULTS = { nights = 1, potions = 5, elixirs = 4, scrolls = 4 }
-- { level, item id, name } from low to high; no id: something else covers it from there on.
-- Buffs of the same stat do not add up, elixir or scroll: one kind per stat, so all of them work together.
sl.KINDS = {
    { label = "Healing potion", per = "potions", { 1, 118, "Minor Healing Potion" }, { 3, 858, "Lesser Healing Potion" },
        { 12, 929, "Healing Potion" }, { 21, 1710, "Greater Healing Potion" }, { 35, 3928, "Superior Healing Potion" },
        { 45, 13446, "Major Healing Potion" } },
    { label = "Mana potion", per = "potions", mana = true, { 5, 2455, "Minor Mana Potion" }, { 14, 3385, "Lesser Mana Potion" },
        { 22, 3827, "Mana Potion" }, { 31, 6149, "Greater Mana Potion" }, { 41, 13443, "Superior Mana Potion" },
        { 49, 13444, "Major Mana Potion" } },
    { label = "Armor elixir", per = "elixirs", { 1, 5997, "Elixir of Minor Defense" }, { 16, 3389, "Elixir of Lesser Defense" },
        { 29, 8951, "Elixir of Defense" }, { 43, 13445, "Elixir of Greater Defense" }, { 55, 250329, "Elixir of the Phalanx" } },
    -- the Phalanx has the health as well
    { label = "Health elixir", per = "elixirs", { 2, 2458, "Elixir of Minor Fortitude" }, { 25, 3825, "Elixir of Lesser Fortitude" },
        { 45, 250334, "Elixir of Fortitude" }, { 55 } },
    -- Major Troll's Blood (53) and Mageblood (40) are left out: no price seen on the realm's auction house yet
    { label = "Health regen elixir", per = "elixirs", { 1, 3382, "Minor Troll's Blood Elixir" }, { 15, 3388, "Lesser Troll's Blood Elixir" },
        { 26, 3826, "Troll's Blood Elixir" } },
    -- for its stamina: strength alone does next to nothing for a protection paladin, so no elixir before it
    { label = "Stamina elixir", per = "elixirs", class = "PALADIN", { 45, 13453, "Elixir of Brute Force" } },
    { label = "Spell power elixir", per = "elixirs", class = "PALADIN", { 1, 247754, "Minor Arcane Elixir" },
        { 25, 250342, "Lesser Arcane Elixir" }, { 37, 9155, "Arcane Elixir" }, { 47, 13454, "Greater Arcane Elixir" } },
    { label = "Holy power elixir", per = "elixirs", class = "PALADIN", { 40, 21546, "Elixir of Holy Power" } },
    { label = "Mana regen elixir", per = "elixirs", class = "PALADIN", { 5, 250339, "Minor Mageblood Elixir" },
        { 25, 250340, "Lesser Mageblood Elixir" }, { 55, 250341, "Greater Mageblood Elixir" } },
    -- the only scroll no elixir covers (Fortitude is health, not stamina), until Brute Force brings more stamina
    { label = "Stamina scroll", per = "scrolls", { 5, 1180, "Scroll of Stamina" }, { 20, 1711, "Scroll of Stamina II" },
        { 35, 4422, "Scroll of Stamina III" }, { 45 }, class = "PALADIN" },
}

function sl.db() return root.DB("MirogaUtilitiesDB", "shopLists", sl.DEFAULTS) end

local function Have(id) return C_Item.GetItemCount(id) or 0 end

-- what one kind means at your level: name, how many you want, how many are in your bags,
-- the level the next step comes at, how many weaker ones you still carry
function sl.Need(kind)
    local level, pick, nextAt, old = UnitLevel("player"), nil, nil, 0
    for _, step in ipairs(kind) do
        if step[1] <= level then
            if pick and pick[2] then old = old + Have(pick[2]) end
            pick = step
        else
            nextAt = nextAt or step[1]
        end
    end
    if not (pick and pick[2]) then return nil end
    if kind.class and kind.class ~= select(2, UnitClass("player")) then return nil end
    if kind.mana and UnitPowerMax("player", Enum.PowerType.Mana) == 0 then return nil end
    local db = sl.db()
    return pick[3], db.nights * db[kind.per], Have(pick[2]), nextAt, old
end

-- something better comes with the next level: not worth a restock
function sl.Wait(nextAt) return nextAt ~= nil and nextAt - UnitLevel("player") <= 1 end

-- the next level that brings anything new, and which kinds
function sl.NextLevel()
    local at, labels = nil, {}
    for _, kind in ipairs(sl.KINDS) do
        local nextAt = select(4, sl.Need(kind))
        if not nextAt then
            -- a kind that only starts later counts as well
            local first = kind[1][1]
            local mine = (not kind.class or kind.class == select(2, UnitClass("player")))
                and not (kind.mana and UnitPowerMax("player", Enum.PowerType.Mana) == 0)
            if mine and first > UnitLevel("player") then nextAt = first end
        end
        if nextAt and (not at or nextAt < at) then at, labels = nextAt, {} end
        if nextAt and nextAt == at then labels[#labels + 1] = kind.label end
    end
    return at, labels
end

function sl.Potions()
    local terms = {}
    for _, kind in ipairs(sl.KINDS) do
        local name, want, have, nextAt = sl.Need(kind)
        if name and want > have and not sl.Wait(nextAt) then
            terms[#terms + 1] = { searchString = name, isExact = true, quantity = want - have }
        end
    end
    return terms
end

-- mode "tank" or "solo"; pieces you wear or carry are left out
function sl.Gear(mode)
    local level, slots, order, terms = UnitLevel("player"), {}, {}, {}
    for _, item in ipairs(root.ShopListsData[mode]) do
        if item[3] <= level then
            local slot = item[2]
            if not slots[slot] then slots[slot] = {}; order[#order + 1] = slot end
            table.insert(slots[slot], item)
        end
    end
    for _, slot in ipairs(order) do
        local list = slots[slot]
        table.sort(list, function(a, b) if a[4] ~= b[4] then return a[4] > b[4] end return a[1] < b[1] end)
        for i = 1, math.min(sl.PER_SLOT, #list) do
            if Have(list[i][1]) == 0 then terms[#terms + 1] = { searchString = list[i][5], isExact = true } end
        end
    end
    return terms
end

local function Search(name, terms)
    local api = _G.Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.MultiSearchAdvanced) then return root.Say("Auctionator is not loaded.") end
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return root.Say("Open the auction house first, then press the button again.") end
    if #terms == 0 then return root.Say(name .. ": nothing to buy, you have it all.") end
    local ok, err = pcall(api.MultiSearchAdvanced, "Miroga " .. name, terms)
    root.Say(ok and ("%s: Auctionator searches %d items."):format(name, #terms) or ("Auctionator did not search: " .. tostring(err)))
end

function sl.SearchPotions() Search("Potions", sl.Potions()) end

function sl.SearchGear(mode)
    if select(2, UnitClass("player")) ~= "PALADIN" then return root.Say("The gear lists are made for a paladin.") end
    Search(mode == "tank" and "Tank gear" or "Solo gear", sl.Gear(mode))
end
