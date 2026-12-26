-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)

local Phrases = AutoSay.Phrases
local MAX_CUSTOM_MESSAGES = Phrases.MAX_OWN

-- Style bundle picker state (UI only, deliberately not saved to the profile)

-- Per-pool accordion fold state: shownStyle[poolId][style] = open (UI only, not saved)
local shownStyle = {}
local showAll = {}
local snapshots = {}

-- The same grey [tag] the phrase rows use, for the switches that control that tag -
-- seeing [newcomers] on both ends makes the wiring obvious
local function TagSuffix(word)
    return " |cFF888888[" .. word .. "]|r"
end

local function PresetLabel(msg, styleLabel)
    local tag = Phrases.Tag(msg, styleLabel)
    return tag and msg.text .. " |cFF888888[" .. tag .. "]|r" or msg.text
end

local function PhraseActive(msg, poolKind, channelKey)
    return Phrases.Active(Addon.db.profile, msg, channelKey, poolKind)
end

-- Channels sharing the Group tab, in AutoSay.Channels order (guild keeps its own tab)
local groupChannelKeys = {}
for _, c in ipairs(AutoSay.Channels) do
    if c.key ~= "guild" then groupChannelKeys[#groupChannelKeys + 1] = c.key end
end

local channelLabel = {
    party = L["Party"], raid = L["Raid"], instance = L["Instance"], guild = L["Guild"],
}

-- A matrix row is one flow row: a label cell plus one narrow checkbox per channel.
-- The caption row and every content row share these widths - change one, change them all
-- or the columns stop lining up (2.0 + 3*0.55 still fits the 4-wide dialog, and 0.55
-- is wide enough for the full "Instance" caption).
local MATRIX_LABEL_WIDTH, MATRIX_COL_WIDTH = 2.0, 0.55

local function MatrixChannels(keys, enabledKey, poolKind)
    local channels = { list = Phrases.NewList(keys, enabledKey, poolKind) }
    for _, key in ipairs(keys) do
        channels[#channels + 1] = {
            key = key,
            poolKind = poolKind,
            tableFn = function() return Addon.db.profile[key][enabledKey] end,
        }
    end
    return channels
end

--- A channel switched off on the General tab. Its triggers and phrases change nothing
--- until it is switched back on, so both are shown as inactive rather than merely ignored.
local function ChannelIsOff(ch)
    return Phrases.ChannelIsOff(Addon.db.profile, ch.key)
end

--- Warning row for the channels that are switched off, naming the tab that switches them
--- back on. Returns an empty string while every channel is live, which hides the row.
local function ChannelOffNotice(channels)
    return function()
        local names = {}
        for _, ch in ipairs(channels) do
            if ChannelIsOff(ch) then names[#names + 1] = channelLabel[ch.key] or ch.key end
        end
        if #names == 0 then return "" end
        return "|cFFFF7F3F" .. string.format(L["Channel off notice"], table.concat(names, ", ")) .. "|r"
    end
end

--- Mythic+ speaks in party chat, so the party switch reaches it too. Same warning row the
--- phrase matrices carry, on a tab that has no channel columns of its own to grey.
local MythicPlusPartyNotice = ChannelOffNotice({ { key = "party" } })

-- AceConfig numeric widths are fixed pixels while the flow layout packs a visual line
-- until it runs out of window: on a wide window two logical rows interleave. A zero-text
-- full-width description after each row forces the line break, whatever the window width.
local function AddRowBreak(args, key, order, hidden)
    args[key .. "_brk"] = {
        type = "description", name = "", order = order,
        width = "full", hidden = hidden,
    }
end

-- Star in front of a phrase row; pins mean nothing while Ask before sending is off
local PIN_WIDTH = 0.15
local function PinCell(order, textFn, hidden)
    return {
        type = "toggle", dialogControl = "AutoSayPin",
        name = "", desc = L["Pin tooltip"],
        order = order, width = PIN_WIDTH,
        hidden = function()
            return not Addon.db.profile.confirm.enabled or (hidden and hidden()) or not textFn()
        end,
        get = function() return Addon:IsConfirmPinned(textFn()) end,
        set = function(_, val) Addon:SetConfirmPin(textFn(), val) end,
    }
end

-- Header row naming the columns: an empty cell under the labels, then a channel name per column
local function AddCaptionRow(args, key, order, channels, hidden)
    args[key] = {
        type = "description", name = " ", order = order,
        width = MATRIX_LABEL_WIDTH, hidden = hidden,
    }
    for i, ch in ipairs(channels) do
        args[key .. "_" .. ch.key] = {
            type = "description", order = order + i * 0.1,
            name = function()
                local label = channelLabel[ch.key] or ""
                if ChannelIsOff(ch) then
                    return "|cFF7F7F7F" .. label .. "\n" .. L["channel off"] .. "|r"
                end
                return "|cFFFFD100" .. label .. "|r"
            end,
            width = MATRIX_COL_WIDTH, hidden = hidden,
        }
    end
    AddRowBreak(args, key, order + #channels * 0.1 + 0.01, hidden)
end

-- One matrix row. The cells are bare checkboxes, so each carries the column name as its
-- tooltip. hidden applies to the whole row on purpose: hiding a single cell would slide
-- every column right of it one place left.
local function AddMatrixRow(args, key, order, label, hidden, channels, cellFn)
    args[key] = {
        type = "description", name = label, order = order, fontSize = "medium",
        width = MATRIX_LABEL_WIDTH, hidden = hidden,
    }
    for i, ch in ipairs(channels) do
        local cell = cellFn(ch)
        cell.type = "toggle"
        cell.name = ""
        cell.desc = cell.desc and (channelLabel[ch.key] .. ": " .. cell.desc) or channelLabel[ch.key]
        cell.order = order + i * 0.1
        cell.width = MATRIX_COL_WIDTH
        cell.hidden = hidden
        args[key .. "_" .. ch.key] = cell
    end
    AddRowBreak(args, key, order + #channels * 0.1 + 0.01, hidden)
end

-- Style-grouped preset picker for one message pool: an accordion of style sections.
-- Each section header is a full-width button that folds/unfolds its rows;
-- "Classic" (every untagged phrase) starts open, styles start folded.
-- poolId keys the fold state; channels is a list of { key, tableFn, settingsFn } that every
-- tick in the list writes to.
--- Channels that could speak but have nothing to say: the trigger is on, the channel is on,
--- and not one phrase of this pool is ticked for it. Silence with no explanation anywhere,
--- until now.
local function EmptyPoolNotice(pool, channels)
    return function()
        local names = Phrases.EmptyChannels(Addon.db.profile, channels.list, pool)
        if #names == 0 then return "" end
        for i, key in ipairs(names) do names[i] = channelLabel[key] or key end
        return "|cFFFF7F3F" .. string.format(L["Nothing selected notice"],
            table.concat(names, ", ")) .. "|r"
    end
end

-- One tick per phrase, whatever the number of channels: a ticked row is on in every channel
-- the list serves. The db keeps its per-channel tables, and a profile from before the merge
-- can still differ between them: such a row shows AceGUI's grey "mixed" tick, and a click
-- writes the same value to all of them.
local function BuildMessageMatrix(poolId, pool, channels)
    local list = channels.list
    pool = Phrases.PoolFor(pool, list)
    local function Selected()
        local snap = snapshots[poolId]
        local epoch = Addon.configViewEpoch or 0
        if not snap or snap.epoch ~= epoch then
            snap = { epoch = epoch, keys = Phrases.Selected(Addon.db.profile, list, pool) }
            snapshots[poolId] = snap
        end
        return snap.keys
    end
    local function AllView() return showAll[poolId] == true end
    local args = {}

    args.viewCount = {
        type = "description", order = 0.1, width = 1.6, fontSize = "medium",
        hidden = AllView,
        name = function()
            local n = 0
            for key in pairs(Selected()) do
                for _, ch in ipairs(channels) do
                    if ch.tableFn()[key] then
                        n = n + 1
                        break
                    end
                end
            end
            return string.format(L["Selected N of M"], n, #pool)
        end,
    }
    args.viewToggle = {
        type = "execute", order = 0.2, width = 0.8,
        name = function() return AllView() and L["Selected only"] or L["All phrases"] end,
        func = function()
            showAll[poolId] = not AllView() or nil
            Addon:BumpConfigView()
            LibStub("AceConfigRegistry-3.0"):NotifyChange("AutoSay")
        end,
    }
    args.viewEmpty = {
        type = "description", order = 0.3, width = "full",
        hidden = function() return AllView() or next(Selected()) ~= nil end,
        name = "|cFFFFD100" .. L["Nothing selected hint"] .. "|r",
    }

    args.emptyNotice = {
        type = "description", order = 0.4, width = "full",
        name = EmptyPoolNotice(pool, channels),
    }

    -- Greyed rows are gated elsewhere - point at the tab that re-activates them
    if not Phrases.IsMPlus(list.kind) then
        args.tagNote = {
            type = "description", order = 0.5, fontSize = "small",
            name = "|cFF888888" .. L["Tag navigation note"] .. "|r",
        }
    end

    local sections = Phrases.Sections(pool)

    -- Everything starts folded: fifteen sections open on Classic pushed the rest of
    -- the list, and the custom-message boxes below it, off the visible area
    shownStyle[poolId] = shownStyle[poolId] or {}
    local open = shownStyle[poolId]

    local order = 1
    for _, section in ipairs(sections) do
        local style, entries = section.id, section.entries
        local label
        if style == "classic" then
            label = L["Classic"]
        elseif style == "timeofday" then
            label = L["Time of day"]
        else
            label = L["Style " .. style]
        end

        local folded = function() return #sections > 1 and not open[style] end

        -- Pools without style phrases (guild login greetings) get a plain list, no accordion
        if #sections > 1 then
            args["head_" .. style] = {
                type = "execute", order = order, width = "full",
                dialogControl = "AutoSayCollapse",
                hidden = function() return not AllView() end,
                -- The leading "-"/"+" is the fold-state contract: AutoSayCollapse
                -- strips it and renders it as the [-]/[+] expand icon.
                -- "active right now / whole category" either way: with the section folded
                -- this count is the only thing saying whether a style is on, half on, or
                -- off, and "17 phrases" answered none of those. In the matrix a phrase
                -- counts as active when at least one channel can currently send it.
                name = function()
                    local active = Phrases.CountSendable(Addon.db.profile, list, entries)
                    local colour = (active == 0 and "|cFF888888")
                        or (active == #entries and "|cFF00FF00")
                        or "|cFFFFD100"
                    return string.format("%s %s  %s(%d/%d)|r",
                        open[style] and "-" or "+", label, colour, active, #entries)
                end,
                func = function()
                    open[style] = not open[style]
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("AutoSay")
                end,
            }
            order = order + 1

            -- Only inside an opened section of All phrases: the way to take one style into or
            -- out of this occasion alone, where the Style page switches it everywhere.
            -- Each greys once there is nothing left for it to do.
            local sectionHidden = function() return not AllView() or folded() end
            local function SetSection(val)
                Phrases.SetRows(Addon.db.profile, list, entries, val)
                Addon:SettingsChanged()
            end
            local function AnyIs(val) return Phrases.AnyRowIs(Addon.db.profile, list, entries, val) end
            args["all_" .. style] = {
                type = "execute", order = order, width = 0.7,
                name = L["Enable all"], desc = L["Tick every phrase of this section"],
                hidden = sectionHidden,
                disabled = function() return not AnyIs(false) end,
                func = function() SetSection(true) end,
            }
            args["none_" .. style] = {
                type = "execute", order = order + 0.1, width = 0.7,
                name = L["Disable all"], desc = L["Untick every phrase of this section"],
                hidden = sectionHidden,
                disabled = function() return not AnyIs(true) end,
                func = function() SetSection(false) end,
            }
            AddRowBreak(args, "allrow_" .. style, order + 0.2, sectionHidden)
            order = order + 1
        end

        for _, msg in ipairs(entries) do
            local plainLabel = PresetLabel(msg)
            local taggedLabel = PresetLabel(msg, msg.style and L["Style " .. msg.style])
            local rowHidden = function()
                if AllView() then return folded() end
                return not Selected()[msg.key]
            end
            local pin = PinCell(order, function() return msg.text end, rowHidden)
            pin.width, pin.relWidth = "relative", 0.06
            args["pin_" .. msg.key] = pin
            args["m_" .. msg.key] = {
                type = "toggle",
                name = function() return AllView() and plainLabel or taggedLabel end,
                order = order + 0.5,
                -- One column: tags must be readable without hovering, folding beats truncation
                -- Relative widths keep star and phrase on one line, and leave no room for the next star
                width = "relative", relWidth = 0.92,
                hidden = rowHidden,
                -- Greyed out, not gone, while no channel could send it
                disabled = function() return not Phrases.RowActive(Addon.db.profile, list, msg) end,
                tristate = #channels > 1,
                get = function() return Phrases.RowState(Addon.db.profile, list, msg) end,
                -- AceGUI cycles a tristate box ticked -> mixed -> clear, so nil means clear here
                set = function(_, val) Phrases.SetRows(Addon.db.profile, list, { msg }, val == true) end,
            }
            order = order + 1
        end
    end

    return args
end

-- Build a custom message list UI group for any message type
-- Pre-allocates all MAX_CUSTOM_MESSAGES slots with hidden functions
-- so that add/delete dynamically shows/hides entries via NotifyChange.
local function BuildCustomMessageList(channel, customsKey, labelKey, poolKind)
    local args = {}

    -- Header showing count
    args.header = {
        type = "description",
        name = function()
            local n = #(Addon.db.profile[channel][customsKey] or {})
            return L[labelKey] .. " (" .. n .. "/" .. MAX_CUSTOM_MESSAGES .. ")"
        end,
        order = 1,
        fontSize = "medium",
    }

    -- Pre-allocate all possible message slots (hidden when idx > current count)
    for i = 1, MAX_CUSTOM_MESSAGES do
        local idx = i
        local baseOrder = 10 + (i - 1) * 3

        args["pin_" .. idx] = PinCell(baseOrder - 0.5, function()
            local entry = (Addon.db.profile[channel][customsKey] or {})[idx]
            return entry and entry.text
        end)
        args["toggle_" .. idx] = {
            type = "toggle",
            name = function()
                local entry = (Addon.db.profile[channel][customsKey] or {})[idx]
                return entry and entry.text or ""
            end,
            order = baseOrder,
            width = 2.35,
            hidden = function()
                return idx > #(Addon.db.profile[channel][customsKey] or {})
            end,
            -- Greyed by the same rules as a preset row: the switch governing this pool,
            -- the channel's own switch, and for a {role} text the role master switch
            disabled = function()
                local entry = (Addon.db.profile[channel][customsKey] or {})[idx]
                if not entry or not entry.text then return false end
                return not PhraseActive({ key = "custom", text = entry.text }, poolKind, channel)
            end,
            get = function()
                local entry = (Addon.db.profile[channel][customsKey] or {})[idx]
                return entry and entry.enabled or false
            end,
            set = function(_, val)
                local entry = (Addon.db.profile[channel][customsKey] or {})[idx]
                if entry then entry.enabled = val end
            end,
        }

        args["delete_" .. idx] = {
            type = "execute",
            name = L["Delete"],
            order = baseOrder + 1,
            width = 0.5,
            hidden = function()
                return idx > #(Addon.db.profile[channel][customsKey] or {})
            end,
            func = function()
                local list = Addon.db.profile[channel][customsKey]
                if list then
                    table.remove(list, idx)
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("AutoSay")
                end
            end,
        }
    end

    -- New message input — pressing Okay/Enter directly adds the message
    args.newMessageInput = {
        type = "input",
        name = L["Add"],
        order = 10 + MAX_CUSTOM_MESSAGES * 3,
        width = "full",
        hidden = function()
            return #(Addon.db.profile[channel][customsKey] or {}) >= MAX_CUSTOM_MESSAGES
        end,
        validate = function(_, val)
            -- SendChatMessage errors out above 255 bytes
            if val and #val > 255 then return L["Message is too long (max 255 characters)"] end
            return true
        end,
        get = function() return "" end,
        set = function(_, val)
            if val and val ~= "" then
                if channel ~= "mythicplus" then Addon:WarnMPlusTokens(val) end
                local list = Addon.db.profile[channel][customsKey]
                if not list then
                    list = {}
                    Addon.db.profile[channel][customsKey] = list
                end
                if #list < MAX_CUSTOM_MESSAGES then
                    table.insert(list, { text = val, enabled = true })
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("AutoSay")
                end
            end
        end,
    }

    return args
end

local function BuildSharedCustomList(channels, customsKey, labelKey)
    local list = channels.list
    local args = {
        header = {
            type = "description", order = 1, fontSize = "medium",
            name = function()
                return string.format("%s (%d/%d)", L[labelKey],
                    #Phrases.OwnTexts(Addon.db.profile, list), MAX_CUSTOM_MESSAGES)
            end,
        },
    }
    -- A slot for every line the per-channel lists can hold between them: lists written
    -- apart before they were shared can add up to more than one list's cap
    local slots = #channels * MAX_CUSTOM_MESSAGES
    for i = 1, slots do
        local idx = i
        local baseOrder = 10 + (i - 1) * 3
        local function Text() return Phrases.OwnTexts(Addon.db.profile, list)[idx] end
        local function Hidden() return Text() == nil end
        args["pin_" .. idx] = PinCell(baseOrder - 0.5, Text)
        args["toggle_" .. idx] = {
            type = "toggle", order = baseOrder, width = 2.35,
            name = function() return Text() or "" end,
            hidden = Hidden,
            disabled = function()
                local text = Text()
                if not text then return false end
                return not Phrases.RowActive(Addon.db.profile, list, { key = "custom", text = text })
            end,
            -- Mixed while a line written before the lists were shared is on in some chats only
            tristate = true,
            get = function() return Phrases.OwnState(Addon.db.profile, list, Text()) end,
            -- Ticking makes the line go out in every chat, so a chat that lacks it gets a copy.
            -- All chats or none, as with Add: a full list leaves the row as it was.
            set = function(_, val)
                if not Phrases.SetOwn(Addon.db.profile, list, Text(), val == true) then
                    Addon:Print(L["Own lines full"])
                end
            end,
        }
        args["delete_" .. idx] = {
            type = "execute", order = baseOrder + 1, width = 0.5,
            name = L["Delete"],
            hidden = Hidden,
            func = function()
                Phrases.DeleteOwn(Addon.db.profile, list, Text())
                Addon:SettingsChanged()
            end,
        }
    end
    args.newMessageInput = {
        type = "input", order = 10 + slots * 3, width = "full",
        name = L["Add"],
        hidden = function()
            return #Phrases.OwnTexts(Addon.db.profile, list) >= MAX_CUSTOM_MESSAGES
        end,
        validate = function(_, val)
            -- SendChatMessage errors out above 255 bytes
            if val and #val > 255 then return L["Message is too long (max 255 characters)"] end
            return true
        end,
        get = function() return "" end,
        set = function(_, val)
            if not val or val == "" then return end
            if not Phrases.SetOwn(Addon.db.profile, list, val, true) then
                Addon:Print(L["Own lines full"])
                return
            end
            Addon:WarnMPlusTokens(val)
            Addon:SettingsChanged()
        end,
    }
    return args
end

local function AddCustomGroups(args, channels, customsKey, labelKey, order)
    args.customShared = {
        type = "group", inline = true, order = order,
        name = L["My own lines"],
        args = BuildSharedCustomList(channels, customsKey, labelKey),
    }
end

-- Tooltip body of a style bundle button: its phrases, one line per AutoSay.StylePools header
-- (both completion pools share the "Completion" header, so they merge into a single line).
-- Cached per style - eight multi-line listings are not worth building for a tooltip nobody hovers.
-- Class names in their own colours. The list is built once from the API rather than
-- hardcoded, so a class Blizzard adds later needs no edit here.
local classNameCache
local function ClassLabel(token)
    if not classNameCache then
        classNameCache = {}
        for i = 1, (GetNumClasses and GetNumClasses() or 0) do
            local name, file = GetClassInfo(i)
            if name and file then classNameCache[file] = name end
        end
    end
    local name = classNameCache[token] or token
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    return color and color:WrapTextInColorCode(name) or name
end

local function StyleCounts(style) return Phrases.StyleCounts(Addon.db.profile, style) end

local bundleDescCache = {}
local function BundleDesc(style)
    local desc = bundleDescCache[style]
    if desc then return desc end

    -- Counts, not the phrases themselves: a bundle holds dozens of lines, and a tooltip
    -- that listed them buried the one thing the button had to say. The phrases live on the
    -- Group, Guild and Mythic+ tabs, where they can be read and ticked one at a time.
    local lines = {}
    for j, item in ipairs(Phrases.StyleHeaders(style)) do
        lines[j] = "|cFFFFD100" .. L[item.header] .. ":|r " .. string.format(L["%d phrases"], item.count)
    end

    -- Only what the row cannot show: the name is already coloured by how much of the set
    -- is on, and the counts beside it give the exact numbers
    desc = L["Style " .. style .. " voice"] .. "\n\n" .. table.concat(lines, "\n")
    bundleDescCache[style] = desc
    return desc
end

local Kit = { Pages = {} }
AutoSay.ConfigKit = Kit
Kit.TagSuffix = TagSuffix
Kit.groupChannelKeys = groupChannelKeys
Kit.MatrixChannels = MatrixChannels
Kit.ChannelIsOff = ChannelIsOff
Kit.ChannelOffNotice = ChannelOffNotice
Kit.MythicPlusPartyNotice = MythicPlusPartyNotice
Kit.AddCaptionRow = AddCaptionRow
Kit.AddMatrixRow = AddMatrixRow
Kit.BuildMessageMatrix = BuildMessageMatrix
Kit.BuildCustomMessageList = BuildCustomMessageList
Kit.AddCustomGroups = AddCustomGroups
Kit.ClassLabel = ClassLabel
Kit.StyleCounts = StyleCounts
Kit.BundleDesc = BundleDesc
