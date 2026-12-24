local addon = require("spec.helpers.addon")

-- Game.lua against a fake client: installed add-ons as { name, deps, enabled }.
describe("Game", function()
  local ns, env, installed, calls, instance, player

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
      { name = "Bagnon_Config", deps = { "Bagnon" }, enabled = false },
      { name = "Blizzard_AuctionHouseUI", enabled = true },
    }
    calls = {}
    instance = { "Dalaran", "none", 0 }
    player = { name = "Babyface", realm = "Dalaran" }
    ns, env = addon.load({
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
      GetGuildInfo = function()
        if player.guild then
          return unpack(player.guild)
        end
      end,
      GetProfessions = function()
        return unpack(player.professions or {}, 1, 6)
      end,
      GetProfessionInfo = function(index)
        return "Profession", 0, 1, 100, 0, 0, index * 10
      end,
      IsInGuild = function()
        return player.guild ~= nil
      end,
      C_Club = {
        GetGuildClubId = function()
          return player.clubId
        end,
      },
      C_GuildInfo = {
        GetGuildTabardInfo = function()
          return player.tabard
        end,
      },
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
        GetAddOnMetadata = function(index, field)
          return installed[index].meta and installed[index].meta[field]
        end,
        GetAddOnSecurity = function(index)
          return installed[index].security or "INSECURE"
        end,
        GetAddOnDependencies = function(index)
          return unpack(installed[index].deps or {})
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
    assert.are.same({ index = 1, title = "Bagnon title", deps = { "BagBrother" } }, catalog.byName.Bagnon)
  end)

  it("lists the add-ons this character has enabled", function()
    assert.are.same({ Bagnon = true }, ns.Game.Enabled(ns.Game.Catalog()))
  end)

  it("lists every installed add-on as the game's list has it, Blizzard's own included", function()
    installed[1].meta = { Group = "Bagnon", Category = "Bags" }
    installed[3].meta = { Group = "Bagnon" }
    installed[4].security = "SECURE"
    assert.are.same({
      { name = "Bagnon", title = "Bagnon title", group = "Bagnon", category = "Bags", secure = false, index = 1 },
      { name = "BagBrother", title = "BagBrother title", secure = false, index = 2 },
      { name = "Bagnon_Config", title = "Bagnon_Config title", group = "Bagnon", secure = false, index = 3 },
      { name = "Blizzard_AuctionHouseUI", title = "Blizzard_AuctionHouseUI title", secure = true, index = 4 },
    }, ns.Game.Entries())
  end)

  it("lists add-ons where the client doesn't tell which are secure", function()
    env.C_AddOns.GetAddOnSecurity = nil
    assert.is_false(ns.Game.Entries()[4].secure)
  end)

  it("tells which of the listed add-ons this character has enabled, Blizzard's own included", function()
    assert.are.same({ Bagnon = true, Blizzard_AuctionHouseUI = true }, ns.Game.EnabledAmong(ns.Game.Entries()))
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
      professions = {},
      level = 80,
      maxLevel = true,
      instance = "none",
      mythic = false,
      delve = false,
    }, ctx)
  end)

  it("names the guild by its club id, with the player's rank", function()
    player.guild = { "Raiders", "Raidtwink", 3, "Zuluhed" }
    player.clubId = 116559792
    local ctx = ns.Game.Context()
    assert.are.equal(116559792, ctx.guild)
    assert.are.equal("Raidtwink", ctx.guildRank)
    assert.is_false(ns.Game.GuildPending())
  end)

  it("reads the guild emblem and its color, if the tabard has a design", function()
    assert.is_nil(ns.Game.GuildEmblem())
    player.tabard = {
      emblemStyle = 131,
      emblemColor = {
        GetRGB = function()
          return 1, 0.5, 0
        end,
      },
    }
    assert.are.same({ style = 131, r = 1, g = 0.5, b = 0 }, ns.Game.GuildEmblem())
  end)

  it("reads every profession slot, past the unlearned ones", function()
    player.professions = { 17, nil, nil, 35, 18, 12 }
    assert.are.same({ [170] = true, [350] = true, [180] = true, [120] = true }, ns.Game.Professions())
  end)

  it("reads professions from the skill lines on Classic Era and TBC Anniversary", function()
    local skills = { { "Secondary Skills", 1 }, { "Fishing" }, { "Weapon Skills", 1 }, { "Axes" } }
    local names = { [356] = "Fishing", [185] = "Cooking" }
    env.GetNumSkillLines = function()
      return #skills
    end
    env.GetSkillLineInfo = function(index)
      return unpack(skills[index])
    end
    env.C_TradeSkillUI = {
      GetTradeSkillDisplayName = function(id)
        return names[id]
      end,
    }
    for _, project in ipairs({ 2, 5 }) do
      env.WOW_PROJECT_ID = project
      assert.are.same({ [356] = true }, ns.Game.Professions(), "project " .. project)
    end
  end)

  it("waits for a guild the game hasn't loaded yet", function()
    player.guild = { "Raiders", "Raidtwink", 3 }
    assert.is_nil(ns.Game.Context().guild)
    assert.is_true(ns.Game.GuildPending())
  end)

  it("reads the controller UI setting, only where the client has it", function()
    local cvars = {}
    env.C_CVar = {
      GetCVar = function(name)
        return cvars[name]
      end,
    }
    env.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
    env.C_InputInterfaceStyle = {
      GetCurrentStyle = function()
        return tonumber(cvars.InputDeviceInterfaceStyle)
      end,
    }
    assert.is_nil(ns.Game.Context().interface)
    cvars.InputDeviceInterfaceStyle = "0"
    assert.are.equal("keyboard", ns.Game.Context().interface)
    cvars.InputDeviceInterfaceStyle = "1"
    assert.are.equal("controller", ns.Game.Context().interface)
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
