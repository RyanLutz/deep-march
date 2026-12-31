# AI Commander and Director — System Specification
*Tier 2 — System Authority. Status: C1 to C5 built 2026-12-26 (`test/CommanderCheck.tscn`). §12 gives the rules as built.*

Related: `system-ai_behavior.md` (one ship), `system-ai_pilot.md` (flight), `system-fleet_command.md` (orders),
`../system-locations/system-pirates.md`, `docs/ideas/pirate-presence.md`, `docs/ideas/faction-pirate.md`.

## 1. Purpose

AI factions act as groups. A **commander** coordinates one group in a location. A **director** decides where the
groups of a faction are and what they do across systems. Both are generic: faction behavior is data only.

## 2. User decisions (2026-12-26)

1. The first build has the fight commander and the raid director.
2. The system controls all AI factions (pirates, police, traders, military).
3. A commander knows only what the ships of its group detect.
4. The test faction is the Civic Transit Union. Pirate doctrines come later, one faction at a time.

## 3. Rules

- No faction id, ship class id or tactic id appears in system code.
- The commander gives orders through the same instance-bus order signals that the player's fleet uses. It never
  writes a ship's position, rotation or velocity.
- Server only. Clients see only the ships.
- A ship of a player fleet is never in an AI group.

## 4. Levels

| Level | Scope | Decides | Where it runs |
|---|---|---|---|
| Director | one per faction | which groups exist, their route and task | server, global |
| Commander | one per group in a location | tactic, role orders, targets, retreat | inside the location instance |
| Ship | one ship | flight and fire | `AIController`, `AIPilot` |

A ship in a group obeys its commander's order. With no order it behaves as `system-ai_behavior.md` says.

## 5. Data

| Item | Location | Contents |
|---|---|---|
| Faction relations | `data/factions/<id>.tres` | stance to each other faction: hostile, neutral, friendly; a default |
| Doctrine | `content/doctrines/<id>/doctrine.tres` | tactics with weights and start conditions, retreat limit, target priorities, raid rules |
| Tactic | resource in or beside the doctrine | phases; per phase one order for each role, and end conditions |
| Faction | `data/factions/<id>.tres` | the doctrine ids that its group types use |

- **Order:** one small script each. First set: move, attack, form up, hold, withdraw. Added: orbit, charge.
- **Condition:** one small script each. First set: hostile contact, strength ratio, own losses, distance to
  target, target destroyed, time in phase. Added: charge done.
- **Role:** a tag such as screen, striker, anchor or escorted. It comes from ship data (class or kit part), never
  from a class name in a tactic. A ship with no matching tag takes the doctrine's default role.
- **Ability** (grapple, jammer and similar): a tag from a fitted module. Built 2026-12-27 as tool fields on an
  order (§12 "Tools"): a ship uses a tool only when it has it fitted.

A phase ends when one of its conditions is true and names the next phase. A tactic with no matching role ships is
not eligible. The commander selects the eligible tactic with the highest weight.

## 6. Commander

- Created for each group when its ships enter a location; removed when the group has no ships there.
- Shared contacts: the union of the contacts of the group's ships. A lost contact is kept for a doctrine time,
  at its last known position.
- Thinks at a data interval (start value 1 s). Groups are staggered over frames.
- Target choice uses the doctrine priorities (for example nearest, weakest, armed, carrying cargo).
- Retreat: when the retreat condition is true, the group flies to the location edge or its anchor and leaves. A
  ship that leaves does so by thrust.
- A hostile is decided by faction relations. This replaces the `player` and `enemies` detection groups for ships
  in groups.

## 7. Director

- Keeps **group records**: faction, group type, ship list (class and variant), system, location, task, strength.
  A record has no ships until a player is in its location.
- Tasks: patrol a route, escort traffic, raid, return. Task choice is data in the doctrine.
- Thinks on a slow data interval (start value 60 s).
- Raids follow `pirate-presence.md`: from controlled systems into unsecured neighbors, with a cap per region.
- Losses in a location are written back to the record.
- Groups in different records do not fight while no player is present (`docs/ideas/offscreen-fleet-battles.md`
  is not part of this system).
- Saved state: `system-saving.md` §3, row "AI group records".

## 8. Signals

On `LocationEventBus`. Orders reuse the existing `request_tactical_*`, `request_group_move` and
`request_formation_destination` signals.

| Signal | Emitted by | Meaning |
|---|---|---|
| `contact_changed(ship_id, target_id, seen)` | `AIController` | a ship gained or lost a hostile contact |
| `group_withdrew(group_id, ship_ids)` | commander | the ships left the location |
| `request_fire_groups(ship_ids, groups)` | commander | fire groups (1-based) under attack orders (§12 Tools) |
| `request_interaction(...)` | commander | `system-ship_interactions.md` §3 |
| `request_jammer_toggle(ship_id)` | commander | `system-jamming.md` §7 |

