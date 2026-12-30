local ADDON_NAME, ns = ...

local L = ns.L

-- Maintainer tool behind /alp test: clicks through the set menu, the Manage checkbox, the filter and the reload window
-- in the running game with example sets, prints what passed, then restores the player's sets and add-ons. The packager
-- strips it from releases.
local SelfTest = {}
ns.SelfTest = SelfTest

local runtime = ns.runtime

local SET_NAME = "Self-test"
-- Lets the game draw a change, and the menu rebuild itself, before looking at it.
local SETTLE = 0.4
-- Layout rounds to pixels.
local TOLERANCE = 1.5
local ENCHANTING, LEATHERWORKING = 333, 165

-- The player's data while a test runs, nil otherwise.
local saved
local passed, failed

local function wait()
  coroutine.yield()
end

local function check(label, ok, detail)
  if ok then
    passed = passed + 1
    return
  end
  failed = failed + 1
  ns.Print(RED_FONT_COLOR:WrapTextInColorCode("FAIL") .. " " .. label .. (detail and " (" .. detail .. ")" or ""))
end

-- Lua errors already reported in this run, by message.
local seenErrors

-- Counts a Lua error as a failure, once, if this add-on is involved.
local function onLuaError(message, stack)
  message = tostring(message)
  local involved = message:find(ADDON_NAME, 1, true) or (stack and stack:find(ADDON_NAME, 1, true))
  if involved and not seenErrors[message] then
    seenErrors[message] = true
    check("Lua error", false, message)
  end
end

local originalHandler

-- BugGrabber blocks other error handlers but announces each error; without it, the game's handler is wrapped.
local function watchErrors()
  seenErrors = {}
  if BugGrabber then
    EventRegistry:RegisterCallback("BugGrabber.BugGrabbed", function(_, id)
      local grabbed = BugGrabber:GetErrorByID(id)
      onLuaError(grabbed.message, grabbed.stack)
    end, SelfTest)
    return
  end
  originalHandler = geterrorhandler()
  seterrorhandler(function(message)
    onLuaError(message, debugstack(2))
    return originalHandler(message)
  end)
end

local function unwatchErrors()
  if BugGrabber then
    EventRegistry:UnregisterCallback("BugGrabber.BugGrabbed", SelfTest)
  else
    seterrorhandler(originalHandler)
  end
end

local function near(a, b)
  return a ~= nil and b ~= nil and math.abs(a - b) <= TOLERANCE
end

-- Fails with both numbers when they differ.
local function checkSame(label, before, now)
  check(label, near(before, now), string.format("%.1f before, %.1f now", before or -1, now or -1))
end

local function sameEnabled(expected)
  local enabled = ns.Game.Enabled(runtime.catalog)
  for _, name in ipairs(runtime.catalog.names) do
    if (expected[name] or false) ~= (enabled[name] or false) then
      return false, name
    end
  end
  return true
end

local function openMenu()
  return Menu.GetManager():GetOpenMenu()
end

local function closeList()
  Menu.GetManager():CloseMenus()
  if AddonList:IsShown() then
    HideUIPanel(AddonList)
  end
end

-- Default takes the running add-ons but one, the example set that one, so both match what is running.
local function stage()
  closeList()
  ns.Prompt.Hide()
  ns.Game.Apply(runtime.catalog, runtime.running)
  C_AddOns.SaveAddOns()
  local db = ns.db
  db.sets, db.nextSetId, db.unmanaged = {}, 1, {}
  db.settings.syncMode = "ask"
  runtime.declined = {}
  local default = ns.Sets.CreateDefault(db)
  local set = ns.Sets.Create(db, SET_NAME)
  for name in pairs(runtime.running) do
    if name ~= ADDON_NAME then
      local target = next(set.addons) and default or set
      target.addons[name] = true
    end
  end
end

