-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
local Logic = AutoSay.MessageLogic

local GROUP_CHATS, RECONNECT_CHATS = { "party", "instance", "raid" }, { "party", "raid" }
local GROUP_NAMES, NEWCOMER = { "Thrall", "Jaina" }, { "Thrall" }
local KEY_LEVEL, RUN_TIME, UPGRADE = 10, "28:14", 1

local CHAT = {}
for _, c in ipairs(AutoSay.Channels) do CHAT[c.key] = c.chat end

local sampleMap
for id in pairs(AutoSay.DungeonNames) do sampleMap = math.min(sampleMap or id, id) end

Addon.previewPicks = {}

local function chatWith(profile, keys, switch)
    for _, key in ipairs(keys) do
        if profile[key].enabled and profile[key][switch] then return key end
    end
end

local function pick(label, candidates, again)
    local picks, last = Addon.previewPicks, nil
    for i, entry in ipairs(candidates) do
        if entry.template == picks[label] then last = i end
    end
    if last and not (again and #candidates > 1) then return candidates[last].text end
    if last then table.remove(candidates, last) end
    local entry = candidates[math.random(math.max(#candidates, 1))]
    picks[label] = entry and entry.template
    return entry and entry.text
end

local function chatCandidates(kind, key, reason, names)
    local list = {}
    for _, entry in ipairs(Addon:GetMessagesForChannel(kind, CHAT[key], reason, names ~= nil)) do
        local text = Addon:AddPlayersToMessage(entry.text, names, names and entry.nameMode)
        text = Logic.TruncateToChatLimit(Addon:PolishMessage(text, entry.keepCase))
        if text:match("%S") then list[#list + 1] = { template = entry.text, text = text } end
    end
    return list
end

local function keyCandidates(templates, level, extra)
    local dungeon = Addon:GetDungeonName(sampleMap, C_ChallengeMode and C_ChallengeMode.GetMapUIInfo and C_ChallengeMode.GetMapUIInfo(sampleMap))
    local list = {}
    for _, template in ipairs(templates) do
        local text = Logic.TruncateToChatLimit(Addon:ReplacePlaceholders(template, dungeon, level, extra))
        if text:match("%S") then list[#list + 1] = { template = template, text = text } end
    end
    return list
end

--- Example lines for the first settings page: { { label, chat, text or nil } }, { note }.
--- Reads the same candidates as a real send and records nothing, so looking uses up no phrase.
function Addon:PreviewLines(again)
    local p = self.db.profile
    local lines, notes = {}, {}
    if not p.enabled then return lines, { L["Preview off note"] } end

    local function add(label, key, candidates)
        lines[#lines + 1] = { label = L[label], chat = CHAT[key], text = pick(label, candidates, again) }
    end

    local join = chatWith(p, GROUP_CHATS, "onSelfJoin")
    local back = chatWith(p, RECONNECT_CHATS, "onReconnect")
    if join then
        add("Preview join", join, chatCandidates("greetings", join, "self_join", p[join].includeGroupNames and GROUP_NAMES or nil))
    elseif back then
        local list = chatCandidates("reconnects", back, "reconnect")
        add("Preview reconnect", back, #list > 0 and list or chatCandidates("greetings", back, "reconnect"))
    elseif p.guild.enabled and p.guild.onSelfJoin then
        add("Preview login", "guild", chatCandidates("greetings", "guild", "self_join"))
    end

    local newcomer = chatWith(p, GROUP_CHATS, "onOthersJoin")
    if newcomer then
        add("Preview newcomer", newcomer, chatCandidates("greetings", newcomer, "others_join", p[newcomer].includeNames and NEWCOMER or nil))
    end

    local mplus = p.mythicplus
    if mplus.enabled and p.party.enabled then
        if mplus.announceOnFull or mplus.announceOnStart then
            add("Preview key", "party", keyCandidates(self:GetKeyAnnounceTemplates(), mplus.includeKeyLevel and KEY_LEVEL or nil))
        end
        if mplus.completionTimedEnabled then
            add("Preview timed", "party", keyCandidates(self:GetCompletionTemplates(true, UPGRADE), KEY_LEVEL, { upgrade = tostring(UPGRADE), time = RUN_TIME }))
        end
    end

    local asks = p.confirm.enabled
    local leave, runEnd = chatWith(p, GROUP_CHATS, "sendGoodbye"), chatWith(p, GROUP_CHATS, "sendGoodbyeOnRunEnd")
    local logout = p.guild.enabled and p.guild.sendGoodbye
    if leave and not asks then
        add("Preview leave", leave, chatCandidates("goodbyes", leave))
    elseif runEnd then
        add("Preview run end", runEnd, chatCandidates("goodbyes", runEnd))
    elseif logout and not asks then
        add("Preview logout", "guild", chatCandidates("goodbyes", "guild"))
    end

    if asks and (leave or logout) then notes[#notes + 1] = L["Preview ask note"] end
    if #lines > 0 and p.social.rolePhrases and self:GetPlayerRoleOrTest() == "NONE" then notes[#notes + 1] = L["Preview role note"] end
    if #lines == 0 and #notes == 0 then
        if mplus.enabled and not p.party.enabled then notes[1] = L["Preview party off note"] end
        if p.guild.enabled then notes[#notes + 1] = L["Preview guild off note"] end
        local chats = p.party.enabled or p.raid.enabled or p.instance.enabled
        table.insert(notes, 1, #notes > 0 and L["Preview nothing yet"] or chats and L["Preview nothing note"] or L["Preview chats off note"])
    end
    return lines, notes
end
