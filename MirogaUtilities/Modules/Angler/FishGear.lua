-- Fishing gear: your fishing items go on as soon as a fishing pole is in your hands (put on by you or by the bar),
-- and exactly what you wore before comes back when you end the session on the bar, take the pole off or take up a
-- weapon instead (that weapon stays). What you wore is saved per character just before a slot changes, never
-- overwritten while you fish, and each slot is let go only once it shows that item again - so a /reload, a logout,
-- a fight or full bags never lose it. Works with Mount gear: while you ride, its riding items stay and it is told
-- what to put back when you get off.
-- Light: no polling; a 0.5 s watch runs only while a swap is under way.
local _, root = ...
local ns = root.Angler
local MAIN, OFF = 16, 17
local STEP, TRIES = 0.5, 6

-- every slot an item can help fishing in (no shirt, tabard, off hand: the pole takes both hands)
local SLOTS = { MAIN, 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14 }
ns.FISH_GEAR_SLOTS = SLOTS
local FITS = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [15] = "INVTYPE_CLOAK",
    [5] = "INVTYPE_CHEST", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND", [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS",
    [8] = "INVTYPE_FEET", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER", [13] = "INVTYPE_TRINKET", [14] = "INVTYPE_TRINKET" }

local function On() return ns.settings and ns.settings.fishing ~= false end
local function Setting(key) return On() and ns.settings[key] ~= false end
local function Link(slot) return GetInventoryItemLink("player", slot) end
local function ID(link) return link and tonumber(tostring(link):match("item:(%-?%d+)")) end
local function Pole(link) return link and ns.IsFishingPole(ID(link)) or false end
local function Locked(slot) return IsInventoryItemLocked and IsInventoryItemLocked(slot) end
local function Combat() return InCombatLockdown() or UnitAffectingCombat("player") end

-- one item exactly: ID, enchant, gems, suffix, unique ID - not the level the link was made at
local function Key(link)
    local s = link and tostring(link):match("item:([%-%d:]*)")
    if not s then return nil end
    local parts = {}
    for v in (s .. ":"):gmatch("([^:]*):") do
        parts[#parts + 1] = v == "0" and "" or v
        if #parts == 8 then break end
    end
    for i = #parts + 1, 8 do parts[i] = "" end
    return table.concat(parts, ":")
end

local function Bags(fn) -- fn(bag, slot, link): true stops
    local num, get = C_Container.GetContainerNumSlots, C_Container.GetContainerItemLink
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for s = 1, num(bag) or 0 do
            if fn(bag, s, get(bag, s)) then return end
        end
    end
end
-- where that very item lies in your bags; else one of the same kind (loose = true)
local function Find(want)
    local key, id, hit, loose = Key(want), ID(want), nil, nil
    Bags(function(bag, s, l)
        if not l then return end
        if Key(l) == key then hit, loose = { bag, s }, false; return true end
        if not hit and ID(l) == id then hit, loose = { bag, s }, true end
    end)
    if hit then return hit[1], hit[2], loose end
end
local function FreeBagSlot() -- an empty slot in a plain bag (not a quiver or herb bag)
    local found
    Bags(function(bag, s, l)
        if l then return end
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then found = { bag, s }; return true end
    end)
    if found then return found[1], found[2] end
end

-- the slot shows that item (false: empty). A copy with another enchant counts only when the exact one is gone.
local function Same(slot, want)
    local now = Link(slot)
    if not want then return now == nil end
    if not now then return false end
    if Key(now) == Key(want) then return true end
    if ID(now) ~= ID(want) then return false end
    local bag, _, loose = Find(want)
    return not (bag and not loose)
end
local function TwoHanded(link)
    return link ~= nil and select(4, C_Item.GetItemInfoInstant(ID(link))) == "INVTYPE_2HWEAPON"
end

---------------------------------------------------------------------------
-- Saved, per character
--   settings.fishGearItems: [slot] = link - your fishing items (/mu > Fishing)
--   MirogaAnglerDB.fishing.gear[char]: on (fishing gear wanted), orig ([slot] = link or false: what you wore),
--   want ([slot] = link: the fishing items that went on)
---------------------------------------------------------------------------
local function Items()
    ns.settings.fishGearItems = ns.settings.fishGearItems or {}
    return ns.settings.fishGearItems
end
local function G()
    local s = ns.FishStore()
    s.gear = s.gear or {}
    local g = s.gear[ns.charKey]
    if not g then
        g = { orig = {}, want = {} }
        s.gear[ns.charKey] = g
        -- 1.95 and before: what goes back on lay in .swap
        local old = s.swap and s.swap[ns.charKey]
        if old then for slot, l in pairs(old) do g.orig[slot] = l end end
        g.on = old ~= nil and next(old) ~= nil and ns.FishingPoleOn() or nil
    end
    if s.swap then s.swap[ns.charKey] = nil; if not next(s.swap) then s.swap = nil end end
    s.sets = nil -- (never had a page to fill them)
    return g
end

function ns.FishGearItem(slot) local l = Items()[slot]; return ID(l), l end
-- true when it fits the slot (nil clears it)
function ns.SetFishGearItem(slot, id, link)
    if id then
        local fits
        if slot == MAIN then fits = ns.IsFishingPole(id)
        else
            local loc = select(4, C_Item.GetItemInfoInstant(id))
            fits = loc == FITS[slot] or (slot == 5 and loc == "INVTYPE_ROBE")
        end
        if not fits then return false end
    end
    Items()[slot] = id and (link or ("item:" .. id)) or nil
    return true
end

---------------------------------------------------------------------------
-- Mount gear: while you ride, its items rule its slots
---------------------------------------------------------------------------
local function MG() local mg = root.MountGear; return mg and mg.on and mg or nil end
-- Mount gear's riding item is in this slot: riding (Mount gear's say) or just got off (its own comes back now)
local function MountItemIn(slot)
    local mg = MG()
    return mg and mg.Item(slot) ~= nil and GetInventoryItemID("player", slot) == mg.Item(slot) and mg or nil
