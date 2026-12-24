-- Find: type an item's name (or Alt-click any item) and the nearest vendor who sells it gets the
-- game's own map pin (world map, minimap, tracked). Buying the item takes the pin away again.
-- Data: QuestieDB (item "vendors", NPC "spawns"), zones to maps through Questie's ZoneDB.
-- Light: no timers while idle; the vendor item list is read once, in the background, on first open.
local _, root = ...

local fd = { DEFAULTS = { clickMod = "ALT" } }
root.Find = fd

local issecret = issecretvalue or function() return false end
local function Plain(v) if issecret(v) then return nil end return v end

local f = CreateFrame("Frame")
local db, goal, win

-- ---------------------------------------------------------------------------
-- data

local lib, zoneDB
local function Lib()
    if lib == nil then lib = GetLibQuestieDB and GetLibQuestieDB(6, "MirogaUtilities") or false end
    return lib or nil
end
function fd.Ready()
    return Lib() ~= nil and QuestieLoader ~= nil
end

local function Field(kind, id, key)
    local l = Lib()
    if not l then return nil end
    local ok, v = pcall(l[kind].Get, id, key)
    return ok and v or nil
end

local function Vendors(id)
    local v = Field("Item", id, "vendors")
    return type(v) == "table" and #v > 0 and v or nil
end

-- a QuestieDB zone (area ID) as a uiMapID
local function AreaMap(area)
    if not zoneDB then
        local ok, z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
        if not (ok and z and z.GetUiMapIdByAreaId) then return nil end
        zoneDB = z
    end
    local ok, map = pcall(zoneDB.GetUiMapIdByAreaId, zoneDB, area)
    return ok and tonumber(map) or nil
end

local function World(map, x, y)
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok and pos) then return nil end
    return Plain(continent), Plain(pos.x), Plain(pos.y)
end

