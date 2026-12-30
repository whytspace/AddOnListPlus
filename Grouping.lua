local ADDON_NAME, ns = ...

-- Orders the AddOn List by set or as one list; "category" leaves Blizzard's own grouping in place.
-- Entries are { name, title, group }: `group` is the add-on's Group metadata, which the game sets to the parent's name
-- for add-ons that belong to another, such as boss modules.
local Grouping = {}
ns.Grouping = Grouping

Grouping.MODES = { "category", "set", "none" }
-- Which add-ons the list can show with the result selected, with a set selected, and while sets don't decide. "on" are
-- the ones in the selected set, or the enabled ones otherwise; "off" are the others.
Grouping.SHOWN = {
  result = { "all", "on", "off", "changes" },
  set = { "all", "on", "off" },
  unmanaged = { "all", "on", "off" },
}

local function sortKey(entry)
  return (entry.title or entry.name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
end

-- Items of one section: parents with their children nested, both sorted by title.
local function items(entries)
  local inSection, keys = {}, {}
  for _, entry in ipairs(entries) do
    inSection[entry.name] = true
    keys[entry] = sortKey(entry)
  end
  local function byTitle(a, b)
    return keys[a] < keys[b]
  end
  local parents, children = {}, {}
  for _, entry in ipairs(entries) do
    local parent = entry.group
    if parent and parent ~= entry.name and inSection[parent] then
      children[parent] = children[parent] or {}
      table.insert(children[parent], entry)
    else
      parents[#parents + 1] = entry
    end
  end
  table.sort(parents, byTitle)
  local list = {}
  for index, entry in ipairs(parents) do
    local nested = children[entry.name] or {}
    table.sort(nested, byTitle)
    local names = {}
    for childIndex, child in ipairs(nested) do
      names[childIndex] = child.name
    end
    list[index] = { name = entry.name, children = names }
  end
  return list
end

-- Sections { { title = string or nil, items = { { name, children = { name, ... } }, ... } }, ... } for `mode`
-- ("set" or "none"). `matches(entry)` filters the entries; empty sections are left out.
function Grouping.Build(mode, db, entries, matches, unsetTitle)
  local shown = {}
  for _, entry in ipairs(entries) do
    if not matches or matches(entry) then
      shown[#shown + 1] = entry
    end
  end

  if mode ~= "set" then
    return { { items = items(shown) } }
  end

  local sections, inAnySet = {}, {}
  for _, set in ipairs(db.sets) do
    local members = {}
    for _, entry in ipairs(shown) do
      if set.addons[entry.name] then
        members[#members + 1] = entry
        inAnySet[entry.name] = true
      end
    end
    if #members > 0 then
      sections[#sections + 1] = { title = ns.Sets.Label(set), items = items(members) }
    end
  end
  local rest = {}
  for _, entry in ipairs(shown) do
    if not inAnySet[entry.name] then
      rest[#rest + 1] = entry
    end
  end
  if #rest > 0 then
    sections[#sections + 1] = { title = unsetTitle, items = items(rest) }
  end
  return sections
end

-- Removes the nodes below `parent` that `keeps(data)` turns down, except those with a remaining node below them.
-- Works on the game's tree nodes; the caller invalidates their data provider afterwards.
function Grouping.Prune(parent, keeps)
  local nodes = parent:GetNodes()
  for index = #nodes, 1, -1 do
    local node = nodes[index]
    Grouping.Prune(node, keeps)
    if #node:GetNodes() == 0 and not keeps(node:GetData()) then
      parent:Remove(node, true)
    end
  end
end
