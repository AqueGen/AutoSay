-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
local UI = LibStub("LibVelvet-1.0")
local T, GAP, PAD = UI.T, UI.GAP, UI.PAD

local WIDTH, HEIGHT = 700, 640
local TITLE_H, FOOTER_H, MENU_W, NAV_H = 30, 30, 146, 25
local GUTTER = 14
local CONTENT_W = WIDTH - MENU_W - PAD - GUTTER - 6
local DIALOG_W = 400
local OFF_ALPHA = 0.6
local OFF = { T.muted[1], T.muted[2], T.muted[3], OFF_ALPHA }

--- The settings window. A page draws itself from the top on every refresh with the parts below;
--- widgets are kept by key, so an input keeps its focus while the page around it changes.
local W = { CONTENT_W = CONTENT_W, INNER_W = CONTENT_W - 2 * PAD, OFF = OFF, pages = {}, y = 0 }
AutoSay.Window = W

local frame, scroll, content, layer, dialog
local menu, current = {}, "general"
local dirty, onClosed = false, nil

---------------------------------------------------------------------------
-- Parts
---------------------------------------------------------------------------

function W.NewText(parent, font, color)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH("LEFT")
    text:SetTextColor(unpack(color))
    return text
end

function W.Tip(owner, title, text)
    owner.tipTitle, owner.tipText = title, text
    if owner.hasTip then return end
    owner.hasTip = true
    owner:HookScript("OnEnter", function(self)
        local body = type(self.tipText) == "function" and self.tipText() or self.tipText
        if not body then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tipTitle or "", 1, 0.82, 0, 1, true)
        GameTooltip:AddLine(body, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", GameTooltip_Hide)
end

local cache, used = {}, {}

function W.Get(key, create)
    local widget = cache[key]
    if not widget then
        widget = create(content)
        if widget.SetFrameLevel then widget:SetFrameLevel(content:GetFrameLevel() + 4) end
        cache[key] = widget
    end
    used[key] = true
    widget:Show()
    return widget
end

function W.Put(widget, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
end

local boxCount, textCount, box = 0, 0, nil

--- A panel with a title; note is a short grey text in the title line
function W.Box(title, note)
    boxCount = boxCount + 1
    box = W.Get("box" .. boxCount, function(parent)
        local new = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        new:SetWidth(CONTENT_W)
        new.title = W.NewText(new, "GameFontNormal", T.title)
        new.title:SetPoint("TOPLEFT", PAD, -12)
        new.note = W.NewText(new, "GameFontHighlightSmall", T.muted)
        new.note:SetPoint("TOPRIGHT", -PAD, -13)
        return new
    end)
    box:SetFrameLevel(content:GetFrameLevel() + 1)
    W.Put(box, 0, W.y)
    box.title:SetText(title)
    box.note:SetText(note or "")
    local rule = UI.PaintGroup(box, box.title)
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", PAD, -32)
    rule:SetPoint("TOPRIGHT", -PAD, -32)
    box.top = W.y
    W.y = W.y + 40
end

function W.EndBox()
    W.y = W.y + 6
    box:SetHeight(W.y - box.top)
    W.y = W.y + GAP
end

function W.Text(text, x, y, width, color, font)
    textCount = textCount + 1
    font = font or "GameFontHighlightSmall"
    local fs = W.Get(font .. textCount, function() return W.NewText(layer, font, T.text) end)
    W.Put(fs, x, y)
    fs:SetJustifyH("LEFT")
    fs:SetWidth(width or 0)
    fs:SetSpacing(2)
    fs:SetWordWrap(width ~= nil)
    fs:SetText(text)
    color = color or T.text
    fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    return fs
end

--- A paragraph under what is already drawn
function W.Note(text, color, x, width)
    x = x or PAD
    local fs = W.Text(text, x, W.y, width or CONTENT_W - x - PAD, color or T.muted)
    W.y = W.y + math.ceil(fs:GetStringHeight()) + GAP
    return fs
end

function W.Button(key, text, x, y, click, opts)
    opts = opts or {}
    local button = W.Get("button:" .. key, function(parent)
        local new = UI.Button(parent, "", 60)
        new:SetMotionScriptsWhileDisabled(true)
        return new
    end)
    button:SetText(text)
    button:SetWidth(opts.width or math.max(60, math.ceil(button.label:GetStringWidth()) + 24))
    button:SetScript("OnClick", click)
    button:SetEnabled(not opts.off)
    button:SetAlpha(opts.off and 0.45 or 1)
    UI.SetPrimary(button, opts.primary)
    W.Tip(button, text, opts.tip)
    W.Put(button, opts.right and x - button:GetWidth() or x, y)
    return button
end

--- Buttons in a line, wrapped to the next one when the line is full: { key, text, click, opts }
function W.Buttons(list)
    local x = PAD
    for _, item in ipairs(list) do
        local button = W.Button(item[1], item[2], x, W.y, item[3], item[4])
        if x > PAD and x + button:GetWidth() > CONTENT_W - PAD then
            x, W.y = PAD, W.y + 22 + 6
            W.Put(button, x, W.y)
        end
        x = x + button:GetWidth() + GAP
    end
    W.y = W.y + 22 + GAP
end

local function paintMixed(check, state)
    check:SetChecked(state == true)
    check.dash:SetShown(state == nil)
end

local function clickCheck(check)
    local on = check.state == false
    check.state = on
    paintMixed(check, on)
    check.set(on)
end

function W.NewCheck(parent)
    local check = UI.Checkbox(parent, 18)
    check.dash = check:CreateTexture(nil, "OVERLAY")
    check.dash:SetSize(8, 2)
    check.dash:SetPoint("CENTER")
    check.dash:SetColorTexture(unpack(T.tick))
    check.text = W.NewText(check, "GameFontHighlightSmall", T.text)
    check.text:SetPoint("LEFT", check, "RIGHT", GAP, 0)
    check:SetScript("OnClick", clickCheck)
    check:SetMotionScriptsWhileDisabled(true)
    return check
end

--- state is true, false, or nil for "on in part"; a click on a part clears it
function W.SetCheck(check, label, state, set, off, width)
    check.state, check.set = state, set
    check:SetEnabled(not off)
    paintMixed(check, state)
    check.dash:SetAlpha(off and 0.45 or 1)
    check:SetAlpha(off and OFF_ALPHA or 1)
    check.text:SetWidth(0)
    check.text:SetText(label)
    if width then check.text:SetWidth(width) end
    check.text:SetWordWrap(width ~= nil)
    check.text:SetSpacing(2)
    check.text:SetTextColor(unpack(off and T.muted or T.text))
    local shown = label ~= "" and (width or check.text:GetStringWidth()) + GAP or 0
    check:SetHitRectInsets(-2, -shown - 2, -3, -3)
end

function W.CheckAt(key, label, x, y, state, set, opts)
    opts = opts or {}
    local check = W.Get("check:" .. key, W.NewCheck)
    W.SetCheck(check, label, state, set, opts.off, opts.width)
    W.Tip(check, label ~= "" and label or opts.title, opts.tip)
    W.Put(check, x, y)
    return check
end

--- A checkbox line. opts: tip, off, x, note (a grey line under it)
function W.Check(key, label, state, set, opts)
    opts = opts or {}
    local x = opts.x or PAD
    W.CheckAt(key, label, x, W.y, state, set, opts)
    W.y = W.y + 26
    if opts.note then
        W.y = W.y - 4
        W.Note(opts.note, T.muted, x + 18 + GAP)
    end
end

--- A slider line: label, slider, value. The value text follows the drag, the page is not redrawn.
function W.Slider(key, label, value, min, max, step, format, set, opts)
    opts = opts or {}
    local slider = W.Get("slider:" .. key, function(parent) return UI.Slider(parent, 220) end)
    local name = W.Text(label, PAD, W.y + 5, nil, opts.off and OFF or T.text)
    local shown = W.Text(format:format(value), PAD + 190 + 220 + GAP, W.y + 5, nil, opts.off and OFF or T.text)
    slider.onChange = nil
    slider:Setup(min, max, step)
    slider:SetValue(value, true)
    slider:SetEnabled(not opts.off)
    slider.onChange = function(new)
        set(new)
        shown:SetText(format:format(new))
    end
    W.Put(slider, PAD + 190, W.y)
    local hover = W.Get("hover:" .. key, function(parent) return CreateFrame("Frame", nil, parent) end)
    hover:SetSize(180, 22)
    hover:EnableMouse(true)
    W.Put(hover, PAD, W.y)
    W.Tip(hover, name:GetText(), opts.tip)
    W.y = W.y + 28
end

function W.Dropdown(key, x, y, width, options, value, pick, opts)
    opts = opts or {}
    local drop = W.Get("drop:" .. key, function(parent) return UI.Dropdown(parent, {}, width, 22) end)
    drop.onSelect = pick
    drop.touched, drop.value, drop.text = nil, nil, nil
    drop:SetOptions(options)
    drop:SetPlaceholder(opts.placeholder or "")
    if value ~= nil then drop:Select(value) end
    drop:SetEnabled(not opts.off)
    W.Put(drop, x, y)
    return drop
end

--- hint is a grey text while the field is empty; enter is called with the text, change with every key
function W.Input(key, x, y, width, hint, enter, change)
    local input = W.Get("input:" .. key, function(parent)
        local new = UI.Input(parent, width)
        new.hint = W.NewText(new, "GameFontHighlightSmall", T.muted)
        new.hint:SetPoint("LEFT", 7, 0)
        new:SetScript("OnTextChanged", function(self, typed)
            self.hint:SetShown(self:GetText() == "")
            if typed and self.change then self.change(self:GetText()) end
        end)
        new:SetScript("OnEnterPressed", function(self)
            if self.enter then self.enter(self:GetText()) else self:ClearFocus() end
        end)
        return new
    end)
    input.enter, input.change = enter, change
    input.hint:SetText(hint)
    W.Put(input, x, y)
    return input
end

---------------------------------------------------------------------------
-- Footer message and question
---------------------------------------------------------------------------

function W.Say(text)
    if not frame then return end
    frame.message:SetText(text or "")
end

--- Escape hides every frame named in UISpecialFrames at once, so only one of the two is there
local function escapeCloses(name)
    for i, listed in ipairs(UISpecialFrames) do
        if listed == "AutoSayWindow" or listed == "AutoSayQuestion" then
            UISpecialFrames[i] = name
            return
        end
    end
end

local function closeDialog()
    dialog:Hide()
    escapeCloses("AutoSayWindow")
end

--- ask: title, text, yes (button text), accept
function W.Ask(ask)
    dialog.accept = ask.accept
    dialog.title:SetText(ask.title)
    dialog.text:SetText(ask.text)
    dialog.yes:SetText(ask.yes)
    dialog.yes:SetWidth(math.max(80, math.ceil(dialog.yes.label:GetStringWidth()) + 24))
    dialog.box:SetHeight(44 + math.ceil(dialog.text:GetStringHeight()) + 2 * GAP + 22 + PAD)
    UI.CloseDropdown(content)
    for _, widget in pairs(cache) do
        if widget.hint and widget:HasFocus() then widget:ClearFocus() end
    end
    dialog:Show()
    escapeCloses("AutoSayQuestion")
end

local function buildDialog()
    dialog = CreateFrame("Frame", "AutoSayQuestion", frame)
    dialog:SetAllPoints()
    dialog:SetFrameLevel(frame:GetFrameLevel() + 50)
    dialog:EnableMouse(true)
    dialog:EnableMouseWheel(true)
    dialog:SetScript("OnMouseWheel", function() end)
    local shade = dialog:CreateTexture(nil, "BACKGROUND")
    shade:SetPoint("TOPLEFT", 1, -1)
    shade:SetPoint("BOTTOMRIGHT", -1, 1)
    shade:SetColorTexture(0, 0, 0, 0.6)

    dialog.box = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    dialog.box:SetWidth(DIALOG_W)
    dialog.box:SetPoint("TOP", 0, -170)
    dialog.title = W.NewText(dialog.box, "GameFontNormal", T.title)
    dialog.title:SetPoint("TOPLEFT", PAD, -12)
    local rule = UI.PaintGroup(dialog.box, dialog.title)
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", PAD, -32)
    rule:SetPoint("TOPRIGHT", -PAD, -32)
    dialog.box:SetBackdropBorderColor(unpack(T.control))
    dialog.text = W.NewText(dialog.box, "GameFontHighlightSmall", T.text)
    dialog.text:SetPoint("TOPLEFT", PAD, -44)
    dialog.text:SetWidth(DIALOG_W - 2 * PAD)
    dialog.text:SetSpacing(3)

    local no = UI.Button(dialog.box, L["Cancel"], 80)
    no:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    no:SetScript("OnClick", closeDialog)
    dialog.yes = UI.Button(dialog.box, "", 80, true)
    dialog.yes:SetPoint("RIGHT", no, "LEFT", -GAP, 0)
    dialog.yes:SetScript("OnClick", function()
        closeDialog()
        dialog.accept()
    end)
    dialog:Hide()
    dialog:SetScript("OnHide", function() if not dialog:IsShown() then closeDialog() end end)
end

---------------------------------------------------------------------------
-- Frame, menu, drawing
---------------------------------------------------------------------------

--- page: title, draw, parent (key of the page above it in the menu), shown (when it is in the menu)
function W.AddPage(key, page)
    page.key = key
    W.pages[key] = page
    menu[#menu + 1] = page
end

local function isShown(key)
    local page = W.pages[key]
    return page ~= nil and (not page.shown or page.shown()) and (not page.parent or isShown(page.parent))
end

local function drawMenu()
    local y = TITLE_H + GAP
    for _, page in ipairs(menu) do
        local shown = isShown(page.key)
        page.nav:SetShown(shown)
        if shown then
            page.nav:SetPoint("TOPLEFT", 1, -y)
            UI.PaintNav(page.nav, page.key == current and "selected" or page.parent and "muted" or "normal")
            y = y + NAV_H
        end
    end
end

local function draw()
    dirty = false
    if not isShown(current) then
        current = "general"
        W.Say()
        scroll:SetVerticalScroll(0)
    end
    UI.CloseDropdown(content)
    drawMenu()
    layer:SetAllPoints()
    wipe(used)
    boxCount, textCount, W.y = 0, 0, 0
    if current ~= "general" and not Addon.db.profile.enabled then W.Note(L["Addon off notice"], T.tick, 2) end
    W.pages[current].draw()
    for key, widget in pairs(cache) do
        if not used[key] then widget:Hide() end
    end
    content:SetHeight(math.max(W.y - GAP, 1))
end

local function placeFrame()
    local saved = Addon.db.profile.configWindowStatus
    frame:ClearAllPoints()
    if saved and saved.top and saved.left then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left, saved.top)
    else
        frame:SetPoint("CENTER")
    end
end

local function savePosition()
    frame:StopMovingOrSizing()
    local profile = Addon.db.profile
    profile.configWindowStatus = profile.configWindowStatus or {}
    profile.configWindowStatus.top, profile.configWindowStatus.left = frame:GetTop(), frame:GetLeft()
end

local function build()
    frame = CreateFrame("Frame", "AutoSayWindow", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetDontSavePosition(true)
    frame:SetBackdrop(UI.FLAT)
    frame:SetBackdropColor(unpack(T.bg))
    frame:SetBackdropBorderColor(unpack(T.border))
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", savePosition)
    tinsert(UISpecialFrames, "AutoSayWindow")

    local title = W.NewText(frame, "GameFontNormal", T.title)
    title:SetPoint("TOPLEFT", PAD, -9)
    title:SetText(L["AutoSay"])
    local close = UI.Button(frame, "X", 22)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)

    local function line(...)
        local texture = frame:CreateTexture(nil, "ARTWORK")
        texture:SetColorTexture(unpack(T.border))
        for _, anchor in ipairs({ ... }) do texture:SetPoint(unpack(anchor)) end
        return texture
    end
    line({ "TOPLEFT", 1, -TITLE_H }, { "TOPRIGHT", -1, -TITLE_H }):SetHeight(1)
    line({ "BOTTOMLEFT", 1, FOOTER_H }, { "BOTTOMRIGHT", -1, FOOTER_H }):SetHeight(1)
    line({ "TOPLEFT", MENU_W, -TITLE_H }, { "BOTTOMLEFT", MENU_W, FOOTER_H }):SetWidth(1)

    for _, page in ipairs(menu) do
        page.nav = UI.NavEntry(frame, page.title, MENU_W - 1, NAV_H)
        if page.parent then page.nav.label:SetPoint("LEFT", 24, 0) end
        page.nav:SetScript("OnClick", function() W.ShowPage(page.key) end)
    end

    local made = W.NewText(frame, "GameFontHighlightSmall", T.muted)
    made:SetPoint("LEFT", frame, "BOTTOMLEFT", PAD, FOOTER_H / 2)
    made:SetText(L["Made in Ukraine"])
    frame.message = W.NewText(frame, "GameFontHighlightSmall", T.text)
    frame.message:SetPoint("LEFT", frame, "BOTTOMLEFT", MENU_W + PAD, FOOTER_H / 2)
    frame.message:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -PAD, FOOTER_H / 2)
    frame.message:SetMaxLines(2)

    scroll = UI.ScrollFrame(frame)
    scroll:SetPoint("TOPLEFT", MENU_W + PAD, -(TITLE_H + GAP))
    scroll:SetPoint("BOTTOMRIGHT", -GUTTER - 6, FOOTER_H + GAP)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CONTENT_W, 1)
    scroll:SetScrollChild(content)
    layer = CreateFrame("Frame", nil, content)
    layer:SetFrameLevel(content:GetFrameLevel() + 3)

    buildDialog()
    placeFrame()
    frame:SetScript("OnUpdate", function() if dirty then draw() end end)
    frame:SetScript("OnShow", function() dirty = true end)
    frame:SetScript("OnHide", function()
        if frame:IsShown() then return end
        closeDialog()
        W.Say()
        local callback = onClosed
        onClosed = nil
        if callback then C_Timer.After(0, callback) end
    end)
end

--- Draw the open window again on the next frame
function W.Refresh()
    if frame and frame:IsShown() then dirty = true end
end

function W.ShowPage(key)
    if not isShown(key) then key = "general" end
    if key ~= current then
        W.Say()
        scroll:SetVerticalScroll(0)
        Addon:BumpConfigView()
    end
    current = key
    draw()
end

function W.IsOpen() return frame ~= nil and frame:IsShown() end

function W.Close()
    if frame then frame:Hide() end
end

--- closed runs once, a frame after the window is really closed, not when only its parent is hidden.
function W.Open(closed, page)
    if not frame then build() end
    onClosed = closed or onClosed
    if not frame:IsShown() then placeFrame() end
    frame:Show()
    frame:Raise()
    W.ShowPage(page or current)
end

--- Only the place is cleared: width and height belong to older versions
function W.ResetPosition()
    local saved = Addon.db.profile.configWindowStatus
    if saved then saved.top, saved.left = nil, nil end
    if frame then placeFrame() end
end
