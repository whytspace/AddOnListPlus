local addon = require("spec.helpers.addon")

-- UI files build frames, so they are only checked to load without errors against a catch-all fake API.
describe("UI files", function()
  local function load()
    local dummy = {}
    setmetatable(dummy, {
      __index = function()
        return dummy
      end,
      __call = function()
        return dummy
      end,
    })
    local env = setmetatable({ SlashCmdList = {} }, {
      __index = function(_, key)
        local real = rawget(_G, key)
        if real ~= nil then
          return real
        end
        return dummy
      end,
    })
    local ns = {}
    for _, file in ipairs(addon.tocFiles(true)) do
      local chunk = assert(loadfile(addon.root .. "/" .. file))
      setfenv(chunk, env)
      chunk("AddOnListPlus", ns)
    end
    return ns, env, dummy
  end

  it("load without errors", function()
    local ns, env = load()
    assert.is_function(env.AddOnListPlus.GetPendingChanges)
    assert.is_function(env.SlashCmdList.ADDONLISTPLUS)
    for _, module in ipairs({ "AddonListUI", "SetsPanel", "Tooltip", "GameMenu", "SettingsPage", "Prompt", "Events" }) do
      assert.is_table(ns[module], module)
    end
  end)

  -- Blizzard draws the list before the add-on's own OnShow, so a result kept from before would be shown again.
  describe("don't keep a result", function()
    local ns, hooks, target, shown

    before_each(function()
      local env, dummy
      ns, env, dummy = load()
      hooks, target, shown = {}, nil, true
      env.AddonList = setmetatable({
        HookScript = function(_, script, handler)
          hooks[script] = handler
        end,
        GetWidth = function()
          return 600
        end,
        IsShown = function()
          return shown
        end,
      }, getmetatable(dummy))
      dummy.GetNumPoints = function()
        return 0
      end
      ns.SettingsPage.CreateButton = function()
        return dummy
      end
      ns.Events.Target = function()
        return target
      end
      ns.Events.PendingChanges = function()
        return { enable = {}, disable = {} }
      end
      ns.AddonListUI.Setup()
    end)

    it("after the AddOn List closes", function()
      assert.is_nil(ns.AddonListUI.Result().target)
      target = { Bagnon = true }
      shown = false
      hooks.OnHide()
      shown = true
      assert.are.equal(target, ns.AddonListUI.Result().target)
    end)

    it("from while the AddOn List is closed", function()
      shown = false
      assert.is_nil(ns.AddonListUI.Result().target)
      target = { Bagnon = true }
      shown = true
      assert.are.equal(target, ns.AddonListUI.Result().target)
    end)
  end)
end)
