-- Red "SEAL" under your character while no seal is on you, in combat too (paladin).
-- In combat the game hides your buffs from addons, so nothing here reads them:
-- one of Blizzard's aura containers watches for the seals. While a seal is on,
-- the game itself makes the container STRIDE wide, and the text hangs on its
-- right edge: pushed off the screen. No seal: 1 wide, the text is in its place.
-- (Same way as DotCoverage in NaowhUI_EUI; Blizzard_CustomAuraContainer.lua, branch forever.)
local root = select(2, ...)
local sa = { paladin = select(2, UnitClass("player")) == "PALADIN" }
root.SealAlert = sa
if not sa.paladin then return end

local STRIDE = 4096 -- wider than any screen
-- every rank, checked against Wowhead Forever on 26.12.2026; a seal missing here shows as "no seal"
local SEALS = {
    20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293, -- Righteousness
    20375, 20915, 20918, 20919, 20920,                             -- Command
    1311649, 1311656, 20163, 20419, 20421, 20422, 20423,           -- Fury
    21082, 20162, 20305, 20306, 20307, 20308,                      -- the Crusader
    20164,                                                         -- Justice
    20165, 20347, 20348, 20349,                                    -- Light
    20166, 20356, 20357,                                           -- Wisdom
    407798,                                                        -- Martyrdom
}
sa.DEFAULTS = { size = 30, y = -130, combatOnly = false }

local function db() return root.DB("MirogaUtilitiesDB", "sealAlert", sa.DEFAULTS) end
sa.db = db

local holder, label, inCombat, pending

local function Build()
    holder = CreateFrame("Frame", nil, UIParent)
    holder:Hide() -- until everything is anchored
    holder:SetFrameStrata("HIGH")
    -- whatever hangs on an aura container has to be born inside this template
    local strip = CreateFrame("Frame", nil, holder, "DisableUntrustedLayoutScriptsTemplate")
    strip:SetAllPoints()
    local sensor = CreateFrame("AuraContainer", nil, strip, "CustomAuraContainerTemplate")
    sensor:SetSize(1, 1)
    sensor:SetEditModePreviewEnabled(false)
    local include = {}
    for _, id in ipairs(SEALS) do include[id] = true end
    sensor:AddAuraGroup("seal", "HELPFUL", {
        maxFrameCount = 1,
        candidateFilters = { includeSpellIDs = include },
        layout = { elementWidth = STRIDE, elementHeight = 1, elementSpacing = 0, lineSpacing = 0 },
        initializeFrame = function(button)
            button:SetMouseClickEnabled(false)
            button:SetMouseMotionEnabled(false)
        end,
    })
    sensor:SetPoint("TOPLEFT", strip, "TOPLEFT") -- only after the group
    sensor:SetUnit("player")
    sensor:SetEnabled(true)
    label = strip:CreateFontString(nil, "OVERLAY")
    sa.sensor, sa.label, sa.holder = sensor, label, holder
end

-- size and place: the game locks both in combat
function sa.Apply()
    if InCombatLockdown() then pending = true; return end
    pending = nil
    local d = db()
    local w, h = d.size * 5, d.size * 1.5
    holder:SetSize(w, h)
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", 0, d.y)
    local font = type(EllesmereUI) == "table" and EllesmereUI.GetFontPath and EllesmereUI.GetFontPath("cdm")
    label:SetFont(font or root.UI and root.UI.FONT or STANDARD_TEXT_FONT, d.size, "THICKOUTLINE")
    label:SetTextColor(1, 0.1, 0.1)
    label:SetText("SEAL")
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", sa.sensor, "TOPRIGHT", -1, 0)
    label:SetPoint("BOTTOMRIGHT", sa.sensor, "TOPRIGHT", w - 1, -h)
    holder:Show()
end

-- when a missing seal matters; by alpha, which stays free in combat
function sa.Paint()
    local want = not UnitIsDeadOrGhost("player")
        and (inCombat or not (db().combatOnly or IsResting() or IsMounted() or UnitOnTaxi("player")))
    holder:SetAlpha(want and 1 or 0)
end

function sa.Set(key, v) db()[key] = v; sa.Apply(); sa.Paint() end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("SealAlert", self) then return end
        Build()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD",
            "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_UPDATE_RESTING", "PLAYER_MOUNT_DISPLAY_CHANGED",
            "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do self:RegisterEvent(e) end
        sa.Apply()
    elseif event == "PLAYER_REGEN_DISABLED" then inCombat = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        if pending then sa.Apply() end
    elseif event == "PLAYER_ENTERING_WORLD" then inCombat = UnitAffectingCombat("player") end
    sa.Paint()
end)
