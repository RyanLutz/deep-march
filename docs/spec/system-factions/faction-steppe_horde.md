# Steppe Horde (`steppe_horde`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-30 or earlier) unless marked.
Data: `data/factions/steppe_horde.tres`

## 1. Identity

- **Signature:** never holds still and baits the target into a chase.
- **Summary:** Nomadic raiders on fast mounts. They treat systems and asteroid belts as open grasslands.
- **References:** the Huns and steppe horsemen.
- **What it is not:** no ambush spots like The Widow's Armada, no charge like the Draugr Raiders, no boarding.
  It uses grapples on the move. The Rust Warlords hold a target and stay to strip it.

## 2. History

Miners and haulers who lost their homes started to live in convoys.

## 3. World role

- **Goal:** stay free and keep the mother ship supplied.
- **Home area:** the Kagan, which moves from system to system. No territory.
- **Economy:** takes fuel and salvage.
- **Mining method:** none.
- **Player access:** a player cannot join for now.

## 4. Relations

- **Default stance:** hostile.
- **Other pirate clans:** neutral. Not built.
- **Player standing:** none.

## 5. Behaviour

- **In peace:** roams in wide migration arcs.
- **Targets:** supply lines, outposts and convoys. Armed ships first, then the nearest ship.
- **Mercy rule:** does not pursue a ship that drops its cargo and flees. Not built.
- **Retreat:** after the loss of half of the group.
- **Loot and cargo:** fuel, salvage and resources, taken on the move. Leaves wrecks.
- **Traffic:** `warband` (`content/traffic_types/warband`).

## 6. Combat

- **Style:** flanking runs, feigned retreats, thrust bursts. No long slugging match.
- **Weaknesses:** light hulls. The Kagan is their one base.
- **Damage types:** kinetic and explosive.

### 6.1 Group (commander)

- **Doctrine:** `content/doctrines/steppe_horde`.
- **Tactics:** feint (bait, run, strike); harass.
- **Target priority:** armed, nearest.
- **Retreat limit:** 0.5 losses.
- **Commander skill:** veteran (not set in data).

### 6.2 Pilot (one ship)

- **Skill mix:** mostly veteran (not set in data).
- **Flying style:** always moving. Not built: `FactionData` cannot set it.
- **Loss of commander:** the group scatters.

### 6.3 Weapons

`loadout_table`. Weights are proposals, to balance. No beams or torpedoes, because a ship must not hold still to fire.

| Combat role | gun | cannon | pulse laser | missile rack | rocket pod | Reason |
|---|---|---|---|---|---|---|
| default | 4 | 2 | 2 | 3 | 2 | fire on the move |
| screen | 5 | | | 1 | 2 | harassment while running |
| striker | | 2 | | 4 | 3 | one hard pass on the flank |
| escorted | 4 | | 2 | 1 | | defence only |

### 6.4 Equipment

| Class | Equipment | Built |
|---|---|---|
| Outrider | decoy | no |
| Horde | tractor beam (to take loot), grapple (to drag a target or its loot while moving) | no |

## 7. Ships

- **Handling:** fast, with strong rear thrust and light hulls. Values against other factions: open.

| Class | Size | Combat roles | Fleet jobs | What it does |
|---|---|---|---|---|
| Scout | S1 | screen | scout | finds prey and calls in the Horde |
| Outrider | S2 | screen | lure | baits the target and runs |
| Horde | S3 | striker | main raider | strikes the flank of the chasing ship |
| Warlord | S3 | striker | raid leader | commands and fires missiles |
| Khanate | S5 | escorted | spoils carrier | collects the loot and leaves early |
| Kagan | S6 | striker, escorted | flagship, roaming base | carries the small ships between systems |

The Kagan is to be S7. Its hull is 84 m now; it stays S6 until the model is longer than 120 m.

The Vanguard is not a Horde class (proposal: it repeats the Scout). Its ship files stay, unused.

### 7.1 Fleet mix

Not built: today the `warband` traffic mix holds all six classes, so any group can get the Kagan.

## 8. Stations

- **Station kit:** none.
- **Hideouts:** none. The Kagan is the base. Not built: it has no docking bays and no repair or trade service.
  Build this as an extension of carrier docking, so that any faction can use it
  (`system-stations/system-carrier_docking.md`).
- **Market:** black market on the Kagan. Not built.

## 9. Look

Rules: `assets/blender/shipgen/factions/pirate.md`. Class picture: `docs/ideas/faction-pirate-steppe-classes.jpg`.

- **Shapes:** curved horn rams (look only), overlapping lamellar armour, exposed bracing, large rear engines.
- **Colours:** grey and dull red.
- **Engines and glow:** orange. Trapezoid engines paired top and bottom; hexagons and rings are allowed.
- **Avoid:** boarding clamps.

## 10. Names

- **Pilots:** steppe names (`name_vocabulary`).
- **Ships:** open.

## 11. State

- **Built:** data, ship classes, doctrine.
- **Not built:** clan stances, skill mix, mercy rule, decoy, tractor beam and grapple on the classes, Kagan bays and services, fleet mix.
- **Open questions:** ship names; handling values.
