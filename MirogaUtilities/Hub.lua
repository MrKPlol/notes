-- Hub.lua: the one window for every module (/mu). Flat dark surfaces,
-- white-alpha lines and one accent, in the style of EllesmereUI and Naowh
-- Forever. Fonts come from those addons when installed, else the game font.
local _, root = ...
local ACCENT, ACCENT_HEX, Say = root.ACCENT, root.ACCENT_HEX, root.Say

local UI = root.UI
local T, WHITE, FONT, MONO = UI.T, UI.WHITE, UI.FONT, UI.MONO
local Text, Fill, FlatButton, CloseX, Skin = UI.Text, UI.Fill, UI.FlatButton, UI.CloseX, UI.Skin
local PAD = 28            -- page side padding
local WINDOW_W, WINDOW_H, SIDEBAR_W = 1080, 920, 230
local TOP_H = 56          -- bar over the whole width: brand, breadcrumb, reload, close
local CONTENT_W = WINDOW_W - SIDEBAR_W - 2
local ROW_W = CONTENT_W - 2 * PAD
local CONTROL_ROOM = 264  -- right part of a row kept for its control (slider + value is the widest)



local function Toggle(parent, get, set)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(40, 20)
    local track = Fill(t, T.track, "ARTWORK")
    track:SetAllPoints()
    local knob = t:CreateTexture(nil, "OVERLAY")
    knob:SetColorTexture(1, 1, 1, 1)
    knob:SetSize(14, 14)
    local function paint()
        local on = get() and true or false
        knob:ClearAllPoints()
        if on then
            track:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
            knob:SetPoint("RIGHT", -3, 0)
            knob:SetVertexColor(1, 1, 1, 1)
        else
            track:SetColorTexture(T.track[1], T.track[2], T.track[3], 0.65)
            knob:SetPoint("LEFT", 3, 0)
            knob:SetVertexColor(1, 1, 1, 0.5)
        end
    end
    t:SetScript("OnClick", function()
        set(not get())
        paint()
    end)
    t.Refresh = paint
    return t
end

-- flat slider: white-alpha track, accent fill up to a white thumb
local function FlatSlider(parent, width, min, max, step, get, set, format)
    local s = CreateFrame("Slider", nil, parent)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(width, 16)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:EnableMouseWheel(true)
    local track = Fill(s, { 1, 1, 1, 0.16 }, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    s:SetThumbTexture(WHITE)
    local thumb = s:GetThumbTexture()
    thumb:SetSize(8, 16)
    thumb:SetVertexColor(1, 1, 1, 1)
    local fill = Fill(s, { ACCENT[1], ACCENT[2], ACCENT[3], 0.75 }, "ARTWORK")
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetPoint("RIGHT", thumb, "CENTER")
    fill:SetHeight(4)
    local value = Text(parent, 12, ACCENT)
    value:SetPoint("LEFT", s, "RIGHT", 10, 0)
    value:SetWidth(56)
    local refreshing = false
    local function show(v) value:SetText(format and format(v) or tostring(v)) end
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v / step + 0.5) * step
        show(v)
        if not refreshing then set(v) end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.max(min, math.min(max, self:GetValue() + delta * step)))
    end)
    s.Refresh = function()
        refreshing = true
        s:SetValue(get())
        show(get())
        refreshing = false
    end
    return s
end

-- button that shows the current choice and opens a menu of all choices
local function MenuButton(parent, width, choices, get, set)
    local b = FlatButton(parent, "", width)
    b.label:SetJustifyH("LEFT")
    local arrow = Text(b, 10, T.muted)
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("v")
    local function list() return type(choices) == "function" and choices() or choices end
    local function refresh()
        for _, c in ipairs(list()) do
            if c.value == get() then b:SetLabel(c.text); return end
        end
        b:SetLabel(tostring(get() or "-"))
    end
    b:SetScript("OnClick", function(self)
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, menu)
                menu:SetScrollMode(320)
                for _, c in ipairs(list()) do
                    menu:CreateRadio(c.text, function() return get() == c.value end, function()
                        set(c.value)
                        refresh()
                    end)
                end
            end)
        else
            local items, nextValue = list(), nil
            for i, c in ipairs(items) do
                if c.value == get() then nextValue = items[i % #items + 1].value end
            end
            set(nextValue == nil and items[1].value or nextValue)
            refresh()
        end
    end)
    b.Refresh = refresh
    return b
end

local function Swatch(parent, get, set)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(22, 22)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(b) end
    b:SetBackdropBorderColor(1, 1, 1, 0.3)
    local function refresh()
        local r, g, bl = get()
        b:SetBackdropColor(r, g, bl, 1)
    end
    b:SetScript("OnClick", function()
        local r, g, bl = get()
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = bl,
            swatchFunc = function() set(ColorPickerFrame:GetColorRGB()); refresh() end,
            cancelFunc = function(prev) set(prev.r, prev.g, prev.b); refresh() end,
        })
    end)
    b.Refresh = refresh
    return b
end

local function Input(parent, width, placeholder, onEnter, onChange)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(width, 26)
    e:SetAutoFocus(false)
    e:SetFont(FONT, 13, "")
    e:SetTextColor(T.fg[1], T.fg[2], T.fg[3])
    e:SetTextInsets(8, 8, 0, 0)
    e:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(e) end
    e:SetBackdropColor(0.03, 0.023, 0.018, 0.5)
    e:SetBackdropBorderColor(1, 1, 1, 0.15)
    local hint = Text(e, 12, { 1, 1, 1, 0.3 })
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText(placeholder)
    e:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        if onChange then onChange(self:GetText()) end
    end)
    e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.7) end)
    e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(1, 1, 1, 0.15) end)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", function(self) if onEnter then onEnter(self:GetText()) end end)
    return e
end

-- ---------------------------------------------------------------------------
-- page: fixed title block, scrolling body with a cursor for rows

-- every settings row, for the sidebar search: { label, desc, page, y, section, row }
local SEARCH = {}

-- module switches changed this session (header switches and Home): a reload starts them
local pending, startState = {}, {}
local function SetModulePending(key, on)
    if startState[key] == nil then startState[key] = not root.IsOff(key) end
    root.SetModule(key, on)
    pending[key] = (on ~= startState[key]) or nil
    if root.UpdateReloadBar then root.UpdateReloadBar() end
    if root.RefreshSideStates then root.RefreshSideStates() end
end

-- header: title with the module switch on the right, a subtitle that wraps,
-- and for entries with sub pages a tab row of its own under it
local HEAD_H, TABS_H = 96, 34
local function NewPage(parent, title, subtitle, hasTabs)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    page:Hide()
    page.refreshers = {}
    page.rows = 0
    local head = Text(page, 22)
    head:SetPoint("TOPLEFT", PAD, -20)
    head:SetPoint("RIGHT", page, "RIGHT", -PAD - 190, 0)
    head:SetWordWrap(false)
    head:SetText(title)
    page.head = head
    local sub = Text(page, 12, T.muted)
    sub:SetPoint("TOPLEFT", PAD, -52)
    sub:SetWidth(ROW_W)
    sub:SetWordWrap(true)
    if sub.SetMaxLines then sub:SetMaxLines(2) end
    sub:SetText(subtitle or "")
    local top = HEAD_H + (hasTabs and TABS_H or 0)
    page.tabsY = -(HEAD_H - 4)
    local div = Fill(page, T.line, "ARTWORK")
    div:SetPoint("TOPLEFT", PAD, -top)
    div:SetPoint("TOPRIGHT", -PAD, -top)
    div:SetHeight(1)
    page.div = div

    local scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetPoint("TOPLEFT", 0, -top - 1)
    scroll:SetPoint("BOTTOMRIGHT", 0, 6)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(CONTENT_W, 10)
    scroll:SetScrollChild(body)
    page.body, page.scroll = body, scroll
    page.y = -14

    local bar = Fill(page, { 1, 1, 1, 0.18 }, "ARTWORK")
    bar:SetWidth(3)
    bar:Hide()
    local function updateBar()
        local view, full = scroll:GetHeight(), body:GetHeight()
        if full <= view + 1 then bar:Hide(); return end
        local h = math.max(24, view * view / full)
        local offset = scroll:GetVerticalScroll() / (full - view) * (view - h)
        bar:SetHeight(h)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -10, -offset)
        bar:Show()
    end
    page.UpdateBar = updateBar
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, body:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 60)))
        updateBar()
    end)
    function page:Finish()
        body:SetHeight(-self.y + 24)
        updateBar()
    end
    page:SetScript("OnShow", function(self)
        for _, refresh in ipairs(self.refreshers) do refresh() end
        updateBar()
    end)
    function page:Refresh()
        for _, refresh in ipairs(self.refreshers) do refresh() end
    end
    return page
end

local function Section(page, text)
    if page.y < -14 then page.y = page.y - 20 end
    local fs = Text(page.body, 11, { ACCENT[1], ACCENT[2], ACCENT[3], 0.9 })
    fs:SetPoint("TOPLEFT", PAD + 2, page.y)
    fs:SetText(text:upper())
    local rule = Fill(page.body, T.line, "ARTWORK")
    rule:SetPoint("LEFT", fs, "RIGHT", 10, 0)
    rule:SetPoint("RIGHT", page.body, "RIGHT", -PAD, 0)
    rule:SetHeight(1)
    page.section = text
    page.y = page.y - 24
    page.rows = 0
    return fs
end