end
-- a change Mount gear made: its riding item, or what it keeps for you there
local function MountChange(slot, now)
    local mg = MG()
    if not (mg and mg.Item(slot) and now) then return false end
    local own = mg.Own(slot)
    return ID(now) == mg.Item(slot) or (own and Key(own) == Key(now)) or false
end

local function IsFishingItem(slot, link)
    local id = ID(link)
    if not id then return false end
    if slot == MAIN then return ns.IsFishingPole(id) end
    local F, mine, put = ns.FISH or {}, Items()[slot], G().want[slot]
    return (mine and ID(mine) == id) or (F.GEAR and F.GEAR[id] ~= nil) or (put and ID(put) == id) or false
end

---------------------------------------------------------------------------
-- What goes on: { [slot] = link }. Your items (/mu > Fishing) where you set one; nothing set for your armour: the
-- best fishing hat and boots in your bags. The pole: yours, else the best one you may use.
---------------------------------------------------------------------------
local function Plan(withPole)
    local F, plan = ns.FISH or {}, {}
    local skill = ns.FishingSkill() or 0
    local level = UnitLevel("player") or 60
    local mine, armour = Items(), false
    for _, slot in ipairs(SLOTS) do
        local l = mine[slot]
        if l and slot ~= MAIN then armour = true end
        if l and (slot ~= MAIN or withPole) and (Same(slot, l) or Find(l)) then plan[slot] = l end
    end
    local bags = ns.FishBagItems()
    if withPole and not plan[MAIN] then
        -- POLES[id] = { + Fishing, Fishing needed, level needed } (FishData.lua)
        local function Bonus(id) local p = F.POLES and F.POLES[id]; return p and p[1] or 0 end
        local function Usable(id) local p = F.POLES and F.POLES[id]; return not p or (skill >= (p[2] or 0) and level >= (p[3] or 0)) end
        local cur = GetInventoryItemID("player", MAIN)
        local best = ns.IsFishingPole(cur) and cur or nil
        for _, l in ipairs(bags) do
            local id = ID(l)
            if ns.IsFishingPole(id) and Usable(id) and (not best or Bonus(id) > Bonus(best)) then best, plan[MAIN] = id, l end
        end
    end
    if not armour then
        -- GEAR[id] = { slot, + Fishing, Fishing needed, level needed }
        for _, l in ipairs(bags) do
            local g = F.GEAR and F.GEAR[ID(l)]
            if g and skill >= (g[3] or 0) and level >= (g[4] or 0) then
                local slot = g[1]
                local have = plan[slot] or Link(slot)
                local hg = have and F.GEAR[ID(have)]
                if not hg or (hg[2] or 0) < (g[2] or 0) then plan[slot] = l end
            end
        end
    end
    return plan
end

