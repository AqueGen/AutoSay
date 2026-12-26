-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)

--- Called after anything the settings window shows has changed
function Addon:SettingsChanged()
    AutoSay.Window.Refresh()
end

function Addon:SetSimulation(on)
    self.db.profile.testMode = on
    -- Delayed sends built under the previous mode must not fire
    self.state.sendGeneration = self.state.sendGeneration + 1
    if on then
        self:Print("|cFFFF9900Simulation:|r |cFF00FF00ON|r")
    else
        self:Print("|cFFFF9900Simulation:|r |cFFFF0000OFF|r")
        self:TestReset()
        self.db.profile.debugMode = false
    end
    self:SettingsChanged()
end

function Addon:ResetToDefaults()
    -- TestReset re-arms greetings and goodbyes in the middle of a group, so it runs only for a
    -- live simulation. Read before the reset turns the switch off.
    local wasTestMode = self.db.profile.testMode
    self.db:ResetProfile()
    self:ClearGateCounters()
    self:ClearPhraseHistory()
    if wasTestMode then
        self:TestReset()
    else
        self.state.sendGeneration = self.state.sendGeneration + 1
        if self.state.guildLoginTimer then
            self:CancelTimer(self.state.guildLoginTimer)
            self.state.guildLoginTimer = nil
        end
        self.state.pendingGuildLogins = {}
    end
    self:SettingsChanged()
    self:Print(L["Settings reset to defaults"])
end

function Addon:SetMinimapShown(on)
    self.db.profile.minimap.hide = not on
    self:UpdateMinimapIcon()
end

--- id nil is the player's own mix: no phrase is touched
function Addon:SetMainStyle(id)
    self.db.profile.mainStyle = id
    if id then self:ApplyStyleBundle(id, true, true) end
end

function Addon:SetRealTime(on)
    if on then
        self.testState.simulatedHour = nil
    else
        self.testState.simulatedHour = tonumber(date("%H"))
    end
end

--- Says once per session that {dungeon} and friends are removed outside Mythic+ lines
function Addon:WarnMPlusTokens(text)
    if self.mplusTokenHintShown then return end
    for _, token in ipairs(AutoSay.MPlusTokens) do
        if text:find(token, 1, true) then
            self.mplusTokenHintShown = true
            self:Print(L["Mythic+ placeholders ({dungeon}, {key}, {upgrade}, {time}) only work in Mythic+ messages - they are removed from other messages."])
            return
        end
    end
end

--- Profiles to offer, sorted: { text, value }. withUsual adds Default and the profiles named
--- after this character, realm and class; without it the profile in use is left out.
function Addon:ProfileOptions(withUsual)
    local db, names = self.db, {}
    for _, name in ipairs(db:GetProfiles()) do names[name] = name end
    if withUsual then
        for _, name in ipairs({ "Default", db.keys.char, db.keys.realm }) do names[name] = name end
        names[db.keys.class] = UnitClass("player")
    else
        names[db:GetCurrentProfile()] = nil
    end
    local options = {}
    for value, text in pairs(names) do options[#options + 1] = { text = text, value = value } end
    table.sort(options, function(a, b) return a.text < b.text end)
    return options
end
