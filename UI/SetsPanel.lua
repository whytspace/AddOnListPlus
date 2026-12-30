local ADDON_NAME, ns = ...

local L = ns.L

-- The sets on the left of the AddOn List, laid out like a sum with the result below. The selected set is the one the
-- checkboxes edit.
local SetsPanel = {}
ns.SetsPanel = SetsPanel

local ROW_HEIGHT = 34
-- The plus, minus or equals sign left of a name.
local SIGN_SIZE = 10
local NAME_LEFT = 26
-- Room for the line between the sets and the result, and below the result.
local RESULT_GAP = 6
local RESULT_BOTTOM = 6
local DRAGGED_ALPHA = 0.5
-- From a row to its tooltip, past the window's border.
local TOOLTIP_GAP = 14
-- How fast a long list scrolls while a set is dragged past its top or bottom.
local DRAG_SCROLL_SPEED = 2
-- The same alert icon the AddOn List shows next to add-ons with performance warnings.
local ALERT_MARKUP = "|TInterface\\DialogFrame\\DialogIcon-AlertNew-16:14:14|t "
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
-- The set being dragged to another place, nil otherwise.
local dragged

local MENU_ICON = 16
-- More ticked values than this are counted instead of named.
local MAX_NAMED = 2
-- Fixed widths for the menu's changing texts, so ticking a value never widens the menu.
local CONDITION_WIDTH = 200
local NOTE_WIDTH = 150
-- Room to measure the sentence below a condition in; more than it ever needs.
local NOTE_ROOM = 200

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
  return atlasIcon(GetClassAtlas and GetClassAtlas(classFile)) .. ns.ClassColored(classFile, text)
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

-- "Main" for "Main-Realm" and, on WoW Forever, "Main Surname".
local function shortCharacter(character)
  return character:match("^[^%-%s]+")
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

