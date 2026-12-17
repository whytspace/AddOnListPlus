local ADDON_NAME, ns = ...

local L = ns.L

-- /alp opens the AddOn List, /alp sync checks the sets now, /alp why explains them, /alp on|off|toggle switches a set.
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
  off = "switched off",
}

local function why()
  local ctx = ns.Game.Context()
  for _, set in ipairs(ns.Sets.Sorted(ns.db)) do
    local matched, failed = ns.Conditions.Matches(set, ctx)
    if matched then
      ns.Print(string.format(L["%s applies."], set.name))
    else
      local reasons = {}
      for index, key in ipairs(failed) do
        reasons[index] = L[REASON_LABELS[key]]
      end
      ns.Print(string.format(L["%s doesn't apply: %s."], set.name, table.concat(reasons, ", ")))
    end
  end
  if not ns.Events.Target() then
    ns.Print(L["no set applies to this character, so its add-ons stay as they are."])
    return
  end
  local changes = ns.Events.PendingChanges()
  if ns.Sync.IsEmpty(changes) then
    ns.Print(L["your add-ons match your sets."])
  else
    ns.Print(ns.Prompt.Summary(changes))
  end
end

local SWITCHES = {
  on = AddOnListPlus.EnableSet,
  off = AddOnListPlus.DisableSet,
  toggle = AddOnListPlus.ToggleSet,
}

-- Switches the set named `name`, then checks the sets so a needed reload is offered right away.
local function switch(verb, name)
  local result, problem = SWITCHES[verb](name)
  if result == nil then
    ns.Print(problem)
    return
  end
  local set = ns.Sets.FindByName(ns.db, name)
  ns.Print(string.format(set.disabled and L["%s is off."] or L["%s is on."], set.name))
  ns.Events.Check(true)
end

SlashCmdList.ADDONLISTPLUS = function(message)
  local trimmed = strtrim(message or "")
  local command = trimmed:lower()
  local verb, name = trimmed:match("^(%S+)%s+(.+)$")
  verb = verb and verb:lower()
  if verb and SWITCHES[verb] then
    switch(verb, name)
  elseif command == "sync" then
    ns.Events.Check(true)
  elseif command == "why" then
    why()
    --@do-not-package@
    -- Maintainer tools for README screenshots; the packager strips them from releases.
  elseif command == "shot" then
    ns.Screenshot:Capture()
  elseif command:match("^shot tour") then
    ns.ScreenshotTour:Run(command:match("^shot tour%s+(%S+)"))
    --@end-do-not-package@
  elseif command == "" then
    toggleList()
  else
    ns.Print(
      L["/alp opens the AddOn List, /alp sync checks your sets now, /alp why shows which sets apply, /alp on|off|toggle <set> switches a set."]
    )
  end
end
