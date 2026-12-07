<p align="center">
  <img src="Assets/logo.png" alt="AddOn List+" width="160">
</p>

# AddOn List+

**English** · [Deutsch](README.de.md)

**A modern take on Addon Control Panel (ACP): keep your add-ons in sync across all your characters with sets, right inside the game's own AddOn List.**

Over more than two decades of World of Warcraft, the AddOn List has become pretty good: search, categories, icons, even CPU numbers. AddOn List+ adds the few things it still lacks.

The biggest one: **keeping add-ons in sync across characters**. The game gives each character a single list, and those lists drift apart as add-ons come and go. AddOn List+ uses sets instead, and every character automatically loads the sets that apply to it.

Everything happens in the game's own window and looks like it belongs there. No extra windows, no new interface to learn.

![A set's conditions in the AddOn List](docs/images/conditions.png)

## Features

- **Sets** on the left side of the list. A set can be limited to characters, classes, a faction, professions, guilds or just some of their ranks, a level range or a location such as raids, Mythic+ dungeons or Delves. All sets that apply are combined.
- **Reload prompt** after login or a zone change, when your loaded add-ons don't match your sets.
- **New add-ons** go into your Default set automatically.
- **Dependencies:** enabling an add-on also enables the add-ons it needs. Its modules stay as you set them; right-click an add-on to switch it together with its modules.
- **CPU usage** for each loaded add-on, with a small graph of the last minute.
- **Grouping** by category, by set, or as one alphabetical list.

![The AddOn List grouped by set](docs/images/by-set.png)

## Getting started

1. Open the AddOn List from the game menu or with `/alp`.
2. Start with the add-ons this character uses, or from scratch.
3. Click **New set**, tick its add-ons, and right-click it to choose where it applies.
   Tip: shift-click an add-on to move it into the selected set and out of all others. That makes it easy to split up your list later.

## Commands

- `/alp` opens the AddOn List.
- `/alp sync` checks your sets right away, instead of waiting for the next login or zone change.
- `/alp why` lists which sets apply to this character and why the others don't. Handy when an add-on doesn't load and you can't tell why.
- `/alp on <set>` and `/alp off <set>` switch a set on or off. A switched-off set never applies.
- `/alp toggle <set>` switches a set on if it's off, and off if it's on.

## Switching sets on and off

Need some add-ons only now and then, like for streaming? Put them in a set and switch it with a macro:

```
/alp toggle Streaming
/reload
```

## For add-on authors

Sets can be read and changed through the API in [`UI/API.lua`](UI/API.lua).

## Install

- **CurseForge:** install [AddOn List+](https://www.curseforge.com/wow/addons/addon-list-plus) with the CurseForge app.
- **Manually:** copy the `AddOnListPlus` folder into `World of Warcraft/_retail_/Interface/AddOns` (`_forever_` for WoW Forever, `_classic_era_`, `_anniversary_` or `_classic_` for Classic).

## Thanks and inspiration

For many years, [Addon Control Panel](https://www.curseforge.com/wow/addons/acp) was how I managed add-ons in game, and it inspired AddOn List+. After passing through many maintainers, it felt time for a fresh start that builds on the game's own AddOn List. AddOn List+ is written from scratch and uses none of its code.

## Feedback

Found a bug or have an idea for a new feature? Let us know on [GitHub](https://github.com/whytspace/AddOnListPlus/issues).

## License

Released under the [GNU GPLv3](LICENSE). Forks must stay open and credit "AddOn List+ by whytspace".
