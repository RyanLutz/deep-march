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

## Grapple and tractor beam (user, 2026-12-26)

- They are similar and can have similar uses, but they are different tools.
- Grapple: a physical cable, fired. It pulls with a yank. Enough force breaks it, then it must be fired again.
  It does not work while the target's shields are up. An electrified grapple can disable a ship.
- Tractor beam: holds with a constant force. A ship with more thrust can escape, so EMP the ship first.
- Targets: ships, wrecks and cargo, asteroids.
- Break free: shoot the line or the launcher, or pull hard with thrust.
- Shots do not break a tractor beam. Only lasers break cables.
- Player use, grapple: in a fire group, aimed with the mouse.
- Player use, tractor beam (user, 2026-12-26): target a ship, then press a hotkey.

Claude's notes: both can use one tether force (equal and opposite, physics only). It needs shields, EMP and
disable effects; EMP does not exist yet. This also answers part of [towing](towing.md).

