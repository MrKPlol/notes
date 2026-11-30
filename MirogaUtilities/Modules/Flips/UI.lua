-- UI.lua: the "Flips" tab in the auction house (through Auctionator's LibAHTab,
-- like Auctionator's own tabs): today's dips with tomorrow's price, a live look
-- at what is really listed under the buy limit, buying, and your open flips.
local _, root = ...
root.Flips = root.Flips or {}
local ns = root.Flips
local Core, Live = ns.Core, ns.Live
local UI = {}
ns.UI = UI

local ROW_H, N_ROWS, N_FLIPS = 22, 10, 4
local ACCENT = { 0.18, 0.77, 0.71 }
local found = {}      -- [id] = live result
local offset = 0
local panel, rows, flipRows

local function G(copper)
    if not copper then return "-" end
    local g = copper / 10000
    if g >= 1000 then return ("%dg"):format(math.floor(g + 0.5)) end
    if g >= 100 then return ("%.0fg"):format(g) end
    if g >= 10 then return ("%.1fg"):format(g) end
    return ("%.2fg"):format(g)
end
UI.G = G

local function ItemName(id)
    local name, _, quality = C_Item.GetItemInfo(id)
    if not name then C_Item.RequestLoadItemDataByID(id); return "item " .. id, nil end
    local color = quality and ITEM_QUALITY_COLORS[quality]
    return name, color
end

-- the game's font objects mapped onto the hub's look: size and color
local LOOK = { GameFontNormalLarge = 16, GameFontNormal = 13, GameFontNormalSmall = 11,
    GameFontHighlightSmall = 11, GameFontDisable = 12, GameFontDisableSmall = 11 }
local function Text(parent, font, x, y, w, justify)
    font = font or "GameFontHighlightSmall"
    local K, fs = root.UI
    if K then
        local color = font:find("Disable") and K.T.muted or (font:find("Normal") and K.ACCENT) or K.T.fg
        fs = K.Text(parent, LOOK[font] or 11, color)
    else
        fs = parent:CreateFontString(nil, "OVERLAY", font)
    end
    fs:SetPoint("TOPLEFT", x, y)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function SmallButton(parent, label, w, onClick)
    if root.UI then
        local b = root.UI.FlatButton(parent, label, w, onClick)
        b:SetHeight(20)
        return b
    end
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 20)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    local fs = b:GetFontString()
    if fs then fs:SetFontObject("GameFontHighlightSmall") end
    return b
end

-- column layout: key, header, x, width, justify
local COLS = {
    { "name", "Item", 30, 200, "LEFT" },
    { "buy", "Buy now", 232, 62, "RIGHT" },
    { "usual", "7-day", 298, 58, "RIGHT" },
    { "sell", "Tomorrow", 360, 62, "RIGHT" },
    { "profit", "Profit/u", 426, 62, "RIGHT" },
    { "signal", "Dip / supply", 494, 80, "RIGHT" },
    { "found", "Under limit now", 580, 92, "LEFT" },
}

