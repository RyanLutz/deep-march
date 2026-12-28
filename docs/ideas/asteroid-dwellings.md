# Dwellings inside asteroids and derelicts

Status: raw. For later (user, 2026-12-26).

## What the user said

- Asteroids and derelicts that the player can fly into, with dwellings inside them.
- Traditional sea-style pirates make their homes on very large asteroids, like a skull island.
- For now: only hideouts on very large asteroids.

## Hollow asteroid hideouts (user, 2026-12-27)

- Not exclusive to pirates, but an important feature for them.
- A hollow asteroid: a top shell, a bottom shell, and a ring of segments between them.
  The number of segments depends on the asteroid size.
- Station parts attach to the inner faces of the segments. The bottom cap shows
  decorative station elements. Docking parts are inside.
- The top cap fades so you can see inside.
- Entry: a missing segment, a gate segment, or two gate segments. Ships fly through
  the ring from outside.

Claude notes (not decided): use the game's asteroid rock shader and generator look for
the shell; the gate open rule is open.

## Review of the first hollow asteroid build (user, 2026-12-27)

- User does not approve the look: the rock looks like two hollow shells; the solid part should be black, or the sections should have all their sides.
- Structures need a connection to the rock: asteroid modules with an embedded extension, or stilts.
- Ring sizes are known, so station modules could connect to one another reliably in a ring.
- Some asteroids could hold large abandoned mineshafts or tunnels: a tile system that the game puts together at random.
- The user does not want too many systems, but wants it done the right way.
- 2026-12-27: the user approved the small hollow asteroid and parked the ring layout (arms, sky bridges) for medium and large.
- 2026-12-27: a tunnel tile look study was made (pictures only, no game system): 5 tiles (straight, bend, T junction, dead end with a drill rig, 3x3 chamber with dwellings and mine works), 2 layouts by seed; scene `test/tile_study/TileStudy.tscn`.
