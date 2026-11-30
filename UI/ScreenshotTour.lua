local ADDON_NAME, ns = ...

-- Maintainer tool behind /alp shot tour: stages each README view with example sets, captures it, then restores
-- the player's sets and the UI. The packager strips it from releases.
local ScreenshotTour = {}
ns.ScreenshotTour = ScreenshotTour

local runtime = ns.runtime

-- Lets the list redraw before capturing; the performance graphs need a few seconds of samples.
local SETTLE = 0.8
local GRAPH_SETTLE = 6

-- Example sets, filled with matching installed add-ons (Lua patterns on folder names).
local EXAMPLES = {
  { name = "Raid", patterns = { "^BigWigs", "^DBM", "^MRT", "^WeakAuras", "^Details" }, raid = true },
  { name = "Mythic+", patterns = { "^MythicDungeonTools", "^RaiderIO", "^Details", "^WeakAuras" }, mythic = true },
  { name = "Bank alt", patterns = { "^Bag", "^Auctionator", "^TradeSkillMaster", "^Baganator" }, bank = true },
  { name = "Druid", patterns = { "^WeakAuras" }, class = "DRUID" },
}
local BANK_CHARACTER = "Bankalt"

local function chat(message)
  ns.Print(message)
end

-- Set by Run: aborts the tour and restores the UI when a step errors.
local fail

local function after(delay, fn)
  C_Timer.After(delay, function()
    xpcall(fn, fail)
  end)
end

local function matching(patterns)
  local addons = {}
  for _, name in ipairs(runtime.catalog.names) do
    for _, pattern in ipairs(patterns) do
      if name:match(pattern) then
        addons[name] = true
      end
    end
  end
  return addons
end

-- Replaces the sets with the examples; the Default set takes the running add-ons.
local function stageSets()
  local db = ns.db
  local ctx = ns.Game.Context()
  db.sets, db.nextSetId = {}, 1
  local default = ns.Sets.CreateDefault(db)
  for name in pairs(runtime.running) do
    default.addons[name] = true
  end
  local byName = { Default = default }
  for _, example in ipairs(EXAMPLES) do
    local set = ns.Sets.Create(db, example.name)
    set.addons = matching(example.patterns)
    if example.raid then
      ns.Conditions.Toggle(set, "instance", "raid")
      ns.Conditions.SetLevelBound(set, "min", "max")
    end
    if example.mythic then
      ns.Conditions.Toggle(set, "instance", "mythic")
    end
    if example.bank then
      local character = BANK_CHARACTER .. "-" .. ctx.character:match("%-(.+)$")
      db.characters[character] = "PALADIN"
      ns.Conditions.Toggle(set, "character", character)
    end
    if example.class then
      ns.Conditions.Toggle(set, "class", example.class)
    end
    byName[example.name] = set
  end
  return byName
end

local function show(groupBy, selected)
  ns.db.settings.groupBy = groupBy
  if not AddonList:IsShown() then
    ShowUIPanel(AddonList)
  end
  ns.AddonListUI.Select(selected and selected.id)
end

local VIEWS = {
  {
    name = "conditions",
    run = function(capture)
      local sets = stageSets()
      show("category", sets.Raid)
      after(SETTLE, function()
        local menu = ns.SetsPanel.OpenMenu(sets.Raid)
        after(SETTLE, function()
          -- The Location submenu, with Raids ticked.
          local location = ns.SetsPanel.conditionMenus and ns.SetsPanel.conditionMenus.instance
          if location then
            location:ForceOpenSubmenu()
          end
          after(SETTLE, function()
            capture(AddonList, function()
              Menu.GetManager():CloseMenus()
            end, menu and { menu } or nil)
          end)
        end)
      end)
    end,
  },
  {
    name = "by-set",
    run = function(capture)
      local sets = stageSets()
      show("set", sets["Mythic+"])
      after(GRAPH_SETTLE, function()
        capture(AddonList)
      end)
    end,
  },
}

ScreenshotTour.VIEWS = VIEWS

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

local function snapshot()
  local db = ns.db
  return {
    sets = copy(db.sets),
    nextSetId = db.nextSetId,
    characters = copy(db.characters),
    groupBy = db.settings.groupBy,
  }
end

local function restore(saved)
  if AddonList:IsShown() then
    HideUIPanel(AddonList)
  end
  local db = ns.db
  db.sets, db.nextSetId = saved.sets, saved.nextSetId
  db.characters = saved.characters
  db.settings.groupBy = saved.groupBy
end

-- Runs the views in order; `only` limits it to one view by name. The AddOn List closes first, dropping unsaved
-- edits, and the player's sets come back at the end.
function ScreenshotTour:Run(only)
  if self.running then
    chat("the screenshot tour is already running.")
    return
  end
  if not AddonList or not runtime.catalog then
    return
  end
  self.running = true
  if AddonList:IsShown() then
    HideUIPanel(AddonList)
  end
  local saved = snapshot()
  local cleanup
  local function finish()
    if cleanup then
      pcall(cleanup)
      cleanup = nil
    end
    restore(saved)
    self.running = false
  end
  fail = function(err)
    chat("screenshot tour stopped: " .. tostring(err))
    finish()
  end

  local queue = {}
  for _, view in ipairs(VIEWS) do
    if not only or view.name == only then
      queue[#queue + 1] = view
    end
  end

  local index = 0
  local function nextView()
    index = index + 1
    local view = queue[index]
    if not view then
      finish()
      chat(("captured %d views."):format(#queue))
      return
    end
    view.run(function(target, viewCleanup, extra)
      cleanup = viewCleanup
      if not target then
        chat("skipped " .. view.name .. ".")
        return nextView()
      end
      ns.Screenshot:Capture(target, function(err)
        if err then
          return fail(err)
        end
        if cleanup then
          cleanup()
          cleanup = nil
        end
        -- Each view opens the list fresh.
        HideUIPanel(AddonList)
        after(SETTLE, nextView)
      end, extra)
    end)
  end
  after(0, nextView)
end
