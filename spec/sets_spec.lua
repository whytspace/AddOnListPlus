local addon = require("spec.helpers.addon")

describe("Sets", function()
  local ns, Sets, db

  before_each(function()
    ns = addon.load()
    Sets = ns.Sets
    db = ns.InitDB(nil)
  end)

  it("starts without sets; the setup creates a Default set that takes new add-ons", function()
    assert.are.same({}, db.sets)
    assert.is_false(Sets.IsSetUp(db))
    Sets.Seed(db, {}, {})
    assert.is_true(Sets.IsSetUp(db))
    assert.are.equal(1, #db.sets)
    assert.are.equal("Default", db.sets[1].name)
    assert.is_true(db.sets[1].autoAddNew)
  end)

  it("keeps saved sets when loading saved variables", function()
    local saved =
      ns.InitDB({ sets = { { id = 7, name = "Mine", addons = { DBM = true }, conditions = {} } }, nextSetId = 8 })
    assert.are.equal("Mine", saved.sets[1].name)
    assert.are.equal(8, saved.nextSetId)
  end)

  it("drops level conditions saved in the old format", function()
    local saved = ns.InitDB({
      sets = {
        { id = 1, name = "Default", addons = {}, conditions = {} },
        { id = 2, name = "Raid", addons = {}, conditions = { level = { max = true }, faction = { Horde = true } } },
      },
    })
    assert.are.same({ faction = { Horde = true } }, saved.sets[2].conditions)
  end)

  it("seeds the Default set with the enabled add-ons once", function()
    assert.is_true(Sets.Seed(db, { "A", "B", "C" }, { A = true, C = true }))
    assert.are.same({ A = true, C = true }, db.sets[1].addons)
    assert.are.same({ A = true, B = true, C = true }, db.known)
    assert.is_false(Sets.Seed(db, { "A", "B", "C" }, { B = true }))
    assert.are.same({ A = true, C = true }, db.sets[1].addons)
  end)

  it("adds new add-ons only to sets that take them", function()
    Sets.Seed(db, { "A" }, { A = true })
    local raid = Sets.Create(db, "Raid")
    local added = Sets.AddNew(db, { "A", "New" })
    assert.are.same({ "New" }, added)
    assert.is_true(db.sets[1].addons.New)
    assert.is_nil(raid.addons.New)
    assert.are.same({}, Sets.AddNew(db, { "A", "New" }))
  end)

  it("creates, renames and deletes sets; deleting the last one starts the setup again", function()
    Sets.Seed(db, {}, {})
    local raid = Sets.Create(db, "Raid")
    assert.is_true(Sets.Rename(db, raid.id, "  Raiding "))
    assert.are.equal("Raiding", raid.name)
    assert.is_false(Sets.Rename(db, raid.id, "   "))
    assert.is_true(Sets.Delete(db, db.sets[1].id))
    assert.are.same({ raid }, db.sets)
    assert.is_true(Sets.IsSetUp(db))
    assert.is_true(Sets.Delete(db, raid.id))
    assert.are.same({}, db.sets)
    assert.is_false(Sets.IsSetUp(db))
  end)

  it("sorts sets saved before they had an order by name, once", function()
    local saved = {
      sets = {
        { id = 1, name = "Default", addons = {}, conditions = {} },
        { id = 2, name = "zulu", addons = {}, conditions = {} },
        { id = 3, name = "Alpha", addons = {}, conditions = {} },
      },
    }
    local function ids()
      local list = {}
      for index, set in ipairs(ns.InitDB(saved).sets) do
        list[index] = set.id
      end
      return list
    end
    assert.are.same({ 3, 1, 2 }, ids())
    Sets.MoveTo(saved, 2, 1)
    assert.are.same({ 2, 3, 1 }, ids())
  end)

  it("moves a set up and down", function()
    local a, b, c = Sets.Create(db, "A"), Sets.Create(db, "B"), Sets.Create(db, "C")
    Sets.MoveTo(db, a.id, 3)
    assert.are.same({ b, c, a }, db.sets)
    Sets.MoveTo(db, a.id, 2)
    assert.are.same({ b, a, c }, db.sets)
  end)

  it("stops taking new add-ons when a set becomes subtractive", function()
    Sets.Seed(db, {}, {})
    local set = db.sets[1]
    Sets.SetSubtractive(set, true)
    Sets.AddNew(db, { "New" })
    assert.are.same({}, set.addons)
    assert.are.equal("\226\128\147 Default", Sets.Label(set))
    Sets.SetSubtractive(set, false)
    assert.is_nil(set.subtractive)
    assert.are.equal("+ Default", Sets.Label(set))
  end)

  it("moves add-ons into one set and out of the others", function()
    Sets.Seed(db, {}, {})
    local raid = Sets.Create(db, "Raid")
    local mplus = Sets.Create(db, "Mythic+")
    raid.addons = { DBM = true, ["DBM-Raids"] = true, Lib = true }
    db.sets[1].addons = { DBM = true }
    Sets.Move(db, mplus, { "DBM", "DBM-Raids", "Lib" }, { "DBM", "DBM-Raids" })
    assert.are.same({ DBM = true, ["DBM-Raids"] = true, Lib = true }, mplus.addons)
    assert.are.same({ Lib = true }, raid.addons)
    assert.are.same({}, db.sets[1].addons)
  end)

  it("leaves subtractive sets alone when moving add-ons", function()
    local raid = Sets.Create(db, "Raid")
    local less = Sets.Create(db, "Less")
    Sets.SetSubtractive(less, true)
    less.addons = { DBM = true }
    Sets.Move(db, raid, { "DBM" }, { "DBM" })
    assert.are.same({ DBM = true }, less.addons)
  end)

  it("lists the sets that include an add-on, in order", function()
    local raid = Sets.Create(db, "Raid")
    local pvp = Sets.Create(db, "PvP")
    Sets.SetAddOn(raid, "DBM", true)
    Sets.SetAddOn(pvp, "DBM", true)
    assert.are.same({ raid, pvp }, Sets.Containing(db, "DBM"))
    Sets.SetAddOn(pvp, "DBM", false)
    assert.are.same({ raid }, Sets.Containing(db, "DBM"))
  end)

  it("counts as set up again when a snapshot brings back deleted sets", function()
    Sets.Seed(db, { "A" }, { A = true })
    local snapshot = Sets.Snapshot(db)
    Sets.Delete(db, db.sets[1].id)
    Sets.Restore(db, snapshot)
    assert.is_false(Sets.Seed(db, { "A" }, {}))
    assert.are.same({ A = true }, db.sets[1].addons)
  end)

  it("restores a snapshot", function()
    Sets.Seed(db, {}, {})
    local snapshot = Sets.Snapshot(db)
    Sets.SetAddOn(db.sets[1], "A", true)
    Sets.Create(db, "Raid")
    Sets.Restore(db, snapshot)
    assert.are.equal(1, #db.sets)
    assert.is_nil(db.sets[1].addons.A)
    Sets.SetAddOn(db.sets[1], "B", true)
    assert.is_nil(snapshot.sets[1].addons.B)
  end)

  it("keeps overrides per character and drops the table with the last one", function()
    local raid = Sets.Create(db, "Raid")
    Sets.SetOverride(raid, "Main", "on")
    Sets.SetOverride(raid, "Bank", "off")
    assert.are.equal("on", Sets.Override(raid, "Main"))
    Sets.SetOverride(raid, "Main", nil)
    assert.are.same({ Bank = "off" }, raid.overrides)
    Sets.SetOverride(raid, "Bank", nil)
    assert.is_nil(raid.overrides)
  end)

  it("restores overrides and managed characters from a snapshot", function()
    Sets.Seed(db, {}, {})
    Sets.SetManaged(db, "Bank", false)
    local snapshot = Sets.Snapshot(db)
    Sets.SetManaged(db, "Bank", true)
    Sets.SetManaged(db, "Main", false)
    Sets.SetOverride(db.sets[1], "Main", "off")
    Sets.Restore(db, snapshot)
    assert.is_false(Sets.IsManaged(db, "Bank"))
    assert.is_true(Sets.IsManaged(db, "Main"))
    assert.is_nil(db.sets[1].overrides)
  end)

  it("finds a set by name, ignoring case and surrounding spaces", function()
    local raid = Sets.Create(db, "Raid")
    Sets.Create(db, "Bank alt")
    assert.are.equal(raid, Sets.FindByName(db, "  raid "))
  end)

  it("finds no set for an unknown or shared name", function()
    Sets.Create(db, "Raid")
    Sets.Create(db, "raid")
    assert.are.same({ nil, "missing" }, { Sets.FindByName(db, "Bank alt") })
    assert.are.same({ nil, "missing" }, { Sets.FindByName(db, nil) })
    assert.are.same({ nil, "ambiguous" }, { Sets.FindByName(db, "Raid") })
  end)

  it("renames a character in the saved characters and every set's conditions", function()
    db.characters["Lestor-"] = "DRUID"
    local raid = Sets.Create(db, "Raid")
    raid.conditions.character = { ["Lestor-"] = true, ["Zala-"] = true }
    Sets.SetOverride(raid, "Lestor-", "on")
    Sets.SetManaged(db, "Lestor-", false)
    local solo = Sets.Create(db, "Solo")
    Sets.RenameCharacter(db, "Lestor-", "Lestor Gilhorn")
    assert.are.same({ ["Lestor Gilhorn"] = "DRUID" }, db.characters)
    assert.are.same({ ["Lestor Gilhorn"] = true, ["Zala-"] = true }, raid.conditions.character)
    assert.are.same({ ["Lestor Gilhorn"] = "on" }, raid.overrides)
    assert.are.same({ ["Lestor Gilhorn"] = true }, db.unmanaged)
    assert.is_nil(solo.conditions.character)
  end)
end)
