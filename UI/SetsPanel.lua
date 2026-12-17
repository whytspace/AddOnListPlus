local ADDON_NAME, ns = ...

local L = ns.L

-- The list of sets on the left of the AddOn List. The selected set is the one the checkboxes edit.
local SetsPanel = {}
ns.SetsPanel = SetsPanel

local ROW_HEIGHT = 34
-- The same alert icon the AddOn List shows next to add-ons with performance warnings.
local ALERT_ICON = "Interface\\DialogFrame\\DialogIcon-AlertNew-16"
-- Icons in the condition line under a set's name.
local SUMMARY_ICON = 14
local NEW_DIALOG = "ADDONLISTPLUS_NEW_SET"
local RENAME_DIALOG = "ADDONLISTPLUS_RENAME_SET"
local DELETE_DIALOG = "ADDONLISTPLUS_DELETE_SET"

local INSTANCE_LABELS = {
  none = "Open world",
  party = "Dungeons",
  mythic = "Mythic dungeons",
  delve = "Delves",
  raid = "Raids",
  pvp = "Battlegrounds",
  arena = "Arenas",
}
local INTERFACE_LABELS = { keyboard = "Keyboard & mouse", controller = "Controller" }
local SLIDER_WIDTH = 190
local SLIDER_HEIGHT = 50
-- Space above the bar for its label, and from the menu's sides to the bar (the arrows sit in it).
local SLIDER_LABEL_SPACE = 22
local SLIDER_INSET = 26

local panel

local MENU_ICON = 16

-- Icons are optional: a texture a client doesn't have leaves the label without it.
local function atlasIcon(atlas, size)
  size = size or MENU_ICON
  if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
    return CreateAtlasMarkup(atlas, size, size) .. " "
  end
  return ""
end

-- `crop` is the icon's square in pixels, starting at the top-left of a 64x64 file.
local function fileIcon(path, crop, size)
  size = size or MENU_ICON
  if GetFileIDFromPath and GetFileIDFromPath(path) then
    return ("|T%s:%d:%d:0:0:64:64:0:%d:0:%d|t "):format(path, size, size, crop, crop)
  end
  return ""
end

-- Class icon and class-colored text, like Iconic's filter menu.
local function classLabel(classFile, text)
  if not classFile then
    return text
  end
  local color = (C_ClassColor and C_ClassColor.GetClassColor(classFile))
    or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile])
  text = color and color:WrapTextInColorCode(text) or text
  return atlasIcon(GetClassAtlas and GetClassAtlas(classFile)) .. text
end

-- The guild's tabard emblem in its color, as last seen; empty without a tabard design. Emblems are 64x64 cells,
-- 16 to a row, of the sheet Blizzard's guild frames use; the empty margin around each emblem is cut off.
local EMBLEM_SHEET = "Interface\\GuildFrame\\GuildEmblemsLG_01"
local EMBLEM_MARGIN = 10
local function guildIcon(id, size)
  local emblem = id ~= ns.Conditions.NO_GUILD and ns.db.guilds[id].emblem
  if not emblem then
    return ""
  end
  size = size or MENU_ICON
  local left, top = emblem.style % 16 * 64, math.floor(emblem.style / 16) * 64
  local function byte(value)
    return math.floor(value * 255 + 0.5)
  end
  return ("|T%s:%d:%d:0:0:1024:1024:%d:%d:%d:%d:%d:%d:%d|t "):format(
    EMBLEM_SHEET,
    size,
    size,
    left + EMBLEM_MARGIN,
    left + 64 - EMBLEM_MARGIN,
    top + EMBLEM_MARGIN,
    top + 64 - EMBLEM_MARGIN,
    byte(emblem.r),
    byte(emblem.g),
    byte(emblem.b)
  )
end

local function guildName(id)
  return id == ns.Conditions.NO_GUILD and L["No guild"] or ns.db.guilds[id].name
end

local function guildLabel(id)
  return guildIcon(id) .. guildName(id)
end

-- Classic Era answers most professions with the placeholder icon; these files stand in for it there.
-- File id of Interface\\Icons\\Temp.
local PLACEHOLDER_ICON = 136235
local PROFESSION_ICONS = {
  [171] = "Trade_Alchemy",
  [164] = "Trade_BlackSmithing",
  [333] = "Trade_Engraving",
  [202] = "Trade_Engineering",
  [182] = "Trade_Herbalism",
  [165] = "Trade_LeatherWorking",
  [186] = "Trade_Mining",
  [393] = "INV_Misc_Pelt_Wolf_01",
  [197] = "Trade_Tailoring",
  [185] = "INV_Misc_Food_15",
  [356] = "Trade_Fishing",
  [129] = "Spell_Holy_SealOfSacrifice",
}

