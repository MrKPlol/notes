-- Addon fixes: stops the errors other addons throw in battlegrounds at
-- their source, instead of hiding them. Nothing in their files is changed;
-- each fix wraps one entry point the addon itself exposes, and only steps in
-- when the game has locked the data that entry point would trip over.
--
-- Found in BugSack (17.11.2026, BG sessions):
--   ProcDoc 4.20      5147x "iterate a table that cannot be accessed while tainted":
--                     UNIT_AURA's updateInfo lists are locked in a BG; ProcDoc only
--                     checks issecretvalue, then ipairs()es them (HandleAuraUpdate).
--                     Fix: its aura frame gets the event without the locked payload,
--                     so it does its full buff scan, which already handles locks.
--   EllesmereUI Nameplates 9.9  two tanks: plates turn the off-tank color although
--                     the mob is on me. Its off-tank fold paints offTankAggro
--                     whenever a co-tank's isTanking folds true and never asks
--                     whether I am tanking; the threat status it starts from is
--                     pinned at 3 on plate tokens. Fix: with another tank in the
--                     group the fold decides all three cases C-side: mine =
--                     tankHasAggro, co-tank's = offTankAggro, else tankNoAggro.
--                     Without a co-tank EllesmereUI's colors stay as they are.
--   Baganator 871, EllesmereUI skin: item quality borders miss sides. The skin
--                     draws them with a 64px texture whose line is under 2 texels,
--                     shrunk onto 37px icons that is below one screen pixel at any
--                     UI scale but 768/screen height. Fix: four solid edges of
--                     exactly one physical pixel in the quality color; the
--                     texture border goes invisible while they show.
--   (WIM 3.19.8 fixed its own BG replay and BN online lines, #318/#320: our
--   two WIM fixes were dropped in 1.33.0. Naowh Discovery 1.5.0 and HappyCamper
--   1.2.0 now skip the locked calendar and the BG channel join themselves:
--   those two fixes were dropped in 1.54.0.)
--
-- Errors raised there are reported even inside pcall, so the only real fix is
-- not to touch the locked data at all.
local _, root = ...
local af = {}
root.AddonFixes = af

af.FIXES = {
    { key = "procdoc", addon = "ProcDoc", label = "ProcDoc: locked buff lists",
        desc = "Hands ProcDoc the aura event without the locked lists; it scans your buffs instead." },
    { key = "euitanks", addon = "EllesmereUINameplates", label = "EllesmereUI: two tank plates",
        desc = "With a second tank: green = on you, purple = on the other tank, red = on nobody tanking." },
    { key = "bagborders", addon = "Baganator", label = "Baganator: full item borders",
        desc = "EllesmereUI skin: quality borders as sharp one-pixel lines on all four sides." },
}
af.DEFAULTS = { procdoc = true, euitanks = true, bagborders = true }
af.hits = {}        -- [key] = times stepped in this session
af.installed = {}   -- [key] = true once wrapped

local issecret = issecretvalue or function() return false end

local function Hit(key)
    af.hits[key] = (af.hits[key] or 0) + 1
end

local function On(key)
    return af.db ~= nil and af.db[key] ~= false
end

-- true when addon code may not read this table (or the value is secret)
local function Locked(t)
    if t == nil then return false end
    if issecret(t) then return true end
    if type(t) ~= "table" then return false end
    if canaccesstable then
        local ok, can = pcall(canaccesstable, t)
        return not ok or issecret(can) or can ~= true
    end
    if issecrettable then
        local ok, sec = pcall(issecrettable, t)
        return not ok or issecret(sec) or sec == true
    end
    return false
end
af.Locked = Locked

-- ---------------------------------------------------------------------------
-- ProcDoc

local AURA_LISTS = { "removedAuraInstanceIDs", "addedAuras", "updatedAuraInstanceIDs" }

-- the payload with nothing locked in it, or nil
function af.CleanAuraInfo(info)
    if info == nil then return nil end
    if Locked(info) then return nil, true end
    for _, field in ipairs(AURA_LISTS) do
        local list = info[field]
        if Locked(list) then return nil, true end
        if field == "addedAuras" and type(list) == "table" then
            for _, aura in ipairs(list) do
                if Locked(aura) then return nil, true end
            end
        end
    end
    return info
end

local function FixProcDoc()
    local frame = _G.ProcDocAuraFrame
    if not (frame and frame.GetScript) then return false end
    local original = frame:GetScript("OnEvent")
    if type(original) ~= "function" then return false end
    frame:SetScript("OnEvent", function(self, event, unit, info, ...)
        if On("procdoc") and event == "UNIT_AURA" then
            local clean, dropped = af.CleanAuraInfo(info)
            if dropped then Hit("procdoc") end
            return original(self, event, unit, clean, ...)
        end
        return original(self, event, unit, info, ...)
    end)
    return true
end

-- ---------------------------------------------------------------------------
-- EllesmereUI Nameplates: two tanks

