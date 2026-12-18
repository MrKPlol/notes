-- UI.lua: the one look for every window - flat dark surfaces, white-alpha lines and
-- one accent, in the style of EllesmereUI and Naowh Forever. Loads right after Core.lua,
-- so every module (not only the hub, which loads last) builds with the same kit: root.UI.
local _, root = ...
local ACCENT = root.ACCENT

local T = {
    bg     = { 0.098, 0.106, 0.114 },  -- #191b1d
    panel  = { 0.118, 0.125, 0.133 },  -- #1e2022
    line   = { 1, 1, 1, 0.07 },
    fg     = { 0.94, 0.945, 0.953 },
    muted  = { 0.60, 0.62, 0.65 },
    track  = { 0.267, 0.267, 0.267 },
}
local WHITE = "Interface\\Buttons\\WHITE8x8"

local FONT, MONO = STANDARD_TEXT_FONT, nil
do
    local probe = UIParent:CreateFontString()
    local function try(path)
        local ok, valid = pcall(probe.SetFont, probe, path, 12, "")
        return ok and valid ~= false
    end
    for _, path in ipairs({ "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf",
        "Interface\\AddOns\\NaowhForever\\Core\\Media\\Fonts\\Naowh.ttf" }) do
        if try(path) then FONT = path; break end
    end
    local mono = "Interface\\AddOns\\NaowhForever\\Core\\Media\\Fonts\\JetBrainsMonoNL-Regular.ttf"
    if try(mono) then MONO = mono end
end

-- ---------------------------------------------------------------------------
-- primitives

-- 1 px edges vanish on one side at fractional UI scales (0.63 here): the game
-- rounds them to 0 px. Off the pixel grid they always draw (EllesmereUI does the same).
local PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }
local function Unsnap(tex)
    if tex and tex.SetSnapToPixelGrid then
        tex:SetSnapToPixelGrid(false)
        tex:SetTexelSnappingBias(0)
    end
    return tex
end
-- The backdrop's own edge pieces stay snapped and lose a side, so the edge is
-- drawn here as four plain strips (EllesmereUI's way) and the backdrop's is
-- hidden. SetBackdropBorderColor keeps working: it colors the strips.
local function Crisp(frame)
    if frame.mirogaEdges then return frame end
    for _, key in ipairs(PIECES) do Unsnap(frame[key]) end
    local r, g, b, a = 1, 1, 1, 0.25
    if frame.GetBackdropBorderColor then
        local cr, cg, cb, ca = frame:GetBackdropBorderColor()
        if cr then r, g, b, a = cr, cg, cb, ca end
    end
    local setBorder = frame.SetBackdropBorderColor
    if setBorder then setBorder(frame, 0, 0, 0, 0) end
    local edges = {}
    local function strip(p1, p2, horizontal)
        local t = Unsnap(frame:CreateTexture(nil, "BORDER", nil, 7))
        t:SetPoint(p1)
        t:SetPoint(p2)
        if horizontal then t:SetHeight(1) else t:SetWidth(1) end
        edges[#edges + 1] = t
    end
    strip("TOPLEFT", "TOPRIGHT", true)
    strip("BOTTOMLEFT", "BOTTOMRIGHT", true)
    strip("TOPLEFT", "BOTTOMLEFT", false)
    strip("TOPRIGHT", "BOTTOMRIGHT", false)
    frame.mirogaEdges = edges
    function frame:SetBackdropBorderColor(cr, cg, cb, ca)
        for _, t in ipairs(edges) do t:SetColorTexture(cr or 1, cg or 1, cb or 1, ca or 1) end
    end
    frame:SetBackdropBorderColor(r, g, b, a)
    return frame
end

local function Text(parent, size, color, mono)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(mono and MONO or FONT, size, "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.6)
    color = color or T.fg
    fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    fs:SetJustifyH("LEFT")
    return fs
end

local function Fill(parent, color, layer)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return Unsnap(tex)   -- hairlines and dividers too
end

local function FlatButton(parent, text, width, onClick, primary)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 26)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    Crisp(b)
    local label = Text(b, 12)
    label:SetPoint("LEFT", 8, 0)
    label:SetPoint("RIGHT", -8, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetText(text)
    -- the addon fonts have no "+": the game font draws it
    if text == "+" or text == "-" then label:SetFont(STANDARD_TEXT_FONT, 14, "") end
    b.label = label
    local function paint(hover)
        if primary then
            b:SetBackdropColor(ACCENT[1], ACCENT[2], ACCENT[3], hover and 0.45 or 0.30)
            b:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], hover and 0.9 or 0.6)
            label:SetTextColor(1, 1, 1, hover and 1 or 0.9)
        else
            b:SetBackdropColor(0.089, 0.080, 0.072, hover and 0.75 or 0.6)
            b:SetBackdropBorderColor(1, 1, 1, hover and 0.45 or 0.25)
            label:SetTextColor(1, 1, 1, hover and 0.85 or 0.65)
        end
    end
    paint(false)
    b:SetScript("OnEnter", function() if b:IsEnabled() then paint(true) end end)
    b:SetScript("OnLeave", function() paint(false) end)
    -- greyed while disabled
    b:SetScript("OnDisable", function() paint(false); label:SetTextColor(1, 1, 1, 0.3) end)
    b:SetScript("OnEnable", function() paint(false) end)
    if onClick then b:SetScript("OnClick", onClick) end
    function b:SetLabel(t) label:SetText(t) end
    return b
end

-- the close X of the hub, for the other windows
local function CloseX(parent, onClick)
    local close = CreateFrame("Button", nil, parent)
    close:SetSize(28, 28)
    close:SetFrameLevel(parent:GetFrameLevel() + 20)
    -- a drawn cross: the same in every font
    local bars = {}
    for i, angle in ipairs({ 45, -45 }) do
        local bar = close:CreateTexture(nil, "OVERLAY")
        bar:SetColorTexture(1, 1, 1, 0.5)
        bar:SetSize(14, 2)
        bar:SetPoint("CENTER")
        bar:SetRotation(math.rad(angle))
        bars[i] = bar
    end
    local function paint(a) for _, bar in ipairs(bars) do bar:SetAlpha(a) end end
    paint(0.5)
    close:SetScript("OnEnter", function() paint(1) end)
    close:SetScript("OnLeave", function() paint(0.5) end)
    close:SetScript("OnClick", onClick or function() parent:Hide() end)
    return close
end

-- a flat window in the hub's look: dark, thin black edge
local function Skin(f, alpha)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    Crisp(f)
    f:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], alpha or 0.97)
    f:SetBackdropBorderColor(0, 0, 0, 1)
end

root.UI = { T = T, ACCENT = ACCENT, FONT = FONT, MONO = MONO, WHITE = WHITE, Text = Text, Fill = Fill, FlatButton = FlatButton,
    CloseX = CloseX, Skin = Skin, Crisp = Crisp, Unsnap = Unsnap }
