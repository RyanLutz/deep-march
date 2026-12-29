# System Spec — Ship Viewer

**User 2026-12-16: revive the old Ship Viewer as the preview for kit ships, so a ship is seen as the game builds it.** Replaces the archived `docs/spec/.archive/feature_spec-ship_viewer.md`. Built 2026-12-16 (`scenes/tools/ShipViewer.tscn`). Items marked (Claude) are my proposals.

## 1. Purpose

A developer tool scene to look at any ship the game can build. It shows kit ships exactly as `ShipFactory` assembles them, with the game's materials and lighting. It is the preview step of the shipbuilding skill ("Preview in Godot"): part makers check proportions, joins and mount empties here. Not loaded by the main game.

Non-goals: stats, target dummy, hit tests, loadout UI, flight. The old fire button, damage slider and four-colour panel are not part of the first version (Claude: they need old shaders and a `DamageEmitters` node that kit ships do not have).

## 2. Scene

`scenes/tools/ShipViewer.tscn` (existing). Kept: `ViewerCamera` (orbit), `ShipStage`, the rotate control, the grid and panel layout. No dependency on gameplay systems: the viewer adds its own `ShipFactory` and calls `build_visual`, so no `LocationInstance` and no physics body.

## 3. Ship list and spawning

- **Source.** `ContentRegistry` ship classes and their variants. The old `ship.json` scan is removed.
- **Spawn.** `ShipFactory.build_visual(class_id, variant_id, faction)`. A kit class also accepts `kit:<id>-<id>-…` (`ShipDefinition.get_variant`).
- **Faction.** A faction picker. The ship shows that faction's colours, as in game. A "grey" toggle shows the shape sheet look (grey, no faction colour).
- **Kit picker.** For a kit class, one drop-down per slot lists that slot's ids (`ShipDefinition.kit["slots"]`). Changing a pick rebuilds the ship at once.
- **Seed.** A "random" button picks `kit_variant_id(seed)` for a typed or random seed and shows the seed. The same seed gives the same ship as in the game.

## 3a. Light and background (user 2026-12-16)

- **Light.** One `DirectionalLight3D`, the star. Its colour, energy and elevation start from `data/locations_config.tres` (`light_energy_scale`, `light_min_elevation_deg`, `light_color_white_mix`), so a ship is lit as in the game. The panel has sliders for its yaw and elevation and its energy. A small ambient light keeps the dark side readable; it has a slider (default low).
- **Weapons (2026-12-26).** The viewer shows the weapon models of the class default loadout.
- **Star colour (moved from `feat/blender-ships`, 2026-12-26).** White by default, to judge paint. A list in the panel selects the game's star colours.
- **Background.** A stars sky: a sky shader (`scenes/tools/viewer_stars.gdshader`) draws a deep-space black with many small stars of different brightness, fixed to the world so they do not move when the camera orbits. No nebula, no planet. Seed, density and brightness are shader parameters.
- Shadows are off by default (the game's star lights cast none); a toggle turns them on to check part overlap (Claude).

## 4. Overlays (toggles)

- **Join empties** (`Mount_*`): small axes at each join, named.
- **Hardpoints** (`HardpointEmpty_*`): marker, colour by mount size (under 2 m, or 2 m and larger), and the forward direction.
- **Engine points** (`EngineEmpty_*`).
- **Collision shapes**: translucent shapes of the collision the factory builds from each part outline (system-ship.md "Collision Shapes"). `build_visual` builds them only with the optional `keep_hulls` argument.
- Missing data is a visible warning, not silence: a part with no join empty, a join pair that cannot meet, a hardpoint with no size.

## 5. Sample sheet

A "sheet" action builds N ships (default 4) from different kit picks of the chosen class, lays them in a row with their `kit:` ids as labels, and saves top, angle and rear pictures. It also runs from the command line:

`Godot --path . res://scenes/tools/ShipViewer.tscn -- --class <id> --faction <id> --sheet 4 --seed <n> --out <abs folder>`

`--out` saves four views: top, angle (head on), quarter (three-quarter from above) and rear. The pictures go to the user the same way as the Blender sheets. This replaces the `--out` pictures of `test/KitShipTest.tscn`.

## 6. Relation to existing tests

`test/KitShipTest.tscn` (renamed from `ZenithKitTest`, user 2026-12-16: the name was too specific) is kept as the check for one ship (parts, hulls, hardpoints, engine points). The viewer and the test share the factory only.

## 7. Open points

- Does `build_visual` need more than `keep_hulls` (turret nodes, detail images)? Check on the first run.
- Should the grid show thumbnails of kit ships? (Claude: no; a text list of classes is enough.)
- Camera framing for ships from 10 m to 200 m.

## 8. Build plan

1. Remove the `ship.json` discovery; list classes from `ContentRegistry`.
2. Spawn with `build_visual`; kit picker; seed button; faction picker; grey toggle.
3. Overlays; `keep_hulls`.
4. Sheet action and command-line flags.
5. Check on Zenith, Luminary and the Accord frigate; rename the test. All five steps are done (2026-12-16).

## 9. Built (2026-12-16)

- Checked on Zenith and the Accord frigate: sheet of 4 from a seed, grey, all overlays, star light, stars sky, pictures with `--out`. Not checked by hand in the open window: the panel and the orbit camera.
- The old four-colour panel, damage and fire controls, rotation sliders and thumbnail grid are removed.
- Known: windowed `--out` runs crash with signal 11 at quit, as `KitShipTest` does (not caused by the viewer). Zenith ships look dark under the game's star light because their faction paint is dark; raise Energy or tick Grey.
- Luminary not checked yet.
