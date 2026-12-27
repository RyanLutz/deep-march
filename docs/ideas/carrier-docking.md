# Docking bays on ships

Status: decided in part. Not for build until there is a spec.

## User (2026-12-27)

- Ships with docking bays. Real ships dock on capital ships, not parked props.
- A ship can dock at any carrier speed, with a margin of error.
- Only small ships dock. Each bay has a largest size class, like station berths.
- A docked ship rides along (also warps and jumps), gets repair, can rearm and refit,
  and can transfer crew.
- When the carrier is destroyed, some docked ships escape.

## Claude suggestions (not decided)

- The autopilot flies to the bay with thrust and matches the carrier's velocity.
- The ship docks when position, relative speed and heading are inside the margins.
  Then it leaves the world, as at a station. No position is written.
- A hard carrier turn can break the approach; the ship goes around and tries again.
- A launched ship starts at the bay with the carrier's velocity.

## Open

- Which classes have bays (pirate capitals first? civic Sovereign or Atlas?), and how many.
- Does a docked ship add mass to the carrier?
- Escape chance and damage.
- Can enemy ships force their way into a bay (boarding)?

Related: [stations spec](../spec/system-stations/system-stations.md) §10,
[boarding spec, draft](../spec/system-crew/system-crew_and_boarding.md).
