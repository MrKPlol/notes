-- Core.lua: saved settings, reading Auctionator's database, today's analysis,
-- and the flips you bought (to sell them tomorrow).
local _, root = ...
root.Flips = root.Flips or {}
local ns = root.Flips
local M = ns.Model
local Core = {}
ns.Core = Core

local CALLER = "MirogaFlips"
local DAY = 86400
Core.CALLER = CALLER
Core.LIST_NAME = "Miroga Flips"
Core.ACCENT = "|cff2ec4b6"

local DEFAULT_SETTINGS = { minProfit = M.DEFAULTS.minProfit, dip = M.DEFAULTS.dip, minPrice = M.DEFAULTS.minPrice,
    margin = M.DEFAULTS.margin, keepDays = 7 }

function Core.Say(msg) print(Core.ACCENT .. "Miroga Flips:|r " .. msg) end

function Core.Settings()
    return MirogaFlipsDB.settings
end

function Core.Options()
    local o = {}
    for k, v in pairs(M.DEFAULTS) do o[k] = v end
    local s = Core.Settings()
    o.minProfit, o.dip, o.minPrice, o.margin = s.minProfit, s.dip, s.minPrice, s.margin
    return o
end

local function Auctionator_OK()
    return type(Auctionator) == "table" and type(Auctionator.Database) == "table"
        and type(Auctionator.Database.db) == "table" and type(Auctionator.Constants) == "table"
end
Core.HasAuctionator = Auctionator_OK

function Core.Today()
    local zero = Auctionator_OK() and Auctionator.Constants.SCAN_DAY_0 or time({ year = 2020, month = 1, day = 1, hour = 0 })
    return math.floor((time() - zero) / DAY)
end

-- seconds since the newest Auctionator scan, nil = none known; and whether a full one
function Core.ScanAge()
    local state = Auctionator and Auctionator.SavedState
    if type(state) ~= "table" then return nil end
    local newest, full
    for _, key in ipairs({ "TimeOfLastReplicateScan", "TimeOfLastGetAllScan", "TimeOfLastBrowseScan" }) do
        local t = tonumber(state[key])
        if t and (not newest or t > newest) then newest, full = t, key ~= "TimeOfLastBrowseScan" end
    end
    return newest and (time() - newest) or nil, full
end

function Core.AgeText(seconds)
    if not seconds then return "never" end
    if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
    if seconds < DAY then return math.floor(seconds / 3600) .. " h ago" end
    local days = math.floor(seconds / DAY)
    return days .. (days == 1 and " day ago" or " days ago")
end

local function VendorPrice(id)
    local price = select(11, C_Item.GetItemInfo(id))
    return price
end

-- the analysis, cached until Auctionator's database changes or settings do
local cache
function Core.Invalidate() cache = nil end

function Core.Analysis()
    if cache then return cache end
    if not Auctionator_OK() then return nil end
    local o = Core.Options()
    local all, newest = M.Build(Auctionator.Database.db)
    if not newest then
        cache = { empty = true, options = o }
        return cache
    end
    local today = Core.Today()
    local cal = M.Calibrate(all, newest, o, 10)
    local day = newest
    local list = M.Candidates(all, day, o, cal.k, VendorPrice)
    cache = { list = list, cal = cal, day = day, today = today, stale = day < today, items = #all, options = o,
        prices = {} }
    for _, it in ipairs(all) do cache.prices[it.id] = (it.last == newest and it.m) or it.s[it.last] end
    -- today's picks go into the log (first price seen counts), so the tab can show how they really did
    if not cache.stale and #list > 0 then
        local log = MirogaFlipsDB.log
        local picks = log[day] or {}
        log[day] = picks
        for _, c in ipairs(list) do
            if not picks[c.id] then picks[c.id] = { p = c.price, s = c.sell } end
        end
    end
    cache.score = M.Score(MirogaFlipsDB.log, all, newest)
    return cache
end

-- the price Auctionator saw last, for your flips
function Core.PriceNow(id)
    local a = Core.Analysis()
    return a and a.prices and a.prices[id]
end

-- ---------------------------------------------------------------------------
-- your flips: what you bought here, with the price paid and the one to sell at

function Core.Record(id, qty, total, sell)
    if not (qty and qty > 0 and total) then return end
    local flips = MirogaFlipsDB.flips
    local f = flips[id]
    if f and f.day == Core.Today() then
        f.qty, f.cost = f.qty + qty, f.cost + total
        f.sell = sell or f.sell
    else
        flips[id] = { qty = qty, cost = total, sell = sell, day = Core.Today(), at = time() }
    end
