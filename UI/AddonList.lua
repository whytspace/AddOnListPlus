local ADDON_NAME, ns = ...

local L = ns.L

-- Hooks into the game's AddOn List: its checkboxes edit the selected set or show the result of all sets, and a bar on
-- the right shows each add-on's performance impact.
local AddonListUI = {}
ns.AddonListUI = AddonListUI

local runtime = ns.runtime

-- Bar colors for the five impact levels, from green to red.
local LEVEL_COLORS = {
  { 0.25, 0.75, 0.25 },
  { 0.55, 0.8, 0.2 },
  { 0.95, 0.8, 0.2 },
  { 0.95, 0.5, 0.15 },
  { 0.9, 0.2, 0.15 },
}
-- The performance graph: one point per second for the last minute.
local GRAPH_POINTS = 60
local GRAPH_HEIGHT = 16
-- The busiest add-on fills its graph; below this share nothing does, so idle lists stay flat.
local GRAPH_MIN_SCALE = 0.002
local VALUE_WIDTH = 40
local SAMPLE_INTERVAL = 1

-- The set the checkboxes edit; nil while the result is selected.
function AddonListUI.SelectedSet()
  return ns.Sets.Find(ns.db, runtime.selectedSetId)
end

local SIGN_THICKNESS = 2
local SIGN_COLORS = {
  add = { 0.3, 0.9, 0.3 },
  subtract = { 1, 0.35, 0.3 },
  result = { 1, 0.82, 0 },
}
local SIGN_DIMMED = { 0.5, 0.5, 0.5 }

-- The bars that make up each sign, as { width, height, offset from the middle }. Signs are drawn, as WoW's fonts have
-- thin and uneven ones.
local function signBars(kind, size)
  if kind == "add" then
    return { { size, SIGN_THICKNESS, 0 }, { SIGN_THICKNESS, size, 0 } }
  elseif kind == "subtract" then
    return { { size, SIGN_THICKNESS, 0 } }
  end
  return { { size, SIGN_THICKNESS, 2 }, { size, SIGN_THICKNESS, -2 } }
end

local function signColor(kind, dimmed)
  return unpack(dimmed and SIGN_DIMMED or SIGN_COLORS[kind])
end

-- A plus, minus or equals sign.
function AddonListUI.CreateSign(parent, size)
  local sign = CreateFrame("Frame", nil, parent)
  sign:SetSize(size, size)
  local textures = { sign:CreateTexture(nil, "OVERLAY"), sign:CreateTexture(nil, "OVERLAY") }
  -- `kind` is "add", "subtract" or "result"; `dimmed` draws it gray.
  function sign:SetKind(kind, dimmed)
    local bars = signBars(kind, size)
    for index, texture in ipairs(textures) do
      local bar = bars[index]
      texture:SetShown(bar ~= nil)
      if bar then
        texture:SetSize(bar[1], bar[2])
        texture:SetPoint("CENTER", 0, bar[3])
        texture:SetColorTexture(signColor(kind, dimmed))
      end
    end
  end
  return sign
end

-- Menu checkboxes are tiny on MoP Classic and have no box while unticked on Classic Era and TBC Anniversary. Retail and
-- WoW Forever (project 18) have good ones.
local OWN_MENU_CHECKBOX = WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= 18
local MENU_CHECKBOX_SIZE = 18

-- A menu checkbox that looks like the AddOn List's on the Classic clients.
function AddonListUI.CreateMenuCheckbox(parent, label, isSelected, setSelected)
  local element = parent:CreateCheckbox(label, isSelected, setSelected)
  if OWN_MENU_CHECKBOX then
    element:AddInitializer(function(button)
      local box = button.leftTexture1
      box:SetAtlas("checkbox-minimal")
      box:SetSize(MENU_CHECKBOX_SIZE, MENU_CHECKBOX_SIZE)
      local mark
      if isSelected() then
        mark = button:AttachTexture()
        local layer, level = box:GetDrawLayer()
        mark:SetDrawLayer(layer, level + 1)
        mark:SetAtlas("checkmark-minimal")
        mark:SetSize(MENU_CHECKBOX_SIZE, MENU_CHECKBOX_SIZE)
        mark:SetPoint("CENTER", box)
      end
      -- Where retail keeps the check.
      button.leftTexture2 = mark
    end)
  end
  return element
end

local MENU_SIGN_SIZE = 10
-- Leading spaces make room for the sign, so the menu counts it into its width.
local MENU_SIGN_ROOM = "     "

