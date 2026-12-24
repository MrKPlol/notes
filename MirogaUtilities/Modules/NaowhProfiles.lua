-- Naowh profiles: the NaowhUI installer imports into a profile you choose per
-- character instead of always "Naowh", without touching NaowhUI's files (so
-- it survives Naowh updates). Licence checks, unsealing and decoding stay
-- NaowhUI's own; only where the result lands changes.
--
-- The choice sits in the installer's settings (gear, top right): a name, or
-- "Naowh", or a new profile named after the character. Default: the profile
-- Naowh Forever already uses on this character, else "Naowh".
--
-- What the stock installer did and what happens now:
--   * every step wrote into "Naowh" -> into the chosen profile
--   * Naowh Forever's import switched EVERY character to it -> only this one
--   * EllesmereUI keeps one active profile for the whole account -> each
--     class is assigned its profile (EUI's own spec assignment; on Forever a
--     class counts as its spec), so other characters keep theirs
local _, root = ...
local np = {}
root.NaowhProfiles = np

local MAIN = "Naowh"

local function NUI() return type(NaowhUI) == "table" and NaowhUI[1] or nil end

local function CharKey() return (UnitName("player") or "") .. "-" .. (GetRealmName() or "") end

local function Trim(s) return type(s) == "string" and s:match("^%s*(.-)%s*$") or "" end

-- the profile imports and switches use on this character
function np.Target()
    local saved = MirogaUtilitiesDB and Trim(MirogaUtilitiesDB.naowhProfile)
    if saved and saved ~= "" then return saved end
    local api = NaowhForever_API
    local ok, cur = pcall(function() return api and api:GetCurrentProfileKey() end)
    if ok and type(cur) == "string" and cur ~= "" then return cur end
    return MAIN
end

function np.SetTarget(name)
    name = Trim(name)
    root.DB("MirogaUtilitiesDB").naowhProfile = name ~= "" and name or nil
    local I = np.I
    if I and I.Catalog then I.Catalog.ProfileName = np.Target() end
end

