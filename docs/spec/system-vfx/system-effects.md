# Effects System
*Tier 2 — System Spec. No code. No internal variable names.*

*Supersedes `system-combat_vfx.md` (archived in `docs/spec/.archive/`). The combat VFX behaviors (muzzle flashes, beams,
impacts, shield ripples, explosions) become composite effects authored within this
system rather than a separate subsystem.*

---

## 1. Overview

A general, data-driven effects system. Every visual effect in the game — engine burns,
weapon fire, impacts, explosions, warp fields, ambient world flickers — is built by
**compositing atoms**: small, typed, reusable building blocks arranged in time and space.

The system rests on a clean separation of three concerns, each owned by the tool best
suited to it:

- **Appearance** is authored in Godot's native **VisualShader editor**. Noise,
  gradients, masks, and color operations are wired together there and saved as
  `ShaderMaterial` resources. This system does not reinvent shader authoring.
- **Structure** is defined by **atom Resources** — typed primitives (`ParticleAtom`,
  `MeshAtom`, `LightAtom`, `DecalAtom`) that reference a `ShaderMaterial` and carry the
  structural parameters the runtime needs: lifetime, max copies, sustained vs. one-shot.
- **Composition** is owned by this system's **compositor** — an effect is an ordered
  collection of atom instances, each with a delay, duration, and scale. The compositor
  is atom-type-agnostic: it fires whatever atoms an effect lists, in sequence or in
  parallel, without knowing or caring what kind they are.

This system owns **world-space effects only** — anything that exists at a position in
the game world. **Screen-space effects** (camera shake, chromatic aberration, vignette
flash, FOV pulse) are a separate concern owned by `CameraEffects` in the camera system.
The two communicate only through `GameEventBus`: a warp jump emits one signal;
`EffectsService` spawns the warp field at the ship's position while `CameraEffects`
independently pulses the FOV.

**Design Goals:**
- One pattern for authoring every effect in the game — learn it once, apply it everywhere
- New atom *types* are added only when a genuinely new structural behavior is needed;
  the atom *library* stays lean because appearance lives in VisualShader, not in atoms
- Effects are composed visually in a dedicated in-editor tool, not hand-written
- Adding or changing an effect requires no code — only new Resources and new content folders
- The compositor never changes when a new atom type is introduced
- Y = 0 is enforced on all world-space effect spawns
- All tunable values are Inspector-editable without touching a script

---

## 2. Architecture

```
GameEventBus
    ├── effect_requested ───────────────────────────► EffectsService.gd
    ├── projectile_hit ─────────────────────────────► EffectsService.gd
    ├── shield_hit ─────────────────────────────────► EffectsService.gd → ShieldEffectPlayer
    ├── ship_destroyed ─────────────────────────────► EffectsService.gd
    └── warp_state_changed ─────────────────────────► EffectsService.gd (world-space warp field)
                                                       └─► CameraEffects.gd (screen-space; separate system)

WeaponComponent.gd (fires)
    ├── → MuzzleFlashPlayer.play()        (direct call — same node tree)
    └── → BeamRenderer.update(from, to)   (direct call — same node tree)

ThrusterComponent.gd (throttle changes)
    └── → EnginePlumePlayer.set_intensity()  (direct call — same node tree)

Ship (RigidBody3D)
    └── ShipVisual (Node3D)
            ├── [hull part MeshInstance3D]
            │       ├── EngineEmpty_{id} (Node3D)
            │       │       └── EnginePlumePlayer.gd     ◄ local; no bus; sustained
            │       └── HardpointEmpty_{part}_{id}_{size} (Node3D)
            │               └── WeaponModel (MeshInstance3D)
            │                       ├── Muzzle (Marker3D)
            │                       ├── MuzzleFlashPlayer.gd   ◄ local; no bus
            │                       └── BeamRenderer.gd        ◄ local; no bus
            └── ShieldMesh (MeshInstance3D)
                    └── ShieldEffectPlayer.gd                  ◄ resolved by EffectsService

EffectsService.gd (autoload)
    ├── Compositor                ← fires composite effects; atom-type-agnostic
    └── EffectPool.gd             ← one pool per atom with max copies; `finished` gives a node back
```

`EffectsService` subscribes to `GameEventBus` signals at `_ready()`. It holds no
references to ships or weapons — it receives world-space positions and resolves effect
Resources from `ContentRegistry`, then drives the compositor to fire them.

Local, per-frame, node-attached effects (muzzle flashes, beams, engine plumes) are
called directly by their owning component because they are siblings in the same scene
subtree. Routing those through the bus would add indirection at high call frequency.

---

## 3. The Atom Model

### What an atom is (user, 2026-12-30)

An atom is **one visual thing with one job**: one Godot node (particles, mesh, light, decal, distortion), or one drawn shape of a
projectile (body, streak). It is reusable.
It knows nothing about weapons or about other atoms. If you need "and" to describe it, it is a composite.

| Level | Owns |
|---|---|
| Atom | Look and motion of one thing |
| Composite | Which atoms, their delay, position and overrides |
| Projectile slot | Which composite, its colour and size |

**API, the same for every kind** (the runtime node):

| Member | Meaning |
|---|---|
| `setup(data)` | One time, when the node is made for the pool. Builds node and materials. |
| `play(position, direction, overrides)` | Starts it. `overrides` is the joined set of values (§4 Overrides) with `scale`. |
| `stop()` | Stops emitting. The tail fades. |
| `finished` | Signal. Gives the node back to its pool. |

`is_alive()` and `is_sustained()` only read the state.

**Every atom with a node has:** colour, colour over life, lifetime, start size, end size, size over life, one-shot or sustained, max
copies. Each kind adds only its own fields.

**What can be a member of an atom (user, 2026-12-30).** A value is a member only if all of these are true:

1. It changes what you see.
2. It belongs to this one thing, not to the arrangement of things.
3. A real effect needs it.
4. It works for that kind. Nothing is silently ignored.
5. It is a simple value with a real unit: number, colour, on/off, pick list, curve, gradient, direction, or a ready file
   (material, mesh, texture).

| Not a member | Its place |
|---|---|
| Delay, offset, layer scale, stop time, attractor | Composite layer |
| Which effect a weapon uses; the colour and size of the weapon | Projectile slot |
| Damage, force, hit logic | Gameplay |
| Weapon, faction or ship names | Composite and slot names only |
| Engine tuning (`fixed_fps`, `visibility_aabb`, draw passes) | Code |