local function FixEUITanks()
    local ns = _G.EllesmereNameplates_NS
    local original = type(ns) == "table" and ns.ComputeOffTankFold
    local eval = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if type(original) ~= "function" or not eval then return false end
    local function Color(key)
        local db, d = ns.db, ns.defaults
        local c = (type(db) == "table" and db[key]) or (type(d) == "table" and d[key])
        if type(c) == "table" and c.r and c.g and c.b then return c end
    end
    ns.ComputeOffTankFold = function(unit, br, bg, bb, otr, otg, otb, ...)
        if not On("euitanks") then return original(unit, br, bg, bb, otr, otg, otb, ...) end
        local mine = UnitDetailedThreatSituation("player", unit)
        local has, no = Color("tankHasAggro"), Color("tankNoAggro")
        -- type() reports a secret boolean as boolean; nil = refused read
        if type(mine) ~= "boolean" or not (has and no) then
            return original(unit, br, bg, bb, otr, otg, otb, ...)
        end
        -- red unless the co-tank holds it (purple) ...
        local ok, r, g, b, a = original(unit, no.r, no.g, no.b, otr, otg, otb, ...)
        if not ok then return false end -- no other tank: EllesmereUI as usual
        Hit("euitanks")
        -- ... and green whenever it is on me
        return true, eval(mine, has.r, r), eval(mine, has.g, g), eval(mine, has.b, b), eval(mine, 0, a)
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Baganator: item borders of one physical pixel

local BAG_MIXINS = { "BaganatorRetailCachedItemButtonMixin", "BaganatorRetailLiveContainerItemButtonMixin",
    "BaganatorRetailLiveGuildItemButtonMixin", "BaganatorClassicCachedItemButtonMixin",
    "BaganatorClassicLiveContainerItemButtonMixin", "BaganatorClassicLiveGuildItemButtonMixin" }

local function EUISkin()
    return type(BAGANATOR_CONFIG) == "table" and BAGANATOR_CONFIG.current_skin == "ellesmereui"
end

-- edges follow the texture border's color and visibility; it only turns invisible
function af.PaintEdges(button)
    local ib, e = button.IconBorder, button.muEdges
    if not (ib and e) then return end
    local on = On("bagborders") and EUISkin() and ib:IsShown()
    ib:SetAlpha(on and 0 or 1)
    if not on then
        for _, t in ipairs(e) do t:Hide() end
        return
    end
    local px = PixelUtil.GetNearestPixelSize(1, button:GetEffectiveScale(), 1)
    local r, g, b = ib:GetVertexColor()
    e[1]:SetHeight(px); e[2]:SetHeight(px); e[3]:SetWidth(px); e[4]:SetWidth(px)
    for _, t in ipairs(e) do
        t:SetColorTexture(r, g, b, 1)
        t:Show()
    end
    Hit("bagborders")
end

function af.EdgeButton(button)
    local ib = button.IconBorder
    if not ib or button.muEdges then return end
    local e = {}
    for i = 1, 4 do e[i] = button:CreateTexture(nil, "OVERLAY", nil, 7) end
    e[1]:SetPoint("TOPLEFT", ib, "TOPLEFT"); e[1]:SetPoint("TOPRIGHT", ib, "TOPRIGHT")
    e[2]:SetPoint("BOTTOMLEFT", ib, "BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT", ib, "BOTTOMRIGHT")
    e[3]:SetPoint("TOPLEFT", ib, "TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT", ib, "BOTTOMLEFT")
    e[4]:SetPoint("TOPRIGHT", ib, "TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT", ib, "BOTTOMRIGHT")
    button.muEdges = e
    local function paint() af.PaintEdges(button) end
    for _, method in ipairs({ "Show", "Hide", "SetShown", "SetVertexColor" }) do hooksecurefunc(ib, method, paint) end
end

-- buttons come from pools after login; the template mixins are copied into
-- each new button, so a hook on the mixin reaches every one of them
local function FixBagBorders()
    local done = false
    for _, name in ipairs(BAG_MIXINS) do
        local mixin = _G[name]
        if type(mixin) == "table" and type(mixin.SetItemDetails) == "function" then
            hooksecurefunc(mixin, "SetItemDetails", function(self)
                af.EdgeButton(self)
                af.PaintEdges(self)
            end)
            done = true
        end
    end
    return done
end

local INSTALL = { procdoc = FixProcDoc, euitanks = FixEUITanks, bagborders = FixBagBorders }

-- wraps every fix whose addon is loaded and not wrapped yet; a fix that is
-- switched off stays wrapped but passes everything through
function af.Install()
    for _, fix in ipairs(af.FIXES) do
        if not af.installed[fix.key] and C_AddOns.IsAddOnLoaded(fix.addon) then
            local ok, done = pcall(INSTALL[fix.key])
            if ok and done then af.installed[fix.key] = true end
        end
    end
end

function af.Set(key, value)
    if af.db then af.db[key] = value and true or false end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == "MirogaUtilities" then
        if root.Off("AddonFixes", self) then return end
        if type(MirogaUtilitiesDB) ~= "table" then MirogaUtilitiesDB = {} end
        MirogaUtilitiesDB.addonFixes = MirogaUtilitiesDB.addonFixes or {}
        af.db = MirogaUtilitiesDB.addonFixes
        for key, value in pairs(af.DEFAULTS) do
            if af.db[key] == nil then af.db[key] = value end
        end
        -- switches of fixes that were dropped (wim, happycamper, naowh ...)
        for key in pairs(af.db) do
            if af.DEFAULTS[key] == nil then af.db[key] = nil end
        end
        self:RegisterEvent("PLAYER_LOGIN")
        af.Install()
    elseif af.db then
        -- an addon loaded after us (or later, on demand): wrap it now
        af.Install()
    end
end)
