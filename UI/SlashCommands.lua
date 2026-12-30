local ADDON_NAME, ns = ...

local L = ns.L

-- /alp opens the AddOn List, /alp sync checks the sets now, /alp why explains them, /alp all switches a set for all
-- characters, /alp char overrides it for this one. Both take one or more steps, such as "on,reset".
SLASH_ADDONLISTPLUS1 = "/alp"
SLASH_ADDONLISTPLUS2 = "/addonlistplus"

local function toggleList()
  if AddonList:IsShown() then
    HideUIPanel(AddonList)
  else
    ShowUIPanel(AddonList)
  end
end

local REASON_LABELS = {
  character = "not this character",
  class = "not this class",
  faction = "not this faction",
  guild = "not this guild or rank",
  profession = "no matching profession",
  level = "not this level",
  instance = "not this location",
  interface = "not this input device",
  off = "off for all characters",
  override = "always off for this character",
}

local function why()
  local ctx = ns.Game.Context()
  for _, set in ipairs(ns.db.sets) do
    local matched, failed = ns.Conditions.Matches(set, ctx)
    if matched then
      ns.Print(string.format(L["%s applies."], ns.Sets.Label(set)))
    else
      local reasons = {}
      for index, key in ipairs(failed) do
        reasons[index] = L[REASON_LABELS[key]]
      end
      ns.Print(string.format(L["%s doesn't apply: %s."], ns.Sets.Label(set), table.concat(reasons, ", ")))
    end
  end
  if not ns.Events.UsesSets() then
    ns.Events.Check(true)
    return
  end
  if #ns.Resolver.ActiveSets(ns.db, ctx) == 0 then
    ns.Print(string.format(L["no set applies to %s, so only AddOn List+ loads."], (UnitName("player"))))
  end
  local changes = ns.Events.PendingChanges()
  if ns.Sync.IsEmpty(changes) then
    ns.Print(L["your add-ons match your sets."])
  else
    ns.Print(ns.Prompt.Summary(changes))
  end
end

-- Splits "on, reset Streaming" into its steps, lower case, and the set's name. Nil without both.
local function parseSteps(text)
  local steps = {}
  while true do
    local step, rest = text:match("^(%a+)%s*,%s*(.*)$")
    if not step then
      local last, name = text:match("^(%S+)%s+(.+)$")
      if not last then
        return nil
      end
      steps[#steps + 1] = last:lower()
      return steps, name
    end
    steps[#steps + 1] = step:lower()
    text = rest
  end
end

-- The step after `current`, starting over at the end; the first one when `current` isn't among them.
local function nextStep(steps, current)
  for index, step in ipairs(steps) do
    if step == current then
      return steps[index + 1] or steps[1]
    end
  end
  return steps[1]
end

local ALL = { on = AddOnListPlus.EnableSet, off = AddOnListPlus.DisableSet }

-- Switches a set for all characters and says when that doesn't decide what this one loads.
local function switchAll(steps, name)
  local set = ns.Sets.FindByName(ns.db, name)
  local step = nextStep(steps, set and (set.disabled and "off" or "on"))
  local result, problem = ALL[step](name)
  if result == nil then
    ns.Print(problem)
    return
  end
  local player = UnitName("player")
  ns.Print(
    string.format(set.disabled and L["%s is off for all characters."] or L["%s is on for all characters."], set.name)
  )
  if ns.Sets.Override(set, ns.Game.CharacterName()) then
    ns.Print(string.format(L["%s has an override, so nothing changes there."], player))
  elseif not set.disabled and not ns.Conditions.Matches(set, ns.Game.Context()) then
    ns.Print(string.format(L["Its conditions don't match %s right now. /alp why shows the reason."], player))
  end
  ns.Events.Check(true)
end

local OVERRIDE_LABELS = {
  on = "%s is always on for %s.",
  off = "%s is always off for %s.",
  reset = "%s has no override for %s anymore.",
}
-- "reset" has no value: it removes the override.
local OVERRIDES = { on = true, off = false }

local function switchCharacter(steps, name)
  local set = ns.Sets.FindByName(ns.db, name)
  local step = nextStep(steps, set and (ns.Sets.Override(set, ns.Game.CharacterName()) or "reset"))
  local result, problem = AddOnListPlus.SetOverride(name, OVERRIDES[step])
  if result == nil then
    ns.Print(problem)
    return
  end
  ns.Print(string.format(L[OVERRIDE_LABELS[step]], set.name, (UnitName("player"))))
  ns.Events.Check(true)
end

-- Runs "/alp all" or "/alp char" if `text` has valid steps and a set. Returns false when it's incomplete.
local function runSteps(run, valid, choices, text)
  local steps, name = parseSteps(text)
  if not steps then
    return false
  end
  for _, step in ipairs(steps) do
    if valid[step] == nil then
      ns.Print(string.format(L["unknown step %s, use %s."], step, choices))
      return true
    end
  end
  run(steps, name)
  return true
end

-- The commands before "all" and "char" change nothing and show what to use instead, once more after a reload.
local OLD = {
  on = { all = "on", char = "on" },
  off = { all = "off", char = "off" },
  toggle = { all = "on,off", char = "on,reset" },
}

local function explainOld(verb, name)
  local hint = table.concat({
    string.format(L["/alp %s now needs to know for whom:"], verb),
    string.format(L["/alp all %s %s \226\128\147 for all characters, as before"], OLD[verb].all, name),
    string.format(L["/alp char %s %s \226\128\147 only for %s"], OLD[verb].char, name, (UnitName("player"))),
  }, "\n")
  ns.db.oldCommandHint = hint
  ns.Print(hint)
end

SlashCmdList.ADDONLISTPLUS = function(message)
  local trimmed = strtrim(message or "")
  local command = trimmed:lower()
  local verb, name = trimmed:match("^(%S+)%s+(.+)$")
  verb = verb and verb:lower()
  if verb == "all" and runSteps(switchAll, ALL, "on, off", name) then
    return
  elseif verb == "char" and runSteps(switchCharacter, OVERRIDE_LABELS, "on, off, reset", name) then
    return
  elseif verb and OLD[verb] then
    explainOld(verb, name)
  elseif command == "sync" then
    ns.Events.Check(true)
  elseif command == "why" then
    why()
    --@do-not-package@
    -- Maintainer tools; the packager strips them from releases.
  elseif command == "test" then
    ns.SelfTest:Run()
  elseif command == "shot" then
    ns.Screenshot:Capture()
  elseif command:match("^shot tour") then
    ns.ScreenshotTour:Run(command:match("^shot tour%s+(%S+)"))
    --@end-do-not-package@
  elseif command == "" then
    toggleList()
  else
    ns.Print(
      L["/alp opens the AddOn List, /alp sync checks your sets now, /alp why shows which sets apply, /alp all on,off <set> switches a set for all characters, /alp char on,off,reset <set> only for this one. With several steps, each use takes the next."]
    )
  end
end
