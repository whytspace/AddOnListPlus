local ADDON_NAME, ns = ...

local L = ns.L

-- Renames the game menu's AddOns button; it still opens the AddOn List.
local GameMenu = {}
ns.GameMenu = GameMenu

local function rename(menu)
  if not ns.db.settings.renameMenuButton or not menu.buttonPool then
    return
  end
  for button in menu.buttonPool:EnumerateActive() do
    if button:GetText() == ADDONS then
      button:SetText(L["AddOn List+"])
    end
  end
end

function GameMenu.Setup()
  if GameMenuFrame and GameMenuFrame.InitButtons then
    hooksecurefunc(GameMenuFrame, "InitButtons", rename)
  end
end
