-- Keys: two keys put on for this session only (override bindings; your saved
-- key bindings and the WTF stay untouched, switch the module off and they are back).
--   L          -> Interact key: talks to the NPC, opens the gate, chest or herb
--                 right in front of you; players standing on it are skipped (soft interact).
--   Alt+middle -> ping wheel (hold, move the mouse, let go): attack, warning, on my way, assist.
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
    if d.ping then SetOverrideBinding(f, false, d.ping, "TOGGLEPINGLISTENER") end
    -- the Interact key only reaches things near you with soft interact on (3 = always)
    if (tonumber(GetCVar("SoftTargetInteract")) or 0) < 3 then SetCVar("SoftTargetInteract", "3") end
    return true
end

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" and root.Off("Keys", self) then return end
    ky.Apply()
end)
