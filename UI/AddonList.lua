local ADDON_NAME, ns = ...

local L = ns.L

-- Hooks into the game's AddOn List: its checkboxes edit the selected set, a gray check marks add-ons another set
-- includes, and a bar on the right shows each add-on's performance impact.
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

function AddonListUI.SelectedSet()
  local db = ns.db
  return ns.Sets.Find(db, runtime.selectedSetId) or ns.Sets.Sorted(db)[1]
end

-- The set selected when the list opens: the first by name, nil while there are none.
function AddonListUI.FirstSetId()
  local first = ns.Sets.Sorted(ns.db)[1]
  return first and first.id
end

function AddonListUI.Select(id)
  runtime.selectedSetId = id
  AddonListUI.Refresh()
end

-- Applies the sets to this character's enabled add-ons and redraws the list.
function AddonListUI.ApplyEdits()
  ns.Events.Apply()
  AddonListUI.Refresh()
end

function AddonListUI.Refresh()
  ns.Tooltip.Invalidate()
  -- Sets work per character, so Blizzard's character choice only shows before setup.
  if AddonList and AddonList.Dropdown then
    AddonList.Dropdown:SetShown(not ns.Sets.IsSetUp(ns.db))
  end
  if AddonList and AddonList:IsShown() then
    AddonList_Update()
  end
  if ns.SetsPanel.Refresh then
    ns.SetsPanel.Refresh()
  end
end

local function updateCheckbox(entry, name)
  if not ns.Sets.IsSetUp(ns.db) then
    return
  end
  local set = AddonListUI.SelectedSet()
  local checkbox = entry.Enabled
  local checked = checkbox.CheckedTexture
  if set.addons[name] then
    checkbox:SetChecked(true)
    checked:SetDesaturated(false)
    checked:SetVertexColor(1, 1, 1)
    return
  end
  local others = ns.Sets.Containing(ns.db, name, set)
  checkbox:SetChecked(#others > 0)
  checked:SetDesaturated(true)
end

-- Including an add-on also includes what it requires; excluding it leaves the rest of the set alone.
local function setIncluded(set, name, included)
  if included then
    for _, related in ipairs(ns.Resolver.Related(runtime.catalog, name)) do
      ns.Sets.SetAddOn(set, related, true)
    end
  else
    ns.Sets.SetAddOn(set, name, false)
  end
end

-- Before setup the checkboxes work like Blizzard's.
local function onCheckboxClick(checkbox)
  local entry = checkbox:GetParent()
  if not ns.Sets.IsSetUp(ns.db) then
    AddonList_Enable(entry:GetID(), checkbox:GetChecked())
    return
  end
  local name = C_AddOns.GetAddOnName(entry:GetID())
  local set = AddonListUI.SelectedSet()
  -- Shift-click moves the add-on into the selected set and out of all others.
  if IsShiftKeyDown() then
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    ns.Sets.Move(ns.db, set, ns.Resolver.Related(runtime.catalog, name), { name })
    AddonListUI.ApplyEdits()
    return
  end
  local include = not set.addons[name]
  PlaySound(include and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
  setIncluded(set, name, include)
  AddonListUI.ApplyEdits()
end

-- Replaces Blizzard's SetEnabledAll on list rows, behind the context menu's group and reset entries: `enabled` true
-- or false includes or excludes the row's add-on and its nested ones, nil resets them to their default state.
local function setEnabledAll(row, enabled)
  if not ns.Sets.IsSetUp(ns.db) then
    AddonListNodeMixin.SetEnabledAll(row, enabled)
    return
  end
  local set = AddonListUI.SelectedSet()
  local nodes = { row.treeNode }
  for _, child in ipairs(row.treeNode.nodes) do
    nodes[#nodes + 1] = child
  end
  for _, node in ipairs(nodes) do
    local index = node:GetData().addonIndex
    local name = index and C_AddOns.GetAddOnName(index)
    if name and runtime.catalog.byName[name] then
      local included = enabled
      if included == nil then
        included = C_AddOns.IsAddOnDefaultEnabled(index)
      end
      setIncluded(set, name, included)
    end
  end
  AddonListUI.ApplyEdits()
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
    -- Blizzard's "Requires Reload" is wide, left-aligned and larger than the other status texts; match them.
    entry.Reload:SetFontObject("GameFontRedSmall")
    entry.Reload:SetJustifyH("RIGHT")
  end
  updateCheckbox(entry, name)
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

local function setAll(included)
  if not ns.Sets.IsSetUp(ns.db) then
    if included then
      AddonList_EnableAll()
    else
      AddonList_DisableAll()
    end
    return
  end
  local set = AddonListUI.SelectedSet()
  for _, name in ipairs(runtime.catalog.names) do
    if name ~= ADDON_NAME then
      ns.Sets.SetAddOn(set, name, included)
    end
  end
  AddonListUI.ApplyEdits()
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

-- Replaces Blizzard's tree with one grouped by set or not grouped; "category" keeps Blizzard's.
local function regroup()
  local mode = groupBy()
  if mode == "category" or not AddonList:IsShown() then
    return
  end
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
  AddonList.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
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
        AddonList_Update()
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

-- The sets panel is the left part of the AddOn List; Blizzard's content moves right by this much while it shows.
local SIDE_WIDTH = 180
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

-- Search on the left, then Group by and the character dropdown (before setup only); "Load out of date AddOns" moves
-- to the footer.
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
    if region then
      savePoints(region)
    end
  end

  local groupDropdown = createGroupDropdown()
  if AddonList.Dropdown then
    AddonList.Dropdown:ClearAllPoints()
    AddonList.Dropdown:SetPoint("RIGHT", groupDropdown, "LEFT", -6, 0)
  end

  local forceLoad = AddonList.ForceLoad
  if forceLoad then
    forceLoad:ClearAllPoints()
    forceLoad:SetSize(24, 24)
    forceLoad:SetPoint("LEFT", AddonList.DisableAllButton, "RIGHT", 10, 0)
  end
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
  -- Add-on and category rows alike: their context menus call SetEnabledAll.
  ScrollUtil.AddAcquiredFrameCallback(AddonList.ScrollBox, function(_, row, _, new)
    if new then
      row.SetEnabledAll = setEnabledAll
    end
  end, AddonList)
  layoutControls()

  AddonList:HookScript("OnShow", function()
    runtime.snapshot = ns.Sets.Snapshot(ns.db)
    runtime.saving = false
    runtime.selectedSetId = AddonListUI.FirstSetId()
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
    runtime.snapshot = nil
    runtime.saving = false
  end)

  AddonList.EnableAllButton:SetScript("OnClick", function()
    setAll(true)
  end)
  AddonList.DisableAllButton:SetScript("OnClick", function()
    setAll(false)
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