-- Opens the AddOn List and the example set's menu.
local function showMenu()
  if not AddonList:IsShown() then
    ShowUIPanel(AddonList)
    wait()
  end
  local set = ns.Sets.FindByName(ns.db, SET_NAME)
  ns.SetsPanel.OpenMenu(set)
  wait()
  return set, openMenu()
end

-- The first entry below `parent` whose text is `text`, or contains it with `partly`.
local function find(parent, text, partly)
  local found
  MenuUtil.TraverseMenu(parent, function(element)
    local label = MenuUtil.GetElementText(element)
    if label and (label == text or (partly and label:find(text, 1, true))) then
      found = element
      return true
    end
  end)
  return found
end

local function click(element, name)
  if not element then
    error("no menu entry " .. name)
  end
  element:Pick(MenuInputContext.MouseButton, "LeftButton")
  wait()
end

local function clickRoot(text)
  click(find(ns.SetsPanel.menuRoot, text), text)
end

-- A hidden text to measure with, not limited to any size yet.
local function ruler(font)
  SelfTest.ruler = SelfTest.ruler or UIParent:CreateFontString()
  SelfTest.ruler:Hide()
  SelfTest.ruler:SetFontObject(font)
  SelfTest.ruler:SetSize(0, 0)
  return SelfTest.ruler
end

local function textWidth(text, font)
  local measure = ruler(font)
  measure:SetText(text)
  return measure:GetStringWidth()
end

-- How tall a wrapping text has to be to show completely at its width.
local function wrappedHeight(fontString)
  local measure = ruler(fontString:GetFontObject())
  measure:SetWordWrap(true)
  measure:SetWidth(fontString:GetWidth())
  measure:SetText(fontString:GetText())
  wait()
  return measure:GetStringHeight()
end

local TESTS = {}

TESTS[#TESTS + 1] = {
  "Conditions",
  function()
    local _, menu = showMenu()
    local left, top = menu:GetLeft(), menu:GetTop()
    clickRoot(L["Guilds"])
    clickRoot(L["Characters"])
    local menus = ns.SetsPanel.conditionMenus
    check("added conditions stay listed while empty", menus.guild and menus.character)
    checkSame("the menu stays in place (left)", left, openMenu() and openMenu():GetLeft())
    checkSame("the menu stays in place (top)", top, openMenu() and openMenu():GetTop())
    Menu.GetManager():CloseMenus()
    showMenu()
    menus = ns.SetsPanel.conditionMenus
    check("empty conditions are gone after closing", not menus.guild and not menus.character)
  end,
}

TESTS[#TESTS + 1] = {
  "Menu width",
  function()
    local set = showMenu()
    clickRoot(L["Professions"])
    local submenu = ns.SetsPanel.conditionMenus.profession
    -- Entries run their initializers again on each refresh, which hands over the submenu and the summary's text.
    local frame, summary
    find(submenu, L["Remove condition"]):AddInitializer(function(_, _, owner)
      frame = owner
    end)
    find(submenu, L["Nothing ticked: applies to all."]):AddInitializer(function(owner)
      summary = owner.fontString
    end)
    click(find(submenu, L["All except these"]), "All except these")
    check("the condition is turned around", ns.Conditions.IsExcept(set, "profession"))
    check("the submenu stays open", frame and frame:IsVisible())
    if not frame then
      return
    end
    local rootWidth, width = openMenu():GetWidth(), frame:GetWidth()
    for _, id in ipairs({ ENCHANTING, LEATHERWORKING }) do
      local name = C_TradeSkillUI.GetTradeSkillDisplayName(id)
      click(find(submenu, name, true), name)
    end
    check("both professions are ticked", ns.Conditions.Count(set, "profession") == 2)
    checkSame("the menu keeps its width", rootWidth, openMenu() and openMenu():GetWidth())
    checkSame("the submenu keeps its width", width, frame:GetWidth())
    local needed = wrappedHeight(summary)
    check(
      "the summary shows all its text",
      not summary:IsTruncated() and summary:GetHeight() + TOLERANCE >= needed,
      string.format(
        "height %.1f, needs %.1f, %d lines of %.1f, cut off: %s",
        summary:GetHeight(),
        needed,
        summary:GetNumLines(),
        summary:GetLineHeight(),
        tostring(summary:IsTruncated())
      )
    )
    click(find(submenu, L["Remove condition"]), "Remove condition")
    check("Remove condition removes it", not ns.SetsPanel.conditionMenus.profession and not set.conditions.profession)
  end,
}

