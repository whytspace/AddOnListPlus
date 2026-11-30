local ADDON_NAME, ns = ...

local L = ns.L

-- /alp opens the AddOn List, /alp sync checks the sets now, /alp why explains them.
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
  level = "not this level",
  instance = "not this location",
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

SlashCmdList.ADDONLISTPLUS = function(message)
  local command = strtrim(message or ""):lower()
  if command == "sync" then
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
    ns.Print(L["/alp opens the AddOn List, /alp sync checks your sets now, /alp why shows which sets apply."])
  end
end
