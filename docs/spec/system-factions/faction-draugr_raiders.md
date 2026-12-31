# Draugr Raiders (`draugr_raiders`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-31 or earlier) unless marked.
Data: `data/factions/draugr_raiders.tres`

## 1. Identity

- **Signature:** the only heavy chargers, and they never retreat.
- **Summary:** Viking-like warbands. They treat deep space as a frozen sea.
- **References:** Nordic legends, iron-clad longships.
- **What it is not:** no ambush spots, no rigid borders, no long-range fight.

## 2. History

Crews from a frozen mining colony took their ships and never returned.

## 3. World role

- **Goal:** plunder, and a name from each battle.
- **Home area:** ice fields. No held territory.
- **Economy:** takes what it can carry.
- **Mining method:** none.
- **Player access:** a player cannot join for now.

## 4. Relations

- **Default stance:** hostile.
- **Other pirate clans:** neutral. Not built.
- **Player standing:** none.

## 5. Behaviour

- **In peace:** sweeps onward.
- **Targets:** shipping lanes, resource outcrops and isolated stations. The nearest ship first.
- **Mercy rule:** does not attack a ship that has no weapons left. Not built.
- **Retreat:** never.
- **Loot and cargo:** what it can carry.
- **Traffic:** `warband` (`content/traffic_types/warband`).

## 6. Combat

- **Style:** build speed, ram, then close pressure with grapples and boarding.
- **Weaknesses:** turns slowly at speed and cannot stop a charge quickly.
- **Damage types:** kinetic, plasma and explosive.

### 6.1 Group (commander)

- **Doctrine:** `content/doctrines/draugr_raiders`.
- **Tactics:** spearhead (run up, charge); swarm.
- **Target priority:** nearest.
- **Retreat limit:** none.
- **Commander skill:** veteran (not set in data).

### 6.2 Pilot (one ship)

- **Skill mix:** mostly trained (not set in data).
- **Flying style:** commits to its vector. Not built: `FactionData` cannot set it.
- **Loss of commander:** the group rages.

### 6.3 Weapons

`loadout_table`. Weights are proposals, to balance. No beams or missiles.

| Combat role | gun | cannon | plasma | torpedo tube | pulse laser | Reason |
|---|---|---|---|---|---|---|
| default | 3 | 5 | 2 | 1 | 1 | heavy close fire |
| screen | 4 | | 1 | | 1 | fire on the run |
| disabler | 4 | | 1 | | | light fire while snaring |
| boarder | 3 | 4 | 1 | | | close fire |
| striker | | 5 | 3 | 2 | | one heavy hit |
| escorted | 4 | 1 | | | 1 | defence only |

### 6.4 Equipment

| Class | Equipment | Built |
|---|---|---|
| Skirmisher | grapple (to snare) | no |
| Jarl | grapple, boarding claws | no |

## 7. Ships

- **Handling:** heavy hulls, high charge speed, slow turn. Values against other factions: open.

| Class | Size | Combat roles | Fleet jobs | What it does |
|---|---|---|---|---|
| Thrall | S1 | screen | swarm | runs ahead and draws fire |
| Skirmisher | S1 | disabler, screen | interceptor | snares the target |
| Longship | S2 | screen | scout | finds the prey and starts the run |
| Berserker | S3 | striker | ram | hits the target at high speed |
| Jarl | S4 | boarder, striker | boarding | boards the snared ship and leads the raid |
| Drakkar | S5 | escorted | plunder carrier | carries the loot onward |
| Jormungandr | S6 | striker | flagship | rams with the hammer prow and leads the line |

### 7.1 Fleet mix

Not built: today the `warband` traffic mix holds all seven classes, so any group can get the Jormungandr.

## 8. Stations

- **Station kit:** none.
- **Hideouts:** none.
- **Market:** none.

## 9. Look

Rules: `assets/blender/shipgen/factions/pirate.md`. Class picture: `docs/ideas/faction-pirate-draugr-classes.jpg`.

- **Shapes:** a distinct silhouette for each class (serpent, axe head, anvil hammer, hammer prow), round shields,
  knotwork, dragon ribs, radiator blades. No top masts.
- **Colours:** cold steel and frost blue.
- **Engines and glow:** as the data colours.

## 10. Names

- **Pilots:** Norse names (`name_vocabulary`).
- **Ships:** open.

## 11. State

- **Built:** data, ship classes, doctrine.
- **Not built:** clan stances, skill mix, mercy rule, grapples on the classes, fleet mix.
- **Open questions:** ship names; handling values.