-- Puts a sign in front of a menu entry's text.
function AddonListUI.AddMenuSign(element, kind, dimmed)
  element:AddInitializer(function(button)
    local text = button.fontString
    text:SetText(MENU_SIGN_ROOM .. text:GetText())
    for _, bar in ipairs(signBars(kind, MENU_SIGN_SIZE)) do
      local texture = button:AttachTexture()
      texture:SetSize(bar[1], bar[2])
      texture:SetPoint("CENTER", text, "LEFT", MENU_SIGN_SIZE / 2, bar[3])
      texture:SetColorTexture(signColor(kind, dimmed))
    end
  end)
end

function AddonListUI.SignKind(set)
  return set.subtractive and "subtract" or "add"
end

-- "+ Raid" in green or "– Raid" in red; gray with a note when the set doesn't apply.
function AddonListUI.SetLabel(set, ctx)
  if not ns.Conditions.Matches(set, ctx) then
    return GRAY_FONT_COLOR:WrapTextInColorCode(string.format(L["%s (doesn't apply)"], ns.Sets.Label(set)))
  end
  return (set.subtractive and RED_FONT_COLOR or GREEN_FONT_COLOR):WrapTextInColorCode(ns.Sets.Label(set))
end

-- What the sets add up to and what a reload would change: { target, changes }. Kept until the next refresh, and only
-- while the list is open.
local result

function AddonListUI.Result()
  if result then
    return result
  end
  local current = { target = ns.Events.Target(), changes = ns.Sync.ByName(ns.Events.PendingChanges()) }
  if AddonList:IsShown() then
    result = current
  end
  return current
end

-- What the list shows: the "result", a "set", or an "unmanaged" character's add-ons.
local function currentView()
  if not ns.Events.UsesSets() then
    return "unmanaged"
  end
  return AddonListUI.SelectedSet() and "set" or "result"
end

-- Which add-ons each view shows, one of its ns.Grouping.SHOWN; back to all when the list closes.
local show
local function resetShow()
  show = { result = "all", set = "all", unmanaged = "all" }
end
resetShow()
-- The rows the filter keeps (add-on index -> true), taken when the filter, the grouping or the set is picked, so rows
-- stay while their checkboxes change.
local kept = {}

local function updateKept()
  local view = currentView()
  local shown = show[view]
  local set = view == "set" and AddonListUI.SelectedSet()
  local changes = AddonListUI.Result().changes
  local function isOn(name)
    if set then
      return set.addons[name] == true
    end
    return ns.Game.IsEnabled(name)
  end
  kept = {}
  for index = 1, C_AddOns.GetNumAddOns() do
    local name = C_AddOns.GetAddOnName(index)
    if shown == "changes" then
      kept[index] = changes[name] ~= nil
    else
      kept[index] = shown == "all" or isOn(name) == (shown == "on")
    end
  end
end

-- The view the filter dropdown is for.
local filterView

-- Switches the filter dropdown to the current view's choices and its own state.
local function updateFilter()
  local view = currentView()
  if view ~= filterView then
    filterView = view
    updateKept()
    AddonListUI.ShowDropdown:GenerateMenu()
  end
end

-- Selects a set, or the result without an id.
function AddonListUI.Select(id)
  runtime.selectedSetId = id
  result = nil
  updateKept()
  AddonListUI.Refresh()
end

-- Applies the sets to this character's enabled add-ons and redraws the list.
function AddonListUI.ApplyEdits()
  ns.Events.Apply()
  AddonListUI.Refresh()
end

function AddonListUI.Refresh()
  result = nil
  ns.Tooltip.Invalidate()
  -- Sets work per character, so Blizzard's character choice only shows before setup.
  if AddonList and AddonList.Dropdown then
    AddonList.Dropdown:SetShown(not ns.Sets.IsSetUp(ns.db))
  end
  if AddonListUI.ShowDropdown then
    AddonListUI.ShowDropdown:SetShown(ns.Sets.IsSetUp(ns.db))
    updateFilter()
  end
  if AddonList then
    AddonListUI.LayoutFooter()
  end
  if AddonList and AddonList:IsShown() then
    AddonList_Update()
  end
  if ns.SetsPanel.Refresh then
    ns.SetsPanel.Refresh()
  end
end

-- How visible a checkbox's box is in the result, where a click opens the add-on's menu.
local RESULT_BOX_ALPHA = 0.4

