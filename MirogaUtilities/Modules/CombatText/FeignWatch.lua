-- FeignWatch: hunters - a resisted Feign Death as a warning in KPCombatText's Alerts box (ns.Alert).
--
-- Forever keeps the combat log from addons (C_CombatLog.GetCurrentEventInfo is secure-only, COMBAT_LOG_EVENT has
-- restrictions), so the resist is read from the mobs' threat lists: a feign that works drops you from every list
-- within about a second (YaHT Forever measured 0.3-1.0 s on 12.11.2026); a mob that resisted keeps you on it.
-- UnitThreatSituation("player", <nameplate/target>) is not secret for the player (SecretWhenUnitThreatStateRestricted,
-- Gethe/wow-ui-source branch forever). Every mob within 40 yd rolls its own resist, so all enemy nameplates are
-- looked at, not just the target. The game's own "resisted" error, when it comes, warns at once.
local _, root = ...
local ns = root.CombatText
if not ns then return end

local FEIGN = 5384
local CHECK_AFTER = 1.25 -- s after the cast: still on a list = resisted (success measured gone by 1.0 s)
local SENT_WINDOW = 1.5  -- the error message can come before the cast is confirmed
local MAX_PLATES = 40

local fw = { sentAt = nil, watch = nil, alertedAt = -10 }
ns.FeignWatch = fw -- (for the tests)

local function Secret(v) return issecretvalue and issecretvalue(v) or false end

local function On()
    if root.Stopped and root.Stopped("CombatText") then return false end
    return ns.Options and ns.Options().fdAlert ~= false
end

local function IsFeign(spellID) return not Secret(spellID) and spellID == FEIGN end

-- true / false; nil when the game won't say (no unit, secret)
local function OnList(unit)
    local ok, v = pcall(UnitThreatSituation, "player", unit)
    if not ok or Secret(v) then return nil end
    return v ~= nil
end

-- the enemy nameplates that have you on their threat list (the target when no plate does - plates off)
local function Holders()
    local list = {}
    for i = 1, MAX_PLATES do
        local unit = "nameplate" .. i
        if UnitExists(unit) and OnList(unit) then list[#list + 1] = unit end
    end
    if #list == 0 and UnitExists("target") and OnList("target") then list[1] = "target" end
    return list
end
fw.Holders = Holders

local function Warn(n, of)
    if GetTime() - fw.alertedAt < 3 then return end -- one warning per feign
    fw.alertedAt = GetTime()
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(FEIGN)
    local text = (icon and not Secret(icon) and ("|T" .. icon .. ":0|t ") or "") .. "FEIGN DEATH RESISTED"
    if n and of and of > 1 then text = text .. (" (%d/%d)"):format(n, of) end
    ns.Alert(text, nil, "fd")
end

-- shortcut: plate tokens are re-checked by name only; a plate that left and another that took its token in those
-- 1.25 s is counted as the same mob - rare, and still a mob with you on its list
local function Check(w)
    if fw.watch ~= w then return end
    fw.watch = nil
    local still = 0
    for _, unit in ipairs(w.units) do
        if OnList(unit) then still = still + 1 end
    end
    if still > 0 then Warn(still, #w.units) end
end
fw.Check = Check

local function OnCast()
    local units = Holders()
    if #units == 0 then return end -- out of combat, or nobody had you: nothing can resist
    local w = { at = GetTime(), units = units }
    fw.watch = w
    C_Timer.After(CHECK_AFTER, function() Check(w) end)
end

local function IsResistText(msg)
    if Secret(msg) or type(msg) ~= "string" then return false end
    if ERR_FEIGN_DEATH_RESISTED then return msg == ERR_FEIGN_DEATH_RESISTED end
    return msg:lower():find("resist", 1, true) ~= nil -- (a client without the global: only right after pressing FD)
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, a, b, c, d)
    if not On() then return end
    if event == "UNIT_SPELLCAST_SENT" then
        if a == "player" and IsFeign(d) then fw.sentAt = GetTime() end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a == "player" and IsFeign(c) then OnCast() end
    elseif fw.sentAt and GetTime() - fw.sentAt <= SENT_WINDOW and IsResistText(b) then
        fw.watch = nil -- the game said it: no second warning from the threat check
        Warn()
    end
end)
fw.OnEvent = f:GetScript("OnEvent")

f:RegisterEvent("PLAYER_LOGIN")
f:HookScript("OnEvent", function(self, event)
    if event ~= "PLAYER_LOGIN" then return end
    self:UnregisterEvent("PLAYER_LOGIN")
    if select(2, UnitClass("player")) ~= "HUNTER" or (root.Stopped and root.Stopped("CombatText")) then return end
    pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SENT", "player")
    pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
    self:RegisterEvent("UI_ERROR_MESSAGE")
    self:RegisterEvent("UI_INFO_MESSAGE")
end)
