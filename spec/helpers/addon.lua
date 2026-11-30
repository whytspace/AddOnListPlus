-- Loads the add-on's non-UI files under plain Lua 5.1, with the same ("AddOnListPlus", ns) varargs WoW passes.

local M = {}

local helpersDir = (debug.getinfo(1, "S").source:sub(2)):match("^(.*)/[^/]*$")
local root = helpersDir:gsub("/spec/helpers$", "")
M.root = root

-- Lua files in load order from the TOC. Without `withUI`, only the non-UI files.
function M.tocFiles(withUI)
  local files = {}
  for line in io.lines(root .. "/AddOnListPlus.toc") do
    line = line:gsub("%s+$", "")
    local nonUI = not line:match("^UI/")
    if line:match("%.lua$") and (withUI or nonUI) then
      files[#files + 1] = line
    end
  end
  return files
end

-- Returns (ns, env). `globals` seeds the fake WoW globals.
function M.load(globals)
  local ns = {}
  local env = setmetatable({}, { __index = _G })
  for name, value in pairs(globals or {}) do
    env[name] = value
  end
  for _, file in ipairs(M.tocFiles()) do
    local chunk = assert(loadfile(root .. "/" .. file))
    setfenv(chunk, env)
    chunk("AddOnListPlus", ns)
  end
  return ns, env
end

-- A catalog from { name = { deps = {...}, lod = bool } } entries, in the given order.
function M.catalog(entries)
  local catalog = { names = {}, byName = {} }
  for _, entry in ipairs(entries) do
    catalog.names[#catalog.names + 1] = entry[1]
    catalog.byName[entry[1]] = { deps = entry.deps or {}, lod = entry.lod or false }
  end
  return catalog
end

M.ctx = {
  character = "Babyface-Dalaran",
  class = "DRUID",
  faction = "Horde",
  level = 80,
  maxLevel = true,
  instance = "none",
}

return M
