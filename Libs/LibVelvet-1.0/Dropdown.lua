-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local lib = LibStub("LibVelvet-1.0")
if not lib.loading then return end

local T = lib.T
local ROW_H, MAX_ROWS, MAX_W, PAD, GUTTER, HEAR_W, OFF_ALPHA = 20, 12, 320, 4, 14, 20, 0.45
local list

local function Entries(drop)
    local options = drop.options
    return type(options) == "function" and options() or options
end

local function IndexOf(entries, value)
    for i, entry in ipairs(entries) do
        if not entry.header and entry.value == value then return i end
    end
end

local function Paint(drop)
    drop.label:SetText(drop.text or drop.placeholder or "")
    drop.label:SetTextColor(unpack(drop.text and T.text or T.muted))
end

local function Refresh(drop, entries)
    local at = drop.touched and IndexOf(entries, drop.value)
    if at then drop.text = entries[at].text end
    Paint(drop)
    return at
end

local function Close()
    if not list or not list.owner then return end
    lib.openDropdown = nil
    list.owner:SetBackdropBorderColor(unpack(T.control))
    list.owner, list.entries = nil, nil
    list:Hide()
    list:UnregisterAllEvents()
    if list.keyboard and not InCombatLockdown() then
        list.keyboard = nil
        list:EnableKeyboard(false)
    end
end

function lib.CloseDropdown(within)
    local open = lib.openDropdown
    if not open then return end
    local frame = open.owner
    while within and frame and frame ~= within do frame = frame:GetParent() end
    if frame then open.Close() end
end

local function Select(drop, value, text)
    if not text then
        local entries = Entries(drop)
        local at = IndexOf(entries, value)
        text = at and entries[at].text
    end
    drop.touched, drop.value, drop.text, drop.picked = true, value, text, nil
    Paint(drop)
end

local function Pick(row)
    local drop, entry = list.owner, row.entry
    local touched, value, text = drop.touched, drop.value, drop.text
    Close()
    drop:Select(entry.value, entry.text)
    drop.picked = entry
    if drop.onSelect and drop.onSelect(entry.value) == false and drop.picked == entry then
        drop.touched, drop.value, drop.text = touched, value, text
        Refresh(drop, Entries(drop))
    end
end

local function PaintRows()
    local drop, entries, count = list.owner, list.entries, list.count
    local right = (#entries > count and GUTTER or 0) + 1
    for i, row in ipairs(list.rows) do
        local entry = i <= count and entries[list.offset + i]
        row:SetShown(entry and true or false)
        if entry then
            local chosen = not entry.header and drop.touched and entry.value == drop.value
            local hear = not entry.header and drop.onPreview ~= nil
            row.entry = entry
            row:SetEnabled(not entry.header)
            row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -right, -PAD - (i - 1) * ROW_H)
            row.fill:SetShown(chosen or false)
            row.label:SetText(entry.text)
            row.label:SetTextColor(unpack(entry.header and T.title or chosen and T.selLabel or T.text))
            row.label:SetPoint("LEFT", list.headers and not entry.header and 16 or 8, 0)
            row.label:SetPoint("RIGHT", hear and -(HEAR_W + 4) or -6, 0)
            row.hear:SetShown(hear)
        end
    end
end

