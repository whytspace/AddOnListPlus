local addon = require("spec.helpers.addon")

describe("Conditions", function()
  local ns, Conditions, set

  before_each(function()
    ns = addon.load()
    Conditions = ns.Conditions
    set = { addons = {}, conditions = {} }
  end)

  it("matches anything without conditions", function()
    assert.is_true(Conditions.IsEmpty(set))
    assert.is_true((Conditions.Matches(set, addon.ctx)))
  end)

  it("never matches a switched-off set", function()
    set.disabled = true
    local matched, failed = Conditions.Matches(set, addon.ctx)
    assert.is_false(matched)
    assert.are.same({ "off" }, failed)
  end)

  it("needs every used condition type to match", function()
    Conditions.Toggle(set, "instance", "raid")
    Conditions.SetLevelBound(set, "min", "max")
    local matched, failed = Conditions.Matches(set, addon.ctx)
    assert.is_false(matched)
    assert.are.same({ "instance" }, failed)
    local inRaid = setmetatable({ instance = "raid" }, { __index = addon.ctx })
    assert.is_true((Conditions.Matches(set, inRaid)))
  end)

  it("counts Mythic dungeons as dungeons too, and Delves on their own", function()
    local mythic = setmetatable({ instance = "party", mythic = true }, { __index = addon.ctx })
    local normal = setmetatable({ instance = "party", mythic = false }, { __index = addon.ctx })
    local delve = setmetatable({ instance = "scenario", delve = true }, { __index = addon.ctx })
    Conditions.Toggle(set, "instance", "mythic")
    assert.is_true((Conditions.Matches(set, mythic)))
    assert.is_false((Conditions.Matches(set, normal)))
    Conditions.Toggle(set, "instance", "mythic")
    Conditions.Toggle(set, "instance", "party")
    assert.is_true((Conditions.Matches(set, mythic)))
    Conditions.Toggle(set, "instance", "party")
    Conditions.Toggle(set, "instance", "delve")
    assert.is_true((Conditions.Matches(set, delve)))
    assert.is_false((Conditions.Matches(set, normal)))
  end)

  it("matches any selected value of one type", function()
    Conditions.Toggle(set, "class", "MAGE")
    assert.is_false((Conditions.Matches(set, addon.ctx)))
    Conditions.Toggle(set, "class", "DRUID")
    assert.is_true((Conditions.Matches(set, addon.ctx)))
  end)

  it("drops a condition type when its last value is removed", function()
    Conditions.Toggle(set, "faction", "Horde")
    assert.is_true(Conditions.Has(set, "faction", "Horde"))
    Conditions.Toggle(set, "faction", "Horde")
    assert.is_nil(set.conditions.faction)
    assert.is_true(Conditions.IsEmpty(set))
  end)

  it("keeps the level range possible: one bound pushes the other", function()
    Conditions.SetLevelPosition(set, "max", 10, 80)
    Conditions.SetLevelPosition(set, "min", 20, 80)
    assert.are.same({ min = 20, max = 20 }, set.conditions.level)
    Conditions.SetLevelPosition(set, "max", 15, 80)
    assert.are.same({ min = 15, max = 15 }, set.conditions.level)
    Conditions.SetLevelPosition(set, "min", 80, 80)
    assert.are.same({ min = "max" }, set.conditions.level)
    assert.are.equal(80, Conditions.LevelPosition(set, "max", 80))
    Conditions.SetLevelPosition(set, "max", 1, 80)
    Conditions.SetLevelPosition(set, "min", 1, 80)
    assert.are.same({ max = 1 }, set.conditions.level)
  end)

  it("matches a level range, max level and open bounds", function()
    local function at(level, maxLevel)
      return setmetatable({ level = level, maxLevel = maxLevel }, { __index = addon.ctx })
    end
    Conditions.SetLevelBound(set, "min", 10)
    Conditions.SetLevelBound(set, "max", 60)
    assert.is_false((Conditions.Matches(set, at(9, false))))
    assert.is_true((Conditions.Matches(set, at(10, false))))
    assert.is_true((Conditions.Matches(set, at(60, false))))
    assert.is_false((Conditions.Matches(set, at(61, false))))
    Conditions.SetLevelBound(set, "max", nil)
    assert.is_true((Conditions.Matches(set, at(90, true))))
    Conditions.SetLevelBound(set, "min", "max")
    assert.is_false((Conditions.Matches(set, at(79, false))))
    assert.is_true((Conditions.Matches(set, at(90, true))))
    Conditions.SetLevelBound(set, "min", nil)
    assert.is_nil(set.conditions.level)
    assert.is_true(Conditions.IsEmpty(set))
  end)
end)

