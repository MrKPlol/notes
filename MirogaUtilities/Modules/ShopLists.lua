-- Shopping lists for the auction house: a button in /mu lets Auctionator search what you need.
-- Potions: the best ones your level can use, as many as your dungeon nights take, minus your bags.
-- Gear: the best tradeable pieces per slot for a leveling paladin (ShopListsData.lua), as a tank
-- or alone with a two-hander.
local _, root = ...
local sl = {}
root.ShopLists = sl

sl.PER_SLOT = 3
sl.DEFAULTS = { nights = 1, potions = 5, elixirs = 4, scrolls = 4, food = 8 }
-- the two-hander of the weapon swap button (else what you hold) decides between stone and weight
local function Blunt()
    local swap = root.WeaponSwap
    local id = swap and swap.db and swap.db().twoHand or GetInventoryItemID("player", 16)
    if not id then return nil end
    local sub = select(7, C_Item.GetItemInfoInstant(id))
    return sub == 4 or sub == 5 or sub == 10      -- maces and staves
end

-- { level, item id, name, per } from low to high; no id: something else covers it from there on.
-- Buffs of the same stat do not add up, elixir or scroll: one kind per stat, so all of them work together.
-- Elixir or scroll: picked by price per hour (AH of 25 Dec 2026) and size; a scroll lasts half as long. A little more
-- of a stat for three times the money is left out (Strength II and III, Mongoose, Brute Force, Greater Spirit).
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
    { label = "Spell power elixir", per = "elixirs", class = "PALADIN", { 1, 247754, "Minor Arcane Elixir" },
        { 25, 250342, "Lesser Arcane Elixir" }, { 37, 9155, "Arcane Elixir" }, { 47, 13454, "Greater Arcane Elixir" } },
    { label = "Holy power elixir", per = "elixirs", class = "PALADIN", { 40, 21546, "Elixir of Holy Power" } },
    { label = "Mana regen elixir", per = "elixirs", class = "PALADIN", { 5, 250339, "Minor Mageblood Elixir" },
        { 25, 250340, "Lesser Mageblood Elixir" }, { 55, 250341, "Greater Mageblood Elixir" } },
    -- Fortitude is health, not stamina: both work
    { label = "Stamina scroll", per = "scrolls", { 5, 1180, "Scroll of Stamina" }, { 20, 1711, "Scroll of Stamina II" },
        { 35, 4422, "Scroll of Stamina III" }, { 50, 10307, "Scroll of Stamina IV" }, class = "PALADIN" },
    { label = "Strength", per = "elixirs", class = "PALADIN", old = { 954 }, { 1, 2454, "Elixir of Minor Strength" },
        { 20, 3391, "Elixir of Ogre Strength" }, { 45, 250349, "Elixir of Strength" }, { 48, 9206, "Elixir of Greater Strength" } },
    { label = "Agility", per = "elixirs", class = "PALADIN", { 2, 2457, "Elixir of Minor Agility" },
        { 18, 3390, "Elixir of Lesser Agility" }, { 27, 8949, "Elixir of Agility" }, { 38, 9187, "Elixir of Greater Agility" } },
    { label = "Intellect", per = "elixirs", class = "PALADIN", { 5, 955, "Scroll of Intellect", "scrolls" },
        { 10, 3383, "Elixir of Wisdom" }, { 20, 2290, "Scroll of Intellect II", "scrolls" }, { 37, 9179, "Elixir of Greater Intellect" } },
    { label = "Spirit scroll", per = "scrolls", class = "PALADIN", { 1, 1181, "Scroll of Spirit" }, { 15, 1712, "Scroll of Spirit II" },
        { 30, 4424, "Scroll of Spirit III" }, { 45, 10306, "Scroll of Spirit IV" } },
    { label = "Physical damage", per = "elixirs", class = "PALADIN", { 1, 247755, "Elixir of Minor Force" } },
    -- one Well Fed at a time: for a paladin whatever gives the most, stamina or spell damage (the Discord's
    -- tank weights count both the same); for the others stamina
    { label = "Buff food", per = "food", class = "PALADIN", old = { 5095, 21072 }, { 1, 5525, "Boiled Clams" }, { 5, 5526, "Clam Chowder" },
        { 15, 5527, "Goblin Deviled Clams" }, { 25, 274971, "Briny Seafood Stew" }, { 35, 6887, "Spotted Yellowtail" }, { 45, 13935, "Baked Salmon" } },
    { label = "Buff food", per = "food", notClass = "PALADIN", { 1, 5525, "Boiled Clams" }, { 5, 5526, "Clam Chowder" },
        { 15, 5527, "Goblin Deviled Clams" }, { 25, 250078, "Giant Scrambled Eggs" }, { 35, 16766, "Undermine Clam Chowder" }, { 45, 250081, "Clam Linguine" } },
    -- alcohol is a group of its own: works on top of food, elixirs and scrolls, same stat or not (Wowhead's Forever
    -- consumables guide, 9 Dec 2026). No level on it; Dark (10) costs 25 times Light (5), Black Label is for the end
    { label = "Rum", per = "food", { 1, 20709, "Rumsey Rum Light" }, { 55, 21151, "Rumsey Rum Black Label" } },
    -- one per weapon: oil for the one-hander, stone for the two-hander. An oil has 5 uses of 30 minutes: one a night
    { label = "Oil, one-hander", per = "oils", class = "PALADIN", { 5, 20744, "Minor Wizard Oil" }, { 30, 20746, "Lesser Wizard Oil" },
        { 40, 20750, "Wizard Oil" } },
    { label = "Stone, two-hander", per = "scrolls", class = "PALADIN", fits = function() return Blunt() == false end,
        { 1, 2862, "Rough Sharpening Stone" }, { 5, 2863, "Coarse Sharpening Stone" }, { 15, 2871, "Heavy Sharpening Stone" },
        { 25, 7964, "Solid Sharpening Stone" }, { 35, 12404, "Dense Sharpening Stone" } },
    { label = "Weightstone, two-hander", per = "scrolls", class = "PALADIN", fits = Blunt, { 1, 3239, "Rough Weightstone" },
        { 5, 3240, "Coarse Weightstone" }, { 15, 3241, "Heavy Weightstone" }, { 25, 7965, "Solid Weightstone" }, { 35, 12643, "Dense Weightstone" } },
}

function sl.db() return root.DB("MirogaUtilitiesDB", "shopLists", sl.DEFAULTS) end

local function Have(id) return C_Item.GetItemCount(id) or 0 end

-- made for this character at all
function sl.Mine(kind)
    local class = select(2, UnitClass("player"))
    if kind.class and kind.class ~= class or kind.notClass == class then return false end
    if kind.mana and UnitPowerMax("player", Enum.PowerType.Mana) == 0 then return false end
    return not kind.fits or kind.fits() == true
end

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
    if not (pick and pick[2] and sl.Mine(kind)) then return nil end
    for _, id in ipairs(kind.old or {}) do old = old + Have(id) end
    local db = sl.db()
    return pick[3], db.nights * (db[pick[4] or kind.per] or 1), Have(pick[2]), nextAt, old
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
            if sl.Mine(kind) and first > UnitLevel("player") then nextAt = first end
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
