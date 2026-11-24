-- Model.lua: the forecast, from Auctionator's price history alone (no game calls,
-- so test/model.lua runs it outside the game).
--
-- Auctionator keeps, per item and day (days since 1 Jan 2020): h = the highest
-- lowest price seen that day, l = the lowest one (only when lower), a = the most
-- listed at once, m = the last lowest price seen.
--
-- What the history of Forever's Alliance house (5-20 Nov 2026) showed:
--   * prices fall: the median item lost 8-10 % a day, every day. Buying an item
--     because it rose, or simply buying today to sell tomorrow, loses gold.
--   * what works is the dip: an item at least 30 % under its 7-day median while
--     fewer than usual are listed (someone dumped it, nobody restocked). The next
--     day such items stood at a median of +19 % after the 5 % cut, 56 % of them
--     more than 10 % up, 19 % more than 10 % down, on each of the nine days.
--   * they come back to about 0.9 of their 3-day median, not to the old price.
-- So: the dip finds them, the 3-day median times a factor (re-measured from
-- your own history each time, see Calibrate) says what they sell for tomorrow.
local _, root = ...
root.Flips = root.Flips or {}
local ns = root.Flips
local M = {}
ns.Model = M

M.DEFAULTS = {
    dip = 0.30,        -- at least this far under the 7-day median
    supply = 0.80,     -- fewer listed than this share of the 7-day average
    minPrice = 10000,  -- 1g: nothing cheaper
    minProfit = 20000, -- 2g a unit after the cut, or it is not shown
    margin = 0.10,     -- the buy limit keeps this much room under tomorrow's price
    cut = 0.05,        -- the auction house's cut
    deposit = 0.15,    -- share of the vendor price kept as deposit (24 h), when known
    k = 0.90,          -- rebound to this share of the 3-day median, until measured
    kq = 0.40,         -- tomorrow's price = this quantile of the measured rebounds (0.5 was hit only 1 in 3)
    minDays = 4,       -- days of the last 7 that must have a price
}

local floor = math.floor

local function Median(t, n)
    n = n or #t
    if n == 0 then return nil end
    table.sort(t)
    if n % 2 == 1 then return t[(n + 1) / 2] end
    return (t[n / 2] + t[n / 2 + 1]) / 2
end
M.Median = Median

-- the q-quantile of t (sorts t)
local function Quantile(t, q)
    local n = #t
    if n == 0 then return nil end
    table.sort(t)
    return t[math.max(1, math.min(n, floor(n * q + 0.5)))]
end
M.Quantile = Quantile

-- day -> lowest price, day -> listed, newest day; nil without a price
function M.Series(entry)
    if type(entry) ~= "table" or type(entry.h) ~= "table" then return nil end
    local s, a, last = {}, {}, nil
    local low = type(entry.l) == "table" and entry.l or nil
    for key, price in pairs(entry.h) do
        local day = tonumber(key)
        if day and type(price) == "number" then
            local lo = low and low[key]
            s[day] = (type(lo) == "number" and lo < price) and lo or price
            if not last or day > last then last = day end
        end
    end
    if not last then return nil end
    if type(entry.a) == "table" then
        for key, count in pairs(entry.a) do
            local day = tonumber(key)
            if day and type(count) == "number" then a[day] = count end
        end
    end
    return s, a, last
end

local prevBuf, lastBuf = {}, {}

