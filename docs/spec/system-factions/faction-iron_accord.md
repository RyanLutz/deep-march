# Iron Accord (`iron_accord`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-31 or earlier) unless marked.
Data: `data/factions/iron_accord.tres`

## 1. Identity

- **Signature:** fights in a tight armoured line and does not break formation.
- **Summary:** A brutalist, expansionist empire of cannons and heavy hulls.
- **References:** the feel of 1940s Germany without the atrocities: an imperial power.
- **What it is not:** no sun cult like Sol, which also has tough ships. No energy weapons.

## 2. History

An industrial colony armed its ore fleet, took its neighbours and became an empire.

## 3. World role

- **Goal:** territory and resources.
- **Home area:** fortress stations in rich asteroid belts.
- **Economy:** sells ore directly, and weapons.
- **Mining method:** plow harvest. A huge harvester plows through asteroids and collects the ore directly. Not built:
  build it as a data-driven mining method that extends `system-mining`, so that any faction can use it.
- **Player access:** playable later.

## 4. Relations

- **Default stance:** neutral.
- **Pirate clans:** hostile to all five.
- **Player standing:** open.

## 5. Behaviour

- **In peace:** guards its borders, mines and expands.
- **Targets:** intruders and enemies. Orders strangers to leave first. Not built.
- **Retreat:** after the loss of 70 percent.
- **Loot and cargo:** ore and metal.
- **Traffic:** open.

## 6. Combat

- **Style:** armoured line, broadside cannons.
- **Weaknesses:** slow to turn, weak against fast, close attacks.
- **Damage types:** kinetic and explosive.

### 6.1 Group (commander)

- **Doctrine:** none. Not built.
- **Retreat limit:** 0.7 losses.
- **Commander skill:** open.

### 6.2 Pilot (one ship)

- **Skill mix:** open.
- **Flying style:** holds formation. Not built: `FactionData` cannot set it.
- **Loss of commander:** open.

### 6.3 Weapons

`loadout_table`. Physical weapons only, cannons first. Weights are proposals, to balance.

| Combat role | cannon | gun | torpedo tube | rocket pod |
|---|---|---|---|---|
| default | 6 | 3 | 1 | 1 |
| screen | | 5 | | 2 |
| disabler | 2 | 4 | | |
| boarder | 2 | 4 | | |
| striker | 6 | | 2 | 1 |
| escorted | 2 | 4 | | |

### 6.4 Equipment

Plow and ore intake on the Sapper and Behemoth. Not built.

## 7. Ships

- **Handling:** heavy hulls (more hull points, no armour system), slow turn.

| Class | Size | Combat roles | Fleet jobs |
|---|---|---|---|
| Lance | S1 | screen | escort fighter |
| Hornet | S2 | screen | bomber |
| Drayman | S2 | escorted | courier |
| Bulwark | S3 | striker | line ship |
| Warden | S3 | disabler, screen | border patrol |
| Sapper | S3 | escorted | small plow harvester |
| Hammer | S4 | striker | cannon cruiser |
| Legion | S4 | boarder, escorted | troop carrier |
| Mule | S4 | escorted | ore hauler |
| Anvil | S5 | striker | heavy cruiser |
| Foundry | S5 | escorted | repair and supply ship |
| Colony | S5 | escorted | settler transport |
| Dominion | S6 | striker | battleship |
| Behemoth | S6 | escorted | huge plow harvester |
| Citadel | S7 | striker, escorted | mobile fortress and dock |

Built: the Bulwark (`accord_frigate`). All other classes are not built.

### 7.1 Fleet mix

Open. No traffic mix has the Bulwark.

## 8. Stations

- **Station kit:** brutalist fortress. Not built.
- **Market:** legal market.

## 9. Look

Rules: `assets/blender/README.md`.

- **Shapes:** brutalist blocks.
- **Colours:** dull blue-green grey and rust orange (on trial).
- **Engines and glow:** deep red-orange glow, orange engines.

## 10. Names

- **Pilots and ships:** open.

## 11. State

- **Built:** data, one ship, turret kit.
- **Not built:** 14 classes, doctrine, plow harvest, station kit, traffic.
- **Open questions:** names, skill, fleet mix, player standing.