`max_copies` is the size of the pool, not a look. It is on the atom only and can never be overridden.

**Where a value is set (user, 2026-12-30).** Set each value as low as possible. Override it only if this use differs.

| Level | Holds |
|---|---|
| Atom | The normal value |
| Composite layer | What differs for this effect |
| Slot | What differs for this weapon: colour and size only |

**Principles**

1. Artist words, not engine names (speed, spread).
2. Expose what is used. Add a Godot setting when an effect needs it.
3. Every field works. None is silently ignored.
4. Real units: metres, seconds, degrees. One forward direction: local -Z. `direction` of `play()` is that way.
5. Visual only: never damage, force or game logic.
6. Cheap to repeat: pooled, no new nodes or materials while firing.
7. A new kind is new code one time. A new look is data only.

**Known exceptions** (a change would alter a look, or needs a decision by the user):

- A mesh, light or distortion has no tail: `stop()` ends it at once.
- `DecalAtomResource` has no node yet.
- A beam reads values of an atom, but `BeamRenderer` draws it. It uses only colour and start size. The lab shows only these
  fields there.
- `body` and `streak` have no node: the projectile code draws them (§4 BodyAtomResource). `play()`, `stop()` and the pool do not apply.
- A sustained mesh, light or distortion has no life. It keeps its start size, colour and brightness.
- An own material (atom or layer) sets the camera facing itself: `face_camera` is for the built-in material.
- A missile is a new node at each launch, and its trail is made with it.
- No content uses these members (member rule 3): `gravity`, `start_shape` `ring`, `bounce`, `ripples`, `ripple_speed`,
  `size_over_life`, `brightness_over_life`, `light_type` `spot`, `face_camera` as a choice, and all of `DecalAtomResource`.
- Slots hold more than colour and size: `sustained` and `brightness` (muzzle flash), `flicker_hz`, `flicker_intensity` and
  `linger` (beam). `brightness` does nothing now: only the `light` atom has it, and no muzzle flash uses a light.
- `fixed_size` says how a particle reacts to the layer scale, which is on the border of member rule 2.
- These visuals are not atoms: engine streamer, tether, disruption arcs, shield ripple, fold charge, warp streaks.

### Why this boundary

Appearance is the most open-ended axis of an effect, and Godot already has a mature
node-graph tool for it. By delegating appearance to VisualShader-authored
`ShaderMaterial` resources, the atom library stays small and structural. You do not
build a wide library of pre-defined looks; you build a handful of structural atom types
and point them at as many materials as you need. A new look is a new material, not a new
atom.

The Resource-plus-node pairing is what keeps the compositor ignorant of atom types. The
compositor never branches on atom kind. It calls one method to get a node and one method
to play it. Introducing a new atom type — say, a future `RibbonTrailAtom` — requires a
new Resource subclass and a new node script, and nothing in the compositor changes.

---

## 4. Resource Definitions

Atom and effect Resource scripts live in `/core/resources/effects/`. Effect and atom
content lives in `/content/effects/` — one folder per shared effect or atom, one `.tres`
per Resource.

> **Implementation notes.**
> - **Filenames.** Shared atoms are `content/effects/atoms/<id>/atom.tres`; composites
>   are `content/effects/composites/<id>/effect.tres` (fixed filenames, folder = id).
>   `ContentRegistry` scans both trees and exposes `get_atom(id)` / `get_composite(id)`.
> - **Fields and materials.** The fields always apply, also when the atom has its own material. The material gives
>   the look that has no field. An own `ShaderMaterial` gets the colour in its `color` parameter. A particle material
>   multiplies it by `COLOR` (the colour over life).
> - **Names.** `EffectOverride.FIELDS` lists every overridable atom value (§4 Overrides).
> - **`DecalAtomResource`** is declared but `make_node()` returns null (reserved slot).
> - The `.tres` files are the data. `tools/generate_effects_content.gd` made the first set. It is out of date and
>   overwrites edited files: do not run it.

---

### AtomResource

Abstract base class of all atoms. It has the fields that every atom kind has (user, 2026-12-30):

| Field | Type | Description |
|---|---|---|
| `atom_id` | String | Identifier; matches content folder name for shared atoms. Empty for inline atoms. |
| `description` | String | Optional. A few plain words for the effects lab: what it looks like. |
| `sustained` | bool | `true` = runs until explicitly stopped (engine plume, beam, warp field). `false` = one-shot. |
| `max_copies` | int | Nodes made at startup for one-shot plays. One more play takes the oldest. `0`: only for atoms that are attached to an owner (they stay with it) or inline. |
| `color` | Color | Base colour. |
| `lifetime` | float | Seconds. Particles: the life of one particle. |
| `start_size`, `end_size` | float | Size at the start and at the end of the life. Particles: quad edge (m). Mesh: times the mesh. Light: range (m). Distortion: diameter (m). |
| `size_over_life` | Curve | Way from `start_size` (0) to `end_size` (1). Empty: a straight line. |
| `color_over_life` | Gradient | Multiplies `color`. Empty: constant. Channels above 1 are kept (HDR ramp) and glow, as in `color`. |

A sustained mesh, light or distortion has no life: it keeps `start_size` and `color`.

Each atom makes its runtime node with `make_node()`, which calls `setup()`. The interface is in §3.

---

### ParticleAtomResource

A `GPUParticles3D`. Bursts, plumes, sparks, exhaust, debris.

| Field | Type | Description |
|---|---|---|
| `particle_count` | int | Particles of one burst. |
| `speed_min`, `speed_max` | float | Start speed (m/s). |
| `start_shape` | list | Where particles start: `sphere` or a flat `ring`. |
| `start_radius` | float | Radius of that shape (m). 0: one point. |
| `direction`, `spread` | Vector3, float | Cone of the start directions (degrees from the middle). (0, 0, -1) is forward. `spread` 180: to all sides. |
| `gravity` | Vector3 | Constant acceleration. |
| `size_random` | float | A particle is smaller by a random share, up to this one. |
| `fixed_size` | bool | The effect scale does not change the particle size (it still changes speed and radius). |
| `burst` | float | 1: all at once. 0: spread over one lifetime. |
| `follow_source` | bool | Particles move with the emitter. |
| `turbulence`, `turbulence_scale` | float | Strength of the engine's turbulence noise (0: off) and its size. |
| `collides`, `bounce` | bool, float | Particles bounce off ships and rocks (§6 Particle collision). |
| `face_camera` | bool | Quad faces the camera (built-in draw material only). |
| `material` | Material | Material of a particle. Empty: the additive square. |

