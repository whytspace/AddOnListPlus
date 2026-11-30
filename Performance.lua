local ADDON_NAME, ns = ...

-- CPU share per add-on from the game's add-on profiler, computed like the AddOn List's own CPU summary.
local Performance = {}
ns.Performance = Performance

-- Thresholds for the five impact levels, as a share of frame time.
Performance.LEVELS = { 0.001, 0.005, 0.02, 0.05 }

-- The add-on's share of the time spent outside the other add-ons, as Blizzard's AddonList computes it; nil when there
-- is nothing to compare against.
function Performance.Share(appValue, overallValue, addonValue)
  local relativeTotal = appValue - overallValue + addonValue
  if relativeTotal <= 0 then
    return nil
  end
  return addonValue / relativeTotal
end

-- 1 (very low) to 5 (very high).
function Performance.Level(share)
  for level, limit in ipairs(Performance.LEVELS) do
    if share < limit then
      return level
    end
  end
  return #Performance.LEVELS + 1
end

local function profiler()
  return C_AddOnProfiler and C_AddOnProfiler.IsEnabled and C_AddOnProfiler.IsEnabled() and C_AddOnProfiler
end

function Performance.IsAvailable()
  return profiler() and true or false
end

-- Share of frame time `name` used on average this session, or nil.
function Performance.SessionShare(name)
  local api = profiler()
  if not api then
    return nil
  end
  local metric = Enum.AddOnProfilerMetric.SessionAverageTime
  return Performance.Share(
    api.GetApplicationMetric(metric),
    api.GetOverallMetric(metric),
    api.GetAddOnMetric(name, metric)
  )
end

-- Share of frame time each of `names` used over the last 60 frames (name -> share); empty without the profiler.
function Performance.RecentShares(names)
  local shares = {}
  local api = profiler()
  if not api then
    return shares
  end
  local metric = Enum.AddOnProfilerMetric.RecentAverageTime
  local app, overall = api.GetApplicationMetric(metric), api.GetOverallMetric(metric)
  for _, name in ipairs(names) do
    shares[name] = Performance.Share(app, overall, api.GetAddOnMetric(name, metric))
  end
  return shares
end

-- Appends `value` to `history`, keeping the newest `size` values.
function Performance.Push(history, value, size)
  history[#history + 1] = value
  while #history > size do
    table.remove(history, 1)
  end
end

-- Height of a graph point from 0 to 1, relative to `scale`, the highest share any add-on had in the graphs' time
-- span. The square root keeps small shares visible.
function Performance.Height(share, scale)
  if scale <= 0 then
    return 0
  end
  return math.min(1, math.sqrt(share / scale))
end

-- The highest sample in `samples` (name -> history), at least `floor`.
function Performance.Scale(samples, floor)
  local highest = floor
  for _, history in pairs(samples) do
    for _, share in ipairs(history) do
      highest = math.max(highest, share)
    end
  end
  return highest
end

-- "0.4%", "12%" or "<0.1%".
function Performance.Format(share)
  local percent = share * 100
  if percent < 0.1 then
    return "<0.1%"
  elseif percent < 10 then
    return string.format("%.1f%%", percent)
  end
  return string.format("%d%%", percent + 0.5)
end

-- Raw profiler value for `metric` (an Enum.AddOnProfilerMetric key), or nil.
function Performance.Metric(name, metric)
  local api = profiler()
  if not api or not Enum.AddOnProfilerMetric[metric] then
    return nil
  end
  return api.GetAddOnMetric(name, Enum.AddOnProfilerMetric[metric])
end
