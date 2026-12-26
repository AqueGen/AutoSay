-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
local game = require("tests.game")

local function read(path)
  local file = assert(io.open(path))
  local text = file:read("*a")
  file:close()
  return text
end

describe("Libraries", function()
  it("keep AceConfig, AceGUI and AceDBOptions out", function()
    local found = {}
    local files = { "AutoSay.toc", ".pkgmeta" }
    for _, file in ipairs(game.Toc()) do if not file:find("^Libs/") then files[#files + 1] = file end end
    for _, file in ipairs(files) do
      for _, name in ipairs({ "AceConfig", "AceGUI", "AceDBOptions" }) do
        if read(file):find(name, 1, true) then found[#found + 1] = file .. ": " .. name end
      end
    end
    assert.same({}, found)
  end)

  it("come from the packager or from this repository", function()
    local externals, committed, missing = read(".pkgmeta"), read(".gitignore"), {}
    for _, file in ipairs(game.Toc()) do
      local name = file:match("^Libs/([^/]+)/")
      if name and not externals:find("  Libs/" .. name .. ":", 1, true) then
        local copy = committed:find("!Libs/" .. name .. "/", 1, true) and io.open(file)
        if copy then copy:close() else missing[#missing + 1] = name end
      end
    end
    assert.same({}, missing)
  end)
end)
