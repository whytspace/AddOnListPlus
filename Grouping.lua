local ADDON_NAME, ns = ...

-- Orders the AddOn List by set or as one list; "category" leaves Blizzard's own grouping in place.
-- Entries are { name, title, group }: `group` is the add-on's Group metadata, which the game sets to the parent's name
-- for add-ons that belong to another, such as boss modules.
local Grouping = {}
ns.Grouping = Grouping

Grouping.MODES = { "category", "set", "none" }

-- Which add-ons a list shows: only the ones the character has enabled, all of them, or only the others. In the
-- order of the switch's positions, left to right.
Grouping.SHOWN = { "enabled", "all", "disabled" }

-- Whether a list set to `show` lists an add-on that is `enabled` (true) or not. Anything unknown shows all.
function Grouping.Shows(show, enabled)
  if show == "enabled" then
    return enabled == true
  elseif show == "disabled" then
    return enabled ~= true
  end
  return true
end

local function sortKey(entry)
  return (entry.title or entry.name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
end

-- Orders entries by title, ignoring color codes and case.
local function byTitle(entries)
  local keys = {}
  for _, entry in ipairs(entries) do
    keys[entry] = sortKey(entry)
  end
  return function(a, b)
    return keys[a] < keys[b]
  end
end

-- Orders entries as the game lists them.
local function byIndex(a, b)
  return a.index < b.index
end

-- Splits entries into parents and, by parent name, the children nested under them. An entry whose parent isn't
-- among the entries is a parent itself. With `ownParentsOnly`, as in the game's list, only an add-on that is its
-- group's own parent takes children, so no add-on ends up nested under another child.
local function nest(entries, ownParentsOnly)
  local present = {}
  for _, entry in ipairs(entries) do
    if not ownParentsOnly or entry.group == nil or entry.group == entry.name then
      present[entry.name] = true
    end
  end
  local parents, children = {}, {}
  for _, entry in ipairs(entries) do
    local parent = entry.group
    if parent and parent ~= entry.name and present[parent] then
      children[parent] = children[parent] or {}
      table.insert(children[parent], entry)
    else
      parents[#parents + 1] = entry
    end
  end
  return parents, children
end

-- Items of one section: `parents` with their children nested, both in `less` order.
local function items(parents, children, less)
  table.sort(parents, less)
  local list = {}
  for index, entry in ipairs(parents) do
    local nested = children[entry.name] or {}
    table.sort(nested, less)
    local names = {}
    for childIndex, child in ipairs(nested) do
      names[childIndex] = child.name
    end
    list[index] = { name = entry.name, children = names }
  end
  return list
end

-- Items of the entries of one section in title order.
local function titled(entries)
  local parents, children = nest(entries)
  return items(parents, children, byTitle(entries))
end

local function filtered(entries, matches)
  local shown = {}
  for _, entry in ipairs(entries) do
    if not matches or matches(entry) then
      shown[#shown + 1] = entry
    end
  end
  return shown
end

-- Sections { { title = string or nil, items = { { name, children = { name, ... } }, ... } }, ... } for `mode`
-- ("set" or "none"). `matches(entry)` filters the entries; empty sections are left out.
function Grouping.Build(mode, db, entries, matches, unsetTitle)
  local shown = filtered(entries, matches)

  if mode ~= "set" then
    return { { items = titled(shown) } }
  end

  local sections, inAnySet = {}, {}
  for _, set in ipairs(ns.Sets.Sorted(db)) do
    local members = {}
    for _, entry in ipairs(shown) do
      if set.addons[entry.name] then
        members[#members + 1] = entry
        inAnySet[entry.name] = true
      end
    end
    if #members > 0 then
      sections[#sections + 1] = { title = set.name, items = titled(members) }
    end
  end
  local rest = {}
  for _, entry in ipairs(shown) do
    if not inAnySet[entry.name] then
      rest[#rest + 1] = entry
    end
  end
  if #rest > 0 then
    sections[#sections + 1] = { title = unsetTitle, items = titled(rest) }
  end
  return sections
end

-- Sections as the game's own list has them: one per Category, by name; add-ons without one last and untitled, except
-- Blizzard's secure ones, which the game puts under `uncategorizedTitle`. Entries are { name, title, group, category,
-- secure, index } for every installed add-on. A child follows its parent into the parent's section; one whose parent
-- isn't shown stands alone among the untitled. Add-ons keep the game's order.
function Grouping.BuildCategories(entries, matches, uncategorizedTitle)
  local parents, children = nest(filtered(entries, matches), true)

  local byCategory, titles, untitled = {}, {}, {}
  for _, entry in ipairs(parents) do
    local category
    if entry.group == nil or entry.group == entry.name then
      category = entry.category or (entry.secure and uncategorizedTitle) or nil
    end
    if category then
      if not byCategory[category] then
        byCategory[category] = {}
        titles[#titles + 1] = category
      end
      table.insert(byCategory[category], entry)
    else
      untitled[#untitled + 1] = entry
    end
  end
  table.sort(titles, function(a, b)
    local lowerA, lowerB = a:lower(), b:lower()
    if lowerA == lowerB then
      return a < b
    end
    return lowerA < lowerB
  end)

  local sections = {}
  for _, title in ipairs(titles) do
    sections[#sections + 1] = { title = title, items = items(byCategory[title], children, byIndex) }
  end
  if #untitled > 0 then
    sections[#sections + 1] = { items = items(untitled, children, byIndex) }
  end
  return sections
end
