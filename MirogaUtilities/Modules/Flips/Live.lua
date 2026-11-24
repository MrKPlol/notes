-- Live.lua: one item's listings right now (how many sit at or under the buy
-- limit, and what they cost), and buying them. Every purchase goes through a
-- confirmation with the game's own quote; nothing is bought without a click.
local _, root = ...
root.Flips = root.Flips or {}
local ns = root.Flips
local Live = {}
ns.Live = Live

local COMMODITY_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
local ITEM_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false },
    { sortOrder = Enum.AuctionHouseSortOrder.Bid, reverseSort = false } }
local SEARCH_TIMEOUT, BUY_TIMEOUT = 6, 10

local events = CreateFrame("Frame")
local queue = {}          -- { id, limit, cb }
local current             -- the search on the way
local buy                 -- the purchase on the way
local post                -- the post on the way: { id, qty, price, cb }
local gen = 0

local function IsCommodity(id)
    local status = C_AuctionHouse.GetItemCommodityStatus and C_AuctionHouse.GetItemCommodityStatus(id)
    if status == Enum.ItemCommodityStatus.Commodity then return true end
    if status == Enum.ItemCommodityStatus.Item then return false end
    return nil
end

local Next

local function Finish(result)
    local job = current
    current = nil
    if job and job.cb then job.cb(result) end
    C_Timer.After(0.1, Next)
end

local function ReadCommodities(id, limit)
    local n = C_AuctionHouse.GetNumCommoditySearchResults(id) or 0
    local qty, cost, top, cheapest = 0, 0, 0, nil
    for i = 1, n do
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
        if r and r.unitPrice then
            local others = (r.quantity or 0) - (r.numOwnerItems or 0)
            if others > 0 then
                cheapest = cheapest or r.unitPrice
                if r.unitPrice > limit then break end
                qty, cost, top = qty + others, cost + others * r.unitPrice, r.unitPrice
            end
        end
    end
    return { commodity = true, qty = qty, cost = cost, top = top, cheapest = cheapest, listings = n }
end

local function ReadItems(key, limit)
    local n = C_AuctionHouse.GetNumItemSearchResults(key) or 0
    local qty, cost, cheapest, auctions = 0, 0, nil, {}
    for i = 1, n do
        local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
        if r and r.buyoutAmount and not r.containsOwnerItem then
            local count = r.quantity or 1
            local each = r.buyoutAmount / count
            cheapest = cheapest or each
            if each <= limit then
                qty, cost = qty + count, cost + r.buyoutAmount
                auctions[#auctions + 1] = { auctionID = r.auctionID, buyout = r.buyoutAmount, quantity = count }
            end
        end
    end
    return { commodity = false, qty = qty, cost = cost, cheapest = cheapest, auctions = auctions, listings = n }
end

function Next()
    if current or buy or not queue[1] then return end
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then wipe(queue); return end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then return end   -- THROTTLED_SYSTEM_READY calls again
    local job = table.remove(queue, 1)
    local commodity = IsCommodity(job.id)
    if commodity == nil then
        -- item data not there yet: ask for it and try once more
        if not job.retried then
            job.retried = true
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(job.id) end
            table.insert(queue, 1, job)
            C_Timer.After(0.5, Next)
            return
        end
        commodity = true
    end
    job.commodity = commodity
    current = job
    gen = gen + 1
    local myGen = gen
    if commodity then
        C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(job.id), COMMODITY_SORTS, true)
    else
        job.key = C_AuctionHouse.MakeItemKey(job.id)
        C_AuctionHouse.SendSearchQuery(job.key, ITEM_SORTS, true)
    end
    C_Timer.After(SEARCH_TIMEOUT, function()
        if current == job and gen == myGen then Finish({ failed = true }) end
    end)
end

