-- Sniper: cheap "bait" stacks of commodities at the auction house, bought with one click.
--  * Candidates: items that were baited on earlier days (Auctionator's daily lows far under
--    the usual price). [+] watches one; at most 5 are watched.
--  * Watched items are searched in turn, about one search a second for all together
--    (1 item: every second, 3 items: each every 3 s), leaving room for your own AH work.
--  * The bait: every price tier at or under pct % of the market value, cheapest first.
--  * Buy: one click asks the game for the price of exactly those units (a quote) and
--    confirms only when it is at or under the sum of those tiers. Tested in game
--    (ClaudeProbe, 12.12.2026): the game charges the quoted total, a 30 s quote; when the
--    quoted units are gone meanwhile it refuses the purchase instead of selling dearer.
--  * Bought: units and price per item, from confirmed purchases. After each purchase the
--    gold actually taken is checked against the quote; more taken = buying locked.
local _, root = ...

local sn = {
    DEFAULTS = { pct = 45, minProfit = 0, sound = true, strict = false, autoOpen = true, mode = "click",
        watch = {}, bought = {}, locked = false, today = { day = "", total = 0 }, log = {}, life = {} },
    MAX_WATCH = 5,
    GAP = 0.65,         -- seconds between two searches, all watched items together (~92 a minute;
                        -- the game allows 100, tested 12.12.: 0.7 s without a dropped search)
    HOT_FOR = 120,
    GHOST_FOR = 20,     -- a tier refused twice is skipped this long (baiters repost the same price and amount)
    BUDGET = 90,        -- searches a minute, all addons together (the game allows 100)      -- an item with a bait in the last 2 minutes is searched twice as often
    ANSWER_WAIT = 3,    -- a search without an answer after this counts as lost
    QUOTE_WAIT = 3,     -- a quote must come this soon after the click
    BUY_WAIT = 10,      -- the game's answer to a confirm
    HOLD = 0.5,         -- after every purchase, no new one this long (double clicks)
    CUT = 0.05,         -- the auction house's cut when you sell again
    HIST_DAYS = 14, MIN_HIST_DAYS = 3, CAND_DAYS = 21,
    CAND_MIN_HITS = 2,          -- a candidate was baited on at least this many days
    CAND_STACK_PROFIT = 10000,  -- and one stack bought at bait price earns at least 1 g
}
root.Sniper = sn

local function db() return root.DB("MirogaUtilitiesDB", "sniper", sn.DEFAULTS) end
sn.db = db
local function Now() return GetTime() end

-- ---------------------------------------------------------------------------
-- the numbers (pure: tested in test/sniper.lua)

function sn.Median(list)
    if #list == 0 then return nil end
    local t = {}
    for i, v in ipairs(list) do t[i] = v end
    table.sort(t)
    local n = #t
    if n % 2 == 1 then return t[(n + 1) / 2] end
    return (t[n / 2] + t[n / 2 + 1]) / 2
end

