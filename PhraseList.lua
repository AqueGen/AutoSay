-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local ADDON_NAME, AutoSay = ...
local Addon = LibStub("AceAddon-3.0"):GetAddon(ADDON_NAME)
local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
local UI = LibStub("LibVelvet-1.0")
local W, Phrases = AutoSay.Window, AutoSay.Phrases
local T, GAP, PAD = UI.T, UI.GAP, UI.PAD

local ROW_H, STAR = 22, 16
local STAR_ON, STAR_OFF = "auctionhouse-icon-favorite", "auctionhouse-icon-favorite-off"

local CHAT_LABEL = { party = L["Party"], raid = L["Raid"], instance = L["Instance"], guild = L["Guild"], mythicplus = L["Mythic+"] }

function W.ChatNames(keys)
    local names = {}
    for i, key in ipairs(keys) do names[i] = CHAT_LABEL[key] end
    return table.concat(names, ", ")
end

function W.StyleLabel(id)
    if id == "timeofday" then return L["Time of day"] end
    return L["Style " .. id]
end

local function star(key, x, y, text)
    local button = W.Get("star:" .. key, function(parent)
        local new = CreateFrame("Button", nil, parent)
        new:SetSize(STAR, STAR)
        new:SetHighlightAtlas(STAR_ON, "ADD")
        new:SetScript("OnClick", function(self)
            Addon:SetConfirmPin(self.phrase, not Addon:IsConfirmPinned(self.phrase))
            W.Refresh()
        end)
        return new
    end)
    button.phrase = text
    button:SetNormalAtlas(Addon:IsConfirmPinned(text) and STAR_ON or STAR_OFF)
    W.Tip(button, L["Pinned phrases"], L["Pin tooltip"])
    W.Put(button, x, y)
end

---------------------------------------------------------------------------
-- Own lines
---------------------------------------------------------------------------