local function Tooltip(row)
    local c = row.cand
    if not c then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(c.id)
    GameTooltip:AddLine(" ")
    local s = c.sig
    GameTooltip:AddDoubleLine("Lowest now", G(c.price), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("7-day median / 3-day median", G(s.med7) .. " / " .. G(s.med3), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Under the 7-day median", ("%.0f %%"):format(s.dip * 100), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Listed vs. usual", ("%d (%.0f %% of usual)"):format(s.avail or 0, (s.supply or 0) * 100), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Expected tomorrow", G(c.sell), 1, 1, 1, unpack(ACCENT))
    GameTooltip:AddDoubleLine("After 5 % cut" .. (c.deposit > 0 and " and deposit" or ""), G(c.net), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Buy limit (10 % room)", G(c.limit), 1, 1, 1, 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Days with a price (of 7)", tostring(s.days), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: show it in Auctionator's Shopping tab.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function FoundText(c)
    local f = found[c.id]
    if not f then return "|cff808080not checked|r" end
    if f.checking then return "|cff808080checking...|r" end
    if f.failed then return "|cffff6060no answer|r" end
    if f.qty <= 0 then
        return ("|cffff9933gone|r (cheapest %s)"):format(G(f.cheapest))
    end
    local profit = f.qty * c.net - f.cost
    return ("%d for %s, |cff40ff40+%s|r"):format(f.qty, G(f.cost), G(profit))
end

local function Check(c, quiet)
    found[c.id] = { checking = true }
    Live.Check(c.id, c.limit, function(result)
        found[c.id] = result
        UI.Refresh()
    end)
    if not quiet then UI.Refresh() end
end

local function Buy(c)
    local f = found[c.id]
    if not f or f.checking or f.failed or f.qty <= 0 then Check(c); return end
    local name = ItemName(c.id)
    local ok, why = Live.Buy(c.id, name, f, c.limit, function(done, info)
        if done then
            Core.Record(c.id, info.qty, info.total, c.sell)
            Core.Say(("bought %d x %s for %s. Sell tomorrow from %s."):format(info.qty, name, G(info.total), G(c.sell)))
        elseif info then
            Core.Say(name .. ": " .. tostring(info))
        end
        Check(c, true)
        UI.Refresh()
    end)
    if not ok then Core.Say(name .. ": " .. tostring(why)) end
end

local function MakeRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 4, -((i - 1) * ROW_H))
    row:SetPoint("TOPRIGHT", -4, -((i - 1) * ROW_H))
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.12)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 6, 0)
    row.cols = {}
    for _, col in ipairs(COLS) do
        local fs = Text(row, "GameFontHighlightSmall", col[3], -5, col[4], col[5])
        row.cols[col[1]] = fs
    end
    row.check = SmallButton(row, "Check", 52, function() if row.cand then Check(row.cand) end end)
    row.check:SetPoint("RIGHT", -52, 0)
    row.buy = SmallButton(row, "Buy", 46, function() if row.cand then Buy(row.cand) end end)
    row.buy:SetPoint("RIGHT", -2, 0)
    row:SetScript("OnEnter", Tooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function()
        if not row.cand then return end
        if IsModifiedClick("CHATLINK") then
            local _, link = C_Item.GetItemInfo(row.cand.id)
            if link then ChatEdit_InsertLink(link) end
            return
        end
        if not Core.SearchInAuctionator(row.cand.id) then Core.Say("Auctionator could not search it.") end
    end)
    return row
end

-- sell a flip: look up the cheapest of the others, undercut it by a silver,
-- never under break-even, then post after a confirmation click
local pendingSell

StaticPopupDialogs.MIROGA_FLIPS_SELL = {
    text = "%s",
    button1 = ACCEPT, button2 = CANCEL,
    OnAccept = function()
        local p = pendingSell
        pendingSell = nil
        if not p then return end
        local ok, why = Live.Post(p.id, p.qty, p.price, p.commodity, function(done, info)
            if done then
                Core.Posted(p.id, info.qty, info.price)
                Core.Say(("posted %d x %s at %s each."):format(info.qty, p.name, G(info.price)))
            else
                Core.Say(p.name .. ": " .. tostring(info))
            end
            UI.Refresh()
        end)
        if not ok then Core.Say(p.name .. ": " .. tostring(why)) end
    end,
    OnCancel = function() pendingSell = nil end,
    timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
}

local function Sell(f)
    local qty = f.qty - (f.posted or 0)
    local name = ItemName(f.id)
    if qty <= 0 then Core.Say(name .. ": all of it is posted already."); return end
    local even = math.ceil(f.each / 0.95)
    Live.Check(f.id, 0, function(r)
        if r.failed then Core.Say(name .. ": the auction house did not answer, try again."); return end
        local price = r.cheapest and (math.floor((r.cheapest - 1) / 100) * 100) or f.sell
        if not price or price < even then
            Core.Say(("%s: lowest now %s, under your break-even %s. Wait."):format(name, G(r.cheapest), G(even)))
            return
        end
        pendingSell = { id = f.id, name = name, qty = qty, price = price, commodity = r.commodity }
        StaticPopup_Show("MIROGA_FLIPS_SELL", ("Post %d x %s at %s each (12 h)?\n%s after the cut, paid %s."):format(qty, name,
            GetMoneyString(price, true), GetMoneyString(math.floor(price * 0.95 * qty), true), GetMoneyString(f.each * qty, true)))
    end)
end

