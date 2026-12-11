# Task: plan the Godot version of the ship generator

Work in `/Users/ryan/Projects/deep-march-shipgen` (branch `feat/shipgen`).

Write a plan for how to build the Sol ship from `assets/blender/shipgen/zenith.py` inside Godot, from a seed, at system load. Plan only. Do not write game code until I approve the plan.

## Read first

1. `assets/blender/shipgen/HANDOFF.md`: parts, parameters, rules, how I work.
2. `assets/blender/shipgen/zenith.py`: the source of truth for all geometry.
3. `docs/spec/system-shipgen/system-shipgen.md`: concept spec (output contract, determinism, multiplayer).
4. `CLAUDE.md` and `docs/agent_brief.md`: project rules.
5. `assets/blender/README.md` and `docs/spec/system-ship/system-ship.md`: what the game expects from a ship.

The spec is older than the Blender work. Where they disagree, the Blender work wins; list each disagreement. Known ones: the spec names the test class "Luminary" but the built class is "Zenith", and the spec expects 2D outline operations while the script uses direct point math. `content/ships/sol/zenith/` is an older model, not this ship.

## Questions the plan must answer

1. **Mesh build.** For each part (core, nose, engine shell, thrusters, weapon solid, ray halos): which Godot API builds it, what ports line for line, what must change?
2. **Nose glow.** The script uses Blender's constrained triangulation. Godot does not have it. Give at least two replacements with their cost and effect on the look, and recommend one.
3. **Seed to ship.** One seed (galaxy seed, system id, faction, class id) picks every parameter inside its range and rules. Blender has random pickers for decorations and thrusters only. Design the rest.
4. **Data format.** Where do the ranges and rules live (`.tres` against code)? How does a second class reuse the kernel?
5. **Game data.** How does a generated ship get parts, hardpoints, engine plumes, hitboxes and faction materials, so the rest of the game sees a normal ship?
6. **Determinism.** Server and clients must build the same ship. Which parts of the spec's section 9 are needed now, and which can wait?
7. **Proof.** How do we compare the Godot ship with the Blender ship point by point? How do we see many seeds side by side?
8. **Cost.** What do we measure for build time and triangle count, and when?

## Plan format

- Steps in build order. Each step ends with something I can see or run.
- Put the largest risk first.
- Mark each item that breaks a project rule (see the deviation protocol in `CLAUDE.md`).
- This is a viability test: no changes to existing game systems or content.
- Check Godot 4.7 APIs against current docs (Context7), not memory.
- End with the decisions you need from me.

## How to answer me

Short, plain sentences. Tables where they help. I know Blender only a little.
