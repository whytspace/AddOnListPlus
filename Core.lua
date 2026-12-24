local ADDON_NAME, ns = ...

ns.name = ADDON_NAME

-- How a mismatch between the sets and the loaded add-ons is reported.
ns.SYNC_MODES = { "ask", "chat", "ignore" }

ns.DEFAULT_SET_NAME = "Default"

ns.DEFAULTS = {
  settings = {
    syncMode = "ask",
    performanceColumn = true,
    renameMenuButton = true,
    -- How the AddOn List is grouped: one of ns.Grouping.MODES.
    groupBy = "category",
    -- Which add-ons the AddOn List shows, except when grouped by set: one of ns.Grouping.SHOWN.
    show = "all",
  },
  -- Ordered; empty until the setup.
  sets = {},
  nextSetId = 1,
  -- Add-on name -> true for every add-on seen so far; anything else is new.
  known = {},
  -- "Name-Realm" -> class file of every character that logged in, for icons and colors.
  characters = {},
  -- Club id -> { name, ranks, emblem } of every guild a character logged in with, ranks highest first, as last seen.
  guilds = {},
}

-- Shared state for this session.
ns.runtime = {
  -- Installed add-ons, read once at login.
  catalog = nil,
  -- Add-ons enabled when this session started: what is running.
  running = nil,
  -- Id of the set the AddOn List's checkboxes edit.
  selectedSetId = nil,
  -- "Not until reload" on the prompt.
  silenced = false,
  -- A check was skipped during combat.
  pending = false,
  loadingScreen = false,
  lastChatSummary = nil,
}

local function fill(target, defaults)
  for key, value in pairs(defaults) do
    if type(value) == "table" then
      if type(target[key]) ~= "table" then
        target[key] = {}
      end
      fill(target[key], value)
    elseif target[key] == nil then
      target[key] = value
    end
  end
  return target
end

-- Returns the saved variables table with missing defaults filled in.
function ns.InitDB(saved)
  ns.db = fill(type(saved) == "table" and saved or {}, ns.DEFAULTS)
  -- Level conditions used to be "max"/"leveling" flags; they are a { min, max } range now.
  for _, set in ipairs(ns.db.sets) do
    local level = set.conditions and set.conditions.level
    if level and (level.leveling ~= nil or level.max == true) then
      set.conditions.level = nil
    end
  end
  return ns.db
end

function ns.Print(message)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd200" .. ns.L["AddOn List+"] .. "|r: " .. message)
  end
end

-- Sorted keys of a name -> true table.
function ns.SortedKeys(set)
  local list = {}
  for key in pairs(set) do
    list[#list + 1] = key
  end
  table.sort(list, function(a, b)
    return a:lower() < b:lower()
  end)
  return list
end
