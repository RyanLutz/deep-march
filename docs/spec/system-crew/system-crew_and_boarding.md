# Crew and Boarding
*Tier 2 — System Spec. Status: APPROVED 2026-12-28 (user: "Yes" to "Do you approve that spec, so I can build
boarding?"). Built 2026-12-28, phases B1-B4 (`test/BoardingCheck.tscn`). Items marked **(proposal)** are first
choices for the user to check in play.*

Related: `system-equipment/system-tethers_and_disruption.md` (grapple, disruption), `system-weapons/phase-damage_resolution.md`
(part damage, broken systems), `system-ai/system-ship_interactions.md` (the winner's choices),
`system-economy/system-economy.md` (cargo, credits), `system-ai/system-ai_commander.md` (orders),
`system-stations/system-docking.md` (station services), `system-saving/system-saving.md`.

## 1. User decisions (2026-12-26)
1. Crew is a number per ship. Parts add quarters or marines. Crew is hired at stations. Losses lower the number.
2. A successful boarding can take cargo, capture the ship, and take or rescue crew. It does not strip parts.

## 2. Systems protocol (CLAUDE.md, 2026-12-28)
1. Could there be more things like this later? Yes: other boarding links (boarding clamps, ram claws), other
   crew users (wages, morale, prisoners, escape pods), other winner choices. So crew is a general ship value from
   stats and size defaults, the boarding link is any attached `grapple` tether, the winner's choices are one
   `Interaction` (data), and the AI boards through one data order. No faction, class, part or tactic id in code.
2. Is there a similar system already? Yes, and boarding extends them: the ship interaction channel
   (`system-ship_interactions.md`) carries the winner's choices; the tether service gives the link; the
   disruption and part damage states give "engines disabled"; the request router gives ownership checks; the
   ship transfer record carries crew through warps and docking; the station services (`habitat` module function)
   give hiring; the commander orders and conditions give AI boarding; `Fit` / `ShipFactory._resolve_stats` sum the
   part and module stats. No second system is added.

## 3. Crew (B1)
- **Numbers.** `Ship.crew = {sailors, marines}` (server; heads). `Ship.crew_limits = {capacity, marines, required}`:
  - `capacity` (sailor quarters) = `boarding_config.crew_by_size[size_class]` + the ship stat `crew_capacity`
    (part and module stats sum into it, `ShipFactory._resolve_stats`).
  - `marines` (marine berths) = the ship stat `marines` (parts and modules with a `marines` stat).
  - `required` = ceil(`capacity` × `required_share`), at least 1 when `capacity` > 0.
  - Sailors ≤ `capacity`, marines ≤ `marines`. Every existing ship gets its crew from the size table: no ship
    file needs editing. A ship with `capacity` 0 (drones) has no crew, no crew effects and cannot be boarded.
- **Start crew.** A ship spawned without a record is full: sailors = `capacity`, marines = `marines`. A ship
  bought at a shipyard comes with `required` sailors and no marines **(proposal)**.
- **Effects** (crew = sailors + marines; a marine also works the ship):
  - Crew below `required`: factor = lerp(`crew_effect_min`, 1, crew / `required`). Weapon reload runs at the
    factor (`WeaponComponent`: the cooldown counts down `delta × factor`); recovery from disruption runs at the
    factor. Turrets aim at once in this build (no turn rate), so there is nothing to scale for them.
  - Crew 0 (and `capacity` > 0): the ship is a derelict. `derelict_systems` (engines, steering, weapons) are off:
    no thrust, no turn, no fire. Physics still moves it. A derelict is not a broken system: crew back aboard turns
    them on.
- **Hire and dismiss** at a station with a working `habitat` module (service `habitat`, tab CREW). Price per head
  in `hire_price` (`sailors`, `marines`), paid from the wallet; dismiss pays nothing back. Only stored own ships;
  never above the limits. No wages in this build.
- **Record.** The ship transfer record has `"crew"`: `{sailors, marines}`. A record without the key is full crew.
- **Saved state:** register row "Crew per ship" (`system-saving.md` §3).

## 4. Boarding (B2, B3)
**Link.** An attached `grapple` tether (`grapple` archetype, also the electrified grapple) from the boarding ship
to the target ship (`tether_attached` / `tether_ended` on the instance bus). A boarding clamp is a later link.

**Board request** `request_board(ship_id, sailors, marines)` (player: key `board`, B; AI: `OrderBoard`). The
server refuses (reason on `boarding_ended`, no fight) unless all hold:
- the boarding ship has a grapple tether attached to the target, and no boarding of its own runs;
- the target has crew limits (`capacity` > 0), is not of the boarding ship's faction, and is not boarded already;
- the target shield is down (`active_shield()` 0);
- the target engines are `sporadic`, `disabled` or `broken` (a broken engine part counts, phase-damage_resolution.md
  §Part damage), or the relative speed is below `max_relative_speed_mps`;
- the party is at least 1 head and at most the ship's own crew. The party leaves the ship's crew at once.

The player panel sends the default party: every marine and every sailor above `required` (at least 1 sailor when
there is no marine) **(proposal)**; a chooser with numbers is left for the larger UI update.

**Fight** (server, `BoardingService`, one per location instance). One round each `round_sec` (2 s):
- strength = sailors × `sailor_strength` + marines × `marine_strength`; the defender's × `defender_bonus` (1.25).
- casualties this round = max(1, round(`round_loss_share` × min(boarders, defenders))). Each casualty falls on the
  defenders with chance attacker strength / (attacker + defender strength), else on the boarders; a casualty is a
  marine with chance marines / heads of that side.
- The defenders surrender when they fall to `surrender_share` of their start count or below (or 0): the attacker
  wins. The boarders lose at 0.
- The player can recall between rounds (`request_board_recall`, key `board` again, or the RECALL button): the
  boarders return to the ship's crew.
- A tether that ends (cut, broken, warp, lost) ends the action: boarders still aboard are lost.
- The target or the boarding ship leaving the instance ends it (`lost`).

**Win.** The fight stops. The server sends the interaction `boarding` (`content/interactions/boarding/`,
`boarding_config.interaction_id`) from the boarded ship to the **boarding** ship through the ship interaction
channel; the choices (data):
| Choice | Outcome | Can be done when |
|---|---|---|
| `take_cargo` TAKE CARGO | the target's goods move into the boarder's hold, highest unit price first, while they fit; an AI ship with no hold but a cargo drop drops it as flotsam (`request_jettison`). The boarders return | the target has cargo or a cargo drop |
| `take_crew` TAKE CREW | the surrendered crew join the boarding ship up to its free quarters and berths; the rest are ransomed: `ransom_per_head` each into the player's wallet (an AI winner gets nothing). The boarders return. The target is left with 0 crew (derelict) | survivors > 0 |
| `capture` CAPTURE | the surviving boarders stay as the prize crew; the surrendered crew leave **(proposal: they are let go; prisoners are open)**; the ship joins the boarder's side, stopped (the AI orders end), with its damage | surviving boarders ≥ the target's `required` |
| `leave` LEAVE | the boarders return; nothing taken | always |
Terms show: target name, survivors, cargo value, prize crew needed. An outcome that cannot be done gives
`fail_result` `cannot`: the action stays won and the choices are offered again (a new time limit). A timeout, a
warp or the boarding ship leaving: the boarders return (`left`). The AI rule (`AIRuleBoarding`) picks the first
choice of its `order` list whose `can_<choice>` term is true.

**Capture.** In place, no rebuild (physics only, no motion write): the ship's `faction`, `owner_peer` and groups
change; it leaves its old AI group (`ship_captured` → Commander, `AIController.leave_group`) and stops (a
`request_tactical_stop`). A player winner owns it (`PlayerRecord.owned`, group `player_fleet`, owner faction).
An AI winner's commander adds it to its group. Faction relations: the capture counts as an attack on the owner
(`ship_damaged(target, boarder, 0)`), so the stance and AI rules treat the boarder as hostile **(proposal: no
standing system exists yet; this is the hostile turn)**.
- A player's **controlled** ship that is captured is lost through the normal death path **(proposal)**: it is
  destroyed (`death_cause` `boarded`, `ship_destroyed`) because its pilot nodes are built for a player ship;
  the player gets nothing back (`ideas/player-death.md`). A player's other fleet ship changes side in place and
  leaves the player's record.

**Signals** (instance bus; mirrored ones also on `GameEventBus`):
| Signal | Scope | From → to |
|---|---|---|
| `crew_changed(ship, sailors, marines)` | [I+M owner] | Ship (server, `set_crew`) → BoardingPanel |
| `request_board(ship_id, sailors, marines)` | [G→I] / [I] | BoardingPanel, Commander → RequestRouter (shape, owner) → BoardingService |
| `request_board_recall(ship_id)` | [G→I] / [I] | BoardingPanel, Commander → RequestRouter → BoardingService |
| `boarding_started(ship, target, sailors, marines)` | [I+M] | BoardingService → BoardingPanel, Commander |
| `boarding_round(ship, target, boarders, defenders)` | [I+M] | BoardingService → BoardingPanel |
| `boarding_ended(ship, target, result)` | [I+M] | BoardingService → BoardingPanel, Commander; results: `won` (choice open), `repelled`, `recalled`, `cut`, `lost`, `left`, `take_cargo`, `take_crew`, `capture`, refusals `no_link`, `shielded`, `moving`, `no_crew`, `busy`, `bad_party`, `not_boardable` |
| `request_boarding_outcome(ship_id, action)` | [I] | OutcomeBoarding (InteractionService) → BoardingService |
| `ship_captured(ship, by, faction, owner_peer)` | [I+M] | BoardingService → Commander, Ship replicas (faction, owner, groups) |
| `crew_requested(peer_id, station_key, ship_id, kind, delta)` | [I] | RequestRouter (`request_crew`, economy kind `crew`) → DockingService; answer `economy_result` kind `crew` |

## 5. AI boarding (B4)
- **Order** `OrderBoard` (data: the tools of every order; the winner's AI choice comes from the one
  `boarding` interaction, `AIRuleBoarding.order`): attack the target
  with the order's fire groups; each group ship with a grapple attached to the target and no boarding of its own
  sends `request_board` with the default party once the target is boardable (`Boarding.boardable`, the same rule
  as the server) and the party is strong enough: party strength ≥ `min_odds` × defender strength ×
  `defender_bonus` (`min_odds` on the order, Rust 1.0 **(proposal)**). Ships without a grapple attack.
- **Condition** `ConditionBoarding` (`results`, empty = any end): the last boarding of the group on the target
  ended with one of these results (not counting `won` and refusals).
- **Rust Warlords** (`content/doctrines/rust_warlords`): tactic `swarm`: (1) swarm: attack, fire groups 1 and 2,
  tractor on; target destroyed → strip; target engines disabled (or broken) → (2) board: `OrderBoard`, fire groups
  1 and 2 (guns and grapples), tractor on; boarding ended with take_cargo / take_crew / capture / left or target
  destroyed → (3) strip: collect the loot, 40 s; boarding ended with repelled / cut / recalled, or 60 s → back to
  (1) swarm. Their AI rule order: take cargo, capture, take crew, leave (Rust strip wrecks: cargo first) **(proposal)**.
- Marine parts (data): the claw / boarding prows of the heavy boarding raiders (Brigantine, Warlord, Breaker, Jarl,
  Crusher) have `marines` in their `part_stats`. Ram parts have no crew rule (a ram is part armor only).

## 6. Data: `data/boarding_config.tres` (`BoardingConfig`)
| Field | Value | Meaning |
|---|---|---|
| `crew_by_size` | fighter 2, shuttle 4, drone 0, corvette 10, frigate 24, cruiser 48, capital 120 | sailor quarters by size class |
| `required_share` | 0.5 | share of quarters needed to fly and fight |
| `crew_effect_min` | 0.25 | factor at 1 head below `required` (lerp to 1) |
| `derelict_systems` | engines, steering, weapons | off with 0 crew |
| `hire_price` | sailors 200, marines 600 | CR per head |
| `round_sec` | 2.0 | seconds per fight round |
| `sailor_strength` / `marine_strength` | 1.0 / 2.0 | fight strength per head |
| `defender_bonus` | 1.25 | defender strength factor |
| `round_loss_share` | 0.2 | casualties per round, share of the smaller side |
| `surrender_share` | 0.25 | defenders surrender at this share of their start count |
| `max_relative_speed_mps` | 15 | boarding allowed below this speed with working engines |
| `ransom_per_head` | 250 | CR per surrendered head that does not join |
| `interaction_id` | `boarding` | the winner's choices |
Part stats: `marines` 6 on each heavy boarding raider prow **(proposal)**.

## 7. Client
- `ui/pilot/BoardingPanel.gd` (Pilot HUD, top right under the tether panel; UITokens styles): own crew
  `CREW s/cap  MARINES m/cap` while the ship has a grapple attached to a ship or boards; the hint `B BOARD`;
  during the fight `BOARDING <name>  US n  THEM n` and a RECALL button; toasts for the end results. The winner's
  choices are the normal `InteractionPanel`.
- `ui/station/CrewTab.gd` (station module window tab CREW, service `habitat`): one row per own stored ship:
  sailors / quarters, marines / berths, required; HIRE and DISMISS buttons per kind; the price; the result line.

## 8. Check
`test/BoardingCheck.tscn` (headless): crew limits from the size table and part stats; derelict and crew factor;
record round trip; hire and dismiss (price, limits, no service, not owner, bad shape); board refusals (no link,
shield up, engines working and fast, bad party, wrong owner); a fight to a win and a loss; recall; cut tether;
each winner choice (cargo, crew, capture) with player and AI winners; AI boarding by the Rust doctrine order.

## 9. Open
Wages and morale; prisoners; crew in escape pods; a party chooser; boarding clamps; recapture by the old owner;
standing with the owner faction.
