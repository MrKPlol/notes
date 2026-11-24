-- Angler glue: the bar's book button opens the Angler page in /mu
local _, root = ...
local ns = root.Angler
function ns.ToggleFishWindow()
    if root.OpenHub then root.OpenHub("angler") end
end
function ns.RefreshFishWindow() end
