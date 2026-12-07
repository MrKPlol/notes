-- Sparkle: Lueur's core, small. The game's soft targeting picks the one object
-- the Interact key would act on (ore, herb, chest, quest object, bobber) and
-- gives it a nameplate; a big additive star glow rides that plate.
-- Naowh Glimmer fights over the same CVars: it is switched off while this
-- module runs. Kinds and colors per kind as in Lueur; services never glow. Settings: MirogaUtilitiesDB.sparkle (Hub Gathering & gold > Sparkle).
local _, root = ...
local sp = {}
root.Sparkle = sp

sp.KINDS = { "ore", "herb", "quest", "chest", "bobber", "other" }
sp.KIND_NAME = { ore = "Ore veins", herb = "Herbs", quest = "Quest objects", chest = "Chests",
    bobber = "Fishing bobber", other = "Everything else" }
sp.DEFAULTS = {
    size = 100, bright = 100, speed = 100, twinkles = 6, height = -30, range = 15,
    combat = true, instances = true,
    on = { ore = true, herb = true, quest = true, chest = true, bobber = true, other = false },
    colors = {
        ore = { r = 1, g = 0.6, b = 0.2 }, herb = { r = 0.4, g = 1, b = 0.45 }, quest = { r = 1, g = 0.85, b = 0.3 },
        chest = { r = 0.4, g = 0.75, b = 1 }, bobber = { r = 1, g = 0.45, b = 0.4 }, other = { r = 0.9, g = 0.9, b = 0.95 },
    },
}
sp.MAX_TWINKLES = 12