TESTS[#TESTS + 1] = {
  "Override",
  function()
    local set, menu = showMenu()
    local character = ns.Game.CharacterName()
    local override = string.format(L["Override for %s"], ns.Game.PlayerLabel())
    local left, top = menu:GetLeft(), menu:GetTop()
    check("no choice without an override", not find(ns.SetsPanel.menuRoot, L["Always on"]))
    clickRoot(override)
    check("the override starts as the opposite", ns.Sets.Override(set, character) == "off")
    clickRoot(L["Always on"])
    check("Always on is saved", ns.Sets.Override(set, character) == "on")
    check("the menu stays open", openMenu() ~= nil)
    checkSame("the menu stays in place (left)", left, openMenu() and openMenu():GetLeft())
    checkSame("the menu stays in place (top)", top, openMenu() and openMenu():GetTop())
    clickRoot(override)
    check("unticking removes the override", not ns.Sets.Override(set, character))
    check("the choice is gone again", not find(ns.SetsPanel.menuRoot, L["Always on"]))
    clickRoot(L["On for all characters"])
    check("switched off, the conditions are hidden", not find(ns.SetsPanel.menuRoot, L["Only when"]))
  end,
}

TESTS[#TESTS + 1] = {
  "Manage",
  function()
    local before = ns.Game.Enabled(runtime.catalog)
    ShowUIPanel(AddonList)
    wait()
    local panel = AddOnListPlusSetsPanel
    check("Enable All and Disable All are hidden", not AddonList.DisableAllButton:IsShown())
    panel.Manage.Check:Click()
    wait()
    check("the character isn't managed", not ns.Events.UsesSets())
    check("the sets are dimmed", panel.ScrollBox:GetAlpha() < 1 and panel.Cover:IsShown())
    check("New set is off", not panel.NewButton:IsEnabled())
    check(
      "Enable All and Disable All show",
      AddonList.EnableAllButton:IsShown() and AddonList.DisableAllButton:IsShown()
    )
    check("unticking changes no add-on", sameEnabled(before))
    AddonList.DisableAllButton:Click()
    wait()
    check("Disable All leaves only this add-on", sameEnabled({ [ADDON_NAME] = true }))
    AddonList.CancelButton:Click()
    wait()
    check("Cancel manages the character again", ns.Events.UsesSets())
    local same, name = sameEnabled(before)
    check("Cancel brings the add-ons back", same, name)
  end,
}

-- Whether each row left in the list `fits` or has such a row below it, and how many rows there are.
local function rowsMatch(fits)
  local rows, matching = 0, true
  local function visit(node)
    local index = node:GetData().addonIndex
    local matches = index ~= nil and fits(C_AddOns.GetAddOnName(index)) == true
    for _, child in ipairs(node:GetNodes()) do
      matches = visit(child) or matches
    end
    rows = rows + (index and 1 or 0)
    matching = matching and matches
    return matches
  end
  for _, node in ipairs(AddonList.ScrollBox:GetDataProvider():GetChildrenNodes()) do
    visit(node)
  end
  return matching, rows
end

local function isEnabled(name)
  return ns.Game.IsEnabled(name)
end

local function isDisabled(name)
  return not ns.Game.IsEnabled(name)
end

