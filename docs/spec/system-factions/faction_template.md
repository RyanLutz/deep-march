# <Faction name> (`<faction_id>`)

<!--
How to use this template:
- Copy it to docs/spec/system-factions/faction-<id>.md. One file for each faction.
- The faction spec says what the faction does and why.
- A system spec says how a mechanic works. Link to it. Do not repeat it.
- The .tres files hold the numbers. This spec holds the intent for those numbers.
- Mark each item `decided`, `proposal` or `open`. Do not leave an item empty. Write "none" or "open".
- No code names a faction. A new need becomes a general system that any faction can use.
- A faction is complete when sections 1 to 6 have no `open` item.
- Move all content of the faction's idea file (`docs/ideas/faction-*.md`) into the spec. Then set its status in
  `docs/ideas/README.md` to `in spec`. A faction that exists only in ideas has no data file yet.
-->

Status: draft
Data: `data/factions/<faction_id>.tres`

## 1. Identity

- **Signature:** one thing that no other faction does.
- **Summary:** two or three sentences.
- **References:** films, games, history.
- **What it is not:** the difference from the nearest faction.

## 2. History

The story of the faction.

## 3. World role

- **Goal:**
- **Home area:** where it lives and what it holds.
- **Economy:** what it makes, trades and needs.
- **Mining method:**
- **Player access:** can the player join? How?

## 4. Relations

| Faction | Stance | Reason |
|---|---|---|
| | hostile, neutral or friendly | |

- **Default stance:** for a faction that the table does not list.
- **Player standing:** what raises it and what lowers it.

## 5. Behaviour

- **In peace:**
- **Targets:** whom it attacks and why.
- **Retreat:** when it retreats.
- **Loot and cargo:** what it carries, drops and takes.
- **Traffic:** the ship groups that it sends through a system.

## 6. Combat

- **Style:**
- **Weaknesses:** how a player can beat it.
- **Damage types:**

### 6.1 Group (commander)

- **Doctrines:** one for each group type.
- **Tactics:**
- **Target priority:**
- **Retreat limit:**
- **Commander skill:**

### 6.2 Pilot (one ship)

- **Skill mix:**
- **Flying style:** AI profile for each combat role. Not built: `FactionData` cannot set it.
- **Loss of commander:**

### 6.3 Weapons

The reason for the weights in `loadout_table`.

| Combat role | Preferred weapon types | Reason |
|---|---|---|
| default | | |

### 6.4 Equipment

Chances for jammers, grapples, EMP guns, tractor beams and other modules. Not built: no table for this exists.

| Combat role | Equipment | Reason |
|---|---|---|
| default | | |

## 7. Ships

- **Handling:** speed, turn, hull and shield, compared with other factions.

| Class | Size | Combat roles | Fleet jobs |
|---|---|---|---|
| | S0 to S7 | | |

- **Size** is the longest side of the hull. It controls where a ship can dock. Not built: the code uses the
  `size_class` words (drone, shuttle, fighter, corvette, frigate, cruiser, capital). Metre limits: `system-ship.md` §13.1.
- **Combat roles** are in order. The first role with a weapon row selects the weapons.

### 7.1 Fleet mix

Which classes appear in a system, and how many, for each faction strength and system need. Not built
(`system-ship/system-faction_fleets.md`).

## 8. Stations

- **Station kit:**
- **Hideouts:**
- **Market:** normal or black market.

## 9. Look

What a player must recognise. Modelling rules stay in the style file:
`assets/blender/shipgen/factions/<name>.md`.

- **Shapes:**
- **Colours:**
- **Engines and glow:**
- **Detail:**
- **Avoid:**

## 10. Names

- **Pilots:**
- **Ships:**

## 11. State

- **Built:**
- **Not built:**
- **Open questions:**
