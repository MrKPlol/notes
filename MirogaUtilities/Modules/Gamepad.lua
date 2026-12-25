-- Gamepad: fills the game's own gamepad action bars (Forever's console HUD,
-- Options > Gamepad > Gamepad UI) with a ready layout for this character.
-- Only the gamepad storage is touched: C_GamepadUI says which action slots
-- belong to it, the keyboard/mouse bars and every key binding stay as they are.
-- Only EMPTY gamepad slots get a spell; a slot you filled yourself (or the game
-- filled when you learned a spell) is never changed. Nothing happens in combat.
--
-- The layout, the same idea for every class (Xbox names, the Claw has them):
--   RT + A/X/B/Y      main rotation: A = filler/builder, X = second, B = finisher/big hit, Y = DoT/debuff
--   RT + d-pad        down = AoE, left/right = more rotation, up = short cooldown/proc
--   LT + X/Y/B/A      X = interrupt, Y = taunt/threat, B = hard CC, A = charge/move
--   LT + d-pad        up = big defensive, down = self heal, left = slow/root, right = escape
--   LT+RT + A/X/B/Y   big cooldowns (A first)
--   LT+RT + d-pad     left = AoE CC, up = resurrect, right = dispel, down = group utility
--   d-pad alone       forms, stances, aspects, armor
--   page 2            buffs and the rest, in the order the game itself fills free slots
-- Forms and stances (cat, bear, battle/defensive/berserker stance, stealth) have
-- their own gamepad bar that takes RT's place; it gets the same positions.
-- Each slot lists spells in order: the first one this character knows wins,
-- so talents pick the build (Mortal Strike, Bloodthirst or Shield Slam on RT+A).
local _, root = ...

local gp = {}
root.Gamepad = gp

-- Forever: C_ActionBar.HasAction (the old global is not guaranteed)
local function HasAction(idx)
    local fn = C_ActionBar and C_ActionBar.HasAction or _G.HasAction
    return fn ~= nil and fn(idx) == true
end

-- page unit slot ids of the game (Blizzard_GamepadActionBars/ActionBindingUtil.lua)
local SLOT = {
    T_L = 1, T_U = 2, T_R = 3, T_D = 4,
    LT_L = 9, LT_U = 10, LT_R = 11, LT_D = 12, LT_X = 13, LT_Y = 14, LT_B = 15, LT_A = 16,
    RT_L = 17, RT_U = 18, RT_R = 19, RT_D = 20, RT_X = 21, RT_Y = 22, RT_B = 23, RT_A = 24,
    LR_L = 25, LR_U = 26, LR_R = 27, LR_D = 28, LR_X = 29, LR_Y = 30, LR_B = 31, LR_A = 32,
}
gp.SLOT = SLOT
-- a stance bar's 8 buttons: d-pad left/up/right/down, then X Y B A
local STANCE = { L = 1, U = 2, R = 3, D = 4, X = 5, Y = 6, B = 7, A = 8 }
gp.STANCE = STANCE
-- the game's own order for free slots (Blizzard_GamepadActionBars/IconIntro.lua)
local PUSH_ORDER = { 24, 21, 23, 22, 12, 9, 11, 10, 16, 13, 15, 14, 20, 17, 19, 18, 4, 1, 3, 2,
    32, 29, 31, 30, 28, 25, 27, 26 }
local PER_PAGE = 28          -- 32 page unit slots minus the 4 reserved (A/B/X/Y without modifier)
local PAGES = 3
local FIRST_RESERVED = 5

-- ---------------------------------------------------------------------------
-- layouts. Spell ids are only used for their (localized) name; the highest rank
-- in the spell book is what gets placed.

