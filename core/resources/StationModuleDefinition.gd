extends Resource
class_name StationModuleDefinition

## One piece of a station (system-stations.md §6.1):
## content/station_modules/<faction>/<part>-<x>x<z>/station_module.tres.
## Not the same as the ship ModuleDefinition.

@export var id: StringName = &""
@export var display_name: String = ""
## Faction id. Empty = shared by all factions.
@export var faction: StringName = &""
@export_enum("core", "structure", "dock", "hangar", "yard", "habitat", "industry", "power", "defense") var role: String = "structure"
## What the module does for ships (system-stations.md §6.1): landing, storage, power, ...
@export var functions: Array[StringName] = []
## x and z = footprint size in cells. y = visual height in cells (min 1).
@export var size_cells: Vector3i = Vector3i(1, 1, 1)
## Footprint cells relative to the module origin. Empty = full rectangle x by z.
@export var cells: Array[Vector3i] = []
@export var sockets: Array[StationSocket] = []
@export var hull_hp: float = 0.0
## Core only (role core): total load the station can carry. 0 on every other module.
@export var capacity: int = 0
## Load this module uses out of the core's capacity. 0 on a core.
## (Not named `load`: that is a GDScript function.)
@export var load_cost: int = 0
## Resource id -> amount.
@export var repair_cost: Dictionary = {}
@export var build_cost: Dictionary = {}
@export var salvage_yield: Dictionary = {}
## Seconds of construction work.
@export var build_time: float = 0.0
@export var berths: Array[BerthDefinition] = []
## Visual spin entries. Each: {"node": String, "axis": Vector3, "rate_deg_sec": float}.
@export var spin: Array[Dictionary] = []
## Production lines (system-economy.md §4.2). Each: {"inputs": {good id: units}, "outputs": {good id: units}, "cycles": int}.
## Offered only while the module works. Good ids are Strings.
@export var production: Array[Dictionary] = []
## Chance (0-1) that this module is destroyed in a derelict. Negative = use StationConfig.
@export var wreck_destroyed_chance: float = -1.0
@export_group("Generated rock")
## Core only. > 0: this module is a generated asteroid of this bounding radius instead of a model
## (system-pirates.md "Corsair hideout"). Built by StationRock.
@export var rock_radius_m: float = 0.0
## Vertical scale of the rock, so it stays under the camera.
@export var rock_height_scale: float = 1.0
## Middle of the back edge of the structures on the rock (module space). The rock lies toward -Z and
## its surface stops here.
@export var rock_face: Vector3 = Vector3.ZERO
## Width (x) of those structures, and the heights (y) they use.
@export var rock_face_width_m: float = 0.0
@export var rock_face_heights: Vector2 = Vector2.ZERO
## Turns tried; the one with the flattest face toward the structures is used.
@export var rock_turns: int = 24
## Struts from the structures into the rock. Each: {"from": Vector3 (module space), "dir": Vector3}.
@export var rock_braces: Array[Dictionary] = []
## Parts file with `brace_segment` (10 m toward -Z) and `brace_anchor` (outward +Z).
@export var rock_brace_model: String = ""
## Depth a strut end goes into the rock.
@export var rock_embed_m: float = 2.0
@export_group("")

## res:// path of the parts file, and the object name inside it.
@export var model: String = ""
@export var part: String = ""


func has_function(f: StringName) -> bool:
	return functions.has(f)


## Footprint cells in module space.
func footprint() -> Array[Vector3i]:
	if not cells.is_empty():
		return cells
	var out: Array[Vector3i] = []
	for x in range(size_cells.x):
		for z in range(size_cells.z):
			out.append(Vector3i(x, 0, z))
	return out


## Data problems of this definition. Empty = valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var fp: Array[Vector3i] = footprint()
	if fp.is_empty():
		problems.append("empty footprint")
	var cell_set: Dictionary = {}
	for c in fp:
		if c.y != 0:
			problems.append("footprint cell %s has y != 0" % c)
		cell_set[c] = true
	if not cells.is_empty() and cells.size() > size_cells.x * size_cells.z:
		problems.append("more footprint cells than size_cells.x * size_cells.z")
	if role == "core" and capacity <= 0:
		problems.append("a core needs capacity > 0")
	if role != "core" and capacity != 0:
		problems.append("only a core has capacity")
	if load_cost < 0 or (role == "core" and load_cost != 0):
		problems.append("load_cost must be >= 0, and 0 on a core")
	var seen: Dictionary = {}
	for s in sockets:
		if s.face not in ["px", "nx", "pz", "nz"]:
			problems.append("socket face '%s' is not valid" % s.face)
		if not cell_set.has(s.cell):
			problems.append("socket cell %s is outside the footprint" % s.cell)
		var key := "%s,%s" % [s.cell, s.face]
		if seen.has(key):
			problems.append("two sockets on cell %s face %s" % [s.cell, s.face])
		seen[key] = true
	for b in berths:
		if not cell_set.has(b.cell):
			problems.append("berth cell %s is outside the footprint" % b.cell)
		if b.approach_cells < 1 or b.approach_width_cells < 1:
			problems.append("berth at %s needs approach_cells and approach_width_cells >= 1" % b.cell)
	return problems
