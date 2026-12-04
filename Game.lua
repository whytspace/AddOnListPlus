local ADDON_NAME, ns = ...

-- The only place that reads or changes the game's add-on state; everything else works on plain tables.
local Game = {}
ns.Game = Game

function Game.Character()
  return UnitGUID("player")
end

-- Installed add-ons with their index, title, Group metadata, required add-ons and load-on-demand flag. Blizzard's
-- own add-ons are left out.
function Game.Catalog()
  local catalog = { names = {}, byName = {} }
  for index = 1, C_AddOns.GetNumAddOns() do
    local name = C_AddOns.GetAddOnName(index)
    if name and not name:match("^Blizzard_") then
      local deps = {}
      for _, dep in ipairs({ C_AddOns.GetAddOnDependencies(index) }) do
        if type(dep) == "string" and dep ~= "" then
          deps[#deps + 1] = dep
        end
      end
      catalog.names[#catalog.names + 1] = name
      catalog.byName[name] = {
        index = index,
        title = C_AddOns.GetAddOnTitle(index),
        group = C_AddOns.GetAddOnMetadata(index, "Group"),
        deps = deps,
        lod = C_AddOns.IsAddOnLoadOnDemand(index) and true or false,
      }
    end
  end
  return catalog
end

function Game.IsEnabled(name)
  return C_AddOns.GetAddOnEnableState(name, Game.Character()) > 0
end

-- Add-ons this character has enabled (name -> true).
function Game.Enabled(catalog)
  local enabled = {}
  for _, name in ipairs(catalog.names) do
    if Game.IsEnabled(name) then
      enabled[name] = true
    end
  end
  return enabled
end

function Game.MaxLevel()
  if GetMaxLevelForPlayerExpansion then
    return GetMaxLevelForPlayerExpansion()
  elseif GetMaxPlayerLevel then
    return GetMaxPlayerLevel()
  end
  return MAX_PLAYER_LEVEL
end

-- Difficulty IDs (DifficultyUtil.ID): a Mythic dungeon becomes Mythic Keystone once the key starts. Both count as
-- Mythic, so starting a key never asks for a reload.
local MYTHIC_KEYSTONE = 8
local MYTHIC_DUNGEON = 23

-- How sets name this character: "Name-Realm", or "Name Surname" on WoW Forever, which has surnames instead of realms.
function Game.CharacterName()
  local name, surname = UnitName("player")
  local realm = GetRealmName()
  if realm and realm ~= "" then
    return name .. "-" .. realm
  end
  if surname and surname ~= "" then
    return name .. " " .. surname
  end
  return name
end

-- The name version 1 saved for this character on WoW Forever ("Name-"), when it differs from the current one.
function Game.LegacyCharacterName()
  local legacy = UnitName("player") .. "-" .. (GetRealmName() or "")
  if legacy ~= Game.CharacterName() then
    return legacy
  end
end

function Game.Context()
  local _, class = UnitClass("player")
  local maxLevel = Game.MaxLevel()
  local _, instance, difficulty = GetInstanceInfo()
  return {
    character = Game.CharacterName(),
    class = class,
    faction = UnitFactionGroup("player"),
    level = UnitLevel("player"),
    maxLevel = maxLevel ~= nil and UnitLevel("player") >= maxLevel,
    instance = instance or "none",
    mythic = instance == "party" and (difficulty == MYTHIC_KEYSTONE or difficulty == MYTHIC_DUNGEON),
    delve = C_PartyInfo and C_PartyInfo.IsDelveInProgress and C_PartyInfo.IsDelveInProgress() or false,
  }
end

-- Enables and disables add-ons for this character so its enabled add-ons equal `target`. Takes effect on reload.
function Game.Apply(catalog, target)
  local character = Game.Character()
  for _, name in ipairs(catalog.names) do
    local enabled = Game.IsEnabled(name)
    if target[name] and not enabled then
      C_AddOns.EnableAddOn(name, character)
    elseif enabled and not target[name] then
      C_AddOns.DisableAddOn(name, character)
    end
  end
end
