-- Roll list: under every Need/Greed window, who picked what and rolled how
-- much, live from the loot history, best roll first, the winner gold.
--
-- No hooks on Blizzard's roll frames: on START_LOOT_ROLL the shown
-- GroupLootFrame1..4 are read (item link, place, size), and every
-- LOOT_HISTORY_UPDATE_DROP finds its window by item link. The list hangs
-- under the window while it is up; once you have rolled and the window is
-- gone, it stays where the window was until the roll ends, then 10 s more.
--
-- Look: copied from the window it hangs under at the time it is built:
-- EllesmereUI's shell (its backdrop texture, dark wash and border atlas)
-- when the window has one, else a Blizzard tooltip box; the font of the
-- window's item name; Blizzard's own roll icons (dice, coin, transmog, pass).
local _, root = ...
local rl = {}
root.RollList = rl

local FRAMES = 4
local MAX_ROWS = 12
local ROW_H, PAD, GAP = 16, 6, 2
local RESULT_HOLD = 10   -- seconds a finished roll stays
local STALE = 300        -- seconds without news before a list gives up
local RECENT = 300       -- seconds a closed window's place is remembered
local EUI_BORDER = "AdventureMap_TopBorder"

local issecret = issecretvalue or function() return false end
local function Plain(v) if not issecret(v) then return v end end

local STATE = Enum and Enum.EncounterLootDropRollState or {}
-- choice -> icon atlas, label, sort weight (lower = higher in the list)
local CHOICE = {}
local function Choice(state, atlas, label, weight, r, g, b)
    if state ~= nil then CHOICE[state] = { atlas = atlas, label = label, weight = weight, r = r, g = g, b = b } end
end
Choice(STATE.NeedMainSpec, "lootroll-toast-icon-need-up", "Need", 1, 1, 0.82, 0)
Choice(STATE.NeedOffSpec, "lootroll-toast-icon-need-up", "Need (off spec)", 2, 0.9, 0.7, 0.2)
Choice(STATE.Transmog, "lootroll-toast-icon-transmog-up", "Transmog", 3, 0.8, 0.5, 1)
Choice(STATE.Greed, "lootroll-toast-icon-greed-up", "Greed", 4, 0.3, 0.9, 0.3)
Choice(STATE.Pass, "lootroll-toast-icon-pass-up", "Pass", 9, 0.55, 0.55, 0.55)

local lists = {}   -- [dropKey] = panel
local ending = {}  -- [dropKey] = true once its result timer runs
local recent = {}  -- [itemLink] = { frame, x, y, w, scale, at } of a roll window seen
local pool = {}

-- ---------------------------------------------------------------------------
-- rows: sorting, pure (tested)

-- rollInfos -> sorted rows, the count still choosing
function rl.Rows(info)
    local rows, waiting = {}, 0
    local winner = info and info.winner
    local winName = winner and Plain(winner.playerName)
    for _, r in ipairs(info and info.rollInfos or {}) do
        local state = Plain(r.state)
        local c = state ~= nil and CHOICE[state]
        if c then
            local name = Plain(r.playerName) or "?"
            rows[#rows + 1] = { name = name, class = Plain(r.playerClass), choice = c,
                roll = Plain(r.roll), won = winName ~= nil and name == winName }
        elseif state == STATE.NoRoll then
            waiting = waiting + 1
        end
    end
    table.sort(rows, function(a, b)
        if a.won ~= b.won then return a.won end
        if a.choice.weight ~= b.choice.weight then return a.choice.weight < b.choice.weight end
        local ra, rb = type(a.roll) == "number" and a.roll or -1, type(b.roll) == "number" and b.roll or -1
        if ra ~= rb then return ra > rb end
        return a.name < b.name
    end)
    return rows, waiting
end

-- ---------------------------------------------------------------------------
-- look: taken from the roll window

-- EllesmereUI's shell lays its backdrop at BACKGROUND -8 on the window
local function ShellTexture(f)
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

