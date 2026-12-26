-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
require("tests.wow_stub")
local data = require("tests.data")

describe("Actions", function()
  local Addon, calls, changed

  local function record(name)
    Addon[name] = function(_, ...) calls[#calls + 1] = { name, ... } end
  end
  local function called(name)
    for _, call in ipairs(calls) do if call[1] == name then return call end end
  end

  before_each(function()
    calls = {}
    Addon = {
      db = { profile = data.Profile() },
      state = { sendGeneration = 5, pendingGuildLogins = { "Bob" }, guildLoginTimer = "timer" },
      testState = {},
    }
    Addon.db.profile.minimap = { hide = false }
    function Addon.db.ResetProfile()
      calls[#calls + 1] = { "ResetProfile" }
      Addon.db.profile.testMode = false
    end
    for _, name in ipairs({ "Print", "ClearGateCounters", "ClearPhraseHistory", "CancelTimer", "UpdateMinimapIcon", "ApplyStyleBundle" }) do record(name) end
    function Addon.TestReset(self)
      calls[#calls + 1] = { "TestReset" }
      self.state.sendGeneration = self.state.sendGeneration + 1
    end
    _G.LibStub = function()
      return {
        GetAddon = function() return Addon end,
        GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end,
      }
    end
    assert(loadfile("Actions.lua"))("AutoSay", data.Load())
    changed = 0
    function Addon.SettingsChanged() changed = changed + 1 end
  end)

  it("drops a waiting send when Simulation goes on and off", function()
    local queued = Addon.state.sendGeneration
    Addon:SetSimulation(true)
    assert.is_true(Addon.db.profile.testMode)
    assert.not_equals(queued, Addon.state.sendGeneration)
    assert.is_nil(called("TestReset"))

    queued = Addon.state.sendGeneration
    Addon.db.profile.debugMode = true
    Addon:SetSimulation(false)
    assert.is_false(Addon.db.profile.testMode)
    assert.is_true(Addon.state.sendGeneration > queued)
    assert.is_not_nil(called("TestReset"))
    assert.is_false(Addon.db.profile.debugMode)
    assert.equals(2, changed)
  end)

  it("clears the memory of the character on a reset and leaves a real group alone", function()
    Addon:ResetToDefaults()
    for _, name in ipairs({ "ResetProfile", "ClearGateCounters", "ClearPhraseHistory" }) do assert.is_not_nil(called(name)) end
    assert.is_nil(called("TestReset"))
    assert.equals(6, Addon.state.sendGeneration)
    assert.same({ "CancelTimer", "timer" }, called("CancelTimer"))
    assert.is_nil(Addon.state.guildLoginTimer)
    assert.same({}, Addon.state.pendingGuildLogins)
  end)

  it("tears a running simulation down on a reset", function()
    Addon.db.profile.testMode = true
    Addon:ResetToDefaults()
    assert.is_not_nil(called("TestReset"))
  end)

  it("hides and shows the minimap button at once", function()
    Addon:SetMinimapShown(false)
    assert.is_true(Addon.db.profile.minimap.hide)
    Addon:SetMinimapShown(true)
    assert.is_false(Addon.db.profile.minimap.hide)
    assert.same({ { "UpdateMinimapIcon" }, { "UpdateMinimapIcon" } }, calls)
  end)

  it("replaces phrases for a main style and touches none for an own mix", function()
    Addon:SetMainStyle("fun")
    assert.equals("fun", Addon.db.profile.mainStyle)
    assert.same({ "ApplyStyleBundle", "fun", true, true }, called("ApplyStyleBundle"))
    calls = {}
    Addon:SetMainStyle(nil)
    assert.is_nil(Addon.db.profile.mainStyle)
    assert.same({}, calls)
  end)

  it("offers the usual profiles to switch to and the others to copy or delete", function()
    _G.UnitClass = function() return "Paladin" end
    Addon.db.keys = { char = "Ann - Draenor", realm = "Draenor", class = "PALADIN" }
    function Addon.db.GetProfiles() return { "raid", "Default" } end
    function Addon.db.GetCurrentProfile() return "Default" end
    local function values(options)
      local list = {}
      for i, option in ipairs(options) do list[i] = option.value end
      return list
    end
    assert.same({ "Ann - Draenor", "Default", "Draenor", "PALADIN", "raid" }, values(Addon:ProfileOptions(true)))
    assert.same({ "raid" }, values(Addon:ProfileOptions(false)))
  end)

  it("starts the simulated hour from the clock", function()
    Addon:SetRealTime(false)
    assert.equals(tonumber(os.date("%H")), Addon.testState.simulatedHour)
    Addon:SetRealTime(true)
    assert.is_nil(Addon.testState.simulatedHour)
  end)

  it("warns about Mythic+ placeholders once", function()
    Addon:WarnMPlusTokens("hello")
    assert.same({}, calls)
    Addon:WarnMPlusTokens("go {dungeon}")
    Addon:WarnMPlusTokens("go {key}")
    assert.equals(1, #calls)
  end)
end)
