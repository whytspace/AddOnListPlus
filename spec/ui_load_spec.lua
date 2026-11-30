local addon = require("spec.helpers.addon")

-- UI files build frames, so they are only checked to load without errors against a catch-all fake API.
describe("UI files", function()
  it("load without errors", function()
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
    assert.is_function(env.AddOnListPlus.GetPendingChanges)
    assert.is_function(env.SlashCmdList.ADDONLISTPLUS)
    for _, module in ipairs({ "AddonListUI", "SetsPanel", "Tooltip", "GameMenu", "SettingsPage", "Prompt", "Events" }) do
      assert.is_table(ns[module], module)
    end
  end)
end)
