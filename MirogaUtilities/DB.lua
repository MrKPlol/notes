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