## 9. Performance

Metrics `AI.commander` and `AI.director`. Commander time grows with groups, not ships squared. The existing
StressTest budget applies.

## 10. Build phases

| Phase | Contents | Done when |
|---|---|---|
| C1 | faction relations; AI hostility uses them | a headless check: hostile factions engage, neutral ones do not |
| C2 | group, commander, shared contacts, orders | a CTU patrol group attacks one target together |
| C3 | tactics, phases, conditions, retreat | CTU patrol and convoy doctrines: flank, escort, withdraw |
| C4 | director: records, routes, raids, cap | a raid group travels from a source system and arrives |
| C5 | tuning and performance | StressTest budget holds |

Test checks: every doctrine loads; unknown roles, orders or conditions fail; system code holds no faction id.
Until pirate ships exist, hostile test groups use the placeholder raider (`axum-fighter-1`).

## 11. Open

- Raid caps, group sizes and intervals: values are tuned in play.
- What makes a system unsecured beyond §12 (`lawlessness` is 0 everywhere today, `system-sites.md` §12 point 14).
- Which factions raid: no faction has a `raid` doctrine yet, so the game starts no raids.
- Ungrouped ships keep their old targets: the placeholder raider does not shoot back at a CTU group. A
  group is not affected: it engages every ship its faction is hostile to, the player ship too.
- Civic Transit Union is neutral to the Steppe Horde, so CTU groups do not attack it.
- Saving group records (`system-saving.md` §3).
- Whether the player's escorts can use tactics later.

## 12. As built (2026-12-26)

**Data.**
- `FactionData`: `default_stance` ("hostile", "neutral", "friendly"), `stances` (faction id → stance),
  `doctrines` (group type → doctrine id). A group type is a traffic type id or `raid`. A faction's own
  data gives its stance to others; a faction is friendly to itself. the pirate clans are hostile by default;
  the other factions are hostile to `rust_warlords` (2026-12-30).
- `ShipDefinition.roles`: role tags of the class. Civic Transit Union: roadster `screen`, grand tourer
  `striker`, shuttle, Atlas and Sovereign `escorted`. Kit parts give no role yet.
- Doctrine, tactic, phase, order and condition are Resources (`gameplay/ai/commander/`); one `.tres`
  holds a doctrine and its tactics. `ContentRegistry` loads them and reports faults at start.
- Orders: move (distance and bearing from the target), attack, form up (on a role), hold, withdraw, orbit
  (circle the target at `distance_m` without an attack order; every think the goal is `step_deg` ahead of
  the ships of the role). An attack order already circles the target while it fires
  (`system-ai_behavior.md`, maintain distance); the AI profile sets how wide and how fast.
  Charge (a move to a point `through_m` past the target, on the line ships → target. The point is
  fixed when the order is first given in a phase, so the heading does not follow the target).
  Conditions (each can be inverted): hostile contact, strength ratio, own losses, distance to target,
  target destroyed, time in phase, charge done (the first ship of each charge is within `within_m`
  of its fixed point). Target priorities: nearest, weakest, armed, cargo.

**Rules.**
- A role key `*` in a phase means every ship that no other key names. A tactic is eligible when every
  named role of its first phase has a ship. A phase end with an empty next phase ends the tactic; the
  ships get a stop order and fly their route again.
- A group is one traffic entry of a location (`LocationSpawner`) whose faction has a doctrine for that
  traffic type, or one raid record. Ships of other factions in the entry, spawn-table ships and player
  ships are in no group and behave as before.
- A group ship: it does not use its detection volume. Every `ai_group_scan_sec` (0.5 s, staggered) it
  takes the ships inside `detection_range` (volumes that see all ships cost too much physics time).
  Hostiles come from faction relations; under a move order it starts no fight of its own; its leash starts where an engagement starts.
- A group that is hostile to a player's faction is also in the `enemies` group, so escorts hunt it.
- A phase with no target sends no move, orbit, charge or attack order.
- A phase end may name its own phase. The phase starts again, so a charge takes a new fixed point.
- Doctrine `fire_on_the_move`: a group ship under a move order fires at a hostile contact that is inside
  `engage_distance` and inside the fire angle of its nose. The order and the flight do not change.
  Without the flag a ship under a move order does not fire.
- At each phase change the commander sends the orders of the new phase again, also one that equals an
  order of an earlier phase.
- Withdraw: the ships fly away from the contacts toward the location edge. A ship leaves the location
  `leave_distance_m` (doctrine, 6000 m) from where it started to withdraw, or at the edge. It does not
  fly the whole 100 km. Leaving is not a loss. The retreat condition is permanent.

