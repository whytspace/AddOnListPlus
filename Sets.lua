local ADDON_NAME, ns = ...

-- Saved add-on sets, in the order they apply: { id, name, addons = { [name] = true }, subtractive,
-- conditions = { [type] = { [value] = true } }, autoAddNew, disabled, except = { [type] = true },
-- overrides = { [character] = "on" or "off" } }. A subtractive set removes its add-ons from what the sets above it add.
local Sets = {}
ns.Sets = Sets

local function newSet(db, name)
  local set = { id = db.nextSetId, name = name, addons = {}, conditions = {}, autoAddNew = false }
  db.nextSetId = db.nextSetId + 1
  return set
end

-- Set up means there is at least one set; without any, the AddOn List shows the setup.
function Sets.IsSetUp(db)
  return db.sets[1] ~= nil
end

-- The set the setup creates: "Default", picking up new add-ons. After that it is a set like any other.
function Sets.CreateDefault(db)
  local set = Sets.Create(db, ns.DEFAULT_SET_NAME)
  set.autoAddNew = true
  return set
end

-- Sorts the sets by name, the order they had before they could be moved.
function Sets.SortByName(db)
  table.sort(db.sets, function(a, b)
    local nameA, nameB = a.name:lower(), b.name:lower()
    if nameA == nameB then
      return a.id < b.id
    end
    return nameA < nameB
  end)
end

-- Moves a set to `index`, counted without the set itself.
function Sets.MoveTo(db, id, index)
  local set, current = Sets.Find(db, id)
  table.remove(db.sets, current)
  table.insert(db.sets, index, set)
end

-- New add-ons are never removed automatically, so a set that becomes subtractive stops taking them.
function Sets.SetSubtractive(set, subtractive)
  set.subtractive = subtractive or nil
  if subtractive then
    set.autoAddNew = false
  end
end

-- "+", or an en dash as the minus: WoW's fonts may lack the real minus sign.
function Sets.Sign(set)
  return set.subtractive and "\226\128\147" or "+"
end

-- The set's name with its sign, as in "+ Raid".
function Sets.Label(set)
  return Sets.Sign(set) .. " " .. set.name
end

function Sets.Find(db, id)
  for index, set in ipairs(db.sets) do
    if set.id == id then
      return set, index
    end
  end
end

-- The set named `name`, ignoring case and surrounding spaces. Otherwise nil and "missing" or "ambiguous".
function Sets.FindByName(db, name)
  local wanted = type(name) == "string" and name:match("^%s*(.-)%s*$"):lower() or ""
  local found
  for _, set in ipairs(db.sets) do
    if set.name:lower() == wanted then
      if found then
        return nil, "ambiguous"
      end
      found = set
    end
  end
  if not found then
    return nil, "missing"
  end
  return found
end

function Sets.Create(db, name)
  local set = newSet(db, name)
  db.sets[#db.sets + 1] = set
  return set
end

-- Deletes a set. Deleting the last one starts the setup again.
function Sets.Delete(db, id)
  local set, index = Sets.Find(db, id)
  if not set then
    return false
  end
  table.remove(db.sets, index)
  return true
end

function Sets.Rename(db, id, name)
  local set = Sets.Find(db, id)
  if set and name and name:match("%S") then
    set.name = name:match("^%s*(.-)%s*$")
    return true
  end
  return false
end

function Sets.SetAddOn(set, addon, included)
  set.addons[addon] = included and true or nil
end

-- Makes the set always apply to a character ("on"), never ("off"), or follow the shared setting again (nil).
function Sets.SetOverride(set, character, override)
  local overrides = set.overrides or {}
  overrides[character] = override
  set.overrides = next(overrides) and overrides or nil
end

function Sets.Override(set, character)
  return set.overrides and set.overrides[character]
end

-- Whether the sets decide this character's add-ons.
function Sets.IsManaged(db, character)
  return not db.unmanaged[character]
end

function Sets.SetManaged(db, character, managed)
  db.unmanaged[character] = not managed or nil
end

-- Adds `add` (names) to `set` and removes `remove` (names) from every other additive set: moves add-ons to one set.
function Sets.Move(db, set, add, remove)
  for _, name in ipairs(add) do
    set.addons[name] = true
  end
  for _, other in ipairs(db.sets) do
    if other ~= set and not other.subtractive then
      for _, name in ipairs(remove) do
        other.addons[name] = nil
      end
    end
  end
end

-- The sets that list `addon`, in order.
function Sets.Containing(db, addon)
  local list = {}
  for _, set in ipairs(db.sets) do
    if set.addons[addon] then
      list[#list + 1] = set
    end
  end
  return list
end

-- Setup: a Default set takes the chosen add-ons (name -> true), and every installed add-on counts as known.
function Sets.Seed(db, installed, chosen)
  if Sets.IsSetUp(db) then
    return false
  end
  local default = Sets.CreateDefault(db)
  for _, name in ipairs(installed) do
    db.known[name] = true
    if chosen[name] then
      default.addons[name] = true
    end
  end
  return true
end

-- Adds add-ons never seen before to every set that takes new add-ons. Returns their names.
function Sets.AddNew(db, installed)
  local added = {}
  for _, name in ipairs(installed) do
    if not db.known[name] then
      db.known[name] = true
      added[#added + 1] = name
      for _, set in ipairs(db.sets) do
        if set.autoAddNew then
          set.addons[name] = true
        end
      end
    end
  end
  return added
end

-- Renames a character in the saved characters and in every set's character conditions and overrides.
function Sets.RenameCharacter(db, old, new)
  if db.characters[old] then
    db.characters[new] = db.characters[new] or db.characters[old]
    db.characters[old] = nil
  end
  if db.unmanaged[old] then
    db.unmanaged[old] = nil
    db.unmanaged[new] = true
  end
  for _, set in ipairs(db.sets) do
    local characters = set.conditions.character
    if characters and characters[old] then
      characters[old] = nil
      characters[new] = true
    end
    local override = Sets.Override(set, old)
    if override then
      Sets.SetOverride(set, old, nil)
      Sets.SetOverride(set, new, override)
    end
  end
end

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local result = {}
  for key, inner in pairs(value) do
    result[key] = copy(inner)
  end
  return result
end

-- A copy of all sets, so edits made while the AddOn List is open can be dropped on Cancel.
function Sets.Snapshot(db)
  return { sets = copy(db.sets), nextSetId = db.nextSetId, unmanaged = copy(db.unmanaged) }
end

function Sets.Restore(db, snapshot)
  db.sets = copy(snapshot.sets)
  db.nextSetId = snapshot.nextSetId
  db.unmanaged = copy(snapshot.unmanaged)
end
