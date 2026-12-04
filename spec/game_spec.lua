local addon = require("spec.helpers.addon")

-- Game.lua against a fake client: installed add-ons as { name, deps, lod, enabled }.
describe("Game", function()
  local ns, installed, calls, instance, player

  local function find(name)
    for _, entry in ipairs(installed) do
      if entry.name == name then
        return entry
      end
    end
  end

  before_each(function()
    installed = {
      { name = "Bagnon", deps = { "BagBrother", "", 7 }, enabled = true },
      { name = "BagBrother", enabled = false },
      { name = "Bagnon_Config", deps = { "Bagnon" }, lod = true, enabled = false },
      { name = "Blizzard_AuctionHouseUI", enabled = true },
    }
    calls = {}
    instance = { "Dalaran", "none", 0 }
    player = { name = "Babyface", realm = "Dalaran" }
    ns = addon.load({
      UnitGUID = function()
        return "Player-1-0001"
      end,
      UnitName = function()
        return player.name, player.surname
      end,
      GetRealmName = function()
        return player.realm
      end,
      UnitClass = function()
        return "Druid", "DRUID"
      end,
      UnitFactionGroup = function()
        return "Horde"
      end,
      UnitLevel = function()
        return 80
      end,
      GetMaxLevelForPlayerExpansion = function()
        return 80
      end,
      GetInstanceInfo = function()
        return unpack(instance)
      end,
      C_AddOns = {
        GetNumAddOns = function()
          return #installed
        end,
        GetAddOnName = function(index)
          return installed[index].name
        end,
        GetAddOnTitle = function(index)
          return installed[index].name .. " title"
        end,
        GetAddOnMetadata = function()
          return nil
        end,
        GetAddOnDependencies = function(index)
          return unpack(installed[index].deps or {})
        end,
        IsAddOnLoadOnDemand = function(index)
          return installed[index].lod
        end,
        GetAddOnEnableState = function(name)
          return find(name).enabled and 2 or 0
        end,
        EnableAddOn = function(name, character)
          calls[#calls + 1] = { "enable", name, character }
        end,
        DisableAddOn = function(name, character)
          calls[#calls + 1] = { "disable", name, character }
        end,
      },
    })
  end)

  it("reads installed add-ons without Blizzard's own, keeping only named dependencies", function()
    local catalog = ns.Game.Catalog()
    assert.are.same({ "Bagnon", "BagBrother", "Bagnon_Config" }, catalog.names)
    assert.are.same({ index = 1, title = "Bagnon title", deps = { "BagBrother" }, lod = false }, catalog.byName.Bagnon)
    assert.is_true(catalog.byName.Bagnon_Config.lod)
  end)

  it("lists the add-ons this character has enabled", function()
    assert.are.same({ Bagnon = true }, ns.Game.Enabled(ns.Game.Catalog()))
  end)

  it("changes only the add-ons that differ from the target, for this character", function()
    ns.Game.Apply(ns.Game.Catalog(), { BagBrother = true })
    assert.are.same({
      { "disable", "Bagnon", "Player-1-0001" },
      { "enable", "BagBrother", "Player-1-0001" },
    }, calls)
  end)

  it("describes the player and where they are", function()
    local ctx = ns.Game.Context()
    assert.are.same({
      character = "Babyface-Dalaran",
      class = "DRUID",
      faction = "Horde",
      level = 80,
      maxLevel = true,
      instance = "none",
      mythic = false,
      delve = false,
    }, ctx)
  end)

  it("counts Mythic and Mythic Keystone dungeons as Mythic, Heroic not", function()
    for difficulty, mythic in pairs({ [2] = false, [8] = true, [23] = true }) do
      instance = { "The Stonevault", "party", difficulty }
      assert.are.equal(mythic, ns.Game.Context().mythic, "difficulty " .. difficulty)
    end
    instance = { "Liberation of Undermine", "raid", 23 }
    assert.is_false(ns.Game.Context().mythic)
  end)

  it("names a WoW Forever character by name and surname, as it has no realm", function()
    player = { name = "Lestor", surname = "Gilhorn", realm = "" }
    assert.are.equal("Lestor Gilhorn", ns.Game.Context().character)
    assert.are.equal("Lestor-", ns.Game.LegacyCharacterName())
  end)

  it("has no legacy name where characters are named by realm", function()
    assert.is_nil(ns.Game.LegacyCharacterName())
  end)
end)