local SOFT = "softinteract"
local BOBBER = 35591 -- game object ID
-- range: the client caps soft interact at 15 yd (Lueur's note)
local CVARS = {
    SoftTargetInteract = "3", SoftTargetInteractArc = "2",
    SoftTargetInteractOnlyInRange = "0", SoftTargetInteractRangeIsHard = "0",
    nameplateGameObjectMaxDistance = "40",
}
-- the gate: the game gives the soft-interact target a nameplate (and its icon)
-- only while it is something we light; else every NPC you could talk to or
-- loot gets a plate. Closed: plate off, icons back to the player's values.
local GATE = { "SoftTargetNameplateInteract", "SoftTargetIconGameObject", "SoftTargetIconInteract" }
local saved -- player's values from this login, put back at logout

local function db() return sp.db or sp.DEFAULTS end

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Safe(fn, ...)
    local ok, v = pcall(fn, ...)
    if ok and Plain(v) then return v end
end

local function SetCVar(name, value)
    if saved[name] == nil then saved[name] = C_CVar.GetCVar(name) or false end
    pcall(C_CVar.SetCVar, name, tostring(value))
end

local function ApplyCVars()
    if InCombatLockdown() then sp.pending = true return end
    sp.pending = nil
    -- kept in the saved variables (account-wide, like the CVars): a crash without logout keeps your values
    if not saved then
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        if type(MirogaUtilitiesDB.sparkleCVars) ~= "table" then MirogaUtilitiesDB.sparkleCVars = {} end
        saved = MirogaUtilitiesDB.sparkleCVars
    end
    for name, value in pairs(CVARS) do SetCVar(name, value) end
    SetCVar("SoftTargetInteractRange", db().range)
    sp.gate = nil
end
sp.ApplyCVars = ApplyCVars

-- no CVar writes in combat: the gate keeps its state until the fight ends
local function SetGate(open, force)
    if open == sp.gate or not saved or (InCombatLockdown() and not force) then return end
    sp.gate = open
    for _, name in ipairs(GATE) do
        if saved[name] == nil then saved[name] = C_CVar.GetCVar(name) or false end
        local value = open and "1" or (name == "SoftTargetNameplateInteract" and "0" or saved[name])
        if value then pcall(C_CVar.SetCVar, name, value) end
    end
end

local function RestoreCVars()
    if not saved or InCombatLockdown() then return end
    for name, value in pairs(saved) do
        if value then pcall(C_CVar.SetCVar, name, value) end
    end
    for k in pairs(saved) do saved[k] = nil end -- all back: the next login saves afresh
end

-- Naowh Glimmer off: it puts its own CVars back and stops
local function QuietGlimmer()
    local G = _G.NaowhForever and _G.NaowhForever.Glimmer
    if G and G.On and G.On() and G.CVars and G.CVars.RestoreAll then
        pcall(G.CVars.RestoreAll)
        root.Say("Naowh Glimmer off (Sparkle is on).")
    end
end

-- ---------------------------------------------------------------------------
-- what is it: the game's interact cursor for the object names its kind
-- (Lueur's way). A fileID, a path or an atlas name, so keywords; first match
-- wins ("questinteract" is a quest). Service cursors (mailbox, vendor, flight
-- master...) never glow, unless the object belongs to an active quest.

local KEYWORDS = {
    { "gather", "herb" }, { "mine", "ore" },
    { "quest", "quest" }, { "important", "quest" }, { "recurring", "quest" }, { "wrapper", "quest" },
    { "lootall", "chest" }, { "pickup", "chest" }, { "picklock", "chest" },
    { "fishing", "bobber" },
    { "mail", "service" }, { "speak", "service" }, { "buy", "service" }, { "trainer", "service" },
    { "taxi", "service" }, { "innkeeper", "service" }, { "repair", "service" }, { "stable", "service" },
    { "interact", "other" }, { "inspect", "other" },
}
local CURSOR_NAMES = { -- for fileID answers
    Mine = "ore", GatherHerbs = "herb", Quest = "quest", QuestRepeatable = "quest", QuestTurnIn = "quest",
    QuestInteract = "quest", PickLock = "chest", LootAll = "chest", Pickup = "chest", Fishing = "bobber",
    Mail = "service", Speak = "service", Buy = "service", Trainer = "service", Taxi = "service",
    Innkeeper = "service", Repair = "service", Interact = "other", Inspect = "other",
}
-- shortcut: English chest words only (enUS client); Lueur also learns looted objects
local CHEST_WORDS = { "chest", "crate", "trunk", "coffer", "strongbox", "footlocker", "cache", "barrel", "box" }

local byFile, probe

local function KindOfName(name)
    if type(name) ~= "string" then return nil end
    name = name:lower()
    for _, e in ipairs(KEYWORDS) do
        if name:find(e[1], 1, true) then return e[2] end
    end
end

local function CursorKind(unit)
    if not probe then
        probe = UIParent:CreateTexture(nil, "BACKGROUND")
        probe:Hide()
        byFile = {}
        for name, kind in pairs(CURSOR_NAMES) do
            for _, prefix in ipairs({ "", "Unable" }) do
                local id = GetFileIDFromPath and Safe(GetFileIDFromPath, "Interface\\Cursor\\" .. prefix .. name)
                if id then byFile[id] = kind end
            end
        end
    end
    if Safe(SetUnitCursorTexture, probe, unit, nil, true) ~= true then return nil end
    local tex, atlas = probe:GetTexture(), probe.GetAtlas and probe:GetAtlas()
    if not Plain(tex) then tex = nil end
    if not Plain(atlas) then atlas = nil end
    return (type(tex) == "number" and byFile[tex]) or KindOfName(tex) or KindOfName(atlas)
end

function sp.Classify(unit)
    local kind = CursorKind(unit)
    local guid = Safe(UnitGUID, unit)
    local id = type(guid) == "string" and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    if id == BOBBER then return "bobber" end
    if kind == "ore" or kind == "herb" or kind == "bobber" then return kind end
    local quest = C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest
    if kind == "quest" or (quest and Safe(quest, unit) == true) then return "quest" end
    if kind == "service" then return nil end
    if kind == "chest" then return "chest" end
    local name = Safe(UnitName, unit)
    if type(name) == "string" then
        name = name:lower()
        for _, w in ipairs(CHEST_WORDS) do
            if name:find(w, 1, true) then return "chest" end
        end
    end
    return "other"
end

-- ---------------------------------------------------------------------------
-- the glow: one frame, layers of built-in star textures, additive

local glow

local function Layer(f, tex)
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetTexture(tex)
    t:SetBlendMode("ADD")
    t:SetPoint("CENTER")
    return t
end

local function Animate(f, elapsed)
    local d = db()
    f.t = f.t + elapsed * d.speed / 100
    local t, s = f.t, d.size / 100
    local a = math.min(f.t / 0.3, 1) * d.bright / 100 -- fade in
    local c = d.colors[f.kind] or sp.DEFAULTS.colors[f.kind] or sp.DEFAULTS.colors.other
    local pulse = 0.75 + 0.25 * math.sin(t * 5)
    f.halo:SetSize(220 * s, 220 * s)
    f.halo:SetVertexColor(c.r, c.g, c.b, 0.6 * a)
    f.burst:SetRotation(-t * 0.7)
    f.burst:SetSize(130 * s, 130 * s)
    f.burst:SetVertexColor(c.r, c.g * 0.9, c.b * 0.75, 0.8 * a * pulse)
    f.star:SetRotation(t * 1.2)
    f.star:SetSize(150 * s * pulse, 150 * s * pulse)
    f.star:SetVertexColor(math.min(c.r + 0.1, 1), math.min(c.g + 0.1, 1), math.min(c.b + 0.1, 1), a)
    local n = d.twinkles
    for i, tw in ipairs(f.twinkles) do
        if i > n then
            tw:Hide()
        else
            local ang = t * 1.6 + i * (2 * math.pi / n)
            local r = (45 + 10 * math.sin(t * 3 + i)) * s
            tw:SetPoint("CENTER", f, "CENTER", math.cos(ang) * r, math.sin(ang) * r * 0.6)
            local w = 0.5 + 0.5 * math.sin(t * 9 + i * 1.7)
            tw:SetSize((18 + 14 * w) * s, (18 + 14 * w) * s)
            tw:SetVertexColor(1, 1, 0.8, a * w)
            tw:Show()
        end
    end
end

local function Glow()
    if glow then return glow end
    glow = CreateFrame("Frame")
    glow:SetSize(1, 1)
    glow:Hide()
    glow.halo = Layer(glow, "Interface\\Cooldown\\starburst")
    glow.burst = Layer(glow, "Interface\\Cooldown\\starburst")
    glow.star = Layer(glow, "Interface\\Cooldown\\star4")
    glow.twinkles = {}
    for i = 1, sp.MAX_TWINKLES do glow.twinkles[i] = Layer(glow, "Interface\\Cooldown\\star4") end
    glow:SetScript("OnUpdate", Animate)
    return glow
end

local function Hide()
    if glow then glow:Hide(); glow:ClearAllPoints(); glow:SetParent(nil); glow.plate = nil end
end

local function Show(anchor, strata, kind)
    local f = Glow()
    f.kind = kind
    if f.plate == anchor and f:IsShown() then return end
    f:SetParent(anchor)
    f:SetFrameStrata(strata)
    f:ClearAllPoints()
    f:SetPoint("CENTER", anchor, "CENTER", 0, db().height)
    f:SetIgnoreParentAlpha(true) -- EllesmereUI keeps game-object plates at alpha 0
    f.plate, f.t = anchor, 0
    f:Show()
end

local function Paused()
    local d = db()
    if not d.combat and InCombatLockdown() then return true end
    return not d.instances and IsInInstance() and true or false
end

local function Update()
    if sp.previewUntil then
        if GetTime() < sp.previewUntil then return end
        sp.previewUntil = nil
        Hide()
    end
    local kind = not Paused() and Safe(UnitIsGameObject, SOFT) == true and sp.Classify(SOFT)
    if not (kind and db().on[kind]) then
        SetGate(false)
        return Hide()
    end
    SetGate(true) -- the plate follows with NAME_PLATE_UNIT_ADDED
    local plate = C_NamePlate and Safe(C_NamePlate.GetNamePlateForUnit, SOFT)
    if not plate then return Hide() end
    Show(plate, "BACKGROUND", kind)
end
sp.Update = Update

-- for the Hub: the glow in the middle of the screen for a few seconds
function sp.Preview(kind)
    sp.previewUntil = GetTime() + 4
    Hide()
    Show(UIParent, "DIALOG", kind or "herb")
    C_Timer.After(4.1, Update)
end

-- settings changed: the plate offset is set at attach time, so re-attach
function sp.Refresh()
    if glow and glow.plate then
        glow:ClearAllPoints()
        glow:SetPoint("CENTER", glow.plate, "CENTER", 0, db().height)
    end
end

-- ---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        if root.Off("Sparkle", self) then return end
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        local d = MirogaUtilitiesDB.sparkle or {}
        MirogaUtilitiesDB.sparkle = d
        for k, v in pairs(sp.DEFAULTS) do
            if d[k] == nil then d[k] = type(v) == "table" and root.DeepCopy(v) or v end
        end
        d.color = nil -- 1.47: one color for all
        sp.db = d
        QuietGlimmer()
        ApplyCVars()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED",
            "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT" }) do
            self:RegisterEvent(e)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ApplyCVars() -- synced account settings can land after login
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- last moment for CVars: no glow wanted in combat, so no plates either
        if not db().combat then SetGate(false, true) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if sp.pending then ApplyCVars() end
    elseif event == "PLAYER_LOGOUT" then
        RestoreCVars()
        return
    elseif (event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED")
        and not sp.gate and not (glow and glow:IsShown()) then
        return -- every plate in a city: only the soft target's plate matters, and it needs the gate open
    end
    Update()
end)
