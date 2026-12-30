local ADDON_NAME, ns = ...

-- Maintainer tool behind /alp shot tour: stages each README view with example sets, captures it, then restores
-- the player's sets and the UI. The packager strips it from releases.
local ScreenshotTour = {}
ns.ScreenshotTour = ScreenshotTour

local runtime = ns.runtime

-- Lets the list redraw before capturing.
local SETTLE = 0.8
-- Fills the performance graphs in seconds instead of a minute: real samples, taken faster.
local SAMPLE_INTERVAL = 0.05
-- Until they are full and the list, which redraws them every second, shows them.
local GRAPH_SETTLE = 5

-- Example sets, filled with matching installed add-ons (Lua patterns on folder names).
local EXAMPLES = {
  { name = "Raid", patterns = { "^BigWigs", "^DBM", "^MRT", "^WeakAuras", "^Details" }, raid = true },
  { name = "Mythic+", patterns = { "^MythicDungeonTools", "^RaiderIO", "^Details", "^WeakAuras" }, mythic = true },
  { name = "Bank alt", patterns = { "^Bag", "^Auctionator", "^TradeSkillMaster", "^Baganator" }, bank = true },
  { name = "Druid", patterns = { "^WeakAuras" }, class = "DRUID" },
  {
    name = "Questing",
    patterns = { "^Questie", "^TomTom", "^WorldQuest", "^SilverDragon", "^AllTheThings" },
    bank = true,
    except = true,
  },
  {
    name = "Raid focus",
    patterns = { "^TomTom", "^WorldQuest", "^SilverDragon", "^AllTheThings" },
    raid = true,
    subtractive = true,
  },
  { name = "Streaming", patterns = { "^ChatCopyPaste", "^Details_Streamer", "^OBS", "^Stream" }, off = true },
}
-- What the reload window shows when a character enters a raid, as far as it's installed.
local RELOAD = {
  enable = { "BigWigs", "BigWigs_Core", "BigWigs_Plugins", "DBM-Core", "Details", "MRT", "WeakAuras" },
  disable = { "AllTheThings", "SilverDragon", "SilverDragon_History", "SilverDragon_Overlay", "TomTom" },
}
local BANK_CHARACTER = "Bankalt"

local function chat(message)
  ns.Print(message)
end

local getContext = ns.Game.Context

-- Stages the player's current state, such as being in a raid, until `restore`.
local function stageContext(state)
  ns.Game.Context = function()
    local ctx = getContext()
    for key, value in pairs(state) do
      ctx[key] = value
    end
    return ctx
  end
end

local function installed(names)
  local list = {}
  for _, name in ipairs(names) do
    if runtime.catalog.byName[name] then
      list[#list + 1] = name
    end
  end
  return list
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

-- What is really running, while the tour pretends otherwise.
local real

-- Pretends the add-ons the staged sets want are running, so no row or button mentions a reload.
local function stageRunning()
  -- What the game's list compares the enabled add-ons with.
  local startStatus = AddonList.startStatus
  real = { running = runtime.running, startStatus = {} }
  runtime.running = ns.Game.Enabled(runtime.catalog)
  for index = 1, C_AddOns.GetNumAddOns() do
    real.startStatus[index] = startStatus[index]
    startStatus[index] = ns.Game.IsEnabled(index)
  end
end

local function unstageRunning()
  if real then
    runtime.running = real.running
    local startStatus = AddonList.startStatus
    for index, status in ipairs(real.startStatus) do
      startStatus[index] = status
    end
    real = nil
  end
end

-- Replaces the sets with the examples and manages this character; the Default set takes the running add-ons.
local function stageSets()
  unstageRunning()
  local db = ns.db
  local ctx = ns.Game.Context()
  db.sets, db.nextSetId, db.unmanaged = {}, 1, {}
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
      ns.Conditions.SetExcept(set, "character", example.except)
    end
    if example.class then
      ns.Conditions.Toggle(set, "class", example.class)
    end
    set.disabled = example.off
    ns.Sets.SetSubtractive(set, example.subtractive)
    byName[example.name] = set
  end
  return byName
end

-- Opens the list with `selected`, or with the character's add-ons.
local function show(groupBy, selected)
  ns.db.settings.groupBy = groupBy
  if not AddonList:IsShown() then
    ShowUIPanel(AddonList)
  end
  stageRunning()
  ns.AddonListUI.Select(selected and selected.id)
end

-- The sets view comes first: it takes the longest, which lets add-ons settle after a reload.
local VIEWS = {
  {
    name = "sets",
    run = function(capture)
      stageContext({ instance = "raid", maxLevel = true })
      stageSets()
      show("category")
      C_Timer.NewTicker(SAMPLE_INTERVAL, function()
        -- The list may close early, which ends the samples.
        if AddonList:IsShown() then
          ns.AddonListUI.Sample()
        end
      end, ns.AddonListUI.GRAPH_POINTS)
      after(GRAPH_SETTLE, function()
        capture(AddonList, function()
          ns.Game.Context = getContext
        end)
      end)
    end,
  },
  {
    name = "conditions",
    run = function(capture)
      stageContext({ instance = "raid", maxLevel = true })
      local sets = stageSets()
      show("category", sets.Raid)
      ns.AddonListUI.SetShow("on")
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
              ns.Game.Context = getContext
            end, menu and { menu } or nil)
          end)
        end)
      end)
    end,
  },
  {
    name = "reload",
    run = function(capture)
      ns.Prompt.Show({ enable = installed(RELOAD.enable), disable = installed(RELOAD.disable) }, false)
      after(SETTLE, function()
        capture(AddOnListPlusPrompt, ns.Prompt.Hide)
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
    unmanaged = copy(db.unmanaged),
    characters = copy(db.characters),
    groupBy = db.settings.groupBy,
  }
end

local function restore(saved)
  if AddonList:IsShown() then
    HideUIPanel(AddonList)
  end
  unstageRunning()
  ns.Game.Context = getContext
  local db = ns.db
  db.sets, db.nextSetId = saved.sets, saved.nextSetId
  db.unmanaged = saved.unmanaged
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
