-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local _, AutoSay = ...
local Logic = AutoSay.MessageLogic

local Phrases = { MAX_OWN = 10, MAX_BYTES = 255 }
AutoSay.Phrases = Phrases

local CUSTOMS_BY_ENABLED_KEY = {
    enabledGreetingsSelf = "customGreetings",
    enabledGreetingsOthers = "customGreetings",
    enabledGoodbyes = "customGoodbyes",
    enabledReconnects = "customReconnects",
    enabledLoginGreetings = "customLoginGreetings",
    enabledKeyAnnounce = "customKeyAnnounce",
    enabledCompletionTimed = "customCompletionTimed",
    enabledCompletionDepleted = "customCompletionDepleted",
}

local POOL_KIND_BY_KEY = {
    enabledGreetingsSelf = "greetingsSelf",
    enabledGreetingsOthers = "greetingsOthers",
    enabledGoodbyes = "goodbyes",
    enabledReconnects = "reconnects",
    enabledLoginGreetings = "login",
    enabledKeyAnnounce = "mplusKey",
    enabledCompletionTimed = "mplusCompletionTimed",
    enabledCompletionDepleted = "mplusCompletionDepleted",
}

--- One phrase list of the settings: channels are profile keys, every tick writes to all of them
function Phrases.NewList(channels, enabledKey, kind)
    return {
        channels = channels,
        enabledKey = enabledKey,
        customsKey = CUSTOMS_BY_ENABLED_KEY[enabledKey],
        kind = kind or POOL_KIND_BY_KEY[enabledKey],
    }
end

---------------------------------------------------------------------------
-- Can a phrase go out with the present switches
---------------------------------------------------------------------------