---------------------------------------------------------------------------
-- The swap: Sync looks at every slot in play and takes one step where it differs; a light watch runs it again
-- every 0.5 s until all is in place, and stops by itself. A slot is tried a few times at most; full bags and a
-- missing item wait for your bags to change. Armour waits for the fight's end, weapons don't.
---------------------------------------------------------------------------
local mine = {}     -- [slot] = what we just put there (link, false: emptied) - to tell our changes from yours
local tries = {}    -- [slot] = attempts this round
local blocked = {}  -- [slot] = "bags" | "missing" | "failed"
local said = {}     -- what the chat was told this round
local fought = false -- a fight came while you held your pole: your weapons went on
local held, recent = {}, {} -- [16/17] = link now / { link or false, at }: what just left the hand
local watch = CreateFrame("Frame")
local wait = 0

local function Say(key, text) if not said[key] then said[key] = true; ns.Print(ns.ChatText(text)) end end
local function Name(l) return ns.ItemName(ID(l)) or (l and tostring(l):match("%[(.-)%]")) or "an item" end

local function Equip(want, slot)
    if slot == MAIN and Pole(want) then (C_Item.EquipItemByName or EquipItemByName)(want, slot); return true end -- the game clears the off hand
    local bag, s = Find(want)
    if not bag then return false end
    C_Container.PickupContainerItem(bag, s)
    if not CursorHasItem() then return false end
    if C_PaperDollInfo and C_PaperDollInfo.CursorCanGoInSlot and not C_PaperDollInfo.CursorCanGoInSlot(slot) then
        ClearCursor()
        return false
    end
    PickupInventoryItem(slot) -- what was there goes where this came from
    return true
end

-- one step for a slot: "wait" (look again in a moment) or "blocked"
local function Put(slot, want)
    if (tries[slot] or 0) >= TRIES then
        blocked[slot] = "failed"
        Say("failed" .. slot, (want and "%s would not go on" or "%s would not come off"):format(Name(want or Link(slot)))
            .. " - try it yourself; what you wore is still kept in mind.")
        return "blocked"
    end
    if Locked(slot) or GetCursorInfo() then return "wait" end -- a swap under way, or something on your cursor
    if want then
        if not Find(want) then
            blocked[slot] = "missing"
            Say("missing" .. slot, ("%s is not in your bags - it goes on once it is back."):format(Name(want)))
            return "blocked"
        end
        if slot == MAIN and Pole(want) and Link(OFF) and not FreeBagSlot() then
            blocked[slot] = "bags"
            Say("bags", "Make room for one item in your bags first - your off hand goes there.")
            return "blocked"
        end
        Equip(want, slot)
    else
        local bag, s = FreeBagSlot()
        if not bag then
            blocked[slot] = "bags"
            Say("bags", ("No room in your bags for %s - it comes off once there is."):format(Name(Link(slot))))
            return "blocked"
        end
        PickupInventoryItem(slot)
        if CursorHasItem() then C_Container.PickupContainerItem(bag, s) end
    end
    tries[slot] = (tries[slot] or 0) + 1
    mine[slot] = want or false
    return "wait"
end

local function Tick(_, dt)
    wait = wait - dt
    if wait <= 0 then wait = STEP; ns.FishGearSync() end
end

