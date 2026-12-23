-- Shopping lists for the auction house: a button in /mu lets Auctionator search what you need.
-- Potions: the best ones your level can use, as many as your dungeon nights take, minus your bags.
-- Gear: the best tradeable pieces per slot for a leveling paladin (ShopListsData.lua), as a tank
-- or alone with a two-hander.
local _, root = ...
local sl = {}
root.ShopLists = sl

sl.PER_SLOT = 3
sl.DEFAULTS = { nights = 1, potions = 5, elixirs = 4, scrolls = 4 }
-- { level, item id, name } from low to high; no id: something else covers it from there on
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
    { label = "Armor scroll", per = "scrolls", { 1, 3013, "Scroll of Protection" }, { 15, 1478, "Scroll of Protection II" },
        { 30, 4421, "Scroll of Protection III" }, { 45, 10305, "Scroll of Protection IV" } },
    { label = "Stamina scroll", per = "scrolls", { 5, 1180, "Scroll of Stamina" }, { 20, 1711, "Scroll of Stamina II" },
        { 35, 4422, "Scroll of Stamina III" }, { 50, 10307, "Scroll of Stamina IV" } },
    { label = "Strength scroll", per = "scrolls", { 10, 954, "Scroll of Strength" }, { 25, 2289, "Scroll of Strength II" },
        { 40, 4426, "Scroll of Strength III" }, { 55, 10310, "Scroll of Strength IV" } },
}

function sl.db() return root.DB("MirogaUtilitiesDB", "shopLists", sl.DEFAULTS) end

local function Have(id) return C_Item.GetItemCount(id) or 0 end

-- what one kind means at your level: name, how many you want, how many are in your bags
function sl.Need(kind)
    local level, pick = UnitLevel("player"), nil
    for _, step in ipairs(kind) do
        if step[1] <= level then pick = step end
    end
    if not (pick and pick[2]) then return nil end
    if kind.mana and UnitPowerMax("player", Enum.PowerType.Mana) == 0 then return nil end
    local db = sl.db()
    return pick[3], db.nights * db[kind.per], Have(pick[2])
end

function sl.Potions()
    local terms = {}
    for _, kind in ipairs(sl.KINDS) do
        local name, want, have = sl.Need(kind)
        if name and want > have then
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
