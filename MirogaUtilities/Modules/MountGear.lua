-- Mount gear: your riding items (feet, hands, trinket) go on when you mount,
-- and what you wore there comes back when you get off. Only the slots you
-- filled are touched. Blizzard equipment sets are no use here: Forever's
-- UseEquipmentSet empties ignored slots too.
-- Light: one frame, a few rare events, no timers, no polling.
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

function mg.Sync()
    if Busy() then return f:RegisterEvent("PLAYER_REGEN_ENABLED") end
    f:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if UnitIsDeadOrGhost("player") then return end -- PLAYER_UNGHOST / PLAYER_ALIVE try again
    local d, riding = db(), Riding()
    for _, slot in ipairs(mg.SLOTS) do
        local id = d.items[slot]
        local now = GetInventoryItemID("player", slot)
        if id and riding then
            if now ~= id and C_Item.GetItemCount(id) > 0 then
                d.own[slot] = GetInventoryItemLink("player", slot) or false
                C_Item.EquipItemByName(id, slot)
            end
        elseif id and now == id then
            -- shortcut: a slot that was empty keeps the riding item, add PutItemInBag if that ever matters
            local own = d.own[slot]
            if own and C_Item.GetItemCount(own) > 0 then C_Item.EquipItemByName(own, slot) end
        end
    end
end

f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self, event, slot)
    if event == "PLAYER_EQUIPMENT_CHANGED" then return NoteOwn(slot) end
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        if root.Off("MountGear", self) then return end
        local d = db()
        for s, link in pairs(d.worn or {}) do if d.own[s] == nil then d.own[s] = link end end
        d.worn = nil -- 1.76.0 kept it here
        self:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("PLAYER_UNGHOST")
        self:RegisterEvent("PLAYER_ALIVE")
    end
    mg.Sync()
end)
