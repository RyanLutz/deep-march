---
name: shipbuilding
description: How to make ships and ship parts for All Space in Blender, for any faction (hull with plots, parts, fixed weapon mounts, turrets). Use when designing a hull or ship parts, writing image sheet prompts, placing hardpoints or turrets, testing how parts attach, or editing the shipgen scripts.
---

# Shipbuilding (general method, any faction)

**Blender only makes the part assets and places the mounts and turrets. Godot builds each ship from a seed when a system loads (user 2026-12-14). Never pre-build a ship.** Spec: `docs/spec/system-shipgen/system-shipgen.md`.

Files are in `assets/blender/shipgen/`. Use the checkout where the work is. Do not name a worktree in a plan.

- `factions/<faction>.md`: the faction's look, detail rules, part vocabulary and known faults. Read it first. A new faction starts a new file.
- `partkit.py`: shared helpers. `kit_template.py`: skeleton script. Copy it, do not copy a faction's ship.
- `journal.md`: history (user words, pictures).

This file holds method only. Look rules go in the faction file. Ship facts go in the class folder or journal. If unsure where a rule goes, ask.

## The method: hull and plots (user 2026-12-29)

A faction shares only its look. Each class has its own hulls and its own parts. There are no seams to match: the hull is one shape, and parts plug into it.

1. **Style.** Read the faction file. Write a new look rule there first, in the user's words with the date.
2. **Concept.** A picture of the full ship.
3. **Hull picture.** The bare hull, angled view plus level views, at one scale.
4. **Mesh guide (optional).** An image-to-3D mesh shows volume only. Never ship it. List its flaws before you build over it.
5. **Hull.** Build a clean closed low-poly hull. Mirror it, except where the design is not mirrored. Set the true length yourself and say that you chose it.
6. **Plots.** See below.
7. **Roles.** For one plot type at a time, give each variant a role and the stat it changes. **Wait for the user's approval.** A stat that the game does not have goes to the idea file and `docs/todo.md`.
8. **Designs.** From image sheets or your own, around the roles. Usually 4 per plot type.
9. **Parts.** Model them. The image shows the design; the hull gives the dimensions. Where the image breaks a rule here, follow the rule.
10. **Check in Godot.** Attach every part with the game's join (`ShipFactory._kit_positions`). Check engine points, hardpoint directions and pictures. `test/HullPlotCheck` is the first example.

Change only what the user asks to change. A new role does not mean a new shape.

## Modelling a part from the design sheet (user 2026-12-30)

**The part must look like the picture.** Trace it. Do not slice the generated mesh into a part: that lost every design feature.

- Ask the sheet for a top, side and front view of each design. Enlarge each design 4 to 5 times before you read coordinates.
- Take one pixels-per-metre value from the hull. Convert top view points to length and width, and side view points to height.
- Model every drawn feature: intake grilles, scoop lips, domes and their seams, hatch outlines, latches, window mullions, nozzle size.
- A swept face is one ring with a different length position for its inner and outer points.
- **Both, always (user 2026-12-30):** first make an AssetFurnace (Pixal3D) mesh of each part, then refine the part from the picture. The mesh gives the volume, the picture gives the features and colour. Never skip the mesh.
- Worked example: `civic_hauler/build_lobes.py`.
- Before you send a picture, put it beside the design sheet and compare each design, feature by feature.

**Detail level (user 2026-12-30): keep it simple.** No ribs, latches or seam strips. A seam or panel edge is an inset groove in the hull colour (`plotkit.groove`), not a coloured line.

**Secondary colour** goes on: engine nozzles (all of the nozzle), the surround of a port or intake, the inside of openings and plots (engine plots too), and rings at the base of domes or tanks. Preview pictures use the real colours from `data/factions/<id>.tres`.

## Plot principles

1. The hull looks finished when all plots are empty.
2. A plot is a simple surface, recess or opening that the hull shape makes natural.
3. A plot must change the silhouette or the function. If it does neither, model that detail into the hull.
4. The plot name gives its type. A part attaches only to its type.
5. All hulls of a class give one type the same usable area and clear space.
6. A part never covers a hull feature that must stay open (ports, windows, mounts).
7. A part reads as one with the hull. It follows the hull's lines.

## Parts

- Axes: +Y forward, +Z up, 1 unit = 1 m.
- **Foot.** The foot is only the part's own base, extruded into the hull, deep enough to hide its end. No plate, flange, collar or plug around the base.
- **Parts in a hole** form out from the outline of the hole with their own body.
- **Join empties.** Hull: `Mount_<type>__hull`, child of the hull mesh, on the attach point. Part: `Mount_<type>__<part id>`, child of the part mesh, at the matching point. The class data lists the pairs (`joins`). The join only **moves** the part; it does not turn it. Model each part in ship orientation. A left and a right side need their own meshes and mounts.
- **Joins are marked with empties, never by offsets in a script.**
- Keep the working end of a part clear of the hull. Check that nozzles, lenses and mounts are not sunk.
- **Colour codes** by vertex colour: primary, secondary, glow, engine (spec section 7). Windows are glow.
- **Nozzles** are empty openings. Engine colour goes only on flat throat faces that look aft, never on the bell walls. Keep the bell shallow enough to see them.
- **Faces look outward.** Blender hides a flipped face; Godot does not. Check in Godot.
- Never scale a picked part. Change the seat or the hull instead.
- Point math only: no booleans, no modifiers. Detail lives in baked images when needed.
- Blender object names are global: add a suffix when two parts share a name.

