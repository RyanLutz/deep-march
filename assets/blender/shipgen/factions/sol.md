# Sol faction style

Moved from the skill `faction-sol` on 2026-12-16. The Sol scripts (`zenith.py`, `kit_noses.py`, `kit_engines.py`, `kit_halos.py`, `kit_crescents.py`, `kit_engines_rear.py`, `kit_halos_rear.py`, `build_parts.py`) are the Sol pipeline: nose, engine and halo parts, Sol only. They are an example, not the method.


First class: **Zenith** (the spec calls the Sol test class "Luminary"). Kit: `assets/blender/shipgen/kit/sol/`. Full numbers and ranges: `factions/sol_parameters.md` and `docs/spec/system-shipgen/system-shipgen.md`. This file is the short version of the look.

## The look

- A round fusion core, radius 3 m, visible at the centre. No variance in a class.
- A rounded nose in front, an engine block each side and behind, a flat ray halo on each side.
- Soft, round hull shapes. Hard edges only where glow meets primary colour, and the sharp edges of halo cross-sections.
- Glow sits only on primary parts: a raised rim in primary, flat glow in the middle. Engine glow is in the thrusters.
- Colours by vertex colour: primary (1,0,0), secondary (0,1,0), glow (1,1,0), engine glow (0,0,1). Core is secondary.
- The core carries a sun-ray relief (`core_rays.py`, `bake/core_normal.png`): wedges along longitudes from both poles, long and short in turn.

- Art deco surface relief in normal maps, not geometry. The core has the sun rays, so no other part repeats a sunburst.

## Parts and their rules

- **Nose:** `NOSE_POINT` round to pointed, `BODY_LENGTH` 2.6 to 4.5. Decoration is any mix of one dot, one circle and 1 to 4 lines, centred on the nose point. Any variant with lines has the vertical one. No lines inside the circle. 16 picked noses, ids 01 to 28, images baked (`nose_NN_normal.png`, `nose_NN_glow.png`).
- **Engine:** four styles. A one 1.5 m mount per side, B two mounts (1.5 and 1.0), C forked even (two lobes each side), D forked uneven. `ENGINE_ROUND` flat to ridged. Thrusters are circles and bars, mirrored, no overlap, same size or smaller going outward, welded into the shell with no gap. A bar is at most 0.8 of the half width. 20 picked engines (A02 A03 A08 A13 A14, B04 B08 B10 B15, C01 C02 C03 C15 C16, D05 D06 D09 D11, L03 L13 (long bar, style A)).
- **Halo:** one flat halo per side, mirrored, level with the core. Blade count is always odd (5, 7, 9). The arch centre is 1 m from the engine body at z = 0, so on a forked engine the arch tucks into the notch between the lobes. Arch radius 1.5 to 3.5, legs "both" only up to arch radius 2.5. Glow strip on the inner face. 8 picked halos: F20, F05, F06 (forward mount), M16, M17 (middle), B05, B12, B02 (back).
- **Engine motif:** each engine has one of six art deco mixes (`motif` in `engine_params.json`, shared maps in `content/ships/zenith/shared/`). Centre and side lobes: 1 ziggurat steps and fluting, 2 steps and portholes, 3 diamond chain and fluting, 4 nested arches and fluting, 5 scallop scales and portholes, 6 arches and diamond chain. Only surfaces that face up show it. Known weak points: the steps read faintly, and long bar thrusters cut some patterns.
- **Weapons:** mounted on the flat engine face at the core centre.

## Using the kit

A ship variant is one pick from each list, assembled by Godot from the class kit at system load (`kit:<nose>-<engine>-<halo>`). Blender does not build ships. Any nose with any engine with any halo is allowed. Always look at the picture of a new combination. Known risk: a halo at the back mount can hang free past the engine end when its legs point fore.

## Open for Sol

- A faction rule for which parts go together (for example by class).
- Colour schemes and the Godot shader that reads the baked maps.
- More classes beyond Zenith.

- **Glow lines end in points.** A core aesthetic (user, 2026-12-13): every glow line or arc tapers to a point, on every part.

- **Front crescent (Luminary, light and fast):** 12 picked parts, `kit/sol/kit_crescents.blend` (`kit_crescents.py`). Ports: A two small, B one medium, C keel with two small, D four 0.75 m. Core radius 2 m, complete sphere, 0.1 m gap.

- **Rear halo (Luminary):** one halo behind the core, split for the engine. 2 to 4 short fat spikes per side, none aims past 68 degrees from the back. 6 picks in `kit/sol/kit_halos_rear.blend`.

- **Engine glows (Luminary):** Zenith lip on the rear of the cap. Round caps (1.x): rings and circles in circular patterns only. Long caps (2.x, 3.x): bars and circles, circles in one line, 1 bar along the long axis or up to 3 across it. Lobed caps (4.x): 4.1a to d; on the point only 4.2a.

- **Engine kit (Luminary):** 19 picks in `kit/sol/kit_engines_rear.blend` (`kit_engines_rear.py`). Each nozzle ends in a quarter-round flare fitted to the body; one mesh per engine; engine points come from the blue faces.

- Engine colour (user, 2026-12-26): "I usually only paint the engine colors on vertical surfaces with normals facing backward, not the whole inside of the bell." Blue goes only on the flat back face of the throat. Bell walls are not blue.
