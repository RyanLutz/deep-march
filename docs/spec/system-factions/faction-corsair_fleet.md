# The Widow's Armada (`corsair_fleet`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-30 or earlier) unless marked.
Data: `data/factions/corsair_fleet.tres`. The id stays `corsair_fleet`; the display name is new.

## 1. Identity

- **Signature:** disables the target and demands cargo.
- **Summary:** Sea raiders in space. They fly salvaged ghost galleons with sail-like energy arrays. They treat
  the trade lanes as an open ocean.
- **References:** age-of-sail piracy, ghost ships.
- **What it is not:** not the Rust Warlords (swarm and strip), not the Draugr Raiders (charge, no retreat).

## 2. History

A captain's widow built the Armada after a convoy left the crew to die.

## 3. World role

- **Goal:** take from the trade lanes that did not help.
- **Home area:** bases on large asteroids near trade lanes. No held territory.
- **Economy:** sells loot at black markets.
- **Mining method:** none.
- **Player access:** a player cannot join for now.

## 4. Relations

- **Default stance:** hostile.
- **Other pirate clans:** neutral. Not built: the data has no such stances.
- **Player standing:** none.

## 5. Behaviour

- **In peace:** patrols shipping lanes, asteroid channels and jump points.
- **Targets:** lone haulers and weak escorts. Cargo first, then the nearest ship.
- **Mercy rule:** a ship that pays leaves without harm.
- **Retreat:** after the loss of half of the group.
- **Loot and cargo:** takes intact cargo, fuel and components.
- **Traffic:** `boarders` (`content/traffic_types/boarders`).

## 6. Combat

- **Style:** flanking runs and broadsides. No long-range artillery duels.
- **Weaknesses:** ships turn slowly and are weak without escorts.
- **Damage types:** kinetic first, EMP to disable.

### 6.1 Group (commander)

- **Doctrine:** `content/doctrines/corsair_fleet`.
- **Tactics:** shakedown (demand, disable, ultimatum, plunder, collect, leave); hold up (disable, plunder,
  collect, leave).
- **Target priority:** cargo, nearest.
- **Retreat limit:** 0.5 losses.
- **Commander skill:** veteran (proposal, not set in data).

### 6.2 Pilot (one ship)

- **Skill mix:** mostly trained (proposal, not set in data).
- **Flying style:** open.
- **Loss of commander:** another ship takes command.

### 6.3 Weapons

`loadout_table`. Weights are proposals, to balance. Torpedoes are absent, because they destroy the prize.

| Combat role | gun | cannon | pulse laser | beam laser | missile rack | rocket pod | Reason |
|---|---|---|---|---|---|---|---|
| default | 3 | 5 | 1 | 1 | | | cannon broadside |
| screen | 4 | | 2 | | | 1 | fast harassment |
| disabler | 3 | | 3 | | | | light guns beside the EMP |
| boarder | 4 | 2 | 1 | | | | short range, small damage to the prize |
| striker | 2 | 6 | | | 1 | | broadside that enforces the demand |
| escorted | 4 | 1 | 2 | | | | defence only |

EMP guns are utility weapons: they stay where the default loadout of the class puts them.

### 6.4 Equipment

| Class | Equipment | Built |
|---|---|---|
| Skiff, Cutter, Sloop, Corsair, Brigantine | EMP gun | yes |
| Brigantine | tractor beam | no |
| Sloop | sensor suite | no |

## 7. Ships

- **Handling:** slow to turn. Speed, hull and shield compared with other factions: open.

| Class | Size | Combat roles | Fleet jobs | What it does |
|---|---|---|---|---|
| Sloop | S2 | screen | scout, lure | finds the prey and leads the escorts away |
| Skiff | S1 | screen | swarm | strips shields and occupies the escorts |
| Cutter | S1 | disabler, screen | interceptor | disables the target with EMP |
| Corsair | S3 | striker | raid leader | makes the demand and fires if the prey refuses |
| Brigantine | S4 | boarder, striker | boarding | clamps a disabled ship and takes cargo, crew or the ship |
| Galleon | S5 | escorted | prize hauler | collects the loot and leaves with it |

Sizes are not measured. The data has no S scale yet. The doctrine gives all roles the same order.

### 7.1 Fleet mix

Small raid: Sloop, Cutters, one Corsair. Large raid: adds a Brigantine and a Galleon. Not built: today any
strength can get a Galleon.

The Armada has no S7 ship (user, 2026-12-30): its bases are on asteroids. The Man-o'-War is not an Armada
class. Its ship files stay in `content/ships/corsair_manowar/`, unused.

## 8. Stations

- **Station kit:** `content/station_modules/corsair_fleet/`.
- **Hideouts:** `corsair_station_a`, `corsair_station_b`, `corsair_hollow_small`
  (`system-locations/system-pirates.md`).
- **Market:** black market.

## 9. Look

Rules: `assets/blender/shipgen/factions/pirate.md`. Class picture: `docs/ideas/faction-pirate-corsair-classes.jpg`.

- **Shapes:** captured hulls and mismatched scrap plates, angled rams, sail-like arrays, top turrets.
- **Colours:** dull red and sand.
- **Engines and glow:** orange.
- **Avoid:** a naval ship look. It is a spaceship first. No modelled parked ships on docks.

## 10. Names

- **Pilots:** sea-pirate nicknames (`name_vocabulary`).
- **Ships:** open.

## 11. State

- **Built:** data, six classes, doctrine, station kit, three hideouts, cargo demand.
- **Not built:** pirate clan stances, skill mix, tractor beam and sensors on the classes, fleet mix, S sizes.
- **Open questions:** ship names; flying style; handling values.
