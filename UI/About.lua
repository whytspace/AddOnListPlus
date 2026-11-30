local ADDON_NAME, ns = ...

local L = ns.L

local About = {}
ns.About = About

local LOGO = "Interface\\AddOns\\AddOnListPlus\\Assets\\logo"

local function metadata(key)
  return C_AddOns.GetAddOnMetadata(ADDON_NAME, key)
end

local function label(parent, font, text, anchor, offset)
  local fontString = parent:CreateFontString(nil, "ARTWORK", font)
  fontString:SetPoint("TOP", anchor, "BOTTOM", 0, offset)
  fontString:SetWidth(460)
  fontString:SetJustifyH("CENTER")
  fontString:SetText(text)
  return fontString
end

-- Read-only edit box, so the project URL can be selected and copied.
local function linkBox(parent, url)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(320, 22)
  box:SetAutoFocus(false)
  box:SetText(url)
  box:SetCursorPosition(0)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnEditFocusGained", box.HighlightText)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput and self:GetText() ~= url then
      self:SetText(url)
      self:HighlightText()
    end
  end)
  return box
end

function About.CreatePanel()
  local frame = CreateFrame("Frame")

  local logo = frame:CreateTexture(nil, "ARTWORK")
  logo:SetSize(96, 96)
  logo:SetPoint("TOP", frame, "TOP", 0, -48)
  logo:SetTexture(LOGO)

  local title = label(frame, "GameFontNormalHuge", L["AddOn List+"], logo, -16)
  local tagline = label(frame, "GameFontHighlight", L["The game's AddOn List, with sets."], title, -8)
  local meta = label(
    frame,
    "GameFontDisableSmall",
    string.format(L["v%s  \194\183  by %s"], metadata("Version"), metadata("Author")),
    tagline,
    -10
  )
  local pitch = label(
    frame,
    "GameFontHighlightSmall",
    L["Sets of add-ons that apply by zone, level, class, faction or character, add-ons that come with what they need, and each add-on's performance impact. In the AddOn List, where you already manage your add-ons. /alp opens it."],
    meta,
    -22
  )
  local linkLabel = label(frame, "GameFontDisableSmall", L["Project page and bug reports (copy the link):"], pitch, -26)

  local link = linkBox(frame, metadata("X-Website"))
  link:SetPoint("TOP", linkLabel, "BOTTOM", 0, -8)

  return frame
end
