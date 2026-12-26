-- Red "SEAL" under your character while no seal is on you, and "FURY" while Righteous
-- Fury is missing (Protection only). Only in combat, paladins only.
-- In combat the game hides your buffs from addons, so nothing here reads them:
-- one of Blizzard's aura containers per line watches for the buff. While it is on,
-- the game itself makes the container STRIDE wide, and the text hangs on its
-- right edge: pushed off the screen. No buff: 1 wide, the text is in its place.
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
sa.DEFAULTS = { size = 30, y = -130 }

local function db() return root.DB("MirogaUtilitiesDB", "sealAlert", sa.DEFAULTS) end
sa.db = db

local inCombat, prot, pending
-- one line each, both can be up at once; FURY above SEAL: the seal's own timer icon sits below
local LINES = {
    { text = "SEAL", ids = SEALS },
    { text = "FURY", ids = { 25780, 407627 }, prot = true }, -- Righteous Fury
}
sa.LINES = LINES

local function Build(line)
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:Hide() -- until everything is anchored
    holder:SetFrameStrata("HIGH")
    -- whatever hangs on an aura container has to be born inside this template
    local strip = CreateFrame("Frame", nil, holder, "DisableUntrustedLayoutScriptsTemplate")
    strip:SetAllPoints()
    local sensor = CreateFrame("AuraContainer", nil, strip, "CustomAuraContainerTemplate")
    sensor:SetSize(1, 1)
    sensor:SetEditModePreviewEnabled(false)
    local include = {}
    for _, id in ipairs(line.ids) do include[id] = true end
    sensor:AddAuraGroup("buff", "HELPFUL", {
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
    line.holder, line.sensor, line.label = holder, sensor, strip:CreateFontString(nil, "OVERLAY")
end

-- size and place: the game locks both in combat
function sa.Apply()
    if InCombatLockdown() then pending = true; return end
    pending = nil
    local d = db()
    local w, h = d.size * 5, d.size * 1.5
    local font = type(EllesmereUI) == "table" and EllesmereUI.GetFontPath and EllesmereUI.GetFontPath("cdm")
    for i, line in ipairs(LINES) do
        local holder, label = line.holder, line.label
        holder:SetSize(w, h)
        holder:ClearAllPoints()
        holder:SetPoint("CENTER", UIParent, "CENTER", 0, d.y + (i - 1) * d.size * 1.1)
        label:SetFont(font or root.UI and root.UI.FONT or STANDARD_TEXT_FONT, d.size, "THICKOUTLINE")
        label:SetTextColor(1, 0.1, 0.1)
        label:SetText(line.text)
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", line.sensor, "TOPRIGHT", -1, 0)
        label:SetPoint("BOTTOMRIGHT", line.sensor, "TOPRIGHT", w - 1, -h)
        holder:Show()
    end
end

-- Protection: no other talent tree has more points. nil: talents can't be read (yet).
-- shortcut: the tree is found by its English name; other client languages need theirs added
local function ReadProt()
    local config = C_ClassTalents.GetActiveConfigID()
    local info = config and C_Traits.GetConfigInfo(config)
    local treeID = info and info.treeIDs and info.treeIDs[1]
    if not treeID then return nil end
    local ids, protID = {}, nil
    for i, g in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(treeID)) do
        ids[i] = g.groupID
        if g.displayName:find("^Prot") then protID = g.groupID end
    end
    local mine, best = 0, 0
    for _, g in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids)) do
        local spent = g.currencyInfos and g.currencyInfos[1] and g.currencyInfos[1].spent or 0
        if g.traitNodeGroupID == protID then mine = spent end
        best = math.max(best, spent)
    end
    return mine > 0 and mine == best
end

-- talents can't change in a fight: read as it starts is enough
local function CheckProt()
    local now = ReadProt()
    if now ~= nil then prot = now end
end

-- by alpha, which stays free in combat
function sa.Paint()
    local want = inCombat and not UnitIsDeadOrGhost("player")
    for _, line in ipairs(LINES) do
        line.holder:SetAlpha(want and (prot or not line.prot) and 1 or 0)
    end
end

function sa.Set(key, v) db()[key] = v; sa.Apply(); sa.Paint() end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if root.Off("SealAlert", self) then return end
        for _, line in ipairs(LINES) do Build(line) end
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD",
            "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do self:RegisterEvent(e) end
        sa.Apply()
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        CheckProt()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        if pending then sa.Apply() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        inCombat = UnitAffectingCombat("player")
        CheckProt()
    end
    sa.Paint()
end)