local function MakeFlipRow(parent, i)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 4, -((i - 1) * ROW_H))
    row:SetPoint("TOPRIGHT", -4, -((i - 1) * ROW_H))
    row:EnableMouse(true)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 6, 0)
    row.name = Text(row, "GameFontHighlightSmall", 30, -5, 200)
    row.bought = Text(row, "GameFontHighlightSmall", 232, -5, 170)
    row.advice = Text(row, "GameFontHighlightSmall", 406, -5, 260)
    row.forget = SmallButton(row, "Done", 46, function() if row.flip then Core.Forget(row.flip.id); UI.Refresh() end end)
    row.forget:SetPoint("RIGHT", -2, 0)
    row.sell = SmallButton(row, "Sell", 46, function() if row.flip then Sell(row.flip) end end)
    row.sell:SetPoint("RIGHT", -50, 0)
    row:SetScript("OnEnter", function(self)
        if not self.flip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.flip.id)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Sell: undercuts the cheapest by a silver (never under break-even) and posts for 12 h after you confirm. Done takes it off this list.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- ---------------------------------------------------------------------------

local function EditBox(parent, label, x, y, w, get, set)
    local fs = Text(parent, "GameFontNormalSmall", x, y - 4)
    fs:SetText(label)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(w, 18)
    box:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetJustifyH("RIGHT")
    local function Load() box:SetText(get()) end
    box:SetScript("OnEnterPressed", function(self)
        local v = tonumber((self:GetText():gsub(",", ".")))
        if v then set(v); Core.Invalidate(); offset = 0 end
        Load(); self:ClearFocus(); UI.Refresh()
    end)
    box:SetScript("OnEscapePressed", function(self) Load(); self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", Load)
    Load()
    return box
end

function UI.Create()
    if panel or not AuctionHouseFrame then return end
    local LibAHTab = LibStub and LibStub("LibAHTab-1-0", true)
    if not LibAHTab then Core.Say("Auctionator's tab library is missing; no Flips tab."); return end

    panel = CreateFrame("Frame", "MirogaFlipsFrame", AuctionHouseFrame)
    panel:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPLEFT", 6, -26)
    panel:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -6, 30)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local T = root.UI and root.UI.T
    if T then bg:SetColorTexture(T.bg[1], T.bg[2], T.bg[3], 0.97) else bg:SetColorTexture(0.07, 0.075, 0.08, 0.96) end
    panel:SetScript("OnShow", function() UI.Refresh() end)

    panel.title = Text(panel, "GameFontNormalLarge", 12, -10)
    panel.title:SetText("Flips |cffaaaaaa- buy today's dips, sell them tomorrow|r")
    panel.status = Text(panel, "GameFontHighlightSmall", 12, -34, 760)
    panel.calib = Text(panel, "GameFontDisableSmall", 12, -50, 760)

    local s = Core.Settings
    EditBox(panel, "Min profit/u (g)", 12, -70, 40, function() return tostring(s().minProfit / 10000) end,
        function(v) s().minProfit = math.max(0, math.floor(v * 10000)) end)
    EditBox(panel, "Dip (%)", 170, -70, 34, function() return tostring(math.floor(s().dip * 100 + 0.5)) end,
        function(v) s().dip = math.min(0.9, math.max(0.05, v / 100)) end)
    EditBox(panel, "Min price (g)", 270, -70, 40, function() return tostring(s().minPrice / 10000) end,
        function(v) s().minPrice = math.max(0, math.floor(v * 10000)) end)

    local checkAll = SmallButton(panel, "Check top 15", 100, function()
        local a = Core.Analysis()
        if not a or not a.list then return end
        for i = 1, math.min(15, #a.list) do Check(a.list[i], true) end
        UI.Refresh()
    end)
    checkAll:SetPoint("TOPRIGHT", -220, -66)
    local toList = SmallButton(panel, "To Auctionator list", 130, function()
        local a = Core.Analysis()
        if a and a.list then Core.ToShoppingList(a.list) end
    end)
    toList:SetPoint("LEFT", checkAll, "RIGHT", 6, 0)
    local refresh = SmallButton(panel, "Refresh", 70, function() Core.Invalidate(); wipe(found); UI.Refresh() end)
    refresh:SetPoint("LEFT", toList, "RIGHT", 6, 0)

    -- headers
    local header = CreateFrame("Frame", nil, panel)
    header:SetPoint("TOPLEFT", 0, -96)
    header:SetPoint("TOPRIGHT", 0, -96)
    header:SetHeight(16)
    for _, col in ipairs(COLS) do
        local fs = Text(header, "GameFontNormalSmall", col[3] + 4, 0, col[4], col[5])
        fs:SetText(col[2])
    end
    local line = header:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", 4, -2); line:SetPoint("BOTTOMRIGHT", -4, -2); line:SetHeight(1)
    line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)

    local list = CreateFrame("Frame", nil, panel)
    list:SetPoint("TOPLEFT", 0, -116)
    list:SetPoint("TOPRIGHT", 0, -116)
    list:SetHeight(N_ROWS * ROW_H)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        local a = Core.Analysis()
        local total = a and a.list and #a.list or 0
        offset = math.max(0, math.min(offset - delta * 3, math.max(0, total - N_ROWS)))
        UI.Refresh()
    end)
    rows = {}
    for i = 1, N_ROWS do rows[i] = MakeRow(list, i) end
    panel.empty = Text(list, "GameFontDisable", 12, -10, 740)
    panel.more = Text(panel, "GameFontDisableSmall", 12, -(116 + N_ROWS * ROW_H + 2), 740)

    local flipsTop = 116 + N_ROWS * ROW_H + 20
    panel.flipsTitle = Text(panel, "GameFontNormal", 12, -flipsTop)
    panel.record = Text(panel, "GameFontHighlightSmall", 330, -flipsTop - 2, 440, "RIGHT")
    local flips = CreateFrame("Frame", nil, panel)
    flips:SetPoint("TOPLEFT", 0, -(flipsTop + 18))
    flips:SetPoint("TOPRIGHT", 0, -(flipsTop + 18))
    flips:SetHeight(N_FLIPS * ROW_H)
    flipRows = {}
    for i = 1, N_FLIPS do flipRows[i] = MakeFlipRow(flips, i) end

    LibAHTab:CreateTab("MirogaFlips", panel, "Flips", "Miroga Flips")

    local items = CreateFrame("Frame", nil, panel)
    local pending
    items:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    items:SetScript("OnEvent", function()
        if pending or not panel:IsShown() then return end
        pending = true
        C_Timer.After(0.3, function() pending = nil; UI.Refresh() end)
    end)
    AuctionHouseFrame:HookScript("OnHide", function() wipe(found); offset = 0 end)
