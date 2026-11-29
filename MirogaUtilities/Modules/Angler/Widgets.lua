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

---------------------------------------------------------------------------
-- Themes: "classic" (flat, square), "modern" (rounded, soft shadows), "midnight" (Modern's pieces in a true dark
-- mode) and "wow" (the game's own
-- frames and art, like the profession window: metal frame, inset panels, red buttons, gold text).
-- The palette is changed in place, so every widget picks it up.
---------------------------------------------------------------------------
local MODERN_COLORS = {
    bg      = { 0.047, 0.051, 0.071, 1 },
    sidebar = { 0.071, 0.078, 0.106, 1 },
    panel   = { 0.086, 0.094, 0.129, 1 },
    panel2  = { 0.118, 0.129, 0.173, 1 },
    border  = { 1, 1, 1, 0.075 },
    hover   = { 0.150, 0.165, 0.220, 1 },
    muted   = { 0.60, 0.64, 0.72 },
    dim     = { 0.40, 0.43, 0.50 },
}
-- Midnight: a true dark mode on Modern's rounded pieces - neutral near-black (no blue tint), soft white text and a
-- violet accent of its own, the same whatever your faction
local MIDNIGHT_COLORS = {
    bg      = { 0.039, 0.039, 0.047, 1 },   -- #0A0A0C
    sidebar = { 0.063, 0.063, 0.075, 1 },   -- #101013
    panel   = { 0.082, 0.082, 0.098, 1 },   -- #151519
    panel2  = { 0.110, 0.110, 0.129, 1 },   -- #1C1C21
    border  = { 1, 1, 1, 0.07 },
    hover   = { 0.141, 0.137, 0.173, 1 },   -- #24232C
    text    = { 0.925, 0.925, 0.945 },      -- #ECECF1
    muted   = { 0.596, 0.596, 0.643 },      -- #9898A4
    dim     = { 0.384, 0.384, 0.420 },      -- #62626B
    accent  = { 0.655, 0.545, 0.980 },      -- #A78BFA
    info    = { 0.773, 0.710, 0.988 },      -- #C5B5FC
}
-- the reference design's colours: dark browns, cream text, warm grey, gold for what matters
local WOW_COLORS = {
    bg      = { 0.035, 0.031, 0.024, 1 },   -- #090806
    sidebar = { 0.082, 0.063, 0.047, 1 },   -- #15100C
    panel   = { 0.129, 0.086, 0.051, 1 },   -- #21160D
    panel2  = { 0.165, 0.106, 0.063, 1 },   -- #2A1B10
    border  = { 0.463, 0.314, 0.129, 1 },   -- #765021
    hover   = { 0.941, 0.769, 0.302, 0.10 },
    text    = { 0.945, 0.898, 0.784 },      -- #F1E5C8
    muted   = { 0.612, 0.569, 0.494 },      -- #9C917E
    dim     = { 0.430, 0.395, 0.340 },
    gold    = { 0.941, 0.769, 0.302 },      -- #F0C44D
    accent  = { 0.941, 0.769, 0.302 },
}

-- The theme is fixed when the addon loads: picking another one in Settings takes effect after a
-- reload (the widgets on screen were built for the one in use)
local loadedTheme

local function ThemeFromSettings()
    local t = ns.settings and ns.settings.theme
    if t == "classic" then return "classic" end
    if t == "modern" then return "modern" end
    if t == "midnight" then return "midnight" end
    -- the Warcraft style (UI\Style.lua) is the default; it brings all of its own art
    return "wow"
end

