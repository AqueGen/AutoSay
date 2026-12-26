-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local data = require("tests.data")
local ns = data.Load()
local Phrases = ns.Phrases

local GROUP = { "party", "raid", "instance" }
local HI = { key = "hi", text = "hi" }

describe("Phrases", function()
  local p, joinList
  before_each(function()
    p = data.Profile()
    joinList = Phrases.NewList(GROUP, "enabledGreetingsSelf")
  end)

  describe("NewList", function()
    it("knows the own lines and the kind of a list", function()
      assert.equals("customGreetings", joinList.customsKey)
      assert.equals("greetingsSelf", joinList.kind)
      local timed = Phrases.NewList({ "mythicplus" }, "enabledCompletionTimed")
      assert.equals("customCompletionTimed", timed.customsKey)
      assert.is_true(Phrases.IsMPlus(timed.kind))
      assert.is_false(Phrases.IsMPlus("goodbyes"))
    end)
  end)

  describe("Active", function()
    it("is off with the addon and with the chat", function()
      assert.is_true(Phrases.Active(p, HI, "party", "greetingsSelf"))
      p.party.enabled = false
      assert.is_false(Phrases.Active(p, HI, "party", "greetingsSelf"))
      p.party.enabled, p.enabled = true, false
      assert.is_false(Phrases.Active(p, HI, "party", "greetingsSelf"))
    end)
    it("keeps role phrases behind their switch and out of guild chat", function()
      local tagged, slot = { key = "a", text = "a", role = "TANK" }, { key = "b", text = "{role} here" }
      assert.is_false(Phrases.Active(p, tagged, "party", "greetingsSelf"))
      p.social.rolePhrases = true
      assert.is_true(Phrases.Active(p, tagged, "party", "greetingsSelf"))
      assert.is_true(Phrases.Active(p, slot, "party", "greetingsSelf"))
      assert.is_false(Phrases.Active(p, slot, "guild", "greetingsSelf"))
    end)
    it("keeps time-of-day phrases behind their switch", function()
      local msg = { key = "a", text = "a", band = "night" }
      assert.is_false(Phrases.Active(p, msg, "party", "greetingsSelf"))
      p.social.timeOfDay = true
      assert.is_true(Phrases.Active(p, msg, "party", "greetingsSelf"))
    end)
    it("follows either goodbye switch", function()
      p.party.sendGoodbye = false
      assert.is_false(Phrases.Active(p, HI, "party", "goodbyes"))
      p.party.sendGoodbyeOnRunEnd = true
      assert.is_true(Phrases.Active(p, HI, "party", "goodbyes"))
    end)
    it("follows the reconnect, newcomer and member login switches", function()
      p.party.onReconnect, p.party.onOthersJoin = false, false
      assert.is_false(Phrases.Active(p, HI, "party", "reconnects"))
      assert.is_false(Phrases.Active(p, HI, "party", "greetingsOthers"))
      assert.is_false(Phrases.Active(p, HI, "guild", "login"))
      p.guild.onMemberLogin = true
      assert.is_true(Phrases.Active(p, HI, "guild", "login"))
    end)
    it("needs the naming switch of its own list for a names slot", function()
      local msg = { key = "a", text = "hi {names}" }
      p.party.includeNames = true
      assert.is_false(Phrases.Active(p, msg, "party", "greetingsSelf"))
      assert.is_true(Phrases.Active(p, msg, "party", "greetingsOthers"))
      p.party.includeNames, p.party.includeGroupNames = false, true
      assert.is_true(Phrases.Active(p, msg, "party", "greetingsSelf"))
      assert.is_false(Phrases.Active(p, msg, "party", "greetingsOthers"))
    end)
    it("keeps join greetings alive for a reconnect only while the reconnect list is silent", function()
      p.party.onSelfJoin = false
      assert.is_true(Phrases.Active(p, HI, "party", "greetingsSelf"))
      p.party.customReconnects = { { text = "{role} is back", enabled = true } }
      assert.is_true(Phrases.Active(p, HI, "party", "greetingsSelf"))
      p.party.customReconnects = { { text = "back", enabled = true } }
      assert.is_false(Phrases.Active(p, HI, "party", "greetingsSelf"))
      p.party.customReconnects = {}
      p.party.enabledReconnects[ns.Reconnects[1].key] = true
      assert.is_false(Phrases.Active(p, HI, "party", "greetingsSelf"))
      p.party.enabledReconnects, p.party.onReconnect = {}, false
      assert.is_false(Phrases.Active(p, HI, "party", "greetingsSelf"))
    end)
    it("puts Mythic+ behind its switch, the party chat and the moment", function()
      assert.is_true(Phrases.Active(p, HI, "mythicplus", "mplusKey"))
      p.mythicplus.announceOnFull = false
      assert.is_false(Phrases.Active(p, HI, "mythicplus", "mplusKey"))
      p.mythicplus.announceOnStart = true
      assert.is_true(Phrases.Active(p, HI, "mythicplus", "mplusKey"))
      p.mythicplus.completionTimedEnabled = false
      assert.is_false(Phrases.Active(p, HI, "mythicplus", "mplusCompletionTimed"))
      assert.is_true(Phrases.Active(p, HI, "mythicplus", "mplusCompletionDepleted"))
      p.party.enabled = false
      assert.is_false(Phrases.Active(p, HI, "mythicplus", "mplusCompletionDepleted"))
      p.party.enabled, p.mythicplus.enabled = true, false
      assert.is_false(Phrases.Active(p, HI, "mythicplus", "mplusKey"))
    end)
  end)

  describe("notices", function()
    it("names the chats that are off", function()
      p.raid.enabled = false
      assert.same({ "raid" }, Phrases.OffChannels(p, GROUP))
    end)
    it("names the chats that would find nothing to say", function()
      p.raid.enabled = false
      p.party.enabledGreetingsSelf.hi = true
      assert.same({ "instance" }, Phrases.EmptyChannels(p, joinList, { HI }))
      p.instance.customGreetings = { { text = "mine", enabled = true } }
      assert.same({}, Phrases.EmptyChannels(p, joinList, { HI }))
    end)
    it("stays quiet when the trigger is off", function()
      p.party.sendGoodbye, p.raid.sendGoodbye, p.instance.sendGoodbye = false, false, false
      assert.same({}, Phrases.EmptyChannels(p, Phrases.NewList(GROUP, "enabledGoodbyes"), { HI }))
    end)
  end)

  describe("pool and sections", function()
    it("splits the greetings by side", function()
      local mine = Phrases.PoolFor(ns.Greetings, joinList)
      local others = Phrases.PoolFor(ns.Greetings, Phrases.NewList(GROUP, "enabledGreetingsOthers"))
      assert.is_true(#mine < #ns.Greetings and #others < #ns.Greetings)
      for _, msg in ipairs(mine) do assert.not_equals("others", msg.trigger) end
      for _, msg in ipairs(others) do assert.not_equals("self", msg.trigger) end
    end)
    it("drops role phrases from the guild lists", function()
      for _, msg in ipairs(Phrases.PoolFor(ns.Goodbyes, Phrases.NewList({ "guild" }, "enabledGoodbyes"))) do
        assert.is_nil(msg.role)
        assert.is_nil(msg.text:find("{role}", 1, true))
      end
    end)
    it("puts Classic first, then Time of day, then the styles, and loses nothing", function()
      local sections = Phrases.Sections(ns.Greetings)
      assert.equals("classic", sections[1].id)
      assert.equals("timeofday", sections[2].id)
      assert.equals("casual", sections[3].id)
      local n = 0
      for _, section in ipairs(sections) do n = n + #section.entries end
      assert.equals(#ns.Greetings, n)
    end)
    it("sorts a section by band, side, role and then text", function()
      local sections = Phrases.Sections({
        { key = "1", text = "b", style = "fun" }, { key = "2", text = "A", style = "fun" },
        { key = "3", text = "a", style = "fun", role = "HEALER" }, { key = "4", text = "z", style = "fun", role = "TANK" },
        { key = "5", text = "a", style = "fun", trigger = "self" },
      })
      local keys = {}
      for i, msg in ipairs(sections[2].entries) do keys[i] = msg.key end
      assert.same({ "2", "1", "4", "3", "5" }, keys)
    end)
    describe("Filter", function()
      local names = { classic = "Classic", timeofday = "Time of day", fun = "Fun" }
      local function label(id) return names[id] end
      local function filter(opts)
        opts.label = label
        local shown, count = Phrases.Filter(Phrases.Sections({
          { key = "1", text = "Hello all" }, { key = "2", text = "good evening", band = "evening" },
          { key = "3", text = "hello from the clown", style = "fun" }, { key = "4", text = "fun times", style = "fun" }, { key = "5", text = "100% fun?" },
        }), opts)
        local keys = {}
        for _, section in ipairs(shown) do for _, msg in ipairs(section.entries) do keys[#keys + 1] = msg.key end end
        table.sort(keys)
        assert.equals(#keys, count)
        return table.concat(keys)
      end
      it("shows everything, one section or only the given keys", function()
        assert.equals("12345", filter({}))
        assert.equals("15", filter({ style = "classic" }))
        assert.equals("2", filter({ style = "timeofday" }))
        assert.equals("3", filter({ style = "fun", keys = { ["1"] = true, ["3"] = true } }))
      end)
      it("searches all phrases by text, whatever is selected", function()
        assert.equals("13", filter({ query = " HELLO ", keys = {} }))
        assert.equals("3", filter({ query = "hello", style = "fun" }))
        assert.equals("5", filter({ query = "100%" }))
        assert.equals("", filter({ query = "nope" }))
      end)
      it("searches by the start of a style name", function()
        assert.equals("345", filter({ query = "fun" }))
        assert.equals("2", filter({ query = "time of" }))
      end)
    end)
    it("tags a phrase with its style, role, faction or time", function()
      assert.is_nil(Phrases.Tag(HI, "Fun"))
      assert.equals("night", Phrases.Tag({ band = "night", style = "fun" }, "Fun"))
      assert.equals("Fun, horde", Phrases.Tag({ style = "fun", faction = "Horde" }, "Fun"))
      assert.equals("|A:roleicon-tiny-tank:14:14|a", Phrases.Tag({ style = "fun", role = "TANK" }))
    end)
  end)

  describe("ticks", function()
    it("reads mixed when only some chats have the phrase", function()
      assert.is_false(Phrases.RowState(p, joinList, HI))
      p.party.enabledGreetingsSelf.hi = true
      assert.is_nil(Phrases.RowState(p, joinList, HI))
      Phrases.SetRows(p, joinList, { HI }, true)
      assert.is_true(Phrases.RowState(p, joinList, HI))
      assert.is_true(p.raid.enabledGreetingsSelf.hi)
      Phrases.SetRows(p, joinList, { HI }, false)
      assert.is_false(p.raid.enabledGreetingsSelf.hi)
    end)
    it("counts ticked and sendable phrases", function()
      local role = { key = "r", text = "r", role = "TANK" }
      p.party.enabledGreetingsSelf = { hi = true, r = true }
      assert.equals(2, Phrases.CountTicked(p, joinList, { HI, role }))
      assert.equals(1, Phrases.CountSendable(p, joinList, { HI, role }))
      assert.is_true(Phrases.AnyRowIs(p, joinList, { HI }, false))
      assert.same({ hi = true, r = true }, Phrases.Selected(p, joinList, { HI, role }))
      Phrases.SetRows(p, joinList, { HI }, true)
      assert.is_false(Phrases.AnyRowIs(p, joinList, { HI }, false))
    end)
  end)

  describe("own lines", function()
    local function lines(from, to)
      local list = {}
      for i = from, to do list[#list + 1] = { text = "line " .. i, enabled = true } end
      return list
    end
    it("writes a new line to every chat and shows it once", function()
      assert.is_true(Phrases.SetOwn(p, joinList, "mine", true))
      for _, key in ipairs(GROUP) do assert.same({ { text = "mine", enabled = true } }, p[key].customGreetings) end
      assert.same({ "mine" }, Phrases.OwnTexts(p, joinList))
      assert.is_true(Phrases.OwnState(p, joinList, "mine"))
    end)
    it("adds to all chats or to none", function()
      p.raid.customGreetings = lines(1, 10)
      assert.is_false(Phrases.SetOwn(p, joinList, "mine", true))
      assert.same({}, p.party.customGreetings)
      assert.equals(10, #p.raid.customGreetings)
    end)
    it("shows every line of an old profile, more than ten too", function()
      p.party.customGreetings, p.raid.customGreetings = lines(1, 8), lines(6, 15)
      assert.equals(15, #Phrases.OwnTexts(p, joinList))
    end)
    it("reads mixed, copies the line to the other chats on a tick and clears all on an untick", function()
      p.party.customGreetings = { { text = "mine", enabled = true } }
      assert.is_nil(Phrases.OwnState(p, joinList, "mine"))
      Phrases.SetOwn(p, joinList, "mine", false)
      assert.is_false(Phrases.OwnState(p, joinList, "mine"))
      assert.equals(0, #p.raid.customGreetings)
      Phrases.SetOwn(p, joinList, "mine", true)
      assert.is_true(Phrases.OwnState(p, joinList, "mine"))
    end)
    it("deletes the line from every chat, doubles too", function()
      p.party.customGreetings = { { text = "a" }, { text = "b" }, { text = "a" } }
      p.raid.customGreetings = { { text = "a" } }
      Phrases.DeleteOwn(p, joinList, "a")
      assert.same({ "b" }, Phrases.OwnTexts(p, joinList))
    end)
    it("works for a chat that has no list yet", function()
      p.party.customGreetings = nil
      assert.same({}, Phrases.OwnTexts(p, joinList))
      assert.is_true(Phrases.SetOwn(p, joinList, "mine", true))
      assert.equals("mine", p.party.customGreetings[1].text)
    end)
  end)

  describe("styles", function()
    it("counts a style over all lists", function()
      local total, selected, sendable, full = Phrases.StyleCounts(p, "pirate")
      assert.is_true(total > 0)
      assert.equals(0, selected + sendable)
      assert.is_false(full)
      for _, key in ipairs({ "party", "raid", "instance", "guild", "mythicplus" }) do
        for _, pool in ipairs(ns.StylePools) do
          local flags = p[key][pool.enabledKey]
          if flags then for _, msg in ipairs(ns[pool.messages]) do flags[msg.key] = true end end
        end
      end
      total, selected, sendable, full = Phrases.StyleCounts(p, "pirate")
      assert.equals(total, selected)
      assert.is_true(sendable > 0 and sendable < selected)
      assert.is_true(full)
    end)
    it("puts both ends of a key under one heading", function()
      local seen = {}
      for _, item in ipairs(Phrases.StyleHeaders("pirate")) do
        assert.is_nil(seen[item.header])
        seen[item.header] = item.count
      end
      assert.is_true(seen.Completion > 1)
    end)
  end)
end)
