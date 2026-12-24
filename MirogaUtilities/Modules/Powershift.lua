-- Powershift without the Forever action bar bug. Recasting a form within one
-- press leaves the client reporting no form, so Action Bar 1 falls back to
-- the caster page. The key press cancels the form and the key release casts
-- it: Blizzard's secure press-and-hold path, usable in combat.
local root = select(2, ...)
-- the hub page and the home switch look for this table
local ps = { druid = select(2, UnitClass("player")) == "DRUID" }
if root then root.Powershift = ps end
local _, class = UnitClass("player")
if class ~= "DRUID" then return end

local BEAR_FORM, DIRE_BEAR_FORM, CAT_FORM = 5487, 9634, 768
local TRAVEL_FORM, AQUATIC_FORM = 783, 1066

_G["BINDING_NAME_CLICK MirogaShiftCat:LeftButton"] = "Powershift: Cat Form"
_G["BINDING_NAME_CLICK MirogaShiftBear:LeftButton"] = "Powershift: Bear Form"
_G["BINDING_NAME_CLICK MirogaShiftTravel:LeftButton"] = "Powershift: Travel / Aquatic Form"

local function CreateShiftButton(name, spellID, template)
    local button = CreateFrame("Button", name, UIParent, template or "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("pressAndHoldAction", true)
    button:SetAttribute("type", "macro")
    button:SetAttribute("macrotext", "/cancelform")
    button:SetAttribute("typerelease", "spell")
    button:SetAttribute("spell", spellID)
    return button
end

local catButton = CreateShiftButton("MirogaShiftCat", CAT_FORM)
local bearButton = CreateShiftButton("MirogaShiftBear", BEAR_FORM)

-- Travel key with detection: Aquatic Form while swimming, Travel Form
-- outdoors. Pressing it in the form it would pick only cancels the form.
-- Indoors it does nothing, so a stray press keeps Bear or Cat Form.
-- A state driver swaps the action, so this also works in combat.
local travelButton = CreateShiftButton("MirogaShiftTravel", TRAVEL_FORM,
    "SecureActionButtonTemplate, SecureHandlerStateTemplate")
travelButton:SetAttribute("_onstate-water", format([[
    if newstate == "swim" or newstate == "land" then
        self:SetAttribute("macrotext", self:GetAttribute("nocancel") and "" or "/cancelform")
        self:SetAttribute("typerelease", "spell")
        self:SetAttribute("spell", newstate == "swim" and %d or %d)
    elseif newstate == "off" then
        self:SetAttribute("macrotext", "/cancelform")
        self:SetAttribute("typerelease", "macro")
    else
        self:SetAttribute("macrotext", "")
        self:SetAttribute("typerelease", "macro")
    end
]], AQUATIC_FORM, TRAVEL_FORM))

-- Form indices depend on which forms are known, so the driver is rebuilt
-- from the stance bar whenever it changes.
local function FormIndex(spellID)
    for i = 1, GetNumShapeshiftForms() do
        local _, _, _, id = GetShapeshiftFormInfo(i)
        if id == spellID then return i end
    end
end

local function TravelDriver()
    local aquatic, travel = FormIndex(AQUATIC_FORM), FormIndex(TRAVEL_FORM)
    local parts = {}
    if aquatic then
        parts[#parts + 1] = format("[swimming,form:%d] off; [swimming] swim", aquatic)
    else
        parts[#parts + 1] = "[swimming] none"
    end
    if travel then
        parts[#parts + 1] = format("[form:%d] off; [indoors] none; land", travel)
    else
        parts[#parts + 1] = "none"
    end
    return table.concat(parts, "; ")
end

-- "Cancel form first" switch (MirogaUtilitiesDB.powershift.noCancel): off =
-- key down does nothing, so a press while stunned keeps the form, but the
-- action bar bug can come back. Travel "again = cancel" stays either way.
local function NoCancel()
    local db = MirogaUtilitiesDB and MirogaUtilitiesDB.powershift
    return db and db.noCancel or false
end
local lastNoCancel

local lastDriver
local function UpdateTravelDriver()
    local driver = TravelDriver()
    local noCancel = NoCancel()
    if noCancel ~= lastNoCancel then
        lastNoCancel = noCancel
        local text = noCancel and "" or "/cancelform"
        catButton:SetAttribute("macrotext", text)
        bearButton:SetAttribute("macrotext", text)
        travelButton:SetAttribute("nocancel", noCancel or nil)
        lastDriver = nil -- re-run the state snippet with the new setting
    end
    if driver ~= lastDriver then
        lastDriver = driver
        RegisterStateDriver(travelButton, "water", driver)
    end
end

-- Dire Bear Form replaces Bear Form on the stance bar once learned.
local watcher = CreateFrame("Frame")
local function UpdateBearSpell()
    if InCombatLockdown() then
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    watcher:UnregisterEvent("PLAYER_REGEN_ENABLED")
    -- Dire Bear Form (level 40) always wins over Bear Form
    local spell = BEAR_FORM
    for i = 1, GetNumShapeshiftForms() do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        if spellID == DIRE_BEAR_FORM then spell = DIRE_BEAR_FORM end
    end
    if spell ~= DIRE_BEAR_FORM and C_SpellBook and C_SpellBook.IsSpellKnown
        and C_SpellBook.IsSpellKnown(DIRE_BEAR_FORM) then
        spell = DIRE_BEAR_FORM
    end
    bearButton:SetAttribute("spell", spell)
    UpdateTravelDriver()
end
function ps.SetCancel(on)
    root.DB("MirogaUtilitiesDB", "powershift").noCancel = (not on) or nil
    UpdateBearSpell() -- waits for combat end if needed
end
function ps.CancelOn() return not NoCancel() end

watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
watcher:RegisterEvent("SPELLS_CHANGED")
watcher:SetScript("OnEvent", function(self)
    if root and root.Off and root.Off("Powershift", self) then
        -- off means off: a key still bound to the buttons does nothing
        if not InCombatLockdown() then
            for _, b in ipairs({ catButton, bearButton, travelButton }) do
                b:SetAttribute("type", nil)
                b:SetAttribute("typerelease", nil)
            end
        else
            self:RegisterEvent("PLAYER_REGEN_ENABLED") -- logged in during a fight: after it
        end
        return
    end
    UpdateBearSpell()
end)