local function professionIcon(id, size)
  size = size or MENU_ICON
  local texture = C_TradeSkillUI.GetTradeSkillTexture(id)
  if texture == PLACEHOLDER_ICON and PROFESSION_ICONS[id] then
    texture = "Interface\\Icons\\" .. PROFESSION_ICONS[id]
  end
  return ("|T%s:%d:%d|t "):format(texture, size, size)
end

local function professionLabel(id)
  return professionIcon(id) .. C_TradeSkillUI.GetTradeSkillDisplayName(id)
end

-- The professions of retail and WoW Forever (project 18), which still know the others. Classic has no icon for
-- the professions it lacks, such as Jewelcrafting on Classic Era.
local CLIENT_PROFESSIONS = {
  [WOW_PROJECT_MAINLINE] = { 171, 164, 333, 202, 182, 773, 755, 165, 186, 393, 197, 185, 356, 794 },
  [18] = { 171, 164, 333, 202, 182, 165, 186, 393, 197, 129, 185, 356 },
}

-- Professions this client has, sorted by name in the client's language.
local function professions()
  local list = {}
  for _, id in ipairs(CLIENT_PROFESSIONS[WOW_PROJECT_ID] or ns.Conditions.PROFESSIONS) do
    if C_TradeSkillUI.GetTradeSkillTexture(id) then
      list[#list + 1] = id
    end
  end
  table.sort(list, function(a, b)
    return C_TradeSkillUI.GetTradeSkillDisplayName(a):lower() < C_TradeSkillUI.GetTradeSkillDisplayName(b):lower()
  end)
  return list
end

local function crest(faction, size)
  return fileIcon("Interface\\TargetingFrame\\UI-PVP-" .. faction, 40, size)
end

-- Faction name with its PvP crest.
local function factionLabel(faction)
  local name = faction == "Alliance" and FACTION_ALLIANCE or FACTION_HORDE
  return crest(faction) .. name
end

-- Map icons for the locations that have one.
local INSTANCE_ATLASES = { party = "Dungeon", mythic = "Dungeon", raid = "Raid", delve = "delves-regular" }

-- Locations this client has: Mythic dungeons need Mythic+ (C_ChallengeMode), Delves need C_PartyInfo's delve API.
local function locations()
  local list = {}
  for _, value in ipairs(ns.Conditions.INSTANCES) do
    if
      (value ~= "mythic" or C_ChallengeMode ~= nil)
      and (value ~= "delve" or (C_PartyInfo and C_PartyInfo.IsDelveInProgress) ~= nil)
    then
      list[#list + 1] = value
    end
  end
  return list
end

local function instanceLabel(instance)
  return atlasIcon(INSTANCE_ATLASES[instance]) .. L[INSTANCE_LABELS[instance]]
end

local function interfaceLabel(interface)
  return L[INTERFACE_LABELS[interface]]
end

-- A character in its class color with the class icon, once it has logged in with the add-on.
local function characterLabel(character)
  return classLabel(ns.db.characters[character], character)
end

local function className(classFile)
  return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile] or classFile
end

-- Playable classes as { classFile, name }, sorted by name in the client's language. CLASS_SORT_ORDER leaves out
-- classes that only exist in special game modes.
local function classes()
  local list = {}
  if CLASS_SORT_ORDER then
    for _, classFile in ipairs(CLASS_SORT_ORDER) do
      local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile] or classFile
      list[#list + 1] = { classFile, name }
    end
  else
    for classId = 1, 30 do
      local info = C_CreatureInfo.GetClassInfo(classId)
      if info then
        list[#list + 1] = { info.classFile, info.className }
      end
    end
  end
  table.sort(list, function(a, b)
    return a[2]:lower() < b[2]:lower()
  end)
  return list
end

-- "10 to 60", "max level", "from 10", "up to 30".
local function describeLevel(range)
  local low = range.min == "max" and L["max level"] or range.min
  if low and range.max then
    return string.format(L["%s to %s"], low, range.max)
  elseif range.min == "max" then
    return low
  elseif low then
    return string.format(L["from %s"], low)
  end
  return string.format(L["up to %s"], range.max)
end

-- Short text of a set's conditions for its tooltip.
-- Condition types by the name the player sees, sorted alphabetically in the client's language. The menu, the
-- tooltip and the condition line under each set all use this order.
local function conditionTitles()
  local titles = {
    character = L["Characters"],
    class = L["Classes"],
    faction = L["Faction"],
    guild = L["Guilds"],
    profession = L["Professions"],
    level = L["Level"],
    instance = L["Location"],
  }
  -- Only where the client has Blizzard's Enable Gamepad UI setting.
  if ns.Game.Interface() then
    titles.interface = L["Input device"]
  end
  return titles
end

local function sortedConditionKeys()
  local titles = conditionTitles()
  local keys = {}
  for key in pairs(titles) do
    keys[#keys + 1] = key
  end
  table.sort(keys, function(a, b)
    return titles[a]:lower() < titles[b]:lower()
  end)
  return keys, titles
end

-- Club ids of `guilds` (id -> anything) by guild name, "No guild" first.
local function sortedGuilds(guilds)
  local ids = {}
  for id in pairs(guilds) do
    ids[#ids + 1] = id
  end
  local none = ns.Conditions.NO_GUILD
  table.sort(ids, function(a, b)
    if a == none or b == none then
      return a == none
    end
    return guildName(a):lower() < guildName(b):lower()
  end)
  return ids
end

local function describeConditions(set)
  if ns.Conditions.IsEmpty(set) then
    return L["Applies to every character, everywhere."]
  end
  local lines = {}
  local labels = {
    character = characterLabel,
    class = function(value)
      return classLabel(value, className(value))
    end,
    faction = factionLabel,
    instance = instanceLabel,
    interface = interfaceLabel,
  }
  local keys, titles = sortedConditionKeys()
  for _, key in ipairs(keys) do
    local values = set.conditions[key]
    if values and key == "level" then
      lines[#lines + 1] = titles.level .. ": " .. describeLevel(values)
    elseif values and key == "guild" then
      local names = {}
      for _, guild in ipairs(sortedGuilds(values)) do
        local ranks = values[guild] == true and "" or " (" .. table.concat(ns.SortedKeys(values[guild]), ", ") .. ")"
        names[#names + 1] = guildLabel(guild) .. ranks
      end
      lines[#lines + 1] = titles.guild .. ": " .. table.concat(names, ", ")
    elseif values and key == "profession" then
      local names = {}
      for _, id in ipairs(professions()) do
        if values[id] then
          names[#names + 1] = professionLabel(id)
        end
      end
      lines[#lines + 1] = titles.profession .. ": " .. table.concat(names, ", ")
    elseif values then
      local names = {}
      for _, value in ipairs(ns.SortedKeys(values)) do
        names[#names + 1] = labels[key](value)
      end
      lines[#lines + 1] = titles[key] .. ": " .. table.concat(names, ", ")
    end
  end
  return table.concat(lines, "\n")
end

-- The open menu's condition buttons by type, to update their hints after a change in a submenu.
local conditionButtons = {}
local function refreshConditionButtons()
  for _, entry in pairs(conditionButtons) do
    entry.button.fontString:SetTextToFit(entry.label())
  end
end

local function changed()
  ns.AddonListUI.ApplyEdits()
  refreshConditionButtons()
end

local function toggleCondition(set, key, value)
  ns.Conditions.Toggle(set, key, value)
  changed()
end

local function conditionCheckbox(parent, set, key, value, label)
  parent:CreateCheckbox(label, function()
    return ns.Conditions.Has(set, key, value)
  end, function()
    toggleCondition(set, key, value)
  end)
end

-- A guild's checkbox, ticked for the whole guild and dimmed when only some ranks are, with its ranks as a submenu.
-- Ranks that were chosen but are no longer in the guild are listed after the current ones.
local function guildCheckbox(parent, set, guild)
  local element = parent:CreateCheckbox(guildLabel(guild), function()
    return ns.Conditions.GuildState(set, guild) ~= nil
  end, function()
    ns.Conditions.ToggleGuild(set, guild)
    changed()
  end)
  -- The menu resets desaturation on every texture it doesn't tell to skip; the flag is cleared again on release.
  element:AddInitializer(function(button)
    if button.leftTexture2 and ns.Conditions.GuildState(set, guild) == "some" then
      button.leftTexture2.noRecurseHierarchy = true
      button.leftTexture2:SetDesaturated(true)
    end
  end)
  element:AddResetter(function(button)
    if button.leftTexture2 then
      button.leftTexture2.noRecurseHierarchy = nil
    end
  end)
  local ranks = ns.db.guilds[guild].ranks
  local current = {}
  for _, rank in ipairs(ranks) do
    current[rank] = true
  end
  local function rankCheckbox(rank, label)
    element:CreateCheckbox(label, function()
      return ns.Conditions.HasRank(set, guild, rank)
    end, function()
      ns.Conditions.ToggleRank(set, guild, rank, ranks)
      changed()
    end)
  end
  for _, rank in ipairs(ranks) do
    rankCheckbox(rank, rank)
  end
  local entry = (set.conditions.guild or {})[guild]
  for _, rank in ipairs(type(entry) == "table" and ns.SortedKeys(entry) or {}) do
    if not current[rank] then
      rankCheckbox(rank, GRAY_FONT_COLOR:WrapTextInColorCode(string.format(L["%s (no longer in the guild)"], rank)))
    end
  end
end

-- Level bounds change by dragging, so apply the sets once the slider rests.
local applyGeneration = 0
local function changedSoon()
  applyGeneration = applyGeneration + 1
  local generation = applyGeneration
  C_Timer.After(0.3, function()
    if generation == applyGeneration then
      changed()
    end
  end)
end

-- The open menu's two level sliders, by bound.
local levelSliders = {}

-- A slider for one bound of the level range. Its lowest (min) or highest (max) value means no limit; the highest
-- value of the min slider means max level, whatever the level cap becomes.
local function levelSlider(parent, set, bound)
  local cap = ns.Game.MaxLevel() or 80
  local title = bound == "min" and L["Minimum level"] or L["Maximum level"]
  local function label(value)
    local text = value >= cap and L["Max level"] or value <= 1 and bound == "min" and L["Any"] or tostring(value)
    return title .. ": " .. text
  end
  local element = parent:CreateTemplate("MinimalSliderWithSteppersTemplate")
  element:AddInitializer(function(slider)
    -- Room for the label above the bar, which Blizzard's template draws outside its own frame.
    -- Menu frames are reused: drop the last menu's handlers before setting the value.
    slider:UnregisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, SetsPanel)
    slider.Slider:SetScript("OnValueChanged", nil)
    slider:SetSize(SLIDER_WIDTH, SLIDER_HEIGHT)
    slider.Slider:ClearAllPoints()
    slider.Slider:SetPoint("TOPLEFT", slider, "TOPLEFT", SLIDER_INSET, -SLIDER_LABEL_SPACE)
    slider.Slider:SetPoint("BOTTOMRIGHT", slider, "BOTTOMRIGHT", -SLIDER_INSET, 4)
    levelSliders[bound] = slider
    slider:Init(ns.Conditions.LevelPosition(set, bound, cap), 1, cap, cap - 1, {
      [MinimalSliderWithSteppersMixin.Label.Top] = label,
    })
    slider.TopText:ClearAllPoints()
    slider.TopText:SetPoint("BOTTOM", slider.Slider, "TOP", 0, -5)
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
      ns.Conditions.SetLevelPosition(set, bound, math.floor(value + 0.5), cap)
      -- Show the other bound where the range pushed it.
      local other = levelSliders[bound == "min" and "max" or "min"]
      local otherPosition = ns.Conditions.LevelPosition(set, bound == "min" and "max" or "min", cap)
      if other and math.floor(other.Slider:GetValue() + 0.5) ~= otherPosition then
        other:SetValue(otherPosition)
      end
      changedSoon()
    end, SetsPanel)
  end)
end

local function buildConditionsMenu(root, set)
  local ctx = ns.Game.Context()
  local builders = {
    instance = function(menu)
      for _, value in ipairs(locations()) do
        conditionCheckbox(menu, set, "instance", value, instanceLabel(value))
      end
    end,
    interface = function(menu)
      for _, value in ipairs(ns.Conditions.INTERFACES) do
        conditionCheckbox(menu, set, "interface", value, interfaceLabel(value))
      end
    end,
    level = function(menu)
      levelSlider(menu, set, "min")
      levelSlider(menu, set, "max")
    end,
    class = function(menu)
      for _, class in ipairs(classes()) do
        conditionCheckbox(menu, set, "class", class[1], classLabel(class[1], class[2]))
      end
    end,
    faction = function(menu)
      for _, value in ipairs(ns.Conditions.FACTIONS) do
        conditionCheckbox(menu, set, "faction", value, factionLabel(value))
      end
    end,
    -- "No guild", then every guild a character has logged in with, alphabetically.
    profession = function(menu)
      for _, id in ipairs(professions()) do
        conditionCheckbox(menu, set, "profession", id, professionLabel(id))
      end
    end,
    guild = function(menu)
      conditionCheckbox(menu, set, "guild", ns.Conditions.NO_GUILD, L["No guild"])
      if next(ns.db.guilds) == nil then
        menu:CreateTitle(L["Log in on a character in a guild to choose it here."])
      end
      for _, id in ipairs(sortedGuilds(ns.db.guilds)) do
        guildCheckbox(menu, set, id)
      end
    end,
    -- Every character that has logged in or is already chosen, alphabetically.
    character = function(menu)
      local names = { [ctx.character] = true }
      for name in pairs(ns.db.characters) do
        names[name] = true
      end
      for name in pairs(set.conditions.character or {}) do
        names[name] = true
      end
      for _, value in ipairs(ns.SortedKeys(names)) do
        conditionCheckbox(menu, set, "character", value, characterLabel(value))
      end
    end,
  }
  local keys, titles = sortedConditionKeys()
  -- The submenu buttons by condition type, so the screenshot tour can open one.
  SetsPanel.conditionMenus = {}
  -- A condition type in use shows its range or how many values are ticked.
  local function label(key)
    local values = set.conditions[key]
    if not values then
      return titles[key]
    end
    local hint = key == "level" and describeLevel(values) or ns.Conditions.Count(set, key)
    return titles[key] .. "  " .. GRAY_FONT_COLOR:WrapTextInColorCode(hint)
  end
  for _, key in ipairs(keys) do
    local submenu = root:CreateButton(titles[key])
    submenu:AddInitializer(function(button)
      conditionButtons[key] = {
        button = button,
        label = function()
          return label(key)
        end,
      }
      button.fontString:SetTextToFit(label(key))
    end)
    submenu:AddResetter(function()
      conditionButtons[key] = nil
    end)
    SetsPanel.conditionMenus[key] = submenu
    builders[key](submenu)
  end

  root:CreateButton(L["Clear conditions"], function()
    ns.Conditions.Clear(set)
    changed()
  end)
end

local function openMenu(row, set)
  MenuUtil.CreateContextMenu(row, function(_, root)
    root:CreateTitle(set.name)
    root:CreateDivider()
    -- A switched-off set never applies, so its conditions are hidden until it's switched on again.
    root:CreateButton(set.disabled and L["Enable"] or L["Disable"], function()
      set.disabled = not set.disabled or nil
      changed()
    end)
    if not set.disabled then
      root:CreateDivider()
      root:CreateTitle(L["Conditions"])
      buildConditionsMenu(root, set)
    end
    root:CreateDivider()
    root:CreateCheckbox(L["Add new add-ons automatically"], function()
      return set.autoAddNew
    end, function()
      set.autoAddNew = not set.autoAddNew
    end)
    root:CreateDivider()
    root:CreateButton(L["Rename"], function()
      StaticPopup_Show(RENAME_DIALOG, set.name, nil, set.id)
    end)
    root:CreateButton(DELETE, function()
      StaticPopup_Show(DELETE_DIALOG, set.name, nil, set.id)
    end)
  end)
end

local function showRowTooltip(row)
  local set = row.set
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(set.name)
  if set.disabled then
    GameTooltip:AddLine(L["Switched off: this set never applies."], 1, 0.3, 0.3)
  elseif ns.Conditions.Matches(set, ns.Game.Context()) then
    GameTooltip:AddLine(L["Applies to this character right now."], 0.1, 1, 0.1)
  else
    GameTooltip:AddLine(L["Doesn't apply right now."], 1, 0.3, 0.3)
  end
  GameTooltip:AddLine(describeConditions(set), 1, 1, 1, true)
  GameTooltip:AddLine(L["Right-click for conditions and options."], 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- "Lv 10-60", "Lv max", "Lv 10+", "Lv 1-30".
local function shortLevel(range)
  local low = range.min == "max" and L["max"] or range.min
  if range.min == "max" then
    return string.format(L["Lv %s"], low)
  elseif low and range.max then
    return string.format(L["Lv %s"], low .. "-" .. range.max)
  elseif low then
    return string.format(L["Lv %s"], low .. "+")
  end
  return string.format(L["Lv %s"], "1-" .. range.max)
end

-- The set's conditions as one short line: icons where there are some, words otherwise.
local function summary(set)
  if set.disabled then
    return L["Off"]
  end
  if ns.Conditions.IsEmpty(set) then
    return L["Always"]
  end
  local parts = {}
  local function add(icon, fallback)
    parts[#parts + 1] = icon ~= "" and icon or fallback .. " "
  end
  local conditions = set.conditions
  local partsFor = {
    instance = function()
      for _, value in ipairs(ns.Conditions.INSTANCES) do
        if conditions.instance and conditions.instance[value] then
          add(atlasIcon(INSTANCE_ATLASES[value], SUMMARY_ICON), L[INSTANCE_LABELS[value]])
        end
      end
    end,
    interface = function()
      for _, value in ipairs(ns.Conditions.INTERFACES) do
        if conditions.interface and conditions.interface[value] then
          add("", interfaceLabel(value))
        end
      end
    end,
    level = function()
      if conditions.level then
        parts[#parts + 1] = shortLevel(conditions.level) .. " "
      end
    end,
    faction = function()
      for _, value in ipairs(ns.Conditions.FACTIONS) do
        if conditions.faction and conditions.faction[value] then
          add(crest(value, SUMMARY_ICON), value == "Alliance" and FACTION_ALLIANCE or FACTION_HORDE)
        end
      end
    end,
    class = function()
      for _, class in ipairs(classes()) do
        if conditions.class and conditions.class[class[1]] then
          add(atlasIcon(GetClassAtlas and GetClassAtlas(class[1]), SUMMARY_ICON), class[2])
        end
      end
    end,
    profession = function()
      for _, id in ipairs(professions()) do
        if conditions.profession and conditions.profession[id] then
          add(professionIcon(id, SUMMARY_ICON), C_TradeSkillUI.GetTradeSkillDisplayName(id))
        end
      end
    end,
    guild = function()
      for _, id in ipairs(sortedGuilds(conditions.guild or {})) do
        add(guildIcon(id, SUMMARY_ICON), guildName(id))
      end
    end,
    -- Just the count; the tooltip names them.
    character = function()
      local count = ns.Conditions.Count(set, "character")
      if count > 0 then
        parts[#parts + 1] = (count == 1 and L["1 character"] or string.format(L["%d characters"], count)) .. " "
      end
    end,
  }
  for _, key in ipairs((sortedConditionKeys())) do
    partsFor[key]()
  end
  return (table.concat(parts):gsub("%s+$", ""))
end

local function initRow(row, set)
  if not row.Name then
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.15)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetPoint("TOPLEFT", 8, -4)
    row.Name:SetPoint("RIGHT", -36, 0)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Count:SetPoint("TOPRIGHT", -8, -5)
    row.Summary = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Summary:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -2)
    row.Summary:SetPoint("RIGHT", -8, 0)
    row.Summary:SetJustifyH("LEFT")
    row.Summary:SetWordWrap(false)
    -- One icon tall with the text centered, so a line with icons sits where a line without them does.
    row.Summary:SetHeight(SUMMARY_ICON)
    row.Summary:SetJustifyV("MIDDLE")
    row:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        openMenu(self, self.set)
      else
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        ns.AddonListUI.Select(self.set.id)
      end
    end)
    row:SetScript("OnEnter", showRowTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.set = set
  local applies = ns.Conditions.Matches(set, ns.Game.Context())
  row.Name:SetText(set.name)
  row.Name:SetFontObject(applies and "GameFontNormal" or "GameFontDisable")
  local count = 0
  for _ in pairs(set.addons) do
    count = count + 1
  end
  row.Count:SetText(count)
  row.Summary:SetText(summary(set))
  row.Selected:SetShown(set == ns.AddonListUI.SelectedSet())
end

-- Choices for the first set at setup: key, title, description and the add-ons it takes.
local function setupChoices()
  local runtime = ns.runtime
  local enabled, all = {}, {}
  local enabledCount = 0
  for _, name in ipairs(runtime.catalog.names) do
    all[name] = true
    if runtime.running[name] then
      enabled[name] = true
      enabledCount = enabledCount + 1
    end
  end
  return {
    {
      title = L["Enabled add-ons"],
      description = string.format(L["The %d add-ons this character has enabled."], enabledCount),
      addons = enabled,
    },
    {
      title = L["All add-ons"],
      description = string.format(L["All %d installed add-ons."], #runtime.catalog.names),
      addons = all,
    },
    {
      title = L["Empty"],
      description = L["No add-ons; tick the ones you want."],
      addons = {},
    },
  }
end

local OPTION_GAP = 14

local function updateSetup(setup)
  setup.choices = setupChoices()
  for index, option in ipairs(setup.options) do
    local choice = setup.choices[index]
    option.Title:SetText(choice.title)
    option.Description:SetText(choice.description)
    option.Radio:SetChecked(index == setup.selected)
    -- Each option is as tall as its text, so the gap after a one-line and a two-line description is the same.
    option:SetHeight(option.Title:GetStringHeight() + 3 + option.Description:GetStringHeight())
  end
end

-- One radio option: a short title with a description below; the whole row selects it.
local function createOption(setup, index, anchor)
  local option = CreateFrame("Button", nil, setup)
  option:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -OPTION_GAP)
  option:SetPoint("RIGHT", setup, "RIGHT")
  option.Radio = CreateFrame("CheckButton", nil, option, "UIRadioButtonTemplate")
  option.Radio:SetPoint("TOPLEFT", 0, -1)
  option.Title = option:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  option.Title:SetPoint("TOPLEFT", option.Radio, "TOPRIGHT", 6, 0)
  option.Title:SetPoint("RIGHT")
  option.Title:SetJustifyH("LEFT")
  option.Description = option:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  option.Description:SetPoint("TOPLEFT", option.Title, "BOTTOMLEFT", 0, -3)
  option.Description:SetPoint("RIGHT")
  option.Description:SetJustifyH("LEFT")
  local function select()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    setup.selected = index
    updateSetup(setup)
  end
  option:SetScript("OnClick", select)
  option.Radio:SetScript("OnClick", select)
  return option
end

local function createSetup()
  local setup = CreateFrame("Frame", nil, panel)
  setup:SetPoint("TOPLEFT", 12, -12)
  setup:SetPoint("BOTTOMRIGHT", -12, 12)
  setup.selected = 1

  local title = setup:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT")
  title:SetPoint("RIGHT")
  title:SetJustifyH("LEFT")
  title:SetText(L["Let's get started"])
  local text = setup:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  text:SetPoint("RIGHT")
  text:SetJustifyH("LEFT")
  text:SetText(
    L["Which add-ons should all your characters use? This becomes your Default set, and you can change it anytime."]
  )

  setup.options = {}
  local anchor = text
  for index = 1, 3 do
    setup.options[index] = createOption(setup, index, anchor)
    anchor = setup.options[index]
  end

  local button = CreateFrame("Button", nil, setup, "SharedButtonSmallTemplate")
  button:SetSize(90, 22)
  button:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2 * OPTION_GAP)
  button:SetText(L["Continue"])
  button:SetScript("OnClick", function()
    ns.Events.Setup(setup.choices[setup.selected].addons)
  end)
  return setup
end

-- Opens a set's right-click menu next to its row, for the screenshot tour. Returns the menu, or nil.
function SetsPanel.OpenMenu(set)
  local row
  panel.ScrollBox:ForEachFrame(function(frame)
    if frame.set == set then
      row = frame
    end
  end)
  if not row then
    return nil
  end
  openMenu(row, set)
  local menu = Menu.GetManager():GetOpenMenu()
  if menu then
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", row, "TOPRIGHT", -24, -4)
  end
  return menu
end

local LEGEND_BOTTOM = 8
local LEGEND_CHECK = 14
-- Blizzard's AddOn List title colors for add-ons that load and that don't.
local LOADS_COLOR = { 1, 0.78, 0 }
local NO_LOAD_COLOR = { 0.5, 0.5, 0.5 }

-- Space above a legend line: more above the first name line and the first check line.
local function legendGap(index)
  return (index == 1 or index == 3) and 6 or 2
end

-- One legend line: its label in `color`, or after a checkbox drawn like the AddOn List's, with a gold or silver check.
local function legendLine(legend, text, color, check)
  local line = CreateFrame("Frame", nil, legend)
  line.Label = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  line.Label:SetJustifyH("LEFT")
  line.Label:SetText(text)
  if color then
    line.Label:SetTextColor(unpack(color))
    line.Label:SetPoint("LEFT")
  else
    line.Box = line:CreateTexture(nil, "ARTWORK")
    line.Box:SetAtlas("checkbox-minimal")
    line.Box:SetSize(LEGEND_CHECK, LEGEND_CHECK)
    line.Box:SetPoint("LEFT")
    if check then
      local mark = line:CreateTexture(nil, "OVERLAY")
      mark:SetAtlas("checkmark-minimal")
      mark:SetAllPoints(line.Box)
      mark:SetDesaturated(check == "other")
    end
    line.Label:SetPoint("LEFT", line.Box, "RIGHT", 4, 0)
  end
  line.Label:SetPoint("RIGHT")
  return line
end

-- What the AddOn List's name colors and checks mean, at the bottom of the panel.
local function createLegend()
  local legend = CreateFrame("Frame", nil, panel.List)
  legend:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, LEGEND_BOTTOM)
  legend:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
  legend.Divider = legend:CreateTexture(nil, "ARTWORK")
  legend.Divider:SetColorTexture(1, 1, 1, 0.15)
  legend.Divider:SetHeight(1)
  legend.Divider:SetPoint("TOPLEFT")
  legend.Divider:SetPoint("TOPRIGHT")
  legend.Lines = {
    legendLine(legend, L["Loads for this character"], LOADS_COLOR),
    legendLine(legend, L["Doesn't load for this character"], NO_LOAD_COLOR),
    legendLine(legend, L["In the selected set"], nil, "selected"),
    legendLine(legend, L["In another set"], nil, "other"),
    legendLine(legend, L["In no set"]),
  }
  local previous = legend.Divider
  for index, line in ipairs(legend.Lines) do
    line:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -legendGap(index))
    line:SetPoint("RIGHT", legend, "RIGHT")
    previous = line
  end
  return legend
end

-- Sizes the legend's lines to their wrapped text and returns the legend's height.
local function layoutLegend(legend)
  local height = 0
  for index, line in ipairs(legend.Lines) do
    local lineHeight = math.max(line.Label:GetStringHeight(), line.Box and LEGEND_CHECK or 0)
    line:SetHeight(lineHeight)
    height = height + lineHeight + legendGap(index)
  end
  legend:SetHeight(height + 1)
  return height + 1
end

function SetsPanel.Refresh()
  if not panel or not AddonList:IsShown() then
    return
  end
  local setUp = ns.Sets.IsSetUp(ns.db)
  panel.Setup:SetShown(not setUp)
  panel.List:SetShown(setUp)
  if not setUp then
    updateSetup(panel.Setup)
    return
  end
  local noneApplies = #ns.Resolver.ActiveSets(ns.db, ns.Game.Context()) == 0
  panel.Alert:SetShown(noneApplies)
  local bottom = LEGEND_BOTTOM + layoutLegend(panel.Legend) + 6
  if noneApplies then
    bottom = bottom + panel.Alert:GetStringHeight() + 8
  end
  panel.ListArea:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, bottom)

  local provider = CreateDataProvider()
  for _, set in ipairs(ns.Sets.Sorted(ns.db)) do
    provider:Insert(set)
  end
  panel.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
end

local function editBoxOf(dialog)
  return dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox or dialog.EditBox
end

local function setupDialogs()
  StaticPopupDialogs[NEW_DIALOG] = {
    text = L["Name of the new set:"],
    button1 = ACCEPT,
    button2 = CANCEL,
    hasEditBox = 1,
    OnAccept = function(dialog)
      local name = editBoxOf(dialog):GetText()
      if name:match("%S") then
        local set = ns.Sets.Create(ns.db, name:match("^%s*(.-)%s*$"))
        ns.AddonListUI.Select(set.id)
      end
    end,
    EditBoxOnEnterPressed = function(editBox)
      local dialog = editBox:GetParent()
      StaticPopupDialogs[NEW_DIALOG].OnAccept(dialog)
      dialog:Hide()
    end,
    EditBoxOnEscapePressed = StaticPopup_StandardEditBoxOnEscapePressed,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
  }
  StaticPopupDialogs[RENAME_DIALOG] = {
    text = L["New name for %s:"],
    button1 = ACCEPT,
    button2 = CANCEL,
    hasEditBox = 1,
    -- Starts with the current name, selected, to edit or type over.
    OnShow = function(dialog, id)
      local set = ns.Sets.Find(ns.db, id)
      local editBox = editBoxOf(dialog)
      if set and editBox then
        editBox:SetText(set.name)
        editBox:HighlightText()
      end
    end,
    OnAccept = function(dialog, id)
      ns.Sets.Rename(ns.db, id, editBoxOf(dialog):GetText())
      SetsPanel.Refresh()
    end,
    EditBoxOnEnterPressed = function(editBox)
      local dialog = editBox:GetParent()
      StaticPopupDialogs[RENAME_DIALOG].OnAccept(dialog, dialog.data)
      dialog:Hide()
    end,
    EditBoxOnEscapePressed = StaticPopup_StandardEditBoxOnEscapePressed,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
  }
  StaticPopupDialogs[DELETE_DIALOG] = {
    text = L["Delete the set %s?"],
    button1 = DELETE,
    button2 = CANCEL,
    OnAccept = function(_, id)
      ns.Sets.Delete(ns.db, id)
      ns.AddonListUI.Select(ns.AddonListUI.FirstSetId())
      changed()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    showAlert = 1,
    preferredIndex = 3,
  }
end

function SetsPanel.Setup()
  if not AddonList then
    return
  end
  setupDialogs()

  -- The left part of the AddOn List, on its own inset like Blizzard's list.
  panel = CreateFrame("Frame", "AddOnListPlusSetsPanel", AddonList, "InsetFrameTemplate")
  ns.AddonListUI.AnchorSide(panel)
  ns.AddonListUI.SetSideShown(true)

  panel.List = CreateFrame("Frame", nil, panel)
  panel.List:SetAllPoints()

  local newButton = CreateFrame("Button", nil, panel.List, "SharedButtonSmallTemplate")
  newButton:SetSize(120, 22)
  newButton:SetPoint("BOTTOMLEFT", AddonList, "BOTTOMLEFT", 7, 4)
  newButton:SetText(L["New set"])
  newButton:SetScript("OnClick", function()
    StaticPopup_Show(NEW_DIALOG)
  end)

  -- The list's area; it ends above the legend, and above the alert while the alert shows.
  panel.ListArea = CreateFrame("Frame", nil, panel.List)
  panel.ListArea:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -6)
  panel.ListArea:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 6)

  panel.Legend = createLegend()

  -- Shown when no set applies to this character.
  panel.Alert = panel.List:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  panel.Alert:SetPoint("BOTTOMLEFT", panel.Legend, "TOPLEFT", 0, 8)
  panel.Alert:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
  panel.Alert:SetJustifyH("LEFT")
  local alertIcon = GetFileIDFromPath and GetFileIDFromPath(ALERT_ICON) and ("|T" .. ALERT_ICON .. ":14:14|t ") or ""
  panel.Alert:SetText(alertIcon .. L["No set applies to this character. Its add-ons stay as they are."])

  panel.ScrollBox = CreateFrame("Frame", nil, panel.List, "WowScrollBoxList")
  panel.ScrollBox:SetPoint("TOPLEFT", panel.ListArea, "TOPLEFT")
  panel.ScrollBox:SetPoint("BOTTOMRIGHT", panel.ListArea, "BOTTOMRIGHT", -18, 0)
  panel.ScrollBar = CreateFrame("EventFrame", nil, panel.List, "MinimalScrollBar")
  panel.ScrollBar:SetPoint("TOPLEFT", panel.ScrollBox, "TOPRIGHT", 4, -3)
  panel.ScrollBar:SetPoint("BOTTOMLEFT", panel.ScrollBox, "BOTTOMRIGHT", 4, 2)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(panel.ScrollBox, panel.ScrollBar, view)
  -- The scroll bar only shows when the sets don't fit; the list takes its room otherwise.
  local top = CreateAnchor("TOPLEFT", panel.ListArea, "TOPLEFT")
  ScrollUtil.AddManagedScrollBarVisibilityBehavior(
    panel.ScrollBox,
    panel.ScrollBar,
    { top, CreateAnchor("BOTTOMRIGHT", panel.ListArea, "BOTTOMRIGHT", -18, 0) },
    { top, CreateAnchor("BOTTOMRIGHT", panel.ListArea, "BOTTOMRIGHT") }
  )

  panel.Setup = createSetup()
end
