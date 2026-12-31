# Sol (`sol`)

Status: draft. Template: `faction_template.md`. Items are `decided` (user, 2026-12-31 or earlier) unless marked.
Data: `data/factions/sol.tres`

## 1. Identity

- **Signature:** burns the target with heat, and its ships are hard to kill.
- **Summary:** A sun-worshiping cult that harnesses the power of the sun.
- **References:** solar religions, art deco.
- **What it is not:** no raiding, no cargo demands, no speed.

## 2. History

Colonists survived a dark winter at a dead star and started to worship the sun.

## 3. World role

- **Goal:** bring sunlight and the Sol faith to each system.
- **Home area:** stations close to stars.
- **Economy:** sells refined products, fuel and energy goods.
- **Mining method:** plasma harvest. A harvester vaporizes asteroids in a convective plasma stream and collects
  the vapors. The process refines the ore into products. Not built: build it as a data-driven mining method that
  extends `system-mining`, so that any faction can use it.
- **Player access:** playable faction. A player can join later, and standing depends on actions.

## 4. Relations

- **Default stance:** neutral.
- **Pirate clans:** hostile to all five.
- **Player standing:** depends on actions. Not designed.

## 5. Behaviour

- **In peace:** harvests, trades and preaches.
- **Targets:** enemies only. Demands no cargo.
- **Mercy rule:** gives rescue. Not built.
- **Retreat:** after the loss of three quarters of the group.
- **Loot and cargo:** refined products, fuel and energy goods.
- **Traffic:** open.

## 6. Combat

- **Style:** close and steady. Tough ships, much heat damage.
- **Weaknesses:** slow ships, and weapons that make much heat.
- **Damage types:** energy, plasma and fusion. Heat damage is not built (`docs/todo.md`).

### 6.1 Group (commander)

- **Doctrine:** none. Not built.
- **Retreat limit:** 0.75 losses.
- **Commander skill:** open.

### 6.2 Pilot (one ship)

- **Skill mix:** open.
- **Flying style:** steady. Not built: `FactionData` cannot set it.
- **Loss of commander:** open.

### 6.3 Weapons

`loadout_table`. Weights are proposals, to balance.

| Combat role | pulse | beam | plasma | fusion beam | solar flare | cannon | bolt | torpedo |
|---|---|---|---|---|---|---|---|---|
| default | 5 | 4 | 2 | 1.5 | 1.5 | 1 | | |
| screen | 5 | | | | | | 1 | |
| disabler | 5 | 2 | | | 1 | | | |
| striker | | 4 | 3 | 1.5 | 1 | 1 | | 1 |
| escorted | 5 | 2 | | | | | | |

First weapons (concepts): a small plasma cannon (slow heavy bolts) and a small fusion beam (short range, high heat).

### 6.4 Equipment

Harvest stream and vapor collector on the Mote, Gleaner and Crucible. Not built.

## 7. Ships

- **Handling:** slow, with more hull points and more mass. No armour system. The Luminary is fast only among Sol ships.
- **No S0:** Sol has no drones.

| Class | Size | Combat roles | Fleet jobs |
|---|---|---|---|
| Ember | S1 | screen | swarm guard |
| Luminary | S1 | screen | scout |
| Mote | S1 | escorted | survey, small harvest |
| Corona | S2 | disabler, screen | interceptor |
| Glint | S2 | escorted | courier |
| Pilgrim | S2 | escorted | passenger shuttle |
| Zenith | S3 | striker | line ship |
| Vesper | S3 | screen | patrol, rescue |
| Gleaner | S3 | escorted | harvester |
| Meridian | S4 | striker | heavy gunship |
| Censer | S4 | escorted | repair and fuel tender |
| Offering | S4 | escorted | trader |
| Equinox | S5 | striker | warship |
| Crucible | S5 | escorted | large harvester |
| Reliquary | S5 | escorted | freighter |
| Daybreak | S6 | striker | battleship, fusion beams |
| Sanctuary | S6 | escorted | liner, habitat, medical |
| Helios | S7 | striker, escorted | temple ark: carrier, market, refit |

Built: Luminary and Zenith. All other classes are not built.

### 7.1 Fleet mix

Open.

## 8. Stations

- **Station kit:** round forms and ray halos. Not built.
- **Hideouts:** none.
- **Market:** legal market.

## 9. Look

Rules: `assets/blender/shipgen/factions/sol.md` and `assets/blender/README.md` § Sol.

- **Core idea:** a sun with rays. A central fusion core, soft round hulls, a ray halo.
- **Colours:** dark bronze and gold.
- **Engines and glow:** yellow and orange. Glow lines end in points.

## 10. Names

- **Pilots and ships:** solar words (`name_vocabulary`).

## 11. State

- **Built:** data, Luminary, Zenith.
- **Not built:** 16 classes, doctrine, plasma harvest, heat damage, station kit, standing.
- **Open questions:** traffic, commander and pilot skill, fleet mix.
