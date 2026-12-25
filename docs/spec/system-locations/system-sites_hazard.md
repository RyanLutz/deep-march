# Hazard Sites
*Tier 3 — Starter spec for the sites system. Status: fleshed out 2026-12-17 (user interview). Build 4 built 2026-12-17: mines, radiation zone, gas cloud, site table entries. Ion storm not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/location-contents.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Sites that hurt or hinder: minefield, radiation or ion storm zone. Category `hazard`. Natural (ignore local population); the storm overlaps the nebula idea.

## Decided

- A minefield is a field of mines that explode near a ship. Pirate hideouts use it as a defense. Damage goes through the damage system (`system-weapons`).
- A radiation or ion storm zone affects sensors and shields inside its area. It overlaps the system nebula foreground (`system-nebula.md` §9, a thick cloud that affects detection radius). Settle which owns it before building.

## Decisions (user, 2026-12-17)

First hazard set, each acting through existing systems:

| Hazard | Effect |
|---|---|
| Minefield | Small bodies that explode when a ship comes close. Damage goes through the damage system. Used by pirate hideouts and some wreck fields. A scan shows the mines |
| Ion storm | **An event inside a nebula cloud**, not a site (user). While it lasts, in the storm area, it cuts sensor range and weakens shield recharge. See `docs/ideas/system-events.md` and `system-nebula.md` |
| Radiation zone | Slow hull damage over time inside the zone, so a ship does not linger |
| Gas or plasma cloud | Drag that slows a ship inside it, by a noise density map (see "Gas cloud: density from noise, fog volume, wind"). Near gas giants, where gas pockets live |

### Mines (user, 2026-12-17)

- A mine sits still and has a **trigger radius**. It explodes when a ship comes within that radius. Damage and blast radius are data.
- Mines are hidden from the eye at long range and from the map. A **scan** shows them.
- Shooting a mine sets it off early, so a patient player can clear a field from a distance.
- Hideouts get dense fields near their station.
- Exploded mines are not replaced at once. The field refills by tick catch-up like an asteroid cluster (`system-sites_natural.md` §4).

The nebula itself is not a hazard site. The nebula spec owns the thick foreground cloud (`system-nebula.md` §7, "later"); the nebula spec is a draft with open points (§9) and must be settled with the events idea (todo).

### Where hazards appear (user, 2026-12-17)

| Hazard | Where |
|---|---|
| Minefield | Pirate hideouts, wreck fields, a few belts: places where something is worth protecting |
| Radiation zone | Near neutron stars and blue giants, in some spatial rifts, near a reactor wreck |
| Gas or plasma cloud | Locations around gas giants, where gas pockets live |
| Ion storm | An event inside nebula clouds. Only in systems with a nebula strength above 0; a stronger nebula gets more |

Each hazard (except the ion storm) is a site in the site tables of the location kinds, so counts are data set by the same modifiers as other sites (star type, nebula strength, belt density). Natural locations away from people get more; populated locations get almost none. A hazard acts on every ship in its area, AI ships included.

## Built so far

Build 4 (2026-12-17). All values are placeholders in `.tres`.

