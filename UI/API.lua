local ADDON_NAME, ns = ...

-- Public API for macros and other add-ons. Fires the EventRegistry event "AddOnListPlus.Mismatch" (changes) when a
-- check finds that the running add-ons don't match the sets.
AddOnListPlus = {}

local function setInfo(set)
  local addons = ns.SortedKeys(set.addons)
  return { id = set.id, name = set.name, addons = addons, autoAddNew = set.autoAddNew }
end

-- All sets, sorted by name: { { id, name, addons = { name, ... }, autoAddNew }, ... }.
function AddOnListPlus.GetSets()
  local list = {}
  for index, set in ipairs(ns.Sets.Sorted(ns.db)) do
    list[index] = setInfo(set)
  end
  return list
end

-- The sets whose conditions match this character right now.
function AddOnListPlus.GetActiveSets()
  local list = {}
  for index, set in ipairs(ns.Resolver.ActiveSets(ns.db, ns.Game.Context())) do
    list[index] = setInfo(set)
  end
  return list
end

-- { enable = { name, ... }, disable = { name, ... } } to make the running add-ons match the sets.
function AddOnListPlus.GetPendingChanges()
  return ns.Events.PendingChanges()
end

-- Runs the check now and shows the reload prompt if anything differs.
function AddOnListPlus.Check()
  ns.Events.Check(true)
end