-- The first visible row of an installed add-on other than this one, and the add-on's name.
local function anyRow()
  local row, name
  AddonList.ScrollBox:ForEachFrame(function(frame)
    local addon = frame.Enabled and C_AddOns.GetAddOnName(frame:GetID())
    if not row and addon and addon ~= ADDON_NAME and runtime.catalog.byName[addon] then
      row, name = frame, addon
    end
  end)
  return row, name
end

TESTS[#TESTS + 1] = {
  "Adding and removing",
  function()
    local set = showMenu()
    local name = next(set.addons)
    local panel = AddOnListPlusSetsPanel
    check("the list opens on the result", not ns.AddonListUI.SelectedSet() and panel.Result.Marker:IsShown())
    check("the result has the set's add-on", ns.AddonListUI.Result().target[name])
    clickRoot(L["Subtractive"])
    check("the set is subtractive", set.subtractive)
    check("the result lacks its add-on", not ns.AddonListUI.Result().target[name] and isDisabled(name))
    check("it can't take new add-ons", not find(ns.SetsPanel.menuRoot, L["Add new add-ons automatically"]))
    clickRoot(L["Additive"])
    check("the result has its add-on again", ns.AddonListUI.Result().target[name] and isEnabled(name))
    check("the sets end above the result", panel.ListArea:GetBottom() >= panel.Result:GetTop())
  end,
}

TESTS[#TESTS + 1] = {
  "New set",
  function()
    ShowUIPanel(AddonList)
    wait()
    local panel = AddOnListPlusSetsPanel
    local form = panel.NewSetForm
    -- Creates a set through the window, after picking an option if one is given.
    local function create(name, option)
      panel.NewButton:Click()
      wait()
      check("the form shows", form:IsVisible())
      check("adding is preselected", form.options[1].Radio:GetChecked() and not form.options[2].Radio:GetChecked())
      local dialog = form:GetParent()
      check("the name comes before the type", form.Name:GetBottom() >= form.options[1]:GetTop())
      local gap = form.options[2].Description:GetBottom() - dialog:GetButton1():GetTop()
      check("the last option has room above the buttons", gap >= 14, string.format("%.1f", gap))
      if option then
        form.options[option]:Click()
      end
      form.Name:SetText(name)
      dialog:GetButton1():Click()
      wait()
      return ns.Sets.FindByName(ns.db, name)
    end
    local less = create("Self-test less", 2)
    check("the set removes add-ons", less and less.subtractive)
    check("the new set is selected", ns.AddonListUI.SelectedSet() == less)
    local more = create("Self-test more")
    check("the next set adds add-ons", more and not more.subtractive)
    check("a new set is empty", more and not next(more.addons))
    ns.AddonListUI.Select(nil)
    wait()
    local row, name = anyRow()
    row:Click("RightButton")
    wait()
    click(find(ns.AddonListUI.menuRoot, L["Add to new set"]), "Add to new set")
    form.Name:SetText("Self-test add-on")
    form:GetParent():GetButton1():Click()
    wait()
    local with = ns.Sets.FindByName(ns.db, "Self-test add-on")
    check("Add to new set creates the set with the add-on", with and with.addons[name])
    -- Pressing the button again while the window is open.
    panel.NewButton:Click()
    panel.NewButton:Click()
    wait()
    check("the form survives a second click", form:IsVisible())
    form:GetParent():Hide()
  end,
}

TESTS[#TESTS + 1] = {
  "Rows",
  function()
    ShowUIPanel(AddonList)
    wait()
    local set = ns.Sets.FindByName(ns.db, SET_NAME)
    local row, name = anyRow()
    local listed, checked = set.addons[name], row.Enabled:GetChecked()
    row.Enabled:Click()
    check("a click in the result changes nothing", row.Enabled:GetChecked() == checked and set.addons[name] == listed)
    wait()
    check("a click in the result opens the row menu", openMenu() ~= nil)
    Menu.GetManager():CloseMenus()
    row:Click("RightButton")
    wait()
    click(find(ns.AddonListUI.menuRoot, SET_NAME, true), SET_NAME)
    check("the row menu changes a set", set.addons[name] ~= listed)
    check("the row menu stays open", openMenu() ~= nil)
    Menu.GetManager():CloseMenus()
    ns.AddonListUI.Select(set.id)
    wait()
    row, name = anyRow()
    listed = set.addons[name]
    check("the sign marks the set's add-ons", row.alpSign:IsShown() == (listed == true))
    row.Enabled:Click()
    wait()
    check("a click changes the selected set", set.addons[name] ~= listed)
  end,
}

