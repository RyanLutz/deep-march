# Start systems

Status: raw. Needs a spec.

- Security level per system, from galaxy position and seeded noise. It later drives spawns and loot.
- Pick 3-6 start systems from the seed: high security, has a station, spread out. May include authored ones like `sol_start`.
- A new player gets a random one. A player who joins a friend starts in the friend's system.

## Search by criteria (user, 2026-12-15)

- Applies to single player and multiplayer starts.
- The game searches the galaxy for a start system by criteria, not from a fixed list. The player can choose a harder start.
- Claude's note: the galaxy has 80 000 systems and generation is deterministic from `galaxy_seed + system_id`, so a scan is cheap if the score uses catalog data and a hash only, without building the system. Check that belt density is in the catalog.
- Not built yet.

## Hard start (user, 2026-12-15, idea only, not to be built yet)

Should a hard start still have a station, or can the player start in an empty system with only their ship? Undecided.

## Open questions
- One shared galaxy per server?
- Factions in the start choice?

## Start difficulty levels (user, 2026-12-17, idea only, not for now)
- Start levels of difficulty are not built now. The spec covers the basic start only. Logged for later.
- Claude's suggestion (not decided), a ladder instead of a switch: easy = hub with market, repair and a patrol; normal = a hub; hard = a small outpost with repair and a thin market; hardest = no station, your ship in a quiet system with people in a neighbouring system within reach. Every start would still reach 3 to 6 systems.
