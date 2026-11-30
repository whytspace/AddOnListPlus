local ADDON_NAME, ns = ...

local L = ns.L

-- The add-on's page in the game's settings; the local name avoids shadowing Blizzard's `Settings`.
local SettingsPage = {}
ns.SettingsPage = SettingsPage

local MODE_LABELS = {
  ask = "Ask to reload",
  chat = "Chat message only",
  ignore = "Ignore",
}

local function modeOptions()
  local container = Settings.CreateControlTextContainer()
  for _, mode in ipairs(ns.SYNC_MODES) do
    container:Add(mode, L[MODE_LABELS[mode]])
  end
  return container:GetData()
end

function SettingsPage.Setup()
  if not (Settings and Settings.RegisterVerticalLayoutCategory) then
    return
  end
  local category, layout = Settings.RegisterVerticalLayoutCategory(L["AddOn List+"])
  local settings = ns.db.settings
  local function section(title)
    if layout and CreateSettingsListSectionHeaderInitializer then
      layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(title))
    end
  end

  section(L["Sets"])
  local mode = Settings.RegisterAddOnSetting(
    category,
    "ADDONLISTPLUS_SYNC_MODE",
    "syncMode",
    settings,
    Settings.VarType.String,
    L["When add-ons differ"],
    ns.DEFAULTS.settings.syncMode
  )
  Settings.CreateDropdown(
    category,
    mode,
    modeOptions,
    L["What happens when the loaded add-ons differ from your sets. Checked at login, after zoning and on level-up, never during combat."]
  )

  section(L["AddOn List"])
  local column = Settings.RegisterAddOnSetting(
    category,
    "ADDONLISTPLUS_PERFORMANCE_COLUMN",
    "performanceColumn",
    settings,
    Settings.VarType.Boolean,
    L["Show performance impact"],
    ns.DEFAULTS.settings.performanceColumn
  )
  Settings.CreateCheckbox(
    category,
    column,
    L["A graph and the current share of frame time on each loaded add-on's row, once a second for the last minute."]
  )

  local rename = Settings.RegisterAddOnSetting(
    category,
    "ADDONLISTPLUS_RENAME_MENU_BUTTON",
    "renameMenuButton",
    settings,
    Settings.VarType.Boolean,
    L["Rename the game menu button"],
    ns.DEFAULTS.settings.renameMenuButton
  )
  Settings.CreateCheckbox(category, rename, L["Shows this add-on's name on the AddOns button of the game menu."])

  Settings.RegisterCanvasLayoutSubcategory(category, ns.About.CreatePanel(), L["About"])
  Settings.RegisterAddOnCategory(category)
  SettingsPage.category = category
end

function SettingsPage.Open()
  if SettingsPage.category then
    Settings.OpenToCategory(SettingsPage.category:GetID())
  end
end

-- A small gear button on `parent` that opens the settings page.
function SettingsPage.CreateButton(parent)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(15, 16)
  -- Classic Era (interface 1.15) lacks the atlas's texture file.
  if select(4, GetBuildInfo()) < 11600 then
    button:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    button:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton", "ADD")
  else
    button:SetNormalAtlas("questlog-icon-setting")
    button:SetHighlightAtlas("questlog-icon-setting", "ADD")
  end
  button:GetHighlightTexture():SetAlpha(0.4)
  button:SetScript("OnClick", SettingsPage.Open)
  button:SetScript("OnEnter", function(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Settings"])
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return button
end
