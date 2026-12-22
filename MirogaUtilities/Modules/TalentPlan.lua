-- Talent plan: a dropdown in the game's Talents window (N) with ready specs for
-- this class (leveling, raid, dungeon, farm, PvP; talent order from the
-- Wowhead Forever guides, see TalentPlanData.lua). Every free point is staged
-- on the plan's next talent; nothing is learned until you click Apply Changes.
-- Legacy "Talented" ranks need nothing extra: the game hands out the points
-- earlier (rank 3 = first point at level 7) and the plan simply follows the
-- free points it sees.
-- Light: one frame; events only while the Talents window is open, plus the
-- talent currency event for the chat hint.
local _, root = ...

local tp = {
    DEFAULTS = { pick = nil, stage = true, glow = true, chat = true },
}
root.TalentPlan = tp

local f = CreateFrame("Frame")
local ui -- dropdown, hint text, glow; made when the Talents window first opens

local function db() return root.DB("MirogaUtilitiesDB", "talentPlan", tp.DEFAULTS) end

function tp.Specs()
    local _, _, classID = UnitClass("player")
    return root.TalentPlanData and root.TalentPlanData[classID] or {}
end

function tp.Current()
    local name = db().pick
    if not name then return nil end
    for _, spec in ipairs(tp.Specs()) do
        if spec.name == name then return spec end
    end
    return nil
end

function tp.Set(key, value)
    db()[key] = value
    tp.Refresh()
end

local function Config() return C_ClassTalents.GetActiveConfigID() end

-- the plan's next point: walks the order, skips ranks you already have (staged ones too).
-- Points you put elsewhere are simply not counted; the plan goes on where it stands.
function tp.Next(spec, config)
    if not spec or not config then return nil end
    local need = {}
    for _, node in ipairs(spec.seq) do
        need[node] = (need[node] or 0) + 1
        local info = C_Traits.GetNodeInfo(config, node)
        if info and (info.currentRank or 0) < need[node] then return node, need[node], info end
    end
    return nil
end

function tp.TalentName(config, node)
    local info = C_Traits.GetNodeInfo(config, node)
    local entry = info and info.entryIDs and info.entryIDs[1]
    local e = entry and C_Traits.GetEntryInfo(config, entry)
    local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
    return def and def.spellID and C_Spell.GetSpellName(def.spellID) or ("talent " .. node), info and info.maxRanks or 1
end

local function TalentsFrame() return PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame end

-- stages free points on the plan, one by one, until a point is missing or the plan is done
function tp.Fill()
    local spec, config = tp.Current(), Config()
    if not spec or not config or not db().stage or InCombatLockdown() then return 0 end
    local n = 0
    for _ = 1, 80 do
        local node, _, info = tp.Next(spec, config)
        if not node or not info.canPurchaseRank or not C_Traits.PurchaseRank(config, node) then break end
        n = n + 1
    end
    -- the game's window learns of points staged from outside only for its node buttons; its Apply button needs telling
    local frame = TalentsFrame()
    if n > 0 and frame and frame.UpdateConfigButtonsState then frame:UpdateConfigButtonsState() end
    return n
end

-- free talent points: the first currency of the active config's tree
local function Unspent(config)
    local info = config and C_Traits.GetConfigInfo(config)
    local treeID = info and info.treeIDs and info.treeIDs[1]
    local cur = treeID and C_Traits.GetTreeCurrencyInfo(config, treeID, false)
    return cur and cur[1] and cur[1].quantity or 0
end

-- ---------------------------------------------------------------------------
-- window part

local function ButtonOf(frame, node)
    if frame.GetTalentButtonByNodeID then return frame:GetTalentButtonByNodeID(node) end
    return frame.nodeIDToButton and frame.nodeIDToButton[node]
end

local function MakeGlow()
    local g = CreateFrame("Frame")
    g:SetFrameStrata("HIGH")
    local t = g:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    t:SetBlendMode("ADD")
    t:SetVertexColor(1, 0.85, 0.1)
    t:SetAllPoints()
    local a = g:CreateAnimationGroup()
    a:SetLooping("BOUNCE")
    local al = a:CreateAnimation("Alpha")
    al:SetFromAlpha(1); al:SetToAlpha(0.25); al:SetDuration(0.6)
    a:Play()
    g:Hide()
    return g
end

