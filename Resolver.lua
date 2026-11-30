local ADDON_NAME, ns = ...

-- The add-ons a character should have enabled are exactly those in the sets that apply. Dependencies are resolved
-- when an add-on is ticked, so a set always lists everything it needs.
-- `catalog` is { names = { ... }, byName = { [name] = { index, title, group, deps = { ... }, lod = bool } } } of
-- installed add-ons.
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

-- Returns target (name -> true) and reasons (name -> { sets = { set, ... } } or { self = true }). Add-ons that
-- aren't installed are left out.
function Resolver.Target(db, ctx, catalog, selfName)
  local target, reasons = {}, {}
  for _, set in ipairs(Resolver.ActiveSets(db, ctx)) do
    for name in pairs(set.addons) do
      if catalog.byName[name] then
        target[name] = true
        reasons[name] = reasons[name] or { sets = {} }
        table.insert(reasons[name].sets, set)
      end
    end
  end
  if selfName and catalog.byName[selfName] then
    target[selfName] = true
    reasons[selfName] = { self = true }
  end
  return target, reasons
end

-- Load-on-demand add-ons that require `name`, and theirs in turn, such as option panels and boss modules.
function Resolver.Children(catalog, name)
  local found, list = { [name] = true }, {}
  local changed = true
  while changed do
    changed = false
    for _, other in ipairs(catalog.names) do
      local info = catalog.byName[other]
      if not found[other] and info.lod then
        for _, dep in ipairs(info.deps) do
          if found[dep] then
            found[other] = true
            list[#list + 1] = other
            changed = true
            break
          end
        end
      end
    end
  end
  return list
end

-- What ticking `name` adds to a set: the add-on, the add-ons it requires (recursively) and its load-on-demand
-- children.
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
  for _, child in ipairs(Resolver.Children(catalog, name)) do
    add(child)
  end
  return list
end