### MeshAtomResource

A `MeshInstance3D`. Shockwave rings, warp field geometry, beam bodies, energy domes.

| Field | Type | Description |
|---|---|---|
| `mesh` | Mesh | The geometry. |
| `material` | Material | Optional own material. Empty: a built-in additive one. |
| `face_camera` | bool | The mesh faces the camera (built-in material only). |
| `face_forward` | bool | Turns a mesh that runs along Y (or a flat ring) to the forward direction. |

**Mesh primitive Y-axis trap:** `CapsuleMesh` and `CylinderMesh` run their length along
local Y by default. Any atom whose mesh must orient along local Z (beams, directional
shells) must correct for this. The canonical correction lives in `EffectsUtils.gd`.

### LightAtomResource

An `OmniLight3D` or `SpotLight3D`. Explosions read as flat without a light kick.

| Field | Type | Description |
|---|---|---|
| `light_type` | list | `omni` or `spot`. |
| `brightness` | float | Peak energy. |
| `brightness_over_life` | Curve | Energy over the life, times `brightness`. Empty: a fast flash. |

### DistortionAtomResource (user, 2026-12-30)

Heat haze: a round disc that faces the camera and shows the screen behind it with moving ripples. It draws before all
other transparent objects, so glows stay on top of it. It sees only solid objects and the sky. A beam draws it as a flat
band along its length.

| Field | Type | Description |
|---|---|---|
| `strength` | float | Largest shift of the picture, as a share of the disc size. |
| `ripples` | float | Waves across the disc. |
| `ripple_speed` | float | Speed of the waves (1/s). |

`color` tints the picture; its alpha is the opacity of the disc.

### BodyAtomResource and StreakAtomResource (user, 2026-12-30)

The two shapes of a flying projectile. A fight has up to 4096 shots, so a shot gets no node: `ProjectileManager` draws all bodies in one
`MultiMesh` and all streaks in another. `has_node()` is false. The atoms have only these fields, and not the shared ones
(no lifetime, no sizes over life): a body and a streak last as long as the flight.

| Atom | Field | Type | Description |
|---|---|---|---|
| `body` | `length`, `width` | float | Size (m) along the flight and across it. |
| | `core_color`, `rim_color` | Color | Colour of the middle and of the rim. The body goes smoothly from one to the other. A body is solid: alpha counts only for an arc. |
| `streak` | `length` | float | Metres behind the shot. Never longer than the flight so far. |
| | `width` | float | Metres. |
| | `color` | Color | It fades to nothing at the tail. |

`body` is read by the `body` slot, `streak` by the `trail` slot of a `coast` projectile (§6). In any other place they show nothing.

### DecalAtomResource

A `Decal`. Scorch marks, hull damage projection. Slot reserved; `make_node()` gives null until an effect needs it.

| Field | Type | Description |
|---|---|---|
| `texture` | Texture2D | Projected texture. |
| `size` | Vector3 | Projection box. |

---

### CompositeLayerResource

One entry per atom slot inside a composite effect. Holds the atom plus its timing and
transform within the effect. The atom reference may be a shared `.tres` or an atom
defined inline in this composite.

| Field | Type | Description |
|---|---|---|
| `atom` | AtomResource | The atom this layer fires. Any `AtomResource` subclass. |
| `override` | EffectOverride | Atom values that this layer replaces. Empty: all values come from the atom. |
| `delay` | float | Seconds after effect start before this layer fires. |
| `scale` | float | Scale multiplier applied to this layer's atom instance. |
| `offset` | Vector3 | Local positional offset from the effect's spawn position, times the slot `scale` (not the layer `scale`). Y kept at 0 for world effects. |
| `attractor` | EffectAttractor | Optional. A point that pulls the particles of this layer. Other layers and other effects do not feel it. |
| `stop_at` | float | For a sustained layer: seconds after its own start (after `delay`) to stop it. `0` = until the effect is stopped. |
| `chance` | int | Percent of the plays that show this layer. 100: always. |
| `delay_random`, `scale_random` | float | ± seconds, ± scale. |
| `offset_random` | float | Metres. The layer lands anywhere in a circle with this radius around `offset`, in the play plane. |
| `lifetime_random` | float | ± seconds. |
| `count_random`, `speed_random` | int, float | Particle layers only. ± particles, ± m/s (moves `speed_min` and `speed_max` together). |
| `spin` | bool | Particle layers only. Each particle starts at a random angle. Shows only on the square material: the soft ones are round. |

**Random per play (user, 2026-12-31).** A composite does not look the same each time.

- *More things like this later?* Yes, so it is a part of every layer of every composite, not of the death explosions. *A similar system already?*
  `size_random` and `speed_min` / `speed_max` differ per particle, inside one play. These values differ per play. They are on the layer, because they
  say how one use of an atom changes, and the atom itself stays one fixed look.
- **Default zero.** A layer without random values plays exactly as its data says.
- **One roll per play,** in `EffectsService.roll(layers)`. Each value is even over its range; the offset is even over the circle. An attached effect
  rolls again at each `play()`. Delay, speed and count never go below 0, 0 and 1.
- **Layers of one burst roll together.** A burst is often two layers, for example a glow and a flame. Layers with the same `chance`, `delay`, `delay_random`,
  `offset` and `offset_random` use the same dice for chance, delay, offset and scale, so the flame stays in its glow. Copies of one atom do not
  share: the first glow goes with the first flame, the second glow with the second flame. Another value in one of the five fields splits them.
- **Visual only.** Each client rolls for itself. Nothing goes over the network, and gameplay never reads a roll.
- **Budget.** A layer still takes one node of its pool. The node has room for `particle_count` + `count_random` particles, and `amount_ratio` sets
  how many of them play, so a play makes no new particle buffer.
- The slot `scale` multiplies `offset_random`, as it does with `offset`.
- Layers that the projectile code draws (`body`, `streak`, all layers of a beam) have no roll.
- **Lab:** `EffectsService.held_roll` repeats one roll, with the same particles. 0: off.

---

### EffectAttractor (user, 2026-12-30)

| Field | Type | Description |
|---|---|---|
| `strength` | float | Pull (m/s²). Negative: pushes. |
| `radius` | float | Reach (m). |
| `falloff` | float | How fast the pull gets weaker with distance. |
| `offset` | Vector3 | Place, from the emitter. |

