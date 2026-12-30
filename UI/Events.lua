local ADDON_NAME, ns = ...

local L = ns.L

-- Wires the game's events to the set checks and sets up the UI once the player is in the world.
local Events = {}
ns.Events = Events

local runtime = ns.runtime

-- Whether the sets decide this character's add-ons: there are sets, and this character is managed.
function Events.UsesSets()
  return ns.Sets.IsSetUp(ns.db) and ns.Sets.IsManaged(ns.db, ns.Game.CharacterName())
end

-- What the sets want right now (name -> true); nil when they don't decide this character's add-ons.
function Events.Target()
  if not Events.UsesSets() then
    return nil
  end
  return ns.Resolver.Target(ns.db, ns.Game.Context(), runtime.catalog, ADDON_NAME)
end

-- Changes needed to make the running add-ons match the sets.
function Events.PendingChanges()
  local target = Events.Target()
  if not target then
    return { enable = {}, disable = {} }
  end
  return ns.Sync.Diff(runtime.catalog, target, runtime.running)
end

-- Applies the sets to this character's enabled add-ons, if they decide them.
function Events.Apply()
  local target = Events.Target()
  if target then
    ns.Game.Apply(runtime.catalog, target)
  end
end

-- Hands this character's add-ons to the sets, or leaves them as they are from now on.
function Events.SetManaged(managed)
  ns.Sets.SetManaged(ns.db, ns.Game.CharacterName(), managed)
  ns.AddonListUI.ApplyEdits()
end

-- "Don't manage" on the prompt: the add-ons that are running stay, whatever was already applied for the next reload.
function Events.StopManaging()
  ns.Game.Apply(runtime.catalog, runtime.running)
  C_AddOns.SaveAddOns()
  -- Closing the AddOn List without Okay drops the switch there, but never this choice.
  if runtime.snapshot then
    ns.Sets.SetManaged(runtime.snapshot, ns.Game.CharacterName(), false)
  end
  Events.SetManaged(false)
  ns.Prompt.Hide()
  ns.Print(string.format(L["%s is no longer managed. Turn it back on in the AddOn List (/alp)."], (UnitName("player"))))
end

function Events.ApplyAndReload()
  Events.Apply()
  C_AddOns.SaveAddOns()
  ReloadUI()
end

-- First setup: the first set takes `chosen` (name -> true) and is applied to this character.
function Events.Setup(chosen)
  ns.Sets.Seed(ns.db, runtime.catalog.names, chosen)
  ns.Sets.SetManaged(ns.db, ns.Game.CharacterName(), true)
  -- Closing the AddOn List without Okay drops set edits, but never the setup.
  if runtime.snapshot then
    runtime.snapshot = ns.Sets.Snapshot(ns.db)
  end
  ns.AddonListUI.ApplyEdits()
end

-- Remembers the player's guild and its ranks for the conditions menu.
local function rememberGuild()
  local id, name = ns.Game.Guild()
  if id then
    ns.db.guilds[id] = { name = name, ranks = ns.Game.GuildRanks(), emblem = ns.Game.GuildEmblem() }
  end
end

