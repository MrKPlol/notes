-- Miroga Angler: the fishing bar, trimmed
-- Fishing: the fishing bar (cast with one click or a double right-click, the best lure on your pole, your
-- fishing gear on and your weapons back, a louder splash), the session and what the catch is worth, and
-- every fish you have caught. What bites where is in FishData.lua (Wowhead Forever).
-- /mu > Fishing turns all of it off - for players who use another fishing addon.
local _, root = ...
local ns = root.Angler
local C = ns.C
local GameTooltip = ns.Tooltip -- the same tooltip; our text in the chosen language

local FISHING_LINE = 356
local MAIN, OFF = 16, 17
local CAST_NAME = "MirogaUtilitiesFishCastButton"
local LURE_NAME = "MirogaUtilitiesFishLureButton"
local FOOD_NAME = "MirogaUtilitiesFishFoodButton"
local GEAR_NAME = "MirogaUtilitiesFishGearButton"
local CAST_BINDING = "CLICK " .. CAST_NAME .. ":LeftButton"
_G["BINDING_NAME_" .. CAST_BINDING] = "Angler: cast / catch"
local IDLE_END = 180     -- seconds after your last cast: done fishing (sound and loot settings back, session ended)
                         -- (1.9.6: was 30 - the sounds came and went with every fish)
local DOUBLE_CLICK = 0.45

local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local EquipByName = (C_Item and C_Item.EquipItemByName) or EquipItemByName
local function ItemCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and f(id) or 0
end
local function SpellName(id)
    if not id then return nil end
    return C_Spell.GetSpellName(id)
end
local function Combat() return InCombatLockdown and InCombatLockdown() end

local function On() return ns.settings and ns.settings.fishing ~= false end
local function Setting(key) return On() and ns.settings[key] ~= false end

---------------------------------------------------------------------------
-- Your Fishing: skill, the bonus of your gear and lure, the spell that casts
---------------------------------------------------------------------------
local info = {}      -- skill, max, bonus, spell (id or name), name
local function ReadFishing()
    wipe(info)
    if not (GetProfessions and GetProfessionInfo) then return info end
    for i = 1, 6 do
        local index = select(i, GetProfessions())
        if index then
            local name, icon, skill, max, abilities, offset, line, bonus = GetProfessionInfo(index)
            if line == FISHING_LINE or name == "Fishing" then
                info.skill, info.max, info.bonus, info.icon, info.name = skill or 0, max or 0, bonus or 0, icon, name
                -- the Fishing spell on its spellbook page; else the spell of the same name as the profession
                if offset and C_SpellBook and C_SpellBook.GetSpellBookItemInfo and Enum and Enum.SpellBookSpellBank then
                    for a = 1, math.max(1, abilities or 1) do
                        local ok, item = pcall(C_SpellBook.GetSpellBookItemInfo, offset + a, Enum.SpellBookSpellBank.Player)
                        if ok and type(item) == "table" and item.spellID and not item.isPassive then
                            info.spell, info.spellName = item.spellID, item.name
                            break
                        end
                    end
                end
                info.spellName = info.spellName or SpellName(info.spell) or name
                info.spell = info.spell or name
                break
            end
        end
    end
    return info
end
function ns.FishingSkill()
    if not info.skill then ReadFishing() end
    return info.skill, info.max, info.bonus
end

local function IsPole(item)
    if not item or not GetInstant then return false end
    local _, _, _, _, _, classID, subclassID = GetInstant(item)
    return classID == 2 and subclassID == 20
end
local function PoleOn() return IsPole(GetInventoryItemID and GetInventoryItemID("player", MAIN)) end
ns.FishingPoleOn = PoleOn

local function IsFishingSpell(spellID)
    if not spellID then return false end
    if spellID == info.spell then return true end
    local name = SpellName(spellID)
    return name ~= nil and (name == info.spellName or name == info.name)
end

-- the lure on your pole: seconds left (nil without one)
local function LureLeft()
    if not PoleOn() then return nil end
    local e = C_PaperDollInfo.GetTemporaryEnchantmentInfo(MAIN)
    if e then return math.max(0, math.floor((e.remainingTimeMs or 0) / 1000)) end
end

-- a lure's line in FishData.lua: { item, bonus, minutes, skill }
local function LureInfo(id)
    for _, l in ipairs(ns.FISH and ns.FISH.LURES or {}) do if l[1] == id then return l end end
end
ns.FishLureInfo = LureInfo
-- your lure (/mu > Fishing, or a click on it in Gear; 0: none chosen)
local function MyLure() return LureInfo(tonumber(ns.settings.fishLure) or 0) end
ns.FishMyLure = MyLure
-- the lure that goes on: yours while your bags have it and your skill allows it, else the strongest in your bags
-- for your skill: { item, bonus, minutes, skill }
local function BestLure()
    local skill = ns.FishingSkill() or 0
    local mine = MyLure()
    if mine and skill >= mine[4] and ItemCount(mine[1]) > 0 then return mine end
    for _, l in ipairs(ns.FISH and ns.FISH.LURES or {}) do
        if skill >= l[4] and ItemCount(l[1]) > 0 then return l end
    end
end
ns.BestLure = BestLure
ns.LureLeft = LureLeft

---------------------------------------------------------------------------
-- Saved: this character's session (kept over a /reload), and every catch on the account
---------------------------------------------------------------------------
local session
local function Store()
    ns.db.fishing = ns.db.fishing or {}
    local s = ns.db.fishing
    s.caught = s.caught or {}       -- [itemID] = { n, first (time), by (character) }
    s.sessions = s.sessions or {}   -- [charKey] = the session
    s.swap = s.swap or {}           -- [charKey] = { [slot] = item link } - what goes back on
    s.cvars = s.cvars or {}         -- [cvar] = { old, set } - while fishing
    s.need = s.need or {}           -- [zone name] = the Fishing the game asked for there
    s.zones = s.zones or {}         -- [zone name] = { casts, escapes } - yours
    -- every character's fishing together, since this was first recorded: the time you spent fishing (only
    -- while you fish), casts, catches, fish that got away, sessions, the seconds from cast to catch, the items
    s.life = s.life or {}
    local l = s.life
    l.since = l.since or time()
    for _, k in ipairs({ "seconds", "casts", "catches", "escapes", "sessions", "waits", "waitN" }) do l[k] = l[k] or 0 end
    l.gained = l.gained or {}
    return s
end
local function Life() return Store().life end

-- Fishing time: from one fishing moment (a cast, its end, a catch) to the next, when they're close enough to
-- be one stretch of fishing - a break longer than that isn't counted
local FISHING_GAP = 45
local lastBeat
local function Beat()
    local now = GetTime()
    if lastBeat and now - lastBeat <= FISHING_GAP then
        local d = now - lastBeat
        local l = Life()
        l.seconds = l.seconds + d
        if session then session.seconds = (session.seconds or 0) + d end
    end
    lastBeat = now
end
local function Swap() local s = Store(); s.swap[ns.charKey] = s.swap[ns.charKey] or {}; return s.swap[ns.charKey] end

local function NewSession()
    session = { start = time(), casts = 0, catches = 0, escapes = 0, gained = {}, skill0 = ns.FishingSkill(), seconds = 0,
        waits = 0, waitN = 0 }
    Store().sessions[ns.charKey] = session
    local l = Life()
    l.sessions = l.sessions + 1
end

local function EndSession(quiet)
    if not session then return end
    if not quiet and session.catches > 0 then
        local value = session.money or 0 -- (1.9.5: chests' money)
        for id, n in pairs(session.gained) do value = value + (ns.FishValue(id) or 0) * n end
        ns.Print(ns.ChatText(("Fishing done: %d catches worth %s in %s."):format(session.catches, ns.Money(value),
            ns.Duration(time() - session.start))))
    end
    session = nil
    Store().sessions[ns.charKey] = nil
end
-- 1.9.5 (a player's comment): a session lasts until you end it (End session) or take a long break - putting on a
-- weapon or a fight no longer ends it. The next cast after SESSION_BREAK starts a new one.
local SESSION_BREAK = 30 * 60
local function Session()
    if session and time() - (session.last or session.start or 0) > SESSION_BREAK then EndSession() end
    if not session then NewSession() end
    session.last = time()
    return session
end
function ns.EndFishSession()
    if not session then return end
    EndSession()
    if ns.FishModeOff and not (ns.FishCasting and ns.FishCasting()) then ns.FishModeOff() end -- (1.9.6: your own sounds back now)
    if ns.RefreshFishingBar then ns.RefreshFishingBar() end
end

-- what one is worth: the auction house, else what a vendor pays
function ns.FishValue(id)
    local p = ns.Price and ns.Price(id)
    if p and p > 0 then return p end
    local sell = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(id))
    if not sell and GetItemInfo then sell = select(11, GetItemInfo(id)) end
    return sell or 0
end

---------------------------------------------------------------------------
-- While you fish: louder splash, auto loot, the interact key for the bobber - each one back as it was
-- afterwards (unless you changed it yourself meanwhile). Kept in the saved data, so a crash puts them back
-- at the next login.
---------------------------------------------------------------------------
local function GetCV(k) return C_CVar.GetCVar(k) end
local function SetCV(k, v) return pcall(C_CVar.SetCVar, k, v) end
local function Same(a, b)
    if a == b then return true end
    local x, y = tonumber(a), tonumber(b)
    return x ~= nil and y ~= nil and math.abs(x - y) < 0.001
end

local modeOn = false
local LootFlow = { offPending = false, offAtLineIn = false, lootOpen = false, lootTold = false } -- one local (the file is at the 200-locals limit): a ModeOff a fight put off, the bar closed with the line out, the loot window
local barKey -- your fishing key on the bar ("SPACE") while it's on (below, with the bar)
-- a volume of /mu > Fishing as the game wants it: "0" to "1"
local function Vol(key, default)
    local v = tonumber(ns.settings and ns.settings[key])
    if not v then v = default end
    v = math.max(0, math.min(1, v))
    return ("%g"):format(math.floor(v * 100 + 0.5) / 100) -- ("1", "0.35", "0")
end
local function Wanted()
    local want = {}
    if Setting("fishSound") then
        -- the splash loud: all sound on, the game's volume and its effects as /mu > Fishing has them (at full
        -- at first); the music and ambience at theirs (off at first), voices and the "I can't do that" speech quiet
        want.Sound_EnableAllSound = "1"
        want.Sound_EnableSFX = "1"
        want.Sound_MasterVolume = Vol("fishVolMaster", 1)
        -- (right-click on Loud) +25/+50/+100 %: your own main volume raised by that much instead of the slider
        local boost = tonumber(ns.settings.fishBoost) or 0
        if boost > 0 then
            local e = Store().cvars.Sound_MasterVolume
            local base = tonumber(e and e.old or GetCV("Sound_MasterVolume")) or 1
            want.Sound_MasterVolume = ("%g"):format(math.floor(math.min(1, base * (1 + boost / 100)) * 100 + 0.5) / 100)
        end
        want.Sound_SFXVolume = Vol("fishVolSFX", 1)
        local music, ambience = Vol("fishVolMusic", 0), Vol("fishVolAmbience", 0)
        if music == "0" then want.Sound_EnableMusic = "0"
        else want.Sound_EnableMusic = "1"; want.Sound_MusicVolume = music end
        if ambience == "0" then want.Sound_EnableAmbience = "0"
        else want.Sound_EnableAmbience = "1"; want.Sound_AmbienceVolume = ambience end
        want.Sound_EnableDialog = "0"
        want.Sound_EnableErrorSpeech = "0"
        if Setting("fishSoundBG") then want.Sound_EnableSoundWhenGameIsInBG = "1" end
    end
    if Setting("fishAutoLoot") then want.autoLootDefault = "1" end
    local catchKey = (GetBindingKey and GetBindingKey(CAST_BINDING)) or barKey or (ns.FishKey and ns.FishKey())
    local mark = Setting("fishMarker")
    -- our mark sits on the nameplate the game gives the bobber once it's the thing your interact key reaches
    if mark then want.SoftTargetIconGameObject = "1" end
    if (Setting("fishInteract") and catchKey) or mark then
        want.softTargetInteract = "3" -- the interact key reaches the bobber (keyboard and mouse too)
        -- ...all around you and as far as a cast lands (only ever raised: a wider one of yours stays)
        local saved = Store().cvars
        if saved.SoftTargetInteractArc or (tonumber(GetCV("SoftTargetInteractArc")) or 2) < 2 then
            want.SoftTargetInteractArc = "2"
        end
        if saved.SoftTargetInteractRange or (tonumber(GetCV("SoftTargetInteractRange")) or 30) < 30 then
            want.SoftTargetInteractRange = "30"
        end
    end
    return want
end

-- (player willho01: "after fishing my interact key is off") force = at logout, a fight or not (the game
-- saves the settings right after); fresh = at login, only what was saved in the last hours goes back - an old
-- leftover (no time, or older) is let go as it is, never put over a setting you have made since
local function Restore(only, force, fresh)
    if Combat() and not force then return false end
    local saved = Store().cvars
    local now = time and time() or 0
    for k, e in pairs(saved) do
        if not only or only[k] then
            -- put back only what is still our setting (you may have changed it since)
            local old = fresh and not (type(e.at) == "number" and now - e.at >= 0 and now - e.at < fresh)
            local put = true -- kept for the next try when the game refused it: your value is never lost
            if not old and Same(GetCV(k), e.set) then
                local ok, res = SetCV(k, e.old)
                put = ok and res ~= false --
            end
            if put then saved[k] = nil end --
        end
    end
    return true
end

local function ModeOn()
    if Combat() then return end
    local saved = Store().cvars
    local want = Wanted()
    for k, v in pairs(want) do
        local cur = GetCV(k)
        local e = saved[k]
        if cur ~= nil and not e and not Same(cur, v) then
            saved[k] = { old = cur, set = v, at = time and time() or nil }
            SetCV(k, v)
        elseif e and not Same(e.set, v) and Same(cur, e.set) then
            -- (a slider moved while you fish: the new value now - your own still comes back afterwards)
            e.set = v
            SetCV(k, v)
        end
    end
    -- a setting turned off while fishing: back now
    local drop = {}
    for k in pairs(saved) do if want[k] == nil then drop[k] = true end end
    if next(drop) then Restore(drop) end
    modeOn = true
    LootFlow.offPending = false --
end

local function ModeOff()
    if Restore() then modeOn = false; LootFlow.offPending = false --
    else LootFlow.offPending = true end -- refused in a fight: back the moment it ends (PLAYER_REGEN_ENABLED)
end
ns.FishModeOff = ModeOff
-- (/mu > Fishing: a slider moved while you fish - the new mix now)
function ns.FishModeAgain() if modeOn then ModeOn() end end

---------------------------------------------------------------------------
-- The buttons the game lets cast: the Fishing button (also your fishing key) and the lure button.
-- Secure: they can't change in combat - anything to change waits for the fight to end.
---------------------------------------------------------------------------
local cast, barCast, lure, bar   -- cast: the key's button (always there, unseen); barCast: the bar's
local afterCombat = {}
local function Later(key, fn) afterCombat[key] = fn end

local function UpdateCast()
    if not (cast or barCast) then return end
    if Combat() then return Later("cast", UpdateCast) end
    ReadFishing()
    -- "/cast Fishing" by the profession's own name (in the game's language): on Forever the spell on the
    -- profession's spellbook page opens the Fishing window instead of casting
    local text = (On() and info.name) and ("/cast " .. info.name) or nil
    -- (/mu > Fishing) a pole without a lure: the lure goes on first, the next press casts
    if text and Setting("fishAutoLure") and PoleOn() and not LureLeft() then
        local l = BestLure()
        if l then text = ("/use item:%d\n/use %d"):format(l[1], MAIN) end
    end
    for _, b in pairs({ cast or false, barCast or false }) do
        if b then
            b:SetAttribute("spell", nil)
            b:SetAttribute("type", text and "macro" or nil)
            b:SetAttribute("macrotext", text)
        end
    end
end

local lureMacro
local function UpdateLure()
    if not lure then return end
    if Combat() then return Later("lure", UpdateLure) end
    local l = BestLure()
    local text = l and ("/use item:%d\n/use %d"):format(l[1], MAIN) or nil
    if text ~= lureMacro then
        lureMacro = text
        lure:SetAttribute("type", text and "macro" or nil)
        lure:SetAttribute("macrotext", text)
    end
end
-- fishing food - the strongest in your bags for your level: { item, + Fishing, level, name }
local food, foodMacro
local function BestFood(any)
    local level = UnitLevel and UnitLevel("player") or 60
    -- your food (right-click on Food) while your bags have it and your level allows it
    local pick = tonumber(ns.settings and ns.settings.fishFood) or 0
    for _, l in ipairs(ns.FISH and ns.FISH.FOODS or {}) do
        if l[1] == pick and level >= l[3] and ItemCount(l[1]) > 0 then return l end
    end
    for _, l in ipairs(ns.FISH and ns.FISH.FOODS or {}) do
        if level >= l[3] and (any or ItemCount(l[1]) > 0) then return l end
    end
