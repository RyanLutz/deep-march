# Guided missiles (physics flight)

**Status: draft of 2026-12-25; its flight model is built with weapon data phase 1 (2026-12-29). The user has not approved the motion lines L1 and L2 (§12) or the feel (§14).**
Parent: `system-weapons_and_projectiles.md` (§8, §9). Related: `../system-physics/system-physics_and_movement.md` (§2.1), `../system-netcode/system-netcode.md` (§5), `../../plan/motion_approvals.md` (D2, E2).

Items marked **(proposed)** are Claude's choices. The user has not confirmed them. Feel and tuning decisions are in §14.

> **As built 2026-12-29. Where this text differs from the draft below, this text wins.**
>
> - All data is in the projectile file (`system-projectile_data.md` §3, §4, §9a). There is no weapon-side dictionary and no `GameplayBalance` missile default. Shared constants: `missile_*` in `default_balance.tres`.
> - `Missile.gd` is a `SpaceBody`. Its first tick gives `launch_speed` as a force. Thrust acts along the nose until `burn_time`; linear drag then sets `max_speed`. Torque uses the ship steering law (`SpaceBody.steering_torque`) and corrects the sideways speed.
> - Guidance: `none`, `cursor`, `target`. `jam_resistance`, `lost_target`, `guidance_delay` as in the projectile spec.
> - Events: `projectile_impact` and `projectile_triggered`. `missile_detonated` is removed; an `effect` result shows the explosion.
> - A missile with `hit_points` can be shot down; its `destroyed` triggers run.
> - Lines: L1 and L2 are in `Missile.gd` and wait for the user. `PhysicsOnlyCheck` reports exactly these two.
> - Checks: `GuidedHitCheck`, `ProjectileTriggerCheck`. `MissileFlightCheck` (§13) was not made.

## 1. Goal

The user rejected the lines that move guided missiles without force (2026-12-25): "No I want physics for missiles."

- A missile is a physics body with mass. Its engine gives thrust. Its steering gives torque. Jolt computes the motion.
- After launch, no line writes the position, heading or velocity of a missile.
- A missile starts slowly and speeds up. It drifts in turns, because thrust acts only along its nose.

**Not in scope:** bullets (approved as they are), missile fan pattern (own spec, `docs/ideas/weapon-height-and-cant.md`), area damage (`docs/todo.md`, D-11), lock panel UI, ammunition.

**Dumb rockets:** `torpedo_launcher-small` is the only missile weapon in the game. It is `missile_dumb`, so `ProjectileManager.cs` moves it with the approved bullet lines (D1). No weapon fires a guided missile today. This spec does not change what the player sees until a guided weapon exists (phase G3) or the user moves dumb rockets to physics (§14, question 1).

## 2. Parts

| Part | Work |
|---|---|
| `Missile` (new, `gameplay/weapons/Missile.gd`, extends `SpaceBody`) | One `RigidBody3D` per live missile. Holds its stats, target id and age. Applies thrust and torque |
| `GuidedProjectilePool` (rewritten, same node and name) | Listens to `request_spawn_guided`, creates missiles, runs them in one loop per physics frame, tests hits, removes them. Server only |
| `DamageResolver` | No change. It gets `projectile_impact` as today |
| `SnapshotServer`, `SnapshotClient`, `LocationManager` | Replicate missiles (§8) |

Body setup:

- Gravity scale 0. Axis locks: linear Y, angular X, angular Z. No line corrects Y.
- Mass from data. Inertia = mass × `gyration_radius`², the same rule as ships.
- `linear_damp` and `angular_damp` from data, in replace mode. This is a resisting force, the same as on ships. It sets the top speed: `thruster_force / (mass × linear_drag)`.
- One small sphere shape. `collision_layer` = 0 and `collision_mask` = 0 **(proposed)**: the missile touches nothing, and the pool finds hits with a ray (§6).
- Registered in `EntityRegistry` as kind `missile`. Member of the group `physics_bodies`.

## 3. Launch state