local function Dress(p, f)
    local shell = f and ShellTexture(f)
    if shell then
        p.bg:SetTexture(shell)
        p.bg:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        p.bg:SetVertexColor(1, 1, 1, 1)
        p.wash:Show()
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(EUI_BORDER) then
            p.border:SetAtlas(EUI_BORDER)
            p.border:Show()
            p.edge:Hide()
        else
            p.border:Hide(); p.edge:Show()
        end
    else
        p.bg:SetColorTexture(0.05, 0.05, 0.07, 0.92)
        p.wash:Hide(); p.border:Hide(); p.edge:Show()
    end
    local font, size, flags
    local name = f and f.Name
    if name and name.GetFont then font, size, flags = name:GetFont() end
    if issecret(font) or type(font) ~= "string" then font = nil end
    p.font = font and { font, math.max(10, (Plain(size) or 13) - 1), Plain(flags) or "" } or nil
end

local function SetFont(fs, p, smaller)
    local fallback = smaller and "GameFontDisableSmall" or "GameFontHighlightSmall"
    if p.font then
        local ok, valid = pcall(fs.SetFont, fs, p.font[1], p.font[2] - (smaller and 1 or 0), p.font[3])
        if ok and valid ~= false then return end
    end
    fs:SetFontObject(fallback)
end

-- ---------------------------------------------------------------------------
-- panel

local function NewPanel()
    local p = CreateFrame("Frame", nil, UIParent)
    p:SetFrameStrata("DIALOG")
    p:SetClampedToScreen(true)
    p.bg = p:CreateTexture(nil, "BACKGROUND", nil, -8)
    p.bg:SetAllPoints()
    p.wash = p:CreateTexture(nil, "BACKGROUND", nil, -7)
    p.wash:SetColorTexture(0, 0, 0, 0.62)
    p.wash:SetAllPoints()
    -- 1px edge for the Blizzard look (and when the atlas is missing)
    p.edge = CreateFrame("Frame", nil, p, "BackdropTemplate")
    p.edge:SetAllPoints()
    p.edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    p.edge:SetBackdropBorderColor(0, 0, 0, 1)
    local over = CreateFrame("Frame", nil, p)
    over:SetAllPoints()
    over:SetFrameLevel(p:GetFrameLevel() + 6)
    p.border = over:CreateTexture(nil, "OVERLAY", nil, 7)
    p.border:SetAllPoints()
    p.title = p:CreateFontString(nil, "OVERLAY")
    p.title:SetPoint("TOPLEFT", PAD + 2, -PAD)
    p.title:SetPoint("TOPRIGHT", -PAD - 2, -PAD)
    p.title:SetJustifyH("LEFT")
    p.title:SetWordWrap(false)
    p.rows = {}
    p.foot = p:CreateFontString(nil, "OVERLAY")
    p.foot:SetJustifyH("LEFT")
    return p
end

local function Row(p, i)
    local row = p.rows[i]
    if row then return row end
    row = {}
    row.icon = p:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 2, ROW_H - 2)
    row.name = p:CreateFontString(nil, "OVERLAY")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.roll = p:CreateFontString(nil, "OVERLAY")
    row.roll:SetJustifyH("RIGHT")
    row.choice = p:CreateFontString(nil, "OVERLAY")
    row.choice:SetJustifyH("RIGHT")
    local top = -(PAD + ROW_H + GAP + (i - 1) * ROW_H)
    row.icon:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 2, top - 1)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.roll:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD - 2, top - 2)
    row.roll:SetWidth(28)
    row.choice:SetPoint("RIGHT", row.roll, "LEFT", -6, 0)
    row.name:SetPoint("RIGHT", row.choice, "LEFT", -6, 0)
    p.rows[i] = row
    return row
end

local function ShowRow(row, show)
    for _, part in pairs(row) do if show then part:Show() else part:Hide() end end
end

