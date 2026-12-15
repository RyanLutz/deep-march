---
name: shipbuilding
description: How to build All Space ships in Blender from the kit (nose, engine, halo, core) and get them into Godot. Use when making a new ship variant, new kit parts (variation sheets), a new faction kit, or editing the shipgen scripts.
---

# Shipbuilding (branch `feat/blender-ships`)

**Blender only makes the part assets and places the turrets. Godot kitbashes each ship from a seed when a system loads (user 2026-12-14). Never pre-build a ship.**

Work in the worktree `/Users/ryan/Projects/deep-march-blender`, folder `assets/blender/shipgen/`. Read `docs/spec/system-shipgen/system-shipgen.md`. `journal.md` is the history (user words, pictures). The faction's look is in its own skill (`faction-<name>`). Load it before you design anything.

## The pipeline

1. **Rules.** The user draws or describes a part. Turn it into rules with named constants in `zenith.py` (the source of truth). Do not copy one layout.
2. **Variation sheet.** For a part type (nose, engine, halo) render a sheet of 16 to 30 random variants with ids (`A01`, `F20`). Grey wireframe style. Send it with SendUserFile and show it inline. The user picks by id.
3. **Kit.** Run `kit_noses.py`, `kit_engines.py`, `kit_halos.py` for the picks. They write `kit/<faction>/kit_*.blend`, the `*_params.json` (the picks, with seeds) and the nose images. Each part gets a hull `<part>-hitbox-convcolonly` (`kit_hulls.py`).
4. **Class kit.** `content/ships/<class>/recipe.json` (`{"faction": "sol", "class": "zenith"}`). Run `build_parts.py` outside the game (see its docstring). Output: `kit.blend` with every part once, its detail images, and the kit data in `ship.tres`.
5. **Check.** Spawn several combinations with `test/ZenithKitTest.tscn` (`--variant kit:<id>-<id>-<id>`, `--out`). Look at the pictures. Numbers alone are not enough.
6. **Godot.** `ShipFactory` assembles the parts by their mount empties (spec, "Kit assembly in the game"). Still open: the shader for the baked maps.

## Kit conventions

- Engine motifs: six shared normal maps in `content/ships/zenith/shared/` (`kit_motifs.py`). The engine's `motif` number in `engine_params.json` picks the map. `build_parts.py` writes it into `kit.detail_normals` in `ship.tres`.
- Axes: +Y nose, +Z up, core centre at the origin, 1 unit = 1 m. Engine and nose share the ship origin.
- Halo parts: origin at the attach point, arch centre 1 m from the body at z = 0 (not from lobe tips), property `mount` (forward y -1, middle -2.5, back -4). Engine has six halo empties for the three mounts.
- Blender object names are global: a kit hardpoint carries `@<engine id>`; `build_parts.py` turns it into `__<engine id>`, which the factory drops.
- Polygon budget: detail lives in baked images, meshes hold only the outline (spec, "Polygon budget").
- One kit folder per faction: `kit/<faction>/`. Set `FACTION` at the top of each kit script.

## Blender MCP rules

- Never run two Blender calls at once. `execute_blender_code` must put its answer in the variable `result` (a dict).
- Do not call `open_mainfile` and use `bpy.context` in the same call. Open in one call, work in the next.
- `bpy.data.libraries.write` makes a library file with an empty scene. For a kit file, link the objects to the scene and `save_mainfile`.
- `render_game` calls `orphans_purge`: keep stored objects linked in some scene.
- `build()` in `zenith.py` deletes every object. The user edits `ship.blend` by hand: save a copy first.
- Many random builds in one call time out. Build the shell once, test only the part.
- For batch work (building kit.blend) use the command line Blender, not the MCP.

## Working with the user

- Short plain answers. Pictures as grey wireframe, not faction colour, unless asked.
- The user picks from sheets. When they ask you to choose extras, choose varied, not small.
- Journal every step in `journal.md` (what, why, what failed). Update the spec first when a rule changes. Commit only when asked. Ask before making a branch.
- Session end: `graphify update .`, `docs/agent_brief.md` status, `docs/decisions_log.md`.

## Godot porting notes

Everything is point math: no booleans, no Geometry Nodes, no modifiers.
- Nose glow uses a constrained triangulation. Godot has only `triangulate_delaunay` and `triangulate_polygon`. This is the one real porting problem.
- Thrusters and halo legs need "where is the engine surface here": `Geometry3D.ray_intersects_triangle`, or compute it from the shell formula.

## Running the script

Run through the Blender MCP with `ship.blend` open:

```python
D = "/Users/ryan/Projects/deep-march-blender/assets/blender/shipgen/"
assert bpy.data.filepath.endswith("shipgen/ship.blend")
ns = {}; exec(open(D + "zenith.py").read(), ns)
ns.update(DOT=0.7, CIRCLE=0.25, LINE_V=1, LINE_H=1, LINE_PAIR=0.65, PAIR_ANGLE=45)
ns["build"]()
bpy.context.scene.camera = None
bpy.ops.wm.save_mainfile()
result = {}
```

`ns["render"](name, view)` writes a wireframe screen to `journal/`; `ns["render_game"](name, view)` writes the game look.

**`build()` deletes every object.** The user edits `ship.blend` by hand. Before a rebuild, check object names and modes and whether the user said they changed something. If so, save a copy first (`save_as_mainfile(copy=True)`), then move the change into the script and compare points.

Do not run hundreds of full builds in one call: the MCP times out. To test limits, build the engine shell once and call only the part under test.

Blender's Python has no PIL; combine screens with system `python3`.

## Running zenith.py by hand

Open `ship.blend`, then through the MCP:

```python
D = "/Users/ryan/Projects/deep-march-blender/assets/blender/shipgen/"
assert bpy.data.filepath.endswith("shipgen/ship.blend")
ns = {}; exec(open(D + "zenith.py").read(), ns)
ns.update(DOT=0.7, CIRCLE=0.25, LINE_V=1, LINE_H=1, LINE_PAIR=0.65, PAIR_ANGLE=45)
ns["build"]()
bpy.ops.wm.save_mainfile()
result = {}
```

`ns["render"](name, view)` writes a grey wireframe picture to `journal/`; `ns["render_game"](name, view)` writes the game look. Blender's Python has no PIL: join pictures with system `python3`.
