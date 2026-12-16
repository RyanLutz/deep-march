# Pirate faction style

Full idea and concept images: `docs/ideas/faction-pirate.md`. Kit scripts: `pirate_thrusters.py`, `pirate_skiff_parts.py`, `pirate_skiff_ships.py`.

## Look (user, 2026-12-15)

- Salvaged, mismatched parts. Rust red and brown with bare dark grey patches. Dented, welded and bolted. Blunt, uneven, asymmetric shapes.
- Spikes, hooks and ram plates at the front. Crude oversized engines with exposed pipes. No clean lines, no logos, no matching paint.
- Nozzles are empty openings. The game draws the dull orange engine glow at the engine points.

## Detail rules (user, 2026-12-15: "a good aesthetic rule for this faction")

- Armour is bent scrap plate that wraps round frame edges, uneven, as if hammered on (`partkit.wrap`).
- Small details are round pipes and conduits with elbows, clamps and flanges (`partkit.tube`, `partkit.pipe`).
- No small rectangular blocks stuck on the hull.
- Every part is one working machine (user, 2026-12-15: the first outriggers "looked not functional"). A sensor has a mast and a dish. A winch has a drum, a boom and a hook.

## Part vocabulary

- Skiff kit, 4 part types: core (fuselage and engine in one part, squat), prow, weapon pod, outrigger. 4 variants each, 4^4 = 256 ships.
- Core: slab + bell, can + cluster, wedge + boiler, frame + fork. Prow: jaws, harpoon, bull horn, grate. Pod: box, gantry, barrels, shield. Outrigger: fuel drums, sensor, winch, radiator.
- Joint: `JOINT = (0.7, -0.4, 0.4, 0.15)`, collar 0.2 m. Pod and outrigger attach to round flanges on the core sides. The game mirrors a side part for the other side.
- Seven ship classes (names are Claude's draft): Skiff, Cutter, Sloop, Corsair, Brigantine, Galleon, Man-o'-War. Only the Skiff has a kit.

## Known faults (2026-12-16)

- Plates and pipes of the fuselage and engine overlap at the seam of the core.
- Pods, outriggers and the prow ram are small and thin against the concept sheet.

## Open (2026-12-16)

- The Skiff parts have no join empties yet. Their joins are hand offsets in `pirate_skiff_ships.py` (a Blender picture check). Next: write `Mount_` empties, build `kit.blend` and a class entry, preview in Godot, then retire `pirate_skiff_ships.py`.