local function drawOwn(def)
    -- Belongs to this visit of the page, a text about the input the player is looking at
    local function problem(text)
        def.problem, def.problemEpoch = text, Addon.configViewEpoch
        W.Refresh()
    end
    local p, list = Addon.db.profile, def.list
    local texts = Phrases.OwnTexts(p, list)
    local asks = p.confirm.enabled
    local left = PAD + (asks and STAR + 6 or 0)

    W.Box(L["My own lines"], ("%d / %d"):format(#texts, Phrases.MAX_OWN))
    if def.ownNote then W.Note(def.ownNote) end
    for i, text in ipairs(texts) do
        local off = not Phrases.RowActive(p, list, { key = "custom", text = text })
        local check = W.CheckAt("own" .. i, text, left, W.y + 2, Phrases.OwnState(p, list, text), function(on)
            problem(not Phrases.SetOwn(Addon.db.profile, list, text, on) and L["Own lines full"] or nil)
        end, { off = off, width = W.CONTENT_W - left - 18 - GAP - 70 - PAD })
        if asks then star("own" .. i, PAD, W.y + 3, text) end
        W.Button("own" .. i, L["Delete"], W.CONTENT_W - PAD, W.y, function()
            Phrases.DeleteOwn(Addon.db.profile, list, text)
            problem()
        end, { right = true })
        local height = math.max(18, math.ceil(check.text:GetStringHeight()))
        check.text:ClearAllPoints()
        check.text:SetPoint("TOPLEFT", check, "TOPRIGHT", GAP, height > 18 and -2 or -3)
        W.y = W.y + height + 10
    end

    if #texts < Phrases.MAX_OWN then
        local input
        local function add(text)
            text = text:match("^%s*(.-)%s*$")
            if text == "" then return end
            if #text > Phrases.MAX_BYTES then return problem() end
            if not Phrases.SetOwn(Addon.db.profile, list, text, true) then return problem(L["Own lines full"]) end
            if not Phrases.IsMPlus(list.kind) then Addon:WarnMPlusTokens(text) end
            input:SetText("")
            problem()
        end
        input = W.Input("own", PAD, W.y, W.INNER_W - 70 - GAP, L["Own line hint"], add, function(text)
            if def.problem or def.long or #text > Phrases.MAX_BYTES then problem() end
        end)
        if input.page ~= def.key then
            input.page = def.key
            input:SetText("")
        end
        local size = #input:GetText():match("^%s*(.-)%s*$")
        def.long = size > Phrases.MAX_BYTES
        W.Button("ownAdd", L["Add"], W.CONTENT_W - PAD, W.y, function() add(input:GetText()) end, { right = true, width = 70, off = def.long })
        W.y = W.y + 22 + GAP
        if def.long then W.Note(L["Own line too long"]:format(size, Phrases.MAX_BYTES), T.tick) end
    end
    if def.problem and def.problemEpoch == Addon.configViewEpoch then W.Note(def.problem, T.tick) end
    if def.hint then W.Note(def.hint) end
    W.EndBox()
end

---------------------------------------------------------------------------
-- Ready-made phrases
---------------------------------------------------------------------------

-- Returns true for a line that cannot go out now
local function phraseRow(def, index, msg, tag)
    local p, list = Addon.db.profile, def.list
    local off = not Phrases.RowActive(p, list, msg)
    local asks = p.confirm.enabled
    local left = PAD + (asks and STAR + 6 or 0)
    local label = tag and ("%s  |cFF888888[%s]|r"):format(msg.text, tag) or msg.text
    if asks then star("row" .. index, PAD, W.y + 1, msg.text) end
    W.CheckAt("row" .. index, label, left, W.y, Phrases.RowState(p, list, msg), function(on)
        Phrases.SetRows(Addon.db.profile, list, { msg }, on)
        W.Refresh()
    end, { off = off })
    W.y = W.y + ROW_H
    return off
end

local function drawWhyOff(def)
    local why, chats = Phrases.WhyOff(Addon.db.profile, def.list)
    if why == "chats" then
        W.Note(L["Channel off notice"]:format(W.ChatNames(chats)), T.tick)
    elseif why == "trigger" then
        W.Note(def.top and L["List trigger above"]:format(def.trigger) or L["List trigger off"]:format(def.trigger, W.pages[W.pages[def.key].parent].title), T.tick)
    end
    return why
end

local function selectedKeys(def)
    local epoch = Addon.configViewEpoch
    if def.epoch ~= epoch then
        def.epoch = epoch
        def.keys = Phrases.Selected(Addon.db.profile, def.list, def.pool)
    end
    return def.keys
end

local function styleOptions(def)
    local options = { { text = ("%s (%d)"):format(L["All styles"], #def.pool), value = "" } }
    for _, section in ipairs(def.sections) do
        options[#options + 1] = { text = ("%s (%d)"):format(W.StyleLabel(section.id), #section.entries), value = section.id }
    end
    return options
end

local function drawPhrases(def)
    local p, list = Addon.db.profile, def.list
    local searching = def.query:match("%S") ~= nil
    local sectioned = def.all and not searching
    local shown, count = Phrases.Filter(def.sections, {
        query = def.query, style = def.style, label = W.StyleLabel,
        keys = not def.all and selectedKeys(def) or nil,
    })

    W.Box(L["Ready-made phrases"], searching and L["Found N of M"]:format(count, #def.pool)
        or L["Selected N of M"]:format(Phrases.CountTicked(p, list, def.pool), #def.pool))
    local why = drawWhyOff(def)
    local empty = Phrases.EmptyChannels(p, list, def.pool)
    if #empty > 0 then W.Note(L["Nothing selected notice"]:format(W.ChatNames(empty)), T.tick) end

    local search = W.Input("search", PAD, W.y, 176, L["Search phrases"], nil, function(text)
        def.query = text
        W.Refresh()
    end)
    if search.page ~= def.key then
        search.page = def.key
        search:SetText(def.query)
    end
    W.Dropdown("style", PAD + 176 + GAP, W.y, 156, styleOptions(def), def.style or "", function(id)
        def.style = id ~= "" and id or nil
        W.Refresh()
    end)
    local view = W.Get("view", function(parent)
        return UI.Segments(parent, { { text = L["View selected"], value = "selected" }, { text = L["View all"], value = "all" } }, 146, 22, function(value)
            W.view(value)
        end)
    end)
    W.view = function(value)
        def.all = value == "all"
        Addon:BumpConfigView()
        W.Refresh()
    end
    view:Select(def.all and "all" or "selected")
    view:SetOff(searching)
    W.Put(view, W.CONTENT_W - PAD - 146, W.y)
    W.y = W.y + 22 + GAP + 2

    local index, anyOff = 0, false
    for _, section in ipairs(shown) do
        if sectioned then
            W.y = W.y + 4
            W.Text(("%s  |cFFB8BCC7%d / %d|r"):format(W.StyleLabel(section.id), Phrases.CountTicked(p, list, section.entries), #section.entries),
                PAD, W.y + 5, nil, T.title)
            local function set(on)
                return function()
                    Phrases.SetRows(Addon.db.profile, list, section.entries, on)
                    W.Refresh()
                end
            end
            W.Button("none" .. section.id, L["Disable all"], W.CONTENT_W - PAD, W.y, set(false),
                { right = true, width = 80, off = not Phrases.AnyRowIs(p, list, section.entries, true), tip = L["Untick every phrase of this section"] })
            W.Button("all" .. section.id, L["Enable all"], W.CONTENT_W - PAD - 80 - GAP, W.y, set(true),
                { right = true, width = 80, off = not Phrases.AnyRowIs(p, list, section.entries, false), tip = L["Tick every phrase of this section"] })
            W.y = W.y + 22 + 6
        end
        for _, msg in ipairs(section.entries) do
            index = index + 1
            local off = phraseRow(def, index, msg, Phrases.Tag(msg, not sectioned and msg.style and W.StyleLabel(msg.style) or nil))
            anyOff = anyOff or off
        end
    end
    if count == 0 then
        W.Note(searching and L["Nothing found hint"] or L["Nothing selected hint"], T.text)
    else
        W.y = W.y + 4
    end
    if anyOff and not why then W.Note(L["Tag navigation note"]) end
    W.EndBox()
end

--- A page with own lines and a phrase list. def: list, pool, trigger (the switch that
--- lets the list talk), ownNote, hint, top (draws above)
function W.AddListPage(key, page, def)
    def.key, def.query, def.all = key, "", false
    page.draw = function()
        if not def.sections then
            def.pool = Phrases.PoolFor(def.pool, def.list)
            def.sections = Phrases.Sections(def.pool)
        end
        if def.top then def.top() end
        drawOwn(def)
        drawPhrases(def)
    end
    W.AddPage(key, page)
end