The scale of the effect multiplies strength, radius and offset. Only particle layers use it.

### EffectResource

Extends `AtomResource` is **not** used here — a composite is its own type. An
`EffectResource` is the composite: an ordered list of layers fired in time. It is the
authored unit that gameplay systems reference.

| Field | Type | Description |
|---|---|---|
| `effect_id` | String | Identifier; matches content folder name. |
| `description` | String | Optional. One short line in plain words, for the effects lab. The game does not read it. |
| `layers` | Array[CompositeLayerResource] | Ordered layers. Fired by the compositor with per-layer delays, scales, and offsets. |

**Sustained** is a value of the atom, and a layer can override it (user, 2026-12-30). The composite has no such field: it runs until
it is stopped when one of its layers is sustained (`EffectsService.is_sustained`). A sustained layer with `stop_at` ends
by itself, so it does not count.

A composite is never pooled directly. Its pooling happens at the atom layer — each
`ParticleAtomResource` and `MeshAtomResource` with `max_copies` owns its own pool, shared
across every composite that references it.

---

### Overrides (user, 2026-12-30)

The atom is the shared base: a building block with a value for each setting. A level above it can replace a
value. A value that no level replaces comes from the atom.

| Level | Data | Replaces |
|---|---|---|
| 1. Atom | `AtomResource` fields | The base values. |
| 2. Effect layer | `CompositeLayerResource.override` (`EffectOverride`) | Any plain atom value, for this layer only. |
| 3. Slot | `EffectSlot` (`BeamSlot` for a beam) | The values in the slot table below, for every layer. |

- **One name per value.** A value has the same name on all levels. `EffectOverride.FIELDS` is the fixed list of
  names and types. A layer ignores a name that its atom does not have.
- **Not overridden** is a state of its own. A file holds only the values that it overrides. In the Inspector each
  value has a check box. `has(name)` asks, `clear(name)` goes back to the level below. Zero, `false` and white are
  normal override values.
- **One place.** `EffectsService.layer_values(layer, slot)` joins the levels. It is the only code that does this. The atom
  nodes get the complete set of values at each `play()` and hold no fallback rules. All effect kinds use it: particle,
  mesh, light, beam, trail.
- `scale` is not an atom value. The layer has `scale`, the slot has `scale`, and the two multiply. The layers keep their
  relative sizes, so one `explosion` drives all size tiers.
- Curves and gradients are values too: `size_over_life`, `color_over_life` and `brightness_over_life` can be overridden.
- `material` can be overridden (user, 2026-12-30). Layers use the shared files in `content/effects/materials/`: `soft_dot`
  (round, the base of `flame`) and `additive_square` (the built-in look of a particle) and
  `soft_glow` (a glow with a soft edge). A node keeps its own copy of
  each material, because the copy holds the colour. The pool makes the copies at startup. Every play sets the material
  again, because layers share the nodes. A play makes no new material.
- Not overridable (they build the node): `mesh`, `light_type`, `face_camera`, `max_copies`. The lab edits the last three on
  the atom.

**Slots.**

| Resource | Use | Values besides `id` |
|---|---|---|
| `EffectSlot` | `muzzle_flash`, `body`, `trail`, and `effect` of an `effect` result | `color`, `scale`, `brightness`, `sustained`; for a body and a streak also `length`, `width`, `core_color`, `rim_color` |
| `BeamSlot` | `beam` | `color`, `width`, `flicker_hz`, `flicker_intensity`, `linger` |

A distortion layer takes only `scale` from a slot: the slot colour is for the light, not for the picture behind it.

An empty `id` in an `effect` result: the default effect of the surface. The overrides still apply. `brightness` and `sustained`
are for muzzle flashes. The `width`, flicker and `linger` of a beam have no atom value: `BeamRenderer` has the defaults.

Over the network and in `ShipDefinition.effects` a slot is plain data: `{id, <name>: value}`. `EffectSlot.of()` reads it.

**Lab.** After an edit of an atom or an effect, call `EffectsService.rebuild()`. It drops the joined values and builds the
pools again.

---

### Additions to existing Resources

The Combat VFX fields fold into this model. Weapon and ship Resources reference
`EffectResource` composites rather than the old per-category effect types.

Projectiles hold typed slots (`ProjectileDefinition`, `system-projectile_data.md` §8). Ships keep the
`ShipDefinition.effects` dictionary: a composite id, or `{id, scale}` (for example `{"id": "explosion", "scale": 1.5}`).

The slot keys (as built):

| Resource | `effects` key | Use |
|---|---|---|
| `ProjectileDefinition` | `muzzle_flash` | Fired at every shot (`MuzzleFlashPlayer`) |
| `ProjectileDefinition` | `beam` | Beam colour, width, flicker and linger (`BeamRenderer`) |
| `ProjectileDefinition` | `body` | The projectile itself (§6 Projectile body) |
| `ProjectileDefinition` | `trail` | `thrust`: attached to the `Missile`. `coast`: a streak (§6 Shell trail) |
| `ProjectileResult` | `effect` | Impact and other trigger effects |
| `ShipDefinition` | `explosion` | Explosion at destruction when no death composite applies (§6); its `scale` is also the size of the death composite |
| `ShipDefinition` | `shield_hit` | Shield ripple composite (`ShieldEffectPlayer`) |
| `ShipDefinition` | `engine_plume`, `warp_field` | Reserved; no ship uses them yet |

---

## 5. The Compositor

The compositor is the heart of the system and the part that must stay atom-agnostic.

