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
    assert.are.same({ "Default", "Raid", "Not in a set" }, {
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

  it("shows all add-ons, only the enabled ones, or only the others", function()
    assert.is_true(ns.Grouping.Shows("all", true))
    assert.is_true(ns.Grouping.Shows("all", nil))
    assert.is_true(ns.Grouping.Shows("enabled", true))
    assert.is_false(ns.Grouping.Shows("enabled", nil))
    assert.is_false(ns.Grouping.Shows("disabled", true))
    assert.is_true(ns.Grouping.Shows("disabled", nil))
    assert.is_true(ns.Grouping.Shows(nil, nil))
  end)

  describe("by category", function()
    local indexed

    local function titles(sections)
      local list = {}
      for index, section in ipairs(sections) do
        list[index] = section.title or false
      end
      return list
    end

    before_each(function()
      indexed = {
        { name = "A", title = "A", group = "A", category = "Combat", index = 1 },
        { name = "B", title = "B", group = "B", category = "Bags", index = 2 },
        { name = "C", title = "C", group = "C", category = "combat tools", index = 3 },
        { name = "D", title = "D", group = "D", index = 4 },
        { name = "S", title = "S", group = "S", secure = true, index = 5 },
        { name = "C_Opt", title = "C Options", group = "C", category = "Combat", index = 6 },
        { name = "E", title = "E", group = "E", category = "Combat", index = 7 },
      }
    end)

    it("sections by category name ignoring case, secure add-ons without one named, the rest last", function()
      local sections = ns.Grouping.BuildCategories(indexed, nil, "Uncategorized")
      assert.are.same({ "Bags", "Combat", "combat tools", "Uncategorized", false }, titles(sections))
      assert.are.same({ "A", "E" }, names(sections[2]))
      assert.are.same({ "C" }, names(sections[3]))
      assert.are.same({ "C_Opt" }, sections[3].items[1].children)
      assert.are.same({ "S" }, names(sections[4]))
      assert.are.same({ "D" }, names(sections[5]))
    end)

    it("keeps the game's order in each section", function()
      indexed[7].index, indexed[1].index = 1, 7
      local sections = ns.Grouping.BuildCategories(indexed, nil, "Uncategorized")
      assert.are.same({ "E", "A" }, names(sections[2]))
    end)

    it("lists a child on its own, uncategorized, when its parent is filtered out or missing", function()
      indexed[#indexed + 1] = { name = "Lost_Part", title = "Lost Part", group = "Lost", category = "Bags", index = 8 }
      local sections = ns.Grouping.BuildCategories(indexed, function(entry)
        return entry.name == "C_Opt" or entry.name == "Lost_Part"
      end, "Uncategorized")
      assert.are.same({ false }, titles(sections))
      assert.are.same({ "C_Opt", "Lost_Part" }, names(sections[1]))
      assert.are.same({}, sections[1].items[1].children)
    end)

    it("keeps a parent without the children that are filtered out", function()
      local sections = ns.Grouping.BuildCategories(indexed, function(entry)
        return entry.name == "C"
      end, "Uncategorized")
      assert.are.same({ "combat tools" }, titles(sections))
      assert.are.same({}, sections[1].items[1].children)
    end)

    it("nests only under a group's own parent, and lists other grouped add-ons on their own", function()
      local chain = {
        { name = "Q", title = "Q", group = "Q", category = "Cat", index = 1 },
        { name = "P", title = "P", group = "Q", index = 2 },
        { name = "X", title = "X", group = "P", index = 3 },
      }
      local sections = ns.Grouping.BuildCategories(chain, nil, "Uncategorized")
      assert.are.same({ "Cat", false }, titles(sections))
      assert.are.same({ "P" }, sections[1].items[1].children)
      assert.are.same({ "X" }, names(sections[2]))
    end)

    it("lists add-ons that name each other as their group, on their own", function()
      local cycle = {
        { name = "A", title = "A", group = "B", index = 1 },
        { name = "B", title = "B", group = "A", index = 2 },
      }
      local sections = ns.Grouping.BuildCategories(cycle, nil, "Uncategorized")
      assert.are.same({ false }, titles(sections))
      assert.are.same({ "A", "B" }, names(sections[1]))
      assert.are.same({}, sections[1].items[1].children)
    end)

    it("leaves out empty sections", function()
      local sections = ns.Grouping.BuildCategories(indexed, function()
        return false
      end, "Uncategorized")
      assert.are.same({}, sections)
    end)
  end)
end)
