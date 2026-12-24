-- Saved settings, one way for every module. Loads before Core.lua.
--   root.DB("MirogaUtilitiesDB")                      the account table, made if missing
--   root.DB("MirogaUtilitiesDB", "rollList")          its sub table, made if missing
--   root.DB("MirogaWeatherDB", nil, wx.DEFAULTS)      plus every missing default
-- Defaults are copied deep: a default with content (a table of colors, a
-- threshold list) reaches old saves too, and no save shares a table with the
-- defaults. Keys already saved are never changed.
local _, root = ...

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = DeepCopy(v) end
    return c
end
root.DeepCopy = DeepCopy

local function Fill(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then dst[k] = DeepCopy(v)
        elseif type(v) == "table" and type(dst[k]) == "table" then Fill(dst[k], v) end
    end
end

-- takes a map pin away only while it is still the one set at map, x, y (0..1):
-- a newer pin, yours or another module's, stays
function root.ClearPin(map, x, y)
    if not (C_Map and C_Map.ClearUserWaypoint) then return end
    local p = C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
    local pos = p and p.position
    if pos and (p.uiMapID ~= map or math.abs(pos.x - x) > 0.001 or math.abs(pos.y - y) > 0.001) then return end
    C_Map.ClearUserWaypoint()
end

function root.DB(var, key, defaults)
    if type(_G[var]) ~= "table" then _G[var] = {} end
    local t = _G[var]
    if key then
        if type(t[key]) ~= "table" then t[key] = {} end
        t = t[key]
    end
    if defaults then Fill(t, defaults) end
    return t
end