**Director.**
- `RaidDirector` is a node of `LocationManager` (server). Values: `data/director_config.tres`. Raid
  content (ships, chance, duration, AI profile) is in the doctrine.
- It plans only for the systems where a player is. Target: a location of such a system. Unsecured = not
  controlled by the raiding faction and either unpopulated or `lawlessness` ≥ `unsecured_lawlessness`.
  Controlled = the faction is the system owner or owns a location. Source = the nearest controlled
  system in jump range (the nearest `source_candidates` are checked). Cap = raid groups per target system.
- Record tasks: travel (`raid_travel_s`) → raid (`raid_duration_s`) → return → removed. The ships appear
  at an entry point of the location only while a player is there, and fly the station sites as a route.
  Destroyed ships leave the record; survivors of a freed instance stay in it.
- Patrol and escort groups come from traffic entries, so the director keeps no record for them. §7
  "patrol a route, escort traffic" is met this way.

**CTU doctrines.** `ctu_patrol` (traffic type `military`): flank (screen from 75°, the rest straight
in), then all attack; retreat at 60 % losses. `ctu_convoy` (`trade`): escorted ships withdraw, the
others form up on them, then attack a hostile inside 600 m; retreat when the seen hostiles have more
than twice the group's strength.

**Steppe Horde doctrine** `steppe_horde` (traffic type `warband`, `data/ai_profiles/warband.tres`).
Signature: never hold still, bait the target into a chase (`docs/ideas/faction-pirate.md`). Tactic `feint`,
a loop: (1) bait, 12 s: screen attacks, strikers orbit at 1100 m; (2) run, 8 s: screen flies 2000 m away
from the target, strikers move to 90° off that line at 800 m; (3) strike, 20 s: all attack; then bait again.
Tactic `harass` (no screen or no striker): all attack. Retreat for good at 50 % losses. Priorities: armed,
nearest. No ramming, no boarding. No raid rules. Roles: scout, outrider, vanguard `screen`; horde, warlord,
khanate `striker`. The strike starts on time, not on a proof that the target chases.

**Draugr Raiders doctrine** `draugr_raiders` (traffic type `warband`, AI profile `warband`). Signature:
the only heavy chargers, and they never retreat (`docs/ideas/faction-pirate.md`). No retreat condition.
`fire_on_the_move`. Tactic `spearhead` (needs a striker): (1) run up, 8 s: strikers move to 1200 m from
the target, all other ships attack; (2) charge: strikers charge to 900 m past the target, the others
attack. The charge starts again when it is done (300 m from the point) or after 30 s, so the strikers
turn and charge back. The charge has `ram` on (2026-12-28): a striker with a ram (a whole part with armor of at
least `ram_armor_min`, `phase-damage_resolution.md` §Ramming) charges into the target, not past it; ram damage is
collision damage. Tactic `swarm` (no striker): all attack. Priority: nearest. No grapple or boarding. Roles come from ship data: Thrall, Skirmisher, Longship `screen`;
Berserker, Jarl, Drakkar, Jormungandr `striker`.

**Draugr test group.** `test_hub/draugr_1`: one `traffic_path` site, owner `draugr_raiders`, traffic type
`warband`, 7 ships (2 Thralls, Skirmisher, Longship, 2 Berserkers, Jarl).

**Test group.** `test_hub/horde_1`: one `traffic_path` site, owner `steppe_horde`, with `traffic_type`
`warband` and 6 ships in the site params (2 scouts, outrider, vanguard, 2 Horde raiders).

**Tools (2026-12-27, proposal).** Every order has three tool fields. The commander gives them like a player
uses them, only to ships that have the tool fitted:
- `fire_groups` (1-based, default `[1]`): the fire groups a ship fires under an attack order or `fire_on_the_move`.
  Sent once per change with `request_fire_groups(ship_ids, groups)` [I] → `AIController`. Data puts EMP guns and
  grapples in fire group 2, so an order picks guns, tools or both.
- `tractor`: a ship with a tractor mount locks the group's target (`request_tractor_toggle`, the player's
  request) and releases it under an order without the flag. The commander tracks the lock from
  `tether_attached` / `tether_ended`.
- `jammer`: a ship with a jammer switches it on (`request_jammer_toggle`, `system-jamming.md` §7); an order
  without the flag switches it off.

**Held ships (2026-12-27, proposal).** A group ship that got a move order from its commander stays where the
order ended and starts no fight of its own until the commander sends a stop (the tactic ends). Before, it flew
its traffic route again when the move ended. An attack order is not affected.

**Orders added (2026-12-27).** Interact (`OrderInteract`, `interaction` id, `distance_m`): once per phase,
sends the interaction to the target (`request_interaction`, `system-ship_interactions.md`), holds fire and closes
to `distance_m` from the target on the line target → group. Collect (`OrderCollect`, `radius_m`): move to the
nearest loot flotsam within `radius_m` of the last kill (else of the group centre); hold when there is none.

