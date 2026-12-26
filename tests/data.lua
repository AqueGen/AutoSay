-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local data = {}

function data.Load(...)
  local ns = {}
  for _, file in ipairs({ "MessageLogic.lua", "Messages.lua", "Phrases.lua", ... }) do
    assert(loadfile(file))("AutoSay", ns)
  end
  return ns
end

local function chat(extra)
  local settings = {
    enabled = true, onSelfJoin = true, onOthersJoin = true, onReconnect = true,
    sendGoodbye = true, sendGoodbyeOnRunEnd = false, includeNames = false, includeGroupNames = false,
    enabledGreetingsSelf = {}, enabledGreetingsOthers = {}, enabledGoodbyes = {}, enabledReconnects = {},
    customGreetings = {}, customGoodbyes = {}, customReconnects = {},
  }
  for key, value in pairs(extra or {}) do settings[key] = value end
  return settings
end

function data.Profile()
  return {
    enabled = true,
    social = { rolePhrases = false, timeOfDay = false },
    party = chat(), raid = chat(), instance = chat(), guild = chat(),
    mythicplus = {
      enabled = true, announceOnFull = true, announceOnStart = false,
      completionTimedEnabled = true, completionDepletedEnabled = true,
      enabledKeyAnnounce = {}, enabledCompletionTimed = {}, enabledCompletionDepleted = {},
      customKeyAnnounce = {}, customCompletionTimed = {}, customCompletionDepleted = {},
    },
  }
end

return data