A new body needs a start state. These are the only lines that set position, heading or velocity. **Each line needs the user's approval before it is written.**

| ID | Line | When | Why no force can do it |
|---|---|---|---|
| L1 | `Missile.gd`: `transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(from.x, 0.0, from.z))` | Once, before the body enters the tree | A new body must start at the muzzle, along the aim direction. Same pattern as A2 (approved) |
| L2 | `Missile.gd`: `linear_velocity = Vector3(ship_velocity.x, 0.0, ship_velocity.z)` | Once, before the body enters the tree | The missile was on the ship, so it has the ship's velocity. Same pattern as A1 (approved). Without it, a moving ship flies past its own missile |
| B2 | `SnapshotClient.gd:76`: `e.global_transform = sample(id)` | Each frame, client copies only | The line exists and is approved for the current objects. This spec also uses it for missile copies. Confirm this wider use |

- L1 replaces E2 in `motion_approvals.md`. E2 is no longer needed.
- No ejection speed is written. The missile leaves the tube by its own thrust. `muzzle_speed` is not used **(proposed; §14, question 3)**.
- Start spin is 0, the default of a new body. No line is needed.
- The muzzle speed caused by the ship's own rotation is ignored.
- A client copy gets no start position or heading line. It is hidden until its first snapshot pose. The user rejected a similar line for asteroid copies (A3).

## 4. Flight

Each physics frame, for each missile, while the engine burns:

1. **Thrust:** `apply_central_force` along the nose, with `thruster_force`. Always full thrust.
2. **Steering:** `apply_torque` about Y, toward the aim direction of §5, limited to ±`max_torque`. It uses the ship's braking-curve formula. That formula moves from `Ship._compute_steering_torque` to a shared method on `SpaceBody`, so there is one copy. Ship behavior does not change.

Phases:

| Phase | Time | Behavior |
|---|---|---|
| Burn | 0 to `burn_sec` | Thrust and steering |
| Coast | `burn_sec` to `life_sec` | No thrust and no steering. The missile keeps its velocity, less drag. It can still hit |
| End | `life_sec` | Self-destruct (§6) |

`fuel` is replaced by these two times. `turn_rate` is replaced by torque, inertia and `angular_drag`.

A missile past the lost radius of the location is removed with no effect, as today.

## 5. Guidance

### 5.1 Steering law (proposed)

A missile that only points at its target misses when it has sideways speed. Thus it must also turn its thrust against that sideways speed.

- `r` = target position − missile position.
- `v_side` = the part of (missile velocity − target velocity) that is perpendicular to `r`.
- Aim direction = `r − v_side × correction_sec`.

A larger `correction_sec` removes drift sooner. This law also leads a moving target, because it uses the relative velocity. It reads positions and velocities only.

**Test of the law** (2026-12-25, separate Godot 4.8 + Jolt project, not game code; 250 m/s² thrust, 4 s burn, 6 s life, 4 m hit radius):

| Case | `correction_sec` 0 | 1.5 | 5 |
|---|---|---|---|
| Target still at 800 m, ship still | hit | hit | hit |
| Target still at 800 m, ship moves sideways at 200 m/s | miss by 138 m | miss by 9 m | hit |
| Target crosses at 200 m/s, 800 m | miss by 347 m | miss by 50 m | hit |
| Target crosses, and accelerates at 100 m/s² against its motion | miss by 11 m | miss by 41 m | miss by 17 m |
| Target 60° off the nose, 400 m | miss by 45 m | hit | hit |

So a ship that changes course hard can dodge. Real targets are larger or smaller than 4 m, so these are first values only.

### 5.2 Modes

The weapon data gives the mode (`stats.guidance`). Today `WeaponComponent` always sends `auto_lock`.

| Mode | Target | Target velocity |
|---|---|---|
| `auto_lock` | Picked once at launch in the cone `lock_cone_degrees` about the launch direction. Kept until hit, end of life or target loss | Velocity of the target body |
| `track_cursor` | `Ship.input_aim_target` of the launching ship, read each frame on the server. It works for the player and for AI. No client input is read | 0 |
| `click_lock` | The ship's designated target id at launch. Kept as in `auto_lock` | Velocity of the target body |

