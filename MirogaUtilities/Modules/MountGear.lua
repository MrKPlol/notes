-- Mount gear: your riding items (feet, hands, trinket) go on when you mount,
-- and what you wore there comes back when you get off. Only the slots you
-- filled are touched. Blizzard equipment sets are no use here: Forever's
-- UseEquipmentSet empties ignored slots too.
-- Light: one frame, a few rare events; a 0.5 s watch only for a few seconds after mounting, dismounting or combat.
local _, root = ...

local mg = {
    SLOTS = { 8, 10, 14 },
    FITS = { [8] = "INVTYPE_FEET", [10] = "INVTYPE_HAND", [14] = "INVTYPE_TRINKET" },
    -- items: slot -> riding item ID; own: slot -> link of your own item there (false = empty).
    -- own is never cleared, only overwritten: a refused swap is simply tried again at the next event.
    DEFAULTS = { items = {}, own = {} },
}
root.MountGear = mg

local f = CreateFrame("Frame")

local function db() return root.DB("MirogaUtilitiesDB", "mountGear", mg.DEFAULTS) end

local function Riding() return IsMounted() and not UnitOnTaxi("player") end

-- a mob's hit dismounts you before InCombatLockdown() turns true
local function Busy() return InCombatLockdown() or UnitAffectingCombat("player") end

function mg.Item(slot) return db().items[slot] end
-- for Angler's fishing gear: what you get back here when you get off, and telling it something else
function mg.Own(slot) return db().own[slot] end
function mg.SetOwn(slot, link) db().own[slot] = link end
mg.Riding = Riding

-- true when the item fits the slot (or nil clears it)
function mg.SetItem(slot, id)
    if id and select(4, C_Item.GetItemInfoInstant(id)) ~= mg.FITS[slot] then return false end
    db().items[slot] = id
    return true
end

-- what you wear in a riding slot on foot is yours
local function NoteOwn(slot)
    local d = db()
    local id = d.items[slot]
    if id and not Riding() and GetInventoryItemID("player", slot) ~= id then
        d.own[slot] = GetInventoryItemLink("player", slot) or false
    end
end

-- Not edge-triggered: Sync compares what you wear with what you should wear and
-- keeps a light watch (every 0.5 s, never in combat) running until both match. The game reports
-- "mounted" or "in combat" a moment too long, and a swap can be refused; the
-- watch simply tries again, and stops itself once all is in place.
local STEP, GRACE = 0.5, 3
local TRIES = 20 -- swaps the game refuses are given up after 10 s, until the next mount, combat end ...
local wait, watchUntil, tries = 0, 0, 0
local Locked = IsInventoryItemLocked or function() return false end

local function Tick(_, elapsed)
    wait = wait - elapsed
    if wait <= 0 then wait = STEP; mg.Sync() end
end

function mg.Sync()
    local pending, busy, tried = false, Busy(), false
    if not UnitIsDeadOrGhost("player") then -- PLAYER_UNGHOST / PLAYER_ALIVE start it again
        local d, riding = db(), Riding()
        for _, slot in ipairs(mg.SLOTS) do
            local id, now, want = d.items[slot], GetInventoryItemID("player", slot), nil
            if id and riding then
                if now ~= id and C_Item.GetItemCount(id) > 0 then want = id end
            elseif id and now == id then
                -- shortcut: a slot that was empty keeps the riding item, add PutItemInBag if that ever matters
                local own = d.own[slot]
                -- fishing wants this very item here (Nat Pagle's boots ride and fish): it stays on
                local fishing = root.Angler and root.Angler.FishGearHolds and root.Angler.FishGearHolds(slot, id)
                if own and not fishing and C_Item.GetItemCount(own) > 0 then want = own end
            end
            if want then
                pending = true
                if not busy then tried = true end
                -- a locked slot is a swap already under way
                if not busy and not Locked(slot) then
                    if riding then d.own[slot] = GetInventoryItemLink("player", slot) or false end
                    C_Item.EquipItemByName(want, slot)
                end
            end
        end
    end
    if tried then tries = tries + 1 end
    if tries >= TRIES then pending = false end
    -- armour can't change in combat: no watch then, PLAYER_REGEN_ENABLED starts it again.
    -- After a mount change or combat keep looking a little: IsMounted() and the combat flag lag behind.
    -- (lockdown only: the plain combat flag lingers past PLAYER_REGEN_ENABLED)
    f:SetScript("OnUpdate", not InCombatLockdown() and (pending or GetTime() < watchUntil) and Tick or nil)
end

f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self, event, slot)
    if event == "PLAYER_EQUIPMENT_CHANGED" then return NoteOwn(slot) end
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        if root.Off("MountGear", self) then return end
        mg.on = true
        local d = db()
        for s, link in pairs(d.worn or {}) do if d.own[s] == nil then d.own[s] = link end end
        d.worn = nil -- 1.76.0 kept it here
        self:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORM") -- a druid shifting off the mount
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED") -- react at once when combat ends
        self:RegisterEvent("PLAYER_UNGHOST")
        self:RegisterEvent("PLAYER_ALIVE")
    end
    watchUntil = GetTime() + GRACE
    wait, tries = STEP, 0
    mg.Sync()
end)
