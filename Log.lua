-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)

-- Session log: what the addon did, in the order it did it, kept where a player can copy it
-- out and paste it into a bug report. Debug printing answers "what is it doing right now" and
-- scrolls away; this answers "what happened over that hour of keys" after the fact.
--
-- Recording is off by default and costs nothing while it is off. Switched on, every line the
-- addon already narrates through DebugPrint is stamped and stored, so the log covers the same
-- decisions the debug output does without a second set of call sites to keep in sync.

local MAX_ENTRIES = 500

-- Chat colours, item links and the like paste as noise, and the log is read as plain text
local function Strip(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return text
end

local function Join(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    return Strip(table.concat(parts, " "))
end

function Addon:LoggingEnabled()
    return self.db and self.db.global.log and self.db.global.log.recording
end

-- Where the entries live. Global rather than per profile: a log is about a play session, not
-- about a set of settings, and switching character mid-session must not split it in two.
function Addon:LogStore()
    local log = self.db.global.log
    if not log.entries then log.entries = {} end
    return log
end

--- One line in the log. Called by DebugPrint for everything the addon narrates, and directly
--- for the few facts that are worth recording even when nothing was said.
function Addon:LogLine(...)
    if not self:LoggingEnabled() then return end
    local log = self:LogStore()
    local entry = date("%H:%M:%S") .. "  " .. Join(...)
    log.entries[#log.entries + 1] = entry
    -- A ring rather than a cap: the interesting part of a long session is usually its end
    if #log.entries > MAX_ENTRIES then
        table.remove(log.entries, 1)
        log.dropped = (log.dropped or 0) + 1
    end
end

-- The state a log is only readable against: which channels could speak at all, what the
-- group looked like, which build this was. Written when recording starts and on demand.
function Addon:LogSnapshot(header)
    if not self:LoggingEnabled() then return end
    local db = self.db.profile
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON_NAME, "Version") or "?"
    self:LogLine("===", header, "| AutoSay", version, "| profile", self.db:GetCurrentProfile(), "===")

    local channels = {}
    for _, c in ipairs(AutoSay.Channels) do
        local s = db[c.key]
        if s then
            local flags = {}
            if s.enabled then flags[#flags + 1] = "on" else flags[#flags + 1] = "off" end
            if s.onSelfJoin then flags[#flags + 1] = "self" end
            if s.onOthersJoin then flags[#flags + 1] = "others" end
            if s.onReconnect then flags[#flags + 1] = "reconnect" end
            if s.sendGoodbye then flags[#flags + 1] = "bye" end
            if s.sendGoodbyeOnRunEnd then flags[#flags + 1] = "bye-on-end" end
            if s.includeNames or s.includeGroupNames then flags[#flags + 1] = "names" end
            channels[#channels + 1] = c.key .. "(" .. table.concat(flags, ",") .. ")"
        end
    end
    self:LogLine("channels:", table.concat(channels, " "))
    self:LogLine("styles: role", tostring(db.social.rolePhrases),
        "| time-of-day", tostring(db.social.timeOfDay),
        "| budget/h", tostring(db.social.budgetPerHour),
        "| per-person h", tostring(db.social.personCooldownHours),
        "| listening", tostring(db.social.listen),
        "| typing delay", tostring(db.social.typingDelay))
    self:LogLine("context: group", tostring(self:GetChatChannel()),
        "| role", tostring(self:GetPlayerRoleOrTest()),
        "| test mode", tostring(db.testMode))
end

function Addon:StartLogging()
    local log = self:LogStore()
    log.recording = true
    self:LogSnapshot("recording started")
    self:Print("Session log ON. Play as usual, then /as log show to copy it out.")
end

function Addon:StopLogging()
    local log = self:LogStore()
    if log.recording then
        self:LogLine("=== recording stopped ===")
        log.recording = false
    end
    self:Print(string.format("Session log OFF. %d line(s) kept - /as log show to copy them.",
        #(log.entries or {})))
end

function Addon:ClearLog()
    local log = self:LogStore()
    log.entries = {}
    log.dropped = nil
    self:Print("Session log cleared.")
    if log.recording then self:LogSnapshot("recording continues") end
end

--- The whole log as one block of text, ready to paste into an issue.
function Addon:LogText()
    local log = self:LogStore()
    local entries = log.entries or {}
    if #entries == 0 then
        return "AutoSay session log is empty. Start it with /as log on."
    end
    local lines = {}
    if log.dropped then
        lines[1] = string.format("... %d earlier line(s) dropped, the log keeps the last %d",
            log.dropped, MAX_ENTRIES)
    end
    for _, entry in ipairs(entries) do lines[#lines + 1] = entry end
    return table.concat(lines, "\n")
end

local WIDTH, HEIGHT, TITLE_H, FOOTER_H, GUTTER = 700, 500, 30, 30, 14
local frame

local function BuildLogWindow()
    local UI = LibStub("LibVelvet-1.0")
    local T, PAD, GAP = UI.T, UI.PAD, UI.GAP
    local f = CreateFrame("Frame", "AutoSayLogWindow", UIParent, "BackdropTemplate")
    tinsert(UISpecialFrames, "AutoSayLogWindow")
    f:Hide()
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetDontSavePosition(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop(UI.FLAT)
    f:SetBackdropColor(unpack(T.bg))
    f:SetBackdropBorderColor(unpack(T.control))

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD, -9)
    title:SetTextColor(unpack(T.title))
    title:SetText(L["Log window title"])
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("LEFT", f, "BOTTOMLEFT", PAD, FOOTER_H / 2)
    hint:SetTextColor(unpack(T.muted))
    hint:SetText(L["Log window hint"])
    local close = UI.Button(f, "X", 22)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    local well = CreateFrame("Frame", nil, f, "BackdropTemplate")
    well:SetPoint("TOPLEFT", PAD, -TITLE_H - 4)
    well:SetPoint("BOTTOMRIGHT", -PAD, FOOTER_H)
    well:SetBackdrop(UI.FLAT)
    well:SetBackdropColor(unpack(T.well))
    well:SetBackdropBorderColor(unpack(T.border))
    local scroll = UI.ScrollFrame(well)
    scroll:SetPoint("TOPLEFT", GAP, -GAP)
    scroll:SetPoint("BOTTOMRIGHT", -GUTTER - 4, GAP)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetWidth(WIDTH - 2 * PAD - 2 * GAP - GUTTER)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    edit:SetScript("OnTextChanged", function(self, typed)
        if not typed then return end
        self:SetText(f.text)
        self:HighlightText()
    end)
    scroll:SetScrollChild(edit)
    well:EnableMouse(true)
    well:SetScript("OnMouseDown", function()
        edit:SetFocus()
        edit:HighlightText()
    end)
    f.edit, f.scroll = edit, scroll
    return f
end

--- The log in one box with the text already selected, since a chat window cannot be copied out of.
function Addon:ShowLogWindow()
    frame = frame or BuildLogWindow()
    frame.text = self:LogText()
    frame.edit:SetText(frame.text)
    frame.scroll:SetVerticalScroll(0)
    frame:Show()
    frame:Raise()
    frame.edit:SetFocus()
    frame.edit:HighlightText()
end
