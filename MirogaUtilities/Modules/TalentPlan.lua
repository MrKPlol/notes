-- Talent plan: a dropdown in the game's Talents window (N) with ready specs for
-- this class (leveling, raid, dungeon, farm, PvP; talent order from the
-- Wowhead Forever guides, see TalentPlanData.lua). Every free point is staged
-- on the plan's next talent, also on level up with the window closed; nothing
-- is learned until you click Apply Changes. Each talent of the plan shows its
-- target rank on its button.
-- Legacy "Talented" ranks need nothing extra: the game hands out the points
-- earlier (rank 3 = first point at level 7) and the plan simply follows the
-- free points it sees.
-- Light: one frame; events only while the Talents window is open, plus the
-- talent currency event for staging on level up.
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

-- points spent in the whole tree, staged ones included
local function Spent(config, spec)
    local info = C_Traits.GetConfigInfo(config)
    local treeID = info and info.treeIDs and info.treeIDs[1]
    local nodes = treeID and C_Traits.GetTreeNodes and C_Traits.GetTreeNodes(treeID)
    if not nodes then -- no tree list: the plan's own nodes only
        nodes = {}
        local seen = {}
        for _, n in ipairs(spec.seq) do if not seen[n] then seen[n] = true; nodes[#nodes + 1] = n end end
    end
    local sum = 0
    for _, n in ipairs(nodes) do
        local ni = C_Traits.GetNodeInfo(config, n)
        if ni then sum = sum + math.max(0, (ni.currentRank or 0) - (ni.ranksGranted or 0)) end
    end
    return sum
end

-- the plan's next point, in order. A point you put off the plan (another
-- talent, or a rank past the plan's) stands for the plan's next open step:
-- that step counts as skipped and the plan goes on behind it. A plan talent
-- you took early counts as done when its turn comes. A step the game won't
-- take yet (row not open) is passed for the next one it will; skipped steps
-- come back only when nothing ahead can be taken.
function tp.Next(spec, config)
    if not spec or not config then return nil end
    local need, open, done = {}, {}, 0
    for _, node in ipairs(spec.seq) do
        need[node] = (need[node] or 0) + 1
        local info = C_Traits.GetNodeInfo(config, node)
        if not info then return nil end -- not loaded yet: no guessing which point comes next
        if (info.currentRank or 0) < need[node] then
            open[#open + 1] = { node, need[node], info }
        else
            done = done + 1
        end
    end
    if #open == 0 then return nil end
    local skipped = math.max(0, Spent(config, spec) - done)
    local function first(from, to, buyable)
        for i = from, to do
            local s = open[i]
            if not buyable or s[3].canPurchaseRank then return s[1], s[2], s[3] end
        end
    end
    local ahead = math.min(skipped, #open) + 1
    local node, rank, info = first(ahead, #open, true)
    if not node then node, rank, info = first(1, ahead - 1, true) end
    if not node then node, rank, info = first(ahead, #open) end
    if not node then node, rank, info = first(1, #open) end
    return node, rank, info
end

-- each plan talent's final rank
function tp.Targets(spec)
    local t = {}
    for _, node in ipairs(spec.seq) do t[node] = (t[node] or 0) + 1 end
    return t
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
    -- top of the window, beside the search box: the bottom bar (Apply Changes) lay over the arrow there
    -- own strata above the window: its header bar takes the clicks at any frame level within its strata
    dd:SetFrameStrata("DIALOG")
    if frame.SearchBox then
        dd:SetPoint("RIGHT", frame.SearchBox, "LEFT", -16, 0)
    else
        dd:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -8)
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
    hint:SetPoint("RIGHT", dd, "LEFT", -10, 0)
    hint:SetJustifyH("RIGHT")
    ui.hint = hint
    ui.glow = MakeGlow()
    ui.badges = {}
end

-- target rank on every plan talent: cyan while open, white once reached (the button borders are grey, gold and green)
local function Badges(frame, spec, config)
    for _, b in pairs(ui.badges) do b:Hide() end
    if not spec then return end
    for node, want in pairs(tp.Targets(spec)) do
        local b = ButtonOf(frame, node)
        if b then
            local badge = ui.badges[b]
            if not badge then
                badge = CreateFrame("Frame", nil, b)
                badge:SetAllPoints()
                badge.text = badge:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
                badge.text:SetPoint("TOPLEFT", b, "TOPLEFT", 5, -4)
                -- dark box like the game's own rank number, inside the border
                local box = badge:CreateTexture(nil, "ARTWORK")
                box:SetColorTexture(0, 0, 0, 0.75)
                box:SetPoint("TOPLEFT", badge.text, "TOPLEFT", -2, 1)
                box:SetPoint("BOTTOMRIGHT", badge.text, "BOTTOMRIGHT", 2, -1)
                ui.badges[b] = badge
            end
            badge:SetFrameLevel(b:GetFrameLevel() + 10)
            local info = C_Traits.GetNodeInfo(config, node)
            local have = info and info.currentRank or 0
            badge.text:SetText(want)
            if have >= want then badge.text:SetTextColor(1, 1, 1) else badge.text:SetTextColor(0.2, 0.9, 1) end
            badge:Show()
        end
    end
end

function tp.Refresh()
    local frame = TalentsFrame()
    if not ui or not frame or not frame:IsVisible() then return end
    ui.dd:GenerateMenu()
    local spec, config = tp.Current(), Config()
    ui.glow:Hide()
    if not spec then ui.hint:SetText(""); Badges(frame); return end
    tp.Fill()
    Badges(frame, spec, config)
    local node, rank = tp.Next(spec, config)
    if not node then
        for _, id in ipairs(spec.seq) do
            if not C_Traits.GetNodeInfo(config, id) then return ui.hint:SetText("Talents not loaded yet.") end
        end
        ui.hint:SetText("|cff40ff40Plan done.|r" .. (C_Traits.ConfigHasStagedChanges(config) and "   |cff40ff40Click Apply Changes.|r" or ""))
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
        tp.Closed()
    end)
    if frame:IsVisible() then frame:GetScript("OnShow")(frame) end
end

-- a new point with the window closed (level up): staged on the plan right away, plus a chat line.
-- In a fight the game takes no talent changes: it waits for the fight's end.
local lastFree
local function Say(spec, text)
    if db().chat then print(("|cff00c8c8Miroga|r talent plan (%s): %s"):format(spec.name, text)) end
end

local function StageClosed(force)
    local spec, config = tp.Current(), Config()
    if not spec or not config then return end
    local free = Unspent(config)
    if force or (lastFree and free > lastFree) then
        if InCombatLockdown() then f:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
        local n = tp.Fill()
        if n > 0 then
            Say(spec, ("%d point%s staged. Press N, then Apply Changes."):format(n, n > 1 and "s" or ""))
        elseif free > 0 then
            local node, rank = tp.Next(spec, config)
            if node then
                local name, max = tp.TalentName(config, node)
                Say(spec, ("next point |cffffd100%s|r %d/%d. Press N, then Apply Changes."):format(name, rank, max))
            end
        end
        free = Unspent(config)
    end
    lastFree = free
end

-- the window closed: count from what is free now, so the next level's point is noticed
function tp.Closed() lastFree = Config() and Unspent(Config()) or nil end

f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self, event, arg)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        if root.Off("TalentPlan", self) then return end
        tp.on = true
        self:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED")
        lastFree = Config() and Unspent(Config()) or nil
        if lastFree and lastFree > 0 then StageClosed(true) end -- points left from before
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
        if not (frame and frame:IsVisible()) then return StageClosed() end
        lastFree = nil -- staging in the window lowers the count; start fresh after it closes
    end
    if event == "PLAYER_REGEN_ENABLED" then
        local frame = TalentsFrame()
        if not (frame and frame:IsVisible()) then self:UnregisterEvent(event); return StageClosed(true) end
    end
    Queue()
end)
