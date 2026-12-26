-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local game = require("tests.game")

describe("Settings window", function()
  local Addon, W, p
  local TICK = { 0.94, 0.80, 0.39 }

  before_each(function()
    local ns
    Addon, ns = game.Load()
    W, p = ns.Window, Addon.db.profile
    for _, chat in ipairs(ns.Channels) do p[chat.key].enabled = true end
  end)

  local function pageKeys()
    local keys = {}
    for key in pairs(W.pages) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
  end

  local function redraw() _G.AutoSayWindow:Fire("OnUpdate") end

  it("draws every page, with and without its chat", function()
    p.testMode, p.confirm.enabled = true, true
    Addon:OpenConfig()
    for _, key in ipairs(pageKeys()) do W.ShowPage(key) end
    for _, key in ipairs({ "party", "raid", "instance", "guild", "mythicplus" }) do p[key].enabled = false end
    p.testMode, p.confirm.enabled = false, false
    for _, key in ipairs(pageKeys()) do W.ShowPage(key) end
  end)

  it("goes to Quick setup when the page shown leaves the menu", function()
    Addon:OpenConfig(nil, "guildGreetings")
    local before = #game.Shown("CheckButton")
    assert.is_true(before > 10)
    p.guild.enabled = false
    W.Refresh()
    redraw()
    assert.has_error(function() game.Button("Guild") end)
    assert.is_not_nil(game.Button("Show other lines"))
  end)

  it("draws texts left again after the centred heads of the Group page", function()
    Addon:OpenConfig(nil, "group")
    W.ShowPage("general")
    for _, text in ipairs(game.Shown("FontString")) do assert.not_equals("CENTER", text.justify, text.text) end
  end)

  local function text(part)
    for _, item in ipairs(game.Shown("FontString")) do if item.text:find(part, 1, true) then return item end end
  end

  it("clears the result in the footer with the page and with the profile", function()
    Addon:OpenConfig(nil, "profiles")
    W.Say("done")
    Addon.db:SetProfile("Raid")
    assert.is_nil(text("done"))
    W.Say("done")
    W.ShowPage("style")
    assert.is_nil(text("done"))
  end)

  it("says above a grey list why nothing can go out", function()
    local NOTE = "Grey lines cannot go out"
    p.social.rolePhrases, p.social.timeOfDay = false, false
    Addon:OpenConfig(nil, "goodbyes")
    assert.is_nil(text("Switched off on"))
    assert.is_not_nil(text(NOTE))
    p.raid.enabled = false
    W.ShowPage("goodbyes")
    assert.is_nil(text("Switched off on"))
    p.party.enabled, p.instance.enabled = false, false
    W.ShowPage("goodbyes")
    assert.is_not_nil(text("Switched off on the Quick setup page: Party, Raid, Instance."))
    assert.is_nil(text(NOTE))
    W.ShowPage("timedRun")
    assert.is_not_nil(text("Switched off on the Quick setup page: Party."))
    p.guild.onSelfJoin = false
    W.ShowPage("guildGreetings")
    assert.is_not_nil(text("Tick On login above to send these."))
    p.party.enabled, p.party.sendGoodbye, p.raid.sendGoodbye, p.instance.sendGoodbye = true, false, false, false
    W.ShowPage("goodbyes")
    assert.is_not_nil(text("Send goodbye on leave is off on the Group page"))
  end)

  it("says on every page that the addon is off", function()
    p.testMode = true
    Addon:OpenConfig()
    for _, key in ipairs(pageKeys()) do
      p.enabled = true
      W.ShowPage(key)
      assert.is_nil(text("AutoSay is off"), key)
      p.enabled = false
      W.ShowPage(key)
      local notice = assert(text(key == "general" and "the addon is switched off" or "AutoSay is off"), key)
      assert.same(TICK, { notice.color[1], notice.color[2], notice.color[3] }, key)
    end
    W.ShowPage("goodbyes")
    assert.is_nil(text("Grey lines cannot go out"))
  end)

  it("paints the reasons for an empty preview like every other warning", function()
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].enabled = false end
    p.guild.enabled, p.guild.onSelfJoin, p.guild.sendGoodbye, p.mythicplus.enabled = true, false, false, true
    Addon:OpenConfig(nil, "general")
    for _, part in ipairs({ "Nothing can go out now", "Party is off", "On login and On logout are off" }) do
      local color = text(part).color
      assert.same(TICK, { color[1], color[2], color[3] })
    end
  end)

  it("marks the cell of the Group page that has no box and dims it with its row and column", function()
    local function dash()
      W.ShowPage("group")
      local found = {}
      for _, item in ipairs(game.Shown("FontString")) do
        if item.text == "-" and item.justify == "CENTER" then found[#found + 1] = item end
      end
      assert.equals(1, #found)
      return found[1].color[4]
    end
    Addon:OpenConfig()
    assert.equals(1, dash())
    p.instance.enabled = false
    assert.equals(W.OFF[4], dash())
    p.instance.enabled, p.party.enabled, p.raid.enabled = true, false, false
    assert.equals(W.OFF[4], dash())
  end)

  it("fits the Behaviour page without a scroll bar", function()
    Addon:OpenConfig(nil, "social")
    assert.is_not_nil(text("4 h"))
    local content = W.Text("", 0, 0).parent.parent
    assert.is_true(content:GetHeight() <= 564, content:GetHeight())
  end)

  it("keeps the simulated group in two rows of three buttons", function()
    p.testMode = true
    Addon:OpenConfig(nil, "testMode")
    local function row(name) return game.Button(name).points[1][5] end
    assert.equals(row("Join Party"), row("Enter Instance"))
    assert.equals(row("Leave Group"), row("Random Player Joins"))
    assert.not_equals(row("Join Party"), row("Leave Group"))
  end)

  it("says why simulated buttons are grey", function()
    local HINT = "join a party, a raid or an instance first"
    p.testMode = true
    Addon:OpenConfig(nil, "testMode")
    assert.is_false(game.Button("Leave Group"):IsEnabled())
    assert.is_not_nil(text(HINT))
    Addon.testState.simulatedGroupType = "PARTY"
    W.ShowPage("testMode")
    assert.is_true(game.Button("Leave Group"):IsEnabled())
    assert.is_nil(text(HINT))
    p.enabled, Addon.testState.simulatedGroupType = false, nil
    W.ShowPage("testMode")
    assert.is_nil(text(HINT))
    for _, name in ipairs({ "Join Party", "Random Player Joins", "Guild Greeting", "Simulate M+ Flow", "Simulate Timed" }) do
      assert.is_false(game.Button(name):IsEnabled(), name)
    end
    assert.is_true(game.Button("Copy log"):IsEnabled())
  end)

  it("leaves the grey note out while no listed line is grey", function()
    p.social.rolePhrases, p.social.timeOfDay = true, true
    Addon:OpenConfig(nil, "goodbyes")
    assert.is_nil(text("Grey lines cannot go out"))
  end)

  it("dims a row of the Group page only when none of its boxes can work", function()
    p.party.onOthersJoin, p.raid.onOthersJoin, p.instance.onOthersJoin = false, false, false
    Addon:OpenConfig(nil, "group")
    assert.same(W.OFF, text("Name whoever joined").color)
    p.raid.onOthersJoin = true
    W.ShowPage("group")
    assert.not_same(W.OFF, text("Name whoever joined").color)
  end)

  it("anchors the text layer again with every draw", function()
    Addon:OpenConfig()
    local layer = W.Text("", 0, 0).parent
    layer.points = {}
    W.Refresh()
    redraw()
    assert.same({ { "ALL" } }, layer.points)
  end)

  it("anchors the rows of the Ask list again with every fill", function()
    Addon:TestConfirmPanel()
    local panel = _G.AutoSayConfirmPanel
    panel.list:Press()
    local row = panel.listFrame.rows[1]
    assert.equals(2, #row.points)
    row.points = {}
    panel.list:Press()
    panel.list:Press()
    assert.equals(2, #row.points)
  end)

  it("explains both simulated roles in visible text", function()
    p.testMode = true
    Addon:OpenConfig(nil, "testMode")
    local seen = {}
    for _, text in ipairs(game.Shown("FontString")) do seen[text.text] = true end
    local L = _G.LibStub("AceLocale-3.0"):GetLocale("AutoSay")
    assert.is_true(seen[L["Simulate role desc"]])
    assert.is_true(seen[L["Simulate assigned role desc"]])
  end)

  it("takes a profile reset for a reset, not for a switch", function()
    local ran = false
    function Addon.RunProfileMigrations() ran = true end
    Addon:ResetToDefaults()
    assert.is_false(ran)
  end)

  it("has a control for every setting", function()
    function Addon.LogSnapshot() end
    p.testMode, p.confirm.enabled = true, true
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].onSelfJoin, p[key].onOthersJoin = true, true end

    local PHRASES = { "^%w+%.enabled%u", "^%w+%.custom%u", "^confirm%.pins" }
    local function flat(value, path, out)
      for _, pattern in ipairs(PHRASES) do if path:find(pattern) then return out end end
      if type(value) ~= "table" then
        out[path] = value
        return out
      end
      for key, item in pairs(value) do flat(item, path == "" and tostring(key) or path .. "." .. tostring(key), out) end
      return out
    end

    local touched = {}
    local function watch(action)
      local before = flat(p, "", {})
      action()
      local after = flat(p, "", {})
      for path, value in pairs(before) do if after[path] ~= value then touched[path] = true end end
      for path, value in pairs(after) do if before[path] ~= value then touched[path] = true end end
    end

    Addon:OpenConfig()
    for _, key in ipairs(pageKeys()) do
      W.ShowPage(key)
      for _, check in ipairs(game.Shown("CheckButton")) do
        if check.set and check:IsVisible() and check:IsEnabled() then
          watch(function() check:Press() end)
          redraw()
          W.ShowPage(key)
          check:Press()
          redraw()
          W.ShowPage(key)
        end
      end
      for _, frame in ipairs(game.Shown("Frame")) do
        if frame.onChange and frame.min then
          watch(function() frame:SetValue(frame.value == frame.max and frame.min or frame.max) end)
        end
      end
    end

    local unknown = {
      greetingSidesMigrated = true, instanceMigrated = true, masterSwitchesMigrated = true, retiredPhrasesMigrated = true, ["mythicplus.keyLevelMigrated"] = true,
      ["guild.onMemberLogin"] = true, ["guild.memberLoginCooldown"] = true,
    }
    local missing = {}
    for path in pairs(flat(p, "", {})) do
      if not touched[path] and not unknown[path] then missing[#missing + 1] = path end
    end
    table.sort(missing)
    assert.same({}, missing)
  end)

  describe("a question", function()
    before_each(function()
      Addon:OpenConfig(nil, "social")
      game.Button("Reset to defaults"):Press()
    end)

    it("takes the first Escape as Cancel, the second closes the window", function()
      local reset = false
      function Addon.ResetToDefaults() reset = true end
      game.Escape()
      assert.is_true(W.IsOpen())
      assert.has_error(function() game.Button("Cancel") end)
      assert.is_false(reset)
      game.Escape()
      assert.is_false(W.IsOpen())
    end)

    it("leaves Escape to the window after Cancel and after the window was closed with it", function()
      game.Button("Cancel"):Press()
      game.Escape()
      assert.is_false(W.IsOpen())
      Addon:OpenConfig(nil, "social")
      game.Button("Reset to defaults"):Press()
      W.Close()
      Addon:OpenConfig()
      game.Escape()
      assert.is_false(W.IsOpen())
    end)

    it("stays when only its parent is hidden", function()
      _G.AutoSayQuestion:Fire("OnHide")
      game.Escape()
      assert.is_true(W.IsOpen())
    end)

    it("takes the focus from an input under it", function()
      game.Button("Cancel"):Press()
      W.ShowPage("profiles")
      local input = game.Shown("EditBox")[1]
      input:SetFocus()
      W.Ask({ title = "", text = "", yes = "", accept = function() end })
      assert.is_false(input:HasFocus())
    end)
  end)

  it("asks before a profile goes back to the defaults", function()
    local resets = 0
    local reset = Addon.db.ResetProfile
    function Addon.db.ResetProfile(db) resets = resets + 1 return reset(db) end
    Addon:OpenConfig(nil, "profiles")
    game.Button("Reset to defaults"):Press()
    game.Button("Cancel"):Press()
    assert.equals(0, resets)
    game.Button("Reset to defaults"):Press()
    assert.equals(0, resets)
    game.Button("Reset"):Press()
    assert.equals(1, resets)
    assert.has_error(function() game.Button("Cancel") end)
  end)

  it("asks before another profile is copied over the one in use", function()
    Addon.db.profiles.Raid.party.customGreetings = { { text = "from raid", enabled = true } }
    p.party.customGreetings = { { text = "mine", enabled = true } }
    Addon:OpenConfig(nil, "profiles")
    local copy
    for _, frame in ipairs(game.Shown("Button")) do
      if frame.onSelect and frame:IsVisible() and frame.placeholder == "Choose a profile" and not copy then copy = frame end
    end
    local function own() return Addon.db.profile.party.customGreetings[1].text end
    assert.is_false(copy.onSelect("Raid"))
    assert.is_not_nil(text("Copy from the profile Raid?"))
    assert.equals("mine", own())
    game.Button("Cancel"):Press()
    assert.equals("mine", own())
    copy.onSelect("Raid")
    game.Button("Copy"):Press()
    assert.equals("from raid", own())
    assert.is_not_nil(text("Copied from Raid."))
  end)

  it("stays below the panel that waits for a click", function()
    Addon:OpenConfig()
    Addon:ShowNews()
    Addon.LogText = function() return "" end
    Addon:ShowLogWindow()
    Addon:TestConfirmPanel()
    assert.equals("DIALOG", _G.AutoSayConfirmPanel.strata)
    for _, name in ipairs({ "AutoSayWindow", "AutoSayWhatsNew", "AutoSayLogWindow" }) do assert.equals("HIGH", _G[name].strata) end
  end)

  describe("closing", function()
    local closed
    local function onClosed() closed = closed + 1 end
    before_each(function() closed = 0 end)

    it("tells the caller once, a frame later", function()
      Addon:OpenConfig(onClosed)
      W.Close()
      assert.equals(0, closed)
      game.Tick()
      assert.equals(1, closed)
      Addon:OpenConfig()
      W.Close()
      game.Tick()
      assert.equals(1, closed)
    end)

    it("does not count the parent being hidden", function()
      Addon:OpenConfig(onClosed)
      _G.AutoSayWindow:Fire("OnHide")
      game.Tick()
      assert.equals(0, closed)
      W.Close()
      game.Tick()
      assert.equals(1, closed)
    end)

    it("works for a window that was open before the news", function()
      Addon:OpenConfig()
      Addon:OpenConfig(onClosed)
      Addon:OpenConfig()
      W.Close()
      game.Tick()
      assert.equals(1, closed)
    end)
  end)

  it("comes back to the news after its settings button", function()
    Addon:ShowNews()
    local news = _G.AutoSayWhatsNew
    news.pages[1].check:Press()
    assert.is_true(p.confirm.enabled)
    news.next:Press()
    news.open:Press()
    assert.is_true(W.IsOpen())
    assert.is_false(news:IsShown())
    W.Close()
    game.Tick()
    assert.is_true(news:IsShown())
    assert.equals(2, news.index)
  end)

  it("opens and closes from the minimap button", function()
    game.launcher.OnClick()
    assert.is_true(W.IsOpen())
    game.launcher.OnClick()
    assert.is_false(W.IsOpen())
  end)

  it("hides and shows the minimap button at once", function()
    Addon:SetMinimapShown(false)
    assert.is_false(game.minimap)
    Addon:SetMinimapShown(true)
    assert.is_true(game.minimap)
  end)

  it("keeps the saved size of older versions when it moves and when the place is reset", function()
    p.configWindowStatus = { width = 947, height = 700, top = 640, left = 20 }
    Addon:OpenConfig()
    local frame = _G.AutoSayWindow
    assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 20, 640 }, frame.points[1])
    frame.top, frame.left = 333, 44
    frame:Fire("OnDragStop")
    assert.same({ width = 947, height = 700, top = 333, left = 44 }, p.configWindowStatus)
    W.ResetPosition()
    assert.same({ width = 947, height = 700 }, p.configWindowStatus)
    assert.same({ "CENTER" }, frame.points[1])
  end)

  it("asks before a main style replaces the phrases", function()
    Addon:OpenConfig(nil, "style")
    local applied
    function Addon.ApplyStyleBundle(_, style) applied = style end
    for _, frame in ipairs(game.frames) do
      if frame.onSelect and frame:IsVisible() then assert.is_false(frame.onSelect("fun")) end
    end
    assert.is_nil(applied)
    game.Button("Cancel"):Press()
    assert.is_nil(applied)
    assert.is_nil(p.mainStyle)
  end)

  describe("a phrase list", function()
    local function row(text)
      for _, check in ipairs(game.Shown("CheckButton")) do
        if check.text and check.text.text:find(text, 1, true) then return check end
      end
    end
    local function input(hint)
      for _, box in ipairs(game.Shown("EditBox")) do if box.hint.text == hint then return box end end
    end

    it("keeps an unticked phrase in place until the page is opened again", function()
      Addon:OpenConfig(nil, "greetingsSelf")
      local count = #game.Shown("CheckButton")
      local first = game.Shown("CheckButton")[1]
      local text = first.text.text
      first:Press()
      redraw()
      assert.is_false(row(text).state)
      assert.equals(count, #game.Shown("CheckButton"))
      W.ShowPage("goodbyes")
      W.ShowPage("greetingsSelf")
      assert.is_nil(row(text))
    end)

    it("searches the whole list and keeps the text of the search", function()
      Addon:OpenConfig(nil, "greetingsSelf")
      local search = input("Search")
      search.text = "zzzz"
      search:Fire("OnTextChanged", true)
      redraw()
      assert.equals(0, #game.Shown("CheckButton"))
      W.ShowPage("goodbyes")
      assert.equals("", search.text)
      W.ShowPage("greetingsSelf")
      assert.equals("zzzz", search.text)
    end)

    it("adds an own line, refuses a long one and deletes", function()
      Addon:OpenConfig(nil, "greetingsSelf")
      local own = input("Write your own line")
      own:SetText(("x"):rep(256))
      game.Button("Add"):Press()
      redraw()
      assert.same({}, p.party.customGreetings)
      assert.equals(256, #own.text)
      assert.is_not_nil(text("256 / 255"))
      assert.is_false(game.Button("Add"):IsEnabled())
      own.text = ("x"):rep(300)
      own:Fire("OnTextChanged", true)
      redraw()
      assert.is_not_nil(text("300 / 255"))
      own.text = ("x"):rep(255)
      own:Fire("OnTextChanged", true)
      redraw()
      assert.is_nil(text(" / 255"))
      assert.is_true(game.Button("Add"):IsEnabled())
      own.text = ("x"):rep(278)
      own:Fire("OnTextChanged", true)
      redraw()
      assert.is_not_nil(text("278 / 255"))
      own:Fire("OnEnterPressed")
      redraw()
      assert.same({}, p.party.customGreetings)
      own:SetText("  my hello ")
      own:Fire("OnTextChanged", true)
      redraw()
      game.Button("Add"):Press()
      redraw()
      assert.equals("my hello", p.party.customGreetings[1].text)
      assert.equals("my hello", p.raid.customGreetings[1].text)
      assert.equals("", own.text)
      game.Button("Delete"):Press()
      redraw()
      assert.same({}, p.party.customGreetings)
    end)
  end)
end)
