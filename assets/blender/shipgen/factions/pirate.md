# Pirate faction style

Full idea and concept images: `docs/ideas/faction-pirate.md`. Kit scripts: `pirate_thrusters.py`, `pirate_skiff_parts.py`, `pirate_skiff_ships.py`.

## Look (user, 2026-12-15)

- Salvaged, mismatched parts. Rust red and brown with bare dark grey patches. Dented, welded and bolted. Blunt, uneven, asymmetric shapes.
- Spikes, hooks and ram plates at the front. Crude oversized engines with exposed pipes. No clean lines, no logos, no matching paint.
- Nozzles are empty openings. The game draws the dull orange engine glow at the engine points.

## Corsair Fleet (user, 2026-12-25)

Salvaged "ghost galleon": captured hulls and mismatched scrap plates, rigged sail-like solar or energy arrays, angled rams, top turrets, forward and sideways fixed mounts. Class picture: `docs/ideas/faction-pirate-corsair-classes.jpg`.

## Steppe Horde (user, 2026-12-25)

Curved horn rams and bow ribs, overlapping lamellar armour strips, exposed bracing, oversized rear propulsion. Empty turret bases and flush fixed sockets. Class picture: `docs/ideas/faction-pirate-steppe-classes.jpg`.

## Maelstrom Syndicate (user, 2026-12-26)

Gunmetal industrial frames, serrated blades and spikes, forked prows, red optic slits, capacitor banks, hydraulic claws, exposed girder framing. Empty turret bases and flush fixed sockets. Class picture: `docs/ideas/faction-pirate-maelstrom-classes-2.jpg`.

## Draugr Raiders (user, 2026-12-26)

Cold steel and frost-blue plating, round shields, knotwork, dragon ribs, radiator blades. Each class has a distinct silhouette (serpent, axe head, anvil hammer, hammer prow), no top masts. Empty turret bases and flush fixed sockets. Class picture: `docs/ideas/faction-pirate-draugr-classes.jpg`.

## Rust Warlords (user, 2026-12-26)

The early Skiff kit (`pirate_skiff_parts.py`, `pirate_skiff_ships.py`) is a Rust asset for now (user, 2026-12-30).

Rust and bare scrap metal, welded spikes, cow-catcher ram plows, exhaust stacks, external superchargers, cranes, chains, open salvage decks, asymmetry. Empty turret bases and flush fixed sockets. Class picture: `docs/ideas/faction-pirate-rust-classes.jpg`.

## Capital review 1 (user, 2026-12-26)

- The models may deviate from the class pictures when it makes sense.
- Corsair: less like a naval ship, a spaceship first; small ships visible on the docks.
- Maelstrom (every ship): no windows, no cabins. They see by cameras: small round red lenses and thin red glow lines.

## Capital review 2 (user, 2026-12-26)

- Keep rich detail, but every piece has a place and a reason: aligned, evenly spaced, running from one thing to another.
- Never model a parked ship on a dock or deck: real ships will dock there. Keep the pads empty.

## Capital review 3 (user, 2026-12-26)

- Maelstrom: symmetric ships. Glow is placed on purpose: mirrored, evenly spaced, following the structure.

## Detail rules (user, 2026-12-15: "a good aesthetic rule for this faction")

- Armour is bent scrap plate that wraps round frame edges, uneven, as if hammered on (`partkit.wrap`).
- Small details are round pipes and conduits with elbows, clamps and flanges (`partkit.tube`, `partkit.pipe`).
- No small rectangular blocks stuck on the hull.
- Every part is one working machine (user, 2026-12-15: the first outriggers "looked not functional"). A sensor has a mast and a dish. A winch has a drum, a boom and a hook.

## Part vocabulary

- Skiff kit, 4 part types: core (fuselage and engine in one part, squat), prow, weapon pod, outrigger. 4 variants each, 4^4 = 256 ships.
- Core: slab + bell, can + cluster, wedge + boiler, frame + fork. Prow: jaws, harpoon, bull horn, grate. Pod: box, gantry, barrels, shield. Outrigger: fuel drums, sensor, winch, radiator.
- Joint: `JOINT = (0.7, -0.4, 0.4, 0.15)`, collar 0.2 m. Pod and outrigger attach to round flanges on the core sides. Left and right side parts are built as two meshes in Blender (the game does not mirror).
- Seven ship classes (names are Claude's draft): Skiff, Cutter, Sloop, Corsair, Brigantine, Galleon, Man-o'-War. Only the Skiff has a kit.

## Known faults (2026-12-16)

- Plates and pipes of the fuselage and engine overlap at the seam of the core.
- Pods, outriggers and the prow ram are small and thin against the concept sheet.

## Open (2026-12-16)

- The Skiff parts have no join empties yet. Their joins are hand offsets in `pirate_skiff_ships.py` (a Blender picture check). Next: write `Mount_` empties, build `kit.blend` and a class entry, preview in Godot, then retire `pirate_skiff_ships.py`.

## Engines (user, 2026-12-26)

- Each faction has 2 or 3 unique engine shapes and ways to arrange them. Not one round nozzle for all. The Sol engine kit is the example of variety.

- Engine colour (user, 2026-12-26): "I usually only paint the engine colors on vertical surfaces with normals facing backward, not the whole inside of the bell." Blue goes only on the flat back face of the throat. Bell walls are not blue.
- Horde engines (user, 2026-12-26): trapezoids are paired and mirrored top and bottom. Hexagon and ring engines are also allowed.
