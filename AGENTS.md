# Agent Notes

Read `CONTRIBUTING.md` for setup, checks, changelog, and project rules. Notes here cover what an agent can't derive from the repo.

- Targets current retail (Midnight, 12.x) and **WoW Forever** (game type `camelot`, Interface 16001) first, Classic second. Training data is stale for these clients — don't trust it for API behavior.
- For uncertain live-client behavior, ask the user to run a short in-game `/dump` — one or two copy-pasteable lines — instead of guessing.
- Blizzard's own UI is the API reference: https://github.com/Ketho/wow-ui-source-forever for WoW Forever, https://github.com/Gethe/wow-ui-source (branch `live`) for retail, branches `classic_era`, `classic_anniversary` and `classic` for the Classic clients. `Blizzard_AddOnList/AddonList.lua` is nearly identical across all of them.
- CurseForge summary (one per project, English): "A modern take on Addon Control Panel (ACP): keep your add-ons in sync across all your characters with sets, right inside the game's own AddOn List."
- The add-on is a spiritual successor to Addon Control Panel (ACP) but shares no code with it. `/acp` belongs to ACP and BetterAddonList, `/addons` to BetterAddonList; ours is `/alp`.
