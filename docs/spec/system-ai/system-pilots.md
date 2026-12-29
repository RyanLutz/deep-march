# Pilots and Command — System Specification
*Tier 2 — System Authority. Status: approved 2026-12-28 (user: "Yes"). P1 to P4 built 2026-12-28 (`test/PilotCheck.tscn`); §12 gives the rules as built.*

Related: `system-ai_behavior.md` (one ship), `system-ai_commander.md` (groups),
`../system-crew/system-crew_and_boarding.md`, `../system-equipment/system-jamming.md`,
`../system-weapons/phase-damage_resolution.md`.

## 1. Purpose

AI ships fly and shoot with no fault and all the same. A **pilot** gives each ship a skill level. The
**commander** of a group is a pilot in a real ship, so the group can lose its commander.

## 2. User decisions (2026-12-28)

1. Pilots have different skill levels.
2. One pilot per ship.
3. Skill covers reaction time, aim error, fire control, evasion and tool timing. Fire control, not burst
   length, because recoil comes later.
4. The AI commander is an entity in a real ship. When it is taken out, the fleet can become chaotic or flee,
   by its behavior.
5. The player can mostly tell which ship is the commander: most times it is the flagship. A very good
   scanner can tell for sure.
6. A pilot is one of the ship's crew. A pilot is a named NPC and can move to another ship.

The rest was proposed by Claude and approved with the file.

## 3. Rules

- The AI profile says **what** a pilot does (distances, thrust use). The skill says **how well**.
- Skill changes only AI input: when it acts, where it aims, when it fires. It never changes ship or weapon
  numbers, and never writes motion.
- No faction, class or skill id in system code. Server only.
- The ship that a player flies has no AI pilot. Player-fleet ships that the AI flies have one.

## 4. Data

| Item | Location | Contents |
|---|---|---|
| Skill level | `content/pilot_skills/<id>/pilot_skill.tres` | name, rank, the values of §5 |
| Skill mix | `data/factions/<id>.tres`, override per group (traffic type, raid) | level → weight, level of the commander |
| Command loss | doctrine | response and its values (§7) |

`aim_accuracy` and `fire_angle_threshold` move from `AIProfile` to the skill.

## 5. Skill values (start values, tune in play)

| Value | Meaning | rookie | trained | veteran | ace |
|---|---|---|---|---|---|
| `reaction_s` | delay before the pilot acts on a new target, order or threat | 1.2 | 0.7 | 0.4 | 0.2 |
| `aim_error_deg` | largest wander of the aim point | 7 | 4 | 2 | 1 |
| `aim_drift_s` | time for the error to move to a new value | 0.6 | 0.9 | 1.2 | 1.5 |
| `lead_factor` | part of the true lead the pilot uses | 0.3 | 0.55 | 0.75 | 0.95 |
| `fire_angle_deg` | fires when the nose is inside this angle | 20 | 12 | 8 | 5 |
| `fire_hold_s` | time on target before the pilot fires | 0.6 | 0.35 | 0.2 | 0.1 |
| `evasion` | 0 to 1: how much the pilot jinks under fire | 0 | 0.25 | 0.6 | 0.9 |
| `tool_delay_s` | extra delay to use a tool (EMP, grapple, tractor, jammer) | 3 | 1.5 | 0.7 | 0.2 |

Aim error is one smooth random offset per pilot, not new noise every frame.

**Fire control** is the group `fire_angle_deg`, `fire_hold_s` and later values: pause for recoil, heat and
power. Recoil is not built. Its compensation is a new skill value, not a new system.

## 6. Pilot

A pilot is an **NPC record**: id, name, job (`pilot`), skill level id, faction, ship, aim-error seed. No node
of its own. The record is general, so later jobs (hired captain, prisoner, mission person) use it too.

- One pilot per ship. The pilot is **one of the ship's crew count**: the count includes the pilot, and the pilot
  is the last to be lost in a boarding fight.
- Name: from a name list of the faction (data). Level: from the group's skill mix, by the location or record seed.
- **Transfer:** the owner can move a pilot to another of their ships, at a habitat or between a carrier and a
  docked ship. Two pilots can swap.
- A new ship of the player fleet needs a pilot from the player's pool or a hired one. With no pilot, the AI
  cannot fly it.
- Ship destroyed: the pilot dies. Ship captured or crew taken: the pilot goes with the crew (ransom, rescue or
  join, as `system-crew_and_boarding.md` says for crew).
- The player is the pilot of the ship they fly. A drone has no crew and no NPC; its group gives its skill.
- Raid records keep the pilot of each ship, so a survivor stays the same person.
- Later, not in this build: experience, pilot traits.

## 7. Command ship

- Each group has one **command ship**, the flagship: the largest class, then the highest pilot rank. A doctrine
  can put the commander in another ship (a decoy flagship). The commander is the pilot NPC of that ship.
- If the commander moves to another ship, the command moves with them.
- The commander logic (tactic, orders, shared contacts) works only while the command ship can command.
  It cannot command when: destroyed, captured, disrupted (engines and sensors off, or disabled), or jammed
  at a level that blocks orders (`system-jamming.md`).
- Orders need the link to reach a ship, the same as the player's escort orders.
- **Finding it:** no mark by default; the player can guess the flagship by its class. A very good scanner marks
  the command ship and shows the commander's name and level. The ship scan is not built
  (`../system-sensors/system-ship_identification.md`); until it is, a data value on the sensor module gives the
  mark inside its range.

**Command lost.** The doctrine picks a response:

