-- One button, two weapon sets: two-hander <-> one-hander and shield (paladin).
-- It shows what a click puts on. Addon code may not change gear in combat, a
-- real click on a secure button may; the macro checks the shield at the click,
-- so it flips back and forth in combat without any attribute change.
-- One click = one try: the game gives addons no way to repeat it in combat.
local root = select(2, ...)
local ws = { paladin = select(2, UnitClass("player")) == "PALADIN" }
root.WeaponSwap = ws
if not ws.paladin then return end

local MAIN, OFF = 16, 17
local WEAPON, ARMOR, SHIELD, FISHING_POLE = 2, 4, 6, 20 -- item class and subclass ids
local GCD_SPELL = 29515 -- Forever reports nothing on retail's 61304
ws.DEFAULTS = { size = 42 }
-- the look of Naowh's icons around the player frame: cut at top and bottom, zoomed in a little, thin black edge
local ZOOM, HEIGHT = 0.04, 0.84

local function db() return root.DB("MirogaUtilitiesDB", "weaponSwap", ws.DEFAULTS) end
ws.db = db

local button = CreateFrame("Button", "MirogaWeaponSwap", UIParent, "SecureActionButtonTemplate, BackdropTemplate")
button:SetClampedToScreen(true)
button:SetMovable(true)
-- both: a mouse click acts on release, a bound key as the game's key setting says
button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
button:SetAttribute("type", "macro")
button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
button:SetBackdropColor(0, 0, 0, 0.8)
button:SetBackdropBorderColor(0, 0, 0, 1)
if root.UI and root.UI.Crisp then root.UI.Crisp(button) end
button:Hide()

local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetPoint("TOPLEFT", 1, -1)
icon:SetPoint("BOTTOMRIGHT", -1, 1)
local half = (1 - 2 * ZOOM) * HEIGHT / 2
icon:SetTexCoord(ZOOM, 1 - ZOOM, 0.5 - half, 0.5 + half)
local hl = button:CreateTexture(nil, "HIGHLIGHT")
hl:SetAllPoints(icon)
hl:SetColorTexture(1, 1, 1, 0.2)

local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
cooldown:SetAllPoints(icon)
cooldown:SetDrawEdge(false)
cooldown:SetDrawBling(false)
cooldown:SetHideCountdownNumbers(true)
cooldown:SetSwipeColor(0, 0, 0, 0.7)

-- above the cooldown's shade, so the text stays readable
local top = CreateFrame("Frame", nil, button)
top:SetAllPoints()
top:SetFrameLevel(cooldown:GetFrameLevel() + 1)
local label = top:CreateFontString(nil, "OVERLAY")
label:SetPoint("BOTTOMRIGHT", 0, 2)

-- ---------------------------------------------------------------------------
-- what you wear, what you wore

local function Worn(slot)
    local id = GetInventoryItemID("player", slot)
    if not id then return end
    local _, _, _, loc, _, class, sub = C_Item.GetItemInfoInstant(id)
    return id, loc, class, sub
end

local function HasShield()
    local _, _, class, sub = Worn(OFF)
    return class == ARMOR and sub == SHIELD
end

local function Remember()
    local d = db()
    local id, loc, class, sub = Worn(MAIN)
    if class == WEAPON and sub ~= FISHING_POLE then
        d[loc == "INVTYPE_2HWEAPON" and "twoHand" or "oneHand"] = id
    end
    if HasShield() then d.shield = GetInventoryItemID("player", OFF) end
end

