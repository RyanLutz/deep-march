class_name EffectsUtils

## Shared utilities for the effects runtime. Static-only; never instantiated.
## See docs/spec/system-vfx/system-effects.md §4.

## Mesh primitive Y-axis trap: CapsuleMesh and CylinderMesh extend along local +Y
## by default. An atom whose mesh must orient along local -Z (beams, directional
## shells — so that look_at(target) aims the mesh at the target) bakes this
## correction into its basis. Rotating -90° about X maps local +Y onto local -Z
## (and local +Z onto local +Y). This is the canonical correction — use it
## instead of re-deriving the rotation per atom.
const Y_TO_Z := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))


## Build a transform that places a Y-length mesh spanning `from`→`to`, oriented
## along its length, with the Y→Z correction applied. The mesh must still be
## scaled to the segment length by the caller (its local Y span = 1).
static func aim_y_mesh(from: Vector3, to: Vector3) -> Transform3D:
	var dir := to - from
	if dir.length_squared() < 0.0001:
		return Transform3D(Y_TO_Z, from)
	var t := Transform3D.IDENTITY.looking_at(dir.normalized(), Vector3.UP)
	# looking_at points local -Z down `dir`; compose the Y→Z correction so the
	# mesh's +Y length lands on that -Z.
	t.basis = t.basis * Y_TO_Z
	t.origin = (from + to) * 0.5
	return t


## The place of an atom: local -Z is `direction`. Local Y is up, or forward when the direction is vertical.
static func facing(position: Vector3, direction: Vector3) -> Transform3D:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.UP
	return Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD), position)


## Size and colour of an atom at `t` (0..1) of its life, from its joined values (system-effects.md §4, AtomResource).
## A sustained atom keeps its start size and its base colour.
static func life_size(values: Dictionary, t: float) -> float:
	if values[&"sustained"]:
		return values[&"start_size"]
	var curve: Curve = values[&"size_over_life"]
	return lerpf(values[&"start_size"], values[&"end_size"], curve.sample(t) if curve != null else t)


static func life_color(values: Dictionary, t: float) -> Color:
	var over: Gradient = values[&"color_over_life"]
	return values[&"color"] * over.sample(t) if over != null and not values[&"sustained"] else values[&"color"]