-- the item on day T at price p (default: that day's lowest)
function M.Signal(s, a, T, p, o)
    p = p or s[T]
    if not p or p <= 0 then return nil end
    local n, n3, avSum, avN = 0, 0, 0, 0
    for d = T - 7, T - 1 do
        local v = s[d]
        if v then
            n = n + 1; prevBuf[n] = v
            if d >= T - 3 then n3 = n3 + 1; lastBuf[n3] = v end
        end
        if a[d] then avSum, avN = avSum + a[d], avN + 1 end
    end
    if n < o.minDays then return nil end
    for i = n + 1, #prevBuf do prevBuf[i] = nil end
    for i = n3 + 1, #lastBuf do lastBuf[i] = nil end
    local med7 = Median(prevBuf, n)
    local med3 = n3 >= 2 and Median(lastBuf, n3) or med7
    local supply = (avN > 0 and avSum > 0 and a[T]) and a[T] / (avSum / avN) or nil
    return { p = p, med7 = med7, med3 = med3, dip = 1 - p / med7, supply = supply, days = n, avail = a[T] }
end

function M.Hit(sig, o)
    return sig ~= nil and sig.p >= o.minPrice and sig.dip >= o.dip
        and sig.supply ~= nil and sig.supply < o.supply
end

-- series for every item of a realm's database, built once per scan
function M.Build(db)
    local all = {}
    local newest
    for key, entry in pairs(db) do
        local id = tonumber(key)
        if id then
            local s, a, last = M.Series(entry)
            if s then
                all[#all + 1] = { id = id, s = s, a = a, last = last, m = entry.m }
                if not newest or last > newest then newest = last end
            end
        end
    end
    return all, newest
end

-- The rule replayed on the last `span` days that have a next day: how often it
-- won, by how much, and the rebound factor k (next day's price / 3-day median).
function M.Calibrate(all, newest, o, span)
    span = span or 10
    local ks, gains = {}, {}
    for _, it in ipairs(all) do
        local s, a = it.s, it.a
        for T = newest - span, newest - 1 do
            local nextP = s[T + 1]
            if nextP and s[T] then
                local sig = M.Signal(s, a, T, nil, o)
                if M.Hit(sig, o) then
                    ks[#ks + 1] = nextP / sig.med3
                    gains[#gains + 1] = nextP * (1 - o.cut) / sig.p - 1
                end
            end
        end
    end
    local n = #gains
    local won, big, lost = 0, 0, 0
    for _, g in ipairs(gains) do
        if g > 0 then won = won + 1 end
        if g > 0.10 then big = big + 1 end
        if g < -0.10 then lost = lost + 1 end
    end
    local k = o.k
    if n >= 20 then
        k = Quantile(ks, o.kq or 0.5)
        if k < 0.5 then k = 0.5 elseif k > 1.2 then k = 1.2 end
    end
    return {
        n = n, k = k, measured = n >= 20,
        gain = n > 0 and Median(gains) or nil,
        won = n > 0 and won / n or nil, big = n > 0 and big / n or nil, lost = n > 0 and lost / n or nil,
    }
end

-- How the logged picks did: log[day][id] = { p = price paid, s = target }.
-- Sold at the target when the next day's low reached it, else at that low.
function M.Score(log, all, newest)
    local byId = {}
    for _, it in ipairs(all) do byId[it.id] = it.s end
    local r = { n = 0, up = 0, hit = 0, paid = 0, gain = 0, first = nil }
    for day, picks in pairs(log) do
        day = tonumber(day)
        if day and day < newest and type(picks) == "table" then
            for id, pick in pairs(picks) do
                local s = byId[tonumber(id)]
                local nextP = s and s[day + 1]
                if nextP and type(pick) == "table" and pick.p and pick.s then
                    r.n = r.n + 1
                    if nextP > pick.p then r.up = r.up + 1 end
                    local sold = nextP
                    if nextP >= pick.s then r.hit = r.hit + 1; sold = pick.s end
                    r.paid = r.paid + pick.p
                    r.gain = r.gain + sold * 0.95 - pick.p
                    if not r.first or day < r.first then r.first = day end
                end
            end
        end
    end
    return r
end

-- Today's candidates. day = the scan day to judge (normally today); vendor(id)
-- may return the vendor price for the deposit. Sorted by profit a unit.
function M.Candidates(all, day, o, k, vendor)
    local out = {}
    for _, it in ipairs(all) do
        local s = it.s
        if s[day] then
            -- the newest day of an item: its last seen lowest price is the one on offer now
            local p = (it.last == day and type(it.m) == "number" and it.m > 0) and it.m or s[day]
            local sig = M.Signal(s, it.a, day, p, o)
            if M.Hit(sig, o) then
                local sell = k * sig.med3
                local net = sell * (1 - o.cut)
                local dep = 0
                local v = vendor and vendor(it.id)
                if type(v) == "number" and v > 0 then dep = v * o.deposit end
                net = net - dep
                local limit = floor(net / (1 + o.margin))
                local profit = net - p
                if profit >= o.minProfit and p <= limit then
                    out[#out + 1] = {
                        id = it.id, price = p, sell = floor(sell), net = floor(net), limit = limit,
                        profit = floor(profit), deposit = floor(dep), sig = sig,
                    }
                end
            end
        end
    end
    table.sort(out, function(x, y) return x.profit > y.profit end)
    return out
end

return M
