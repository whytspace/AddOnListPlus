local addon = require("spec.helpers.addon")

-- The pure part of the reload prompt: the chat and /alp why summary.
describe("Prompt summary", function()
  local Prompt

  before_each(function()
    local ns, env = addon.load()
    local chunk = assert(loadfile(addon.root .. "/UI/Prompt.lua"))
    setfenv(chunk, env)
    chunk("AddOnListPlus", ns)
    Prompt = ns.Prompt
  end)

  local function names(count)
    local list = {}
    for index = 1, count do
      list[index] = "A" .. index
    end
    return list
  end

  it("lists what to enable and disable on separate lines", function()
    assert.are.equal("Enable 1: A1\nDisable 2: A1, A2", Prompt.Summary({ enable = names(1), disable = names(2) }))
  end)

  it("leaves out an empty side", function()
    assert.are.equal("Disable 1: A1", Prompt.Summary({ enable = {}, disable = names(1) }))
  end)

  it("names eight add-ons and counts the rest", function()
    assert.are.equal(
      "Enable 10: A1, A2, A3, A4, A5, A6, A7, A8 and 2 more",
      Prompt.Summary({ enable = names(10), disable = {} })
    )
  end)
end)
