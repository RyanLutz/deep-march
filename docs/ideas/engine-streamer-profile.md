# Engine streamer shaped like the nozzle

Status: raw. Source: user, 2026-12-18.

## What the user wants

Keep the hand-built engine streamer (`gameplay/effects/EngineStreamer.gd`). Its cross-section must be the profile of the engine marker in the ship mesh, not a flat ribbon with one balance width.

## Today

- `ShipFactory._find_engine_points` finds islands of B-coded faces in a part mesh. Each island gives one `EngineEmpty_*` marker (centre, area-weighted normal, -Z = exhaust).
- `EngineStreamer` draws a flat triangle strip from past marker positions. Width is `streamer_width` from the balance file, scaled by throttle. It does not use the nozzle shape.

## Proposal (Claude's, not yet agreed)

Full profile, with level of detail (LOD):

1. In `_find_engine_points`, also read the island's boundary edges. Order them into a loop and resample to about 8 points in marker-local space. Cache the loop with the engine point, once per mesh.
2. Near LOD: at each history sample the streamer stores position and yaw. It draws a ring of the profile points at each sample. Ring size scales with throttle and tapers to the tail. The mesh is a tube, 8 vertices per sample instead of 2. Rebuilt each frame on the CPU.
3. Far LOD: the current flat ribbon, with its width taken from the measured nozzle width in place of `streamer_width`.
4. LOD rule: the near mode for the player ship and ships inside a distance. The distance is a balance value. Hysteresis stops flicker at the border.

## Cost notes

- Ring mode: about 4 times the vertices of the ribbon per engine. With 250 AI ships and several engines each, this is why the far LOD exists.
- The camera looks down. The nozzle width is the visible part, so the far LOD loses little.
- Cheaper step first (open question): use only the measured nozzle width in the ribbon, and add rings later if it does not look right.

## Open questions

- Build the width-only step first, or go straight to rings?
- LOD distance, and the ring point count (8 is a guess).
- Ring mode needs the tube to look right when the ship turns hard. Yaw-only rotation helps, because ships never pitch or roll.
- Add `PerformanceMonitor` metric for ring rebuilds (`EngineStreamer.update` exists already).

## Links

- `docs/spec/system-effects.md` §6 Engine streamer (spec to update before code)
- [Godot native replacements](godot-native-replacements.md): the user decided to keep the hand-built streamer.
