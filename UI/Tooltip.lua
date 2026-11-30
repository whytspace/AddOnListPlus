local ADDON_NAME, ns = ...

local L = ns.L

-- Adds sets and performance impact to the AddOn List's add-on tooltip.
local Tooltip = {}
ns.Tooltip = Tooltip

local runtime = ns.runtime

local LEVEL_NAMES = { "Very low", "Low", "Moderate", "High", "Very high" }

-- With `highlight` (hovering the checkbox), the selected set is green.
local function setsLine(name, highlight)
  local ctx = ns.Game.Context()
  local selected = highlight and ns.AddonListUI.SelectedSet()
  local parts = {}
  for _, set in ipairs(ns.Sets.Containing(ns.db, name)) do
    if set == selected then
      parts[#parts + 1] = GREEN_FONT_COLOR:WrapTextInColorCode(set.name)
    elseif ns.Conditions.Matches(set, ctx) then
      parts[#parts + 1] = set.name
    else
      parts[#parts + 1] = GRAY_FONT_COLOR:WrapTextInColorCode(string.format(L["%s (doesn't apply)"], set.name))
    end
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
  if highlight then
    -- Gold, like a heading: hovering the checkbox is about the sets.
    add(setsLine(name, true), 1, 0.82, 0, true)
    local set = ns.AddonListUI.SelectedSet()
    if set then
      add(string.format(L["Click: add to or remove from %s"], set.name), 0.6, 0.6, 0.6, true)
      add(string.format(L["Shift-click: only in %s"], set.name), 0.6, 0.6, 0.6, true)
    end
  else
    add(setsLine(name), 1, 1, 1, true)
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
  local highlight = runtime.tooltipFromCheckbox and ns.Sets.IsSetUp(ns.db) or false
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
