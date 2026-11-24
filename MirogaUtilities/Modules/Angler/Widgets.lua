-- Mastercraft by Shadowblade
-- Theme and reusable widgets.
local ADDON, root = ...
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

function ns.Card(parent, w, h, bg)
    local f = CreateFrame("Frame", nil, parent, BACKDROP)
    f:SetSize(w, h)
    ns.Style(f, bg or C.panel)
    return f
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

---------------------------------------------------------------------------
-- Labels that fit their buttons, in every language
-- ns.TextWidth(text, path, size, flags): how wide a text is in a font (a hidden measuring string, so
--   measuring never changes a label on screen)
-- ns.FitButtonRow(buttons, room, opts): one row of buttons sized for their labels as they read now.
--   The whole row shares one font size: the biggest (opts.size down to opts.min) at which every label
--   fits; a longer label gets a wider button instead of a smaller font. opts: size, min (9), pad (room
--   around a label, both sides together), gap, minW (narrowest button), mode: "fill" (the buttons fill
--   room: spare width goes to the narrow ones first), "equal" (all as wide as the widest label, or
--   minW; when that doesn't fit, as "fill") or nil (each as wide as its label). Returns the widths, the
--   font size and the total width (gaps included). Positions are the caller's.
---------------------------------------------------------------------------
local measure
function ns.TextWidth(text, path, size, flags)
    if not measure then
        measure = UIParent:CreateFontString(nil, "OVERLAY")
        measure:Hide()
    end
    measure:SetFont(path or FONT, size or 12, flags or "")
    measure:SetText(text or "")
    return (measure.GetUnboundedStringWidth and measure:GetUnboundedStringWidth()) or measure:GetStringWidth() or 0
end

-- spare room shared out: every button at least L wide (L as big as the room allows), longer ones keep
-- what they need
local function WaterFill(need, avail)
    local n = #need
    local fixed, L = {}, avail / n
    for _ = 1, n do
        local sum, cnt = 0, 0
        for i = 1, n do if fixed[i] then sum = sum + need[i] else cnt = cnt + 1 end end
        if cnt == 0 then break end
        L = (avail - sum) / cnt
        local changed = false
        for i = 1, n do
            if not fixed[i] and need[i] > L then fixed[i] = true; changed = true end
        end
        if not changed then break end
    end
    local out = {}
    for i = 1, n do out[i] = math.floor(math.max(need[i], L)) end
    return out
end

function ns.FitButtonRow(buttons, room, opts)
    opts = opts or {}
    local n = #buttons
    if n == 0 then return {}, opts.size or 11, 0 end
    local gap, pad, minW = opts.gap or 6, opts.pad or 20, opts.minW or 0
    local labels, paths, flags = {}, {}, {}
    for i, b in ipairs(buttons) do
        local l = b.label or (b.GetFontString and b:GetFontString())
        labels[i] = l
        -- the size this label was made with: the row starts from there every time
        l.mcRowSize = l.mcRowSize or l.mcSize or select(2, l:GetFont()) or 11
        local path, _, fl = l:GetFont()
        paths[i], flags[i] = path, fl
    end
    local maxS = opts.size or labels[1].mcRowSize
    local minS = math.min(maxS, opts.min or 9)
    local avail = room - gap * (n - 1)
    local need, size, total
    for s = maxS, minS, -1 do
        size, need, total = s, {}, 0
        for i, l in ipairs(labels) do
            need[i] = math.ceil(ns.TextWidth(l:GetText() or "", paths[i], s, flags[i])) + pad
            -- (a minimum width is only for when there's room: it never costs a smaller font)
            total = total + math.max(need[i], opts.mode and 0 or minW)
        end
        if total <= avail then break end
    end
    local widths
    if opts.mode == "equal" then
        local tw = minW
        for i = 1, n do tw = math.max(tw, need[i]) end
        if tw * n <= avail then
            widths = {}
            for i = 1, n do widths[i] = tw end
        else
            widths = WaterFill(need, math.max(avail, total))
        end
    elseif opts.mode == "fill" then
        widths = WaterFill(need, math.max(avail, total))
    else
        widths = {}
        for i = 1, n do widths[i] = math.max(need[i], minW) end
    end
    local sum = 0
    for i, b in ipairs(buttons) do
        local l = labels[i]
        l.mcFitTo = nil -- the row fitted it; no shrinking one label on its own
        l:SetFont(paths[i], size, flags[i])
        b:SetWidth(widths[i])
        sum = sum + widths[i]
    end
    return widths, size, sum + gap * (n - 1)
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

-- The skill where the next rank can be learned, as a thin line on a skill bar: Journeyman at 50
-- (of 75), Expert at 125 (of 150), Artisan at 200 (of 225). Cooking, First Aid and Fishing need 225
-- for their Artisan quests - the end of the bar - so no line there; none at 300.
local RANK_AT = { [75] = { 50, "Journeyman" }, [150] = { 125, "Expert" }, [225] = { 200, "Artisan" } }
local QUEST_ARTISAN = { Cooking = true, ["First Aid"] = true, Fishing = true }
function ns.NextRankAt(prof, max)
    local r = RANK_AT[max or 0]
    if not r or (max == 225 and QUEST_ARTISAN[prof]) then return nil end
    return r[1], r[2]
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

-- Segmented control
function ns.Segmented(parent, items, width, height, onSelect)
    -- WoW style: a row of real tab buttons (UI.CreateTabGroup)
    if ns.IsWow() then return ns.UI.CreateTabGroup(parent, items, width, height, onSelect) end
    local h = CreateFrame("Frame", nil, parent, BACKDROP)
    h:SetSize(width, height)
    local wow = ns.IsWow()
    -- WoW style: no box around them - each one is a toggle chip (UI.CreateChipButton)
    if not wow then ns.Style(h, C.panel2) end
    h.buttons = {}
    for i, item in ipairs(items) do
        local b
        if wow then
            b = ns.UI.CreateChipButton(h, (width - 2) / #items, height - 2, item.label)
            b.bg = { SetColor = function() end, SetShown = function() end }
        else
            b = CreateFrame("Button", nil, h)
            b:SetSize((width - 2) / #items, height - 2)
            b.bg = ns.Fill(b, 4, ns.IsModern() and 2 or 0)
            b.label = ns.Text(b, 11)
            b.label.mcFitTo = b
            b.label:SetPoint("CENTER")
            b.label:SetText(item.label)
        end
        b.key = item.key
        b:SetScript("OnClick", function() ns.Click(); onSelect(item.key) end)
        b:SetScript("OnEnter", function(self) self.hover = true; h:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = false; h:Paint() end)
        h.buttons[i] = b
    end
    function h:Paint()
        if wow then
            -- the chosen one: gold border, dark gold fill, a soft glow, bright text; the rest dark
            for _, b in ipairs(self.buttons) do
                b:SetChipState(b.key == self.value, b.hover)
            end
            return
        end
        for _, b in ipairs(self.buttons) do
            if b.key == self.value then
                b.bg:SetColor(C.accent, 0.85)
                b.label:SetTextColor(1, 1, 1)
            elseif b.hover then
                b.bg:SetColor(C.hover)
                b.label:SetTextColor(unpack(C.text))
            else
                b.bg:SetColor(C.hover, 0)
                b.label:SetTextColor(unpack(C.muted))
            end
        end
    end
    function h:SetValue(v) self.value = v; self:Paint() end
    -- the visible segments share the full width: a longer label gets a wider segment, one font size
    -- for the row (smaller only when the row is really tight)
    function h:Layout()
        local visible = {}
        for _, b in ipairs(self.buttons) do
            if b.hidden then b:Hide() else visible[#visible + 1] = b end
        end
        local widths = ns.FitButtonRow(visible, width - 2, { size = self.fontSize or 11, min = 9, pad = 14, gap = 0, mode = "fill" })
        local x = 1
        for i, b in ipairs(visible) do
            b:SetHeight(height - 2)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -1)
            x = x + widths[i]
            b:Show()
        end
    end
    -- a new width (the row next to it changed), and the width the labels would like at full size
    function h:SetRoom(w) width = w; self:SetWidth(w); self:Layout() end
    function h:NaturalWidth() return self:NeededWidth() end
    function h:NeededWidth()
        local sum = 2
        for _, b in ipairs(self.buttons) do
            if not b.hidden then
                local l = b.label
                local path, _, fl = l:GetFont()
                sum = sum + math.ceil(ns.TextWidth(l:GetText() or "", path, l.mcRowSize or 11, fl)) + 14
            end
        end
        return sum
    end
    ns.Listen("LANGUAGE_CHANGED", function() h:Layout() end)
    -- hide a segment that has nothing to show right now
    function h:SetItemShown(key, shown)
        local changed = false
        for _, b in ipairs(self.buttons) do
            if b.key == key and (not b.hidden) ~= (shown and true or false) then
                b.hidden = not shown
                changed = true
            end
        end
        if changed then self:Layout() end
    end
    h:Layout()
    return h
end

-- Toggle switch with label
function ns.Switch(parent, width, label, onToggle)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 24)
    b.label = ns.Text(b, 12)
    b.label:SetPoint("LEFT")
    b.label:SetText(label)
    -- the track is a small frame so it can be a rounded pill in the Modern theme
    b.track = CreateFrame("Frame", nil, b)
    b.track:SetSize(36, 18)
    b.track:SetPoint("RIGHT")
    b.trackFill = ns.Fill(b.track, 9)
    b.knob = b.track:CreateTexture(nil, "OVERLAY")
    b.knob:SetSize(14, 14)
    if ns.IsWow() then
        -- a bronze-rimmed checkbox with a gold tick, label on its right (UI.CreateCheckbox)
        b.track:Hide()
        b.boxFrame = ns.UI.CreateCheckbox(b, 20)
        b.boxFrame:SetPoint("LEFT", 0, 0)
        b.box, b.check = b.boxFrame.box, b.boxFrame.check
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", b.boxFrame, "RIGHT", 7, 0)
        function b:SetOn(v)
            self.on = v
            self.boxFrame:SetChecked(v)
        end
        b:SetScript("OnClick", function(self) ns.Click(); onToggle(not self.on) end)
        b:SetScript("OnEnter", function(self)
            self.boxFrame:SetHover(true)
            self.label:SetTextColor(unpack(ns.UI.GOLD_BRIGHT))
        end)
        b:SetScript("OnLeave", function(self)
            self.boxFrame:SetHover(false)
            self.label:SetTextColor(unpack(C.text))
        end)
        return b
    end
    if ns.IsModern() then
        b.knob:SetTexture(ns.MEDIA .. "round")
    else
        b.knob:SetColorTexture(1, 1, 1, 1)
    end
    function b:SetOn(v)
        self.on = v
        self.knob:ClearAllPoints()
        if v then
            self.trackFill:SetColor(C.accent)
            self.knob:SetPoint("RIGHT", self.track, "RIGHT", -2, 0)
        else
            self.trackFill:SetColor({ 0.24, 0.26, 0.31, 1 })
            self.knob:SetPoint("LEFT", self.track, "LEFT", 2, 0)
        end
    end
    b:SetScript("OnClick", function(self) ns.Click(); onToggle(not self.on) end)
    b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function(self) self.label:SetTextColor(unpack(C.text)) end)
    return b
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

-- The room a list keeps on its right for the scroll thumb. The WoW style draws the thumb in the
-- page's right margin instead, so rows and cards run the page's full width there.
function ns.Gutter(n)
    if ns.IsWow() then return 0 end
    return n or 8
end

-- A scroll thumb, lit while the mouse is on its bar or drags it: the bronze one a little brighter (WoW style), the
-- flat one less see-through
local function Lit(thumb, on)
    if thumb.mcFile then
        local v = on and 1 or 0.82
        thumb:SetVertexColor(v, v, v)
    else
        local c = thumb.mcColor or { 1, 1, 1, 0.18 }
        thumb:SetColorTexture(c[1], c[2], c[3], on and math.min(1, c[4] + 0.3) or c[4])
    end
end
-- the lists' thumb: a small bronze bar (WoW style) or a thin light line
function ns.NewScrollThumb(parent)
    local t = parent:CreateTexture(nil, "OVERLAY")
    if ns.IsWow() then
        t:SetTexture(ns.UI.File("thumb"))
        t:SetWidth(6)
        t.mcFile = true
    else
        t.mcColor = { 1, 1, 1, 0.18 }
        t:SetWidth(3)
    end
    Lit(t, false)
    return t
end

-- A thumb you can take: hold the left button on it and drag it up and down (the wheel still works); a click
-- elsewhere on its bar brings it there and drags on. owner: what the bar runs along (its whole height); right: the
-- grip's right edge from the owner's (the thumb sits inside it); set(fraction): scroll there, 0 the top, 1 the end.
-- The grip shows only while there's something to scroll (whoever moves the thumb shows it).
function ns.ThumbGrip(owner, thumb, right, width, set, parent)
    local grip = CreateFrame("Frame", nil, parent or owner)
    grip:SetPoint("TOPRIGHT", owner, "TOPRIGHT", right, 0)
    grip:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", right, 0)
    grip:SetWidth(width)
    grip:SetFrameLevel(owner:GetFrameLevel() + 10)
    grip:EnableMouse(true)
    grip:Hide()
    local grab -- while dragging: how far below the thumb's top it was taken
    local function CursorY()
        local _, y = GetCursorPosition()
        return (y or 0) / (grip:GetEffectiveScale() or 1)
    end
    local function Move()
        local top, trackH, thumbH = grip:GetTop(), grip:GetHeight() or 0, thumb:GetHeight() or 0
        local free = trackH - thumbH
        if not (top and grab) or free <= 0 then return end
        set(math.max(0, math.min(1, (top - CursorY() - grab) / free)))
    end
    local function Stop(self)
        if not grab then return end
        grab = nil
        self:SetScript("OnUpdate", nil)
        Lit(thumb, self:IsMouseOver())
    end
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not thumb:IsShown() then return end
        local y, top, h = CursorY(), thumb:GetTop(), thumb:GetHeight() or 0
        -- on the thumb: it keeps the spot you took it by; elsewhere: its middle comes to the mouse
        grab = (top and y <= top and y >= top - h) and (top - y) or h / 2
        Lit(thumb, true)
        Move()
        self:SetScript("OnUpdate", Move)
    end)
    grip:SetScript("OnMouseUp", Stop)
    grip:SetScript("OnHide", Stop)
    grip:SetScript("OnEnter", function() Lit(thumb, true) end)
    grip:SetScript("OnLeave", function() if not grab then Lit(thumb, false) end end)
    thumb.mcGrip = grip
    return grip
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

function ns.Ago(t)
    if not t then return "never" end
    local s = time() - t
    if s < 60 then return "just now" end
    return ns.Duration(s) .. " ago"
end

---------------------------------------------------------------------------
-- A line that doesn't fit gets a slightly smaller font (down to `min`) before it's cut off;
-- hovering it still shows everything. `lines`: how many lines the text may use (default 1).
---------------------------------------------------------------------------
function ns.Fit(fs, size, min, lines)
    local path, _, flags = fs:GetFont()
    if not path then return end
    lines = lines or 1
    for s = size, min, -1 do
        fs:SetFont(path, s, flags)
        local wide = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
        -- wrapped lines never fill the width completely, so leave some room
        if wide <= fs:GetWidth() * (lines == 1 and 1 or lines * 0.9) then return end
    end
end