end
ns.BestFishFood = BestFood
-- Well Fed with + Fishing: seconds left (nil without it)
local function FedLeft()
    local id = ns.FISH and ns.FISH.WELL_FED
    if not id then return nil end
    local exp
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    -- an aura's time can be a secret: checked before "or"
    if ok and type(a) == "table" and not ns.AnySecret(a.expirationTime) then exp = a.expirationTime or 0 end
    if (ns.AnySecret and ns.AnySecret(exp)) or type(exp) ~= "number" then return nil end --
    if exp == 0 then return 900 end
    return math.max(0, math.floor(exp - GetTime()))
end
ns.FishFedLeft = FedLeft
local function UpdateFood()
    if not food then return end
    if Combat() then return Later("food", UpdateFood) end
    local l = BestFood()
    local text = l and ("/use item:%d"):format(l[1]) or nil
    if text ~= foodMacro then
        foodMacro = text
        food:SetAttribute("type", text and "macro" or nil)
        food:SetAttribute("macrotext", text)
    end
end

-- the lures you can pick: in your bags, best first, { item, bonus, minutes, skill, usable }
function ns.FishLureChoices()
    local skill, out = ns.FishingSkill() or 0, {}
    for _, l in ipairs(ns.FISH and ns.FISH.LURES or {}) do
        if ItemCount(l[1]) > 0 then out[#out + 1] = { l[1], l[2], l[3], l[4], skill >= l[4] } end
    end
    return out
end
-- the lure button's right-click menu: Strongest, then each lure in your bags
function ns.FishLureMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local function Is(id) return (tonumber(ns.settings.fishLure) or 0) == id end
    MenuUtil.CreateContextMenu(owner, function(_, menu)
        menu:CreateTitle("Lure")
        menu:CreateRadio("Strongest in bags", function() return Is(0) end, function() ns.SetFishLure(0) end)
        for _, l in ipairs(ns.FishLureChoices()) do
            local text = ("%s  +%d  (%d)"):format(ns.ItemName(l[1]) or ("item " .. l[1]), l[2], ItemCount(l[1]))
            if not l[5] then text = text .. ("  |cffff5555needs %d|r"):format(l[4]) end
            ns.FishMenuItem(menu, l[1], text, function() return Is(l[1]) end, function() ns.SetFishLure(l[1]) end, l[5])
        end
    end)
end

-- a menu line with the item's picture, its tooltip on hover; off when you can't use it yet
function ns.FishMenuItem(menu, id, text, isSel, pick, usable)
    local line = ("|T%s:22:22|t %s"):format(ns.ItemIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark", text)
    local r = menu:CreateRadio(line, isSel, pick)
    if not usable then r:SetEnabled(false) end
    if r.SetOnEnter then
        r:SetOnEnter(function(frame)
            GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(id)
            GameTooltip:Show()
        end)
        r:SetOnLeave(function() GameTooltip:Hide() end)
    end
    return r
end
-- the Food button's right-click menu: only fishing food (FishData FOODS) in your bags
function ns.FishFoodChoices()
    local level, out = UnitLevel and UnitLevel("player") or 60, {}
    for _, l in ipairs(ns.FISH and ns.FISH.FOODS or {}) do
        if ItemCount(l[1]) > 0 then out[#out + 1] = { l[1], l[2], l[3], l[4], level >= l[3] } end
    end
    return out
end
function ns.FishFoodMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local function Is(id) return (tonumber(ns.settings.fishFood) or 0) == id end
    local function Pick(id) ns.settings.fishFood = id; UpdateFood(); ns.Fire("FISHING_SETTINGS") end
    MenuUtil.CreateContextMenu(owner, function(_, menu)
        menu:CreateTitle("Fishing food")
        menu:CreateRadio("Strongest in bags", function() return Is(0) end, function() Pick(0) end)
        local list = ns.FishFoodChoices()
        for _, l in ipairs(list) do
            local text = ("%s  +%d  (%d)"):format(ns.ItemName(l[1]) or l[4], l[2], ItemCount(l[1]))
            if not l[5] then text = text .. ("  |cffff5555level %d|r"):format(l[3]) end
            ns.FishMenuItem(menu, l[1], text, function() return Is(l[1]) end, function() Pick(l[1]) end, l[5])
        end
        if #list == 0 then menu:CreateTitle("No fishing food in your bags") end
    end)
end

-- the Loud button's right-click menu: how much louder (0: the /mu > Fishing sliders); picking turns Loud on
function ns.FishBoostMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local function Is(p) return (tonumber(ns.settings.fishBoost) or 0) == p end
    local function Pick(p)
        ns.settings.fishBoost = p
        ns.settings.fishSound = true
        ns.FishModeAgain()
        ns.Fire("FISHING_SETTINGS")
    end
    MenuUtil.CreateContextMenu(owner, function(_, menu)
        menu:CreateTitle("Louder by")
        for _, p in ipairs({ 25, 50, 75, 100 }) do
            menu:CreateRadio("+" .. p .. " %", function() return Is(p) end, function() Pick(p) end)
        end
        menu:CreateRadio("No extra (full volume)", function() return Is(0) end, function() Pick(0) end)
    end)
end

-- choose your lure (0 or nil: the strongest you have); the lure button and your fishing key follow at once
function ns.SetFishLure(id)
    ns.settings.fishLure = tonumber(id) or 0
    UpdateLure()
    if Setting("fishAutoLure") then UpdateCast() end
    ns.Fire("FISHING_SETTINGS")
end

-- your fishing key (/mu > Fishing) clicks this button while the bar is open, and so does a double
-- right-click. It is there even with the bar closed: one pixel, unseen, never in the way of the mouse.
local MakeCast -- (below, with the double right-click it serves)

---------------------------------------------------------------------------
-- Double right-click to cast: after a quick right-click on open ground (not a drag, not on anything you
-- could talk to or loot), a second right-click within a moment clicks the Fishing button. Only with a
-- pole in your hands, out of combat, and never while your line is out.
---------------------------------------------------------------------------
local easyOwner = CreateFrame("Frame")
local interactOwner = CreateFrame("Frame")
local armed, armToken, pressed = false, nil, false
local fishing, lastCastEnd, lastLoot = false, 0, 0
function ns.FishCasting() return fishing end
local reminded = 0 -- the cast reminders since your line came in (/mu > Fishing)
-- a second right-click held longer than this is turning the camera, not a double-click
local HOLD = 0.25
local looked, lookToken, holdToken, disarmWait = false, nil, nil, false

-- The right mouse button changes only while it's up: a release must reach what its press reached - the game's
-- own camera turn started on the press would otherwise never end (the button "stays held").
local function RightHeld()
    if not IsMouseButtonDown then return false end
    local ok, down = pcall(IsMouseButtonDown, "RightButton")
    return ok and down == true
end

-- the camera turn we start for a held second right-click (its press came to us, not to the game): it ends
-- with the right button's release
local function EndLook()
    if not looked or RightHeld() then return end
    looked, lookToken = false, nil
    if MouselookStop and (not IsMouselooking or IsMouselooking()) then MouselookStop() end
end
local lookWatch = CreateFrame and CreateFrame("Frame")
if lookWatch then
    lookWatch:SetScript("OnEvent", function(self, _, button)
        if button ~= "RightButton" then return end
        self:UnregisterAllEvents()
        if lookToken == self.token then EndLook() end
    end)
end
local function StartLook()
    if looked or not MouselookStart or (IsMouselooking and IsMouselooking()) then return end
    looked = true
    MouselookStart()
    local token = {}
    lookToken = token
    -- the right button's release ends it: GLOBAL_MOUSE_UP, registered only while looking; a slow look
    -- stays as a safety net (should the event not come while the mouse is captured)
    local every = 0.1
    if lookWatch and pcall(lookWatch.RegisterEvent, lookWatch, "GLOBAL_MOUSE_UP") then
        lookWatch.token, every = token, 0.5
    end
    local function Watch()
        if lookToken ~= token then return end
        if RightHeld() then return C_Timer.After(every, Watch) end
        if lookWatch then lookWatch:UnregisterAllEvents() end
        EndLook()
    end
    C_Timer.After(0.1, Watch)
end

local function Disarm()
    if not armed then return end
    if Combat() then return Later("disarm", Disarm) end
    if RightHeld() then
        -- (held: once it's let go)
        if not disarmWait then
            disarmWait = true
            C_Timer.After(0.1, function() disarmWait = false; Disarm() end)
        end
        return
    end
    ClearOverrideBindings(easyOwner)
    armed, pressed, holdToken = false, false, nil
end

local function OverWorldThing()
    if UnitExists and UnitExists("mouseover") then return true end
    local tip = _G.GameTooltip
    return tip and tip:IsShown() and tip:GetOwner() == UIParent
end

local function EasyReady()
    return Setting("fishEasyCast") and cast ~= nil and cast:GetAttribute("type") == "macro" and PoleOn()
        and not Combat() and not fishing and not (IsMounted and IsMounted())
        and not (SpellIsTargeting and SpellIsTargeting())
        and not (UnitCastingInfo and UnitCastingInfo("player")) and not (UnitChannelInfo and UnitChannelInfo("player"))
        and not (LootFrame and LootFrame:IsShown()) and not OverWorldThing()
end

local function Arm()
    if armed or Combat() or RightHeld() then return end
    SetOverrideBindingClick(easyOwner, true, "BUTTON2", CAST_NAME, "LeftButton")
    armed, pressed, holdToken = true, false, nil
    local token = {}
    armToken = token
    -- (the second click still held then: Disarm waits for its release)
    C_Timer.After(DOUBLE_CLICK, function() if armToken == token then Disarm() end end)
end

-- Our cast buttons act when the key (or mouse button) is let go, never on the press: the key changes to "catch"
-- once the line is out, and it must not change while it's still held down - the button would never get its
-- release and the game would treat it as held ("stuck"). A release that comes without its own press (the key
-- was pressed while it was something else) does nothing.
-- (player GamingExports: the quest fish of Nat Pagle, Angler Extreme stayed in the loot window and the next
-- cast closed it - the fish was lost) a catch still in the loot window: Auto loot while fishing takes every slot, quest
-- items too, and our buttons never cast over it (a cast closes the window) - the window stays open for you
-- LootFlow.lootOpen, LootFlow.lootTold: the loot window open, its line said once
function LootFlow.LootLeft() -- the catch's slots still in the loot window
    if not LootFlow.lootOpen or not (IsFishingLoot and IsFishingLoot()) then return 0 end
    local n, left = (GetNumLootItems and GetNumLootItems()) or 0, 0
    for slot = 1, n do
        local has
        if LootSlotHasItem then
            local ok, v = pcall(LootSlotHasItem, slot)
            has = ok and not (ns.AnySecret and ns.AnySecret(v)) and v == true
        else
            local ok, link = pcall(GetLootSlotLink, slot)
            has = ok and link ~= nil
        end
        if has then left = left + 1 end
    end
    return left
end
function LootFlow.LootRest() -- every slot still there, quest items too (a bind-on-pickup question: yours)
    if not (LootSlot and Setting("fishAutoLoot")) or LootFlow.LootLeft() == 0 then return end
    for slot = (GetNumLootItems and GetNumLootItems() or 0), 1, -1 do
        local ok, has = true, true
        if LootSlotHasItem then ok, has = pcall(LootSlotHasItem, slot) end
        if ok and has == true then pcall(LootSlot, slot) end
    end
end
function LootFlow.OnLootWindow() --
    LootFlow.lootOpen = true
    if not (IsFishingLoot and IsFishingLoot()) then return end
    LootFlow.lootTold = false
    -- (the game's own auto loot first; what it left a moment later)
    C_Timer.After(0.2, LootFlow.LootRest)
    C_Timer.After(0.8, LootFlow.LootRest)
end
ns.On("LOOT_READY", LootFlow.OnLootWindow) --
ns.On("LOOT_OPENED", LootFlow.OnLootWindow) --
ns.On("LOOT_CLOSED", function() LootFlow.lootOpen = false end) --
ns.FishLootLeft = LootFlow.LootLeft -- (for the tests)

local function ReleaseOnly(b)
    b:SetAttribute("useOnKeyDown", false)
    b:HookScript("PreClick", function(self, _, down)
        if down then self.pressAt = GetTime() return end
        -- a catch still in the loot window: this press loots it instead of casting (a cast would close it)
        if not Combat() and LootFlow.LootLeft() > 0 then
            self.skipType = self:GetAttribute("type")
            self.skipType1 = self:GetAttribute("type1")
            self:SetAttribute("type", nil)
            self:SetAttribute("type1", nil)
            self.skipped = true
            self.pressAt = nil
            LootFlow.LootRest()
            if not LootFlow.lootTold and LootFlow.LootLeft() > 0 then
                LootFlow.lootTold = true
                ns.Print(ns.ChatText("Your catch is still in the loot window - take it, then cast again."))
            end
            return
        end
        if not self.pressAt and not Combat() then
            self.skipType = self:GetAttribute("type")
            self.skipType1 = self:GetAttribute("type1")
            self:SetAttribute("type", nil)
            self:SetAttribute("type1", nil)
            self.skipped = true
        end
        self.pressAt = nil
    end)
    b:HookScript("PostClick", function(self, _, down)
        if down or not self.skipped then return end
        self.skipped = false
        if Combat() then return end
        self:SetAttribute("type", self.skipType)
        self:SetAttribute("type1", self.skipType1)
    end)
end

MakeCast = function()
    if cast then return cast end
    cast = CreateFrame("Button", CAST_NAME, UIParent, "SecureActionButtonTemplate")
    cast:SetSize(1, 1)
    cast:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    cast:SetAlpha(0)
    cast:EnableMouse(false)
    cast:RegisterForClicks("AnyUp", "AnyDown")
    ReleaseOnly(cast)
    -- a double right-click's binding goes once its click is done (the release casts and ends it). A second
    -- right-click held down is the camera, as always: it turns, and its release casts nothing.
    cast:HookScript("PostClick", function(self, _, down)
        if not armed then return end
        if down then
            pressed = true
            local press = {}
            holdToken = press
            C_Timer.After(HOLD, function()
                if holdToken ~= press or not pressed or not RightHeld() then return end
                self.pressAt = nil -- (its release: skipped)
                StartLook()
            end)
        else
            pressed, holdToken = false, nil
            EndLook()
            C_Timer.After(0, Disarm)
        end
    end)
    UpdateCast()
    return cast
end

local rDown, rx, ry
local function HookWorld()
    if not (WorldFrame and WorldFrame.HookScript) then return end
    WorldFrame:HookScript("OnMouseDown", function(_, button)
        if button == "RightButton" then rDown = GetTime(); rx, ry = GetCursorPosition()
        elseif armed and not pressed then Disarm() end -- (another click in between: no double-click)
    end)
    WorldFrame:HookScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" or not rDown then return end
        local quick = GetTime() - rDown < 0.35
        local x, y = GetCursorPosition()
        rDown = nil
        if quick and math.abs(x - rx) + math.abs(y - ry) < 12 and not armed and EasyReady() then
            -- not now: this release still has to reach the game (its press started the game's camera turn);
            -- the right button becomes ours the moment after, once it's really up
            C_Timer.After(0, function() if not armed and EasyReady() then Arm() end end)
        end
    end)
end

-- while your line is out, your fishing key catches: it is the game's interact key until the line comes in
local interacting = false
local interactKeys = {}
-- a key still held down ("CTRL-SPACE": its SPACE; a mouse button "BUTTON4": the mouse's Button4)
local MOUSE = { BUTTON1 = "LeftButton", BUTTON2 = "RightButton", BUTTON3 = "MiddleButton", BUTTON4 = "Button4", BUTTON5 = "Button5" }
local function Held(base)
    if MOUSE[base] then
        if not IsMouseButtonDown then return false end
        local ok, down = pcall(IsMouseButtonDown, MOUSE[base])
        return ok and down == true
    end
    if not IsKeyDown then return false end
    local ok, down = pcall(IsKeyDown, base)
    return ok and down == true
end
local function KeysHeld()
    for _, k in ipairs(interactKeys) do
        local base = tostring(k):match("([^%-]+)$")
        if base and Held(base) then return true end
    end
    return false
end
-- Until your bobber has landed - the game has it as the thing your interact key reaches - the key does
-- nothing: an early press can't talk to someone standing near or cast again. A bobber the game won't name
-- (hidden, or another one) gets the key after a moment anyway.
local WAIT_NAME = "MirogaUtilitiesFishWaitButton"
local BOBBER = "35591"   -- the Fishing Bobber (a game object)
local LAND = 1.5         -- seconds after the line goes out, at most
local castAt, interactToken = 0, nil
local waitButton = CreateFrame("Button", WAIT_NAME, UIParent)
waitButton:SetSize(1, 1)
waitButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
waitButton:SetAlpha(0)
waitButton:EnableMouse(false)
waitButton:RegisterForClicks("AnyUp", "AnyDown")
local function BobberReady()
    if not UnitGUID then return false end
    local ok, guid = pcall(UnitGUID, "softinteract")
    if not ok or ns.AnySecret(guid) or type(guid) ~= "string" then return false end
    return guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") == BOBBER
end
local function InteractOn()
    if interacting == true or not fishing or not Setting("fishInteract") then return end
    if Combat() then return Later("interactOn", InteractOn) end
    local k1, k2
    if GetBindingKey then k1, k2 = GetBindingKey(CAST_BINDING) end
    wipe(interactKeys)
    -- your fishing key catches whenever the line is out - the bar open or not (a jump would only break the cast)
    local fk = not ns.keysPaused and (barKey or (ns.FishKey and ns.FishKey())) or nil
    -- and the controller's catch key (/mu > Fishing): it catches, never casts
    local ck = ns.FishCatchKey and ns.FishCatchKey()
    for _, k in ipairs({ k1 or false, k2 or false, fk or false, ck or false }) do
        local seen = false
        for _, x in ipairs(interactKeys) do if x == k then seen = true end end
        if k and not seen then interactKeys[#interactKeys + 1] = k end
    end
    if #interactKeys == 0 then return end
    local token = {}
    interactToken = token
    local function Step()
        if interactToken ~= token or not fishing or interacting == true then return end
        if Combat() then return Later("interactOn", InteractOn) end
        -- (never while one of the keys is held down: its release must reach what it was pressed on)
        if not KeysHeld() then
            if BobberReady() or GetTime() - castAt >= LAND then
                for _, k in ipairs(interactKeys) do SetOverrideBinding(interactOwner, true, k, "INTERACTTARGET") end
                interacting = true
                return
            elseif interacting ~= "wait" then
                for _, k in ipairs(interactKeys) do SetOverrideBindingClick(interactOwner, true, k, WAIT_NAME, "LeftButton") end
                interacting = "wait"
            end
        end
        C_Timer.After(0.1, Step)
    end
    Step()
end
-- back to casting - once the key that caught is let go (its release must reach the binding it was pressed on)
local function InteractOff(waited)
    if waited and fishing then return end -- (a new line went out meanwhile: the key stays)
    interactToken = nil
    if not interacting then return end
    if Combat() then return Later("interact", InteractOff) end
    waited = waited or 0
    if KeysHeld() and waited < 5 then
        return C_Timer.After(0.1, function() InteractOff(waited + 0.1) end)
    end
    ClearOverrideBindings(interactOwner)
    interacting = false
end

---------------------------------------------------------------------------
-- Our mark on your bobber, so you can tell it from anyone else's: a gold ring above it, bobbing.
-- The game gives your bobber a nameplate once it's the thing your interact key reaches (SoftTargetIconGameObject,
-- set while you fish); the mark sits on that nameplate and follows it. Just a picture: nothing to click.
---------------------------------------------------------------------------
local MARK_NAME = "MirogaUtilitiesFishMark"
local markFrame, markToken
local function BobberPlate()
    if not C_NamePlate then return nil end
    if C_NamePlate.GetNamePlateForUnit then
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "softinteract")
        if ok and type(plate) == "table" then return plate end
    end
    -- (or the nameplate whose unit is the thing your interact key reaches)
    if not (C_NamePlate.GetNamePlates and UnitIsUnit) then return nil end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return nil end
    for _, plate in ipairs(plates) do
        local unit = plate.GetUnit and plate:GetUnit() or plate.unitToken
        if type(unit) == "string" then
            local ok2, same = pcall(UnitIsUnit, unit, "softinteract")
            if ok2 and not ns.AnySecret(same) and same == true then return plate end
        end
    end
    return nil
end
local function MakeMark()
    if markFrame then return markFrame end
    local f = CreateFrame("Frame", MARK_NAME, UIParent)
    f:SetSize(34, 46)
    f:SetFrameStrata("LOW")
    f:EnableMouse(false)
    f:Hide()
    -- a soft gold light behind a gold coin (rim, dark face, the fishing icon), and a pointer down to the bobber
    local glow = f:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(ns.MEDIA .. "soft")
    glow:SetSize(72, 72)
    glow:SetPoint("CENTER", f, "TOP", 0, -17)
    glow:SetVertexColor(1, 0.7, 0.2)
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    glow:SetAlpha(0.55)
    local rim = f:CreateTexture(nil, "BORDER")
    rim:SetTexture(ns.MEDIA .. "round")
    rim:SetSize(32, 32)
    rim:SetPoint("CENTER", f, "TOP", 0, -17)
    rim:SetVertexColor(0.96, 0.75, 0.27)
    local face = f:CreateTexture(nil, "ARTWORK", nil, 0)
    face:SetTexture(ns.MEDIA .. "round")
    face:SetSize(27, 27)
    face:SetPoint("CENTER", rim, "CENTER")
    face:SetVertexColor(0.11, 0.08, 0.04)
    local logo = f:CreateTexture(nil, "ARTWORK", nil, 1)
    logo:SetSize(25, 25)
    logo:SetTexture("Interface\\Icons\\Trade_Fishing")
    logo:SetPoint("CENTER", rim, "CENTER")
    if f.CreateMaskTexture then
        local mask = f:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(logo)
        logo:AddMaskTexture(mask)
    end
    local arrow = f:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(16, 16)
    arrow:SetTexture(ns.MEDIA .. "chevdown")
    arrow:SetVertexColor(1, 0.82, 0.3)
    arrow:SetPoint("TOP", rim, "BOTTOM", 0, 2)
    -- a gentle bob
    local ag = f.CreateAnimationGroup and f:CreateAnimationGroup()
    if ag and ag.CreateAnimation then
        local up = ag:CreateAnimation("Translation")
        if up then
            up:SetOffset(0, 5)
            up:SetDuration(0.7)
            if up.SetSmoothing then up:SetSmoothing("IN_OUT") end
        end
        if ag.SetLooping then ag:SetLooping("BOUNCE") end
        f.bob = ag
    end
    markFrame = f
    return f
end
-- the game's own little interact icon on the bobber's nameplate: out of sight while our mark is there (and back
-- after) - one mark, not two
local function GameIcon(plate)
    local ok, icon = pcall(function()
        local uf = plate and plate.UnitFrame
        return uf and uf.SoftTargetFrame
    end)
    if ok and type(icon) == "table" and icon.SetAlpha then return icon end
end
local function GameIconBack()
    local f = markFrame
    if f and f.gameIcon then
        pcall(f.gameIcon.SetAlpha, f.gameIcon, 1)
        f.gameIcon = nil
    end
end
local function HideMark()
    GameIconBack()
    if not markFrame or not markFrame:IsShown() then return end
    markFrame:Hide()
    markFrame:ClearAllPoints()
    if markFrame.bob and markFrame.bob.Stop then markFrame.bob:Stop() end
end
-- (shown only while your line is out and the game has your bobber)
local function UpdateMark()
    if not (fishing and Setting("fishMarker") and BobberReady()) then return HideMark() end
    local plate = BobberPlate()
    if not plate then return HideMark() end
    local f = MakeMark()
    if f.plate ~= plate or not f:IsShown() then
        GameIconBack()
        local icon = GameIcon(plate)
        if icon and pcall(icon.SetAlpha, icon, 0) then f.gameIcon = icon end
        f:ClearAllPoints()
        -- (where the game's icon was, when it's out of sight; above it otherwise)
        if not pcall(f.SetPoint, f, "BOTTOM", plate, "TOP", 0, f.gameIcon and 4 or 22) then return HideMark() end
        f.plate = plate
    end
    if not f:IsShown() then
        f:Show()
        if f.bob and f.bob.Play then f.bob:Play() end
    end
end
-- the soft target and nameplate events say when the bobber is ready and its plate comes and goes;
-- one more look when the line has surely landed (no polling while it is out)
local function WatchMark()
    local token = {}
    markToken = token
    UpdateMark()
    C_Timer.After(LAND + 0.1, function() if markToken == token then UpdateMark() end end)
end
ns.On("PLAYER_SOFT_INTERACT_CHANGED", function() UpdateMark() end)
ns.On("NAME_PLATE_UNIT_ADDED", function() UpdateMark() end)
ns.On("NAME_PLATE_UNIT_REMOVED", function() UpdateMark() end)

---------------------------------------------------------------------------
-- Your fishing gear: the best pole in your bags (and fishing hat, boots...) on; your weapons and the rest
-- back. A pole you put on yourself remembers what you held, so "Weapons" brings it back too. In combat
-- only weapons can change: the rest follows when the fight ends.
---------------------------------------------------------------------------
local recent = {}      -- [slot] = { link, at } - what just left a slot
local held = {}        -- [slot] = link now
local function Link(slot) return GetInventoryItemLink and GetInventoryItemLink("player", slot) end

local function BagItems()
    local out = {}
    local num = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local link = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    if not (num and link) then return out end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, num(bag) or 0 do
            local l = link(bag, slot)
            if l then out[#out + 1] = l end
        end
    end
    return out
end

local function FreeSlots()
    local free = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if not free then return 99 end
    local n = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do n = n + (free(bag) or 0) end
    return n
end

local function IDOf(link) return link and tonumber(tostring(link):match("item:(%d+)")) end

-- Your own sets (/mu > Fishing): what you wear to fish, and what you wear to fight - your weapons, head, hands
-- and feet (what fishing changes). { [slot] = link, or false: nothing there }, for each character.
local SET_SLOTS = { MAIN, OFF, 1, 10, 8 }
ns.FISH_SET_SLOTS = SET_SLOTS
local function Sets()
    local s = Store()
    s.sets = s.sets or {}
    s.sets[ns.charKey] = s.sets[ns.charKey] or {}
    return s.sets[ns.charKey]
end
local function MySet(kind) local set = Sets()[kind]; return (set and next(set)) and set or nil end
ns.FishSet = MySet
local fought = false -- a fight came while you held your pole: your combat weapons went on

-- what fishing gear would go on now: { [slot] = link } (empty: you wear your best already)
local function GearPlan()
    local skill = ns.FishingSkill() or 0
    local F = ns.FISH or {}
    local plan = {}
    local level = UnitLevel and UnitLevel("player") or 60
    -- your fishing set: what of it isn't on yet (and is in your bags)
    local mine = MySet("fishing")
    if mine then
        for _, slot in ipairs(SET_SLOTS) do
            local l = mine[slot]
            if l and IDOf(Link(slot)) ~= IDOf(l) and ItemCount(IDOf(l)) > 0 then plan[slot] = l end
        end
        return plan
    end
    -- POLES[id] = { + Fishing, Fishing needed, level needed } (FishData.lua)
    local function Bonus(id) local p = F.POLES and F.POLES[id]; return p and p[1] or 0 end
    local function Usable(id) local p = F.POLES and F.POLES[id]; return not p or (skill >= (p[2] or 0) and level >= (p[3] or 0)) end
    local curPole = GetInventoryItemID("player", MAIN)
    local best = IsPole(curPole) and curPole or nil
    local bestLink
    for _, l in ipairs(BagItems()) do
        local id = IDOf(l)
        if IsPole(id) and Usable(id) and (not best or Bonus(id) > Bonus(best)) then best, bestLink = id, l end
    end
    if bestLink then plan[MAIN] = bestLink end
    -- GEAR[id] = { slot, + Fishing, Fishing needed, level needed }
    for _, l in ipairs(BagItems()) do
        local id = IDOf(l)
        local g = id and F.GEAR and F.GEAR[id]
        if g and skill >= (g[3] or 0) and level >= (g[4] or 0) then
            local slot = g[1]
            local wearing = GetInventoryItemID("player", slot)
            local have = wearing and F.GEAR[wearing]
            if not have or (have[2] or 0) < (g[2] or 0) then plan[slot] = l end
        end
    end
    return plan
end

local function InFishingGear() return PoleOn() and (next(Swap()) ~= nil or MySet("combat") ~= nil) end

function ns.FishGearState()
    if InFishingGear() then return "back" end
    local plan = GearPlan()
    if next(plan) then return "on", plan end
    return PoleOn() and "best" or "nopole"
end

-- (a player: the Ley Orb stayed in the bags) the off hand still waiting for a fight to end: a fight while
-- fishing put the weapons back but the off hand waits (the game is locked); when the fight ends your pole goes on
-- again (fishAfterFight) and that wait is dropped - the off hand must still be the one to come back later
local waitingOff

local function GearOn()
    local plan = GearPlan()
    if not next(plan) then return end
    if Combat() then ns.Print(ns.ChatText("Not in combat - your fishing gear goes on after the fight.")) return end
    local swap = Swap()
    if plan[MAIN] then
        -- the off hand goes to your bags (fishing poles take both hands)
        if Link(OFF) and FreeSlots() < 1 then
            ns.Print(ns.ChatText("Make room for one item in your bags first - your off hand goes there."))
            return
        end
        if not IsPole(GetInventoryItemID("player", MAIN)) then
            swap[MAIN] = swap[MAIN] or Link(MAIN) or false
            swap[OFF] = swap[OFF] or Link(OFF) or waitingOff or false
            waitingOff = nil
        end
    end
    -- (the pole first: it takes both hands)
    if plan[MAIN] then EquipByName(plan[MAIN], MAIN) end
    for slot, l in pairs(plan) do
        if slot ~= MAIN then
            if swap[slot] == nil then swap[slot] = Link(slot) or false end
            EquipByName(l, slot)
        end
    end
end

-- (right-click on Gear) one piece on: what it replaces is remembered, so Weapons puts it back like the rest
function ns.FishEquipPick(l, slot)
    if Combat() then ns.Print(ns.ChatText("Not in combat - change your fishing gear after the fight.")) return end
    local swap = Swap()
    if slot == MAIN and not PoleOn() then
        if Link(OFF) and FreeSlots() < 1 then
            ns.Print(ns.ChatText("Make room for one item in your bags first - your off hand goes there."))
            return
        end
        swap[MAIN] = swap[MAIN] or Link(MAIN) or false
        swap[OFF] = swap[OFF] or Link(OFF) or false
    elseif slot ~= MAIN and swap[slot] == nil then
        swap[slot] = Link(slot) or false
    end
    EquipByName(l, slot)
end
-- what you have to fish with, worn or in your bags: { slot = { { link, id, bonus, usable, worn }, ... } }
function ns.FishGearChoices()
    local F, skill = ns.FISH or {}, ns.FishingSkill() or 0
    local level = UnitLevel and UnitLevel("player") or 60
    local out, seen = { [MAIN] = {}, [1] = {}, [8] = {} }, {}
    local function Add(l, worn)
        local id = IDOf(l)
        if not id or seen[id] then return end
        local p, g = F.POLES and F.POLES[id], F.GEAR and F.GEAR[id]
        local slot, bonus, needSkill, needLevel
        if p then slot, bonus, needSkill, needLevel = MAIN, p[1], p[2], p[3]
        elseif g then slot, bonus, needSkill, needLevel = g[1], g[2], g[3], g[4]
        else return end
        if not out[slot] then return end
        seen[id] = true
        local list = out[slot]
        list[#list + 1] = { l, id, bonus or 0, skill >= (needSkill or 0) and level >= (needLevel or 0), worn }
    end
    for _, slot in ipairs({ MAIN, 1, 8 }) do if Link(slot) then Add(Link(slot), true) end end
    for _, l in ipairs(BagItems()) do Add(l, false) end
    for _, list in pairs(out) do table.sort(list, function(a, b) return a[3] > b[3] end) end
    return out
end
function ns.FishGearMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local all = ns.FishGearChoices()
    MenuUtil.CreateContextMenu(owner, function(_, menu)
        local any = false
        for _, part in ipairs({ { MAIN, "Fishing pole" }, { 1, "Head" }, { 8, "Feet" } }) do
            local list = all[part[1]]
            if #list > 0 then
                any = true
                menu:CreateTitle(part[2])
                for _, e in ipairs(list) do
                    local text = ("%s  +%d"):format(ns.ItemName(e[2]) or tostring(e[1]), e[3])
                    if not e[4] then text = text .. "  |cffff5555not yet|r" end
                    ns.FishMenuItem(menu, e[2], text, function() return IDOf(Link(part[1])) == e[2] end, function()
                        if IDOf(Link(part[1])) ~= e[2] then ns.FishEquipPick(e[1], part[1]) end
                        C_Timer.After(0.3, function() ns.Fire("FISHING_SETTINGS") end)
                    end, e[4])
                end
            end
        end
        if not any then menu:CreateTitle("No fishing pole or fishing gear with you") end
    end)
end

-- (a player's comment: the off hand stayed in the bags): the pole takes both hands, and the game swaps a
-- weapon a moment after it's asked - the off hand goes on once the weapon is in your hand (a few tries, 3 s at most;
-- not if you take up your pole again)
local function OffHandLater(l, tries)
    tries = tries or 10
    C_Timer.After(0.3, function()
        local id = IDOf(l)
        if not id or IDOf(Link(OFF)) == id or ItemCount(id) < 1 then
            if waitingOff and IDOf(waitingOff) == id then waitingOff = nil end
            return
        end
        -- (a player's error report) a fight locks the game: no gear change from a timer - after it ends
        if Combat() then waitingOff = l; return Later("offhand", function() OffHandLater(l) end) end
        if not IsPole(GetInventoryItemID("player", MAIN)) then EquipByName(l, OFF) end
        if tries > 1 then OffHandLater(l, tries - 1) end
    end)
end
ns.FishOffHandLater = OffHandLater -- (for the tests)

-- your combat set where it has something, else what you wore before fishing. In a fight (fight: it just began)
-- only weapons can change: the rest follows when it ends.
local function GearBack(fight)
    local swap = Swap()
    -- (armour can't change while you're in a fight, even a moment before the game locks its buttons)
    local inCombat = fight == true or Combat() or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    local set = MySet("combat") or {}
    local function Want(slot)
        -- (a set's empty hand stays empty: a two-handed weapon)
        if (slot == MAIN or slot == OFF) and set[slot] ~= nil then return set[slot] end
        return set[slot] or swap[slot]
    end
    for _, slot in ipairs({ MAIN, OFF }) do
        local l = Want(slot)
        if l and IDOf(Link(slot)) ~= IDOf(l) and ItemCount(IDOf(l)) > 0 then
            -- (the pole still in your hands: the off hand once the weapon is there)
            if slot == OFF and IsPole(GetInventoryItemID("player", MAIN)) then OffHandLater(l)
            else EquipByName(l, slot) end
        end
        swap[slot] = nil
    end
    if inCombat then
        if next(swap) or next(set) then Later("gear", GearBack) end
        return
    end
    local slots = {}
    for slot in pairs(swap) do slots[slot] = true end
    for slot in pairs(set) do slots[slot] = true end
    for slot in pairs(slots) do
        if slot ~= MAIN and slot ~= OFF then
            local l = Want(slot)
            if l and IDOf(Link(slot)) ~= IDOf(l) and ItemCount(IDOf(l)) > 0 then EquipByName(l, slot) end
        end
        swap[slot] = nil
    end
end
ns.FishGearOn, ns.FishGearBack = GearOn, function() return GearBack() end
ns.FishGearPlan, ns.FishSwap = GearPlan, Swap

-- (/mu > Fishing) something attacks you while you hold your pole: your combat weapons at once - in a fight
-- the game lets only weapons change. When it ends, your fishing gear goes back on (PLAYER_REGEN_ENABLED, below).
ns.On("PLAYER_REGEN_DISABLED", function()
    if not (On() and Setting("fishCombatGear") and PoleOn()) then return end
    fought = true
    GearBack(true)
end)

function ns.ToggleFishGear()
    if InFishingGear() then GearBack() else GearOn() end
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
local Build -- (below)
local ApplyKeys -- (below, after the bar)
local wantShown, manual, dismissed = false, false, false
local barOpen = false -- the bar open on your screen
local Second -- (below, with the bar: what the open bar looks at every second)

local function ApplyShown()
    if not bar and not wantShown then return end
    if Combat() then return Later("shown", ApplyShown) end
    if wantShown then
        local opening = not barOpen
        barOpen = true
        bar = bar or Build()
        bar:Show()
        bar:Refresh()
        -- (/mu > Fishing) your fishing gear on as it opens
        if opening and Setting("fishGearAuto") then GearOn() end
    elseif bar then
        local closing = barOpen
        barOpen = false
        bar:Hide()
        -- (/mu > Fishing) and your own gear back as it closes
        if closing and Setting("fishGearBack") and InFishingGear() then GearBack() end
        -- the bar closed: fishing's over - your sounds back now (with the line still out: as it comes in)
        if closing and modeOn then
            if fishing then LootFlow.offAtLineIn = true else ModeOff() end
        end
    end
    ApplyKeys()
end

function ns.ShowFishingBar(isManual)
    if isManual then manual, dismissed = true, false end
    wantShown = true
    ApplyShown()
    if ns.FishVeilWatch then ns.FishVeilWatch() end
end
function ns.HideFishingBar(byUser)
    if byUser then dismissed = true end
    manual = false
    wantShown = false
    ApplyShown()
end

local function AutoShow()
    if not On() then
        if wantShown then ns.HideFishingBar() end
        return
    end
    if PoleOn() then
        if Setting("fishBarAuto") and not dismissed and not wantShown then ns.ShowFishingBar() end
    else
        dismissed = false
        if wantShown and not manual then ns.HideFishingBar() end
    end
end

-- its size: the base size, times /mu > Fishing's
local function BarScale()
    return (ns.settings.windowScale or 1.12) * math.max(0.5, math.min(2, tonumber(ns.settings.fishBarScale) or 1))
end
function ns.FishBarApplyScale()
    if not bar then return end
    if Combat() then return Later("scale", ns.FishBarApplyScale) end
    bar:SetScale(BarScale())
end
-- back where it starts: right of the middle of your screen
function ns.FishBarResetPlace()
    ns.settings.fishBarPos = nil
    if not bar then return end
    if Combat() then return Later("place", ns.FishBarResetPlace) end
    bar:ClearAllPoints()
    bar:SetPoint("RIGHT", UIParent, "RIGHT", -220, -60)
end

local function RefreshBar()
    if bar and bar:IsShown() then bar:Refresh() end
    if ns.RefreshFishWindow then ns.RefreshFishWindow() end
end
ns.RefreshFishingBar = RefreshBar

---------------------------------------------------------------------------
-- Your fishing key on the bar (/mu > Fishing; Space at first): it casts and catches only while the bar
-- is open and your pole is in your hands - never on a mount, swimming, in a fight. The game's own Key
-- Bindings never change, so the key is yours again the moment the bar closes. When it's your jump key,
-- Shift+Space jumps meanwhile (without it, Shift+Space would fall back to Space and cast).
---------------------------------------------------------------------------
local keysOwner = CreateFrame("Frame")
local keysOn, keysJump, keysRetry, keysTold = nil, nil, false, false
local keysLure, keysGear -- (/mu > Fishing) the lure and gear buttons' own keys, while the bar is open
local function KeyOf(k, default)
    local v = ns.settings and ns.settings[k]
    if v == nil then v = default end
    return (type(v) == "string" and v ~= "") and v or nil
end
function ns.FishKey() return KeyOf("fishKey", "SPACE") end
function ns.FishJumpKey() return KeyOf("fishJumpKey", "SHIFT-SPACE") end
function ns.FishLureKey() return KeyOf("fishLureKey", "") end
function ns.FishGearKey() return KeyOf("fishGearKey", "") end
function ns.FishCatchKey() return KeyOf("fishCatchKey", "") end --
-- a controller button ("PAD1", "SHIFT-PADRSHOULDER"...): its last part starts with PAD
function ns.IsPadKey(k) return type(k) == "string" and (k:match("([^%-]+)$") or ""):match("^PAD") ~= nil end
local function HeldKey(k) return k ~= nil and Held(k:match("([^%-]+)$") or k) end
local function BarUp()
    return On() and wantShown and bar ~= nil and bar:IsShown() and not Combat()
        and not (IsMounted and IsMounted()) and not (IsSwimming and IsSwimming())
        and not (UnitOnTaxi and UnitOnTaxi("player")) and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
end
-- the bar's pause button: your fishing key is yours again (jump) until you press it once more
local function KeysWanted() return BarUp() and PoleOn() and not ns.keysPaused end
local function KeyText(k) return k and ((GetBindingText and GetBindingText(k)) or k) or nil end
ns.FishKeyText = KeyText
ApplyKeys = function()
    if Combat() then return end -- (cleared as the fight began; back after it)
    local fish = KeysWanted() and ns.FishKey() or nil
    local jump
    if fish and GetBindingAction and GetBindingAction(fish) == "JUMP" then
        local j = ns.FishJumpKey()
        local a = j and j ~= fish and GetBindingAction(j)
        if a == "" or a == "JUMP" then jump = j end
    end
    -- the lure's key with your pole on, the gear's whenever the bar is open (a key taken already: not again)
    local lureK = (fish and lure) and ns.FishLureKey() or nil
    local gearK = (bar and bar.gear and BarUp()) and ns.FishGearKey() or nil
    if lureK and (lureK == fish or lureK == jump) then lureK = nil end
    if gearK and (gearK == fish or gearK == jump or gearK == lureK) then gearK = nil end
    if fish == keysOn and jump == keysJump and lureK == keysLure and gearK == keysGear then return end
    -- never while one of them is held down: its release must reach what it was pressed on
    if HeldKey(keysOn) or HeldKey(keysJump) or HeldKey(fish) or HeldKey(jump)
        or HeldKey(keysLure) or HeldKey(keysGear) or HeldKey(lureK) or HeldKey(gearK) then
        if not keysRetry then
            keysRetry = true
            C_Timer.After(0.1, function() keysRetry = false; ApplyKeys() end)
        end
        return
    end
    ClearOverrideBindings(keysOwner)
    -- a controller button: a priority binding, so it is ours over the Controller UI's own while the bar
    -- is open (cleared with the rest: ClearOverrideBindings(keysOwner) on every way out)
    if fish then SetOverrideBindingClick(keysOwner, ns.IsPadKey(fish), fish, CAST_NAME, "LeftButton") end
    if jump then SetOverrideBinding(keysOwner, false, jump, "JUMP") end
    if lureK then SetOverrideBindingClick(keysOwner, false, lureK, LURE_NAME, "LeftButton") end
    if gearK then SetOverrideBindingClick(keysOwner, false, gearK, GEAR_NAME, "LeftButton") end
    keysOn, keysJump, keysLure, keysGear, barKey = fish, jump, lureK, gearK, fish
    -- once a session: what the key does now
    if fish and not keysTold then
        keysTold = true
        if jump then
            ns.Print(ns.ChatText(("|cffffd140%s|r casts and catches while the fishing bar is open; |cffffd140%s|r jumps meanwhile. /mu > Fishing changes it."):format(KeyText(fish), KeyText(jump))))
        else
            ns.Print(ns.ChatText(("|cffffd140%s|r casts and catches while the fishing bar is open. /mu > Fishing changes it."):format(KeyText(fish))))
        end
    end
    if fishing then InteractOn() end
end
ns.ApplyFishKeys = ApplyKeys

-- the zone you're in, as FishData has it (by the game's own name for each zone, any language)
local zoneCache, zoneCacheText
function ns.FishZoneHere()
    local here = GetRealZoneText and GetRealZoneText() or ""
    if here == zoneCacheText then return zoneCache end
    zoneCacheText, zoneCache = here, nil
    local Z = ns.FISH and ns.FISH.ZONES or {}
    for id, z in pairs(Z) do
        local name = (C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)) or z[1]
        if name == here or z[1] == here then zoneCache = id break end
    end
    return zoneCache
end

-- fish of a zone, most common first: { { item, percent }, ... }
function ns.FishOfZone(id)
    local z = ns.FISH and ns.FISH.ZONES and ns.FISH.ZONES[id]
    local out = {}
    if not z then return out end
    local list = z[5] or {} -- item, share per 100,000 catches
    for i = 1, #list, 2 do out[#out + 1] = { list[i], list[i + 1] / 1000 } end
    table.sort(out, function(a, b) return a[2] > b[2] end)
    return out
end

function ns.FishZoneName(id)
    local z = ns.FISH and ns.FISH.ZONES and ns.FISH.ZONES[id]
    return (C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)) or (z and z[1]) or "?"
end

-- (Fishing.lua is at Lua's 200-locals limit: the Extravaganza view keeps its parts in one table)
local EV = { stat = { "CATCHES", "VALUE", "PER HOUR" }, event = { "WINNERS", "VALUE", "TIME LEFT" } }

local function Totals()
    local value, list = 0, {}
    if not session then return 0, list end
    value = session.money or 0 -- (1.9.5: money from chests you fished up)
    for id, n in pairs(session.gained) do
        if n > 0 then
            local p = ns.FishValue(id) or 0
            value = value + p * n
            list[#list + 1] = { id = id, n = n, value = p * n }
        end
    end
    table.sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.value > b.value
    end)
    return value, list
end

-- The Extravaganza at the water (event on, you in Stranglethorn, pole on): your Tastyfish first, then the rare fish
-- in your bags with the prize each brings, then the rest of the session. A rare whose prize you already have
-- (bags, bank, worn) counts toward the 40: "Tip the Scales" trades it for Tastyfish.
function EV.Owned(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and (f(id, true) or 0) > 0 or false
end
function EV.List(list)
    local E = ns.FISH.EXTRAVAGANZA
    local out, skip, bonus = { false }, { [E.tastyfish] = true }, 0
    for _, p in ipairs(E.prizes) do
        if p.kind == "rare" then
            skip[p.from] = true
            local n = ItemCount(p.from)
            if n > 0 then
                local tip = E.tip and E.tip[p.from] and EV.Owned(p.item)
                if tip then bonus = bonus + n * (E.tipGives or 3) end
                out[#out + 1] = { id = p.from, n = n, prize = p.item, tip = tip }
            end
        end
    end
    out[1] = { id = E.tastyfish, n = ItemCount(E.tastyfish), need = E.need, bonus = bonus }
    for _, e in ipairs(list) do
        if not skip[e.id] then out[#out + 1] = e end
    end
    return out
end
ns.FishEventList = EV.List -- (for the tests)

-- A square action button of the bar: a dark tile, a label under it
local function ActionSquare(f, name, secure, size)
    local b = CreateFrame("Button", name, f, secure and "SecureActionButtonTemplate" or nil)
    b:SetSize(size, size)
    if secure then b:RegisterForClicks("AnyUp", "AnyDown") end
    b.bg = ns.Fill(b)
    b.bg:SetColor(C.panel2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4)
    b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.count = ns.RawText(b, 11, { 1, 1, 1 }, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", -3, 3)
    b.count:SetJustifyH("RIGHT")
    b.label = ns.Text(f, 10, C.muted)
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -4)
    b.label:SetJustifyH("CENTER")
    function b:Light(on, r, g, bl)
        self.lit = on
        if self.deco then
            self.deco:SetGlow(on, r or 1, g or 0.72, bl or 0.28, 0.6)
        elseif self.bg then
            if on then self.bg:SetColor({ r or 1, g or 0.72, bl or 0.28, 1 }, 0.45) else self.bg:SetColor(C.panel2) end
        end
    end
    b:HookScript("OnEnter", function(self)
        if self.deco then self.deco:SetHighlight(true) elseif not self.lit then self.bg:SetColor(C.hover) end
        if self.Tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            self:Tip()
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function(self)
        if self.deco then self.deco:SetHighlight(false) elseif not self.lit then self.bg:SetColor(C.panel2) end
        GameTooltip:Hide()
    end)
    return b
end

-- what the open bar looks at every second (also out of sight): the skill and its bonus now and then (a lure
-- running out: the cast puts on a new one first), and the cast reminder (/mu > Fishing)
local reread = 0
Second = function()
    reread = reread + 1
    if reread >= 5 then
        reread = 0
        ReadFishing()
        if Setting("fishAutoLure") then UpdateCast() end
    end
    -- a while without a cast: a reminder - up to three, that long apart
    if ns.settings.fishSndRemind and On() and not fishing and lastCastEnd > 0 and PoleOn() and not Combat() then
        local every = math.max(5, tonumber(ns.settings.fishRemindAfter) or 15)
        if reminded < 3 and GetTime() - lastCastEnd >= every * (reminded + 1) then
            reminded = reminded + 1
            ns.FishAlert("remind")
        end
    end
end

Build = function()
    local W, PAD, ROW_H, SQ = 270, 10, 22, 34
    local CW = W - PAD * 2
    local f = CreateFrame("Frame", "MirogaUtilitiesFishBar", UIParent, ns.BACKDROP)
    f:SetSize(W, 200)
    local pos = ns.settings.fishBarPos
    if type(pos) == "table" and pos[1] then
        f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        f:SetPoint("RIGHT", UIParent, "RIGHT", -220, -60)
    end
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    -- (it holds the game's cast buttons: the game won't let it move in combat; /mu > Fishing can lock it)
    f:SetScript("OnDragStart", function(self) if not Combat() and not ns.settings.fishBarLock then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint(1)
        ns.settings.fishBarPos = { p, rp, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
    end)
    f:SetScale(BarScale())
    ns.Listen("SCALE_CHANGED", function()
        local function Apply() f:SetScale(BarScale()) end
        if Combat() then Later("scale", Apply) else Apply() end
    end)
    ns.Style(f, C.bg)
    ns.TopAccent(f)

    -- title: the fishing icon, "Fishing", the time; fold, settings and close on the right
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("TOPLEFT", PAD, -9)
    icon:SetTexture("Interface\\Icons\\Trade_Fishing")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.title = ns.Text(f, 12, C.gold)
    f.title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    local close = ns.IconButton(f, "close", 20, function() ns.HideFishingBar(true) end, nil, 0.4)
    close:SetPoint("TOPRIGHT", -4, -6)
    local y = -34
    close:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Close")
        GameTooltip:AddLine("It opens again the next time you take out a fishing pole. /mu > Fishing turns that off.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    close:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.title:SetText("Fishing")
    -- the book: the Angler window (your numbers, the guide and every fishing setting)
    local book = ns.IconButton(f, "book", 20, function()
        ns.Click()
        if ns.ToggleFishWindow then ns.ToggleFishWindow() end
    end, nil, 0.6)
    book:SetPoint("RIGHT", close, "LEFT", -2, 0)
    book:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Fishing")
        GameTooltip:AddLine("This session, your lifetime numbers, the fish around you and every fishing setting.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.book = book
    local hide = book -- (Miroga: no hide button, the bar always shows with a pole)
    local fold = ns.IconButton(f, "chevdown", 20, function()
        ns.settings.fishFolded = not ns.settings.fishFolded
        f:Refresh()
    end, nil, 0.6)
    fold:SetPoint("RIGHT", hide, "LEFT", -2, 0)
    fold:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.settings.fishFolded and "Show the catch" or "Only the buttons")
        GameTooltip:Show()
    end)
    f.fold = fold
    -- 1.9.5: End session (a player's comment) - the next cast starts a new one
    local endIt = ns.IconButton(f, "clock", 20, function()
        ns.Click()
        if ns.EndFishSession then ns.EndFishSession() end
    end, nil, 0.6)
    endIt:SetPoint("RIGHT", fold, "LEFT", -2, 0)
    endIt:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("End session")
        GameTooltip:AddLine("Your catch counts until you end the session here - putting on a weapon doesn't end it. After a 30-minute break, your next cast starts a new session by itself.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    endIt:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.endSession = endIt
    -- pause: frees your fishing key (it jumps again), play gives it back to the bar
    local pause = ns.IconButton(f, "pause", 20, function(self)
        ns.Click()
        ns.keysPaused = not ns.keysPaused
        self.icon:SetTexture(ns.MEDIA .. (ns.keysPaused and "play" or "pause"))
        self.color = ns.keysPaused and C.accent or C.muted
        self.icon:SetVertexColor(unpack(self.color))
        ApplyKeys()
        if interacting and not Combat() then ClearOverrideBindings(interactOwner); interacting = false end
        if fishing and not ns.keysPaused then InteractOn() end
    end, nil, 0.6)
    pause:SetPoint("RIGHT", endIt, "LEFT", -2, 0)
    pause:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.keysPaused and "Resume fishing key" or "Pause fishing key")
        GameTooltip:AddLine(ns.keysPaused and "Your fishing key casts and catches again." or "Your fishing key does what it normally does (jump) until you press this again.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    pause:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.pause = pause
    f.time = ns.Text(f, 11, C.muted)
    f.time:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
    f.time:SetPoint("RIGHT", pause, "LEFT", -6, 0)

    -- the five buttons: Cast, Lure, Food, Gear, Sound - one column each (Food)
    local colW = CW / 6
    barCast = ActionSquare(f, "MirogaUtilitiesFishBarCast", true, SQ)
    ReleaseOnly(barCast)
    f.cast = barCast
    function barCast:Tip()
        GameTooltip:AddLine("Cast")
        local k = ns.FishKey() or (GetBindingKey and GetBindingKey(CAST_BINDING))
        if Setting("fishEasyCast") then GameTooltip:AddLine("Or double right-click the water.", 1, 1, 1, true) end
        if k then
            GameTooltip:AddLine(("Your fishing key: %s - it also catches when the bobber splashes."):format(KeyText(k)), 1, 1, 1, true)
            if keysJump then GameTooltip:AddLine(("%s jumps while the bar is open."):format(KeyText(keysJump)), 0.6, 0.63, 0.7, true) end
        else
            GameTooltip:AddLine("Give it a key: /mu > Fishing.", 0.6, 0.63, 0.7, true)
        end
        if not info.spell then GameTooltip:AddLine("Learn Fishing from a Fishing trainer first.", 1, 0.82, 0.25, true) end
    end
    barCast.icon:SetTexture("Interface\\Icons\\Trade_Fishing")
    barCast:SetPoint("TOP", f, "TOPLEFT", PAD + colW * 0.5, y)
    barCast.label:SetText("Cast")
    UpdateCast()

    if not lure then
        lure = ActionSquare(f, LURE_NAME, true, SQ)
        ReleaseOnly(lure)
        -- right-click: pick the lure from the ones in your bags (an unknown type: the secure click does nothing)
        lure:SetAttribute("type2", "pick")
        lure:HookScript("PostClick", function(self, button, down)
            if button == "RightButton" and not down then ns.FishLureMenu(self) end
        end)
    end
    f.lure = lure
    lure:SetPoint("TOP", f, "TOPLEFT", PAD + colW * 1.5, y)
    lure.icon:SetTexture("Interface\\Icons\\INV_Misc_Orb_03")
    function lure:Tip()
        local l = BestLure()
        local left = LureLeft()
        GameTooltip:AddLine("Lure")
        if left then
            GameTooltip:AddLine(("On your pole: %s left."):format(left >= 60 and ns.Duration(left) or ("%ds"):format(left)), 0.25, 0.85, 0.45)
        end
        if l then
            GameTooltip:AddLine(("Click: %s on your pole - +%d Fishing for %d minutes (%d in your bags)."):format(
                ns.ItemName(l[1]) or "?", l[2], l[3], ItemCount(l[1])), 1, 1, 1, true)
        else
            GameTooltip:AddLine("No lure in your bags for your skill. Shiny Baubles (+25) and Nightcrawlers (+50) come from fishing suppliers.", 1, 1, 1, true)
        end
        local mine = MyLure()
        if mine and not (l and l[1] == mine[1]) then
            GameTooltip:AddLine(("Your lure, %s: none in your bags for your skill."):format(ns.ItemName(mine[1]) or "?"), 1, 0.82, 0.25, true)
        end
        GameTooltip:AddLine("Right-click: choose your lure.", 0.6, 0.63, 0.7, true)
    end
    UpdateLure()
    -- (a player's request): Auto lure on / off, right on the bar - a plain button of the bar's own (not the
    -- Lure square's child: none of its clicks), in the gap at the square's lower right; the bar keeps its size
    local autoLure = CreateFrame("Button", nil, f)
    autoLure:SetSize(14, 14)
    autoLure:SetPoint("BOTTOMLEFT", lure, "BOTTOMRIGHT", 1, 0)
    autoLure:SetFrameLevel(lure:GetFrameLevel() + 2)
    autoLure.bg = ns.Fill(autoLure, 3)
    autoLure.text = ns.Text(autoLure, 9, C.muted)
    autoLure.text:SetPoint("CENTER", 0, 0)
    function autoLure:Paint()
        local on = Setting("fishAutoLure")
        -- the first letter of "Auto" in your language (Α, А, 자...)
        local word = ns.L("Auto") or "Auto"
        self.text:SetText(word:match("^[\1-\127\194-\244][\128-\191]*") or "A")
        if on then
            self.bg:SetColor({ 0.24, 0.78, 0.45, 1 }, self.hover and 0.75 or 0.55)
            self.text:SetTextColor(1, 1, 1)
        else
            self.bg:SetColor(self.hover and C.hover or C.panel2)
            self.text:SetTextColor(unpack(C.muted))
        end
    end
    autoLure:SetScript("OnClick", function(self)
        ns.Click()
        ns.settings.fishAutoLure = not Setting("fishAutoLure")
        -- as /mu > Fishing does: the cast button again (after a fight if in one), the bar, the General page
        ns.Fire("FISHING_SETTINGS")
        self:Paint()
        if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
    end)
    autoLure:SetScript("OnEnter", function(self)
        self.hover = true
        self:Paint()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Setting("fishAutoLure") and "Auto lure: |cff3dc773on|r" or "Auto lure: off")
        GameTooltip:AddLine("When your pole has no lure, your fishing key (and Cast) puts one on first; the next press casts.", 1, 1, 1, true)
        if Combat() then GameTooltip:AddLine("In combat: your fishing key follows after the fight.", 1, 0.82, 0.25, true) end
        GameTooltip:AddLine("Click to switch it. Also in /mu > Fishing.", 0.6, 0.63, 0.7, true)
        GameTooltip:Show()
    end)
    autoLure:SetScript("OnLeave", function(self)
        self.hover = false
        self:Paint()
        GameTooltip:Hide()
    end)
    autoLure:Paint()
    f.autoLure = autoLure

    -- fishing food - a click eats the best in your bags (Well Fed: + Fishing for 15 minutes)
    if not food then
        food = ActionSquare(f, FOOD_NAME, true, SQ)
        ReleaseOnly(food)
        food:SetAttribute("type2", "pick") -- right-click: the food menu (an unknown type: the secure click does nothing)
        food:HookScript("PostClick", function(self, button, down)
            if button == "RightButton" and not down then ns.FishFoodMenu(self) end
        end)
    end
    f.food = food
    food:SetPoint("TOP", f, "TOPLEFT", PAD + colW * 2.5, y)
    food.icon:SetTexture("Interface\\Icons\\INV_Misc_Food_14")
    function food:Tip()
        local l, left = BestFood(), FedLeft()
        GameTooltip:AddLine("Fishing food")
        if left then
            GameTooltip:AddLine(("Well Fed: %s left."):format(left >= 60 and ns.Duration(left) or ("%ds"):format(left)), 0.25, 0.85, 0.45)
        end
        if l then
            GameTooltip:AddLine(("Click: eat %s - stay seated 10 seconds: +%d Fishing for 15 minutes (%d in your bags)."):format(
                ns.ItemName(l[1]) or l[4], l[2], ItemCount(l[1])), 1, 1, 1, true)
        else
            local any = BestFood(true)
            GameTooltip:AddLine(("No fishing food in your bags for your level. %s and other fishing foods give + Fishing for 15 minutes."):format(
                any and (ns.ItemName(any[1]) or any[4]) or "Loch Frenzy Delight"), 1, 1, 1, true)
        end
        GameTooltip:AddLine("Right-click: choose your food.", 0.6, 0.63, 0.7, true)
    end
    UpdateFood()

    -- Elixir of Water Walking: a click drinks one (the Extravaganza's open water, Tastyfish schools offshore)
    -- (secure and named: made once, like the food button; no file local - Fishing.lua is at Lua's 200-local cap)
    f.water = _G.MirogaUtilitiesFishWaterButton
    if not f.water then
        f.water = ActionSquare(f, "MirogaUtilitiesFishWaterButton", true, SQ)
        ReleaseOnly(f.water)
        f.water:SetAttribute("type", "macro")
        f.water:SetAttribute("macrotext", ("/use item:%d"):format(ns.WW_ITEM or 8827))
    end
    f.water:SetPoint("TOP", f, "TOPLEFT", PAD + colW * 3.5, y)
    f.water.icon:SetTexture(ns.ItemIcon(ns.WW_ITEM or 8827) or "Interface\\Icons\\INV_Potion_17")
    function f.water:Tip()
        GameTooltip:AddLine("Water walking")
        GameTooltip:AddLine(ns.WaterText(), 1, 1, 1, true)
        GameTooltip:AddLine("Click: drink an Elixir of Water Walking.", 0.6, 0.63, 0.7, true)
    end

    f.gear = ActionSquare(f, GEAR_NAME, false, SQ)
    f.gear:SetPoint("TOP", f, "TOPLEFT", PAD + colW * 4.5, y)
    f.gear:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.gear:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return ns.FishGearMenu(self) end
        ns.Click(); ns.ToggleFishGear(); C_Timer.After(0.3, RefreshBar)
    end)
    function f.gear:Tip()
        local state, plan = ns.FishGearState()
        if state == "back" then
            GameTooltip:AddLine("Weapons")
            GameTooltip:AddLine(MySet("combat") and "Puts on your combat gear." or "Puts back what you wore before fishing.", 1, 1, 1, true)
            if Combat() then GameTooltip:AddLine("In combat: your weapons now, the rest after the fight.", 1, 0.82, 0.25, true) end
        elseif state == "on" then
            GameTooltip:AddLine(MySet("fishing") and "Your fishing gear" or "Fishing gear")
            for _, l in pairs(plan) do GameTooltip:AddLine("  " .. (ns.ItemName(IDOf(l)) or l), 1, 1, 1) end
            GameTooltip:AddLine("Click again later to put your weapons back.", 0.6, 0.63, 0.7, true)
        elseif state == "best" then
            GameTooltip:AddLine("Fishing gear")
            GameTooltip:AddLine("You already wear the best fishing gear in your bags.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Fishing gear")
            GameTooltip:AddLine("No fishing pole in your bags. Fishing suppliers and trade suppliers sell them.", 1, 1, 1, true)
        end
        GameTooltip:AddLine("Right-click: pick a pole, hat or boots.", 0.6, 0.63, 0.7, true)
    end

    f.sound = ActionSquare(f, nil, false, SQ)
    f.sound:SetPoint("TOP", f, "TOPLEFT", PAD + colW * 5.5, y)
    f.sound.icon:SetTexture("Interface\\Icons\\INV_Misc_Bell_01")
    f.sound:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.sound:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return ns.FishBoostMenu(self) end
        ns.Click()
        ns.settings.fishSound = not Setting("fishSound")
        if modeOn then ModeOn() end
        f:Refresh()
        ns.Fire("FISHING_SETTINGS")
    end)
    function f.sound:Tip()
        GameTooltip:AddLine(("Louder splash: %s"):format(Setting("fishSound") and "|cff3dc773on|r" or "off"))
        GameTooltip:AddLine("While you fish: sound effects up, music and ambience off, sound on even when the game is in the background - all back as it was when you stop.", 1, 1, 1, true)
        local boost = tonumber(ns.settings.fishBoost) or 0
        GameTooltip:AddLine(("Right-click: how much louder (now: %s)."):format(boost > 0 and ("+" .. boost .. " %") or "sliders"), 0.6, 0.63, 0.7, true)
    end
    y = y - SQ - 20

    -- your skill: a bar, and this session's skill-ups (/mu > Fishing can hide them: what's below moves up)
    local SKILL_H = 26
    f.skillText = ns.Text(f, 11, C.text)
    f.skillText:SetPoint("TOPLEFT", PAD, y)
    f.skillUp = ns.Text(f, 11, C.good)
    f.skillUp:SetPoint("TOPRIGHT", -PAD, y)
    f.skillUp:SetJustifyH("RIGHT")
    y = y - 14
    f.skillBar = ns.Bar(f, CW, 6)
    f.skillBar:SetPoint("TOPLEFT", PAD, y)
    y = y - 12
    -- the zone: what bites here (Wowhead Forever)
    f.zone = ns.Text(f, 10, C.muted)
    f.zone:SetPoint("TOPLEFT", PAD, y)
    f.zoneY = y
    f.zone:SetWidth(CW)
    local zh = CreateFrame("Frame", nil, f)
    zh:SetPoint("TOPLEFT", f.zone, "TOPLEFT")
    zh:SetPoint("BOTTOMRIGHT", f.zone, "BOTTOMRIGHT")
    zh:EnableMouse(true)
    zh:SetScript("OnEnter", function(self) f:ZoneTip(self) end)
    zh:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.zoneHover = zh
    local ZONE_H = 15
    y = y - ZONE_H
    f.foldY = y

    -- the session: catches / value / per hour, then the catch
    local strip = CreateFrame("Frame", nil, f, ns.BACKDROP)
    strip:SetSize(CW, 42)
    strip:SetPoint("TOPLEFT", PAD, y - 4)
    f.stripY = y - 4
    ns.Style(strip, C.panel2)
    f.strip = strip
    local sw = CW / 3
    f.stats, f.statLabels = {}, {}
    for i, label in ipairs(EV.stat) do
        local cx = (i - 0.5) * sw
        local l = ns.Text(strip, 10, ns.HeadColor())
        l:SetPoint("TOP", strip, "TOPLEFT", cx, -7)
        l:SetJustifyH("CENTER")
        l:SetText(label)
        f.statLabels[i] = l
        local v = ns.Text(strip, i == 2 and 14 or 13, i == 2 and C.gold or C.text)
        v:SetPoint("TOP", strip, "TOPLEFT", cx, -21)
        v:SetJustifyH("CENTER")
        v.maxSize, v.room = i == 2 and 14 or 13, sw - 8
        f.stats[i] = v
        if i > 1 then
            local sep = strip:CreateTexture(nil, "ARTWORK")
            sep:SetColorTexture(1, 0.85, 0.5, 0.08)
            sep:SetWidth(1)
            sep:SetPoint("TOP", strip, "TOPLEFT", (i - 1) * sw, -8)
            sep:SetPoint("BOTTOM", strip, "BOTTOMLEFT", (i - 1) * sw, 8)
        end
    end
    y = y - 4 - strip:GetHeight() - 8
    local head = ns.TableHead(f, CW, 20)
    head:SetPoint("TOPLEFT", PAD, y)
    f.headY = y
    local NAME_X = 28
    head:Label("Catch", NAME_X)
    f.headWorth = head:Label("Worth", CW - 8, "RIGHT") -- (hidden in the Extravaganza view: counts and prizes there)
    f.head = head
    y = y - 20
    f.listTop = y
    f.rows = {}
    for i = 1, 5 do -- (the fifth only in the Extravaganza view)
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(CW, ROW_H)
        r:SetPoint("TOPLEFT", PAD, y - (i - 1) * ROW_H)
        ns.TableRow(r, i)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 6, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.worth = ns.Text(r, 11, C.text)
        r.worth:SetPoint("RIGHT", -8, 0)
        r.worth:SetJustifyH("RIGHT")
        r.text = ns.Text(r, 11)
        r.text:SetPoint("LEFT", NAME_X, 0)
        r.text:SetPoint("RIGHT", r.worth, "LEFT", -8, 0)
        r.text:SetWordWrap(true) -- a long catch name on two lines (FitName), never cut
        if r.text.SetMaxLines then r.text:SetMaxLines(2) end
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self)
            self:Paint(true)
            if self.itemID then
                local tt = _G.GameTooltip
                tt:SetOwner(self, "ANCHOR_RIGHT")
                -- a rare fish: what it brings, and what you do with it
                tt:SetItemByID(self.prizeID or self.itemID)
                if self.prizeID then
                    local fish = ns.ItemName(self.itemID) or ("#" .. self.itemID)
                    tt:AddLine(" ")
                    if self.tip then
                        tt:AddLine(("You have this already: \"Tip the Scales\" at Flipfin (Booty Bay) trades %s for %d Speckled Tastyfish.")
                            :format(fish, ns.FISH.EXTRAVAGANZA.tipGives or 3), 0.24, 0.78, 0.45, true)
                    else
                        tt:AddLine(("%s brings this - turn it in at Booty Bay."):format(fish), C.accent[1], C.accent[2], C.accent[3], true)
                    end
                end
                tt:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) self:Paint(false); GameTooltip:Hide() end)
        r:RegisterForDrag("LeftButton")
        r:SetScript("OnDragStart", function() if not Combat() and not ns.settings.fishBarLock then f:StartMoving() end end)
        r:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
        r:Stripe()
        r:Paint(false)
        f.rows[i] = r
    end
    -- nothing caught yet: how it works
    f.empty = ns.Text(f, 11, C.muted)
    f.empty:SetPoint("TOP", f, "TOPLEFT", W / 2, y - 10)
    f.empty:SetWidth(CW - 16)
    f.empty:SetJustifyH("CENTER")
    f.empty:SetWordWrap(true)
    -- Miroga: the Extravaganza and End session at the foot of the bar
    f.extra = ns.Text(f, 11, C.muted)
    f.extra:SetWidth(CW)
    f.extra:SetJustifyH("CENTER")
    f.extra:SetWordWrap(true) -- several lines: event, route, water walking (ns.Text makes one-liners)
    -- a click on the Extravaganza line turns the Tastyfish route arrow on / off (AnglerCore ns.RouteToggle)
    f.extraBtn = CreateFrame("Button", nil, f)
    f.extraBtn:SetAllPoints(f.extra)
    local hl = f.extraBtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.12)
    f.extraBtn:SetScript("OnClick", function()
        ns.Click()
        if ns.RouteToggle then ns.RouteToggle() end
        if f.Refresh then f:Refresh() end
    end)
    -- the route dropdown: which Tastyfish schools the arrow follows (same setting as /mu > Fishing)
    f.routeBtn = CreateFrame("Button", nil, f, ns.BACKDROP)
    f.routeBtn:SetSize(CW, 22)
    f.routeBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(f.routeBtn) end
    f.routeBtn:SetBackdropColor(unpack(C.panel2))
    f.routeBtn:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.35)
    f.routeBtn.label = ns.Text(f.routeBtn, 11, C.text)
    f.routeBtn.label:SetPoint("LEFT", 8, 0)
    f.routeBtn.arrow = ns.Icon(f.routeBtn, "chevdown", 12, C.muted)
    f.routeBtn.arrow:SetPoint("RIGHT", -6, 0)
    f.routeBtn:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.8) end)
    f.routeBtn:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.35) end)
    f.routeBtn:SetScript("OnClick", function(self)
        ns.Click()
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        MenuUtil.CreateContextMenu(self, function(_, menu)
            menu:CreateTitle("Extravaganza route")
            for _, key in ipairs({ "north", "west" }) do
                menu:CreateRadio(ns.ROUTE_NAMES[key], function() return (ns.settings.fishRoute or "north") == key end, function()
                    ns.settings.fishRoute = key
                    if ns.SetRoute then ns.SetRoute(key) end
                    if f.Refresh then f:Refresh() end
                end)
            end
        end)
    end)
    local endBtn = CreateFrame("Button", nil, f, ns.BACKDROP)
    endBtn:SetSize(CW, 22)
    endBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(endBtn) end
    endBtn:SetBackdropColor(C.accent[1], C.accent[2], C.accent[3], 0.14)
    endBtn:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.55)
    endBtn.label = ns.Text(endBtn, 11, C.text)
    endBtn.label:SetPoint("CENTER")
    endBtn.label:SetText("End session")
    endBtn:SetScript("OnEnter", function(self) self:SetBackdropColor(C.accent[1], C.accent[2], C.accent[3], 0.30) end)
    endBtn:SetScript("OnLeave", function(self) self:SetBackdropColor(C.accent[1], C.accent[2], C.accent[3], 0.14) end)
    endBtn:SetScript("OnClick", function()
        ns.Click()
        if ns.EndFishSession then ns.EndFishSession() end
    end)
    f.endBtn = endBtn

    -- a catch's name: one size smaller first, then two lines (never below 9, never cut)
    local NAME_SIZE = 11
    local function FitName(r)
        local fs = r.text
        local path, _, flags = fs:GetFont()
        local room = CW - NAME_X - 16 - ((r.worth.GetUnboundedStringWidth and r.worth:GetUnboundedStringWidth()) or r.worth:GetStringWidth() or 0)
        for _, s in ipairs({ NAME_SIZE, NAME_SIZE - 1, math.max(9, NAME_SIZE - 2) }) do
            fs:SetFont(path or STANDARD_TEXT_FONT, s, flags or "")
            local wide = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
            if wide <= room then return end
        end
    end
    local function Fit(fs, text)
        local path, _, flags = fs:GetFont()
        for size = fs.maxSize, 9, -1 do
            fs:SetFont(path or STANDARD_TEXT_FONT, size, flags or "")
            fs:SetText(text)
            if (fs:GetStringWidth() or 0) <= fs.room then break end
        end
    end

    function f:ZoneTip(owner)
        local id = ns.FishZoneHere()
        GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
        if not id then
            GameTooltip:AddLine("No fishing data for this zone on Wowhead Forever yet.")
            GameTooltip:Show()
            return
        end
        GameTooltip:AddLine(ns.FishZoneName(id))
        local z = ns.FISH.ZONES[id]
        for i, e in ipairs(ns.FishOfZone(id)) do
            if i > 12 then break end
            local caught = Store().caught[e[1]]
            GameTooltip:AddDoubleLine((caught and "" or "|cff8a93a6") .. (ns.ItemName(e[1]) or ("#" .. e[1])),
                ("%.1f%%"):format(e[2]), 1, 1, 1, 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine(("Wowhead Forever: fished %s times here."):format(BreakUpLargeNumbers and BreakUpLargeNumbers(z[4] or 0) or tostring(z[4] or 0)), 0.6, 0.63, 0.7, true)
        local mine = Store().zones[GetRealZoneText and GetRealZoneText() or ""]
        if mine and (mine.casts or 0) >= 10 then
            GameTooltip:AddLine(("Your catches here: %d%% landed."):format(math.floor(100 * (1 - (mine.escapes or 0) / mine.casts) + 0.5)), 0.4, 0.72, 1, true)
        end
        GameTooltip:Show()
    end

    local elapsed = 0
    -- (the fishing key follows a mount, a swim, a taxi, death, the pole and the key bindings at once: a state
    -- driver reads the conditions in the game's own code - swimming has no event - and the rest come as events;
    -- the once-a-second look below is only a safety net)
    f:HookScript("OnShow", function() ApplyKeys() end)
    f:HookScript("OnHide", function() ApplyKeys() end)
    local watch = CreateFrame("Frame")
    watch:SetScript("OnAttributeChanged", function(_, name) if name == "state-fishok" then ApplyKeys() end end)
    if RegisterStateDriver then RegisterStateDriver(watch, "fishok", "[mounted][swimming][flying][dead][vehicleui] no; yes") end
    watch:SetScript("OnEvent", function() ApplyKeys() end)
    for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "UPDATE_BINDINGS", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do
        pcall(watch.RegisterEvent, watch, e)
    end
    f:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed < 1 then return end
        elapsed = 0
        ApplyKeys()
        Second()
        self:Refresh()
    end)

    -- everything under the skill row, up by its height when it's hidden
    f.up, f.shift = 0, 0
    function f:Place(up, shift)
        self.up, self.shift = up, shift
        self.zone:ClearAllPoints()
        self.zone:SetPoint("TOPLEFT", PAD, self.zoneY + up)
        self.strip:ClearAllPoints()
        self.strip:SetPoint("TOPLEFT", PAD, self.stripY + shift)
        self.head:ClearAllPoints()
        self.head:SetPoint("TOPLEFT", PAD, self.headY + shift)
        for i, r in ipairs(self.rows) do
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD, self.listTop + shift - (i - 1) * ROW_H)
        end
        self.empty:ClearAllPoints()
        self.empty:SetPoint("TOP", self, "TOPLEFT", W / 2, self.listTop + shift - 10)
    end

    function f:Refresh()
        if not info.skill then ReadFishing() end
        local folded = ns.settings.fishFolded and true or false
        local showSkill, showZone = Setting("fishBarSkill"), Setting("fishBarZone")
        local up = showSkill and 0 or SKILL_H
        local shift = up + (showZone and 0 or ZONE_H)
        if shift ~= self.shift or up ~= self.up then self:Place(up, shift) end
        self.zone:SetShown(showZone)
        self.zoneHover:SetShown(showZone)
        self.skillText:SetShown(showSkill)
        self.skillUp:SetShown(showSkill)
        self.skillBar:SetShown(showSkill)
        if self.endSession then self.endSession:SetShown(session ~= nil) end
        -- the time
        if session then
            local secs = time() - session.start
            self.time:SetText(secs < 60 and "just started" or ns.Duration(secs))
        else
            self.time:SetText("")
        end
        self.fold.icon:SetTexture(ns.ChevronFile(not folded))
        -- cast: lit while your line is out
        local canCast = info.spell ~= nil
        self.cast.icon:SetDesaturated(not canCast)
        self.cast:Light(fishing)
        self.cast.label:SetText(fishing and "Fishing..." or "Cast")
        -- lure: time left on the pole, or how many in your bags
        local left, l = LureLeft(), BestLure()
        self.lure.icon:SetTexture(l and ns.ItemIcon(l[1]) or "Interface\\Icons\\INV_Misc_Orb_03")
        self.lure.icon:SetDesaturated(not l and not left)
        self.lure.count:SetText(l and ItemCount(l[1]) or "")
        self.lure:Light(left == nil and l ~= nil and PoleOn(), 0.4, 0.8, 1)
        self.lure.label:SetText(left and (left >= 60 and ("%dm"):format(math.floor(left / 60)) or ("%ds"):format(left)) or "Lure")
        if self.autoLure then self.autoLure:Paint() end --
        -- food: Well Fed time left, or how many in your bags
        if self.food then
            local fed, fl = FedLeft(), BestFood()
            self.food.icon:SetTexture(fl and ns.ItemIcon(fl[1]) or "Interface\\Icons\\INV_Misc_Food_14")
            self.food.icon:SetDesaturated(not fl and not fed)
            self.food.count:SetText(fl and ItemCount(fl[1]) or "")
            self.food:Light(fed == nil and fl ~= nil, 0.4, 0.8, 1)
            self.food.label:SetText(fed and (fed >= 60 and ("%dm"):format(math.floor(fed / 60)) or ("%ds"):format(fed)) or "Food")
        end
        -- water walking: time left, or how many elixirs in your bags
        if self.water and ns.WaterState then
            local n, left = ns.WaterState()
            self.water.icon:SetDesaturated(n == 0 and not left)
            self.water.count:SetText(n > 0 and n or "")
            self.water:Light(left == nil and n > 0 and ns.ExtravaganzaHere and ns.ExtravaganzaHere() == true, 0.4, 0.8, 1)
            self.water.label:SetText(left == true and "On" or left and (left >= 60 and ("%dm"):format(math.floor(left / 60)) or ("%ds"):format(math.floor(left))) or "Water")
        end
        -- gear: on, or your weapons back
        local state = ns.FishGearState()
        if state == "back" then
            local was = (MySet("combat") or {})[MAIN] or Swap()[MAIN]
            self.gear.icon:SetTexture(was and ns.ItemIcon(IDOf(was)) or "Interface\\Icons\\INV_Sword_04")
            self.gear.label:SetText("Weapons")
        else
            self.gear.icon:SetTexture("Interface\\Icons\\INV_Fishingpole_02")
            self.gear.label:SetText("Gear")
        end
        self.gear.icon:SetDesaturated(state == "nopole" or state == "best")
        self.gear:Light(state == "on" and not PoleOn())
        -- sound
        local loud = Setting("fishSound")
        self.sound.icon:SetDesaturated(not loud)
        self.sound.label:SetText(loud and "Loud" or "Sound")
        -- skill
        if info.skill then
            local bonus = (info.bonus or 0) > 0 and ("  |cff3dc773+%d|r"):format(info.bonus) or ""
            local rank = ns.FishRank(info.max)
            self.skillText:SetText((rank and (ns.L(rank) .. "  " .. info.skill .. " / " .. info.max)
                or ("Skill %d / %d"):format(info.skill, info.max)) .. bonus)
            self.skillBar:SetProgress(info.max > 0 and info.skill / info.max or 0, C.accent)
            local up = session and session.skill0 and info.skill - session.skill0 or 0
            self.skillUp:SetText(up > 0 and ("+%d this session"):format(up) or "")
        else
            self.skillText:SetText("Learn Fishing from a Fishing trainer")
            self.skillBar:SetProgress(0)
            self.skillUp:SetText("")
        end
        -- the zone (measured only when it changes: the bar refreshes every second)
        local zid = ns.FishZoneHere()
        if zid ~= self.zoneFor or showZone ~= self.zoneShown then
        self.zoneFor, self.zoneShown = zid, showZone
        local zPath, _, zFlags = self.zone:GetFont()
        self.zone:SetFont(zPath or STANDARD_TEXT_FONT, 10, zFlags or "") -- (back to its size first)
        local firstFish
        if zid then
            local parts = {}
            for i, e in ipairs(ns.FishOfZone(zid)) do
                if i > 3 then break end
                firstFish = firstFish or ns.ItemName(e[1])
                parts[#parts + 1] = ("%s %d%%"):format(ns.ItemName(e[1]) or "?", math.floor(e[2] + 0.5))
            end
            for n = #parts, 1, -1 do
                self.zone:SetText(("Here: %s"):format(table.concat(parts, ", ", 1, n)))
                local wide = self.zone.GetUnboundedStringWidth and self.zone:GetUnboundedStringWidth() or self.zone:GetStringWidth()
                if (wide or 0) <= CW then break end
            end
        else
            self.zone:SetText("Here: no Wowhead Forever data for this zone")
        end
        -- still too long with one fish (a long name, a long language): size 9 - never cut
        local zWide = self.zone.GetUnboundedStringWidth and self.zone:GetUnboundedStringWidth() or self.zone:GetStringWidth()
        if (zWide or 0) > CW then self.zone:SetFont(zPath or STANDARD_TEXT_FONT, 9, zFlags or "") end
        -- a very long fish name still too wide at size 9: the name without its share, then the bare
        -- name (the hover still lists every fish with its share) - never cut
        local function ZoneWide() return (self.zone.GetUnboundedStringWidth and self.zone:GetUnboundedStringWidth() or self.zone:GetStringWidth()) or 0 end
        if firstFish and ZoneWide() > CW then self.zone:SetText(("Here: %s"):format(firstFish)) end
        if firstFish and ZoneWide() > CW then self.zone:SetText(firstFish) end
        end
        -- the session
        local value, list = Totals()
        local secs = session and math.max(time() - session.start, 60) or 0
        -- the Extravaganza view: winners heard and the time left in the strip, Tastyfish on top of the list
        local event, mins = false, nil
        if PoleOn() and ns.ExtravaganzaHere then event, mins = ns.ExtravaganzaHere() end
        if event then list = EV.List(list) end
        if event ~= self.event then
            self.event = event
            for i, l in ipairs(self.statLabels) do l:SetText((event and EV.event or EV.stat)[i]) end
            self.headWorth:SetShown(not event)
        end
        if event then
            Fit(self.stats[1], tostring(ns.ExtravaganzaWinners()))
            Fit(self.stats[3], ns.Duration(math.max(1, mins or 0) * 60))
        else
            Fit(self.stats[1], tostring(session and session.catches or 0))
            Fit(self.stats[3], session and ns.Money(math.floor(value * 3600 / secs)) or ns.Money(0))
        end
        Fit(self.stats[2], ns.Money(value))
        self.strip:SetShown(not folded)
        self.head:SetShown(not folded and #list > 0)
        local shown = 0
        for i, r in ipairs(self.rows) do
            local e = not folded and (i <= 4 or event) and list[i]
            if e then
                shown = i
                r.itemID, r.prizeID, r.tip = e.id, e.prize, e.tip
                r.icon:SetTexture(ns.ItemIcon(e.id))
                if e.need then -- Tastyfish: in your bags / 40, (+ what your rare fish trade for)
                    r.text:SetText(ns.ItemName(e.id) or "...")
                    r.worth:SetText(("|cff%s%d/%d|r"):format(e.n + e.bonus >= e.need and "3dc773" or "40e0d0", e.n, e.need)
                        .. (e.bonus > 0 and (" |cff3dc773(+%d)|r"):format(e.bonus) or ""))
                else
                    r.text:SetText(("%dx %s"):format(e.n, ns.ItemName(e.id) or "..."))
                    if e.prize then
                        r.worth:SetText(("|T%s:18:18|t"):format(tostring(ns.ItemIcon(e.prize))))
                    else
                        r.worth:SetText(e.value > 0 and ns.Money(e.value) or "-")
                    end
                end
                FitName(r)
                r:Show()
            else
                r.itemID, r.prizeID, r.tip = nil, nil, nil
                r:Hide()
            end
        end
        local how
        if not PoleOn() then
            how = "Put on a fishing pole to cast - the Gear button does it for you."
        elseif Setting("fishEasyCast") then
            how = "Double right-click the water to cast. Right-click the bobber when it splashes."
        else
            how = "Click Cast. Right-click the bobber when it splashes."
        end
        self.empty:SetText(how)
        self.empty:SetShown(not folded and shown == 0)
        -- the height follows what shows (the game doesn't let it change in combat)
        if Combat() then return end
        local h
        if folded then
            h = -(self.foldY + shift) + PAD - 4
        elseif shown > 0 then
            h = -(self.listTop + shift) + shown * ROW_H + PAD
        else
            h = -(self.listTop + shift) + 20 + (self.empty:GetStringHeight() or 14) + PAD - 10
        end
        -- Miroga footer: Extravaganza line, End session
        local extra = not folded and ns.ExtravaganzaText and ns.ExtravaganzaText(event)
        self.extra:SetShown(extra and true or false)
        self.extraBtn:SetShown(extra and true or false)
        self.routeBtn:SetShown(extra and true or false)
        self.endBtn:SetShown(not folded and session ~= nil)
        if not folded then
            local top = h - PAD + 6
            if extra then
                self.extra:SetText(extra)
                self.extra:ClearAllPoints()
                self.extra:SetPoint("TOPLEFT", PAD, -top)
                top = top + (self.extra:GetStringHeight() or 14) + 4
                self.routeBtn.label:SetText("Route: " .. (ns.ROUTE_NAMES[ns.settings.fishRoute or "north"] or ns.ROUTE_NAMES.north))
                self.routeBtn:ClearAllPoints()
                self.routeBtn:SetPoint("TOPLEFT", PAD, -top)
                top = top + 26
            end
            if session then
                self.endBtn:ClearAllPoints()
                self.endBtn:SetPoint("TOPLEFT", PAD, -top)
                top = top + 26
            end
            h = top + PAD - 4
        end
        h = math.floor(h + 0.5)
        if math.abs((self:GetHeight() or 0) - h) > 0.5 then self:SetHeight(h) end
    end
    ns.Listen("LANGUAGE_CHANGED", function() f.zoneFor = false; if f:IsShown() then f:Refresh() end end)
    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Caught(id, n)
    local s = Store()
    if session then
        session.gained[id] = (session.gained[id] or 0) + n
    end
    s.life.gained[id] = (s.life.gained[id] or 0) + n
    local c = s.caught[id]
    if not c then
        c = { n = 0, first = time(), by = ns.CharName and ns.CharName(ns.Me and ns.Me()) or UnitName("player") }
        s.caught[id] = c
        if ns.FISH and ns.FISH.FISH and ns.FISH.FISH[id] then ns.Fire("FISH_NEW", id) end
    end
    c.n = c.n + n
end
ns.FishCaught = Caught -- (for the tests)

local function ZoneStat()
    local s = Store()
    local name = GetRealZoneText and GetRealZoneText() or "?"
    s.zones[name] = s.zones[name] or { casts = 0, escapes = 0 }
    return s.zones[name]
end

-- (the game can hide who cast it - a secret value, and comparing one is an error: asked about first)
ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spellID)
    if ns.AnySecret(unit, spellID) or unit ~= "player" or not On() then return end
    if not info.skill then ReadFishing() end
    if not IsFishingSpell(spellID) then return end
    fishing = true
    if ns.FishVeilWatch then ns.FishVeilWatch() end
    castAt = GetTime()
    reminded = 0
    Session()
    session.casts = session.casts + 1
    local l = Life()
    l.casts = l.casts + 1
    Beat()
    local z = ZoneStat()
    z.casts = z.casts + 1
    -- bags (almost) full: a catch with nowhere to go is lost - said at the cast, once a minute
    local free = FreeSlots()
    if free <= 2 and GetTime() - (EV.bagWarn or -60) >= 60 and UIErrorsFrame then
        EV.bagWarn = GetTime()
        UIErrorsFrame:AddMessage(free == 0 and "Bags full - your catch has nowhere to go." or ("Bags: %d free slot%s."):format(free, free == 1 and "" or "s"), 1, 0.6, 0.25)
    end
    Disarm()
    LootFlow.offAtLineIn = false --
    ModeOn()
    InteractOn()
    WatchMark()
    if On() and PoleOn() and not dismissed and Setting("fishBarAuto") and not wantShown then ns.ShowFishingBar() end
    RefreshBar()
end)

ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit, _, spellID)
    if ns.AnySecret(unit, spellID) or unit ~= "player" or not fishing then return end
    if spellID and not IsFishingSpell(spellID) then return end
    fishing = false
    UpdateMark()
    Beat()
    lastCastEnd = GetTime()
    local at = lastCastEnd
    -- the key goes back to casting a moment later: the release of the press that caught must not cast again
    C_Timer.After(0.4, function() if not fishing then InteractOff() end end)
    C_Timer.After(IDLE_END + 1, function()
        if fishing or lastCastEnd ~= at then return end
        if modeOn then ModeOff() end
        -- Miroga: 3 min without a cast ends the session too (summary in chat, the bar starts fresh)
        if session then ns.EndFishSession() end
    end)
    -- the bar was closed while this line was out: the sounds back now
    if LootFlow.offAtLineIn then
        LootFlow.offAtLineIn = false
        if modeOn and not barOpen then ModeOff() end
    end
    RefreshBar()
end)

-- what you catch: the loot of your line, once per catch (LOOT_READY comes before auto loot takes it;
-- LOOT_OPENED where the game has no LOOT_READY)
-- the loot window's items: { id, n } each; secret links are skipped, a secret count counts 1
local function LootItems()
    local list = {}
    for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local ok, link = pcall(GetLootSlotLink, slot)
        if ok and not (ns.AnySecret and ns.AnySecret(link)) and link then --
            local id = IDOf(link)
            local _, _, qty = GetLootSlotInfo(slot)
            if ns.AnySecret and ns.AnySecret(qty) then qty = nil end -- a secret count: 1
            if id then list[#list + 1] = { id = id, n = tonumber(qty) or 1 } end
        end
    end
    return list
end

local function OnLoot()
    if not On() or not (IsFishingLoot and IsFishingLoot()) then return end
    if GetTime() - lastLoot < 1 then return end
    lastLoot = GetTime()
    Session()
    session.catches = session.catches + 1
    local l = Life()
    l.catches = l.catches + 1
    -- how long the fish took to bite: from the cast to the catch (one cast's worth at most)
    local wait = castAt > 0 and GetTime() - castAt or nil
    if wait and wait > 0 and wait <= 30 then
        l.waits, l.waitN = l.waits + wait, l.waitN + 1
        session.waits, session.waitN = (session.waits or 0) + wait, (session.waitN or 0) + 1
    end
    Beat()
    local got = {}
    for _, e in ipairs(LootItems()) do
        local first = Store().caught[e.id] == nil
        Caught(e.id, e.n)
        got[#got + 1] = { id = e.id, n = e.n, first = first }
    end
    if #got > 0 then
        ns.FishAlert("catch")
        if Setting("fishRecap") then ns.FishRecap(got) end
    end
    RefreshBar()
end
ns.On("LOOT_READY", OnLoot)
ns.On("LOOT_OPENED", OnLoot)

-- 1.9.5 (a player's comment): a chest you fished up and open counts too - its loot and money go to the session.
-- Loot from an item in your bags, and after it one you caught this session (not a fish) is gone from your bags.
local chest
local function FromItem()
    if not GetLootSourceInfo then return true end
    local ok, guid = pcall(GetLootSourceInfo, 1)
    if not ok or (ns.AnySecret and ns.AnySecret(guid)) or guid == nil then return true end --
    return type(guid) == "string" and guid:find("^Item%-") ~= nil
end
local function OnOtherLoot()
    if not session or not On() or (IsFishingLoot and IsFishingLoot()) then return end
    if chest and GetTime() - chest.at < 1 then return end -- (LOOT_READY, then LOOT_OPENED)
    if not FromItem() then return end
    local fish = ns.FISH and ns.FISH.FISH or {}
    local counts = {}
    -- (the user: a player's comment "the loot from mollusks isn't counted") a clam you fished up is in the
    -- fish list, but you open it like a chest: its meat and pearls count too
    local OPENS = { [7973] = true, [5523] = true, [5524] = true, [15874] = true }
    for id, n in pairs(session.gained) do
        if n > 0 and (not fish[id] or OPENS[id]) then counts[id] = ItemCount(id) end
    end
    if not next(counts) then return end
    local items = LootItems()
    chest = { counts = counts, items = items, money = GetMoney and GetMoney() or 0, at = GetTime() }
end
ns.On("LOOT_READY", OnOtherLoot)
ns.On("LOOT_OPENED", OnOtherLoot)
local function ChestOpened()
    local c = chest
    if not c then return end
    if not session or GetTime() - c.at > 15 then chest = nil; return end
    local gone = false
    for id, n in pairs(c.counts) do
        if ItemCount(id) < n then gone = true end
    end
    if not gone then return end
    chest = nil
    for _, e in ipairs(c.items) do session.gained[e.id] = (session.gained[e.id] or 0) + e.n end
    local money = (GetMoney and GetMoney() or 0) - c.money
    if money > 0 then session.money = (session.money or 0) + money end
    RefreshBar()
end
ns.FishChestCheck = ChestOpened -- (for the tests)
ns.On("BAG_UPDATE_DELAYED", ChestOpened)
ns.On("LOOT_CLOSED", function() C_Timer.After(0.5, ChestOpened) end)
ns.On("CHAT_MSG_SKILL", function() ReadFishing(); RefreshBar() end)

-- the game's own words: a fish that got away, and the skill a zone needs ("Requires Fishing 205")
local function Pattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local p = fmt:gsub("%%%d%$", "%%"):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    p = p:gsub("%%d", "(%%d+)"):gsub("%%s", "(.+)")
    return "^" .. p .. "$"
end
ns.On("UI_ERROR_MESSAGE", function(_, msg)
    if not On() or type(msg) ~= "string" or (ns.AnySecret and ns.AnySecret(msg)) then return end
    if msg == _G.ERR_FISH_ESCAPED or msg == _G.FISH_ESCAPED then
        if session then session.escapes = session.escapes + 1 end
        local l = Life()
        l.escapes = l.escapes + 1
        local z = ZoneStat()
        z.escapes = z.escapes + 1
        ns.FishAlert("escape")
        return
    end
    local p = Pattern(_G.SPELL_FAILED_FISHING_TOO_LOW)
    local need = p and tonumber(msg:match(p))
    if need then Store().need[GetRealZoneText and GetRealZoneText() or "?"] = need end
end)

ns.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    if slot == MAIN or slot == OFF then
        local now = Link(slot)
        if held[slot] and held[slot] ~= now then recent[slot] = { link = held[slot], at = GetTime() } end
        held[slot] = now
        local pole = PoleOn()
        local swap = Swap()
        if pole and swap[MAIN] == nil then
            -- a pole you put on yourself: what you held a moment ago comes back with "Weapons"
            local function Was(s) local r = recent[s]; return r and GetTime() - r.at < 3 and r.link or nil end
            local main = Was(MAIN)
            if main and not IsPole(IDOf(main)) then
                swap[MAIN] = main
                -- (a player: the off hand never came back) the game may report slot 16 before 17: the
                -- off hand it took is still the one we held
                swap[OFF] = Was(OFF) or (not Link(OFF) and held[OFF]) or false
            end
        elseif pole and slot == OFF and swap[OFF] == false then
            -- slot 17's news after slot 16's: the off hand that just left
            local r = recent[OFF]
            if r and GetTime() - r.at < 3 and r.link and not IsPole(IDOf(r.link)) then swap[OFF] = r.link end
        elseif not pole and slot == MAIN and next(swap) then
            -- the pole came off: fishing's over - your other fishing gear comes off too (out of combat)
            swap[MAIN], swap[OFF] = nil, nil
            -- (a fight that came while you fished: only weapons now - /mu > Fishing)
            if next(swap) then GearBack(fought) end
        end
        if not pole then
            if fishing then fishing = false end
            if modeOn then ModeOff() end
            -- (1.9.5: the session goes on - End session or a long break ends it)
        end
        AutoShow()
        UpdateLure()
    end
    RefreshBar()
end)

ns.On("PLAYER_REGEN_DISABLED", function()
    -- (this comes just before the game locks its buttons for the fight)
    if armed then ClearOverrideBindings(easyOwner); armed, pressed, holdToken = false, false, nil end
    interactToken = nil
    if interacting then ClearOverrideBindings(interactOwner); interacting = false end
    if keysOn or keysJump or keysLure or keysGear then
        ClearOverrideBindings(keysOwner)
        keysOn, keysJump, keysLure, keysGear, barKey = nil, nil, nil, nil, nil
    end
    -- (the line still out after the fight: the key catches again)
    if fishing then Later("interactOn", InteractOn) end
    -- a fight ends the fishing: your own sounds and settings back now, before the lockdown (the next
    -- cast raises the splash again)
    if modeOn and Restore(nil, true) then modeOn, LootFlow.offPending = false, false end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    local todo = afterCombat
    afterCombat = {}
    -- (/mu > Fishing) a fight that came while you fished is over: your fishing gear back on, to keep fishing -
    -- the rest of your combat gear needn't go on now
    local wasFight = fought
    fought = false
    local back = wasFight and Setting("fishAfterFight") and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
    if back then todo.gear, todo.offhand = nil, nil end -- (the pole goes on again - no off hand)
    for _, fn in pairs(todo) do fn() end
    if LootFlow.offPending and not fishing then ModeOff() end -- one the fight put off
    if back then GearOn() end
    ApplyKeys()
    RefreshBar()
end)

ns.On("BAG_UPDATE_DELAYED", function()
    UpdateLure()
    UpdateFood()
    if Setting("fishAutoLure") then UpdateCast() end
    RefreshBar()
end)
ns.On("SKILL_LINES_CHANGED", function() ReadFishing(); UpdateCast(); UpdateLure(); RefreshBar() end)
ns.On("SPELLS_CHANGED", function() UpdateCast() end)
ns.On("PLAYER_LEVEL_UP", function() C_Timer.After(1, function() UpdateFood(); RefreshBar() end) end)
ns.On("UNIT_INVENTORY_CHANGED", function(unit)
    if unit ~= "player" then return end
    -- (a lure on your pole, or one that ran out: the cast with or without one first)
    if Setting("fishAutoLure") then UpdateCast() end
    RefreshBar()
end)
ns.On("ZONE_CHANGED_NEW_AREA", RefreshBar)
ns.On("PLAYER_LOGOUT", function()
    -- the settings go back before the game saves them
    -- whatever is still ours, modeOn or not (a /reload, a logout)
    if modeOn or next(Store().cvars) then Restore(nil, true) end
    if ns.FishVeil then ns.FishVeil(false) end
end)

-- turned on / off in Settings
ns.Listen("FISHING_SETTINGS", function()
    if not On() then
        Disarm()
        InteractOff()
        if modeOn then ModeOff() end
    elseif modeOn then
        ModeOn()
    end
    UpdateCast()
    AutoShow()
    ApplyShown() -- (fishing without the bar: in or out of sight)
    ApplyKeys()
    UpdateMark()
    if ns.FishVeilWatch then ns.FishVeilWatch() end
    RefreshBar()
end)

-- One fishing key, the one /mu > Fishing shows: the game's Key Bindings no longer list one of ours, so a key
-- left bound there from before (it would still cast, unseen) is let go - only that key, nothing else of yours.
local function ForgetGameBinding()
    if not (GetBindingKey and SetBinding) then return end
    if Combat() then return Later("forgetBinding", ForgetGameBinding) end
    local k1, k2 = GetBindingKey(CAST_BINDING)
    if not k1 then return end
    for _, k in ipairs({ k1, k2 or false }) do
        if k then pcall(SetBinding, k) end
    end
    if SaveBindings and GetCurrentBindingSet then pcall(SaveBindings, GetCurrentBindingSet()) end
end
ns.FishForgetGameBinding = ForgetGameBinding

ns.On("PLAYER_LOGIN", function()
    local s = Store()
    -- settings left changed by a crash while fishing: back as they were
    if next(s.cvars) then Restore(nil, true, 6 * 3600) end
    -- no ForgetGameBinding() any more: since the game's Key Bindings list the fishing button
    -- again (Bindings.xml) - it erased a controller button a player had bound there at every login, with a
    -- SetBinding + SaveBindings from our code while the Controller UI's own bindings were being set up

    for _, slot in ipairs({ MAIN, OFF }) do held[slot] = Link(slot) end
    -- the swap only stands while a pole is on
    if not PoleOn() then s.swap[ns.charKey] = nil end
    MakeCast()
    HookWorld()
    ReadFishing()
    UpdateCast()
    if ns.FishVeilWatch then ns.FishVeilWatch() end
end)

ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    local s = Store()
    local saved = s.sessions[ns.charKey]
    if isReload and type(saved) == "table" and type(saved.gained) == "table" and saved.start then
        session = saved
        session.escapes = session.escapes or 0
        session.seconds, session.waits, session.waitN = session.seconds or 0, session.waits or 0, session.waitN or 0
    elseif isLogin then
        s.sessions[ns.charKey] = nil
        session = nil
    end
    C_Timer.After(1, function() ReadFishing(); UpdateCast(); AutoShow() end)
end)

---------------------------------------------------------------------------
-- Rank names by the highest skill you can reach (Apprentice 75 ... Artisan 300)
---------------------------------------------------------------------------
function ns.FishRank(max)
    if not max or max <= 0 then return nil end
    if max <= 75 then return "Apprentice" elseif max <= 150 then return "Journeyman" elseif max <= 225 then return "Expert" end
    return "Artisan"
end

---------------------------------------------------------------------------
-- Alert sounds (/mu > Fishing): the game's own sounds, through its main volume
---------------------------------------------------------------------------
local ALERTS = {
    catch = { "fishSndCatch", "IG_QUEST_LIST_COMPLETE", 878 },
    escape = { "fishSndEscape", "IG_QUEST_FAILED", 847 },
    remind = { "fishSndRemind", "READY_CHECK", 8960 },
    event = { "fishSndEvent", "RAID_WARNING", 8959 },
}
function ns.FishAlert(kind, test)
    local a = ALERTS[kind]
    if not a or not (test or (On() and ns.settings[a[1]] == true)) then return end
    local id = (SOUNDKIT and SOUNDKIT[a[2]]) or a[3]
    if PlaySound and id then pcall(PlaySound, id, "Master") end
end

-- the Fishing Extravaganza: ten minutes before, and as it starts - once each, with the sound (/mu > Fishing)
-- called by AnglerCore's event timer (10 min before, at the start), not by a ticker of its own
function ns.OnEventWake() ns.FishEventAlert() end
function ns.FishEventAlert()
    if not (On() and ns.settings.fishSndEvent == true and ns.ExtravaganzaState) then return end
    local ok, state, mins = pcall(ns.ExtravaganzaState)
    if not ok or not state then return end
    local s = Store()
    s.told = s.told or {}
    local day = date("%Y-%m-%d")
    if state == "next" and mins and mins <= 10 and s.told.soon ~= day then
        s.told.soon = day
        ns.Print(ns.ChatText(("The Fishing Extravaganza starts in %d minutes - Stranglethorn Vale."):format(math.max(1, mins))))
        ns.FishAlert("event")
    elseif state == "on" and s.told.on ~= day then
        s.told.on, s.told.soon = day, day
        ns.Print(ns.ChatText("The Fishing Extravaganza is on - Stranglethorn Vale. The first to bring the Tastyfish wins."))
        ns.FishAlert("event")
    end
end

---------------------------------------------------------------------------
-- What you caught: a card for a moment (/mu > Fishing) - above the fishing bar when it's open, else high in
-- the middle of your screen. A heading (YOUR CATCH, and how many this session), then each catch: its icon in a
-- slot, its name in its quality's colour, how many, and below it "First catch!" or what it's worth. It slides in,
-- stays a few seconds and fades. Just a picture: the mouse goes through it.
---------------------------------------------------------------------------
local recap
local RECAP_ROW, RECAP_TOP, RECAP_SLOT = 34, 36, 28
local function Slot(parent)
    local s = CreateFrame("Frame", nil, parent, ns.BACKDROP)
    s:SetSize(RECAP_SLOT, RECAP_SLOT)
    ns.Style(s, C.panel2, C.border)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", 2, -2)
    s.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return s
end
-- an item's quality colour - nothing for the plain white ones (the card keeps its own colours for them)
local function QualityRGB(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local q = get and select(3, get(id))
    local qc = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if qc then return qc.r, qc.g, qc.b end
end
local function MakeRecap()
    local f = CreateFrame("Frame", "MirogaUtilitiesFishRecap", UIParent, ns.BACKDROP)
    f:SetSize(260, 80)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(false)
    ns.Style(f, C.bg)
    -- a coloured bar down the left: the quality of the first catch
    f.bar = f:CreateTexture(nil, "ARTWORK")
    f.bar:SetWidth(3)
    f.bar:SetPoint("TOPLEFT", 6, -7)
    f.bar:SetPoint("BOTTOMLEFT", 6, 7)
    -- the heading
    f.title = ns.Text(f, 11, C.gold)
    f.title:SetPoint("TOPLEFT", 20, -11)
    f.count = ns.Text(f, 10, C.muted)
    f.count:SetPoint("TOPRIGHT", -14, -12)
    f.count:SetJustifyH("RIGHT")
    f.line = f:CreateTexture(nil, "ARTWORK")
    f.line:SetHeight(1)
    f.line:SetPoint("TOPLEFT", 20, -RECAP_TOP + 6)
    f.line:SetPoint("TOPRIGHT", -14, -RECAP_TOP + 6)
    f.line:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
    f.rows = {}
    for i = 1, 4 do
        local r = CreateFrame("Frame", nil, f)
        r:SetHeight(RECAP_ROW)
        r:SetPoint("TOPLEFT", 18, -RECAP_TOP - (i - 1) * RECAP_ROW)
        r:SetPoint("TOPRIGHT", -14, -RECAP_TOP - (i - 1) * RECAP_ROW)
        r.slot = Slot(r)
        r.slot:SetPoint("LEFT", 0, 0)
        r.icon = r.slot.icon
        r.text = ns.Text(r, 12, C.text)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r.tag = ns.Text(r, 10, C.gold)
        r.tag:SetJustifyH("LEFT")
        r.n = ns.Text(r, 12, C.text)
        r.n:SetPoint("RIGHT", 0, 0)
        r.n:SetJustifyH("RIGHT")
        f.rows[i] = r
    end
    f:SetScript("OnUpdate", function(self)
        local now = GetTime()
        -- in: up and into sight
        local t = now - (self.born or now)
        if t < 0.2 then
            local k = t / 0.2
            self:SetAlpha(k)
            self:ClearAllPoints()
            self:SetPoint(self.at[1], self.at[2], self.at[3], self.at[4], self.at[5] - 10 * (1 - k))
            return
        elseif not self.landed then
            self.landed = true
            self:ClearAllPoints()
            self:SetPoint(unpack(self.at))
            self:SetAlpha(1)
        end
        -- out: it fades
        local left = (self.till or 0) - now
        if left <= 0 then self:Hide() elseif left < 0.6 then self:SetAlpha(left / 0.6) end
    end)
    f:Hide()
    return f
end
function ns.FishRecap(got)
    recap = recap or MakeRecap()
    local f = recap
    -- (a card still in sight just changes what it says: it doesn't slide in again)
    local again = f:IsShown() and f.landed
    f:SetScale(BarScale())
    if bar and bar:IsShown() then
        f.at = { "BOTTOM", bar, "TOP", 0, 8 }
    else
        f.at = { "TOP", UIParent, "TOP", 0, -150 }
    end
    f:ClearAllPoints()
    f:SetPoint(unpack(f.at))
    ns.SetUpper(f.title, "Your catch")
    f.count:SetText(session and session.catches > 0 and ("%d this session"):format(session.catches) or "")
    local wide, n = 0, math.min(#got, #f.rows)
    for i, r in ipairs(f.rows) do
        local e = got[i]
        if e and i <= n then
            r.icon:SetTexture(ns.ItemIcon(e.id))
            local cr, cg, cb = QualityRGB(e.id)
            if i == 1 then
                local a = C.accent
                f.bar:SetColorTexture(cr or a[1], cg or a[2], cb or a[3], 0.95)
            end
            r.text:SetWidth(0)
            r.tag:SetWidth(0)
            local tp, _, tfl = r.text:GetFont() -- back to its size (a long name made it smaller)
            r.text:SetFont(tp or STANDARD_TEXT_FONT, 12, tfl or "")
            r.text:SetText(ns.ItemName(e.id) or "...")
            if cr then r.text:SetTextColor(cr, cg, cb) else r.text:SetTextColor(unpack(C.text)) end
            r.n:SetText(e.n > 1 and ("x" .. e.n) or "")
            -- below the name: a first catch, or what it's worth
            local value = ns.FishValue and ns.FishValue(e.id)
            if e.first then
                r.tag:SetText("First catch!")
                r.tag:SetTextColor(unpack(C.gold))
            else
                r.tag:SetText(value and value > 0 and ns.Money(value * e.n) or "")
                r.tag:SetTextColor(unpack(C.muted))
            end
            r.text:ClearAllPoints()
            r.tag:ClearAllPoints()
            if r.tag:GetText() ~= "" then
                r.text:SetPoint("BOTTOMLEFT", r.slot, "RIGHT", 9, 1)
                r.tag:SetPoint("TOPLEFT", r.slot, "RIGHT", 9, -2)
            else
                r.text:SetPoint("LEFT", r.slot, "RIGHT", 9, 0)
            end
            local w = RECAP_SLOT + 9 + math.max(r.text:GetStringWidth() or 0, r.tag:GetStringWidth() or 0)
                + ((r.n:GetText() or "") ~= "" and 12 + (r.n:GetStringWidth() or 0) or 0)
            wide = math.max(wide, w)
            r:Show()
        else
            r:Hide()
        end
    end
    local head = 20 + (f.title:GetStringWidth() or 0) + 16 + (f.count:GetStringWidth() or 0) + 14
    local width = math.max(220, math.min(380, math.max(head, wide + 18 + 14)))
    f:SetSize(width, RECAP_TOP + n * RECAP_ROW + 8)
    -- a very long name gets smaller (down to 9) before the count - it isn't cut any more
    for _, r in ipairs(f.rows) do
        if r:IsShown() then
            local room = width - 18 - 14 - RECAP_SLOT - 9
                - ((r.n:GetText() or "") ~= "" and 12 + (r.n:GetStringWidth() or 0) or 0)
            local tp, _, tfl = r.text:GetFont()
            for s = 11, 9, -1 do
                if (r.text:GetStringWidth() or 0) <= room then break end
                r.text:SetFont(tp or STANDARD_TEXT_FONT, s, tfl or "")
            end
            if (r.text:GetStringWidth() or 0) > room then r.text:SetWidth(room) end
            if (r.tag:GetStringWidth() or 0) > room then r.tag:SetWidth(room) end
        end
    end
    if again then
        f.born = GetTime() - 1
        f:SetAlpha(1)
    else
        f.born, f.landed = GetTime(), false
        f:SetAlpha(0)
    end
    f.till = GetTime() + 4
    f:Show()
end

---------------------------------------------------------------------------
-- The game's interface out of sight while you fish (/mu > Fishing): the water, the fishing bar, and what you
-- keep (the chat, the minimap). Only how it looks - nothing moves. It's back for a fight, a menu, your bags,
-- the map or any window you open, and once you stop.
---------------------------------------------------------------------------
local veilOn, veilAlpha, chatUntil = false, 1, 0
local kept = {} -- [frame] = how it was (our "keep showing" undone afterwards)
local LINE_GRACE = 8 -- "while you cast": still hidden this long after your line comes in, for the next cast
-- (a player: "a quick flash of the entire UI when it loots") the loot window no longer brings it all
-- back: it shows over the hidden interface (Keepers, below)
local OPEN = { "GameMenuFrame", "WorldMapFrame", "StaticPopup1", "SettingsPanel", "InterfaceOptionsFrame",
    "VideoOptionsFrame", "KeyBindingFrame", "MirogaUtilitiesPanel", "CinematicFrame", "MovieFrame", "ReadyCheckFrame",
    "ContainerFrameCombinedBags", "ItemTextFrame", "ColorPickerFrame" }
local function PanelOpen()
    if GetUIPanel then
        for _, side in ipairs({ "left", "center", "right", "doublewide", "fullscreen" }) do
            if GetUIPanel(side) then return true end
        end
    end
    for _, name in ipairs(OPEN) do
        local fr = _G[name]
        if type(fr) == "table" and fr.IsShown and fr:IsShown() then return true end
    end
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local fr = _G["ContainerFrame" .. i]
        if fr and fr.IsShown and fr:IsShown() then return true end
    end
    return false
end
-- the veil's time: casting (plus LINE_GRACE) or the bar wanted open; the watch runs only then
local function VeilActive()
    local mode = On() and ns.settings.fishHideUI or "never"
    if mode == "line" then return fishing or (lastCastEnd > 0 and GetTime() - lastCastEnd < LINE_GRACE) end
    return mode == "bar" and wantShown
end
local function VeilWanted()
    if not VeilActive() then return false end
    if ns.settings.fishHideUI == "bar" and not (bar ~= nil and bar:IsShown() and PoleOn()) then return false end
    return not (Combat() or (UnitAffectingCombat and UnitAffectingCombat("player"))
        or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or PanelOpen())
end
local function ChatShown()
    local chat = ns.settings.fishHideChat or "show"
    return chat == "show" or ChatFrameUtil.GetActiveWindow() ~= nil or (chat == "whisper" and GetTime() < chatUntil)
end
local function Keepers()
    -- (the bobber's mark too: it hangs on the screen, not on the bobber's nameplate)
    local list = { bar, recap, markFrame, _G.GameTooltip, _G.ItemRefTooltip }
    if ChatShown() then
        list[#list + 1] = _G.GeneralDockManager
        list[#list + 1] = _G.ChatFrameMenuButton
        list[#list + 1] = _G.ChatFrameChannelButton
        for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
            list[#list + 1] = _G["ChatFrame" .. i]
            list[#list + 1] = _G["ChatFrame" .. i .. "Tab"]
            list[#list + 1] = _G["ChatFrame" .. i .. "EditBox"]
        end
    end
    if ns.settings.fishKeepMinimap then list[#list + 1] = _G.MinimapCluster end
    -- the loot window, and other pop-ups:
    -- in sight over the hidden interface - one unseen still caught the clicks in the middle of the screen
    list[#list + 1] = _G.LootFrame
    return list
end
local function Keep(fr, on)
    if on then
        if kept[fr] == nil then
            kept[fr] = fr.IsIgnoringParentAlpha and fr:IsIgnoringParentAlpha() or false
            fr:SetIgnoreParentAlpha(true)
        end
    elseif kept[fr] ~= nil then
        fr:SetIgnoreParentAlpha(kept[fr])
        kept[fr] = nil
    end
end
local keptKey -- what the kept set was built from: unchanged = nothing to redo
function ns.FishVeil(want)
    if not (UIParent and UIParent.SetIgnoreParentAlpha) then return end
    if want then
        local key = tostring(ChatShown()) .. tostring(recap) .. tostring(markFrame) .. tostring(ns.settings.fishKeepMinimap)
        if veilOn and key == keptKey then return end
        keptKey = key
        local keep = {}
        for _, fr in pairs(Keepers()) do
            if type(fr) == "table" and fr.SetIgnoreParentAlpha then keep[fr] = true end
        end
        for fr in pairs(kept) do if not keep[fr] then Keep(fr, false) end end
        for fr in pairs(keep) do Keep(fr, true) end
        if not veilOn then
            veilOn = true
            local a = UIParent:GetAlpha()
            veilAlpha = (a and a > 0) and a or 1
            UIParent:SetAlpha(0)
        end
    elseif veilOn then
        veilOn, keptKey = false, nil
        UIParent:SetAlpha(veilAlpha or 1)
        for fr in pairs(kept) do Keep(fr, false) end
    end
end
-- a look five times a second, only from a cast or the bar showing until the veil is no longer wanted
-- (woken by ns.FishVeilWatch: cast start, bar shown, settings); idle otherwise
local veilWatch = CreateFrame("Frame")
local veilWait = 0
local function VeilTick(self, dt)
    veilWait = veilWait + (dt or 0)
    if veilWait < 0.2 then return end
    veilWait = 0
    ns.FishVeil(VeilWanted())
    if not veilOn and not VeilActive() then self:SetScript("OnUpdate", nil) end
end
function ns.FishVeilWatch()
    local mode = On() and ns.settings.fishHideUI or "never"
    if mode == "line" or mode == "bar" then
        veilWatch:SetScript("OnUpdate", VeilTick)
    else
        veilWatch:SetScript("OnUpdate", nil)
        ns.FishVeil(false)
    end
end
-- a fight: everything back at once (this comes just before the game locks its frames)
ns.On("PLAYER_REGEN_DISABLED", function() ns.FishVeil(false) end)
-- (/mu > Fishing: the chat hidden until someone whispers - then it shows for half a minute)
local function Whispered() chatUntil = GetTime() + 30 end
ns.On("CHAT_MSG_WHISPER", Whispered)
ns.On("CHAT_MSG_BN_WHISPER", Whispered)

-- (for the tests)
ns.FishTest = {
    Arm = Arm, Disarm = Disarm, Armed = function() return armed end, EasyReady = EasyReady,
    Interacting = function() return interacting end, ModeOn = ModeOn, ModeOff = ModeOff,
    Fishing = function() return fishing end, Bar = function() return bar end, GearPlan = GearPlan,
    GearOn = GearOn, GearBack = GearBack, Fought = function() return fought end, Sets = Sets,
    Swap = Swap, Info = function() return info end,
    Recap = function() return recap end, Reminded = function() return reminded end,
    Mark = function() return markFrame end,
    Keys = function() return keysOn, keysJump, keysLure, keysGear end,
    VeilWanted = VeilWanted,
    VeilWatching = function() return veilWatch:GetScript("OnUpdate") ~= nil end,
    VeilTick = function(dt) VeilTick(veilWatch, dt) end, Second = function() return Second() end,
}