local function Row(page, label, desc, height)
    local row = CreateFrame("Frame", nil, page.body)
    row:SetPoint("TOPLEFT", PAD, page.y)
    row:SetPoint("TOPRIGHT", -PAD, page.y)
    page.rows = page.rows + 1
    Fill(row, { 0, 0, 0, page.rows % 2 == 1 and 0.12 or 0.22 }):SetAllPoints()
    local edge = Fill(row, { 1, 1, 1, 0.045 }, "BORDER")
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("TOPRIGHT")
    edge:SetHeight(1)
    local name = Text(row, 14)
    name:SetWordWrap(false)
    local auto = 38
    if desc then
        name:SetPoint("TOPLEFT", 14, -10)
        name:SetPoint("RIGHT", row, "RIGHT", -CONTROL_ROOM, 0)
        local d = Text(row, 12, T.muted)
        d:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
        -- one line in the room left of the control; a longer text ends in "...", whole on hover
        d:SetWidth(ROW_W - 14 - CONTROL_ROOM)
        d:SetWordWrap(false)
        d:SetText(desc)
        auto = 48
        row.desc = d
        -- the whole text on hover when it does not fit
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            if not (d.IsTruncated and d:IsTruncated()) then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:AddLine(label or "", 1, 1, 1)
            GameTooltip:AddLine(desc, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    else
        name:SetPoint("LEFT", 14, 0)
        name:SetPoint("RIGHT", row, "RIGHT", -CONTROL_ROOM, 0)
    end
    row:SetHeight(height or auto)
    name:SetText(label or "")
    row.name = name
    if label and label ~= "" and page.key then
        SEARCH[#SEARCH + 1] = { label = label, desc = desc, page = page, y = page.y, section = page.section, row = row }
    end
    page.y = page.y - (height or auto) - 2
    return row
end

-- a row with a live value on the right (the page's Refresh updates it)
local function StatusRow(page, label, desc, get)
    local row = Row(page, label, desc)
    local t = Text(row, 12, ACCENT, MONO ~= nil)
    t:SetPoint("RIGHT", -14, 0)
    t:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function() t:SetText(get()) end
end

local function Control(page, row, widget, x)
    widget:SetPoint("RIGHT", row, "RIGHT", x or -12, 0)
    if row.desc and not row.descFitted then
        row.descFitted = true
        row.desc:SetPoint("RIGHT", widget, "LEFT", -12, 0)
    end
    if not row.nameFitted then
        row.nameFitted = true
        row.name:SetPoint("RIGHT", widget, "LEFT", -12, 0)
    end
    if widget.Refresh then page.refreshers[#page.refreshers + 1] = widget.Refresh end
    return widget
end

local function ToggleRow(page, label, desc, get, set)
    local row = Row(page, label, desc)
    Control(page, row, Toggle(row, get, set))
    return row
end

local function ButtonRow(page, label, desc, text, onClick, primary)
    local row = Row(page, label, desc)
    row.button = Control(page, row, FlatButton(row, text, 130, onClick, primary))
    return row
end

local function SliderRow(page, label, desc, min, max, step, get, set, format)
    local row = Row(page, label, desc)
    Control(page, row, FlatSlider(row, 170, min, max, step, get, set, format), -78)
    return row
end

local function MenuRow(page, label, desc, choices, get, set)
    local row = Row(page, label, desc)
    Control(page, row, MenuButton(row, 220, choices, get, set))
    return row
end

-- two-column grid of small cells (toggles, swatches)
local function Grid(page, count, build)
    local half = math.ceil(count / 2)
    local width = (ROW_W - 4) / 2
    for i = 1, count do
        local column = i <= half and 0 or 1
        local line = column == 0 and i or i - half
        local cell = CreateFrame("Frame", nil, page.body)
        cell:SetSize(width, 36)
        cell:SetPoint("TOPLEFT", PAD + column * (width + 4), page.y - (line - 1) * 38)
        Fill(cell, { 0, 0, 0, line % 2 == 1 and 0.12 or 0.22 }):SetAllPoints()
        build(cell, i)
    end
    page.y = page.y - half * 38
end

local function Note(page, text)
    local fs = Text(page.body, 12, T.muted)
    fs:SetPoint("TOPLEFT", PAD + 2, page.y - 10)
    fs:SetWidth(ROW_W - 4)
    fs:SetWordWrap(true)
    fs:SetSpacing(2)
    fs:SetText(text)
    -- as tall as its text: long notes no longer run into the next row
    local h = tonumber(fs:GetStringHeight()) or 0
    page.y = page.y - math.max(44, h + 24)
    return fs
end

local function ButtonBar(page, buttons)
    page.y = page.y - 12
    local last
    for _, spec in ipairs(buttons) do
        local b = FlatButton(page.body, spec[1], spec[2], spec[3], spec[4])
        if last then b:SetPoint("LEFT", last, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", PAD, page.y) end
        last = b
        spec.button = b
    end
    page.y = page.y - 34
end

-- ---------------------------------------------------------------------------
-- combat text: general

local BUILTIN_FONTS = {
    { value = false, text = "Addon default" },
    { value = "Interface\\AddOns\\NaowhUI_Media\\Shared\\Fonts\\GothamNarrowUltra.ttf", text = "Gotham Narrow Ultra" },
    { value = "Fonts\\FRIZQT__.TTF", text = "Friz Quadrata" },
    { value = "Fonts\\ARIALN.TTF", text = "Arial Narrow" },
    { value = "Fonts\\skurri.ttf", text = "Skurri" },
    { value = "Fonts\\MORPHEUS.ttf", text = "Morpheus" },
}

local function FontChoices()
    local list, seen = {}, {}
    for _, f in ipairs(BUILTIN_FONTS) do
        list[#list + 1] = f
        if f.value then seen[f.value:lower()] = true end
    end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local names = LSM:List("font")
        for _, name in ipairs(names) do
            local path = LSM:Fetch("font", name, true)
            if type(path) == "string" and not seen[path:lower()] then
                list[#list + 1] = { value = path, text = name }
                seen[path:lower()] = true
            end
        end
    end
    return list
end

local OUTLINES = {
    { value = "default", text = "Game default" },
    { value = "NONE", text = "None" },
    { value = "OUTLINE", text = "Outline" },
    { value = "THICKOUTLINE", text = "Thick outline" },
}

local DIRS = { "up", "down", "left", "right" }
local DIR_TEXT = { up = "Up", down = "Down", left = "Left", right = "Right" }

local function PositionRow(page, ct, name, label)
    local row = Row(page, label, "Steps of 10 px, Shift: 1 px.")
    local function step(dx, dy)
        local n = IsShiftKeyDown() and 1 or 10
        ct.MoveStream(name, dx * n, dy * n)
        ct.Sample(name)
        page:Refresh()
    end
    local yPlus = FlatButton(row, "+", 24, function() step(0, 1) end)
    yPlus:SetPoint("RIGHT", -12, 0)
    local yVal = Text(row, 12, ACCENT)
    yVal:SetWidth(44)
    yVal:SetJustifyH("CENTER")
    yVal:SetPoint("RIGHT", yPlus, "LEFT", -2, 0)
    local yMinus = FlatButton(row, "-", 24, function() step(0, -1) end)
    yMinus:SetPoint("RIGHT", yVal, "LEFT", -2, 0)
    local yLabel = Text(row, 11, T.muted)
    yLabel:SetPoint("RIGHT", yMinus, "LEFT", -4, 0)
    yLabel:SetText("Y")
    local xPlus = FlatButton(row, "+", 24, function() step(1, 0) end)
    xPlus:SetPoint("RIGHT", yLabel, "LEFT", -10, 0)
    local xVal = Text(row, 12, ACCENT)
    xVal:SetWidth(44)
    xVal:SetJustifyH("CENTER")
    xVal:SetPoint("RIGHT", xPlus, "LEFT", -2, 0)
    local xMinus = FlatButton(row, "-", 24, function() step(-1, 0) end)
    xMinus:SetPoint("RIGHT", xVal, "LEFT", -2, 0)
    local xLabel = Text(row, 11, T.muted)
    xLabel:SetPoint("RIGHT", xMinus, "LEFT", -4, 0)
    xLabel:SetText("X")
    local dir
    dir = FlatButton(row, "", 62, function()
        local current, nextDir = ct.streams[name].direction, DIRS[1]
        for i, d in ipairs(DIRS) do
            if d == current then nextDir = DIRS[i % #DIRS + 1] end
        end
        ct.SetDirection(name, nextDir)
        ct.Sample(name)
        dir:SetLabel(DIR_TEXT[nextDir])
    end)
    dir:SetPoint("RIGHT", xLabel, "LEFT", -10, 0)
    row.desc:SetPoint("RIGHT", dir, "LEFT", -8, 0)
    row.name:SetPoint("RIGHT", dir, "LEFT", -8, 0)
    page.refreshers[#page.refreshers + 1] = function()
        local x, y = ct.StreamPosition(name)
        xVal:SetText(x)
        yVal:SetText(y)
        dir:SetLabel(DIR_TEXT[ct.streams[name].direction] or "Up")
    end
end

local function BuildTextPage(page)
    local ct = root.CombatText
    local function o() return ct.Options() end
    local function apply() ct.ApplySettings() end
    local L = ct.LIMITS

    Section(page, "Scroll areas")
    ToggleRow(page, "Damage taken & debuffs", "Left box.",
        function() return not o().streamOff.incoming end,
        function(v) o().streamOff.incoming = not v or nil end)
    ToggleRow(page, "Heals, buffs & gains", "Right box.",
        function() return not o().streamOff.gains end,
        function(v) o().streamOff.gains = not v or nil end)
    ToggleRow(page, "Warnings", "Box above the character, warnings only (with sound).",
        function() return not o().streamOff.alerts end,
        function(v) o().streamOff.alerts = not v or nil end)
    PositionRow(page, ct, "incoming", "Damage taken box")
    PositionRow(page, ct, "gains", "Heals & buffs box")
    PositionRow(page, ct, "alerts", "Warnings box")

    Section(page, "Text")
    MenuRow(page, "Font", nil, FontChoices,
        function() return o().font end, function(v) o().font = v; apply(); ct.Sample("incoming") end)
    MenuRow(page, "Outline", nil, OUTLINES,
        function() return o().outline end, function(v) o().outline = v; apply(); ct.Sample("incoming") end)
    SliderRow(page, "Text size", nil, L.scale[1], L.scale[2], 0.05,
        function() return o().scale end, function(v) o().scale = v; apply() end,
        function(v) return string.format("%d%%", v * 100 + 0.5) end)
    SliderRow(page, "Display time", nil, L.lifetime[1], L.lifetime[2], 0.1,
        function() return o().lifetime end, function(v) o().lifetime = v; apply() end,
        function(v) return string.format("%.1f s", v) end)
    SliderRow(page, "Scroll distance", nil, L.distance[1], L.distance[2], 10,
        function() return o().distance end, function(v) o().distance = v; apply() end,
        function(v) return string.format("%d px", v) end)
    SliderRow(page, "Merge repeats within", "Same hit twice in this window: one line, x2.", L.window[1], L.window[2], 0.05,
        function() return o().window end, function(v) o().window = v; apply() end,
        function(v) return v < 0.01 and "off" or string.format("%.2f s", v) end)

    Section(page, "Extras")
    ToggleRow(page, "Spell school colors", "Fire orange, frost blue, ... (colors on the Events page).",
        function() return o().schoolColors end, function(v) o().schoolColors = v; apply() end)
    ToggleRow(page, "Icons", "School icon on damage and heals, aura icon on buffs and debuffs.",
        function() return o().schoolIcons end, function(v) o().schoolIcons = v; apply() end)
    ToggleRow(page, "Crits pop larger", nil,
        function() return o().critPop end, function(v) o().critPop = v; apply() end)
    ToggleRow(page, "Same font for your damage", "Blizzard's numbers over enemies. Takes effect after a logout.",
        function() return o().worldFont end, function(v) o().worldFont = v end)
    ToggleRow(page, "Blizzard's own text too", "Shows Blizzard's incoming numbers as well (doubles them).",
        function() return o().blizzSelf end,
        function(v) if v ~= o().blizzSelf then ct.ToggleBlizzard() end end)

    local bar = {
        { "Move boxes", 120, nil, true },
        { "Preview", 90, function() ct.Preview() end },
        { "Reset positions", 120, function() ct.ResetPositions(); page:Refresh() end },
        { "Reset settings", 120, function()
            KPCombatTextDB.options = nil
            apply()
            page:Refresh()
        end },
    }
    bar[1][3] = function() bar[1].button:SetLabel(ct.SetAnchorsShown(nil) and "Lock boxes" or "Move boxes") end
    ButtonBar(page, bar)
    page:HookScript("OnHide", function()
        ct.SetAnchorsShown(nil, false)
        bar[1].button:SetLabel("Move boxes")
    end)
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- combat text: events & colors

local function BuildEventsPage(page)
    local ct = root.CombatText
    local function o() return ct.Options() end

    Section(page, "Show")
    local items = {}
    for _, c in ipairs(ct.CATEGORIES) do items[#items + 1] = c end
    items[#items + 1] = { key = "__fades", label = "Buff / debuff fades" }
    Grid(page, #items, function(cell, i)
        local item = items[i]
        local label = Text(cell, 12)
        label:SetPoint("LEFT", 10, 0)
        label:SetPoint("RIGHT", -56, 0)
        label:SetWordWrap(false)
        label:SetText(item.label)
        local get, set
        if item.key == "__fades" then
            get = function() return o().fades end
            set = function(v) o().fades = v end
        else
            get = function() return ct.CategoryShown(item.key) end
            set = function(v) ct.SetCategoryShown(item.key, v) end
        end
        local t = Toggle(cell, get, set)
        t:SetPoint("RIGHT", -8, 0)
        page.refreshers[#page.refreshers + 1] = t.Refresh
    end)

    Section(page, "Event warnings")
    ToggleRow(page, "Feign Death resisted", "Hunters: a mob kept you on its threat list after Feign Death.",
        function() return o().fdAlert ~= false end,
        function(v) o().fdAlert = v and true or false end)
    MenuRow(page, "Feign Death sound", "Shown in the warnings box (Text page).", ct.ALERT_SOUNDS,
        function() return ct.AlertSound("fd") end,
        function(v) ct.SetAlertSound("fd", v); ct.PlayAlertSound(v) end)
    ToggleRow(page, "Feign Death worked", "Hunters: green note once every mob dropped you after Feign Death.",
        function() return o().fdOk ~= false end,
        function(v) o().fdOk = v and true or false end)
    MenuRow(page, "Feign Death OK sound", "Shown in the warnings box (Text page).", ct.ALERT_SOUNDS,
        function() return ct.AlertSound("fdok") end,
        function(v) ct.SetAlertSound("fdok", v); ct.PlayAlertSound(v) end)

    Section(page, "Colors")
    local slots = ct.COLOR_SLOTS
    Grid(page, #slots, function(cell, i)
        local slot = slots[i]
        local label = Text(cell, 12)
        label:SetPoint("LEFT", 10, 0)
        label:SetText(slot.label)
        local function get()
            local c = ct.Color(o(), slot.key)
            return c[1], c[2], c[3]
        end
        local sw = Swatch(cell, get, function(r, g, b)
            o().colors[slot.key] = { r, g, b }
            ct.ApplySettings()
            local c = ct.Color(o(), slot.key)
            label:SetTextColor(c[1], c[2], c[3])
        end)
        sw:SetPoint("RIGHT", -10, 0)
        page.refreshers[#page.refreshers + 1] = function()
            sw.Refresh()
            local r, g, b = get()
            label:SetTextColor(r, g, b)
        end
    end)
    ButtonBar(page, {
        { "Reset colors", 120, function()
            o().colors = {}
            ct.ApplySettings()
            page:Refresh()
        end },
        { "Show all events", 130, function()
            o().show, o().fades = {}, true
            page:Refresh()
        end },
    })
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- flagged players: the list

StaticPopupDialogs["MIROGA_FINISH_UPDATE"] = {
    text = "Finish the NaowhUI %s update?%s",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, fn) fn() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["MIROGA_CLEAR_FLAGS"] = {
    text = "Remove ALL flagged players from the list?",
    button1 = YES,
    button2 = NO,
    OnAccept = function() root.FlagPlates.ClearAll() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function BuildPlayersPage(page)
    local fp = root.FlagPlates
    local filter = ""

    Section(page, "Add a player")
    local addRow = Row(page, "", nil, 40)
    local input
    local function add(text)
        local first, last = fp.ParseName(text)
        if not first then return end
        if fp.Add(first, last) then
            input:SetText("")
        else
            fp.Print("Already on the list.")
        end
        input:ClearFocus()
    end
    input = Input(addRow, 220, "Name or Name Surname", add)
    input:SetPoint("LEFT", 8, 0)
    local addButton = FlatButton(addRow, "Add", 70, function() add(input:GetText()) end, true)
    addButton:SetPoint("LEFT", input, "RIGHT", 6, 0)
    local targetButton = FlatButton(addRow, "Flag / unflag target", 150, function() fp.ToggleTarget() end)
    targetButton:SetPoint("RIGHT", -8, 0)
    Note(page, "A first name alone matches every surname. Right-click any player for |cff" .. ACCENT_HEX .. "Flag player|r.")
    page.y = page.y + 12

    local header = Section(page, "On your list")
    local searchRow = Row(page, "", nil, 40)
    local search = Input(searchRow, 220, "Search", nil, function(text)
        filter = text
        if page.RefreshList then page.RefreshList() end
    end)
    search:SetPoint("LEFT", 8, 0)
    local clear = FlatButton(searchRow, "Remove all", 110, function() StaticPopup_Show("MIROGA_CLEAR_FLAGS") end)
    clear:SetPoint("RIGHT", -8, 0)

    local listTop = page.y
    local rows = {}
    local empty = Text(page.body, 12, T.muted)
    empty:SetPoint("TOPLEFT", PAD + 12, listTop - 10)
    empty:SetText("Nobody yet.")

    local function GetRow(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Frame", nil, page.body)
        row:SetHeight(30)
        Fill(row, { 0, 0, 0, i % 2 == 1 and 0.12 or 0.22 }):SetAllPoints()
        row.name = Text(row, 13)
        row.name:SetPoint("LEFT", 12, 0)
        row.del = FlatButton(row, "X", 26, function()
            if row.key then fp.Remove(row.key) end
        end)
        row.del:SetHeight(22)
        row.del:SetPoint("RIGHT", -8, 0)
        row.stats = Text(row, 11, T.muted)
        row.stats:SetPoint("RIGHT", row.del, "LEFT", -10, 0)
        row.stats:SetJustifyH("RIGHT")
        row.name:SetPoint("RIGHT", row.stats, "LEFT", -10, 0)
        row.name:SetWordWrap(false)
        rows[i] = row
        return row
    end

    function page.RefreshList()
        if not fp.db then return end
        local keys = fp.SortedKeys(filter)
        header:SetText(string.format("ON YOUR LIST  |cff%s%d|r", ACCENT_HEX, fp.Count()))
        for i, k in ipairs(keys) do
            local e = fp.db.entries[k]
            local row = GetRow(i)
            row.key = k
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", PAD, listTop - (i - 1) * 32)
            row:SetPoint("TOPRIGHT", -PAD, listTop - (i - 1) * 32)
            if e.last then
                row.name:SetText(e.first .. " |cffaaaaaa" .. e.last .. "|r")
            else
                row.name:SetText(e.first .. " |cff777777(any surname)|r")
            end
            row.stats:SetText(fp.StatsText and fp.StatsText(e) or "")
            row:Show()
        end
        for i = #keys + 1, #rows do
            rows[i].key = nil
            rows[i]:Hide()
        end
        empty:SetShown(#keys == 0)
        page.y = listTop - math.max(1, #keys) * 32
        page:Finish()
    end
    page.refreshers[#page.refreshers + 1] = page.RefreshList
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- flagged players: plates, alerts, statistics

local function BuildAlertsPage(page)
    local fp = root.FlagPlates
    local function db() return fp.db or {} end
    local function repaint() if fp.RepaintAll then fp.RepaintAll() end end

    Section(page, "Nameplates")
    local colorRow = Row(page, "Flag color")
    local swatch = Swatch(colorRow, function()
        local c = db().color or fp.DEFAULTS.color
        return c.r, c.g, c.b
    end, function(r, g, b)
        local c = db().color
        c.r, c.g, c.b = r, g, b
        repaint()
    end)
    Control(page, colorRow, swatch, -100)
    Control(page, colorRow, FlatButton(colorRow, "Default", 76, function()
        local c, d = db().color, fp.DEFAULTS.color
        c.r, c.g, c.b = d.r, d.g, d.b
        repaint()
        swatch.Refresh()
    end))
    ToggleRow(page, "Color the health bar", nil,
        function() return db().colorBar end, function(v) db().colorBar = v; repaint() end)
    ToggleRow(page, "Color the name", nil,
        function() return db().colorName end, function(v) db().colorName = v; repaint() end)

    Section(page, "When one shows up")
    ToggleRow(page, "Chat message", "Name plus how often you met, killed and were killed by them.",
        function() return db().alert end, function(v) db().alert = v end)
    local soundChoices = {}
    for _, s in ipairs(fp.SOUNDS or {}) do soundChoices[#soundChoices + 1] = { value = s.key, text = s.label } end
    MenuRow(page, "Sound", "Plays when a flagged player shows up. Several at once give one sound.", soundChoices,
        function() return db().sound end,
        function(v) db().sound = v; fp.PlayAlertSound(v) end)
    MenuRow(page, "Alert again", "When the same player comes back into view after 30 s out of sight.", {
        { value = 0, text = "Never (once per encounter)" },
        { value = 60, text = "After 1 min" },
        { value = 120, text = "After 2 min" },
        { value = 300, text = "After 5 min" },
    }, function() return db().repeatGap end, function(v) db().repeatGap = v end)

    Section(page, "Statistics")
    ToggleRow(page, "Show in tooltip", "Flagged + met / killed / deaths under the player's name.",
        function() return db().tooltip end, function(v) db().tooltip = v end)
    ButtonRow(page, "Clear statistics", "Resets the counters of every player. The list stays.", "Clear",
        function() fp.ConfirmPurgeStats() end)
    Note(page, "Kills count from honor kill messages and from your flagged target dying while you fight. Deaths come from the death recap or a flagged player who had you targeted.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- powershift

local SHIFT_KEYS = {
    { "Cat Form", "CLICK MirogaShiftCat:LeftButton" },
    { "Bear Form", "CLICK MirogaShiftBear:LeftButton" },
    { "Travel / Aquatic Form", "CLICK MirogaShiftTravel:LeftButton", "Detects: Aquatic in water, Travel outdoors. Again = cancel." },
}

local function BuildShiftPage(page)
    local _, class = UnitClass("player")
    if class ~= "DRUID" then
        Note(page, "Powershift is for druids only.")
        page:Finish()
        return
    end
    Section(page, "Keys")
    for _, key in ipairs(SHIFT_KEYS) do
        local row = Row(page, key[1], key[3])
        local bound = Text(row, 13, ACCENT, MONO ~= nil)
        bound:SetPoint("RIGHT", -14, 0)
        bound:SetJustifyH("RIGHT")
        page.refreshers[#page.refreshers + 1] = function()
            local k1, k2 = GetBindingKey(key[2])
            if k1 then
                bound:SetText(GetBindingText(k1) .. (k2 and ("|cff888888 / |r" .. GetBindingText(k2)) or ""))
            else
                bound:SetText("|cff888888not bound|r")
            end
        end
    end
    ButtonBar(page, { { "Set keys", 120, function()
        local ok = Settings and Settings.KEYBINDINGS_CATEGORY_ID
            and pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID)
        if not ok then Say("Game Menu > Options > Keybindings > AddOns.") end
    end, true } })
    Section(page, "Behaviour")
    local ps = root.Powershift
    ToggleRow(page, "Cancel form first", "On: no action bar bug. Off: a press while stunned or feared keeps your form, the bar can stick on page 1. Changes apply after combat.",
        function() return ps.CancelOn and ps.CancelOn() end,
        function(v) if ps.SetCancel then ps.SetCancel(v) end end)
    Note(page, "Key down cancels your form, key up casts the new one, so the main bar never sticks on page 1. Works in combat. Keybindings > AddOns.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- weapon swap

local function BuildWeaponSwapPage(page)
    local ws = root.WeaponSwap
    if not ws.paladin then
        Note(page, "Weapon swap is for paladins only.")
        page:Finish()
        return
    end
    Section(page, "Button")
    SliderRow(page, "Size", "Changes apply after combat.", 24, 80, 2,
        function() return ws.db().size end, function(v) ws.SetSize(v) end)
    ButtonBar(page, { { "Reset position", 130, function() ws.ResetPosition() end } })
    Note(page, "The button shows what a click puts on: 2H, or 1H with shield. Wear each weapon and the shield once and it knows them. It sits on your player frame; move it in the game's Edit Mode.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- layer swap

local function BuildLayerRetryPage(page)
    local lr = root.LayerRetry
    Section(page, "Button")
    SliderRow(page, "Size", nil, 24, 80, 2, function() return lr.db().size end, function(v) lr.SetSize(v) end)
    ButtonBar(page, { { "Reset position", 130, function() lr.ResetPosition() end } })
    Note(page, "Needs the addon Layer Anarchy. Click once: it asks for a swap again and again until the game has moved you, for up to 10 minutes. Click again to stop. A search started here takes the host's invite by itself. The number under the button: swaps used in this zone, 10 an hour.")
    Note(page, "Green: ready. Yellow: in combat or shortly after PvP; it works, but may take several hosts. Red: an instance, a group or 10 swaps used in the zone. The time after PvP is an estimate that learns from your swaps. Move the button in the game's Edit Mode.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- seal alert

local function BuildSealPage(page)
    local sa = root.SealAlert
    if not (sa and sa.paladin) then
        Note(page, "Seal alert is for paladins only.")
        page:Finish()
        return
    end
    Section(page, "Text")
    SliderRow(page, "Size", "Changes apply after combat.", 14, 60, 2,
        function() return sa.db().size end, function(v) sa.Set("size", v) end)
    SliderRow(page, "Height", "0 = middle of the screen, lower = further down.", -400, 100, 10,
        function() return sa.db().y end, function(v) sa.Set("y", v) end)
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- auto mark

local function BuildMarksPage(page)
    local am = root.AutoMark
    local function db() return am.db or {} end

    Section(page, "Auto Mark")
    ToggleRow(page, "On", "When a new player joins and only your listed players are in the party.",
        function() return db().enabled end, function(v) am.SetEnabled(v) end)

    Section(page, "Players and marks")
    for i = 1, am.SLOTS do
        local row = Row(page, "Player " .. i, nil, 40)
        local input = Input(row, 230, "Name or Name Surname", function(text)
            db().slots[i].name = strtrim(text)
        end, function(text)
            if db().slots then db().slots[i].name = strtrim(text) end
        end)
        input:SetPoint("LEFT", 90, 0)
        input:SetScript("OnEditFocusLost", function(self)
            self:SetBackdropBorderColor(1, 1, 1, 0.15)
            db().slots[i].name = strtrim(self:GetText())
        end)
        page.refreshers[#page.refreshers + 1] = function()
            if db().slots and not input:HasFocus() then input:SetText(db().slots[i].name or "") end
        end
        Control(page, row, MenuButton(row, 170, am.MarkChoices,
            function() return db().slots and db().slots[i].mark or 0 end,
            function(v) db().slots[i].mark = v end))
    end
    MenuRow(page, "Your own mark", "Goes on you too when the group is all yours.", am.MarkChoices(),
        function() return db().self end, function(v) db().self = v end)

    ButtonBar(page, {
        { "Check now", 110, function() am.Apply(true) end, true },
        { "Set key", 100, function()
            local ok = Settings and Settings.KEYBINDINGS_CATEGORY_ID
                and pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID)
            if not ok then Say("Game Menu > Options > Keybindings > AddOns.") end
        end },
        { "Reset button position", 170, function() am.ResetPosition() end },
    })
    Note(page, "Forever lets addons set marks only on a click or key press, so a |cff" .. ACCENT_HEX .. "Mark group|r button pops up: one click marks everyone (or bind a key). Right-drag moves it.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- weather

local function BuildWeatherPage(page)
    local wx = root.Weather
    local function db() return wx.db or wx.DEFAULTS end

    Section(page, "Weather")
    ToggleRow(page, "Low weather", "On: rain, snow and sandstorms drop to the level below. Off: your old values come back.",
        function() return wx.IsLow() end, function(v) wx.SetLow(v) end)
    SliderRow(page, "Low level", "0 = no weather, 3 = full storm. Changes apply at once while low is on.",
        0, 3, 1, function() return db().level end, function(v) wx.SetLevel(v) end,
        function(v) return tostring(v) end)
    ToggleRow(page, "Clear view", "Also off while low: Forever's storm particles and screen veil, and the volumetric fog. " ..
        "Low level 0 + Clear view = no weather at all.",
        function() return db().clearView ~= false end, function(v) wx.SetClearView(v) end)

    Section(page, "Automatic")
    ToggleRow(page, "In heavy weather", "Low while the weather is at least as strong as set below, anywhere; back after 5 calm minutes.",
        function() return db().autoWeather ~= false end, function(v) wx.SetAuto("autoWeather", v) end)
    for _, t in ipairs({ 1, 2, 3, 4 }) do
        SliderRow(page, wx.TYPES[t] .. " from", "0.05 = every " .. strlower(wx.TYPES[t]) .. ", 1 = only the strongest.",
            0.05, 1, 0.05, function() return (db().thresholds or wx.DEFAULTS.thresholds)[t] end,
            function(v) wx.SetThreshold(t, v) end, function(v) return ("%.2f"):format(v) end)
    end
    ToggleRow(page, "In storm zones", "Low while you are in a zone on the list, back 5 minutes after you leave.",
        function() return db().autoZones end, function(v) wx.SetAuto("autoZones", v) end)
    ToggleRow(page, "In battlegrounds", "Low inside every battleground, back 5 minutes after you leave.",
        function() return db().autoBG end, function(v) wx.SetAuto("autoBG", v) end)
    local zoneRow = Row(page, "Zones", nil, 40)
    local zones = Input(zoneRow, 430, "Zone, Zone, ...", function(text)
        wx.SetZones(strtrim(text))
    end)
    zones:SetPoint("LEFT", 70, 0)
    zones:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(1, 1, 1, 0.15)
        wx.SetZones(strtrim(self:GetText()))
    end)
    page.refreshers[#page.refreshers + 1] = function()
        if not zones:HasFocus() then zones:SetText(db().zones or "") end
    end
    ButtonBar(page, { { "Add current zone", 150, function() wx.AddCurrentZone() end } })
    Note(page, "Zone names as the game shows them, split by commas. Switch it off by hand inside a zone and it stays off until you leave.")

    Section(page, "Storms seen")
    local logRow = Row(page, "Strongest weather per zone", nil, 120)
    local logText = Text(logRow, 12)
    logText:SetPoint("TOPLEFT", 14, -30)
    logText:SetPoint("RIGHT", -14, 0)
    logText:SetJustifyH("LEFT")
    logText:SetJustifyV("TOP")
    page.refreshers[#page.refreshers + 1] = function()
        local lines = {}
        for zone, types in pairs(db().log or {}) do
            local best, bt = 0, nil
            for t, i in pairs(types) do if i > best then best, bt = i, t end end
            if bt then lines[#lines + 1] = { zone = zone, t = bt, i = best } end
        end
        table.sort(lines, function(a, b) return a.i > b.i end)
        local out = {}
        for n = 1, math.min(#lines, 8) do
            local l = lines[n]
            out[#out + 1] = ("%s  |cff888888%s %.2f|r"):format(l.zone, wx.TYPES[l.t] or "?", l.i)
        end
        logText:SetText(#out > 0 and table.concat(out, "\n") or "|cff888888Nothing yet: the log fills as you travel.|r")
    end
    ButtonBar(page, {
        { "Add heavy zones", 150, function()
            if wx.AddHeavyZones() == 0 then Say("No new zone above the thresholds.") end
            page:Refresh()
        end },
        { "Clear log", 100, function() wx.db.log = {}; page:Refresh() end },
    })

    Section(page, "Status")
    local row = Row(page, "Now in the game", "Weather here, weatherDensity, and the value \"off\" brings back.")
    local status = Text(row, 13, ACCENT, MONO ~= nil)
    status:SetPoint("RIGHT", -14, 0)
    status:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        local now = wx.Current()
        local back = db().saved and db().saved.weatherDensity
        local t, i = wx.CurrentWeather()
        local here = wx.TYPES[t] and ("%s %.2f  ·  "):format(wx.TYPES[t], i) or "Clear  ·  "
        status:SetText(here .. (now and tostring(now) or "?") .. (wx.IsLow() and back and ("|cff888888  (back: " .. back .. ")|r") or ""))
    end

    ButtonBar(page, {
        { "Toggle now", 110, function() wx.Toggle() end, true },
        { "Set key", 100, function()
            local ok = Settings and Settings.KEYBINDINGS_CATEGORY_ID
                and pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID)
            if not ok then Say("Game Menu > Options > Keybindings > AddOns.") end
        end },
    })
    Note(page, "Key: Keybindings > AddOns > |cff" .. ACCENT_HEX .. "Weather: low / back|r. Clear view takes particles, veil and volumetric fog; plain distance fog from the zone's lighting stays.")
    page:Finish()
end

local function BuildGraphicsPage(page)
    local gx = root.Graphics
    local function db() return gx.db or gx.DEFAULTS end

    Section(page, "Graphics")
    ToggleRow(page, "Write after login", "On: the values below are written 4 s after every login. Off: your values from before come back.",
        function() return db().on end, function(v) gx.SetOn(v) end)
    local function rows(picture)
        for _, s in ipairs(gx.SETTINGS) do
            if (s.picture or false) == picture and gx.Exists(s) then
                local function get() return tonumber(gx.Wanted(s)) or gx.Current(s) or s.min or 0 end
                if s.bool then
                    ToggleRow(page, s.label, s.desc, function() return get() == 1 end,
                        function(v) gx.SetValue(s, v and 1 or 0) end)
                else
                    local fmt = s.step < 1 and function(v) return ("%.2f"):format(v) end or nil
                    SliderRow(page, s.label, s.desc, s.min, s.max, s.step, get, function(v) gx.SetValue(s, v) end, fmt)
                end
            end
        end
    end
    rows(false)
    Section(page, "Picture")
    rows(true)
    Section(page, "City mode")
    ToggleRow(page, "Lower in capitals", "In a capital the values below go down (never above your own); outside, yours come back. Switches 3 s after you arrive, never in combat, no reload.",
        function() return db().city.on end, function(v) db().city.on = v; if v then gx.CityCheck(true) else gx.CityOff() end end)
    StatusRow(page, "Now", "Whether the town values are in right now.", function()
        return gx.CityActive() and (gx.InRaid() and "Raid values in" or "Town values in") or (gx.InCity() and "In a capital" or "Your own values")
    end)
    for _, c in ipairs(gx.CITY) do
        SliderRow(page, c.label, c.desc, c.min, c.max, 1, function() return tonumber(gx.CityWanted(c)) end, function(v) gx.SetCityValue(c, v) end)
    end
    ToggleRow(page, "Lower in raids", "In raids and battlegrounds view distance and environment detail go to 6; shadows and spell effects stay. Does nothing while the game's own raid graphics settings are on.",
        function() return db().raid end, function(v) db().raid = v; gx.CityCheck(true) end)
    Section(page, "Measure")
    ButtonRow(page, "FPS and addons", "10 s: average FPS, how much of each frame the addons take, and the 5 costliest addons (the game's AddOn profiler). Result in the chat.", "Measure", function()
        root.Say("Measuring 10 s - stay where you are.")
        gx.Measure(10, function(r)
            root.Say(("FPS %.0f"):format(r.fps))
            if r.frameMs and r.frameMs > 0 then
                root.Say(("Addons: %.1f ms of %.1f ms per frame (%.0f %%)"):format(r.addonMs, r.frameMs, r.addonMs / r.frameMs * 100))
                for i, e in ipairs(r.top) do root.Say(("%d. %s %.2f ms"):format(i, e.name, e.ms)) end
            end
        end)
    end, true)
    ButtonBar(page, {
        { "Apply now", 110, function() gx.ApplyAll() end, true },
        { "Restore", 100, function() gx.Restore() end },
    })
    Note(page, "A preset or slider change in Options > Graphics can overwrite these values; they come back at the next login. Ideas from Panorama (GPL-3.0).")
    page:Finish()
end

local function BuildSparklePage(page)
    local sp = root.Sparkle
    local function db() return sp.db or sp.DEFAULTS end
    local function Set(key, v) db()[key] = v; sp.Refresh() end
    local function S(key, label, desc, min, max, step)
        SliderRow(page, label, desc, min, max, step, function() return db()[key] end, function(v) Set(key, v) end)
    end

    Section(page, "What glows")
    for _, kind in ipairs(sp.KINDS) do
        local row = Row(page, sp.KIND_NAME[kind])
        Control(page, row, Toggle(row, function() return db().on[kind] end, function(v) db().on[kind] = v; sp.Update() end))
        Control(page, row, Swatch(row, function()
            local c = db().colors[kind]
            return c.r, c.g, c.b
        end, function(r, g, b)
            local c = db().colors[kind]
            c.r, c.g, c.b = r, g, b
        end), -64)
        Control(page, row, FlatButton(row, "Test", 60, function() sp.Preview(kind) end), -98)
    end
    Section(page, "Look")
    S("size", "Size %", "100 = Lueur-sized, 250 = huge.", 50, 250, 10)
    S("bright", "Brightness %", "How strong the glow shines.", 20, 100, 5)
    S("speed", "Speed %", "Spin, pulse and twinkle speed.", 50, 200, 10)
    S("twinkles", "Twinkles", "Small stars circling the object.", 0, sp.MAX_TWINKLES, 1)
    S("height", "Height", "Up or down from the object's nameplate.", -100, 60, 5)
    Section(page, "When")
    SliderRow(page, "Range (yd)", "15 is the game's limit.", 5, 15, 1,
        function() return db().range end, function(v) db().range = v; sp.ApplyCVars() end)
    ToggleRow(page, "In combat", "Off: no glow while you fight.", function() return db().combat end, function(v) Set("combat", v); sp.Update() end)
    ToggleRow(page, "In dungeons and raids", "Off: no glow inside instances.", function() return db().instances end, function(v) Set("instances", v); sp.Update() end)
    Note(page, "One object at a time: the one your Interact key would use (soft targeting). Mailboxes, vendors and flight masters never glow. Naowh Glimmer is turned off while Sparkle runs.")
    page:Finish()
end

local function BuildBGQuietPage(page)
    local bq = root.BGQuiet
    local function db() return bq.db or bq.DEFAULTS end
    local function T(key, label, desc)
        ToggleRow(page, label, desc, function() return db()[key] end, function(v) bq.Set(key, v) end)
    end
    Section(page, "Errors")
    T("mute", "Mute BugSack inside", "No error sound in battlegrounds. BugSack still records every error (/bugsack).")
    Section(page, "Chat, only inside")
    T("crafts", "Hide others' crafting", "\"X creates: Conjured Water\" lines from other players.")
    T("notices", "Hide channel notices", "\"Changed Channel\" and \"Left Channel\" lines.")
    T("joins", "Hide join / leave lines", "\"11 players have joined the battle.\" and \"X has left the battle.\"")
    T("short", "Hide \"+\" spam", "Messages of one or two characters in instance, raid and party chat.")
    T("arena", "Also in arenas", "Everything above in arenas too.")
    Section(page, "BigWigs")
    T("pause", "Pause error addons", "ProcDoc, Attune and EasyMarks throw thousands of locked-table errors in battlegrounds. Paused while inside: their code does not run, no errors, no CPU. Back when you leave.")
    T("bigwigs", "No \"install Capping\" popup", "Turns off BigWigs' \"Show zone messages\" (it nags for Capping in every battleground). Off here: BigWigs' own setting is left alone.")
    Section(page, "Status")
    local row = Row(page, "This match", "Lines hidden since you entered.")
    local count = Text(row, 13, ACCENT, MONO ~= nil)
    count:SetPoint("RIGHT", -14, 0)
    count:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        count:SetText((bq.IsInside() and "inside  " or "outside  ") .. tostring(bq.hiddenCount or 0))
    end
    Note(page, "The errors come from other addons that break on Forever's locked values. The tab Addon fixes stops most of them at the source.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- friend tooltips

local function BuildFriendTipsPage(page)
    local ft = root.FriendTips
    local function db() return ft.db or ft.DEFAULTS end
    local function T(key, label, desc)
        ToggleRow(page, label, desc, function() return db()[key] ~= false end, function(v) ft.Set(key, v) end)
    end
    Section(page, "Show")
    T("icons", "Icons", "Class, faction, zone and group icons in front of the lines.")
    T("levelColor", "Level in difficulty color", "Grey, green, yellow, orange or red, as for quests.")
    T("race", "Race", "The race next to level and class.")
    T("realm", "Realm", "Realm and ruleset after the character name.")
    T("note", "Note", "Your note on the friend.")
    T("broadcast", "Broadcast", "The friend's Battle.net broadcast.")
    Section(page, "Status")
    local row = Row(page, "EllesmereUI friends list", "Hover a friend in the friends window (O).")
    local state = Text(row, 12, ACCENT, MONO ~= nil)
    state:SetPoint("RIGHT", -14, 0)
    state:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        state:SetText(ft.hooked and ("hooked, shown " .. (ft.shown or 0) .. "x") or "|cffff5050not found|r")
    end
    Note(page, "Changes show at the next hover. Uses the game tooltip, which EllesmereUI skins like every other tooltip. Friends logged in with two characters show both.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- PvP weeklies

local function BuildPvPPage(page)
    local pv = root.PvPWeekly
    local function db() return pv.db or pv.DEFAULTS end
    local function T(key, label, desc)
        ToggleRow(page, label, desc, function() return db()[key] ~= false end, function(v) pv.Set(key, v) end)
    end
    Section(page, "Honor tab (H)")
    T("panel", "Field of Honor panel", "Next to the Honor tab: every week's quest, your Rank Points, this week's cap, the rank the open quests get you to and the rest in BG wins.")
    Section(page, "Reminders")
    T("chat", "Chat line after login", "Level 60: which weeks are still open at Wizzik Dustfizz (Gadgetzan) and the rank they reach.")
    T("pin", "Map pin on Wizzik", "When a Field of Honor quest in your log is complete, until you turn it in.")
    Note(page, "Missed weeks stay open: week 1 to this week can all be picked up. Rank Points of weeks 5 and later are not published yet; they are measured when you turn one in.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- weekly reminder

local function BuildWeeklyPage(page)
    local wg = root.WeeklyReminder
    local function db() return wg.db or wg.DEFAULTS end
    local function T(key, label, desc)
        ToggleRow(page, label, desc, function() return db()[key] ~= false end, function(v) wg.Set(key, v) end)
    end
    Section(page, "On screen")
    T("pickup", "Weekly is up", "After the weekly reset until you pick up the quest at Pix Xizzix.")
    T("turnin", "Turn it in", "When all three items are in your bags.")
    T("chat", "Chat line after login", "Weekly not done yet: what is left and how many days until the reset.")
    T("winter", "Winterspring daily", "A few seconds after login on characters that do Winterfall Intrusion, while it is open today.")
    T("loot", "Loot alert", "Blinking item icon when a boss for your weekly dies, until the item is in your bags.")
    Section(page, "Quest log")
    T("questLog", "Bosses next to the items", "Boss and dungeon after every objective of the weekly; rep quests show how often they are still needed.")
    Section(page, "Reputation")
    T("repTip", "Rep bar tooltip", "Hover the reputation bar: rep to the next standing and how many turn-ins (and items) that is. Wintersaber, Timbermaw, Argent Dawn, Cenarion Circle, Thorium Brotherhood.")
    T("autoQuest", "Accept and turn in by itself", "Only these rep quests; item turn-ins only with enough items in your bags. Hold Shift to do it by hand.")
    T("pin", "Map pin on the quest giver", "When a rep quest in your log is complete, until you turn it in.")
    Section(page, "Status")
    local row = Row(page, "This week", "Seen on any of your characters since the reset.")
    local state = Text(row, 12, ACCENT, MONO ~= nil)
    state:SetPoint("RIGHT", -14, 0)
    state:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        local q = wg.QUESTS[wg.Active() or wg.ThisWeek() or 0]
        local s = q and q.short or "not seen yet"
        if wg.db and wg.DoneThisWeek() then s = s .. "  |cff8a8f96(done here)|r" end
        state:SetText(s)
    end
    ButtonBar(page, {
        { "Preview", 90, function() wg.Preview(not wg.preview) end, true },
        { "Reset position", 130, function() wg.ResetPosition() end },
    })
    Note(page, "Click a line to hide it until the next login or /reload; it comes back while still true. Shift-drag a line to move them. Hidden in battlegrounds and arenas. Everything here only runs on level 60 characters.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- mail helper

local function BuildSniperPage(page)
    local sn = root.Sniper
    local function db() return sn.db() end
    Section(page, "Bait")
    SliderRow(page, "Bait at or under", "A price tier counts as bait at or under this share of the market value.", 10, 80, 5,
        function() return db().pct end, function(v) db().pct = v; sn.Reevaluate(); sn.BuildCandidates(sn.Refresh) end,
        function(v) return string.format("%d%%", v) end)
    SliderRow(page, "Minimum profit", "Bait whose profit after the 5% AH cut is smaller is not shown.", 0, 50, 1,
        function() return db().minProfit end, function(v) db().minProfit = v; sn.Reevaluate() end,
        function(v) return v == 0 and "any" or string.format("%d g", v) end)
    ToggleRow(page, "Sound on new bait", "A warning sound when a watched item gets a bait.",
        function() return db().sound end, function(v) db().sound = v end)
    ToggleRow(page, "Open with the auction house", "The Sniper window opens beside the AH by itself.",
        function() return db().autoOpen end, function(v) db().autoOpen = v end)
    Section(page, "Buying")
    ToggleRow(page, "Strict: every unit provably under the limit", "Off: one click buys the whole bait, never for more than its tiers cost together. On: only as many units per click as make each single unit provably cheap (more clicks).",
        function() return db().strict end, function(v) db().strict = v; sn.Reevaluate() end)
    StatusRow(page, "Buying", "Locked when the game ever took more gold than it quoted.", function()
        return db().locked and "|cffff5050locked|r" or "on"
    end)
    ButtonRow(page, "Unlock buying", "Only after checking your mail: what was bought and what it cost.", "Unlock", function()
        db().locked = false
        root.Say("Sniper: buying unlocked.")
    end)
    ButtonRow(page, "Window position", "Back beside the auction house (drag the window anywhere to move it).", "Reset", function()
        sn.ResetPosition()
    end)
    ButtonRow(page, "Bought list", "Forget the counts of the Bought list.", "Reset", function()
        db().bought = {}
        sn.Refresh()
    end)
    Note(page, "Watched items are searched in turn, about one search a second for all together. The buy uses the game's price for exactly the bait units; anything dearer is cancelled. Key binding (Keybindings > AddOns): \"Sniper: buy the best bait\" - one key press buys the watched bait with the most profit. Buying without a click or key press is not possible: the game demands one for every purchase.")
    page:Finish()
end

local function BuildShopPage(page)
    local sl = root.ShopLists
    local function db() return sl.db() end
    local function Slider(label, desc, min, max, key)
        SliderRow(page, label, desc, min, max, 1, function() return db()[key] end,
            function(v) db()[key] = v; page:Refresh() end)
    end
    Section(page, "Search in Auctionator")
    ButtonRow(page, "Consumables", "Everything below that is not in your bags yet, with the amount. The auction house must be open.", "Search", sl.SearchPotions, true)
    ButtonRow(page, "Tank gear", "Paladin: the 3 best tradeable pieces per slot for your level, by the paladin Discord's tank weights with spell power at half.", "Search", function() sl.SearchGear("tank") end)
    ButtonRow(page, "Solo gear, two-hander", "Paladin: the same for questing alone. Weapon damage first, then strength and stamina.", "Search", function() sl.SearchGear("solo") end)
    Section(page, "How many")
    Slider("Dungeon nights", "Stock up for this many evenings of about 2 hours.", 1, 10, "nights")
    Slider("Potions per night", "Healing and mana, each. A potion has 2 minutes cooldown.", 0, 20, "potions")
    Slider("Elixirs per night", "Of each kind below; they all work together. They last 1 hour.", 0, 10, "elixirs")
    Slider("Scrolls per night", "Of each kind below, and sharpening stones. They last 30 minutes.", 0, 10, "scrolls")
    Slider("Buff food and rum per night", "Each lasts 15 minutes. One food and one rum work together.", 0, 20, "food")
    Section(page, "For your level")
    local bracket = Row(page, "Your level", " ")
    local bracketText = Text(bracket, 12, ACCENT, MONO ~= nil)
    bracketText:SetPoint("RIGHT", -14, 0)
    page.refreshers[#page.refreshers + 1] = function()
        local at, labels = sl.NextLevel()
        bracketText:SetText(("%d%s"):format(UnitLevel("player"), at and "  next upgrades at " .. at or ""))
        bracket.desc:SetText(at and ("At %d: %s"):format(at, table.concat(labels, ", ")) or "You have reached the last step of everything.")
    end
    for _, kind in ipairs(sl.KINDS) do
        if sl.Mine(kind) then StatusRow(page, kind.label, nil, function()
            local name, want, have, nextAt, old = sl.Need(kind)
            if not name then return "-" end
            return ("%s  %d / %d%s%s"):format(name, have, want, old > 0 and ("  |cffff9030%d old|r"):format(old) or "",
                nextAt and (sl.Wait(nextAt) and "  |cffffd100wait for " or "  |cff9d9d9dnext at ") .. nextAt .. "|r" or "")
        end) end
    end
    Note(page, "In your bags / wanted. Old: weaker ones you still carry. Wait: something better comes with your next level, so Search leaves it out. One item per stat, so nothing overwrites another; a mage's, priest's or druid's buff can still replace a weaker scroll. Greens with random stats (\"of the ...\") are not in the gear lists: Naowh's Cheap Upgrades finds those in a scan.")
    page:Finish()
end

local function BuildMailPage(page)
    local mh = root.MailHelper
    local function db() return mh.db or mh.DEFAULTS end
    Section(page, "Recipient")
    ToggleRow(page, "Fill in the other character", "On the send tab, when the recipient is empty: one character of the pair writes to the other.",
        function() return db().recipient ~= false end, function(v) mh.Set("recipient", v) end)
    for _, key in ipairs({ "a", "b" }) do
        local row = Row(page, key == "a" and "Character 1" or "Character 2", nil, 40)
        local input = Input(row, 230, "Name Surname", function(text) mh.Set(key, text) end,
            function(text) if mh.db then mh.Set(key, text) end end)
        input:SetPoint("LEFT", 110, 0)
        page.refreshers[#page.refreshers + 1] = function()
            if not input:HasFocus() then input:SetText(db()[key] or "") end
        end
    end
    ToggleRow(page, "Character list next to the mailbox", "Your characters (same realm and faction) in class color with both professions. Click one: recipient. Fills itself: Baganator knows your characters, each login adds its professions.",
        function() return db().charList ~= false end, function(v) mh.Set("charList", v) end)
    Section(page, "Subject")
    ToggleRow(page, "Subject from the first item", "\"Item (20)\", like the game used to do. A subject you type stays.",
        function() return db().subject ~= false end, function(v) mh.Set("subject", v) end)
    ToggleRow(page, "Gold as subject", "A mail with only money gets the amount as subject, e.g. \"12g 50s\".",
        function() return db().money ~= false end, function(v) mh.Set("money", v) end)
    Section(page, "Status")
    local row = Row(page, "This character", "Who you are, and who gets your mail.")
    local state = Text(row, 12, ACCENT, MONO ~= nil)
    state:SetPoint("RIGHT", -14, 0)
    state:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        local me = mh.FullName() or "?"
        local other = mh.Partner(me, db().a, db().b)
        state:SetText(me .. "  ->  " .. (other or "|cffff5050not in the pair|r"))
    end
    Note(page, "Forever turned C.O.D. off, and with it the game's own subject: that is why mails stopped getting one.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- addon fixes

local function BuildFixesPage(page)
    local af = root.AddonFixes
    Section(page, "Fixes")
    for _, fix in ipairs(af.FIXES) do
        local key = fix.key
        local row = ToggleRow(page, fix.label, fix.desc,
            function() return (af.db or af.DEFAULTS)[key] ~= false end, function(v) af.Set(key, v) end)
        local state = Text(row, 11, T.muted, MONO ~= nil)
        state:SetPoint("RIGHT", -70, 0)
        state:SetJustifyH("RIGHT")
        row.desc:SetPoint("RIGHT", state, "LEFT", -12, 0)
        page.refreshers[#page.refreshers + 1] = function()
            if not af.installed[key] then
                state:SetText(C_AddOns.IsAddOnLoaded(fix.addon) and "|cffff5050not hooked|r" or "not loaded")
            else
                state:SetText(("|cff%s%dx|r"):format(ACCENT_HEX, af.hits[key] or 0))
            end
        end
    end
    Note(page, "The number is how often a fix stepped in this session. Nothing is hidden: the addon simply never touches the data the game locked. Switching a fix off works at once.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- login quiet

local function BuildCombatLogPage(page)
    local cl = root.CombatLog
    local function db() return cl.db or cl.DEFAULTS end
    local function T(key, label, desc)
        ToggleRow(page, label, desc, function() return db()[key] end, function(v) cl.Set(key, v) end)
    end
    Section(page, "Both tabs (My actions, What happened to me?)")
    T("timestamp", "Timestamp", "[21:14:03] in front of every line.")
    T("units", "Friend / foe names", "You and friends blue, enemies red, enemy players orange, neutral yellow.")
    T("braces", "Names in brackets", "[Name] makes the start and target easy to find.")
    T("schools", "School colors", "Spell names, numbers and (Fire), (Nature) in their school's color.")
    T("whiteSwings", "White swings white", "Plain melee hits stay white, special attacks get color.")
    T("events", "Event colors", "Misses grey, heals green, interrupts orange, dispels purple, deaths red.")
    Section(page, "What the log shows")
    T("misses", "Misses", "Dodge, parry, block, resist, miss: yours and the ones against you.")
    T("breaks", "Interrupts & dispels", "Kicks and dispels, yours and the ones on you.")
    T("crafts", "Hide others' crafting", "\"X creates ...\" lines in the Combat Log tab (cities). Yours stay. Right away.")
    T("gathers", "Hide others' gathering", "\"X performs Herb Gathering\" and opening lines. Yours stay. Right away.")
    Section(page, "Lines kept")
    SliderRow(page, "Lines", "How many lines the Combat Log tab keeps and refills. Right away.", 100, 2000, 100,
        function() return db().limit end, function(v) cl.Set("limit", v) end)
    SliderRow(page, "Keep entries", "Seconds the game keeps combat entries for refilling. Right away.", 60, 1800, 60,
        function() return db().retention end, function(v) cl.Set("retention", v) end)
    Section(page, "Status")
    local row = Row(page, "Combat log", "Changes show after the next /reload or login.")
    local state = Text(row, 13, ACCENT, MONO ~= nil)
    state:SetPoint("RIGHT", -14, 0)
    state:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        state:SetText(cl.IsCurrent() and "up to date" or "|cffffcc00after reload|r")
    end
    ButtonBar(page, {
        { "Reload now", 120, function() cl.ReloadNow() end, true },
        { "Blizzard default", 140, function() cl.Restore(); cl.ReloadNow() end },
    })
    Note(page, "Forever does not let addons change the combat log while you play. The settings are handed to Blizzard at logout or /reload and load with the combat log at the next login. The combat log's own Formatting menu is overwritten at the next logout. Blizzard default: turns this module off and reloads. Lines and hiding work right away.")
    page:Finish()
end

local function BuildQuietPage(page)
    local lq = root.LoginQuiet
    local function db() return lq.db or lq.DEFAULTS end

    Section(page, "Login quiet")
    ToggleRow(page, "On", "Hides addon messages after login and /reload. Player chat and system messages stay.",
        function() return db().enabled end, function(v) lq.SetEnabled(v) end)
    SliderRow(page, "Quiet for", "Seconds after the loading screen. Slow addons talk late.",
        3, 30, 1, function() return db().seconds end, function(v) db().seconds = v end,
        function(v) return v .. " s" end)

    Section(page, "This session")
    local row = Row(page, "Hidden lines", "Everything that was swallowed since the last login or reload.")
    local count = Text(row, 13, ACCENT, MONO ~= nil)
    count:SetPoint("RIGHT", -14, 0)
    count:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function() count:SetText(tostring(#lq.hidden)) end

    ButtonBar(page, { { "Show in chat", 130, function() lq.Show() end, true } })
    Note(page, "Takes effect from the next login or /reload.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- vendor coin

local function BuildVendorPage(page)
    local vc = root.VendorCoin
    local function db() return vc.db or vc.DEFAULTS end
    local function set(key) return function(v) vc.Set(key, v) end end

    Section(page, "Vendor coin")
    ToggleRow(page, "Red coin on bag items", "When the vendor pays more than the AH after its fees. Held items get the hourglass.",
        function() return db().enabled end, set("enabled"))
    ToggleRow(page, "Soulbound items too", "They can't go to the AH anyway, so off keeps the bags calm.",
        function() return db().bound end, set("bound"))
    ToggleRow(page, "Amber coin when the amount decides", "Vendor wins for one, AH for a full stack. The tooltip says from how many on.",
        function() return db().amber end, set("amber"))
    ToggleRow(page, "Coin details in the tooltip", "Prices per unit, the break-even amount and what you carry.",
        function() return db().tooltip end, set("tooltip"))
    local corners = {}
    for _, c in ipairs(vc.CORNERS) do corners[#corners + 1] = { value = c[1], text = c[2] } end
    MenuRow(page, "Coin corner", "Where the red coin sits on the item. Bags, Baganator and Auctionator.",
        corners, function() return db().coinCorner end, set("coinCorner"))
    MenuRow(page, "Hourglass corner", "Where the green hourglass of held items sits.",
        corners, function() return db().holdCorner end, set("holdCorner"))

    Section(page, "Auction house fees")
    SliderRow(page, "AH cut", "Taken from every sale. 5 % at the faction AH, 15 % at a neutral one.",
        0, 15, 1, function() return db().cut end, set("cut"), function(v) return v .. " %" end)
    SliderRow(page, "Your effort", "Extra on top of the cut for the work of listing and relisting.",
        0, 15, 1, function() return db().effort end, set("effort"), function(v) return v .. " %" end)
    ToggleRow(page, "Count the deposit", "On: as if one listing does not sell and the deposit is lost. Off: it sells.",
        function() return db().deposit end, set("deposit"))
    local choices = {}
    for _, d in ipairs(vc.DURATIONS) do choices[#choices + 1] = { value = d[1], text = d[2] } end
    MenuRow(page, "Listing time", "The deposit grows with the listing time.",
        choices, function() return db().duration end, set("duration"))
    MenuRow(page, "Minimum deposit", "Per auction, shared by a full stack of the item. Forever: 1 silver, 1 copper after Nov 18.",
        { { value = 100, text = "1 silver" }, { value = 1, text = "1 copper" } },
        function() return db().minDeposit end, set("minDeposit"))

    Section(page, "Status")
    local row = Row(page, "Deposit rate", "Share of the vendor price. Measured each time the AH opens.")
    local status = Text(row, 13, ACCENT, MONO ~= nil)
    status:SetPoint("RIGHT", -14, 0)
    status:SetJustifyH("RIGHT")
    local source = Row(page, "Prices from", "Auctionator's scan database. Scan at the AH to fill it.")
    local src = Text(source, 13, ACCENT, MONO ~= nil)
    src:SetPoint("RIGHT", -14, 0)
    src:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        local rate, measured = vc.Rate()
        status:SetText(("%.1f %%"):format(rate * 100) .. (measured and "" or "|cff888888  (guess, open the AH once)|r"))
        local sp = root.Stockpile
        if not vc.HasAuctionator() then
            src:SetText("|cffff5050Auctionator missing|r")
        elseif sp then
            local age = sp.ScanAge()
            local old = not age or age >= 86400
            src:SetText("Auctionator, scan " .. (old and "|cffff9933" or "") .. sp.AgeText(age) .. (old and "|r" or ""))
        else
            src:SetText("Auctionator")
        end
    end
    Note(page, "The item tooltip shows the numbers. Baganator shows them as corner widgets 'Miroga: ...' under Icons; the corner set here wins.")
    Section(page, "AH bridge")
    StatusRow(page, "Naowh reads Auctionator", "Naowh's \"Auctionator Prices\" and \"Capture Other Addons' Scans\", set at login and logout.", function()
        local ab = root.AHBridge
        if root.IsOff("AHBridge") then return "off" end
        if ab and ab.note then return "|cffff9030" .. ab.note .. "|r" end
        return ab and ab.applied and "on" or "-"
    end)
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- stockpile

local function BuildStockpilePage(page)
    local sp = root.Stockpile
    local function db() return sp.db or sp.DEFAULTS end
    local function set(key) return function(v)
        if sp.db then sp.db[key] = v end
        if root.VendorCoin then root.VendorCoin.Refresh() end
    end end

    Section(page, "Hold for later")
    ToggleRow(page, "Raid preset", "Flask herbs, top enchanting mats, rare bars and essences. Raids open Dec 9.",
        function() return db().preset end, set("preset"))
    ToggleRow(page, "Cheap hint in tooltips", "Green line when today's AH price is far under the days before.",
        function() return db().tooltip end, set("tooltip"))
    SliderRow(page, "Cheap below", "Share of the average of the last 7 days. Also the snipe price without a target.",
        30, 95, 5, function() return db().cheapPct end, set("cheapPct"), function(v) return v .. " %" end)
    ToggleRow(page, "Snipe alerts", "After each Auctionator scan: held items at or under their snipe price in chat.",
        function() return db().alerts end, set("alerts"))
    ToggleRow(page, "Old price warning", "Tooltip and AH chat say so when prices are a day old or more.",
        function() return db().stale end, set("stale"))

    Section(page, "Add an item")
    local addRow = Row(page, "", nil, 40)
    local input
    local function add(text)
        local id = sp.ItemID(strtrim(text or ""))
        if not id then
            Say("Shift-click an item into the field, or type its item ID.")
            return
        end
        if not sp.IsHeld(id) then sp.Toggle(id) end
        input:SetText("")
        input:ClearFocus()
    end
    input = Input(addRow, 300, "Shift-click an item here, or its ID", add)
    input:SetPoint("LEFT", 8, 0)
    -- shift-clicked links land in the focused edit box
    -- (Blizzard calls ChatFrameUtil.InsertLink; ChatEdit_InsertLink is only a deprecated alias)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if input:HasFocus() and link then input:SetText(link) end
    end)
    local addButton = FlatButton(addRow, "Hold", 70, function() add(input:GetText()) end, true)
    addButton:SetPoint("LEFT", input, "RIGHT", 6, 0)
    ButtonBar(page, {
        { "Send to Auctionator", 170, function() sp.SyncAuctionator() end, true },
    })
    Note(page, "Bags: point at an item and press your key (Keybindings > AddOns). Target price: type it in the list below, 12.5 = 12g 50s. Auctionator list: |cff" .. ACCENT_HEX .. sp.LIST_NAME .. "|r.")

    local header = Section(page, "Held items")
    local listTop = page.y
    local rows = {}
    local function Money(c) return c and root.Money(c) or "-" end

    local function GetRow(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Frame", nil, page.body)
        row:SetHeight(30)
        Fill(row, { 0, 0, 0, i % 2 == 1 and 0.12 or 0.22 }):SetAllPoints()
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", 8, 0)
        row.name = Text(row, 13)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetWidth(170)
        row.name:SetWordWrap(false)
        row.name:SetJustifyH("LEFT")
        row.del = FlatButton(row, "X", 26, function()
            if row.id then sp.Toggle(row.id) end
        end)
        row.del:SetHeight(22)
        row.del:SetPoint("RIGHT", -8, 0)
        row.target = Input(row, 70, "target", function(text)
            local copper = sp.ParseMoney(text)
            if row.id and not copper and strtrim(text or "") ~= "" then
                Say("Not a price: " .. text .. ". Write it like 12g50s or 12,5.")
            elseif row.id then sp.SetTarget(row.id, copper) end
            row.target:ClearFocus()
        end)
        row.target:SetHeight(22)
        row.target:SetPoint("RIGHT", row.del, "LEFT", -6, 0)
        row.prices = Text(row, 11, T.muted)
        row.prices:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
        row.prices:SetPoint("RIGHT", row.target, "LEFT", -8, 0)
        row.prices:SetJustifyH("RIGHT")
        row.prices:SetWordWrap(false)
        rows[i] = row
        return row
    end

    function page.RefreshList()
        if not sp.db then return end
        local ids = sp.HeldList()
        header:SetText(("HELD ITEMS  |cff%s%d|r"):format(ACCENT_HEX, #ids))
        for i, id in ipairs(ids) do
            local row = GetRow(i)
            row.id = id
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", PAD, listTop - (i - 1) * 32)
            row:SetPoint("TOPRIGHT", -PAD, listTop - (i - 1) * 32)
            local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
            row.icon:SetTexture(icon or 134400)
            local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
            local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            row.name:SetText(sp.Name(id))
            if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(1, 1, 1) end
            local cheap, now, avg = sp.IsCheap(id)
            local snipe = sp.SnipePrice(id)
            local age = sp.ItemAge(id)
            local text = (cheap and "|cff40ff60" or "") .. Money(now) .. (cheap and "|r" or "")
                .. "  |cff777777avg|r " .. Money(avg) .. "  |cff777777snipe|r " .. Money(snipe)
            if age and age >= 1 then text = text .. "  |cffff9933" .. age .. "d old|r" end
            row.prices:SetText(text)
            if not row.target:HasFocus() then
                local target = sp.Target(id)
                row.target:SetText(target and tostring(target / 10000) or "")
            end
            row:Show()
        end
        for i = #ids + 1, #rows do
            rows[i].id = nil
            rows[i]:Hide()
        end
        page.y = listTop - math.max(1, #ids) * 32
        page:Finish()
    end
    page.refreshers[#page.refreshers + 1] = page.RefreshList
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- naowh tweaks

local function BuildNaowhPage(page)
    local nt = root.NaowhTweaks
    local function db() return nt.db or nt.DEFAULTS end
    Section(page, "Buffs & Consumables")
    ToggleRow(page, "Scrolls only in dungeons and raids", "Naowh's scroll reminder stays away in the open world. Food, flasks and elixirs keep Naowh's own rules.",
        function() return db().scrollsInstanceOnly end, function(v) nt.Set("scrollsInstanceOnly", v) end)
    ToggleRow(page, "Buff drinks only in dungeons and raids", "Kreeg's Stout, Rumsey Rum, Juju, Zanza and the other buff items stay away in the open world.",
        function() return db().drinksInstanceOnly end, function(v) nt.Set("drinksInstanceOnly", v) end)
    ToggleRow(page, "Nothing in battlegrounds and arenas", "No food, flask, scroll, drink or buff reminders in PvP. Naowh itself has no PvP switch.",
        function() return db().noneInPvP end, function(v) nt.Set("noneInPvP", v) end)
    ToggleRow(page, "Druid buffs only for me when another druid is here", "With a second druid in the group, Mark of the Wild shows only while it is missing on you. Alone or as the only druid, Naowh's normal rule.",
        function() return db().druidSelfOnly end, function(v) nt.Set("druidSelfOnly", v) end)
    ToggleRow(page, "Even frames around the reminder icons", "The glow line is exactly one pixel on all four sides. Sets Naowh's glow thickness and, if needed, an icon size one step up.",
        function() return db().crispReminders end, function(v) nt.Set("crispReminders", v) end)
    Section(page, "Cooldown bars")
    ToggleRow(page, "No trinkets in the cooldown bars", "Takes both trinket slots out of EllesmereUI's bars, for all classes and profiles, at every login. Shows after a reload; off does not put them back.",
        function() return db().noBarTrinkets end, function(v) nt.Set("noBarTrinkets", v) end)
    Section(page, "Upgrades on tooltips")
    ToggleRow(page, "Bear and cat upgrade lines", "Gear tooltips show Feral Tank's upgrade percent first and Feral DPS under it, from Naowh's Stat Weights with the Discord sim weights.",
        function() return db().dualUpgrades end, function(v) nt.Set("dualUpgrades", v) end)
    ButtonRow(page, "Discord weights", "Bear and cat Pawn strings from the Druid Classic Discord, put into Naowh's Feral Tank and Feral DPS. Done once by itself; this sets them again.",
        "Import again", function()
            local ok, msg = nt.ImportWeights(true)
            root.Say(ok and "Discord feral weights imported into Naowh's Stat Weights." or ("Import failed: " .. tostring(msg)))
        end)
    ToggleRow(page, "Better BiS rankings", "Feral Tank and Feral DPS (wowsims + Wowhead, 18 Nov) Protection Paladin, Fury and Arms Warrior and all three Hunter specs (class Discord P1 lists, Dec) come first in Naowh's BiS rankings, Naowh's own after them. Press Generate BiS List in Naowh to rebuild your Auto list.",
        function() return db().bisFeral end, function(v) nt.Set("bisFeral", v) end)

    ButtonRow(page, "Ready-made BiS lists", "Discord and Wowhead lists for your specs, and leveling lists for Protection Paladin and all three Mage specs (Alliance), in the list menu of Naowh's BiS List window. Added once by itself; this brings deleted ones back and undoes changes to them.",
        "Add again", function()
            local n = nt.AddBisLists(true)
            root.Say(n and (n .. " BiS lists put into Naowh's BiS List window.") or "Naowh's BiS List is not loaded.")
        end)

    Section(page, "Stat weights per spec")
    local specs = nt.ClassSpecs()
    if #specs == 0 then
        Note(page, "Naowh's Stat Weights are not loaded.")
    end
    for _, spec in ipairs(specs) do
        local key = spec.key
        local row = Row(page, spec.name, "")
        local show = Toggle(row, function() return nt.TipSpecOn(key) end, function(v) nt.SetTipSpec(key, v) end)
        show:SetPoint("RIGHT", -12, 0)
        page.refreshers[#page.refreshers + 1] = show.Refresh
        local box
        local apply = FlatButton(row, "Apply", 64, function()
            local ok, err = nt.SetWeights(key, box:GetText())
            root.Say(ok and (spec.name .. ": weights put into Naowh.") or (spec.name .. ": " .. tostring(err or "nothing to import")))
            box:ClearFocus()
            page:Refresh()
        end, true)
        apply:SetPoint("RIGHT", show, "LEFT", -14, 0)
        box = Input(row, 250, "Paste a Pawn string", function() apply:Click() end)
        box:SetMaxLetters(0)
        box:SetPoint("RIGHT", apply, "LEFT", -6, 0)
        row.desc:SetPoint("RIGHT", box, "LEFT", -12, 0)
        row.name:SetPoint("RIGHT", box, "LEFT", -12, 0)
        page.refreshers[#page.refreshers + 1] = function()
            local own = nt.db and nt.db.weights and nt.db.weights[key]
            if not box:HasFocus() then box:SetText(own or "") end
            row.desc:SetText(own and "Your pasted string." or (nt.DISCORD_WEIGHTS[key] and "Built-in string (Discord or sim)." or "Naowh's own weights."))
        end
    end
    Note(page, "Paste a Pawn string from the class Discord (a WoWSims EP export or Naowh's own export works too) and press Apply: it replaces Naowh's weights for that spec. Empty + Apply: back to the built-in one. The switch on the right: that spec's upgrade line on gear tooltips (with Naowh's All Specs on Tooltips).")

    Section(page, "Group Finder")
    ToggleRow(page, "Friendlier Ask to Join whispers", "Naowh's Ask to Join sends one of six friendly lines at random instead of \"Hi! I am a ... Inv please\".",
        function() return db().askRandom end, function(v) nt.Set("askRandom", v) end)
    Section(page, "XP and reputation bar")
    ToggleRow(page, "XP and reputation bar only on mouseover", "Naowh's XP bar and the reputation bar stay invisible until you move the mouse over either; Naowh itself only fades its texts.",
        function() return db().xpMouseover end, function(v) nt.Set("xpMouseover", v) end)
    Section(page, "The Market (auction house)")
    ToggleRow(page, "Only the Ledger tab", "Farm, Price Graph, Reagents, Writs and Groups leave the AH's tab row; the Ledger stays. Shows after a reload.",
        function() return db().marketLedgerOnly end, function(v) nt.Set("marketLedgerOnly", v) end)
    ToggleRow(page, "No Market panel beside the AH", "Naowh's Sell / My Auctions / Buy panel closes as soon as it opens.",
        function() return db().marketNoDock end, function(v) nt.Set("marketNoDock", v) end)
    Section(page, "RestedXP")
    ToggleRow(page, "/rxp hide hides Naowh's guide window too", "With Naowh's RXP skin, /rxp hide left its list on screen. Now it goes and comes back with /rxp show.",
        function() return db().rxpHide end, function(v) nt.Set("rxpHide", v) end)
    local row = Row(page, "Naowh Forever", "Needs Naowh Forever: Combat with its Buffs & Consumables row.")
    local status = Text(row, 13, ACCENT, MONO ~= nil)
    status:SetPoint("RIGHT", -14, 0)
    status:SetJustifyH("RIGHT")
    page.refreshers[#page.refreshers + 1] = function()
        status:SetText(nt.HasNaowh() and "found" or "|cffff5050not loaded|r")
    end
    Note(page, "Takes effect at the next refresh of Naowh's row (moving, buffing or a zone change).")
    Section(page, "Installer profiles")
    StatusRow(page, "NaowhUI installer", "The profile choice in the installer's settings (module Naowh installer profiles).", function()
        local np = root.NaowhProfiles
        if root.IsOff("NaowhProfiles") then return "off" end
        if np and np.broken then return "|cffff9030" .. np.broken .. "|r" end
        return np and np.hooked and "hooked" or "NaowhUI not loaded"
    end)
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- update merge: per profile, only your own settings the update touches.
-- Each row: tick (keep mine) | setting | MINE | NEW. Everything else gets NEW.

local VALUE_W = 140

local function Tick(parent, get, set)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(18, 18)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    if root.UI and root.UI.Crisp then root.UI.Crisp(b) end
    local mark = b:CreateTexture(nil, "OVERLAY")
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetPoint("CENTER")
    mark:SetSize(22, 22)
    local function paint()
        local on = get()
        b:SetBackdropColor(ACCENT[1], ACCENT[2], ACCENT[3], on and 0.35 or 0)
        b:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], on and 1 or 0.45)
        mark:SetShown(on and true or false)
    end
    b:SetScript("OnClick", function() set(not get()); paint() end)
    b.Refresh = paint
    paint()
    return b
end

local function ValueCell(parent, value, head, details)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(VALUE_W, 26)
    local t = Text(f, 12)
    t:SetAllPoints()
    t:SetJustifyH("CENTER")
    t:SetWordWrap(false)
    t:SetText(value)
    f.text = t
    if details then
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(head, 1, 1, 1)
            for _, line in ipairs(details) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return f
end

local function BuildMergePage(page)
    local um = root.UpdateMerge
    local realBody = page.body
    local holder
    local headPaint = { unpack(page.refreshers) } -- the header's switch
    local picked, reviews = nil, {}
    local Rebuild

    local function Build()
        if holder then holder:Hide() end
        for i = #SEARCH, 1, -1 do if SEARCH[i].page == page then table.remove(SEARCH, i) end end -- the old rows
        holder = CreateFrame("Frame", nil, realBody)
        holder:SetPoint("TOPLEFT")
        holder:SetSize(realBody:GetWidth(), 1)
        page.body, page.y, page.refreshers = holder, -12, { unpack(headPaint) }

        local function Lines(review, apply)
            for _, s in ipairs(review.sources) do
                local auto = #s.auto
                Section(page, ("%s  ·  %d of yours  ·  %d from Naowh"):format(s.label, #um.Items(s.rows), auto))
                if #s.rows == 0 then
                    Note(page, auto > 0 and "You changed nothing the update touches: all of it simply takes the new values."
                        or "Nothing changes here.")
                else
                    local ticks = {}
                    local items = um.Items(s.rows)
                    local head = CreateFrame("Frame", nil, holder)
                    head:SetPoint("TOPLEFT", PAD, page.y)
                    head:SetPoint("TOPRIGHT", -PAD, page.y)
                    head:SetHeight(20)
                    local newHead = Text(head, 12, ACCENT)
                    newHead:SetPoint("RIGHT", -12, 0)
                    newHead:SetWidth(VALUE_W)
                    newHead:SetJustifyH("CENTER")
                    newHead:SetText("NEW  ·  Naowh")
                    local oldHead = Text(head, 12, ACCENT)
                    oldHead:SetPoint("RIGHT", newHead, "LEFT", -8, 0)
                    oldHead:SetWidth(VALUE_W)
                    oldHead:SetJustifyH("CENTER")
                    oldHead:SetText("MINE  ·  yours")
                    local all = FlatButton(head, "Tick all", 80, function()
                        for _, r in ipairs(s.rows) do r.keep = true end
                        for _, f in ipairs(ticks) do f() end
                    end)
                    all:SetHeight(18)
                    all:SetPoint("LEFT", 0, 0)
                    local none = FlatButton(head, "Tick none", 80, function()
                        for _, r in ipairs(s.rows) do r.keep = false end
                        for _, f in ipairs(ticks) do f() end
                    end)
                    none:SetHeight(18)
                    none:SetPoint("LEFT", all, "RIGHT", 6, 0)
                    local hint = Text(head, 11, T.muted)
                    hint:SetPoint("LEFT", none, "RIGHT", 10, 0)
                    hint:SetText("Ticked = keep yours  ·  not ticked = take Naowh's")
                    page.y = page.y - 24

                    local lastGroup
                    for _, it in ipairs(items) do
                        if it.group ~= lastGroup then
                            local g = Text(holder, 12, ACCENT)
                            g:SetPoint("TOPLEFT", PAD + 4, page.y - 4)
                            g:SetText(it.group)
                            page.y = page.y - 22
                            lastGroup = it.group
                        end
                        local row = Row(page, it.title, it.note or " ", 50)
                        local tick = Tick(row, function() return um.Keep(it) end, function(v) um.SetKeep(it, v) end)
                        tick:SetPoint("LEFT", 10, 0)
                        ticks[#ticks + 1] = tick.Refresh
                        row.name:ClearAllPoints()
                        row.name:SetPoint("TOPLEFT", 38, -7)
                        row.name:SetPoint("RIGHT", row, "RIGHT", -(2 * VALUE_W + 32), 0)
                        row.name:SetJustifyH("LEFT")
                        row.name:SetWordWrap(true)
                        if row.name.SetMaxLines then row.name:SetMaxLines(2) end
                        if row.desc then
                            row.desc:ClearAllPoints()
                            row.desc:SetPoint("BOTTOMLEFT", 38, 6)
                            row.desc:SetPoint("RIGHT", row, "RIGHT", -(2 * VALUE_W + 32), 0)
                        end
                        -- the full code path, for the curious
                        local hover = CreateFrame("Frame", nil, row)
                        hover:SetPoint("TOPLEFT", 36, 0)
                        hover:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -(2 * VALUE_W + 32), 0)
                        hover:EnableMouse(true)
                        hover:SetScript("OnEnter", function(self)
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:AddLine(it.title, 1, 1, 1)
                            for _, path in ipairs(it.paths) do GameTooltip:AddLine(path, 0.6, 0.6, 0.6) end
                            GameTooltip:Show()
                        end)
                        hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
                        local r1 = it.rows[1]
                        local spells = r1.keys[1] == "spells"
                        local mineText, newText = um.Value(r1.mine), um.Value(r1.new)
                        if it.kind == "pos" then mineText, newText = "where you put it", it.newText
                        elseif it.kind == "color" then mineText, newText = " ", " " end
                        local single = #it.rows == 1 and not it.kind
                        local newC = ValueCell(row, newText, "NEW: " .. it.title, single and um.Details(r1.new, spells) or nil)
                        newC:SetPoint("RIGHT", -12, 0)
                        local oldC = ValueCell(row, mineText, "MINE: " .. it.title, single and um.Details(r1.mine, spells) or nil)
                        oldC:SetPoint("RIGHT", newC, "LEFT", -8, 0)
                        if it.kind == "color" then
                            for _, pair in ipairs({ { oldC, it.mineColor }, { newC, it.newColor } }) do
                                local c = pair[2]
                                if c then
                                    local sw = pair[1]:CreateTexture(nil, "ARTWORK")
                                    sw:SetColorTexture(c[1], c[2], c[3], 1)
                                    sw:SetSize(60, 16)
                                    sw:SetPoint("CENTER")
                                end
                            end
                        end
                    end
                end
            end
            ButtonBar(page, {
                { "Apply to " .. tostring(review.name) .. " and reload", 260, function()
                    if InCombatLockdown() then Say("Not in combat."); return end
                    local written, kept = apply(review)
                    Say(("%s: %d settings from the update, %d of yours kept. Reloading."):format(review.name, written, kept))
                    ReloadUI()
                end, true },
            })
        end

        local p = um.Pending()
        picked = picked or um.DefaultProfile()
        local names = {}
        for _, n in ipairs(um.ProfileNames()) do
            names[#names + 1] = { value = n, text = n .. (p and p.applied[n] and "  ·  done" or "") }
        end
        MenuRow(page, "Profile", "The update is written into this profile.", names,
            function() return picked end, function(v) picked = v; Rebuild() end)

        local legacy = um.LegacyReview()
        if legacy then
            if legacy.name == picked then
                Note(page, "Left over from the last update: these are already NEW in this profile. " ..
                    "Ticked rows get your old value back.")
                Lines(legacy, um.ApplyLegacy)
            else
                Note(page, "Left over from the last update, for profile " .. tostring(legacy.name) ..
                    " only. Nothing to do for " .. tostring(picked) .. ".")
            end
            page:Finish()
            return
        end

        StatusRow(page, "NaowhUI", "Installed add-on  /  the version your profiles are on.", function()
            local base = um.db and um.db.base
            return ("%s  /  %s"):format(tostring(um.InstalledVersion() or "-"), tostring(base and base.version or "-"))
        end)
        if um.db and um.db.baseZ then
            ButtonRow(page, "Saved base can't be read", "Takes the installed NaowhUI as the new base. Your profiles stay as they are.", "Start over", function()
                local ok, err = um.Finish()
                if not ok then Say("|cffff5050" .. tostring(err) .. "|r") end
                Rebuild()
            end)
            page:Finish()
            return
        end
        if not p then
            Note(page, "Up to date. Put a new NaowhUI into the AddOns folder and log in: this page opens by itself " ..
                "and shows only what you changed yourself.")
            local u = um.db and um.db.undo
            if u and u.base then
                ButtonRow(page, "Undo finish", "Back to NaowhUI " .. tostring(u.base.version) ..
                    " as base: merge the profiles you skipped, then Finish again.", "Undo", function()
                        if um.Undo() then Say("Update open again.") end
                        reviews = {}
                        Rebuild()
                    end)
            end
            page:Finish()
            return
        end

        local others = um.ChangedOthers()
        if #others > 0 then
            ButtonRow(page, "Also changed: " .. table.concat(others, ", "),
                "No single settings there: NaowhUI's step replaces them whole.", "Open NaowhUI", function()
                    if not um.OpenInstaller() then Say("Open NaowhUI yourself: /nui") end
                end)
        end

        reviews[picked] = reviews[picked] or um.Review(picked)
        local review = reviews[picked]
        for _, e in ipairs(review.errors) do Note(page, "|cffff5050" .. e .. "|r") end
        if #review.errors == 0 then Lines(review, um.Apply) end

        Section(page, "Done with every profile?")
        local open = {}
        for _, n in ipairs(um.ProfileNames()) do if not p.applied[n] then open[#open + 1] = n end end
        local function finish()
            local ok, err = um.Finish()
            if not ok then Say("|cffff5050" .. tostring(err) .. "|r"); return end
            Say("NaowhUI " .. tostring(p.version) .. " is now your base.")
            reviews = {}
            Rebuild()
        end
        ButtonRow(page, "Finish update", "NaowhUI " .. tostring(p.version) ..
            " becomes the base for the next update. " .. (#open > 0 and ("|cffff9030Not applied yet: " ..
            table.concat(open, ", ") .. "|r") or "Every profile is done."), "Finish", function()
                local warn = #open > 0 and ("\n\n|cffff9030Not applied yet: " .. table.concat(open, ", ") .. "|r") or ""
                StaticPopup_Show("MIROGA_FINISH_UPDATE", tostring(p.version), warn, finish)
            end, true)
        page:Finish()
    end

    Rebuild = function() Build(); page:Refresh() end
    page.Rebuild = Rebuild
    page:SetScript("OnShow", function() Rebuild() end)
    -- the decoded packages are a few MB: dropped when the window closes, your ticks stay
    page:SetScript("OnHide", function() if um.ClearCache then um.ClearCache() end end)
    Rebuild()
end

-- ---------------------------------------------------------------------------
-- commands

local COMMANDS = {
    { "/mu", "open this window" },
    { "/mu t", "flag / unflag your target (works in a macro)" },
    { "/mu fish", "open the fishing bar" },
    { "/mu find", "find the nearest vendor of an item" },
}

local function BuildHelpPage(page)
    Section(page, "Slash commands")
    for _, c in ipairs(COMMANDS) do
        local row = Row(page, c[2], nil, 28)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", 180, 0)
        local cmd = Text(row, 12, ACCENT, MONO ~= nil)
        cmd:SetPoint("LEFT", 12, 0)
        cmd:SetText(c[1])
    end
    Note(page, "Everything else is in this window or under Keybindings > AddOns.")
    page:Finish()
end

-- ---------------------------------------------------------------------------
-- hub window

-- ---------------------------------------------------------------------------
-- town map

local function BuildTownsPage(page)
    local te = root.TownExtras
    Section(page, "Added to Naowh's town map")
    StatusRow(page, "Naowh Forever", "The pins are drawn by Naowh's town map (world map, minimap, search).", function()
        if type(_G.NaowhForever) ~= "table" then return "|cffff5050not loaded|r" end
        return te.broken and ("|cffff9030" .. te.broken .. "|r") or "found"
    end)
    StatusRow(page, "Mailboxes", "Mailboxes Naowh does not have (near ones are skipped).", function()
        local mail = te.Counts()
        return ("%d added  (%d known)"):format(te.added.mail, mail)
    end)
    StatusRow(page, "Auctioneers, bankers, trainers", "Class and profession trainers, banks and auction houses, neutral ones too.", function()
        local _, npc = te.Counts()
        return ("%d added  (%d known)"):format(te.added.npc, npc)
    end)
    StatusRow(page, "Learned in game", "Opening a mailbox, bank, auction house or trainer the map does not show adds it for good (all characters).", function()
        local m, n = te.LearnedCounts()
        return ("%d mailboxes, %d NPCs"):format(m, n)
    end)
    ButtonRow(page, "Forget learned spots", "Removes every spot learned in game (after a reload).", "Forget", function() te.ForgetLearned(); root.Say("learned town spots forgotten, reload to clear the map.") end)
    Note(page, "Positions from Wowhead's Forever database, plus every spot you open yourself. Turn on the rows in Naowh's own map pins: Mailboxes, Class Trainers, Profession Trainers, Bank & Auction House. Takes effect after a /reload.")
    page:Finish()
end

local function BuildRollListPage(page)
    local rl = root.RollList
    local function opt(key) return function() return rl.Get(key) end end
    local function set(key) return function(v) rl.SetOpt(key, v) end end
    Section(page, "Try it")
    ButtonRow(page, "Preview", "A made-up roll plays out at the bottom of the screen (this window closes): picks, rolls, a 100 and the winner. Point at it to unfold the list.",
        "Preview", function() rl.Preview() end, true)
    ButtonRow(page, "Roll history", "Every finished roll in this dungeon or raid, the last 2 days: winner, roll, boss. Hover an item for everyone's picks.",
        "Open", function() rl.ToggleHistory() end)
    ButtonRow(page, "Clear history", "Empties the roll history and the \"won N\" counts now. Entries older than 2 days go by themselves.",
        "Clear", function() rl.ClearHistory() end)
    Section(page, "Window")
    MenuRow(page, "After you pick", "Keep: a copy of the window stays until the roll ends. One line: only the line stays. Hide: both go.",
        rl.CHOICES.picked, opt("picked"), set("picked"))
    SliderRow(page, "Keep results for", "Seconds the result stays after the roll ends. Mouse on it: it stays, the time starts over when the mouse leaves.", 1, 60, 1,
        opt("linger"), set("linger"), function(v) return v .. " s" end)
    Section(page, "List")
    MenuRow(page, "Show everyone's rolls", "Mouseover: only the line, the list slides out while you point at the window or line.",
        rl.CHOICES.details, opt("details"), set("details"))
    MenuRow(page, "List opens", "Which side of the window the list slides out of.",
        rl.CHOICES.opens, opt("opens"), set("opens"))
    SliderRow(page, "Rows before scrolling", "More players scroll with the mouse wheel.", 3, 10, 1,
        opt("rows"), set("rows"))
    SliderRow(page, "Line and list size", nil, 0.6, 1.6, 0.1,
        opt("size"), set("size"), function(v) return math.floor(v * 100 + 0.5) .. "%" end)
    Section(page, "Show")
    ToggleRow(page, "Main / off spec", "Need rolls marked Main or Off.", opt("spec"), set("spec"))
    ToggleRow(page, "Wins this run", "\"won 2\" next to players who already got loot in this dungeon or raid.", opt("wins"), set("wins"))
    ToggleRow(page, "BoE label", "Bind-on-equip items get a BoE tag on the line.", opt("boe"), set("boe"))
    ToggleRow(page, "Auction price", "Auctionator's price on the line.", opt("price"), set("price"))
    ToggleRow(page, "Fun effects", "A 100 rises in gold, a 1 sinks in red.", opt("fun"), set("fun"))
    Section(page, "Chat")
    ToggleRow(page, "Hide roll spam", "Hides the pick and roll lines in chat. Who won stays.", opt("hideSpam"), set("hideSpam"))
end

-- mount and fishing gear: one box per slot, drag an item in from your bags
local MOUNT_SLOT_NAMES = { [8] = "FeetSlot", [10] = "HandsSlot", [14] = "Trinket1Slot" }
local MOUNT_SLOT_LABELS = { [8] = "Feet", [10] = "Hands", [14] = "Trinket 2" }
local FISH_SLOTS = { [16] = { "MainHandSlot", "Fishing pole" }, [1] = { "HeadSlot", "Head" }, [2] = { "NeckSlot", "Neck" },
    [3] = { "ShoulderSlot", "Shoulder" }, [15] = { "BackSlot", "Back" }, [5] = { "ChestSlot", "Chest" },
    [9] = { "WristSlot", "Wrist" }, [10] = { "HandsSlot", "Hands" }, [6] = { "WaistSlot", "Waist" }, [7] = { "LegsSlot", "Legs" },
    [8] = { "FeetSlot", "Feet" }, [11] = { "Finger0Slot", "Ring 1" }, [12] = { "Finger1Slot", "Ring 2" },
    [13] = { "Trinket0Slot", "Trinket 1" }, [14] = { "Trinket1Slot", "Trinket 2" } }
local MOUSE = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true }

-- click, then press the key (or a mouse button with a modifier); Esc cancels
local function KeyButton(parent, get, set)
    local b = FlatButton(parent, "", 150)
    local function Show() b.label:SetText(get() and GetBindingText(get()) or "Off") end
    local function Stop() b.waiting = nil; b:EnableKeyboard(false); Show() end
    local function Take(key)
        local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
        Stop()
        set(mods .. key)
        Show()
    end
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(_, button)
        if b.waiting then
            local key = MOUSE[button]
            -- plain left/right click stay the game's
            if key and (key ~= "BUTTON1" and key ~= "BUTTON2" or IsModifierKeyDown()) then Take(key) end
            return
        end
        b.waiting = true
        b.label:SetText("Press a key...")
        b:EnableKeyboard(true)
    end)
    b:SetScript("OnKeyDown", function(self, key)
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(false) end
        if MODIFIER[key] then return end
        if key == "ESCAPE" then return Stop() end
        Take(key)
    end)
    b:SetScript("OnHide", Stop)
    b.Refresh = Show
    Show()
    return b
end

local function BuildKeysPage(page)
    local ky = root.Keys
    local function KeyRow(which, label, desc)
        local row = Row(page, label, desc)
        local kb = KeyButton(row, function() return ky.Get(which) end, function(k)
            if not ky.Set(which, k) then root.Say("In combat: the key changes when combat ends.") end
        end)
        Control(page, row, kb)
        Control(page, row, FlatButton(row, "Off", 50, function() ky.Set(which, false); kb.Refresh() end), -170)
    end
    Section(page, "Keys")
    KeyRow("interact", "Interact key", "Talks to the NPC, opens the gate, chest or herb in front of you. Players standing on it are skipped.")
    KeyRow("ping", "Ping wheel", "Hold: the wheel opens, point at attack, warning, on my way or assist, let go. Quick tap: pings what is under the cursor. Only your group sees pings.")
    Note(page, "Click a key box, then press the key (mouse buttons with Alt, Ctrl or Shift work too). Esc cancels. Only while this module runs; your own key bindings stay as they are.")
end

local function BuildGamepadPage(page)
    local gp = root.Gamepad
    local REASON = { combat = "In combat: it fills when combat ends.", cursor = "Something is on your cursor: it fills once that is gone.",
        empty = "Your keyboard bars are empty. Turn on the class layout below to fill the pad from the spell book.", nogamepad = "This client has no gamepad bars.",
        class = "No layout for this class yet.", nothing = "Nothing on your keyboard bars can go onto the pad. The pad stays as it is.",
        notnow = "Not in combat or with something on your cursor. Nothing was changed, click again afterwards.",
        failed = "The game took none of the actions. The old pad is back." }
    Section(page, "Gamepad layout")
    local function Say(n, why) root.Say(n and (n .. " actions placed on the gamepad bars.") or REASON[why] or "Nothing to do.") end
    ButtonRow(page, "Preview", "The whole plan in the chat, nothing is changed: button, action, your key and bar, what the button is for, what finds no place, and which known spells are on no keyboard bar.", "Show", function()
        local lines = gp.Describe()
        root.Say(#lines > 0 and "Gamepad plan:" or REASON.empty)
        for _, l in ipairs(lines) do root.Chat("   " .. l) end
    end, true)
    ButtonRow(page, "Fill free slots", "Puts your keyboard bars' actions onto the pad. What is already there and not from this module stays. In the game's gamepad mode this runs by itself.",
        "Fill", function() Say(gp.Fill(true)) end)
    ButtonRow(page, "Clear and fill", "For the first time: takes everything off the pad (backup: Restore), then places the whole plan.",
        "Clear", function() Say(gp.Fill(true, true)) end)
    ButtonRow(page, "Spread again", "Works out the best button for every action again, for example after new spells or another role. Slots you filled yourself stay.",
        "Spread", function() Say(gp.Respread()) end)
    MenuRow(page, "Role", "Which spells get the best buttons. Automatic goes by your talents; low levels can't be told apart, choose there.",
        { { value = "", text = "Automatic" }, { value = "TANK", text = "Tank" }, { value = "DAMAGE", text = "Damage" }, { value = "HEAL", text = "Healer" } },
        function() return gp.Get("role") or "" end, function(v) gp.Set("role", v ~= "" and v or nil) end)
    MenuRow(page, "Fight", "Groups: your area spell goes on RT + X, the single-target spell from there on RT + d-pad down. Also in bear form and warrior stances.",
        { { value = "", text = "Single target" }, { value = "GROUP", text = "Groups" } },
        function() return gp.Get("fight") or "" end, function(v) gp.Set("fight", v ~= "" and v or nil) end)
    ToggleRow(page, "Class layout without keyboard bars", "Only while your keyboard bars are empty: fills the pad from the spell book.",
        function() return gp.Get("classLayout") end, function(v) gp.Set("classLayout", v or nil) end)
    ButtonRow(page, "Take mine back", "Empties only the slots this module filled and you did not change since.", "Remove", function()
        local n = gp.RemoveMine()
        root.Say(n and (n .. " gamepad slots emptied.") or "Not possible in combat or with something on your cursor.")
    end)
    ButtonRow(page, "Old pad back", "Puts back what Clear and fill took off. The plan then waits until you click Fill.", "Restore", function()
        local n, open = gp.RestoreBackup()
        root.Say(not n and "Not possible in combat or with something on your cursor." or n .. " gamepad slots put back."
            .. ((open or 0) > 0 and (" " .. open .. " not possible: your own action is there, or the old one is gone. The backup stays.") or ""))
    end)
    Note(page, "The actions come from your keyboard bars, all of them. Known spells go by role: RT + A/X/B/Y rotation (A = most used), RT + d-pad more rotation and AoE, LT + X/Y/B/A interrupt, taunt, crowd control, charge, LT + d-pad defensives and heals, LT+RT big cooldowns, d-pad alone forms and auras, page 2 buffs. Everything else follows its key. Cat, bear, stances and stealth have their own bar in RT's place; go into each once so it is known. Want an action somewhere else? Drag it there yourself: that button is then yours. Keyboard bars and key bindings stay as they are.")
end

-- one gear slot: drag an item in from your bags, click = what you wear there now, right-click = empty.
-- get() -> id, link; set(id, link) -> false when it does not fit
local function GearSlotRow(page, label, slotName, slot, get, set)
    local row = Row(page, label, "Drag an item here from your bags. Click: what you wear there now. Right-click: empty.")
    local b = CreateFrame("Button", nil, row)
    b:SetSize(30, 30)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local empty = select(2, GetInventorySlotInfo(slotName))
    function b.Refresh()
        local id = get()
        icon:SetTexture(id and C_Item.GetItemIconByID(id) or empty)
        icon:SetDesaturated(not id)
    end
    local function Take(button)
        local kind, id, link = GetCursorInfo()
        if button == "RightButton" then id, link = nil, nil
        elseif kind == "item" then ClearCursor()
        elseif not kind then id, link = GetInventoryItemID("player", slot), GetInventoryItemLink("player", slot)
        else return end
        if not set(id, link) then root.Say("That item does not go in " .. label .. ".") end
        b.Refresh()
    end
    b:SetScript("OnClick", function(_, button) Take(button) end)
    b:SetScript("OnReceiveDrag", function() Take("LeftButton") end)
    b:SetScript("OnEnter", function(self)
        local id, link = get()
        if not id then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if link and link:find("|H") then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(id) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.Refresh()
    Control(page, row, b)
end

local function BuildClawPage(page)
    local cm = root.ClawMode
    Section(page, "MSI Claw")
    ButtonRow(page, "Claw profile now", "Switches to \"MSI Claw\" without the gamepad (first time: creates it from this profile). Happens by itself when the Gamepad interface turns on.",
        "Claw", function()
            root.Say(cm.On() and "MSI Claw profile on." or "Not now: in combat (runs after combat) or EllesmereUI is not loaded.")
        end, true)
    ButtonRow(page, "Back to desktop", "Your desktop profiles, class assignments and UI scale, exactly as before. Happens by itself when the Gamepad interface turns off.",
        "Desktop", function()
            root.Say(cm.Off() and "Desktop profile back." or (cm.Active() and "In combat: switches after combat." or "Already on the desktop profile."))
        end)
    ButtonRow(page, "Check overlaps", "Measures the crossbar, your frames, cooldowns, chat and minimap as they are on the screen now, and names every pair that covers each other.",
        "Check", function()
            local list, n = cm.Conflicts()
            root.Say(n .. " frames on the screen, " .. #list .. " overlaps.")
            for _, l in ipairs(list) do root.Chat("   " .. l) end
        end)
    Note(page, "Once by hand, only the game itself may change it: Edit Mode > gamepad action bar: button prompts and highlight on, empty bars off, compact off. Leave scaling on: the buttons under your thumb get 25% bigger and need no extra room. Leave the bar in its place, the layout is calculated around it.")
    Note(page, "Gamepad interface (Options > Gameplay > Gamepad) on = \"MSI Claw\", off = desktop. For every character on this computer, also new ones. The desktop profiles are never changed; the Claw profile is yours to move in EllesmereUI's unlock mode. Nothing switches in combat.")
end

local function BuildMountGearPage(page)
    local mg = root.MountGear
    Section(page, "Riding items")
    for _, slot in ipairs(mg.SLOTS) do
        GearSlotRow(page, MOUNT_SLOT_LABELS[slot], MOUNT_SLOT_NAMES[slot], slot, function() return mg.Item(slot) end,
            function(id) return mg.SetItem(slot, id) end)
    end
    Note(page, "Mount: the items above go on. Get off: what you wore there comes back. Not on flight paths; in combat it waits until combat ends.")
end

local function BuildTalentPlanPage(page)
    local tp = root.TalentPlan
    local function db() return MirogaUtilitiesDB and MirogaUtilitiesDB.talentPlan or tp.DEFAULTS end
    Section(page, "Plan")
    local choices = { { value = "", text = "None" } }
    for _, spec in ipairs(tp.Specs()) do choices[#choices + 1] = { value = spec.name, text = spec.name } end
    MenuRow(page, "Spec", "Same list as the dropdown in the Talents window (N). Paladin, Druid and Hunter.", choices,
        function() return db().pick or "" end, function(v) tp.Set("pick", v ~= "" and v or nil) end)
    ToggleRow(page, "Stage points for me", "Free points go on the plan's talents at once, also on level up with the window closed (staged only, you click Apply Changes). Off: the next talent just glows.",
        function() return db().stage end, function(v) tp.Set("stage", v) end)
    ToggleRow(page, "Glow on the next talent", nil, function() return db().glow end, function(v) tp.Set("glow", v) end)
    ToggleRow(page, "Chat line on a new point", "When a point comes with the window closed: what was staged, or which talent it is for.",
        function() return db().chat end, function(v) tp.Set("chat", v) end)
    Note(page, "Talent order from the Wowhead Forever guides. Legacy \"Talented\" points come earlier by themselves; the plan follows every free point. Each plan talent shows its target rank (light blue: still open, white: reached). The plan goes in order: a point you put elsewhere skips that step, a plan talent taken early counts as done, a step not open yet is passed for the next one. Nothing is learned before you click Apply Changes.")
end

local function BuildFindPage(page)
    local fd = root.Find
    Section(page, "Find a vendor")
    ButtonRow(page, "Search", "Type an item's name: the nearest vendor who sells it gets the game's map pin. Also /mu find.", "Open", function() fd.Toggle() end, true)
    MenuRow(page, "Item click", "This modifier + left-click on any item (bags, recipes, quest rewards) pins its vendor at once.",
        { { value = "ALT", text = "Alt-click" }, { value = "CTRL", text = "Ctrl-click" }, { value = "NONE", text = "Off" } },
        function() return (fd.db or fd.DEFAULTS).clickMod end, function(v) if fd.db then fd.db.clickMod = v end end)
    Note(page, fd.Ready() and "Buying the item takes the pin away. Vendor tooltips say \"Sells ...\" while the pin is up."
        or "Needs Questie and QuestieDB (vendors and where they stand).")
end

-- ---------------------------------------------------------------------------
-- home: every module with its switch; a change needs a reload

local TABS -- the sidebar, below; Home groups its switches the same way

local function BuildAnglerPage(page)
    local an = root.Angler
    local function set() return an.settings or an.DEFAULTS end
    local function Changed() if an.Fire then an.Fire("FISHING_SETTINGS") end; if an.RefreshFishingBar then an.RefreshFishingBar() end end
    local function Opt(key, label, desc)
        ToggleRow(page, label, desc, function() return set()[key] ~= false end,
            function(v) if an.settings then an.settings[key] = v; Changed() end end)
    end
    Section(page, "Bar & keys")
    Opt("fishBarAuto", "Open with a fishing pole", "The bar shows when you equip a fishing pole.")
    MenuRow(page, "Fishing key", "Casts while the bar is open, pulls the fish in when it bites.",
        { { value = "SPACE", text = "Space" }, { value = "BUTTON3", text = "Middle mouse" }, { value = "", text = "None" } },
        function() return set().fishKey or "SPACE" end,
        function(v) if an.settings then an.settings.fishKey = v; Changed(); if an.ApplyFishKeys then an.ApplyFishKeys() end end end)
    Opt("fishEasyCast", "Double right-click casts", "On open ground, with the pole in your hands.")
    Opt("fishInteract", "Key catches", "The fishing key pulls the fish in when the bobber splashes.")
    Opt("fishMarker", "Mark on my bobber", "Gold ring above your own bobber.")
    Opt("fishRecap", "Catch card", "A small card with what you caught, for a moment.")
    Opt("fishBarSkill", "Skill on the bar", "Fishing skill and the gain this session.")
    Opt("fishBarZone", "Fish here on the bar", "What bites in this zone (Wowhead Forever).")
    Opt("fishBarLock", "Lock the bar", "The bar stays where it is.")
    SliderRow(page, "Bar size", "On top of the game's UI scale.", 0.6, 1.6, 0.05,
        function() return set().fishBarScale or 1 end,
        function(v) if an.settings then an.settings.fishBarScale = v; if an.FishBarApplyScale then an.FishBarApplyScale() end end end,
        function(v) return string.format("%d%%", v * 100 + 0.5) end)
    ButtonRow(page, "Bar position", "Back to its first place.", "Reset", function() if an.FishBarResetPlace then an.FishBarResetPlace() end end)

    Section(page, "While you fish")
    Opt("fishSound", "Louder splash", "Sound mix for fishing, your own back afterwards.")
    Opt("fishSoundBG", "Sound in the background", "With the louder splash: sound while the game is in the background.")
    Opt("fishAutoLoot", "Auto loot", "Only while fishing.")
    Opt("fishAutoLure", "Lure first", "The fishing key puts a lure on first when your pole has none.")
    Opt("fishGearAuto", "Fishing gear on", "A fishing pole in your hands (yours or the bar's): your fishing items below go on. Opening the bar puts the pole on.")
    Opt("fishGearBack", "Own gear back when the bar closes", "End session, taking the pole off or taking up a weapon always bring it back.")
    Opt("fishCombatGear", "Weapons when attacked", "Something attacks you while you hold the pole: your weapons at once.")
    Opt("fishAfterFight", "Pole again after the fight", "Your fishing gear goes back on when the fight is over.")
    MenuRow(page, "Hide the interface", "The game's UI out of sight.",
        { { value = "never", text = "Never" }, { value = "line", text = "While casting" }, { value = "bar", text = "Bar open" } },
        function() return set().fishHideUI or "never" end,
        function(v) if an.settings then an.settings.fishHideUI = v; Changed() end end)
    MenuRow(page, "Extravaganza route", "The schools the route arrow follows.",
        { { value = "north", text = an.ROUTE_NAMES.north }, { value = "west", text = an.ROUTE_NAMES.west } },
        function() return set().fishRoute or "north" end,
        function(v) if an.settings then an.settings.fishRoute = v; if an.SetRoute then an.SetRoute(v) end; Changed() end end)
    Section(page, "Fishing gear")
    if an.SetFishGearItem then
        for _, slot in ipairs(an.FISH_GEAR_SLOTS) do
            local info = FISH_SLOTS[slot]
            GearSlotRow(page, info[2], info[1], slot, function() return an.FishGearItem(slot) end,
                function(id, link) return an.SetFishGearItem(slot, id, link) end)
        end
        Note(page, "Only slots you fill here change; empty ones stay as they are. Nothing set for your armour: your best fishing hat and boots. No pole set: the best one in your bags. What you wore comes back exactly, also after a reload or logout. While you ride, Mount gear's items stay.")
    end
    Section(page, "Alert sounds")
    Opt("fishSndCatch", "On a catch", "")
    Opt("fishSndEscape", "When one gets away", "")
    Opt("fishSndRemind", "Cast reminder", "No cast for a while.")
    Opt("fishSndEvent", "Extravaganza", "When the Stranglethorn Fishing Extravaganza starts.")
    Note(page, "Session, gold and End session are on the bar itself. Settings per character, catches for the whole account.")
    page:Finish()
end

local function BuildHomePage(page)
    local byKey, listed = {}, {}
    for _, m in ipairs(root.MODULES) do byKey[m.key] = m end
    local function Switch(m)
        if not m or listed[m.key] then return end
        listed[m.key] = true
        local key = m.key
        ToggleRow(page, m.label, m.desc,
            function() return not root.IsOff(key) end,
            function(v) SetModulePending(key, v) end)
    end
    if root.MinimapButton then
        Section(page, "Minimap")
        ToggleRow(page, "Minimap button", "Click opens this window; drag it around the minimap edge.",
            function() return root.MinimapButton.Shown() end, function(v) root.MinimapButton.SetShown(v) end)
    end
    local group, entries = nil, {}
    local function Flush()
        local ms = {}
        for _, tab in ipairs(entries) do
            if tab.module then ms[#ms + 1] = byKey[tab.module] end
            for _, key in ipairs(tab.extra or {}) do ms[#ms + 1] = byKey[key] end -- modules without a page
            for _, sub in ipairs(tab.subs or {}) do
                if sub.module then ms[#ms + 1] = byKey[sub.module] end
            end
        end
        local fresh = {}
        for _, m in ipairs(ms) do if not listed[m.key] then fresh[#fresh + 1] = m end end
        if #fresh > 0 then
            Section(page, group or "Modules")
            for _, m in ipairs(fresh) do Switch(m) end
        end
        entries = {}
    end
    for _, tab in ipairs(TABS) do
        if tab.group then Flush(); group = tab.group
        elseif tab.key ~= "home" then entries[#entries + 1] = tab end
    end
    Flush()
    local rest = {}
    for _, m in ipairs(root.MODULES) do if not listed[m.key] then rest[#rest + 1] = m end end
    if #rest > 0 then
        Section(page, "Other")
        for _, m in ipairs(rest) do Switch(m) end
    end
    Note(page, "All settings are saved per character, automatically. A new character starts with the settings of the last one you played. Shared by all: the flag list, vendor deposit rates and learned town spots.")
    Note(page, "A module that is off does nothing after the next reload. Its settings stay saved. Most pages also have their module's switch next to the title.")
    BuildHelpPage(page)   -- the slash commands below the switches
end

-- sidebar entries; an entry with subs gets a small tab strip in its header.
-- Sub keys stay the page keys, so OpenHub("weather") still works.
TABS = {
    { key = "home", label = "Home", sub = "Modules on or off, and every slash command.",
        icon = "Interface\\Icons\\Ability_Druid_CatForm", build = BuildHomePage },
    { group = "COMBAT" },
    { key = "combat", label = "Combat text", icon = "Interface\\Icons\\Spell_Fire_FlameBolt", module = "CombatText", subs = {
        { key = "text", label = "Display", sub = "Damage, heals, buffs and debuffs on you: boxes, font, timing.", build = BuildTextPage },
        { key = "events", label = "Events & colors", sub = "What shows up, and in which color.", build = BuildEventsPage },
    } },
    { key = "shift", label = "Powershift", sub = "Form to form in one key press, without the action bar bug.",
        icon = "Interface\\Icons\\Ability_Druid_CatForm", module = "Powershift", build = BuildShiftPage },
    { key = "weaponswap", label = "Weapon swap", icon = "Interface\\Icons\\INV_Shield_06", module = "WeaponSwap",
        sub = "One button: two-hander or one-hander with shield, in combat too.", build = BuildWeaponSwapPage },
    { key = "layer", label = "Layer swap", icon = "Interface\\Icons\\Spell_Frost_Stun", module = "LayerRetry",
        sub = "One click, and it tries until you are on another layer. For Layer Anarchy.", build = BuildLayerRetryPage },
    { key = "seal", label = "Seal alert", icon = "Interface\\Icons\\Ability_ThunderBolt", module = "SealAlert",
        sub = "In combat: red SEAL without a seal, FURY without Righteous Fury (Protection only).", build = BuildSealPage },
    { key = "gamepad", label = "Gamepad", icon = "Interface\\Icons\\INV_Misc_Gear_01", module = "Gamepad",
        sub = "A ready gamepad layout per character for the MSI Claw.", build = BuildGamepadPage },
    { key = "claw", label = "Claw mode", icon = "Interface\\Icons\\INV_Misc_Gear_02", module = "ClawMode",
        sub = "EllesmereUI profile \"MSI Claw\" while the Gamepad interface is on.", build = BuildClawPage },
    { key = "combatlog", label = "Combat log", icon = "Interface\\Icons\\INV_Misc_Note_02", module = "CombatLog",
        sub = "Timestamps, friend/foe names and school colors in both combat log tabs.", build = BuildCombatLogPage },
    { group = "GROUP & PLAYERS" },
    { key = "rolls", label = "Loot rolls", icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", module = "RollList",
        sub = "Who picked what under every Need/Greed window, slide-out lists, roll history.", build = BuildRollListPage },
    { key = "marks", label = "Auto mark", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", module = "AutoMark",
        sub = "Raid marks on your own group, nobody else in it.", build = BuildMarksPage },
    { key = "flagged", label = "Flagged players", icon = "Interface\\Icons\\Ability_Hunter_SniperShot", module = "FlagPlates", subs = {
        { key = "players", label = "Flag list", sub = "Everyone on this list gets marked nameplates, alerts and statistics.", build = BuildPlayersPage },
        { key = "alerts", label = "Plates & alerts", sub = "Plate color, sound, chat message and statistics.", build = BuildAlertsPage },
    } },
    { key = "friends", label = "Friend tooltips", icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", module = "FriendTips",
        sub = "Class, level, faction, zone and more when you hover a friend.", build = BuildFriendTipsPage },
    { group = "QUESTS & WORLD" },
    { key = "weekly", label = "Weekly & rep", icon = "Interface\\Icons\\INV_Misc_Bag_10", module = "WeeklyReminder",
        sub = "Pix Xizzix's weekly, the Winterspring daily and rep quests: on screen, in tooltips and the quest log.", build = BuildWeeklyPage },
    { key = "pvp", label = "PvP weeklies", icon = "Interface\\Icons\\INV_BannerPVP_02", module = "PvPWeekly",
        sub = "Field of Honor quests and your rank next to the Honor tab (H).", build = BuildPvPPage },
    { key = "find", label = "Find", icon = "Interface\\GossipFrame\\VendorGossipIcon", module = "Find",
        sub = "The nearest vendor of an item, as a map pin.", build = BuildFindPage },
    { key = "towns", label = "Town map", icon = "Interface\\Icons\\INV_Misc_Map_01", module = "TownExtras",
        sub = "Missing mailboxes, auction houses, banks and trainers on Naowh's town map.", build = BuildTownsPage },
    { key = "keys", label = "Keys", icon = "Interface\\Icons\\INV_Misc_Key_03", module = "Keys",
        sub = "Interact key and ping wheel, on any key you like.", build = BuildKeysPage },
    { key = "talents", label = "Talent plan", icon = "Interface\\Icons\\Ability_Marksmanship", module = "TalentPlan",
        sub = "Ready specs in the Talents window (N): points staged, you click Apply Changes.", build = BuildTalentPlanPage },
    { key = "mountgear", label = "Mount gear", icon = "Interface\\Icons\\Ability_Mount_RidingHorse", module = "MountGear",
        sub = "Riding items on when you mount, your own back when you get off.", build = BuildMountGearPage },
    { group = "GATHERING" },
    { key = "sparkle", label = "Sparkle", icon = "Interface\\Icons\\INV_Misc_Gem_Pearl_04", module = "Sparkle",
        sub = "A big glow on the ore, herb, chest or quest object in front of you.", build = BuildSparklePage },
    { key = "angler", label = "Fishing", icon = "Interface\\Icons\\Trade_Fishing", module = "Angler",
        sub = "Settings for the fishing bar (it opens with a fishing pole).", build = BuildAnglerPage },
    { group = "GOLD & AUCTION HOUSE" },
    { key = "vendor", label = "Vendor coin", icon = "Interface\\Icons\\INV_Misc_Coin_04", module = "VendorCoin", extra = { "AHBridge" },
        sub = "Red coin on items the vendor pays more for than the AH.", build = BuildVendorPage },
    { key = "stockpile", label = "Stockpile", icon = "Interface\\Icons\\INV_Crate_04", module = "VendorCoin",
        sub = "Keep raid materials for later, see cheap prices, snipe them.", build = BuildStockpilePage },
    { key = "sniper", label = "Sniper", icon = "Interface\\Icons\\INV_Weapon_Rifle_01", module = "Sniper",
        sub = "Bait at the AH: watch up to 5 items, buy the cheap stack with one click.", build = BuildSniperPage },
    { key = "shop", label = "Shopping lists", icon = "Interface\\Icons\\INV_Potion_51",
        sub = "Potions and paladin gear for your level, searched by Auctionator.", build = BuildShopPage },
    { key = "mail", label = "Mail", icon = "Interface\\Icons\\INV_Letter_15", module = "MailHelper",
        sub = "Your other character as recipient, a subject on every mail.", build = BuildMailPage },
    { group = "LOOK & QUIET" },
    { key = "graphics", label = "Graphics", icon = "Interface\\Icons\\INV_Misc_Spyglass_03", module = "Graphics",
        sub = "Fuller grass, sharper picture, gamma; lower values in capitals; FPS and addon measuring.", build = BuildGraphicsPage },
    { key = "weather", label = "Weather", icon = "Interface\\Icons\\Spell_Nature_Cyclone", module = "Weather",
        sub = "One click: storms low. Next click: your old weather back.", build = BuildWeatherPage },
    { key = "quiet", label = "Login quiet", icon = "Interface\\Icons\\Spell_Holy_Silence", module = "LoginQuiet",
        sub = "No addon spam in the chat after login or /reload.", build = BuildQuietPage },
    { key = "bgquiet", label = "BG quiet", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", module = "BGQuiet",
        sub = "Battlegrounds without error sounds and chat spam.", build = BuildBGQuietPage },
    { group = "OTHER ADDONS" },
    { key = "naowh", label = "Naowh tweaks", icon = "Interface\\Icons\\INV_Scroll_03", module = "NaowhTweaks", extra = { "NaowhProfiles" },
        sub = "Small changes to Naowh Forever, without touching its files.", build = BuildNaowhPage },
    { key = "merge", label = "Update merge", icon = "Interface\\Icons\\INV_Scroll_05", module = "UpdateMerge",
        sub = "After a Naowh update: your own settings, MINE or NEW. The rest takes NEW.", build = BuildMergePage },
    { key = "fixes", label = "Addon fixes", icon = "Interface\\Icons\\INV_Misc_Wrench_01", module = "AddonFixes",
        sub = "Other addons' errors and quirks fixed at the source, without touching their files.", build = BuildFixesPage },
}

local hub, current
local tabButtons, pages = {}, {}
local parentOf, lastSub = {}, {}   -- page key -> sidebar key, sidebar key -> last page

local function IsStopped(module)
    return module and (not root[module] or (root.Stopped and root.Stopped(module))) or false
end

-- a module switched off (now, or from the next reload on) greys its entry:
-- black-and-white icon, dim label, a small "off". Entries with sub pages only
-- when all of their modules are off.
local function ModuleOff(module)
    return module ~= nil and (root.IsOff(module) or IsStopped(module))
end

local function TabOff(tab)
    if ModuleOff(tab.module) then return true end
    if not tab.subs then return false end
    local any = false
    for _, spec in ipairs(tab.subs) do
        if spec.module then any = true; if not ModuleOff(spec.module) then return false end end
    end
    return any and not tab.module
end
root.TabOff = TabOff

function root.RefreshSideStates()
    for _, b in pairs(tabButtons) do
        local off = b.tab and TabOff(b.tab) or false
        b.icon:SetDesaturated(off)
        b.icon:SetAlpha(off and 0.35 or (b.marker:IsShown() and 1 or 0.85))
        b.label:SetAlpha(off and 0.45 or 1)
        b.off:SetShown(off)
    end
end

-- pages are built the first time they are opened (search builds them all)
local lazy = {}   -- [key] = function that builds the page
local function Known(key) return pages[key] ~= nil or lazy[key] ~= nil end
local function Build(key)
    local make = lazy[key]
    if make then lazy[key] = nil; make() end
end
local function BuildAll()
    for key in pairs(lazy) do Build(key) end
end
root.HubBuildAll = BuildAll

local function SelectTab(key)
    if not Known(key) then
        key = lastSub[key] or key
        if not Known(key) then
            for _, tab in ipairs(TABS) do
                if tab.key == key and tab.subs then key = tab.subs[1].key end
            end
        end
        if not Known(key) then key = "home" end
    end
    Build(key)
    current = key
    local parent = parentOf[key]
    lastSub[parent] = key
    for tabKey, b in pairs(tabButtons) do
        local on = tabKey == parent
        b.marker:SetShown(on)
        b.fill:SetShown(on)
        b.label:SetTextColor(1, 1, 1, on and 1 or 0.7)
        local off = b.tab and TabOff(b.tab) or false
        b.icon:SetDesaturated(off)
        b.icon:SetAlpha(off and 0.35 or (on and 1 or 0.85))
    end
    for pageKey, page in pairs(pages) do page:SetShown(pageKey == key) end
    if hub and hub.crumb then
        local page = pages[key]
        hub.crumb:SetText(page and page.crumb or "")
    end
end

-- sub pages: a tab row of its own under the header, accent line under the open one
local function SubStrip(page, tab, ownKey)
    local last
    for _, sub in ipairs(tab.subs) do
        local b = CreateFrame("Button", nil, page)
        b:SetHeight(30)
        local label = Text(b, 13)
        label:SetPoint("CENTER", 0, 1)
        label:SetText(sub.label)
        b.label = label
        b:SetWidth(math.max(80, label:GetStringWidth() + 28))
        if last then b:SetPoint("LEFT", last, "RIGHT", 2, 0) else b:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, page.tabsY) end
        last = b
        local fill = Fill(b, { 1, 1, 1, 0.04 })
        fill:SetAllPoints()
        local line = Fill(b, { ACCENT[1], ACCENT[2], ACCENT[3], 1 }, "ARTWORK")
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(2)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.05)
        local on = sub.key == ownKey
        local stopped = IsStopped(sub.module or tab.module)
        line:SetShown(on)
        if on then fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.14) end
        label:SetTextColor(1, 1, 1, on and 1 or (stopped and 0.35 or 0.65))
        b:SetScript("OnClick", function() SelectTab(sub.key) end)
    end
end

local MODULE_BY_KEY
local function HeaderSwitch(page, module)
    if not MODULE_BY_KEY then
        MODULE_BY_KEY = {}
        for _, m in ipairs(root.MODULES or {}) do MODULE_BY_KEY[m.key] = m end
    end
    if not (module and MODULE_BY_KEY[module]) then return end
    local state = Text(page, 11, T.muted)
    local sw = Toggle(page, function() return not root.IsOff(module) end, function(v)
        SetModulePending(module, v)
    end)
    -- right end of the title line, never in the way of a long title
    sw:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -24)
    state:SetPoint("RIGHT", sw, "LEFT", -10, 0)
    state:SetJustifyH("RIGHT")
    local function paint()
        sw.Refresh()
        local on = not root.IsOff(module)
        local live = not IsStopped(module)
        if on ~= live then
            state:SetText("|cffffcc00" .. (on and "on after reload" or "off after reload") .. "|r")
        else
            state:SetText(on and "on" or "off")
        end
    end
    local click = sw:GetScript("OnClick")
    sw:SetScript("OnClick", function(...) click(...); paint() end)
    page.refreshers[#page.refreshers + 1] = paint
    paint()
end

local function BuildPage(content, tab, spec, parentKey)
    local page = NewPage(content, tab.label, spec.sub, tab.subs ~= nil)
    pages[spec.key] = page
    parentOf[spec.key] = parentKey
    page.key = spec.key
    page.path = tab.subs and (tab.label .. "  ›  " .. spec.label) or tab.label
    page.crumb = tab.groupName and (tab.groupName:sub(1, 1) .. tab.groupName:sub(2):lower() .. "  /  " .. page.path:gsub("  ›  ", "  /  ")) or ""
    local module = spec.module or tab.module
    HeaderSwitch(page, module)
    if IsStopped(module) then
        Note(page, "This module is off. Switch it on next to the title, then reload.")
        page:Finish()
    else
        local ok, err = pcall(spec.build, page)
        if not ok then
            Note(page, "|cffff6666This page failed to build:|r " .. tostring(err))
            page:Finish()
        end
    end
    if tab.subs then SubStrip(page, tab, spec.key) end
end

local function BuildHub()
    local f = CreateFrame("Frame", "MirogaUtilitiesPanel", UIParent, "BackdropTemplate")
    f:SetSize(WINDOW_W, WINDOW_H)
    -- where you left it, and its size (Ctrl + mouse wheel), across reloads.
    -- Without a saved size it fits the screen.
    local pos = root.DB("MirogaUtilitiesDB", "hub")
    local function Fitted(v) -- never bigger than the screen
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        if type(sw) == "number" and type(sh) == "number" and sw > 40 and sh > 40 then
            v = math.min(v, (sw - 40) / WINDOW_W, (sh - 40) / WINDOW_H)
        end
        return v
    end
    local function Resize(v)
        pos.scale = Fitted(math.max(0.6, math.min(1.4, v)))
        f:SetScale(pos.scale)
    end
    f:SetScale(Fitted(type(pos.scale) == "number" and pos.scale or 1))
    if pos.point then f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y) else f:SetPoint("CENTER") end
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        pos.point, pos.relPoint, pos.x, pos.y = point, relPoint, x, y
    end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, delta)
        if not IsControlKeyDown() then return end
        Resize(self:GetScale() + delta * 0.05)
        if self.sizeSlider then self.sizeSlider.Refresh() end
    end)
    Skin(f, 1)   -- fully opaque: nothing of the game shows through the pages
    tinsert(UISpecialFrames, "MirogaUtilitiesPanel")

    -- top bar over the whole width: brand on the sidebar's color, then where you are
    local top = CreateFrame("Frame", nil, f)
    f.top = top
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(TOP_H)
    local RAIL = { 0.072, 0.078, 0.084 }
    local brandBg = Fill(top, RAIL)
    brandBg:SetPoint("TOPLEFT")
    brandBg:SetPoint("BOTTOMLEFT")
    brandBg:SetWidth(SIDEBAR_W)
    local strip = Fill(top, { ACCENT[1], ACCENT[2], ACCENT[3], 0.05 })
    strip:SetPoint("TOPLEFT", SIDEBAR_W, 0)
    strip:SetPoint("BOTTOMRIGHT")
    local topLine = Fill(top, T.line, "ARTWORK")
    topLine:SetPoint("BOTTOMLEFT")
    topLine:SetPoint("BOTTOMRIGHT")
    topLine:SetHeight(1)

    local logo = top:CreateTexture(nil, "ARTWORK")
    logo:SetSize(30, 30)
    logo:SetPoint("LEFT", 16, 0)
    logo:SetTexture("Interface\\Icons\\Ability_Druid_CatForm")
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local brand = Text(top, 16)
    brand:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -1)
    brand:SetText("|cff" .. ACCENT_HEX .. "Miroga|r Utilities")
    local version = Text(top, 11, T.muted)
    version:SetPoint("TOPLEFT", brand, "BOTTOMLEFT", 0, -3)
    version:SetText("v" .. (C_AddOns.GetAddOnMetadata("MirogaUtilities", "Version") or "?"))

    local crumb = Text(top, 13, { 1, 1, 1, 0.75 })
    crumb:SetPoint("LEFT", SIDEBAR_W + PAD, 0)
    crumb:SetWordWrap(false)
    f.crumb = crumb

    local close = CloseX(f, function() f:Hide() end)
    close:SetPoint("RIGHT", top, "RIGHT", -12, 0)

    -- module switches changed this session: one button up here, nothing covers the page
    local reloadButton = FlatButton(top, "Reload to apply", 150, function() ReloadUI() end, true)
    reloadButton:SetPoint("RIGHT", close, "LEFT", -14, 0)
    reloadButton:Hide()
    local reloadText = Text(top, 12, { 1, 0.8, 0 })
    reloadText:SetPoint("RIGHT", reloadButton, "LEFT", -12, 0)
    reloadText:SetText("Module switches changed")
    reloadText:Hide()
    -- search sits left of the reload note while one shows, else next to the close X
    function f.placeSearch()
        local box = f.search
        if not box then return end
        local on = reloadButton:IsShown()
        box:ClearAllPoints()
        box:SetPoint("RIGHT", on and reloadText or close, "LEFT", on and -16 or -14, 0)
        crumb:SetPoint("RIGHT", box, "LEFT", -16, 0)
    end
    function root.UpdateReloadBar()
        local on = next(pending) ~= nil
        reloadButton:SetShown(on)
        reloadText:SetShown(on)
        f.placeSearch()
        if current and pages[current] then pages[current]:Refresh() end
    end

    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDEBAR_W)
    Fill(side, RAIL):SetAllPoints()
    local sideLine = Fill(f, T.line, "ARTWORK")
    sideLine:SetPoint("TOPLEFT", SIDEBAR_W + 1, -1)
    sideLine:SetPoint("BOTTOMLEFT", SIDEBAR_W + 1, 1)
    sideLine:SetWidth(1)

    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", top, "BOTTOMLEFT", SIDEBAR_W + 1, 0)
    content:SetPoint("BOTTOMRIGHT", -1, 1)

    -- search: results page plus the box at the top of the sidebar
    local results = NewPage(content, "Search", "Settings that match. Click one to go there.")
    pages.search, parentOf.search = results, "search"
    local resultRows, lastPage = {}, "home"
    local function ShowResult(rec)
        SelectTab(rec.page.key)
        local scroll = rec.page.scroll
        local maxScroll = math.max(0, rec.page.body:GetHeight() - scroll:GetHeight())
        scroll:SetVerticalScroll(math.max(0, math.min(maxScroll, -rec.y - 60)))
        local flash = rec.row.flash
        if not flash then
            flash = Fill(rec.row, { ACCENT[1], ACCENT[2], ACCENT[3], 0.22 }, "BORDER")
            flash:SetAllPoints()
            rec.row.flash = flash
        end
        flash:Show()
        C_Timer.After(1.5, function() flash:Hide() end)
    end
    local function RunSearch(text)
        text = strlower(strtrim(text or ""))
        if #text < 2 then
            if current == "search" then SelectTab(lastPage) end
            return
        end
        BuildAll()   -- the index fills while pages build
        if current ~= "search" then lastPage = current or "home" end
        local found = {}
        for _, rec in ipairs(SEARCH) do
            local hay = strlower((rec.label or "") .. " " .. (rec.desc or "") .. " " .. (rec.section or "") .. " " .. (rec.page.path or ""))
            if hay:find(text, 1, true) then found[#found + 1] = rec end
            if #found >= 40 then break end
        end
        for i = 1, math.max(#found, #resultRows) do
            local rec, b = found[i], resultRows[i]
            if rec and not b then
                b = CreateFrame("Button", nil, results.body)
                b:SetPoint("TOPLEFT", PAD, -12 - (i - 1) * 46)
                b:SetPoint("TOPRIGHT", -PAD, -12 - (i - 1) * 46)
                b:SetHeight(44)
                b.bg = Fill(b, { 0, 0, 0, i % 2 == 1 and 0.12 or 0.22 })
                b.bg:SetAllPoints()
                local hl = b:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.12)
                b.label = Text(b, 13)
                b.label:SetPoint("TOPLEFT", 12, -8)
                b.path = Text(b, 11, T.muted)
                b.path:SetPoint("TOPLEFT", b.label, "BOTTOMLEFT", 0, -4)
                b.path:SetPoint("RIGHT", -12, 0)
                b.path:SetWordWrap(false)
                b:SetScript("OnClick", function(self) if self.rec then ShowResult(self.rec) end end)
                resultRows[i] = b
            end
            if b then
                b.rec = rec
                b:SetShown(rec ~= nil)
                if rec then
                    b.label:SetText(rec.label)
                    b.path:SetText("|cff" .. ACCENT_HEX .. rec.page.path .. "|r" .. (rec.section and ("  ›  " .. rec.section) or ""))
                end
            end
        end
        results.y = -12 - #found * 46
        if not results.empty then
            results.empty = Text(results.body, 12, T.muted)
            results.empty:SetPoint("TOPLEFT", PAD + 2, -16)
            results.empty:SetText("Nothing found.")
        end
        results.empty:SetShown(#found == 0)
        results:Finish()
        SelectTab("search")
    end
    local search = Input(f.top, 200, "Search settings", nil, RunSearch)
    f.search = search
    f.placeSearch()

    -- the entry list scrolls when the window is short (it never runs into anything)
    local navScroll = CreateFrame("ScrollFrame", nil, side)
    navScroll:SetPoint("TOPLEFT", 0, -6)
    navScroll:SetPoint("BOTTOMRIGHT", 0, 30)
    local nav = CreateFrame("Frame", nil, navScroll)
    nav:SetSize(SIDEBAR_W, 10)
    navScroll:SetScrollChild(nav)
    navScroll:EnableMouseWheel(true)
    navScroll:SetScript("OnMouseWheel", function(self, delta)
        if IsControlKeyDown() then return f:GetScript("OnMouseWheel")(f, delta) end
        local maxScroll = math.max(0, nav:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 40)))
    end)

    local y = -4
    local groupName
    for _, tab in ipairs(TABS) do
        if tab.group then
            groupName = tab.group
            y = y - 7
            local g = Text(nav, 10, { ACCENT[1], ACCENT[2], ACCENT[3], 0.75 })
            g:SetPoint("TOPLEFT", 20, y)
            g:SetText(tab.group)
            y = y - 14
        else
            local b = CreateFrame("Button", nil, nav)
            b:SetPoint("TOPLEFT", 8, y)
            b:SetPoint("TOPRIGHT", -8, y)
            b:SetHeight(23)
            y = y - 24
            b.fill = Fill(b, { ACCENT[1], ACCENT[2], ACCENT[3], 0.16 })
            b.fill:SetAllPoints()
            b.marker = Fill(b, { ACCENT[1], ACCENT[2], ACCENT[3], 1 }, "ARTWORK")
            b.marker:SetPoint("TOPLEFT")
            b.marker:SetPoint("BOTTOMLEFT")
            b.marker:SetWidth(3)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.04)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(17, 17)
            b.icon:SetPoint("LEFT", 14, 0)
            b.icon:SetTexture(tab.icon)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.label = Text(b, 14)
            b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
            b.label:SetText(tab.label)
            tabButtons[tab.key] = b

            b.off = Text(b, 11, T.muted)
            b.off:SetPoint("RIGHT", -8, 0)
            b.off:SetText("off")
            b.label:SetPoint("RIGHT", b.off, "LEFT", -4, 0)
            b.label:SetWordWrap(false)
            b.tab = tab
            tab.groupName = groupName
            for _, spec in ipairs(tab.subs or { tab }) do
                parentOf[spec.key] = tab.key
                lazy[spec.key] = function() BuildPage(content, tab, spec, tab.key) end
            end
            b:SetScript("OnClick", function() SelectTab(tab.key) end)
        end
    end

    nav:SetHeight(-y + 8)
    root.RefreshSideStates()

    local footLine = Fill(side, T.line, "ARTWORK")
    footLine:SetPoint("BOTTOMLEFT", 0, 30)
    footLine:SetPoint("BOTTOMRIGHT", 0, 30)
    footLine:SetHeight(1)
    -- window size (EUI's Window Scale), also Ctrl + mouse wheel
    local sizeLabel = Text(side, 11, T.muted)
    sizeLabel:SetPoint("BOTTOMLEFT", 16, 10)
    sizeLabel:SetText("Size")
    local size = FlatSlider(side, 110, 0.6, 1.4, 0.05, function() return f:GetScale() end, function(v)
        Resize(v)
    end, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
    size:SetPoint("LEFT", sizeLabel, "RIGHT", 10, 0)
    size:SetScript("OnMouseWheel", nil)   -- the wheel scrolls the list, a slip should not resize
    size.Refresh()
    f.sizeSlider = size
    return f
end

local function OpenHub(key)
    hub = hub or BuildHub()
    SelectTab(key or current or "home")
    hub:Show()
end
root.OpenHub = OpenHub

function root.ToggleHub()
    if hub and hub:IsShown() then hub:Hide() else OpenHub() end
end

function MirogaUtilities_OnCompartmentClick()
    root.ToggleHub()
end

if root.FlagPlates then
    local fp = root.FlagPlates
    -- list changes (add, remove, stats) refresh the open players page
    fp.RefreshUI = function()
        local page = pages.players
        if page and page:IsVisible() and page.RefreshList then page.RefreshList() end
    end
end

-- a scan, a measured deposit or a hold change updates the open pages
local function RefreshShopPages()
    for _, key in ipairs({ "vendor", "stockpile" }) do
        local page = pages[key]
        if page and page:IsVisible() then page:Refresh() end
    end
end
if root.VendorCoin then root.VendorCoin.OnChange = RefreshShopPages end
if root.Stockpile then root.Stockpile.OnChange = RefreshShopPages end

-- a key press updates the open weather page
if root.Weather then
    root.Weather.OnChange = function()
        local page = pages.weather
        if page and page:IsVisible() then page:Refresh() end
    end
end

if root.Graphics then
    root.Graphics.OnChange = function()
        local page = pages.graphics
        if page and page:IsVisible() then page:Refresh() end
    end
end

-- Esc > Options > AddOns: one entry that opens this window
if Settings and Settings.RegisterCanvasLayoutCategory then
    local stub = CreateFrame("Frame")
    local title = Text(stub, 20)
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cff" .. ACCENT_HEX .. "Miroga|r Utilities")
    local note = Text(stub, 12, T.muted)
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    note:SetText("All settings live in one window: /mu")
    local open = FlatButton(stub, "Open Miroga Utilities", 180, function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        OpenHub()
    end, true)
    open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -16)
    local category = Settings.RegisterCanvasLayoutCategory(stub, "Miroga Utilities")
    Settings.RegisterAddOnCategory(category)
end