When a composite effect is fired, the compositor iterates its layers. For each layer it
waits the layer's delay, asks the layer's atom Resource for a configured runtime node
(drawing from the atom's pool if it is pooled), applies the layer's scale and offset,
enforces `position.y = 0` on the final world position, and plays the node. For sustained
atoms inside a one-shot composite, it honors `stop_at`.

An effect faces the direction that its caller gives: the muzzle direction, the surface normal. The `explosion`
of a ship faces up. `effect_requested` and a hit without a normal have no direction: they face -Z of the world, so a flat ring
of a composite with `face_forward` off lies on the play plane.

An attached or sustained effect gives a `SustainedHandle`: `play()` starts it again with the same nodes, `stop()` stops it,
`release()` stops it and frees the nodes. A weapon and the arc pool keep the handle and play it again: no new nodes per shot.

The compositor handles one-shot and sustained composites differently:

- **One-shot** composites are fire-and-forget. Multiple instances of the same composite
  sequence concurrently without blocking. The compositor does not retain a handle.
- **Sustained** composites return a handle to the caller. The caller holds the handle and
  calls stop on it to end the effect (warp field on warp exit, engine plume on shutdown).
  The compositor tracks active sustained effects for cleanup and performance counting.

The compositor never inspects atom type. It relies entirely on the shared node interface
returned by `AtomResource`. This is the property that lets new atom types be added
without touching the compositor.

---

## 6. Effect Categories (composed from atoms)

These are not distinct subsystems — they are composites built from the atom types above.
Listed to show how the general model covers the concrete cases.

**Muzzle flash** — a `ParticleAtom` burst plus a short `LightAtom` kick. One-shot. Fired
locally by `MuzzleFlashPlayer` via direct call from `WeaponComponent`.

**Beam** — a sustained `MeshAtom` stretched from `Muzzle` to hit point, plus an optional
`LightAtom` at the impact end. Driven locally by `BeamRenderer`, updated each physics
frame while firing, stopped the same frame fire ceases. The colour is the joined `color` of the first mesh layer
(§4 Overrides). Width, flicker and linger come from the projectile's `BeamSlot`. One generic `beam_laser` composite
serves every beam colour.
A `DistortionAtom` layer in the beam composite gives heat haze around the beam (`beam_fusion`). Its `start_size` is the width
as a multiple of the glow width.

**Shell trail** (user, 2026-12-30) — `ProjectileManager` draws the `trail` of a `coast` shot as one streak behind it, not
as particles: one more `MultiMesh`, one draw call, no node per shot. It uses the first `streak` layer of the composite. Layer `scale` ×
slot `scale` multiplies length and width. The streak is never longer than the flight so far. It fades to nothing at the tail.
The first `DebugMeshCount` shots are drawn, each with its body and its streak. A composite without a `streak` layer shows nothing there.
`EffectsService.trail_look(slot)` gives the values one time per projectile type; they are kept with its other data.

**Projectile body** (user, 2026-12-30) — the `body` slot, from the first `body` layer of its composite (`EffectsService.body_look(slot)`).
Layer `scale` × slot `scale` multiplies length and width. No composite: no body.

| Movement | What it draws |
|---|---|
| `coast` | An ellipsoid (`ProjectileManager`, `MultiMesh`). |
| `thrust` | A box, on the `Missile`, only when the projectile has no `model`. |
| `arc` | The band: `core_color` along the middle, `rim_color` at the edges, with alpha. Its size comes from the arc data, not from `length` and `width`. |
| `instant` | Nothing: it has the `beam` slot. |

**Arc trail** (user, 2026-12-30) — `ArcProjectilePool` plays the `trail` of an `arc` projectile at `arc_effect_points`
places along the band, from end to end. The effect is attached: it moves with the band and faces outward (-Z). Its scale
is `arc_thickness_end` × the slot `scale`, so sizes in the composite are shares of the band thickness. Visual only: the hit
shape does not change. `arc_solar_flare` uses embers with turbulence, collision and an attractor, and heat haze.

**Particle collision** (user, 2026-12-30) — visual only: no damage, no force on the object. While a layer with `collides` is
alive, `ParticleColliders` finds the objects within reach of its particles in the shown physics world and puts particle
colliders on their collision shapes: a sphere for a sphere, a box around each other shape. At most 24 at one time (the
engine limit is 32 for each emitter). It does no work when no such effect is alive. Concave shapes (hollow asteroids) get
none.

**Render layer 20** connects attractors and colliders to the particles that use them. Other particles in the game do
not react to them.

**Engine plume** — a sustained `ParticleAtom`, intensity driven by throttle through
`EnginePlumePlayer.set_intensity()`. Owned locally by `EnginePlumePlayer`, updated by `ThrusterComponent`.

**Engine streamer** (2026-11-29) — a world-space ribbon behind each `EngineEmpty_*` marker
(markers come from B-coded faces, system-ship.md §Faction colour scheme). `ShipFactory` adds
one `EngineStreamer` (`MeshInstance3D`, `top_level`) under each marker. Each frame it keeps a
point history: a new point when the marker has moved `streamer_sample_distance` from the last
one, points older than `streamer_lifetime` dropped, at most `streamer_max_points`. It rebuilds
one flat ribbon (in the XZ plane, so the top-down camera sees its full width) whose width and
alpha fall from head to tail. Colour = the faction `engine_color`, carried in vertex colour,
so every streamer shares one additive unshaded material. A ship at rest has no trail (no new
points; old ones expire). Pure visual: reads the marker's `global_position`, writes no ship
state, so replicas get streamers for free. Not built on a headless (dedicated server) process;
skipped while not visible in the tree (non-shown instances). Tunables: `GameplayBalance`
"Ship Visuals" group (`streamer_lifetime`, `streamer_sample_distance`, `streamer_max_points`,
`streamer_width`, `streamer_alpha`).

**Engine glow** (2026-12-04) — aft-facing nozzle faces are almost invisible to the top-down
camera, so each `EngineStreamer` also owns one soft additive billboard quad at its nozzle,
moved `engine_halo_size / 4` along the exhaust to clear the hull. Colour = faction
`engine_color`; one shared material per colour. The streamer node is `top_level` with an identity transform, because ribbon
vertices are world positions. Tunables: `engine_halo_size`, `engine_halo_alpha`.

**Engine throttle** (2026-12-04) — `Ship.throttle` (0..1) is the applied forward input,
after the diagonal clamp. Reverse and strafe give 0, because the nozzles point aft. It is
analog. Replicas get it from the snapshot. `EngineStreamer` reads it from its ship:
nozzle glow visibility, the emission of the B-coded faces (instance shader parameter
`engine_throttle`), and the width and alpha of the ribbon all scale with it. Each ribbon
point keeps the throttle of the moment it was added, so an old trail fades out after thrust
stops. At 0 there is no glow and no new trail.

**Impact** — a one-shot spark burst oriented to the surface normal: `impact_hull` or
`impact_shield` by `surface_type`.

**Shield ripple** — a `MeshAtom`/shader effect on the ship's `ShieldMesh`, driven locally
by `ShieldEffectPlayer` from a `ShaderMaterial`'s hit-origin uniforms. `ShieldEffectPlayer`
subscribes to `GameEventBus.shield_hit` itself and reacts only to its own ship;
`EffectsService` does nothing for `shield_hit`. One generic
`shield_ripple` composite.

**Explosion** — a one-shot composite layering `LightAtom` flash, `ParticleAtom` fireball,
`MeshAtom` shockwave ring, and `ParticleAtom` debris, each with its own delay and authored
per-layer scale. A single generic `explosion` composite drives all size tiers: the ship's
`explosion` effect slot (`ShipDefinition.effects`) is a bare id or `{id, scale}` (the
corvette uses `scale` 1.5). `EffectsService` caches the slot per `net_id` at `ship_spawned`
and multiplies the master `scale` into every layer's authored scale on `ship_destroyed`.

**Death explosion** (user, 2026-12-30) — how a ship explodes depends on the damage type that killed it and on its size.
`EffectsService.death_effect(damage_type, size_class)` picks the composite, in this order:

1. `death_<family>_<size>`
2. `death_<family>`
3. None of them exists, or the death has no damage type: the ship's own `explosion` slot.

- **Family:** `DamageTypeData.explosion_family`. `explosion`: ballistic, missile, collision, mining. `energy`, `heat` and `emp`:
  the types with the same names. Empty: always the ship's own explosion.
- **Size:** `GameplayBalance.death_size_by_class` maps the size class of the ship to `small` (drone, shuttle, fighter),
  `medium` (corvette) or `large` (frigate, cruiser, capital). The size sets the number of stages.
- **No damage type:** loss at the location edge, capture by boarding, hazards (mine blast, radiation).
- **Scale:** the `scale` of the ship's own `explosion` slot also scales the death composite. A ship without that slot has 1.
  The slot colour is not used, because the family gives the colours.
- **Direction:** a death composite is played along the nose of the ship: `offset` -Z is forward, X is sideways. So a chain of
  bursts follows the hull. Offsets are for scale 1 (a hull of about 26 m for each 1.0 of scale).
- **Time 0:** the main blast is at time 0, because the ship model is gone at death. There is no husk (a later idea).
- **New look or size:** add a composite with the right name. No code.
- **Secondary bursts** land at another place at each death (§4 Random per play). For scale 1, times the ship scale in the game:

| Composite | Bursts | Offset ± | Delay ± | Scale ± |
|---|---|---|---|---|
| `death_explosion_large` | the 4 at 0.3 to 1.0 s | 5 m | 0.1 s | 0.12 |
| | the last blast at 1.35 s, with its light | 2 m | 0.1 s | 0.12 |
| `death_explosion_medium` | both (0.35 s, 0.65 s) | 4 m | 0.1 s | 0.12 |
| `death_emp` | the 4 at 0.14 to 0.9 s | 4 m | 0.08 s | 0.15 |

  `death_explosion_small`, `death_energy` and `death_heat` have one blast only, and stay as they are.

| Composite | Stages |
|---|---|
| `death_explosion_small` | One blast: fireball, shockwave ring, debris |
| `death_explosion_medium` | Main blast, then 2 smaller bursts |
| `death_explosion_large` | Main blast, a chain of 5 bursts along the hull, smoke and debris that stay for some seconds |
| `death_energy` | White flash, ball of light that grows, sparks, little debris |
| `death_heat` | Orange glow, embers that drift, smoke, few pieces |
| `death_emp` | Weak flash, sparks that crackle in 5 bursts, no fire |

A layer with a `delay` does not fire when another location is shown before its time.

**Weapon explosion** (user, 2026-12-30) — an `effect` result without an id, in a trigger that also has an `explode` result,
plays the default explosion for its damage family and size. `ContentRegistry.default_effect()` picks it, for the game and the lab:

1. `explosion_<family>_<size>`
2. `explosion_<family>_<other size>` (the family is more important than the size)
3. `explosion_<size>` (this is also the name for the family `explosion`)
4. None of them exists: the default effect of the surface.

- **Size:** `GameplayBalance.explosion_size_by_mount` maps the size of the weapon that has the projectile as its default (else the
  smallest weapon that takes it): OMF60 to OMF160 `small`, OMF200 to OMF320 `medium`, C4 to C0 and SX `large`. No weapon: `small`.
- **Override:** an `id` in the slot of the projectile wins. The slot `scale` and `color` apply to a default too.
- **Scale:** the composites are drawn for a blast radius of about 30 m at scale 1.
- Asteroids, mines and wreck traps ask for `explosion_small`, `explosion_medium` and `explosion_large` by name, at scale 1.
- `explosion` stays: a ship plays it when no death composite applies.

| Composite | Layers |
|---|---|
| `explosion_small` | Like a flash bang: one quick glow and a few sparks. No light |
| `explosion_medium` | Light, flame, thin ring, debris, smoke |
| `explosion_large` | Light, glow, big flame, second burst, wide ring, haze, debris, smoke that stays |
| `explosion_energy_medium` | Glow, sphere, ring, sparks |
| `explosion_energy_large` | Light, glow, sphere, two ring pulses, haze, sparks |
| `explosion_heat_small` | Orange glow, embers that drift, small smoke, haze. No light |
| `explosion_emp_small` | Glow, blue ring, sparks that crackle. No fire, no light |

No weapon uses the heat and emp ones yet. The effects lab can play them (`system-effects_lab.md`).

**Warp field** — a sustained composite (`warp_field`: `MeshAtom` distortion shell +
`ParticleAtom` streaks), spawned at the ship by `EffectsService` while `warp_state_changed`
reports `CHARGING`, stopped on any other state and on `shown_location_changed`. Only a ship
whose `effects` has a `warp_field` slot gets it; no ship has one now.

**Warp transition visuals (Q4, Q5)** are not composites. They are client nodes owned by
`WarpEffect` (`gameplay/effects/WarpEffect.gd`, `system-locations/system-warp_transition.md §2`):
- `WarpStreakView` — in-system transit view in its own `World3D`: fleet stand-ins
  (`ShipFactory.build_visual`), streaks that follow the sampled transit speed, the 180° flip.
- `FoldCharge` — interstellar fold: halo + light + screen-space distortion on the charging lead
  and the owner's fleet within `escort_warp_radius` (on `warp_charge_started` with `jump`), pop on
  departure, fade on interrupt, arrival ring.
- `WarpEffect` itself — the white flash and dark hold of a jump, `cinematic_active_changed`.

---

## 7. Signals

`EffectsService` is a client autoload. It listens only to `GameEventBus` (the client mirror
of the shown instance, `core_spec.md §5.1`).

| Signal | Payload | Source | `EffectsService` action |
|---|---|---|---|
| `effect_requested` | `effect_id: String, position: Vector3, overrides: Dictionary` | Any system (Asteroid) | Spawns the composite at `position` with the slot `overrides` |
| `projectile_hit` | `position: Vector3, normal: Vector3, effect_id: String, overrides: Dictionary, sound: String` | DamageResolver (`effect` result) | Spawns `effect_id` with the slot `overrides`, oriented to `normal`. The sound is not played yet |
| `shield_hit` | `ship: Node3D, hit_position_local: Vector3` | DamageResolver | None (the ship's `ShieldEffectPlayer` listens itself) |
| `ship_spawned` | `ship: Node` | ShipFactory | Caches the ship's `explosion` slot and size class by `net_id` |
| `ship_destroyed` | `ship: Node, position: Vector3, faction: String, damage_type: String` | DamageResolver, LocationBoundary, BoardingService | Spawns the death explosion (§6), or the cached explosion of the ship; a null ship is found through `InstanceRelay.event_net_ids` |
| `warp_state_changed` | `ship: Node, old_state: String, new_state: String` | WarpDrive | Starts the ship's `warp_field` on `CHARGING`, stops it on other states |
| `shown_location_changed` | `location_id: StringName` | LocationManager | Stops every warp field; drops the delayed layers of the old location |

Local effects (muzzle flash, beam, engine plume) use direct calls, not bus signals.

---

## 8. The Effects Editor (dev tool)

Built as the **effects lab** (user, 2026-12-31): `system-effects_lab.md`. It is a development tool, not a shipped feature. It has no game
logic: it drives the compositor and the projectile code of the game, so the preview is what the game renders. Appearance work (shaders and
materials) stays in Godot's VisualShader editor.

---

## 9. Performance Instrumentation

| Metric | Name |
|---|---|
| Pool construction at startup | `EffectsService.pool_build` |
| Active atom instances (count) | `EffectsService.active_atoms` |
| Active sustained composites (count) | `EffectsService.active_sustained` |
| Pool reclaim pass | `EffectsService.pool_reclaim` |
| Composite spawn (per one-shot effect) | `EffectsService.composite_spawn` |
| Engine streamer ribbon rebuild (per streamer) | `EngineStreamer.update` |


`EffectsService.pool_build` wraps pool construction in `_ready()`.
`EffectsService.composite_spawn` wraps each one-shot composite dispatch.
`EffectsService.pool_reclaim` wraps the periodic pass that drops handles of freed owners.
`EffectsService.active_atoms` and `active_sustained` are set each frame.
There is no `BeamRenderer` metric (D-23).

---

## 10. Files

```
/core/
    /resources/
        /effects/
            AtomResource.gd                     ← abstract base
            ParticleAtomResource.gd
            MeshAtomResource.gd
            LightAtomResource.gd
            DistortionAtomResource.gd
            DecalAtomResource.gd
            CompositeLayerResource.gd
            EffectAttractor.gd
            EffectOverride.gd, EffectSlot.gd, BeamSlot.gd   ← §4 Overrides
            EffectResource.gd                   ← the composite

/gameplay/
    /effects/
        EffectsService.gd                       ← autoload; GameEventBus subscriber; owns compositor + pools
        EffectPool.gd                           ← pool; the oldest node plays again when none is free
        MuzzleFlashPlayer.gd                    ← local to WeaponModel; no bus
        BeamRenderer.gd                         ← local to WeaponModel; no bus
        EnginePlumePlayer.gd                    ← local to EngineEmpty; no bus; sustained
        ShieldEffectPlayer.gd                   ← local to ShieldMesh; called by EffectsService
        EffectsUtils.gd                         ← shared utilities; canonical mesh Y-axis correction
        ParticleAtomNode.gd, MeshAtomNode.gd, LightAtomNode.gd   ← runtime atom nodes
        ParticleColliders.gd                    ← particle colliders on ships and rocks
        WarpEffect.gd, WarpStreakView.gd, FoldCharge.gd          ← warp transition visuals (client)

/tools/
    generate_effects_content.gd                 ← old: made the first content set; overwrites edits

/content/
    /effects/
        /atoms/<id>/atom.tres                   ← the 14 shared atoms (below)
        /materials/<id>.tres                    ← shared materials: soft_dot, additive_square, soft_glow
        /composites/<id>/effect.tres            ← 34 composites: arc_solar_flare, beam_fusion, beam_laser, body_bolt, body_flare,
                                                   body_missile, body_plasma, body_shell, death_emp, death_energy,
                                                   death_explosion_large, death_explosion_medium, death_explosion_small,
                                                   death_heat, engine_plume_standard, explosion,
                                                   explosion_small, explosion_medium, explosion_large,
                                                   explosion_energy_medium, explosion_energy_large,
                                                   explosion_heat_small, explosion_emp_small,
                                                   impact_hull, impact_shield, muzzle_autocannon,
                                                   muzzle_lazer, muzzle_missile_launch,
                                                   muzzle_plasma_burst, shield_ripple,
                                                   trail_ballistic, trail_missile_exhaust, trail_rocket, warp_field
```

**The 14 atoms (user, 2026-12-30).** An id names what the thing looks like, not its use and not its kind. A use (muzzle,
engine, warp) is a composite that overrides the values.

| Atom | Kind | Is | Used by |
|---|---|---|---|
| `light` | light | A real light on objects | `explosion`, all `death_*`, `explosion_medium`, `_large`, `_energy_large` |
| `glow` | mesh | Soft disc that faces the camera | `muzzle_lazer`, all `death_*`, `explosion_*` except `explosion_medium` |
| `beam` | mesh | Line of light | `beam_laser`, `beam_fusion` |
| `ring` | mesh | Flat ring that grows | `explosion`, `death_explosion_*`, `explosion_*` except `_small` and `_heat_small` |
| `sphere` | mesh | Ball that grows, or a shell | `warp_field`, `death_energy`, `explosion_energy_*` |
| `haze` | distortion | Moving air | `arc_solar_flare`, `beam_fusion`, `muzzle_plasma_burst`, `explosion_large`, `_energy_large`, `_heat_small` |
| `sparks` | particles | Fast bright points | `impact_hull`, `impact_shield`, `muzzle_missile_launch`, `death_energy`, `death_emp`, `explosion_small`, `_energy_*`, `_emp_small` |
| `embers` | particles | Slow glowing points that drift | `arc_solar_flare`, `death_heat`, `explosion_heat_small` |
| `debris` | particles | Grey pieces | `explosion`, `death_*` except `death_emp`, `explosion_medium`, `_large` |
| `flame` | particles | Burning gas | `explosion`, `death_explosion_*`, `explosion_medium`, `_large`, `muzzle_plasma_burst`, `engine_plume_standard` |
| `smoke` | particles | Soft puffs | `muzzle_autocannon`, `death_explosion_large`, `death_heat`, `explosion_medium`, `_large`, `_heat_small` |
| `trail` | particles | What a missile leaves behind | `trail_missile_exhaust` |
| `body` | drawn | The projectile itself | all `body_*` |
| `streak` | drawn | Line of light behind a shot | `trail_ballistic`, `trail_rocket` |

**Light (user, 2026-12-30):** there is one `light` atom. Muzzle flashes use no real light; only explosions and death effects do.

**Files retired:** `system-combat_vfx.md` and its `VFXManager.gd` / category-specific
effect Resources are superseded by this system.

### Migration status & follow-ups

The architecture, runtime, content, and signal/autoload wiring are implemented and
boot clean. `ContentRegistry` loads 14 atoms + 34 composites; `EffectsService` pools
and the compositor are live; impacts, muzzle flashes, beams, shield ripples, and
explosions route through the new model with behavior parity. The atom value contract
(§4 Overrides) collapsed former colour/size variant families into generic
composites: `beam_laser_blue`+`beam_laser_red` → `beam_laser` (one `beam` atom); `shield_ripple_light`+`heavy` → `shield_ripple`;
`explosion_small`/`medium`/`large` → `explosion` (+ slot `scale`). Per-instance colour
and size are slot overrides. Three items are
intentionally **shipped but not yet active**, matching prior behavior, and are
follow-ups (flagged, not regressions):

- **Engine plume** — `EnginePlumePlayer` + `engine_plume_standard` exist. `ShipFactory` now
  adds `EngineEmpty_*` markers from B-coded faces (system-ship.md §Faction colour scheme),
  but nothing attaches the player and there is no `ThrusterComponent` calling
  `set_intensity()`. Wiring it needs a thruster caller.
- **Missile trail** — `trail_missile_exhaust` is a one-shot atom, so a `Missile` shows one puff at launch and no
  lasting trail. A `coast` shot has a streak (§6 Shell trail).
- **Warp field** — `EffectsService` starts it on `warp_state_changed == "CHARGING"` and stops
  it on any other state, but no ship references a `warp_field` composite yet; opt in via the
  ship `effects` key.

The screen-space companion (`CameraEffects`) remains out of scope for this system.

---

## 11. Dependencies

- `PerformanceMonitor` registered before `EffectsService` initializes
- `ContentRegistry` loaded before `EffectsService._ready()`; must scan
  `/content/effects/atoms/` and `/content/effects/composites/` at startup
- `GameEventBus.gd` defining all signals in §7 before `EffectsService` enters the tree (client mirror)
- `WeaponComponent.gd` — calls `MuzzleFlashPlayer` and `BeamRenderer` directly; caches
  references at `_ready()`
- `ThrusterComponent.gd` — calls `EnginePlumePlayer.set_intensity()` on throttle change
- `ShipFactory.gd` — attaches and initializes `EnginePlumePlayer`, `ShieldEffectPlayer`
  from the ship class's effect fields during assembly
- `ProjectileManager.cs` — draws the body and the trail of `coast` shots (§6);
  a `Missile` starts its own `trail` composite
- Camera system — must add `CameraEffects.gd` to own the screen-space side; out of scope
  for this spec beyond the contract that it subscribes to the same bus signals
- `EffectsUtils.gd` — must exist before `BeamRenderer` or any oriented `MeshAtom` is built
- Godot VisualShader editor — appearance is authored there; this system references the
  resulting `ShaderMaterial` resources

---

## 12. Assumptions

- `GPUParticles3D` is the particle renderer throughout; `CPUParticles3D` is not used
- Appearance is authored entirely in VisualShader; this system never generates shaders
- Atom mesh type is deferred to the implementing agent per atom, subject to the Y-axis
  correction in `EffectsUtils.gd`
- Explosion debris is purely visual; no `RigidBody3D` fragments are spawned
- All world-space spawn positions enforce `position.y = 0`, including debris and offsets
- Color and shader values are placeholder starting points; an art pass tunes them once
  combat and movement feel correct
- `ShieldMesh` is present on all ships regardless of shield capacity
- Screen-space effects are entirely out of scope here; `CameraEffects` is specified
  separately in the camera system
- The effects editor is a dev tool with no presence in shipped builds

---

## 13. Success Criteria

- [ ] A new look is added by authoring a `ShaderMaterial` in VisualShader and pointing a
      new or existing atom `.tres` at it — no code, no new atom type
- [ ] A new effect is composed from existing atoms in a new `effect.tres` — no code
- [ ] A new atom *type* requires only a new `AtomResource` subclass and runtime node;
      the compositor is not modified
- [ ] An inline atom in a composite can be promoted to a shared `.tres` and referenced
      from multiple composites
- [ ] One-shot composites (explosion, impact, muzzle flash) fire and clean up without a
      retained handle; multiple instances sequence concurrently
- [ ] Sustained composites (engine plume, warp field, beam) return a handle and stop
      cleanly when the handle is told to stop
- [ ] Engine plume intensity responds to throttle with no hardcoded values
- [ ] Multi-layer explosion fires each layer at its authored delay, scale, and offset
- [ ] The `explosion` composite at `scale` 1.0 and 1.5 reads visually distinct at gameplay distance
- [ ] Beam renders from `Muzzle` to hit point, updates each frame, disappears the same
      frame fire ceases or the weapon overheats
- [ ] Shield ripple activates on the correct ship's shield mesh on a shielded hit
- [ ] Warp field spawns at the ship on warp entry and stops on warp exit; the screen-space
      response is handled independently by `CameraEffects` from the same signal
- [ ] All world-space spawn positions enforce `position.y = 0`
- [ ] Setting `max_copies = 0` on any atom disables it with no errors
- [ ] (Not built) the effects editor previews a composite using the same compositor the game uses
- [ ] 50+ simultaneous active atom instances run within frame budget at 60fps
- [ ] `EffectsService.active_atoms` and `active_sustained` are visible in the PerformanceOverlay
- [ ] All effect and atom parameters are editable in the Inspector without opening a script