gp.LAYOUTS = {
    DRUID = {
        slots = {
            RT_A = { 5176 }, RT_X = { 8921 }, RT_B = { 417157, 2912 }, RT_Y = { 5570 },
            RT_L = { 774 }, RT_U = { 8936 }, RT_R = { 408247, 5185 }, RT_D = { 408120, 18562 },
            LT_X = { 410176, 5211 }, LT_Y = { 6795 }, LT_B = { 2637 }, LT_A = { 1238122, 16979, 1850 },
            LT_U = { 408024, 22812 }, LT_D = { 22842 }, LT_L = { 339, 16689 }, LT_R = { 1850 },
            LR_A = { 417141 }, LR_X = { 29166 }, LR_B = { 17116 }, LR_Y = { 5229 },
            LR_L = { 5209 }, LR_U = { 20484 }, LR_R = { 2782, 2893 }, LR_D = { 740 },
            T_L = { 768 }, T_U = { 9634, 5487 }, T_R = { 24858, 1066 }, T_D = { 783 },
        },
        variants = {
            -- healer talents: heals on the face buttons, damage on the d-pad
            { role = "HEAL", when = { 18562, 408120, 17116 }, notWhen = { 16979, 417141 }, slots = {
                RT_A = { 408247, 5185 }, RT_X = { 774 }, RT_B = { 8936 }, RT_Y = { 18562 },
                RT_L = { 5176 }, RT_U = { 8921 }, RT_R = { 2912 }, RT_D = { 408120, 740 } } },
        },
        stances = {
            cat = { A = { 5221, 1082 }, X = { 1822 }, B = { 22568 }, Y = { 1079 },
                L = { 1082 }, U = { 5217 }, R = { 770 }, D = { 407995 } },
            prowl = { A = { 6785 }, X = { 9005 }, B = { 5221 }, Y = { 1822 },
                L = { 1082 }, U = { 5217 }, R = { 770 }, D = { 407995 } },
            bear = { A = { 6807 }, X = { 414644 }, B = { 407995 }, Y = { 99 },
                L = { 770 }, U = { 5229 }, R = { 5211 }, D = { 769, 779 } },
            moonkin = "base", travel = false, aquatic = false,
        },
        extra = { 1126, 467, 16864, 21849, 16914, 439748, 414684, 1322605, 8998, 2908, 2893, 18960, 5225, 1066 },
    },
    WARRIOR = {
        slots = {
            RT_A = { 12294, 23881, 78 }, RT_X = { 7384 }, RT_B = { 5308 }, RT_Y = { 772 },
            RT_L = { 78 }, RT_U = { 402927, 12292 }, RT_R = { 1464, 402911 }, RT_D = { 6343, 845 },
            LT_X = { 6552, 72 }, LT_Y = { 355, 694 }, LT_B = { 5246, 12809 }, LT_A = { 100, 20252 },
            LT_U = { 871, 12975 }, LT_D = { 12975, 402913 }, LT_L = { 1715, 12323 }, LT_R = { 20252 },
            LR_A = { 1719, 12328 }, LR_X = { 12328 }, LR_B = { 20230 }, LR_Y = { 12292 },
            LR_L = { 1161 }, LR_U = { 426490 }, LR_R = { 676 }, LR_D = { 1160 },
            T_L = { 2457 }, T_U = { 71 }, T_R = { 2458 }, T_D = { 2687, 18499 },
        },
        stances = {
            battle = { A = { 12294, 23881, 78 }, X = { 7384 }, B = { 5308 }, Y = { 772 },
                L = { 78 }, U = { 402927, 12292 }, R = { 1464, 402911 }, D = { 6343, 845 } },
            berserker = { A = { 23881, 12294, 402911 }, X = { 1680 }, B = { 5308 }, Y = { 78 },
                L = { 1464 }, U = { 18499 }, R = { 402911 }, D = { 845 } },
            defensive = { A = { 23922, 403196, 7386 }, X = { 6572 }, B = { 7386, 403196 }, Y = { 78 },
                L = { 2565 }, U = { 2687 }, R = { 12809 }, D = { 6343, 440488, 845 } },
        },
        extra = { 6673, 403215, 7386, 1310222, 1329555, 403228, 429765, 2565, 18499, 2687 },
    },
    HUNTER = {
        slots = {
            RT_A = { 3044 }, RT_X = { 2643 }, RT_B = { 409433, 19434 }, RT_Y = { 1978 },
            RT_L = { 2973 }, RT_U = { 409379, 1130 }, RT_R = { 1495 }, RT_D = { 13813, 1510, 425711 },
            LT_X = { 19577, 19503 }, LT_Y = { 1130, 20736 }, LT_B = { 1499 }, LT_A = { 781 },
            LT_U = { 19263 }, LT_D = { 136 }, LT_L = { 5116, 2974 }, LT_R = { 5384 },
            LR_A = { 3045 }, LR_X = { 19574 }, LR_B = { 23989 }, LR_Y = { 1310687, 1293241 },
            LR_L = { 19503 }, LR_U = { 982 }, LR_R = { 19801 }, LR_D = { 13809 },
            T_L = { 13165 }, T_U = { 5118 }, T_R = { 415423, 13163 }, T_D = { 883 },
        },
        variants = {
            -- melee weave (Survival): Raptor Strike and Mongoose Bite on the best buttons
            { when = { 415320, 425711, 19306 }, slots = {
                RT_A = { 2973 }, RT_X = { 1495 }, RT_L = { 3044 }, RT_R = { 415320, 2643 } } },
        },
        extra = { 13159, 20043, 19506, 2974, 19306, 1317257, 415320, 3674, 3043, 3034, 20736, 1543,
            6991, 2641, 1515, 1462, 6197, 1494 },
    },
    ROGUE = {
        slots = {
            RT_A = { 399956, 424785, 16511, 1752 }, RT_X = { 53 }, RT_B = { 2098 }, RT_Y = { 5171 },
            RT_L = { 1943 }, RT_U = { 424799, 425012, 8647 }, RT_R = { 14278, 14251 }, RT_D = { 13877, 400012 },
            LT_X = { 1766 }, LT_Y = { 1966 }, LT_B = { 408, 1776 }, LT_A = { 2983 },
            LT_U = { 5277 }, LT_D = { 1856 }, LT_L = { 1776, 399986 }, LT_R = { 1856 },
            LR_A = { 13750, 14177, 1316709 }, LR_X = { 14177 }, LR_B = { 14185 }, LR_Y = { 1316709 },
            LR_L = { 2094 }, LR_D = { 1725 },
            T_L = { 1784 }, T_U = { 8647 }, T_R = { 2836 }, T_D = { 1842 },
        },
        stances = {
            stealth = { A = { 1833 }, X = { 703 }, B = { 8676 }, Y = { 2070 },
                L = { 399985 }, U = { 1725 }, R = { 14183 }, D = { 921 } },
        },
        extra = { 1329283, 400009, 424919, 398196, 14251, 438040, 1860 },
    },
    MAGE = {
        slots = {
            RT_A = { 116, 133 }, RT_X = { 400640, 5143 }, RT_B = { 2136 }, RT_Y = { 440802, 5143 },
            RT_L = { 120 }, RT_U = { 425121, 12043 }, RT_R = { 1449 }, RT_D = { 10, 1449 },
            LT_X = { 2139 }, LT_Y = { 475 }, LT_B = { 118 }, LT_A = { 1953 },
            LT_U = { 11958 }, LT_D = { 11426, 1463 }, LT_L = { 122 }, LT_R = { 1463 },
            LR_A = { 11129, 12042, 425121 }, LR_X = { 12043 }, LR_B = { 12472 }, LR_Y = { 12051 },
            LR_L = { 11113 }, LR_U = { 1318827 }, LR_R = { 475 }, LR_D = { 1449 },
            T_L = { 6117, 7302, 168 }, T_U = { 1459 }, T_R = { 543 }, T_D = { 6143 },
        },
        variants = {
            { when = { 11129, 11366, 11113, 400613 }, slots = {
                RT_A = { 133 }, RT_X = { 2948 }, RT_Y = { 11366, 400613 }, RT_L = { 400613, 11113 },
                RT_R = { 401502, 1449 }, RT_D = { 2120, 1449 } } },
            { when = { 12042, 400574 }, slots = {
                RT_A = { 400574, 5143 }, RT_X = { 5143 }, RT_Y = { 400610 }, RT_D = { 1449 } } },
        },
        extra = { 5504, 587, 23028, 130, 1008, 604, 401417, 412510, 401462 },
    },
    PRIEST = {
        slots = {
            RT_A = { 585 }, RT_X = { 589 }, RT_B = { 14914 }, RT_Y = { 8092 },
            RT_L = { 2061 }, RT_U = { 17 }, RT_R = { 2060, 2054, 2050 }, RT_D = { 596, 15237, 401946 },
            LT_X = { 15487 }, LT_Y = { 586 }, LT_B = { 8122 }, LT_A = { 139 },
            LT_U = { 13908, 425294, 402004 }, LT_D = { 402174, 139 }, LT_L = { 9484 }, LT_R = { 586 },
            LR_A = { 10060, 14751, 401977 }, LR_X = { 14751 }, LR_B = { 401977 }, LR_Y = { 401859, 402174 },
            LR_L = { 8122 }, LR_U = { 2006 }, LR_R = { 527 }, LR_D = { 552, 528 },
            T_L = { 588 }, T_U = { 1243 }, T_R = { 15473, 14752 }, T_D = { 976 },
        },
        variants = {
            { when = { 15473, 15407, 15286 }, slots = {
                RT_A = { 15407, 585 }, RT_B = { 8092 }, RT_Y = { 402668, 2944 }, RT_L = { 401955 },
                RT_R = { 431655, 425204 }, RT_D = { 413259 } } },
        },
        extra = { 21562, 27681, 6346, 2651, 1706, 605, 453, 8129 },
    },
    PALADIN = {
        slots = {
            RT_A = { 678, 679 }, RT_X = { 20271 }, RT_B = { 879, 415068 }, RT_Y = { 20154, 20375 },
            RT_L = { 24275, 24239 }, RT_U = { 20162 }, RT_R = { 407778, 20473 }, RT_D = { 26573, 20116, 407778 },
            LT_X = { 425609, 853 }, LT_Y = { 853 }, LT_B = { 20066, 853 }, LT_A = { 1044 },
            LT_U = { 642, 498 }, LT_D = { 19750, 635 }, LT_L = { 1311015 }, LT_R = { 1022 },
            LR_A = { 407788 }, LR_X = { 20216 }, LR_B = { 633 }, LR_Y = { 6940 },
            LR_L = { 2812, 2878 }, LR_U = { 7328 }, LR_R = { 4987, 1152 }, LR_D = { 19752 },
            T_L = { 465, 7294 }, T_U = { 19740, 20217, 19742 }, T_R = { 19746 }, T_D = { 20166, 20165 },
        },
        variants = {
            { role = "TANK", when = { 20925, 407632, 440658 }, slots = {
                RT_A = { 407632, 440658, 678 }, RT_B = { 20925 }, RT_R = { 440658 }, RT_U = { 25780 } } },
            { role = "HEAL", when = { 20473, 20216 }, notWhen = { 407778, 20375 }, slots = {
                RT_A = { 635 }, RT_X = { 19750 }, RT_B = { 20473 }, RT_Y = { 20271 },
                RT_L = { 458856 }, RT_R = { 412019 } } },
        },
        extra = { 25780, 20164, 20163, 20185, 25782, 25898, 25894, 19891, 19888, 19876, 2878, 5502 },
    },
    SHAMAN = {
        slots = {
            RT_A = { 17364, 408507, 403 }, RT_X = { 8042 }, RT_B = { 8050 }, RT_Y = { 403 },
            RT_L = { 8056 }, RT_U = { 324, 408510 }, RT_R = { 408507, 408490 }, RT_D = { 408341, 8190, 421 },
            LT_X = { 8042 }, LT_Y = { 370 }, LT_B = { 2484 }, LT_A = { 2645 },
            LT_U = { 5730 }, LT_D = { 8004, 331 }, LT_L = { 8056 }, LT_R = { 8177 },
            LR_A = { 16188, 425336 }, LR_X = { 3599 }, LR_B = { 8512 }, LR_Y = { 8075 },
            LR_L = { 8143 }, LR_U = { 2008 }, LR_R = { 526, 2870 }, LR_D = { 16190, 5675, 5394 },
            T_L = { 8232, 8017, 8024 }, T_U = { 324 }, T_R = { 8835 }, T_D = { 2645 },
        },
        variants = {
            { role = "HEAL", when = { 408521, 408514, 16190 }, slots = {
                RT_A = { 331 }, RT_X = { 8004 }, RT_B = { 408521, 8050 }, RT_Y = { 1064 },
                RT_L = { 408514 }, RT_R = { 403 }, RT_U = { 408510, 324 }, RT_D = { 415236, 1064 } } },
            { when = { 16166, 408490 }, notWhen = { 17364, 408507 }, slots = {
                RT_A = { 403 }, RT_X = { 421 }, RT_Y = { 408490, 8042 }, RT_D = { 421, 408341 } } },
        },
        extra = { 8033, 8227, 5394, 8184, 8181, 10595, 8071, 15107, 8166, 8170, 6495, 546, 131, 556, 36936 },
    },
    WARLOCK = {
        slots = {
            RT_A = { 686 }, RT_X = { 172 }, RT_B = { 980 }, RT_Y = { 348 },
            RT_L = { 403677, 689 }, RT_U = { 1454 }, RT_R = { 18265 }, RT_D = { 5740, 1949 },
            LT_X = { 6789 }, LT_Y = { 1714 }, LT_B = { 5782 }, LT_A = { 6229 },
            LT_U = { 1326057 }, LT_D = { 755 }, LT_L = { 18223 }, LT_R = { 5484 },
            LR_A = { 18288, 403789 }, LR_X = { 18708 }, LR_B = { 1122 }, LR_Y = { 6353 },
            LR_L = { 5484 }, LR_U = { 693 }, LR_R = { 710 }, LR_D = { 755 },
            T_L = { 403619, 706, 687 }, T_U = { 691, 697, 688 }, T_R = { 5699 }, T_D = { 5697 },
        },
        variants = {
            { when = { 17962, 1293817, 17877, 403629 }, slots = {
                RT_A = { 412758, 686 }, RT_X = { 348 }, RT_B = { 1293817, 17962 }, RT_Y = { 403629, 686 },
                RT_L = { 17877 }, RT_R = { 6353 } } },
        },
        extra = { 702, 704, 1010, 440892, 1120, 5138, 5676, 712, 126, 698, 132, 5500, 2362, 6366 },
    },
}

