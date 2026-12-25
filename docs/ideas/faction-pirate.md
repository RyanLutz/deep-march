# Pirate faction: Corsair kit

Status: raw. See also [pirate presence](pirate-presence.md).

User: start of a pirate faction Corsair kit.

![Corsair kitbash sheet](faction-pirate-corsair-sheet.jpg)

Sheet modules: 01 command bridge, 02 heavy prow and ramming spikes, 03 main engine and
thruster block, 04 wing and weapon sponsons, 05 boarding claws and salvage harpoons,
06 dorsal turret and defense batteries, 07 auxiliary maneuvering pylons,
08 reinforced scrap armor panels.

Look: rust red plates, dark grey structure, spikes, red glow.

## Aesthetic

Ships built from salvaged and mismatched parts. Rust red and brown paint, with patches of
bare dark grey metal. Dented, welded and bolted. Shapes are blunt, uneven and asymmetric.
Spikes, hooks and ram plates at the front. Oversized crude engines with exposed pipes and a
dull orange glow. No clean lines, no logos, no matching paint.

Detail rules (user, 2026-12-15, "a good aesthetic rule for this faction"):

- Armour is bent scrap plate that wraps round the frame edges, uneven, as if hammered on.
- Small details are round pipes and conduits with elbows, clamps and flanges.
- No small rectangular blocks stuck on the hull. They read as debris on a magnet.

Style for concept images: highly stylized, but for space.

## Questions and suggestions (Claude)

- No hull or spine module on the sheet. Which part do the others mount to?
- Weapons on the parts: mounts only, with game weapon models (current rule)?
- Suggestion: asymmetric wings and pylons, so the scrap look reads from above.

## Ship classes (user: nautical names, 7 classes, small annoying fighter to capital ship)

Names and roles are Claude's draft.

1. Skiff: tiny, fast, swarm fighter
2. Cutter: light fighter, hit and run
3. Sloop: interceptor and scout, fast
4. Corsair: main raider, medium
5. Brigantine: heavy raider, boarding ship
6. Galleon: cargo-hauling frigate, heavy guns
7. Man-o'-War: capital ship, carries the fleet

## Weapon mounts (for concept images)

Mounts only, no barrels. Counts are Claude's draft.

- Fixed mounts: built into the hull, point forward (prow, front, sides).
- Turret mounts: round rotating bases on top, sides or rear.
- Small ships (Skiff, Cutter, Sloop): 1 to 2 fixed, no turrets.
- Medium ships (Corsair, Brigantine): 2 to 4 fixed, 1 to 2 turrets.
- Galleon and Man-o'-War: many of both.
- Placement differs on each ship.

## Concept prompts

User pastes these into Gemini (nano banana).

- Kit sheet: a style-free header. Layout: title bar, large assembled perspective on the
  left, numbered single-part panels on the right. The model invents 4 to 7 part types,
  picks one root part, shows attach points, draws parts at assembled scale, shows weapon
  positions as empty mounts only. Parts must read from above.
- Class overview: one sheet, title "Pirate Faction - Ship Classes", seven ships in size
  order at relative scale, one perspective view each with name and role. Each ship needs a
  distinct silhouette, shape and engine layout. Include the aesthetic and weapon mounts above.

## Skiff thrusters (Blender shape sheet)

Script: `assets/blender/shipgen/pirate_thrusters.py` (branch feat/blender-ships). Grey sheet of
16 variants, 4 families: A bell, B cluster, C boiler, D fork. Nozzles are dark openings, no
glow (the game draws the engine glow).

User picks: A02, B03, C03, D01. The seeds are in `pirate_thrusters.json`.

## Names (user, 2026-12-24)

- Pirate classes use ship names.
- The pirate faction has many themed clans (sub-factions). The clans sometimes fight each other. One clan is Viking themed, with Viking ship names.
- Some overlap with the civilian class names is acceptable, but separate names are preferred.
