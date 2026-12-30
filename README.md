<p align="center">
  <img src="Assets/logo.png" alt="AddOn List+" width="160">
</p>

# AddOn List+

**English** · [Deutsch](README.de.md)

**A modern take on Addon Control Panel (ACP): keep your add-ons in sync across all your characters with sets, right inside the game's own AddOn List.**

Over more than two decades of World of Warcraft, the AddOn List has become pretty good: search, categories, icons, even CPU numbers. AddOn List+ adds the few things it still lacks.

The biggest one: **keeping add-ons in sync across characters**. The game gives each character a single list, and those lists drift apart as add-ons come and go. AddOn List+ uses sets instead, and every character automatically loads the sets that apply to it.

Everything happens in the game's own window and looks like it belongs there. No extra windows, no new interface to learn.

![Sets on the left, and the add-ons they add up to for a character in a raid](docs/images/sets.png)

## Features

- **Sets** on the left side of the list. A set can be limited to characters, classes, a faction, professions, guilds or just some of their ranks, a level range or a location such as raids, Mythic+ dungeons or Delves, or to all except the ones you pick.
- **Add or remove:** a set adds its add-ons or removes them, for example to turn off what you don't need in raids. Sets apply from top to bottom; drag them to change the order.
- **Your character's add-ons:** the last entry below your sets shows what they add up to for the character you're playing. Hover an add-on to see which sets decide that.
- **Overrides:** switch a set always on or always off for the character you're playing, whatever its conditions say.
- **Pause anytime:** turn off "Manage" for a character to change its add-ons without touching your sets. Handy for testing.
- **Reload prompt** after login or a zone change, when your loaded add-ons don't match your sets. **Show in list** opens the AddOn List with only the add-ons that will change.
- **New add-ons** go into your Default set automatically.
- **Dependencies:** enabling an add-on also enables the add-ons it needs. Its modules stay as you set them; with a set selected, right-click an add-on to add or remove it together with its modules. If your sets remove an add-on that others need, those are flagged in your character's add-ons.
- **CPU usage** for each loaded add-on, with a small graph of the last minute.
- **Grouping** by category, by set, or as one alphabetical list.
- **Filter** for the enabled or disabled add-ons, the ones a reload changes, or the ones in the selected set.

![The reload window, listing the add-ons to enable and disable](docs/images/reload.png)

## Getting started

1. Open the AddOn List from the game menu or with `/alp`.
2. Start with the add-ons this character uses, or from scratch.
3. Click **New set**, choose whether it adds or removes add-ons, tick them, and right-click it to add conditions for when it applies.
   Tip: right-click an add-on to choose all its sets at once, or shift-click it to move it into the selected set and out of the others. That makes it easy to split up your list later.

![A set's type and conditions in its right-click menu](docs/images/conditions.png)

## Commands

- `/alp` opens the AddOn List.
- `/alp sync` checks your sets right away, instead of waiting for the next login or zone change.
- `/alp why` lists which sets apply to this character and why the others don't. Handy when an add-on doesn't load and you can't tell why.
- `/alp all on <set>` and `/alp all off <set>` switch a set for all characters.
- `/alp char on <set>` and `/alp char off <set>` switch a set always on or always off for the character you're playing. `/alp char reset <set>` goes back to the setting for all characters.
- List several steps, as in `/alp char on,reset <set>`, and each use takes the next one.

## Switching sets on and off

Need some add-ons only now and then, like for streaming? Put them in a set, switch it off for all characters, and override it for the one you're playing.

Or use a macro, which switches the override on and off:

```
/alp char on,reset Streaming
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
