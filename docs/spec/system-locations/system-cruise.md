# Cruise
*Tier 3 — Starter spec for the sites system. Status: first iteration built (S7, 2026-12-15); manual cruise, auto cruise and escort formation built (2026-12-19). Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/sub-location-cruise.md`).*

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
- `max_torque` is scaled by `cruise_torque_scale` (2026-12-19, "Turn rate" below).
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
- the player: a stop order (the `tactical_stop` key), a new move, attack, mine or dock order, a new cruise order, or pilot thrust or strafe (N-20 sends a stop; a Pilot command with no thrust does not);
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

## Manual cruise, auto cruise, escort formation (user, 2026-12-19)

Status: built (2026-12-19).

*As built.* Manual cruise: `InputManager` registers the `cruise_toggle` action in code (key C, not in `project.godot`) and sends `request_cruise_toggle(on)` from the mirrored `cruise_changed` state; `RequestRouter._cruise_toggle` checks and emits `request_manual_cruise`; `AIPilot._on_manual_cruise` sets `_manual_cruise`. `_end_order` skips cruise while `_manual_cruise`; a stop, a new order, a dock goal, a gate pass and the interrupt hook clear it. Auto cruise: `GroupMove.order` asks the leader's `AIPilot.planned_length()` and adds the `cruise` argument to `request_group_move`; every ship of the order starts cruise, the group speed uses `cruise_speed(true)` (the cruise speed of each member, escorts included); `AIPilot` ends it when the remaining path (follower: distance to its point) is under `cruise_brake_margin_m`. Torque scale in `Ship.set_cruise`. Formation: `FormationController._physics_process` with `formation_engage_delay_s` and `formation_rest_speed_mps`; `WarpFormUp` gets interval 0 (every frame). Test: `CruiseCheck` (manual, auto, group, formation). Note: Jolt limits body speed to 500 m/s by default (`physics/jolt_physics_3d/limits/max_linear_velocity`); the setting must be raised for the scaled cruise speed to be reached.

**Manual cruise.** The player turns cruise on and off with a key (`cruise_toggle`, `C` if free) in Pilot mode and flies by hand.
- Client: `GameEventBus.request_cruise_toggle(on)` [I]. `RequestRouter` (server) refuses it with no controlled ship, docked, warp charging or in warp. Else it emits `request_manual_cruise(ship_id, on)` on the instance bus. `AIPilot` of that ship sets `_manual_cruise`, calls `Ship.set_cruise(on)`, emits `cruise_changed`. `Ship.set_cruise` stays the only writer and `AIPilot` the only caller.
- Direct pilot control (N-20) normally ends the order and cruise. Manual cruise does not end by pilot thrust: `_end_order` leaves cruise on while `_manual_cruise` is true. Manual cruise ends by the toggle, a warp request, a dock goal, undock (new ship) and the interrupt hook. A move or cruise order from Tactical replaces it (the order's own cruise rule applies).
- The escorts follow the player ship's cruise state as built (section "Escorts cruise").

**Turn rate.** `cruise_torque_scale` (`SitesConfig`, 0.25): `Ship.set_cruise` also scales `max_torque` and restores it. It applies to every cruise (manual, auto, site cruise, escorts). The torque cost on the thrust budget (`torque_thrust_ratio`) is unchanged.

**Speed.** Drag is linear: top speed = `thruster_force / (mass x linear_drag)`, so cruise top speed grows by `cruise_thrust_scale` only; `cruise_speed_scale` only caps the autopilot. Start values `cruise_speed_scale` = 12 and `cruise_thrust_scale` = 12 (a Zenith: about 160 m/s to about 1950 m/s; the time to reach top speed stays about 1 / drag = 1.7 s). The user tunes both in play. Braking uses the cruise thrust: about 1.6 km from top speed.

**Auto cruise.** A Tactical move order (single ship or group move, `GroupMove`) whose path length is at least `cruise_auto_distance_m` (`SitesConfig`, 10000) turns cruise on for each ship in the order (the group speed uses the slowest cruise speed, as group moves do). Cruise ends when the remaining path is under `cruise_brake_margin_m` (2000, as for site cruise): the ship leaves cruise there and brakes at normal limits to the point. Cruise also ends with the order (stop, new order, arrival). A manual cruise that was on before the order is replaced by the order's rule. Below the distance nothing changes.

**Escort formation.** The 0.25 s timer (`formation_tick_interval`) is removed.
- Engage: while the owner pilots (Pilot mode) and the controlled ship has thrust or strafe input (`Ship.input_forward` or `input_strafe` not 0) for `formation_engage_delay_s` (`GameplayBalance`, 0.1) in a row, formation is engaged.
- Engaged: every physics frame the controller sends the slot destinations (heading rule: system-fleet_command.md, formation heading: the player's yaw while moving).
- Disengage: when the thrust input is 0 and the ship speed is under `formation_rest_speed_mps` (`GameplayBalance`, 2.0), "full stop". Until then the escorts keep their slots, also while the ship coasts. After it, nothing is sent; the escorts hold their last destination.
- Tactical with a move order of the player ship, and the warp form-up: unchanged except that pushes go out per physics frame while engaged (the order is the engage condition).
- Metric `FleetCommand.formation_tick` stays.

**Tests.** `CruiseCheck`: manual toggle (limits and `max_torque` scaled and restored, pilot thrust does not end it, warp request ends it), auto cruise (above the distance cruise on, exit at the margin, below the distance none, group), escorts: engage after 0.1 s of thrust (not before), slots kept while coasting, no pushes after full stop. Regression: `GroupMoveCheck`, `FlightCheck`, `WarpInterruptCheck`, `LocationWarpTest`, `PhysicsMotionCheck` around `CruiseCheck`.

**Manual cruise countdown (user, 2026-12-19).** Status: built (2026-12-19).
- Turning manual cruise on starts a spool of `cruise_spool_s` (`SitesConfig`, 3.0). The ship stays in normal flight during it. Cruise (and the escorts' cruise) starts when it ends.
- The pilot sees a held toast `CRUISE 3`, `CRUISE 2`, `CRUISE 1` (`cruise_spool_changed(ship, seconds_left)`, 0 = off) [I+M owner].
- The same key during the spool cancels it. A warp request, a dock goal, a stop, a new order and the interrupt hook cancel it too.
- Leaving cruise is instant. Auto cruise (move orders) has no spool.
- HUD: while the ship is in cruise the speed line uses `UITokens.ACCENT` and the unit text is the same (the CRUISE toast stays).
- Test: `CruiseCheck`: no cruise at 2.9 s, cruise at 3.1 s, cancel by the key, cancel by a warp request, auto cruise instant.

**Cruise does not collide (user, 2026-12-19).** Status: built (2026-12-19).
- Why: at cruise speed (up to about 2 km/s, 33 m per physics tick) a ship can skip through a thin collider, so no collision is better than a random one.
- While `Ship.cruise` is true the ship has `collision_layer = 0` and `collision_mask = 0`: it touches no asteroid, station, ship or debris, and rays (projectiles, guided missiles) do not hit it. A cruising ship cannot be damaged by weapons. AI detection areas do not see it (it leaves the detect layer). Hazard zones (area effects) are not changed by this rule.
- Leaving cruise: speed limits return at once. The collision layer and mask return only when the ship overlaps nothing (`PhysicsServer3D.body_test_motion` with the saved mask, zero motion, each physics frame). A ship that leaves cruise inside a body flies out at normal limits and becomes solid when clear. No refusal to leave cruise, no teleport, no push (only physics moves ships).
- Applies to every cruise (manual, auto, site, escorts). Only `Ship.set_cruise` and its frame check write the layer and mask.
- Test: `CruiseCheck`: layer and mask 0 in cruise and restored after; a ship that leaves cruise inside an asteroid stays non-colliding until clear; a ray at a cruising ship misses.
- Open: the Jolt speed clamp (`max_linear_velocity`) is still a separate setting.

**Open.** Collisions at about 2 km/s (a ship can ram an asteroid or station in one frame; no rule yet). Slow turning also slows the autopilot in cruise; the cruise path planner may need a wider curve. Both are checked in play.

## Open

- The interrupt rule is **closed for this spec series** (user, 2026-12-17). It is not decided and not planned here. It is kept as an idea (`docs/ideas/sub-location-cruise.md`): a hostile ship near, damage taken, both, or none; for example pirates that pull a ship out of cruise. The hook stays and nothing emits it by default.
- Fuel or heat cost: not now (user, 2026-12-17). There is no fuel yet and heat is only on weapons. Logged in `docs/ideas/fuel-and-heat.md`.
- **Escorts cruise (user, 2026-12-17).** Built 2026-12-17 (see "Escorts cruise" above).
- Whether AI traffic uses cruise: open.