-- The ticked values of one condition type as text, in the order the menu lists them. Level is a range instead.
local function valueNames(set, key, text)
  local values = set.conditions[key]
  local names = {}
  if key == "guild" then
    for _, guild in ipairs(sortedGuilds(values)) do
      names[#names + 1] = text(guild, values[guild])
    end
  elseif key == "profession" then
    for _, id in ipairs(professions()) do
      if values[id] then
        names[#names + 1] = text(id)
      end
    end
  else
    for _, value in ipairs(ns.SortedKeys(values)) do
      names[#names + 1] = text(value)
    end
  end
  return names
end

-- " (Officer, Raider)" when only some of a guild's ranks are ticked.
local function rankSuffix(ranks)
  return ranks == true and "" or " (" .. table.concat(ns.SortedKeys(ranks), ", ") .. ")"
end

-- A value of each condition type with its icon, for the tooltip.
local VALUE_TEXTS = {
  character = characterLabel,
  class = function(value)
    return classLabel(value, className(value))
  end,
  faction = factionLabel,
  guild = function(guild, ranks)
    return guildLabel(guild) .. rankSuffix(ranks)
  end,
  instance = instanceLabel,
  interface = interfaceLabel,
  profession = professionLabel,
}

-- A value of each condition type as a plain name, for the menu.
local VALUE_NAMES = {
  character = shortCharacter,
  class = className,
  faction = function(faction)
    return faction == "Alliance" and FACTION_ALLIANCE or FACTION_HORDE
  end,
  guild = function(guild, ranks)
    return guildName(guild) .. rankSuffix(ranks)
  end,
  instance = function(instance)
    return L[INSTANCE_LABELS[instance]]
  end,
  interface = interfaceLabel,
  profession = function(id)
    return C_TradeSkillUI.GetTradeSkillDisplayName(id)
  end,
}

local function describeConditions(set)
  if ns.Conditions.IsEmpty(set) then
    return L["Applies to every character, everywhere."]
  end
  local lines = {}
  local keys, titles = sortedConditionKeys()
  for _, key in ipairs(keys) do
    local values = set.conditions[key]
    if values then
      local text = key == "level" and describeLevel(values)
        or table.concat(valueNames(set, key, VALUE_TEXTS[key]), ", ")
      if ns.Conditions.IsExcept(set, key) then
        text = string.format(L["not %s"], text)
      end
      lines[#lines + 1] = titles[key] .. ": " .. text
    end
  end
  return table.concat(lines, "\n")
end

-- What a condition is set to, for its menu entry: "Raids", "not Bank", "4", "from 10", "any".
local function conditionHint(set, key)
  local values = set.conditions[key]
  if not values then
    return L["any"]
  elseif key == "level" then
    return describeLevel(values)
  end
  local names = valueNames(set, key, VALUE_NAMES[key])
  local hint = #names <= MAX_NAMED and table.concat(names, ", ") or tostring(#names)
  return ns.Conditions.IsExcept(set, key) and string.format(L["not %s"], hint) or hint
end

-- The sentence below a condition's checkboxes that says what they add up to.
local function conditionNote(set, key)
  if not set.conditions[key] then
    return L["Nothing ticked: applies to all."]
  end
  local names = valueNames(set, key, VALUE_NAMES[key])
  local ticked = #names <= MAX_NAMED and table.concat(names, ", ") or string.format(L["the %d ticked"], #names)
  return string.format(ns.Conditions.IsExcept(set, key) and L["All except %s."] or L["Only %s."], ticked)
end

-- A condition's menu entry, cut off with an ellipsis where it's too long.
local function setConditionText(button, text)
  button.fontString:SetWordWrap(false)
  button.fontString:SetJustifyH("LEFT")
  button.fontString:SetText(text)
  button.fontString:SetWidth(CONDITION_WIDTH)
end

-- The open menu's condition buttons by type, to update their hints after a change in a submenu.
local conditionButtons = {}
local function refreshConditionButtons()
  for _, entry in pairs(conditionButtons) do
    setConditionText(entry.button, entry.label())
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
  ns.AddonListUI.CreateMenuCheckbox(parent, label, function()
    return ns.Conditions.Has(set, key, value)
  end, function()
    toggleCondition(set, key, value)
  end)
end

-- A guild's checkbox, ticked for the whole guild and dimmed when only some ranks are, with its ranks as a submenu.
-- Ranks that were chosen but are no longer in the guild are listed after the current ones.
local function guildCheckbox(parent, set, guild)
  local element = ns.AddonListUI.CreateMenuCheckbox(parent, guildLabel(guild), function()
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
    ns.AddonListUI.CreateMenuCheckbox(element, label, function()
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

-- Opens a set's menu. `listed` (condition type -> true) are the conditions it keeps listing while nothing is ticked in
-- them; it carries over when the menu is rebuilt and is dropped when it closes.
local openMenu

-- Rebuilds the open menu in place, for changes that add or remove entries, and opens the condition `focus` if given.
-- Returns the response that keeps the old menu open until then.
local function reopenMenu(set, listed, focus)
  C_Timer.After(0, function()
    local menu = Menu.GetManager():GetOpenMenu()
    if not menu then
      return
    end
    local left, top = menu:GetLeft(), menu:GetTop()
    openMenu(panel, set, listed)
    menu = Menu.GetManager():GetOpenMenu()
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    if focus then
      SetsPanel.conditionMenus[focus]:ForceOpenSubmenu()
    end
  end)
  return MenuResponse.Open
end

-- One of a few choices in a menu, which stays open.
local function menuRadio(parent, label, isSelected, select)
  parent:CreateRadio(label, isSelected, function()
    select()
    changed()
    return MenuResponse.Refresh
  end)
end

local function buildConditionsMenu(root, set, listed)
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
  local function label(key)
    return titles[key] .. ": " .. GRAY_FONT_COLOR:WrapTextInColorCode(conditionHint(set, key))
  end
  local unused = {}
  for _, key in ipairs(keys) do
    if set.conditions[key] or listed[key] then
      listed[key] = true
      local submenu = root:CreateButton(label(key))
      submenu:AddInitializer(function(button)
        conditionButtons[key] = {
          button = button,
          label = function()
            return label(key)
          end,
        }
        setConditionText(button, label(key))
      end)
      submenu:AddResetter(function()
        conditionButtons[key] = nil
      end)
      SetsPanel.conditionMenus[key] = submenu
      if ns.Conditions.EXCEPT[key] then
        for _, except in ipairs({ false, true }) do
          menuRadio(submenu, except and L["All except these"] or L["Only these"], function()
            return ns.Conditions.IsExcept(set, key) == except
          end, function()
            ns.Conditions.SetExcept(set, key, except)
          end)
        end
        submenu:CreateDivider()
      end
      builders[key](submenu)
      if key ~= "level" then
        submenu:CreateDivider()
        submenu:CreateTitle(conditionNote(set, key)):AddInitializer(function(frame)
          local text = frame.fontString
          text:SetFontObject("GameFontHighlightSmall")
          text:SetTextColor(GRAY_FONT_COLOR:GetRGB())
          text:SetJustifyH("LEFT")
          text:SetWordWrap(true)
          -- Blizzard limits menu texts to one line; this one is as tall as it wraps.
          text:SetMaxLines(0)
          text:SetSize(NOTE_WIDTH, NOTE_ROOM)
          text:SetText(conditionNote(set, key))
          local height = math.ceil(text:GetStringHeight())
          text:SetHeight(height)
          return NOTE_WIDTH, height + 4
        end)
      end
      submenu:CreateDivider()
      submenu:CreateButton(L["Remove condition"], function()
        ns.Conditions.Remove(set, key)
        listed[key] = nil
        changed()
        return reopenMenu(set, listed)
      end)
    else
      unused[#unused + 1] = key
    end
  end

  if #unused > 0 then
    local add = root:CreateButton(L["+ Add condition"])
    for _, key in ipairs(unused) do
      add:CreateButton(titles[key], function()
        ns.Conditions.SetExcept(set, key, false)
        listed[key] = true
        return reopenMenu(set, listed, key)
      end)
    end
  end
end

-- The override for this character. Ticked, it starts as the opposite of the current state and can be changed below.
local function buildOverrideMenu(root, set, listed)
  local character = ns.Game.CharacterName()
  local function override()
    return ns.Sets.Override(set, character)
  end
  ns.AddonListUI.CreateMenuCheckbox(root, string.format(L["Override for %s"], ns.Game.PlayerLabel()), function()
    return override() ~= nil
  end, function()
    local opposite = ns.Conditions.Matches(set, ns.Game.Context()) and "off" or "on"
    ns.Sets.SetOverride(set, character, not override() and opposite or nil)
    changed()
    return reopenMenu(set, listed)
  end)
  if override() then
    for _, value in ipairs({ "on", "off" }) do
      menuRadio(root, value == "on" and L["Always on"] or L["Always off"], function()
        return override() == value
      end, function()
        ns.Sets.SetOverride(set, character, value)
      end)
    end
  end
end

function openMenu(owner, set, listed)
  listed = listed or {}
  MenuUtil.CreateContextMenu(owner, function(_, root)
    -- For the self-test.
    SetsPanel.menuRoot = root
    root:CreateTitle(set.name)
    root:CreateDivider()
    root:CreateTitle(L["Type"])
    for _, subtractive in ipairs({ false, true }) do
      local radio = root:CreateRadio(subtractive and L["Subtractive"] or L["Additive"], function()
        return (set.subtractive or false) == subtractive
      end, function()
        ns.Sets.SetSubtractive(set, subtractive)
        changed()
        return reopenMenu(set, listed)
      end)
      ns.AddonListUI.AddMenuSign(radio, subtractive and "subtract" or "add")
    end
    root:CreateDivider()
    ns.AddonListUI.CreateMenuCheckbox(root, L["On for all characters"], function()
      return not set.disabled
    end, function()
      set.disabled = not set.disabled or nil
      changed()
      return reopenMenu(set, listed)
    end)
    -- Conditions only matter while the set is on for all characters.
    if not set.disabled then
      root:CreateDivider()
      root:CreateTitle(L["Only when"])
      buildConditionsMenu(root, set, listed)
    end
    root:CreateDivider()
    buildOverrideMenu(root, set, listed)
    if not set.subtractive then
      root:CreateDivider()
      ns.AddonListUI.CreateMenuCheckbox(root, L["Add new add-ons automatically"], function()
        return set.autoAddNew
      end, function()
        set.autoAddNew = not set.autoAddNew
      end)
    end
    root:CreateDivider()
    root:CreateButton(L["Rename"], function()
      StaticPopup_Show(RENAME_DIALOG, set.name, nil, set.id)
    end)
    root:CreateButton(DELETE, function()
      StaticPopup_Show(DELETE_DIALOG, set.name, nil, set.id)
    end)
  end)
end

-- Puts the tooltip left of the window, where it covers neither the sets nor the add-ons.
local function anchorTooltip(row)
  GameTooltip:SetOwner(row, "ANCHOR_NONE")
  GameTooltip:SetPoint("TOPRIGHT", row, "TOPLEFT", -TOOLTIP_GAP, 0)
end

local function showRowTooltip(row)
  if dragged then
    return
  end
  local set = row.set
  anchorTooltip(row)
  GameTooltip:SetText(set.name)
  GameTooltip:AddLine(
    set.subtractive and L["Removes selected add-ons from your character."]
      or L["Adds selected add-ons to your character."],
    1,
    1,
    1,
    true
  )
  local override = ns.Sets.Override(set, ns.Game.CharacterName())
  if override == "on" then
    GameTooltip:AddLine(string.format(L["Always on for %s."], ns.Game.PlayerLabel()), 0.1, 1, 0.1)
  elseif override then
    GameTooltip:AddLine(string.format(L["Always off for %s."], ns.Game.PlayerLabel()), 1, 0.3, 0.3)
  elseif set.disabled then
    GameTooltip:AddLine(L["Off for all characters"], 1, 0.3, 0.3)
  elseif ns.Conditions.Matches(set, ns.Game.Context()) then
    GameTooltip:AddLine(L["Applies to this character right now."], 0.1, 1, 0.1)
  else
    GameTooltip:AddLine(L["Doesn't apply right now."], 1, 0.3, 0.3)
  end
  GameTooltip:AddLine(describeConditions(set), 1, 1, 1, true)
  GameTooltip:AddLine(L["Right-click for conditions and options."], 0.6, 0.6, 0.6)
  GameTooltip:AddLine(L["Drag to change the order."], 0.6, 0.6, 0.6)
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

-- What decides whether the set applies as one short line: this character's override, or the conditions with icons
-- where there are some and words otherwise.
local function summary(set)
  local override = ns.Sets.Override(set, ns.Game.CharacterName())
  if override then
    return string.format(override == "on" and L["On for %s"] or L["Off for %s"], (UnitName("player")))
  end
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
    -- One character by name, more as a count; the tooltip names them.
    character = function()
      local count = ns.Conditions.Count(set, "character")
      if count > 0 then
        local name = shortCharacter(next(conditions.character))
        parts[#parts + 1] = (count == 1 and name or string.format(L["%d characters"], count)) .. " "
      end
    end,
  }
  for _, key in ipairs((sortedConditionKeys())) do
    local before = #parts
    partsFor[key]()
    if #parts > before and ns.Conditions.IsExcept(set, key) then
      parts[before + 1] = string.format(L["Not %s"], parts[before + 1])
    end
  end
  return (table.concat(parts):gsub("%s+$", ""))
end

-- Creates a row's regions: its sign, name, count and the line below.
local function createRow(row)
  row:SetHeight(ROW_HEIGHT)
  row.Selected = row:CreateTexture(nil, "BACKGROUND")
  row.Selected:SetAllPoints()
  row.Selected:SetColorTexture(1, 0.82, 0, 0.28)
  row.Marker = row:CreateTexture(nil, "BORDER")
  row.Marker:SetPoint("TOPLEFT")
  row.Marker:SetPoint("BOTTOMLEFT")
  row.Marker:SetWidth(3)
  row.Marker:SetColorTexture(1, 0.82, 0)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  row.Sign = ns.AddonListUI.CreateSign(row, SIGN_SIZE)
  row.Sign:SetPoint("LEFT", 9, 0)
  row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  row.Name:SetPoint("TOPLEFT", NAME_LEFT, -4)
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
end

local function setSelected(row, selected)
  row.Selected:SetShown(selected)
  row.Marker:SetShown(selected)
end

local function countOf(addons)
  local count = 0
  for _ in pairs(addons) do
    count = count + 1
  end
  return count
end

local function selectSet(id)
  PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
  ns.AddonListUI.Select(id)
end

local function initRow(row, set)
  if not row.Name then
    createRow(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        openMenu(self, self.set)
      else
        selectSet(self.set.id)
      end
    end)
    row:SetScript("OnEnter", showRowTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function(self)
      dragged = self.set
      self:SetAlpha(DRAGGED_ALPHA)
      GameTooltip:Hide()
      panel.DragWatcher:Show()
    end)
  end
  row.set = set
  row:SetAlpha(set == dragged and DRAGGED_ALPHA or 1)
  -- A set that doesn't apply isn't part of the sum, so it is dimmed.
  local applies = ns.Conditions.Matches(set, ns.Game.Context())
  row.Sign:SetKind(ns.AddonListUI.SignKind(set), not applies)
  row.Name:SetText(set.name)
  row.Name:SetFontObject(applies and "GameFontNormal" or "GameFontDisable")
  row.Count:SetText(countOf(set.addons))
  row.Count:SetFontObject(applies and "GameFontHighlightSmall" or "GameFontDisableSmall")
  row.Summary:SetText(summary(set))
  setSelected(row, set == ns.AddonListUI.SelectedSet())
end

-- The row at the bottom of the panel, below a line like under a sum: what all sets add up to for this character.
local function createResult()
  local row = CreateFrame("Button", nil, panel.List)
  createRow(row)
  row:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, RESULT_BOTTOM)
  row:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, RESULT_BOTTOM)
  row.Line = row:CreateTexture(nil, "ARTWORK")
  row.Line:SetColorTexture(1, 0.82, 0, 0.6)
  row.Line:SetHeight(1)
  row.Line:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 4, 2)
  row.Line:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", -4, 2)
  row.Sign:SetKind("result")
  -- No count at the right, so the name has that room too.
  row.Name:SetPoint("RIGHT", -8, 0)
  row:SetScript("OnClick", function()
    selectSet(nil)
  end)
  row:SetScript("OnEnter", function()
    anchorTooltip(row)
    GameTooltip:SetText(row.Name:GetText())
    GameTooltip:AddLine(
      string.format(L["The add-ons that load for %s with the sets that apply right now."], ns.Game.PlayerLabel()),
      1,
      1,
      1,
      true
    )
    if row.noneApplies then
      GameTooltip:AddLine(
        string.format(L["No set applies to %s. Only AddOn List+ loads."], ns.Game.PlayerLabel()),
        1,
        0.3,
        0.3,
        true
      )
    end
    GameTooltip:AddLine(L["The sets are applied from top to bottom, so a lower one wins."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function updateResult()
  local result = panel.Result
  local target = ns.AddonListUI.Result().target
  result.noneApplies = target ~= nil and #ns.Resolver.ActiveSets(ns.db, ns.Game.Context()) == 0
  result.Name:SetText(string.format(L["%s's add-ons"], ns.Game.PlayerLabel()))
  if result.noneApplies then
    result.Summary:SetText(ALERT_MARKUP .. L["No set applies"])
  elseif target then
    result.Summary:SetText(string.format(L["%d/%d enabled"], countOf(target), #ns.runtime.catalog.names))
  else
    result.Summary:SetText("")
  end
  setSelected(result, target ~= nil and not ns.AddonListUI.SelectedSet())
end

local function updateList()
  panel.ScrollBox:SetDataProvider(CreateDataProvider(ns.db.sets), ScrollBoxConstants.RetainScrollPosition)
end

-- The place in the list at the cursor's height; above or below the list, the first or last one.
local function indexAtCursor(cursorY)
  local offset = panel.ScrollBox:GetTop() - cursorY + panel.ScrollBox:GetDerivedScrollOffset()
  return math.max(1, math.min(#ns.db.sets, math.floor(offset / ROW_HEIGHT) + 1))
end

-- While a set is dragged, it moves to the cursor's place in the list and the others make room. The mouse button is
-- watched here, as the row where the drag began is reused for other sets.
local function createDragWatcher()
  local watcher = CreateFrame("Frame", nil, panel.List)
  watcher:Hide()
  -- Also runs when the AddOn List closes during a drag.
  watcher:SetScript("OnHide", function()
    watcher:Hide()
    dragged = nil
  end)
  watcher:SetScript("OnUpdate", function(_, elapsed)
    if not IsMouseButtonDown("LeftButton") then
      watcher:Hide()
      ns.AddonListUI.ApplyEdits()
      return
    end
    local scrollBox = panel.ScrollBox
    local _, cursorY = GetCursorPosition()
    cursorY = cursorY / scrollBox:GetEffectiveScale()
    if cursorY > scrollBox:GetTop() then
      scrollBox:ScrollDecrease(elapsed * DRAG_SCROLL_SPEED)
    elseif cursorY < scrollBox:GetBottom() then
      scrollBox:ScrollIncrease(elapsed * DRAG_SCROLL_SPEED)
    end
    local index = indexAtCursor(cursorY)
    if ns.db.sets[index] ~= dragged then
      ns.Sets.MoveTo(ns.db, dragged.id, index)
      updateList()
    end
  end)
  return watcher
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

-- Shows the choices of `group` in its radio options; group.GetChoices returns their titles and descriptions.
local function updateOptions(group)
  group.choices = group.GetChoices()
  for index, option in ipairs(group.options) do
    local choice = group.choices[index]
    option.Title:SetText(choice.title)
    option.Description:SetText(choice.description)
    option.Radio:SetChecked(index == group.selected)
    -- Each option is as tall as its text, so the gap after a one-line and a two-line description is the same.
    option:SetHeight(option.Title:GetStringHeight() + 3 + option.Description:GetStringHeight())
  end
end

-- One radio option: a short title with a description below; the whole row selects it.
local function createOption(group, index, anchor)
  local option = CreateFrame("Button", nil, group)
  option:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -OPTION_GAP)
  option:SetPoint("RIGHT", group, "RIGHT")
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
    group.selected = index
    updateOptions(group)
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

  setup.GetChoices = setupChoices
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

local UNMANAGED_ALPHA = 0.35
local MANAGE_CHECK = 20
-- The checkbox at the top of the panel: whether the sets decide this character's add-ons.
local function createManage()
  local manage = CreateFrame("Frame", nil, panel.List)
  manage:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -8)
  manage:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
  manage.Check = CreateFrame("CheckButton", nil, manage, "MinimalCheckboxTemplate")
  manage.Check:SetSize(MANAGE_CHECK, MANAGE_CHECK)
  manage.Check:SetPoint("TOPLEFT")
  manage.Label = manage:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  manage.Label:SetPoint("LEFT", manage.Check, "RIGHT", 4, 0)
  manage.Label:SetPoint("RIGHT")
  manage.Label:SetJustifyH("LEFT")
  manage.Label:SetWordWrap(false)
  manage.Note = manage:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  manage.Note:SetPoint("TOPLEFT", 0, -MANAGE_CHECK - 4)
  manage.Note:SetPoint("RIGHT")
  manage.Note:SetJustifyH("LEFT")
  manage.Divider = manage:CreateTexture(nil, "ARTWORK")
  manage.Divider:SetColorTexture(1, 1, 1, 0.15)
  manage.Divider:SetHeight(1)
  manage.Divider:SetPoint("BOTTOMLEFT")
  manage.Divider:SetPoint("BOTTOMRIGHT")
  manage.Check:SetScript("OnClick", function(check)
    PlaySound(
      check:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
    )
    ns.Events.SetManaged(check:GetChecked())
  end)
  return manage
end

-- Unmanaged, the sets are dimmed and don't react to clicks.
local function updateManage(managed)
  local manage = panel.Manage
  manage.Check:SetChecked(managed)
  manage.Label:SetText(string.format(L["Manage %s"], ns.Game.PlayerLabel()))
  -- The label is part of the click area.
  manage.Check:SetHitRectInsets(0, -manage.Label:GetStringWidth() - 4, 0, 0)
  manage.Note:SetText(managed and L["Untick to pause your sets."] or L["Your sets are paused. Tick to resume."])
  manage:SetHeight(MANAGE_CHECK + 4 + manage.Note:GetStringHeight() + 7)
  panel.Cover:SetShown(not managed)
  for _, region in ipairs({ panel.ListArea, panel.ScrollBox, panel.ScrollBar, panel.Result }) do
    region:SetAlpha(managed and 1 or UNMANAGED_ALPHA)
  end
  panel.NewButton:SetEnabled(managed)
end

function SetsPanel.Refresh()
  if not panel or not AddonList:IsShown() then
    return
  end
  local setUp = ns.Sets.IsSetUp(ns.db)
  panel.Setup:SetShown(not setUp)
  panel.List:SetShown(setUp)
  if not setUp then
    updateOptions(panel.Setup)
    return
  end
  local managed = ns.Events.UsesSets()
  updateManage(managed)
  updateResult()
  updateList()
end

local function editBoxOf(dialog)
  return dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox or dialog.EditBox
end

local NEW_SET_WIDTH = 290
-- Space between the last option and the window's buttons, on top of the game's own.
local NEW_SET_BOTTOM = 14
local NAME_BOX_HEIGHT = 22

-- Creates the set from the window's name and type, unless the name is empty, with the add-on it was opened for.
local function acceptNewSet()
  local form = panel.NewSetForm
  local name = form.Name:GetText()
  if name:match("%S") then
    local set = ns.Sets.Create(ns.db, name:match("^%s*(.-)%s*$"))
    ns.Sets.SetSubtractive(set, form.selected == 2)
    if form.addon then
      ns.AddonListUI.SetIncluded(set, form.addon, true)
      ns.Events.Apply()
    end
    ns.AddonListUI.Select(set.id)
  end
end

local function hideNewSetDialog()
  StaticPopup_Hide(NEW_DIALOG)
end

-- The name and type of a new set, for the window behind New set. The game's own edit box always comes last, so the form
-- has its own.
local function createNewSetForm()
  local form = CreateFrame("Frame", nil, UIParent)
  form:Hide()
  form:SetWidth(NEW_SET_WIDTH)
  form.Name = CreateFrame("EditBox", nil, form, "InputBoxTemplate")
  form.Name:SetAutoFocus(false)
  form.Name:SetHeight(NAME_BOX_HEIGHT)
  -- The template draws its border a little outside the box.
  form.Name:SetPoint("TOPLEFT", 6, -4)
  form.Name:SetPoint("RIGHT", -2, 0)
  form.Name:SetScript("OnEnterPressed", function()
    acceptNewSet()
    hideNewSetDialog()
  end)
  form.Name:SetScript("OnEscapePressed", hideNewSetDialog)
  form.GetChoices = function()
    return {
      { title = L["Additive"], description = L["Adds selected add-ons to your character."] },
      { title = L["Subtractive"], description = L["Removes selected add-ons from your character."] },
    }
  end
  -- Looks like the window's own text above the name.
  form.Heading = form:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  form.Heading:SetPoint("TOPLEFT", 0, -NAME_BOX_HEIGHT - 4 - OPTION_GAP)
  form.Heading:SetWidth(NEW_SET_WIDTH)
  form.Heading:SetText(L["Type:"])
  local anchor = form.Heading
  form.options = {}
  for index, kind in ipairs({ "add", "subtract" }) do
    local option = createOption(form, index, anchor)
    option.Sign = ns.AddonListUI.CreateSign(option, SIGN_SIZE)
    option.Sign:SetPoint("LEFT", option.Radio, "RIGHT", 6, 0)
    option.Sign:SetKind(kind)
    local left = SIGN_SIZE + 12
    option.Title:SetPoint("TOPLEFT", option.Radio, "TOPRIGHT", left, 0)
    -- With a width of its own the text wraps, and has its full height, before the window lays out the form.
    option.Description:ClearAllPoints()
    option.Description:SetPoint("TOPLEFT", option.Title, "BOTTOMLEFT", 0, -3)
    option.Description:SetWidth(NEW_SET_WIDTH - option.Radio:GetWidth() - left)
    form.options[index] = option
    anchor = option
  end
  return form
end

-- Asks for a new set's name and type. The set starts with `addon` if given.
function SetsPanel.ShowNewSetDialog(addon)
  -- An open one lets go of the form and hides it, which Classic doesn't undo when it shows it again.
  hideNewSetDialog()
  local form = panel.NewSetForm
  form.selected = 1
  form.addon = addon
  form.Name:SetText("")
  form:SetParent(UIParent)
  form:ClearAllPoints()
  form:SetPoint("CENTER")
  form:Show()
  updateOptions(form)
  local height = NAME_BOX_HEIGHT + 4 + OPTION_GAP + form.Heading:GetStringHeight()
  for _, option in ipairs(form.options) do
    height = height + OPTION_GAP + option:GetHeight()
  end
  form:SetHeight(height + NEW_SET_BOTTOM)
  if StaticPopup_Show(NEW_DIALOG, nil, nil, nil, form) then
    form.Name:SetFocus()
  else
    -- The game can't show another window right now.
    form:Hide()
  end
end

local function setupDialogs()
  StaticPopupDialogs[NEW_DIALOG] = {
    text = L["Name:"],
    button1 = L["Create Set"],
    button2 = CANCEL,
    OnAccept = acceptNewSet,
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
      ns.AddonListUI.Select(nil)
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

  panel.Manage = createManage()

  local newButton = CreateFrame("Button", nil, panel.List, "SharedButtonSmallTemplate")
  newButton:SetSize(120, 22)
  newButton:SetPoint("BOTTOMLEFT", AddonList, "BOTTOMLEFT", 7, 4)
  newButton:SetText(L["New set"])
  newButton:SetScript("OnClick", function()
    SetsPanel.ShowNewSetDialog()
  end)
  panel.NewButton = newButton
  panel.NewSetForm = createNewSetForm()

  -- The list's area below the checkbox, down to the result.
  panel.ListArea = CreateFrame("Frame", nil, panel.List)
  panel.ListArea:SetPoint("TOPLEFT", panel.Manage, "BOTTOMLEFT", -6, -10)
  panel.ListArea:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, RESULT_BOTTOM + ROW_HEIGHT + RESULT_GAP)

  panel.Result = createResult()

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

  panel.DragWatcher = createDragWatcher()

  -- Takes the clicks on the sets while this character isn't managed.
  panel.Cover = CreateFrame("Frame", nil, panel.List)
  panel.Cover:SetPoint("TOPLEFT", panel.ListArea, "TOPLEFT")
  panel.Cover:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT")
  panel.Cover:SetFrameLevel(panel.ScrollBox:GetFrameLevel() + 50)
  panel.Cover:EnableMouse(true)

  panel.Setup = createSetup()
end
