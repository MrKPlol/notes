-- Roll list: Need-style loot rolls. Under every Need/Greed window one line:
-- the picks so far ("2 need, 1 greed, 2 choosing") or who won with what.
-- Point at the window or the line and the whole list slides out: everyone's
-- pick, roll, wins this run, main/off spec; still choosing last, dimmed.
--
-- When you pick, the game closes its window. Depending on "After you pick"
-- a copy of the window stays in its place (keep), only the line stays
-- (shrink), or both go (hide). Places come from GroupLootContainer's slots
-- (reservedSize apart, bottom up); a copy whose slot a new window takes moves
-- to the lowest free slot.
--
-- Data: C_LootHistory (LOOT_HISTORY_UPDATE_DROP), bound to the roll windows
-- (START_LOOT_ROLL) by item. Finished rolls go into a run log per dungeon or
-- raid (rl.db.run), shown in the roll history window.
--
-- Look: copied from the roll window (EllesmereUI's shell texture and the
-- window's name font) when it has one, else a dark box.
local _, root = ...
local rl = {}
root.RollList = rl

rl.DEFAULTS = {
    on = true, picked = "keep", details = "hover", opens = "below",
    linger = 3, size = 1, rows = 5,
    spec = true, wins = true, boe = true, price = true, fun = true, hideSpam = false,
}
rl.CHOICES = {
    picked = {
        { value = "keep", text = "Keep the window" },
        { value = "shrink", text = "One line" },
        { value = "hide", text = "Hide" },
    },
    details = {
        { value = "hover", text = "Unfold on mouseover" },
        { value = "click", text = "Unfold on click" },
        { value = "always", text = "Always open" },
    },
    opens = {
        { value = "below", text = "Below the window" },
        { value = "above", text = "Above the window" },
    },
}

local WIN_W, WIN_H = 277, 67   -- the game's roll window when none was measured
local LINE_H, ROW_H, GAP, PAD = 20, 16, 2, 4
local STALE = 300              -- seconds an unfinished roll is kept
local GRACE = 5                -- after the roll time: no winner known (secret in instances) = ended
local LOG_MAX = 200
local KEEP = 2 * 24 * 3600     -- history entries older than two days go
local SLIDE = 900              -- list unfold speed, units per second
local EUI_BORDER = "AdventureMap_TopBorder"
local CALLER = "MirogaUtilities"

local issecret = issecretvalue or function() return false end
local function Plain(v) if not issecret(v) then return v end end
local function PlainAll(ok, ...)
    if not ok then return nil end
    local n, t = select("#", ...), { ... }
    for i = 1, n do if issecret(t[i]) then t[i] = nil end end
    return unpack(t, 1, n)
end
-- a game function if this client has it; hidden values come back nil
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return PlainAll(pcall(fn, ...))
end

local function Get(key)
    local v = rl.db and rl.db[key]
    if v == nil then v = rl.DEFAULTS[key] end
    return v
end
rl.Get = Get

-- ---------------------------------------------------------------------------
-- picks

local STATE = Enum and Enum.EncounterLootDropRollState or {}
local ORDER = { need = 1, transmog = 2, greed = 3, pass = 4 }

local function KindOf(state)
    if state == nil then return "waiting" end
    if state == STATE.NeedMainSpec or state == STATE.NeedOffSpec then return "need" end
    if state == STATE.Transmog then return "transmog" end
    if state == STATE.Greed then return "greed" end
    if state == STATE.Pass then return "pass" end
    return "waiting"
end

local function SpecOf(state)
    if state == STATE.NeedMainSpec then return "main" end
    if state == STATE.NeedOffSpec then return "off" end
end

-- small icons (atlas, else the classic file)
local SMALL = {
    need = { "lootroll-icon-need", "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
    greed = { "lootroll-icon-greed", "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
    transmog = { "lootroll-icon-transmog", "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
    pass = { "lootroll-icon-pass", "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
    check = { "lootroll-icon-checkmark", "Interface\\RaidFrame\\ReadyCheck-Ready" },
}
local BIG = {
    need = { "lootroll-toast-icon-need-up", "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
    greed = { "lootroll-toast-icon-greed-up", "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
    transmog = { "lootroll-toast-icon-transmog-up", "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
    pass = { "lootroll-toast-icon-pass-up", "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
}

local atlasKnown = {}
local function HasAtlas(name)
    if atlasKnown[name] == nil then
        atlasKnown[name] = (C_Texture and C_Texture.GetAtlasInfo and Call(C_Texture.GetAtlasInfo, name)) and true or false
    end
    return atlasKnown[name]
end

local function SetArt(tex, art)
    if not art then tex:Hide(); return end
    tex:SetTexCoord(0, 1, 0, 1)
    if HasAtlas(art[1]) then tex:SetAtlas(art[1]) else tex:SetTexture(art[2]) end
    tex:Show()
end

local function Inline(kind)
    local art = SMALL[kind]
    if not art then return "" end
    if HasAtlas(art[1]) then return "|A:" .. art[1] .. ":14:14|a" end
    return "|T" .. art[2] .. ":14:14|t"
end

local function SetClassIcon(tex, class)
    if type(class) ~= "string" then tex:Hide(); return end
    local atlas = "classicon-" .. class:lower()
    tex:SetTexCoord(0, 1, 0, 1)
    if HasAtlas(atlas) then
        tex:SetAtlas(atlas)
    elseif CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
        tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        tex:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
    else
        tex:Hide(); return
    end
    tex:Show()
end

local function ClassName(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and c.WrapTextInColorCode and c:WrapTextInColorCode(name) or name
end

-- Forever names are "First Last": the list shows the first name unless two match
local function FirstName(name)
    return type(name) == "string" and name:match("^(%S+)") or name
end

-- everyone who picked (winner, need main, need off, transmog, greed, pass;
-- high rolls first) and those still choosing (by name)
function rl.Pickers(players)
    local list, waiting = {}, {}
    for _, p in ipairs(players or {}) do
        if p.kind == "waiting" and not p.winner then waiting[#waiting + 1] = p else list[#list + 1] = p end
    end
    table.sort(list, function(a, b)
        if (a.winner == true) ~= (b.winner == true) then return a.winner == true end
        local ao, bo = (ORDER[a.kind] or 9) + (a.spec == "off" and 0.5 or 0), (ORDER[b.kind] or 9) + (b.spec == "off" and 0.5 or 0)
        if ao ~= bo then return ao < bo end
        local ra, rb = a.roll or -1, b.roll or -1
        if ra ~= rb then return ra > rb end
        if (a.name == "?") ~= (b.name == "?") then return b.name == "?" end -- unknown names last
        return a.name < b.name
    end)
    table.sort(waiting, function(a, b) return a.name < b.name end)
    return list, waiting
end

-- the one line: who won, or the counts so far
function rl.Summary(d, list, waiting)
    if d.winner then
        local kind, roll
        for _, p in ipairs(list) do if p.winner then kind, roll = p.kind, p.roll end end
        local who = d.winner.isSelf and "|cffffd100You win!|r"
            or ("%s wins"):format(ClassName(FirstName(d.winner.name) or "?", d.winner.class))
        local tail = (kind and SMALL[kind] and kind ~= "pass") and ("  " .. Inline(kind)) or ""
        if roll then tail = tail .. " |cffffffff" .. roll .. "|r" end
        return Inline("check") .. " " .. who .. tail, true
    end
    if d.allPassed then return "|cff8c8c8cEveryone passed|r" end
    if d.done then return "|cff8c8c8cRoll ended|r" end
    local count, parts = {}, {}
    for _, p in ipairs(list) do count[p.kind] = (count[p.kind] or 0) + 1 end
    for _, kind in ipairs({ "need", "transmog", "greed", "pass" }) do
        if count[kind] then parts[#parts + 1] = Inline(kind) .. " " .. count[kind] end
    end
    if #waiting > 0 then parts[#parts + 1] = ("%d choosing"):format(#waiting) end
    if #parts == 0 then return "|cff8c8c8cNo picks yet|r" end
    return table.concat(parts, "   ")
end

-- ---------------------------------------------------------------------------
-- items

local drops = {}      -- oldest first
local function Now() return GetTime() end

local function ItemID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function NewDrop(link)
    local d = { link = link, itemID = ItemID(link), players = {}, born = Now() }
    drops[#drops + 1] = d
    return d
end

local function ByKey(enc, key)
    for _, d in ipairs(drops) do if d.enc == enc and d.key == key then return d end end
end

local function OpenByItem(itemID, test)
    if not itemID then return end
    for _, d in ipairs(drops) do
        if not d.done and not d.demo and d.itemID == itemID and test(d) then return d end
    end
end

local function ItemData(d)
    if d.icon and d.quality then return end
    local link = d.link
    if type(link) ~= "string" then return end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, _, quality, _, _, _, _, _, _, icon, _, _, _, bindType = Call(get, link)
    d.icon = d.icon or icon
    d.quality = d.quality or quality
    if d.bop == nil and type(bindType) == "number" then d.bop = bindType == 1 end
    if d.boe == nil and type(bindType) == "number" then d.boe = bindType == 2 end
end

-- ---------------------------------------------------------------------------
-- this run: wins and the roll log, per dungeon or raid

local function Run()
    if not rl.db then return nil end
    if type(rl.db.run) ~= "table" or type(rl.db.run.wins) ~= "table" or type(rl.db.run.log) ~= "table" then
        rl.db.run = { wins = {}, log = {} }
    end
    return rl.db.run
end

-- the history stays small: entries older than two days go (at login and with every new one)
function rl.Prune()
    local r = rl.db and rl.db.run
    if type(r) ~= "table" or type(r.log) ~= "table" then return end
    local cut = (time and time() or 0) - KEEP
    local had = #r.log
    for i = #r.log, 1, -1 do
        if type(r.log[i]) ~= "table" or (r.log[i].t or 0) < cut then table.remove(r.log, i) end
    end
    if had > 0 and #r.log == 0 then r.wins = {} end -- the "won N" counts go with their rolls
end

function rl.ClearHistory()
    local r = rl.db and rl.db.run
    if type(r) ~= "table" then return end
    r.log, r.wins = {}, {}
    if rl.HistoryChanged then rl.HistoryChanged() end
end

function rl.CheckRun()
    local name, kind, _, _, _, _, _, id = Call(GetInstanceInfo)
    if kind == nil or kind == "none" or id == nil then return end
    local r = Run()
    if r and r.instance ~= id then
        rl.db.run = { instance = id, name = name, wins = {}, log = {} }
        if rl.HistoryChanged then rl.HistoryChanged() end
    elseif r and name then
        r.name = name
    end
end

function rl.WinsBefore(d, name)
    local r = Run()
    local n = r and r.wins[name] or 0
    if d and d.counted and d.winner and d.winner.name == name then n = n - 1 end
    return math.max(0, n)
end

local function BossName(enc)
    if not (enc and C_LootHistory and C_LootHistory.GetInfoForEncounter) then return nil end
    local info = Call(C_LootHistory.GetInfoForEncounter, enc)
    return type(info) == "table" and Plain(info.encounterName) or nil
end

local function Record(d)
    if d.demo or d.counted then return end
    local r = Run()
    if not r then return end
    d.counted = true
    rl.Prune()
    if d.winner and d.winner.name then r.wins[d.winner.name] = (r.wins[d.winner.name] or 0) + 1 end
    local list = rl.Pickers(d.players)
    local picks = {}
    for _, p in ipairs(list) do
        picks[#picks + 1] = { name = p.name, class = p.class, kind = p.kind, spec = p.spec, roll = p.roll, winner = p.winner or nil }
    end
    r.log[#r.log + 1] = { t = time and time() or 0, link = d.link, boss = BossName(d.enc),
        winner = d.winner and d.winner.name, class = d.winner and d.winner.class,
        allPassed = d.allPassed or nil, picks = picks }
    while #r.log > LOG_MAX do table.remove(r.log, 1) end
    if rl.HistoryChanged then rl.HistoryChanged() end
end

local function Finished(info)
    return type(Plain(info.winner)) == "table" or Plain(info.allPassed) == true
end

function rl.Apply(d, info)
    local link = Plain(info.itemHyperlink)
    if type(link) == "string" then d.link, d.itemID = link, ItemID(link) or d.itemID end
    local players = {}
    local infos = Plain(info.rollInfos)
    for _, r in ipairs(type(infos) == "table" and infos or {}) do
        -- a secret name (instances) still counts: its pick and roll show, the name as "?"
        local name = type(r) == "table" and (Plain(r.playerName) or (r.playerName ~= nil and "?"))
        if type(name) == "string" then
            local state = Plain(r.state)
            local roll = Plain(r.roll)
            players[#players + 1] = {
                name = name, class = Plain(r.playerClass), kind = KindOf(state), spec = SpecOf(state),
                roll = type(roll) == "number" and roll or nil,
                winner = Plain(r.isWinner) == true, isSelf = Plain(r.isSelf) == true,
            }
        end
    end
    if #players > 0 then d.players = players end
    d.winner = nil
    local w = Plain(info.winner)
    local wName = type(w) == "table" and Plain(w.playerName) or nil
    for _, p in ipairs(d.players) do
        if p.winner or (wName and p.name == wName) then
            p.winner = true
            d.winner = { name = p.name, class = p.class, isSelf = p.isSelf }
        end
    end
    if wName and not d.winner then
        d.winner = { name = wName, class = Plain(w.playerClass), isSelf = Plain(w.isSelf) == true }
    end
    d.allPassed = Plain(info.allPassed) == true
    -- also after the time-up end below: a winner that comes late still shows and is logged
    if (d.winner or d.allPassed) and not d.ended then
        d.ended = true
        d.done, d.doneAt = true, Now()
        Record(d)
    end
end

-- an open roll in the loot history for this item, not bound yet
local function BindFromHistory(d)
    local H = C_LootHistory
    if not (H and H.GetAllEncounterInfos and H.GetSortedDropsForEncounter) then return end
    local encounters = Call(H.GetAllEncounterInfos)
    for _, e in ipairs(type(encounters) == "table" and encounters or {}) do
        local enc = type(e) == "table" and Plain(e.encounterID)
        local list = enc and Call(H.GetSortedDropsForEncounter, enc)
        for _, info in ipairs(type(list) == "table" and list or {}) do
            local key = type(info) == "table" and Plain(info.lootListKey)
            if key and not ByKey(enc, key) and not Finished(info) and ItemID(Plain(info.itemHyperlink)) == d.itemID then
                d.enc, d.key = enc, key
                rl.Apply(d, info)
                return
            end
        end
    end
end

function rl.OnHistoryDrop(enc, key)
    enc, key = Plain(enc), Plain(key)
    local H = C_LootHistory
    if not (enc and key and H and H.GetSortedInfoForDrop) then return end
    local info = Call(H.GetSortedInfoForDrop, enc, key)
    if type(info) ~= "table" then return end
    local d = ByKey(enc, key)
    if not d then
        local link = Plain(info.itemHyperlink)
        d = OpenByItem(ItemID(link), function(x) return x.enc == nil end)
        if not d then
            if Finished(info) then return end   -- an old drop, not one rolling now
            d = NewDrop(type(link) == "string" and link or nil)
        end
        d.enc, d.key = enc, key
    end
    rl.Apply(d, info)
    rl.Cheer(d)
    rl.Refresh()
end

function rl.OnStartRoll(rollID, rollTime)
    rollID = Plain(rollID)
    if not rollID then return end
    for _, d in ipairs(drops) do if d.rollID == rollID then return end end
    local link = Call(GetLootRollItemLink, rollID)
    link = type(link) == "string" and link or nil
    local d = OpenByItem(ItemID(link), function(x) return x.rollID == nil end)
    if not d then
        d = NewDrop(link)
        BindFromHistory(d)
    end
    d.rollID, d.open, d.openedAt = rollID, true, Now()
    local ms = Plain(rollTime)
    if type(ms) ~= "number" or ms <= 0 then
        ms = Call(GetLootRollTimeLeft, rollID)
        if type(ms) ~= "number" or ms <= 0 then ms = 60000 end
    end
    d.rollTime = ms / 1000
    d.rollEnds = Now() + d.rollTime
    local icon, _, _, quality, bop = Call(GetLootRollItemInfo, rollID)
    if icon then d.icon = icon end
    if type(quality) == "number" then d.quality = quality end
    if bop ~= nil then d.bop = bop and true or false end
    rl.Refresh()
end

function rl.OnRollClosed(rollID, all)
    rollID = Plain(rollID)
    for _, d in ipairs(drops) do
        if d.open and (all or d.rollID == rollID) then d.open = false end
    end
    rl.Refresh()
end

-- ---------------------------------------------------------------------------
-- look: taken from the roll window

local function ShellTexture(f)
    if not (f and f.GetRegions) then return nil end
    for _, region in ipairs({ f:GetRegions() }) do
        if region.IsObjectType and region:IsObjectType("Texture") then
            local layer, sub = region:GetDrawLayer()
            if layer == "BACKGROUND" and sub == -8 and region:IsShown() and region:GetAlpha() > 0 then
                local tex = region:GetTexture()
                if tex and not issecret(tex) then return tex end
            end
        end
    end
end

local look = { shell = nil, font = nil }   -- last look seen on a roll window
local function Learn(f)
    local shell = ShellTexture(f)
    if shell then look.shell = shell end
    local name = f and f.Name
    if name and name.GetFont then
        local font, size, flags = name:GetFont()
        if type(font) == "string" and not issecret(font) then
            look.font = { font, Plain(size) or 13, Plain(flags) or "" }
        end
    end
end

local function NewBack(frame)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    frame.bg:SetAllPoints()
    frame.wash = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    frame.wash:SetColorTexture(0, 0, 0, 0.62)
    frame.wash:SetAllPoints()
    frame.edge = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.edge:SetAllPoints()
    frame.edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(frame.edge) end
    frame.edge:SetBackdropBorderColor(0, 0, 0, 1)
    local over = CreateFrame("Frame", nil, frame)
    over:SetAllPoints()
    over:SetFrameLevel(frame:GetFrameLevel() + 6)
    frame.border = over:CreateTexture(nil, "OVERLAY", nil, 7)
    frame.border:SetAllPoints()
end

local function Dress(frame, r, g, b)
    if look.shell then
        frame.bg:SetTexture(look.shell)
        frame.bg:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        frame.bg:SetVertexColor(1, 1, 1, 1)
        frame.wash:Show()
        if HasAtlas(EUI_BORDER) then
            frame.border:SetAtlas(EUI_BORDER); frame.border:Show(); frame.edge:Hide()
        else
            frame.border:Hide(); frame.edge:Show()
        end
    else
        frame.bg:SetColorTexture(0.05, 0.05, 0.07, 0.94)
        frame.wash:Hide(); frame.border:Hide(); frame.edge:Show()
    end
    if r then frame.edge:SetBackdropBorderColor(r, g, b, 1) else frame.edge:SetBackdropBorderColor(0, 0, 0, 1) end
end

local function SetFont(fs, delta, fallback)
    if look.font then
        local ok, valid = pcall(fs.SetFont, fs, look.font[1], math.max(8, look.font[2] - 1 + (delta or 0)), look.font[3])
        if ok and valid ~= false then return end
    end
    fs:SetFontObject(fallback or "GameFontHighlightSmall")
end

local function QualityColor(q)
    local c = type(q) == "number" and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function Price(link)
    if not Get("price") or type(link) ~= "string" then return nil end
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.GetAuctionPriceByItemLink) then return nil end
    local ok, copper = pcall(api.GetAuctionPriceByItemLink, CALLER, link)
    if not ok or type(copper) ~= "number" or copper <= 0 then return nil end
    copper = copper >= 10000 and math.floor(copper / 100) * 100 or copper
    local coin = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    return coin and coin(copper) or (math.floor(copper / 10000) .. "g")
end

-- ---------------------------------------------------------------------------
-- pieces: a copy of the window, the line, the list

local pool = {}

local function ItemButton(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnEnter", function(self)
        if type(self.link) ~= "string" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        -- right click closes the roll window it sits in
        if button == "RightButton" then
            if self.onRight then self.onRight() end
            return
        end
        if IsModifiedClick and IsModifiedClick("CHATLINK") and type(self.link) == "string" then
            ChatFrameUtil.InsertLink(self.link)
        end
    end)
    return b
end

local function NewCopy()
    local c = CreateFrame("Frame", nil, UIParent)
    c:SetFrameStrata("DIALOG")
    NewBack(c)
    c.item = ItemButton(c, 34)
    c.item:SetPoint("LEFT", c, "LEFT", 10, 4)
    c.name = c:CreateFontString(nil, "ARTWORK")
    c.name:SetPoint("LEFT", c.item, "RIGHT", 8, 0)
    c.name:SetPoint("RIGHT", c, "RIGHT", -48, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(true)
    c.name:SetMaxLines(2)
    c.pick = c:CreateTexture(nil, "ARTWORK")
    c.pick:SetSize(30, 30)
    c.pick:SetPoint("RIGHT", c, "RIGHT", -10, 4)
    c.pick:SetAlpha(0.55)
    c.bar = CreateFrame("StatusBar", nil, c)
    c.bar:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 10, 7)
    c.bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -10, 7)
    c.bar:SetHeight(5)
    c.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    c.bar.bg = c.bar:CreateTexture(nil, "BACKGROUND")
    c.bar.bg:SetAllPoints()
    c.bar.bg:SetColorTexture(0, 0, 0, 0.5)
    return c
end

local function NewRow(l, i)
    local r = CreateFrame("Frame", nil, l.content)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", l.content, "TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", l.content, "TOPRIGHT", 0, -(i - 1) * ROW_H)
    r.pick = r:CreateTexture(nil, "ARTWORK")
    r.pick:SetSize(14, 14)
    r.pick:SetPoint("LEFT", 6, 0)
    r.class = r:CreateTexture(nil, "ARTWORK")
    r.class:SetSize(13, 13)
    r.class:SetPoint("LEFT", r.pick, "RIGHT", 3, 0)
    r.roll = r:CreateFontString(nil, "OVERLAY")
    r.roll:SetPoint("RIGHT", -6, 0)
    r.roll:SetWidth(28)
    r.roll:SetJustifyH("RIGHT")
    r.check = r:CreateTexture(nil, "ARTWORK")
    r.check:SetSize(13, 13)
    r.check:SetPoint("RIGHT", r.roll, "LEFT", -2, 0)
    r.spec = r:CreateFontString(nil, "OVERLAY")
    r.spec:SetPoint("RIGHT", r.check, "LEFT", -4, 0)
    r.spec:SetJustifyH("RIGHT")
    r.wins = r:CreateFontString(nil, "OVERLAY")
    r.wins:SetPoint("RIGHT", r.spec, "LEFT", -6, 0)
    r.wins:SetJustifyH("RIGHT")
    r.name = r:CreateFontString(nil, "OVERLAY")
    r.name:SetPoint("LEFT", r.class, "RIGHT", 4, 0)
    r.name:SetPoint("RIGHT", r.wins, "LEFT", -6, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    l.rows[i] = r
    return r
end

local function NewLine()
    local l = CreateFrame("Button", nil, UIParent)
    l:SetFrameStrata("DIALOG")
    l:SetHeight(LINE_H)
    l:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    NewBack(l)
    l.item = ItemButton(l, LINE_H - 4)
    l.item:SetPoint("LEFT", l, "LEFT", 3, 0)
    l.tag = l:CreateFontString(nil, "OVERLAY")
    l.tag:SetPoint("RIGHT", l, "RIGHT", -6, 0)
    l.tag:SetJustifyH("RIGHT")
    l.text = l:CreateFontString(nil, "OVERLAY")
    l.text:SetPoint("RIGHT", l.tag, "LEFT", -6, 0)
    l.text:SetJustifyH("LEFT")
    l.text:SetWordWrap(false)
    -- the list slides out of the line; its height grows, the rows are clipped
    local list = CreateFrame("Frame", nil, l)
    -- above every roll window and copy: an open list may reach over the next item's window
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetClipsChildren(true)
    list:SetHeight(1)
    NewBack(list)
    list.content = CreateFrame("Frame", nil, list)
    list.rows = {}
    list.more = list:CreateFontString(nil, "OVERLAY")
    list:EnableMouseWheel(true)
    list:Hide()
    l.list, list.cur = list, 0
    -- fun: 100s and 1s float off the line
    l.fx = l:CreateFontString(nil, "OVERLAY")
    l.fx:SetPoint("BOTTOM", l, "TOP", 0, 4)
    l.fx:SetAlpha(0)
    if l.fx.CreateAnimationGroup or l.CreateAnimationGroup then
        local ag = (l.fx.CreateAnimationGroup and l.fx or l):CreateAnimationGroup()
        l.fxMove = ag:CreateAnimation("Translation")
        l.fxMove:SetDuration(2.4)
        local fade = ag:CreateAnimation("Alpha")
        fade:SetFromAlpha(1); fade:SetToAlpha(0)
        fade:SetDuration(1.2); fade:SetStartDelay(1.2)
        ag:SetScript("OnPlay", function() l.fx:SetAlpha(1) end)
        ag:SetScript("OnFinished", function() l.fx:SetAlpha(0) end)
        l.fxAnim = ag
    end
    return l
end

local function Take()
    local s = table.remove(pool)
    if s then return s end
    s = { copy = NewCopy(), line = NewLine() }
    local function wheel(_, delta)
        local d = s.drop
        if not d then return end
        d.offset = math.max(0, math.min((d.offset or 0) - delta, math.max(0, (s.count or 0) - Get("rows"))))
        rl.Refresh()
    end
    s.line:EnableMouseWheel(true)
    s.line:SetScript("OnMouseWheel", wheel)
    s.line.list:SetScript("OnMouseWheel", wheel)
    -- right click closes this drop's copy and line for good
    local function close()
        if s.drop then s.drop.closed = true; rl.Refresh() end
    end
    s.copy:EnableMouse(true)
    s.copy:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then close() end end)
    s.copy.item.onRight, s.line.item.onRight = close, close
    s.line:SetScript("OnClick", function(_, button)
        local d = s.drop
        if not d then return end
        if button == "LeftButton" then
            d.unfolded = not d.unfolded
            rl.Refresh()
        elseif button == "RightButton" then
            close()
        end
    end)
    return s
end

local function Give(s)
    s.copy:Hide(); s.line:Hide(); s.line.list:Hide()
    s.line.list.cur = 0
    s.drop = nil
    pool[#pool + 1] = s
end

-- ---------------------------------------------------------------------------
-- filling

local function FillList(s, d)
    local l = s.line.list
    local list, waiting = rl.Pickers(d.players)
    local firsts = {}
    for _, group in ipairs({ list, waiting }) do
        for _, p in ipairs(group) do
            local f = FirstName(p.name)
            if f then firsts[f] = (firsts[f] or 0) + 1 end
        end
    end
    local all = {}
    for _, p in ipairs(list) do all[#all + 1] = { p = p } end
    if not d.done then for _, p in ipairs(waiting) do all[#all + 1] = { p = p, choosing = true } end end
    s.count = #all
    local shown = math.min(#all, Get("rows"))
    d.offset = math.max(0, math.min(d.offset or 0, #all - shown))
    for i = 1, shown do
        local e = all[i + d.offset]
        local p, r = e.p, l.rows[i] or NewRow(l, i)
        SetFont(r.name, 0); SetFont(r.roll, 0); SetFont(r.spec, -2); SetFont(r.wins, -2)
        if e.choosing then r.pick:Hide() else SetArt(r.pick, SMALL[p.kind]) end
        r.pick:SetDesaturated(p.kind == "pass")
        SetClassIcon(r.class, p.class)
        local first = FirstName(p.name)
        local shownName = p.isSelf and "You" or (first and firsts[first] == 1 and first) or p.name
        r.name:SetText(ClassName(shownName, p.class))
        r.roll:SetText(p.roll and tostring(p.roll) or "")
        if Get("fun") and p.roll == 100 then r.roll:SetTextColor(1, 0.82, 0)
        elseif Get("fun") and p.roll == 1 then r.roll:SetTextColor(1, 0.35, 0.35)
        elseif p.winner then r.roll:SetTextColor(1, 0.82, 0)
        else r.roll:SetTextColor(1, 1, 1) end
        if p.winner then SetArt(r.check, SMALL.check) else r.check:Hide() end
        local won = Get("wins") and rl.WinsBefore(d, p.name) or 0
        r.wins:SetText(won > 0 and ("|cff8c8c8cwon %d|r"):format(won) or "")
        if e.choosing then
            r.spec:SetText("|cff8c8c8c...|r")
        elseif Get("spec") and p.kind == "need" and p.spec == "main" then
            r.spec:SetText("|cff9fd78fMain|r")
        elseif Get("spec") and p.kind == "need" and p.spec == "off" then
            r.spec:SetText("|cffb0b0b0Off|r")
        else
            r.spec:SetText("")
        end
        r:SetAlpha(e.choosing and 0.5 or 1)
        r:Show()
    end
    for i = shown + 1, #l.rows do l.rows[i]:Hide() end
    local more = #all - shown
    SetFont(l.more, -2)
    l.more:ClearAllPoints()
    l.more:SetPoint("BOTTOMRIGHT", l, "BOTTOMRIGHT", -6, 2)
    l.more:SetText(more > 0 and ("|cff8c8c8c%d of %d - scroll|r"):format(shown, #all) or "")
    l.full = shown > 0 and (shown * ROW_H + 2 * PAD + (more > 0 and 10 or 0)) or 0
    Dress(l, QualityColor(d.quality))
end

local function FillLine(s, d, alone)
    local line = s.line
    local list, waiting = rl.Pickers(d.players)
    local text, won = rl.Summary(d, list, waiting)
    SetFont(line.text, won and 1 or 0)
    line.text:SetText(text)
    local tags = {}
    if Get("boe") and (d.boe or d.bop == false) then tags[#tags + 1] = "|cff1eff00BoE|r" end
    local price = Price(d.link)
    if price then tags[#tags + 1] = price end
    SetFont(line.tag, -1)
    line.tag:SetText(table.concat(tags, "  "))
    line.item.link = d.link
    line.item.icon:SetTexture(d.icon or 134400)
    line.item:SetShown(alone)
    line.text:ClearAllPoints()
    line.text:SetPoint("RIGHT", line.tag, "LEFT", -6, 0)
    if alone then line.text:SetPoint("LEFT", line.item, "RIGHT", 5, 0) else line.text:SetPoint("LEFT", line, "LEFT", 7, 0) end
    Dress(line, QualityColor(d.quality))
end

local function MyPick(d)
    for _, p in ipairs(d.players) do if p.isSelf then return p.kind end end
end

local function FillCopy(s, d)
    local c = s.copy
    c:SetSize(d.w or WIN_W, d.h or WIN_H)
    Dress(c, QualityColor(d.quality))
    c.item.link = d.link
    c.item.icon:SetTexture(d.icon or 134400)
    SetFont(c.name, 1, "GameFontNormal")
    c.name:SetText(type(d.link) == "string" and (d.link:match("%[(.-)%]") or "") or "")
    c.name:SetTextColor(QualityColor(d.quality))
    local mine = MyPick(d)
    if mine and BIG[mine] then SetArt(c.pick, BIG[mine]) else c.pick:Hide() end
    local left = (not d.done and d.rollEnds) and math.max(0, d.rollEnds - Now()) or 0
    c.bar:SetMinMaxValues(0, math.max(d.rollTime or 1, 0.001))
    c.bar:SetValue(left)
    c.bar:SetStatusBarColor(QualityColor(d.quality))
    c.bar:SetShown(left > 0)
end

-- 100s and 1s: "Name rolled 100!" rises in gold, a 1 sinks in red
function rl.Cheer(d)
    if not Get("fun") or d.cheered then return end
    for _, p in ipairs(d.players) do
        if p.roll == 100 or p.roll == 1 then
            d.cheered = { name = p.name, class = p.class, roll = p.roll }
        end
    end
end

local function PlayCheer(s, d)
    local c = d.cheered
    if not c or c.played or not s.line.fxAnim then return end
    c.played = true
    local fx = s.line.fx
    SetFont(fx, 4, "GameFontNormalLarge")
    if c.roll == 100 then
        fx:SetText(("|cffffd100%s rolled 100!|r"):format(FirstName(c.name) or "?"))
        s.line.fxMove:SetOffset(0, 40)
    else
        fx:SetText(("|cffff5050%s rolled a 1|r"):format(FirstName(c.name) or "?"))
        s.line.fxMove:SetOffset(0, -30)
    end
    s.line.fxAnim:Stop()
    s.line.fxAnim:Play()
end

-- ---------------------------------------------------------------------------
-- places

local sets = {}   -- [drop] = set

local function Container() return _G.GroupLootContainer end

local function WindowOf(d)
    if not d.rollID or not d.open then return nil end
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f:IsShown() and Plain(f.rollID) == d.rollID then return f end
    end
end

local function SlotOf(f)
    local c = Container()
    for idx, frame in pairs(c and c.rollFrames or {}) do if frame == f then return idx end end
end

local function BaseScale()
    local c = Container()
    local ce = c and c.GetEffectiveScale and Plain(c:GetEffectiveScale())
    local ue = UIParent.GetEffectiveScale and Plain(UIParent:GetEffectiveScale())
    if type(ce) == "number" and type(ue) == "number" and ue > 0 then return ce / ue end
    return 1
end

-- free: the preview, which has no roll window: the game's holder is hidden or moved then
local function SlotPoint(frame, slot, free)
    local c = Container()
    local size = c and Plain(c.reservedSize) or 100
    frame:ClearAllPoints()
    if c and not free then
        frame:SetPoint("CENTER", c, "BOTTOM", 0, size * (slot - 0.5))
    else
        frame:SetPoint("CENTER", UIParent, "BOTTOM", 0, 340 + size * (slot - 0.5))
    end
end

local function Hovered(s, host)
    -- frame:IsMouseOver, not the global MouseIsOver: Forever dropped that one
    local function Over(f) return f:IsShown() and Plain(f:IsMouseOver()) == true end
    if Over(s.line) then return true end
    if s.line.list.cur > 1 and Over(s.line.list) then return true end
    return host ~= nil and Over(host)
end

-- the roll time is over and the window gone, but no winner came in
local function TimeUp(d)
    if d.done or d.demo or d.open then return false end
    return Now() > (d.rollEnds or (d.born + 60)) + GRACE
end
rl.TimeUp = TimeUp

local function Gone(d)
    local now = Now()
    if d.demo and d.demoEnd and now > d.demoEnd then return true end
    if d.done then return now > (d.doneAt or now) + Get("linger") end
    return now - d.born > STALE
end

local function Visible(d)
    if not d.done and not d.open and not d.demo and not d.rollID and #d.players == 0 then return false end
    return true
end

function rl.Refresh()
    if not rl.db or not rl.db.on then
        for d, s in pairs(sets) do Give(s); sets[d] = nil end
        return
    end
    -- drops whose time is up go, unless the mouse is on them
    for i = #drops, 1, -1 do
        local d = drops[i]
        if TimeUp(d) then d.done, d.doneAt = true, Now() end
        local s = sets[d]
        -- mouse on it: the linger time starts over once it leaves
        if s and s.hovered and d.done then d.doneAt = Now() end
        if Gone(d) and not (s and s.hovered) then
            if s then Give(s); sets[d] = nil end
            table.remove(drops, i)
        end
    end
    local taken = {}
    local c = Container()
    for idx in pairs(c and c.rollFrames or {}) do taken[idx] = true end
    local base, size = BaseScale(), Get("size")
    local picked = Get("picked")
    for _, d in ipairs(drops) do
        local win = WindowOf(d)
        -- the game lays a new window out after START_LOOT_ROLL; until then nothing
        -- shows. A window seen and gone means you picked.
        if not win and d.open and (d.seen or Now() - (d.openedAt or 0) > 2) then d.open = false end
        local mode
        if not win and d.open then
            mode = nil
        elseif win then
            d.seen = true
            mode = "live"
            d.slot = SlotOf(win) or d.slot
            Learn(win)
            local w, h = win:GetSize()
            d.w, d.h = Plain(w) or d.w, Plain(h) or d.h
            -- the window's spot on screen in pixels: the copy goes there, not onto the game's
            -- holder, which is hidden or moved once the last roll window closes
            local cx, cy = win:GetCenter()
            local es = win:GetEffectiveScale()
            cx, cy, es = Plain(cx), Plain(cy), Plain(es)
            if cx and cy and es then d.px, d.py = cx * es, cy * es end
        elseif not Visible(d) then
            mode = nil
        else
            -- the preview always shows what stays, even with Hide
            mode = (d.demo and picked == "hide") and "keep" or picked
        end
        if d.closed then mode = nil end
        local s = sets[d]
        if mode == nil or mode == "hide" then
            if s then Give(s); sets[d] = nil end
        else
            if not s then s = Take(); s.drop = d; sets[d] = s end
            ItemData(d)
            local host
            if mode == "live" then
                s.copy:Hide()
                host = win
            else
                if not d.slot or taken[d.slot] then
                    local i = 1
                    while taken[i] do i = i + 1 end
                    d.slot = i
                end
                taken[d.slot] = true
                if mode == "keep" then
                    s.copy:SetScale(base)
                    if d.px and not d.demo then
                        local es = s.copy:GetEffectiveScale()
                        s.copy:ClearAllPoints()
                        -- one full width right of where the window was, so the next roll window stays free
                        s.copy:SetPoint("CENTER", UIParent, "BOTTOMLEFT", d.px / es + (d.w or WIN_W), d.py / es)
                    else
                        SlotPoint(s.copy, d.slot, d.demo)
                        if not d.demo then
                            local p, rel, rp, x, y = s.copy:GetPoint(1)
                            s.copy:ClearAllPoints()
                            s.copy:SetPoint(p, rel, rp, x + (d.w or WIN_W), y)
                        end
                    end
                    FillCopy(s, d)
                    s.copy:Show()
                    host = s.copy
                else
                    s.copy:Hide()
                end
            end
            -- the line: under its window, or alone in the window's place
            local line = s.line
            line:SetScale(base * size)
            line:ClearAllPoints()
            if host then
                local hs = host:GetEffectiveScale() / line:GetEffectiveScale()
                line:SetWidth((Plain(host:GetWidth()) or WIN_W) * hs)
                line:SetPoint("TOP", host, "BOTTOM", 0, -GAP)
            else
                line:SetWidth((d.w or WIN_W) / size)
                SlotPoint(line, d.slot, d.demo)
                -- SlotPoint offsets are in container units; the line is scaled by size too
                local p, rel, rp, x, y = line:GetPoint(1)
                if p then line:ClearAllPoints(); line:SetPoint(p, rel, rp, x / size, y / size) end
            end
            FillLine(s, d, host == nil)
            line:Show()
            FillList(s, d)
            s.host = host
            PlayCheer(s, d)
            local list = line.list
            list:ClearAllPoints()
            list.content:ClearAllPoints()
            -- below, unless the screen ends there (roll windows sit low): then above
            local above = Get("opens") == "above"
            local bottom = not above and line:GetBottom()
            if bottom and bottom - GAP - (list.full or 0) < 0 then above = true end
            if above then
                local top = host or line
                list:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, GAP)
                list:SetPoint("BOTTOMRIGHT", top, "TOPRIGHT", 0, GAP)
            else
                list:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -GAP)
                list:SetPoint("TOPRIGHT", line, "BOTTOMRIGHT", 0, -GAP)
            end
            list.content:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -PAD)
            list.content:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -PAD)
            list.content:SetHeight(math.max(1, list.full))
        end
    end
    rl.Wake()
    rl.Drive()
end

-- no polling: one timer for the next moment a drop changes by itself (roll
-- time over, linger over, stale, the game's window late); the rest is events,
-- the roll windows' OnShow/OnHide and the mouse entering or leaving a line
local wakeGen, wakeAt = 0, nil
function rl.Wake()
    local now, soon = Now(), nil
    local function At(t) if t and t > now and (not soon or t < soon) then soon = t end end
    for _, d in ipairs(drops) do
        if d.demo then At(d.demoEnd)
        elseif d.done then At((d.doneAt or now) + Get("linger"))
        else
            if not d.open then At((d.rollEnds or (d.born + 60)) + GRACE) end
            if d.open and not d.seen then At((d.openedAt or now) + 2) end
            At(d.born + STALE)
        end
    end
    if not soon or soon == wakeAt then return end
    wakeGen, wakeAt = wakeGen + 1, soon
    local gen = wakeGen
    C_Timer.After(soon - now + 0.05, function()
        if gen ~= wakeGen then return end
        wakeAt = nil
        rl.Refresh()
    end)
end

-- several changes in one frame: one Refresh, the next frame (the game lays
-- its roll windows out after OnShow/OnHide)
local soonQueued = false
function rl.Soon()
    if soonQueued then return end
    soonQueued = true
    C_Timer.After(0, function() soonQueued = false; rl.Refresh() end)
end

local hookedWindows = false
local function HookWindows()
    if hookedWindows then return end
    hookedWindows = true
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f.HookScript then
            f:HookScript("OnShow", rl.Soon)
            f:HookScript("OnHide", rl.Soon)
        end
    end
end
rl.HookWindows = HookWindows

-- every frame while anything shows: unfold and fold the lists, run the clock
local driver = CreateFrame("Frame")
local function OnUpdate(_, elapsed)
    local any = false
    local details = Get("details")
    for d, s in pairs(sets) do
        any = true
        local was = s.hovered
        s.hovered = Hovered(s, s.host)
        if s.hovered ~= was then
            -- the linger time starts over once the mouse leaves
            if not s.hovered and d.done then d.doneAt = Now() end
            rl.Soon()
        end
        local want
        if details == "always" then want = true
        elseif details == "click" then want = d.unfolded == true
        else want = s.hovered end
        local list = s.line.list
        local target = want and (list.full or 0) or 0
        if list.cur ~= target then
            if list.cur < target then list.cur = math.min(target, list.cur + SLIDE * elapsed)
            else list.cur = math.max(target, list.cur - SLIDE * elapsed) end
        end
        if list.cur > 0.5 then
            list:SetHeight(list.cur)
            list:SetAlpha(math.min(1, list.cur / math.max(1, list.full or 1)))
            list:Show()
        else
            list:Hide()
        end
        if s.copy:IsShown() and not d.done and d.rollEnds then
            s.copy.bar:SetValue(math.max(0, d.rollEnds - Now()))
        end
    end
    if not any then driver:SetScript("OnUpdate", nil) end
end

function rl.Drive()
    if next(sets) and not driver:GetScript("OnUpdate") then
        driver:SetScript("OnUpdate", OnUpdate)
    end
end

-- ---------------------------------------------------------------------------
-- preview: a made-up roll that plays out in about 8 seconds

function rl.Preview()
    -- the hub sits on the same layer: out of the way, so the preview is seen
    local hub = _G.MirogaUtilitiesPanel
    if hub and hub:IsShown() then hub:Hide() end
    for i = #drops, 1, -1 do
        if drops[i].demo then
            local s = sets[drops[i]]
            if s then Give(s); sets[drops[i]] = nil end
            table.remove(drops, i)
        end
    end
    local me = UnitName("player") or "You"
    local myClass = select(2, UnitClass("player"))
    local d = NewDrop("|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r")
    d.demo, d.demoEnd = true, Now() + 9 + Get("linger")
    d.icon, d.quality, d.bop = 132940, 4, true
    d.rollTime, d.rollEnds = 8, Now() + 8
    local S = STATE
    local function P(name, class, state, roll, isSelf)
        return { playerName = name, playerClass = class, state = state, roll = roll, isSelf = isSelf }
    end
    local steps = {
        { 0, { P(me, myClass, S.NeedMainSpec, nil, true), P("Thrall Hellscream", "SHAMAN", S.NoRoll), P("Jaina Proudmoore", "MAGE", S.NoRoll),
            P("Uther Lightbringer", "PALADIN", S.NoRoll), P("Valeera Sanguinar", "ROGUE", S.NoRoll) } },
        { 2, { P(me, myClass, S.NeedMainSpec, nil, true), P("Thrall Hellscream", "SHAMAN", S.NeedOffSpec), P("Jaina Proudmoore", "MAGE", S.Greed),
            P("Uther Lightbringer", "PALADIN", S.NoRoll), P("Valeera Sanguinar", "ROGUE", S.Pass) } },
        { 4, { P(me, myClass, S.NeedMainSpec, 87, true), P("Thrall Hellscream", "SHAMAN", S.NeedOffSpec, 100), P("Jaina Proudmoore", "MAGE", S.Greed, 93),
            P("Uther Lightbringer", "PALADIN", S.Greed, 15), P("Valeera Sanguinar", "ROGUE", S.Pass) } },
    }
    for _, step in ipairs(steps) do
        C_Timer.After(step[1], function()
            if not d.demoEnd then return end
            rl.Apply(d, { rollInfos = step[2] })
            rl.Cheer(d)
            rl.Refresh()
        end)
    end
    C_Timer.After(6, function()
        rl.Apply(d, { rollInfos = steps[3][2], winner = P(me, myClass, S.NeedMainSpec, 87, true) })
        rl.Refresh()
    end)
    rl.Refresh()
end

-- ---------------------------------------------------------------------------
-- roll messages in chat: picks and rolls hidden on request, results stay

local LOOT_LINK = "|HlootHistory:[^|]*|h.-|h%s*:?%s*"
local SPAM = {
    "LOOT_ROLL_NEED", "LOOT_ROLL_GREED", "LOOT_ROLL_TRANSMOG", "LOOT_ROLL_DISENCHANT",
    "LOOT_ROLL_PASSED", "LOOT_ROLL_PASSED_AUTO", "LOOT_ROLL_PASSED_AUTO_FEMALE",
    "LOOT_ROLL_NEED_SELF", "LOOT_ROLL_GREED_SELF", "LOOT_ROLL_TRANSMOG_SELF", "LOOT_ROLL_DISENCHANT_SELF",
    "LOOT_ROLL_PASSED_SELF", "LOOT_ROLL_PASSED_SELF_AUTO",
    "LOOT_ROLL_ROLLED_NEED", "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "LOOT_ROLL_ROLLED_GREED",
    "LOOT_ROLL_ROLLED_TRANSMOG", "LOOT_ROLL_ROLLED_DE", "LOOT_ROLL_LOST_ROLL",
}

-- a Blizzard format ("%s has selected Need for: %s", "%1$s") as an anchored Lua pattern
function rl.Pattern(format)
    if type(format) ~= "string" or issecret(format) then return nil end
    format = format:gsub(LOOT_LINK, ""):gsub("%s+$", "")
    if format == "" then return nil end
    format = format:gsub("%%(%d)%$", "%%")
    format = format:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    format = format:gsub("%%s", "\1"):gsub("%%d", "\2")
    format = format:gsub("\1", ".-"):gsub("\2", "[%%d,%%.]+")
    return "^" .. format .. "$"
end

local spamPatterns
function rl.IsSpam(line, formats)
    if type(line) ~= "string" or issecret(line) then return false end
    if not formats then
        if not spamPatterns then
            spamPatterns = {}
            for _, name in ipairs(SPAM) do
                local p = rl.Pattern(_G[name])
                if p then spamPatterns[#spamPatterns + 1] = p end
            end
        end
        formats = spamPatterns
    end
    line = line:gsub(LOOT_LINK, ""):gsub("%s+$", "")
    for _, p in ipairs(formats) do
        if line:find(p) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- roll history window: this run's finished rolls, newest first

local hist
local HIST_ROWS = 14

local function Ago(t)
    if not t or t == 0 or not time then return "" end
    local s = time() - t
    if s < 60 then return "now" end
    if s < 3600 then return math.floor(s / 60) .. "m" end
    return math.floor(s / 3600) .. "h"
end

local function HistRow(i)
    local r = CreateFrame("Button", nil, hist)
    r:SetHeight(24)
    r:SetPoint("TOPLEFT", hist, "TOPLEFT", 10, -34 - (i - 1) * 25)
    r:SetPoint("TOPRIGHT", hist, "TOPRIGHT", -10, -34 - (i - 1) * 25)
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.08)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local K = root.UI
    r.when = K.Text(r, 11, K.T.muted)
    r.when:SetPoint("RIGHT", -4, 0)
    r.when:SetWidth(30)
    r.when:SetJustifyH("RIGHT")
    r.win = K.Text(r, 11)
    r.win:SetPoint("RIGHT", r.when, "LEFT", -6, 0)
    r.win:SetJustifyH("RIGHT")
    r.item = K.Text(r, 11)
    r.item:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.item:SetPoint("RIGHT", r.win, "LEFT", -8, 0)
    r.item:SetJustifyH("LEFT")
    r.item:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if type(e.link) == "string" then pcall(GameTooltip.SetHyperlink, GameTooltip, e.link) end
        GameTooltip:AddLine(" ")
        if e.boss then GameTooltip:AddLine(e.boss, 0.6, 0.6, 0.6) end
        for _, p in ipairs(e.picks or {}) do
            local spec = (p.kind == "need" and p.spec == "off") and " (off)" or ""
            GameTooltip:AddDoubleLine(Inline(p.kind) .. " " .. ClassName(p.name, p.class) .. spec .. (p.winner and (" " .. Inline("check")) or ""),
                p.roll and tostring(p.roll) or "", 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        local e = self.entry
        if e and type(e.link) == "string" and IsModifiedClick and IsModifiedClick("CHATLINK") then
            ChatFrameUtil.InsertLink(e.link)
        end
    end)
    return r
end

local function FillHistory()
    if not (hist and hist:IsShown()) then return end
    local r = Run()
    local log = r and r.log or {}
    hist.title:SetText(("Roll history%s  |cff8c8c8c%d items|r"):format(r and r.name and (" - " .. r.name) or "", #log))
    hist.offset = math.max(0, math.min(hist.offset or 0, #log - HIST_ROWS))
    hist.empty:SetShown(#log == 0)
    for i = 1, HIST_ROWS do
        local row = hist.rows[i] or HistRow(i)
        hist.rows[i] = row
        local e = log[#log - (i - 1) - hist.offset]
        row.entry = e
        if e then
            local icon = type(e.link) == "string" and select(5, Call(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, e.link))
            row.icon:SetTexture(icon or 134400)
            row.item:SetText((e.link or "?") .. (e.boss and ("  |cff8c8c8c" .. e.boss .. "|r") or ""))
            local roll
            for _, p in ipairs(e.picks or {}) do if p.winner then roll = p.roll end end
            row.win:SetText(e.allPassed and "|cff8c8c8ceveryone passed|r"
                or (e.winner and (ClassName(FirstName(e.winner), e.class) .. (roll and (" |cffffffff" .. roll .. "|r") or "")) or ""))
            row.when:SetText(Ago(e.t))
            row:Show()
        else
            row:Hide()
        end
    end
end
rl.HistoryChanged = FillHistory

function rl.ToggleHistory()
    if not hist then
        hist = CreateFrame("Frame", "MirogaRollHistory", UIParent, "BackdropTemplate")
        hist:SetSize(460, 34 + HIST_ROWS * 25 + 10)
        hist:SetPoint("CENTER")
        hist:SetFrameStrata("HIGH")
        local K = root.UI
        K.Skin(hist)
        hist:EnableMouse(true)
        hist:SetMovable(true)
        hist:RegisterForDrag("LeftButton")
        hist:SetScript("OnDragStart", hist.StartMoving)
        hist:SetScript("OnDragStop", hist.StopMovingOrSizing)
        hist:SetClampedToScreen(true)
        hist.title = K.Text(hist, 14, K.ACCENT)
        hist.title:SetPoint("TOPLEFT", 12, -10)
        hist.empty = K.Text(hist, 12, K.T.muted)
        hist.empty:SetPoint("CENTER")
        hist.empty:SetText("No loot rolls in this dungeon or raid (older than 2 days are cleared).")
        local close = K.CloseX(hist)
        close:SetPoint("TOPRIGHT", -2, -2)
        local clear = K.FlatButton(hist, "Clear", 70, function() rl.ClearHistory(); FillHistory() end)
        clear:SetHeight(22)
        clear:SetPoint("RIGHT", close, "LEFT", -4, 0)
        hist.rows, hist.offset = {}, 0
        hist:EnableMouseWheel(true)
        hist:SetScript("OnMouseWheel", function(_, delta)
            hist.offset = (hist.offset or 0) - delta
            FillHistory()
        end)
        if UISpecialFrames then table.insert(UISpecialFrames, "MirogaRollHistory") end
        hist:Hide()
    end
    hist:SetShown(not hist:IsShown())
    FillHistory()
end

-- ---------------------------------------------------------------------------
-- settings

function rl.SetOpt(key, value)
    if not rl.db then return end
    rl.db[key] = value
    rl.Refresh()
end

function rl.Set(value)
    rl.SetOpt("on", value and true or false)
end

local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, a, b)
    if event == "ADDON_LOADED" then
        if a ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("RollList", self) then return end
        rl.db = root.DB("MirogaUtilitiesDB", "rollList")
        rl.db.trace = nil   -- the 1.66.4 debug trace
        rl.Prune()
        if rl.db.on == nil then rl.db.on = true end
        if not C_LootHistory then return end
        HookWindows()
        self:RegisterEvent("START_LOOT_ROLL")
        self:RegisterEvent("CANCEL_LOOT_ROLL")
        self:RegisterEvent("CANCEL_ALL_LOOT_ROLLS")
        self:RegisterEvent("LOOT_HISTORY_UPDATE_DROP")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        if addFilter then
            addFilter("CHAT_MSG_LOOT", function(_, _, msg, ...)
                if rl.db and rl.db.on and Get("hideSpam") and rl.IsSpam(msg) then return true end
                return false, msg, ...
            end)
        end
    elseif event == "START_LOOT_ROLL" then
        rl.OnStartRoll(a, b)
    elseif event == "CANCEL_LOOT_ROLL" then
        rl.OnRollClosed(a, false)
    elseif event == "CANCEL_ALL_LOOT_ROLLS" then
        rl.OnRollClosed(nil, true)
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        rl.OnHistoryDrop(a, b)
    elseif event == "PLAYER_ENTERING_WORLD" then
        rl.CheckRun()
    end
end)
