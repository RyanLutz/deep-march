# Cruise
*Tier 3 — Starter spec for the sites system. Status: first iteration built (S7, 2026-12-15). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/sub-location-cruise.md`).*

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

## As built (S7, 2026-12-15)

### Ship state

- `Ship.cruise` (bool) is the cruise state. `Ship.set_cruise(on)` is the only writer. Only the ship's own `AIPilot` calls it.
- Cruise on: `thruster_force` × `cruise_thrust_scale` and `max_speed` × `cruise_speed_scale`. Cruise off: the values from before cruise come back.
- The thruster budget (`Ship._apply_thrust_forces`) and the autopilot speed cap (`AIPilot._fly`, `AIPilot.cruise_speed`) read these two fields. Thus cruise scales the existing limits. The physical top speed is `thruster_force / (mass × linear_drag)`, so it also grows by `cruise_thrust_scale`.
- `max_torque` does not change. The ship turns as usual.
- No code writes position, rotation or velocity for cruise (rule 8). A ship that leaves cruise at high speed slows by drag and thrust.

### Order path (server authoritative)

1. Client: the local map shows a CRUISE button under a picked station site that the player knows (`PlayerState.knows_site`). The button sends `GameEventBus.request_cruise(site_key)` and asks for Tactical mode (N-20, as for every order of the controlled ship). The button is off when the ship is within `cruise_brake_margin_m` of the station edge.
2. `RequestRouter` (server) refuses the request when the sender has no controlled ship, is docked, has a warp drive that charges or is in warp, the site is not in the ship's location, the site is hidden from the sender (`DiscoveryService.is_visible`), or the ship is already within the stop distance.
3. Stop point: on the line from the ship to the site, at `nav_radius + cruise_brake_margin_m` from the site centre. The site centre is `Station.nav_center()` when a station entity has the site key, else the site position. `nav_radius` is 0 for a site with no entity.
4. `RequestRouter` emits `request_cruise(ship_id, stop_point)` on the instance bus of the ship.
5. `AIPilot` ends the current order and dock goal, turns cruise on, and flies a group-move leader path (obstacle path, `group_path_changed` display) to the stop point. The speed cap is `cruise_speed()` with cruise on. The arrival braking of `_fly` brakes with the cruise thrust and stops the ship at the stop point.
6. `DockingService` and `AIController` treat `request_cruise` as a move order: it cancels a dock and an attack order.

Only the controlled ship gets a cruise order. Escorts follow its cruise state (next section).

### Escorts cruise (built 2026-12-17)

`FormationController` (server, per player) reads `player_ship.cruise` every tick, also in Tactical with no order and during a warp form-up. It emits `request_escort_cruise(ship_id, active)` on the instance bus for each escort in the queue that is not away. The escort's `AIPilot` calls `Ship.set_cruise` (same scale of thrust and max speed as the leader; no new values). The escort still flies its formation slot by thrust (`formation_thrust_fraction`). The controller remembers which escorts it started; when the player ship leaves cruise, or an escort leaves the queue or goes away, it emits `active = false`. An escort with its own order ignores the signal; its own `_end_order` ends its cruise. No `cruise_changed` for escorts (HUD shows the controlled ship only). Test: `CruiseCheck` (two escorts: scaled limits, top speed above normal, slot error under `escort_gap_m`, cruise off after the leader's).

### End of cruise

Cruise ends when the cruise order ends. `AIPilot._end_order` turns cruise off and emits `cruise_changed(ship, false)`. That covers:

- arrival at the stop point (`navigation_order_completed`);
- the player: a stop order (the `tactical_stop` key), a new move, attack, mine or dock order, a new cruise order, or direct pilot control (N-20 sends a stop);
- a warp request (`LocationManager` sends a stop when the form-up starts);
- a dock goal (`request_dock_goal` ends the order);
- the interrupt hook (below).

Undock spawns a new ship (cruise off). A destroyed ship is freed. The client HUD clears the CRUISE indicator when the controlled ship changes.

### Boundary

Cruise does not leave the location. Sites lie inside `site_area_fraction` × radius. The location is a disc, so the straight path between two inside points stays inside. The boundary warning and loss rules (`system-locations.md`) apply unchanged in cruise. Cruise is not a warp and has no warp effects.

### Interrupt hook

- `request_cruise_interrupt(ship_id, reason)` on the instance bus. `AIPilot` ends the cruise order and brakes the ship with full normal thrust (emergency brake). A ship that is not in cruise ignores it.
- By default nothing emits it. The interrupt rule is open (`system-sites.md §12` point 2).
- Placeholder: `SitesConfig.cruise_interrupt_on_damage` (default false). When true, damage to a cruising ship interrupts cruise (reason `damage`). An interrupt on a hostile ship near is not built: the player ship has no detection. It needs the sensor rules first.

### HUD

`cruise_changed(ship, active)` ([I+M owner]) reaches the owner's client on `GameEventBus`. The PilotHUD shows a held toast "CRUISE" (ToastStack, tone `info`) while the controlled ship is in cruise. The toast shows in Pilot and Tactical mode. No own colors, fonts or style boxes.

### Test

`test/CruiseCheck.tscn` (headless; also wrapped by `PhysicsMotionCheck`): a station site at 40 km. Cruise stops within the brake margin, faster than the normal top speed allows, never above the scaled limits, ends with cruise off; a hidden site is refused. Two escorts cruise with the leader and keep their slots, and leave cruise with it.

## Open

- The interrupt rule is **closed for this spec series** (user, 2026-12-17). It is not decided and not planned here. It is kept as an idea (`docs/ideas/sub-location-cruise.md`): a hostile ship near, damage taken, both, or none; for example pirates that pull a ship out of cruise. The hook stays and nothing emits it by default.
- Fuel or heat cost: not now (user, 2026-12-17). There is no fuel yet and heat is only on weapons. Logged in `docs/ideas/fuel-and-heat.md`.
- **Escorts cruise (user, 2026-12-17).** Built 2026-12-17 (see "Escorts cruise" above).
- Whether AI traffic uses cruise: open.
