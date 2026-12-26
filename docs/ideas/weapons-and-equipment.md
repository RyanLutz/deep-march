# Weapons and equipment

Talk of 2026-12-26. Not approved as a spec. Built-in turrets: `turrets.md`.

## User

- The weapon system must not block the pirate faction behaviors.
- Grapples, tractor beams, jammers, radars and similar need a data grouping.

## State of the code (Claude, read 2026-12-26, not tested in play)

- Built: five archetypes, fixed / gimbal / turret hardpoints, turrets, heat, power, shields.
- All 5 weapons are small. Capital ships fire small weapons from large mounts.
- Weapons never damage hardpoints: `DamageResolver._query_hardpoint_at_position` looks only at direct
  children. No engine damage exists.
- `ModuleDefinition.ability` is not built.
- No jammer, decoy, tractor beam, grapple or boarding clamp. Guided weapons: `auto_lock` only.
- Weapon models: one hand-made mesh per folder with a `Muzzle` point, exported `.glb`, faction colour.
  No parts, no sizes above small, no build script.

## To build (Claude's proposal, the user has not decided)

- Three groups. Weapons: on a hardpoint (guns, lasers, missiles). Tools: on a hardpoint, aimed (grapple,
  tractor beam, mining beam, boarding clamp). Systems: internal slot, not aimed (radar, jammer, decoy,
  shield).
- Each item is a data file that selects a generic effect (damage, pull, jam, detect).
- Radar follows the ranges in `../spec/system-sensors/system-ship_identification.md`.
- One weapon kit file, built by a script like the ships, sizes small to capital.
- Medium, large and capital weapons. Hardpoint and engine damage.
