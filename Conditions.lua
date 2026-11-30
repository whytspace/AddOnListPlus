local ADDON_NAME, ns = ...

-- A set applies when every condition type it uses matches. Most types are a list of values (any one matches); the
-- level is a range { min, max }, where min "max" means max level and a missing bound means no limit.
-- The context (`ctx`) is the player's current state: { character, class, faction, level, maxLevel, instance, mythic,
-- delve }.
local Conditions = {}
ns.Conditions = Conditions

Conditions.FACTIONS = { "Alliance", "Horde" }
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

-- In check order.
Conditions.TYPES = {
  { key = "character", matches = oneOf("character") },
  { key = "class", matches = oneOf("class") },
  { key = "faction", matches = oneOf("faction") },
  { key = "level", matches = inLevelRange },
  { key = "instance", matches = inLocation },
}

-- Condition types that change during a session; the others are fixed for a character at login.
Conditions.DYNAMIC = { level = true, instance = true }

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

function Conditions.Clear(set)
  set.conditions = {}
end