| Response | What the group does |
|---|---|
| `succeed` | after `succession_s`, the next best pilot commands; until then ships keep the last order |
| `scatter` | no commander: each pilot fights alone with its own profile |
| `flee` | all ships withdraw |
| `rage` | all attack the ship that did it; no retreat |
| `yield` | ships stop fire and offer surrender (needs a surrender interaction, not built) |

A disrupted or jammed commander that recovers takes command back, if no successor has it. Each response can
have a chance, so one faction does not act the same each time.

Proposed: Steppe Horde `scatter`, Draugr `rage`, Corsair `succeed`, Maelstrom `succeed` (short), Rust
`scatter` or `flee`, Civic Transit Union `succeed`, traders `flee`.

## 8. Systems protocol (CLAUDE.md)

More of this later: yes (named pilots, hired captains, pilot traits, morale). Skill values and command-loss
responses are data, so each is a new file or field. Similar system: `AIProfile` and `Commander`; both are
extended, no second AI system. Morale is not part of this spec.

## 9. Open

- Do fixed-weapon misses (todo) get fixed first? A rookie's error on top of them can give no hits.
- Which sensor modules are "very good"?

## 10. Build phases

| Phase | Contents | Done when |
|---|---|---|
| P1 | skill data, aim, fire control, reaction | headless check: ace hits more than rookie, all above zero |
| P2 | skill mix, raid records, evasion, tool delay | a group has mixed levels; same seed, same levels |
| P3 | command ship, command loss responses, scanner mark | headless check of each response |
| P4 | named pilots, hire, transfer, player-fleet pilots, save | headless check of hire, transfer and refusals |

## 11. Saved state

`system-saving.md` §3: row "Pilots" (every named NPC record) and row "AI group records" (pilot of each ship).

## 12. As built (2026-12-28)

**Data.** `content/pilot_skills/<id>/pilot_skill.tres` (`PilotSkill`: the values of §5, `rank`, `hire_price`).
`data/pilot_config.tres` (`PilotConfig`): default mix (rookie 50, trained 40, veteran 9, ace 1), commander level
(veteran), level of the starting escorts (trained), level of a prize-crew pilot (rookie), jink times, jam block
level 3, default names. Overrides: `FactionData.skill_mix` / `commander_skill` / `name_vocabulary["pilot"]`,
`TrafficType.skill_mix` / `commander_skill`, `Doctrine.raid_skill_mix` / `raid_commander_skill`. All level, price
and weight values are **(proposal)**.

**Skill in the AI** (`AIController`; `Ship.skill()`). A ship with no pilot record (the player's own ship under an
attack order) uses `PilotConfig.unpiloted`, which is the AI as it was before pilots (lead 0.7, angle 15°, no error).
- Reaction delays a new contact target and an attack order. **(proposal)** Move orders act at once.
- Aim error is a turn of the aim point by a smooth random walk seeded by the pilot.
- Evasion: for `under_fire_s` after a hit (starting after the reaction time) the pilot adds a strafe jink to the
  engage flight.
- Tool delay: a fire group that an order adds (EMP, grapple) and the commander's jammer and tractor wait
  `tool_delay_s`.

**Pilots** (`gameplay/ai/Pilots.gd`, `Ship.pilot`, transfer record key `"pilot"`, `PlayerRecord.pilots` = the spare
pool). `ShipFactory` gives each new AI ship a pilot; the level comes from hash(galaxy seed, location, spawn
number). A drone holds only a level. A fleet ship with a crew and no pilot gets no AI flight, refuses orders
(`no_pilot`) and stays docked.
- Station: `request_pilot(station_key, pilot_id, ship_id, skill)`, service `habitat`, CREW tab. pilot_id 0 = hire;
  ship_id 0 = the pool; two ships swap. Refusals: `no_service`, `not_stored`, `not_owner`, `you_fly`, `no_crew`,
  `no_credits`, `not_hireable`, `not_found`. The last sailor of a piloted ship cannot be dismissed
  (`pilot_aboard`).
- Boarding **(proposal)**: take crew gives the pilot to the winner's pool when any of the crew join, else the pilot
  is ransomed with them. Capture: the old pilot leaves; a pool pilot takes the ship, else a rookie of the prize
  crew (without this rule a captured ship cannot reach a habitat).
- **Not built:** transfer between a carrier and a docked ship (no carrier crew screen exists).

**Command** (`Commander`). The command ship is the ship whose pilot record has `commander`: at group creation the
doctrine `command_role`, then the largest size class, then the pilot rank; its pilot gets at least the commander
level. Cannot command: destroyed, captured, no crew, engines and sensors both disabled or broken, or jammed at
level 3. Orders skip ships jammed at level 3. Doctrine `command_loss` (response → weight), `succession_s` (8 s),
`command_role`. A recovered commander takes command back unless a successor has it, also after `flee` or `rage`.
`yield` is not built. Signal `command_lost`. Responses: Steppe Horde `scatter`, Draugr `rage`, Corsair `succeed`,
Maelstrom `succeed` (3 s), Rust `scatter` or `flee`, CTU patrol `succeed`, CTU convoy `flee`.

**Scanner mark.** Module stat `command_scan_range_m` (`Ship.command_scan_m`). **(proposal)** The small sensor suite
has 1500 m, because it is the only sensor module. The commander sends `command_ship_spotted` each think; the ship
pips draw a ring with the pilot name and level.

**Saved state:** pilot records are built in memory; the save is not built (`system-saving.md` §3).
