-- Theme and reusable widgets.
local _, root = ...
local ns = root.Angler
local GameTooltip = ns.Tooltip -- the same tooltip; our text in the chosen language

local WHITE = "Interface\\Buttons\\WHITE8x8"
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil
-- Miroga style: the hub's font (EllesmereUI's Expressway, else Naowh's), flat and dark
local FONT = STANDARD_TEXT_FONT
do
    local probe = UIParent:CreateFontString()
    for _, path in ipairs({ "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf",
        "Interface\\AddOns\\NaowhForever\\Core\\Media\\Fonts\\Naowh.ttf" }) do
        local ok, valid = pcall(probe.SetFont, probe, path, 12, "")
        if ok and valid ~= false then FONT = path; break end
    end
end
ns.BACKDROP = BACKDROP

local C = {
    bg      = { 0.098, 0.106, 0.114, 0.97 }, -- #191b1d, the hub's
    sidebar = { 0.098, 0.106, 0.114, 1 },
    panel   = { 0.118, 0.125, 0.133, 1 },   -- #1e2022
    panel2  = { 0.140, 0.148, 0.157, 1 },
    border  = { 0.20, 0.21, 0.22, 1 },
    hover   = { 0.25, 0.88, 0.82, 0.18 },
    text    = { 0.94, 0.945, 0.953 },
    muted   = { 0.60, 0.62, 0.65 },
    dim     = { 0.38, 0.40, 0.42 },
    good    = { 0.24, 0.78, 0.45 },
    warn    = { 1.00, 0.72, 0.20 },
    bad     = { 0.90, 0.33, 0.33 },
    gold    = { 1.00, 0.82, 0.25 },
    rested  = { 0.35, 0.55, 1.00 },
    accent  = { 0.25, 0.88, 0.82 },        -- turquoise
    info    = { 0.25, 0.88, 0.82 },
}
ns.C = C
-- (one look only: the hub's flat, square style - the Mastercraft themes and their art are gone)

-- A background fill for buttons / highlights: object with :SetColor({r,g,b,a}[, alpha]), :SetShown(bool)
function ns.Fill(f, radius, inset, sublevel)
    local tex = f:CreateTexture(nil, "BACKGROUND", nil, sublevel or -5)
    tex:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
    tex:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
    return {
        SetColor = function(_, c, alpha) tex:SetColorTexture(c[1], c[2], c[3], alpha or c[4] or 1) end,
        SetShown = function(_, v) tex:SetShown(v) end,
        SetColorTexture = function(_, ...) tex:SetColorTexture(...) end,
    }
end

-- The thin accent line along the top of a panel
function ns.TopAccent(f)
    local t = f:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(unpack(C.accent))
    t:SetPoint("TOPLEFT", 1, -1)
    t:SetPoint("TOPRIGHT", -1, -1)
    t:SetHeight(2)
    return t
end

function ns.Style(f, bg, border)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(unpack(bg))
    f:SetBackdropBorderColor(unpack(border or C.border))
end

function ns.Text(parent, size, color, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size, flags or "")
    fs:SetTextColor(unpack(color or C.text))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end
ns.RawText = ns.Text -- (a count on a button: the same text)

-- The open / closed chevron of a list header
function ns.ChevronFile(open) return ns.MEDIA .. (open and "chevdown" or "chevron") end

function ns.Icon(parent, name, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    t:SetTexture(ns.MEDIA .. name)
    t:SetVertexColor(unpack(color or C.text))
    return t
end

function ns.Click()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
end

-- Icon button (close, book, fold, end session)
function ns.IconButton(parent, icon, size, onClick, tooltip, iconScale)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.bg = ns.Fill(b)
    b.bg:SetColor(C.hover, 0)
    b.icon = ns.Icon(b, icon, size * (iconScale or 0.55), C.muted)
    b.icon:SetPoint("CENTER")
    b.color = C.muted
    function b:SetIcon(name) self.icon:SetTexture(ns.MEDIA .. name) end
    function b:SetIconColor(c) self.color = c; self.icon:SetVertexColor(unpack(c)) end
    b:SetScript("OnEnter", function(self)
        self.bg:SetColor(C.hover)
        if self.color == C.muted then self.icon:SetVertexColor(unpack(C.text)) end
        if tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tooltip)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColor(C.hover, 0)
        self.icon:SetVertexColor(unpack(self.color))
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self, button) onClick(self, button) end)
    return b
