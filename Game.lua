local ADDON_NAME, ns = ...

-- The only place that reads or changes the game's add-on state; everything else works on plain tables.
local Game = {}
ns.Game = Game

function Game.Character()
  return UnitGUID("player")
end

-- Installed add-ons with their index, title, Group metadata, and required add-ons. Blizzard's own add-ons are left
-- out.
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
      }
    end
  end
  return catalog
end

-- Every installed add-on as the game's own list has it, Blizzard's included: { name, title, group, category, secure,
-- index }. `secure` marks Blizzard's own, which the game lists under "Uncategorized" when they have no Category.
function Game.Entries()
  local entries = {}
  for index = 1, C_AddOns.GetNumAddOns() do
    entries[index] = {
      name = C_AddOns.GetAddOnName(index),
      title = C_AddOns.GetAddOnTitle(index),
      group = C_AddOns.GetAddOnMetadata(index, "Group"),
      category = C_AddOns.GetAddOnMetadata(index, "Category"),
      secure = C_AddOns.GetAddOnSecurity ~= nil and C_AddOns.GetAddOnSecurity(index) == "SECURE",
      index = index,
    }
  end
  return entries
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

-- The ones of Game.Entries() this character has enabled (name -> true).
function Game.EnabledAmong(entries)
  local enabled = {}
  for _, entry in ipairs(entries) do
    if entry.name and Game.IsEnabled(entry.name) then
      enabled[entry.name] = true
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

-- The player's guild as its club id (what sets store), name and the player's rank. Nil when not in a guild or
-- while the game is still loading it.
function Game.Guild()
  local id = C_Club.GetGuildClubId()
  local name, rank = GetGuildInfo("player")
  if id and name then
    return id, name, rank
  end
end

-- Whether the player is in a guild the game hasn't loaded yet; the guild conditions can't be checked until it has.
function Game.GuildPending()
  return IsInGuild() and Game.Guild() == nil
end

-- The emblem on the player's guild tabard as { style, r, g, b }; nil without a tabard design.
function Game.GuildEmblem()
  local info = C_GuildInfo.GetGuildTabardInfo("player")
  if info then
    local r, g, b = info.emblemColor:GetRGB()
    return { style = info.emblemStyle, r = r, g = g, b = b }
  end
end

-- Rank names of the player's guild, highest first.
function Game.GuildRanks()
  local ranks = {}
  for index = 1, GuildControlGetNumRanks() do
    ranks[index] = GuildControlGetRankName(index)
  end
  return ranks
end

-- GetProfessions answers in fixed slots (two main professions, Archaeology, Fishing, Cooking, and First Aid on
-- Classic) and leaves the unlearned ones nil, so it is read by slot.
local PROFESSION_SLOTS = 6

-- Classic Era (2) and TBC Anniversary (5) leave GetProfessions empty; their Skills frame lists skill lines by name.
local SKILL_LINE_PROJECTS = { [2] = true, [5] = true }

-- Skill line ids of the professions in the Skills frame, matched by the name the client shows for each.
local function skillLineProfessions()
  local ids = {}
  for _, id in ipairs(ns.Conditions.PROFESSIONS) do
    local name = C_TradeSkillUI.GetTradeSkillDisplayName(id)
    if name then
      ids[name] = id
    end
  end
  local professions = {}
  for index = 1, GetNumSkillLines() do
    local id = ids[GetSkillLineInfo(index)]
    if id then
      professions[id] = true
    end
  end
  return professions
end

-- Skill line ids of the player's professions (id -> true); GetProfessionInfo's 7th return.
function Game.Professions()
  if SKILL_LINE_PROJECTS[WOW_PROJECT_ID] then
    return skillLineProfessions()
  end
  local professions = {}
  local slots = { GetProfessions() }
  for slot = 1, PROFESSION_SLOTS do
    local index = slots[slot]
    if index then
      professions[select(7, GetProfessionInfo(index))] = true
    end
  end
  return professions
end

-- "controller" or "keyboard" by Blizzard's Enable Gamepad UI setting; nil where the client has no such setting.
function Game.Interface()
  if C_InputInterfaceStyle and C_CVar.GetCVar("InputDeviceInterfaceStyle") ~= nil then
    local gamepad = C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
    return gamepad and "controller" or "keyboard"
  end
end

function Game.Context()
  local _, class = UnitClass("player")
  local maxLevel = Game.MaxLevel()
  local _, instance, difficulty = GetInstanceInfo()
  local guild, _, guildRank = Game.Guild()
  return {
    character = Game.CharacterName(),
    class = class,
    faction = UnitFactionGroup("player"),
    guild = guild,
    guildRank = guildRank,
    professions = Game.Professions(),
    level = UnitLevel("player"),
    maxLevel = maxLevel ~= nil and UnitLevel("player") >= maxLevel,
    instance = instance or "none",
    mythic = instance == "party" and (difficulty == MYTHIC_KEYSTONE or difficulty == MYTHIC_DUNGEON),
    delve = C_PartyInfo and C_PartyInfo.IsDelveInProgress and C_PartyInfo.IsDelveInProgress() or false,
    interface = Game.Interface(),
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
