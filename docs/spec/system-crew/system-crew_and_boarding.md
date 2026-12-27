# Crew and Boarding
*Tier 2 — System Spec. Status: DRAFT 2026-12-26, not approved, not built.*

Related: `system-equipment/system-tethers_and_disruption.md` (grapple, disruption), `system-economy/system-economy.md`
(cargo, credits), `system-ai/system-ai_commander.md` (orders), `system-saving/system-saving.md`.

## 1. User decisions (2026-12-26)
1. Crew is a number per ship. Parts add quarters or marines. Crew is hired at stations. Losses lower the number.
2. A successful boarding can take cargo, capture the ship, and take or rescue crew. It does not strip parts.

## 2. Crew (proposal unless marked)
- Ship stats: `crew_capacity` (from parts and size), `crew_required` (to fly and fight), `marines` share of capacity
  from marine parts or modules. A marine counts 2 in a fight.
- `Ship.crew: {sailors, marines}`. Below `crew_required`, turn rate of turrets, reload and recovery from disruption
  get worse in proportion. With 0 crew the ship is a derelict: no thrust, no fire. Physics still moves it.
- Hire and dismiss at a station with a working `habitat` module; price per head in data. No wages in this build.
- Drones have no crew and cannot be boarded.

## 3. Boarding (proposal)
- Needs: an attached grapple, or a boarding clamp later; target shields down; target engines sporadic or disabled,
  or relative speed below a data value.
- The player presses `board` (key in the input map). AI boards by a commander order.
- The attacker chooses how many to send. The fight runs on the server in rounds of 2 s: each side loses crew by
  chance, weighted by strength (sailors 1, marines 2, defender bonus 1.25). The attacker can recall between rounds.
- A broken tether ends the action; boarders still aboard are lost.
- Win: the player chooses `take cargo`, `take crew` (recruit or ransom for credits) or `capture`.
- Capture needs enough spare crew for `crew_required`. The ship joins the attacker's fleet, stopped, with its damage.
  Faction relations turn hostile with the owner.
- A player ship that is taken: the player leaves in the normal death / respawn path (`ideas/player-death.md`).

## 4. Data and signals
`data/boarding_config.tres`; part stats `crew_capacity`, `marines`. Signals on `LocationEventBus`:
`boarding_started`, `boarding_round`, `boarding_ended`, `crew_changed`. Saved state: crew per ship (register row
when approved).

## 5. Build phases
B1 crew numbers, hire, effects. B2 boarding fight and take cargo / crew. B3 capture. B4 AI boarding.

## 6. Open
Wages and morale; prisoners; crew in escape pods.