-- usual price from Auctionator's history: median of the daily highest low (h) of the last
-- days, today left out (today's scans hold the bait itself)
function sn.HistoryValue(history, today, days, minDays)
    if type(history) ~= "table" or type(history.h) ~= "table" then return nil, 0 end
    local list = {}
    for day, price in pairs(history.h) do
        local d = tonumber(day)
        if d and d < today and d >= today - days and type(price) == "number" and price > 0 then
            list[#list + 1] = price
        end
    end
    if #list < minDays then return nil, #list end
    return math.floor(sn.Median(list)), #list
end

-- rows: the price ladder, cheapest first: { unit, qty, own }. Units of your own don't count.
local function Units(r) return math.max(0, (r.qty or 0) - (r.own or 0)) end

-- the price under which a quarter of all units sit: a few overpriced auctions don't move it,
-- and a bait has to hold a quarter of all units to pull it down
function sn.LadderValue(rows)
    local total = 0
    for _, r in ipairs(rows) do total = total + Units(r) end
    if total < 4 then return nil, total end
    local need, seen = total * 0.25, 0
    for _, r in ipairs(rows) do
        seen = seen + Units(r)
        if seen >= need then return r.unit, total end
    end
    return rows[#rows].unit, total
end

-- market value: the lower of history and ladder (when one is missing, the other alone)
-- With history, units under the bait limit of the history are left out of the ladder: a big bait
-- (a quarter of all units or more) would else pull the market down onto itself and hide.
function sn.MarketValue(rows, history, today, pct)
    local hist, days = sn.HistoryValue(history, today, sn.HIST_DAYS, sn.MIN_HIST_DAYS)
    local lad, units
    if hist and pct then
        local floor, above = math.floor(hist * pct / 100), {}
        for _, r in ipairs(rows) do if r.unit > floor then above[#above + 1] = r end end
        lad, units = sn.LadderValue(above)
    end
    local noBait = lad ~= nil -- units: already without the bait
    if not lad then lad, units = sn.LadderValue(rows) end
    local market = (hist and lad) and math.min(hist, lad) or hist or lad
    return market, { hist = hist, days = days, ladder = lad, units = units, noBait = noBait }
end

-- the bait: every tier at or under the limit, cheapest first. skip(r) leaves out tiers
-- the game refused before (ghost listings).
function sn.Cluster(rows, market, pct, skip)
    if not market then return nil end
    local limit = math.floor(market * pct / 100)
    local c = { limit = limit, qty = 0, cost = 0, tiers = {}, maxUnit = 0, profit = 0 }
    local sellAt = math.floor(market * (1 - sn.CUT))
    for _, r in ipairs(rows) do
        if r.unit > limit then break end
        local u = Units(r)
        if u > 0 and not (skip and skip(r)) then
            c.tiers[#c.tiers + 1] = { unit = r.unit, qty = u }
            c.qty, c.cost = c.qty + u, c.cost + u * r.unit
            c.maxUnit = math.max(c.maxUnit, r.unit)
            c.profit = c.profit + (sellAt - r.unit) * u
        end
    end
    if c.qty == 0 then return nil end
    c.avg = math.floor(c.cost / c.qty)
    return c
end

-- 0..100 and why
function sn.Score(info, cluster, market)
    local s, why = 0, {}
    local days = info.days or 0
    s = s + 40 * math.min(days, 10) / 10
    why[#why + 1] = days >= sn.MIN_HIST_DAYS and (days .. " days of prices") or "|cffff9933thin history|r"
    if info.hist and info.ladder then
        local ratio = math.min(info.hist, info.ladder) / math.max(info.hist, info.ladder)
        s = s + (ratio >= 0.5 and 30 * ratio or 0)
        why[#why + 1] = ratio >= 0.8 and "history and AH agree" or "history and AH differ"
    end
    local liquid = math.max(0, (info.units or 0) - (cluster and not info.noBait and cluster.qty or 0))
    s = s + 20 * math.min(liquid, 100) / 100
    why[#why + 1] = liquid >= 100 and (liquid .. " units at market") or ("|cffff9933only " .. liquid .. " units at market|r")
    if cluster and market and cluster.avg <= market * 0.3 then s = s + 10 end
    return math.floor(s + 0.5), table.concat(why, ", ")
end

-- the purchase: quantity and the most it may cost. Normal: the whole bait, at most the
-- exact sum of its tiers. strict: only as many units as make every single unit provably
-- under the limit (each unit costs at least minUnit, so the dearest is at most
-- total - (qty - 1) * minUnit).
function sn.Order(cluster, strict, minUnit)
    if not cluster or cluster.qty < 1 then return nil end
    local qty, total = 0, 0
    for _, t in ipairs(cluster.tiers) do
        for _ = 1, t.qty do
            local nextTotal = total + t.unit
            if strict and nextTotal > cluster.limit + qty * minUnit then
                return qty > 0 and { qty = qty, maxTotal = total, limit = cluster.limit } or nil
            end
            qty, total = qty + 1, nextTotal
        end
    end
    return { qty = qty, maxTotal = total, limit = cluster.limit }
end

-- is the game's price for the order fine? (unit is the game's average per unit)
function sn.CheckQuote(order, unit, total, money, strict, minUnit)
    if type(unit) ~= "number" or type(total) ~= "number" or total <= 0 then return false, "no price from the game" end
    if total > order.maxTotal then
        return false, ("the game asks %s, the bait costs %s"):format(root.Money(total), root.Money(order.maxTotal))
    end
    if unit > order.limit then return false, "over the limit" end
    if strict and total > order.limit + (order.qty - 1) * minUnit then return false, "a unit could be over the limit" end
    if total > money then return false, "not enough gold" end
    return true
end

-- ---------------------------------------------------------------------------
-- Auctionator: history and the candidates

local function A() return _G.Auctionator end
local function HasHistory()
    local a = A()
    return a and a.Database and a.Database.db and a.Constants and a.Constants.SCAN_DAY_0 and true or false
end
local function Today() return math.floor((time() - A().Constants.SCAN_DAY_0) / 86400) end
local function History(itemID) return HasHistory() and A().Database.db[tostring(itemID)] or nil end
local function TodayOr0() return HasHistory() and Today() or 0 end

local function IsGear(itemID)
    local class = select(6, C_Item.GetItemInfoInstant(itemID))
    return class == 2 or class == 4
end

-- days with a low at or under pct % of the usual price, out of the days with prices
function sn.BaitDays(history, today, days, pct, minHits)
    if type(history) ~= "table" or type(history.h) ~= "table" or type(history.l) ~= "table" then return nil end
    local highs = {}
    for day, p in pairs(history.h) do
        local d = tonumber(day)
        if d and d >= today - days and type(p) == "number" and p > 0 then highs[#highs + 1] = p end
    end
    if #highs < sn.MIN_HIST_DAYS then return nil end
    local normal = sn.Median(highs)
    local hits, lows, last = 0, {}, 0
    for day, low in pairs(history.l) do
        local d = tonumber(day)
        if d and d >= today - days and type(low) == "number" and low > 0 and low <= normal * pct / 100 then
            hits, lows[#lows + 1], last = hits + 1, low, math.max(last, d)
        end
    end
    if hits < (minHits or 1) then return nil end
    local bait = math.floor(sn.Median(lows))
    return { hits = hits, days = #highs, normal = math.floor(normal), bait = bait, last = last,
        rank = hits * (normal - bait) }
end

-- a candidate worth showing: stackable (only stacks are commodities, bought by quantity)
-- and one stack at bait price earns enough. maxStack nil = item not loaded yet.
function sn.CandidateOK(c, maxStack, minStackProfit)
    if not maxStack then return nil end
    if maxStack <= 1 then return false end
    return (c.normal - c.bait) * maxStack >= minStackProfit
end

sn.candidates = {}
local building
function sn.BuildCandidates(done)
    if building or not HasHistory() then return end
    building = true
    local keys = {}
    for key in pairs(A().Database.db) do
        if type(key) == "string" and key:match("^%d+$") then keys[#keys + 1] = key end
    end
    local out, i, today, pct = {}, 0, Today(), db().pct
    local function Step()
        local stop = math.min(#keys, i + 1500)
        while i < stop do
            i = i + 1
            local id = tonumber(keys[i])
            local b = sn.BaitDays(A().Database.db[keys[i]], today, sn.CAND_DAYS, pct, sn.CAND_MIN_HITS)
            if b and not IsGear(id) then
                b.itemID = id
                out[#out + 1] = b
            end
        end
        if i < #keys then return C_Timer.After(0, Step) end
        table.sort(out, function(x, y) return x.rank > y.rank end)
        sn.candidates, building = out, false
        if done then done() end
    end
    Step()
end

-- ---------------------------------------------------------------------------
-- watching: one search at a time, in turn

local SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
sn.live = {}          -- itemID -> { rows, at, market, info, cluster, score, why }
local scan = { i = 0, last = 0, backoff = 1, paused = true }
sn.scan = scan
local ghosts = {}     -- "itemID:unit:qty" -> { n = refusals, at = last }

-- every search of any addon (and Blizzard's) in the last minute: they share the game's 100 a minute
local sent = {}
local function Recent(now)
    while sent[1] and now - sent[1] > 60 do table.remove(sent, 1) end
    return #sent
end
sn.Recent = function() return Recent(GetTime()) end
if C_AuctionHouse and C_AuctionHouse.SendSearchQuery then
    hooksecurefunc(C_AuctionHouse, "SendSearchQuery", function() sent[#sent + 1] = GetTime() end)
end

-- per item, this AH visit: searches sent, answers, answers with a changed ladder, lost searches
sn.diag = {}
local function Diag(id)
    local d = sn.diag[id]
    if not d then d = { sent = 0, answers = 0, changed = 0, lost = 0, baits = 0 }; sn.diag[id] = d end
    return d
end
local function Signature(rows)
    local t = {}
    for i = 1, math.min(#rows, 8) do t[i] = rows[i].unit .. "x" .. rows[i].qty end
    return table.concat(t, ",")
end
local AHOpen = false
local Refresh -- the window (below)

local function GhostKey(itemID, r) return itemID .. ":" .. r.unit .. ":" .. Units(r) end

-- an item link, an item ID or an item name -> item ID
function sn.ParseItem(text)
    text = (text or ""):match("^%s*(.-)%s*$")
    if text == "" then return nil end
    local id = tonumber(text:match("item:(%d+)") or text:match("^%d+$"))
    if id then return id end
    return (C_Item.GetItemInfoInstant(text))
end

function sn.Watching(itemID)
    for i, id in ipairs(db().watch) do if id == itemID then return i end end
end

function sn.Watch(itemID, on)
    local list, at = db().watch, sn.Watching(itemID)
    if on and not at then
        if #list >= sn.MAX_WATCH then return root.Say("Sniper: 5 items at most - remove one first.") end
        list[#list + 1] = itemID
        scan.first = itemID
    elseif not on and at then
        table.remove(list, at)
        sn.live[itemID] = nil
        if scan.wait and scan.wait.itemID == itemID then scan.wait = nil end
    end
    if Refresh then Refresh() end
end

-- how old a search may be for a buy: the time one round takes, plus a little
function sn.FreshFor()
    return math.min(7, math.max(3, #db().watch * sn.GAP * scan.backoff + 1.5))
end

local function MinUnit() return C_AuctionHouse.SupportsCopperValues() and 1 or 100 end

local function Evaluate(itemID)
    local l = sn.live[itemID]
    if not l then return end
    l.market, l.info = sn.MarketValue(l.rows, History(itemID), TodayOr0(), db().pct)
    l.cluster = sn.Cluster(l.rows, l.market, db().pct, function(r)
        local g = ghosts[GhostKey(itemID, r)]
        return g and g.n >= 2 and Now() - g.at < sn.GHOST_FOR
    end)
    if l.cluster and db().strict then -- the profit of what one click may buy
        local o = sn.Order(l.cluster, true, MinUnit())
        l.cluster.profit = o and math.floor(l.market * (1 - sn.CUT)) * o.qty - o.maxTotal or 0
    end
    if l.cluster and l.cluster.profit < db().minProfit * 10000 then l.cluster = nil end
    l.score, l.why = sn.Score(l.info, l.cluster, l.market)
end

-- a changed limit counts for the prices already read too, and for a purchase still waiting for its quote
function sn.Reevaluate()
    for id in pairs(sn.live) do Evaluate(id) end
    if sn.state == "REQUESTING_QUOTE" then
        C_AuctionHouse.CancelCommoditiesPurchase()
        sn.Done("not bought - you changed the limits.", "fail", "cancelled")
    end
    if Refresh then Refresh() end
end

local function ReadLadder(itemID)
    local rows = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice and r.unitPrice > 0 then
            rows[#rows + 1] = { unit = r.unitPrice, qty = r.quantity or 0, own = r.numOwnerItems or 0 }
        end
    end
    table.sort(rows, function(a, b) return a.unit < b.unit end)
    return rows
end

-- keep the last 100 entries of a log list
local function Keep(list, entry)
    list[#list + 1] = entry
    while #list > 100 do table.remove(list, 1) end
end

local function OnLadder(itemID)
    if not sn.Watching(itemID) then return end
    local old = sn.live[itemID]
    local before = old and old.cluster
    local rows = ReadLadder(itemID)
    local d, sig = Diag(itemID), Signature(rows)
    d.answers = d.answers + 1
    if sig ~= d.sig then d.changed, d.sig = d.changed + 1, sig end
    sn.live[itemID] = { rows = rows, at = Now(), baitSince = old and old.baitSince, hotAt = old and old.hotAt }
    if scan.wait and scan.wait.itemID == itemID then scan.wait, scan.backoff = nil, 1 end
    Evaluate(itemID)
    local l = sn.live[itemID]
    if l.cluster then
        l.hotAt = Now()
        if not l.baitSince then
            l.baitSince = Now()
            d.baits = d.baits + 1
            if db().sound then PlaySound(SOUNDKIT.RAID_WARNING) end
        end
    elseif l.baitSince then
        -- the bait is gone: how long it lay there (seen by us)
        Keep(db().life, { itemID = itemID, lived = Now() - l.baitSince, t = time() })
        l.baitSince = nil
    end
    if Refresh then Refresh() end
end

-- how long baits lasted, median in seconds, and how many
function sn.BaitLife()
    local t = {}
    for _, e in ipairs(db().life) do t[#t + 1] = e.lived end
    return sn.Median(t), #t
end

local buy -- the purchase in progress (below)

local function BlizzardBuying()
    local d = AuctionHouseFrame and AuctionHouseFrame.BuyDialog
    return d and d:IsShown() or false
end

function sn.Tick()
    if not AHOpen or scan.paused or buy or BlizzardBuying() then return end
    local list = db().watch
    if #list == 0 then return end
    local now = Now()
    if scan.wait then
        if now - scan.wait.at < sn.ANSWER_WAIT then return end
        Diag(scan.wait.itemID).lost = Diag(scan.wait.itemID).lost + 1
        scan.wait, scan.backoff = nil, math.min(8, scan.backoff * 2) -- lost: slower for a while
    end
    if now - scan.last < sn.GAP * scan.backoff then return end
    -- other addons search too: stay under the game's limit all together, else it drops searches silently
    if Recent(now) >= sn.BUDGET then
        scan.budgetSince = scan.budgetSince or now
        return
    end
    scan.budgetSince = nil
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then
        scan.throttledSince = scan.throttledSince or now
        return
    end
    scan.throttledSince = nil
    local id = scan.first and sn.Watching(scan.first) and scan.first
    scan.first = nil
    if not id then
        -- a round: every item once, hot ones (bait in the last 2 minutes) twice
        if not scan.round or scan.i >= #scan.round then
            scan.round, scan.i = {}, 0
            local hot = {}
            for _, w in ipairs(list) do
                scan.round[#scan.round + 1] = w
                local l = sn.live[w]
                if l and l.hotAt and now - l.hotAt < sn.HOT_FOR then hot[#hot + 1] = w end
            end
            for _, w in ipairs(hot) do scan.round[#scan.round + 1] = w end
        end
        scan.i = scan.i + 1
        id = scan.round[scan.i]
        if not sn.Watching(id) then scan.round = nil; return end -- the list changed: new round next tick
    end
    scan.last, scan.wait = now, { itemID = id, at = now }
    Diag(id).sent = Diag(id).sent + 1
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(id), SORTS, true)
end

-- ---------------------------------------------------------------------------
-- buying: IDLE -> REQUESTING_QUOTE -> PENDING -> IDLE, one at a time

sn.state = "IDLE"
local holdUntil = 0
local spent = 0 -- quoted gold of this session's own purchases

-- result: shown on the item's buy button for a moment ("ok" green, else red)
sn.flash = {}
local function Done(text, result, label)
    if buy and result then
        sn.flash[buy.itemID] = { ok = result == "ok", label = label, untilAt = Now() + 2.5 }
        Keep(db().log, { t = time(), itemID = buy.itemID, result = label, qty = buy.qty, total = buy.total or buy.maxTotal,
            age = buy.age, seen = buy.seen, quote = buy.quoteMs })
    end
    buy, sn.state, holdUntil = nil, "IDLE", Now() + sn.HOLD
    if text then root.Say("Sniper: " .. text) end
    if Refresh then Refresh() end
end

sn.Done = Done

-- why the row can't be bought now, or nil
function sn.CanBuy(itemID)
    local l = sn.live[itemID]
    if db().locked then return "buying locked (see Sniper settings)" end
    if sn.state ~= "IDLE" or Now() < holdUntil then return "busy" end
    if not AHOpen then return "auction house closed" end
    if root.Restricted and root.Restricted() then return "not now (combat or restriction)" end
    if BlizzardBuying() then return "Blizzard's buy window is open" end
    if not (l and l.cluster) then return "no bait" end
    if Now() - l.at > sn.FreshFor() then return "price too old" end
    return nil
end

function sn.BuyClick(itemID)
    local why = sn.CanBuy(itemID)
    if why then return root.Say("Sniper: not bought - " .. why .. ".") end
    local l = sn.live[itemID]
    local order = sn.Order(l.cluster, db().strict, MinUnit())
    if not order then return root.Say("Sniper: not bought - nothing provably under the limit.") end
    if order.maxTotal > GetMoney() then return root.Say("Sniper: not bought - not enough gold.") end
    order.itemID, order.tierUnit, order.tierQty = itemID, l.cluster.tiers[1].unit, l.cluster.tiers[1].qty
    order.age = Now() - l.at                                  -- price age at the click
    order.seen = l.baitSince and (Now() - l.baitSince) or 0   -- bait known this long before the click
    buy, sn.state = order, "REQUESTING_QUOTE"
    order.sentAt = Now()
    local token = order
    C_Timer.After(sn.QUOTE_WAIT, function()
        if buy == token and sn.state == "REQUESTING_QUOTE" then
            C_AuctionHouse.CancelCommoditiesPurchase()
            Done("not bought - the game gave no price in time.", "fail", "no price")
        end
    end)
    C_AuctionHouse.StartCommoditiesPurchase(itemID, order.qty)
    if Refresh then Refresh() end
end

-- the key binding: the watched bait with the most profit (a key press is the click the game wants)
-- the buyable bait with the most profit, and how many are buyable
function sn.Best()
    local best, bestProfit, count = nil, nil, 0
    for _, id in ipairs(db().watch) do
        local l = sn.live[id]
        if l and l.cluster and not sn.CanBuy(id) then
            count = count + 1
            if not bestProfit or l.cluster.profit > bestProfit then best, bestProfit = id, l.cluster.profit end
        end
    end
    return best, count
end
-- quiet: the key is meant to be pressed again and again; no bait or busy -> nothing, no chat line
function sn.BuyBest(quiet)
    if quiet and scan.paused then return end -- LIVE off: no key buys
    local best = sn.Best()
    if best then sn.BuyClick(best) elseif not quiet then root.Say("Sniper: no bait to buy right now.") end
end
BINDING_NAME_MIROGA_SNIPE = "Sniper: buy the best bait"
function MirogaUtilities_SnipeBest()
    if root.Sniper and not root.IsOff("Sniper") and db().mode ~= "click" then sn.BuyBest(true) end
end

-- "any key" mode: every key you press while a bait is buyable buys it (one key, one purchase;
-- the key still does what it always does). Not while typing, not for modifiers or Escape.
local SKIP_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    ESCAPE = true, PRINTSCREEN = true, LMETA = true, RMETA = true }
local catcher
function sn.ArmAnyKey(on)
    if on and not catcher then
        if InCombatLockdown() then return end -- SetPropagateKeyboardInput is not allowed in combat
        catcher = CreateFrame("Frame", "MirogaSniperAnyKey", UIParent)
        catcher:EnableKeyboard(true)
        catcher:SetPropagateKeyboardInput(true)
        catcher:SetScript("OnKeyDown", function(_, key)
            if SKIP_KEYS[key] or GetCurrentKeyBoardFocus() then return end
            if db().mode == "any" and sn.WindowShown() then sn.BuyBest(true) end
        end)
    end
    if catcher then catcher:SetShown(on and true or false) end
end

local function OnQuote(unit, total)
    -- a quote of Blizzard's own buy window, or one that came too late: not ours
    if sn.state ~= "REQUESTING_QUOTE" or not buy or BlizzardBuying() or Now() - buy.sentAt > sn.QUOTE_WAIT then return end
    local ok, why = sn.CheckQuote(buy, unit, total, GetMoney(), db().strict, MinUnit())
    if not ok then
        C_AuctionHouse.CancelCommoditiesPurchase()
        scan.first = buy.itemID
        return Done("not bought - " .. why .. ".", "fail", "cancelled")
    end
    buy.total, buy.moneyBefore, buy.spentBefore, sn.state = total, GetMoney(), spent, "PENDING"
    buy.quoteMs = math.floor((Now() - buy.sentAt) * 1000)
    local token = buy
    C_Timer.After(sn.BUY_WAIT, function()
        if buy == token and sn.state == "PENDING" then
            Done("no answer from the game - check your mail before buying it again.", "fail", "unclear")
            holdUntil = Now() + 5
        end
    end)
    C_AuctionHouse.ConfirmCommoditiesPurchase(buy.itemID, buy.qty)
    if Refresh then Refresh() end
end

local function OnBought()
    if sn.state ~= "PENDING" or not buy then return end
    local b = buy
    local rec = db().bought[b.itemID] or { qty = 0, total = 0 }
    rec.qty, rec.total, rec.last = rec.qty + b.qty, rec.total + b.total, time()
    db().bought[b.itemID] = rec
    local day = date("%Y-%m-%d")
    if db().today.day ~= day then db().today = { day = day, total = 0 } end
    db().today.total = db().today.total + b.total
    scan.first = b.itemID
    spent = spent + b.total
    -- the gold actually taken, against the quotes: this one and any bought right after it
    C_Timer.After(2, function()
        local taken = b.moneyBefore - GetMoney()
        local quoted = spent - b.spentBefore + (buy and sn.state == "PENDING" and buy.total or 0)
        if taken > quoted then
            db().locked = true
            root.Say(("|cffff3030Sniper: %s taken for a quote of %s - buying is locked.|r"):format(root.Money(taken), root.Money(quoted)))
        end
    end)
    Done(("bought %dx %s for %s (%s each)."):format(b.qty, C_Item.GetItemNameByID(b.itemID) or ("item " .. b.itemID),
        root.Money(b.total), root.Money(b.total / b.qty)), "ok", "bought " .. b.qty)
end

local function OnFailed(gone)
    if not buy then return end
    local key = buy.itemID .. ":" .. buy.tierUnit .. ":" .. buy.tierQty
    local g = ghosts[key]
    if not g or Now() - g.at >= sn.GHOST_FOR then g = { n = 0 } end
    g.n, g.at = g.n + 1, Now()
    ghosts[key] = g
    scan.first = buy.itemID
    Done("not bought - " .. (gone and "the units are gone." or "the game refused it (nothing taken)."), "fail", "gone")
end

-- ---------------------------------------------------------------------------
-- the window, beside the auction house (movable; remembers where you put it)

local win
function sn.WindowShown() return win and win:IsShown() or false end
local watchRows, candRows, boughtRows = {}, {}, {}
local candOffset, boughtOffset = 0, 0
local CAND_MAX, BOUGHT_ROWS = 16, 5
local CAND_ROWS = 8 -- rows shown: as many as fit the window (the height of the auction house)
local W, PAD, ROW_H, ROW_GAP = 600, 12, 26, 2
local ROW_W = W - 2 * PAD - 8   -- room for the scroll bars
local ORANGE, GREEN, RED, GREY = { 1, 0.6, 0.2 }, { 0.2, 1, 0.4 }, { 1, 0.3, 0.3 }, { 0.6, 0.62, 0.65 }

-- money short: no copper over 1 g, coin letters colored
local GOLD, SILVER, COPPER = "|cffffd100g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
function sn.Short(c)
    if not c then return "-" end
    c = math.floor(c + 0.5)
    local neg = c < 0 and "-" or ""
    c = math.abs(c)
    local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return neg .. (s > 0 and (g .. GOLD .. " " .. s .. SILVER) or (g .. GOLD)) end
    if s > 0 then return neg .. (cu > 0 and (s .. SILVER .. " " .. cu .. COPPER) or (s .. SILVER)) end
    return neg .. cu .. COPPER
end
local Short = sn.Short

local function ItemName(id)
    local name, _, quality = C_Item.GetItemInfo(id)
    if not name then
        C_Item.RequestLoadItemDataByID(id)
        return "item " .. id, nil
    end
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    return color and color.hex and (color.hex .. name .. "|r") or name, name
end

local function Tooltip(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    local l = sn.live[self.itemID]
    if l and l.market then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Market value", Short(l.market), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddLine(("  history %s, AH %s"):format(Short(l.info.hist), Short(l.info.ladder)), 0.6, 0.6, 0.6)
        GameTooltip:AddDoubleLine("Score", (l.score or 0) .. " / 100", 1, 1, 1, 1, 1, 1)
        GameTooltip:AddLine("  " .. (l.why or ""), 0.6, 0.6, 0.6, true)
        if l.cluster then
            GameTooltip:AddLine("Bait:", 1, 1, 1)
            for _, t in ipairs(l.cluster.tiers) do
                GameTooltip:AddDoubleLine(("  %d x"):format(t.qty), Short(t.unit) .. " each", 0.2, 1, 0.4, 1, 1, 1)
            end
        end
    end
    local rec = db().bought[self.itemID]
    if rec then
        GameTooltip:AddDoubleLine("Bought so far", ("%d x avg %s"):format(rec.qty, Short(rec.total / rec.qty)), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:Show()
end

-- a column: left aligned from x, or right aligned ending at x
local function Col(parent, x, width, right, color)
    local t = root.UI.Text(parent, 12, color)
    t:SetWidth(width)
    t:SetWordWrap(false)
    if right then
        t:SetPoint("RIGHT", parent, "LEFT", x, 0)
        t:SetJustifyH("RIGHT")
    else
        t:SetPoint("LEFT", parent, "LEFT", x, 0)
    end
    return t
end

local function SmallButton(parent, text, onClick, primary)
    local b = root.UI.FlatButton(parent, text, 24, onClick, primary)
    b:SetSize(24, 22)
    b.label:ClearAllPoints()
    b.label:SetPoint("CENTER")
    return b
end

local function NewRow(parent)
    local UI = root.UI
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(ROW_W, ROW_H)
    r.bg = UI.Fill(r, { 1, 1, 1, 0.035 })
    r.bg:SetAllPoints()
    r.hl = UI.Fill(r, { 1, 1, 1, 0.05 }, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 3, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Col(r, 28, 136)
    r:SetScript("OnEnter", Tooltip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function Head(text)
    local h = root.UI.Text(win, 11, root.UI.T.muted)
    h:SetText(text)
    return h
end

-- column heads as a row of texts, placed with the rows
local function HeadRow(specs)
    local f = CreateFrame("Frame", nil, win)
    f:SetSize(ROW_W, 14)
    for _, spec in ipairs(specs) do
        local t = Col(f, spec[1], spec[2], spec[3], root.UI.T.muted)
        t:SetFont(root.UI.FONT, 10, "")
        t:SetText(spec[4])
    end
    return f
end

-- a thin bar on the right: where in the list you are
local function ScrollBar()
    local track = win:CreateTexture(nil, "ARTWORK")
    track:SetColorTexture(1, 1, 1, 0.06)
    track:SetWidth(3)
    local thumb = win:CreateTexture(nil, "OVERLAY")
    local A = root.UI.ACCENT
    thumb:SetColorTexture(A[1], A[2], A[3], 0.8)
    thumb:SetWidth(3)
    return { track = track, thumb = thumb }
end
local function PlaceBar(bar, top, height, offset, shown, total)
    bar.track:ClearAllPoints()
    bar.track:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD + 2, top)
    bar.track:SetHeight(height)
    local need = total > shown
    bar.track:SetShown(need)
    bar.thumb:SetShown(need)
    if need then
        local h = math.max(12, height * shown / total)
        local y = (height - h) * offset / (total - shown)
        bar.thumb:ClearAllPoints()
        bar.thumb:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD + 2, top - y)
        bar.thumb:SetHeight(h)
    end
end

local function SavePos()
    local p = db()
    local point, _, relPoint, x, y = win:GetPoint(1)
    p.pos = { point = point, relPoint = relPoint, x = x, y = y }
end
local function Place()
    win:ClearAllPoints()
    local p = db().pos
    if p and p.point then
        win:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
    else
        win:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
    end
end
sn.ResetPosition = function() db().pos = nil; if win then Place() end end

local function AHHeight()
    local h = AuctionHouseFrame and AuctionHouseFrame.GetHeight and AuctionHouseFrame:GetHeight()
    return type(h) == "number" and h or 0
end

local function Build()
    local UI = root.UI
    win = CreateFrame("Frame", "MirogaSniperFrame", AuctionHouseFrame, "BackdropTemplate")
    win:SetWidth(W)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos() end)
    UI.Skin(win)
    Place()
    win:Hide()

    -- header: title, live switch, status
    local title = UI.Text(win, 15, UI.ACCENT)
    title:SetPoint("TOPLEFT", PAD, -12)
    title:SetText("Sniper")
    UI.CloseX(win):SetPoint("TOPRIGHT", -2, -2)
    local sw = CreateFrame("Button", nil, win)
    sw:SetSize(34, 18)
    sw:SetPoint("LEFT", title, "RIGHT", 14, 0)
    sw.track = UI.Fill(sw, UI.T.track, "ARTWORK")
    sw.track:SetAllPoints()
    sw.knob = sw:CreateTexture(nil, "OVERLAY")
    sw.knob:SetColorTexture(1, 1, 1, 1)
    sw.knob:SetSize(12, 12)
    sw:SetScript("OnClick", function() scan.paused = not scan.paused; Refresh() end)
    win.switch = sw
    win.liveText = UI.Text(win, 11)
    win.liveText:SetPoint("LEFT", sw, "RIGHT", 6, 0)
    win.status = UI.Text(win, 12, UI.T.muted)
    win.status:SetPoint("LEFT", win.liveText, "RIGHT", 12, 0)
    win.status:SetPoint("RIGHT", win, "RIGHT", -214, 0)
    -- one button for all: buys the best bait; the next click the next one
    win.best = UI.FlatButton(win, "Buy best", 170, function() sn.BuyBest() end, true)
    win.best:SetHeight(24)
    win.best:SetPoint("TOPRIGHT", -36, -7)
    win.best:SetMotionScriptsWhileDisabled(true)
    win.best:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Buys the watched bait with the most profit.\nOne click, one purchase: the game allows one at a time.", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    win.best:HookScript("OnLeave", function() GameTooltip:Hide() end)
    win.status:SetWordWrap(false)
    local line = UI.Fill(win, UI.T.line, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, -38)
    line:SetPoint("TOPRIGHT", -PAD, -38)

    -- buy with: three segments
    win.modeHead = Head("BUY WITH")
    win.modes = {}
    local prev
    for _, m in ipairs({ { "click", "Click" }, { "key", "Key" }, { "any", "Any key" } }) do
        local b = UI.FlatButton(win, m[2], 78, function()
            db().mode = m[1]
            sn.ArmAnyKey(m[1] == "any" and AHOpen)
            Refresh()
        end)
        b:SetHeight(24)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", win.modeHead, "RIGHT", 12, 0) end
        b.mark = UI.Fill(b, UI.ACCENT, "OVERLAY")
        b.mark:SetHeight(2)
        b.mark:SetPoint("BOTTOMLEFT", 1, 1)
        b.mark:SetPoint("BOTTOMRIGHT", -1, 1)
        win.modes[#win.modes + 1] = { key = m[1], mark = b.mark, label = b.label }
        prev = b
    end
    win.modeHint = UI.Text(win, 11, UI.T.muted)
    win.modeHint:SetPoint("LEFT", prev, "RIGHT", 12, 0)
    win.modeHint:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)
    win.modeHint:SetWordWrap(false)

    -- watching
    win.watchHead = Head("WATCHING")
    win.watchCols = HeadRow({ { 28, 136, false, "ITEM" }, { 168, 90, false, "BAIT" }, { 322, 66, true, "MARKET" },
        { 386, 60, true, "PROFIT" }, { 420, 30, true, "AGE" } })
    for i = 1, sn.MAX_WATCH do
        local r = NewRow(win)
        r.bait = Col(r, 168, 92)
        r.market = Col(r, 322, 66, true)
        r.profit = Col(r, 386, 60, true)
        r.age = Col(r, 420, 30, true)
        r.buy = UI.FlatButton(r, "Buy", 118, function(self) sn.BuyClick(self:GetParent().itemID) end, true)
        r.buy:SetSize(118, 22)
        r.buy:SetPoint("RIGHT", -28, 0)
        r.buy:SetMotionScriptsWhileDisabled(true)
        r.buy:HookScript("OnEnter", function(self)
            local why = self:GetParent().itemID and sn.CanBuy(self:GetParent().itemID)
            if why then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText("Not now: " .. why, 1, 0.6, 0.2)
                GameTooltip:Show()
            end
        end)
        r.buy:HookScript("OnLeave", function() GameTooltip:Hide() end)
        r.remove = SmallButton(r, "x", function(self) sn.Watch(self:GetParent().itemID, false) end)
        r.remove:SetPoint("RIGHT", -2, 0)
        watchRows[i] = r
    end
    win.empty = UI.Text(win, 12, UI.T.muted)
    win.empty:SetText("Nothing watched: press + on a candidate, or add an item below.")

    -- add an item
    local box = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    box:SetSize(ROW_W - 90, 24)
    box:SetAutoFocus(false)
    box:SetFont(UI.FONT, 12, "")
    box:SetTextColor(1, 1, 1)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetBackdrop({ bgFile = UI.WHITE, edgeFile = UI.WHITE, edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(box) end
    box:SetBackdropColor(0.03, 0.023, 0.018, 0.5)
    box:SetBackdropBorderColor(1, 1, 1, 0.15)
    local hint = UI.Text(box, 12, { 1, 1, 1, 0.3 })
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText("Watch an item: shift-click it, or type its name or ID")
    box:SetScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)
    box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.7) end)
    box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(1, 1, 1, 0.15) end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    local function Add()
        local id = sn.ParseItem(box:GetText())
        if not id then return root.Say("Sniper: unknown item - shift-click it or type its ID.") end
        local maxStack = select(8, C_Item.GetItemInfo(id))
        if maxStack and maxStack <= 1 then return root.Say("Sniper: not a stackable item, only stacks can be sniped.") end
        sn.Watch(id, true)
        box:SetText("")
        box:ClearFocus()
    end
    box:SetScript("OnEnterPressed", Add)
    -- shift-clicked links land in the focused box (Blizzard calls ChatFrameUtil.InsertLink)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if box:HasFocus() and link then box:SetText(link) end
    end)
    win.box = box
    win.add = UI.FlatButton(win, "+ Watch", 84, Add, true)
    win.add:SetHeight(24)
    win.add:SetPoint("LEFT", box, "RIGHT", 6, 0)

    -- candidates
    win.candHead = Head("CANDIDATES")
    win.candCols = HeadRow({ { 28, 136, false, "ITEM" }, { 214, 44, true, "DAYS" }, { 290, 70, true, "BAIT" },
        { 362, 66, true, "NORMAL" }, { 440, 72, true, "PER STACK" }, { 490, 44, true, "LAST" } })
    for i = 1, CAND_MAX do
        local r = NewRow(win)
        r.days = Col(r, 214, 44, true)
        r.bait = Col(r, 290, 70, true)
        r.normal = Col(r, 362, 66, true)
        r.stack = Col(r, 440, 72, true)
        r.last = Col(r, 490, 44, true, GREY)
        r.add = SmallButton(r, "+", function(self) sn.Watch(self:GetParent().itemID, true) end, true)
        r.add:SetPoint("RIGHT", -2, 0)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, d) candOffset = math.max(0, candOffset - d * 3); Refresh() end)
        candRows[i] = r
    end
    win.candNote = UI.Text(win, 12, UI.T.muted)
    win.candBar = ScrollBar()

    -- bought
    win.boughtHead = Head("BOUGHT")
    win.totals = UI.Text(win, 11, UI.T.muted)
    win.totals:SetJustifyH("RIGHT")
    for i = 1, BOUGHT_ROWS do
        local r = NewRow(win)
        r:SetHeight(22)
        r.icon:SetSize(16, 16)
        r.name:SetPoint("LEFT", 24, 0)
        r.qty = Col(r, 214, 60, true)
        r.avg = Col(r, 320, 90, true)
        r.total = Col(r, 440, 100, true)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, d) boughtOffset = math.max(0, boughtOffset - d); Refresh() end)
        boughtRows[i] = r
    end
    win.boughtBar = ScrollBar()
end

local function Color(fs, c) fs:SetTextColor(c[1], c[2], c[3], 1) end

local function PaintSwitch()
    local sw, on = win.switch, not scan.paused
    local A = root.UI.ACCENT
    sw.knob:ClearAllPoints()
    if on then
        sw.track:SetColorTexture(A[1], A[2], A[3], 0.8)
        sw.knob:SetPoint("RIGHT", -3, 0)
        win.liveText:SetText("LIVE")
        win.liveText:SetTextColor(A[1], A[2], A[3])
    else
        local t = root.UI.T.track
        sw.track:SetColorTexture(t[1], t[2], t[3], 0.65)
        sw.knob:SetPoint("LEFT", 3, 0)
        win.liveText:SetText("PAUSED")
        win.liveText:SetTextColor(0.6, 0.62, 0.65)
    end
end

-- the buy button of one watched row
local function PaintBuy(r, id, l, now)
    local b, s = r.buy, db()
    local flash = sn.flash[id]
    if flash and now < flash.untilAt then
        b:SetLabel((flash.ok and "|cff33ff66" or "|cffff5050") .. flash.label .. "|r")
        b:Disable()
        return
    end
    if buy and buy.itemID == id then
        b:SetLabel("|cffff9933" .. (sn.state == "PENDING" and "buying..." or "asking...") .. "|r")
        b:Disable()
        return
    end
    if not (l and l.cluster) then
        b:SetLabel("no bait")
        b:Disable()
        return
    end
    local order = sn.Order(l.cluster, s.strict, MinUnit())
    b:SetLabel(order and ("Buy " .. order.qty .. "  " .. Short(order.maxTotal)) or "Buy")
    if sn.CanBuy(id) then b:Disable() else b:Enable() end
end

Refresh = function()
    if not (win and win:IsShown()) then return end
    local s, now, UI = db(), Now(), root.UI
    PaintSwitch()

    -- status
    local status
    if s.locked then status = "|cffff3030buying locked (see settings)|r"
    elseif scan.paused then status = "no searches"
    elseif scan.throttledSince and now - scan.throttledSince > 2 then status = "|cffff9933AH busy, waiting|r"
    elseif scan.budgetSince then status = ("|cffff9933search limit: other addons search too (%d/min)|r"):format(sn.Recent())
    elseif #s.watch == 0 then status = "add items to watch"
    else status = ("each item every %d s  |cff777777%d searches/min|r"):format(math.ceil(#s.watch * sn.GAP * scan.backoff), sn.Recent()) end
    win.status:SetText(status .. ("   |cff777777bait <= %d%%|r"):format(s.pct))
    local best, count = sn.Best()
    if buy then
        win.best:SetLabel("|cffff9933" .. (sn.state == "PENDING" and "buying..." or "asking...") .. "|r")
        win.best:Disable()
    elseif best then
        local order = sn.Order(sn.live[best].cluster, s.strict, MinUnit())
        win.best:SetLabel(("Buy best%s  %s"):format(count > 1 and (" (" .. count .. ")") or "",
            order and Short(order.maxTotal) or ""))
        win.best:Enable()
    else
        win.best:SetLabel("no bait")
        win.best:Disable()
    end

    local y = -48
    local function Put(f, x, height)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", win, "TOPLEFT", x or PAD, y)
        y = y - (height or 0)
    end
    -- buy with: click / key / any key
    Put(win.modeHead, PAD, 0)
    for _, m in ipairs(win.modes) do
        local sel = s.mode == m.key
        m.mark:SetShown(sel)
        m.label:SetTextColor(1, 1, 1, sel and 1 or 0.55)
    end
    local key = GetBindingKey and GetBindingKey("MIROGA_SNIPE")
    win.modeHint:SetText(s.mode == "click" and "Buy buttons in the rows and Buy best."
        or s.mode == "key" and (key and ("Press |cffffd100" .. key .. "|r: buys the best bait.")
            or "|cffff9933No key set:|r Keybindings > AddOns > Sniper: buy the best bait.")
        or "Any key you press buys the best bait (not while typing).")
    y = y - 34

    -- watching
    Put(win.watchHead, PAD, 16)
    win.watchCols:SetShown(#s.watch > 0)
    if #s.watch > 0 then Put(win.watchCols, PAD, 16) end
    win.empty:SetShown(#s.watch == 0)
    if #s.watch == 0 then Put(win.empty, PAD + 4, 24) end
    for i, r in ipairs(watchRows) do
        local id = s.watch[i]
        r.itemID = id
        if id then
            local l = sn.live[id]
            r.icon:SetTexture(C_Item.GetItemIconByID(id))
            r.name:SetText((ItemName(id)))
            local age = l and (now - l.at)
            local fresh = age and age <= sn.FreshFor()
            local loading = scan.wait and scan.wait.itemID == id
            if not l then
                r.bait:SetText("searching..."); Color(r.bait, GREY)
                r.market:SetText(""); r.profit:SetText(""); r.age:SetText("")
            else
                if l.cluster then
                    r.bait:SetText(l.cluster.qty .. " x " .. Short(l.cluster.avg))
                    Color(r.bait, (fresh and not loading) and GREEN or ORANGE)
                    r.profit:SetText("+" .. Short(l.cluster.profit)); Color(r.profit, GREEN)
                else
                    -- no bait: the cheapest offer and how far it is from the market, so you see how close it gets
                    local low = l.rows[1]
                    r.bait:SetText(low and l.market and l.market > 0
                        and ("low " .. Short(low.unit) .. (" %d%%"):format(math.floor(low.unit / l.market * 100 + 0.5))) or "-")
                    Color(r.bait, GREY)
                    r.profit:SetText("-"); Color(r.profit, GREY)
                end
                r.market:SetText(Short(l.market))
                r.age:SetText(scan.paused and "-" or (math.floor(age) .. "s"))
                Color(r.age, fresh and GREY or ORANGE)
            end
            PaintBuy(r, id, l, now)
            Put(r, PAD, ROW_H + ROW_GAP)
            r:Show()
        else
            r:Hide()
        end
    end

    -- add box
    y = y - 4
    Put(win.box, PAD, 34)
    win.add:SetEnabled(#s.watch < sn.MAX_WATCH)

    -- candidates (watched ones left out)
    local list, asked = {}, 0
    local minProfit = math.max(sn.CAND_STACK_PROFIT, s.minProfit * 10000)
    for _, c in ipairs(sn.candidates) do
        if not sn.Watching(c.itemID) then
            local maxStack = select(8, C_Item.GetItemInfo(c.itemID))
            local good = sn.CandidateOK(c, maxStack, minProfit)
            if good then
                c.stack = maxStack
                list[#list + 1] = c
            elseif good == nil and asked < 40 then -- not loaded: ask, it shows once known
                asked = asked + 1
                C_Item.RequestLoadItemDataByID(c.itemID)
            end
        end
    end
    -- as many candidate rows as fit: the window is as high as the auction house, Bought sits at the bottom
    local H = AHHeight()
    local boughtBlock = 6 + 16 + BOUGHT_ROWS * 24 + PAD
    CAND_ROWS = H > 0 and math.max(3, math.min(CAND_MAX, math.floor((H + y - 32 - boughtBlock) / (ROW_H + ROW_GAP)))) or 8
    candOffset = math.min(candOffset, math.max(0, #list - CAND_ROWS))
    win.candHead:SetText(#list > CAND_ROWS and ("CANDIDATES   %d-%d of %d"):format(candOffset + 1,
        math.min(#list, candOffset + CAND_ROWS), #list) or "CANDIDATES")
    Put(win.candHead, PAD, 16)
    Put(win.candCols, PAD, 16)
    local listTop = y
    win.candNote:SetShown(#list == 0)
    if #list == 0 then
        win.candNote:SetText(HasHistory() and "Reading Auctionator's prices..." or "Candidates need Auctionator's price history.")
        Put(win.candNote, PAD + 4, 24)
    end
    local today = TodayOr0()
    for i, r in ipairs(candRows) do
        local c = i <= CAND_ROWS and list[i + candOffset]
        r.itemID = c and c.itemID
        if c then
            r.icon:SetTexture(C_Item.GetItemIconByID(c.itemID))
            r.name:SetText((ItemName(c.itemID)))
            r.days:SetText(c.hits .. "/" .. c.days)
            r.bait:SetText(Short(c.bait))
            r.normal:SetText(Short(c.normal))
            r.stack:SetText("+" .. Short((c.normal - c.bait) * (c.stack or 1)))
            Color(r.stack, GREEN)
            local ago = today - c.last
            r.last:SetText(ago <= 0 and "today" or (ago .. " d"))
            r.add:SetEnabled(#s.watch < sn.MAX_WATCH)
            Put(r, PAD, ROW_H + ROW_GAP)
            r:Show()
        else
            r:Hide()
        end
    end
    PlaceBar(win.candBar, listTop, math.min(#list, CAND_ROWS) * (ROW_H + ROW_GAP), candOffset, CAND_ROWS, #list)
    if #list > 0 then y = y - (CAND_ROWS - math.min(CAND_ROWS, #list - candOffset)) * (ROW_H + ROW_GAP) end

    -- bought, newest first
    local got, total = {}, 0
    for id, rec in pairs(s.bought) do
        got[#got + 1] = { id = id, rec = rec }
        total = total + rec.total
    end
    table.sort(got, function(a, b) return (a.rec.last or 0) > (b.rec.last or 0) end)
    boughtOffset = math.min(boughtOffset, math.max(0, #got - BOUGHT_ROWS))
    y = y - 6
    Put(win.boughtHead, PAD, 0)
    local todayTotal = (s.today and s.today.day == date("%Y-%m-%d")) and s.today.total or 0
    win.totals:ClearAllPoints()
    win.totals:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD - 8, y)
    local tries, hits = 0, 0
    for _, e in ipairs(s.log) do
        tries = tries + 1
        if e.result and e.result:find("^bought") then hits = hits + 1 end
    end
    local life, lives = sn.BaitLife()
    win.totals:SetText(("hits %d/%d   baits last %s   |   today %s   |   total %s"):format(hits, tries,
        life and (("~%.0f s"):format(life)) or "?", Short(todayTotal), Short(total)))
    y = y - 16
    local boughtTop = y
    if #got == 0 then
        win.boughtHead:SetText("BOUGHT   |cff777777nothing yet|r")
    else
        win.boughtHead:SetText("BOUGHT")
    end
    for i, r in ipairs(boughtRows) do
        local g = got[i + boughtOffset]
        r.itemID = g and g.id
        if g then
            r.icon:SetTexture(C_Item.GetItemIconByID(g.id))
            r.name:SetText((ItemName(g.id)))
            r.qty:SetText(g.rec.qty .. " x")
            r.avg:SetText("avg " .. Short(g.rec.total / g.rec.qty))
            r.total:SetText(Short(g.rec.total))
            Put(r, PAD, 24)
            r:Show()
        else
            r:Hide()
        end
    end
    PlaceBar(win.boughtBar, boughtTop, math.min(#got, BOUGHT_ROWS) * 24, boughtOffset, BOUGHT_ROWS, #got)
    win:SetHeight(math.max(-y + PAD, AHHeight()))
end
sn.Refresh = function() if Refresh then Refresh() end end

-- ---------------------------------------------------------------------------

local toggle, ticker
local function OnShowAH()
    if not AuctionHouseFrame then return end
    AHOpen = true
    if not win then Build() end
    if not toggle then
        toggle = root.UI.FlatButton(AuctionHouseFrame, "Sniper", 90, function()
            win:SetShown(not win:IsShown()); Refresh()
        end, true)
        -- above the frame: below it other addons' tab rows run past the edge
        toggle:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", -30, 2)
        toggle:SetFrameStrata("HIGH")
    end
    scan.paused = true -- searching starts only when you switch LIVE on
    sn.ArmAnyKey(db().mode == "any")
    if db().autoOpen then win:Show() end
    sn.BuildCandidates(Refresh)
    if not ticker then
        ticker = C_Timer.NewTicker(0.2, function()
            sn.Tick()
            if win and win:IsShown() then
                win.t = (win.t or 0) + 1
                if win.t >= 5 then win.t = 0; Refresh() end -- ages tick once a second
            end
        end)
    end
    Refresh()
end

local function OnCloseAH()
    AHOpen = false
    if buy and sn.state == "REQUESTING_QUOTE" then C_AuctionHouse.CancelCommoditiesPurchase(); Done() end
    if ticker then ticker:Cancel(); ticker = nil end
    scan.wait = nil
    sn.ArmAnyKey(false)
    -- this visit's numbers, kept for the analysis (the last 20 visits)
    if next(sn.diag) then
        local visit = { t = time(), items = sn.diag }
        db().visits = db().visits or {}
        Keep(db().visits, visit)
        while #db().visits > 20 do table.remove(db().visits, 1) end
        sn.diag = {}
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        if root.Off("Sniper", self) then return end
        db()
        for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "COMMODITY_SEARCH_RESULTS_UPDATED",
            "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED",
            "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "GET_ITEM_INFO_RECEIVED" }) do
            self:RegisterEvent(e)
        end
    elseif event == "AUCTION_HOUSE_SHOW" then OnShowAH()
    elseif event == "AUCTION_HOUSE_CLOSED" then OnCloseAH()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then OnLadder(...)
    elseif event == "COMMODITY_PRICE_UPDATED" then OnQuote(...)
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if sn.state == "REQUESTING_QUOTE" then OnFailed(true) end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then OnBought()
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        if sn.state == "PENDING" then OnFailed(false) end
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        scan.backoff = math.min(8, scan.backoff * 2)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if win and win:IsShown() and not self.pending then
            self.pending = true
            C_Timer.After(0.3, function() self.pending = false; Refresh() end)
        end
    end
end)

-- test hooks
sn._test = { OnLadder = OnLadder, OnQuote = OnQuote, OnBought = OnBought, OnFailed = OnFailed,
    SetAHOpen = function(v) AHOpen = v end, Buy = function() return buy end, ghosts = ghosts,
    ResetHold = function() holdUntil = 0 end }