-- shield on: the two-hander (the game takes the shield off). Else one-hander
-- and shield; a click with only the one-hander on brings the shield.
-- The worn gear changes only after the server's answer, so both lines see the
-- same state.
function ws.Macro(d, shields)
    local two, one = d.twoHand and "16 item:" .. d.twoHand, d.oneHand and "16 item:" .. d.oneHand
    local lines = {}
    if two then lines[#lines + 1] = ("/equipslot [equipped:%s] %s"):format(shields, two) end
    if one then lines[#lines + 1] = ("/equipslot [noequipped:%s] %s"):format(shields, one) end
    if d.shield then lines[#lines + 1] = ("/equipslot [noequipped:%s] 17 item:%d"):format(shields, d.shield) end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------
-- look (allowed in combat) and button setup (not in combat)

local function Paint()
    local two = HasShield()
    local id = db()[two and "twoHand" or "oneHand"]
    icon:SetTexture(id and C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
    label:SetText(two and "2H" or "1H")
    if two then label:SetTextColor(1, 0.5, 0.1) else label:SetTextColor(0.3, 0.8, 1) end
end

local function PaintCooldown()
    local duration = C_Spell.GetSpellCooldownDuration(GCD_SPELL)
    if duration then cooldown:SetCooldownFromDurationObject(duration) else cooldown:Clear() end
end

local events = CreateFrame("Frame")
function ws.Apply()
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
    local d = db()
    local scale = button:GetEffectiveScale()
    button:SetSize(PixelUtil.GetNearestPixelSize(d.size, scale), PixelUtil.GetNearestPixelSize(d.size * HEIGHT, scale))
    local font = type(EllesmereUI) == "table" and EllesmereUI.GetFontPath and EllesmereUI.GetFontPath("cdm")
    label:SetFont(font or root.UI and root.UI.FONT or STANDARD_TEXT_FONT, math.floor(d.size * 0.36), "OUTLINE")
    button:ClearAllPoints()
    if d.pos then button:SetPoint(d.pos[1], UIParent, d.pos[2], d.pos[3], d.pos[4])
    elseif _G.EllesmereUIUnitFrames_Player then button:SetPoint("BOTTOMLEFT", _G.EllesmereUIUnitFrames_Player, "TOPLEFT", 0, 1) -- goes along with the frame
    else button:SetPoint("CENTER", UIParent, "CENTER", 0, -220) end
    button:SetAttribute("macrotext", ws.Macro(d, C_Item.GetItemSubClassInfo(ARMOR, SHIELD)))
    button:Show()
    Paint()
end

function ws.SetSize(v) db().size = v; ws.Apply() end
function ws.ResetPosition() db().pos = nil; ws.Apply() end

button:SetScript("OnEnter", function(self)
    local d = db()
    local two = HasShield()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(two and "Two-hander" or "One-hander and shield")
    for _, key in ipairs(two and { "twoHand" } or { "oneHand", "shield" }) do
        GameTooltip:AddLine(d[key] and (C_Item.GetItemNameByID(d[key]) or "...")
            or "Not known yet: wear it once.", 1, 1, 1)
    end
    GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

-- ---------------------------------------------------------------------------
-- Edit Mode: a cover over the button takes the mouse and drags it

local mover = CreateFrame("Frame", nil, top)
mover:SetAllPoints()
mover:EnableMouse(true)
mover:RegisterForDrag("LeftButton")
local tint = mover:CreateTexture(nil, "OVERLAY")
tint:SetAllPoints()
tint:SetColorTexture(root.ACCENT[1], root.ACCENT[2], root.ACCENT[3], 0.45)
mover:Hide()

local moving
local function StopMove()
    if not moving then return end
    moving = nil
    button:StopMovingOrSizing()
    local point, _, rel, x, y = button:GetPoint()
    db().pos = { point, rel, x, y }
end
mover:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    moving = true
    button:StartMoving()
end)
mover:SetScript("OnDragStop", StopMove)
mover:SetScript("OnHide", StopMove)

-- ---------------------------------------------------------------------------

events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("WeaponSwap", self) then return end
        local d = db()
        if not d.look then d.look, d.size, d.pos = 2, ws.DEFAULTS.size, nil end -- once: the new look at its new place
        ws.Apply()
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        EventRegistry:RegisterCallback("EditMode.Enter", function() if not InCombatLockdown() then mover:Show() end end, ws)
        EventRegistry:RegisterCallback("EditMode.Exit", function() mover:Hide() end, ws)
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        PaintCooldown()
    elseif event == "PLAYER_REGEN_DISABLED" then
        mover:Hide() -- a click has to swap again
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        ws.Apply()
    elseif event == "PLAYER_ENTERING_WORLD" or arg == MAIN or arg == OFF then
        Remember()
        Paint()
        ws.Apply() -- a new weapon goes into the macro, after combat if need be
    end
end)