function ns.FishGearSync()
    if not ns.db then return end
    local g = G()
    local again = false
    -- armour can't change in a fight; the plain combat flag lingers a moment past its end: look again then
    local armourOK = not (Combat() or fought)
    local function Later() if not (InCombatLockdown() or fought) then again = true end end
    if not UnitIsDeadOrGhost("player") then -- PLAYER_UNGHOST / PLAYER_ALIVE start it again
        if g.on then
            for slot, want in pairs(g.want) do
                local mg = MountItemIn(slot)
                local own = mg and mg.Own(slot)
                if blocked[slot] then -- (your bags or the fight's end start it again)
                elseif Locked(slot) then again = true -- a swap under way: its outcome first
                elseif Same(slot, want) then
                    -- Mount gear's riding item that fishes too (Nat Pagle's boots): what it keeps for you is yours
                    if g.orig[slot] == nil and own ~= nil then g.orig[slot] = own end
                elseif mg and mg.Riding() then -- its slot while you ride: getting off starts it again
                elseif own and C_Item.GetItemCount(ID(own)) > 0 and (tries[slot] or 0) < TRIES then
                    tries[slot] = (tries[slot] or 0) + 1 -- just got off: Mount gear puts its own back first
                    again = true
                elseif not armourOK then Later()
                else
                    if g.orig[slot] == nil and not (slot == MAIN and Pole(Link(MAIN))) then
                        if own ~= nil then g.orig[slot] = own else g.orig[slot] = Link(slot) or false end
                    end
                    if slot == MAIN and g.orig[OFF] == nil and g.orig[MAIN] ~= nil then g.orig[OFF] = Link(OFF) or false end
                    if Put(slot, want) == "wait" then again = true end
                end
            end
        else
            for slot, o in pairs(g.orig) do
                if blocked[slot] then
                elseif Locked(slot) or (slot == OFF and Locked(MAIN)) then
                    again = true -- a swap under way (maybe away from it; the pole takes both hands): its outcome first
                elseif Same(slot, o) then
                    g.orig[slot] = nil -- back as it was: only now forgotten
                elseif slot == MAIN then
                    -- a weapon you took up yourself stays
                    if Link(MAIN) and not Pole(Link(MAIN)) then g.orig[MAIN] = nil
                    elseif Put(MAIN, o) == "wait" then again = true end
                elseif slot == OFF then
                    local main = Link(MAIN)
                    if Pole(main) then
                        if g.orig[MAIN] ~= nil then again = true end -- the off hand once the weapon is in your hand
                    elseif Link(OFF) or TwoHanded(main) then
                        g.orig[OFF] = nil -- you hold something else there, or a two-handed weapon
                    elseif Put(OFF, o) == "wait" then again = true end
                elseif not armourOK then Later()
                else
                    local mg = MountItemIn(slot)
                    if mg and mg.Riding() then
                        mg.SetOwn(slot, o) -- Mount gear puts it on when you get off
                        g.orig[slot] = nil
                    elseif Put(slot, o) == "wait" then again = true end
                end
            end
            if not next(g.orig) then wipe(g.want) end
        end
    end
    -- in a fight only weapons can change: the watch runs only while it can do something
    watch:SetScript("OnUpdate", again and Tick or nil)
end

-- a new round: every slot gets its tries again. soft (bags changed, fight over, got off): what failed stays
-- failed and nothing is said twice
local function Restart(soft)
    wipe(tries)
    if not soft then wipe(said) end
    for slot, why in pairs(blocked) do if not (soft and why == "failed") then blocked[slot] = nil end end
    wait = STEP
    ns.FishGearSync()
end

local function Apply(withPole)
    local g = G()
    g.on = true
    wipe(g.want)
    for slot, l in pairs(Plan(withPole)) do g.want[slot] = l end
    Restart()
end

---------------------------------------------------------------------------
-- For the bar, the menus and Mount gear
---------------------------------------------------------------------------
local function InGear() local g = G(); return ns.FishingPoleOn() and g.on and next(g.orig) ~= nil or false end
ns.FishInGear = InGear
function ns.FishGearState()
    if InGear() then return "back" end
    local plan = Plan(true)
    for slot, l in pairs(plan) do if Same(slot, l) then plan[slot] = nil end end
    if next(plan) then return "on", plan end
    return ns.FishingPoleOn() and "best" or "nopole"
end
function ns.FishGearOrig(slot) return G().orig[slot] end
-- Mount gear asks: does fishing want this very item in this slot right now?
function ns.FishGearHolds(slot, id)
    if not ns.db then return false end
    local g = G()
    return g.on and g.want[slot] ~= nil and ID(g.want[slot]) == id or false
end
-- auto (the bar opening): not while what you wore is still coming back
function ns.FishGearOn(auto)
    if auto and ns.db and not G().on and next(G().orig) then return end
    if InCombatLockdown() then ns.Print(ns.ChatText("Not in combat - your fishing gear goes on after the fight.")) return end
    Apply(true)
end
-- what you wore back on, the pole off
function ns.FishGearBack()
    if not ns.db then return end
    G().on = false
    Restart()
end
function ns.ToggleFishGear() if InGear() then ns.FishGearBack() else ns.FishGearOn() end end
-- (right-click on Gear) one piece on: what it replaces comes back with the rest
function ns.FishEquipPick(l, slot)
    if InCombatLockdown() then ns.Print(ns.ChatText("Not in combat - change your fishing gear after the fight.")) return end
    local g = G()
    g.on = true
    g.want[slot] = l
    Restart()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Was(slot) local r = recent[slot]; if r and GetTime() - r.at < 3 then return r.link end end

