-- Update merge: a new NaowhUI in the AddOns folder, your own settings kept.
--
-- The NaowhUI installer is not needed for EllesmereUI and Naowh Forever any more:
-- 1. The Naowh package your profiles are on (the "base") is kept here, unsealed.
-- 2. A newer NaowhUI at login opens the merge page once. Per profile (dropdown)
--    every setting the update changes is either
--      - untouched by you (your value = Naowh's old value): it simply gets NEW, or
--      - yours (you changed it): one row, MINE left, NEW right, a tick = keep mine.
-- 3. Apply writes the profile and reloads. Finish makes the new package the base.
-- BigWigs, Edit Mode and the class cooldown layouts are only flagged when they
-- changed; their step in NaowhUI's installer replaces them as a whole.
local _, root = ...
local um = {}
root.UpdateMerge = um

local SEP = "\31"

-- ---------------------------------------------------------------------------
-- tables

local function Copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Copy(x) end
    return out
end
um.Copy = Copy

-- 1..n with only plain values: one setting (a spell list, a bag order)
local function IsList(t)
    if type(t) ~= "table" then return false end
    local n = #t
    if n == 0 then return false end
    local count = 0
    for k, v in pairs(t) do
        count = count + 1
        if type(k) ~= "number" or type(v) == "table" then return false end
    end
    return count == n
end
um.IsList = IsList

-- positions drift by fractions of a pixel on every save: not a change
local function Near(a, b)
    if type(a) == "number" and type(b) == "number" then
        local tol = (math.abs(a) < 5 and math.abs(b) < 5) and 0.001 or 1
        return math.abs(a - b) < tol
    end
    return a == b
end

local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return Near(a, b) end
    for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
um.Same = Same

-- your block holds everything the update brings (keys of your own may be extra)
local function Covers(mine, new)
    if type(mine) ~= "table" or type(new) ~= "table" then return Same(mine, new) end
    for k, v in pairs(new) do if not Covers(mine[k], v) then return false end end
    return true
end

local function KeyText(k) return type(k) == "number" and ("#" .. k) or tostring(k) end

function um.PathKey(keys)
    local t = {}
    for i, k in ipairs(keys) do t[i] = KeyText(k) end
    return table.concat(t, SEP)
end

local function Get(t, keys, from)
    local v = t
    for i = from or 1, #keys do
        if type(v) ~= "table" then return nil end
        v = v[keys[i]]
    end
    return v
end
um.Get = Get

local function Set(t, keys, from, value)
    for i = from, #keys - 1 do
        local k = keys[i]
        if type(t[k]) ~= "table" then
            if value == nil then return end
            t[k] = {}
        end
        t = t[k]
    end
    t[keys[#keys]] = Copy(value)
end

local function Leaf(v) return type(v) ~= "table" or IsList(v) or next(v) == nil end

-- walks old and new side by side; a value, a list or a block that exists on
-- one side only is one path
local function Walk(a, b, keys, out)
    if a ~= nil and b ~= nil and not Leaf(a) and not Leaf(b) then
        for k, x in pairs(a) do
            keys[#keys + 1] = k
            Walk(x, b[k], keys, out)
            keys[#keys] = nil
        end
        for k, y in pairs(b) do
            if a[k] == nil then
                keys[#keys + 1] = k
                Walk(nil, y, keys, out)
                keys[#keys] = nil
            end
        end
    elseif not Same(a, b) then
        out[#out + 1] = { unpack(keys) }
    end
end

function um.Diff(old, new)
    local out = {}
    Walk(old or {}, new or {}, {}, out)
    return out
end

-- ---------------------------------------------------------------------------
-- NaowhUI: the package in the AddOns folder

local function NUI() return type(NaowhUI) == "table" and NaowhUI[1] or nil end

local function Module(name)
    local nui = NUI()
    local ok, m = pcall(function() return nui and nui:GetModule(name, true) end)
    return ok and m or nil
end

local function Actions()
    local inst = Module("Installer")
    return inst and inst.Actions
end

function um.InstalledVersion()
    local get = C_AddOns and C_AddOns.GetAddOnMetadata
    return tonumber(get and get("NaowhUI", "Version") or nil)
end

local function Resolution()
    local A = Actions()
    local ok, res = pcall(function() return A and A.Resolution() end)
    return ok and res or "1080p"
end

local function Sealed(addon)
    local data = Module("Data")
    local entry = data and data[addon]
    if type(entry) == "table" then entry = entry[Resolution()] end
    return type(entry) == "string" and entry or nil
end

-- the "1234:56:78" fingerprint NaowhUI writes into its records
local function Fingerprint(value)
    return type(value) == "string" and value:match("^!NUI1|([%d:]+)|") or nil
end

-- what NaowhUI writes into its record: for some parts more than the seal's own
local function RecordPrint(addon, value)
    local A = Actions()
    local ok, fp = pcall(function() return A.Fingerprint(addon, Resolution()) end)
    return ok and type(fp) == "string" and fp or Fingerprint(value)
end

local function Unseal(addon)
    local value, A = Sealed(addon), Actions()
    if not (value and A and A.Unseal) then return nil, "NaowhUI has no " .. addon .. " data" end
    local ok, plain = pcall(A.Unseal, value)
    if not ok or type(plain) ~= "string" then
        return nil, "NaowhUI could not open its " .. addon .. " data (BattleTag or subscription)"
    end
    return plain, RecordPrint(addon, value)
end

local function Records()
    local db = type(NaowhUIDB) == "table" and NaowhUIDB.global
    local inst = type(db) == "table" and db.installer
    return type(inst) == "table" and inst.records or nil
end

-- ---------------------------------------------------------------------------
-- the two sources: package payload -> parts, your profile -> the same parts

local EUI_GLOBAL_PART = "globals"

local function EUIParts(plain)
    if not (EllesmereUI and EllesmereUI.DecodeImportString) then return nil, "EllesmereUI not loaded" end
    local payload, err = EllesmereUI.DecodeImportString(plain)
    if type(payload) ~= "table" or type(payload.data) ~= "table" then return nil, "EllesmereUI: " .. tostring(err) end
    local d = Copy(payload.data)
    local cdm, globals, scale = d.cdmSpells, d.blizzSkinGlobals, d.uiScale
    for _, k in ipairs({ "cdmSpells", "blizzSkinGlobals", "uiScale", "spellAssignments", "clickCast",
        "applyBlizzSkinGlobals", "overridesIncluded", "overridesExcluded", "partialImport" }) do d[k] = nil end
    local c = d.addons and d.addons.EllesmereUICooldownManager
    if type(c) == "table" then c.specProfiles, c.barGlows = nil, nil end
    local specs
    if type(cdm) == "table" then
        specs = {}
        for k, v in pairs(cdm) do specs[tostring(k)] = v end   -- EllesmereUI saves the spec as text
    end
    return { profile = d, spells = specs and { specProfiles = specs } or nil, [EUI_GLOBAL_PART] = globals, scale = scale }
end

local NF_LOOK = { "themePreset", "themeColors", "uiFont", "windowScale", "skin" }

local function NFParts(plain)
    local ns = _G.NaowhForever
    if not (type(ns) == "table" and ns.DecodeProfile) then return nil, "Naowh Forever not loaded" end
    local payload, err = ns.DecodeProfile(plain)
    if type(payload) ~= "table" or type(payload.parts) ~= "table" then return nil, "Naowh Forever: " .. tostring(err) end
    local settings = Copy(payload.parts.settings or {})
    local mods = settings.__modules
    settings.__modules = nil
    for key, own in pairs(ns.PROFILE_OWN or {}) do
        if type(settings[key]) == "table" then for _, o in ipairs(own) do settings[key][o] = nil end end
    end
    local items = ns.Setup and ns.Setup.ITEMS or {}
    for _, item in pairs(items) do
        local on = type(mods) == "table" and mods[item.addon]
        if type(on) == "boolean" then
            settings[item.db] = type(settings[item.db]) == "table" and settings[item.db] or {}
            settings[item.db][item.key] = on
        end
    end
    local look = {}
    for _, k in ipairs(NF_LOOK) do if type(payload.parts.look) == "table" then look[k] = payload.parts.look[k] end end
    return { profile = settings, look = look }, nil, payload.parts.bisLists
end

local SOURCES = {
    {
        id = "eui", label = "EllesmereUI", record = "EllesmereUI", decode = EUIParts,
        ready = function() return type(EllesmereUIDB) == "table" end,
        profiles = function() return type(EllesmereUIDB.profiles) == "table" and EllesmereUIDB.profiles or {} end,
        -- holder table + key for a part of profile `name`; globals: nil key = the db itself
        holder = function(name, part)
            local db = EllesmereUIDB
            if part == "profile" then return db.profiles, name end
            if part == "spells" then
                db.spellAssignments = db.spellAssignments or {}
                db.spellAssignments.profiles = db.spellAssignments.profiles or {}
                return db.spellAssignments.profiles, name
            end
            if part == "scale" then return db, "ppUIScale" end
            return db, nil
        end,
    },
    {
        id = "forever", label = "Naowh Forever", record = "NaowhForever", decode = NFParts,
        ready = function() return type(NaowhForeverDB) == "table" end,
        profiles = function() return type(NaowhForeverDB.profiles) == "table" and NaowhForeverDB.profiles or {} end,
        holder = function(name, part)
            local db = NaowhForeverDB
            if part == "profile" then return db.profiles, name end
            db.account = type(db.account) == "table" and db.account or {}
            return db.account, nil
        end,
    },
}
um.SOURCES = SOURCES

local function Mine(src, name, keys)
    local holder, key = src.holder(name, keys[1])
    if key == nil then return Get(holder, keys, 2) end
    return Get(holder[key], keys, 2)
end

local function Write(src, name, keys, value)
    local holder, key = src.holder(name, keys[1])
    if key == nil then
        if #keys < 2 then return end
        Set(holder, keys, 2, value)
        return
    end
    if #keys == 1 then holder[key] = Copy(value); return end
    if type(holder[key]) ~= "table" then
        if value == nil then return end
        holder[key] = {}
    end
    Set(holder[key], keys, 2, value)
end
um.Write = Write

-- ---------------------------------------------------------------------------
-- base and pending update

-- unsealed package texts of the version your profiles are on
local function Package()
    local out = { version = um.InstalledVersion(), fp = {} }
    for _, src in ipairs(SOURCES) do
        local plain, fp = Unseal(src.record)
        if not plain then return nil, fp end
        out[src.id], out.fp[src.id] = plain, fp
    end
    return out
end
um.Package = Package

-- the parts NaowhUI's installer replaces whole: record key -> data entry
local function OtherParts()
    local out = {}
    local recs = Records() or {}
    for _, addon in ipairs({ "BigWigs", "Blizzard_EditMode" }) do
        if recs[addon] then out[#out + 1] = { label = addon == "BigWigs" and "BigWigs" or "Edit Mode", record = addon, data = addon } end
    end
    for key in pairs(recs) do
        local class = key:match("^Blizzard_CooldownViewer:(%u+)$")
        if class then
            local name = class:sub(1, 1) .. class:sub(2):lower()
            out[#out + 1] = { label = "Cooldown layout " .. name, record = key, data = name }
        end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

-- other parts whose package fingerprint differs from what you imported
function um.ChangedOthers()
    local recs, out = Records() or {}, {}
    local data = Module("Data")
    for _, p in ipairs(OtherParts()) do
        local entry = data and data[p.data]
        if type(entry) == "table" then entry = entry[Resolution()] end
        local fp = p.data == p.record and RecordPrint(p.data, entry) or Fingerprint(entry)
        local rec = recs[p.record]
        if fp and rec and rec.fingerprint ~= fp then out[#out + 1] = p.label end
    end
    return out
end

function um.Pending() return um.db and um.db.pending or nil end

-- the first sight of NaowhUI: what is installed now is what you are on
function um.Bootstrap()
    if um.db.base then return true end
    if um.db.baseZ then return false, "the saved base can't be read. Nothing was changed. /mu > Update merge > Start over." end
    local pkg, err = Package()
    if not pkg then return false, err end
    um.db.base = pkg
    return true
end

function um.Check()
    local base, installed = um.db.base, um.InstalledVersion()
    if not (base and installed) or base.version == installed then return nil end
    local p = um.db.pending
    if not p or p.version ~= installed then
        p = { version = installed, from = base.version, applied = {} }
        um.db.pending = p
    end
    return p
end

-- ---------------------------------------------------------------------------
-- review for one profile

local cache = {}

local function Decoded(which, src)
    local key = which .. src.id
    if cache[key] == nil then
        local plain
        if which == "old" then plain = um.db.base and um.db.base[src.id]
        else plain = Unseal(src.record) end
        if not plain then return nil, "no " .. which .. " " .. src.label .. " data" end
        local parts, err, extra = src.decode(plain)
        if not parts then return nil, err end
        cache[key] = { parts = parts, extra = extra }
    end
    return cache[key]
end
function um.ClearCache() cache = {} end

-- yours = a value you set that differs from Naowh's old one. Nothing set
-- (EllesmereUI saves no defaults, a block you never had) is not yours: NEW.
local function Untouched(old, mine)
    -- an empty block is one the add-on made itself, not a setting of yours
    return mine == nil or Same(mine, old) or (type(mine) == "table" and next(mine) == nil)
end

-- always a question, even untouched: a second bag window next to your bag add-on,
-- and Walk on Air's display once you removed it (which looks like "not set")
local ASK = {
    [um.PathKey({ "profile", "bags", "enabled" })] = "Naowh's own bags",
    [um.PathKey({ "profile", "addons", "EllesmereUICooldownManager", "customActiveStates", 1259416, "cdStateEffect" })] = "Walk on Air display",
}

-- a spell by name, so every rank counts as the same one
local function SpellKey(id)
    local get = type(id) == "number" and id > 0 and C_Spell and C_Spell.GetSpellName
    return get and get(id) or id
end

local function IsSpellList(keys) return keys[1] == "spells" and keys[4] == "barSpells" and keys[6] == "assignedSpells" end

-- a list of Naowh's you take: its spells leave your hidden ones, which would win
local function Unhide(src, name, keys, list)
    local ghost = Mine(src, name, { keys[1], keys[2], keys[3], keys[4], "__ghost_cd", "assignedSpells" })
    if type(ghost) ~= "table" or type(list) ~= "table" then return end
    local shown = {}
    for _, id in ipairs(list) do shown[SpellKey(id)] = true end
    for i = #ghost, 1, -1 do if shown[SpellKey(ghost[i])] then table.remove(ghost, i) end end
end

-- Cooldown bars: Naowh's new lists are the ground, your extras (spells his old
-- list did not have) go on top.
--   he has it on the same bar now: his. Nowhere: yours stays, same neighbour.
--   new on another bar of the same kind: a row, YOUR BAR | HIS BAR.
--   it was there before and you moved it: your bar, without asking.
local BAR_PARTS = { assignedSpells = true, customSpellIDs = true, buffDisplayOrder = true }
local function IsBarPart(keys) return keys[1] == "spells" and keys[4] == "barSpells" and BAR_PARTS[keys[6]] end

local function BuffBar(name, key)
    if key == "buffs" then return true end
    local bars = Get(EllesmereUIDB, { "profiles", name, "addons", "EllesmereUICooldownManager", "cdmBars", "bars" })
    for _, bar in pairs(type(bars) == "table" and bars or {}) do
        if type(bar) == "table" and bar.key == key then return bar.barType == "buffs" end
    end
    return false
end

local function FindSpell(list, id, aliases)
    local also = aliases and aliases[id]
    for i, x in ipairs(type(list) == "table" and list or {}) do
        if SpellKey(x) == SpellKey(id) or (type(also) == "table" and also[x]) then return i end
    end
    return nil
end

-- puts id behind the spell it follows in your list, in front if none is left
local function Insert(list, id, yours)
    local at = 1
    for _, x in ipairs(yours) do
        if x == id then break end
        local i = FindSpell(list, x)
        if i then at = i + 1 end
    end
    table.insert(list, at, id)
end

local function AddToBar(bar, id, mine)
    bar.assignedSpells = bar.assignedSpells or {}
    Insert(bar.assignedSpells, id, mine.assignedSpells)
    if mine.customSpellIDs and mine.customSpellIDs[id] then
        bar.customSpellIDs = bar.customSpellIDs or {}
        bar.customSpellIDs[id] = mine.customSpellIDs[id]
    end
    for _, slot in ipairs(mine.buffDisplayOrder or {}) do
        if slot == "s" .. id then
            bar.buffDisplayOrder = bar.buffDisplayOrder or {}
            local have = false
            for _, x in ipairs(bar.buffDisplayOrder) do have = have or x == slot end
            if not have then table.insert(bar.buffDisplayOrder, slot) end
        end
    end
end

local function MergeBars(src, name, old, new, out)
    for spec, n in pairs(Get(new.parts, { "spells", "specProfiles" }) or {}) do
        local at = { "spells", "specProfiles", spec, "barSpells" }
        local mineBars, oldBars, newBars = Mine(src, name, at), Get(old.parts, at) or {}, n.barSpells or {}
        local results, moved = {}, {}
        for key, mine in pairs(type(mineBars) == "table" and mineBars or {}) do
            if key ~= "__ghost_cd" and type(mine) == "table" then
                local o, now = oldBars[key] or {}, newBars[key] or {}
                local changed = not Same(o.assignedSpells or {}, now.assignedSpells or {})
                local result = { assignedSpells = Copy((changed and now or mine).assignedSpells),
                    customSpellIDs = Copy((changed and now or mine).customSpellIDs),
                    buffDisplayOrder = Copy((Same(o.buffDisplayOrder, now.buffDisplayOrder) and mine or now).buffDisplayOrder) }
                for _, id in ipairs(mine.assignedSpells or {}) do
                    if not FindSpell(o.assignedSpells, id) and not FindSpell(now.assignedSpells, id, n.buffVariantAliases) then
                        local there, before
                        for other, d in pairs(newBars) do
                            if other ~= key and BuffBar(name, other) == BuffBar(name, key)
                                and FindSpell(d.assignedSpells, id, n.buffVariantAliases) then
                                if FindSpell(oldBars[other] and oldBars[other].assignedSpells, id, n.buffVariantAliases) then
                                    before = other
                                else
                                    there = other
                                end
                            end
                        end
                        if there then
                            local keys = { "spells", "specProfiles", spec, "barSpells", key, "assignedSpells" }
                            out.rows[#out.rows + 1] = { path = um.PathKey(keys) .. SEP .. id, keys = keys, keep = true,
                                spell = id, from = key, to = there, bar = Copy(mine), aliases = Copy(n.buffVariantAliases),
                                mine = um.BarName(key), new = um.BarName(there) }
                            local i = FindSpell(result.assignedSpells, id)
                            if i then table.remove(result.assignedSpells, i) end
                        else
                            if changed then AddToBar(result, id, mine) end
                            if before then moved[#moved + 1] = { bar = before, id = id } end
                        end
                    end
                end
                -- a new order from Naowh without a new list: your own slots stay in it
                if not changed and result.buffDisplayOrder and mine.buffDisplayOrder then
                    local have = {}
                    for _, slot in ipairs(result.buffDisplayOrder) do have[slot] = true end
                    for _, slot in ipairs(mine.buffDisplayOrder) do
                        if type(slot) == "string" and slot:match("^s%d") and not have[slot] then
                            table.insert(result.buffDisplayOrder, slot)
                        end
                    end
                end
                results[key] = result
            end
        end
        for _, m in ipairs(moved) do
            local list = results[m.bar] and results[m.bar].assignedSpells
            local i = FindSpell(list, m.id, n.buffVariantAliases)
            if i then table.remove(list, i) end
        end
        for key, result in pairs(results) do
            for part in pairs(BAR_PARTS) do
                if result[part] ~= nil and not Same(result[part], mineBars[key][part]) then
                    out.auto[#out.auto + 1] = { keys = { "spells", "specProfiles", spec, "barSpells", key, part }, new = result[part] }
                end
            end
        end
    end
end

-- a spell in two places: your bar gets it back, Naowh's loses it
local function PutBack(src, name, r)
    local at = { r.keys[1], r.keys[2], r.keys[3], r.keys[4] }
    local bars = Mine(src, name, at)
    local mine, his = bars[r.from], bars[r.to]
    if r.keep then
        local i = FindSpell(his and his.assignedSpells, r.spell, r.aliases)
        if i then table.remove(his.assignedSpells, i) end
        if not FindSpell(mine.assignedSpells, r.spell) then AddToBar(mine, r.spell, r.bar) end
    end
end

-- rows: your settings the update changes; auto: everything else it changes
function um.Review(name)
    local out = { name = name, sources = {}, errors = {} }
    for _, src in ipairs(SOURCES) do
        if src.ready() and src.profiles()[name] then
            local old, e1 = Decoded("old", src)
            local new, e2 = Decoded("new", src)
            if not (old and new) then
                out.errors[#out.errors + 1] = e1 or e2
            else
                local s = { id = src.id, label = src.label, rows = {}, auto = {}, same = 0 }
                for _, keys in ipairs(um.Diff(old.parts, new.parts)) do
                    local o, n = Get(old.parts, keys), Get(new.parts, keys)
                    local parent = { unpack(keys) }
                    parent[#parent] = nil
                    local m = Mine(src, name, keys)
                    if keys[1] == "spells" and Mine(src, name, parent) == nil then
                        -- cooldown spells of a spec or bar you do not have: not half-created
                    elseif IsBarPart(keys) then
                        -- MergeBars below
                    elseif n == nil and keys[2] == "addons" and #keys == 3 then
                        -- Naowh stopped shipping settings for this add-on: yours stay
                    elseif Same(m, n) or (o == nil and Covers(m, n)) then
                        s.same = s.same + 1
                    elseif Untouched(o, m) and not (ASK[um.PathKey(keys)] and (m == nil or m == false)) then
                        s.auto[#s.auto + 1] = { keys = keys, new = Copy(n) }
                    else
                        local row = { path = um.PathKey(keys), keys = keys, mine = Copy(m), new = Copy(n), keep = true }
                        if um.Component(keys) then  -- the whole color / position, for the page to show it as one
                            row.mineUp, row.newUp = Copy(Mine(src, name, parent)), Copy(Get(new.parts, parent))
                        end
                        s.rows[#s.rows + 1] = row
                    end
                end
                if src.id == "eui" then MergeBars(src, name, old, new, s) end
                table.sort(s.rows, function(a, b) return a.path < b.path end)
                s.bis = new.extra
                out.sources[#out.sources + 1] = s
            end
        end
    end
    return out
end

-- profiles to choose from: every one EllesmereUI or Naowh Forever has
function um.ProfileNames()
    local seen, out = {}, {}
    for _, src in ipairs(SOURCES) do
        if src.ready() then
            for name in pairs(src.profiles()) do
                if not seen[name] then seen[name] = true; out[#out + 1] = name end
            end
        end
    end
    table.sort(out)
    return out
end

function um.DefaultProfile()
    local active = type(EllesmereUIDB) == "table" and EllesmereUIDB.activeProfile
    return active or um.ProfileNames()[1]
end

-- ---------------------------------------------------------------------------
-- apply

-- EllesmereUI draws frame anchors from live EllesmereUIDB.unlock* tables (copied
-- from the profile only on a profile switch) and re-applies the override
-- baseline links at login, so an anchor written into the profile has to reach both
local UNLOCK_LIVE = {
    anchors = "unlockAnchors", widthMatch = "unlockWidthMatch", heightMatch = "unlockHeightMatch",
    widthMatchExtra = "unlockWidthMatchExtra", heightMatchExtra = "unlockHeightMatchExtra",
}
function um.SyncUnlock(name)
    local db = EllesmereUIDB
    local prof = type(db) == "table" and type(db.profiles) == "table" and db.profiles[name]
    local ul = type(prof) == "table" and prof.unlockLayout
    if type(ul) ~= "table" then return end
    local base = type(prof.specUnlockOverrides) == "table" and prof.specUnlockOverrides.baselineLayout
    for part, live in pairs(UNLOCK_LIVE) do
        if db.activeProfile == name then db[live] = Copy(ul[part] or {}) end
        if type(base) == "table" then base[part] = Copy(ul[part] or {}) end
    end
end

local function SameList(a, b)
    if a.name ~= b.name or type(a.slots) ~= type(b.slots) then return false end
    if type(a.slots) ~= "table" then return true end
    for slot, id in pairs(a.slots) do if b.slots[slot] ~= id then return false end end
    for slot in pairs(b.slots) do if a.slots[slot] == nil then return false end end
    return true
end

-- Naowh's BiS lists go next to yours, never over them (as NaowhUI does it)
local function AddBisLists(incoming)
    if type(incoming) ~= "table" or type(NaowhForeverDB) ~= "table" then return 0 end
    local account = NaowhForeverDB.account
    if type(account) ~= "table" then account = {}; NaowhForeverDB.account = account end
    account.bisLists = type(account.bisLists) == "table" and account.bisLists or {}
    local added = 0
    for class, lists in pairs(incoming) do
        if type(class) == "string" and type(lists) == "table" then
            local store = account.bisLists[class]
            if type(store) ~= "table" or type(store.lists) ~= "table" then
                store = { lists = {}, nextID = 1 }
                account.bisLists[class] = store
            end
            store.nextID = tonumber(store.nextID) or #store.lists + 1
            for _, raw in ipairs(lists) do
                local have = type(raw) ~= "table" or type(raw.name) ~= "string" or type(raw.slots) ~= "table"
                for _, mine in ipairs(store.lists) do if not have and SameList(mine, raw) then have = true end end
                if not have then
                    local name, n = raw.name, 1
                    local function taken(try)
                        for _, x in ipairs(store.lists) do
                            if type(x.name) == "string" and x.name:lower() == try:lower() then return true end
                        end
                    end
                    while taken(name) do n = n + 1; name = ("%s %d"):format(raw.name, n) end
                    store.lists[#store.lists + 1] = { name = name, id = store.nextID, spec = raw.spec,
                        slots = Copy(raw.slots), extra = Copy(raw.extra or {}), specOnly = raw.specOnly == true or nil }
                    store.nextID = store.nextID + 1
                    added = added + 1
                end
            end
        end
    end
    return added
end

-- writes the update into one profile: NEW for everything untouched and for every
-- row without a tick; ticked rows keep your value
function um.Apply(review)
    local written, kept = 0, 0
    for _, s in ipairs(review.sources) do
        local src
        for _, x in ipairs(SOURCES) do if x.id == s.id then src = x end end
        local function put(keys, value)
            Write(src, review.name, keys, value)
            if IsSpellList(keys) then Unhide(src, review.name, keys, value) end
            written = written + 1
        end
        for _, a in ipairs(s.auto) do put(a.keys, a.new) end
        for _, r in ipairs(s.rows) do
            if r.spell then
                PutBack(src, review.name, r)
                if r.keep then kept = kept + 1 else written = written + 1 end
            elseif r.keep then
                Write(src, review.name, r.keys, r.mine)
                kept = kept + 1
            else
                put(r.keys, r.new)
            end
        end
        if s.id == "eui" then um.SyncUnlock(review.name) end
        if s.id == "forever" then s.bisAdded = AddBisLists(s.bis) end
    end
    local p = um.db.pending
    if p then
        p.applied[review.name] = true
        p.reopen = true
    end
    return written, kept
end

-- the new package becomes your base; NaowhUI's records follow, so its own
-- installer shows EllesmereUI and Naowh Forever as up to date
function um.Finish()
    local pkg, err = Package()
    if not pkg then return false, err end
    local recs = Records()
    for _, src in ipairs(SOURCES) do
        local rec = recs and recs[src.record]
        if type(rec) == "table" then
            rec.version = pkg.version
            rec.fingerprint = pkg.fp[src.id]
            rec.at = time()
        end
    end
    if type(NaowhUIDB) == "table" and type(NaowhUIDB.global) == "table" then NaowhUIDB.global.version = pkg.version end
    um.db.undo = { base = um.db.base, baseZ = um.db.baseZ, pending = um.db.pending, at = time() } -- Finish clicked too early: um.Undo
    um.db.base, um.db.baseZ = pkg, nil
    um.db.pending = nil
    um.ClearCache()
    return true
end

-- back to the old base: the update is pending again, profiles already applied stay done
-- (NaowhUI's records stay on the new version; Finish sets them again)
-- ---------------------------------------------------------------------------
-- The Naowh package (base, undo copy) is ~90 % of the saved file as a plain
-- table. Saved as one string instead: Forever's own C_EncodingUtil (CBOR,
-- Deflate, Base64), unpacked once at load. Packed only when the round trip
-- gives the same table back, else it stays plain.
local function Same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function Unpack(z)
    local E = C_EncodingUtil
    local ok, t = pcall(function()
        return E.DeserializeCBOR(E.DecompressString(E.DecodeBase64(z)))
    end)
    return ok and type(t) == "table" and t or nil
end
function um.Pack(t)
    local E = C_EncodingUtil
    if type(t) ~= "table" or not (E and E.SerializeCBOR and E.CompressString and E.EncodeBase64) then return nil end
    local ok, z = pcall(function() return E.EncodeBase64(E.CompressString(E.SerializeCBOR(t))) end)
    if not ok or type(z) ~= "string" or not Same(Unpack(z), t) then return nil end
    return z
end
function um.UnpackDB(db)
    -- unreadable: the packed copy stays, it is all there is of your old base
    if type(db.baseZ) == "string" then db.base = Unpack(db.baseZ) or db.base end
    if type(db.undo) == "table" and type(db.undo.baseZ) == "string" then
        db.undo.base = Unpack(db.undo.baseZ) or db.undo.base
        if db.undo.base then db.undo.baseZ = nil end
    end
    if db.base then db.baseZ = nil end
end
function um.PackDB(db)
    local z = um.Pack(db.base)
    if z then db.baseZ, db.base = z, nil end
    local u = db.undo
    z = type(u) == "table" and um.Pack(u.base)
    if z then u.baseZ, u.base = z, nil end
end

um.UNDO_DAYS = 7
function um.Undo()
    local u = um.db and um.db.undo
    if not (u and u.base) then return false end
    um.db.base, um.db.pending, um.db.undo = u.base, u.pending, nil
    um.ClearCache()
    return true
end

-- rows from the old snapshot merge (before this version of the module): same
-- shape, already NEW in the profile, the tick keeps the snapshot value
function um.LegacyReview(name)
    local m = um.db and um.db.merge
    if not (m and m.phase == "review" and type(m.sources) == "table") then return nil end
    local out = { name = nil, sources = {}, errors = {}, legacy = true }
    for _, src in ipairs(SOURCES) do
        local s = m.sources[src.id]
        if s and type(s.rows) == "table" and (not name or s.name == name) then
            out.name = s.name
            local rows = {}
            for _, r in ipairs(s.rows) do
                -- nothing of yours there: it stays NEW, as it already is
                if r.old ~= nil then
                    rows[#rows + 1] = { path = r.path, keys = r.keys, mine = Copy(r.old), new = Copy(r.new), keep = r.pick ~= "new" }
                end
            end
            out.sources[#out.sources + 1] = { id = src.id, label = src.label, rows = rows, auto = {}, same = 0 }
        end
    end
    return #out.sources > 0 and out or nil
end

function um.ApplyLegacy(review)
    local written, kept = 0, 0
    for _, s in ipairs(review.sources) do
        local src
        for _, x in ipairs(SOURCES) do if x.id == s.id then src = x end end
        for _, r in ipairs(s.rows) do
            if r.keep then
                Write(src, review.name, r.keys, r.mine) -- may be false: a switch you turned off
                kept = kept + 1
            else
                Write(src, review.name, r.keys, r.new)
                written = written + 1
            end
        end
        if s.id == "eui" then um.SyncUnlock(review.name) end
    end
    um.db.merge = nil
    return written, kept
end

-- ---------------------------------------------------------------------------
-- display

local function Spell(id)
    if type(id) ~= "number" then return tostring(id) end
    if id < 0 then
        local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(-id)
        return name or ("item " .. -id)
    end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return name or tostring(id)
end

local function Pretty(k)
    if type(k) == "number" then return "#" .. k end
    return (tostring(k):gsub("^EllesmereUI(%u)", "%1"))
end

local PART_LABEL = { spells = "CDM spells", scale = "UI scale", globals = "General", look = "Look" }

-- the raw path, for the tooltip
function um.Label(keys)
    local parts = {}
    for i, k in ipairs(keys) do
        if i == 1 then
            if PART_LABEL[k] then parts[#parts + 1] = PART_LABEL[k] end
        elseif not (i == 2 and k == "addons" and keys[1] == "profile") then
            parts[#parts + 1] = Pretty(k)
        end
    end
    return table.concat(parts, " > ")
end

local MIRROR_GROUP = { unlockLayout = true, specUnlockOverrides = true }

-- plain words for code names: "showInOtherPhase" -> "Show in other phase"
local WORDS = {
    qol = "quality of life", pos = "position", unlockPos = "position", ERB = "resource bar:",
    PAB = "player aura bar:", CDM = "cooldown bar:", TBB = "buff bar", EBS = "", np = "nameplate",
    cc = "CC", ldb = "LDB", fill = "fill color", bg = "background", hp = "health", cd = "cooldown",
}
local function Words(k)
    if type(k) == "number" then return tostring(k) end
    k = tostring(k):gsub("^EllesmereUI(%u)", "%1")
    if WORDS[k] then return (WORDS[k]:gsub("^%l", string.upper)) end
    local out = {}
    for w in k:gsub("_", " "):gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"):gmatch("%S+") do
        local mapped = WORDS[w] or WORDS[w:lower()]
        if mapped then
            if mapped ~= "" then out[#out + 1] = mapped end
        else
            out[#out + 1] = w:match("^%u%u") and w or w:lower()
        end
    end
    local s = table.concat(out, " ")
    return (s:gsub("^%l", string.upper):gsub(": (%l)", function(c) return ": " .. c:upper() end))
end
um.Words = Words

function um.Group(keys)
    if PART_LABEL[keys[1]] then return PART_LABEL[keys[1]] end
    if MIRROR_GROUP[keys[2]] then return "Layout positions" end
    return Words((keys[2] == "addons" and keys[3]) or keys[2] or "?")
end

-- a color channel or a coordinate: shown together with its siblings
local POS = { x = true, y = true, offsetX = true, offsetY = true, centerX = true, centerY = true,
    left = true, top = true, point = true, relPoint = true, relativePoint = true }
local function ColorBase(k)
    if type(k) ~= "string" then return nil end
    if k:match("^[rgba]$") then return "" end
    return k:match("^(%l%w-)[RGBA]$")
end
function um.Component(keys)
    local k = keys[#keys]
    if POS[k] then return "pos" end
    if ColorBase(k) then return "color" end
    return nil
end

local MIRROR = { unlockLayout = true, baselineLayout = true, specUnlockOverrides = true }

local SPEC_CLASS = {}
for class, ids in pairs({ Mage = { 62, 63, 64 }, Paladin = { 65, 66, 70 }, Warrior = { 71, 72, 73 },
    Druid = { 102, 103, 104, 105 }, Hunter = { 253, 254, 255 }, Priest = { 256, 257, 258 },
    Rogue = { 259, 260, 261 }, Shaman = { 262, 263, 264 }, Warlock = { 265, 266, 267 } }) do
    for i, id in ipairs(ids) do SPEC_CLASS[tostring(id)] = i == 1 and class or (class .. " " .. id) end
end

-- the bar's own name from EllesmereUI ("Minor Buffs"), else its key
function um.BarName(key)
    local prof = type(EllesmereUIDB) == "table" and Get(EllesmereUIDB, { "profiles", EllesmereUIDB.activeProfile or "",
        "addons", "EllesmereUICooldownManager", "cdmBars", "bars" })
    for _, bar in pairs(type(prof) == "table" and prof or {}) do
        if type(bar) == "table" and bar.key == key and type(bar.name) == "string" and bar.name ~= "" then return bar.name end
    end
    return (tostring(key):gsub("^%l", string.upper))
end

-- one entry per thing you would decide on: a color, a position, or a single value
local function ItemOf(keys)
    local skip = (keys[1] == "profile" and keys[2] == "addons") and 3 or 1
    for i = 2, #keys - 1 do
        if MIRROR[keys[i - 1]] and (keys[i] == "anchors" or keys[i] == "elems") then
            local el = keys[i + 1]
            return "layout\31" .. tostring(el), "pos", { el }, "position"
        end
    end
    local kind = um.Component(keys)
    local title = {}
    local last = kind and #keys - 1 or #keys
    for i = skip + 1, last do
        if not MIRROR[keys[i]] then title[#title + 1] = keys[i] end
    end
    if kind == "color" then
        local base = ColorBase(keys[#keys])
        if base ~= "" then title[#title + 1] = base end
        return um.PathKey({ unpack(keys, 1, #keys - 1) }) .. "\31" .. base, kind, title, "color"
    elseif kind == "pos" then
        return um.PathKey({ unpack(keys, 1, #keys - 1) }), kind, title, "position"
    end
    return um.PathKey(keys), nil, title
end

local function TitleOf(parts, tail)
    local out = {}
    for _, k in ipairs(parts) do
        local w = Words(k)
        if w ~= "" and w:lower() ~= (out[#out] or ""):lower() then out[#out + 1] = w end
    end
    if tail and not (out[#out] or ""):lower():find(tail, 1, true) then out[#out + 1] = (tail:gsub("^%l", string.upper)) end
    if #out == 0 then out[1] = "Setting" end
    return table.concat(out, "  ·  ")
end

local function Num(v) return type(v) == "number" and v or nil end

-- how far Naowh moves it, from the coordinates that changed
local function Moved(rows)
    local dx, dy
    for _, r in ipairs(rows) do
        local k, m, n = r.keys[#r.keys], Num(r.mine), Num(r.new)
        if m and n then
            if (k == "y" or k == "offsetY" or k == "centerY" or k == "top") and not dy then dy = n - m end
            if (k == "x" or k == "offsetX" or k == "centerX" or k == "left") and not dx then dx = n - m end
        end
    end
    local parts = {}
    if dy and math.abs(dy) >= 1 then parts[#parts + 1] = ("%d px %s"):format(math.floor(math.abs(dy) + 0.5), dy < 0 and "down" or "up") end
    if dx and math.abs(dx) >= 1 then parts[#parts + 1] = ("%d px %s"):format(math.floor(math.abs(dx) + 0.5), dx < 0 and "left" or "right") end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ")
end
um.Moved = Moved

local function Color(t, base)
    if type(t) ~= "table" then return nil end
    local function c(ch) return Num(t[base == "" and ch or (base .. ch:upper())]) end
    local r, g, b = c("r"), c("g"), c("b")
    if not (r and g and b) then return nil end
    return { r, g, b }
end

-- rows -> items; ticking an item ticks every row in it
function um.Items(rows)
    local items, byKey = {}, {}
    for _, r in ipairs(rows) do
        local key, kind, title, tail
        if r.spell then -- the same move on several classes is one decision
            key, title = "spell" .. SEP .. r.spell .. SEP .. r.from .. SEP .. r.to, {}
        else
            key, kind, title, tail = ItemOf(r.keys)
        end
        local it = byKey[key]
        if not it then
            it = { key = key, kind = kind, rows = {}, title = r.spell and Spell(r.spell) or ASK[um.PathKey(r.keys)] or TitleOf(title, tail), group = um.Group(r.keys) }
            byKey[key] = it
            items[#items + 1] = it
        end
        it.rows[#it.rows + 1] = r
    end
    for _, it in ipairs(items) do
        local first = it.rows[1]
        it.paths = {}
        for _, r in ipairs(it.rows) do it.paths[#it.paths + 1] = um.Label(r.keys) end
        if it.kind == "color" then
            local base = ColorBase(first.keys[#first.keys])
            it.mineColor, it.newColor = Color(first.mineUp, base), Color(first.newUp, base)
            it.note = "Naowh changes the color"
        elseif it.kind == "pos" then
            local moved = Moved(it.rows)
            it.note = moved and ("Naowh moves it " .. moved) or "Naowh anchors it differently"
            it.newText = moved or "moved"
        elseif first.spell then
            local classes = {}
            for _, r in ipairs(it.rows) do classes[#classes + 1] = tostring(SPEC_CLASS[tostring(r.keys[3])] or r.keys[3]) end
            table.sort(classes)
            it.note = (#classes > 3 and #classes .. " classes" or table.concat(classes, ", ")) .. ": Naowh has it now, on another bar"
        end
    end
    return items
end

function um.SetKeep(item, keep)
    for _, r in ipairs(item.rows) do r.keep = keep end
end
function um.Keep(item)
    for _, r in ipairs(item.rows) do if not r.keep then return false end end
    return true
end

function um.Value(v)
    if v == nil then return "|cff777777not set|r" end
    if v == true then return "On" end
    if v == false then return "Off" end
    if type(v) == "number" then
        if v == math.floor(v) then return tostring(v) end
        return (("%.2f"):format(v):gsub("0+$", ""):gsub("%.$", ""))
    end
    if type(v) == "string" then
        if v == "" then return "|cff777777empty|r" end
        return #v > 26 and (v:sub(1, 24) .. "..") or v
    end
    if IsList(v) then return #v .. " entries" end
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    return n == 0 and "|cff777777empty|r" or (n .. " settings")
end

function um.Details(v, spells)
    if type(v) ~= "table" then return nil end
    local lines = {}
    if IsList(v) then
        for i, x in ipairs(v) do
            lines[#lines + 1] = i .. ". " .. (spells and Spell(x) or tostring(x))
            if i >= 30 then lines[#lines + 1] = "..."; break end
        end
    else
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for i, k in ipairs(keys) do
            lines[#lines + 1] = Pretty(k) .. ": " .. um.Value(v[k])
            if i >= 30 then lines[#lines + 1] = "..."; break end
        end
    end
    return lines
end

function um.OpenInstaller()
    if NaowhUI_AddonCompartmentFunc then NaowhUI_AddonCompartmentFunc(); return true end
    local nui = NUI()
    if nui and nui.RunInstaller then nui:RunInstaller(); return true end
    return false
end

-- ---------------------------------------------------------------------------
-- login

local function Open()
    if root.OpenHub then root.OpenHub("merge") end
end

-- returns what happened, for the tests
function um.OnLogin()
    if um.LegacyReview() then
        Open()
        return "legacy"
    end
    local ok, err = um.Bootstrap()
    if not ok then
        if err then root.Say("Update merge: " .. err) end
        return "nobase"
    end
    local p = um.Check()
    if not p then return nil end
    if not p.opened or p.reopen then
        p.opened, p.reopen = true, nil
        Open()
        return "opened"
    end
    root.Say(("NaowhUI %s waits to be merged: /mu > Update merge"):format(tostring(p.version)))
    return "reminded"
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "MirogaUtilities" then return end
        if root.Off("UpdateMerge", self) then return end
        local db = type(MirogaUpdateMergeDB) == "table" and MirogaUpdateMergeDB or {}
        MirogaUpdateMergeDB = db
        db.keep, db.seeded, db.skipVersion = nil, nil, nil   -- the old keep list: yours is found by itself now
        -- the undo copy doubles the base in the saved file: kept 7 days
        if type(db.undo) == "table" then
            db.undo.at = db.undo.at or time()
            if time() - db.undo.at > um.UNDO_DAYS * 86400 then db.undo = nil end
        end
        um.UnpackDB(db)
        um.db = db
        events:RegisterEvent("PLAYER_LOGOUT")
        return
    end
    if not um.db then return end
    if event == "PLAYER_LOGOUT" then um.PackDB(um.db); return end
    C_Timer.After(3, function()
        local function run()
            local ok, err = pcall(um.OnLogin)
            if not ok then root.Say("Update merge: " .. tostring(err)) end
        end
        if not InCombatLockdown() then run(); return end
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("PLAYER_REGEN_ENABLED")
        wait:SetScript("OnEvent", function(f) f:UnregisterAllEvents(); run() end)
    end)
end)
