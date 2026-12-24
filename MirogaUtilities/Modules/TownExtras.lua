-- Town extras: mailboxes, auctioneers, bankers and trainers that Naowh's town map
-- does not know yet. The positions come from Wowhead's Forever database
-- (Modules/TownExtrasData.lua) and are added to Naowh's own lists after login:
--   NaowhForever.TownMailboxes[uiMap] = { { x, y, "mail", "Mailbox", "", nil, "AH" }, ... }
--   NaowhForever.TownNPCs[uiMap]      = { { x, y, kind, name, title, class, factions, npcID }, ... }
-- Naowh draws them like its own pins (world map, minimap, its search).
-- Nothing is added twice: a mailbox near one Naowh already has, or an NPC
-- whose name Naowh already lists on that map, is skipped.
local _, root = ...
local te = {}
root.TownExtras = te

local NEAR = 1.5
te.added = { mail = 0, npc = 0, maps = 0 }
te.done = false

local function NearOne(list, x, y)
    for _, e in ipairs(list) do
        local dx, dy = (e[1] or 0) - x, (e[2] or 0) - y
        if dx * dx + dy * dy < NEAR * NEAR then return true end
    end
    return false
end

local function Named(list, name)
    for _, e in ipairs(list) do
        if e[4] == name then return true end
    end
    return false
end

local function Copy(e)
    return { e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8] }
end

-- Naowh's lists, only while they look like the format above. A Naowh update
-- that changes them makes te.broken say why, and nothing is written.
local function EntryOK(e)
    return type(e) == "table" and type(e[1]) == "number" and type(e[2]) == "number"
        and type(e[3]) == "string" and (e[4] == nil or type(e[4]) == "string")
end

local function ListsOK(lists)
    for _, list in pairs(lists) do
        if type(list) ~= "table" then return false end
        if list[1] ~= nil then return EntryOK(list[1]) end
    end
    return true
end

function te.Lists()
    local nf = _G.NaowhForever
    if type(nf) ~= "table" then return end
    local mail, npcs = nf.TownMailboxes, nf.TownNPCs
    if (mail ~= nil and (type(mail) ~= "table" or not ListsOK(mail)))
        or (npcs ~= nil and (type(npcs) ~= "table" or not ListsOK(npcs))) then
        te.broken = "Naowh's town lists changed format, nothing added"
        return
    end
    te.broken = nil
    return mail, npcs
end

