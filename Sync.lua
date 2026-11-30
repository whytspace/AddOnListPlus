local ADDON_NAME, ns = ...

-- Compares what the sets want with what is running.
local Sync = {}
ns.Sync = Sync

-- Add-ons to enable and to disable so `current` (name -> true) becomes `target`, both sorted. Only installed add-ons
-- count; `current` may name others.
function Sync.Diff(catalog, target, current)
  local enable, disable = {}, {}
  for _, name in ipairs(catalog.names) do
    if target[name] and not current[name] then
      enable[#enable + 1] = name
    elseif current[name] and not target[name] then
      disable[#disable + 1] = name
    end
  end
  local function byName(a, b)
    return a:lower() < b:lower()
  end
  table.sort(enable, byName)
  table.sort(disable, byName)
  return { enable = enable, disable = disable }
end

function Sync.IsEmpty(changes)
  return #changes.enable == 0 and #changes.disable == 0
end

-- Whether a mismatch should be reported now. `state`: { mode, silenced, inCombat, listShown }.
function Sync.ShouldReport(state)
  return state.mode ~= "ignore" and not state.silenced and not state.inCombat and not state.listShown
end
