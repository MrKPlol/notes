-- Minimap button: left click opens /mu, drag moves it around the minimap edge.
-- Round or square minimap (EllesmereUI says SQUARE through GetMinimapShape).
-- Saved per character: MirogaUtilitiesDB.minimap = { hide, angle }.
local _, root = ...

local mb = { DEFAULTS = { hide = false, angle = 215 } }
root.MinimapButton = mb

local ICON = "Interface\\AddOns\\MirogaUtilities\\Media\\MinimapIcon"
local SIZE, RING = 31, 10 -- button size, how far it sits outside the minimap edge
local btn

local function db() return root.DB("MirogaUtilitiesDB", "minimap", mb.DEFAULTS) end

-- position on the edge for an angle in degrees
local function Place()
    local a = math.rad(db().angle)
    local x, y = math.cos(a), math.sin(a)
    local w, h = Minimap:GetWidth() / 2 + RING, Minimap:GetHeight() / 2 + RING
    if (GetMinimapShape and GetMinimapShape() or "ROUND") == "SQUARE" then
        -- on the square's border: scale so the larger component touches it
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x * w, y * h)
end

local function Dragging()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local s = Minimap:GetEffectiveScale()
    db().angle = math.deg(math.atan2(cy / s - my, cx / s - mx)) % 360
    Place()
end

local function Build()
    btn = CreateFrame("Button", "MirogaUtilitiesMinimapButton", Minimap)
    btn:SetSize(SIZE, SIZE)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    btn:RegisterForClicks("LeftButtonUp")
    btn:RegisterForDrag("LeftButton")
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetAllPoints()
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(ICON)
    hl:SetAllPoints()
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)
    btn:SetScript("OnClick", function() if root.ToggleHub then root.ToggleHub() end end)
    btn:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Dragging) end)
    btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Miroga Utilities")
        GameTooltip:AddLine("Click: open / close", 1, 1, 1)
        GameTooltip:AddLine("Drag: move around the minimap", 1, 1, 1)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", GameTooltip_Hide)
end

function mb.Shown() return not db().hide end

function mb.SetShown(on)
    db().hide = not on
    if on and not btn then Build() end
    if btn then btn:SetShown(on); if on then Place() end end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    mb.SetShown(mb.Shown())
end)
