---
name: shipbuilding
description: How to make ship part kits for All Space in Blender, for any faction. Use when designing ship parts, making variation sheets, starting a new faction or ship class kit, testing how parts fit together, or editing the shipgen scripts.
---

# Shipbuilding (general method, any faction)

**Blender only makes the part assets and places the hardpoint mounts and turrets. Godot kitbashes each ship from a seed when a system loads (user 2026-12-14). Never pre-build a ship.** Spec: `docs/spec/system-shipgen/system-shipgen.md`, section "General part-kit method".

Files are in `assets/blender/shipgen/`. Use the checkout where the work is. Do not name a worktree in a plan.

- `factions/<faction>.md`: the faction's style (look, detail rules, part vocabulary, known faults). Read it before you design anything. A new faction starts a new file.
- `partkit.py`: shared helpers and the part contract. `kit_template.py`: skeleton script. Copy it, do not copy a faction's ship.
- `journal.md`: history (user words, pictures).

## The method

1. **Style.** Read `factions/<faction>.md`. If the user gives a new rule or look, write it there first, in the user's words with the date.
2. **Split.** Break the ship concept into 4 to 7 part types. You propose the split from the concept (a picture or text). The user approves or changes it. Names are free: a faction may have a core, a prow, a pod, a sail or anything else. Parts that must join have a flat joint face. Side parts have a round attach flange.
3. **Roles first, then variants (user 2026-12-29).** Every time, before any design: give each variant of a part type a role and the stat it changes. The user approves the roles. Then design each variant around its role.
   **Variants.** For each part make 4 unique, hand-designed variants (or a random sheet of 16 to 30 when the user wants to pick from many). Each variant is one working machine: no loose bits. Label every variant with id and name (`A01 slab + bell`). Grey wireframe, never faction colour. Send the sheet with SendUserFile. The user picks by id or asks for a re-roll. Four variants of 5 part types give 4^5 combinations, not 4x5.
4. **Preview in Godot.** Blender never assembles a ship, not even for a test. Write the kit (step 5), then let `ShipFactory` build 4 sample ships from varied parts (`kit:<id>-<id>-...`) in the Ship Viewer (`scenes/tools/ShipViewer.tscn`, spec `docs/spec/system-ship_viewer/system-ship_viewer.md`) and render them as they look in the game. Compare the pictures with the concept image: proportions, joints, floating parts. Numbers alone are not enough. Command line: `Godot --path . res://scenes/tools/ShipViewer.tscn -- --class <id> --faction <id> --sheet 4 --seed <n> --overlays --grey --out <abs folder>` saves top, angle and rear pictures of 4 sample ships. Until the kit file exists, a Blender picture of parts side by side is only a part check, never a ship check.
5. **Kit.** Write the picks (ids and seeds) to JSON. Each part gets its join empties and its hardpoint empties. Output goes to the class kit file (`content/ships/<class>/kit.blend`) and the class data as the spec describes.
6. **Godot.** `ShipFactory` assembles the parts by their join empties from a seed, in the game and in the preview. Blender scripts are Blender-side tools: Godot reads only their output (parts, mounts, hulls, picks JSON).

## Part contract (details in `partkit.py`)

- Axes: +Y forward, +Z up, 1 unit = 1 m. A part's origin is at its joint face or attach flange.
- **Foot (plot method, user 2026-12-29).** The foot is only the part's own base, extruded into the hull. Add no plate, flange, collar or plug that fills the opening or surrounds the base. Image sheets often draw base plates: do not model them. A part that sits in a hull hole forms out from the hole's outline with its own body.
- **Weapon mounts (user 2026-12-29).** A mount is a clear flat square the size of the weapon base (the OMF diameter, `data/hardpoint_sizes.tres`), facing the fire direction. No socket and no block that exists only for the mount.
- **Joins are marked with empties, never by offsets in a script.** Every join is a pair of empties named `Mount_<place>` (`Mount_fore`, `Mount_aft`, `Mount_pod_l`, `Mount_pod_r`, `Mount_hull`). They sit on the joint face centre or the attach flange centre, no rotation. A part that joins a child carries its parent mount, the child carries its own mount, and the class data lists the pairs (`joins`). `ShipFactory` moves the child so the two empties meet. Blender scripts must not compute where a part goes on another part.
- Hardpoint mounts are empty sockets with no weapon barrels. The game maps weapons to hardpoints. Fixed hardpoints cant 2 degrees toward the aim point. Built-in turrets turn and carry their hardpoints.
- Nozzles are empty openings with no glow. The game draws engine glow at the engine points. Paint the engine colour only on flat, vertical throat faces with aft normals, never on the bell walls.
- **Hardpoint sizes (user 2026-12-29).** Each mount has one size name. It ends the empty name: `HardpointEmpty_<id>_<size>`. A hardpoint takes only a weapon of its own size. Data: `data/hardpoint_sizes.tres`. Spec: `docs/spec/system-weapons/system-weapon_data.md`, "Hardpoint sizes".

  | Size | OMF60 | OMF90 | OMF120 | OMF160 | OMF200 | OMF250 | OMF320 | C4 | C3 | C2 | C1 | C0 |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|
  | Mount diameter, m | 0.6 | 0.9 | 1.2 | 1.6 | 2 | 2.5 | 3.2 | 4 | 5 | 6.4 | 8 | 10 |
  | Barrel limit from the mount centre, m | 1.8 | 2.7 | 3.6 | 4.8 | 6 | 7.5 | 9.6 | 12 | 15 | 19.2 | 24 | 30 |

  SX is the spinal mount: part of the hull, fixed, at most one per ship, only on the largest ships, never on a turret. The ship model sets its diameter. A turret has no scale size: its model sets its size; its hardpoints have sizes. In the scripts, write the size names (`sizes.py`: `omf()`; `small` / `medium` / `large` are turret model keys of the older scripts).
- Never scale a picked part. Change the seat or the part instead.
- Point math only: no booleans, no modifiers. Detail lives in baked images when needed (polygon budget in the spec).
- Blender object names are global: add a suffix (`@<part id>`) when two parts share a name.

## Running scripts

- Batch and sheets: command-line Blender, `/Applications/Blender.app/Contents/MacOS/Blender -b --python <script>.py [-- <part>]`. Do not use the Blender MCP for this. Do not open or save the user's open Blender file.
- Running an old script rewrites its json and journal pictures. Check `git status` and restore files you did not mean to change.
- Blender's Python has no PIL: join pictures with system `python3`.
- Python `hash()` is random per process: seed with `sum(map(ord, name))`.

## Working with the user

- Short plain answers. Send pictures, then say the result and any problem.
- When the user asks you to choose extras, choose varied, not small.
- Journal every step in `journal.md` (what, why, what failed). Update the spec first when a rule changes. Commit only when asked. Ask before making a branch.
- Session end: `graphify update .`, `docs/agent_brief.md` status, `docs/decisions_log.md`.
