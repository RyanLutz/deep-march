# Godot native replacements

Status: raw (user, 2026-12-18). To audit after the Godot 4.8 upgrade.

## User's idea
- Evaluate the game and find things we hand-built that Godot already does natively, for example effects. The user saw some neat native ones and is curious. (Ask the user which; not recorded yet.)

## How to record a candidate
One entry each: what we built (file), what Godot offers (class or feature, with the docs link), a recommendation, and a status (`raw`, `decided`, `in spec`).

## Candidates found so far
- None yet.

## Notes
- Our own effects system (`EffectsService`, atoms, composites) and the planet bake shaders, the star field and the sky are the likely first places to look. Not checked.

## Decisions (2026-12-18, user)
- Engine streamer (`EngineStreamer.gd`, hand-built ribbon from one marker): keep as is.
- Weapon effects: already Godot `GPUParticles3D` and lights; revisit weapons later (no missile seen yet).
- Star system sky (`SystemSky`, galaxy mesh, star lights): do not replace; leave as is. Sun light is the built-in `DirectionalLight3D`.
- Open question (mine): confirm the `WorldEnvironment` glow and ambient apply to each location's own `World3D`; it works in screenshots, cause not verified.

## Godot docs in Context7
Library ID `/godotengine/godot-docs` (manual and class reference; also `/websites/godotengine_en_stable`). Topics for the effects audit: GPUParticles3D trails and sub-emitters, Environment glow, volumetric fog and FogVolume, Sky shaders, Decals.