local function ScrollTo(offset)
    list.offset = math.max(0, math.min(#list.entries - list.count, math.floor(offset + 0.5)))
    PaintRows()
end

local function TipWhenCut(button)
    button:SetScript("OnEnter", function(self)
        if not self.label:IsTruncated() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.label:GetText(), 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Row(i)
    local row = CreateFrame("Button", nil, list)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", list, "TOPLEFT", 1, -PAD - (i - 1) * ROW_H)
    row.fill = row:CreateTexture(nil, "BACKGROUND")
    row.fill:SetAllPoints()
    row.fill:SetColorTexture(unpack(T.selected))
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(T.hover))
    row:SetHighlightTexture(hover)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row:SetScript("OnClick", Pick)
    TipWhenCut(row)
    row.hear = CreateFrame("Button", nil, row)
    row.hear:SetSize(HEAR_W, ROW_H)
    row.hear:SetPoint("RIGHT", -2, 0)
    local icon = row.hear:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetAtlas("chatframe-button-icon-speaker-on")
    icon:SetDesaturated(true)
    icon:SetVertexColor(unpack(T.muted))
    row.hear:SetScript("OnEnter", function() icon:SetVertexColor(unpack(T.title)) end)
    row.hear:SetScript("OnLeave", function() icon:SetVertexColor(unpack(T.muted)) end)
    row.hear:SetScript("OnClick", function() list.owner.onPreview(row.entry.value) end)
    return row
end

local function Build()
    list = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    list:Hide()
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetToplevel(true)
    list:SetClampedToScreen(true)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:SetBackdrop(lib.FLAT)
    list:SetBackdropColor(unpack(T.segfill))
    list:SetBackdropBorderColor(unpack(T.control))
    list.measure = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    list.measure:Hide()
    list.bar = lib.ScrollBar(list, ScrollTo)
    list.bar:SetPoint("TOPRIGHT", -1, -PAD)
    list.rows = {}
    for i = 1, MAX_ROWS do list.rows[i] = Row(i) end
    list:SetScript("OnMouseWheel", function(_, delta)
        ScrollTo(list.offset - delta * 3)
        list.bar:Setup(list.count, #list.entries, list.offset)
    end)
    list:SetScript("OnEvent", function(_, event)
        if event == "GLOBAL_MOUSE_DOWN" and (list:IsMouseOver() or list.owner:IsMouseOver()) then return end
        Close()
    end)
    list:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then Close() end
    end)
end

local function Room(drop, wanted)
    local ratio = UIParent:GetEffectiveScale() / drop:GetEffectiveScale()
    local function fit(space) return math.min(wanted, math.floor((space - 2 * PAD - 2) / ROW_H)) end
    local below = fit(drop:GetBottom() - UIParent:GetBottom() * ratio)
    local above = fit(UIParent:GetTop() * ratio - drop:GetTop())
    if below >= above then return below, false end
    return above, true
end

local function Open(drop)
    local entries = Entries(drop)
    local width, pickable, headers = drop:GetWidth(), false, false
    if not list then Build() end
    for _, entry in ipairs(entries) do
        if entry.header then headers = true else pickable = true end
        list.measure:SetText(entry.text)
        width = math.max(width, math.min(MAX_W, list.measure:GetStringWidth() + 24 + HEAR_W + GUTTER))
    end
    local count, above = Room(drop, math.min(#entries, MAX_ROWS))
    if not pickable or count < 1 then return end
    list.owner, list.entries, list.count, list.headers = drop, entries, count, headers
    lib.openDropdown = { owner = drop, Close = Close }
    list:SetScale(drop:GetEffectiveScale() / UIParent:GetEffectiveScale())
    list:SetSize(width, count * ROW_H + 2 * PAD)
    list:ClearAllPoints()
    if above then
        list:SetPoint("BOTTOMLEFT", drop, "TOPLEFT", 0, 2)
    else
        list:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -2)
    end
    ScrollTo((Refresh(drop, entries) or 1) - count / 2)
    list.bar:SetHeight(count * ROW_H)
    list.bar:Setup(count, #entries, list.offset)
    drop:SetBackdropBorderColor(unpack(T.underline))
    list:RegisterEvent("GLOBAL_MOUSE_DOWN")
    list:RegisterEvent("PLAYER_REGEN_DISABLED")
    if not InCombatLockdown() then
        list.keyboard = true
        list:SetPropagateKeyboardInput(true)
        list:EnableKeyboard(true)
    end
    list:Show()
    list:Raise()
end

local function SetOptions(drop, options)
    if list and list.owner == drop then Close() end
    drop.options = options
    local picked = drop.picked
    if drop.touched then drop:Select(drop.value) end
    drop.picked = picked
end

local function SetPlaceholder(drop, text)
    drop.placeholder = text
    Paint(drop)
end

function lib.Dropdown(parent, options, width, height, onSelect)
    local drop = CreateFrame("Button", nil, parent, "BackdropTemplate")
    drop:SetSize(width, height or 22)
    drop:SetBackdrop(lib.FLAT)
    drop:SetBackdropColor(unpack(T.well))
    drop:SetBackdropBorderColor(unpack(T.control))
    drop.options, drop.onSelect = options, onSelect
    drop.Select, drop.SetOptions, drop.SetPlaceholder = Select, SetOptions, SetPlaceholder
    drop.label = drop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    drop.label:SetPoint("LEFT", 8, 0)
    drop.label:SetPoint("RIGHT", -22, 0)
    drop.label:SetJustifyH("LEFT")
    drop.label:SetWordWrap(false)
    for i = 0, 3 do
        local line = drop:CreateTexture(nil, "OVERLAY")
        line:SetSize(7 - 2 * i, 1)
        line:SetPoint("TOP", drop, "RIGHT", -12, 2 - i)
        line:SetColorTexture(unpack(T.title))
    end
    local hover = drop:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(T.hover))
    drop:SetHighlightTexture(hover)
    TipWhenCut(drop)
    drop:SetScript("OnClick", function(self)
        local open = list and list.owner == self
        lib.CloseDropdown()
        if not open then Open(self) end
    end)
    drop:SetScript("OnHide", function(self)
        if list and list.owner == self then Close() end
    end)
    local setEnabled = drop.SetEnabled
    function drop:SetEnabled(on)
        if not on and list and list.owner == self then Close() end
        setEnabled(self, on)
        self:SetAlpha(on and 1 or OFF_ALPHA)
    end
    function drop:Enable() self:SetEnabled(true) end
    function drop:Disable() self:SetEnabled(false) end
    Paint(drop)
    return drop
end
