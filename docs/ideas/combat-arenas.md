# Combat arenas

A test tool to refine combat (user 2026-12-31). Possibly shipped later.

## Parts
- Several arenas. Arenas are locations.
- Game modes, to test different combat mechanics.
- Arena configuration UI.
- Arena respawn UI.

## Modes
- Death match, team death match.
- Domination, capture the flag, sabotage.
- **Asteroid haul:** tow asteroids and collect as many as possible into an area or a station door.
  Larger asteroid = more points. Enemies can cut the tether and take the asteroid. Delivered asteroids are safe. A timer ends the match.
- **Flagship:** user likes it. Claude's proposal: each team protects one large ship, boarding captures it.
- **Carrier war:** accepted. Claude's proposal: ships repair and refit at their carrier, losing it ends respawns.
- **Blackout** (EMP and jamming against objectives): shelved, user needs to think more.

## Claude's suggestions (not decided)
- Keep arena (location) and mode (`content/game_modes/`) as separate data, so each mode runs on each arena.
- Build death match and team death match first: bots need new behavior for objective modes.

## UI (user 2026-12-31)
Figma "Deep March - UI Design System", page Loadout: frames 7, 7b and 8.
- Player loadout screen: hull select with a drawer (search, size, faction), save / load / delete named loadouts.
- Arena setup (admin): arena, mode, rules, allowed ship sizes and factions, presets.
- Bots fill empty slots until players take them, so setup asks for a player count only (most modes).
- Each mode may have its own options.
- Ship sizes are S1 to S7, S0 is drones (user 2026-12-31). Setup shows them as a checkbox group. Sizes are in data (`system-ship.md` §13.1).
- Score screen (frame 9). Claude's proposed match flow, user to review: join, loadout, spawn, death, loadout with countdown, respawn, timer ends, score screen, rematch or setup.
- Frames 10 join, 11 respawn, 12 match HUD, 13 load loadout. Claude's proposals, user to review: a join takes a bot's place; hold K for scores (key not checked).
- User answers 2026-12-31: dedicated server admin is the first player; friendly fire is a setup option; first arenas are open space, asteroid belt, station ruins, hollow asteroid; objective bots come after the screens. Spec: `spec/system-arena/system-arena.md`.