-- the shapeshift form ids of the game (GetShapeshiftFormID)
local FORM_KEY = { [1] = "cat", [5] = "bear", [8] = "bear", [31] = "moonkin", [3] = "travel", [4] = "aquatic",
    [27] = "travel", [29] = "travel", [17] = "battle", [18] = "defensive", [19] = "berserker", [30] = "stealth" }

local f = CreateFrame("Frame")
local function db()
    return root.DB("MirogaUtilitiesDB", "gamepad", { placed = {}, stanceCVarSaved = false, backup = {}, takenOver = false })
end

local function api()
    local g = C_GamepadUI
    return g and g.GetFirstGamepadActionStorageSlotIndex and g.IsValidGamepadActionStorageSlotIndex and g or nil
end

-- the storage index for page 1-3 and a page unit slot (copy of the game's formula)
function gp.StorageIndex(page, slot)
    local g = api()
    if not g or page < 1 or page > PAGES or slot < 1 or slot > 32 then return nil end
    if slot >= FIRST_RESERVED and slot < FIRST_RESERVED + 4 then return nil end
    local idx = g.GetFirstGamepadActionStorageSlotIndex() + (page - 1) * PER_PAGE + slot - 1
    if slot >= FIRST_RESERVED then idx = idx - 4 end
    return idx
end

-- name -> spell book slot of the best rank this character knows (active spells only)
local function SpellBook()
    local map, rank = {}, {}
    local sb = C_SpellBook
    if not (sb and sb.GetNumSpellBookSkillLines) then return map end
    local bank = Enum.SpellBookSpellBank.Player
    local SPELL = Enum.SpellBookItemType.Spell
    for line = 1, sb.GetNumSpellBookSkillLines() do
        local info = sb.GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide and not info.offSpecID then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = sb.GetSpellBookItemInfo(slot, bank)
                if item and item.itemType == SPELL and not item.isPassive and not item.isOffSpec then
                    local r = tonumber(item.subName and item.subName:match("(%d+)")) or 0
                    if not map[item.name] or r >= rank[item.name] then map[item.name], rank[item.name] = slot, r end
                end
            end
        end
    end
    return map
end

local function Known(book, id)
    local name = C_Spell.GetSpellName(id)
    return name and book[name] and name or nil
end

local function AnyKnown(book, ids)
    for _, id in ipairs(ids or {}) do if Known(book, id) then return true end end
    return false
end

-- the class layout with the first matching talent variant laid over it.
-- Your own choice of role goes first: before the first talents nothing tells tank from damage.
function gp.Layout(class, book)
    local base = gp.LAYOUTS[class]
    if not base then return nil end
    local slots, role = {}, db().role
    for k, v in pairs(base.slots) do slots[k] = v end
    for _, var in ipairs(base.variants or {}) do
        local fits = AnyKnown(book, var.when) and not AnyKnown(book, var.notWhen)
        if role then fits = (var.role or "DAMAGE") == role and (fits or role ~= "DAMAGE") end
        if fits then
            for k, v in pairs(var.slots) do slots[k] = v end
            break
        end
    end
    if db().fight == "GROUP" then slots.RT_X, slots.RT_D = slots.RT_D, slots.RT_X end -- groups: the area spell on the second best button
    return slots, base
end

-- what the class layout's buttons are for
local ROLE = { RT_A = "rotation", RT_X = "rotation", RT_B = "rotation", RT_Y = "rotation", RT_L = "rotation", RT_R = "rotation",
    RT_U = "short cooldown", RT_D = "area", LT_X = "interrupt", LT_Y = "taunt or threat", LT_B = "crowd control", LT_A = "movement",
    LT_U = "defensive", LT_D = "self heal", LT_L = "slow", LT_R = "escape" }
local function RoleOf(key)
    if db().fight == "GROUP" then key = key == "RT_X" and "RT_D" or key == "RT_D" and "RT_X" or key end
    return ROLE[key] or key:find("^LR_") and "big cooldown or help" or "form, stance or aura"
end
-- forms whose layout has an area spell on d-pad down
local AREA_FORM = { bear = true, battle = true, berserker = true, defensive = true }

-- what this character's gamepad storage already holds: spell names (no duplicates)
local function Present(indexes)
    local have = {}
    for _, idx in ipairs(indexes) do
        if HasAction(idx) then
            local kind, id = GetActionInfo(idx)
            if kind == "spell" and id then
                local n = C_Spell.GetSpellName(id)
                if n then have[n] = true end
            end
        end
    end
    return have
end

-- picks the first known spell of a list; nil = leave the slot as it is.
-- pre = already on the pad before this pass (yours or the game's: never moved, the slot stays empty),
-- now = placed by this pass in a better slot (the next spell of the list gets this one)
local function Pick(book, ids, pre, now)
    for _, id in ipairs(ids or {}) do
        local name = Known(book, id)
        if name then
            if pre[name] then return nil end
            if not (now and now[name]) then return name end
        end
    end
end

local function Place(idx, book, name)
    if HasAction(idx) then return false end
    ClearCursor()
    C_SpellBook.PickupSpellBookItem(book[name], Enum.SpellBookSpellBank.Player)
    local kind = GetCursorInfo()
    if kind ~= "spell" then ClearCursor(); return false end
    PlaceAction(idx)
    ClearCursor()
    if not HasAction(idx) then return false end
    db().placed[idx] = name
    return true
end

local function StandardIndexes()
    local list = {}
    for page = 1, PAGES do
        for slot = 1, 32 do
            local idx = gp.StorageIndex(page, slot)
            if idx then list[#list + 1] = idx end
        end
    end
    return list
end

-- the gamepad stance bar of the form you are in: first storage index and layout key
local function ActiveStance()
    local g = api()
    if not (g and g.GetFirstGamepadActionBarStorageSlotIndexForActiveStance) then return nil end
    if not (C_ActionBar and C_ActionBar.HasBonusActionBar and C_ActionBar.HasBonusActionBar()) then return nil end
    local first = g.GetFirstGamepadActionBarStorageSlotIndexForActiveStance()
    -- safety: only storage behind the 3 standard gamepad pages, never a keyboard bar slot
    local stdEnd = g.GetFirstGamepadActionStorageSlotIndex() + PAGES * PER_PAGE
    if not first or first < stdEnd then return nil end
    local key = FORM_KEY[GetShapeshiftFormID() or 0]
    if key == "cat" and IsStealthed() then key = "prowl" end
    return first, key
end

-- ---------------------------------------------------------------------------
-- the plan: every action of your keyboard bars (spells with their rank, macros, items)
-- gets a pad button. What the class layout above knows goes where it says (rotation,
-- interrupt, defensive ...), the rest by how easy its key is. The keyboard bars are only read.

-- binding command prefix -> first keyboard action slot - 1 (Forever's bar pages)
local BARS = {
    { "ACTIONBUTTON", 0 }, { "MULTIACTIONBAR1BUTTON", 60 }, { "MULTIACTIONBAR2BUTTON", 48 },
    { "MULTIACTIONBAR3BUTTON", 24 }, { "MULTIACTIONBAR4BUTTON", 36 }, { "MULTIACTIONBAR5BUTTON", 144 },
    { "MULTIACTIONBAR6BUTTON", 156 }, { "MULTIACTIONBAR7BUTTON", 168 },
}
local KEY_COST = {}
for k in ("1 2 3 4 Q E R F BUTTON3 BUTTON4 BUTTON5"):gmatch("%S+") do KEY_COST[k] = 1 end
for k in ("5 T G C Z X V Y"):gmatch("%S+") do KEY_COST[k] = 2 end
for k in ("6 7 8 9 0 ^ ´ ß ẞ TAB"):gmatch("%S+") do KEY_COST[k] = 3 end
local MOD_COST = { SHIFT = 2, CTRL = 3, ALT = 3, META = 4 }

-- how hard a key is to reach on the keyboard: lower = the button you press most
function gp.KeyCost(key)
    if type(key) ~= "string" or key == "" then return 1000 end
    local cost = 0
    while true do
        local mod, rest = key:match("^(%u+)%-(.+)$")
        if not (mod and MOD_COST[mod]) then break end
        cost, key = cost + MOD_COST[mod], rest
    end
    return cost + (KEY_COST[key] or (key:match("^NUMPAD") and 4) or 5)
end

-- the pad, easiest first. A form's bar takes RT's place
gp.RT_ORDER = { "RT_A", "RT_X", "RT_B", "RT_Y", "RT_D", "RT_L", "RT_R", "RT_U" }
local FACES = { "LT_A", "LT_X", "LT_B", "LT_Y" }
local FAR = { "LR_A", "LR_X", "LR_B", "LR_Y", "T_L", "T_U", "T_R", "T_D", "LR_D", "LR_L", "LR_R", "LR_U", "LT_D", "LT_L", "LT_R", "LT_U" }

-- a macro's name: the id GetActionInfo gives for a macro that shows a spell or
-- item is that spell's or item's id (and changes with it), not the macro's index
local function MacroName(slot)
    local fn = C_ActionBar and C_ActionBar.GetActionText or _G.GetActionText
    return fn and fn(slot) or nil
end

-- every macro with this name: { index, icon, body }; mixed = they are not all the same macro
local function Macros(name)
    local out, mixed = {}, false
    local numAccount, numChar = GetNumMacros()
    local base = Constants and Constants.MacroConsts and Constants.MacroConsts.MAX_ACCOUNT_MACROS or 120
    local function Look(from, to)
        for i = from, to do
            local n, icon, body = GetMacroInfo(i)
            if n == name then
                out[#out + 1] = { i, icon, body }
                if body ~= out[1][3] then mixed = true end
            end
        end
    end
    Look(1, numAccount or 0)
    Look(base + 1, base + (numChar or 0))
    return out, mixed
end

-- index, name and body of the macro on a slot, or nil when several different ones fit
local function MacroExact(slot)
    local name = MacroName(slot)
    if not name then return nil end
    local list, mixed = Macros(name)
    local hit = list[1]
    if mixed then
        local tex = C_ActionBar and C_ActionBar.GetActionTexture or _G.GetActionTexture
        local want = tex and tex(slot)
        hit = nil
        for _, m in ipairs(list) do
            if m[2] == want then
                if hit and hit[3] ~= m[3] then return nil end
                hit = hit or m
            end
        end
    end
    if hit then return hit[1], name, hit[3] end
end

local function Sig(slot)
    if not HasAction(slot) then return nil end
    local kind, id = GetActionInfo(slot)
    if kind == "macro" then id = MacroName(slot) or id end
    return kind and id and (kind .. ":" .. tostring(id)) or nil
end

-- a kind the game has no pickup function for is missing here: it is never taken off the pad
local PICKUP = {
    spell = C_Spell and C_Spell.PickupSpell or _G.PickupSpell,
    macro = _G.PickupMacro,
    item = C_Item and C_Item.PickupItem or _G.PickupItem,
    equipmentset = C_EquipmentSet and C_EquipmentSet.PickupEquipmentSet,
}

-- is what sits on the slot still what this module put there?
local function Mine(idx)
    local mark = db().placed[idx]
    if not mark or not HasAction(idx) then return false end
    local kind, id = GetActionInfo(idx)
    -- the mark holds a macro's name: with different macros of that name it could be yours
    if kind == "macro" and select(2, Macros(MacroName(idx))) then return false end
    return Sig(idx) == mark or (kind == "spell" and C_Spell.GetSpellName(id) == mark)
end

-- copies keyboard slot src onto gamepad slot idx; a gamepad slot you changed yourself stays,
-- and the old action goes only when the game really took the new one
local function Copy(src, idx)
    local want, cur = Sig(src), Sig(idx)
    local d = db()
    if not want then return false end
    if cur == want then
        if d.placed[idx] ~= want then d.placed[idx] = Mine(idx) and want or nil end -- the same action put there by you stays yours
        return false
    end
    if cur ~= nil and not Mine(idx) then return false end
    local kind, id = GetActionInfo(src)
    if kind == "macro" then id = MacroExact(src) end
    local pick = PICKUP[kind]
    if not (pick and id) then return false end
    ClearCursor()
    pick(id)
    if GetCursorInfo() then PlaceAction(idx) end
    ClearCursor()
    local now = Sig(idx)
    if now == cur then return false end
    d.placed[idx] = now
    return true
end

-- a copy whose keyboard action is gone. Marks of the class layout are plain spell names: those stay
local function Drop(idx)
    local mark = db().placed[idx]
    if not (mark and mark:find("^%l+:") and Mine(idx)) then return end
    PickupAction(idx)
    ClearCursor()
    db().placed[idx] = nil
end

-- classes whose forms/stances replace the RT bar: there RT is the last place for what the plan doesn't know
local FORM_CLASS = { DRUID = true, WARRIOR = true, ROGUE = true }
local function Easier(a, b) if a.cost ~= b.cost then return a.cost < b.cost end return a.order < b.order end

-- the spell a macro is about: the first one it casts, trinket slots (/use 13) and items before it don't count.
-- Its text decides, not the spell it shows right now.
local function MacroSpell(body)
    local used
    for line in (body or ""):gmatch("[^\r\n]+") do
        local cast = line:match("^%s*/cast%s+(.+)") or line:match("^%s*/use%s+(.+)") or line:match("^%s*/castsequence%s+(.+)")
        if cast then
            cast = cast:gsub("%[.-%]", ""):gsub("reset=%S+", ""):match("^%s*!?([^;,]*)")
            cast = cast:gsub("%(.-%)", ""):gsub("%s+$", "")
            if not cast:find("^[%d%s]*$") then
                if not line:find("^%s*/use") then return cast end
                used = used or cast
            end
        end
    end
    return used
end

-- one keyboard button as a plan entry; nil = empty
local function Entry(slot, cmd, order)
    if not HasAction(slot) then return nil end
    local kind, id = GetActionInfo(slot)
    local k1, k2 = GetBindingKey(cmd)
    local e = { slot = slot, cmd = cmd, key = k1, order = order, sig = Sig(slot),
        cost = math.min(gp.KeyCost(k1), gp.KeyCost(k2)) }
    if k2 and gp.KeyCost(k2) < gp.KeyCost(k1) then e.key = k2 end
    if kind == "spell" then e.spell = C_Spell.GetSpellName(id)
    elseif kind == "macro" then
        local index, _, body = MacroExact(slot)
        if index then e.spell = MacroSpell(body) else e.why = "several different macros have this name" end
        e.tricky = body and (body:find("[", 1, true) or body:find("/castsequence", 1, true)) and true
    end
    if not PICKUP[kind or ""] then e.why = "the pad can't take this kind" end
    return e
end

-- every keyboard button with an action, easiest key first
function gp.KeyboardSlots()
    local list = {}
    for b, bar in ipairs(BARS) do
        for i = 1, 12 do list[#list + 1] = Entry(bar[2] + i, bar[1] .. i, b * 100 + i) end
    end
    table.sort(list, Easier)
    return list
end

-- the form bars seen so far: { offset of the keyboard page = { first pad slot, layout key } }. The game
-- names only the active one, so each form is noted once and then kept ready outside of fights.
local function Forms()
    local d, g = db(), api()
    d.forms = d.forms or {}
    local first, key = ActiveStance()
    local offset = (C_ActionBar and C_ActionBar.GetBonusBarOffset or _G.GetBonusBarOffset or function() return 0 end)()
    local start = g.GetFirstGamepadActionStorageSlotIndex()
    if first and offset and offset > 0 then d.forms[offset] = { first - start, key } end
    local out = {}
    for o, v in pairs(d.forms) do out[o] = { start + v[1], v[2] } end
    return out
end

-- puts entries on pad slots. slotOf(key) -> storage index; wants = layout key -> spell ids;
-- orderFor(entry) -> layout keys / storage indexes to try. at = result { storage index = entry }
local function Assign(list, wants, keys, slotOf, orderFor, at, keep)
    local open, bySpell, held = {}, {}, {}
    local function Free(idx) return idx and not at[idx] and (not HasAction(idx) or Mine(idx)) end
    local function Put(e, idx, why) at[idx], e.idx, e.why = e, idx, why end
    for _, k in ipairs(keys) do
        local idx = slotOf(k)
        if idx and HasAction(idx) and not Mine(idx) then held[Sig(idx) or ""] = idx end
    end
    for _, e in ipairs(list) do
        if e.why then -- can't go
        elseif held[e.sig] then e.idx, e.why, e.yours = held[e.sig], "you put it there", true
        else
            open[#open + 1] = e
            if e.spell and not bySpell[e.spell] then bySpell[e.spell] = e end
        end
    end
    for _, k in ipairs(keys) do
        local idx = slotOf(k)
        if Free(idx) then
            for _, id in ipairs(type(k) == "string" and wants[k] or {}) do
                local e = bySpell[C_Spell.GetSpellName(id) or ""]
                if e and not e.idx then Put(e, idx, RoleOf(k)); break end
            end
        end
    end
    if keep then -- a new spell must not move the others
        for _, e in ipairs(open) do
            for _, k in ipairs(e.idx and {} or keys) do
                local idx = slotOf(k)
                if Free(idx) and Sig(idx) == e.sig then Put(e, idx, "stays where it was"); break end
            end
        end
    end
    for _, e in ipairs(open) do
        for _, k in ipairs(e.idx and {} or orderFor(e)) do
            local idx = slotOf(k)
            if Free(idx) then Put(e, idx, e.key and "by its key" or "free place"); break end
        end
        if not e.idx then e.why = "no room" end
    end
end

-- the same action twice on the keyboard: once on the pad (its easiest key)
local function Doubles(list)
    local seen = {}
    for _, e in ipairs(list) do
        if not e.why and seen[e.sig] then e.why = "twice on your keyboard bars" end
        seen[e.sig or ""] = true
    end
    return list
end

local NONE = {}
local function Append(to, keys, page)
    for _, k in ipairs(keys) do to[#to + 1] = page and gp.StorageIndex(page, SLOT[k]) or k end
end

-- the whole pad on paper, nothing is written: { storage index = entry }, all entries, indexes in use, open forms
function gp.Plan()
    local list = Doubles(gp.KeyboardSlots())
    local _, class = UnitClass("player")
    local slots, base = gp.Layout(class, SpellBook())
    slots, base = slots or NONE, base or NONE
    local extra = {}
    for _, id in ipairs(base.extra or NONE) do extra[C_Spell.GetSpellName(id) or ""] = true end
    local near, far, pages, keys = {}, {}, {}, {}
    for page = 2, PAGES do
        for _, part in ipairs({ gp.RT_ORDER, FACES, FAR }) do Append(pages, part, page) end
    end
    -- an easy key: the good buttons. No or a far key: both triggers, d-pad, then the other pages. Buffs: page 2
    local forms = FORM_CLASS[class]
    if not forms then Append(near, gp.RT_ORDER) end
    Append(near, FACES); Append(near, FAR)
    Append(far, FAR)
    for _, idx in ipairs(pages) do near[#near + 1] = idx; far[#far + 1] = idx end
    if forms then Append(near, gp.RT_ORDER) end
    Append(far, FACES); Append(far, gp.RT_ORDER)
    local late = {}
    for _, idx in ipairs(pages) do late[#late + 1] = idx end
    Append(late, FAR); Append(late, FACES); Append(late, gp.RT_ORDER)
    for _, part in ipairs({ gp.RT_ORDER, { "LT_X", "LT_Y", "LT_B", "LT_A" }, FAR }) do Append(keys, part) end
    for _, idx in ipairs(pages) do keys[#keys + 1] = idx end
    local at, d = {}, db()
    local function SlotOf(k) return type(k) == "number" and k or gp.StorageIndex(1, SLOT[k]) end
    Assign(list, slots, keys, SlotOf, function(e)
        if e.spell and extra[e.spell] then return late end
        return e.cost <= 5 and e.key and near or far
    end, at, d.planVer == 2)
    -- the forms: their keyboard page onto their pad bar (8 buttons in RT's place)
    local use, seen = StandardIndexes(), Forms()
    for offset = 1, 4 do
        local form, own = seen[offset], {}
        for i = 1, 12 do own[#own + 1] = Entry(72 + (offset - 1) * 12 + i, "ACTIONBUTTON" .. i, offset * 1000 + i) end
        table.sort(own, Easier)
        Doubles(own)
        local wants = {}
        local layout = form and base.stances and base.stances[form[2] or ""]
        if type(layout) == "table" and db().fight == "GROUP" and AREA_FORM[form[2]] then
            layout = setmetatable({ X = layout.D, D = layout.X }, { __index = layout })
        end
        for k in pairs(STANCE) do wants["RT_" .. k] = type(layout) == "table" and layout[k] or layout ~= false and slots["RT_" .. k] or nil end
        if form then
            for i = 0, 7 do use[#use + 1] = form[1] + i end
            Assign(own, wants, gp.RT_ORDER, function(k) return form[1] + STANCE[k:sub(4)] - 1 end,
                function() return gp.RT_ORDER end, at, d.planVer == 2)
        end
        for _, e in ipairs(own) do
            e.form = form and form[2] or "form " .. offset
            if not form then e.why = e.why or "go into this form once, out of combat" end
            if form or forms then list[#list + 1] = e end
        end
    end
    if #list == 0 then return nil end
    return at, list, use
end

-- the plan onto the pad: only what differs is written. Returns the count, or nil when the keyboard bars are empty
function gp.Mirror()
    local at, _, use = gp.Plan()
    if not at then return nil end
    local n = 0
    for _, idx in ipairs(use) do
        if at[idx] then n = n + (Copy(at[idx].slot, idx) and 1 or 0) else Drop(idx) end
    end
    db().planVer = 2
    return n
end

-- your click: the plan from scratch, without "stays where it was". Your own slots stay
function gp.Respread()
    db().planVer = nil
    return gp.Fill(true)
end

-- most important first: a spell listed twice lands in the better slot
local ORDER = { "RT_A", "RT_X", "RT_B", "RT_Y", "RT_D", "RT_L", "RT_R", "RT_U",
    "LT_X", "LT_Y", "LT_B", "LT_A", "LT_U", "LT_D", "LT_L", "LT_R",
    "LR_A", "LR_X", "LR_B", "LR_Y", "LR_L", "LR_U", "LR_R", "LR_D", "T_L", "T_U", "T_R", "T_D" }
local STANCE_ORDER = { "A", "X", "B", "Y", "D", "L", "R", "U" }

-- the game's Gamepad interface is on: only then something happens by itself
function gp.PadOn()
    local style, types = C_InputInterfaceStyle, Enum.InputDeviceInterfaceType
    return style ~= nil and types ~= nil and style.GetCurrentStyle() == types.Gamepad
end

-- forms get their own bar only if it replaces a bar; RT is where the layout expects it
local function StanceBarOnRT()
    local d = db()
    if d.stanceCVarSaved then return end
    local cur = GetCVar("GamepadStanceBarOverride")
    if cur == nil then return end
    d.stanceCVarSaved = cur
    if cur == "1" then SetCVar("GamepadStanceBarOverride", "3") end -- 1 = none, 3 = page 1 RT bar
end

-- is there anything to put on the pad? Only then something may be taken off it
local function Useful()
    local _, list = gp.Plan()
    for _, e in ipairs(list or {}) do
        if e.idx or e.why == "no room" then return true end
    end
    if list or not db().classLayout then return false end
    local _, class = UnitClass("player")
    local book = SpellBook()
    local slots, base = gp.Layout(class, book)
    if not slots then return false, "class" end
    for _, ids in pairs(slots) do if AnyKnown(book, ids) then return true end end
    return AnyKnown(book, base.extra)
end

-- one pass: returns the number of spells placed, or nil + reason
-- clear: your click on Clear and fill, the pad's old actions go into the backup first. Only right away, never later by itself.
-- force: a button; after Restore nothing runs by itself until then. Clicked in a fight, it counts afterwards.
local forced
function gp.Fill(force, clear)
    if clear and (InCombatLockdown() or GetCursorInfo()) then return nil, "notnow" end
    if InCombatLockdown() then
        forced = forced or force
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        return nil, "combat"
    end
    force, forced = force or forced, nil
    f:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local g = api()
    if not g then return nil, "nogamepad" end
    local d = db()
    if d.restored and not force then return nil, "restored" end
    if not force and not gp.PadOn() then return nil, "nopad" end
    if GetCursorInfo() then forced = force; gp.Soon(); return nil, "cursor" end -- you are dragging something: later
    -- empty keyboard bars (new character, still loading): nothing is taken off the pad for them
    if not d.classLayout and not gp.Plan() then return nil, "empty" end
    local useful, why = Useful()
    if not useful then return nil, why or "nothing" end
    d.restored = nil
    StanceBarOnRT()
    if clear then gp.TakeOver() end
    local mirrored = gp.Mirror()
    if clear and mirrored == 0 then gp.RestoreBackup(); return nil, "failed" end -- the game took none of it: the old pad again
    if mirrored then return mirrored end
    -- no keyboard bars and you chose it: the class layout from the spell book
    local _, class = UnitClass("player")
    local book = SpellBook()
    local slots, base = gp.Layout(class, book)
    if not slots then return nil, "class" end
    local std = StandardIndexes()
    local have = Present(std)
    local now = {}
    local placed = 0
    for _, key in ipairs(ORDER) do
        local idx = gp.StorageIndex(1, SLOT[key])
        if slots[key] and idx and g.IsValidGamepadActionStorageSlotIndex(idx) and not HasAction(idx) then
            local name = Pick(book, slots[key], have, now)
            if name and Place(idx, book, name) then now[name] = true; placed = placed + 1 end
        end
    end
    for name in pairs(now) do have[name] = true end
    -- page 2: buffs and everything else, in the game's own fill order
    local free = 1
    for _, id in ipairs(base.extra or {}) do
        local name = Known(book, id)
        if name and not have[name] then
            while PUSH_ORDER[free] do
                local idx = gp.StorageIndex(2, PUSH_ORDER[free])
                free = free + 1
                if idx and g.IsValidGamepadActionStorageSlotIndex(idx) and not HasAction(idx) then
                    if Place(idx, book, name) then have[name] = true; placed = placed + 1 end
                    break
                end
            end
        end
    end
    -- the bar of the form/stance you are in (it takes RT's place)
    local first, form = ActiveStance()
    local layout = first and (form and base.stances and base.stances[form])
    if first and layout ~= false then
        if layout == nil or layout == "base" then
            layout = {}
            for k in pairs(STANCE) do layout[k] = slots["RT_" .. k] end
        end
        -- the form bar hides only RT: what LT, LT+RT, the d-pad or page 2 hold is not repeated
        local check = {}
        for i = 0, 7 do check[#check + 1] = first + i end
        for _, idx in ipairs(std) do
            local rt = gp.StorageIndex(1, SLOT.RT_L)
            if not (idx >= rt and idx < rt + 8) then check[#check + 1] = idx end
        end
        local seen, mine = Present(check), {}
        for _, k in ipairs(STANCE_ORDER) do
            local idx = first + STANCE[k] - 1
            if layout[k] and not HasAction(idx) then
                local name = Pick(book, layout[k], seen, mine)
                if name and Place(idx, book, name) then mine[name] = true; placed = placed + 1 end
            end
        end
    end
    return placed
end

-- every gamepad storage index: 3 pages and the 5 form/stance bars behind them
local STANCE_BARS = 5
local function AllIndexes()
    local list = StandardIndexes()
    local g = api()
    local start = g.GetFirstGamepadActionStorageSlotIndex() + PAGES * PER_PAGE
    for i = 0, STANCE_BARS * 8 - 1 do list[#list + 1] = start + i end
    return list
end

-- on your click only: what is on the pad makes room for the layout. Kept in db().backup (kind, id) for gp.RestoreBackup.
function gp.TakeOver()
    if InCombatLockdown() then return nil, "combat" end
    if not api() then return nil, "nogamepad" end
    local d = db()
    local n = 0
    for _, idx in ipairs(AllIndexes()) do
        if HasAction(idx) then
            local kind, id = GetActionInfo(idx)
            local name, body
            if kind == "macro" then id, name, body = MacroExact(idx) end
            local mine = Mine(idx)
            -- only what RestoreBackup can put back is taken off; anything else keeps its slot,
            -- also one with an older backup still waiting
            if mine or (PICKUP[kind] and id and d.backup[idx] == nil) then
                if not mine then d.backup[idx] = { kind, id, name, body } end
                ClearCursor()
                PickupAction(idx)
                ClearCursor()
                n = n + 1
            end
        end
    end
    d.placed = {}
    d.takenOver = true
    return n
end

-- the pad as it was before the takeover. An action you put on a slot yourself stays. A backup entry
-- goes only once its action really sits on the slot. Returns how many are back, how many are not.
function gp.RestoreBackup()
    if InCombatLockdown() or GetCursorInfo() then return nil end
    if not api() then return 0 end
    local d = db()
    local n, open, left, placed = 0, 0, {}, {}
    for idx, b in pairs(d.backup) do
        local pick, before, want = PICKUP[b[1]], Sig(idx), b[2]
        if b[1] == "macro" then -- by name and text: its number changes when you add or delete macros
            want = nil
            for _, m in ipairs(b[3] and Macros(b[3]) or {}) do
                if m[3] == b[4] then want = m[1]; break end
            end
        end
        ClearCursor()
        if pick and want and (not HasAction(idx) or Mine(idx)) then pick(want) end
        if GetCursorInfo() then PlaceAction(idx) end
        ClearCursor()
        local kind, id = GetActionInfo(idx)
        local back = want and kind == b[1] and (id == want or (kind == "spell" and Sig(idx) ~= before)) -- spell: an override has another id
        if kind == "macro" and want then
            local _, name, body = MacroExact(idx)
            back = name == b[3] and body == b[4]
        end
        if back then
            n = n + 1
        else
            left[idx], placed[idx], open = b, d.placed[idx], open + 1
        end
    end
    d.backup, d.placed, d.takenOver, d.restored = left, placed, false, true
    -- the form bar's place too, if it is still the one set here
    if d.stanceCVarSaved == "1" and GetCVar("GamepadStanceBarOverride") == "3" then SetCVar("GamepadStanceBarOverride", "1") end
    d.stanceCVarSaved = nil
    return n, open
end

local function ButtonLabel(key)
    local label = key:gsub("^LR_", "LT+RT "):gsub("^LT_", "LT "):gsub("^RT_", "RT "):gsub("^T_", "d-pad ")
    return (label:gsub(" L$", " left"):gsub(" U$", " up"):gsub(" R$", " right"):gsub(" D$", " down"))
end

local function ActionName(slot)
    local kind, id = (Sig(slot) or ""):match("^(%a+):(.+)$")
    return kind == "spell" and C_Spell.GetSpellName(tonumber(id)) or kind == "item" and C_Item.GetItemNameByID(tonumber(id)) or id
end

-- which button a storage index is, with its page or form
local function Where(e)
    if e.form then
        for k, v in pairs(STANCE) do
            local f1 = Forms()
            for _, form in pairs(f1) do
                if form[1] + v - 1 == e.idx then return e.form .. ", " .. ButtonLabel("RT_" .. k) end
            end
        end
    end
    for page = 1, PAGES do
        for k, v in pairs(SLOT) do
            if gp.StorageIndex(page, v) == e.idx then return (page > 1 and "page " .. page .. ", " or "") .. ButtonLabel(k) end
        end
    end
    return "?"
end

-- where on the keyboard an entry sits
local function Source(e)
    local bar, button = math.floor(e.order / 100), e.order % 100
    if e.form then bar, button = "form bar", e.order % 1000 else bar = "bar " .. bar end
    return (e.key or "no key") .. ", " .. bar .. " button " .. button
end

-- spells of the class layout you know but have on no keyboard bar: { "Kick (interrupt)" }
local function Missing(list)
    local _, class = UnitClass("player")
    local book, out, have = SpellBook(), {}, {}
    for _, e in ipairs(list) do if e.spell then have[e.spell] = true end end
    local slots = gp.Layout(class, book) or NONE
    for _, key in ipairs(ORDER) do
        local first, there
        for _, id in ipairs(ROLE[key] and slots[key] or NONE) do
            local name = Known(book, id)
            first, there = first or name, there or name and have[name]
        end
        if first and not there then
            have[first] = true
            out[#out + 1] = first .. " (" .. RoleOf(key) .. ")"
        end
    end
    return out
end

-- the plan as text, nothing is written: button, action, key and bar, why. What can't go comes last.
function gp.Describe()
    local out, open = {}, {}
    local at, list = nil, nil
    if api() then at, list = gp.Plan() end
    if at then
        local rank = {}
        for i, k in ipairs(ORDER) do rank[gp.StorageIndex(1, SLOT[k])] = i end
        table.sort(list, function(a, b)
            local x, y = rank[a.idx or 0] or a.idx or 1e6, rank[b.idx or 0] or b.idx or 1e6
            if x ~= y then return x < y end
            return a.order < b.order
        end)
        for _, e in ipairs(list) do
            local what = (ActionName(e.slot) or "?") .. " (" .. Source(e) .. ")"
            if e.tricky then what = what .. " [macro with conditions]" end
            if e.idx then
                local state = e.yours and "yours" or Sig(e.idx) == e.sig and "on the pad" or "planned"
                out[#out + 1] = Where(e) .. ": " .. what .. " - " .. e.why .. ", " .. state
            else
                open[#open + 1] = "Not on the pad: " .. (e.form and e.form .. ", " or "") .. what .. " - " .. e.why
            end
        end
        for _, l in ipairs(open) do out[#out + 1] = l end
        for _, l in ipairs(Missing(list)) do out[#out + 1] = "Not on your keyboard bars: " .. l end
        return out
    end
    if not db().classLayout then return {} end
    local _, class = UnitClass("player")
    local book = SpellBook()
    local slots = gp.Layout(class, book)
    if not slots then return {} end
    local now = {}
    for _, key in ipairs(ORDER) do
        local name = Pick(book, slots[key], {}, now)
        if name then
            now[name] = true
            out[#out + 1] = ButtonLabel(key) .. ": " .. name
        end
    end
    return out
end

function gp.Get(key) return db()[key] end
function gp.Set(key, value)
    db()[key] = value
    gp.Soon()
end

-- takes back only what this module placed and is still unchanged there
function gp.RemoveMine()
    if InCombatLockdown() or GetCursorInfo() then return nil end
    local g = api()
    if not g then return 0 end
    local n = 0
    for idx in pairs(db().placed) do
        if Mine(idx) and idx >= g.GetFirstGamepadActionStorageSlotIndex() then
            PickupAction(idx)
            ClearCursor()
            n = n + 1
        end
        db().placed[idx] = nil
    end
    return n
end

local pending
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(2, function() pending = false; gp.Fill() end)
end
gp.Soon = Soon

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, arg)
    if event == "PLAYER_LOGIN" then
        if root.Off("Gamepad", self) then return end
        if not api() then return end
        pcall(self.RegisterEvent, self, "INPUT_DEVICE_INTERFACE_TRANSITION") -- Gamepad interface on or off
        self:RegisterEvent("UPDATE_BINDINGS")
        self:RegisterEvent("UPDATE_MACROS")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
        self:RegisterEvent("ACTIONBAR_SLOT_CHANGED") -- you changed a keyboard bar: the pad follows
        C_Timer.After(5, Soon)
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        -- only keyboard slots: our own placing on the pad must not start another pass
        local g = api()
        if type(arg) == "number" and g and arg < g.GetFirstGamepadActionStorageSlotIndex() then Soon() end
    else
        Soon() -- in a fight Fill waits for its end
    end
end)
