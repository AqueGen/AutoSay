-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local data = require("tests.data")

local function tocFiles()
  local files = {}
  for line in io.lines("AutoSay.toc") do
    local file = line:match("^([^#%s].-%.lua)%s*$")
    if file and not file:find("^Libs") then files[#files + 1] = (file:gsub("\\", "/")) end
  end
  return files
end

local function read(path)
  local file = assert(io.open(path))
  local text = file:read("*a")
  file:close()
  return text
end

describe("locale", function()
  local L = {}
  _G.LibStub = function() return { NewLocale = function() return L end } end
  assert(loadfile("Locales/enUS.lua"))("AutoSay", {})

  it("has every key the code names", function()
    local missing = {}
    for _, file in ipairs(tocFiles()) do
      for key in read(file):gmatch('L%["([^"<]*)"%]') do
        if rawget(L, key) == nil then missing[#missing + 1] = file .. ": " .. key end
      end
    end
    assert.same({}, missing)
  end)

  it("has every key the code builds", function()
    local ns = data.Load()
    for _, style in ipairs(ns.MessageStyles) do
      assert.is_string(L["Style " .. style])
      assert.is_string(L["Style " .. style .. " voice"])
    end
    for _, pool in ipairs(ns.StylePools) do assert.is_string(L[pool.header]) end
    for _, channel in ipairs(ns.Channels) do assert.is_string(L[channel.chat]) end
    for _, name in ipairs({ "join", "reconnect", "login", "newcomer", "key", "timed", "leave", "run end", "logout" }) do
      assert.is_string(L["Preview " .. name])
    end
  end)
end)
