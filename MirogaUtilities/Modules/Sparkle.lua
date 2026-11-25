-- Sparkle: Lueur's core, small. The game's soft targeting picks the one object
-- the Interact key would act on (ore, herb, chest, quest object, bobber) and
-- gives it a nameplate; a big additive star glow rides that plate.
-- Naowh Glimmer fights over the same CVars: it is switched off while this
-- module runs. Settings: MirogaUtilitiesDB.sparkle (Hub World > Sparkle).
local _, root = ...
local sp = {}
root.Sparkle = sp

sp.DEFAULTS = {
    size = 100, bright = 100, speed = 100, twinkles = 6, height = -30, range = 15,
    color = { r = 1, g = 0.85, b = 0.4 }, combat = true, instances = true,
}
sp.MAX_TWINKLES = 12

local SOFT = "softinteract"
-- range: the client caps soft interact at 15 yd (Lueur's note)
local CVARS = {
    SoftTargetInteract = "3", SoftTargetInteractArc = "2",
    SoftTargetInteractOnlyInRange = "0", SoftTargetInteractRangeIsHard = "0",
    SoftTargetNameplateInteract = "1", SoftTargetIconGameObject = "1", SoftTargetIconInteract = "1",
    nameplateGameObjectMaxDistance = "40",
}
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
    saved = saved or {}
    for name, value in pairs(CVARS) do SetCVar(name, value) end
    SetCVar("SoftTargetInteractRange", db().range)
end
sp.ApplyCVars = ApplyCVars

local function RestoreCVars()
    if not saved or InCombatLockdown() then return end
    for name, value in pairs(saved) do
        if value then pcall(C_CVar.SetCVar, name, value) end
    end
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
    local c = d.color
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

local function Show(anchor, strata)
    local f = Glow()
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
    if Paused() or Safe(UnitIsGameObject, SOFT) ~= true then return Hide() end
    local plate = C_NamePlate and Safe(C_NamePlate.GetNamePlateForUnit, SOFT)
    if not plate then return Hide() end
    Show(plate, "BACKGROUND")
end
sp.Update = Update

-- for the Hub: the glow in the middle of the screen for a few seconds
function sp.Preview()
    sp.previewUntil = GetTime() + 4
    Show(UIParent, "DIALOG")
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
        sp.db = d
        QuietGlimmer()
        ApplyCVars()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED",
            "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT" }) do
            self:RegisterEvent(e)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ApplyCVars() -- synced account settings can land after login
    elseif event == "PLAYER_REGEN_ENABLED" then
        if sp.pending then ApplyCVars() end
    elseif event == "PLAYER_LOGOUT" then
        RestoreCVars()
        return
    end
    Update()
end)
