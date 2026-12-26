-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local lib = LibStub("LibVelvet-1.0")
if not lib.loading then return end

local T = lib.T
local GUTTER, BAR_W, MIN_THUMB, WHEEL = 14, 6, 24, 40

local function Place(bar, offset)
    bar.offset = math.max(0, math.min(bar.range, offset))
    bar.thumbTop = bar.range > 0 and (bar:GetHeight() - bar.thumb:GetHeight()) * bar.offset / bar.range or 0
    bar.thumb:SetPoint("TOP", 0, -bar.thumbTop)
end

local function Setup(bar, visible, total, offset)
    local track = bar:GetHeight()
    bar.range = math.max(total - visible, 0)
    bar.thumb:SetHeight(math.min(track, math.max(MIN_THUMB, total > 0 and track * visible / total or track)))
    Place(bar, offset)
    bar:SetShown(bar.range > 0.5)
end

local function CursorFromTop(bar)
    local _, y = GetCursorPosition()
    return bar:GetTop() - y / bar:GetEffectiveScale()
end

local function Drag(bar)
    local room, old = bar:GetHeight() - bar.thumb:GetHeight(), bar.offset
    if room <= 0 then return end
    Place(bar, (CursorFromTop(bar) - bar.grab) / room * bar.range)
    if bar.offset ~= old then bar.onScroll(bar.offset) end
end

local function Grab(bar, button)
    if button ~= "LeftButton" then return end
    local height = bar.thumb:GetHeight()
    local grab = CursorFromTop(bar) - bar.thumbTop
    bar.grab = grab >= 0 and grab <= height and grab or height / 2
    bar:SetScript("OnUpdate", Drag)
    Drag(bar)
end

local function Release(bar) bar:SetScript("OnUpdate", nil) end

-- Not a Slider: measured on 12.2, its thumb is not drawn on first show and at a UI scale other than 1 a long thumb drags backwards.
function lib.ScrollBar(parent, onScroll)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetWidth(GUTTER)
    bar:EnableMouse(true)
    bar.track = bar:CreateTexture(nil, "BACKGROUND")
    bar.track:SetPoint("TOP")
    bar.track:SetPoint("BOTTOM")
    bar.track:SetWidth(BAR_W)
    bar.track:SetColorTexture(unpack(T.track))
    bar.thumb = bar:CreateTexture(nil, "OVERLAY")
    bar.thumb:SetSize(BAR_W, MIN_THUMB)
    bar.thumb:SetColorTexture(unpack(T.scrollThumb))
    bar.range, bar.offset, bar.thumbTop = 0, 0, 0
    bar.onScroll, bar.Setup = onScroll, Setup
    bar:SetScript("OnMouseDown", Grab)
    bar:SetScript("OnMouseUp", Release)
    bar:SetScript("OnHide", Release)
    bar:Hide()
    return bar
end

local function Sync(scroll)
    local visible = scroll:GetHeight()
    scroll.bar:Setup(visible, visible + scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll())
end

local function Wheel(scroll, delta)
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() - delta * WHEEL)))
end

function lib.ScrollFrame(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll.bar = lib.ScrollBar(scroll, function(offset) scroll:SetVerticalScroll(offset) end)
    scroll.bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT")
    scroll.bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT")
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Wheel)
    scroll.bar:EnableMouseWheel(true)
    scroll.bar:SetScript("OnMouseWheel", function(_, delta) Wheel(scroll, delta) end)
    scroll:SetScript("OnScrollRangeChanged", function(self)
        local range = self:GetVerticalScrollRange()
        if self:GetVerticalScroll() > range + 0.01 then self:SetVerticalScroll(range) end
        Sync(self)
    end)
    scroll:SetScript("OnVerticalScroll", function(self)
        lib.CloseDropdown(self)
        Sync(self)
    end)
    local watch = CreateFrame("Frame", nil, scroll)
    watch:SetAllPoints()
    watch:SetScript("OnSizeChanged", function() Sync(scroll) end)
    return scroll
end
