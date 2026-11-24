-- AH bridge: one scan with Auctionator feeds Naowh too. Naowh's own settings
-- "Auctionator Prices" (tooltips, The Market, Professions read Auctionator) and
-- "Capture Other Addons' Scans" (Auctionator's full scan lands in Naowh's
-- history) are turned on in the active Naowh profile, at login and logout.
-- Mastercraft already reads Auctionator by itself (Prices from: newest).
local _, root = ...
local ab = {}
root.AHBridge = ab

local function Profile()
    local db = _G.NaowhForeverDB
    if type(db) ~= "table" or type(db.profiles) ~= "table" then return end
    local key = (UnitName("player") or "") .. "-" .. (GetRealmName() or "")
    local name = type(db.charActive) == "table" and db.charActive[key] or db.defaultProfile or "Default"
    local p = db.profiles[name]
    if type(p) ~= "table" then return end
    p.qol = p.qol or {}
    return p.qol
end

function ab.Apply()
    if not C_AddOns.IsAddOnLoaded("Auctionator") then return end
    local q = Profile()
    if not q then return end
    q.ahAuctionator = true
    q.ahCapture = true
    ab.applied = true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(self)
    if root.Off("AHBridge", self) then return end
    ab.Apply()
end)
