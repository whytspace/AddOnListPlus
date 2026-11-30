local ADDON_NAME, ns = ...

-- Maintainer tool behind /alp shot: captures the AddOn List on a black and a white backdrop, the rest of the UI
-- hidden, for transparent README images (scripts/process-shots.sh). The packager strips it from releases.

-- The game's screenshot function, before the module table below takes its name.
local TakeScreenshot = Screenshot

local Screenshot = {}
ns.Screenshot = Screenshot

-- Wait for a recolor to render; the client drops a second screenshot taken too soon after the first.
local RENDER_DELAY = 0.5
local SHOT_GAP = 1.5

-- A solid backdrop just below the target in its own strata.
local function backdrop(target)
  local frame = Screenshot.backdrop
  if not frame then
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetAllPoints(UIParent)
    frame.texture = frame:CreateTexture(nil, "BACKGROUND")
    frame.texture:SetAllPoints()
    Screenshot.backdrop = frame
  end
  frame:SetFrameStrata(target:GetFrameStrata())
  frame:SetFrameLevel(math.max(0, target:GetFrameLevel() - 1))
  return frame
end

-- Menus and tooltips stay visible; they belong in the shot.
local KEEP_STRATA = { FULLSCREEN_DIALOG = true, TOOLTIP = true }

local function topLevel(frame)
  while frame:GetParent() and frame:GetParent() ~= UIParent do
    frame = frame:GetParent()
  end
  return frame
end

-- Fades every other shown UI frame except `extra` frames, and returns a restore function.
local function fadeOthers(target, extra)
  local keep = { [topLevel(target)] = true }
  for _, frame in ipairs(extra or {}) do
    keep[topLevel(frame)] = true
  end
  local faded = {}
  for _, child in ipairs({ UIParent:GetChildren() }) do
    pcall(function()
      if
        not keep[child]
        and child ~= Screenshot.backdrop
        and not (child.IsForbidden and child:IsForbidden())
        and child:IsShown()
        and not KEEP_STRATA[child:GetFrameStrata()]
      then
        local alpha = child:GetAlpha()
        child:SetAlpha(0)
        faded[child] = alpha
      end
    end)
  end
  return function()
    for child, alpha in pairs(faded) do
      pcall(child.SetAlpha, child, alpha)
    end
  end
end

-- Captures `target` (default: the AddOn List) on black, then white, keeping the `extra` frames visible; onDone(err)
-- runs after.
function Screenshot:Capture(target, onDone, extra)
  if self.busy then
    return
  end
  target = target or (AddonList and AddonList:IsShown() and AddonList)
  if not target then
    ns.Print("open the AddOn List first.")
    return
  end
  -- Lossless captures only: JPEG smears colors around edges and spoils the matte.
  if C_CVar.GetCVar("screenshotFormat") ~= "png" then
    C_CVar.SetCVar("screenshotFormat", "png")
  end

  self.busy = true
  local frame = backdrop(target)
  local restore
  local function finish(err)
    frame:Hide()
    if restore then
      restore()
    end
    self.busy = false
    if err then
      ns.Print("screenshot failed: " .. tostring(err))
    end
    if onDone then
      onDone(err)
    end
  end
  local function step(delay, fn)
    C_Timer.After(delay, function()
      xpcall(fn, finish)
    end)
  end
  local function paint(value)
    frame.texture:SetColorTexture(value, value, value, 1)
    frame:Show()
  end

  restore = fadeOthers(target, extra)
  paint(0)
  step(RENDER_DELAY, function()
    TakeScreenshot()
    step(SHOT_GAP, function()
      paint(1)
      step(RENDER_DELAY, function()
        TakeScreenshot()
        step(RENDER_DELAY, function()
          finish()
        end)
      end)
    end)
  end)
end