- The missile stores the target `net_id`, not a node.
- **Target loss:** the target is destroyed, or leaves the location. The missile then holds its heading at that moment and flies on. It does not find a new target **(proposed)**. The same rule applies when `auto_lock` finds no target, when `click_lock` has no target, and when the launching ship of a `track_cursor` missile is gone.
- A cruising target cannot be hit (`system-cruise.md`). The missile still follows it.
- `click_lock` needs a way to designate a target (input, server request, UI). None exists. That part needs its own spec section before phase G4. Until then `click_lock` flies with no target.

**Difference between spec and code today:** the parent spec says `auto_lock` takes the nearest enemy. The code takes the ship nearest to the centre of the cone, and it can lock a friendly ship. See §14, question 6.

## 6. Hits and detonation

**Hit test (proposed):** each frame the pool casts a ray from the missile's position of the last frame to its position now. The ray mask is all layers and the launching ship is excluded, as today. The ray only reads positions. It catches fast missiles that pass through a thin hull between two frames.

Why not Jolt contacts: a contact pushes the target and the missile, needs continuous collision for speed, and lets missiles hit each other. The cost of the ray is that a missile cannot be shot down or bumped (§14, question 5).

The hit is found one physics frame after the missile crosses the hull. The effect is drawn at the hit position.

**On a hit:** emit `projectile_impact` (damage by `DamageResolver`), `projectile_hit` and `missile_detonated`, then remove the missile. Damage comes from the weapon's `damage`, once.

**At end of life:** emit `missile_detonated` with no damage, then remove the missile.

**Area damage is removed from the pool (proposed).** The parent spec says area damage is not built, but the pool has code for it. That code is wrong:

- The falloff never works. `has_method("global_position")` is always false, so the distance is always 0.
- `projectile_impact` carries no amount, so each body in the radius gets full damage.
- The target of the direct hit gets damage again from the blast.
- The launching ship is not excluded.

Area damage returns with D-11, as one design for dumb and guided missiles.

**Effect id:** the pool sends `explosion_small`. No composite with that name exists in `content/effects/composites/`. The weapon's `effects.explosion` gives the id, default `explosion`.

## 7. Create and remove (no reuse)

**Proposed:** do not reuse bodies. Create a `Missile` at launch and free it at the end.

- A reused body needs more lines that write position, heading, velocity and spin. A new body needs only L1 and L2.
- Creating one body took about 4 µs in the test project, without its visuals.
- When the body leaves the tree, `EntityRegistry` and the client despawn message work with no new code.

`missile_max_live` limits the live missiles per location (128, the pool size today). At the limit the launch is dropped with one warning. Add reuse only if a measurement shows a need.

## 8. Multiplayer

The server simulates every missile. A client never simulates one: Jolt gives different results on different machines, so a client missile could miss when the server missile hits.

| Step | Design |
|---|---|
| Spawn | The pool emits a new `[I]` signal `missile_launched(missile)`. `SnapshotServer` sends `client_spawn(&"missile", net_id, data)`, the same way as `asteroid_spawned`. Data: weapon id, muzzle height. A peer that enters later gets all live missiles |
| Copy | `LocationManager.client_spawn` builds a frozen `Missile` with its visuals only. It is hidden until its first snapshot pose |
| Motion | Missiles join the snapshot with the 24-byte ship entry. The existing line B2 moves the copy. The throttle byte says if the engine burns |
| Remove | `client_despawn` when the server body leaves the tree. `missile_detonated` is already mirrored |
| Muzzle flash | `request_spawn_guided` stays a fire event, for the flash only |
| Client pool | A client location has no `GuidedProjectilePool` |

**Traffic:** 24 bytes × 20 Hz = 480 B/s per missile per remote peer. 64 missiles are about 31 kB/s. The measured stress run is about 180 kB/s per client (P7).

The host draws the server missiles directly.

