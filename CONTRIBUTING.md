# Contributing

## Setup

Use the dev container for all project tools:

```sh
devc up
devc luacheck .
devc stylua .
devc busted
```

Run the checks before committing.

To load edits in WoW, symlink the add-on folder into the AddOns folder of each client:

```sh
git config core.fileMode false
ln -s "$PWD" "/Applications/Games/World of Warcraft/_retail_/Interface/AddOns/AddOnListPlus"
```

Use the AddOns folder of the WoW Forever and Classic clients the same way.

## Layout

- `AddOnListPlus.toc` — one add-on for WoW Forever, retail, Classic Era, TBC Anniversary and MoP Classic.
- `Sets.lua`, `Conditions.lua`, `Resolver.lua`, `Sync.lua`, `Performance.lua` — sets, conditions, the add-ons a character should have enabled, the difference to what's running, and the impact levels; pure Lua, unit-tested.
- `Game.lua` — the only file that reads or changes the game's add-on state.
- `UI/` — hooks into the game's AddOn List, the sets panel, reload prompt, tooltip, game menu button, settings, slash commands and API; checked in-game.

## How it fits the AddOn List

The add-on extends Blizzard's `AddonList` instead of replacing it:

- `hooksecurefunc("AddonList_InitAddon")` restyles each row after Blizzard draws it: checkbox state for the selected set, the performance bar, and Blizzard's status text moved left of the bar.
- The row checkboxes' `OnClick`, the rows' `SetEnabledAll` (behind the context menu's group and reset entries) and the Enable All and Disable All buttons edit the selected set. After each edit the sets are applied to this character's enabled add-ons, so Blizzard's own reload detection, Okay and Cancel keep working.
- Edits to sets are dropped unless the list closes through Okay (`OkayButton` `PreClick`), like Blizzard drops checkbox changes on Cancel.
- The game menu rebuilds its buttons each time it opens; a hook on `GameMenuFrame:InitButtons` renames the AddOns button.

## Assets

The add-on icon is `Assets/logo.svg`. WoW loads only uncompressed, power-of-two, 32-bit RGBA TGA files, referenced without the extension. The SVG uses filters, so render it in headless Chrome and convert it with ImageMagick:

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu --hide-scrollbars \
  --default-background-color=00000000 --window-size=256,256 \
  --screenshot="$PWD/Assets/logo.png" "file://$PWD/Assets/logo.svg"
magick Assets/logo.png -resize 256x256 -depth 8 -type TrueColorAlpha -compress none TGA:Assets/logo.tga
```

Only the TGA ships; `.pkgmeta` ignores the PNG and SVG.

## Screenshots

README images come from the screenshot tour, never hand-taken screenshots. `/alp shot tour` closes the AddOn List, swaps in example sets (Raid, Mythic+, Bank alt, Druid, filled with matching installed add-ons), stages each view (`VIEWS` in `UI/ScreenshotTour.lua`), captures it on a black and a white backdrop with all other UI hidden, and restores your sets at the end. Keep the mouse off the window while it runs. `/alp shot tour sets` runs one view; `/alp shot` captures the open list as it is. Then turn each pair into a transparent PNG in `docs/images/`:

```sh
scripts/process-shots.sh              # after /alp shot tour
scripts/process-shots.sh sets         # after /alp shot tour sets
```

The script reads the retail Screenshots folder; set `SHOTS_DIR` for other clients. ImageMagick is required, `pngquant` and `oxipng` are optional. A new view needs `VIEWS`, the `views` list in `process-shots.sh` (same order) and the README updated together. Both tools ship only in development checkouts: `@do-not-package@` and `.pkgmeta` cut them from releases.

## Translations

Every text passed to `L[]` needs an entry in each locale file the TOC loads; `spec/locale_spec.lua` fails while one is missing or unused. A new language is a `Locales/<locale>.lua` file listed in `AddOnListPlus.toc`; the test picks it up from there.

## Changelog

Update `CHANGELOG.md` for player-facing changes. One flat list; start each entry with **[New]**, **[Change]**, or **[Fix]**, ordered New, Change, Fix. Phrase **[Fix]** entries as the misbehavior that stopped ("…no longer…").

End an entry that comes from an issue with a full Markdown link, `([#2](https://github.com/whytspace/AddOnListPlus/issues/2))`.

## Releases

Start from a clean `main` branch:

```sh
scripts/release.sh
```

Versions are a plain counter (`v1`, `v2`, …), no semantic versioning. The script bumps `## Version` in `AddOnListPlus.toc`, turns `## Unreleased` in the changelog into the new version, runs the checks, commits and tags. It does not push. Pushing a `v*` tag builds the zip with the BigWigs packager and publishes the GitHub release; only that version's changelog section goes into the release notes. CurseForge also needs `## X-Curse-Project-ID` in `AddOnListPlus.toc` and the `CF_API_TOKEN` repository secret.

## Project rules

- Support WoW Forever, current retail and the Classic clients. Guard APIs that not every client has.
- Extend the game's AddOn List; don't rebuild it. Prefer `hooksecurefunc` and `HookScript` over replacing Blizzard functions.
- Use `WowScrollBox`, `MinimalScrollBar` and `MenuUtil`. Avoid legacy UI systems.
- Icons are optional: check that an atlas or file exists (`C_Texture.GetAtlasInfo`, `GetFileIDFromPath`) and show the label without it otherwise.
- Pure logic needs unit tests. Verify UI changes in-game with `/reload`.
