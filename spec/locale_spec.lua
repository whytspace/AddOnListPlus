local addon = require("spec.helpers.addon")

-- Every interface text the code passes to L[] has a translation in each locale file.
describe("Translations", function()
  local function usedKeys()
    local keys = {}
    local files = io.popen(
      'find "'
        .. addon.root
        .. '" -type f -name "*.lua" -not -path "*/spec/*" -not -path "*/Locales/*" -not -path "*/.luarocks/*"'
    )
    for path in files:lines() do
      local source = assert(io.open(path)):read("*a")
      for key in source:gmatch('L%["(.-)"%]') do
        keys[key] = true
      end
      -- Label tables hold keys that are looked up later, as in L[LEVEL_LABELS[value]].
      for block in source:gmatch("[%u_]+_LABELS = (%b{})") do
        for key in block:gmatch('"(.-)"') do
          keys[key] = true
        end
      end
      for block in source:gmatch("LEVEL_NAMES = (%b{})") do
        for key in block:gmatch('"(.-)"') do
          keys[key] = true
        end
      end
    end
    files:close()
    -- Keys as Lua reads them: decimal escapes such as \194\183 become bytes.
    local decoded = {}
    for key in pairs(keys) do
      decoded[key:gsub("\\(%d%d?%d?)", function(code)
        return string.char(tonumber(code))
      end)] = true
    end
    return decoded
  end

  local locales = {}
  for locale in pairs(addon.load().Locales) do
    locales[#locales + 1] = locale
  end
  table.sort(locales)

  for _, locale in ipairs(locales) do
    it("cover every text in " .. locale, function()
      local ns = addon.load()
      local translations = ns.Locales[locale]
      local missing = {}
      for key in pairs(usedKeys()) do
        if translations[key] == nil then
          missing[#missing + 1] = key
        end
      end
      table.sort(missing)
      assert.are.same({}, missing)
    end)

    it("have no unused " .. locale .. " texts", function()
      local ns = addon.load()
      local used = usedKeys()
      local unused = {}
      for key in pairs(ns.Locales[locale]) do
        if not used[key] then
          unused[#unused + 1] = key
        end
      end
      table.sort(unused)
      assert.are.same({}, unused)
    end)
  end
end)