**Signal change:** `request_spawn_guided(position, heading, ship_velocity, weapon_id, owner_id)` replaces `(position, velocity, guidance_mode, weapon_data, owner_id)`. The pool reads the stats and mode through `ContentRegistry`, as `DamageResolver` does. `owner_id` keeps its place as the fifth argument, because `SnapshotServer` and `LocationManager` read it by index. `position.y` carries the muzzle height, for looks only.

**Saved state:** none. Missiles in flight are not saved.

## 9. Performance

| Metric | Content |
|---|---|
| `ProjectileManager.guided_update` | Forces and guidance, whole loop |
| `ProjectileManager.collision_checks` | Hit rays, whole loop |
| `ProjectileManager.guided_active_count` | Live missiles, summed over locations |

No new metric. The pool runs all missiles in one loop. `Missile` has no `_physics_process` of its own.

**Budget (proposed):** 64 live missiles in one location use at most 0.5 ms per physics frame for both loops.

**Measured in the test project** (same Mac, empty space): 128 missiles used 0.08 ms for forces and 0.06 ms for rays. A location with ships and asteroids costs more. The Jolt step, the snapshots and the visuals are not measured. Phase G2 measures them with `test/StressTest.tscn`.

## 10. Tunables

Per weapon, in `stats` of `content/weapons/<id>/weapon.tres`. `GameplayBalance` (`default_balance.tres`) holds the default of each (`default_missile_*`). All start values are first guesses for the user to tune.

| Key | Start value | Effect |
|---|---|---|
| `guidance` | `auto_lock` | Mode (§5.2) |
| `missile_mass` | 100 | Heavier: slower to speed up |
| `thruster_force` | 25 000 | Acceleration 250 m/s² |
| `linear_drag` | 0.4 | With thrust and mass: top speed 625 m/s, not reached in 4 s |
| `max_torque` | 500 | Turn acceleration 20 rad/s² |
| `gyration_radius` | 0.5 | Larger: slower to turn |
| `angular_drag` | 3 | Limits the turn rate |
| `burn_sec` | 4 | Engine time (`fuel` today) |
| `life_sec` | 6 | Time to self-destruct |
| `correction_sec` | 5 | Drift correction (§5.1). Higher: harder to dodge |
| `lock_cone_degrees` | 60 | `auto_lock` cone |
| `damage`, `fire_rate`, `heat_per_shot` | per weapon | As for other weapons |

In `GameplayBalance` only: `missile_max_live` (128).

Removed from `GameplayBalance`: `default_missile_turn_rate`, `default_missile_fuel`, `default_missile_blast_radius`, `missile_fallback_lead_distance`.

## 11. Visuals

All visuals are children of the body, so they follow it. They write no body state. The dedicated server builds none.

- **Model:** `assets.projectile_model` of the weapon, a small GLB. Until it exists, a plain capsule mesh.
- **Engine:** glow and ribbon with the look of `EngineStreamer`, on while the engine burns. `EngineStreamer` reads a `Ship` today, so it must also accept a `Missile`. The composite `trail_missile_exhaust` stays disabled.
- **Drift is visible:** the model points along the nose, and the ribbon shows the real path.
- **Muzzle height:** the model child starts at the muzzle height and falls to the plane at `muzzle_converge_pitch_degrees`, the same as bullets. This writes the local `position.y` of the model child, not of the body. The body stays at Y = 0.

## 12. Lines removed and added

**Removed** from `GuidedProjectilePool.gd` (line numbers of 2026-12-25):

| Line | Code | Note |
|---|---|---|
| 115 | `proj.velocity = new_dir * proj.speed` | Turns the missile without force. **It is not in `motion_approvals.md`**: the scan did not search for the name `velocity` |
| 118 | `proj.position += proj.velocity * delta` | D2, rejected |
| 119 | `proj.position.y = 0.0` | D2, rejected |
| 280 | `proj.position = Vector3(spawn_position.x, 0.0, spawn_position.z)` | E2, replaced by L1 |
| 281 | `proj.velocity = Vector3(velocity.x, 0.0, velocity.z)` | Replaced by L2. Also not in the list |

