local ADDON_NAME, ns = ...

-- A set applies when every condition type it uses matches. Most types are a list of values (any one matches); the
-- level is a range { min, max }, where min "max" means max level and a missing bound means no limit. A guild is
-- true for the whole guild or a list of rank names; NO_GUILD stands for characters in no guild.
-- The context (`ctx`) is the player's current state: { character, class, faction, guild, guildRank, professions,
-- level, maxLevel, instance, mythic, delve, interface }, where professions is a set of skill line ids.
local Conditions = {}
ns.Conditions = Conditions

Conditions.FACTIONS = { "Alliance", "Horde" }
-- Blizzard's Enable Gamepad UI setting; only some clients have it.
Conditions.INTERFACES = { "keyboard", "controller" }
-- Locations: GetInstanceInfo()'s instanceType values, plus "mythic" (Mythic and Mythic+ dungeons) and "delve".
Conditions.INSTANCES = { "none", "party", "mythic", "raid", "delve", "pvp", "arena" }

-- A location matches the instance type, and also "mythic" and "delve" where the context says so: a Mythic+
-- dungeon is a dungeon too.
local function inLocation(values, ctx)
  return values[ctx.instance or "none"] == true
    or (values.mythic == true and ctx.mythic == true)
    or (values.delve == true and ctx.delve == true)
end

local function oneOf(field)
  return function(values, ctx)
    return values[ctx[field]] == true
  end
end

local function inLevelRange(range, ctx)
  local low, high = range.min, range.max
  if low == "max" then
    if not ctx.maxLevel then
      return false
    end
  elseif low and ctx.level < low then
    return false
  end
  return not high or ctx.level <= high
end

Conditions.NO_GUILD = "none"

local function inGuild(values, ctx)
  if not ctx.guild then
    return values[Conditions.NO_GUILD] == true
  end
  local entry = values[ctx.guild]
  return entry == true or (type(entry) == "table" and entry[ctx.guildRank] == true)
end

-- Professions as skill line ids: the profession itself ("Engineering"), not one expansion's line of it.
Conditions.PROFESSIONS = { 171, 164, 333, 202, 182, 773, 755, 165, 186, 393, 197, 185, 356, 794, 129 }

-- A character has several professions; any ticked one matches.
local function hasProfession(values, ctx)
  for id in pairs(ctx.professions) do
    if values[id] then
      return true
    end
  end
  return false
end

-- In check order.
Conditions.TYPES = {
  { key = "character", matches = oneOf("character") },
  { key = "class", matches = oneOf("class") },
  { key = "faction", matches = oneOf("faction") },
  { key = "guild", matches = inGuild },
  { key = "profession", matches = hasProfession },
  { key = "level", matches = inLevelRange },
  { key = "instance", matches = inLocation },
  { key = "interface", matches = oneOf("interface") },
}

-- Condition types that change during a session; the others are fixed for a character at login.
Conditions.DYNAMIC = { guild = true, profession = true, level = true, instance = true, interface = true }

local function isSet(values)
  return type(values) == "table" and next(values) ~= nil
end

function Conditions.IsEmpty(set)
  for _, condition in ipairs(Conditions.TYPES) do
    if isSet(set.conditions[condition.key]) then
      return false
    end
  end
  return true
end

-- Returns whether `set` applies in `ctx`, and the keys of the condition types that don't match.
function Conditions.Matches(set, ctx)
  -- A switched-off set never applies.
  if set.disabled then
    return false, { "off" }
  end
  local failed = {}
  for _, condition in ipairs(Conditions.TYPES) do
    local values = set.conditions[condition.key]
    if isSet(values) and not condition.matches(values, ctx) then
      failed[#failed + 1] = condition.key
    end
  end
  return #failed == 0, failed
end

-- How many values of one condition type are ticked; keys may mix strings and numbers.
function Conditions.Count(set, key)
  local count = 0
  for _ in pairs(set.conditions[key] or {}) do
    count = count + 1
  end
  return count
end

function Conditions.Has(set, key, value)
  local values = set.conditions[key]
  return values ~= nil and values[value] == true
end

function Conditions.Toggle(set, key, value)
  local values = set.conditions[key] or {}
  values[value] = not values[value] or nil
  set.conditions[key] = next(values) and values or nil
end

-- Sets one bound of the level range ("min" or "max"); nil removes it.
function Conditions.SetLevelBound(set, bound, value)
  local range = set.conditions.level or {}
  range[bound] = value
  set.conditions.level = next(range) and range or nil
end

-- The level range as slider positions from 1 to `cap`: no minimum is 1, max level and no maximum are `cap`.
function Conditions.LevelPosition(set, bound, cap)
  local value = (set.conditions.level or {})[bound]
  if value == "max" or (bound == "max" and value == nil) then
    return cap
  end
  return value or 1
end

local function stored(bound, position, cap)
  if bound == "min" then
    return position >= cap and "max" or position > 1 and position or nil
  end
  return position < cap and position or nil
end

-- Sets one bound from its slider position. A minimum above the maximum pushes the maximum up, and the other way
-- round, so the range never becomes impossible.
function Conditions.SetLevelPosition(set, bound, position, cap)
  Conditions.SetLevelBound(set, bound, stored(bound, position, cap))
  local other = bound == "min" and "max" or "min"
  local otherPosition = Conditions.LevelPosition(set, other, cap)
  if (bound == "min" and otherPosition < position) or (bound == "max" and otherPosition > position) then
    Conditions.SetLevelBound(set, other, stored(other, position, cap))
  end
end

-- "all" when the whole guild is ticked, "some" when only some of its ranks are, nil otherwise.
function Conditions.GuildState(set, guild)
  local entry = (set.conditions.guild or {})[guild]
  if entry == true then
    return "all"
  end
  return entry and "some" or nil
end

function Conditions.HasRank(set, guild, rank)
  local entry = (set.conditions.guild or {})[guild]
  return entry == true or (entry ~= nil and entry[rank] == true)
end

local function setGuild(set, guild, entry)
  local guilds = set.conditions.guild or {}
  guilds[guild] = entry
  set.conditions.guild = next(guilds) and guilds or nil
end

-- The whole guild ticked turns it off; otherwise the whole guild is ticked.
function Conditions.ToggleGuild(set, guild)
  setGuild(set, guild, Conditions.GuildState(set, guild) ~= "all" or nil)
end

-- Toggles one of the guild's current `ranks` (names, in order). With every rank ticked it is the whole guild again;
-- with none, the guild is dropped.
function Conditions.ToggleRank(set, guild, rank, ranks)
  local entry = (set.conditions.guild or {})[guild]
  local chosen = {}
  if entry == true then
    for _, name in ipairs(ranks) do
      chosen[name] = true
    end
  elseif entry then
    for name in pairs(entry) do
      chosen[name] = true
    end
  end
  chosen[rank] = not chosen[rank] or nil
  local all = true
  for _, name in ipairs(ranks) do
    all = all and chosen[name] == true
  end
  if all then
    setGuild(set, guild, true)
  else
    setGuild(set, guild, next(chosen) and chosen or nil)
  end
end

function Conditions.Clear(set)
  set.conditions = {}
end