## Weapon mounts

Two kinds: **fixed hardpoints** and **turrets**. Weapons are never modelled.

**Fixed hardpoint (user 2026-12-29)**
- Faces outward in the flat plane: Blender X/Y, Godot X/Z. Front, side or aft; never up or down.
- It is a clear flat square the size of the weapon base, facing the fire direction. No socket, and no block that exists only for the mount.
- Empty name: `HardpointEmpty_<id>_<size>`. On a part: `HardpointEmpty_<id>_<size>__<part id>`.
- Keep the space in front of it clear to the barrel limit, where the design allows. Say when it cannot.
- In the game it cants 2 degrees toward the aim point.

**Turret**
- Always on the top of a ship or part (user 2026-12-29), with room to turn.
- It comes with the ship: built into its hull part, not fitted by itself.
- Node: a mesh named `turret_<name>`, child of its hull part. Its hardpoint empties are children of the turret. The turret turns as one; its weapons share one aim.
- The arc comes from the hardpoint type (`partial_turret`, `full_turret`) or `ShipDefinition.turret_arcs`. It is centred on the rest heading in the blend.
- All hardpoints on one turret have the same type. The turret has no collision of its own.
- A turret has a physical size, set by its model. It is never scaled. Its hardpoints use the size scale.
- Spec: `system-ship.md` §5 Turret Nodes; `system-weapons_and_projectiles.md` §5.

**Hardpoint sizes (user 2026-12-29).** Each mount has one size name. It ends the empty name: `HardpointEmpty_<id>_<size>`. A hardpoint takes only a weapon of its own size. Data: `data/hardpoint_sizes.tres`. Spec: `docs/spec/system-weapons/system-weapon_data.md`, "Hardpoint sizes".

| Size | OMF60 | OMF90 | OMF120 | OMF160 | OMF200 | OMF250 | OMF320 | C4 | C3 | C2 | C1 | C0 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Mount diameter, m | 0.6 | 0.9 | 1.2 | 1.6 | 2 | 2.5 | 3.2 | 4 | 5 | 6.4 | 8 | 10 |
| Barrel limit from the mount centre, m | 1.8 | 2.7 | 3.6 | 4.8 | 6 | 7.5 | 9.6 | 12 | 15 | 19.2 | 24 | 30 |

SX is the spinal mount: part of the hull, fixed, at most one per ship, only on the largest ships, never on a turret. The ship model sets its diameter. A turret has no scale size: its model sets its size; its hardpoints have sizes. In the scripts, write the size names (`sizes.py`: `omf()`; `small` / `medium` / `large` are turret model keys of the older scripts).

## Image sheets (Gemini)

- Put all variants of one plot type on one sheet: the user has few pictures.
- One column per design; rows for angled, front or top, and side views. Same scale, plain white, no grid.
- Attach pictures of the hull. Give the true size of the opening or face; read it from the model.
- Ask for the part alone. Image tools often add base plates anyway: do not model them.

## Old part kits

Ships built before this method are kits of 4 to 7 part types with flat joint faces, side flanges, and `Mount_fore` / `Mount_aft` / `Mount_pod_l` empties listed in `joins`. Keep them as they are. Preview them in the Ship Viewer: `Godot --path . res://scenes/tools/ShipViewer.tscn -- --class <id> --faction <id> --sheet 4 --seed <n> --overlays --grey --out <abs folder>`. Kit output: `content/ships/<class>/kit.blend`.

## Running scripts

- Batch and sheets: command-line Blender, `/Applications/Blender.app/Contents/MacOS/Blender -b --python <script>.py [-- <part>]`. Do not use the Blender MCP for this. Do not open or save the user's open Blender file.
- Running an old script rewrites its json and journal pictures. Check `git status` and restore files you did not mean to change.
- Blender's Python has no PIL: join pictures with system `python3`.
- Python `hash()` is random per process: seed with `sum(map(ord, name))`.

## Working with the user

- Short plain answers. Send pictures, then say the result and any problem.
- Progress pictures of models are grey with wireframe; use colour when the colour zones matter.
- When the user asks you to choose extras, choose varied, not small.
- Journal every step in `journal.md` (what, why, what failed). Update the spec first when a rule changes. Commit only when asked. Ask before making a branch.
- Session end: `graphify update .`, `docs/agent_brief.md` status, `docs/decisions_log.md`.

## Last step: ship data for the game

A new ship class in `content/ships/` needs `faction`, `roles`, `size_class` and an entry in a spawn list (for example `content/traffic_types`; ask the user which). Its faction needs a `loadout_table` in `data/factions/`. Run `test/ShipSpawnDataCheck.tscn` headless: no FAIL line for the ship.