-- every profile name the installer's addons know
function np.Known()
    local seen, out = {}, {}
    local function Add(name) if type(name) == "string" and not seen[name] then seen[name] = true; out[#out + 1] = name end end
    local function Keys(get) local ok, keys = pcall(get); if ok and type(keys) == "table" then for k in pairs(keys) do Add(k) end end end
    if NaowhForever_API then Keys(function() return NaowhForever_API:GetProfileKeys() end) end
    if EllesmereUI and EllesmereUI.GetProfileKeys then Keys(EllesmereUI.GetProfileKeys) end
    table.sort(out, function(a, b) if a == MAIN or b == MAIN then return a == MAIN end return a < b end)
    return out
end

-- ---------------------------------------------------------------------------
-- EllesmereUI: one active profile for the account. Before anything here makes
-- `target` active, this class is assigned `target` and every class without an
-- assignment keeps the main profile, so the next login on them switches back.

function np.AssignClass(target)
    local db, ids = EllesmereUIDB, EllesmereUI and EllesmereUI.FOREVER_CLASS_SPEC
    if type(db) ~= "table" or type(ids) ~= "table" then return end
    db.specProfiles = db.specProfiles or {}
    local profiles = db.profiles or {}
    local keep = profiles[MAIN] and MAIN or db.activeProfile or "Default"
    if target == keep and not next(db.specProfiles) then return end -- nothing to protect
    local mine = ids[select(2, UnitClass("player")) or ""]
    for _, id in pairs(ids) do
        if id == mine then db.specProfiles[id] = target
        elseif db.specProfiles[id] == nil then db.specProfiles[id] = keep end
    end
end

-- ---------------------------------------------------------------------------
-- the installer's steps, as NaowhUI has them, with the chosen profile

local function Steps(nui, SE, I)
    local L = NaowhUI[2]

    function SE.NaowhForever(addon, resolution)
        local data = nui:GetModule("Data")[addon]
        local sv = NaowhForeverDB
        local before = {}
        if type(sv) == "table" and type(sv.charActive) == "table" then
            for k, v in pairs(sv.charActive) do before[k] = v end
            before = { chars = before, default = sv.defaultProfile, auto = sv.autoSpecProfile }
        else
            before = nil
        end
        local ok, name = NaowhForever_API:ImportProfile(data[resolution], np.Target())
        -- Naowh's API makes the import every character's profile; only this one keeps it
        if ok and before then
            local me = CharKey()
            for k, v in pairs(before.chars) do
                if k ~= me then sv.charActive[k] = v end
            end
            sv.defaultProfile = before.default or sv.defaultProfile
            sv.autoSpecProfile = before.auto
        end
        if ok then SE.CompleteSetup(addon, name) else SE:FailSetup(addon, name) end
    end

    function SE.NaowhSmartReminders(addon)
        local ok, name = NaowhSmartReminders_API:ImportProfile(nui:GetModule("Data")[addon], np.Target())
        if ok then SE.CompleteSetup(addon, type(name) == "string" and name or nil) else SE:FailSetup(addon, name) end
    end

    function SE.NorthernSkyRaidTools(addon, import)
        local target = np.Target()
        if not import then NorthernSkyRaidTools:LoadProfile(target); return end
        local name = NSAPI:ImportProfileString(nui:GetModule("Data")[addon], target, true)
        if name then SE.CompleteSetup(addon, name) else SE:FailSetup(addon) end
    end

    local origBigWigs = SE.BigWigs
    function SE.BigWigs(addon, import, resolution)
        local target = np.Target()
        if not import then BigWigsLoader.db:SetProfile(target); return end
        -- boss options are retail only; leave those to NaowhUI's own step
        if nui.retail then return origBigWigs(addon, import, resolution) end
        local data = nui:GetModule("Data")[addon]
        I:Message(L.BigWigs.Prompt)
        BigWigsAPI.RegisterProfile(nui.title, data[resolution], target, function(accepted)
            if not accepted then SE:FailSetup(addon, L.Setup.Cancelled); return end
            if BigWigsAPI.GetProfileName() ~= target then SE:FailSetup(addon, L.BigWigs.NotActive); return end
            SE.CompleteSetup(addon, target)
        end)
    end

    local MAX_LAYOUTS = 5
    function SE.Blizzard_EditMode(addon, import, resolution)
        local target = np.Target()
        local layouts = C_EditMode.GetLayouts()
        if not import then
            for index, layout in ipairs(layouts.layouts) do
                if layout.layoutName == target then
                    C_EditMode.SetActiveLayout(Enum.EditModePresetLayoutsMeta.NumValues + index)
                    return
                end
            end
            return
        end
        for index = #layouts.layouts, 1, -1 do
            if layouts.layouts[index].layoutName == target then table.remove(layouts.layouts, index) end
        end
        if #layouts.layouts >= MAX_LAYOUTS then SE:FailSetup(addon, L.EditMode.Full); return end
        local info = C_EditMode.ConvertStringToLayoutInfo(nui:GetModule("Data")[addon][resolution])
        if type(info) ~= "table" then SE:FailSetup(addon, L.EditMode.Unreadable); return end
        info.layoutName = target
        info.layoutType = Enum.EditModeLayoutType.Account
        table.insert(layouts.layouts, info)
        C_EditMode.SaveLayouts(layouts)
        C_EditMode.OnLayoutAdded(Enum.EditModePresetLayoutsMeta.NumValues + #layouts.layouts, true, true)
        SE.CompleteSetup(addon, target)
    end
end

-- ---------------------------------------------------------------------------
-- this class on `target` while fn runs; the classes go back to what they were unless good(first result)
local function Assigned(target, good, fn, ...)
    local before = root.DeepCopy(EllesmereUIDB and EllesmereUIDB.specProfiles)
    np.AssignClass(target)
    local r = { pcall(fn, ...) }
    if not (r[1] and good(r[2])) and EllesmereUIDB then EllesmereUIDB.specProfiles = before end
    if not r[1] then error(r[2], 0) end
    return unpack(r, 2, table.maxn(r))
end

-- switching on a character ("Set up this character", Load): the chosen
-- profile instead of the last imported one; EUI assigned per class first

local function Switching(I)
    local A = I.Actions
    local origLoadState, origLoad = A.LoadState, A.Load
    function A.LoadState(addon)
        local rec = A.Record(addon)
        if not rec then return origLoadState(addon) end
        local saved = rec.name
        rec.name = np.Target()
        local ok, state, activate = pcall(origLoadState, addon)
        rec.name = saved
        if not ok then error(state, 0) end
        return state, activate
    end
    function A.Load(addon)
        if addon ~= "EllesmereUI" then return origLoad(addon) end
        return Assigned(np.Target(), function(ok) return ok == true end, origLoad, addon)
    end
    -- the EUI import window: its name box starts on the chosen profile, and the class assignment comes first
    local E = I.EUIImport
    if E and E.Show then
        local origShow = E.Show
        function E.Show(_, ...) return origShow(np.Target(), ...) end
    end
    if EllesmereUI and EllesmereUI.ImportProfile then
        local origImport = EllesmereUI.ImportProfile
        function EllesmereUI.ImportProfile(payload, name, ...)
            if not (E and E.session and E.session.committing and type(name) == "string") then return origImport(payload, name, ...) end
            return Assigned(name, function(ok) return ok ~= false end, origImport, payload, name, ...)
        end
    end
end

-- ---------------------------------------------------------------------------
-- the choice in the installer's settings popover

local EXTRA_H = 112

local function Settings(I)
    local K, T = I.Kit, I.Theme
    local Colors, Fonts = T.Colors, T.Fonts
    local origBuild, origRender = I.BuildSettings, I.RenderSettings
    function I:BuildSettings(...)
        origBuild(self, ...)
        local pop = self.frame.settings
        local w = pop:GetWidth() - 32
        pop:SetHeight(pop:GetHeight() + EXTRA_H)
        local top = -(pop:GetHeight() - EXTRA_H) + 4
        pop.mProfTitle = K.Caption(pop, "PROFILE ON THIS CHARACTER", Colors.link)
        pop.mProfTitle:SetPoint("TOPLEFT", 16, top)
        local box = CreateFrame("EditBox", nil, pop)
        pop.mProfBox = box
        box:SetSize(w, 26)
        box:SetPoint("TOPLEFT", 16, top - 16)
        box:SetAutoFocus(false)
        box:SetFont(Fonts.body, 12, "")
        box:SetTextInsets(8, 8, 0, 0)
        K.Color(box, Colors.white)
        K.Panel(box, Colors.raised)
        local border = K.Border(box)
        box:SetScript("OnEditFocusGained", function() border:SetColor(Colors.blue) end)
        box:SetScript("OnEditFocusLost", function(b) border:SetColor(Colors.edge); b:SetText(np.Target()) end)
        box:SetScript("OnEscapePressed", box.ClearFocus)
        box:SetScript("OnEnterPressed", function(b)
            np.SetTarget(b:GetText())
            b:ClearFocus()
            I:RenderSettings()
            if I.LayoutPage then I:LayoutPage() end
        end)
        local function Pick(name)
            np.SetTarget(name)
            I:RenderSettings()
            if I.LayoutPage then I:LayoutPage() end
        end
        pop.mProfMain = K.TextButton(pop, MAIN, function() Pick(MAIN) end)
        pop.mProfMain:SetPoint("TOPLEFT", 16, top - 48)
        pop.mProfNew = K.TextButton(pop, "", function() Pick(UnitName("player")) end)
        pop.mProfNew:SetPoint("LEFT", pop.mProfMain, "RIGHT", 14, 0)
        pop.mProfNote = K.Label(pop, "", 9, true)
        pop.mProfNote:SetPoint("TOPLEFT", 16, top - 68)
        pop.mProfNote:SetWidth(w)
        pop.mProfNote:SetJustifyH("LEFT")
    end
    function I:RenderSettings(...)
        origRender(self, ...)
        local pop = self.frame.settings
        if not pop.mProfBox then return end
        local target = np.Target()
        if not pop.mProfBox:HasFocus() then pop.mProfBox:SetText(target) end
        pop.mProfMain:SetLabel(target == MAIN and (MAIN .. " (chosen)") or ("Use " .. MAIN))
        local me = UnitName("player") or "?"
        pop.mProfNew:SetLabel(target == me and (me .. " (chosen)") or ("New: " .. me))
        local known = np.Known()
        local exists = false
        for _, n in ipairs(known) do if n == target then exists = true end end
        pop.mProfNote:SetText((exists and "Imports and switches here go to this profile." or "New profile: the first import creates it.")
            .. " Other characters keep theirs. Type a name and press Enter.\nKnown: " .. table.concat(known, ", "))
    end
end

-- ---------------------------------------------------------------------------

-- everything the hooks above call or replace; a NaowhUI update that renames
-- one of them turns the module off with a note instead of an error
function np.Missing(I, SE)
    local function F(t, k) return type(t) == "table" and type(t[k]) == "function" end
    local A, K, T = I.Actions, I.Kit, I.Theme
    local need = {
        { "Setup.CompleteSetup", F(SE, "CompleteSetup") }, { "Setup.FailSetup", F(SE, "FailSetup") },
        { "Setup.BigWigs", F(SE, "BigWigs") },
        { "Installer.Actions", F(A, "LoadState") and F(A, "Load") and F(A, "Record") },
        { "Installer.Catalog", type(I.Catalog) == "table" },
        { "Installer settings", F(I, "BuildSettings") and F(I, "RenderSettings") },
        { "Installer.Kit", F(K, "Caption") and F(K, "TextButton") and F(K, "Label") and F(K, "Panel") and F(K, "Border") and F(K, "Color") },
        { "Installer.Theme", type(T) == "table" and type(T.Colors) == "table" and type(T.Fonts) == "table" },
        { "NaowhUI locale", type(NaowhUI[2]) == "table" },
    }
    for _, n in ipairs(need) do if not n[2] then return n[1] end end
end

function np.Hook()
    if np.hooked then return true end
    if np.broken then return false end
    local nui = NUI()
    if not (nui and nui.GetModule) then return false end
    local okI, I = pcall(nui.GetModule, nui, "Installer")
    local okS, SE = pcall(nui.GetModule, nui, "Setup")
    if not (okI and okS and type(I) == "table" and type(SE) == "table") then return false end
    local missing = np.Missing(I, SE)
    if missing then
        np.broken = "NaowhUI changed (" .. missing .. "), installer left alone"
        return false
    end
    np.I, np.hooked = I, true
    Steps(nui, SE, I)
    Switching(I)
    Settings(I)
    I.Catalog.ProfileName = np.Target()
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= "MirogaUtilities" then return end
        if root.Off("NaowhProfiles", self) then return end
        np.Hook() -- NaowhUI loads first (OptionalDeps), before its installer can open
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterAllEvents()
        if np.Hook() and np.I then np.I.Catalog.ProfileName = np.Target() end
    end
end)
