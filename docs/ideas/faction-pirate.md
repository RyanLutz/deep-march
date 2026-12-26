# Pirate factions

Status: raw. See also [pirate presence](pirate-presence.md) and the spec
[system-pirates](../spec/system-locations/system-pirates.md) (what is built: hideouts and a placeholder raider).

The pirate side has many themed clans (see "Names"). Each clan has its own section.

## Signatures (user, 2026-12-26: approved Claude's suggestion)

Each faction has one signature that no other has. Where the older text below differs, this wins.

| Faction | Signature |
|---|---|
| Corsair Fleet | disables the target and demands cargo |
| Steppe Horde | never holds still and baits the target into a chase |
| Maelstrom Syndicate | is not seen until the trap closes |
| Draugr Raiders | the only heavy chargers, and they never retreat |
| Rust Warlords | swarm with grapples and stay to strip the wreck |

New things these need (not specified): engine damage, cargo demand and drop, jamming and decoys, charge or ram
damage, grapples, boarding, wreck stripping.

## Corsair Fleet (user, 2026-12-25)

![Corsair Fleet ship classes](faction-pirate-corsair-classes.jpg)

This identity sets the Corsair Fleet apart from the other pirate factions.

Salvaged hulls, rigged sail-like solar or energy arrays, and a romanticized but ruthless sea-raider culture.
The Fleet treats deep space like an open ocean of trade lanes and prize vessels. The ships are cobbled together
from captured hulls and mismatched scrap plates: a rugged, lived-in "ghost galleon" character.

**Behavior**

- Trade-lane ambushers: they do not hold rigid territory. They patrol shipping lanes, asteroid channels and jump
  points, and wait for lone haulers or straggling escorts.
- Opportunistic and greedy: they prefer to capture intact cargo, fuel and ship components over destruction. They
  often harass a target to force drops, or disable its engines before they move in.
- Pack mentality with hierarchy: Skiffs, Cutters and Sloops are scouts, spotters and bait. Corsairs and
  Brigantines lead raids. Galleons and Man-o'-Wars anchor blockade lines and prize hauls.

**Combat style**

- Broadside and boarding pressure: flanking runs, sweeping passes, heavy broadside or forward volleys. No
  standing long-range artillery duels.
- Harass, hook, close in: fast ships dart in to strip shields or snipe engines. The Brigantine and Galleon close,
  clamp onto the prey and tear it apart at close range.
- Asymmetric and unpredictable: mismatched mounts, angled rams and top turrets give awkward firing arcs and sudden
  bursts of aggression. They reward aggressive positioning and punish targets caught broadside.

**Classes (from the picture)**

| Class | Role |
|---|---|
| Skiff | swarm fighter |
| Cutter | light interceptor |
| Sloop | scout raider |
| Corsair | medium raider |
| Brigantine | heavy boarding raider |
| Galleon | large frigate |
| Man-o'-War | fleet capital dreadnought |

Hardpoints: top-mounted turrets on the top decks with wide arcs; fixed mounts that point forward or sideways.

