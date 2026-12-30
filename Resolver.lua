local ADDON_NAME, ns = ...

-- The sets that apply are calculated from top to bottom: each adds its add-ons or removes them. The result is what a
-- character should have enabled, plus this add-on. Dependencies are resolved when an add-on is ticked.
-- `catalog` is { names = { ... }, byName = { [name] = { index, title, group, deps = { ... } } } } of installed
-- add-ons.
local Resolver = {}
ns.Resolver = Resolver

function Resolver.ActiveSets(db, ctx)
  local active = {}
  for _, set in ipairs(db.sets) do
    if ns.Conditions.Matches(set, ctx) then
      active[#active + 1] = set
    end
  end
  return active
end

-- Returns the result (name -> true). Add-ons that aren't installed are left out.
function Resolver.Target(db, ctx, catalog, selfName)
  local target = {}
  for _, set in ipairs(Resolver.ActiveSets(db, ctx)) do
    for name in pairs(set.addons) do
      if catalog.byName[name] then
        target[name] = not set.subtractive or nil
      end
    end
  end
  if selfName and catalog.byName[selfName] then
    target[selfName] = true
  end
  return target
end

-- What ticking `name` adds to a set: the add-on and the add-ons it requires (recursively).
function Resolver.Related(catalog, name)
  local found, list = {}, {}
  local function add(addon)
    local info = catalog.byName[addon]
    if not info or found[addon] then
      return
    end
    found[addon] = true
    list[#list + 1] = addon
    for _, dep in ipairs(info.deps) do
      add(dep)
    end
  end
  add(name)
  return list
end

-- The installed add-ons `name` requires, directly or not, that `target` leaves out: without them it can't load.
function Resolver.MissingDeps(catalog, target, name)
  local missing = {}
  for _, related in ipairs(Resolver.Related(catalog, name)) do
    if related ~= name and not target[related] then
      missing[#missing + 1] = related
    end
  end
  return missing
end