-- A plus or minus for the add-ons in the selected set. The result has checks in faded boxes; a gray
-- check marks an add-on that can't load because the sets leave out what it needs.
local function updateCheckbox(entry, name, missing)
  local checkbox = entry.Enabled
  local checked = checkbox.CheckedTexture
  local view = currentView()
  for _, box in ipairs({ checkbox.NormalTexture, checkbox.PushedTexture }) do
    box:SetAlpha(view == "result" and RESULT_BOX_ALPHA or 1)
  end
  checked:SetAlpha(view == "set" and 0 or 1)
  local set = view == "set" and AddonListUI.SelectedSet()
  entry.alpSign:SetShown(set and set.addons[name] or false)
  if set then
    entry.alpSign:SetKind(AddonListUI.SignKind(set))
    checkbox:SetChecked(set.addons[name] or false)
  elseif view == "result" then
    checkbox:SetChecked(AddonListUI.Result().target[name] or false)
    checked:SetVertexColor(1, 1, 1)
    checked:SetDesaturated(#missing > 0)
  end
end

local CHANGE_LABELS = { enable = "Turns on after reload", disable = "Turns off after reload" }

-- Says what a reload changes, and what an add-on in the result is missing.
local function updateStatus(entry, name, missing)
  local change = AddonListUI.Result().changes[name]
  entry.Reload:SetText(change and L[CHANGE_LABELS[change]] or REQUIRES_RELOAD)
  local color = #missing > 0 and RED_FONT_COLOR or NORMAL_FONT_COLOR
  entry.Status:SetTextColor(color:GetRGB())
  if #missing > 0 then
    entry.Status:SetText(string.format(L["Needs %s"], table.concat(missing, ", ")))
    entry.Status:Show()
    entry.Reload:Hide()
  end
end

-- Adding an add-on to an additive set also adds what it requires; anything else changes only the add-on itself.
function AddonListUI.SetIncluded(set, name, included)
  if included and not set.subtractive then
    for _, related in ipairs(ns.Resolver.Related(runtime.catalog, name)) do
      ns.Sets.SetAddOn(set, related, true)
    end
  else
    ns.Sets.SetAddOn(set, name, included)
  end
end

-- Adds a row's add-on and its nested ones to the set (`included` true), takes them out (false), or resets them to their
-- default state (nil).
local function setGroupIncluded(set, treeNode, included)
  local nodes = { treeNode }
  for _, child in ipairs(treeNode.nodes) do
    nodes[#nodes + 1] = child
  end
  for _, node in ipairs(nodes) do
    local index = node:GetData().addonIndex
    local name = index and C_AddOns.GetAddOnName(index)
    if name and runtime.catalog.byName[name] then
      local include = included
      if include == nil then
        include = C_AddOns.IsAddOnDefaultEnabled(index)
      end
      AddonListUI.SetIncluded(set, name, include)
    end
  end
  AddonListUI.ApplyEdits()
end

-- The menu of an add-on or category row: every set to tick the add-on in, and the selected set's group entries.
local function openRowMenu(row)
  -- Ticking a set redraws the list, which may hand the row to another add-on while the menu is open.
  local treeNode, title = row.treeNode, row.title
  local index = treeNode:GetData().addonIndex
  local name = index and C_AddOns.GetAddOnName(index)
  local set = AddonListUI.SelectedSet()
  -- A category has nothing to change in the result.
  if not name and not set then
    return
  end
  MenuUtil.CreateContextMenu(AddonList, function(_, root)
    root:SetTag("MENU_ADDON_LIST_ENTRY")
    -- For the self-test.
    AddonListUI.menuRoot = root
    root:CreateTitle(title)
    if name then
      local ctx = ns.Game.Context()
      for _, other in ipairs(ns.db.sets) do
        local applies = ns.Conditions.Matches(other, ctx)
        local label = applies and other.name
          or GRAY_FONT_COLOR:WrapTextInColorCode(string.format(L["%s (doesn't apply)"], other.name))
        local checkbox = AddonListUI.CreateMenuCheckbox(root, label, function()
          return other.addons[name] == true
        end, function()
          AddonListUI.SetIncluded(other, name, not other.addons[name])
          AddonListUI.ApplyEdits()
        end)
        AddonListUI.AddMenuSign(checkbox, AddonListUI.SignKind(other), not applies)
      end
      root:CreateButton(L["Add to new set"], function()
        ns.SetsPanel.ShowNewSetDialog(name)
      end)
    end
    if not set then
      return
    end
    local hasChildren = #treeNode.nodes > 0
    if name and (hasChildren or not set.subtractive) then
      root:CreateDivider()
    end
    if hasChildren then
      root:CreateButton(string.format(L["Add the whole group to %s"], ns.Sets.Label(set)), function()
        setGroupIncluded(set, treeNode, true)
      end)
      root:CreateButton(string.format(L["Remove the whole group from %s"], ns.Sets.Label(set)), function()
        setGroupIncluded(set, treeNode, false)
      end)
    end
    if not set.subtractive then
      root:CreateButton(hasChildren and ADDON_LIST_RESET_ALL_TO_DEFAULT or ADDON_LIST_RESET_TO_DEFAULT, function()
        setGroupIncluded(set, treeNode, nil)
      end)
    end
  end)
end

-- Before setup, and while this character isn't managed, the checkboxes work like Blizzard's.
local function onCheckboxClick(checkbox)
  local entry = checkbox:GetParent()
  if not ns.Events.UsesSets() then
    AddonList_Enable(entry:GetID(), checkbox:GetChecked())
    return
  end
  local name = C_AddOns.GetAddOnName(entry:GetID())
  local set = AddonListUI.SelectedSet()
  -- The result has no set to change, so it asks which; only additive sets take an add-on over from others. Undo the
  -- click's own toggle.
  if not set or (IsShiftKeyDown() and set.subtractive) then
    checkbox:SetChecked(not checkbox:GetChecked())
    if not set then
      openRowMenu(entry)
    end
    return
  end
  -- Shift-click moves the add-on into the selected set and out of all other additive ones.
  if IsShiftKeyDown() then
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    ns.Sets.Move(ns.db, set, ns.Resolver.Related(runtime.catalog, name), { name })
    AddonListUI.ApplyEdits()
    return
  end
  local include = not set.addons[name]
  PlaySound(include and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
  AddonListUI.SetIncluded(set, name, include)
  AddonListUI.ApplyEdits()
end

-- Blizzard's click, except for the right-click menu while the sets decide.
local function onRowClick(row, button)
  if button == "RightButton" and ns.Events.UsesSets() then
    openRowMenu(row)
  else
    row:OnClick(button)
  end
end

-- CPU share samples per add-on, one per second while the list is open and the column is on, newest last.
local function sample()
  if not ns.db.settings.performanceColumn then
    runtime.samples = nil
    return
  end
  runtime.samples = runtime.samples or {}
  local loaded = {}
  for _, name in ipairs(runtime.catalog.names) do
    if C_AddOns.IsAddOnLoaded(name) then
      loaded[#loaded + 1] = name
    end
  end
  for name, share in pairs(ns.Performance.RecentShares(loaded)) do
    runtime.samples[name] = runtime.samples[name] or {}
    ns.Performance.Push(runtime.samples[name], share, GRAPH_POINTS)
  end
  runtime.graphScale = ns.Performance.Scale(runtime.samples, GRAPH_MIN_SCALE)
end

-- One bar per sample, newest at the right, colored by impact level, all on the same scale; the latest share as text.
local function updateGraph(entry, name)
  local graph = entry.alpGraph
  local history = runtime.samples and runtime.samples[name]
  if not ns.db.settings.performanceColumn or not C_AddOns.IsAddOnLoaded(name) or not history then
    graph:Hide()
    return
  end
  local first = GRAPH_POINTS - #history
  for index = 1, GRAPH_POINTS do
    local point = graph.points[index]
    local share = history[index - first]
    if share then
      point:SetHeight(math.max(1, ns.Performance.Height(share, runtime.graphScale) * GRAPH_HEIGHT))
      point:SetColorTexture(unpack(LEVEL_COLORS[ns.Performance.Level(share)]))
      point:Show()
    else
      point:Hide()
    end
  end
  graph.Value:SetText(ns.Performance.Format(history[#history]))
  graph:Show()
end

-- The graph sits at the row's right edge; Blizzard's status texts move left of it while the column is on.
local function layoutColumn(entry)
  local on = ns.db.settings.performanceColumn and ns.Performance.IsAvailable()
  if entry.alpColumnOn == on then
    return
  end
  entry.alpColumnOn = on
  for _, text in ipairs({ entry.Status, entry.Reload }) do
    text:ClearAllPoints()
    if on then
      text:SetPoint("RIGHT", entry.alpGraph.Value, "LEFT", -8, 0)
    else
      text:SetPoint("RIGHT", entry, "RIGHT", 0, 0)
    end
  end
end

local function createGraph(entry)
  local graph = CreateFrame("Frame", nil, entry)
  graph:SetSize(GRAPH_POINTS, GRAPH_HEIGHT)
  graph:SetPoint("RIGHT", entry, "RIGHT", -4, 0)
  local background = graph:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.5)
  graph.points = {}
  for index = 1, GRAPH_POINTS do
    local point = graph:CreateTexture(nil, "ARTWORK")
    point:SetWidth(1)
    point:SetPoint("BOTTOMLEFT", graph, "BOTTOMLEFT", index - 1, 0)
    graph.points[index] = point
  end
  graph.Value = graph:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  graph.Value:SetWidth(VALUE_WIDTH)
  graph.Value:SetJustifyH("RIGHT")
  graph.Value:SetPoint("RIGHT", graph, "LEFT", -6, 0)
  entry.alpGraph = graph
end

local function initEntry(entry, treeNode)
  local index = treeNode:GetData().addonIndex
  local name = index and C_AddOns.GetAddOnName(index)
  if not name or not runtime.catalog.byName[name] then
    return
  end
  if not entry.alpHooked then
    entry.alpHooked = true
    entry.Enabled:SetScript("OnClick", onCheckboxClick)
    -- The checkbox shows the add-on's full tooltip, with its sets highlighted.
    entry.Enabled:SetScript("OnEnter", function(checkbox)
      local owner = checkbox:GetParent()
      runtime.tooltipFromCheckbox = true
      AddonTooltip:SetOwner(owner, "ANCHOR_RIGHT", -270, 0)
      AddonTooltip_Update(owner)
      AddonTooltip:Show()
      checkbox:SetScript("OnUpdate", function()
        AddonTooltip_Update(owner)
      end)
    end)
    entry.Enabled:SetScript("OnLeave", function(checkbox)
      runtime.tooltipFromCheckbox = false
      checkbox:SetScript("OnUpdate", nil)
      AddonTooltip:Hide()
    end)
    createGraph(entry)
    entry.alpSign = AddonListUI.CreateSign(entry.Enabled, 12)
    entry.alpSign:SetPoint("CENTER")
    -- Blizzard's "Requires Reload" is wide, left-aligned and larger than the other status texts; match them.
    entry.Reload:SetFontObject("GameFontRedSmall")
    entry.Reload:SetJustifyH("RIGHT")
  end
  local target = AddonListUI.Result().target
  local missing = target and target[name] and ns.Resolver.MissingDeps(runtime.catalog, target, name) or {}
  updateCheckbox(entry, name, missing)
  updateStatus(entry, name, missing)
  layoutColumn(entry)
  updateGraph(entry, name)
end

local function refreshGraphs()
  AddonList.ScrollBox:ForEachFrame(function(entry)
    if entry.alpGraph and entry:GetID() > 0 then
      local name = C_AddOns.GetAddOnName(entry:GetID())
      if name and runtime.catalog.byName[name] then
        layoutColumn(entry)
        updateGraph(entry, name)
      end
    end
  end)
end

local GROUP_LABELS = {
  category = "By category",
  set = "By set",
  none = "Not grouped",
}

local function groupBy()
  local mode = ns.db.settings.groupBy
  -- Grouping by set needs sets.
  if mode == "set" and not ns.Sets.IsSetUp(ns.db) then
    return "category"
  end
  return mode
end

local SHOW_LABELS = { all = "All add-ons", changes = "Changes on reload" }
local IN_SET_LABELS = { on = "In this set", off = "Not in this set" }
local ENABLED_LABELS = { on = "Enabled only", off = "Disabled only" }

local function keepsRow(data)
  return kept[data.addonIndex] == true
end

-- Redraws the list after picking a filter or a grouping.
local function updateRows()
  updateKept()
  AddonList_Update()
end

function AddonListUI.SetShow(value)
  show[currentView()] = value
  AddonListUI.ShowDropdown:GenerateMenu()
  updateRows()
end

-- Opens the list on the add-ons a reload would change. The reload window comes back if some are left when it closes.
function AddonListUI.ShowChanges()
  ns.Prompt.Hide()
  ShowUIPanel(AddonList)
  runtime.returnToPrompt = true
  AddonListUI.Select(nil)
  AddonListUI.SetShow("changes")
end

-- A tree of the add-ons grouped by set or not grouped.
local function buildTree(mode)
  local filter = AddonList.SearchBox:GetText():lower()
  local catalog = runtime.catalog
  local entries = {}
  for _, name in ipairs(catalog.names) do
    local info = catalog.byName[name]
    entries[#entries + 1] = { name = name, title = info.title, group = info.group }
  end
  local function matches(entry)
    return filter == ""
      or entry.name:lower():find(filter, 1, true) ~= nil
      or (entry.title or ""):lower():find(filter, 1, true) ~= nil
  end

  local provider = CreateTreeDataProvider()
  for _, section in ipairs(ns.Grouping.Build(mode, ns.db, entries, matches, L["Not in a set"])) do
    local parent = provider
    if section.title then
      parent = provider:Insert({ category = section.title })
      parent:SetCollapsed(g_addonCategoriesCollapsed and g_addonCategoriesCollapsed[section.title])
    end
    for _, item in ipairs(section.items) do
      local node = parent:Insert({ addonIndex = catalog.byName[item.name].index })
      for _, child in ipairs(item.children) do
        node:Insert({ addonIndex = catalog.byName[child].index })
      end
    end
  end
  return provider
end

-- Replaces Blizzard's tree when grouped by set or not grouped; "category" keeps it. Then drops the rows the filter
-- hides.
local function regroup()
  if not AddonList:IsShown() then
    return
  end
  local mode = groupBy()
  local provider = mode == "category" and AddonList.ScrollBox:GetDataProvider() or buildTree(mode)
  if show[currentView()] ~= "all" then
    ns.Grouping.Prune(provider:GetRootNode(), keepsRow)
    provider:Invalidate()
  end
  if mode ~= "category" then
    AddonList.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
  end
end

local function createGroupDropdown()
  local dropdown = CreateFrame("DropdownButton", nil, AddonList, "WowStyle1DropdownTemplate")
  dropdown:SetWidth(140)
  -- At the window's right edge, level with the search box.
  dropdown:SetPoint("TOPRIGHT", AddonList, "TOPRIGHT", -10, -29)
  dropdown:SetupMenu(function(_, root)
    for _, mode in ipairs(ns.Grouping.MODES) do
      local radio = root:CreateRadio(L[GROUP_LABELS[mode]], function()
        return groupBy() == mode
      end, function()
        ns.db.settings.groupBy = mode
        updateRows()
      end)
      if mode == "set" then
        -- No sets before setup.
        radio:SetEnabled(function()
          return ns.Sets.IsSetUp(ns.db)
        end)
      end
    end
  end)
  return dropdown
end

local function createShowDropdown(groupDropdown)
  local dropdown = CreateFrame("DropdownButton", nil, AddonList, "WowStyle1DropdownTemplate")
  dropdown:SetWidth(130)
  dropdown:SetPoint("RIGHT", groupDropdown, "LEFT", -6, 0)
  dropdown:SetupMenu(function(_, root)
    local view = currentView()
    local labels = view == "set" and IN_SET_LABELS or ENABLED_LABELS
    for _, value in ipairs(ns.Grouping.SHOWN[view]) do
      root:CreateRadio(L[SHOW_LABELS[value] or labels[value]], function()
        return show[view] == value
      end, function()
        show[view] = value
        updateRows()
      end)
    end
  end)
  return dropdown
end

-- The sets panel is the left part of the AddOn List; Blizzard's content moves right by this much while it shows.
local SIDE_WIDTH = 208
-- Same as Iconic: the logo, smaller than the portrait circle, on black.
local LOGO = "Interface\\AddOns\\AddOnListPlus\\Assets\\logo"
local LOGO_SIZE = 50
-- Room for the portrait left of the CPU line in the header row.
local HEADER_LEFT = 66

-- Extra footer height, for more room above the footer buttons.
local FOOTER_EXTRA = 2
-- Space between the last row and the bottom of the list's inset, like the space above the first row.
local LIST_BOTTOM_PADDING = 4

local baseWidth
-- Blizzard regions that move with the panel, with their original anchors.
local shifted = {}

local function savePoints(region)
  local points = {}
  for index = 1, region:GetNumPoints() do
    points[index] = { region:GetPoint(index) }
  end
  shifted[#shifted + 1] = { region = region, points = points }
end

-- A region's anchor as Blizzard set it, before SetSideShown moved it.
local function originalPoint(region, wanted)
  for _, entry in ipairs(shifted) do
    if entry.region == region then
      for _, point in ipairs(entry.points) do
        if point[1] == wanted then
          return point[4], point[5]
        end
      end
    end
  end
end

-- Anchors `panel` where Blizzard's inset starts, as wide as the side.
function AddonListUI.AnchorSide(panel)
  local left, top = originalPoint(AddonList.Inset, "TOPLEFT")
  local _, bottom = originalPoint(AddonList.Inset, "BOTTOMRIGHT")
  panel:SetPoint("TOPLEFT", AddonList, "TOPLEFT", left or 4, top or -60)
  panel:SetPoint("BOTTOMRIGHT", AddonList, "BOTTOMLEFT", (left or 4) + SIDE_WIDTH - 6, (bottom or 26) + FOOTER_EXTRA)
end

-- Widens the AddOn List for the sets panel, or back to Blizzard's width.
function AddonListUI.SetSideShown(shown)
  local offset = shown and SIDE_WIDTH or 0
  AddonList:SetWidth(baseWidth + offset)
  for _, entry in ipairs(shifted) do
    entry.region:ClearAllPoints()
    for _, point in ipairs(entry.points) do
      local anchor, relativeTo, relativePoint, x, y = unpack(point)
      if relativeTo == AddonList and relativePoint:find("LEFT") then
        x = x + offset
      end
      if relativeTo == AddonList and relativePoint:find("BOTTOM") then
        y = y + FOOTER_EXTRA
        if entry.region == AddonList.ScrollBox then
          y = y + LIST_BOTTOM_PADDING
        end
      end
      entry.region:SetPoint(anchor, relativeTo, relativePoint, x, y)
    end
  end
  AddonList.SearchBox:ClearAllPoints()
  -- Centered under the title, which Blizzard centers in the title bar right of the portrait (TitleContainer).
  local titleBar = AddonList.TitleContainer or AddonList
  AddonList.SearchBox:SetPoint("TOP", titleBar, "TOP", 0, titleBar == AddonList and -31 or -30)
  AddonList.EnableAllButton:ClearAllPoints()
  AddonList.EnableAllButton:SetPoint("BOTTOMLEFT", AddonList, "BOTTOMLEFT", shown and offset or 7, 4)
end

-- Enable All and Disable All only show while the checkboxes work like Blizzard's; the out-of-date checkbox takes
-- their place otherwise.
function AddonListUI.LayoutFooter()
  local usesSets = ns.Events.UsesSets()
  AddonList.EnableAllButton:SetShown(not usesSets)
  AddonList.DisableAllButton:SetShown(not usesSets)
  AddonList.ForceLoad:ClearAllPoints()
  if usesSets then
    AddonList.ForceLoad:SetPoint("LEFT", AddonList.EnableAllButton, "LEFT", 2, 0)
  else
    AddonList.ForceLoad:SetPoint("LEFT", AddonList.DisableAllButton, "RIGHT", 10, 0)
  end
end

-- One window: the logo portrait, the add-on's name as title and a settings gear, like Iconic.
-- Shows the logo in a ButtonFrameTemplate frame's portrait and the add-on's name as its title.
function AddonListUI.Brand(frame)
  ButtonFrameTemplate_ShowPortrait(frame)
  local portrait = frame:GetPortrait()
  portrait:SetColorTexture(0, 0, 0, 1)
  local logo = portrait:GetParent():CreateTexture(nil, "OVERLAY", nil, 1)
  logo:SetTexture(LOGO)
  logo:SetSize(LOGO_SIZE, LOGO_SIZE)
  logo:SetPoint("CENTER", portrait, "CENTER", 0, 2)
  frame:SetTitle(L["AddOn List+"])
end

local function brandFrame()
  AddonListUI.Brand(AddonList)

  local settings = ns.SettingsPage.CreateButton(AddonList)
  settings:SetPoint("RIGHT", AddonList.CloseButton, "LEFT", -2, 0)
  settings:SetFrameLevel(AddonList.CloseButton:GetFrameLevel())
end

-- Search on the left, then the filter (the character dropdown before setup) and Group by; "Load out of date
-- AddOns" moves to the footer and the settings.
-- Blizzard's "AddOn Usage" block becomes one small line of totals at the left of the header row, level with the
-- search box; the block itself collapses so the list starts right below the header.
local SUMMARY_HEIGHT = 1
local usageLine

local function compactUsage()
  local usage = AddonList.Performance
  if not usage or not AddonList.GetOverallMetric then
    return
  end
  usage:SetHeight(SUMMARY_HEIGHT)
  for _, region in ipairs({ usage.Header, usage.Current, usage.Average, usage.Peak, usage.Divider }) do
    region:Hide()
  end
  local line = AddonList:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  line:SetPoint("LEFT", AddonList, "TOPLEFT", HEADER_LEFT, -42)
  line:SetPoint("RIGHT", AddonList.SearchBox, "LEFT", -12, 0)
  line:SetJustifyH("LEFT")
  usageLine = line
end

-- "CPU 1% · avg 2% · peak 49%", red where Blizzard warns.
local function updateUsage()
  local usage = AddonList.Performance
  local line = usageLine
  if line and not usage:IsShown() then
    -- Blizzard hides its block when the profiler is off.
    line:SetText("")
  end
  if not line or not usage:IsShown() then
    return
  end
  local metrics = {
    { L["CPU %s"], Enum.AddOnProfilerMetric.RecentAverageTime },
    { L["avg %s"], Enum.AddOnProfilerMetric.SessionAverageTime },
    { L["peak %s"], Enum.AddOnProfilerMetric.PeakTime },
  }
  local parts = {}
  for _, metric in ipairs(metrics) do
    local text, warning = AddonList:GetOverallMetric(metric[1], metric[2])
    if text and text ~= "" then
      parts[#parts + 1] = warning and RED_FONT_COLOR:WrapTextInColorCode(text) or text
    end
  end
  line:SetText(table.concat(parts, "  \194\183  "))
end

local function layoutControls()
  brandFrame()
  compactUsage()
  baseWidth = AddonList:GetWidth()
  for _, region in ipairs({ AddonList.Inset, AddonList.Performance, AddonList.ScrollBox }) do
    savePoints(region)
  end

  local groupDropdown = createGroupDropdown()
  AddonListUI.ShowDropdown = createShowDropdown(groupDropdown)
  if AddonList.Dropdown then
    AddonList.Dropdown:ClearAllPoints()
    AddonList.Dropdown:SetPoint("RIGHT", groupDropdown, "LEFT", -6, 0)
  end

  AddonList.ForceLoad:SetSize(24, 24)
  AddonListUI.SetSideShown(false)
end

function AddonListUI.Setup()
  if not AddonList or not AddonList_InitAddon then
    return
  end

  hooksecurefunc("AddonList_InitAddon", initEntry)
  hooksecurefunc("AddonList_Update", regroup)
  -- The search box calls the original AddonList_Update, which the hook above doesn't see.
  AddonList.SearchBox:HookScript("OnTextChanged", regroup)
  -- Add-on and category rows alike.
  ScrollUtil.AddAcquiredFrameCallback(AddonList.ScrollBox, function(_, row, _, new)
    if new then
      row:SetScript("OnClick", onRowClick)
    end
  end, AddonList)
  layoutControls()

  AddonList:HookScript("OnShow", function()
    runtime.snapshot = ns.Sets.Snapshot(ns.db)
    runtime.saving = false
    runtime.selectedSetId = nil
    runtime.returnToPrompt = false
    -- The game's checks, name colors and Okay button go by the enabled add-ons; Cancel takes this back.
    ns.Events.Apply()
    -- Offered only while it blocks an add-on; it stays until the list closes, so a click can be undone.
    AddonList.ForceLoad:SetShown(C_AddOns.IsAddonVersionCheckEnabled() and AddonList_HasOutOfDate())
    -- The graphs start fresh with a first sample each time the list opens.
    runtime.samples = nil
    sample()
    updateUsage()
    AddonListUI.Refresh()
  end)

  -- Okay keeps the set edits; any other way of closing drops them, like Blizzard drops the checkbox changes.
  AddonList.OkayButton:HookScript("PreClick", function()
    runtime.saving = true
  end)
  AddonList:HookScript("OnHide", function()
    if not runtime.saving and runtime.snapshot then
      ns.Sets.Restore(ns.db, runtime.snapshot)
    end
    -- Okay reloads the UI right after this when add-ons changed.
    local reloading = runtime.saving and AddonList.shouldReload
    runtime.snapshot = nil
    runtime.saving = false
    -- Blizzard draws the list before the OnShow above refreshes it.
    result = nil
    resetShow()
    AddonListUI.ShowDropdown:GenerateMenu()
    if runtime.returnToPrompt and not reloading then
      -- A frame later, so the Escape that closed the list doesn't close the reload window too.
      C_Timer.After(0, ns.Events.PromptChanges)
    end
  end)

  -- This add-on stays on, so there is a way back.
  AddonList.DisableAllButton:HookScript("OnClick", function()
    C_AddOns.EnableAddOn(ADDON_NAME, ns.Game.Character())
    AddonList_Update()
  end)

  local elapsed = 0
  AddonList:HookScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= SAMPLE_INTERVAL then
      elapsed = 0
      sample()
      ns.Tooltip.Invalidate()
      refreshGraphs()
      updateUsage()
    end
  end)
end

AddonListUI.LEVEL_COLORS = LEVEL_COLORS
-- For the screenshot tour.
AddonListUI.Sample = sample
AddonListUI.GRAPH_POINTS = GRAPH_POINTS