Also removed: the inner class `GuidedProjectile`, the slerp steering, `_trigger_explosion` (with lines 211 and 228), and `WeaponComponent._get_weapon_stats`.

**Added:** L1 and L2 in `Missile.gd`, the height line of the model child (looks only), and the force and torque calls (legal).

`PhysicsOnlyCheck.ALLOWED`: `GuidedProjectilePool.gd` goes from 5 to 0. `Missile.gd` gets 3: L1, L2 and the model child height.

**Other specs to update in the build session:** weapons §4, §8, §9, §12 to §14; physics §2.1 (exception table: L1, L2, B2), §3 and §9; netcode §5; `SIGNAL_CATALOG.md` and the event bus spec; `system-instance_isolation.md` §5; `system-effects.md` §7.

## 13. Build phases and tests

| Phase | Scope | Check |
|---|---|---|
| G1 | `Missile`, new pool, shared steering, `auto_lock`, target loss | `MissileFlightCheck`, `GuidedHitCheck`, `PhysicsOnlyCheck`, `FlightCheck` |
| G2 | Replication and load | `HostedSessionTest` with a guided weapon, `StressTest` |
| G3 | First guided weapon in `content/weapons/`, model, engine visuals | `CombatTest`, then the user plays it |
| G4 | `track_cursor`, then `click_lock` after its designation design | `MissileFlightCheck` cases |

`test/MissileFlightCheck.tscn` (new, headless) proves:

- [ ] The missile starts at the ship's velocity and its speed grows during the burn.
- [ ] In a turn, the velocity direction lags the nose direction.
- [ ] It hits a still target, a crossing target, and a still target from a ship that moves sideways.
- [ ] A lost target gives a straight flight and no error.
- [ ] After `burn_sec` no force acts. At `life_sec` it self-destructs with no damage.
- [ ] A missile at 1 000 m/s hits a thin hull.
- [ ] It never hits the launching ship, and one hit gives damage once.
- [ ] Y stays 0.

Changes to existing checks:

- `PhysicsMotionCheck` samples ships only. It must also sample missiles with the same one-step rule. It then wraps `MissileFlightCheck` and catches any motion write.
- `PhysicsOnlyCheck` must also search for the name `velocity`. Otherwise a line such as 115 passes. New hits in other files need a review.
- `GuidedHitCheck` uses the old signal arguments and a dumb weapon's stats. Update both.

`HostedSessionTest` proves: a client sees the missile, its copy follows the server path, and it disappears at the hit.

## 14. Open questions

The user decides. Each has a recommendation from Claude.

| # | Question | Recommendation |
|---|---|---|
| 1 | Do dumb rockets (the torpedo launcher) also become physics bodies? They are the only missiles in the game now, and they use the approved bullet lines | Yes. Use the same `Missile` body with no guidance. Do it after G1 |
| 2 | Do you approve lines L1 and L2, and the use of B2 for missile copies? | Yes |
| 3 | Does a missile leave the tube with extra speed, or only by its own thrust? | Only by thrust. Extra speed needs one more line without force |
| 4 | How much drift do you want: heavy and easy to dodge, or tight and hard to dodge? | Start with the §10 values. Tune them when you fly G3 |
| 5 | Can a missile be shot down, or hit another object and bounce? | Not in this build. Decide with point defence |
| 6 | Which ship does `auto_lock` take: the nearest in the cone, or the one nearest to the aim direction? Can it lock neutral ships? | Nearest to the aim direction. Never a ship of your own faction or fleet. Neutral ships only when no enemy is in the cone |
| 7 | What happens when the fuel ends: coast and then explode, or explode at once? | Coast for 2 s, then explode with no damage |
| 8 | Does a missile explode when it passes near a target, or only on a hit? | Only on a hit now. Decide again with area damage (D-11) |
| 9 | Does a missile that loses its target look for a new one? | No |
| 10 | Which guided weapon comes first, and for which faction? The Axum idea names fast kinetic missiles | One small `auto_lock` launcher for tests. Then an Axum weapon |