function te.Inject()
    if te.done then return end
    local mailLists, npcLists = te.Lists()
    local data = root.TownExtrasData
    if not (mailLists or npcLists) or type(data) ~= "table" then return end
    local nf = { TownMailboxes = mailLists, TownNPCs = npcLists }
    local maps = {}
    if type(nf.TownMailboxes) == "table" then
        for map, spots in pairs(data.mail or {}) do
            local list = nf.TownMailboxes[map]
            if not list then
                list = {}
                nf.TownMailboxes[map] = list
            end
            for _, s in ipairs(spots) do
                if not NearOne(list, s[1], s[2]) then
                    list[#list + 1] = { s[1], s[2], "mail", "Mailbox", "", nil, "AH" }
                    te.added.mail = te.added.mail + 1
                    maps[map] = true
                end
            end
        end
    end
    if type(nf.TownNPCs) == "table" then
        for map, npcs in pairs(data.npcs or {}) do
            local list = nf.TownNPCs[map]
            if not list then
                list = {}
                nf.TownNPCs[map] = list
            end
            for _, e in ipairs(npcs) do
                if not Named(list, e[4]) then
                    list[#list + 1] = Copy(e)
                    te.added.npc = te.added.npc + 1
                    maps[map] = true
                end
            end
        end
    end
    for _ in pairs(maps) do te.added.maps = te.added.maps + 1 end
    te.done = true
end

-- what the data file holds, for the hub page
function te.Counts()
    local data = root.TownExtrasData or {}
    local mail, npc = 0, 0
    for _, spots in pairs(data.mail or {}) do mail = mail + #spots end
    for _, list in pairs(data.npcs or {}) do npc = npc + #list end
    return mail, npc
end

-- ---------------------------------------------------------------------------
-- learning in game: Wowhead does not know every spot (Darnassus has two
-- mailboxes there). Opening a mailbox, bank, auction house or trainer that
-- the map does not show yet stores the spot account-wide in MirogaTownLearnDB
-- and draws it right away. The player stands next to it, so the player's
-- position is the spot.

local issecret = issecretvalue or function() return false end

local function Plain(v) return v ~= nil and not issecret(v) end

local function Here()
    if not (C_Map and C_Map.GetBestMapForUnit) then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not Plain(map) or not map then return end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not Plain(x) or not x or x == 0 then return end
    return map, math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10
end

local function LearnDB()
    local db = root.DB("MirogaTownLearnDB")
    db.mail = db.mail or {}
    db.npcs = db.npcs or {}
    return db
end

local function Redraw()
    if WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.RefreshAllDataProviders then
        pcall(WorldMapFrame.RefreshAllDataProviders, WorldMapFrame)
    end
end

-- learned spots go into Naowh's lists like the Wowhead ones
local function AddLearned()
    local mailLists, npcLists = te.Lists()
    if not (mailLists or npcLists) then return end
    local nf = { TownMailboxes = mailLists, TownNPCs = npcLists }
    local db = LearnDB()
    if type(nf.TownMailboxes) == "table" then
        for map, spots in pairs(db.mail) do
            nf.TownMailboxes[map] = nf.TownMailboxes[map] or {}
            local list = nf.TownMailboxes[map]
            for _, s in ipairs(spots) do
                if not NearOne(list, s[1], s[2]) then
                    list[#list + 1] = { s[1], s[2], "mail", "Mailbox", "", nil, "AH" }
                end
            end
        end
    end
    if type(nf.TownNPCs) == "table" then
        for map, npcs in pairs(db.npcs) do
            nf.TownNPCs[map] = nf.TownNPCs[map] or {}
            local list = nf.TownNPCs[map]
            for _, e in ipairs(npcs) do
                if not Named(list, e[4]) then list[#list + 1] = Copy(e) end
            end
        end
    end
end

te.learned = 0

function te.LearnMail()
    local nf = { TownMailboxes = (te.Lists()) }
    local map, x, y = Here()
    if not map or type(nf.TownMailboxes) ~= "table" then return end
    nf.TownMailboxes[map] = nf.TownMailboxes[map] or {}
    local list = nf.TownMailboxes[map]
    if NearOne(list, x, y) then return end
    local db = LearnDB()
    db.mail[map] = db.mail[map] or {}
    table.insert(db.mail[map], { x, y })
    list[#list + 1] = { x, y, "mail", "Mailbox", "", nil, "AH" }
    te.learned = te.learned + 1
    root.Say(("new mailbox on the map (%.1f, %.1f)."):format(x, y))
    Redraw()
end

function te.LearnNPC(kind, title)
    local nf = { TownNPCs = select(2, te.Lists()) }
    local map, x, y = Here()
    if not map or type(nf.TownNPCs) ~= "table" then return end
    local name = UnitName("npc")
    if not Plain(name) or not name or name == "" then return end
    nf.TownNPCs[map] = nf.TownNPCs[map] or {}
    local list = nf.TownNPCs[map]
    if Named(list, name) then return end
    local npcID
    local guid = UnitGUID("npc")
    if Plain(guid) and guid then
        local id = select(6, strsplit("-", guid)) -- one value: the rest of the GUID would be tonumber's base
        npcID = tonumber(id)
    end
    local faction = UnitFactionGroup("npc")
    local f = (Plain(faction) and faction == "Alliance" and "A") or (Plain(faction) and faction == "Horde" and "H") or "AH"
    local class
    if kind == "class" then class = select(2, UnitClass("player")) end
    local e = { x, y, kind, name, title or "", class, f, npcID }
    local db = LearnDB()
    db.npcs[map] = db.npcs[map] or {}
    table.insert(db.npcs[map], e)
    list[#list + 1] = Copy(e)
    te.learned = te.learned + 1
    root.Say(("%s added to the map."):format(name))
    Redraw()
end

function te.LearnedCounts()
    local db = LearnDB()
    local mail, npc = 0, 0
    for _, s in pairs(db.mail) do mail = mail + #s end
    for _, s in pairs(db.npcs) do npc = npc + #s end
    return mail, npc
end

function te.ForgetLearned()
    MirogaTownLearnDB = { mail = {}, npcs = {} }
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterAllEvents()
        if root.Off("TownExtras", self) then return end
        te.Inject()
        AddLearned()
        self:RegisterEvent("MAIL_SHOW")
        self:RegisterEvent("BANKFRAME_OPENED")
        self:RegisterEvent("AUCTION_HOUSE_SHOW")
        self:RegisterEvent("TRAINER_SHOW")
        return
    end
    if event == "MAIL_SHOW" then
        te.LearnMail()
    elseif event == "BANKFRAME_OPENED" then
        te.LearnNPC("bank", "Banker")
    elseif event == "AUCTION_HOUSE_SHOW" then
        te.LearnNPC("auction", "Auctioneer")
    elseif event == "TRAINER_SHOW" then
        local trade = IsTradeskillTrainer and IsTradeskillTrainer()
        te.LearnNPC(trade and "profession" or "class", "Trainer")
    end
end)
