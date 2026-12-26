-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
local UI = LibStub("LibVelvet-1.0")
local W, Phrases = AutoSay.Window, AutoSay.Phrases
local T, GAP, PAD = UI.T, UI.GAP, UI.PAD

local GROUP = { "party", "raid", "instance" }

local function profile() return Addon.db.profile end

--- A checkbox bound to one field of a settings table, for example field("social", "listen")
local function field(section, name, label, tip, opts)
    opts = opts or {}
    opts.tip = tip
    W.Check(section .. "." .. name, label, profile()[section][name] and true or false, function(on)
        profile()[section][name] = on
        W.Refresh()
    end, opts)
end

---------------------------------------------------------------------------
-- Quick setup
---------------------------------------------------------------------------

local CHATS = {
    { "party", L["Party"], L["Send greetings and goodbyes in party chat"] },
    { "mythicplus", L["Mythic+"], L["Send key announcement in party chat when group is full"] },
    { "raid", L["Raid"], L["Send greetings and goodbyes in raid chat"] },
    { "instance", L["Instance"], L["Send greetings and goodbyes in instance chat"] },
    { "guild", L["Guild"], L["Send greetings and goodbyes to guild chat"] },
}

local function mainStyleName()
    local id = profile().mainStyle
    return id and W.StyleLabel(id) or L["Custom mix"]
end

