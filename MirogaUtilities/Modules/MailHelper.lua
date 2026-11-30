-- Mail helper: the send tab fills in the other character of a pair as the
-- recipient (Miroga <-> Aandy, the bank), and every mail gets a subject.
--
-- Subject: Blizzard's SendMailFrame_Update names the mail after the first
-- attachment, but in the Forever client only inside
-- "if itemCount > 0 and C_Mail.IsCODEnabled()". Forever has C.O.D. off, so
-- the subject stays empty and Send stays grey. A hook after
-- SendMailFrame_CanSend (which runs after every attachment, money or text
-- change) does the same naming: "Item (20)", or the gold amount for a
-- money-only mail. A subject you typed yourself is never replaced.
local _, root = ...
local mh = {}
root.MailHelper = mh

mh.DEFAULTS = { recipient = true, subject = true, money = true, charList = true, a = "Miroga Tegridy", b = "Aandy Bank" }
mh.auto = nil       -- the subject we wrote last; anything else came from you
mh.filled = 0       -- recipients filled this session (hub status)

local function Lower(s) return type(s) == "string" and strlower(strtrim(s)) or "" end
local function First(s) return (Lower(s):match("^(%S+)")) or "" end

-- the pair partner of `me`, or nil when `me` is in no pair
function mh.Partner(me, a, b)
    me, a, b = Lower(me), strtrim(a or ""), strtrim(b or "")
    if me == "" or a == "" or b == "" then return nil end
    if me == Lower(a) then return b end
    if me == Lower(b) then return a end
    -- UnitName may come without the surname, the setting with it (or the other way)
    if First(me) == First(a) then return b end
    if First(me) == First(b) then return a end
end

function mh.MyName()
    local name = UnitName and UnitName("player")
    if issecretvalue and issecretvalue(name) then return nil end
    return name
end