end

-- Progress bar (value 0..1)
function ns.Bar(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(1, 1, 1, 0.06)
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT")
    function f:SetProgress(value, color)
        value = math.max(0, math.min(1, value or 0))
        self.fill:SetColorTexture(unpack(color or C.accent))
        self.fill:SetWidth(math.max(0.001, self:GetWidth() * value))
        self.fill:SetShown(value > 0)
    end
    return f
end

---------------------------------------------------------------------------
-- Tables: ns.TableHead(parent, width, height): a faint band, caps labels (head:Label), a line under it.
-- ns.TableRow(row, index): a darker tint every other row (row:Stripe()), a line under it, a band on hover
-- (row:Paint(hover)).
---------------------------------------------------------------------------
function ns.HeadColor() return C.muted end

local function TableLine(f, alpha)
    local t = f:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, 1, 1, alpha > 0.7 and 0.08 or 0.05)
    t:SetHeight(1)
    t:SetPoint("BOTTOMLEFT")
    t:SetPoint("BOTTOMRIGHT")
    return t
end
function ns.TableHead(parent, width, height)
    local head = CreateFrame("Frame", nil, parent)
    head:SetSize(width, height or 22)
    head.band = head:CreateTexture(nil, "BACKGROUND")
    head.band:SetAllPoints()
    head.band:SetColorTexture(0, 0, 0, 0.12)
    head.line = TableLine(head, 0.9)
    -- x: the label's left edge ("LEFT", the default), right edge ("RIGHT") or middle ("CENTER")
    function head:Label(text, x, justify)
        justify = justify or "LEFT"
        local t = ns.Text(self, 10, ns.HeadColor())
        if justify == "LEFT" then
            t:SetPoint("LEFT", self, "LEFT", x, 0)
        elseif justify == "RIGHT" then
            t:SetPoint("RIGHT", self, "LEFT", x, 0)
        else
            t:SetPoint("CENTER", self, "LEFT", x, 0)
        end
        t:SetJustifyH(justify)
        ns.SetUpper(t, text)
        return t
    end
    return head
end

function ns.TableRow(row, index)
    row.index = index
    row.tint = row:CreateTexture(nil, "BACKGROUND", nil, -7)
    row.tint:SetAllPoints()
    row.bg = row.bg or ns.Fill(row, 6)
    row.sep = TableLine(row, 0.5)
    row.mark = row:CreateTexture(nil, "ARTWORK", nil, 3)
    row.mark:SetWidth(3)
    row.mark:SetPoint("TOPLEFT", 0, -5)
    row.mark:SetPoint("BOTTOMLEFT", 0, 5)
    row.mark:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.95)
    row.mark:Hide()
    function row:Paint(hover)
        if self.selected then
            self.bg:SetColor(C.accent, 0.16)
        elseif hover then
            self.bg:SetColor(C.hover)
        else
            self.bg:SetColor(C.hover, 0)
        end
        self.mark:SetShown(self.selected and true or false)
    end
    -- by the row's place in the whole list, so the stripes stay put when it scrolls
    function row:Stripe(list)
        local odd = ((self.index or 1) + (list and list.offset or 0)) % 2 == 0
        self.tint:SetColorTexture(0, 0, 0, odd and 0.1 or 0)
    end
    return row
end

-- Formatting helpers
function ns.Money(copper)
    copper = copper or 0
    if GetMoneyString then return GetMoneyString(copper, true) end
    return GetCoinTextureString(copper)
end

function ns.Duration(sec)
    sec = math.floor(sec or 0)
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    if d > 0 then return ("%dd %dh"):format(d, h) end
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(m)
end
