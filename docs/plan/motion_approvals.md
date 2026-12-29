# Lines that move an object without force

Status: **waiting for user approval** (2026-12-25). Mark each ID `approved` or `rejected`.

Lines that apply a force or torque are legal and are not in this list.

| ID | Line | What it does | Recommendation | Decision |
|---|---|---|---|---|
| A1 | [ShipFactory.gd:83](../../gameplay/entities/ShipFactory.gd#L83) `ship.position = pos` | Sets the position, heading and speed of a new ship. | Approve | approved |
| A1 | [ShipFactory.gd:84](../../gameplay/entities/ShipFactory.gd#L84) `ship.position.y = 0.0` | Sets the position, heading and speed of a new ship. | Approve | approved |
| A1 | [ShipFactory.gd:85](../../gameplay/entities/ShipFactory.gd#L85) `ship.rotation.y = yaw` | Sets the position, heading and speed of a new ship. | Approve | approved |
| A1 | [ShipFactory.gd:86](../../gameplay/entities/ShipFactory.gd#L86) `ship.linear_velocity = Vector3(velocity.x, 0.0, velocity.z)` | Sets the position, heading and speed of a new ship. | Approve | approved |
| A2 | [LocationSpawner.gd:692](../../gameplay/world/LocationSpawner.gd#L692) `asteroid.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, 0.0, pos.z))` | Puts a new asteroid in its place. | Approve | approved |
| A3 | [LocationManager.gd:262](../../gameplay/world/LocationManager.gd#L262) `a.rotation.y = float(d.get("yaw", 0.0))` | Sets the heading of a new asteroid copy on a client. | Approve | rejected, line removed |
| A4 | [Asteroid.gd:39](../../gameplay/world/Asteroid.gd#L39) `angular_velocity = Vector3(0.0, randf_range(-spin, spin), 0.0)` | Gives a new asteroid its spin, without torque. | Your decision | approved |
| A5 | [Asteroid.gd:141](../../gameplay/world/Asteroid.gd#L141) `debris.global_position = global_position` | Puts new debris at the destroyed asteroid. | Approve | approved |
| A6 | [Station.gd:53](../../gameplay/world/Station.gd#L53) `station.position = Vector3(center.x - core_centre.x, 0.0, center.z - core_centre.z)` | Puts a new station in its place. | Approve | approved |
| B1 | [SpaceBody.gd:66](../../gameplay/physics/SpaceBody.gd#L66) `global_position = p` | Moves a body back to the Y = 0 plane. | Approve | rejected, line removed |
| B2 | [SnapshotClient.gd:76](../../gameplay/net/SnapshotClient.gd#L76) `e.global_transform = sample(id)` | Copies the server position to a client. | Approve | approved |
| C1 | [AncientFold.gd:91](../../gameplay/world/AncientFold.gd#L91) `ship.global_transform = Transform3D(turn * ship.global_basis, _body.to_global(to[0]) + out * (_reach + _exit))` | Teleports a ship through a fold and sets its speed. | Your decision | approved |
| C1 | [AncientFold.gd:92](../../gameplay/world/AncientFold.gd#L92) `ship.linear_velocity = v` | Teleports a ship through a fold and sets its speed. | Your decision | approved |
| D1 | [ProjectileManager.cs:236](../../gameplay/weapons/ProjectileManager.cs#L236) `proj.Position += proj.Velocity * delta;` | Moves bullets each step, without force. | Your decision | approved |
| D1 | [ProjectileManager.cs:237](../../gameplay/weapons/ProjectileManager.cs#L237) `proj.Position = new Vector3(proj.Position.X, 0f, proj.Position.Z);` | Moves bullets each step, without force. | Your decision | approved |
| D2 | [GuidedProjectilePool.gd:118](../../gameplay/weapons/GuidedProjectilePool.gd#L118) `proj.position += proj.velocity * delta` | Moves missiles each step, without force. | Your decision | rejected, missiles need physics |
| D2 | [GuidedProjectilePool.gd:119](../../gameplay/weapons/GuidedProjectilePool.gd#L119) `proj.position.y = 0.0` | Moves missiles each step, without force. | Your decision | rejected, missiles need physics |
| D2 | [GuidedProjectilePool.gd:115](../../gameplay/weapons/GuidedProjectilePool.gd#L115) `proj.velocity = new_dir * proj.speed` | Turns a missile without force. | Your decision | rejected, missiles need physics |
| D2 | [GuidedProjectilePool.gd:281](../../gameplay/weapons/GuidedProjectilePool.gd#L281) `proj.velocity = Vector3(velocity.x, 0.0, velocity.z)` | Sets the start speed of a new missile. | Your decision | replaced by the missile spec |
| D3 | [Debris.gd:16](../../gameplay/world/Debris.gd#L16) `position += velocity * delta` | Moves debris each frame, without force. Debris has no physics body. | Your decision | approved |
| E1 | [ProjectileManager.cs:393](../../gameplay/weapons/ProjectileManager.cs#L393) `proj.Position = new Vector3(position.X, 0f, position.Z);` | Sets the start position and speed of a new bullet. | Approve | approved (flat collisions) |
| E1 | [ProjectileManager.cs:396](../../gameplay/weapons/ProjectileManager.cs#L396) `proj.Velocity = new Vector3(velocity.X, 0f, velocity.Z);` | Sets the start position and speed of a new bullet. | Approve | approved (flat collisions) |
| E2 | [GuidedProjectilePool.gd:280](../../gameplay/weapons/GuidedProjectilePool.gd#L280) `proj.position = Vector3(spawn_position.x, 0.0, spawn_position.z)` | Sets the start position of a new missile. | Approve | |
| A7 | [Asteroid.gd:133](../../gameplay/world/Asteroid.gd#L133) `debris.velocity = Vector3(cos(angle), 0.0, sin(angle)) * speed \` | Sets the start speed of new debris. | Approve | approved |
| A7 | [Asteroid.gd:135](../../gameplay/world/Asteroid.gd#L135) `debris.velocity.y = 0.0` | Keeps the debris speed on the Y = 0 plane. | Approve | approved |

## Lines that I excluded

I judged that these lines move no physical object: visuals, cameras, UI, map data and parts placed at build. Reject any line that is wrong.

The scan is a text search. It can miss a line that moves an object by an indirect call.

```
gameplay/ai/AIController.gd:81: _spawn_position = ship.global_position if ship != null else Vector3.ZERO
gameplay/ai/AIController.gd:82: _spawn_position.y = 0.0
gameplay/ai/AIController.gd:311: _spawn_position = Vector3(ship.global_position.x, 0.0, ship.global_position.z)
gameplay/ai/AIController.gd:341: _spawn_position = Vector3(ship.global_position.x, 0.0, ship.global_position.z)
gameplay/camera/GameCamera.gd:271: _galaxy_camera.global_transform = global_transform
gameplay/camera/GameCamera.gd:293: _scene_camera.global_transform = global_transform
gameplay/camera/GameCamera.gd:320: _backdrop_quad.position = Vector3(0.0, 0.0, -z)
gameplay/camera/GameCamera.gd:499: global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0.0, 0.0)),
gameplay/camera/GameCamera.gd:549: global_position = _compute_desired_position()
gameplay/camera/GameCamera.gd:551: global_position.y = _current_height
gameplay/camera/GameCamera.gd:612: _galaxy_container.global_transform.origin += move
gameplay/camera/GameCamera.gd:616: _galaxy_container.global_transform.origin += _map_drag_vel * delta
gameplay/camera/GameCamera.gd:669: t.origin = pivot + rot * (t.origin - pivot)
gameplay/camera/GameCamera.gd:670: t.basis = (rot * t.basis).orthonormalized()
gameplay/camera/GameCamera.gd:671: _galaxy_container.global_transform = t
gameplay/camera/GameCamera.gd:700: _galaxy_container.global_transform.origin.y += _map_dist - dist
gameplay/camera/GameCamera.gd:706: _galaxy_container.global_transform.origin += (global_basis.x * d.x - global_basis.y * d.y) * wpp
gameplay/camera/GameCamera.gd:716: _galaxy_container.global_transform.origin.y += _map_dist - dist
gameplay/camera/GameCamera.gd:787: _galaxy_container.global_transform.origin += _map_focus() - _galaxy_container.get_star_world_position(star)
gameplay/camera/GameCamera.gd:878: rotation_degrees = Vector3(-_tilt(), 0, 0)
gameplay/camera/GameCamera.gd:983: global_position.x += pan_delta.x
gameplay/camera/GameCamera.gd:984: global_position.z += pan_delta.z
gameplay/camera/GameCamera.gd:985: global_position.y = _current_height
gameplay/camera/GameCamera.gd:996: global_position = desired
gameplay/camera/GameCamera.gd:999: global_position = _smooth_follow(desired, delta)
gameplay/camera/GameCamera.gd:1099: global_position = Vector3(_sv_look.x, _current_height, _sv_look.z + _depth_back(_current_height, _tilt()))
gameplay/effects/BeamRenderer.gd:66: global_position = midpoint
gameplay/effects/BeamRenderer.gd:67: look_at(to, Vector3.UP)
gameplay/effects/EffectsService.gd:152: xform.origin = pos
gameplay/effects/EffectsService.gd:184: xform.origin = pos
gameplay/effects/EffectsUtils.gd:41: t.basis = t.basis * Y_TO_Z
gameplay/effects/EffectsUtils.gd:42: t.origin = (from + to) * 0.5
gameplay/effects/EngineStreamer.gd:37: global_transform = Transform3D.IDENTITY
gameplay/effects/EngineStreamer.gd:89: _halo.position = head - _marker.global_basis.z * (_BALANCE.engine_halo_size * 0.25)
gameplay/effects/FoldCharge.gd:137: halo.position.y = -2.0
gameplay/effects/FoldCharge.gd:142: light.position.y = r
gameplay/effects/FoldCharge.gd:145: distort.position.y = 1.0
gameplay/effects/FoldCharge.gd:190: ring.global_position = Vector3(ship.global_position.x, -1.0, ship.global_position.z)
gameplay/effects/LightAtomNode.gd:45: global_transform = global_xform
gameplay/effects/MeshAtomNode.gd:44: t.basis = t.basis * EffectsUtils.Y_TO_Z
gameplay/effects/MeshAtomNode.gd:45: t.basis = t.basis.scaled(Vector3.ONE * _base_scale * _start_scale())
gameplay/effects/MeshAtomNode.gd:46: global_transform = t
gameplay/effects/MeshAtomNode.gd:85: xf.basis = xf.basis.orthonormalized().scaled(Vector3.ONE * s)
gameplay/effects/MeshAtomNode.gd:86: global_transform = xf
gameplay/effects/MeshAtomNode.gd:96: xf.basis = xf.basis.orthonormalized().scaled(Vector3.ONE * s)
gameplay/effects/MeshAtomNode.gd:97: global_transform = xf
gameplay/effects/ParticleAtomNode.gd:46: t.basis = t.basis.scaled(Vector3.ONE * maxf(0.01, scale_mult))
gameplay/effects/ParticleAtomNode.gd:47: global_transform = t
gameplay/effects/WarpEffect.gd:54: _label.position.y -= 80
gameplay/effects/WarpStreakView.gd:129: _cam.position = Vector3(0.0, h, h / tan(pitch))
gameplay/effects/WarpStreakView.gd:130: _cam.look_at(Vector3.ZERO, Vector3.UP)
gameplay/effects/WarpStreakView.gd:133: _cam.transform = _shown_pose
gameplay/effects/WarpStreakView.gd:169: _lights[i].basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.999 else Vector3.FORWARD)
gameplay/effects/WarpStreakView.gd:195: _cam.transform = Transform3D(_shown_pose.basis.slerp(_frame_pose.basis, k),
gameplay/effects/WarpStreakView.gd:215: _sky_quad.position = Vector3(0.0, 0.0, -z)
gameplay/effects/WarpStreakView.gd:252: n.position = frame * (s[1] as Vector3)
gameplay/effects/WarpStreakView.gd:253: n.rotation = Vector3(0.0, _yaw, 0.0)
gameplay/entities/ShipFactory.gd:349: (part as Node3D).position = placed[category]
gameplay/entities/ShipFactory.gd:788: marker.transform = xform
gameplay/weapons/GuidedProjectilePool.gd:211: explosion_position.y = 0.0
gameplay/weapons/GuidedProjectilePool.gd:228: query.transform = Transform3D(Basis.IDENTITY, explosion_position)
gameplay/weapons/HardpointComponent.gd:160: _weapon_model.basis = Basis(up, yaw) * _model_rest
gameplay/weapons/TurretComponent.gd:66: turret.basis = Basis(up, y) * _rest
gameplay/world/AncientFold.gd:45: mi.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(_TILT_DEG)) * Basis(Vector3.UP, yaw), _ends.back()[0])
gameplay/world/AncientGateOrb.gd:66: _torus.rotation.x = PI * 0.5
gameplay/world/AncientGateOrb.gd:81: mi.rotation.x = PI * 0.5
gameplay/world/AncientGateOrb.gd:211: _facing.rotation = Vector3(-deg_to_rad(_cfg.view_tilt_deg), _yaw, 0.0)
gameplay/world/AsteroidField.gd:171: mi.position = _home(r)
gameplay/world/AsteroidField.gd:172: mi.rotation.y = float(r["yaw"])
gameplay/world/HazardFeel.gd:131: fog.global_position = Vector3(f.center.x, 0.0, f.center.z)
gameplay/world/HazardFeel.gd:298: pl.global_position = pos
gameplay/world/LocationBackdrop.gd:42: light.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.999 else Vector3.FORWARD)
gameplay/world/LocationBackdrop.gd:183: mi.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), dir * dist)
gameplay/world/LocationBackdrop.gd:291: (l[0] as Node3D).global_transform = Transform3D(sky_basis(cb, float(l[2])), cp * (1.0 - float(l[1])))
gameplay/world/LocationBackdrop.gd:304: root.global_position = Vector3(cp.x + lag.x * h, cp.y, cp.z + lag.y * h)
gameplay/world/LocationDirectory.gd:85: d.system_position = SystemLayout.push_out(d.system_position, zones)
gameplay/world/Mine.gd:79: _spot.position = Vector3(0.0, radius, 0.0)
gameplay/world/Planet.gd:80: _mesh_instance.position = Vector3.ZERO
gameplay/world/Planet.gd:229: _atmo_instance.position = Vector3.ZERO
gameplay/world/Planet.gd:261: _mesh_instance.rotation.y = _spin_angle
gameplay/world/SiteBody.gd:212: _mesh.rotation.x = PI * 0.5
gameplay/world/SiteBody.gd:213: c.rotation.x = PI * 0.5
gameplay/world/SiteBody.gd:232: _label.position.y = float(look.get("label_height_m", 0.0))
gameplay/world/SiteBody.gd:256: _gate_ring.rotation.x = PI * 0.5
gameplay/world/SiteBody.gd:269: _gate_ring.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
gameplay/world/SiteKit.gd:117: mi.transform = x * (m[1] as Transform3D)
gameplay/world/SolarSystemGenerator.gd:513: d.system_position = Vector3(map_pos.x, 0.0, map_pos.z)
gameplay/world/SpatialRift.gd:29: tear.rotation_degrees.x = -LEAN_DEG
gameplay/world/SpatialRift.gd:45: global_rotation = Vector3.ZERO
gameplay/world/Station.gd:253: (s["node"] as Node3D).basis = (s["base"] as Basis) * Basis(s["axis"], float(s["rate"]) * t)
gameplay/world/Station.gd:283: node.transform = xform
gameplay/world/Station.gd:308: cs.transform = xform * (h["xform"] as Transform3D)
gameplay/world/StationBuilderModel.gd:119: rotation = last_ghost["rotation"]
gameplay/world/StationBuilderModel.gd:137: rotation = (int(last_ghost.get("rotation", rotation)) + 1) % 4
gameplay/world/SystemSky.gd:135: mi.position = SystemLayout.star_pos(s) + Vector3.DOWN * r * _cfg.star_depth
gameplay/world/SystemSky.gd:146: planet.position = b.pos
gameplay/world/SystemSky.gd:232: _model.position = -_eye
gameplay/world/SystemSky.gd:233: _cam.global_transform = Transform3D(b, Vector3.ZERO)
gameplay/world/SystemSky.gd:239: _nebula.global_transform = Transform3D(
gameplay/world/SystemSky.gd:242: s.global_basis = b
core/starfield/StarField.gd:67: record.galaxy_position = Vector3(float(manifest_pos[0]), float(manifest_pos[1]), float(manifest_pos[2])) \
core/starfield/StarField.gd:167: record.galaxy_position = _sample_galaxy_position(rng, zp)
core/starfield/StarField.gd:190: vol.galaxy_position = _sample_nebula_position(neb_rng, galaxy_radius)
core/starfield/StarField.gd:227: best.galaxy_position = pos
ui/StationBuilder.gd:158: _cam.position = Vector3(centre.x, UITokens.BUILDER_CAM_HEIGHT, centre.z)
ui/StationBuilder.gd:255: node.transform = Station.module_xform_at(def, m["cell"], m["rotation"], unit)
ui/StationBuilder.gd:316: mi.position = Vector3(cell.x + 0.5 + dir.x * 0.5, 0.0, cell.z + 0.5 + dir.z * 0.5) * _cfg.grid_unit
ui/StationBuilder.gd:375: _ghost.transform = Station.module_xform_at(def, g["cell"], g["rotation"], _cfg.grid_unit)
ui/StationBuilder.gd:383: _tip_panel.position = Vector2(clampf(pos.x, 0.0, maxf(room.x, 0.0)), clampf(pos.y, 0.0, maxf(room.y, 0.0)))
ui/StationBuilder.gd:460: _cam.position += before - after
ui/StationBuilder.gd:468: _cam.position += _pan_anchor - now
ui/StationBuilder.gd:577: sun.rotation_degrees = UITokens.BUILDER_SUN_ROT_DEG
ui/StationBuilder.gd:589: _cam.position = Vector3(0.0, UITokens.BUILDER_CAM_HEIGHT, 0.0)
ui/StationBuilder.gd:590: _cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
ui/StationBuilder.gd:606: _grid.position = Vector3(0.0, UITokens.BUILDER_GRID_Y, 0.0)
ui/StationBuilder.gd:619: _ov_top_left.position = Vector2(UITokens.SPACE_LG, UITokens.SPACE_MD)
ui/debug/PerformanceOverlay.gd:10: label.position = Vector2(10, 10)
ui/galactic_map/GalaxyContainer.gd:108: global_transform = _pilot_lock_transform()
ui/galactic_map/GalaxyContainer.gd:349: node.position = _scaled_pos(star)
ui/galactic_map/GalaxyContainer.gd:473: global_transform = Transform3D(Basis.IDENTITY,
ui/galactic_map/GalaxyContainer.gd:496: global_transform = _pilot_lock_transform()
ui/galactic_map/GalaxyContainer.gd:544: _system_tilt_basis = Basis.IDENTITY
ui/galactic_map/GalaxyContainer.gd:546: _system_tilt_basis = GalaxyContainer.compute_tilt_basis(sf.current_system.id, system_tilt_max_degrees)
ui/galactic_map/GalaxyContainer.gd:580: _route.transform = Transform3D(Basis(b.x * w, b.y * w, b.z * z.length()), mid)
ui/local_map/LocalMapView.gd:376: _buttons.position = at.clamp(Vector2.ZERO, (size - _buttons.size).max(Vector2.ZERO))
ui/station/ShipPreview.gd:35: _camera.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.UP * CAMERA_HEIGHT)
ui/station/ShipPreview.gd:39: light.basis = Basis.from_euler(Vector3(-0.9, yaw, 0.0))
ui/station/ShipPreview.gd:87: _camera.transform.origin = Vector3(centre.x, CAMERA_HEIGHT, centre.z)
ui/station/StationScreen.gd:459: _hover_label.position = _column.get_global_mouse_position() + UITokens.STATION_HOVER_OFFSET
ui/tactical/ContextMenu.gd:105: position = Vector2i(int(screen_pos.x), int(screen_pos.y))
```

## F1: hideout asteroid placement (user approved 2026-12-27)

`gameplay/world/StationRock.gd` places the rock, struts, plates and collision once, when the station is built. Nothing moves afterwards.

## F2: hollow asteroid rock and gate (user approved 2026-12-27)

`HollowRock.gd` places the rock picture once at build. `HollowGate.gd` places the static gate body once and slides the door pictures. No physical object moves.

## L: missile bodies (2026-12-29, approved by the user)

`Missile.gd` replaces the five rejected lines of `GuidedProjectilePool.gd` (D2, E2). After launch only force and torque move a missile. These two lines set the start state. Both are in `test/motion_lines.txt`.

| ID | Line | What it does | Recommendation | Decision |
|---|---|---|---|---|
| L1 | `gameplay/weapons/Missile.gd` `transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(from.x, 0.0, from.z))` | Puts a new missile at the muzzle. | Approve | approved |
| L2 | `gameplay/weapons/Missile.gd` `linear_velocity = Vector3(ship_velocity.x, 0.0, ship_velocity.z)` | Gives a new missile the speed of its ship. | Approve | approved |