- **Damage path.** New instance bus signal `hazard_damage(target, amount, bypass_shields, source)` (server, `[I]`). `DamageResolver` is its only listener: shield first (unless `bypass_shields`), then hull, then `ship_damaged` and `ship_destroyed`, as for a weapon hit. Mines and zones never call `apply_damage` on a ship.
- **Mines.** Site `minefield` has `params.entity` with `mine` {`trigger_radius_m` 100, `blast_radius_m` 120, `damage` 70, `visible_range_m` 600, `effect`} and `hidden_until_scanned`. It is a `site_objects` entry (12 bodies in radius 700) built as `Mine` (`gameplay/world/Mine.gd`, a still `SiteBody`; `LocationSpawner.spawn_asteroid` picks it when `look.mine` exists). Each physics tick a mine checks the ships of its instance; a ship inside the trigger radius, or any damage to the mine (a shot: `projectile_impact` on it), detonates it: every ship within the blast radius gets `hazard_damage`, then `explosion_triggered`, `effect_requested` and the mine is freed. A client replica is only a picture. The mesh is not drawn past `visible_range_m`. The local map shows a mine only when the player knows its site (`LocalMapView.tier_of`), and only a scan discovers a minefield (Build 10).
- **Refill.** The minefield has `repopulates`, `population_max`, `repop_per_tick` and `repop_flat` (richness 1: a hideout in a system with no belt still refills). Same store and `catch_up_sites` as asteroid clusters (`system-sites_natural.md` §4).
- **Zones.** `radiation_zone` and `gas_cloud` have `params.zone` {`kind`, `radius_m`, ...}. `LocationSpawner.hazard_zones_of` makes one `hazard_zone` entry per site; `run` builds `HazardZone` (`gameplay/world/HazardZone.gd`, server only, a plain `center`). Radiation: every `interval_sec` each ship inside gets `dps x interval_sec` hull damage (`bypass_shields`). Gas cloud (`kind` "drag"): the zone writes `Ship.ambient_drag` (1/s) each tick; `Ship._apply_ambient_drag` turns it into `apply_central_force(-v x drag x mass)` and resets it (the same pattern as `alignment_drag_current`; no velocity write). Both act on every ship, AI included.
- **Site tables.** Hazard weights are `own_stream` (no existing site moves), `max_per_location` 1: `minefield` in `deep_space` (0.02, x15 with a graveyard, x8 with a derelict ship) and `belt` (0.1, same modifiers) next to the hideout entry; `radiation_zone` in `deep_space`, `belt` (0.5), `planet_orbit`, `moon_orbit` (0.3) when the star is `neutron_star` or `blue_giant`, and in `spatial_rift` (0.4, any star); `gas_cloud` in `planet_orbit` (0.6) when the planet is a `gas_giant`. `SiteCondition` got `value` (text match) and the stats `star_type` and `planet_type` (`SiteGenerator` adds `planet_type` to the stats of a planet location). Own-stream sites now join `picked`, so a later own-stream weight can use `has_site`.
- **Test.** `test/HazardCheck.tscn`.

Build 5 (2026-12-18), the three looks of this file:

- **Shared.** `ZoneField` (`gameplay/world/ZoneField.gd`, pure): `intensity(p)` along the falloff samples, `density(p)` = noise x envelope, `in_warning(p)`. The server (`HazardZone`) and the client (`HazardFeel`) build it from the same dictionary, so both give the same value at a point. Instance signal `hazard_zone_changed(zone, active)` is mirrored (added to `InstanceRelay.MIRRORED`); `SnapshotServer.on_peer_moved` also sends the zones of the instance to the peer that enters it. The falloff Curve travels as 33 samples. Client system `HazardFeel` (a node in `Main.tscn`, removes itself on a headless run): the camera gets an `Environment` copy (`base_environment`) only while a zone acts on the view; dust goes through `GameEventBus.hazard_dust_changed` to the dust layers of `LocationBackdrop` (new uniforms `drift`, `density`, `twinkle`, `twinkle_speed` in `backdrop_debris.gdshader`); metric `HazardFeel.update`.
- **Radiation.** Damage per tick is `dps x intensity x interval_sec`. Geiger: `AudioStreamPlayer` with an `AudioStreamRandomizer`, Poisson clicks by `rate_min`..`rate_max` (warning band: `rate_min`). Samples are made by `tools/make_hazard_samples.gd` (`assets/audio/hazard/`). No pulse, no drawn cloud.
- **Gas cloud.** `drag = drag_max x density` per ship (`drag` renamed `drag_max`). `FogVolume` per zone with `gas_fog.gdshader` and a `NoiseTexture2D` of the same noise (`normalize` off); volumetric fog on in the camera copy only inside the zone or its warning band and only below `look.fog_max_height`; teal ambient; dust drift; wind loop (`gas_wind_loop.wav`, volume by density, pitch by speed). No bus layout exists, so the wind plays on the Master bus; a `GasWind` bus comes with the first bus layout.
- **Mine.** Body (sphere and six spikes from primitives) and spot are shared meshes and materials; per-mine instance values `blink_phase`, `blink_period`, `blink_flash`, `blink_level`, `spot_color` (`mine_spot.gdshader`). A 0.2 s timer per mine refreshes level, period, the spot range and the ring (no per-frame script); a second timer per mine times the click to the flash. `GameEventBus.mine_clicked` -> `HazardFeel` pool of 6 `AudioStreamPlayer3D` (attenuation off: the camera is far above, the range is `click_range_m` from the ship). Trigger ring (`mine_ring.gdshader`, additive, flat) only after the scan (`PlayerState.knows_site`). Mines draw and play nothing on a dedicated server.
- **Tests.** `HazardCheck` (all build checks of the three sections), windowed `HazardFeelLiveTest`, `GasFogTest`, `MineLiveTest`.