**Open (Claude's questions)**

- `data/factions/pirate.tres` is named "Free Raiders". Open (user, 2026-12-25): not known yet if that is the Corsair Fleet. There will be multiple pirate factions.
- The picture shows open bays on the Galleon and Man-o'-War that carry small ships. Should they launch ships?

## Steppe Horde (user, 2026-12-25)

![Steppe Horde ship classes](faction-pirate-steppe-classes.jpg)

Hun inspired. Its identity, behavior and combat style contrast with the Corsair Fleet and the Draugr Raiders.

Nomadic steppe raiders on fast mounts who strike with overwhelming mobility. The Horde treats star systems and
asteroid belts as open grasslands. Ships have curved horn-like rams, overlapping lamellar armor strips, exposed
bracing, and oversized rear propulsion for sudden acceleration and repositioning, not static siege.

**Behavior**

- Nomadic and migratory: no fixed ambush spots or single territory. Flotillas roam sectors in sweeping migration
  arcs, hit supply lines, outposts and deep-space convoys, and vanish into the next system.
- Relentless swarming and hit and run: fluid high-speed packs. Scouts, Outriders and Vanguards screen ahead, spot
  targets and harry stragglers. Hordes, Warlords, Khanates and Kagans surge in, then slip away if the fight turns.
- Spoils and tribute: they strip stations, miners and convoys of resources, fuel and salvage on the move. They
  leave battered wrecks and do not occupy.

**Combat style**

- High-speed flanking and feigned retreats: angled approaches and thrust bursts circle slower targets, break
  formations and draw eager pursuers into crossfire.
- They never hold still and bait targets into a chase (2026-12-26: ramming removed; the bow-horns are look only).
- Fluid wolfpack pressure: no long slugging matches or heavy boarding clamps. They keep shifting angles, harass
  the flanks, surge in for close strikes and peel off to regroup.

**Classes (from the picture)**

| Class | Role |
|---|---|
| Scout | swarm fighter |
| Outrider | light interceptor |
| Vanguard | scout raider |
| Horde | medium raider |
| Warlord | heavy boarding raider |
| Khanate | large frigate |
| Kagan | fleet capital dreadnought |

Hardpoints: empty round turret bases on deck; empty fixed sockets flush with the armor. No barrels.

**Open (Claude's note)**

- The picture's ship shapes are close to the Corsair Fleet's, class for class. Suggestion: give each clan its own
  silhouettes and part slots when the parts are planned.
- "Warlord" uses heavy rams and boarding walkways, but the text says no heavy boarding clamps.

## Maelstrom Syndicate (user, 2026-12-25)

Cyberpunk inspired. Distinct from the other pirate factions.

High-tech scrap, industrial augmentation and cyber-gang culture. The Syndicate treats piracy as an aggressive,
overclocked enterprise. Ships are jagged, asymmetrical industrial frames crammed with exposed high-voltage coils,
heavy capacitor banks, optical wiring bundles, hydraulic claws and jury-rigged sensor arrays. They augment,
splice, and push engines and targeting hardware past safety limits.

**Behavior**

- Aggressive tech scavengers: obsessed with high-tier tech, cybernetics, sensors and energy systems. They target
  tech convoys, communication hubs, research stations and military vessels for hardware and black-market parts.
- Overclocked and reckless: crews push ships past redlines for temporary speed or combat advantage.
- Territorial cyber-raiders: they occupy abandoned industrial complexes, dead orbital factories and irradiated
  asteroid networks. Jamming, electronic interference and sensor decoys make "dead zones" that trap prey.

**Combat style**

- Sensor disrupt and electronic warfare: the Spark, Splice and Gridrunner use sensor masking, tracking scramblers
  and targeting spoofers before the strike.
- Overwhelming initial burst: high-energy opening salvos, power dumped into weapons and boosters to cripple
  critical systems in seconds.
- Violent close-range breaching: the Breaker, Overclock and Blackwall, armored and clawed, slam into disabled
  ships with hydraulic clamps and breaching rigs, burn through hulls and scramble the target's internal network.

![Maelstrom Syndicate ship classes](faction-pirate-maelstrom-classes-2.jpg)

Picture to follow (user, 2026-12-26: "might be better"). It uses the text names and empty mounts, with no barrels.

**Classes**

| Class | Role |
|---|---|
| Spark | swarm fighter |
| Splice | light interceptor |
| Gridrunner | scout raider |
| Overclock | medium raider |
| Breaker | heavy boarding raider |
| Mainframe | large frigate |
| Blackwall | fleet capital dreadnought |

Look from the picture: gunmetal, serrated blades and spikes, forked prows, red optic slits, capacitor banks,
hydraulic claws, exposed girder framing, a dual-pier capital hull.

Earlier picture (not followed): [Maelstrom Fleet](faction-pirate-maelstrom-classes.png).

## Draugr Raiders (user, 2026-12-26)

![Draugr Raiders ship classes](faction-pirate-draugr-classes.jpg)

Viking inspired: Nordic legends, iron-clad longships, cold-weather resilience. The Raiders treat deep space like a
frozen sea. Ships have cold steel and frost-blue plating, with distinct, non-repetitive silhouettes (needle-thin
serpentine hull, axe-head profile, anvil hammerhead, hammer-prowed dreadnought) and no traditional top masts.

**Behavior**

- Relentless and momentum driven: no lingering ambush spots or rigid borders. Warbands build speed and commit hard
  to their chosen vector once they engage.
- Raiding and plunder: sudden shock pushes on shipping lanes, resource outcrops and isolated stations. They take
  what they can carry and sweep onward.
- Tiered warband hierarchy: Thrall, Skirmisher and Longship dart ahead to screen and disrupt. Berserker, Jarl,
  Drakkar and Jormungandr spearhead assaults and hold the line.

**Combat style**

- Spearhead and ramming force: the Berserker's axe-blade crescent ram, the Jarl's boarding claws and the
  Jormungandr's hammerhead prow punch into targets at high closing speed.
- Close-quarters pressure and snaring: once close, heavy impacts and grapple or boarding pressure, not long range.
- Varied hull angles and firing arcs: each class has a different silhouette and hull geometry, so targets face
  shifting approach lines and awkward close angles.

**Classes**

| Class | Role |
|---|---|
| Thrall | swarm fighter |
| Skirmisher | light interceptor |
| Longship | scout raider |
| Berserker | medium raider |
| Jarl | heavy boarding raider |
| Drakkar | large frigate |
| Jormungandr | fleet capital dreadnought |

Look from the picture: round shields along the hulls, knotwork on the hammer prow, dragon head and dragon-ribbed
hull, radiator blade arrays, axe and hammer silhouettes. Empty turret bases and flush fixed sockets, no barrels.

## Rust Warlords (user, 2026-12-26)

![Rust Warlords ship classes](faction-pirate-rust-classes.jpg)

Mad Max inspired. Salvaged industrial wreckage, scrap sheet metal and improvised heavy armor. A post-apocalyptic
space horde that lives for speed, impact and mechanical violence. The ships are roaring space "war-rigs": welded
spikes, massive cow-catcher ram plows, protruding exhaust stacks and external superchargers.

**Behavior**

- Brutal scavengers and scrap haulers: they strip every vessel and station to raw plating and fuel, and drag the
  salvage behind them in sprawling junk fleets.
- Fanatical warband culture: space combat is a ritual of speed and glory. Reckless crews want close ramming and
  boarding.
- System-wide marauders: no complex territory. Brutal, transient scrap fortresses on asteroid fringes, and sudden
  roaring raids on supply lines.

**Combat style**

- Swarm and strip (2026-12-26): they crowd a target with grapples and stay to strip the wreck, so they are slow
  and open to attack. The plows are not their main attack.
- Spiked harpoons and boarding claws: heavy claws (Crusher) and magnetic scrap grapples hold targets while boarding
  parties breach the hull.
- Exhaust and heat dumping: oversized exposed propulsion stacks give explosive straight-line acceleration through
  defensive screens into point-blank range.

**Classes**

| Class | Role |
|---|---|
| Scrapper | swarm fighter |
| Pursuer | light interceptor |
| Sandstorm | scout raider |
| War-Rig | medium raider |
| Crusher | heavy boarding raider |
| Dread-Hauler | large frigate |
| Doomsday | fleet capital dreadnought |

Look from the picture: rust and bare metal, asymmetry (offset tower, angled plow, off-center boom and intake),
cranes, chains, open salvage decks. Empty turret bases and flush fixed sockets, no barrels.

**Open (Claude's note)**

- This look is the closest to the earlier pirate style (rust, spikes, ram plates, uneven shapes) and to the
  "Free Raiders" colors in `data/factions/pirate.tres`. The Rust Warlords could be that faction.

## Capital ship review 1 (user, 2026-12-26)

- The ships may deviate from the class pictures when it makes sense.
- Man-o'-War: a little too much like a naval ship. It should have small ships on its docks.
- Maelstrom: no windows and no cabin-like features. Like the Maelstrom gang in Cyberpunk, they see by cameras:
  small circles of red glow and thin lines of red glow.

## Capital ship review 2 (user, 2026-12-26)

- Doomsday: the detail amount was liked; the fault was that it looked randomly placed.
- No fake ships modelled on docks or decks. Real ships will dock on these capital ships. That mechanic is not
  built yet.

## Capital ship review 3 (user, 2026-12-26)

- Maelstrom: the glow looked random. It must look intentionally placed, and Maelstrom ships should be more
  symmetric.

## Earlier kit idea (user)

User: start of a pirate faction Corsair kit.

![Corsair kitbash sheet](faction-pirate-corsair-sheet.jpg)

Sheet modules: 01 command bridge, 02 heavy prow and ramming spikes, 03 main engine and
thruster block, 04 wing and weapon sponsons, 05 boarding claws and salvage harpoons,
06 dorsal turret and defense batteries, 07 auxiliary maneuvering pylons,
08 reinforced scrap armor panels.

Look: rust red plates, dark grey structure, spikes, red glow.

## Aesthetic

Ships built from salvaged and mismatched parts. Rust red and brown paint, with patches of
bare dark grey metal. Dented, welded and bolted. Shapes are blunt, uneven and asymmetric.
Spikes, hooks and ram plates at the front. Oversized crude engines with exposed pipes and a
dull orange glow. No clean lines, no logos, no matching paint.

Detail rules (user, 2026-12-15, "a good aesthetic rule for this faction"):

- Armour is bent scrap plate that wraps round the frame edges, uneven, as if hammered on.
- Small details are round pipes and conduits with elbows, clamps and flanges.
- No small rectangular blocks stuck on the hull. They read as debris on a magnet.

Style for concept images: highly stylized, but for space.

## Questions and suggestions (Claude)

- No hull or spine module on the sheet. Which part do the others mount to?
- Weapons on the parts: mounts only, with game weapon models (current rule)?
- Suggestion: asymmetric wings and pylons, so the scrap look reads from above.

## Earlier class draft (user: nautical names, 7 classes, small annoying fighter to capital ship)

Names and roles are Claude's draft. The Corsair Fleet class table above replaces the roles.

1. Skiff: tiny, fast, swarm fighter
2. Cutter: light fighter, hit and run
3. Sloop: interceptor and scout, fast
4. Corsair: main raider, medium
5. Brigantine: heavy raider, boarding ship
6. Galleon: cargo-hauling frigate, heavy guns
7. Man-o'-War: capital ship, carries the fleet

## Weapon mounts (for concept images)

Mounts only, no barrels. Counts are Claude's draft.

- Fixed mounts: built into the hull, point forward (prow, front, sides).
- Turret mounts: round rotating bases on top, sides or rear.
- Small ships (Skiff, Cutter, Sloop): 1 to 2 fixed, no turrets.
- Medium ships (Corsair, Brigantine): 2 to 4 fixed, 1 to 2 turrets.
- Galleon and Man-o'-War: many of both.
- Placement differs on each ship.

## Concept prompts

User pastes these into Gemini (nano banana).

- Kit sheet: a style-free header. Layout: title bar, large assembled perspective on the
  left, numbered single-part panels on the right. The model invents 4 to 7 part types,
  picks one root part, shows attach points, draws parts at assembled scale, shows weapon
  positions as empty mounts only. Parts must read from above.
- Class overview: one sheet, title "Pirate Faction - Ship Classes", seven ships in size
  order at relative scale, one perspective view each with name and role. Each ship needs a
  distinct silhouette, shape and engine layout. Include the aesthetic and weapon mounts above.

## Skiff thrusters (Blender shape sheet)

Script: `assets/blender/shipgen/pirate_thrusters.py` (branch feat/blender-ships). Grey sheet of
16 variants, 4 families: A bell, B cluster, C boiler, D fork. Nozzles are dark openings, no
glow (the game draws the engine glow).

User picks: A02, B03, C03, D01. The seeds are in `pirate_thrusters.json`.

## Names (user, 2026-12-24)

- Pirate classes use ship names.
- The pirate faction has many themed clans (sub-factions). The clans sometimes fight each other. One clan is Viking themed, with Viking ship names.
- Some overlap with the civilian class names is acceptable, but separate names are preferred.
