# Maelstrom Syndicate (`maelstrom_syndicate`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-31 or earlier) unless marked.
Data: `data/factions/maelstrom_syndicate.tres`

## 1. Identity

- **Signature:** is not seen until the trap closes.
- **Summary:** High-tech cyber-gang that uses laser drones and accurate rockets. It took the Axum techno cult idea. It treats piracy as an aggressive, overclocked enterprise.
- **References:** cyberpunk; the Maelstrom gang of Cyberpunk.
- **What it is not:** no open chase like the Steppe Horde, no charge like the Draugr Raiders, no grapples.

## 2. History

Companies abandoned their technicians, who now take the technology back.

## 3. World role

- **Goal:** get the best hardware.
- **Home area:** abandoned industrial complexes, dead orbital factories and irradiated asteroid fields. No roaming base.
- **Economy:** strips technology and sells it at black markets.
- **Mining method:** none.
- **Player access:** a player cannot join for now.

## 4. Relations

- **Default stance:** hostile.
- **Other pirate clans:** neutral. Not built.
- **Player standing:** none.

## 5. Behaviour

- **In peace:** lurks near its bases.
- **Targets:** tech convoys, communication hubs, research stations and military ships. The nearest ship first.
- **Mercy rule:** takes the technology and leaves the crew alive. Not built.
- **Retreat:** after the loss of half of the group.
- **Loot and cargo:** high-tier technology, sensors and energy systems. Module stripping is not built.
- **Traffic:** `warband` (`content/traffic_types/warband`).

## 6. Combat

- **Style:** jam and decoy, a burst opening strike, then close and board.
- **Weaknesses:** strong first strike, weak in a long fight. Overclocked systems run past their limits.
- **Damage types:** mostly energy (lasers).

### 6.1 Group (commander)

- **Doctrine:** `content/doctrines/maelstrom_syndicate`.
- **Tactics:** trap (lurk, spring).
- **Target priority:** nearest.
- **Retreat limit:** 0.5 losses.
- **Commander skill:** veteran (not set in data).

### 6.2 Pilot (one ship)

- **Skill mix:** mostly trained (not set in data).
- **Flying style:** overclocked and reckless. Not built: `FactionData` cannot set it.
- **Loss of commander:** the group continues the plan.

### 6.3 Weapons

`loadout_table`. Primary weapons are lasers and accurate kinetic rockets. Weights are proposals, to balance.

| Combat role | pulse laser | beam laser | missile rack | bolt | Reason |
|---|---|---|---|---|---|
| default | 5 | 4 | 3 | 1 | lasers and accurate rockets |
| screen | 6 | 1 | 1 | 1 | fast, short bursts |
| disabler | 5 | 2 | | | does not destroy the prize |
| boarder | 4 | 2 | | 1 | does not destroy the prize |
| striker | 2 | 5 | 4 | | burst when the trap closes |
| escorted | 5 | 2 | 2 | | defence |

The accurate kinetic rocket is not built. Today the guided missile rack stands in for it.

### 6.4 Equipment

No grapples. The Syndicate is high-tech and uses tractor beams.

| Class | Equipment | Built |
|---|---|---|
| Overclock, Mainframe | launch laser drones | no |
| Gridrunner | jammer | yes |
| Splice | EMP gun | no |
| Breaker | tractor beam | no |
| Mainframe | large jammer | yes |

## 7. Ships

- **Handling:** strong burst speed, fragile. Values against other factions: open.

| Class | Size | Combat roles | Fleet jobs | What it does |
|---|---|---|---|---|
| Drone (name open) | S0 | screen | laser drone | swarms the target and fires lasers |
| Spark | S1 | screen | decoy | shows itself and draws the prey in |
| Gridrunner | S2 | screen | scout, jammer | hides the group and blinds the prey |
| Splice | S1 | disabler, screen | interceptor | disables systems with EMP |
| Overclock | S3 | striker | ambusher | hits hard in the first seconds |
| Breaker | S4 | boarder, striker | boarding | holds the disabled ship and takes its technology |
| Mainframe | S5 | escorted | command, large jammer | stays hidden and controls the trap |

The Blackwall is not a Syndicate class: a huge ship is difficult to hide. Its ship files stay, unused.

Drones are not built. Build a general drone system that any faction can use.

### 7.1 Fleet mix

Not built: today the `warband` traffic mix holds all six classes, so any group can get the Mainframe.

## 8. Stations

- **Station kit:** none.
- **Hideouts:** `content/location_kinds/pirate_hideout`.
- **Market:** black market.

## 9. Look

Rules: `assets/blender/shipgen/factions/pirate.md`. Class picture: `docs/ideas/faction-pirate-maelstrom-classes-2.jpg`.

- **Shapes:** symmetric jagged industrial frames, serrated blades, forked prows, exposed coils, capacitor banks,
  optical wiring, hydraulic claws.
- **Colours:** gunmetal.
- **Engines and glow:** red. No windows and no cabins: small round camera lenses and thin glow lines, placed on purpose.

## 10. Names

- **Pilots:** hacker handles (`name_vocabulary`).
- **Ships:** open.

## 11. State

- **Built:** data, ship classes, doctrine, jammers, hideout guards.
- **Not built:** clan stances, skill mix, mercy rule, module stripping, EMP and tractor beam on the classes, fleet mix.
- **Open questions:** ship names; handling values.