-- every spot a vendor of the item stands at: { name, sub, map, x, y (0-1), friendly, yards }
local function Spots(id)
    local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local me = C_Map.GetBestMapForUnit("player")
    local pos = me and C_Map.GetPlayerMapPosition(me, "player")
    local mc, mx, my
    if pos then mc, mx, my = World(me, pos.x, pos.y) end
    local out = {}
    for _, npc in ipairs(Vendors(id) or {}) do
        local friends = Field("Npc", npc, "friendlyToFaction")
        local friendly = friends == nil or tostring(friends):find(mine, 1, true) ~= nil
        for area, list in pairs(Field("Npc", npc, "spawns") or {}) do
            local map = AreaMap(area)
            for _, p in ipairs(map and list or {}) do
                if p[1] < 0 then break end -- (QuestieDB's "somewhere unknown")
                local s = { npc = npc, name = Field("Npc", npc, "name") or ("NPC " .. npc), sub = Field("Npc", npc, "subName"),
                    map = map, x = p[1] / 100, y = p[2] / 100, friendly = friendly }
                local c, wx, wy = World(map, s.x, s.y)
                if mx and wx and c == mc then s.yards = math.sqrt((wx - mx) ^ 2 + (wy - my) ^ 2) end
                out[#out + 1] = s
            end
        end
    end
    return out
end

-- friendly first, then the nearest on your continent, then any
function fd.Nearest(id)
    local best, score
    for _, s in ipairs(Spots(id)) do
        local v = (s.friendly and 0 or 1e9) + (s.yards or 1e8)
        if not score or v < score then best, score = s, v end
    end
    return best
end

-- every vendor item by name, read once a few thousand at a time: { id, name, lower }
local sold, building
function fd.Load(onDone)
    if sold or building then return end
    local l = Lib()
    local ok, ids = pcall(l.Item.GetAllIds)
    if not (ok and type(ids) == "table") then return end -- not ready: tried again when the window opens next
    building = { list = {}, i = 1 }
    local ticker
    ticker = C_Timer.NewTicker(0, function()
        local b = building
        for k = b.i, math.min(#ids, b.i + 1999) do
            local id = ids[k]
            local name = Vendors(id) and Field("Item", id, "name")
            if type(name) == "string" then b.list[#b.list + 1] = { id = id, name = name, lower = name:lower() } end
        end
        b.i = b.i + 2000
        if b.i > #ids then
            ticker:Cancel()
            sold, building = b.list, nil
            onDone()
        end
    end)
end

-- names with the text in them: exact first, then those starting with it, then the shortest
function fd.Search(text)
    local q = text:lower()
    local out = {}
    for _, e in ipairs(sold or {}) do
        if e.lower:find(q, 1, true) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b)
        local ea, eb = a.lower == q, b.lower == q
        if ea ~= eb then return ea end
        local sa, sb = a.lower:sub(1, #q) == q, b.lower:sub(1, #q) == q
        if sa ~= sb then return sa end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.id < b.id
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- the pin

local function Count(id) return Plain(C_Item.GetItemCount(id)) or 0 end

function fd.Clear(quiet)
    if not goal then return end
    local s = goal.spot
    goal = nil
    root.ClearPin(s.map, s.x, s.y)
    if not quiet then root.Say("vendor pin removed.") end
end

function fd.Go(id, name)
    name = name or Field("Item", id, "name") or ("item " .. id)
    local s = Vendors(id) and fd.Nearest(id)
    if not s then return root.Say(name .. ": no vendor known to sell it.") end
    local vendors = {}
    for _, npc in ipairs(Vendors(id)) do vendors[npc] = true end
    goal = { item = id, name = name, spot = s, count = Count(id), vendors = vendors }
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(s.map, s.x, s.y))
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    local zone = C_Map.GetMapInfo(s.map)
    root.Say(("%s: |cffffffff%s|r%s, %s %.1f, %.1f%s%s"):format(name, s.name, s.sub and (" <" .. s.sub .. ">") or "",
        zone and zone.name or "?", s.x * 100, s.y * 100, s.yards and (" - %d yd"):format(math.floor(s.yards + 0.5)) or "",
        s.friendly and "" or " |cffff8040(not friendly to you)|r"))
end

-- ---------------------------------------------------------------------------
-- the window: type, Up / Down, Enter; Shift-click an item into it

local ROWS = 8

local function Build()
    local UI = root.UI
    local w = CreateFrame("Frame", "MirogaFindFrame", UIParent, "BackdropTemplate")
    w:SetSize(320, 74)
    w:SetPoint("TOP", 0, -160)
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    UI.Skin(w)
    tinsert(UISpecialFrames, "MirogaFindFrame")
    local title = UI.Text(w, 12, UI.ACCENT)
    title:SetPoint("TOPLEFT", 10, -9)
    title:SetText("Find a vendor")
    UI.CloseX(w):SetPoint("TOPRIGHT", 0, 0)

    local box = CreateFrame("EditBox", nil, w, "BackdropTemplate")
    box:SetSize(300, 22)
    box:SetPoint("TOP", 0, -28)
    box:SetBackdrop({ bgFile = UI.WHITE, edgeFile = UI.WHITE, edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(box) end
    box:SetBackdropColor(0, 0, 0, 0.4)
    box:SetBackdropBorderColor(1, 1, 1, 0.2)
    box:SetFont(UI.FONT, 12, "")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetAutoFocus(false)
    w.box = box
    w.hint = UI.Text(w, 11, UI.T.muted)
    w.hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -5)

    w.rows = {}
    for i = 1, ROWS do
        local b = CreateFrame("Button", nil, w)
        b:SetSize(300, 20)
        b:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -4 - (i - 1) * 20)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 2, 0)
        b.text = UI.Text(b, 12)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.sel = UI.Fill(b, { UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.2 })
        b.sel:SetAllPoints()
        b:SetHighlightTexture(UI.WHITE)
        b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
        b:SetScript("OnClick", function(self) w:Hide(); fd.Go(self.e.id, self.e.name) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.e.id)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        w.rows[i] = b
    end

    function w:Refresh()
        local text = strtrim(box:GetText())
        self.results = #text >= 2 and fd.Search(text) or {}
        local r = self.results
        self.sel = math.min(self.sel or 1, math.max(#r, 1))
        local first = math.max(0, self.sel - ROWS)
        for i, b in ipairs(self.rows) do
            b.e = r[first + i]
            if b.e then
                b.icon:SetTexture(C_Item.GetItemIconByID(b.e.id))
                b.text:SetText(b.e.name)
                b.sel:SetShown(first + i == self.sel)
            end
            b:SetShown(b.e ~= nil)
        end
        self.hint:SetText(not sold and "Reading the vendor list..." or #text < 2 and "Type a name, or Shift-click an item. Enter: pin its vendor."
            or #r == 0 and "No vendor sells an item called that." or (#r > ROWS and ("%d matches - Up / Down"):format(#r) or ""))
        self:SetHeight(74 + math.min(#r, ROWS) * 20)
    end
    box:SetScript("OnTextChanged", function() w.sel = 1; w:Refresh() end)
    box:SetScript("OnArrowPressed", function(_, key)
        w.sel = math.max(1, (w.sel or 1) + (key == "UP" and -1 or key == "DOWN" and 1 or 0))
        w:Refresh()
    end)
    box:SetScript("OnEnterPressed", function()
        local e = w.results and w.results[w.sel or 1]
        if e then w:Hide(); fd.Go(e.id, e.name) end
    end)
    box:SetScript("OnEscapePressed", function() w:Hide() end)
    w:SetScript("OnShow", function(self)
        box:SetText("")
        box:SetFocus()
        fd.Load(function() if self:IsShown() then self:Refresh() end end)
        self:Refresh()
    end)
    w:SetScript("OnHide", function() box:ClearFocus() end)
    w:Hide()
    return w
end

function fd.Toggle()
    if root.Stopped("Find") then return root.Say("Find is off. Turn it on in /mu > Home.") end
    if not fd.Ready() then return root.Say("Find needs Questie and QuestieDB.") end
    win = win or Build()
    win:SetShown(not win:IsShown())
end

-- ---------------------------------------------------------------------------
-- events

local MODS = { ALT = IsAltKeyDown, CTRL = IsControlKeyDown }

-- modifier + left-click on whatever item the tooltip shows: its vendor straight away
local function ItemClick(button)
    local held = MODS[db.clickMod]
    if button ~= "LeftButton" or not (held and held()) or IsShiftKeyDown() or not GameTooltip:IsShown() then return end
    local owner = GameTooltip:GetOwner()
    if not (owner and owner.IsMouseOver and owner:IsMouseOver()) then return end
    local name, _, id = GameTooltip:GetItem()
    id = Plain(id)
    if id and fd.Ready() then fd.Go(id, Plain(name)) end
end

-- "Sells <item>" on the vendor's tooltip while the pin is up
local function UnitTip(tt, data)
    if tt ~= GameTooltip or not goal then return end
    local guid = Plain(data and data.guid)
    local kind, id
    -- not "x and s:match()": "and" keeps only the first capture, id stayed nil
    if type(guid) == "string" then kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)") end
    if kind == "Creature" and goal.vendors[tonumber(id)] then
        tt:AddLine("Sells " .. goal.name .. " (Find)", 0.3, 1, 0.3)
    end
end

f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("Find", self) then return end
        db = root.DB("MirogaUtilitiesDB", "find", fd.DEFAULTS)
        fd.db = db
        self:RegisterEvent("PLAYER_LOGIN")
    elseif event == "PLAYER_LOGIN" then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
            local id = win and win:IsShown() and type(link) == "string" and link:match("item:(%d+)")
            if id then win.box:SetText(link:match("%[(.-)%]") or "") end
        end)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, UnitTip)
        for _, e in ipairs({ "GLOBAL_MOUSE_DOWN", "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA" }) do self:RegisterEvent(e) end
    elseif event == "GLOBAL_MOUSE_DOWN" then
        ItemClick(arg1)
    elseif not goal then
        return
    elseif event == "BAG_UPDATE_DELAYED" then
        if Count(goal.item) > goal.count then
            root.Say("got " .. goal.name .. ".")
            fd.Clear(true)
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        -- another zone: another vendor may be nearer now
        local s = fd.Nearest(goal.item)
        if s and (s.npc ~= goal.spot.npc or s.map ~= goal.spot.map) then fd.Go(goal.item, goal.name) end
    end
end)
