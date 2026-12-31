# Civic Transit Union (`civic_transit_union`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-31 or earlier) unless marked.
Data: `data/factions/civic_transit_union.tres`

## 1. Identity

- **Signature:** keeper of the gates. It keeps the routes open and fights only to protect traffic.
- **Summary:** A civilian transit and trade union.
- **References:** B-29 glass nose, luxury yacht, Bentley.
- **What it is not:** not a military power, and no raiding.

## 2. History

Route operators joined to protect the jump gates after the states stopped paying.

## 3. World role

- **Goal:** safe transit and trade in each system.
- **Home area:** transit stations that serve many factions, near gates and planets.
- **Economy:** transit, trade, services and jump gate tolls. The toll is not built: today it is a credit sink.
- **Mining method:** standard mining beams. Sells ore to others.
- **Player access:** the player can start in the Union, or as Independent (`system-factions.md`).
- **Gates:** jump gates appear in populated systems. The Union guards each one, unless the location is a pirate
  location. Not built: today the location owner holds the gate (`system-sites_gate.md`).

## 4. Relations

- **Default stance:** neutral.
- **Pirate clans:** hostile to all five.
- **Player standing:** open.

## 5. Behaviour

- **In peace:** runs transit, trade and patrols.
- **Targets:** enemies of traffic only.
- **Mercy rule:** civilians give rescue. Not built.
- **Retreat:** patrols leave after the loss of 60 percent. Convoys flee.
- **Loot and cargo:** passengers and trade goods.
- **Traffic:** `local`, `trade`, `industry` and `military` mixes.

## 6. Combat

- **Style:** defend traffic.
- **Weaknesses:** civil hulls are weak, and there are few heavy warships.
- **Damage types:** mostly energy and kinetic.

### 6.1 Group (commander)

- **Doctrine:** `content/doctrines/ctu_patrol` (military), `content/doctrines/ctu_convoy` (trade).
- **Tactics:** flank, attack all; escort, disperse.
- **Retreat limit:** 0.6 losses (patrol).
- **Commander skill:** open.

### 6.2 Pilot (one ship)

- **Skill mix:** open.
- **Flying style:** careful. Not built: `FactionData` cannot set it.
- **Loss of commander:** open.

### 6.3 Weapons

`loadout_table`. Weights are proposals, to balance.

| Combat role | pulse | gun | beam | cannon | missile rack |
|---|---|---|---|---|---|
| default | 6 | 2 | 2 | 1 | |
| screen | 4 | 2 | | | |
| disabler | 6 | 1 | | | |
| striker | 3 | 3 | 2 | 2 | 1 |
| escorted | 8 | 1 | 2 | | |

### 6.4 Equipment

Mining beams on the Pickup and Excavator. EMP on the Interceptor. Tow gear on the Wrecker. Not built.

## 7. Ships

- **Handling:** smooth and comfortable. Values against other factions: open. Parts set the role of a ship.
- Class names are vehicle classes.

| Class | Size | Combat roles | Fleet jobs | Built |
|---|---|---|---|---|
| Roadster | S1 | screen | police patrol | yes |
| Scooter | S1 | escorted | personal craft | no |
| Runabout | S2 | escorted | shuttle | yes |
| Courier | S2 | escorted | express cargo | no |
| Interceptor | S2 | disabler, screen | pursuit | no |
| Grand Tourer | S3 | striker | escort | yes |
| Atlas | S3 | escorted | hauler | yes |
| Pickup | S3 | escorted | miner | no |
| Ambulance | S3 | escorted | rescue, medical | no |
| Sovereign | S4 | escorted | carrier | yes |
| Heavy Liner | S4 | escorted | passengers | yes |
| Wrecker | S4 | escorted | tow, salvage, repair | no |
| Marshal | S4 | striker | police command | no |
| Road Train | S5 | escorted | bulk freighter | no |
| Excavator | S5 | escorted | large miner | no |
| Gatekeeper | S5 | escorted | jump gate service | no |
| Monarch | S6 | escorted | grand liner | no |
| Concourse | S7 | escorted | mobile transit hub and market | no |

### 7.1 Fleet mix

Open.

## 8. Stations

- **Station kit:** none of its own. Its stations often serve many factions.
- **Market:** legal market.

## 9. Look

Rules: `assets/blender/shipgen/factions/civilian.md`.

- **Shapes:** consumerist, sleek, luxury. Fighting vehicles are sleek and futuristic, but low poly.
- **Colours:** silver and dark grey.
- **Engines and glow:** blue-white.

## 10. Names

- **Pilots:** civil names (`name_vocabulary`).
- **Ships:** open.

## 11. State

- **Built:** data, six classes, two doctrines, traffic.
- **Not built:** 12 classes, gate guard rule, gate toll, mercy rule.
- **Open questions:** ship names, skill, fleet mix.
