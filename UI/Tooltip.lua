local ADDON_NAME, ns = ...

local L = ns.L

-- Adds sets and performance impact to the AddOn List's add-on tooltip.
local Tooltip = {}
ns.Tooltip = Tooltip

local runtime = ns.runtime

local LEVEL_NAMES = { "Very low", "Low", "Moderate", "High", "Very high" }

-- The sets that list the add-on in the order they apply, as "+ Default, – Raid".
local function setsLine(name)
  local ctx = ns.Game.Context()
  local parts = {}
  for _, set in ipairs(ns.Sets.Containing(ns.db, name)) do
    parts[#parts + 1] = ns.AddonListUI.SetLabel(set, ctx)
  end
  if #parts > 0 then
    return string.format(L["Sets: %s"], table.concat(parts, ", "))
  end
  return L["Sets: none"]
end

-- The lines this add-on adds, as { text, r, g, b, wrap }.
local function buildLines(name, highlight)
  local lines = { { " ", 1, 1, 1 } }
  local function add(text, r, g, b, wrap)
    lines[#lines + 1] = { text, r, g, b, wrap }
  end
  add(setsLine(name), 1, 1, 1, true)
  local target = ns.AddonListUI.Result().target
  if target then
    local player = UnitName("player")
    if name == ADDON_NAME then
      add(L["Always loads"], 1, 0.82, 0)
    elseif not target[name] then
      add(string.format(L["Doesn't load for %s"], player), 1, 0.82, 0)
    else
      local missing = ns.Resolver.MissingDeps(runtime.catalog, target, name)
      if #missing > 0 then
        add(string.format(L["Can't load without %s"], table.concat(missing, ", ")), 1, 0.3, 0.3, true)
      else
        add(string.format(L["Loads for %s"], player), 1, 0.82, 0)
      end
    end
  end
  if highlight then
    local set = ns.AddonListUI.SelectedSet()
    if set then
      add(string.format(L["Click: add to or remove from %s"], ns.Sets.Label(set)), 0.6, 0.6, 0.6, true)
    end
    if set and not set.subtractive then
      add(string.format(L["Shift-click: move to %s"], ns.Sets.Label(set)), 0.6, 0.6, 0.6, true)
    end
    add(set and L["Right-click: choose its sets"] or L["Click: choose its sets"], 0.6, 0.6, 0.6, true)
  end

  local share = C_AddOns.IsAddOnLoaded(name) and ns.Performance.SessionShare(name)
  if share then
    local level = ns.Performance.Level(share)
    local color = ns.AddonListUI.LEVEL_COLORS[level]
    add(string.format(L["Impact: %s"], L[LEVEL_NAMES[level]]), color[1], color[2], color[3])
    local spikes = ns.Performance.Metric(name, "CountTimeOver5Ms")
    if spikes and spikes > 0 then
      add(string.format(L["Frames over 5 ms: %d"], spikes), 1, 1, 1)
    end
  end
  return lines
end

-- Blizzard rebuilds the tooltip every frame while it shows; the added lines only change with the sets or a new
-- performance sample (Tooltip.Invalidate).
local cache = {}

function Tooltip.Invalidate()
  cache.key = nil
end

local function onUpdate(owner)
  local name = C_AddOns.GetAddOnName(owner:GetID())
  if not name or not runtime.catalog or not runtime.catalog.byName[name] then
    return
  end
  local highlight = runtime.tooltipFromCheckbox and ns.Events.UsesSets() or false
  local key = name .. (highlight and "+" or "-")
  if cache.key ~= key then
    cache.key, cache.lines = key, buildLines(name, highlight)
  end
  for _, line in ipairs(cache.lines) do
    AddonTooltip:AddLine(unpack(line, 1, 5))
  end
  AddonTooltip:Show()
end

function Tooltip.Setup()
  if AddonTooltip_Update and AddonTooltip then
    hooksecurefunc("AddonTooltip_Update", onUpdate)
  end
end