end

function UI.Open()
    if not panel then UI.Create() end
    local LibAHTab = LibStub and LibStub("LibAHTab-1-0", true)
    if panel and LibAHTab then LibAHTab:SetSelected("MirogaFlips") end
end

local function StatusLines(a)
    local age, full = Core.ScanAge()
    local scan = ("Last Auctionator scan %s%s."):format(Core.AgeText(age), full == false and " (only a search, not a full scan)" or "")
    if a.stale then
        scan = "|cffff9933No prices from today:|r these are from " .. (a.today - a.day == 1 and "yesterday" or (a.today - a.day) .. " days ago")
            .. ". Run Auctionator's full scan first. " .. scan
    elseif full == false or not age then
        scan = scan .. " A full scan finds far more."
    end
    panel.status:SetText(("%d items with history. %s"):format(a.items, scan))
    local c = a.cal
    if c and c.n > 0 then
        panel.calib:SetText(("This rule on your last 10 days: %d buys, %.0f %% won, %.0f %% won over 10 %%, %.0f %% lost over 10 %%, median %+.0f %% after the cut. Tomorrow = %.2f x the 3-day median%s.")
            :format(c.n, c.won * 100, c.big * 100, c.lost * 100, (c.gain or 0) * 100, c.k, c.measured and " (measured)" or " (default, too few days)"))
    else
        panel.calib:SetText("Not enough history yet to test the rule: it needs prices on at least 4 of the last 7 days.")
    end
end

