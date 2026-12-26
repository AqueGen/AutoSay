-- Copyright (c) 2026 AqueGen. All rights reserved. See LICENSE.
-- The whole addon, loaded in TOC order over fake frames and a fake AceDB.
require("tests.wow_stub")
local game = {}

local function nothing() end

local Frame = {}
local function newFrame(kind, parent)
  local frame = { kind = kind, parent = parent, shown = true, enabled = true, text = "", width = 0, height = 0, scripts = {}, points = {} }
  game.frames[#game.frames + 1] = frame
  return setmetatable(frame, { __index = function(_, key)
    if Frame[key] then return Frame[key] end
    if type(key) == "string" and key:match("^%u") then return nothing end
  end })
end

function Frame:SetScript(name, handler) self.scripts[name] = handler end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:HookScript(name, handler)
  local old = self.scripts[name]
  self.scripts[name] = old and function(...) old(...) handler(...) end or handler
end
function Frame:Fire(name, ...) if self.scripts[name] then self.scripts[name](self, ...) end end
function Frame:Show()
  if self.shown then return end
  self.shown = true
  self:Fire("OnShow")
end
function Frame:Hide()
  if not self.shown then return end
  self.shown = false
  self:Fire("OnHide")
end
function Frame:SetShown(on) if on then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:SetEnabled(on) self.enabled = on and true or false end
function Frame:IsEnabled() return self.enabled end
function Frame:SetChecked(on) self.checked = on and true or false end
function Frame:GetChecked() return self.checked end
function Frame:SetFontString(text) self.fontString = text end
function Frame:SetText(text)
  self.text = text or ""
  if self.fontString then self.fontString.text = self.text end
  if self.kind == "EditBox" then self:Fire("OnTextChanged", false) end
end
function Frame:GetText() return self.text end
function Frame:GetStringWidth() return #self.text * 6 end
function Frame:GetStringHeight() return 12 end
function Frame:SetWidth(width) self.width = width end
function Frame:SetHeight(height) self.height = height end
function Frame:SetSize(width, height) self.width, self.height = width, height end
function Frame:GetWidth() return self.width end
function Frame:GetHeight() return self.height end
function Frame:GetTop() return self.top or 500 end
function Frame:GetLeft() return self.left or 100 end
function Frame:GetRight() return self:GetLeft() + self.width end
function Frame:GetBottom() return self:GetTop() - self.height end
function Frame:GetFrameLevel() return 1 end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetVerticalScroll() return 0 end
function Frame:GetVerticalScrollRange() return 0 end
function Frame:GetParent() return self.parent end
function Frame:ClearAllPoints() self.points = {} end
function Frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Frame:SetAllPoints() self.points = { { "ALL" } } end
function Frame:SetTextColor(...) self.color = { ... } end
function Frame:SetAlpha(alpha) self.alpha = alpha end
function Frame:SetFrameStrata(strata) self.strata = strata end
function Frame:HasFocus() return self.focus end
function Frame:SetFocus() self.focus = true end
function Frame:ClearFocus() self.focus = false end
function Frame:SetJustifyH(side) self.justify = side end
function Frame:CreateFontString() return newFrame("FontString", self) end
function Frame:CreateTexture() return newFrame("Texture", self) end
function Frame:GetNormalTexture()
  self.normal = self.normal or newFrame("Texture", self)
  return self.normal
end

--- What a click does in the game: nothing on a disabled widget
function Frame:Press(...)
  assert(self:IsVisible(), "the widget is not on the screen")
  if not self.enabled then return end
  if self.kind == "CheckButton" then self:SetChecked(not self.checked) end
  self:Fire("OnClick", ...)
  self:Fire("PostClick", ...)
end

local function copy(value)
  if type(value) ~= "table" then return value end
  local new = {}
  for key, item in pairs(value) do new[key] = copy(item) end
  return new
end
game.Copy = copy

local function fakeDB(_, _, defaults)
  local db = {
    global = copy(defaults.global), char = copy(defaults.char), RegisterCallback = nothing,
    keys = { char = "Ann - Draenor", realm = "Draenor", class = "PALADIN" },
    profiles = { Default = copy(defaults.profile), Raid = copy(defaults.profile) }, current = "Default",
  }
  db.profile = db.profiles.Default
  function db:GetProfiles()
    local names = {}
    for name in pairs(self.profiles) do names[#names + 1] = name end
    return names
  end
  function db:GetCurrentProfile() return self.current end
  function db:SetProfile(name)
    self.profiles[name] = self.profiles[name] or copy(defaults.profile)
    self.current, self.profile = name, self.profiles[name]
    game.Addon:OnProfileSwitched("OnProfileChanged", self, name)
  end
  function db:DeleteProfile(name) self.profiles[name] = nil end
  function db:CopyProfile(name)
    self.profiles[self.current] = copy(self.profiles[name])
    self.profile = self.profiles[self.current]
    game.Addon:OnProfileSwitched("OnProfileCopied", self, name)
  end
  function db:ResetProfile()
    self.profiles[self.current] = copy(defaults.profile)
    self.profile = self.profiles[self.current]
    game.Addon:OnProfileSwitched("OnProfileReset", self)
  end
  return db
end

function game.Toc()
  local files = {}
  for line in io.lines("AutoSay.toc") do
    local file = line:match("^([^#%s]%S*)")
    if file then files[#files + 1] = (file:gsub("\\", "/")) end
  end
  return files
end

--- Runs what C_Timer.After was given
function game.Tick()
  local timers = game.timers
  game.timers = {}
  for _, timer in ipairs(timers) do timer() end
end

function game.Load()
  game.frames, game.timers, game.said = {}, {}, {}
  _G.UIParent = newFrame("Frame")
  _G.CreateFrame = function(kind, name, parent)
    local frame = newFrame(kind, parent)
    if name then _G[name] = frame end
    return frame
  end
  _G.GameTooltip = newFrame("Frame", _G.UIParent)
  _G.GameTooltip_Hide = nothing
  _G.UISpecialFrames, _G.AutoSayDB = {}, nil
  _G.tinsert, _G.strmatch = table.insert, string.match
  _G.wipe = function(t) for key in pairs(t) do t[key] = nil end return t end
  _G.C_Timer = { After = function(_, run) game.timers[#game.timers + 1] = run end }
  _G.GetTime = function() return 1000 end
  _G.UnitClass = function() return "Paladin", "PALADIN" end
  _G.UnitName = function() return "Ann" end
  _G.UnitFactionGroup = function() return "Alliance" end
  _G.UnitGroupRolesAssigned = function() return "TANK" end
  _G.GetSpecialization = nothing
  _G.IsInGuild = function() return true end
  _G.IsInGroup, _G.IsInRaid = nothing, nothing
  _G.CreateColor = function(...) return { ... } end
  _G.C_ChallengeMode = { GetMapUIInfo = nothing }
  _G.Settings = nil

  _G.LibStub = nil
  assert(loadfile("Libs/LibVelvet-1.0/LibStub.lua"))()
  local function library(name, content)
    local lib = _G.LibStub:NewLibrary(name, 1)
    for key, value in pairs(content) do lib[key] = value end
  end
  local locale = {}
  library("AceLocale-3.0", { NewLocale = function() return locale end, GetLocale = function() return locale end })
  library("AceDB-3.0", { New = fakeDB })
  library("AceAddon-3.0", {
    NewAddon = function(_, addon)
      for _, name in ipairs({ "RegisterChatCommand", "RegisterEvent", "CancelTimer", "ScheduleTimer", "SecureHook" }) do addon[name] = nothing end
      function addon.Print(_, text) game.said[#game.said + 1] = text end
      game.Addon = addon
      return addon
    end,
    GetAddon = function() return game.Addon end,
  })
  library("LibDataBroker-1.1", { NewDataObject = function(_, _, object) game.launcher = object return object end })
  library("LibDBIcon-1.0", {
    Register = nothing,
    Show = function() game.minimap = true end,
    Hide = function() game.minimap = false end,
  })

  local ns = {}
  for _, file in ipairs(game.Toc()) do
    if file:find("^Libs/LibVelvet") then
      for line in io.lines(file) do
        local script = line:match('file="(.-)"')
        if script then assert(loadfile("Libs/LibVelvet-1.0/" .. script))("AutoSay", ns) end
      end
    elseif not file:find("^Libs/") then
      assert(loadfile(file))("AutoSay", ns)
    end
  end
  game.Addon:OnInitialize()
  return game.Addon, ns
end

--- CloseSpecialWindows of the game
function game.Escape()
  for _, name in pairs(_G.UISpecialFrames) do
    local frame = _G[name]
    if frame and frame:IsShown() then frame:Hide() end
  end
end

--- Visible widgets of one kind, in the order they were made
function game.Shown(kind)
  local list = {}
  for _, frame in ipairs(game.frames) do
    if frame.kind == kind and frame:IsVisible() then list[#list + 1] = frame end
  end
  return list
end

function game.Button(text)
  for _, frame in ipairs(game.Shown("Button")) do
    if frame.text == text then return frame end
  end
  error("no button " .. text)
end

return game
