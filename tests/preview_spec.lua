-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
require("tests.wow_stub")
local data = require("tests.data")

describe("Preview", function()
  local Addon, p, role, said

  local function entries(...)
    local list = {}
    for i, text in ipairs({ ... }) do
      list[i] = { text = text, nameMode = text:find("{names}", 1, true) and "slot" or "append" }
    end
    return list
  end

  before_each(function()
    p, role, said = data.Profile(), "TANK", {}
    p.party.onOthersJoin = false
    p.guild.enabled = false
    p.confirm = { enabled = false }
    said = { greetings = entries("hi"), goodbyes = entries("bye"), reconnects = entries("back") }
    Addon = setmetatable({ db = { profile = p } }, { __index = function(_, key)
      error("the preview called " .. key)
    end })
    function Addon.GetMessagesForChannel(_, kind, chat, reason, wantNames)
      Addon.asked = { kind, chat, reason, wantNames }
      return said[kind]
    end
    function Addon.GetPlayerRoleOrTest() return role end
    function Addon.AddPlayersToMessage(_, text, names, mode)
      if not mode then return text end
      if mode == "slot" then return (text:gsub("{names}", table.concat(names, ", "))) end
      return text .. " " .. table.concat(names, ", ")
    end
    function Addon.PolishMessage(_, text) return text end
    function Addon.GetDungeonName() return "Kings' Rest" end
    function Addon.GetKeyAnnounceTemplates() return { "{dungeon} {key} go" } end
    function Addon.GetCompletionTemplates(_, onTime, upgrade)
      assert.is_true(onTime)
      return { "+" .. upgrade .. " {time}" }
    end
    function Addon.ReplacePlaceholders(_, text, dungeon, level, extra)
      text = text:gsub("{dungeon}", dungeon):gsub("{key}", level and "+" .. level or "")
      return (text:gsub("{time}", extra and extra.time or ""))
    end
    _G.LibStub = function()
      return {
        GetAddon = function() return Addon end,
        GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end,
      }
    end
    assert(loadfile("Preview.lua"))("AutoSay", data.Load())
    rawset(Addon, "previewPicks", {})
  end)

  local function labels()
    local list = {}
    for i, line in ipairs((Addon:PreviewLines())) do list[i] = line.label end
    return list
  end
  local function line(label)
    for _, item in ipairs((Addon:PreviewLines())) do if item.label == label then return item end end
  end

  it("shows one line per occasion, in the order of a group", function()
    p.party.onOthersJoin = true
    assert.same({ "Preview join", "Preview newcomer", "Preview key", "Preview timed", "Preview leave" }, labels())
    assert.same({ label = "Preview join", chat = "PARTY", text = "hi" }, line("Preview join"))
    assert.equals("Kings' Rest  go", line("Preview key").text)
  end)

  it("takes the first chat whose own switch is on", function()
    p.party.onSelfJoin = false
    assert.equals("INSTANCE_CHAT", line("Preview join").chat)
    p.instance.enabled = false
    assert.equals("RAID", line("Preview join").chat)
  end)

  it("shows the reconnect line when only that switch is on, with the greetings as a fallback", function()
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].onSelfJoin = false end
    p.party.onReconnect = false
    assert.equals("back", line("Preview reconnect").text)
    assert.equals("RAID", line("Preview reconnect").chat)
    said.reconnects = {}
    assert.equals("hi", line("Preview reconnect").text)
  end)

  it("shows the goodbye of a run end when it is the only one", function()
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].sendGoodbye = false end
    assert.is_nil(line("Preview leave"))
    p.party.sendGoodbyeOnRunEnd = true
    assert.equals("bye", line("Preview run end").text)
  end)

  it("keeps the leave goodbye out and says why while Ask is on", function()
    p.confirm.enabled = true
    local lines, notes = Addon:PreviewLines()
    for _, item in ipairs(lines) do assert.not_equals("Preview leave", item.label) end
    assert.same({ "Preview ask note" }, notes)
    p.raid.sendGoodbyeOnRunEnd = true
    assert.equals("RAID", line("Preview run end").chat)
  end)

  it("falls back to guild chat", function()
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].enabled = false end
    p.guild.enabled = true
    assert.same({ "Preview login", "Preview logout" }, labels())
    p.guild.onSelfJoin = false
    assert.same({ "Preview logout" }, labels())
  end)

  it("puts Mythic+ behind its own switches and the party chat", function()
    p.mythicplus.announceOnFull, p.mythicplus.announceOnStart = false, false
    assert.is_nil(line("Preview key"))
    p.mythicplus.announceOnStart, p.mythicplus.completionTimedEnabled = true, false
    assert.is_not_nil(line("Preview key"))
    assert.is_nil(line("Preview timed"))
    p.party.enabled = false
    assert.is_nil(line("Preview key"))
  end)

  it("shows the key level only while it is announced", function()
    assert.is_nil(line("Preview key").text:find("+", 1, true))
    p.mythicplus.includeKeyLevel = true
    assert.equals("Kings' Rest +10 go", line("Preview key").text)
  end)

  it("names sample players only while names are on", function()
    p.party.onOthersJoin = true
    assert.equals("hi", line("Preview newcomer").text)
    p.party.includeNames = true
    said.greetings = entries("hey {names}!")
    assert.equals("hey Thrall!", line("Preview newcomer").text)
  end)

  it("has a line without text when nothing is ticked", function()
    said.greetings = {}
    assert.same({ label = "Preview join", chat = "PARTY" }, line("Preview join"))
  end)

  it("says that role phrases wait for a role", function()
    p.social.rolePhrases = true
    assert.same({}, select(2, Addon:PreviewLines()))
    role = "NONE"
    assert.same({ "Preview role note" }, select(2, Addon:PreviewLines()))
  end)

  it("shows nothing but a note while the addon or everything is off", function()
    p.enabled = false
    assert.same({ {}, { "Preview off note" } }, { Addon:PreviewLines() })
    p.enabled = true
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].enabled = false end
    p.mythicplus.enabled = false
    assert.same({ {}, { "Preview chats off note" } }, { Addon:PreviewLines() })
    p.social.rolePhrases, role = true, "NONE"
    assert.same({ {}, { "Preview chats off note" } }, { Addon:PreviewLines() })
  end)

  it("tells triggers that are off from chats that are off", function()
    for _, key in ipairs({ "party", "raid", "instance" }) do
      for _, name in ipairs({ "onSelfJoin", "onOthersJoin", "onReconnect", "sendGoodbye", "sendGoodbyeOnRunEnd" }) do p[key][name] = false end
    end
    p.guild.enabled, p.mythicplus.enabled = false, false
    assert.same({ {}, { "Preview nothing note" } }, { Addon:PreviewLines() })
  end)

  it("names what is missing when a ticked chat still cannot talk", function()
    for _, key in ipairs({ "party", "raid", "instance" }) do p[key].enabled = false end
    p.guild.enabled, p.guild.onSelfJoin, p.guild.sendGoodbye = true, false, false
    assert.same({ {}, { "Preview nothing yet", "Preview party off note", "Preview guild off note" } }, { Addon:PreviewLines() })
  end)

  it("keeps a pick while it can still go out and changes it on demand", function()
    said.greetings = entries("a", "b", "c", "d")
    local first = line("Preview join").text
    for _ = 1, 5 do assert.equals(first, line("Preview join").text) end
    local again = Addon:PreviewLines(true)[1].text
    assert.not_equals(first, again)
    said.greetings = entries("z")
    assert.equals("z", line("Preview join").text)
  end)
end)