**Fog test result (2026-12-18, Apple GPU, 1280x720).** GPU time per frame without / with fog: 2.03 / 2.71 ms at camera height 50, 1.96 / 2.59 ms at 500, 1.86 / 2.47 ms at 80000 (about +0.6 ms, far inside the 16.7 ms budget; the wall frame time was capped at 8.33 ms by the display). Look: good at 50 to 500 m (the pilot range): thick patch hazes the ship, thin patch leaves it clear. At 1500 m the patches are a few coarse soft blobs. From 3000 m up the fog is not visible at all (the thin volume falls between the fog slices of the froxel buffer; a thicker volume at height did not help). So the FogVolume fails the "coarse or wrong at high zoom" criterion for tactical zoom. Interim: `fog_max_height` (2000 m) turns the fog off above it; ambient shift, dust and wind still work. Fallback (GPUParticles3D sprites and the per-ship `haze` instance value) is not built: the ship part needs a shader with an instance value on every hull material, which is not small. Decision pending (record in `docs/decisions_log.md`).

Scan reveal built (Build 10, `system-discovery.md`): approach never discovers a site with `hidden_until_scanned`; only a scan does, and then the local map shows its mines. Not built: the map marker of a zone (a zone has no mesh), the nebula strength modifier (`nebula_strength` is still 0), the reactor wreck source of radiation (no such site yet), sparing a faction's own ships from its mines, the ion storm.


A minefield is a ring of small bodies that deal damage on contact. A storm zone is a circle with a visual tint and a sensor range penalty.

## Radiation zone: intensity, look and sound (user, 2026-12-18)

Status: built 2026-12-18 (damage by intensity, `hazard_zone_changed`, `HazardFeel`: camera environment copy, dust, Geiger). Replaces the flat damage rate and the "zone look" open point for the radiation zone. The gas cloud and the mine look are settled in later sections.

**Intensity.** A zone is a centre point and `radius_m`. There is no object at the centre; a later source (reactor wreck, star) sits at the centre point. `intensity(d)` for a point at distance `d` from the centre:
- 0 outside `radius_m`.
- 1 at the centre, falling to 0 at the edge along the zone's `falloff` (a Godot `Curve`, x = 1 - d / radius_m, y = intensity; set in the site `.tres`, shaped in the inspector).
- Damage (server): each `interval_sec` a ship gets `dps x intensity x interval_sec` hull damage, `bypass_shields` as before. `dps` is now the value at the centre.
- Warning band (client only): between `radius_m` and `radius_m x warn_factor` the sound plays at a low fixed rate. Damage there is 0.

**Look: no drawn cloud.** The zone has no disc, no haze and no mesh. What the player sees is a change of the light and the dust, both driven by `intensity` at the camera:
- Camera environment. The game camera carries a copy of the base environment (`Camera3D.environment` overrides the `WorldEnvironment`). Inside a zone the copy blends toward the zone's `look`: ambient colour (yellow-green), colour correction (yellow-green tint), glow intensity and bloom up a little. Outside, the copy equals the base. The blend follows `intensity` with a short smoothing time so there is no jump at the edge.
- Dust. The existing dust layer (`asteroid_field` with `emission`, `LocationBackdrop`) gets uniforms in `backdrop_debris.gdshader`: `drift` (direction and speed), `density` (share of specks shown; the rest scale to 0), `twinkle` (each speck fades in and out on its own cycle). The zone also sets the existing `emission`, `tumble_speed`, `glint_power` and `pixel_size`. No second layer. Values per `intensity` come from the zone `look` (start and end value of each). The dust is drawn in the backdrop pass (visual layer 2), so the camera environment does not reach it: the zone sets its colour and brightness directly. Whether the glow and tint reach the dust is checked in the editor; if not, the same environment goes on the scene camera.
- No pulse. No visual effect follows the damage tick.

**Sound: Geiger counter.** Client only. One `AudioStreamPlayer` and a short click sample (`assets/audio/hazard/geiger_click.wav`, made by a script). Each frame a click plays with chance `rate x dt`; `rate` goes from `rate_min` (warning band) to `rate_max` (centre) with `intensity`. Pitch and volume vary a little per click (`AudioStreamRandomizer`). It works without a scan: the Geiger counter is an instrument. A scan adds the exact edge on the map (`system-discovery.md`), nothing else.

**Data (`params.zone` in the site `.tres`, nothing in code).** `dps`, `interval_sec`, `radius_m`, `falloff` (Curve), `warn_factor`, and `look`: `ambient_color`, `tint`, `glow_boost`, dust start and end values (`emission`, `drift_speed`, `density`, `twinkle`, `tumble_speed`, `pixel_size`), `rate_min`, `rate_max`, `smooth_sec`.

