# Factions

Data: `data/factions/<id>.tres` (`FactionData`). One spec for each faction, from `faction_template.md`.

## Independent (user, 2026-12-31)

`independent` is not a faction with a spec and has no ship design.

- It owns places that no faction holds: station modules, station layouts and civil traffic.
- Its ships come from other factions.
- The player can start as Independent. Not built: the start faction is fixed in `data/world_config.tres`
  (`player_faction`, today `civic_transit_union`).

## Removed

- `militia` (obsolete, 2026-12-31).
- `pirate`, "Free Raiders" (2026-12-30): merged into the Rust Warlords.
- `axum` (2026-12-31): merged into the Maelstrom Syndicate.