local function Build(frame)
    ui = {}
    local dd = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    dd:SetWidth(230)
    dd:SetFrameLevel((frame.LoadSystem and frame.LoadSystem:GetFrameLevel() or frame:GetFrameLevel()) + 5)
    if frame.LoadSystem then
        dd:SetPoint("BOTTOMLEFT", frame.LoadSystem, "TOPLEFT", 0, 6)
    else
        dd:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 48, 44)
    end
    dd:SetDefaultText("Talent plan: none")
    dd:SetupMenu(function(_, menu)
        menu:CreateRadio("None", function() return db().pick == nil end, function() tp.Set("pick", nil) end)
        for _, spec in ipairs(tp.Specs()) do
            menu:CreateRadio(spec.name, function() return db().pick == spec.name end,
                function() tp.Set("pick", spec.name) end)
        end
        menu:CreateDivider()
        menu:CreateCheckbox("Stage points for me", function() return db().stage end,
            function() tp.Set("stage", not db().stage) end)
    end)
    ui.dd = dd
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("LEFT", dd, "RIGHT", 10, 0)
    hint:SetJustifyH("LEFT")
    ui.hint = hint
    ui.glow = MakeGlow()
end

function tp.Refresh()
    local frame = TalentsFrame()
    if not ui or not frame or not frame:IsVisible() then return end
    ui.dd:GenerateMenu()
    local spec, config = tp.Current(), Config()
    ui.glow:Hide()
    if not spec then ui.hint:SetText(""); return end
    tp.Fill()
    local node, rank = tp.Next(spec, config)
    if not node then
        ui.hint:SetText("|cff40ff40Plan done.|r")
        return
    end
    local name, max = tp.TalentName(config, node)
    local staged = C_Traits.ConfigHasStagedChanges(config)
    local text = ("Next: |cffffd100%s|r %d/%d"):format(name, rank, max)
    if staged then text = text .. "   |cff40ff40Click Apply Changes.|r" end
    ui.hint:SetText(text)
    local b = db().glow and ButtonOf(frame, node)
    if b and b:IsVisible() then
        ui.glow:SetParent(b)
        ui.glow:ClearAllPoints()
        ui.glow:SetPoint("TOPLEFT", b, "TOPLEFT", -6, 6)
        ui.glow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -6)
        ui.glow:SetFrameStrata("HIGH")
        ui.glow:Show()
    end
end

-- events land in bursts (one per staged point): one refresh on the next frame
local queued
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0, function() queued = false; tp.Refresh() end)
end

local WINDOW_EVENTS = { "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
    "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED" }

local function Hook(frame)
    if tp.hooked or not frame then return end
    tp.hooked = true
    frame:HookScript("OnShow", function()
        if not ui then Build(frame) end
        for _, e in ipairs(WINDOW_EVENTS) do f:RegisterEvent(e) end
        Queue()
    end)
    frame:HookScript("OnHide", function()
        for _, e in ipairs(WINDOW_EVENTS) do
            if e ~= "TRAIT_TREE_CURRENCY_INFO_UPDATED" then f:UnregisterEvent(e) end
        end
        if ui then ui.glow:Hide() end
    end)
    if frame:IsVisible() then frame:GetScript("OnShow")(frame) end
end

-- chat hint when a new point arrives with the window closed
local lastFree
local function ChatHint()
    local spec, config = tp.Current(), Config()
    if not spec or not config or not db().chat then return end
    local free = Unspent(config)
    if lastFree and free > lastFree then
        local node, rank = tp.Next(spec, config)
        if node then
            local name, max = tp.TalentName(config, node)
            print(("|cff00c8c8Miroga|r talent plan (%s): next point |cffffd100%s|r %d/%d. Press N, then Apply Changes.")
                :format(spec.name, name, rank, max))
        end
    end
    lastFree = free
end

f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self, event, arg)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        if root.Off("TalentPlan", self) then return end
        tp.on = true
        self:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED")
        lastFree = Config() and Unspent(Config()) or nil
        if C_AddOns.IsAddOnLoaded("Blizzard_PlayerSpells") then Hook(TalentsFrame())
        else self:RegisterEvent("ADDON_LOADED") end
        return
    end
    if event == "ADDON_LOADED" then
        if arg == "Blizzard_PlayerSpells" then self:UnregisterEvent(event); Hook(TalentsFrame()) end
        return
    end
    if event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" then
        local frame = TalentsFrame()
        if not (frame and frame:IsVisible()) then return ChatHint() end
        lastFree = nil -- staging in the window lowers the count; start fresh after it closes
    end
    Queue()
end)
