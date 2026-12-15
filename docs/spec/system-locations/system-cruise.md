# Cruise
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/sub-location-cruise.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Fast flight between sites inside one location. Not a warp. In the first iteration.

## Decided

- The player picks a site. The autopilot flies there in cruise and brakes before it (`cruise_brake_margin_m`).
- Cruise raises the speed limit and thrust (`cruise_speed_scale`, `cruise_thrust_scale`, `SitesConfig`). The ship still flies by thrusters through the unified input interface. No code writes position, rotation or velocity (physics-only rule).
- Cruise ends at the destination, by the player, or by an interrupt.
- At about 2 km/s, 100 km takes about 50 s (first estimate; speed is tuned).

## Placeholder first

The autopilot reuses the group-move and arrival braking of fleet command (`system-tactical_mode`). Cruise only scales the limits.

## Open (must be settled, user, later)

- The interrupt rule: a hostile ship near, damage taken, both, or none. The user finds it an interesting mechanic, for example pirates that pull a ship out of cruise. Idea: `docs/ideas/sub-location-cruise.md`.
- Fuel or heat cost, if any.
- Whether AI traffic and escorts use cruise.
