-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)

local UI = LibStub("LibVelvet-1.0")

local function ConfirmOn() return Addon.db.profile.confirm.enabled end

-- Shown once after an update, never on a new install. Raise `id` for each new message.
local NEWS = {
    id = 1,
    pages = {
        {
            title = L["Ask before sending"],
            note = L["News confirm"],
            page = "general",
            get = ConfirmOn,
            set = function(on) Addon:SetConfirmEnabled(on) end,
        },
        {
            title = L["News pins title"],
            note = L["News pins"],
            page = "greetingsSelf",
            needs = ConfirmOn,
            needsText = L["News pins needs confirm"],
        },
    },
}

local WIDTH, PAD, GAP, BUTTON_H, CHECK_H, ICON_SIZE = 480, 12, 8, 22, 18, 32
local DELAY = 2

local frame

local function NewText(parent, font, color)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH("LEFT")
    text:SetTextColor(unpack(color))
    return text
end

local function BuildPage(f, page, top)
    local T = UI.T
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", PAD, -top)
    p:SetPoint("RIGHT", -PAD, 0)

    local head = NewText(p, "GameFontNormal", T.title)
    head:SetPoint("TOPLEFT")
    head:SetText(page.title)

    local note = NewText(p, "GameFontHighlight", T.text)
    note:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -GAP)
    note:SetWidth(WIDTH - 2 * PAD)
    note:SetSpacing(3)
    note:SetText(page.note)
    local height = head:GetStringHeight() + GAP + note:GetStringHeight()

    if page.set then
        p.check = UI.Checkbox(p, CHECK_H)
        p.check:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -PAD)
        local label = NewText(p.check, "GameFontHighlight", T.text)
        label:SetPoint("LEFT", p.check, "RIGHT", GAP, 0)
        label:SetText(L["Enable"])
        p.check:SetHitRectInsets(-2, -label:GetStringWidth() - GAP - 2, -3, -3)
        p.check:SetScript("OnClick", function(self) page.set(self:GetChecked() and true or false) end)
        height = height + PAD + CHECK_H
    end
    if page.needs then
        p.needs = NewText(p, "GameFontHighlight", T.muted)
        p.needs:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -GAP)
        p.needs:SetWidth(WIDTH - 2 * PAD)
        p.needs:SetSpacing(3)
        p.needs:SetText(page.needsText)
        height = height + GAP + p.needs:GetStringHeight()
    end
    p:SetHeight(height)
    p:Hide()
    return p, height
end

local function SetEnabled(button, on)
    button:SetEnabled(on)
    button:SetAlpha(on and 1 or 0.45)
end

local function ShowPage(f, index)
    f.index = index
    local page = NEWS.pages[index]
    for i, p in ipairs(f.pages) do p:SetShown(i == index) end
    local p = f.pages[index]
    if p.check then p.check:SetChecked(page.get()) end
    local ready = not page.needs or page.needs()
    if p.needs then p.needs:SetShown(not ready) end
    SetEnabled(f.open, ready)
    f.counter:SetText(index .. " / " .. #NEWS.pages)
    SetEnabled(f.back, index > 1)
    SetEnabled(f.next, index < #NEWS.pages)
end

local function Build()
    local T = UI.T
    local f = CreateFrame("Frame", "AutoSayWhatsNew", UIParent, "BackdropTemplate")
    tinsert(UISpecialFrames, "AutoSayWhatsNew")
    f:SetWidth(WIDTH)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetDontSavePosition(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetPoint("CENTER")
    f:SetBackdrop(UI.FLAT)
    f:SetBackdropColor(unpack(T.bg))
    f:SetBackdropBorderColor(unpack(T.control))

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("TOPLEFT", PAD, -PAD)
    icon:SetTexture(Addon.ICON)

    local title = NewText(f, "GameFontNormalLarge", T.title)
    title:SetPoint("LEFT", icon, "RIGHT", GAP, 0)
    title:SetText(L["News title"])
    f.counter = NewText(f, "GameFontHighlightSmall", T.muted)
    f.counter:SetPoint("TOPRIGHT", -PAD, -PAD)

    local top = PAD + ICON_SIZE + 2 * GAP
    local tallest = 0
    f.pages = {}
    for i, page in ipairs(NEWS.pages) do
        local p, h = BuildPage(f, page, top)
        f.pages[i] = p
        tallest = math.max(tallest, h)
    end

    f.back = UI.Button(f, L["Back"], 80)
    f.back:SetPoint("BOTTOMLEFT", PAD, PAD)
    f.back:SetScript("OnClick", function() ShowPage(f, f.index - 1) end)

    f.next = UI.Button(f, L["Next"], 80)
    f.next:SetPoint("LEFT", f.back, "RIGHT", GAP, 0)
    f.next:SetScript("OnClick", function() ShowPage(f, f.index + 1) end)

    local close = UI.Button(f, L["Close"], 100)
    close:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    close:SetScript("OnClick", function() f:Hide() end)

    -- The window steps aside for the settings and comes back on the same page when they close
    f.open = UI.Button(f, L["Open settings"], 120, true)
    f.open:SetPoint("RIGHT", close, "LEFT", -GAP, 0)
    f.open:SetScript("OnClick", function()
        local index = f.index
        f:Hide()
        Addon:OpenConfig(function()
            f:Show()
            ShowPage(f, index)
        end, NEWS.pages[index].page)
    end)

    f:SetHeight(top + tallest + 2 * GAP + BUTTON_H + PAD)
    return f
end

function Addon:ShowNews()
    frame = frame or Build()
    frame:Show()
    frame:Raise()
    ShowPage(frame, 1)
end

local function ShowOutOfCombat()
    if not InCombatLockdown() then
        Addon:ShowNews()
        return
    end
    local waiter = CreateFrame("Frame")
    waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
    waiter:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        Addon:ShowNews()
    end)
end

function Addon:ScheduleNews()
    local seen = self.db.global.newsSeen
    self.db.global.newsSeen = NEWS.id
    if self.newInstall or seen >= NEWS.id then return end
    C_Timer.After(DELAY, ShowOutOfCombat)
end
