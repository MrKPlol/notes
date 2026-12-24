-- Keys: two keys put on for this session only (override bindings; your saved
-- key bindings and the WTF stay untouched, switch the module off and they are back).
--   L          -> Interact key: talks to the NPC, opens the gate, chest or herb
--                 right in front of you; players standing on it are skipped (soft interact).
--   Alt+middle -> ping wheel (hold: the wheel shows after 0.15 s, point at a ping, let go;
--                 a quick tap pings what is under the cursor). Sets the game's Ping Mode to Key Down.
local _, root = ...

local ky = {
    DEFAULTS = { interact = "L", ping = "ALT-BUTTON3" },
}
root.Keys = ky

local f = CreateFrame("Frame")
local function db() return root.DB("MirogaUtilitiesDB", "keys", ky.DEFAULTS) end

function ky.Apply()
    if InCombatLockdown() then f:RegisterEvent("PLAYER_REGEN_ENABLED"); return false end
    f:UnregisterEvent("PLAYER_REGEN_ENABLED")
    ClearOverrideBindings(f)
    local d = db()
    if d.interact then SetOverrideBinding(f, false, d.interact, "INTERACTTARGET") end
    if d.ping then
        SetOverrideBinding(f, false, d.ping, "TOGGLEPINGLISTENER")
        -- the wheel on key hold (0 = KeyDown); the game's default wants a left-click drag on top
        if GetCVar("pingMode") ~= "0" then SetCVar("pingMode", "0") end
    end
    -- the Interact key only reaches things near you with soft interact on (3 = always)
    if d.interact and (tonumber(GetCVar("SoftTargetInteract")) or 0) < 3 then SetCVar("SoftTargetInteract", "3") end
    return true
end

-- which = "interact" or "ping"; key = "L", "ALT-BUTTON3" ... or false (off)
function ky.Set(which, key)
    db()[which] = key or false
    return ky.Apply()
end

function ky.Get(which) return db()[which] end

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" and root.Off("Keys", self) then return end
    ky.Apply()
end)