describe("Resolver", function()
  local ns, db, catalog

  before_each(function()
    ns = addon.load()
    db = ns.InitDB(nil)
    ns.Sets.Seed(db, {}, {})
    catalog = addon.catalog({
      { "AddOnListPlus" },
      { "Bagnon", deps = { "BagBrother" } },
      { "BagBrother" },
      { "Bagnon_Config", deps = { "Bagnon" }, lod = true },
      { "DBM-Core" },
      { "DBM-Raids", deps = { "DBM-Core" }, lod = true },
      { "WeakAuras" },
      { "Lonely", deps = { "Missing" } },
    })
  end)

  it("combines the sets that apply", function()
    db.sets[1].addons = { WeakAuras = true }
    local raid = ns.Sets.Create(db, "Raid")
    raid.addons = { ["DBM-Core"] = true }
    ns.Conditions.Toggle(raid, "instance", "raid")
    local target = ns.Resolver.Target(db, addon.ctx, catalog)
    assert.are.same({ WeakAuras = true }, target)
    local inRaid = setmetatable({ instance = "raid" }, { __index = addon.ctx })
    target = ns.Resolver.Target(db, inRaid, catalog)
    assert.is_true(target["DBM-Core"])
    assert.is_true(target.WeakAuras)
  end)

  it("enables exactly the add-ons in the sets, plus itself", function()
    db.sets[1].addons = { Bagnon = true }
    local target, reasons = ns.Resolver.Target(db, addon.ctx, catalog, "AddOnListPlus")
    assert.are.same({ AddOnListPlus = true, Bagnon = true }, target)
    assert.is_true(reasons.AddOnListPlus.self)
    assert.are.same({ db.sets[1] }, reasons.Bagnon.sets)
  end)

  it("ticks required add-ons and load-on-demand children along with an add-on", function()
    assert.are.same({ "Bagnon", "BagBrother", "Bagnon_Config" }, ns.Resolver.Related(catalog, "Bagnon"))
    assert.are.same({ "DBM-Core", "DBM-Raids" }, ns.Resolver.Related(catalog, "DBM-Core"))
    assert.are.same({ "DBM-Raids", "DBM-Core" }, ns.Resolver.Related(catalog, "DBM-Raids"))
    assert.are.same({ "Lonely" }, ns.Resolver.Related(catalog, "Lonely"))
    assert.are.same({ "Bagnon_Config" }, ns.Resolver.Children(catalog, "Bagnon"))
    assert.are.same({}, ns.Resolver.Children(catalog, "WeakAuras"))
  end)

  it("matches the running add-ons right after seeding, with load-on-demand modules turned off", function()
    local running = { AddOnListPlus = true, ["DBM-Core"] = true, Bagnon = true, BagBrother = true }
    db.sets = {}
    ns.Sets.Seed(db, catalog.names, running)
    local target = ns.Resolver.Target(db, addon.ctx, catalog, "AddOnListPlus")
    assert.is_true(ns.Sync.IsEmpty(ns.Sync.Diff(catalog, target, running)))
  end)

  it("stops at add-ons that require each other", function()
    local cycle = addon.catalog({
      { "A", deps = { "B" } },
      { "B", deps = { "A" } },
      { "A_Options", deps = { "A" }, lod = true },
      { "B_Options", deps = { "A_Options" }, lod = true },
    })
    assert.are.same({ "A", "B", "A_Options", "B_Options" }, ns.Resolver.Related(cycle, "A"))
  end)

  it("lists every set that includes an add-on", function()
    db.sets[1].addons = { WeakAuras = true }
    local other = ns.Sets.Create(db, "Other")
    other.addons = { WeakAuras = true }
    local _, reasons = ns.Resolver.Target(db, addon.ctx, catalog)
    table.sort(reasons.WeakAuras.sets, function(a, b)
      return a.id < b.id
    end)
    assert.are.same({ db.sets[1], other }, reasons.WeakAuras.sets)
  end)

  it("ignores add-ons that aren't installed", function()
    db.sets[1].addons = { Gone = true, Lonely = true }
    assert.are.same({ Lonely = true }, ns.Resolver.Target(db, addon.ctx, catalog))
  end)
end)