local function ClassName(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and c.WrapTextInColorCode and c:WrapTextInColorCode(name) or name
end

local function Place(p)
    p:ClearAllPoints()
    local f = p.frame
    if f and f:IsShown() and f.rollID and GetLootRollItemLink(f.rollID) == p.link then
        p:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -GAP)
        p:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -GAP)
        return
    end
    -- shortcut: two closed windows' lists can overlap at the same spot; fine for 1-2 drops at once
    local spot = recent[p.link]
    if not spot then p:Hide(); return end
    local us = UIParent:GetEffectiveScale()
    p:SetWidth(spot.w * spot.scale / us)
    p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot.x * spot.scale / us, (spot.y - GAP) * spot.scale / us)
end

local function Release(key)
    local p = lists[key]
    if not p then return end
    lists[key] = nil
    p:Hide()
    p.frame, p.link, p.key = nil, nil, nil
    pool[#pool + 1] = p
end

local function Fill(p, info)
    local rows, waiting = rl.Rows(info)
    SetFont(p.title, p)
    local settled = info.winner ~= nil or info.allPassed == true
    if settled and info.winner then
        local w = info.winner
        local roll = Plain(w.roll)
        p.title:SetText(("|cffffd100Won by|r %s%s"):format(ClassName(Plain(w.playerName) or "?", Plain(w.playerClass)),
            type(roll) == "number" and (" (" .. roll .. ")") or ""))
    elseif settled then
        p.title:SetText("|cff8c8c8cEverybody passed|r")
    else
        p.title:SetText(#rows == 0 and "|cff8c8c8cNobody has picked yet|r" or "|cffffd100Rolls|r")
    end
    local shown = math.min(#rows, MAX_ROWS)
    for i = 1, shown do
        local r, row = rows[i], Row(p, i)
        SetFont(row.name, p); SetFont(row.choice, p, true); SetFont(row.roll, p)
        row.icon:SetAtlas(r.choice.atlas)
        row.name:SetText(ClassName(r.name, r.class))
        row.choice:SetText(r.choice.label)
        row.choice:SetTextColor(r.choice.r, r.choice.g, r.choice.b)
        row.roll:SetText(type(r.roll) == "number" and r.roll or "")
        if r.won then row.roll:SetTextColor(1, 0.82, 0) else row.roll:SetTextColor(1, 1, 1) end
        row.icon:SetDesaturated(r.choice.weight == 9)
        ShowRow(row, true)
    end
    for i = shown + 1, #p.rows do ShowRow(p.rows[i], false) end
    local foot = {}
    if #rows > shown then foot[#foot + 1] = ("+%d more"):format(#rows - shown) end
    if waiting > 0 and not settled then foot[#foot + 1] = ("%d still choosing"):format(waiting) end
    local h = PAD + ROW_H + GAP + shown * ROW_H + PAD
    if #foot > 0 then
        SetFont(p.foot, p, true)
        p.foot:SetText("|cff8c8c8c" .. table.concat(foot, " · ") .. "|r")
        p.foot:ClearAllPoints()
        p.foot:SetPoint("TOPLEFT", p, "TOPLEFT", PAD + 2, -(h - PAD))
        p.foot:Show()
        h = h + ROW_H
    else
        p.foot:Hide()
    end
    p:SetHeight(h)
    return settled
end

-- ---------------------------------------------------------------------------
-- roll windows and drops

local function Remember()
    local now = GetTime()
    for i = 1, FRAMES do
        local f = _G["GroupLootFrame" .. i]
        local link = f and f:IsShown() and f.rollID and GetLootRollItemLink(f.rollID)
        local left, top = f and f:GetLeft(), f and f:GetBottom()
        if type(link) == "string" and not issecret(link) and left and top and not issecret(left) then
            recent[link] = { frame = f, x = left, y = top, w = f:GetWidth(), scale = f:GetEffectiveScale(), at = now }
        end
    end
    for link, spot in pairs(recent) do
        if now - spot.at > RECENT then recent[link] = nil end
    end
end

local function WindowFor(link)
    for i = 1, FRAMES do
        local f = _G["GroupLootFrame" .. i]
        if f and f:IsShown() and f.rollID and GetLootRollItemLink(f.rollID) == link then return f end
    end
end

function rl.OnDrop(encounterID, lootKey)
    if not rl.db or not rl.db.on then return end
    encounterID, lootKey = Plain(encounterID), Plain(lootKey)
    if not (encounterID and lootKey and C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then return end
    local info = C_LootHistory.GetSortedInfoForDrop(encounterID, lootKey)
    local link = info and Plain(info.itemHyperlink)
    if type(link) ~= "string" then return end
    local key = encounterID .. ":" .. lootKey
    local p = lists[key]
    if not p then
        local f = WindowFor(link)
        if not f and not recent[link] then return end   -- a drop you never had a window for
        if info.winner ~= nil or info.allPassed == true then
            if not f then return end                       -- already over before we saw it
        end
        p = table.remove(pool) or NewPanel()
        p.key, p.link, p.frame = key, link, f or recent[link].frame
        Dress(p, f or p.frame)
        lists[key] = p
    end
    p.frame = WindowFor(link) or p.frame
    p.news = GetTime()
    Place(p)
    local settled = Fill(p, info)
    p:Show()
    if settled and not ending[key] then
        ending[key] = true
        C_Timer.After(RESULT_HOLD, function()
            ending[key] = nil
            if lists[key] == p then Release(key) end
        end)
    end
end

-- windows close and move; lists follow, stale ones go
local function Tidy()
    local now = GetTime()
    for key, p in pairs(lists) do
        if key ~= "preview" then
            if now - (p.news or now) > STALE then Release(key) else Place(p) end
        end
    end
end

function rl.Preview()
    local key = "preview"
    Release(key)
    local p = table.remove(pool) or NewPanel()
    p.key, p.link, p.frame = key, "preview", nil
    Dress(p, _G.GroupLootFrame1)   -- skinned by EllesmereUI once it has shown a roll
    lists[key] = p
    p:ClearAllPoints()
    p:SetWidth(277)
    p:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    local S = STATE
    Fill(p, { rollInfos = {
        { playerName = UnitName("player") or "You", playerClass = select(2, UnitClass("player")), state = S.NeedMainSpec, roll = 87 },
        { playerName = "Thrallson", playerClass = "SHAMAN", state = S.NeedMainSpec, roll = 42 },
        { playerName = "Mageleine", playerClass = "MAGE", state = S.Greed, roll = 93 },
        { playerName = "Holyfox", playerClass = "PALADIN", state = S.Transmog, roll = 15 },
        { playerName = "Stabbs", playerClass = "ROGUE", state = S.Pass },
        { playerName = "Late", playerClass = "WARRIOR", state = S.NoRoll },
    } })
    p:Show()
    C_Timer.After(8, function() if lists[key] == p then Release(key) end end)
end

function rl.Set(value)
    if rl.db then rl.db.on = value and true or false end
    if not value then for key in pairs(lists) do Release(key) end end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, a, b)
    if event == "ADDON_LOADED" then
        if a ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("RollList", self) then return end
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        MirogaUtilitiesDB.rollList = MirogaUtilitiesDB.rollList or { on = true }
        rl.db = MirogaUtilitiesDB.rollList
        if not C_LootHistory then return end
        self:RegisterEvent("START_LOOT_ROLL")
        self:RegisterEvent("CANCEL_LOOT_ROLL")
        self:RegisterEvent("LOOT_HISTORY_UPDATE_DROP")
        self:RegisterEvent("LOOT_HISTORY_CLEAR_HISTORY")
    elseif event == "START_LOOT_ROLL" or event == "CANCEL_LOOT_ROLL" then
        -- the window is laid out on the next frame
        C_Timer.After(0, function() Remember(); Tidy() end)
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        Remember()
        rl.OnDrop(a, b)
        Tidy()
    elseif event == "LOOT_HISTORY_CLEAR_HISTORY" then
        for key in pairs(lists) do Release(key) end
    end
end)