**Client data.** The zone lives on the server (`HazardZone`). The client needs centre, `radius_m` and `look` of each zone of the shown location. One instance bus signal `hazard_zone_changed` (server, mirrored to the client) carries them when an instance builds and when a zone is added or freed. Add it to `SIGNAL_CATALOG.md` when built. The dedicated server draws and plays nothing. The camera blend, dust and sound are a client system `HazardFeel` (it also does the gas cloud and the mine click) that reads the mirrored zones and the shown ship's position.

**Several zones.** Intensity at the camera is the maximum over the zones that reach it, not the sum.

**Saved state.** None. Zones come from generation; intensity is computed each frame.

**Build checks.** `HazardCheck` gains: intensity 1 at the centre, 0 at and beyond the edge, monotone along the curve; damage per tick scales with it; no damage in the warning band. A windowed check records the camera blend and the Geiger rate at 3 distances.

## Gas cloud: density from noise, fog volume, wind (user, 2026-12-18)

Status: built 2026-12-18 except that the FogVolume fails the fallback criteria at high camera height (see "Fog test result" below). Replaces the flat `drag` of the gas cloud. Shares the client system `HazardFeel` (camera blend, dust, sound) and the mirrored zone signal with the radiation zone (previous section).

**Density.** `density(p)` at world point `p` (XZ) is in 0..1:
- 0 outside `radius_m`.
- Inside: `noise(p) x envelope`. `noise` is one `FastNoiseLite` (type, frequency, octaves, `seed`) from the zone data, remapped to 0..1 and shaped by a `contrast` value so there are clear pockets. `envelope` is the radial fall from the centre point to the edge along the zone's `falloff` Curve, as for radiation, so the cloud has no hard edge.
- Static: no drift in this version. A drifting noise would need the server and client to share one clock; add it later with the server tick as that clock.
- Server and client use the same `FastNoiseLite` settings, so what the player sees is what the ship feels.

**Drag (server).** Each tick every ship in the zone gets `ambient_drag = drag_max x density(ship position)` (1/s), applied as a force as today (`Ship._apply_ambient_drag`; no velocity write). With several zones the largest value counts. `drag` in the `.tres` is renamed `drag_max`.

**Look: drawn cloud, first try `FogVolume`.**
- One `FogVolume` per zone in the instance's world. Its material is a fog shader that reads a `NoiseTexture2D` made from the zone's `FastNoiseLite` settings and multiplies the radial envelope. The ships are inside the volume, so the fog hazes them where the density is high and leaves them clear where it is low. This is the haze on the ship.
- The fog colour, density scale and `volumetric_fog_length` come from the zone `look`. Volumetric fog is switched on only in the camera's environment copy (`RadiationFeel` and `GasFeel` share one copy), and only while the camera is inside a zone or inside its warning band. Outside, it is off and costs nothing.
- Light: the camera environment copy also blends a subtle teal ambient shift by density. No glow boost (calm, not danger).
- The texture has 8 bits per value, so it matches the server's noise very closely, not exactly. This is accepted for haze.
- **Test before commit.** A windowed check measures frame time with and without the fog at the lowest, middle and highest camera height, and records a picture of the player's ship in a thick and a thin patch. **Fallback if it fails** (frame cost above the budget in `PerformanceMonitor`, or the look is coarse or wrong at high zoom): large soft slow `GPUParticles3D` sprites for the cloud, and a per-ship shader instance value `haze` (set only for ships inside the zone, from the density at the ship) for the haze on the hull. Settle which one stays, then record it in `docs/decisions_log.md`.

**Dust.** Same uniforms as the radiation zone. The specks slow down and drift in one direction with the gas: `drift` and `density` follow the density at the camera. Colour teal, low glint.

**Sound: wind.** Client only. One `AudioStreamPlayer` on a new bus `GasWind`, one looped wind noise sample (`assets/audio/hazard/gas_wind_loop.wav`, made by a script). `volume_db` follows the density at the shown ship. `pitch_scale` follows the ship's speed. In a thin patch it is quiet; in a thick patch it is loud, so the sound also shows where the thick parts are. A low-pass filter on the bus is a later option. It works without a scan.

**Kind "time"** (collapsed ancient gate, `system-sites_ancient_gate.md` §6.4): the same drag, plus `shot_slow` (0 to 1) that slows shots and missiles; no fog and no wind.