local function styleInWords()
    local names = {}
    for _, id in ipairs(AutoSay.MessageStyles) do
        if id ~= profile().mainStyle then
            local _, selected = Phrases.StyleCounts(profile(), id)
            if selected > 0 then names[#names + 1] = W.StyleLabel(id) end
        end
    end
    if #names == 0 then return mainStyleName() end
    return (profile().mainStyle and L["Style with some"] or L["Style mix of"]):format(mainStyleName(), table.concat(names, ", "))
end

local function drawAsk()
    local confirm = profile().confirm
    W.Check("confirm", L["Ask before sending"], confirm.enabled, function(on) Addon:SetConfirmEnabled(on) end,
        { tip = L["Ask before sending desc"], note = L["Ask before sending note"] })
    if not confirm.enabled then return end
    W.Slider("timeout", L["Panel timeout"], confirm.timeout, 10, 120, 5, "%d", function(value) profile().confirm.timeout = value end,
        { tip = L["Panel timeout desc"] })
    W.Buttons({
        { "movePanel", L["Move panel"], function() Addon:PreviewConfirmPanel() end, { tip = L["Move panel desc"] } },
        { "resetPanel", L["Reset panel position"], function() Addon:ResetConfirmPanelPosition() end, { tip = L["Reset panel position desc"] } },
    })
end

local LABEL_W = 132

local function drawPreview()
    W.Box(L["What people will see"])
    local lines, notes = Addon:PreviewLines()
    W.Button("again", L["Show other lines"], W.CONTENT_W - PAD, W.y - 35, function()
        Addon:PreviewLines(true)
        W.Refresh()
    end, { right = true, off = #lines == 0 })
    for _, line in ipairs(lines) do
        W.Text(line.label, PAD, W.y, LABEL_W, T.muted)
        local color = Addon.ChannelColor[line.chat]
        local text = line.text and ("%s[%s]|r |cFFB8BCC7%s|r %s%s|r"):format(color, L[line.chat], L["Preview you"], color, line.text)
            or L["Preview empty"]
        local shown = W.Text(text, PAD + LABEL_W, W.y, W.INNER_W - LABEL_W, line.text and T.text or T.tick)
        W.y = W.y + math.ceil(shown:GetStringHeight()) + 7
    end
    if #lines > 0 then
        W.y = W.y + 2
        W.Note(L["Preview sample note"])
    end
    for _, note in ipairs(notes) do W.Note(note, (#lines == 0 or note == L["Preview ask note"]) and T.tick or T.text) end
    W.EndBox()
end

W.AddPage("general", { title = L["Quick setup"], draw = function()
    local p = profile()
    W.y = 2
    W.Check("enabled", L["Enable addon"], p.enabled, function(on)
        profile().enabled = on
        W.Refresh()
    end, { x = 2 })
    W.y = W.y + 2

    W.Box(L["Where to talk"])
    local step = math.floor(W.INNER_W / #CHATS)
    for i, chat in ipairs(CHATS) do
        W.CheckAt("chat." .. chat[1], chat[2], PAD + (i - 1) * step, W.y, p[chat[1]].enabled and true or false, function(on)
            profile()[chat[1]].enabled = on
            W.Refresh()
        end, { tip = chat[3] })
    end
    W.y = W.y + 26
    if p.instance.enabled then
        field("instance", "skipRaidGroups", L["Skip LFR and battlegrounds"], L["Skip LFR and battlegrounds desc"])
    end
    W.EndBox()

    W.Box(L["How to talk"])
    local change = W.Button("changeStyle", L["Change"], W.CONTENT_W - PAD, W.y, function() W.ShowPage("style") end, { right = true, tip = L["Mix in desc"] })
    W.Text(L["Style"], PAD, W.y + 5, nil, T.muted)
    local words = W.Text(styleInWords(), PAD + 44, W.y + 5, W.INNER_W - 44 - change:GetWidth() - PAD)
    W.y = W.y + math.max(22, math.ceil(words:GetStringHeight()) + 5) + GAP
    field("social", "rolePhrases", L["Role-based phrases"] .. "  |A:roleicon-tiny-tank:14:14|a|A:roleicon-tiny-healer:14:14|a|A:roleicon-tiny-dps:14:14|a", L["Role-based phrases desc"])
    field("social", "timeOfDay", L["Time-of-day phrases"], L["Time-of-day phrases desc"])
    drawAsk()
    W.EndBox()

    drawPreview()
end })

---------------------------------------------------------------------------
-- Style
---------------------------------------------------------------------------

local classNames
local function classLabel(token)
    if not classNames then
        classNames = {}
        for i = 1, (GetNumClasses and GetNumClasses() or 0) do
            local name, file = GetClassInfo(i)
            if name and file then classNames[file] = name end
        end
    end
    local name = classNames[token] or token
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    return color and color:WrapTextInColorCode(name) or name, name
end

local function styleTip(style)
    local lines = { L["Style " .. style .. " voice"], "" }
    for _, item in ipairs(Phrases.StyleHeaders(style)) do
        lines[#lines + 1] = "|cFFFFD100" .. L[item.header] .. ":|r " .. L["%d phrases"]:format(item.count)
    end
    local tokens = AutoSay.StyleClasses[style]
    if tokens then
        local names = {}
        for i, token in ipairs(tokens) do
            local shown, plain = classLabel(token)
            names[i] = { shown = shown, plain = plain }
        end
        table.sort(names, function(a, b) return a.plain < b.plain end)
        for i, name in ipairs(names) do names[i] = name.shown end
        lines[#lines + 1] = ""
        lines[#lines + 1] = "|cFF808080" .. L["Class flavour"] .. ":|r " .. table.concat(names, ", ")
    end
    local _, selected, sendable = Phrases.StyleCounts(profile(), style)
    if sendable < selected then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "|cFFFF7F3F" .. L["%d sendable now"]:format(sendable) .. "|r"
    end
    return table.concat(lines, "\n")
end

local function pickMainStyle(id)
    if id == "custom" then
        Addon:SetMainStyle(nil)
        return W.Refresh()
    end
    W.Ask({
        title = L["Main style"] .. ": " .. W.StyleLabel(id), text = L["Main style confirm"], yes = L["Switch"],
        accept = function()
            Addon:SetMainStyle(id)
            W.Refresh()
        end,
    })
    return false
end

W.AddPage("style", { title = L["Style"], draw = function()
    W.Box(L["Main style"])
    local options = { { text = L["Custom mix"], value = "custom" } }
    for _, id in ipairs(AutoSay.MessageStyles) do options[#options + 1] = { text = W.StyleLabel(id), value = id } end
    local main = profile().mainStyle
    W.Dropdown("mainStyle", PAD, W.y, 200, options, main or "custom", pickMainStyle)
    W.y = W.y + 22 + GAP
    if main then W.Note(L["Style " .. main .. " voice"], T.text) end
    W.Note(L["Main style desc"])
    W.EndBox()

    W.Box(L["Message style bundles"])
    W.Note(L["Style bundle desc"])
    local step, top = W.INNER_W / 2, W.y
    local half = math.ceil(#AutoSay.MessageStyles / 2)
    for i, style in ipairs(AutoSay.MessageStyles) do
        local total, selected, _, full = Phrases.StyleCounts(profile(), style)
        local state
        if full then state = true elseif selected == 0 then state = false end
        local column, line = math.floor((i - 1) / half), (i - 1) % half
        W.CheckAt("style." .. style, W.StyleLabel(style), PAD + column * step, top + line * 26, state, function(on)
            Addon:ApplyStyleBundle(style, false, on)
        end, { tip = function() return styleTip(style) end })
        W.Text(("%d / %d"):format(selected, total), PAD + column * step + 130, top + line * 26 + 4, nil, selected > 0 and T.text or T.muted)
    end
    W.y = top + half * 26 + 2
    W.EndBox()
end })

---------------------------------------------------------------------------
-- Behaviour
---------------------------------------------------------------------------

local function number(key, section, name, label, min, max, step, format, tip)
    local function settings() return section and profile()[section] or profile() end
    W.Slider(key, label, settings()[name], min, max, step, format, function(value) settings()[name] = value end, { tip = tip })
end

local function askReset()
    W.Ask({ title = L["Reset to Defaults"], text = L["Reset defaults confirm"], yes = L["Reset"], accept = function() Addon:ResetToDefaults() end })
end

W.AddPage("social", { title = L["Behaviour"], draw = function()
    W.Box(L["Timing"])
    number("messageDelay", nil, "messageDelay", L["Message delay"], 0, 10, 0.5, L["%.1f sec"], L["Delay before sending message (seconds)"])
    number("cooldown", nil, "cooldown", L["Cooldown"], 0, 60, 1, L["%d sec"], L["Minimum time between messages (seconds)"])
    field("social", "typingDelay", L["Human typing delay"], L["Delay messages as if typed by hand"], { note = L["Human typing delay example"] })
    field("social", "lowercaseFirst", L["Lowercase first letter"], L["Lowercase first letter desc"])
    W.EndBox()

    W.Box(L["Limits"])
    number("budget", "social", "budgetPerHour", L["Hourly message budget"], 4, 30, 1, "%d", L["Maximum automatic messages per hour, all triggers combined"])
    number("person", "social", "personCooldownHours", L["Per-person cooldown (hours)"], 1, 24, 1, L["%d h"], L["Do not target the same player more often than this"])
    field("social", "listen", L["Social listening"], L["Social listening example"], { note = L["Skip a message if someone else already said it"] })
    W.EndBox()

    W.Box(L["Guild"])
    field("social", "guildGrats", L["Congratulate guild achievements"], L["Send grats when a guild member earns an achievement"])
    field("social", "guildWelcome", L["Welcome new guild members"], L["Greet players who join the guild (max 2 per hour, once per player)"])
    W.EndBox()

    W.Box(L["Advanced"])
    W.Check("minimap", L["Show minimap icon"], not profile().minimap.hide, function(on)
        Addon:SetMinimapShown(on)
        W.Refresh()
    end, { tip = L["Show or hide the minimap button"] })
    W.Check("simulation", L["Enable Test Mode"], profile().testMode, function(on) Addon:SetSimulation(on) end, { tip = L["Enable test mode desc"] })
    W.Buttons({
        { "resetWindow", L["Reset window position"], W.ResetPosition, { tip = L["Reset window position desc"] } },
        { "resetDefaults", L["Reset to Defaults"], askReset, { tip = L["Reset defaults desc"] } },
    })
    W.EndBox()
end })

---------------------------------------------------------------------------
-- Group
---------------------------------------------------------------------------

local COLUMN_W = 66
local GRID = {
    { "onSelfJoin", L["Greet when I join"], { party = L["Send greeting when you join a party"], raid = L["Send greeting when you join a raid"], instance = L["Send greeting once after you zone into the instance"] } },
    { "includeGroupNames", L["Name the group when I join"], L["Add names of current group members to the greeting"], "onSelfJoin" },
    { "onOthersJoin", L["Greet when someone joins"], { party = L["Send greeting when others join your party"], raid = L["Send greeting when others join your raid"], instance = L["Send greeting when others join your instance group"] } },
    { "onOthersJoinLeaderOnly", L["Only if leader"], { party = L["Only greet newcomers when you are the party leader"], raid = L["Only greet newcomers when you are the raid leader"], instance = L["Only greet newcomers when you are the group leader"] }, "onOthersJoin" },
    { "includeNames", L["Name whoever joined"], L["Add joined player names to the greeting"], "onOthersJoin" },
    { "sendGoodbye", L["Send goodbye on leave"], { party = L["Send goodbye when leaving party"], raid = L["Send goodbye when leaving raid"], instance = L["Send goodbye when leaving instance group"] } },
    { "sendGoodbyeOnRunEnd", L["Send goodbye when the run ends"], L["Send goodbye when the run ends desc"] },
    { "onReconnect", L["On reconnect"], { party = L["Send greeting when you reconnect to party"], raid = L["Send greeting when you reconnect to raid"] } },
}

local function columnX(i) return W.CONTENT_W - PAD - (#GROUP - i + 1) * COLUMN_W end

local function offNotice(keys)
    local off = Phrases.OffChannels(profile(), keys)
    if #off > 0 then W.Note(L["Channel off notice"]:format(W.ChatNames(off)), T.tick) end
end

W.AddPage("group", { title = L["Group"], draw = function()
    local p = profile()
    W.Box(L["Group"])
    W.Note(L["Group overview"])
    offNotice(GROUP)
    for i, key in ipairs(GROUP) do
        local off = Phrases.ChannelIsOff(p, key)
        local head = W.Text(off and W.ChatNames({ key }) .. "\n" .. L["channel off"] or W.ChatNames({ key }), columnX(i), W.y, COLUMN_W, off and T.muted or T.title)
        head:SetJustifyH("CENTER")
    end
    W.y = W.y + (#Phrases.OffChannels(p, GROUP) > 0 and 32 or 20)
    for _, row in ipairs(GRID) do
        local name, label, tip, parent = unpack(row)
        local anyOn, blank = false, nil
        for i, key in ipairs(GROUP) do
            local cellTip = type(tip) == "table" and tip[key] or type(tip) == "string" and tip
            if cellTip then
                local settings = p[key]
                local off = Phrases.ChannelIsOff(p, key) or (parent ~= nil and not settings[parent])
                anyOn = anyOn or not off
                W.CheckAt("group." .. name .. "." .. key, "", columnX(i) + (COLUMN_W - 18) / 2, W.y, settings[name] and true or false, function(on)
                    profile()[key][name] = on
                    W.Refresh()
                end, {
                    title = W.ChatNames({ key }) .. ": " .. label, tip = cellTip, off = off,
                })
            else
                blank = i
            end
        end
        if blank then
            local on = anyOn and not Phrases.ChannelIsOff(p, GROUP[blank])
            W.Text("-", columnX(blank), W.y + 4, COLUMN_W, on and T.muted or W.OFF):SetJustifyH("CENTER")
        end
        W.Text(label, parent and PAD + 18 or PAD, W.y + 4, nil, anyOn and T.text or W.OFF)
        W.y = W.y + 26
    end
    W.EndBox()
end })

local function groupList(key, title, enabledKey, pool, channels, trigger, ownNote)
    W.AddListPage(key, { title = title, parent = "group" }, {
        list = Phrases.NewList(channels, enabledKey), pool = pool, trigger = trigger, ownNote = ownNote,
    })
end

groupList("greetingsSelf", L["When I join"], "enabledGreetingsSelf", AutoSay.Greetings, GROUP, L["Greet when I join"], L["Own lines shared note"])
groupList("greetingsOthers", L["When someone joins"], "enabledGreetingsOthers", AutoSay.Greetings, GROUP, L["Greet when someone joins"], L["Own lines shared note"])
groupList("goodbyes", L["Goodbyes"], "enabledGoodbyes", AutoSay.Goodbyes, GROUP, L["Send goodbye on leave"])
groupList("reconnects", L["Reconnects"], "enabledReconnects", AutoSay.Reconnects, { "party", "raid" }, L["On reconnect"])

---------------------------------------------------------------------------
-- Guild
---------------------------------------------------------------------------

local function guildLogin() field("guild", "onSelfJoin", L["On login"], L["Send greeting when you log in"]) end
local function guildLogout() field("guild", "sendGoodbye", L["On logout"], L["Send goodbye when you log out"]) end

local function inBox(title, draw)
    return function()
        W.Box(title)
        draw()
        W.EndBox()
    end
end

W.AddPage("guild", {
    title = L["Guild"],
    shown = function() return profile().guild.enabled end,
    draw = inBox(L["Guild"], function()
        W.Note(L["Guild overview"])
        guildLogin()
        guildLogout()
    end),
})
W.AddListPage("guildGreetings", { title = L["Greetings"], parent = "guild" }, {
    list = Phrases.NewList({ "guild" }, "enabledGreetingsSelf"), pool = AutoSay.Greetings, trigger = L["On login"], top = inBox(L["When to talk"], guildLogin),
})
W.AddListPage("guildGoodbyes", { title = L["Goodbyes"], parent = "guild" }, {
    list = Phrases.NewList({ "guild" }, "enabledGoodbyes"), pool = AutoSay.Goodbyes, trigger = L["On logout"], top = inBox(L["When to talk"], guildLogout),
})

---------------------------------------------------------------------------
-- Mythic+
---------------------------------------------------------------------------

local function dungeonNames()
    local useClient = profile().mythicplus.useClientLanguage
    local names = {}
    for id, english in pairs(AutoSay.DungeonNames) do
        names[#names + 1] = useClient and C_ChallengeMode.GetMapUIInfo(id) or english
    end
    table.sort(names)
    return L["Use client language for dungeon names desc"] .. "\n\n" .. table.concat(names, "\n")
end

W.AddPage("mythicplus", {
    title = L["Mythic+"],
    shown = function() return profile().mythicplus.enabled end,
    draw = function()
        W.Box(L["Group Ready"])
        W.Note(L["Mythic+ overview"])
        offNotice({ "party" })
        field("mythicplus", "announceOnFull", L["Announce when group is full"], L["Send a message when your M+ group reaches 5 players"], { note = L["M+ how it works"] })
        field("mythicplus", "announceOnStart", L["Announce at key start"], L["Announce at key start desc"], { note = L["Leader only note"] })
        field("mythicplus", "includeKeyLevel", L["Include key level"], L["Include key level desc"])
        field("mythicplus", "useClientLanguage", L["Use client language for dungeon names"], dungeonNames)
        W.EndBox()
        W.Box(L["End of the run"])
        field("mythicplus", "completionTimedEnabled", L["Send message when timed"], L["Send message when timed desc"])
        field("mythicplus", "completionDepletedEnabled", L["Send message when depleted"], L["Send message when depleted desc"])
        W.EndBox()
    end,
})

local function keyList(key, title, enabledKey, pool, trigger, hint)
    W.AddListPage(key, { title = title, parent = "mythicplus" }, {
        list = Phrases.NewList({ "mythicplus" }, enabledKey), pool = pool, trigger = trigger, hint = hint,
    })
end

keyList("groupReady", L["Group Ready"], "enabledKeyAnnounce", AutoSay.KeyAnnounce, L["Announce when group is full"], L["Placeholder hint"])
keyList("timedRun", L["Timed run"], "enabledCompletionTimed", AutoSay.CompletionTimed, L["Send message when timed"], L["Completion placeholder hint"])
keyList("depletedRun", L["Depleted run"], "enabledCompletionDepleted", AutoSay.CompletionDepleted, L["Send message when depleted"], L["Completion placeholder hint"])

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------

local function profileRow(label, note, control)
    W.Text(label, PAD, W.y + 5, nil, T.text)
    control(PAD + 120)
    W.y = W.y + 22 + 5
    W.Note(note, T.muted, PAD + 120)
end

W.AddPage("profiles", { title = L["Profiles"], draw = function()
    local db = Addon.db
    W.Box(L["Profiles"])
    W.Note(L["Profiles intro"])
    profileRow(L["Profile use"], L["Profile use note"], function(x)
        W.Dropdown("profile", x, W.y, 260, Addon:ProfileOptions(true), db:GetCurrentProfile(), function(name)
            db:SetProfile(name)
            W.Say(L["Profile in use"]:format(name))
        end)
    end)
    profileRow(L["Profile new"], L["Profile new note"], function(x)
        local input
        local function create(name)
            name = name:match("^%s*(.-)%s*$")
            if name == "" then return end
            input:SetText("")
            input:ClearFocus()
            db:SetProfile(name)
            W.Say(L["Profile in use"]:format(name))
        end
        input = W.Input("newProfile", x, W.y, 260, L["Profile name"], create)
        W.Button("createProfile", L["Create"], x + 260 + GAP, W.y, function() create(input:GetText()) end)
    end)
    local others = Addon:ProfileOptions(false)
    local none = #others == 0
    profileRow(L["Profile copy"], L["Profile copy note"], function(x)
        W.Dropdown("copyProfile", x, W.y, 260, others, nil, function(name)
            W.Ask({
                title = L["Profile copy title"]:format(name), text = L["Profile copy confirm"], yes = L["Copy"],
                accept = function()
                    db:CopyProfile(name)
                    W.Say(L["Profile copied"]:format(name))
                end,
            })
            return false
        end, { off = none, placeholder = none and L["No other profile"] or L["Choose a profile"] })
    end)
    profileRow(L["Profile delete"], L["Profile delete note"], function(x)
        W.Dropdown("deleteProfile", x, W.y, 260, others, nil, function(name)
            W.Ask({
                title = L["Profile delete title"]:format(name), text = L["Profile delete confirm"], yes = L["Delete"],
                accept = function()
                    db:DeleteProfile(name)
                    W.Say(L["Profile deleted"]:format(name))
                    W.Refresh()
                end,
            })
            return false
        end, { off = none, placeholder = none and L["No other profile"] or L["Choose a profile"] })
    end)
    profileRow(L["Profile reset"], L["Profile reset note"], function(x)
        W.Button("resetProfile", L["Reset to Defaults"], x, W.y, function()
            W.Ask({
                title = L["Reset to Defaults"], text = L["Reset defaults confirm"], yes = L["Reset"],
                accept = function()
                    db:ResetProfile()
                    W.Say(L["Profile was reset"])
                end,
            })
        end)
    end)
    W.EndBox()
end })

---------------------------------------------------------------------------
-- Simulation
---------------------------------------------------------------------------

local function statusText()
    local grey, green, orange = "|cFF888888", "|cFF00FF00", "|cFFFF8800"
    local function cooldown(last)
        local left = math.max(0, profile().cooldown - (GetTime() - last))
        return left > 0 and ("%s%.1fs|r"):format(orange, left) or green .. L["Status ready"] .. "|r"
    end
    return table.concat({
        L["Status group"]:format(Addon.testState.simulatedGroupType and "|cFFFFFF00" .. Addon.testState.simulatedGroupType .. "|r" or grey .. L["Status none"] .. "|r"),
        L["Status cooldown"]:format(cooldown(Addon.state.lastGroupMessageTime), cooldown(Addon.state.lastGuildMessageTime)),
    }, "\n")
end

local function simulate(method)
    return function()
        Addon[method](Addon)
        W.Refresh()
    end
end

W.AddPage("testMode", {
    title = L["Test Mode"],
    shown = function() return profile().testMode end,
    draw = function()
        local state = Addon.testState
        W.Box(L["Test Mode"])
        W.Note(L["Test mode description"])
        W.EndBox()
        local off = not profile().enabled
        local noGroup = off or not state.simulatedGroupType
        W.Box(L["Party"] .. " / " .. L["Raid"])
        W.Buttons({
            { "simParty", L["Join Party"], simulate("TestJoinParty"), { tip = L["Simulate joining a party"], off = off } },
            { "simRaid", L["Join Raid"], simulate("TestJoinRaid"), { tip = L["Simulate joining a raid"], off = off } },
            { "simInstance", L["Enter Instance"], simulate("TestJoinInstance"), { tip = L["Simulate zoning into an instance group"], off = off } },
        })
        W.Buttons({
            { "simLeave", L["Leave Group"], simulate("TestLeaveGroup"), { tip = L["Simulate leaving current group"], off = noGroup } },
            { "simReconnect", L["Reconnect"], simulate("TestReconnect"), { tip = L["Simulate reconnecting to group"], off = noGroup } },
            { "simPlayer", L["Random Player Joins"], simulate("TestPlayerJoins"), { tip = L["Simulate a random player joining your group"], off = noGroup } },
        })
        if noGroup and not off then W.Note(L["Simulate group first"]) end
        W.EndBox()
        W.Box(L["Guild"])
        W.Buttons({
            { "simGuild", L["Guild Greeting"], simulate("TestGuildGreeting"), { tip = L["Simulate guild login greeting"], off = off } },
            { "simGuildBye", L["Guild Goodbye"], simulate("TestGuildGoodbye"), { tip = L["Simulate guild logout goodbye"], off = off } },
        })
        W.EndBox()
        W.Box(L["Mythic+"])
        W.Text(L["Simulate role"], PAD, W.y + 5)
        W.Dropdown("simRole", PAD + 190, W.y, 140, { { text = L["Leader"], value = "leader" }, { text = L["Joined"], value = "joined" } }, state.mythicPlusRole,
            function(value) state.mythicPlusRole = value end)
        W.y = W.y + 22 + GAP
        W.Note(L["Simulate role desc"])
        W.Buttons({
            { "simFlow", L["Simulate M+ Flow"], simulate("TestMythicPlusFlow"), { tip = L["Simulate M+ flow desc"], off = off } },
            { "simStart", L["Simulate Key Start"], simulate("TestKeyStart"), { tip = L["Simulate key start desc"], off = off } },
            { "simTimed", L["Simulate Timed"], simulate("TestCompletionTimed"), { tip = L["Simulate completing a timed M+ key"], off = off } },
            { "simDepleted", L["Simulate Depleted"], simulate("TestCompletionDepleted"), { tip = L["Simulate completing a depleted M+ key"], off = off } },
        })
        W.EndBox()
        W.Box(L["Simulation context"])
        W.Text(L["Simulate assigned role"], PAD, W.y + 5)
        W.Dropdown("simAssigned", PAD + 190, W.y, 140, { { text = L["Tank"], value = "TANK" }, { text = L["Healer"], value = "HEALER" }, { text = L["DPS"], value = "DAMAGER" } },
            state.simulatedRole, function(value) state.simulatedRole = value end)
        W.y = W.y + 22 + GAP
        W.Note(L["Simulate assigned role desc"])
        W.Check("realTime", L["Use real time"], state.simulatedHour == nil, function(on)
            Addon:SetRealTime(on)
            W.Refresh()
        end, { tip = L["Use real time desc"] })
        W.Slider("hour", L["Simulate hour"], state.simulatedHour or tonumber(date("%H")), 0, 23, 1, "%d:00",
            function(value) state.simulatedHour = value end, { tip = L["Simulate hour desc"], off = state.simulatedHour == nil })
        W.EndBox()
        W.Box(L["Status"])
        W.Note(statusText(), T.text)
        W.Buttons({
            { "simReset", L["Reset Test State"], simulate("TestReset"), { tip = L["Reset all test state and cooldowns"] } },
            { "simRefresh", L["Refresh Status"], W.Refresh, { tip = L["Refresh the status display"] } },
        })
        W.EndBox()
        W.Box(L["Debug"])
        W.Check("debugMode", L["Debug mode"], profile().debugMode, function(on)
            profile().debugMode = on
            W.Refresh()
        end, { tip = L["Show debug messages in chat"] })
        W.Check("sessionLog", L["Record session log"], Addon:LoggingEnabled() and true or false, function(on)
            if on then Addon:StartLogging() else Addon:StopLogging() end
            W.Refresh()
        end, { tip = L["Record session log desc"] })
        W.Buttons({
            { "showLog", L["Copy log"], function() Addon:ShowLogWindow() end, { tip = L["Copy log desc"] } },
            { "clearLog", L["Clear log"], function() Addon:ClearLog() end },
        })
        W.EndBox()
    end,
})

---------------------------------------------------------------------------
-- The AddOns tab of the game settings: a button to the window
---------------------------------------------------------------------------

function Addon:RegisterGameSettings()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then return end
    local panel = CreateFrame("Frame")
    panel:Hide()
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(220, 28)
    open:SetPoint("TOPLEFT", 16, -16)
    open:SetText(L["Open AutoSay settings"])
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        Addon:OpenConfig()
    end)
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 2, -10)
    hint:SetText(L["Open AutoSay settings hint"])
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "AutoSay"))
end

local onInitialize = Addon.OnInitialize
function Addon:OnInitialize()
    onInitialize(self)
    self:RegisterGameSettings()
end