ns.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    if not (ns.db and On()) then return end -- (fishing turned off for another addon: hands off)
    local g, now = G(), Link(slot)
    if slot == MAIN or slot == OFF then
        if held[slot] ~= now then recent[slot] = { link = held[slot] or false, at = GetTime() } end
        held[slot] = now
    end
    local m = mine[slot]
    local ours = m ~= nil and ((m == false and now == nil) or (m and now and ID(m) == ID(now))) or false
    if ours then mine[slot] = nil end
    if slot == MAIN then
        local pole = Pole(now)
        if pole then
            -- a pole just came into your hands, yours or ours: what you held is remembered (never over what is
            -- kept already). Not tied to g.on: the bar opening with the pole may have turned that on first.
            if g.orig[MAIN] == nil then
                local main = Was(MAIN)
                if main ~= nil and not Pole(main) then
                    g.orig[MAIN] = main
                    -- (a player: the off hand never came back) the game may report slot 16 before 17: the off hand
                    -- it took is still the one we held
                    if g.orig[OFF] == nil then
                        local off = Was(OFF)
                        if off == nil then off = (not Link(OFF) and held[OFF]) or false end
                        g.orig[OFF] = off
                    end
                end
            end
            -- (ours landing after you ended it: no new start - the watch takes it off again)
            if not g.on and not ours then
                if On() and Setting("fishGearAuto") then Apply(false) else g.on = true end
            end
        elseif not pole and g.on then
            -- the pole left your hands: fishing's over. A weapon you took up yourself stays.
            g.on = false
            if now and not ours and not Same(MAIN, g.orig[MAIN]) then g.orig[MAIN] = nil end
            Restart()
        end
    elseif slot == OFF then
        -- slot 17's news after slot 16's: the off hand that just left
        local r = Was(OFF)
        if g.on and g.orig[OFF] == false and r and not Pole(r) and Pole(Link(MAIN)) then g.orig[OFF] = r end
        if not ours and now and g.orig[OFF] ~= nil and not Same(OFF, g.orig[OFF]) then g.orig[OFF] = nil end
    elseif g.orig[slot] ~= nil and not ours and now and not IsFishingItem(slot, now) and not MountChange(slot, now)
        and not Same(slot, g.orig[slot]) then
        -- something else of yours put on by hand while you fish: that's what you want there - it stays
        g.orig[slot], g.want[slot] = nil, nil
    end
end)

-- (/mu > Fishing) something attacks you while you hold your pole: your weapons at once - in a fight the game lets
-- only weapons change. When it ends, your pole goes on again (fishAfterFight) or the rest of your gear comes back.
ns.On("PLAYER_REGEN_DISABLED", function()
    if not (ns.db and Setting("fishCombatGear") and ns.FishingPoleOn()) then return end
    local g = G()
    if g.orig[MAIN] == nil then return end
    fought = true
    g.on = false
    Restart()
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if not ns.db then return end
    local was = fought
    fought = false
    if was and Setting("fishAfterFight") and not UnitIsDeadOrGhost("player") then return Apply(true) end
    local g = G()
    if next(g.orig) or (g.on and next(g.want)) then Restart(true) end
end)
local function Wake()
    if not ns.db then return end
    local g = G()
    if next(g.orig) or (g.on and next(g.want)) then Restart(true) end
end
ns.On("PLAYER_MOUNT_DISPLAY_CHANGED", Wake)
ns.On("PLAYER_UNGHOST", Wake)
ns.On("PLAYER_ALIVE", Wake)
-- full bags or a missing item: try again when your bags change
ns.On("BAG_UPDATE_DELAYED", function()
    for _, why in pairs(blocked) do
        if why ~= "failed" then return Restart(true) end
    end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
    if not ns.db then return end
    for _, slot in ipairs({ MAIN, OFF }) do held[slot] = Link(slot) end
    local g = G()
    -- logged out (or crashed) with the pole gone: what you wore goes back on now
    if g.on and not ns.FishingPoleOn() then g.on = false end
    if not g.on and next(g.orig) then Restart() end
end)

ns.FishGearTest = { G = G, Key = Key, Same = Same, Plan = Plan, Fought = function() return fought end,
    Watching = function() return watch:GetScript("OnUpdate") ~= nil end, Blocked = blocked,
    Tick = function() Tick(watch, STEP) end }
