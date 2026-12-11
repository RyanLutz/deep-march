# Player death and respawn

Status: decided (user, 2026-11-26). Not built.

## Respawn
- "SHIP LOST" screen with the cause, then respawn at the last friendly station location visited
  ("visited" = warped into it until docking exists).
- Respawn ship: the same ship and loadout if insured; else a faction starter vessel.
- Multiplayer: each player respawns separately; the session continues.

## Escorts after the owner dies
- Escorts stay, finish their last order, then switch to defensive.
- Each escort retreats on its own at 50% hull (threshold adjustable later) and warps to the last friendly
  station the owner visited, where it waits.
- Retrieval: within 3 km of the owner, out of combat, waiting escorts rejoin the escort queue automatically.
- Destroyed escorts: insured escorts respawn at the last friendly station visited; uninsured escorts are gone.

## Claude notes
- "Visited = warped into it until docking exists": docking is now built. Check this rule before the spec.