**Conditions added (2026-12-27).** Interaction (`interaction` id, `results`: the last such interaction with the
target ended with one of these results; `invert`), target cargo (`min_value`: the target's cargo value is at
least this many credits), target
disabled (`system`, default `engines`, is disabled or broken by part damage), loot near (`radius_m`, same centre as collect).

**Systems protocol answers (CLAUDE.md, 2026-12-27).** Orders and conditions are general: `interact` takes any
interaction id, `interaction` any result list, `collect` any loot flotsam, `target disabled` any system; the
tools are order fields, so a new tool is one field and one request. The three faction behaviors are data only
(doctrines, fits, traffic types). Not folded in: a separate "ability" system for tools (the fire groups and the
player requests already cover them).

**Corsair Fleet doctrine** `corsair_fleet` (traffic type `boarders`, AI profile `boarder`: fights at 180 m, the
range of EMP guns and grapples). Signature: disables the target and demands cargo (`docs/ideas/faction-pirate.md`).
Interaction `cargo_demand` (`system-cargo_demand.md` §3) to targets with cargo from 500 CR; the ships collect loot
(doctrine `collects_loot`).
Tactic `shakedown` (target with cargo): (1) demand: interact `cargo_demand`, all close to 600 m and hold fire; result `paid` → collect, any
other result →
(2) disable: all attack with fire group 2 only (EMP); engines disabled → (3) ultimatum: a second demand from
300 m; paid → collect, otherwise, or 45 s in (2), (4) plunder: all attack with fire groups 1 and 2; target
destroyed → (5) collect the loot, up to 40 s → (6) leave: withdraw. Tactic `hold_up` (no cargo): disable,
plunder, collect, leave. Retreat for good at 50 % losses. Priorities: cargo, nearest. Fits: EMP guns in fire
group 2 on Skiff, Cutter, Sloop, Corsair, Brigantine.

**Maelstrom Syndicate doctrine** `maelstrom_syndicate` (traffic type `warband`, AI profile `warband`). Signature:
is not seen until the trap closes. Tactic `trap`, with no start condition: (1) lurk: all hold where they are,
jammers on; a ship of the group within 1200 m of a target → (2) spring: all attack, jammers on; target
destroyed or lost → lurk again. Retreat at 50 % losses. Fits: `jammer-small` on the Gridrunner,
`jammer-medium` on the Overclock (its sensor slot is medium now). The jammer masks the lurking ships as unknown
pips among decoys and takes the target lock at level 2.

**Rust Warlords doctrine** `rust_warlords` (traffic type `boarders`, AI profile `boarder`). Signature: swarm with
grapples and stay to strip the wreck. Tactic `swarm`: (1) swarm: all attack with fire groups 1 and 2, tractor on;
target destroyed → (2) strip: collect the loot at the wreck and stay 40 s, then fly the route again. Retreat at
75 % losses. Priorities: weakest, nearest. Fits: grapples in fire group 2 on Scrapper, Pursuer, Sandstorm;
electrified grapples on War-Rig and Crusher; a tractor beam on the Crusher. Grapples bounce while the target's
shield is up, so the guns take the shield down first. **(proposal)** Strip = take the loot flotsam (cargo drops)
the wreck left; salvage of parts is not built. Boarding: see "Boarding (2026-12-28)" below.

**Boarding (2026-12-28, `system-crew/system-crew_and_boarding.md` §5).** Order `OrderBoard`: attack the target with
the order's fire groups; a group ship whose grapple holds the target sends `request_board` with the default party
once the target is boardable. Condition `ConditionBoarding` (`results`, empty = any end): the last boarding of the
group in this phase ended. The commander tracks its grapples (`tether_attached`), its boardings (`boarding_started`
/ `boarding_ended`) and captures (`ship_captured`: a captured ship leaves its group; the winner's group takes it
in). Rust Warlords: swarm → engines disabled or broken → board → boarding won and done, or kill → strip;
boarding failed or 60 s → swarm. `OrderBoard.min_odds`: board only when the party is strong enough.

**Test groups (2026-12-27).** One `traffic_path` site each in `test_hub`, 6 ships:
`test_hub/corsair_raid_1` (2 Skiffs, Cutter, Sloop, Corsair, Brigantine), `test_hub/maelstrom_trap_1` (2 Sparks,
Splice, Gridrunner, Overclock, Breaker; one route point, so they wait there), `test_hub/rust_swarm_1`
(2 Scrappers, Pursuer, Sandstorm, War-Rig, Crusher).

**C5.** Not tuned in play. A commander thinks once per second; groups are staggered. See decisions_log
for the StressTest result.
