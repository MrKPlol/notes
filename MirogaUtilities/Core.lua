-- Module switchboard and the /mu command. The window lives in Hub.lua,
-- which loads after the modules.
local _, root = ...

root.ACCENT = { 0.25, 0.88, 0.82 } -- turquoise, same as the flagged plates
root.ACCENT_HEX = "40e0d0"

-- every chat line of this addon goes through here; LoginQuiet keeps these
root.ownLines = {}
function root.Chat(text)
    root.ownLines[#root.ownLines + 1] = text
    DEFAULT_CHAT_FRAME:AddMessage(text)
end

local function Say(text)
    root.Chat("|cff" .. root.ACCENT_HEX .. "Miroga Utilities:|r " .. text)
end
root.Say = Say

-- copper as gold/silver/copper with coin icons (rounded, never below 0)
function root.Money(c) return GetMoneyString(math.max(0, math.floor(c + 0.5)), true) end

-- ---------------------------------------------------------------------------
-- module switchboard: MirogaUtilitiesDB.off[key] = true keeps a module from
-- starting at the next login or reload. Every module asks once, in its own
-- first event after the saved variables are in, and then stays silent.

root.MODULES = {
    { key = "CombatText", label = "Combat text", desc = "Damage, heals, buffs and debuffs on you, in movable boxes." },
    { key = "Powershift", label = "Powershift", desc = "Form to form in one key press, travel form included." },
    { key = "WeaponSwap", label = "Weapon swap", desc = "Paladin: one button swaps two-hander and one-hander with shield, in combat too." },
    { key = "LayerRetry", label = "Layer swap", desc = "One button for Layer Anarchy: click once and it tries until you are really moved, after PvP too." },
    { key = "SealAlert", label = "Seal alert", desc = "Paladin: red SEAL under your character in combat while no seal is on you, FURY without Righteous Fury (Protection only)." },
    { key = "Gamepad", label = "Gamepad layout", desc = "MSI Claw / any gamepad: the game's gamepad bars get a ready layout for this character (RT = rotation, LT = interrupt, defensives, CC, LT+RT = cooldowns). The actions come from your keyboard bars; what is on the pad already stays until you click Clear and fill (with a backup). Keyboard bars and key bindings stay." },
    { key = "ClawMode", label = "Claw mode", desc = "Gamepad interface on (MSI Claw): your EllesmereUI look as the profile \"MSI Claw\", bigger for the 7\" screen, keyboard bars hidden. Gamepad off: your desktop profile and UI scale back, untouched." },
    { key = "Angler", label = "Fishing", desc = "Fishing bar: one key casts and catches, session numbers, gold, lures, gear." },
    { key = "FlagPlates", label = "Players", desc = "Turquoise nameplates, alerts and statistics for players on your list." },
    { key = "AutoMark", label = "Auto mark", desc = "Raid marks on your own group." },
    { key = "RollList", label = "Loot rolls", desc = "Need-style: a line under every Need/Greed window, the full list slides out on mouseover, the window stays after you pick, roll history." },
    { key = "FriendTips", label = "Friend tooltips", desc = "Class, level, faction and zone with icons when you hover a friend." },
    { key = "WeeklyReminder", label = "Weekly & rep", desc = "Pix Xizzix's weekly: pick-up and turn-in lines, bosses in the quest log, loot alert; Winterspring daily; rep quests (Wintersaber, Timbermaw, Argent Dawn, Cenarion, Thorium): turn-ins to the next standing, rep bar tooltip, auto accept/turn-in, map pin." },
    { key = "PvPWeekly", label = "PvP weeklies", desc = "Field of Honor quests next to the Honor tab (H): what is open, the rank they get you to, the rest to the weekly cap; reminder and map pin." },
    { key = "MailHelper", label = "Mail", desc = "Your other character as recipient, and a subject on every mail." },
    { key = "VendorCoin", label = "Vendor coin & stockpile", desc = "Red coin when the vendor pays more than the AH; hold raid materials, cheap hints, snipes." },
    { key = "NaowhTweaks", label = "Naowh tweaks", desc = "Scrolls and buff drinks only in dungeons and raids." },
    { key = "NaowhProfiles", label = "Naowh installer profiles", desc = "The NaowhUI installer imports into a profile you pick per character (gear in the installer), not always into \"Naowh\"; other characters keep theirs." },
    { key = "UpdateMerge", label = "Update merge", desc = "New NaowhUI in the folder: your own settings kept, the rest updated." },
    { key = "AHBridge", label = "AH bridge", desc = "One Auctionator scan for all: Naowh reads and keeps Auctionator's prices." },
    { key = "TownExtras", label = "Town map", desc = "Mailboxes, auction houses, banks and trainers Naowh's town map is missing (Wowhead Forever data)." },
    { key = "Sniper", label = "Sniper", desc = "In the auction house: items that often get baited, up to 5 watched live, the cheap stack bought with one click." },
    { key = "Find", label = "Find", desc = "Type an item (or Alt-click one): the nearest vendor who sells it gets a map pin (Questie data)." },
    { key = "TalentPlan", label = "Talent plan", desc = "Talents window (N): pick a ready spec (leveling, raid, dungeon, farm, PvP) for Paladin, Druid or Hunter; every free point is staged on the plan, you click Apply Changes." },
    { key = "MountGear", label = "Mount gear", desc = "Riding items (feet, hands, trinket) on when you mount, your own back when you get off." },
    { key = "Keys", label = "Keys", desc = "L = Interact key (NPCs, gates, chests near you, players skipped); Alt+middle mouse = ping wheel. This session only, your key bindings stay." },
    { key = "Sparkle", label = "Sparkle", desc = "Big glow on the ore, herb, chest or quest object your Interact key would use (Lueur-style). Turns Naowh Glimmer off." },
    { key = "Weather", label = "Weather", desc = "Heavy weather and listed zones: weather, fog and particles off; again: your weather back." },
    { key = "Graphics", label = "Graphics", desc = "Hidden graphics values (grass, sharpening, gamma) written after every login." },
    { key = "BGQuiet", label = "BG quiet", desc = "In battlegrounds: error addons paused (ProcDoc, Attune, EasyMarks), BugSack muted, join lines, crafting lines, channel notices and \"+\" spam hidden." },
    { key = "AddonFixes", label = "Addon fixes", desc = "ProcDoc errors stopped at the source; EllesmereUI plates with two tanks; Baganator item borders." },
    { key = "CombatLog", label = "Combat log", desc = "Timestamps, friend/foe names and school colors in both combat log tabs, after every login." },
    { key = "LoginQuiet", label = "Login quiet", desc = "No addon spam in the chat after login or reload." },
}

-- the saved choice (false until the saved variables are loaded)
function root.IsOff(key)
    local db = MirogaUtilitiesDB
    return type(db) == "table" and type(db.off) == "table" and db.off[key] == true or false
end

-- a module's gate: true = off, its frame is silenced for this session
function root.Off(key, frame)
    if not root.IsOff(key) then return false end
    root.offNow = root.offNow or {}
    root.offNow[key] = true
    if frame and frame.UnregisterAllEvents then frame:UnregisterAllEvents() end
    return true
end

-- off for this session (the switch may already say otherwise until reload)
function root.Stopped(key) return root.offNow and root.offNow[key] or false end

function root.SetModule(key, on)
    root.DB("MirogaUtilitiesDB", "off")
    MirogaUtilitiesDB.off[key] = (not on) or nil
end

-- ---------------------------------------------------------------------------
-- per-character settings, always: MirogaCharDB (SavedVariablesPerCharacter)
-- holds this character's copy of every settings table. Right after the saved
-- variables load (this frame is registered before every module's) the
-- globals are swapped for the copies. A character seen for the first time
-- starts with a copy of the last played character's settings.
-- At logout the copies go back into MirogaCharDB and the account file gets
-- a copy too (the template for the next new character).
-- Shared on purpose: the flag list (with its statistics), measured vendor
-- deposit rates, learned town spots, the update merge records and the mail
-- helper's character list.

root.CHAR_SCOPE = {
    "MirogaUtilitiesDB", "KPCombatTextDB", "KPFlagPlatesDB", "MirogaAutoMarkDB", "MirogaWeatherDB",
    "MirogaVendorDB", "MirogaStockpileDB", "MirogaGraphicsDB",
}
-- CVars live in Config.wtf for the whole account: what a module saved before
-- changing one (to put it back) is shared too, or the next character takes
-- the changed value for yours
root.CHAR_SHARED = { KPFlagPlatesDB = { "entries", "imported" }, MirogaVendorDB = { "rates", "minDeposit" },
    MirogaUtilitiesDB = { "mailChars", "sparkleCVars" },
    MirogaWeatherDB = { "saved", "low", "byAuto" }, MirogaGraphicsDB = { "saved" } }

-- what belongs to one character only: a new character gets your settings, but not the
-- last one's gamepad backup, worn gear, done weeklies or roll history
root.CHAR_OWN = { gamepad = { "backup", "placed", "takenOver", "mirrorVer", "rtMap", "restored", "planVer", "forms", "role", "fight" }, mountGear = { "own", "worn" },
    weaponSwap = { "oneHand", "twoHand", "shield" }, layerRetry = { "log" },
    pvp = { "done" }, rollList = { "run" } }

local DeepCopy = root.DeepCopy   -- DB.lua

local swap = CreateFrame("Frame")
swap:RegisterEvent("ADDON_LOADED")
swap:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= "MirogaUtilities" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if type(MirogaCharDB) ~= "table" then MirogaCharDB = {} end
        local cdb = MirogaCharDB
        if type(cdb.data) ~= "table" then cdb.data = {} end
        for _, var in ipairs(root.CHAR_SCOPE) do
            local acc = _G[var]
            if type(acc) ~= "table" then acc = {}; _G[var] = acc end
            if type(cdb.data[var]) ~= "table" then
                cdb.data[var] = DeepCopy(acc)
                for sub, keys in pairs(var == "MirogaUtilitiesDB" and root.CHAR_OWN or {}) do
                    local t = cdb.data[var][sub]
                    for _, key in ipairs(type(t) == "table" and keys or {}) do t[key] = nil end
                end
            end
            local mine = cdb.data[var]
            for _, key in ipairs(root.CHAR_SHARED[var] or {}) do
                if acc[key] ~= nil then mine[key] = acc[key] end
            end
            _G[var] = mine
        end
        root.charSwapped = true
        self:RegisterEvent("PLAYER_LOGIN")
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        -- full camera zoom-out (2.6 = game maximum) every login; something kept lowering it to 2.
        -- After a second, so another addon's login defaults don't overwrite it.
        C_Timer.After(1, function() SetCVar("cameraDistanceMaxZoomFactor", "2.6") end)
        -- registered late, so it runs after the modules' own logout handlers
        C_Timer.After(2, function()
            local back = CreateFrame("Frame")
            back:RegisterEvent("PLAYER_LOGOUT")
            back:SetScript("OnEvent", function()
                local cdb = MirogaCharDB
                for _, var in ipairs(root.CHAR_SCOPE) do
                    if type(_G[var]) == "table" then
                        -- shared keys live in the account file only, not once more per character
                        local mine = {}
                        for k, v in pairs(_G[var]) do mine[k] = v end
                        for _, key in ipairs(root.CHAR_SHARED[var] or {}) do mine[key] = nil end
                        cdb.data[var] = mine
                        _G[var] = DeepCopy(_G[var])
                    end
                end
            end)
        end)
    end
end)

root.CombatText, root.FlagPlates = {}, {}

-- ---------------------------------------------------------------------------
-- addon restrictions: Forever says itself which one is on (Combat, Encounter,
-- ChallengeMode, PvPMatch, Map, Chat). HasRestrictions functions (SetRaidTarget,
-- PlaceBid ...) work while none of them is active; restricted values are secret.
-- root.Restricted() = any active, root.Restricted("PvPMatch") = that one.
function root.Restricted(kind)
    local ra = C_RestrictedActions
    local types = Enum and Enum.AddOnRestrictionType
    if not (ra and ra.IsAddOnRestrictionActive and types) then return InCombatLockdown() end
    if kind then
        local t = types[kind]
        return t ~= nil and ra.IsAddOnRestrictionActive(t) == true
    end
    for _, t in pairs(types) do
        if ra.IsAddOnRestrictionActive(t) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- slash commands: everything lives in the window. Only flagging the target
-- stays a command, so it works from a macro; /mu fish opens the fishing bar, /mu find the vendor search.

SLASH_MIROGAUTILITIES1 = "/mu"
SlashCmdList.MIROGAUTILITIES = function(msg)
    local command = strlower(strtrim(msg or ""))
    if command == "t" then
        if root.Stopped("FlagPlates") then
            Say("Flagged players is off. Turn it on in /mu > Home.")
        else
            root.FlagPlates.ToggleTarget()
        end
    elseif command == "find" and root.Find then
        root.Find.Toggle()
    elseif command == "fish" and root.Angler and root.Angler.ShowFishingBar then
        if root.Stopped("Angler") then
            Say("Fishing is off. Turn it on in /mu > Home.")
        else
            root.Angler.ShowFishingBar(true)
        end
    elseif root.ToggleHub then
        root.ToggleHub()
    end
end

-- ---------------------------------------------------------------------------
-- empty system lines: Forever sends some CHAT_MSG_SYSTEM events with an empty
-- text (seen after joining a guild), which show up as a bare timestamp.
-- Only lines that are exactly empty are dropped; secret texts pass untouched.

local issecret = issecretvalue or function() return false end
local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if addFilter then
    addFilter("CHAT_MSG_SYSTEM", function(_, _, msg, ...)
        if type(msg) == "string" and not issecret(msg) and not msg:find("%S") then return true end
        return false, msg, ...
    end)
end