-- queue a look at item id; cb(result) with qty/cost under limit, or failed
function Live.Check(id, limit, cb)
    for _, job in ipairs(queue) do
        if job.id == id then job.limit, job.cb = limit, cb; return end
    end
    queue[#queue + 1] = { id = id, limit = limit, cb = cb }
    Next()
end

function Live.Busy() return current ~= nil or buy ~= nil or post ~= nil end
function Live.Stop() wipe(queue) end

-- ---------------------------------------------------------------------------
-- buying

local function EndBuy(ok, info)
    local b = buy
    buy = nil
    if b and b.commodity and not ok then C_AuctionHouse.CancelCommoditiesPurchase() end
    if b and b.cb then b.cb(ok, info) end
    C_Timer.After(0.1, Next)
end

local function Timeout(b)
    C_Timer.After(BUY_TIMEOUT, function() if buy == b then EndBuy(false, "no answer") end end)
end

StaticPopupDialogs.MIROGA_FLIPS_BUY = {
    text = "%s",
    button1 = ACCEPT, button2 = CANCEL,
    OnAccept = function() Live.Confirm() end,
    OnCancel = function() if buy then EndBuy(false, "cancelled") end end,
    timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
}

-- Commodity: ask the game for the price of qty; the popup shows its quote.
-- Item: the cheapest auction under the limit, one per click.
function Live.Buy(id, name, found, limit, cb)
    if buy or current then return false, "busy" end
    if found.commodity then
        if found.qty <= 0 then return false, "nothing under the limit" end
        buy = { commodity = true, id = id, name = name, qty = found.qty, limit = limit, cb = cb, state = "quoting" }
        C_AuctionHouse.StartCommoditiesPurchase(id, found.qty, found.top)
        Timeout(buy)
    else
        local auction = found.auctions and found.auctions[1]
        if not auction then return false, "nothing under the limit" end
        buy = { commodity = false, id = id, name = name, qty = auction.quantity, total = auction.buyout,
            auctionID = auction.auctionID, limit = limit, cb = cb, state = "quoted" }
        StaticPopup_Show("MIROGA_FLIPS_BUY", ("Buy %s%s for %s?"):format(name,
            auction.quantity > 1 and (" x" .. auction.quantity) or "", GetMoneyString(auction.buyout, true)))
    end
    return true
end

function Live.Confirm()
    local b = buy
    if not b or b.state ~= "quoted" then return end
    b.state = "buying"
    if b.commodity then
        C_AuctionHouse.ConfirmCommoditiesPurchase(b.id, b.qty)
    else
        C_AuctionHouse.PlaceBid(b.auctionID, b.total)
    end
    Timeout(b)
end

-- ---------------------------------------------------------------------------
-- selling: one post from your bags (12 h), always after a confirmation click

local function FindInBags(id)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == id and not info.isLocked then return bag, slot, info.stackCount or 1 end
        end
    end
end

local function EndPost(ok, why)
    local p = post
    post = nil
    if p and p.cb then p.cb(ok, ok and p or why) end
end

-- price: copper a unit (rounded down to silver, as the house wants); commodity from Check's result
function Live.Post(id, qty, price, commodity, cb)
    if post or buy then return false, "busy" end
    local bag, slot, stack = FindInBags(id)
    if not bag then return false, "not in your bags" end
    local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
    price = math.floor(price / 100) * 100
    if price <= 0 then return false, "price too low" end
    if commodity then
        local count = (C_Item and C_Item.GetItemCount or GetItemCount)(id) or 0
        qty = math.min(qty, count)
        if qty <= 0 then return false, "not in your bags" end
        post = { id = id, qty = qty, price = price, cb = cb }
        if C_AuctionHouse.PostCommodity(loc, 1, qty, price) then
            C_AuctionHouse.ConfirmPostCommodity(loc, 1, qty, price)
        end
    else
        qty = math.min(qty, stack)
        post = { id = id, qty = qty, price = price, cb = cb }
        if C_AuctionHouse.PostItem(loc, 1, qty, nil, price) then
            C_AuctionHouse.ConfirmPostItem(loc, 1, qty, nil, price)
        end
    end
    local p = post
    C_Timer.After(BUY_TIMEOUT, function()
        if post == p then EndPost(false, "no answer from the game; look at your Auctions tab") end
    end)
    return true
end

events:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "AUCTION_HOUSE_AUCTION_CREATED" then
        if post then EndPost(true) end
    elseif event == "AUCTION_HOUSE_POST_ERROR" then
        if post then EndPost(false, "the game refused the post") end
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        Next()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        if current and current.commodity and a1 == current.id then
            Finish(ReadCommodities(current.id, current.limit))
        end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if current and not current.commodity and type(a1) == "table" and a1.itemID == current.id then
            Finish(ReadItems(a1, current.limit))
        end
    elseif event == "COMMODITY_PRICE_UPDATED" then
        local b = buy
        if not (b and b.commodity and b.state == "quoting") then return end
        local unit, total = a1, a2
        if not total or total > b.qty * b.limit then
            EndBuy(false, ("price went up: %s each now"):format(GetMoneyString(unit or 0, true)))
            return
        end
        b.total, b.state = total, "quoted"
        StaticPopup_Show("MIROGA_FLIPS_BUY", ("Buy %d x %s for %s (%s each)?"):format(b.qty, b.name,
            GetMoneyString(total, true), GetMoneyString(math.floor(total / b.qty), true)))
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" or event == "COMMODITY_PURCHASE_FAILED" then
        if buy and buy.commodity then EndBuy(false, "the game refused") end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if buy and buy.commodity and buy.state == "buying" then EndBuy(true, buy) end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if buy and not buy.commodity and buy.state == "buying" and a1 == buy.auctionID then EndBuy(true, buy) end
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        if buy and buy.state == "buying" then EndBuy(false, "the game refused") end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        wipe(queue)
        if current then current = nil end
        if buy then StaticPopup_Hide("MIROGA_FLIPS_BUY"); EndBuy(false, "auction house closed") end
        if post then EndPost(false, "auction house closed") end
    end
end)
for _, e in ipairs({ "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED", "COMMODITY_PURCHASE_SUCCEEDED",
    "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_CLOSED",
    "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_ERROR" }) do
    pcall(events.RegisterEvent, events, e)
end