function ns.Theme() return loadedTheme or ThemeFromSettings() end
-- (Midnight is built from Modern's rounded pieces: everything Modern draws, it draws in its own colours)
function ns.IsMidnight() return ns.Theme() == "midnight" end
function ns.IsModern() return ns.Theme() == "modern" or ns.IsMidnight() end
function ns.IsWow() return ns.Theme() == "wow" end

ns.Listen("DB_READY", function()
    loadedTheme = ThemeFromSettings()
    local colors = (ns.IsMidnight() and MIDNIGHT_COLORS) or (ns.IsModern() and MODERN_COLORS)
        or (ns.IsWow() and WOW_COLORS) or nil
    if not colors then return end
    for key, color in pairs(colors) do
        for i = 1, 4 do C[key][i] = color[i] end
    end
end)

---------------------------------------------------------------------------
-- The WoW style's components live in UI\Style.lua (ns.UI): panels, buttons, icon frames, bars,
-- the window frame... The functions below hand over to them, so every page shares one look.
-- media\wow keeps the painted scenes behind the character.
---------------------------------------------------------------------------
local KIT = ns.MEDIA .. "wow\\"
ns.KIT = KIT
ns.TITLE_FONT = FONT -- the game's serif (Friz Quadrata), larger, for the big headings

-- A window's frame (floating windows: the item tracker, the mini guide, toasts...)
-- small: a toast or strip - a lighter frame
local function KitWindow(f, small)
    -- a little lighter than the main window's frame, so their content keeps its room
    return ns.UI.CreateFrameBorder(f, { small = small })
end
ns.KitWindow = KitWindow

-- A rounded rectangle made of 4 circle quarters + 3 plain rectangles,
-- so the corners stay perfectly round at any size.
local function Shape(f, sublevel, inset, r, texture, layer)
    local s = { corners = {}, rects = {} }
    local function Corner(point, x, y, l, rt, t, b)
        local tex = f:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
        tex:SetTexture(ns.MEDIA .. (texture or "round"))
        tex:SetSize(r, r)
        tex:SetPoint(point, x, y)
        tex:SetTexCoord(l, rt, t, b)
        s.corners[#s.corners + 1] = tex
        return tex
    end
    local tl = Corner("TOPLEFT", inset, -inset, 0, 0.5, 0, 0.5)
    local tr = Corner("TOPRIGHT", -inset, -inset, 0.5, 1, 0, 0.5)
    local bl = Corner("BOTTOMLEFT", inset, inset, 0, 0.5, 0.5, 1)
    local br = Corner("BOTTOMRIGHT", -inset, inset, 0.5, 1, 0.5, 1)
    local function Rect(a, aTo, aPoint, b, bTo, bPoint)
        local tex = f:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
        tex:SetPoint(a, aTo, aPoint)
        tex:SetPoint(b, bTo, bPoint)
        s.rects[#s.rects + 1] = tex
        return tex
    end
    Rect("TOPLEFT", tl, "TOPRIGHT", "BOTTOMRIGHT", br, "BOTTOMLEFT")   -- middle column
    Rect("TOPLEFT", tl, "BOTTOMLEFT", "BOTTOMRIGHT", bl, "TOPRIGHT")   -- left strip
    Rect("TOPLEFT", tr, "BOTTOMLEFT", "BOTTOMRIGHT", br, "TOPRIGHT")   -- right strip
    function s:SetColor(c, alpha)
        local a = alpha or c[4] or 1
        for _, t in ipairs(self.corners) do t:SetVertexColor(c[1], c[2], c[3], a) end
        for _, t in ipairs(self.rects) do t:SetColorTexture(c[1], c[2], c[3], a) end
    end
    function s:SetShown(v)
        for _, t in ipairs(self.corners) do t:SetShown(v) end
        for _, t in ipairs(self.rects) do t:SetShown(v) end
    end
    -- same call as a plain texture, so row highlights work in both themes
    function s:SetColorTexture(r, g, b, a) self:SetColor({ r, g, b }, a or 1) end
    return s
end

local function RadiusFor(f, wanted)
    local w, h = f:GetWidth(), f:GetHeight()
    local r = wanted or f.mcRadius or ((h > 0 and h <= 30) and 5 or 8)
    local limit = math.min(w > 0 and w or 999, h > 0 and h or 999)
    return math.max(2, math.min(r, math.floor(limit / 2) - 1))
end

-- A background fill for buttons / highlights: rounded in Modern, a plain texture in Classic.
-- Returns an object with :SetColor({r,g,b,a}[, alpha]) and :SetShown(bool)
function ns.Fill(f, radius, inset, sublevel)
    if ns.IsModern() then
        return Shape(f, sublevel or -5, inset or 0, RadiusFor(f, radius))
    end
    if ns.IsWow() then
        -- hover / selected rows: a soft warm band (fades at the ends) instead of a flat colour
        local tex = f:CreateTexture(nil, "BACKGROUND", nil, sublevel or -5)
        tex:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
        tex:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
        local function Paint(c, alpha)
            local a = alpha or c[4] or 1
            if c == C.hover or c == C.accent or c == C.gold then
                tex:SetTexture(ns.UI.File("row-hl"))
                local k = (c == C.hover) and 1.7 or 0.9
                tex:SetVertexColor(1, 0.74, 0.36, math.min(0.6, a * k))
            else
                tex:SetColorTexture(c[1], c[2], c[3], a)
            end
        end
        return {
            SetColor = function(_, c, alpha) Paint(c, alpha) end,
            SetShown = function(_, v) tex:SetShown(v) end,
            SetColorTexture = function(_, r, g, b, a) Paint({ r, g, b }, a) end,
        }
    end
    local tex = f:CreateTexture(nil, "BACKGROUND", nil, sublevel or -5)
    tex:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
    tex:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
    return {
        SetColor = function(_, c, alpha) tex:SetColorTexture(c[1], c[2], c[3], alpha or c[4] or 1) end,
        SetShown = function(_, v) tex:SetShown(v) end,
        SetColorTexture = function(_, ...) tex:SetColorTexture(...) end,
    }
end

-- Soft drop shadow around a floating window (Modern). In the WoW theme a floating window gets
-- the game's metal frame instead.
function ns.Shadow(f, size, alpha)
    if ns.IsWow() then
        return KitWindow(f, (f:GetHeight() or 0) < 160 or (f:GetWidth() or 0) < 260)
    end -- (UI.CreateFrameBorder)
    if not ns.IsModern() or f.mcShadow then return end
    size = size or 22
    local parts = {}
    local function Part(l, r, t, b)
        local tex = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        tex:SetTexture(ns.MEDIA .. "soft")
        tex:SetTexCoord(l, r, t, b)
        tex:SetVertexColor(0, 0, 0, alpha or 0.6)
        parts[#parts + 1] = tex
        return tex
    end
    local o = size * 0.35 -- the corners start a bit inside the frame, so they meet the rounded edge
    local tl = Part(0, 0.5, 0, 0.5)
    tl:SetSize(size, size); tl:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", o, -o)
    local tr = Part(0.5, 1, 0, 0.5)
    tr:SetSize(size, size); tr:SetPoint("BOTTOMLEFT", f, "TOPRIGHT", -o, -o)
    local bl = Part(0, 0.5, 0.5, 1)
    bl:SetSize(size, size); bl:SetPoint("TOPRIGHT", f, "BOTTOMLEFT", o, o)
    local br = Part(0.5, 1, 0.5, 1)
    br:SetSize(size, size); br:SetPoint("TOPLEFT", f, "BOTTOMRIGHT", -o, o)
    local top = Part(0.499, 0.501, 0, 0.5)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    local bottom = Part(0.499, 0.501, 0.5, 1)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left = Part(0, 0.5, 0.499, 0.501)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local right = Part(0.5, 1, 0.499, 0.501)
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    f.mcShadow = parts
end

-- The thin accent line along the top of a panel
function ns.TopAccent(f)
    local t = f:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(unpack(C.accent))
    -- the game's frames have their own top edge
    if ns.IsWow() then t:SetAlpha(0) end
    local inset = ns.IsModern() and RadiusFor(f) or 1
    t:SetPoint("TOPLEFT", inset, -1)
    t:SetPoint("TOPRIGHT", -inset, -1)
    t:SetHeight(2)
    return t
end

function ns.Style(f, bg, border)
    if ns.IsWow() then
        if f.mcWindow then return end
        local UI = ns.UI
        local panelBg = bg == C.bg or bg == C.panel or bg == C.panel2 or bg == C.sidebar
        local focus = border == C.accent or border == C.gold
        -- text boxes and small boxes are cavities sunk into the panel
        if f.GetObjectType and f:GetObjectType() == "EditBox" then
            return UI.SkinPanel(f, focus and "focus" or "inset")
        end
        if panelBg then
            local w, h = f:GetWidth() or 0, f:GetHeight() or 0
            if w > 0 and h > 0 and math.min(w, h) <= 24 then return UI.SkinPanel(f, "inset") end
            return UI.SkinPanel(f, border == C.accent and "selected" or "normal")
        elseif bg == C.hover then
            return UI.SkinPanel(f, border == C.accent and "selected" or "hover")
        elseif border == C.accent and bg ~= C.accent then
            return UI.SkinPanel(f, "selected")
        end
        -- a colour of its own (badges, a ticked box): a small tinted metal plate
        return UI.SkinChip(f, bg, border)
    elseif ns.IsModern() then
        -- rounded: a border-coloured shape with the background shape 1px inside it
        if not f.mcRound then
            if f.SetBackdrop then f:SetBackdrop(nil) end
            local r = RadiusFor(f)
            f.mcRound = { edge = Shape(f, -7, 0, r), fill = Shape(f, -6, 1, math.max(1, r - 1)) }
        end
        f.mcRound.edge:SetColor(border or C.border)
        f.mcRound.fill:SetColor(bg)
        return
    end
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(unpack(bg))
    f:SetBackdropBorderColor(unpack(border or C.border))
end

-- Section titles ("GOLD", "MATERIALS", "YOUR GUIDE"): gold in the WoW theme, like the game's labels.
-- Decided on the English text, so a Greek title is gold too.
local function IsTitle(text)
    return type(text) == "string" and #text >= 4 and not text:find("|", 1, true)
        and text:find("%u") ~= nil and text:find("%l") == nil
end

function ns.Text(parent, size, color, flags)
    local fs = ns.LocalizeFontString(parent:CreateFontString(nil, "OVERLAY"))
    fs:SetFont(FONT, size, flags or "")
    fs:SetTextColor(unpack(color or C.text))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if ns.IsWow() then
        local set = fs.SetText
        function fs:SetText(text)
            set(self, text)
            if IsTitle(text) then
                self:SetTextColor(unpack(C.accent))
                -- section titles get the subtle shadow of the game's labels
                self:SetShadowColor(0, 0, 0, 0.85)
                self:SetShadowOffset(1, -1)
            end
        end
    end
    return fs
end

-- A text that stays as it is in every language, in the game's font (the logo)
function ns.RawText(parent, size, color, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size, flags or "")
    -- (patch-372, the user: "Iron Maiden" fine, a Russian name in boxes) another player's name or note in letters the
    -- game's font doesn't have (Cyrillic on a non-Russian client, Greek, Korean): the font that has them, then back
    -- (the font its caller asks for later - another size - is remembered and comes back)
    local set, setFont = fs.SetText, fs.SetFont
    local base = { FONT, size, flags or "" }
    function fs:SetFont(path, s, fl)
        base = { path, s, fl }
        if self.mcScript then return setFont(self, self.mcScript, s, fl) end
        return setFont(self, path, s, fl)
    end
    function fs:SetText(text)
        local need = ns.ScriptFont and ns.ScriptFont(text, true)
        if need then
            if self.mcScript ~= need then setFont(self, need, base[2], base[3]) end
            self.mcScript = need
        elseif self.mcScript then
            self.mcScript = nil
            setFont(self, base[1], base[2], base[3])
        end
        return set(self, text)
    end
    fs:SetTextColor(unpack(color or C.text))
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- The open / closed chevron of a list header: the WoW style's gold arrow, or the line icon
function ns.ChevronFile(open)
    if ns.IsWow() then return ns.UI.File(open and "arrow-down" or "arrow") end
    return ns.MEDIA .. (open and "chevdown" or "chevron")
end

function ns.Icon(parent, name, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    if ns.IsWow() and (name == "chevron" or name == "chevdown") then
        -- the gold arrow has a shadow around it, so it is drawn a little larger
        t:SetSize(size * 1.4, size * 1.4)
        t:SetTexture(ns.ChevronFile(name == "chevdown"))
    else
        t:SetTexture(ns.MEDIA .. name)
    end
    t:SetVertexColor(unpack(color or C.text))
    return t
end

function ns.Click()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
end

-- The WoW style's button (UI.CreateWoWButton): crimson (primary) or dark bronze, normal / hover /
-- pressed / disabled
local function WowButton(parent, text, w, h, onClick, style)
    return ns.UI.CreateWoWButton(parent, text, w, h, onClick, style)
end

-- Flat button. style: "primary" (accent) or "ghost"
function ns.Button(parent, text, w, h, onClick, style)
    if ns.IsWow() then return WowButton(parent, text, w, h, onClick, style) end
    local b = CreateFrame("Button", nil, parent, BACKDROP)
    b:SetSize(w, h)
    b.style = style or "ghost"
    b.label = ns.Text(b, 11)
    b.label.mcFitTo = b -- a longer translation shrinks to fit the button
    b.label.mcMinSize = 9 -- (patch-503-home) never below 9
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    function b:Paint()
        local hover = self:IsMouseOver()
        if not self:IsEnabled() then
            -- (1.8.9: switched off - grey, no hover; the WoW style's button has its own disabled art)
            ns.Style(self, C.panel2)
            self.label:SetTextColor(unpack(C.muted))
            self:SetAlpha(0.5)
            self.mcGrey = true
            return
        end
        if self.mcGrey then self:SetAlpha(1); self.mcGrey = nil end -- (only what the grey look changed)
        if self.style == "primary" then
            local a = C.accent
            local k = hover and 1.12 or 1
            ns.Style(self, { a[1] * k, a[2] * k, a[3] * k, 1 }, { a[1], a[2], a[3], 1 })
            self.label:SetTextColor(1, 1, 1)
        else
            ns.Style(self, hover and C.hover or C.panel2)
            self.label:SetTextColor(unpack(hover and C.text or C.muted))
        end
    end
    b:SetScript("OnEnter", b.Paint)
    b:SetScript("OnLeave", b.Paint)
    b:SetScript("OnShow", b.Paint)
    b:SetScript("OnEnable", b.Paint)
    b:SetScript("OnDisable", b.Paint)
    b:SetScript("OnClick", function(self) ns.Click(); onClick(self) end)
    b:Paint()
    return b
end

-- Round-feel icon button (for media controls, close, stars...)
function ns.IconButton(parent, icon, size, onClick, tooltip, iconScale)
    local wow = ns.IsWow()
    -- the WoW style closes with its forged red X
    if icon == "close" and wow then
        return ns.UI.CreateCloseButton(parent, math.max(20, size - 4), onClick)
    end
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    if wow then
        -- a button on a window's edge sits above the window's frame
        if parent.mcWindow then b:SetFrameLevel(parent:GetFrameLevel() + 60) end
        -- a warm glow behind the icon on hover instead of a flat fill
        local glow = ns.UI.Texture(b, "glow", "BACKGROUND", -5, "ADD")
        glow:SetPoint("TOPLEFT", -size * 0.25, size * 0.25)
        glow:SetPoint("BOTTOMRIGHT", size * 0.25, -size * 0.25)
        b.bg = {
            SetColor = function(_, c, alpha) glow:SetVertexColor(1, 0.72, 0.3, (alpha == 0) and 0 or 0.35) end,
            SetShown = function(_, v) glow:SetShown(v) end,
            SetColorTexture = function() end,
        }
    else
        b.bg = ns.Fill(b, math.floor(size / 2))
    end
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

-- Progress bar with optional "rested" overlay
-- Modern: a rounded pill bar
local function RoundBar(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    local r = math.max(2, math.floor(h / 2))
    f.bg = ns.Fill(f, r, 0, -7)
    f.bg:SetColor({ 1, 1, 1 }, 0.07)
    local function Piece()
        local p = CreateFrame("Frame", nil, f)
        p:SetPoint("TOPLEFT")
        p:SetPoint("BOTTOMLEFT")
        p:SetWidth(h)
        p.fill = ns.Fill(p, r)
        return p
    end
    f.extra = Piece()
    f.fillPiece = Piece()
    f.fillPiece:SetFrameLevel(f.extra:GetFrameLevel() + 1)
    function f:SetProgress(value, color, extra, extraColor)
        local width = self:GetWidth()
        value = math.max(0, math.min(1, value or 0))
        -- a pill can't be thinner than it is tall, so tiny values show as a dot
        self.fillPiece:SetWidth(math.max(h, width * value))
        self.fillPiece.fill:SetColor(color or C.accent)
        self.fillPiece:SetShown(value > 0)
        extra = math.max(0, math.min(1 - value, extra or 0))
        if extra > 0 then
            local ec = extraColor or C.rested
            self.extra:SetWidth(math.max(h, width * (value + extra)))
            self.extra.fill:SetColor(ec, 0.45)
            self.extra:Show()
        else
            self.extra:Hide()
        end
    end
    return f
end

function ns.Bar(parent, w, h)
    if ns.IsModern() then return RoundBar(parent, w, h) end
    -- WoW style: cavity, gold fill with a sheen, bronze frame (UI.CreateProgressBar)
    if ns.IsWow() then return ns.UI.CreateProgressBar(parent, w, math.max(6, h)) end
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(1, 1, 1, 0.06)
    f.extra = f:CreateTexture(nil, "BORDER")
    f.extra:SetPoint("TOPLEFT")
    f.extra:SetPoint("BOTTOMLEFT")
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT")
    -- value and extra are 0..1
    function f:SetProgress(value, color, extra, extraColor)
        local width = self:GetWidth()
        value = math.max(0, math.min(1, value or 0))
        self.fill:SetColorTexture(unpack(color or C.accent))
        self.fill:SetWidth(math.max(0.001, width * value))
        self.fill:SetShown(value > 0)
        extra = math.max(0, math.min(1 - value, extra or 0))
        if extra > 0 then
            local ec = extraColor or C.rested
            self.extra:SetColorTexture(ec[1], ec[2], ec[3], 0.45)
            self.extra:SetWidth(width * (value + extra))
            self.extra:Show()
        else
            self.extra:Hide()
        end
    end
    return f
end

-- Horizontal slider, value 0..1
function ns.Slider(parent, w, onChange)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(w, 16)
    s:EnableMouse(true)
    s.track = s:CreateTexture(nil, "BACKGROUND")
    s.track:SetHeight(4)
    s.track:SetPoint("LEFT")
    s.track:SetPoint("RIGHT")
    s.track:SetColorTexture(1, 1, 1, 0.1)
    s.fill = s:CreateTexture(nil, "ARTWORK")
    s.fill:SetHeight(4)
    s.fill:SetPoint("LEFT")
    s.knob = s:CreateTexture(nil, "OVERLAY")
    if ns.IsWow() then
        s.track:SetColorTexture(0, 0, 0, 0.65)
        s.knob:SetSize(16, 16)
        s.knob:SetTexture(ns.UI.File("header-gem"))
    elseif ns.IsModern() then
        s.knob:SetSize(14, 14)
        s.knob:SetTexture(ns.MEDIA .. "round")
    else
        s.knob:SetSize(12, 12)
        s.knob:SetColorTexture(1, 1, 1, 1)
    end
    function s:SetValue(v)
        v = math.max(0, math.min(1, v))
        self.value = v
        if ns.IsWow() then
            self.fill:SetTexture(ns.UI.File("bar-fill"))
            self.fill:SetVertexColor(unpack(ns.UI.GOLD))
        else
            self.fill:SetColorTexture(unpack(C.accent))
        end
        self.fill:SetWidth(math.max(0.001, w * v))
        self.knob:ClearAllPoints()
        self.knob:SetPoint("CENTER", self, "LEFT", w * v, 0)
    end
    local function FromCursor(self)
        local x = GetCursorPosition() / self:GetEffectiveScale()
        local v = (x - self:GetLeft()) / w
        self:SetValue(v)
        onChange(self.value)
    end
    s:SetScript("OnMouseDown", function(self)
        FromCursor(self)
        self:SetScript("OnUpdate", FromCursor)
    end)
    s:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    s:SetValue(0)
    return s
end

-- Virtual scrolling list. createRow(row) builds a row once, updateRow(row, item) fills it.
---------------------------------------------------------------------------
-- Tables: the Codex > Recipes look, shared by every list of rows.
-- ns.TableHead(parent, width, height): a faint band, gold caps labels (head:Label), a line under it.
-- ns.TableRow(row, index): a darker tint every other row (row:Stripe(list) in the list's update), a
-- line under it, the warm band on hover (row:Paint(hover)), a brighter band and a gold mark at the
-- left edge when row.selected is set.
---------------------------------------------------------------------------
function ns.HeadColor() return ns.IsWow() and ns.UI.GOLD or C.muted end

local function TableLine(f, alpha)
    local t
    if ns.IsWow() then
        t = ns.UI.Texture(f, "nav-sep", "BORDER", 1)
        t:SetHeight(8 * ns.UI.K)
        t:SetPoint("BOTTOMLEFT", 0, -4 * ns.UI.K)
        t:SetPoint("BOTTOMRIGHT", 0, -4 * ns.UI.K)
        t:SetAlpha(alpha)
    else
        t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(1, 1, 1, alpha > 0.7 and 0.08 or 0.05)
        t:SetHeight(1)
        t:SetPoint("BOTTOMLEFT")
        t:SetPoint("BOTTOMRIGHT")
    end
    return t
end

function ns.TableHead(parent, width, height)
    local head = CreateFrame("Frame", nil, parent)
    head:SetSize(width, height or 22)
    head.band = head:CreateTexture(nil, "BACKGROUND")
    head.band:SetAllPoints()
    head.band:SetColorTexture(0, 0, 0, ns.IsWow() and 0.32 or 0.12)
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
            if ns.IsWow() then self.bg:SetColor(C.gold, 0.5) else self.bg:SetColor(C.accent, 0.16) end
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
        self.tint:SetColorTexture(0, 0, 0, odd and (ns.IsWow() and 0.2 or 0.1) or 0)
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

---------------------------------------------------------------------------
-- A line that doesn't fit gets a slightly smaller font (down to `min`) before it's cut off;
-- hovering it still shows everything. `lines`: how many lines the text may use (default 1).
---------------------------------------------------------------------------
