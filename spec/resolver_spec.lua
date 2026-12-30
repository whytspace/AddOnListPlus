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

  it("follows the character's override whatever the conditions and the shared switch say", function()
    set.disabled = true
    Conditions.Toggle(set, "class", "MAGE")
    ns.Sets.SetOverride(set, addon.ctx.character, "on")
    assert.are.same({ true, {} }, { Conditions.Matches(set, addon.ctx) })
    local other = setmetatable({ character = "Other-Dalaran" }, { __index = addon.ctx })
    assert.is_false((Conditions.Matches(set, other)))

    set.disabled = nil
    Conditions.Remove(set, "class")
    ns.Sets.SetOverride(set, addon.ctx.character, "off")
    assert.are.same({ false, { "override" } }, { Conditions.Matches(set, addon.ctx) })
    assert.is_true((Conditions.Matches(set, other)))
  end)

  it("turns a condition around to all except the ticked values", function()
    Conditions.Toggle(set, "class", "MAGE")
    Conditions.Toggle(set, "class", "PRIEST")
    Conditions.SetExcept(set, "class", true)
    assert.is_true((Conditions.Matches(set, addon.ctx)))
    Conditions.Toggle(set, "class", "DRUID")
    assert.are.same({ false, { "class" } }, { Conditions.Matches(set, addon.ctx) })
  end)

  it("excludes characters in any of the ticked professions, guilds or locations", function()
    local ctx = setmetatable({
      guild = "A",
      guildRank = "Member",
      professions = { [185] = true, [202] = true },
      instance = "party",
      mythic = true,
    }, { __index = addon.ctx })
    for key, values in pairs({
      profession = { [202] = true },
      guild = { A = { Member = true } },
      instance = { party = true },
    }) do
      local excluding = { addons = {}, conditions = { [key] = values }, except = { [key] = true } }
      assert.are.same({ false, { key } }, { Conditions.Matches(excluding, ctx) })
    end
    local others = {
      addons = {},
      conditions = {
        profession = { [171] = true },
        guild = { A = { Officer = true }, B = true },
        instance = { raid = true },
      },
      except = { profession = true, guild = true, instance = true },
    }
    assert.is_true((Conditions.Matches(others, ctx)))
  end)

  it("ignores a turned-around condition with nothing ticked", function()
    Conditions.SetExcept(set, "class", true)
    assert.is_true((Conditions.Matches(set, addon.ctx)))
  end)

  it("removes a condition together with its direction", function()
    Conditions.Toggle(set, "class", "MAGE")
    Conditions.SetExcept(set, "class", true)
    Conditions.Remove(set, "class")
    assert.is_true(Conditions.IsEmpty(set))
    assert.is_false(Conditions.IsExcept(set, "class"))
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

  describe("guilds", function()
    local ranks = { "Guild Master", "Officer", "Raider", "Raidtwink", "Member" }
    local function as(guild, rank)
      return setmetatable({ guild = guild, guildRank = rank }, { __index = addon.ctx })
    end

    it("matches a whole guild at any rank, and only listed ranks otherwise", function()
      Conditions.ToggleGuild(set, "A-Dalaran")
      Conditions.ToggleGuild(set, "B-Dalaran")
      Conditions.ToggleRank(set, "A-Dalaran", "Officer", ranks)
      Conditions.ToggleRank(set, "A-Dalaran", "Guild Master", ranks)
      Conditions.ToggleRank(set, "A-Dalaran", "Member", ranks)
      assert.is_true((Conditions.Matches(set, as("A-Dalaran", "Raider"))))
      assert.is_true((Conditions.Matches(set, as("A-Dalaran", "Raidtwink"))))
      assert.is_false((Conditions.Matches(set, as("A-Dalaran", "Member"))))
      assert.is_true((Conditions.Matches(set, as("B-Dalaran", "Member"))))
      assert.is_false((Conditions.Matches(set, as("C-Dalaran", "Raider"))))
      local matched, failed = Conditions.Matches(set, addon.ctx)
      assert.is_false(matched)
      assert.are.same({ "guild" }, failed)
    end)

    it("matches characters in no guild with No guild, next to guilds", function()
      Conditions.Toggle(set, "guild", Conditions.NO_GUILD)
      Conditions.ToggleGuild(set, "B")
      assert.is_true((Conditions.Matches(set, addon.ctx)))
      assert.is_true((Conditions.Matches(set, as("B", "Member"))))
      assert.is_false((Conditions.Matches(set, as("A", "Member"))))
    end)

    it("counts guilds by club id next to No guild", function()
      Conditions.Toggle(set, "guild", Conditions.NO_GUILD)
      Conditions.ToggleGuild(set, 116559792)
      Conditions.ToggleGuild(set, 42)
      assert.are.equal(3, Conditions.Count(set, "guild"))
      assert.are.equal(0, Conditions.Count(set, "class"))
    end)

    it("turns a whole guild into its other ranks when one is unticked", function()
      Conditions.ToggleGuild(set, "A")
      assert.are.equal("all", Conditions.GuildState(set, "A"))
      Conditions.ToggleRank(set, "A", "Member", ranks)
      assert.are.equal("some", Conditions.GuildState(set, "A"))
      assert.is_false(Conditions.HasRank(set, "A", "Member"))
      assert.is_true(Conditions.HasRank(set, "A", "Raider"))
    end)

    it("becomes the whole guild again once every rank is ticked", function()
      Conditions.ToggleRank(set, "A", "Raider", { "Raider", "Member" })
      assert.are.equal("some", Conditions.GuildState(set, "A"))
      Conditions.ToggleRank(set, "A", "Member", { "Raider", "Member" })
      assert.is_true(set.conditions.guild.A)
    end)

    it("ticks the whole guild from some ranks, and drops it after the last rank", function()
      Conditions.ToggleRank(set, "A", "Raider", ranks)
      Conditions.ToggleGuild(set, "A")
      assert.are.equal("all", Conditions.GuildState(set, "A"))
      Conditions.ToggleGuild(set, "A")
      assert.is_nil(set.conditions.guild)
      Conditions.ToggleRank(set, "A", "Raider", ranks)
      Conditions.ToggleRank(set, "A", "Raider", ranks)
      assert.is_nil(set.conditions.guild)
      assert.is_true(Conditions.IsEmpty(set))
    end)

    it("keeps a rank that is no longer in the guild until it is unticked", function()
      Conditions.ToggleRank(set, "A", "Raider", ranks)
      Conditions.ToggleRank(set, "A", "Member", ranks)
      local renamed = { "Guild Master", "Officer", "Core", "Raidtwink", "Member" }
      assert.is_false((Conditions.Matches(set, as("A", "Core"))))
      Conditions.ToggleRank(set, "A", "Raider", renamed)
      assert.are.same({ A = { Member = true } }, set.conditions.guild)
    end)
  end)

  it("matches any ticked profession of the character's", function()
    local cook = setmetatable({ professions = { [185] = true, [171] = true } }, { __index = addon.ctx })
    local none = setmetatable({ professions = {} }, { __index = addon.ctx })
    Conditions.Toggle(set, "profession", 202)
    assert.is_false((Conditions.Matches(set, cook)))
    Conditions.Toggle(set, "profession", 185)
    assert.is_true((Conditions.Matches(set, cook)))
    local matched, failed = Conditions.Matches(set, none)
    assert.is_false(matched)
    assert.are.same({ "profession" }, failed)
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
      { "Bagnon_Config", deps = { "Bagnon" } },
      { "DBM-Core" },
      { "DBM-Raids", deps = { "DBM-Core" } },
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
    local target = ns.Resolver.Target(db, addon.ctx, catalog, "AddOnListPlus")
    assert.are.same({ AddOnListPlus = true, Bagnon = true }, target)
  end)

  it("wants only itself when no set applies", function()
    db.sets[1].addons = { Bagnon = true }
    ns.Sets.SetOverride(db.sets[1], addon.ctx.character, "off")
    assert.are.same({ AddOnListPlus = true }, ns.Resolver.Target(db, addon.ctx, catalog, "AddOnListPlus"))
  end)

  it("ticks required add-ons along with an add-on, but not the add-ons that require it", function()
    assert.are.same({ "Bagnon", "BagBrother" }, ns.Resolver.Related(catalog, "Bagnon"))
    assert.are.same({ "DBM-Core" }, ns.Resolver.Related(catalog, "DBM-Core"))
    assert.are.same({ "DBM-Raids", "DBM-Core" }, ns.Resolver.Related(catalog, "DBM-Raids"))
    assert.are.same({ "Lonely" }, ns.Resolver.Related(catalog, "Lonely"))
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
    })
    assert.are.same({ "A", "B" }, ns.Resolver.Related(cycle, "A"))
  end)

  describe("with a subtractive set", function()
    local less

    before_each(function()
      db.sets[1].addons = { WeakAuras = true, Bagnon = true, BagBrother = true }
      less = ns.Sets.Create(db, "Less")
      ns.Sets.SetSubtractive(less, true)
      less.addons = { WeakAuras = true }
    end)

    it("removes its add-ons from the sets above it only", function()
      assert.are.same({ Bagnon = true, BagBrother = true }, ns.Resolver.Target(db, addon.ctx, catalog))
      ns.Sets.MoveTo(db, less.id, 1)
      assert.is_true(ns.Resolver.Target(db, addon.ctx, catalog).WeakAuras)
    end)

    it("lets a set below add an add-on again", function()
      ns.Sets.Create(db, "Again").addons = { WeakAuras = true }
      assert.is_true(ns.Resolver.Target(db, addon.ctx, catalog).WeakAuras)
    end)

    it("changes nothing while the set doesn't apply", function()
      less.disabled = true
      assert.is_true(ns.Resolver.Target(db, addon.ctx, catalog).WeakAuras)
    end)

    it("never removes this add-on", function()
      less.addons = { AddOnListPlus = true }
      assert.is_true(ns.Resolver.Target(db, addon.ctx, catalog, "AddOnListPlus").AddOnListPlus)
    end)

    it("keeps add-ons that require a removed one and names what they miss", function()
      less.addons = { BagBrother = true }
      db.sets[1].addons.Bagnon_Config = true
      local target = ns.Resolver.Target(db, addon.ctx, catalog)
      assert.is_true(target.Bagnon)
      assert.are.same({ "BagBrother" }, ns.Resolver.MissingDeps(catalog, target, "Bagnon"))
      assert.are.same({ "BagBrother" }, ns.Resolver.MissingDeps(catalog, target, "Bagnon_Config"))
      assert.are.same({}, ns.Resolver.MissingDeps(catalog, target, "WeakAuras"))
    end)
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

  it("looks up a change by add-on", function()
    assert.are.same({ A = "enable", b = "disable" }, ns.Sync.ByName({ enable = { "A" }, disable = { "b" } }))
  end)

  it("tells changes apart by what they enable and disable", function()
    local key = ns.Sync.Key({ enable = { "A" }, disable = { "b" } })
    assert.are.equal(key, ns.Sync.Key({ enable = { "A" }, disable = { "b" } }))
    assert.are_not.equal(key, ns.Sync.Key({ enable = { "b" }, disable = { "A" } }))
    assert.are_not.equal(key, ns.Sync.Key({ enable = { "A", "b" }, disable = {} }))
  end)

  it("reports only when asked to and nothing is in the way", function()
    local state = { mode = "ask", declined = false, inCombat = false, listShown = false }
    assert.is_true(ns.Sync.ShouldReport(state))
    for key, value in pairs({ mode = "ignore", declined = true, inCombat = true, listShown = true }) do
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
