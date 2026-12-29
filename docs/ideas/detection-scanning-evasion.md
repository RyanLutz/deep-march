# Detection, scanning and evasion

Status: raw. Not for build.

## User (2026-12-27)

- "It would be really interesting if the basic radar worked with a ray casting ray
  that spun around the ship, and when it made collision with the ship, it would ping
  it. So it would work like a real radar."
- Talk about the whole detection, scanning and evasion suite. All of it goes in the
  ideas folder over time.

## User (2026-12-29)

- Ships need a sensor range data point, so that ship parts can change it. The first
  use is an exploration cab on the test shuttle.

## Claude suggestions (not decided)

- Use a turning sweep angle, not one thin ray: a thin ray can pass between ships.
- One ray to each contact inside the angle, so asteroids hide ships behind them.
- A blip fades until the next pass. Radar quality is sweep speed and range.
- Jamming can add false blips. Target lock stays live.

## Topics to talk about (Claude)

| Area | Questions |
|---|---|
| Detection | Passive or active radar? Does an active radar show your position to others? |
| Range and signature | Do size, engine heat, weapon fire and shields change how far you are seen? |
| Scanning | What does a scan reveal: class, faction, cargo, damage, loadout? How long? |
| Identification | How a blip becomes a known ship (`system-sensors` spec has a first design). |
| Evasion | Cut engines, hide behind asteroids or in clouds, decoys, jammers, cloak? |
| Sharing | Do escorts and fleets share contacts? |
| Display | Radar ring, tactical map blips, last known position. |
| AI | Pirates and patrols must use the same rules as the player. |

Related: [weapons and equipment](weapons-and-equipment.md),
[discovery](discovery.md), [jamming spec, draft](../spec/system-equipment/system-jamming.md),
[ship identification spec](../spec/system-sensors/system-ship_identification.md).