function UI.Refresh()
    if not (panel and panel:IsShown()) then return end
    local a = Core.Analysis()
    if not a then
        panel.status:SetText("Auctionator's price database is not loaded.")
        panel.calib:SetText("")
        for _, row in ipairs(rows) do row:Hide() end
        return
    end
    if a.empty then
        panel.status:SetText("No prices yet: run Auctionator's full scan.")
        panel.calib:SetText("")
        for _, row in ipairs(rows) do row:Hide() end
        return
    end
    StatusLines(a)
    local list = a.list
    offset = math.min(offset, math.max(0, #list - N_ROWS))
    for i, row in ipairs(rows) do
        local c = list[offset + i]
        row.cand = c
        if c then
            local name, color = ItemName(c.id)
            row.icon:SetTexture(C_Item.GetItemIconByID(c.id))
            row.cols.name:SetText(name)
            if color then row.cols.name:SetTextColor(color.r, color.g, color.b) else row.cols.name:SetTextColor(1, 1, 1) end
            row.cols.buy:SetText(G(c.price))
            row.cols.usual:SetText(G(c.sig.med7))
            row.cols.sell:SetText(G(c.sell))
            row.cols.profit:SetText("|cff40ff40" .. G(c.profit) .. "|r")
            row.cols.signal:SetText(("-%.0f%% / %.0f%%"):format(c.sig.dip * 100, (c.sig.supply or 0) * 100))
            row.cols.found:SetText(FoundText(c))
            local f = found[c.id]
            row.buy:SetEnabled(not a.stale and f ~= nil and not f.checking and not f.failed and (f.qty or 0) > 0 and not Live.Busy())
            row.check:SetEnabled(not (f and f.checking))
            row:Show()
        else
            row:Hide()
        end
    end
    if #list == 0 then
        panel.empty:SetText("Nothing today that clears your minimum profit. Lower Min profit or Dip, or scan again later.")
        panel.empty:Show()
    else
        panel.empty:Hide()
    end
    local shown = math.min(#list - offset, N_ROWS)
    panel.more:SetText(#list > N_ROWS and ("%d-%d of %d, scroll for more. Buy is on once Check has found some under the limit.")
        :format(offset + 1, offset + shown, #list) or (#list > 0 and "Buy is on once Check has found some under the limit." or ""))

    -- the logged picks, judged by the next day's prices
    local r = a.score
    if r and r.n > 0 then
        panel.record:SetText(("Picks shown here since %s: %d, %d rose, %d hit tomorrow's price, |cff%s%+.0fg|r on %.0fg (1 each)")
            :format(date("%d.%m.", (Auctionator.Constants.SCAN_DAY_0 or 0) + r.first * 86400), r.n, r.up, r.hit,
            r.gain >= 0 and "40ff40" or "ff6060", r.gain / 10000, r.paid / 10000))
    else
        panel.record:SetText("|cff808080Today's picks are logged; from tomorrow this shows how they really did.|r")
    end

    -- your flips
    local flips = Core.Flips()
    panel.flipsTitle:SetText(#flips > 0 and ("Your flips (%d)"):format(#flips) or "Your flips |cff808080- what you buy here shows up here, with the price to sell at|r")
    for i, row in ipairs(flipRows) do
        local f = flips[i]
        row.flip = f
        if f then
            local name, color = ItemName(f.id)
            row.icon:SetTexture(C_Item.GetItemIconByID(f.id))
            row.name:SetText(name)
            if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(1, 1, 1) end
            local ago = a.today - (f.day or a.today)
            row.bought:SetText(("%d x %s, %s"):format(f.qty, G(f.each), ago == 0 and "today" or ago == 1 and "yesterday" or ago .. " days ago"))
            local now = Core.PriceNow(f.id)
            local even = math.ceil(f.each / 0.95)
            local advice
            if f.posted and f.posted >= f.qty then
                advice = ("|cff40e0d0posted %d at %s|r"):format(f.posted, G(f.postPrice))
            elseif ago == 0 then
                advice = ("|cff808080hold until tomorrow, aim %s (break-even %s)|r"):format(G(f.sell), G(even))
            elseif now and now - 1 >= even then
                advice = ("|cff40ff40sell now at %s|r (%s each after cut, paid %s)"):format(G(now - 1), G(math.floor((now - 1) * 0.95)), G(f.each))
            elseif now then
                advice = ("|cffff9933wait:|r lowest %s, break-even %s"):format(G(now), G(even))
            else
                advice = ("no price seen; break-even %s"):format(G(even))
            end
            row.advice:SetText(advice)
            row.sell:SetEnabled(ago > 0 and (f.posted or 0) < f.qty and not Live.Busy())
            row:Show()
        else
            row:Hide()
        end
    end
end
