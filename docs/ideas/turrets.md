# Turrets

Status: in spec (user 2026-12-14). Built-in turrets: system-weapons_and_projectiles.md §5 Built-in Turrets, system-ship.md §5 Turret Nodes (branch `feat/blender-ships`).

## User's idea
- A turret must look like the ship it belongs to (faction style).
- So the turret is built with the ship, and carries its own hardpoint where a weapon mounts.
- Make one plan for turrets for all factions before building turrets for one ship.
- Weapon models are already only barrels. The box at the back is filler: it lets a barrel mount at odd angles without a gap, and it is usually covered (user 2026-12-14).
- User likes turrets built into the ship (file organisation, variety), but can be convinced of one set per faction. Asks: how does Godot turn a built-in turret? What if a turret carries several hardpoints, and what sets how many?

## Now (as built, for reference)
- A hardpoint is an empty on the hull. Its type (`fixed`, `gimbal`, `partial_turret`, `full_turret`) sets the arc.
- The weapon model turns; nothing else turns. No traverse speed.

## Claude's proposal (not decided)
Three layers, each with one owner:
1. **Seat** (hull part, faction kit): the flat ring on the hull. Already modelled on the Accord parts.
2. **Turret body** (faction kit, one model per faction and size): the housing that turns. Carries a `WeaponMount` empty where the weapon goes. Exists only on `partial_turret` and `full_turret` hardpoints. Fixed and gimbal hardpoints have no body.
3. **Weapon** (weapon content, shared by all factions): only the barrel part, without its box. Mounts on the `WeaponMount`, or directly on the seat for fixed and gimbal.

How it fits the game:
- The turret body is picked by (faction, hardpoint size), not per ship. One body serves every ship of that faction.
- The body turns (yaw). The weapon rides on it. Later: traverse speed per body size.
- Body hit points: the hardpoint damage state already exists; a destroyed body could show as wrecked.
- Weapon size must fit the body size (small or medium); bigger sizes later (cruiser, capital).

## Open questions (Claude's)
1. Turret body: a part of the ship kit (one per ship), or one set per faction (shared)? Claude suggests per faction.
2. Do gimbal hardpoints get a small faction body too, or only turrets?
4. Does a turret body add stats (hit points, armour, traverse speed), or is it only a look?
5. Can the player change the body (as an item), or is it fixed by faction?

## Claude's answer to the user's questions (not decided)
- **Both:** turret bodies are kit parts of the faction (like prows), and a ship recipe picks them. The ship's `parts.blend` holds them, so the turret is built in. No new file at runtime.
- **Turning in Godot:** a turret node (`Turret_<id>`) is a child of its hull part. The hardpoint empties are children of the turret node. The game turns the turret node about its up axis, and the hardpoints and weapons follow. The barrels do not turn alone on a turret.
- **Several hardpoints:** all hardpoints on one turret share one aim. The turret aims from its own centre; it fires its barrels together.
- **How many:** the turret body model decides, by the empties built into it. Suggested rule: body size sets the count (small 1, medium 2, large 3), all with the same weapon size.
- **Collision:** a turret hull that is round seen from above does not change when it turns, so its collision can stay fixed on the ship.
