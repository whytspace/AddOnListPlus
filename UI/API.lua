local ADDON_NAME, ns = ...

local L = ns.L

-- Public API for macros and other add-ons. Fires the EventRegistry event "AddOnListPlus.Mismatch" (changes) when a
-- check finds that the running add-ons don't match the sets.
-- A set is given by its name (case ignored) or id. Edits return a result, or nil and an error message.
AddOnListPlus = {}

local runtime = ns.runtime

local function setInfo(set)
  local addons = ns.SortedKeys(set.addons)
  return {
    id = set.id,
    name = set.name,
    addons = addons,
    subtractive = set.subtractive == true,
    autoAddNew = set.autoAddNew,
    enabled = not set.disabled,
  }
end

local function findSet(set)
  if type(set) == "number" then
    local found = ns.Sets.Find(ns.db, set)
    if found then
      return found
    end
    return nil, string.format(L["no set with the id %d."], set)
  end
  local found, problem = ns.Sets.FindByName(ns.db, set)
  if found then
    return found
  end
  if problem == "ambiguous" then
    return nil, string.format(L["more than one set is named %s."], tostring(set))
  end
  return nil, string.format(L["no set named %s."], tostring(set))
end

-- A name for a new or renamed set: trimmed, not empty, not taken by a set other than `except`.
local function freeName(name, except)
  local trimmed = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
  if trimmed == "" then
    return nil, L["a set needs a name."]
  end
  local taken, problem = ns.Sets.FindByName(ns.db, trimmed)
  if (taken and taken ~= except) or problem == "ambiguous" then
    return nil, string.format(L["a set named %s already exists."], trimmed)
  end
  return trimmed
end

-- Runs `change` on the saved sets, then applies them to this character and saves that, so a plain /reload keeps it.
local function edit(change)
  if not runtime.catalog then
    return nil, L["sets can only change once you're in the world."]
  end
  -- Closing the AddOn List without Okay restores the sets it opened with, which would drop this edit.
  if AddonList and AddonList:IsShown() then
    return nil, L["close the AddOn List first."]
  end
  local result, problem = change()
  if result == nil then
    return nil, problem
  end
  ns.AddonListUI.ApplyEdits()
  C_AddOns.SaveAddOns()
  return result
end

-- All sets in the order they apply: { { id, name, addons = { name, ... }, subtractive, autoAddNew, enabled }, ... }.
-- A subtractive set removes its add-ons from what the sets before it add.
function AddOnListPlus.GetSets()
  local list = {}
  for index, set in ipairs(ns.db.sets) do
    list[index] = setInfo(set)
  end
  return list
end

-- The sets that apply to this character right now.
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

-- Whether a set applies to this character right now.
function AddOnListPlus.IsSetActive(set)
  local found, problem = findSet(set)
  if not found then
    return nil, problem
  end
  return (ns.Conditions.Matches(found, ns.Game.Context()))
end

-- Overrides a set for this character: true is always on, false always off, nil follows the shared setting again.
-- Returns true.
function AddOnListPlus.SetOverride(set, enabled)
  return edit(function()
    local found, problem = findSet(set)
    if not found then
      return nil, problem
    end
    local override = enabled and "on" or enabled == false and "off" or nil
    ns.Sets.SetOverride(found, ns.Game.CharacterName(), override)
    return true
  end)
end

-- Switches a set on or off for all characters; one with an override keeps it. Returns true.
function AddOnListPlus.SetEnabled(set, enabled)
  return edit(function()
    local found, problem = findSet(set)
    if not found then
      return nil, problem
    end
    found.disabled = not enabled or nil
    return true
  end)
end

function AddOnListPlus.EnableSet(set)
  return AddOnListPlus.SetEnabled(set, true)
end

function AddOnListPlus.DisableSet(set)
  return AddOnListPlus.SetEnabled(set, false)
end

-- Switches a set on if it's off and off if it's on, for all characters. Returns whether it's on now.
function AddOnListPlus.ToggleSet(set)
  local found, problem = findSet(set)
  if not found then
    return nil, problem
  end
  local enabled = found.disabled == true
  local ok, editProblem = AddOnListPlus.SetEnabled(found.id, enabled)
  if not ok then
    return nil, editProblem
  end
  return enabled
end

-- Creates an empty set that applies everywhere. Returns its id.
function AddOnListPlus.CreateSet(name)
  return edit(function()
    local trimmed, problem = freeName(name)
    if not trimmed then
      return nil, problem
    end
    return ns.Sets.Create(ns.db, trimmed).id
  end)
end

-- Returns true.
function AddOnListPlus.RenameSet(set, name)
  return edit(function()
    local found, problem = findSet(set)
    if not found then
      return nil, problem
    end
    local trimmed, nameProblem = freeName(name, found)
    if not trimmed then
      return nil, nameProblem
    end
    return ns.Sets.Rename(ns.db, found.id, trimmed)
  end)
end

-- Deleting the last set starts the setup again. Returns true.
function AddOnListPlus.DeleteSet(set)
  return edit(function()
    local found, problem = findSet(set)
    if not found then
      return nil, problem
    end
    return ns.Sets.Delete(ns.db, found.id)
  end)
end

-- Puts an installed add-on (its folder name) into a set, or takes it out. Returns true.
function AddOnListPlus.SetAddOn(set, addon, included)
  return edit(function()
    local found, problem = findSet(set)
    if not found then
      return nil, problem
    end
    if included and not runtime.catalog.byName[addon] then
      return nil, string.format(L["no add-on named %s is installed."], tostring(addon))
    end
    ns.Sets.SetAddOn(found, addon, included)
    return true
  end)
end

function AddOnListPlus.AddAddOn(set, addon)
  return AddOnListPlus.SetAddOn(set, addon, true)
end

function AddOnListPlus.RemoveAddOn(set, addon)
  return AddOnListPlus.SetAddOn(set, addon, false)
end