TESTS[#TESTS + 1] = {
  "Filter",
  function()
    ShowUIPanel(AddonList)
    local all
    for _, mode in ipairs(ns.Grouping.MODES) do
      ns.db.settings.groupBy = mode
      ns.AddonListUI.SetShow("all")
      wait()
      all = select(2, rowsMatch(isEnabled))
      ns.AddonListUI.SetShow("on")
      wait()
      local matching, rows = rowsMatch(isEnabled)
      check("enabled only, grouping " .. mode, matching and rows > 0 and rows <= all, rows .. " of " .. all)
      ns.AddonListUI.SetShow("off")
      wait()
      check("disabled only, grouping " .. mode, (rowsMatch(isDisabled)))
      local set = ns.Sets.FindByName(ns.db, SET_NAME)
      ns.AddonListUI.Select(set.id)
      ns.AddonListUI.SetShow("on")
      wait()
      matching, rows = rowsMatch(function(name)
        return set.addons[name]
      end)
      check("in this set, grouping " .. mode, matching and rows > 0)
      ns.AddonListUI.Select(nil)
      wait()
      check("the result keeps its own filter, grouping " .. mode, (rowsMatch(isDisabled)))
    end
    check(
      "the filter doesn't cover the search box",
      AddonList.SearchBox:GetRight() < ns.AddonListUI.ShowDropdown:GetLeft()
    )
    closeList()
    ShowUIPanel(AddonList)
    wait()
    check("reopening shows all add-ons", select(2, rowsMatch(isEnabled)) == all)
  end,
}

TESTS[#TESTS + 1] = {
  "Reload window",
  function()
    AddOnListPlus.SetOverride(SET_NAME, false)
    ns.Events.Check(false)
    wait()
    local prompt = AddOnListPlusPrompt
    check("it opens when add-ons differ", prompt and prompt:IsShown())
    check("it has no hint while a set applies", not prompt.Hint:IsShown())
    prompt.List:Click()
    wait()
    local changes = ns.Sync.ByName(ns.Events.PendingChanges())
    local matching, rows = rowsMatch(function(name)
      return changes[name] ~= nil
    end)
    check("Show in list shows only the changes", AddonList:IsShown() and matching and rows > 0)
    closeList()
    wait()
    check("it comes back when the list closes", prompt:IsShown())
    prompt.Later:Click()
    ns.Events.Check(false)
    wait()
    check("Later keeps it closed", not prompt:IsShown())
    AddOnListPlus.SetOverride("Default", false)
    ns.Events.Check(false)
    wait()
    check("it opens again for other changes", prompt:IsShown())
    check("it explains that no set applies", prompt.Hint:IsShown())
    check(
      "the text buttons don't overlap",
      prompt.Stop:GetRight() < prompt.List:GetLeft(),
      string.format("%.1f, %.1f", prompt.Stop:GetRight(), prompt.List:GetLeft())
    )
    prompt.Stop:Click()
    ns.Events.Check(false)
    wait()
    check("Don't manage closes it for good", not prompt:IsShown() and not ns.Events.UsesSets())
    local same, name = sameEnabled(runtime.running)
    check("Don't manage keeps the running add-ons", same, name)
  end,
}

