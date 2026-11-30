local ADDON_NAME, ns = ...

local L = ns.L

-- The reload window shown when the loaded add-ons don't match the sets: what will be enabled and disabled, Reload UI
-- and Later, and a checkbox to stop asking until the next reload.
local Prompt = {}
ns.Prompt = Prompt

local WIDTH, HEIGHT = 420, 320
local SECTION_GAP = 14
-- Names in the chat message before "and N more".
local MAX_NAMES = 8

local frame

local function nameList(names, max)
  local shown = {}
  for index = 1, math.min(#names, max or #names) do
    shown[index] = names[index]
  end
  local text = table.concat(shown, ", ")
  if max and #names > max then
    text = text .. " " .. string.format(L["and %d more"], #names - max)
  end
  return text
end

-- One-paragraph summary of the changes, for the chat message and /alp why.
function Prompt.Summary(changes)
  local lines = {}
  if #changes.enable > 0 then
    lines[#lines + 1] = string.format(L["Enable %d: %s"], #changes.enable, nameList(changes.enable, MAX_NAMES))
  end
  if #changes.disable > 0 then
    lines[#lines + 1] = string.format(L["Disable %d: %s"], #changes.disable, nameList(changes.disable, MAX_NAMES))
  end
  return table.concat(lines, "\n")
end

-- A gold heading with the names below it, wrapped.
local function createSection(parent)
  local section = {}
  section.Heading = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  section.Heading:SetJustifyH("LEFT")
  section.Names = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  section.Names:SetJustifyH("LEFT")
  section.Names:SetPoint("TOPLEFT", section.Heading, "BOTTOMLEFT", 0, -4)
  section.Names:SetPoint("RIGHT", parent, "RIGHT")
  return section
end

local function create()
  frame = CreateFrame("Frame", "AddOnListPlusPrompt", UIParent, "ButtonFrameTemplate")
  ns.AddonListUI.Brand(frame)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", 0, 80)
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:Hide()
  tinsert(UISpecialFrames, frame:GetName())

  local inset = frame.Inset
  frame.Intro = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  frame.Intro:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -12)
  frame.Intro:SetPoint("RIGHT", inset, "RIGHT", -12, 0)
  frame.Intro:SetJustifyH("LEFT")
  frame.Intro:SetText(L["Your add-ons don't match your sets."])

  frame.ScrollBox = CreateFrame("Frame", nil, frame, "WowScrollBox")
  frame.ScrollBox:SetPoint("TOPLEFT", frame.Intro, "BOTTOMLEFT", 0, -SECTION_GAP)
  frame.ScrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 10)
  frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, 0)
  frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollBox, "BOTTOMRIGHT", 6, 0)

  local content = CreateFrame("Frame", nil, frame.ScrollBox)
  content.scrollable = true
  content:SetWidth(WIDTH - 60)
  frame.Content = content
  frame.Enable = createSection(content)
  frame.Disable = createSection(content)
  ScrollUtil.InitScrollBoxWithScrollBar(frame.ScrollBox, frame.ScrollBar, CreateScrollBoxLinearView())

  local later = CreateFrame("Button", nil, frame, "SharedButtonSmallTemplate")
  later:SetSize(100, 22)
  later:SetPoint("BOTTOMRIGHT", -4, 4)
  later:SetText(L["Later"])
  later:SetScript("OnClick", function()
    frame:Hide()
  end)
  local reload = CreateFrame("Button", nil, frame, "SharedButtonSmallTemplate")
  reload:SetSize(100, 22)
  reload:SetPoint("RIGHT", later, "LEFT", 0, 0)
  reload:SetText(RELOADUI)
  reload:SetScript("OnClick", function()
    ns.Events.ApplyAndReload()
  end)

  frame.Silence = CreateFrame("CheckButton", nil, frame, "MinimalCheckboxTemplate")
  frame.Silence:SetSize(22, 22)
  frame.Silence:SetPoint("BOTTOMLEFT", 8, 4)
  local label = frame.Silence:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  label:SetPoint("LEFT", frame.Silence, "RIGHT", 2, 0)
  label:SetText(L["Don't ask again until reload"])

  -- Closing in any way but Reload UI is "Later", and stops asking when the checkbox is ticked.
  frame:SetScript("OnHide", function()
    if frame.Silence:GetChecked() then
      ns.Events.Silence()
    end
  end)
end

-- Lays out the enable and disable sections, the second below the first, and sizes the scroll content to them.
local function fill(changes)
  local enable, disable = frame.Enable, frame.Disable
  local sections = {}
  enable.Heading:SetText(string.format(L["Enable (%d)"], #changes.enable))
  enable.Names:SetText(nameList(changes.enable))
  disable.Heading:SetText(string.format(L["Disable (%d)"], #changes.disable))
  disable.Names:SetText(nameList(changes.disable))
  for _, entry in ipairs({ { enable, changes.enable }, { disable, changes.disable } }) do
    local section, names = entry[1], entry[2]
    section.Heading:SetShown(#names > 0)
    section.Names:SetShown(#names > 0)
    if #names > 0 then
      sections[#sections + 1] = section
    end
  end
  local height = 0
  for index, section in ipairs(sections) do
    section.Heading:ClearAllPoints()
    if index == 1 then
      section.Heading:SetPoint("TOPLEFT", frame.Content, "TOPLEFT")
    else
      section.Heading:SetPoint("TOPLEFT", sections[index - 1].Names, "BOTTOMLEFT", 0, -SECTION_GAP)
      height = height + SECTION_GAP
    end
    height = height + section.Heading:GetStringHeight() + 4 + section.Names:GetStringHeight()
  end
  frame.Content:SetHeight(math.max(1, height))
  frame.ScrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
  frame.ScrollBox:ScrollToBegin()
end

function Prompt.Show(changes)
  if not frame then
    create()
  end
  frame.Silence:SetChecked(false)
  frame:Show()
  fill(changes)
end

function Prompt.Hide()
  if frame and frame:IsShown() then
    frame.Silence:SetChecked(false)
    frame:Hide()
  end
end
