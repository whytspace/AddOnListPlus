local addon = require("spec.helpers.addon")

describe("Grouping", function()
  local ns, db, entries

  local function names(section)
    local list = {}
    for index, item in ipairs(section.items) do
      list[index] = item.name
    end
    return list
  end

  before_each(function()
    ns = addon.load()
    db = ns.InitDB(nil)
    ns.Sets.Seed(db, {}, {})
    entries = {
      { name = "WeakAuras", title = "WeakAuras", group = "WeakAuras" },
      { name = "BigWigs", title = "|cffffd200BigWigs|r", group = "BigWigs" },
      { name = "BigWigs_Core", title = "BigWigs [Core]", group = "BigWigs" },
      { name = "BigWigs_Classic", title = "BigWigs [Classic]", group = "BigWigs" },
      { name = "Auctionator", title = "Auctionator", group = "Auctionator" },
    }
  end)

  it("lists everything alphabetically, children under their parent, ignoring color codes", function()
    local sections = ns.Grouping.Build("none", db, entries)
    assert.are.equal(1, #sections)
    assert.is_nil(sections[1].title)
    assert.are.same({ "Auctionator", "BigWigs", "WeakAuras" }, names(sections[1]))
    assert.are.same({ "BigWigs_Classic", "BigWigs_Core" }, sections[1].items[2].children)
  end)

  it("groups by set in set order, add-ons in several sets under each, the rest last", function()
    db.sets[1].addons = { WeakAuras = true, BigWigs = true }
    local raid = ns.Sets.Create(db, "Raid")
    raid.addons = { BigWigs = true, BigWigs_Core = true }
    ns.Sets.Create(db, "Empty")
    local sections = ns.Grouping.Build("set", db, entries, nil, "Not in a set")
    assert.are.same({ "+ Default", "+ Raid", "Not in a set" }, {
      sections[1].title,
      sections[2].title,
      sections[3].title,
    })
    assert.are.same({ "BigWigs", "WeakAuras" }, names(sections[1]))
    assert.are.same({}, sections[1].items[1].children)
    assert.are.same({ "BigWigs_Core" }, sections[2].items[1].children)
    assert.are.same({ "Auctionator", "BigWigs_Classic" }, names(sections[3]))
  end)

  it("lists a child on its own when its parent is filtered out", function()
    local sections = ns.Grouping.Build("none", db, entries, function(entry)
      return entry.name == "BigWigs_Core"
    end)
    assert.are.same({ "BigWigs_Core" }, names(sections[1]))
    assert.are.same({}, sections[1].items[1].children)
  end)

  it("keeps only matching entries", function()
    local sections = ns.Grouping.Build("none", db, entries, function(entry)
      return entry.name:find("Big") ~= nil
    end)
    assert.are.same({ "BigWigs" }, names(sections[1]))
  end)

  describe("Prune", function()
    -- A stand-in for the game's tree node.
    local function node(name, children)
      return {
        nodes = children or {},
        GetNodes = function(self)
          return self.nodes
        end,
        GetData = function()
          return name
        end,
        Remove = function(self, child)
          for index, other in ipairs(self.nodes) do
            if other == child then
              return table.remove(self.nodes, index)
            end
          end
        end,
      }
    end

    local function outline(parent)
      local list = {}
      for index, child in ipairs(parent.nodes) do
        list[index] = { child:GetData(), outline(child) }
      end
      return list
    end

    local function pruned(kept)
      local root = node("root", {
        node("Bosses", { node("BigWigs", { node("Core"), node("Options"), node("Plugins") }) }),
        node("Chat", { node("WIM"), node("Prat") }),
        node("Bagnon"),
      })
      ns.Grouping.Prune(root, function(name)
        return kept[name] == true
      end)
      return outline(root)
    end

    it("keeps what matches and drops emptied categories", function()
      assert.are.same({ { "Chat", { { "Prat", {} } } }, { "Bagnon", {} } }, pruned({ Prat = true, Bagnon = true }))
    end)

    it("keeps a parent for a child that matches", function()
      assert.are.same({ { "Bosses", { { "BigWigs", { { "Options", {} } } } } } }, pruned({ Options = true }))
    end)

    it("keeps a matching parent without its children", function()
      assert.are.same({ { "Bosses", { { "BigWigs", {} } } } }, pruned({ BigWigs = true }))
    end)

    it("empties the tree when nothing matches", function()
      assert.are.same({}, pruned({}))
    end)
  end)
end)