function mh.FillRecipient()
    local db = mh.db
    if not (db and db.recipient) or not SendMailNameEditBox then return end
    if SendMailNameEditBox:GetText() ~= "" then return end
    local other = mh.Partner(mh.MyName(), db.a, db.b)
    if not other then return end
    SendMailNameEditBox:SetText(other)
    SendMailNameEditBox:SetCursorPosition(#other)
    mh.filled = mh.filled + 1
    -- straight on to the attachments, not into the name box
    if SendMailNameEditBox:HasFocus() then SendMailNameEditBox:ClearFocus() end
end

-- "12g 3s 50c" for a money-only mail
function mh.MoneyText(copper)
    local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

-- what the subject should be right now: first attachment, else money, else ""
function mh.WantedSubject()
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if HasSendMailItem(i) then
            local name, _, _, count = GetSendMailItem(i)
            if type(name) == "string" and name ~= "" then
                if (count or 1) > 1 then return name .. " (" .. count .. ")" end
                return name
            end
        end
    end
    if mh.db.money and SendMailMoney and MoneyInputFrame_GetCopper then
        local copper = MoneyInputFrame_GetCopper(SendMailMoney) or 0
        if copper > 0 then return mh.MoneyText(copper) end
    end
    return ""
end

local busy = false
function mh.UpdateSubject()
    local db = mh.db
    if busy or not (db and db.subject) or not SendMailSubjectEditBox then return end
    local current = SendMailSubjectEditBox:GetText()
    if current ~= "" and current ~= mh.auto then return end   -- yours, keep it
    local wanted = mh.WantedSubject()
    if wanted == current then mh.auto = wanted ~= "" and wanted or nil; return end
    busy = true
    SendMailSubjectEditBox:SetText(wanted)   -- OnTextChanged runs CanSend again: Send lights up
    busy = false
    mh.auto = wanted ~= "" and wanted or nil
end

function mh.Hook()
    if mh.hooked or not SendMailFrame_CanSend then return false end
    hooksecurefunc("SendMailFrame_CanSend", mh.UpdateSubject)
    -- send tab opened (a reply writes the sender in afterwards, so replies stay replies)
    if SendMailFrame then SendMailFrame:HookScript("OnShow", mh.FillRecipient) end
    if MailFrame then MailFrame:HookScript("OnShow", function() mh.BuildList(); mh.RefreshList() end) end
    -- after a sent mail the form is emptied: same partner again
    hooksecurefunc("SendMailFrame_Reset", function()
        mh.auto = nil
        if SendMailFrame and SendMailFrame:IsShown() then mh.FillRecipient() end
    end)
    mh.hooked = true
    return true
end

function mh.Set(key, value)
    if not mh.db then return end
    if key == "a" or key == "b" then mh.db[key] = strtrim(value or "") else mh.db[key] = value and true or false end
    if key == "charList" then mh.RefreshList() end
end

-- ---------------------------------------------------------------------------
-- Your characters next to the mailbox: class color, both professions as icons,
-- a click writes the name in as recipient. The list fills itself: Syndicator
-- (Baganator) knows every character, and each character puts itself and its
-- professions into MirogaUtilitiesDB.mailChars at login (shared: Core CHAR_SHARED).

local issecret = issecretvalue or function() return false end

-- "Name Surname" (Forever's surnames), the way mail wants it
function mh.FullName()
    local get = UnitFullName or UnitName
    local name, surname = get("player")
    if issecret(name) or issecret(surname) or type(name) ~= "string" or name == "" then return nil end
    if type(surname) == "string" and surname ~= "" then return name .. " " .. surname end
    return name
end

function mh.Remember()
    local chars = mh.chars
    local me = mh.FullName()
    if not (chars and me) then return end
    local _, class = UnitClass("player")
    local profs = {}
    if GetProfessions and GetProfessionInfo then
        local p1, p2 = GetProfessions()
        for _, index in ipairs({ p1 or false, p2 or false }) do
            if index then
                local name, icon = GetProfessionInfo(index)
                if icon then profs[#profs + 1] = { name = name, icon = icon } end
            end
        end
    end
    chars[me] = { class = class, faction = UnitFactionGroup("player"), realm = GetRealmName(), profs = profs }
    if mh.RefreshList then mh.RefreshList() end
end

-- every character Baganator's Syndicator knows (logged in once with it): name -> details
local function Syndicator()
    local data = type(SYNDICATOR_DATA) == "table" and SYNDICATOR_DATA.Characters
    local out = {}
    for _, c in pairs(type(data) == "table" and data or {}) do
        local d = type(c) == "table" and c.details
        if type(d) == "table" and type(d.character) == "string" then out[d.character] = d end
    end
    return out
end

-- the others you can mail: same realm and faction, by name. Found by themselves:
-- from Syndicator, and from every character's own login (that one adds the professions).
function mh.Others()
    local me, list, seen = mh.FullName(), {}, {}
    local chars, syn = mh.chars or {}, Syndicator()
    local mine, mineSyn = me and chars[me], me and syn[me]
    for name, c in pairs(chars) do
        if name ~= me and (not mine or (c.realm == mine.realm and c.faction == mine.faction)) then
            seen[name] = true
            list[#list + 1] = { name = name, class = c.class, profs = c.profs or {} }
        end
    end
    local faction = (mine and mine.faction) or UnitFactionGroup("player")
    for name, d in pairs(syn) do
        if name ~= me and not seen[name] and d.faction == faction
            and (not mineSyn or d.realmNormalized == mineSyn.realmNormalized) then
            list[#list + 1] = { name = name, class = d.className, profs = {} }
        end
    end
    table.sort(list, function(x, y) return x.name < y.name end)
    return list
end

function mh.SendTo(name)
    if SendMailFrame and not SendMailFrame:IsShown() and MailFrameTab2 then MailFrameTab2:Click() end
    if not SendMailNameEditBox then return end
    SendMailNameEditBox:SetText(name)
    SendMailNameEditBox:SetCursorPosition(#name)
    if SendMailNameEditBox:HasFocus() then SendMailNameEditBox:ClearFocus() end
end

local list
local ROW_H, LIST_W = 22, 190

local function ListRow(i)
    local r = list.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, list)
    r:SetSize(LIST_W - 12, ROW_H)
    r:SetPoint("TOPLEFT", 6, -26 - (i - 1) * ROW_H)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r.icons = {}
    for k = 1, 2 do
        local t = r:CreateTexture(nil, "ARTWORK")
        t:SetSize(16, 16)
        t:SetPoint("RIGHT", -2 - (2 - k) * 19, 0)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.icons[k] = t
    end
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.text:SetPoint("LEFT", 4, 0)
    r.text:SetPoint("RIGHT", r.icons[1], "LEFT", -4, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:SetScript("OnClick", function(self) mh.SendTo(self.name) end)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.name)
        for _, p in ipairs(self.profs) do GameTooltip:AddLine(p.name or "?", 1, 1, 1) end
        GameTooltip:AddLine("Click: recipient", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    list.rows[i] = r
    return r
end

function mh.RefreshList()
    if not list then return end
    local others = (mh.db and mh.db.charList) and mh.Others() or {}
    list:SetShown(#others > 0)
    for i, c in ipairs(others) do
        local r = ListRow(i)
        r.name, r.profs = c.name, c.profs
        r.text:SetText(c.name)
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
        if color then r.text:SetTextColor(color.r, color.g, color.b) else r.text:SetTextColor(1, 1, 1) end
        for k = 1, 2 do
            local p = c.profs[k]
            r.icons[k]:SetShown(p ~= nil)
            if p then r.icons[k]:SetTexture(p.icon) end
        end
        r:Show()
    end
    for i = #others + 1, #list.rows do list.rows[i]:Hide() end
    list:SetHeight(32 + #others * ROW_H)
end

function mh.BuildList()
    if list or not MailFrame then return end
    list = CreateFrame("Frame", "MirogaMailCharList", MailFrame, "BackdropTemplate")
    list:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 4, 0)
    list:SetWidth(LIST_W)
    list:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    list:SetBackdropColor(0.06, 0.06, 0.07, 0.92)
    local a = root.ACCENT or { 0.25, 0.88, 0.82 }
    list:SetBackdropBorderColor(a[1], a[2], a[3], 0.6)
    local title = list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Your characters")
    list.rows = {}
    mh.list = list
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGIN" or event == "SKILL_LINES_CHANGED" then
        mh.Remember()
        return
    end
    if name == "MirogaUtilities" then
        if root.Off("MailHelper", self) then return end
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        MirogaUtilitiesDB.mail = MirogaUtilitiesDB.mail or {}
        mh.db = MirogaUtilitiesDB.mail
        for key, value in pairs(mh.DEFAULTS) do
            if mh.db[key] == nil then mh.db[key] = value end
        end
        MirogaUtilitiesDB.mailChars = MirogaUtilitiesDB.mailChars or {}
        mh.chars = MirogaUtilitiesDB.mailChars
        events:RegisterEvent("PLAYER_LOGIN")
        events:RegisterEvent("SKILL_LINES_CHANGED")
    end
    -- Blizzard_MailFrame may load on demand
    if mh.db and mh.Hook() then self:UnregisterEvent("ADDON_LOADED") end
end)
