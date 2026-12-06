# Agent Notes

Read `CONTRIBUTING.md` for setup, checks, changelog, and project rules. Notes here cover what an agent can't derive from the repo.

- Use the `ws-wow-addons` skill for client context, API lookup, and in-game probe rules.
- Targets current retail (Midnight, 12.x) and **WoW Forever** first, Classic second. `Blizzard_AddOnList/AddonList.lua` is nearly identical across all clients.
- CurseForge summary (one per project, English): "A modern take on Addon Control Panel (ACP): keep your add-ons in sync across all your characters with sets, right inside the game's own AddOn List."
- The add-on is a spiritual successor to Addon Control Panel (ACP) but shares no code with it. `/acp` belongs to ACP and BetterAddonList, `/addons` to BetterAddonList; ours is `/alp`.