-- Shows the reload window if the running add-ons don't match the sets.
function Events.PromptChanges()
  local changes = Events.PendingChanges()
  if not ns.Sync.IsEmpty(changes) then
    ns.Prompt.Show(changes, #ns.Resolver.ActiveSets(ns.db, ns.Game.Context()) == 0)
  end
end

-- Compares sets and running add-ons and reports a mismatch. `explicit` (from /alp sync) always shows the result.
function Events.Check(explicit)
  -- A guild that hasn't loaded yet checks again on PLAYER_GUILD_UPDATE or INITIAL_CLUBS_LOADED.
  if not runtime.catalog or ns.Game.GuildPending() then
    return
  end
  if not ns.Sets.IsSetUp(ns.db) then
    if explicit then
      ns.Print(L["open the AddOn List (/alp) to set up your sets."])
    end
    return
  end
  if not Events.UsesSets() then
    ns.Prompt.Hide()
    if explicit then
      ns.Print(string.format(L["%s isn't managed. Turn it on in the AddOn List (/alp)."], (UnitName("player"))))
    end
    return
  end
  local changes = Events.PendingChanges()
  if ns.Sync.IsEmpty(changes) then
    ns.Prompt.Hide()
    if explicit then
      ns.Print(L["your add-ons match your sets."])
    end
    return
  end
  if EventRegistry then
    EventRegistry:TriggerEvent("AddOnListPlus.Mismatch", changes)
  end
  local state = {
    mode = explicit and "ask" or ns.db.settings.syncMode,
    declined = runtime.declined[ns.Sync.Key(changes)] and not explicit,
    inCombat = InCombatLockdown(),
    listShown = AddonList and AddonList:IsShown(),
  }
  if not ns.Sync.ShouldReport(state) then
    runtime.pending = state.inCombat
    return
  end
  runtime.pending = false
  if state.mode == "chat" then
    local summary = ns.Prompt.Summary(changes)
    if summary ~= runtime.lastChatSummary then
      runtime.lastChatSummary = summary
      ns.Print(L["your add-ons don't match your sets. /alp sync to reload."] .. "\n" .. summary)
    end
  else
    Events.PromptChanges()
  end
end

-- Zoning and level-ups fire in bursts; check once things have settled.
local CHECK_DELAY = 2
local checkGeneration = 0

function Events.ScheduleCheck()
  checkGeneration = checkGeneration + 1
  local generation = checkGeneration
  C_Timer.After(CHECK_DELAY, function()
    if generation == checkGeneration and not runtime.loadingScreen then
      Events.Check(false)
    end
  end)
end

local function onLogin()
  local catalog = ns.Game.Catalog()
  runtime.catalog = catalog
  runtime.running = ns.Game.Enabled(catalog)
  local ctx = ns.Game.Context()
  local legacy = ns.Game.LegacyCharacterName()
  if legacy then
    ns.Sets.RenameCharacter(ns.db, legacy, ctx.character)
  end
  ns.db.characters[ctx.character] = ctx.class
  rememberGuild()
  if ns.Sets.IsSetUp(ns.db) then
    local added = ns.Sets.AddNew(ns.db, catalog.names)
    if #added > 0 then
      ns.Print(string.format(L["new add-ons added to your sets: %s"], table.concat(added, ", ")))
    end
  else
    ns.Print(L["open the AddOn List (/alp) to set up your sets."])
  end

  ns.AddonListUI.Setup()
  ns.SetsPanel.Setup()
  ns.Tooltip.Setup()
  ns.GameMenu.Setup()
  ns.SettingsPage.Setup()
end

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name == ADDON_NAME then
    AddOnListPlusDB = ns.InitDB(AddOnListPlusDB)
  end
end

function handlers.PLAYER_LOGIN()
  onLogin()
end

-- A macro that switched a set the old way may have reloaded right after; say again how it works now.
function handlers.PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
  if isReloadingUi and ns.db.oldCommandHint then
    ns.Print(ns.db.oldCommandHint)
  end
  if isInitialLogin or isReloadingUi then
    ns.db.oldCommandHint = nil
  end
  Events.ScheduleCheck()
end
handlers.ZONE_CHANGED_NEW_AREA = Events.ScheduleCheck
handlers.PLAYER_LEVEL_UP = Events.ScheduleCheck

-- Joining, leaving, a promotion, and renamed or reordered ranks.
function handlers.PLAYER_GUILD_UPDATE()
  rememberGuild()
  Events.ScheduleCheck()
end
handlers.GUILD_RANKS_UPDATE = handlers.PLAYER_GUILD_UPDATE
handlers.INITIAL_CLUBS_LOADED = handlers.PLAYER_GUILD_UPDATE
handlers.GUILDTABARD_UPDATE = handlers.PLAYER_GUILD_UPDATE
-- Professions load after login, and can be learned or dropped.
handlers.SKILL_LINES_CHANGED = Events.ScheduleCheck

-- Blizzard's Enable Gamepad UI setting can be switched at any time.
function handlers.CVAR_UPDATE(name)
  if name == "InputDeviceInterfaceStyle" then
    Events.ScheduleCheck()
  end
end

function handlers.PLAYER_REGEN_ENABLED()
  if runtime.pending then
    Events.ScheduleCheck()
  end
end

function handlers.LOADING_SCREEN_ENABLED()
  runtime.loadingScreen = true
end

function handlers.LOADING_SCREEN_DISABLED()
  runtime.loadingScreen = false
  Events.ScheduleCheck()
end

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
  -- Not every client knows every event; skip the ones it doesn't.
  pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, ...)
  handlers[event](...)
end)