describe("Sync", function()
  local ns, catalog

  before_each(function()
    ns = addon.load()
    catalog = addon.catalog({ { "A" }, { "b" }, { "C" }, { "D" } })
  end)

  it("lists what to enable and disable, sorted", function()
    local changes = ns.Sync.Diff(catalog, { A = true, b = true }, { C = true, b = true, Gone = true })
    assert.are.same({ "A" }, changes.enable)
    assert.are.same({ "C" }, changes.disable)
    assert.is_false(ns.Sync.IsEmpty(changes))
    assert.is_true(ns.Sync.IsEmpty(ns.Sync.Diff(catalog, { A = true }, { A = true })))
  end)

  it("reports only when asked to and nothing is in the way", function()
    local state = { mode = "ask", silenced = false, inCombat = false, listShown = false }
    assert.is_true(ns.Sync.ShouldReport(state))
    for key, value in pairs({ mode = "ignore", silenced = true, inCombat = true, listShown = true }) do
      local blocked = setmetatable({ [key] = value }, { __index = state })
      assert.is_false(ns.Sync.ShouldReport(blocked))
    end
  end)
end)

describe("Performance", function()
  local ns

  before_each(function()
    ns = addon.load()
  end)

  it("computes the share like the AddOn List does", function()
    assert.are.equal(0.25, ns.Performance.Share(10, 4, 2))
    assert.is_nil(ns.Performance.Share(0, 0, 0))
  end)

  it("reads the recent shares of several add-ons from one application total", function()
    local metric = { RecentAverageTime = 1 }
    local metrics = { A = 2, B = 0 }
    ns = addon.load({
      Enum = { AddOnProfilerMetric = metric },
      C_AddOnProfiler = {
        IsEnabled = function()
          return true
        end,
        GetApplicationMetric = function()
          return 10
        end,
        GetOverallMetric = function()
          return 4
        end,
        GetAddOnMetric = function(name)
          return metrics[name]
        end,
      },
    })
    assert.are.same({ A = 0.25, B = 0 }, ns.Performance.RecentShares({ "A", "B" }))
  end)

  it("has no shares without the profiler", function()
    assert.are.same({}, ns.Performance.RecentShares({ "A" }))
  end)

  it("keeps the newest samples", function()
    local history = {}
    for value = 1, 5 do
      ns.Performance.Push(history, value, 3)
    end
    assert.are.same({ 3, 4, 5 }, history)
  end)

  it("scales graph heights to the busiest add-on", function()
    local scale = ns.Performance.Scale({ A = { 0.01, 0.04 }, B = { 0.02 } }, 0.002)
    assert.are.equal(0.04, scale)
    assert.are.equal(0.002, ns.Performance.Scale({ A = { 0.001 } }, 0.002))
    assert.are.equal(0, ns.Performance.Height(0, scale))
    assert.are.equal(0.5, ns.Performance.Height(0.01, scale))
    assert.are.equal(1, ns.Performance.Height(0.04, scale))
  end)

  it("formats shares as percentages", function()
    assert.are.equal("<0.1%", ns.Performance.Format(0.0005))
    assert.are.equal("0.4%", ns.Performance.Format(0.004))
    assert.are.equal("12%", ns.Performance.Format(0.123))
  end)

  it("maps shares to five levels", function()
    assert.are.equal(1, ns.Performance.Level(0))
    assert.are.equal(2, ns.Performance.Level(0.001))
    assert.are.equal(3, ns.Performance.Level(0.01))
    assert.are.equal(4, ns.Performance.Level(0.03))
    assert.are.equal(5, ns.Performance.Level(0.5))
  end)
end)