end

function Core.Flips()
    local out = {}
    for id, f in pairs(MirogaFlipsDB.flips) do
        out[#out + 1] = { id = id, qty = f.qty, each = math.floor(f.cost / f.qty), sell = f.sell, day = f.day,
            posted = f.posted, postPrice = f.postPrice }
    end
    table.sort(out, function(a, b) return (a.day or 0) > (b.day or 0) or ((a.day or 0) == (b.day or 0) and a.id < b.id) end)
    return out
end

function Core.Forget(id) MirogaFlipsDB.flips[id] = nil end

-- some of a flip went up for sale
function Core.Posted(id, qty, price)
    local f = MirogaFlipsDB.flips[id]
    if not f then return end
    f.posted = (f.posted or 0) + qty
    f.postPrice = price
end

local function Prune()
    local keep = Core.Settings().keepDays or 7
    local today = Core.Today()
    for id, f in pairs(MirogaFlipsDB.flips) do
        if type(f) ~= "table" or not f.qty or (f.day and today - f.day > keep) then MirogaFlipsDB.flips[id] = nil end
    end
    for day in pairs(MirogaFlipsDB.log) do
        if type(day) ~= "number" or today - day > 14 then MirogaFlipsDB.log[day] = nil end
    end
end

-- Auctionator shopping list with each candidate's buy limit as max price
function Core.ToShoppingList(list)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.CreateShoppingList and api.ConvertToSearchString) then
        Core.Say("Auctionator's API is not there.")
        return
    end
    local terms, missing = {}, 0
    for _, c in ipairs(list) do
        local name = C_Item.GetItemInfo(c.id)
        if name then
            local ok, term = pcall(api.ConvertToSearchString, CALLER, { searchString = name, isExact = true, maxPrice = c.limit })
            if ok and term then terms[#terms + 1] = term end
        else
            missing = missing + 1
            C_Item.RequestLoadItemDataByID(c.id)
        end
    end
    local ok = pcall(api.CreateShoppingList, CALLER, Core.LIST_NAME, terms)
    if ok then
        Core.Say(("%d items in Auctionator's list %s%s|r, each with its buy limit as max price%s."):format(#terms,
            Core.ACCENT, Core.LIST_NAME, missing > 0 and (" (" .. missing .. " not loaded yet, press again)") or ""))
    else
        Core.Say("Auctionator did not take the list.")
    end
end

function Core.SearchInAuctionator(id)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    local name = C_Item.GetItemInfo(id)
    if not (api and api.MultiSearchExact and name) then return false end
    return pcall(api.MultiSearchExact, CALLER, { name })
end

-- ---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" and arg == "MirogaUtilities" then
        if root.Off("Flips", frame) then return end
        MirogaFlipsDB = type(MirogaFlipsDB) == "table" and MirogaFlipsDB or {}
        local db = MirogaFlipsDB
        db.settings = type(db.settings) == "table" and db.settings or {}
        for k, v in pairs(DEFAULT_SETTINGS) do if db.settings[k] == nil then db.settings[k] = v end end
        db.flips = type(db.flips) == "table" and db.flips or {}
        db.log = type(db.log) == "table" and db.log or {}
    elseif event == "PLAYER_LOGIN" then
        -- the old standalone addon would add a second tab
        if C_AddOns.IsAddOnLoaded("MirogaFlips") then
            frame:UnregisterAllEvents()
            Core.Say("the old Miroga Flips addon is still on. Turn it off in the AddOns list; Flips is part of Miroga Utilities now.")
            return
        end
        Prune()
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        if api and api.RegisterForDBUpdate then
            pcall(api.RegisterForDBUpdate, CALLER, function()
                Core.Invalidate()
                if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
            end)
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        if ns.UI and ns.UI.Create then ns.UI.Create() end
    end
end)

SLASH_MIROGAFLIPS1 = "/flips"
SlashCmdList.MIROGAFLIPS = function()
    if root.Stopped("Flips") then Core.Say("Flips is off. Turn it on in /mu > Home."); return end
    if ns.UI and ns.UI.Open and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
        ns.UI.Open()
    else
        local a = Core.Analysis()
        if not a or a.empty then Core.Say("no Auctionator prices yet."); return end
        Core.Say(("%d candidates from %s's prices. Open the auction house, tab Flips."):format(#a.list,
            a.stale and "an older day" or "today"))
    end
end