-- A reconnect draws from the Reconnects list and borrows the greetings only when that list has
-- nothing to say
local function ReconnectFallsBackToGreetings(profile, channelKey)
    local settings, social = profile[channelKey], profile.social
    if not settings.onReconnect then return false end
    local live = {}
    for _, msg in ipairs(AutoSay.Reconnects) do
        live[msg.key] = (msg.band == nil or social.timeOfDay == true)
            and (msg.role == nil or social.rolePhrases == true)
    end
    local customs = settings.customReconnects
    if customs then
        local usable = {}
        for _, entry in ipairs(customs) do
            local roleText = entry.text and entry.text:find("{role}", 1, true)
            if not roleText or (social.rolePhrases == true and channelKey ~= "guild") then
                usable[#usable + 1] = entry
            end
        end
        customs = usable
    end
    return Logic.PoolIsSilent(settings.enabledReconnects, live, customs)
end

function Phrases.IsMPlus(kind)
    return kind == "mplusKey"
        or kind == "mplusCompletionTimed"
        or kind == "mplusCompletionDepleted"
end

function Phrases.Active(profile, msg, channelKey, kind)
    if not profile.enabled then return false end
    local roleDependent = msg.role or msg.text:find("{role}", 1, true)
    local slotted = msg.text:find("{names}", 1, true) ~= nil
    if roleDependent and not profile.social.rolePhrases then return false end
    if roleDependent and channelKey == "guild" then return false end
    if msg.band and not profile.social.timeOfDay then return false end
    local settings = profile[channelKey]
    if not settings then return true end

    if Phrases.IsMPlus(kind) then
        if not settings.enabled then return false end
        -- Said in party chat, so the party switch silences these as well
        if profile.party.enabled == false then return false end
        if kind == "mplusCompletionTimed" and not settings.completionTimedEnabled then return false end
        if kind == "mplusCompletionDepleted" and not settings.completionDepletedEnabled then return false end
        if kind == "mplusKey" and not (settings.announceOnFull or settings.announceOnStart) then
            return false
        end
    else
        if settings.enabled == false then return false end
        if kind == "goodbyes" then
            if not (settings.sendGoodbye or settings.sendGoodbyeOnRunEnd) then return false end
        elseif kind == "reconnects" then
            if not settings.onReconnect then return false end
        elseif kind == "login" then
            if not settings.onMemberLogin then return false end
        elseif kind == "greetingsSelf" then
            if slotted and not settings.includeGroupNames then return false end
            if not (settings.onSelfJoin or ReconnectFallsBackToGreetings(profile, channelKey)) then
                return false
            end
        elseif kind == "greetingsOthers" then
            if not settings.onOthersJoin then return false end
            if slotted and not settings.includeNames then return false end
        end
    end
    return true
end

--- Can any chat of the list send this phrase
function Phrases.RowActive(profile, list, msg)
    for _, key in ipairs(list.channels) do
        if Phrases.Active(profile, msg, key, list.kind) then return true end
    end
    return false
end

function Phrases.ChannelIsOff(profile, channelKey)
    local settings = profile[channelKey]
    return settings ~= nil and settings.enabled == false
end

function Phrases.OffChannels(profile, channelKeys)
    local off = {}
    for _, key in ipairs(channelKeys) do
        if Phrases.ChannelIsOff(profile, key) then off[#off + 1] = key end
    end
    return off
end

--- Why no line of the list can go out: "addon", "chats" with the chats that are off, "trigger",
--- or nil when at least one chat can send
function Phrases.WhyOff(profile, list)
    for _, key in ipairs(list.channels) do
        if Phrases.Active(profile, { key = "probe", text = "probe" }, key, list.kind) then return nil end
    end
    if not profile.enabled then return "addon" end
    local chats = Phrases.IsMPlus(list.kind) and { "mythicplus", "party" } or list.channels
    local off = Phrases.OffChannels(profile, chats)
    if #off == #chats or (Phrases.IsMPlus(list.kind) and #off > 0) then return "chats", off end
    return "trigger"
end

--- Chats whose trigger is on while nothing of the list is ticked for them
function Phrases.EmptyChannels(profile, list, pool)
    local empty = {}
    for _, key in ipairs(list.channels) do
        local settings = profile[key]
        local flags = settings and settings[list.enabledKey]
        if flags and not Phrases.ChannelIsOff(profile, key) then
            local anyLive = false
            for _, msg in ipairs(pool) do
                if flags[msg.key] and Phrases.Active(profile, msg, key, list.kind) then
                    anyLive = true
                    break
                end
            end
            if not anyLive and list.customsKey and settings[list.customsKey] then
                for _, entry in ipairs(settings[list.customsKey]) do
                    if entry.enabled and entry.text and entry.text:match("%S") then
                        anyLive = true
                        break
                    end
                end
            end
            if not anyLive and Phrases.Active(profile, { key = "probe", text = "probe" }, key, list.kind) then
                empty[#empty + 1] = key
            end
        end
    end
    return empty
end

---------------------------------------------------------------------------
-- What a list shows
---------------------------------------------------------------------------

--- The pool without the phrases this list could never say
function Phrases.PoolFor(pool, list)
    local side = (list.kind == "greetingsSelf" and "self")
        or (list.kind == "greetingsOthers" and "others") or nil
    local guildOnly = #list.channels == 1 and list.channels[1] == "guild"
    if not side and not guildOnly then return pool end
    local kept = {}
    for _, msg in ipairs(pool) do
        local roleBound = msg.role ~= nil or msg.text:find("{role}", 1, true) ~= nil
        local fitsSide = Logic.PhraseInPool(msg, { side = side })
        if fitsSide and not (guildOnly and roleBound) then kept[#kept + 1] = msg end
    end
    return kept
end

local bandOrder = { morning = 1, evening = 2, night = 3 }
local triggerOrder = { self = 1, others = 2 }
local roleOrder = { TANK = 1, HEALER = 2, DAMAGER = 3 }
local function PhraseSort(a, b)
    local av, bv = bandOrder[a.band] or 0, bandOrder[b.band] or 0
    if av ~= bv then return av < bv end
    av, bv = triggerOrder[a.trigger] or 0, triggerOrder[b.trigger] or 0
    if av ~= bv then return av < bv end
    av, bv = roleOrder[a.role] or 0, roleOrder[b.role] or 0
    if av ~= bv then return av < bv end
    return a.text:lower() < b.text:lower()
end

--- { { id = "classic", entries = {...} }, { id = "timeofday", ... }, then the styles in their order }
function Phrases.Sections(pool)
    local byStyle = { classic = {} }
    for _, msg in ipairs(pool) do
        local style = msg.style or (msg.band and "timeofday") or "classic"
        byStyle[style] = byStyle[style] or {}
        table.insert(byStyle[style], msg)
    end

    local sections = { { id = "classic", entries = byStyle.classic } }
    if byStyle.timeofday then sections[2] = { id = "timeofday", entries = byStyle.timeofday } end
    for _, style in ipairs(AutoSay.MessageStyles) do
        if style ~= "classic" and byStyle[style] then
            sections[#sections + 1] = { id = style, entries = byStyle[style] }
        end
    end
    for _, section in ipairs(sections) do table.sort(section.entries, PhraseSort) end
    return sections
end

--- The sections with only the phrases to show. A search looks at every phrase, by its text and
--- by the start of its style name; without one only the keys in opts.keys are left, if given.
function Phrases.Filter(sections, opts)
    local query = (opts.query or ""):match("^%s*(.-)%s*$"):lower()
    local shown, count = {}, 0
    for _, section in ipairs(sections) do
        if not opts.style or opts.style == section.id then
            local byName = query ~= "" and opts.label(section.id):lower():sub(1, #query) == query
            local entries = {}
            for _, msg in ipairs(section.entries) do
                local fits
                if query ~= "" then
                    fits = byName or msg.text:lower():find(query, 1, true) ~= nil
                else
                    fits = not opts.keys or opts.keys[msg.key]
                end
                if fits then entries[#entries + 1] = msg end
            end
            if #entries > 0 then
                shown[#shown + 1] = { id = section.id, entries = entries }
                count = count + #entries
            end
        end
    end
    return shown, count
end

--- What stands in grey brackets behind a phrase, or nil
function Phrases.Tag(msg, styleLabel)
    if msg.band then return msg.band end
    local tags = {}
    if msg.style and styleLabel then tags[1] = styleLabel end
    if msg.role then
        tags[#tags + 1] = string.format("|A:roleicon-tiny-%s:14:14|a", AutoSay.RoleWords[msg.role] or "dps")
    elseif msg.faction then
        tags[#tags + 1] = msg.faction:lower()
    end
    if #tags == 0 then return nil end
    return table.concat(tags, ", ")
end

---------------------------------------------------------------------------
-- Ticks
---------------------------------------------------------------------------

--- true, false, or nil for "on in some chats only"
function Phrases.TriState(onCount, total)
    if onCount == 0 then return false end
    if onCount == total then return true end
    return nil
end

function Phrases.RowState(profile, list, msg)
    local on = 0
    for _, key in ipairs(list.channels) do
        if profile[key][list.enabledKey][msg.key] then on = on + 1 end
    end
    return Phrases.TriState(on, #list.channels)
end

function Phrases.SetRows(profile, list, entries, on)
    for _, msg in ipairs(entries) do
        for _, key in ipairs(list.channels) do profile[key][list.enabledKey][msg.key] = on end
    end
end

--- Is any phrase of the section on (val true) or off (val false) in any chat
function Phrases.AnyRowIs(profile, list, entries, val)
    for _, msg in ipairs(entries) do
        for _, key in ipairs(list.channels) do
            if (profile[key][list.enabledKey][msg.key] and true or false) == val then return true end
        end
    end
    return false
end

function Phrases.CountSendable(profile, list, entries)
    local active = 0
    for _, msg in ipairs(entries) do
        for _, key in ipairs(list.channels) do
            if profile[key][list.enabledKey][msg.key] and Phrases.Active(profile, msg, key, list.kind) then
                active = active + 1
                break
            end
        end
    end
    return active
end

function Phrases.CountTicked(profile, list, entries)
    local ticked = 0
    for _, msg in ipairs(entries) do
        if Phrases.RowState(profile, list, msg) ~= false then ticked = ticked + 1 end
    end
    return ticked
end

--- The phrases that are ticked now, as a set of keys
function Phrases.Selected(profile, list, pool)
    local tables = {}
    for i, key in ipairs(list.channels) do tables[i] = profile[key][list.enabledKey] end
    return Logic.SelectedKeys(pool, tables)
end

---------------------------------------------------------------------------
-- Own lines: a list per chat in the profile, shown once and written to all of them
---------------------------------------------------------------------------

function Phrases.OwnTexts(profile, list)
    local texts, seen = {}, {}
    for _, key in ipairs(list.channels) do
        for _, entry in ipairs(profile[key][list.customsKey] or {}) do
            if entry.text and not seen[entry.text] then
                seen[entry.text] = true
                texts[#texts + 1] = entry.text
            end
        end
    end
    return texts
end

local function EachOwnEntry(profile, list, text, fn)
    for _, key in ipairs(list.channels) do
        for _, entry in ipairs(profile[key][list.customsKey] or {}) do
            if entry.text == text then fn(entry, key) end
        end
    end
end

function Phrases.OwnState(profile, list, text)
    local on, n = {}, 0
    EachOwnEntry(profile, list, text, function(entry, key)
        if entry.enabled and not on[key] then
            on[key] = true
            n = n + 1
        end
    end)
    return Phrases.TriState(n, #list.channels)
end

-- All chats or none: a line that went into some lists only would read as on while another chat
-- never says it. Returns the lists that lack the text, or nil when one of them is full.
local function ListsWithout(profile, list, text)
    local missing = {}
    for _, key in ipairs(list.channels) do
        local settings = profile[key]
        settings[list.customsKey] = settings[list.customsKey] or {}
        local present = false
        for _, entry in ipairs(settings[list.customsKey]) do
            if entry.text == text then present = true end
        end
        if not present then
            if #settings[list.customsKey] >= Phrases.MAX_OWN then return nil end
            missing[#missing + 1] = settings[list.customsKey]
        end
    end
    return missing
end

--- Returns false when one of the chats has no room for the line
function Phrases.SetOwn(profile, list, text, on)
    if on then
        local missing = ListsWithout(profile, list, text)
        if not missing then return false end
        for _, customs in ipairs(missing) do table.insert(customs, { text = text, enabled = true }) end
    end
    EachOwnEntry(profile, list, text, function(entry) entry.enabled = on end)
    return true
end

function Phrases.DeleteOwn(profile, list, text)
    for _, key in ipairs(list.channels) do
        local customs = profile[key][list.customsKey]
        for i = #(customs or {}), 1, -1 do
            if customs[i].text == text then table.remove(customs, i) end
        end
    end
end

---------------------------------------------------------------------------
-- Styles
---------------------------------------------------------------------------

local function PoolTargets(pool)
    if pool.mplus then return { "mythicplus" } end
    local targets = {}
    for i, c in ipairs(AutoSay.Channels) do targets[i] = c.key end
    return targets
end

--- total    phrases of the style
--- selected ticked in at least one chat
--- sendable of those, the ones at least one chat could send right now
--- full     every phrase ticked in every chat that has the pool
function Phrases.StyleCounts(profile, style)
    local total, selected, sendable, full = 0, 0, 0, true
    for _, pool in ipairs(AutoSay.StylePools) do
        local kind = POOL_KIND_BY_KEY[pool.enabledKey]
        local targets = PoolTargets(pool)
        for _, msg in ipairs(AutoSay[pool.messages]) do
            if Logic.StyleMatches(msg, style) and Logic.PhraseInPool(msg, pool) then
                total = total + 1
                local on, canSend = false, false
                for _, key in ipairs(targets) do
                    local flags = profile[key] and profile[key][pool.enabledKey]
                    if flags then
                        if flags[msg.key] then
                            on = true
                            canSend = canSend or Phrases.Active(profile, msg, key, kind)
                        else
                            full = false
                        end
                    end
                end
                if on then selected = selected + 1 end
                if canSend then sendable = sendable + 1 end
            end
        end
    end
    return total, selected, sendable, full
end

--- How many phrases a style has per occasion: { { header = "Greetings", count = 12 }, ... }
function Phrases.StyleHeaders(style)
    local headers, byHeader = {}, {}
    for _, pool in ipairs(AutoSay.StylePools) do
        local n = 0
        for _, msg in ipairs(AutoSay[pool.messages]) do
            if Logic.StyleMatches(msg, style) then n = n + 1 end
        end
        if n > 0 then
            local item = byHeader[pool.header]
            if not item then
                item = { header = pool.header, count = 0 }
                byHeader[pool.header] = item
                headers[#headers + 1] = item
            end
            item.count = item.count + n
        end
    end
    return headers
end
