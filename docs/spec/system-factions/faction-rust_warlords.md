# Rust Warlords (`rust_warlords`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-31 or earlier) unless marked.
Data: `data/factions/rust_warlords.tres`

## 1. Identity

- **Signature:** swarm with grapples and stay to strip the wreck.
- **Summary:** A scrap horde that lives for speed, impact and mechanical violence. Its ships are welded war rigs.
- **References:** Mad Max.
- **What it is not:** no hit and run like the Steppe Horde, no high technology like the Maelstrom Syndicate.
  The plows are not the main attack.

## 2. History

Scrap haulers lost their contracts and started to strip other ships.

## 3. World role

- **Goal:** fuel, plating and glory.
- **Home area:** scrap fortresses on asteroid fringes. No roaming base.
- **Economy:** strips ships and stations and sells the scrap.
- **Mining method:** none.
- **Player access:** a player cannot join for now.

## 4. Relations

- **Default stance:** hostile.
- **Other pirate clans:** neutral. Not built.
- **Player standing:** none.

## 5. Behaviour

- **In peace:** roams its belts and hauls scrap.
- **Targets:** supply lines, vessels and stations. The weakest ship first.
- **Mercy rule:** none. It strips each target.
- **Retreat:** after the loss of three quarters of the group.
- **Loot and cargo:** raw plating, fuel and salvage, dragged behind the group.
- **Traffic:** `boarders` (`content/traffic_types/boarders`). Belt raiders, the cargo ambush and war husks
  (`system-pirates.md`, "Free Raiders removed").

## 6. Combat

- **Style:** swarm, hold with grapples, board and strip. Explosive straight-line acceleration.
- **Weaknesses:** slow and open to attack while it strips.
- **Damage types:** kinetic and explosive.

### 6.1 Group (commander)

- **Doctrine:** `content/doctrines/rust_warlords`.
- **Tactics:** swarm, strip, board.
- **Target priority:** weakest, nearest.
- **Retreat limit:** 0.75 losses.
- **Commander skill:** trained (proposal, not set in data).

### 6.2 Pilot (one ship)

- **Skill mix:** rookies and trained (not set in data).
- **Flying style:** reckless, wants close contact. Not built: `FactionData` cannot set it.
- **Loss of commander:** the group scatters or flees.

### 6.3 Weapons

`loadout_table`. Weights are proposals, to balance. No lasers and no missiles.

| Combat role | gun | cannon | rocket pod | Reason |
|---|---|---|---|---|
| default | 4 | 5 | 3 | crude, loud weapons |
| screen | 5 | | 2 | fire in the swarm |
| disabler | 5 | | 1 | does not destroy the wreck |
| boarder | 4 | 3 | | close fire |
| striker | | 5 | 4 | hard hit at close range |
| escorted | 4 | 2 | | defence only |

### 6.4 Equipment

| Class | Equipment | Built |
|---|---|---|
| Scrapper, Pursuer, Sandstorm | small grapple | yes |
| War-Rig | electric grapple | yes |
| Crusher | electric grapple, boarding claws | grapple only |

## 7. Ships

- **Handling:** strong straight-line acceleration, heavy improvised armor. Values against other factions: open.

| Class | Size | Combat roles | Fleet jobs | What it does |
|---|---|---|---|---|
| Scrapper | S1 | screen | swarm | crowds the target |
| Pursuer | S2 | disabler, screen | interceptor | catches a ship that runs and grapples it |
| Sandstorm | S2 | screen | scout | finds wrecks and prey |
| War-Rig | S3 | striker | raid leader | holds the target with an electric grapple |
| Crusher | S4 | boarder, striker | boarding | clamps the target and breaches the hull |
| Dread-Hauler | S5 | escorted | scrap hauler | drags the salvage away |
| Doomsday | S6 | striker | flagship | leads large raids with its plow |

The early Skiff kit (`assets/blender/shipgen/pirate_skiff_*.py`) is a Rust asset with no class.

### 7.1 Fleet mix

Not built: today the `boarders` traffic mix holds all seven classes, so any group can get the Doomsday.

## 8. Stations

- **Station kit:** two module sets: its own and `content/station_modules/pirate/`.
- **Hideouts:** `content/location_kinds/pirate_hideout`, station `rust_station_a`.
- **Market:** black market.

## 9. Look

Rules: `assets/blender/shipgen/factions/pirate.md`. Class picture: `docs/ideas/faction-pirate-rust-classes.jpg`.

- **Shapes:** salvaged wreckage, scrap sheet metal, asymmetry (offset tower, angled plow, off-center boom and
  intake), welded spikes, ram plows, exhaust stacks, superchargers, cranes, chains, open salvage decks.
- **Colours:** rust and bare metal.
- **Engines and glow:** as the data colours.

## 10. Names

- **Pilots:** scrap nicknames (`name_vocabulary`).
- **Ships:** open.

## 11. State

- **Built:** data, ship classes, doctrine, grapples, hideout, station kits.
- **Not built:** clan stances, skill mix, boarding claws, fleet mix.
- **Open questions:** ship names; handling values.