**Data (`params.zone`).** `kind` "drag", `radius_m`, `drag_max`, `falloff` (Curve), `noise` {`seed`, `frequency`, `octaves`, `contrast`}, `warn_factor`, and `look`: `fog_color`, `fog_density`, `fog_length`, `ambient_color`, dust values, `wind_volume_min`, `wind_volume_max`, `wind_pitch_min`, `wind_pitch_max`, `smooth_sec`.

**Client data.** The mirrored zone signal also carries `noise` and `falloff`.

**Saved state.** None.

**Build checks.** `HazardCheck` gains: density is 0 outside, equal on server and client for the same point, drag scales with density, and two ships at one point get the same drag. The fog test above.

## Mine: look, blink and sound (user, 2026-12-18)

Status: built 2026-12-18. The mine behaviour (trigger, blast, hidden until scanned, refill) is unchanged.

**Body.** A small dark sphere with short spikes, built in Godot from primitive meshes (one shared mesh and material for all mines). Lit by the star only. One small red emissive spot on the top, so the top-down camera sees it. No `OmniLight3D` on a mine (a field has 12 or more): the camera bloom gives the glow. The faction tint of the entity (`tint`) colours the spot, so a pirate field is red.

**Blink: subtle.** The blink must not make a field easy to see from far. Rules:
- A short flash, not a steady glow: `flash_sec` (about 0.1 s) every `period_sec` (about 4 s), each mine with its own random phase and a small jitter, so a field never blinks as one.
- Dim at long range, brighter near. Brightness goes from `brightness_far` (below the glow threshold, so no bloom) to `brightness_near` (above it) as the ship comes from `visible_range_m` to `near_m`. Near `near_m` the period shortens to `near_period_sec`: the blink speeds up as a ship comes close.
- The spot is small. At the camera heights the player uses, a far mine is one faint point that shows only for a moment.
- Every value is data. The first values are a guess; the user tunes them in play.
- A shader instance value drives it (`blink_phase`, `blink_level`). No script runs per mine per frame beyond the visibility range.

**Visibility.** The body and spot are not drawn past `visible_range_m` (as built). After a scan of the field, the spots show at any range as faint points (the scan state is the client's knowledge of the site; same source as the local map).

**Trigger ring (scan only).** After a scan, a thin flat ring at `trigger_radius_m` on the play plane around each mine. A small ring mesh and an unshaded additive shader (a `Decal` does not suit: nothing lies under the ships to receive it). Hidden before the scan. Faint, so a field of rings does not wash out the screen.

**Explosion.** The existing `effect` entry (`explosion_small`) and existing effect atoms. No new explosion system.

**Sound.** No warning sound, and none on a mine the player has not scanned except a small mechanical click on each flash. The click is heard only within `click_range_m` (about 250 m) and is quiet. One click sample (`assets/audio/hazard/mine_click.wav`, made by a script), one `AudioStreamPlayer3D` per click as needed from a small pool, pitch and volume varied a little (`AudioStreamRandomizer`). Client only.

**Data (`params.entity.mine`).** The existing keys plus `blink` {`period_sec`, `jitter`, `flash_sec`, `brightness_far`, `brightness_near`, `near_m`, `near_period_sec`}, `click_range_m`, `ring_color`.

**Saved state.** None (the scan knowledge is saved by the discovery system, `system-discovery.md`).

**Build checks.** `HazardCheck` gains: the blink phases of a field differ; the spot is below the glow threshold at `visible_range_m` and above it at `near_m` (computed from the data); the click sound plays only inside `click_range_m`; the ring exists only after the scan.

## Not built yet

1. Map marker of a zone; the nebula strength modifier; the reactor wreck source.
2. Gas cloud look from high up (fog fallback, see "Fog test result"); a `GasWind` audio bus (needs a bus layout).
3. The ion storm: with the events system and the nebula foreground.

## Open

- Values: all look, blink and sound values are first guesses, tuned in play (trigger and blast radius, damage, drag and hull damage rates, counts per kind).
- Gas fog above 2000 m: keep it off, or build the fallback (sprites and per-ship haze). Settle and record in `docs/decisions_log.md`.
- Whether the radiation glow and tint should reach the dust and the backdrop: the tint does reach the nebula (seen in a picture); the dust is set directly.
- The mine flash time in the shader (`TIME`) and the click timer (engine ticks) are not locked together; a drift of a few tens of ms is possible.
- Overlap with the nebula foreground and who owns the storm effect (`system-nebula.md` §7, §9).
- Whether a hazard can be seen before a scan, other than mines.