-- Whether the longer texts fit in one language. The font must have the language's characters.
local function testTexts(locale)
  return function()
    ns.locale = locale
    ShowUIPanel(AddonList)
    ns.AddonListUI.Refresh()
    wait()
    local panel = AddOnListPlusSetsPanel
    local name = UnitName("player")
    check("the Manage label fits", not panel.Manage.Label:IsTruncated())
    check("at least three sets are visible", panel.ListArea:GetHeight() >= 100, tostring(panel.ListArea:GetHeight()))
    for _, key in ipairs({ "On for %s", "Off for %s" }) do
      local width = textWidth(string.format(L[key], name), "GameFontDisableSmall")
      check(key .. " fits below a set", width <= panel.ListArea:GetWidth() - 34, tostring(width))
    end
    local stop = textWidth(string.format(L["Don't manage %s"], name), "GameFontDisableSmall")
    -- The reload window is 530 wide, with 310 for its three buttons.
    check("Don't manage fits in the reload window", stop + 16 < 220, tostring(stop))
  end
end

TESTS[#TESTS + 1] = { "Texts", testTexts(ns.locale) }
TESTS[#TESTS + 1] = { "German texts", testTexts("deDE") }

-- Puts the player's sets, settings and add-ons back.
local function restore()
  local db = ns.db
  db.sets, db.nextSetId, db.unmanaged = saved.sets, saved.nextSetId, saved.unmanaged
  db.settings.syncMode, db.settings.groupBy = saved.syncMode, saved.groupBy
  runtime.declined = saved.declined
  -- Otherwise closing the AddOn List would bring the example sets back.
  runtime.snapshot = nil
  ns.locale = saved.locale
  ns.Game.Apply(runtime.catalog, saved.enabled)
  C_AddOns.SaveAddOns()
  saved = nil
end

-- A reload or logout in the middle must not save the example sets.
local guard = CreateFrame("Frame")
guard:RegisterEvent("PLAYER_LOGOUT")
guard:SetScript("OnEvent", function()
  if saved then
    restore()
  end
end)

local function finish()
  closeList()
  ns.Prompt.Hide()
  restore()
  ns.AddonListUI.Refresh()
  unwatchErrors()
  local summary = string.format("self-test: %d checks passed, %d failed.", passed, failed)
  ns.Print((failed == 0 and GREEN_FONT_COLOR or RED_FONT_COLOR):WrapTextInColorCode(summary))
end

local function runTest(index)
  local test = TESTS[index]
  if not test then
    return finish()
  end
  local failedBefore = failed
  local thread = coroutine.create(function()
    stage()
    test[2]()
  end)
  local function step()
    -- A reload or logout ended the run.
    if not saved then
      return
    end
    local ok, problem = coroutine.resume(thread)
    if not ok then
      check(test[1], false, tostring(problem))
    elseif coroutine.status(thread) ~= "dead" then
      return C_Timer.After(SETTLE, step)
    end
    ns.locale = saved.locale
    if failed == failedBefore then
      ns.Print(GREEN_FONT_COLOR:WrapTextInColorCode("ok") .. " " .. test[1])
    end
    runTest(index + 1)
  end
  step()
end

function SelfTest:Run()
  if saved then
    return ns.Print("the self-test is already running.")
  end
  if InCombatLockdown() then
    return ns.Print("the self-test can't run in combat.")
  end
  local others = 0
  for name in pairs(runtime.running) do
    others = others + (name ~= ADDON_NAME and 1 or 0)
  end
  if others < 2 then
    return ns.Print("the self-test needs at least two other enabled add-ons.")
  end
  closeList()
  local db = ns.db
  saved = {
    sets = db.sets,
    nextSetId = db.nextSetId,
    unmanaged = db.unmanaged,
    syncMode = db.settings.syncMode,
    groupBy = db.settings.groupBy,
    declined = runtime.declined,
    locale = ns.locale,
    enabled = ns.Game.Enabled(runtime.catalog),
  }
  passed, failed = 0, 0
  watchErrors()
  ns.Print("self-test running, keep the mouse off the window.")
  runTest(1)
end
